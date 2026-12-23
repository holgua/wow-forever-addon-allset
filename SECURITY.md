# Security

AllSet is a WoW Forever add-on. It runs inside the game's add-on sandbox and shares only what it shows in the group
(see [docs/PROTOCOL.md](docs/PROTOCOL.md)).

## Reporting a problem

Please report a security or privacy problem privately, not in a public issue: on GitHub, open the repository's
**Security** tab and choose **Report a vulnerability**. Examples: AllSet sending something it shouldn't to the group,
a message from another player that breaks or misleads your AllSet, or personal data in a file of this repository.

Only the newest version is fixed; there are no fixes for older versions.

## What the repository checks

- GitHub secret scanning with push protection, Dependabot alerts and updates for the workflows' actions, and CodeQL
  for the workflows and the Python scripts.
- Every action in `.github/workflows` is pinned to a commit SHA.
- `tests/areas/repo_checks.py` fails on personal data in committed files: email addresses, local user folders,
  saved variables, tokens, real player IDs, and character names in the tests and their data that aren't on its list
  of made-up names.
