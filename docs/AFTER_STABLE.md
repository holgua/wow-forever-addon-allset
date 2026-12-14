# After the first stable release

Work planned for after the first stable version. One line per item, with a short note on what it means. New items go into this file (Holger adds them); an item that is built moves out of the list in the pull request that builds it.

- [ ] Presentation website: AllSet needs its own site presenting the add-on (potentially hosted on GitHub Pages).
- [ ] Party panel: potentially replace the avatar picture on the top left with the class icon.
- [ ] Quest chains from QuestieDB: when the leader has QuestieDB installed, read its quest links at run time (`LibQuestieDB.Quest.nextQuestInChain`, `preQuestSingle`, `exclusiveTo`, contract 6; never copied in, it is GPL) to show a chain as one line in the party panel and who is a step behind; without it, keep merging by title and level. The game has no chain data (`C_QuestLine` is empty on Forever, 12 Dec 2026). Research: https://claude.ai/artifact/DinY5B6vxpPfDSYbtuCGq8

- [ ] Action buttons: pick up the paused design (stages 1 and 2 done, 13 Dec 2026): one "Action buttons" row, "3 / 13 bad" (an old spell rank, or a heal that needs a click on the target while the game's Mouseover Cast is off), its hover and the button window. Next: the open questions and the in-game probe, then build. Results: `refine/action-buttons/research.md` in the project files; mockup https://claude.ai/artifact/S8Ag7Lgh3WB35YwhbLTBmC
- [ ] Party panel: show the quest filter options also in the "View" dropdown.
- [ ] Framerate and Network: develop the coloring of their charts.
- [ ] Party panel: calm the busy area (Basics, Consumables, Durability & Fit rows) so it is less complex to the eye (colors, icons, numbers).
- [ ] Party panel: make the experience bar taller and fit it better into the panel.
- [ ] Party panel: align the equipment slots better, to the outside of the column.
- [ ] Party panel: improve the design of the collapsible category headers.

- [ ] Shared engineering repository: pick up the paused plan (14 Dec 2026) to move how the work is done (workflows, versioning, changelog machinery, test kit, self-test machinery, scheduled jobs, skills) into one shared repository that each add-on pins by version, so a second add-on copies nothing. Next: refine it (name, account or organization for the one CurseForge token, version scheme). Also two small leaks between AllSet and AllSet-Tests to fix: `SelfTest.lua` reads `_G.AllSetCharacterButton` around the interface, and `.luacheckrc` allows four AllSet-Tests-only game functions for AllSet. Findings: `shared-ops/findings.md` in the project files; plan https://claude.ai/artifact/K2oEzzC2z9Yyske4eB92w9; split map https://claude.ai/artifact/3stQJTx4gUTAVvSnzo2jsY
