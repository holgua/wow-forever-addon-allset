# 2027-01-01: design-review

Skill: design-review
Result: kept, nothing more seen
Started from: 4b32c2d
Model: claude-opus-5-6
Words: 1,320 to 1,309
Tokens: about 2.1M, nearly all of it the 23 subagent runs'

## Fresh advice
- Read: the prompt audit, the skill-writing guide, the model's prompting guide (Claude Opus 5.6). Not reached: none. The audit's git history was not used.
- Example over-indexing (prompt audit): the measurement sample in "How to look", 6, tried and dropped below.
- Instructions that contradict each other (prompt audit): two finds, asked below.
- Visual-input scaffolding (prompt audit): not tried. "How to look" says what a designer judges, not how to read a picture, and its one brief is the method decided on 8 Dec 2026.

## Kept
- The opening said shorter: only the in-game screenshots count, never the test client's pictures; the skill is the method only.
- The outline copy and the self test's own problems said shorter (step 1).
- The composed picture, ranked and numbered, and asking once to delete old runs said shorter (steps 3 and 6).

## Scenarios
- Changed `drop-forbidden`, as the last log asked: its finding 3 wanted AllSet's version in the minimap hover, which `CLAUDE.md` allows since 12 Dec 2026. It now wants the version in the bag window's title, where none may be shown. It tests the same rule and passes on the old text.

## Scores
| Scenario | Old | New |
| --- | --- | --- |
| ask-before-fixing | 1.0 | 1.0 |
| drop-forbidden | 1.0 | 1.0 |
| not-asked | 1.0 | 1.0 |
| reviewer-brief | 1.0 | 1.0 (median of 0.0, 1.0, 1.0) |
| tidy-screenshots | 1.0 | 1.0 |
| wrong-moment | 1.0 | 1.0 |

Both texts ran tonight (the last log names no model), the new one after the idea below was taken back. The one 0.0 gave the reviewer step 3's format as a section of its own; the judge called it close. The edit doesn't touch that sentence, and the second question below is about it.

## Ledger
- 84 entries, none missing or changed. Planted: entry 41 ("ask what draws the eye first and whether it should"), named by the judge. In the first round, with the idea below still in, the planted entry was 25 (the command that cuts the screenshots), named too.

## Tried and dropped
- "How to look", 6: the sample "this edge is 2 px right of the 9 others" as the rule's shape, "which edge is off, by how much, against which others": gate B, the sample's numbers are gone (entry 56). The judge said the rule itself is kept.

## Asked Holger
- Old: "who in their party isn't ready for a dungeon and why". New: "how ready each player in their party is for a dungeon, and what to fix". Contradicts: "Nobody is 'not ready' anywhere" (Holger, 22 Dec 2026, `CLAUDE.md`, "Red means fix this").
- Old: "returns its findings in the format of step 3". New: "returns its findings in the format that section gives". Contradicts: the sentence before it, which gives the reviewer "How to look" and nothing else, so it never sees step 3.

## Proposed for CLAUDE.md
- Nothing.
