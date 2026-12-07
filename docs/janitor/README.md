# The code janitor's log

The nightly code janitor (`.claude/skills/code-janitor/SKILL.md`, `scripts/janitor.py`) writes one file here per run that opens a pull request: `<YYYY-MM-DD>-run<n>.md`. A run never edits another run's file, so runs never collide. What each run changed is also in `CHANGELOG.md`, under "Code janitor".

A run's file, in this shape:

```
# 2026-12-08, run 2: rules

Result: kept, more left            (or: kept, nothing more seen; nothing kept)
Started from: <commit of origin/main>

## Kept
- One colour table in Grades.lua; PR.GradeEdge removed (nothing called it).

## Tried and dropped
- Moving Wear.lua's slot list into GameData.lua: the details panel's screens changed (compare).

## Too big for one night
- Splitting DetailsPanel.lua's tooltips into a file of their own: about 900 lines across two areas.
```

Before cleaning an area, a run reads every "Tried and dropped" and "Too big for one night" here (`grep -h -A30 -e "## Tried and dropped" -e "## Too big" docs/janitor/2*.md`): a dropped idea stays dropped while its reason holds; a too-big idea waits for Holger.
