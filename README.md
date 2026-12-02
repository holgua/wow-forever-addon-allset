# AllSet

**Is everyone all set? Find out in one click.**

AllSet is a group check for WoW Forever, made for whoever leads groups of new or returning players. Type `/allset` and every player on your group frames gets a badge:

- **Green tick:** has AllSet
- **Orange "!" and an orange frame outline:** doesn't have AllSet
- **Grey "-":** offline
- **Gold ring:** checking

Click a badge for that player's details: role, level and class, whether they have AllSet, where they are and whether they're online, AFK, dead or a ghost. The details stay current while they're open.

Your chat gets one line only you see, for example *"3 of 5 have AllSet. Not installed: Dax Ironfoot. Offline: Eli Dawnshade. [Post to group]"*. Click **[Post to group]** to tell the missing players where to get it.

## Install

- **CurseForge app:** select your WoW Forever installation, search for **AllSet**, install.
- **By hand:** close the game and unzip into `World of Warcraft\_forever_\Interface\AddOns`, so you get an `AllSet` folder there.

Everyone in the group needs it. Tell your group: *"Install AllSet from CurseForge, game version WoW Forever."*

## Use

| Command | What it does |
| --- | --- |
| `/allset` | Check who has AllSet and show the badges |
| `/allset post` | Tell the group who still needs AllSet |
| `/allset hide` | Hide the badges |
| `/allset help` | List the commands |

You can also click AllSet in the add-on menu next to the minimap. Right-click any badge to hide them all.

Players who are only being checked see nothing; their AllSet answers on its own. After your first check, AllSet checks again by itself when someone joins the group or comes online, and a player who installs AllSet turns green as soon as they log in.

Green and grey badges go away after 2 minutes; orange ones stay until the player has AllSet or you hide them. Badges are hidden during combat.

## What it shares

Only that AllSet is installed and its version number, sent as a hidden add-on message to your own group. It never posts in chat unless you click **Post to group**. Location and status come from your own game.

## Good to know

- WoW Forever only (interface 16001).
- Badges appear on Forever's default raid-style party and raid frames. With other frame add-ons (ElvUI and the like) there are no badges, but the chat lines still tell you everything.
- Checks run out of combat.

## Coming next

- **Required add-ons:** check that everyone has the add-ons your group uses.
- **Town check:** repairs, bag space, food, drinks, ammo, reagents and level, before you leave town.
- **Door check:** buffs, Well Fed, talent points, pets and poisons, at the dungeon entrance.

## Development

```
pip install lupa
python tests/run_tests.py
```

The tests simulate whole groups (party, raid of 40, players joining, going offline and coming back, installing mid-session, combat), with every simulated player running its own copy of the add-on.

Releases are built by the [BigWigs packager](https://github.com/BigWigsMods/packager) for every merge to main that changes the add-on; see [docs/RELEASING.md](docs/RELEASING.md).

## Licence

MIT. See [LICENSE](LICENSE).
