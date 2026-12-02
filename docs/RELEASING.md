# Releasing AllSet

Releases are automatic: every merge to `main` that changes the add-on gets the next version, and GitHub builds the zip and uploads it to CurseForge and GitHub Releases.

## One-time setup

1. **GitHub repository.** Public, containing this folder as its root (the `.toc` file at the top level).
2. **CurseForge project.** On the CurseForge authors site, create a new World of Warcraft project:
   - Name: AllSet – Group Ready Check (address `allset`)
   - Summary: "See who in your WoW Forever group has AllSet, and tell the rest where to get it."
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

Releases are automatic. Every merge to `main` that changes the add-on (any Lua file outside `tests/`, `AllSet.toc`, `.pkgmeta` or `.github/workflows/release.yml`) is a new version. Changes to docs, tests, `README.md` or `CHANGELOG.md` alone don't make one.

1. In the pull request, add the changes to `CHANGELOG.md` under a heading with the next version (one higher than the last release, for example `## 0.2`).
2. Merge it. The **Release** workflow runs the tests, tags the merge commit with the next version and starts a second **Release** run on that tag, which builds the zip and uploads it to CurseForge and GitHub Releases. If the tests fail, nothing is tagged or uploaded.
3. On CurseForge, check the new file is listed for game version **WoW Forever**. If it isn't, set it once by hand on the file, and set `-g` in `.github/workflows/release.yml` (see the comment there) so later uploads get it automatically.

Versions are `0.N`: 0.1, 0.2 … 0.358. The number after the dot goes up by one with every release. The tag is just the version, such as `0.12`, and becomes the add-on's version.

**Moving to version 1:** change `MAJOR` at the top of `.github/workflows/release.yml` to `"1"` in a pull request. The next release after the merge is 1.1. Every version is uploaded as a release file. Don't push version tags by hand.

**If an upload fails** (for example CurseForge was down): Actions → Release → Run workflow on `main`. It re-uploads the version the latest commit already has, or tags and releases it if it has none. To re-upload an older version, run it on that version's tag instead.

## Before merging an add-on change

- [ ] Tests pass (`python tests/run_tests.py`)
- [ ] Tested in game with at least 2 players, one without the add-on
- [ ] No Lua errors (BugSack)
- [ ] After the upload: the new version installs from the CurseForge app with WoW Forever selected
