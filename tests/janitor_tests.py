# The code janitor's script (scripts/janitor.py, .claude/skills/code-janitor/SKILL.md; Holger, 7 Dec 2026): the areas
# and their rotation, the lines it counts, what it may not touch, and the verdict that keeps or discards a night's run.
# Run by run_tests.py, which defines check() and REPO.
import copy as _copy
import datetime as _dt
import importlib.util as _ilu
import tempfile

_spec = _ilu.spec_from_file_location("janitor", os.path.join(REPO, "scripts", "janitor.py"))
jan = _ilu.module_from_spec(_spec)
_spec.loader.exec_module(jan)

# The areas: every add-on file and every test file in exactly one, so nothing is never cleaned up
_areas = jan.areas()
_all = [f for _, fs in _areas for f in fs]
check(len(_all) == len(set(_all)), "janitor: no file is in two areas")
check(set(jan.toc_files()) <= set(_all), "janitor: every add-on file in AllSet.toc is in an area: %s"
      % sorted(set(jan.toc_files()) - set(_all)))
check(set(jan.test_files()) <= set(_all), "janitor: every test file is in an area: %s"
      % sorted(set(jan.test_files()) - set(_all)))
check("tests/janitor_tests.py" not in _all and "scripts/janitor.py" not in _all,
      "janitor: the janitor's own script and test are in no area (it never changes itself)")
check(all(f in dict(_areas)["network"] for f in ("Comm.lua", "RowSync.lua", "Watch.lua")),
      "janitor: an add-on area is a layer, read from the file's -- Layer: line")

# The rotation: the three runs of a night take three different areas, and every area comes round
_night = _dt.date(2026, 12, 8)
_names = [jan.area_for(_night, r)[0] for r in (1, 2, 3)]
check(len(set(_names)) == 3, "janitor: the three runs of a night take three different areas: %s" % _names)
_seen = {jan.area_for(jan.EPOCH + _dt.timedelta(days=d), r)[0] for d in range(len(_areas)) for r in (1, 2, 3)}
check(_seen == {n for n, _ in _areas}, "janitor: every area comes round within as many nights as there are areas")
check(jan.area_for(_night, 1) == jan.area_for(_night, 1), "janitor: a night's area is the same when asked again")

# Lines of code: comments and blank lines don't count (they are never cut to win lines)
_tmp = tempfile.mkdtemp()
with open(os.path.join(_tmp, "x.lua"), "w") as _f:
    _f.write("-- a comment\n\nlocal a = 1 -- trailing\n--[[ a\nblock ]]\n    --\nreturn a\n")
with open(os.path.join(_tmp, "y.py"), "w") as _f:
    _f.write("# comment\n\nx = 1\n    # indented comment\ny = 2\n")
_root = jan.REPO
jan.REPO = _tmp
check(jan.code_lines("x.lua") == 2 and jan.code_lines("y.py") == 2,
      "janitor: lines of code leave out blank lines and comment lines, Lua's block comments too")
jan.REPO = _root

# Off limits
check(jan.off_limits(".github/workflows/test.yml") and jan.off_limits("tests/visual/golden/party.png")
      and jan.off_limits("AllSet.toc") and jan.off_limits("scripts/janitor.py") and jan.off_limits("CHANGELOG.md")
      and jan.off_limits(".claude/skills/code-janitor/SKILL.md"),
      "janitor: workflows, golden pictures, the .toc, the changelog and the janitor itself are off limits")
check(not jan.off_limits("Rules.lua") and not jan.off_limits("tests/areas/badges.py")
      and not jan.off_limits("changes/301-janitor-rules.md"),
      "janitor: the add-on, the tests and the run's own fragment may change")

# The verdict
def _snap(lines=11000, tests=13000, seconds=100.0, wire="w", chat="c", saved="s", counts=None, memory=500.0,
          checks=None, screens="p", golden=True, luacheck=0, uncovered=None):
    d = {"files": {"a": {"checks": checks or [[True, "one"], [True, "two"]], "wire": wire, "chat": chat,
                         "saved": saved, "counts": counts or {"Roster": 4}, "memory_kb": memory, "seconds": seconds}},
         "addon_lines": lines, "test_lines": tests, "seconds": seconds, "screens": screens,
         "golden_pictures_match": golden, "golden_report": [], "luacheck": luacheck}
    if uncovered is not None:
        d["uncovered"] = uncovered
    return d


_b = _snap()
check(jan.compare(_b, _copy.deepcopy(_b))[0] == 2, "janitor: the same snapshot twice is the stop rule (nothing better)")
check(jan.compare(_b, _snap(lines=10970))[0] == 0, "janitor: 30 fewer add-on lines with nothing else changed is kept")
check(jan.compare(_b, _snap(lines=10990))[0] == 2, "janitor: 10 fewer add-on lines is below the stop rule's margin")
check(jan.compare(_b, _snap(tests=12950))[0] == 0 and jan.compare(_b, _snap(seconds=90.0))[0] == 0,
      "janitor: 50 fewer test lines, or a tenth quicker tests, is kept")
for _what, _after in (("the messages sent", _snap(lines=10900, wire="x")), ("a chat line", _snap(lines=10900, chat="x")),
                      ("the saved file", _snap(lines=10900, saved="x")), ("a screen", _snap(lines=10900, screens="x")),
                      ("a golden picture", _snap(lines=10900, golden=False))):
    check(jan.compare(_b, _after)[0] == 1, "janitor: a change to %s is discarded, however many lines it saves" % _what)
for _what, _after in (("a failing check", _snap(lines=10900, checks=[[True, "one"], [False, "two"]])),
                      ("more work per frame", _snap(lines=10900, counts={"Roster": 5})),
                      ("more memory", _snap(lines=10900, memory=520.0)),
                      ("slower tests", _snap(lines=10900, seconds=120.0)),
                      ("a luacheck warning", _snap(lines=10900, luacheck=1))):
    check(jan.compare(_b, _after)[0] == 1, "janitor: %s is discarded, however many lines it saves" % _what)
check(jan.compare(_snap(uncovered=["Rules.lua: A"]), _snap(lines=10900, uncovered=["Rules.lua: A", "Chat.lua: B"]))[0] == 1,
      "janitor: a function no test calls any more is discarded")
check(jan.compare(_snap(uncovered=["Rules.lua: A"]), _snap(uncovered=[]))[0] == 0,
      "janitor: a dead function removed (one fewer no test calls) is kept")
check(jan.compare(_b, _snap(seconds=105.0, lines=10900))[0] == 0,
      "janitor: test time within the noise (5% slower) isn't worse")
_code, _out = jan.compare(_b, _snap(lines=10950, checks=[[True, "one"]]))
check(_code == 0 and any("checks gone" in l for l in _out) and "| Add-on lines of code | 11000 | 10950 | -50 |" in _out,
      "janitor: the report names checks gone and has the before and after table for the pull request: %r" % _out)
check(jan.compare({"files": {}}, _b)[0] == 3, "janitor: a snapshot without test files can't be compared")
check(jan.steady("table at 0x1a2b3c, /tmp/tmpab_1/x.jpg") == "table at 0x?, /tmp/?",
      "janitor: table addresses and temporary paths, which change from run to run, are taken out before comparing")
