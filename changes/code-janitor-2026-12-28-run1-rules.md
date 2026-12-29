- **Code janitor: rules.** No change for players. Add-on 26,440 to 26,416 lines of code (-24), tests' Lua work 13,753.8 to 13,748.4 million instructions, 4,474 checks; AllSet loads with about a quarter of the work, since PR.DungeonStart halves the levels left with each try instead of trying each one, PR.RuleSettings fills one table, PR.SaveRequired and PR.RuleDefault are gone, PR.Holds replaces the loops that looked for a value in a list, Wear.lua's `Unusable` and Checks.lua's `Dungeon` decide in one place.
- **Code janitor, tried and dropped.** PR.DungeonPullScore through PR.Curve: two tests load DungeonRating.lua without Costs.lua and stopped with an error.

Notes: reread
