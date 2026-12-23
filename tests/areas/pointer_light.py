"""The pointer's light (Mouse.lua, Holger, 15 Dec 2026, project files refine/hover-light/brief.md, mockup variant A):
as in the game, what a click acts on lights while the pointer is on it and goes dark when it leaves; what only has a
tooltip never lights; nothing lights where a click does nothing now (the open side tab, a row with nothing to open, a
row whose window is open); a quest line lights in its own difficulty colour; what is held drops 1 px right and down and
comes back on release. The sweep over every listed frame of both panels checks the rule; the cases below check each
kind of light.

Run alone: python tests/run_tests.py pointer_light   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

p = party()
p[0]["quests"] = [(135, 18, False), (153, 18, True)]
p[1]["quests"] = [(135, 18, False)]
p[2]["quests"] = [(153, 18, True), (135, 18, False)]
w = World(p)
for n_ in w.clients:
    w.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
w.check(LEAD)
w.settle()
w.run(70)
lua = w.clients[LEAD]
g = w.g(LEAD)
P = g.PR

# The rule, on every frame of a window that takes the mouse: entered, it lights exactly when its click gets AllSet's
# light and does something now; left, it is dark again. Returns the faults, how many lit and how many stayed dark.
SWEEP = lua.eval("""function(root)
    local out, lit, dark = {}, 0, 0
    local function Walk(o)
        if not (o and o:IsVisible()) then return end
        local spec = PR.mouseListed[o]
        if spec and spec.enter and o:IsMouseEnabled() then
            local want = PR.MouseLights(o) and not (spec.clickable and not spec.clickable(o))
                         and not ((spec.does == "toggle" or spec.does == "select") and spec.state and spec.state(o))
            o:GetScript("OnEnter")(o)
            local got = PR.MouseLight(o) ~= nil
            if got ~= (want and true or false) then
                out[#out + 1] = ((spec.name and spec.name(o)) or "?") .. (want and ": dark" or ": lit")
            end
            if got then lit = lit + 1 else dark = dark + 1 end
            local leave = o:GetScript("OnLeave")
            if leave then leave(o) end
            if PR.MouseLight(o) then out[#out + 1] = ((spec.name and spec.name(o)) or "?") .. ": lit after leaving" end
            PR.HideTips()
        end
        for _, c in ipairs(o.frames or {}) do Walk(c) end
    end
    Walk(root)
    return out, lit, dark
end""")


def off(o):
    """A region's offset from its point, also when it was set as SetPoint(point, x, y)"""
    if isinstance(o.rel, (int, float)):
        return o.rel, o.relPoint
    return o.x, o.y


def sweep(root):
    faults, lit, dark = SWEEP(root)
    return list(faults.values()), lit, dark


# ---------------------------------------------------------------------------------------------------------------------
# The details panel: the Bags rows and Unspent talent points light, the rows with a tooltip only and the open tab don't
# ---------------------------------------------------------------------------------------------------------------------
P.ShowDetailsPanel(w.guid(LEAD))
w.run(2)
DF = g.AllSetDetailsPanel
faults, lit, dark = sweep(DF)
check(not faults and lit > 0 and dark > 0,
      "details: every clickable lights under the pointer, nothing else does (%d lit, %d dark): %r" % (lit, dark, faults))

clickable_rows = lua.eval("""function()
    local out = {}
    for _, list in pairs(AllSetDetailsPanel.lineLists) do
        for _, l in pairs(list.items) do
            local h = l.keyHover
            if h and h:IsVisible() and PR.mouseListed[h].clickable(h) then out[#out + 1] = l end
        end
    end
    return out end""")
rows = list(clickable_rows().values())
check(len(rows) >= 2, "details: the Bags rows and Unspent talent points take a click: %d rows" % len(rows))
bag_row = next((l for l in rows if l.bar is not None and l.bar.shown), None)
check(bag_row is not None, "details: a Bags row with its bar")
if bag_row is not None:
    bar, kh = bag_row.bar, bag_row.keyHover
    bar.sc.OnEnter(bar)
    light = g.rawget(kh, "allsetLight")
    check(P.MouseLight(bar) == "list" and light is not None and g.rawequal(light.parent, kh)
          and light.left.blend == "ADD" and light.mid.blend == "ADD",
          "details: the pointer on a Bags bar lights the whole row (its key, gap and bar), added on top")
    check(light is not None and round(light.mid.va, 2) == 0.16 and light.left.gradient[1] == "HORIZONTAL"
          and light.left.gradient[2].a == 0 and light.right.gradient[3].a == 0,
          "details: the list light is a soft warm bar that fades at both ends")
    check(light is not None and light.level > max(g.rawget(bar, "level") or 0, g.rawget(kh, "level") or 0),
          "details: the light is drawn over the bar, so its colours stay true")
    # the press: the key and the bar's number drop 1 px right and down, and come back
    kx, ky = bag_row.key.x, bag_row.key.y
    tx, ty = bar.text.x, bar.text.y
    bar.sc.OnMouseDown(bar, "LeftButton")
    check((bag_row.key.x, bag_row.key.y) == (kx + 1, ky - 1) and (bar.text.x, bar.text.y) == (tx + 1, ty - 1),
          "details: held, the row's key and the bar's number drop 1 px right and down")
    bar.sc.OnMouseUp(bar, "LeftButton")
    w.run(1)
    check((bag_row.key.x, bag_row.key.y) == (kx, ky) and (bar.text.x, bar.text.y) == (tx, ty),
          "details: released, they are back in place")
    check(P.MouseLight(bar) is None,
          "details: the click opened the bag window: the row is selected, its light goes out")
    bar.sc.OnLeave(bar)
    bar.sc.OnEnter(bar)
    check(P.MouseLight(bar) is None, "details: a row whose window is open doesn't light")
    bar.sc.OnLeave(bar)
    bar.sc.OnMouseUp(bar, "LeftButton")          # the click again closes the bag window
    w.run(1)
    bar.sc.OnEnter(bar)
    check(P.MouseLight(bar) == "list", "details: its window closed, it lights again")
    bar.sc.OnLeave(bar)
    check(P.MouseLight(bar) is None, "details: dark again when the pointer leaves")

dark_row = lua.eval("""function()
    for _, list in pairs(AllSetDetailsPanel.lineLists) do
        for _, l in pairs(list.items) do
            local h = l.keyHover
            if h and h:IsVisible() and not PR.mouseListed[h].clickable(h) and h.tip ~= nil then return h end
        end
    end end""")()
check(dark_row is not None, "details: a row with only a tooltip")
if dark_row is not None:
    dark_row.sc.OnEnter(dark_row)
    check(g.TIP_SHOWN() and P.MouseLight(dark_row) is None and g.rawget(dark_row, "allsetLight") is None,
          "details: a row with only a tooltip shows it and stays dark")
    dark_row.sc.OnMouseDown(dark_row, "LeftButton")
    check(g.rawget(dark_row, "allsetPressed") is None, "details: and doesn't drop when pressed")
    dark_row.sc.OnMouseUp(dark_row, "LeftButton")
    dark_row.sc.OnLeave(dark_row)

tabs = [t for t in DF.tabs.values() if t.shown]
open_tab = next(t for t in tabs if t.guid == DF.guid)
other = next(t for t in tabs if t.guid != DF.guid)
open_tab.sc.OnEnter(open_tab)
check(P.MouseLight(open_tab) is None, "details: the open player's side tab doesn't light")
open_tab.sc.OnLeave(open_tab)
other.sc.OnEnter(other)
glow = g.rawget(other, "allsetLight")
check(P.MouseLight(other) == "tab" and glow is not None,
      "details: another player's side tab lights with the game's tab glow")
cx, cy = off(other.crest)
other.sc.OnMouseDown(other, "LeftButton")
check(off(other.crest) == (cx + 1, cy - 1), "details: a held side tab's crest drops 1 px")
other.sc.OnMouseUp(other, "LeftButton")
other.sc.OnClick(other, "LeftButton")
w.run(1)
check(off(other.crest) == (cx, cy) and DF.guid == other.guid and P.MouseLight(other) is None,
      "details: clicked, its player shows, the crest is back and the tab, open now, goes dark")
other.sc.OnLeave(other)
P.HideDetailsPanel()
w.run(1)

# ---------------------------------------------------------------------------------------------------------------------
# The party panel: Unspent talent points and the Bags bar light (not Spells to learn beside them), the quest lines in
# their difficulty colour; the quest filter's funnel glows; the fold names, the View button and the menus keep
# their own
# ---------------------------------------------------------------------------------------------------------------------
P.ShowPartyPanel()
w.run(2)
pf = g.AllSetPartyPanel
faults, lit, dark = sweep(pf)
check(not faults and lit > 0 and dark > 0,
      "party: every clickable lights under the pointer, nothing else does (%d lit, %d dark): %r" % (lit, dark, faults))
col = pf.columns[1]
for cell, name in ((col.unspent, "Unspent talent points"), (col.bags, "the Bags bar")):
    cell.sc.OnEnter(cell)
    check(P.MouseLight(cell) == "list" and g.rawequal(g.rawget(cell, "allsetLight").parent, cell),
          "party: %s lights its own cell" % name)
    cell.sc.OnLeave(cell)
col.spells.sc.OnEnter(col.spells)
check(P.MouseLight(col.spells) is None, "party: Spells to learn beside it, only a tooltip, stays dark")
col.spells.sc.OnLeave(col.spells)
check(not P.MouseLights(pf.view) and P.mouseListed[pf.view].light == "own"
      and all(P.mouseListed[b.toggle].light == "own" for b in pf.bands.values() if g.rawget(b, "toggle"))
      and [i for i in pf.bands if g.rawget(pf.bands[i], "part")]
      and all(P.mouseListed[b.part].light == "own" for b in pf.bands.values() if g.rawget(b, "part")),
      "party: the View button, the fold names and the quest sections' names keep their own lights")

line = None
for q_ in col.lines["ready"].values():
    if q_.shown and q_.quest == 153:
        line = q_
check(line is not None, "party: the leader's quest 153 drawn")
if line is not None:
    line.sc.OnEnter(line)
    ql = g.rawget(line, "allsetLight")
    r, g_, b = (round(x, 2) for x in line.text.GetTextColor(line.text)[:3])
    check(P.MouseLight(line) == "line" and ql is not None
          and (round(ql.bar.vr, 2), round(ql.bar.vg, 2), round(ql.bar.vb, 2), ql.bar.va) == (r, g_, b, 0.3)
          and ql.bar.blend == "ADD",
          "party: a quest line lights in its own difficulty colour at 30%%: %r" % ((r, g_, b),))
    check(line.pointLight.shown, "party: and today's gold pointing light still lights the quest")
    tx, ty = line.text.x, line.text.y
    line.sc.OnMouseDown(line, "LeftButton")
    check((line.text.x, line.text.y) == (tx + 1, ty - 1), "party: a held quest line's name drops 1 px right and down")
    line.sc.OnMouseUp(line, "LeftButton")
    w.run(1)
    check((line.text.x, line.text.y) == (tx, ty) and P.MouseLight(line) == "line",
          "party: released, the name is back; the quest panel open, the line still lights (a click closes it)")
    line.sc.OnLeave(line)
    check(P.MouseLight(line) is None, "party: dark when the pointer leaves")
    P.ToggleQuestPanel(153)
    w.run(1)

fn = pf.filter
fn.sc.OnEnter(fn)
check(P.MouseLight(fn) == "glow", "party: the quest filter's funnel glows under the pointer")
fn.sc.OnLeave(fn)
