"""The old details panel's own window (one player, TreePanel.lua's window): what only it draws, its side tabs, title
bar, slot frames, columns, where its tooltips go. No player can open it any more (22 and 23 Dec 2026: the minimap button
and the character window's tab open the AllSet window); this file goes with it, and nothing else tests it.

Run alone: python tests/run_tests.py details_window   (the harness: tests/harness.py)
"""
import contextlib

from harness import *  # noqa: F401,F403

OLD = "AllSetDetailsPanel"
GREEN = (0.38, 0.56, 0.22)
NEUTRAL = (0.353, 0.333, 0.306)     # a bar with no grade: warm grey (15 Dec 2026)


def shown_panel(w, viewer):
    """The old window as drawn, what moves at its target: {title, rows, bars, doll with its slots' places, ...}"""
    g = w.g(viewer)
    g.NOW = w.now
    g.PR.RefreshDetailsPanel()
    g.PR.Motion.Settle(g.AllSetDetailsPanel)
    d = g.DEBUG_PANEL(OLD)
    if d is None:
        return None
    rgb = lambda c: tuple(round(x, 2) for x in c.values()) if c else None
    f = g.AllSetDetailsPanel
    doll = {}
    for c in (d.doll.values() if d.doll else ()):
        doll[c.slot] = {"x": c.x, "y": c.y, "icon": c.icon, "text": c.text, "dimmed": bool(c.dimmed),
                        "border": rgb(c.border), "frame": [tuple(x.values()) for x in c.frame.values()],
                        "textColor": rgb(c.textColor), "dashed": bool(c.dashed),
                        "bar": round(c.bar, 2) if c.bar is not False else None, "barColor": rgb(c.barColor),
                        "barAt": list(c.barAt.values()) if c.barAt else None,
                        "dark": [list(x.values()) if hasattr(x, "values") else x for x in c.dark.values()] if c.dark else None,
                        "fillW": c.fillW, "hammer": rgb(c.hammer)}
    return {"title": d.title, "name": d.name, "groups": list(d.groups.values()), "rows": dict(d.rows.items()),
            "bars": {k: (v.value, v.max, (v.r, v.g, v.b)) for k, v in d.bars.items()},
            "tails": {k: v.tail for k, v in d.bars.items() if v.tail is not None},
            "empties": {k: tuple(v.empty.values()) for k, v in d.bars.items() if v.empty},
            "tracks": {k: tuple(v.track.values()) for k, v in d.bars.items() if v.track},
            "textColors": {k: tuple(v.values()) for k, v in d.textColors.items()},
            "doll": doll, "notice": dict(d.notice.items()) if d.notice else None, "sub1": f.sub1.text,
            "sub2": f.sub2.text if f.sub2.shown else "", "sub3": f.sub3.text if f.sub3.shown else "",
            "titleColor": (f.title.r, f.title.g, f.title.b), "level": f.head.Drawn().level, "head": head_drawn(f.head)}


def open_panel(w, viewer, guid):
    """The old window on this player, as drawn (shown_panel)"""
    g = w.g(viewer)
    g.NOW = w.now
    g.TICK()
    g.PR.ShowDetailsPanel(guid)
    return shown_panel(w, viewer)


def panel_hover(w, viewer, row, index):
    """The hover's lines and colours with the mouse on the old window's row block (1, 2, ...) or key (0); None: none"""
    t = w.g(viewer).DEBUG_HOVER(row, index, OLD)
    if t is None:
        return None
    return list(t.lines.values()), [tuple(round(x, 2) for x in c.values()) for c in t.colors.values()]


def own_panel(w, who):
    """The old window on yourself, where the minimap button used to open it, as drawn (shown_panel)"""
    g = w.g(who)
    g.NOW = w.now
    g.PR.ShowOwnDetailsPanel(g.PR.MinimapButton(), True)
    return shown_panel(w, who)


def logged_in(w, *names):
    """The members named (every member when none is) log in, and the world goes on for 4 seconds"""
    for n_ in names or w.clients:
        w.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
    w.run(4)
    return w


# ---------------------------------------------------------------------------
# The window, its header, its slot frames (the paper doll's as the game's character window has them)
# ---------------------------------------------------------------------------
w47 = logged_in(World(details_party()), LEAD, "Borin Stonehand")
w47.check(LEAD)
g47 = w47.g(LEAD)
o = own_panel(w47, LEAD)
dp = shown_panel(w47, LEAD)
check(o is not None and dp is not None, "details: the minimap button opens your details panel")
# The header of the game's character windows (Holger, 3 Dec 2026): the name in gold; header A (9 Dec 2026): the level
# on the portrait's rim, the class in its class colour with the readiness phrase, the location below; no Player category
check(dp["title"] == LEAD and dp["name"] == LEAD and dp["titleColor"] == (1, 0.82, 0),
      "details: the name alone in gold: %r" % dp["title"])
check(dp["level"] == "21" and dp["sub1"] == "|c%s%s|r" % (g47.RAID_CLASS_COLORS["PALADIN"].colorStr, "Paladin")
      and dp["sub2"] == "Westfall" and dp["sub3"] == "|cffff4d4dReady-adjacent|r",
      "details: \"Level 21 Paladin\" (the level in gold, the class in its colour), the location, the readiness phrase "
      "in its colour (a rule fails here: red): %r %r %r" % (dp["sub1"], dp["sub2"], dp["sub3"]))
check(w47.clients[LEAD].eval("rawget(AllSetDetailsPanel, 'stripe') == nil") and w47.clients[LEAD].eval("rawget(AllSetDetailsPanel, 'brand') == nil"),
      "details: no class stripe, no AllSet tag in the corner (Holger, 3 Dec 2026)")
check(g47.AllSetDetailsPanel.portrait.portraitUnit == "player", "details: the portrait: the player's face")
GREEN, YELLOW, RED = (0.38, 0.56, 0.22), (0.68, 0.54, 0.15), (0.6, 0.17, 0.14)
NEUTRAL = (0.353, 0.333, 0.306)  # warm grey #5a554e (Holger, 15 Dec 2026, calm-party-rows round 13; blue-tinted gun metal #66737f from 8 Dec 2026, light gun metal #8a99a4, gun metal, then 45% grey before)
GREEN_TEXT, RED_TEXT = (0.25, 0.9, 0.25), (1, 0.3, 0.3)
doll = dp["doll"]
PARTS = "Interface\\CharacterFrame\\Char-Paperdoll-Parts"
# Forever draws its own slot frames (bronze, gold studs; Holger's screenshot, 3 Dec 2026): each slot gets the frame the
# game's own slot button has behind it, texture or atlas, part, size and place, the main hand's cap on its frame
for frames_ in (True, "outside"):
    wsf = World([dict(name=SOLO, cls="MAGE", addon=True, level=20, slot_frames=frames_)])
    own_panel(wsf, SOLO)
    dsf = shown_panel(wsf, SOLO)["doll"]
    FF = "Interface\\FakeForever\\SlotFrame"
    own = (FF, 45, 45, "CENTER", 0, 0, 0.25, 0, 1)
    if frames_ is True:
        check(all(dsf[s]["frame"] == [own] for s in range(1, 20) if s != 16)
              and dsf[16]["frame"] == [own, ("FakeForever-WeaponCap", 45, 6, "TOP", 0, 1, 0, 1, 2)],
              "details: every slot in the frame the game's character window draws around it, the main hand's cap on "
              "its frame: %r" % {s: dsf[s]["frame"] for s in (1, 10, 16)})
    else:
        check(dsf[1]["frame"] == [(PARTS, 49, 44, "TOPLEFT", -4, 0, 0.20703125, 0, 1)] and dsf[2]["frame"] == [own],
              "details: a game frame placed on something else (the window): that slot keeps the character window's "
              "frame from CharacterFrame.xml, the others take the game's: %r" % [dsf[1]["frame"], dsf[2]["frame"]])
# Forever's own slot buttons (Blizzard_UIPanels_Game/Camelot/PaperDollFrame.xml, read 4 Dec 2026) draw nothing behind
# the button itself: the frame is the atlas UI-Character-Info-GearSlot on the button's child BorderFrame, 1 x 1 and
# centred on it. 0.75 to 0.90-alpha looked only on the button and drew the grey retail frames in game (Holger's
# screenshot, 4 Dec 2026)
# The doll is as wide as the column lets the slot frames' art run from the keys' left edge to the bars' right edge,
# whatever the art's size: the game's BorderFrame atlas (47 here, about 55 in the game: 233-alpha's fixed 4 px sat 5 px
# outside on both sides there, found in the game on 9 Dec 2026), Forever's atlas drawn by AllSet, the retail parts
DOLL_AT = ("(function() for _, l in ipairs(AllSetDetailsPanel.lines) do if rawget(l, 'doll') and l.doll:IsShown() then "
           "local _, _, _, x = l.doll:GetPoint(1); return x .. ',' .. l.doll:GetWidth() end end end)()")


def doll_spans_column(world, doll, what):
    def reach(frame, side):
        w, point, x = frame[0][1], frame[0][3], frame[0][4]
        return (w - 37) / 2 if point == "CENTER" else (-x if side == "left" else x)
    left, right = reach(doll[1]["frame"], "left"), reach(doll[10]["frame"], "right")
    x, width = (float(v) for v in world.clients[SOLO].eval(DOLL_AT).split(","))
    check(abs(x - (10 + left)) < 0.01 and abs(width - (258 - left - right)) < 0.01,
          "details: %s: the doll starts %.1f in and is %.1f wide, so its slot frames (%.1f and %.1f past the slots) "
          "run from the key's left edge to the bar's right edge (10 in, 258 wide)" % (what, x, width, left, right))


GEAR = ("UI-Character-Info-GearSlot", 47, 47, "CENTER", 0, 0, 0, 0, 1)
wfv = World([dict(name=SOLO, cls="MAGE", addon=True, level=20, slot_frames="forever")])
own_panel(wfv, SOLO)
dfv = shown_panel(wfv, SOLO)["doll"]
check(all(dfv[s]["frame"] == [GEAR] for s in range(1, 20))
      and all(wfv.g(SOLO).PR.DollFrameSource(s) == "game" for s in range(1, 20)),
      "details: on Forever every slot takes the frame on its slot button's BorderFrame (UI-Character-Info-GearSlot), "
      "centred on the slot: %r" % {s: dfv[s]["frame"] for s in (1, 10, 16)})
doll_spans_column(wfv, dfv, "the game's slot frames")
# The same buttons with nothing found behind them (the in-game failure): Forever's atlas itself when the game knows
# it, centred at the atlas's size; the retail frames only when it doesn't
for knows in (True, False):
    wbr = World([dict(name=SOLO, cls="MAGE", addon=True, level=20, slot_frames="bare")])
    if knows:
        wbr.clients[SOLO].execute("C_Texture = { GetAtlasInfo = function(name) return name == "
                                  "'UI-Character-Info-GearSlot' and { width = 50, height = 51 } or nil end }")
    own_panel(wbr, SOLO)
    dbr = shown_panel(wbr, SOLO)["doll"]
    doll_spans_column(wbr, dbr, "Forever's atlas" if knows else "the retail frames")
    src = {wbr.g(SOLO).PR.DollFrameSource(s) for s in range(1, 20)}
    if knows:
        check(all(dbr[s]["frame"] == [("UI-Character-Info-GearSlot", 50, 51, "CENTER", 0, 0, 0, 0, 1)] for s in range(1, 20))
              and src == {"atlas"},
              "details: no frame read from the slot buttons: Forever's slot atlas drawn itself, at its size: %r %r"
              % (dbr[1]["frame"], src))
    else:
        check(dbr[1]["frame"] == [(PARTS, 49, 44, "TOPLEFT", -4, 0, 0.20703125, 0, 1)] and src == {"retail"},
              "details: neither the game's frame nor its atlas: the retail frames: %r %r" % (dbr[1]["frame"], src))
check(doll[3]["barAt"] == ["TOPLEFT", "TOPRIGHT", 1, 7, 37] and doll[5]["barAt"] == ["TOPLEFT", "TOPRIGHT", 1, 7, 37]
      and doll[11]["barAt"] == ["TOPRIGHT", "TOPLEFT", -1, 7, 37],
      "details: the wear & tear bar up the inner side of the slot, outside the icon: %r"
      % {s: doll[s]["barAt"] for s in (3, 5, 11)})
# ... and on the slot's frame (the retail one AllSet draws without the game's), clear of the icon and of the next slot:
# the left frame runs from -4 to 45, the right one from -9 to 41 (x from the icon's left edge, 37 px wide), the weapons are 7 px apart
# (5 in the game; 7 since 4 Dec 2026, Holger: their bar 7 px, as wide as the side slots' bars)
DB, SF = g47.PR.DOLL_BAR, g47.PR.SLOT_FRAME
lw, lg = DB["left"][1], DB["left"][2]
rw, rg = DB["right"][1], DB["right"][2]
bw, bg = DB["bottom"][1], DB["bottom"][2]
LF, RF = SF["left"][1], SF["right"][1]
check(37 + lg >= 37 and 37 + lg + lw <= LF["points"][1][4] + LF["w"]
      and -rg - rw >= 37 + RF["points"][1][4] - RF["w"] and -rg <= 0
      and -bg - bw >= -(doll[17]["x"] - doll[16]["x"] - 37) and -bg <= 0 and lw == 7 and rw == 7 and bw == 7
      and doll[17]["x"] - doll[16]["x"] - 37 == 7 and doll[18]["x"] - doll[17]["x"] - 37 == 7,
      "details: the side bar sits on the slot frame, outside the icon, inside the gap between the weapons: %r"
      % (((lw, lg), (rw, rg), (bw, bg)),))
# the empty bar is as wide as a filled one (Holger, 4 Dec 2026: the dark red filled the whole track, 7 px against 5):
# a 7 px black track with the dark shade inside its 1 px border, the same 5 px as a filled bar's fill
filled = next(c for c in doll.values() if c["bar"] and c["bar"] > 0 and c["barAt"])
check(doll[7]["dark"] and doll[7]["barAt"][3] == filled["barAt"][3] == 7
      and doll[7]["dark"][1] == filled["fillW"] == 5 and doll[7]["dark"][2] == doll[7]["barAt"][4] - 2
      and doll[7]["dark"][3:] == ["BOTTOMLEFT", 1, 1] and not filled["dark"],
      "details: an empty bar is as wide as a filled one: dark shade 5 px inside the 1 px border of the 7 px track: %r %r"
      % (doll[7]["dark"], filled["fillW"]))

DETAILS = ["System", "Talents", "Bags", "Consumables", "Quests", "Equipment"]
# 300 px wide (Holger, 3 Dec 2026): keys 110, values 136, the paper doll 234 wide, the name clear of the portrait. Each
# column: with AddOns on top (4 Dec 2026) this panel is taller than a 900 px screen has room for, and flows into two
dpw = w47.clients[LEAD].eval("AllSetDetailsPanel")
check(dpw.columns == 2 and dpw.w == 2 * 276 + 16 + 24 and dpw.title.w == dpw.w - 90,
      "details: 300 px a column, the name between the portrait and the close button: %r"
      % ((dpw.columns, dpw.w, dpw.title.w),))
check(dpw.scroll.template is False and dpw.h > dpw.content.h,
      "details: no scroll bar (Holger, 3 Dec 2026), the window as tall as its groups: %r" % ((dpw.h, dpw.content.h),))
# Side tabs (Holger, 3 Dec 2026): one per member down the right edge, group order, the class crest, the open one lit
tabs_ = lambda w, n: [t for t in list(w.clients[n].eval("AllSetDetailsPanel.tabs").values()) if t.shown]
tb = tabs_(w47, LEAD)
check([t.name for t in tb] == [m["name"] for m in details_party()]
      and [t["class"] for t in tb] == [m["cls"] for m in details_party()]
      and [t.open for t in tb] == [True, False, False, False, False],
      "details: a tab per member in group order, yours open: %r" % [(t.name, t.open) for t in tb])
tc = g47.CLASS_ICON_TCOORDS["DRUID"]
check((tb[2].crest.tcL, tb[2].crest.tcR, tb[2].crest.tcT, tb[2].crest.tcB) == tuple(tc.values())
      and (tb[0].edges[1].r, tb[0].edges[1].g, tb[0].edges[1].b) == (1, 0.82, 0) and (tb[1].edges[1].r, tb[1].edges[1].g, tb[1].edges[1].b) == (0.43, 0.34, 0.2),
      "details: a tab shows the class crest; the open one has a gold edge, the others bronze")
check((tb[0].point, tb[0].relPoint, tb[0].x, tb[0].y) == ("TOPLEFT", "TOPRIGHT", -2, -40)
      and (tb[1].x, tb[1].y) == (-2, -75), "details: the tabs down the right edge: %r" % [(t.x, t.y) for t in tb[:2]])
x0, y0 = dpw.x, dpw.y
tb[2].sc.OnClick(tb[2], "LeftButton")
dc_ = shown_panel(w47, LEAD)
check(dc_["name"] == "Cira Moonwhisper" and [t.open for t in tabs_(w47, LEAD)] == [False, False, True, False, False]
      and (dpw.x, dpw.y) == (x0, y0), "details: clicking a tab shows that player in the same place: %r" % dc_["name"])
tb[2].sc.OnEnter(tb[2])
check(g47.SHOWN_TIP().doubles[1][1] == "Cira Moonwhisper", "details: a tab's tooltip names the player")
tb[2].sc.OnLeave(tb[2])
# A hover left of its tab or row where the screen has no room right of it (in game, 15 Dec 2026: Maelwyn's tab hover
# and the AddOns hover pushed back over what they describe by the game, a panel at the screen's right)
anchors_ = w47.clients[LEAD].eval("""function(tab)
    local out, fits = {}, PR.TooltipFitsRight
    local T = PR.HoverTip()
    local keep = T.SetOwner
    T.SetOwner = function(self, o, a) out[#out + 1] = a; return keep(self, o, a) end
    PR.TooltipFitsRight = function() return false end
    tab.sc.OnEnter(tab); tab.sc.OnLeave(tab)
    local tabs = table.concat(out, " ")
    out = {}
    local f, row = AllSetDetailsPanel, nil
    for i = 1, f.drawnCount do
        local d = f.drawn[i]
        if d.kind == "row" and d.obj.key:GetText() == "AddOns" then row = rawget(d.obj, "bar") end
    end
    if row then row.sc.OnEnter(row); row.sc.OnLeave(row) end
    PR.TooltipFitsRight, T.SetOwner = fits, keep
    return tabs, table.concat(out, " "), row ~= nil
end""")(tb[2])
check(list(anchors_) == ["ANCHOR_RIGHT ANCHOR_LEFT", "ANCHOR_RIGHT ANCHOR_LEFT", True],
      "details: a tab's and a row's hover go left of them where the screen has no room on the right: %r" % (list(anchors_),))
tb[0].sc.OnClick(tb[0], "LeftButton")
check(shown_panel(w47, LEAD)["name"] == LEAD, "details: and back")
# The tabs follow the game's party frames (Holger, 9 Dec 2026): Edit Mode's Sort By, Role (tanks, healers, damage) or
# Group (the game's party order, you first); a client that doesn't say the setting keeps the party order
tab_names = lambda: [t.name for t in tabs_(w47, LEAD)]
party_order = [m["name"] for m in details_party()]
by_role = [LEAD, CIRA, ELI, BORIN, DAX]                  # Arin tank, Cira and Eli healers, Borin and Dax damage
check(tab_names() == party_order, "details: the setting unsaid: party order")
g47.SORT_BY = 0
roster_update(w47); w47.run(1)
check(tab_names() == by_role, "details: Sort By Role: tanks, healers, then damage in party order: %r" % tab_names())
check(shown_panel(w47, LEAD)["name"] == LEAD and [t.open for t in tabs_(w47, LEAD)][0], "details: your own tab stays the open one")
w47.members[1]["role"] = "TANK"                          # Borin takes a tank's place: he is second now
roster_update(w47); w47.run(1)
check(tab_names() == [LEAD, BORIN, CIRA, ELI, DAX], "details: a role change reorders the tabs: %r" % tab_names())
w47.members[1]["role"] = "DAMAGER"
g47.SORT_BY = 1
roster_update(w47); w47.run(1)
check(tab_names() == party_order, "details: Sort By Group: the game's party order, you first: %r" % tab_names())
g47.SORT_BY = None
g47.SORT_BY_MISSING = True
roster_update(w47); w47.run(1)
check(tab_names() == party_order, "details: no Edit Mode: party order, nothing breaks")
g47.SORT_BY_MISSING = False
ws_ = World([dict(name=SOLO, cls="MAGE", addon=True, role="DAMAGER", level=20, map="Elwynn Forest")])
own_panel(ws_, SOLO)
wr_ = World([dict(name="Raider %02d Longlastname" % i, cls=classes[i % 9], addon=True) for i in range(40)], raid=True)
wr_.run(4)
own_panel(wr_, "Raider 00 Longlastname")
tr_ = tabs_(wr_, "Raider 00 Longlastname")
hr_ = wr_.clients["Raider 00 Longlastname"].eval("AllSetDetailsPanel.height")
cols_ = sorted({t.x for t in tr_})
check(len(tr_) == 40 and [t.name for t in tr_] == ["Raider %02d Longlastname" % i for i in range(40)]
      and len(cols_) == -(-40 // ((int(hr_) - 40 + 3) // 35)) and cols_ == [-2 + 35 * i for i in range(len(cols_))],
      "details: a raid of 40 in as many columns of tabs as the window's height needs, group order: %d tabs, "
      "columns %r, height %r" % (len(tr_), cols_, hr_))


# Where it opens: below and left of the minimap button; dragged, it keeps its place
o = own_panel(w47, LEAD)
dpf = g47.AllSetDetailsPanel
check(dpf.point == "TOPRIGHT" and w47.clients[LEAD].eval("AllSetDetailsPanel.rel == AllSetMinimapButton")
      and dpf.relPoint == "BOTTOMLEFT", "details: opens below and left of the minimap button")
dpf.left, dpf.top = 120.4, 640.6
dpf.sc.OnDragStart(dpf); dpf.sc.OnDragStop(dpf)
check(saved(g47, "detailsPos").x == 120 and saved(g47, "detailsPos").y == 641, "details: its place is saved")
g47.PR.HideDetailsPanel()
own_panel(w47, LEAD)
check((dpf.point, dpf.x, dpf.y) == ("TOPLEFT", 120, 641), "details: opens where it was left")
# A saved place keeps only the corner, never a width: dragged and opened again, still 300 px (Holger in game, 3 Dec 2026,
# thought it looked 270; his screenshot measures 300)
check(dpf.w == 2 * 276 + 16 + 24 and sorted(saved(g47, "detailsPos").keys()) == ["x", "y"],
      "details: still as wide after a drag and reopening: %r" % ((dpf.w, list(saved(g47, "detailsPos").keys())),))
# The game's own window (Holger, 3 Dec 2026, like the Reputation window): ButtonFrameTemplate when the game has it, its
# portrait, close button and inset; the name in the title bar; the panel's own dark frame without it
ww = World([dict(name=SOLO, cls="PALADIN", addon=True, role="TANK", level=20, map="Elwynn Forest", window=True)])
own_panel(ww, SOLO)
wd_ = shown_panel(ww, SOLO)
wf = ww.g(SOLO).AllSetDetailsPanel
check(wf.template == "ButtonFrameTemplate" and wf.window and wf.buttonBarHidden
      and ww.clients[SOLO].eval("AllSetDetailsPanel.close == AllSetDetailsPanel.CloseButton and AllSetDetailsPanel.portrait "
                                "== AllSetDetailsPanel.PortraitContainer.portrait")
      and wf.portrait.portraitUnit == "player"
      and wf.title.point == "TOPLEFT" and wd_["title"] == SOLO
      and wf.Inset.point == "BOTTOMRIGHT",
      "details: in the game's own window, the face in its portrait, the name beside it")
check(ww.clients[SOLO].eval("AllSetDetailsPanel.title.parent.parent == AllSetDetailsPanel.titleLayer")
      and wf.titleLayer.level > wf.GetFrameLevel(wf),
      "details: the name on a layer above the template's title bar art, which covered it in game")
# The 251-alpha self test (Holger's screenshot, 9 Dec 2026): the template sets its parts' levels itself (border 500,
# portrait 400, title bar and close button 510); 20 over the window left the name, the level on the portrait and the
# envelope under them, and only a ring and a tab of them showed
parts_ = {k: wf[k].GetFrameLevel(wf[k]) for k in ("NineSlice", "PortraitContainer", "TitleContainer", "CloseButton")}
hl_ = ww.clients[SOLO].eval("AllSetDetailsPanel.head.mailLayer:GetFrameLevel()")
check(all(wf.titleLayer.level > v for v in parts_.values()) and all(hl_ > v for v in parts_.values()),
      "details: the header (name, envelope) above every part of the template: %r, %r, %r"
      % (wf.titleLayer.level, hl_, parts_))
# Holger's pick A (9 Dec 2026): the name centred in the title bar, in the game's title font, right of the portrait and
# clear of the close button; the class line starts under the title bar
t_ = wf.title
check(ww.clients[SOLO].eval("AllSetDetailsPanel.head.titled")
      and t_.point == "TOPLEFT" and t_.x == 70 and -t_.y >= 12 and -t_.y + 12 <= 32
      and t_.x + t_.w <= 12 + wf.w - 28 + 1,
      "details: the name centred in the title bar, clear of the portrait and the close button: %r"
      % ((t_.x, t_.y, t_.w, wf.w),))
# the name's letters on the middle of the title bar's dark band, 2 below its box's middle (Holger's screenshot, 10 Dec
# 2026: the capitals 2 above the band's middle, the band below the bar's top rim)
th_ = ww.clients[SOLO].eval("math.ceil(AllSetDetailsPanel.head.name:GetStringHeight())")
check(-t_.y == 12 + (20 - th_) // 2 + 2, "details: the name 2 below the middle of the title bar's box: %r" % ((t_.y, th_),))
check(ww.clients[SOLO].eval("AllSetDetailsPanel.head.levelRing == nil and AllSetDetailsPanel.head.levelDisc == nil"),
      "details: no level on the portrait (Holger, 9 Dec 2026: \"remove the (22) from the avatar again\")")
c_ = wf.sub1
lv_ = ww.clients[SOLO].eval("AllSetDetailsPanel.head.level")
check(-c_.y == 12 + 20 + 10 and lv_.y == c_.y and lv_.text.startswith("Level ") and lv_.r == 1 and lv_.g == 0.82
      and abs((lv_.x + c_.x + c_.w) / 2 - (t_.x + t_.w / 2)) <= 1,
      "details: \"Level 21 Paladin\" 10 below the title bar, the level gold, the pair centred under the name (Holger, 9 Dec 2026: padding above "
      "the header's text): %r" % c_.y)
# The experience bar (Holger's screenshot, 9 Dec 2026): a mark every 10% (it was a bare band), its lowest pixel (its
# frame's) 1 below the inset's top edge, on its rim (Holger, 10 Dec 2026: 1 too high on it before; 9 Dec 2026, header
# B: on the edge; 6 clear of it before that), and System 10 below that edge; as wide as the inset inside its rim, 6
# and 8 in from the window's edges with its frame (Holger, 10 Dec 2026: the inset's outer edge, 4 and 6, too wide)
hd_ = ww.clients[SOLO].eval("AllSetDetailsPanel.head")
if hd_.barShown:
    tr_ = hd_.track
    marks_ = [hd_.marks[k] for k in range(1, 10)]
    check(all(m.shown and abs(m.x - round(tr_.w * k / 10)) <= 1 for k, m in zip(range(1, 10), marks_)),
          "details: the experience bar marked every 10%%: %r" % [(m.x, tr_.w) for m in marks_])
    bar_bottom = -tr_.y - 12 + tr_.h + 1                   # in the window: the title layer starts 12 above it; its frame
    head_ = ww.clients[SOLO].eval('PR.Motion.Target(AllSetDetailsPanel, "window", "head")')
    check(bar_bottom == head_ - 10 + 1,     # TreePanel's ApplyHead: the inset's top at head - 10, System at head
          "details: the experience bar's lowest pixel 1 below the inset's top, System 10 below that: %r"
          % ((bar_bottom, head_),))
    win_w_ = ww.clients[SOLO].eval("AllSetDetailsPanel:GetWidth()")
    check(tr_.w == win_w_ - 16, "details: the experience bar 16 narrower than the window (its frame 6 and 8 in): %r"
          % ((tr_.w, win_w_),))
else:
    check(False, "details: the own panel draws the experience bar")
dpf0_ = g47.AllSetDetailsPanel
bt_ = [d.obj.bar.text for d in list(dpf0_.drawn.values())[:dpf0_.drawnCount] if d.kind == "row" and d.obj.bar and d.obj.bar.shown]
check(bt_ and all(t.fontFlags == "OUTLINE" for t in bt_), "details: the text on the bars outlined, readable over the fill")
check(not g47.AllSetDetailsPanel.window and g47.AllSetDetailsPanel.template == "BackdropTemplate",
      "details: the panel's own dark frame when the game has no ButtonFrameTemplate")
# The groups are the character window's header plates (Holger, 3 Dec 2026): always open, nothing to click; gold keys
# (GameFontNormalSmall), every other row on a faint stripe, none behind the paper doll
dpf_ = g47.AllSetDetailsPanel
plates = [d.obj for d in list(dpf_.drawn.values())[:dpf_.drawnCount] if d.kind == "cat"]
check([p.label.text for p in plates] == DETAILS and all(not p.sc.OnClick and p.kind == "Frame" for p in plates),
      "details: header plates with the names, nothing to click")
rows_ = [d for d in list(dpf_.drawn.values())[:dpf_.drawnCount] if d.kind == "row"]
stripes = [(d.path, d.obj.key.text, d.obj.stripe.shown) for d in rows_]
check([x[2] for x in stripes if x[0] == "Bags"] == [False, True]
      and [x[2] for x in stripes if x[0] == "Consumables"] == [False, True, False, True, False]
      and [x[2] for x in stripes if x[0] == "Equipment"] == [False, True, False],
      "details: every other row of a group on a stripe, the paper doll on none: %r" % stripes)
check(all(d.obj.key.x == 10 for d in rows_), "details: keys start just inside the plate (10 px into their row)")
wu = World([dict(name=SOLO, cls="PALADIN", addon=True, role="TANK", level=20, map=None, new_rules=True)])
wu.clients[SOLO].execute("PR.GameAPI.SetPortraitTexture = nil")
own_panel(wu, SOLO)
pu = wu.g(SOLO).AllSetDetailsPanel.portrait
check(pu.tex == "Interface\\TargetingFrame\\UI-Classes-Circles"
      and (pu.tcL, pu.tcR, pu.tcT, pu.tcB) == (0, 0.25, 0.5, 0.75),
      "details: without SetPortraitTexture the portrait is the paladin's class icon: %r" % ((pu.tex, pu.tcL, pu.tcR, pu.tcT, pu.tcB),))

# Offline, and a hover of the old window's while the player is
# ---------------------------------------------------------------------------
DOLL_LUA = "(function() for _, l in ipairs(AllSetDetailsPanel.lines) do if rawget(l, 'doll') then return l.doll end end end)()"
# A party member: in 3D while near, the crest while out of sight (too far, another zone) or offline, and back
wp = World(details_party())
gp = wp.g(LEAD)
borin = wp.guid("Borin Stonehand")
wp.check(LEAD)
gp.NOW = wp.now
gp.PR.detailsPanel.ShowFor(gp.PR.detailsPanel, borin)
shown_panel(wp, LEAD)
dp = wp.clients[LEAD].eval(DOLL_LUA)
unit = gp.PR.Get(borin, "game.unit")
check(dp.character.shown and dp.character.modelUnit == unit and unit.startswith("party") and not dp.figure.shown,
      "details: a party member nearby in 3D: %r" % ((dp.character.shown, dp.character.modelUnit, unit),))
def set_member(field, value):
    wp.clients[LEAD].execute("for _, m in ipairs(ROSTER) do if m.guid == '%s' then m.%s = %s end end"
                             % (borin, field, value))
    gp.PR.RefreshDetailsPanel()
set_member("unseen", "true")
check(not dp.character.shown and dp.figure.shown and gp.PR.Get(borin, "game.visible") is False,
      "details: out of sight, the crest instead of the character")
set_member("unseen", "false")
check(dp.character.shown and not dp.figure.shown and dp.character.setUnits == 2,
      "details: back in sight, the character is drawn again: %r" % dp.character.setUnits)
# the Bags row's hover, kept to show it once Borin is offline (his party column still shows his last values)
wp.clients[LEAD].execute("for _, grp in ipairs(PR.detailsPanel.model.groups) do for _, e in ipairs(grp.rows or {}) do "
                         "if type(e[9]) == 'table' and e[9].item == 'bagList' then BAGS_TIP = e[9] end end end")
set_member("online", "false")
play(wp, LEAD, 1.5)                 # the categories fade out (0.4 s, Motion.KINDS.leave), then are released
check(not dp.shown, "details: offline, no paper doll and no character in 3D")
# Offline (Holger's pick A1, 6 Dec 2026): no categories and no location, one picture in their place, the class
# medallion greyed over how long they have been offline, the face and their side tab's crest greyed; the minutes count
# up with nothing else changing; back online, the categories return
d = shown_panel(wp, LEAD)
n = d["notice"]
check(d["groups"] == [] and not d["rows"] and not d["doll"],
      "details: offline, no categories in place of the rows: %r" % (d["groups"],))
check(n is not None and n["text"] == "Offline for less than 1 min" and n["crestShown"] and n["desaturated"]
      and "ui-classes-circles" in str(n["crest"]).lower() and tuple(n["color"].values()) == (0.5, 0.5, 0.5),
      "details: offline, the class medallion greyed over the time offline: %r" % (n,))
check(d["level"].isdigit() and "Warrior" in d["sub1"] and d["sub2"] == "" and d["sub3"] == "",
      "details: offline, the level and class stay, no location: %r" % ((d["sub1"], d["sub2"]),))
pf = gp.AllSetDetailsPanel
check(pf.portrait.desaturated is True, "details: offline, the face greyed")
tabs_lua = ("local r = {} for _, b in ipairs(AllSetDetailsPanel.tabs) do if b.shown then r[#r + 1] = "
            "{ guid = b.guid, grey = b.crest.desaturated and true or false } end end return r")
tabs = {t.guid: t.grey for t in wp.clients[LEAD].eval("(function() " + tabs_lua + " end)()").values()}
check(tabs.get(borin) is True and all(v == (gp.PR.State(k) == "offline") for k, v in tabs.items()),
      "details: offline, their side tab's crest greyed, and only the offline players': %r" % (tabs,))
wp.run(125)
d = shown_panel(wp, LEAD)
check(d["notice"] and d["notice"]["text"] == "Offline for 2 min",
      "details: offline, the minutes count up: %r" % (d["notice"],))
# an offline player's hover (the one hover, 13 Dec 2026): its footer starts with how long and what the values are
wp.clients[LEAD].execute("PR.HoverTip():SetOwner(UIParent, 'ANCHOR_NONE'); PR.DetailsTooltip(BAGS_TIP, %r)" % borin)
off_ = list(gp.AllSetTooltip.lines.values())
check(gp.BAGS_TIP is not None and off_[-1].startswith("Offline for 2 min: the last values AllSet heard."),
      "details: offline, a hover's footer says so first: %r" % off_)
gp.HIDE_TIPS()
check(gp.PR.BadgeTooltipLines(borin)[1][1] == "Offline for 2 min",
      "details: the badge tooltip says the same as the panel")
set_member("online", "true")
d = shown_panel(wp, LEAD)
tabs = {t.guid: t.grey for t in wp.clients[LEAD].eval("(function() " + tabs_lua + " end)()").values()}
check(d["notice"] is None and len(d["groups"]) == 6 and d["sub2"] and pf.portrait.desaturated is False
      and tabs.get(borin) is False and dp.shown,
      "details: back online, the categories, the location and the colours return: %r"
      % ((d["notice"], d["sub2"], pf.portrait.desaturated, tabs.get(borin)),))


# ---------------------------------------------------------------------------
# The phrase's hover on the window (readiness.py) and the side tabs'
# ---------------------------------------------------------------------------
w = World(talent_party())
w.require(LEAD, "BugSack")
c = w.clients[LEAD]
g = w.g(LEAD)
w.check(LEAD)
w.run(5)
B, C, D = (w.guid(n) for n in ("Borin Stonehand", "Cira Moonwhisper", "Dax Ironfoot"))
score = lambda guid: c.eval("PR.Readiness(%r)" % guid)
ABOUT = g.PR.READINESS_TIP.about.text
open_panel(w, LEAD, B)
# The phrase's tooltip (Holger's pick, 6 Dec 2026): on the words, above them; "Readiness", the score in the phrase's
# colour, then the checks that fail with their points of their share
hov = g.AllSetDetailsPanel.sub3Hover
check(hov.shown and c.eval("AllSetDetailsPanel.sub3Hover.tip == PR.READINESS_TIP"),
      "details: the phrase takes the mouse")


# Where its tooltip goes (Holger's screenshot, 7 Dec 2026: above the phrase it covered the header, which showed through
# the game's see-through tooltip): above the whole window when the screen has room, else beside it, never over it
def place(top, left, tip_h=120, tip_w=220):
    c.execute("AllSetDetailsPanel.GetRect = function() return %d, %d - 600, 340, 600 end; "
              "local T = PR.HoverTip(); T.h, T.w = %d, %d" % (left, top, tip_h, tip_w))
    hov.sc.OnEnter(hov)
    pts = c.eval("(rawget(AllSetTooltip, 'point') or '') .. ' ' .. (rawget(AllSetTooltip, 'relPoint') or '')")
    hov.sc.OnLeave(hov)
    return hov.placed, pts


check(place(600, 600) == ("above", "BOTTOM TOP"), "readiness tooltip: room above: above the window %r" % (place(600, 600),))
check(place(850, 400) == ("right", "TOPLEFT TOPRIGHT"),
      "readiness tooltip: no room above: right of the window and its tabs %r" % (place(850, 400),))
check(place(850, 1250) == ("left", "TOPRIGHT TOPLEFT"),
      "readiness tooltip: no room above or right: left of the window %r" % (place(850, 1250),))
c.execute("AllSetDetailsPanel.GetRect = nil; AllSetTooltip.h, AllSetTooltip.w = nil, nil")
g.PR.ShowDetailsPanel(D)
g.PR.RefreshDetailsPanel()
check(not hov.shown, "details: no phrase (no AllSet): nothing takes the mouse there")
# 6b. The details panel's side tabs (Holger's pick A, 8 Dec 2026): under the player's name, their readiness hover as it
# is, the same lines as their panel's phrase; a player without a score, the badge's line; filled again when their
# state moves, while the panel shows someone else
g.PR.ShowDetailsPanel(B)
g.PR.RefreshDetailsPanel()
tab_of = lambda guid: [t for t in list(c.eval("AllSetDetailsPanel.tabs").values()) if t.shown and t.guid == guid][0]
g.HIDE_TIPS()
c.execute("PR.HoverTip():SetOwner(UIParent, 'ANCHOR_NONE'); PR.DetailsTooltip(PR.READINESS_TIP, %r)" % C)
cira_tip = list(g.AllSetTooltip.lines.values())
g.HIDE_TIPS()
tc_ = tab_of(C)
tc_.sc.OnEnter(tc_)
tab_tip = list(g.SHOWN_TIP().lines.values())
# one hover (13 Dec 2026): her name with the score on its badge, the phrase under it, then the phrase's hover below
# its header line
phr_c = g.PR.ReadinessPhrase(C).text
check(tab_tip == ["Cira Moonwhisper  %d%%" % score(C), phr_c] + cira_tip[1:] and len(cira_tip) > 3 and ABOUT in tab_tip
      and cira_tip[0] == "%s  %d%%" % (phr_c, score(C)),
      "side tab: Cira's name, then her readiness hover as her phrase shows it: %r vs %r" % (tab_tip, cira_tip))
cc = g.RAID_CLASS_COLORS["DRUID"]
check(c.eval("TIP_OWNER().guid") == C
      and tuple(round(x, 2) for x in list(g.SHOWN_TIP().doubles[1].values())[2:5]) == tuple(round(x, 2) for x in (cc.r, cc.g, cc.b)),
      "side tab: the hover belongs to the tab, the name in the class colour")
# her state moves while the pointer stays on the tab: the panel's tick fills the hover again
c.execute("PR.Put(%r, 'game.level', (PR.Get(%r, 'game.level') or 1) + 1, 'local')" % (C, C))
c.execute("_G.TAB_TIP_FILLS = 0; local f = PR.DetailsTabTooltip; PR.DetailsTabTooltip = function(...) "
          "TAB_TIP_FILLS = TAB_TIP_FILLS + 1; return f(...) end")
c.execute("AllSetDetailsPanel.Tick(); AllSetDetailsPanel.Tick()")
check(c.eval("TAB_TIP_FILLS") == 1, "side tab: her cache moved: the hover is filled again, once: %r" % c.eval("TAB_TIP_FILLS"))
tc_.sc.OnLeave(tc_)
td_ = tab_of(D)
td_.sc.OnEnter(td_)
check(list(g.SHOWN_TIP().lines.values()) == ["Dax Ironfoot", " ", "No AllSet"],
      "side tab: no AllSet, no score: the name and the badge's line: %r" % list(g.SHOWN_TIP().lines.values()))
td_.sc.OnLeave(td_)
g.PR.HideDetailsPanel()


# ---------------------------------------------------------------------------
# The rows (quests.py, bags_equipment.py)
# ---------------------------------------------------------------------------
w = World([dict(m, quests=["Westfall", (65, 17, True), (135, 18, False), (153, 18, True), (103, 19, False)])
           if m["name"] == CIRA else m for m in party()])
for n_ in w.clients:
    w.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
w.run(4)
w.check(LEAD)
w.run(5)
dp = open_panel(w, LEAD, w.guid(CIRA))
check(dp["rows"]["Quests/Quest log"] == "4/35" and dp["bars"]["Quests/Quest log"] == (2, 35, GREEN)
      and dp["tails"].get("Quests/Quest log") == 2,
      "quests: the bar filled green by the 2 ready of 35, the 2 open after them: %r %r"
      % (dp["bars"]["Quests/Quest log"], dp["tails"]))
tail = w.clients[LEAD].eval("""(function()
    local f = AllSetDetailsPanel
    for i = 1, f.drawnCount do
        local d = f.drawn[i]
        if d.kind == "row" and d.obj.bar and d.obj.bar.shown and d.obj.key:GetText() == "Quest log" then
            local t = d.obj.bar.tail
            return { shown = t.shown, r = t.r, g = t.g, b = t.b, texture = t.tex, atlas = t.atlasName }
        end
    end
end)()""")
check(tail is not None and tail.shown and (round(tail.r, 3), round(tail.g, 3), round(tail.b, 3)) == (0.4, 0.45, 0.5)
      and tail.texture is None and tail.atlas is None,
      "quests: the open quests a flat light gun metal tail (a colour, no texture), like the fill: %r" % (dict(tail.items()) if tail else None,))

# Bug fix (Holger's screenshot, 8 Dec 2026): a row's key sat at the row's top, 1 px above the centre of the 14 px bar beside
# it; every bar row's key is centred on its bar now (within half a pixel: the key's whole pixels)
off = w.clients[LEAD].eval("""(function()
    local f = AllSetDetailsPanel
    local worst, n = 0, 0
    for i = 1, f.drawnCount do
        local d = f.drawn[i]
        if d.kind == "row" and d.obj.bar and d.obj.bar.shown then
            local _, _, _, _, ky = d.obj.key:GetPoint()
            local _, _, _, _, by = d.obj.bar:GetPoint()
            local kh = math.ceil(d.obj.key:GetStringHeight() or 12)
            local diff = math.abs((ky - kh / 2) - (by - d.obj.bar:GetHeight() / 2))
            n = n + 1
            if diff > worst then worst = diff end
        end
    end
    return { worst = worst, n = n }
end)()""")
check(off.n >= 5 and off.worst <= 0.5,
      "quests: every bar row's key is centred on its bar, Quest log too: %r bars, off by %r px" % (off.n, off.worst))
w = World(bag_party())
w.check(LEAD)
w.run(5)
bags_ = open_panel(w, LEAD, w.guid(BORIN))
g = w.g(LEAD)
check(bags_["groups"][2] == "Bags: Bags = 24/36 used; Soul Bag = 26/36 used; Quiver = 0/18 used; Reagent Bag = 1/30 used",
      "panel: one row per kind of bag, two soul bags added up, no row per bag: " + bags_["groups"][2])
g.DEBUG_HOVER("Bags/Bags", "bar", OLD, True)
w.run(2)
tip_ = [g.PR.PlainText(l).strip() for l in g.SHOWN_TIP().lines.values()]
check(tip_ and not any(h in tip_ for h in ("Soul Bag", "Quiver", "Reagent Bag")),
      "details panel's Bags hover: no special bag heading, its own rows show them %r" % tip_)
g.HIDE_TIPS()


# ---------------------------------------------------------------------------
# The bag and the talent window opened from it: a row per special bag type, which row is lit, their place beside it, and
# that they follow it to another player
# ---------------------------------------------------------------------------
def tips_party():
    p = party()
    # Borin, warrior level 20 (no mana, 940 health): backpack, a 20-slot bag and a reagent bag; buff food (Blood
    # Sausage, level 15), Cornbread (15) in two bags, Bread (level 1, too low), Melon Juice (a drink: no mana, left
    # out), Minor Healing Potion (80 health, 9%, too little), Healing Potion (320, 34%), a Healthstone (never counted),
    # Greater Healing Potion (21, too high),
    # a bandage (not food at all)
    p[1]["bags"] = {0: dict(total=16, free=2), 1: dict(total=20, free=10),
                    5: dict(total=6, free=4, **{"class": 1, "sub": 11})}
    p[1]["contents"] = {0: {1: [3220, 3], 2: [4542, 10], 3: [1205, 5], 4: [4540, 20], 5: [118, 5], 6: [1251, 10],
                            7: [929, 2], 8: [5512, 1], 9: [1710, 1]}, 1: {1: [4542, 4]}}
    return p


def tip_lines(w, viewer, row):
    """The tooltip of a bar in the open details panel, with the mouse staying on it"""
    t = w.g(viewer).DEBUG_HOVER(row, "bar", "AllSetDetailsPanel", True)
    return None if t is None else list(t.lines.values())



w47d = logged_in(World(tips_party()), LEAD, BORIN)
gb47d = w47d.g(BORIN)
w47d.slash(LEAD, ""); w47d.run(30)
g47d = w47d.g(LEAD)
B = w47d.guid(BORIN)
open_panel(w47d, LEAD, B)
t = tip_lines(w47d, LEAD, "Bags/Reagent Bag")
w47d.run(2)
t = tip_lines(w47d, LEAD, "Bags/Reagent Bag")
check(t == ["Reagent Bag  4/6 free", " ", "Item ID 35000  4/6 free", " ", "Click: what is in them."],
      "tooltips: a special bag lists its bags only, no colour scale (it has no grade, Holger, 7 Dec 2026): %r" % t)
g47d.DEBUG_CLICK("Bags/Bags", "bar", OLD)
check(g47d.DEBUG_ROW_SELECTED("Bags/Bags", OLD) and not g47d.DEBUG_ROW_SELECTED("Bags/Reagent Bag", OLD),
      "bag window: the row clicked shows a gold outline, the other doesn't")
check(g47d.DEBUG_ROW_SELECTED_END("Bags/Bags", OLD) == "stripe",
      "bag window: the open row's outline starts and ends at its stripe's edges, not 6 px in and 4 px short (8 Dec 2026)")
g47d.HIDE_TIPS()
w47d.run(3)
shown_panel(w47d, LEAD)
d = g47d.DEBUG_BAGS()
check(d.status is False and list(d.bags.values()) == ["Backpack  7/16 free", "Bag 1  19/20 free"],
      "bag window: Bags shows the normal bags only, each with its name and free slots: %r" % list(d.bags.values()))
# The other row switches, the same row closes
check(g47d.DEBUG_CLICK("Bags/Reagent Bag", 0, OLD), "bag window: the Reagent Bag key takes a click")
shown_panel(w47d, LEAD)
d = g47d.DEBUG_BAGS()
check(d.shown and d.title == "Borin Stonehand: Reagent Bag" and len(list(d.bags.values())) == 1
      and list(d.bags.values())[0].endswith("6/6 free") and list(d.slots.values()) == [""] * 6,
      "bag window: a special bag's row shows its bags only: %r" % [d.title, list(d.bags.values())])
check(g47d.DEBUG_ROW_SELECTED("Bags/Reagent Bag", OLD) and not g47d.DEBUG_ROW_SELECTED("Bags/Bags", OLD),
      "bag window: the outline moves to the row clicked")
g47d.DEBUG_CLICK("Bags/Reagent Bag", "bar", OLD)
shown_panel(w47d, LEAD)
check(not g47d.DEBUG_BAGS().shown and not g47d.DEBUG_ROW_SELECTED("Bags/Reagent Bag", OLD),
      "bag window: clicking the same row again closes it, and its outline goes")
g47d.DEBUG_CLICK("Bags/Bags", "bar", OLD)
# No room right of the panel (and its side tabs): the bag window goes left of it, not over its tabs; with room, right
c47d = w47d.clients[LEAD]
c47d.execute("AllSetDetailsPanel.GetRect = function() return 1200, 100, 300, 500 end; AllSetDetailsPanel.tabsW = 40")
g47d.PR.RefreshBagWindow()
check(c47d.eval("AllSetBagWindow.point == 'TOPRIGHT' and AllSetBagWindow.rel == AllSetDetailsPanel")
      and c47d.eval("AllSetBagWindow.relPoint == 'TOPLEFT'") and c47d.eval("AllSetBagWindow.x == -4"),
      "bag window: no room right of the panel and its side tabs: opens left of the panel")
c47d.execute("AllSetDetailsPanel.GetRect = function() return 100, 100, 300, 500 end")
g47d.PR.RefreshBagWindow()
check(c47d.eval("AllSetBagWindow.point == 'TOPLEFT' and AllSetBagWindow.relPoint == 'TOPRIGHT' and AllSetBagWindow.x == 44"),
      "bag window: with room, right of the panel's side tabs")
c47d.execute("AllSetDetailsPanel.GetRect = nil")
g47d.PR.bagWindow.Hide(g47d.PR.bagWindow)
# Another player's side tab: their bags of the same type; your own come at once, nothing asked
g47d.DEBUG_CLICK("Bags/Bags", "bar", OLD)
start = len(w47d.sent)
g47d.PR.ShowDetailsPanel(g47d.PR.myGUID)
shown_panel(w47d, LEAD)
d = g47d.DEBUG_BAGS()
check(d.shown and d.title == LEAD + ": Bags" and d.status is False and list(d.bags.values())
      and not kinds_sent(w47d, start, "bagContents"),
      "bag window: it follows the panel to another player, your own bags at once with nothing sent: %r"
      % [d.title, d.status, list(d.bags.values())])
# Closing the panel closes it
g47d.PR.HideDetailsPanel()
check(not g47d.DEBUG_BAGS().shown, "bag window: closing the details panel closes it")
w47d.run(1)
open_panel(w47d, LEAD, B)
g47d.DEBUG_CLICK("Talents/Unspent talent points", 0, OLD)
w47d.run(3)
shown_panel(w47d, LEAD)
check(g47d.DEBUG_TALENTS().shown and g47d.DEBUG_ROW_SELECTED("Talents/Unspent talent points", OLD),
      "talent window: the row clicked shows a gold outline")
check(g47d.DEBUG_ROW_SELECTED_END("Talents/Unspent talent points", OLD) == "stripe",
      "talent window: the gold outline spans the whole row, the stripe's edges, not only the key to the value")
start = len(w47d.sent)
g47d.PR.ShowDetailsPanel(g47d.PR.myGUID)
shown_panel(w47d, LEAD)
t = g47d.DEBUG_TALENTS()
check(t.shown and t.title == LEAD + ": Talents" and not kinds_sent(w47d, start, "talents"),
      "talent window: it follows the panel to another player, your own trees at once with nothing sent: %r" % t.title)
g47d.DEBUG_CLICK("Talents/Unspent talent points", 0, OLD)
check(not g47d.DEBUG_TALENTS().shown and not g47d.DEBUG_ROW_SELECTED("Talents/Unspent talent points", OLD),
      "talent window: clicking the row again closes it, and its outline goes")
g47d.DEBUG_CLICK("Talents/Unspent talent points", 0, OLD)
g47d.PR.HideDetailsPanel()
check(not g47d.DEBUG_TALENTS().shown, "talent window: closing the details panel closes it")

# ---------------------------------------------------------------------------
# The details panel redraws when what it shows changed, within one tick, and not otherwise (review PR 5, 5 Dec 2026:
# it rebuilt and drew everything twice a second). Every input of its stamp is walked once.
# ---------------------------------------------------------------------------
pr5 = details_party()
for m_ in pr5:          # framerate and network stay unknown: their values change every 15 s (tests/areas/performance.py)
    m_["no_fps"] = m_["no_net"] = True
wr5 = World(pr5)
wr5.slash(LEAD, ""); wr5.run(20)
gr5 = wr5.g(LEAD)
fr5 = gr5.AllSetDetailsPanel
borin5, cira5 = wr5.guid("Borin Stonehand"), wr5.guid("Cira Moonwhisper")
gr5.PR.ShowDetailsPanel(borin5); wr5.run(1)




def redraws5():
    return fr5.redraws or 0


def tabs5():
    return sorted(b.name for b in fr5.tabs.values() if b.shown)


n5, wc5 = redraws5(), gr5.WIDGET_CALLS; play(wr5, LEAD, 5)
check(redraws5() == n5 and gr5.WIDGET_CALLS == wc5,
      "redraw on change: nothing changed for 5 s (10 ticks), nothing redrawn (%d, %d widget calls)"
      % (redraws5() - n5, gr5.WIDGET_CALLS - wc5))
# Another player's state that no tab shows: no redraw
wr5.members[2]["map"] = "Elwynn Forest"; wr5.sync_roster(frames=False)
n5 = redraws5(); wr5.fire(LEAD, "GROUP_ROSTER_UPDATE"); play(wr5, LEAD, 3)
check(gr5.PR.Get(cira5, "game.zone") == "Elwynn Forest" and redraws5() == n5,
      "redraw on change: Cira moving to another zone doesn't redraw Borin's panel (%d, %r)"
      % (redraws5() - n5, gr5.PR.Get(cira5, "game.zone")))
# A level-up: read from the game on the next tick, shown
wr5.members[1]["level"] = 21; wr5.sync_roster(frames=False)
n5 = redraws5(); play(wr5, LEAD, 0.6)
check(redraws5() > n5 and fr5.head.level.text == "Level 21",
      "redraw on change: Borin's level-up shows within one tick: %r" % fr5.head.level.text)
# A row arriving: Borin's gear breaks, his AllSet sends the new equipment row
before5 = shown_panel(wr5, LEAD)["rows"].get("Equipment/Durability")
wr5.g("Borin Stonehand").DURABILITY[1] = wr5.clients["Borin Stonehand"].table_from([0, 100])
wr5.fire("Borin Stonehand", "UPDATE_INVENTORY_DURABILITY")
n5 = redraws5(); play(wr5, LEAD, 31)
after5 = shown_panel(wr5, LEAD)["rows"].get("Equipment/Durability")
check(redraws5() > n5 and after5 != before5 and after5 == "Broken",
      "redraw on change: a new durability row shows on Durability: %r then %r" % (before5, after5))
n5, wc5 = redraws5(), gr5.WIDGET_CALLS; play(wr5, LEAD, 5)
check(redraws5() == n5 and gr5.WIDGET_CALLS == wc5, "redraw on change: and then rests (%d)" % (redraws5() - n5))
# The required list: the AddOns bar counts one more
req5 = shown_panel(wr5, LEAD)["bars"]["System/AddOns"][1]
wr5.require(LEAD, "DBM-Core")
n5 = redraws5(); play(wr5, LEAD, 0.6)
check(redraws5() > n5 and shown_panel(wr5, LEAD)["bars"]["System/AddOns"][1] == req5 + 1,
      "redraw on change: a required add-on added shows on the AddOns bar at once")
# A setting: the durability minimum moves where Durability turns red
n5 = redraws5()
wr5.rule(LEAD, "durability", True, min_=20); play(wr5, LEAD, 0.6)
check(redraws5() > n5, "redraw on change: the durability minimum redraws the panel")
# The side tabs: a player leaving takes their tab away
tabs_before5 = tabs5()
gone5 = wr5.members.pop(3)
wr5.known[key_of(gone5)] = gone5
wr5.sync_roster(); wr5.fire(LEAD, "GROUP_ROSTER_UPDATE"); play(wr5, LEAD, 1)
check("Dax Ironfoot" in tabs_before5 and tabs5() == [t for t in tabs_before5 if t != "Dax Ironfoot"],
      "redraw on change: Dax leaving takes his side tab away: %r %r" % (tabs_before5, tabs5()))
# A click (the bag window's outline) and a switch to another player always redraw
n5 = redraws5()
gr5.DEBUG_CLICK("Bags/Bags", 0, OLD)
check(redraws5() > n5 and gr5.DEBUG_ROW_SELECTED("Bags/Bags", OLD), "redraw on change: a click redraws at once (its outline)")
gr5.DEBUG_CLICK("Bags/Bags", 0, OLD)
gr5.PR.ShowDetailsPanel(cira5)
check(fr5.title.text == "Cira Moonwhisper", "redraw on change: another player's panel draws at once: %r" % fr5.title.text)
# Borin's own state while Cira's panel shows: no redraw (once the rows her panel asked for are here)
play(wr5, LEAD, 5)
wr5.members[1]["level"] = 22; wr5.sync_roster(frames=False)
n5 = redraws5(); play(wr5, LEAD, 3)
check(redraws5() == n5, "redraw on change: Borin's level-up doesn't redraw Cira's panel (%d)" % (redraws5() - n5))
gr5.PR.HideDetailsPanel()
n5 = redraws5(); play(wr5, LEAD, 3)
check(redraws5() == n5, "redraw on change: a closed panel draws nothing")

# ---------------------------------------------------------------------------------------------------------------------
# Keys (architecture https://claude.ai/artifact/8Zg2DoErYKfr3pUAiYe2cp, groups F and G of pull request 2): every plate
# and row is keyed by what it shows (a plate by its category, a row by its key in its category), so another player or
# a row coming or going above never hands one row's widgets to another; and motion on draws what motion off draws
# ---------------------------------------------------------------------------------------------------------------------
ROW_KEYS = """function()
    local f = AllSetDetailsPanel
    local out, seen = {}, {}
    for i, d in ipairs(f.drawn) do
        if i <= f.drawnCount then
            local name = d.kind == "cat" and ("cat " .. d.path) or (d.path .. "/" .. (d.obj.key:GetText() or ""))
            local id = tostring(d.obj)
            if seen[id] then out.twice = (out.twice or "") .. " " .. name end
            seen[id] = true
            out[name] = id
        end
    end
    return out
end"""


def row_keys(w):
    k = w.clients[LEAD].eval(ROW_KEYS)()
    return dict(k.items())


wk = World(details_party())
wk.check(LEAD)
open_panel(wk, LEAD, wk.guid(BORIN))
kb1 = row_keys(wk)
open_panel(wk, LEAD, wk.guid(CIRA))
kc = row_keys(wk)
open_panel(wk, LEAD, wk.guid(BORIN))
kb2 = row_keys(wk)
both = [k for k in kb1 if k in kc and k != "twice"]
check(not kb1.get("twice") and not kc.get("twice") and len(kb1) > 12,
      "keys: one widget per plate and row on the details panel (%d drawn)" % len(kb1))
check(kb1 == kb2 and len(both) > 10 and all(kb1[k] == kc[k] for k in both),
      "keys: another player's panel draws each row on the widget of its key, and back again on the same ones: %r"
      % [k for k in both if kb1[k] != kc[k]][:5])

PANEL_PICTURE = """function()
    local f = AllSetDetailsPanel
    local out = {}
    local function P(o) return o and table.concat({ tostring(o.shown), tostring(o.point), tostring(o.x), tostring(o.y),
                                                    tostring(o.w), tostring(o.h) }, ",") or "-" end
    for i = 1, f.drawnCount do
        local d = f.drawn[i]
        if d.kind == "row" then
            local l = d.obj
            out[#out + 1] = table.concat({ d.path, l.key:GetText() or "", P(l.key), l.value:GetText() or "", P(l.value),
                                           l.bar and l.bar.shown and (tostring(l.bar.text:GetText()) .. P(l.bar)) or "",
                                           P(l.stripe), P(l.frame), tostring(l.frame:GetAlpha()) }, ";")
        else
            out[#out + 1] = d.kind .. ";" .. tostring(d.path) .. ";" .. P(d.obj) .. ";" .. tostring(d.obj:GetAlpha())
        end
    end
    out[#out + 1] = "size " .. tostring(f.w) .. " " .. tostring(f.h) .. " " .. P(f.scroll)
    for _, b in ipairs(f.tabs) do out[#out + 1] = "tab " .. tostring(b.name) .. P(b) .. tostring(b:GetAlpha()) end
    return table.concat(out, "\\n")
end"""


def details_session(motion):
    sw = World(details_party())
    sg = sw.g(LEAD)
    sg.PR.SetSetting("motion", motion)
    sw.check(LEAD)
    open_panel(sw, LEAD, sw.guid(BORIN))
    # Borin's bags fill while his panel shows, then Cira's panel, then his again
    gb_ = sw.g(BORIN)
    gb_.BAGS[0].free = gb_.BAGS[0].free - 3; sw.fire(BORIN, "BAG_UPDATE_DELAYED")
    sw.run(5)
    shown_panel(sw, LEAD)
    open_panel(sw, LEAD, sw.guid(CIRA))
    sw.run(3)
    open_panel(sw, LEAD, sw.guid(BORIN))
    sw.run(3)
    shown_panel(sw, LEAD)
    # (since the details panel moves, PR 4) he walks into another zone, goes offline and comes back; your own panel
    # loses its reagent bag (a row that goes) and gets it back (a row that comes)
    sw.members[1]["map"] = "Elwynn Forest"; sw.sync_roster(frames=False)
    play(sw, LEAD, 3)
    sw.members[1]["online"] = False; roster_update(sw)
    play(sw, LEAD, 3)
    sw.members[1]["online"] = True; roster_update(sw)
    play(sw, LEAD, 3)
    open_panel(sw, LEAD, sw.guid(LEAD))
    ga_ = sw.g(LEAD)
    bag5_ = ga_.BAGS[5]
    ga_.BAGS[5] = None; sw.fire(LEAD, "BAG_UPDATE_DELAYED")
    play(sw, LEAD, 3)
    ga_.BAGS[5] = bag5_; sw.fire(LEAD, "BAG_UPDATE_DELAYED")
    play(sw, LEAD, 3)
    shown_panel(sw, LEAD)
    return sw.clients[LEAD].eval(PANEL_PICTURE)()


dpic_on, dpic_off = details_session(True), details_session(False)
check(dpic_on == dpic_off and dpic_on.count("\n") > 12,
      "motion on equals motion off: the same session draws the same details panel, widget by widget (%d drawn)"
      % (dpic_on.count("\n") + 1),
      "\n".join(a + "  |  " + b for a, b in zip(dpic_on.split("\n"), dpic_off.split("\n")) if a != b)[:600])

# ---------------------------------------------------------------------------------------------------------------------
# The details panel moves (value change animations, PR 4 of 4; architecture https://claude.ai/artifact/8Zg2DoErYKfr3pUAiYe2cp,
# groups D, F, H, J and K): opening and another player draw in place; a bar glides and its words count, frame by frame
# never past its target; the header flips; a row that goes keeps its place while it fades out, takes no mouse, is
# released and the rest closes up; a row that comes fades in; whatever reads the panel reads the target; motion off snaps
# ---------------------------------------------------------------------------------------------------------------------
dw = World(details_party())
for n_ in dw.clients:
    dw.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
dw.check(LEAD); dw.settle(); dw.run(70)
dg = dw.g(LEAD)
DP, DF, DM = dg.PR, dg.AllSetDetailsPanel, dg.PR.Motion
DB, DC = dw.guid(BORIN), dw.guid(CIRA)
starts_ = DM.starts
DP.ShowDetailsPanel(DB)
check(DP.MotionIdle() and DM.starts == starts_ and DF.shown,
      "details motion: opening the panel draws what it knows in place, nothing moves (%d started)" % (DM.starts - starts_))
play(dw, LEAD, 3)


def dframes(seconds, read, until=None):
    """The details panel frame by frame (1/60 s): read() after each frame; stops early once until() holds"""
    out = []
    for _ in range(int(seconds * 60)):
        play(dw, LEAD, 1 / 60, step=1 / 60)
        out.append(read())
        if until and until():
            break
    return out


def dline(cat, key):
    return DF.lineLists[cat].Get(DF.lineLists[cat], key)


def dtoward(vals, target, tol=1e-9):
    """Never moving away from the target, never past it (by more than tol: a place or size is drawn on whole screen
    pixels, Motion.Pixel, so it may round half a pixel either way), landing on it"""
    if not vals:
        return False
    first, up = vals[0], target >= vals[0]
    ok = all((b >= a - 1e-9) if up else (b <= a + 1e-9) for a, b in zip(vals, vals[1:]))
    within = all((first - tol <= v <= target + tol) if up else (target - tol <= v <= first + tol) for v in vals)
    return ok and within and abs(vals[-1] - target) < 1e-6


def drawn_rows():
    return [(r.key, r.text) for r in DF.DrawnRows(DF).values()]


# Borin's bags fill: the Bags bar glides, its words already say the new numbers and count to them (Counter)
bl = dline("Bags", "Bags")
dbar, dkey = bl.bar, bl.kBar
dtext0 = dbar.text.GetText(dbar.text)
gbd = dw.g(BORIN)
gbd.BAGS[0].free = gbd.BAGS[0].free - 6; dw.fire(BORIN, "BAG_UPDATE_DELAYED")
dframes(3, lambda: None, lambda: DM.Channel(DF, dkey, "fill") is not None)
dch = DM.Channel(DF, dkey, "fill")
check(dch is not None and dbar.text.GetText(dbar.text) != dtext0
      and dbar.text.GetText(dbar.text) == DM.Target(DF, dkey, "text"),
      "details motion: Borin's Bags bar glides to its new fill; its words already say the target (%r -> %r)"
      % (dtext0, dbar.text.GetText(dbar.text)))
check(DM.Channel(DF, dkey, "text") is not None and DM.Channel(DF, dkey, "text").mode == "count",
      "details motion: the Bags bar's words count to the new numbers (Counter)")
mid_rows = drawn_rows()
_, dtotal = dbar.GetMinMaxValues(dbar)
dfills = dframes(1.2, lambda: dbar.value, lambda: DM.Channel(DF, dkey, "fill") is None)
check(len(dfills) <= 0.75 * 60 and DM.Channel(DF, dkey, "fill") is None,
      "details motion: the bar lands within 0.65 s and a frame (%d frames)" % len(dfills))
check(dtoward(dfills, DM.Target(DF, dkey, "fill") * dtotal),
      "details motion: frame by frame the bar's fill only moves toward its target, never past it, and lands on it: %r"
      % [round(v, 2) for v in dfills[:6]])
dframes(1.5, lambda: None, lambda: DP.MotionIdle())
check(mid_rows == drawn_rows() and DP.MotionIdle(),
      "details readers: mid-glide the rows the tooltip checks read are the ones it lands on (the target)")

# Borin gets two talent points to spend (15 Dec 2026, calm-party-rows: Unspent talent points a bar): the bar glides to
# its unspent share and lands, its colour glides from green to red and its track lights up (24% to 62%), and so back
DP.ShowDetailsPanel(DB); play(dw, LEAD, 3)
ul = dline("Talents", "Unspent talent points")
ubar, ukey = ul.bar, ul.kBar
light0 = ubar.drawnLight
gbd.UNSPENT = 2; dw.fire(BORIN, "TRAIT_TREE_CURRENCY_INFO_UPDATED")
dframes(5, lambda: None, lambda: DM.Channel(DF, ukey, "fill") is not None)
_, utotal = ubar.GetMinMaxValues(ubar)
ulights = []
ufills = dframes(1.2, lambda: (ulights.append(ubar.drawnLight), ubar.value)[1],
                 lambda: DM.Channel(DF, ukey, "fill") is None and DM.Channel(DF, ukey, "light") is None)
check(ubar.text.GetText(ubar.text) == "2 unspent" and abs(light0 - 0.24) < 1e-6 and abs(ubar.drawnLight - 0.62) < 1e-6
      and dtoward(ufills, DM.Target(DF, ukey, "fill") * utotal) and dtoward(ulights, 0.62)
      and abs(ubar.r - 0.6) < 1e-6,
      "details motion: Unspent talent points glides to 2 of %d and lands red, its track lighting up from 24%% to 62%%: %r"
      % (utotal, [round(v, 2) for v in ulights[:6]]))
gbd.UNSPENT = 0; dw.fire(BORIN, "TRAIT_TREE_CURRENCY_INFO_UPDATED")
dframes(5, lambda: None, lambda: DM.Channel(DF, ukey, "fill") is not None)
dframes(1.5, lambda: None, lambda: DP.MotionIdle())
check(ubar.value == 0 and abs(ubar.drawnLight - 0.24) < 1e-6 and ubar.text.GetText(ubar.text) == "None",
      "details motion: spent again, the bar glides back to None, green and unlit")

# The header: Borin walks into another zone, his location flips (Flip-through), the font string holds the target
dw.members[1]["map"] = "Elwynn Forest"; dw.sync_roster(frames=False)
dframes(3, lambda: None, lambda: DM.Channel(DF, "head zone", "text") is not None)
zch = DM.Channel(DF, "head zone", "text")
check(zch is not None and zch.mode == "flip" and DF.sub2.GetText(DF.sub2) == "Elwynn Forest",
      "details motion: the location flips to the new zone, the line already holding it (%r)" % DF.sub2.GetText(DF.sub2))
dframes(2, lambda: None, lambda: DP.MotionIdle())

# Another player (a side tab): drawn in place, nothing starts; and back
starts_ = DM.starts
ctab = next(t for t in DF.tabs.values() if t.shown and t.guid == DC)
ctab.sc.OnClick(ctab, "LeftButton")
check(DF.guid == DC and DP.MotionIdle() and DM.starts == starts_,
      "details motion: another player's panel (a side tab) is drawn in place, nothing moves (%d started)"
      % (DM.starts - starts_))
btab = next(t for t in DF.tabs.values() if t.shown and t.guid == DB)
btab.sc.OnClick(btab, "LeftButton")
check(DF.guid == DB and DM.starts == starts_, "details motion: and back, in place")

# The whisper invite (Holger, 16 Dec 2026, project files whisper-invite/decision.md): without AllSet, the header's third
# line reads "No AllSet" in the muted grey, placed like the lines above (empty until then); it is a click, lit like a
# quest line, that opens your chat box with a whisper asking that player to install AllSet. Its hover: the name, "No
# AllSet" and the click hint. When they install AllSet, the line flips to their readiness phrase (Motion).
DD = dw.guid(DAX)
DP.ShowDetailsPanel(DD); play(dw, LEAD, 1)
dinv = DF.head.invite
dtext = DF.sub3.GetText(DF.sub3)
check(DF.guid == DD and dtext == "No AllSet" and DF.sub3.shown and dinv.shown and not DF.sub3Hover.shown
      and dinv.point == ("TOP" if DF.sub3.justifyH == "CENTER" else "TOPLEFT")
      and 10 < dinv.w <= DF.sub3.GetStringWidth(DF.sub3) + 1,
      "whisper invite: Dax's details panel reads No AllSet on its third line, a click over its words %r"
      % ((dtext, DF.sub3.shown, DF.sub3.justifyH, dinv.shown, DF.sub3Hover.shown, dinv.point),))
check(DP.TextColor(dtext, DF.sub3.GetTextColor(DF.sub3)) is not None
      and tuple(round(x, 2) for x in DF.sub3.GetTextColor(DF.sub3)[:3]) == (0.62, 0.62, 0.62),
      "whisper invite: No AllSet in the header's muted grey %r" % (DF.sub3.GetTextColor(DF.sub3),))
dg.HIDE_TIPS()
dinv.sc.OnEnter(dinv)
dlines = list(dg.SHOWN_TIP().lines.values())
check(dlines == [DAX, " ", "No AllSet", " ", 'Click "No AllSet": your chat box opens with a whisper asking Dax to install AllSet.']
      and DP.MouseLight(dinv) == "line",
      "whisper invite: its hover the name, No AllSet and the click hint; lit like a quest line %r" % (dlines,))
dinv.sc.OnLeave(dinv)
nbox = len(list(dg.CHAT_BOX.values()))
nsent = (len(dw.outbox), len(dw.chat), len(dw.prints(LEAD)))
dinv.sc.OnMouseDown(dinv, "LeftButton"); dinv.sc.OnMouseUp(dinv, "LeftButton")
dbox = list(dg.CHAT_BOX.values())[nbox:]
check(dbox == ["/w %s %s" % (DP.Get(DD, "game.name"), DP.WHISPER_INVITE)]
      and (len(dw.outbox), len(dw.chat), len(dw.prints(LEAD))) == nsent,
      "whisper invite: a click on the details panel's No AllSet opens your chat box with the whisper, sends nothing %r"
      % (dbox,))
# Dax installs AllSet: the third line flips (Motion) to his readiness phrase, the click goes
dw.members[3]["addon"] = True
add_client(dw, DAX)
dw.fire(DAX, "PLAYER_ENTERING_WORLD", True, False)
dframes(6, lambda: None, lambda: DM.Channel(DF, "head phrase", "text") is not None)
pch = DM.Channel(DF, "head phrase", "text")
check(pch is not None and pch.mode == "flip",
      "details motion: No AllSet flips to the readiness phrase once Dax has AllSet (%r)" % (pch and pch.mode,))
dframes(4, lambda: None, lambda: DP.MotionIdle())
check(DP.State(DD) == "installed" and DF.sub3.GetText(DF.sub3) != "No AllSet" and not dinv.shown,
      "whisper invite: gone once Dax has AllSet, the phrase in its place (%r)" % DF.sub3.GetText(DF.sub3))
DP.ShowDetailsPanel(DB); play(dw, LEAD, 2)

# A row that goes and comes: your own reagent bag taken off. Its row keeps its place while it fades out, takes no
# mouse and is no longer one of the rows read; then it is released and the window closes up; put back, it fades in
# (a screen tall enough for one column: in two, the Equipment column is the taller one and sets the window's height)
dg.UIParent.h = 2000
DP.ShowDetailsPanel(dw.guid(LEAD)); play(dw, LEAD, 2)
rl = dline("Bags", "Reagent Bag")
check(rl is not None and rl.frame.shown, "details motion: your Reagent Bag row is drawn")
h0 = DF.h
ga = dw.g(LEAD)
bag5 = ga.BAGS[5]
ga.BAGS[5] = None; dw.fire(LEAD, "BAG_UPDATE_DELAYED")
dframes(3, lambda: None, lambda: DF.lineLists["Bags"].State(DF.lineLists["Bags"], "Reagent Bag") == "leaving")
ghost_ok = (DF.lineLists["Bags"].State(DF.lineLists["Bags"], "Reagent Bag") == "leaving" and rl.frame.shown
            and (rl.bar.tip is None) and not (rl.keyHover and rl.keyHover.shown)
            and all(k != "Reagent Bag" for k, _ in drawn_rows()))
check(ghost_ok, "details motion: a row that goes keeps its place, takes no mouse, and is no longer one of the rows read")
ralpha = dframes(1, lambda: dg.rawget(rl.frame, "alpha") if dg.rawget(rl.frame, "alpha") is not None else 1,
                 lambda: not rl.frame.shown)
check(ralpha and min(ralpha) < 0.5 and dtoward([a for a in ralpha if a is not None and a > 0] or [0], 0) is not None
      and all(b <= a + 1e-9 for a, b in zip(ralpha, ralpha[1:])),
      "details motion: it fades out (%r)" % [round(a, 2) for a in ralpha[:5]])
dframes(2, lambda: None, lambda: not rl.frame.shown)
hs = dframes(2, lambda: DF.h, lambda: DP.MotionIdle() and DM.Channel(DF, "window", "h") is None)
check(not rl.frame.shown and DF.h < h0 and dtoward([h0] + hs, DF.h),
      "details motion: then it is released and the window glides shorter (%.0f -> %.0f)" % (h0, DF.h))
ga.BAGS[5] = bag5; dw.fire(LEAD, "BAG_UPDATE_DELAYED")
dframes(3, lambda: None, lambda: dline("Bags", "Reagent Bag") is not None)
rn = dline("Bags", "Reagent Bag")
fin = dframes(1, lambda: dg.rawget(rn.frame, "alpha") if dg.rawget(rn.frame, "alpha") is not None else 1,
              lambda: DP.MotionIdle())
check(rn is not None and fin and fin[0] < 0.5 and fin[-1] == 1 and dtoward(fin, 1),
      "details motion: put back, the row fades in from nothing (%r)" % [round(a, 2) for a in fin[:4]])
dframes(2, lambda: None, lambda: DP.MotionIdle())
check(abs(DF.h - h0) < 1e-6, "details motion: and the window is as tall as before (%.0f, %.0f)" % (DF.h, h0))
dg.UIParent.h = 900

# The repair hammer (Holger, 9 Dec 2026): Borin's chest worn to 40% while his panel is open: its hammer fades in and
# lands; repaired, it fades out
HAM = """function()
    local out = {}
    for _, l in pairs(AllSetDetailsPanel.lineLists["Equipment"].items) do
        for i, c in ipairs(l.dollCells or {}) do
            if c.shown and c.hammer then out[#out + 1] = rawget(c.hammer, "alpha") or 1 end
        end
    end
    return out
end"""
ham = dw.clients[LEAD].eval(HAM)
DP.ShowDetailsPanel(DB); play(dw, LEAD, 2)
h_before = list(ham().values())
gbd.DURABILITY[5] = dw.clients[BORIN].table_from([40, 100]); dw.fire(BORIN, "UPDATE_INVENTORY_DURABILITY")
dframes(5, lambda: None, lambda: max(list(ham().values()) or [0]) > 0)
hin = dframes(2, lambda: max(list(ham().values()) or [0]), lambda: DP.MotionIdle())
check(max(h_before or [0]) == 0 and hin and hin[0] < 1 and hin[-1] == 1 and dtoward(hin, 1),
      "details motion: a worn chest's hammer fades in and lands (%r)" % [round(a, 2) for a in hin[:4]])
gbd.DURABILITY[5] = dw.clients[BORIN].table_from([100, 100]); dw.fire(BORIN, "UPDATE_INVENTORY_DURABILITY")
dframes(5, lambda: None, lambda: max(list(ham().values()) or [0]) < 1)
hout = dframes(2, lambda: max(list(ham().values()) or [0]), lambda: DP.MotionIdle())
check(hout and hout[-1] == 0 and dtoward(hout, 0), "details motion: repaired, it fades out (%r)" % [round(a, 2) for a in hout[:4]])

# Closed mid-way: everything lands at once
DP.ShowDetailsPanel(DB); play(dw, LEAD, 2)
bl = dline("Bags", "Bags")
dbar, dkey = bl.bar, bl.kBar
gbd.BAGS[0].free = gbd.BAGS[0].free + 3; dw.fire(BORIN, "BAG_UPDATE_DELAYED")
dframes(3, lambda: None, lambda: DM.Channel(DF, dkey, "fill") is not None)
dmoving = DM.Channel(DF, dkey, "fill") is not None
DP.HideDetailsPanel()
_, dtotal = dbar.GetMinMaxValues(dbar)
check(dmoving and DM.Channel(DF, dkey, "fill") is None and abs(dbar.value - DM.Target(DF, dkey, "fill") * dtotal) < 1e-6,
      "details motion: closing the panel mid-glide lands everything on its target")

# Motion off: the same change snaps, through the same code
DP.SetSetting("motion", False)
DP.ShowDetailsPanel(DB); play(dw, LEAD, 2)
starts_ = DM.starts
dwas = dbar.text.GetText(dbar.text)
gbd.BAGS[0].free = gbd.BAGS[0].free - 2; dw.fire(BORIN, "BAG_UPDATE_DELAYED")
play(dw, LEAD, 4, step=1 / 30)
_, dtotal = dbar.GetMinMaxValues(dbar)
check(dbar.text.GetText(dbar.text) != dwas and DM.starts == starts_ and DP.MotionIdle()
      and abs(dbar.value - DM.Target(DF, dkey, "fill") * dtotal) < 1e-6,
      "details motion off: a change snaps, nothing starts (%d started)" % (DM.starts - starts_))
DP.SetSetting("motion", True)


# ---------------------------------------------------------------------------
# The pointer's light on it (pointer_light.py)
# ---------------------------------------------------------------------------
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


# ---------------------------------------------------------------------------
# Open during a fight (combat_refresh.py): it stays, and shows what changed once the fight is over; an error in its look
# doesn't stop the next one
# ---------------------------------------------------------------------------
for secret_ in (True, "names"):
    wq = World(details_party())
    for m_ in wq.members:
        m_["no_fps"] = m_["no_net"] = True
    wq.slash(LEAD, ""); wq.run(20)
    gq = wq.g(LEAD)
    open_panel(wq, LEAD, wq.guid(BORIN))
    play(wq, LEAD, 2)
    gq.COMBAT, gq.SECRET_UNITS = True, secret_
    wq.fire(LEAD, "PLAYER_REGEN_DISABLED")
    wq.members[1]["level"] = 21; wq.sync_roster(frames=False)
    play(wq, LEAD, 120)
    check(gq.AllSetDetailsPanel.shown, "details panel, %r hidden: still open in the fight" % (secret_,))
    gq.COMBAT, gq.SECRET_UNITS = False, None
    wq.fire(LEAD, "PLAYER_REGEN_ENABLED")
    play(wq, LEAD, 3)
    now21 = gq.AllSetDetailsPanel.head.level.text
    wq.members[1]["level"] = 22; wq.sync_roster(frames=False)
    play(wq, LEAD, 2)
    check(gq.AllSetDetailsPanel.shown and now21.endswith("21") and gq.AllSetDetailsPanel.head.level.text.endswith("22"),
          "details panel, %r hidden: after the fight it shows the new level and goes on refreshing: %r" % (secret_, now21))
cl = wq.clients[LEAD]
cl.execute("TICKED = 0; AllSetDetailsPanel.Tick = function() TICKED = TICKED + 1; error('tick failed') end")
play(wq, LEAD, 3)
check(cl.eval("TICKED") >= 4, "an error in the details panel's tick doesn't stop the next ones: %r" % cl.eval("TICKED"))

# ---------------------------------------------------------------------------
# The character sheet's button, off by default (buttons_tabs.py), and what no longer opens it
# ---------------------------------------------------------------------------
p37b = party()[:3]
p37b[0]["character_button"] = True      # the character sheet button is off by default
w37 = World(p37b)
g37 = w37.g(LEAD)
# 42b. The character sheet: an AllSet button at the bottom left of the paper doll (across from Pawn's at the bottom
# right); a click opens your own details panel next to the character window, and checks nothing
wdf = World([dict(name=SOLO, cls="MAGE", addon=True, level=20)])
check(wdf.g(SOLO).PR.CharacterButton() is None and wdf.g(SOLO).AllSetCharacterButton is None
      and True,
      "character sheet: no AllSet button by default (the side tab opens the panel), no error")
wdf.g(SOLO).PR.SetSetting("characterButton", True)
wdf.g(SOLO).PR.UpdateCharacterButton()
check(wdf.g(SOLO).PR.CharacterButton() is not None, "character sheet: the button is made when characterButton is saved as true")
cb = g37.PR.CharacterButton()
check(cb is not None and w37.clients[LEAD].eval("AllSetCharacterButton.parent == PaperDollItemsFrame"),
      "character sheet: the button is on the frame of the item slots, above Forever's character model, after login")
check(cb.point == "TOPLEFT" and w37.clients[LEAD].eval("AllSetCharacterButton.rel == CharacterWristSlot")
      and cb.relPoint == "BOTTOMLEFT" and cb.x == -6 and cb.y == -18 and cb.h == 24,
      "character sheet: bottom left, below the left slot column, where Pawn's goes on the left, as tall as Pawn's")
wpd = World([dict(name=SOLO, cls="MAGE", addon=True, level=20, character_button=True, no_items_frame=True)])
check(wpd.clients[SOLO].eval("AllSetCharacterButton.parent == PaperDollFrame"),
      "character sheet: on the paper doll itself when the game has no frame for the item slots")
check(cb.icon.tex == "Interface\\AddOns\\AllSet\\Media\\AllSet" and cb.label.text == "AllSet" and cb.w >= 48,
      "character sheet: AllSet's icon and its name, wide enough for both")
cb.sc.OnEnter(cb)
check(list(g37.SHOWN_TIP().lines.values()) == ["AllSet", " ", "Click  Your details panel"],
      "character sheet: tooltip: %r" % list(g37.SHOWN_TIP().lines.values()))
g37.PR.HideDetailsPanel()
g37.PR.SetSetting("detailsPos", None)
sent37 = len(w37.sent)
g37.NOW = w37.now
cb.sc.OnClick(cb, "LeftButton")
w37.deliver(); w37.run(4)
dp37 = g37.AllSetDetailsPanel
check(shown_panel(w37, LEAD)["name"] == LEAD and len(w37.sent) == sent37,
      "character sheet: a click opens your own details panel only and checks nothing")
check(dp37.point == "TOPLEFT" and w37.clients[LEAD].eval("AllSetDetailsPanel.rel == CharacterFrame.ModeTabs")
      and dp37.relPoint == "TOPRIGHT", "character sheet: the details panel opens right of the character window's side tabs")
w37.clients[LEAD].execute("CB_BEFORE = PR.CharacterButton()")
w37.fire(LEAD, "PLAYER_LOGIN")
check(w37.clients[LEAD].eval("PR.CharacterButton() == CB_BEFORE"), "character sheet: one button, not a new one per login")
wcs = World([dict(name=SOLO, cls="MAGE", addon=True, level=20, character_button=True, no_character_sheet=True)])
check(wcs.g(SOLO).PR.CharacterButton() is None and wcs.g(SOLO).AllSetCharacterButton is None,
      "character sheet: a client without it gets no button and no error")
wnt = World([dict(name=SOLO, cls="MAGE", addon=True, level=20, character_button=True, side_tabs=0)])
bnt = wnt.g(SOLO).PR.CharacterButton()
bnt.sc.OnClick(bnt, "LeftButton")
check(wnt.clients[SOLO].eval("AllSetDetailsPanel.rel == CharacterFrame"),
      "character sheet: without side tabs, the details panel opens right of the character window")

g37.PR.HideDetailsPanel()
mb = g37.PR.MinimapButton()
mb.sc.OnClick(mb, "LeftButton")
w37.clients[LEAD].execute("CharacterFrame.sc.OnShow(CharacterFrame)")
ct = g37.PR.CharacterTab()
g37.PR.HidePartyPanel()
ct.sc.OnClick(ct, "LeftButton")
check(g37.AllSetPartyPanel.shown and not g37.AllSetDetailsPanel.shown,
      "neither the minimap button nor the character window's tab opens it any more (Holger, 22 and 23 Dec 2026)")

# ---------------------------------------------------------------------------
# Beside the party panel (party_panel.py): one watch for both, whose bag window it is, which of the two is in front
# ---------------------------------------------------------------------------
def watches(w, start, sender=LEAD):
    return [wire(m)[1] for s_, m, _ in w.sent[start:] if s_ == sender and m.startswith("W;")]


def beside_the_party_panel(shown=True):
    w = World([dict(m, quests=[(135, 18, False)]) for m in party()])
    for n_ in w.clients:
        w.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
    play(w, LEAD, 70, step=1)
    if shown:
        w.g(LEAD).PR.ShowPartyPanel()
        play(w, LEAD, 6)
    return w


w = beside_the_party_panel()
g, B, C = w.g(LEAD), w.guid(BORIN), w.guid(CIRA)
P, pf = g.PR, g.AllSetPartyPanel
P.ShowDetailsPanel(B); play(w, LEAD, 2)
start = len(w.sent)
play(w, LEAD, 31, step=1)
ws = watches(w, start)
# 31 s can hold a renewal and the next (30 s apart): each is one W naming both panels' players, never one per panel
check(1 <= len(ws) <= 2 and all(x["ids"] == B[-8:] + C[-8:] for x in ws), "watch: both panels open, one W for both: %r" % ws)
P.HideDetailsPanel(); play(w, LEAD, 1)
bags = pf.columns[2].bags
bags.sc.OnMouseUp(bags, "LeftButton"); play(w, LEAD, 1)
bw = P.bagWindow
check(bw is not None and bw.shown and w.clients[LEAD].eval("PR.bagWindow.host == AllSetPartyPanel") and P.BagWindowShows(P.BAG_WINDOW_ALL, pf, B),
      "windows: the Bags bar of Borin's column opens his bag window, beside the party panel, every bag of his in it")
P.ShowDetailsPanel(C); play(w, LEAD, 1)
P.ToggleBagWindow("", P.detailsPanel); play(w, LEAD, 1)
check(w.clients[LEAD].eval("PR.bagWindow.host == PR.detailsPanel") and P.BagWindowShows("", P.detailsPanel) and not P.BagWindowShows(P.BAG_WINDOW_ALL, pf, B),
      "windows: the details panel's Bags row takes the bag window beside the details panel")
P.HideDetailsPanel(); play(w, LEAD, 1)
check(not bw.shown, "windows: closing the details panel closes its bag window")
# Another player's tab (network.py has the rest of the watch): one W names Cira, Borin's lease ends at once
P.HidePartyPanel(); P.ShowDetailsPanel(B); play(w, LEAD, 2)
gb_, gc_ = w.g(BORIN), w.g(CIRA)
check(gb_.PR.Watched() and not gc_.PR.Watched(), "watch: the details panel on Borin alone: only he is watched")
start = len(w.sent)
P.ShowDetailsPanel(C); play(w, LEAD, 1)
ws = watches(w, start)
check(len(ws) == 1 and ws[0]["ids"] == C[-8:] and not gb_.PR.Watched() and gc_.PR.Watched(),
      "watch: switching to Cira's tab is one W; Borin's lease ends at once, Cira's starts: %r" % ws)
P.HideDetailsPanel(); play(w, LEAD, 1)

zw = beside_the_party_panel(shown=False)
zg = zw.g(LEAD)
ZP, ZD = zg.AllSetPartyPanel, zg.AllSetDetailsPanel


def strata():
    # each panel's own and its deepest layers' (the title layer, the party panel's cells), as the game takes them
    return (ZD.GetFrameStrata(ZD), ZD.titleLayer.GetFrameStrata(ZD.titleLayer),
            ZP.GetFrameStrata(ZP), ZP.cellLayer.GetFrameStrata(ZP.cellLayer))


check(strata() == ("DIALOG",) * 4, "panels: a panel alone is on DIALOG, as before: %r" % (strata(),))
zg.PR.ShowOwnDetailsPanel()
zg.PR.ShowPartyPanel()
check(strata() == ("HIGH", "HIGH", "DIALOG", "DIALOG"),
      "panels: the party panel opened last is in front, every layer of it; the details panel behind: %r" % (strata(),))
zg.PR.ShowOwnDetailsPanel()
check(strata() == ("DIALOG", "DIALOG", "HIGH", "HIGH"),
      "panels: the details panel opened again comes to the front: %r" % (strata(),))
# a press on the party panel's close button (a child that takes the press itself) brings the party panel forward
zg.MOUSE_OVER = ZP.close
zw.fire(LEAD, "GLOBAL_MOUSE_DOWN", "LeftButton")
check(strata() == ("HIGH", "HIGH", "DIALOG", "DIALOG"),
      "panels: a press anywhere on the panel behind brings it to the front: %r" % (strata(),))
zw.fire(LEAD, "GLOBAL_MOUSE_DOWN", "LeftButton")
check(strata() == ("HIGH", "HIGH", "DIALOG", "DIALOG"), "panels: a press on the panel in front changes nothing")
zg.MOUSE_OVER = None
zw.fire(LEAD, "GLOBAL_MOUSE_DOWN", "LeftButton")
check(strata() == ("HIGH", "HIGH", "DIALOG", "DIALOG"), "panels: a press beside both changes nothing")
# a hidden panel under the pointer doesn't come forward
zg.PR.HideDetailsPanel()
zg.MOUSE_OVER = ZD.titleLayer
zw.fire(LEAD, "GLOBAL_MOUSE_DOWN", "LeftButton")
check(ZP.GetFrameStrata(ZP) == "DIALOG", "panels: a closed panel under the pointer stays behind")
# the bag window goes with the panel it was opened from
zg.PR.ShowOwnDetailsPanel()
BW = zg.AllSetBagWindow
zg.PR.ToggleBagWindow("", ZP, zw.guid(LEAD))
check(BW.GetFrameStrata(BW) == "DIALOG" and ZP.GetFrameStrata(ZP) == "DIALOG" and ZD.GetFrameStrata(ZD) == "HIGH",
      "panels: opening the party panel's bag window brings the party panel and it to the front: %r"
      % ((BW.GetFrameStrata(BW), ZP.GetFrameStrata(ZP), ZD.GetFrameStrata(ZD)),))
zg.MOUSE_OVER = ZD.titleLayer
zw.fire(LEAD, "GLOBAL_MOUSE_DOWN", "LeftButton")
check(BW.GetFrameStrata(BW) == "HIGH" and ZD.GetFrameStrata(ZD) == "DIALOG",
      "panels: a press on the details panel sends the party panel's bag window behind with it")
zg.MOUSE_OVER = BW
zw.fire(LEAD, "GLOBAL_MOUSE_DOWN", "LeftButton")
check(BW.GetFrameStrata(BW) == "DIALOG" and ZP.GetFrameStrata(ZP) == "DIALOG" and ZD.GetFrameStrata(ZD) == "HIGH",
      "panels: a press on the bag window brings it and the panel it was opened from to the front")
zg.MOUSE_OVER = None
