"""The pointer's light (Mouse.lua, Holger, 15 Dec 2026, project files refine/hover-light/brief.md, mockup variant A):
as in the game, what a click acts on lights while the pointer is on it and goes dark when it leaves; what only has a
tooltip never lights; nothing lights where a click does nothing now (the open side tab, a row with nothing to open, a
row whose window is open); a quest line lights in its own difficulty colour; what is held drops 1 px right and down and
comes back on release. The sweep over every listed frame of the party panel checks the rule; the cases below check each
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
only = col.src["Durability"]
only.sc.OnEnter(only)
check(g.TIP_SHOWN() and P.MouseLight(only) is None and g.rawget(only, "allsetLight") is None,
      "party: Durability, with only a tooltip, shows it and stays dark")
only.sc.OnMouseDown(only, "LeftButton")
check(g.rawget(only, "allsetPressed") is None, "party: and doesn't drop when pressed")
only.sc.OnMouseUp(only, "LeftButton")
only.sc.OnLeave(only)
# The light itself, the press and the bag window's part in it, on the Bags bar
cell = col.bags
bar = cell.bar
cell.sc.OnEnter(cell)
light = g.rawget(cell, "allsetLight")
check(light.left.blend == "ADD" and light.mid.blend == "ADD" and round(light.mid.va, 2) == 0.16
      and light.left.gradient[1] == "HORIZONTAL" and light.left.gradient[2].a == 0 and light.right.gradient[3].a == 0,
      "party: the list light is a soft warm bar, added on top, that fades at both ends")
check(light.level > max(g.rawget(bar, "level") or 0, g.rawget(cell, "level") or 0),
      "party: the light is drawn over the bar, so its colours stay true")
tx, ty = off(bar.text)
cell.sc.OnMouseDown(cell, "LeftButton")
check(off(bar.text) == (tx + 1, ty - 1), "party: held, the bar's number drops 1 px right and down")
cell.sc.OnMouseUp(cell, "LeftButton")
w.run(1)
check(off(bar.text) == (tx, ty), "party: released, it is back in place")
check(P.MouseLight(cell) is None, "party: the click opened the bag window: the bar is selected, its light goes out")
cell.sc.OnLeave(cell)
cell.sc.OnEnter(cell)
check(P.MouseLight(cell) is None, "party: a bar whose window is open doesn't light")
cell.sc.OnLeave(cell)
cell.sc.OnMouseUp(cell, "LeftButton")          # the click again closes the bag window
w.run(1)
cell.sc.OnEnter(cell)
check(P.MouseLight(cell) == "list", "party: its window closed, it lights again")
cell.sc.OnLeave(cell)
check(P.MouseLight(cell) is None, "party: dark again when the pointer leaves")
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
