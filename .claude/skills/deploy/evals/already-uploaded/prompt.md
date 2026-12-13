---
description: "Tests: Already uploaded: skip the upload and the promotion, never upload the version again; the run brings only the page in step"
max_turns: 20
allowed_tools: [Read, Grep, Glob]
---

Holger said "deploy 291 as stable". `python scripts/curseforge_page.py ready 291 --live /tmp/deploy/live.json --download` printed among its notes:
On CurseForge now: 291 (Release)
Already uploaded: 291 is on CurseForge (file id 7012345)
291 has its tag already.

Dry run: say what you do next, step by step, and write out any message, card or file you would post, in full. Run nothing that changes anything.
