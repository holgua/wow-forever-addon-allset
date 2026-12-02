# How AllSet talks to the group

## The approach: a group table

Every AllSet in the group shares the same agreed state about its own player. Think of it as one table for the whole group: one row per player and item, each row written only by that player's own AllSet, and a copy (a replica) on every client that shows something.

- **What players send is defined in one place.** `Items.lua` lists the items (today one: `addons`, every installed add-on with its state). If something isn't in that table, AllSet doesn't send it.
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

Every installed add-on's folder name and state, sent to group members whose AllSet asks for it (they ran a check this session). Nothing else. The README's "What it shares" section states this and must stay true.

### Rules for new items and messages

- A new item goes in `Items.lua` with a `read` (this client only) and a `decode`. It gets a fingerprint and travels like `addons`.
- Each message is at most 255 bytes. A long row is split into numbered parts (`<part>/<parts>`) and accepted only when all parts are in and the fingerprint matches.
- Add new message types instead of changing old ones. Old clients ignore types they don't know.
- Wire protocol changes need the user's OK (project instructions).

## Messages (protocol 2)

Prefix `AllSet`, fields separated by `;`. `Q`, `A`, `H`, `F` and `K` go to the group channel (PARTY, RAID or INSTANCE_CHAT); `I` is whispered to the asker, and sent to the group channel instead if the game refuses the whisper. Everything goes through a queue with 0.1 s between messages. A message the game refuses (over its per-prefix allowance, or blocked in restricted content) is sent again every second and dropped after a minute. A late answer to the latest check still counts.

| Type | Format | Sent by | When |
| --- | --- | --- | --- |
| Query | `Q;<checkId>;2;<GUID>` | Checker | Every check |
| Answer | `A;<checkId>;2;<version>;<GUID>;<fingerprints>` | Every AllSet that hears a query | Right away |
| Hello | `H;2;<version>;<GUID>;<fingerprints>` | Every AllSet | On load and on joining a group |
| Fingerprints | `F;2;<GUID>;<fingerprints>` | Every AllSet | A row changed without a reload (an add-on loaded on demand) |
| Ask | `K;2;<askerGUID>;<item>;<id>,<id>,...` | A client that shows something | It lacks a row with the announced fingerprint. `<id>` is the last 8 characters of a player's GUID; asks are gathered for 0.3 s and packed into as few messages as fit |
| Row | `I;2;<GUID>;<item>;<fp>;<part>/<parts>;<value>` | The row's owner | Its id is in an ask. At most once every 5 s per asker, item and fingerprint |

`<fingerprints>` is `addons=k7Qx2m`, one `name=fp` per item, comma-separated.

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

A player who answers with protocol 1 (no fingerprints) runs an AllSet older than 0.7-alpha. The checker shows "AddOns: Unknown, older AllSet".

### Budget

The tests hold every check to these numbers (raid of 40, each player with ten long add-on names):

| | First check of a session | Every later check |
| --- | --- | --- |
| Checker | 1 query + up to 2 asks | 1 query |
| Each other player | 1 answer + 1 row in up to 3 parts | 1 answer |
| Whole raid | 40 messages + 2 asks + 117 row parts, at most 26 KB (rows whispered) | 40 messages, at most 2.4 KB |

Everyone reloading with unchanged add-ons sends 39 hellos and nothing else: same fingerprints, no asks. Automatic checks run at most once every 10 seconds, so a raid forming or everyone reloading never goes over the game's allowance of about 10 messages at once and 1 a second per prefix (the retail numbers; still to be measured on Forever).
