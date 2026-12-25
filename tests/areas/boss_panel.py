"""The boss window (BossPanel.lua): a click on a boss of the Dungeons tab's side panel opens it where the quest panel opens,
never both; the banner with the boss's name and model, the level it needs and the party's on the strip, its story, fight and
place from an add-on of their own that the first click loads, its drops with who each is for

Run alone: python tests/run_tests.py boss_panel   (the harness: tests/harness.py)
"""
import json

from harness import *  # noqa: F401,F403

# Holger, 23 Dec 2026 (refine/boss-window/brief.md in the project files): "i want them clickable like the quests and show a
# boss panel/window similar in look and style like the quest panel/window"; "make sure that the boss panel and the quest
# panel never show at the same time, its either/or".


def world(members=None):
    w = World(members or party())
    for n in w.clients:
        w.fire(n, "PLAYER_ENTERING_WORLD", True, False)
    w.check(LEAD); w.settle(); w.run(70)
    dungeon_names(w.clients[LEAD])
    w.g(LEAD).PR.Slash("dungeons")
    play(w, LEAD, 1)
    return w, w.g(LEAD), w.g(LEAD).PR


def click(line):
    line.click.sc.OnClick(line.click, "LeftButton")


def line_of(g_, place):
    """The line of the side panel that shows the boss at that place of the dungeon's list (the lines go by difficulty, the
    places by the dungeon's file)"""
    return next(l for l in g_.PR.DungeonDetailsDrawn().bosses.values() if l.shown and l.click.boss == place)


def select(g, name):
    t = g.PR.DungeonPanelTiles()[name]
    t.sc.OnClick(t, "LeftButton")


def plain(fs):
    return re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", fs.GetText(fs) or "")


def rows(bp):
    return [r for r in bp.plate.rows.values() if r.shown] if bp.plate.shown else []


def drops(bp):
    """(name and slot, who it is for, chance) of each drop drawn"""
    return [(plain(r.text), plain(r.who), plain(r.chance)) for r in rows(bp)]


def told(bp):
    """(heading, text) of each text drawn, from the top"""
    return [(plain(t.head), plain(t.body)) for t in bp.sheet.texts.values() if t.head.shown and t.body.shown]


def hide(frame):
    """Hidden as the game does it, which runs its OnHide (the fake client's Hide doesn't)"""
    frame.Hide(frame)
    frame.sc.OnHide(frame)


def y_of(r):
    return -list(r.GetPoint(r))[4]


w, g, PR = world()
f, bp, qp = g.AllSetDungeonPanel, g.AllSetBossPanel, g.AllSetQuestPanel
lua = w.clients[LEAD]
side = PR.DungeonDetailsDrawn
select(g, "The Deadmines")
play(w, LEAD, 1)
vc = next(d for d in PR.DUNGEON_RANGES.values() if d.name == "The Deadmines")

# ---------------------------------------------------------------------------------------------------------------------
# Unit: the level any boss needs (DungeonRating.lua), who an item is for (GameData.lua)
# ---------------------------------------------------------------------------------------------------------------------
wrong, harder = [], []
ps = PR.DungeonPanelPlayers()
for d in PR.DUNGEON_RANGES.values():
    ch = PR.DungeonChart(d, ps)
    for b in PR.DungeonDetails(d.name).bosses.values():
        x = PR.DungeonBossFight(d, b, ps)
        if (x is None) != (b.level is None):
            wrong.append((d.name, b.name, "level", b.level))
        elif x and (x.party != ch.party or not 1 < x.warn < x.green < 70 or bool(x.atLeast) != (b.adds is None)):
            wrong.append((d.name, b.name, x.warn, x.green))
        elif x and b.name in (d.pull, d.boss):
            fight = ch.boss if b.name == d.boss else ch.pull
            if (x.green, x.warn, x.grade) != (fight.green, fight.warn, fight.grade):
                wrong.append((d.name, b.name, "not the chart's", x.green, fight.green))
        if x and not b.kind and x.green > max(ch.pull.green, ch.boss.green) + 1e-6:
            harder.append((d.name, b.name, x.green, ch.pull.green, ch.boss.green))
check_eq(wrong, [], "boss level: every boss of the 37 dungeons, a fight of the chart as the chart has it, none without a level")
check_eq(harder, [], "boss level: no boss that counts needs more than the two fights that stand for his dungeon")
need = lambda t: PR.DungeonBossFight(vc, lua.eval(t), ps)
check(need("{ name = 'X', level = 20, parts = { { 20, 200 } }, adds = 0 }").green < need("{ name = 'X', level = 20, parts = { { 20, 350 } }, adds = 3 }").green
      < need("{ name = 'X', level = 23, parts = { { 23, 350 } }, adds = 3 }").green, "boss level: more Power and a higher level need more")
# One Power a boss, wherever he stands (25 Dec 2026): his own fight is the one his dungeon is graded by
flat = lambda parts: [tuple(p.values()) for p in parts.values()]
two = [(d.name, b.name) for d in PR.DUNGEON_RANGES.values() for b in PR.DungeonDetails(d.name).bosses.values()
       if b.name == d.pull and flat(b.parts) != flat(d.pullParts) or b.name == d.boss and flat(b.parts) != flat(d.bossParts)]
check_eq(two, [], "boss level: a boss's fight is the same as hardest pull, as highest boss and in his own window")
grade = lambda lv: need("{ name = 'X', level = %d, parts = { { %d, 187.5 } }, adds = 0 }" % (lv, lv)).grade
check_eq((grade(12), grade(40)), ("good", "bad"), "boss level: the party's grade on it")

uses = lua.eval("function(c, s, l) return PR.ItemUse(c, s, l) end")
check_eq([uses(4, k, "INVTYPE_CHEST") for k in (1, 2, 3, 4)], ["armour1", "armour2", "armour3", "armour4"], "for: armour by its material")
check_eq([uses(4, 1, "INVTYPE_CLOAK"), uses(4, 0, "INVTYPE_FINGER"), uses(4, 0, "INVTYPE_NECK"), uses(4, 0, "INVTYPE_TRINKET")],
         ["any"] * 4, "for: a cloak (cloth to the game), a ring, a neck and a trinket are anyone's")
check_eq([uses(4, 6, "INVTYPE_SHIELD"), uses(4, 0, "INVTYPE_HOLDABLE"), uses(4, 8, "INVTYPE_RELIC"), uses(2, 20, "INVTYPE_2HWEAPON"),
          uses(None, None, None)], ["shd", "held", "idol", None, None], "for: a shield, an off hand, a relic; a fishing pole says nothing")
check_eq(sorted({v for v in PR.WEAPON_SUBCLASS.values()} | {"shd", "dw"}), sorted(x.code for x in PR.WEAPON_SKILLS.values()),
         "for: every weapon skill has its item subclass")
CLASSES = list(PR.WEAPON_CLASSES.keys())
own = lambda lv: {c: [m for m in (1, 2, 3, 4) if PR.ClassUses("armour%d" % m, c, lv)] for c in CLASSES}
cloth, leather = dict(PRIEST=[1], MAGE=[1], WARLOCK=[1]), dict(ROGUE=[2], DRUID=[2])
check_eq(own(39), dict(cloth, **leather, HUNTER=[2], SHAMAN=[2], WARRIOR=[3], PALADIN=[3]), "for: each class's own armour at 39")
check_eq(own(40), dict(cloth, **leather, HUNTER=[3], SHAMAN=[3], WARRIOR=[4], PALADIN=[4]), "for: each class's own armour from 40")
check(all(bool(PR.ClassUses(x.code, c, 20)) == (x.code in list(PR.WEAPON_CLASSES[c].values())) for c in CLASSES
          for x in PR.WEAPON_SKILLS.values() if x.code not in ("shd", "dw")), "for: the weapons each class can use, as the Weapon skills row counts them")
check_eq([sorted(c for c in CLASSES if PR.ClassUses(u, c, 20)) for u in ("shd", "held", "libram", "idol", "totem")],
         [["PALADIN", "SHAMAN", "WARRIOR"], ["DRUID", "MAGE", "PRIEST", "WARLOCK"], ["PALADIN"], ["DRUID"], ["SHAMAN"]],
         "for: shields, off hands and relics")
check_eq([PR.ClassUses("armour2", None, 20), PR.ClassUses("armour3", "WARRIOR", None), PR.ClassUses("armour2", "ROGUE", None),
          PR.ClassUses("any", None, None)], [None, None, True, True], "for: a class or level not known says nothing where it counts")

# ---------------------------------------------------------------------------------------------------------------------
# A click opens it: what it says
# ---------------------------------------------------------------------------------------------------------------------
l1, l2 = side().bosses[2], side().bosses[3]             # VanCleef, Captain Greenskin; Mr. Smite, the hardest, is first
row_before = PR.ReadAddOns()
check_eq((len(g.LOADED_ON_DEMAND), PR.BossText(639)), (0, None), "boss texts: not loaded at login nor by the Dungeons tab with a dungeon selected")
q_ = side().quests[1]
click(q_); play(w, LEAD, 0.5); click(q_)
check_eq(len(g.LOADED_ON_DEMAND), 0, "boss texts: not loaded by a quest")
click(l1)
check_eq((list(g.LOADED_ON_DEMAND.values()), bool(g.C_AddOns.IsAddOnLoaded("AllSet_Bosses"))), (["AllSet_Bosses"], True),
         "boss texts: the first boss clicked loads them, once")
check(bp.shown and PR.BossPanelShows() == 1 and l1.on.shown and not l2.on.shown, "boss window: a click opens it, the boss's line lit")
play(w, LEAD, 1)
check_eq((bp.GetWidth(bp), plain(bp.front.name), plain(bp.front.sub)), (330, "Edwin VanCleef", "Level 21 Defias Kingpin"),
         "boss window: as wide as the quest panel, the boss's name, his level and title")
x = PR.DungeonChart(vc, ps)
check_eq((bool(bp.sheet.adds.shown), plain(bp.sheet.needs), plain(bp.sheet.strip.lvl)),
         (False, "Needs lvl %.1f" % x.boss.green, "lvl %.1f" % x.party),
         "boss window: the level he needs, the party's, as the chart says; no count of adds, his fight names them")
TOLD = json.load(open(os.path.join(REPO, "docs", "dungeons", "bosses.json"), encoding="utf-8"))
check_eq(told(bp), [("Story", TOLD["639"]["story"]), ("The fight", TOLD["639"]["fight"]), ("Where to find him", TOLD["639"]["place"])],
         "boss window: his story, the fight and where to find him, whole")
zones = [z.GetWidth(z) for z in bp.sheet.strip.zones.values()]
mark = list(bp.sheet.strip.rim.GetPoint(bp.sheet.strip.rim))[3] - 140
span = x.boss.green - x.boss.warn + 8
check(zones[0] == 90 > zones[1] > zones[2] > 0 and abs(zones[1] - 90 * (span - 4) / span) < 0.01 and abs(zones[2] - 90 * 4 / span) < 0.01,
      "boss window: the strip: red up to the level that scores orange, orange up to green, green above", zones)
check((mark >= zones[1]) == (x.boss.grade == "good") and 0 < mark < 90, "boss window: the party's mark in its grade's colour", (mark, zones, x.boss.grade))
d1 = drops(bp)
check_eq([(n, c) for n, _, c in d1], [("Cruel Barb Shields", "21%"), ("Cape of the Brotherhood Legs Leather", "20%"),
                                      ("Blackened Defias Armor Shields", "20%"), ("Corsair's Overshirt Chest Cloth", "19%")],
         "boss window: his drops: the item, its slot in the game's words, its chance")
# Arin 21 Paladin, Borin 20 Warrior, Cira 19 Druid, Dax 18 Hunter without AllSet, Eli 20 Priest offline
check_eq([x_[1] for x_ in d1], ["For: Arin, Borin", "For: Cira, Dax", "For: Arin, Borin", "For: Eli"], "boss window: who each drop is for")
check("|cff" in rows(bp)[0].who.GetText(rows(bp)[0].who), "boss window: the names in their class colours")
check_eq(bp.plate.count.GetText(bp.plate.count), "4", "boss window: how many drops, on their heading")
texts = [plain(o) for o in (bp.front.name, bp.front.sub, bp.sheet.adds, bp.sheet.needs, bp.sheet.strip.who)] + [t for r in d1 for t in r]
check(not any("quest" in t.lower() for t in texts), "boss window: no quest in it (Holger: this is about the boss)")
r1 = rows(bp)[0]
r1.sc.OnEnter(r1)
check_eq(g.GameTooltip.item, "id:%d" % r1.item, "boss window: a drop's hover is the game's own item tooltip")
r1.sc.OnLeave(r1)

# The words for everyone, nobody and other classes, a player of unknown class
who = lambda use: lua.eval("""function(use)
    PR.Put(PR.myGUID, "game.dungeonItems", { [5191] = { name = "X", quality = 3, icon = 1, use = use } }, "local")
    return PR.BossPanelModel(PR.DUNGEON_RANGES[%d], 1, PR.DungeonPanelPlayers()).drops[1].who
end""" % next(i for i, d in PR.DUNGEON_RANGES.items() if d.name == "The Deadmines"))(use)
bare = lambda t: re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", t)
check_eq([bare(who(u)) for u in ("any", "wnd", "totem", None)], ["For: everyone", "For: Eli", "For: nobody in your party", ""],
         "for: everyone, nobody in your party, nothing for an item that can't tell")
eli = next(p for p in ps.values() if PR.Get(p, "game.name").startswith("Eli"))
was = PR.Get(eli, "game.classFile")
lua.eval("function(p) PR.Put(p, 'game.classFile', nil, 'local') end")(eli)
check_eq([bare(who(u)) for u in ("any", "armour2", "totem")], ["For: everyone", "For: Cira, Dax", ""],
         "for: a player of unknown class is left out, and nobody isn't said while one is")
lua.eval("function(p, c) PR.Put(p, 'game.classFile', c, 'local') end")(eli, was)
lua.execute("PR.Put(PR.myGUID, 'game.dungeonItems', nil, 'local')")
play(w, LEAD, 1)

# ---------------------------------------------------------------------------------------------------------------------
# Its texts: an add-on of their own, loaded once; no trace of it in what the group sees; without it the rest
# ---------------------------------------------------------------------------------------------------------------------
click(l2); play(w, LEAD, 1)
check_eq(len(g.LOADED_ON_DEMAND), 1, "boss texts: another boss loads nothing again")
miner = next(i for i, b in PR.DungeonDetails("The Deadmines").bosses.items() if b.npc == 3586)
click(line_of(g, miner)); play(w, LEAD, 1)
check_eq((plain(bp.front.sub), [t[0] for t in told(bp)]), ("Level 19, rare", ["The fight", "Where to find him"]),
         "boss texts: no title and no story known: neither is shown")
check("AllSet_Bosses" not in row_before and PR.ReadAddOns() == row_before, "boss texts: loading them changes nothing in the addons row", row_before)
asks = bp.figure.creatureAsks
click(l1); play(w, LEAD, 1)


def first_boss(**member):
    """A player alone who clicks The Deadmines' first boss: (world, globals, PR, chat lines it wrote)"""
    w_, g_, PR_ = world([dict(party()[0], **member)])
    select(g_, "The Deadmines")
    chat = len(g_.PRINTS)
    click(PR_.DungeonDetailsDrawn().bosses[2])
    play(w_, LEAD, 1)
    return w_, g_, PR_, len(g_.PRINTS) - chat


for what, member, asked in (("missing", dict(bosses_state="missing"), 0), ("turned off", dict(bosses_state="disabled"), 1),
                            ("refused by the game", dict(bosses_state="corrupt"), 1),
                            ("of another version", dict(bosses_version="0"), 0)):
    w_, g_, PR_, lines = first_boss(**member)
    b_ = g_.AllSetBossPanel
    check_eq((len(g_.LOADED_ON_DEMAND), bool(b_.shown), told(b_), plain(b_.front.sub), plain(b_.sheet.adds), len(drops(b_)), lines),
             (asked, True, [], "Level 21", "2 adds, 2 later", 4, 0),
             "boss texts: %s: the window shows the rest, no error, no chat line" % what)
    check("AllSet_Bosses" not in PR_.ReadAddOns(), "boss texts: %s: not in the addons row" % what)
    click(PR_.DungeonDetailsDrawn().bosses[2])
# A pair, a woman, a boss of unknown level, a text without a story: the words around them
w_, g_, PR_, _ = first_boss()
model = w_.clients[LEAD].eval("""function(level, kind, title, who, fight, place)
    PR.SetBossTexts({ [1] = { title = title, who = who, fight = fight, place = place } })
    local d
    for _, range in ipairs(PR.DUNGEON_RANGES) do if range.name == "The Deadmines" then d = range end end
    local bosses = PR.DungeonDetails("The Deadmines").bosses
    local first = bosses[1]
    bosses[1] = { name = "X", npc = 1, level = level, kind = kind, parts = level and { { 21, 287.5 } }, adds = 2, drops = {} }
    local m = PR.BossPanelModel(d, 1, PR.DungeonPanelPlayers())
    bosses[1] = first
    local heads = {}
    for i, t in ipairs(m.texts) do heads[i] = t[1] end
    return m.sub .. "|" .. (m.adds or "-") .. "|" .. table.concat(heads, ",")
end""")
check_eq([model(20, "optional", "The Ship's Cook", "him", "F.", "P."), model("52-53", None, None, "them", None, "P."),
          model(None, "rare", "The Queen", "her", "F.", "P."), model(None, None, None, "it", None, None)],
         ["Level 20 Ship's Cook, optional|-|The fight,Where to find him", "Level 52-53|2 adds|Where to find them",
          "Queen, level unknown, rare|-|The fight,Where to find her", "Level unknown|2 adds|"],
         "boss texts: the title without its The, him, her, it or them, the adds counted where no fight names them")

# ---------------------------------------------------------------------------------------------------------------------
# The model: its own column, asked for until the game has it, turned by a drag; the painting alone without one
# ---------------------------------------------------------------------------------------------------------------------
fig = bp.figure
check_eq((fig.modelNpc, bp.ModelDrawn(), fig.creatureAsks - asks), (639, True, 1), "model: Edwin VanCleef's by his NPC ID, asked for once")
mx, my = list(fig.GetPoint(fig))[3:5]
check(mx >= 10 + bp.front.name.GetWidth(bp.front.name) and mx + fig.GetWidth(fig) < bp.banner.GetWidth(bp.banner)
      and fig.GetHeight(fig) - my < bp.banner.GetHeight(bp.banner), "model: inside the banner, right of the names' column, whatever the boss", (mx, my))
check(bp.front.GetFrameLevel(bp.front) > fig.GetFrameLevel(fig) > bp.banner.GetFrameLevel(bp.banner)
      and bp.close.GetFrameLevel(bp.close) > bp.front.GetFrameLevel(bp.front), "model: over the painting, under the names and the close button")
lua.execute("CURSOR_AT = 100; GetCursorPosition = function() return CURSOR_AT, 0 end")
bp.banner.sc.OnDragStart(bp.banner)
g.CURSOR_AT = 100 + 155
bp.banner.sc.OnUpdate(bp.banner, 0.1)
check(abs(fig.facing - math.pi) < 0.01, "model: a drag over half the banner turns it half around", fig.facing)
bp.banner.sc.OnDragStop(bp.banner)
check(bp.banner.sc.OnUpdate is None, "model: let go, it stays")
click(l2)
play(w, LEAD, 1)
check_eq((fig.modelNpc, fig.facing, PR.BossPanelShows()), (647, 0, 5), "model: another boss's (the third line, Captain Greenskin), facing you again")
lua.execute("NO_CREATURE_MODEL = { [639] = true }")
asks = fig.creatureAsks
click(l1)
play(w, LEAD, 2)
check(not bp.ModelDrawn() and fig.creatureAsks - asks >= 3 and plain(bp.front.name) == "Edwin VanCleef" and len(drops(bp)) == 4,
      "no model yet: asked again with each refresh, the painting, the name and the drops there")
lua.execute("NO_CREATURE_MODEL = nil")
play(w, LEAD, 1)
asks = fig.creatureAsks
play(w, LEAD, 2)
check(bp.ModelDrawn() and fig.creatureAsks == asks, "no model yet: there once the game has it, not asked for again")
lua.execute("NO_CREATURE_MODEL = true")
click(l2)
asks = fig.creatureAsks
play(w, LEAD, 30)
check(fig.creatureAsks - asks <= 20 and bp.shown, "no model at all: the game is asked at most 20 times", fig.creatureAsks - asks)
lua.execute("NO_CREATURE_MODEL = nil")
# A pair shows its first NPC
pair = next((d, i, b) for d in PR.DungeonsFor("Alliance").values() for i, b in PR.DungeonDetails(d.name).bosses.items() if " and " in b.name)
select(g, pair[0].name)
check(not bp.shown, "boss window: another dungeon selected closes it")
click(line_of(g, pair[1]))
check_eq((fig.modelNpc, plain(bp.front.name)), (pair[2].npc, pair[2].name), "model: a pair's first, its name both")
select(g, "The Deadmines")
play(w, LEAD, 1)

# ---------------------------------------------------------------------------------------------------------------------
# Either a boss or a quest, never both, in both orders and from both windows
# ---------------------------------------------------------------------------------------------------------------------
both, q1 = lambda: (bool(bp.shown), bool(qp.shown)), side().quests[1]
click(l1); play(w, LEAD, 0.5)
seen = [both()]
click(q1); play(w, LEAD, 0.5)
seen += [both()]
check(q1.on.shown and not l1.on.shown, "either/or: the quest's line lit, the boss's not")
click(l2); play(w, LEAD, 0.5)
seen += [both()]
check(l2.on.shown and not q1.on.shown, "either/or: the boss's line lit, the quest's not")
click(l2); play(w, LEAD, 0.5)
seen += [both()]
check_eq(seen, [(True, False), (False, True), (True, False), (False, False)], "either/or: a boss, a quest, a boss, the same line again")
click(l1)
PR.ShowPartyPanel()
PR.ToggleQuestPanel(q1.click.quest)           # as a click on a quest line of the party panel
check_eq(both(), (False, True), "either/or: a quest opened from the party panel closes the boss")
click(l1)
check_eq(both(), (True, False), "either/or: a boss closes a quest opened from the party panel")
PR.HidePartyPanel()
check("AllSetBossPanel" in list(g.UISpecialFrames.values()), "boss window: Esc closes it")
hide(bp)
check(PR.BossPanelShows() is None and not l1.on.shown, "boss window: closed, its line's light goes")
click(l1)
hide(f)
check(not bp.shown, "boss window: it closes with the Dungeons tab")
PR.ShowDungeonPanel()
play(w, LEAD, 1)
check(not bp.shown, "boss window: and stays closed when that opens again")

# ---------------------------------------------------------------------------------------------------------------------
# Its place: the quest panel's; it scrolls where it would be higher than the AllSet window
# ---------------------------------------------------------------------------------------------------------------------
select(g, "The Deadmines")
click(side().bosses[2])
lua.execute("AllSetDungeonPanel.GetRect = function() return 10, 48, 1066, 752 end")
UI = g.UIParent
wide = UI.w
UI.w = 3000
PR.RefreshBossPanel()
pt = list(bp.GetPoint(bp))
check((pt[0], pt[2]) == ("TOPLEFT", "TOPRIGHT") and pt[3] >= 2 + PR.WindowTabsReach(f), "place: beside the window, right of its tabs", pt[2:])
UI.w = 1300
PR.RefreshBossPanel()
pt = list(bp.GetPoint(bp))
check_eq((pt[0], pt[2], pt[3], pt[4]), ("TOPRIGHT", "TOPLEFT", f.sideX - 4, -28), "place: no room there: over the list, clear of the side panel")
check(bp.GetFrameLevel(bp) > f.GetFrameLevel(f) + 60, "place: in front of the list")
most = max(((len(list(b.drops.values())), d.name, i) for d in PR.DungeonsFor("Alliance").values()
            for i, b in PR.DungeonDetails(d.name).bosses.items()), key=lambda x_: x_[0])
check(most[0] >= 20, "scroll: the longest list has 20 drops or more", most)
select(g, most[1])
click(line_of(g, most[2]))
play(w, LEAD, 1)
bar = bp.bar
check(len(drops(bp)) == most[0] and not any("Loading" in n for n, _, _ in drops(bp)), "scroll: the longest list, every drop named")
check(bp.GetHeight(bp) == f.GetHeight(f) - 28 and bar.shown and bar.max == bp.content.GetHeight(bp.content) - bp.scroll.GetHeight(bp.scroll) > 100,
      "scroll: over the list it ends with the AllSet window, the rest scrolls", (bp.GetHeight(bp), bar.max))
UI.w = 3000
PR.RefreshBossPanel()
check_eq((bp.GetHeight(bp), 10 + 172 + bp.scroll.GetHeight(bp.scroll) + 10), (f.GetHeight(f),) * 2, "scroll: beside the window as high as it")
# the bar is wide enough to point at on a small UI scale (the self test's sweep wants 4 on screen: at 0.64 the 6 it was
# came to 3.8), and stays inside the window's border (the sheet's edge is 10 from the window's, the border takes 3)
check(bar.GetWidth(bar) * 0.64 >= 4 and bar.GetWidth(bar) <= 10 - 3 + 1,
      "scroll: the bar is at least 4 wide at a UI scale of 0.64 and inside the border", bar.GetWidth(bar))
bp.scroll.sc.OnMouseWheel(bp.scroll, -1)
check_eq((bp.scroll.GetVerticalScroll(bp.scroll), bar.GetValue(bar)), (40, 40), "scroll: the wheel moves it, the bar with it")
for _ in range(40):
    bp.scroll.sc.OnMouseWheel(bp.scroll, -1)
check_eq(bp.scroll.GetVerticalScroll(bp.scroll), bar.max, "scroll: down to its end, no further")
click(line_of(g, 1 if most[2] != 1 else 2))
check_eq((bp.scroll.GetVerticalScroll(bp.scroll), bar.GetValue(bar)), (0, 0), "scroll: another boss starts at its top")
UI.w = wide
lua.execute("AllSetDungeonPanel.GetRect = nil")

# ---------------------------------------------------------------------------------------------------------------------
# Every boss of every dungeon: nothing missing, nothing over another, nothing past its edge
# ---------------------------------------------------------------------------------------------------------------------
def faults(g_, bp_, b, d_name):
    """What is wrong in the window as drawn for the boss b"""
    out, h = [], lambda fs: fs.GetStringHeight(fs)
    fr, sh = bp_.front, bp_.sheet
    t = PR_of(g_).BossText(b.npc) or {}
    title = re.sub("^The ", "", t["title"]) if t and t["title"] else ""
    sub = "Level %s %s" % (b.level, title) if b.level else title + ", level unknown" if title else "Level unknown"
    if plain(fr.name) != b.name or plain(fr.sub) != sub.strip() + (", " + b.kind if b.kind else ""):
        out.append("name or level")
    if any(word_width(fr.sub, x_) > fr.sub.GetWidth(fr.sub) for x_ in plain(fr.sub).split()):
        out.append("a word of its title is wider than its column")
    want_told = [(k, v) for k, v in (("Story", t["story"]), ("The fight", t["fight"]), ("Where to find %s" % (t["who"] or "him"), t["place"])) if v] if t else []
    if told(bp_) != want_told or bool(sh.adds.shown) != (not t or not t["fight"]):
        out.append(("texts", told(bp_)))
    if 9 + h(fr.sub) + 2 + h(fr.name) > 172 - 6:
        out.append("its name is higher than the banner")
    widest = max(word_width(fr.name, x_) for x_ in b.name.split())
    if widest > fr.name.GetWidth(fr.name):
        out.append("a word of its name is wider than its column")
    if bool(sh.needs.shown) != (b.level is not None) or bool(sh.strip.shown) != (b.level is not None):
        out.append("level needed")
    # From the top: the adds, the level needed with its strip, each text under its heading; one under the other, whole
    want = 10 + (h(sh.adds) if sh.adds.shown else 0)
    if b.level:
        want += (8 if want > 10 else 0)
        if y_of(sh.needs) != want:
            out.append("the level needed at %s, not %s" % (y_of(sh.needs), want))
        want += h(sh.needs) + 2 + 13
    for line in [x_ for x_ in sh.texts.values() if x_.head.shown]:
        want += 12 if want > 10 else 0
        if abs(y_of(line.head) - want) > 2 or abs(y_of(line.body) - want - h(line.head) - 3) > 2:
            out.append(("a text over another", plain(line.head), y_of(line.head), want))
        want = y_of(line.body) + h(line.body)
        if max(word_width(fs, x_) for fs in (line.head, line.body) for x_ in plain(fs).split()) > sh.GetWidth(sh) - 24:
            out.append(("a word wider than the parchment", plain(line.head)))
    want += 12
    if abs(sh.GetHeight(sh) - want) > 2:
        out.append("sheet %s, not %s" % (sh.GetHeight(sh), want))
    rs, n = rows(bp_), len(list(b.drops.values()))
    if len(rs) != n or bool(bp_.plate.shown) != (n > 0):
        out.append("%d drops, not %d" % (len(rs), n))
    y = 30
    for r in rs:
        text = plain(r.text)
        if not text or "Loading" in text or not plain(r.who).startswith("For: ") or not re.fullmatch(r"(\d+|0\.\d)%|", plain(r.chance)):
            out.append(("drop", text, plain(r.who), plain(r.chance)))
        if y_of(r) != y or y_of_who(r) < 2 + h(r.text) or y_of_who(r) + h(r.who) > r.GetHeight(r):
            out.append(("lines", text))
        y += r.GetHeight(r) + 4
    if n and abs(bp_.plate.GetHeight(bp_.plate) - (y + 2)) > 0.01:
        out.append("plate")
    high = sh.GetHeight(sh) + (4 + bp_.plate.GetHeight(bp_.plate) if n else 0)
    if abs(bp_.content.GetHeight(bp_.content) - high) > 0.01 or bp_.GetHeight(bp_) > 752:
        out.append("height")
    return out


def y_of_who(r):
    return -list(r.who.GetPoint(r.who))[4]


def word_width(fs, word):
    was_ = fs.GetText(fs)
    fs.SetText(fs, word)
    x_ = fs.GetStringWidth(fs)
    fs.SetText(fs, was_)
    return x_


def walk(w_, g_, names):
    bad, n = [], 0
    bp_ = g_.AllSetBossPanel
    for name in names:
        select(g_, name)
        for i, b in PR_of(g_).DungeonDetails(name).bosses.items():
            click(line_of(g_, i))
            n += 1
            if bp_.figure.modelNpc != b.npc:
                bad.append((name, b.name, "model"))
            bad += [(name, b.name, x_) for x_ in faults(g_, bp_, b, name)]
    return bad, n


PR_of = lambda g_: g_.PR
alliance = [d.name for d in PR.DungeonsFor("Alliance").values()]
bad, n1 = walk(w, g, alliance)
check_eq(bad, [], "every boss: the Alliance's 36 dungeons, nothing missing, over another or past its edge")
horde = party()
for m in horde:
    m["faction"] = "Horde"
wh, gh, PRh = world(horde)
others = [d.name for d in PRh.DUNGEON_RANGES.values() if d.name not in alliance]
check(others and all(PRh.DungeonPanelTiles()[o].shown for o in others), "every boss: the Horde's own dungeon shows for the Horde", others)
bad, n2 = walk(wh, gh, others)
check_eq((bad, n1 + n2), ([], sum(len(list(PR.DungeonDetails(d.name).bosses.values())) for d in PR.DUNGEON_RANGES.values())),
         "every boss: the Horde's too, all of the 37 dungeons seen")
wh = gh = PRh = None

# ---------------------------------------------------------------------------------------------------------------------
# Motion: opening draws in place; a party that changes glides the mark, flips the texts and lands
# ---------------------------------------------------------------------------------------------------------------------
select(g, "The Deadmines")
click(side().bosses[2])
check(PR.Motion.driver.sc.OnUpdate is None or not lua.eval("PR.Motion.Moving and PR.Motion.Moving(AllSetBossPanel)"),
      "motion: opening draws in place")
strip = bp.sheet.strip
at = lambda: list(strip.rim.GetPoint(strip.rim))[3]
x0, t0, n0 = at(), plain(strip.lvl), bp.draws
play(w, LEAD, 2)
check_eq(bp.draws, n0, "redraw: nothing changed, nothing drawn")
lower = lua.eval("""function(level)
    for _, p in ipairs(PR.DungeonPanelPlayers()) do PR.Put(p, "game.level", level, "local") end
    AllSetBossPanel.stamp = nil
    PR.RefreshBossPanel()
end""")
lower(17)
dr = PR.Motion.driver
w.run(0.1); dr.sc.OnUpdate(dr, 0.1)
mid = at()
for _ in range(10):
    w.run(0.2)
    if dr.sc.OnUpdate:
        dr.sc.OnUpdate(dr, 0.2)
check(at() < mid < x0 and plain(strip.lvl) != t0, "motion: a lower party's mark glides down the strip and lands, its level counts", (x0, mid, at()))
# A drop the game hasn't loaded: asked for, "Loading..." until it is named
play(w, LEAD, 1)
late = PR.DungeonDetails("The Deadmines").bosses[3].drops[1][1]
g.NAMED_LATE[late] = True
asked = len(g.LOAD_REQUESTS)
click(line_of(g, 3))
play(w, LEAD, 1)
check(drops(bp)[0][:2] == ("Loading...", "") and late in list(g.LOAD_REQUESTS.values())[asked:], "loading: a drop not here yet reads Loading..., the game is asked for it", drops(bp))
g.NAMED_LATE[late] = None
play(w, LEAD, 1)
check(drops(bp)[0][0].startswith(g.NAMED_ITEMS[late][1]) and drops(bp)[0][1].startswith("For: "), "loading: named once the game has it", drops(bp))

# Alone: your own name, or other classes
ws, gs, PRs = world(party()[:1])
select(gs, "The Deadmines")
click(PRs.DungeonDetailsDrawn().bosses[2])
play(ws, LEAD, 1)
check_eq([x_[1] for x_ in drops(gs.AllSetBossPanel)], ["For: Arin", "For: other classes", "For: Arin", "For: other classes"], "alone: your own name, or other classes")
