"""Every frame of every movement of the other windows (Holger, 23 Dec 2026): the quest panel, the Dungeons
tab with its side panel, the boss window and the side tabs, looked at as movements_party.py does (its docstring has what
is checked; tests/frames.py how).

Run alone: python tests/run_tests.py movements_windows   (the harness: tests/harness.py; about 15 s, on LuaJIT)

A new movement gets a line here: moves("window: what happens", what starts it).
"""
from harness import *  # noqa: F401,F403
from frames import Movements, click, leave_and_join, member, quest_party, quests

COVERS = ["QuestPanel.lua", "DungeonPanel.lua", "DungeonDetails.lua", "BossPanel.lua", "WindowTabs.lua"]
BORIN, CIRA = "Borin Stonehand", "Cira Moonwhisper"

# As in movements_party.py: found on the first day (23 Dec 2026), more than a small fix; adding one needs Holger's OK
ARRIVING = "what comes fades in at its place while what was there still leaves or moves away"
KNOWN = {
    "quest panel: another's quest, its page arrives": ARRIVING,
    "quest panel: a quest turned in": ARRIVING,
    "quest panel: a player goes offline": ARRIVING,
    "quest panel: a player comes back": ARRIVING,
}
use_luajit()
moves = Movements(KNOWN)

# ---------------------------------------------------------------------------------------------------------------------
# The quest panel (QuestPanel.lua), beside the party panel
# ---------------------------------------------------------------------------------------------------------------------
w, g, PR = moves.world(quest_party())
PR.ShowPartyPanel(); play(w, LEAD, 6)
moves("quest panel: another's quest, its page arrives", lambda: PR.ToggleQuestPanel(214))

def kill():
    w.g(BORIN).QUEST_OBJS[214][1][2] = 9
    w.fire(BORIN, "QUEST_LOG_UPDATE")
moves("quest panel: a kill", kill)

def turn_in():
    quests(w, CIRA, ((135, 18, False), (153, 18, True), (103, 19, False), (9, 14, False)))
    w.fire(CIRA, "QUEST_TURNED_IN", 214, 900, 200); w.fire(CIRA, "QUEST_REMOVED", 214)
moves("quest panel: a quest turned in", turn_in)
moves("quest panel: another quest", lambda: PR.ToggleQuestPanel(135), still=True)
moves("quest panel: a player goes offline", lambda: member(w, 1, online=False))
moves("quest panel: a player comes back", lambda: member(w, 1, online=True))

# ---------------------------------------------------------------------------------------------------------------------
# The Dungeons tab (DungeonPanel.lua), its side panel (DungeonDetails.lua), the boss window (BossPanel.lua), the side tabs
# ---------------------------------------------------------------------------------------------------------------------
w, g, PR = moves.world(party())
dungeon_names(w.clients[LEAD])
f = g.AllSetDungeonPanel
moves("dungeons: opening", PR.ShowDungeonPanel, still=True)
play(w, LEAD, 3)
bands = [b for b in PR.DungeonPanelBands().values() if b.list]
moves("dungeons: a band folds", lambda: click(bands[0].head))
moves("dungeons: a band opens", lambda: click(bands[0].head))
moves("dungeons: Collapse all", lambda: click(f.viewMenu.collapse))
moves("dungeons: Expand all", lambda: click(f.viewMenu.expand))
tile = PR.DungeonPanelTiles()["The Deadmines"]
moves("dungeons: another dungeon", lambda: click(tile))
moves("dungeons: a level-up", lambda: member(w, 1, level=26))
boss = PR.DungeonDetailsDrawn().bosses
moves("boss: opening", lambda: click(boss[1].click), still=True)

def levels(n):
    for m in w.members:
        m["level"] = n
    w.sync_roster(frames=False)
moves("boss: a lower party", lambda: levels(14))
moves("boss: a higher party", lambda: levels(24))
moves("boss: another boss", lambda: click(boss[2].click), still=True)
leave_and_join(moves, "dungeons")
moves("tabs: to Details", lambda: click(PR.WindowTabButtons(f).party))
moves("tabs: to Dungeons", lambda: click(PR.WindowTabButtons(g.AllSetPartyPanel).dungeons))

moves.end(COVERS)
