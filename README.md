# All Set

**Is everyone all set? Find out in one click.**

All Set is a group check for WoW Forever, made for whoever leads groups of new or returning players. Type `/allset` and a small window lists everyone in your group as **installed**, **not installed** or **offline**. One click on **Post to group** tells the missing players where to get it.

## Install

- **CurseForge app:** select your WoW Forever installation, search for **All Set**, install.
- **By hand:** close the game and unzip into `World of Warcraft\_forever_\Interface\AddOns`, so you get an `AllSet` folder there.

Everyone in the group needs it. Tell your group: *"Install All Set from CurseForge, game version WoW Forever."*

## Use

| Command | What it does |
| --- | --- |
| `/allset` | Check who has All Set and open the overview |
| `/allset post` | Post the result to group chat |
| `/allset hide` | Close the overview |
| `/allset help` | List the commands |

You can also click All Set in the add-on menu next to the minimap.

Players who are only being checked see nothing; their All Set answers on its own. After your first check, All Set checks again by itself when someone joins the group.

## What it shares

Only that All Set is installed and its version number, sent as a hidden add-on message to your own group. It never posts in chat unless you click **Post to group**.

## Good to know

- WoW Forever only (interface 16001).
- Checks run out of combat. A player who is fighting at that moment may show as not installed; check again after the fight.

## Coming next

- **Required add-ons:** check that everyone has the add-ons your group uses.
- **Town check:** repairs, bag space, food, drinks, ammo, reagents, dungeon quests and level, before you leave town.
- **Door check:** buffs, Well Fed, talent points, pets and poisons, at the dungeon entrance.

## Development

```
pip install lupa
python tests/run_tests.py
```

The tests simulate whole groups (party, raid of 40, players joining, combat, offline players), with every simulated player running its own copy of the add-on.

Releases are built by the [BigWigs packager](https://github.com/BigWigsMods/packager) when a version tag is pushed; see [docs/RELEASING.md](docs/RELEASING.md).

## Licence

MIT. See [LICENSE](LICENSE).
