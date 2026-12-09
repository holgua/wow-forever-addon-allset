"""The motion guards (Holger, 9 Dec 2026: "how do we make sure that future information/feature additions don't forget
about animation/motion"): a panel that moves draws every value through Motion.lua, and every row says how it moves.

Run alone: python tests/run_tests.py motion_guard   (the harness: tests/harness.py)

1. No direct sets (static, it reads the files): in a panel that moves (MOVING), a widget's text, colour, place, size,
   alpha or bar value is set only where it is made (BUILDERS, the file's own lines outside a function), in an Apply
   function (what Motion hands back, drawn), on a line that says why it snaps ("-- snap: <why>"), or in EXEMPT with its
   reason. Anything else would jump while the rest moves. A bar is painted with its owner and key (PR.PaintBar(...,
   f, key)), so it glides.
2. A kind for every row (PR.ROW_MOTION, DetailsPanel.lua): every row key the details panel's model draws, in every
   party these worlds make (each class with a reagent, a pet, special bags), has a kind of motion, and every kind is
   one Motion knows; no entry is left that no model draws.
3. Motion on equals motion off: party_panel.py runs one session twice and compares the panel widget by widget.
"""
import os
import re

from harness import *  # noqa: F401,F403

ROOT = ADDON_DIR                # the add-on as it ships (the packaged folder on a pull request)

# The panels that move (PR 3 of 4: the party panel; PR 4 adds the details panel)
MOVING = ["PartyPanel.lua", "Header.lua"]      # the header: the details panel's and every party column's
# What draws without Motion: a widget being made, once
BUILDERS = {"Text", "Cell", "TextCell", "BarCell", "Words", "Outline", "Slot", "Doll", "NewColumn", "OtherCell",
            "QuestLine", "do", "PR.NewHeader"}
# Sets that aren't a value changing, each with why
EXEMPT = {
    "TipEnter": "the game's tooltip, placed beside what it describes",
    "Lights": "the moved quest's gold light: its own 3 s light and 1 s fade, timed there",
    "PR.ShowPartyPanel": "where the window opens",
    "PR.PartyQuestTooltip": "the game's tooltip's lines",
    "PR.HeaderTooltip": "the game's tooltip's lines",
}
SETS = re.compile(r":(SetText|SetTextColor|SetValue|SetStatusBarColor|SetAlpha|SetPoint|SetSize|SetWidth|SetHeight)\(")
DEF = re.compile(r"^(?:local\s+)?function\s+([\w.:]+)\s*\(|^([\w.]+)\s*=\s*function\s*\(|"
                 r"^[\w.:]+\(\s*\"(\w+)\",\s*function\s*\(|^(do)\s*$")


def offences(lines):
    """Every direct set outside a builder, an Apply function, EXEMPT or a "-- snap:" line: (line number, function,
    the line)"""
    out, current = [], None
    for n, line in enumerate(lines, 1):
        code = line.split("--")[0]
        m = DEF.match(line)
        one = False
        if m:
            current = next(g for g in m.groups() if g)
            one = current != "do" and re.search(r"\bend\)?\s*$", code) is not None    # a function on one line
        elif re.match(r"^end\b", line):
            current = None
            continue
        owner = current
        if one:
            current = None
        if not SETS.search(code):
            continue
        if owner is None or owner in BUILDERS or owner.split(".")[-1].startswith("Apply") or owner in EXEMPT:
            continue
        if re.search(r"--\s*snap:\s*\S", line):
            continue
        out.append((n, owner, line.strip()))
    return out


for name in MOVING:
    path = os.path.join(ROOT, name)
    with open(path, encoding="utf-8") as fh:
        src = fh.read().split("\n")
    bad = offences(src)
    check(not bad, "motion guard: %s sets no text, colour, place, size, alpha or bar value outside Motion" % name,
          "\n".join("%s:%d in %s: %s" % (name, n, fn, l) for n, fn, l in bad[:10]))
    bars = [(n, l.strip()) for n, l in enumerate(src, 1) if "PR.PaintBar(" in l]
    plain = [(n, l) for n, l in bars if not re.search(r",\s*f,\s*\w+\)\s*$", l.split("--")[0].strip())]
    check((bars or name != "PartyPanel.lua") and not plain, "motion guard: %s paints every bar with its owner and key, so it glides (%d bars)"
          % (name, len(bars)), plain)
    snaps = [l for l in src if "-- snap:" in l]
    check(all(re.search(r"--\s*snap:\s*\w", l) for l in snaps), "motion guard: every snap in %s says why" % name)
sources = {}
for name in MOVING:
    with open(os.path.join(ROOT, name), encoding="utf-8") as fh:
        sources[name] = fh.read().split("\n")
for fn in EXEMPT:
    check(any(re.match(r"^(?:local\s+)?function\s+%s\s*\(" % re.escape(fn), l) for src in sources.values() for l in src),
          "motion guard: the exempt %s is still in a panel that moves (an exemption no code needs goes)" % fn)

# The guard bites: a value set in a drawing function, a snap without a reason, a set in an Apply function
bites = offences(["local function Draw(c, r)", "    c.text:SetText(r.text)", "    c:SetAlpha(0.3)  -- snap:",
                  "end", "local function ApplyX(c, x)", "    c:SetPoint(\"TOPLEFT\", x, 0)", "end",
                  "local function Draw2(c)", "    c:SetHeight(12)    -- snap: the hover's height", "end",
                  "local function Draw3(c) c:SetWidth(5) end"])
check([n for n, _, _ in bites] == [2, 3, 11],
      "motion guard: a text set in a drawing function, a snap without a reason and a set in a function on one line "
      "are caught; an Apply function and a snap that says why are not: %r" % bites)

# ---------------------------------------------------------------------------------------------------------------------
# 2. A kind for every row the details panel's model draws (PR.ROW_MOTION, PR.RowMotion)
# ---------------------------------------------------------------------------------------------------------------------
ROWS = """function()
    local out = {}
    for guid in PR.EachPlayer() do
        local m = PR.DetailsPanelModel(guid)
        for _, g in ipairs(m and m.groups or {}) do
            for _, e in ipairs(g.rows) do
                if e[1] ~= "" then
                    out[#out + 1] = { key = e[1], kind = PR.RowMotion(e[1], e[9]) or false,
                                      text = PR.TextMotion(e[1], e[9]) }
                end
            end
        end
    end
    return out
end"""


def reagent_party():
    p = party()
    p[1].update(cls="WARLOCK", level=24)
    p[2].update(cls="SHAMAN", level=30)
    p[3].update(addon=True, cls="HUNTER", level=20)
    p[4].update(online=True, cls="DRUID", level=22)
    return p


drawn, kinds = {}, {}
for make in (details_party, bag_party, pet_party, reagent_party):
    w = World(make())
    for n_ in w.clients:
        w.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
    w.check(LEAD); w.settle(); w.run(70)
    for r in w.clients[LEAD].eval(ROWS)().values():
        drawn[r.key] = r.kind
        kinds[r.kind] = r.text
known = set(w.g(LEAD).PR.Motion.KINDS.keys())
missing = sorted(k for k, v in drawn.items() if not v)
check(len(drawn) >= 15 and not missing,
      "motion kinds: every row the details panel's model draws has a kind of motion (%d rows)" % len(drawn), missing)
check(all(k in ("bar", "text", "perf", "snap") for k in kinds if k) and all(t in known for t in kinds.values()),
      "motion kinds: each is bar, text, perf or snap, and each text moves by a kind Motion knows: %r" % kinds)
table = dict(w.g(LEAD).PR.ROW_MOTION.items())
stale = sorted(k for k in table if k not in drawn)
check(not stale, "motion kinds: every key in PR.ROW_MOTION is a row some model draws (none left behind)", stale)
check(table.get("Framerate") == "perf" and table.get("Network") == "perf" and table.get("Bags") == "bar",
      "motion kinds: Framerate and Network move at most once every 2 s (perf), Bags is a bar")
