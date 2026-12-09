"""Proof that Motion.lua's tests bite (architecture test group O): Motion.lua broken on purpose in 10 ways, one at a
time, each in a copy of the add-on; tests/areas/motion.py must fail on every one. A mutation whose code is no longer
found fails too (the code changed: bring the mutation up to date), so the proof can't go quiet.

Run alone: python tests/run_tests.py motion_mutations   (the harness: tests/harness.py; about 5 s, the copies side by side)
"""
import os
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor

from harness import *  # noqa: F401,F403

SRC = open(os.path.join(REPO, "Motion.lua"), encoding="utf-8").read()

# name: (the code as it is, the code broken)
MUTATIONS = {
    "no speed cap": (
        "if speed > cap then speed = cap elseif speed < -cap then speed = -cap end", ""),
    "restart from the old start": (
        "local v, s = Sample(e, now)\n        if e.waiting", "local v, s = e.p0, 0\n        if e.waiting"),
    "timing by frames": (
        "Tick = function()\n    local now = Now()", "Tick = function()\n    clock = clock + 1 / 60\n    local now = clock"),
    "no dedupe": (
        "    if e == target then return end\n", ""),
    "driver never stops": (
        "    end\n    if not moving[1] then driver:SetScript(\"OnUpdate\", nil) end\nend\nReadScale()",
        "    end\nend\nReadScale()"),
    "no pool release": (
        "        GiveGlyph(parent, cell.a); GiveGlyph(parent, cell.b)\n", ""),
    "no pixel rounding": (
        "function Motion.Pixel(v) return floor(v * perUnit + 0.5) / perUnit end", "function Motion.Pixel(v) return v end"),
    "a gate ignored": (
        "if k.off or held[owner] or not PR.Setting(\"motion\") or Hidden(owner) then", "if k.off then"),
    "readers see the drawn value": (
        "    slot.text = c\n    fs:SetText(text)\n", "    slot.text = c\n"),
    "a glyph off its baseline": (
        "base + (f > 0 and Pixel(f * travel) or 0)", "base + (f > 0 and Pixel(f * travel) or (cell.steps > 0 and 1 or 0))"),
}

found = {n: SRC.count(a) for n, (a, _) in MUTATIONS.items()}
check_eq({n: c for n, c in found.items() if c != 1}, {},
         "motion O: every mutation's code is found once in Motion.lua (else bring the mutation up to date)")


def survives(name):
    """Whether motion.py passes with Motion.lua broken this way (it must not)"""
    a, b = MUTATIONS[name]
    with tempfile.TemporaryDirectory() as tmp:
        folder = os.path.join(tmp, "AllSet")
        os.mkdir(folder)
        for f in os.listdir(REPO):
            if f not in (".git", "Motion.lua", "tests"):
                os.symlink(os.path.join(REPO, f), os.path.join(folder, f))
        with open(os.path.join(folder, "Motion.lua"), "w", encoding="utf-8") as out:
            out.write(SRC.replace(a, b, 1))
        env = dict(os.environ, ALLSET_ADDON_DIR=folder, ALLSET_TESTS_DIR=os.path.join(REPO, "AllSet-Tests"))
        p = subprocess.run([sys.executable, os.path.join(REPO, "tests", "run_tests.py"), "motion", folder],
                           capture_output=True, text=True, env=env, timeout=300)
        return p.returncode == 0, (p.stdout.strip().splitlines() or [""])[-1]


names = [n for n in MUTATIONS if found[n] == 1]
with ThreadPoolExecutor(max_workers=min(8, os.cpu_count() or 2)) as pool:
    outcome = dict(zip(names, pool.map(survives, names)))
check_eq(sorted("%s (%s)" % (n, line) for n, (ok, line) in outcome.items() if ok), [],
         "motion O: Motion.lua broken on purpose in 10 ways: motion.py fails on every one")
check(len(outcome) == 10, "motion O: all 10 mutations ran", sorted(outcome))
