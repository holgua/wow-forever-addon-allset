"""Performance: message budgets of a check in a raid of 40, the heartbeat, a raid forming (P1, P2)

Run alone: python tests/run_tests.py budgets_check   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403


def counts(w, name):
    return dict(w.g(name).COUNT.items())


def reset_counts(w, name):
    g = w.g(name)
    for k in list(g.COUNT.keys()):
        g.COUNT[k] = 0


# P1. Message budget in a raid of 40 with ten long add-ons each (11 with AllSet)
wp1 = World(big_raid(), raid=True)
for n in LONG:
    wp1.require(RL, n)
wp1.run(15)
start = len(wp1.sent)
wp1.slash(RL, ""); wp1.run(10)
msgs = wp1.sent[start:]
kinds = {}
per_sender = {}
for sender, m, _ in msgs:
    kinds[kind_letter(m)] = kinds.get(kind_letter(m), 0) + 1
    per_sender[sender] = per_sender.get(sender, 0) + 1
check(kinds == {"Q": 1, "A": 39, "K": 15, "I": 284},
      "budget: the first check of a session is 40 messages plus 15 asks (2 per item for the others' rows, 1 per item for "
      "the checker's) and 40 add-on rows in 3 parts, 40 space rows, 40 equipment rows, 40 food rows, 40 Hearthstone "
      "rows and the 4 hunters' pet food rows in 1 part (13 asks and 244 rows until 9 Dec 2026: the hearthstone row, "
      "header A shows where each player's Hearthstone is set; 12 asks and 240 rows until 5 Dec 2026: the petFood row carries raw numbers, too long "
      "to travel inline) %r" % kinds)
check(per_sender[RL] <= 18 and max(v for k, v in per_sender.items() if k != RL) <= 10,
      "budget: first check: the checker sends at most 18 messages (16 until the hearthstone row's ask and its own row, "
      "9 Dec 2026; 15 until the petFood ask, 5 Dec 2026), everyone else at most 10 (9 until its hearthstone row) (%d, %d)"
      % (per_sender[RL], max(v for k, v in per_sender.items() if k != RL)))
check(sum(len(m) for _, m, _ in msgs) <= 42900, "budget: first check in a raid of 40 is at most 42.9 KB (42.5 KB until 11 Dec 2026: the language, L=enUS, in every answer and query, 7 bytes, 0.3 KB for 40 (Holger, 11 Dec 2026: the quest panel names the player whose page comes in the leader's language); 42.1 KB until 10 Dec 2026: the done quests' fingerprint, D, in every answer and query, about 7 bytes, 0.3 KB for 40 (Holger, 10 Dec 2026: the party panel's quest filter); 39.2 KB until 9 Dec 2026: the inline experience and mail values and the hearthstone fingerprint in every answer and query, about 22 bytes, 0.9 KB for 40, and the 40 hearthstone rows with their 2 asks, about 1.9 KB (Holger, 9 Dec 2026: header A, experience, where the Hearthstone is set and its cooldown, mail); 38.9 KB until 8 Dec 2026: the inline maxima value, m=<health>_<mana>, about 7 bytes in every answer and query, 0.3 KB for 40 (8 Dec 2026, the 216-alpha self test: the game keeps another player's maximum health secret, so each player's AllSet sends its own for the potions' share); 38.6 KB until 7 Dec 2026: the inline framerate and network values in every answer and query, v=- and y=- before the first 15 s of samples, 0.15 KB for 40 (Holger, 7 Dec 2026: Framerate and Network in the System category); raised from 34.5 KB on 5 Dec 2026, no change to the protocol: the fake client's players now wear six more armour items, about 100 bytes more per equipment row, 4.1 KB for 40, because readiness follows Condition and a player in three items was always not ready; raised from 34.4 KB on 4 Dec 2026 for the talents fingerprint in every answer, its row only while a details panel shows the player; raised from 34.0 KB the same day for the inline weaponSkills value, k=0 in every answer and hello, 0.1 KB, and up to 3 bytes more each for players who know weapon skills, 0.3 KB in all; protocol 3, 4 Dec 2026: down from 41.2 KB, short keys and sender ids in every answer and row part; the bagList and foodList fingerprints, 3 Dec 2026; their rows only on hover; the inline pawn value; the inline trainer value and the spells fingerprint, 4 Dec 2026: 0.9 KB, and 0.3 KB for a trainer value of players who visited one, longer than the test's x; the bagContents fingerprint, 4 Dec 2026, its row only on a click), rows to the group (%d bytes)"
      % sum(len(m) for _, m, _ in msgs))
start = len(wp1.sent)
wp1.slash(RL, ""); wp1.run(4)
msgs = wp1.sent[start:]
kinds = {}
per_sender = {}
for sender, m, _ in msgs:
    kinds[kind_letter(m)] = kinds.get(kind_letter(m), 0) + 1
    per_sender[sender] = per_sender.get(sender, 0) + 1
check(kinds == {"Q": 1, "A": 39}, "budget: every later check in a raid of 40 is 40 messages %r" % kinds)
check(max(per_sender.values()) == 1, "budget: every player sends one message per check")
check(sum(len(m) for _, m, _ in msgs) <= 9500, "budget: a later check is at most 9.5 KB (9.2 KB until 11 Dec 2026: the language, L=enUS, in every answer, 7 bytes, 0.3 KB for 40 (Holger, 11 Dec 2026: the quest panel names the player whose page comes in the leader's language); 8.8 KB until 10 Dec 2026: the done quests' fingerprint, D, in every answer, about 7 bytes, 0.3 KB for 40 (Holger, 10 Dec 2026: the party panel's quest filter); 7.7 KB until 9 Dec 2026: the inline experience and mail values and the hearthstone fingerprint in every answer, about 22 bytes, 1 KB for 40 (Holger, 9 Dec 2026: header A); 7.4 KB until 8 Dec 2026: the inline maxima value, m=<health>_<mana>, about 7 bytes in every answer, 0.3 KB for 40 (8 Dec 2026, the 216-alpha self test: the game keeps another player's maximum health secret, so each player's AllSet sends its own for the potions' share); 6.4 KB until 7 Dec 2026: the "
      "inline framerate and network values in every answer, Min, Avg, Max and the minutes each, about 25 bytes, 1 KB "
      "for 40 (Holger, 7 Dec 2026: Framerate and Network in the System category; they go out with the hellos and "
      "answers only, never in an F message of their own unless a details panel shows the player); 5.6 KB until 7 Dec 2026: the "
      "inline quests value, up to 8 characters, and the questList fingerprint in every answer, about 20 bytes, 0.8 KB for "
      "40 (Holger, 7 Dec 2026: who has turned in and who has a quest ready to turn in); the questList row only while a "
      "details panel's Quest log tooltip shows the player; 4.84 KB until 6 Dec 2026: "
      "the inline durability value, one 5%% step per slot, about 18 bytes in every answer, 0.75 KB for 40 (Holger, 6 Dec "
      "2026): in exchange the equipment row no longer goes out again with every durability point lost, a third of the "
      "traffic while playing; 4.8 KB until 5 Dec 2026: the "
      "hunters' petFood fingerprint, 6 characters where an inline count of 1 to 2 was, 20 bytes for the 4 hunters of a raid "
      "of 40; 4.6 KB until the inline weaponSkills value and the talents fingerprint, 4 Dec 2026, in every answer, the talents row only while a details panel shows the player; protocol 3, 4 Dec 2026: down from 8.0 KB, short keys and sender ids; the bagList and foodList fingerprints, 3 Dec 2026; the inline pawn value; the inline trainer value and the spells fingerprint, 4 Dec 2026: 0.9 KB, and 0.3 KB for a trainer value of players who visited one, longer than the test's x; the bagContents fingerprint) (%d bytes)"
      % sum(len(m) for _, m, _ in msgs))
check(refused(wp1) == 0, "budget: no message refused by the game's throttle")
start = len(wp1.sent)
wp1.run(60)
beats = [m for _, m, _ in wp1.sent[start:] if is_hello(m)]
check(len(beats) == 40 and sum(len(m) for m in beats) <= 9300,
      "budget: the heartbeat in a raid of 40 is 40 hellos a minute, at most 9.3 KB (9.0 KB until 11 Dec 2026: the language, L=enUS, in every hello, 7 bytes, 0.3 KB for 40 (Holger, 11 Dec 2026: the quest panel names the player whose page comes in the leader's language); 8.6 KB until 10 Dec 2026: the done quests' fingerprint, D, in every hello, about 7 bytes, 0.3 KB for 40 (Holger, 10 Dec 2026: the party panel's quest filter); 7.5 KB until 9 Dec 2026: the inline experience and mail values and the hearthstone fingerprint in every hello, about 22 bytes, 1 KB for 40 (Holger, 9 Dec 2026: header A); 7.2 KB until 8 Dec 2026: the inline maxima value, m=<health>_<mana>, about 7 bytes in every hello, 0.3 KB for 40 (8 Dec 2026, the 216-alpha self test: the game keeps another player's maximum health secret, so each player's AllSet sends its own for the potions' share); 6.2 KB until 7 Dec 2026: the inline "
      "framerate and network values in every hello, about 25 bytes, 1 KB for 40; in exchange a new value never sends a "
      "message of its own while nobody watches, where an F message every 30 s from every player would be about 80 "
      "messages and 2.8 KB a minute; 5.4 KB until 7 Dec 2026: the inline "
      "quests value and the questList fingerprint in every hello, about 20 bytes, 0.8 KB for 40; 4.64 KB until 6 Dec 2026: the inline "
      "durability value in every hello, about 18 bytes, 0.74 KB for 40, so that a durability point lost no longer sends "
      "the equipment row; protocol 3, 4 Dec 2026; 4.6 KB until "
      "5 Dec 2026, the hunters' petFood fingerprint in place of an inline count, 20 bytes) (%d, %d bytes)"
      % (len(beats), sum(len(m) for m in beats)))

# P2. A raid forms: 38 players join, one every 2 seconds, after the leader has checked
pr = big_raid(addons=False)
wp2 = World(pr[:2], raid=True)
wp2.slash(RL, ""); wp2.run(4)
for i in range(2, 40):
    m = dict(pr[i], online=True, guid="Player-1-%08d" % (i + 1))
    wp2.members.append(m)
    add_client(wp2, m["name"])
    for name in wp2.clients:
        wp2.fire(name, "GROUP_ROSTER_UPDATE")
    wp2.fire(m["name"], "GROUP_JOINED")
    wp2.run(2)
wp2.run(30)
queries = len([1 for _, m, _ in wp2.sent if is_query(m)])
check(queries <= 1 + (38 * 2) // 10 + 2, "raid forming: at most one automatic check every 10 s (%d checks)" % queries)
check(refused(wp2) == 0, "raid forming: no message refused by the game's throttle")
check(wp2.last(RL)["installed"] == 40, "raid forming: all 40 have AllSet at the end")
