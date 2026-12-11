# After the first stable release

Work planned for after the first stable version. One line per item, with a short note on what it means. New items go into this file (Holger adds them); an item that is built moves out of the list in the pull request that builds it.

- [ ] Show more player state:
  - Show if the mailbox is full: the player's mailbox has no free slots (mail waiting to be taken).
  - Show how far a player is from the next level (experience).
  - Show where each player's hearthstone is set.
- [ ] Under "Fix these", say whether repairing or replacing the equipment is the way to go.
- [ ] Value change animations: bars and values animate when they change.
- [ ] Presentation website: AllSet needs its own site presenting the add-on (potentially hosted on GitHub Pages).
- [ ] Proper switching between the details panel and the party (group) panel: today left-click on the minimap button opens your own details panel and right-click opens the party panel.
- [ ] AllSet-Tests can simulate a group of players: `/allset-tests` should be able to run with simulated group members (as the tests do with `World`), so the self test and its screenshots no longer need real players in the party.
- [ ] Find out why vertical alignment is such a challenge.
- [ ] Find a better solution for "highlight problems".
- [ ] Party panel: potentially make sections collapsible, and potentially add more filtering options.
- [ ] Make the header one big hover area with one overlay containing all information (instead of many different ones).
- [ ] Party panel: potentially replace the avatar picture on the top left with the class icon.
- [ ] Party panel: reformat of/of values from "2 / 2" to "2/2".
- [ ] Party panel: drop the "|" between the values.
- [ ] Show item details on hover as well: the party panel's and the details panel's item displays (equipment slots) also show WoW's default item tooltip (the game's hover overlay).
- [ ] Quests: on click on a quest, show the quest log next to the group (party) panel or the details panel.
- [ ] AllSet-Tests: in the simulated group of `/allset-tests simulate-group`, several players show the same quest in different states (ready, in the log, not started).
- [ ] AllSet-Tests: `/allset-tests` with no or an unknown parameter (a typo) prints a parameter overview instead of starting the screenshots; the screenshots start only with `/allset-tests screenshots`.
- [ ] AllSet-Tests: `/allset-tests purge` removes all captured screenshots and the information AllSet-Tests has stored (the saved run, sync report and character fingerprint in `AllSetTests`).
