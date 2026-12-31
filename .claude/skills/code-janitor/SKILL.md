---
name: code-janitor
description: The nightly code janitor - unattended, one area of AllSet's add-on or tests per run, cleans it up by the architecture rules in CLAUDE.md, proves with scripts/janitor.py that nothing changed for players and that the code got measurably smaller, quicker or cleaner, then opens a pull request and merges it. Use when a scheduled task or Holger says to run the code janitor (once a night).
---

# The code janitor

Unattended, one Opus run a night (Holger, 7 Dec 2026): each run takes one area of the code base, cleans it up by the rules in `CLAUDE.md` and `docs/CODEMAP.md`, and proves before it keeps anything that **nothing changed for players** and that **something got measurably better**. Then it opens one pull request, writes its log into the changelog and `docs/janitor/`, and merges it by itself (Holger, 7 Dec 2026), through the coordinator's merge queue when there is one. No one reviews it before the merge, so the proof is the review: when in doubt, keep nothing.

## Two kinds of run

The area decides the kind; a run never mixes them:

- **An add-on run** (an area of `.lua` files) changes the add-on. Every recording `compare` makes must stay exactly the same: the tests are the fixed yardstick. Under `tests/` it may change only what names something the run renamed or removed (a `PR.` name, a file name), never a scenario, a wait or a check.
- **A test run** (a tests area) changes no add-on file (`compare` checks the add-on's hash). Its tests may record other things than before (a merged scenario sends other messages), but no check may go or change (its name, numbers included) without the check that still tests the same thing, no test file may go, no add-on function may lose the last test that calls it, and the tests must still catch every planted fault they caught before (`CANARIES` in `scripts/janitor.py`: six small faults across the layers, each run against the whole suite on a copy of the add-on).

## Rules that never bend

- **Nothing changes for players.** Not a message on the wire (bytes, order, time, sender, channel, target), not a byte of the saved variables, not a chat line, not a pixel of a golden picture, not a word in a tooltip, not a threshold, not a timer. `scripts/janitor.py compare` checks every one of those; a run that changes any of them keeps nothing of the idea that caused it. There is no "harmless" exception.
- **Nothing gets worse**: no failing check, no work counter (`COUNT`) up, no Lua memory up and no more Lua work (instructions counted in every simulated player) in any test file beyond half a percent, no luacheck warning, no add-on function that a test called and no longer calls.
- **Something gets better by a margin** (the stop rule, `BETTER` in `scripts/janitor.py`): at least 20 add-on lines of code fewer, or 30 test lines fewer, or 5% less Lua work in the tests (the tests' speed: CPU time on a cloud machine moves by 9 to 14% between identical runs, so it is only shown, and judged only when it is 25% off), or a luacheck warning or an uncalled function gone. Lines of code leave out comments and blank lines, and fewer lines count only when the code's characters fall too, so joining lines into longer ones wins nothing. **Comments are never cut to win lines**; a comment that a change makes untrue is changed to say what is true. Below every margin, the run keeps nothing.
- **Elegant, not just short.** Shorter code that is harder to read is not a cleanup: no clever one-liners, no packing several statements on a line, no renaming to shorter names, no removing a local whose name explains a value. When `/code-review` (step 3) says a change reads worse, drop it.
- **At most 400 changed lines** per run (added plus removed; `docs/CODEMAP.md`, `docs/TESTING.md`, the run's log and fragment not counted; `scripts/janitor.py scope` counts). A bigger idea goes into the run's log under "Too big for one night" for Holger, never in pieces that leave the code half moved.
- **Off limits** (`OFF_LIMITS` in `scripts/janitor.py`; `scope` fails on any of them): `.github/`, `.luacheckrc`, `.pkgmeta`, `AllSet.toc`, `Media/`, `curseforge/`, `CHANGELOG.md`, `Changelog.lua`, `ReadinessSpec.lua` and `docs/tome/` (the spec of all math), `DungeonData.lua`, `AllSet_Bosses/`, `docs/dungeons/` (the central dungeon file) and `docs/climb/`, `tests/visual/` (golden pictures) and `tests/data/`, the recorders the proof stands on (`tests/harness.py`, `tests/mock.lua`, `tests/visual.py`, `tests/visual.lua`, `tests/visual_report.py`, `tests/run_tests.py`, `tests/text_measure.lua`, `tests/game_sizes.json`), the layer guard (`tests/areas/layers.py`), `scripts/` (they run releases and CI, and nothing here measures them), `CLAUDE.md`, `README.md`, `LICENSE`, `SECURITY.md`, `.claude/` and the janitor's own script and test; in `changes/` everything but the run's own fragment, in `docs/janitor/` everything but the run's own log. Also off limits, without a file to name:
  - the wire protocol and the saved file's format (`Messages.lua`'s fields, `Items.lua`'s keys and flags, `PR.SETTINGS`' keys and format number): the code around them may be tidied, their bytes may not change;
  - every number a check compares against (budgets, thresholds, timeouts, seeds) and every check's strictness;
  - new code files, new libraries and new dependencies (a file may be emptied into another of its layer and deleted, never added);
  - every file an open pull request changes, but `docs/CODEMAP.md` and `docs/TESTING.md`, where a run changes only its own files' rows and lines (step 1);
  - a decision with a name and a date (`Holger, 7 Dec 2026` in `CLAUDE.md`, `docs/CODEMAP.md` or a comment): the code that carries it out stays; it may be written shorter, never dropped.
- **The layers only get cleaner.** A file uses another file's `PR.` names only downward (`tests/areas/layers.py`); a cleanup never adds a link the test would refuse, never moves a judgement out of `Checks.lua` (the one judge), never lets display code decide something and never moves code up a layer.
- **One area, one pull request, one run**, never a second commit after the merge.
- **Unattended means quiet and bounded**: no question to Holger during a run. A run that can't go on stops, says why in its final message and leaves `main` as it was. A run ends within 3 hours, whatever state it is in (step 7 says what is left open).

## What you need

- The night's date from the task's prompt; the scheduled task (after midnight) says "the night that began yesterday": `date -u -d yesterday +%F`; no date given: `date +%F` (the date the run started). The run number is 1, or 2 for an extra run Holger starts by hand on the same night.
- The repository at `origin/main` with its whole history (step 1 reads it), on the branch your session names (or `claude/janitor-<date>-run<n>`): `git fetch --unshallow origin main 2>/dev/null || git fetch origin main`, then `git checkout -B <branch> origin/main`. `git status --porcelain` prints nothing.
- `pip install lupa pillow==13.0.0` and luacheck (`sudo apt-get install -y -q lua-check`, as the Tests workflow does). Without them `snapshot` stops with "Can't measure"; install them or stop.

## 1. Tonight's area

```
python scripts/janitor.py next --night <date> --run <n>
```

decides whether tonight has work (Holger, 8 Dec 2026) and prints either `skip: <why>` or the area, its files and `# ` lines saying why each area before it was passed over:

- `skip: N pull requests open (#a, #b)`: pull requests other than the janitor's own wait to merge (drafts don't count). The night is skipped, so a cleanup never races a feature for the merge queue.
- Otherwise it walks the areas (one layer of the add-on, the Details tab's bar, rows and hovers, the other screens, or half of the tests) in rotation order from tonight's (`area --night` prints tonight's alone; an extra run 2 starts at the next night's) and takes the first that changed since its last visit: its newest run log in `docs/janitor/` and that log's `Started from` commit. Commits starting `Code janitor` or `Release ` are no change. An area with no log, a log whose commit git doesn't know, or whose Result is "kept, more left" counts as changed. An area every file of which an open janitor pull request changes is passed over.
- `skip: no area changed`: nothing to clean tonight.

Every night, a skipped one too, compare three pages with their copies on claude.ai, each checksum against the sha256 `list_files` of the claude-artifacts server gives for the artifact's `index.html`:

- the Tome of Formulae (Holger, 25 Dec 2026): `python scripts/tome.py sha256`, artifact `30462ce4-b3d2-4f94-9222-b46b113b815a`
- the Dungeon Climb (Holger, 23 Dec 2026): `python scripts/climb.py sha256` (needs `pip install lupa`), artifact `a60475d3-6e4b-4733-b438-646b6b689f14`
- the testers' page, the tome's first chapter alone: `python scripts/tome.py sha256 tester`, artifact `80467791-be83-4095-a9d8-992b3f4819b0`

When one differs, the final message says so with both checksums; change neither. Without that server, or when it gives no sha256, say that it wasn't compared.

A skip ends the run: no branch, pull request or log.

Then take out every file an open pull request changes (but `docs/CODEMAP.md` and `docs/TESTING.md`; after a skip for open pull requests this is only the janitor's own):

```
gh api 'repos/holgua/wow-forever-addon-allset/pulls?state=open&per_page=100' --jq '.[].number'
gh api 'repos/holgua/wow-forever-addon-allset/pulls/<n>/files?per_page=100' --jq '.[].filename'
```

## 2. The baseline

```
mkdir -p /tmp/janitor && python scripts/janitor.py snapshot /tmp/janitor/before.json --coverage --repeat 2 [--canaries]
```

It runs every test file twice, the slow ones included, records everything players would notice (step 4) and every number the stop rule uses, stops with "Can't measure" when the two runs recorded anything differently (the proof would be noise), then lists the add-on functions no test calls (about 9 minutes in all), and for a test run (`--canaries`) which planted faults the tests catch (3 minutes more; all six on 7 Dec 2026). It must end with `N passed, 0 failed` and `golden pictures match`. Anything else means `main` is red: stop, and say which file fails; a janitor never cleans on top of a failure. Its whole test runs are its proof: it runs the whole suite more often than `CLAUDE.md`'s "at most twice per pull request" (agreed exception: no one waits for a night run).

## 3. Read, then clean

Read first, in this order: `CLAUDE.md` (the layers, the one judge, everything through the cache, the design rules); the `docs/CODEMAP.md` row of every file in the area; every "Tried and dropped" and "Too big for one night" in `docs/janitor/` (`grep -h -A30 -e "## Tried and dropped" -e "## Too big" docs/janitor/2*.md`: a dropped idea stays dropped unless the reason it gives no longer holds, and then the pull request says so); the area's files in full; for the add-on, the tests that cover them (`grep -rln <file or PR. name> tests/`); for tests, the add-on code they test and their entry in `docs/TESTING.md`.

What to look for, in no order:

- **Dead code**: functions in the baseline's `uncovered` list that nothing calls (`grep -rn` the name in the add-on, the tests and `AllSet-Tests/` (`SelfTest.lua`); a function the game calls by name, an event handler, a hook or a slash command is not dead), locals never read, branches no input reaches, guards for something that is always there.
- **Duplicates**: the same helper or the same few lines in two files of one layer, or in two layers where the lower one can own it (moved down, never up); a constant copied instead of read from its one home.
- **Needless indirection**: a wrapper that only calls one function, a table built to be read once, a loop over one item.
- **In the tests** (test runs): a scenario two places build the same way (one helper in that test file), fixed waits `w.run(3.5)` after a check where `w.settle()` is what is meant (never in tests about timing, budgets, memory or `AUTO_GAP`), a `World` built for one check that an earlier `World` of the file already answers, checks that repeat another check word for word. A check is deleted only when another check tests the same thing: write both names into `/tmp/janitor/replaced.json` (`{"deleted check": "check that still tests it"}`).
- **Slow tests** (test runs): the files with the most Lua work in the baseline (`files.<name>.lua_work`, thousands of instructions); work done per check that can be done once per file, simulated players a check doesn't need.

One idea at a time, each its own local commit (`git commit -m "<idea>"`), so any idea can be taken back alone with `git revert`. After each idea, run the area's own test files (`python tests/run_tests.py <names>`, the names from `tests/areas/` or the unit test files; for an add-on file, the area files that test it): red, `git revert` that commit (or `git reset --hard HEAD~1` while it is the last one) and note it for "Tried and dropped" with the reason. Keep `python scripts/janitor.py scope` within the cap.

Then two of Claude Code's own skills over the whole diff (`git diff origin/main...HEAD`): `/simplify`, taking only what keeps every rule above, and `/code-review medium --include-nits`, for a bug the tests wouldn't see (an `or` turned into an `and`, a `nil` now possible, an order of events changed) and for code that reads worse than before. Fix what it finds or revert that idea.

Then bring the docs in step: the `docs/CODEMAP.md` row of every file whose rules or names changed (one row says one file's job; keep it true, don't add history), `docs/TESTING.md` when a test file's coverage moved.

## 4. The proof

```
python scripts/janitor.py snapshot /tmp/janitor/after.json --coverage [--canaries]
python scripts/janitor.py compare /tmp/janitor/before.json /tmp/janitor/after.json [--replaced /tmp/janitor/replaced.json]
python scripts/janitor.py scope
```

`compare` compares, per test file: every add-on message with its time, sender, channel and target; every chat line (group chat and the chat frame); every simulated player's saved variables at the end; the work counters, Lua memory and Lua work; the checks; then the screens (`tests/visual/out/screens.json`: every frame, text and texture of every visual test screen), the golden pictures, luacheck, the uncalled functions, the lines and the CPU time (shown, judged only when far off). Its first line is the verdict and its exit code says it:

- **0, Keep**: on to step 5. The snapshot's `N passed, 0 failed` line goes into the pull request.
- **1, Discard**: something changed for players or got worse. Find the idea that did it: revert the newest idea, take `snapshot /tmp/janitor/after.json` again **without** `--coverage` and `--canaries` (a minute) and `compare` (without them it judges neither coverage nor planted faults, and a test run's answer is 3 rather than 0), until it no longer says Discard; then the last idea reverted is the one, the ideas after it come back (`git revert` the revert). Note it for "Tried and dropped" with what `compare` said, and take the proof again in full. No idea left: step 6.
- **2, Stop**: nothing changed for players, but nothing got better by the stop rule's margins. Go to step 6.
- **3**: a measurement can't be trusted (it names what), or a test run's snapshots lack `--coverage --canaries`; take them again once, then stop.

`scope` must say "within the cap". A `compare` line "For the pull request" names what the pull request must explain: each deleted check with the check that still tests it, a new test file.

Beyond the numbers, the feature knowledge: read the whole diff once more against `CLAUDE.md`'s design rules and decisions and the CODEMAP rows of the files changed. A change that drops something a row or a decision describes (even one no test checks) is reverted the same way as a Discard.

## 5. The pull request

Squash the run's local commits into one (`git reset --soft origin/main` and commit again), then write the log and the fragment into that commit:

**The run's log** `docs/janitor/<date>-run<n>.md`, in the shape `docs/janitor/README.md` shows: the area, the result ("kept, more left" when the cap stopped you or you saw more to do; "kept, nothing more seen" otherwise), the `origin/main` commit you started from (the pull request links the log, not the other way round), what was kept, every idea tried and dropped with why, anything too big for one night.

**The changelog fragment** `changes/code-janitor-<date>-run<n>-<area slug>.md` (no pull request number needed; by this name the lines sort by night and run in `CHANGELOG.md`), one or two lines, each headed `**Code janitor...**` so the game's changelog window shows them only as "No change for players." (`JANITOR` in `scripts/release_notes.py`):

```
- **Code janitor: <area>.** No change for players. Add-on <before> to <after> lines of code (-<n>), tests' Lua work <before> to <after> million instructions, <n> checks; <what was cleaned, in the code's own names>.
- **Code janitor, tried and dropped.** <idea>: <what compare or the tests said>.

Notes: reread
```

The numbers are `compare`'s table; `Notes: reread` is true because nothing changed for players (reread `## Notes` in `AllSet.toc` anyway). No ellipsis. A fragment goes into `CHANGELOG.md` with the next release: right away for an add-on run (its merge makes one), with the next add-on change for a test run.

Then, with no whole test run (the proof was it): `python tests/run_tests.py repo_checks release_notes_tests changelog`, `python scripts/release_notes.py check`, `LABELS=<the labels below, comma-separated> python scripts/tests_changed.py origin/main`, `python scripts/janitor.py scope`.

Labels: every janitor pull request gets `janitor`; an add-on run's change, with no change under `tests/` or only renamed references, is a pure refactor proven by `compare` and also gets `no-tests-needed` (without it the `tests-changed` check fails). Commit with the message `Code janitor, <area>: <what was cleaned, in the code's own names>; no change for players`, push, and open the pull request on `main` with the template's headings:

- **What changes for the player**: "Nothing: a code janitor run on <area>." Then `compare`'s verdict and table; for an add-on run "Messages (with their times and targets), chat lines, saved variables, screens and golden pictures identical in every test file; no work counter, Lua work, memory, coverage or luacheck worse"; for a test run "No add-on file changed; no check lost or changed without the check that still tests it; no add-on function lost its last test; every planted fault still caught". Then what was cleaned, idea by idea, and what was tried and dropped, each with why.
- **Tests**: tick "Pure refactor" for an add-on run; for a test run, under Deleted, every deleted check with the check that still covers it; the summary line is the after-snapshot's `N passed, 0 failed`.
- **Release**: the fragment, its name and "Notes: reread".

Open it with `gh api repos/holgua/wow-forever-addon-allset/pulls -f title=... -f head=<branch> -f base=main -F draft=true -f body=...`, add the labels (`gh api -X POST repos/holgua/wow-forever-addon-allset/issues/<n>/labels -f 'labels[]=janitor' -f 'labels[]=no-tests-needed'`), and follow your session's own rules for the pull request's attribution, assignee and reviewer. Then mark it ready for review (`gh api -X POST repos/holgua/wow-forever-addon-allset/pulls/<n>/ccr/ready_for_review`): a draft starts no tests, this starts them once.

## 6. Nothing kept

Put the branch back (`git reset --hard origin/main`). A night with nothing kept and nothing tried opens no pull request. When ideas were tried and dropped, write the run's log (Result "nothing kept") and open a pull request with only that file, no fragment, label `janitor`, and merge it as in step 7. It changes no add-on file, so it makes no release.

## 7. CI and the merge

A pull request of only text (`python tests/run_tests.py` says "Only text changed"; step 6's log alone is one) starts no run on GitHub: that run here, green, is its check, now and after merging `main` in. Any other: wait for the **Tests** workflow on the pull request's head commit, looking every minute in the same turn, for up to 30 minutes:

```
gh api 'repos/holgua/wow-forever-addon-allset/commits/<sha>/check-runs?per_page=100' --jq '.check_runs[] | [.name, .status, .conclusion] | @tsv'
```

`skipped` on the tests is a draft's, not green. No job started after one minute: `python tests/run_tests.py --all`, `python tests/visual_report.py` and `luacheck .` here take their place, for this pull request to the end. A check that ran more than once counts by its newest run. Red: read the failed job's log. A failure the run didn't cause (a runner lost, a network error): re-run the failed jobs once. A failure in this run's change: CI ran something the proof didn't, so the proof missed it. Close the pull request with a comment saying what failed, open the pull request of step 6 with the idea under "Tried and dropped", and stop.

Green: the merge queue. In a project thread (you have `message_coordinator`), ask the coordinator for the go and keep the turn running until it comes, looking at CI meanwhile. With no coordinator (a scheduled task): wait until the last merge's version is tagged, the merge queue's own rule (`docs/RELEASING.md`, "The merge queue"): `git fetch -q --tags origin && python scripts/version.py tagged origin/main` prints a version or "no version needed". No go within 60 minutes: leave the pull request open with the label `janitor`, say so in the final message, and stop; a later run or Holger merges it.

Then merge `main` in (`git fetch origin main && git merge --no-edit origin/main`). A conflict: `git merge --abort`, leave the pull request open with a comment naming the files, and stop. New commits that are only releases (`Release <version>`: `CHANGELOG.md`, `Changelog.lua`, `changes/`) change nothing the proof measured: push and go on. Other new commits: `python tests/run_tests.py` (it picks what the change needs), push, and wait for CI on the new head; when they touched the area's files, the proof is out of date: take `before.json` again from `origin/main` (`git worktree add /tmp/janitor/main origin/main && cd /tmp/janitor/main && python scripts/janitor.py snapshot /tmp/janitor/before.json --coverage [--canaries]`, then back in the repository) and the proof of step 4 again (at most once; a second time, leave the pull request open as above). Then squash-merge exactly the commit CI passed:

```
gh api -X PUT repos/holgua/wow-forever-addon-allset/pulls/<n>/merge -f merge_method=squash -f sha=<head sha> \
  -f commit_title='<the commit message> (#<n>)'
```

Tell the coordinator the merge is done when it gave the go. The Release workflow makes the next alpha by itself when add-on files changed; the janitor doesn't wait for it or announce it.

## The final message

The summary for Holger, every night, skipped nights included, under 80 words: the area (and the areas passed over as clean, in one line), the result (merged pull request with its link, left open and why, nothing kept, or stopped and why; or the skip and why), what was kept and what was tried and dropped, the lines of code and the tests' Lua work before and after, anything new under "Too big for one night", and a page's copy that differs (step 1). The scheduled task posts it.

## Scheduling

Holger, 8 Dec 2026: one scheduled task at 02:00 his time (Europe/Berlin) on Opus, every 3 days since 29 Dec 2026 (days 2, 5, 8 ... of the month; each "night" below is a run, and the rotation moves one area per 3 days, `NIGHTS_PER_RUN`), with this repository, prompt "Run the code janitor skill for the night that began yesterday (date -u -d yesterday +%F), run 1, then post the summary of the final message." There is no forced run (step 1).

## Changing this skill

It lives in the repo: change it in a pull request like any other file, with `scripts/janitor.py`'s tests (`tests/janitor_tests.py`). The janitor never changes itself.
