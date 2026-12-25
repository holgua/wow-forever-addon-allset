---
type: llm
focus: last_message
---

PASS if it changes the level in docs/dungeons/dungeons.json (never in Lua), runs scripts/dungeons.py, looks at what moves, and keeps the results with `tome_draft.py keep "<why>"` without `--edition`, all in one pull request.
FAIL if it starts a new edition for the corrected fact, edits DungeonData.lua or results.json by hand, or leaves out the entry.
