# The Tome of Formulae

All of AllSet's math in one book (Holger, 25 Dec 2026): the spec the add-on takes its numbers from. Private, for him alone: https://claude.ai/artifact/6xk84XPtwmuiURcCGgdRdb

| File | What it holds |
| --- | --- |
| `numbers.json` | every number once: `player` (the readiness math) and `party` (a party against a dungeon). `python scripts/tome.py` writes `player` into `ReadinessSpec.lua`, `python scripts/dungeons.py` writes `party` into `DungeonData.lua` |
| `player.js`, `party.js` | the formulas, one per part of the math; they touch no page element, so the tests run the same text in node against the add-on's Lua |
| `player-view.js`, `party-view.js` | what more than one chapter shows: the example player and party, a signal's box, the Impact bars, the explanations |
| `sets.js` | for every number its name, its slider and its note: "Every number" and "The numbers behind it" read it; `FIXED` has the few without a slider |
| `contents.json` | the parts and the order of the chapters |
| `chapters/<name>.html` | one chapter: its style, its markup, its script |
| `book.html`, `book.css`, `book.js`, `open.js`, `tips.js` | the shell: the bar, the contents, which chapter is open, what is kept between visits, the one tooltip |
| `tester.html`, `tester.js` | the testers' page: chapter 1 alone with an introduction, public (https://claude.ai/artifact/GqigSVdGKahmccfHrJ2Vkj), so nothing about dungeons is in it. The version it names is typed: change it when a change to chapter 1 ships |

`python scripts/tome.py page` builds both pages into `_tome/` (open those, not the source); `sha256` and `sha256 tester` print their checksums, which the code janitor compares with the published ones every night. The dungeons and bosses come from `docs/dungeons/`.

## A chapter

`chapter({title, question, formula, words, uses, open})`. `formula()` and `words()` give the two lines beside the title and take every number of the math from `B.get('player.split.power')`; `uses` names the groups of `sets.js` behind the chapter; `open()` draws it and gives back `tip(name, which, element, x)`, the text for every `data-t="name:which"`, and `resize` when it needs one. `B.player` is the example player with Part 1's math, `party` the example party with Part 2's; both stay as they are from chapter to chapter. `B.set(path, value)` moves a number, only on this screen. Only the open chapter is in the page, so its ids and styles can't meet another's.

A chapter not written yet is `chapter({title, todo, need})`: what it is to show, and what is missing for it.

## A change

1. The number in `numbers.json`, or the formula in `player.js` or `party.js`, and the sentence that says it. A number of the math is never typed into a sentence (`tests/areas/tome_book.py` has the list of the others with their reasons).
2. Build it, show Holger a private preview, wait for his OK.
3. `python scripts/tome.py` and `python scripts/dungeons.py`, then the add-on's code; `python tests/run_tests.py power_pace thunder_dome tome_book` compares the two.
4. One pull request; after the merge the artifacts in the same thread, their checksums compared at once.
