# AllSet

**Know who in your group isn't ready, and why, without asking.**

AllSet is a WoW Forever add-on for leaders of parties of up to five players and their parties (raids aren't supported for now): worn-out gear, unspent talent points, no drinks, no Ammo, a required add-on missing. Every player in the group installs it; a badge on each group frame shows who has AllSet, and the AllSet window's Details tab shows every player's gear, bags, food, potions, talents and add-ons.

**Players: get it from [CurseForge](https://www.curseforge.com/wow/addons/allset).** The CurseForge page and [AllSet's website](https://allset-forever.pages.dev/) describe everything AllSet does, with pictures. This page is for testers, bug reports and development.

## Test versions

Every change becomes a test version (an alpha) on [GitHub Releases](https://github.com/holgua/wow-forever-addon-allset/releases). Only the versions Holger picks go to CurseForge. [docs/TESTERS.md](docs/TESTERS.md) has both ways to get them: the CurseForge app, or a script that installs the newest version.

## Bugs and ideas

Open an [issue](https://github.com/holgua/wow-forever-addon-allset/issues). For anything on screen, add a screenshot.

Testers who install with the script also get AllSet-Tests, AllSet's self test as an add-on of its own (never on CurseForge): `/allset-tests` lists its commands and what it keeps; `/allset-tests screenshot` looks at AllSet's own buttons, windows, hovers and clicks, takes a screenshot of each window, and opens a window with the results, ready to copy. The last run is kept in AllSet-Tests' saved variables until `/allset-tests purge` removes it (`python scripts/selftest_report.py <WoW Forever folder> --purge` deletes the screenshots). Alone, `/allset-tests simulate` fills your party with four simulated players (all set, not ready, in between, no AllSet) until no AllSet window has shown for 10 s, so you can look at the AllSet window without a group; the self test uses them when you run it alone.

## Commands

| Command | What it does |
| --- | --- |
| `/allset` | Check the group now: the badges and the Details tab show the result |
| `/allset changelog` | What changed for players, by stage (every alpha in the stable version it led to), newest open; type it again to close the window |
| `/allset dungeons` | The AllSet window's Dungeons tab: the dungeons by level, how ready the party is for each, and the bosses, drops and quests of the one you click; type it again to close it |
| `/allset help` | List the commands |

## What it shares

That AllSet is installed and its version number, how many talent points you haven't spent, how many of your class reagent you carry (Hunter, Warlock, Shaman and Druid only), which talent tree you have the most points in (Paladin, Shaman, Druid, Rogue and Warlock only), whether a Rogue's weapons have poison on and a Warlock's Healthstone and Soulstone are made, how many slots are free in your normal bags and in each type of special bag you carry, the item ID, item level, enchant and random suffix of each item you wear and its durability in 5% steps, your maximum health and mana, for which slots Pawn sees an upgrade in your bags and how much better it is, by how many of your Pawn scales (with Pawn installed), your game's language, the buff food, plain food, drinks, health and mana potions and Healthstones you carry, with each one's required level and what a potion restores (the leader's AllSet decides what fits your level: a potion when it restores at least 10% of your health or mana) (and, for a hunter, your pet's level and the item level of each food it eats), and every add-on you have installed with its state (loaded, disabled, out of date and so on), which add-ons belong together, their titles and their versions (read from their files), the level of your last class trainer visit and how many of its spells you have the level for and haven't learned, which weapon skills you know (Shield and Dual Wield too), how many quests in your quest log are ready to turn in, how many it holds and the most it can hold, your framerate and network latency over the last 15 minutes (lowest, typical and highest, leaving out loading screens, AFK and time with the game in the background), your experience (what is left to the next level and rested, rounded to about 1% of the level, or that you are at the maximum level), whether you have unread mail and how many mails your inbox showed and held beyond them at your last mailbox visit, and a fingerprint of your Hearthstone; these go with your hello once a minute, and within 2 seconds while a group member's AllSet window shows you. Your bag space, equipment, food, drink and potions go to your group when they change, and so does where your Hearthstone is set with when its cooldown ends (in the realm's time) or that it isn't in your bags, and your add-on list when a member's AllSet asks for it, once for everyone who lacks it. While a group member's AllSet window shows you, your AllSet sends your changes within 2 seconds instead of 30; their AllSet tells yours which players its windows show, which of the details below they need and, while its quest panel is open, which quest it shows. Each of your bags (its item ID and free and total slots) and each food, drink, potion and Healthstone in your bags (item ID, count, kind, required level and what a potion restores) go only while a group member has the Details tab open or hovers one of your bars on it, and what is in each bag slot (item ID, stack count and random suffix) only while a group member's bag window shows your bags, your talent trees (each talent's place, rank, spell and arrows) only while a group member's talent window shows you, and so do the names, ranks, levels and costs of those trainer spells; each quest in your log (its ID and level, whether it is ready to turn in and the zone, class or profession it is filed under), the last 5 quests you turned in (ID, level and when) and which of the group's quests you finished before go only while a group member hovers your Quest log bar or has the party panel open; how far you are with each quest's objectives, and a quest's page as your game shows it (its text, objectives and rewards), only while a group member's quest panel is open; your list of required add-ons is never sent. It goes as a hidden add-on message to your own group, with a short hello once a minute so the group knows your AllSet is still there. It never posts in chat. Location and status come from your own game.

## Development

```
pip install lupa pillow==13.0.0
python tests/run_tests.py
luacheck .
```

The tests simulate whole groups (parties, a raid of 40 as a load test, players joining, going offline and coming back, installing mid-session, combat), with every simulated player running its own copy of the add-on, and hold AllSet to budgets for messages, work per frame and memory. [CLAUDE.md](CLAUDE.md) has the design rules and the code map, [docs/TESTING.md](docs/TESTING.md) the tests.

Every merge to main that changes the add-on becomes the next alpha on GitHub Releases, built by the [BigWigs packager](https://github.com/BigWigsMods/packager) ([docs/RELEASING.md](docs/RELEASING.md)). A version goes to CurseForge only when Holger names it; the CurseForge page's text, settings and gallery are kept in [curseforge/](curseforge/) and brought onto the page with the deployment skill ([.claude/skills/deploy/SKILL.md](.claude/skills/deploy/SKILL.md)).

## License

MIT. See [LICENSE](LICENSE).
