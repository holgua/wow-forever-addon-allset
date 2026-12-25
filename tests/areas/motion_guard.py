"""The motion guards (Holger, 9 Dec 2026: "how do we make sure that future information/feature additions don't forget
about animation/motion"): a panel that moves draws every value through Motion.lua, and every row says how it moves.

Run alone: python tests/run_tests.py motion_guard   (the harness: tests/harness.py)

1. No direct sets (static, it reads the files): in a panel that moves (MOVING: the party panel, and since PR 4 the
   details panel, TreePanel.lua and DetailsPanel.lua), a widget's text, colour, place, size, alpha or bar value is set
   only where it is made (its builders, the file's own lines outside a function, a window maker's own lines), in an
   Apply function (what Motion hands back, drawn), on a line that says why it snaps ("-- snap: <why>"), or in an
   exempt function with its reason. Anything else would jump while the rest moves. A bar is painted with its owner and key (PR.PaintBar(...,
   f, key)), so it glides.
2. A kind for every row (PR.ROW_MOTION, DetailsPanel.lua): every row key the details panel's model draws, in every
   party these worlds make (each class with a reagent, a pet, special bags), has a kind of motion, and every kind is
   one Motion knows; no entry is left that no model draws.
3. Motion on equals motion off: party_panel.py and details_window.py run one session twice and compare the panel
   widget by widget.
4. Every window that moves is looked at frame by frame: movements_party.py and movements_windows.py cover its file.
"""
import os
import re

from harness import *  # noqa: F401,F403

ROOT = ADDON_DIR                # the add-on as it ships (the packaged folder on a pull request)

# The panels that move (PR 3 of 4: the party panel; PR 4: the details panel, drawn by TreePanel.lua from the model
# DetailsPanel.lua builds), each with what draws without Motion: a widget being made, once (BUILDERS), and the sets that
# aren't a value changing, each with why (EXEMPT). A function inside a builder or an exempt one is judged as it is; a
# function inside a factory (FACTORIES: the window's own maker, which makes the window and holds the window's functions)
# is judged by its own name, and the factory's own lines are a builder's.
PARTY = {
    "builders": {"Cell", "InviteCell", "TextCell", "BarCell", "Words", "Outline", "Slot", "Doll", "NewColumn", "OtherCell", "WordCell", "FOLD.SectionCell", "BarIcon",
                 "QuestLine", "Funnel", "MenuItem", "MenuLine", "FOLD.Arrow", "FOLD.Rule", "FOLD.Lamp", "VIEW.Command",
                 "FOLD.Skel", "FOLD.SkelOf", "FOLD.LogLamp", "FOLD.Portrait",
                 "do"},
    "exempt": {
        "TipEnter": "the game's tooltip, placed beside what it describes",
        "Lights": "the moved quest's gold light: its own 3 s light and 1 s fade, timed there",
        "PR.ShowPartyPanel": "where the window opens",
    },
    "factories": set(),
}
TREE = {
    "builders": {"PR.NewBar", "Line", "Text", "NewPlate", "NewLine", "Bar", "KeyHover", "Round", "Cell", "Doll", "DressFrame",
                 "NewTab", "NewNotice", "do"},
    "exempt": {
        "PlaceAbove": "the game's tooltip, placed above the window or beside it (the header's hovers)",
        "TabEnter": "the game's tooltip's lines",
        "f.ShowFor": "where the window opens",
    },
    "factories": {"PR.NewTreePanel"},
}
DETAILS = {
    "builders": set(),
    "exempt": {
        "PR.ShowDetailsPanel": "where the window opens",
    },
    "factories": set(),
}
HEADER = {                     # header A (9 Dec 2026): the details panel's and every party column's
    "builders": {"PR.NewHeader"},
    "exempt": {"PR.HeaderTooltip": "the game's tooltip's lines", "WholeHeader": "the game's tooltip's lines"},
    "factories": set(),
}
QUEST = {                      # the quest panel (11 Dec 2026), beside the party panel
    "builders": {"SheetLine", "PlateBox", "Button", "NewWindow", "NewSheet", "NewPlate"},
    "exempt": {"Place": "where the window sits: beside the party panel, anchored to it",
               "H": "measures a text's height on a hidden font string of its own; draws nothing"},
    "factories": set(),
}
DUNGEON = {                    # the Dungeons tab (20 Dec 2026): the header, the bands that fold, the tiles
    "builders": {"MakeTile", "Bar", "Edge", "Rim", "Painting", "f.Fade", "Arrow", "Rule", "Lamp", "MakeBand"},
    "exempt": {"Layout": "where each dungeon's tile and lamp sit in their band: laid out once for the faction, never move",
               "PR.ShowDungeonPanel": "where the window opens"},
    "factories": set(),
}
DUNGEON_SIDE = {               # its side panel (23 Dec 2026): the dungeon's details, the chart, the bosses that open in place
    "builders": {"Block", "NewRow", "PartyRow", "NewHead", "ChartText", "ChartBar", "DropRow", "NewLine"},
    "exempt": {"Measure": "measures a text on a hidden font string of its own; draws nothing",
               "s.SetRoom": "the panel's height, by the screen's alone"},
    "factories": set(),
}
BOSS = {                       # the boss window (23 Dec 2026), beside the Dungeons tab
    "builders": {"SheetText", "DropRow"},
    "exempt": {},
    "factories": set(),
}
MOVING = {"BossPanel.lua": BOSS, "PartyPanel.lua": PARTY, "DungeonPanel.lua": DUNGEON, "DungeonDetails.lua": DUNGEON_SIDE,
          "TreePanel.lua": TREE, "DetailsPanel.lua": DETAILS, "Header.lua": HEADER,
          "QuestPanel.lua": QUEST}
SETS = re.compile(r":(SetText|SetTextColor|SetValue|SetStatusBarColor|SetAlpha|SetPoint|SetSize|SetWidth|SetHeight)\(")
DEF = re.compile(r"^(?:local\s+)?function\s+([\w.:]+)\s*\(|^([\w.]+)\s*=\s*function\s*\(|"
                 r"^[\w.:]+\(\s*\"(\w+)\",\s*function\s*\(|^(do)\s*$")


def offences(lines, rules=None):
    """Every direct set outside a builder, an Apply function, an exempt function or a "-- snap:" line: (line number,
    function, the line). A function is the innermost one defined on its own lines (by its indent, closed by the "end"
    at the same indent); "X = function(", a handler and a "do" block count only at the file's top level."""
    rules = rules or PARTY
    builders, exempt, factories = rules["builders"], rules["exempt"], rules["factories"]
    out, stack = [], []          # stack: (name, indent) of the functions the line is in
    for n, line in enumerate(lines, 1):
        code = line.split("--")[0]
        body = line.lstrip()
        indent = len(line) - len(body)
        m = DEF.match(body)
        one = None
        if m and (m.group(1) or indent == 0):            # inside a function, only "function X(" starts one
            name = next(g for g in m.groups() if g)
            if name != "do" and re.search(r"\bend\)?\s*$", code):
                one = name                                   # a function on one line
            else:
                stack.append((name, indent))
        elif re.match(r"^end\b", body) and stack and stack[-1][1] == indent:
            stack.pop()
            continue
        chain = [s[0] for s in stack] + ([one] if one else [])
        if not SETS.search(code):
            continue
        if not chain:
            continue
        own = chain[-1]
        judged = [c for c in chain if c not in factories]
        if own in factories:
            continue                                         # the window's maker's own lines: it makes the window
        if any(c in builders or c.split(".")[-1].startswith("Apply") or c in exempt for c in judged):
            continue
        if re.search(r"--\s*snap:\s*\S", line):
            continue
        out.append((n, own, line.strip()))
    return out


# 4. every window that moves has its movements looked at frame by frame (movements_party.py, movements_windows.py: COVERS;
#    their last check fails when nothing of a file they cover moved). DetailsPanel.lua only builds the model TreePanel.lua draws
looked_at = set()
for name in ("movements_party.py", "movements_windows.py"):
    with open(os.path.join(REPO, "tests", "areas", name), encoding="utf-8") as fh:
        looked_at.update(re.findall(r'"(\w+\.lua)"', re.search(r"^COVERS = \[(.*?)\]", fh.read(), re.M | re.S).group(1)))
moves_itself = []
for name in MOVING:
    with open(os.path.join(ROOT, name), encoding="utf-8") as fh:
        if re.search(r"\bM(?:otion)?\.(?:To|Text)\(|\bPR\.PaintBar\(", fh.read()):
            moves_itself.append(name)
check_eq([n for n in moves_itself if n not in looked_at], [],
         "motion guard: every window that moves has its movements in movements_party.py or movements_windows.py")

for name, rules in MOVING.items():
    path = os.path.join(ROOT, name)
    with open(path, encoding="utf-8") as fh:
        src = fh.read().split("\n")
    bad = offences(src, rules)
    check(not bad, "motion guard: %s sets no text, colour, place, size, alpha or bar value outside Motion" % name,
          "\n".join("%s:%d in %s: %s" % (name, n, fn, l) for n, fn, l in bad[:10]))
    bars = [(n, l.strip()) for n, l in enumerate(src, 1) if "PR.PaintBar(" in l and not l.lstrip().startswith("function")]
    plain = [(n, l) for n, l in bars if not re.search(r",\s*f,\s*\w+(,\s*[\w.\[\]]+)?\)\s*$", l.split("--")[0].strip())]
    check((bars or name != "PartyPanel.lua") and not plain, "motion guard: %s paints every bar with its owner and key, so it glides (%d bars)"
          % (name, len(bars)), plain)
    snaps = [l for l in src if "-- snap:" in l]
    check(all(re.search(r"--\s*snap:\s*\w", l) for l in snaps), "motion guard: every snap in %s says why" % name)
    for fn in rules["exempt"]:
        check(any(re.match(r"^\s*(?:local\s+)?function\s+%s\s*\(" % re.escape(fn), l) for l in src),
              "motion guard: the exempt %s is still in %s (an exemption no code needs goes)" % (fn, name))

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
    -- the quest panel's (QuestPanel.lua): the kinds its lines move by
    for _, key in ipairs(PR.QUEST_PANEL_ROWS) do
        out[#out + 1] = { key = key, kind = PR.RowMotion(key) or false, text = PR.TextMotion(key) }
    end
    -- the party panel's folded rows (PartyPanel.lua): a lamp, a quest number
    for _, key in ipairs(PR.PARTY_FOLD_ROWS) do
        out[#out + 1] = { key = key, kind = PR.RowMotion(key) or false, text = PR.TextMotion(key) }
    end
    return out
end"""


def reagent_party():
    p = party()
    p[0].update(cls="ROGUE", level=20)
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
