"""Unit tests for the cache (Cache.lua), run by run_tests.py in its own namespace (World, check, party, LEAD ...).

The scenarios in run_tests.py go through the cache end to end. These pin down each part of it on its own, with
the clock and the messages under the test's control:
  C1 PR.Put and PR.Get           C4 rows in parts               C7 this client's own rows
  C2 every PR.RowStatus          C5 players leaving and joining
  C3 fingerprints and asks       C6 the Cache category's numbers, from a cache built by hand
"""


def lua_table(w, viewer, d):
    return w.clients[viewer].table_from(d)


def hear(w, viewer, sender, kind, channel="PARTY", **fields):
    """The viewer's AllSet hears one message from sender, built with PR.Encode; replies are delivered"""
    g = w.g(viewer)
    g.NOW = w.now
    if "guid" in fields:                    # protocol 3: the sender's short id
        fields["id"] = fields.pop("guid")[-8:]
    msg = g.PR.Encode(kind, lua_table(w, viewer, fields))
    g.FIRE("CHAT_MSG_ADDON", "AllSet", msg, channel, sender)
    w.deliver()
    return msg


def hear_raw(w, viewer, sender, msg, channel="PARTY"):
    g = w.g(viewer)
    g.NOW = w.now
    g.FIRE("CHAT_MSG_ADDON", "AllSet", msg, channel, sender)
    w.deliver()


def own_fps(w, name):
    """A player's own fingerprints as their AllSet sends them: {item name: fp}"""
    return fps_of("F;3;x;" + w.g(name).PR.OwnFingerprints())


def fps_text(d):
    """{item name: fp} as protocol 3 sends it: key=fp, unknown values short"""
    short = {v: k for k, v in UNKNOWN_WIRE.items()}
    return ",".join("%s=%s" % (KEY_OF[k], short.get(v, v)) for k, v in d.items())


def row_messages(w, name, item):
    """The I messages that carry a player's own row right now"""
    g = w.g(name)
    return list(g.PR.RowMessages(item, g.PR.OwnRow(item)).values())


def asks(w, since, sender=LEAD, item=None):
    return [m for s, m, _ in w.sent[since:] if s == sender and is_kind(m, "K", item)]


class _Rec:
    """A row sync record (PR.SyncRecord) or None, read like one: a field of a missing record is None"""
    def __init__(self, t):
        self._t = t

    def __getattr__(self, name):
        return getattr(self._t, name) if self._t is not None else None


def sync(P_, guid, item):
    return _Rec(P_.SyncRecord(guid, item))


def arriving(P_, guid, item, fp=None):
    """(parts here, parts in all) of the row announced (or of fp) arriving right now, or None"""
    e_ = P_.Peek(guid, item)
    r_ = P_.PartsArriving(guid, item, fp or (e_.heard if e_ is not None else None))
    return None if r_ is None else (r_[0], r_[1])


# ---------------------------------------------------------------------------
# C1. PR.Put and PR.Get: values, sources and times, per player and key
# ---------------------------------------------------------------------------
wc1 = World(party())
g, P = wc1.g(LEAD), wc1.g(LEAD).PR
borin, cira, nobody = wc1.guid("Borin Stonehand"), wc1.guid("Cira Moonwhisper"), "Player-1-99999999"
check(P.Get(nobody, "game.zone") is None and P.CacheEntry(nobody, "game.zone") is None
      and P.RowStatus(nobody, "addons") == "none" and P.Row(nobody, "addons") is None,
      "cache unit: a player the cache doesn't hold: nil, no entry, row status none")
check(P.players[nobody] is None, "cache unit: reading a player makes no entry for them")
check(P.players[borin] is not None and P.Get(borin, "no.such.key") is None and P.CacheEntry(borin, "no.such.key") is None
      and P.players[borin]["no.such.key"] is None, "cache unit: a key never written: nil, and reading it makes no entry")

g.NOW = 100
first = P.Put(borin, "t.k", 5, "local")
e = P.CacheEntry(borin, "t.k")
check(first is True and e.value == 5 and e.source == "local" and e.enteredAt == 100 and e.updatedAt == 100,
      "cache unit: the first write is a change: value, source, entered and updated")
check((P.lastWriteAt, P.lastWriteGUID, P.lastWriteKey) == (100, borin, "t.k"), "cache unit: the last write is recorded")
g.NOW = 110
same = P.Put(borin, "t.k", 5, "network")
check(same is False and e.value == 5 and e.updatedAt == 110 and e.enteredAt == 100 and e.source == "network",
      "cache unit: the same value from another source is no change, but a write: updated moves, the source is set")
g.NOW = 115
check(P.Put(borin, "t.k", 5, "network") is False and e.updatedAt == 110 and P.lastWriteAt == 110,
      "cache unit: the same value from the same source is no write: updated and the last write don't move")
g.NOW = 120
check(P.Put(borin, "t.k", 6, "local") is True and P.Get(borin, "t.k") == 6 and e.enteredAt == 100,
      "cache unit: a new value is a change; entered stays")
g.NOW = 130
check(P.Put(borin, "t.k", None, "local") is True and P.Get(borin, "t.k") is None and P.CacheEntry(borin, "t.k") is not None
      and e.updatedAt == 130 and e.enteredAt == 100,
      "cache unit: writing nil clears the value and keeps the entry with its times")
check(P.Put(borin, "t.k", None, "local") is False, "cache unit: nil again is no change")
check(P.Put(borin, "t.nil", None, "local") is False and P.CacheEntry(borin, "t.nil").updatedAt == 130,
      "cache unit: nil written to a new key makes an entry that records the write")
t = lua_table(wc1, LEAD, {"a": 1})
check(P.Put(borin, "t.tab", t, "local") is True and P.Put(borin, "t.tab", t, "local") is False
      and P.Put(borin, "t.tab", lua_table(wc1, LEAD, {"a": 1}), "local") is True,
      "cache unit: a table is the same value only when it is the same table")
g.NOW = 140
P.Put(borin, "t.both", "B", "network"); P.Put(cira, "t.both", "C", "local")
check(P.Get(borin, "t.both") == "B" and P.Get(cira, "t.both") == "C"
      and P.CacheEntry(borin, "t.both").source == "network" and P.CacheEntry(cira, "t.both").source == "local",
      "cache unit: each player's value of a key is their own")
g.NOW = 150
P.Put(cira, "t.both", "C2", "local")
check(P.CacheEntry(borin, "t.both").updatedAt == 140 and P.Get(borin, "t.both") == "B",
      "cache unit: writing one player's value leaves the other's alone")
# Counting: every write, also unchanged and nil; every read through Get, CacheEntry and RowStatus; the time of the first
W, R = P.cacheWrites, P.cacheReads
check(W["t.k"].n == 4 and W["t.k"].first == 100 and W["t.both"].n == 3 and W["t.both"].first == 140,
      "cache unit: writes per key (changes only, not the same value again), all players together, with the time of the first")
reads0 = R["t.k"].n if R["t.k"] else 0
g.NOW = 160
P.Get(borin, "t.k"); P.CacheEntry(cira, "t.k")
g.NOW = 170
P.Get(nobody, "t.k")
check(R["t.k"].n == reads0 + 3 and R["t.k"].first <= 160, "cache unit: reads per key, Get and CacheEntry, any player")
first_read = R["t.k"].first
P.countReads = False
P.Get(borin, "t.k"); P.CacheEntry(borin, "t.k")
P.countReads = True
check(R["t.k"].n == reads0 + 3 and R["t.k"].first == first_read, "cache unit: with counting off nothing is counted")
before = {k: (R[k].n if R[k] else 0) for k in ("addons", "allset.state", "allset.protocol")}
P.RowStatus(borin, "addons")
check(R["addons"].n == before["addons"] + 1 and R["allset.state"].n == before["allset.state"] + 1,
      "cache unit: a row status counts as a read of the item and of allset.state")

# ---------------------------------------------------------------------------
# C2. Every row status and each change between them
# ---------------------------------------------------------------------------
wc2 = World(addon_party()[:3])
g, P = wc2.g(LEAD), wc2.g(LEAD).PR
gb = wc2.g("Borin Stonehand")
borin = wc2.guid("Borin Stonehand")
check(P.RowStatus(borin, "addons") == "none" and P.Row(borin, "addons") is None,
      "row status: none before anything is heard from the player")
wc2.slash(LEAD, "")                                  # query out, answers in; the asks wait 0.3 s
e = P.CacheEntry(borin, "addons")
check(P.RowStatus(borin, "addons") == "pending" and P.Row(borin, "addons") is None and e.heard == own_fps(wc2, "Borin Stonehand")["addons"]
      and e.fp is None, "row status: none -> pending when the answer announces a row the checker doesn't hold")
check(P.RowStatus(borin, "unspentTalentPoints") == "here" and P.Row(borin, "unspentTalentPoints") == 0,
      "row status: an inline item is here with the answer, nothing to ask for")
wc2.run(3.5)
row = P.Row(borin, "addons")
check(P.RowStatus(borin, "addons") == "here" and row is not None and row.loaded == 4,
      "row status: pending -> here when the row arrives")
old_addons_msgs = row_messages(wc2, "Borin Stonehand", "addons")
old_fp = e.fp
# Borin turns BugSack off: his new fingerprint is announced, the checker doesn't hold that row yet
for a in gb.ADDONS.values():
    if a.folder == "BugSack":
        a.state = "disabled"
gb.PR.RefreshOwnRows("addons")
gb.PR.StoreOwnRows()
fps = own_fps(wc2, "Borin Stonehand")
n = len(wc2.sent)
hear(wc2, LEAD, "Borin Stonehand", "F", guid=borin, fingerprints=fps_text(fps))
check(P.RowStatus(borin, "addons") == "pending" and P.Row(borin, "addons") is not None
      and P.Row(borin, "addons").loaded == 4 and P.HasRow(borin, "addons") and e.fp == old_fp
      and e.heard == fps["addons"] != old_fp,
      "row status: here -> pending when a new fingerprint is announced; the old row is kept and still handed out "
      "until the new one is here")
wc2.run(1)
check(P.RowStatus(borin, "addons") == "pending" and not asks(wc2, n),
      "row status: a row an F message announces isn't asked for: it follows the F (here only the F was heard)")
wc2.run(9)
check(P.RowStatus(borin, "addons") == "here" and P.Row(borin, "addons").loaded == 3 and len(asks(wc2, n)) == 1,
      "row status: one that doesn't follow is asked for once, 8 s later; pending -> here")
# A late copy of the older row turns up after the new one: it isn't applied
for m_ in old_addons_msgs:
    hear_raw(wc2, LEAD, "Borin Stonehand", m_)
check(P.RowStatus(borin, "addons") == "here" and P.Row(borin, "addons").loaded == 3 and e.fp == fps["addons"],
      "row status: an older row arriving late doesn't replace the one announced")
# His AllSet doesn't know an item (an AllSet before equipment)
partial = {k: v for k, v in fps.items() if k != "equipment"}
hear(wc2, LEAD, "Borin Stonehand", "F", guid=borin, fingerprints=fps_text(partial))
check(P.RowStatus(borin, "equipment") == "here",
      "row status: an item an F message doesn't name stays as it was (protocol 3: F names only what changed)")
hear(wc2, LEAD, "Borin Stonehand", "H", guid=borin, version="1", fingerprints=fps_text(partial))
check(P.RowStatus(borin, "equipment") == "older" and P.Row(borin, "equipment") is not None
      and P.RowStatus(borin, "addons") == "here",
      "row status: an item missing from a hello's fingerprints is older (the row held is still handed out); the other "
      "items stay here")
hear(wc2, LEAD, "Borin Stonehand", "H", guid=borin, version="1", fingerprints=fps_text(fps))
check(P.RowStatus(borin, "equipment") == "here", "row status: older -> here once the item is announced again")
# An AllSet on an older protocol: every row older
P.OnFingerprints(borin, "older")
check(all(P.RowStatus(borin, i) == "older" for i in ("addons", "space", "equipment"))
      and P.Row(borin, "addons") is not None,
      "row status: here -> older for every item when the player's AllSet speaks an older protocol (the rows held "
      "are still handed out)")
n = len(wc2.sent)
hear(wc2, LEAD, "Borin Stonehand", "H", guid=borin, version="1", fingerprints=fps_text(fps))
wc2.run(1)
check(P.RowStatus(borin, "addons") == "here" and not asks(wc2, n),
      "row status: older -> here after an update that brings the same rows, without asking for them again")
# Borin doesn't answer a check: what was held from him no longer counts
client_b = wc2.clients.pop("Borin Stonehand")
wc2.check(LEAD)
e = P.CacheEntry(borin, "addons")
check(P.RowStatus(borin, "addons") == "none" and P.Get(borin, "allset.state") == "no"
      and e.value is None and e.fp is None and e.heard is None and P.Get(borin, "allset.protocol") is None,
      "row status: here -> none when the player doesn't answer a check; the rows are forgotten")
wc2.clients["Borin Stonehand"] = client_b
n = len(wc2.sent)
hear(wc2, LEAD, "Borin Stonehand", "H", guid=borin, version="1", fingerprints=fps_text(fps))
check(P.RowStatus(borin, "addons") == "pending", "row status: none -> pending with the player's hello")
wc2.run(1)
check(P.RowStatus(borin, "addons") == "here" and len(asks(wc2, n, item="addons")) == 1,
      "row status: and here once the row is asked for again")

# ---------------------------------------------------------------------------
# C3. Fingerprints and asks
# ---------------------------------------------------------------------------
wc3 = World(addon_party()[:3])
g, P = wc3.g(LEAD), wc3.g(LEAD).PR
borin, cira, me = wc3.guid("Borin Stonehand"), wc3.guid("Cira Moonwhisper"), wc3.guid(LEAD)
fps_b = own_fps(wc3, "Borin Stonehand")
# Before any check: fingerprints are heard and kept, nothing is asked and no row is held
n = len(wc3.sent)
hear(wc3, LEAD, "Borin Stonehand", "H", guid=borin, version="1", fingerprints=fps_text(fps_b))
wc3.run(1)
e = P.CacheEntry(borin, "addons")
t = P.CacheEntry(borin, "unspentTalentPoints")
check(e.heard == fps_b["addons"] and e.fp is None and sync(P, borin, "addons").askedFp is None and not asks(wc3, n),
      "fingerprints: before any check of your own, a fingerprint is kept and nothing is asked")
check(t.heard == "0" and t.fp is None and t.value is None,
      "fingerprints: before any check, an inline value is kept as heard, not as a row")
wc3.check(LEAD)
check(t.fp == "0" and t.value == 0 and t.source == "network", "fingerprints: an inline value is the row once you check")
check(len(asks(wc3, n, item="unspentTalentPoints")) == 0, "fingerprints: an inline item is never asked for")
check(sync(P, borin, "addons").asks == 1 and sync(P, borin, "addons").askedFp == fps_b["addons"] and e.fp == fps_b["addons"], "fingerprints: a new one is asked for once")
check(not any(s == "Cira Moonwhisper" and m.startswith("K;") and m.split(";")[-1].find(borin[-8:]) >= 0
               for s, m, _ in wc3.sent),
      "fingerprints: a player who takes part in the check doesn't ask for a row the leader asked for")
gc = wc3.g("Cira Moonwhisper")
ce = gc.PR.CacheEntry(borin, "addons")
check(ce is not None and ce.heard == fps_b["addons"] and ce.fp == fps_b["addons"] and ce.value is not None,
      "fingerprints: ... and holds it once it comes to the group")
# The same fingerprints again (an answer, a hello, an F message): nothing asked
n = len(wc3.sent)
for kind in ("F", "H"):
    hear(wc3, LEAD, "Borin Stonehand", kind, guid=borin, version="1", fingerprints=fps_text(fps_b))
wc3.check(LEAD)
check(not asks(wc3, n) and sync(P, borin, "addons").asks == 1, "fingerprints: the same fingerprint again asks for nothing, also in a new check")
# A new fingerprint in an F message, heard three times: not asked for, the row follows the F (Comm.lua pushes it);
# one that doesn't follow is asked for once, ASK_AGAIN (8 s) later
n = len(wc3.sent)
new = dict(fps_b, addons="ZZZZZZ")                    # a row Borin can't send: his AllSet doesn't have it
for _ in range(3):
    hear(wc3, LEAD, "Borin Stonehand", "F", guid=borin, fingerprints=fps_text(new))
check(P.asksWaiting == 0 and sync(P, borin, "addons").askedFp == "ZZZZZZ" and sync(P, borin, "addons").asks == 1,
      "fingerprints: a new fingerprint in an F message, heard three times, isn't asked for: its row follows the F")
wc3.run(9)
check(len(asks(wc3, n)) == 1 and sync(P, borin, "addons").asks == 2 and sync(P, borin, "addons").askedFp == "ZZZZZZ",
      "fingerprints: ... one that doesn't follow goes out as one ask, 8 s later")
check(P.RowStatus(borin, "addons") == "pending" and e.fp == fps_b["addons"],
      "fingerprints: the row Borin sends back isn't the one announced: still pending, the row held stays")
# No answer to an ask (Borin's computer sleeps): asked again every 8 s, at most 6 times per fingerprint
wc3.suspend("Borin Stonehand")
wc3.run(30)
check(len(asks(wc3, n)) == 4, "fingerprints: an ask with no answer is asked again every 8 s (%d)" % len(asks(wc3, n)))
hear(wc3, LEAD, "Borin Stonehand", "F", guid=borin, fingerprints=fps_text(new))
wc3.run(40)
check(len(asks(wc3, n)) == 6 and sync(P, borin, "addons").asks == 7,
      "fingerprints: ... at most 6 times, an F heard again changes nothing (%d, %d)"
      % (len(asks(wc3, n)), sync(P, borin, "addons").asks))
wc3.resume("Borin Stonehand")
wc3.run(1)
hear(wc3, LEAD, "Borin Stonehand", "F", guid=borin, fingerprints=fps_text(new))
n = len(wc3.sent)
wc3.slash(LEAD, "")
hear(wc3, LEAD, "Borin Stonehand", "F", guid=borin, fingerprints=fps_text(new))
wc3.run(9)
check(len(asks(wc3, n, item="addons")) == 1 and sync(P, borin, "addons").asks == 8,
      "fingerprints: a new check asks again for a row that never came (%d, %d)"
      % (len(asks(wc3, n, item="addons")), sync(P, borin, "addons").asks))
# Your own rows are never asked for
n = len(wc3.sent)
me_e = P.CacheEntry(me, "addons")
me_e.fp = None
P.AskMissing(me)
wc3.run(1)
check(not asks(wc3, n) and sync(P, me, "addons").askedFp is None, "fingerprints: your own rows are never asked for")
P.StoreOwnRows()
# Asks for several players and items in one batch: one ask per item
wc3b = World(addon_party()[:3])
wc3b.check(LEAD)
k = [m for s, m, _ in wc3b.sent if s == LEAD and m.startswith("K;")]
items = [m.split(";")[3] for m in k]
check(len(items) == len(set(items)) and all(m.count(",") == 1 for m in k if is_kind(m, "K", "addons")),
      "fingerprints: the first check asks once per item, for both players in one message: %r" % k)
# The fingerprint itself: the same value the same everywhere, 6 safe characters, different values differ
fp_a = wc3.g(LEAD).PR.Fingerprint
fp_b = wc3.g("Borin Stonehand").PR.Fingerprint
vals = ["", "a", "b", "ab", "ba"] + ["AllSet:L,BugSack:%s,Addon%04d:L" % ("LO"[i % 2], i) for i in range(2000)]
fpl = [fp_a(v) for v in vals]
check(all(re.fullmatch(r"[0-9A-Za-z_-]{6}", f) for f in fpl) and len(set(fpl)) == len(vals)
      and all(fp_b(v) == f for v, f in zip(vals[:50], fpl[:50])),
      "fingerprints: 6 characters, the same on every client, %d different values give %d different fingerprints"
      % (len(vals), len(set(fpl))))

# ---------------------------------------------------------------------------
# C4. Rows in parts
# ---------------------------------------------------------------------------
wc4 = World(talent_party()[:3])
LONGN = ["Some-Really-Long-AddOn-Folder-Name-Number-%02d" % i for i in range(10)]
wc4.members[2]["addons"] = {nm: "loaded" for nm in LONGN}
wc4.clients["Cira Moonwhisper"] = wc4._client(2, "1")
wc4.check(LEAD)
g, P = wc4.g(LEAD), wc4.g(LEAD).PR
cira = wc4.guid("Cira Moonwhisper")
parts = row_messages(wc4, "Cira Moonwhisper", "addons")
whole = P.Row(cira, "addons")
check(len(parts) >= 3 and whole is not None and len(list(whole.list.values())) == 11,
      "parts: Cira's add-on row comes in %d parts" % len(parts))
e = P.CacheEntry(cira, "addons")


def drop_row():
    e.fp, e.value = None, None


def arrive(msgs):
    for m_ in msgs:
        hear_raw(wc4, LEAD, "Cira Moonwhisper", m_)


drop_row()
arrive(reversed(parts))
check(P.RowStatus(cira, "addons") == "here" and len(list(P.Row(cira, "addons").list.values())) == 11
      and arriving(P, cira, "addons") is None and P.RowsArriving() == 0, "parts: out of order, the row is whole")
drop_row()
arrive([parts[0], parts[0]])
check(arriving(P, cira, "addons") == (1, len(parts)) and P.RowsArriving() == 1, "parts: a part twice counts once")
arrive(parts[1:])
check(P.RowStatus(cira, "addons") == "here" and arriving(P, cira, "addons") is None and P.RowsArriving() == 0,
      "parts: the row is whole after the duplicate")
drop_row()
arrive(parts[:-1])
check(arriving(P, cira, "addons") == (len(parts) - 1, len(parts)) and P.RowStatus(cira, "addons") == "pending" and P.RowsArriving() == 1,
      "parts: one part missing: the row isn't here, the parts so far are counted")
arrive(parts[-1:])
check(P.RowStatus(cira, "addons") == "here" and arriving(P, cira, "addons") is None,
      "parts: the missing part completes the row")
# Parts of two versions of the row: kept apart, so that neither undoes the other
other = parts[0].replace(";" + e.fp + ";", ";AAAAAA;", 1)
drop_row()
arrive([parts[0], parts[1], other])
check(P.RowsArriving() == 2, "parts: a part of another version of the row is kept apart (%d)" % P.RowsArriving())
arrive(parts[2:])
check(P.RowStatus(cira, "addons") == "here" and arriving(P, cira, "addons") is None and P.RowsArriving() == 1,
      "parts: the version announced arrives whole, its earlier parts kept")
wc4.run(31)
check(P.RowsArriving() == 0, "parts: the other version's part is forgotten 30 s after it came")
# Every part here, but the whole doesn't give its fingerprint (a part changed on the way): not applied, nothing left over
drop_row()
bad = parts[:-1] + [parts[-1][:-1] + ("x" if parts[-1][-1] != "x" else "y")]
arrive(bad)
check(P.RowStatus(cira, "addons") == "pending" and e.value is None and e.fp is None,
      "parts: a whole row that doesn't match its fingerprint isn't applied")
check(arriving(P, cira, "addons") is None and P.RowsArriving() == 0,
      "parts: ... and leaves no part count behind (%r)" % (arriving(P, cira, "addons"),))
# Parts from a player we don't show anything for, or who isn't in the group: ignored
gb = wc4.g("Borin Stonehand")
gb.PR.hasChecked = False                       # a client that shows nothing yet (before any check of the group)
gb.PR.ForgetShared(cira)
check(gb.PR.CacheEntry(cira, "addons").fp is None and not gb.PR.hasChecked, "parts: setup")
for m_ in parts:
    gb.FIRE("CHAT_MSG_ADDON", "AllSet", m_, "PARTY", "Cira Moonwhisper")
wc4.deliver()
check(gb.PR.CacheEntry(cira, "addons").fp is None and gb.PR.RowsArriving() == 0,
      "parts: a client that never checked keeps no rows and no parts")
# Rows go to the whole group, so most parts that pass by are for someone else: a row already held is ignored
arrive(parts)
check(P.RowStatus(cira, "addons") == "here" and P.RowsArriving() == 0, "parts: setup, Cira's row is held")
held = e.updatedAt
arrive(parts[:1])
check(P.RowsArriving() == 0 and e.updatedAt == held, "parts: a part of a row already held is ignored")
check(not P.WantsRow(cira, "addons", e.fp) and not P.WantsRow("Player-1-99999999", "addons", "ZZZZZZ"),
      "parts: not wanted: the row held, a player not in the group")
check(P.WantsRow(cira, "addons", "ZZZZZZ"),
      "parts: wanted: a version never announced, while the one announced is held (it may be the next one, its F "
      "message still on its way)")

# ---------------------------------------------------------------------------
# C5. Players leaving, joining again, and late messages
# ---------------------------------------------------------------------------
pc5 = addon_party()[:4]
pc5[1]["addons"] = {nm: "loaded" for nm in LONGN}           # a row in several parts
wc5 = World(pc5)
wc5.check(LEAD)
g, P = wc5.g(LEAD), wc5.g(LEAD).PR
borin, cira = wc5.guid("Borin Stonehand"), wc5.guid("Cira Moonwhisper")
parts_b = row_messages(wc5, "Borin Stonehand", "addons")
borin_member = wc5.members[1]
borin_client = wc5.clients["Borin Stonehand"]
check(P.Row(borin, "addons") is not None and P.Row(cira, "addons") is not None
      and P.Row(borin, "addons").loaded != P.Row(cira, "addons").loaded, "lifecycle: each player's rows are their own")
P.CacheEntry(borin, "addons").fp = None
hear_raw(wc5, LEAD, "Borin Stonehand", parts_b[0])
check(len(parts_b) > 1 and P.RowsArriving() == 1, "lifecycle: setup, Borin's row is half here")
wc5.members.pop(1); wc5.clients.pop("Borin Stonehand")
wc5.sync_roster(); wc5.fire(LEAD, "GROUP_ROSTER_UPDATE"); wc5.run(0.5)
check(P.players[borin] is None and P.Get(borin, "allset.state") is None and P.RowStatus(borin, "addons") == "none",
      "lifecycle: a player who leaves is forgotten with every entry")
check(P.RowsArriving() == 0, "lifecycle: ... and with the parts of a row still arriving")
check(P.players[cira] is not None and P.Row(cira, "addons") is not None, "lifecycle: the others stay as they were")
# A message from Borin still on its way when he left
fps_b = fps_of("F;3;x;" + borin_client.globals().PR.OwnFingerprints())
hear(wc5, LEAD, "Borin Stonehand", "H", checkId="1", version="1", guid=borin, fingerprints=fps_text(fps_b))
for m_ in parts_b:
    hear_raw(wc5, LEAD, "Borin Stonehand", m_)
wc5.run(1)
check(P.players[borin] is None, "lifecycle: a late answer or row from a player who left doesn't bring them back")
# He joins again: a clean start, his rows asked for again
wc5.now += 30
wc5.members.insert(1, borin_member); wc5.clients["Borin Stonehand"] = borin_client
wc5.sync_roster(); wc5.fire(LEAD, "GROUP_ROSTER_UPDATE"); wc5.fire("Borin Stonehand", "GROUP_JOINED")
wc5.run(0.5)
e = P.CacheEntry(borin, "allset.state")
check(P.players[borin] is not None and (e is None or e.value is None),
      "lifecycle: a player who joins again starts with nothing from before")
entered = P.CacheEntry(borin, "game.displayName").enteredAt
check(entered >= wc5.now - 0.5, "lifecycle: their entries are new (entered %r)" % entered)
wc5.run(20)
check(P.RowStatus(borin, "addons") == "here" and P.Row(borin, "addons").loaded == 11,
      "lifecycle: their hello and the automatic check bring the rows back")

# ---------------------------------------------------------------------------
# C6. The sync report's numbers (SyncReport.lua; the debug panel's Cache tab until 6 Dec 2026), against a cache built
# by hand
# ---------------------------------------------------------------------------
wc6 = World(party()[:3])
g, P = wc6.g(LEAD), wc6.g(LEAD).PR
A, B, C = wc6.guid(LEAD), wc6.guid("Borin Stonehand"), wc6.guid("Cira Moonwhisper")
lc6 = wc6.clients[LEAD]
lc6.execute("""
    PR.players, PR.cacheReads, PR.cacheWrites = {}, {}, {}
    PR.lastWriteAt, PR.lastWriteGUID, PR.lastWriteKey = nil, nil, nil
""")


def at(t):
    g.NOW = t


at(1000); P.Put(A, "game.unit", "player", "local"); P.Put(A, "game.displayName", "Arin Lightbringer", "local")
at(1010); P.Put(B, "game.unit", "party1", "local"); P.Put(B, "game.displayName", "Borin Stonehand", "local")
P.Put(B, "allset.state", "yes", "network")
at(1020); P.Put(C, "game.unit", "party2", "local"); P.Put(C, "game.displayName", "Cira Moonwhisper", "local")
P.Put(C, "game.level", 19, "local"); P.Put(C, "check.answer", None, "local")
at(1030); P.Put(B, "allset.state", "yes", "network")
at(1040); P.Put(A, "game.displayName", "Arin Lightbringer", "local")
at(1050)
for _ in range(30):
    P.Get(B, "allset.state")
for _ in range(20):
    P.Get(A, "game.displayName")
for _ in range(10):
    P.CacheEntry(C, "game.level")


def report():
    """The sync report's lines (SyncReport.lua) as ("Category/...", value), its reads not counted"""
    return [tuple(l.split(" = ", 1)) for l in g.LOAD_TESTS().SyncReport().values()]


def cache_category(guid):
    """The sync report's Summary rows, and {"Unknown values" and each Reads and writes list: rows} (guid: the viewer,
    which the report doesn't depend on)"""
    lines = report()
    rows = [(k.split("/", 1)[1], v) for k, v in lines if k.startswith("Summary/")]
    subs = {"Unknown values": [(k.split("/", 1)[1], v) for k, v in lines if k.startswith("Unknown values/")] or [("None", "")]}
    for kind in ("Most read keys", "Least read keys", "Most written keys", "Least written keys"):
        pre = "Reads and writes/%s/" % kind
        subs[kind] = [(k[len(pre):], v) for k, v in lines if k.startswith(pre)]
    return rows, subs


def group_table(guid):
    """The sync report's Group table: {player: {key: value}}"""
    out = {}
    for k, v in report():
        if k.startswith("Group table/"):
            _, name, key = k.split("/", 2)
            out.setdefault(name, {})[key] = v
    return out


at(1100)
rows, subs = cache_category(A)
check(rows[0] == ("Values", "8 · 7 local, 1 network"),
      "cache numbers: values held, local and network (a key written nil holds no value): %r" % (rows[0],))
check(rows[1] == ("Size", "77 bytes"), "cache numbers: size, strings by length and numbers 8 bytes: %r" % (rows[1],))
check(rows[2] == ("Last update", "1 min 20 s ago · check.answer, Cira Moonwhisper"),
      "cache numbers: the last write; writing an unchanged value again (at 1030 and 1040) is none: %r" % (rows[2],))
check(rows[3] == ("Oldest value", "1 min 40 s ago · game.displayName, Arin Lightbringer"),
      "cache numbers: the value written longest ago, an unchanged one written again doesn't get younger: %r" % (rows[3],))
check(rows[4] == ("Players in sync", "1 of 3 · Missing: Borin Stonehand (no check this session), Cira Moonwhisper (Checking)"),
      "cache numbers: who is in sync and why not: %r" % (rows[4],))
check(subs["Unknown values"] == [("None", "")], "cache numbers: no unknown values: %r" % subs["Unknown values"])
gt = group_table(A)
check([(n, gt[n]["Values"]) for n in gt] == [("Arin Lightbringer", "2 · 23 bytes"),
      ("Borin Stonehand", "3 · 24 bytes"), ("Cira Moonwhisper", "3 · 30 bytes")],
      "cache numbers: the Group table: values and size per player, in group order: %r" % [(n, gt[n]["Values"]) for n in gt])
check(subs["Most read keys"] == [("allset.state", "30 reads · every 1.7 s"), ("game.displayName", "20 reads · every 2.5 s"),
                                 ("game.level", "10 reads · every 5 s")],
      "cache numbers: the three keys read most: %r" % subs["Most read keys"])
check(subs["Least read keys"] == [("check.answer", "0 reads"), ("game.unit", "0 reads")],
      "cache numbers: the keys read least, none of them repeated from the most read: %r" % subs["Least read keys"])
check(subs["Most written keys"] == [("game.displayName", "3 writes · every 33 s"), ("game.unit", "3 writes · every 33 s"),
                                    ("allset.state", "1 write · once")],
      "cache numbers: the three keys written most: %r" % subs["Most written keys"])
check(subs["Least written keys"] == [("check.answer", "1 write · once"), ("game.level", "1 write · once")],
      "cache numbers: the keys written least: %r" % subs["Least written keys"])
rows2, subs2 = cache_category(C)
check(rows2[:5] == rows[:5] and subs2 == subs, "cache numbers: the same whoever asks")
check(P.cacheReads["allset.state"].n == 30, "cache numbers: building them reads nothing that counts")

# Every reason a player isn't in sync, and the unknown values with why
ITEMS = [it.name for it in P.ITEMS.values()]
GUIDS = {}


def player(name, cls, i):
    guid = "Player-9-%08d" % i
    GUIDS[name] = guid
    P.Put(guid, "game.displayName", name, "local"); P.Put(guid, "game.classFile", cls, "local")
    return guid


at(1200)
d = player("Dora Offline", "MAGE", 1); P.Put(d, "game.status", "offline", "local")
x = player("Ezra Noaddon", "MAGE", 2); P.Put(x, "allset.state", "no", "local")
f = player("Fenn Oldversion", "MAGE", 3); P.Put(f, "allset.state", "yes", "network"); P.OnFingerprints(f, "older")
wt = player("Gale Waiting", "MAGE", 4); P.Put(wt, "allset.state", "yes", "network")
P.OnFingerprints(wt, lua_table(wc6, LEAD, {"addons": "aaaaaa"}))
rows, subs = cache_category(A)
check("Gale Waiting (no check this session)" in rows[4][1] and "Fenn Oldversion (older AllSet)" in rows[4][1]
      and "Dora Offline (Offline)" in rows[4][1] and "Ezra Noaddon (No AllSet)" in rows[4][1],
      "cache numbers: offline, no AllSet, an older AllSet, and rows announced before a check of your own: %r" % (rows[4],))
P.hasChecked = True
P.OnFingerprints(wt, lua_table(wc6, LEAD, {"addons": "aaaaaa", "space": "bbbbbb"}))
hal = player("Hal Insync", "WARRIOR", 5); P.Put(hal, "allset.state", "yes", "network")
# An inline item's fingerprint is its value: "unknown" for one the game didn't give. The others come as rows.
sent = {i: ("unknown-api" if i == "unspentTalentPoints" else "unknown" if P.ITEM_BY_NAME[i].inline else "fp%04d" % n_)
        for n_, i in enumerate(ITEMS) if i not in ("reagents", "petFood")}
P.OnFingerprints(hal, lua_table(wc6, LEAD, sent))
for i, fp in sent.items():
    if not P.ITEM_BY_NAME[i].inline:
        P.OnRow(hal, i, fp, "unknown-secret" if i == "equipment" else "unknown")
rows, subs = cache_category(A)
check(rows[4][1].startswith("2 of 8 · Missing: ") and "Gale Waiting (waiting for addons, space)" in rows[4][1]
      and "Hal Insync" not in rows[4][1],
      "cache numbers: rows still to come, by item; a Warrior with every row he sends here is in sync: %r" % (rows[4],))
expected = []
for i in ITEMS:
    if i in sent:
        why = {"unspentTalentPoints": "the game has no API for it", "equipment": "secret value"}.get(i, "the game didn't say")
        expected.append(("Hal Insync", "%s · %s" % (i, why)))
check(subs["Unknown values"] == expected, "cache numbers: every unknown value with why, in the items' order: %r"
      % subs["Unknown values"])
P.Put(hal, "game.status", "offline", "local")
rows, subs = cache_category(A)
check("Hal Insync (Offline)" in rows[4][1] and subs["Unknown values"] == expected,
      "cache numbers: offline is why first; what was known stays: %r" % (rows[4],))

# ---------------------------------------------------------------------------
# C7. This client's own rows
# ---------------------------------------------------------------------------
wc7 = World(addon_party()[:3])
g, P = wc7.g(LEAD), wc7.g(LEAD).PR
me = wc7.guid(LEAD)
wc7.check(LEAD)
e = P.CacheEntry(me, "space")
fp0, v0, entered = e.fp, e.value, e.enteredAt
check(e.source == "local" and e.fp == e.heard == own_fps(wc7, LEAD)["space"] and P.RowStatus(me, "space") == "here",
      "own rows: your own rows are local writes, held as announced")
check(all(P.CacheEntry(me, i).source == "local" for i in ("addons", "unspentTalentPoints", "equipment")),
      "own rows: every item of your own is in the cache")
wc7.now += 40
wc7.check(LEAD)
check(e.fp == fp0 and wc7.clients[LEAD].eval("function(v) return rawequal(v, PR.CacheEntry(PR.myGUID, 'space').value) end")(v0)
      and e.updatedAt == entered and e.enteredAt == entered,
      "own rows: read again before a check; an unchanged value keeps its fingerprint, isn't decoded again and isn't a write")
# Loot fills a bag slot without an event this client acted on yet: the next check reads it
g.BAGS[0].free = g.BAGS[0].free - 1
wc7.now += 40
n = len(wc7.sent)
wc7.check(LEAD)
check(e.fp != fp0 and e.fp == own_fps(wc7, LEAD)["space"] and P.Row(me, "space") is not None
      and P.Row(me, "space") != v0,
      "own rows: a changed value read before a check gets a new fingerprint and the new value")
check(any(m.startswith("Q;") for s, m, _ in wc7.sent[n:] if s == LEAD), "own rows: setup, a check ran")
# Someone else's check: the answer carries the bags as they are right now
fp1 = e.fp
g.BAGS[0].free = g.BAGS[0].free - 1
wc7.now += 40
n = len(wc7.sent)
wc7.check("Borin Stonehand")
mine = [m for s, m, _ in wc7.sent[n:] if s == LEAD and is_answer(m)]
check(len(mine) == 1 and e.fp != fp1 and fps_of(mine[0]).get("space") == e.fp,
      "own rows: an answer to another player's check is read fresh and carries the new fingerprint")
gb = wc7.g("Borin Stonehand")
check(gb.PR.Row(me, "space") is not None and gb.PR.CacheEntry(me, "space").fp == e.fp,
      "own rows: the other player's check gets the new row")

# ---------------------------------------------------------------------------
# C8. The cache hands out what it holds (Holger, 4 Dec 2026: "the cache should always hand out data, if it has data,
# even if it is old or currently being written")
# ---------------------------------------------------------------------------
wc8 = World(addon_party()[:3])
P = wc8.g(LEAD).PR
borin = wc8.guid("Borin Stonehand")
check(not P.HasRow(borin, "space") and P.Row(borin, "space") is None,
      "hand out: nothing held before the first check, no row")
wc8.check(LEAD)
e = P.CacheEntry(borin, "space")
held_fp, held = e.fp, P.Row(borin, "space")
check(P.HasRow(borin, "space") and held is not None, "hand out: setup, the row is held")
P.OnFingerprints(borin, lua_table(wc8, LEAD, dict(own_fps(wc8, "Borin Stonehand"), space="zzzzzz")), True)
check(P.RowStatus(borin, "space") == "pending" and P.HasRow(borin, "space")
      and wc8.clients[LEAD].eval("function(v) return rawequal(v, PR.Row('%s', 'space')) end" % borin)(held),
      "hand out: a newer fingerprint announced: the row held is still handed out, the status says pending")
hear_part = P.Encode("I", wc8.clients[LEAD].table_from(
    {"id": borin[-8:], "item": KEY_OF["space"], "fp": "zzzzzz", "part": "1/3", "value": "x"}))
P.OnAddonMessage(hear_part, "PARTY", "Borin Stonehand")
check(arriving(P, borin, "space") == (1, 3) and e.fp == held_fp
      and wc8.clients[LEAD].eval("function(v) return rawequal(v, PR.Row('%s', 'space')) end" % borin)(held),
      "hand out: while the newer row arrives in parts, the row held is still handed out")
P.OnFingerprints(borin, lua_table(wc8, LEAD, dict(own_fps(wc8, "Borin Stonehand"), unspentTalentPoints="unknown-api")), True)
check(P.HasRow(borin, "unspentTalentPoints") and P.Row(borin, "unspentTalentPoints") is None,
      "hand out: a row held whose value is unknown: PR.HasRow is true, PR.Row nil")
P.ForgetShared(borin)
check(not P.HasRow(borin, "space") and P.Row(borin, "space") is None,
      "hand out: a player whose rows are forgotten (no answer to a check) has none")

# ---------------------------------------------------------------------------
# C9. The border: every key is a known one, display code writes nothing, and the
# interface counts reads where the UI reads and not where the debug panel looks
# ---------------------------------------------------------------------------
_root = REPO
_sources = {}
for _f in sorted(os.listdir(_root)):
    if _f.endswith(".lua"):
        with open(os.path.join(_root, _f), encoding="utf-8") as _h:
            # comments out: a file may explain the cache without touching it
            _sources[_f] = "\n".join(re.sub(r"--.*$", "", ln) for ln in _h.read().split("\n"))

# (only Cache.lua touches PR.players: tests/areas/layers.py)

wc9 = World(party()[:3])
g, P = wc9.g(LEAD), wc9.g(LEAD).PR
_keys = set(k for k in P.KEYS.keys())
_items = set(it.name for it in P.ITEMS.values())
_used = set()
for _f, _s in _sources.items():
    for _m in re.finditer(r"\b(?:PR\.Get|PR\.Put|PR\.CacheEntry|PR\.Peek|Put)\(\s*[^,()]+,\s*\"([A-Za-z.]+)\"|\bget\(guid,\s*\"([A-Za-z.]+)\"", _s):
        _used.add((_f, _m.group(1) or _m.group(2)))
_unknown = sorted("%s in %s" % (k, f) for f, k in _used if k not in _keys and k not in _items)
check(not _unknown, "border: every key the add-on reads or writes is in PR.KEYS or an item (%s)" % ", ".join(_unknown))
_unused = sorted(_keys - set(k for _, k in _used))
check(not _unused, "border: every key in PR.KEYS is used (%s)" % ", ".join(_unused))
_bad_writer = sorted("%s (PR.KEYS says %s)" % (k, P.KEYS[k]) for k in _keys
                     if P.KEYS[k] not in _sources or k not in _sources[P.KEYS[k]])
check(not _bad_writer, "border: the file PR.KEYS names for a key writes it (%s)" % ", ".join(_bad_writer))

# every file of the presentation layer, by its first line (a list of names until 26 Dec 2026, which passed for a file gone)
_DISPLAY = [f for f in sorted(_sources) if open(os.path.join(_root, f), encoding="utf-8").readline().strip()
            == "-- Layer: presentation"]
_writes = sorted(f for f in _DISPLAY if re.search(r"PR\.(Put|StoreOwnRows|RefreshFrequentRows)\(", _sources[f]))
check({"PartyPanel.lua", "DetailsRows.lua", "DetailsHovers.lua"} <= set(_DISPLAY) and not _writes,
      "border: display code writes nothing into the cache (%s)" % ", ".join(_writes), _DISPLAY)

borin = wc9.guid("Borin Stonehand")
nobody = "Player-1-99999999"
check(P.HasPlayer(borin) and not P.HasPlayer(nobody) and not P.HasPlayer(None),
      "border: PR.HasPlayer, a player in the group and one who isn't")
lc9 = wc9.clients[LEAD]
_n = lc9.eval("function() local n = 0; for guid in PR.EachPlayer() do n = n + 1 end; return n end")()
check(_n == 3, "border: PR.EachPlayer goes over every player the cache holds (%d)" % _n)
P.Put(borin, "check.at", 5, "local")
_before = {k: (P.cacheReads[k].n if P.cacheReads[k] else 0) for k in ("check.at", "addons")}
P.Peek(borin, "check.at")
_entries = lc9.eval("function(g) local n = 0; for k, e in PR.EachEntry(g) do n = n + 1 end; return n end")(borin)
check((P.cacheReads["check.at"].n if P.cacheReads["check.at"] else 0) == _before["check.at"] and _entries > 0,
      "border: PR.Peek and PR.EachEntry look without counting a read")
P.RowFp(borin, "addons")
check(P.cacheReads["addons"].n == _before["addons"] + 1, "border: PR.RowFp counts a read of the item")
check(P.RowFp(borin, "addons") is None and P.RowFp(nobody, "addons") is None,
      "border: PR.RowFp is nil when no row is held")
wc9.check(LEAD)
check(P.RowFp(borin, "addons") == P.CacheEntry(borin, "addons").fp and P.RowFp(borin, "addons") is not None,
      "border: PR.RowFp is the fingerprint of the row held")
P.KeepPlayers(lc9.table_from({wc9.guid(LEAD): True, wc9.guid("Cira Moonwhisper"): True}))
check(not P.HasPlayer(borin) and P.HasPlayer(wc9.guid("Cira Moonwhisper")) and P.Get(borin, "check.at") is None,
      "border: PR.KeepPlayers forgets everyone not in the set, with every entry")

# ---------------------------------------------------------------------------
# C10. The cache stores, the row sync decides (RowSync.lua): Cache.lua calls nothing but itself (the row sync decodes
# a row before it hands it over, layers review F4), a row write is a change, and the sync keeps its bookkeeping off the
# cache's entries
# ---------------------------------------------------------------------------
_defined = set(re.findall(r"function PR\.(\w+)\(", _sources["Cache.lua"]))
_called = set(re.findall(r"\bPR\.(\w+)\(", _sources["Cache.lua"]))
_outside = sorted(_called - _defined)
check(not _outside, "cache stores: Cache.lua calls nothing outside itself, not even the items' decode (%s)" % ", ".join(_outside))

wc10 = World(addon_party()[:3])
g, P = wc10.g(LEAD), wc10.g(LEAD).PR
borin, cira = wc10.guid("Borin Stonehand"), wc10.guid("Cira Moonwhisper")
g.NOW = 500
P.SetHeard(borin, "space", "aaaaaa")
e = P.CacheEntry(borin, "space")
check(e.heard == "aaaaaa" and e.heardAt == 500 and e.updatedAt is None and P.RowStatus(borin, "space") == "none",
      "row writes: a fingerprint heard is no write")
w_before = P.cacheWrites["space"].n if P.cacheWrites["space"] else 0
check(P.PutRow(borin, "space", "aaaaaa", "decoded", None, "network") is True and e.fp == "aaaaaa" and e.source == "network"
      and e.updatedAt == 500 and P.cacheWrites["space"].n == w_before + 1,
      "row writes: a new row is a write, and PR.PutRow says it changed")
check(e.value == "decoded" and e.unknown is None, "row writes: the cache stores the value it is handed, decoded by the row sync")
check(tuple(P.UpdatedAt(borin, "space")) == (500, e.enteredAt) and P.UpdatedAt(borin, "nothing") is None,
      "row writes: PR.UpdatedAt, when an entry was last written and when it entered, for the windows' stamps")
g.NOW = 510
check(P.PutRow(borin, "space", "aaaaaa", "decoded", None, "network") is False and e.updatedAt == 500
      and P.cacheWrites["space"].n == w_before + 1, "row writes: the same row again is no write")
check(P.PutRow(borin, "space", "aaaaaa", "decoded", None, "local") is False and e.source == "local" and e.updatedAt == 510,
      "row writes: the same row from another source moves the time, not the row")
P.ClearRow(borin, "space")
check(e.fp is None and e.heard is None and e.value is None and e.source == "local" and P.RowStatus(borin, "space") == "none",
      "row writes: PR.ClearRow forgets the row and what was announced")
P.ClearRow("Player-1-99999999", "space")
check(not P.HasPlayer("Player-1-99999999"), "row writes: clearing a player the cache doesn't hold makes no entry")

# The sync's bookkeeping: on its own record, not on the cache's entry
wc10.check(LEAD)
fps_b = own_fps(wc10, "Borin Stonehand")
n = len(wc10.sent)
wc10.suspend("Borin Stonehand")                       # no answer, no heartbeat: the row never comes
hear(wc10, LEAD, "Borin Stonehand", "H", guid=borin, version="1", fingerprints=fps_text(dict(fps_b, addons="ZZZZZZ")))
wc10.run(9)                                           # a changed fingerprint: the row would follow; asked 8 s later
e = P.CacheEntry(borin, "addons")
r = sync(P, borin, "addons")
check(r.askedFp == "ZZZZZZ" and r.tries == 1 and e.askedFp is None and e.tries is None and e.asks is None,
      "row sync: what was asked is on the sync's record, not on the cache's entry")
check(tuple(P.AskState(borin, "addons")) == ("asked", 1), "row sync: PR.AskState, asked once")
check(P.AskGaveUp(borin, "addons") is False, "row sync: asked once, the cache doesn't say given up (PR.AskGaveUp)")
wc10.run(50)
_as = P.AskState(borin, "addons")
check(_as is not None and tuple(_as) == ("gave up", 6), "row sync: PR.AskState, given up after 6 tries (%r, %r)" % (_as, sync(P, borin, "addons").tries))
check(P.AskGaveUp(borin, "addons") is True,
      "row sync: given up after 6 tries, the cache says so for the windows (PR.AskGaveUp, no window asks the sync)")
check(P.AskState(cira, "addons") is None, "row sync: PR.AskState is nil for a row that is here")
# Parts of an older version arriving don't show as the announced row arriving
P.OnAddonMessage(P.Encode("I", wc10.clients[LEAD].table_from(
    {"id": borin[-8:], "item": KEY_OF["addons"], "fp": "YYYYYY", "part": "1/2", "value": "x"})), "PARTY", "Borin Stonehand")
check(arriving(P, borin, "addons") is None and arriving(P, borin, "addons", "YYYYYY") == (1, 2),
      "row sync: parts are counted per version: the announced row isn't arriving, the other one is")
wc10.resume("Borin Stonehand")
# A player who leaves is forgotten by the sync too: back in the group, their rows are asked for again
check(P.SyncRecord(borin, "addons") is not None, "row sync: setup, Borin's record")
P.ForgetAsksOf(wc10.clients[LEAD].table_from({wc10.guid(LEAD): True, cira: True}))
check(P.SyncRecord(borin, "addons") is None, "row sync: PR.ForgetAsksOf forgets a player who left")

# ---------------------------------------------------------------------------
# C11. PR.Uncounted switches counting back on after an error
# ---------------------------------------------------------------------------
wc11 = World(addon_party()[:3])
g, P = wc11.g(LEAD), wc11.g(LEAD).PR
_ok = wc11.clients[LEAD].eval("function() return pcall(PR.Uncounted, function() error('broken look') end) end")()
check(_ok[0] is False and P.countReads is True, "reads: PR.Uncounted counts again after an error in what it ran")
check(wc11.clients[LEAD].eval("function() return PR.Uncounted(function(a, b) return a + b, PR.countReads end, 2, 3) end")()[:2]
      == (5, False), "reads: PR.Uncounted passes arguments and results through, with counting off meanwhile")

# ---------------------------------------------------------------------------
# C12. Change stamps (review PR 5): what a window compares to know whether a player's state may have changed
# ---------------------------------------------------------------------------
wc12 = World(addon_party()[:3])
g, P = wc12.g(LEAD), wc12.g(LEAD).PR
borin, cira = wc12.guid("Borin Stonehand"), wc12.guid("Cira Moonwhisper")
c0 = P.PlayerStamp(cira)
P.Put(borin, "test.x", 1, "local")
b1 = P.PlayerStamp(borin)
check(b1 > c0 and P.KeyStamp("test.x") == b1 and P.PlayerStamp(cira) == c0,
      "change stamps: a write moves its player's and its key's stamp, no one else's")
P.Put(borin, "test.x", 1, "local")
check(P.PlayerStamp(borin) == b1, "change stamps: writing what the cache holds moves nothing")
P.SetHeard(borin, "space", "cccccc")
b2 = P.PlayerStamp(borin)
check(b2 > b1, "change stamps: a new fingerprint announced moves the stamp (it changes PR.RowStatus)")
P.SetHeard(borin, "space", "cccccc")
check(P.PlayerStamp(borin) == b2, "change stamps: the same fingerprint announced again moves nothing")
P.PutRow(borin, "space", "cccccc", "decoded", None, "network")
b3 = P.PlayerStamp(borin)
P.ClearRow(borin, "space")
check(b2 < b3 < P.PlayerStamp(borin), "change stamps: a row stored and a row cleared each move it")
check(P.PlayerStamp("Player-1-77777777") == 0, "change stamps: 0 for a player never seen")
b4, d0 = P.PlayerStamp(borin), P.dropStamp
P.KeepPlayers(wc12.clients[LEAD].table_from({wc12.guid(LEAD): True, cira: True}))
check(P.dropStamp > max(d0, b4) and P.PlayerStamp(borin) == 0 and P.PlayerStamp(cira) == c0,
      "change stamps: a player leaving moves the drop stamp and forgets theirs; the others' stay")
P.Put(borin, "test.x", 2, "local")
check(P.PlayerStamp(borin) > P.dropStamp, "change stamps: a player back in the group gets a number never handed out")
