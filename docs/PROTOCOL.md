# How AllSet talks to the group

## The approach: a group table

Every AllSet in the group shares the same agreed state about its own player. Think of it as one table for the whole group: one row per player and item, each row written only by that player's own AllSet, and a copy (a replica) on every client that shows something.

- **What players send is defined in one place.** `Items.lua` lists the items (today thirteen: `addons`, every installed add-on with its state, its group and a main add-on's version, `unspentTalentPoints`, how many talent points are unspent, `space`, free and total slots of the normal bags and of each type of special bag, added up, `equipment`, every equipped item with its item ID, item level and durability, `reagents`, how many of the class reagent a Hunter, Warlock, Shaman or Druid carries, `food`, how many items of buff food, plain food and drinks fit the player's level, `petFood`, how many items a hunter's pet eats, and `bagList` and `foodList`, each bag and each food, drink and potion on its own, for the details panel's tooltips, `trainer`, the last class trainer visit and the trainer spells the player has the level for and hasn't learned, and `spells`, those spells one by one, for the tooltip, and `bagContents`, what is in every bag slot, for the bag window). If something isn't in that table, AllSet doesn't send it.
- **Each row has a fingerprint.** A 6-character hash of the row's value. The same value gives the same fingerprint on every client and across reloads, so a fingerprint says whether a copy is current without sending the row.
- **Fingerprints travel, rows are asked for.** Answers, hellos and `F` messages carry only fingerprints. Every AllSet in a group shows badges by itself (it checks the group on a join, a login or a reload, and takes part in any check it hears), and asks for a row only when it doesn't hold one with that fingerprint and hasn't heard someone else ask for it. The owner sends the row to the whole group, so one copy serves everyone who lacks it.
- **Rules judge the copies.** The checker's required list stays on the checker's client. `Rules.lua` reads the rows it holds and decides who is not ready. Changing the list sends nothing.

Decided with the user on 2 Dec 2026 (design note: https://claude.ai/artifact/7RCiZZNhNfzp9t2qAyhZE9). It replaces protocol 1's "ask, don't collect" (required list sent, verdicts answered), which nobody uses any more; protocol 1's `R` and `S` messages are gone.

### Why

- **One mechanism for every item.** Town and door checks add items to `Items.lua`; the cache, the asks and the rows stay the same.
- **Cheap after the first check.** A later check is one query and one answer per player. Rows move only when a player's state changed (an add-on turned on, a reload with a different set), and only to clients that show something.
- **Rules and display stay apart from sending.** The leader can change the required list, or later the rules, without a new round of messages.
- **Only the player's client knows.** Whether an add-on is disabled, out of date or missing a dependency can be read only by that player's own client, so each row is written there.

### What it shares

Every installed add-on's folder name and state, sent to the group when a member's AllSet asks for it, the free and total slots of every bag and each special bag's item class and subclass, the item ID, item level and current and maximum durability of every equipped item, and how many items of buff food, plain food and drinks that fit the player's level they carry, sent the same way, and the number of unspent talent points and, for a Hunter, Warlock, Shaman or Druid, the class reagent count and, for a Hunter, the pet food count, in every answer, hello and F message. Each bag's item ID and free and total slots, and each food, drink, potion and Healthstone in the bags with its count, kind and why it doesn't count, sent the same way but asked for only while a group member's mouse is on one of the player's bars in the details panel. Nothing else. The README's "What it shares" section states this and must stay true.

### Rules for new items and messages

- A new item goes in `Items.lua` with a `read` (this client only) and a `decode`. It gets a fingerprint and travels like `addons`.
- An item whose value is shorter than a fingerprint (at most 8 letters, digits, `_` or `-`) is `inline`: its value travels in place of the fingerprint (`unspentTalentPoints=2`), so nobody asks for it and a change costs one F message. Decided with the user on 2 Dec 2026.
- An item only a tooltip or the bag window shows is `onDemand` (`bagList`, `foodList`, `spells`, `bagContents`; decided with the user on 3 Dec 2026, after a simulation of a raid of 40: always synced they doubled the traffic while playing, from 21 to 40 KB a minute, and slowed the first check from 1.5 to 9.5 s). Its fingerprint travels like any other, but a client asks for the row only while the mouse is on a bar that shows it, never in a check, and a player isn't out of sync for lacking it.
- An item whose value changes all the time is `frequent` (`space` and `food` with every loot, `equipment` with every death, repair or gear change): it is read again right before every answer and check, its change is announced in an F message at most every 30 seconds, and a change writes no chat line.
- Each message is at most 255 bytes. A long row is split into numbered parts (`<part>/<parts>`) and accepted only when all parts are in and the fingerprint matches.
- A message type or field is added in `Messages.lua` and nowhere else. Add new message types instead of changing old ones. Old clients ignore types they don't know.
- Wire protocol changes need the user's OK (project instructions).

## Messages (protocol 2)

**Every message type and its fields are defined in one place: [`Messages.lua`](../Messages.lua) (`PR.MESSAGES`).** It lists each type's letter, its fields in order, who sends it, to whom and when. AllSet builds every message with `PR.Encode` and reads every message with `PR.Decode` from that table, and the tests check every message sent in every scenario against it. This page doesn't repeat the formats.

Prefix `AllSet`, fields separated by `;`, at most 255 bytes. The query, answer, hello, fingerprints and ask go to the group channel (PARTY, RAID or INSTANCE_CHAT); a row goes to the group channel too, at most once every 5 s per item and fingerprint, so everyone who lacks it takes it from the same messages. Everything goes through a queue with 0.1 s between messages. A message the game refuses (over its per-prefix allowance, or blocked in restricted content) is sent again every second and dropped after a minute; a hello or `F` message is never dropped (a boss fight can block messages for minutes), and a new one takes the place of one still waiting. The group channel is chosen when a message leaves, not when it is queued (a party may have become a raid, where PARTY reaches only your own subgroup). A late answer to the latest check still counts.

### When messages get lost or late

Add-on messages can be lost (a loading screen, a disconnect, restricted content) or late. Everything that matters is made good, without a new check:

- **The heartbeat.** Every AllSet in a group sends a hello every 60 seconds, changed or not. It carries the version and every fingerprint, so a lost hello or `F` message is made good within a minute. A hello asked for within 10 seconds of the last one waits until the 10 seconds are over; it isn't dropped.
- **Queries asked again.** After the 3-second wait, players online whose answer didn't arrive are asked again three times, 5 seconds apart, with a query that names them (`ids`): only they answer. A late answer corrects the result.
- **Asks asked again.** A row that hasn't arrived 8 seconds after it was asked for is asked for again, up to six times per fingerprint. A hello also brings back the asks for rows still missing: the player may have been behind a loading screen when they were sent.
- **Rows in parts** are kept per fingerprint, so parts of an older and a newer version arriving mixed up both complete, and the older one never replaces the newer one. A row whose parts stop arriving is forgotten after 30 seconds; the next ask brings it whole.
- **A silent AllSet.** A client that shows something asks a player again, in a check of their own, when nothing has been heard from their AllSet for 150 seconds (2.5 heartbeats) while they are online. No answer makes them No AllSet. Not while this client's own messages are blocked (then nobody hears anybody), and not right after its clock jumped (a computer waking from sleep).
- **Protocols.** An answer, hello or `F` message with a newer protocol than this AllSet's shows that player as "Unknown, newer AllSet"; nothing is asked or posted for them.

The `addons` row's value is every installed add-on as `folder:letter`, comma-separated, in the game's order (`BugSack:L,Details:O`). Folder names containing `,` `:` or `;` are left out. After the letter, the add-on's group, worked out on the owner's client from its TOC files (since 0.81-alpha): `>N` a module of the Nth add-on in the row (what it requires, or a folder name such as `Bagnon_Config`), `!` a library (`Lib…`, `!Lib…`, `Ace3`, or `X-Category` a library), otherwise a main add-on, with `=version` when its TOC has a Version (not for AllSet, whose version every answer carries) and `:Title` when its title, colour codes taken out, isn't its folder name: `AllSet:L,DBM-Core:L=10.2.21:Deadly Boss Mods,DBM-StatusBarTimers:L>2,Ace3:L!`. Titles and versions have no `,` or `;`, and a version no `:`. An older AllSet's row has none of these: every add-on is its own group, without a version.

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

The `equipment` row's value is every equipped slot as `<slot>:<item ID>:<item level>:<durability>`, comma-separated, in slot order (the game's inventory slots, 1 head to 19 tabard): `1:16846:24:45/50,11:9533:22:-,16:12345:31:80/80`. Durability is `<current>/<max>`, `-` for an item without durability (rings, trinkets, a shirt). `?` in place of the item ID, item level or durability when the owner's game didn't give it: an item level while the game hasn't loaded the item yet, a secret value in restricted content, durability when the game has no durability API. Empty slots are left out, so an empty value means nothing is worn. `unknown` when the game has no API for equipped items. The item level is the one the game shows on the item's tooltip (`C_Item.GetDetailedItemLevelInfo` on the equipped item's link). The checker names the slots in its own language (`HEADSLOT`, `CHESTSLOT` and so on), shows every slot, "Not equipped" for an empty one, and looks up the item's name from its ID in its own game. With 17 items the row is about 300 bytes, two parts. It replaced the `durability` and `itemLevels` rows in 0.37-alpha, with the user's OK (3 Dec 2026): an AllSet that knows only the old rows shows Equipment as Unknown, older AllSet.

The `food` row's value is five counts, comma-separated, in a fixed order: buff food, plain food, drinks, health potions, mana potions (`5,20,40,3,2`). Each count adds up every stack in the bags that fits the player's level: required level at most the player's level and, for plain food, drinks and potions, at most 15 below it; buff food counts at any level up to the player's (3 Dec 2026). Drinks and mana potions are `-` for a player without mana (`10,30,-,2,-`). A row of only the first three counts comes from an AllSet before potions (3 Dec 2026): its potions are unknown. Potions are the items of the game's Consumable > Potion class whose tooltip's "Use:" line restores health or mana ("restores" and "health" or "mana" on one line), Healthstones not included; a potion that restores both counts in both. An item that restores health and mana counts as plain food and as a drink; a buff drink counts as buff food and as a drink. Food and drink are the items of the game's Consumable > Food & Drink class; the owner reads what kind each one is from its tooltip ("health", "mana", "well fed"), in English only: `unknown` on a client in another language, or when the game has no container, item or tooltip API.

The `bagList` row is each bag on its own, comma-separated in bag order: `<bag>:<item ID>:<free>/<total>`, and `:<class>.<subclass>` after a special bag (the same test as `space`): `0:0:2/16,1:4245:2/14,5:22250:4/12:1.11`. The backpack's item ID is 0, `?` when the game doesn't say.

The `bagContents` row is what is in each bag (4 Dec 2026, for the bag window a click on a Bags row opens): bags separated by `/`, each `<bag>:<bag's item ID>:<slots>`, `:<class>.<subclass>` after a special bag (as in `bagList`), then `=` and its slots in order, comma-separated: empty for an empty slot, `<item ID>`, `x<count>` after a stack of more than one, `s<suffix ID>` after an item with a random suffix (read from its link), `?` for a slot the game didn't give. Empty slots at a bag's end are left out: `0:0:16=4542x8,,2589x20,15210s1203/5:22250:6:1.11=765x4`. Free slots are the slots left empty. About 600 bytes for a typical player, 860 for full bags (the bag-sync simulation of 3 Dec 2026): 3 to 5 parts. It is asked for only while the bag window shows that player's bags.

The `foodList` row is each food, drink, potion and Healthstone in the bags, stacks of one item added up, in bag order: `<item ID>:<count>:<kinds>`, and `:<why>` after one that doesn't count: `4542:8:f,3220:4:bf,4540:20:f:l,5512:1:h:s`. Kinds: `b` buff food, `f` plain food, `d` drink, `h` health potion, `m` mana potion (`d` and `m` only for a player with mana); why: `l` more than 15 levels below the player, `h` above the player's level, `s` a Healthstone. `-` for none. It comes from the same scan as the `food` row, so the two agree; the checker looks up names, qualities and required levels in its own game.

The `petFood` row is inline and sent only by hunters: the number of items in the bags the current pet eats (`C_PetInfo.CanPetEatItem`) with an item level at most 20 below the pet's (`25`), `-` when no pet is out, `unknown` when the game doesn't say. Other classes leave it out of their fingerprints.

The `reagents` row is inline: `<list>_<count>` (`1_14`), `<list>_-` when the player knows no spell that uses the reagent, `unknown` when the game doesn't say. The list version names which reagent each class counts (`PR.REAGENTS` in `Items.lua`; list 1: Hunter the ammo slot's item, Warlock Soul Shard, Shaman Ankh, Druid the seeds of the Rebirth ranks learned); a later AllSet that changes a class's reagent raises it, and an AllSet that doesn't know the number shows "Unknown, newer AllSet". Other classes leave the item out of their fingerprints.

The `trainer` row is inline (4 Dec 2026): `<available>_<visit level>_<lowest level after the visit>` (`5_16_18`; `2_24_-` when no spell came in after the visit), `x` before AllSet has seen the player at their class trainer. At every visit to a class trainer of the player's class, the owner's AllSet keeps the trainer's whole list (every spell it shows, the later ones too, with its level and cost) in its saved variables; between visits it compares that list with the player's level and spellbook. Available is the spells on the list at or below the player's level that the spellbook doesn't hold at that rank or a higher one. Nothing is shipped with AllSet: the trainer's list is the only source.

The `spells` row is those spells one by one, by level: `<level>:<cost in copper>:<name>:<rank>`, comma-separated (`18:1800:Frostbolt:Rank 4,24:5000:Fireball:Rank 5`), in the owner's language, `,` `:` and `;` left out of names; `-` for none, `x` before a visit. It is `onDemand`, for the tooltip of Available spells.

Any item's value can be `unknown`, or `unknown-<why>` when the owner's AllSet knows why (since 0.33-alpha): `unknown-api` (the game has no API for it), `unknown-secret` (the game gave a secret value), `unknown-locale` (read from English item text on a client in another language). The checker decodes all of them as unknown and shows the reason in the panel's Cache category; a reason it doesn't know reads like plain `unknown`. An inline item carries the reason in its fingerprint field like any other value.

A player who answers with protocol 1 (no fingerprints) runs an AllSet older than 0.7-alpha. The checker shows "AddOns: Unknown, older AllSet".

### Budget

The tests hold every check to these numbers (raid of 40, each player with ten long add-on names):

| | First check of a session | Every later check |
| --- | --- | --- |
| Checker | 1 query + up to 2 asks per item (8) + its own rows (at most 15 messages) | 1 query |
| Each other player | 1 answer + the add-on row in up to 3 parts + the space row, the equipment row and the food row in 1 part each, and maybe one ask for the checker's rows (at most 9) | 1 answer |
| Whole raid | 40 messages + 12 asks + 240 row parts, at most 41.2 KB (rows to the group) | 40 messages, at most 8.0 KB |

Raised on 2 Dec 2026 for the `bags` row and again for the `durability` row: each is one more fingerprint in every answer (12 to 18 bytes), and one more ask per batch and one more row on the first check. Raised again the same day for the `reagents` value, inline in the answers of four classes of nine (about 14 bytes each), and for the `food` row, one more fingerprint in every answer (12 bytes) and one more ask and row on the first check. Raised on 3 Dec 2026 for the `itemLevels` row, the same way: one more fingerprint in every answer (18 bytes), one more ask per batch and one more row per player on the first check. Lowered the same day when `equipment` replaced `durability` and `itemLevels`: one fingerprint fewer in every answer, one ask fewer per batch and one row fewer per player on the first check (the tests' players wear three items; with 17 items the equipment row is two parts, as many as the two rows it replaced).

Raised on 3 Dec 2026 when every player's AllSet started showing badges by itself: everyone takes part in the checker's check, so the query carries the checker's fingerprints (about 70 bytes more per check) and everyone also takes the checker's rows (one ask per item and the checker's four rows on the first check). Rows go to the group instead of being whispered, so each row is sent once however many players lack it.

Raised on 3 Dec 2026 for the `bagList` and `foodList` rows: two more fingerprints in every query, answer, hello and F message (about 30 bytes). Their rows are `onDemand`, so no ask and no row more on any check; each hover on another player's bar costs one ask and one row, about 0.1 KB.

Raised on 4 Dec 2026 for the `trainer` and `spells` rows: the inline trainer value and one more fingerprint in every query, answer, hello and F message (about 23 bytes with the tests' `trainer=x`, 0.9 KB a check in a raid of 40, and up to 7 bytes more for a player who has visited a trainer, 0.3 KB). `spells` is `onDemand`: no ask and no row more on any check.

Raised on 4 Dec 2026 for the `bagContents` row: one more fingerprint in every query, answer, hello and F message (about 19 bytes, 0.7 KB per check in a raid of 40). Its row is `onDemand`: a click on a Bags row costs one ask and the row in 3 to 5 parts, sent once to the group.

The send queue keeps to the expected allowance itself (it waits instead of being refused), and an ask still waiting in the queue takes in new asks for the same row, so players joining one after the other don't each cost the checker one ask per item.

The heartbeat adds one hello per player and minute (a raid of 40: 40 messages a minute, about 6 KB, spread over the minute). Everyone going through a loading screen with unchanged add-ons sends 39 hellos and nothing else: same fingerprints, no asks. Everyone reloading their UI at once costs one check (the first query heard is shared) and the rows the reloaded clients lack, each sent to the group about once; the leader asks for nothing. Automatic checks run at most once every 10 seconds per client; the leader's AllSet checks 1 s after a join, everyone else's waits 12 to 15 s and takes part in the first query it hears instead of sending its own (after its own login or reload, 3 to 6 s), so a raid forming or everyone reloading never goes over the game's allowance of about 10 messages at once and 1 a second per prefix (the retail numbers; still to be measured on Forever).
