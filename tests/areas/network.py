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
c1.require(LEAD, "BugSack"); c1.slash(LEAD, ""); c1.run(4)
turn_on(c1, CIRA, "BugGrabber"); c1.run(5)          # an F message: the leader asks, the row comes to everyone
check(c1.g(BORIN).PR.RowStatus(c1.guid(CIRA), "addons") == "here", "leader change: before, Borin holds the new row too")
c1.require(BORIN, "BugSack"); c1.slash(BORIN, ""); c1.run(4)
check(looks(c1, BORIN) == looks(c1, LEAD) == TRUTH, "leader change: the new leader sees what the old one sees %r"
      % looks(c1, BORIN))
check(mismatches(c1, BORIN) == [] and mismatches(c1, LEAD) == [], "leader change: both hold every row as it is now %r"
      % mismatches(c1, BORIN))
# A leader who joined last checks at once, before any hello reached them
c1.members[4] = dict(name="Fen Ashgrove", cls="MAGE", addon=True, online=True, guid="Player-1-00000099", map="Westfall",
                     addons={"BugSack": "loaded"})       # Fen takes the offline Eli's place
add_client(c1, "Fen Ashgrove"); roster_update(c1)
c1.require("Fen Ashgrove", "BugSack"); c1.slash("Fen Ashgrove", ""); c1.run(4)
fen_truth = {LEAD: "installed", BORIN: "installed", CIRA: "notready", DAX: "missing", "Fen Ashgrove": "installed"}
check(looks(c1, "Fen Ashgrove") == fen_truth and mismatches(c1, "Fen Ashgrove") == [],
      "leader change: a leader who joined last sees everyone %r" % looks(c1, "Fen Ashgrove"))

# C2. The party becomes a raid and a player moves to another subgroup: unit ids change (party2 becomes raid4), the group
# channel changes (PARTY reaches only your own subgroup in a raid). An F message waiting in the queue goes to the raid.
c2 = World(addon_party()[:3] + [dict(name="Fen Ashgrove", cls="MAGE", addon=True, map="Westfall", addons={"BugSack": "loaded"})])
c2.require(LEAD, "BugSack"); c2.slash(LEAD, ""); c2.run(4)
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
check(o and o["name"] == CIRA and V(o, "Player/Class") == "Druid", "raid: her panel opens")
c2.slash(LEAD, ""); c2.run(4)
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
check(looks(c3, LEAD) == {LEAD: "installed", BORIN: "installed", CIRA: "notready", DAX: "missing"}
      and mismatches(c3, LEAD) == [], "rejoin: she is judged again, every row back %r" % looks(c3, LEAD))
check(len([1 for _, m, _ in news(c3.sent) if is_query(m)]) == q_before + 1, "rejoin: one automatic check")
check(len(c3.prints(LEAD)) == p_before + 1 and CIRA in c3.prints(LEAD)[-1], "rejoin: one chat line about her %r"
      % c3.prints(LEAD)[p_before:])

# C4. Players from other realms, and two players with the same name: told apart by GUID, whispered as Name-Realm.
# Their GUIDs end the same, so an ask for one is an ask for both: each row still lands with its owner.
c4 = World([dict(name="Arin Lightbringer", cls="PALADIN", addon=True, addons={"BugSack": "loaded"}),
            dict(name="Borin Stonehand", cls="WARRIOR", addon=True, realm="ArgentDawn", guid="Player-11-0000BEEF",
                 addons={"BugSack": "loaded"}),
            dict(name="Borin Stonehand", cls="WARRIOR", addon=True, realm="Silvermoon", guid="Player-22-0000BEEF",
                 addons={"BugSack": "disabled"})])
c4.require(LEAD, "BugSack"); c4.slash(LEAD, ""); c4.run(4)
AD, SM = "Borin Stonehand-ArgentDawn", "Borin Stonehand-Silvermoon"
check(looks(c4, LEAD) == {LEAD: "installed", AD: "installed", SM: "notready"} and mismatches(c4, LEAD) == [],
      "realms: same name, each judged on their own row %r" % looks(c4, LEAD))
check(c4.last(LEAD)["notready"] == [SM], "realms: chat names the player with the realm %r" % c4.last(LEAD)["notready"])
check({ch for _, m, ch in c4.sent if m[0] == "I"} == {"PARTY"}
      and not any(m.endswith("0000BEEF,0000BEEF") for _, m, _ in c4.sent)
      and c4.g(AD).PR.Get(c4.guid(LEAD), "game.name") == "Arin Lightbringer", "realms: rows go to the group, the shared id asked for once")
o = c4.open(LEAD, SM)
check(o and o["name"] == SM and V(o, "AddOns/BugSack") == "Disabled (O)", "realms: the panel shows the right one")

# C5. Loading screens: a player behind one misses every message. A check, an ask or a row sent meanwhile is made good:
# the query is asked again, the hello after the loading screen brings the asks back, even right after joining.
c5 = World(addon_party()[:3])
c5.require(LEAD, "BugSack")
c5.fire(BORIN, "GROUP_JOINED"); c5.run(3.1)          # Borin's hello: just sent
c5.loading.add(BORIN)
c5.slash(LEAD, ""); c5.run(3.5)
check(c5.look(LEAD, BORIN) == "missing", "loading screen: no answer within 3 s")
c5.loading.discard(BORIN); c5.fire(BORIN, "PLAYER_ENTERING_WORLD"); c5.run(15)
check(looks(c5, LEAD) == {LEAD: "installed", BORIN: "installed", CIRA: "notready"} and mismatches(c5, LEAD) == [],
      "loading screen: after it, Borin answers and every row arrives %r" % looks(c5, LEAD))
# An ask sent while the owner is loading
c5b = World(addon_party()[:3])
c5b.require(LEAD, "BugSack"); c5b.slash(LEAD, ""); c5b.run(0.2)
c5b.loading.add(CIRA); c5b.run(2)
check(c5b.g(LEAD).PR.RowStatus(c5b.guid(CIRA), "addons") == "pending", "loading screen: the ask went unheard")
c5b.loading.discard(CIRA); c5b.fire(CIRA, "PLAYER_ENTERING_WORLD"); c5b.run(5)
check(mismatches(c5b, LEAD) == [] and c5b.look(LEAD, CIRA) == "notready" and stuck(c5b, LEAD) == (0, 0, 0),
      "loading screen: her hello brings the ask back, every row arrives %r" % mismatches(c5b, LEAD))

# C6. Combat and encounters. The game hides names and GUIDs: a roster update forgets nobody and names stay. A row asked
# for in an encounter is whispered to the name from the cache. Messages blocked for a whole boss fight (90 s) still go out.
c6 = World(addon_party()[:3])
c6.require(LEAD, "BugSack"); c6.slash(LEAD, ""); c6.run(4)
for n in c6.clients:
    c6.g(n).SECRET_UNITS = True
c6.fire(LEAD, "GROUP_ROSTER_UPDATE"); c6.run(1)
check(len(list(c6.g(LEAD).PR.players.keys())) == 3 and looks(c6, LEAD) == {LEAD: "installed", BORIN: "installed", CIRA: "notready"},
      "encounter: secret GUIDs forget nobody %r" % looks(c6, LEAD))
for n in c6.clients:
    c6.g(n).SECRET_UNITS = "names"
c6.fire(LEAD, "GROUP_ROSTER_UPDATE"); c6.fire(CIRA, "GROUP_ROSTER_UPDATE"); c6.run(1)
o = c6.open(LEAD, CIRA)
check(o and o["name"] == CIRA and V(o, "Player/Level") == "19" and V(o, "Player/Location") == "Stormwind City",
      "encounter: secret names, levels and maps leave the known ones %r" % (o and o["rows"]))
turn_on(c6, CIRA, "BugSack"); c6.run(5)
check(c6.look(LEAD, CIRA) == "installed", "encounter: Cira's row is whispered to the leader's name from her cache")
for n in c6.clients:
    c6.g(n).SECRET_UNITS = False
c6.g(BORIN).LOCKDOWN = True
for _slot in (1, 3, 5, 7, 16):      # head, shoulders, chest, legs and main hand broken: Condition red
    c6.g(BORIN).DURABILITY[_slot][1] = 0
c6.fire(BORIN, "UPDATE_INVENTORY_DURABILITY"); c6.run(90)
check(c6.look(LEAD, BORIN) == "installed", "boss fight: Borin's F message is blocked")
c6.g(BORIN).LOCKDOWN = False; c6.run(5)
check(c6.look(LEAD, BORIN) == "notready", "boss fight: after 90 s blocked, the F message still goes out")

# C6b. Everything secret at once. The fake client's secrets are as strict as the game's (5 Dec 2026): type() gives the
# real type, and arithmetic, ordering, indexing or calling one is an error. Every panel, tab and badge still draws.
c6b = World(addon_party()[:3])
c6b.require(LEAD, "BugSack"); c6b.slash(LEAD, ""); c6b.run(4)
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
        open_panel(c6b, LEAD, _m)
        for _t in ("Player", "Cache", "Network", "Changelog"):
            c6b.tab(LEAD, _t)
        g6b.TICK()
    c6b.run(5)
except Exception as e:  # a Lua error in AllSet
    _err6b.append(str(e)[:400])
check(_err6b == [] and len(list(g6b.PR.players.keys())) == 3,
      "encounter: names, GUIDs, levels, maps, health and mana all secret: every panel and tab draws %r" % (_err6b,))

# C7. A disconnect and reconnect within seconds: the game never shows them offline, their AllSet restarts. Rows
# that were asked for meanwhile come with the hello; no chat line, the state stays.
c7 = World(addon_party()[:3])
c7.require(LEAD, "BugSack"); c7.slash(LEAD, ""); c7.run(0.2)
p_before = len(c7.prints(LEAD))
del c7.clients[BORIN]; c7.run(2)
add_client(c7, BORIN); c7.fire(BORIN, "PLAYER_ENTERING_WORLD"); c7.run(15)
check(mismatches(c7, LEAD) == [] and stuck(c7, LEAD) == (0, 0, 0), "reconnect: every row arrives %r" % mismatches(c7, LEAD))
check(c7.look(LEAD, BORIN) == "installed", "reconnect: Borin has AllSet")

# C7b. A login in the game's real order: the group arrives after PLAYER_ENTERING_WORLD. It is this client's arrival,
# not five players joining: nobody in focus, the client's own check at 3 to 6 s (it waited 12 to 15 s before)
c7b = World(addon_party()[:4])
c7b.slash(LEAD, ""); c7b.run(30)
del c7b.clients[BORIN]; c7b.run(2)
add_client(c7b, BORIN, late_roster=True)
c7b.fire(BORIN, "PLAYER_ENTERING_WORLD", True, False); c7b.run(1)
c7b.sync_roster(); c7b.fire(BORIN, "GROUP_ROSTER_UPDATE")
n0 = len(c7b.sent)
c7b.run(7)
gb = c7b.g(BORIN)
check([s for s, m, _ in c7b.sent[n0:] if is_query(m, True)] == [BORIN] and gb.PR.check
      and next(iter(gb.PR.check.focus.keys()), None) is None,
      "login, group reported late: Borin's own check within 7 s, nobody in focus")
c7b.run(10)
check(all(c7b.look(BORIN, key_of(m)) in ("installed", "missing", "notready") for m in c7b.members),
      "login, group reported late: Borin sees everyone: %r" % {key_of(m): c7b.look(BORIN, key_of(m)) for m in c7b.members})

# C8. Two checks at the same time, and one starting while the other's rows are still arriving
c8 = World(addon_party())
c8.require(LEAD, "BugSack"); c8.require(BORIN, "Details")
c8.slash(LEAD, ""); c8.slash(BORIN, ""); c8.run(1); c8.slash(CIRA, ""); c8.run(15)
check(looks(c8, LEAD) == TRUTH and looks(c8, BORIN)[CIRA] == "notready" and looks(c8, CIRA)[BORIN] == "installed",
      "overlapping checks: each leader judges with their own list %r %r" % (looks(c8, LEAD), looks(c8, BORIN)))
check(all(mismatches(c8, n) == [] for n in (LEAD, BORIN, CIRA)), "overlapping checks: everyone holds every row")
check(refused(c8) == 0, "overlapping checks: nothing refused by the throttle")

# C9. A row changes while it is on its way in parts: an older and a newer version arrive mixed up. Both complete; the
# older one never replaces the newer one, and nothing is left half arrived.
c9 = World([dict(name="Arin Lightbringer", cls="PALADIN", addon=True),
            dict(name="Borin Stonehand", cls="WARRIOR", addon=True, addons={n: "loaded" for n in LONG})])
c9.slash(LEAD, ""); c9.run(4)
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
    local item = { name = "townCheck", key = "z", what = "made up", read = function() return "Goldshire" end, decode = function(v) return v end }
    table.insert(PR.ITEMS, item); PR.ITEM_BY_NAME.townCheck = item
    PR.RefreshOwnRows()''')
c11.slash(LEAD, ""); c11.run(4)
o = c11.open(LEAD, BORIN)
check(V(o, "AddOns/Loaded add-ons") == "Unknown, newer AllSet" and V(o, "AllSet/Protocol Version") == "Newer than 3",
      "protocols: a newer protocol is Unknown, newer AllSet %r" % o["rows"])
check(c11.look(LEAD, BORIN) == "installed", "protocols: without rules, a newer AllSet has AllSet")
c11.require(LEAD, "BugSack")
check(c11.look(LEAD, BORIN) == "notready" and c11.last(LEAD) is not None, "protocols: required add-ons can't be judged")
c11.slash(LEAD, ""); c11.run(4); c11.post(LEAD)
check(not any(BORIN in m for _, m, _ in c11.chat), "protocols: nothing is posted for the player with the newer AllSet %r"
      % [m for _, m, _ in c11.chat])
check(not any(is_kind(m, "K") and wire(m)[1]["item"] == "?z" for _, m, _ in c11.sent) and [x for x in mismatches(c11, LEAD) if x[0] == CIRA] == []
      and c11.look(LEAD, CIRA) == "notready", "protocols: an item this AllSet doesn't know is ignored, the rest works")

# C12. Clock jumps: the leader's computer sleeps for 2 minutes right after /allset. Every timer runs at once when it wakes,
# before the answers that waited for it: they arrive late and correct the result. Nobody is taken for silent.
c12 = World(addon_party()[:3])
c12.require(LEAD, "BugSack"); c12.suspend(LEAD); c12.g(LEAD).SlashCmdList.ALLSET(""); c12.run(120)
c12.resume(LEAD); c12.run(15)
check(looks(c12, LEAD) == {LEAD: "installed", BORIN: "installed", CIRA: "notready"} and mismatches(c12, LEAD) == [],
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
