"""The details panel: header, paper doll, wear & tear, bars' tooltips, bag and talent windows, redraws

Run alone: python tests/run_tests.py details_panel   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403


def logged_in(w, *names):
    """The members named (every member when none is) log in, and the world goes on for 4 seconds"""
    for n_ in names or w.clients:
        w.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
    w.run(4)
    return w


def own_level(w, member, level):
    """The member's own game says the player is at `level`, every other unit at 1"""
    w.g(member).PR.GameAPI.UnitLevel = w.clients[member].eval(
        "function(u) if u == 'player' then return %d end return 1 end" % level)


# ---------------------------------------------------------------------------
# 47. The details panel: what a player needs to know, from the cache, without sources, ages or versions. The minimap
# button opens it.
# ---------------------------------------------------------------------------


w47 = logged_in(World(details_party()), LEAD, "Borin Stonehand")
w47.check(LEAD)
g47 = w47.g(LEAD)
o = click_minimap(w47, LEAD)
dp = w47.details(LEAD)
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
DETAILS = ["System", "Talents", "Bags", "Consumables", "Quests", "Equipment"]
check([x.split(":")[0] for x in dp["groups"]] == DETAILS, "details: six categories in order, System (AddOns until 7 Dec "
      "2026) on top (Holger, 4 Dec 2026), Quests after Consumables (Holger, 7 Dec 2026): %r" % dp["groups"])
check(dp["groups"][0] == "System: AddOns = 1/1; Framerate = Measuring...; Network = Measuring...",
      "details: AllSet alone, nothing else required: AddOns 1/1; framerate and network before their first 15 s: %r"
      % dp["groups"][0])
check(dp["groups"][1] == "Talents: Unspent talent points = None; Spells to learn = No trainer visit seen; "
      "Weapon skills = 0/7" and dp["bars"].get("Talents/Unspent talent points") == (0, 12, (0.38, 0.56, 0.22)),
      "details: no unspent talent points: None, an empty green bar of the 12 points level 21 gives: %r %r"
      % (dp["groups"][1], dp["bars"].get("Talents/Unspent talent points")))
# No empty band under Unspent talent points (Holger, 8 Dec 2026, 229 look fix 13): the test client measured the key at
# 5.5 px a character, so "Unspent talent points" (21 characters, 110 px wide) wrapped into two lines and the row ran 12 px
# tall; the game draws it on one line
tall_ = w47.clients[LEAD].eval("(function() local n = 0; for _, l in ipairs(AllSetDetailsPanel.lines) do "
                               "if l.key:IsShown() and (l.rowH or 0) > 12 and not l.bar and not l.doll "
                               "then n = n + 1 end end; return n end)()")
check(tall_ == 0, "details: every text row of the panel is one line tall, Unspent talent points too: %r rows" % tall_)
check(dp["groups"][2] == "Bags: Bags = 24/36 used; Reagent Bag = 2/6 used",
      "details: Bags: free / all slots, bag space only: " + dp["groups"][2])
# Consumables (Holger, 3 Dec 2026): food, drinks and potions together, the game's own word for them
# No Plain food since 7 Dec 2026 (Holger: "we will, from now on, only count buff foods")
check(dp["groups"][3] == "Consumables: Buff food = 51 left; Drinks = 0 left; "
      "Healing potions = 2 left; Mana potions = 13 left; Others = No class reagent"
      and dp["textColors"].get("Consumables/Others") == (0.66, 0.66, 0.66),
      "details: Consumables: buff food, drinks, health and mana potions left, no plain food; a Paladin's Others: No class "
      "reagent in grey (15 Dec 2026, calm-party-rows): " + dp["groups"][3])
GREEN, YELLOW, RED = (0.38, 0.56, 0.22), (0.68, 0.54, 0.15), (0.6, 0.17, 0.14)
NEUTRAL = (0.353, 0.333, 0.306)  # warm grey #5a554e (Holger, 15 Dec 2026, calm-party-rows round 13; blue-tinted gun metal #66737f from 8 Dec 2026, light gun metal #8a99a4, gun metal, then 45% grey before)
QUEST_TAIL = (0.4, 0.45, 0.5)   # the Quest log's quests not yet ready: blue-tinted gun metal
# a grade in a tooltip's words: the text colours (PR.GRADE_TEXT; the bars' colours, too dark for words since 8 Dec 2026)
GREEN_TEXT, RED_TEXT = (0.25, 0.9, 0.25), (1, 0.3, 0.3)
check(dp["groups"][4] == "Quests: Quest log = 0/35",
      "details: Quests: nothing in the quest log: 0 ready of the 35 it holds: " + dp["groups"][4])
check({k: v for k, v in dp["bars"].items() if not k.startswith("Equipment/")} == {"Bags/Bags": (24, 36, GREEN), "Bags/Reagent Bag": (2, 6, NEUTRAL),
                     "Consumables/Buff food": (10, 10, GREEN),
                     "Consumables/Drinks": (0, 20, RED), "Consumables/Healing potions": (2, 5, YELLOW),
                     "Consumables/Mana potions": (5, 5, GREEN), "System/AddOns": (1, 1, GREEN),
                     "Quests/Quest log": (0, 35, NEUTRAL), "Talents/Weapon skills": (0, 7, GREEN),
                     "Talents/Unspent talent points": (0, 12, GREEN), "Talents/Spells to learn": (0, 1, NEUTRAL),
                     "System/Framerate": (0, 1, NEUTRAL), "System/Network": (0, 1, NEUTRAL)},
      "details: a fuller bar is a fuller bag (Holger's user test, 3 Dec 2026): bags filled by used slots, the text "
      "the used ones too (23 Dec 2026: it said free under a bar of used); buff food by what is left up to 10, drinks up to 20, potions up to 5; Unspent talent points of the "
      "points the level gives; no trainer visit and Measuring... an empty grey bar: %r" % dp["bars"])
# The colours come from grades (Grades.lua, the rules layer); the panel only turns good, warn, bad into green, yellow, red
GRADE_RGB = {"good": GREEN, "warn": YELLOW, "bad": RED}
# No bar of the Consumables has a striped tail (Plain food's, the buff food it counted, went with it on 7 Dec 2026)
check(dp["tails"] == {}, "details: no Consumables bar has a striped tail: %r" % dp["tails"])
# Every colour edge, from the pyramid (docs/readiness/pyramid.html): rule_edges.py
# The bars of 15 Dec 2026 (calm-party-rows), unit by unit: where each is full (Framerate 60 fps, Network 600 ms, Spells
# to learn and Buff food 10 left; drinks, pet food and potions as before), the points a level gives (level - 9, at least the unspent ones), how
# lit a track is (yellow and red 62%, green 24%, no grade 68% of its grey) and the track's colour over the ground
check([g47.PR.GradeFull(k) for k in ("framerate", "network", "spells", "buffFood", "drinks", "petFood", "healthPotions", "manaPotions")]
      == [60, 600, 10, 10, 20, 20, 5, 5],
      "bars: Framerate full at 60 fps, Network at 600 ms, Spells to learn and Buff food at 10 left, Drinks and Pet food "
      "at 20, potions at 5: %r" % [g47.PR.GradeFull(k) for k in ("framerate", "network", "spells", "buffFood", "drinks",
                                                                 "petFood", "healthPotions", "manaPotions")])
_tg = w47.guid("Borin Stonehand")
check(g47.PR.TalentPointsGiven(_tg, 0) == 11 and g47.PR.TalentPointsGiven(_tg, 2) == 11
      and g47.PR.TalentPointsGiven("no such player", 3) == 3 and g47.PR.TalentPointsGiven("no such player", 0) == 1,
      "bars: Unspent talent points of the points level 20 gives (11); with no level known, the unspent ones fill it")
_bl = [g47.PR.BarLight(c) for c in (g47.PR.GRADE_BAR.good, g47.PR.GRADE_BAR.warn, g47.PR.GRADE_BAR.bad,
                                     g47.PR.BAR_NEUTRAL)]
check([round(l, 2) for l, _ in _bl] == [0.24, 0.62, 0.62, 0.68] and [gr for _, gr in _bl] == [True, True, True, False],
      "bars: a green track unlit (24%%), a yellow or red one lit (62%%), one with no grade 68%% of its grey: %r" % (_bl,))
_tr = tuple(round(x, 3) for x in g47.PR.BarTrack(w47.clients[LEAD].table_from([1, 0, 0.5]), 0.5).values())
check(_tr == (0.521, 0.019, 0.268), "bars: a track is its colour at its light over the ground #0b0a09: %r" % (_tr,))
_TT = g47.LOAD_TESTS()
# a Bags bar's text counts what its fill counts: 26 used of 44 is "26/44 used"; the old "18/44 free" text under that bar is a fault
check(_TT.BarFault("26/44 used", 0, 44, 26) is None and _TT.BarFault("18/44 used", 0, 44, 26) is not None
      and _TT.BarFault("18/44 free", 0, 44, 26) is not None,
      "details: a bag bar's fill must be the number its text names, used slots")
check(_TT.BarFault("41 fps", 0, 60, 41) is None and _TT.BarFault("85 ms", 0, 600, 85) is None
      and _TT.BarFault("700 ms", 0, 600, 600) is None and _TT.BarFault("2 unspent", 0, 11, 2) is None
      and _TT.BarFault("12, 2 new", 0, 10, 10) is None and _TT.BarFault("2", 0, 10, 2) is None
      and _TT.BarFault("Measuring...", 0, 1, 0) is None and _TT.BarFault("Seeds from level 20", 0, 1, 0) is None
      and _TT.BarFault("41 fps", 0, 60, 60) is not None and _TT.BarFault("2 unspent", 0, 11, 0) is not None,
      "self test rule: the new bars' words read against their fill, a wrong fill is a fault")
# The UI works with no rules (the layer rule): without grades every bar is neutral grey, every value white, no scale
_c47 = w47.clients[LEAD]
# (taking the file out while the panel is open changes no state, so the panel is redrawn by hand, as opening it does)
_c47.execute("_G.SAVED_GRADE, _G.SAVED_SCALE = PR.Grade, PR.GradeScale; PR.Grade, PR.GradeScale = nil, nil; "
             "PR.detailsPanel.Refresh()")
_dn = w47.details(LEAD)
_nobars = {k: v[2] for k, v in _dn["bars"].items() if k != "Talents/Weapon skills"}   # always green
check(_nobars and all(c == NEUTRAL for c in _nobars.values())
      and _dn["textColors"] == {"Consumables/Others": (0.66, 0.66, 0.66)},
      "grades: without Grades.lua the panel still draws, every graded bar the grey of no grade, no text coloured: %r %r"
      % (_nobars, _dn["textColors"]))
_tn = _c47.eval('DEBUG_HOVER("Consumables/Drinks", "bar", "AllSetDetailsPanel", true)')
check(_tn is not None and tip_scale(g47) is None,
      "grades: without Grades.lua a bar's tooltip has no colour scale")
_c47.execute("HIDE_TIPS()")
_c47.eval('DEBUG_HOVER("Equipment/", -5, "AllSetDetailsPanel", true)')
check(tip_scale(g47) is None, "grades: without Grades.lua an item's hover has no scale either (one scale, from the grades)")
_c47.execute("HIDE_TIPS(); PR.Grade, PR.GradeScale = _G.SAVED_GRADE, _G.SAVED_SCALE; PR.detailsPanel.Refresh()")
_tg = _c47.eval('DEBUG_HOVER("Consumables/Drinks", "bar", "AllSetDetailsPanel", true)')
check(_tg is not None and tip_scale(g47) is not None and tip_scale(g47)[0] == "drinks",
      "grades: with Grades.lua the same tooltip has its colour scale")
_c47.execute("HIDE_TIPS()")
check(w47.details(LEAD)["bars"] == dp["bars"], "grades: with Grades.lua back, the same colours as before")
check(g47.PR.Grade("required", 0) == "good" and g47.PR.Grade("required", 1) == g47.PR.Grade("required", 9) == "warn"
      and g47.PR.Grade("spells", 0) == "good" and g47.PR.Grade("spells", 3) is None
      and g47.PR.Grade("later") == "warn" and g47.PR.Grade("no such kind", 1) is None,
      "grades: missing add-ons orange, never red (Holger, 22 Dec 2026), spells to learn, later, unknown kind")
# The tooltip scales are drawn from the grades' own edges, so a bar and its scale can't disagree
_c47.execute("""function SCALE_OF(kind, arg)
    local s = PR.GradeScale(kind, arg)
    local at, grades = {}, {}
    for i, v in ipairs(s.at) do at[i] = v end
    for i, v in ipairs(s.grades) do grades[i] = v end
    return s.max, table.concat(at, " "), table.concat(grades, " ")
end""")
_gs = lambda k, arg=None: (lambda m, at, gr: (m, [float(x) for x in at.split()], gr.split()))(*g47.SCALE_OF(k, arg))
for _k, _arg, _grade in (("buffFood", None, "buffFood"), ("drinks", None, "drinks"), ("drinks", True, "conjuredDrinks"),
                         ("petFood", None, "petFood"), ("healthPotions", None, "healthPotions"),
                         ("manaPotions", None, "manaPotions"), ("bags", 20, "bags"), ("bags", 60, "bags")):
    _max, _at, _gr = _gs(_k, _arg)
    _bad = [v for v in range(0, int(_max) + 1)
            if g47.PR.Grade(_grade, v, _arg) != (_gr[0] if v < _at[1] else _gr[1] if v < _at[2] else _gr[2])]
    check(not _bad and _at[0] == 0 and _at[3] == _max and _gr[2] == "good",
          "grades: %s %r: the grade of every value falls in its scale's band: %r %r" % (_k, _arg, _bad, (_at, _gr)))
check(_gs("drinks", True)[2] == ["warn", "warn", "good"] and _gs("drinks")[2] == ["bad", "warn", "good"],
      "grades: the drinks scale of a player who conjures water has no red band")
check(g47.PR.GradeScale("bags") is None, "grades: the bags' scale needs the player's level: none without it")
eq = dp["rows"]
check(dp["groups"][5] == "Equipment: Durability = 20%; Fit = 10%;  = doll" and "Equipment/Condition" not in eq,
      "details: Equipment: Durability (the most worn item, the chest at 20%%) and Fit (three items, 8 empty slots he could "
      "fill), then the paper doll (Holger, 9 Dec 2026: Condition split in two), no text row per slot: %r" % dp["groups"][5])

# The paper doll (Holger, 3 Dec 2026): every slot where the game's character window has it; an item's icon in a plain
# grey frame, no number, a bar along the bottom that fills with what is left (100% minus wear & tear), coloured by wear
# & tear: green up to 50%, yellow up to 70% (100% minus the durability rule's minimum), red above; an empty slot dimmed
doll = dp["doll"]
check(sorted(doll) == list(range(1, 20)), "details: a slot for every equipment slot: %r" % sorted(doll))
# Where each slot sits and its frame's art: the golden pictures party-details-*.png
PARTS = "Interface\\CharacterFrame\\Char-Paperdoll-Parts"
# Forever draws its own slot frames (bronze, gold studs; Holger's screenshot, 3 Dec 2026): each slot gets the frame the
# game's own slot button has behind it, texture or atlas, part, size and place, the main hand's cap on its frame
for frames_ in (True, "outside"):
    wsf = World([dict(name=SOLO, cls="MAGE", addon=True, level=20, slot_frames=frames_)])
    click_minimap(wsf, SOLO)
    dsf = wsf.details(SOLO)["doll"]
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
click_minimap(wfv, SOLO)
dfv = wfv.details(SOLO)["doll"]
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
    click_minimap(wbr, SOLO)
    dbr = wbr.details(SOLO)["doll"]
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
# Between the slots the player's class crest and nothing else (Holger, 3 Dec 2026), centred in the two columns, while
# the game doesn't draw the character (out of sight: the 3D character's tests are below)
w47.clients[LEAD].execute("SEEN_UnitIsVisible = PR.GameAPI.UnitIsVisible; PR.GameAPI.UnitIsVisible = function() return false end")
g47.NOW = w47.now; g47.PR.RefreshDetailsPanel()
fig = w47.clients[LEAD].eval("(function() for _, l in ipairs(AllSetDetailsPanel.lines) do if rawget(l, 'doll') "
                             "then return l.doll.figure end end end)()")
check(fig.tex == "Interface\\TargetingFrame\\UI-Classes-Circles" and fig.shown
      and (fig.tcL, fig.tcR, fig.tcT, fig.tcB) == (0, 0.25, 0.5, 0.75),
      "details: the paladin's class crest between the slots (its place: the golden pictures)")
w47.clients[LEAD].execute("PR.GameAPI.UnitIsVisible = SEEN_UnitIsVisible")
g47.PR.RefreshDetailsPanel()
# With the game's Class Trial ring atlas (188 px, sharp at 120; Holger picked it 3 Dec 2026) the crest is that ring;
# the 64 px circle above stays the fallback when C_Texture doesn't know the atlas
def doll_figure(cls, atlases):
    wr = World([dict(name=SOLO, cls=cls, addon=True, role="DAMAGER", level=20, map="Elwynn Forest")])
    wr.clients[SOLO].execute("PR.GameAPI.UnitIsVisible = nil")      # a game without it: the crest
    wr.clients[SOLO].execute("C_Texture = { GetAtlasInfo = function(name) return (%s)[name] and {} or nil end }"
                             % ("{" + ", ".join("['%s'] = true" % a for a in atlases) + "}"))
    click_minimap(wr, SOLO)
    wr.details(SOLO)
    return wr.clients[SOLO].eval("(function() for _, l in ipairs(AllSetDetailsPanel.lines) do if rawget(l, 'doll') "
                                 "then return l.doll.figure end end end)()")
fig = doll_figure("WARLOCK", ["ClassTrial-Warlock-Ring"])
check(fig.atlasName == "ClassTrial-Warlock-Ring" and fig.tex is None and fig.shown
      and (fig.tcL, fig.tcR, fig.tcT, fig.tcB) == (0, 1, 0, 1) and (fig.w, fig.h) == (120, 120),
      "details: the warlock's Class Trial ring between the slots when the game has the atlas: %r"
      % ((fig.atlasName, fig.tex, fig.shown, fig.tcL, fig.tcR, fig.w) if fig else None,))
fig = doll_figure("PALADIN", [])
check(fig.atlasName is None and fig.tex == "Interface\\TargetingFrame\\UI-Classes-Circles" and fig.shown,
      "details: the class circle when the game has no Class Trial ring: %r"
      % ((fig.atlasName, fig.tex, fig.shown) if fig else None,))
UNCOMMON = (0.12, 1.0, 0.0)
check(all(doll[s]["border"] == UNCOMMON and doll[s]["text"] == "" and doll[s]["icon"] == 130000 + s
          and not doll[s]["dimmed"] for s in (3, 5, 11)),
      "details: items framed in their quality colour as in the character window, no number: %r"
      % {s: doll[s] for s in (3, 5, 11)})
# at level 21 the age limit of an Uncommon item is 20 - 12 * 11 / 50 = 17.36 levels (a quarter 4.34):
# shoulders (requires 20, 70 / 70): age 1 = 11.5%, durability lost 0%: the bar 88.5% full, green;
# chest (requires 12, 20 / 100): age 9 = 71%, red (its durability is Durability's, the hammer's); ring (requires 5, no
# durability): age 16 = 82.7% (age alone stops at 85%, Fit 15%: Holger's pick A, 8 Dec 2026). The bars show Fit only.
AW21 = lambda a: a * 50 / 4.34 if a <= 4.34 else 50 + (a - 4.34) * 20 / 4.34 if a <= 8.68 else min(85, 70 + (a - 8.68) * 15 / 8.68)
check((doll[3]["bar"], doll[3]["barColor"]) == (round(35 * (1 - AW21(1) / 100), 2), GREEN)
      and (doll[5]["bar"], doll[5]["barColor"]) == (round(35 * (1 - AW21(9) / 100), 2), RED)
      and (doll[11]["bar"], doll[11]["barColor"]) == (round(35 * (1 - AW21(16) / 100), 2), RED),
      "details: the bar fills with the item's Fit: shoulders 88.5%% green, chest 29%% red, ring 17.3%% red: %r"
      % {s: (doll[s]["bar"], doll[s]["barColor"]) for s in (3, 5, 11)})
# The repair hammer (Holger, 9 Dec 2026, variant C): only on an item below 50% durability, red below the minimum (the
# chest at 20%), none on the sound shoulders, the ring without durability or an empty slot
check(doll[5]["hammer"] == RED_TEXT and not any(doll[s]["hammer"] for s in range(1, 20) if s != 5),
      "details: the chest at 20%% durability carries a red hammer, no other slot one: %r"
      % {s: doll[s]["hammer"] for s in range(1, 20) if doll[s]["hammer"]})
# Holger, 3 Dec 2026 (option B): the bar runs up the slot's inner side, outside the icon, as tall as the slot:
# right of the left column, left of the right column and of the weapons
# 7 px wide (Holger, 4 Dec 2026: 1 px wider than the 6 before, grown toward the character, so the edge by the icon stays)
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
check(doll[7]["icon"] == "Interface\\PaperDoll\\UI-PaperDoll-Slot-Legs" and doll[7]["text"] == ""
      and doll[7]["border"] is None and not doll[7]["dashed"] and not doll[7]["dimmed"] and doll[7]["bar"] == 0,
      "details: an empty slot he could fill: the game's empty slot picture as the character window shows it, an empty "
      "bar (an item at 0%%, Holger's pick B, 4 Dec 2026): %r" % doll[7])
# Head, Neck and the trinkets empty at level 21 (Holger's level 22 Paladin, 4 Dec 2026): not open yet, dashed with
# the level they open at (25, 40), no bar, not counted
check({s: (doll[s]["text"], doll[s]["dashed"], doll[s]["bar"]) for s in (1, 2, 13, 14)}
      == {1: ("25", True, None), 2: ("25", True, None), 13: ("40", True, None), 14: ("40", True, None)},
      "details: an empty head or neck before 25, trinket before 40: dashed with that level, no bar: %r"
      % {s: (doll[s]["text"], doll[s]["dashed"], doll[s]["bar"]) for s in (1, 2, 13, 14)})
# the empty bar is as wide as a filled one (Holger, 4 Dec 2026: the dark red filled the whole track, 7 px against 5):
# a 7 px black track with the dark shade inside its 1 px border, the same 5 px as a filled bar's fill
filled = next(c for c in doll.values() if c["bar"] and c["bar"] > 0 and c["barAt"])
check(doll[7]["dark"] and doll[7]["barAt"][3] == filled["barAt"][3] == 7
      and doll[7]["dark"][1] == filled["fillW"] == 5 and doll[7]["dark"][2] == doll[7]["barAt"][4] - 2
      and doll[7]["dark"][3:] == ["BOTTOMLEFT", 1, 1] and not filled["dark"],
      "details: an empty bar is as wide as a filled one: dark shade 5 px inside the 1 px border of the 7 px track: %r %r"
      % (doll[7]["dark"], filled["fillW"]))
aw = lambda a: g47.PR.AgeWear(a, 20)
check([aw(a) for a in (0, 1, 5, 6, 9, 10, 11, 16, 20, 40)] == [0, 10, 50, 54, 66, 70, 71.5, 79, 85, 85],
      "details: age as wear & tear at a limit of 20 levels: 10%% a level up to 5, then to the red edge at 10, then to 85%% "
      "at 20 and never more (Holger's pick A, 8 Dec 2026: an Old item keeps Fit 15%%): %r"
      % [aw(a) for a in (0, 1, 5, 6, 9, 10, 11, 16, 20, 40)])
wc = lambda w: g47.PR.Grade("wear", w)
check([wc(w) for w in (0, 50, 50.5, 70, 70.5, 100)] == ["good", "good", "warn", "warn", "bad", "bad"],
      "grades: wear & tear good up to 50%, warn up to 70%, bad above")
check([wc(aw(a)) for a in (0, 5, 6, 10, 11, 30)] == ["good", "good", "warn", "warn", "bad", "bad"],
      "grades: by age alone: 0 to 5 good, 6 to 10 warn, from 11 bad, as before")
# Fit leaves durability out (Holger, 9 Dec 2026): the chest at 20% durability keeps its age's share alone, and its
# durability is the slot's own number, which Durability reads
cw = g47.PR.SlotWear(w47.guid(LEAD)).slots[5]
check(round(cw.wear, 2) == round(AW21(9), 2) == round(cw.a, 2) and cw.dur == 20
      and g47.PR.SlotWear(w47.guid(LEAD)).slots[11].dur is None,
      "details: an item's Fit is its age's (and Pawn's) share alone, its durability apart; a ring has none: %r"
      % ((cw.wear, cw.a, cw.dur),))
# The age limit tightens with level and stretches with rarity (Holger, 3 Dec 2026)
al = lambda lv, q=None: round(g47.PR.AgeLimit(lv, q), 2)
check([al(lv) for lv in (None, 1, 10, 21, 35, 60, 70)] == [20, 20, 20, 17.36, 14, 8, 8],
      "details: age limit 20 levels up to level 10, then down in a straight line to 8 at level 60: %r"
      % [al(lv) for lv in (None, 1, 10, 21, 35, 60, 70)])
check([al(35, q) for q in (0, 1, 2, 3, 4, 5, 6, None)] == [10.5, 12.6, 14, 17.5, 21, 24.5, 24.5, 14],
      "details: rarity: Poor 0.75, Common 0.9, Uncommon 1, Rare 1.25, Epic 1.5, Legendary and Artifact 1.75, unknown 1: %r"
      % [al(35, q) for q in (0, 1, 2, 3, 4, 5, 6, None)])
awl = lambda a, lim: round(g47.PR.AgeWear(a, lim), 2)
check([awl(a, 8) for a in (0, 2, 4, 6, 8, 20)] == [0, 50, 70, 77.5, 85, 85]
      and [awl(a, 30) for a in (7.5, 15, 30)] == [50, 70, 85],
      "details: the curve scales with the limit: half at a quarter, the red edge at half, 85%% at the limit, all age alone takes")
# Age in words (Holger's pick A, 4 Dec 2026): New up to a quarter of the age limit, Worn up to half, Old beyond, the
# same bands as the scale's colours
aw = lambda a, lim: g47.PR.AgeWord(g47.PR.AgeWear(a, lim))
check([aw(a, 20) for a in (0, 5, 5.1, 10, 10.1, 20, 30)] == ["New", "New", "Worn", "Worn", "Old", "Old", "Old"]
      and [aw(a, 17.4) for a in (4.3, 4.4, 8.7, 8.8)] == ["New", "Worn", "Worn", "Old"],
      "details: age words: New to a quarter of the limit, Worn to half, Old beyond: %r"
      % [aw(a, 20) for a in (0, 5, 5.1, 10, 10.1, 20, 30)])
WEAR_TEXT = ("Durability is durability left; Repair All Items restores it. Fit is what age and Pawn leave: the levels the item "
             "is behind its wearer, or how much better an item in the bags is.")
AGE_ONLY_TEXT = ("Fit is what age and Pawn leave: the levels the item is behind its wearer, or how much better an item in the "
                 "bags is.")
check(g47.PR.WEAR_TEXT == WEAR_TEXT and g47.PR.AGE_ONLY_TEXT == AGE_ONLY_TEXT, "details: the item tooltips' explanations")
GREY, WHITE, GOLD = (0.6, 0.6, 0.6), (1, 1, 1), (1, 0.82, 0)
MUTED, EXPLAIN = (0.5, 0.5, 0.5), (0.66, 0.66, 0.66)
GAP = " "                       # a gap of the one hover (Hover.lua): a blank line in a small font, gold by default
SCALE_ROOM = [GAP, GAP]         # the scale: its gap of 6 and its one 22 high line
FOOT = [GAP]                    # the footer's gap of 8
INSTALL = "    Pawn  Install Pawn for upgrades"
tip = w47.hover(LEAD, "Equipment/", -11)
UNCOMMON = (0.12, 1, 0)
check(tip == (["Gear 11", "Binds when equipped", "Item level 22", GAP, "Fit  17%", "    Age  Old", INSTALL]
              + SCALE_ROOM + FOOT + [AGE_ONLY_TEXT],
              [UNCOMMON, WHITE, WHITE, GOLD, RED_TEXT, RED_TEXT, MUTED, GOLD, GOLD, GOLD, EXPLAIN]),
      "details: a slot's tooltip (one hover, 13 Dec 2026): the game's item lines are the header (its name in its quality "
      "colour), AllSet's item level where the game shows none, then after one gap AllSet's rows: Durability (none for a "
      "ring), Fit with Age and Pawn (Install Pawn for upgrades without Pawn) as its parts, the scale, the footer: %r"
      % (tip,))
# The game's tooltip is for the item as its wearer has it: the link carries the enchant and random suffix from the
# equipment row (PR.GearLink)
gl = lambda t: w47.clients[LEAD].eval("PR.GearLink(%s)" % t)
check(gl("{ itemID = 6473, enchant = 15, suffix = -1203 }") == "item:6473:15:0:0:0:0:-1203"
      and gl("{ itemID = 6473 }") == "item:6473:0:0:0:0:0:0" and gl("{ itemID = false }") is None,
      "details: the slot tooltip's link: item ID, enchant and random suffix")


def stay(path, idx):
    """Hover a row and leave the mouse there: the tooltip and its overlay stay up"""
    g47.HIDE_TIPS()
    return g47.DEBUG_HOVER(path, idx, "AllSetDetailsPanel", True)


def scale_parts():
    """The one scale as drawn on the hover shown now: its bands (x, width), its mark's x, its words with their colours"""
    f = g47.PR.HoverOverlay(g47.SHOWN_TIP())
    kids = [k for k in f.children.values() if k.shown]
    bands = sorted((round(k.x, 2), round(k.w, 2)) for k in kids if k.kind == "Texture" and k.h == 6)
    marks = [round(k.x + 1, 2) for k in kids if k.kind == "Texture" and k.h == 10]
    words = [(k.text, (k.r, k.g, k.b)) for k in kids if k.kind == "FontString" and k.text in
             ("Old", "Worn", "New", "Repair", "Fine")]
    return bands, marks, words, f.textW


stay("Equipment/", -11)
bands, marks, words, W = scale_parts()
x = lambda left: left * W / 100     # what is left: worn out on the left, new on the right (Holger, 3 Dec 2026)
check(tip_scale(g47) == ("fit", 17, ["Old", "Worn", "New"]) and marks == [round(x(17), 2)]
      and bands == [(0, round(x(30), 2)), (round(x(30), 2), round(x(50) - x(30), 2)), (round(x(50), 2), round(x(100) - x(50), 2))]
      and words == [("Old", (1, 0.3, 0.3)), ("Worn", (1, 0.6, 0.2)), ("New", (0.25, 0.9, 0.25))],
      "details: the one scale (Hover.lua): red on the left, green on the right, like every Fit bar, the whole text box "
      "wide; Old, Worn, New in their colours under the bar; one mark at the item's Fit: %r %r %r" % (bands, marks, words))
check(w47.clients[LEAD].eval("PR.HoverOverlay(SHOWN_TIP()).parent == GameTooltip and SHOWN_TIP() == GameTooltip"),
      "details: an item's scale drawn on an overlay of the game's item tooltip, never through GameTooltip_InsertFrame")
g47.HIDE_TIPS()
tip = w47.hover(LEAD, "Equipment/", -7)
check(tip == (["Legs", GAP, "Not equipped"], [WHITE, GOLD, RED_TEXT]),
      "details: an empty slot he could fill: the slot as the title, Not equipped in red (the items rule; Fit 0%% went, "
      "13 Dec 2026): %r" % (tip,))
tip = w47.hover(LEAD, "Equipment/", -1)
check(tip == (["Head", GAP, "Available from level 25"], [WHITE, GOLD, WHITE]),
      "details: an empty head slot at level 21: Available from level 25, no Fit: %r" % (tip,))

# An item's durability in its tooltip: red below the durability rule's minimum, yellow below 50%, green
dc = lambda c, m, mn=None: g47.PR.Grade("durability", c, m, mn)
check([dc(c, 100) for c in (0, 29, 30, 49, 50, 100)] == ["bad", "bad", "warn", "warn", "good", "good"]
      and dc(39, 100, 40) == "bad" and dc(40, 100, 40) == "warn",
      "grades: durability: bad below the rule's minimum (30%, or the leader's), warn below 50%, good from 50%")
tip = w47.hover(LEAD, "Equipment/", -5)
HAMMER = "|T%s:14|t " % g47.PR.REPAIR_ICON
check(tip == (["Gear 5", "Binds when equipped", "Item level 25", GAP, HAMMER + "Durability  20%", "Fit  29%",
               "    Age  Old", INSTALL] + SCALE_ROOM + FOOT + [WEAR_TEXT],
              [UNCOMMON, WHITE, WHITE, GOLD, RED_TEXT, RED_TEXT, RED_TEXT, MUTED, GOLD, GOLD, GOLD, EXPLAIN]),
      "details: a worn item's tooltip: the game's own Durability line left out (Holger, 11 Dec 2026: the game shows "
      "a linked item's durability full), the hammer before AllSet's Durability in red, then Fit and its parts: %r"
      % (tip,))
# A game whose item tooltip shows the item level: AllSet's own line goes, the item level shows once
w47.clients[LEAD].execute("ITEM_LINK_LEVEL = true")
tl = w47.hover(LEAD, "Equipment/", -5)[0]
w47.clients[LEAD].execute("ITEM_LINK_LEVEL = nil")
check(tl[:4] == ["Gear 5", "Item Level 20", "Binds when equipped", GAP] and not any(l.startswith("Item level") for l in tl),
      "details: the game's item level line, then none of AllSet's: %r" % (tl,))
# Without C_TooltipInfo.GetHyperlink: the game's own item tooltip, its Durability line too, AllSet's rows under it
w47.clients[LEAD].execute("SAVED_GET_HYPERLINK = C_TooltipInfo.GetHyperlink; C_TooltipInfo.GetHyperlink = nil")
tn = w47.hover(LEAD, "Equipment/", -5)[0]
w47.clients[LEAD].execute("C_TooltipInfo.GetHyperlink = SAVED_GET_HYPERLINK")
check(tn[:5] == ["Gear 5", "Binds when equipped", "Durability 50 / 50", "Item level 25", GAP]
      and tn[5] == HAMMER + "Durability  20%",
      "details: without the tooltip data API, the game's own item tooltip with AllSet's rows under it: %r" % (tn,))
stay("Equipment/", -5)
bands, marks, words, W = scale_parts()
check(marks == [round(x(29), 2)] and [w_[0] for w_ in words] == ["Old", "Worn", "New"],
      "details: the chest's scale marks its Fit alone, no durability ticks: %r %r" % (marks, words))
g47.HIDE_TIPS()
tip = w47.hover(LEAD, "Equipment/", -3)
check(tip[0][4:7] == ["Durability  100%", "Fit  88%", "    Age  New"] and tip[1][4:7] == [GREEN_TEXT, GREEN_TEXT, GREEN_TEXT],
      "details: a sound item's durability in green (Holger, 4 Dec 2026: always coloured, white until then), no hammer: %r"
      % (tip,))
check(w47.hover(LEAD, "Player/Location", 0) is None, "details: no tooltip on rows without a bar")
# The whole character's Fit (Holger, 3 Dec 2026; Condition's until 9 Dec 2026): the weighted average of the items, a row
# above the paper doll. shoulders 0.75, chest 1, ring 0.55 and 8 empty slots he could fill at level 21, each an item at
# 0% (Holger's pick B, 4 Dec 2026): legs, main hand 1; hands, waist, feet 0.75; back, wrist, finger 2 0.55 (not the off
# hand: a paladin without Shield, 7 Dec 2026; not shirt, tabard, ranged: a paladin's relic; not head, neck and
# trinkets: open from 25 and 40): (11.5 * 0.75 + 71 + 82.7 * 0.55 + 100 * 4.9) / 7.2 = 85.4% without the main hand, which
# is a quarter of a tank's gear (22 Dec 2026): 25 + 0.75 * 85.4 = 89.1%, 10% left, red.
# Durability: the most worn item's, the chest's 20%, red
eqb = dp["bars"].get("Equipment/Fit")
eqd = dp["bars"].get("Equipment/Durability")
check(eqb is not None and eqb[0] == 10 and eqb[1] == 100 and eqb[2] == RED and dp["rows"]["Equipment/Fit"] == "10%"
      and eqd == (20, 100, RED) and dp["rows"]["Equipment/Durability"] == "20%",
      "details: Durability and Fit for the whole character, bars of what is left with that number, above the paper "
      "doll: %r %r" % (eqd, eqb))
locs = w47.clients[LEAD].eval("""(function() local t = {}
    for id, it in pairs(PR.Get(UnitGUID('player'), 'game.items') or {}) do t[id] = it.equipLoc end
    return t end)()""")
check(locs is not None and {k: locs[k] for k in (50003, 50005, 50011)}
      == {50003: "INVTYPE_SLOT3", 50005: "INVTYPE_SLOT5", 50011: "INVTYPE_SLOT11"},
      "details: where each item of the row is worn, from C_Item.GetItemInfoInstant (an off hand next to a two-hander "
      "can't be filled): %r" % (locs and dict(locs.items()),))
# Durability's tooltip (Holger, 9 Dec 2026; one hover, 13 Dec 2026): "Durability" with 20% on a red badge, every item
# with durability, lowest first, in its grade's colour ("10%", never "about"); the scale Repair, Worn, Fine, marked at
# the value; what Durability is in the footer
tip = w47.hover(LEAD, "Equipment/Durability", 0)
DUR_TEXT = ("Durability is durability left: the most worn item's. Repair All Items at any repair vendor restores every "
            "item at once.")
check(tip[0] == ["Durability  20%", GAP, "Chest  20%", "Shoulder  100%"] + SCALE_ROOM + FOOT + [DUR_TEXT]
      and tip[1][2:4] == [RED_TEXT, GREEN_TEXT] and tip[1][-1] == EXPLAIN and g47.PR.DURABILITY_TEXT == DUR_TEXT,
      "details: Durability's tooltip: the items lowest first in their colours, the scale, what it is: %r" % (tip,))
stay("Equipment/Durability", 0)
bands, marks, words, W = scale_parts()
check(tip_badge(g47) == ("20%", RED_TEXT) and [w_[0] for w_ in words] == ["Repair", "Worn", "Fine"]
      and marks == [round(x(20), 2)]
      and sorted(b[1] for b in bands) == sorted([round(x(30), 2), round(x(50) - x(30), 2), round(x(100) - x(50), 2)]),
      "details: Durability's badge 20%% in red; its scale Repair, Worn, Fine at the durability minimum and 50%%, marked "
      "at 20%%: %r %r" % (tip_badge(g47), words))
g47.HIDE_TIPS()
# Fit's tooltip: "Fit" with 10% on its badge, then Fill, Replace and Equip with their slots or "All good" in green
# (Holger, 10 Dec 2026; "None" in grey before), the slots' lists without a full stop (13 Dec 2026), what it is
tip = w47.hover(LEAD, "Equipment/Fit", 0)
FIT_TEXT = ("Fit is how well the gear suits the player now: each item's age (levels behind its wearer) or how much better "
            "a Pawn upgrade in the bags is, and empty slots at 0%.")
SUMMARY = ["Fit  10%", GAP, "Fill  Waist, Legs, Feet,", "   Wrist, Hands, Finger 2,", "   Back, Main Hand",
           "Replace  Chest, Finger 1", "Equip  All good"] + SCALE_ROOM + FOOT + [FIT_TEXT]
check(tip[0] == SUMMARY
      and tip[1][:1] == [RED_TEXT] and tip[1][2:7] == [RED_TEXT] * 4 + [GREEN_TEXT] and g47.PR.FIT_TEXT == FIT_TEXT,
      "details: Fit's tooltip: its value, the slots to Fill and Replace, Equip All good, what it is: %r" % (tip,))
stay("Equipment/Fit", 0)
bands, marks, words, W = scale_parts()
check([w_[0] for w_ in words] == ["Old", "Worn", "New"] and marks == [round(x(10), 2)],
      "details: Fit's scale: Old, Worn, New, marked at 10%%: %r" % (words,))
# What a hover changed on a tooltip goes back when it hides or clears (Hover.lua): the line fonts, the minimum width,
# the overlay; nothing of the game's own tooltip stays changed for the next tooltip, AllSet's or the game's
ov = w47.clients[LEAD].eval("""(function()
    local T = AllSetTooltip
    local smallBefore = T.fonts[2] ~= nil
    T.sc.OnHide(T)
    local f = PR.HoverOverlay(T)
    return tostring(smallBefore) .. "|" .. tostring(T.fonts[4] == nil and T.fonts[2] == nil) .. "|" .. tostring(f:IsShown())
        .. "|" .. tostring(rawget(T, "minWidth"))
end)()""")
check(ov == "true|true|false|0" or ov == "true|true|false|nil",
      "Hover.lua: a gap's and the scale's fonts, the overlay and the minimum width put back on hide: %r" % ov)
g47.HIDE_TIPS()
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
dc_ = w47.details(LEAD)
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
check(w47.details(LEAD)["name"] == LEAD, "details: and back")
# The tabs follow the game's party frames (Holger, 9 Dec 2026): Edit Mode's Sort By, Role (tanks, healers, damage) or
# Group (the game's party order, you first); a client that doesn't say the setting keeps the party order
tab_names = lambda: [t.name for t in tabs_(w47, LEAD)]
party_order = [m["name"] for m in details_party()]
by_role = [LEAD, CIRA, ELI, BORIN, DAX]                  # Arin tank, Cira and Eli healers, Borin and Dax damage
check(tab_names() == party_order, "details: the setting unsaid: party order")
g47.SORT_BY = 0
roster_update(w47); w47.run(1)
check(tab_names() == by_role, "details: Sort By Role: tanks, healers, then damage in party order: %r" % tab_names())
check(w47.details(LEAD)["name"] == LEAD and [t.open for t in tabs_(w47, LEAD)][0], "details: your own tab stays the open one")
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
click_minimap(ws_, SOLO)
check(tabs_(ws_, SOLO) == [], "details: no tabs for a player alone")
check(ws_.clients[SOLO].eval("#PR.FrameOrder() == 1 and PR.FrameOrder()[1] == UnitGUID('player')"), "frame order: alone, just you")
g47.SORT_BY = 0
check(w47.clients[LEAD].eval("PR.FrameSortBy()") == "role", "frame order: Sort By Role read from Edit Mode")
g47.SORT_BY = 1
check(w47.clients[LEAD].eval("PR.FrameSortBy()") == "group", "frame order: Sort By Group read from Edit Mode")
g47.SORT_BY = None
check(w47.clients[LEAD].eval("PR.FrameSortBy()") is None, "frame order: a layout without the setting says nothing")
# Without EditModeManagerFrame:GetActiveLayoutInfo, the account's layouts: the active one counts after the game's two
# presets (test coverage audit, 9 Dec 2026: never reached before; whether Forever needs it is on the in-game list)
w47.clients[LEAD].execute("""
    _G.SAVED_EMMF = EditModeManagerFrame; EditModeManagerFrame = nil
    C_EditMode = { GetLayouts = function()
        local function L(v) return { systems = { { system = 7, systemIndex = 2, settings = { { setting = 9, value = v } } } } } end
        return { activeLayout = 4, layouts = { L(1), L(0) } }
    end }""")
check(w47.clients[LEAD].eval("PR.FrameSortBy()") == "role",
      "frame order: without Edit Mode's active layout, the account's layouts: the active one is the second after the presets")
w47.clients[LEAD].execute("C_EditMode = nil")
check(w47.clients[LEAD].eval("PR.FrameSortBy()") is None, "frame order: neither way to ask: says nothing")
w47.clients[LEAD].execute("EditModeManagerFrame = SAVED_EMMF")
wr_ = World([dict(name="Raider %02d Longlastname" % i, cls=classes[i % 9], addon=True) for i in range(40)], raid=True)
wr_.run(4)
click_minimap(wr_, "Raider 00 Longlastname")
tr_ = tabs_(wr_, "Raider 00 Longlastname")
hr_ = wr_.clients["Raider 00 Longlastname"].eval("AllSetDetailsPanel.height")
cols_ = sorted({t.x for t in tr_})
check(len(tr_) == 40 and [t.name for t in tr_] == ["Raider %02d Longlastname" % i for i in range(40)]
      and len(cols_) == -(-40 // ((int(hr_) - 40 + 3) // 35)) and cols_ == [-2 + 35 * i for i in range(len(cols_))],
      "details: a raid of 40 in as many columns of tabs as the window's height needs, group order: %d tabs, "
      "columns %r, height %r" % (len(tr_), cols_, hr_))
check(not doll[12]["dashed"] and doll[12]["text"] == "" and doll[13]["dashed"] and doll[13]["text"] == "40",
      "details: at level 21 an empty ring slot is just not equipped, a trinket slot opens at 40")

# Every bar's fill is flat, one colour at any length, with or without the game's modern bar atlas (Holger, 8 Dec 2026:
# "no emboss"; the modern health bar atlas until then, its gradient and dark inner edge stretched over each fill)
def bar_texture(atlas):
    wb = World([dict(name=SOLO, cls="MAGE", addon=True, role="DAMAGER", level=20, map="Elwynn Forest")])
    if atlas:
        wb.clients[SOLO].execute("C_Texture = { GetAtlasInfo = function(name) return name == "
                                 "'UI-HUD-UnitFrame-Player-PortraitOff-Bar-Health-Status' and {} or nil end }")
    click_minimap(wb, SOLO)
    wb.details(SOLO)
    return wb.clients[SOLO].eval("(function() for _, l in ipairs(AllSetDetailsPanel.lines) do "
                                 "if l.bar then return l.bar.barTexture end end end)()")
check(bar_texture(True) == bar_texture(False) == "Interface\\Buttons\\WHITE8x8",
      "details: every bar's fill flat (WHITE8x8 tinted), whether or not the game has the modern bar atlas")

# A slot no item fits yet at the player's level: a dashed grey frame with the level it opens at (Head and Neck 25,
# Trinkets 40, Shoulder 15, Holger, 4 Dec 2026; Finger 15, Back 3), "Available from level 15" in its tooltip; a slot with items from
# level 1 is just empty
_not_yet = {}
for lvl, dashed, plain in ((10, {1: 25, 2: 25, 3: 15, 11: 15, 12: 15, 13: 40, 14: 40}, (15, 7, 19)),
                           (2, {1: 25, 2: 25, 3: 15, 11: 15, 12: 15, 13: 40, 14: 40, 15: 3}, (4,)),
                           (22, {1: 25, 2: 25, 13: 40, 14: 40}, (11, 15)), (25, {13: 40, 14: 40}, (1, 2, 11)),
                           (30, {13: 40, 14: 40}, (1, 2, 3, 11)), (39, {13: 40, 14: 40}, (1, 2, 3, 11)),
                           (40, {}, (1, 2, 3, 11, 13, 14))):
    wl = World([dict(name=SOLO, cls="MAGE", addon=True, role="DAMAGER", level=lvl, map="Elwynn Forest",
                     equipped={5: 27, 16: 30}, durability={5: [90, 100], 16: [80, 105]}, spells=[5009])])
    click_minimap(wl, SOLO)
    dl = wl.details(SOLO)["doll"]
    got = {s: int(c["text"]) for s, c in dl.items() if c["dashed"]}
    if not (got == dashed and all(dl[s]["textColor"] == (0.45, 0.45, 0.45) and dl[s]["dimmed"] for s in got)
            and all(not dl[s]["dashed"] and dl[s]["text"] == "" for s in plain)):
        _not_yet[lvl] = got
    if lvl == 10:
        check(wl.hover(SOLO, "Equipment/", -11)[0] == ["Finger 1", " ", "Available from level 15"],
              "details: a slot not usable yet says from which level in its tooltip")
        check(dl[16]["icon"] == 130016 and dl[16]["text"] == "" and dl[16]["border"] is not None,
              "details: an item that requires no level: framed like any other: %r" % dl[16])
        tip = wl.hover(SOLO, "Equipment/", -16)
        check(tip[0][6] == "    Age  New",
              "details: no required level: aged from its item level, 30 at level 10: none: %r" % (tip,))
        # No wear & tear prints "0%", never "-0%" (Holger in game, 3 Dec 2026: the game's Lua rounds a tiny negative
        # number up to -0)
        wl.g(SOLO).DURABILITY[16][1] = 105
        wl.fire(SOLO, "UPDATE_INVENTORY_DURABILITY"); wl.run(2)
        tip = wl.hover(SOLO, "Equipment/", -16)
        check(tip[0][4:7] == ["Durability  100%", "Fit  100%", "    Age  New"],
              "details: an item with no wear & tear shows 0%%, not -0%%: %r" % (tip,))

check(not _not_yet, "details: slots not usable yet, dashed with the level they open at, at levels 2, 10, 22, 25, 30, 39 and 40 "
      "(Head and Neck 25, Shoulder and the rings 15, trinkets 40, Ranged 3); wrong at: %r" % _not_yet)
# Each item framed in its quality colour from Common up, as the character window does; a Poor item has no frame; a
# better item lasts longer (Holger, 3 Dec 2026)
wq = World([dict(name=SOLO, cls="MAGE", addon=True, role="DAMAGER", level=30, map="Elwynn Forest",
                equipped={1: 24, 4: 1, 5: 27, 16: 30})])
wq.clients[SOLO].execute("QUALITY_OF[50016] = 0; QUALITY_OF[50005] = 3; QUALITY_OF[50001] = 4")
click_minimap(wq, SOLO)
dq = wq.details(SOLO)["doll"]
check(dq[16]["border"] is None and dq[5]["border"] == (0.0, 0.44, 0.87) and dq[1]["border"] == (0.64, 0.21, 0.93),
      "details: a Poor item unframed, a Rare one in blue, an Epic one in purple: %r"
      % {s: dq[s]["border"] for s in (1, 5, 16)})
# An item that requires no level (the Ring of Iron Will on Forever, Holger in game, 3 Dec 2026) is aged from its item
# level: the helm, item level 24, is 6 levels old at 30; a shirt has no age
th = wq.hover(SOLO, "Equipment/", -1)[0]
ts = wq.hover(SOLO, "Equipment/", -4)[0]
check(th[6] == "    Age  Worn" and th[5].startswith("Fit  ") and th[5] != "Fit  Unknown"
      and ts[4:6] == ["Fit  Unknown", "    Age  None"],
      "details: no required level: age from the item level; a shirt none: %r %r" % (th, ts))
# An Heirloom scales with its wearer, so it is always new (Holger, 4 Dec 2026); a Legendary lasts 1.75 times the limit
wh = World([dict(name=SOLO, cls="MAGE", addon=True, role="DAMAGER", level=30, map="Elwynn Forest",
                equipped={1: 24})])
wh.clients[SOLO].execute("QUALITY_OF[50001] = 7")
click_minimap(wh, SOLO)
th = wh.hover(SOLO, "Equipment/", -1)[0]
check(wh.hover(SOLO, "Equipment/", -1)[1][0] == (0, 0.8, 1) and th[5] == "Fit  100%" and th[6] == "    Age  New",
      "details: an Heirloom is always new: %r" % (th,))
check(round(wq.g(SOLO).PR.AgeLimit(30, 5), 2) == round(wq.g(SOLO).PR.AgeLimit(30, 4) * 1.75 / 1.5, 2),
      "details: Legendary's age limit is 1.75 times Uncommon's")
check(not any(" · " in v or "ago" in v for v in eq.values()), "details: no source or age on any value")

# Pawn's upgrade arrows (Holger, 3 Dec 2026): with Pawn installed, AllSet asks it about the gear in the bags and marks the
# slot each upgrade would replace; the slots travel as the pawn row, so the leader sees them without Pawn
PAWN = """
PawnIsInitialized = true
PAWN_UP = { [60001] = "|Hitem:50011|h", [60002] = false, [60004] = "|Hitem:50008|h", [60005] = false }
function PawnGetItemData(link) return { Link = link, ID = tonumber(link:match("item:(%d+)")) } end
function PawnIsItemAnUpgrade(item)
    local u = PAWN_UP[item.ID]
    if u == nil then return nil end
    return { { LocalizedScaleName = "Retribution", PercentUpgrade = 0.1, ExistingItemLink = u or nil } }
end
GEAR_DB = { [60001] = { "INVTYPE_FINGER", 15 }, [60002] = { "INVTYPE_HEAD", 18 }, [60003] = { "INVTYPE_TRINKET", 10 },
            [60004] = { "INVTYPE_FEET", 40 }, [60005] = { "INVTYPE_FINGER", 20 }, [60006] = { "INVTYPE_WEAPON", 18 } }
PAWN_UP[60006] = false
"""
pawn_party = [dict(name="Borin Stonehand", cls="WARRIOR", addon=True, role="DAMAGER", level=20, map="Westfall"),
              dict(name="Arin Lightbringer", cls="PALADIN", addon=True, role="TANK", level=21, map="Westfall",
                   equipped={3: 27, 5: 25, 11: 30, 12: 22},
                   contents={0: {1: [60001, 1], 2: [60002, 1], 3: [60003, 1], 4: [60004, 1]}}, lua=PAWN)]
wp = World(pawn_party)
wp.slash("Borin Stonehand", "")
wp.run(30)
up = wp.clients[LEAD].eval("PR.OwnRow('pawn').value")
check(up == "1_110ab10a",
      "pawn: the ring replaces Finger 1, the helm fills the empty head; the trinket is no upgrade, the boots too high: %r" % up)
wp.clients[LEAD].execute("CONTENTS[0][5] = { 60005, 1 }")
check(wp.clients[LEAD].eval("PR.RefreshOwnRows('pawn') and PR.OwnRow('pawn').value") == "1_110a" + "b10a" + "c10a",
      "pawn: a second ring that replaces nothing named goes to the ring slot with the lower item level, Finger 2 here")
wp.clients[LEAD].execute("CONTENTS[0][5] = nil; PR.RefreshOwnRows('pawn')")
dpp = click_minimap(wp, LEAD)
arrows = wp.clients[LEAD].eval("(function() local t = {} for _, l in ipairs(AllSetDetailsPanel.lines) do "
                               "if rawget(l, 'doll') then for _, c in ipairs(l.dollCells) do "
                               "if c.shown and c.arrow.shown then t[#t + 1] = c.slot end end end end return t end)()")
check(sorted(arrows.values()) == [1, 11], "pawn: the arrow on Head and Finger 1 only: %r" % list(arrows.values()))
tip = wp.hover(LEAD, "Equipment/", -11)
# Its one scale finds the ring 10% better: Fit's Pawn row says so, and 10% better is the red limit, Fit 30%
# (Wear.lua, PR.PawnWear; Holger, 8 Dec 2026); no separate line above it
check(tip[0][4] == "Fit  30%" and tip[0][6] == "    Pawn  10% better in the bags"
      and g47.PR.UPGRADE_TEXT not in tip[0] and tip[0][-1] == g47.PR.AGE_ONLY_TEXT
      and [l for l in wp.hover(LEAD, "Equipment/", -3)[0] if l.startswith("    Pawn")] == ["    Pawn  No upgrade in the bags"],
      "pawn: the slot's tooltip has Fit's Pawn row, 10%% better, Fit 30%%, and what Fit is; an item with no upgrade "
      "says so in the same place (Pawn always the second part of Fit, 13 Dec 2026): %r" % (tip,))
# A one-handed weapon with the off hand empty: Pawn names no item it replaces (it fills the empty off hand), so the
# arrow goes on the empty Off Hand slot, which drew no arrow until 0.82-alpha (Holger, 4 Dec 2026: no arrow anywhere)
wp.clients[LEAD].execute("CONTENTS[0][5] = { 60006, 1 }")
wp.fire(LEAD, "BAG_UPDATE_DELAYED")
wp.run(2)
check(wp.clients[LEAD].eval("PR.OwnRow('pawn').value") == "1_110ab10ah10a",
      "pawn: a one-handed weapon that replaces nothing named goes to the empty off hand: %r"
      % wp.clients[LEAD].eval("PR.OwnRow('pawn').value"))
arrows = wp.clients[LEAD].eval("(function() local t = {} for _, l in ipairs(AllSetDetailsPanel.lines) do "
                               "if rawget(l, 'doll') then for _, c in ipairs(l.dollCells) do "
                               "if c.shown and c.arrow.shown then t[#t + 1] = c.slot end end end end return t end)()")
# Arin is a Paladin without Shield: the off hand isn't usable for him yet, so no arrow and no Pawn line there (Holger,
# 8 Dec 2026; with Dual Wield or Shield both show: bags_equipment, "off hand upgrade")
check(sorted(arrows.values()) == [1, 11], "pawn: no arrow on an Off Hand the player can't use yet: %r" % list(arrows.values()))
tip = wp.hover(LEAD, "Equipment/", -17)
check(g47.PR.UPGRADE_TEXT not in tip[0],
      "pawn: the unusable empty slot's tooltip has no Pawn line: %r" % (tip,))
check(g47.PR.UPGRADE_TEXT not in wp.hover(LEAD, "Equipment/", -18)[0],
      "pawn: an empty slot without an upgrade has no Pawn line")
wp.clients[LEAD].execute("CONTENTS[0][5] = nil")
wp.fire(LEAD, "BAG_UPDATE_DELAYED")
wp.run(2)

# Empty slots the player could fill (Holger's pick B, 4 Dec 2026): each counts in Fit as an item at 0%. Unit
# checks of PR.FillableSlot on hand-built cache values: the slot counts for something (not Shirt or Tabard), is open at
# the player's level (Head and Neck 25, Trinket 40, Shoulder 15, Finger 15, Back 3), the off hand only next to a one-handed main hand,
# the ranged slot not for Paladins, Druids and Shamans; a Pawn upgrade in the bags makes any empty slot one
cp = wp.clients[LEAD]
fill = cp.eval("""function(class, level, slot, mainLoc, upgrade)
    local g = "Player-0-FILL"
    PR.Put(g, "game.classFile", class, "local"); PR.Put(g, "game.level", level, "local")
    PR.Put(g, "game.items", mainLoc and { [50016] = { equipLoc = mainLoc } } or nil, "local")
    local row = { known = true, slots = { [16] = mainLoc and { itemID = 50016 } or nil } }
    return PR.FillableSlot(g, slot, row, upgrade and { [slot] = true } or false) end""")
check([fill("WARRIOR", 14, 11), fill("WARRIOR", 15, 11), fill("WARRIOR", 2, 15), fill("WARRIOR", 10, 15),
       fill("WARRIOR", 10, 5), fill("WARRIOR", 10, 10)] == [False, True, False, True, True, True],
      "fill: a slot counts from the level it opens at: Finger 15; Back, chest and hands from 10")
# No empty slot counts before level 10 (Holger, 7 Dec 2026: a level 6 Priest in starting gear was Not ready at
# Fit 17%), not even the ones with items from level 1 or 3; a Pawn upgrade in the bags still makes it count
check([fill("WARRIOR", 1, 5), fill("WARRIOR", 9, 10), fill("WARRIOR", 9, 15), fill("WARRIOR", 9, 5, None, True)]
      == [False, False, False, True],
      "fill: no empty slot counts below level 10, but one with a Pawn upgrade in the bags does")
# Holger's level 22 Paladin (4 Dec 2026): red bars on Head, Neck and both trinkets he had nothing to put in. Head and
# Neck count from 25, trinkets from 40; a Pawn upgrade for one in the bags makes it count before that
check([fill("PALADIN", 22, s) for s in (1, 2, 13, 14)] == [False] * 4
      and [fill("PALADIN", 24, s) for s in (1, 2)] == [False] * 2 and [fill("PALADIN", 25, s) for s in (1, 2)] == [True] * 2
      and [fill("PALADIN", 39, s) for s in (13, 14)] == [False] * 2 and [fill("PALADIN", 40, s) for s in (13, 14)] == [True] * 2
      and [fill("PALADIN", 22, s, None, True) for s in (1, 2, 13, 14)] == [True] * 4,
      "fill: Head and Neck count from level 25, trinkets from 40, earlier with a Pawn upgrade for them")
check([fill("WARRIOR", 14, 3), fill("WARRIOR", 15, 3), fill("WARRIOR", 14, 3, None, True)] == [False, True, True],
      "fill: Shoulder counts from level 15 (Holger, 4 Dec 2026; from 1 until then)")
check(not fill("WARRIOR", 60, 4) and not fill("WARRIOR", 60, 19) and not fill("WARRIOR", 60, 4, None, True),
      "fill: never Shirt or Tabard, not even with a Pawn upgrade (they count for nothing)")
check(fill("WARRIOR", 20, 17, "INVTYPE_WEAPON") and not fill("WARRIOR", 20, 17, "INVTYPE_2HWEAPON")
      and fill("WARRIOR", 20, 17) and fill("WARRIOR", 20, 17, "INVTYPE_2HWEAPON", True),
      "fill: the off hand next to a one-handed or no main hand, not next to a two-hander unless Pawn has one for it")
check([fill(c, 30, 18) for c in ("HUNTER", "WARRIOR", "ROGUE", "MAGE", "PRIEST", "WARLOCK")] == [True] * 6
      and [fill(c, 30, 18) for c in ("PALADIN", "DRUID", "SHAMAN")] == [False] * 3
      and fill("PALADIN", 30, 18, None, True),
      "fill: ranged for bows, guns, thrown and wands, not a relic, unless Pawn has one in the bags")
check(not cp.eval("PR.FillableSlot('Player-0-FILL', 1, { known = true, slots = { [1] = { itemID = 1 } } }, false)")
      and not cp.eval("PR.FillableSlot('Player-0-FILL', 1, { known = false, slots = {} }, false)"),
      "fill: an equipped slot or an unknown row is never one to fill")
# Fit with empty slots: Arin (paladin 21) with every slot filled (Heirlooms, always new) but the off hand, next to a
# two-hander: the off hand doesn't count; with a one-hander it counts as an item at 0%, with the off hand's weight
tw = cp.eval("""function(mainLoc)
    local g = "Player-0-FILL"
    PR.Put(g, "game.classFile", "PALADIN", "local"); PR.Put(g, "game.level", 21, "local")
    local items, row = {}, { known = true, slots = {} }
    for _, slot in ipairs(PR.EQUIPMENT_SLOTS) do
        if slot ~= 17 then
            row.slots[slot] = { itemID = 50000 + slot, durability = { 50, 100 } }
            items[50000 + slot] = { quality = 7 }
        end
    end
    items[50016].equipLoc = mainLoc
    PR.Put(g, "game.items", items, "local")
    PR.PutRow(g, "equipment", "fill " .. mainLoc, row, nil, "network")
    local t = PR.WearTotals(g)
    return t.wear, t.empty end""")
t2, e2 = tw("INVTYPE_2HWEAPON")
t1, e1 = tw("INVTYPE_WEAPON")
# a weapon user's two hands are half of all gear, 2 to 1 (the pyramid, 22 Dec 2026)
check((t2, e2) == (0, 0) and (round(t1, 3), e1) == (round(100 * .5 / 3, 3), 1),
      "fill: Fit counts an empty off hand at 0%% only next to a one-hander, durability never: %r %r" % ((t2, e2), (t1, e1)))
# One wear & tear model (Wear.lua, review PR 2, 5 Dec 2026): PR.SlotWear(guid) works every slot out once from the
# cache, and the doll, Fit and its tooltip read it. Unit checks on hand-built cache values.
sw_set = cp.eval("""function(class, level, slots, quals, reqs, locs, pawn, skills)
    local g = "Player-0-WEAR"
    PR.Put(g, "game.classFile", class, "local"); PR.Put(g, "game.level", level, "local")
    local items                         -- game.items from one map per fact, as the checks below give them
    for field, m in pairs({ quality = quals or false, requiredLevel = reqs or false, equipLoc = locs or false }) do
        for id, v in pairs(m or {}) do
            items = items or {}
            items[id] = items[id] or {}
            items[id][field] = v
        end
    end
    PR.Put(g, "game.items", items, "local")
    local function Held(item, value)
        local e = PR.Entry(g, item)
        e.value, e.fp = value, value and tostring(value) or nil
    end
    local row, dur = { known = true, slots = {} }, { known = true, slots = {} }
    for slot, s in pairs(slots or {}) do s.slot = slot; row.slots[slot] = s; dur.slots[slot] = s.durability end
    Held("equipment", row)
    Held("durability", dur)               -- durability is a row of its own (Holger, 6 Dec 2026)
    Held("pawn", pawn and { known = true, slots = pawn } or nil)
    Held("weaponSkills", skills and { known = true, skills = skills } or nil)
    return row end""")
SWG = "Player-0-WEAR"
sw = lambda: cp.eval("PR.SlotWear('%s')" % SWG)
same = cp.eval("function(a, b) return rawequal(a, b) end")
# Heirloom (quality 7): always new; a ring (no durability): judged by age alone; a shirt that requires no level: no
# age, counts for nothing
sw_set("WARRIOR", 30, cp.eval("""{ [5] = { itemID = 5, durability = { 40, 100 } }, [11] = { itemID = 11 },
                                   [4] = { itemID = 4 } }"""),
       cp.eval("{ [5] = 7, [11] = 2, [4] = 1 }"), cp.eval("{ [5] = 20, [11] = 25, [4] = 0 }"))
r = sw()
chest, ring, shirt = r.slots[5], r.slots[11], r.slots[4]
lim30 = cp.eval("PR.AgeLimit(30, 2)")
check(chest.age == 0 and chest.a == 0 and chest.wear == 0 and round(chest.dur, 3) == 40 and chest.weight == 1,
      "wear: an Heirloom is always new, Fit 100%; its durability is kept apart (40%)", lua_plain(chest))
check(ring.age == 5 and ring.dur is None and round(ring.wear, 3) == round(cp.eval("PR.AgeWear(5, %r)" % lim30), 3)
      and ring.limit == lim30 and ring.weight == 0.55,
      "wear: a ring has no durability: its wear & tear is its age's share", lua_plain(ring))
check(shirt.age is False and shirt.wear is None and shirt.weight == 0,
      "wear: a shirt that requires no level has no age and counts for nothing", lua_plain(shirt))
fills = sum(r.slots[s].weight for s in range(1, 16) if r.slots[s].fill) + r.slots[18].weight
rest = (ring.wear * 0.55 + 100 * fills) / (1.55 + fills)
check(r.empty == 13 and r.kind == "weapon" and round(r.wear, 3) == round((100 + rest) / 2, 3)
      and round(r.lowDur, 3) == 40 and r.lowDurSlot == 5,
      "wear: a weapon user's total is half the two hands (empty here), half the weighted average of the rest", lua_plain(r))
# Pawn's pick in the bags (Holger, 9 Dec 2026): a better item for the legs, 13% better by every scale, takes their Fit
# down by Pawn's share, and the hover says Equip; equipping it (newer, Pawn's best now) never lowers Fit
def legs(req, pct):
    sw_set("WARRIOR", 30, cp.eval("{ [7] = { itemID = 7, durability = { 100, 100 } } }"), cp.eval("{ [7] = 2 }"),
           cp.eval("{ [7] = %d }" % req))
    if pct:
        cp.execute("local e = PR.Entry('%s', 'pawn'); e.value = { known = true, slots = { [7] = true }, "
                   "percent = { [7] = %d } }; e.fp = 'p%d'" % (SWG, pct, pct))
    s7 = sw().slots[7]
    return s7.wear, s7.a, s7.p, cp.eval("PR.ProblemSlots('%s')" % SWG)
before_w, before_a, before_p, _ = legs(27, 13)
after_w, after_a, after_p, _ = legs(30, 0)
check(before_p is not None and before_p > before_a and round(before_w, 3) == round(before_p, 3)
      and cp.eval("PR.Grade('wear', %r)" % before_w) != "good"
      and after_p is None and after_w <= before_w,
      "wear: Pawn's 13%% better legs set their Fit (its share the higher); equipped, their Fit never lower: %r"
      % (((before_w, before_a, before_p), (after_w, after_a, after_p)),))
legs(27, 13)
_ps = [(x.slot, x.verb) for x in cp.eval("PR.ProblemSlots('%s')" % SWG).values() if x.slot == 7]
check(_ps == [(7, "Equip")], "wear: and the legs' verb is Equip, not Replace: %r" % _ps)
# Two-hander and an empty off hand: not one to fill; a one-hander: one to fill at 0%
sw_set("WARRIOR", 30, cp.eval("{ [16] = { itemID = 16, durability = { 100, 100 } } }"), cp.eval("{ [16] = 2 }"),
       cp.eval("{ [16] = 30 }"), cp.eval("{ [16] = 'INVTYPE_2HWEAPON' }"))
two = sw()
sw_set("WARRIOR", 30, cp.eval("{ [16] = { itemID = 16, durability = { 100, 100 } } }"), cp.eval("{ [16] = 2 }"),
       cp.eval("{ [16] = 30 }"), cp.eval("{ [16] = 'INVTYPE_WEAPON' }"))
one = sw()
check(not two.slots[17].fill and one.slots[17].fill and one.empty == two.empty + 1,
      "wear: an empty off hand next to a two-hander isn't one to fill, next to a one-hander it is")
# A Hunter's weapon is the ranged slot: half of all gear; the main hand counts 0.55 among the rest
sw_set("HUNTER", 30, cp.eval("""{ [16] = { itemID = 16, durability = { 50, 100 } },
                                  [18] = { itemID = 18, durability = { 100, 100 } } }"""),
       cp.eval("{ [16] = 2, [18] = 2 }"), cp.eval("{ [16] = 30, [18] = 24 }"))
h = sw()
hf = sum(h.slots[s].weight for s in range(1, 18) if h.slots[s].fill)
check(h.kind == "hunter" and h.slots[16].weight == 0.55 and h.slots[18].wear > 0
      and round(h.wear, 3) == round((h.slots[18].wear + 100 * hf / (hf + 0.55)) / 2, 3),
      "wear: for hunters the ranged weapon is half of all gear, the main hand 0.55 of the rest", lua_plain(h))
# What the player is decides what a weapon is worth (GearKind): the role, then the talent tree, then the class
def kind_of(cls, role=None, tree=None):
    sw_set(cls, 30, None)
    cp.execute("PR.Put('%s', 'game.role', %s, 'local'); PR.PutRow('%s', 'fight', 'k%s', %s, nil, 'network')"
               % (SWG, '"%s"' % role if role else "nil", SWG, tree, "{ known = true, tree = %d }" % tree if tree else "{ known = true }"))
    return sw().kind
kinds = {(c, r_, t_): kind_of(c, r_, t_) for c, r_, t_ in (
    ("WARRIOR", "TANK", None), ("MAGE", "TANK", None), ("PALADIN", "HEALER", None), ("HUNTER", "DAMAGER", 2),
    ("WARRIOR", None, None), ("MAGE", "DAMAGER", 2), ("DRUID", "DAMAGER", None), ("DRUID", "DAMAGER", 2),
    ("SHAMAN", None, 1), ("SHAMAN", None, 2), ("PALADIN", None, 1), ("PALADIN", "DAMAGER", 3), ("SHAMAN", None, None))}
check(list(kinds.values()) == ["tank", "tank", "caster", "hunter", "weapon", "caster", "caster", "weapon", "caster", "weapon",
                               "caster", "weapon", "weapon"], "wear: what gear is worth goes by role, talent tree, class: %r" % kinds)
cp.execute("PR.Put('%s', 'game.role', nil, 'local'); PR.PutRow('%s', 'fight', 'k', { known = true }, nil, 'network')" % (SWG, SWG))
# Relic classes: an empty ranged slot isn't one to fill for a Paladin, Druid or Shaman; one without any ranged skill
# can't use it
_ranged = {}
for cls, fill_ in (("PALADIN", False), ("DRUID", False), ("SHAMAN", False), ("WARRIOR", True)):
    sw_set(cls, 30, None)
    _ranged[cls] = sw().slots[18].fill
check(_ranged == {"PALADIN": False, "DRUID": False, "SHAMAN": False, "WARRIOR": True},
      "wear: an empty ranged slot is one to fill for a Warrior, not for a Paladin, Druid or Shaman: %r" % _ranged)
sw_set("MAGE", 30, None, None, None, None, None, cp.eval("{ swd = true }"))
check_all("wear: a Mage without Wands can't use the ranged slot, names what to learn",
          not_to_fill=not sw().slots[18].fill, names_wands=lua_plain(sw().slots[18].unusable) == ["Wands"])
# Worked out once: the same inputs hand out the same table and work nothing out; each input changed once is followed
sw_set("WARRIOR", 30, cp.eval("{ [5] = { itemID = 5, durability = { 40, 100 } }, [16] = { itemID = 16 } }"),
       cp.eval("{ [5] = 2, [16] = 2 }"), cp.eval("{ [5] = 20, [16] = 20 }"), cp.eval("{ [16] = 'INVTYPE_WEAPON' }"))
base = sw()
n0 = cp.eval("PR.slotWearComputes")
check(same(sw(), base) and cp.eval("PR.slotWearComputes") == n0, "wear: the same inputs: the same table, nothing worked out")
_not_followed = []


def follows(what, change, test):
    before = sw()
    n = cp.eval("PR.slotWearComputes")
    cp.execute(change.replace("G", "'%s'" % SWG))
    after = sw()
    if not (not same(after, before) and cp.eval("PR.slotWearComputes") == n + 1 and test(before, after)):
        _not_followed.append(what)
follows("the durability row", "local e = PR.Entry(G, 'durability'); e.value = { known = true, slots = { [5] = "
        "{ 10, 100 } } }; e.fp = 'x2'",
        lambda b, a: round(a.slots[5].dur, 3) == 10)
follows("the equipment row", "local e = PR.Entry(G, 'equipment'); e.value = { known = true, slots = { [5] = "
        "{ slot = 5, itemID = 5, itemLevel = 30 }, [16] = { slot = 16, itemID = 16 } } }; e.fp = 'x3'",
        lambda b, a: a.slots[5].item.itemLevel == 30 and round(a.slots[5].dur, 3) == 10)
follows("the level", "PR.Put(G, 'game.level', 40, 'local')", lambda b, a: a.slots[16].age == 20 and b.slots[16].age == 10)
follows("the class", "PR.Put(G, 'game.classFile', 'HUNTER', 'local')", lambda b, a: a.slots[16].weight == 0.55)
follows("the role", "PR.Put(G, 'game.role', 'TANK', 'local')", lambda b, a: b.kind == "hunter" and a.kind == "tank")
follows("the talent tree", "PR.PutRow(G, 'fight', 'k2', { known = true, tree = 2 }, nil, 'network')", lambda b, a: a.kind == "tank")
follows("an item's quality", "PR.Put(G, 'game.items', { [5] = { quality = 2, requiredLevel = 20 }, [16] = { quality = 4, "
        "requiredLevel = 20, equipLoc = 'INVTYPE_WEAPON' } }, 'local')",
        lambda b, a: a.slots[16].limit > b.slots[16].limit)
follows("an item's required level", "PR.Put(G, 'game.items', { [5] = { quality = 2, requiredLevel = 20 }, [16] = "
        "{ quality = 4, requiredLevel = 38, equipLoc = 'INVTYPE_WEAPON' } }, 'local')",
        lambda b, a: a.slots[16].age == 2)
follows("an item's equip location", "PR.Put(G, 'game.items', { [5] = { quality = 2, requiredLevel = 20 }, [16] = "
        "{ quality = 4, requiredLevel = 38, equipLoc = 'INVTYPE_2HWEAPON' } }, 'local')",
        lambda b, a: b.slots[17].fill and not a.slots[17].fill)
follows("the Pawn row", "local e = PR.Entry(G, 'pawn'); e.value = { known = true, slots = { [17] = true } }; e.fp = 'p2'",
        lambda b, a: a.slots[17].fill)
follows("the weapon skills", "local e = PR.Entry(G, 'weaponSkills'); e.value = { known = true, skills = { bow = true } }; "
        "e.fp = 's2'", lambda b, a: a.slots[18].unusable is None)
check(not _not_followed, "wear: worked out again when any of its 11 inputs changes (durability, equipment, level, class, role, talent tree, "
      "quality, required level, equip location, Pawn, weapon skills), and the value follows; not: %r"
      % _not_followed)
_kept, _n = sw(), cp.eval("PR.slotWearComputes")
cp.execute("PR.SetDurabilityMin(40)")
check(same(sw(), _kept) and cp.eval("PR.slotWearComputes") == _n,
      "wear: the durability minimum isn't an input of Fit (9 Dec 2026): nothing worked out again")
cp.execute("PR.SetDurabilityMin(30)")
cp.execute("PR.players['%s'] = nil" % SWG)
bg = wp.guid(LEAD)
check(wp.clients["Borin Stonehand"].eval("(function() local r = PR.Row('%s', 'pawn') "
                                          "return r and r.pawn and r.slots[1] and r.slots[11] and not r.slots[3] end)()" % bg),
      "pawn: a leader without Pawn knows the slots from the pawn row: %r"
      % (wp.clients["Borin Stonehand"].eval("(function() local r = PR.Row('%s', 'pawn') local t = {} "
                                            "if r then for k in pairs(r.slots or {}) do t[#t+1] = k end end "
                                            "return tostring(PR.RowStatus('%s', 'pawn')) .. ' ' .. table.concat(t, ',') end)()"
                                            % (bg, bg)),))
check(wp.clients["Borin Stonehand"].eval("PR.OwnRow('pawn').value") == "-", "pawn: without Pawn: -")
dec = lambda v: g47.PR.ITEM_BY_NAME["pawn"].decode(v)
check(not dec("-").pawn and dec("-").known and dec("0").pawn and not list(dec("0").slots.keys())
      and not dec("unknown").known and sorted(dec("1_110ab10a").slots.keys()) == [1, 11],
      "pawn: decode no Pawn, none, unknown, slots: %r" % ([(dec(v).known, dec(v).pawn, sorted(dec(v).slots.keys()))
                                                          for v in ("-", "0", "unknown", "1_110ab10a")],))
_own_pawn = wp.row(LEAD, LEAD, "pawn")[0]
check(_own_pawn.pawn and sorted(_own_pawn.slots.keys()) == [1, 11]
      and wp.g(LEAD).PR.CacheEntry(wp.guid(LEAD), "pawn").source == "local",
      "pawn: your own row holds the slots (Head, Finger 1), a local value")
check(not wp.row("Borin Stonehand", "Borin Stonehand", "pawn")[0].pawn, "pawn: without Pawn, the row says so")

# Fit follows Pawn (Holger, 8 Dec 2026: a tester's Spectral Necklace, which Pawn scores 13% higher, carried an
# arrow for the Thallium Choker, whose only claim was a higher item level, and the Choker would have rated New).
# Pawn's share of wear & tear: the same bends as age's, on how much better the upgrade is (5% Worn, 10% red, 20% Old)
pw = lambda pct: round(g47.PR.PawnWear(pct), 2)
check([pw(p) for p in (0, 2, 5, 8, 10, 13, 15, 20, 40)] == [0, 20, 50, 62, 70, 74.5, 77.5, 85, 85],
      "pawn wear: 0%% none, 5%% the yellow edge, 10%% the red edge, from 20%% what an Old item keeps: %r"
      % [pw(p) for p in (0, 2, 5, 8, 10, 13, 15, 20, 40)])
d2 = dec("2_b10pc204")
check(d2.scales == 2 and sorted(d2.slots.keys()) == [11, 12] and list(d2.percent.keys()) == [12] and d2.percent[12] == 4
      and d2.agree[11] == 1 and not dec("0_1105").known and not dec("2_").known,
      "pawn: decode two scales: Finger 1 only one agrees (no percent), Finger 2 both (4%%), no scales unknown")
# Two scales turned on in Pawn. Only an upgrade both find counts in Fit, by the smaller share; one only one finds
# is named in the tooltip. An item level upgrade (Pawn's option, no score upgrade) counts nowhere.
wp.clients[LEAD].execute("""
PawnCommon = { Scales = { Holy = {}, Protection = {}, Hidden = {} }, ShowItemLevelUpgrades = true }
function PawnIsScaleVisible(name) return name ~= "Hidden" end
PAWN_SCALES = { [60001] = { Holy = 0.25, Protection = 0.04 }, [60002] = { Holy = 0.3 } }
function PawnIsItemAnUpgrade(item)
    if item.ID == 60004 then return nil, 6 end
    local s = PAWN_SCALES[item.ID]
    if not s then return nil end
    local t = {}
    for name, share in pairs(s) do
        t[#t + 1] = { ScaleName = name, PercentUpgrade = share, ExistingItemLink = PAWN_UP[item.ID] or nil }
    end
    return t
end
GEAR_DB[60004][2] = 15
PR.RefreshOwnRows('pawn')""")
wp.fire(LEAD, "BAG_UPDATE_DELAYED")
wp.run(40)
check(wp.clients[LEAD].eval("PR.OwnRow('pawn').value") == "2_110ub204",
      "pawn: two scales: Head only Holy finds (30%%), Finger 1 both, the smaller 4%%; the boots' item level upgrade "
      "doesn't count: %r" % wp.clients[LEAD].eval("PR.OwnRow('pawn').value"))
def leader_slot(slot):
    return wp.clients["Borin Stonehand"].eval(
        "(function() local w = PR.SlotWear('%s') local s = w and w.slots[%d] "
        "return s and (tostring(s.pct) .. ' ' .. tostring(s.p and math.floor(s.p + 0.5))) end)()" % (bg, slot))
check(leader_slot(11) == "4 40", "pawn: the leader works out Finger 1's Pawn share from the row, 4%% better: %r"
      % leader_slot(11))
wp.clients[LEAD].execute("PAWN_SCALES[60001].Protection = 0.13; PR.RefreshOwnRows('pawn')")
wp.fire(LEAD, "BAG_UPDATE_DELAYED")
wp.run(70)
check(leader_slot(11) == "13 75", "pawn: 13%% better by both scales is red, Fit 25%% (the tester's necklace): %r"
      % leader_slot(11))
check(wp.clients["Borin Stonehand"].eval("PR.ProblemSlots('%s')[1].slot" % bg) == 11,
      "pawn: the leader's readiness names Finger 1 as an item in red")
dpp = click_minimap(wp, LEAD)
tip = wp.hover(LEAD, "Equipment/", -1)[0]
check(tip[3] == g47.PR.UPGRADE_SOME_TEXT % (1, 2) and not any(l.startswith("    Pawn") and "better" in l for l in tip),
      "pawn: an upgrade only one of two scales finds is named under the item level, not in Fit: %r" % (tip,))
tip = wp.hover(LEAD, "Equipment/", -11)[0]
check("    Pawn  13% better in the bags" in tip and "Fit  25%" in tip,
      "pawn: Finger 1's tooltip: Fit 25%%, Pawn 13%% better: %r" % (tip,))


# Another player's details: their rows over the network, no Drinks without mana, a row not here yet says why
w47.check(LEAD)
borin47 = w47.guid("Borin Stonehand")
g47.PR.detailsPanel.ShowFor(g47.PR.detailsPanel, borin47)
db = w47.details(LEAD)
check(db["rows"]["Consumables/Buff food"] == "0 left" and db["bars"]["Consumables/Buff food"] == (0, 10, RED)
      and "Consumables/Plain food" not in db["rows"]
      and db["rows"]["Consumables/Healing potions"] == "0 left" and db["bars"]["Consumables/Healing potions"] == (0, 5, RED)
      and "Consumables/Drinks" not in db["rows"] and "Consumables/Mana potions" not in db["rows"],
      "details: no Drinks and no Mana potions row for a player without mana: %r" % db["groups"][2])
check(db["doll"][16]["icon"] == 130016 and db["doll"][1]["icon"] == 130001, "details: network equipment row")
# "0 left" with no grade (Holger, 9 Dec 2026: a level 6 rogue's bars read as missing, their gun metal shade too dark):
# below level 10 Borin's empty Buff food and Healing potions keep "0 left", their track in a visible grey (the no-grade
# lamp's, 0.25, 0.24, 0.22, since 15 Dec 2026; 0.3, 0.32, 0.35 until then); from 10 the red track again
EMPTY_GREY = (0.25, 0.24, 0.22)
w47.members[1]["level"] = 8; w47.sync_roster(frames=False)
db = w47.details(LEAD)
check(db["rows"]["Consumables/Buff food"] == "0 left" and db["bars"]["Consumables/Buff food"][2] == NEUTRAL
      and tuple(round(x, 2) for x in db["empties"]["Consumables/Buff food"]) == EMPTY_GREY
      and tuple(round(x, 2) for x in db["empties"]["Consumables/Healing potions"]) == EMPTY_GREY,
      "details: an ungraded 0 left (level 8) draws its track in a visible grey, not the gun metal's dark shade: %r"
      % db["empties"])
TT = g47.LOAD_TESTS()
check(TT.EmptyTrackFault(w47.clients[LEAD].table_from([0.18, 0.2, 0.225])) is not None
      and TT.EmptyTrackFault(w47.clients[LEAD].table_from(list(EMPTY_GREY))) is None
      and TT.EmptyTrackFault(w47.clients[LEAD].table_from([0.27, 0.0765, 0.063])) is None,
      "self test rule: an empty track as dark as the old gun metal shade is a fault, the grey and the dark red are not")
w47.members[1]["level"] = 20; w47.sync_roster(frames=False)
db = w47.details(LEAD)
LIT_RED = tuple(round(x * 0.62 + gr_ * 0.38, 3) for x, gr_ in zip(RED, (0.043, 0.039, 0.035)))
check(tuple(round(x, 3) for x in db["empties"]["Consumables/Buff food"]) == LIT_RED,
      "details: back at level 20 the empty Buff food is graded again, its track red, lit (62%%, 15 Dec 2026): %r"
      % (db["empties"]["Consumables/Buff food"],))
dax47 = w47.guid("Dax Ironfoot")
g47.PR.detailsPanel.ShowFor(g47.PR.detailsPanel, dax47)
dd = w47.details(LEAD)
check(dd["groups"] == ["System: AddOns = Unknown; Framerate = Unknown; Network = Unknown",
                       "Talents: Unspent talent points = Unknown; Spells to learn = Unknown; "
                       "Weapon skills = Unknown",
                           "Bags: Bags = Unknown",
                           "Consumables: Buff food = Unknown; Drinks = Unknown; "
                           "Healing potions = Unknown; Mana potions = Unknown; Pet food = Unknown; Ammo = Unknown",
                           "Quests: Quest log = Unknown",
                           "Equipment: Durability = Unknown; Fit = Unknown"],   # their keys, where the values go
      "details: a player without AllSet (a Hunter: his Pet food and Ammo rows too): every key says Unknown: %r" % dd["groups"])
check(not dd["textColors"], "details: unknown rows: no colour: %r" % dd["textColors"])
# Unspent talent points: one is already too many
wt = World([dict(name=SOLO, cls="MAGE", addon=True, role="DAMAGER", level=20, map="Elwynn Forest", unspent=2)])
click_minimap(wt, SOLO)
t = wt.details(SOLO)
check(t["rows"]["Talents/Unspent talent points"] == "2 unspent"
      and t["bars"]["Talents/Unspent talent points"] == (2, 11, RED),
      "details: unspent talent points: \"2 unspent\", a red bar of the 11 points level 20 gives: %r"
      % (t["bars"].get("Talents/Unspent talent points"),))

# Where it opens: below and left of the minimap button; dragged, it keeps its place
o = click_minimap(w47, LEAD)
dpf = g47.AllSetDetailsPanel
check(dpf.point == "TOPRIGHT" and w47.clients[LEAD].eval("AllSetDetailsPanel.rel == AllSetMinimapButton")
      and dpf.relPoint == "BOTTOMLEFT", "details: opens below and left of the minimap button")
dpf.left, dpf.top = 120.4, 640.6
dpf.sc.OnDragStart(dpf); dpf.sc.OnDragStop(dpf)
check(saved(g47, "detailsPos").x == 120 and saved(g47, "detailsPos").y == 641, "details: its place is saved")
g47.PR.HideDetailsPanel()
click_minimap(w47, LEAD)
check((dpf.point, dpf.x, dpf.y) == ("TOPLEFT", 120, 641), "details: opens where it was left")
# A saved place keeps only the corner, never a width: dragged and opened again, still 300 px (Holger in game, 3 Dec 2026,
# thought it looked 270; his screenshot measures 300)
check(dpf.w == 2 * 276 + 16 + 24 and sorted(saved(g47, "detailsPos").keys()) == ["x", "y"],
      "details: still as wide after a drag and reopening: %r" % ((dpf.w, list(saved(g47, "detailsPos").keys())),))
# The game's own window (Holger, 3 Dec 2026, like the Reputation window): ButtonFrameTemplate when the game has it, its
# portrait, close button and inset; the name in the title bar; the panel's own dark frame without it
ww = World([dict(name=SOLO, cls="PALADIN", addon=True, role="TANK", level=20, map="Elwynn Forest", window=True)])
click_minimap(ww, SOLO)
wd_ = ww.details(SOLO)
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
# No zone from the game: "Location unknown"; no SetPortraitTexture: the class icon as the portrait; no
# CLASS_ICON_TCOORDS: no class crest between the slots
wu = World([dict(name=SOLO, cls="PALADIN", addon=True, role="TANK", level=20, map=None, new_rules=True)])
wu.clients[SOLO].execute("PR.GameAPI.SetPortraitTexture = nil")
click_minimap(wu, SOLO)
check(wu.details(SOLO)["sub2"] == "Location unknown" and wu.details(SOLO)["sub3"] == "|cffff9933Ready enough, I suppose|r",
      "details: no zone: Location unknown, the phrase below it: %r %r" % (wu.details(SOLO)["sub2"], wu.details(SOLO)["sub3"]))
pu = wu.g(SOLO).AllSetDetailsPanel.portrait
check(pu.tex == "Interface\\TargetingFrame\\UI-Classes-Circles"
      and (pu.tcL, pu.tcR, pu.tcT, pu.tcB) == (0, 0.25, 0.5, 0.75),
      "details: without SetPortraitTexture the portrait is the paladin's class icon: %r" % ((pu.tex, pu.tcL, pu.tcR, pu.tcT, pu.tcB),))
wv = World([dict(name=SOLO, cls="PALADIN", addon=True, role="TANK", level=20, map="Elwynn Forest")])
wv.clients[SOLO].execute("CLASS_ICON_TCOORDS = nil")
click_minimap(wv, SOLO)
figv = wv.clients[SOLO].eval("(function() for _, l in ipairs(AllSetDetailsPanel.lines) do if rawget(l, 'doll') "
                             "then return l.doll.figure end end end)()")
check(figv is not None and not figv.shown, "details: no class crest without CLASS_ICON_TCOORDS")

# The character in 3D between the slots (Holger, 3 Dec 2026), like the game's Character window: the whole body,
# 170 px wide and as tall as the doll, below the slots, while the game draws the player; the crest otherwise
DOLL_LUA = "(function() for _, l in ipairs(AllSetDetailsPanel.lines) do if rawget(l, 'doll') then return l.doll end end end)()"
wm = World([dict(name=SOLO, cls="PALADIN", addon=True, role="TANK", level=20, map="Elwynn Forest")])
gm = wm.g(SOLO)
click_minimap(wm, SOLO)
for _ in range(6):
    gm.PR.RefreshDetailsPanel()
dm = wm.clients[SOLO].eval(DOLL_LUA)
ch = dm.character
check(ch.kind == "PlayerModel" and ch.shown and ch.modelUnit == "player" and not dm.figure.shown
      and (ch.w, ch.h) == (170, 381) and (ch.point, ch.relPoint, ch.x, ch.y) == ("TOP", "TOP", 0, 0),
      "details: your own character in 3D between the slots, 170 x 381 (as tall as the paper doll), no crest: %r"
      % ((ch.kind, ch.shown, ch.modelUnit, dm.figure.shown, ch.w, ch.h),))
check(ch.setUnits == 1, "details: the game is given the character once, not on every redraw: %r" % ch.setUnits)
# Redraws never hide the character or its paper doll, not even for a moment: the game would reload the model, a black
# frame on every redraw (Holger in game, 3 Dec 2026)
def hides_of(*objs): return tuple(gm.rawget(o, "hides") or 0 for o in objs)
hides0 = hides_of(dm, ch)
for _ in range(10):
    gm.PR.RefreshDetailsPanel()
check(hides_of(dm, ch) == hides0 and dm.shown and ch.shown and ch.setUnits == 1,
      "details: redraws never hide the character or the paper doll: %r -> %r"
      % (hides0, hides_of(dm, ch)))
# A new equipment row (a gear swap) draws the character again, with what they wear now
wm.clients[SOLO].execute("EQUIPPED[10] = 25")
wm.fire(SOLO, "PLAYER_EQUIPMENT_CHANGED", 10, False)
wm.run(2)
gm.NOW = wm.now; gm.PR.RefreshDetailsPanel()
check(ch.setUnits == 2, "details: an equipment change draws the character again: %r" % ch.setUnits)
# Closed, nothing is drawn or loaded
gm.PR.HideDetailsPanel()
wm.run(5)
check(ch.setUnits == 2 and not gm.AllSetDetailsPanel.shown, "details: no character loaded while the panel is closed")

# A party member: in 3D while near, the crest while out of sight (too far, another zone) or offline, and back
wp = World(details_party())
gp = wp.g(LEAD)
borin = wp.guid("Borin Stonehand")
wp.check(LEAD)
gp.NOW = wp.now
gp.PR.detailsPanel.ShowFor(gp.PR.detailsPanel, borin)
wp.details(LEAD)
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
d = wp.details(LEAD)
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
d = wp.details(LEAD)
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
d = wp.details(LEAD)
tabs = {t.guid: t.grey for t in wp.clients[LEAD].eval("(function() " + tabs_lua + " end)()").values()}
check(d["notice"] is None and len(d["groups"]) == 6 and d["sub2"] and pf.portrait.desaturated is False
      and tabs.get(borin) is False and dp.shown,
      "details: back online, the categories, the location and the colours return: %r"
      % ((d["notice"], d["sub2"], pf.portrait.desaturated, tabs.get(borin)),))
# Garbage: a redraw makes almost none (it redraws twice a second)
click_minimap(w47, LEAD)
g47.collectgarbage("collect"); g47.collectgarbage("stop")
k0 = g47.collectgarbage("count")
for _ in range(120):
    g47.PR.RefreshDetailsPanel()
kb = g47.collectgarbage("count") - k0
g47.collectgarbage("restart")
check(kb / 120 < 1, "details: a redraw makes less than 1 KB of garbage (%.2f KB)" % (kb / 120))
g47.PR.HideDetailsPanel()

# 47b. The bars' tooltips (Holger, 3 Dec 2026): each bar lists what it counts, item by item, and what doesn't count,
# then its colour scale. The lists are rows of their own (bagList, foodList), fetched only while the mouse is on a bar:
# a check never asks for them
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






w47b = logged_in(World(tips_party()), LEAD, "Borin Stonehand")
gb47b = w47b.g("Borin Stonehand")
check(gb47b.PR.OwnRow("foodList").value == "3220:3:b:15,4542:14:f:15,4540:20:f:1,118:5:h:1:80,929:2:h:12:320,5512:1:s:1,"
      "1710:1:h:21:520", "tooltips: the food list: every food, drink, potion and Healthstone with its count, kinds, "
      "required level and what a potion restores, stacks added up, no drinks without mana, no bandage: %s"
      % gb47b.PR.OwnRow("foodList").value)
check(gb47b.PR.OwnRow("food").value == "0_b:15:3,f:1:20,f:15:14,h:1:5:80,h:12:2:320,h:21:1:520,s:1:1"
      and own_food_counts(w47b.clients["Borin Stonehand"]) == "3,-,2,-",
      "tooltips: the food row has the same numbers by kind and level, sorted, and the rules count what the list's "
      "tooltips count: %s" % gb47b.PR.OwnRow("food").value)
check(gb47b.PR.OwnRow("bagList").value == "0:0:2/16,1:?:10/20,5:35000:4/6:1.11",
      "tooltips: the bag list: each bag, its item ID (0 the backpack, ? unknown), free and total slots, a special "
      "bag's type: %s" % gb47b.PR.OwnRow("bagList").value)
start = len(w47b.sent)
w47b.slash(LEAD, ""); w47b.run(30)
check(not kinds_sent(w47b, start, "bagList") and not kinds_sent(w47b, start, "foodList"),
      "tooltips: a check never asks for the lists")
g47b = w47b.g(LEAD)
B = w47b.guid("Borin Stonehand")
check(g47b.PR.RowStatus(B, "foodList") == "pending" and g47b.PR.RowStatus(B, "food") == "here",
      "tooltips: the list's fingerprint is heard, its row isn't fetched")
g47b.TICK()
g47b.PR.ShowDetailsPanel(B)
w47b.details(LEAD)
w47b.run(3)         # let the first fingerprints settle
# The Bags rows' list comes as the panel opens (223-alpha self test: fetched only on a hover, it was an hour old when the
# next hover came); the food list still only on a hover
check(g47b.PR.RowStatus(B, "bagList") == "here" and g47b.PR.RowStatus(B, "foodList") == "pending",
      "tooltips: the panel opened on a player fetches their bag list, not their food list",
      [g47b.PR.RowStatus(B, "bagList"), g47b.PR.RowStatus(B, "foodList")])
# Cache: a player is in sync without the lists
start = len(w47b.sent)
t = tip_lines(w47b, LEAD, "Consumables/Buff food")
check(t == ["Buff food  3 left", " ", "Checking...", " ", " "],
      "tooltips: until the list is here: the row's value on the badge, Checking... and the scale: %r" % t)
w47b.run(2)
asked = kinds_sent(w47b, start)
check([kind_letter(m) for m in asked] == ["K", "I"] and is_kind(asked[0], "K", "foodList"),
      "tooltips: the mouse on the bar asks for that player's list alone, and it comes: %r" % asked)

# Spacing of the grouped tooltips (Holger, 6 Dec 2026; the one hover, 13 Dec 2026): a gap after the header, one before
# Doesn't count, the scale's room after a gap, the rule last in the footer after its gap. Checked by line kind, not as
# whole lists, so a changed wording can't hide a lost gap.
def spacing(t, doesnt, what):
    d = next((n for n, x in enumerate(t) if x.startswith("Doesn't count")), None)
    check_all("tooltips spacing: %s: a gap after the header, Counts first, a gap before Doesn't count, the scale's gap "
              "and line, the footer's gap, the rule last: %r" % (what, t),
              header=t[1] == " " and t[2] == "Counts",
              before_doesnt=(d is not None) == doesnt and (d is None or t[d - 1] == " "),
              scale=t[-4:-1] == [" ", " ", " "] and t[-5] != " ",
              footer=t[-1].startswith("Each must"))
t = tip_now(w47b, LEAD)
# (Plain food's tooltip until 7 Dec 2026, with its "Doesn't count"; buff food counts at any level up to the player's)
check(t == ["Buff food  3 left", " ", "Counts", "|cffffffffItem 3220|r ×3  level 15", " ", " ", " ",
            "Each must be level 20 or lower."],
      "tooltips: once here, the tooltip fills again by itself: what counts with its count and level, the rule in the "
      "footer: %r" % t)
check(tip_scale(g47b) == ("buffFood", 3, ["0", "1", "5", "10 or more"]),
      "tooltips: the Buff food scale marks the buff food, from 0 to 10 or more: %r" % (tip_scale(g47b),))
spacing(t, False, "Buff food")
g47b.HIDE_TIPS()
t = tip_lines(w47b, LEAD, "Consumables/Healing potions")
# In plain words (Holger, 4 Dec 2026, after user tests): the rule once under the title with the number for this player
# (940 health: 94), what one potion heals, then why each other one doesn't count; Healthstones left out: not potions
check(t == ["Healing potions  2 left", " ", "Counts", "|cffffffffItem 929|r ×2  heals 34%", " ", "Doesn't count",
            "Item 1710 ×1  not yet usable", "Item 118 ×5  heals 9%", " ", " ", " ",
            "Each must heal at least 10% of full health and be usable at level 20."],
      "tooltips: healing potions, from the same list without asking again: the rule with this player's number, "
      "what one potion heals; each group strongest first, one under 10%% says what it heals, one above the player's level is not yet usable, "
      "a Healthstone isn't listed: %r" % t)
spacing(t, True, "Healing potions")
check(tip_scale(g47b)[1] == 2 and tip_scale(g47b)[2][3] == "5 or more left",
      "tooltips: potions' scale runs from 0 to 5 or more left, the bar's words")
g47b.HIDE_TIPS()
# In combat (the one hover, 13 Dec 2026): the game hides Borin's full health from the leader's client before it ever
# gave it (secret, PR.Secret): a potion that counts says "heals Unknown in combat", muted, and the footer says why
c47b = w47b.clients[LEAD]
# (no maxima row from his own AllSet yet either)
saved_mx = g47b.PR.Row(B, "maxima")
c47b.execute("HEALTH_SECRET = true; PR.Put(%r, 'game.healthMax', nil, 'local'); PR.RefreshGameRows(%r, PR.UnitForGUID(%r))"
             % (B, B, B))
c47b.execute("PR.PutRow(%r, 'maxima', 'fp-none', { known = false }, nil, 'network')" % B)
check(g47b.PR.Get(B, "game.maximaHidden") is True, "tooltips: in combat the game's maxima are hidden (game.maximaHidden)")
t = tip_lines(w47b, LEAD, "Consumables/Healing potions")
hidden_row = [i for i, l in enumerate(t) if l.endswith("heals Unknown in combat")]
check(hidden_row and tuple(round(x, 2) for x in list(g47b.SHOWN_TIP().colors[hidden_row[0] + 1].values())[:3]) == (0.5, 0.5, 0.5)
      and "The game hides full health in combat." in t[-1],
      "tooltips: in combat, a potion that counts heals Unknown in combat, muted, the footer says why: %r" % t)
g47b.HIDE_TIPS()
c47b.execute("HEALTH_SECRET = nil; PR.RefreshGameRows(%r, PR.UnitForGUID(%r))" % (B, B))
g47b.PR.PutRow(B, "maxima", "fp-back", saved_mx, None, "network")
check(g47b.PR.Get(B, "game.maximaHidden") is None and g47b.PR.Get(B, "game.healthMax"),
      "tooltips: out of combat the maximum is back, nothing hidden")
# A potion counts by the share of health or mana it restores (Holger, 4 Dec 2026: at level 22, 1 Healing Potion and 5
# Lesser Healing Potions showed "1 left", the Lesser ones "Level 3, too low")
_g = w47b.g(LEAD)
check([_g.PR.PotionAmount(x) for x in ("restores 140 to 180 health", "stellt 140 bis 180 punkt(e) gesundheit",
                                       "instantly restores 100 health", "restores 1,050 to 1,750 health",
                                       "stellt 1.050 bis 1.750 punkt(e) gesundheit", "restores health")]
      == [160, 160, 100, 1400, 1400, None],
      "potions: the amount: the average of a range, a single number, thousands separators in English and German, none")
check([_g.PR.PotionAmount(x, w) for x, w in (("restores 90 to 150 mana and 112 to 188 health", "health"),
                                              ("restores 90 to 150 mana and 112 to 188 health", "mana"),
                                              ("stellt 90 bis 150 punkt(e) mana und 112 bis 188 punkt(e) gesundheit wieder her",
                                               "gesundheit"),
                                              ("stellt 90 bis 150 punkt(e) mana und 112 bis 188 punkt(e) gesundheit wieder her",
                                               "mana"))]
      == [150, 120, 150, 120],
      "potions: the amount of one resource is the range right before its word (a Rejuvenation Potion names two)")
# PR.FoodFit (Rules.lua) for a health potion: amount, the player's maximum health and level, the potion's required level
_fit_lua = w47b.clients[LEAD].eval("""function(amount, max, level, required)
    local why, share = PR.FoodFit({ potion = true, health = true, amount = amount, level = required }, level, max, nil)
    return { why, share }
end""")
_fit = lambda *a: (lambda t: [t[1], t[2]])(_fit_lua(*a))
check(_fit(160, 1030, 22, 3) == [None, 16] and _fit(80, 1030, 22, 1) == ["w", 8] and _fit(100, 1000, 22, 1) == [None, 10]
      and _fit(None, 1030, 22, 3) == ["l", None] and _fit(160, None, 22, 3) == ["l", None]
      and _fit(160, None, 22, 7) == [None, None] and _fit(None, None, 22, 6) == ["l", None],
      "potions: count from 10% of the maximum, the share rounded; with no amount or maximum, 15 levels decide")
p_pot = party()[:2]
p_pot[1]["contents"] = {0: {1: [929, 1], 2: [858, 5], 3: [118, 3], 4: [2455, 2]}}
p_pot[1]["level"] = 22                  # the leader sees him at 22 too: its rules count with its own view (1030 health)
w_pot = World(p_pot)
g_pot = w_pot.g("Borin Stonehand")
own_level(w_pot, "Borin Stonehand", 22)
g_pot.PR.RefreshOwnRows("food")
check(own_food_counts(w_pot.clients["Borin Stonehand"]) == "0,-,6,-"
      and g_pot.PR.OwnRow("foodList").value == "929:1:h:12:320,858:5:h:3:160,118:3:h:1:80",
      "potions: Holger's bags at level 22 (1030 health): the Healing Potion (31%%) and 5 Lesser Healing Potions (16%%) "
      "count, Minor Healing Potions (8%%) don't: %r %r" % (g_pot.PR.OwnRow("food").value, g_pot.PR.OwnRow("foodList").value))
_raw_pot = g_pot.PR.OwnRow("food").value
g_pot.HEALTH_SECRET = True
g_pot.PR.RefreshOwnRows("food")
check(g_pot.PR.OwnRow("food").value == _raw_pot, "potions: maximum health secret (combat): the row is raw numbers, "
      "it doesn't change")
g_pot.HEALTH_SECRET = None
w_pot2 = World(p_pot)
g_pot2 = w_pot2.g("Borin Stonehand")
own_level(w_pot2, "Borin Stonehand", 22)
g_pot2.PR.GameAPI.UnitHealthMax = None
g_pot2.PR.RefreshOwnRows("food")
check(g_pot2.PR.OwnRow("food").value == _raw_pot,
      "potions: a game that never says the player's maximum sends the same row: %r" % g_pot2.PR.OwnRow("food").value)
w_pot.check(LEAD)
gl_pot = w_pot.g(LEAD)
gl_pot.PR.ShowDetailsPanel(w_pot.guid("Borin Stonehand")); w_pot.run(1)
t = tip_lines(w_pot, LEAD, "Consumables/Healing potions")
w_pot.run(2)
t = tip_lines(w_pot, LEAD, "Consumables/Healing potions")
check(t[2:7] == ["Counts", "|cffffffffItem 929|r ×1  heals 31%",
                "|cffffffffItem 858|r ×5  heals 16%", " ", "Doesn't count"],
      "potions: the leader's tooltip says what one of each potion heals: %r" % t)
gl_pot.HIDE_TIPS()
# The number in the rule is the leader's view of Borin's maximum health; unknown (secret, or never said): no number
_B = w_pot.guid("Borin Stonehand")
gl_pot.PR.Put(_B, "game.healthMax", 1030, "local")
gl_pot.PR.GameAPI.UnitHealthMax = None
t = tip_lines(w_pot, LEAD, "Consumables/Healing potions")
check(t[-1] == "Each must heal at least 10% of full health and be usable at level 22.", "potions: the rule has no total, "
      "only the player's level: %r" % t[-1])
gl_pot.HIDE_TIPS()
gl_pot.PR.Put(_B, "game.healthMax", None, "local")
t = tip_lines(w_pot, LEAD, "Consumables/Healing potions")
check(t[-1] == "Each must heal at least 10% of full health and be usable at level 22.", "potions: no maximum known, the same rule: %r" % t[-1])
gl_pot.HIDE_TIPS()
check(gl_pot.PR.Get(_B, "game.manaMax") is None, "potions: a warrior has no maximum mana")
# Mana potions: restores, of full mana; only Healthstones not counted: no Not counted heading
p_mana = party()[:3]
p_mana[2]["contents"] = {0: {1: [3385, 2], 2: [2455, 4], 3: [5512, 1], 4: [1205, 3], 5: [159, 5]}}   # 159: water, level 1
w_mana = World(p_mana)
_cira = p_mana[2]["name"]
own_level(w_mana, _cira, 20)
w_mana.g(_cira).PR.RefreshOwnRows("food")
w_mana.check(LEAD)
gm = w_mana.g(LEAD)
gm.PR.ShowDetailsPanel(w_mana.guid(_cira)); w_mana.run(1)
tip_lines(w_mana, LEAD, "Consumables/Mana potions"); w_mana.run(2)
t = tip_lines(w_mana, LEAD, "Consumables/Mana potions")
check(t[0].startswith("Mana potions  ") and t[-1] == "Each must restore at least 10% of full mana and be usable at level 19."
      and all(" restores " in x for x in t[3:-4]) and "Counts" in t and not any(x.startswith("Doesn't count") for x in t),
      "potions: mana potions say restores, of full mana, with the number: %r %r" % (t, gm.PR.Get(w_mana.guid(_cira), "game.manaMax")))
spacing(t, False, "Mana potions")
gm.HIDE_TIPS()
tip_lines(w_mana, LEAD, "Consumables/Drinks"); w_mana.run(2)
t = tip_lines(w_mana, LEAD, "Consumables/Drinks")
check(t[0] == "Drinks  3 left" and t[-1] == "Each must be level 4 to 19." and "Counts" in t
      and any("Item 1205" in x and x.endswith("level 15") for x in t)
      and t[t.index("Doesn't count") + 1] == "Item 159 ×5  level 1, too low",
      "drinks: the rule, then Counts and Doesn't count as the potions' tooltips have them, a drink 15 levels below the "
      "player too low (test coverage audit, 9 Dec 2026: no food tooltip had shown Doesn't count since Plain food went): %r" % t)
spacing(t, True, "Drinks")
gm.HIDE_TIPS()
t = tip_lines(w_mana, LEAD, "Consumables/Healing potions")
check(t[-1].startswith("Each must heal at least 10% of full health") and "Counts" not in t
      and not any(x.startswith("Doesn't count") for x in t) and "Item 5512" not in " ".join(t),
      "potions: a Healthstone alone isn't listed, so no Counts and no Doesn't count heading (empty sections go): %r" % t)
gm.HIDE_TIPS()

t = tip_lines(w47b, LEAD, "Consumables/Buff food")
check(t == ["Buff food  3 left", " ", "Counts", "|cffffffffItem 3220|r ×3  level 15", " ", " ", " ",
            "Each must be level 20 or lower."], "tooltips: buff food: %r" % t)
spacing(t, False, "Buff food")
g47b.HIDE_TIPS()
start = len(w47b.sent)
t = tip_lines(w47b, LEAD, "Bags/Bags")
w47b.run(2)
t = tip_now(w47b, LEAD)
check(t == ["Bags  12/36 free", " ", "Backpack  2/16 free", "Bag 1  10/20 free", " ", " ", " ", "Click: what is in them."],
      "tooltips: Bags lists each normal bag, by name or its slot when the game doesn't say which bag; the click in the "
      "footer: %r" % t)
check(tip_scale(g47b) == ("bags", 12, ["0", "1", "8", "12 or more"]),
      "tooltips: the bag scale runs over the free slots a run needs at level 20, marked at the 12 free (Holger, 22 Dec 2026: "
      "not a percentage): %r" % (tip_scale(g47b),))
check(kinds_sent(w47b, start) == [], "tooltips: the bag list, here since the panel opened, isn't asked for on a hover",
      kinds_sent(w47b, start))
g47b.HIDE_TIPS()
t = tip_lines(w47b, LEAD, "Bags/Reagent Bag")
check(t == ["Reagent Bag  4/6 free", " ", "Item ID 35000  4/6 free", " ", "Click: what is in them."],
      "tooltips: a special bag lists its bags only, no colour scale (it has no grade, Holger, 7 Dec 2026): %r" % t)
g47b.HIDE_TIPS()

# A change while nobody looks costs one F message, no row; the next look asks for the new one
gb47b.CONTENTS[0][1][2] = 2
w47b.fire("Borin Stonehand", "BAG_UPDATE_DELAYED")
start = len(w47b.sent)
w47b.run(40)
check(not kinds_sent(w47b, start, "foodList") and g47b.PR.RowStatus(B, "foodList") == "pending",
      "tooltips: a changed list isn't fetched while nobody looks: %r" % kinds_sent(w47b, start))
t = tip_lines(w47b, LEAD, "Consumables/Buff food")
check(t[2] == "Counts" and t[3] == "|cffffffffItem 3220|r ×3  level 15",
      "tooltips: while the new list is on its way, the last one held is shown without its total (it would disagree "
      "with the bar, 223-alpha): %r" % t)
start = len(w47b.sent)
w47b.run(2)
check([kind_letter(m) for m in kinds_sent(w47b, start)] == ["K", "I"],
      "tooltips: the new list is asked for: %r" % kinds_sent(w47b, start))
t = tip_now(w47b, LEAD)
check(t[3] == "|cffffffffItem 3220|r ×2  level 15", "tooltips: the new list replaces it by itself: %r" % t)
g47b.HIDE_TIPS()
# Your own panel: your own lists, nothing sent
start = len(w47b.sent)
g47b.PR.ShowDetailsPanel(g47b.PR.myGUID)
w47b.details(LEAD)
t = tip_lines(w47b, LEAD, "Consumables/Healing potions")
w47b.run(2)
check(t[0].startswith("Healing potions") and "Checking..." not in t and not kinds_sent(w47b, start, "foodList"),
      "tooltips: your own list is at hand, nothing asked: %r" % t)
g47b.HIDE_TIPS()
# The sync report: lists never fetched don't make a player out of sync
g47b.PR.HideDetailsPanel()
cache = w47b.sync(LEAD)
check("Players in sync = 3 of 5" in cache, "tooltips: lists not fetched don't count against sync: " + cache[:200])
# An AllSet without the lists: Unknown, older AllSet
w47c = World(tips_party())
w47c.clients["Borin Stonehand"].execute(
    "for i = #PR.ITEMS, 1, -1 do if PR.ITEMS[i].onDemand then table.remove(PR.ITEMS, i) end end; "
    "PR.IndexItems()")
w47c.check(LEAD)
g47c = w47c.g(LEAD)
g47c.TICK()
g47c.PR.ShowDetailsPanel(w47c.guid("Borin Stonehand"))
w47c.details(LEAD)
t = tip_lines(w47c, LEAD, "Consumables/Buff food")
check(t == ["Buff food  3 left", " ", "Unknown, older AllSet", " ", " "], "tooltips: an AllSet without the lists: %r" % t)
g47c.HIDE_TIPS()

# 47d. The bag window (Holger, 4 Dec 2026): a click on a Bags row shows that player's bags of that type, with what is
# in them. The contents are a row of their own (bagContents), fetched only while the window shows them
BC = "0:0:16=3220x3,4542x10,1205x5,4540x20,118x5,1251x10,929x2,5512,1710/1:?:20=4542x4/5:35000:6:1.11="
w47d = logged_in(World(tips_party()), LEAD, "Borin Stonehand")
gb47d = w47d.g("Borin Stonehand")
check(gb47d.PR.OwnRow("bagContents").value == BC,
      "bag window: the row: each bag, its item ID, slots and type, then every slot in order, a stack's count, "
      "empty slots at the end left out: %s" % gb47d.PR.OwnRow("bagContents").value)
start = len(w47d.sent)
w47d.slash(LEAD, ""); w47d.run(30)
check(not kinds_sent(w47d, start, "bagContents"), "bag window: a check never asks for what is in the bags")
g47d = w47d.g(LEAD)
B = w47d.guid("Borin Stonehand")
check(g47d.PR.RowStatus(B, "bagContents") == "pending", "bag window: its fingerprint is heard, its row isn't fetched")
g47d.TICK()
g47d.PR.ShowDetailsPanel(B)
w47d.details(LEAD)
check(not g47d.DEBUG_BAGS().shown, "bag window: closed until a row is clicked")
t = tip_lines(w47d, LEAD, "Bags/Bags")
check(t[-1] == "Click: what is in them.", "bag window: the Bags bar's tooltip says a click shows what is in them, in the "
      "footer: %r" % t)
t_ = g47d.DEBUG_HOVER("Bags/Bags", "bar", "AllSetDetailsPanel", True)
cols_ = [tuple(round(x, 2) for x in c.values()) for c in t_.colors.values()]
check(list(t_.lines.values())[-1] == "Click: what is in them." and cols_[-1] == (0.66, 0.66, 0.66),
      "bag window: the click hint is the footer's grey, not the green that means good: %r" % (cols_,))
start = len(w47d.sent)
check(g47d.DEBUG_CLICK("Bags/Bags", "bar"), "bag window: the Bags bar takes a click")
d = g47d.DEBUG_BAGS()
check(d.shown and d.title == "Borin Stonehand: Bags" and d.status == "Checking..." and not list(d.bags.values()),
      "bag window: opens at once, Checking... until the bags are here: %r" % [d.shown, d.title, d.status])
check(g47d.DEBUG_ROW_SELECTED("Bags/Bags") and not g47d.DEBUG_ROW_SELECTED("Bags/Reagent Bag"),
      "bag window: the row clicked shows a gold outline, the other doesn't")
check(g47d.DEBUG_ROW_SELECTED_END("Bags/Bags") == "stripe",
      "bag window: the open row's outline starts and ends at its stripe's edges, not 6 px in and 4 px short (8 Dec 2026)")
check(list(g47d.SHOWN_TIP().lines.values())[-1] == "Click: close the bag window.",
      "bag window: the tooltip under the mouse says what a click does now: %r" % list(g47d.SHOWN_TIP().lines.values()))
g47d.HIDE_TIPS()
w47d.run(3)
w47d.details(LEAD)
sent = kinds_sent(w47d, start, "bagContents")
check([kind_letter(m) for m in sent] == ["K", "I"] and B[-8:] in sent[0],
      "bag window: the click asks for that player's bags alone, and they come: %r" % sent)
d = g47d.DEBUG_BAGS()
check(d.status is False and list(d.bags.values()) == ["Backpack  7/16 free", "Bag 1  19/20 free"],
      "bag window: Bags shows the normal bags only, each with its name and free slots: %r" % list(d.bags.values()))
slots = list(d.slots.values())
check(len(slots) == 36 and slots[:10] == ["3220 x3", "4542 x10", "1205 x5", "4540 x20", "118 x5", "1251 x10",
                                          "929 x2", "5512", "1710", ""] and slots[16] == "4542 x4" and slots[17] == "",
      "bag window: every slot in order, a stack's count, empty slots empty: %r" % slots[:18])
# An empty slot is drawn by AllSet itself (Holger's pick A, 8 Dec 2026): the game's UI-Backpack-EmptySlot drew
# nothing on Forever, so empty slots were blank space and an empty bag a tall blank band (229's gallery card)
empty = list(d.cells.values())[9]
check(not empty.icon.shown and empty.bg.tex is None and empty.bg.r is not None and empty.fill.tex is None
      and empty.fill.r is not None and empty.fill.shown is not False,
      "bag window: an empty slot is a square AllSet draws itself, no game texture: %r"
      % [empty.bg.tex, empty.bg.r, empty.fill.r if empty.fill else None])
item = list(d.cells.values())[7]
item.sc.OnEnter(item)
check(g47d.GameTooltip.item == "id:5512", "bag window: hovering a slot shows the game's tooltip of its item: %r"
      % g47d.GameTooltip.item)
g47d.HIDE_TIPS()
# The other row switches, the same row closes
check(g47d.DEBUG_CLICK("Bags/Reagent Bag", 0), "bag window: the Reagent Bag key takes a click")
w47d.details(LEAD)
d = g47d.DEBUG_BAGS()
check(d.shown and d.title == "Borin Stonehand: Reagent Bag" and len(list(d.bags.values())) == 1
      and list(d.bags.values())[0].endswith("6/6 free") and list(d.slots.values()) == [""] * 6,
      "bag window: a special bag's row shows its bags only: %r" % [d.title, list(d.bags.values())])
check(g47d.DEBUG_ROW_SELECTED("Bags/Reagent Bag") and not g47d.DEBUG_ROW_SELECTED("Bags/Bags"),
      "bag window: the outline moves to the row clicked")
g47d.DEBUG_CLICK("Bags/Reagent Bag", "bar")
w47d.details(LEAD)
check(not g47d.DEBUG_BAGS().shown and not g47d.DEBUG_ROW_SELECTED("Bags/Reagent Bag"),
      "bag window: clicking the same row again closes it, and its outline goes")
# A change while the window shows it is fetched again; while it is closed, it isn't
g47d.DEBUG_CLICK("Bags/Bags", "bar")
gb47d.CONTENTS[1][2] = gb47d.CONTENTS[1][1]
gb47d.CONTENTS[1][1] = None
w47d.fire("Borin Stonehand", "BAG_UPDATE_DELAYED")
start = len(w47d.sent)
seen47d = set()                     # what the window showed while the new bags were on their way
for _ in range(80):
    w47d.run(0.5); w47d.details(LEAD)
    d = g47d.DEBUG_BAGS()
    seen47d.add((d.status, len(list(d.bags.values()))))
d = g47d.DEBUG_BAGS()
slots = list(d.slots.values())
check(slots[16] == "" and slots[17] == "4542 x4" and kinds_sent(w47d, start, "bagContents"),
      "bag window: a change while it shows is fetched and drawn: %r" % slots[16:18])
# Holger, 8 Dec 2026: the open window gave way to "Checking..." while the changed bags were on their way. It keeps the
# bags it showed until the new ones are here
check(seen47d == {(False, 2)}, "bag window: keeps showing the last bags while the new ones are on their way, never "
      "Checking...: %r" % sorted(seen47d, key=str))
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
gb47d.CONTENTS[1][1] = gb47d.CONTENTS[1][2]
gb47d.CONTENTS[1][2] = None
w47d.fire("Borin Stonehand", "BAG_UPDATE_DELAYED")
start = len(w47d.sent)
for _ in range(80):
    w47d.run(0.5); w47d.details(LEAD)
check(not [m for m in kinds_sent(w47d, start, "bagContents") if m.startswith("K") or m.startswith("I")],
      "bag window: a change while it is closed isn't fetched: %r" % kinds_sent(w47d, start, "bagContents"))
# Opened again after that change: the bags held show at once, the new ones follow
check(g47d.PR.RowStatus(B, "bagContents") == "pending", "bag window: the change made while it was closed is announced")
g47d.DEBUG_CLICK("Bags/Bags", "bar")
w47d.details(LEAD)
d = g47d.DEBUG_BAGS()
slots = list(d.slots.values())
check(d.shown and d.status is False and slots[16] == "" and slots[17] == "4542 x4",
      "bag window: opened while newer bags are on their way, it shows the last bags held at once, not Checking...: %r"
      % [d.status, slots[16:18]])
start = len(w47d.sent)
for _ in range(80):
    w47d.run(0.5); w47d.details(LEAD)
slots = list(g47d.DEBUG_BAGS().slots.values())
# Holger, 8 Dec 2026: the bags went back to a fingerprint they had before (the stack moved back); that row was dropped
# as an older one, asked for again and again and never taken, so the window kept the bags before
check(g47d.PR.RowStatus(B, "bagContents") == "here" and slots[16] == "4542 x4" and slots[17] == "",
      "bag window: then the new bags replace them, also when they are the same as two changes ago: %r" % slots[16:18])
check(len([m for m in kinds_sent(w47d, start, "bagContents") if m.startswith("I")]) == 1,
      "bag window: those bags come once, not again and again: %r" % kinds_sent(w47d, start, "bagContents"))
g47d.PR.bagWindow.Hide(g47d.PR.bagWindow)
# Another player's side tab: their bags of the same type; your own come at once, nothing asked
g47d.DEBUG_CLICK("Bags/Bags", "bar")
start = len(w47d.sent)
g47d.PR.ShowDetailsPanel(g47d.PR.myGUID)
w47d.details(LEAD)
d = g47d.DEBUG_BAGS()
check(d.shown and d.title == LEAD + ": Bags" and d.status is False and list(d.bags.values())
      and not kinds_sent(w47d, start, "bagContents"),
      "bag window: it follows the panel to another player, your own bags at once with nothing sent: %r"
      % [d.title, d.status, list(d.bags.values())])
# Closing the panel closes it
g47d.PR.HideDetailsPanel()
check(not g47d.DEBUG_BAGS().shown, "bag window: closing the details panel closes it")
# An AllSet without the row: Unknown, older AllSet
w47e = World(tips_party())
w47e.clients["Borin Stonehand"].execute(
    "for i = #PR.ITEMS, 1, -1 do if PR.ITEMS[i].name == 'bagContents' then "
    "table.remove(PR.ITEMS, i) end end; PR.IndexItems()")
w47e.check(LEAD)
g47e = w47e.g(LEAD)
g47e.TICK()
g47e.PR.ShowDetailsPanel(w47e.guid("Borin Stonehand"))
w47e.details(LEAD)
g47e.DEBUG_CLICK("Bags/Bags", "bar")
w47e.details(LEAD)
d = g47e.DEBUG_BAGS()
check(d.status == "Unknown, older AllSet", "bag window: an AllSet without the row: %r" % d.status)

# The row read and decoded on its own: a random suffix from the item's link, a slot the game didn't give, a bag
# without contents, and rows that don't parse
w47f = World([dict(name=LEAD, cls="PALADIN", addon=True, bags={0: dict(total=4, free=1), 1: dict(total=2, free=2)},
                   contents={0: {1: [15210, 1, 1203], 2: [4542, 1], 4: [2589, 20]}})])
g47f = w47f.g(LEAD)
check(g47f.PR.OwnRow("bagContents").value == "0:0:4=15210s1203,4542,,2589x20/1:?:2=",
      "bag window: a random suffix travels with its item, a single item has no count: %s"
      % g47f.PR.OwnRow("bagContents").value)
dec = g47f.PR.ITEM_BY_NAME.bagContents.decode
v = dec("0:0:4=15210s1203,?,,2589x20/5:35000:6:1.11=765x4")
b0, b5 = v.bags[1], v.bags[2]
check(v.known and b0.total == 4 and b0.free == 1 and b0.slots[1].itemID == 15210 and b0.slots[1].suffix == 1203
      and b0.slots[1].count == 1 and b0.slots[2].unknown and b0.slots[3] is None and b0.slots[4].count == 20
      and b5.kind == "1.11" and b5.itemID == 35000 and b5.free == 5 and b5.slots[1].itemID == 765,
      "bag window: decoded: every slot, its count and suffix, a slot not given unknown, free slots counted")
v = dec("0:0:2=1,2,3,4")
check(v.known and v.bags[1].free == 0 and v.bags[1].slots[3] is None, "bag window: no more slots than the bag has")
check(not dec("unknown-api").known and not dec(None).known and len(list(dec("garbage").bags.values())) == 0,
      "bag window: an unknown row and one that doesn't parse")

# 47g. The talent window (Holger, 4 Dec 2026, his pick A): a click on the Unspent talent points row (not the class trainer's row, 6 Dec 2026) in the Talents group
# opens the player's three trees as the game's talent window draws them. Each player's AllSet reads its own
# trees (layout, ranks, spells, arrows) and shares them as the talents row, fetched only while the details panel shows
# that player
WARRIOR_TABS = [(11750, "Arms", 132355), (11757, "Fury", 132347), (11770, "Protection", 134952)]
WARRIOR_NODES = [(1, 0, 0, 5, 5, 12282), (1, 0, 1, 5, 0, 16462, [4]), (1, 1, 0, 2, 0, 12285),
                 (1, 2, 1, 1, 0, 12292), (1, 2, 2, 3, 0, 12700), (2, 0, 1, 5, 3, 12321), (2, 1, 3, 5, 0, 12320, [8]),
                 (2, 1, 2, 2, 0, 12323), (3, 0, 0, 5, 0, 12298)]
TV = "5:132355:791.11750:Arms=00559h6,0105cpa>21,10029h9,21019hg,22039ss/3:132347:791.11757:Fury=01359i9,12029ib," \
     "13059i8>12/0:134952:791.11770:Protection=00059hm"


def talents_party():
    p = tips_party()
    p[1]["talent_tabs"], p[1]["talent_nodes"], p[1]["talent_tree"] = WARRIOR_TABS, WARRIOR_NODES, 791
    return p


w47g = logged_in(World(talents_party()), LEAD, "Borin Stonehand")
gb47g = w47g.g("Borin Stonehand")
check(gb47g.PR.OwnRow("talents").value == TV,
      "talent window: the row: each tab's points, icon and name, then every talent by tier and column: tier, column, "
      "rank, max ranks, spell (base 36), arrows; a node outside every tab left out: %s" % gb47g.PR.OwnRow("talents").value)
start = len(w47g.sent)
w47g.slash(LEAD, ""); w47g.run(30)
check(not kinds_sent(w47g, start, "talents"), "talent window: a check never asks for the talent trees")
g47g = w47g.g(LEAD)
B = w47g.guid("Borin Stonehand")
check(g47g.PR.RowStatus(B, "talents") == "pending", "talent window: its fingerprint is heard, its row isn't fetched")
g47g.TICK()
start = len(w47g.sent)
g47g.PR.ShowDetailsPanel(B)
d = w47g.details(LEAD)
check("Talents/Talent trees" not in d["rows"] and list(d["groups"])[1].startswith(
      "Talents: Unspent talent points = None; Spells to learn = "),
      "talent window: no Talent trees row: %r" % d["groups"][1])
check(not kinds_sent(w47g, start, "talents"), "talent window: showing the details panel asks for nothing")
t = g47g.DEBUG_HOVER("Talents/Unspent talent points", 0, "AllSetDetailsPanel", True)
check(t is not None and list(t.lines.values()) == ["Unspent talent points  None", " ", "Click: show the talent trees."],
      "talent window: the Unspent talent points row's tooltip says a click shows the trees: %r" % (t and list(t.lines.values())))
g47g.HIDE_TIPS()
check(not g47g.DEBUG_TALENTS().shown, "talent window: closed until a row is clicked")
check(g47g.DEBUG_CLICK("Talents/Unspent talent points", 0), "talent window: the Unspent talent points row takes a click")
w47g.details(LEAD)
check(g47g.DEBUG_TALENTS().shown, "talent window: the click opens it")
w47g.run(3)
w47g.details(LEAD)
sent = kinds_sent(w47g, start, "talents")
check([kind_letter(m) for m in sent] == ["K", "I"] and B[-8:] in sent[0],
      "talent window: opening it asks for the player's trees alone, and they come: %r" % sent)
g47g.DEBUG_CLICK("Talents/Spells to learn", 0)
w47g.details(LEAD)
check(g47g.DEBUG_TALENTS().shown, "talent window: a click on the Spells to learn row does nothing (Holger, 6 Dec 2026): it stays open")
check(not g47g.DEBUG_ROW_SELECTED("Talents/Spells to learn"), "talent window: the Spells to learn row has no gold outline")
t = g47g.DEBUG_HOVER("Talents/Spells to learn", 0, "AllSetDetailsPanel", True)
check(t is None or "Click: close the talent trees" not in list(t.lines.values()),
      "talent window: the Spells to learn row has no click tooltip: %r" % (t and list(t.lines.values())))
g47g.HIDE_TIPS()
start = len(w47g.sent)
w47g.details(LEAD)
d = g47g.DEBUG_TALENTS()
check(d.shown and d.title == "Borin Stonehand: Talents" and d.status is False
      and list(d.trees.values()) == ["Arms 5", "Fury 3", "Protection 0"],
      "talent window: the three trees side by side, each with its name and points: %r" % [d.title, list(d.trees.values())])
check(g47g.DEBUG_ROW_SELECTED("Talents/Unspent talent points"), "talent window: the row clicked shows a gold outline")
check(g47g.DEBUG_ROW_SELECTED_END("Talents/Unspent talent points") == "stripe",
      "talent window: the gold outline spans the whole row, the stripe's edges, not only the key to the value")
g47g.DEBUG_HOVER("Talents/Unspent talent points", 0, "AllSetDetailsPanel", True)
check(list(g47g.SHOWN_TIP().lines.values())[-1] == "Click: close the talent trees.",
      "talent window: the tooltip under the mouse says what a click does now: %r" % list(g47g.SHOWN_TIP().lines.values()))
g47g.HIDE_TIPS()
check(not kinds_sent(w47g, start, "talents"), "talent window: the trees are already here: the click asks for nothing")
tal = list(d.talents.values())
# 37 px talents 12 px apart, trees 204 px wide 8 px apart, from 14 px in; tiers from 74 px down
check(tal == ["24,-74 12282 5/5 taken 5", "73,-74 16462 0/5 dark", "24,-123 12285 0/2 dark",
              "73,-172 12292 0/1 dark", "122,-172 12700 0/3 dark",
              "285,-74 12321 3/5 taken 3", "334,-123 12323 0/2 dark", "383,-123 12320 0/5 dark",
              "448,-74 12298 0/5 dark"],
      "talent window: every talent in its tier and column (Fury's first column empty, its talents still in their "
      "columns), a taken one in colour with its rank, the rest dark: %r" % tal)
arrows = list(d.arrows.values())
check(arrows == ["91,-111>91,-172 grey", "383,-141>371,-141 grey"],
      "talent window: an arrow down and one across, grey from an untaken talent: %r" % arrows)
cell = list(d.cells.values())[0]
cell.sc.OnEnter(cell)
check(g47g.GameTooltip.spell == "id:12282" and list(g47g.SHOWN_TIP().lines.values())[-1] == "Rank 5/5",
      "talent window: hovering a talent shows the game's spell tooltip and the player's rank: %r"
      % [g47g.GameTooltip.spell, list(g47g.SHOWN_TIP().lines.values())])
g47g.HIDE_TIPS()
check(cell.icon.tex == 900000 + 12282 and list(d.cells.values())[1].icon.tex == 900000 + 16462,
      "talent window: each talent's own icon, from this client's game")
# A point spent while the window shows: fetched and drawn, the row and the window
gb47g.TALENT_NODES[2].rank = 1
w47g.fire("Borin Stonehand", "TRAIT_CONFIG_UPDATED")
start = len(w47g.sent)
for _ in range(10):
    w47g.run(0.5); w47g.details(LEAD)
d = g47g.DEBUG_TALENTS()
check(list(d.talents.values())[1] == "73,-74 16462 1/5 taken 1" and list(d.trees.values())[0] == "Arms 6"
      
      and any(is_kind(m, "F") and "talents" in fps_of(m) for _, m, _ in w47g.sent[start:])
      and [kind_letter(m) for m in kinds_sent(w47g, start, "talents")] == ["I"],
      "talent window: a point spent is announced, the row follows without an ask (the window shows it: Watch.lua), drawn: %r" % [list(d.trees.values()),
                                                                          kinds_sent(w47g, start, "talents")])
check(list(d.arrows.values())[0].endswith("gold"), "talent window: the arrow from a taken talent is gold")
# The bag window and the talent window take turns beside the panel
g47g.DEBUG_CLICK("Bags/Bags", "bar")
w47g.details(LEAD)
check(g47g.DEBUG_BAGS().shown and not g47g.DEBUG_TALENTS().shown, "talent window: the bag window takes its place")
g47g.DEBUG_CLICK("Talents/Unspent talent points", 0)
w47g.details(LEAD)
check(g47g.DEBUG_TALENTS().shown and not g47g.DEBUG_BAGS().shown, "talent window: and gives it back")
# Your own trees at once, nothing asked
start = len(w47g.sent)
g47g.PR.ShowDetailsPanel(g47g.PR.myGUID)
d = w47g.details(LEAD)
t = g47g.DEBUG_TALENTS()
check(t.shown and t.title == LEAD + ": Talents"
      and list(t.trees.values()) == ["Holy 0", "Protection 0", "Retribution 13"] and not kinds_sent(w47g, start, "talents"),
      "talent window: it follows the panel to another player, your own trees at once with nothing sent: %r"
      % [list(t.trees.values())])
g47g.DEBUG_CLICK("Talents/Unspent talent points", 0)
w47g.details(LEAD)
check(not g47g.DEBUG_TALENTS().shown and not g47g.DEBUG_ROW_SELECTED("Talents/Unspent talent points"),
      "talent window: clicking the row again closes it, and its outline goes")
g47g.DEBUG_CLICK("Talents/Unspent talent points", 0)
g47g.PR.HideDetailsPanel()
check(not g47g.DEBUG_TALENTS().shown, "talent window: closing the details panel closes it")

# No points spent: None; a game without the API: Unknown, the game didn't say; an AllSet without the row: Unknown,
# older AllSet; an icon the game hasn't loaded: a question mark, asked to load, then drawn
p = talents_party()
p[1]["talent_nodes"] = [n[:4] + (0,) + n[5:] for n in WARRIOR_NODES]
p[2]["no_talent_trees"] = True
w47h = World(p)
w47h.check(LEAD)
g47h = w47h.g(LEAD)
g47h.TICK()
g47h.PR.ShowDetailsPanel(w47h.guid("Cira Moonwhisper"))
g47h.DEBUG_CLICK("Talents/Unspent talent points", 0)
w47h.details(LEAD); w47h.run(3)
check(w47h.g("Cira Moonwhisper").PR.OwnRow("talents").value == "unknown-api", "talent window: without the API: unknown-api")
w47h.details(LEAD)
d = g47h.DEBUG_TALENTS()
check(d.shown and d.status == "Unknown, the game didn't say" and not list(d.trees.values()),
      "talent window: without the trees, the window says so: %r" % [d.status])
g47h.PR.ShowDetailsPanel(w47h.guid("Borin Stonehand"))
w47h.details(LEAD); w47h.run(3)
w47h.details(LEAD)
check(list(g47h.DEBUG_TALENTS().trees.values()) == ["Arms 0", "Fury 0", "Protection 0"],
      "talent window: it follows the panel: %r" % list(g47h.DEBUG_TALENTS().trees.values()))
# A player below the talent level (Holger, 6 Dec 2026: the window said "Checking..." for ever): the final state at once,
# nothing asked for
p = talents_party()
p[1]["level"] = 7
w47l = World(p)
w47l.check(LEAD)
g47l = w47l.g(LEAD)
g47l.TICK()
start = len(w47l.sent)
g47l.PR.ShowDetailsPanel(w47l.guid("Borin Stonehand"))
g47l.DEBUG_CLICK("Talents/Unspent talent points", 0)
w47l.details(LEAD); w47l.run(30)
w47l.details(LEAD)
d = g47l.DEBUG_TALENTS()
check(d.shown and d.status == "No talents before level 10" and not list(d.trees.values()),
      "talent window: a player of level 7: No talents before level 10, not Checking: %r" % [d.status])
check(not kinds_sent(w47l, start, "talents"), "talent window: a player below level 10: the trees are not asked for")
# An ask given up: the window says so instead of Checking
w47m = World(talents_party())
w47m.check(LEAD)
g47m = w47m.g(LEAD)
Bm = w47m.guid("Borin Stonehand")
g47m.TICK()
g47m.PR.ShowDetailsPanel(Bm)
g47m.PR.SetHeard(Bm, "talents", "zzzzzz")
g47m.PR.SetAskGaveUp(Bm, "talents", "zzzzzz")         # what the row sync writes after its last try
g47m.DEBUG_CLICK("Talents/Unspent talent points", 0)
w47m.details(LEAD)
check(g47m.DEBUG_TALENTS().status == "Unknown, no answer", "talent window: an ask given up: Unknown, no answer: %r" % g47m.DEBUG_TALENTS().status)
# An icon the game hasn't loaded: a question mark, the game asked to load it, then drawn
w47j = World(talents_party())
w47j.clients["Arin Lightbringer"].globals().SPELL_ICONS[12282] = False
w47j.check(LEAD)
g47j = w47j.g(LEAD)
g47j.TICK()
g47j.PR.ShowDetailsPanel(w47j.guid("Borin Stonehand"))
w47j.details(LEAD); w47j.run(3)
g47j.DEBUG_CLICK("Talents/Unspent talent points", 0)
w47j.details(LEAD); w47j.run(3)
w47j.details(LEAD)
d = g47j.DEBUG_TALENTS()
check(list(d.cells.values())[0].icon.tex == "Interface\\Icons\\INV_Misc_QuestionMark" and (g47j.SPELL_LOADS or 0) > 0,
      "talent window: an icon the game hasn't loaded: a question mark, and the game asked to load it: %r"
      % list(d.cells.values())[0].icon.tex)
g47j.SPELL_ICONS[12282] = None
w47j.run(0.5); w47j.details(LEAD)
d = g47j.DEBUG_TALENTS()
check(list(d.cells.values())[0].icon.tex == 900000 + 12282, "talent window: drawn once the game has it")
# An AllSet without the row
w47k = World(talents_party())
w47k.clients["Borin Stonehand"].execute(
    "for i = #PR.ITEMS, 1, -1 do if PR.ITEMS[i].name == 'talents' then "
    "table.remove(PR.ITEMS, i) end end; PR.IndexItems()")
w47k.check(LEAD)
g47k = w47k.g(LEAD)
g47k.TICK()
g47k.PR.ShowDetailsPanel(w47k.guid("Borin Stonehand"))
g47k.DEBUG_CLICK("Talents/Unspent talent points", 0)
w47k.details(LEAD); w47k.run(3)
w47k.details(LEAD)
check(g47k.DEBUG_TALENTS().status == "Unknown, older AllSet", "talent window: an AllSet without the row: %r"
      % g47k.DEBUG_TALENTS().status)
# The row decoded on its own
dec = g47k.PR.ITEM_BY_NAME.talents.decode
v = dec("2:7:790.11650:A b=00299h6>11>01,0z119hg/0::790.11657:C=")
check(v.known and len(list(v.trees.values())) == 2 and v.trees[1].name == "A b" and v.trees[1].points == 2
      and (v.trees[1].treeID, v.trees[1].groupID, v.trees[2].groupID) == (790, 11650, 11657)
      and v.trees[1].icon == 7 and v.trees[2].icon is None and len(list(v.trees[2].talents.values())) == 0
      and v.trees[1].talents[1].max == 9 and v.trees[1].talents[1].spellID == 12282
      and [(a.tier, a.col) for a in v.trees[1].talents[1].arrows.values()] == [(1, 1), (0, 1)]
      and v.trees[1].talents[2].col == 35 and v.trees[1].talents[2].rank == 1,
      "talent window: decoded: points, icon, tab IDs, name, every talent's place, ranks, spell and arrows")
check(not dec(None).known and not dec("unknown-api").known and len(list(dec("garbage").trees.values())) == 0
      and len(list(dec("2:7:A b=00299h6").trees.values())) == 0,
      "talent window: a row missing, unknown, or one that doesn't parse (the old format without tab IDs, key g)")

# The tabs in the viewer's language (8 Dec 2026, with the spells to learn: Holger's English client showed a German
# player's words): the row carries each tab's IDs, the leader's game names the tab; where it can't (a tree the leader's
# game doesn't name), the owner's name stays
pde = party()
pde[2]["locale"] = "deDE"
wtd = logged_in(World(pde))
gtd, gtl = wtd.g("Cira Moonwhisper"), wtd.g(LEAD)
check("Heilig" in gtd.PR.OwnRow("talents").value, "talent tabs, mixed languages: the German client's row has its own "
      "name as a fallback: %s" % gtd.PR.OwnRow("talents").value[:40])
gtl.PR.ShowDetailsPanel(wtd.guid("Cira Moonwhisper"))
wtd.details(LEAD)
gtl.DEBUG_CLICK("Talents/Unspent talent points", 0)
wtd.run(3)
wtd.details(LEAD)
check(list(gtl.DEBUG_TALENTS().trees.values()) == ["Holy 0", "Protection 0", "Retribution 13"],
      "talent tabs, mixed languages: the English leader reads the German player's tabs in English: %r"
      % list(gtl.DEBUG_TALENTS().trees.values()))
gtd.PR.ShowDetailsPanel(gtd.PR.myGUID)
wtd.details("Cira Moonwhisper")
gtd.DEBUG_CLICK("Talents/Unspent talent points", 0)
wtd.details("Cira Moonwhisper")
check(list(gtd.DEBUG_TALENTS().trees.values()) == ["Heilig 0", "Schutz 0", "Vergeltung 13"],
      "talent tabs, mixed languages: the German player's own window in German: %r"
      % list(gtd.DEBUG_TALENTS().trees.values()))
gtd.TALENT_TREE_ID = 799                     # a tree the leader's game has no names for
gtd.TALENT_TABS = wtd.clients["Cira Moonwhisper"].table_from(
    [wtd.clients["Cira Moonwhisper"].table_from(dict(id=i_, name=n_, de=n_, icon=1)) for i_, n_ in
     ((11950, "Heilig"), (11957, "Schutz"), (11970, "Vergeltung"))])
wtd.fire("Cira Moonwhisper", "TRAIT_CONFIG_UPDATED"); wtd.run(5)
gtl.PR.ShowDetailsPanel(wtd.guid("Cira Moonwhisper"))
wtd.details(LEAD); wtd.run(8); wtd.details(LEAD)
check("799.11950" in gtd.PR.OwnRow("talents").value
      and list(gtl.DEBUG_TALENTS().trees.values()) == ["Heilig 0", "Schutz 0", "Vergeltung 13"],
      "talent tabs, mixed languages: a tree the leader's game doesn't name keeps the owner's names: %r"
      % list(gtl.DEBUG_TALENTS().trees.values()))

# ---------------------------------------------------------------------------
# The details panel redraws when what it shows changed, within one tick, and not otherwise (review PR 5, 5 Dec 2026:
# it rebuilt and drew everything twice a second). Every input of its stamp is walked once.
# ---------------------------------------------------------------------------
pr5 = details_party()
for m_ in pr5:          # framerate and network stay unknown: their values change every 15 s (tests/areas/performance.py)
    m_["no_fps"] = m_["no_net"] = True
wr5 = World(pr5)
wr5.slash(LEAD, ""); wr5.run(20)
gr5, cr5 = wr5.g(LEAD), wr5.clients[LEAD]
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
before5 = wr5.details(LEAD)["rows"].get("Equipment/Durability")
wr5.g("Borin Stonehand").DURABILITY[1] = wr5.clients["Borin Stonehand"].table_from([0, 100])
wr5.fire("Borin Stonehand", "UPDATE_INVENTORY_DURABILITY")
n5 = redraws5(); play(wr5, LEAD, 31)
after5 = wr5.details(LEAD)["rows"].get("Equipment/Durability")
check(redraws5() > n5 and after5 != before5 and after5 == "Broken",
      "redraw on change: a new durability row shows on Durability: %r then %r" % (before5, after5))
n5, wc5 = redraws5(), gr5.WIDGET_CALLS; play(wr5, LEAD, 5)
check(redraws5() == n5 and gr5.WIDGET_CALLS == wc5, "redraw on change: and then rests (%d)" % (redraws5() - n5))
# The required list: the AddOns bar counts one more
req5 = wr5.details(LEAD)["bars"]["System/AddOns"][1]
wr5.require(LEAD, "DBM-Core")
n5 = redraws5(); play(wr5, LEAD, 0.6)
check(redraws5() > n5 and wr5.details(LEAD)["bars"]["System/AddOns"][1] == req5 + 1,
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
gr5.DEBUG_CLICK("Bags/Bags", 0)
check(redraws5() > n5 and gr5.DEBUG_ROW_SELECTED("Bags/Bags"), "redraw on change: a click redraws at once (its outline)")
gr5.DEBUG_CLICK("Bags/Bags", 0)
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


# Holger's self test on 223-alpha (8 Dec 2026), party of 5: four panels said "Counts: 19" under a Buff food bar that said
# "18 left" (the bag changed since the foodList was fetched on an earlier hover), and the Ranged slot's tooltip of a
# Druid with no ranged weapon skill had a line 3 px past its box. Rebuilt from the character fingerprints.
with open(os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "data", "selftest-223-alpha-party.txt"),
          encoding="utf-8") as fh_:
    text223 = fh_.read()
ROOK = "Rook Blackbriar"
w223 = World([dict(name=LEAD, cls="WARRIOR", addon=True, role="TANK", level=22, map="Westfall"),
              character_member(text223, ROOK)])
w223.run(5)
load_character(w223, LEAD, text223, ROOK)
w223.open(LEAD, ROOK)
g223, rook = w223.g(LEAD), w223.guid(ROOK)
t = tip_lines(w223, LEAD, "Consumables/Buff food")
check(w223.details(LEAD)["rows"]["Consumables/Buff food"] == "18 left" and t[0] == "Buff food  18 left"
      and any("×18" in x for x in t),
      "stale list: the list held and the bar agree, 18: %r" % t)
# their bags changed: a newer foodList is announced (19 in the list we hold is now the old one)
g223.PR.SetHeard(rook, "foodList", "newer-fp")
t = tip_lines(w223, LEAD, "Consumables/Buff food")
check(t and "Counts" in t and not any(x.startswith("Counts:") for x in t) and any("×18" in x for x in t),
      "stale list: the list held stays, no total of its own (the header's is the bar's): %r" % t)

# the tooltip is fitted to its text on every hover of the panel (PR.FitTooltip; the visual tests check what it does)
fits = g223.PR.fitCalls if hasattr(g223.PR, "fitCalls") else None
w223.clients[LEAD].execute("local real = PR.FitTooltip; FIT_CALLS = 0; PR.FitTooltip = function() FIT_CALLS = FIT_CALLS + 1; return real() end")
tip_lines(w223, LEAD, "Consumables/Buff food")
check(w223.clients[LEAD].eval("FIT_CALLS") == 1, "tooltip fit: a hover on the panel fits the game's box to its text")


# Holger's third self test on 223-alpha (8 Dec 2026), party of 5, while looting: the Bags tooltips said "11/42 free" under
# a row that said "5/42 free" (the bag list was fetched on an earlier hover, the bags changed since). The tooltip keeps
# the list held but says each bag's size, not its free slots, until the new list is here. Rebuilt from the fingerprints.
with open(os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "data", "selftest-223-alpha-bags.txt"),
          encoding="utf-8") as fh_:
    textbags = fh_.read()
WREN, GUS = "Wren Duskmantle", "Gus Mudfoot"
wbg = World([dict(name=LEAD, cls="WARRIOR", addon=True, role="TANK", level=22, map="Westfall"),
             character_member(textbags, WREN), character_member(textbags, GUS)])
wbg.run(5)
load_character(wbg, LEAD, textbags, WREN)
load_character(wbg, LEAD, textbags, GUS)
gbg, wren, gus = wbg.g(LEAD), wbg.guid(WREN), wbg.guid(GUS)
wbg.open(LEAD, WREN)
t = tip_lines(wbg, LEAD, "Bags/Bags")
check(wbg.details(LEAD)["rows"]["Bags/Bags"] == "37/42 used"
      and t[:6] == ["Bags  5/42 free", " ", "Backpack  0/20 free", "|cffffffffWhite Leather Bag|r  0/8 free",
                    "|cffffffffWoolen Bag|r  0/8 free", "|cffffffffBook Bag|r  5/6 free"],
      "stale bags: the list held and the row agree, 37/42 used, 5/42 free", [wbg.details(LEAD)["rows"]["Bags/Bags"], t])
frees = [x for x in t[1:] if x.endswith(" free")]
check(sum(int(x.split()[-2].split("/")[0]) for x in frees) == 5 and sum(int(x.split()[-2].split("/")[1]) for x in frees) == 42,
      "stale bags: the list held adds up to the row's 5/42 free", t)
gbg.HIDE_TIPS()
# their bags changed: a newer bag list is announced, the one held is the old one
gbg.PR.SetHeard(wren, "bagList", "newer-fp")
t = tip_lines(wbg, LEAD, "Bags/Bags")
check(not any("free" in x for x in t[1:]) and sum(1 for x in t if x.endswith("  Checking...")) == 4
      and any(x.startswith("Backpack") and x.endswith("Checking...") for x in t),
      "stale bags: while the new list is on its way, each bag of the list held waits (Checking..., the waiting rule, "
      "13 Dec 2026), never its old free slots", t)
gbg.HIDE_TIPS()
# a special bag's row the same (Gus's Mining Bag said 4 / 4 free under a row that said 3 / 4 free)
wbg.open(LEAD, GUS)
gbg.PR.SetHeard(gus, "bagList", "newer-fp")
rows = wbg.details(LEAD)["rows"]
mining = next((k for k in rows if k.startswith("Bags/") and "Mining" in k), None)
t = tip_lines(wbg, LEAD, mining) if mining else None
check(t and not any("free" in x for x in t[1:]) and any(x.endswith("Checking...") for x in t),
      "stale bags: a special bag's tooltip waits too while the new list is on its way", [mining, t])

# Nothing equipped below level 10 (test coverage audit, 9 Dec 2026: never drawn before): no item and no empty slot counts,
# so Fit has nothing to say: "Unknown", no bar and no tooltip, and Durability has no item to judge: "None"; an empty slot's tooltip says from which level it
# counts
p_bare = party()[:2]
p_bare[1].update(level=5, equipped={}, durability={})
w_bare = World(p_bare); w_bare.check(LEAD)
g_bare = w_bare.g(LEAD)
o = w_bare.open(LEAD, BORIN)
check(V(o, "Equipment/Fit") == "Unknown" and V(o, "Equipment/Durability") == "None"
      and g_bare.DEBUG_HOVER("Equipment/Fit", 0, "AllSetDetailsPanel", True) is None,
      "details: nothing equipped at level 5: Fit Unknown, no tooltip, Durability None: %r" % G(o, "Equipment"))
t = g_bare.DEBUG_HOVER("Equipment/", -9, "AllSetDetailsPanel", True)
check(t is not None and list(t.lines.values()) == ["Wrist", " ", "Not equipped, counts from level 10"],
      "details: an empty slot below level 10 says from which level it counts: %r" % (t and list(t.lines.values())))
g_bare.HIDE_TIPS()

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
wk.open(LEAD, BORIN)
kb1 = row_keys(wk)
wk.open(LEAD, CIRA)
kc = row_keys(wk)
wk.open(LEAD, BORIN)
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
    sw.open(LEAD, BORIN)
    # Borin's bags fill while his panel shows, then Cira's panel, then his again
    gb_ = sw.g(BORIN)
    gb_.BAGS[0].free = gb_.BAGS[0].free - 3; sw.fire(BORIN, "BAG_UPDATE_DELAYED")
    sw.run(5)
    sw.details(LEAD)
    sw.open(LEAD, CIRA)
    sw.run(3)
    sw.open(LEAD, BORIN)
    sw.run(3)
    sw.details(LEAD)
    # (since the details panel moves, PR 4) he walks into another zone, goes offline and comes back; your own panel
    # loses its reagent bag (a row that goes) and gets it back (a row that comes)
    sw.members[1]["map"] = "Elwynn Forest"; sw.sync_roster(frames=False)
    play(sw, LEAD, 3)
    sw.members[1]["online"] = False; roster_update(sw)
    play(sw, LEAD, 3)
    sw.members[1]["online"] = True; roster_update(sw)
    play(sw, LEAD, 3)
    sw.open(LEAD, LEAD)
    ga_ = sw.g(LEAD)
    bag5_ = ga_.BAGS[5]
    ga_.BAGS[5] = None; sw.fire(LEAD, "BAG_UPDATE_DELAYED")
    play(sw, LEAD, 3)
    ga_.BAGS[5] = bag5_; sw.fire(LEAD, "BAG_UPDATE_DELAYED")
    play(sw, LEAD, 3)
    sw.details(LEAD)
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
