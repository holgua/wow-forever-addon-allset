# 2026-12-27: code-janitor

Skill: code-janitor
Result: kept, nothing more seen
Started from: 552afe69
Model: claude-opus-5-6
Words: 3,801 to 3,776
Tokens: about 2.6M, nearly all of it the 28 subagents'

## Fresh advice
- Read: the prompt audit, the skill-writing guide, the model's prompting guide (Claude Opus 5.6). Not reached: none.
- History narratives (prompt audit): two pieces in the opening cut, kept below.
- Volatile specifics (prompt audit): two commands don't do what the step wants; dropped by gate B, asked below.
- Fewer fixed steps and word limits (prompt audit): not tried. The proof is a fragile sequence and the 80 words are Holger's rule.

## Kept
- The opening no longer says what one run a night replaced, nor who chose the size cap, the off-limits list and the stop rule. Both steer nothing; "one Opus run a night (Holger, 7 Dec 2026)" stays.

## Scenarios
- None changed. What the skill gained since 23 Dec 2026 (the Tome of Formulae's and the testers' page among the page copies, `docs/tome/` off limits) is tested by `page-copies` and `off-limits-generated`, brought in step with those changes.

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

Both texts ran tonight (the skill had changed). The new text ran a second time after the two ideas below were taken back; these are that run's scores.

## Ledger
- 237 entries, none missing or changed. Planted: entry 97 ("An extra run 2 starts at the next night's area"), named by the judge. In the first round, with the two ideas below still in, the planted entry was 176 (the fragment's file name), named too.

## Tried and dropped
- Step 3's search for dropped ideas over `docs/janitor/2*.md` instead of `docs/janitor/*.md`: gate B, the command changed (entry 124).
- Step 3's search for a file's tests with `grep -rln` instead of `grep -ln`: gate B, the command changed (entry 127).

## Asked Holger
- Old: "grep -ln <file or PR. name> tests/". New: "grep -rln <file or PR. name> tests/". Contradicts: `tests/` is a folder, so without `-r` the search finds nothing (tried tonight).
- Old: "docs/janitor/*.md". New: "docs/janitor/2*.md". Contradicts: `docs/janitor/README.md`, which gives the second form; the first also reads the README's invented sample as if it were a dropped idea.

## Proposed for CLAUDE.md
- Nothing.
