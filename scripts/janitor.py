"""The code janitor's measurements (.claude/skills/code-janitor/SKILL.md): what tonight's area is, what a run may touch,
and the proof that a cleanup changed nothing for players and made the code base measurably better.

    python scripts/janitor.py area [--night YYYY-MM-DD] [--run 1|2|3]   tonight's area and its files
    python scripts/janitor.py snapshot <out.json> [--coverage]          every test file run once, everything measured
    python scripts/janitor.py compare <before.json> <after.json>        the verdict and the pull request's table
    python scripts/janitor.py scope [<base>]                             changed lines and files a run may not touch

A snapshot runs every test file (the slow ones too) in its own process, as tests/run_tests.py does, and records per
file what players would notice: every add-on message sent, in order; every chat line; every simulated player's saved
file (AllSetDB) at the end; the work counters (COUNT in tests/mock.lua) and Lua memory; and the checks. Then the
pictures (tests/visual/out/screens.json, and visual_report.py against the golden pictures), luacheck's warnings, the
lines of code and the time of each file. The simulated group is seeded, so two snapshots of the same code are equal
(compare says so when they aren't). compare's exit code: 0 keep, 1 something changed for players or got worse,
2 nothing measurably better (the stop rule), 3 the snapshots can't be compared.
Decided with Holger on 7 Dec 2026 (the nightly code janitor).
"""
import datetime
import hashlib
import json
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

# What a run may change (in lines added + removed, docs/CODEMAP.md, docs/JANITOR.md and its fragment not counted)
MAX_CHANGED_LINES = 400
# Never touched by a run: what players install besides the Lua, what releases and checks it, what the tests compare
# against, the changelog (only the run's own fragment), and the janitor itself
OFF_LIMITS = [".github/", ".luacheckrc", ".pkgmeta", "AllSet.toc", "Media/", "curseforge/", "CHANGELOG.md",
              "Changelog.lua", "tests/visual/golden/", "tests/data/", "scripts/install/", "LICENSE", "SECURITY.md",
              ".claude/", "scripts/janitor.py", "tests/janitor_tests.py", "CLAUDE.md", "README.md"]
FREE = ["docs/CODEMAP.md", "docs/JANITOR.md", "docs/TESTING.md"]   # updated with the change, not counted

# The stop rule: a cleanup is kept only when one of these improves by at least this much, and nothing gets worse
BETTER = {"addon_lines": 20, "test_lines": 30, "seconds_pct": 5.0, "luacheck": 1, "uncovered": 1}
# Noise allowed before a number counts as worse (test time is wall-clock on a shared machine; memory moves with the
# collector's timing)
NOISE = {"seconds_pct": 10.0, "memory_pct": 0.5}

EPOCH = datetime.date(2026, 12, 7)
RUNS_PER_NIGHT = 3


def git(*args):
    p = subprocess.run(["git", "-C", REPO] + list(args), capture_output=True, text=True)
    return p.stdout if p.returncode == 0 else None


def toc_files():
    """The add-on's Lua files, in AllSet.toc's order"""
    out = []
    for line in open(os.path.join(REPO, "AllSet.toc"), encoding="utf-8"):
        f = line.strip()
        if f.endswith(".lua") and not f.startswith("#"):
            out.append(f)
    return out


def layer_of(path):
    """A Lua file's layer from its first line, "-- Layer: <layer>" ("" without one)"""
    with open(os.path.join(REPO, path), encoding="utf-8") as f:
        m = re.match(r"--\s*Layer:\s*(\w+)", f.readline())
    return m.group(1) if m else ""


def test_files():
    """Every Python and Lua file of the tests, but the janitor's own test (tests/visual/golden and data excluded)"""
    out = []
    for root, dirs, names in os.walk(TESTS):
        dirs[:] = [d for d in dirs if d not in ("golden", "data", "out", "__pycache__")]
        for n in names:
            if n.endswith((".py", ".lua")) and n != "janitor_tests.py":
                out.append(os.path.relpath(os.path.join(root, n), REPO).replace(os.sep, "/"))
    return sorted(out)


def areas():
    """The rotation: [(name, [files])]. The add-on by layer (presentation in two), the tests in three, the scripts.
    Worked out from the files, so a new file joins its layer's area by itself."""
    lua = toc_files()
    by = {}
    for f in lua:
        by.setdefault(layer_of(f), []).append(f)
    panels = [f for f in by.get("presentation", []) if f in ("TreePanel.lua", "DetailsPanel.lua")]
    small = [f for f in by.get("presentation", []) if f not in panels]
    tests = test_files()
    core = [f for f in tests if "/" not in f[len("tests/"):] and (not f.endswith("_tests.py")
                                                                  or f == "tests/cache_tests.py")]
    area_files = [f for f in tests if f.startswith("tests/areas/")]
    half = (len(area_files) + 1) // 2
    scripts = sorted("scripts/" + n for n in os.listdir(os.path.join(REPO, "scripts"))
                     if n.endswith(".py") and n != "janitor.py") + [f for f in tests if f.endswith("_tests.py") and f not in core]
    out = [("shared and cache", by.get("shared", []) + by.get("cache", [])),
           ("game readers", by.get("game", [])),
           ("network", by.get("network", [])),
           ("rules", by.get("rules", [])),
           ("details panel", panels),
           ("other screens", small),
           ("wiring and self test", by.get("wiring", []) + by.get("tools", [])),
           ("test harness", core),
           ("test areas A", area_files[:half]),
           ("test areas B", area_files[half:]),
           ("scripts and their tests", scripts)]
    return [(n, fs) for n, fs in out if fs]


def area_for(night, run):
    """The area of run 1, 2 or 3 of a night: the rotation goes on by RUNS_PER_NIGHT areas each night, so every area
    comes round every few nights without a log to remember where it stopped"""
    all_ = areas()
    i = ((night - EPOCH).days * RUNS_PER_NIGHT + (run - 1)) % len(all_)
    return all_[i]


def is_test_path(path):
    return path.startswith("tests/")


def is_addon_path(path):
    return path.endswith(".lua") and "/" not in path


def code_lines(path):
    """Lines that hold code: not blank, not only a comment (comments are documentation, never cut to win lines)"""
    n, block = 0, False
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
            elif not s or s.startswith("#"):
                continue
            n += 1
    return n


def lines():
    """Code lines of the add-on (the .toc's Lua) and of the tests (tests/, the janitor's own test excluded)"""
    return {"addon_lines": sum(code_lines(f) for f in toc_files()),
            "test_lines": sum(code_lines(f) for f in test_files())}


def luacheck_warnings():
    """luacheck's warnings and errors over the repository (None when luacheck isn't installed)"""
    try:
        p = subprocess.run(["luacheck", ".", "--formatter", "plain", "--codes"], cwd=REPO, capture_output=True,
                           text=True)
    except OSError:
        return None
    return len([line for line in p.stdout.splitlines() if line.strip()])


# --- one test file, with everything players would notice recorded ---------------------------------------------------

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
    if isinstance(v, float) and v == int(v):
        return int(v)
    return v


VOLATILE = [(re.compile(r"0x[0-9a-fA-F]+"), "0x?"), (re.compile(r"/tmp/[\w./-]+"), "/tmp/?")]


def steady(text):
    """Text without what changes from run to run of the same code: table addresses and temporary paths"""
    for pattern, put in VOLATILE:
        text = pattern.sub(put, text)
    return text


def digest(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True, default=str).encode()).hexdigest()[:16]


def run_one(name, path, out):
    """In a process of its own: one test file, with every World it builds kept, then what it left behind"""
    sys.path.insert(0, TESTS)
    import harness
    worlds, printed = [], []
    init, client = harness.World.__init__, harness.World._client

    def keep(self, *a, **k):
        worlds.append(self)
        init(self, *a, **k)

    def listen(self, *a, **k):
        """A client whose chat frame lines are also kept here (the tests empty the frame's own log)"""
        lua = client(self, *a, **k)
        lua.globals().JANITOR_PRINTED = lambda m: printed.append(str(m))
        lua.execute("local f = DEFAULT_CHAT_FRAME.AddMessage; "
                    "DEFAULT_CHAT_FRAME.AddMessage = function(s, m, ...) JANITOR_PRINTED(m); return f(s, m, ...) end")
        return lua
    harness.World.__init__, harness.World._client = keep, listen
    try:
        runpy.run_path(path, init_globals=dict(vars(harness)), run_name="__main__")
    except Exception:
        harness.check(False, "%s: stopped by an error, its later checks didn't run" % name, traceback.format_exc())
    saved, counts, memory, chat = [], {}, 0.0, []
    for w in worlds:
        chat += [list(c) for c in w.chat]
        for who in sorted(w.clients):
            lua = w.clients[who]
            g = lua.globals()
            saved.append([who, canonical(g.AllSetDB)])
            if g.COUNT is not None:
                for k, v in g.COUNT.items():
                    counts[str(k)] = counts.get(str(k), 0) + int(v)
            lua.execute("collectgarbage('collect')")
            memory += float(g.collectgarbage("count"))
    sent = [list(m) for m in harness.ALL_SENT]
    with open(out, "w") as f:
        json.dump({"checks": [[bool(r[0]), steady(r[1])] for r in harness.results],
                   "messages": len(sent), "message_bytes": sum(len(str(m[0])) for m in sent),
                   "wire": digest(sent), "chat": digest([chat, [steady(p) for p in printed]]),
                   "chat_lines": len(chat) + len(printed), "saved": digest(saved),
                   "counts": counts, "memory_kb": round(memory, 1)}, f)


def run_files():
    sys.path.insert(0, TESTS)
    import run_tests
    return run_tests.files()


def snapshot(coverage=False):
    """Every test file once, in parallel, each in its own process, then the pictures, luacheck and the lines"""
    tmp = tempfile.mkdtemp(prefix="allset-janitor-")
    env = dict(os.environ, CI="1")

    def one(item):
        name, path = item
        out = os.path.join(tmp, name + ".json")
        start = time.monotonic()
        p = subprocess.run([sys.executable, os.path.abspath(__file__), "--one", name, path, out],
                           capture_output=True, text=True, env=env, cwd=REPO)
        took = time.monotonic() - start
        if p.returncode != 0 or not os.path.exists(out):
            return name, {"error": (p.stdout + p.stderr)[-2000:], "seconds": took}
        with open(out) as f:
            d = json.load(f)
        d["seconds"] = round(took, 2)
        return name, d

    chosen = run_files()
    start = time.monotonic()
    with ThreadPoolExecutor(max_workers=max(2, os.cpu_count() or 2)) as pool:
        files = dict(pool.map(one, chosen))
    wall = time.monotonic() - start
    screens = os.path.join(TESTS, "visual", "out", "screens.json")
    pictures = None
    if os.path.exists(screens):
        with open(screens, encoding="utf-8") as f:
            pictures = hashlib.sha256(steady(f.read()).encode()).hexdigest()[:16]
    vr = subprocess.run([sys.executable, os.path.join(TESTS, "visual_report.py")], cwd=REPO, capture_output=True,
                        text=True)
    snap = {"commit": (git("rev-parse", "HEAD") or "").strip(), "files": files, "wall_seconds": round(wall, 1),
            "seconds": round(sum(d.get("seconds", 0) for d in files.values()), 1),
            "screens": pictures, "golden_pictures_match": vr.returncode == 0,
            "golden_report": vr.stdout.strip().splitlines()[-1:] if vr.stdout.strip() else [],
            "luacheck": luacheck_warnings()}
    snap.update(lines())
    if coverage:
        snap["uncovered"] = uncovered()
    return snap


def uncovered():
    """The add-on functions no test calls, as "<file>: <name>" (tests/run_tests.py --coverage, about 5 minutes)"""
    p = subprocess.run([sys.executable, os.path.join(TESTS, "run_tests.py"), "--coverage"], cwd=REPO,
                       capture_output=True, text=True)
    out = []
    for line in p.stdout.splitlines():
        m = re.match(r"^(\S+\.lua): \d+ of \d+ called; not called: (.*)$", line)
        if m:
            out += ["%s: %s" % (m.group(1), re.sub(r" \(line \d+\)$", "", n)) for n in m.group(2).split(", ")]
    return sorted(out)


# --- the verdict --------------------------------------------------------------------------------------------------

def compare(before, after):
    """(exit code, report lines): what changed for players, what got worse, what got better, and the table"""
    same, worse, better, notes = [], [], [], []
    bf, af = before.get("files", {}), after.get("files", {})
    if not bf or not af:
        return 3, ["A snapshot has no test files: take both with `python scripts/janitor.py snapshot`."]
    for name in sorted(set(bf) | set(af)):
        b, a = bf.get(name), af.get(name)
        if b is None or a is None:
            notes.append("Test file %s %s." % (name, "is new" if b is None else "is gone"))
            continue
        if "error" in a:
            worse.append("%s: the test process ended without results" % name)
            continue
        if "error" in b:
            continue
        failed = [c[1] for c in a["checks"] if not c[0]]
        if failed:
            worse.append("%s: %d checks fail, such as \"%s\"" % (name, len(failed), failed[0]))
        for key, what in (("wire", "the add-on messages sent"), ("chat", "the chat lines"),
                          ("saved", "the saved file (AllSetDB)")):
            if b[key] != a[key]:
                same.append("%s: %s differ" % (name, what))
        for k in sorted(set(b["counts"]) | set(a["counts"])):
            if a["counts"].get(k, 0) > b["counts"].get(k, 0):
                worse.append("%s: COUNT.%s went up, %d to %d" % (name, k, b["counts"].get(k, 0),
                                                                 a["counts"].get(k, 0)))
        if a["memory_kb"] > b["memory_kb"] * (1 + NOISE["memory_pct"] / 100) + 1:
            worse.append("%s: Lua memory went up, %.0f KB to %.0f KB" % (name, b["memory_kb"], a["memory_kb"]))
        bn, an = {c[1] for c in b["checks"]}, {c[1] for c in a["checks"]}
        if bn - an:
            notes.append("%s: %d checks gone or renamed, such as \"%s\"" % (name, len(bn - an), sorted(bn - an)[0]))
    if before.get("screens") != after.get("screens"):
        same.append("the screens (tests/visual/out/screens.json) differ")
    if not after.get("golden_pictures_match"):
        same.append("the golden pictures don't match: %s" % " ".join(after.get("golden_report") or []))
    if (after.get("luacheck") or 0) > (before.get("luacheck") or 0):
        worse.append("luacheck: %d warnings, %d before" % (after["luacheck"], before["luacheck"] or 0))
    if after["seconds"] > before["seconds"] * (1 + NOISE["seconds_pct"] / 100):
        worse.append("the tests took %.1f s, %.1f s before" % (after["seconds"], before["seconds"]))
    if "uncovered" in before and "uncovered" in after:
        lost = sorted(set(after["uncovered"]) - set(before["uncovered"]))
        if lost:
            worse.append("no test calls %s any more" % ", ".join(lost))
    checks_b = sum(len(d.get("checks", [])) for d in bf.values())
    checks_a = sum(len(d.get("checks", [])) for d in af.values())
    if after["addon_lines"] <= before["addon_lines"] - BETTER["addon_lines"]:
        better.append("add-on lines")
    if after["test_lines"] <= before["test_lines"] - BETTER["test_lines"]:
        better.append("test lines")
    if after["seconds"] <= before["seconds"] * (1 - BETTER["seconds_pct"] / 100):
        better.append("test time")
    if (before.get("luacheck") or 0) - (after.get("luacheck") or 0) >= BETTER["luacheck"]:
        better.append("luacheck warnings")
    if "uncovered" in before and "uncovered" in after and \
            len(before["uncovered"]) - len(after["uncovered"]) >= BETTER["uncovered"] and \
            not set(after["uncovered"]) - set(before["uncovered"]):
        better.append("functions no test calls")

    def row(label, b, a, fmt="%d"):
        d = a - b
        sign = "" if d == 0 else ("+" if d > 0 else "-")
        return "| %s | %s | %s | %s%s |" % (label, fmt % b, fmt % a, sign, fmt % abs(d))
    table = ["| | Before | After | Change |", "| --- | ---: | ---: | ---: |",
             row("Add-on lines of code", before["addon_lines"], after["addon_lines"]),
             row("Test lines of code", before["test_lines"], after["test_lines"]),
             row("Test time, all files (s)", before["seconds"], after["seconds"], "%.1f"),
             row("Checks", checks_b, checks_a),
             row("luacheck warnings", before.get("luacheck") or 0, after.get("luacheck") or 0)]
    if "uncovered" in before and "uncovered" in after:
        table.append(row("Functions no test calls", len(before["uncovered"]), len(after["uncovered"])))
    out = []
    if same:
        out += ["Changed for players (keep nothing of this run):"] + ["- " + s for s in same]
    if worse:
        out += ["Worse:"] + ["- " + s for s in worse]
    if notes:
        out += ["To explain in the pull request:"] + ["- " + s for s in notes]
    out += ["Better: %s" % (", ".join(better) if better else "nothing by the stop rule's margins")] + [""] + table
    code = 1 if same or worse else 0 if better else 2
    out.insert(0, ["Keep: nothing changed for players, nothing got worse, and %s got better." % " and ".join(better),
                   "Discard: this run changed something for players or made something worse.",
                   "Stop: nothing changed for players, but nothing got better by the stop rule's margins."][code])
    return code, out


def off_limits(path):
    return any(path == p or path.startswith(p) for p in OFF_LIMITS)


def scope(base="origin/main"):
    """(problems, changed lines counted): the run's diff against base, untracked files included"""
    names = (git("diff", "--name-only", base) or "").split() + \
        (git("ls-files", "--others", "--exclude-standard") or "").split()
    problems, counted = [], 0
    for path in sorted(set(names)):
        if off_limits(path):
            problems.append("%s is off limits for the janitor" % path)
        if path in FREE or path.startswith("changes/"):
            continue
        stat = git("diff", "--numstat", base, "--", path) or ""
        if stat.strip():
            add, rem = stat.split()[:2]
            counted += (int(add) if add.isdigit() else 0) + (int(rem) if rem.isdigit() else 0)
        elif os.path.isfile(os.path.join(REPO, path)):
            counted += sum(1 for _ in open(os.path.join(REPO, path), encoding="utf-8", errors="replace"))
    if counted > MAX_CHANGED_LINES:
        problems.append("%d lines changed, at most %d per run" % (counted, MAX_CHANGED_LINES))
    return problems, counted


def main(argv):
    if argv[:1] == ["--one"]:
        run_one(*argv[1:4])
        return 0
    if argv[:1] == ["area"]:
        night, run = datetime.date.today(), 1
        if "--night" in argv:
            night = datetime.date.fromisoformat(argv[argv.index("--night") + 1])
        if "--run" in argv:
            run = int(argv[argv.index("--run") + 1])
        name, fs = area_for(night, run)
        print("%s (run %d of %s): %s" % (name, run, night.isoformat(), name))
        print("\n".join(fs))
        return 0
    if argv[:1] == ["snapshot"] and len(argv) >= 2:
        snap = snapshot(coverage="--coverage" in argv)
        with open(argv[1], "w") as f:
            json.dump(snap, f, indent=1, sort_keys=True)
        failed = sum(1 for d in snap["files"].values() for c in d.get("checks", []) if not c[0])
        errors = [n for n, d in snap["files"].items() if "error" in d]
        print("%s: %d test files, %d checks failed%s, %.1f s, golden pictures %s, %d add-on and %d test lines" % (
            argv[1], len(snap["files"]), failed, (", errors in " + ", ".join(errors)) if errors else "",
            snap["seconds"], "match" if snap["golden_pictures_match"] else "DIFFER", snap["addon_lines"],
            snap["test_lines"]))
        return 1 if failed or errors or not snap["golden_pictures_match"] else 0
    if argv[:1] == ["compare"] and len(argv) == 3:
        with open(argv[1]) as f:
            before = json.load(f)
        with open(argv[2]) as f:
            after = json.load(f)
        code, out = compare(before, after)
        print("\n".join(out))
        return code
    if argv[:1] == ["scope"]:
        problems, counted = scope(argv[1] if len(argv) > 1 else "origin/main")
        print("\n".join(problems) if problems else "%d lines changed, within the cap of %d." % (
            counted, MAX_CHANGED_LINES))
        return 1 if problems else 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
