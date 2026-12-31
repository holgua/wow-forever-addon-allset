---
name: tome-janitor
description: The nightly tome janitor - unattended, one chapter of the Tome of Formulae (AllSet's math) per night, checks by calculation that it is right, holds everywhere, can't be said simpler, needs each of its numbers, says each idea once and says what the add-on's code does; merges what is simpler with exactly the same results, asks Holger with old and new side by side when a result would move. Use when a scheduled task or Holger says to run the tome janitor.
---

# The tome janitor

Unattended, one chapter a night on Opus (Holger, 25 Dec 2026: "make sure that the math is entirely clean and elegant and in itself correct throughout the whole tome"; the plan he said yes to: https://claude.ai/artifact/NqADAJP8nfwjvHUqXzeNym). Its folder is `/mnt/project-files/tome-janitor` (`$T` below): `findings.json`, `seen.json` and `log.md`. Its calculations are `scripts/tome_janitor.py`. How the tome is built and changed: `docs/tome/README.md` and the skill `.claude/skills/tome/SKILL.md`.

## Rules that never bend

- **A calculation decides, never an opinion.** "Looks nicer" is no reason. A change needs a proven mistake, a sentence the code proves wrong or another one repeats, or a number, a special case or a function less.
- **No result moves without Holger's yes.** `same` says "All the same" before anything is merged; a difference in the last digit shown is a moved result.
- **What he approved stays.** An example, a law, an exception or a result in `checks.json` and `results.json` is never changed, loosened or added to get a change through. In `checks.js` only what names something the change renamed.
- **What he decided is no mistake.** A dated decision (in `CLAUDE.md`, the chapter, `results.json`, `docs/tome/`), a weight (gear 60%, a tank 1.5) or a color's own scale is a choice no calculation proves wrong. It becomes a question only with a result that surprises.
- **Only this chapter's math**: no new chapter, no new idea, no dungeon fact, no look of the page, nothing of a chapter somebody is writing.
- **At most one question a night, one pull request a night.** He is never asked to play, to test or for a login.
- **Quiet and bounded**: a run waits for no answer and ends within 2 hours. One that can't go on leaves `main` as it was and says why.

## 1. Tonight's chapter

Skip, with why in the final message, when seven-day use is over 75% (`CLAUDE.md`, "Pace by the plan's limit"). Then, on the branch your session names (or `claude/tome-janitor-<date>`):

```
T=/mnt/project-files/tome-janitor
git fetch -q origin main && git checkout -q -B <branch> origin/main && pip install -q lupa pillow==13.0.0
python scripts/tome_janitor.py next $T <your exact model id>
```

It prints `skip: <why>` (somebody else's open pull request is at the math, or no chapter changed), or the chapter, why, and its findings. It also lists every question that waits (`asked`): look for his answer on `/mnt/project-files/needs-holger/list.md` (its cleared entries too) and note it, `yes` with his words or `dropped`, then run `next` again.

- **"Holger said yes"**: build that finding (step 4), nothing else tonight.
- **"an open finding"**: the chapter's findings, then the six questions if `$T/seen.json` doesn't have the chapter.
- **"its code in the add-on changed"**: only the sixth question.
- **Anything else**: the six questions.

## 2. The six questions

Read the chapter (`docs/tome/chapters/<chapter>.html`), its part's formulas (`player.js` or `party.js`), its sentences and its entries in `checks.json`; in `$T/log.md` what was tried on it before. What was dropped there comes back only when what dropped it no longer holds.

| Question | How it is answered |
| --- | --- |
| **Is it right?** | `question <chapter>` into an empty folder. A fresh subagent gets only that file, without a hint or your view: work out the formula that fits the question best, write `answer.js` beside the file, and say for each step whether it follows from the facts or is a choice. `question <chapter> <answer.js>` shows where the two differ. For each difference work one case out on paper: a **mistake** (the book contradicts the game, a fact or itself), a **choice** (the chapter says it, or he decided it), or the subagent's error |
| **Does it hold everywhere?** | `look <chapter>`, first part: one step of each input. A jump bigger than its neighbours, a result that goes the wrong way ("up n times and down m"), an extreme that makes no sense, a unit that doesn't fit |
| **Is there a simpler way?** | A table that is a formula, a special case that never decides anything, two curves that are one, a rounding that changes nothing |
| **Does each number earn its place?** | `look`, second part: 10% on each number. One that moves nothing, or follows from another, goes or gets its reason |
| **Is one idea said once?** | `look`, third part (numbers typed into the formulas), and its last two: what the chapter says or draws that stands somewhere else too. It finds alike words only, so also read for the same idea in other words. A sentence stays in the chapter its value comes from (`from` in `checks.json`) and goes from the others, or becomes a link there, unless a reader or the blind rebuild needs it: then the log says why it stays. A label or a hover that names the same thing is no repeat. A drawing less is his to decide (`moves`) |
| **Is it what the code does?** | Each sentence, formula card and picture of the chapter that says what AllSet does, beside the line of the add-on's Lua that does it. Read the code first, then the sentence; work an example out with both. The tests compare the formulas from values already read, so also follow how the add-on gets the value from the game (which items count, from which level, what is rounded, what isn't known): only the chapter `measured` has a test for that. A difference is a mistake of the sentence (`same`) or of the code (`moves`); which one, a dated decision says, never your guess: without one it is his question. |

A find is checked twice, the second time another way (by hand, or other cases), before it is written down:

- **No result moves** (`same`): `add $T <chapter> same "<what, with its numbers>"`.
- **A result would move** (`moves`): a question in `docs/tome/questions.json`, the only list of open questions (`docs/tome/README.md` has its fields; `from` is `janitor`, and Holger reads it in the chapter Open questions, so plain words). Does an entry there ask it already, his or yours, add to that one or leave it. Then `add $T <chapter> moves <the question's id>`: `$T` keeps only its state. A new or changed question goes into tonight's pull request, even alone.

## 3. Simpler, the same results

Try each `same` finding, one local commit each:

1. The change in `numbers.json` and the formulas, and only the sentences it makes untrue; or the sentence that is wrong or repeated. Everything that names a number that went: `sets.js`, the views, `checks.js`, `scripts/`, the add-on's Lua.
2. `python scripts/tome_janitor.py same` must say **"All the same"** and **"simpler"**: the fixed set, every dungeon, thousands of random players, parties and questions. When only sentences changed, "All the same" is enough.
3. When a formula or a sentence changed: the blind rebuild of the tome skill's step 3 for that chapter.
4. `python scripts/tome.py`, `python scripts/dungeons.py`, then `python tests/run_tests.py tome_checks tome_book power_pace thunder_dome measured climb dungeon_data`: the add-on and the pages still give the same. `git diff origin/main -- docs/tome/results.json` is empty.

What fails is taken back and noted as `dropped` with the check that dropped it. A find that turns out to move a result becomes `moves`.

## 4. Another result

**Ask** the find that matters most to a player (`moves`, while fewer than three questions wait): the tome skill's steps 2 to 4, on a branch of its own that is never merged from here. The draft's page shows old and new side by side and what moves; its open question is the one from `questions.json`, with your recommendation. Then an entry on `/mnt/project-files/needs-holger/list.md` by the rules of the `README.md` beside it, with the draft's link, as a question he can answer in a word, and `note $T <id> asked "<the draft's link, the branch>"`. Finds that one change answers go into one question. Push the branch without a pull request, so the draft can be built.

**Build** only what he said yes to: the tome skill's steps 5 and 6 (`keep --edition` with his own words). A yes that reaches this run's thread is noted at once (`yes`) and built there, from the newest `origin/main`; otherwise the next night builds it. His no: `dropped`, with his words. Yes or no, the question goes from `questions.json` (with the build, or in the next pull request), and the entry from his list.

## 5. The pull request

Only when step 3, a yes or a question (step 2) left a change; otherwise no branch, no pull request. For questions alone `python tests/run_tests.py tome_book` is the whole test, and `same` isn't needed.

- Step 3's tests are the run here; every test runs on GitHub once the pull request is ready. Title "Tome janitor, <chapter>: <what is simpler>", opened as a draft, label `janitor`, and `no-tests-needed` when no test changed, then marked ready for review (as the code janitor's step 5). The body, in the template's headings: what `same` printed, before and after; what was tried and dropped.
- Did a file of the add-on change, add `changes/<pull request>-tome-janitor.md`: `- **Code janitor: the math.** No change for players. <what is simpler>.` and `Notes: reread` (the heading keeps it out of the game's changelog). A yes of his that players notice gets a line in their words.
- CI and the merge as the code janitor's step 7 (`.claude/skills/code-janitor/SKILL.md`). New commits on `main` that touch `docs/tome/`, `docs/dungeons/` or the add-on's math: `same` again after merging them in.
- After the merge the published pages whose checksum changed, at once (the tome skill's step 6).

## 6. Remember

- `note $T <id> done|dropped "<why>"` for each finding worked on, and for one whose question `next` says is answered; `seen $T <chapter> <model id> <the Lua files compared for the sixth question>` from the merged `main` once the six questions are answered: a change to one of these files brings the chapter back. A pull request left open: its finding stays `open` with the link.
- One entry in `$T/log.md`: the date, start and end, the chapter and why, the model; each of the six questions with what was found, or "nothing"; the sentences with nothing to compare them with, and the repeats that stay, with why; what was tried and dropped, and by which check; the pull request; the question asked.

## The final message

Nothing changed and nothing asked: only the log's entry, and "Quiet." as the run's last word. Otherwise at most 80 words, in plain words: the chapter, what is simpler now with the pull request's link, "no result moved", the question that waits with its link, and what couldn't be done.

## Scheduling

One scheduled task every 3 days (since 29 Dec 2026, days 2, 5, 8 ... of the month; each "night" above is a run) at 04:00 Holger's time (Europe/Berlin), after the code janitor, with this repository: "Run the tome janitor skill."

## Changing this skill

It lives in the repo: change it in a pull request, with `scripts/tome_janitor.py`'s tests (`tests/tome_janitor_tests.py`). It never changes itself.
