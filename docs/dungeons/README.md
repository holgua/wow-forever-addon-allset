# The dungeons

Every fact about a dungeon is here once (Holger, 23 Dec 2026). The add-on's lists and the Dungeon Climb page (`docs/climb/`) are written from it; the dungeon panel's details will be too.

- **`dungeons.json`**: IDs and numbers only. No names, no sentences, no translations.
- **`names.json`**: one English name per ID. In the game, quest and item names come from the game itself.

After a change run `python scripts/dungeons.py`, which writes `DungeonData.lua`, then `python scripts/climb.py check` (a new ID may need a sentence on the climb page), and put what `python scripts/dungeons.py changes` prints into the pull request: it tells the change by name. `python scripts/dungeons.py show deadmines` prints a dungeon with its names. The tests (`tests/areas/dungeon_data.py`) fail on a text in `dungeons.json`, an ID without a name, a name nothing uses, and a `DungeonData.lua` that isn't what the two files give.

## dungeons.json

`bands`: the dungeon panel's level columns, each `[from, to]`.

`instances`, the game's dungeons, in level order:

| Field | What it is |
| --- | --- |
| `key` | the quest filter's saved name; never change one |
| `map` | the game's map ID, left out where Forever's isn't known yet |
| `otherQuests` | quest IDs the quest filter lists that aren't in one of its dungeons below |

`dungeons`, a split one by its parts:

| Field | What it is |
| --- | --- |
| `id`, `instance` | its own key, and the game's dungeon it is (part of) |
| `faction` | `Alliance`, `Horde` or `both` |
| `zone` | the zone its entrance is in, a zone ID |
| `lastLevel` | the last level that still gives experience |
| `runs` | per faction, how many runs its quests take: `[fewest, most]` |
| `new` | new in WoW Forever |
| `enemies` | what a run kills: `levels` `[lowest, highest]`, how many `kinds`, about how many `kills` a run (a guess from the kinds), and `xpShare`, the percent of the kills that give experience at `lastLevel` and one level above (`null` not known; left out at 60) |
| `pull` | the hardest pull: `npc` (`count` of them for a pack), `parts` each `[level, weight]`, adds at their own level |
| `bosses` | below |
| `quests` | below |

A boss: `npc` (a list for a pair or a group; `group` when the group has a name of its own), `level` (`[lowest, highest]` for a group, `null` not known), `adds` (`null` not known; `more`: at least that many), `later` (how many more join during the fight, left out for none), `kind` (`rare` or `optional`: doesn't count for the levels), `drops` each `[item ID, chance in percent]` (`null` not known).

A quest: `id`, `faction` (left out when everyone who can enter can do it), `level`, `from` (the level it can be taken at), `giver` (an NPC ID, or `{"item": ID}` or `{"object": ID}`), `zone` and `at` (where the giver is: zone ID, map coordinates), `xp`, `rewards` (item IDs; `[]` none, `null` not known), `target` (what it sends you to kill: `npc`, its `level`, the highest `of` so many; the one inside this dungeon), `filter: false` when the quest filter doesn't count it as this dungeon's.

Never typed, because it follows: the order in the dungeon's side panel (highest level first), the highest boss and its weight, how many quests, the quest filter's list (`scripts/dungeons.py`), the start levels and percentages (`DungeonRating.lua`).

## Where it comes from

The Dungeon Climb's research (project files, `dungeon-quest-filter/ladder/`), its names matched to IDs in Questie's public WoW Forever data (github.com/Questie/QuestieDB) on 23 Dec 2026: every boss with a known drop checked against who drops it, every quest against its giver and faction. Three drops came from the Warcraft Wiki or their drop source: Obsidian Bauble (18316), The Blackrock Slicer (13285) and Nacreous Shell Necklace (22403, Classic's Diana's Pearl Necklace; to check in game).
