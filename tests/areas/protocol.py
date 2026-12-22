"""Protocol 3: item keys, answers as hellos, F messages, 255 bytes, older protocols

Run alone: python tests/run_tests.py protocol   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

# ---------------------------------------------------------------------------
# Protocol 3 (Holger, 4 Dec 2026, before 1.0): short item keys, the sender's short id, the answer is a hello with the
# query's id, F messages carry only what changed, unknown values short, and no message over 255 bytes
# ---------------------------------------------------------------------------
# W1. Every item has a one-letter key, the tests' list of keys is the add-on's, and a value reads back the same
gw = World(party()[:2]).g(LEAD)
item_keys = {gw.PR.ITEMS[i].key: gw.PR.ITEMS[i].name for i in range(1, len(gw.PR.ITEMS) + 1)}
check(item_keys == KEYS, "protocol 3: every item in Items.lua has the key the protocol gives it %r" % item_keys)
_wire_bad = []
for value, wire_value in (("unknown", "?"), ("unknown-api", "?a"), ("unknown-secret", "?s"), ("unknown-locale", "?l"),
                          ("2", "2"), ("1_14", "1_14"), ("12_58_60", "12_58_60"), ("-", "-")):
    if not (gw.PR.WireValue(value) == wire_value and gw.PR.FromWire(wire_value) == value):
        _wire_bad.append((value, gw.PR.WireValue(value), gw.PR.FromWire(wire_value)))
check(not _wire_bad, "protocol 3: an inline value travels as its wire form (unknown as ?, ?a, ?s, ?l) and reads back "
      "the same: %r" % _wire_bad)
check(gw.PR.FromWire("?q") == "unknown", "protocol 3: an unknown reason this AllSet doesn't know reads as plain unknown")
decoded = gw.PR.DecodeFingerprints("a=k7Qx2m,t=?s,Z=abcdef,r=1_14")
check(dict(decoded.items()) == {"addons": "k7Qx2m", "unspentTalentPoints": "unknown-secret", "reagents": "1_14"},
      "protocol 3: fingerprints read by key into item names; a key this AllSet doesn't know is left out %r"
      % dict(decoded.items()))

# W2. A check: one query, the answers are hellos that carry its id, from the sender's short id
w3a = World(addon_party()[:3])
w3a.check(LEAD)
q3 = [m for _, m, _ in w3a.sent if is_query(m)]
ans3 = {s_: m for s_, m, _ in w3a.sent if is_answer(m)}
check(len(q3) == 1 and set(ans3) == {"Borin Stonehand", "Cira Moonwhisper"}
      and all(wire(m)[1]["checkId"] == wire(q3[0])[1]["checkId"] for m in ans3.values()),
      "protocol 3: each answer is a hello carrying the query's id %r" % list(ans3.values()))
check(not any(m.startswith("A;") for _, m, _ in w3a.sent), "protocol 3: no A messages any more")
check(wire(ans3["Borin Stonehand"])[1]["id"] == w3a.guid("Borin Stonehand")[-8:]
      and w3a.guid("Borin Stonehand") not in ans3["Borin Stonehand"],
      "protocol 3: the sender is the last 8 characters of its GUID, not the whole GUID: " + ans3["Borin Stonehand"])
check(set(fps_of(ans3["Borin Stonehand"])) == {"addons", "unspentTalentPoints", "space", "equipment", "durability", "food", "maxima",
                                            "bagList", "bagContents", "foodList", "pawn", "trainer", "spells", "weaponSkills",
                                            "talents", "quests", "questList", "questsDone", "framerate", "network",
                                            "experience", "hearthstone", "mail", "language"},
      "protocol 3: a warrior's answer has every item but the hunter's and the reagent classes' %r" % fps_of(ans3["Borin Stonehand"]))
check(w3a.look(LEAD, "Borin Stonehand") == "installed" and mismatches(w3a, LEAD) == [],
      "protocol 3: the leader holds every row after the check")
lat = w3a.g(LEAD).PR.net.answer
check(lat.n == 2, "protocol 3: the answers are timed as answers, not taken for hellos (%d)" % lat.n)
w3a.fire("Borin Stonehand", "GROUP_JOINED"); w3a.run(3)
hellos = [m for s_, m, _ in w3a.sent if is_hello(m) and s_ == "Borin Stonehand"]
check(hellos and wire(hellos[-1])[1]["version"] == "1" and fps_of(hellos[-1]) == fps_of(ans3["Borin Stonehand"]),
      "protocol 3: a hello has no check id, the version and every fingerprint: %r" % hellos[-1:])

# W3. A loot: the F message names only the items that changed; the leader keeps everything else it holds
w3b = World(bag_party())
w3b.fire("Borin Stonehand", "PLAYER_ENTERING_WORLD", True, False); w3b.run(4)
w3b.check(LEAD)
w3b.now += 200; w3b.run(0)
start = len(w3b.sent)
w3b.g("Borin Stonehand").BAGS[0].free = 1; w3b.fire("Borin Stonehand", "BAG_UPDATE_DELAYED"); w3b.run(3)
f3 = [m for s_, m, _ in w3b.sent[start:] if is_kind(m, "F")]
check(len(f3) == 1 and "space" in fps_of(f3[0]) and "addons" not in fps_of(f3[0]) and "equipment" not in fps_of(f3[0])
      and "unspentTalentPoints" not in fps_of(f3[0]),
      "protocol 3: after a loot the F message names only what changed %r" % f3)
check(f3 and len(f3[0]) <= 100, "protocol 3: that F message is short (%d bytes)" % (len(f3[0]) if f3 else 0))
borin3 = w3b.guid("Borin Stonehand")
check(all(w3b.g(LEAD).PR.RowStatus(borin3, it) == "here" for it in ("addons", "equipment", "space", "food")),
      "protocol 3: items an F message doesn't name stay as they were, the changed one arrives")
check(w3b.row(LEAD, "Borin Stonehand", "space")[0].free == 11,
      "protocol 3: the leader holds the new bag space")
# The F message lost: the next hello carries every fingerprint and makes it good
w3b.now += 200; w3b.run(0)
start = len(w3b.sent)
w3b.net["loss"] = 1.0
w3b.g("Borin Stonehand").BAGS[0].free = 0; w3b.fire("Borin Stonehand", "BAG_UPDATE_DELAYED"); w3b.run(3)
w3b.net["loss"] = 0
w3b.run(70)
check(w3b.row(LEAD, "Borin Stonehand", "space")[0].free == 10 and mismatches(w3b, LEAD) == [],
      "protocol 3: an F message lost: the heartbeat's hello makes it good within a minute")

# W4. The overflow of protocol 2 (a hunter's answer over 255 bytes once short values are secret in an encounter): every
# inline value secret, on a real version string, and the answer still leaves in one message the leader understands
p3c = pet_party()
w3c = World(p3c, version="0.104-alpha")
DAXW = "Dax Ironfoot"
w3c.clients[DAXW].execute("""
    for _, it in ipairs(PR.ITEMS) do if it.inline then it.read = function() return "unknown-secret" end end end
    PR.RefreshOwnRows()""")
try:
    w3c.check(LEAD)
    ok3c = True
except Exception as e:  # the fake client raises on a message over 255 bytes, as the game refuses one
    ok3c = str(e)
ans3c = [m for s_, m, _ in w3c.sent if is_answer(m) and s_ == DAXW]
check(ok3c is True and len(ans3c) == 1 and len(ans3c[0]) <= 255,
      "protocol 3: a hunter with every short value secret answers in one message of at most 255 bytes (%r, %r)"
      % (ok3c, [len(m) for m in ans3c]))
check(ans3c and fps_of(ans3c[0]).get("reagents") == "unknown-secret" and ",r=?s" in ans3c[0],
      "protocol 3: secret travels as ?s: %r" % ans3c[:1])
o = w3c.open(LEAD, DAXW)
check(V(o, "Talents/Unspent talent points").startswith("Unknown"), "protocol 3: the leader shows the secret value as unknown")
check(re.search(r"Dax Ironfoot = [^;]*· secret value", w3c.sync(LEAD)) is not None,
      "protocol 3: and why, in the sync report: " + w3c.sync(LEAD))

# W5. Room to grow: with 6 more items (the town and door checks to come; 8 until 9 Dec 2026, when experience,
# the Hearthstone and mail took the room of two), a hunter's longest answer still fits in one message; with 30 more, nothing goes over 255 bytes and the leader still hears every fingerprint
# Keys no item has (E, H and M are experience, hearthstone and mail since 9 Dec 2026; 1 the talent trees)
EXTRA_KEYS = "ABCDFqIJKLNOPQRSTUVWXYZ0256789"   # q: retired (equipment until 11 Dec 2026), G taken


def extra_items(w, names, n, inline):
    letters = EXTRA_KEYS
    for name in names:
        w.clients[name].execute("""
            for i = 1, %d do
                local key = (%r):sub(i, i)
                local item = { name = "extra" .. key, key = key, inline = %s,
                               read = function() return %s end, decode = function(v) return v end }
                table.insert(PR.ITEMS, item); PR.IndexItems()
            end
            PR.RefreshOwnRows()""" % (n, letters, "true" if inline else "false",
                                       '"unknown-secret"' if inline else '"value of " .. key'))


w3d = World(pet_party(), version="0.104-alpha")
w3d.clients[DAXW].execute("""
    for _, it in ipairs(PR.ITEMS) do if it.inline then it.read = function() return "unknown-secret" end end end""")
extra_items(w3d, list(w3d.clients), 4, False)     # 6 until 10 Dec 2026: questsDone took one, fight one on 22 Dec 2026
w3d.check(LEAD)
mine = [m for s_, m, _ in w3d.sent if s_ == DAXW and (is_answer(m) or is_kind(m, "F"))]
check(len(mine) == 1 and is_answer(mine[0]) and len(mine[0]) <= 255,
      "protocol 3: room for 4 more items: the longest answer is still one message (%r)" % [len(m) for m in mine])
w3e = World(pet_party(), version="0.104-alpha")
extra_items(w3e, list(w3e.clients), 30, False)
try:
    w3e.slash(LEAD, ""); w3e.run(5)
    w3e.fire(DAXW, "GROUP_JOINED"); w3e.run(5)
    ok3e = True
except Exception as e:
    ok3e = str(e)
dax3 = w3e.guid(DAXW)
heard = [n for n in ("extra" + c for c in EXTRA_KEYS[:30])
         if w3e.g(LEAD).PR.CacheEntry(dax3, n) and w3e.g(LEAD).PR.CacheEntry(dax3, n).heard]
check(ok3e is True and all(len(m) <= 255 for _, m, _ in w3e.sent),
      "protocol 3: with 30 more items no message is over 255 bytes (%r)" % ok3e)
# Dax has AllSet: "broken" once his rows are in (pet_party's Dax breaks a rule), "checking" while a row a rule reads is
# on its way (PR.RuleRowPending, 6 Dec 2026; "installed" before, a pass on rows not seen)
check(len(heard) == 30 and w3e.look(LEAD, DAXW) in ("checking", "broken"),
      "protocol 3: fingerprints that don't fit in one message follow in the next; the leader hears all 30 (%d)" % len(heard))

# W6. An AllSet before protocol 3 (0.104-alpha, protocol 2) in the group, its messages exactly as it sent them: its
# layout has no sender id, so they are ignored without harm (Holger, 5 Dec 2026: no AllSet runs it any more). Its
# player is No AllSet; nothing is asked of them.
w3f = World(addon_party()[:3])
w3f.clients.pop("Cira Moonwhisper")
cira3 = w3f.guid("Cira Moonwhisper")
old_hello = ("H;2;0.104-alpha;%s;addons=k7Qx2m,unspentTalentPoints=0,space=Zm81cQ,equipment=p0Lr4T,food=Hq3vXa,"
             "bagList=bT9wQe,bagContents=Uc2nRk,foodList=y8MdPs,pawn=0,trainer=x,spells=Wv5kJh" % cira3)
w3f.g(LEAD).FIRE("CHAT_MSG_ADDON", "AllSet", old_hello, "PARTY", "Cira Moonwhisper")
w3f.slash(LEAD, ""); w3f.run(1)
qid = wire([m for _, m, _ in w3f.sent if is_query(m)][-1])[1]["checkId"]
w3f.g(LEAD).FIRE("CHAT_MSG_ADDON", "AllSet", "A;%s;2;0.104-alpha;%s;%s" % (qid, cira3, old_hello.split(";", 4)[4]), "PARTY",
                 "Cira Moonwhisper")
w3f.run(3.5)
check(w3f.look(LEAD, "Cira Moonwhisper") == "missing" and w3f.g(LEAD).PR.Get(cira3, "allset.protocol") is None,
      "before protocol 3: its messages are ignored, its player No AllSet")
check(not any(is_kind(m, "K") and cira3[-8:] in m for _, m, _ in w3f.sent), "before protocol 3: nothing is asked of it")
check(w3f.look(LEAD, "Borin Stonehand") == "installed", "before protocol 3: the others are checked as usual")
