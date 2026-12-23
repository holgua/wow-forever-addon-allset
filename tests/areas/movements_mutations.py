"""Proof that the check of every frame bites (movements_party.py, movements_windows.py, tests/frames.py): a window broken
on purpose, one way at a time, in a copy of the add-on; the film of the movement it breaks must have faults, and the same
film of AllSet as it is none. A mutation whose code is no longer found fails too (the code changed: bring it up to date).

Run alone: python tests/run_tests.py movements_mutations   (the harness: tests/harness.py; about 5 s, on LuaJIT)
"""
import os
import tempfile

import harness
from harness import *  # noqa: F401,F403
from frames import Movements, click, film, member


def dungeon_band(moves):
    w, g, PR = moves.world(party())
    dungeon_names(w.clients[LEAD])
    PR.ShowDungeonPanel(); play(w, LEAD, 3)
    band = [b for b in PR.DungeonPanelBands().values() if b.list][0]
    return w, [lambda: click(band.head)] * 2                         # folds, opens


def equipment(moves):
    w, g, PR = moves.world(party()[:2])
    PR.ShowPartyPanel(); play(w, LEAD, 6)
    band = next(b for b in g.AllSetPartyPanel.bands.values() if b.id == "equipment")
    return w, [lambda: click(band.toggle)] * 2


def a_long_zone(moves):
    w, g, PR = moves.world(details_party()[:2], tall=True)
    PR.ShowDetailsPanel(w.guid("Borin Stonehand")); play(w, LEAD, 2)
    return w, [lambda: member(w, 1, map="The Northern Stranglethorn Vale Highlands")]


# name: (the file, the code as it is, the code broken, the movements that show it, what they must say)
MUTATIONS = {
    "a clip taken away: a dungeon band's tiles": (
        "DungeonPanel.lua", "b.box:SetClipsChildren(true)", "", dungeon_band, " over "),
    "a glide turned into a jump: a dungeon band's height": (
        "DungeonPanel.lua", 'Motion.To(f, key .. ":tiles", "h", open and b.full or 0, "layout", ApplyBoxH, b)',
        "ApplyBoxH(b, open and b.full or 0)", dungeon_band, " jumps "),
    "a clip taken away: the party panel's paper dolls": (
        "PartyPanel.lua", "d:SetClipsChildren(room < full)", "", equipment, "outside its window"),
    "a glide turned into a jump: the party panel's window": (
        "PartyPanel.lua", 'Motion.To(f, "window", "h", h, "layout", ApplyHeight)', "ApplyHeight(f, h)", equipment, " jumps "),
    "a glide turned into a jump: the details panel's window": (
        "TreePanel.lua", 'Motion.To(f, "window", "h", f.height, "layout", ApplyHeight)', "ApplyHeight(f, f.height)", a_long_zone, " jumps "),
}
HOME = harness.ADDON_DIR
use_luajit()


def faults(movements):
    w, acts = movements(Movements())
    return [f for act in acts for f in film(w, LEAD, act).faults()]


for movements in (dungeon_band, equipment, a_long_zone):
    found = faults(movements)
    check(not found, "every frame: AllSet as it is, %s: no fault" % movements.__name__, "\n".join(found[:5]))
for name, (file, whole, broken, movements, says) in MUTATIONS.items():
    source = open(os.path.join(HOME, file), encoding="utf-8").read()
    check(source.count(whole) == 1, "every frame: %s: its code is found once (else bring the mutation up to date)" % name)
    with tempfile.TemporaryDirectory() as tmp:
        for f in os.listdir(HOME):
            if f not in (".git", file):
                os.symlink(os.path.join(HOME, f), os.path.join(tmp, f))
        with open(os.path.join(tmp, file), "w", encoding="utf-8") as out:
            out.write(source.replace(whole, broken, 1))
        harness.ADDON_DIR = tmp
        harness._BYTECODE.clear()
        found = faults(movements)
        harness.ADDON_DIR = HOME
        harness._BYTECODE.clear()
    check(any(says in f for f in found), "every frame: %s: the check finds it" % name, "\n".join(found[:5]) or "no fault")
