"""The visual tests: every screen AllSet draws, opened in the test client with its anchors recorded (tests/visual.lua),
checked for what a player would see wrong (text over text, slots over each other, a bar that doesn't match its number,
"-0%" or "nil" in a text, the 3D character reloaded while it shows), and written to tests/visual/out/screens.json for
tests/visual_report.py to draw and compare with the golden pictures.

tests/areas/screens.py runs this with the harness's names: run(globals()). It needs nothing but lupa.
"""
import copy
import importlib.util
import json
import os
import re
import subprocess

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "visual", "out")
REPO_ = os.path.dirname(HERE)

# Textures AllSet ships: each must be a file in Media/
MEDIA = "interface\\addons\\allset\\media\\"



# The slot a paper doll tooltip is for: an empty slot's tooltip starts with the slot's name, an item's with the game's
# item tooltip, whose first line is the item's name (the tests' items: "Gear <slot>")
SLOT_TITLES = ["Head", "Neck", "Shoulder", "Shirt", "Chest", "Waist", "Legs", "Feet", "Wrist", "Hands", "Finger 1",
               "Finger 2", "Trinket 1", "Trinket 2", "Back", "Main Hand", "Off Hand", "Ranged", "Tabard"]


def slot_title(lines):
    if not lines:
        return None
    m = re.match(r"^Gear (\d+)$", lines[0])
    return SLOT_TITLES[int(m.group(1)) - 1] if m else lines[0]


def run(ns):
    World, party, LEAD, check = ns["World"], ns["party"], ns["LEAD"], ns["check"]
    screens, results = [], []

    def plain_chat(lines):
        """Chat lines without their colour codes, as a player reads AllSet-Tests' answers"""
        return [re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", l) for l in lines]

    def ok(cond, name):
        results.append({"ok": bool(cond), "name": name})
        check(cond, "visual: " + name)

    def dump(w, viewer, root):
        g = w.g(viewer)
        return json.loads(g.DUMP_JSON(root))

    def add(sid, title, nodes, viewer=None):
        screens.append({"id": sid, "title": title, "nodes": nodes})
        return nodes

    def land(w, viewer):
        # The party panel moves (Motion.lua): frames pass as in the game (its OnUpdate redraws the chains while the
        # lines glide), so the picture shows where everything lands, not a frame mid-way
        ns["play"](w, viewer, 2, step=1 / 30)

    def tooltip(w, viewer):
        return json.loads(w.g(viewer).ENC(w.g(viewer).TOOLTIP_JSON()))

    def settle(w, names):
        for n in names:
            w.fire(n, "PLAYER_ENTERING_WORLD", True, False)
        w.run(4)
        w.slash(names[0], "")
        w.run(4)
        for n in names:
            g = w.g(n)
            g.NOW = w.now
            if g.VISUAL_SETUP:
                g.VISUAL_SETUP()
            g.TICK()

    # ------------------------------------------------------------------------------------------------------------
    # A party of five as a leader sees it: Arin (you, paladin), Borin (warrior, food and potions, full bags), Cira
    # (druid, worn gear, unspent points), Dax (no AllSet), Eli (offline)
    p = party()
    p[0].update(record=True, window=True, slot_frames="forever")   # Forever's slot buttons
    p[0]["spells"] = [198, 199, 9116]       # a Paladin's maces and Shield: 2 of 7 weapons
    p[1]["spells"] = [201, 198, 202, 1180, 264, 9116]   # Borin: 5 of a Warrior's 14 weapons, and Shield
    # Header A (9 Dec 2026): Arin rested with unread mail; Borin's Hearthstone cooling down and his inbox full; Cira's
    # Hearthstone in Darnassus
    p[0].update(xp=(21800, 25000, 1600), new_mail=True)
    p[1].update(xp=(16000, 24000, 0), inbox=(100, 112))
    p[2].update(xp=(3000, 18000, 0), bind="Darnassus")
    p[0]["required"] = None     # the required add-ons AllSet ships with, Pawn and Questie: green for Borin, missing for Cira
    p[0]["bags"] = {0: dict(total=16, free=2), 1: dict(total=20, free=10), 5: dict(total=6, free=4, **{"class": 1, "sub": 11})}
    p[0]["contents"] = {0: {1: [3220, 51], 2: [4542, 10], 3: [929, 2], 4: [2455, 7], 5: [3385, 6]}}
    p[0]["durability"] = {1: [60, 60], 3: [70, 70], 5: [20, 100], 16: [95, 105]}
    p[0]["equipped"] = {1: 24, 3: 27, 5: 25, 11: 22, 16: 30}
    p[0]["req"] = {50001: 21, 50003: 20, 50005: 12, 50011: 5, 50016: 21, 50103: 10, 50105: 1, 50108: 5}
    p[1]["bags"] = {0: dict(total=16, free=2), 1: dict(total=20, free=3), 2: dict(total=14, free=3),
                    5: dict(total=6, free=4, **{"class": 1, "sub": 11})}
    p[1]["contents"] = {0: {1: [3220, 3], 2: [4542, 10], 3: [1205, 5], 4: [4540, 20], 5: [118, 5], 6: [1251, 10],
                            7: [929, 2], 8: [5512, 1], 9: [1710, 1], 10: [858, 5]}, 1: {1: [4542, 4]}}
    # Borin's add-ons (Holger, 4 Dec 2026): DBM with a module, Questie and its library, Bagnon with its options, one off
    p[1]["addons"] = {"DBM-Core": dict(state="loaded", title="Deadly Boss Mods", version="10.2.21"),
                      "DBM-StatusBarTimers": dict(state="loaded", deps=["DBM-Core"]),
                      "Ace3": "loaded", "Questie": dict(state="loaded", version="9.5.1", deps=["Ace3"]),
                      "Bagnon": dict(state="loaded", version="10.2.4"), "Bagnon_Config": "ondemand",
                      "Details": dict(state="loaded", title="Details! Damage Meter", version="Details.20231205"),
                      "Pawn": dict(state="loaded", version="2.9.2"), "WeakAuras": dict(state="loaded", version="5.12.0"),
                      "Auctionator": dict(state="disabled", version="10.2.5")}
    # Borin's talent trees (4 Dec 2026): a level 20 warrior, 8 points in Arms, 3 in Fury
    p[1]["talent_tabs"] = [(11750, "Arms", 132355), (11757, "Fury", 132347), (11770, "Protection", 134952)]
    p[1]["talent_tree"] = 791
    p[1]["talent_nodes"] = [
        (1, 0, 0, 3, 3, 12282), (1, 0, 1, 5, 5, 16462), (1, 0, 2, 3, 0, 12286), (1, 1, 0, 2, 0, 12285),
        (1, 1, 1, 5, 0, 12300, [10]), (1, 1, 2, 3, 0, 12295), (1, 2, 0, 2, 0, 12290), (1, 2, 1, 1, 0, 12296),
        (1, 2, 2, 2, 0, 12834), (1, 3, 1, 5, 0, 12163), (1, 4, 1, 1, 0, 12292), (1, 6, 1, 1, 0, 12294),
        (2, 0, 1, 5, 3, 12321), (2, 0, 2, 5, 0, 12320), (2, 1, 0, 5, 0, 12324), (2, 1, 1, 3, 0, 12318),
        (2, 1, 2, 5, 0, 12317, [19]), (2, 2, 0, 1, 0, 12862), (2, 2, 2, 5, 0, 12322), (2, 3, 1, 5, 0, 12319),
        (2, 4, 1, 1, 0, 12328), (2, 6, 1, 1, 0, 23881),
        (3, 0, 0, 5, 0, 12297), (3, 0, 1, 5, 0, 12301), (3, 1, 0, 3, 0, 12298), (3, 1, 1, 2, 0, 12299),
        (3, 1, 2, 5, 0, 12302), (3, 2, 0, 2, 0, 12303, [29]), (3, 3, 0, 3, 0, 12308), (3, 3, 2, 3, 0, 12312),
        (3, 4, 1, 1, 0, 12809), (3, 6, 1, 1, 0, 23922)]
    p[2].update(unspent=2)
    p[2]["bags"] = {0: dict(total=16, free=1), 1: dict(total=20, free=0)}
    p[2]["durability"] = {3: [20, 50], 5: [12, 80], 8: [3, 40], 16: [40, 70]}
    p[2]["equipped"] = {3: 12, 5: 11, 8: 12, 16: 12}
    # The class trainer (4 Dec 2026): Borin visited his at 20 and left two spells (green); Cira's last visit AllSet saw was
    # at 16, and spells came in at 18 (red); Entangling Roots kept without an icon (a visit before icons were kept)
    p[1]["book"] = [("Heroic Strike", "Rank 3"), ("Battle Shout", "Rank 2")]
    p[1]["trainer"] = dict(services=[
        dict(name="Heroic Strike", rank="Rank 3", kind="used", level=16, cost=600),
        dict(name="Rend", rank="Rank 3", kind="available", level=20, cost=1000),
        dict(name="Cleave", rank="Rank 1", kind="available", level=20, cost=1000),
        dict(name="Execute", rank="Rank 2", kind="unavailable", level=24, cost=3000)])
    p[2]["book"] = [("Healing Touch", "Rank 3"), ("Rejuvenation", "Rank 2"), ("Moonfire", "Rank 3")]
    # The quest logs (Holger, 7 Dec 2026): Cira has 3 to turn in and turned in 2 (below), Borin turned in everything,
    # you have 1 to turn in
    p[2]["quests"] = ["Westfall", (135, 18, False), (153, 18, True), (103, 19, False), (151, 15, False), (102, 15, True),
                      (9, 14, False), (147, 21, False), (214, 17, True), (116, 16, False), "Elwynn Forest",
                      (176, 24, False), (36, 12, False)]
    p[1]["quests"] = [(135, 18, False), (103, 19, False), (151, 15, False), (9, 14, False), (147, 21, False),
                      (116, 16, False), (176, 24, False), (38, 13, False), (36, 12, False)]
    p[0]["quests"] = [(135, 18, False), (153, 18, True), (103, 19, False), (151, 15, False), (9, 14, False),
                      (147, 21, False), (116, 16, False), (176, 24, False), (38, 13, False), (36, 12, False),
                      (22, 12, False)]
    # The quest panel (Holger, 11 Dec 2026): each player's objectives and the pages of their quests; Cira's game is German,
    # Borin's English (Arin's language: his page is the one asked for a quest both have)
    p[0]["quest_objs"] = {135: [("Defias Pillager slain", 3, 10), ("Defias Looter slain", 6, 6)], 153: [("Red Leather Bandana", 15, 15)]}
    p[0]["quest_pages"] = {135: dict(summary="Kill 10 Defias Pillagers and 6 Defias Looters, then return to Gryan Stoutmantle.",
                                     text="The Defias Brotherhood has moved into the hills. Thin their ranks before they reach "
                                          "the farms.",
                                     choices=[(2000, 1), (2001, 1)], rewards=[], xp=1450, money=1250),
                           153: dict(summary="Bring 15 Red Leather Bandanas to Scout Riell.", text="The Defias wear them.",
                                     choices=[], rewards=[(3000, 1)], xp=780, money=50)}
    p[0]["quest_tracked"] = [135]
    p[1]["quest_objs"] = {135: [("Defias Pillager slain", 7, 10), ("Defias Looter slain", 2, 6)]}
    p[2]["quest_objs"] = {135: [("Getöteter Defiasplünderer", 10, 10), ("Getöteter Defiasräuber", 6, 6)],
                          214: [("Rotes Lederkopftuch", 15, 15), ("Getöteter Defiasbandit", 5, 5)],
                          102: [("Patrouille gelaufen", 1, 0)]}
    p[2]["quest_pages"] = {214: dict(summary="Bringt 15 rote Lederkopftücher zu Späher Riell.",
                                     text="Die Defias tragen rote Kopftücher. Nehmt sie ihnen ab.",
                                     choices=[(2002, 1)], rewards=[], xp=900, money=200),
                           102: dict(summary="Lauft die Patrouille ab und meldet Euch dann bei Hauptmann Danuvin.",
                                     text="Die Straßen von Westfalle sind nicht mehr sicher. Zeigt den Defias, dass die "
                                          "Volkswehr wacht.", choices=[], rewards=[], xp=600, money=0)}
    p[2]["locale"] = "deDE"
    # Framerate and network (Holger, 7 Dec 2026): Borin's framerate drops in a fight and his latency spikes once, Cira's
    # machine is slow and far away; yours is the fake client's steady 60 fps and 80 ms. One value per read: a framerate
    # each second, a latency each 30 s.
    p[1]["fps"] = [60, 58, 61, 57, 41, 12, 9, 22, 48, 60, 59, 44]
    p[1]["latency"] = [62, 85, 90, 85, 310]
    p[1]["cvars"] = {"useMaxFPSBk": "0"}       # no background cap: his dips count though the fake player sits still
    p[2]["fps"] = [24, 26, 22, 28, 25, 19]
    p[2]["latency"] = [180, 220, 250]
    three_ = copy.deepcopy(p[:3])              # the same three alone, for the party panel's widest columns
    w = World(p)
    for who, done in (("Cira Moonwhisper", "{ id = 65, level = 17, at = GetServerTime() - 75 }, "
                                           "{ id = 12, level = 16, at = GetServerTime() - 260 }"),
                      ("Borin Stonehand", "{ id = 65, level = 17, at = GetServerTime() - 70 }, "
                                          "{ id = 214, level = 17, at = GetServerTime() - 80 }, "
                                          "{ id = 102, level = 15, at = GetServerTime() - 130 }, "
                                          "{ id = 12, level = 16, at = GetServerTime() - 900 }, "
                                          "{ id = 22, level = 12, at = GetServerTime() - 3900 }"),
                      (LEAD, "{ id = 65, level = 17, at = GetServerTime() - 40 }")):
        w.clients[who].execute('PR.SetSetting("turnedIn", { [UnitGUID("player")] = { %s } })' % done)
    w.fire("Borin Stonehand", "TRAINER_SHOW")
    w.clients["Cira Moonwhisper"].execute("""
        PR.SetSetting("trainer", { [UnitGUID("player")] = { at = time(), level = 16, spells = {
            { name = "Rejuvenation", rank = "Rank 3", level = 16, cost = 1800, icon = 136081 },
            { name = "Healing Touch", rank = "Rank 4", level = 18, cost = 2000, icon = 136041 },
            { name = "Entangling Roots", rank = "Rank 2", level = 18, cost = 2000 },
            { name = "Thorns", rank = "Rank 3", level = 24, cost = 3000 } } } })""")
    settle(w, [LEAD, "Borin Stonehand", "Cira Moonwhisper"])
    w.run(150)          # framerate and latency samples over 2.5 min, and the hellos that bring them
    # Borin used his Hearthstone half a minute ago (58 min left) and opened his full mailbox
    gb_ = w.g("Borin Stonehand")
    gb_.HEARTH_CD = w.clients["Borin Stonehand"].table_from([w.now - 30, 3600])   # the fake clock starts at 0
    w.fire("Borin Stonehand", "BAG_UPDATE_COOLDOWN")
    w.fire("Borin Stonehand", "MAIL_INBOX_UPDATE")
    w.run(4)
    g = w.g(LEAD)
    c = w.clients[LEAD]

    def unit_frames(w, viewer):
        g = w.g(viewer)
        g.NOW = w.now
        g.TICK()
        nodes = []
        for uf in g.UNITFRAMES.values():
            if uf.shown:
                nodes += dump(w, viewer, uf)
        return nodes

    add("party-group-frames", "Group frames: a party of 5 after a check (green for the 3 with AllSet, one of them with red rows; grey for no AllSet and offline), "
        "each badge round, right below the role icon", unit_frames(w, LEAD))

    def column(w, viewer, member):
        """The AllSet window on Details (the party panel) with everything here and landed; w.hover, w.click and the mock's
        DEBUG_HOVER and DEBUG_CLICK point at this member's column from now on"""
        g = w.g(viewer)
        g.NOW = w.now
        g.OPEN_COLUMN(w.guid(member))
        land(w, viewer)
        w.run(3)                        # what the panel asks for arrives, and it redraws
        g.NOW = w.now
        land(w, viewer)
        return g.DEBUG_COLUMN()

    def value_tip(w, viewer, row, sid, title):
        """The hover of a value of the column, once what it asks for is here"""
        g = w.g(viewer)
        if g.DEBUG_HOVER(row, 0, None, True) is None:
            ok(False, "the column has a %s value with a tooltip" % row)
        else:
            w.run(2)
            land(w, viewer)
            add(sid, title, tooltip(w, viewer))
        g.HIDE_TIPS()

    def slots(w, viewer):
        """The paper doll's slots in the column: (slot number, its widget, its tooltip's lines), the tooltip left open"""
        g = w.g(viewer)
        doll = next(c_ for c_ in g.AllSetPartyPanel.columns.values() if c_.guid == g.COLUMN).doll.slots
        for slot in sorted(doll.keys()):
            if doll[slot].shown:
                t = g.DEBUG_HOVER("Equipment/", -slot, None, True)
                yield slot, doll[slot], list(t.lines.values()) if t else []
                g.HIDE_TIPS()

    def old_panel(w, viewer, member, how="panel"):
        """The old details panel's window, which no player can open any more (22 and 23 Dec 2026): every picture and check
        that calls this goes with it"""
        g = w.g(viewer)
        g.NOW = w.now
        if how == "minimap":
            mb = g.PR.MinimapButton()
            g.PR.ShowOwnDetailsPanel(mb, True)   # the panel as the character sheet's button opens it, by the minimap
        else:
            g.PR.ShowDetailsPanel(w.guid(member))
        w.run(3)                        # what the panel asks for arrives, and it redraws
        g.NOW = w.now
        g.PR.RefreshDetailsPanel()
        return dump(w, viewer, g.AllSetDetailsPanel)

    # Tooltips on the Details tab: the values of Borin's column (his lists arrive on the hover), Cira's bags
    column(w, LEAD, "Borin Stonehand")
    for row, sid in (("Consumables/Buff food", "buff-food"), ("Consumables/Healing potions", "health-potions")):
        value_tip(w, LEAD, row, "tooltip-" + sid, "Tooltip: Borin's %s bar" % row.split("/")[1])
    column(w, LEAD, "Cira Moonwhisper")
    value_tip(w, LEAD, "Bags/Bags", "tooltip-bags", "Tooltip: Cira's Bags bar, her bags full")
    # While a newer bag list is on its way (8 Dec 2026): the list held, each bag's size instead of its free slots
    column(w, LEAD, "Borin Stonehand")
    _borin, _heard = w.guid("Borin Stonehand"), g.PR.Peek(w.guid("Borin Stonehand"), "bagList").heard
    g.PR.SetHeard(_borin, "bagList", "newer-fp")
    g.DEBUG_HOVER("Bags/Bags", 0, None, True)
    w.details(LEAD)
    add("tooltip-bags-on-its-way", "Tooltip: Borin's Bags bar while his newer bag list is on its way (each bag's size)",
        tooltip(w, LEAD))
    g.HIDE_TIPS()
    g.PR.SetHeard(_borin, "bagList", _heard)
    # System (Holger, 7 Dec 2026): the AddOns bar, its tooltip the required add-ons and every other one; Framerate and
    # Network, their tooltips Min, Avg and Max
    for row, sid, what in (("System/AddOns", "addons", "AddOns bar, the required add-ons and the others"),
                           ("System/Framerate", "framerate", "Framerate, Min, Avg and Max"),
                           ("System/Network", "network", "Network, Min, Avg and Max")):
        value_tip(w, LEAD, row, "tooltip-" + sid, "Tooltip: Borin's %s" % what)
    # The talent window (Holger's pick A, 4 Dec 2026): a click on Borin's Unspent talent points
    column(w, LEAD, "Borin Stonehand")
    ok(w.click(LEAD, "Talents/Unspent talent points"), "Borin's Unspent talent points take a click")
    w.run(3)
    land(w, LEAD)
    tw = g.DEBUG_TALENTS()
    ok(tw.shown and tw.status is False and list(tw.trees.values()) == ["Arms 8", "Fury 3", "Protection 0"],
       "the talent window shows Borin's three trees %r" % list(tw.trees.values()))
    add("party-talent-window", "Talent window: Borin's talent trees, opened by a click on his Unspent talent points",
        dump(w, LEAD, g.AllSetPartyPanel) + dump(w, LEAD, g.AllSetTalentWindow))
    # A talent's tooltip stands left of it where it would not fit right of it (Holger's run, 7 Dec 2026: 6 px past the edge)
    tip = w.clients[LEAD].eval("""(function()
        local f = AllSetTalentWindow
        local t = f.talents[1]
        t.spellID = 100
        local out = {}
        for _, where in ipairs({ 200, UIParent:GetWidth() - 30 }) do
            t:ClearAllPoints(); t:SetPoint("TOPLEFT", UIParent, "TOPLEFT", where, -200)
            local enter = t:GetScript("OnEnter"); enter(t)
            out[#out + 1] = rawget(GameTooltip, "anchor")
            GameTooltip:Hide()
        end
        return table.concat(out, ",")
    end)()""")
    ok(tip == "ANCHOR_RIGHT,ANCHOR_LEFT", "a talent's tooltip: right of it with room, left of it at the screen's edge %r" % tip)
    # The tooltip check measures the text, not its font string's frame (Holger's run on 189-alpha, 7 Dec 2026: the game
    # gives a wrapped line the widest room, so the frame stands past the tooltip with every letter inside it)
    faults = w.clients[LEAD].eval("""(function()
        GameTooltip:SetOwner(UIParent, "ANCHOR_RIGHT"); GameTooltip:SetText("Title"); GameTooltip:AddLine("A line", 1, 1, 1, true)
        GameTooltip:Show()
        local fs = _G.GameTooltipTextLeft2
        local l, b, wd, h = fs:GetRect()
        local real = fs.GetRect
        fs.GetRect = function() return l, b, wd + 300, h end
        local out = {}
        fs.GetStringWidth = function() return wd - 2 end
        out[1] = #LOAD_TESTS().TooltipDrawFaults(nil, "Probe")
        fs.GetStringWidth = function() return wd + 100 end
        out[2] = #LOAD_TESTS().TooltipDrawFaults(nil, "Probe")
        fs.GetRect, fs.GetStringWidth = real, nil
        GameTooltip:Hide()
        return out[1] .. "," .. (out[2] > 0 and "fault" or "none")
    end)()""")
    ok(faults == "0,fault", "tooltip check: a frame wider than the tooltip with its text inside is fine, text past it isn't %r" % faults)
    # A game tooltip narrower than its text (Holger's run on 194-alpha: text 774 to 921 in a box 767 to 918) is widened
    fit = w.clients[LEAD].eval("""(function()
        GameTooltip:SetOwner(UIParent, "ANCHOR_RIGHT"); GameTooltip:SetText("Title"); GameTooltip:AddLine("A line", 1, 1, 1, true)
        GameTooltip:Show()
        local width = GameTooltip:GetWidth()
        PR.FitTooltip()
        local same = rawget(GameTooltip, "minWidth") == nil
        local fs = _G.GameTooltipTextLeft2
        local real = fs.GetRect
        local l, b, wd, h = fs:GetRect()
        local tl, _, tw = GameTooltip:GetRect()
        fs.GetRect = function() return l, b, tl + tw - l + 3, h end      -- 3 px past the box's right edge
        PR.FitTooltip()
        fs.GetRect = real
        local min = rawget(GameTooltip, "minWidth")
        GameTooltip:Hide()
        return tostring(same) .. "," .. tostring(min and min >= width + 3)
    end)()""")
    ok(fit == "true,true", "a tooltip holding its text is left alone, one narrower than its text is made wider %r" % fit)
    # A player below the talent level (Holger, 6 Dec 2026): it said "Checking..." for ever, now it says why
    low = w.guid("Borin Stonehand")
    g.PR.talentWindow.Hide(g.PR.talentWindow)
    w.click(LEAD, "Talents/Unspent talent points")
    w.clients[LEAD].execute("for _, m in ipairs(ROSTER) do if m.name == 'Borin Stonehand' then m.level = 7 end end")
    g.PR.QueueRosterScan(); w.run(2); land(w, LEAD); g.PR.RefreshTalentWindow()
    tw = g.DEBUG_TALENTS()
    ok(tw.shown and tw.status == "No talents before level 10", "the talent window of a level 7 player says why: %r" % [tw.shown, tw.status])
    add("party-talent-window-low-level", "Talent window: a player below level 10, where it said Checking for ever",
        dump(w, LEAD, g.AllSetPartyPanel) + dump(w, LEAD, g.AllSetTalentWindow))
    w.clients[LEAD].execute("for _, m in ipairs(ROSTER) do if m.name == 'Borin Stonehand' then m.level = nil end end")
    g.PR.QueueRosterScan(); w.run(2)
    g.PR.talentWindow.Hide(g.PR.talentWindow)
    # Weapon skills (Holger's pick B, 4 Dec 2026): Borin's missing weapons by weapon master, then the learned ones
    column(w, LEAD, "Borin Stonehand")
    value_tip(w, LEAD, "Talents/Weapon skills", "tooltip-weapon-skills", "Tooltip: Borin's Weapon skills bar (where to "
              "learn the missing ones)")
    column(w, LEAD, "Cira Moonwhisper")
    value_tip(w, LEAD, "Talents/Spells to learn", "tooltip-spells-to-learn", "Tooltip: Cira's Spells to learn (new since "
              "her last class trainer visit, left at it)")
    value_tip(w, LEAD, "Equipment/Durability", "tooltip-durability", "Tooltip: Cira's Durability (her items lowest first, "
              "the Repair, Worn, Fine scale)")
    value_tip(w, LEAD, "Equipment/Fit", "tooltip-fit", "Tooltip: Cira's Fit (the slots to fill, replace and equip)")
    # Each slot's bar is as full as the Fit its tooltip says: 100% new, 0% to be replaced
    bad, n_slots = [], 0
    drawn_ = w.details(LEAD)["doll"]                  # each slot's bar as drawn: how full, 0 to 1
    for i, _, lines in slots(w, LEAD):
        n_slots += 1
        # another player's durability is a 5% step: "about 85%", "less than 5%" (1%), "more than 95%" (100%)
        edges = {"less than 5": 1, "more than 95": 100}
        wear = next((edges.get(m.group(1)) or int(m.group(1)) for l in lines
                     for m in [re.match(r"Fit  (?:about )?(\d+|less than 5|more than 95)%$", l)] if m), None)
        fill = drawn_[i]["bar"] or 0
        slot = lines[0] if lines else "slot %d" % i
        if wear is None:
            if fill:
                bad.append("%s: a bar, but no Fit in its tooltip" % slot)
        elif abs(fill * 100 - wear) > 1.5:
            bad.append("%s: bar %.0f%% full, tooltip says Fit %d%%" % (slot, fill * 100, wear))
    ok(n_slots == 19 and not bad, "each of the 19 paper doll slots' bars is as full as the Fit in its tooltip %s" % bad)
    for _, _, lines in slots(w, LEAD):
        for name, sid, what in (("Chest", "chest", "worn chest"), ("Legs", "legs", "empty legs slot, counted as 0%")):
            if slot_title(lines) == name:
                add("tooltip-slot-" + sid, "Tooltip: Cira's %s" % what, tooltip(w, LEAD))
    column(w, LEAD, LEAD)
    for _, _, lines in slots(w, LEAD):
        if slot_title(lines) == "Head":
            add("tooltip-slot-head-new", "Tooltip: your head slot, a new item at full durability", tooltip(w, LEAD))
        if slot_title(lines) == "Ranged":
            add("tooltip-slot-ranged-cant-use", "Tooltip: your Ranged slot: a Paladin has no ranged weapon to learn",
                tooltip(w, LEAD))
        if slot_title(lines) == "Finger 1":
            add("tooltip-slot-finger-no-durability", "Tooltip: your Finger 1, a ring: no durability, so age only",
                tooltip(w, LEAD))
    # Your own column's header at the maximum level (the experience bar full and golden), with unread mail
    old_xp, g.XP = g.XP, "max"
    w.fire(LEAD, "PLAYER_XP_UPDATE", "player")
    w.run(2)
    land(w, LEAD)
    value_tip(w, LEAD, "Header", "tooltip-party-header-max", "Tooltip: your own column's header at the maximum level, "
              "unread mail")
    g.XP = old_xp
    w.fire(LEAD, "PLAYER_XP_UPDATE", "player")
    w.run(2)
    g.PR.HidePartyPanel()

    # The old details panel's own pictures: its window, side tabs, header hovers, rows' keys, one special bag alone
    def old_panel_pictures():
        add("party-details-own", "Details panel: your own (Arin, paladin level 21), opened from the minimap button",
            old_panel(w, LEAD, LEAD, "minimap"))
        add("party-details-borin", "Details panel: Borin (warrior, no mana: no Drinks or Mana potions; class trainer visited "
            "at his level, 2 spells left)",
            old_panel(w, LEAD, "Borin Stonehand"))
        add("party-details-cira", "Details panel: Cira (druid, worn gear, full bags, 2 unspent talent points, spells came in "
            "after her last class trainer visit)",
            old_panel(w, LEAD, "Cira Moonwhisper"))
        add("party-details-dax", "Details panel: Dax, who has no AllSet", old_panel(w, LEAD, "Dax Ironfoot"))
        add("party-details-eli", "Details panel: Eli, offline", old_panel(w, LEAD, "Eli Dawnshade"))
        # The Quest log bar's tooltip (Holger, 7 Dec 2026): Cira's list arrives on hover, the titles from the leader's game
        old_panel(w, LEAD, "Cira Moonwhisper")
        if g.DEBUG_HOVER("Quests/Quest log", "bar", "AllSetDetailsPanel", True) is None:
            ok(False, "the details panel has a Quests/Quest log row to hover")
        else:
            w.run(2)
            w.details(LEAD)
            add("tooltip-quest-log", "Tooltip: Cira's Quest log bar: recently turned in, ready to turn in, open",
                tooltip(w, LEAD))
        g.HIDE_TIPS()

        old_panel(w, LEAD, "Borin Stonehand")
        g.DEBUG_HOVER("Bags/Reagent Bag", "bar", "AllSetDetailsPanel", True)
        w.run(2)
        g.PR.RefreshDetailsPanel()
        add("tooltip-reagent-bag", "Tooltip: Borin's Reagent Bag bar", tooltip(w, LEAD))
        g.HIDE_TIPS()
        old_panel(w, LEAD, "Borin Stonehand")
        ok(g.DEBUG_CLICK("Bags/Reagent Bag", "bar", "AllSetDetailsPanel"), "the details panel's Bags/Reagent Bag row takes a click")
        w.run(3)
        g.NOW = w.now
        g.PR.RefreshDetailsPanel()
        bags = g.DEBUG_BAGS()
        ok(bags.shown and bags.status is False, "the bag window shows Borin's Reagent Bag once they are here")
        add("party-bag-window-reagent-bag", "Bag window: Borin's Reagent Bag, opened by a click on its row",
            dump(w, LEAD, g.AllSetDetailsPanel) + dump(w, LEAD, g.AllSetBagWindow))
        g.PR.bagWindow.Hide(g.PR.bagWindow)
        old_panel(w, LEAD, "Cira Moonwhisper")
        # Every row's tooltip on the whole row (Holger, 4 Dec 2026, as Condition's, now Fit's, already was): from the key's left edge
        # across the gap to the value's or bar's right edge, and as tall as the key and the value
        hovers = json.loads(g.ENC(g.ROW_HOVERS("AllSetDetailsPanel")))
        bad = []
        for r in hovers:
            h, parts = r.get("hover"), [x for x in (r.get("keyRect"), r.get("value"), r.get("bar")) if x]
            if not h or not all(_inside(x, h) for x in parts) or not parts or abs(h[0] - r["keyRect"][0]) > 0.5:
                bad.append("%s/%s: %r over %r" % (r["path"], r["key"], h, parts))
        paths = {r["path"] + "/" + r["key"] for r in hovers}
        ok(not bad and {"Talents/Spells to learn", "Talents/Unspent talent points", "Equipment/Durability", "Equipment/Fit"} <= paths,
           "every row's tooltip is on the whole row, key, gap and value (%d rows) %s" % (len(hovers), bad[:3]))
        old_panel(w, LEAD, "Cira Moonwhisper")
        hov = g.AllSetDetailsPanel.sub3Hover
        hov.sc.OnEnter(hov)
        add("tooltip-readiness", "Tooltip: Cira's readiness phrase in the header (the phrase, the score, \"Fix these\" over the red "
            "checks, \"Improve these\" over the orange ones, each as the panel's row shows it, what Readiness is in small grey type)", tooltip(w, LEAD))
        hov.sc.OnLeave(hov)
        g.HIDE_TIPS()
        # Header A's overlays (9 Dec 2026): experience, the Location (the zone, with the Hearthstone) and mail, each on the
        # panel's header hover
        def head_tip(sid, title, member, hover):
            old_panel(w, LEAD, member)
            hv = g.AllSetDetailsPanel.head[hover]
            ok(hv.shown, "the header's %s hover is there on %s's panel" % (hover, member))
            hv.sc.OnEnter(hv)
            add(sid, title, tooltip(w, LEAD))
            hv.sc.OnLeave(hv)
            g.HIDE_TIPS()
        head_tip("tooltip-experience", "Tooltip: your experience bar (to the next level and rested, rounded to the level's "
                 "step)", LEAD, "xpHover")
        head_tip("tooltip-location-ready", "Tooltip: your zone, with your Hearthstone, ready", LEAD, "zoneHover")
        head_tip("tooltip-location-cooldown", "Tooltip: Borin's zone, with his Hearthstone on cooldown (the minutes left, "
                 "counting down)", "Borin Stonehand", "zoneHover")
        head_tip("tooltip-mail-unread", "Tooltip: your envelope (unread mail, the count at the last mailbox visit)", LEAD,
                 "mailHover")
        head_tip("tooltip-mail-full", "Tooltip: Borin's envelope (a full inbox, how many more wait)", "Borin Stonehand",
                 "mailHover")
        # The whisper invite (Holger, 16 Dec 2026): "No AllSet" on the third line of Dax's header, its hover and light
        head_tip("tooltip-details-no-allset", "Tooltip: No AllSet on the third line of Dax's details panel: his name, No "
                 "AllSet, and what a click does (your chat box opens with a whisper asking him to install AllSet)",
                 "Dax Ironfoot", "invite")
        ga_ = w.g(LEAD)
        old_xp = ga_.XP
        ga_.XP = "max"
        w.fire(LEAD, "PLAYER_XP_UPDATE", "player")
        w.run(2)
        head_tip("tooltip-experience-max", "Tooltip: the experience bar at the maximum level (full and golden)", LEAD,
                 "xpHover")
        ga_.XP = old_xp
        w.fire(LEAD, "PLAYER_XP_UPDATE", "player")
        w.run(2)
        # A side tab's hover (Holger's pick A, 8 Dec 2026): Borin's tab while Cira's panel is open, his name, then his
        # readiness hover as his own phrase shows it
        bt = [t for t in g.AllSetDetailsPanel.tabs.values() if t.shown and t.name == "Borin Stonehand"][0]
        bt.sc.OnEnter(bt)
        add("tooltip-side-tab", "Tooltip: Borin's side tab on Cira's panel, his name, then his readiness hover", tooltip(w, LEAD))
        # The pointer's light (Holger, 15 Dec 2026, refine/hover-light): what a click acts on lights under the pointer,
        # the side tab with the game's tab glow, a Bags row whole from its bar, a soft bar fading at both ends
        add("details-pointer-tab", "Details panel: the pointer on Borin's side tab, lit with the game's tab glow",
            dump(w, LEAD, g.AllSetDetailsPanel))
        bt.sc.OnLeave(bt)
        g.HIDE_TIPS()
        if g.DEBUG_HOVER("Bags/Bags", "bar", "AllSetDetailsPanel", True) is None:
            ok(False, "the details panel's Bags row has a tooltip")
        else:
            ok(g.PR.MouseLight(g.AllSetDetailsPanel.lineLists["Bags"].Get(g.AllSetDetailsPanel.lineLists["Bags"], "Bags").bar)
               == "list", "the pointer on Cira's Bags bar lights her Bags row")
            add("details-pointer-row", "Details panel: the pointer on Cira's Bags bar, the whole row lit (a soft warm bar "
                "fading at both ends)", dump(w, LEAD, g.AllSetDetailsPanel))
        g.DEBUG_HOVER("Bags/Bags", "bar", "AllSetDetailsPanel")
        g.HIDE_TIPS()
        g.PR.RefreshDetailsPanel()
        g.PR.HideDetailsPanel()
    old_panel_pictures()

    # The minimap button and the character window with AllSet's tab and button
    # The changelog window (/allset changelog; Holger, 6 Dec 2026: stages, only the newest open, the Statistics tab's
    # headers), on a fixed changelog, so the picture doesn't change with every release (which writes Changelog.lua anew)
    real_changelog = g.PR.CHANGELOG
    c.execute("""PR.CHANGELOG = {
        { "162-alpha", { { "Food and drink tooltips grouped.", "Plain food, Buff food and Drinks now show the rule, then \\"Counts\\" and \\"Doesn't count\\", highest level first." } } },
        { "161-alpha", { { "Potion tooltips grouped.", "Healing potions and Mana potions now list \\"Counts\\" and \\"Doesn't count\\", strongest first." } } },
        { "160-alpha", { { "Changelog window.", "Its scroll bar sits inside the window instead of over its right edge." } } },
        { "159-alpha", { { "", "No change for players." } } },
        { "158-alpha", { { "Potion rows use the game's words.", "In the details panel they are now Healing potions and Mana potions." } } },
        { "157-alpha", { { "Self test screenshots every time.", "/allset selftest takes a screenshot of each screen on every run." } } },
        { "156-alpha", { { "What changed, in the game.", "/allset changelog opens a window with every version that changed something for players." },
                         { "", "/allset selftest ends its results with how your AllSet sees the group's sync and messages." } } },
        { "155", { { "", "The same as 155-alpha, now as a stable version." } } },
        { "154-alpha", { { "Self test in a window.", "Its results in a window you can copy from." } } },
        { "153-alpha", { { "One row for the class trainer.", "Spells to learn: 7, or 7, 2 new in red." } } },
        { "145", { { "Bag window.", "Click a Bags row in the details panel: a bag window opens beside it." } } },
        { "0.1", { { "", "First release, for WoW Forever." } } } }""")
    w.slash(LEAD, "changelog")
    add("changelog", "Changelog window (/allset changelog): changes by stage, only the newest open, the Statistics tab's headers",
        dump(w, LEAD, g.AllSetChangelog))
    # A long stage scrolls: the game's MinimalScrollBar, inside the window and on AllSet's mouse list
    c.execute("""PR.CHANGELOG = {}
        for i = 40, 1, -1 do PR.CHANGELOG[#PR.CHANGELOG + 1] = { i .. "-alpha", { { "Change " .. i .. ".", "A change long enough to wrap onto a second line in the window, as many do." } } } end""")
    w.slash(LEAD, "changelog"); w.slash(LEAD, "changelog")
    add("changelog-scrolls", "Changelog window: a long stage, with the game's scroll bar", dump(w, LEAD, g.AllSetChangelog))
    bar = g.AllSetChangelog.ScrollBar
    win = g.PR.ScreenRect(g.AllSetChangelog)
    for part, name in ((bar, "scroll bar"), (bar.Back, "scroll up button"), (bar.Forward, "scroll down button"),
                       (bar.Track, "scroll bar track"), (bar.Track.Thumb, "scroll bar thumb")):
        r = g.PR.ScreenRect(part)
        ok(r is not None and _inside(_box(r), _box(win)),
           "changelog window: its %s inside the window %r in %r" % (name, r and _box(r), _box(win)))
        ok(g.PR.mouseListed[part] is not None, "changelog window: its %s on AllSet's mouse list" % name)
    # A stable version with a summary (Holger, 9 Dec 2026, variant 2): its summary first, then "Every change" closed
    # with the count; opened, every change right under it, scrolled to the line
    c.execute("""PR.CHANGELOG = {
        { "163", { { "", "The same as 163-alpha, now as a stable version." } }, summary = {
            { "Condition for every item.", "Durability, age and Pawn upgrades in one value per slot and for the whole character, on a paper doll." },
            { "Windows behind the rows.", "Click Bags for what is in them, Unspent talent points for the talent trees." },
            { "Up to date by itself.", "AllSet checks the group on a join, a login or a reload; another player's panel follows them within seconds." },
            { "Food and potions grouped.", "Their tooltips list what counts and what doesn't, strongest first." },
            { "What changed, in the game.", "/allset changelog lists the changes for players, newest first." } } },
        { "163-alpha", { { "Bags tooltips agree with the Bags row.", "Another player's bag list comes when you open their panel and follows their bags while it is open." } } },
        { "162-alpha", { { "Food and drink tooltips grouped.", "Plain food, Buff food and Drinks now show the rule, then \\"Counts\\" and \\"Doesn't count\\", highest level first." } } },
        { "161-alpha", { { "Potion tooltips grouped.", "Healing potions and Mana potions now list \\"Counts\\" and \\"Doesn't count\\", strongest first." } } },
        { "160-alpha", { { "Changelog window.", "Its scroll bar sits inside the window instead of over its right edge." } } },
        { "158-alpha", { { "Potion rows use the game's words.", "In the details panel they are now Healing potions and Mana potions." } } },
        { "156-alpha", { { "What changed, in the game.", "/allset changelog opens a window with every version that changed something for players." } } },
        { "155", { { "", "The same as 155-alpha, now as a stable version." } } },
        { "154-alpha", { { "Self test in a window.", "Its results in a window you can copy from." } } },
        { "145", { { "Bag window.", "Click a Bags row in the details panel: a bag window opens beside it." } } },
        { "0.1", { { "", "First release, for WoW Forever." } } } }""")
    w.slash(LEAD, "changelog"); w.slash(LEAD, "changelog")
    add("changelog-summary", "Changelog window: a stable version opens with its summary, Every change closed with its count",
        dump(w, LEAD, g.AllSetChangelog))
    box = g.AllSetChangelog.ScrollBox
    every = next(e for e in g.DEBUG_LIST(box).values() if e.kind == "every")
    every.button.sc.OnClick(every.button)
    box.ScrollToElementDataByPredicate(box, lambda n: bool(n.data.every), g.ScrollBoxConstants.AlignBegin)
    add("changelog-every-change", "Changelog window: Every change opened, its changes right under it",
        dump(w, LEAD, g.AllSetChangelog))
    g.PR.CHANGELOG = real_changelog
    g.AllSetChangelog.Hide(g.AllSetChangelog)
    add("minimap-button", "Minimap button", dump(w, LEAD, g.AllSetMinimapButton))
    # Its hover (Holger, 8 Dec 2026): the readiness tooltip of your own panel, as it is
    mb = g.PR.MinimapButton()
    mb.sc.OnEnter(mb)
    add("tooltip-minimap-button", "Tooltip: the minimap button, your readiness hover as the panel's phrase shows it",
        tooltip(w, LEAD))
    mb.sc.OnLeave(mb)
    g.HIDE_TIPS()
    # The add-on menu line's hover (Holger, 12 Dec 2026): AllSet and the version, the two clicks
    g.AllSet_OnAddonCompartmentEnter(g.UIParent, g.UIParent)
    add("tooltip-addon-menu", "Tooltip: AllSet's line in the game's add-on menu, the version and its two clicks",
        tooltip(w, LEAD))
    g.AllSet_OnAddonCompartmentLeave()

    # The party panel (Holger, 9 Dec 2026, refine/group-panel): left-click on the minimap button (right-click until 22 Dec 2026); one column per player
    # in the order of the party frames, what's fine dimmed, the party's quests by level with the Not on list
    g.NOW = w.now
    mb.sc.OnClick(mb, "LeftButton")
    w.run(4)
    g.NOW = w.now
    g.PR.RefreshPartyPanel()
    pp = g.AllSetPartyPanel
    land(w, LEAD)
    add("party-panel", "Party panel: a party of 5 side by side, the quests by level "
        "with Borin's Not on list; Dax without AllSet and Eli offline say it in the header", dump(w, LEAD, pp))
    # The View menu (Holger, 13 Dec 2026, party-corner/ in the project files, variant D): open below the View button,
    # "Expand all" grey (every category open), "Collapse all"; what it covers of
    # the panel is under it
    pp.view.sc.OnClick(pp.view, "LeftButton")
    land(w, LEAD)
    vnodes_ = dump(w, LEAD, pp)
    vrect_ = next(n["rect"] for n in vnodes_ if n["name"] == "AllSetViewMenu")
    for n in vnodes_:
        if not n["name"].startswith("AllSetViewMenu") and n.get("rect") and _overlap(n["rect"], vrect_, 0):
            n["covered"] = True
    add("party-panel-view-menu", "Party panel: the View menu open below its button, "
        "Expand all grey while every category is open, Collapse all", vnodes_)
    ok(pp.viewMenu.IsShown(pp.viewMenu), "the View menu is open for its screen")
    pp.view.sc.OnClick(pp.view, "LeftButton")
    # The last answering column's tooltips at the screen's right stand left of what they describe (Holger's run on 265-alpha: the
    # game pushed the Readiness, AddOns bar and Spells to learn tooltips back over their cells); the panel set against
    # the screen's right and its top, so the Readiness hover has no room above the window either
    side = w.clients[LEAD].eval("""(function()
        local f = AllSetPartyPanel
        local p = { f:GetPoint() }
        f:ClearAllPoints(); f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", 0, 0)
        local col, first
        for _, c in ipairs(f.columns) do
            if c.guid and c.addons.tip ~= nil and c.spells.tip ~= nil then      -- a player whose AllSet answered
                if not col or (c.drawX or 0) > (col.drawX or 0) then col = c end
                if not first or (c.drawX or 0) < (first.drawX or 0) then first = c end
            end
        end
        local R = AllSet.Places.ScreenRect
        -- the panel moved right until that column ends at the screen's right (the columns after it past the edge)
        local clamped = rawget(f, "clamped")
        f:SetClampedToScreen(false)
        local out = {}
        -- that column ending at the screen's right, the columns after it past the edge
        f:ClearAllPoints(); f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", f:GetWidth() - (col.drawX or 0) - 185, 0)
        for _, c in ipairs({ col.hd.hover, col.addons, col.spells, first.addons }) do
            HIDE_TIPS(); GameTooltip:SetOwner(UIParent, "ANCHOR_NONE")
            c:GetScript("OnEnter")(c)
            local T = SHOWN_TIP()
            local t, o = R(T), R(c)
            local over = t and o and math.min(t[3], o[3]) - math.max(t[1], o[1]) > 2
                and math.min(t[4], o[4]) - math.max(t[2], o[2]) > 2
            out[#out + 1] = (T:GetOwner() ~= c and "no tooltip" or t and o
                and (t[1] >= o[3] - 1 and "right" or t[3] <= o[1] + 1 and "left" or "on it") or "none")
                .. (over and " over it" or "")
            if c:GetScript("OnLeave") then c:GetScript("OnLeave")(c) end
            HIDE_TIPS()
        end
        f:SetClampedToScreen(clamped)
        f:ClearAllPoints(); f:SetPoint(unpack(p))
        return table.concat(out, ",")
    end)()""")
    ok(side == "left,left,left,right", "party panel at the screen's right: the last answering column's header, AddOns "
       "bar and Spells to learn tooltips left of what they describe, never over it; the first column's right of it %r" % side)
    # The header's one overlay (Holger's pick C, 11 Dec 2026): Borin's, beside his column
    bh = next(c_.hd.hover for c_ in pp.columns.values() if c_.guid == w.guid("Borin Stonehand"))
    bh.sc.OnEnter(bh)
    add("tooltip-party-header", "Tooltip: a party column's header (Borin): his name, Score and what to fix or improve, "
        "the Hearthstone, the experience in numbers, the mail", tooltip(w, LEAD))
    bh.sc.OnLeave(bh)
    g.HIDE_TIPS()
    # The whisper invite (Holger, 16 Dec 2026, whisper-invite/decision.md): the pointer on "No AllSet" in Dax's header,
    # lit like a quest line, the header's overlay with the click hint in its footer
    dh = next(c_.hd.invite for c_ in pp.columns.values() if c_.guid == w.guid("Dax Ironfoot"))
    ok(dh.shown, "the whisper invite's click is over No AllSet in Dax's column")
    dh.sc.OnEnter(dh)
    ok(g.PR.MouseLight(dh) == "line", "the pointer on Dax's No AllSet lights it like a quest line")
    add("party-panel-pointer-no-allset", "Party panel: the pointer on No AllSet in Dax's header, lit like a quest line "
        "(a click opens your chat box with a whisper asking him to install AllSet)", dump(w, LEAD, pp))
    add("tooltip-party-no-allset", "Tooltip: No AllSet in a party column's header (Dax): his name, No AllSet, and what a "
        "click does", tooltip(w, LEAD))
    dh.sc.OnLeave(dh)
    g.HIDE_TIPS()
    # The old details panel over the party panel (goes with it; Holger, 9 Dec 2026: "the z-axis is entirely unclear and a mess"): the one opened last
    # on DIALOG, drawn whole over the other on HIGH (the game draws one strata whole before the next)
    strata_order = {"HIGH": 1, "DIALOG": 2}
    dp = g.AllSetDetailsPanel

    def overlap_panels():
        dp.ClearAllPoints(dp)
        dp.SetPoint(dp, "TOPLEFT", pp, "TOPLEFT", 160, -60)
        land(w, LEAD)
        back, front = (dump(w, LEAD, p_) for p_ in sorted((pp, dp), key=lambda p_: strata_order[p_.GetFrameStrata(p_)]))
        # what the panel in front covers of the one behind is drawn under it: hidden, for the checks on what shows
        fr = front[0]["rect"]
        for n in back:
            if n.get("rect") and _overlap(n["rect"], fr, 0):
                n["covered"] = True
        return back + front

    g.PR.ShowOwnDetailsPanel()
    ok(dp.GetFrameStrata(dp) == "DIALOG" and pp.GetFrameStrata(pp) == "HIGH",
       "panels overlapping: the details panel opened last in front of the party panel")
    add("panels-overlap", "Both panels over each other: the details panel, opened last, whole in front of the party panel",
        overlap_panels())
    g.PR.ShowPartyPanel()
    w.run(3)
    land(w, LEAD)
    ok(dp.GetFrameStrata(dp) == "HIGH" and pp.GetFrameStrata(pp) == "DIALOG",
       "panels overlapping: the party panel opened again comes to the front")
    add("panels-overlap-party-front", "Both panels over each other: the party panel, opened again, whole in front of "
        "the details panel", overlap_panels())
    g.PR.HideDetailsPanel()
    # Pointing at a quest (Holger's pick F, 9 Dec 2026): it lights in every column, Borin's Not on line too; no tooltip,
    # no text (each player's stage on the Quests line went 10 Dec 2026)
    qline = None
    for q_ in pp.columns[3].lines["ready"].values():
        if q_.shown and q_.quest == 153:
            qline = q_
    ok(qline is not None, "party panel: Cira's ready quest Red Leather Bandanas drawn")
    if qline is not None:
        g.HIDE_TIPS()
        qline.sc.OnEnter(qline)
        land(w, LEAD)
        ok(not g.TIP_SHOWN(), "party panel: a quest line shows no tooltip")
        add("party-panel-pointed", "Party panel: the pointer on Red Leather Bandanas, lit in every column (Borin's Not on "
            "line too), the name in the middle of its light, its own line lit in its difficulty colour", dump(w, LEAD, pp))
        qline.sc.OnLeave(qline)
        land(w, LEAD)
    # The pointer's light on a cell (Holger, 15 Dec 2026): Cira's Bags bar, its cell alone
    cb = pp.columns[3].bags
    cb.sc.OnEnter(cb)
    ok(g.PR.MouseLight(cb) == "list", "party panel: the pointer on Cira's Bags bar lights its cell")
    add("party-panel-pointer-bags", "Party panel: the pointer on Cira's Bags bar, its cell lit (not the cells beside it)",
        dump(w, LEAD, pp))
    cb.sc.OnLeave(cb)
    g.HIDE_TIPS()
    # The quest panel (Holger, 11 Dec 2026, refine/quest-panel): a click on a quest line opens it beside the party panel
    def quest_line(qid):
        for col_ in pp.columns.values():
            for sec_ in ("ready", "open", "turnedIn", "noton"):
                for q_ in col_.lines[sec_].values():
                    if q_.shown and q_.quest == qid:
                        return q_
        return None

    def quest_click(qid):
        q_ = quest_line(qid)
        if q_ is not None:
            q_.sc.OnMouseUp(q_, "LeftButton")
        return q_ is not None

    qp = g.AllSetQuestPanel
    # centred, five columns leave no room on either side: it stays on screen, over the party panel's edge
    ok(quest_click(135), "quest panel: a click on Defias Brotherhood (yours) opens it")
    land(w, LEAD)
    ql, _, qw, _ = qp.GetRect(qp)
    ok(ql >= 0 and ql + qw <= g.UIParent.GetWidth(g.UIParent), "quest panel: no room beside the party panel, on screen")
    quest_click(135)
    land(w, LEAD)
    # dragged to the screen's left edge, as a leader would: right of it and of its side tabs, top edges level, 4 apart from the tabs
    pp.ClearAllPoints(pp)
    pp.SetPoint(pp, "TOPLEFT", g.UIParent, "TOPLEFT", 20, -20)
    ok(quest_click(135), "quest panel: a click on Defias Brotherhood (yours) opens it")
    land(w, LEAD)
    pl, pb, pw, ph = pp.GetRect(pp)
    ql, qb, qw, qh = qp.GetRect(qp)
    ok(abs(ql - (pl + pw) - 4 - g.PR.WindowTabsReach(pp)) < 0.01 and abs((qb + qh) - (pb + ph)) < 0.01,
       "quest panel: right of the party panel and its side tabs, 4 apart, top edges level (%r, %r)" % ((pl, pb, pw, ph), (ql, qb, qw, qh)))
    ok(g.PR.QuestPanelShows() == 135 and qp.IsShown(qp), "quest panel: it shows the quest clicked")
    add("quest-panel-own", "Quest panel: your own quest (Defias Brotherhood) beside the party panel, your page at once, "
        "every player's progress per objective (Cira done, dimmed), the rewards, Abandon, Share and Untrack",
        dump(w, LEAD, qp))
    add("party-panel-quest-lit", "Party panel with the quest panel: the quest it shows lit in every column, a gold edge "
        "on its left", dump(w, LEAD, pp) + dump(w, LEAD, qp))
    # Another player's quest: Checking... until Cira's page is here (nobody else has it in their log), then her German text
    ok(quest_click(102), "quest panel: a click on Patrolling Westfall (Cira's) switches it")
    g.PR.RefreshQuestPanel()
    add("quest-panel-checking", "Quest panel: Cira's quest, Checking... until her page is here, the buttons greyed out",
        dump(w, LEAD, qp))
    land(w, LEAD)
    w.run(8)
    land(w, LEAD)
    ok(quest_click(214), "quest panel: a click on Red Leather Bandanas (Cira's) switches it")
    w.run(8)
    land(w, LEAD)
    m_ = g.PR.QuestPanelModel(214, g.PR.PartyPanelPlayers())
    ok(m_["from"] == "Cira Moonwhisper" and not m_.buttons.on,
       "quest panel: Cira's quest from Cira's game, the buttons greyed out (%r)" % (m_["from"],))
    add("quest-panel-other", "Quest panel: Cira's quest in her German text (Text from Cira's game), her bars full and "
        "dimmed, Turned in, Not on quest, Offline and No AllSet below, the buttons greyed out", dump(w, LEAD, qp))
    quest_click(214)
    land(w, LEAD)
    ok(not qp.IsShown(qp), "quest panel: a click on the same quest line closes it")
    pp.ClearAllPoints(pp)
    pp.SetPoint(pp, "CENTER")
    land(w, LEAD)
    # An Others icon's hover (an item or spell named by its row)
    other = None
    for col_ in pp.columns.values():
        for o_ in col_.others.values():
            if other is None and o_.shown and o_.other:
                other = o_
    ok(other is not None, "party panel: an Others icon drawn")
    if other is not None:
        other.sc.OnEnter(other)
        add("tooltip-party-others", "Tooltip: an Others icon on the party panel", tooltip(w, LEAD))
        other.sc.OnLeave(other)
    g.HIDE_TIPS()
    # Every category folded (Holger, 13 Dec 2026, party-collapse): lamps per player, the Quests' three numbers; a lamp's
    # hover is its value's (the details panel's), a quest number's lists the quests it counts
    fold_bands = [b_ for b_ in pp.bands.values() if b_.toggle]
    for b_ in fold_bands:
        b_.toggle.sc.OnClick(b_.toggle, "LeftButton")
    land(w, LEAD)
    add("party-panel-folded", "Party panel with every category folded: Basics, Consumables and Equipment as lamps in "
        "their values' colours, the Quests as one lamp, the quest log's fill", dump(w, LEAD, pp))
    bcol = next(c_ for c_ in pp.columns.values() if c_.guid == w.guid("Borin Stonehand"))
    lamp_ = bcol.lamps["AddOns"]
    lamp_.sc.OnEnter(lamp_)
    add("tooltip-party-lamp", "Tooltip: Borin's AddOns lamp, the details panel's AddOns hover", tooltip(w, LEAD))
    lamp_.sc.OnLeave(lamp_)
    num_ = bcol.qlamp
    num_.sc.OnEnter(num_)
    add("tooltip-party-quest-log", "Tooltip: Borin's folded Quests lamp, the details panel's Quest log hover with "
        "In common, Only theirs and Missing, and who isn't counted", tooltip(w, LEAD))
    num_.sc.OnLeave(num_)
    g.HIDE_TIPS()
    for b_ in fold_bands:
        b_.toggle.sc.OnClick(b_.toggle, "LeftButton")
    land(w, LEAD)
    # The quest sections folded into their counts (Holger, 23 Dec 2026), and a count's hover
    parts_ = [b_.part for b_ in pp.bands.values() if b_.part and b_.id != "turnedIn"]
    for p_ in parts_:
        p_.sc.OnClick(p_, "LeftButton")
    land(w, LEAD)
    add("party-panel-sections", "Party panel with the four quest sections folded: each player's count in each, None and - "
        "as they are", dump(w, LEAD, pp))
    count_ = bcol.status["turnedIn"]
    count_.sc.OnEnter(count_)
    add("tooltip-party-section", "Tooltip: Borin's folded Turned in, his quests and when he turned them in", tooltip(w, LEAD))
    count_.sc.OnLeave(count_)
    g.HIDE_TIPS()
    for p_ in parts_:
        p_.sc.OnClick(p_, "LeftButton")
    land(w, LEAD)
    rect = g.PR.ScreenRect(pp)
    box_ = _box(rect) if rect is not None else None
    # 1033 wide (the key column 13 wider for the keys under the section names, Holger, 15 Dec 2026); its height follows
    # the longest quest log (here 13 quests): at most 900
    ok(box_ is not None and box_[2] - box_[0] <= 1033 and box_[3] - box_[1] <= 900,
       "party panel: a party of 5 fits Holger's screen, at most 1033 x 900 with 13 quests in a log (%r)" % (box_,))
    # One width per party size (Holger, 23 Dec 2026): 175 for five; Dax without AllSet and Eli offline 115
    geo_ = [c_.geo.w for c_ in pp.columns.values() if c_.guid and c_.geo]
    ok(geo_ == [175, 175, 175, 115, 115],
       "party panel: a party of five, 175 each, no AllSet and offline 115 (%r)" % (geo_,))
    bcol_ = next(c_ for c_ in pp.columns.values() if c_.guid == w.guid("Borin Stonehand"))
    # The party Bags hover and the bag window list the special bags under their own headings (special bags A)
    bcol_.bags.sc.OnEnter(bcol_.bags)
    w.run(2)
    land(w, LEAD)
    add("tooltip-party-bags-special", "Tooltip: Borin's Bags in the party panel, the normal bags, then his Reagent Bag "
        "under its gold heading", tooltip(w, LEAD))
    bcol_.bags.sc.OnLeave(bcol_.bags)
    g.HIDE_TIPS()
    bcol_.bags.sc.OnMouseUp(bcol_.bags, "LeftButton")
    w.run(3)
    land(w, LEAD)
    sec_ = [s_.GetText(s_) for s_ in g.AllSetBagWindow.sections.values() if s_.IsShown(s_)]
    ok(sec_ == ["Reagent Bag"], "bag window from the party panel: the Reagent Bag in its own section (%r)" % (sec_,))
    ok(g.DEBUG_BAGS().status is False, "the bag window shows Borin's bags once they are here")
    # right of the panel's side tabs, not over them (it covered both until 362-alpha)
    pl_, _, pw_, _ = pp.GetRect(pp)
    bl_ = g.AllSetBagWindow.GetRect(g.AllSetBagWindow)[0]
    ok(bl_ >= pl_ + pw_ + g.PR.WindowTabsReach(pp) or bl_ < pl_,
       "bag window from the party panel: clear of the panel's side tabs (%r, %r)" % (bl_, pl_ + pw_))
    add("party-bag-window-special", "Bag window from Borin's party Bags bar: his bags, then the Reagent Bag in its own "
        "section under a gold heading", dump(w, LEAD, pp) + dump(w, LEAD, g.AllSetBagWindow))
    # A bag slot's tooltip stands left of it where it would not fit right of it (Holger's run on 265-alpha: the game
    # pushed Bag slot 8's back over the slot at the screen's right)
    tip = w.clients[LEAD].eval("""(function()
        local s
        for _, x in ipairs(AllSetBagWindow.slots) do if x.itemID and x:IsShown() then s = x; break end end
        if not s then return "no slot" end
        local out = {}
        for _, where in ipairs({ 200, UIParent:GetWidth() - 40 }) do
            s:ClearAllPoints(); s:SetPoint("TOPLEFT", UIParent, "TOPLEFT", where, -200)
            s:GetScript("OnEnter")(s)
            local t, o = AllSet.Places.ScreenRect(GameTooltip), AllSet.Places.ScreenRect(s)
            out[#out + 1] = rawget(GameTooltip, "anchor") .. ((t and o and math.min(t[3], o[3]) - math.max(t[1], o[1]) > 2
                and math.min(t[4], o[4]) - math.max(t[2], o[2]) > 2) and " over it" or "")
            GameTooltip:Hide()
        end
        return table.concat(out, ",")
    end)()""")
    ok(tip == "ANCHOR_RIGHT,ANCHOR_LEFT", "a bag slot's tooltip: right of it with room, left of it at the screen's edge, "
       "never over it %r" % tip)
    bcol_.bags.sc.OnMouseUp(bcol_.bags, "LeftButton")
    land(w, LEAD)
    # Borin goes offline: his column narrow, its skeleton in grey dotted outlines (Holger, 20 Dec 2026)
    bm_ = next(m_ for m_ in w.members if m_["name"] == "Borin Stonehand")
    bm_["online"] = False
    ns["roster_update"](w)
    w.run(2)
    g.NOW = w.now
    g.PR.RefreshPartyPanel()
    land(w, LEAD)
    geo_ = [c_.geo.w for c_ in pp.columns.values() if c_.guid and c_.geo]
    ok(geo_ == [175, 115, 175, 115, 115],
       "party panel: Borin goes offline: his column 115 beside the others' 175 (%r)" % (geo_,))
    add("party-panel-offline", "Party panel: Borin went offline; his column, Dax's without AllSet and Eli's narrow grey "
        "dotted skeletons with the class medallion, the others at their party size", dump(w, LEAD, pp))
    bm_["online"] = True
    ns["roster_update"](w)
    w.run(4)
    g.NOW = w.now
    g.PR.RefreshPartyPanel()
    land(w, LEAD)
    g.PR.HidePartyPanel()
    # A party of three (Holger, 23 Dec 2026): 284 each, the paper dolls' slots 37 (the 3D figure between them)
    wt_ = World(three_)
    settle(wt_, [m["name"] for m in three_])
    gt_ = wt_.g(LEAD)
    gt_.PR.ShowPartyPanel()
    wt_.run(5)
    gt_.NOW = wt_.now
    gt_.PR.RefreshPartyPanel()
    land(wt_, LEAD)
    pt_ = gt_.AllSetPartyPanel
    ok([(c_.geo.w, c_.drawSlot) for c_ in pt_.columns.values() if c_.guid] == [(284, 37)] * 3,
       "party panel: a party of three, 284 each, slots 37")
    add("party-panel-three", "Party panel: a party of three, every column 284 wide with the big paper doll",
        dump(wt_, LEAD, pt_))
    gt_.PR.HidePartyPanel()

    # The player opens the character window (C): the game shows it and runs its OnShow, which AllSet hooks
    def open_character():
        g.CharacterFrame.Show(g.CharacterFrame)
        c.execute("CharacterFrame.sc.OnShow(CharacterFrame)")
        w.run(1)
    open_character()
    g.TICK()
    add("character-window", "Character window: AllSet's side tab below the game's, no button on the character sheet (off by default)",
        dump(w, LEAD, g.CharacterFrame))
    g.PR.HideDetailsPanel()
    g.PR.HidePartyPanel()
    tab = g.PR.CharacterTab()
    ok(tab is not None and c.eval("AllSetCharacterTab:IsVisible()")
       and c.eval("AllSetCharacterTab.rel == CharacterFrame.ModeTabs.Tabs[6]"),
       "character window: AllSet's side tab shown, below the last of Forever's six side tabs")
    tab.sc.OnClick(tab, "LeftButton")
    g.TICK()
    add("character-window-open", "Character window: AllSet's tab clicked, the AllSet window on Details right of the side tabs, "
        "the tab lit", dump(w, LEAD, g.CharacterFrame) + dump(w, LEAD, g.AllSetPartyPanel))

    # Pawn's upgrade arrows (Holger, 4 Dec 2026): a ring that replaces Finger 1, and a one-handed weapon with the off hand
    # empty, which Pawn says fills it: the arrow on the empty Off Hand slot, and its tooltip says so
    pawn_lua = """
PawnIsInitialized = true
PAWN_UP = { [60001] = "|Hitem:50011|h", [60006] = false }
function PawnGetItemData(link) return { Link = link, ID = tonumber(link:match("item:(%d+)")) } end
function PawnIsItemAnUpgrade(item)
    local u = PAWN_UP[item.ID]
    if u == nil then return nil end
    return { { LocalizedScaleName = "Retribution", PercentUpgrade = 0.1, ExistingItemLink = u or nil } }
end
GEAR_DB = { [60001] = { "INVTYPE_FINGER", 15 }, [60006] = { "INVTYPE_WEAPON", 18 } }
"""
    pp = party()[:2]
    pp[0].update(record=True, window=True, lua=pawn_lua, spells=[198, 9116])   # Shield: the off hand is usable
    pp[0]["equipped"] = {1: 24, 5: 27, 11: 22, 16: 30}
    pp[0]["contents"] = {0: {1: [60001, 1], 2: [60006, 1]}}
    wpw = World(pp)
    settle(wpw, [LEAD, pp[1]["name"]])
    gp = wpw.g(LEAD)
    column(wpw, LEAD, LEAD)
    add("party-panel-pawn", "Party panel: Pawn upgrades in your bags, an arrow on Finger 1 and on the empty Off Hand",
        dump(wpw, LEAD, gp.AllSetPartyPanel))
    arrows = []
    for _, cell, lines in slots(wpw, LEAD):
        if cell.arrow.shown and lines:
            arrows.append(slot_title(lines))
        if slot_title(lines) == "Finger 1":
            # Fit follows Pawn (Holger, 8 Dec 2026): its one scale finds the ring in the bags 10% better
            add("tooltip-slot-finger-pawn", "Tooltip: your Finger 1 slot, a ring 10% better in the bags: Fit 30%, "
                "its Pawn row", tooltip(wpw, LEAD))
            ok("    Pawn  10% better in the bags" in lines and gp.PR.AGE_ONLY_TEXT in lines,
               "the slot's tooltip has Fit's Pawn row and the explanation of Fit (age and Pawn) %s" % lines)
        if slot_title(lines) == "Off Hand":
            add("tooltip-slot-off-hand-upgrade", "Tooltip: your empty Off Hand slot, with a Pawn upgrade in the bags",
                tooltip(wpw, LEAD))
    gp.PR.HidePartyPanel()
    ok(sorted(arrows) == ["Finger 1", "Off Hand"], "Pawn's arrow on Finger 1 and on the empty Off Hand slot %s" % arrows)

    old_panel(wpw, LEAD, LEAD, "minimap")
    add("pawn-details-own", "Details panel: Pawn upgrades in your bags, a ring for Finger 1 and a one-handed weapon for "
        "the empty Off Hand", dump(wpw, LEAD, gp.AllSetDetailsPanel))
    gp.PR.HideDetailsPanel()

    # A relic (Holger, 8 Dec 2026): a level 40 Paladin's libram of item level 16 ages three times slower and, with no
    # better one in the bags, stops at Worn
    pr = party()[:2]
    pr[0].update(record=True, window=True, level=40, lua='EQUIP_LOC = { [50018] = "INVTYPE_RELIC" }')
    pr[0]["equipped"] = {1: 40, 5: 40, 16: 40, 18: 16}
    pr[0]["durability"] = {1: [50, 50], 5: [50, 50], 16: [50, 50]}
    wrl = World(pr)
    settle(wrl, [LEAD, pr[1]["name"]])
    gr = wrl.g(LEAD)
    column(wrl, LEAD, LEAD)
    relic_lines = []
    for _, _, lines in slots(wrl, LEAD):
        if slot_title(lines) == "Ranged":
            relic_lines = lines
            add("tooltip-slot-ranged-relic", "Tooltip: your Ranged slot, a libram 24 levels behind: Worn, not red",
                tooltip(wrl, LEAD))
    gr.PR.HidePartyPanel()
    ok("    Age  Worn" in relic_lines and gr.PR.RELIC_TEXT in relic_lines,
       "a relic's tooltip says Age Worn and how a relic ages %s" % relic_lines)

    # /allset-tests in the test client: everything passes; with AllSet's tab or button gone it says so. Its results
    # go to its own window, not to chat (Holger, 6 Dec 2026), and to the saved variable AllSetTests
    def selftest(world=None, who=None, secs=330):
        world, who = world or w, who or LEAD
        gg = world.g(who)
        gg.LOAD_TESTS().selfTest = None
        world.selftest(who)
        world.run(secs)
        st = gg.LOAD_TESTS().selfTest
        out = list(gg.LOAD_TESTS().SelfTestText(st).split("\n")) if st else []
        print("\n".join(out)) if os.environ.get("SELFTEST_PRINT") else None
        return out

    def counts(out):
        m = re.match(r"AllSet self test: (\d+) passed, (\d+) failed, (\d+) skipped", out[0]) if out else None
        return tuple(int(x) for x in m.groups()) if m else None

    def fails(out):
        return [l for l in out if l.startswith("Fail ")]

    g.PR.HideDetailsPanel()
    n_chat = len(g.PRINTS)
    # The header names your level and class even when the cache holds nothing of you yet (was "Level ? ?")
    me_row = g.PR.players[g.PR.myGUID]
    me_row["game.level"] = None
    me_row["game.class"] = None
    lines = selftest()
    ok(len(lines) > 1 and re.search(r"Level \d+ \w+", lines[1]) and "?" not in lines[1].split(", UI scale")[0].split("Level")[1],
       "/allset-tests: its header says your level and class from a cold cache %r" % lines[1:2])
    ok(counts(lines) and counts(lines)[0] > 30 and counts(lines)[1] == 0 and not fails(lines),
       "/allset-tests: every check passes on the test client's screens %s" % (fails(lines) or lines[:1]))
    ok(any("Dungeons tab, every dungeon: 36 side panels" in l for l in lines)
       and any("the game names all " in l for l in lines)
       and any(int(n) > 900 for l in lines for n in re.findall(r"^Pass .* the game knows all (\d+) drops as weapons and armor$", l)),
       "/allset-tests: every dungeon's side panel is checked, its quests named, its bosses' drops known %r"
       % [l for l in lines if "every dungeon" in l])
    ok(all("Pass " + l in lines for l in (
           "Dungeons tab boss: the bosses' texts not loaded before the first boss",
           "Dungeons tab boss: AllSet_Bosses loaded by the first boss", "Boss window, a small boss: its texts show"))
       and any(re.match(r"Pass Boss window, a small boss: Cookie, 3 texts, \d+ drops ", l) for l in lines),
       "/allset-tests: the bosses' texts wait for the first boss, then show %r" % [l for l in lines if "boss" in l])
    said_ = plain_chat(list(g.PRINTS.values())[n_chat:])
    c_ = counts(lines) or (0, 0, 0)
    took_ = said_[9] if len(said_) > 9 else ""
    ok(said_[:8] == ["AllSet-Tests: self test started", " ", "run:", "  party ... a party of 5", "  takes ... 2 to 3 min, hands off",
                     "  results ... a window opens at the end", "AllSet-Tests: self test done", " "]
       and said_[8:] == ["result:", took_, "  passed ... %d" % c_[0], "  failed ... %d" % c_[1], "  skipped ... %d" % c_[2],
                         "  written ... at your next /reload"]
       and re.fullmatch(r"  took \.\.\. (\d+ min )?\d+ s", took_),
       "/allset-tests: in chat only its start answer (the party, how long, hands off, the results window) and its done "
       "answer (how long, the counts, /reload) (Holger, 9 and 12 Dec 2026); AllSet itself writes nothing %r" % said_)
    # the party panel (test coverage audit, 9 Dec 2026): its columns in the party frames' order, its tooltips compared
    # with its columns as the details panel's are
    pp_ = [l for l in lines if l.startswith(("Pass Party panel", "Fail Party panel"))]
    ok("Pass Party panel: its columns in the order of the party frames" in pp_
       and any(re.fullmatch(r"Pass Party panel: (\d+) tooltips say what the window shows", l)
               and int(re.fullmatch(r"Pass Party panel: (\d+) .*", l).group(1)) >= 15 for l in pp_),
       "/allset-tests: the party panel's step checks its columns' order and compares its tooltips with its columns %r" % pp_)
    # the party panel's header on the bright ground (Holger, 9 Dec 2026: the inset began above the Hearthstone and the
    # experience bar, "Dim what's fine" sat at the top, the title under the border art)
    ok(all(("Pass Party panel: " + t) in pp_ for t in (
           "every header on the bright ground, above the inset", "its title above the window's border art"))
       and any(re.fullmatch(r"Pass Party panel: the View button on the title bar, before the close button \(-?\d+\.\d off\)", l)
               for l in pp_),
       "/allset-tests: the party panel's step checks its header's ground, the box's place and the title %r" % pp_)
    win = g.AllSetSelfTestWindow
    ok(win is not None and win.IsShown(win) and win.box.highlighted and win.box.GetText(win.box) == "\n".join(lines),
       "/allset-tests: its results window opens with the whole run selected to copy")
    ok(g.AllSetTests is not None and g.AllSetTests.counts.fail == 0 and len(list(g.AllSetTests.screens.values())) >= 4,
       "/allset-tests: the run is kept in AllSetTests, with each screen it looked at %r"
       % [x.name for x in g.AllSetTests.screens.values()])
    # Screenshots (Holger, 6 Dec 2026: every run takes them, no "shots" argument): one per step with a screen, each
    # taken while that step's window is still open (in game only 3 of 5 landed and 2 showed no AllSet window)
    shots = list(g.SHOTS.values())
    screens_ = list(g.AllSetTests.screens.values())
    steps_shot = sorted({x.shot for x in screens_ if x.shot})
    # each screen's window open when the game took its picture (the mock's SHOTS name what was shown then): AllSet's
    # windows by name; the group frames, the minimap and the character window are the game's own
    window_ = {"Bag window": "AllSetBagWindow", "Talent window": "AllSetTalentWindow", "Repair hammer": "AllSetPartyPanel",
               "Readiness repair line": "AllSetPartyPanel", "Party panel, your header's hover": "AllSetPartyPanel",
               "Changelog window": "AllSetChangelog", "Changelog window, scrolled": "AllSetChangelog",
               "Changelog window, summary": "AllSetChangelog", "Changelog window, every change": "AllSetChangelog",
               "Party panel": "AllSetPartyPanel"}
    shut_ = [(x.name, shots[x.shot - 1]) for x in screens_ if x.shot and (x.group or x.name) in window_
             and window_[x.group or x.name] not in shots[x.shot - 1].split(",")]
    ok(len(shots) == len(steps_shot) == g.AllSetTests.shots and len(shots) >= 60 and not shut_
       and all(x.seen for x in screens_ if x.shot) and not any(x.name == "Chat" for x in screens_),
       "/allset-tests: a screenshot of each screen, taken while its window is open (%d) %r %r"
       % (len(shots), shut_, [x.name for x in screens_ if x.shot and not x.seen]))
    # A later run keeps the screens an earlier run of the same version took and it lacks (Holger, 8 Dec 2026: a run
    # alone replaced the group run's badges, whose screenshot files stayed unmatched)
    w.clients[LEAD].execute("""
        local prev, v = AllSetTests, AllSetTests.header.allset
        local kept = LOAD_TESTS().EarlierScreens(prev, { header = { allset = v }, screens = {} })
        local n, withShot, pieces = 0, 0, 0
        for _, s in ipairs(prev.screens) do if s.shot and s.at and s.rect then withShot = withShot + 1 end end
        for _, s in ipairs(kept[1] and kept[1].screens or {}) do n = n + 1 if s.pieces then pieces = pieces + 1 end end
        EARLIER_TEST = { runs = #kept, n = n, withShot = withShot, pieces = pieces,
                         sameHeader = kept[1] and kept[1].header.allset == v,
                         other = #LOAD_TESTS().EarlierScreens(prev, { header = { allset = "9999-alpha" }, screens = {} }),
                         full = #LOAD_TESTS().EarlierScreens(prev, { header = { allset = v }, screens = prev.screens }) }
    """)
    e = g.EARLIER_TEST
    ok(e.runs == 1 and e.n == e.withShot and e.n > 0 and e.pieces == 0 and e.sameHeader,
       "/allset-tests: a run that took no screens keeps the earlier run's, every hover and click too, with its header "
       "and without pieces %r" % [e.runs, e.n, e.withShot, e.pieces, e.sameHeader])
    ok(e.other == 0, "/allset-tests: screens of another version's run are not kept")
    # Every screen, hover and click as a screenshot (Holger, 8 Dec 2026: "selftest only makes the screenshots - all of
    # them"): each listed screen taken in a party, one screenshot per kind of place and state, a click before and after
    TESTS_ = g.LOAD_TESTS()
    listed_ = [x.name for x in TESTS_.SCREENS.values()]
    taken_ = {x.name for x in screens_ if x.shot}
    ok(set(listed_) <= taken_ and "Pass Screens: %d of the %d on the list taken" % (len(listed_), len(listed_)) in lines
       and not any(l.startswith("Skipped Screens not taken") for l in lines),
       "/allset-tests: in a party every screen on the list gets a screenshot %r" % sorted(set(listed_) - taken_))
    hovers_ = [x for x in screens_ if x.phase is None and x.kind is not None]
    tip_ = g.PR.ScreenRect(g.GameTooltip)

    def inside_(a, b):
        return a and b and a[1] >= b[1] and a[2] >= b[2] and a[3] <= b[3] and a[4] <= b[4]
    ok(len(hovers_) >= 40 and all({"GameTooltip", "AllSetTooltip"} & set(shots[x.shot - 1].split(",")) for x in hovers_)
       and all(x.place and inside_(x.place, x.rect) for x in hovers_)
       and all(x.pieces and list(x.pieces.values())[0].startswith("Frame|") for x in hovers_)
       and any(p.startswith("FontString|") for x in hovers_ for p in x.pieces.values())
       and not any(x.kind.startswith(("Ready", "Kind of", "Technically")) for x in hovers_),
       "/allset-tests: each hover's screenshot taken with its tooltip up, its place's box inside the screen's, the "
       "tooltip's pieces saved %r" % [(x.name, x.kind) for x in hovers_ if not {"GameTooltip", "AllSetTooltip"} & set(shots[x.shot - 1].split(","))][:5])
    keys_ = [(x.group, x.kind, x.state) for x in hovers_]
    ok(len(keys_) == len(set(keys_)),
       "/allset-tests: one hover screenshot per kind of place and state %r"
       % sorted(k for k in set(keys_) if keys_.count(k) > 1))
    slots_ = [x.state for x in hovers_ if x.kind == "Equipment slot" and x.group == "Party panel"]
    bagslots_ = [x for x in hovers_ if x.kind == "Bag slot #"]
    ok(1 <= len(slots_) < 19 and len(slots_) == len(set(slots_)) and len(bagslots_) == 1
       and any(x.kind == "Talent #" for x in hovers_),
       "/allset-tests: the paper doll's slots one kind, a screenshot for each state (%r), one bag slot, one talent"
       % slots_)
    clicks_ = [x for x in screens_ if x.phase]
    pairs_ = {}
    for x in clicks_:
        pairs_.setdefault((x.group, x.kind, x.state), []).append((x.phase, x.shot))
    ok(len(pairs_) >= 4 and all([p for p, _ in v] == ["before", "after"] and v[1][1] == v[0][1] + 1 for v in pairs_.values())
       and all(x.place for x in clicks_)
       and any("AllSetBagWindow" in shots[x.shot - 1] for x in clicks_ if x.phase == "after")
       and not any("AllSetBagWindow" in shots[x.shot - 1] for x in clicks_ if x.phase == "before"),
       "/allset-tests: each kind of click a screenshot before and one right after (a Bags row's opens the bag window), "
       "its place's box saved %r" % sorted(pairs_))
    said_ = [l for l in lines if l.startswith("Skipped States no screenshot met: whose panel, ")]
    ok(len(said_) == 1 and "not known yet" in said_[0]
       and not any(w_ in said_[0] for w_ in ("no AllSet", "has AllSet", "offline", "yours")),
       "/allset-tests: its last lines name the states no screenshot met, not those of the party panel's columns %r" % said_)
    # what it costs a tester (Holger, 8 Dec 2026: 2 to 3 min, about 1 MB saved); AllSet's own budgets don't move
    t_ = list(g.SHOT_TIMES.values())
    size_ = len(ns["saved_variables_text"]({"AllSetTests": ns["lua_plain"](g.AllSetTests, 12)}))
    # 185 s since 9 Dec 2026: the party panel's short words got a hover (one kind, "Short words"), its screenshot took
    # the run from 178 to 180 s. 190 s and 1.6 MB since the party panel rework (9 Dec 2026): its pointed quest is a
    # step and a screenshot of its own, and the Not on list and its words add to every party panel screenshot's run
    # 195 s and 1.75 MB since the quest filter (10 Dec 2026): its step's screenshot of the menu, and the click and hover
    # sweeps' shots of the funnel and the menu's ticks (186 s and 1533 KB before)
    # 200 s since the quest panel (11 Dec 2026): its step's two screenshots, your quest and another's, and its click
    # sweep's (197 s and 1712 KB with them)
    # 206 s and 1.9 MB since the folding categories (13 Dec 2026): the fold step's three screenshots (the folded panel,
    # a lamp's hover, a quest number's) and their pieces, and the Basics line on every party panel screenshot
    # 2.2 MB since the lamp bars (15 Dec 2026, calm-party-rows): every bar draws a lamp's edge, light and shade as
    # textures of its own, four more pieces a bar on every screenshot of the test client (2102 KB with them; in the
    # game the bar lost its backdrop's nine pieces, so fewer there), and Framerate, Network, Unspent talent points and
    # Spells to learn are bars now
    # 216 s and 3.1 MB since the single-player features (20 Dec 2026): an offline player's column draws its skeleton
    # (each cell, Others and the quests a dotted outline, each slot dashed: about 400 pieces on every party panel
    # screenshot, 66 KB a screenshot before, 90 after; the outlines are 4 repeated textures each, not one a dot); the
    # header's focus click adds its before and after, and the steps for the focus, an offline player and the special
    # bags four screenshots (175 screenshots before, 184 after; 213 s and 3005 KB)
    # 219 s and 3.1 MB since the dungeon panel (20 Dec 2026): its step's five screenshots (the window, a dungeon tile's
    # and a player tile's hover, a tile's click before and after), 189 in all; the window is about 300 pieces a shot
    # 227 s and 3.2 MB since the AllSet window's Dungeons tab (20 Dec 2026): the dungeon panel's player tiles and their
    # hover went, the tabs' hover (one kind), a lamp's, a band's click before and after, and the folded band's step came:
    # 195 screenshots
    # 234 s and 3.2 MB since the new readiness math (22 Dec 2026): AddOns can be orange, Spells to learn grey with new
    # ones, so the hovers met have more colours, one screenshot each: 202 screenshots
    # 245 s since the Dungeons tab's View menu (22 Dec 2026): its step's screenshot of the menu, and the View button's
    # hover and click in the sweeps: 206 screenshots at 240 s
    # 3.4 MB since the focus went (23 Dec 2026): Dax without AllSet draws the skeleton too, a second one on every party
    # panel screenshot (200 screenshots, 232 s and 3348 KB; the focus' own went)
    # 3.7 MB since the Dungeons tab's side panel (23 Dec 2026): the chosen dungeon's chart, players, bosses and quests are
    # on every screenshot of the tab, and its steps for a boss and a quest open came, the tile's hovers went (204
    # screenshots, 238 s and 3609 KB)
    # 258 s since the self test selects every dungeon (23 Dec 2026, Holger: the tests find out how it looks in the game,
    # not he): 36 side panels checked, about half a second each, no screenshots
    # 3.8 MB since the test client draws the window templates' own art (23 Dec 2026): the border, the ground and the
    # buttons of every window are on its screenshots as they are in the game (3703 KB)
    # 4 MB since the quest sections fold (23 Dec 2026): their step's two screenshots, the four sections folded and a count's
    # hover, and three more arrows on every party panel screenshot (208 screenshots, 263 s and 3958 KB)
    # 269 s since the quest steps run with the quest filters off (23 Dec 2026): the party's quests are drawn and fly in for
    # the pointed quest, the quest panel and the folded sections, three screenshots wait about a second longer (208
    # screenshots, 266 s and 3959 KB); the run's own limit went from 300 to 330 s with it
    # 170 s since the old details panel's steps went (25 Dec 2026): 101 screenshots, 150 s and 3420 KB (every player's
    # own panel was swept and photographed before; the Details tab shows them all at once)
    ok(t_[-1] - t_[0] < 170 and size_ < 4000000,
       "/allset-tests: a party run's %d screenshots take %d s, its saved run %d KB" % (len(t_), t_[-1] - t_[0], size_ // 1000))
    ok(e.full == 0, "/allset-tests: a screen the new run took is not taken from the earlier run")
    # the gallery cards' screens (Holger, 8 Dec 2026): the group frames with every badge, the party panel with its header's
    # and the folded Quests' tooltips up, each cut to the window and its tooltip together
    by_name = {x.name: x for x in screens_}
    HOVERS_ = ("Party panel, your header's hover", "Party panel, the folded Quests' hover")
    tips_ = [by_name.get(n) for n in HOVERS_]
    panel_ = by_name.get("Party panel")
    ok(by_name.get("Group frames") is not None and by_name["Group frames"].rect,
       "/allset-tests: a screenshot of the group frames with their badges, with its place %r" % list(by_name))
    ok(panel_ is not None and all(t is not None and t.rect and t.place and inside_(t.place, t.rect)
                                  and t.rect[1] <= panel_.rect[1] and t.rect[3] >= panel_.rect[3] for t in tips_),
       "/allset-tests: a screenshot of the party panel with your header's and the folded Quests' tooltip up, each cut to "
       "the panel and its tooltip %r" % [(n, t and t.rect and list(t.rect.values())) for n, t in zip(HOVERS_, tips_)])
    # Player names (Holger, 8 Dec 2026: no player name readable on a gallery card): each screen saves where every
    # member's name is drawn, and the game's names over players are off for the run and put back after
    roster_ = [m.name for m in g.ROSTER.values()]
    def names_of(screen):
        return list(screen.names.values()) if screen.names else []
    gf_ = by_name.get("Group frames")
    gf_names = names_of(gf_) if gf_ else []
    ok(gf_ and sorted({next(r for r in roster_ if r.startswith(n.who)) for n in gf_names}) == sorted(roster_) and all(n.kind in ("whole", "short", "first") for n in gf_names),
       "/allset-tests: the Group frames screen saves the place of every member's name on every group frame %r"
       % [(n.who, n.kind) for n in gf_names])
    pp_names = names_of(by_name["Party panel"])
    ok(sorted({n.who for n in pp_names}) == sorted(roster_),
       "/allset-tests: the party panel's screen saves the place of every name its headers draw %r" % [n.who for n in pp_names])
    cv_ = dict(g.CVARS.items())
    ok(cv_["UnitNameFriendlyPlayerName"] == "1" and cv_["nameplateShowEnemies"] == "1" and cv_["UnitNamePlayerPVPTitle"] == "0"
       and g.AllSetTests.namesBefore is None
       and any(l.startswith("Pass Names over players: off for the screenshots, 7 settings put back") for l in lines),
       "/allset-tests: the names over players are put back as they were after the run %r"
       % [l for l in lines if "Names over" in l])
    w.clients[LEAD].execute("""
        NAMES_TEST = {}
        local T = LOAD_TESTS()
        T.HideWorldNames()
        NAMES_TEST.hidden = CVARS.UnitNameFriendlyPlayerName == "0" and CVARS.nameplateShowEnemies == "0"
        NAMES_TEST.saved = AllSetTests.namesBefore and AllSetTests.namesBefore.UnitNameFriendlyPlayerName == "1"
        T.namesWaiter:RegisterEvent("ADDON_LOADED")   -- a /reload in the middle of a run: loaded again
        FIRE("ADDON_LOADED", "AllSet-Tests")
        NAMES_TEST.reload = CVARS.UnitNameFriendlyPlayerName == "1" and AllSetTests.namesBefore == nil
        COMBAT = true
        NAMES_TEST.fight = T.HideWorldNames() == nil and CVARS.UnitNameFriendlyPlayerName == "1"
        COMBAT = false
        T.HideWorldNames()
        COMBAT = true
        local back, left = T.RestoreWorldNames()
        NAMES_TEST.waits = left == 2 and CVARS.nameplateShowEnemies == "0" and CVARS.UnitNameOwn == "1"
        COMBAT = false
        FIRE("PLAYER_REGEN_ENABLED")
        NAMES_TEST.after = CVARS.nameplateShowEnemies == "1" and AllSetTests.namesBefore == nil
    """)
    nt = g.NAMES_TEST
    ok(nt.hidden and nt.saved and nt.reload,
       "/allset-tests: the names' settings are saved before they go off, and a /reload in the middle of a run puts them back")
    ok(nt.fight and nt.waits and nt.after,
       "/allset-tests: in a fight the names stay on; the nameplate settings the game refuses in a fight are put back "
       "when it ends")
    # A last name is covered too (291's cards, 12 Dec 2026): on Forever UnitName gives the last name as its second
    # value, so game.name is "Thorlas-Verringtan" while the windows draw "Thorlas Verringtan"; the place saved must be
    # the whole drawn name, never the first name alone (the card's stripe left "Verringtan" readable)
    wsn = World([dict(name="Thorlas Verringtan", cls="PALADIN", addon=True, splitName=True, role="TANK", record=True),
                 dict(name="Borin Stonehand", cls="WARRIOR", addon=True, splitName=True, record=True)])
    wsn.slash("Thorlas Verringtan", ""); wsn.run(3.5)
    wsn.open("Thorlas Verringtan", "Borin Stonehand")
    wsn.clients["Thorlas Verringtan"].execute("""
        local T = LOAD_TESTS()
        local function Walk(f, onFrame, onRegion)
            if not f then return end
            onFrame(f)
            for _, r in ipairs({ f:GetRegions() }) do onRegion(r) end
            for _, c in ipairs({ f:GetChildren() }) do Walk(c, onFrame, onRegion) end
        end
        SPLIT_NAMES = { roster = {}, found = {}, unplaced = 0 }
        for _, p in ipairs(T.RosterNames()) do SPLIT_NAMES.roster[#SPLIT_NAMES.roster + 1] = p.name .. "|" .. table.concat(p.forms, "/") end
        local found, unplaced = T.ScreenNames({ AllSetPartyPanel }, Walk)
        for _, n in ipairs(found) do SPLIT_NAMES.found[#SPLIT_NAMES.found + 1] = n.who .. "|" .. n.kind end
        SPLIT_NAMES.unplaced = #unplaced
    """)
    sn = wsn.g("Thorlas Verringtan").SPLIT_NAMES
    sn_found = list(sn.found.values())
    ok(sorted(sn.roster.values()) == ["Borin Stonehand|Borin Stonehand/Borin-Stonehand/Borin",
                                      "Thorlas Verringtan|Thorlas Verringtan/Thorlas-Verringtan/Thorlas"]
       and sn_found and all(f.split("|")[0] in ("Thorlas Verringtan", "Borin Stonehand") and f.endswith("|whole")
                            for f in sn_found)
       and "Borin Stonehand|whole" in sn_found and sn.unplaced == 0,
       "/allset-tests: a name the game splits into first and last is placed whole, as the panel draws it %r %r"
       % (list(sn.roster.values()), sn_found))
    # A name the window breaks over lines (Header.lua, after the hyphen of a long name: "Maelwyn Silverbrook-" over
    # "Featherstone") is placed whole; it was unplaced, and the 315 deploy's party cards weren't made (16 Dec 2026)
    wml = World([dict(name="Thorlas Verringtan", cls="PALADIN", addon=True, role="TANK", record=True),
                 dict(name="Maelwyn Silverbrook-Featherstone", cls="PRIEST", addon=True, record=True)])
    wml.slash("Thorlas Verringtan", ""); wml.run(3.5)
    wml.clients["Thorlas Verringtan"].execute("""
        local T = LOAD_TESTS()
        local f = CreateFrame("Frame", nil, UIParent)
        f:SetPoint("CENTER"); f:SetSize(200, 100); f:Show()
        local a = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        a:SetPoint("TOPLEFT"); a:SetWidth(90); a:SetText("Maelwyn Silverbrook-\\nFeatherstone")
        local b = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        b:SetPoint("BOTTOMLEFT"); b:SetWidth(90); b:SetText("Thorlas\\nVerringtan")
        -- the same name wrapped by the game alone, in a narrow column (24 Dec 2026, the 380 deploy's party cards)
        local w = CreateFrame("Frame", nil, UIParent)
        w:SetPoint("CENTER"); w:SetSize(200, 100); w:Show()
        local c = w:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        c:SetPoint("TOPLEFT"); c:SetWidth(170); c:SetJustifyH("CENTER"); c:SetText("Maelwyn Silverbrook-Featherstone")
        local function Walk(fr, onFrame, onRegion) onFrame(fr); for _, r in ipairs({ fr:GetRegions() }) do onRegion(r) end end
        local found, unplaced = T.ScreenNames({ f }, Walk)
        BROKEN_NAMES = { found = {}, unplaced = #unplaced }
        for _, n in ipairs(found) do BROKEN_NAMES.found[#BROKEN_NAMES.found + 1] = n.who .. "|" .. n.kind end
        local wrapped, off = T.ScreenNames({ w }, Walk)
        local r, k = AllSet.Places.ScreenRect(c), UIParent:GetEffectiveScale()
        WRAPPED_NAME = { n = #wrapped, off = #off, lines = c:GetStringHeight() / select(2, c:GetFont()),
                         kind = wrapped[1] and wrapped[1].kind, place = table.concat(wrapped[1] and wrapped[1].rect or {}, ","),
                         text = table.concat({ r[1] / k, r[2] / k, r[3] / k, r[4] / k }, ",") }
    """)
    bn = wml.g("Thorlas Verringtan").BROKEN_NAMES
    ok(bn.unplaced == 0 and sorted(bn.found.values()) == ["Maelwyn Silverbrook-Featherstone|whole",
                                                          "Thorlas Verringtan|whole"],
       "/allset-tests: a name the window breaks over lines is placed whole %r %r" % (list(bn.found.values()), bn.unplaced))
    wn = wml.g("Thorlas Verringtan").WRAPPED_NAME
    ok(wn.n == 1 and wn.off == 0 and wn.kind == "whole" and wn.lines > 1.7
       and all(abs(float(a) - float(b)) < 0.1 for a, b in zip(wn.place.split(","), wn.text.split(","))),
       "/allset-tests: a name the game wraps in its narrow column is placed over every line of it, not only the first "
       "%r" % dict(wn))
    times_ = list(g.SHOT_TIMES.values())
    ok(len(times_) >= len(shots) and all(b - a >= 1.1 for a, b in zip(times_, times_[1:])),
       "/allset-tests: two screenshots at least 1.1 s apart, the game names them by the second %r" % times_)
    ok(any(l == "Pass Screenshots: %d, each taken with its window open" % len(shots) for l in lines),
       "/allset-tests: says how many screenshots it took %r" % [l for l in lines if "Screenshots" in l])
    sync_ = list(g.AllSetTests.sync.values()) if g.AllSetTests and g.AllSetTests.sync else []
    ok(sync_ and sync_[0].startswith("Summary/Values = ") and any(l.startswith("Problems/Open asks = ") for l in sync_)
       and "Sync:" in lines and lines[lines.index("Sync:") + 1:lines.index("Sync:") + 1 + len(sync_)] == sync_,
       "/allset-tests: the run saves the sync report (SyncReport.lua) and its text carries it, to copy %r" % sync_[:2])
    char_ = list(g.AllSetTests.character.values()) if g.AllSetTests and g.AllSetTests.character else []
    ok(char_ and char_[0].startswith("Character/") and any("/game.level = " in l for l in char_)
       and any("/equipment = {fp=" in l for l in char_)
       and lines[-len(char_) - 1] == "Character fingerprint:" and lines[-len(char_):] == char_,
       "/allset-tests: the run saves the character fingerprint (CharacterFingerprint.lua) and its text ends with it %r"
       % char_[:1])
    # The run as the game would save it, read back by scripts/selftest_report.py: the same run, nothing differs from the
    # fake client's own (written to tests/visual/out/selftest.json for that script)
    import importlib.util, tempfile
    fake_run = ns["lua_plain"](g.AllSetTests, 12)
    os.makedirs(OUT, exist_ok=True)
    with open(os.path.join(OUT, "selftest.json"), "w") as f:
        json.dump(fake_run, f)
    spec = importlib.util.spec_from_file_location("selftest_report", os.path.join(os.path.dirname(HERE), "scripts",
                                                                                   "selftest_report.py"))
    sr = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(sr)
    with tempfile.TemporaryDirectory() as tmp:
        sv = os.path.join(tmp, "WTF", "Account", "ACC", "SavedVariables")
        os.makedirs(sv)
        with open(os.path.join(sv, "AllSet-Tests.lua"), "w") as f:
            f.write(ns["saved_variables_text"]({"AllSetDB": {"format": 1}, "AllSetTests": fake_run}))
        back = sr.read_saved(sr.find_saved(tmp))["AllSetTests"]
        ok(sr.text(back) == "\n".join(lines),
           "selftest_report.py: reads the run from the game's saved variables, the same text as the results window")
        d = sr.compare(back, fake_run)
        ok(d == {"probes": [], "only_game": [], "screens": []},
           "selftest_report.py: the fake run against itself differs in nothing %r" % d)
        import contextlib, io
        with contextlib.redirect_stdout(io.StringIO()):
            rc = sr.main([tmp, "--out", os.path.join(tmp, "rep"), "--fake", os.path.join(OUT, "selftest.json")])
        page = open(os.path.join(tmp, "rep", "report.html")).read() if rc == 0 else ""
        ok(rc == 0 and "AllSet self test: %d passed, 0 failed" % counts(lines)[0] in page and "<svg" in page
           and page.count("<h3>") == len(back["screens"]),
           "selftest_report.py: writes a report with the counts and each screen drawn")
        meas = open(os.path.join(tmp, "rep", "measurements.txt")).read() if rc == 0 else ""
        ok("== Party panel\n" in meas and "left edges shared: " in meas and "rows at left " in meas
           and "== Party panel hover Bags " in meas,
           "selftest_report.py: measures each screen's grid and rhythm from the fake run's saved boxes %r" % meas[:300])
    st = g.AllSetTests
    det = next((s for s in st.screens.values() if s.name == "Party panel"), None)
    ok(det is not None and det.rect is not None and len(list(det.pieces.values())) > 50
       and any(p.startswith("FontString|") for p in det.pieces.values()),
       "/allset-tests: the saved run holds the party panel's place and every piece drawn on it")
    ok(any(l.startswith("Times: ") and "Party panel" in l for l in lines), "/allset-tests: each step's time is in the text")
    ok(any(l.startswith("AllSet ") and "client" in l for l in lines[1:3]) and any("UI scale" in l for l in lines[1:3]),
       "/allset-tests: the text starts with what it ran on %r" % lines[1:3])
    win.Hide(win)
    ok(win.box.GetText(win.box) == "", "/allset-tests: its window is empty again once closed")
    ok(len(list(g.GAME_WINDOW_CALLS.values())) == 0,
       "/allset-tests: never opens or closes the game's windows itself (that taints them) %r"
       % list(g.GAME_WINDOW_CALLS.values()))
    ok(g.PR.CharacterButton() is None and not any("character sheet" in l for l in lines),
       "/allset-tests: no character sheet button by default, none checked")
    ok(any(l.startswith("Pass ") and "AllSet's side tab below the last of 6 side tabs" in l for l in lines),
       "/allset-tests: finds Forever's six side tabs (Frames, not Buttons) and AllSet's tab below them %r"
       % [l for l in lines if "side tab" in l])
    lines0 = lines
    lines_times_ = list(g.AllSetTests.times.values())
    ok(any(l.startswith("Pass ") and "Badges: on 5 group frames, each inside its frame below the role icon, no mouse" in l for l in lines),
       "/allset-tests: a badge on each of the 5 group frames, below the role icon, no mouse %r"
       % [l for l in lines if "Badges" in l])
    ok(any(l.startswith("Pass ") and "Weapon skills: the game says you know 2 of your class's 7 weapons" in l for l in lines),
       "/allset-tests: reads your weapon skills %r" % [l for l in lines if "Weapon" in l])
    ok(any(l.startswith("Pass ") and "AllSet's side tab as big as the game's (55 x 55)" in l for l in lines),
       "/allset-tests: AllSet's side tab as big as Forever's %r" % [l for l in lines if "side tab" in l])
    # every bar read (the AddOns Required "0/4", the Weapon skills "2/7" and the Others count were passed unread until
    # 6 Dec 2026), in every column
    bars_ = [int(n) for l in lines for n in re.findall(r"^Pass Party panel: (\d+) bars, each as full as its number says", l)]
    ok(bars_ and bars_[0] >= 30 and "Pass Party panel: every bar in its grade's colour" in lines,
       "/allset-tests: every bar of the party panel read and in its colour %r" % [l for l in lines if "bar" in l])
    figures_ = [l for l in lines if "3D character:" in l]
    ok(figures_ == ["Pass 3D character: 3 in the columns, on screen through 4 redraws, never hidden"],
       "/allset-tests: the 3D figures watched through 4 redraws it makes itself %r" % figures_)
    ok(any(l.startswith("Pass ") and "Party panel: no text cut short" in l for l in lines),
       "/allset-tests: asks the game whether a text was cut short")
    mouse = [l for l in lines if re.search("takes? the mouse", l)]
    ok(any(l.startswith("Pass Party panel:") and re.search(r"(\d+) places? that takes? the mouse, each reached; (\d+) tooltips?, (\d+) lit under the pointer, (\d+) clicks?", l)
           and int(re.search(r"(\d+) tooltips", l).group(1)) >= 20 and int(re.search(r"(\d+) clicks", l).group(1)) >= 4
           and int(re.search(r"(\d+) lit", l).group(1)) >= 2
           for l in mouse),
       "/allset-tests: hovers every place of the party panel that takes the mouse, sees what a click acts on light up, "
       "and runs its clicks %r" % mouse)
    ok(all(l.startswith("Pass ") for l in mouse) and len(mouse) >= 6,
       "/allset-tests: every window's hovers and clicks pass (minimap button, side tab, party panel, bags, "
       "talents, changelog) %r"
       % mouse)
    ok(any(l.startswith("Pass Taint and blocked actions: none of AllSet's or AllSet-Tests' during the run") for l in lines),
       "/allset-tests: no blocked action during the run")
    ok(any(l.startswith("Pass Probe, the sender name of your own whisper:") for l in lines)
       and any(l.startswith("Pass Probe, slots with durability:") for l in lines),
       "/allset-tests: probes the game %r" % [l for l in lines if "Probe" in l])
    ok(any(re.match(r"Pass Framerate and network: last read \d+ fps and \d+ ms; background cap ", l) for l in lines),
       "/allset-tests: reads the framerate and network, each value on its own %r" % [l for l in lines if "Framerate" in l])
    # the gallery hovers say they ran (210-alpha self test, 8 Dec 2026: their steps took screenshots and said nothing)
    ok("Pass Party panel, your header's hover: its Hearthstone, Experience and Mail" in lines
       and any(l.startswith("Pass Party panel, the folded Quests' hover: ") for l in lines),
       "/allset-tests: a Pass line for each gallery hover %r" % [l for l in lines if "hover" in l])
    c.execute("SHOT_FAILS = 1")
    out = selftest()
    ok(any(l.startswith("Fail Screenshots: 1 of ") and l.endswith(" not taken") for l in out),
       "/allset-tests: a screenshot the game didn't take is a Fail %r" % [l for l in out if "Screenshots" in l])
    tab = g.PR.CharacterTab()
    tab.Hide(tab)
    lines = selftest()
    tab.Show(tab)
    ok(any(l.startswith("Fail ") and "AllSet's side tab not shown (6 side tabs found)" in l for l in lines)
       and counts(lines)[1] == 1,
       "/allset-tests: a missing side tab is a failure %s" % fails(lines))
    # A stage header whose click does nothing: the self test says so (the stage steps, 6 Dec 2026)
    c.execute("""
        local box = AllSetChangelog.ScrollBox
        KEPT_CLICKS = {}
        local function Mute(fr) if fr.allsetCount then KEPT_CLICKS[fr] = fr.sc.OnClick; fr.sc.OnClick = function() end end end
        for _, fr in ipairs(box.active) do Mute(fr) end
        for _, list in pairs(box.pool) do for _, fr in ipairs(list) do Mute(fr) end end""")
    lines = selftest()
    c.execute("for fr, fn in pairs(KEPT_CLICKS) do fr.sc.OnClick = fn end KEPT_CLICKS = nil")
    ok("Fail Changelog stages: a click on an open stage's header didn't close it" in lines and counts(lines)[1] == 1,
       "/allset-tests: a stage header that doesn't close its stage is a failure %s" % fails(lines))
    add("selftest-results", "Self test results window: a run with one Fail, the whole run selected to copy",
        dump(w, LEAD, g.AllSetSelfTestWindow))
    sw_ = g.AllSetSelfTestWindow
    ok(not sw_.scrolls and not sw_.list.ScrollBar.IsShown(sw_.list.ScrollBar),
       "self test window: one Fail, no scroll bar on the list")
    # 60 Fails (Holger, 15 Dec 2026: 50 Fails made the window taller than the screen, its copy box out of reach): the
    # window fits the screen, the list scrolls, the copy box and its hint on the screen with the whole run in it
    c.execute("""
        local saved = { counts = { pass = 1, fail = 60, skip = 0 }, header = {}, results = {} }
        for i = 1, 60 do
            saved.results[i] = { status = "fail", text = "Fail number " .. i .. ": a long line that wraps over the "
                .. "width of the results window so each one takes two lines in it" }
        end
        LOAD_TESTS().ShowSelfTestResults(saved)""")
    sh_, uh_ = sw_.GetHeight(sw_), g.UIParent.GetHeight(g.UIParent)
    rects_ = c.eval("function() local f = AllSetSelfTestWindow; local R = AllSet.Places.ScreenRect; "
                    "return R(f.scroll), R(f.hint), R(f) end")()
    box_r, hint_r, win_r = (list(r.values()) if r else None for r in rects_)
    ok(sh_ <= uh_ - 40 + 0.5 and sw_.scrolls and sw_.list.ScrollBar.IsShown(sw_.list.ScrollBar)
       and box_r and hint_r and win_r and all(r[1] >= 0 and r[3] <= uh_ for r in (box_r, hint_r, win_r))
       and "Fail number 60:" in sw_.box.GetText(sw_.box),
       "self test window: 60 Fails fit the screen (%.0f of %.0f high), the list scrolls, the copy box %r on screen "
       "with the whole run" % (sh_, uh_, box_r))
    sw_.Hide(sw_)
    # The 32 px tab of 0.96-alpha and before, smaller than Forever's (Holger's screenshot, 4 Dec 2026), fails
    c.execute("AllSetCharacterTab:SetSize(32, 32)")
    lines = selftest()
    open_character()
    c.execute("AllSetCharacterTab:SetSize(55, 55)")
    ok(any(l.startswith("Fail ") and "AllSet's side tab 32 x 32, the game's 55 x 55" in l for l in lines),
       "/allset-tests: a side tab smaller than Forever's is a failure %s" % fails(lines))
    ok(any(l.startswith("Pass ") and "AllSet's side tab lit keeps its icon visible" in l for l in lines0),
       "/allset-tests: AllSet's side tab lit keeps its icon visible %r" % [l for l in lines0 if "lit" in l])
    # The lit look of 0.97-alpha and before: CheckButtonHilight as a plain checked texture, a black square with a yellow
    # edge over the icon while the panel was open (Holger's screenshot, 4 Dec 2026), fails
    c.execute("AllSetCharacterTab:SetCheckedTexture('Interface\\\\Buttons\\\\CheckButtonHilight');"
              "AllSetCharacterTab.checkedTex = AllSetCharacterTab:CreateTexture(nil, 'ARTWORK')")
    lines = selftest()
    open_character()
    c.execute("AllSetCharacterTab:SetCheckedTexture(nil)")
    ok(any(l.startswith("Fail ") and "AllSet's side tab lit covers its icon" in l for l in lines),
       "/allset-tests: a lit look laid over the icon is a failure %s" % fails(lines))
    c.execute("AllSetCharacterTab:ClearAllPoints(); AllSetCharacterTab:SetPoint('TOPLEFT', CharacterFrame.ModeTabs.Tabs[5], "
              "'TOPLEFT', 0, 0)")
    lines = selftest()
    open_character()
    ok(any(l.startswith("Fail ") and "AllSet's side tab not below the last of 6 side tabs" in l for l in lines),
       "/allset-tests: AllSet's tab over a side tab is a failure %s" % fails(lines))
    # The character window closed: it asks the player to open it (a line in chat between the start and the done line) and
    # waits; opened, it looks at it
    g.CharacterFrame.Hide(g.CharacterFrame)
    n = len(g.PRINTS)
    g.LOAD_TESTS().selfTest = None
    w.selftest(LEAD)
    w.run(8)           # the add-on menu hover's screenshot comes first (12 Dec 2026)
    asked = plain_chat(list(g.PRINTS.values())[n:])
    asked = asked[asked.index("AllSet-Tests: open your character window (C)"):] if "AllSet-Tests: open your character window (C)" in asked else []
    open_character()
    w.run(300)
    out = list(g.LOAD_TESTS().SelfTestText(g.LOAD_TESTS().selfTest).split("\n"))
    done_ = plain_chat(list(g.PRINTS.values())[n:])
    ok(asked[:5] == ["AllSet-Tests: open your character window (C)", " ", "run:", "  checks ... AllSet's tab on it",
                     "  goes on ... without it in 20 s"]
       and "AllSet-Tests: self test done" in done_ and any(l.startswith("Pass ") and "AllSet's side tab" in l for l in out)
       and counts(out)[1] == 0 and len(list(g.GAME_WINDOW_CALLS.values())) == 0,
       "/allset-tests: asks you to open the character window, waits, then checks it %r" % out[:1])
    # Borin's bags change after a run fetched his bag list: the next run waits for the new list before it hovers his
    # column (223-alpha, Holger's self tests on 8 Dec 2026: it hovered with an hour-old list, "the bags add up to 23 / 42
    # free, the row says 7 / 42 free"), then his bags are put back
    gbo, borin = w.g("Borin Stonehand"), w.guid("Borin Stonehand")
    free0 = gbo.BAGS[0].free
    gbo.BAGS[0].free = free0 - 1; w.fire("Borin Stonehand", "BAG_UPDATE_DELAYED"); w.run(1)
    g.PR.SetHeard(borin, "bagList", gbo.PR.OwnRow("bagList").fp)        # his F message heard, the list not fetched
    was = g.PR.RowStatus(borin, "bagList")
    # his list takes 3 s to come (a busy group's message queue), longer than the run's gap between two screenshots
    c.execute("BAGS_AT_SWEEP = nil; local T = LOAD_TESTS(); T._MS = T.MouseSweep; T.MouseSweep = function(f, ...) "
              "if f == AllSetPartyPanel and not BAGS_AT_SWEEP then BAGS_AT_SWEEP = PR.RowStatus('%s', 'bagList') end "
              "return T._MS(f, ...) end; "
              "PR._OR = PR.OnRow; PR.OnRow = function(guid, item, ...) local a = { ... } "
              "if item == 'bagList' then C_Timer.After(3, function() PR._OR(guid, item, unpack(a)) end) "
              "else PR._OR(guid, item, ...) end end" % borin)
    out = selftest()
    c.execute("LOAD_TESTS().MouseSweep = LOAD_TESTS()._MS; PR.OnRow = PR._OR")
    ok(was == "pending" and g.BAGS_AT_SWEEP == "here" and not fails(out)
       and any(l.startswith("Pass Party panel lists: the food, bag and quest lists of 2 players here") for l in out),
       "/allset-tests: a player's newer bag list announced, the run waits for it before it hovers their column %r"
       % [was, g.BAGS_AT_SWEEP, fails(out)])
    # A list that never comes: a Skip that names it, not a Pass, and the run goes on
    gbo.BAGS[0].free = free0 - 2; w.fire("Borin Stonehand", "BAG_UPDATE_DELAYED"); w.run(1)
    g.PR.SetHeard(borin, "bagList", gbo.PR.OwnRow("bagList").fp)
    c.execute("PR.OnRow = function(guid, item, ...) if item ~= 'bagList' then PR._OR(guid, item, ...) end end")
    out = selftest()
    c.execute("PR.OnRow = PR._OR")
    ok("Skipped Party panel lists: not here after 5 s: Borin Stonehand's bagList" in out
       and any(l.startswith("Pass Party panel:") for l in out),
       "/allset-tests: a list that doesn't come is said, the run goes on %r" % [l for l in out if "lists" in l])
    gbo.BAGS[0].free = free0; w.fire("Borin Stonehand", "BAG_UPDATE_DELAYED"); w.run(3)
    # Saved settings (Holger's run of 376-alpha, 23 Dec 2026: the party panel's categories folded from an earlier
    # session, five steps failed): every setting that changes what a window shows set against the run, the run starts
    # from the first state, passes as it does without them, and puts every setting back
    hostile_ = ("partyFolded", "questSections", "questFilters", "dungeonFolded", "motion", "durabilityMin",
                "characterButton", "minimapHidden", "requiredAdded")
    c.execute("""
        KNOWN_SETTINGS = {}
        for _, k in ipairs({ "partyFolded", "questSections", "questFilters", "dungeonFolded", "motion", "durabilityMin",
                             "characterButton", "minimapHidden", "requiredAdded" }) do KNOWN_SETTINGS[k] = PR.Setting(k) end
        HOSTILE = { partyFolded = { basics = true, consumables = true, quests = true, equipment = true },
                    questSections = { turnedIn = false, ready = true, open = true, noton = true },
                    questFilters = { classrace = true, profession = true, other = true, continent = true, zone = true,
                                     red = true, grey = true },
                    dungeonFolded = { ["10-19"] = true, ["20-29"] = true, ["30-39"] = true },
                    motion = false, durabilityMin = 99, characterButton = true, minimapHidden = true,
                    requiredAdded = { "SomeAddOn" } }
        SET_FAILED = {}
        for k, v in pairs(HOSTILE) do if not PR.SetSetting(k, v) then SET_FAILED[#SET_FAILED + 1] = k end end
    """)
    ok(len(g.SET_FAILED) == 0, "/allset-tests: every saved setting a window shows can be set for the run's test")
    c.execute("""
        local function Copy(v) if type(v) ~= "table" then return v end local o = {} for k, x in pairs(v) do o[k] = Copy(x) end return o end
        local function Same(a, b)
            if type(a) ~= "table" or type(b) ~= "table" then return a == b end
            for k, v in pairs(a) do if not Same(v, b[k]) then return false end end
            for k in pairs(b) do if a[k] == nil then return false end end
            return true
        end
        SETTING_KEYS = { "partyFolded", "questSections", "questFilters", "dungeonFolded", "motion", "durabilityMin",
                         "characterButton", "minimapHidden", "requiredAdded" }
        SETTING_BEFORE = {}
        for _, k in ipairs(SETTING_KEYS) do SETTING_BEFORE[k] = Copy(PR.Setting(k)) end
        function SettingsOff()
            local off = {}
            for _, k in ipairs(SETTING_KEYS) do if not Same(PR.Setting(k), SETTING_BEFORE[k]) then off[#off + 1] = k end end
            return table.concat(off, ",")
        end
    """)
    out_ = selftest()
    ok(counts(out_) and counts(out_)[1] == 0 and counts(out_)[0] >= c_[0] - 10,
       "/allset-tests: with every saved setting set against it the run passes as before %r" % [fails(out_) or counts(out_)])
    ok(g.SettingsOff() == "" and not g.AllSetTests["settingsBefore"],
       "/allset-tests: every saved setting put back after the run %r" % g.SettingsOff())
    # a /reload in the middle of a run: the settings were saved first, put back at the next load
    tests_ = g.LOAD_TESTS()
    tests_.SettingsToFirst()
    ok(g.SettingsOff() != "" and "partyFolded" in g.SettingsOff() and "motion" in g.SettingsOff(),
       "/allset-tests: a run starts from the first state of every saved setting %r" % g.SettingsOff())
    tests_.RestoreSettings()
    ok(g.SettingsOff() == "", "/allset-tests: settings a run left (a /reload in the middle) are put back at the next load")
    c.execute("for _, k in ipairs(SETTING_KEYS) do PR.SetSetting(k, KNOWN_SETTINGS[k]) end")
    land(w, LEAD)                      # the windows draw from what is saved again
    # Never opened: after 20 s it goes on without it, the window's checks Skipped, not passed
    g.CharacterFrame.Hide(g.CharacterFrame)
    out = selftest()
    ok(any(l == "Skipped Character window: not opened within 20 s" for l in out) and counts(out)[1] == 0
       and counts(out)[2] >= 1 and not any("side tab" in l for l in out),
       "/allset-tests: the character window not opened: Skipped, the rest goes on %r" % out[:1])
    g.CharacterFrame.Show(g.CharacterFrame)
    c.execute("SlashCmdList.ALLSETTESTS('screenshot')")
    c.execute("SlashCmdList.ALLSETTESTS('screenshot')")
    ok(plain_chat(list(g.PRINTS.values())[-4:]) == ["AllSet-Tests: self test still running", " ", "run:",
                                                    "  results ... a window opens at the end"], "/allset-tests: one at a time")
    w.run(300)
    g.COMBAT = True
    n_ = len(g.PRINTS)
    w.selftest(LEAD)
    ok(plain_chat(list(g.PRINTS.values())[n_:]) == ["AllSet-Tests: no self test in combat", " ", "run:", "  opens ... windows",
                                                    "  again ... after the fight"], "/allset-tests: none in combat")
    g.COMBAT = False
    # A fight starting during the run stops it, with what it found so far
    g.LOAD_TESTS().selfTest = None
    w.selftest(LEAD)
    w.run(1)
    n_ = len(g.PRINTS)
    g.FIRE("PLAYER_REGEN_DISABLED")
    w.run(300)
    out = list(g.LOAD_TESTS().SelfTestText(g.LOAD_TESTS().selfTest).split("\n")) if g.LOAD_TESTS().selfTest else []
    stop_ = [l for l in out if l.startswith("Fail Stopped at ")]
    step_ = stop_[0][len("Fail Stopped at "):].split(":")[0] if stop_ else "?"
    ok(stop_ and "a fight started" in stop_[0] and counts(out)[0] < 30,
       "/allset-tests: a fight during the run stops it, results so far kept %r" % fails(out))
    stopped_ = plain_chat(list(g.PRINTS.values())[n_:])
    ok(stopped_[:4] == ["AllSet-Tests: self test stopped", " ", "result:", stopped_[3] if len(stopped_) > 3 else "?"]
       and stopped_[4:6] == ["  at ... %s" % step_, "  why ... a fight started"]
       and stopped_[-1] == "  written ... at your next /reload" and len(stopped_) == 10,
       "/allset-tests: a fight's stop says so in chat, with the step (Holger, 9 and 12 Dec 2026) %r" % stopped_)
    g.AllSetSelfTestWindow.Hide(g.AllSetSelfTestWindow)
    # The game blocking something of AllSet's during the run (taint) is a Fail that names it; another add-on's isn't
    g.LOAD_TESTS().selfTest = None
    w.selftest(LEAD)
    w.run(1)
    g.FIRE("ADDON_ACTION_BLOCKED", "AllSet", "CompactUnitFrame:Show()")
    g.FIRE("ADDON_ACTION_FORBIDDEN", "OtherAddOn", "CastSpellByName()")
    w.run(300)
    out = list(g.LOAD_TESTS().SelfTestText(g.LOAD_TESTS().selfTest).split("\n"))
    ok(any(l == "Fail Taint and blocked actions: CompactUnitFrame:Show(), ADDON_ACTION_BLOCKED" for l in out),
       "/allset-tests: AllSet's blocked action is a Fail naming it %s" % fails(out))
    # A step that stops with a Lua error says which step
    c.execute("LOAD_TESTS()._MS = LOAD_TESTS().MouseSweep; LOAD_TESTS().MouseSweep = function() error('boom') end")
    out = selftest()
    c.execute("LOAD_TESTS().MouseSweep = LOAD_TESTS()._MS")
    ok(any(l.startswith("Fail Talent window: stopped, ") and "boom" in l for l in out),
       "/allset-tests: a step's error names the step %s" % fails(out))
    # The texture check runs where the game knows its atlases: in the fake client only when a test gives it C_Texture
    c.execute("C_Texture = { GetAtlasInfo = function(a) if a == 'common-sidetab' or a:find('FakeForever') or "
              "a:find('UI%-') then return {} end end }")
    out = selftest()
    c.execute("C_Texture = nil")
    ok(any(l.startswith("Pass Party panel:") and "textures, the game knows each" in l for l in out)
       or any(l.startswith("Fail ") and "textures the game doesn't know" in l for l in out),
       "/allset-tests: checks every texture against the game's atlases %r" % [l for l in out if "texture" in l])
    g.AllSetSelfTestWindow.Hide(g.AllSetSelfTestWindow)

    # Each Fail line of the screen checks, on a frame built to fail it (Tests.CheckScreen: the checks the self test runs
    # on every screen)
    c.execute("""
        local f = CreateFrame("Frame", nil, UIParent); f:SetSize(300, 200); f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 10, -10)
        local t1 = f:CreateFontString(nil, "OVERLAY"); t1:SetPoint("TOPLEFT", 0, 0); t1:SetWidth(100); t1:SetText("Speed -0.0")
        local t2 = f:CreateFontString(nil, "OVERLAY"); t2:SetPoint("TOPLEFT", 0, 0); t2:SetWidth(100); t2:SetText("Over it")
        t2.truncated = true
        local b = CreateFrame("StatusBar", nil, f); b:SetSize(100, 16); b:SetPoint("TOPLEFT", 0, -60)
        b:SetMinMaxValues(0, 10); b:SetValue(2); b.text = b:CreateFontString(nil, "OVERLAY"); b.text:SetText("8/10")
        b:SetStatusBarColor(1, 0, 0); b.wantColor = { 0, 1, 0 }
        -- an empty bar drawn as AllSet did until 10 Dec 2026: its layer 1 inside the rim, 12 high
        local e = CreateFrame("StatusBar", nil, f); e:SetSize(100, 16); e:SetPoint("TOPLEFT", 0, -120)
        e:SetMinMaxValues(0, 10); e:SetValue(0); e.text = e:CreateFontString(nil, "OVERLAY"); e.text:SetText("0 left")
        e.track = e:CreateTexture(nil, "BORDER"); e.track:SetPoint("TOPLEFT", e, "TOPLEFT", 1, -1)
        e.track:SetPoint("BOTTOMRIGHT", e, "BOTTOMRIGHT", -1, 1)
        -- a bar taller than every other
        local t = CreateFrame("StatusBar", nil, f); t:SetSize(100, 18); t:SetPoint("TOPLEFT", 0, -150)
        t:SetMinMaxValues(0, 10); t:SetValue(10); t.text = t:CreateFontString(nil, "OVERLAY"); t.text:SetText("10/10")
        local u = CreateFrame("StatusBar", nil, f); u:SetSize(100, 16); u:SetPoint("TOPLEFT", 0, -90)
        u:SetMinMaxValues(0, 10); u:SetValue(2); u.text = u:CreateFontString(nil, "OVERLAY"); u.text:SetText("about half")
        local s1 = CreateFrame("Frame", nil, f); s1:SetSize(30, 30); s1:SetPoint("TOPLEFT", 150, -20)
        local s2 = CreateFrame("Frame", nil, f); s2:SetSize(30, 30); s2:SetPoint("TOPLEFT", 160, -30)
        local off = CreateFrame("Frame", nil, UIParent); off:SetSize(50, 50); off:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -40, 0)
        BUILT_FAULTS, BUILT_OFF = f, off
    """)
    res = [(r.ok, r.text) for r in g.LOAD_TESTS().CheckScreen("Built", g.BUILT_FAULTS).values()]
    bad = [t for okk, t in res if not okk]
    ok(any("minus zero in \"Speed -0.0\"" in t for t in bad), "screen checks: a minus zero is a Fail %r" % bad)
    ok(any("cut short, \"Over it\"" in t for t in bad), "screen checks: a text cut short is a Fail %r" % bad)
    ok(any("\"8/10\" on a bar 20% full" in t for t in bad), "screen checks: a bar fuller or emptier than its number is a Fail")
    ok(any("\"about half\": a bar the self test can't read" in t for t in bad),
       "screen checks: a bar the rules can't read is a Fail, not a Pass %r" % bad)
    ok(any("\"8/10\" drawn 1.00 0.00 0.00, its grade 0.00 1.00 0.00" in t for t in bad),
       "screen checks: a bar not in its grade's colour is a Fail %r" % bad)
    ok(any("\"0 left\": its track 98.0 x 14.0, 1.0 in from the bar's left, 1.0 down from its top; the bar 100.0 x 16.0"
           in t for t in bad), "screen checks: an empty bar's layer inside its rim is a Fail (Holger, 10 Dec 2026) %r" % bad)
    ok(any("\"10/10\": a bar 18.0 high, every bar 16.0" in t for t in bad),
       "screen checks: a bar of another height is a Fail %r" % bad)
    # the shape rule alone: AllSet's empty bar (its layer the bar's own rect) passes, a fill short of the bar fails, a
    # light with a name in its middle passes, one 1 above and 3 below (the party panel's quest light before) fails
    T_ = g.LOAD_TESTS()
    tb_ = lambda *v: c.table_from(list(v))
    ok(T_.BarShapeFault("0 left", tb_(0, 0, 100, 14), 14, c.table_from([c.table_from(
           {"name": "track", "rect": tb_(0, 0, 100, 14), "whole": True})])) is None
       and T_.BarShapeFault("3 left", tb_(0, 0, 100, 14), 14, c.table_from([c.table_from(
           {"name": "fill", "rect": tb_(0, 1, 30, 13)})])) is not None
       and T_.LightFault(tb_(0, 0, 100, 14), tb_(0, 2, 100, 12)) is None
       and T_.LightFault(tb_(0, 0, 100, 14), tb_(0, 3, 100, 13)) is not None,
       "screen checks: BarShapeFault and LightFault on rects built by hand")
    ok(any("overlapping" in t and "\"Speed -0.0\" over \"Over it\"" in t and "two 30x30 frames" in t for t in bad),
       "screen checks: texts over texts and same-size frames over each other are a Fail %r" % bad)
    res = [(r.ok, r.text) for r in g.LOAD_TESTS().CheckScreen("Off", g.BUILT_OFF).values()]
    ok(("Off: not inside the screen" in [t for okk, t in res if not okk]), "screen checks: a window off the screen is a Fail")
    # A text scrolled out of a clipping list is not drawn there: it doesn't overlap what is over the list (251-alpha's run:
    # "AllSet Changelog" over a change scrolled under the title)
    c.execute("""
        local f = CreateFrame("Frame", nil, UIParent); f:SetSize(300, 200); f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 10, -300)
        local title = f:CreateFontString(nil, "OVERLAY"); title:SetPoint("TOPLEFT", 0, -4); title:SetWidth(100); title:SetText("Title")
        local list = CreateFrame("Frame", nil, f); list:SetSize(280, 120); list:SetPoint("TOPLEFT", 0, -40)
        list:SetClipsChildren(true)
        local row = CreateFrame("Frame", nil, list); row:SetSize(200, 40); row:SetPoint("TOPLEFT", 0, 40)
        local t = row:CreateFontString(nil, "OVERLAY"); t:SetPoint("TOPLEFT", 0, 0); t:SetWidth(100); t:SetText("Scrolled out")
        BUILT_CLIP, BUILT_LIST = f, list
    """)
    res = [(r.ok, r.text) for r in g.LOAD_TESTS().CheckScreen("Clip", g.BUILT_CLIP).values()]
    ok(not any(not okk and "overlapping" in t for okk, t in res),
       "screen checks: a text scrolled out of a clipping list isn't an overlap %r" % [t for okk, t in res if not okk])
    c.execute("BUILT_LIST:SetClipsChildren(false)")
    res = [(r.ok, r.text) for r in g.LOAD_TESTS().CheckScreen("Clip", g.BUILT_CLIP).values()]
    ok(any(not okk and "overlapping" in t for okk, t in res),
       "screen checks: the same text with nothing clipping it is an overlap %r" % res)

    # Hovers and clicks (Mouse.lua): every frame that takes the mouse is on AllSet's list, reached at its centre or beside what covers it, its
    # tooltip shown and readable, its click doing what it should; each way to fail, on frames built to fail it
    c.execute("""
        local f = CreateFrame("Frame", nil, UIParent); f:SetSize(300, 200); f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 400, -10)
        local loose = CreateFrame("Frame", nil, f); loose:SetSize(40, 20); loose:SetPoint("TOPLEFT", 0, 0); loose:EnableMouse(true)
        f.loose = loose
        loose:SetScript("OnEnter", function() end)
        local under = CreateFrame("Frame", nil, f); under:SetSize(40, 20); under:SetPoint("TOPLEFT", 0, -40); under:EnableMouse(true)
        PR.Mouse(under, { enter = function(self) GameTooltip:SetOwner(self); GameTooltip:SetText("Under"); GameTooltip:Show() end,
                          leave = function() GameTooltip:Hide() end, name = function() return "Under" end })
        local lid = CreateFrame("Frame", nil, f); lid:SetSize(40, 20); lid:SetPoint("TOPLEFT", 0, -40); lid:EnableMouse(true)
        lid:SetFrameLevel(under:GetFrameLevel() + 5)
        PR.Mouse(lid, { does = "drag", dragStart = function() end, name = function() return "Lid" end })
        local mute = CreateFrame("Frame", nil, f); mute:SetSize(40, 20); mute:SetPoint("TOPLEFT", 0, -80); mute:EnableMouse(true)
        PR.Mouse(mute, { enter = function() end, name = function() return "Mute" end })
        local nan = CreateFrame("Frame", nil, f); nan:SetSize(40, 20); nan:SetPoint("TOPLEFT", 100, -80); nan:EnableMouse(true)
        PR.Mouse(nan, { enter = function(self) GameTooltip:SetOwner(self); GameTooltip:SetText("Speed nan"); GameTooltip:Show() end,
                        leave = function() end, name = function() return "Nan" end })
        local dead = CreateFrame("Button", nil, f); dead:SetSize(40, 20); dead:SetPoint("TOPLEFT", 100, -120)
        PR.Mouse(dead, { click = function() end, does = "toggle", state = function() return false end,
                         name = function() return "Dead" end })
        local tiny = CreateFrame("Frame", nil, f); tiny:SetSize(2, 2); tiny:SetPoint("TOPLEFT", 200, -10); tiny:EnableMouse(true)
        PR.Mouse(tiny, { enter = function() end, tip = function() return false end, name = function() return "Tiny" end })
        -- a track pressed anywhere: under its own thumb is fine, under another frame is not
        for i = 1, 2 do
            local track = CreateFrame("Frame", nil, f); track:SetSize(8, 60); track:SetPoint("TOPLEFT", 250 + 20 * i, -100)
            track:EnableMouse(true)
            PR.Mouse(track, { does = "press", anywhere = true, tip = function() return false end,
                              name = function() return "Track " .. i end })
            local thumb = CreateFrame("Frame", nil, i == 1 and track or f); thumb:SetSize(8, 58)
            thumb:SetPoint("CENTER", track, "CENTER")
            thumb:EnableMouse(true); thumb:SetFrameLevel(track:GetFrameLevel() + 2)
            PR.Mouse(thumb, { does = "drag", tip = function() return false end, name = function() return "Thumb " .. i end })
        end
        -- a wide row with something small over its middle (a folded band's header and its lamps): reached beside it
        local band = CreateFrame("Frame", nil, f); band:SetSize(120, 20); band:SetPoint("TOPLEFT", 0, -180); band:EnableMouse(true)
        PR.Mouse(band, { enter = function() end, tip = function() return false end, name = function() return "Band" end })
        local bead = CreateFrame("Frame", nil, f); bead:SetSize(30, 20); bead:SetPoint("TOPLEFT", 45, -180); bead:EnableMouse(true)
        bead:SetFrameLevel(band:GetFrameLevel() + 5)
        PR.Mouse(bead, { does = "drag", dragStart = function() end, tip = function() return false end,
                         name = function() return "Bead" end })
        -- each way the sweep's own hover and click can fail (test coverage audit, 9 Dec 2026: none was ever planted)
        local nowhere = CreateFrame("Frame", nil, f); nowhere:SetSize(40, 20); nowhere:EnableMouse(true)
        PR.Mouse(nowhere, { enter = function() end, tip = function() return false end, name = function() return "Nowhere" end })
        local broken = CreateFrame("Frame", nil, f); broken:SetSize(40, 20); broken:SetPoint("TOPLEFT", 150, -160)
        broken:EnableMouse(true)
        PR.Mouse(broken, { enter = function() error("planted") end, leave = function() end,
                           name = function() return "Broken" end })
        local crash = CreateFrame("Button", nil, f); crash:SetSize(40, 20); crash:SetPoint("TOPLEFT", 200, -160)
        PR.Mouse(crash, { click = function() error("planted") end, does = "toggle", tip = function() return false end,
                          state = function() return false end, name = function() return "Crash" end })
        local sticky, stuck = CreateFrame("Button", nil, f), false
        sticky:SetSize(40, 20); sticky:SetPoint("TOPLEFT", 250, -160)
        PR.Mouse(sticky, { click = function() stuck = true end, does = "toggle", tip = function() return false end,
                           state = function() return stuck end, name = function() return "Sticky" end })
        BUILT_MOUSE = f
    """)
    sw = g.LOAD_TESTS().MouseSweep(g.BUILT_MOUSE)
    faults = list(sw.faults.values())
    ok(any("a 40 x 20 Frame (UIParent.?.loose) takes the mouse but isn't on AllSet's list" in t for t in faults),
       "hovers and clicks: a frame that takes the mouse and isn't on the list is a fault naming its type, place and size %r"
       % faults)
    ok(any("Under is under Lid" in t for t in faults), "hovers and clicks: a frame covered by another one is a fault %r" % faults)
    ok(not any(t.startswith("Band is under") for t in faults),
       "hovers and clicks: a row covered in its middle only is reached beside the cover, no fault %r" % faults)
    ok(not any("Track 1 is under" in t for t in faults) and any("Track 2 is under Thumb 2" in t for t in faults),
       "hovers and clicks: a scroll bar's track under its own thumb is no fault, under another frame it is %r" % faults)
    ok(any("Mute: no tooltip on hover" in t for t in faults), "hovers and clicks: a hover that shows no tooltip is a fault")
    ok(any("Nan's tooltip: not a number in \"Speed nan\"" in t for t in faults)
       and any("Nan: its tooltip stays after the pointer leaves" in t for t in faults),
       "hovers and clicks: a tooltip line the text rules fail, and a tooltip that stays, are faults %r" % faults)
    ok(any("Dead: its click changed nothing" in t for t in faults), "hovers and clicks: a click that changes nothing is a fault")
    ok(any("Tiny is 2 x 2, too small to point at" in t for t in faults), "hovers and clicks: a 2 x 2 place is a fault")
    ok(any(t == "Nowhere has no place on screen" for t in faults),
       "hovers and clicks: a place on the list with no place on screen is a fault %r" % faults)
    ok(any(t.startswith("Broken: its hover stopped,") and "planted" in t for t in faults),
       "hovers and clicks: a hover that stops with an error is a fault naming the error %r" % faults)
    ok(any(t.startswith("Crash: its click stopped,") and "planted" in t for t in faults),
       "hovers and clicks: a click that stops with an error is a fault naming the error %r" % faults)
    ok(any(t == "Sticky: a second click didn't undo the first" for t in faults),
       "hovers and clicks: a toggle a second click doesn't undo is a fault %r" % faults)

    # Tooltips drawn (TooltipChecks.lua, Holger, 7 Dec 2026): every tooltip the sweep shows is measured where the game
    # puts it; each way to fail, on a tooltip built to fail it
    c.execute("""
        local f = CreateFrame("Frame", nil, UIParent); f:SetSize(300, 200); f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 400, -300)
        local function Place(name, x, y, w, enter)
            local b = CreateFrame("Frame", nil, f); b:SetSize(w or 40, 20); b:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, y)
            b:EnableMouse(true)
            PR.Mouse(b, { enter = function(self)
                              if SCALE_OV then SCALE_OV:Hide() end
                              GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(name); enter(); GameTooltip:Show()
                          end,
                          leave = function() GameTooltip:Hide() end, name = function() return name end })
        end
        -- at the screen's right edge: the tooltip, kept on the screen, lands on what it describes
        Place("Edge", 1540, -5, 60, function() GameTooltip:AddLine("A line long enough to need the room") end)
        Place("Fine", 400, -300, 40, function() GameTooltip:AddDoubleLine("Score", "74%") end)
        local cut = 0
        Place("Cut", 400, -340, 40, function()
            GameTooltip:AddLine("Cut short here")
            local show = GameTooltip.Show
            GameTooltip.Show = function(self) show(self); self.cutLine = 2; GameTooltip.Show = show end
        end)
        Place("Halves", 400, -380, 40, function()
            GameTooltip:AddDoubleLine("Left half", "Right half")
            local show = GameTooltip.Show
            GameTooltip.Show = function(self)
                show(self); local r = self.lineRects; r["2right"] = { r["2left"][1] + 5, r["2left"][2], r["2left"][3] + 5, r["2left"][4] }
                GameTooltip.Show = show
            end
        end)
        -- a drawing of AllSet's in the tooltip (Hover.lua's overlay: the scale, the badge, the dots) over a line
        SCALE_OV = CreateFrame("Frame", nil, GameTooltip); SCALE_OV.allsetOverlay = true; SCALE_OV:SetAllPoints(GameTooltip)
        local tx = SCALE_OV:CreateTexture(nil, "ARTWORK"); tx:SetColorTexture(1, 0, 0)
        tx:SetPoint("TOPLEFT", GameTooltipTextLeft2, "TOPLEFT", 20, 2); tx:SetSize(80, 10)
        SCALE_OV:Hide()
        Place("Scale", 400, -420, 40, function()
            GameTooltip:AddLine("Under the scale")
            SCALE_OV:Show()
        end)
        Place("Off", 400, -460, 40, function()
            local show = GameTooltip.Show
            GameTooltip.Show = function(self)
                show(self); self.points = nil; RECORD_POINT(self, "TOPLEFT", UIParent, "TOPLEFT", -50, -460)
                GameTooltip.Show = show
            end
        end)
        -- its box 6 px past the top, its text inside (the game, 7 Dec 2026): no fault
        Place("Border", 400, -500, 40, function()
            local show = GameTooltip.Show
            GameTooltip.Show = function(self)
                show(self); self.points = nil; RECORD_POINT(self, "TOPLEFT", UIParent, "TOPLEFT", 400, 6)
                GameTooltip.Show = show
            end
        end)
        f.cutReset = function() GameTooltip.cutLine = nil end
        BUILT_TIPS = f
    """)
    sw = g.LOAD_TESTS().MouseSweep(g.BUILT_TIPS)
    g.GameTooltip.cutLine = None
    drawn = list(sw.drawFaults.values())
    ok(sw.drawn == 7, "tooltips drawn: each tooltip the sweep shows is measured (%d of 7)" % sw.drawn)
    ok(any(t == "Edge tooltip: covers what it describes" for t in drawn),
       "tooltips drawn: a tooltip over the place it describes is a fault %r" % drawn)
    ok(any(t == 'Cut tooltip: cut short, "Cut short here"' for t in drawn), "tooltips drawn: a line cut short is a fault %r" % drawn)
    ok(any(t == 'Halves tooltip: "Left half" runs into "Right half"' for t in drawn),
       "tooltips drawn: a line's two halves running into each other is a fault %r" % drawn)
    ok(any(t.startswith("Scale tooltip: its scale over \"Under the scale\"") for t in drawn),
       "tooltips drawn: AllSet's scale over a line of text is a fault %r" % drawn)
    ok(any(t.startswith('Off tooltip: "Off" outside the screen, 40 px left') for t in drawn),
       "tooltips drawn: a tooltip text leaving the screen is a fault, naming by how much %r" % drawn)
    ok(not any(t.startswith("Fine ") for t in drawn), "tooltips drawn: a tooltip drawn right is no fault %r" % drawn)
    ok(not any(t.startswith("Border ") for t in drawn),
       "tooltips drawn: a tooltip whose border is past the screen's edge but its text inside is no fault (the game "
       "keeps a clamped tooltip's box 6 px past the top, 7 Dec 2026) %r" % drawn)

    # Tooltips agree (TooltipChecks.lua): each kind against a panel built by hand, as Tests.TooltipAgreeFaults gets it
    c.execute("""
        local G, B, T = PR.GRADE_BAR, PR.GRADE_TEXT, PR.GRADE_TEXT
        local function L(left, right, lc, rc) return { left = left, right = right, lc = lc, rc = rc } end
        local W = { 1, 1, 1 }
        function AGREE(ctx) local out = {}; LOAD_TESTS().TooltipAgreeFaults(ctx, "Built", out); return out end
        local rows = { { key = "AddOns", text = "1/3", color = G.bad }, { key = "Buff food", text = "0 left", color = G.bad },
                       { key = "Bags", text = "24/36 used", color = G.good }, { key = "Network", text = "220 ms", color = T.warn },
                       { key = "Healing potions", text = "2 left", color = G.warn } }
        local phrase = { key = "", text = "Almost set", color = T.warn }
        AGREE_OUT = {
            readiness_ok = AGREE({ kind = "readiness", row = phrase, rows = rows, lines = {
                L("Almost set", nil, T.warn), L("Score", "69%", W, T.warn), L(" "), L("Fix these"),
                L("Required AddOns", "2 missing", W, T.bad), L("Buff food", "0 left", W, T.bad), L(" "),
                L("Improve these"), L("Network", "220 ms", W, T.warn), L("Healing potions", "2 left", W, T.warn), L(" "),
                L("How set this player is for a dungeon run") } }),
            readiness_mixed = AGREE({ kind = "readiness", row = phrase, rows = rows, lines = {
                L("Almost set", nil, T.warn), L("Score", "69%", W, T.warn), L(" "), L("Fix these"),
                L("Required AddOns", "1/3", W, T.bad), L("Healing potions", "2 left", W, T.warn), L(" "),
                L("Improve these"), L("Buff food", "0 left", W, T.bad), L("Network", "220 ms", W, T.warn) } }),
            readiness_weightless = AGREE({ kind = "readiness", row = phrase, rows = {
                    { key = "AddOns", text = "1/3", color = G.bad }, { key = "Framerate", text = "9 fps", color = T.bad } },
                lines = { L("Almost set", nil, T.warn), L("Score", "69%", W, T.warn), L(" "), L("Fix these"),
                L("Required AddOns", "1/3", W, T.bad) } }),
            readiness_nohead = AGREE({ kind = "readiness", row = phrase, rows = rows, lines = {
                L("Almost set", nil, T.warn), L("Score", "69%", W, T.warn), L(" "), L("Required AddOns", "1/3", W, T.bad),
                L("Buff food", "0 left", W, T.bad), L("Healing potions", "2 left", W, T.warn) } }),
            readiness_bad = AGREE({ kind = "readiness", row = phrase, rows = rows, lines = {
                L("Readiness"), L("Score", "80%", W, T.bad), L(" "), L("Improve these"), L("AddOns", "2/3", W, T.bad),
                L("Healing potions", "2 left", W, T.bad), L("Drinks", "0 left", W, T.bad) } }),
            readiness_colour = AGREE({ kind = "readiness", row = { key = "", text = "Almost set", color = T.good },
                rows = {}, lines = { L("Almost set", nil, T.good), L("Score", "69%", W, T.good) } }),
            counts = AGREE({ kind = "counts", row = { key = "Plain food", text = "14 left", color = G.good }, lines = {
                L("Plain food", "17 left"), L(" "), L("Counts"), L("Bread ×3", "level 15"), L("Cheese ×12", "level 15"),
                L(" "), L("Doesn't count"), L("Apple ×20", "level 1, too low") } }),
            bags = AGREE({ kind = "bags", row = { key = "Bags", text = "24/36 used" }, lines = {
                L("Bags"), L("Backpack", "2/16 free"), L("Bag 1", "3/20 free") } }),
            addons = AGREE({ kind = "addons", row = { key = "AddOns", text = "2/3" }, lines = {
                L("AddOns", "2/3"), L(" "), L("Required"), L("AllSet", "1", W, T.good), L("Pawn", "Missing", W, T.bad),
                L("Questie", "Disabled", W, T.bad), L(" "), L("Others"), L("Bagnon", "10.2", W, W) } }),
            readiness_badge = AGREE({ kind = "readiness", row = phrase, rows = rows, lines = {
                L("Almost set", "69%", T.warn, T.warn), L(" "), L("Fix these"),
                L("Required AddOns", "2 missing", W, T.bad), L("Buff food", "0 left", W, T.bad), L(" "),
                L("Improve these"), L("Network", "220 ms", W, T.warn), L("Healing potions", "2 left", W, T.warn), L(" "),
                L("How set this player is for a dungeon run") } }),
            readiness_tab = AGREE({ kind = "readiness", rows = rows, lines = {
                L("Cira Moonwhisper", "69%", W, T.warn), L("Almost set", nil, T.bad), L(" "), L("Fix these"),
                L("Required AddOns", "2 missing", W, T.bad), L("Buff food", "0 left", W, T.bad), L(" "),
                L("Improve these"), L("Network", "220 ms", W, T.warn), L("Healing potions", "2 left", W, T.warn) } }),
            perf = AGREE({ kind = "perf", row = { key = "Network", text = "85 ms", color = T.good }, lines = {
                L("Network", "85 ms", W, T.good), L("Min", "90 ms", W, T.good), L("Avg", "80 ms", W, T.warn),
                L("Max", "310 ms", W, T.warn) } }),
            slot = AGREE({ kind = "slot", fill = 0.5, fillColor = G.bad, lines = {
                L("Chest"), L("Gear 5"), L(" "), L("Fit", "15%", W, T.bad) } }),
            slot_colour = AGREE({ kind = "slot", fill = 0.15, fillColor = G.good, lines = {
                L("Chest"), L("Gear 5"), L(" "), L("Fit", "15%", W, T.bad) } }),
            section_ok = AGREE({ kind = "section", title = "Open", row = { text = "2 quests" }, quests = { "[14] A", "[18D] B" },
                lines = { L("Open"), L(" "), L("[14] A"), L("[18D] B") } }),
            section = AGREE({ kind = "section", title = "Open", row = { text = "2 quests" }, quests = { "[14] A", "[18D] B" },
                lines = { L("Not on"), L(" "), L("[18D] B") } }),
            none = AGREE({ kind = "talents", lines = {} }),
        }
    """)
    A = {k: list(v.values()) for k, v in g.AGREE_OUT.items()}
    ok(A["readiness_ok"] == [],
       "tooltips agree: a readiness tooltip that lists every yellow and red row with its value and colour is no fault "
       "(Required AddOns as how many are missing) %r" % A["readiness_ok"])
    ok('Built tooltip: the failing rows have no heading' in A["readiness_nohead"],
       "tooltips agree: failing rows without the heading over them are a fault (Holger, 7 Dec 2026) %r"
       % A["readiness_nohead"])
    r = A["readiness_mixed"]
    ok('Built tooltip: "Healing potions" is yellow under "Fix these"' in r
       and 'Built tooltip: "Buff food" is red under "Improve these"' in r,
       "tooltips agree: an orange row among the reasons or a red row under \"Improve these\" is a fault (Holger's "
       "pick B, 7 Dec 2026) %r" % r)
    r = A["readiness_weightless"]
    ok('Built tooltip: Framerate is red on the panel (9 fps) but not in it' in r,
       "tooltips agree: a red row that counts nothing in the score (Framerate) must still be named as a reason "
       "(Holger's pick B, 7 Dec 2026) %r" % r)
    r = A["readiness_bad"]
    ok('Built tooltip: its title is "Readiness", the phrase "Almost set"' in r,
       "tooltips agree: a title that isn't the phrase is a fault (Holger, 7 Dec 2026: the full sentence on top) %r" % r)
    ok('Built tooltip: Buff food is red on the panel (0 left) but not in it' in r,
       "tooltips agree: a red row missing from the readiness tooltip is a fault (Buff food, 7 Dec 2026) %r" % r)
    ok('Built tooltip: Healing potions is yellow on the panel (2 left), red in it' in r,
       "tooltips agree: a check in another colour than its row is a fault %r" % r)
    ok('Built tooltip: AddOns is "1/3" on the panel, "2/3" in it' in r,
       "tooltips agree: a check with another value than its row is a fault %r" % r)
    ok('Built tooltip: "Drinks" is in it but not a row on the panel' in r,
       "tooltips agree: a failing check with no such row on the panel is a fault %r" % r)
    ok('Built tooltip: the score is red, the phrase "Almost set" yellow' in r,
       "tooltips agree: a score in another colour than the phrase is a fault %r" % r)
    r = A["readiness_colour"]
    ok('Built tooltip: the phrase "Almost set" is green at 69%, its score\'s colour is yellow' in r
       and "Built tooltip: the score 69% is green, its colour is yellow" in r,
       "tooltips agree: a phrase and score not in the score's colour (orange from 50, Holger's pick C, 11 Dec 2026) "
       "are a fault %r" % r)
    ok(A["counts"] == ['Built tooltip: the badge says 17, the items under "Counts" add up to 15',
                       'Built tooltip: the badge says 17, the row says 14 left'],
       "tooltips agree: food and potions: the badge is the row's number and the items under Counts add up to it %r" % A["counts"])
    ok(A["readiness_badge"] == [],
       "tooltips agree: the one hover's readiness (the score on the title's badge, 13 Dec 2026) is no fault %r"
       % A["readiness_badge"])
    ok(A["readiness_tab"] == ['Built tooltip: the phrase "Almost set" is red at 69%, its score\'s colour is yellow'],
       "tooltips agree: a side tab's phrase, the header's line under the name, in its score's colour %r" % A["readiness_tab"])
    ok(A["bags"] == ["Built tooltip: the bags add up to 5/36 free, the row says 24/36 used"],
       "tooltips agree: the bags add up to the Bags row %r" % A["bags"])
    ok(A["addons"] == ["Built tooltip: 1 of 3 required add-ons green in it, the row says 2/3"],
       "tooltips agree: the AddOns row counts the green required add-ons of its tooltip %r" % A["addons"])
    ok(A["perf"] == ["Built tooltip: Min 90, Avg 80, Max 310", "Built tooltip: Avg 80, the row says 85 ms",
                     "Built tooltip: Avg is yellow, the badge green"],
       "tooltips agree: Framerate and Network: Min, Avg, Max in order, the row's number Avg's, one colour for the row, "
       "the badge and a coloured Avg %r" % A["perf"])
    ok(A["slot"] == ["Built tooltip: its bar is 50% full, the tooltip says Fit 15%"],
       "tooltips agree: a slot's bar as full as the Fit its tooltip says %r" % A["slot"])
    ok(A["slot_colour"] == ["Built tooltip: its bar is green, Fit in the tooltip red"],
       "tooltips agree: a slot's bar in the colour of the Fit its tooltip says %r" % A["slot_colour"])
    ok(A["section_ok"] == [], "tooltips agree: a folded quest section's hover lists what its count counts %r" % A["section_ok"])
    ok(A["section"] == ['Built tooltip: its title is "Not on", the section "Open"', "Built tooltip: it lists 1 quests, the panel says 2 quests",
                        "Built tooltip: [14] A isn't in it, or not in its place"],
       "tooltips agree: a folded quest section's hover with another title, count or quests is a fault %r" % A["section"])
    ok(A["none"] == [], "tooltips agree: a kind without checks is left alone")

    # The 3D character: drawn once, never hidden for a moment while the panel redraws (the game reloads the model
    # each time it shows again: a black frame)
    column(w, LEAD, LEAD)
    model = c.eval("(function() for _, col in ipairs(AllSetPartyPanel.columns) do "
                   "if col.guid == UnitGUID('player') then return col.doll.figure end end end)()")
    if model is None:
        ok(False, "your column shows your character in 3D")
    else:
        R = g.RAW
        chain = []
        o = model
        while o is not None:
            chain.append(o)
            o = R(o, "parent")
        before = [(R(x, "hides") or 0) for x in chain]
        units = R(model, "setUnits") or 0
        for _ in range(10):
            w.run(0.5)
            g.TICK()
        after = [(R(x, "hides") or 0) for x in chain]
        ok(before == after and model.shown and (R(model, "setUnits") or 0) == units,
           "the 3D character stays on screen through 10 redraws: never hidden for a moment, given its unit once "
           "(hidden %d times, given its unit %d times)" % (sum(after) - sum(before), (R(model, "setUnits") or 0) - units))

    # ------------------------------------------------------------------------------------------------------------
    # Stale while revalidate (Holger, 4 Dec 2026): Borin announces new equipment, bags and food; until those rows are
    # here, his column looks exactly as it did, the rows held, never "Checking..."
    column(w, LEAD, "Borin Stonehand")
    before = dump(w, LEAD, g.AllSetPartyPanel)
    B = w.guid("Borin Stonehand")
    # his fingerprints by item name, as OnFingerprints takes them (OwnFingerprints has the items' one-letter keys)
    names = {it.key: it.name for it in w.g("Borin Stonehand").PR.ITEMS.values()}
    fps = {names.get(k, k): v for k, v in
           (x.split("=", 1) for x in w.g("Borin Stonehand").PR.OwnFingerprints().split(",") if x)}
    for i, item in enumerate(("equipment", "space", "food", "bagList", "foodList")):
        fps[item] = "newer%d" % i
    g.PR.OnFingerprints(B, c.table_from(fps), True)
    g.NOW = w.now
    g.PR.RefreshPartyPanel()
    pending = dump(w, LEAD, g.AllSetPartyPanel)
    ok(g.PR.RowStatus(B, "equipment") == "pending" and pending == before
       and not any("Checking..." in (n.get("text") or "") for n in pending),
       "a newer row on its way: the Details tab shows the rows held, exactly as before")
    # (no picture of its own: it is the same as before, which the check above proves)
    g.PR.HidePartyPanel()

    # ------------------------------------------------------------------------------------------------------------
    # The AllSet window's Dungeons tab (Holger, 20 Dec 2026, refine/dungeons-tab/brief.md): /allset dungeons; the header's
    # count, the side tabs, the faction's dungeons in level bands (the list scrolls), each tile's bar the party's
    # readiness for it, what gives nobody experience dimmed; right of the list the side panel with the details of the
    # dungeon selected (Holger, 23 Dec 2026, dungeon-side-panel/ in the project files)
    def dungeon_panel(w, viewer):
        gd = w.g(viewer)
        gd.NOW = w.now
        gd.PR.Slash("dungeons")
        land(w, viewer)
        return gd, gd.AllSetDungeonPanel

    gd_, dp_ = dungeon_panel(w, LEAD)
    add("dungeon-panel", "Dungeons tab, a party of 5 (levels 18 to 21): Your party is ready for N of 36 dungeons, the "
        "side tabs, the level bands with the dungeons around 20 lit; the side panel of the dungeon selected", dump(w, LEAD, dp_))
    ok(dp_.title.GetText(dp_.title) == "AllSet" and gd_.PR.WindowTab() == "dungeons",
       "dungeons tab: the window's title is AllSet, its Dungeons tab shows")
    # The Deadmines clicked, its first boss in the boss window, the boss with the most drops (it scrolls), and then one of
    # its quests in the quest panel
    vc_ = gd_.PR.DungeonPanelTiles()["The Deadmines"]
    vc_.sc.OnClick(vc_, "LeftButton")
    dd_ = gd_.PR.DungeonDetailsDrawn()
    dd_.bosses[1].click.sc.OnClick(dd_.bosses[1].click, "LeftButton")
    land(w, LEAD)
    bp_ = gd_.AllSetBossPanel
    ok(gd_.PR.BossPanelShows() == 1 and dd_.bosses[1].on.shown, "dungeons tab: a click on a boss opens the boss window, its line lit")
    add("dungeon-boss", "Boss window from the Dungeons tab: Edwin VanCleef's name and level on the painting (his model is the "
        "game's: not drawn here), the level he needs with the party's on the strip, his story, his fight and where to find "
        "him, his drops and who each is for", dump(w, LEAD, bp_))
    most_ = max(((len(list(b.drops.values())), d.name, i) for d in gd_.PR.DungeonsFor("Alliance").values()
                 for i, b in gd_.PR.DungeonDetails(d.name).bosses.items()), key=lambda x: x[0])
    long_ = gd_.PR.DungeonPanelTiles()[most_[1]]
    long_.sc.OnClick(long_, "LeftButton")
    line_ = next(l for l in dd_.bosses.values() if l.shown and l.click.boss == most_[2])     # the lines go by difficulty
    line_.click.sc.OnClick(line_.click, "LeftButton")
    land(w, LEAD)
    ok(bp_.bar.shown and bp_.GetHeight(bp_) <= dp_.GetHeight(dp_), "dungeons tab: a long list of drops scrolls in the boss window")
    add("dungeon-boss-scrolls", "Boss window with the longest list of drops: as high as the AllSet window, its bar at the edge",
        dump(w, LEAD, bp_))
    vc_.sc.OnClick(vc_, "LeftButton")
    land(w, LEAD)
    dd_.quests[1].click.sc.OnClick(dd_.quests[1].click, "LeftButton")
    land(w, LEAD)
    ok(gd_.PR.QuestPanelShows(dp_) == dd_.quests[1].click.quest, "dungeons tab: a click on a quest opens the quest panel")
    add("dungeon-quest", "Quest panel from the Dungeons tab: a quest nobody in the party has, its giver, experience and the "
        "items to choose from", dump(w, LEAD, gd_.AllSetQuestPanel))
    gd_.AllSetQuestPanel.Hide(gd_.AllSetQuestPanel)
    # A band folded: its lamps on its header row, the bands below up
    b1_ = gd_.PR.DungeonPanelBands()[1]
    b1_.head.sc.OnClick(b1_.head, "LeftButton")
    land(w, LEAD)
    ok(gd_.PR.DungeonBandFolded(b1_.id), "dungeons tab: a click folds a band")
    add("dungeon-panel-folded", "Dungeons tab, Level 10 to 19 folded: a lamp per dungeon in its grade's colour, the bands "
        "below up", dump(w, LEAD, dp_))
    b1_.head.sc.OnClick(b1_.head, "LeftButton")
    land(w, LEAD)
    # The View menu (Holger, 22 Dec 2026): open below its button, Expand all grey while every band is open
    dp_.view.sc.OnClick(dp_.view, "LeftButton")
    land(w, LEAD)
    add("dungeon-panel-view-menu", "Dungeons tab: the View menu open below its button, Expand all grey while every band "
        "is open, Collapse all", dump(w, LEAD, dp_))
    ok(dp_.viewMenu.IsShown(dp_.viewMenu), "the Dungeons tab's View menu is open for its screen")
    dp_.view.sc.OnClick(dp_.view, "LeftButton")
    gd_.PR.HideDungeonPanel()
    # Three players, no healer: two stand-ins (a healer, a damage dealer) at their average level, said under the count
    p3_ = [dict(m) for m in party()[:3]]
    p3_[0].update(record=True, window=True)
    p3_[2]["role"] = "DAMAGER"
    for m in p3_:                      # Holger's Stockade (22 Dec 2026): the lowest dungeons give nobody experience
        m["level"] = 25
    w3_ = World(p3_)
    settle(w3_, [m["name"] for m in p3_])
    g3_, d3_ = dungeon_panel(w3_, LEAD)
    add("dungeon-panel-three", "Dungeons tab, three players at 25, no healer, dungeons too low for them dimmed with a grey bar, red ones lit, with the game's window: Forever's "
        "side tabs; rated as five with a healer and a damage dealer standing in", dump(w3_, LEAD, d3_))
    ok((d3_.stand.GetText(d3_.stand) or "").startswith("Rated as a party of five: your 3 and 2 stand-ins at level "),
       "dungeons tab: three players, 2 stand-ins said under the count")
    g3_.PR.HideDungeonPanel()
    # ------------------------------------------------------------------------------------------------------------
    # A raid of 40: the group frames in columns, the details panel with two columns of side tabs
    classes = ["WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID"]
    raid = [dict(name="Raider%02d Testname" % (i + 1), cls=classes[i % 9], addon=i % 7 != 3, role="DAMAGER",
                 level=20 + i % 5, map="Westfall") for i in range(40)]
    raid[0].update(record=True, window=True)
    wr = World(raid, raid=True)
    lead_r = raid[0]["name"]
    settle(wr, [lead_r])
    # the rows the rules read arrive (a raid's asks take longer): until then the badges are Checking (PR.RuleRowPending,
    # 6 Dec 2026), and this picture is about the raid after its check
    wr.run(30)
    wr.g(lead_r).NOW = wr.now
    wr.g(lead_r).TICK()
    add("raid-group-frames", "Group frames: a raid of 40 after a check", unit_frames(wr, lead_r))
    add("raid-details-own", "Details panel in a raid of 40: two columns of side tabs", old_panel(wr, lead_r, lead_r, "minimap"))
    gr = wr.g(lead_r)
    gr.PR.HideDetailsPanel()

    # ------------------------------------------------------------------------------------------------------------
    # Alone, on a client without the game's window template: the panel's own dark frame
    solo = [dict(name="Solo Wanderer", cls="MAGE", addon=True, role="DAMAGER", level=12, map="Elwynn Forest", record=True)]
    ws = World(solo)
    settle(ws, [solo[0]["name"]])
    add("solo-details-plain", "Details panel alone, without the game's window template (no side tabs)",
        old_panel(ws, solo[0]["name"], solo[0]["name"], "minimap"))
    gs_ = ws.g(solo[0]["name"])
    gs_.PR.HideDetailsPanel()
    gs_.PR.ShowPartyPanel()
    ws.run(3)
    gs_.NOW = ws.now
    gs_.PR.RefreshPartyPanel()
    add("solo-party-panel", "Party panel alone: one column, yours", dump(ws, solo[0]["name"], gs_.AllSetPartyPanel))
    gs_.PR.HidePartyPanel()
    gs_.PR.Slash("dungeons")
    land(ws, solo[0]["name"])
    add("solo-dungeon-panel", "Dungeons tab alone (level 12): You're ready for N of 36 dungeons, rated as a party of five "
        "with 4 stand-ins at your level", dump(ws, solo[0]["name"], gs_.AllSetDungeonPanel))
    gs_.PR.HideDungeonPanel()

    # The quest filter (Holger, 10 Dec 2026, refine/party-quest-filter/task.md): the design page's party
    fq_ = {101: "Red Leather Bandanas", 102: "Red Silk Bandanas", 103: "The Defias Brotherhood", 104: "Oh Brother. . .",
           105: "The Unsent Letter", 106: "Aquatic Form", 107: "Seasoned Wolf Kabobs", 108: "Winterfall Activity",
           109: "A Plague Upon Thee", 110: "Bounty on Murlocs", 111: "The Tower of Althalaxx", 112: "The Coastal Menace",
           113: "Dwarven Heritage", 114: "Collecting Memories", 115: "The Forgotten Heirloom"}
    fal, fma, fbr, fto = "Aldric Thornwood", "Maelwyn Silverbrook", "Brakka Ironhide", "Tobin Ashgrove"
    fparty_ = [dict(name=fal, cls="WARRIOR", addon=True, role="TANK", level=20, map=1436, quest_titles=fq_, record=True,
                    window=True, quests=["Westfall", (101, 17, True), (102, 22, False), (103, 22, False),
                                         (105, 28, False), "The Deadmines", (104, 26, False), "Stormwind City",
                                         (114, 20, False)]),
               dict(name=fma, cls="DRUID", addon=True, role="HEALER", level=19, map=1436, quest_titles=fq_,
                    quests=["Westfall", (101, 17, False), (102, 22, False), (112, 18, False), "Druid", (106, 16, False),
                            "Darkshore", (111, 19, False), "Stormwind City", (114, 20, False)]),
               dict(name=fbr, cls="HUNTER", addon=True, role="DAMAGER", level=60, map=1453, quest_titles=fq_,
                    quests=["Western Plaguelands", (109, 55, True), "Ironforge", (113, 24, False)],
                    quests_done=[101, 102, 112, 114, 115]),
               dict(name=fto, cls="PRIEST", addon=True, role="HEALER", level=18, map=1436, quest_titles=fq_,
                    quests=["Westfall", (112, 18, True), (101, 17, False), (102, 22, False), (103, 22, False),
                            "Cooking", (107, 26, False), "Elwynn Forest", (110, 11, False), "Stormwind City",
                            (114, 20, False)])]
    wf = World(fparty_)
    for who_, done_ in ((fal, "{ id = 112, level = 18, at = GetServerTime() - 600 }"),
                        (fbr, "{ id = 108, level = 58, at = GetServerTime() - 7200 }")):
        wf.clients[who_].execute('PR.SetSetting("turnedIn", { [UnitGUID("player")] = { %s } })' % done_)
    settle(wf, [n_["name"] for n_ in fparty_])
    gf = wf.g(fal)
    gf.PR.ShowPartyPanel()
    for _ in range(4):
        land(wf, fal)
    ppf = gf.AllSetPartyPanel

    # Its menu (Menu.lua, 22 Dec 2026, refine/own-filter-menu/brief.md, variant A), read where it is drawn: every line inside
    # its menu, its words clear of its arrow, one below the other; each fly-out beside its line with no gap, its first line
    # level with it, on the screen; on the left where the right has no room
    cf_ = wf.clients[fal]
    fmenu_, rect_ = ppf.filterMenu, lambda o_: _box(gf.PR.ScreenRect(o_))
    screen_ = rect_(gf.UIParent)

    def fline(m_, words_):
        return next(b_ for b_ in m_.lines.values() if b_.text.GetText(b_.text).startswith(words_))

    def ffly(words_):
        fline(fmenu_, words_).sc.OnEnter(fline(fmenu_, words_))
        wf.run(0.3)

    def ffaults():
        bad_ = []
        for m_ in [m_ for m_ in (fmenu_, fmenu_.fly) if m_.IsVisible(m_)]:
            mr_, last_ = rect_(m_), None
            if not _inside(mr_, screen_):
                bad_.append("a menu off the screen %r" % (mr_,))
            for b_ in m_.lines.values():
                r_, t_, words_ = rect_(b_), rect_(b_.text), b_.text.GetText(b_.text)
                edge_ = rect_(b_.arrow)[0] if b_.arrow.IsShown(b_.arrow) else r_[2]
                if not words_ or not b_.IsVisible(b_):
                    bad_.append("%r isn't drawn" % words_)
                if not _inside(r_, mr_, 0):
                    bad_.append("%s outside its menu" % words_)
                if t_[0] < r_[0] or t_[2] > edge_ + 0.01:
                    bad_.append("%s %r runs into %r" % (words_, t_, edge_))
                if last_ is not None and r_[3] > last_ + 0.01:
                    bad_.append("%s over the line above" % words_)
                last_ = r_[1]
        return bad_

    def fshot(sid, title_):
        nodes_ = dump(wf, fal, ppf)
        over_ = [n["rect"] for n in nodes_ if n["name"] in ("AllSetFilterMenu", "AllSetFilterMenuFlyOut")]
        for n in nodes_:
            if not n["name"].startswith("AllSetFilterMenu") and n.get("rect") and any(_overlap(n["rect"], o_, 0) for o_ in over_):
                n["covered"] = True
        add(sid, title_, nodes_)

    ppf.filter.sc.OnClick(ppf.filter, "LeftButton")
    ok(fmenu_.IsVisible(fmenu_) and rect_(fmenu_)[3] < rect_(ppf.filter)[1], "filter menu: a click on the funnel opens it, below it")
    for words_ in ("Select", "Dungeon Quests", "Hidden"):
        ffly(words_)
        own_, first_, mr_, xr_ = (rect_(o_) for o_ in (fline(fmenu_, words_), fmenu_.fly.lines[1], fmenu_, fmenu_.fly))
        ok(not ffaults() and mr_[2] - 3 < xr_[0] <= mr_[2] and (words_ == "Hidden" or abs(own_[3] - first_[3]) < 0.01),
           "filter menu: %s's fly-out beside its line, every line inside its menu %r" % (words_, ffaults()))
    fshot("party-panel-filter-hidden", "Party panel: the quest filter's menu, the pointer on Hidden: the hidden quests, grey, beside it")
    was_ = cf_.eval("{ AllSetPartyPanel:GetPoint() }")
    ppf.ClearAllPoints(ppf)
    ppf.SetPoint(ppf, "TOPLEFT", gf.UIParent, "TOPRIGHT", -280, -40)
    ppf.SetClampedToScreen(ppf, False)
    ffly("Dungeon Quests")
    fmenu_.Paint()
    mr_, xr_ = rect_(fmenu_), rect_(fmenu_.fly)
    ok(fmenu_.fly.left and mr_[0] <= xr_[2] < mr_[0] + 3 and not ffaults(),
       "filter menu: with no room at the screen's right the fly-out opens on the left %r %r %r" % (mr_, xr_, ffaults()))
    ppf.SetClampedToScreen(ppf, True)
    ppf.ClearAllPoints(ppf)
    ppf.SetPoint(ppf, *[was_[i_] for i_ in range(1, 6)])

    # Select None, then The Deadmines and Red for Someone ticked: the Deadmines' quest "[26D]", a dash
    # on Dungeon Quests (Aldric has a Shadowfang Keep quest too)
    gf.QUEST_TITLES[1013] = "The Book of Ur"
    gf.QUESTS = cf_.table_from(list(gf.QUESTS.values()) + [cf_.table_from({"id": 1013, "level": 22, "ready": False})])
    wf.fire(fal, "QUEST_ACCEPTED", 1013)
    for _ in range(3):
        land(wf, fal)
    cf_.execute('PR.SelectQuestFilters(PR.PartyQuests(PR.PartyPanelPlayers()), "None")')
    gf.PR.SetQuestFilters(cf_.eval('{ ["d:deadmines"] = false, red = false }'))
    ppf.Refresh()
    ffly("Dungeon Quests")
    for _ in range(2):
        land(wf, fal)
    ok(not ffaults() and fline(fmenu_, "Dungeon Quests").check.tick == "some", "filter menu: a dash while some dungeons are ticked %r" % ffaults())
    fshot("party-panel-filter", "Party panel: the quest filter's menu, Dungeon Quests with a dash and its fly-out: "
          "its quest [26D] the only one shown, no name after the funnel")
    ok(cf_.eval("rawget(AllSetPartyPanel, 'filterView') == nil"), "the quest filter shows no view name for its screen")
    fmenu_.Hide(fmenu_)
    gf.PR.SetQuestFilters(cf_.eval("{}"))
    cf_.execute('PR.SetSetting("questFilters", nil)')
    gf.PR.HidePartyPanel()

    # The repair hammer (Holger, 9 Dec 2026, variant C): a level 30 Warrior in new gear, her chest worn to 40% (an
    # orange hammer) and her legs to 20%, below the durability minimum (a red one)
    gear_ = [1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18]
    worn = [dict(name="Lia Brightforge", cls="WARRIOR", addon=True, role="TANK", level=30, map="Westfall", record=True,
                 equipped={s_: 30 for s_ in gear_}, req={50000 + s_: 30 for s_ in gear_},
                 durability={1: [100, 100], 3: [100, 100], 5: [40, 100], 6: [100, 100], 7: [20, 100], 8: [100, 100],
                             9: [100, 100], 10: [100, 100], 16: [100, 100], 17: [100, 100], 18: [100, 100]},
                 contents={0: {1: [3220, 20], 2: [929, 5]}})]
    wh = World(worn)
    settle(wh, [worn[0]["name"]])
    gh = wh.g(worn[0]["name"])
    add("details-repair-hammers", "Details panel: a worn chest (40%, an orange repair hammer) and worn legs (20%, below "
        "the minimum: a red one)", old_panel(wh, worn[0]["name"], worn[0]["name"], "minimap"))
    gh.PR.HideDetailsPanel()
    column(wh, worn[0]["name"], worn[0]["name"])
    add("party-panel-repair-hammers", "Party panel: a worn chest (40%, an orange repair hammer) and worn legs (20%, below "
        "the minimum: a red one)", dump(wh, worn[0]["name"], gh.AllSetPartyPanel))
    hammers = {k: v["hammer"] for k, v in wh.details(worn[0]["name"])["doll"].items() if v.get("hammer")}
    ok(sorted(hammers) == [5, 7] and hammers[5] != hammers[7], "the hammer only on the chest and the legs, each in its "
       "colour %r" % hammers)
    gh.PR.HidePartyPanel()

    # A Rogue's Weapon poison (Holger, 22 Dec 2026): on the main hand only, orange; its hover says each hand
    rogue = [dict(name="Nyra Quickstep", cls="ROGUE", addon=True, level=30, map="Westfall", record=True, poison=(True, False),
                  equipped={s_: 30 for s_ in gear_}, req={50000 + s_: 30 for s_ in gear_},
                  contents={0: {1: [3220, 20], 2: [929, 5]}})]
    wv = World(rogue)
    settle(wv, [rogue[0]["name"]])
    add("details-weapon-poison", "Details panel: a level 30 Rogue with poison on the main hand only, Weapon poison under "
        "her consumables", old_panel(wv, rogue[0]["name"], rogue[0]["name"], "minimap"))
    gv = wv.g(rogue[0]["name"])
    gv.PR.HideDetailsPanel()
    gv.PR.ShowPartyPanel()
    wv.run(5)
    icon = [o_ for col_ in gv.PR.partyPanel.columns.values() for o_ in col_.others.values()
            if o_.shown and o_.other == "Weapon poison"]
    ok(len(icon) == 1, "party panel: a Rogue's Weapon poison among the Others")
    if icon:
        icon[0].sc.OnEnter(icon[0])
        add("tooltip-weapon-poison", "Tooltip: her Weapon poison on the party panel, each hand",
            tooltip(wv, rogue[0]["name"]))
        said = [(l_["text"]) for l_ in screens[-1]["nodes"] if l_.get("text")]
        ok(all(s_ in said for s_ in ("Main Hand", "Poison on", "Off Hand", "No poison")),
           "the Weapon poison hover says each hand %r" % said)
        gv.HIDE_TIPS()
    gv.PR.HidePartyPanel()

    # The self test alone, in a client with little: plain slot buttons, no C_Texture
    bare = [dict(name="Bare Slots", cls="MAGE", addon=True, role="DAMAGER", level=12, map="Elwynn Forest", record=True,
                 window=True, slot_frames="bare", lua="C_Texture = nil")]
    wb = World(bare)
    settle(wb, [bare[0]["name"]])
    gb = wb.g(bare[0]["name"])
    out = selftest(wb, bare[0]["name"])
    # alone, the simulated party stands in for one (refine/simulate-group): only the game's group frames need a real group
    ok("Skipped Screens not taken: Group frames, needs a real group; Character window hover, nothing on it with a "
       "tooltip this run; Character window click, nothing on it to click this run; Bag window hover, nothing on it with "
       "a tooltip this run; Party panel, an offline player, needs a party "
       "member who is offline; Quest panel, your quest, needs a quest in your log; Quest panel click, nothing on it to click this run" in out
       and not any(l.startswith("Fail Screens") for l in out),
       "/allset-tests: alone, its last lines name each screen it didn't take and why %r" % [l for l in out if "Screens" in l])
    # with the simulated party: Aldric's "What Comes Around..." is the game's title, and Maelwyn
    # Silverbrook-Featherstone's name breaks after its hyphen, each word inside its column (Holger's run on 265-alpha:
    # both were Fails, the checks' own faults)
    ok(not any(l.startswith("Fail ") and ("an ellipsis" in l or "runs past its column" in l) for l in out)
       and any(l == "Pass Party panel: every name inside its column" for l in out),
       "/allset-tests: a quest title the game gave with its ellipsis and a long name on two lines pass %r"
       % [l for l in out if "ellipsis" in l or "column" in l])
    # one quest in three states on the simulated party (Holger, 12 Dec 2026)
    ok("Pass Simulated party's quest: The Defias Brotherhood ready for Aldric, in Brakka's log, Maelwyn not on it" in out,
       "/allset-tests: alone, the simulated party's quest in three states %r" % [l for l in out if "quest:" in l])
    said_alone = plain_chat(list(gb.PRINTS.values()))
    said_alone = said_alone[said_alone.index("AllSet-Tests: self test started"):] if "AllSet-Tests: self test started" in said_alone else []
    ok(said_alone[:7] == ["AllSet-Tests: self test started", " ", "run:", "  party ... alone, 4 simulated players",
                          "  takes ... 2 to 3 min, hands off", "  skipped ... 1 screen needs a group",
                          "  results ... a window opens at the end"],
       "/allset-tests: alone, chat says so at the start and how many screens it skips (Holger, 9 Dec 2026) %r" % said_alone)

    # The simulated party (refine/simulate-group, Holger, 9 Dec 2026): alone, `/allset-tests simulate` fills the
    # party with the four the tests build (scripts/simulated_party.py); the party panel and Maelwyn's panel as a tester
    # sees them, 12 s in, before the recording's first change (at 20 s)
    spec_ = importlib.util.spec_from_file_location("simulated_party", os.path.join(REPO_, "scripts", "simulated_party.py"))
    sp_ = importlib.util.module_from_spec(spec_)
    spec_.loader.exec_module(sp_)
    wsim = World([dict(sp_.world_members()[0], record=True)])
    settle(wsim, [sp_.YOU])
    gsim = wsim.g(sp_.YOU)
    wsim.tests(sp_.YOU)
    gsim.NOW = wsim.now
    gsim.SlashCmdList.ALLSETTESTS("simulate")
    wsim.run(12)
    gsim.NOW = wsim.now
    gsim.PR.RefreshPartyPanel()
    land(wsim, sp_.YOU)
    land(wsim, sp_.YOU)             # the quest lists come in the first 2 s: the rows below them glide down after
    add("simulated-party-panel", "Party panel, alone with the simulated party: Aldric all set, Maelwyn red "
        "on most checks, Brakka in between, Tobin without AllSet and dead", dump(wsim, sp_.YOU, gsim.AllSetPartyPanel))
    gsim.PR.HidePartyPanel()
    gsim.PR.ShowDetailsPanel(sp_.GUIDS[sp_.MAELWYN])
    wsim.run(3)
    gsim.NOW = wsim.now
    gsim.PR.RefreshDetailsPanel()
    add("simulated-details-maelwyn", "Details panel: Maelwyn of the simulated party, red on most checks",
        dump(wsim, sp_.YOU, gsim.AllSetDetailsPanel))
    gsim.PR.HideDetailsPanel()
    wsim.tests(sp_.YOU).SimulationEnd()
    # The self test alone, on the simulated party (Holger's run on 312-alpha, 15 Dec 2026: 50 Fails the test client
    # never saw, Brakka's maximum level among them): every check passes, the group frames skipped
    wst = World([dict(sp_.world_members()[0], record=True, window=True, slot_frames="forever", spells=[198, 199, 9116])])
    settle(wst, [sp_.YOU])
    gst = wst.g(sp_.YOU)
    gst.CharacterFrame.Show(gst.CharacterFrame)           # the character window open, as the run asks a tester
    wst.clients[sp_.YOU].execute("CharacterFrame.sc.OnShow(CharacterFrame)")
    wst.run(1)
    lines_sim = selftest(wst, sp_.YOU)
    ok(counts(lines_sim) and counts(lines_sim)[0] > 150 and not fails(lines_sim)
       and any(l.startswith("Pass Readiness phrase, Brakka-Ironhide:") for l in lines_sim),
       "/allset-tests alone with the simulated party: every check passes, Brakka's column among them %s"
       % (fails(lines_sim) or lines_sim[:1]))

    # The screen list (AllSet-Tests/Screens.lua, Holger, 8 Dec 2026): every screen drawn here is on it, with the self
    # test's step that takes it, or left out with a reason; nothing on it that isn't drawn here
    T = g.LOAD_TESTS()
    on_list = [v for x in T.SCREENS.values() for v in x.visual.values()]
    left = dict(T.SCREENS_LEFT_OUT.items())
    steps_ = {t.step for t in lines_times_}
    drawn_ = [x["id"] for x in screens]
    ok(sorted(set(drawn_) - set(on_list) - set(left)) == [] and len(on_list) == len(set(on_list))
       and not set(on_list) & set(left) and sorted((set(on_list) | set(left)) - set(drawn_)) == []
       and all(isinstance(r, str) and len(r) > 10 for r in left.values())
       and all(x.step in steps_ for x in T.SCREENS.values()),
       "screen list: every screen of tests/visual.py on AllSet-Tests' list (Screens.lua) once, with a self test step, "
       "or left out with a reason; not on it: %r, twice: %r, not drawn here: %r, steps: %r"
       % (sorted(set(drawn_) - set(on_list) - set(left)), sorted(x for x in on_list if on_list.count(x) > 1),
          sorted((set(on_list) | set(left)) - set(drawn_)), sorted({x.step for x in T.SCREENS.values()} - steps_)))
    # the quest titles the game gives with their own ellipsis ("What Comes Around...") are names, not AllSet's words
    titles_ = "{ %s }" % ", ".join('["%s"] = true' % t.replace('"', '\\"') for t in
                                   set(sp_.QUEST_TITLES.values()) | set(gd_.QUEST_TITLES.values()) if "..." in t)
    _checks(screens, ok, g.LOAD_TESTS(), w.clients[LEAD].eval(titles_))
    _kit_layout(screens, ok)
    os.makedirs(OUT, exist_ok=True)
    try:
        commit = subprocess.run(["git", "-C", HERE, "log", "-1", "--format=%h %s"], capture_output=True, text=True).stdout.strip()
    except OSError:
        commit = ""
    with open(os.path.join(OUT, "screens.json"), "w") as f:
        json.dump({"commit": commit, "screens": screens, "checks": results}, f)


def kit_layout_numbers():
    """The mock-up kit's layout of the details panel (docs/mockup-kit/kit.js, WoW.LAYOUT), in game units"""
    js = open(os.path.join(REPO_, "docs", "mockup-kit", "kit.js"), encoding="utf-8").read()
    body = re.search(r"const LAYOUT = \{(.*?)\};", js, re.S).group(1)
    return {k: float(v) for k, v in re.findall(r"(\w+): ([\d.]+)", body)}


def kit_layout_faults(nodes, L):
    """Where the kit's layout (WoW.column) puts the details panel's plates, rows and stripes against where the test
    client draws them (its left column): the faults, more than 0.5 unit off"""
    sc = next(n for n in nodes if n["name"].endswith(".scroll.scrollChild"))
    x0, top = sc["rect"][0], sc["rect"][3]
    kids = [n for n in nodes if n["parent"] == sc["name"] and n["t"] == "frame" and abs(n["rect"][0] - x0) < 0.5
            and abs(n["rect"][2] - n["rect"][0] - L["width"]) < 0.5]
    kids.sort(key=lambda n: -n["rect"][3])
    faults, y, first, stripe = [], 0.0, True, 0
    off = lambda a, b: abs(a - b) > 0.5
    for n in kids:
        at, h = top - n["rect"][3], n["rect"][3] - n["rect"][1]
        if any(t["parent"] == n["name"] and t.get("atlas") == "UI-Character-Info-Title" for t in nodes):
            if not first:
                y += L["afterCategory"]
            first, stripe = False, 0
            if off(at, y) or off(h, L["plate"]):
                faults.append("plate %s at %.1f, %.1f high: the kit %.1f, %.1f" % (n["name"], at, h, y, L["plate"]))
            y += L["plate"] + L["afterPlate"]
            continue
        kind = h if abs(h - L["bar"]) < 0.5 else L["text"] * max(1, round(h / L["text"]))
        if off(at, y) or off(h, kind):
            faults.append("row %s at %.1f, %.1f high: the kit %.1f, %.1f" % (n["name"], at, h, y, kind))
        st = [t for t in nodes if t["parent"] == n["name"] and t.get("atlas") == "UI-Character-Info-Line-Bounce"]
        if (stripe % 2 == 1) != bool(st):
            faults.append("row %s: stripe %s, the kit %s" % (n["name"], bool(st), stripe % 2 == 1))
        for t in st:
            if off(top - t["rect"][3], y - L["stripeAbove"]) or off(t["rect"][3] - t["rect"][1], h + L["stripeMore"]):
                faults.append("stripe of %s at %.1f, %.1f high: the kit %.1f, %.1f" % (
                    n["name"], top - t["rect"][3], t["rect"][3] - t["rect"][1], y - L["stripeAbove"], h + L["stripeMore"]))
        stripe += 1
        y += h + L["gap"]
    return faults, len(kids)


def _kit_layout(screens, ok):
    # The mock-up kit (docs/mockup-kit/, Holger, 15 Dec 2026: mock-ups lay out as the game does): its layout numbers
    # put every plate, row and stripe of your own details panel where the test client draws them
    nodes = next(s["nodes"] for s in screens if s["id"] == "party-details-own")
    faults, n = kit_layout_faults(nodes, kit_layout_numbers())
    ok(not faults and n >= 15, "mock-up kit: WoW.LAYOUT (kit.js) places the details panel's %d plates, rows and stripes "
       "where the test client draws them, within 0.5 unit: %r" % (n, faults))


# --------------------------------------------------------------------------------------------------------------------
# The checks on every screen
# The text and bar rules are the add-on's own (ScreenChecks.lua: Tests.TextFault, Tests.BarFault), the ones `/allset-tests`
# applies in the real game, so the two can't drift apart (Holger, 6 Dec 2026)


def _plain(t):
    return re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", t)


def _slot_art(n):
    """A paper doll slot's frame: Forever's own (its atlas), or the retail picture"""
    return n.get("atlas") == "UI-Character-Info-GearSlot" or "paperdoll-parts" in str(n.get("tex")).lower()


def _overlap(a, b, slack=0.5):
    return min(a[2], b[2]) - max(a[0], b[0]) > slack and min(a[3], b[3]) - max(a[1], b[1]) > slack


with open(os.path.join(HERE, "game_sizes.json"), encoding="utf-8") as _f:
    ATLASES = json.load(_f)["atlases"]


def _solid(n):
    """The boxes of a node nothing shows through, as [left, bottom, right, top]: a window border's own solid parts, a
    plain colour, an icon, a bar's fill, a backdrop's ground; none for art AllSet knows nothing about (rings, glows)"""
    r, a = n.get("rect"), n.get("alpha", 1)
    if not r or a < 0.5 or n.get("blend") == "ADD":
        return []
    L, B, R, T = r
    if n["t"] == "frame":
        return [r] if n.get("backdrop") and n.get("bg") and a * float(n["bg"][3]) >= 0.5 else []
    if n["t"] == "fill":
        lo, hi, v = n.get("min") or 0, n.get("max"), n.get("value")
        return [[L, B, L + (R - L) * max(0, min(1, (v - lo) / (hi - lo))), T]] if v is not None and hi and hi != lo else []
    if n["t"] != "tex" or n.get("gradient"):
        return []
    atlas = n.get("atlas")
    if atlas:
        out = []
        w, h = ATLASES.get(atlas, {}).get("size", (1, 1))
        kx, ky = 1 if atlas[0] == "_" else (R - L) / w, 1 if atlas[0] == "!" else (T - B) / h
        for x, y, bw, bh in ATLASES.get(atlas, {}).get("solid", ()):
            box = [L + x * kx, T - (y + bh) * ky, L + (x + bw) * kx, T - y * ky]
            if atlas[0] == "_":
                box[0], box[2] = L, R
            elif atlas[0] == "!":
                box[1], box[3] = B, T
            out.append(box)
        return out
    name = str(n.get("tex") or "").lower()
    c = n.get("color")
    if (c and not name) or "white8x8" in name:
        return [r] if a * float(c[3] if c and len(c) > 3 else n.get("va") or 1) >= 0.5 else []
    return [r] if n.get("portrait") or "\\icons\\" in name or re.fullmatch(r"\d+(\.0+)?", name) else []


def _ink(n):
    """Where a text's letters are: its box, cut to the words when it is one line in a wider box"""
    L, B, R, T = n["rect"]
    w = n.get("natural")
    if w and len(n.get("breaks") or ()) <= 1 and w < R - L:
        just = n.get("justify") or "CENTER"
        L = L if just == "LEFT" else R - w if just == "RIGHT" else (L + R - w) / 2
        R = L + w
    return [L, B, R, T]


def crossing(ones, others, slack, wanted=None):
    """Every pair, one of ones and one of others, whose boxes overlap by more than slack: ones and others are lists of
    (what it is, its box), the pairs come as (what, what); wanted(a, b), when given, says which pairs count. The one place
    that compares boxes, for the pictures (at rest) and for every frame of a movement (tests/frames.py): by bands of the
    screen, so a frame of 600 pieces costs 1 ms and not 40"""
    band, bands = 24, {}
    for b, box in others:
        for y in range(int(box[1] // band), int(box[3] // band) + 1):
            bands.setdefault(y, []).append((b, box))
    out, seen = [], set()
    for a, (L, B, R, T) in ones:
        L, B, R, T = L + slack, B + slack, R - slack, T - slack
        for y in range(int(B // band), int(T // band) + 1):
            for b, box in bands.get(y, ()):
                if box[2] > L and box[0] < R and box[3] > B and box[1] < T and (a, b) not in seen and (wanted is None or wanted(a, b)):
                    seen.add((a, b))
                    out.append((a, b))
    return out


def over_texts(nodes):
    """What a window draws over a text of its own: [(the text, the name of what hides it)]; one window may stand in
    front of another"""
    texts = [(i, _ink(t)) for i, t in enumerate(nodes) if t["t"] == "text" and t.get("rect") and not t.get("covered")
             and _plain(t["text"]).strip() and t.get("alpha", 1) >= 0.05]
    solids = [(j, box) for j, n in enumerate(nodes) if not n.get("over") for box in _solid(n)]
    window = [n["name"].split(".")[0] for n in nodes]
    hidden = {}
    for i, j in crossing(texts, solids, 1, lambda i, j: j > i and window[i] == window[j]):
        hidden[i] = min(j, hidden.get(i, j))
    return [(_plain(nodes[i]["text"]), nodes[j]["name"]) for i, j in sorted(hidden.items())]


def side_tab_faults(nodes):
    """Side tabs whose art runs into the next one's: Forever's tab art is 10 higher than the tab was made until
    350-alpha, so two tabs clear of each other still drew over each other"""
    tabs = [(n["name"], b) for n in nodes if n["t"] == "tex" and n.get("atlas") == "common-sidetab" for b in _solid(n)]
    return ["%s over %s" % (a.rsplit(".", 2)[-2], b.rsplit(".", 2)[-2]) for i, (a, ra) in enumerate(tabs)
            for b, rb in tabs[i + 1:] if a != b and _overlap(ra, rb, 0.5)]


def _box(r):
    """A Lua rect { left, bottom, right, top } (PR.ScreenRect) as a tuple"""
    return (r[1], r[2], r[3], r[4])


def _inside(a, b, slack=0.5):
    return a[0] >= b[0] - slack and a[1] >= b[1] - slack and a[2] <= b[2] + slack and a[3] <= b[3] + slack


def _checks(screens, ok, TESTS, names=None):
    texts = sum(1 for s in screens for n in s["nodes"] if n["t"] == "text")
    bad = []
    for s in screens:
        for n in s["nodes"]:
            if n["t"] != "text":
                continue
            what = TESTS.TextFault(n["text"], names)
            if what:
                bad.append("%s: %s in %r" % (s["id"], what, _plain(n["text"])))
            if n["text"].count("|c") < n["text"].count("|r"):
                bad.append("%s: a colour ended that never began in %r" % (s["id"], n["text"]))
    ok(not bad, "no text shows a minus zero, nil, NaN, a Lua value, a format code or an ellipsis (%d texts) %s"
       % (texts, bad[:5]))

    # Every bar's fill matches the number on it
    bad, n_bars = [], 0
    for s in screens:
        nodes = s["nodes"]
        for i, n in enumerate(nodes):
            if n["t"] != "fill" or n.get("max") is None:
                continue
            label = next((x for x in nodes[i + 1:] if x["t"] == "text" and x["name"].startswith(n["name"] + ".")), None)
            if not label or n["name"].endswith("healthBar"):
                continue
            n_bars += 1
            v, lo, hi = n.get("value") or 0, n.get("min") or 0, n["max"]
            fault = TESTS.BarFault(label["text"], lo, hi, v, n.get("tail"))
            if fault:
                bad.append("%s: %s" % (s["id"], fault))
    ok(n_bars > 0 and not bad, "every bar is as full as the number on it says (%d bars) %s" % (n_bars, bad[:5]))

    # No text over another text
    bad = []
    for s in screens:
        ts = [(i, n["rect"]) for i, n in enumerate(s["nodes"]) if n["t"] == "text" and n.get("rect")
              and _plain(n["text"]).strip() and not n.get("covered")]
        bad += ["%s: %r over %r" % (s["id"], _plain(s["nodes"][a]["text"]), _plain(s["nodes"][b]["text"]))
                for a, b in crossing(ts, ts, 1, lambda a, b: a < b)]
    ok(not bad, "no text overlaps another text %s" % bad[:5])

    # Nothing over a text: the window's border at the game's own frame levels (the name under it until 257-alpha), an
    # icon, a bar, another window (23 Dec 2026)
    bad = ["%s: %r under %s" % ((s["id"],) + f) for s in screens for f in over_texts(s["nodes"])]
    ok(not bad, "nothing lies over a text %s" % bad[:5])

    # A word wider than the box it wraps in: the game cuts it short
    bad = ["%s: %r wider than its box of %d" % (s["id"], _plain(n["text"]), n["width"]) for s in screens
           for n in s["nodes"] if n["t"] == "text" and n.get("wide")]
    ok(not bad, "every word fits its box %s" % bad[:5])

    # Frames of the same size side by side (paper doll slots, side tabs) never overlap
    bad, n_sets = [], 0
    for s in screens:
        groups = {}
        rect_of = {n["name"]: n.get("rect") for n in s["nodes"] if n["t"] == "frame"}
        for n in s["nodes"]:
            if n["t"] == "frame" and n.get("rect") and n["kind"] in ("Frame", "Button", "CheckButton"):
                r = n["rect"]
                if rect_of.get(n.get("parent")) == r:
                    continue            # a layer over its whole parent (the window's border, its title layer)
                w, h = round(r[2] - r[0], 1), round(r[3] - r[1], 1)
                if w >= 10 and h >= 10:
                    groups.setdefault((n.get("parent"), w, h), []).append(n)
        for (parent, w, h), fs in groups.items():
            if len(fs) < 2:
                continue
            n_sets += 1
            for i, a in enumerate(fs):
                for b in fs[i + 1:]:
                    if _overlap(a["rect"], b["rect"], 1):
                        bad.append("%s: %s over %s" % (s["id"], a["name"].rsplit(".", 1)[-1], b["name"].rsplit(".", 1)[-1]))
    ok(n_sets > 0 and not bad, "frames side by side don't overlap: slots, side tabs (%d sets) %s" % (n_sets, bad[:5]))

    # Nor does the art of side tabs, which is larger than the tab
    bad = ["%s: %s" % (s["id"], f) for s in screens for f in side_tab_faults(s["nodes"])]
    ok(any(n.get("atlas") == "common-sidetab" for s in screens for n in s["nodes"]) and not bad,
       "side tabs' art doesn't run into the next tab's %s" % bad[:5])

    # The paper doll's slot frames (the game's art around each slot) don't run into another slot
    bad = []
    for s in screens:
        arts = [n for n in s["nodes"] if n["t"] == "tex" and n.get("rect") and _slot_art(n)]
        for a in arts:
            seen = (_solid(a) or [a["rect"]])[0]        # without the art's empty edge
            owner = a["name"].rsplit(".", 1)[0]
            for b in arts:
                if b is a or b["name"].rsplit(".", 1)[0] == owner:
                    continue
                # the art of two slots may touch, but not reach over the other slot's item button
                cell_b = next((n for n in s["nodes"] if n["t"] == "frame" and n["name"] == b["name"].rsplit(".", 1)[0]), None)
                if cell_b and _overlap(seen, cell_b["rect"], 5.5):       # the game's own art overlaps by 3
                    bad.append("%s: the frame of %s reaches over %s" % (s["id"], owner.rsplit(".", 1)[-1], cell_b["name"].rsplit(".", 1)[-1]))
    ok(not bad, "no slot's frame art reaches over another slot %s" % sorted(set(bad))[:5])

    # The paper doll's slot frames span the Fit row above them: the left ones' art starts at the key's left edge, the right
    # ones' ends at the bar's right edge (Holger, 8 Dec 2026, the 229 design review: 7 px in and 9 px short)
    bad, n_dolls = [], 0
    for s in screens:
        nodes = s["nodes"]
        arts = [n["rect"] for n in nodes if n["t"] == "tex" and n.get("rect") and _slot_art(n)
                and ".Frame" in n["name"]]
        keys = [n for n in nodes if n["t"] == "text" and n.get("rect") and _plain(n.get("text") or "") == "Fit"
                and "scrollChild" in n["name"]]
        if not arts or not keys:
            continue
        for key in keys:
            bar = next((n["rect"] for n in nodes if n["t"] == "fill" and n.get("rect") and n["rect"][0] > key["rect"][0]
                        and n["rect"][0] - key["rect"][0] < 160 and abs(n["rect"][3] - key["rect"][3]) <= 2), None)
            col = [a for a in arts if key["rect"][0] - 20 < a[0] < key["rect"][0] + 40]
            if not bar or not col:
                continue
            n_dolls += 1
            left, right = min(a[0] for a in col), max(a[2] for a in arts if a[0] < bar[2] and a[2] > bar[0] - 40)
            if abs(left - key["rect"][0]) > 0.5 or abs(right - bar[2]) > 0.5:
                bad.append("%s: slot frames %.1f to %.1f, Fit key at %.1f, its bar ends at %.1f"
                           % (s["id"], left, right, key["rect"][0], bar[2]))
    ok(n_dolls > 0 and not bad, "the paper doll's slot frames run from the Fit key's left edge to its bar's right edge (%d panels) %s"
       % (n_dolls, bad[:5]))

    # A tooltip's scale lies over its empty lines, not over its text
    bad = []
    for s in screens:
        if not s["id"].startswith("tooltip-"):
            continue
        lines = [n for n in s["nodes"] if n["t"] == "text" and n["name"].startswith(("GameTooltip.line", "AllSetTooltip.line"))]
        # what AllSet draws over the lines (Hover.lua's overlay: the badge over its number, the leader dots, a
        # detail in the room its name keeps) is meant to sit there; the overlay's own frame covers the whole tooltip
        other = [n for n in s["nodes"] if n.get("rect") and not n["name"].startswith(("GameTooltip.line", "AllSetTooltip.line"))
                 and n["t"] not in ("tooltip", "frame") and not n.get("over")]
        box = s["nodes"][0]["rect"]
        for o in other:
            if not _inside(o["rect"], box, 1):
                bad.append("%s: %s sticks out of the tooltip" % (s["id"], o["name"]))
            for l in lines:
                if _overlap(o["rect"], l["rect"], 1):
                    bad.append("%s: %s over the line %r" % (s["id"], o["name"].rsplit(".", 1)[-1], _plain(l["text"])))
    ok(not bad, "tooltip scales sit inside the tooltip, under its text %s" % bad[:5])

    # Badges sit inside their group frame, right below its role icon and no wider than it
    bad, n_badges = [], 0
    for s in screens:
        if not s["id"].endswith("group-frames"):
            continue
        frames = {n["name"]: n for n in s["nodes"] if n["t"] == "frame"}
        roles = {n["name"].split(".")[0]: n for n in s["nodes"] if n["t"] == "tex" and "portraitroles" in str(n.get("tex")).lower()}
        for n in s["nodes"]:
            if n["t"] == "tex" and MEDIA in str(n.get("tex")).lower():
                top = n["name"].split(".")[0]
                uf, role = frames.get(top), roles.get(top)
                n_badges += 1
                if uf and not _inside(n["rect"], uf["rect"], 1):
                    bad.append("%s: the badge on %s sticks out" % (s["id"], top))
                if role:
                    L, B, R, T = n["rect"]
                    rL, rB, rR, rT = role["rect"]
                    if not (T <= rB + 5.01 and abs((L + R) / 2 - (rL + rR) / 2 + 1) < 0.5 and (R - L) <= (rR - rL) + 0.01):
                        bad.append("%s: the badge on %s isn't right below its role icon" % (s["id"], top))
    ok(n_badges > 0 and not bad, "every badge sits inside its group frame, right below the role icon (%d badges) %s"
       % (n_badges, bad[:5]))

    # The panels' rows stay inside the window
    bad = []
    for s in screens:
        if "details" not in s["id"]:
            continue
        root = next((n for n in s["nodes"] if n["t"] == "frame" and n["name"] == "AllSetDetailsPanel"), None)
        if not root:
            continue
        # A panel taller than the screen scrolls: its scroll frame clips
        # what is below it, so only what shows in it counts
        scroll = next((n for n in s["nodes"] if n["t"] == "frame" and n["name"] == root["name"] + ".scroll"), None)
        for n in s["nodes"]:
            if n.get("rect") and n["name"].startswith(root["name"] + ".scroll") and n["t"] in ("text", "tex", "fill"):
                if scroll and scroll.get("rect") and n["rect"][3] <= scroll["rect"][1]:
                    continue
                if not _inside(n["rect"], root["rect"], 1):
                    bad.append("%s: %s %s" % (s["id"], n["name"].rsplit(".", 1)[-1], _plain(n.get("text") or "")))
    ok(not bad, "everything in a panel stays inside its window %s" % bad[:5])

    # Everything shown has a place on screen, and AllSet's own textures are files it ships
    bad = sorted({"%s: %s" % (s["id"], n["name"]) for s in screens for n in s["nodes"]
                  if n.get("unplaced") and n["t"] in ("text", "tex", "fill")})
    ok(not bad, "everything shown has a place on screen %s" % bad[:5])
    root = os.path.dirname(HERE)
    missing = sorted({n["tex"] for s in screens for n in s["nodes"] if n["t"] == "tex" and MEDIA in str(n.get("tex")).lower()
                      and not os.path.exists(os.path.join(root, "Media", n["tex"].split("\\")[-1] + ".tga"))})
    ok(not missing, "every texture of AllSet's own is a file in Media %s" % missing)
