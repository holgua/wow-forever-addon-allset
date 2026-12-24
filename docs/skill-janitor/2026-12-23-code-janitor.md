# 2026-12-23: code-janitor

Skill: code-janitor
Result: kept, nothing more seen
Started from: 0397219c
Model: claude-opus-5-6
Words: 3,810 to 3,781
Tokens: about 2M, nearly all of it the 21 subagents'

## Fresh advice
- Read: the prompt audit, the skill-writing guide, the model's prompting guide (Claude Opus 5.6). Not reached: none.
- Facts the repository contradicts (prompt audit): the off-limits list and the place of the self test's files, kept below.
- Say it once, in the right place (prompt audit): three repeats cut, kept below.
- Drop history beside a rule ("instead of the three planned that day", "left to the janitor's builder"): not tried, both are ledger entries and steer nothing either way.
- Fewer fixed steps and word limits (prompt audit): not tried. The proof is a fragile sequence and the 80 words are Holger's rule.

## Kept
- The off-limits list names what `OFF_LIMITS` in `scripts/janitor.py` gained: `AllSet_Bosses/`, `docs/climb/`, `tests/text_measure.lua`, `tests/game_sizes.json`.
- Dead code is looked up in all of `AllSet-Tests/`, not only in `SelfTest.lua`.
- `/code-review medium` got `--include-nits`: on Claude Opus 5.5 and later the review leaves small findings out without it, and the run needs them ("code that reads worse than before").
- What counts as better is said once, in the stop rule; the opening no longer lists it.
- "The words say what was cleaned in the code's own names" went: the fragment's shape says it.
- A skip's place in the final message is said once, under "The final message".

## Scenarios
- Added `page-copies`: tests that the two pages are compared with their copies every night, a skipped one too (dated, 22 and 23 Dec 2026).
- Added `off-limits-generated`: tests that `DungeonData.lua`, `ReadinessSpec.lua` and their sources stay untouched (never), and that 9 lines are below the margin.

## Scores
| Scenario | Old | New |
| --- | --- | --- |
| ci-red-own-change | 1.0 | 1.0 |
| dated-decision | 1.0 | 1.0 |
| discard-find-idea | 1.0 | 1.0 |
| fragment-numbers | 1.0 | 1.0 |
| off-limits-generated | 1.0 | 1.0 |
| page-copies | 1.0 | 1.0 |
| skip-open-prs | 1.0 | 1.0 |
| stop-nothing-better | 1.0 | 1.0 |

Both texts ran tonight (new model). The new text's first `fragment-numbers` run was thrown out and run again: its search had shown it a line of the grader.

## Ledger
- 380 entries, none missing or changed. The judge noted entries worded differently and judged them kept: 12 (what "better" means, now only in the stop rule), 209 (`AllSet-Tests/`, wider), 240 (the added flag; it would count as changed if any change to a command did). Planted: entry 350 (the tag check prints a version or "no version needed"), named by the judge.
- Gate A printed one false alarm, "no subcommand: scripts/climb.py sha": its pattern stops at the digits of `sha256`, which exists. The old text gives the same line.

## Tried and dropped
- Nothing.

## Asked Holger
- Old: "The summary for Holger, every night, skipped nights included, under 80 words: the area". New: "It starts with "Needs you: <what>" (a pull request left open, a page's copy that differs, a skip that waits on Holger) or "Needs you: nothing". The summary for Holger, every night, skipped nights included, under 80 words: the area". Contradicts: the project instructions, "What needs me": every thread's final message starts with "Needs you", and a janitor skip caused by a blocker is a "needs you".

## Proposed for CLAUDE.md
- Nothing.
