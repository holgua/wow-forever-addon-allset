"""The one hover component (Hover.lua, Holger, 13 Dec 2026: "Unify all hover overlays", look A): the builder against
descriptions built by hand (header, badge, gaps, sections, wraps, the scale last, the footer last, empty sections
dropped), the frame put back when it hides, and the waiting dots (they light up only while motion may move, and stop
when the hover hides). The details panel's hovers drawn with it: details_panel.py, readiness.py, consumables.py ...

Run alone: python tests/run_tests.py hover   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

w = World([dict(party()[0])])
lua = w.clients[LEAD]
g = lua.globals()
P = g.PR
H = P.HOVER

# DRAW(build): a description built by build(d) on a fresh hover titled "Title", drawn into AllSet's own tooltip and
# shown; returns per line { text, font (the name), right, rfont, colour }
lua.execute(r"""
OWNER = CreateFrame("Frame", nil, UIParent)
function DRAW(build, title, color)
    local T = PR.HoverTip()
    T:Hide()
    T:SetOwner(OWNER, "ANCHOR_RIGHT")
    local d = PR.HoverNew(title or "Title", color)
    build(d)
    PR.Hover(T, d)
    PR.HoverShow(T)
    local out = {}
    for i = 1, T:NumLines() do
        local L, R = _G["AllSetTooltipTextLeft" .. i], _G["AllSetTooltipTextRight" .. i]
        local r, gg, b = L:GetTextColor()
        out[i] = { text = L:GetText(), font = L:GetFontObject().name, right = R:IsShown() and R:GetText() or false,
                   rfont = R:GetFontObject().name, r = r, g = gg, b = b, alpha = R:GetAlpha() }
    end
    return out
end
""")


def draw(build_lua, title=None):
    """The lines of a hover built by the Lua body build_lua (d is the description)"""
    fn = lua.eval("function(d) " + build_lua + " end")
    t = g.DRAW(fn, title)
    return [dict(t[i]) for i in range(1, len(t) + 1)]


def shape(lines):
    """Each line as one word: title, gap6, gap8, scale, small (a part or the footer), or its text"""
    out = []
    for ln in lines:
        f = ln["font"]
        if f == "AllSetHoverGap6":
            out.append("gap6")
        elif f == "AllSetHoverGap8":
            out.append("gap8")
        elif f == "AllSetHoverScale":
            out.append("scale")
        else:
            text = ln["text"] + (("|" + ln["right"]) if ln["right"] else "")
            out.append(("small:" if f == "GameTooltipTextSmall" else "") + text.strip())
    return out


# The header: a title alone is the whole hover; a number goes on a badge of its grade's colour (the right half drawn
# invisibly, so the game makes room); a waiting word takes the number's place, muted, no badge
check_eq(shape(draw("")), ["Title"], "hover: a title alone is the whole hover (no gap, no footer)")
lines = draw('d:Number("30%", "bad")')
check_eq(shape(lines), ["Title|30%"], "hover: the number goes on the title's line, right")
check_eq(lines[0]["alpha"], 0, "hover: the number's own text is invisible, the badge draws it")
badge = tip_badge(g)
check(badge is not None and badge[0] == "30%", "hover: the badge carries the number", badge)
bad = tuple(round(x, 2) for x in lua_list(P.GRADE_TEXT.bad)[:3])
check_eq(badge and badge[1], bad, "hover: the badge has its grade's colour")
lines = draw('d:Wait("Checking...")')
check_eq(lines[0]["right"], "Checking...", "hover: a waiting word takes the number's place")
check(tip_badge(g) is None, "hover: no badge while waiting")
check_eq(lines[0]["alpha"], 1, "hover: the waiting word itself shows")

# Content: a gap of 6 after the header, gold headings, a gap of 6 before every heading but the first, rows not indented,
# a row's parts small and indented, a total apart after a gap
lines = draw('''d:Head("Required"):Row("Pawn", "Installed"):Row("Questie", "Missing", PR.GRADE_TEXT.bad)
    :Head("Others"):Row("Details", "Installed"):Row("Buff food", "Missing", nil, true)
    :Gap():Row("Total training cost", "1g")''')
check_eq(shape(lines), ["Title", "gap6", "Required", "Pawn|Installed", "Questie|Missing", "gap6", "Others",
                        "Details|Installed", "small:Buff food|Missing", "gap6", "Total training cost|1g"],
         "hover: header, gap, headings with a gap before each but the first, parts small, a total apart")
gold = [ln for ln in lines if ln["text"] in ("Required", "Others")]
check(all((round(ln["r"], 2), round(ln["g"], 2), round(ln["b"], 2)) == (1, 0.82, 0) for ln in gold),
      "hover: headings are gold")
part = [ln for ln in lines if "Buff food" in ln["text"]][0]
check(part["text"].startswith(H.INDENT) and part["rfont"] == "GameTooltipTextSmall",
      "hover: a part is indented and small on both sides", part)
check(lines[3]["text"] == "Pawn", "hover: rows are not indented under a heading", lines[3]["text"])

# Empty sections go; gaps are never first, last or twice
check_eq(shape(draw('d:Head("Fix these"):Head("Improve these"):Row("Bags", "2 free")')),
         ["Title", "gap6", "Improve these", "Bags|2 free"], "hover: a heading with nothing under it goes")
check_eq(shape(draw('d:Head("Fix these"):Gap():Head("Nothing")')), ["Title"],
         "hover: only empty sections and gaps: the title alone")
check_eq(shape(draw('d:Gap():Row("A", "1"):Gap():Gap():Row("B", "2"):Gap()')),
         ["Title", "gap6", "A|1", "gap6", "B|2"], "hover: gaps never first, last or twice")

# A long value goes on over the next lines, right-aligned, the key on the first only
check_eq(shape(draw('d:Row("Replace", { "Waist, Legs,", "Main Hand" })')),
         ["Title", "gap6", "Replace|Waist, Legs,", "|Main Hand"], "hover: a value list goes on, the key once")

# The scale is the content's last item, the footer the hover's last, after a gap of 8, small and grey, sentences joined
lines = draw('d:Row("Durability", "62%"):Foot("Click to open"):Foot("Shift for more."):Scale("durability", 62)')
check_eq(shape(lines), ["Title", "gap6", "Durability|62%", "gap6", "scale", "gap8",
                        "small:Click to open. Shift for more."],
         "hover: scale last in the content, footer last, its sentences end with a full stop")
foot = lines[-1]
check_eq((round(foot["r"], 2), round(foot["g"], 2), round(foot["b"], 2)), (0.66, 0.66, 0.66),
         "hover: the footer is secondary grey")
check_eq(tip_scale(g), ("durability", 62, ["Repair", "Worn", "Fine"]), "hover: the scale drawn with its words and mark")
check_eq(shape(draw('d:Scale("durability")')), ["Title", "gap6", "scale"], "hover: a scale alone follows the header's gap")
check_eq(shape(draw('d:Offline("Offline for 28 min"):Foot("Click to open")')),
         ["Title", "gap8", "small:Offline for 28 min: the last values AllSet heard. Click to open."],
         "hover: an offline player's footer starts with it")

# Lines: a name wraps, a detail is drawn after it (room kept), a waiting line is muted
lines = draw('d:Line("Eviscerate", nil, false, "Rank 3"):Waiting("Loading...")')
check(lines[2]["text"].startswith("Eviscerate ") , "hover: a detail keeps room after its name", lines[2]["text"])
f = P.HoverOverlay(g.SHOWN_TIP())
texts = [f.texts[i].text for i in range(1, f.tused + 1) if f.texts[i].shown]
check("Rank 3" in texts, "hover: the detail is drawn on the overlay", texts)
check_eq(round(lines[3]["r"], 2), 0.5, "hover: a waiting line is muted grey")

# Append mode (the game's item, unit and spell hovers): the game's lines are the header, AllSet's come after one gap
lua.execute(r"""
local T = GameTooltip
T:SetOwner(OWNER, "ANCHOR_RIGHT")
T:AddLine("Worn Shortsword")
local d = PR.HoverNew(); d.append = true
d:Row("Fit", "40%")
PR.Hover(T, d)
PR.HoverShow(T)
APPENDED = {}
for i = 1, T:NumLines() do APPENDED[i] = (T.lines[i]) .. "/" .. GameTooltipTextLeft1.GetFontObject().name end
""")
check_eq([g.APPENDED[i].split("/")[0] for i in range(1, len(g.APPENDED) + 1)], ["Worn Shortsword", " ", "Fit  40%"],
         "hover: appended after the game's lines and one gap")
check_eq(g.GameTooltip.fonts[2].name, "AllSetHoverGap6", "hover: the appended gap is 6")

# The game runs OnHide when a tooltip hides (the fake client only in the visual tests)
HIDE = "local T = PR.HoverTip(); T:Hide(); local fn = T:GetScript('OnHide'); if fn then fn(T) end"

# Put back when it hides: fonts, alphas, the overlay, the minimum width; on the game's tooltip too
draw('d:Number("80%", "good"):Row("Food", "4", nil, true):Foot("A rule"):Scale("durability", 40)')
T = g.SHOWN_TIP()
lua.execute(HIDE)
check(not any(T.fonts[i] for i in range(1, 10)) and not any(T.ralphas[i] for i in range(1, 10)),
      "hover: hidden, every line's font and alpha is put back")
check(not P.HoverOverlay(T).shown, "hover: hidden, the overlay goes")
lua.execute("GameTooltip:Hide(); PR.HoverRestore(GameTooltip)")
check(not g.GameTooltip.fonts[2], "hover: the game's tooltip gets its fonts back")
check(P.HoverFonts()[6].fontSize == 2 and P.HoverFonts()[8].fontSize == 4,
      "hover: a gap of 6 and of 8 between lines (the game adds 2 above and below)")

# The waiting dots: they light up one after another while the hover shows and motion may move; with motion off the
# word stands still (no timer at all); hidden, the timer stops and the word is put back
check_eq(P.HoverWaitText("Checking...", 0), "Checking...", "hover: waiting step 0 is the word as it is")
check("|cff" in P.HoverWaitText("Checking...", 2) and P.HoverWaitText("Checking...", 2).startswith("Checking"),
      "hover: a step lights one dot")
lines = draw('d:Row("Bags", "Checking...", PR.HOVER.MUTED)')
check(P.HoverWaitRuns(), "hover: a waiting word starts the dots' timer")
lua.execute(HIDE)
check(not P.HoverWaitRuns(), "hover: hidden, the dots' timer stops")
lua.execute('PR.SetSetting("motion", false)')
draw('d:Row("Bags", "Checking...", PR.HOVER.MUTED)')
check(not P.HoverWaitRuns(), "hover: with motion off the dots stand still (no timer)")
check_eq(g.SHOWN_TIP().doubles[3][2], "Checking...", "hover: with motion off the word reads as it is")
lua.execute('PR.SetSetting("motion", true)'); lua.execute(HIDE)

# Widths: 160 at least, 220 with a footer (the footer's sentences need the room); the scale's room is the text box's
lua.execute('local T = PR.HoverTip(); function T.SetMinimumWidth(self, v) self.minWidth = v end')
draw('d:Row("A", "1")')
check_eq(g.SHOWN_TIP().minWidth, H.MIN_W, "hover: at least 160 wide")
draw('d:Row("A", "1"):Foot("Click to open")')
check_eq(g.SHOWN_TIP().minWidth, H.FOOT_W, "hover: 220 wide with a footer")
lua.execute(HIDE)
check_eq(g.AllSetTooltip.minWidth, 0, "hover: hidden, the minimum width goes")


# At most 250 wide (step 2): a key and its value never wrap in a tooltip, so a value too long for the room right of its
# key goes on over the next lines, broken after a comma where it can, else between words; one that fits stays as given
lua.execute(HIDE)
ls = draw('d:Row("Equipment Fit", "Fill Finger 1, Finger 2, Back, Off Hand, Ranged, Trinket 1")')
vals = [ln.get("right") or "" for ln in ls if ln.get("right")]
keys = [ln.get("text") for ln in ls if ln.get("right")]
inner = H.MAX_W - 2 * H.PAD
width = lua.eval("function(k, v) return (#k + #v) * 5.5 end")
check(len(vals) >= 2 and keys[0] == "Equipment Fit" and all(k.strip() == "" for k in keys[1:])
      and all(v.endswith(",") for v in vals[:-1]) and " ".join(vals) == "Fill Finger 1, Finger 2, Back, Off Hand, Ranged, Trinket 1"
      and all(width("Equipment Fit", v) + 14 <= inner for v in vals),
      "hover: a long value goes on over the next lines, broken after commas, each within 250 %r" % vals)
ls = draw('d:Row("Pawn", "Installed")')
check([ln.get("right") for ln in ls if ln.get("right")] == ["Installed"], "hover: a value that fits stays on its line")
ls = draw('d:Row("Zone", "Thisisonewordthatneverbreaks")')
check([ln.get("right") for ln in ls if ln.get("right")] == ["Thisisonewordthatneverbreaks"],
      "hover: one long word stays whole (no text is ever cut)")
lua.execute(HIDE)

# The self test's shape check (AllSet-Tests/TooltipChecks.lua, Tests.HoverShapeFaults): a hover drawn by PR.Hover passes;
# lines written around it the old way are faults (no gap after the header, a heading with nothing under it, something
# after the scale, a footer that isn't last)
TS = w.tests(LEAD)
draw('d:Number("3/4", "warn"):Head("Required"):Row("Pawn", "Installed"):Scale("durability", 50):Foot("A rule")')
check_eq(lua_list(TS.HoverShapeFaults()), [], "hover shape: a hover drawn by PR.Hover has the one shape")
lua.execute(r"""
local T = PR.HoverTip(); T:Hide(); T:SetOwner(OWNER, "ANCHOR_RIGHT")
PR.Hover(T, PR.HoverNew("Old way"):Scale("durability", 50):Foot("A rule"))
T:AddLine("Required", 1, 0.82, 0)
T:Show()
""")
faults = lua_list(TS.HoverShapeFaults())
check(any("follows its scale" in f for f in faults) and any("footer isn't the last" in f for f in faults)
      and any("nothing under it" in f for f in faults),
      "hover shape: lines after the scale and the footer, a heading with nothing under it: faults %r" % faults)
lua.execute(HIDE)
lua.execute(r"""
local T = PR.HoverTip(); T:SetOwner(OWNER, "ANCHOR_RIGHT")
T:AddLine("Title", 1, 1, 1); T:AddLine("Required", 1, 0.82, 0); T:AddDoubleLine("Pawn", "Installed"); T:Show()
""")
faults = lua_list(TS.HoverShapeFaults())
check(any("no gap between the header" in f for f in faults), "hover shape: no gap after the header: a fault %r" % faults)
lua.execute(HIDE)
check(TS.HoverShapeFaults() is None, "hover shape: nothing to check while AllSet's own tooltip is hidden")
