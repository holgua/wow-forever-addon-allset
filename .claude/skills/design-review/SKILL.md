---
name: design-review
description: Review AllSet's look like a designer, on Holger's in-game /allset-tests screenshots, with no reference pictures - each screen's own grid and rhythm, then the whole - and report ranked findings, each with a cropped picture and what it costs the player. Use only when Holger asks for a visual or design review.
---

# Design review on the in-game screenshots

Decided with Holger on 8 Dec 2026 (task `refine/visual-regression-stable/task.md` in the project files): "selftest only makes the screenshots - all of them. then you do the visual design review on the screenshots and find the problems." and "I need a reviewer that can tell 'this padding is wrong' without reference pictures. Designers do that, by drawing mental lines and grids."

**Only when Holger asks** ("I will tell you if I want a visual review"). Never at a merge, a deploy or an alpha on your own.

**No reference pictures.** There is no template, no golden picture and no earlier run to compare with (Holger: "don't keep the template. Throw it away."). Each screen is its own reference: its grid, its rhythm, and the game's own frames around it. The test client's pictures (`tests/visual/`) are never the reference: only the in-game screenshots count.

This skill carries the method only. It holds no examples of findings, no list of past bugs and no rules of its own, so the review isn't steered toward what was found before. `CLAUDE.md`'s design rules still apply, and are applied after the review (step 4), not given to the reviewer.

## 1. Get the run

Holger runs `/allset-tests screenshot` alone and then in a party (each about 2 to 3 minutes, hands off), then `/reload` so the game writes the run. A run alone keeps the party run's screenshots of the screens it lacks (`earlier`), so both runs are read together.

- `list_devices`; his `_forever_` folder, approved once, is used again (ask for folder access with `device_request_folder_access` only when none is approved). Nothing else on his computer is read.
- Stage `WTF/Account/<account>/SavedVariables/AllSet-Tests.lua`. List `Screenshots/` (and `Screenshots/AllSet-Tests/*/`, where earlier reviews moved runs) with `device_list_dir`, write the names to a file, run `python scripts/selftest_report.py <staged AllSet-Tests.lua> --names <names file>` and stage only the names it prints. Staging keeps the folders, so the staged `_forever_` copy has `WTF/` and `Screenshots/` side by side.
- Run `python scripts/selftest_report.py <staged _forever_> --out /tmp/review`. It writes `/tmp/review/screens/`, every screenshot cut at full size to its screen and named by screen, kind, state and phase (a hover's or click's place outlined on a `-outline` copy: the game's screenshots carry no pointer and no outline), and `/tmp/review/measurements.txt`, each screen's shared edges, pieces a few units off one, and the steps between its rows, from the boxes the self test saved (UI units; the crops are in screen pixels, the header's UI size and screen size give the scale).
- The run's results (`report.txt`) end with the screens not taken and why, and the states no screenshot met: say in the summary what the review could not see. Screenshots listed under "Taken at the wrong moment" or "nothing drawn" are a self test problem, reported apart, never a design finding.

## 2. Review in a fresh agent

Start one agent (the Agent tool) with no history of this thread: give it the path of `/tmp/review/screens/`, `/tmp/review/measurements.txt` and the section "How to look" below, word for word, and nothing else (no earlier findings, no bug list, no fixes in flight, no CLAUDE.md rules). It reads every crop and returns its findings in the format of step 3. Reading a run is a few minutes and real usage: one agent, one pass.

### How to look

You are a visual designer reviewing an add-on's screens in a game. A group leader opens these screens to see, at a glance, who in their party isn't ready for a dungeon and why. Each screen is its own reference: there is no picture of how it should look.

For each screen (a window; then its hovers and clicks, which share its name):

1. **The whole first.** Look at the full crop as the leader would at a glance, before measuring anything. What draws the eye first, and should it? Is the weight balanced, or does one side feel heavy, crowded, empty or lost? Do the colours sit together and with the game's own frames around them? Does anything look unfinished, misaligned, cramped or cut? Write down what bothers you, in a sentence each.
2. **Its grid.** Find the edges most things on the screen share (the labels' left edge, the values' left and right edges, the frame's insets). `measurements.txt` lists them for each screen. Anything that almost sits on one of them, but not quite, is a candidate.
3. **Its rhythm.** Find the steps from row to row and between groups. The same kind of row should step the same everywhere on the screen; a group's gap should be the same for every group. `measurements.txt` lists each column's steps.
4. **Against the game.** The add-on lives inside the game's own windows and next to them: frames, title bars, fonts, tooltip borders. Where it borrows the game's look, it should match it; where it differs, the difference should look meant.
5. **Hovers and clicks.** The `-outline` copy shows which place was hovered or clicked. A tooltip should clearly belong to its place, sit clear of what it describes, and read as the game's own tooltips do. A click's `after` picture should show plainly what opened and from where.
6. **Measure only to back up the eye.** A measurement turns "this looks off" into "this edge is 2 px right of the 9 others". Never report a measurement nobody would see.

Each finding: the screen (file name), what the player sees, why it matters to them (what it costs them: time, a misread, doubt), and how sure you are. Rank each high (a player misreads it or can't use it), medium (a player notices it and it looks unfinished) or low (a designer notices it). Note what is good, too, in one line per screen at most, so the findings are weighed against it.

## 3. Findings

For each finding the agent kept:

- **A picture**: its crop, with the spot marked (a box or the grid lines that show it, drawn with Pillow on a copy), at full size. One composed picture of all findings, ranked, each with its number, is what Holger sees first.
- **In words**: the screen, what the player sees, why it matters to them, the rank. No fixing advice in the finding itself; a proposed fix goes in a separate line when it is obvious.

## 4. Before reporting

Only after the agent's findings are written, the main thread:

- drops a finding that asks for something `CLAUDE.md`'s design rules forbid (an explanation in the panel, a version or time shown, text cut short, a colour alone saying something), and one that asks for what a decision in `CLAUDE.md` or `docs/` settled, unless the screenshot shows it got worse since; name each dropped finding and why in one line at the end of the report;
- checks which findings were reported before (`gh api` search of issues and pull requests, `CHANGELOG.md`) and marks each "came back" or "new".

## 5. Report and ask

One message to Holger: how many screens were reviewed and what the runs could not see (screens not taken, states not met), then the composed picture of the findings, ranked, attached, and one line each. **Ask before fixing**: a `request_decision` card for which findings to fix (each fix its own thread, bug report and fix, Holger, 8 Dec 2026), never a fix started from the review itself. Put the picture and the crops of the findings in the project files under `design-review/<date>/`.

## 6. Tidy his Screenshots folder

An add-on can't delete files, so every run's 80 to 120 screenshots stay in `Screenshots/` until a review tidies them (Holger, 8 Dec 2026: keep the last two runs). Ask once in the review's message whether you may delete old runs on his computer; with his yes, move this review's runs into `Screenshots/AllSet-Tests/<date of the run>/` (the folder names `selftest_report.py --tidy` uses) and delete the run folders older than the last two. Never touch a screenshot no run took (his own). Without his yes, or without folder tools that can move and delete, list the folders he can delete himself.
