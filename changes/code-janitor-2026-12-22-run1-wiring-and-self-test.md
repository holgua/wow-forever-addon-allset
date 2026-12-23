- **Code janitor: wiring and self test.** No change for players. Add-on 24323 to 24235 lines of code (-88), tests' Lua work 9023.1 to 9023.2 million instructions, 3633 checks; SelfTest.lua's `CheckViewMenu`, `PartyStep`, `ReportFaults`, `CheckSideWindow`, `QuestLines` and `MET_BY`, one `Tests.RectsOverlap`, `Tests.RectInside` and `Tests.PlayerName` for AllSet-Tests, Core.lua's `PR.RulesChanged` without a wrapper.
- **Code janitor, tried and dropped.** The names `Tests.Overlap` and `Tests.Inside`: the layer test takes the word "Inside" in Bags.lua for a name of AllSet-Tests'. A shared step helper for the Dungeons tab: one line a step.

Notes: reread
