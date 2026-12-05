# AllSet

**Is everyone all set? Know before the first pull, without asking.**

You lead a group of new or returning players to a dungeon in WoW Forever. At the door it turns out the tank's chest is at 12% durability, the healer has no drinks, the hunter is out of ammo, someone has three unspent talent points and someone else has no boss mod. You find out at the first wipe, or by asking five people five questions in chat.

AllSet answers those questions without asking. It checks the group by itself, when the group forms, someone joins or comes back online, or you log in or reload; nobody has to type anything. Type `/allset` for the result in chat: who has AllSet, who doesn't, who is offline and who isn't ready, and why. The **details panel** (below) shows each player's gear, bags, food, potions, trainer spells, weapon skills and add-ons; your own shows what to sort out before you leave town. Type `/allset debug` for the **debug panel** of the group member you have targeted, or your own with no one targeted: a collapsible tree like the game's Statistics tab, with everything AllSet knows about them: their name as the group frames show it, class, level, role and where they are, their AllSet version, unspent talent points, their equipment (every slot with the item's name, item level and durability, or "Not equipped"), how much buff food, plain food and drink they carry that fits their level (no drinks for warriors and rogues; for hunters, also the food their pet eats), for Hunters, Warlocks, Shamans and Druids their one class reagent (Ammo, Soul Shard, Ankh or Rebirth seeds), free slots in their normal bags and in each type of special bag, every add-on with its state, and a Cache category about what AllSet holds for the whole group: how many values, which players are in sync, which values the game didn't give and why, and which keys are read and written most, and a Network category about AllSet's messages: how many go and come each second, how long answers and rows take to arrive, what the game throttled or AllSet gave up, and the largest messages. A **Changelog** tab lists what changed in each version, the newest open, the ten newest a bar each, the rest under *Older versions*. The panel shows the facts; whether a player is ready is in the chat line. Every value shows where it came from (your own game, or the player's AllSet over the network) and how old it is, and stays current while the panel is open. Click a category bar to close or open it; what you close stays closed. The categories fill as many columns as it takes to fit your screen without scrolling. Drag the panel to move it; it opens there from then on.

Unspent talent points make a player not ready too: the chat line says how many points are unspent. New players often forget them after a level-up.

So does worn-out gear: a player whose Condition, the whole character's as the details panel shows it (durability, how far the items are behind their wearer's level, and empty slots they could fill), is below 30% is not ready, and the chat line says so, for example *"Condition 25% (min. 30%)"*.

So does carrying no Ammo (Hunter), no Soul Shard (Warlock), no Ankh (Shaman) or no Rebirth seeds (Druid), once the player knows a spell that uses it.

Pawn and Questie are the add-ons everyone needs. The check shows who is missing one or has it turned off: the chat line names the add-ons that fail. Every player's panel shows how many of the required add-ons they have loaded, *2 / 3*, and how many others they have; hover either for the names.

These settings can't be changed yet: a settings window comes in a later version.

When you type `/allset`, your chat gets one line only you see, for example *"3 of 5 have AllSet. Not installed: Dax Ironfoot. Offline: Eli Dawnshade. [Post to group]"*. Click **[Post to group]** to tell the missing players where to get it.

## Install

- **CurseForge app:** select your WoW Forever installation, search for **AllSet**, install.
- **By hand:** close the game and unzip into `World of Warcraft\_forever_\Interface\AddOns`, so you get an `AllSet` folder there.

Everyone in the group needs it. Tell your group: *"Install AllSet from CurseForge, game version WoW Forever."*

## Use

| Command | What it does |
| --- | --- |
| `/allset` | Check the group now and get the result in chat |
| `/allset debug` | Open the debug panel of the group member you have targeted, or your own |
| `/allset selftest` | AllSet looks at its own buttons and your details panel and says in chat what is wrong; it asks you to open your character window (`/allset selftest shots` also takes screenshots) |
| `/allset help` | List the commands |

Click AllSet's round thumbs-up button on the edge of the minimap, or the AllSet tab below the character window's side tabs, to open your own **details panel**; its tabs switch it to any other player in your group. The details panel shows only what you need to know. Its header looks like the game's character window: your portrait, your name, *Level 22 Paladin* and where you are. Below it, AddOns in two rows: Required, a bar of the required add-ons you have loaded, *2 / 3*, green when all are, red otherwise (hover it for each one's version, or Disabled or Missing in orange), and Others, how many other add-ons you have on a full grey bar (hover it for each one's full name and version); free slots in your normal bags and each type of special bag (*8 / 54 free*), under Consumables how much buff food, plain food, drink, good health potions and good mana potions (ones that restore at least 10% of your health or mana) you have left (*3 left*), bag bars that fill up as your bags do and food and potion bars that empty as you use them, each turning yellow, then red, when it needs you (plain food counts the buff food too, since buff food heals as well: a player with plenty of it shows no red for little plain food, and the buff food shows as a striped stretch after the plain food on its bar; hover a bar for each bag, or each food or drink with its count and level, or each potion with what one heals, *heals 34%*, under the rule, *Each heals at least 10% of full health (94)*; then what you carry that doesn't count and why, and the bar's colour scale); unspent talent points in green or red; the talent trees with points, *Arms 8, Fury 3* (click it to see all three talent trees as the game's talent window draws them, every talent with its rank, hover one for its tooltip); the level of the last class trainer visit, red when trainer spells came in after it, and *Spells to learn*, how many trainer spells the player has the level for and hasn't learned (hover it for the spells and what they cost; AllSet keeps the trainer's list from each visit, so both say Unknown until it has seen the player at their class trainer once); a bar of the weapon skills the player knows out of all their class can use, *5 / 14*, always green (hover it for the weapon masters of their faction that teach the missing ones, each with its cost, then the ones learned and what the rest costs in all); and the condition of your whole equipment in one bar (100% is new, 0% worn out), a weighted average where head, chest, legs and the main hand count the most (hover it to see every item on one strip from red to green like an item's scale, its icon above the strip at its age and below it at its durability, the worst framed in white; hold Shift for two charts: what age leaves of an item, with a dot for each of your items, and how long items last at each level and rarity); and your equipment laid out like the game's character window around your character in 3D (the class crest while a player is too far away or in another zone), in its slot frames, each item framed in its quality colour, its icon with a bar for its condition, the lower of the durability it has left and what its age leaves (how many levels you are past the level it requires; age counts for more at higher levels and less on better items; heirlooms never age), green, yellow or red (hover it for the item, its level, its condition with its durability and its age, *New*, *Worn* or *Old*, and a scale that shows where it sits, worn out on the left in red to new on the right in green, like every condition bar); an empty slot you could fill shows an empty red bar and counts as 0% in the condition (not the shirt or tabard, not the off hand next to a two-handed weapon, not a Paladin's, Druid's or Shaman's relic slot unless Pawn sees one in the bags); an empty ranged slot you have no weapon skill for is dimmed and says which ranged weapons your class could learn; an empty head or neck slot before level 25, trinket before 30, shoulder or ring before 15 or back before 3 shows from which level it is available and doesn't count. For a player with the Pawn add-on, a green arrow marks a slot with an upgrade waiting in the bags. Click the Bags row, or a special bag's row such as Reagent Bag, to see what is in those bags: a bag window beside the panel shows each bag with its free slots and every item with its stack count, framed in its quality colour (hover an item for its tooltip); click the row again to close it. Tabs down the panel's right edge, one per group member with their class crest, switch it to another player. Drag each panel on its own; each opens where you left it. Click AllSet in the add-on menu next to it to check the group. Drag the button to move it around the minimap.

**On the group frames**, a round badge right below each player's role icon shows where they stand: a thumbs-up for has AllSet, a yellow thumbs-down for not ready, a red thumbs-down for no AllSet, an hourglass while AllSet is checking, grey for offline. Hover the badge: the game's own tooltip for that player gets a line saying what it means, *AllSet: Not ready*, with every reason under it, *Questie: Missing*, *2 unspent talent points*. The badge takes no clicks and no hover of its own, so healers' click-casting, mouseover heals and the player's menu work on it as on the rest of the frame, in combat too.

Players who are only being checked see nothing but the badges; their AllSet answers on its own. After your first check, AllSet checks again by itself when someone joins the group or comes online, and a player who installs AllSet shows as having it as soon as they log in.

## What it shares

That AllSet is installed and its version number, how many talent points you haven't spent, how many of your class reagent you carry (Hunter, Warlock, Shaman and Druid only), how many slots are free in your normal bags and in each type of special bag you carry, the item ID, item level and durability of each item you wear, the buff food, plain food, drinks, health and mana potions and Healthstones you carry, with each one's required level and what a potion restores (the leader's AllSet decides what fits your level: a potion when it restores at least 10% of your health or mana) (and, for a hunter, your pet's level and the item level of each food it eats), and every add-on you have installed with its state (loaded, disabled, out of date and so on), which add-ons belong together (read from their files) and their versions, the level of your last class trainer visit and how many of its spells you have the level for and haven't learned, and which weapon skills you know (Shield and Dual Wield too). Your bag space, equipment, food, drink and potions and add-on list go to your group when a member's AllSet asks for them, once for everyone who lacks them. Each of your bags (its item ID and free and total slots) and each food, drink, potion and Healthstone in your bags (item ID, count, kind, required level and what a potion restores) go only when a group member hovers one of your bars in their details panel, and what is in each bag slot (item ID, stack count and random suffix) only while a group member's bag window shows your bags, your talent trees (each talent's place, rank, spell and arrows) only while a group member's details panel shows you, and so do the names, ranks, levels and costs of those trainer spells; your list of required add-ons is never sent. It goes as a hidden add-on message to your own group, with a short hello once a minute so the group knows your AllSet is still there. It never posts in chat unless you click **Post to group**. Location and status come from your own game.

## Good to know

- WoW Forever only (interface 16001).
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
