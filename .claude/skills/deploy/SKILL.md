---
name: deploy
description: Deploy an AllSet version Holger names to CurseForge end to end - upload the file, bring the CurseForge page in step with curseforge/ (description, summary, categories, links, relations, gallery), check it after publishing. Use when Holger asks to put, upload, publish or deploy a version on CurseForge, or to update the CurseForge page. Not for making a beta or stable version or for GitHub Releases.
---

# Deploy an AllSet version to CurseForge

Takes one version that is already on GitHub Releases to CurseForge, and brings the CurseForge page in step with `curseforge/` on `main`. Decided by Holger on 6 Dec 2026; the plan and his decisions: https://claude.ai/artifact/MtbS7qLWcnNp9DUGt69dtD. A page update without a new file is the same run with "Only the page changes" on the card.

## Rules that never bend

- **Holger names the version.** Never pick, suggest-and-start, or "upgrade" one. No version named in his own message in this thread: ask for it and stop. Making a beta or stable version first is his call too (`docs/RELEASING.md`, Release workflow with the phase he names); this skill doesn't do it.
- **One approval card, then nothing else live without asking.** Every upload and every saved change on the page waits for the one `request_decision` card of step 5. Anything new after his OK (a new difference, a failed step, another file type) is a new card.
- **CurseForge only.** No Wago, no WoWInterface, no WowUp (Holger, 6 Dec 2026).
- **Read through the console's endpoints, write only through its forms.** `curseforge/read_live.js` reads; every change is made on the authors console's own pages, as Holger would, so he can watch it in the Claude app's browser. Never `fetch` a write (`POST`, `PUT`, `PATCH`, `DELETE`) to `/_api/`.
- **Left alone unless Holger says so in this thread:** Unlisted, Allow Comments, the project's name and slug, the logo, members, the author name, donation and social links, and any gallery image `curseforge/gallery.json` doesn't list (name it on the card, never delete it). `diff` lists the first three apart, as "Left alone"; they are never part of an approval.
- **The repo comes first.** The page is changed to match `curseforge/` on `main`, never the other way round. A change to the text, settings or images goes into `curseforge/` in a pull request first (merged through the coordinator's merge queue), then this skill brings it onto the page.
- Sign-in, two-factor codes and captchas are Holger's. Signed out (`read_live.js` fails with HTTP 401, or the console shows a sign-in page): ask him to sign in in the Claude app's browser, and stop.

## What you need

- Holger's computer connected to the thread with the Claude app's built-in browser (`mcp__remote-devices__Claude_Browser__*`), signed in to CurseForge. Missing: `connect_device` with purpose `browser` once, then end the turn.
- The repo exactly at `main`, with tags: `git fetch --tags origin main && git status --porcelain` (must print nothing; otherwise commit or stash your own work first) `&& git checkout --detach origin/main`. Do this again after any pull request this run merges (step 4).
- `pip install lupa pillow==13.0.0`; node with Playwright for cards (the cloud container has it).

## 1. Read the live page

Open `https://authors.curseforge.com/#/projects/1846214/general` in the built-in browser and run the whole of `curseforge/read_live.js`, unchanged, with `Claude_Browser__javascript_tool`. It returns one JSON string, `{"payload": …, "sha256": …}`: write it unchanged to `/tmp/deploy/live.json`. Every command that reads the file checks the sha256 and refuses a file that lost or changed a character on the way (exit 2): run the script again and save it again, once; failing twice, stop and say so.

The payload holds the summary, categories, license, source link, relations, the description's HTML, the gallery with each image's id, and the last 20 files with their release type, status and game versions.

## 2. Is the version ready

```
python scripts/curseforge_page.py check
python scripts/curseforge_page.py ready <version> --live /tmp/deploy/live.json --download
```

`check` must say `curseforge/ is fine.`; if not, fix `curseforge/` in a pull request first. `ready` stops the deployment for a version without a tag, without its `## <version>` heading in `CHANGELOG.md`, or whose GitHub zip doesn't download or doesn't say that version: tell Holger what failed in one line (a release still uploading: try again in a few minutes, once). Its notes go on the approval card:

- the CurseForge file type (`-alpha` alpha, `-beta` beta, no label release) and the game version the file should get (from the tag's `## Interface`);
- what is on CurseForge now; **"Already uploaded"** means an earlier run uploaded this version: skip step 6, never upload it again, and offer only the page changes;
- **"Relations: … doesn't send …"**: that tag's `.pkgmeta` predates the relations, so step 7 sets them on the file's page by hand;
- **"Media: … is out of date"**: a gallery card that doesn't show this version's UI (step 3). "Media: every gallery card shows <version>'s UI" means the gallery is up to date.

## 3. Media up to date

Every gallery card must show the UI of the version being deployed (Holger, 6 Dec 2026: "checks if the media is all up-to-date"). `gallery.json` records for each card `madeFrom`, the version its screenshot was taken on, and `liveFrom`, the version of the copy on the page. `ready` names a card as out of date when it isn't made yet, when its `madeFrom` is missing or unknown, or when the files that draw its screen (`SHOTS` in `scripts/curseforge_page.py`: that screen's golden pictures, `Chat.lua` for the chat line, and `Media/`) changed between `madeFrom` and the version. No card out of date: skip to step 4. Otherwise make those cards again, and only those:

1. Ask Holger in one message: in game, in a party, `/allset selftest`, then `/reload`. The self test takes every screenshot the cards need, the `/allset` chat line included (the Chat screen, only in a group). Wait for his reply. When he already says the self test ran on this version, skip the ask; a saved run from an older version (no `/reload` after the update) doesn't count, but its screenshots taken after the update do, given by hand with `--shot`.
2. `list_devices`; find his `_forever_` folder with `device_list_dir` and ask for it once with `device_request_folder_access`. Stage `WTF/Account/<account>/SavedVariables/AllSet.lua` (`device_stage_files`). List `Screenshots/` with `device_list_dir`, write the names to `/tmp/deploy/names.txt`, run `python scripts/curseforge_cards.py --needed <staged AllSet.lua> /tmp/deploy/names.txt` and stage only the names it prints. Staging keeps the folders, so the staged `_forever_` copy has `WTF/` and `Screenshots/` side by side.
3. `python scripts/curseforge_cards.py --run <staged _forever_ folder> --only <the out-of-date cards>` writes them into `curseforge/images/` and names every card it couldn't make and why. Set each new card's `madeFrom` in `gallery.json` to the version; run `ready` again until no card it can make is out of date.
4. Read each card before anyone else sees it: the screenshot sharp, nothing cut off, the words not covering it, and **no other player's name or anything private** (party members' names show in the details panel's side tabs and header): if there is one, ask Holger before going on. Show the cards to Holger in the thread (attach the PNGs), open a pull request with them, merge it through the merge queue once CI is green, and check out the new `main` (What you need).

## 4. The diff

```
python scripts/curseforge_page.py diff /tmp/deploy/live.json
```

Every difference between `curseforge/` and the live page, each with where it is set in the console (General, Description, License, Source, Default Relations, Media): the description as changed lines (`-` live, `+` repo) and changed links; gallery images to upload or retitle; then, apart, what is left alone. A line "relations read_live.js can't read" stops the run: the console answered relations in a shape the script doesn't know; update `read_live.js` (its `raw` shows the shape) and its tests in a pull request first.

Add what the diff can't see: the issue tracker link (legacy settings, `page.json`'s `issuesUrl`), checked by opening the console's Issues settings.

## 5. The one approval card

Post one message: the version and file type, the readiness notes, then the diff's list. Then one `request_decision` card: "Deploy <version> to CurseForge with these page changes?", options "Deploy all" (recommended), "Only the file", "Only the page changes", "Stop" (with "Already uploaded": "Page changes" and "Stop" only). Wait for his choice; do nothing live meanwhile.

Approval can come hours later. Before the first write, read the live page again (step 1) and run `diff` again: anything that differs from what the card showed is a new card.

## 6. Upload the file

Note the time, then:

```
gh api -X POST repos/holgua/wow-forever-addon-allset/actions/workflows/curseforge.yml/dispatches \
  -f ref=main -f 'inputs[version]=<version>'
gh api 'repos/holgua/wow-forever-addon-allset/actions/workflows/curseforge.yml/runs?event=workflow_dispatch&per_page=5' \
  --jq '.workflow_runs[] | [.id, .created_at, .status, .conclusion, .display_title] | @tsv'
```

Take the run created after the dispatch and look again every minute or two until it ends (in the same turn; it takes a few minutes). The **Upload to CurseForge** workflow builds that tag's zip, runs the tests and uploads it with the changelog from `CHANGELOG.md`, the release type from the label, the game version WoW Forever (the packager maps interface 16xxx to Forever) and the tag's `.pkgmeta` relations. Red: read the failed step's log (`gh api repos/holgua/wow-forever-addon-allset/actions/runs/<id>/jobs`), tell Holger the cause in one line, stop. Never dispatch it twice for one version, never change the workflow without asking.

## 7. Bring the page in step

For each approved change, one console page at a time, in this order; after each save run `read_live.js` again and `diff` until that change is gone:

- **General** (`#/projects/1846214/general`): Summary, Main category, Additional categories, Enable Project Pages. Save.
- **Description** (`#/projects/1846214/description`): the editor in Markdown (the type list above it; "Discard changes" sets it back to WYSIWYG); replace the whole text with `curseforge/description.md`, save. The editor is ProseMirror: click into it, press cmd+a with the `computer` tool, then dispatch a `paste` `ClipboardEvent` whose `DataTransfer` holds the Markdown as `text/plain` on the focused editor (a selection made in JavaScript isn't the editor's, and the paste then lands in front of the old text). A Description line that stays in `diff` after that is the editor's rendering: show Holger both lines instead of saving again.
- **License** (`#/projects/1846214/license`): License, Distribution. **Source** (`#/projects/1846214/source`): GitHub, `page.json`'s `sourceUrl`. **Default Relations** (`#/projects/1846214/default-relations`): each relation of `page.json`, the project found by its slug (its page is `curseforge.com/wow/addons/<slug>`; search the dialog by the project ID that page shows, since a name search lists dozens), its type. Each saved on its own page.
- **Issues** (legacy settings, from the console's Issues link): External, `issuesUrl`.
- **The file's relations**, only after a "Relations" note in step 2: on the new file's page in the console (Files), add Pawn and Questie as optional dependencies.
- **Media** (`#/projects/1846214/media`): a new image from GitHub at the commit `main` is on, so no cache serves an old one: `https://raw.githubusercontent.com/holgua/wow-forever-addon-allset/<commit SHA>/curseforge/<file>`. In the page, fetch it, make a `File`, set the upload input's files with a `DataTransfer` and fire `input` and `change`. "Add media" makes its file input only when "Upload or Drag Image" is clicked: wrap `HTMLInputElement.prototype.click` once so that click sets the file instead of opening the file dialog, then click the tile with the `computer` tool. The upload is titled by its file name: set title and description by clicking the new image. If the page refuses the fetch or ignores the file, copy the image to Holger's computer instead (`device_commit_files` into a connected folder) and choose it in the upload dialog with the browser's `computer` tool. Then its title and description from `gallery.json`; the featured one as featured. A changed title or description: edit that image. A card `diff` lists as "replace" (made again since the page's copy, `madeFrom` differs from `liveFrom`): upload the new one with the same title and description, then delete the old image by the id the note names (the console's delete on that image). A new upload goes last in the gallery: after every upload, put the gallery in `gallery.json`'s order with Reorder gallery (drag, Done; the console saves at once, the order shows about a minute later), and `diff` lists an "order" line until it matches. Afterwards set each new image's id (from `read_live.js`) as `liveId` and its `liveFrom` to its `madeFrom` in `gallery.json` in a small pull request, so later diffs match it by id and see it is current.

## 8. Checks after publishing

Each one gets a line in the final reply, ✓ or what is wrong:

1. `read_live.js` again: the new file is listed with the release type of its label and the game version from step 2 (another or none is wrong: set it on the file's page and say so); `diff` shows nothing left of what was approved.
2. The file's page in the console (Files): Pawn and Questie under Relations, the changelog shows.
3. The public page `https://www.curseforge.com/wow/addons/allset` read as text: the summary, the description's headings, the gallery's count; its Files tab lists the version once CurseForge approved it.
4. CurseForge reviews every file before it shows. Not approved yet: `send_later` in 30 minutes, then 2 hours, then 8 hours, each message saying "deploy check <n> of 3: is <version> (file id <id>) approved on CurseForge? Read the live page with curseforge/read_live.js and check its status". Still waiting after the third, tell Holger it waits on CurseForge's review and stop checking.

Final reply, under 80 words: the version and its file type, a link to the public page, what changed on the page, the checks, anything still waiting.

## Changing this skill

It lives in the repo: change it in a pull request like any other file, with its scripts' tests (`tests/curseforge_tests.py`).
