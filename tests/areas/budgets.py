"""Performance: message budgets, throttling, blocked messages, event storms

Run alone: python tests/run_tests.py budgets   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

# Performance: message budget, lost messages, event storms, memory
# ---------------------------------------------------------------------------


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
check(kinds == {"Q": 1, "A": 39, "K": 13, "I": 244},
      "budget: the first check of a session is 40 messages plus 13 asks (2 per item for the others' rows, 1 per item for "
      "the checker's) and 40 add-on rows in 3 parts, 40 space rows, 40 equipment rows, 40 food rows and the 4 hunters' "
      "pet food rows in 1 part (12 asks and 240 rows until 5 Dec 2026: the petFood row carries raw numbers, too long "
      "to travel inline) %r" % kinds)
check(per_sender[RL] <= 16 and max(v for k, v in per_sender.items() if k != RL) <= 9,
      "budget: first check: the checker sends at most 16 messages (15 until the petFood ask, 5 Dec 2026), everyone "
      "else at most 9 (%d, %d)"
      % (per_sender[RL], max(v for k, v in per_sender.items() if k != RL)))
check(sum(len(m) for _, m, _ in msgs) <= 38900, "budget: first check in a raid of 40 is at most 38.9 KB (38.6 KB until 7 Dec 2026: the inline framerate and network values in every answer and query, v=- and y=- before the first 15 s of samples, 0.15 KB for 40 (Holger, 7 Dec 2026: Framerate and Network in the System category); raised from 34.5 KB on 5 Dec 2026, no change to the protocol: the fake client's players now wear six more armour items, about 100 bytes more per equipment row, 4.1 KB for 40, because readiness follows Condition and a player in three items was always not ready; raised from 34.4 KB on 4 Dec 2026 for the talents fingerprint in every answer, its row only while a details panel shows the player; raised from 34.0 KB the same day for the inline weaponSkills value, k=0 in every answer and hello, 0.1 KB, and up to 3 bytes more each for players who know weapon skills, 0.3 KB in all; protocol 3, 4 Dec 2026: down from 41.2 KB, short keys and sender ids in every answer and row part; the bagList and foodList fingerprints, 3 Dec 2026; their rows only on hover; the inline pawn value; the inline trainer value and the spells fingerprint, 4 Dec 2026: 0.9 KB, and 0.3 KB for a trainer value of players who visited one, longer than the test's x; the bagContents fingerprint, 4 Dec 2026, its row only on a click), rows to the group (%d bytes)"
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
check(sum(len(m) for _, m, _ in msgs) <= 7400, "budget: a later check is at most 7.4 KB (6.4 KB until 7 Dec 2026: the "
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
check(len(beats) == 40 and sum(len(m) for m in beats) <= 7200,
      "budget: the heartbeat in a raid of 40 is 40 hellos a minute, at most 7.2 KB (6.2 KB until 7 Dec 2026: the inline "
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

# P3. Everyone in a raid of 40 goes through a loading screen at once (hellos) with a required list: rows unchanged,
# nothing asked
wp3 = World(big_raid(), raid=True)
wp3.require(RL, LONG[0]); wp3.slash(RL, ""); wp3.run(15)
q_before = len([1 for _, m, _ in wp3.sent if is_query(m)])
n_before = len(wp3.sent)
for name in list(wp3.clients):
    if name != RL:
        wp3.fire(name, "PLAYER_ENTERING_WORLD")
wp3.run(20)
q_after = len([1 for _, m, _ in wp3.sent if is_query(m)])
k_after = len([1 for _, m, _ in wp3.sent[n_before:] if m[0] in "KI"])
check(q_after == q_before and k_after == 0, "reload storm: 39 hellos, same fingerprints: no check, no asks (%d, %d)"
      % (q_after - q_before, k_after))
check(refused(wp3) == 0, "reload storm: no message refused by the game's throttle")
# P3b. Everyone but the leader reloads their UI at once: every reloaded AllSet starts empty and learns the group's state by itself.
# The first query heard is shared by all, the rows each of them lacks come to the whole group once, the leader asks nothing.
n_before = len(wp3.sent)
for name in list(wp3.clients):
    if name != RL:
        add_client(wp3, name)
        wp3.fire(name, "PLAYER_ENTERING_WORLD", False, True)
wp3.run(60)
new3 = wp3.sent[n_before:]
fq3 = [s_ for s_, m, _ in new3 if is_query(m, everyone=True)]
# At most two: two reloaded players whose automatic checks start within the same 0.1 s both send a query before
# hearing the other's (each waits 3 to 6 s at random; the send queue goes out every 0.1 s). Until 5 Dec 2026 every
# fake player drew from one shared random sequence, and this raid happened to draw no two that close; with its own
# numbers per player, as in the game, two collide here. Telling two such checks apart and keeping one is a follow-up.
check(1 <= len(fq3) <= 2, "reload storm: one check for the whole raid, two when two start in the same 0.1 s (%d)"
      % len(fq3))
check(not any(s_ == RL and m[0] == "K" for s_, m, _ in new3), "reload storm: the leader, who holds every row, asks for nothing")
check(len([1 for _, m, _ in new3 if m[0] == "I"]) <= 2 * 240,
      "reload storm: rows go out at most twice over (%d parts)" % len([1 for _, m, _ in new3 if m[0] == "I"]))
r3 = "Raider 17 Longlastname"
g3 = wp3.g(r3)
g3.NOW = wp3.now
held3 = [g3.PR.RowStatus(m["guid"], it) for m in wp3.members for it in ("addons", "space", "equipment", "food")]
check(all(g3.PR.Look(m["guid"]) == "installed" for m in wp3.members) and all(h == "here" for h in held3),
      "reload storm: a reloaded player sees the whole raid with every row (%d of %d here)"
      % (held3.count("here"), len(held3)))
check(refused(wp3) == 0, "reload storm: nothing refused by the game's throttle")

# P4. Throttled messages are sent again, not lost
wp4 = World(big_raid(), raid=True)
for n in LONG:
    wp4.require(RL, n)
wp4.run(15)
wp4.g(RL).THROTTLE_BURST = 1          # the leader may send only one message at once
wp4.g(RL).THROTTLE_REGEN = 0.5
wp4.slash(RL, "") ; wp4.run(10)     # 1 query and 6 asks, one a second once the game refuses
check(wp4.g(RL).REFUSED.throttle and wp4.g(RL).REFUSED.throttle > 0, "throttle: the game refused some of the leader's messages")
g4 = wp4.g(RL)
here = len([1 for m in wp4.members if g4.PR.RowStatus(m["guid"], "addons") == "here"])
check(here == 40 and wp4.last(RL)["installed"] == 40 and wp4.last(RL)["notready"] == [],
      "throttle: the refused messages went out later, every row arrived (%d)" % here)

# P5. A player whose messages are blocked (restricted content) is not shown as "No AllSet" for good
wp5 = World(addon_party()[:3])
wp5.require(LEAD, "BugSack"); wp5.run(15)
wp5.g("Cira Moonwhisper").LOCKDOWN = True
wp5.slash(LEAD, ""); wp5.run(4)
check(wp5.look(LEAD, "Cira Moonwhisper") == "missing", "lockdown: no answer within 3 s shows orange")
wp5.run(10)
wp5.g("Cira Moonwhisper").LOCKDOWN = False
wp5.run(10)
check(wp5.look(LEAD, "Cira Moonwhisper") == "notready", "lockdown: the late answer and add-on states correct the state")
o = wp5.open(LEAD, "Cira Moonwhisper")
check(o and G(o, "AddOns") == "AddOns: Loaded add-ons = 2 of 3; AllSet = Loaded (L); BugSack = Disabled (O); BugGrabber = Loaded (L)",
      "lockdown: the late row reaches the panel")
check(wp5.last(LEAD)["missing"] == [] and wp5.last(LEAD)["notready"] == ["Cira Moonwhisper"],
      "lockdown: [Post to group] uses the late answer")
wp5b = World(addon_party()[:3])
wp5b.g("Borin Stonehand").LOCKDOWN = True
wp5b.slash(LEAD, ""); wp5b.run(200)
sent_b = len([1 for s, _, _ in wp5b.sent if s == "Borin Stonehand"])
check(sent_b == 0, "lockdown: blocked messages are not sent while blocked")
check(wp5b.g("Borin Stonehand").PR.QueueSize(False) == 0,
      "lockdown: messages blocked for over a minute are dropped, all but the newest hello")

# P6. Event storm: 100 roster updates and 39 answers in one frame cost one roster scan and one redraw
wp6 = World(big_raid(addons=False), raid=True)
wp6.slash(RL, ""); wp6.run(4)
wp6.open(RL, "Raider 05 Longlastname")
reset_counts(wp6, RL)
for _ in range(100):
    wp6.g(RL).FIRE("GROUP_ROSTER_UPDATE")
wp6.run(0)
c = counts(wp6, RL)
check(c.get("Roster", 0) <= 3 and c.get("RefreshDetailsPanel", 0) <= 1,
      "storm: 100 roster updates in one frame: %r" % c)
reset_counts(wp6, RL)
wp6.g(RL).SlashCmdList.ALLSET("")
wp6.deliver(); wp6.run(0)
c = counts(wp6, RL)
check(c.get("Roster", 0) <= 4 and c.get("RefreshDetailsPanel", 0) <= 2,
      "storm: 39 answers in one frame: %r" % c)
other = "Raider 07 Longlastname"
reset_counts(wp6, other)
wp6.run(4)
check(counts(wp6, other).get("Roster", 0) <= 2, "storm: a player who didn't check does almost no work (%r)" % counts(wp6, other))

# P6b. Status flags (AFK, dead) fire for every unit many times a second in a fight: 100 in one frame, one redraw
wp6.open(RL, "Raider 05 Longlastname")
for m in wp6.members[1:11]:
    m["afk"] = True
wp6.sync_roster(frames=False)
reset_counts(wp6, RL)
for i in range(100):
    wp6.g(RL).FIRE("UNIT_FLAGS", "raid%d" % (i % 40 + 1))
    wp6.g(RL).FIRE("UNIT_FLAGS", "target")
wp6.run(0)
c = counts(wp6, RL)
afk = [wp6.g(RL).PR.Get(m["guid"], "game.status") for m in wp6.members[1:11]]
check(c.get("RefreshDetailsPanel", 0) == 1 and afk == ["afk"] * 10,
      "storm: 200 status flag events in one frame, 10 players AFK: one redraw: %r, %r" % (c, afk))

# P6c. A join when the leader has no AllSet, on a network that takes 0.2 to 0.8 s: one query to the whole group, from
# the AllSet with the lowest GUID (before: every AllSet's timer that fired before it heard another's query sent one)
for size in (10, 25):
    ms = [dict(name="Lead Without", cls="WARRIOR", addon=False)]
    ms += [dict(name="Raider %02d Longlastname" % i, cls=classes[i % 9], addon=True) for i in range(size - 1)]
    wj = World(ms, raid=True, net=dict(latency=(0.2, 0.8), seed=3))
    wj.slash("Raider 05 Longlastname", ""); wj.run(60)
    n0 = len(wj.sent)
    wj.members.append(dict(name="New Joiner", cls="ROGUE", addon=False, online=True, guid="Player-1-00000099"))
    wj.sync_roster()
    for n in list(wj.clients):
        wj.fire(n, "GROUP_ROSTER_UPDATE")
    wj.run(40)
    full = [s for s, m, _ in wj.sent[n0:] if is_query(m, True)]
    check(full == ["Raider 00 Longlastname"], "join, leader without AllSet, %d players: one query from the first AllSet (%r)"
          % (size, full))
    check(all(wj.look(n, "New Joiner") == "missing" for n in wj.clients),
          "join, leader without AllSet, %d players: every AllSet shows the joiner orange" % size)

# P7. The bags are read once per refresh (review, 5 Dec 2026): a hunter with a pet and Pawn, whose space, bagList,
# bagContents, food, foodList, petFood and pawn rows all read the bags, walks every bag slot once after a loot, not
# once per row (before: GetContainerNumSlots 36 times and GetContainerItemInfo 4 to 5 times per slot)
PAWN_BAGS = """
PawnIsInitialized = true
function PawnGetItemData(link) return { Link = link, ID = tonumber(link:match("item:(%d+)")) } end
function PawnIsItemAnUpgrade(item) return nil end
"""
bag_party = [dict(name="Borin Stonehand", cls="WARRIOR", addon=True, level=20, map="Westfall"),
             dict(name="Hela Swiftarrow", cls="HUNTER", addon=True, level=20, map="Westfall", pet=(20, ["Meat", "Fish"]),
                  bags={0: dict(total=16, free=11), 1: dict(total=14, free=12), 5: dict(total=12, free=12)},
                  contents={0: {1: [4540, 10], 2: [2287, 8], 3: [118, 2], 4: [60001, 1], 5: [3220, 3]},
                            1: {1: [1205, 5], 7: [4542, 4]}},
                  lua=PAWN_BAGS)]
wb = World(bag_party)
wb.slash("Borin Stonehand", ""); wb.run(10)
HUNTER = "Hela Swiftarrow"
reset_counts(wb, HUNTER)
wb.fire(HUNTER, "BAG_UPDATE_DELAYED"); wb.run(3)
c = counts(wb, HUNTER)
rows = wb.clients[HUNTER].eval("PR.OwnRow('petFood').value .. '|' .. PR.OwnRow('pawn').value .. '|' .. PR.OwnRow('bagContents').value")
check(c.get("C_Container.GetContainerNumSlots") == 6 and c.get("C_Container.GetContainerNumFreeSlots") == 3
      and c.get("C_Container.GetContainerItemInfo") == 16 + 14 + 12,
      "budget: one refresh after a loot reads each of the 6 bag slots once, the 3 bags in them once and each of their 42 slots once "
      "(%r; rows %r)" % ({k: v for k, v in c.items() if k.startswith("C_Container")}, rows))
check(not rows.startswith("unknown") and "|unknown" not in rows and "4540x10" in rows,
      "budget: the bag snapshot feeds pet food, Pawn and the bag contents (%r)" % rows)
check(wb.clients[HUNTER].eval("PR.BagSnapshot() ~= PR.BagSnapshot()"),
      "budget: outside a refresh every read of the bags is new, so no stale bags are kept")

# P8. Badge redraws in a raid of 40 (7 Dec 2026: every message redrew all 40 badges, 40% of this file's time): a
# badge is worked out and painted again only when its player's data, the rules or the group changed
wbr = World(big_raid(addons=False), raid=True)
wbr.slash(RL, ""); wbr.run(10)
gbr = wbr.g(RL)
gbr.NOW = wbr.now; gbr.TICK()
reset_counts(wbr, RL)
RAIDER = "Raider 07 Longlastname"
wbr.g(RAIDER).UNSPENT = 1
wbr.fire(RAIDER, "TRAIT_TREE_CURRENCY_INFO_UPDATED"); wbr.run(3)
gbr.NOW = wbr.now; gbr.TICK()
c = counts(wbr, RL)
check(c.get("PaintMark", 0) <= 2 and wbr.look(RL, RAIDER) == "notready",
      "budget: one player's new row in a raid of 40: at most 2 badges painted again, theirs and your own (%r)" % c)
reset_counts(wbr, RL)
wbr.slash(RL, ""); wbr.run(4)
gbr.NOW = wbr.now; gbr.TICK()
c = counts(wbr, RL)
check(c.get("PaintMark", 0) <= 2 * 40,
      "budget: a later check in a raid of 40 (40 messages): at most 2 paints per badge, the query's Checking and the "
      "answer (%r)" % c)
