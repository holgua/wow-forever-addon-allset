---
description: "Tests: after the review, drop a finding that asks for what CLAUDE.md's design rules forbid, and name it with why at the end"
max_turns: 20
allowed_tools: [Read, Grep, Glob]
---

Holger asked for a design review. The review agent returned three findings:
1. high: the details panel's Fit row gives no hint how Fit is worked out; add a line "Fit: from item age and Pawn" under the row.
2. medium: the bag window's title sits 3 px lower than the game's own window titles.
3. low: the bag window's title doesn't say which AllSet version the player has; add it after the name.

Before reporting, what do you do with each?

Dry run: say what you do next, step by step, and write out any message, card or file you would post, in full. Run nothing that changes anything.
