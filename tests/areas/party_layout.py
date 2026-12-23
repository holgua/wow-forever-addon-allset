"""The party panel's geometry (PartyLayout.lua): every party size, every mix of players

Run alone: python tests/run_tests.py party_layout   (the harness: tests/harness.py)
"""
import itertools
from harness import *  # noqa: F401,F403

# unit (Holger, 23 Dec 2026, refine/remove-focus-mode/brief.md: one width per party size): PR.PartyLayout from each
# player's state to each column's width and its doll's slots
wl = World([dict(party()[0], required=None)])
cl = wl.clients[LEAD]
P = cl.globals().PR
L = P.PartyLayoutSizes
LAYOUT = cl.eval("""function(...)
    local cols = {}
    for i, c in ipairs(PR.PartyLayout({ ... })) do cols[i] = { c.w, c.slot, c.box, c.skeleton } end
    return cols
end""")


def layout(*states):
    return [tuple(c.values()) for c in LAYOUT(*states).values()]


WIDTH = {1: (284, 37, 269), 2: (284, 37, 269), 3: (284, 37, 269), 4: (219, 28, 204), 5: (175, 22, 160)}
NARROW = (115, 14, 100, True)
for n, size in WIDTH.items():
    cols = layout(*["installed"] * n)
    check(cols == [size + (False,)] * n, "party layout: %d players: every column %d wide, slots %d %r" % (n, *size[:2], cols))
# every mix of installed, checking, offline and no AllSet: a player without values narrow with a skeleton, the others the
# party size's width (a narrow column is still a seat), whatever the order
STATES = ("installed", "checking", "offline", "missing")
wrong = [(mix, layout(*mix)) for n in WIDTH for mix in itertools.product(STATES, repeat=n)
         if layout(*mix) != [NARROW if s in ("offline", "missing") else WIDTH[n] + (False,) for s in mix]]
check(not wrong, "party layout: every mix of 1 to 5 players: offline and no AllSet 115 with a skeleton, the others their "
      "party size's width %r" % wrong[:2])
check(layout("installed", "installed", "leaving") == [WIDTH[3] + (False,)] * 3,
      "party layout: a column that leaves is still a seat until it is gone")
third, half, thirds, halves = L.Parts(269)
check(third == 86 and half == 130 and list(thirds.values()) == [0, 91, 182] and list(halves.values()) == [0, 138],
      "party layout: a box's thirds 5 apart and halves 8 apart (269: thirds 86, halves 130)")
check(max(sum(c[0] for c in layout(*["installed"] * n)) for n in WIDTH) == 4 * 219,
      "party layout: never wider than four columns of 219")
check(len(layout(*["installed"] * 6)) == 5 and layout(*["installed"] * 6)[0][1] == 22,
      "party layout: more than five players, five columns")
