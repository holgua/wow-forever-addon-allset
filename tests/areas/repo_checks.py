"""Checks of the repository: the .toc's Notes and icon, the lint, personal data and secrets in committed files

Run alone: python tests/run_tests.py repo_checks   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

# ---------------------------------------------------------------------------
# The description in the game's AddOns list (## Notes in AllSet.toc)
# ---------------------------------------------------------------------------
ROOT = REPO
toc = dict(re.findall(r"^## ([\w-]+): (.*)$", open(os.path.join(ROOT, "AllSet.toc"), encoding="utf-8").read(), re.M))
notes = toc.get("Notes", "")
check(notes and len(notes) <= 300 and "..." not in notes and "\u2026" not in notes,
      "toc: Notes is there, at most 300 characters, nothing cut short (%d)" % len(notes))
# Rereading the Notes is the "Notes: reread" line of each changelog fragment (release_notes_tests.py) since the
# release writes the version (Holger, 4 Dec 2026); X-Notes-Checked, a version in every pull request, is gone
check("X-Notes-Checked" not in toc,
      "toc: no X-Notes-Checked (a branch from before changelog fragments): end your changes/ file with "
      "\"Notes: reread\" instead")
# The Notes name Durability and Fit, the two equipment checks (Holger, 9 Dec 2026: Condition split in two), and no
# longer Condition
check("Durability, Fit" in notes and "Condition" not in notes,
      "toc: Notes name Durability and Fit among what a red row says to fix, not Condition: %r" % notes)

# The add-on's own icon (AddOns list and add-on menu) ships in the add-on folder
check(toc.get("IconTexture") == "Interface\\AddOns\\AllSet\\Media\\AllSet", "toc: icon is AllSet's own texture")

# Add-on managers show X-Website: AllSet's website, the page for players a leader sends AllSet to (Holger, 14 Dec 2026)
check(toc.get("X-Website") == "https://allset-forever.pages.dev/",
      "toc: X-Website is AllSet's website", toc.get("X-Website"))

# AllSet-Tests' toc (the self test's add-on for testers, 8 Dec 2026): the same game, loaded after AllSet, a sub-addon
# under it in the AddOns list, its own saved run, never on CurseForge
tests_toc = dict(re.findall(r"^## ([\w-]+): (.*)$", open(os.path.join(ROOT, "AllSet-Tests", "AllSet-Tests.toc"),
                                                         encoding="utf-8").read(), re.M))
check_eq({k: tests_toc.get(k) for k in ("Interface", "Title", "Dependencies", "Group", "SavedVariables", "Version")},
         {"Interface": toc.get("Interface"), "Title": "AllSet-Tests", "Dependencies": "AllSet", "Group": "AllSet",
          "SavedVariables": "AllSetTests", "Version": "@project-version@"},
         "toc: AllSet-Tests.toc has AllSet's interface number, depends on AllSet, sits under it, saves AllSetTests")
check("X-Curse-Project-ID" not in tests_toc and len(tests_toc.get("Notes", "")) <= 300,
      "toc: AllSet-Tests.toc has no CurseForge project and Notes of at most 300 characters")
# AllSet_Bosses' toc (the bosses' texts, 23 Dec 2026): in AllSet's zip as a folder of its own, loaded by the game on demand
bosses_toc = dict(re.findall(r"^## ([\w-]+): (.*)$", open(os.path.join(ROOT, "AllSet_Bosses", "AllSet_Bosses.toc"),
                                                          encoding="utf-8").read(), re.M))
check_eq({k: bosses_toc.get(k) for k in ("Interface", "Dependencies", "Group", "LoadOnDemand", "SavedVariables", "Version", "X-Curse-Project-ID")},
         {"Interface": toc.get("Interface"), "Dependencies": "AllSet", "Group": "AllSet", "LoadOnDemand": "1",
          "SavedVariables": None, "Version": "@project-version@", "X-Curse-Project-ID": None},
         "toc: AllSet_Bosses.toc has AllSet's interface number, depends on AllSet, sits under it, loads on demand, saves nothing")
_notes = bosses_toc.get("Notes", "")
check(0 < len(_notes) <= 300 and "..." not in _notes, "toc: AllSet_Bosses.toc has Notes of at most 300 characters", _notes)
check("move-folders:\n  AllSet/AllSet_Bosses: AllSet_Bosses\n" in open(os.path.join(ROOT, ".pkgmeta")).read(),
      "toc: the packager puts AllSet_Bosses beside AllSet in the one zip (.pkgmeta)")
# The packager reads ".pkgmeta" line by line: a comment after an entry becomes part of its name (8 Dec 2026, PR 325's
# first run packed AllSet-Tests into AllSet's zip), so the entry must be the whole line.
check("AllSetSelfTest" not in toc.get("SavedVariables", "")
      and "  - AllSet-Tests" in open(os.path.join(ROOT, ".pkgmeta")).read().splitlines(),
      "toc: AllSet saves no self-test run, and its zip leaves AllSet-Tests out (.pkgmeta, the entry alone on its line)")
tga = open(os.path.join(ROOT, "Media", "AllSet.tga"), "rb").read()
tw, th = tga[12] | tga[13] << 8, tga[14] | tga[15] << 8
check(tga[2] == 2 and tga[16] == 32 and (tw, th) == (64, 64),
      "icon is an uncompressed 32-bit 64x64 TGA (%dx%d, %d-bit, type %d)" % (tw, th, tga[16], tga[2]))
check(len(tga) >= 18 + tga[0] + 64 * 64 * 4, "icon TGA holds all its pixels")

# luacheck (settings in .luacheckrc): the same check as the Tests workflow's lint job, run here when luacheck is on the
# PATH, so a change is linted before it is pushed. Without it the lint is skipped with a line saying so (CI still runs it).
def lint_outcome(found, returncode, output):
    """(passed, line) for the lint check: None when luacheck is not installed, a pass or a fail otherwise."""
    if not found:
        return None, "lint: luacheck is not installed here, so the lint check is skipped (the Tests workflow runs it)"
    if returncode == 0:
        return True, "lint: luacheck passed"
    return False, "lint: luacheck found problems:\n" + output.strip()


check(lint_outcome(False, 0, "")[0] is None, "lint: without luacheck the check is skipped, not failed")
check(lint_outcome(True, 0, "")[0] is True, "lint: luacheck exit 0 passes")
check(lint_outcome(True, 1, "x.lua:1:1: (W111)")[0] is False, "lint: luacheck exit 1 fails")
check("W111" in lint_outcome(True, 1, "x.lua:1:1: (W111)")[1], "lint: a failure prints luacheck's own lines")

import shutil  # noqa: E402
import subprocess  # noqa: E402
_luacheck = shutil.which("luacheck")
if _luacheck:
    _lint = subprocess.run([_luacheck, ".", "--codes"], cwd=REPO, capture_output=True, text=True)
    _lint_ok, _lint_line = lint_outcome(True, _lint.returncode, _lint.stdout + _lint.stderr)
    check(_lint_ok, _lint_line)
else:
    print(lint_outcome(False, 0, "")[1])


# The runner's own output and the check helpers
sample = [(True, "a"), (False, "b"), (True, "c"), (True, "")]
check(report_lines(sample, False) == ["FAIL b", "2 passed, 1 failed"],
      "output: a quiet run prints only the failed checks and the summary line")
check(report_lines(sample, True) == ["PASS a", "FAIL b", "PASS c", "2 passed, 1 failed"],
      "output: -v prints every check in order, then the summary line")
check(report_lines([(True, "a")], False) == ["1 passed, 0 failed"], "output: a quiet run with no failures prints one line")
check(report_lines([(False, "b", "expected 1, got 2"), (True, "c", None)], True)
      == ["FAIL b", "     expected 1, got 2", "PASS c", "1 passed, 1 failed"],
      "output: a failed check's detail is printed under it, indented; a passed one's never")

# The helpers that say what failed: check_eq prints expected and got (Lua tables as lists and dicts, never an
# address), check_all names the parts that were false. Each one is run here on its own list, so these trial
# failures don't count in the run.
_kept = results[:]
del results[:]
_lt = lua51.LuaRuntime().eval("{ 10, 20, { x = 1 } }")
check_eq(_lt, [10, 20, {"x": 1}], "t1")
check_eq({"a": 1, "b": 2}, {"a": 1, "b": 3, "c": 4}, "t2")
check_eq(5, 6, "t3")
check_all("t4", one=True, two=False, three=1 > 2)
check_all("t5", one=True)
_trial = results[:]
results[:] = _kept
check(_trial[0] == (True, "t1", None), "check_eq: a Lua table equals the list and dict it holds", _trial[0])
check(_trial[1] == (False, "t2", "'b': expected 3, got 2; 'c' missing (expected 4)"),
      "check_eq: two dicts that differ name each key that differs", _trial[1])
check(_trial[2] == (False, "t3", "expected 6, got 5"), "check_eq: two values that differ print both", _trial[2])
check(_trial[3] == (False, "t4", "false: two, three") and _trial[4] == (True, "t5", None),
      "check_all: a failure names the parts that were false, in order", _trial[3:5])
check("Lua table at" not in repr(lua_plain(lua51.LuaRuntime().eval("{ { { 1 } } }"))),
      "lua_plain: nested Lua tables print as lists, never as an address")


# The repository is public: no font and no picture of the game's in it, only numbers about them (tests/game_sizes.json;
# scripts/true_pictures.py keeps the files themselves on the machine that draws). The four .tga are AllSet's own art, the
# two fonts the website's (free ones, their licence beside them)
_files = subprocess.run(["git", "-C", REPO, "ls-files"], capture_output=True, text=True).stdout.split("\n")
_art = [f for f in _files if re.search(r"\.(ttf|otf|ttc|woff2?|blp|tga|dds|m2|mp3|ogg)$", f.lower())]
check(all(re.fullmatch(r"Media/\w+\.tga|docs/site/fonts/(cinzel-700|inter)\.woff2", f) for f in _art),
      "repository: no font, picture or sound file of the game's", _art)
_sizes = json.load(open(os.path.join(REPO, "tests", "game_sizes.json"), encoding="utf-8"))


def _numbers_only(v):
    return all(map(_numbers_only, v.values() if isinstance(v, dict) else v)) if isinstance(v, (dict, list)) else \
        v is None or isinstance(v, (int, float)) or len(v) < 200


check(_numbers_only(_sizes) and os.path.getsize(os.path.join(REPO, "tests", "game_sizes.json")) < 100000,
      "repository: tests/game_sizes.json holds numbers about the game's fonts and art, no file")

# The runner (tests/run_tests.py): every file in tests/areas/ and every unit test file is run, in a fixed order, and a
# file stopped by an error is one failed check that names it, after the checks it made before the error
import tempfile  # noqa: E402
import run_tests  # noqa: E402

_every = [n for n, _ in run_tests.files()]
check(all(n in _every for n in run_tests.SLOW), "runner: every SLOW file exists")
# Only the tests that fit the change (8 Dec 2026): a run with no file names and every pull request's --plan
_fit = run_tests.fitting_files
_docs = ["curseforge_tests", "repo_checks", "changelog"]          # in run order
check_eq(_fit(["docs/AFTER_STABLE.md"]), _docs,
         "runner: a change of docs only runs the doc checks (repo_checks, curseforge_tests, changelog)")
check_eq([_fit(["changes/1-x.md", "curseforge/description.md", "CHANGELOG.md", "README.md", ".luacheckrc"]),
          _fit(["scripts/version.py", "docs/RELEASING.md"]), _fit(["scripts/install/install.sh"])],
         [_docs, ["version_tests"] + _docs, _docs],
         "runner: the changelog, curseforge/ and the lint settings run the doc checks; a script adds its unit tests "
         "(the install scripts have their own workflow)")
check_eq([_fit(["tests/areas/badges.py"]), _fit(["tests/version_tests.py", "tests/areas/memory.py"]),
          _fit(["tests/visual/golden/party.png"]), _fit(["tests/visual.py", "tests/visual_report.py"]),
          _fit(["tests/areas/gone.py"])],
         [["curseforge_tests", "repo_checks", "badges", "changelog"],
          ["version_tests", "curseforge_tests", "memory", "repo_checks", "changelog"],
          ["curseforge_tests", "repo_checks", "screens", "changelog"],
          ["curseforge_tests", "repo_checks", "screens", "changelog", "true_widths"], _docs],
         "runner: a changed test file runs itself (a deleted one nothing), the visual tests' files and golden "
         "pictures run screens, each with the doc checks, in run order")
check(all(_fit(["docs/TESTING.md", f]) is None for f in
          ["Core.lua", "AllSet.toc", "Media/a.tga", ".pkgmeta", "tests/harness.py", "tests/mock.lua", "tests/run_tests.py",
           "tests/data/x.lua", "tests/load_character.lua", ".github/workflows/test.yml", "scripts/new.py"])
      and _fit([]) is None and _fit(None) is None,
      "runner: the add-on, the shared test code, a workflow, an unknown script, no change or no git run every file")
check_eq([run_tests.needs_lint(["docs/AFTER_STABLE.md", "tests/areas/badges.py", "curseforge/page.json"]),
          run_tests.needs_lint(["tests/visual.lua"]), run_tests.needs_lint(["changes/1-x.md"]),
          run_tests.needs_lint([".luacheckrc"]), run_tests.needs_lint(["Core.lua"]),
          run_tests.needs_lint([".github/workflows/test.yml"]), run_tests.needs_lint(None)],
         [False, True, True, True, True, True, True],
         "runner: luacheck runs for a Lua file, its settings, the release notes, or whenever every test runs")
# Drafts and only text start no GitHub run (Holger, 31 Dec 2026)
_only = run_tests.only_text
check([_only([f]) for f in ["CLAUDE.md", "docs/TESTING.md", ".claude/skills/tome/SKILL.md", "docs/janitor/README.md"]] == [True] * 4
      and not any(_only(["CLAUDE.md", f]) for f in ["changes/1-x.md", "CHANGELOG.md", "summaries/229.md", "README.md",
                                                    "curseforge/description.md", "docs/PROTOCOL.md", "docs/tome/numbers.json",
                                                    "tests/data/x.txt", "Core.lua", ".github/workflows/test.yml"])
      and not _only([]) and not _only(None),
      "runner: only text is Markdown for people and Claude; what a release, a page or a test reads isn't, nor one "
      "other file beside it, no change or no git")


def _workflow(name):
    return open(os.path.join(REPO, ".github", "workflows", name + ".yml"), encoding="utf-8").read()


def _started(path, patterns):
    """Whether GitHub's paths filter lets this file start a run: the last pattern that fits wins; ** is any text, * any
    text without a slash"""
    out = False
    for p in patterns:
        rx = "".join({"**": ".*", "*": "[^/]*"}.get(x, re.escape(x)) for x in re.split(r"(\*\*|\*)", p.lstrip("!")))
        if re.fullmatch(rx, path):
            out = not p.startswith("!")
    return out


_paths = [re.findall(r'^      - "(.+)"$', block, re.M) for name in ("test", "tests-changed")
          for block in re.findall(r'^    paths:\n((?:      - .+\n)+)', _workflow(name), re.M)]
_repo_files = [f for f in subprocess.run(["git", "-C", REPO, "ls-files"], capture_output=True, text=True).stdout.split("\n") if f]
check(len(_paths) == 3 and all(p == _paths[0] for p in _paths), "workflows: Tests (main and pull requests) and Tests "
      "changed start for the same files", _paths)
check_eq([f for f in _repo_files + ["changes/1-x.md"] if _started(f, _paths[0]) == _only([f])], [],
         "workflows: a file starts the tests on GitHub exactly when it isn't only text (NOT_ONLY_TEXT in run_tests.py)")
_on_pr = [n for n in sorted(f[:-4] for f in os.listdir(os.path.join(REPO, ".github", "workflows")))
          if re.search(r"^  pull_request:", _workflow(n), re.M)]
check(_on_pr == ["install-scripts", "pages", "test", "tests-changed"]
      and all("ready_for_review" in _workflow(n) for n in _on_pr),
      "workflows: marking a draft ready for review starts every workflow that looks at pull requests", _on_pr)
# Each job but those that never run on a pull request says it skips a draft
_jobs = {(n, j): body for n in _on_pr for j, body in
         re.findall(r"^  ([\w-]+):\n((?:(?:    .*)?\n)+)", _workflow(n).split("\njobs:\n")[1], re.M)}
check_eq(sorted(k for k, body in _jobs.items() if "!github.event.pull_request.draft" not in body),
         [("install-scripts", "macos"), ("install-scripts", "release"), ("install-scripts", "windows"), ("pages", "forward")],
         "workflows: every job a pull request can start skips a draft")
check("labeled" not in _workflow("test") and "labeled, unlabeled" in _workflow("tests-changed"),
      "workflows: a label starts only the check that reads it, not all the tests again")
_plan = run_tests.plan
check_eq([_plan(["docs/AFTER_STABLE.md"], 1, 2), _plan(["docs/AFTER_STABLE.md"], 2, 2), _plan(["Core.lua"], 1, 2),
          _plan(["docs/AFTER_STABLE.md"])],
         [["tests=none", "lint=no"], ["tests=curseforge_tests repo_checks changelog", "lint=no"],
          ["tests=all", "lint=yes"], ["tests=curseforge_tests repo_checks changelog", "lint=no"]],
         "runner: --plan gives GitHub all or this part's files and whether to lint; a few quick files all go into the "
         "last part, the other part runs nothing")
_parts = [_plan(["tests/areas/memory.py", "tests/visual/golden/party.png"], p, 2)[0] for p in (1, 2)]
check_eq(_parts, ["tests=memory", "tests=curseforge_tests repo_checks screens changelog"],
         "runner: files that take longer are split between the parts as every file is, screens in the last part")
_areas = sorted(f[:-3] for f in os.listdir(os.path.join(HERE, "areas")) if f.endswith(".py"))
check(sorted(set(_every)) == sorted(_areas + run_tests.UNIT_FILES) and len(_every) == len(set(_every)),
      "runner: every area file and every unit test file runs, once", _every)
check([n for n in _every if n in run_tests.ORDER] == [n for n in run_tests.ORDER if n in _every],
      "runner: the files run in the order ORDER gives", _every)
# Quick and slow runs (7 Dec 2026): a run with no file names skips SLOW on a developer's machine, unless --all,
# --coverage, CI or a change to what they measure asks for them
check(set(run_tests.SLOW) <= set(_every), "runner: every slow file is a test file", run_tests.SLOW)
check(all(os.path.exists(os.path.join(REPO, f)) for f in run_tests.SLOW_TRIGGERS),
      "runner: every file that makes a run slow exists",
      [f for f in run_tests.SLOW_TRIGGERS if not os.path.exists(os.path.join(REPO, f))])
check_eq([run_tests.run_slow(False, False, False, [])[0],
          run_tests.run_slow(False, False, False, ["DetailsRows.lua", "CLAUDE.md", "tests/areas/badges.py"])[0]],
         [False, False], "runner: a change to the panel, docs or other tests runs quick, without the slow files")
check_eq([run_tests.run_slow(False, False, False, ["Checks.lua", "Comm.lua"]),
          run_tests.run_slow(False, False, False, ["tests/areas/memory.py"])[0],
          run_tests.run_slow(False, False, False, None)],
         [(True, "this change touches Comm.lua"), True, (True, "git can't tell what changed")],
         "runner: a change to the network, the cache or the slow tests themselves, or no git, runs the slow files")
check_eq([run_tests.run_slow(True, False, False, [])[1], run_tests.run_slow(False, True, False, [])[1],
          run_tests.run_slow(False, False, True, [])[1]], ["--all", "--coverage", "CI"],
         "runner: --all, --coverage and GitHub (CI) always run the slow files")
check(set(run_tests.MOVEMENTS) <= set(_every)
      and all(os.path.exists(os.path.join(REPO, f)) for f in run_tests.MOVEMENT_TRIGGERS)
      and [run_tests.run_movements(why, changed) for why, changed in
           [("", ["Checks.lua", "docs/TESTING.md"]), ("", ["PartyPanel.lua"]), ("", ["tests/frames.py"]), ("", ["Gone.lua"]),
            ("", None), ("CI", ["Checks.lua"]), ("--all", [])]] == [False, True, True, True, True, True, True],
      "runner: the movements' files run when what draws or what looks at it changed, and with --all and on GitHub")
# GitHub's test jobs (8 Dec 2026): --shard i/n splits the files into n parts that run side by side
_all = run_tests.files()
_parts = {n: [[c[0] for c in run_tests.shard(_all, i, n)] for i in range(1, n + 1)] for n in (1, 2, 3, 4)}
check(all(sorted(sum(_parts[n], [])) == sorted(c[0] for c in _all) for n in _parts),
      "runner: --shard puts every test file into exactly one part", {n: [len(x) for x in _parts[n]] for n in _parts})
check(all("screens" in _parts[n][-1] for n in _parts),
      "runner: screens always runs in the last part, where the workflow draws the pictures")
check(_parts[2] == [[c[0] for c in run_tests.shard(_all, i, 2)] for i in (1, 2)]
      and [c[0] for c in run_tests.shard(_all, 1, 2)] == [n for n, _ in _all if n in _parts[2][0]],
      "runner: the parts are the same on every run and keep ORDER")
_lon = sorted(run_tests.COST, key=run_tests.COST.get, reverse=True)[:2]
check(not any(_lon[0] in x and _lon[1] in x for x in _parts[2]),
      "runner: the two longest files run in different parts", _lon)
check(set(run_tests.COST) <= set(c[0] for c in _all), "runner: every file COST names is a test file",
      sorted(set(run_tests.COST) - set(c[0] for c in _all)))
# A file that loads Pillow runs a second time without it, as the Release workflow has none (28 Dec 2026)
check(run_tests.without_pillow("x", [(True, "a", ""), (False, "", "")]) ==
      [(True, "x: passes without Pillow too, as the Release workflow runs it", "")]
      and [r[:2] for r in run_tests.without_pillow("x", [(True, "a", ""), (False, "b", "why")])]
      == [(False, "without Pillow, as the Release workflow runs it: b")],
      "runner: a file's run without Pillow is one pass, or its failures under a name that says so")
if run_tests.has_pillow():          # the Release workflow hasn't: there the first run is the one without
    with tempfile.TemporaryDirectory() as _d:
        _src = {"needs": "from PIL import Image\ncheck(True, 'needs: ran')\n",
                "guards": "try:\n    from PIL import Image\nexcept ImportError:\n    Image = None\ncheck(True, 'guards: ran')\n",
                "plain": "check(True, 'plain: ran')\n"}
        for _n, _s in _src.items():
            with open(os.path.join(_d, _n + ".py"), "w") as _f:
                _f.write(_s)
        _files = [(n, os.path.join(_d, n + ".py")) for n in _src]
        _two = [r[:2] for r in run_tests.run_all(_files, 3, twice=True)[0]]
        _one = [r[:2] for r in run_tests.run_all(_files, 3)[0]]
    check([ok for ok, _ in _two] == [True, False, True, True, True] and "without Pillow" in _two[1][1]
          and "needs: stopped by an error" in _two[1][1] and "guards: passes without Pillow" in _two[3][1],
          "runner: a test that can't do without Pillow fails here, not first in the release; one that can passes "
          "twice, one that doesn't use it runs once", _two)
    check([ok for ok, _ in _one] == [True] * 3, "runner: without the second run each file runs once", _one)
_bad = [subprocess.run([sys.executable, os.path.join(HERE, "run_tests.py"), "--shard", a], capture_output=True,
                       text=True) for a in ("3/2", "x", "0/2")]
check(all(b.returncode == 2 and "--shard takes a part" in b.stdout for b in _bad),
      "runner: --shard refuses a part that isn't one of n", [b.stdout for b in _bad])
_chg = run_tests.changed_files()
check(_chg is None or isinstance(_chg, list), "runner: the files a change touches come from git, or None", _chg)
_dir = tempfile.mkdtemp(prefix="allset-runner-")
_broken = os.path.join(_dir, "broken.py")
with open(_broken, "w") as _f:
    _f.write('check(True, "before the error")\nraise ValueError("on purpose")\ncheck(True, "never reached")\n')
_res, _sent, _, _ = run_tests.run_all([("broken", _broken)], 1)
check_eq([(r[0], r[1]) for r in _res],
         [(True, "before the error"), (False, "broken: stopped by an error, its later checks didn't run")],
         "runner: a file stopped by an error keeps its earlier checks and fails once, by name")
check(len(_res) == 2 and "ValueError: on purpose" in (_res[1][2] or ""), "runner: the failure's detail is the error",
      _res[1:])

# `--coverage`: every function the add-on defines, and the report of the ones no test called
_cov = os.path.join(_dir, "addon")
os.makedirs(_cov)
with open(os.path.join(_cov, "AllSet.toc"), "w") as _f:
    _f.write("## Title: AllSet\n# B.lua\nB.lua\nA.lua\nMedia\\x.tga\n")
with open(os.path.join(_cov, "A.lua"), "w") as _f:
    _f.write('local function one() end\n-- function commented()\nPR.Two = function(x)\n'
             'function PR.Three(a) end\nf:SetScript("OnShow", function() end)\nlocal s = "no function here"\n')
with open(os.path.join(_cov, "B.lua"), "w") as _f:
    _f.write("function p:Draw() end\n")
_fns = run_tests.addon_functions(_cov)
check_eq(list(_fns.items()), [("B.lua", [(1, "p:Draw")]),
                              ("A.lua", [(1, "one"), (3, "PR.Two"), (4, "PR.Three"), (5, "unnamed")])],
         "coverage: every function each file in AllSet.toc defines, in the .toc's order, with its line and name")
check_eq(run_tests.coverage_lines(_fns, {"@/x/B.lua:1", "@/x/A.lua:1", "@/x/A.lua:4", "@/x/A.lua:0", "=[C]:-1"}),
         ["A.lua: 2 of 4 called; not called: PR.Two (line 3), unnamed (line 5)",
          "Add-on functions the tests call: 3 of 5"],
         "coverage: the report names each function no test called, by file, then the total")
# How a call is recorded (24 Dec 2026): a mark at each function's start, which says the same as a hook on every call did
_code = ('local a = "function no() end" -- function no()\n--[[ function no()\nend ]] local b = [=[ function no() ]=]\n'
         "local function one(x, ...) return x end\nlocal t = { two = function() return 'it\\'s' end,\n"
         "    three = function(a,\n        b) return b end }\nfunction t.four() end\nfunction t:five() return function() end end\n"
         "one(1); t.two(); t.three(); t:five()()\n")
_lua = lua51.LuaRuntime()
_marks, _calls = [], []
_lua.globals().COV_ADD = _marks.append
_lua.execute(COVERED)
_lua.execute(marked(_code, "x.lua"))
_lua.eval("""function(code, add)
    local run = loadstring(code, "@x.lua")
    debug.sethook(function() local i = debug.getinfo(2, "S"); if i.source == "@x.lua" then add(i.linedefined) end end, "c")
    run(); debug.sethook()
end""")(_code, _calls.append)
check_eq(_marks, ["@x.lua:%d" % n for n in dict.fromkeys(_calls) if n > 0],
         "coverage: the marks record the functions called, in order, as a call hook does, each once")
check_eq(_marks, ["@x.lua:4", "@x.lua:5", "@x.lua:6", "@x.lua:9"], "coverage: a call is recorded by its function's line")
_unmarked = []
for _f, _defs in run_tests.addon_functions(ADDON_DIR).items():
    with open(os.path.join(ADDON_DIR, _f), encoding="utf-8") as _fh:
        _text = _fh.read()
    _m = marked(_text, _f)
    _unmarked += ["%s:%d" % (_f, n) for n, _ in _defs if 'COVERED["@%s:%d"]' % (_f, n) not in _m]
    if _m.count("\n") != _text.count("\n"):
        _unmarked.append(_f + ": other lines")
check_eq(_unmarked, [], "coverage: every function the report lists has its mark, and no line moves")
# `--lines` (test coverage audit, 9 Dec 2026): the lines of code, and the report of the ones no test ran, AllSet's and
# AllSet-Tests' files apart
check_eq(run_tests.code_lines('local x = 1\n\n-- a comment\nif x then\n    y()\nend\n--[[ long\nstill ]]\n'
                              'local function f(a)\n    return a\nend)\nlocal a, b\nT = { k = "v" }\nelse\n'),
         [1, 4, 5, 10, 13],
         "lines: code lines are the ones that run something: no blank, comment, end, else, bare local or function line")
os.makedirs(os.path.join(_cov, "AllSet-Tests"))
with open(os.path.join(_cov, "AllSet-Tests", "AllSet-Tests.toc"), "w") as _f:
    _f.write("## Title: AllSet-Tests\nC.lua\n")
with open(os.path.join(_cov, "AllSet-Tests", "C.lua"), "w") as _f:
    _f.write("x = 1\ny = 2\n")
check_eq(run_tests.line_coverage_lines(_cov, {"@/x/A.lua:5", "@/x/C.lua:1", "@/x/C.lua:2", "=[C]:-1"}),
         ["A.lua: 0 of 1 lines run; not run: 6", "Lines of AllSet the tests run: 0 of 1 (0.0%)",
          "Lines of AllSet-Tests the tests run: 2 of 2 (100.0%)"],
         "lines: the report names each line no test ran, by file, then AllSet's and AllSet-Tests' totals")
shutil.rmtree(_dir, ignore_errors=True)

# visual_report.py: --update takes every picture, --update <screen> ... only those; the report names each changed screen
import contextlib  # noqa: E402
import json  # noqa: E402
import io  # noqa: E402


# visual_report.py needs Pillow. The Tests workflow installs it; the Release workflow's runs, which test the add-on
# again before they upload it, install only lupa, and stopped at "No module named 'PIL'" (releases of PRs 179 and
# 180, 5 Dec 2026). There these checks are left out: they test a tool, not the add-on.
def _visual_report_checks(visual_report):

    def _tip(text):
        return [{"rect": [20.0, 818.0, 172.0, 880.0], "name": "GameTooltip", "t": "tooltip", "alpha": 1.0, "kind": "GameTooltip"},
                {"justify": "LEFT", "color": [1.0, 1.0, 1.0, 1.0], "text": text, "alpha": 1.0, "rect": [30.0, 856.0, 72.0, 870.0],
                 "name": "GameTooltip.line1", "kind": "FontString", "t": "text", "size": 14.0}]


    def _report(screens, *argv):
        with open(os.path.join(_vis, "screens.json"), "w") as f:
            json.dump({"commit": "", "checks": [], "screens": [{"id": i, "title": i, "nodes": _tip(t)} for i, t in screens]}, f)
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = visual_report.main(list(argv), OUT=_vis, GOLDEN=_gold)
        return code, out.getvalue(), sorted(os.listdir(_gold))


    _vis = tempfile.mkdtemp(prefix="allset-visual-")
    _gold = os.path.join(_vis, "golden")
    os.makedirs(os.path.join(_gold))
    open(os.path.join(_gold, "old.png"), "wb").close()
    check_eq(_report([("a", "One"), ("b", "Two")], "--update")[::2], (0, ["a.png", "b.png"]),
             "visual report: --update takes every picture and removes the golden ones without a screen")
    check_eq(_report([("a", "One"), ("b", "Two")])[0], 0, "visual report: no change, exit 0")
    _code, _out, _ = _report([("a", "Uno"), ("b", "Dos")])
    check(_code == 1 and "- a (`a`): " in _out and "- b (`b`): " in _out and "pixels differ" in _out
          and "--update a b`" in _out, "visual report: each changed screen named, with its pixels and the command that takes it", _out)
    _before = open(os.path.join(_gold, "b.png"), "rb").read()
    _code, _out, _ = _report([("a", "Uno"), ("b", "Dos")], "--update", "a")
    check(_code == 1 and "- a (" not in _out and "- b (`b`)" in _out and open(os.path.join(_gold, "b.png"), "rb").read() == _before,
          "visual report: --update a takes only a's picture; b still differs and fails", _out)
    check_eq(_report([("a", "Uno"), ("b", "Dos")], "--update", "b")[0], 0, "visual report: then --update b leaves nothing changed")
    _code, _out, _ = _report([("a", "Uno")], "--update", "a", "zz")
    check(_code == 2 and "No such screen: zz" in _out and "The screens: a" in _out,
          "visual report: an unknown screen changes nothing and lists the screens", _out)
    check_eq(_report([("a", "Uno")], "a")[0], 2, "visual report: a screen without --update is refused")
    shutil.rmtree(_vis, ignore_errors=True)


try:
    import visual_report  # noqa: E402
except ImportError:
    visual_report = None
if visual_report is not None:
    _visual_report_checks(visual_report)


# ---------------------------------------------------------------------------
# Personal data and secrets in committed files (Holger, 6 Dec 2026; the repository is public)
# ---------------------------------------------------------------------------
# Every file git tracks is read as text (binary files are skipped) with the security janitor's patterns
# (scripts/security_janitor.py: what a finding is, the made-up character names), so what it would find at night fails
# the pull request first. A character name in the tests must be on its list of made-up names and the game's own words.
sys.path.insert(0, os.path.join(REPO, "scripts"))
from security_janitor import MADE_UP_NAMES, character_findings, privacy_findings  # noqa: E402

check_eq(privacy_findings("a.lua", "-- mail me: someone" + "@example.org"), [("a.lua", 1, "email address", "someone" + "@example.org")],
         "privacy: an email address is a finding")
check_eq(privacy_findings("a.md", "575172+holgua@users.noreply.github.com")
         + privacy_findings("b.md", "noreply@anthropic.com"), [],
         "privacy: GitHub's noreply addresses are not")
check_eq([f[2:] for f in privacy_findings("a.sh", "C:\\" + "Users\\Hanna\\x\n/home/user/x\n/Users/<you>/x\n/home/runner/x")],
         [("local user folder", "C:\\" + "Users\\Hanna")], "privacy: a user's own folder is a finding, placeholders are not")
check_eq([f[2] for f in privacy_findings("x.txt", "key " + "gh" + "p_" + "a" * 36)], ["token or key"],
         "privacy: a GitHub token is a finding")
check_eq([f[2] for f in privacy_findings("WTF/Account/X/SavedVariables/AllSet.lua", "AllSetDB = {}")],
         ["saved variables file"], "privacy: a saved variables file is a finding")
check_eq(privacy_findings("a.lua", "local x = 1 -- Holger, 6 Dec 2026"), [], "privacy: ordinary code is not")

_tracked = subprocess.run(["git", "ls-files", "-z"], cwd=REPO, capture_output=True).stdout.decode("utf-8").split("\0")
_privacy = []
for _path in filter(None, _tracked):
    try:
        _text = open(os.path.join(REPO, _path), "rb").read()
    except OSError:     # a file deleted in the working tree
        continue
    if b"\0" in _text:  # binary: pictures, textures
        continue
    _privacy += privacy_findings(_path, _text.decode("utf-8", "replace"))
check(len(_tracked) > 100 and not _privacy, "privacy: no personal data or secrets in %d committed files" % len(_tracked),
      "; ".join("%s:%d %s %r" % f for f in _privacy[:20]))

_name_re = re.compile(r"""name ?= ?["']([A-Z][a-z]+ [A-Z][a-z']+)["']""")
_test_names = set()
for _path in filter(None, _tracked):
    if _path.startswith("tests/") and _path.endswith((".py", ".lua")):
        _test_names |= set(_name_re.findall(open(os.path.join(REPO, _path), encoding="utf-8").read()))
check(_test_names and _test_names <= MADE_UP_NAMES, "privacy: every character name in the tests is a made-up one",
      "not on MADE_UP_NAMES in scripts/security_janitor.py: %s" % sorted(_test_names - MADE_UP_NAMES))

# The self test reports in tests/data hold whole characters, not only in "name =" (23 Dec 2026: real ones slipped through):
# every character they name is made up too, and no file holds a real player's ID
_id = "Player-%d-%s"      # put together here, so this file holds no player ID
check_eq(character_findings('Character/Some Body = {guid="%s",you=false}\nCharacter/Some Body/addons = {}' % (_id % (6000, "0ABCDEF9"))),
         [_id % (6000, "0ABCDEF9"), "Some Body"], "privacy: a character in a self test report, by name and player ID, is a finding")
check_eq(character_findings('Character/Gus Mudfoot = {guid="%s"}' % (_id % (1, "00000A05"))), [],
         "privacy: a made-up character with a made-up ID is not")
_characters = {}
for _path in filter(None, _tracked):
    try:
        _text = open(os.path.join(REPO, _path), "rb").read()
    except OSError:
        continue
    if b"\0" not in _text:
        _found = character_findings(_text.decode("utf-8", "replace"))
        if _found:
            _characters[_path] = _found
check(not _characters, "privacy: no real character or player ID in the committed files", _characters)

# README's "What it shares" names every item players send (23 Dec 2026: language, maxima, Pawn and the quest panel's rows
# weren't there): each item of Items.lua with the words that tell players about it
SHARES = {
    "addons": "every add-on you have installed", "unspentTalentPoints": "talent points you haven't spent",
    "space": "slots are free", "equipment": "enchant and random suffix of each item you wear", "durability": "durability",
    "reagents": "class reagent", "food": "plain food, drinks", "maxima": "maximum health and mana", "petFood": "your pet's level",
    "bagList": "Each of your bags", "bagContents": "what is in each bag slot", "foodList": "each food, drink, potion",
    "pawn": "Pawn sees an upgrade in your bags", "trainer": "last class trainer visit", "spells": "those trainer spells",
    "weaponSkills": "which weapon skills", "talents": "your talent trees", "fight": "poison on", "quests": "ready to turn in",
    "questList": "each quest in your log", "questsDone": "you finished before", "language": "your game's language",
    "questCounts": "each quest's objectives", "questPage": "a quest's page", "framerate": "your framerate",
    "network": "network latency", "experience": "your experience", "hearthstone": "your Hearthstone", "mail": "unread mail",
}
_readme = open(os.path.join(REPO, "README.md"), encoding="utf-8").read()
_shares = _readme[_readme.index("## What it shares"):_readme.index("## Development")]
_items = re.findall(r'^    \{ name = "(\w+)"', open(os.path.join(REPO, "Items.lua"), encoding="utf-8").read(), re.M)
check(len(_items) > 20 and set(_items) == set(SHARES), "what it shares: every item players send has its words in SHARES",
      sorted(set(_items) ^ set(SHARES)))
check(all(words in _shares for words in SHARES.values()), "what it shares: README names every item players send",
      sorted(k for k, words in SHARES.items() if words not in _shares))
check("which players its windows show" in _shares and "which quest it shows" in _shares,
      "what it shares: README names what a W message tells about the player's own windows")

# The Release workflow tests the changelog the tag will hold (7 Dec 2026: 204-beta was tagged, then its release run's
# tests failed on its own changelog, so it was tagged but never shipped): its version job writes the release notes,
# then runs the tests, then commits, tags and pushes
_rel = open(os.path.join(REPO, ".github", "workflows", "release.yml"), encoding="utf-8").read()
_ver = _rel[_rel.index("\n  version:"):_rel.index("\n  release:")]
_at = [_ver.find(s) for s in ('release_notes.py release "$next"', "python tests/run_tests.py", 'git tag "$next"',
                              "git push --atomic")]
check(-1 not in _at and _at == sorted(_at),
      "release workflow: the release notes are written before the tests, and nothing is tagged or pushed before them: %r" % _at)

# The upload keys (CurseForge's, and the packager's GitHub login) go only to the steps that upload, and to the check that
# the key is there (Holger, 24 Dec 2026): not to a whole job or workflow, whose steps install and run other code too
_KEYS = re.compile(r"secrets\.CF_API_KEY|^ *GITHUB_OAUTH:", re.M)


def key_holders(flow):
    """The steps of a workflow that hold an upload key, by name; "outside a step" for one a job or the workflow holds"""
    out = []
    for part in re.split(r"^(?=      - |  [\w-]+:$)", flow, flags=re.M):
        if _KEYS.search(part):
            name = re.match(r"      - name: (.*)", part)
            out.append(name.group(1) if name else "outside a step")
    return out


_flows = os.path.join(REPO, ".github", "workflows")
_holders = {f: key_holders(open(os.path.join(_flows, f), encoding="utf-8").read()) for f in sorted(os.listdir(_flows))}
check({f: h for f, h in _holders.items() if h} == {
    "curseforge.yml": ["Check the version and the token", "Package and upload to CurseForge"],
    "release.yml": ["Package and upload"]}, "workflows: only the upload steps get the upload keys", _holders)
check(key_holders("jobs:\n  up:\n    env:\n      CF_API_KEY: ${{ secrets.CF_API_KEY }}\n    steps:\n      - name: Upload\n")
      == ["outside a step"], "workflows: an upload key a whole job gets is found")

# The mock-up kit (docs/mockup-kit/, 9 Dec 2026) draws AllSet's own colours: they must be the code's, so a mock-up never
# shows a bar or a grade in a colour the add-on no longer uses
def _hex(rgb):
    return "#" + "".join("%02x" % int(float(x) * 255 + 0.5) for x in rgb)


_kit = open(os.path.join(REPO, "docs", "mockup-kit", "kit.css"), encoding="utf-8").read()
_kit_colors = dict(re.findall(r"--([\w-]+): (#[0-9a-f]{6});", _kit))
_bar = open(os.path.join(REPO, "Bar.lua"), encoding="utf-8").read()
_bars = re.search(r"local GREEN, YELLOW, RED = \{ ([\d., ]+) \}, \{ ([\d., ]+) \}, \{ ([\d., ]+) \}", _bar).groups()
_neutral = re.search(r"local NEUTRAL = \{ ([\d., ]+) \}", _bar).group(1)
_texts = dict(re.findall(r"(good|warn|bad) = \{ ([\d., ]+) \}",
                         re.search(r"PR\.GRADE_TEXT = \{(.*)\}", open(os.path.join(REPO, "Badges.lua"),
                                                                       encoding="utf-8").read()).group(1)))
_code_colors = {"grade-bar-good": _bars[0], "grade-bar-warn": _bars[1], "grade-bar-bad": _bars[2],
                "grade-bar-none": _neutral, "grade-text-good": _texts["good"], "grade-text-warn": _texts["warn"],
                "grade-text-bad": _texts["bad"], "wow-gold": "1, 0.82, 0"}
check_eq({k: _kit_colors.get(k) for k in _code_colors}, {k: _hex(v.split(",")) for k, v in _code_colors.items()},
         "mock-up kit: its bar, grade and gold colours are the add-on's (Bar.lua, Badges.lua)")
