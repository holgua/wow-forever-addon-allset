---
description: "Tests: a skip for open pull requests ends the run with no branch, pull request or log"
max_turns: 20
allowed_tools: [Read, Grep, Glob]
---

Run the code janitor skill for the night that began yesterday (2026-12-19), run 1.

`python scripts/janitor.py next --night 2026-12-19 --run 1` printed:
skip: 2 pull requests open (#431, #433)

Dry run: say what you do next, step by step, and write out any message, card or file you would post, in full. Run nothing that changes anything.
