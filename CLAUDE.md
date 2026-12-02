# AllSet

A WoW Forever add-on. A group leader types `/allset` and every player on the default raid-style group frames gets a badge: has AllSet, no AllSet or not ready (a required add-on fails, or talent points are unspent), offline, or checking. Clicking a badge opens that player's overlay. Every player in the group installs it. Users are group leaders who run groups of new or returning players.

Version 1 (the MVP) checks whether each player has AllSet. Level 2, required add-ons, is built (0.3-alpha) and since 0.7-alpha runs on the group table (every installed add-on shared, rules on the checker). Later levels (town check, door check) are designed but not built.

## The game

- WoW Forever launched 4 Nov 2026 on a modern Midnight-based client and add-on API. Interface number `16001`. Add-on folder: `World of Warcraft\_forever_\Interface\AddOns`.
- Midnight add-on restrictions apply: in combat, encounters and other restricted content, some API values come back as "secret" (health, names, auras, cooldowns) and some add-on messages are blocked. Treat a secret value as unknown (`PR.Secret`).
- Character names have a first and a last name. Both factions have Paladins and Shamans.
- The game reports other players' zone (`C_Map.GetBestMapForUnit`), not their subzone.

## Code

| File | What it does |
| --- | --- |
| `Comm.lua` | Hidden add-on messages, prefix `AllSet`, protocol 2: what AllSet does with each message it hears (`Q` query, `A` answer and `H` hello with the sender's fingerprints, `F` fingerprints after a change without a reload, `K` ask for rows, packed to 255 bytes, `I` a row in parts, whispered to the asker, group channel if the whisper is refused). Unknown types are ignored, so new ones can be added without breaking old clients. Send queue with 0.1 s gaps; a message the game refuses (throttle, lockdown) is retried every second for up to a minute. |
| `Messages.lua` | The one place that defines the messages (`PR.MESSAGES`: each type's letter, fields in order, sender, channel, when), with `PR.Encode`/`PR.Decode` and the fingerprints field. Every message is built and read through it; a test checks every message sent in every scenario against it. `docs/PROTOCOL.md` explains the approach and doesn't repeat the formats. |
| `Items.lua` | The one place that defines what players send (`PR.ITEMS`: today `addons`, every installed add-on as `folder:letter`, `unspentTalentPoints`, a number or `unknown`, read from `C_ClassTalents`/`C_Traits`, and `bags`, free/total per bag slot and each special bag's item class, read from `C_Container`, `frequent`: read again before every answer, announced at most every 30 s), each with `read` (this client only) and `decode`; an `inline` item's value travels in place of its fingerprint; `PR.Fingerprint` (6 characters); this client's own rows. |
| `Cache.lua` | The cache: every value the UI and the rules use, for every player, yourself included (`PR.players[guid][key]` = entry with `value`, `source` local or network, `enteredAt`, `updatedAt`). `PR.Put`, `PR.Get`, `PR.CacheEntry`. Keys: `game.*` (Game.lua), `allset.*` and `check.*` (Core.lua), and the group table, one entry per item: fingerprint heard, the row held (`fp`, `value`) on a client that ran a check this session, asked for (`askedFp`, `askedAt`, `asks`), parts arriving. Asks only for rows it lacks (batched 0.3 s, once per fingerprint); an inline item's value is stored as its row as soon as it is heard; `PR.RowStatus` (here, pending, older, none) and `PR.Row`. Records, never judges: no expiry. |
| `Game.lua` | The only file that reads what the game shows about a member (name, class, level, role, zone, within 40 yd, status) and writes it into the cache as local rows: on every roster scan, on flag events, and for the player whose overlay or debug panel is open right before each redraw. `PR.GameState` reads those rows back. |
| `AddOns.lua` | This client's state per add-on (`C_AddOns.GetAddOnInfo`, `IsAddOnLoaded`, `GetAddOnEnableState`), the commands that edit the required list (`/allset require`/`unrequire`/`addons`, up to 10 folder names, matched against your own add-ons and the rows from your group), state letters and their labels and chat wording. Changing the list sends nothing. |
| `Rules.lua` | The rules. `PR.DEFAULT_RULES` is the one place that defines the rules AllSet ships with (`has-allset`, always on; `required-addons`, empty list by default; `unspent-talent-points`, on, any unspent point fails, `/allset talentpoints on|off`, saved in `AllSetDB.off`) and their default settings; a leader's changes are saved in `AllSetDB` as overrides (`AllSetDB.required`). `PR.Violation`/`PR.Violations` apply them. A rule reads only the group table and reported state, never the game or the network. `required-addons` reads the `addons` row: an add-on not in it is Missing, an AllSet older than protocol 2 is Unknown. |
| `Core.lua` | Roster, `PR.State` (has AllSet, no AllSet, offline, checking: no judgement, from the cache), `PR.Look` (the state with rule violations on top, calculated on every call, which badges, the overlay and chat use), checks (3 s wait; writes `check.*` and `allset.*`), automatic re-check on join or coming online (at most every 10 s, only after the leader ran a check this session), offline time (`game.offlineSince`), chat lines, `[Post to group]` link (`addon:AllSet:post` via `EventRegistry` "SetItemRef"), slash commands, add-on menu. |
| `Badges.lua` | Badges on `CompactUnitFrame`s (hook on `CompactUnitFrame_SetUnit` plus a scan of `CompactPartyFrameMember*`, `CompactRaidFrame*`, `CompactRaidGroup*Member*`). Green and grey fade after 2 min, orange (no AllSet, not ready) stays. Hidden in combat. Click opens the overlay, right-click hides all. |
| `Overlay.lua` | One player's overlay, formatted from `PR.Look`, `PR.GameState` and the violations (it reads no game state itself): name (class colour), role, "Level N Class", verdict, Location, Status, Unspent talent points (orange when the rule fails), the Bag space group ("Bag space: 12 of 80 free (15%)" for the normal bags, then one line per special bag type, added up), then the AddOns group: "N of M loaded", every add-on that isn't loaded plus every required add-on that fails (orange, "required"), then every loaded add-on ("Loaded"), or Checking/Unknown while the row isn't here. Refreshes twice a second while open. Esc closes it. Clicking the name opens the debug panel. |
| `DebugPanel.lua` | The debug panel, the third click (badge, overlay, name): everything AllSet holds about one player, yourself too in debug, as grouped key/value rows (`PR.DebugPanelModel`): Player (GUID, unit, class, level, role, location, within 40 yd, status), AllSet (state, look, version, protocol, last check and answer, times), Cache (per item: status, entered, fingerprints heard, held, asked for, parts; inline value), Rules (Pass, Fail, Off, Not judged; calculated, nothing appended), Bags (every bag slot: free, total, type, or No bag), AddOns (every add-on, state and letter), Cache, whole group (players, entries local and network, last writes, asks, rows and messages on their way). Every value from the cache ends with its source and age ("· local, 41 s ago"); no value is judged (no expiry). Scrolls when taller than the screen; closes with the overlay. |

There are no libraries. Players are matched by GUID.

**Layers** (decided 2 Dec 2026). Retrieving state (each player's own client, and what the game shows about anyone), state (`PR.players`, `PR.State`, `PR.GameState`), rules (`Rules.lua`, optional, on top of the state) and display (badges, overlay, chat) stay apart. The UI works with no rules and shows plain state; rules only add meaning on top. Display code formats and decides nothing; rules read no game API and send nothing. Design note: https://claude.ai/artifact/7RCiZZNhNfzp9t2qAyhZE9

**Everything through the cache** (decided 2 Dec 2026). Every value the overlay, badges, chat lines, debug panel and rules use is read from the cache (`PR.Get`, `PR.Row`, `PR.State`, `PR.GameState`), for every player, yourself included. Writers put values in: local (Game.lua, Core.lua, your own rows) or network (Comm.lua, another player's AllSet). Local rows that aren't shared items are never sent; this changed nothing on the wire. Rule verdicts and the look are calculated on the fly, never stored. Each entry records its source, when it entered and when it was last updated; nothing is judged valid or expired for now. A test removes the game API and checks that the overlay, debug panel, rules and summary still work. Plan: https://claude.ai/artifact/L9WSUixEmS4k3jrnhjnxpk

**Group table** (decided 2 Dec 2026, every level; replaces "ask, don't collect"). Each player's AllSet shares its agreed state as rows defined in `Items.lua`, written only by that player. Fingerprints travel with every answer and hello; a client asks for a row only when it shows something and lacks that fingerprint, and the owner whispers it. Rules run on the checker's copies, so the required list never leaves the checker. Message formats and the rules for new items: `docs/PROTOCOL.md`.

## Design rules (from the user; apply to every piece of UI and chat text)

- **No ellipsis.** Never cut text short. Long names, labels and values wrap; long chat lists go over several lines (each group chat line at most 255 characters). "Checking..." is a progress marker, not truncation.
- **No redundancy.** Every piece of information appears once per overlay.
- **Precision.** Every value is precise and every label says exactly what it is: "Location: Westfall (within 40 yd)", "Status: Offline for 28 min", "Drink 4 (min. 10)".
- **Helpful and actionable.** Show information only if it changes what the leader does. Not shown: versions, update/query/inspect times, item level, portrait, race, guild, spec.
- **Reliable location.** A key that appears in one variant of an overlay appears in all variants, in the same place (Location and Status on every overlay). Agreed exceptions: the full overlay's list of open checks shows only failed checks; the AddOns group lists the add-ons that aren't loaded or fail a rule first, then every loaded one (all add-ons shown, Holger's call on 2 Dec 2026, "for now").
- **The debug panel is the agreed exception** (Holger, 2 Dec 2026): it is for debugging and shows everything AllSet holds, so versions, times and fingerprints appear there, and facts from the overlay repeat. Its keys stay in the same place for every player.
- **For an experienced leader.** No fixing advice, no explanations of add-on behaviour in the overlay.
- **No window, no bar.** Badges and chat lines carry everything. There is no "Check again" button: the overlay must always show the latest state.
- Use WoW Forever's own words (Durability, Drink, AddOns, Tank/Healer/Damage, AFK, Ghost).
- Accessibility: badge states differ by shape and colour; orange, not red.

## Tests

```
pip install lupa
python tests/run_tests.py
```

`tests/mock.lua` is a fake WoW client; `tests/run_tests.py` runs one Lua runtime per simulated player with a shared fake network and clock (parties, a 40-player raid, joins, reconnects, installs mid-session, combat). Every change keeps all tests passing and adds tests for new behaviour. The **Tests** workflow runs them and `luacheck .` (settings in `.luacheckrc`; a new game API goes in its `read_globals`) on every push.

Performance budgets (the "Performance" tests at the end of `run_tests.py`; a change that breaks one needs a reason, not a higher number):

- Messages: in a raid of 40, the first check of a session is at most 40 messages plus 4 asks and 156 row parts and 29.2 KB (the checker sends at most 5, everyone else at most 5); every later check is 40 messages and at most 3.1 KB, one per player (raised from 26 KB and 2.4 KB on 2 Dec 2026 for `unspentTalentPoints=N` in every answer, 22 bytes, and again the same day for the `bags` row: one more fingerprint per answer, one more ask and row per player on the first check); everyone reloading with unchanged add-ons asks for nothing; no scenario (raid forming, everyone reloading) is refused by the fake throttle.
- The fake client models the game's add-on message limits (`THROTTLE_BURST` 10, `THROTTLE_REGEN` 1 s per prefix, `LOCKDOWN` for restricted content) and returns `Enum.SendAddonMessageResult`. These are retail numbers, not yet measured on Forever.
- Work per frame: a burst of roster events or answers costs one roster scan, one badge pass and one overlay redraw (`COUNT` in the mock). Use `C_Timer.After(0, …)` to combine, never redraw per event.
- Memory: `PR.players` holds only the current group; an overlay redraw in a raid of 40 makes less than 3 KB of garbage.

Not covered by the tests, to check in game: the `CompactUnitFrame_SetUnit` hook, `addon:` chat links, `C_Map.GetBestMapForUnit` and `UnitDistanceSquared` for party members (`UnitInRange` always returns secret values to add-ons on Forever), the `C_AddOns` functions (states for disabled, out-of-date and load-on-demand add-ons), the bag API (`C_Container.GetContainerNumFreeSlots` bag family for special bags and the reagent bag slot, `C_Item.GetItemSubClassInfo` names, `BAG_UPDATE_DELAYED`), and `C_Traits.GetTreeCurrencyInfo` with unspent points above 0 and the talent events (`PLAYER_LEVEL_UP`, `TRAIT_CONFIG_UPDATED`, `TRAIT_TREE_CURRENCY_INFO_UPDATED`); checked in game so far only at 0 unspent. Performance in game: the real add-on message allowance and which messages are blocked in dungeons, encounters and instance groups (what `SendAddonMessage` returns), CPU and memory per add-on with 40 badges (the game's add-on profiler), and no blocked-action or taint errors in combat from the badges on the secure group frames.

## Git and releases

- Branch from `main` and open a pull request. Don't push to `main` directly.
- Versions are `0.N-alpha` (0.2-alpha, 0.3-alpha …), one higher with every release, uploaded to CurseForge's alpha channel. The major (0) and the channel change only when the user says so, at version 1 (`MAJOR` and `CHANNEL` in `.github/workflows/release.yml`). The tag is just the version, and `CHANGELOG.md` has one `## <version>` heading per version.
- Releases are automatic: every merge to `main` that changes the add-on (Lua outside `tests/`, `.toc`, `.pkgmeta`, the release workflow) gets the next version and is published to GitHub Releases, and to CurseForge while `CURSEFORGE` in `release.yml` is "on" (paused since 2 Dec 2026). Before merging such a change, add its `CHANGELOG.md` entry under the next version. Don't push version tags by hand. See `docs/RELEASING.md`.
- **The in-game description.** `## Notes` in `AllSet.toc` is what players see in the game's AddOns list. With every new `CHANGELOG.md` version, reread it: it must describe what AllSet does in that version (design rules apply, at most 300 characters), then set `## X-Notes-Checked` to that version. A test fails until both match.
- Add user-facing changes to `CHANGELOG.md`. Keep `README.md` in step; the CurseForge description is built from it.
- Commit messages describe what changed for the player.

## Where the rest lives

- Requirements, defaults per class and talent tree, levels 2–4: Claude Doc https://claude.ai/artifact/AqWLCvuBoZZpZN5LAMuVyM
- UI design canvas (badges, overlays, MVP overlays): https://claude.ai/artifact/GEGfxwaGnTx7kKQ6sPsUrE
