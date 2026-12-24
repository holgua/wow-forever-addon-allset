# The dungeons

Every fact about a dungeon is here once (Holger, 23 Dec 2026). The add-on's lists and the Dungeon Climb page (`docs/climb/`) are written from it; the dungeon panel's details will be too.

- **`dungeons.json`**: IDs and numbers only. No names, no sentences, no translations.
- **`names.json`**: one English name per ID. In the game, quest and item names come from the game itself.
- **`bosses.json`**: what the boss window tells of a boss, in English sentences of our own.
- **`spells.json`**: what the bosses' spells do, in the game's own words. Only the Thunder Dome shows it; the add-on doesn't get it.
- **`thunder-dome.html`**: the Thunder Dome, the spec of the math that grades a party against a dungeon (Holger, 24 Dec 2026), below.

After a change run `python scripts/dungeons.py`, which writes `DungeonData.lua` and `AllSet_Bosses/BossTexts.lua`, then `python scripts/climb.py check` (a new ID may need a sentence on the climb page; a boss's text needs its German one in `docs/climb/bosses.de.json`), and put what `python scripts/dungeons.py changes` prints into the pull request: it tells the change by name. `python scripts/dungeons.py show deadmines` prints a dungeon with its names. The tests (`tests/areas/dungeon_data.py`) fail on a text in `dungeons.json`, an ID without a name, a name nothing uses, and a `DungeonData.lua` that isn't what the two files give.

## dungeons.json

`bands`: the dungeon panel's level columns, each `[from, to]`.

`instances`, the game's dungeons, in level order:

| Field | What it is |
| --- | --- |
| `key` | the quest filter's saved name; never change one |
| `map` | the game's map ID, left out where it isn't known. From retail: WoW Forever's client has no dungeon maps (1.60.1, 23 Dec 2026), so none of them answers there and a dungeon's quests are known by their IDs alone |
| `otherQuests` | quest IDs the quest filter lists that aren't in one of its dungeons below |

`dungeons`, a split one by its parts:

| Field | What it is |
| --- | --- |
| `id`, `instance` | its own key, and the game's dungeon it is (part of) |
| `faction` | `Alliance`, `Horde` or `both` |
| `zone` | the zone its entrance is in, a zone ID |
| `lastLevel` | the last level that still gives experience |
| `minutes`, `minutesFrom` | how long a run usually takes, and where that comes from: `recorded` (the median of recorded Forever runs, MetaBot), `videos` (the median of recorded videos), `half` (a split dungeon: half of the whole one's time, a guess); 22 Dec 2026. The Thunder Dome shows them, the add-on doesn't |
| `runs` | per faction, how many runs its quests take: `[fewest, most]` |
| `new` | new in WoW Forever |
| `enemies` | what a run kills: `levels` `[lowest, highest]`, how many `kinds`, about how many `kills` a run (a guess from the kinds), and `xpShare`, the percent of the kills that give experience at `lastLevel` and one level above (`null` not known; left out at 60) |
| `pull` | the hardest pull: `npc` (`count` of them for a pack), `parts` each `[level, weight]`, adds at their own level |
| `bosses` | below |
| `quests` | below |

A boss: `npc` (a list for a pair or a group, the first one the boss window's model; `group` when the group has a name of its own), `level` (`[lowest, highest]` for a group, `null` not known), `adds` (`null` not known; `more`: at least that many), `later` (how many more join during the fight, left out for none), `kind` (`rare` or `optional`: doesn't count for the levels), `drops` each `[item ID, chance in percent]` (`null` not known): every blue or better weapon and armor piece he drops (Holger, 23 Dec 2026), purple before blue, then by chance, not known last; no recipes, reagents or quest items.

Four more fields of a boss are for the Thunder Dome's pyramid alone (24 Dec 2026). They are in no rule and go neither into the add-on nor onto the climb page (`FIGHT_FACTS` in `scripts/dungeons.py`):

| Field | What it is |
| --- | --- |
| `wowheadLevel` | the level Wowhead's Forever page gives, `[lowest, highest]` for a range; left out where it gives none. Where it differs from `level`, `level` counts |
| `health`, `healthFrom` | per NPC `[health, the level it belongs to]`, and whose number it is: `classic` or `forever`. All are `classic` today: Questie's Forever file has Classic's health for every one of its NPCs, not Forever's own. wowcensus.io measures Forever's from players' combat logs, up to about level 29 on 24 Dec 2026, and shows about 30% more for the three bosses compared; not collected here yet |
| `spells` | spell IDs, each with its entry in `spells.json` |

A quest: `id`, `faction` (left out when everyone who can enter can do it), `level`, `from` (the level it can be taken at), `giver` (an NPC ID, or `{"item": ID}` or `{"object": ID}`), `zone` and `at` (where the giver is: zone ID, map coordinates), `xp`, `rewards` (item IDs; `[]` none, `null` not known), `target` (what it sends you to kill: `npc`, its `level`, the highest `of` so many; the one inside this dungeon), `filter: false` when the quest filter doesn't count it as this dungeon's.

Never typed, because it follows: the order in the dungeon's side panel (highest level first), the highest boss and its weight, how many quests, the quest filter's list (`scripts/dungeons.py`), the start levels and percentages (`DungeonRating.lua`).

## thunder-dome.html

The page a party and a dungeon go into and one number comes out of; its copy to look at: https://claude.ai/artifact/6ZLKPc5LnyqDqpZPTGpSs4. Its numbers stand in JSON blocks:

| Block | What it is |
| --- | --- |
| `spec` | every number the add-on uses, its only home: what each role counts (`roles`), a party's `seats`, what five can take (`canTake`), what is left without a tank or a healer (`missing`), the `typical` player's Power, what a level is worth (`curve`), the score's corners (`score`), what the highest boss and each of his adds weigh (`highestBoss`). `python scripts/dungeons.py` writes it into `DungeonData.lua` as `PR.DUNGEON_SPEC` |
| `ready` | what the page can switch on and the add-on doesn't use: Pace, the hardest pulls counted again, and `impact`, one unit for the party and the encounter (Holger, 24 Dec 2026): `counts` (`no` in the file), what each level is worth on both sides (`perLevel`), and the unit, `unit` for a damage player with Power 100 at `unitLevel`. A player's Impact is role x Power x level, an encounter's the sum of weight x level; it takes the place of `curve.below`, `curve.above` and `canTake`, and the cliff stays |
| `traces` | what each hardest pull's weight was made of, worked back from the number |
| `pyramid`, `facts`, `spells` | filled in when the page is built: the double pyramid's shares, colors and phrases, the dungeons above with everything known about each boss, and the bosses' spells |

`python scripts/dungeons.py page` builds it into `_thunder-dome/` (open that in a browser, not the source), `python scripts/dungeons.py sha256` prints its checksum. A change to the math starts on this page (`CLAUDE.md`, "The Thunder Dome is the spec of the dungeon math"); a merge that changes the checksum, a new fact about a dungeon too, updates the copy in the same thread, and the code janitor compares the two every night. `tests/areas/thunder_dome.py` runs the page's math against the add-on's.

Its section "From what we know to a fight's weight" is a pyramid (Holger, 24 Dec 2026: "We always boil down complexity to a single number 1+ steps"): at the base everything known about a fight and whether it counts, then the boss and his adds, then the weight, and at the top what that weight means for a party of each level. The part of its script between `// STEPS:` and `// END STEPS` takes a weight apart; the test checks that the steps add up to the weight the math uses. A fact that starts to count gets its step there.

## bosses.json

By the boss's NPC ID: a pair's first, a group's name where it has one (`the-seven`), as in `dungeons.json`.

| Field | What it is |
| --- | --- |
| `title` | the game's own, under the boss's name ("The Defias Kingpin"); left out when the game has none |
| `pronoun` | `him`, `her`, `it` or `them`: "Where to find her" |
| `story` | who the boss is and why they are there |
| `fight` | whom to kill first, what to look out for; with it the window shows no count of adds |
| `place` | where in the dungeon the boss is found |
| `sources` | the pages the texts were checked against, at least one |

A field no source says anything about is left out, and the window leaves its section out. The words are ours, never a guide's; no jargon ("adds", "pull", "aggro"), no ellipsis. `python scripts/dungeons.py texts` lists the bosses still without a text, by dungeon. The texts are kept out of memory until a boss is clicked: `AllSet_Bosses/`, an add-on of its own that the game loads on demand.

## spells.json

`spells`, by spell ID (the names are in `names.json`):

| Field | What it is |
| --- | --- |
| `does` | what it does to the party or for the enemy, words from the list `DOES` in `scripts/dungeons.py`; the pyramid groups the spells by them |
| `text` | the game's own description in WoW Forever; left out when it has none |
| `cast` | seconds, or `channeled`; left out for an instant one |
| `again` | its cooldown in seconds |
| `at60` | the numbers in the text are those for a level 60 enemy; lower ones do less |

`named`: the spells known by name only, by the boss as in `bosses.json`.

## What the bosses drop

`python scripts/drops.py` asks wago.tools (every weapon and armor piece of the live client), Wowhead's Forever tooltips (who drops it, how often) and Questie's WoW Forever data (who else drops it), and prints every difference to `dungeons.json` by name: "The Deadmines: Edwin VanCleef drops Cruel Barb (5191): 21% → 25%". It changes nothing and runs in no test: it needs the network, about 20 minutes, and keeps no answer in the repository.

- A tooltip names one boss only. An item several bosses share comes from Questie for the others, without a chance; only items that bind when picked up, because Questie lists world drops for whoever had one.
- Who fights beside a boss or after him and has drops of his own (Sneed, High Inquisitor Whitemane, Princess Moira Bronzebeard ...) counts for that boss: `ONE_FIGHT` in the script.
- A chance counts as changed from one percentage point on: they move by hundredths every day.
- At its end it lists the drops no source confirms. They stay: a tooltip that names another boss is no proof against one.

## Where it comes from

The Dungeon Climb's research (project files, `dungeon-quest-filter/ladder/`), its names matched to IDs in Questie's public WoW Forever data (github.com/Questie/QuestieDB) on 23 Dec 2026: every boss with a known drop checked against who drops it, every quest against its giver and faction. On the same day the lists became whole with `scripts/drops.py`. Three drops came from the Warcraft Wiki or their drop source: Obsidian Bauble (18316), The Blackrock Slicer (13285) and Nacreous Shell Necklace (22403, Classic's Diana's Pearl Necklace; to check in game).

What the pyramid shows beyond that was gathered on 24 Dec 2026: Wowhead's levels from its Forever tooltips, health from Questie's WoW Forever data, the bosses' spells from the Warcraft Wiki's ability lists, kept only where Wowhead's Forever pages still have the spell, with its text there. A boss's average hit and armor in Forever are on wowcensus.io (https://wowcensus.io/forever/npc/), measured from players' combat logs, up to about level 29 on 24 Dec 2026; they aren't collected here yet. No source gives his attack speed (76 dungeon guides searched). Blizzard raised enemy damage in dungeons from level 50 by 10% on 1 Dec 2026, so Classic's numbers would be wrong. The scripts that gathered it are in the project files, `refine/thunder-dome-fights/draft/sources/`.
