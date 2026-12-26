- **Code janitor: shared and cache.** No change for players. Add-on 26,176 to 26,154 lines of code (-22), tests' Lua work 13,189.7 to 13,194.2 million instructions, 4,338 checks; one `PR.Number` in Util.lua for six copies and the same test written out in eight more files, `PR.LoadSettings` reads the saved file through one `Read`, `SeamKey` gone, `PR.CacheEntry` through `PR.Peek`.

Notes: reread
