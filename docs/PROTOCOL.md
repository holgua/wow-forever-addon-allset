# How AllSet talks to the group

## The approach: ask, don't collect

Each player's AllSet answers only the question the player running the check asks. It never sends everything it could know so that the checker can pick what to show.

- **The checker asks.** A check sends a query, plus whatever that check needs, for example the list of required add-ons.
- **Each player's AllSet decides.** It looks at its own client, works out the verdict for each item (loaded, disabled, missing, out of date and so on) and sends back only those verdicts.
- **The checker shows them.** Badges, overlays and chat lines are built from the answers.

Decided with the user on 2 Dec 2026, for every level (AllSet installed, required add-ons, town check, door check).

### Why

- **Small and reliable.** One short answer per player, even in a raid of 40. Midnight blocks some add-on messages in instances and combat, so the fewer messages a check needs, the fewer it loses. Sending everything would mean several messages per player per check for add-ons alone, and constant traffic for bags, durability, buffs and quests at the later levels.
- **Shares only what was asked.** Anyone in the group can run a check, so a player's AllSet tells them only what the check asks about: never the full add-on list, bag contents or anything else. The README's "What it shares" section states this and must stay true.
- **Only the player's client knows.** Whether an add-on is disabled, out of date or missing a dependency, or what is in a player's bags, can be read only by that player's own client. That client has to do the work either way.
- **One pattern for every level.** Town and door checks use the same shape: the checker sends its settings, and each player answers with one verdict per item.

### What it costs

- A change of the checker's settings (such as the add-on list) needs a new round of questions. AllSet runs one by itself when the list changes, if the checker has already checked this session.
- A new kind of check needs a new AllSet on every player's side. Until they update, those players show as unknown ("Unknown, older AllSet") rather than as passing.

### Rules for new messages

- Ask for what the check needs. Answer with verdicts, not raw data.
- Each message is at most 255 bytes. Split a long question into numbered parts (`<part>/<parts>`). Keep answers to one message per player and check.
- Add new message types instead of changing old ones. Old clients ignore types they don't know, and the checker shows their players as unknown.
- Wire protocol changes need the user's OK (project instructions).

## Messages (protocol 1)

Prefix `AllSet`, fields separated by `;`, sent to the group channel (PARTY, RAID or INSTANCE_CHAT) through a queue with 0.1 s between messages. A message the game refuses (over its per-prefix allowance, or blocked in restricted content) is sent again every second and dropped after a minute. A late answer to the latest check still counts: it turns an orange "No AllSet" green.

### Budget per check

The tests hold every check to these numbers (raid of 40, ten long required add-on names):

| | Messages |
| --- | --- |
| Checker | 1 query + up to 3 list parts |
| Each other player | 1 answer + 1 add-on states |
| Whole raid | 82 messages, at most 3.2 KB |

Automatic checks run at most once every 10 seconds, so a raid forming or everyone reloading never goes over the game's allowance of about 10 messages at once and 1 a second per prefix (the retail numbers; still to be measured on Forever).

| Type | Format | Sent by | When |
| --- | --- | --- | --- |
| Query | `Q;<checkId>;<protocol>;<senderGUID>` | Checker | Every check |
| Answer | `A;<checkId>;<protocol>;<version>;<senderGUID>` | Every AllSet that hears a query | Right away |
| Hello | `H;<protocol>;<version>;<senderGUID>` | Every AllSet | On load and on joining a group |
| Required add-ons | `R;<checkId>;<protocol>;<part>/<parts>;<senderGUID>;<name>,<name>,...` | Checker | After the query, only with a non-empty list. Folder names, split into parts to fit 255 bytes |
| Add-on states | `S;<checkId>;<protocol>;<senderGUID>;<letters>` | Every AllSet that gets all parts of an `R` | Right away |

Add-on state letters, one per add-on in list order:

| Letter | Meaning (words of the game's AddOns menu) | Told to the player |
| --- | --- | --- |
| L | Loaded, or enabled and load-on-demand | Nothing |
| O | Disabled | turn on X in the AddOns menu |
| M | Missing | install X |
| V | Out of date | update X |
| D | Dependency missing | install the add-ons X needs |
| B | Dependency disabled | turn on the add-ons X needs in the AddOns menu |
| E | Can't load (corrupt, incompatible, banned) | reinstall X |

A player who answers `A` but no `S` within the 3-second wait runs an AllSet older than 0.3-alpha. The checker shows "Required add-ons: Unknown, older AllSet" and tells them to update AllSet.
