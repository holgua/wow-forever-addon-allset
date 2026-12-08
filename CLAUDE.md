# AllSet

A WoW Forever add-on. In a group, every player's AllSet checks the group by itself (on a join, a player coming online, your own login or reload; since 0.54-alpha, Holger, 3 Dec 2026) or when someone types `/allset`: has AllSet, no AllSet or not ready (anything red on their details panel: a required add-on fails, talent points are unspent, Condition, food, potions, bags, new spells, framerate ...; red means not ready and not ready means red, Holger, 7 Dec 2026), offline, or checking. `/allset` says it in chat. The minimap button opens your own details panel, its side tabs every other player's. A round badge on each group frame, right below its role icon, shows only whether the player has AllSet: green with, grey without or not known yet (Holger, 8 Dec 2026: "only two states from now on"; ready or not is the panel's, the chat's and the tooltip's); it takes no mouse input (every click and hover goes to the group frame, for healers' click-casting and mouseover heals), and while the pointer is on it the game's unit tooltip gets AllSet's line, the player's readiness phrase (Holger, 5 and 6 Dec 2026; the clickable badges before were dropped the same morning because they took healers' clicks, review: https://claude.ai/artifact/7H4fqWjbt3f37WmD3wGCSV). Every player in the group installs it. Users are group leaders who run groups of new or returning players.

Version 1 (the MVP) checks whether each player has AllSet. Level 2, required add-ons, is built (0.3-alpha) and since 0.7-alpha runs on the group table (every installed add-on shared, rules on the checker). Later levels (town check, door check) are designed but not built.

## The game

- WoW Forever launched 4 Nov 2026 on a modern Midnight-based client and add-on API. Interface number `16001`. Add-on folder: `World of Warcraft\_forever_\Interface\AddOns`.
- Midnight add-on restrictions apply: in combat, encounters and other restricted content, some API values come back as "secret" (health, names, auras, cooldowns) and some add-on messages are blocked. Treat a secret value as unknown (`PR.Secret`).
- Character names have a first and a last name. Both factions have Paladins and Shamans.
- The game reports other players' zone (`C_Map.GetBestMapForUnit`), not their subzone.

## Code

One line per file here; **`docs/CODEMAP.md` has each file in full** (every rule, number and decision). Read its row for the file you change, and update that row with the change.

| File | What it does |
| --- | --- |
| `Util.lua` | Loaded first: `PR` itself, the helpers (`PR.Secret`, `PR.Later`, `PR.Percent` ...), the session's facts (`PR.myGUID`, `PR.typed`, `PR.hasChecked`, with setters) and the calls up the layers (`PR.Call`, `PR.Handle`). |
| `Comm.lua` | Hidden add-on messages (prefix `AllSet`, protocol 3): what AllSet does with each message type, the rows sent unasked after an F message, the send queue within the add-on message allowance, rows in parts, traffic counts for the sync report. |
| `Messages.lua` | The one place that defines the messages (`PR.MESSAGES`, `PR.Encode`/`PR.Decode`); a test checks every message sent against it. |
| `Settings.lua` | The saved file (`AllSetDB`): `PR.SETTINGS` defines every saved key, its check and default; `PR.Setting`/`PR.SetSetting`; a format number, checked on load, never an error, the defaults when in doubt. Nothing else names `AllSetDB`. |
| `Items.lua` | The one place that defines what players share (`PR.ITEMS`: each item's key, flags, reader and decoder), fingerprints, your own rows. |
| `GameData.lua` | Static game data AllSet ships with: weapon skills, classes and masters, class reagents, Healthstones, equip locations. |
| `Talents.lua` | Reads and decodes the unspent talent points and talent trees rows. |
| `Bags.lua` | Reads and decodes the bag rows: space, each bag, what is in each bag. |
| `Equipment.lua` | Reads and decodes the equipment and durability rows (durability in 5% steps), `PR.Gear` that joins them; the slots' names. |
| `Consumables.lua` | Reads and decodes the reagents, food and potions, food list and pet food rows. |
| `Pawn.lua` | Reads (through Pawn) and decodes the Pawn upgrades row. |
| `Trainer.lua` | The class trainer: saves each visit, reads and decodes the trainer and spells rows. |
| `WeaponSkills.lua` | Reads and decodes the weapon skills row. |
| `Quests.lua` | Reads and decodes the quests row (ready, in log, most) and the quest list row (each quest's ID and level, the last 5 turned in); keeps the turn-ins; quest difficulty. |
| `Performance.lua` | Samples this client's framerate and network latency (skipping loading screens, AFK, secret values and a capped background), the `framerate` and `network` rows: Min, Avg, Max (5th, 50th, 95th percentile) over the last 15 min. |
| `Cache.lua` | Every value the UI and rules use, for every player (`PR.Put`, `PR.Get`, `PR.Row`, `PR.RowStatus`, `PR.PutRow`); stores, decides nothing; the only file that touches `PR.players`; `PR.KEYS`; read and write counts. |
| `RowSync.lua` | The group table's sync: which rows to ask for and keep, asks and retries, fingerprints heard, rows applied into the cache; rows that follow a change unasked. |
| `Watch.lua` | The watch lease: while your details panel shows another player, their AllSet sends every change within 2 s (`W` messages, 75 s lease renewed every 30 s). |
| `Game.lua` | The only file that reads what the game shows about a member (name, class, level, zone, status, health and mana maxima, item names and icons) into the cache. |
| `AddOns.lua` | This client's add-on states, the addons row (every add-on, grouped) read and decoded; the chat wording is in `Core.lua`. |
| `Rules.lua` | The rules (`PR.DEFAULT_RULES`: has AllSet, then one rule per check that can be red, the one map between checks and rules: red means not ready) and `PR.Violations`; `PR.SetRequired` for the required list (no command; a config UI comes later); `PR.State` and `PR.Look` (the badge's state); reads only the cache; the weapon skill counts and route. |
| `Grades.lua` | Grades (`PR.Grade`: good, warn, bad) for every value the panel colours, and the tooltips' colour scales from the same edges; the panel only turns a grade into a colour. |
| `Checks.lua` | The checks (`PR.CHECKS`, `PR.CheckGrade`): the one place that judges a player, one entry per graded row of the details panel (key, weight, rule, grade); the panel's colours, the readiness score and its tooltip, the rules and so the badge and chat all read it. |
| `Readiness.lua` | Readiness (`PR.Readiness`): a 0 to 100 score from the panel's grades, every check that isn't green multiplying it down by its weight, the phrase coloured by the worst check; `PR.READINESS_PHRASES`, the one place that names the eleven phrases that show it (panel header, badge tooltip, minimap tooltip). |
| `Wear.lua` | Wear & tear, one model (`PR.SlotWear`): every slot's and the whole character's Condition from the cache, worked out once per change; the doll, Condition and its tooltips read it. |
| `Roster.lua` | The group as the game shows it: roster, online, names, leader, who sent a message, a player's unit. |
| `Core.lua` | The wiring: checks (manual and automatic), heartbeat, events, slash commands; what follows from a lower layer's `PR.Call` (`PR.Handle`). |
| `Chat.lua` | The chat lines' words: the summary, the [Post to group] lines, one player's line, what a player breaks, `PR.OfflineText`, the commands' help. |
| `Badges.lua` | The badges on the group frames: round, below the role icon, no mouse input; AllSet's line in the game's unit tooltip while the pointer is on one, the readiness phrase (`PR.BadgeTooltipLines`). |
| `Minimap.lua` | The minimap button: opens your own details panel; its tooltip is your readiness phrase. |
| `CharacterButton.lua` | The button on the character sheet that opens your own details panel. |
| `CharacterTab.lua` | AllSet's side tab on the character window, below Forever's own. |
| `TreePanel.lua` | The window the details panel is built from (`PR.NewTreePanel`, `PR.ModelPool`): categories, columns, bars, paper doll, side tabs, tooltips. |
| `DetailsPanel.lua` | The details panel: header, System (AddOns, Framerate, Network), Talents, Bags, Consumables, Equipment with the paper doll, wear & tear, their tooltips. |
| `BagWindow.lua` | The bag window opened from a Bags row of the details panel. |
| `TalentWindow.lua` | The talent window opened from the Unspent talent points row of the details panel: the player's three trees as the game draws them. |
| `Changelog.lua` | Written by `scripts/release_notes.py` from `CHANGELOG.md` with every release: `PR.CHANGELOG` for the changelog window. Never edit by hand. |
| `ChangelogWindow.lua` | `/allset changelog`: the changes for players by stage (alphas rolled into their stable version), newest open, on the game's tree list with the statistics tab's headers. |
| `SyncReport.lua` | The sync report `/allset selftest` saves with its run: each player's rows as this client holds them, the cache's numbers, the network counts; text, no window. |
| `CharacterFingerprint.lua` | The character fingerprint `/allset selftest` saves: every value the cache holds about each player, whole, one Lua literal per line, so the tests can rebuild a pasted player (`load_character` in `tests/harness.py`). |
| `SelfTest.lua` | `/allset selftest`: AllSet checks its own screens, hovers and clicks in the real game, as named steps; the run is saved in `AllSetSelfTest`. |
| `SelfTestWindow.lua` | The self test's results window: the counts, the Fails and Skips, the whole run selected to copy. |
| `ScreenChecks.lua` | The rules a screen must meet (`PR.TextFault`, `PR.BarFault`), one copy for the self test and the visual tests. |
| `Mouse.lua` | Every hover and click on one list (`PR.Mouse`), and `PR.MouseSweep`, which checks them in the self test and the tests. |
| `TooltipChecks.lua` | The tooltip checks the hover sweep runs: each tooltip drawn right (inside the screen, nothing cut short or overlapping, clear of what it describes) and saying what its window draws (readiness, counts, bags, AddOns, Framerate and Network, slots). |

There are no libraries. Players are matched by GUID.

**Layers** (decided 2 Dec 2026). Retrieving state (each player's own client, and what the game shows about anyone), state (`PR.players`, `PR.State`, `PR.GameState`), rules (`Grades.lua`, `Checks.lua`, the one judge since 7 Dec 2026, `Rules.lua` and `Readiness.lua`, optional, on top of the state) and display (panel, chat) stay apart. The UI works with no rules and shows plain state; rules only add meaning on top. Display code formats and decides nothing; rules read no game API and send nothing. Design note: https://claude.ai/artifact/7RCiZZNhNfzp9t2qAyhZE9

**The layer guard** (architecture review, 7 Dec 2026: https://claude.ai/artifact/TLaD16rDnpt1gWxUvkY2BU). Every Lua file starts with `-- Layer: <layer>`: shared (helpers and data), cache, game (readers and their decoders), network, rules, presentation, wiring (`Core.lua`: the events), tools (self test and its report). A file uses another file's `PR.` names only downward, as `tests/areas/layers.py` defines them (`ALLOWED`, `DATA`, `DOORS`); the test fails on any other link. Its `KNOWN` list holds the links still against the layers; it is empty since 7 Dec 2026 and adding to it needs Holger's OK in the pull request. No threshold is copied as a fallback (`PR.X or 70`): read it from its one home. A lower layer that needs something done above it says so with `PR.Call("Name", ...)`; only `Core.lua` registers what follows, with `PR.Handle`. A new file gets its layer line.

**Everything through the cache** (decided 2 Dec 2026). Every value the panel, chat lines and rules use is read from the cache (`PR.Get`, `PR.Row`, `PR.State`, `PR.GameState`), for every player, yourself included. Writers put values in: local (Game.lua, Core.lua, your own rows) or network (Comm.lua, another player's AllSet). Local rows that aren't shared items are never sent; this changed nothing on the wire. Rule verdicts and the look are calculated on the fly, never stored. Each entry records its source, when it entered and when it was last updated; nothing is judged valid or expired for now. A test removes the game API and checks that the panel, rules and summary still work. Plan: https://claude.ai/artifact/L9WSUixEmS4k3jrnhjnxpk

**One judge** (Holger, 7 Dec 2026: "only one single source of truth on how we rate and grade and check, because we can't show different results in different areas of the UI"). `Checks.lua` is the only place that judges a value: the details panel's colours, the readiness score and its tooltip, the rules, the badge and the chat lines read its results and judge nothing themselves. A new graded row is a new check there. Diagram: project files, `readiness-hover-review/architecture.png`. **Red means not ready, and not ready means red** (Holger, 7 Dec 2026): a check is red only while a rule that is on belongs to it (`Checks.lua` turns any other red orange), and a player is Not ready exactly when one of their checks is red; `tests/areas/readiness.py` checks it on the drawn panel, badge and phrase.

**Group table** (decided 2 Dec 2026, every level; replaces "ask, don't collect"). Each player's AllSet shares its agreed state as rows defined in `Items.lua`, written only by that player. Fingerprints travel with every query, answer and hello; a client asks for a row only when it shows something, lacks that fingerprint and hasn't heard an ask for it, and the owner sends it to the group (since 0.54-alpha; whispered before). Rules run on the checker's copies, so the required list never leaves the checker. Message formats and the rules for new items: `docs/PROTOCOL.md`.

## Design rules (from the user; apply to every piece of UI and chat text)

- **No ellipsis.** Never cut text short. Long names, labels and values wrap; long chat lists go over several lines (each group chat line at most 255 characters). "Checking..." is a progress marker, not truncation.
- **No redundancy.** Every piece of information appears once per chat line and once per panel category.
- **Precision.** Every value is precise and every label says exactly what it is: "Location: Westfall (within 40 yd)", "Status: Offline for 28 min", "Drink 4 (min. 10)".
- **Keys always in the same place.** A label, its key or its column sits in the same place on every panel, tooltip and chat line, for every player (project instructions, moved here 8 Dec 2026).
- **Helpful and actionable.** Show information only if it changes what the leader does. Not shown: versions, update/query/inspect times, portrait, race, guild, spec. Agreed exceptions: an item's tooltip shows its item level (Holger, 3 Dec 2026); the changelog window (`/allset changelog`) is by version (Holger, 6 Dec 2026).
- **There is no debug panel** (removed 6 Dec 2026, Holger: "i dont need the UI for cache and network"). Versions, times and fingerprints go into the sync report `/allset selftest` saves (`SyncReport.lua`), text for the developer, never on screen; facts only, no rule results.
- **For an experienced leader.** No fixing advice, no explanations of add-on behaviour in the panel. Agreed exception: how Condition is worked out, the grey line in an item's tooltip and the charts on Shift (Holger, 3 and 4 Dec 2026).
- **No window, no bar.** Badges and chat lines carry everything. There is no "Check again" button: the panel must always show the latest state.
- **Show it.** For UI work, show Holger a rendered picture of the result, not only text (Holger, 3 Dec 2026).
- Use WoW Forever's own words (Durability, Drink, AddOns, Tank/Healer/Damage, AFK, Ghost).
- Accessibility: badge states differ by shape and colour (the details panel's bag bars are green, yellow, red by fullness, Holger, 3 Dec 2026, and always carry their numbers) (thumbs-up on green, has AllSet; the blank grey disc, no AllSet or not known yet: two states since 8 Dec 2026, Holger's pick A; thumbs-up, fist, thumbs-down, hourglass, blank before). The details panel's colours come from grades (`Grades.lua`): bars green, yellow, red; text green, orange, red, red for what makes a player not ready or needs doing (unspent talent points, "Level 16, new spells", items in red, empty slots), orange for what is not yet within reach (Holger, 5 Dec 2026: the panel's colours win, the "orange, not red, everywhere else" rule went). A colour never says something alone: the words or the number say it too.

## Tests

```
pip install lupa pillow==13.0.0
python tests/run_tests.py                 # quick run; prints only failed checks and "N passed, M failed"; -v prints every check
python tests/run_tests.py --all           # every file, the slow performance files included (GitHub always runs these)
python tests/run_tests.py bags_equipment  # one test file, or several (names from tests/areas/)
python tests/run_tests.py --coverage      # every add-on function no test calls (about 5 minutes)
python tests/visual_report.py            # the pictures against tests/visual/golden (--update [screen ...] to take them)
```

`tests/mock.lua` is a fake WoW client; `tests/harness.py` runs one copy of the add-on per simulated player with a shared fake network and clock (`World`), and holds the check functions and shared helpers. The tests are in `tests/areas/`, one file per area (group check, add-ons, details panel, budgets, network ...; the visual tests are `screens.py`, which runs `tests/visual.py` and writes `tests/visual/out/screens.json` for `tests/visual_report.py`), plus the unit test files `tests/cache_tests.py`, `tests/client_check_tests.py`, `tests/tests_changed_tests.py`, `tests/release_notes_tests.py`, `tests/version_tests.py`, `tests/curseforge_tests.py` and `tests/janitor_tests.py`. `tests/run_tests.py` runs every file in its own process, several at once; each file builds its own groups and needs nothing from another, and an error stops only its own file. A new test goes into the file of its area. The **Tests** workflow runs them, `visual_report.py` and `luacheck .` (settings in `.luacheckrc`; a new game API goes in its `read_globals`) on every push; on a pull request it tests the change as the release will ship it (Holger, 8 Dec 2026: a green pull request means a green release): the next version's release notes written, the zip built, the tests run on the packaged folder. **`docs/TESTING.md`** has what each covers, the performance budgets with their history and the "Not covered by the tests" list.

**Quick and slow runs** (Holger, 7 Dec 2026). `budgets_check`, `budgets_reload`, `budgets_events`, `memory` and `heartbeat_flaky` (`SLOW` in `tests/run_tests.py`) hold 75 of about 2,000 checks but 51 of a full run's 60 seconds. A run with no file names skips them (about 20 seconds) and says so above the summary line, unless the change touches what they measure (`SLOW_TRIGGERS`: Comm, RowSync, Cache, Watch, Roster, Core, Messages, Items, Util, Settings, the .toc, the harness, the mock and those test files): then it runs everything, as `--all`, `--coverage` and every GitHub workflow (`CI` is set there) always do. On GitHub the Tests workflow runs everything in two parts side by side (`--shard 1/2`, `2/2`; Holger, 8 Dec 2026), balanced by `COST` in `tests/run_tests.py`: a new test file over 2 seconds goes into `COST`. While fixing a failure, keep its output out of the conversation: read the summary line and the FAIL lines only.

**How often to run them** (Holger, 7 Dec 2026; in PRs 240 and 245, 12 full runs were 38% of the building time):
- The whole suite at most twice per pull request: once when the code change is done, once right before opening the pull request (and again only after merging main in brings new code).
- In between, run only the files that failed, or the area files of what you changed (`python tests/run_tests.py details_panel badges`).
- After a green run, a change to docs, the changelog fragment, CODEMAP or `curseforge/` only needs `python tests/run_tests.py repo_checks curseforge_tests`.
- A failure in a slow file: run that file alone while fixing it; it takes 30 to 50 seconds.

**One build per thread** (Holger, 7 Dec 2026). Once a thread has merged a pull request, new building work starts in a new thread with a short brief (what was decided, the files, the mockups), not in the same long conversation: a thread with 250,000 tokens of history took up to 12 seconds to start each reply, a fresh one about 1. Follow-up questions and small fixes to the merged change stay in the thread. A thread asks the coordinator for the new thread (`message_coordinator`) and tells Holger in one line.

### Which tests a change needs (Holger, 3 Dec 2026)

Every change to code (Lua, `AllSet.toc`, `Media/`, `scripts/`) comes in the same pull request with the tests that cover it, of each kind that applies (in full in `docs/TESTING.md`):

- **Unit**: one function or one file against values built by hand (`tests/cache_tests.py`, the script tests, checks in `tests/areas/` that call one `PR.` function). Needed for every new or changed function that computes something.
- **Integration**: several simulated players, in the file of its area in `tests/areas/`. Needed for anything that sends, hears, caches or shows another player's state, and for every bug fixed (a test that fails without the fix).
- **Visual**: layout checks in `tests/areas/` and `tests/visual.py`, golden images in `tests/visual/golden/`. Needed for every change to a badge, panel, button, tab, tooltip or chat line; a new screen gets a screen in `tests/visual.py` and a step in `/allset selftest`; a new golden picture gets a line in `curseforge/coverage.json`: the gallery card that shows it, or why the CurseForge page leaves it out (a new card goes into `curseforge/gallery.json` with a screen the self test takes; the deploy skill makes it). A change that alters a picture on purpose runs `python tests/visual_report.py --update <screen> ...` for the screens it meant to change (`--update` alone takes every picture) and commits `tests/visual/golden/`.
- **In game only**: what the fake client can't know goes on the "Not covered by the tests" list in `docs/TESTING.md`, in the same pull request.

Existing tests follow the code: a change that alters behaviour updates the tests that describe the old behaviour (never loosens a check only to get it green), and deletes the tests of behaviour AllSet no longer has. The pull request lists each deleted test with a one-line reason ("tested the `durability` row, replaced by `equipment`").

Checked on every pull request: its template (`.github/pull_request_template.md`) asks which tests were added, updated or deleted, and `scripts/tests_changed.py` fails a change to code with no change under `tests/` (run it by hand: `python scripts/tests_changed.py origin/main`). A pure refactor, with no change in behaviour, says so in the pull request and carries the label `no-tests-needed`. Documentation, the changelog and workflows need no test change.

Performance budgets (messages, work per frame, memory) are the tests in `tests/areas/budgets_check.py`, `budgets_reload.py`, `budgets_events.py`, `memory.py` and `memory_raid.py`, listed with their history in `docs/TESTING.md`. A change that breaks one needs a reason, not a higher number, and the reason goes into that list.

## Git and releases

- Branch from `main` and open a pull request. Don't push to `main` directly.
- Versions are one number, one higher with every release, with the phase as a label (Holger, 5 Dec 2026): `125-alpha`, `150`; the count never starts again and goes on from the old `0.N-alpha` (0.130-alpha would be followed by 131-alpha). Two stages, alpha and stable (Holger, 8 Dec 2026: the beta stage was dropped; the old `204-beta` tag never shipped). Every merge is an alpha; a stable version is an alpha Holger played, promoted under its own number (Holger, 7 Dec 2026: 198-alpha, then 198, the same code; only the newest version, never re-tagged or replaced; a fix is the next alpha), made only when Holger asks, by running the Release workflow on `main` with phase stable and the alpha he played (`scripts/version.py`, `docs/RELEASING.md`). The tag is just the version, and `CHANGELOG.md` has one `## <version>` heading per version.
- Releases are automatic: every merge to `main` that changes the add-on (Lua outside `tests/`, `.toc`, `.pkgmeta`, `Media/`, the release workflow) gets the next version, tested again as the packaged zip before upload, and is published to GitHub Releases, and to CurseForge while `CURSEFORGE` in `release.yml` is "on" (paused since 2 Dec 2026). Don't push version tags by hand. See `docs/RELEASING.md`. While paused, Holger can ask for one version to go to CurseForge: the **Upload to CurseForge** workflow (`curseforge.yml`, run by hand with the version, see `docs/RELEASING.md`) uploads that tag only; start it only when he names the version. The **Game client check** workflow (`client-check.yml`) runs every day and only reports (Holger, 8 Dec 2026): when a new WoW Forever client raises the interface number it opens a GitHub issue and fails its run; it changes and releases nothing (it re-released by itself until 6 Dec 2026), see `docs/RELEASING.md`.
- **The merge queue** (Holger, 8 Dec 2026). Pull requests merge one at a time, each after the coordinator's go. The next go comes as soon as the last merge's version is tagged, not when its zip is out: `git fetch -q --tags origin && python scripts/version.py tagged <merge commit>` prints the version (or "no version needed" for a merge that changes no add-on file) and fails while it is on its way. The thread that merged waits for that, tells the coordinator the version, and then follows its zip until it downloads. A Release run that fails, or no version within 15 minutes, holds the queue until it is fixed. Why that is safe: `docs/RELEASING.md`, "The merge queue".
- **Say a version is out only once it downloads** (Holger, 4 Dec 2026). A merge gets its version within minutes (the release runs the tests first), but the zip is uploaded a few minutes later by a second release run; until then the install scripts still find the version before. Before telling Holger a version is out, download `https://github.com/holgua/wow-forever-addon-allset/releases/download/<version>/AllSet-<version>-forever.zip` and check it holds the change.
- **Changelog fragments, never a version** (Holger, 4 Dec 2026: parallel pull requests kept colliding on `CHANGELOG.md` and the version). A pull request never edits `CHANGELOG.md` or writes a version anywhere. Each one that changes something for players adds one file `changes/<PR number>-<slug>.md` (`changes/115-bag-window.md`): one or two changelog lines starting with `- `, no heading, and last the line `Notes: reread` (see `changes/README.md`). On the merge, the release workflow picks the next version, moves every fragment into `CHANGELOG.md` under it (in PR order), deletes them, commits "Release <version>" to `main` and tags that commit (`scripts/release_notes.py`). A test checks every fragment.
- **The in-game description.** `## Notes` in `AllSet.toc` is what players see in the game's AddOns list. With every fragment, reread it: it must describe what AllSet does with that change (design rules apply, at most 300 characters); the fragment's `Notes: reread` says you did. A test fails without it.
- **The CurseForge page** lives in `curseforge/` (Holger, 6 Dec 2026): `description.md` is the one full description of what AllSet does for players; keep it in step with user-facing changes (a test checks its commands against `Core.lua` and the words in `page.json`'s `notOnPage`). `README.md` is for GitHub visitors (testers, bug reports, development) and points to the CurseForge page. A version goes to CurseForge, with the page brought in step, only through the deployment skill (`.claude/skills/deploy/SKILL.md`) and only when Holger names the version (Holger, 6 Dec 2026: no automatic deployment of alphas or stable versions).
- Commit messages describe what changed for the player.

## Where the rest lives

- Requirements, defaults per class and talent tree, levels 2–4: Claude Doc https://claude.ai/artifact/AqWLCvuBoZZpZN5LAMuVyM
- UI design canvas (badges, overlays, MVP overlays): https://claude.ai/artifact/GEGfxwaGnTx7kKQ6sPsUrE
- The CurseForge page: `curseforge/README.md`; deploying a version: `.claude/skills/deploy/SKILL.md`.
- Refining a todo into a task ready to build (Holger, 8 Dec 2026: propose, then grill the gaps; goal, mockups, architecture, network and performance, tests, release; builds nothing): `.claude/skills/refine/SKILL.md`, its tasks in the project files under `refine/<slug>/task.md`.
- The nightly code janitor (Holger, 7 Dec 2026: unattended cleanups that change nothing for players, merged by itself through the merge queue, one Opus run a night; scheduled at 02:00 Holger's time, 8 Dec 2026: it skips the night while other pull requests wait to merge, cleans the next area in rotation that changed since its last visit, skips when none did, and posts Holger a summary after every run, skips included): `.claude/skills/code-janitor/SKILL.md`, its proof `scripts/janitor.py`, its log `docs/janitor/` and its "Code janitor" lines in `CHANGELOG.md` (the game's changelog window shows them as no change for players). Its own exceptions: a fragment for a change with nothing new for players (`changes/code-janitor-<date>-run<n>-<area>.md`), and more than two whole test runs per pull request (they are its proof).
- Work planned for after the first stable release: `docs/AFTER_STABLE.md`, one line per item; new items go into that file.
- Every file's details: `docs/CODEMAP.md`. Tests in detail, budgets, in-game checks: `docs/TESTING.md`. Message formats: `docs/PROTOCOL.md`. Releases: `docs/RELEASING.md`.
