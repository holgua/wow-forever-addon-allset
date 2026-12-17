- **Code janitor: shared and cache.** No change for players. Add-on 21437 to 21417 lines of code (-20), tests' Lua work 7403.8 to 7403.8 million instructions, 3223 checks; Settings.lua checks the saved file's keyed tables (`names`, `switches`, `visits`, `turnins`, `mailbox`) through one `Keyed` loop and `CHECK.int` through `CHECK.number`; Util.lua's game seam finds the game's own function with one match and `PR.SetGameAPI` puts it back with one assignment; Cache.lua's comments name the sync report instead of the removed debug panel.

Notes: reread
