# The Dungeon Climb

The public page https://claude.ai/artifact/MW2pCG9gwPRowtgmJQu5po: every dungeon from level 13 to 60, for both factions, in English and German. It is written from the central dungeon file (`docs/dungeons/`), so it can't say anything else than the add-on (Holger, 23 Dec 2026).

**The page is built, never edited and never committed.** `python scripts/climb.py` puts it together as `_climb/index.html` from:

| From | What |
| --- | --- |
| `docs/dungeons/` | every fact: bosses, drops with their chance, quests, places, runs, enemies, the English names |
| `DungeonRating.lua` | the levels, the order and the percentages, worked out by the add-on's own code |
| `page.html` | the look and the code that draws it |
| `texts.en.json`, `texts.de.json` | the sentences, one line per ID; `{start}`, `{zone}` and the like are filled in, never typed |
| `docs/dungeons/bosses.json` | a boss's title, story, fight and place, the same the game's boss window shows; on the page only in the window a click on the boss opens (Holger, 23 Dec 2026), never in the ladder |
| `bosses.de.json` | the same texts in German, by the same IDs, in the tone of the game's German quest texts, with its German names and titles; `pronoun` is `ihn`, `sie` or `es` ("Wo Ihr ihn findet") |
| `names.de.json` | the German names by ID; a name it doesn't have is shown in English |
| `tooltips.en.json`, `tooltips.de.json` | the items' tooltips from Wowhead by item ID; `{chance}` is the central file's drop chance; the page leaves it and "Dropped by" out for a boss whose chance isn't known |
| `sources.json` | where a quest was found (Icy Veins `iv`, Warcraft Tavern `wt`, Warcraft Wiki `wk`; Questie when it isn't listed) and how a dungeon's enemies were counted |

## The sentences

- `page`: the page's own sentences. A pair `one` and `many` goes by the number `n`. The names starting with `hover` are the sentences behind a level range.
- `dungeon`: `part` (which part of a split dungeon), `pull` (a pack's name in a sentence), `noQuestsAlliance`, `noQuestsHorde`.
- `boss`: his adds in words, in the ladder (in his window only while he has no `fight` text, which says whom to kill first), by his NPC ID (the first one's of a pair, a group by its name in the central file).
- `quest`: `task`; `place`, when it is more than zone and coordinates; `giver`, when it is more than a name; `rewardNotes` (a word on one reward, by item ID); `moreRewards` (what has no item ID). `1740@shadowfang-back` is what a quest of two dungeons says in that one.

## After a change

1. A fact changes in `docs/dungeons/`, never here. When a start or a last level moves, `python scripts/climb.py runs` writes the runs that follow. A new drop needs its tooltip in both languages: `https://nether.wowhead.com/forever/tooltip/item/<ID>`, German with `?locale=3`, without its comments, links and sell price, the chance as `{chance}`. A boss's text changed or added in `docs/dungeons/bosses.json` needs the same in `bosses.de.json`: a missing one is found, one that no longer says the same is not. Then `python scripts/climb.py check` names every sentence, name or tooltip that is missing or left over. `tests/areas/climb.py` runs it too.
2. After the merge, compare `python scripts/climb.py sha256` with the public page's checksum (`list_files` of the claude-artifacts server, artifact `a60475d3-6e4b-4733-b438-646b6b689f14`). When they differ, the thread that merged builds the page and updates the artifact with `_climb/index.html`.
3. Corrected numbers and facts go out with the merge. A change to how the page looks or what it says waits for Holger's OK, on a private preview.

The code janitor compares the two checksums every night. A change to the rating (`DungeonRating.lua`, the Tome of Formulae's colours) changes the page too.
