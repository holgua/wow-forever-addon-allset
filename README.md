# AllSet

**Is everyone all set? Find out in one click.**

AllSet is a group check for WoW Forever, made for whoever leads groups of new or returning players. Type `/allset` and every player on your group frames gets a badge:

- **Green tick:** has AllSet
- **Orange "!" and an orange frame outline:** doesn't have AllSet
- **Grey "-":** offline
- **Gold ring:** checking

Click a badge for that player's details: role, level and class, whether they have AllSet, where they are and whether they're online, AFK, dead or a ghost, the durability of their most worn equipped item (or which items are broken), how much buff food, plain food and drink they carry that fits their level (no drinks for warriors and rogues; for hunters, also the food their pet eats), their bag space: free slots in their normal bags, then in each type of special bag (Soul Bag, Quiver, Herb Bag and so on), and for Hunters, Warlocks, Shamans and Druids their one class reagent: Ammo, Soul Shard, Ankh or Rebirth seeds. The details stay current while they're open. Click the player's name in their details to open the **debug panel**, a collapsible tree like the game's Statistics tab, with everything AllSet knows about them: version, protocol, your last check and their answer, the shared rows and their fingerprints, each rule's result, every bag slot, the durability of every equipped item, the food and drink counts and every add-on with its state. Every value shows where it came from (your own game, or the player's AllSet over the network) and how old it is.

Unspent talent points make a player not ready too: their badge is orange and their details say how many points are unspent. New players often forget them after a level-up. Turn this off with `/allset talentpoints off`.

So does worn-out gear: a player whose most worn equipped item is below 30% durability, or broken, is not ready, and the chat line says which item, for example *"Chest at 18% durability"*. Set your own minimum with `/allset durability 50`, or turn it off with `/allset durability off`.

So does carrying no Ammo (Hunter), no Soul Shard (Warlock), no Ankh (Shaman) or no Rebirth seeds (Druid), once the player knows a spell that uses it. Turn this off with `/allset reagents off`.

Does your group use add-ons everyone needs, such as a boss-mod? Add them with `/allset require <name>`. Then the check also shows who is missing one or has it turned off: their badge is orange and their details list the add-ons that fail. Every player's details show how many of their add-ons are loaded, then each add-on with its state: the ones that aren't loaded first, then the loaded ones.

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
| `/allset require <name>` | Add one of your add-ons to the list everyone must have (up to 10; part of the name is enough) |
| `/allset unrequire <name>` | Remove an add-on from that list |
| `/allset addons` | Show that list |
| `/allset talentpoints on` or `off` | Whether unspent talent points make a player not ready (on at first) |
| `/allset reagents on` or `off` | Whether no Ammo, Soul Shard, Ankh or Rebirth seeds make a player not ready (on at first) |
| `/allset durability on`, `off` or a percentage | The lowest durability an equipped item may have before its player is not ready (30% at first) |
| `/allset minimap on` or `off` | Show or hide the AllSet button on the minimap |
| `/allset debug` | While you're not in a group: your own badge on your player frame, and your details when you click it (click your name for the debug panel). Sends nothing. Ends when you join a group or reload |
| `/allset help` | List the commands |

You can also click AllSet's round thumbs-up button on the edge of the minimap, or AllSet in the add-on menu next to it, to check the group. Drag the button to move it around the minimap. Right-click any badge to hide them all.

Players who are only being checked see nothing; their AllSet answers on its own. After your first check, AllSet checks again by itself when someone joins the group or comes online, and a player who installs AllSet turns green as soon as they log in.

Green and grey badges go away after 2 minutes; orange ones stay until the player has AllSet or you hide them. Badges are hidden during combat.

## What it shares

That AllSet is installed and its version number, how many talent points you haven't spent, how many of your class reagent you carry (Hunter, Warlock, Shaman and Druid only), how many slots are free in each of your bags and what type each special bag is, the current and maximum durability of each item you wear, how many items of buff food, plain food and drinks that fit your level you carry (and, for a hunter, how much food your pet eats), and every add-on you have installed with its state (loaded, disabled, out of date and so on). Your bag space, durability, food and drink and add-on list go only to group members whose AllSet asks for it, after they ran a check this session; your list of required add-ons is never sent. It goes as a hidden add-on message to your own group. It never posts in chat unless you click **Post to group**. Location and status come from your own game.

## Good to know

- WoW Forever only (interface 16001).
- Badges appear on Forever's default raid-style party and raid frames. With other frame add-ons (ElvUI and the like) there are no badges, but the chat lines still tell you everything.
- Checks run out of combat.

## Coming next

- **Town check:** repairs, bag space, food, drinks, ammo, reagents and level, before you leave town.
- **Door check:** buffs, Well Fed, talent points, pets and poisons, at the dungeon entrance.

## Development

```
pip install lupa
python tests/run_tests.py
luacheck .
```

The tests simulate whole groups (party, raid of 40, players joining, going offline and coming back, installing mid-session, combat), with every simulated player running its own copy of the add-on. They also hold AllSet to budgets: messages and bytes per check, no message over the game's add-on message limit, one roster scan and one redraw per frame however many events arrive, and memory that stays flat while players come and go.

Releases are built by the [BigWigs packager](https://github.com/BigWigsMods/packager) for every merge to main that changes the add-on; see [docs/RELEASING.md](docs/RELEASING.md).

## Licence

MIT. See [LICENSE](LICENSE).
