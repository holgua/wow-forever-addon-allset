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
- [ ] Make the interactive mockup artifacts look like the game: the HTML artifacts threads publish to show UI designs should use the game's look (fonts, frames, textures, colours), not a generic web style.
- [ ] AllSet-Tests can simulate a group of players: `/allset-tests` should be able to run with simulated group members (as the tests do with `World`), so the self test and its screenshots no longer need real players in the party.
