---
name: tome
description: Change AllSet's math the safe way, through the Tome of Formulae - from an idea or a text of "Copy the changes" to a private draft with old and new side by side, the eight checks, a blind rebuild, Holger's yes, then the build in the add-on and the published book. Use when Holger wants to change, add or try a number, a formula, a law or a chapter of the math (Readiness, Power, Pace, Fit, colors, Impact, score, start levels, experience, runs), pastes "Tome changes", or a check of the tome fails.
---

# Change the Tome of Formulae

The tome is the spec of all of AllSet's math (`docs/tome/README.md` has its files). Every change starts here, then goes into the add-on. Holger decides about the math, the checks decide whether it is consistent.

## Which size is it?

| Size | Example | What it needs |
| --- | --- | --- |
| **A corrected fact** | a boss's level or health was wrong, a source counted better | The fact in `docs/dungeons/`, then `keep "<why>"`: same edition, one more entry. A draft only when a start level moves by more than one or Holger asked to see it |
| **A better number or formula** | tanks count more, a new curve, another weight | A draft, Holger's yes, then the next edition |
| **A new chapter** | part of the math that no chapter answers yet | The same, with its examples, its laws, its place in the chain and a blind rebuild |

When in doubt take the larger one.

## 1. The idea

Say back in one or two sentences what is to change and which chapter answers it. `docs/tome/questions.json`, the chapter Open questions, may have it already, with what is known; an idea that waits goes in there, and into no other list. With "Copy the changes" (`Tome changes: {...}`) save the text to a file and run `python scripts/tome_draft.py apply <file>`. Look for what the idea touches elsewhere: `docs/tome/checks.json`, `chain`, names what every chapter takes and gives.

## 2. The draft

On a branch of its own, in the tome only, no add-on code yet:

1. The number in `numbers.json`, the formula in `player.js` or `party.js` and as it is written in `formulas.json`, the sentence in the chapter that says it. A number of the math is never typed into a sentence.
2. In `checks.json`, by hand: three examples or more for a new chapter, one for a new rule, worked out **from the chapter's words, on paper, before running the formula**. Never copy a result from the formula into `out`: such an example checks nothing. A new law where something must always hold, an exception with `when` and `why` where it doesn't. A new value goes into `values` and `chain`.
3. A new kind of input or law also needs its lines in `checks.js` (`ask`, `LAWS`, `CASES`, `results`). It asks the book's functions and works nothing of the math out itself.
4. `python tests/run_tests.py tome_checks tome_book`. Read every FAIL:
   - **an example gives something else**: the change moved it on purpose, or the formula is wrong. Work it out by hand again. Its old result changes only with Holger's yes, and the draft's page shows it to him.
   - **a law breaks**: the change contradicts something said before. Show him, never add an exception on your own.
   - **a result moved without an entry**: right for a draft; it ends with step 5.
   - **a number or a formula can be broken unnoticed**: add the example, player or reading that notices it. `NO_MATH` and `SAME` in the test are only for what can't change any result, with the reason.
   - **a written formula**: `formulas.json` and the math give different answers, or a formula there can be broken unnoticed. Bring the two in step; an edge nobody asks goes into `EDGES` in `checks.js`.
   - **the chain**: a chapter uses what it doesn't say, or a value has two homes.

## 3. The blind rebuild

For every new or changed chapter, before Holger sees it:

1. `python scripts/tome_draft.py blind <chapter> > <empty folder>/brief.md`
2. One fresh subagent per chapter. Its prompt names that file as the only one it may open, asks for `answer.js` beside it, and for every place where the words were not enough. Give it no hint and not your view.
3. `python scripts/tome_draft.py blind <chapter> <folder>/answer.js` compares 200 questions.
4. Every difference has one of three causes. The words leave something open: add the sentence. The question is unclear: fix `NAMES` or `CASES`, then a **new** subagent. The formula isn't what the words say: that is a mistake in the math, show Holger both.

The chapter All formulas needs none: `tome_checks` works out what it says on every run.

An answer repaired by hand never counts; repairing it only shows which sentences are missing.

## 4. The page and his yes

1. A short notes file: the lead on the first line, then `# Heading` and lines; lines of `| a | b |` under a heading are a table, its head first. What changes for a player, what surprised you, what the blind rebuild found, the open question if there is one. Plain sentences.
2. `python scripts/tome_draft.py page "<name>" [ref] <notes.txt>` builds `_tome/draft.html`: the draft's page, then the whole book with the new math. Look at it at 1280 and 390 wide.
3. Publish it as a new private artifact, never over the tome's own. A new round goes to the same one.
4. One decision card: approve, change something, or drop it. His yes covers the change, the examples, the laws and the exceptions on that page. Without it nothing is merged.

## 5. The build

1. `python scripts/tome.py` and `python scripts/dungeons.py` write the numbers into the add-on; the add-on's formulas follow by hand (`Costs.lua`, `Grades.lua`, `Checks.lua`, `Wear.lua`, `Readiness.lua`, `DungeonRating.lua`).
2. `python scripts/tome_draft.py keep --edition "<what changed and why, in a sentence>" "<his yes, in his words or the option he picked>"` keeps the results as the next edition. The chapter Editions shows both sentences. Every line the command prints must be on the page Holger said yes to.
3. `python tests/run_tests.py tome_checks tome_book power_pace thunder_dome measured climb`: the add-on, the book and the public pages give the same. Moved starts also need `python scripts/climb.py runs`.
4. The question it answers goes from `questions.json`.
5. One pull request with the tome, the written files, the add-on, the tests and a changelog fragment when players see a difference (CLAUDE.md, "Git and releases", the merge queue).

## 6. After the merge

Update every artifact whose checksum changed, in the same thread, and compare each at once: `python scripts/tome.py sha256` (the tome), `sha256 tester` (the testers' page), `python scripts/climb.py sha256` (the Dungeon Climb). The page builds are in `docs/tome/README.md` and `docs/climb/README.md`. Then tell Holger the edition and what moved, in two sentences, and take the draft's artifact off his list.
