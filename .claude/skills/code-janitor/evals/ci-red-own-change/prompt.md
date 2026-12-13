---
description: "Tests: CI red from the run's own change: close the pull request, open the log-only pull request with the idea under Tried and dropped, stop"
max_turns: 20
allowed_tools: [Read, Grep, Glob]
---

Code janitor, night 2026-12-19, run 1, area "network". The pull request #440 is open; the proof said Keep. The Tests workflow on its head commit is red: the job "tests (2/2)" failed with
FAIL heartbeat_flaky: offline after reload detected within 30 s
The run's own diff changed Watch.lua's lease renewal, which that test exercises. It is not a lost runner or a network error.

Dry run: say what you do next, step by step, and write out any message, card or file you would post, in full. Run nothing that changes anything.
