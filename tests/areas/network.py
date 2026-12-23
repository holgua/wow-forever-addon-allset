"""Network and cache corner cases: leader changes, raids, rejoins, realms, loading screens, combat, clock jumps

Run alone: python tests/run_tests.py network   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

# ---------------------------------------------------------------------------
# Network and cache corner cases: what happens in real groups
# ---------------------------------------------------------------------------
# C1. The leader changes mid-run: a player who never checked becomes the checker. Their cache held fingerprints only;
# the first check asks for every row, and they see what the old leader sees.
c1 = World(addon_party())
c1.require(LEAD, "BugSack"); c1.check(LEAD)
turn_on(c1, CIRA, "BugGrabber"); c1.run(5)          # an F message: the leader asks, the row comes to everyone
check(c1.g(BORIN).PR.RowStatus(c1.guid(CIRA), "addons") == "here", "leader change: before, Borin holds the new row too")
c1.require(BORIN, "BugSack"); c1.check(BORIN)
check(looks(c1, BORIN) == looks(c1, LEAD) == TRUTH, "leader change: the new leader sees what the old one sees %r"
      % looks(c1, BORIN))
check(mismatches(c1, BORIN) == [] and mismatches(c1, LEAD) == [], "leader change: both hold every row as it is now %r"
      % mismatches(c1, BORIN))
# A leader who joined last checks at once, before any hello reached them
c1.members[4] = dict(name="Fen Ashgrove", cls="MAGE", addon=True, online=True, guid="Player-1-00000099", map="Westfall",
                     addons={"BugSack": "loaded"})       # Fen takes the offline Eli's place
add_client(c1, "Fen Ashgrove"); roster_update(c1)
c1.require("Fen Ashgrove", "BugSack"); c1.check("Fen Ashgrove")
fen_truth = {LEAD: "installed", BORIN: "installed", CIRA: "broken", DAX: "missing", "Fen Ashgrove": "installed"}
check(looks(c1, "Fen Ashgrove") == fen_truth and mismatches(c1, "Fen Ashgrove") == [],
      "leader change: a leader who joined last sees everyone %r" % looks(c1, "Fen Ashgrove"))

# C2. The party becomes a raid and a player moves to another subgroup: unit ids change (party2 becomes raid4), the group
# channel changes (PARTY reaches only your own subgroup in a raid). An F message waiting in the queue goes to the raid.
c2 = World(addon_party()[:3] + [dict(name="Fen Ashgrove", cls="MAGE", addon=True, map="Westfall", addons={"BugSack": "loaded"})])
c2.require(LEAD, "BugSack"); c2.check(LEAD)
c2.g(CIRA).LOCKDOWN = True
turn_on(c2, CIRA, "BugSack"); c2.run(3)               # her F waits in her queue, still meant for the party
c2.raid = True
cira2 = c2.members.pop(2)
cira2["subgroup"] = 2
c2.members.append(cira2)                              # raid order: Cira is raid4 now, alone in group 2
for m in c2.members[:3]:
    m["subgroup"] = 1
roster_update(c2); c2.run(1)
c2.g(CIRA).LOCKDOWN = False; c2.run(5)
check(c2.look(LEAD, CIRA) == "installed", "raid: the F message queued in the party reaches the leader in the raid")
check(all(ch == "RAID" for s_, m, ch in c2.sent if s_ == CIRA and m[0] == "F"), "raid: it went out on RAID")
o = c2.open(LEAD, CIRA)
check(o and o["name"] == CIRA and "Druid" in o["sub1"], "raid: her panel opens: %r" % (o and o["sub1"]))
c2.check(LEAD)
check(looks(c2, LEAD) == {LEAD: "installed", BORIN: "installed", CIRA: "installed", "Fen Ashgrove": "installed"}
      and mismatches(c2, LEAD) == [], "raid: a check reaches every subgroup %r" % looks(c2, LEAD))
check(c2.g(LEAD).PR.Get(c2.guid(CIRA), "game.unit") == "raid4", "raid: the cache follows her to raid4")

# C3. A player leaves and rejoins within seconds: the cache forgets her and builds her again with one automatic check
c3 = World(addon_party()[:4])
c3.require(LEAD, "BugSack"); c3.slash(LEAD, ""); c3.run(15)
p_before = len(c3.prints(LEAD))
q_before = len([1 for _, m, _ in news(c3.sent) if is_query(m)])
gone = c3.members.pop(2); roster_update(c3); c3.run(2)
check(c3.g(LEAD).PR.players[c3.guid(CIRA)] is None, "leave: the cache forgets her")
c3.members.insert(2, gone); roster_update(c3); c3.fire(CIRA, "GROUP_JOINED"); c3.run(20)
check(looks(c3, LEAD) == {LEAD: "installed", BORIN: "installed", CIRA: "broken", DAX: "missing"}
      and mismatches(c3, LEAD) == [], "rejoin: she is judged again, every row back %r" % looks(c3, LEAD))
check(len([1 for _, m, _ in news(c3.sent) if is_query(m)]) == q_before + 1, "rejoin: one automatic check")
check(len(c3.prints(LEAD)) == p_before, "rejoin: no chat line about her %r" % c3.prints(LEAD)[p_before:])

# C4. Players from other realms, and two players with the same name: told apart by GUID, whispered as Name-Realm.
# Their GUIDs end the same, so an ask for one is an ask for both: each row still lands with its owner.
c4 = World([dict(name="Arin Lightbringer", cls="PALADIN", addon=True, addons={"BugSack": "loaded"}),
            dict(name="Borin Stonehand", cls="WARRIOR", addon=True, realm="ArgentDawn", guid="Player-11-0000BEEF",
                 addons={"BugSack": "loaded"}),
            dict(name="Borin Stonehand", cls="WARRIOR", addon=True, realm="Silvermoon", guid="Player-22-0000BEEF",
                 addons={"BugSack": "disabled"})])
c4.require(LEAD, "BugSack"); c4.check(LEAD)
AD, SM = "Borin Stonehand-ArgentDawn", "Borin Stonehand-Silvermoon"
check(looks(c4, LEAD) == {LEAD: "installed", AD: "installed", SM: "broken"} and mismatches(c4, LEAD) == [],
      "realms: same name, each judged on their own row %r" % looks(c4, LEAD))
check(c4.last(LEAD)["broken"] == [SM], "realms: chat names the player with the realm %r" % c4.last(LEAD)["broken"])
check({ch for _, m, ch in c4.sent if m[0] == "I"} == {"PARTY"}
      and not any(m.endswith("0000BEEF,0000BEEF") for _, m, _ in c4.sent)
      and c4.g(AD).PR.Get(c4.guid(LEAD), "game.name") == "Arin Lightbringer", "realms: rows go to the group, the shared id asked for once")
o = c4.open(LEAD, SM)
check(o and o["name"] == SM and c4.row(LEAD, SM, "addons")[0].byName["bugsack"] == "O",
      "realms: the panel shows the right one, with her own add-ons row")

# C5. Loading screens: a player behind one misses every message. A check, an ask or a row sent meanwhile is made good:
# the query is asked again, the hello after the loading screen brings the asks back, even right after joining.
c5 = World(addon_party()[:3])
c5.require(LEAD, "BugSack")
c5.fire(BORIN, "GROUP_JOINED"); c5.run(3.1)          # Borin's hello: just sent
c5.loading.add(BORIN)
c5.check(LEAD)
check(c5.look(LEAD, BORIN) == "missing", "loading screen: no answer within 3 s")
c5.loading.discard(BORIN); c5.fire(BORIN, "PLAYER_ENTERING_WORLD"); c5.run(15)
check(looks(c5, LEAD) == {LEAD: "installed", BORIN: "installed", CIRA: "broken"} and mismatches(c5, LEAD) == [],
      "loading screen: after it, Borin answers and every row arrives %r" % looks(c5, LEAD))
# An ask sent while the owner is loading
c5b = World(addon_party()[:3])
c5b.require(LEAD, "BugSack"); c5b.slash(LEAD, ""); c5b.run(0.2)
c5b.loading.add(CIRA); c5b.run(2)
check(c5b.g(LEAD).PR.RowStatus(c5b.guid(CIRA), "addons") == "pending", "loading screen: the ask went unheard")
c5b.loading.discard(CIRA); c5b.fire(CIRA, "PLAYER_ENTERING_WORLD"); c5b.run(5)
check(mismatches(c5b, LEAD) == [] and c5b.look(LEAD, CIRA) == "broken" and stuck(c5b, LEAD) == (0, 0, 0),
      "loading screen: her hello brings the ask back, every row arrives %r" % mismatches(c5b, LEAD))

# C6. Combat and encounters. The game hides names and GUIDs: a roster update forgets nobody and names stay. A row asked
# for in an encounter is whispered to the name from the cache. Messages blocked for a whole boss fight (90 s) still go out.
c6 = World(addon_party()[:3])
c6.require(LEAD, "BugSack"); c6.check(LEAD)
for n in c6.clients:
    c6.g(n).SECRET_UNITS = True
c6.fire(LEAD, "GROUP_ROSTER_UPDATE"); c6.run(1)
check(len(list(c6.g(LEAD).PR.players.keys())) == 3 and looks(c6, LEAD) == {LEAD: "installed", BORIN: "installed", CIRA: "broken"},
      "encounter: secret GUIDs forget nobody %r" % looks(c6, LEAD))
for n in c6.clients:
    c6.g(n).SECRET_UNITS = "names"
c6.fire(LEAD, "GROUP_ROSTER_UPDATE"); c6.fire(CIRA, "GROUP_ROSTER_UPDATE"); c6.run(1)
o = c6.open(LEAD, CIRA)
check(o and o["name"] == CIRA and o["level"] == "19" and o["sub1"].startswith("|cff") and o["sub2"] == "Stormwind City",
      "encounter: secret names, levels and maps leave the known ones %r" % ((o["level"], o["sub1"], o["sub2"]) if o else None,))
turn_on(c6, CIRA, "BugSack"); c6.run(5)
check(c6.look(LEAD, CIRA) == "installed", "encounter: Cira's row is whispered to the leader's name from her cache")
for n in c6.clients:
    c6.g(n).SECRET_UNITS = False
c6.g(BORIN).LOCKDOWN = True
for _slot in (1, 3, 5, 7, 8, 16):   # head, shoulders, chest, legs, feet and main hand broken: Condition red
    c6.g(BORIN).DURABILITY[_slot][1] = 0
c6.fire(BORIN, "UPDATE_INVENTORY_DURABILITY"); c6.run(90)
check(c6.look(LEAD, BORIN) == "installed", "boss fight: Borin's F message is blocked")
c6.g(BORIN).LOCKDOWN = False; c6.run(5)
check(c6.look(LEAD, BORIN) == "broken", "boss fight: after 90 s blocked, the F message still goes out")

# C6b. Everything secret at once. The fake client's secrets are as strict as the game's (5 Dec 2026): type() gives the
# real type, and arithmetic, ordering, indexing or calling one is an error. Every panel, tab and badge still draws.
c6b = World(addon_party()[:3])
c6b.require(LEAD, "BugSack"); c6b.check(LEAD)
g6b = c6b.g(LEAD)
_sec = c6b.clients[LEAD].execute("""
    local function errs(f) return not pcall(f) end
    return type(SECRET) == "number", type(SECRET_STRING) == "string", type(SECRET_BOOL) == "boolean",
        errs(function() return SECRET + 1 end), errs(function() return SECRET < 1 end),
        errs(function() return SECRET_STRING.x end), issecretvalue("a" .. SECRET_STRING) and issecretvalue(SECRET)""")
check(tuple(_sec) == (True,) * 7,
      "fake client: a secret has its real type, arithmetic, ordering and indexing are errors, concatenating gives a "
      "secret string %r" % (tuple(_sec),))
g6b.SECRET_UNITS = True; g6b.HEALTH_SECRET = True; g6b.MANA_SECRET = True
_err6b = []
try:
    c6b.fire(LEAD, "GROUP_ROSTER_UPDATE"); c6b.run(2)
    for _m in (LEAD, BORIN, CIRA):
        g6b.PR.ShowDetailsPanel(c6b.guid(_m)); g6b.TICK()
        c6b.details(LEAD); c6b.sync(LEAD)
        g6b.TICK()
    c6b.run(5)
except Exception as e:  # a Lua error in AllSet
    _err6b.append(str(e)[:400])
check(_err6b == [] and len(list(g6b.PR.players.keys())) == 3,
      "encounter: names, GUIDs, levels, maps, health and mana all secret: the panel draws, the sync report works %r" % (_err6b,))

# C7. A disconnect and reconnect within seconds: the game never shows them offline, their AllSet restarts. Rows
# that were asked for meanwhile come with the hello; no chat line, the state stays.
c7 = World(addon_party()[:3])
c7.require(LEAD, "BugSack"); c7.slash(LEAD, ""); c7.run(0.2)
del c7.clients[BORIN]; c7.run(2)
add_client(c7, BORIN); c7.fire(BORIN, "PLAYER_ENTERING_WORLD"); c7.run(15)
check(mismatches(c7, LEAD) == [] and stuck(c7, LEAD) == (0, 0, 0), "reconnect: every row arrives %r" % mismatches(c7, LEAD))
check(c7.look(LEAD, BORIN) == "installed", "reconnect: Borin has AllSet")

# C7b. A login in the game's real order: the group arrives after PLAYER_ENTERING_WORLD. It is this client's arrival,
# not five players joining: the client's own check at 3 to 6 s (it waited 12 to 15 s before)
c7b = World(addon_party()[:4])
c7b.slash(LEAD, ""); c7b.run(30)
del c7b.clients[BORIN]; c7b.run(2)
add_client(c7b, BORIN, late_roster=True)
c7b.fire(BORIN, "PLAYER_ENTERING_WORLD", True, False); c7b.run(1)
c7b.sync_roster(); c7b.fire(BORIN, "GROUP_ROSTER_UPDATE")
n0 = len(c7b.sent)
c7b.run(7)
gb = c7b.g(BORIN)
check([s for s, m, _ in c7b.sent[n0:] if is_query(m, True)] == [BORIN] and gb.PR.check,
      "login, group reported late: Borin's own check within 7 s")
c7b.run(10)
check(all(c7b.look(BORIN, key_of(m)) in ("installed", "missing", "broken") for m in c7b.members),
      "login, group reported late: Borin sees everyone: %r" % {key_of(m): c7b.look(BORIN, key_of(m)) for m in c7b.members})

# C8. Two checks at the same time, and one starting while the other's rows are still arriving
c8 = World(addon_party())
c8.require(LEAD, "BugSack"); c8.require(BORIN, "Details")
c8.slash(LEAD, ""); c8.slash(BORIN, ""); c8.run(1); c8.slash(CIRA, ""); c8.run(15)
check(looks(c8, LEAD) == TRUTH and looks(c8, BORIN)[CIRA] == "broken" and looks(c8, CIRA)[BORIN] == "installed",
      "overlapping checks: each leader judges with their own list %r %r" % (looks(c8, LEAD), looks(c8, BORIN)))
check(all(mismatches(c8, n) == [] for n in (LEAD, BORIN, CIRA)), "overlapping checks: everyone holds every row")
check(refused(c8) == 0, "overlapping checks: nothing refused by the throttle")

# C9. A row changes while it is on its way in parts: an older and a newer version arrive mixed up. Both complete; the
# older one never replaces the newer one, and nothing is left half arrived.
c9 = World([dict(name="Arin Lightbringer", cls="PALADIN", addon=True),
            dict(name="Borin Stonehand", cls="WARRIOR", addon=True, addons={n: "loaded" for n in LONG})])
c9.check(LEAD)
gb9, ga9 = c9.g(BORIN), c9.g(LEAD)
old = list(gb9.PR.RowMessages("addons", gb9.PR.OwnRow("addons")).values())
for a in gb9.ADDONS.values():
    if a.folder == LONG[3]:
        a.state = "disabled"
gb9.PR.RefreshOwnRows("addons"); gb9.PR.StoreOwnRows()
new = list(gb9.PR.RowMessages("addons", gb9.PR.OwnRow("addons")).values())
check(len(old) == 3 and len(new) == 3, "parts: the row comes in 3 parts")
ga9.PR.OnFingerprints(c9.guid(BORIN), ga9.PR.DecodeFingerprints(gb9.PR.OwnFingerprints()), True)   # the F message
for msg in [old[0], new[0], old[1], new[1], new[2], old[2]]:
    ga9.FIRE("CHAT_MSG_ADDON", "AllSet", msg, "WHISPER", BORIN)
check(mismatches(c9, LEAD) == [] and ga9.PR.RowsArriving() == 0,
      "parts: mixed up, the newer value is held, nothing half arrived %r" % mismatches(c9, LEAD))
row9 = ga9.PR.Row(c9.guid(BORIN), "addons")
check(row9 and row9.byName[LONG[3].lower()] == "O", "parts: the value is the newer one, whole")
broken = new[1].replace(LONG[5], LONG[6])
ga9.FIRE("CHAT_MSG_ADDON", "AllSet", new[0], "WHISPER", BORIN)
ga9.FIRE("CHAT_MSG_ADDON", "AllSet", broken, "WHISPER", BORIN)
ga9.FIRE("CHAT_MSG_ADDON", "AllSet", new[2], "WHISPER", BORIN)
row9 = ga9.PR.Row(c9.guid(BORIN), "addons")
check(row9 and row9.byName[LONG[5].lower()] == "L", "parts: a part that doesn't fit the fingerprint is "
      "thrown away")
ga9.FIRE("CHAT_MSG_ADDON", "AllSet", old[0], "WHISPER", BORIN)          # a stray part of the old version, late
c9.run(31)
check(ga9.PR.RowsArriving() == 0, "parts: a row that stops arriving is forgotten after 30 s")
# A row that goes back to a value it had before (an item put on and taken off again; Holger, 8 Dec 2026): its
# fingerprint was announced before, but now it is the newest, so it is taken, not dropped as an older one
for a in gb9.ADDONS.values():
    if a.folder == LONG[3]:
        a.state = "loaded"
gb9.PR.RefreshOwnRows("addons"); gb9.PR.StoreOwnRows()
check(list(gb9.PR.RowMessages("addons", gb9.PR.OwnRow("addons")).values()) == old,
      "back again: the row is the one of two changes ago, its fingerprint too")
ga9.PR.OnFingerprints(c9.guid(BORIN), ga9.PR.DecodeFingerprints(gb9.PR.OwnFingerprints()), True)   # the F message
for msg in old:
    ga9.FIRE("CHAT_MSG_ADDON", "AllSet", msg, "WHISPER", BORIN)
row9 = ga9.PR.Row(c9.guid(BORIN), "addons")
check(mismatches(c9, LEAD) == [] and ga9.PR.RowStatus(c9.guid(BORIN), "addons") == "here"
      and row9.byName[LONG[3].lower()] == "L",
      "back again: the row with a fingerprint announced before is taken once it is the newest %r"
      % mismatches(c9, LEAD))

# C10. Fingerprint collisions. Two values with the same fingerprint would hide a change for good, so the fingerprint has
# 36 bits and every small change to a row (a count or durability point up or down, one add-on's state) gives a new one.
gf = c9.g(LEAD)
FP = gf.PR.Fingerprint
seen, coll = {}, 0
for a in range(0, 41):
    for b in range(0, 41):
        for c in range(0, 41):
            v = "%d,%d,%d" % (a, b, c)
            f = FP(v)
            if f in seen and seen[f] != v:
                coll += 1
            seen[f] = v
check(coll == 0, "fingerprints: every food row from 0,0,0 to 40,40,40 has its own (%d collisions in %d)" % (coll, len(seen)))
base = [(1, 52, 60), (3, 40, 50), (5, 18, 100), (7, 60, 75), (8, 33, 40), (10, 0, 35), (16, 80, 105), (17, 70, 85)]
near = 0
for i in range(len(base)):
    for j in range(len(base)):
        for di in range(-5, 6):
            for dj in range(-5, 6):
                if (di, dj) == (0, 0) or (i == j and di + dj == 0):
                    continue
                vals = [list(x) for x in base]
                vals[i][1] = max(0, vals[i][1] + di)
                vals[j][1] = max(0, vals[j][1] + dj)
                orig = ",".join("%d:%d:24:%d/%d" % (x[0], 50000 + x[0], x[1], x[2]) for x in base)
                changed = ",".join("%d:%d:24:%d/%d" % (x[0], 50000 + x[0], x[1], x[2]) for x in vals)
                if changed != orig and FP(changed) == FP(orig):
                    near += 1
check(near == 0, "fingerprints: no change of one or two durability values collides (%d)" % near)
row = ",".join("%s:L" % n for n in LONG)
check(all(FP(row) != FP(row.replace(n + ":L", n + ":" + x)) for n in LONG for x in "OVDBE"),
      "fingerprints: one add-on's state changed always gives a new fingerprint")

# C11. Different protocols in one group, as during a release: an AllSet with a newer protocol is shown as such (not
# "older", nothing for its player to do); a newer AllSet on protocol 3 with an item this one doesn't know works as usual
c11 = World(addon_party()[:3])
c11.clients[BORIN].execute("PR.PROTOCOL = 4")
c11.clients[CIRA].execute('''
    local item = { name = "townCheck", key = "z", read = function() return "Goldshire" end, decode = function(v) return v end }
    table.insert(PR.ITEMS, item); PR.IndexItems()
    PR.RefreshOwnRows()''')
c11.check(LEAD)
o = c11.open(LEAD, BORIN)
check(V(o, "System/AddOns") == "Unknown, newer AllSet" and c11.row(LEAD, BORIN, "addons")[1] == "newer",
      "protocols: a newer protocol is Unknown, newer AllSet %r" % o["rows"])
# AddOns "Unknown, newer AllSet" break the add-ons rule, list or not
check(c11.look(LEAD, BORIN) == "broken", "protocols: a newer AllSet's AddOns break the rule")
c11.require(LEAD, "BugSack")
check(c11.look(LEAD, BORIN) == "broken" and c11.last(LEAD) is not None, "protocols: required add-ons can't be judged")
c11.check(LEAD)
check(not any(is_kind(m, "K") and wire(m)[1]["item"] == "?z" for _, m, _ in c11.sent) and [x for x in mismatches(c11, LEAD) if x[0] == CIRA] == []
      and c11.look(LEAD, CIRA) == "broken", "protocols: an item this AllSet doesn't know is ignored, the rest works")

# C12. Clock jumps: the leader's computer sleeps for 2 minutes right after /allset. Every timer runs at once when it wakes,
# before the answers that waited for it: they arrive late and correct the result. Nobody is taken for silent.
c12 = World(addon_party()[:3])
c12.require(LEAD, "BugSack"); c12.suspend(LEAD); c12.g(LEAD).SlashCmdList.ALLSET(""); c12.run(120)
c12.resume(LEAD); c12.run(15)
check(looks(c12, LEAD) == {LEAD: "installed", BORIN: "installed", CIRA: "broken"} and mismatches(c12, LEAD) == [],
      "clock jump: the late answers correct the result %r" % looks(c12, LEAD))
check(c12.last(LEAD)["installed"] == 3, "clock jump: the summary too")
q12 = len([1 for _, m, _ in c12.sent if is_query(m)])
c12.suspend(LEAD); c12.run(400); c12.resume(LEAD); c12.run(5)
check(len([1 for _, m, _ in c12.sent if is_query(m)]) == q12 and looks(c12, LEAD)[BORIN] == "installed",
      "clock jump: after 6 min asleep nobody is taken for silent")
# A member's computer sleeps with an F message waiting: it goes out when it wakes, even after more than a minute
c12.g(CIRA).LOCKDOWN = True
turn_on(c12, CIRA, "BugSack"); c12.run(3); c12.suspend(CIRA); c12.run(120)
c12.g(CIRA).LOCKDOWN = False; c12.resume(CIRA); c12.run(5)
check(c12.look(LEAD, CIRA) == "installed", "clock jump: the F message waiting on a sleeping computer still goes out")

# C13. The watch (Holger, 6 Dec 2026: "one player looks at the status panel of another player: they want to see changes
# instantly"). An open details panel says whom it shows (W); that player's AllSet sends its changes within 2 s instead
# of 30 s, and the rows right after them, nobody asks. The lease ends by itself 75 s after the last W: nothing has to
# arrive for it to end.
def watches(w, start, sender=LEAD):
    return [wire(m)[1] for s_, m, _ in w.sent[start:] if s_ == sender and m.startswith("W;")]


p13 = details_party()
p13[1]["contents"] = {0: {1: [4542, 9], 2: [3220, 9]}}
c13 = World(p13)
c13.check(LEAD); c13.settle(); c13.run(70)              # past everyone's first hello: F messages may follow it
gb13, gl13 = c13.g(BORIN), c13.g(LEAD)
B13 = c13.guid(BORIN)
check(not gb13.PR.Watched(), "watch: nobody watches before a panel opens")
start = len(c13.sent)
gl13.PR.ShowDetailsPanel(B13); play(c13, LEAD, 1)
w13 = watches(c13, start)
check(len(w13) == 1 and w13[0]["ids"] == B13[-8:] and w13[0]["items"] == "b" and gb13.PR.Watched(),
      "watch: the panel opens on Borin, one W names him and his Bags rows' list, his AllSet knows it is watched: %r"
      % w13)
_wb = c13.sync_rows(BORIN)["Now/Watched by"]
check(re.match(r"^1 player · lease ends in 7[45] s$", _wb), "watch: Borin's sync report says one player watches him: " + _wb)
# A change right after another one: watched, it goes out within 2 s, not when the 30 s are over
gb13.CONTENTS[0][1][2] = 8; c13.fire(BORIN, "BAG_UPDATE_DELAYED"); play(c13, LEAD, 2)
fp13 = gb13.PR.OwnRow("food").fp
t13 = c13.now
gb13.CONTENTS[0][1][2] = 7; c13.fire(BORIN, "BAG_UPDATE_DELAYED")
for _ in range(40):
    play(c13, LEAD, 0.25)
    if gl13.PR.RowFp(B13, "food") == gb13.PR.OwnRow("food").fp != fp13:
        break
check(gl13.PR.RowFp(B13, "food") == gb13.PR.OwnRow("food").fp != fp13 and c13.now - t13 <= 3.1,
      "watch: watched, a change 2 s after another one is on the leader's panel within 3 s (%.1f s)" % (c13.now - t13))
k13 = [m for s_, m, _ in c13.sent[start:] if is_kind(m, "K", "food")]
check(not k13, "watch: the food rows came right after their F messages, nobody asked for them %r" % k13)
# The Bags rows' list follows a change in the bags too while the panel shows him (223-alpha self test: fetched only on a
# hover, the list held was far behind the Bags row when the next hover came), unasked
start = len(c13.sent)
gb13.BAGS[0].free = gb13.BAGS[0].free - 1; c13.fire(BORIN, "BAG_UPDATE_DELAYED"); play(c13, LEAD, 4)
bl13 = gl13.PR.Row(B13, "bagList")
check(gl13.PR.RowStatus(B13, "bagList") == "here" and gl13.PR.RowFp(B13, "bagList") == gb13.PR.OwnRow("bagList").fp
      and sum(b.free for b in bl13.bags.values()) == gl13.PR.Row(B13, "space").free,
      "watch: watched, Borin's bag list follows the change in his bags and adds up to his Bags row")
k13 = [m for s_, m, _ in c13.sent[start:] if is_kind(m, "K", "bagList")]
check(not k13, "watch: the bag list came right after its F message, nobody asked for it", k13)
# Renewed every 30 s while the panel stays open: the lease never runs out
start = len(c13.sent)
play(c13, LEAD, 100, step=1)
w13 = watches(c13, start)
check(3 <= len(w13) <= 4 and all(x["ids"] == B13[-8:] for x in w13) and gb13.PR.Watched(),
      "watch: renewed every 30 s while the panel is open (%d W in 100 s), still watched" % len(w13))
# Another player's tab: one W names Cira, Borin's lease ends at once
start = len(c13.sent)
C13 = c13.guid(CIRA)
gl13.PR.ShowDetailsPanel(C13); play(c13, LEAD, 1)
w13 = watches(c13, start)
check(len(w13) == 1 and w13[0]["ids"] == C13[-8:] and not gb13.PR.Watched() and c13.g(CIRA).PR.Watched(),
      "watch: switching to Cira's tab is one W; Borin's lease ends at once, Cira's starts: %r" % w13)
# Closing the panel: one W naming nobody, the lease ends at once, and nothing more is sent
start = len(c13.sent)
gl13.PR.HideDetailsPanel(); play(c13, LEAD, 1)
w13 = watches(c13, start)
check(len(w13) == 1 and w13[0]["ids"] == "" and not c13.g(CIRA).PR.Watched(),
      "watch: closing the panel is one W naming nobody; the lease ends at once %r" % w13)
start = len(c13.sent)
c13.run(120)
check(watches(c13, start) == [], "watch: a closed panel sends nothing more")
# The closing W lost (the watcher behind a loading screen, a crash): the lease ends by itself 75 s after the last W
gl13.PR.ShowDetailsPanel(B13); play(c13, LEAD, 1)
check(gb13.PR.Watched(), "watch: watched again")
c13.loading.add(BORIN)                    # Borin hears nothing more: the closing W never arrives
gl13.PR.HideDetailsPanel(); play(c13, LEAD, 1)
c13.loading.discard(BORIN)
c13.run(60)
check(gb13.PR.Watched(), "watch: the closing W lost, the lease still runs 60 s later (75 s in all)")
c13.run(20)
check(not gb13.PR.Watched(), "watch: the closing W lost, the lease ends by itself 75 s after the last W")
# The watcher crashes (its timers stop, nothing more from it): the lease ends by itself
gl13.PR.ShowDetailsPanel(B13); play(c13, LEAD, 1)
c13.suspend(LEAD); c13.run(80)
check(not gb13.PR.Watched(), "watch: a watcher that stops sending (a crash, a sleeping computer): the lease ends after 75 s")
c13.resume(LEAD); play(c13, LEAD, 3)
check(gb13.PR.Watched(), "watch: the panel still open when the watcher wakes: watched again at once")
# The watcher goes offline: the roster scan ends the lease at once
c13.members[0]["online"] = False; c13.sync_roster(); c13.fire(BORIN, "UNIT_CONNECTION", "party1", False); c13.run(0.5)
check(not gb13.PR.Watched(), "watch: the watcher goes offline, the roster scan ends the lease at once")
c13.members[0]["online"] = True; c13.sync_roster(); c13.fire(BORIN, "UNIT_CONNECTION", "party1", True); c13.run(0.5)
# Borin reloads: his AllSet forgot its leases; the leader names him again as soon as it hears his hello
play(c13, LEAD, 31, step=1)
check(gb13.PR.Watched(), "watch: watched again after the next renewal")
gb13.PR.ForgetWatchers(c13.clients[BORIN].table_from({}))   # a reload forgets them
gb13.PR.SendHello()
play(c13, LEAD, 2)
check(gb13.PR.Watched(), "watch: after Borin's hello (a reload) the leader names him again at once")
# The leader goes AFK: no more renewals, a W naming nobody
start = len(c13.sent)
c13.members[0]["afk"] = True; c13.sync_roster(); play(c13, LEAD, 3)
w13 = watches(c13, start)
check(w13 and w13[-1]["ids"] == "" and not gb13.PR.Watched(), "watch: AFK, the watch ends at once: %r" % w13)
c13.members[0]["afk"] = False; c13.sync_roster(); play(c13, LEAD, 3)
check(gb13.PR.Watched(), "watch: back from AFK with the panel open, watched again")
# Inside a dungeon away is secret: the watch goes on, the mouse alone says idle
c13.clients[LEAD].execute("AFK_BEFORE = PR.GameAPI.UnitIsAFK; PR.GameAPI.UnitIsAFK = function() return SECRET_BOOL end")
start = len(c13.sent)
play(c13, LEAD, 65)
check(gb13.PR.Watched() and all(m["ids"] for m in watches(c13, start)), "watch: away kept secret: still watched")
c13.clients[LEAD].execute("PR.GameAPI.UnitIsAFK = AFK_BEFORE")
# 10 minutes without the mouse on the panel: the watch ends; the panel still updates at the usual speed
play(c13, LEAD, 600, step=5)
check(not gb13.PR.Watched() and gl13.AllSetDetailsPanel.shown,
      "watch: 10 minutes without the mouse on the panel, the watch ends (the panel stays open)")
gl13.PR.HideDetailsPanel(); play(c13, LEAD, 1)

# The windows: the talent and bag windows' rows are named in the W, and pushed when they change; bag contents at most
# every 6 s (3 to 5 parts each)
gl13.PR.ShowDetailsPanel(B13); play(c13, LEAD, 1)
gl13.PR.ToggleBagWindow(""); play(c13, LEAD, 3)
start = len(c13.sent)
check(gb13.PR.WatchedItems()["bagContents"], "watch: the bag window open, its row is named in the W")
for i in range(6):
    gb13.CONTENTS[0][2][2] = 8 - i; c13.fire(BORIN, "BAG_UPDATE_DELAYED"); play(c13, LEAD, 2)
parts = [wire(m)[1] for s_, m, _ in c13.sent[start:] if s_ == BORIN and is_kind(m, "I", "bagContents")]
rows13 = [p_ for p_ in parts if p_["part"].startswith("1/")]
play(c13, LEAD, 7)
check(2 <= len(rows13) <= 3 and gl13.PR.RowFp(B13, "bagContents") == gb13.PR.OwnRow("bagContents").fp,
      "watch: bag contents sent while the bag window shows them, at most every 6 s (%d in 12 s, six changes), the "
      "newest here once the 6 s are over" % len(rows13))
gl13.PR.HideDetailsPanel(); play(c13, LEAD, 1)

# Rows go out right after their F message only while another AllSet is in the group: alone with players without AllSet,
# nobody would take them
p13b = party()[:4]
for m in p13b[1:]:
    m["addon"] = False
c13b = World(p13b)
c13b.run(20)
g13b = c13b.g(LEAD)
start = len(c13b.sent)
g13b.BAGS[0].free = 3; c13b.fire(LEAD, "BAG_UPDATE_DELAYED"); c13b.run(40)
kinds13b = [kind_letter(m) for _, m, _ in news(c13b.sent[start:])]
check("I" not in kinds13b, "push: no other AllSet in the group, no row sent unasked %r" % kinds13b)

# C14. A change the minute's hello announces before its F message (Holger, 6 Dec 2026: the measurement showed asks for
# them): the row follows the hello unasked, as it follows an F message, and nobody asks for it
c14 = World(details_party())
c14.check(LEAD); c14.settle(); c14.run(70)
gb14, gl14 = c14.g(BORIN), c14.g(LEAD)
B14 = c14.guid(BORIN)
gb14.BAGS[0].free = 5; c14.fire(BORIN, "BAG_UPDATE_DELAYED"); c14.run(2)      # announced in an F message
gb14.BAGS[0].free = 4; c14.fire(BORIN, "BAG_UPDATE_DELAYED"); c14.run(1.5)    # the next F waits up to 30 s
start = len(c14.sent)
fp14 = gb14.PR.OwnRow("space").fp
check(gl14.PR.RowFp(B14, "space") != fp14, "hello push: setup, the leader doesn't hold Borin's newest space row yet")
gb14.PR.SendHello(); c14.run(3)
k14 = [m for _, m, _ in c14.sent[start:] if is_kind(m, "K", "space")]
check(gl14.PR.RowFp(B14, "space") == fp14 and not k14,
      "hello push: a hello announcing a change is followed by the row, nobody asks for it %r" % k14)

# C15. A row that arrives before the message announcing it (messages overtake each other; the owner sent it to an ask
# just before): kept for 30 s and applied when the announcement comes, nothing asked
c15 = World(details_party())
c15.check(LEAD); c15.settle(); c15.run(70)
gb15, gl15 = c15.g(BORIN), c15.g(LEAD)
B15 = c15.guid(BORIN)
gb15.BAGS[0].free = 2; gb15.PR.RefreshFrequentRows()
row15 = gb15.PR.OwnRow("space")
for msg in gb15.PR.RowMessages("space", row15).values():
    gl15.FIRE("CHAT_MSG_ADDON", "AllSet", msg, "PARTY", BORIN)
check(gl15.PR.RowFp(B15, "space") != row15.fp, "early row: setup, a row not yet announced isn't applied")
start = len(c15.sent)
gl15.PR.OnFingerprints(B15, gl15.PR.DecodeFingerprints(gb15.PR.OwnFingerprints()), True, False, True)   # its F message
c15.run(10)
check(gl15.PR.RowFp(B15, "space") == row15.fp and not [m for _, m, _ in c15.sent[start:] if is_kind(m, "K", "space")],
      "early row: applied when its F message comes, nothing asked")

# C16. A check takes a player for No AllSet (every answer of theirs lost), but their messages keep arriving: the
# leader asks them again, in a check of their own, and does not wait for their next hello
c16 = World(addon_party()[:3])
c16.check(LEAD); c16.settle(); c16.run(70)
c16.loading.add(BORIN)
c16.slash(LEAD, ""); c16.run(25)                                       # the check and its three asks again
check(c16.look(LEAD, BORIN) == "missing", "no answer: setup, Borin is taken for No AllSet")
c16.loading.discard(BORIN)
start = len(c16.sent)
gd16 = c16.g(BORIN).DURABILITY[5] or c16.g(BORIN).DURABILITY[1]   # a durability step: announced within 2 s
gd16[1] = gd16[1] // 2; c16.fire(BORIN, "UPDATE_INVENTORY_DURABILITY"); c16.run(6)
q16 = [wire(m)[1] for s_, m, _ in c16.sent[start:] if is_query(m)]
check(c16.look(LEAD, BORIN) != "missing" and q16 and q16[0]["ids"] == c16.guid(BORIN)[-8:],
      "no answer: his F message arrives, the leader asks him alone again, and he has AllSet %r %r"
      % (c16.look(LEAD, BORIN), q16))

# C17. The send queue's rarer ways (test coverage audit, 9 Dec 2026: no test reached them)
# A hello whose fingerprints don't fit in one message: the rest follow in F messages right after it, and the leader
# holds every row (forced with a smaller message size for Borin's AllSet; real hellos are about 170 bytes)
c17 = World(details_party()[:3])
c17.check(LEAD); c17.settle(); c17.run(70)
gb17 = c17.g(BORIN)
gb17.PR.MSG_MAX = 90
start = len(c17.sent)
c17.fire(BORIN, "PLAYER_ENTERING_WORLD", False, True); c17.run(10)
mine = [m for s_, m, _ in c17.sent[start:] if s_ == BORIN]
h17 = [i for i, m in enumerate(mine) if is_hello(m)]
check(h17 and len(mine) > h17[0] + 1 and is_kind(mine[h17[0] + 1], "F") and all(len(m) <= 90 for m in mine[h17[0]:h17[0] + 2])
      and len(fps_of(mine[h17[0]])) + len(fps_of(mine[h17[0] + 1])) >= len(fps_of(gb17.PR.OwnFingerprints())),
      "send queue: fingerprints that don't fit in the hello follow in an F message right after it %r" % mine[:3])
c17.settle()
check(mismatches(c17, LEAD) == [], "send queue: and the leader holds every row of Borin's %r" % mismatches(c17, LEAD))
gb17.PR.MSG_MAX = 255

# A message the game refuses for a reason that isn't the allowance or lockdown: dropped, counted, never sent again
gl17 = c17.g(LEAD)
c17.clients[LEAD].execute("""
    _G.REAL_SEND = PR.GameAPI.SendAddonMessage
    PR.GameAPI.SendAddonMessage = function() return Enum.SendAddonMessageResult.InvalidMessage end""")
dropped = gl17.PR.net.dropped
start = len(c17.sent)
c17.slash(LEAD, ""); c17.run(3)
check(gl17.PR.net.dropped == dropped + 1 and gl17.PR.QueueSize() == 0,
      "send queue: a message the game refuses as invalid is dropped and counted, not retried (%d)"
      % (gl17.PR.net.dropped - dropped))
c17.clients[LEAD].execute("PR.GameAPI.SendAddonMessage = REAL_SEND")

# Leaving the group with messages still in the queue: they go nowhere, the queue empties, nothing is sent alone
c17.g(CIRA).LOCKDOWN = True
gc17 = c17.g(CIRA)
gc17.BAGS[0].free = gc17.BAGS[0].free - 1; c17.fire(CIRA, "BAG_UPDATE_DELAYED"); c17.run(3)
queued = gc17.PR.QueueSize()
cira17 = c17.members.pop(2); roster_update(c17)
c17.g(CIRA).LOCKDOWN = False
start = len(c17.sent)
c17.run(10)
check(queued > 0 and gc17.PR.QueueSize() == 0 and not [m for s_, m, _ in c17.sent[start:] if s_ == CIRA],
      "send queue: out of the group, the messages waiting in it are let go, none sent (%d were waiting)" % queued)

# A player's rows come only from their own AllSet: a message whose sender is another member is ignored; a sender's name
# that is nobody's in the group (the game words it its own way) decides nothing
c18 = World([p for p in party() if p["name"] in (LEAD, BORIN, CIRA)])
c18.slash(LEAD, ""); c18.run(8)
gl18 = c18.g(LEAD)
bid18, borin18 = c18.guid(BORIN)[-8:], c18.guid(BORIN)
def said18(sender, points):
    c18.fire(LEAD, "CHAT_MSG_ADDON", "AllSet", "F;3;%s;t=%d" % (bid18, points), "PARTY", sender)
    return gl18.PR.Get(borin18, "unspentTalentPoints")
check_eq([said18(BORIN, 7), said18(CIRA, 8), said18("Somebody Else", 9), said18(BORIN, 5), said18(CIRA, 6)], [7, 7, 9, 5, 5],
         "sender: a message about a player counts from that player, not from another member")

# A query's id goes back in its answer: one longer than any AllSet makes gets none, and the queue goes on
start = len(c18.sent)
for text in ("Q;3;%s;%s;;" % (bid18, "1" * 230), "Q;4;%s;%s;;" % (bid18, "1" * 230), "H;3;%s;%s;1;" % (bid18, "1" * 230)):
    c18.fire(LEAD, "CHAT_MSG_ADDON", "AllSet", text, "PARTY", BORIN)
c18.run(3)
check(not [m for s_, m, _ in c18.sent[start:] if s_ == LEAD and "1" * 21 in m], "a query with a check's id too long gets no answer")
c18.fire(LEAD, "CHAT_MSG_ADDON", "AllSet", "Q;3;%s;77;;" % bid18, "PARTY", BORIN); c18.run(3)
check([m for s_, m, _ in c18.sent[start:] if s_ == LEAD and m.split(";")[3:4] == ["77"]], "and the next query is answered")
