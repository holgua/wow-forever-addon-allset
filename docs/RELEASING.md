# Releasing AllSet

Releases are automatic: every merge to `main` that changes the add-on gets the next version, and GitHub builds the zip and uploads it to CurseForge and GitHub Releases.

## One-time setup

1. **GitHub repository.** Public, containing this folder as its root (the `.toc` file at the top level).
2. **CurseForge project.** On the CurseForge authors site, create a new World of Warcraft project:
   - Name: AllSet – Group Ready Check (address `allset`)
   - Summary: "Know who in your WoW Forever group is ready before the first pull: gear, bags, food, potions, talents, add-ons."
   - Categories: Guild, Chat & Communication
   - Licence: MIT
   - Description: paste the text from the "CurseForge listing" tab of the design doc (or `README.md`)
   CurseForge reviews new projects before they go public.
3. **Project ID.** Copy the project ID from the project's page and add this line to `AllSet.toc`, then commit:
   ```
   ## X-Curse-Project-ID: 123456
   ```
   Without it the packager builds the zip but skips the CurseForge upload.
4. **API token.** Create a CurseForge API token in your CurseForge author account settings. In the GitHub repository go to Settings → Secrets and variables → Actions → New repository secret, name it `CF_API_KEY`, paste the token.

## Every release

Releases are automatic. Every merge to `main` that changes the add-on (any Lua file outside `tests/`, `AllSet.toc`, `.pkgmeta` or `.github/workflows/release.yml`) is a new version. Changes to docs, tests, `README.md` or `changes/` alone don't make one.

1. In the pull request, don't touch `CHANGELOG.md` or any version. Add one changelog fragment, `changes/<PR number>-<slug>.md`, with one or two changelog lines and, last, the line `Notes: reread` once you have reread `## Notes` in `AllSet.toc` (the description in the game's AddOns list) and made it describe what AllSet does with the change. `changes/README.md` has the format; the tests fail on a fragment that doesn't follow it.
2. Merge it. The **Release** workflow tests `main`, picks the next version (one higher than the last tag), moves every fragment into `CHANGELOG.md` under it and deletes them, writes `Changelog.lua` from it for the debug panel's Changelog tab (`scripts/release_notes.py`), commits that to `main` as "Release <version>", tags it and starts a second **Release** run on that tag, which builds the zip and uploads it to CurseForge and GitHub Releases. If the tests fail, nothing is tagged or uploaded. Two merges close together become one version when the first run tests `main` after the second landed; a run that finds `main` moved on while it tested starts a new run for `main` as it is now. A merge with no fragment gets "No change for players." under its version.
3. On CurseForge, check the new file is listed for game version **WoW Forever**. If it isn't, set it once by hand on the file, and set `-g` in `.github/workflows/release.yml` (see the comment there) so later uploads get it automatically.

Versions are `0.N-alpha`: 0.2-alpha, 0.3-alpha and so on (0.1 was the only release before the alpha channel). The number after the dot goes up by one with every release. The tag is just the version, such as `0.12-alpha`, and becomes the add-on's version.

**CurseForge uploads are paused** (since 2 Dec 2026): `CURSEFORGE: "off"` at the top of `.github/workflows/release.yml`, so releases go to GitHub Releases only (WowUp and the install scripts keep working). Set it to `"on"` in a pull request to upload again; the next release after the merge goes to CurseForge.

**Uploading one version to CurseForge** while uploads are paused: Actions → **Upload to CurseForge** → Run workflow, and type the version (an existing tag such as `0.61-alpha`). It builds that version's zip with the same packager, runs its tests and uploads it to CurseForge only; the GitHub release and the tags stay as they are, and the file type follows the version (alpha). A Claude thread starts it with:

```
gh api -X POST repos/holgua/wow-forever-addon-allset/actions/workflows/curseforge.yml/dispatches \
  -f ref=main -f 'inputs[version]=0.61-alpha'
```

Upload a version only when Holger asks for that version. The workflow is `.github/workflows/curseforge.yml`.

**New game clients** (Holger, 3 Dec 2026: fully automatic). The **Game client check** workflow (`.github/workflows/client-check.yml`) runs every day at 06:17 UTC and asks Blizzard's version service which WoW Forever client is live (`https://us.version.battle.net/v2/products/wowf/versions`, no login). A new build of the same version does nothing. A version whose interface number is above the one in `AllSet.toc` (1.61.0 is 16100: the first three parts of the version, two digits each after the first) gets, with nobody asked: `## Interface` set and a fragment `changes/interface-16100.md`, "Works with WoW Forever 1.61.0.", which the release puts under the next version (`scripts/client_check.py`), the tests, a pull request merged at once, the Release workflow on `main` (tag and GitHub release), then **Upload to CurseForge** for that version (skipped while `CURSEFORGE` is "on", because the release uploads it then). Red tests stop it and leave the branch `auto/interface-<number>`. It needs "Allow GitHub Actions to create and approve pull requests" on (Settings → Actions → General) and the `CF_API_KEY` secret. Actions → Game client check → Run workflow runs it now. A new interface number only makes the game load AllSet again; check it in game after the first one.

**Alpha channel.** Until version 1, every version is uploaded to CurseForge as an alpha file (CurseForge decides the file type from "alpha" in the version). Players who keep AllSet on the default Release type don't get them. Testers: in the CurseForge app, right-click AllSet and set **Release Type** to **Alpha**; they then get every new version as a normal update. On GitHub these are pre-releases. For the fastest route, testers install from GitHub with WowUp instead; see [TESTERS.md](TESTERS.md).

**Moving to version 1:** at the top of `.github/workflows/release.yml`, set `MAJOR` to `"1"` and `CHANNEL` to `""` in a pull request. The next release after the merge is 1.1, uploaded as a release file. Don't push version tags by hand.

**If an upload fails** (for example CurseForge was down): Actions → Release → Run workflow on `main`. It re-uploads the version the latest commit already has, or tags and releases it if it has none. To re-upload an older version, run it on that version's tag instead.

## Before merging an add-on change

- [ ] Tests pass (`python tests/run_tests.py`) and `luacheck .` is clean
- [ ] Tested in game with at least 2 players, one without the add-on
- [ ] No Lua errors (BugSack)
- [ ] After the upload: the new version installs from the CurseForge app with WoW Forever selected

## Repository protection

Every release is installed on testers' computers automatically (CurseForge alpha, WowUp, install scripts), so whoever can push to `main` or create tags can ship code to them. Keep that to the owner:

- Two-factor authentication on the owner's GitHub account.
- Settings → Rules → Rulesets: protect `main` (require a pull request, block force pushes and deletion). Don't restrict tag creation: the release workflow creates the version tags. The release workflow also pushes its "Release <version>" commit to `main` with `GITHUB_TOKEN`: a ruleset that requires pull requests on `main` must let it through, or releases stop at that push.
- Settings → Collaborators: only people who should be able to publish.
- Settings → Actions → General: "Allow holgua, and select non-holgua, actions" with GitHub-created actions and `BigWigsMods/packager` allowed; fork pull request workflows need approval.
- Keep the `CF_API_KEY` token only in the repository secret.
