# AllSet

A WoW Forever add-on. A group leader types `/allset` and every player on the default raid-style group frames gets a badge: has AllSet, no AllSet or not ready (a required add-on fails), offline, or checking. Clicking a badge opens that player's overlay. Every player in the group installs it. Users are group leaders who run groups of new or returning players.

Version 1 (the MVP) checks whether each player has AllSet. Level 2, required add-ons, is built (0.3-alpha). Later levels (town check, door check) are designed but not built.

## The game

- WoW Forever launched 4 Nov 2026 on a modern Midnight-based client and add-on API. Interface number `16001`. Add-on folder: `World of Warcraft\_forever_\Interface\AddOns`.
- Midnight add-on restrictions apply: in combat, encounters and other restricted content, some API values come back as "secret" (health, names, auras, cooldowns) and some add-on messages are blocked. Treat a secret value as unknown (`PR.Secret`).
- Character names have a first and a last name. Both factions have Paladins and Shamans.
- The game reports other players' zone (`C_Map.GetBestMapForUnit`), not their subzone.

## Code

| File | What it does |
| --- | --- |
| `Comm.lua` | Hidden add-on messages, prefix `AllSet`, protocol 1. `Q;<checkId>;<protocol>;<senderGUID>` query, `A;<checkId>;<protocol>;<version>;<senderGUID>` answer, `H;<protocol>;<version>;<senderGUID>` hello on load and on joining a group. With a required list: `R;<checkId>;<protocol>;<part>/<parts>;<senderGUID>;<name>,<name>…` after the query (split to fit 255 bytes) and `S;<checkId>;<protocol>;<senderGUID>;<letters>` answer, one letter per add-on (L loaded, O disabled, M missing, V out of date, D/B dependency missing/disabled, E can't load). Unknown types are ignored, so new ones can be added without breaking old clients. Send queue with 0.1 s gaps; a message the game refuses (throttle, lockdown) is retried every second for up to a minute. |
| `AddOns.lua` | This client's state per add-on (`C_AddOns.GetAddOnInfo`, `IsAddOnLoaded`, `GetAddOnEnableState`), the commands that edit the required list (`/allset require`/`unrequire`/`addons`, up to 10 folder names), state letters and their labels and chat wording. |
| `Rules.lua` | The rules. `PR.DEFAULT_RULES` is the one place that defines the rules AllSet ships with (`has-allset`, always on; `required-addons`, empty list by default) and their default settings; a leader's changes are saved in `AllSetDB` as overrides (`AllSetDB.required`). `PR.Violation`/`PR.Violations` apply them. A rule reads only reported state, never the game or the network. |
| `Core.lua` | Per-player state (`PR.players[guid]`), `PR.State` (has AllSet, no AllSet, offline, checking: no judgement), `PR.Look` (the state with rule violations on top, which badges, the overlay and chat use), `PR.GameState` (what the game shows about any member: zone, within 40 yd, status, level, class, role), roster, checks (3 s wait), automatic re-check on join or coming online (at most every 10 s, only after the leader ran a check this session), offline duration, chat lines, `[Post to group]` link (`addon:AllSet:post` via `EventRegistry` "SetItemRef"), slash commands, add-on menu. |
| `Badges.lua` | Badges on `CompactUnitFrame`s (hook on `CompactUnitFrame_SetUnit` plus a scan of `CompactPartyFrameMember*`, `CompactRaidFrame*`, `CompactRaidGroup*Member*`). Green and grey fade after 2 min, orange (no AllSet, not ready) stays. Hidden in combat. Click opens the overlay, right-click hides all. |
| `Overlay.lua` | One player's overlay, formatted from `PR.Look`, `PR.GameState` and the violations (it reads no game state itself): name (class colour), role, "Level N Class", verdict, Location, Status, then an AddOns group with only the failing required add-ons. Refreshes twice a second while open. Esc closes it. |

There are no libraries. Players are matched by GUID.

**Layers** (decided 2 Dec 2026). Retrieving state (each player's own client, and what the game shows about anyone), state (`PR.players`, `PR.State`, `PR.GameState`), rules (`Rules.lua`, optional, on top of the state) and display (badges, overlay, chat) stay apart. The UI works with no rules and shows plain state; rules only add meaning on top. Display code formats and decides nothing; rules read no game API and send nothing. Design note: https://claude.ai/artifact/7RCiZZNhNfzp9t2qAyhZE9

**Ask, don't collect** (decided 2 Dec 2026, every level). The checker sends what its check needs, such as the required add-on list. Each player's AllSet works out the verdicts on its own client and answers with only those. Never send a player's full add-on list, bags or other raw data so the checker can choose what to show. Why, the message formats and the rules for new messages: `docs/PROTOCOL.md`. Superseded on 2 Dec 2026 by the group table in the design note (each player shares its agreed state, defined in one place; replicas filled on demand); this stays in force until that change ships with its own protocol.

## Design rules (from the user; apply to every piece of UI and chat text)

- **No ellipsis.** Never cut text short. Long names, labels and values wrap; long chat lists go over several lines (each group chat line at most 255 characters). "Checking..." is a progress marker, not truncation.
- **No redundancy.** Every piece of information appears once per overlay.
- **Precision.** Every value is precise and every label says exactly what it is: "Location: Westfall (within 40 yd)", "Status: Offline for 28 min", "Drink 4 (min. 10)".
- **Helpful and actionable.** Show information only if it changes what the leader does. Not shown: versions, update/query/inspect times, item level, portrait, race, guild, spec.
- **Reliable location.** A key that appears in one variant of an overlay appears in all variants, in the same place (Location and Status on every overlay). Agreed exception: the full overlay's list of open checks shows only failed checks.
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

- Messages: one check in a raid of 40 is at most 82 messages and 3.2 KB; the checker sends at most 4, everyone else at most 2; no scenario (raid forming, everyone reloading) is refused by the fake throttle.
- The fake client models the game's add-on message limits (`THROTTLE_BURST` 10, `THROTTLE_REGEN` 1 s per prefix, `LOCKDOWN` for restricted content) and returns `Enum.SendAddonMessageResult`. These are retail numbers, not yet measured on Forever.
- Work per frame: a burst of roster events or answers costs one roster scan, one badge pass and one overlay redraw (`COUNT` in the mock). Use `C_Timer.After(0, …)` to combine, never redraw per event.
- Memory: `PR.players` holds only the current group; an overlay redraw in a raid of 40 makes less than 3 KB of garbage.

Not covered by the tests, to check in game: the `CompactUnitFrame_SetUnit` hook, `addon:` chat links, `C_Map.GetBestMapForUnit` and `UnitInRange` for party members, and the `C_AddOns` functions (states for disabled, out-of-date and load-on-demand add-ons). Performance in game: the real add-on message allowance and which messages are blocked in dungeons, encounters and instance groups (what `SendAddonMessage` returns), CPU and memory per add-on with 40 badges (the game's add-on profiler), and no blocked-action or taint errors in combat from the badges on the secure group frames.

## Git and releases

- Branch from `main` and open a pull request. Don't push to `main` directly.
- Versions are `0.N-alpha` (0.2-alpha, 0.3-alpha …), one higher with every release, uploaded to CurseForge's alpha channel. The major (0) and the channel change only when the user says so, at version 1 (`MAJOR` and `CHANNEL` in `.github/workflows/release.yml`). The tag is just the version, and `CHANGELOG.md` has one `## <version>` heading per version.
- Releases are automatic: every merge to `main` that changes the add-on (Lua outside `tests/`, `.toc`, `.pkgmeta`, the release workflow) gets the next version and is published to GitHub Releases, and to CurseForge while `CURSEFORGE` in `release.yml` is "on" (paused since 2 Dec 2026). Before merging such a change, add its `CHANGELOG.md` entry under the next version. Don't push version tags by hand. See `docs/RELEASING.md`.
- Add user-facing changes to `CHANGELOG.md`. Keep `README.md` in step; the CurseForge description is built from it.
- Commit messages describe what changed for the player.

## Where the rest lives

- Requirements, defaults per class and talent tree, levels 2–4: Claude Doc https://claude.ai/artifact/AqWLCvuBoZZpZN5LAMuVyM
- UI design canvas (badges, overlays, MVP overlays): https://claude.ai/artifact/GEGfxwaGnTx7kKQ6sPsUrE
