# Releasing AllSet

Every merge to `main` that changes the add-on gets the next version (an alpha), built and published to GitHub Releases by itself. A version goes to CurseForge only when Holger names it (Holger, 6 Dec 2026: no automatic deployment of alphas or stable versions), through the deployment skill (`.claude/skills/deploy/SKILL.md`), which also brings the CurseForge page in step with `curseforge/`. The skill checks the description against what changed since the version on CurseForge, decides what to update and writes it itself, with no wording question for Holger (Holger, 8 Dec 2026); his go is for the version and its stage.

## One-time setup

1. **GitHub repository.** Public, containing this folder as its root (the `.toc` file at the top level).
2. **CurseForge project.** Done: project 1846214, slug `allset`, created 2 Dec 2026. Its name, summary, categories, license, description, gallery and relations are in `curseforge/` (see `curseforge/README.md`); change them there, the deployment skill brings them onto the page.
3. **Project ID.** Done (`AllSet.toc` says it). For a new project: copy the project ID from the project's page and add this line to `AllSet.toc`, then commit:
   ```
   ## X-Curse-Project-ID: 123456
   ```
   Without it the packager builds the zip but skips the CurseForge upload.
4. **API token.** Set (Holger, 6 Dec 2026). To renew: create a CurseForge API token in your CurseForge author account settings. In the GitHub repository go to Settings → Secrets and variables → Actions → New repository secret, name it `CF_API_KEY`, paste the token.

## Every release

Releases are automatic. Every merge to `main` that changes the add-on (any Lua file outside `tests/`, the files under `AllSet-Tests/` and `AllSet_Bosses/` included, `AllSet.toc`, `.pkgmeta` or `.github/workflows/release.yml`) is a new version. Changes to docs, tests, `README.md` or `changes/` alone don't make one.

1. In the pull request, don't touch `CHANGELOG.md` or any version. Add one changelog fragment, `changes/<PR number>-<slug>.md`, with one or two changelog lines and, last, the line `Notes: reread` once you have reread `## Notes` in `AllSet.toc` (the description in the game's AddOns list) and made it describe what AllSet does with the change. `changes/README.md` has the format; the tests fail on a fragment that doesn't follow it.
2. Merge it. The **Release** workflow tests `main`, picks the next version (one higher than the last tag, always an alpha), moves every fragment into `CHANGELOG.md` under it and deletes them, writes `Changelog.lua` from it for the changelog window (`/allset changelog`) and `CURSEFORGE_NOTES.md`, the CurseForge file page's notes (the version's summary when it has one, then its changes since the stable version before; `.pkgmeta`'s `manual-changelog`, kept out of the zip) (`scripts/release_notes.py`), commits that to `main` as "Release <version>", tags it and starts a second **Release** run on that tag, which builds the zip and uploads it to CurseForge and GitHub Releases. The first run runs the tests and luacheck before it tags; the second builds the zip without uploading, checks that the packaged `AllSet.toc` says the version and runs the tests again on the packaged folder (`python tests/run_tests.py .release/AllSet`: the simulated players load the add-on as players get it), and only then uploads (5 Dec 2026; until 8 Dec 2026 it also ran the tests on the tag's code first, which the first run had just tested). The same run builds AllSet-Tests' zip, `AllSet-Tests-<version>-forever.zip` (`python scripts/tests_zip.py build <version> --out .release-tests`; the packager leaves `AllSet-Tests/` out through `.pkgmeta` and wipes `.release`, so a script builds it), checks that each zip holds only its own add-on and that both tocs say the version (`tests_zip.py check`), runs the tests on both packaged folders (`ALLSET_TESTS_DIR`), and uploads it to the same GitHub release after AllSet's zip (8 Dec 2026). It never goes to CurseForge: it is the self test's add-on for testers, and the install scripts install both. If any of it fails, nothing is tagged or uploaded. Every change to `Media/` makes a version too. Two merges close together become one version when the first run tests `main` after the second landed; a run that finds `main` moved on while it tested starts a new run for `main` as it is now. A merge with no fragment gets "No change for players." under its version.
3. On CurseForge, check the new file is listed for game version **WoW Forever**. If it isn't, set it once by hand on the file, and set `-g` in `.github/workflows/release.yml` (see the comment there) so later uploads get it automatically.

**Versions** (Holger, 5 Dec 2026) are one number, one higher with every new add-on, with the phase as a label: `125-alpha`, `150`. The number never starts again. **Two stages, alpha and stable** (Holger, 8 Dec 2026: the beta stage was dropped; comparison in the project files, `release-stages/release-stages-options.png`). Every merge gets the next number as an alpha; a stable version is an alpha Holger played, promoted under its own number (Holger, 7 Dec 2026): 198-alpha, then 198, the same code twice. So a new number always means new code, and one number with another label is the same add-on: 196-alpha, 197-alpha, 198-alpha, 198, 199-alpha, 200-alpha, 200. Within one number, 198 is newer than 198-alpha. The one beta tag, `204-beta`, never shipped (its release run failed, 7 Dec 2026); it stays a tag (never re-tagged) and the scripts still sort it, but no workflow releases or uploads a beta. The tag is just the version and becomes the add-on's version. Versions until 5 Dec 2026 were `0.N-alpha` (from 0.2-alpha; 0.1 was the only release before the alpha channel); the count goes on from them, so the first single number is one higher than the last of them (0.130-alpha, then 131-alpha), and every single number is newer than every 0.N. `scripts/version.py` has the rules; the workflows and the install scripts use them.

| Phase | Version | Made by | CurseForge file type | Who gets it |
| --- | --- | --- | --- | --- |
| Alpha | `125-alpha` | every merge, automatically | Alpha | the install scripts; CurseForge app players with Release Type Alpha, for the alphas Holger uploads |
| Stable | `150` | Holger, by hand: 150-alpha promoted | Release | every CurseForge app player (the app's default) |

CurseForge reads only the label: "alpha" in the version makes an alpha file, none a release file (the BigWigs packager). A project with only alpha files is on the CurseForge website but not in the CurseForge app: the app lists AllSet once a release file has been approved, so the first stable version is also AllSet's first appearance in the app.

**Making a stable version** (Holger, 7 Dec 2026: one loop for every stable version and fix; straight from the alpha since 8 Dec 2026):

```
newest alpha ──> Holger plays it ──> good? ──yes──> Release: stable (198-alpha becomes 198)
     ▲                                 │                         │
     │                                 no                        a bug in the stable version
     └──────── a fix is merged <───────┴─────────────────────────┘
```

1. Play an alpha in game (`/allset-tests screenshot` passes, at least 2 players), usually the newest.
2. Actions → **Release** → Run workflow on `main`: phase **stable**, and the alpha you played (`198-alpha`). The release gets the same number without the label, and its changelog says "The same as 198-alpha, now as a stable version." **Any alpha can be promoted** (Holger, 12 Dec 2026: "i want to be able to select any version to go to stable"; until then only the newest): 291-alpha while 292-alpha is out, or an alpha older than the newest stable version. The stable version is always exactly the played alpha's code:
   - `main`'s add-on files are the played alpha's and it is the newest version: the "Release 198" commit on `main` is tagged, as for an alpha.
   - Otherwise (`main` has moved on): the run checks out the played alpha's tag beside `main`, writes the release notes there with `main`'s `scripts/release_notes.py` (`--root`), takes `summaries/<version>.md` and `main`'s release-notes tools and their tests (`scripts/release_notes.py`, `tests/release_notes_tests.py`, `tests/areas/changelog.py`; no add-on file) along, runs every test and luacheck on that tree too, and tags a commit of its own on top of the played alpha's tag ("Release 291 (the code of 291-alpha)"), not on `main`. `main` gets a commit with only the heading, placed by number (`release_notes.py place`: `## 291` below `## 292-alpha`, so the changelog window ends 291's stage there and 292-alpha starts the next one); its waiting fragments stay for its next alpha. Both commits and the tag go in one atomic push.
   - The install scripts take the highest number, so testers keep the newest alpha (292-alpha over 291). CurseForge app players get the stable file.
3. The Release run writes the new version's changelog first and runs every test on it before it commits, tags or pushes anything (since 7 Dec 2026), so a promotion whose tests fail is refused with nothing tagged. If a promotion's own release run fails all the same (as 204-beta's did, 7 Dec 2026: its commit and tag were pushed, then the tests of the tagged code failed, so it has no zip and never reached a player), its tag stays (never re-tag) but its heading comes out of `CHANGELOG.md` in the pull request that fixes the failure: `python scripts/release_notes.py unship 204` (only a stable version whose one line is "The same as ..."; it writes `Changelog.lua` too). Otherwise the changelog window would show a stage named after a version nobody got, and the next stable version would hold only the alphas since it. Then promote the fix's alpha.
4. If something is wrong, in your test or later in a stable version that's out: the fix is merged like any change, its alpha comes out by itself, and the loop starts again with that alpha. On CurseForge, archive the bad file.

The Release workflow refuses, with the reason, when:
- the version isn't an alpha, or there is no such tag;
- its stable version is already out ("198 is already out, so 198-alpha can't become 198").

A newer version no longer stops it (12 Dec 2026), and neither do add-on changes on `main` since the version played: they are simply not in the stable version, which is tagged on the played alpha's code (`scripts/version.py changed` decides which of the two ways above it takes).

Nothing is held back or reverted, and the button ships only code Holger played. Two promotions and a merge at once can't mix: the release pushes its commits and tag together and starts again on `main` as it is now when `main` moved on, where the checks above run again. From a Claude thread, only when Holger names the phase and the version:

```
gh api -X POST repos/holgua/wow-forever-addon-allset/actions/workflows/release.yml/dispatches \
  -f ref=main -f 'inputs[phase]=stable' -f 'inputs[version]=198-alpha'
```

**CurseForge uploads are paused** (since 2 Dec 2026): `CURSEFORGE: "off"` at the top of `.github/workflows/release.yml`, so releases go to GitHub Releases only (the install scripts keep working). Set it to `"on"` in a pull request to upload again; the next release after the merge goes to CurseForge.

**Uploading one version to CurseForge** while uploads are paused: Actions → **Upload to CurseForge** → Run workflow, and type the version (an existing tag such as `125-alpha`). It builds that version's zip with the same packager, runs its tests and uploads it to CurseForge only; the GitHub release and the tags stay as they are, and the file type follows the version (alpha or release). A Claude thread starts it with:

```
gh api -X POST repos/holgua/wow-forever-addon-allset/actions/workflows/curseforge.yml/dispatches \
  -f ref=main -f 'inputs[version]=125-alpha'
```

**Two folders in AllSet's zip** (Holger, 23 Dec 2026): `AllSet/` and `AllSet_Bosses/`, the bosses' texts, an add-on of its own that the game loads on demand. The packager moves it out of `AllSet/` (`move-folders` in `.pkgmeta`) and writes the same version into both; `tests_zip.py check` refuses a zip without it, with another file in it or with another version. The CurseForge app and the install scripts install both folders. AllSet-Tests stays a zip of its own.

**No name in the downloads** (Holger, 23 Dec 2026: "Out of the download only"). Right before the packager runs, the Release, Upload to CurseForge and Tests workflows take the maintainer's name out of the comments of the checkout's Lua files (`scripts/zip_names.py`; nothing is committed, every line keeps its number); `scripts/tests_zip.py build` does it for AllSet-Tests, and `tests_zip.py check` refuses a release whose zips still have it. The upload to CurseForge uses `main`'s script, so an older version is cleaned too.

Upload a version only when Holger asks for that version. The workflow is `.github/workflows/curseforge.yml`.

**New game clients** (Holger, 8 Dec 2026: back on, report only; it re-released by itself from 3 to 6 Dec 2026, until he decided every deployment is his). The **Game client check** workflow (`.github/workflows/client-check.yml`) runs every day at 06:17 UTC and asks Blizzard's version service which WoW Forever client is live (`https://us.version.battle.net/v2/products/wowf/versions`, no login). A new build of the same version does nothing. A version whose interface number is above the one in `AllSet.toc` (1.61.0 is 16100: the first three parts of the version, two digits each after the first) opens a GitHub issue "WoW Forever 1.61.0 is live (interface 16100)" (once while one is open; GitHub mails the owner) and fails the run, which stays red each day until `AllSet.toc` has the number, so the CI watch sees it. It changes and releases nothing. To follow it: `python scripts/client_check.py bump <interface> <client>` (edits `AllSet.toc`, writes the fragment `changes/interface-<number>.md`) in a pull request, then check AllSet in the game. A version service that can't be read fails the run too. Since 23 Dec 2026 (Holger's yes) it also looks up every name of the game AllSet's code uses in a new client's own files (`scripts/game_facts.py`, on wago.tools), a new build of the same version included, on the two daily runs after the client came out: a name that is gone, or a value newly kept secret and used unasked, opens an issue "WoW Forever <build>: AllSet's game names" (once while one is open) and fails the run; a name counts as gone only when all the files lack it twice and the server still answers after that; a server that gives no answer for some minutes, or asks for longer pauses than the run has, fails the run without an issue, and the next day's run tries again. To follow that one: run `python scripts/game_facts.py` in a pull request and fix what it lists (`docs/TESTING.md`, "The game's own files"). Actions → Game client check → Run workflow runs it now, the names of the newest client included.

**Alpha channel.** Every merge is an alpha on GitHub; it goes to CurseForge only when Holger uploads it (Holger, 6 Dec 2026: he decides what is deployed). Players who keep AllSet on the default Release type don't get them. Testers: in the CurseForge app, right-click AllSet and set **Release Type** to **Alpha**; they then get each version Holger uploads as a normal update. On GitHub alphas are pre-releases. For every alpha, testers use the install scripts; see [TESTERS.md](TESTERS.md). WowUp is not supported (Holger, 6 Dec 2026).

**If an upload fails** (for example CurseForge was down): Actions → Release → Run workflow on `main`, phase **alpha**, no version. It re-uploads the version the latest commit already has (the newest of them, 198 before 198-alpha), or tags and releases it as the next alpha if it has none. To re-upload an older version, run it on that version's tag instead.

## Deploying a version to CurseForge

Only when Holger names the number and the stage (alpha or stable), from a Claude thread with his computer connected (the Claude app's built-in browser, signed in to CurseForge): the deployment skill, `.claude/skills/deploy/SKILL.md`. His "deploy 229 as stable" is the go; the run is unattended after one check at the start (Holger, 8 Dec 2026). In short:

1. The start, Holger's part all at once: `python scripts/curseforge_page.py preflight <number> <stage>` (the version is tagged and nothing newer is out, the merge rule is in `.claude/settings.json`, the upload key got past the last upload run's check); `python scripts/curseforge_cards.py --played <AllSet-Tests.lua> <version>` (a saved `/allset-tests` run on that number's code: a run on 198-alpha counts for 198); the CurseForge sign-in. One message: "You can leave", or everything missing in one list.
2. `python scripts/curseforge_page.py ready <version> --live <live.json> --download`: the tag, its `CHANGELOG.md` heading, the GitHub zip holding that version, what is on CurseForge now, the game version the file should get, whether the tag's `.pkgmeta` sends the relations, and whether the UI changed since (then new cards from the saved self test: `python scripts/curseforge_cards.py --run <_forever_ folder>`).
3. `python scripts/curseforge_page.py diff <live.json>`: every difference between `curseforge/` and the live page (`curseforge/read_live.js` reads it in the console). Unlisted, comments and the name are only listed, never changed. The page is read again before the first change.
4. For a stable version, first its summary (Holger, 9 Dec 2026): when its stage has more than 8 changes, Claude writes `summaries/<version>.md` (5 to 8 lines, `summaries/README.md`) from every change since the last stable version and merges it in a pull request of its own through the merge queue (no add-on file, so no version); the Release workflow refuses to promote such a version without it and tags nothing. Then the promotion (Release workflow with the stage and the version played), then the **Upload to CurseForge** workflow for that version (the packager sends the changelog, the game version WoW Forever and `.pkgmeta`'s relations), then the page changes in the console.
5. A failure the repo can fix (a red Release or Upload run, a failing test, a card cut off) is fixed in a pull request through the merge queue, and the step runs again for the same version. Only three things stop the run after the start: a fix that needs `.github/workflows` (Holger's card), a CurseForge sign-out or captcha, CurseForge rejecting the file.
6. Checks after publishing: the file in the console's Files list with its game version, type and relations, its review state until CurseForge approves it, and the public page; then one reply to Holger.

**Merging without a prompt.** `.claude/settings.json` allows exactly the merge call of this repository (`gh api -X PUT repos/holgua/wow-forever-addon-allset/pulls/<n>/merge ...`), so auto mode doesn't stop a thread's merge with a card. It changes nothing else: every merge still waits for the coordinator's go (The merge queue, below).

## Before merging an add-on change

Pull requests are merged by the Claude threads that made them, one at a time through the coordinator's merge queue (below), once CI is green (Holger, 5 Dec 2026: no manual step). What that checks: the tests, the pictures against the golden ones and `luacheck .` (the **Tests** workflow), and a change to code comes with a change to its tests (**Tests changed**). A draft and a change of only text start neither (Holger, 31 Dec 2026, `CLAUDE.md`, Tests). The tests run as the release will run them after the merge (since 8 Dec 2026): on the next version's release notes and its packaged zip, built on the runner and never pushed (`docs/TESTING.md`, the packaged add-on). Nobody tests in the game before a merge, and no thread asks Holger to (Holger, 23 Dec 2026, `CLAUDE.md`, "Threads don't ask Holger to test"). Before a stable version, which Holger asks for once he has played its alpha:

- [ ] Played with at least 2 players, one without the add-on, no Lua errors (BugSack)
- [ ] It installs from the CurseForge app with WoW Forever selected, and `/allset-tests screenshot` passes
- [ ] The **Install scripts** workflow, started by hand on `main` (Actions, Install scripts, Run workflow; the deploy skill does it after the promotion), is green on real macOS and Windows. After every release it runs on Linux machines only (Holger, 7 Dec 2026: "Do on linux whatever we can. Run on mac and win only the minimum"); real Macs and Windows machines run only when started by hand (Holger, 8 Dec 2026: not on a change to `scripts/install/` any more).

**A job that got no machine** (Holger, 7 Dec 2026): GitHub sometimes has no free macOS runner, and the job is cancelled after about 15 minutes in the queue, before any step, with the annotation "The job was not acquired by Runner of type hosted even after multiple attempts" (4 and 7 Dec 2026, about 3 in 100 Install scripts runs). The **Retry when no runner** workflow (`retry-no-runner.yml`) then reruns that run's failed jobs once, for Install scripts and Tests. A job that ran and failed is never retried, and a second miss stays red: rerun it from the run's page. Since 8 Dec 2026 a Mac job runs only by hand, before a release, so misses are rare; the retry stays for those runs, which are the ones a release waits on.

**If a version is bad:** revert its pull request (GitHub's Revert button on the merged pull request, then merge the revert like any other); the next version is the fix, and every alpha player gets it as an update. On CurseForge, also set the bad file to Archived (the file's page, Edit), so nobody installs it by hand meanwhile. Tags and GitHub releases stay: versions only go up.

## The merge queue

One pull request merges at a time, each after the coordinator's go (`message_coordinator`). Since 8 Dec 2026 (Holger) the next go comes **as soon as the last merge's version is tagged**, about a minute after the merge, not when its zip is out about two minutes later:

```
merge ──> Release run "version": tests, next version, "Release <version>" commit + tag ──> NEXT GO
                                                                                        └──> Release run on the tag: zip, its tests, upload
```

1. Merge (main merged in right before).
2. Wait for the version, looking every 15 seconds: `git fetch -q --tags origin && python scripts/version.py tagged <merge commit>`. It prints the version that holds the merge, or "no version needed" when no add-on file changed since the version before it (docs, tests, `changes/`), and fails while the version is on its way.
3. Tell the coordinator the version: that is the next go.
4. Follow the zip until it downloads (Git and releases in `CLAUDE.md`), and say the version is out only then.

A **Release** run that fails, or no version after 15 minutes, holds the queue: the thread tells the coordinator, which gives no go until the failure is fixed (a merge on a red `main` would only fail the same way).

Why the next merge can't race the release before it (checked in `release.yml`, 8 Dec 2026):

- **Numbering.** The next merge's "version" run starts after the tag, from `main` as it is then (the Release commit included), so it reads the new tag and takes the next number. Version runs share one concurrency group, so two never number at once; and the Release commit and its tag go in one atomic push, so a run that finds `main` moved on pushes nothing and starts a new run.
- **Changelog.** The Release commit deletes the fragments it moved into `CHANGELOG.md`; the next pull request adds only its own fragment and touches neither `CHANGELOG.md` nor `Changelog.lua`, so the merge can't conflict or put a fragment under the wrong version.
- **Zips.** AllSet-Tests' zip is uploaded a moment after AllSet's; the install scripts take a version only once both download (both or neither). Each tag's build and upload is a run of its own (concurrency group `release-<tag>`) that checks out its tag, so two zips can build at once. Alphas are pre-releases on GitHub, and the install scripts take the highest version whose zip downloads, so a zip finishing before the one before it changes nothing.
- **Promotions.** A stable version still holds the queue until its zip is out (`.claude/skills/deploy/SKILL.md`, step 7).

Before 8 Dec 2026 each go waited for the release run's zip, about 155 seconds a merge.

## The website

AllSet's website, https://allset-forever.pages.dev/ (Holger, 14 Dec 2026; on Cloudflare Pages since 16 Dec 2026), has no version and doesn't wait for the merge queue: the **Website** workflow (`.github/workflows/pages.yml`) builds it with `scripts/site.py` from `docs/site/`, the CurseForge gallery cards, `docs/tome/numbers.json` (the readiness phrases) and `Core.lua`, looks at it in a browser, and publishes it on every merge to `main` that touches one of them (or by hand, Actions → Website → Run workflow). A pull request that touches them builds and checks it without publishing. On `main` it uploads `_site/` to the Cloudflare Pages project `allset-forever` with Wrangler at a fixed version, checks the live site answers with this build and its headers (`scripts/site.py live`), and only then publishes the old address's forwarding pages to this repository's own GitHub Pages site (`scripts/site.py forward`: installed AllSets name holgua.github.io/wow-forever-addon-allset/), never touching another repository, so Holger's own holgua.github.io site stays as it is.

Cloudflare, set up once (16 Dec 2026): the account AllSet (two-factor on), the Pages project `allset-forever` (made by direct upload: it has no Git connection, and Cloudflare never reads the repository), the Workers subdomain `allset-forever.workers.dev` (unused), and an account API token with only **Cloudflare Pages: Edit** on that account, no expiry, saved with the account's ID as the repository secrets `CLOUDFLARE_API_TOKEN` and `CLOUDFLARE_ACCOUNT_ID`. A leaked token can only change the site: revoke it at dash.cloudflare.com/profile/api-tokens, make a new one the same way, save it over the secret; the Website run is red until then. GitHub Pages stays on (Settings → Pages → Source: **GitHub Actions**) for the forwarding pages.

Every deploy keeps it current (Holger, 14 Dec 2026): the deploy skill's website step (`.claude/skills/deploy/SKILL.md`, step 5) brings its text in line with the description, gives a gallery card the site doesn't show a place on it or a reason in `LEFT_OUT`, and measures the hero's hover areas and the readiness hover's cut again on a card made again (`MEASURED_ON` in `scripts/site.py`: the build fails while a spot was measured on an older card than `gallery.json`'s). It goes into the deploy's card pull request, so that merge publishes the site; step 10 checks the Website run and opens the live site.

## Repository protection

Every release is installed on testers' computers automatically (CurseForge, install scripts), so whoever can push to `main` or create tags can ship code to them. Keep that to the owner:

- Two-factor authentication on the owner's GitHub account.
- Settings → Rules → Rulesets → New ruleset → New branch ruleset: name it "main", Enforcement status Active, Target branches → Add target → Include default branch. Tick only "Restrict deletions" and "Block force pushes"; leave the bypass list empty. Don't tick "Require a pull request before merging" or "Require status checks to pass": on a personal repository GitHub offers no bypass for the GitHub Actions app, and two workflows write to `main` without a pull request with `GITHUB_TOKEN`: the release workflow pushes its "Release <version>" commit (a plain push on top of `main`, never forced), and the game client check merges its own pull request, whose checks never run (a pull request opened with `GITHUB_TOKEN` starts no workflow). Either rule would stop them. What keeps red code from players instead: the release workflow makes a version only after the tests and luacheck pass on `main`, and uploads only after the tests pass on the packaged zip; pull requests are merged by the threads only on green CI. Don't restrict tag creation: the release workflow creates the version tags.
- Settings → Collaborators: only people who should be able to publish.
- Settings → Actions → General: "Allow holgua, and select non-holgua, actions" with GitHub-created actions and `BigWigsMods/packager` allowed; fork pull request workflows need approval.
- Every action is pinned to a commit (`uses: owner/action@<commit> # v4`), so a moved tag can't change what runs with the repository's tokens and `CF_API_KEY`; each job asks only for the permissions it needs. To update one, take the commit of its new tag (`git ls-remote https://github.com/<owner>/<action> refs/tags/<tag>`). The tests' `lupa` is pinned the same way (2.8 in every workflow).
- Keep the `CF_API_KEY` token only in the repository secret. The workflows give it, and the packager's GitHub login, only to the steps that upload and to the check that it is there (`tests/areas/repo_checks.py`).
