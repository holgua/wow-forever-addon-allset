# PullReady

See at a glance who in your WoW Forever group has PullReady installed.

PullReady is the first step of a group check for leaders of beginner groups. Version 1 does one thing well: type `/pr` and a small window lists every group member as **installed**, **not installed** or **offline**. One click posts a line to group chat telling the missing players where to get it.

## Install

- **CurseForge app:** pick your WoW Forever installation, search for **PullReady**, install.
- **By hand:** download the zip, close the game, unzip into `World of Warcraft\_forever_\Interface\AddOns` so you get a `PullReady` folder there.

Everyone in the group needs it, so share the CurseForge link with your group.

## Use

| Command | What it does |
| --- | --- |
| `/pr` | Check who has PullReady and open the overview |
| `/pr post` | Post the last result to group chat |
| `/pr hide` | Close the overview |
| `/pr help` | List the commands |

You can also click PullReady in the add-on menu next to the minimap.

Players who are only being checked see nothing; their PullReady answers on its own. After you've run a check, PullReady re-checks by itself when someone joins the group.

## What it shares

Only that PullReady is installed and its version number, sent as a hidden add-on message to your own group. Nothing else.

## Limits

- Checks run out of combat. WoW Forever restricts add-on messages in combat, so a player fighting at that moment may show as not installed; check again after the fight.
- WoW Forever only (interface 16001).

## Development

```
pip install lupa
python tests/run_tests.py
```

The tests simulate whole groups (party, raid of 40, players joining, combat, offline players), with every simulated player running its own copy of the add-on.

Releases are built by the [BigWigs packager](https://github.com/BigWigsMods/packager) when a version tag is pushed; see [docs/RELEASING.md](docs/RELEASING.md).

## Licence

MIT. See [LICENSE](LICENSE).
