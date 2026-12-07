---
name: code-janitor
description: The nightly code janitor - unattended, one area of AllSet's add-on or tests per run, cleans it up by the architecture rules in CLAUDE.md, proves with scripts/janitor.py that nothing changed for players and that the code got measurably smaller, quicker or cleaner, then opens a pull request and merges it. Use when a scheduled task or Holger says to run the code janitor (run 1, 2 or 3 of a night).
---

# The code janitor

Unattended, up to three runs a night (Holger, 7 Dec 2026): each run takes one area of the code base, cleans it up by the rules in `CLAUDE.md` and `docs/CODEMAP.md`, and proves before it keeps anything that **nothing changed for players** and that **something got measurably better**: fewer lines of code, a quicker test suite, fewer luacheck warnings, fewer functions no test calls. Then it opens one pull request, writes its log into the changelog, and merges through the merge queue like every pull request. No one reviews it before the merge, so the proof is the review: when in doubt, keep nothing.

Decided with Holger on 7 Dec 2026: it merges by itself, up to 3 Opus runs a night, its log goes into the changelog. The size cap, what is off limits and the stop rule below were left to the janitor's builder.

## Rules that never bend

- **Nothing changes for players.** Not a message on the wire, not a byte of the saved file (`AllSetDB`), not a chat line, not a pixel of a golden picture, not a word in a tooltip, not a threshold, not a timer. `scripts/janitor.py compare` checks every one of those; a run that changes any of them keeps nothing of the change that caused it. There is no "harmless" exception.
- **Nothing gets worse**: no failing check, no performance budget nearer its limit (the work counters `COUNT` and Lua memory per test file), no luacheck warning, no add-on function that a test called and no longer calls, no slower test suite (beyond 10% noise).
- **Something gets better by a margin** (the stop rule, `BETTER` in `scripts/janitor.py`): at least 20 add-on lines of code fewer, or 30 test lines fewer, or the tests 5% quicker, or a luacheck warning or an uncalled function gone. Lines of code leave out comments and blank lines: **comments are never cut to win lines**; a comment that a change makes untrue is changed to say what is true. Below every margin, the run opens no cleanup pull request.
- **At most 400 changed lines** per run (added plus removed, not counting `docs/CODEMAP.md`, `docs/TESTING.md`, `docs/JANITOR.md` and the run's fragment; `scripts/janitor.py scope` counts them). A bigger idea goes into `docs/JANITOR.md` under "Too big for one night" for Holger, never in pieces that leave the code half moved.
- **Off limits** (`OFF_LIMITS` in `scripts/janitor.py`; `scope` fails on any of them): `.github/`, `.luacheckrc`, `.pkgmeta`, `AllSet.toc`, `Media/`, `curseforge/`, `CHANGELOG.md`, `Changelog.lua`, the golden pictures and `tests/data/`, `scripts/install/`, `CLAUDE.md`, `README.md`, `LICENSE`, `SECURITY.md`, `.claude/` and the janitor's own script and test. Also off limits, without a file to name:
  - the wire protocol and the saved file's format (`Messages.lua`'s fields, `Items.lua`'s keys and flags, `PR.SETTINGS`' keys and format number): the code around them may be tidied, their bytes may not change;
  - every number a check compares against (budgets, thresholds, timeouts, seeds), every check's strictness, `KNOWN`, `ALLOWED`, `DATA` and `DOORS` in `tests/areas/layers.py`, and `SLOW`, `SLOW_TRIGGERS` and `FIRST` in `tests/run_tests.py`;
  - new code files, new libraries and new dependencies (a file may be emptied into another of its layer and deleted, never added; the run's fragment is the one new file);
  - every file an open pull request changes (step 1), so the janitor never collides with a thread's work;
  - a decision with a name and a date (`Holger, 7 Dec 2026` in `CLAUDE.md`, `docs/CODEMAP.md` or a comment): the code that carries it out stays; it may be written shorter, never dropped.
- **The layers only get cleaner.** A file uses another file's `PR.` names only downward (`tests/areas/layers.py`); a cleanup never adds a link the test would refuse, never moves a judgement out of `Checks.lua` (the one judge) and never lets display code decide something.
- **One area, one pull request, one run.** Never two open janitor pull requests on the same files, never a second commit after the merge.
- **Unattended means quiet**: no question to Holger during a run. A run that can't go on stops, writes why in its final message and leaves `main` as it was.

## What you need

- The repository at `origin/main`, on the branch your session names (or `claude/janitor-<date>-run<n>`): `git fetch origin main && git checkout -B <branch> origin/main`. `git status --porcelain` prints nothing.
- `pip install lupa pillow==13.0.0`; luacheck (`sudo apt-get install -y -q lua-check`, as the Tests workflow does). Without luacheck, `snapshot` counts no warnings: install it or stop.
- The run number (1, 2 or 3) from the task's prompt; none given: 1.

## 1. Tonight's area

```
python scripts/janitor.py area --run <n>
```

prints the area (one layer of the add-on, the details panel, the other screens, the test harness, half of `tests/areas/`, or the scripts and their tests) and its files. The rotation moves on by date, three areas a night, so every area comes round every few nights and the three runs of a night never share one.

Take out every file an open pull request changes:

```
gh api 'repos/holgua/wow-forever-addon-allset/pulls?state=open&per_page=100' --jq '.[].number'
gh api 'repos/holgua/wow-forever-addon-allset/pulls/<n>/files?per_page=100' --jq '.[].filename'
```

Then read the newest entry for this area in `docs/JANITOR.md`. When it says "nothing more seen" and `git log --oneline <its commit>..origin/main -- <the area's files>` prints nothing, nobody touched the area since it was found clean: stop here ("<area>: clean since <date>, nothing to do").

## 2. The baseline

```
python scripts/janitor.py snapshot /tmp/janitor/before.json --coverage
```

It runs every test file once, the slow ones included, records everything players would notice (step 4) and every number the stop rule uses, then the add-on functions no test calls (about 5 minutes). It must end with `0 checks failed` and `golden pictures match`. Anything else means `main` is red: stop, and say which file fails; a janitor never cleans on top of a failure.

## 3. Read, then clean

Read before touching anything, in this order: `CLAUDE.md` (the layers, the one judge, everything through the cache, the design rules); the `docs/CODEMAP.md` row of every file in the area; `docs/JANITOR.md` (every idea under "Tried and dropped" stays dropped unless the reason it gives no longer holds, and then say so); the area's files in full; for the add-on, the tests that cover them (`grep -l <file or PR. name> tests/`); for tests, the add-on code they test and their entry in `docs/TESTING.md`.

What to look for, in the order it usually pays:

- **Dead code**: functions in the baseline's `uncovered` list that nothing calls (`grep -rn` the name in the add-on, the tests and `SelfTest.lua`; a function the game calls by name, an event handler or a slash command is not dead), locals never read, branches no input reaches, guards for something that is always there.
- **Duplicates**: the same helper or the same few lines in two files of one layer, or in two layers where the lower one can own it (moved down, never up); a constant copied instead of read from its one home.
- **Needless indirection**: a wrapper that only calls one function, a table built to be read once, a loop over one item.
- **In the tests**: a scenario two files build the same way (one helper in `tests/harness.py`), fixed waits `w.run(3.5)` after a check where `w.settle()` is what is meant (never in tests about timing, budgets, memory or `AUTO_GAP`), a `World` built for one check that an earlier `World` of the file already answers, checks that repeat another check word for word. A check is deleted only when another check tests the same thing; the pull request names both.
- **Slow tests**: the slowest files in the baseline (`files.<name>.seconds`); work done per check that can be done once per file.

Make the change one idea at a time. After each idea, run the area's own test files (`python tests/run_tests.py <files>`, the names from `tests/areas/` or the unit test files): green, keep it and go on; red, undo that idea (`git checkout -- <files>` or `git stash`), and write it down for "Tried and dropped" with the reason. Stay within 400 changed lines (`python scripts/janitor.py scope`).

Use Claude Code's own skills where they help: `/simplify` on the change once the ideas are in, to tighten what you wrote (take only what keeps every rule above); `/code-review medium` on the whole diff before step 4, for a bug the tests wouldn't see (an `or` that turned into an `and`, a `nil` now possible, an order of events changed). Fix what it finds or undo that idea.

Then bring the docs in step: the `docs/CODEMAP.md` row of every file whose rules or names changed (one row says one file's job; keep it true, don't add history), `docs/TESTING.md` when a test file's coverage moved.

## 4. The proof

```
python scripts/janitor.py snapshot /tmp/janitor/after.json --coverage
python scripts/janitor.py compare /tmp/janitor/before.json /tmp/janitor/after.json
python scripts/janitor.py scope
```

`compare` compares, per test file: every add-on message sent, in order; every chat line (group chat and the chat frame); every simulated player's saved file at the end; the work counters and Lua memory; the checks; then the screens (`tests/visual/out/screens.json`: every frame, text and texture of every visual test screen), the golden pictures, luacheck, the uncalled functions, the lines and the time. Its first line is the verdict and its exit code says it:

- **0, Keep**: go on to step 5 with its table.
- **1, Discard**: something changed for players or got worse. Find the idea that did it (undo ideas one at a time, newest first, and run `snapshot` and `compare` again), drop it into "Tried and dropped" with what `compare` said, and go on with the rest. Nothing left: step 6.
- **2, Stop**: nothing changed for players, but nothing got better by the stop rule's margins. Undo everything (`git checkout -- . && git clean -fd`, keeping only `docs/JANITOR.md`) and go to step 6.
- **3**: a snapshot is broken; take both again, once.

"To explain in the pull request" lines (checks gone or renamed, test files gone) are allowed only for test cleanups that delete or merge checks: name each check deleted and the check that still tests the same thing. A check whose name changed only because it prints a number or a table is noise; say nothing about it.

Beyond the numbers, the feature knowledge: read the diff once more against `CLAUDE.md`'s design rules and decisions and the CODEMAP rows of the files changed. A change that drops a rule a row or a decision describes (even one no test checks) is discarded the same way as a failed `compare`.

## 5. The pull request

Write the log, then the fragment, then commit.

**`docs/JANITOR.md`**: one row on top of "Runs" (date, run, area, the PR number once you have it, the result: "kept, more left" when you stopped at the cap or saw more to do, "kept, nothing more seen" otherwise, and the commit of `origin/main` you started from); every idea dropped under "Tried and dropped" (area, idea, why); a bigger idea under "Too big for one night".

**The changelog fragment** `changes/<PR number>-code-janitor-<area slug>.md` (rename it once the pull request has its number), one or two lines, each headed `**Code janitor...**` so the game's changelog window shows it only as "No change for players." (`scripts/release_notes.py`, `JANITOR`):

```
- **Code janitor: rules.** No change for players. Add-on 11,574 to 11,530 lines of code (-44), test time 131.2 to 128.9 s, 2,130 checks; Grades.lua's two colour tables made one, PR.GradeEdge removed (nothing called it).
- **Code janitor, tried and dropped.** Moving Wear.lua's slot list into GameData.lua: the details panel's screens changed.

Notes: reread
```

The numbers are `compare`'s table, the words say what was cleaned in the code's own names; `Notes: reread` is true because nothing changed for players (reread `## Notes` in `AllSet.toc` anyway). No ellipsis, as everywhere.

Then:

```
python tests/run_tests.py --all            # the summary line goes into the pull request
python scripts/tests_changed.py origin/main
python scripts/release_notes.py check
luacheck . --codes
```

A change to add-on code with no change under `tests/` is a pure refactor, proven by `compare`: the pull request gets the label `no-tests-needed` (and always the label `janitor`). Commit with a message that says what changed in the code and that nothing changed for players ("Code janitor, rules: one colour table in Grades.lua, an unused function removed; no change for players"), push, and open the pull request on `main` with the template's headings:

- **What changes for the player**: "Nothing." and the area.
- **The proof**: `compare`'s verdict and table, and the line "Messages, chat lines, saved files, screens and golden pictures identical in every test file; no budget, memory or coverage worse."
- **What was cleaned**, idea by idea, and **Tried and dropped**, each with why.
- **Tests**: the summary line of `--all`; every deleted check with the check that still covers it; "Pure refactor, no change in behaviour" when labelled.

Add the labels (`gh api -X POST repos/holgua/wow-forever-addon-allset/issues/<n>/labels -f 'labels[]=janitor'`), and follow your session's own rules for the pull request's attribution, assignee and reviewer.

## 6. Nothing kept

No pull request for a night with nothing kept and nothing tried. When ideas were tried and dropped, they are worth remembering: open a pull request that changes only `docs/JANITOR.md` (the run's row, "nothing kept", and the dropped ideas), no fragment, label `janitor`, and merge it as in step 7. It changes no add-on file, so it makes no release.

## 7. CI and the merge

Wait for the **Tests** workflow on the pull request's head commit (look every minute, in the same turn, for up to 30 minutes):

```
gh api 'repos/holgua/wow-forever-addon-allset/commits/<sha>/check-runs?per_page=100' --jq '.check_runs[] | [.name, .status, .conclusion] | @tsv'
```

Red: read the failed job's log. A failure in this run's change: fix it once (the proof in step 4 again), or close the pull request with a comment saying why, write the idea into `docs/JANITOR.md` in a pull request of step 6, and stop. A failure the run didn't cause (a runner lost, a network error): re-run the failed jobs once.

Green: the merge queue. In a project thread (you have `message_coordinator`), ask the coordinator for the go and keep the turn running until it comes (look at CI again meanwhile). With no coordinator (a scheduled task): wait until no **Release** workflow run is in progress (`gh api 'repos/holgua/wow-forever-addon-allset/actions/workflows/release.yml/runs?status=in_progress' --jq .total_count` is 0), so one merge's release is out before the next.

Then merge `main` in (`git fetch origin main && git merge --no-edit origin/main`). When that brought new commits: `python tests/run_tests.py --all` again, push, and wait for CI on the new head; when it touched the area's files, take the proof again (step 4, a new `before.json` from `origin/main`). Then squash-merge exactly the commit CI passed:

```
gh api -X PUT repos/holgua/wow-forever-addon-allset/pulls/<n>/merge -f merge_method=squash -f sha=<head sha> \
  -f commit_title='<the commit message> (#<n>)'
```

Tell the coordinator the merge is done when it gave the go. The Release workflow makes the next alpha by itself when add-on files changed; the janitor doesn't wait for it or announce it.

## The final message

Under 80 words, for Holger skimming the morning after: the area, the result (merged pull request with its link, nothing kept, or stopped and why), `compare`'s line counts and test time before and after, and anything under "Too big for one night" that is new.

## Scheduling (not set up yet)

Holger decides when the schedule starts. When he does: three scheduled tasks a night on Opus, an hour and a half apart so each run's merge is through before the next starts (for example 01:00, 02:30 and 04:00 his time), each with the prompt "Run the code janitor skill, run <n> of tonight." in the AllSet project with this repository.

## Changing this skill

It lives in the repo: change it in a pull request like any other file, with `scripts/janitor.py`'s tests (`tests/janitor_tests.py`). The janitor never changes itself.
