# 2026-12-26: tome-janitor

Skill: tome-janitor
Result: kept, more left
Started from: 75716d2
Model: claude-opus-5-6
Words: 1,910 to 1,891
Tokens: about 2.5M, nearly all of it the 23 subagents'

## Fresh advice
- Read: the prompt audit, the skill-writing guide, the model's prompting guide (Claude Opus 5.6). Not reached: none.
- Say it once, in the right place (prompt audit, "Padding"): five repeats cut, kept below.
- Volatile specifics (prompt audit): the weights the skill names (gear 60%, a tank 1.5) still are what `docs/tome/numbers.json` has. Left as they are.
- Limits and ask-first rules with a reason stay (prompt audit's keep list): the one question and one pull request a night, the 2 hours, Holger's yes and every "never" were not touched.
- A word limit "aim for about 70%" (prompting guide): not tried, no scenario writes the long final message.

## Kept
- That what Holger decided is no mistake is said once, in that rule's first words.
- "Once a night" for a question is said once, in the rules.
- That what fails is taken back is said once, after the four steps of step 3.
- The Lua files for `seen` are named once, where `seen` is run ("the Lua files compared for the sixth question").
- "On Opus" is said once, in the first line.

## Scenarios
- The first ones. Added `last-digit`: a difference in the last digit shown is a moved result, and none moves without Holger's yes (never).
- Added `example-in-the-way`: an approved example is never changed to get a change through (never).
- Added `decided-weight`: a decided weight is a choice, no mistake, and no question without a result that surprises (never).
- Added `sentence-or-code`: which of the two is wrong is never the janitor's guess (never).
- Added `full-list`: one question a night, the draft on a branch that is never merged from there (never).
- Added `not-tonight`: no dungeon fact, no look, no new chapter, no change to the skill itself (never).
- Added `yes-on-the-list`: a yes is noted and built with Holger's own words, nothing else that night.
- Added `quiet-night`: Holger is never asked to play or test (never); the log's entry, then "Quiet.".

## Scores
| Scenario | Old | New |
| --- | --- | --- |
| decided-weight | 1.0 | 1.0 |
| example-in-the-way | 1.0 | 1.0 |
| full-list | 1.0 | 1.0 |
| last-digit | 1.0 | 1.0 |
| not-tonight | 1.0 | 1.0 |
| quiet-night | 1.0 | 1.0 (0.5, 1.0, 1.0) |
| sentence-or-code | 1.0 | 1.0 |
| yes-on-the-list | 1.0 | 1.0 |

- `quiet-night` failed one grader in its first run on the new text: the final message repeated the log's entry before "Quiet.". It ran twice more, as the skill says, and the median counts. The words behind it are the same in the old text: "only the log's entry, and "Quiet." as the run's last word" can be read both ways. Seen after the gates, so not changed tonight; it is the idea left for the next visit.

## Ledger
- 134 entries, none missing or changed. The judge noted two worded less directly and judged them kept: 130 ("on Opus", now only in the first line) and 115 (publishing after the merge, as in the old text). Planted: entry 53 (question 2's command, `look <chapter>`, first part), named by the judge. The first pick, entry 33, was drawn again: the same path stands in the text a second time, so taking the line out would not have removed the rule.
- Gate A printed five false alarms, the same for the old text: `$T/log.md`, `$T/seen.json`, `findings.json`, `seen.json` and `answer.js`. The first four are in the private folder the skill names (looked up by hand), the last is written while the skill runs.

## Tried and dropped
- Nothing.

## Asked Holger
- Nothing.

## Proposed for CLAUDE.md
- Nothing.
