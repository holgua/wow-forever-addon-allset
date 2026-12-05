"""The visual tests: every screen AllSet draws, opened in the test client with its anchors recorded (tests/visual.lua),
checked for what a player would see wrong (text over text, slots over each other, a bar that doesn't match its number,
"-0%" or "nil" in a text, the 3D character reloaded while it shows), and written to tests/visual/out/screens.json for
tests/visual_report.py to draw and compare with the golden pictures.

tests/areas/screens.py runs this with the harness's names: run(globals()). It needs nothing but lupa.
"""
import json
import os
import re
import subprocess

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "visual", "out")

# Textures AllSet ships: each must be a file in Media/
MEDIA = "interface\\addons\\allset\\media\\"


def run(ns):
    World, party, LEAD, check = ns["World"], ns["party"], ns["LEAD"], ns["check"]
    screens, results = [], []

    def ok(cond, name):
        results.append({"ok": bool(cond), "name": name})
        check(cond, "visual: " + name)

    def dump(w, viewer, root):
        g = w.g(viewer)
        return json.loads(g.DUMP_JSON(root))

    def add(sid, title, nodes, viewer=None):
        screens.append({"id": sid, "title": title, "nodes": nodes})
        return nodes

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
    p[1]["talent_tabs"] = [(11650, "Arms", 132355), (11657, "Fury", 132347), (11670, "Protection", 134952)]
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
    w = World(p)
    w.fire("Borin Stonehand", "TRAINER_SHOW")
    w.clients["Cira Moonwhisper"].execute("""
        PR.SetSetting("trainer", { [UnitGUID("player")] = { at = time(), level = 16, spells = {
            { name = "Rejuvenation", rank = "Rank 3", level = 16, cost = 1800, icon = 136081 },
            { name = "Healing Touch", rank = "Rank 4", level = 18, cost = 2000, icon = 136041 },
            { name = "Entangling Roots", rank = "Rank 2", level = 18, cost = 2000 },
            { name = "Thorns", rank = "Rank 3", level = 24, cost = 3000 } } } })""")
    settle(w, [LEAD, "Borin Stonehand", "Cira Moonwhisper"])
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

    add("party-group-frames", "Group frames: a party of 5 after a check (you, has AllSet, not ready, no AllSet, offline), "
        "each badge round, right below the role icon", unit_frames(w, LEAD))

    def details(w, viewer, member, how="panel"):
        g = w.g(viewer)
        g.NOW = w.now
        if how == "minimap":
            mb = g.PR.MinimapButton()
            mb.sc.OnClick(mb, "LeftButton")
        else:
            g.PR.ShowDetailsPanel(w.guid(member))
        w.run(3)                        # what the panel asks for arrives, and it redraws
        g.NOW = w.now
        g.PR.RefreshDetailsPanel()
        return dump(w, viewer, g.AllSetDetailsPanel)

    add("party-details-own", "Details panel: your own (Arin, paladin level 21), opened from the minimap button",
        details(w, LEAD, LEAD, "minimap"))
    add("party-details-borin", "Details panel: Borin (warrior, no mana: no Drinks or Good mana potions; class trainer visited "
        "at his level, 2 spells left)",
        details(w, LEAD, "Borin Stonehand"))
    add("party-details-cira", "Details panel: Cira (druid, worn gear, full bags, 2 unspent talent points, spells came in "
        "after her last class trainer visit)",
        details(w, LEAD, "Cira Moonwhisper"))
    add("party-details-dax", "Details panel: Dax, who has no AllSet", details(w, LEAD, "Dax Ironfoot"))
    add("party-details-eli", "Details panel: Eli, offline", details(w, LEAD, "Eli Dawnshade"))

    # Tooltips: the bars of Borin's panel (their lists arrive on hover), the wear & tear row, slots of Cira's
    details(w, LEAD, "Borin Stonehand")
    rows = dict(g.DEBUG_PANEL("AllSetDetailsPanel").rows.items())
    for row, sid in (("Bags/Bags", "bags"), ("Bags/Reagent Bag", "reagent-bag"), ("Consumables/Buff food", "buff-food"),
                     ("Consumables/Plain food", "plain-food"), ("Consumables/Good health potions", "health-potions")):
        if row not in rows:
            ok(False, "the details panel has a %s row to hover" % row)
            continue
        g.DEBUG_HOVER(row, "bar", "AllSetDetailsPanel", True)
        w.run(2)
        w.details(LEAD)
        add("tooltip-" + sid, "Tooltip: Borin's %s bar" % row.split("/")[1], tooltip(w, LEAD))
        g.GameTooltip.Hide(g.GameTooltip)
    details(w, LEAD, "Borin Stonehand")
    # AddOns (Holger's pick C, 4 Dec 2026): the Required bar and the Others count, each with a tooltip
    for row, part, sid, what in (("AddOns/Required", "bar", "addons-required", "Required bar, each required add-on"),
                                 ("AddOns/Others", 0, "addons-others", "Others row, each other add-on's version")):
        details(w, LEAD, "Borin Stonehand")
        if g.DEBUG_HOVER(row, part, "AllSetDetailsPanel", True) is None:
            ok(False, "the details panel's %s row has a tooltip" % row)
        else:
            add("tooltip-" + sid, "Tooltip: Borin's AddOns %s" % what, tooltip(w, LEAD))
        g.GameTooltip.Hide(g.GameTooltip)
    # The bag window (Holger, 4 Dec 2026): a click on Borin's Bags row, then on his Reagent Bag row
    details(w, LEAD, "Borin Stonehand")
    for row, sid, what in (("Bags/Bags", "bags", "Bags"), ("Bags/Reagent Bag", "reagent-bag", "Reagent Bag")):
        ok(g.DEBUG_CLICK(row, "bar"), "the details panel's %s row takes a click" % row)
        w.run(3)
        g.NOW = w.now
        g.PR.RefreshDetailsPanel()
        bags = g.DEBUG_BAGS()
        ok(bags.shown and bags.status is False, "the bag window shows Borin's %s once they are here" % what)
        add("party-bag-window-" + sid, "Bag window: Borin's %s, opened by a click on its row" % what,
            dump(w, LEAD, g.AllSetDetailsPanel) + dump(w, LEAD, g.AllSetBagWindow))
    g.PR.bagWindow.Hide(g.PR.bagWindow)
    # The talent window (Holger's pick A, 4 Dec 2026): a click on Borin's Unspent talent points row
    details(w, LEAD, "Borin Stonehand")
    w.run(3)
    details(w, LEAD, "Borin Stonehand")
    ok(g.DEBUG_CLICK("Talents/Unspent talent points", 0), "the details panel's Unspent talent points row takes a click")
    w.run(3)
    g.NOW = w.now
    g.PR.RefreshDetailsPanel()
    tw = g.DEBUG_TALENTS()
    ok(tw.shown and tw.status is False and list(tw.trees.values()) == ["Arms 8", "Fury 3", "Protection 0"],
       "the talent window shows Borin's three trees %r" % list(tw.trees.values()))
    add("party-talent-window", "Talent window: Borin's talent trees, opened by a click on Unspent talent points",
        dump(w, LEAD, g.AllSetDetailsPanel) + dump(w, LEAD, g.AllSetTalentWindow))
    g.PR.talentWindow.Hide(g.PR.talentWindow)
    # Weapon skills (Holger's pick B, 4 Dec 2026): Borin's missing weapons by weapon master, then the learned ones
    details(w, LEAD, "Borin Stonehand")
    if g.DEBUG_HOVER("Talents/Weapon skills", "bar", "AllSetDetailsPanel", True) is None:
        ok(False, "the details panel's Weapon skills row has a tooltip")
    else:
        add("tooltip-weapon-skills", "Tooltip: Borin's Weapon skills bar (where to learn the missing ones)", tooltip(w, LEAD))
    g.GameTooltip.Hide(g.GameTooltip)
    details(w, LEAD, "Cira Moonwhisper")
    # Every row's tooltip on the whole row (Holger, 4 Dec 2026, as Condition's already was): from the key's left edge
    # across the gap to the value's or bar's right edge, and as tall as the key and the value
    hovers = json.loads(g.ENC(g.ROW_HOVERS("AllSetDetailsPanel")))
    bad = []
    for r in hovers:
        h, parts = r.get("hover"), [x for x in (r.get("keyRect"), r.get("value"), r.get("bar")) if x]
        if not h or not all(_inside(x, h) for x in parts) or not parts or abs(h[0] - r["keyRect"][0]) > 0.5:
            bad.append("%s/%s: %r over %r" % (r["path"], r["key"], h, parts))
    paths = {r["path"] + "/" + r["key"] for r in hovers}
    ok(not bad and {"Talents/Spells to learn", "Talents/Unspent talent points", "Equipment/Condition"} <= paths,
       "every row's tooltip is on the whole row, key, gap and value (%d rows) %s" % (len(hovers), bad[:3]))
    g.DEBUG_HOVER("Talents/Spells to learn", 0, "AllSetDetailsPanel", True)
    w.run(2)
    w.details(LEAD)
    add("tooltip-spells-to-learn", "Tooltip: Cira's Spells to learn (new since her last class trainer visit, left at it)",
        tooltip(w, LEAD))
    g.GameTooltip.Hide(g.GameTooltip)
    details(w, LEAD, "Cira Moonwhisper")
    g.DEBUG_HOVER("Equipment/Condition", 0, "AllSetDetailsPanel", True)
    add("tooltip-wear-total", "Tooltip: Cira's Condition row", tooltip(w, LEAD))
    g.GameTooltip.Hide(g.GameTooltip)
    # With Shift held: the age share and age limit charts, every rarity Poor to Legendary
    w.clients[LEAD].execute("SHIFT_DOWN = true")
    g.DEBUG_HOVER("Equipment/Condition", 0, "AllSetDetailsPanel", True)
    add("tooltip-wear-charts", "Tooltip: Cira's Condition row with Shift held, the age share and age limit charts",
        tooltip(w, LEAD))
    g.GameTooltip.Hide(g.GameTooltip)
    w.clients[LEAD].execute("SHIFT_DOWN = false")
    g.PR.RefreshDetailsPanel()
    doll_row = next(k for k, v in g.DEBUG_PANEL("AllSetDetailsPanel").rows.items() if v == "doll")
    cells = _cells(g)

    def hover_cell(i):
        t = g.DEBUG_HOVER(doll_row, -i, "AllSetDetailsPanel", True)
        return list(t.lines.values()) if t else []

    # Each slot's bar is as full as the wear & tear its tooltip says: both what is left, 100% new, 0% worn out
    bad, n_slots = [], 0
    for i, cell in enumerate(cells, 1):
        if not cell.shown:
            continue
        lines = hover_cell(i)
        g.GameTooltip.Hide(g.GameTooltip)
        n_slots += 1
        wear = next((int(m.group(1)) for l in lines for m in [re.match(r"Condition  (\d+)%$", l)] if m), None)
        track_w = (g.RAW(cell, "h") or 0) - 2           # the bar runs up the slot's side, as tall as the slot
        fill = (g.RAW(cell.fill, "h") or 0) if cell.fill.shown else 0
        slot = lines[0] if lines else "slot %d" % i
        if wear is None:
            if fill:
                bad.append("%s: a bar, but no wear & tear in its tooltip" % slot)
        elif abs(fill / track_w * 100 - wear) > 1.5:
            bad.append("%s: bar %.0f%% full, tooltip says wear & tear %d%%" % (slot, fill / track_w * 100, wear))
    ok(n_slots == 19 and not bad, "each of the 19 paper doll slots' bars is as full as the wear & tear in its tooltip %s" % bad)
    for i, cell in enumerate(cells, 1):
        lines = hover_cell(i)
        for name, sid, what in (("Chest", "chest", "worn chest"), ("Legs", "legs", "empty legs slot, counted as 0%")):
            if lines and lines[0] == name:
                add("tooltip-slot-" + sid, "Tooltip: Cira's %s" % what, tooltip(w, LEAD))
        g.GameTooltip.Hide(g.GameTooltip)

    details(w, LEAD, LEAD, "minimap")
    g.PR.RefreshDetailsPanel()
    doll_row = next(k for k, v in g.DEBUG_PANEL("AllSetDetailsPanel").rows.items() if v == "doll")
    for i, cell in enumerate(_cells(g), 1):
        lines = hover_cell(i)
        if lines and lines[0] == "Head":
            add("tooltip-slot-head-new", "Tooltip: your head slot, a new item at full durability", tooltip(w, LEAD))
        if lines and lines[0] == "Ranged":
            add("tooltip-slot-ranged-cant-use", "Tooltip: your Ranged slot: a Paladin has no ranged weapon to learn",
                tooltip(w, LEAD))
        if lines and lines[0] == "Finger 1":
            add("tooltip-slot-finger-no-durability", "Tooltip: your Finger 1, a ring: no durability, so age only",
                tooltip(w, LEAD))
        g.GameTooltip.Hide(g.GameTooltip)

    # The debug panel, the minimap button and the character window with AllSet's tab and button
    g.PR.ShowDebugPanel(w.guid(LEAD))
    g.PR.RefreshDebugPanel()
    add("party-debug-own", "Debug panel: your own (/allset debug), the Player tab", dump(w, LEAD, g.AllSetDebugPanel))
    g.DEBUG_TAB("Cache")
    g.PR.RefreshDebugPanel()
    add("party-debug-cache", "Debug panel: the Cache tab (Summary, the Group table, Unknown values, Reads and writes)",
        dump(w, LEAD, g.AllSetDebugPanel))
    t = g.DEBUG_CELL_HOVER("Cira Moonwhisper", "Equipment", None, True)
    ok(t is not None and list(t.lines.values())[0] == "Cira Moonwhisper · equipment",
       "debug panel: a Group table cell has a tooltip with that player's entry")
    add("tooltip-group-table-cell", "Tooltip: Cira's equipment cell in the Group table", tooltip(w, LEAD))
    g.GameTooltip.Hide(g.GameTooltip)
    g.DEBUG_TAB("Network")
    g.PR.RefreshDebugPanel()
    add("party-debug-network", "Debug panel: the Network tab (Now, Last check, Traffic, Messages)",
        dump(w, LEAD, g.AllSetDebugPanel))
    g.DEBUG_TAB("Settings")
    g.PR.RefreshDebugPanel()
    add("party-debug-settings", "Debug panel: the Settings tab (the saved file, then each part's keys)",
        dump(w, LEAD, g.AllSetDebugPanel))
    # A fixed changelog, so the picture doesn't change with every release (which writes Changelog.lua anew)
    real_changelog = g.PR.CHANGELOG
    c.execute("""PR.CHANGELOG = {
        { "0.12-alpha", { { "Bag window.", "Click a Bags row in the details panel: a bag window opens beside it with that player's bags, every slot in order." },
                          { "", "Every check now carries one more fingerprint, about 0.7 KB more per check in a raid of 40." } } },
        { "0.11-alpha", { { "Potion rows that say what they count.", "Only potions strong enough to matter count." } } },
        { "0.10-alpha", { { "", "No change for players." } } } }
        for i = 9, 1, -1 do PR.CHANGELOG[#PR.CHANGELOG + 1] = { "0." .. i .. "-alpha", { { "", "Version " .. i .. "." } } } end""")
    g.DEBUG_TAB("Changelog")
    g.PR.RefreshDebugPanel()
    add("party-debug-changelog", "Debug panel: the Changelog tab (the newest version open, the others closed)",
        dump(w, LEAD, g.AllSetDebugPanel))
    g.PR.CHANGELOG = real_changelog
    g.DEBUG_TAB("Player")
    g.AllSetDebugPanel.Hide(g.AllSetDebugPanel)
    add("minimap-button", "Minimap button", dump(w, LEAD, g.AllSetMinimapButton))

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
    tab = g.PR.CharacterTab()
    ok(tab is not None and c.eval("AllSetCharacterTab:IsVisible()")
       and c.eval("AllSetCharacterTab.rel == CharacterFrame.ModeTabs.Tabs[6]"),
       "character window: AllSet's side tab shown, below the last of Forever's six side tabs")
    tab.sc.OnClick(tab, "LeftButton")
    g.TICK()
    add("character-window-open", "Character window: AllSet's tab clicked, your details panel right of the side tabs, "
        "the tab lit", dump(w, LEAD, g.CharacterFrame) + dump(w, LEAD, g.AllSetDetailsPanel))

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
    pp[0].update(record=True, window=True, lua=pawn_lua)
    pp[0]["equipped"] = {1: 24, 5: 27, 11: 22, 16: 30}
    pp[0]["contents"] = {0: {1: [60001, 1], 2: [60006, 1]}}
    wpw = World(pp)
    settle(wpw, [LEAD, pp[1]["name"]])
    gp = wpw.g(LEAD)
    add("pawn-details-own", "Details panel: Pawn upgrades in your bags, a ring for Finger 1 and a one-handed weapon for "
        "the empty Off Hand", details(wpw, LEAD, LEAD, "minimap"))
    gp.PR.RefreshDetailsPanel()
    pawn_doll = next(k for k, v in gp.DEBUG_PANEL("AllSetDetailsPanel").rows.items() if v == "doll")
    arrows = []
    for i, cell in enumerate(_cells(gp), 1):
        t = gp.DEBUG_HOVER(pawn_doll, -i, "AllSetDetailsPanel", True)
        lines = list(t.lines.values()) if t else []
        if cell.shown and cell.arrow.shown and lines:
            arrows.append(lines[0])
        if lines and lines[0] == "Off Hand":
            add("tooltip-slot-off-hand-upgrade", "Tooltip: your empty Off Hand slot, with a Pawn upgrade in the bags",
                tooltip(wpw, LEAD))
        gp.GameTooltip.Hide(gp.GameTooltip)
    ok(sorted(arrows) == ["Finger 1", "Off Hand"], "Pawn's arrow on Finger 1 and on the empty Off Hand slot %s" % arrows)

    # /allset selftest in the test client: everything passes; with AllSet's tab or button gone it says so
    def selftest():
        n = len(g.PRINTS)
        w.slash(LEAD, "selftest")
        w.run(8)
        out = [l.split(": ", 1)[1] for l in list(g.PRINTS.values())[n:]]
        print("\n".join(out)) if os.environ.get("SELFTEST_PRINT") else None
        return out
    g.PR.HideDetailsPanel()
    lines = selftest()
    fails = [l for l in lines if "Fail" in l]
    ok(len(lines) > 8 and lines[-1].endswith(" 0 failed.") and not fails,
       "/allset selftest: every check passes on the test client's screens %s" % (fails or lines[-1:]))
    ok(len(list(g.GAME_WINDOW_CALLS.values())) == 0,
       "/allset selftest: never opens or closes the game's windows itself (that taints them) %r"
       % list(g.GAME_WINDOW_CALLS.values()))
    lines = selftest()
    ok(g.PR.CharacterButton() is None and not any("character sheet" in l for l in lines),
       "/allset selftest: no character sheet button by default, none checked")
    ok(any("Pass" in l and "AllSet's side tab below the last of 6 side tabs" in l for l in lines),
       "/allset selftest: finds Forever's six side tabs (Frames, not Buttons) and AllSet's tab below them %r"
       % [l for l in lines if "side tab" in l])
    lines0 = lines
    ok(any("Pass" in l and "Badges: on 5 group frames, each inside its frame below the role icon, no mouse" in l for l in lines),
       "/allset selftest: a badge on each of the 5 group frames, below the role icon, no mouse %r"
       % [l for l in lines if "Badges" in l])
    ok(any("Pass" in l and "Weapon skills: the game says you know 2 of your class's 7 weapons" in l for l in lines),
       "/allset selftest: reads your weapon skills %r" % [l for l in lines if "Weapon" in l])
    ok(any("Pass" in l and "AllSet's side tab as big as the game's (44 x 50)" in l for l in lines),
       "/allset selftest: AllSet's side tab as big as Forever's %r" % [l for l in lines if "side tab" in l])
    tab = g.PR.CharacterTab()
    tab.Hide(tab)
    lines = selftest()
    tab.Show(tab)
    ok(any("Fail" in l and "AllSet's side tab not shown (6 side tabs found)" in l for l in lines)
       and lines[-1].endswith(" 1 failed."),
       "/allset selftest: a missing side tab is a failure %s" % [l for l in lines if "Fail" in l])
    # The 32 px tab of 0.96-alpha and before, smaller than Forever's (Holger's screenshot, 4 Dec 2026), fails
    c.execute("AllSetCharacterTab:SetSize(32, 32)")
    lines = selftest()
    open_character()
    c.execute("AllSetCharacterTab:SetSize(44, 50)")
    ok(any("Fail" in l and "AllSet's side tab 32 x 32, the game's 44 x 50" in l for l in lines),
       "/allset selftest: a side tab smaller than Forever's is a failure %s" % [l for l in lines if "Fail" in l])
    ok(any("Pass" in l and "AllSet's side tab lit keeps its icon visible" in l for l in lines0),
       "/allset selftest: AllSet's side tab lit keeps its icon visible %r" % [l for l in lines0 if "lit" in l])
    # The lit look of 0.97-alpha and before: CheckButtonHilight as a plain checked texture, a black square with a yellow
    # edge over the icon while the panel was open (Holger's screenshot, 4 Dec 2026), fails
    c.execute("AllSetCharacterTab:SetCheckedTexture('Interface\\\\Buttons\\\\CheckButtonHilight');"
              "AllSetCharacterTab.checkedTex = AllSetCharacterTab:CreateTexture(nil, 'ARTWORK')")
    lines = selftest()
    open_character()
    c.execute("AllSetCharacterTab:SetCheckedTexture(nil)")
    ok(any("Fail" in l and "AllSet's side tab lit covers its icon" in l for l in lines),
       "/allset selftest: a lit look laid over the icon is a failure %s" % [l for l in lines if "Fail" in l])
    c.execute("AllSetCharacterTab:ClearAllPoints(); AllSetCharacterTab:SetPoint('TOPLEFT', CharacterFrame.ModeTabs.Tabs[5], "
              "'TOPLEFT', 0, 0)")
    lines = selftest()
    open_character()
    ok(any("Fail" in l and "AllSet's side tab not below the last of 6 side tabs" in l for l in lines),
       "/allset selftest: AllSet's tab over a side tab is a failure %s" % [l for l in lines if "Fail" in l])
    # The character window closed: it asks the player to open it and waits; opened, it looks at it
    g.CharacterFrame.Hide(g.CharacterFrame)
    n = len(g.PRINTS)
    w.slash(LEAD, "selftest")
    w.run(3)
    asked = [l for l in list(g.PRINTS.values())[n:] if "Open your character window (C)" in l]
    open_character()
    w.run(8)
    out = list(g.PRINTS.values())[n:]
    ok(asked and any("Pass" in l and "AllSet's side tab" in l for l in out)
       and out[-1].endswith(" 0 failed.") and len(list(g.GAME_WINDOW_CALLS.values())) == 0,
       "/allset selftest: asks you to open the character window, waits, then checks it %r" % out[-3:])
    # Never opened: after 20 s it goes on without it
    g.CharacterFrame.Hide(g.CharacterFrame)
    n = len(g.PRINTS)
    w.slash(LEAD, "selftest")
    w.run(30)
    out = list(g.PRINTS.values())[n:]
    ok(any("Character window: not opened within 20 s, not looked at" in l for l in out) and out[-1].endswith(" 0 failed."),
       "/allset selftest: the character window not opened: not looked at, the rest goes on %r" % out[-3:])
    g.CharacterFrame.Show(g.CharacterFrame)
    c.execute("PR.Slash('selftest')")
    c.execute("PR.Slash('selftest')")
    ok(list(g.PRINTS.values())[-1].endswith("The self-test is still running."), "/allset selftest: one at a time")
    w.run(8)
    g.COMBAT = True
    n_ = len(g.PRINTS)
    w.slash(LEAD, "selftest")
    ok(len(g.PRINTS) == n_ + 1 and "No self-test in combat" in list(g.PRINTS.values())[-1], "/allset selftest: none in combat")
    g.COMBAT = False

    # The 3D character: drawn once, never hidden for a moment while the panel redraws (the game reloads the model
    # each time it shows again: a black frame)
    details(w, LEAD, LEAD, "minimap")
    model = c.eval("(function() for _, f in ipairs(AllSetDetailsPanel.content.frames or {}) do "
                   "if rawget(f, \"character\") then return f.character end end end)()")
    if model is None:
        ok(False, "the details panel shows your character in 3D")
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
    # here, his panel looks exactly as it did, the rows held, never "Checking..."
    g.PR.HideDetailsPanel()
    before = details(w, LEAD, "Borin Stonehand")
    B = w.guid("Borin Stonehand")
    fps = dict(x.split("=", 1) for x in w.g("Borin Stonehand").PR.OwnFingerprints().split(",") if x)
    for i, item in enumerate(("equipment", "space", "food", "bagList", "foodList")):
        fps[item] = "newer%d" % i
    g.PR.OnFingerprints(B, c.table_from(fps), True)
    g.NOW = w.now
    g.PR.RefreshDetailsPanel()
    pending = dump(w, LEAD, g.AllSetDetailsPanel)
    ok(g.PR.RowStatus(B, "equipment") == "pending" and pending == before
       and not any("Checking..." in (n.get("text") or "") for n in pending),
       "a newer row on its way: the details panel shows the rows held, exactly as before")
    add("party-details-borin-newer-on-its-way",
        "Details panel: Borin while his new equipment, bags and food are on their way (the rows held, unchanged)",
        pending)
    g.PR.HideDetailsPanel()

    # ------------------------------------------------------------------------------------------------------------
    # A raid of 40: the group frames in columns, the details panel with two columns of side tabs
    classes = ["WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID"]
    raid = [dict(name="Raider%02d Testname" % (i + 1), cls=classes[i % 9], addon=i % 7 != 3, role="DAMAGER",
                 level=20 + i % 5, map="Westfall") for i in range(40)]
    raid[0].update(record=True, window=True)
    wr = World(raid, raid=True)
    lead_r = raid[0]["name"]
    settle(wr, [lead_r])
    add("raid-group-frames", "Group frames: a raid of 40 after a check", unit_frames(wr, lead_r))
    add("raid-details-own", "Details panel in a raid of 40: two columns of side tabs", details(wr, lead_r, lead_r, "minimap"))
    gr = wr.g(lead_r)
    gr.PR.HideDetailsPanel()
    gr.PR.ShowDebugPanel(wr.guid(lead_r))
    gr.DEBUG_TAB("Cache")
    gr.NOW = wr.now
    gr.PR.RefreshDebugPanel()
    add("raid-debug-cache", "Debug panel in a raid of 40: the Cache tab, a line per player in the Group table",
        dump(wr, lead_r, gr.AllSetDebugPanel))
    gr.DEBUG_TAB("Player")
    gr.AllSetDebugPanel.Hide(gr.AllSetDebugPanel)

    # ------------------------------------------------------------------------------------------------------------
    # Alone, on a client without the game's window template: the panel's own dark frame
    solo = [dict(name="Solo Wanderer", cls="MAGE", addon=True, role="DAMAGER", level=12, map="Elwynn Forest", record=True)]
    ws = World(solo)
    settle(ws, [solo[0]["name"]])
    add("solo-details-plain", "Details panel alone, without the game's window template (no side tabs)",
        details(ws, solo[0]["name"], solo[0]["name"], "minimap"))

    # The slot buttons with no frame found behind them and no slot atlas (0.75 to 0.90-alpha on Forever: it looked only
    # on the button and drew the grey retail frames, Holger's screenshot, 4 Dec 2026): the self-test says so
    bare = [dict(name="Bare Slots", cls="MAGE", addon=True, role="DAMAGER", level=12, map="Elwynn Forest", record=True,
                 window=True, slot_frames="bare")]
    wb = World(bare)
    settle(wb, [bare[0]["name"]])
    gb = wb.g(bare[0]["name"])
    n = len(gb.PRINTS)
    wb.slash(bare[0]["name"], "selftest")
    wb.run(30)
    out = [l.split(": ", 1)[1] for l in list(gb.PRINTS.values())[n:]]
    ok(any("Fail" in l and "Equipment slots: 19 in the grey retail frame, not the character window's: Head, Neck" in l
           for l in out),
       "/allset selftest: slots in the grey retail frame on a game with its own slot buttons are a failure %s"
       % [l for l in out if "Equipment slots" in l])
    ok(any("Pass" in l and "Equipment slots: 19 in the character window's frame" in l for l in lines),
       "/allset selftest: Forever's slot frames read from the game pass %s" % [l for l in lines if "Equipment slots" in l])

    _checks(screens, ok)
    os.makedirs(OUT, exist_ok=True)
    try:
        commit = subprocess.run(["git", "-C", HERE, "log", "-1", "--format=%h %s"], capture_output=True, text=True).stdout.strip()
    except OSError:
        commit = ""
    with open(os.path.join(OUT, "screens.json"), "w") as f:
        json.dump({"commit": commit, "screens": screens, "checks": results}, f)


def _cells(g):
    """The paper doll's slots in the open details panel"""
    f = g.AllSetDetailsPanel
    for i in range(1, f.drawnCount + 1):
        d = f.drawn[i]
        if d.kind == "row" and g.RAW(d.obj, "doll") and d.obj.doll.shown:
            return list(d.obj.dollCells.values())
    return []


# --------------------------------------------------------------------------------------------------------------------
# The checks on every screen
TEXT_FAULTS = [
    (re.compile(r"(?<![\w.])-0(?:[.,]0+)?(?![.,]?\d)"), "a minus zero"),
    (re.compile(r"\bnil\b"), "nil"),
    (re.compile(r"\b(?:nan|NaN|inf|-?inf|1\.#IND|1\.#INF)\b"), "a number that isn't one"),
    (re.compile(r"table: 0x|function: 0x"), "a Lua value"),
    (re.compile(r"%[-+#0-9.]*[dsfgiqx]"), "a format code left in"),
    (re.compile(r"\.\.\.|…"), "an ellipsis"),
]


def _plain(t):
    return re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", t)


def _overlap(a, b, slack=0.5):
    return min(a[2], b[2]) - max(a[0], b[0]) > slack and min(a[3], b[3]) - max(a[1], b[1]) > slack


def _inside(a, b, slack=0.5):
    return a[0] >= b[0] - slack and a[1] >= b[1] - slack and a[2] <= b[2] + slack and a[3] <= b[3] + slack


def _checks(screens, ok):
    texts = sum(1 for s in screens for n in s["nodes"] if n["t"] == "text")
    bad = []
    for s in screens:
        for n in s["nodes"]:
            if n["t"] != "text":
                continue
            t = _plain(n["text"])
            for rx, what in TEXT_FAULTS:
                if what == "an ellipsis" and t.strip() == "Checking...":
                    continue        # a progress marker, not text cut short
                if rx.search(t):
                    bad.append("%s: %s in %r" % (s["id"], what, t))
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
            share = (v - lo) / (hi - lo) if hi != lo else 0
            t = _plain(label["text"])
            m1 = re.fullmatch(r"(\d+) / (\d+) free", t)
            m2 = re.fullmatch(r"(\d+) left", t)
            m3 = re.fullmatch(r"(\d+)%(?: left)?", t)
            m4 = re.fullmatch(r"(\d+) / (\d+)", t)          # AddOns' Required: loaded of all required
            if m1:
                free, total = int(m1.group(1)), int(m1.group(2))
                want = (total - free) / total if total else 0
            elif m2:
                want = min(int(m2.group(1)), hi) / hi if hi else 0
            elif m3:
                want = int(m3.group(1)) / 100
            elif m4:
                want = int(m4.group(1)) / int(m4.group(2)) if int(m4.group(2)) else 0
            elif t == "None" or t.isdigit():                # AddOns' Others: no target, always a full grey bar
                want = 1
            else:
                bad.append("%s: no rule for a bar reading %r" % (s["id"], t))
                continue
            if abs(share - want) > 0.015:
                bad.append("%s: %r on a bar %.0f%% full (expected %.0f%%)" % (s["id"], t, share * 100, want * 100))
    ok(n_bars > 0 and not bad, "every bar is as full as the number on it says (%d bars) %s" % (n_bars, bad[:5]))

    # No text over another text
    bad = []
    for s in screens:
        ts = [n for n in s["nodes"] if n["t"] == "text" and n.get("rect") and _plain(n["text"]).strip()]
        for i, a in enumerate(ts):
            for b in ts[i + 1:]:
                if _overlap(a["rect"], b["rect"], 1):
                    bad.append("%s: %r over %r" % (s["id"], _plain(a["text"]), _plain(b["text"])))
    ok(not bad, "no text overlaps another text %s" % bad[:5])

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

    # The paper doll's slot frames (the game's art around each slot) don't run into another slot
    bad = []
    for s in screens:
        arts = [n for n in s["nodes"] if n["t"] == "tex" and n.get("rect") and "paperdoll-parts" in str(n.get("tex")).lower()]
        for a in arts:
            owner = a["name"].rsplit(".", 1)[0]
            for b in arts:
                if b is a or b["name"].rsplit(".", 1)[0] == owner:
                    continue
                # the art of two slots may touch, but not reach over the other slot's item button
                cell_b = next((n for n in s["nodes"] if n["t"] == "frame" and n["name"] == b["name"].rsplit(".", 1)[0]), None)
                if cell_b and _overlap(a["rect"], cell_b["rect"], 4):       # the game's own art overlaps by 3
                    bad.append("%s: the frame of %s reaches over %s" % (s["id"], owner.rsplit(".", 1)[-1], cell_b["name"].rsplit(".", 1)[-1]))
    ok(not bad, "no slot's frame art reaches over another slot %s" % sorted(set(bad))[:5])

    # A tooltip's scale lies over its empty lines, not over its text
    bad = []
    for s in screens:
        if not s["id"].startswith("tooltip-"):
            continue
        lines = [n for n in s["nodes"] if n["t"] == "text" and n["name"].startswith("GameTooltip.line")]
        other = [n for n in s["nodes"] if n.get("rect") and not n["name"].startswith("GameTooltip.line") and n["t"] != "tooltip"]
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
                    if not (T <= rB + 0.01 and abs((L + R) / 2 - (rL + rR) / 2) < 0.5 and (R - L) <= (rR - rL) + 0.01):
                        bad.append("%s: the badge on %s isn't right below its role icon" % (s["id"], top))
    ok(n_badges > 0 and not bad, "every badge sits inside its group frame, right below the role icon (%d badges) %s"
       % (n_badges, bad[:5]))

    # The panels' rows stay inside the window
    bad = []
    for s in screens:
        if "details" not in s["id"] and "debug" not in s["id"]:
            continue
        root = next((n for n in s["nodes"] if n["t"] == "frame" and n["name"] in ("AllSetDetailsPanel", "AllSetDebugPanel")), None)
        if not root:
            continue
        # A panel taller than the screen scrolls (the debug panel's Cache tab in a raid of 40): its scroll frame clips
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
