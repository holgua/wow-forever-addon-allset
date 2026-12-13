"""The hover guard (Holger, 13 Dec 2026: "will this change result in a single, well-defined hover component, that will
and has to be reused for future hover overlays?"): Hover.lua is the only file that writes lines into a tooltip. Any
other file of AllSet that calls AddLine, AddDoubleLine or SetText on a tooltip fails, so a new hover can only be a
description drawn by PR.Hover (header, content, footer, look A).

Run alone: python tests/run_tests.py hover_guard   (the harness: tests/harness.py)

KNOWN: the hovers step 2 moves onto Hover.lua (refine/unified-hover/brief-2.md in the project files: the header's
overlays, the party panel's column header, quest numbers and filter, the badge's line, the minimap button, the
character button and tab, the talent window), each file with the calls it still has. The list only shrinks: a file
that no longer needs its entry fails until the entry goes, and a count that grows fails.
"""
import glob
import os
import re

from harness import *  # noqa: F401,F403

ROOT = ADDON_DIR

KNOWN = {
    "Badges.lua": 1, "CharacterButton.lua": 2, "CharacterTab.lua": 1, "Header.lua": 15, "Minimap.lua": 4,
    "PartyPanel.lua": 11, "TalentWindow.lua": 2,
}

# A line into a tooltip: AddLine or AddDoubleLine on anything (only tooltips have them), SetText on the game's tooltip
# or on a tooltip by its usual names (T, tip, tooltip, GameTooltip, AllSetTooltip)
WRITE = re.compile(r"[:.](AddLine|AddDoubleLine)\s*\(|\b(GameTooltip|AllSetTooltip|T|tip|tooltip|Tip|TT)\s*:\s*SetText\s*\(")


def calls(text):
    out = []
    for n, line in enumerate(text.splitlines(), 1):
        code = line.split("--", 1)[0]
        if WRITE.search(code):
            out.append(n)
    return out


found = {}
for path in sorted(glob.glob(os.path.join(ROOT, "*.lua"))):
    name = os.path.basename(path)
    if name == "Hover.lua":
        continue
    with open(path, encoding="utf-8") as f:
        lines = calls(f.read())
    if lines:
        found[name] = lines

new = {k: v for k, v in found.items() if k not in KNOWN}
check_eq(new, {}, "hover guard: only Hover.lua writes lines into a tooltip (every other hover is a PR.Hover description)")
for name, count in sorted(KNOWN.items()):
    n = len(found.get(name, []))
    check(n > 0, "hover guard: %s still writes into a tooltip (an entry no code needs goes)" % name, n)
    check(n <= count, "hover guard: %s writes no more lines into a tooltip than before (%d)" % (name, count), found.get(name))

# The guard bites: a hover written the old way is found
check(calls('    GameTooltip:AddLine("Bags", 1, 1, 1)') == [1] and calls("    T:SetText(name)") == [1]
      and calls('    fs:SetText("x")') == [] and calls("    -- T:AddLine()") == [],
      "hover guard: finds AddLine, AddDoubleLine and a tooltip's SetText, not a font string's or a comment")
with open(os.path.join(ROOT, "Hover.lua"), encoding="utf-8") as f:
    check(calls(f.read()), "hover guard: Hover.lua itself draws the lines")
