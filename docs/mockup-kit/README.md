# The mock-up kit

The game's look for the interactive mock-ups threads publish as artifacts (Holger, 9 Dec 2026: "make the mockup
artifacts look like the game"). Every UI mock-up uses it, so a design is judged in the look the player will see.

- `kit.css`: the pieces, drawn in CSS: a window (metal rim, title bar, red close button; `.grounded` gives it the game window's brighter ground, and a `.wow-inset` in it the darker inset the rows sit on), the details panel's header
  (portrait with the level, class in its colour, readiness phrase), category plates, rows (gold key, value or bar), bars in
  the grades' colours, header A's pieces (`.wow-lvl`, `.wow-mail`, `.wow-pin`, `.wow-sep`, `.wow-hs`, `.wow-xp`), the game's tooltip, side tabs, equipment slots, party frames with AllSet's badge, a game button, the party panel's section header with its fold arrow and fading gold rule (`.wow-cat`, `.wow-cat-arrow`), a dropdown menu with tick boxes (`.wow-menu`) and a small icon button on a category line (`.wow-iconbtn`, the quest filter's funnel).
- The pointer's light (15 Dec 2026): put `.wow-clk` on what a click acts on and it lights under the pointer as the game
  does (`.wow-line` a quest line in its own colour, `.wow-tab` the tab glow, `.wow-glow` a small round glow), and drops
  1 px while held; a row that only has a tooltip stays dark (rows no longer get a gold outline on hover, only `.selected`).
- `kit.js`: `WoW.panel`, `WoW.row`, `WoW.bar`, `WoW.unit`, `WoW.slot`, `WoW.tooltipHTML` build them as HTML strings;
  `WoW.bind(document)` gives every element with `data-tip` the game's tooltip (right of it, inside the window, also on
  keyboard focus); `WoW.setBar(el, fill, text, grade)` moves a bar (the fill glides, as AllSet's panels move).
  `WoW.CLASS` and `WoW.QUALITY` are the game's class and item quality colours.
- `sample.html`: every piece in use, with a font and size switch and a motion button. Start a mock-up from it.

## Using it in a mock-up

Publish the artifact from files (`publish_files`): your `index.html` with `kit.css` and `kit.js` copied from here beside
it, loaded by relative path (`<link rel="stylesheet" href="kit.css">`, `<script src="kit.js"></script>`), and the
Google Fonts link from `sample.html` for the lookalike font. Put game pieces inside an element with the class `wow` (the
builders do it). A new piece a mock-up needs goes into the kit in the same thread's pull request, not into the page.

Sizes are game units, the numbers AllSet's Lua uses (`KEY_W` 110, `VALUE_W` 136, `PR.BAR_H` 14): a mock-up can copy
them from the code. `--u` is one unit in CSS pixels (1 by default, game units; 1.86 is the size on Holger's screenshots).

The quest panel's pieces (11 Dec 2026): `.wow-quest-sheet` (the parchment, with `.q-title`, `.q-soft`, `.q-from`), `.wow-quest-player` (name, `.wow-quest-bar` with an `<i>` fill, `.q-count`; `.done` dims it), `.wow-quest-plate` (the dark Rewards plate, its `.q-band` header, `.wow-quest-boxes` of `.wow-quest-box`, the icon a `<b>` in the item's quality colour) and `.wow-redbutton` (the game's button, `disabled` greyed out).

The party panel's folded categories (13 Dec 2026): `.wow-lamp` (`.good`, `.warn`, `.bad`, `.none`), `.wow-num` (a quest number, `.zero` grey), `.wow-chev` (the fold arrow; inside `.shut` it points right), a tooltip's `.wow-strip` (the scale under Durability and Fit: `<b>` bands, `<em>` words, a `<u>` mark), and the designer's guides every mock-up offers, `.wow-guide` (`.v`, `.h`, `.grid`, `.box`, `.label`, `.label.off`).

The one hover (Hover.lua, 13 Dec 2026, look A): every AllSet hover is built from these pieces, inside `.wow-tooltip`: `.wow-hv-head` (the title and, on its right, `.wow-hv-badge` with `.warn` or `.bad`, or `.wow-hv-wait` with three `<i>.</i>` dots lighting up one after another), `.wow-hv-gap6` and `.wow-hv-gap8` (the gaps), `.wow-hv-h` (a gold heading), `.wow-hv-row` (`.k`, `.dots`, `.v`, a small grey `.d` detail; `.part` small and indented 10), `.wow-hv-small`, the one scale `.wow-hv-scale` (`<b>` bands, `<em>` words under them, a `<u>` mark) and `.wow-hv-foot` (the footer). The older `.wow-strip` is the scale before 13 Dec 2026.

## What it doesn't do

- **No game art, no game font.** The game's textures may not be extracted from its files and changed, and Friz
  Quadrata is a paid font licensed to Blizzard; a page carries everything it shows, so sharing one would spread them.
  The font is a free lookalike (Quattrocento Sans, picked from six and kept by Holger on 9 Dec 2026), drawn 15% larger because Friz
  runs wider. Icons are stand-ins: an item is its quality colour, a portrait a grey disc.
- **Screenshots of the game** may sit beside a mock-up to compare (Blizzard allows screenshots for non-commercial fan
  use), as files of the artifact only: never in this repository, never on a page shared outside the project.

## Measure again

Every value in the `MEASURED` block at the top of `kit.css` says which screenshot it comes from. After a new
`/allset-tests` run (its screenshots are in `World of Warcraft/_forever_/Screenshots`, 3456x2234 on Holger's Mac):

1. Cut the details panel and a tooltip from one screenshot (Pillow: `Image.open(path).crop(box)`).
2. Sample each colour as the most common pixel of a small box on it (the panel's ground, a stripe row, the middle of a
   header plate, the tooltip's ground and rim) and write the hex value and the screenshot's name in the block.
3. Measure one unit: a bar's width in pixels divided by `VALUE_W` (136). Measure the font's width: a key's width on the
   screenshot against the same key in `sample.html` at that `--u`; their ratio is `--wow-font-scale`.
4. Open `sample.html` at that `--u` beside the cut screenshot and compare (the published sample shows them together).

AllSet's own colours (grades, gold) are copied from its code, not measured; `tests/areas/repo_checks.py` fails when
the code's colours change and the kit's don't.
