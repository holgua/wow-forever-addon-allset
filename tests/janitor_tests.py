# The code janitor's script (scripts/janitor.py, .claude/skills/code-janitor/SKILL.md; Holger, 7 Dec 2026): the areas
# and their rotation, the lines it counts, what it may not touch, and the verdict that keeps or discards a night's run.
# Run by run_tests.py, which defines check() and REPO.
import copy as _copy
import datetime as _dt
import importlib.util as _ilu
import json
import subprocess as _sp
import tempfile

_spec = _ilu.spec_from_file_location("janitor", os.path.join(REPO, "scripts", "janitor.py"))
jan = _ilu.module_from_spec(_spec)
_spec.loader.exec_module(jan)

# The areas: every add-on file and every test file in exactly one, so nothing is never cleaned up
_areas = jan.areas()
_all = [f for _, fs in _areas for f in fs]
check(len(_all) == len(set(_all)), "janitor: no file is in two areas")
_free = lambda fs: {f for f in fs if not jan.off_limits(f)}
check(_free(jan.toc_files()) <= set(_all), "janitor: every add-on file in AllSet.toc a run may change is in an area: %s"
      % sorted(_free(jan.toc_files()) - set(_all)))
check(_free(jan.test_files()) <= set(_all), "janitor: every test file a run may change is in an area: %s"
      % sorted(_free(jan.test_files()) - set(_all)))
check("tests/janitor_tests.py" not in _all and "scripts/janitor.py" not in _all,
      "janitor: the janitor's own script and test are in no area (it never changes itself)")
check(all(f in dict(_areas)["network"] for f in ("Comm.lua", "RowSync.lua", "Watch.lua")),
      "janitor: an add-on area is a layer, read from the file's -- Layer: line")
check(dict(_areas)["details tab"] == ["Bar.lua", "DetailsRows.lua", "DetailsHovers.lua"],
      "janitor: the Details tab's bar, rows and hovers are an area of their own (named in areas(): a file renamed or split "
      "is named there again)", dict(_areas)["details tab"])

# The rotation: one run every 3 days (Holger, 7 and 29 Dec 2026), the areas in order, every area once within as many
# runs as there are areas, though the runs are 3 days apart and the areas 9; an extra run by hand (run 2) takes the next area
_night = _dt.date(2026, 12, 8)
_step = _dt.timedelta(days=jan.NIGHTS_PER_RUN)
_order = [jan.area_for(jan.EPOCH + _step * d, 1)[0] for d in range(len(_areas))]
check(jan.RUNS_PER_NIGHT == 1 and jan.NIGHTS_PER_RUN == 3 and _order == [n for n, _ in _areas],
      "janitor: one run every 3 days takes the areas in order, each once within as many runs as there are areas: %s" % _order)
check(jan.area_for(_night, 2) == jan.area_for(_night + _step, 1),
      "janitor: an extra run by hand (run 2) takes the area of the next run")
check(jan.area_for(_night, 1) == jan.area_for(_night + _dt.timedelta(days=1), 1),
      "janitor: the nights between two runs keep the same area")
check(jan.area_for(_night, 1) == jan.area_for(_night, 1), "janitor: a night's area is the same when asked again")

# A recording is the same from run to run, also of a test file that asks for LuaJIT (the movements; 24 Dec 2026)
_dir = tempfile.mkdtemp()
_file = os.path.join(_dir, "walk.py")
with open(_file, "w") as _f:
    _f.write("use_luajit()\nw = World(party()[:1])\nw.clients[LEAD].execute('local t = {}; for i = 1, 40 do t[\"key\" .. i] = i end; '\n"
             "    'for k in pairs(t) do DEFAULT_CHAT_FRAME:AddMessage(k) end')\n"
             "check(True, 'walked %s' % {'key%d' % i for i in range(40)})\n")
_got = []
for _i in (1, 2):
    _out = os.path.join(_dir, "%d.json" % _i)
    _p = _sp.run([sys.executable, os.path.join(REPO, "scripts", "janitor.py"), "--one", "walk", _file, _out],
                 capture_output=True, text=True, env=jan.steady_env())
    with open(_out) as _f:
        _got.append(json.load(_f))
check(len(_got[0]["checks"]) == 1 and _got[0]["checks"][0][0] and _got[0]["chat_lines"] >= 40
      and all(_got[0][k] == _got[1][k] for k in ("checks", "wire", "chat", "saved", "lua_work")),
      "janitor: two runs of a test file that asks for LuaJIT and names a check by a Python set record the same", _got)

# Lines of code: comments and blank lines don't count (they are never cut to win lines), characters without spaces
_tmp = tempfile.mkdtemp()
with open(os.path.join(_tmp, "x.lua"), "w") as _f:
    _f.write("-- a comment\n\nlocal a = 1 -- trailing\n--[[ a\nblock ]]\n    --\nreturn a\n")
with open(os.path.join(_tmp, "y.py"), "w") as _f:
    _f.write("# comment\n\nx = 1\n    # indented comment\ny = 2  # trailing\n")
_root = jan.REPO
jan.REPO = _tmp
check(jan.code_lines("x.lua") == (2, len("locala=1") + len("returna")) and jan.code_lines("y.py") == (2, 6),
      "janitor: lines of code leave out blank lines and comment lines, Lua's block comments too; characters leave out "
      "spaces and trailing comments: %r %r" % (jan.code_lines("x.lua"), jan.code_lines("y.py")))
jan.REPO = _root

# Off limits: what players install besides the Lua, the release, the golden pictures, the recorders the proof stands on
check(all(jan.off_limits(p) for p in (".github/workflows/test.yml", "tests/visual/golden/party.png", "AllSet.toc",
                                      "scripts/janitor.py", "CHANGELOG.md", ".claude/skills/code-janitor/SKILL.md",
                                      "tests/harness.py", "tests/mock.lua", "tests/visual.py", "tests/run_tests.py",
                                      "tests/visual_report.py")),
      "janitor: workflows, golden pictures, the .toc, the changelog, the janitor and the proof's recorders are off limits")
check(not jan.off_limits("Rules.lua") and not jan.off_limits("tests/areas/badges.py"),
      "janitor: the add-on and the test files may change")
check(not any(jan.off_limits(f) for _, fs in _areas for f in fs), "janitor: no area holds a file that is off limits")
check(jan.FRAGMENT.match("changes/code-janitor-2026-12-08-run2-other-screens.md")
      and not jan.FRAGMENT.match("changes/301-bags.md") and not jan.FRAGMENT.match("changes/code-janitor-rules.md"),
      "janitor: a run's fragment is changes/code-janitor-<date>-run<n>-<area>.md, no pull request number needed")
_rn_spec = _ilu.spec_from_file_location("release_notes_j", os.path.join(REPO, "scripts", "release_notes.py"))
_rn = _ilu.module_from_spec(_rn_spec); _rn_spec.loader.exec_module(_rn)
_frag = "- **Code janitor: rules.** No change for players.\n\nNotes: reread\n"
check(_rn.problems("code-janitor-2026-12-08-run1-rules.md", _frag) == []
      and _rn.order(["code-janitor-2026-12-09-run1-network.md", "code-janitor-2026-12-08-run3-tests-a.md",
                     "code-janitor-2026-12-08-run1-rules.md"])[0] == "code-janitor-2026-12-08-run1-rules.md",
      "janitor: the fragment passes scripts/release_notes.py check and sorts by night and run in CHANGELOG.md")
check(jan.off_limits("tests/areas/layers.py") and jan.off_limits("scripts/version.py"),
      "janitor: the layer guard's lists and the scripts that run releases and CI are off limits")
_missing = [p for p in jan.OFF_LIMITS if not os.path.exists(os.path.join(jan.REPO, p))]
check(_missing == [], "janitor: every off-limits path exists in the repository (a stale name protects nothing): %s" % _missing)


# The verdict
def _snap(lines=11000, tests=13000, cpu=100.0, work=50000, wire="w", chat="c", saved="s", counts=None, memory=500.0,
          checks=None, screens="p", golden=True, luacheck=0, uncovered=None, addon="A", chars=None, tchars=None,
          files=None, canaries=None, unstable=None):
    d = {"files": files or {"a": {"checks": checks or [[True, "one"], [True, "two (3 KB)"]], "wire": wire,
                                  "chat": chat, "saved": saved, "counts": counts or {"Roster": 4}, "memory_kb": memory,
                                  "cpu": cpu, "lua_work": work, "unstable": unstable or []}},
         "addon": addon, "addon_lines": lines, "addon_chars": chars if chars is not None else lines * 30,
         "test_lines": tests, "test_chars": tchars if tchars is not None else tests * 30, "cpu": cpu, "lua_work": work,
         "screens": screens, "golden_pictures_match": golden, "golden_report": [], "luacheck": luacheck}
    if uncovered is not None:
        d["uncovered"] = uncovered
    if canaries is not None:
        d["canaries"] = canaries
    return d


_b = _snap()
check(jan.compare(_snap(uncovered=[]), _snap(uncovered=[]))[0] == 2, "janitor: the same snapshot twice is the stop rule (nothing better)")
check(jan.compare(_b, _snap(lines=10970, addon="B"))[0] == 0,
      "janitor: 30 fewer add-on lines of code with nothing else changed is kept")
check(jan.compare(_b, _snap(lines=10990, addon="B"))[0] == 2, "janitor: 10 fewer add-on lines is below the stop rule's margin")
check(jan.compare(_b, _snap(lines=10970, chars=11000 * 30, addon="B"))[0] == 2,
      "janitor: fewer lines with as many characters (lines joined) is not better")
check(jan.compare(_b, _snap(work=45000, addon="B"))[0] == 0, "janitor: a tenth less Lua work in the tests is kept")
check(jan.compare(_b, _snap(cpu=70.0, work=49000, addon="B"))[0] == 2,
      "janitor: less CPU time is the machine's noise, not better; 2% less Lua work is below the margin")
check(jan.compare(_b, _snap(lines=10900, cpu=115.0, work=50100, addon="B"))[0] == 0,
      "janitor: CPU time within the machine's noise and a helper call's worth of Lua work aren't worse")
for _what, _after in (("the messages sent", _snap(lines=10900, wire="x")), ("a chat line", _snap(lines=10900, chat="x")),
                      ("the saved variables", _snap(lines=10900, saved="x")),
                      ("a screen", _snap(lines=10900, screens="x"))):
    _after["addon"] = "B"
    check(jan.compare(_b, _after)[0] == 1, "janitor: an add-on run that changes %s is discarded, however many lines "
          "it saves" % _what)
check(jan.compare(_b, _snap(lines=10900, golden=False))[0] == 1, "janitor: a golden picture changed is discarded")
for _what, _after in (("a failing check", _snap(lines=10900, checks=[[True, "one"], [False, "two (3 KB)"]])),
                      ("more work per frame", _snap(lines=10900, counts={"Roster": 5})),
                      ("more memory", _snap(lines=10900, memory=520.0)),
                      ("more Lua work", _snap(lines=10900, work=51000)),
                      ("far more CPU time", _snap(lines=10900, cpu=130.0)),
                      ("a luacheck warning", _snap(lines=10900, luacheck=1)),
                      ("a test file gone", _snap(lines=10900, files={"b": _snap()["files"]["a"]})),
                      ("a check gone", _snap(lines=10900, checks=[[True, "one"]]))):
    _after["addon"] = "B"
    check(jan.compare(_b, _after)[0] == 1, "janitor: %s is discarded, however many lines it saves" % _what)
check(jan.compare(_snap(unstable=[jan.check_key("two (3 KB)")]),
                  _snap(lines=10900, checks=[[True, "one"], [True, "two (4 KB)"]], addon="B"))[0] == 0,
      "janitor: a check whose name printed other numbers in the baseline's two runs is the same check with another number")
check(jan.compare(_snap(uncovered=[], canaries=["a"]), _snap(tests=12950, uncovered=[], canaries=["a"],
                                                              checks=[[True, "one"], [True, "two (9 KB)"]]))[0] == 1,
      "janitor: a check whose number changed when its name never moved (a budget raised) is a check changed")
check(jan.compare(_snap(uncovered=["Rules.lua: A"]), _snap(lines=10900, uncovered=["Rules.lua: A", "Chat.lua: B"],
                                                            addon="B"))[0] == 1,
      "janitor: a function no test calls any more is discarded")
check(jan.compare(_snap(uncovered=["Rules.lua: A"]), _snap(uncovered=[], addon="B"))[0] == 0,
      "janitor: a dead function removed (one fewer no test calls) is kept")

# A test run: no add-on file changed, so its tests may record other things, but no check goes unexplained
_full = dict(uncovered=[], canaries=["chat line", "check weight"])
_t = _snap(tests=12950, wire="x", chat="y", saved="z", screens="q", **_full)
check(jan.compare(_snap(**_full), _t)[0] == 0, "janitor: a test run may change what its own tests record")
check(jan.compare(_snap(), _snap(tests=12950))[0] == 3 and jan.compare(_snap(uncovered=[]), _snap(tests=12950, uncovered=[]))[0] == 3,
      "janitor: a test run is kept only with both snapshots taken with coverage and the planted faults")
check(jan.compare(_snap(), _snap(tests=12950, wire="x"))[0] == 3,
      "janitor: without them, a test run's own recordings changing is still no Discard (so finding a bad idea works)")
check(jan.compare(_snap(**_full), _snap(tests=12950, uncovered=[], canaries=["chat line"]))[0] == 1,
      "janitor: a test run after which the tests no longer catch a planted fault is discarded (a check loosened)")
_gone = _snap(tests=12950, checks=[[True, "one"]], **_full)
check(jan.compare(_snap(**_full), _gone)[0] == 1, "janitor: a test run that deletes a check without naming its "
      "replacement is discarded")
_code, _out = jan.compare(_snap(**_full), _gone, {"two (3 KB)": "one"})
check(_code == 0 and any("still tests it" in l for l in _out),
      "janitor: a deleted check named with the check that still tests it is kept and listed for the pull request")
check(jan.compare(_snap(**_full), _gone, {"two (3 KB)": "nothing like it"})[0] == 1,
      "janitor: the check named as the replacement must exist")
_apply = [n for n, f, old, _ in jan.CANARIES if open(os.path.join(REPO, f), encoding="utf-8").read().count(old) == 1]
check(all(old != new for _, _, old, new in jan.CANARIES) and len(_apply) * 2 >= len(jan.CANARIES),
      "janitor: at least half the planted faults still find their text in their file (a fault whose text changed is "
      "left out; give it a new text in CANARIES): %s" % _apply)
_code, _out = jan.compare(_b, _snap(lines=10950, addon="B"))
check(_code == 0 and "| Add-on lines of code | 11000 | 10950 | -50 |" in _out,
      "janitor: the report has the before and after table for the pull request: %r" % _out)
check(jan.compare({"files": {}}, _b)[0] == 3, "janitor: a snapshot without test files can't be compared")
check(jan.steady("table at 0x1a2b3c, /tmp/tmpab_1/x.jpg, {0: '/tmp/a+b/W.jpg'}") == "table at 0x?, /tmp/?, {0: '/tmp/?'}",
      "janitor: table addresses and temporary paths, which change from run to run, are taken out before comparing")
_scr = '{"commit": "%s", "screens": [{"id": "party", "text": "table: 0x1a2b3c"}], "checks": []}'
check(jan.screens_digest(_scr % "aaa Release 1") == jan.screens_digest(_scr % "bbb Code janitor")
      and jan.screens_digest(_scr % "a") != jan.screens_digest(_scr.replace("party", "raid") % "a"),
      "janitor: the screens' hash leaves out the commit line, not a screen")

# Tonight's work (Holger, 8 Dec 2026): skip while pull requests wait to merge; else the first area from tonight's, in
# rotation order, that changed since its last visit; skip when none did
_n = [n for n, _ in _areas]
_tonight = jan.area_for(_night, 1)[0]
_i = _n.index(_tonight)
_rot = _n[_i:] + _n[:_i]
_clean = {n: ("2026-12-07", 1, "abc", "nothing kept") for n in _n}
_none = lambda sha, fs: []
check(jan.pick(_night, 1, [{"number": 7, "draft": False, "janitor": False, "files": []},
                           {"number": 9, "draft": False, "janitor": False, "files": []}], _clean, _none)
      == ("skip", "2 pull requests open (#7, #9)"), "janitor: a night with pull requests waiting to merge is skipped")
check(jan.pick(_night, 1, [{"number": 8, "draft": True, "janitor": False, "files": []}], _clean, _none)
      == ("skip", "no area changed"), "janitor: a draft pull request doesn't wait to merge; with no area changed the "
      "night is skipped")
check(jan.pick(_night, 1, [], {}, _none)[0] == _tonight, "janitor: an area never cleaned (no log) counts as changed")
_got = jan.pick(_night, 1, [], _clean, lambda sha, fs: ["Bags: one more row"] if fs == dict(_areas)[_rot[2]] else [])
check(_got[0] == _rot[2] and _got[2][:2] == ["%s: clean since 2026-12-07" % _rot[0], "%s: clean since 2026-12-07" % _rot[1]],
      "janitor: the clean areas are passed over, in rotation order, to the first that changed: %r" % (_got,))
check(jan.pick(_night, 1, [], _clean, lambda sha, fs: None)[0] == _tonight,
      "janitor: an area whose last visit git doesn't know counts as changed")
_more = dict(_clean, **{_tonight: ("2026-12-07", 1, "abc", "kept, more left")})
check(jan.pick(_night, 1, [], _more, _none)[0] == _tonight, "janitor: an area whose last run saw more left comes again")
_mine = {"number": 11, "draft": False, "janitor": True, "files": dict(_areas)[_tonight]}
check(jan.pick(_night, 1, [_mine], {}, _none)[0] == _rot[1],
      "janitor: the janitor's own open pull request doesn't skip the night; its area is passed over")
check(jan.pick(_night, 2, [], {}, _none)[0] == jan.area_for(_night, 2)[0], "janitor: an extra run 2 starts at its own area")
# The logs and git: the newest log per area, the janitor's merges and the releases are no change
_root = jan.REPO
jan.REPO = tempfile.mkdtemp()
os.makedirs(os.path.join(jan.REPO, "docs", "janitor"))
for _name, _text in (("README.md", "# The code janitor's log\n"),
                     ("2026-12-07-run1.md", "# 2026-12-07, run 1: rules\n\nResult: nothing kept\nStarted from: aaa\n"),
                     ("2026-12-16-run1.md", "# 2026-12-16, run 1: rules\n\nResult: kept, more left\nStarted from: bbb\n"),
                     ("2026-12-08-run1.md", "# 2026-12-08, run 1: network\n\nResult: nothing kept\nStarted from: ccc\n")):
    with open(os.path.join(jan.REPO, "docs", "janitor", _name), "w") as _f:
        _f.write(_text)
check(jan.last_visits() == {"rules": ("2026-12-16", 1, "bbb", "kept, more left"),
                            "network": ("2026-12-08", 1, "ccc", "nothing kept")},
      "janitor: each area's last visit is its newest run log, read from the log's first line: %r" % jan.last_visits())
jan.REPO = _root
_git = jan.git
jan.git = lambda *a: "Code janitor, rules: one table (#300)\nRelease 210-alpha\nBags: one more row (#301)\n"
check(jan.changes_since("abc", ["Bags.lua"]) == ["Bags: one more row (#301)"],
      "janitor: the janitor's own merges and the releases don't count as a change to an area")
jan.git = lambda *a: None
check(jan.changes_since("abc", ["Bags.lua"]) is None, "janitor: a commit git doesn't know counts as changed")
jan.git = _git
check(jan.changes_since(_git("rev-parse", "HEAD").strip(), ["Bags.lua"]) == [],
      "janitor: nothing changed since the commit checked out")
