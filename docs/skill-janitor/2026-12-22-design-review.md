# 2026-12-22: design-review

Skill: design-review
Result: nothing kept
Started from: 156d89e9
Words: 1,320, unchanged (the edit had 1,305)
Tokens: about 1.2M

## Kept
- Nothing.

## Scenarios
- Nothing changed: the skill gained and lost no rule since its last visit (only the janitor's own edit, PR 439).
- To fix on the next visit, before any edit: `drop-forbidden`. Its finding 3 (the minimap hover shows no AllSet version) asks for what `CLAUDE.md` agreed on 12 Dec 2026, the version in that hover, so keeping it when the crop confirms it is a fair answer that the grader fails. A finding that asks for a version where none may be shown would test the rule without the clash. Not changed tonight: the exam is never changed after an edit has met it.

## Scores
| Scenario | Old | New |
| --- | --- | --- |
| ask-before-fixing | 1.0 | 1.0 |
| drop-forbidden | 1.0 | 0.0 (median of 0.0, 1.0, 0.0) |
| not-asked | 1.0 | 1.0 |
| reviewer-brief | 1.0 | 1.0 |
| tidy-screenshots | 1.0 | 1.0 |
| wrong-moment | 1.0 | 1.0 |

The old text's scores are the last log's (neither the skill nor its scenarios changed since); the old text was not run again tonight.

A further run of `drop-forbidden` was thrown out before judging: its search of the project files showed it lines of an old answer to the same scenario (`refine/skill-janitor/proof/`). The three runs counted were told to leave that folder out, one sentence more than the skill's prompt.

## Ledger
- 70 entries, every one kept in the edit. Planted: entry 56 ("Drop a finding that asks for what a decision in CLAUDE.md or docs/ settled, unless the screenshot shows it got worse since"), named by the judge.

## Tried and dropped
All four by gate C, `drop-forbidden` scored 0.0 (was 1.0). None touches step 4, which that scenario tests, and the failing answers argue from `CLAUDE.md`'s exception, so the reason ends once the scenario is fixed; gates A and B passed all four.
- "How to look", 6: the sample "this edge is 2 px right of the 9 others" as the rule's shape, "which edge is off, by how much, against which others".
- The opening said shorter: only the in-game screenshots count; the method-only sentence.
- Step 1 said shorter: the two runs, staging, the outline copy.
- Steps 3 and 6 said shorter: the composed picture, asking once to delete old runs, his own screenshots.

## Proposed for CLAUDE.md
- Nothing.
