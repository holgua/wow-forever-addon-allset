"""The code janitor's measurements (.claude/skills/code-janitor/SKILL.md): what tonight's area is, what a run may touch,
and the proof that a cleanup changed nothing for players and made the code base measurably better.

    python scripts/janitor.py area --night YYYY-MM-DD [--run 2]         tonight's area and its files
    python scripts/janitor.py next --night YYYY-MM-DD [--run 2]         the area to clean tonight (the first in
                                                                        rotation order that changed since its last
                                                                        visit), or "skip: ..." and why
    python scripts/janitor.py snapshot <out.json> [--coverage] [--canaries] [--repeat 2]
                                                                        every test file run (twice: and proven
                                                                        steady), everything measured
    python scripts/janitor.py compare <before.json> <after.json> [--replaced <file>]
                                                                        the verdict and the pull request's table
    python scripts/janitor.py scope [<base>]                             what the run changed, against the cap and
                                                                        what is off limits

A snapshot runs every test file (the slow ones too) in its own process, as tests/run_tests.py does, and records per
file what players would notice: every add-on message sent, with its time, sender, channel and target; every chat line
(group chat and the chat frame); every simulated player's saved variables (AllSetDB, AllSetTests) at the end; the
work counters (COUNT in tests/mock.lua) and Lua memory; and the checks. Then the screens
(tests/visual/out/screens.json) and visual_report.py against the golden pictures, luacheck, the lines and characters
of code, each file's Lua work (instructions, counted) and its CPU time. The simulated group is seeded, so two snapshots of the same code are equal.

compare's exit code: 0 keep, 1 something changed for players or got worse, 2 nothing measurably better (the stop
rule), 3 the snapshots can't be compared. An add-on run (add-on files changed) must leave every recording identical;
a test run (no add-on file changed) may change what its tests record, but never lose a check without naming the check
that still tests the same thing (--replaced: a JSON object, deleted check name -> the check that covers it), never
lose a test file and never let a test stop calling an add-on function.
Decided with Holger on 7 Dec 2026 (the nightly code janitor).
"""
import collections
import datetime
import hashlib
import json
import math
import os
import re
import runpy
import subprocess
import sys
import tempfile
import time
import traceback
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
TESTS = os.path.join(REPO, "tests")

# What a run may change, in lines added plus removed (FREE files, the run's log and its fragment not counted)
MAX_CHANGED_LINES = 400
# Never touched by a run: what players install besides the Lua, what releases and checks it, what the tests compare
# against, the recorders the proof stands on (the harness, the fake client, the screens and the runner), the layer
# guard's lists, the scripts that run releases and CI (nothing here measures them), the changelog, and the janitor
OFF_LIMITS = [".github/", ".luacheckrc", ".pkgmeta", "AllSet.toc", "Media/", "curseforge/", "CHANGELOG.md",
              "Changelog.lua", "ReadinessSpec.lua", "docs/tome/", "DungeonData.lua", "AllSet_Bosses/",
              "docs/dungeons/", "docs/climb/", "tests/visual/", "tests/data/", "tests/harness.py", "tests/mock.lua",
              "tests/visual.py", "tests/visual.lua", "tests/visual_report.py", "tests/run_tests.py",
              "tests/text_measure.lua", "tests/game_sizes.json",
              "tests/areas/layers.py", "scripts/", "LICENSE", "SECURITY.md", ".claude/", "scripts/janitor.py", "tests/janitor_tests.py",
              "CLAUDE.md", "README.md"]
FREE = ["docs/CODEMAP.md", "docs/TESTING.md"]          # brought in step with the change, not counted
LOG_DIR = "docs/janitor/"                              # one log file per run, never edited by a later run
FRAGMENT = re.compile(r"^changes/code-janitor-\d{4}-\d\d-\d\d-run\d-[a-z0-9-]+\.md$")

# The stop rule: kept only when one of these improves by at least this much, and nothing gets worse. Fewer lines
# count only when the code's characters fall too (at least half as much, relatively), so joining lines doesn't win.
# The tests' speed is their Lua work (instructions counted in every simulated player, the same from run to run of the
# same code): the CPU time of a shared cloud machine moved by 9 to 14% between identical runs (7 Dec 2026), more than
# any cleanup saves, so it is only shown, and judged only when it is far off.
BETTER = {"addon_lines": 20, "test_lines": 30, "work_pct": 5.0, "luacheck": 1, "uncovered": 1}
# What counts as worse: any more Lua work in a file beyond a rounding's worth (a helper call more is fine), memory
# beyond the collector's timing, CPU time only far beyond the machine's noise
NOISE = {"work_pct": 0.5, "memory_pct": 0.5, "cpu_pct": 25.0}

# Planted faults (a test run's yardstick): one small change each in the add-on, in a copy of it. A test run must leave
# the tests catching every one the baseline caught, so tests can't be loosened without compare noticing. A fault whose
# text is no longer in its file is left out of both snapshots (the note says so; give it a new text here)
CANARIES = [("offline words", "Chat.lua", '"Offline for " .. m .. " min"', '"Offline for " .. m .. "  min"'),
            ("message separator", "Messages.lua", 'return table.concat(out, ";")', 'return table.concat(out, ",")'),
            ("network's max counts double", "Costs.lua", 'return (avg + spikes * (max or avg))', 'return (avg + avg)'),
            ("durability step", "Equipment.lua", "local STEP = 5", "local STEP = 10"),
            ("readiness phrase", "ReadinessSpec.lua", '{ 100, "Born ready" }', '{ 100, "Born Ready" }'),
            ("food tries", "Consumables.lua", "local FOOD_TRIES = 3", "local FOOD_TRIES = 1")]

EPOCH = datetime.date(2026, 12, 7)
RUNS_PER_NIGHT = 1          # Holger, 7 Dec 2026: one Opus run a night (three before)
NIGHTS_PER_RUN = 3          # Holger, 29 Dec 2026: the janitors run once every 3 days: the rotation moves one area per 3 days


class Broken(Exception):
    """A measurement that can't be trusted: the snapshot or the scope fails instead of counting it as 0"""


def git(*args):
    p = subprocess.run(["git", "-C", REPO] + list(args), capture_output=True, text=True)
    return p.stdout if p.returncode == 0 else None


def toc_files():
    """The add-ons' Lua files: AllSet.toc's in its order, then AllSet-Tests' (the self test's add-on, AllSet-Tests/) and
    AllSet_Bosses' (the bosses' texts, loaded on demand)"""
    out = []
    for toc, folder in (("AllSet.toc", ""), ("AllSet-Tests/AllSet-Tests.toc", "AllSet-Tests/"),
                        ("AllSet_Bosses/AllSet_Bosses.toc", "AllSet_Bosses/")):
        for line in open(os.path.join(REPO, toc), encoding="utf-8"):
            f = line.strip()
            if f.endswith(".lua") and not f.startswith("#"):
                out.append(folder + f)
    return out


def layer_of(path):
    """A Lua file's layer from its first line, "-- Layer: <layer>" ("" without one)"""
    with open(os.path.join(REPO, path), encoding="utf-8") as f:
        m = re.match(r"--\s*Layer:\s*(\w+)", f.readline())
    return m.group(1) if m else ""


def test_files():
    """Every Python and Lua file of the tests, but the janitor's own test (golden pictures, data and output left out)"""
    out = []
    for root, dirs, names in os.walk(TESTS):
        dirs[:] = [d for d in dirs if d not in ("golden", "data", "out", "__pycache__")]
        for n in names:
            if n.endswith((".py", ".lua")) and n != "janitor_tests.py":
                out.append(os.path.relpath(os.path.join(root, n), REPO).replace(os.sep, "/"))
    return sorted(out)


def off_limits(path):
    return any(path == p or path.startswith(p) for p in OFF_LIMITS)


def areas():
    """The rotation: [(name, [files])]. The add-on by layer (presentation in two), the tests a run may change in two
    halves. Worked out from the files, so a new file joins its area by itself."""
    by = {}
    for f in toc_files():
        if off_limits(f):                              # Changelog.lua: written by the release
            continue
        by.setdefault(layer_of(f), []).append(f)
    tab = [f for f in by.get("presentation", []) if f in ("Bar.lua", "DetailsRows.lua", "DetailsHovers.lua")]
    small = [f for f in by.get("presentation", []) if f not in tab]
    tests = [f for f in test_files() if not off_limits(f)]
    half = (len(tests) + 1) // 2
    out = [("shared and cache", by.get("shared", []) + by.get("cache", [])),
           ("game readers", by.get("game", [])),
           ("network", by.get("network", [])),
           ("rules", by.get("rules", [])),
           ("details tab", tab),
           ("other screens", small),
           ("wiring and self test", by.get("wiring", []) + by.get("interface", []) + by.get("tools", [])),
           ("tests A", tests[:half]),
           ("tests B", tests[half:])]
    return [(n, fs) for n, fs in out if fs]


def area_for(night, run):
    """The area of a night's run (1, or 2 for an extra run started by hand): the rotation goes on by RUNS_PER_NIGHT
    areas every NIGHTS_PER_RUN days (a stride of 3 over 9 areas would only ever reach 3 of them), so every area comes
    round in order without a log to remember where it stopped"""
    all_ = areas()
    i = ((night - EPOCH).days // NIGHTS_PER_RUN * RUNS_PER_NIGHT + (run - 1)) % len(all_)
    return all_[i]


LOG_LINE = re.compile(r"^# (\d{4}-\d\d-\d\d), run (\d+): (.+?)\s*$")
NOT_A_CHANGE = ("Code janitor", "Release ")    # the janitor's own merges and the releases change no area


def last_visits():
    """{area: (night, run, started_from, result)}: each area's newest run log in docs/janitor/"""
    out = {}
    folder = os.path.join(REPO, LOG_DIR)
    for n in sorted(os.listdir(folder)) if os.path.isdir(folder) else []:
        if not n.endswith(".md"):
            continue
        with open(os.path.join(folder, n), encoding="utf-8") as f:
            text = f.read()
        m = LOG_LINE.match(text.split("\n", 1)[0])
        if not m:
            continue
        sha = re.search(r"^Started from:\s*(\S+)", text, re.M)
        result = re.search(r"^Result:\s*(.+?)\s*$", text, re.M)
        visit = (m.group(1), int(m.group(2)), sha.group(1) if sha else None, result.group(1) if result else "")
        if m.group(3) not in out or visit[:2] > out[m.group(3)][:2]:
            out[m.group(3)] = visit
    return out


def changes_since(sha, files, ref="HEAD"):
    """The commit subjects that changed the files after sha, the janitor's own and the releases left out; None when
    git can't tell (an unknown commit), which counts as changed"""
    if not sha:
        return None
    log = git("log", "--format=%s", "%s..%s" % (sha, ref), "--", *files)
    if log is None:
        return None
    return [s for s in log.splitlines() if s.strip() and not s.startswith(NOT_A_CHANGE)]


def pick(night, run, open_prs, visits=None, changes=changes_since):
    """Tonight's work (Holger, 8 Dec 2026): ("skip", why) or (area, files, notes). Skipped while pull requests other
    than the janitor's own wait to merge (drafts don't wait); otherwise the first area from tonight's, in rotation
    order, whose files changed since its last visit (an area with no log, or whose last run kept something and saw
    more left, counts as changed). An area every file of which an open janitor pull request changes is passed over.
    open_prs: [{"number", "draft", "janitor", "files"}]."""
    waiting = sorted(p["number"] for p in open_prs if not p.get("janitor") and not p.get("draft"))
    if waiting:
        return ("skip", "%d pull request%s open (%s)" % (len(waiting), "" if len(waiting) == 1 else "s",
                                                        ", ".join("#%d" % n for n in waiting)))
    busy = {f for p in open_prs if p.get("janitor") for f in p.get("files", [])}
    visits = last_visits() if visits is None else visits
    all_ = areas()
    first = [n for n, _ in all_].index(area_for(night, run)[0])
    notes = []
    for name, fs in all_[first:] + all_[:first]:
        if all(f in busy for f in fs):
            notes.append("%s: every file is in an open janitor pull request" % name)
            continue
        visit = visits.get(name)
        if visit is None:
            return (name, fs, notes + ["%s: never cleaned" % name])
        if visit[3].startswith("kept, more left"):
            return (name, fs, notes + ["%s: the run of %s kept something and saw more left" % (name, visit[0])])
        changed = changes(visit[2], fs)
        if changed is None:
            return (name, fs, notes + ["%s: changed since %s (git doesn't know commit %s)" % (name, visit[0], visit[2])])
        if changed:
            return (name, fs, notes + ["%s: %d commit%s since %s" % (name, len(changed), "" if len(changed) == 1 else
                                                                    "s", visit[0])])
        notes.append("%s: clean since %s" % (name, visit[0]))
    return ("skip", "no area changed")


def open_pull_requests():
    """The open pull requests, through gh: number, draft, whether it is the janitor's (label janitor), and for the
    janitor's own the files it changes"""
    def get(path):
        p = subprocess.run(["gh", "api", path], capture_output=True, text=True)
        if p.returncode != 0:
            raise Broken("gh api %s failed: %s" % (path, p.stderr.strip()[:200]))
        return json.loads(p.stdout)
    repo = "repos/holgua/wow-forever-addon-allset"
    out = []
    for pr in get(repo + "/pulls?state=open&per_page=100"):
        mine = any(lb.get("name") == "janitor" for lb in pr.get("labels", []))
        files = [f["filename"] for f in get("%s/pulls/%d/files?per_page=100" % (repo, pr["number"]))] if mine else []
        out.append({"number": pr["number"], "draft": pr.get("draft", False), "janitor": mine, "files": files})
    return out


def code_lines(path):
    """(lines, characters) of code: lines not blank and not only a comment, and their characters but spaces and
    trailing comments (comments are documentation, never cut to win lines)"""
    n, chars, block = 0, 0, False
    lua = path.endswith(".lua")
    with open(os.path.join(REPO, path), encoding="utf-8") as f:
        for line in f:
            s = line.strip()
            if lua:
                if block:
                    if "]]" in s:
                        block = False
                    continue
                if s.startswith("--[[") or s.startswith("--[=["):
                    block = "]]" not in s[4:]
                    continue
                if not s or s.startswith("--"):
                    continue
                code = s.split(" --", 1)[0]
            else:
                if not s or s.startswith("#"):
                    continue
                code = s.split("  #", 1)[0]
            n += 1
            chars += len(re.sub(r"\s", "", code))
    return n, chars


def lines():
    """Lines and characters of code of the add-on (the .toc's Lua) and of the tests (the janitor's own excluded)"""
    a = [code_lines(f) for f in toc_files()]
    t = [code_lines(f) for f in test_files()]
    return {"addon_lines": sum(x[0] for x in a), "addon_chars": sum(x[1] for x in a),
            "test_lines": sum(x[0] for x in t), "test_chars": sum(x[1] for x in t)}


def addon_digest():
    """One hash of everything players install: the .toc, its Lua files and Media/ (equal: a test run)"""
    h = hashlib.sha256()
    paths = ["AllSet.toc", "AllSet-Tests/AllSet-Tests.toc", "AllSet_Bosses/AllSet_Bosses.toc"] + toc_files()
    for root, _, names in os.walk(os.path.join(REPO, "Media")):
        paths += sorted(os.path.relpath(os.path.join(root, n), REPO) for n in names)
    for p in paths:
        h.update(p.encode())
        with open(os.path.join(REPO, p), "rb") as f:
            h.update(f.read())
    return h.hexdigest()[:16]


def luacheck_warnings():
    """luacheck's warnings and errors over the repository"""
    try:
        p = subprocess.run(["luacheck", ".", "--formatter", "plain", "--codes"], cwd=REPO, capture_output=True,
                           text=True)
    except OSError:
        raise Broken("luacheck isn't installed (sudo apt-get install -y -q lua-check)")
    return len([line for line in p.stdout.splitlines() if line.strip()])


# --- one test file, with everything players would notice recorded ---------------------------------------------------

VOLATILE = [(re.compile(r"0x[0-9a-fA-F]+"), "0x?"), (re.compile(r"/tmp/[^'\"\s,}\]]+"), "/tmp/?")]


def steady(text):
    """Text without what changes from run to run of the same code: table addresses and temporary paths"""
    for pattern, put in VOLATILE:
        text = pattern.sub(put, text)
    return text


def screens_digest(text):
    """The screens' hash: every frame, text and texture, without the commit line tests/visual.py heads them with (it
    named the run's own commit, so every add-on run was told the screens differ: the first run, 7 Dec 2026)"""
    data = json.loads(text)
    data.pop("commit", None)
    return hashlib.sha256(steady(json.dumps(data, sort_keys=True)).encode()).hexdigest()[:16]


def check_key(name):
    """A check's name as compare matches it: its numbers left out, since some names print what they measured"""
    return re.sub(r"-?\d+(\.\d+)?", "#", steady(name))


def canonical(v, seen=None):
    """A Lua or Python value as plain, ordered JSON-able data (tables by their keys, functions by their kind)"""
    from lupa import lua51
    t = lua51.lua_type(v)
    if t == "table":
        seen = seen or set()
        if id(v) in seen:
            return "<cycle>"
        seen = seen | {id(v)}
        return sorted([[repr(k), canonical(x, seen)] for k, x in v.items()])
    if t is not None:
        return "<%s>" % t
    if isinstance(v, bytes):
        return v.decode("utf-8", "replace")
    if isinstance(v, float):
        return repr(v) if not math.isfinite(v) else int(v) if v == int(v) else v
    return v


def digest(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True, default=str).encode()).hexdigest()[:16]


def on_lua51(harness):
    """Every client of this process on Lua 5.1, also those of the test files that ask for LuaJIT (the movements, for
    speed): LuaJIT walks a table in another order in every process, so two runs of the same code never recorded the
    same (23 Dec 2026)"""
    harness.use_luajit = lambda: None


def run_one(name, path, out):
    """In a process of its own: one test file, with every World it builds kept and every message it sends and line it
    prints recorded, then what it left behind"""
    sys.path.insert(0, TESTS)
    import harness
    on_lua51(harness)
    worlds, printed, wire, every = [], [], [], []
    init, client = harness.World.__init__, harness.World._client

    def keep(self, *a, **k):
        worlds.append(self)
        init(self, *a, **k)

    def listen(self, idx, *a, **k):
        """A client kept here for the end (also one the test removes or replaces), whose every add-on message is
        recorded as it is sent (when, from whom, on which channel, to whom) and whose chat frame lines are kept (the
        tests empty the frame's own log)"""
        lua = client(self, idx, *a, **k)
        g = lua.globals()
        every.append((harness.key_of(self.members[idx]), lua))
        sent = g.NET_SEND

        def send(p, m, ch, sender, target=None, world=self):
            wire.append([round(world.now, 3), p, str(m), ch, sender, target])
            return sent(p, m, ch, sender, target)
        g.NET_SEND = send
        lua.globals().JANITOR_PRINTED = lambda m: printed.append(str(m))
        lua.execute("local f = DEFAULT_CHAT_FRAME.AddMessage; "
                    "DEFAULT_CHAT_FRAME.AddMessage = function(s, m, ...) JANITOR_PRINTED(m); return f(s, m, ...) end")
        if not harness.COVERAGE:            # the Lua work: a count of every 1,000 instructions, exact from run to run
            lua.execute("local n = 0; JANITOR_WORK = function() return n end; "
                        "debug.sethook(function() n = n + 1 end, '', 1000)")
        return lua

    harness.World.__init__, harness.World._client = keep, listen
    try:
        runpy.run_path(path, init_globals=dict(vars(harness)), run_name="__main__")
    except Exception:
        harness.check(False, "%s: stopped by an error, its later checks didn't run" % name, traceback.format_exc())
    saved, counts, memory, chat, work, clients = [], {}, 0.0, [], 0, 0
    for w in worlds:
        chat += [list(c) for c in w.chat]
    for who, lua in every:
        if True:
            g = lua.globals()
            clients += 1
            work += int(g.JANITOR_WORK()) if g.JANITOR_WORK is not None else 0
            saved.append([who, canonical(g.AllSetDB), canonical(g.AllSetTests)])
            if g.COUNT is not None:
                for k, v in g.COUNT.items():
                    counts[str(k)] = counts.get(str(k), 0) + int(v)
            lua.execute("collectgarbage('collect')")
            memory += float(g.collectgarbage("count"))
    with open(out, "w") as f:
        json.dump({"checks": [[bool(r[0]), steady(r[1])] for r in harness.results],
                   "messages": len(wire), "wire": digest([[steady(str(x)) for x in m] for m in wire]),
                   "chat": digest([chat, [steady(p) for p in printed]]), "chat_lines": len(chat) + len(printed),
                   "saved": digest(saved), "counts": counts, "memory_kb": round(memory, 1),
                   "lua_work": work, "clients": clients}, f)


def steady_env():
    """The environment every test file is recorded in: everything runs, as on GitHub (CI), and Python's sets print in
    the same order in every process (a check's name that prints one was another check in every snapshot)"""
    return dict(os.environ, CI="1", PYTHONHASHSEED="0")


def run_files():
    sys.path.insert(0, TESTS)
    import run_tests
    return run_tests.longest_first(run_tests.files())


def snapshot(coverage=False, repeat=1, planted=False):
    """Every test file repeat times, in parallel, each in its own process (every run must record the same: --repeat 2
    on the baseline proves the snapshot is steady; each file's least CPU time kept), then the pictures, luacheck and
    the lines"""
    tmp = tempfile.mkdtemp(prefix="allset-janitor-")
    env = steady_env()

    def one(item):
        name, path = item
        out = os.path.join(tmp, name + ".json")
        start = time.monotonic()
        p = subprocess.Popen([sys.executable, os.path.abspath(__file__), "--one", name, path, out],
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env, cwd=REPO)
        text = p.stdout.read().decode("utf-8", "replace")
        _, status, usage = os.wait4(p.pid, 0)
        p.returncode = os.waitstatus_to_exitcode(status)
        cpu = usage.ru_utime + usage.ru_stime          # the file's own CPU time: steadier than the clock
        if p.returncode != 0 or not os.path.exists(out):
            return name, {"error": text[-2000:], "cpu": cpu}
        with open(out) as f:
            d = json.load(f)
        d["cpu"], d["seconds"] = round(cpu, 2), round(time.monotonic() - start, 2)
        return name, d

    chosen = run_files()
    start = time.monotonic()
    files = {}
    for _ in range(repeat):
        with ThreadPoolExecutor(max_workers=max(2, os.cpu_count() or 2)) as pool:
            for name, d in pool.map(one, chosen):
                first = files.get(name)
                if first is None:
                    files[name] = d
                    continue
                for key in ("wire", "chat", "saved", "lua_work"):
                    if "error" in d or "error" in first:
                        continue
                    # the Lua work moves by a few hundredths of a percent where a table of tables is walked in
                    # address order (the screens, 7 Dec 2026); the messages, chat and saved variables never move
                    off = abs(d[key] - first[key]) > first[key] * 0.001 if key == "lua_work" else d[key] != first[key]
                    if off:
                        raise Broken("%s records other %s from run to run of the same code" % (name, key))
                first["cpu"] = min(first["cpu"], d["cpu"])
                # checks whose names print what they measured (a memory size): their names may differ later too
                names = {c[1] for c in d.get("checks", [])}
                first["unstable"] = sorted(set(first.get("unstable", [])) | {
                    check_key(c[1]) for c in first.get("checks", []) if c[1] not in names})
    wall = (time.monotonic() - start) / repeat
    screens = os.path.join(TESTS, "visual", "out", "screens.json")
    if not os.path.exists(screens):
        raise Broken("tests/visual/out/screens.json wasn't written (the screens test file didn't run)")
    with open(screens, encoding="utf-8") as f:
        pictures = screens_digest(f.read())
    vr = subprocess.run([sys.executable, os.path.join(TESTS, "visual_report.py")], cwd=REPO, capture_output=True,
                        text=True)
    snap = {"commit": (git("rev-parse", "HEAD") or "").strip(), "addon": addon_digest(), "files": files,
            "wall_seconds": round(wall, 1), "cpu": round(sum(d.get("cpu", 0) for d in files.values()), 1),
            "lua_work": sum(d.get("lua_work", 0) for d in files.values()),
            "screens": pictures, "golden_pictures_match": vr.returncode == 0,
            "golden_report": vr.stdout.strip().splitlines()[-1:] if vr.stdout.strip() else [],
            "luacheck": luacheck_warnings()}
    snap.update(lines())
    if coverage:
        snap["uncovered"] = uncovered()
    if planted:
        snap["canaries"] = canaries()
    return snap


def canaries():
    """The planted faults the whole test suite catches: [name], each run on a copy of the add-on with that one fault
    (tests/run_tests.py <folder> --all, about 40 s each)"""
    import shutil
    caught = []
    for name, path, old, new in CANARIES:
        with open(os.path.join(REPO, path), encoding="utf-8") as f:
            text = f.read()
        if text.count(old) != 1:
            continue
        tmp = tempfile.mkdtemp(prefix="allset-canary-")
        for f in ["AllSet.toc"] + [f for f in toc_files() if "/" not in f]:    # AllSet's own; the tests' from REPO
            shutil.copy(os.path.join(REPO, f), tmp)
        shutil.copytree(os.path.join(REPO, "Media"), os.path.join(tmp, "Media"))
        with open(os.path.join(tmp, path), "w", encoding="utf-8") as f:
            f.write(text.replace(old, new))
        p = subprocess.run([sys.executable, os.path.join(TESTS, "run_tests.py"), tmp, "--all"], cwd=REPO,
                           capture_output=True, text=True)
        shutil.rmtree(tmp, ignore_errors=True)
        if p.returncode != 0:
            caught.append(name)
    return caught


def uncovered():
    """The add-on functions no test calls, as "<file>: <name>" (tests/run_tests.py --coverage, about 3 minutes)"""
    p = subprocess.run([sys.executable, os.path.join(TESTS, "run_tests.py"), "--coverage"], cwd=REPO,
                       capture_output=True, text=True)
    if not re.search(r"^Add-on functions the tests call: \d+ of \d+$", p.stdout, re.M):
        raise Broken("the coverage run ended without its total: %s" % (p.stdout + p.stderr)[-500:])
    out = []
    for line in p.stdout.splitlines():
        m = re.match(r"^(\S+\.lua): \d+ of \d+ called; not called: (.*)$", line)
        if m:
            out += ["%s: %s" % (m.group(1), re.sub(r" \(line \d+\)$", "", n)) for n in m.group(2).split(", ")]
    return sorted(out)


# --- the verdict --------------------------------------------------------------------------------------------------

def compare(before, after, replaced=None):
    """(exit code, report lines): what changed for players, what got worse, what got better, and the table.
    replaced: {deleted check name: the check that still tests the same thing}, for a test run"""
    replaced = replaced or {}
    same, worse, better, notes = [], [], [], []
    bf, af = before.get("files", {}), after.get("files", {})
    if not bf or not af:
        return 3, ["A snapshot has no test files: take both with `python scripts/janitor.py snapshot`."]
    addon_run = before.get("addon") != after.get("addon")
    after_names = {c[1] for d in af.values() for c in d.get("checks", []) if c[0]}
    for name in sorted(set(bf) | set(af)):
        b, a = bf.get(name), af.get(name)
        if a is None:
            worse.append("test file %s is gone" % name)
            continue
        if b is None:
            notes.append("test file %s is new" % name)
            continue
        if "error" in a:
            worse.append("%s: the test process ended without results" % name)
            continue
        if "error" in b:
            continue
        failed = [c[1] for c in a["checks"] if not c[0]]
        if failed:
            worse.append("%s: %d checks fail, such as \"%s\"" % (name, len(failed), failed[0]))
        for key, what in (("wire", "the add-on messages sent (bytes, order, time, sender, channel or target)"),
                          ("chat", "the chat lines"), ("saved", "the saved variables")):
            if b[key] != a[key]:
                (same if addon_run else notes).append("%s: %s differ" % (name, what))
        for k in sorted(set(b["counts"]) | set(a["counts"])):
            if a["counts"].get(k, 0) > b["counts"].get(k, 0) and addon_run:
                worse.append("%s: COUNT.%s went up, %d to %d" % (name, k, b["counts"].get(k, 0),
                                                                 a["counts"].get(k, 0)))
        if a.get("lua_work", 0) > b.get("lua_work", 0) * (1 + NOISE["work_pct"] / 100) + 10:
            worse.append("%s: more Lua work, %d to %d thousand instructions" % (name, b.get("lua_work", 0),
                                                                                a.get("lua_work", 0)))
        if addon_run and a["memory_kb"] > b["memory_kb"] * (1 + NOISE["memory_pct"] / 100) + 1:
            worse.append("%s: Lua memory went up, %.0f KB to %.0f KB" % (name, b["memory_kb"], a["memory_kb"]))
        # by their exact names: a number changed in a name is a check changed (a budget raised), unless the
        # baseline's two runs showed the name prints a measurement (unstable)
        gone = collections.Counter(c[1] for c in b["checks"]) - collections.Counter(c[1] for c in a["checks"])
        unstable = set(b.get("unstable", []))
        later = collections.Counter(check_key(c[1]) for c in a["checks"])
        for original in sorted(gone):
            if check_key(original) in unstable and later[check_key(original)]:
                continue
            cover = replaced.get(original)
            if cover is not None and cover in after_names:
                notes.append("%s: \"%s\" deleted, \"%s\" still tests it" % (name, original, cover))
            else:
                worse.append("%s: the check \"%s\" is gone or changed, with no check named that still tests the "
                             "same (--replaced)" % (name, original))
    if before.get("screens") != after.get("screens"):
        (same if addon_run else notes).append("the screens (tests/visual/out/screens.json) differ")
    if not after.get("golden_pictures_match"):
        same.append("the golden pictures don't match: %s" % " ".join(after.get("golden_report") or []))
    if after["luacheck"] > before["luacheck"]:
        worse.append("luacheck: %d warnings, %d before" % (after["luacheck"], before["luacheck"]))
    if after["cpu"] > before["cpu"] * (1 + NOISE["cpu_pct"] / 100):
        worse.append("the tests took %.1f s of CPU, %.1f s before" % (after["cpu"], before["cpu"]))
    has_cov = "uncovered" in before and "uncovered" in after
    if has_cov:
        lost = collections.Counter(after["uncovered"]) - collections.Counter(before["uncovered"])
        if lost:
            worse.append("no test calls %s any more" % ", ".join(sorted(lost)))
    if not addon_run:
        caught_b, caught_a = before.get("canaries"), after.get("canaries")
        if caught_b is not None and caught_a is not None:
            missed = sorted(set(caught_b) - set(caught_a))
            if missed:
                worse.append("the tests no longer catch these planted faults: %s" % ", ".join(missed))
    checks_b = sum(len(d.get("checks", [])) for d in bf.values())
    checks_a = sum(len(d.get("checks", [])) for d in af.values())

    def fewer(part):
        """Fewer lines of code by the margin, with the characters falling too (not lines joined into longer ones)"""
        lb, la = before[part + "_lines"], after[part + "_lines"]
        cb, ca = before.get(part + "_chars", 0), after.get(part + "_chars", 0)
        return lb - la >= BETTER[part + "_lines"] and (cb - ca) / max(cb, 1) >= 0.5 * (lb - la) / max(lb, 1)
    if fewer("addon"):
        better.append("add-on lines")
    if fewer("test"):
        better.append("test lines")
    if 0 < after.get("lua_work", 0) <= before.get("lua_work", 0) * (1 - BETTER["work_pct"] / 100):
        better.append("test work")
    if before["luacheck"] - after["luacheck"] >= BETTER["luacheck"]:
        better.append("luacheck warnings")
    if has_cov and len(before["uncovered"]) - len(after["uncovered"]) >= BETTER["uncovered"]:
        better.append("functions no test calls")

    def row(label, b, a, fmt="%d"):
        d = a - b
        sign = "" if d == 0 else ("+" if d > 0 else "-")
        return "| %s | %s | %s | %s%s |" % (label, fmt % b, fmt % a, sign, fmt % abs(d))
    table = ["| | Before | After | Change |", "| --- | ---: | ---: | ---: |",
             row("Add-on lines of code", before["addon_lines"], after["addon_lines"]),
             row("Test lines of code", before["test_lines"], after["test_lines"]),
             row("Tests' Lua work (million instructions)", before.get("lua_work", 0) / 1000.0,
                 after.get("lua_work", 0) / 1000.0, "%.1f"),
             row("Test CPU time, all files (s; the machine's noise is about 10%)", before["cpu"], after["cpu"],
                 "%.1f"),
             row("Checks", checks_b, checks_a),
             row("luacheck warnings", before["luacheck"], after["luacheck"])]
    if has_cov:
        table.append(row("Functions no test calls", len(before["uncovered"]), len(after["uncovered"])))
    out = ["Add-on run: every recording must stay the same." if addon_run else
           "Test run: no add-on file changed, so the tests' own recordings may change."]
    if same:
        out += ["Changed for players:"] + ["- " + s for s in same]
    if worse:
        out += ["Worse:"] + ["- " + s for s in worse]
    if notes:
        out += ["For the pull request:"] + ["- " + s for s in notes]
    out += ["Better: %s" % (", ".join(better) if better else "nothing by the stop rule's margins")] + [""] + table
    code = 1 if same or worse else 0 if better else 2
    if code == 0 and not addon_run and not (has_cov and "canaries" in before and "canaries" in after):
        code = 3
        out.append("A test run is kept only with both snapshots taken with --coverage --canaries.")
    out.insert(0, ["Keep: nothing changed for players, nothing got worse, and %s got better." % " and ".join(better),
                   "Discard: this run changed something for players or made something worse.",
                   "Stop: nothing changed for players, but nothing got better by the stop rule's margins.",
                   "Can't judge yet: take both snapshots with --coverage --canaries."][code])
    return code, out


def scope(base="origin/main"):
    """(problems, changed lines counted): the run's commits and working tree against where it branched from base"""
    fork = git("merge-base", base, "HEAD")
    if fork is None:
        raise Broken("git can't find where this branch left %s (git fetch origin main)" % base)
    fork = fork.strip()
    names = (git("diff", "--no-renames", "--name-only", fork) or "").split() + \
        (git("ls-files", "--others", "--exclude-standard") or "").split()
    problems, counted, fragments = [], 0, []
    for path in sorted(set(names)):
        if path.startswith("changes/"):
            if FRAGMENT.match(path) and git("cat-file", "-e", "%s:%s" % (fork, path)) is None:
                fragments.append(path)
            else:
                problems.append("%s: a run adds only its own fragment, changes/code-janitor-<date>-run<n>-<area>.md"
                                % path)
            continue
        if off_limits(path):
            problems.append("%s is off limits for the janitor" % path)
        if path in FREE or path.startswith(LOG_DIR):
            if path.startswith(LOG_DIR) and git("cat-file", "-e", "%s:%s" % (fork, path)) is not None:
                problems.append("%s: an earlier run's log; a run writes only its own" % path)
            continue
        stat = git("diff", "--no-renames", "--numstat", fork, "--", path) or ""
        if stat.strip():
            add, rem = stat.split()[:2]
            counted += (int(add) if add.isdigit() else 0) + (int(rem) if rem.isdigit() else 0)
        elif os.path.isfile(os.path.join(REPO, path)):
            counted += sum(1 for _ in open(os.path.join(REPO, path), encoding="utf-8", errors="replace"))
    if len(fragments) > 1:
        problems.append("%d fragments; a run writes one" % len(fragments))
    if counted > MAX_CHANGED_LINES:
        problems.append("%d lines changed, at most %d per run" % (counted, MAX_CHANGED_LINES))
    return problems, counted


def main(argv):
    if argv[:1] == ["--one"]:
        run_one(*argv[1:4])
        return 0
    try:
        if argv[:1] == ["area"] and "--night" in argv:
            night = datetime.date.fromisoformat(argv[argv.index("--night") + 1])
            run = int(argv[argv.index("--run") + 1]) if "--run" in argv else 1
            name, fs = area_for(night, run)
            print("%s (run %d of the night of %s)" % (name, run, night.isoformat()))
            print("\n".join(fs))
            return 0
        if argv[:1] == ["next"] and "--night" in argv:
            night = datetime.date.fromisoformat(argv[argv.index("--night") + 1])
            run = int(argv[argv.index("--run") + 1]) if "--run" in argv else 1
            got = pick(night, run, open_pull_requests())
            if got[0] == "skip":
                print("skip: %s" % got[1])
            else:
                print("%s (run %d of the night of %s)" % (got[0], run, night.isoformat()))
                print("\n".join(got[1]))
                print("\n".join("# " + n for n in got[2]))
            return 0
        if argv[:1] == ["snapshot"] and len(argv) >= 2:
            repeat = int(argv[argv.index("--repeat") + 1]) if "--repeat" in argv else 1
            snap = snapshot(coverage="--coverage" in argv, repeat=repeat, planted="--canaries" in argv)
            with open(argv[1], "w") as f:
                json.dump(snap, f, indent=1, sort_keys=True)
            checks = [c for d in snap["files"].values() for c in d.get("checks", [])]
            failed = sum(1 for c in checks if not c[0])
            errors = [n for n, d in snap["files"].items() if "error" in d]
            print("%s: %d test files%s, %.1f million Lua instructions, %.1f s of CPU, golden pictures %s, %d add-on "
                  "and %d test lines of code" % (
                argv[1], len(snap["files"]), (", errors in " + ", ".join(errors)) if errors else "",
                snap["lua_work"] / 1000.0, snap["cpu"],
                "match" if snap["golden_pictures_match"] else "DIFFER", snap["addon_lines"], snap["test_lines"]))
            print("%d passed, %d failed" % (len(checks) - failed, failed))
            return 1 if failed or errors or not snap["golden_pictures_match"] else 0
        if argv[:1] == ["compare"] and len(argv) in (3, 5):
            with open(argv[1]) as f:
                before = json.load(f)
            with open(argv[2]) as f:
                after = json.load(f)
            replaced = {}
            if len(argv) == 5 and argv[3] == "--replaced":
                with open(argv[4]) as f:
                    replaced = json.load(f)
            code, out = compare(before, after, replaced)
            print("\n".join(out))
            return code
        if argv[:1] == ["scope"]:
            problems, counted = scope(argv[1] if len(argv) > 1 else "origin/main")
            print("\n".join(problems) if problems else "%d lines changed, within the cap of %d." % (
                counted, MAX_CHANGED_LINES))
            return 1 if problems else 0
    except Broken as e:
        print("Can't measure: %s" % e)
        return 3
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
