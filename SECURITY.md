# Security

AllSet is a WoW Forever add-on. It runs inside the game's add-on sandbox and shares only what it shows in the group
(see [README.md](README.md#what-it-shares) and [docs/PROTOCOL.md](docs/PROTOCOL.md)). What another player's AllSet sends
is shown as plain words, never as the game's codes and never run.

## Reporting a problem

Please report a security or privacy problem privately, not in a public issue: on GitHub, open the repository's
**Security** tab and choose **Report a vulnerability**. Examples: AllSet sending something it shouldn't to the group,
a message from another player that breaks or misleads your AllSet, or personal data in a file of this repository.

Only the newest version is fixed; there are no fixes for older versions.

## What the repository checks

- GitHub secret scanning with push protection, Dependabot alerts and updates for the workflows' actions, and CodeQL
  (`.github/workflows/codeql.yml`) for the workflows and the Python and JavaScript files.
- Every action in `.github/workflows` is pinned to a commit SHA.
- `tests/areas/repo_checks.py` fails on personal data in committed files: email addresses, local user folders,
  saved variables, tokens, real player IDs, and character names in the tests and their data that aren't on its list
  of made-up names. `tests/tests_zip_tests.py` and the release fail when a download names a person.
- Every night, `scripts/security_janitor.py` and `.claude/skills/security-janitor/SKILL.md` look through everything
  public for the same and for secrets (gitleaks) and unsafe workflows (zizmor): the repository with its history, pull
  requests and issues, releases, workflow logs, the website, the CurseForge page's files and comments. What it finds is
  not kept here.
