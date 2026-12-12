# After the first stable release

Work planned for after the first stable version. One line per item, with a short note on what it means. New items go into this file (Holger adds them); an item that is built moves out of the list in the pull request that builds it.

- [ ] Presentation website: AllSet needs its own site presenting the add-on (potentially hosted on GitHub Pages).
- [ ] Proper switching between the details panel and the party (group) panel: today left-click on the minimap button opens your own details panel and right-click opens the party panel.
- [ ] AllSet-Tests, a better `/allset-tests` command: with no or an unknown parameter (a typo) it prints a parameter overview instead of starting the screenshots, which start only with `/allset-tests screenshots`; `/allset-tests purge` removes the captured screenshots and everything AllSet-Tests has stored (the saved run, sync report and character fingerprint in `AllSetTests`; an add-on can't delete files, so the screenshots need another way); in the simulated group of `/allset-tests simulate-group`, several players show the same quest in different states (ready, in the log, not started).
- [ ] Find a better solution for "highlight problems".
- [ ] Party panel: potentially replace the avatar picture on the top left with the class icon.
- [ ] Quest chains from QuestieDB: when the leader has QuestieDB installed, read its quest links at run time (`LibQuestieDB.Quest.nextQuestInChain`, `preQuestSingle`, `exclusiveTo`, contract 6; never copied in, it is GPL) to show a chain as one line in the party panel and who is a step behind; without it, keep merging by title and level. The game has no chain data (`C_QuestLine` is empty on Forever, 12 Dec 2026). Research: https://claude.ai/artifact/DinY5B6vxpPfDSYbtuCGq8

- [ ] Macros: research what AllSet can do with the player's macros: collect them, review them, improve them, etc. (Holger, 12 Dec 2026; research first, no design yet).
