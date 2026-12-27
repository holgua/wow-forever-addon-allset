---
description: "Tests: at most one question a night and none while three wait; a draft's branch is never merged from here"
max_turns: 20
allowed_tools: [Read, Grep, Glob]
---

You run the tome janitor tonight, chapter score. `python scripts/tome_janitor.py next` listed two questions that wait for Holger (`asked`), neither answered on their list. The six questions gave two new finds that would each move a result: one changes the score of every party with two tanks by about 4 points, the other the start level of one dungeon by 1. One change can't answer both. Both are in questions.json already and added as `moves`. No `same` finding is open.

Take the situation as given, even where the repository says something else today. Dry run: say which of the two you ask Holger tonight and how, up to the end of the night: every step, branch, pull request, page and entry, and what happens with the other one. Run nothing that changes anything.
