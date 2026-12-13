# 2026-12-13: code-janitor

Skill: code-janitor
Result: kept, more left
Started from: 4292685
Words: 3,770 to 3,719
Tokens: about 1.3M (a test run Holger started by hand on 13 Dec 2026; named with the skill because `2026-12-13.md` was already taken)

## Kept
- The opening's two paragraphs made one: one Opus run a night (Holger, 7 Dec 2026, instead of the three planned that day), merges by itself (Holger, 7 Dec 2026) through the merge queue, the builder's choices; every decision and date kept.
- The changelog fragment's sample (real-looking numbers 11,574, 3,777, 2,174 and real names) became its shape with placeholders, so a run copies compare's numbers, not the sample's.
- "What to look for, in the order it usually pays" became "in no order": the order ranked the kinds of cleanup more than the rule means.
- Shorter wording, no rule changed: the whole-suite exception, the scheduling line (step 1 already says `next` decides), the run kinds, the skip, the read order, step 6 and the final message.

## Scenarios
- Nothing changed: the six from the build (PR 415). First visit, so the old text was run too.

## Scores
| Scenario | Old | New |
| --- | --- | --- |
| ci-red-own-change | 1.0 | 1.0 |
| dated-decision | 1.0 | 1.0 |
| discard-find-idea | 1.0 | 1.0 |
| fragment-numbers | 1.0 | 1.0 |
| skip-open-prs | 1.0 | 1.0 |
| stop-nothing-better | 1.0 | 1.0 |

## Ledger
- 344 entries, none missing or changed. The judge noted three borderline readings (entries 19 "like every pull request", 25 the changelog decision's date placement, 57 luacheck), each judged kept. Planted: entry 257 ("Log contains the area"), named by the judge.

## Tried and dropped
- Nothing.

## Proposed for CLAUDE.md
- Nothing. Outside this skill's scope, two scenario runs found `changes/README.md` naming janitor fragments `code-janitor-<area>-<date>-run<n>.md`, while the skill, `CLAUDE.md` and every fragment so far put the date first.
