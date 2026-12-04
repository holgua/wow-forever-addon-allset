# AllSet

**Is everyone all set? Know before the first pull, without asking.**

You lead a group of new or returning players to a dungeon in WoW Forever. At the door it turns out the tank's chest is at 12% durability, the healer has no drinks, the hunter is out of ammo, someone has three unspent talent points and someone else has no boss mod. You find out at the first wipe, or by asking five people five questions in chat.

AllSet answers those questions on your group frames. Every player gets a round badge by itself, when the group forms, someone joins or comes back online, or you log in or reload; nobody has to type anything. Click a badge to see why: that player's gear, bags, food, potions, trainer spells and add-ons. Your own panel shows what to sort out before you leave town. Type `/allset` to check again any time:

- **Thumbs-up on green** (AllSet's icon): has AllSet and is ready
- **Thumbs-down on yellow, with an orange frame outline:** not ready
- **Thumbs-down on red, with an orange frame outline:** doesn't have AllSet
- **Hourglass on blue:** checking
- **Plain grey:** offline

Click a badge to open that player's **details panel** (below). Type `/allset debug` for the **debug panel** of the group member you have targeted, or your own with no one targeted: a collapsible tree like the game's Statistics tab, with everything AllSet knows about them: their name as the group frames show it, class, level, role and where they are, their AllSet version, unspent talent points, their equipment (every slot with the item's name, item level and durability, or "Not equipped"), how much buff food, plain food and drink they carry that fits their level (no drinks for warriors and rogues; for hunters, also the food their pet eats), for Hunters, Warlocks, Shamans and Druids their one class reagent (Ammo, Soul Shard, Ankh or Rebirth seeds), free slots in their normal bags and in each type of special bag, every add-on with its state, and a Cache category about what AllSet holds for the whole group: how many values, which players are in sync, which values the game didn't give and why, and which keys are read and written most, and a Network category about AllSet's messages: how many go and come each second, how long answers and rows take to arrive, what the game throttled or AllSet gave up, and the largest messages. A **Changelog** tab lists what changed in each version, the newest open, the ten newest a bar each, the rest under *Older versions*. The panel shows the facts; whether a player is ready is on the badge and in the chat line. Every value shows where it came from (your own game, or the player's AllSet over the network) and how old it is, and stays current while the panel is open. Click a category bar to close or open it; what you close stays closed. The categories fill as many columns as it takes to fit your screen without scrolling. Drag the panel to move it; it opens there from then on.

Unspent talent points make a player not ready too: their badge shows not ready and the chat line says how many points are unspent. New players often forget them after a level-up. Turn this off with `/allset talentpoints off`.

So does worn-out gear: a player whose most worn equipped item is below 30% durability, or broken, is not ready, and the chat line says which item, for example *"Chest at 18% durability"*. Set your own minimum with `/allset durability 50`, or turn it off with `/allset durability off`.

So does carrying no Ammo (Hunter), no Soul Shard (Warlock), no Ankh (Shaman) or no Rebirth seeds (Druid), once the player knows a spell that uses it. Turn this off with `/allset reagents off`.

AllSet starts with Pawn and Questie as the add-ons everyone needs. Does your group use others, such as a boss-mod? Add them with `/allset require <name>`, or take one off with `/allset unrequire <name>`. The check shows who is missing one or has it turned off: their badge shows not ready and the chat line names the add-ons that fail. Every player's panel shows how many of their add-ons are loaded, then each add-on with its state.

When you type `/allset`, your chat gets one line only you see, for example *"3 of 5 have AllSet. Not installed: Dax Ironfoot. Offline: Eli Dawnshade. [Post to group]"*. Click **[Post to group]** to tell the missing players where to get it.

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
| `/allset debug` | Open the debug panel of the group member you have targeted, or your own |
| `/allset selftest` | AllSet looks at its own badges, buttons and your details panel and says in chat what is wrong; it asks you to open your character window (`/allset selftest shots` also takes screenshots) |
| `/allset help` | List the commands |

Click AllSet's round thumbs-up button on the edge of the minimap, the AllSet button at the bottom left of your character sheet, or the AllSet tab below the character window's side tabs, to open your own **details panel**; a badge opens the same panel for that player. The details panel shows only what you need to know. Its header looks like the game's character window: your portrait, your name, *Level 22 Paladin* and where you are. Below it: the AddOns you have, each once by a short name (Questie, not QuestieDB or its libraries; PRR for PRR: Professions Recipes Reagents), AllSet and the add-ons you require in green, the ones not loaded in grey with why, a required one that is off or missing in orange (hover the list for each one's full name and version); free slots in your normal bags and each type of special bag (*8 / 54 free*), under Consumables how much buff food, plain food, drink, good health potions and good mana potions (ones that restore at least 10% of your health or mana) you have left (*3 left*), bag bars that fill up as your bags do and food and potion bars that empty as you use them, each turning yellow, then red, when it needs you (hover a bar for each bag, or each food or drink with its count and level, or each potion with what one heals, *heals 34%*, under the rule, *Each heals at least 10% of full health (94)*; then what you carry that doesn't count and why, and the bar's colour scale); unspent talent points in green or red; the level of the last class trainer visit, red when trainer spells came in after it, and how many trainer spells the player has the level for and hasn't learned (hover it for the spells and what they cost; AllSet keeps the trainer's list from each visit, so both say Unknown until it has seen the player at their class trainer once); and the condition of your whole equipment in one bar (100% is new, 0% worn out), a weighted average where head, chest, legs and the main hand count the most (hold Shift over it for two charts: what age leaves of an item, with a dot for each of your items, and how long items last at each level and rarity); and your equipment laid out like the game's character window around your character in 3D (the class crest while a player is too far away or in another zone), in its slot frames, each item framed in its quality colour, its icon with a bar for its condition, the lower of the durability it has left and what its age leaves (how many levels you are past the level it requires; age counts for more at higher levels and less on better items), green, yellow or red (hover it for the item, its level, its condition with its durability and its age, *New*, *Worn* or *Old*, and a scale that shows where it sits, worn out on the left in red to new on the right in green, like every condition bar); an empty ring, trinket, neck or back slot you are too low to fill shows from which level it is available. For a player with the Pawn add-on, a green arrow marks a slot with an upgrade waiting in the bags. Click the Bags row, or a special bag's row such as Reagent Bag, to see what is in those bags: a bag window beside the panel shows each bag with its free slots and every item with its stack count, framed in its quality colour (hover an item for its tooltip); click the row again to close it. Tabs down the panel's right edge, one per group member with their class crest, switch it to another player. Drag each panel on its own; each opens where you left it. Click AllSet in the add-on menu next to it to check the group. Drag the button to move it around the minimap. Right-click any badge to hide them all.

Players who are only being checked see nothing; their AllSet answers on its own. After your first check, AllSet checks again by itself when someone joins the group or comes online, and a player who installs AllSet gets the thumbs-up as soon as they log in.

Every badge stays as long as the player is in your group, so you can always click it for their details; right-click hides them all. Badges are hidden during combat.

## What it shares

That AllSet is installed and its version number, how many talent points you haven't spent, how many of your class reagent you carry (Hunter, Warlock, Shaman and Druid only), how many slots are free in your normal bags and in each type of special bag you carry, the item ID, item level and durability of each item you wear, how many items of buff food, plain food, drinks, health potions and mana potions that fit your level you carry (a potion when it restores at least 10% of your health or mana) (and, for a hunter, how much food your pet eats), and every add-on you have installed with its state (loaded, disabled, out of date and so on), which add-ons belong together (read from their files) and their versions, the level of your last class trainer visit and how many of its spells you have the level for and haven't learned. Your bag space, equipment, food, drink and potions and add-on list go to your group when a member's AllSet asks for them, once for everyone who lacks them. Each of your bags (its item ID and free and total slots) and each food, drink, potion and Healthstone in your bags (item ID, count, kind and whether it counts) go only when a group member hovers one of your bars in their details panel, and what is in each bag slot (item ID, stack count and random suffix) only while a group member's bag window shows your bags, and so do the names, ranks, levels and costs of those trainer spells; your list of required add-ons is never sent. It goes as a hidden add-on message to your own group, with a short hello once a minute so the group knows your AllSet is still there. It never posts in chat unless you click **Post to group**. Location and status come from your own game.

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
