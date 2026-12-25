---
name: deploy
description: Release an AllSet version Holger names, in the stage he names (alpha or stable), end to end and unattended after one check and his OK on the highlights at the start - promote the alpha he played to stable, upload the file to CurseForge, bring the CurseForge page in step with curseforge/ (description, summary, categories, links, relations, gallery from his in-game self test), check it after publishing. Use when Holger asks for a stable release, or to put, upload, publish or deploy a version on CurseForge, or to update the CurseForge page.
---

# Release an AllSet version and deploy it to CurseForge

Takes one version Holger played to CurseForge in the stage he names and brings the CurseForge page in step with `curseforge/` on `main`; for a stable version it first promotes the alpha he played (step 7). A page update without a new file is the same run, when the version is "Already uploaded" (step 3). It runs unattended (Holger, 8 Dec 2026, flow: project files, `refine/deploy-unattended/flow.png`): his part is asked in one message (step 1), with the highlights for his OK (Holger, 12 Dec 2026); after "You can leave" nothing waits for him but a late stop. Decided by Holger on 6 Dec 2026, the release model on 7 Dec 2026, two stages (alpha and stable, no beta) on 8 Dec 2026; the plan and his decisions: https://claude.ai/artifact/MtbS7qLWcnNp9DUGt69dtD.

## The release model (Holger, 7 Dec 2026)

Every merge to `main` is the next alpha, by itself. A stable version is never new code but an alpha Holger played, **promoted under its own number** by the Release workflow: 198-alpha becomes 198, the same code twice. There are no betas (Holger, 8 Dec 2026): asked for one, say so in one line and ask whether he means stable. Versions are never re-tagged, replaced or reverted; a fix is always the next alpha, played and promoted the same way. Any alpha can be promoted, whatever came after it (Holger, 12 Dec 2026: "i want to be able to select any version to go to stable"): when `main` has moved on, the workflow tags the stable version on the played alpha's own code, never on `main`. It refuses, with the reason, only when the version isn't an alpha, has no tag, or its stable version is already out. The loop: `docs/RELEASING.md`, "Making a stable version".

| Stage Holger names | Version played | What this run releases | CurseForge file type |
| --- | --- | --- | --- |
| alpha | 198-alpha | 198-alpha as it is (no promotion) | Alpha |
| stable | 198-alpha | 198, promoted from 198-alpha | Release |

## Rules that never bend

- **Holger names the number and the stage, every time** (Holger, 7 Dec 2026: "so that it's clear which code to get and what to release"), both in his own message in this thread: the number says which code (the alpha he played, such as 198 or 198-alpha), the stage what to release (alpha or stable). Either one missing or unclear ("the latest", "make it stable", "the one I tested"): ask him for both in one line and stop, even when only one version could work. Never pick, suggest-and-start, infer or "upgrade" one, and never switch to a newer number when the Release workflow refuses.
- **His message is the go** (Holger, 8 Dec 2026): "deploy 229 as stable" means 229-alpha played well and may be promoted, uploaded and the page brought in step with `curseforge/`. No approval card, no question about wording, cards or names; what the run changes is in the final reply. The one exception: the highlights, shown in step 1's message, and the run starts on his OK (Holger, 12 Dec 2026).
- **His part first, then unattended.** Every check only he can answer runs in step 1, everything missing in one message. After that, a failure the repo can fix is fixed by this run (Fix and run again), never handed to him; the only stops left are the late stops.
- **The same version, always.** A step run again after a fix runs for the same played version and target. Never another number, never re-tag, never a second upload of a version CurseForge already has.
- **CurseForge only.** No Wago, no WoWInterface, no WowUp (Holger, 6 Dec 2026).
- **Read through the console's endpoints, write only through its forms.** `curseforge/read_live.js` reads; every change is made on the authors console's own pages, as Holger would, so he can watch it in the Claude app's browser. Never `fetch` a write (`POST`, `PUT`, `PATCH`, `DELETE`) to `/_api/`.
- **Left alone unless Holger says so in this thread:** Unlisted, Allow Comments, the project's name and slug, the logo, members, the author name, donation and social links, and any gallery image `curseforge/gallery.json` doesn't list (name it in the final reply, never delete it). `diff` lists the first three apart, as "Left alone"; a run never changes them.
- **The repo comes first.** The page is changed to match `curseforge/` on `main`, never the other way round: a change to the text, settings or images goes into `curseforge/` in a pull request first (merged through the coordinator's merge queue), then this skill brings it onto the page. The skill decides and writes the description's wording itself at every run (step 5).
- **Never `.github/workflows` without Holger's OK** (project rule; a late stop), never a library, never his CurseForge sign-in.

## The highlights (Holger, 12 Dec 2026)

Before it changes anything, the run says how it would present AllSet on the page, and waits for Holger's OK. The page is for people who have never heard of AllSet and decide in seconds whether to install it; there are no existing players to tell what is new.

**Work out the highlights from scratch, every run.** Don't start from the page, the changelog or the last run's list: each would anchor the result on how things were presented before, not on what deserves presenting.

1. **List what AllSet does today**, from the add-on itself: `docs/CODEMAP.md`, the screen list (`AllSet-Tests/Screens.lua`) and the self test's screenshots. Every window, panel, hover and check a leader can use, each as one sentence of what it does for the leader. Not what changed, not when.
2. **Rank by value to a leader who has never seen it.** For each, ask: what can the leader see, decide or skip doing with it that they couldn't without it, and how often does that come up in a group's evening? Rank by that alone. These are not value, and never lift a feature: where it shows first in the game, how prominent it is on the page now, how recently it was built, how much work it was. A feature that only says something exists, or that leads to another feature, ranks below what it leads to.
3. **Take the top 3 to 6 as highlights**; the rest support them. For each, write down the one reason it is a highlight, as a clause about the leader ("sees every player's problems side by side"). A reason that is about the game's layout, the page or the history is no reason: re-rank without it.
4. **Then compare with the page**, and only then: for each highlight, where `curseforge/description.md`, `page.json`'s summary and `gallery.json` show it now (its section and that section's place, its card and the card's place, or nothing), and what the run will change. The page follows the ranking: the description leads with the highlights in their order, the summary with the first, the gallery's order is the ranking's, and supporting features come after. A highlight whose screen isn't on the screen list can't get a card in this run: name it as a missing picture (a screen for the self test is a build of its own).
5. **Check it once more, fresh:** imagine the page didn't exist and rank again from step 1's list. A highlight that drops out was anchored; take the second ranking.

The highlights go into step 1's one message, each with its reason in one line, where the page shows it now and what will change, then the supporting features in one line and the gallery's order. Words for a newcomer, by the design rules: what it does for the leader, no "new", no versions. Holger's edits to the list ("put X first", "drop Y") change it once and the run shows the new list; his OK starts the run, and steps 4 and 5 build the page from that list.

## The late stops, the only ones after "You can leave"

They can't be checked at the start. Each is one message (or one card), then the run carries on where it was:

- **A fix needs `.github/workflows`.** One `request_decision` card naming the change and the workflow file ("Change <file> so that <what>?", options "Change it" (recommended), "Stop the run"); on "Change it" the fix goes in a pull request like any other and the run goes on.
- **CurseForge signs him out or shows a captcha** mid-run (`read_live.js` fails with HTTP 401, the console shows a sign-in page or a captcha): ask him in one line to sign in in the Claude app's browser; when he says so, read the page again (step 2) and carry on.
- **CurseForge rejects the file** (step 10): tell him its reason as the console shows it. The run ends; the fix is the next alpha, played and named by him.

## Fix and run again

Every failure on the way that the repo can fix is fixed by this run, without a message to Holger: a red Release run (step 7), a red Upload run (step 8), a failing test or `check`, a card cut off or showing a name (step 4), a red CI run on this run's own pull request.

1. Read why: the failed step's `::error::` lines or the test run's `FAIL` lines (`gh api repos/holgua/wow-forever-addon-allset/actions/runs/<id>/jobs`, then the failed job's log at `actions/jobs/<job id>/logs`).
2. Fix it in a pull request from `main`, with the tests CLAUDE.md asks for (a bug fixed gets a test that fails without the fix).
3. Merge it through the coordinator's merge queue once its CI is green (`message_coordinator` for the go, main merged in right before, then wait for its version as `docs/RELEASING.md` says). Except step 4's name fix (Holger, 14 Dec 2026: no card; the run goes on and uploads the version he named), a fix to the add-on makes a new alpha that isn't in the alpha he played: the promotion still works (it tags the played alpha's code), so ask Holger with a decision card whether to promote the alpha he played without the fix or to play the fix's alpha and name that one (then end the run). Fixes to tests, scripts, `curseforge/` and docs make no version and change nothing he played.
4. Check out the new `main` (What you need) and run the same step again for the same version. A repeated failure with the same `::error::` line after its fix: fix again; after the third fix of one step, tell Holger what fails and stop.

Record each fix (its pull request and what failed) for the final reply.

## What you need

- Holger's computer connected to the thread with the Claude app's built-in browser (`mcp__remote-devices__Claude_Browser__*`), signed in to CurseForge. Missing: `connect_device` with purpose `browser` once, then end the turn (part of step 1's one message).
- The Release workflow that promotes: `grep -A14 'workflow_dispatch:' .github/workflows/release.yml | grep -q '^      version:'` must succeed on `main`. Failing, a stable run stops: tell Holger the promotion isn't on `main` yet (its workflow would release `main` under a new number instead, code he may not have played). An alpha run doesn't need it.
- The repo exactly at `main`, with tags: `git fetch --tags origin main && git status --porcelain` (must print nothing; otherwise commit or stash your own work first) `&& git checkout --detach origin/main`. Do this again after any pull request this run merges.
- `pip install lupa pillow==13.0.0`; node with Playwright for cards (the cloud container has it).

## 1. Start: Holger's part, all at once

Right after his message, before any pull request, card or write, check all of these, in parallel where you can:

- **Version, merge rule and upload key**: `python scripts/curseforge_page.py preflight <number> <stage>` (after the fetch of What you need). It prints three lines and exits 1 when one is missing:
  - *Version*: the **played** version (`<number>-alpha`) and the **target** (the played version itself for alpha, `<number>` for stable). The target tagged already means an earlier run promoted it (or the upload failed after the promotion): skip step 7, and run `ready` on the target instead of the played version. A version with no tag is Holger's to answer. A newer version out is no problem (Holger, 12 Dec 2026): the stable version is the played alpha's code; say in the start check's line which newer alphas it leaves out.
  - *Merging*: the repo's permission rule for the merge call is in `.claude/settings.json` on `main` (`MERGE_RULE` in the script), so auto mode doesn't stop each merge of this run with a card.
  - *Upload key*: the proxy can't list secrets, so the Upload to CurseForge runs tell: the newest run that got to its "Check the version and the token" step got past it, or no run ever failed on `CF_API_KEY`. Missing: ask him to add it (repository Settings, Secrets and variables, Actions, `CF_API_KEY`, a token from his CurseForge author account).
- **The self test on the played code.** `list_devices`; his `_forever_` folder approved once is used again (ask for folder access with `device_request_folder_access` only when none is approved; find the folder with `device_list_dir`). Stage `WTF/Account/<account>/SavedVariables/AllSet-Tests.lua` (`device_stage_files`) and run `python scripts/curseforge_cards.py --played <staged AllSet-Tests.lua> <target>`. Exit 0 (the last self test ran on that number's code: a run on 198-alpha counts for 198): nothing to ask. Exit 1 prints the version and time the run was on: ask him to play it: "In game, in a party, on <played>: `/allset-tests screenshot`, then `/reload`." Whether the alpha played well is no separate question: his message is the go (Holger, 8 Dec 2026).
- **CurseForge sign-in**: step 2's read answers (not HTTP 401, no sign-in page).

Work out the highlights (The highlights, above) while the checks run. Then **one** message to Holger: "I have everything for <target>. Before I start, this is how I'd present AllSet:" with the highlights, ending "Go, or tell me what to change. After that you can leave." when nothing is missing, or every missing item in one list (each with what he does) above the highlights when something is. The run starts when he answers with his OK and nothing is missing; check again only what was missing (the self test: `--played` again, and when it still names another version, show him that line once; failing twice, stop).

## 2. Read the live page

Open `https://authors.curseforge.com/#/projects/1846214/general` in the built-in browser and run the whole of `curseforge/read_live.js`, unchanged, with `Claude_Browser__javascript_tool`. It returns one JSON string, `{"payload": …, "sha256": …}`: write it unchanged to `/tmp/deploy/live.json`. Every command that reads the file checks the sha256 and refuses a file that lost or changed a character on the way (exit 2): run the script again and save it again, once; failing twice, stop and say so.

The payload holds the summary, categories, license, source link, relations, the description's HTML, the gallery with each image's id, and the last 20 files with their release type, status and game versions.

## 3. Is the version ready

```
python scripts/curseforge_page.py check
python scripts/curseforge_page.py ready <played> --live /tmp/deploy/live.json --download
```

For a stable version the target has no tag yet, so `ready` runs on the played version (the same code; its file type note says the played label: the target's is the one that counts, and an "Already uploaded" note about the played version doesn't count: only the target's does). After the promotion, step 7 runs `ready <target>` again. `check` must say `curseforge/ is fine.`; if not, fix `curseforge/` (Fix and run again). A version without its `## <version>` heading in `CHANGELOG.md`, or whose GitHub zip doesn't download or doesn't say that version, is a failed release: a release still uploading, look again every 2 minutes, for up to 15 minutes; then read its Release runs and fix it (Fix and run again). Its notes go into the final reply:

- the CurseForge file type (`-alpha` alpha, no label release) and the game version the file should get (from the tag's `## Interface`);
- what is on CurseForge now; **"Already uploaded"** means an earlier run uploaded this version: skip step 8 and the promotion, never upload it again: the run brings only the page in step;
- **"Relations: … doesn't send …"**: that tag's `.pkgmeta` predates the relations, so step 9 sets them on the file's page by hand;
- **"Media: … is out of date"**: a gallery card that doesn't show this version's UI (step 4). "Media: every gallery card shows <version>'s UI" means the gallery is up to date.

## 4. Media up to date

Every gallery card must show the UI of the version being deployed (Holger, 6 Dec 2026: "checks if the media is all up-to-date"). `gallery.json` records for each card `madeFrom`, the version its screenshot was taken on, and `liveFrom`, the version of the copy on the page. `ready` names a card as out of date when it isn't made yet (a new card a feature's pull request added to `coverage.json` and `gallery.json`, until this step makes it), when its `madeFrom` is missing or unknown, or when the files that draw its screen (`SHOTS` in `scripts/curseforge_page.py`: that screen's golden pictures and `Media/`) changed between `madeFrom` and the version. Add to them every card the agreed highlights need (step 1): a highlight without a card gets a new one in `gallery.json` (kicker, headline, lead, the screen that shows it) and `coverage.json`, written for a newcomer like the description, and the cards are put in the highlights' order. No card out of date or needed: skip to step 5. Otherwise make those cards, and only those, from the self test of step 1 (it takes a screenshot of every screen on its screen list, `AllSet-Tests/Screens.lua`, and a test checks each card's screen is on that list: the Details tab with its columns' and headers' hovers, and in a group the group frames):

1. Its screenshots taken after the update count even when the saved run is older, given by hand with `--shot`.
   A run alone keeps the screens an earlier run of the same version took in a group (`AllSetTests.earlier`), so the badges card still comes from the group run.
2. List `Screenshots/` with `device_list_dir`, write the names to `/tmp/deploy/names.txt`, run `python scripts/curseforge_cards.py --needed <staged AllSet-Tests.lua> /tmp/deploy/names.txt` and stage only the names it prints (the cards' screens only, out of the 80 to 120 screenshots a run takes). Staging keeps the folders, so the staged `_forever_` copy has `WTF/` and `Screenshots/` side by side.
3. `python scripts/curseforge_cards.py --run <staged _forever_ folder> --only <the out-of-date cards>` writes them into `curseforge/images/` and names every card it couldn't make and why. Set each new card's `madeFrom` in `gallery.json` to the played version (a stable version's code is its alpha's); run `ready` again until no card it can make is out of date.
4. Read each card before anyone else sees it: the screenshot sharp, nothing cut off, the words not covering it, and **no player's name or anything private**. The cards cover every name the self test placed (group frames, the Details tab's column headers) with an invented fun name on a yellow marker stripe, the same one for a player on every card (Holger, 8 Dec 2026, `refine/deploy-unattended/marker-names.png`); the game's names over players are off while the self test takes its shots. A card whose screen has a name the self test couldn't place isn't made (`--run` names it). Never a question to Holger: a card cut off is made again or its card fixed (Fix and run again). A readable name left on a card (whole or any part, such as a last name beside a covered first name) means the self test placed it wrong: fix it in this run, never as a follow-up for Holger, in `AllSet-Tests/PlayerNames.lua` with a test that fails without it (Fix and run again; it makes a new alpha, and that is no reason to ask: Holger, 14 Dec 2026; the 291 run's last names, PR for 291's cards, 12 Dec 2026). His saved self test ran the old code, so this run's cards get the stripe by hand, `--only <that card> --hide X,Y,W,H,<the name>` (pixels on the finished card), and are made again; the final reply names the fix. A card that can't be made without a name isn't used in this run (its old copy stays on the page, `madeFrom` unchanged) and is named in the final reply. Open a pull request with the cards (step 5's description change may go in the same one), merge it through the merge queue once CI is green, and check out the new `main` (What you need). That merge changes no add-on file, so it doesn't stop the promotion.

## 5. The diff and the description

```
python scripts/curseforge_page.py diff /tmp/deploy/live.json
```

Every difference between `curseforge/` and the live page, each with where it is set in the console (General, Description, License, Source, Default Relations, Media): the description as changed lines (`-` live, `+` repo) and changed links; gallery images to upload or retitle; then, apart, what is left alone. A line "relations read_live.js can't read" stops the run: the console answered relations in a shape the script doesn't know; update `read_live.js` (its `raw` shows the shape) and its tests in a pull request first.

Then the description's content, which `diff` can't judge. **The skill owns the description's wording** (Holger, 8 Dec 2026: asked whether it should mention Pawn upgrades in Condition, "that's the skill's decision"). Read `CHANGELOG.md` and the merged pull requests (`gh api` on the commits and pulls since the tag of the version on CurseForge now, `ready`'s "On CurseForge now"; a first deployment reads from the start), and check `curseforge/description.md`, `page.json`'s summary and the gallery's titles against every change for players in that range: a line that is now untrue (such as "Durability and age both count" after Pawn upgrades joined Condition), a new thing players can do that the description leaves out, a command added or gone (a test checks the commands against `Core.lua`). Then bring the presentation in line with the agreed highlights (step 1): the description leads with them in their order, each section saying what it does for the leader, and the summary leads with the first; supporting features follow. Decide what needs updating and write it yourself, by the design rules and `curseforge/README.md`: what AllSet does for a leader new to it, in the page's own words, never what changed or when, no version lists, nothing the page's `notOnPage` rules out. Change nothing that neither the changes nor the highlights touch. Put it in a pull request (merge queue), check out the new `main` and run `diff` again. Holger reads the changed lines in the final reply, as information. Nothing to update: say so in one line.

**Only what a player can open** (25 Dec 2026). List every window, button and hover that `curseforge/description.md`, `docs/site/index.html` and the gallery's cards show or name, in the text and where a read of the visible text doesn't look: the page's `alt`, `data-cap` and `aria-label` texts, the sections the hero's links lead to, each card's `title`, `lead`, `description` and `shot` in `gallery.json` (a picture shows the window of the screen it is made from), and the spots of `scripts/site.py` (`HOVER`, `MEASURED_ON`) with the sections they open. Search all of them for "panel", "tab", "window", "click", "point at", "hover" and "bar", because a window named in one word gets read past (the dry run of 25 Dec 2026 on 384-alpha read the visible text and missed "Your own details panel" in an `alt` and a `data-cap`, and took "your own panel" for fine: players read "the AllSet window", "Details" and "Dungeons", and "panel" is a name for building, CLAUDE.md). For each, find in the played version's code (`git show <played>:<file>`) the way a player gets there with the default settings: the click, key, command or tab, followed from the event to the window's show call. The self test's screenshot, a test and the screen list are no proof: they open windows by themselves. Pull request 525 took the last way into the old details panel, the self test went on photographing it, and 380's page went up describing a window nobody could open. What nobody can open is rewritten or taken off, in the description and on the website, and its card is made again (step 4) from the screen that replaced it; when nothing replaced it, the card goes, and a highlight that stood on it is named in the final reply. Its fix goes in the same pull request. The final reply says in one line how many places were checked and which had to change.

Add what the diff can't see: the issue tracker link (legacy settings, `page.json`'s `issuesUrl`), checked by opening the console's Issues settings.

### The website

AllSet's website (https://allset-forever.pages.dev/, `docs/site/`, `docs/RELEASING.md` "The website") draws on the same material, so it follows every deploy (Holger, 14 Dec 2026, flow: https://claude.ai/artifact/DMbmVuVPQWE9NvFzs3zPdS). Its screenshots are cut from the cards in `curseforge/images/`, its phrases and commands read from the Lua, and its release link is always the newest stable: those follow by themselves. Its text and three things on the cards don't, and this run brings them in step, in the same pull request as the cards and the description (no merge of its own; the merge to `main` publishes the site through the Website workflow):

- **The text.** Read `docs/site/index.html` against the same changes and highlights as the description. **The skill owns the site's wording too**, by the same rules (design rules, no versions, nothing `notOnPage` rules out). Unlike the CurseForge page, the site keeps its own order of sections: it is written for the player a leader sent the link to, first. Rewrite a line the changes made untrue, add what a new highlight does to the section it belongs to, and change nothing else.
- **A card the site doesn't show.** `python scripts/site.py build` names every gallery card neither on the page nor in `LEFT_OUT` (`scripts/site.py`): a card this run added for a highlight gets its picture (`SHOTS`) and a section or a place in one, in the site's order; a card that only suits CurseForge goes into `LEFT_OUT` with why.
- **Spots measured on a card.** The hero's four hover areas (`index.html`, in % of 09-party's screenshot) and the readiness hover's cut (`HOVER`, on 06-readiness) sit on fixed places of those cards. When this run made one of them again, the build names it: look at the new card's screenshot, measure the spot again (each hero area covers its rows of the party panel: the readiness phrases, the not-ready rows, the quests, the gear), and set that card's version in `MEASURED_ON`.

`python scripts/site.py build && python scripts/site.py browse` must say fine, and `python tests/run_tests.py site_tests` pass, before the pull request; nothing to change: say so in one line. Keep the changed site lines for the final reply.

## 6. Before the first write

No card and no message (Holger, 8 Dec 2026: with a saved self test he hears nothing between his OK on the highlights and the final reply). Read the live page again (step 2) and run `diff` again: the run writes what `diff` says then, which is `curseforge/` on `main`. Keep for the final reply: the description lines you changed and why (one line each), the cards made again, the readiness notes.

## 7. Promote (stable only)

Skip for an alpha. **First the summary** (Holger, 9 Dec 2026): count the target's changes since the last stable version as the changelog window counts them (`python -c "import sys; sys.path.insert(0, 'scripts'); import release_notes as r; print(len(r.stage_changes(open('CHANGELOG.md').read(), '<played>')))"`, the played alpha's stage). More than 8 and no `summaries/<target>.md`: write it from every change since the last stable version (`CHANGELOG.md`, the headings since that version), for a player who skipped every alpha: 5 to 8 lines `- **Headline.** Text.`, what AllSet does now that it didn't before, at most 150 characters of text each, no version number, no self test, by the design rules in CLAUDE.md (`summaries/README.md`). `python scripts/release_notes.py check` passes it. Open a pull request with that file alone and merge it through the merge queue (it changes no add-on file, so it makes no version; the hold's own-fix exception below covers it when the hold is already on). The Release workflow refuses to promote a version with more than 8 changes and no summary, and tags nothing ("<target> has N changes since the stable version before it and no summary"): the fix is this pull request, then dispatch again. 8 changes or fewer: no summary, the stage shows its plain list.

Then ask the coordinator (`message_coordinator`) to hold the merge queue until the promotion's release is out, so no merge moves `main` while it tests and pushes, and wait for its go. Note the time, then:

```
gh api -X POST repos/holgua/wow-forever-addon-allset/actions/workflows/release.yml/dispatches \
  -f ref=main -f 'inputs[phase]=stable' -f 'inputs[version]=<played>'
gh api 'repos/holgua/wow-forever-addon-allset/actions/workflows/release.yml/runs?event=workflow_dispatch&per_page=5' \
  --jq '.workflow_runs[] | [.id, .created_at, .status, .conclusion, .display_title] | @tsv'
```

Take the run created after the dispatch and look again every minute or two until it ends. **Refused or red** (the 229 run: twice, on changelog tests, PRs 308 and 309): Fix and run again, while this run still holds the queue: its own fix pull request merges with the coordinator's go as the one exception to the hold, then dispatch again with the same `<played>`. A refusal that only Holger can answer (its stable version already out, or no such tag) ends the run with that line to him, and the queue is freed. Never dispatch with another version or re-tag; `release.yml` only through a late stop's card. Green: the run tagged the target and started a second Release run on the tag, which builds and uploads the zip to GitHub Releases. Then `ready <target> --live /tmp/deploy/live.json --download`, every 2 minutes for up to 15 minutes, until it has no problems (its `## <target>` heading says "The same as <played>"); then tell the coordinator the queue is free. Still failing after 15 minutes: read the Release run on the tag and Fix and run again (a rerun of that tag's build, `gh api -X POST repos/holgua/wow-forever-addon-allset/actions/runs/<id>/rerun-failed-jobs`, once its cause is fixed). The target is on GitHub now and stays (versions only go up); a later run deploys it without promoting again.

Then the install scripts on real macOS and Windows (Holger, 8 Dec 2026: the real macOS and Windows jobs run only when started by hand, never on a change to the scripts; after every release the install tests run on Linux machines only, and this dispatch is the real check before a stable release). Start the **Install scripts** workflow on `main` and go on with step 8 while it runs:

```
gh api -X POST repos/holgua/wow-forever-addon-allset/actions/workflows/install-scripts.yml/dispatches -f ref=main
gh api 'repos/holgua/wow-forever-addon-allset/actions/workflows/install-scripts.yml/runs?event=workflow_dispatch&per_page=3' \
  --jq '.workflow_runs[] | [.id, .created_at, .status, .conclusion] | @tsv'
```

Look at the run created after the dispatch every few minutes, for up to 45 minutes (a Mac can wait long for a free machine; **Retry when no runner** reruns a job that got none). Green: say so in the final reply. Red: quote its `FAIL` lines (the failed job's log) to Holger in one line; it doesn't stop the deployment, since CurseForge players don't use the install scripts, and the fix is the next alpha.

## 8. Upload the file

Note the time, then:

```
gh api -X POST repos/holgua/wow-forever-addon-allset/actions/workflows/curseforge.yml/dispatches \
  -f ref=main -f 'inputs[version]=<version>'
gh api 'repos/holgua/wow-forever-addon-allset/actions/workflows/curseforge.yml/runs?event=workflow_dispatch&per_page=5' \
  --jq '.workflow_runs[] | [.id, .created_at, .status, .conclusion, .display_title] | @tsv'
```

Take the run created after the dispatch and look again every minute or two, in the same turn, until it ends. The **Upload to CurseForge** workflow builds that tag's zip, runs the tests and uploads it with the changelog from `CHANGELOG.md`, the release type from the label, the game version WoW Forever (the packager maps interface 16xxx to Forever) and the tag's `.pkgmeta` relations. Red: read the failed step's log (`gh api repos/holgua/wow-forever-addon-allset/actions/runs/<id>/jobs`) and Fix and run again: dispatch it again for the same version once the fix is merged, only when the run failed before its upload step and `read_live.js` doesn't list the version. A missing `CF_API_KEY` ("The CF_API_KEY repository secret is missing") means the secret went away since step 1: ask Holger in one line to add it again, and carry on when he says so.

## 9. Bring the page in step

For each change `diff` lists, one console page at a time, in this order; after each save run `read_live.js` again and `diff` until that change is gone:

- **General** (`#/projects/1846214/general`): Summary, Main category, Additional categories, Enable Project Pages. Save.
- **Description** (`#/projects/1846214/description`): the editor in Markdown (the type list above it; "Discard changes" sets it back to WYSIWYG); replace the whole text with `curseforge/description.md`, save. The editor is ProseMirror: click into it, press cmd+a with the `computer` tool, then dispatch a `paste` `ClipboardEvent` whose `DataTransfer` holds the Markdown as `text/plain` on the focused editor (a selection made in JavaScript isn't the editor's, and the paste then lands in front of the old text). A Description line that stays in `diff` after that is the editor's rendering: don't save again, and list both lines in the final reply.
- **License** (`#/projects/1846214/license`): License, Distribution. **Source** (`#/projects/1846214/source`): GitHub, `page.json`'s `sourceUrl`. **Default Relations** (`#/projects/1846214/default-relations`): each relation of `page.json`, the project found by its slug (its page is `curseforge.com/wow/addons/<slug>`; search the dialog by the project ID that page shows, since a name search lists dozens), its type. Each saved on its own page.
- **Issues** (legacy settings, from the console's Issues link): External, `issuesUrl`.
- **The file's relations**, only after a "Relations" note in step 3: on the new file's page in the console (Files), add Pawn and Questie as optional dependencies.
- **Media** (`#/projects/1846214/media`): a new image from GitHub at the commit `main` is on, so no cache serves an old one: `https://raw.githubusercontent.com/holgua/wow-forever-addon-allset/<commit SHA>/curseforge/<file>`. In the page, fetch it, make a `File`, set the upload input's files with a `DataTransfer` and fire `input` and `change`. "Add media" makes its file input only when "Upload or Drag Image" is clicked: wrap `HTMLInputElement.prototype.click` once so that click sets the file instead of opening the file dialog, then click the tile with the `computer` tool. The upload is titled by its file name: set title and description by clicking the new image. If the page refuses the fetch or ignores the file, copy the image to Holger's computer instead (`device_commit_files` into a connected folder) and choose it in the upload dialog with the browser's `computer` tool. Then its title and description from `gallery.json`; the featured one as featured. A changed title or description: edit that image. A card `diff` lists as "replace" (made again since the page's copy, `madeFrom` differs from `liveFrom`): upload the new one with the same title and description, then delete the old image by the id the note names (the console's delete on that image). The hero is drawn, has no card and no `madeFrom`, so `diff` can't see a new drawing: when `git log` shows `curseforge/images/01-hero.png` changed since the last deploy (redrawn 8 Dec 2026 without "and raids"), replace it the same way, featured, before the rest. A new upload goes last in the gallery: after every upload, put the gallery in `gallery.json`'s order with Reorder gallery (drag, Done; the console saves at once, the order shows about a minute later), and `diff` lists an "order" line until it matches. Afterwards set each new image's id (from `read_live.js`) as `liveId` and its `liveFrom` to its `madeFrom` in `gallery.json` in a small pull request, so later diffs match it by id and see it is current.

## 10. Checks after publishing

Each one gets a line in the final reply, ✓ or what is wrong:

1. `read_live.js` again: the new file is listed with the release type of its label and the game version from step 3 (another or none is wrong: set it on the file's page and say so); `diff` shows nothing left but what is left alone.
2. The file's page in the console (Files): Pawn and Questie under Relations, the changelog shows.
3. The public page `https://www.curseforge.com/wow/addons/allset` read as text: the summary, the description's headings, the gallery's count; its Files tab lists the version once CurseForge approved it.
4. The website, when this run's pull requests touched `docs/site/` or `curseforge/`: the **Website** run on that merge is green (`gh api "repos/holgua/wow-forever-addon-allset/actions/workflows/pages.yml/runs?branch=main&per_page=3"`; red: Fix and run again, a change to `pages.yml` is a late stop), then https://allset-forever.pages.dev/ opened in the Claude app's browser (this container can't reach pages.dev): the hero's screenshot is this run's party card, each hover area outlines its rows, the changed lines read as merged. The run's own "Check the published site" step already proved the live page is this build with its headers; a red one there with "no answer" or a 401/403 from Cloudflare means the token: Holger makes a new one (`docs/RELEASING.md`, "The website"), a late stop.
5. CurseForge reviews every file before it shows. Not approved yet: `send_later` in 30 minutes, then 2 hours, then 8 hours, each message saying "deploy check <n> of 3: is <version> (file id <id>) approved on CurseForge? Read the live page with curseforge/read_live.js and check its status". Still waiting after the third, tell Holger it waits on CurseForge's review and stop checking. A file CurseForge rejects is a late stop (never the same version again).

Final reply, under 80 words, the first message since "You can leave" unless a late stop happened: the version and its file type (for a stable version, the alpha it was promoted from), a link to the public page, what changed on the page and on the website, the checks, the cards made again (attach the PNGs), each fix this run made (its pull request and what failed), any card not used, anything still waiting.

## Changing this skill

It lives in the repo: change it in a pull request like any other file, with its scripts' tests (`tests/curseforge_tests.py`).
