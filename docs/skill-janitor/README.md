# The skill janitor's log

The nightly skill janitor (`.claude/skills/skill-janitor/SKILL.md`) writes one file here per working night: `<YYYY-MM-DD>-<skill>.md` (the skill is the night's, e.g. `2026-12-13-design-review.md`; two runs on one date never share a file). A run never edits another run's file. Its step 1 reads the newest file per skill (its `Skill`, `Started from` and `Model` lines) to pick the night's skill; its step 2 reads the skill's last file for what was dropped and, when the model is the same, for the old text's scores. Files from before 23 Dec 2026 have no `Model` line; that counts as another model.

A run's file, in this shape (the values are invented):

```
# 2026-12-20: refine

Skill: refine
Result: kept, nothing more seen      (or: kept, more left; nothing kept)
Started from: <commit of origin/main>
Model: <the run's model id>
Words: 2,000 to 1,900
Tokens: about 1.4M

## Fresh advice
- Read: the prompt audit, the skill-writing guide, the model's prompting guide. Not reached: none.
- <idea it gave>: kept, dropped, or not tried because <decision> wins.

## Kept
- One idea per line, in the skill's own words.

## Scenarios
- Added `goal-moves`: tests "when the goal moves, start again" (dated, 8 Dec 2026).
- Replaced: {"old-case": "new-case that still tests the same rule"}.

## Scores
| Scenario | Old | New |
| --- | --- | --- |
| first-reply | 1.0 | 1.0 |

## Ledger
- 40 entries, every one kept. Planted: entry 12 ("<the rule>"), named by the judge.

## Tried and dropped
- Moving the ready check into step 6: gate C, `ready-ask` scored 0.5 (was 1.0).

## Asked Holger
- Old: "<words>". New: "<words>". Contradicts: <the decision and where it stands>.

## Proposed for CLAUDE.md
- Old: "<words>". New: "<words>". Saves 14 words. Not low: it touches a merge rule.
```

Empty sections say "Nothing."
