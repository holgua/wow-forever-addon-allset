# Changelog fragments

Every pull request that changes something for players adds one file here instead of editing `CHANGELOG.md` or a version: `<PR number>-<slug>.md`, such as `115-bag-window.md` (open the pull request first to know its number, or rename the file once it has one).

```
- **What is in a player's bags.** Click the Bags row in the details panel: a bag window opens beside it.

Notes: reread
```

- One or two changelog lines, each starting with `- `, in the player's words, as in `CHANGELOG.md`. No heading: the release writes the version.
- The last line is `Notes: reread`: you reread `## Notes` in `AllSet.toc`, the description in the game's AddOns list, and it still describes what AllSet does with this change (at most 300 characters). Change it in the same pull request when it doesn't.

On a merge that changes the add-on, the **Release** workflow picks the next version, moves every file here into `CHANGELOG.md` under that version (by PR number), deletes them, commits that to `main`, tags it and builds the zip (`scripts/release_notes.py`). `python scripts/release_notes.py check` checks the files; `tests/run_tests.py` runs it too.

The code janitor's fragments (`.claude/skills/code-janitor/SKILL.md`), named `code-janitor-<area>-<date>-run<n>.md`, head every line `**Code janitor...**`: they go into `CHANGELOG.md` like any other, and the game's changelog window shows them only as "No change for players.", which it leaves out.
