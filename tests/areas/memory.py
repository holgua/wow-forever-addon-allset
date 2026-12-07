"""Performance: memory over a long evening, garbage per redraw, the details panel's work in a raid of 40

Run alone: python tests/run_tests.py memory   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

# P7. Memory: 200 players come and go over a long evening; memory and saved variables stay small
# (a raid of 10: every joiner's AllSet now checks the group and takes every row, which a raid of 40 makes slow to simulate
# 200 times; the leader's memory per join is what is measured)
_p7 = big_raid()[:10]
_p7[0]["new_rules"] = True              # AllSet's own rules: joiners with nothing in their bags are not ready
wp7 = World(_p7, raid=True)
wp7.require(RL, LONG[0]); wp7.slash(RL, ""); wp7.run(15)
g7 = wp7.g(RL)


def churn(w, rounds, base):
    for r in range(rounds):
        gone = w.members.pop(1)
        w.clients.pop(gone["name"], None)
        m = dict(name="Joiner %03d Lastname" % (base + r), cls="MAGE", addon=True, addons={LONG[0]: "loaded"}, online=True,
                 guid="Player-2-%08d" % (base + r))
        w.members.append(m)
        add_client(w, m["name"])
        w.fire(RL, "GROUP_ROSTER_UPDATE")
        w.fire(m["name"], "GROUP_JOINED")
        w.run(12)


# Collected every 20 joins, as the game's garbage collector runs all the time: 160 joins without a collection pile up
# enough short-lived strings to double Lua's string table (8192 slots, 32 KB more, which a collection never gives
# back), a one-off of the test's heap, not memory AllSet keeps per join (found when SelfTest.lua added its strings)
# The fake chat frame (PRINTS in the mock) kept every chat line, one "has AllSet" line per join, 100 bytes each; the
# game's chat frame keeps a few hundred lines and drops the oldest. Those lines, not AllSet, pushed the string table
# over 8192 slots on the last joins (4 Dec 2026, when the "Worn out at level" strings were added), so the log is
# emptied before each collection: what is measured is AllSet's memory.
CLEAR_CHAT = "for i = #PRINTS, 1, -1 do PRINTS[i] = nil end"
for r in range(0, 40, 20):
    churn(wp7, 20, r); wp7.clients[RL].execute(CLEAR_CHAT); g7.collectgarbage("collect")
# Lua's string table doubles once its strings outnumber its slots and shrinks again only below a quarter: a one-off
# 32 KB step whenever AllSet's own strings sit near a power of two (4 Dec 2026: removing the character tab moved them
# there). Grown before the first count, as a long session grows it, so the budget measures what joins keep
wp7.clients[RL].execute("local t = {} for i = 1, 20000 do t[i] = 'warm-' .. i end t = nil")
for _ in range(6):
    g7.collectgarbage("collect")        # each collection halves a table less than a quarter full, until it isn't
# The collections can halve it below what a session keeps: 20 more joins grow it back before the first count (5 Dec 2026:
# with the badges back, a badge on every group frame, the string table sat a step below after them and grew 64 KB in the
# first 20 joins counted; without the warm-up joins add 0.5 KB, and the 140 joins after that step added 0.3 KB)
churn(wp7, 20, 40); wp7.clients[RL].execute(CLEAR_CHAT); g7.collectgarbage("collect")
kb1 = g7.collectgarbage("count")
for r in range(60, 220, 20):
    churn(wp7, 20, r); wp7.clients[RL].execute(CLEAR_CHAT); g7.collectgarbage("collect")
# Counted the same way as kb1 (5 Dec 2026, one game.items map in place of five): how many strings live at once between
# two collections depends on when the collector runs, so the joins can double the string table twice (96 KB) and a
# collection halves it only once. Collected until it stops shrinking, kb2 is what the joins keep, as kb1 is.
for _ in range(6):
    g7.collectgarbage("collect")
kb2 = g7.collectgarbage("count")
players = len(list(g7.PR.players.keys()))
check(players <= 10, "memory: only players in the group are kept (%d)" % players)
check(kb2 - kb1 < 32, "memory: 160 more joins add less than 32 KB (%.1f KB)" % (kb2 - kb1))
db = dict(g7.AllSetDB.items())
check(sorted(db.keys()) == ["format", "memory", "settings", "window"]
      and set(dict(db["settings"].items()).keys()) <= {"requiredAdded", "requiredRemoved"}
      and len(lua_list(db["settings"].requiredAdded)) <= 10
      and not list(db["window"].keys()) and not list(db["memory"].keys()),
      "saved variables: the format and the leader's change to the required list, nothing else", lua_plain(db))

# P8. Garbage while an overlay is open in a raid of 40 (it redraws twice a second)
# The raid of the event storm tests (budgets_events.py, P6 and P6b), built again here: checked, the details panel open on
# Raider 05, ten players AFK (the debug panel until it went, 6 Dec 2026)
wp6 = World(big_raid(addons=False), raid=True)
wp6.slash(RL, ""); wp6.run(4)
wp6.open(RL, "Raider 05 Longlastname")
for m in wp6.members[1:11]:
    m["afk"] = True
wp6.sync_roster(frames=False); wp6.run(4)
g6 = wp6.g(RL)
g6.collectgarbage("collect"); g6.collectgarbage("stop")
k0 = g6.collectgarbage("count")
for _ in range(120):
    g6.PR.RefreshDetailsPanel()
kb = g6.collectgarbage("count") - k0
g6.collectgarbage("restart")
check(kb / 120 < 3, "garbage: a details panel redraw in a raid of 40 makes less than 3 KB (%.2f KB)" % (kb / 120))

# P9. The details panel in a raid of 40 (review PR 5): a tick with nothing changed builds and draws nothing; a change to
# the player shown redraws that panel once. Measured on 5 Dec 2026: before, every tick read the cache 344 times and made
# 339 widget calls (SetText, SetPoint, Show, SetTextColor) in a raid of 40.
g6.PR.ShowDetailsPanel(wp6.guid("Raider 05 Longlastname")); play(wp6, RL, 1)
fd6 = g6.AllSetDetailsPanel


def reads6():
    return sum(c.n for c in g6.PR.cacheReads.values())


n6, r6, wc6 = fd6.redraws, reads6(), g6.WIDGET_CALLS
play(wp6, RL, 5)
idle_reads, idle_calls = (reads6() - r6) / 10, (g6.WIDGET_CALLS - wc6) / 10
check(fd6.redraws == n6 and idle_calls == 0 and idle_reads <= 10,
      "performance: an idle details panel in a raid of 40: no redraw, %.0f widget calls and %.0f cache reads a tick "
      "(budget 0 and 10; before: 339 and 344)" % (idle_calls, idle_reads))
n6, r6, wc6 = fd6.redraws, reads6(), g6.WIDGET_CALLS
wp6.members[5]["level"] = 30; wp6.sync_roster(frames=False); play(wp6, RL, 0.5)
ch_reads, ch_calls = reads6() - r6, g6.WIDGET_CALLS - wc6
# 7 Dec 2026: 104 reads (100 before): the System category's Framerate and Network rows, one read each, where the
# Others row read none of its own (Holger, 7 Dec 2026), and the low-level rules of the same day, 102 measured.
# 6 Dec 2026: 360 and 100 (300 and 60 before): the header's readiness phrase is worked out from every row the panel
# shows and the rules (about 37 reads), and a new phrase can wrap the header's second line, which places the rows again
check(fd6.redraws == n6 + 1 and ch_calls <= 360 and ch_reads <= 104,
      "performance: a level-up of the player shown in a raid of 40: one redraw, %d widget calls and %d cache reads "
      "(budget 360 and 104; the side tabs aren't read or placed again)" % (ch_calls, ch_reads))
g6.PR.HideDetailsPanel()
