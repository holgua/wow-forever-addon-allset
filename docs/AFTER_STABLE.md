# After the first stable release

Work planned for after the first stable version. One line per item, with a short note on what it means. New items go into this file (Holger adds them); an item that is built moves out of the list in the pull request that builds it.

- [ ] Presentation website: AllSet needs its own site presenting the add-on (potentially hosted on GitHub Pages).
- [ ] Proper switching between the details panel and the party (group) panel: today left-click on the minimap button opens your own details panel and right-click opens the party panel.
- [ ] AllSet-Tests can simulate a group of players: `/allset-tests` should be able to run with simulated group members (as the tests do with `World`), so the self test and its screenshots no longer need real players in the party.
- [ ] Find a better solution for "highlight problems".
- [ ] Party panel: potentially replace the avatar picture on the top left with the class icon.
- [ ] AllSet-Tests: in the simulated group of `/allset-tests simulate-group`, several players show the same quest in different states (ready, in the log, not started).
- [ ] AllSet-Tests: `/allset-tests` with no or an unknown parameter (a typo) prints a parameter overview instead of starting the screenshots; the screenshots start only with `/allset-tests screenshots`.
- [ ] AllSet-Tests: `/allset-tests purge` removes all captured screenshots and the information AllSet-Tests has stored (the saved run, sync report and character fingerprint in `AllSetTests`).
- [ ] Quest chains from QuestieDB: when the leader has QuestieDB installed, read its quest links at run time (`LibQuestieDB.Quest.nextQuestInChain`, `preQuestSingle`, `exclusiveTo`, contract 6; never copied in, it is GPL) to show a chain as one line in the party panel and who is a step behind; without it, keep merging by title and level. The game has no chain data (`C_QuestLine` is empty on Forever, 12 Dec 2026). Research: https://claude.ai/artifact/DinY5B6vxpPfDSYbtuCGq8

