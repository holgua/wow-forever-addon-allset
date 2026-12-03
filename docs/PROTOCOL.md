# How AllSet talks to the group

## The approach: a group table

Every AllSet in the group shares the same agreed state about its own player. Think of it as one table for the whole group: one row per player and item, each row written only by that player's own AllSet, and a copy (a replica) on every client that shows something.

- **What players send is defined in one place.** `Items.lua` lists the items (today eight: `addons`, every installed add-on with its state, `unspentTalentPoints`, how many talent points are unspent, `space`, free and total slots of the normal bags and of each type of special bag, added up, `durability`, current and maximum durability of every equipped item that has durability, `reagents`, how many of the class reagent a Hunter, Warlock, Shaman or Druid carries, `food`, how many items of buff food, plain food and drinks fit the player's level, `petFood`, how many items a hunter's pet eats, and `itemLevels`, the item level of every equipped item). If something isn't in that table, AllSet doesn't send it.
- **Each row has a fingerprint.** A 6-character hash of the row's value. The same value gives the same fingerprint on every client and across reloads, so a fingerprint says whether a copy is current without sending the row.
- **Fingerprints travel, rows are asked for.** Answers, hellos and `F` messages carry only fingerprints. A client that shows something (it ran `/allset` this session) asks for a row only when it doesn't hold one with that fingerprint. The owner whispers the row back to whoever asked.
- **Rules judge the copies.** The checker's required list stays on the checker's client. `Rules.lua` reads the rows it holds and decides who is not ready. Changing the list sends nothing.

Decided with the user on 2 Dec 2026 (design note: https://claude.ai/artifact/7RCiZZNhNfzp9t2qAyhZE9). It replaces protocol 1's "ask, don't collect" (required list sent, verdicts answered), which nobody uses any more; protocol 1's `R` and `S` messages are gone.

### Why

- **One mechanism for every item.** Town and door checks add items to `Items.lua`; the cache, the asks and the rows stay the same.
- **Cheap after the first check.** A later check is one query and one answer per player. Rows move only when a player's state changed (an add-on turned on, a reload with a different set), and only to clients that show something.
- **Rules and display stay apart from sending.** The leader can change the required list, or later the rules, without a new round of messages.
- **Only the player's client knows.** Whether an add-on is disabled, out of date or missing a dependency can be read only by that player's own client, so each row is written there.

### What it shares

Every installed add-on's folder name and state, sent to group members whose AllSet asks for it (they ran a check this session), the free and total slots of every bag and each special bag's item class and subclass, the current and maximum durability of every equipped item that has durability, the item level of every equipped item, and how many items of buff food, plain food and drinks that fit the player's level they carry, sent the same way, and the number of unspent talent points and, for a Hunter, Warlock, Shaman or Druid, the class reagent count and, for a Hunter, the pet food count, in every answer, hello and F message. Nothing else. The README's "What it shares" section states this and must stay true.

### Rules for new items and messages

- A new item goes in `Items.lua` with a `read` (this client only) and a `decode`. It gets a fingerprint and travels like `addons`.
- An item whose value is shorter than a fingerprint (at most 8 letters, digits, `_` or `-`) is `inline`: its value travels in place of the fingerprint (`unspentTalentPoints=2`), so nobody asks for it and a change costs one F message. Decided with the user on 2 Dec 2026.
- An item whose value changes all the time is `frequent` (`space` and `food` with every loot, `durability` with every death or repair, `itemLevels` with every gear change): it is read again right before every answer and check, its change is announced in an F message at most every 30 seconds, and a change brings no faded badge back and writes no chat line.
- Each message is at most 255 bytes. A long row is split into numbered parts (`<part>/<parts>`) and accepted only when all parts are in and the fingerprint matches.
- A message type or field is added in `Messages.lua` and nowhere else. Add new message types instead of changing old ones. Old clients ignore types they don't know.
- Wire protocol changes need the user's OK (project instructions).

## Messages (protocol 2)

**Every message type and its fields are defined in one place: [`Messages.lua`](../Messages.lua) (`PR.MESSAGES`).** It lists each type's letter, its fields in order, who sends it, to whom and when. AllSet builds every message with `PR.Encode` and reads every message with `PR.Decode` from that table, and the tests check every message sent in every scenario against it. This page doesn't repeat the formats.

Prefix `AllSet`, fields separated by `;`, at most 255 bytes. The query, answer, hello, fingerprints and ask go to the group channel (PARTY, RAID or INSTANCE_CHAT); a row is whispered to the asker, and sent to the group channel instead if the game refuses the whisper. Everything goes through a queue with 0.1 s between messages. A message the game refuses (over its per-prefix allowance, or blocked in restricted content) is sent again every second and dropped after a minute; a hello or `F` message is never dropped (a boss fight can block messages for minutes), and a new one takes the place of one still waiting. The group channel is chosen when a message leaves, not when it is queued (a party may have become a raid, where PARTY reaches only your own subgroup). A late answer to the latest check still counts.

### When messages get lost or late

Add-on messages can be lost (a loading screen, a disconnect, restricted content) or late. Everything that matters is made good, without a new check:

- **The heartbeat.** Every AllSet in a group sends a hello every 60 seconds, changed or not. It carries the version and every fingerprint, so a lost hello or `F` message is made good within a minute. A hello asked for within 10 seconds of the last one waits until the 10 seconds are over; it isn't dropped.
- **Queries asked again.** After the 3-second wait, players online whose answer didn't arrive are asked again three times, 5 seconds apart, with a query that names them (`ids`): only they answer. A late answer corrects the result.
- **Asks asked again.** A row that hasn't arrived 8 seconds after it was asked for is asked for again, up to six times per fingerprint. A hello also brings back the asks for rows still missing: the player may have been behind a loading screen when they were sent.
- **Rows in parts** are kept per fingerprint, so parts of an older and a newer version arriving mixed up both complete, and the older one never replaces the newer one. A row whose parts stop arriving is forgotten after 30 seconds; the next ask brings it whole.
- **A silent AllSet.** A client that shows something asks a player again, in a check of their own, when nothing has been heard from their AllSet for 150 seconds (2.5 heartbeats) while they are online. No answer makes them No AllSet. Not while this client's own messages are blocked (then nobody hears anybody), and not right after its clock jumped (a computer waking from sleep).
- **Protocols.** An answer, hello or `F` message with a newer protocol than this AllSet's shows that player as "Unknown, newer AllSet"; nothing is asked or posted for them.

The `addons` row's value is every installed add-on as `folder:letter`, comma-separated, in the game's order (`BugSack:L,Details:O`). Folder names containing `,` `:` or `;` are left out.

| Letter | Meaning (words of the game's AddOns menu) |
| --- | --- |
| L | Loaded, or enabled and load-on-demand |
| O | Disabled |
| V | Out of date |
| D | Dependency missing |
| B | Dependency disabled |
| E | Can't load (corrupt, incompatible, banned) |

An add-on on the required list that isn't in a player's row is Missing.

The `space` row's value is the bag space added up on the owner's client: `<free>/<total>` for the normal bags (the backpack and every normal bag together), then `,<class>.<subclass>:<free>/<total>` for each type of special bag (the bag's item class) in bag order, its bags added up: `8/30,1.1:4/24,1.11:18/18`; `?` for a special bag whose type the game doesn't say, `unknown` without the container API. A bag is special when the game gives it a bag family or it sits in the reagent bag slot. It replaced the `bags` row (one entry per bag slot) in 0.30-alpha, with the user's OK (3 Dec 2026): an AllSet that knows only one of the two shows the other's bag space as Unknown, older AllSet, because unknown item names are ignored.

The `durability` row's value is every equipped slot whose item has durability as `<slot>:<current>/<max>`, comma-separated, in slot order (the game's inventory slots, 1 head to 19 tabard): `1:52/60,5:18/100,10:0/35`. Empty slots and items without durability are left out, so an empty value means nothing worn has durability. `unknown` when the game has no durability API. The checker names the slots in its own language (`HEADSLOT`, `CHESTSLOT` and so on).

The `itemLevels` row's value is every equipped slot as `<slot>:<item level>`, comma-separated, in slot order (the same slots as `durability`, 1 head to 19 tabard): `1:24,5:27,16:31`. Empty slots are left out, so an empty value means nothing is worn. `?` in place of the level while the owner's game hasn't loaded that item yet (`3:?`). `unknown` when the game has no item level API. The level is the one the game shows on the item's tooltip (`C_Item.GetDetailedItemLevelInfo` on the equipped item's link). The checker names the slots in its own language and shows every slot, "Not equipped" for an empty one.

The `food` row's value is three counts, comma-separated, in a fixed order: buff food, plain food, drinks (`5,20,40`). Each count adds up every stack in the bags that fits the player's level: required level at most the player's level and, for plain food and drinks, at most 15 below it; buff food counts at any level up to the player's (3 Dec 2026). Drinks are `-` for a player without mana (`10,30,-`). An item that restores health and mana counts as plain food and as a drink; a buff drink counts as buff food and as a drink. Food and drink are the items of the game's Consumable > Food & Drink class; the owner reads what kind each one is from its tooltip ("health", "mana", "well fed"), in English only: `unknown` on a client in another language, or when the game has no container, item or tooltip API.

The `petFood` row is inline and sent only by hunters: the number of items in the bags the current pet eats (`C_PetInfo.CanPetEatItem`) with an item level at most 20 below the pet's (`25`), `-` when no pet is out, `unknown` when the game doesn't say. Other classes leave it out of their fingerprints.

The `reagents` row is inline: `<list>_<count>` (`1_14`), `<list>_-` when the player knows no spell that uses the reagent, `unknown` when the game doesn't say. The list version names which reagent each class counts (`PR.REAGENTS` in `Items.lua`; list 1: Hunter the ammo slot's item, Warlock Soul Shard, Shaman Ankh, Druid the seeds of the Rebirth ranks learned); a later AllSet that changes a class's reagent raises it, and an AllSet that doesn't know the number shows "Unknown, newer AllSet". Other classes leave the item out of their fingerprints.

Any item's value can be `unknown`, or `unknown-<why>` when the owner's AllSet knows why (since 0.33-alpha): `unknown-api` (the game has no API for it), `unknown-secret` (the game gave a secret value), `unknown-locale` (read from English item text on a client in another language). The checker decodes all of them as unknown and shows the reason in the panel's Cache category; a reason it doesn't know reads like plain `unknown`. An inline item carries the reason in its fingerprint field like any other value.

A player who answers with protocol 1 (no fingerprints) runs an AllSet older than 0.7-alpha. The checker shows "AddOns: Unknown, older AllSet".

### Budget

The tests hold every check to these numbers (raid of 40, each player with ten long add-on names):

| | First check of a session | Every later check |
| --- | --- | --- |
| Checker | 1 query + up to 2 asks per item (10) | 1 query |
| Each other player | 1 answer + the add-on row in up to 3 parts + the space row, the durability row, the food row and the item level row in 1 part each | 1 answer |
| Whole raid | 40 messages + 10 asks + 273 row parts, at most 39.0 KB (rows whispered) | 40 messages, at most 5.2 KB |

Raised on 2 Dec 2026 for the `bags` row and again for the `durability` row: each is one more fingerprint in every answer (12 to 18 bytes), and one more ask per batch and one more row on the first check. Raised again the same day for the `reagents` value, inline in the answers of four classes of nine (about 14 bytes each), and for the `food` row, one more fingerprint in every answer (12 bytes) and one more ask and row on the first check. Raised on 3 Dec 2026 for the `itemLevels` row, the same way: one more fingerprint in every answer (18 bytes), one more ask per batch and one more row per player on the first check.

The send queue keeps to the expected allowance itself (it waits instead of being refused), and an ask still waiting in the queue takes in new asks for the same row, so players joining one after the other don't each cost the checker one ask per item.

The heartbeat adds one hello per player and minute (a raid of 40: 40 messages a minute, about 6 KB, spread over the minute). Everyone reloading with unchanged add-ons sends 39 hellos and nothing else: same fingerprints, no asks. Automatic checks run at most once every 10 seconds, so a raid forming or everyone reloading never goes over the game's allowance of about 10 messages at once and 1 a second per prefix (the retail numbers; still to be measured on Forever).
