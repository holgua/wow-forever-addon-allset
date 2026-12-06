---
name: deploy
description: Deploy an AllSet version Holger names to CurseForge, end to end - the file upload, the CurseForge page brought in step with curseforge/ (description, settings, relations, gallery), and the checks after publishing. Use only when Holger names the version to deploy.
---

# Deploy an AllSet version to CurseForge

Takes one version that is already on GitHub Releases to CurseForge, and brings the CurseForge page in step with `curseforge/` in the repo. Decided by Holger on 6 Dec 2026; the plan and his decisions: https://claude.ai/artifact/MtbS7qLWcnNp9DUGt69dtD

## Rules that never bend

- **Holger names the version.** Never pick, suggest-and-start, or "upgrade" one. No version named in his own message in this thread: ask for it and stop. A beta or stable version must exist first: making one is his call too (`docs/RELEASING.md`, Release workflow with the phase he names).
- **One approval card, then nothing else live without asking.** Every upload and every saved change on the page waits for the one `request_decision` card of step 4. Anything new found after his OK (a new difference, a failed step, a different file type) is a new card.
- **CurseForge only.** No Wago, no WoWInterface, no WowUp (Holger, 6 Dec 2026).
- **Read through the console's endpoints, write only through its forms.** `curseforge/read_live.js` reads; every change is made in the authors console's own pages, as Holger would, so he can watch it in the Claude app's browser. Never `fetch` a write (`POST`, `PUT`, `DELETE`) to `/_api/`.
- **Leave alone unless Holger says so in this thread:** Unlisted, Allow Comments, the project's name and slug, the logo, members, the author name, donation and social links, and any gallery image that `curseforge/gallery.json` doesn't list (name it on the card, never delete it).
- **The repo comes first.** The page is changed to match `curseforge/` on `main`, never the other way round. A change to the text, settings or images goes into `curseforge/` in a pull request first (merged through the coordinator's merge queue), then this skill brings it onto the page.
- Sign-in, two-factor codes and captchas are Holger's. Signed out (`read_live.js` says HTTP 401, or the console shows a sign-in page): ask him to sign in in the Claude app's browser, and stop.

## What you need

- Holger's computer connected to the thread with the Claude app's built-in browser (`mcp__remote-devices__Claude_Browser__*`), signed in to CurseForge. Missing: `connect_device` with purpose `browser` once, then end the turn.
- The repo at `main` with tags: `git fetch --tags origin main`.
- `pip install lupa pillow==13.0.0` for the tests; Playwright (node) for cards.

## 1. Read the live page

Open `https://authors.curseforge.com/#/projects/1846214/general` in the built-in browser, run the whole of `curseforge/read_live.js` with `Claude_Browser__javascript_tool` (wrap it as `JSON.stringify(await <the script>)` to get one string) and save the result as `/tmp/deploy/live.json`. It holds the summary, categories, license, source link, relations, the description's HTML, the gallery with each image's id, and the last 20 files with their release type, status and game versions.

## 2. Is the version ready

```
python scripts/curseforge_page.py ready <version> --live /tmp/deploy/live.json --download
python scripts/curseforge_page.py check
```

`ready` refuses a version without a tag, without its `## <version>` heading in `CHANGELOG.md`, whose GitHub zip doesn't download or doesn't say that version, or that is already on CurseForge. A refusal stops the deployment: tell Holger what failed in one line (a release still uploading: try again in a few minutes; once, not in a loop). `check` must say `curseforge/ is fine.`; if not, fix `curseforge/` in a pull request first.

Its notes go on the approval card: the CurseForge file type (from the version's label: `-alpha` alpha, `-beta` beta, none release), what is on CurseForge now, and whether the UI changed since then.

## 3. Screenshots, only when the UI changed

When `ready` says the UI changed (or can't tell), the gallery's cards get new screenshots (Holger, 6 Dec 2026: only then):

1. Ask Holger, in one message: in game, in a party, run `/allset selftest shots`, then `/reload`; and for `images/02-who.png` a screenshot of the `/allset` chat line with someone not ready (`take` in `gallery.json` says what). Wait for his reply.
2. Get the run: `list_devices`, then `device_list_dir`/`device_request_folder_access` for his `_forever_` folder (once), then `device_stage_files` for `WTF/Account/*/SavedVariables/AllSet.lua` and the run's files in `Screenshots/` (`python scripts/selftest_report.py <folder> --zip` names them).
3. `python scripts/curseforge_cards.py <staged _forever_ folder> --shot chat=<chat screenshot>` writes the cards into `curseforge/images/`. It names every card it couldn't make and why.
4. Look at each card (Read the PNG) before anyone else does: the screenshot sharp, nothing cut off, the words not covering it. Show them to Holger in the thread (attach the PNGs), open a pull request with them, and merge it through the merge queue once CI is green. The deployment goes on from the merged `main`.

No UI change: the gallery stays as it is; go on.

## 4. The diff and the one approval card

```
python scripts/curseforge_page.py diff /tmp/deploy/live.json
```

It lists every difference between `curseforge/` and the live page, each with where it is set in the console (General, Description, License, Source, Default Relations, Media), the description as changed lines (`-` live, `+` repo) and changed links. Add what it can't see: the issue tracker link (legacy settings, `page.json`'s `issuesUrl`), checked by opening the console's Issues settings.

Post it to Holger as one message: the version, its file type, the readiness notes, then the list. Then one `request_decision` card: "Deploy <version> to CurseForge with these page changes?", options "Deploy all" (recommended), "Only the file", "Only the page changes", "Stop". Wait for his choice; do nothing live meanwhile.

## 5. Upload the file

```
gh api -X POST repos/holgua/wow-forever-addon-allset/actions/workflows/curseforge.yml/dispatches \
  -f ref=main -f 'inputs[version]=<version>'
```

The **Upload to CurseForge** workflow builds that tag's zip, runs the tests and uploads it with the changelog from `CHANGELOG.md`, the release type from the label, game version WoW Forever (the packager maps interface 16xxx to Forever) and `.pkgmeta`'s relations (Pawn and Questie, optional). Follow its run with `gh api repos/holgua/wow-forever-addon-allset/actions/runs?event=workflow_dispatch&per_page=5` until it ends. Red: read the failed step's log, tell Holger the cause in one line, stop (never re-run it more than once, never change the workflow without asking).

## 6. Bring the page in step

In the console, for each change on the approved card, in this order, one page at a time; after each save, run `read_live.js` again and check that field now matches:

- **General** (`#/projects/1846214/general`): Summary, Main category, Additional categories. Save.
- **Description** (`#/projects/1846214/description`): the editor in Markdown; replace the whole text with `curseforge/description.md` (without its trailing newline), save. Afterwards `diff` must show no Description line; a difference that remains is the editor's rendering, so show Holger both lines rather than saving again.
- **License**, **Source** (Source code: GitHub, `page.json`'s `sourceUrl`), **Default Relations** (each `page.json` relation: search the slug, pick the project whose page is `curseforge.com/wow/addons/<slug>`, the type), each saved on its own page.
- **Issues** (legacy settings, from the console's Issues link): External, `issuesUrl`.
- **Media** (`#/projects/1846214/media`): a new image from its raw GitHub address on `main` (`https://raw.githubusercontent.com/holgua/wow-forever-addon-allset/main/curseforge/<file>`), put into the upload field in the page: fetch it, make a `File`, set the input's files with a `DataTransfer` and fire `change`; then its title and description from `gallery.json`; the featured image as featured. A changed title or description: edit that image. Then add each new image's id (from `read_live.js`) as `liveId` to `gallery.json` in a small pull request, so later diffs match it by id.

## 7. Checks after publishing

Each one gets a line in the final reply, ✓ or what is wrong:

1. `read_live.js` again: the new file is listed with the right release type, game version 1.60.1 or the live one, and its status; `diff` shows no difference left from the approved card.
2. The file's page in the console (Files): Pawn and Questie under Relations, the changelog shows.
3. The public page `https://www.curseforge.com/wow/addons/allset` read as text: summary, description headings, gallery count; the Files tab lists the version once CurseForge approved it.
4. CurseForge reviews every file before it shows. Not approved yet: `send_later` to look again in 30 minutes, then 2 hours, then 8 hours (each time `read_live.js`, the file's status); still waiting after that, tell Holger it waits on CurseForge's review and stop checking.

Final reply, under 80 words: the version and its file type, link to the public page, what changed on the page, the checks, anything still waiting.

## Changing this skill

It lives in the repo: change it in a pull request like any other file, with its scripts' tests (`tests/curseforge_tests.py`).
