"""The party panel's geometry (PartyLayout.lua): every party size, every mix of seats, every focus

Run alone: python tests/run_tests.py party_layout   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

# unit (Holger, 20 Dec 2026, refine/single-player-panel/task.md): PR.PartyLayout from the seats and the focus to each
# column's width, its doll's slots and whether it shows the 3D figure
wl = World([dict(party()[0], required=None)])
cl = wl.clients[LEAD]
P = cl.globals().PR
L = P.PartyLayoutSizes
LAYOUT = cl.eval("""function(states, focus)
    local seats = {}
    for i, s in ipairs(states) do seats[i] = { guid = "Player-1-" .. i, me = i == 1, state = s } end
    local out = PR.PartyLayout(seats, focus)
    local cols = {}
    for i, c in ipairs(out.cols) do cols[i] = { c.w, c.slot, c.box, c.lamp, c.figure, c.offline } end
    return cols, out.focus, out.gone, out.w
end""")


def layout(states, focus):
    cols, at, gone, w = LAYOUT(cl.eval("{%s}" % ",".join('"%s"' % s for s in states)), focus)
    return [tuple(c.values()) for c in cols.values()], at, bool(gone), w


FULL = {1: 37, 2: 31, 3: 27, 4: 24, 5: 22}
# the sizes: box 160 x slot / 22, the column 15 wider; thirds and halves inside the box
for n, slot in FULL.items():
    box = round(160 * slot / 22)
    cols, at, gone, w = layout(["installed"] * n, "none")
    check(cols == [(box + 15, slot, box, False, True, False)] * n and at is None and not gone and w == n * (box + 15),
          "party layout: %d players, no focus: every column %d wide, slots %d, the 3D figure %r" % (n, box + 15, slot, cols))
third, half, thirds, halves = L.Parts(269)
check(third == 86 and half == 130 and list(thirds.values()) == [0, 91, 182] and list(halves.values()) == [0, 138],
      "party layout: a box's thirds 5 apart and halves 8 apart (269: thirds 86, halves 130)")
# alone: one column of 37 slots, 284 wide, whatever the focus; a focus on another player is gone
for f in ("me", "none"):
    cols, at, gone, _ = layout(["installed"], f)
    check(cols == [(284, 37, 269, False, True, False)] and at is None and not gone,
          "party layout: alone (focus %s): one column 284 wide, slots 37 %r" % (f, cols))
cols, at, gone, _ = layout(["installed"], "Player-9-9")
check(gone and cols[0][0] == 284, "party layout: alone, the focused player left the group: the focus is gone")
# focus in a group: the focused column 284 (slots 37), every other squeezed: 115, slots 14, lamps, the crest
for n in range(2, 6):
    for who, focus in ((1, "me"), (n, "Player-1-%d" % n)):
        cols, at, gone, w = layout(["installed"] * n, focus)
        want = [(284, 37, 269, False, True, False) if i == who else (115, 14, 100, True, False, False) for i in range(1, n + 1)]
        check(cols == want and at == who and not gone and w == 284 + 115 * (n - 1),
              "party layout: %d players, column %d in focus: 284 and the others 115 %r" % (n, who, cols))
# the window never wider than today's five columns (5 x 175)
widths = [layout(["installed"] * n, f)[3] for n in range(1, 6) for f in ("me", "none", "Player-1-2")]
check(max(widths) <= 5 * 175, "party layout: never wider than five columns of 175 (%d)" % max(widths))
# offline: squeezed at once, no 3D figure, still a seat; can't take the focus (gone); no AllSet can't either
cols, at, gone, _ = layout(["installed", "installed", "offline"], "none")
check(cols[2] == (115, 14, 100, True, False, True) and cols[0][1] == 27,
      "party layout: an offline player's column 115, no figure, and still a seat (the others' slots 27) %r" % cols)
cols, at, gone, _ = layout(["installed", "offline", "missing"], "Player-1-2")
check(at is None and gone and cols[0][0] == 211 and cols[2][0] == 211 and cols[1][0] == 115,
      "party layout: a focused player who went offline is gone, every column its party size %r" % cols)
cols, at, gone, _ = layout(["installed", "installed", "missing"], "Player-1-3")
check(at is None and gone, "party layout: a player without AllSet can't be in focus: gone")
cols, at, gone, _ = layout(["installed", "installed", "installed"], "Player-7-7")
check(at is None and gone and all(c[1] == 27 for c in cols),
      "party layout: a focused player who left the group is gone")
cols, at, gone, _ = layout(["offline", "installed"], "me")
check(at is None and not gone and cols[0][0] == 115 and cols[1][1] == 31,
      "party layout: you offline (never in focus) stays focus me, not gone %r" % cols)
# a focused column beside an offline one: the offline one squeezed, no figure
cols, at, gone, _ = layout(["installed", "installed", "offline", "checking", "missing"], "Player-1-2")
check(at == 2 and [c[0] for c in cols] == [115, 284, 115, 115, 115] and cols[2][4] is False and cols[2][5] is True,
      "party layout: focus beside an offline player: 284, the rest 115, the offline one without figure %r" % cols)
# more than five seats: only the first five count
cols, at, gone, w = layout(["installed"] * 6, "none")
check(len(cols) == 5 and cols[0][1] == 22, "party layout: more than five players, five columns")
