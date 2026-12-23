"""Every frame of every movement of the other windows (Holger, 23 Dec 2026): the quest panel, the details panel, the
Dungeons tab with its side panel, the boss window and the side tabs, looked at as movements_party.py does (its docstring
has what is checked; tests/frames.py how).

Run alone: python tests/run_tests.py movements_windows   (the harness: tests/harness.py; about 15 s, on LuaJIT)

A new movement gets a line here: moves("window: what happens", what starts it).
"""
from harness import *  # noqa: F401,F403
from frames import Movements, bags, click, leave_and_join, member, quest_party, quests, worn

COVERS = ["QuestPanel.lua", "TreePanel.lua", "DungeonPanel.lua", "DungeonDetails.lua", "BossPanel.lua", "WindowTabs.lua"]
BORIN, CIRA = "Borin Stonehand", "Cira Moonwhisper"
FAR = "The Northern Stranglethorn Vale Highlands"          # a zone's name that takes two lines

# As in movements_party.py: found on the first day (23 Dec 2026), more than a small fix; adding one needs Holger's OK
ARRIVING = "what comes fades in at its place while what was there still leaves or moves away"
KNOWN = {
    "quest panel: another's quest, its page arrives": ARRIVING,
    "quest panel: a quest turned in": ARRIVING,
    "quest panel: a player goes offline": ARRIVING,
    "quest panel: a player comes back": ARRIVING,
    "details: the player goes offline": ARRIVING,
    "details: the player comes back": ARRIVING,
    "details: a bag's row comes": ARRIVING,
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
# The details panel (TreePanel.lua from DetailsPanel.lua's model, Header.lua)
# ---------------------------------------------------------------------------------------------------------------------
w, g, PR = moves.world(details_party(), tall=True)
f, B, C = g.AllSetDetailsPanel, w.guid(BORIN), w.guid(CIRA)
moves("details: opening", lambda: PR.ShowDetailsPanel(B), still=True)
play(w, LEAD, 3)
moves("details: bags fill", lambda: bags(w, BORIN, -6))

def points():
    w.g(BORIN).UNSPENT = 2
    w.fire(BORIN, "TRAIT_TREE_CURRENCY_INFO_UPDATED")
moves("details: talent points to spend", points)
moves("details: a zone whose name wraps", lambda: member(w, 1, map=FAR))
moves("details: a zone on one line again", lambda: member(w, 1, map="Elwynn Forest"))

moves("details: a chest worn", lambda: worn(w, BORIN, 40))
moves("details: a chest repaired", lambda: worn(w, BORIN, 100))
moves("details: another player's tab", lambda: click(next(t for t in f.tabs.values() if t.shown and t.guid == C)),
      still=True)
PR.ShowDetailsPanel(B); play(w, LEAD, 2)
moves("details: the player goes offline", lambda: member(w, 1, online=False))
moves("details: the player comes back", lambda: member(w, 1, online=True))
leave_and_join(moves, "details")
PR.ShowDetailsPanel(w.guid(LEAD)); play(w, LEAD, 2)
bag = g.BAGS[5]

def reagents(b):
    g.BAGS[5] = b
    w.fire(LEAD, "BAG_UPDATE_DELAYED")
moves("details: a bag's row goes", lambda: reagents(None))
moves("details: a bag's row comes", lambda: reagents(bag))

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
