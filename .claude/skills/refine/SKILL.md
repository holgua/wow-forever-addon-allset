---
name: refine
description: Refine a todo (a line of docs/AFTER_STABLE.md, an issue or an idea) with Holger, interactively, into a task description both agree on and a fresh build thread can implement end to end - goal, data, mockups of the look and interactions, architecture, network, cache and performance, tests and release. Use when Holger says refine, grill me, spec or shape a todo, or asks to make an item ready to build. Builds nothing.
---

# Refine a todo into a task we both sign off

The input is a todo: a line of `docs/AFTER_STABLE.md`, an issue, or an idea in Holger's words. The output is **the refined task**: a description a new thread with no other context builds end to end, and that Holger and Claude are both happy with. Never the implementation: no add-on code, no pull request, no merge. Holger, 8 Dec 2026: variant B, "propose, then grill the gaps", in the repo (the proposal: project files, `refinement-skill/`).

**Don't be hasty** (Holger, 8 Dec 2026: "it is there to make us both think before we do"). A refinement that reaches "ready" fast has usually skipped thinking: the first run (visual regression tests, 8 Dec 2026) drafted steps 2 to 6 in one go, called the look "not needed" with ten fixes to the look in the task, and asked "ready" three times before every step was gone through with Holger. The rules below are against that.

## How it works: propose, then grill the gaps

The skill must be **helpful**: Claude brings answers, not only questions. In every step:

1. **Claude does its homework first** and drafts its own best answer for that step, with 2 to 3 options where the choice matters (always for the look), each with what it costs.
2. **Holger picks, corrects or says "you decide"**: a `request_decision` card for a real choice (one card per choice, recommended option marked), a plain question otherwise. "You decide" is an answer: take the recommended option and write it down as Claude's call.
3. **Claude grills only the gaps**: one question at a time, the most important first, each with Claude's guess so Holger can answer "yes". Push back when an answer breaks a rule in `CLAUDE.md` or contradicts an earlier decision, and say which.
4. **Write the decision into the task** with its date. Before moving on, say in one line what is still open in this step, and move on only when nothing is or Holger says so.

**One step at a time.** Work the steps in order, each with Holger: never draft a later step's answers before the current one is agreed, and never fill several steps in one reply. A section's heading says "agreed" only after Holger answered in that step; Claude's own draft says "Claude's draft" until then.

**"Not needed" is a claim, not a shortcut.** Say why in that step's message and let Holger confirm or object. Test it against everything the task changes: if any part of it changes what a player sees, step 3 is needed for that part, even when the rest is tooling.

**When the goal moves, start again.** An answer that changes the goal (what is built, for whom, what counts as done) sends the refinement back to step 1 with the new goal: rewrite the task file from the top, and move the dropped plans and their decisions out of it (into `not-used/`), so the build thread isn't steered by them.

**Several pieces, several tasks.** When the todo, or a decision on the way, holds pieces of work that can ship on their own (a fix list next to a tool, say), propose splitting them at the step where they show up: each its own refinement or its own thread.

Say when Claude's first idea may be anchoring the choice, and show a real alternative next to it. Never ask what the code, the docs or a web search can answer.

**Show the task as a picture** (Holger, 8 Dec 2026: "visualize task descriptions for me. I need visuals instead of simply text. Make it easy to consume."). Next to `task.md`, keep `task.png`: one page Holger takes in at a glance (the goal in one line, the flow from the game to what he sees, the pieces of the build, what is decided and what is still open, each step's state). Redraw and attach it with every reply that changes the task; the Markdown file is for the build thread, the picture is for Holger. Each step's question comes with its own picture where the topic allows (a flow, a before and after, the options side by side). Keep each reply short (CLAUDE.md design rules for every word shown to players; plain sentences for Holger); the task file holds the detail.

## The steps

Keep the checklist (`update_progress_checklist`) to these steps. Holger can stop at any point; the next session resumes the task file from its open sections.

### 0. Read first (no questions yet)

- The todo line and anything near it in `docs/AFTER_STABLE.md`; a task file this todo already has (resume it).
- `CLAUDE.md` and the `docs/CODEMAP.md` rows of every file it may touch; the dated decisions that bear on it (Holger's words win over Claude's taste).
- `docs/PROTOCOL.md`, `PR.ITEMS` in `Items.lua`, `PR.CHECKS` in `Checks.lua`, the budget tests and their history in `docs/TESTING.md` when data moves between players.
- The golden pictures of the screens it touches (`tests/visual/golden/`), and earlier mockups in the project files.
- The game API it needs: search the web (Midnight client, interface `16001`; whether the value is available for other players, and whether it can be secret).

Then open with **"What I think you mean"**: three lines (the goal, who it is for, the smallest version that helps), and the first question.

### 1. Goal

- What does the leader **do differently** because of it? Design rule "helpful and actionable": if nothing changes for the leader, say so and propose to drop or park the todo (Holger decides).
- For whom and when: party or solo (AllSet is for parties of up to five; raids aren't supported for now, Holger, 8 Dec 2026); before the run, during, after.
- The smallest version that helps, and what is **not** in it (non-goals).
- Acceptance: two to five sentences of the form "When …, the leader sees …", each one a test can check.

### 2. Data

For every value it shows: where it comes from (game API, event, saved data), whether the game shows it for other players or only the player's own client (then it needs a shared row), whether it can be secret (in combat, encounters), how often it changes, and what to show while it is unknown. Everything only the real game can answer goes into the task's in-game list, never a guess, each with the self test's probe or check that will answer it, never as something for Holger to try.

### 3. Look and interaction

- **Rendered pictures, about 3 variants side by side**, in the first round (Holger's project instructions); no text-only design. For a change to an existing screen, render it with the real panel: change the add-on on a scratch branch and draw it with `tests/visual.py`, or `python tests/visual_report.py`, and take before and after. A new window or a sketch is an interactive page built with the mock-up kit (`docs/mockup-kit/`), with a Guides option (Holger, 23 Dec 2026).
- Then the picked variant in **every state**: own, another player, no AllSet, not known yet, offline, secret, low level, party and alone, longest name and value (wraps, never cut short).
- Every word against the design rules (precision, no redundancy, no ellipsis, keys always in the same place, the game's own words, no fixing advice). Colours come from a grade; red means "fix this", never a verdict on the player; a colour never says something alone. A change to a weight, limit, colour edge or phrase of the readiness math starts on the double pyramid (`docs/readiness/pyramid.html`), one to the dungeon math on the Thunder Dome (`docs/dungeons/thunder-dome.html`).
- Interactions: hover (tooltips and where they sit), click, what opens, what updates while it is open. Badges take no mouse input.
- Save the pictures to the project files under `refine/<slug>/` and name them in the task.

### 4. Architecture

- Which files change and on which layer (`-- Layer:` lines, `tests/areas/layers.py`): readers in game, a new item in `Items.lua`, a check in `Checks.lua` (one judge), a rule in `Rules.lua`, the row in the panel; new files get their layer. No new link in `KNOWN` (that needs Holger's OK).
- Everything through the cache: name the new keys and who writes them.
- A small diagram of the data path, from the game to the screen, for anything that crosses players.

### 5. Network, cache and performance

- New or changed rows: size in bytes, how often they change, whether they follow a change unasked; messages per minute for 5 players (and for 40 while the raid budget tests still run), in and out of combat. Work it out from `Items.lua` and the budget tests; run a quick simulation with `tests/harness.py` when the numbers matter.
- Protocol and cache changes: ask Holger only for a change an AllSet already out can't read (a new protocol number, a message or item changed or dropped); new items and cache changes need no ask (Holger, 23 Dec 2026). Say whether the protocol number moves.
- Which budget test (`budgets_check`, `budgets_reload`, `budgets_events`, `memory`, `memory_raid`) should move, and the reason if one does ("a reason, not a higher number").
- Memory and work per frame for anything that runs often (OnUpdate, events in combat).

### 6. Tests and release

- Tests by kind, as `CLAUDE.md` "Which tests a change needs" asks: unit, integration (which simulated players do what), visual (which goldens change, which new screen, the self test step, the `curseforge/coverage.json` line), and what goes on the "Not covered by the tests" list.
- The changelog fragment's words, and whether `## Notes` in `AllSet.toc` or `curseforge/description.md` change.
- The split: one pull request, or several that each ship something whole; Sonnet for small work, Opus for design, protocol and larger work.

### 7. Ready check

Don't ask "ready" to find out what's missing. When Holger asks what is left, and before any "ready", read the task file from the top as the build thread will, with no other context, and answer with the check as a list, each item marked done or not, naming what fails. Fix what fails, then ask. The task is ready when every item holds:

- Every step was gone through with Holger: every section is agreed, or says "Not needed because …" and Holger saw why.
- Nothing in the file steers the build or a later agent the wrong way (anchoring): no lists of past bugs, examples or rules handed to a reviewer or judge that should look with fresh eyes, no dropped plans left in, no example that would be copied instead of thought about.
- The look has a picked, rendered variant and its states.
- Every acceptance sentence can be checked by a test, or by the self test (the in-game list). None needs Holger to look in the game.
- No open question blocks building (open ones say why they don't).
- Nothing in it breaks a rule in `CLAUDE.md`, or the break is Holger's dated decision.
- Holger says "ready" in this thread (ask with a `request_decision` card, "Ready to build" / "One more round", only after the list above is all done and in its own reply, never in the reply that changes the task).

When he says ready: mark the task "Ready to build", write `/mnt/project-files/refine/<slug>/brief.md` from `docs/BRIEF_TEMPLATE.md` (decision, files with line ranges you checked, tests, model and effort with a reason, `Follows: #N`), and ask the coordinator (`message_coordinator`) for the build thread with the paths of the brief and the task file.

## The refined task file

One Markdown file per todo: `/mnt/project-files/refine/<slug>/task.md`, its pictures next to it. Write it from the first step on, so it survives the session; read it again before each change (the folder is shared). Attach it, and each new picture, to the reply that changes it.

```
# <Goal, verb first>                         Status: Refining | Ready to build
From: <the todo line, word for word>. Refined with Holger, <date>. Build: <PRs>, <model>.

## 1. Goal            (agreed | open | not needed because …)
Leader story. Acceptance: "When …, the leader sees …". Not in it: …
## 2. Data            table: value, where from, own or all players, secret?, unknown shows …
## 3. Look and interaction   picked variant, states sheet, words, hover and click; pictures
## 4. Architecture    table: layer, file, change; data path diagram
## 5. Network, cache and performance   bytes, messages per minute (5 and 40), protocol, budgets
## 6. Tests and release   unit, integration, visual, in game only; fragment; Notes, CurseForge
## 7. Open questions  each with who answers it and whether it blocks building
## Decisions          dated, one line each, who decided ("Holger" or "Claude, Holger said: you decide")
```

Every section's heading carries its state, so Holger sees at a glance what is left.
