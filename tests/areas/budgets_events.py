"""Performance: throttled and blocked messages, event storms, the bags read once, badge redraws (P4 to P8)

Run alone: python tests/run_tests.py budgets_events   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403


def counts(w, name):
    return dict(w.g(name).COUNT.items())


def reset_counts(w, name):
    g = w.g(name)
    for k in list(g.COUNT.keys()):
        g.COUNT[k] = 0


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
check(here == 40 and wp4.last(RL)["installed"] == 40 and wp4.last(RL)["broken"] == [],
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
check(wp5.look(LEAD, "Cira Moonwhisper") == "broken", "lockdown: the late answer and add-on states correct the state")
o = wp5.open(LEAD, "Cira Moonwhisper")
_r5 = wp5.row(LEAD, "Cira Moonwhisper", "addons")[0]
check(o and _r5 and _r5.loaded == 2 and _r5.byName["bugsack"] == "O",
      "lockdown: the late row reaches the panel: 2 add-ons loaded, BugSack disabled")
check(wp5.last(LEAD)["missing"] == [] and wp5.last(LEAD)["broken"] == ["Cira Moonwhisper"],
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
wp6.g(RL).PR.ShowPartyPanel(); play(wp6, RL, 10)
fp6 = wp6.g(RL).AllSetPartyPanel


def redraws6():
    """Runs what is due now and the open party panel's next tick; how often it was drawn in it"""
    r = fp6.redraws or 0
    wp6.run(0); play(wp6, RL, 0.5)
    return (fp6.redraws or 0) - r


reset_counts(wp6, RL)
for _ in range(100):
    wp6.g(RL).FIRE("GROUP_ROSTER_UPDATE")
r = redraws6()
c = counts(wp6, RL)
check(c.get("Roster", 0) <= 3 and c.get("UpdateBadges", 0) <= 1 and r <= 1,
      "storm: 100 roster updates in one frame: the badges and the window drawn at most once: %r, %d" % (c, r))
reset_counts(wp6, RL)
wp6.g(RL).SlashCmdList.ALLSET("")
wp6.deliver()
r = redraws6()
c = counts(wp6, RL)
check(c.get("Roster", 0) <= 4 and c.get("UpdateBadges", 0) <= 2 and r <= 2,
      "storm: 39 answers in one frame: the badges and the window drawn at most twice: %r, %d" % (c, r))
other = "Raider 07 Longlastname"
reset_counts(wp6, other)
wp6.run(4)
check(counts(wp6, other).get("Roster", 0) <= 2, "storm: a player who didn't check does almost no work (%r)" % counts(wp6, other))

# P6b. Status flags (AFK, dead) fire for every unit many times a second in a fight: 100 in one frame, one redraw
for m in wp6.members[1:11]:
    m["afk"] = True
wp6.sync_roster(frames=False)
reset_counts(wp6, RL)
for i in range(100):
    wp6.g(RL).FIRE("UNIT_FLAGS", "raid%d" % (i % 40 + 1))
    wp6.g(RL).FIRE("UNIT_FLAGS", "target")
r = redraws6()
c = counts(wp6, RL)
afk = [wp6.g(RL).PR.Get(m["guid"], "game.status") for m in wp6.members[1:11]]
check(c.get("UpdateBadges", 0) == 1 and r == 1 and afk == ["afk"] * 10,
      "storm: 200 status flag events in one frame, 10 players AFK: one redraw: %r, %d, %r" % (c, r, afk))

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

# P8. Badge redraws in a raid of 40 (7 Dec 2026: every message redrew all 40 badges, 40% of the budgets tests' time): a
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
check(c.get("PaintMark", 0) <= 2 and wbr.look(RL, RAIDER) == "broken",
      "budget: one player's new row in a raid of 40: at most 2 badges painted again, theirs and your own (%r)" % c)
reset_counts(wbr, RL)
wbr.slash(RL, ""); wbr.run(4)
gbr.NOW = wbr.now; gbr.TICK()
c = counts(wbr, RL)
check(c.get("PaintMark", 0) <= 2 * 40,
      "budget: a later check in a raid of 40 (40 messages): at most 2 paints per badge, the query's Checking and the "
      "answer (%r)" % c)

# P10. The party panel (PartyPanel.lua, 9 Dec 2026): a tick with nothing changed makes no widget calls and draws no
# column; one player's level-up redraws that player's column and the quest chains, about one column's widget calls
# (budget 360; measured 127 on 9 Dec 2026). The cache reads of both are counted too since 25 Dec 2026 (the old details
# panel's budget until then, in a raid of 40)


def reads_pp():
    return sum(c.n for c in gpp.PR.cacheReads.values())


wpp = World(details_party())
for n in wpp.clients:
    wpp.fire(n, "PLAYER_ENTERING_WORLD", True, False)
wpp.check(LEAD); wpp.settle(); wpp.run(70)
gpp = wpp.g(LEAD)
fpp = gpp.AllSetPartyPanel
gpp.PR.ShowPartyPanel(); play(wpp, LEAD, 10); wpp.run(40)
fpp.Tick(); fpp.Tick()
gpp.WIDGET_CALLS = 0
d0, c0 = fpp.columnDraws, reads_pp()
for _ in range(20):
    fpp.Tick()
tick_reads = (reads_pp() - c0) / 20
check(gpp.WIDGET_CALLS == 0 and fpp.columnDraws == d0,
      "budget: the party panel's tick with nothing changed: no widget calls, no column drawn (%d calls, %d columns)"
      % (gpp.WIDGET_CALLS, fpp.columnDraws - d0))
check(tick_reads <= 160, "budget: the party panel's tick with nothing changed: %.1f cache reads (budget 160; 144 on 25 Dec 2026)" % tick_reads)
wpp.members[1]["level"] = 21; wpp.sync_roster(frames=False)
gpp.WIDGET_CALLS = 0
d0, r0, c0 = fpp.columnDraws, fpp.redraws, reads_pp()
fpp.Tick()
level_reads = reads_pp() - c0
check(fpp.columnDraws - d0 == 1 and fpp.redraws - r0 == 1 and gpp.WIDGET_CALLS <= 360,
      "budget: Borin's level-up redraws his column alone and the chains: %d column, %d widget calls (budget 360)"
      % (fpp.columnDraws - d0, gpp.WIDGET_CALLS))
check(level_reads <= 295, "budget: Borin's level-up on the party panel: %d cache reads (budget 295; 266 on 25 Dec 2026)" % level_reads)
