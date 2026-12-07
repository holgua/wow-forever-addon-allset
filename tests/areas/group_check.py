"""The group check: who has AllSet, automatic and manual checks, chat lines, combat, raids

Run alone: python tests/run_tests.py group_check   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

# 1. Party of 5: 3 with AllSet, 1 without, 1 offline
w = World(party())
check(w.look(LEAD, "Borin Stonehand") is None, "no state before the first check")
w.g(LEAD).SlashCmdList.ALLSET("")          # query sent, answers not delivered yet
check(w.look(LEAD, "Borin Stonehand") == "checking", "checking while waiting")
check(w.look(LEAD, "Arin Lightbringer") == "installed", "you have AllSet straight away")
check(w.look(LEAD, "Eli Dawnshade") == "offline", "offline player is offline straight away")
w.deliver()
w.run(3.5)
check(w.look(LEAD, "Borin Stonehand") == "installed", "Borin: has AllSet")
check(w.look(LEAD, "Cira Moonwhisper") == "installed", "Cira: has AllSet")
check(w.look(LEAD, "Dax Ironfoot") == "missing", "Dax: no AllSet")
check(w.look(LEAD, "Eli Dawnshade") == "offline", "Eli: offline")
r = w.last(LEAD)
check(r["installed"] == 3 and r["total"] == 5, "summary counts 3 of 5")
line = w.prints(LEAD)[-1]
check(line == "|cffffcc00AllSet|r: 3 of 5 have AllSet. Not installed: Dax Ironfoot. Offline: Eli Dawnshade. " + LINK,
      "private summary line: " + line)
q = [m for s, m, ch in w.sent if is_query(m)]
a = [m for s, m, ch in w.sent if is_answer(m)]
check(len(q) == 1 and len(a) == 2, "one query, two answers (%d/%d)" % (len(q), len(a)))
check(all(ch == "PARTY" for _, m, ch in w.sent if not is_kind(m, "I")), "messages go to PARTY")
check(all(ch == "PARTY" for _, m, ch in w.sent if is_kind(m, "I")), "rows go to the whole group")
check(len(w.prints("Borin Stonehand")) == 0 and w.look("Borin Stonehand", "Dax Ironfoot") == "missing",
      "members who didn't type /allset take part in the check: their state, no chat lines")
check(not any(is_query(m) for s_, m, _ in w.sent if s_ != LEAD), "they send no query of their own")
check(w.g(LEAD).REGISTERED == "AllSet", "prefix registered")

# 1b. Checks come by themselves: a player joins, every AllSet in the group knows their state, with one query for all
def full_queries(w):
    return [s_ for s_, m, _ in w.sent if is_query(m, everyone=True)]


wa = World(party()[:3])
check(wa.look("Borin Stonehand", "Cira Moonwhisper") is None, "auto: no state before anything happens in the group")
wa.members.append(dict(name="Hal Greaves", cls="WARRIOR", addon=False, online=True, guid="Player-1-00000097"))
wa.sync_roster()
for n_ in list(wa.clients):
    wa.fire(n_, "GROUP_ROSTER_UPDATE")
wa.run(5)
check(all(wa.look(n_, "Hal Greaves") == "missing" for n_ in wa.clients)
      and wa.look("Borin Stonehand", "Cira Moonwhisper") == "installed"
      and wa.look("Cira Moonwhisper", LEAD) == "installed",
      "auto: a join gives every player in the group the state, nobody typed /allset")
check(full_queries(wa) == [LEAD], "auto: the leader's query, shared by everyone: %r" % full_queries(wa))
check(all(len(wa.prints(n_)) == 0 for n_ in wa.clients), "auto: no chat lines for players who didn't type /allset")
check(all(wa.g(n_).PR.RowStatus(wa.guid("Borin Stonehand"), "addons") == "here" for n_ in wa.clients if n_ != "Borin Stonehand"),
      "auto: everyone holds the rows")
# A leader without AllSet: one of the others checks, a little later
pb = party()[:3]
pb[0]["addon"] = False
wb = World(pb)
wb.members.append(dict(name="Hal Greaves", cls="WARRIOR", addon=False, online=True, guid="Player-1-00000097"))
wb.sync_roster()
for n_ in list(wb.clients):
    wb.fire(n_, "GROUP_ROSTER_UPDATE")
wb.run(5)
check(wb.look("Borin Stonehand", "Hal Greaves") is None, "auto: without the leader's AllSet, the others wait for it")
wb.run(15)
check(wb.look("Borin Stonehand", "Hal Greaves") == "missing" and wb.look("Cira Moonwhisper", LEAD) == "missing"
      and wb.look("Cira Moonwhisper", "Borin Stonehand") == "installed",
      "auto: then one of them checks and both know the state")
check(len(full_queries(wb)) == 1, "auto: one query for both: %r" % full_queries(wb))
# Your own reload or login in a group: your check comes by itself; a loading screen between zones isn't one
wc = World(party()[:3])
wc.fire("Borin Stonehand", "PLAYER_ENTERING_WORLD", False, False); wc.run(10)
check(wc.look("Borin Stonehand", "Cira Moonwhisper") is None and full_queries(wc) == [],
      "auto: a loading screen between zones checks nothing")
wc.fire("Borin Stonehand", "PLAYER_ENTERING_WORLD", False, True); wc.run(8)
check(wc.look("Borin Stonehand", "Cira Moonwhisper") == "installed" and wc.look("Borin Stonehand", LEAD) == "installed"
      and wc.look(LEAD, "Borin Stonehand") == "installed",
      "auto: after a reload, that player knows the group's state within a few seconds, and everyone else theirs too")
check(full_queries(wc) == ["Borin Stonehand"], "auto: one query, from the player who reloaded: %r" % full_queries(wc))
# /allset takes over from a check this client only takes part in: its own query, and the chat lines are its own
wt = World(party()[:3])
wt.slash(LEAD, ""); wt.run(0.5)
check(wt.clients["Borin Stonehand"].eval("PR.check ~= nil and PR.check.shared and not PR.check.done")
      and full_queries(wt) == [LEAD], "takeover: setup, Borin takes part in the leader's check")
wt.check("Borin Stonehand")
check(full_queries(wt) == [LEAD, "Borin Stonehand"] and wt.clients["Borin Stonehand"].eval("not PR.check.shared"),
      "takeover: /allset during a check taken part in sends a query of its own: %r" % full_queries(wt))
check(len(wt.prints("Borin Stonehand")) > 0 and wt.prints("Borin Stonehand")[-1].startswith("|cffffcc00AllSet|r: ")
      and wt.look("Borin Stonehand", "Cira Moonwhisper") == "installed",
      "takeover: ... and Borin gets the chat line: %r" % wt.prints("Borin Stonehand"))

# 2. A player's panel




def gv(member, key):
    return w.get(LEAD, member, key)
check((gv("Borin Stonehand", "game.role"), gv("Borin Stonehand", "game.level"), gv("Borin Stonehand", "game.class"))
      == ("DAMAGER", 20, "Warrior"), "cache: role, level, class, the game's own words")
check(gv("Borin Stonehand", "allset.version") == "1", "Borin: has AllSet, its version")
check(gv("Borin Stonehand", "game.zone") == "Westfall", "Borin: location")
check(gv("Cira Moonwhisper", "game.zone") == "Stormwind City", "Cira: Stormwind City")
check(gv("Dax Ironfoot", "allset.state") == "no", "Dax: AllSet not installed")
check(gv("Eli Dawnshade", "allset.version") is None and gv("Eli Dawnshade", "game.zone") is None,
      "Eli: offline before any check, version and location unknown")
check(gv(LEAD, "game.role") == "TANK" and gv(LEAD, "game.zone") == "Westfall", "yourself")
o = w.open(LEAD, "Borin Stonehand")
check(o and o["name"] == "Borin Stonehand", "the details panel opens for Borin")

# 3. Live panel: Dax comes back from AFK while it's open
w.open(LEAD, "Dax Ironfoot")
w.members[3]["afk"] = False
w.sync_roster(frames=False)
w.details(LEAD)
check(w.g(LEAD).PR.Get(w.guid("Dax Ironfoot"), "game.status") == "online", "the cache updates without a new check, while the panel is open")

# 4. Post to group
w.post(LEAD)
check(len(w.chat) == 1 and w.chat[0][2] == "PARTY", "post goes to party chat")
check(w.chat[0][1] == "AllSet: Dax Ironfoot doesn't have AllSet yet. Get it on CurseForge: search AllSet, game version WoW Forever.",
      "post line: " + w.chat[0][1])
w.g(LEAD).CLICK_LINK("addon:AllSet:post"); w.deliver()
check(len(w.chat) == 2, "clicking [Post to group] in your chat posts too")

# 5. Nothing fades: every state stays
w.run(121)
check(w.look(LEAD, "Borin Stonehand") == "installed" and w.look(LEAD, "Eli Dawnshade") == "offline",
      "has AllSet and offline stay after 2 min")
check(w.look(LEAD, "Dax Ironfoot") == "missing", "no AllSet stays")
w.run(3600)
check(w.look(LEAD, "Borin Stonehand") == "installed", "and an hour later")

# 6. Dax installs AllSet and logs back in: his hello turns him green, no check needed
w.members[3]["addon"] = True
add_client(w, "Dax Ironfoot")
w.fire("Dax Ironfoot", "PLAYER_ENTERING_WORLD", True, False)
w.run(4)
check(w.look(LEAD, "Dax Ironfoot") == "installed", "hello: Dax has AllSet")
check(w.prints(LEAD)[-1].endswith("Dax Ironfoot now has AllSet."), "chat: Dax now has AllSet")

# 7. Eli comes online: automatic re-check, one line in chat
w.members[4]["online"] = True
w.members[4]["map"] = "Westfall"
add_client(w, "Eli Dawnshade")
w.fire(LEAD, "UNIT_CONNECTION", "party4", True)
w.run(15)
check(w.look(LEAD, "Eli Dawnshade") == "installed", "Eli online: has AllSet after the automatic check")
check(w.prints(LEAD)[-1].endswith("Eli Dawnshade has AllSet."), "chat: one line about Eli: " + w.prints(LEAD)[-1])

# 8. Borin goes offline: status shows for how long, verdict says what we knew
w.members[1]["online"] = False
del w.clients["Borin Stonehand"]
w.sync_roster(frames=False)
w.fire(LEAD, "UNIT_CONNECTION", "party1", False)
w.run(5 * 60)
w.check(LEAD)
check(gv("Borin Stonehand", "game.zone") is None and gv("Borin Stonehand", "allset.version") == "1",
      "offline: what we knew stays, the location is unknown")

# 9. Someone without AllSet joins: automatic check, no AllSet, one line with the post link
w9 = World(party()[:3])
w9.slash(LEAD, ""); w9.run(3.5)
w9.members.append(dict(name="Gus Mudfoot", cls="SHAMAN", addon=False, online=True, guid="Player-1-00000098", map="Westfall"))
w9.sync_roster()
w9.fire(LEAD, "GROUP_ROSTER_UPDATE")
w9.run(15)
check(w9.look(LEAD, "Gus Mudfoot") == "missing", "joiner without AllSet: no AllSet")
check(w9.prints(LEAD)[-1].endswith("Gus Mudfoot doesn't have AllSet. " + LINK), "chat line for the joiner")
q9 = [m for s, m, ch in w9.sent if is_query(m) and s == LEAD]
check(len(q9) == 2, "exactly one automatic re-check (%d queries)" % len(q9))
check(not any(is_query(m) for s, m, ch in w9.sent if s != LEAD), "players who never ran a check don't re-check")

# 10. /allset hide is no command
w.slash(LEAD, "hide")
check(w.prints(LEAD)[-1].endswith('No command "hide". The commands: /allset help'), "/allset hide: no command, one line about it")

# 12. Manual check refused in combat; automatic one waits for the end of combat
w12 = World(party()[:2])
w12.g(LEAD).COMBAT = True
w12.slash(LEAD, "")
check(len(w12.sent) == 0 and "Not during combat" in w12.prints(LEAD)[-1], "check refused in combat")
w12.g(LEAD).COMBAT = False
w12.check(LEAD)
w12.g(LEAD).COMBAT = True
w12.members.append(dict(name="Hal Greaves", cls="WARRIOR", addon=False, online=True, guid="Player-1-00000097"))
w12.sync_roster(); w12.fire(LEAD, "GROUP_ROSTER_UPDATE"); w12.run(15)
before = len([1 for s, m, _ in w12.sent if is_query(m)])
w12.g(LEAD).COMBAT = False
w12.fire(LEAD, "PLAYER_REGEN_ENABLED"); w12.run(4)
after = len([1 for s, m, _ in w12.sent if is_query(m)])
check(before == 1 and after == 2, "auto check waits for combat to end (%d -> %d)" % (before, after))

# 12b. A join during a fight that everyone is in: after it, one query to the whole group, not one per AllSet
w12b = World(party()[:4])
w12b.slash(LEAD, ""); w12b.run(30)
for n in w12b.clients:
    w12b.g(n).COMBAT = True; w12b.fire(n, "PLAYER_REGEN_DISABLED")
w12b.members.append(dict(name="Hal Greaves", cls="WARRIOR", addon=False, online=True, guid="Player-1-00000097"))
w12b.sync_roster()
for n in list(w12b.clients):
    w12b.fire(n, "GROUP_ROSTER_UPDATE")
w12b.run(30)
before = len([1 for s, m, _ in w12b.sent if is_query(m, True)])
for n in list(w12b.clients):                     # they leave combat one after the other, 1 s apart
    w12b.g(n).COMBAT = False; w12b.fire(n, "PLAYER_REGEN_ENABLED"); w12b.run(1)
w12b.run(40)
full = [s for s, m, _ in w12b.sent if is_query(m, True)][before:]
check(full == [LEAD], "after a fight: one query to the whole group, the leader's (%r)" % full)
check(all(w12b.look(n, "Hal Greaves") == "missing" for n in w12b.clients),
      "after a fight: every AllSet shows the joiner without AllSet: %r"
      % {n: w12b.look(n, "Hal Greaves") for n in w12b.clients})

# 12c. A check of silent players refused in a fight stays theirs: no query to the whole group after it
w12c = World(party()[:4])
w12c.slash(LEAD, ""); w12c.run(30)
before = len([1 for s, m, _ in w12c.sent if is_query(m, True)])
w12c.g(LEAD).COMBAT = True
w12c.g(LEAD).PR.StartCheck(True, w12c.clients[LEAD].eval('{ ["%s"] = true }' % w12c.members[1]["guid"]))
w12c.g(LEAD).COMBAT = False; w12c.fire(LEAD, "PLAYER_REGEN_ENABLED"); w12c.run(30)
after = len([1 for s, m, _ in w12c.sent if is_query(m, True)])
check(after == before, "a silence check refused in a fight doesn't come back as a check of the whole group (%d -> %d)"
      % (before, after))

# 12d. Restricted content: while the game refuses add-on messages, no automatic check turns AllSets orange; the
# check comes once messages go through again for 150 s
w12d = World(party()[:4])
w12d.slash(LEAD, ""); w12d.run(30)
for n in w12d.clients:
    w12d.g(n).LOCKDOWN = True; w12d.fire(n, "GROUP_JOINED")
w12d.run(5)
check(all(w12d.g(n).PR.lockdownAt for n in w12d.clients), "lockdown: every client saw a refusal")
before = len([1 for s, m, _ in w12d.sent if is_query(m, True)])
w12d.members.append(dict(name="Hal Greaves", cls="WARRIOR", addon=False, online=True, guid="Player-1-00000097"))
w12d.sync_roster()
for n in list(w12d.clients):
    w12d.fire(n, "GROUP_ROSTER_UPDATE")
w12d.run(60)
check(len([1 for s, m, _ in w12d.sent if is_query(m, True)]) == before and
      w12d.look(LEAD, "Borin Stonehand") == "installed" and w12d.look(LEAD, "Hal Greaves") == "checking",
      "lockdown: no automatic check, Borin stays green, the joiner checking: %s, %s"
      % (w12d.look(LEAD, "Borin Stonehand"), w12d.look(LEAD, "Hal Greaves")))
for n in w12d.clients:
    w12d.g(n).LOCKDOWN = False
w12d.run(200)
full = [s for s, m, _ in w12d.sent if is_query(m, True)][before:]
check(full == [LEAD] and w12d.look(LEAD, "Hal Greaves") == "missing" and
      w12d.look(LEAD, "Borin Stonehand") == "installed",
      "lockdown over: one automatic check, the joiner orange, Borin green (%r)" % full)

# 12e. Unit: PR.Later runs work once per key however often it is asked for, and the session's phases come in order
wl = World(party()[:2])
gl = wl.g(LEAD)
wl.clients[LEAD].execute("LATER_RUNS = 0")
inc = wl.clients[LEAD].eval("function() LATER_RUNS = LATER_RUNS + 1 end")
first, second = gl.PR.Later("test", 2, inc), gl.PR.Later("test", 2, inc)
check(first is True and second is False and gl.PR.timers["test"] == wl.now + 2,
      "Later: the first call schedules, the second finds it waiting, the timers table says when it runs")
gl.PR.Later("other", 1, inc)
wl.run(1.5)
check(gl.LATER_RUNS == 1 and gl.PR.timers["other"] is None and gl.PR.timers["test"] is not None,
      "Later: each key on its own")
wl.run(1)
check(gl.LATER_RUNS == 2 and gl.PR.timers["test"] is None and gl.PR.Later("test", 0, inc) is True,
      "Later: after it ran, the key can be scheduled again")
check(gl.PR.phase == "loggedIn" and gl.PR.Reached("loaded") and not gl.PR.Reached("announced"),
      "phase: after the login, before the first hello: %s" % gl.PR.phase)
wl.fire(LEAD, "PLAYER_ENTERING_WORLD", True, False); wl.run(4)
check(gl.PR.phase == "announced" and gl.PR.Reached("loggedIn"), "phase: announced after the first hello: %s" % gl.PR.phase)

# 13. Raid of 40 with 10 long-named players missing: names over several lines, nothing cut
raid = [dict(name="Raider %02d Longlastname" % i, cls=classes[i % 9], addon=(i < 30)) for i in range(40)]
w13 = World(raid, raid=True)
w13.check("Raider 00 Longlastname")
r13 = w13.last("Raider 00 Longlastname")
check(r13["installed"] == 30 and r13["total"] == 40, "raid: 30 of 40")
check(all(ch == "RAID" for _, m, ch in w13.sent if not is_kind(m, "I")), "raid messages go to RAID")
w13.post("Raider 00 Longlastname")
posted = [m for _, m, _ in w13.chat]
check(len(posted) >= 2 and all(len(m) <= 255 for m in posted), "long post split into lines of at most 255 (%d lines)" % len(posted))
check(all(("Raider %02d Longlastname" % i) in " ".join(posted) for i in range(30, 40)), "every missing name is posted")
check(posted[-1] == "AllSet: Get it on CurseForge: search AllSet, game version WoW Forever.", "last line says where to get it")

# 14. Everyone has it
w14 = World([dict(name="A One", cls="MAGE", addon=True), dict(name="B Two", cls="ROGUE", addon=True)])
w14.check("A One")
check(w14.prints("A One")[-1].endswith("all 2 have AllSet."), "summary when everyone has it")
w14.post("A One")
check(w14.chat[-1][1] == "AllSet: everyone has AllSet.", "post when everyone has it")

# 15. Unknown message types and garbage are ignored
w15 = World(party()[:2])
for msg in ["X;1;2;3", "", "Q", "A;;", "H;;", "Z"]:
    w15.g("Borin Stonehand").FIRE("CHAT_MSG_ADDON", "AllSet", msg, "PARTY", "Someone")
w15.deliver()
check(len(w15.sent) == 0, "unknown or broken messages are ignored")

# 16. Two players check at the same time
w16 = World(party()[:4])
w16.slash(LEAD, ""); w16.check("Borin Stonehand")
check(w16.last(LEAD)["installed"] == 3 and w16.last("Borin Stonehand")["installed"] == 3, "parallel checks both complete")

# 17. Solo
w17 = World([dict(name="Solo Person", cls="MAGE", addon=True)])
w17.slash("Solo Person", "")
check(w17.prints("Solo Person")[-1].endswith("You're not in a group. To see your own details: click the AllSet minimap button.")
      and len(w17.sent) == 0, "solo: nothing to check, the minimap button named")

# 18. Names are never cut short
w18 = World([dict(name="Arin Lightbringer", cls="PALADIN", addon=True),
             dict(name="Bartholomew Thunderstrike-Argent Dawn", cls="WARRIOR", addon=True)])
w18.check(LEAD)
o = w18.open(LEAD, "Bartholomew Thunderstrike-Argent Dawn")
check(o["name"] == "Bartholomew Thunderstrike-Argent Dawn", "long name shown in full")

# 19. Help: the commands left after the settings went (Holger, 4 Dec 2026; a config UI comes later)
n19 = len(w.prints(LEAD))
w.slash(LEAD, "help")
check(w.prints(LEAD)[n19:] == ["|cffffcc00AllSet|r: commands",
                               "/allset  |cffc8c8c8check the group now and get the result in chat|r",
                               "/allset changelog  |cffc8c8c8what changed for players in each version|r",
                               "/allset selftest  |cffc8c8c8AllSet checks its own screens and takes a screenshot of each|r"],
      "help lists the commands, AllSet: on the first line only: %r" % w.prints(LEAD)[n19:])
sent19 = len(w.sent)
for gone in ("debug", "post", "check", "addons", "require Pawn", "unrequire Pawn", "talentpoints off", "durability 50",
             "reagents off", "minimap off", "Foo"):
    n19 = len(w.prints(LEAD))
    w.slash(LEAD, gone)
    word = gone.split()[0]
    check(w.prints(LEAD)[n19:] == ['|cffffcc00AllSet|r: No command "%s". The commands: /allset help' % word],
          "/allset %s: one line, no help dump: %r" % (gone, w.prints(LEAD)[n19:]))
check(len(w.sent) == sent19 and list(w.g(LEAD).PR.Required().values()) == []
      and w.g(LEAD).PR.RuleEnabled("unspent-talent-points") and w.g(LEAD).PR.RuleEnabled("reagents")
      and w.g(LEAD).PR.RuleSettings("durability").min == 30 and w.g(LEAD).PR.MinimapButton().IsShown(w.g(LEAD).PR.MinimapButton()),
      "the old settings commands change nothing and send nothing")

# The harness's waits: timer() reads the add-on's own seconds; settle() runs until the group is quiet, w.check() is
# /allset and then settle(); a group that never gets quiet is an error, not a slow test
check_eq((timer("WAIT"), timer("HEARTBEAT"), timer("ASK_AGAIN", "RowSync.lua")), (3.0, 60.0, 8.0),
         "harness: timer() reads the add-on's timers, file by file")
wq = World(party()[:3])
wq.run(30)
t0, lines0 = wq.now, len(wq.prints(LEAD))
took = wq.check(LEAD)
check_all("harness: w.check() runs the check to its end and then the quiet wait",
          chat_line=len(wq.prints(LEAD)) > lines0, not_busy=not wq.busy(),
          waited=timer("WAIT") <= took <= 3 * timer("WAIT") + 1, clock=abs(wq.now - t0 - took) < 1e-9)
check_eq(wq.settle(), timer("WAIT"), "harness: a quiet group settles after one quiet wait")
wq.clients[LEAD].execute("PR.check = { done = false }")
try:
    wq.settle(limit=20)
    stuck_err = None
except AssertionError as e:
    stuck_err = str(e)
check_eq(stuck_err, "the group is still busy after 20 s", "harness: a group that never gets quiet stops settle() with an error")


# 40. /allset never passes a player on rows it hasn't seen (6 Dec 2026, "does /allset do what we promise?"): rows that
# arrive after the 3 s wait made the line say "all 3 have AllSet and the required add-ons" for a player without Questie,
# and nothing followed. Now such a player is Checking in the line, and gets one line when the row is here.
def slow_party():
    p = party()[:3]
    for m in p:
        m["addons"] = {"Pawn": "loaded", "Questie": "loaded"}
    p[0]["required"] = None                  # Pawn and Questie, as AllSet ships
    p[1]["addons"] = {"Pawn": "loaded"}      # Borin: no Questie
    return p


w40 = World(slow_party(), net=dict(latency=(0.2, 1.0), seed=1))
w40.slash(LEAD, "")
w40.settle()
lines40 = [l.replace("|cffffcc00AllSet|r: ", "") for l in w40.prints(LEAD)]
check(lines40[0] == "all 3 have AllSet. Checking: Borin Stonehand.",
      "slow rows: the line names the player whose add-ons row is on its way as Checking, no claim about the required "
      "add-ons: %r" % lines40)
check(lines40[1:] == ["Borin Stonehand has AllSet. Questie: Missing. " + LINK],
      "slow rows: one line follows once the row is here: %r" % lines40[1:])
check(w40.look(LEAD, "Borin Stonehand") == "notready" and w40.last(LEAD)["notready"] == ["Borin Stonehand"],
      "slow rows: then not ready, and [Post to group] uses it")
g40 = w40.g(LEAD)
check(g40.PR.RuleRowPending(w40.guid("Borin Stonehand")) is False, "PR.RuleRowPending: false once the row is held")
sum40 = w40.clients[LEAD].eval("""(function()
    local s = { total = 3, installed = 3, missing = {}, offline = {}, checking = { "Cira Moonwhisper" }, required = 2,
                notready = { { name = "Borin Stonehand", list = { { rule = "required-addons",
                                                                    problems = { { name = "Questie", letter = "M" } } } } } } }
    return PR.SummaryLine(s) end)()""".replace("PR.", "AllSet."))
check(sum40 == "all 3 have AllSet. Not ready: Borin Stonehand (Questie: Missing). Checking: Cira Moonwhisper. " + LINK,
      "summary line: Checking after Not ready: " + str(sum40))
post40 = w40.clients[LEAD].eval("""AllSet.PostLines({ missing = {}, notready = {}, offline = {}, checking = { "X" },
                                                     required = 2 })[1]""")
check(post40 == "AllSet: everyone has AllSet.",
      "post: no claim about the required add-ons while someone is still Checking: " + str(post40))

# 41. Restricted content: the game refuses add-on messages, nobody can answer. /allset says so and keeps the last known
# state; nobody becomes Not installed and no rows are forgotten (until 6 Dec 2026: every AllSet "Not installed" with a
# [Post to group] that told them to install it). A player never heard from stays Checking and gets a line afterwards.
w41 = World(party())
w41.check(LEAD)
cira41 = w41.guid("Cira Moonwhisper")
had41 = w41.g(LEAD).PR.HasRow(cira41, "addons")
for n in w41.clients:
    w41.g(n).LOCKDOWN = True
n41 = len(w41.prints(LEAD))
w41.slash(LEAD, "")
w41.run(20)
l41 = w41.prints(LEAD)[n41:]
check(l41 == ["|cffffcc00AllSet|r: add-on messages are blocked here. Last known: 3 of 5 have AllSet. Not installed: "
              "Dax Ironfoot. Offline: Eli Dawnshade. " + LINK],
      "lockdown: the line says messages are blocked and shows the last known state: %r" % l41)
check(w41.look(LEAD, "Borin Stonehand") == "installed" and w41.look(LEAD, "Cira Moonwhisper") == "installed"
      and had41 and w41.g(LEAD).PR.HasRow(cira41, "addons"),
      "lockdown: nobody with AllSet becomes Not installed, their rows are kept")
for n in w41.clients:
    w41.g(n).LOCKDOWN = False
w41.run(60)
check(w41.prints(LEAD)[n41 + 1:] == [], "lockdown over: nothing changed, no line: %r" % w41.prints(LEAD)[n41 + 1:])
# a player who joined during the lockdown: Checking, then their line
w41b = World(party()[:2])
w41b.check(LEAD)
w41b.members.append(dict(name="Hal Greaves", cls="WARRIOR", addon=True, online=True, guid="Player-1-00000097"))
w41b.clients["Hal Greaves"] = w41b._client(2, "1")
w41b.sync_roster()
for n in w41b.clients:
    w41b.g(n).LOCKDOWN = True
    w41b.fire(n, "GROUP_ROSTER_UPDATE")
n41b = len(w41b.prints(LEAD))
w41b.slash(LEAD, "")
w41b.run(5)
l41b = w41b.prints(LEAD)[n41b:]
check(l41b == ["|cffffcc00AllSet|r: add-on messages are blocked here. Last known: 2 of 3 have AllSet. Checking: Hal "
               "Greaves."] and w41b.look(LEAD, "Hal Greaves") == "checking",
      "lockdown: a player never heard from is Checking, not Not installed: %r" % l41b)
for n in w41b.clients:
    w41b.g(n).LOCKDOWN = False
w41b.run(60)
check(w41b.prints(LEAD)[n41b + 1:] == ["|cffffcc00AllSet|r: Hal Greaves has AllSet."],
      "lockdown over: their answer gets one line: %r" % w41b.prints(LEAD)[n41b + 1:])

# 42. A line that starts with a reagent starts with a capital: "Cira Moonwhisper has AllSet. No Ankh."
p42 = party()[:3]
p42[2].update(cls="SHAMAN", spells=[20608], items={17030: 0})
w42 = World(p42, net=dict(latency=(0.5, 1.5), seed=4))
w42.slash(LEAD, "")
w42.settle()
check("|cffffcc00AllSet|r: Cira Moonwhisper has AllSet. No Ankh. " + LINK in w42.prints(LEAD),
      "the follow-up line starts its sentence with a capital: %r" % w42.prints(LEAD))

# 43. Unit (review F2, 7 Dec 2026): calls up the layers go through the wiring, the state reads only the cache
w43 = World(party()[:2])
P43 = w43.g(LEAD).PR
c43 = w43.clients[LEAD]
check(c43.eval('PR.Call("NoSuchHandler", 1)') is None, "PR.Call: a name nobody handles does nothing and returns nil")
c43.execute('PR.Handle("TestEcho", function(a, b) return a + b, "two" end)')
check(list(c43.eval('{PR.Call("TestEcho", 2, 3)}').values()) == [5, "two"],
      "PR.Call: the handler gets the arguments and its results come back")
check(c43.eval('(pcall(PR.Handle, "TestEcho", function() end))') is False,
      "PR.Handle: a name has one handler, a second one is an error")
# PR.State from the cache alone: the check's answer for this player, no look at the check itself
x43 = "Player-0-TESTSTATE"
put = lambda k, v: P43.Put(x43, k, v, "local")
check(P43.State(x43) == "checking", "State: never heard of: checking")
put("allset.state", "no"); put("check.answer", "waiting")
check(P43.State(x43) == "checking", "State: no AllSet so far, the check still waits for an answer: checking")
put("check.answer", "noanswer")
check(P43.State(x43) == "missing", "State: no answer when the check finished: missing")
put("allset.state", "yes")
check(P43.State(x43) == "installed", "State: has AllSet: installed, whatever the check waits for")
put("game.status", "offline")
check(P43.State(x43) == "offline", "State: offline before anything else")
# The session's facts have one writer each (Util.lua's setters): who you are, whether you typed /allset, checked
check(P43.myGUID == w43.guid(LEAD) and P43.typed is False and P43.hasChecked in (None, False),
      "session: you are known after loading; no /allset and no check yet")
w43.slash(LEAD, "")
check(P43.typed is True and P43.hasChecked is True, "session: /allset sets typed and hasChecked")
