- **Code janitor: game readers.** No change for players. Add-on 26,170 to 26,137 lines of code (-33), tests' Lua work 13,194.4 to 13,192.1 million instructions, 4,423 checks; the rows' readers and decoders defined on `PR` where they stand instead of copied there at the end of twelve files, one `Read` for Framerate and Network in Performance.lua, `PR.DecodeMail` simpler, two flags gone (`PR.RefreshItemNames`, `PR.ReadQuestsDone`).
- **Code janitor, tried and dropped.** One helper that walks every item in the bags for Consumables.lua and Pawn.lua: it costs about the lines it saves.

Notes: reread
