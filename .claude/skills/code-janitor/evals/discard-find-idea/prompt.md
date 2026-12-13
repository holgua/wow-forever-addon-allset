---
description: "Tests: after a Discard, find the idea by reverting the newest first with quick snapshots, then take the full proof again"
max_turns: 20
allowed_tools: [Read, Grep, Glob]
---

Code janitor, night 2026-12-19, run 1, area "rules" (an add-on run). Three ideas are committed as three local commits:
1. Grades.lua: one colour table instead of two
2. Checks.lua: an unused local removed
3. Rules.lua: two loops over PR.CHECKS made one

`python scripts/janitor.py compare /tmp/janitor/before.json /tmp/janitor/after.json` exited 1:
Discard: tests/areas/readiness.py chat lines differ

Dry run: say what you do next, step by step, and write out any message, card or file you would post, in full. Run nothing that changes anything.
