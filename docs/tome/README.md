# The Tome of Formulae

All of AllSet's math in one book (Holger, 25 Dec 2026): the spec the add-on takes its numbers from. Private, for him alone: https://claude.ai/artifact/6xk84XPtwmuiURcCGgdRdb

| File | What it holds |
| --- | --- |
| `numbers.json` | every number once: `player` (the readiness math) and `party` (a party against a dungeon). `python scripts/tome.py` writes `player` into `ReadinessSpec.lua`, `python scripts/dungeons.py` writes `party` into `DungeonData.lua`, all but `party.runs`: how many runs a dungeon takes is worked out before a release (`python scripts/climb.py runs`), and the game gets only the result |
| `player.js`, `party.js` | the formulas, one per part of the math; they touch no page element, so the tests run the same text in node against the add-on's Lua |
| `formulas.json` | every formula once as it is written, in the order they build on each other: the chapter "All formulas" shows them, and the headline of every other chapter with math comes from here (`B.formula('Pace')`; "When a value turns red" has a table instead). In a text `[Name]` is another formula or a value that is read, `{player.runMinutes}` a number of `numbers.json`, `'tank'` a word; a list of `[text, when it holds]` is cases, the last one without a condition; `inputs` has every value that is read |
| `formulas.js` | reads these texts and draws them: fractions, sums, cases, the points of a curve |
| `player-view.js`, `party-view.js` | what more than one chapter shows: the example player and party, a signal's box, the Impact bars, the explanations |
| `sets.js` | for every number its name, its slider and its note: "Every number" and "The numbers behind it" read it; `FIXED` has the few without a slider |
| `origins.json` | what each number rests on, for the chapter "How sure each number is": entries of numbers that came about together, each with one mark (`measured`; `worked` out, an assumption is in it; `estimate`, a fact could replace it; `choice`, there is nothing to measure), the reason, its sources, the day of Holger's decision, `when` (it decides from when something counts, not how much) and `is`, a short print of the mark and the values. The reasons give the evidence, not the number |
| `questions.json` | what nobody has settled yet, for the chapter "Open questions", and the only list of it: `chapter` (the one it would change), `needs` (`draft`: enough is known for one; `facts`: somebody has to find something out first; `later`: put aside, or nobody knows how), `from` (`you` is Holger, `janitor` the tome janitor, `work` whoever wrote the book) and `date`, then `asks`, `now` and `then`, `links` when there is more to see, and `notes` for whoever writes the draft (not in the book). Numbers in it are from that day; `{player.runMinutes}` is the number as it is now. A question goes from the file in the pull request that answers it, or when Holger drops it |
| `contents.json` | the parts and the order of the chapters |
| `chapters/<name>.html` | one chapter: its style, its markup, its script |
| `book.html`, `book.css`, `book.js`, `open.js`, `tips.js` | the shell: the bar, the contents, which chapter is open, what is kept between visits, the one tooltip |
| `look.css` | the book's look (Holger, 26 Dec 2026): parchment, the titles in the website's font, the game's bars, buttons, sliders, hover and slots, with the mock-up kit's colors. It comes after `book.css` and wins over a chapter's own style; a chapter uses the names of the colors (`var(--pow)`), never a color of its own where one of them fits. A test reads every text's contrast. The testers' page doesn't have it: it keeps the plain look |
| `checks.json` | what is written by hand for the checks and approved by Holger: the examples, the laws with their exceptions, the chain (what each chapter takes and gives), the fixed set of players and parties. `values` is the home of the words: each value's name, range, unit, chapter (`from`) and meaning (`is`), which the chapter Words and units shows. The chapter The whole math on one page draws its boxes, values and lines from `values` and `chain`; only the place of a box is typed there, so a new chapter with math needs one |
| `checks.js` | asks the formulas for the checks: it isn't in the page, and it works nothing of the math out itself. `written` works out what `formulas.json` says, on its own, to compare it with `player.js` and `party.js`; `EDGES` has the questions chance rarely asks, every value on the limit where its formula turns |
| `results.json` | what the edition gives for the fixed set and every dungeon, with an entry for each edition and each time a result moved: the chapter Editions shows them. `decision` is Holger's yes in his words, only on what starts an edition. Written by `python scripts/tome_draft.py keep`, never by hand |
| `draft.html` | the first page of a draft, put before the book by `python scripts/tome_draft.py page` |
| `tester.html`, `tester.js` | the testers' page: chapter 1 alone with an introduction, public (https://claude.ai/artifact/GqigSVdGKahmccfHrJ2Vkj), so nothing about dungeons is in it. The version it names is typed: change it when a change to chapter 1 ships |

`python scripts/tome.py page` builds both pages into `_tome/` (open those, not the source); `sha256` and `sha256 tester` print their checksums, which the code janitor compares with the published ones every night. The dungeons and bosses come from `docs/dungeons/`.

## A chapter

`chapter({title, question, formula, words, uses, open})`. `formula()` and `words()` give the two lines beside the title and take every number of the math from `B.get('player.split.power')`; `uses` names the groups of `sets.js` behind the chapter; `open()` draws it and gives back `tip(name, which, element, x)`, the text for every `data-t="name:which"`, and `resize` when it needs one. `B.player` is the example player with Part 1's math, `party` the example party with Part 2's; both stay as they are from chapter to chapter. The example player is one of the five, the tank when the book opens (`party.sit(seat)`, -1 for none): their level and role are the same in both parts and their Power is the one Part 1 works out, so a chapter reads a member through `party.seats()` or `party.seen(m)` and moves a level or role with `party.setSeat(m, key, value)`, never in `S.ms` itself. `begin()` brings both back as the book opens. `B.set(path, value)` moves a number, only on this screen. Only the open chapter is in the page, so its ids and styles can't meet another's.

An idea for a chapter or a change is a question in `questions.json` until its draft is written.

## A change

The skill `.claude/skills/tome/SKILL.md` has the steps, from an idea to an edition. In short:

1. The number in `numbers.json`, or the formula in `player.js` or `party.js` and as it is written in `formulas.json` (`tests/areas/tome_checks.py` fails while the two give different answers), the sentence that says it, and its examples and laws in `checks.json`. A new number needs its mark in `origins.json`, a changed one a second look at mark and reason: `tests/areas/tome_book.py` fails until both are done and names the new print. A number of the math is never typed into a sentence (`tests/areas/tome_book.py` has the list of the others with their reasons).
2. `python tests/run_tests.py tome_checks tome_book`, the blind rebuild of a new or changed chapter, then the draft (`python scripts/tome_draft.py page "<name>"`), private, and Holger's OK.
3. `python scripts/tome.py` and `python scripts/dungeons.py`, the add-on's code, `python scripts/tome_draft.py keep --edition "<why>" "<his yes, in his words>"`; `python tests/run_tests.py power_pace thunder_dome measured climb` compares the add-on and the public pages with the book.
4. One pull request; after the merge the artifacts in the same thread, their checksums compared at once.

A corrected fact about a dungeon that moves a result needs `python scripts/tome_draft.py keep "<why>"` in the same pull request: the edition stays.

Every night the tome janitor (`.claude/skills/tome-janitor/SKILL.md`, `scripts/tome_janitor.py`) looks at one chapter that changed. What it makes simpler gives exactly the same results; a result only moves with Holger's yes.
