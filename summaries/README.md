# Stable versions' summaries

One file per stable version, `<version>.md` (`229.md`), kept for good: what the version brought, for a player who skipped every alpha since the stable version before it. The changelog window (`/allset changelog`) opens that version's stage with these lines, and folds its full list under "Every change"; the CurseForge file page shows them above every change (`CURSEFORGE_NOTES.md`). `CHANGELOG.md` stays the plain list and is never edited for a summary.

```
- **Condition for every item.** Durability, age and Pawn upgrades in one value per slot and for the whole character, on a paper doll.
```

- 5 to 8 lines, each `- **Headline.** Text.`, nothing else: no heading, no blank line between them matters.
- At most 150 characters of text after the headline (about two lines in the window).
- No version number ("since 198", "229-alpha"): the window already says which version it is.
- No self test: players without AllSet-Tests never see it.
- The design rules in `CLAUDE.md` apply: no ellipsis, precise, the game's own words.

Written by Claude in the deploy run, before the promotion (`.claude/skills/deploy/SKILL.md`, step 7), from every change since the stable version before; changed later only to fix a mistake, by a pull request like any other. A stable version with 8 changes or fewer needs none and shows its plain list. `python scripts/release_notes.py check` checks every file; `release` refuses to promote a version with more than 8 changes and no summary.
