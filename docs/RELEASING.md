# Releasing All Set

Releases are automatic: push a version tag and GitHub builds the zip and uploads it to CurseForge and GitHub Releases.

## One-time setup

1. **GitHub repository.** Public, containing this folder as its root (the `.toc` file at the top level).
2. **CurseForge project.** On the CurseForge authors site, create a new World of Warcraft project:
   - Name: All Set – Group Ready Check (address `all-set`, or `allset` if taken)
   - Summary: "See who in your WoW Forever group has All Set, and tell the rest where to get it."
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

1. Add the changes to `CHANGELOG.md` and commit.
2. Tag and push:
   ```
   git tag v1.0.0-beta1
   git push origin v1.0.0-beta1
   ```
   `-beta1` / `-alpha1` in the tag makes a beta / alpha file; a plain `v1.0.0` makes a release file.
3. Watch the **Release** workflow on GitHub's Actions tab. It runs the tests first and stops if any fail.
4. On CurseForge, check the new file is listed for game version **WoW Forever**. If it isn't, set it once by hand on the file, and set `-g` in `.github/workflows/release.yml` (see the comment there) so later uploads get it automatically.

## Before tagging a full release

- [ ] Tests pass (`python tests/run_tests.py`)
- [ ] Beta tested in game with at least 2 players, one without the add-on
- [ ] No Lua errors (BugSack)
- [ ] Beta installs from the CurseForge app with WoW Forever selected
