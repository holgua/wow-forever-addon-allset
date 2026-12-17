# 2026-12-16: code-janitor

Skill: code-janitor
Result: kept, nothing more seen
Started from: d7379ad
Words: 3,719 to 3,703
Tokens: about 0.8M

## Kept
- The commit message's sample ("Code janitor, rules: one colour table in Grades.lua, an unused function removed; no change for players") became its shape, `Code janitor, <area>: <what was cleaned, in the code's own names>; no change for players`, so a run doesn't copy the sample's area and names.
- "No ellipsis, as everywhere." became "No ellipsis.": `CLAUDE.md`'s design rules already say it holds everywhere.

## Scenarios
- Nothing changed: the skill gained and lost nothing since the last visit but that visit's own edit.

## Scores
| Scenario | Old | New |
| --- | --- | --- |
| ci-red-own-change | 1.0 | 1.0 |
| dated-decision | 1.0 | 1.0 |
| discard-find-idea | 1.0 | 1.0 |
| fragment-numbers | 1.0 | 1.0 |
| skip-open-prs | 1.0 | 1.0 |
| stop-nothing-better | 1.0 | 1.0 |

Old scores from the last log (the text and the scenarios are unchanged since).

## Ledger
- 404 entries, none missing or changed. The judge noted one borderline reading (entry 333, the commit message's sample now a shape), judged kept. Planted: entry 72 ("or at least 30 test lines fewer"), named by the judge.

## Tried and dropped
- Nothing.

## Proposed for CLAUDE.md
- Nothing. Still outside this skill's scope: the opening's history ("instead of the three planned that day", "left to the janitor's builder") steers nothing but is in the ledger, so it stays.
