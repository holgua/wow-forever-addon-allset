"""Every frame of every movement of the party panel (Holger, 23 Dec 2026): tests/frames.py films each one at 60 frames a
second and looks at every frame as the game draws it. No text over another text, nothing drawn over a text, nothing
outside its window, nothing that jumps further in one frame than its movement allows. The other windows':
movements_windows.py; proof that the check bites: movements_mutations.py.

Run alone: python tests/run_tests.py movements_party   (the harness: tests/harness.py; about 20 s, on LuaJIT)

A new movement gets a line here: moves("party: what happens", what starts it). motion_guard.py fails on a window that
moves and has no movement file.
"""
from harness import *  # noqa: F401,F403
from frames import Movements, bags, click, leave_and_join, member, quest_party, quests, worn

COVERS = ["PartyPanel.lua", "Header.lua", "TreePanel.lua"]
BORIN, CIRA = "Borin Stonehand", "Cira Moonwhisper"
FAR = "The Northern Stranglethorn Vale Highlands"          # a zone's name that takes two lines

# What the check found on its first day (23 Dec 2026) that is more than a small fix: these movements draw one thing over
# another for some frames. Only that is let through, only here; adding one needs Holger's OK, as the layer guard's list
# (tests/areas/layers.py).
FOLDING = "the rows of a category close up while their words still show"
FLYING = "a quest line flies over the others, or fades out where they close up"
KNOWN = {
    "party: a quest turned in, Turned in open": FLYING,
    "party: a quest abandoned": FLYING,
    "party: the quest filter hides every quest": FLYING,
    "party: the quest filter as at first again": FLYING,
    "party: a player comes back": FLYING,
    "party: a player installs AllSet": FLYING,
    "party: basics folds": FOLDING,
    "party: basics opens": FOLDING,
    "party: consumables opens": FOLDING,
    "party: quests folds": FOLDING,
    "party: quests opens": FOLDING,
    "party: Collapse all": FOLDING,
    "party: Expand all": FOLDING,
}
use_luajit()
moves = Movements(KNOWN, sometimes=("party: a player installs AllSet",))

players = quest_party()
DAX = players[3]["name"]
players[3]["addon"] = True                # he has AllSet from "a player installs AllSet" on
w, g, PR = moves.world(players, asleep=DAX)
f = g.AllSetPartyPanel
moves("party: opening", PR.ShowPartyPanel, still=True)
play(w, LEAD, 6)
moves("party: a zone whose name wraps", lambda: member(w, 2, map=FAR))
moves("party: a zone on one line again", lambda: member(w, 2, map="Westfall"))
moves("party: bags fill", lambda: bags(w, BORIN, -6))
moves("party: a level-up", lambda: member(w, 1, level=21))

moves("party: a chest worn", lambda: worn(w, BORIN, 40))
moves("party: a chest repaired", lambda: worn(w, BORIN, 100))

def points():
    w.g(BORIN).UNSPENT = 2
    w.fire(BORIN, "TRAIT_TREE_CURRENCY_INFO_UPDATED")
moves("party: talent points to spend", points)

def turn_in(id_=65):
    log = ((135, 18, False), (153, 18, True), (103, 19, False), (9, 14, False), (214, 18, False))
    quests(w, CIRA, [q for q in log if q[0] != id_])
    w.fire(CIRA, "QUEST_TURNED_IN", id_, 500, 0); w.fire(CIRA, "QUEST_REMOVED", id_)

def abandon():
    quests(w, BORIN, ((135, 18, False), (103, 19, False), (214, 18, False)))
    w.fire(BORIN, "QUEST_REMOVED", 9)

def accept():
    quests(w, BORIN, ((135, 18, False), (103, 19, False), (214, 18, False), (9, 14, False)))
    w.fire(BORIN, "QUEST_ACCEPTED", 9)
moves("party: a quest turned in", turn_in)
moves("party: a quest abandoned", abandon)
moves("party: a quest accepted", accept)


def filters(hide):
    PR.SetSetting("questFilters", w.clients[LEAD].table_from({q: True for q in PR.QUEST_FILTERS.values()}) if hide else None)
    PR.RefreshPartyPanel()


moves("party: the quest filter hides every quest", lambda: filters(True))
moves("party: the quest filter as at first again", lambda: filters(False))
moves("party: a player goes offline", lambda: member(w, 1, online=False))
moves("party: a player comes back", lambda: member(w, 1, online=True))
band = {b.id: b.toggle for b in f.bands.values() if b.toggle}
for c in ("basics", "consumables", "quests", "equipment"):
    moves("party: %s folds" % c, lambda: click(band[c]))
    if c == "basics":
        moves("party: a folded lamp changes", lambda: bags(w, BORIN, 12))
    moves("party: %s opens" % c, lambda: click(band[c]))
part = {b.id: b.part for b in f.bands.values() if b.part}
for c in ("turnedIn", "open", "ready", "noton"):              # the quest sections (23 Dec 2026), Turned in folded at first
    first, then = ("opens", "folds") if c == "turnedIn" else ("folds", "opens")
    moves("party: section %s %s" % (c, first), lambda: click(part[c]))
    moves("party: section %s %s" % (c, then), lambda: click(part[c]))
click(part["turnedIn"]); play(w, LEAD, 2)
moves("party: a quest turned in, Turned in open", lambda: turn_in(153))
moves("party: Collapse all", lambda: click(f.viewMenu.collapse))
moves("party: a player goes offline, all folded", lambda: member(w, 1, online=False))
moves("party: a player comes back, all folded", lambda: member(w, 1, online=True))
moves("party: Expand all", lambda: click(f.viewMenu.expand))
leave_and_join(moves, "party")


def install():
    w.resume(DAX)
    w.fire(DAX, "PLAYER_ENTERING_WORLD", True, False)


moves("party: a player installs AllSet", install)
moves.end(COVERS)
