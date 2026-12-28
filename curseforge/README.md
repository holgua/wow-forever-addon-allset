# AllSet's CurseForge page

The CurseForge page as it should be: [curseforge.com/wow/addons/allset](https://www.curseforge.com/wow/addons/allset), project 1846214 (Holger, 6 Dec 2026). CurseForge has an API for file uploads only, so everything here is brought onto the page in the authors console, by hand or by the deployment skill ([.claude/skills/deploy/SKILL.md](../.claude/skills/deploy/SKILL.md)) in the Claude app's browser, with Holger's OK on the version. The deployment skill keeps `description.md` current at each release and decides its wording itself (Holger, 8 Dec 2026). Change the page here first, in a pull request, then deploy.

| File | What it is | Where it shows |
| --- | --- | --- |
| `description.md` | The page's text, Markdown (the console's Description tab, Markdown mode). The one full description of what AllSet does for players; `README.md` points here. American English, the design rules apply, every command named must be one AllSet has | The page's Description |
| `page.json` | Name, summary (at most 256 characters), categories, license, distribution, comments, Unlisted, project pages, source and issue links, default relations; `notOnPage` lists words the page must not use (features dropped for now) | Title, search results, the CurseForge app, sidebar, Relations |
| `coverage.json` | Every golden picture in `tests/visual/golden/` (so every screen and tooltip AllSet has), sorted: `card`, the gallery card that shows it, or `skip`, why the page leaves it out. A new golden picture fails `curseforge_tests` until its pull request sorts it (Holger, 8 Dec 2026: a new feature gets a card or a reason, decided when it is built) | Which features the gallery shows |
| `gallery.json` | Each gallery image: file, title, description, `featured` (shown above the description), `liveId` once uploaded, and for a card made from a screenshot its words, which screenshot (`of` and `in`: which place's hover or click, such as `Durability` and `bad`, on a screen that has one screenshot per place; `part`: only that part of it, left, top, right and bottom as shares; `behind`: the simulated players whose names lie behind the hover shown and get no stripe), `madeFrom` (the version the screenshot was taken on; the deploy skill makes a card again when its screen changed since) and `liveFrom` (the version of the copy on the page) | The gallery and the featured image |
| `images/` | The gallery images, 1600 x 900 PNG. `01-hero.png` is drawn by hand; the others are cards from in-game screenshots (`scripts/curseforge_cards.py`) | Gallery |
| `logo.png` | The project's avatar, 400 x 400 PNG: the add-on's own icon | Next to the name everywhere |
| `cards/common.css` | The cards' look | |
| `read_live.js` | Reads the live settings in the authors console (read only) and returns them with their SHA-256, so `scripts/curseforge_page.py` can tell that `live.json` arrived unchanged | |

Relations go to CurseForge two ways and say the same: `.pkgmeta`'s `optional-dependencies` with every uploaded file, `page.json`'s `defaultRelations` in the console for files uploaded by hand. `python scripts/curseforge_page.py check` (run by the tests) checks all of it.

Not here because the console's API doesn't show them: the issue tracker link (legacy settings, Issues), the author name and the project's members.
