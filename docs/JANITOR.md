# The code janitor's log

The nightly code janitor (`.claude/skills/code-janitor/SKILL.md`, `scripts/janitor.py`) writes here with every pull request it opens: each run, every idea it tried and dropped (so no later run tries it again while its reason holds), and the ideas too big for one night (for Holger to decide). What each run changed is also in `CHANGELOG.md`, under "Code janitor".

## Runs

Newest first. Result: "kept, more left", "kept, nothing more seen" (the next visit skips the area while no commit touches its files), or "nothing kept".

| Date | Run | Area | Pull request | Result | Started from |
| --- | --- | --- | --- | --- | --- |

## Tried and dropped

Newest first: the area, the idea, and why it was dropped (what `scripts/janitor.py compare` or a test said).

## Too big for one night

Ideas over the 400-line cap or across more than one area, for Holger to decide on: the idea, the files, the gain the run expected.
