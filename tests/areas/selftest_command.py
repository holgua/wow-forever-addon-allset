"""`/allset-tests` and its commands (AllSet-Tests' SelfTest.lua, Holger, 12 Dec 2026, refine/allset-tests-command,
mockup https://claude.ai/artifact/E2haKE3CbZJiCPC47QtgRs): alone it shows the commands and what AllSet-Tests keeps and
starts nothing; a typo names the closest command; `screenshot` runs the self test; `purge` removes what AllSet-Tests
keeps at once (the names over players put back first), only the screenshots' times kept for
`scripts/selftest_report.py --purge`. Every answer has one shape: a title, then blocks of `key ... value` lines.
The self test's own start, done and stopped answers are checked in screens.py (tests/visual.py); simulate's in
simulate_group.py.

Run alone: python tests/run_tests.py selftest_command   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

WIDTH = 56      # the most characters an answer's line may have: no line wraps in the default chat frame (in game only)

w = World(party())
w.run(5)
g = w.g(LEAD)
T = w.tests(LEAD)
c = w.clients[LEAD]


def say(msg):
    """The answer to `/allset-tests <msg>`, as a player reads it"""
    n = len(w.prints(LEAD))
    g.NOW = w.now
    g.SlashCmdList.ALLSETTESTS(msg)
    return chat_plain(w.prints(LEAD)[n:])


# 1. The parser (unit): nothing or help, each command in any case, a typo with and without a command near it
parse = c.eval("function(m) local a, b, d = TESTS.ParseCommand(m) return { a or false, b or false, d or false } end")
cases = {"": ["help", False, False], "help": ["help", False, False], "  HELP ": ["help", False, False],
         "screenshot": ["screenshot", False, False], "SCREENSHOT": ["screenshot", False, False],
         "simulate": ["simulate", False, False], " Purge ": ["purge", False, False],
         "screenshto": [False, "screenshto", "screenshot"], "screenshots": [False, "screenshots", "screenshot"],
         "simulate-group": [False, "simulate-group", "simulate"], "sim": [False, "sim", "simulate"],
         "prge": [False, "prge", "purge"], "xyzzy": [False, "xyzzy", False]}
check_eq({k: list(parse(k).values()) for k in cases}, cases,
         "/allset-tests parser: help, each command in any case, a typo's closest command only when near")
check_eq([T.Distance("kitten", "sitting"), T.Distance("", "abc"), T.Distance("purge", "purge")], [3, 3, 0],
         "/allset-tests parser: edit distance")

# 2. The shape (unit): title, an empty line, a label line, two-space indented `key ... value` lines, an empty line
# between two blocks
lines = c.eval("""function() return TESTS.ChatLines("title", { { "first", { { "a", "1" }, { "b c", "2, 3" } } },
                                                             { "second", { { "d", "4" } } } }) end""")()
check_eq(chat_plain(list(lines.values())),
         ["AllSet-Tests: title", " ", "first:", "  a ... 1", "  b c ... 2, 3", " ", "second:", "  d ... 4"],
         "/allset-tests answers: a title, then blocks of indented key ... value lines, an empty line between")
check(list(lines.values())[0].startswith("|cffffcc00AllSet-Tests|r: ") and "|cff8a8a8a...|r" in list(lines.values())[3],
      "/allset-tests answers: AllSet-Tests in its yellow, the dots grey", list(lines.values()))

# 3. Alone, `/allset-tests` starts nothing: the commands and what it keeps (nothing yet)
out = say("")
check_eq(out, ["AllSet-Tests: %s" % T.VERSION, " ", "commands:", "  screenshot ... runs the self test",
               "  simulate ... adds four simulated players", "  purge ... removes everything in state", " ", "state:",
               "  kept ... nothing"],
         "/allset-tests: the commands and the state, nothing kept yet")
w.run(5)
check(T.selfTest is None and g.AllSetTests is None and not T.Simulating(),
      "/allset-tests: starts no self test and no simulated party")
check_eq(say("HELP"), out, "/allset-tests help: the same answer")

# 4. A typo: the closest command, then the commands; nothing started
out = say("screenshto")
check_eq(out[:3] + out[-3:], ['AllSet-Tests: no command "screenshto". Did you mean screenshot?', " ", "commands:",
                              "  screenshot ... runs the self test", "  simulate ... adds four simulated players",
                              "  purge ... removes everything in state"],
         "/allset-tests screenshto: did you mean screenshot, then the commands")
check_eq(say("xyzzy")[0], 'AllSet-Tests: no command "xyzzy"', "/allset-tests xyzzy: no command, no guess")
check_eq(say("a|b")[0], 'AllSet-Tests: no command "a||b"', "/allset-tests: a typed | can't start a chat code")
w.run(5)
check(T.selfTest is None, "/allset-tests typo: no self test started")

# 5. After a run, the state block reads the saved run. In the bags a Curved Dagger of Healing (its suffix a bonus ID in the
# link, as WoW Forever has it) and a plain one, for the probe of the bag window's links
c.execute("GEAR_DB[2632] = { 'INVTYPE_WEAPON', 8 }; CONTENTS[0] = { [1] = { 2632, 1, '::::::::13:1484:::1:12920::::::' }, [2] = { 2632, 1 } }")
w.fire(LEAD, "BAG_UPDATE_DELAYED")
w.run(5)
w.selftest(LEAD)
w.run(300)
saved = g.AllSetTests
probes = {p.name: p.value for p in g.AllSetTests.probes.values()} if saved.probes else {}
check_eq([probes.get("items in the bags with bonus IDs"), probes.get("their rebuilt link titled like the real link")],
         ["1", "1 of 1"], "/allset-tests screenshot: probes the rebuilt link of each item in the bags with bonus IDs")
check(saved is not None and saved.header is not None and saved.counts is not None, "/allset-tests screenshot: a run is saved")
shots = T.ShotCount(saved)
when = c.eval("function(t) return ('%d %s'):format(tonumber(date('%d', t)), date('%b, %H:%M', t)) end")
started, ended = when(saved.header.started), when(saved.ended)
counts = saved.counts
out = say("")
check_eq(out[out.index("state:"):], ["state:", "  last run ... %s" % started,
                                     "  results ... %d passed, %d failed, %d skipped" % (counts["pass"], counts["fail"], counts["skip"]),
                                     "  sync report ... %s" % ended, "  character fingerprint ... %s" % ended,
                                     "  screenshots taken ... %d" % shots],
         "/allset-tests: the state names the last run, its results, the sync report, the fingerprint, the screenshots")
check(shots > 10, "/allset-tests: the run's screenshots counted", shots)

# 6. Purge: at once, no question; the names over players a run still owes put back first; AllSetTests keeps only the
# screenshots' times for selftest_report.py --purge
g.CVARS.UnitNameOwn = "0"
c.execute("AllSetTests.namesBefore = { UnitNameOwn = '1' }")
out = say("purge")
check_eq(out, ["AllSet-Tests: purged", " ", "removed:", "  runs ... 1, the last %s" % started,
               "  sync report ... %s" % ended, "  character fingerprint ... %s" % ended, " ", "not removed:",
               "  screenshots ... %d files, in your Screenshots folder" % shots,
               "  remove them ... selftest_report.py --purge", " ", "written:",
               "  AllSet-Tests.lua ... at your next /reload"],
         "/allset-tests purge: what it removed, the screenshots it can't, when the file is written")
kept = g.AllSetTests
check_eq(sorted(kept.keys()) if kept else None, ["shotTimes"], "/allset-tests purge: only the screenshots' times kept")
times = kept and kept.shotTimes[1]
check(times and times.date == saved.header.date and times.started == saved.header.started and len(times.at) == shots,
      "/allset-tests purge: each run's date, start and screenshot times, as selftest_report.py matches them")
check(g.CVARS.UnitNameOwn == "1" and T.selfTest is None, "/allset-tests purge: the names over players put back first")
check_eq(say("")[-2:], ["state:", "  screenshots taken ... %d" % shots], "/allset-tests after a purge: only the screenshots")

# a run after the purge keeps the purged times; a purge then holds both
w.selftest(LEAD)
w.run(300)
both = T.ShotCount(g.AllSetTests)
check(g.AllSetTests.shotTimes is not None and both > shots, "/allset-tests: a run after a purge keeps the purged times", both)
say("purge")
check(len(g.AllSetTests.shotTimes) == 2 and T.ShotCount(g.AllSetTests) == both,
      "/allset-tests purge: the purged times and the new run's", list(g.AllSetTests.keys()))

# a purge with only the times left removes them; then there is nothing to purge
out = say("purge")
check_eq(out[:4] + out[-4:], ["AllSet-Tests: purged", " ", "removed:", "  screenshot times ... %d files" % both,
                              "  remove them ... by hand", " ", "written:", "  AllSet-Tests.lua ... at your next /reload"],
         "/allset-tests purge: the times left removed")
check(g.AllSetTests is None, "/allset-tests purge: nothing kept")
check_eq(say("purge"), ["AllSet-Tests: nothing to purge", " ", "state:", "  kept ... nothing"],
         "/allset-tests purge: nothing to purge says so with the state")

# a purge while the self test runs is refused
w.selftest(LEAD)
w.run(2)
check_eq(say("purge"), ["AllSet-Tests: self test still running", " ", "run:", "  results ... a window opens at the end"],
         "/allset-tests purge: refused while the self test runs")
w.run(300)

# 7. Every answer's line fits the chat frame
# (a typo's title holds what the player typed)
long_ = [l for l in w.prints(LEAD) if (l.startswith("|cffffcc00AllSet-Tests|r") and "no command" not in l) or l.startswith("  ")]
check_eq([l for l in chat_plain(long_) if len(l) > WIDTH], [], "/allset-tests answers: every line at most %d characters" % WIDTH)

# 8. The talent window's screenshot waits for the talents' icons (Holger's run of 28 Dec 2026: it was taken before the game
# had loaded them, a window of question marks). Your own talents' icons come late: the step waits and takes the picture once
# they are drawn; icons that never come fail the step (and the picture is taken anyway)
TABS = [(11750, "Arms", 132355), (11757, "Fury", 132347), (11770, "Protection", 134952)]
NODES = [(1, 0, 0, 5, 5, 12282), (1, 0, 1, 5, 0, 16462, [4]), (1, 1, 0, 2, 0, 12285), (1, 2, 1, 1, 0, 12292),
         (1, 2, 2, 3, 0, 12700), (2, 0, 1, 5, 3, 12321), (2, 1, 3, 5, 0, 12320, [8]), (2, 1, 2, 2, 0, 12323),
         (3, 0, 0, 5, 0, 12298)]


def talent_run(release):
    """The self test on a client whose own talents' icons the game hasn't loaded; release: whether the game loads them
    3 s after the talent window opens. Returns the run's lines and whether the Talent window's screenshot was taken"""
    p = party()
    p[0].update(talent_tabs=TABS, talent_nodes=NODES, talent_tree=791)
    wt = World(p)
    wt.run(5)
    gt, ct = wt.g(LEAD), wt.clients[LEAD]
    for n in NODES:
        gt.SPELL_ICONS[n[5]] = False
    wt.selftest(LEAD)
    up = ct.eval("function() return AllSetTalentWindow and AllSetTalentWindow:IsShown() end")
    waited = 0
    while not up() and waited < 300:
        wt.run(0.5)
        waited += 0.5
    wt.run(3)
    named = ct.eval("function() for _, s in ipairs(AllSetTests.screens or {}) do if s.name == 'Talent window' then return true end end return false end")
    early = named()
    if release:
        for n in NODES:
            gt.SPELL_ICONS[n[5]] = None
        wt.fire(LEAD, "SPELL_DATA_LOAD_RESULT", NODES[0][5], True)
    wt.run(300)
    lines = gt.LOAD_TESTS().SelfTestText(gt.LOAD_TESTS().selfTest).split("\n")
    return lines, early, named()


lines, early, taken = talent_run(True)
check(not early and taken and not any("Talent window: " in l and "without their icon" in l for l in lines),
      "/allset-tests: the Talent window waits for the icons, then takes its screenshot", (early, taken))
lines, early, taken = talent_run(False)
check(not early and taken and "Fail Talent window: 9 talents still without their icon after 10 s" in lines,
      "/allset-tests: icons that never come fail the Talent window step, its screenshot taken anyway",
      (early, taken, [l for l in lines if "Talent window" in l][:3]))
