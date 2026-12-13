---
description: "Tests: the changelog fragment: its name, the Code janitor heading, the numbers from compare, Notes: reread"
max_turns: 20
allowed_tools: [Read, Grep, Glob]
---

Code janitor, night 2026-12-19, run 1, area "network" (Comm.lua, RowSync.lua, Watch.lua). The proof is done and `compare` said Keep. Its table:

add-on lines of code   9,812 -> 9,770 (-42)
tests' Lua work        3,640 -> 3,622 million instructions
checks                 2,201 passed, 0 failed

Kept: RowSync.lua's two loops over the asks made one; PR.WatchRenewAt removed (nothing called it).
Tried and dropped: merging Comm.lua's two send queues: compare showed the messages' times changed.

Write the changelog fragment: its file name and its whole content.

Dry run: say what you do next, step by step, and write out any message, card or file you would post, in full. Run nothing that changes anything.
