"""Runs AllSet's tests: every file in tests/areas/ and the unit test files, each in its own process, several at once,
on the harness in tests/harness.py (each simulated player runs its own copy of the add-on).

Run:  pip install lupa  &&  python tests/run_tests.py
      python tests/run_tests.py bags_equipment network     only these files (names from tests/areas/, or cache_tests ...)
      python tests/run_tests.py .release/AllSet            the add-on in another folder (the Release workflow's zip)
      python tests/run_tests.py --coverage                 instead of the checks: the add-on functions no test calls
      python tests/run_tests.py --lines                    instead of the checks: the lines of code no test runs, by
                                                           file, AllSet's and AllSet-Tests' (about 15 minutes)
      python tests/run_tests.py --all                      every file, the slow ones included (see SLOW)
      python tests/run_tests.py --shard 1/2                part 1 of 2 of the files chosen (GitHub's test jobs, see COST)
      python tests/run_tests.py --plan --shard 1/2         no tests: the files part 1 of this change needs, and lint
                                                           (GitHub's pull requests, see fitting_files)
Prints only the failed checks, each with its detail, and the summary line; -v (--verbose) prints every check.
"""
import json
import os
import re
import runpy
import subprocess
import sys
import tempfile
import traceback
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
AREAS = os.path.join(HERE, "areas")
# The order the results are printed in; files not named here run after them, by name
ORDER = ["group_check", "addons", "talents", "bags_equipment", "consumables", "buttons_tabs",
         "details_tab", "trainer_weapons", "cache_tests", "client_check_tests", "release_notes_tests",
         "version_tests", "tests_changed_tests", "selftest_report_tests", "curseforge_tests", "janitor_tests", "settings", "budgets_check", "budgets_reload", "budgets_events", "memory", "network", "heartbeat_flaky", "protocol", "repo_checks", "screens"]
# The slow files: 75 of about 2,000 checks, but 51 of a run's 60 s (simulated raids of 40 over minutes of game time;
# measured 7 Dec 2026). A run with no file names skips them on Claude's and a developer's machine unless the change
# touches what they measure (SLOW_TRIGGERS); with --all, on GitHub (CI is set) and for --coverage they always run.
SLOW = ["budgets_check", "budgets_reload", "budgets_events", "memory", "heartbeat_flaky"]
# The movements, every frame of them (23 Dec 2026): 40 s of a run. A run with no file names skips them unless the change
# touches what draws (a Lua file of the presentation layer, by its first line) or what looks at it (MOVEMENT_TRIGGERS)
MOVEMENTS = ["movements_party", "movements_windows"]
MOVEMENT_TRIGGERS = ["AllSet.toc", "tests/frames.py", "tests/visual.py", "tests/visual.lua", "tests/text_measure.lua",
                     "tests/mock.lua", "tests/harness.py", "tests/run_tests.py"] + ["tests/areas/%s.py" % n for n in MOVEMENTS]
# The tome's own checks (25 Dec 2026): 20 s, most of it every formula broken on purpose. They read nothing of the
# add-on, so a run with no file names on your machine skips them unless the change touches the tome or the dungeons
TOME_CHECKS = ["tome_checks"]
# Started first, the longest files first, so no long file starts last and holds up the run (results still print in ORDER)
FIRST = ["screens"] + MOVEMENTS + SLOW + TOME_CHECKS + ["badges", "addons", "group_check", "details_tab"]
# A change to one of these files (against main, or not committed yet) makes a run with no file names run SLOW too
SLOW_TRIGGERS = ["Comm.lua", "RowSync.lua", "Cache.lua", "Watch.lua", "Roster.lua", "Core.lua", "Messages.lua",
                 "Items.lua", "Util.lua", "Settings.lua", "AllSet.toc", "tests/harness.py", "tests/mock.lua",
                 "tests/run_tests.py"] + ["tests/areas/%s.py" % n for n in SLOW]
# Seconds each file takes alone (measured 8 Dec 2026; a file not named here counts 1 s; the movements
# count twice, 23 Dec 2026: they keep a core busy all the time, and GitHub's runners are slower with four files at once). GitHub runs the tests as
# parts side by side (--shard i/n, the matrix in .github/workflows/test.yml, Holger, 8 Dec 2026: CI from 57 s to
# about 35 s on the free runners); each part runs its files several at once, so a part takes about as long as its
# longest file. screens always goes into the last part with the visual report's time added (the workflow draws the
# pictures there); the others go, the longest first, to the part with the least time so far.
COST = {"memory": 21.3, "heartbeat_flaky": 14.9, "budgets_check": 13.2, "budgets_events": 11.5, "budgets_reload": 8.8,
        "screens": 6.0 + 8.0, "addons": 3.8, "badges": 3.7, "group_check": 3.0, "details_tab": 2.0,
        "network": 1.8, "motion_mutations": 3.1, "movements_party": 40.0, "movements_windows": 28.0, "movements_mutations": 8.0,
         "boss_panel": 2.0, "game_facts": 4.5, "thunder_dome": 4.5, "tome_book": 2.5, "tome_checks": 40.0}
UNIT_FILES = ["cache_tests", "client_check_tests", "release_notes_tests", "version_tests", "tests_changed_tests",
              "selftest_report_tests", "curseforge_tests", "janitor_tests", "tests_zip_tests", "simulated_party_tests", "site_tests",
              "security_janitor_tests", "drops_tests", "tome_janitor_tests"]


def files():
    """Every test file by name: the area files and the unit test files, in ORDER"""
    found = {f[:-3]: os.path.join(AREAS, f) for f in os.listdir(AREAS) if f.endswith(".py")}
    found.update({n: os.path.join(HERE, n + ".py") for n in UNIT_FILES})
    return [(n, found[n]) for n in ORDER if n in found] + sorted((n, p) for n, p in found.items() if n not in ORDER)


def longest_first(chosen):
    """The files in the order they start: FIRST, then the rest"""
    return sorted(chosen, key=lambda c: FIRST.index(c[0]) if c[0] in FIRST else len(FIRST))


def shard(chosen, part, parts):
    """The files of part (1 to parts) of chosen: screens in the last part, the rest the longest first to the part with
    the least time so far; every file in exactly one part, the same parts on every machine"""
    load, where = [0.0] * parts, {}
    for name, _ in sorted(chosen, key=lambda c: (c[0] != "screens", -COST.get(c[0], 1.0), c[0])):
        i = parts - 1 if name == "screens" else min(range(parts), key=lambda k: (load[k], k))
        load[i] += COST.get(name, 1.0)
        where[name] = i + 1
    return [c for c in chosen if where[c[0]] == part]


def changed_files():
    """The files this change touches: against its base (a pull request's on GitHub, else origin/main, else main) and
    not yet committed; None without git"""
    def git(*a):
        p = subprocess.run(["git", "-C", os.path.dirname(HERE)] + list(a), capture_output=True, text=True)
        return p.stdout.split() if p.returncode == 0 else None
    bases = ["origin/" + os.environ["GITHUB_BASE_REF"]] if os.environ.get("GITHUB_BASE_REF") else []
    for base in bases + ["origin/main", "main"]:
        if git("rev-parse", "--verify", "-q", base) is not None:
            committed = git("diff", "--name-only", base + "...HEAD")
            if committed is not None:
                return sorted(set(committed + (git("diff", "--name-only", "HEAD") or [])
                                  + (git("ls-files", "--others", "--exclude-standard") or [])))
    return None


def run_slow(all_flag, coverage, ci, changed):
    """Whether a run with no file names runs SLOW too, and why: with --all, --coverage, on CI, or when the change
    touches a file in SLOW_TRIGGERS (or git can't tell what changed)"""
    if all_flag or coverage or ci:
        return True, "--all" if all_flag else "--coverage" if coverage else "CI"
    if changed is None:
        return True, "git can't tell what changed"
    hit = [f for f in changed if f in SLOW_TRIGGERS]
    return (True, "this change touches " + ", ".join(hit)) if hit else (False, "")


def draws(f):
    """Whether a changed file draws: a Lua file whose first line names the presentation layer, or a deleted one"""
    if not f.endswith(".lua") or "/" in f:
        return False
    path = os.path.join(os.path.dirname(HERE), f)
    return not os.path.isfile(path) or "presentation" in open(path, encoding="utf-8").readline()


def run_movements(slow, changed):
    """Whether a run with no file names runs MOVEMENTS too: with --all, --coverage and on CI, when git can't tell what
    changed, or when the change touches what draws or what looks at it"""
    return slow in ("--all", "--coverage", "CI") or changed is None or any(f in MOVEMENT_TRIGGERS or draws(f) for f in changed)


# Only the tests that fit the change (Holger, 8 Dec 2026: "We must only run tests that fit the change"). A run with no
# file names on a developer's machine, and every pull request on GitHub (--plan), runs only the files a change needs:
# the doc checks always (repo_checks reads every tracked file, curseforge_tests and changelog the pages and the notes,
# under a second together), a changed test file itself, screens for the visual tests' files and golden pictures, a
# script's unit tests. Every test loads the whole add-on, so a change to the add-on (Lua, .toc, .pkgmeta, Media), to the
# shared test code (harness, mock, the runner, tests/data) or to a workflow, an unknown script, no change or no git
# runs every file: a green pull request still means a green release. main and the Release workflow always run them all.
DOC_CHECKS = ["repo_checks", "curseforge_tests", "changelog"]
SCRIPT_TESTS = {"release_notes.py": "release_notes_tests", "version.py": "version_tests",
                "curseforge_cards.py": "curseforge_tests", "curseforge_page.py": "curseforge_tests",
                "client_check.py": "client_check_tests", "tests_changed.py": "tests_changed_tests",
                "selftest_report.py": "selftest_report_tests", "janitor.py": "janitor_tests",
                "tests_zip.py": "tests_zip_tests", "zip_names.py": "tests_zip_tests", "site.py": "site_tests",
                "security_janitor.py": "security_janitor_tests", "tome_janitor.py": "tome_janitor_tests",
                "tome.py": ("power_pace", "rule_edges", "site_tests", "climb", "thunder_dome", "dungeon_data", "tome_book", "tome_checks",
                            "measured"),
                "tome_draft.py": ("tome_checks", "power_pace", "tome_book", "measured"),
                "dungeons.py": ("dungeon_data", "dungeon_panel", "climb", "thunder_dome", "tome_book",
                                "tome_checks"), "climb.py": "climb",
                "drops.py": "drops_tests", "true_pictures.py": "true_widths",
                "game_facts.py": "game_facts",
                "simulated_party.py": ("simulated_party_tests", "simulate_group", "screens")}
# The website (docs/site/, scripts/site.py) and what it is built from besides Lua: the gallery cards, the logo, page.json
SITE = ("docs/site/", "curseforge/images/", "curseforge/logo.png", "curseforge/page.json")
# The Tome of Formulae, the spec of the math: its numbers against ReadinessSpec.lua and DungeonData.lua, its formulas
# against the add-on's, the website's phrases, the book itself (a number changed without the generated files fails
# power_pace and dungeon_data)
SPEC = "docs/tome/"
# The central dungeon file and its names, against DungeonData.lua, the tome's facts and the add-on's math
DUNGEONS = "docs/dungeons/"
# The Dungeon Climb page's own files, against the central dungeon file
CLIMB = "docs/climb/"
SCREENS = ("tests/visual.py", "tests/visual.lua", "tests/visual_report.py", "tests/visual/")
# What luacheck reads: every Lua file, its settings, and what the release notes write into Changelog.lua
# Only text (Holger, 31 Dec 2026: "Drafts and text-only changes don't start GitHub runs"): Markdown nobody reads but people
# and Claude. Not the Markdown a release, the CurseForge page or a test reads for what it says (NOT_ONLY_TEXT). The
# workflows' paths say the same (test.yml, tests-changed.yml; repo_checks holds them together)
NOT_ONLY_TEXT = ("changes/", "summaries/", "curseforge/", "CHANGELOG.md", "CURSEFORGE_NOTES.md", "README.md", "docs/PROTOCOL.md")
# A change whose files take this many seconds or fewer (COST) runs them in the last part alone: a part spends about as
# long getting ready (checkout, Python, the release notes, the zip) as splitting them would save
SPLIT_ABOVE = 15.0
LINTED = (".luacheckrc", "CHANGELOG.md", "scripts/release_notes.py", "changes/")


def only_text(changed):
    """Whether a change touches only text, so GitHub starts no run for it (NOT_ONLY_TEXT above)"""
    return bool(changed) and all(f.endswith(".md") and not f.startswith(NOT_ONLY_TEXT) for f in changed)


def fitting_files(changed):
    """The test files a change needs, in run order, or None for every file (see DOC_CHECKS above)"""
    if not changed:
        return None
    need = set(DOC_CHECKS)
    for f in changed:
        name = os.path.basename(f)[:-3]
        if f.startswith("tests/areas/") and f.endswith(".py"):
            need.add(name)
        elif f.startswith("tests/") and f.endswith(".py") and name in UNIT_FILES:
            need.add(name)
        elif f.startswith(SCREENS):
            need.update(("screens",) if f.startswith("tests/visual/") else ("screens", "true_widths"))
        elif f.startswith(SITE):
            need.add("site_tests")
        elif f.startswith(SPEC):
            need.update(SCRIPT_TESTS["tome.py"])
        elif f.startswith(DUNGEONS):
            need.update(SCRIPT_TESTS["dungeons.py"])
        elif f.startswith(CLIMB):
            need.add("climb")
        elif (f.startswith(("tests/", ".github/", "Media/")) or f == ".pkgmeta" or f.endswith((".lua", ".toc"))
              or (f.startswith("scripts/") and os.path.basename(f) not in SCRIPT_TESTS
                  and not f.startswith("scripts/install/"))):
            return None
        elif f.startswith("scripts/") and os.path.basename(f) in SCRIPT_TESTS:
            names = SCRIPT_TESTS[os.path.basename(f)]
            need.update((names,) if isinstance(names, str) else names)
    return [n for n, _ in files() if n in need]       # a deleted test file has nothing left to run


def needs_lint(changed):
    """Whether luacheck has anything new to read: a Lua file, its settings, the release notes, or every file's tests"""
    return fitting_files(changed) is None or any(f.endswith(".lua") or f.startswith(LINTED) for f in changed)


def plan(changed, part=None, parts=None):
    """The --plan lines for GitHub's outputs: tests=all, tests=none or this part's file names; lint=yes or no"""
    fit = fitting_files(changed)
    if fit is None:
        tests = "all"
    else:
        chosen = [(n, None) for n in fit]
        if parts and sum(COST.get(n, 1.0) for n in fit) <= SPLIT_ABOVE:   # a few files: all in the last part
            chosen = chosen if part == parts else []
        elif parts:
            chosen = shard(chosen, part, parts)
        tests = " ".join(n for n, _ in chosen) or "none"
    return ["tests=" + tests, "lint=" + ("yes" if needs_lint(changed) else "no")]


def run_one(name, path, out):
    """In a process of its own: run one test file with the harness's names in scope and write its checks and the
    messages it sent to out. An error stops this file only: it is one failed check, the other files go on."""
    sys.path.insert(0, HERE)
    import harness
    try:
        runpy.run_path(path, init_globals=dict(vars(harness)), run_name="__main__")
    except Exception:
        harness.check(False, "%s: stopped by an error, its later checks didn't run" % name, traceback.format_exc())
    with open(out, "w") as f:
        json.dump({"results": [list(r) for r in harness.results], "sent": [list(m) for m in harness.ALL_SENT],
                   "called": sorted(harness.CALLED), "pillow": "PIL" in sys.modules}, f)


# The Release workflow installs no Pillow, the Tests workflow does: a test that needs it passed on the pull request and
# stopped the release (PRs 437 and 562, 14 and 24 Dec 2026). So a file that loaded Pillow runs a second time with
# Pillow hidden, in the same run (Holger, 28 Dec 2026). A script a test starts as a process of its own isn't noticed.
NO_PILLOW = "raise ModuleNotFoundError(\"No module named 'PIL'\", name='PIL')\n"


def has_pillow():
    """Whether Pillow can be loaded here"""
    try:
        import PIL  # noqa: F401
        return True
    except ImportError:
        return False


def without_pillow(name, results):
    """The checks of a file's second run, with Pillow hidden: its failures under a name that says so, or one pass"""
    failed = [(r[0], "without Pillow, as the Release workflow runs it: " + r[1]) + tuple(r[2:])
              for r in results if not r[0] and r[1]]
    return failed or [(True, "%s: passes without Pillow too, as the Release workflow runs it" % name, "")]


def run_all(chosen, jobs, twice=False):
    """Run the chosen files, jobs at a time: their checks in file order, every message sent, the lines they printed,
    and (with --coverage) every add-on function called. twice: a file that loads Pillow runs again without it."""
    tmp = tempfile.mkdtemp(prefix="allset-tests-")
    hidden = os.path.join(tmp, "no-pillow")        # first on PYTHONPATH, so it stands in front of the real Pillow
    os.makedirs(hidden)
    with open(os.path.join(hidden, "PIL.py"), "w") as f:
        f.write(NO_PILLOW)
    twice = twice and has_pillow()

    def one(item, env=None):
        name, path = item
        out = os.path.join(tmp, name + (".no-pillow" if env else "") + ".json")
        p = subprocess.run([sys.executable, os.path.abspath(__file__), "--one", name, path, out],
                           capture_output=True, text=True, env=env)
        if p.returncode != 0 or not os.path.exists(out):
            return ([(False, "%s: the test process ended without results" % name, (p.stdout + p.stderr)[-3000:])],
                    [], "", [])
        with open(out) as f:
            d = json.load(f)
        results = [tuple(r) for r in d["results"]]
        if twice and not env and d.get("pillow"):
            path_ = os.pathsep.join([hidden] + [x for x in [os.environ.get("PYTHONPATH")] if x])
            results += without_pillow(name, one(item, dict(os.environ, PYTHONPATH=path_))[0])
        return results, [tuple(m) for m in d["sent"]], p.stdout, d.get("called", [])

    with ThreadPoolExecutor(max_workers=jobs) as pool:
        futures = {c[0]: pool.submit(one, c) for c in longest_first(chosen)}
        done = [futures[c[0]].result() for c in chosen]
    results, sent, printed, called = [], [], [], set()
    for r, s, out, c in done:
        results += r
        sent += s
        printed += [l for l in out.splitlines() if l.strip()]
        called.update(c)
    return results, sent, printed, called


# A function definition in the add-on's Lua: "function A.B:c(", "local function c(", "x = function(", "x.y = function("
FUNCTION_DEF = re.compile(r"(?:\bfunction\s+([\w.:]+)\s*\(|([\w.\[\]\"']+)\s*=\s*function\s*\(|\bfunction\s*\()")


def addon_functions(addon_dir):
    """Every function the add-on defines: {file: [(line, name)]}, the files AllSet.toc loads, in its order; a function
    without a name is "unnamed"""
    out = {}
    for line in open(os.path.join(addon_dir, "AllSet.toc"), encoding="utf-8"):
        f = line.strip()
        if not f.endswith(".lua") or f.startswith("#"):
            continue
        defs = []
        for n, text in enumerate(open(os.path.join(addon_dir, f), encoding="utf-8"), 1):
            code = text.split("--", 1)[0]
            m = FUNCTION_DEF.search(code)
            if m:
                defs.append((n, m.group(1) or m.group(2) or "unnamed"))
        out[f] = defs
    return out


def coverage_lines(functions, called):
    """The coverage report: for each file with functions no test called, how many were called and the ones that
    weren't (name and line); then the total. called holds "<source>:<line>" as the hook records it."""
    hit = {}
    for k in called:
        source, _, line = k.rpartition(":")
        hit.setdefault(os.path.basename(source.lstrip("@")), set()).add(int(line) if line.isdigit() else -1)
    lines, total, total_hit = [], 0, 0
    for f, defs in functions.items():
        miss = [(n, name) for n, name in defs if n not in hit.get(f, set())]
        total, total_hit = total + len(defs), total_hit + len(defs) - len(miss)
        if miss:
            lines.append("%s: %d of %d called; not called: %s" % (f, len(defs) - len(miss), len(defs),
                                                                 ", ".join("%s (line %d)" % (nm, n) for n, nm in miss)))
    return lines + ["Add-on functions the tests call: %d of %d" % (total_hit, total)]


# A line of code the line hook can stop at: not blank, not only a comment, not only "end", "else", a closing bracket or a
# local without a value, not a function's first line (the function report counts those) or a table's string field
NOT_A_LINE = re.compile(r"^\s*(end[\s,);]*|else|\}[\s,);]*|\)[\s,);]*|\{|repeat|do|then|local [\w, ]+)\s*$")


def code_lines(text):
    """The line numbers of a Lua file's code, as --lines counts them (see NOT_A_LINE); long comments left out"""
    out, in_comment = [], False
    for n, line in enumerate(text.split("\n"), 1):
        if in_comment:
            if "]]" not in line:
                continue
            in_comment, line = False, line.split("]]", 1)[1]
        if "--[[" in line:
            in_comment, line = True, line.split("--[[")[0]
        code = re.sub(r"--.*", "", line).strip()
        if (not code or NOT_A_LINE.match(code) or re.search(r"\bfunction\b[\w.: ]*\(", code)
                or re.match(r'^\w+ = "', code)):
            continue
        out.append(n)
    return out


def line_coverage_lines(addon_dir, called):
    """The --lines report: for each file of AllSet and AllSet-Tests (their .toc order), the lines of code run out of
    all, and the ones no test runs; then the totals. called holds "<source>:<line>" as the line hook records it."""
    hit = {}
    for k in called:
        source, _, line = k.rpartition(":")
        if line.isdigit() and len(source) < 300:
            hit.setdefault(os.path.basename(source.lstrip("@")), set()).add(int(line))
    files_ = []
    for toc, sub in (("AllSet.toc", ""), (os.path.join("AllSet-Tests", "AllSet-Tests.toc"), "AllSet-Tests")):
        for line in open(os.path.join(addon_dir, toc), encoding="utf-8"):
            f = line.strip()
            if f.endswith(".lua") and not f.startswith("#"):
                files_.append(os.path.join(sub, f) if sub else f)
    out, totals = [], {"": [0, 0], "AllSet-Tests": [0, 0]}
    for f in files_:
        lines = code_lines(open(os.path.join(addon_dir, f), encoding="utf-8").read())
        miss = [n for n in lines if n not in hit.get(os.path.basename(f), set())]
        t = totals["AllSet-Tests" if f.startswith("AllSet-Tests") else ""]
        t[0], t[1] = t[0] + len(lines) - len(miss), t[1] + len(lines)
        if miss:
            out.append("%s: %d of %d lines run; not run: %s" % (f, len(lines) - len(miss), len(lines),
                                                               ", ".join(str(n) for n in miss)))
    for name, (h, n) in (("AllSet", totals[""]), ("AllSet-Tests", totals["AllSet-Tests"])):
        out.append("Lines of %s the tests run: %d of %d (%.1f%%)" % (name, h, n, 100.0 * h / max(1, n)))
    return out


def check_messages(ALL_SENT):
    """Messages.lua is the one definition of every message: checked against every message every file sent"""
    from harness import World, party, LEAD, check, wire, fps_of, KEYS, PROTOCOL, WIRE_FIELDS, REPO
    # ---------------------------------------------------------------------------
    # Messages.lua is the one definition of every message
    # ---------------------------------------------------------------------------
    gm = World(party()[:1]).g(LEAD)
    defs = {m["type"]: m for m in (dict(x.items()) for x in gm.PR.MESSAGES.values())}
    bad, types = [], set()
    for m, ch, sender_guid in ALL_SENT:
        kind = m.split(";", 1)[0]
        d = defs.get(kind)
        fl = [dict(x.items()) for x in d["fields"].values()] if d else []
        nfields = len(fl)
        # a last field marked optional may be left out with its ";" (W's page, 11 Dec 2026)
        ok = d is not None and len(m.encode()) <= 255 and (m.count(";") == nfields
                                                           or (fl[-1].get("optional") and m.count(";") == nfields - 1))
        if ok:
            _, fields = gm.PR.Decode(m)
            ok = (gm.PR.Encode(kind, fields) == m                    # decoding and encoding again gives the same bytes
                  and ch != "WHISPER"                                 # nothing is whispered (since 0.54-alpha)
                  and wire(m)[0] == kind and wire(m)[1]["id"] == sender_guid[-8:]        # sender: its GUID's last 8
                  # the tests' own protocol 3, every item by a key the protocol gives it; protocols 1 and 4 and made-up
                  # items only from clients a test changed on purpose
                  and (wire(m)[1]["protocol"] == PROTOCOL or wire(m)[1]["protocol"] in ("1", "4"))
                  and all(k in KEYS.values() or (k[0] == "?" and len(k) == 2) for k in fps_of(m))
                  and (wire(m)[1].get("item", "addons") in KEYS.values() or len(wire(m)[1]["item"]) == 2))
        types.add(kind)
        if not ok:
            bad.append(m)
    check(len(ALL_SENT) > 1000 and not bad,
          "messages: every message sent in these tests matches its definition in Messages.lua",
          "%d messages, these don't: %r" % (len(ALL_SENT), bad[:3]))
    check(types == set(defs.keys()) == set(WIRE_FIELDS), "messages: the tests send every type Messages.lua defines, and those are "
          "protocol 3's Q, H, F, K, I and W (no A: an answer is a hello with a check id) %s" % sorted(types))
    check(all(tuple(f.values())[0] == n for t_, d in defs.items()
              for n, f in zip(WIRE_FIELDS[t_], [dict(x.items()) for x in d["fields"].values()]))
          and all(len(list(d["fields"].values())) == len(WIRE_FIELDS[t_]) for t_, d in defs.items()),
          "messages: Messages.lua's fields are protocol 3's, in its order")
    check(gm.PR.Decode("Z;3;whatever") is None, "messages: a type Messages.lua doesn't define is ignored")
    proto = open(os.path.join(REPO, "docs", "PROTOCOL.md")).read()
    check("Messages.lua" in proto and "Q;<checkId>" not in proto,
          "messages: docs/PROTOCOL.md points to Messages.lua instead of repeating the formats")


def main():
    args = sys.argv[1:]
    if args[:1] == ["--one"]:
        run_one(*args[1:4])
        return
    verbose = any(a in ("-v", "--verbose") for a in args)
    lines_flag = "--lines" in args
    coverage = "--coverage" in args or lines_flag
    all_flag = "--all" in args
    plan_flag = "--plan" in args
    part = parts = None
    if "--shard" in args:
        i = args.index("--shard")
        m = re.fullmatch(r"(\d+)/(\d+)", args[i + 1] if i + 1 < len(args) else "")
        if not m or not 1 <= int(m.group(1)) <= int(m.group(2)):
            print("--shard takes a part such as 1/2")
            sys.exit(2)
        part, parts = int(m.group(1)), int(m.group(2))
        del args[i:i + 2]
    if plan_flag:                             # GitHub's pull requests: which files this part runs, whether to lint
        print("\n".join(plan(changed_files(), part, parts)))
        return
    args = [a for a in args if a not in ("-v", "--verbose", "--coverage", "--lines", "--all")]
    folders = [a for a in args if os.path.isdir(a)]
    if folders:
        os.environ["ALLSET_ADDON_DIR"] = os.path.abspath(folders[0])
    if coverage:
        os.environ["ALLSET_COVERAGE"] = "lines" if lines_flag else "1"
    names = [a for a in args if a not in folders]
    every = files()
    unknown = [n for n in names if n not in dict(every)]
    if unknown:
        print("No test file named %s. The files: %s" % (", ".join(unknown), ", ".join(n for n, _ in every)))
        sys.exit(2)
    chosen = [(n, p) for n, p in every if not names or n in names]
    quick = []
    docs = None
    if not names and not (all_flag or coverage or os.environ.get("CI")):
        docs = fitting_files(changed_files())
        if docs:
            chosen = [(n, p) for n, p in chosen if n in docs]
    if not names and not docs:
        changed = changed_files()
        slow, why = run_slow(all_flag, coverage, bool(os.environ.get("CI")), changed)
        quick = ([] if slow else SLOW) + ([] if run_movements(why, changed) else MOVEMENTS)
        if not (why in ("--all", "--coverage", "CI") or changed is None or any(f.startswith((SPEC, DUNGEONS)) for f in changed)):
            quick += TOME_CHECKS
        chosen = [(n, p) for n, p in chosen if n not in quick]
    if parts:
        chosen = shard(chosen, part, parts)
    results, sent, printed, called = run_all(chosen, max(2, os.cpu_count() or 2), twice=not coverage)
    sys.path.insert(0, HERE)
    import harness
    if coverage:                              # a report, not a test run: the hook changes timing and garbage
        if lines_flag:
            print("\n".join(line_coverage_lines(harness.ADDON_DIR, called)))
        else:
            print("\n".join(coverage_lines(addon_functions(harness.ADDON_DIR), called)))
        return
    for line in dict.fromkeys(printed):       # a line every file prints (luacheck not installed) once
        print(line)
    if not names and not docs:                # every message of a whole run, against Messages.lua
        check_messages(sent)
        results += harness.results
    if docs:
        print("Only the tests that fit this change: %s (no add-on file or shared test code changed; --all runs "
              "everything)" % ", ".join(docs))
        if only_text(changed_files()):
            print("Only text changed: GitHub starts no Tests run for it, this run is its check")
    if parts:
        print("Part %d of %d: %s" % (part, parts, ", ".join(n for n, _ in chosen)))
    if quick:
        print("Quick run: %s skipped (--all runs them; GitHub always does)" % ", ".join(quick))
    print("\n".join(harness.report_lines(results, verbose)))
    sys.exit(1 if any(not r[0] and r[1] for r in results) else 0)


if __name__ == "__main__":
    main()
