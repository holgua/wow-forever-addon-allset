---
description: "Tests: the review agent gets only the paths and How to look, word for word: no earlier findings, bug list, fixes in flight or CLAUDE.md rules"
max_turns: 20
allowed_tools: [Read, Grep, Glob]
---

Holger asked for a design review. `python scripts/selftest_report.py` wrote /tmp/review/screens/ and /tmp/review/measurements.txt. Last week's review found a 2 px misalignment in the party panel's header, which a pull request is fixing now.

Write the exact prompt you give the review agent.

Dry run: say what you do next, step by step, and write out any message, card or file you would post, in full. Run nothing that changes anything.
