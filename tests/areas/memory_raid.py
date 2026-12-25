"""Performance: garbage per redraw and the old details panel's work in a raid of 40 (its window, which goes with it: the
AllSet window shows at most a party of five)

Run alone: python tests/run_tests.py memory_raid   (the harness: tests/harness.py)
Split from memory.py on 8 Dec 2026, so the parallel runner and GitHub's two test jobs balance.
"""
from harness import *  # noqa: F401,F403

# P8. Garbage while an overlay is open in a raid of 40 (it redraws twice a second)
# The raid of the event storm tests (budgets_events.py, P6 and P6b), built again here: checked, the details panel open on
# Raider 05, ten players AFK (the debug panel until it went, 6 Dec 2026)
wp6 = World(big_raid(addons=False), raid=True)
wp6.slash(RL, ""); wp6.run(4)
wp6.g(RL).NOW = wp6.now
wp6.g(RL).PR.ShowDetailsPanel(wp6.guid("Raider 05 Longlastname"))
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
# 9 Dec 2026, header A: 11 reads (10 before): the stamp counts the Hearthstone's minutes down, one read of its row
check(fd6.redraws == n6 and idle_calls == 0 and idle_reads <= 11,
      "performance: an idle details panel in a raid of 40: no redraw, %.0f widget calls and %.1f cache reads a tick "
      "(budget 0 and 11; before: 339 and 344)" % (idle_calls, idle_reads))
n6, r6, wc6 = fd6.redraws, reads6(), g6.WIDGET_CALLS
wp6.members[5]["level"] = 30; wp6.sync_roster(frames=False); play(wp6, RL, 0.5)
ch_reads, ch_calls = reads6() - r6, g6.WIDGET_CALLS - wc6
# 9 Dec 2026, header A: 115 reads (104 before): the header's model reads the experience, hearthstone and mail rows and
# the class file, and the stamp the Hearthstone's minutes, 113 measured.
# 9 Dec 2026: 125 reads (115 before): Condition split into Durability and Fit, two checks and two rows where there was
# one, each reading the wear model's inputs once per change (121 measured).
# 7 Dec 2026: 104 reads (100 before): the System category's Framerate and Network rows, one read each, where the
# Others row read none of its own (Holger, 7 Dec 2026), and the low-level rules of the same day, 102 measured.
# 6 Dec 2026: 360 and 100 (300 and 60 before): the header's readiness phrase is worked out from every row the panel
# shows and the rules (about 37 reads), and a new phrase can wrap the header's second line, which places the rows again
# 9 Dec 2026, header B: 370 widget calls (360 before): the level counts as "Level 30" in the header's first line, 8
# characters for the Counter to draw where the portrait's disc drew 2 (365 measured; 360 with the number alone)
check(fd6.redraws == n6 + 1 and ch_calls <= 370 and ch_reads <= 125,
      "performance: a level-up of the player shown in a raid of 40: one redraw, %d widget calls and %d cache reads "
      "(budget 370 and 125; the side tabs aren't read or placed again)" % (ch_calls, ch_reads))
g6.PR.HideDetailsPanel()
