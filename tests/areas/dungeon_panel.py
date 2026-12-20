import math
"""The dungeon panel (DungeonPanel.lua, `/allset dungeons`): the grid of the faction's dungeons in level columns, each
tile's readiness for the party (DungeonRating.lua, model D, the worse of the hardest pull and the highest boss), the
players' top bar, both hovers, the click, and the motion when the party changes; the shipped data (DungeonData.lua)

Run alone: python tests/run_tests.py dungeon_panel   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

# Holger, 20 Dec 2026 (refine/dungeon-panel/brief.md): "looks good. build it like this for now (no details panel
# yet)"; then the highest boss rated too, the worse of the two pulls counting ("Yes! Obviously!").


def world(members=None):
    w = World(members or party())
    for n in w.clients:
        w.fire(n, "PLAYER_ENTERING_WORLD", True, False)
    w.check(LEAD); w.settle(); w.run(70)
    return w


def open_panel(w):
    g = w.g(LEAD)
    g.PR.Slash("dungeons")
    play(w, LEAD, 1)
    return g, g.AllSetDungeonPanel


def tile(g, name):
    return g.PR.DungeonPanelTiles()[name]


def players(g):
    return list(g.PR.DungeonPanelPlayers().values())


def find(g, name):
    for d in g.PR.DUNGEON_RANGES.values():
        if d.name == name:
            return d
    return None


def tip_lines(g):
    return [l for l in g.SHOWN_TIP().lines.values()]


def fill_share(t):
    f = t.ready.fill
    return (f.GetWidth(f) if f.shown else 0) / t.ready.w


w = world()
g = w.g(LEAD)
PR = g.PR

# ---------------------------------------------------------------------------------------------------------------------
# Unit: the model (the math page, https://claude.ai/artifact/JKVzQmifpQ4avDEqUwgEuT)
# ---------------------------------------------------------------------------------------------------------------------
vc = find(g, "The Deadmines")
# the math page's VanCleef pull at reference level 22 weighs 3.73: the shipped weight (at VanCleef's own level 21)
# through the curve one level down
vcp = vc.pullParts[1]
check(abs(vcp[2] * PR.DungeonCurve(vcp[1] - 22) - 3.73) < 0.015,
      "dungeon model: The Deadmines' hardest pull weighs 3.73 for a level 22 party (the math page's VanCleef)",
      vcp[2] * PR.DungeonCurve(vcp[1] - 22))
check_eq([round(PR.DungeonCurve(x), 4) for x in (-2, 0, 3, 5)],
         [round(1.12 ** -2, 4), 1.0, round(1.04 ** 3, 4), round(1.04 ** 3 * 1.35 ** 2, 4)],
         "dungeon model: the level curve is 1.12^x below 0, 1.04^x up to 3, then 1.04^3 * 1.35^(x - 3)")
check_eq([round(PR.DungeonPullScore(r), 2) for r in (0.3, 0.6, 0.8, 1.0, 1.1, 1.2, 1.35, 1.5, 3)],
         [100, 100, 90, 80, 65, 50, 25, 0, 0],
         "dungeon model: the pull score is 100 up to 60%, 80 at 100%, 50 at 120%, 0 at 150%, straight between")


def members(*spec):
    lit = ", ".join("{ level = %s, role = %s }" % ("nil" if l is None else l, '"%s"' % r) for l, r in spec)
    return w.clients[LEAD].eval("{ %s }" % lit)


five = members((21, "TANK"), (21, "HEALER"), (21, "DAMAGER"), (21, "DAMAGER"), (21, "DAMAGER"))
def pull(*parts):
    return w.clients[LEAD].eval("{ %s }" % ", ".join("{ %d, %s }" % p for p in parts))


check(abs(PR.DungeonRatio(pull((21, 5.3)), five) - 1.0) < 1e-9,
      "dungeon model: five players at the pull's level, tank and healer, take a pull of 5.3 exactly")
no_healer = members((21, "TANK"), (21, "DAMAGER"), (21, "DAMAGER"), (21, "DAMAGER"), (21, "DAMAGER"))
strength = (2 + 4) / 5.75
check(abs(PR.DungeonRatio(pull((21, 5.3)), no_healer) - 1 / (strength * 0.7)) < 1e-9,
      "dungeon model: no healer: the roles' weights (a damage dealer in the healer's place) and 0.7")
alone = members((21, "NONE"))
check(abs(PR.DungeonRatio(pull((21, 5.3)), alone) - 1 / (1 / 5.75 * 0.49)) < 1e-9,
      "dungeon model: alone without a role: a damage dealer's weight, no tank and no healer (0.7 each)")
check_eq(list(PR.DungeonMissing(no_healer)), [False, True], "dungeon model: the missing roles of a party (no healer)")
check(PR.DungeonRatio(pull((20, 3)), members((None, "TANK"))) is None, "dungeon model: no level known, no ratio")
# a pull of parts: each at its own level (a boss of 25 and wolves of 19): a level 20 party's load is each part's weight
# through the curve at its own level
mixed = pull((25, 1.875), (19, 1), (19, 1))
load = 1.875 * 1.04 ** 3 * 1.35 ** 2 + 2 * 1.12 ** -1
fives20 = members((20, "TANK"), (20, "HEALER"), (20, "DAMAGER"), (20, "DAMAGER"), (20, "DAMAGER"))
check(abs(PR.DungeonRatio(mixed, fives20) - load / 5.3) < 1e-9,
      "dungeon model: a pull's parts each at their own level: the adds below the party weigh less than the boss above")

# The starts, worked out at load by the model (no start ships): the lowest level where five players of that level at
# 90% score green on both pulls; the design's own results (refine/dungeon-panel/dungeons.json, 20 Dec 2026)
EXPECTED_STARTS = {"Hall of Thanes": 13, "Ragefire Chasm": 13, "Ruins of Lordaeron": 15, "Wailing Caverns": 17,
    "Shadowfang Keep (front)": 19, "The Deadmines": 20, "Shadowfang Keep (back)": 22, "Blackfathom Deeps": 23,
    "The Stockade": 26, "Excavation Site": 26, "Gnomeregan (front)": 28, "City of Dalaran": 28,
    "Gnomeregan (back)": 29, "Scarlet Monastery (Graveyard)": 29, "Razorfen Kraul": 28,
    "Scarlet Monastery (Library)": 32, "Scarlet Monastery (Armory)": 35, "Uldaman (front)": 37, "Razorfen Downs": 38,
    "The Drowned City": 39, "Scarlet Monastery (Cathedral)": 39, "Krol'Dok Stronghold": 42, "Uldaman (back)": 43,
    "Zul'Farrak": 44, "Maraudon": 46, "Alcaz Island Prison": 49, "Sunken Temple": 51, "Blackrock Depths (front)": 53,
    "Dire Maul (East)": 53, "Blackrock Depths (back)": 55, "Blackrock Spire (Lower)": 56, "Dire Maul (West)": 56,
    "Blackmaw Hold": 57, "Scholomance": 57, "Stratholme": 57, "Dire Maul (North)": 58, "Shaper's Terrace": 59}
starts = {d.name: (EXPECTED_STARTS.get(d.name), d.start) for d in g.PR.DUNGEON_RANGES.values()}
check_eq({n: s for n, s in starts.items() if s[0] != s[1]}, {},
         "dungeon data: every start worked out at load is the design's: five at 90% green on both pulls")
check_eq({d.name: d.start for d in g.PR.DUNGEON_RANGES.values() if d.start != PR.DungeonStart(d)}, {},
         "dungeon data: each start is PR.DungeonStart, the function that scores a party")
check_eq(len(starts), 37, "dungeon data: 37 dungeons, both factions (Blackrock Depths in two)")
check_eq([d.name for d in PR.DUNGEON_RANGES.values() if not (d.start <= d.last and d.faction in ("both", "Alliance", "Horde"))],
         [], "dungeon data: every start at most its last level with experience, every faction Alliance, Horde or both")
check_eq([d.name for d in PR.DUNGEON_RANGES.values() if PR.DungeonArt(d.name) is None], [],
         "dungeon data: every dungeon has its painting (by its name, or the name without its part)")
check(PR.DungeonArt("Shaper's Terrace")[1][1] == 0.1, "dungeon data: Shaper's Terrace's loading screen is cut out of its frame")
# The paintings scaled up to cover the tile, their shape kept, what goes over cut evenly (Holger in game, 20 Dec 2026)
def coords(name):
    return [round(v, 4) for v in PR.DungeonArtCoords(PR.DungeonArt(name)[1], 142, 64)]
lfg = list(PR.DUNGEON_ART_SHAPE.lfg.values())
check_eq(PR.DungeonArt("The Deadmines")[1], PR.DUNGEON_ART_SHAPE.lfg, "dungeon art: the game's backgrounds take their shape")
check_eq(PR.DungeonArt("Hall of Thanes")[1], PR.DUNGEON_ART_SHAPE.screen, "dungeon art: Forever's loading screens theirs")
c = coords("The Deadmines")                 # 330 x 256 (1.29) into 142 x 64 (2.22): the full width, the middle rows
check(c[0] == 0 and abs(c[1] - 330 / 512) < 1e-4 and abs((c[3] - c[2]) - (330 / 256) / (142 / 64)) < 1e-3
      and abs(c[2] - (1 - c[3])) < 1e-4, "dungeon art: a taller painting keeps its width, its top and bottom cut evenly", c)
c = coords("Hall of Thanes")                # 16:9 into 2.22: the same
check(c[0] == 0 and c[1] == 1 and abs((c[3] - c[2]) - (16 / 9) / (142 / 64)) < 1e-3,
      "dungeon art: a loading screen keeps its width, cut top and bottom", c)
c = [round(v, 4) for v in PR.DungeonArtCoords(w.clients[LEAD].eval("{ 0, 1, 0, 1, 4 }"), 142, 64)]
check(c[2] == 0 and c[3] == 1 and abs((c[1] - c[0]) - (142 / 64) / 4) < 1e-3 and abs(c[0] - (1 - c[1])) < 1e-4,
      "dungeon art: a wider painting keeps its height, its sides cut evenly", c)
check(lfg[5] < PR.DUNGEON_ART_SHAPE.screen[6], "dungeon art: the game's darker backgrounds get a weaker multiplied copy")

# The faction filter and the order
ally = [d.name for d in PR.DungeonsFor("Alliance").values()]
horde = [d.name for d in PR.DungeonsFor("Horde").values()]
# Every dungeon a group can reach and enter is open to both (Holger, 20 Dec 2026: "the bosses still drop valuable items,
# and the 5-man groups get some variety"); only the three inside capitals keep one faction
check_eq(sorted((d.name, d.faction) for d in PR.DUNGEON_RANGES.values() if d.faction != "both"),
         [("Hall of Thanes", "Alliance"), ("Ragefire Chasm", "Horde"), ("The Stockade", "Alliance")],
         "dungeon data: only the dungeons inside capitals keep one faction")
check("Hall of Thanes" in ally and "The Stockade" in ally and "Ragefire Chasm" not in ally and "Wailing Caverns" in ally
      and len(ally) == 36, "dungeon grid: the Alliance sees every dungeon but Ragefire Chasm", ally)
check("Ragefire Chasm" in horde and "The Deadmines" in horde and "Hall of Thanes" not in horde
      and "The Stockade" not in horde and len(horde) == 35,
      "dungeon grid: the Horde sees every dungeon but Hall of Thanes and The Stockade", horde)
check_eq(len(PR.DungeonsFor(None)), 37, "dungeon grid: a faction not known shows every dungeon")
order = [(d.start, d.last) for d in PR.DungeonsFor("Alliance").values()]
check_eq(order, sorted(order), "dungeon grid: by start, then by last level")
check_eq([PR.DungeonColumn(n) for n in (13, 19, 20, 29, 30, 49, 50, 57, 58, 60)], [1, 1, 2, 2, 3, 4, 5, 5, 6, 6],
         "dungeon grid: a dungeon goes in the column of its start: 10-19, 20-29, 30-39, 40-49, 50-57, 58-60")
check_eq([list(PR.DungeonNameParts(n)) for n in ("Scarlet Monastery (Cathedral)", "Dire Maul (East)", "The Deadmines")],
         [["Scarlet Monastery", "Cathedral"], ["Dire Maul", "East"], ["The Deadmines", None]],
         "dungeon tile: a split part in brackets is the name's part, a name without one is itself")

# ---------------------------------------------------------------------------------------------------------------------
# Integration: a party of five (Arin 21 tank, Borin 20 damage, Cira 19 healer, Dax 18 no AllSet, Eli 20 offline)
# ---------------------------------------------------------------------------------------------------------------------
g, f = open_panel(w)
check(f.IsShown(f), "dungeon panel: /allset dungeons opens it")
check_eq(f.title.GetText(f.title), "Dungeons", "dungeon panel: its title is Dungeons")
ps = players(g)
check_eq([PR.Get(p, "game.name") for p in ps], [PR.Get(x, "game.name") for x in PR.FrameOrder().values()],
         "dungeon panel: one player tile per party member, in the order of the party frames")
lines = {PR.Get(p, "game.name"): PR.DungeonPlayerLine(p)[0] for p in ps}
check_eq(lines[DAX], "No AllSet", "player tile: a player without AllSet says No AllSet")
check(lines[ELI].startswith("Offline"), "player tile: an offline player says Offline", lines[ELI])
for p in ps:
    name = PR.Get(p, "game.name")
    if name in (DAX, ELI):
        continue
    worst = PR.ReadinessWorst(p)
    text, grade = PR.HoldsBack(p)
    if worst:
        check(lines[name] == text and grade == worst.grade,
              "player tile: %s's line is the check that holds them back most, in its grade" % name, (lines[name], text))
        fails = PR.ReadinessFails(p)
        reds = [x for x in fails.values() if x.grade == "bad"]
        check(not reds or worst.grade == "bad", "player tile: a red check holds a player back before any orange one")
    else:
        check_eq(lines[name], PR.ReadinessPhrase(p).text, "player tile: %s, every check green, says the phrase" % name)

# The tiles: each the party's rating, its bar as long as the score, dimmed when red or nobody gets experience
faction = PR.Get(PR.myGUID, "game.faction")
shown = [n for n, t in g.PR.DungeonPanelTiles().items() if t.IsShown(t)]
check_eq(sorted(shown), sorted(d.name for d in PR.DungeonsFor(faction).values()),
         "dungeon panel: a tile for each of the faction's dungeons")
bad = []
for n in shown:
    t = tile(g, n)
    r = PR.DungeonRating(t.d, g.PR.DungeonPanelPlayers())
    if abs(fill_share(t) - r.score / 100) > 0.01 or (t.GetAlpha(t) < 1) != bool(r.dimmed):
        bad.append((n, r.score, fill_share(t), t.GetAlpha(t), r.dimmed))
check_eq(bad, [], "dungeon tile: its bar as long as the party's score, dimmed exactly when red or nobody gets experience")
# Red over a red tile's painting, none over one dimmed only for experience (Holger in game, 20 Dec 2026)
bad = []
for n, t in g.PR.DungeonPanelTiles().items():
    if not t.IsShown(t):
        continue
    r = PR.DungeonRating(t.d, g.PR.DungeonPanelPlayers())
    want = 0.3 if r.dimmed and not r.nobodyXp else 0
    if abs(t.red.GetAlpha(t.red) - want) > 0.01:
        bad.append((n, t.red.GetAlpha(t.red), r.dimmed, r.nobodyXp))
check_eq(bad, [], "dungeon tile: a red tile's painting slightly red, a tile without experience only dimmed")
check(any(t.red.GetAlpha(t.red) > 0 for t in g.PR.DungeonPanelTiles().values() if t.IsShown(t)),
      "dungeon tile: this party has red tiles")
# Lit, from outside AllSet only (AllSet-Tests' button): no dimming, no red; off again, as before
g.PR.SetDungeonLit(True)
play(w, LEAD, 1)
lit_bad = [n for n, t in g.PR.DungeonPanelTiles().items() if t.IsShown(t) and (t.GetAlpha(t) < 0.99 or t.red.GetAlpha(t.red) > 0.01)]
check(g.PR.DungeonLit() and lit_bad == [], "dungeon panel lit: every tile fully lit, no red", lit_bad)
g.PR.SetDungeonLit(False)
play(w, LEAD, 1)
check(not g.PR.DungeonLit() and any(t.GetAlpha(t) < 1 for t in g.PR.DungeonPanelTiles().values() if t.IsShown(t)),
      "dungeon panel lit: off again, the dimming back")
# The fonts (Holger in game, 20 Dec 2026): the name a size larger, the levels and zone a size smaller
check_eq([g.AllSetDungeonName.fontSize, g.AllSetDungeonPart.fontSize, g.AllSetDungeonLine.fontSize], [11, 8, 9],
         "dungeon tile: the name 11 (its part 8), the levels and zone under it 9")
# A player with a role: the name after the role's disc
bt = g.PR.DungeonPanelPlayerTiles().Get(g.PR.DungeonPanelPlayerTiles(), w.guid(BORIN))
check_eq(list(bt.name.GetPoint(bt.name))[3], 5 + 11 + 3, "player tile: with a role the name starts after its disc")
grades = {PR.DungeonRating(tile(g, n).d, g.PR.DungeonPanelPlayers()).grade for n in shown}
check("warn" in grades or "good" in grades, "dungeon tile: a party around 20 is not red everywhere", grades)
hall = PR.DungeonRating(find(g, "Hall of Thanes"), g.PR.DungeonPanelPlayers())
check(hall.noXp[1] is not None and not hall.nobodyXp,
      "dungeon tile: Hall of Thanes (13-18): the players above 18 get no experience, the others still do")
check(PR.DungeonRating(find(g, "Stratholme"), g.PR.DungeonPanelPlayers()).dimmed,
      "dungeon tile: Stratholme is red for a party around 20, so dimmed")
# the score: the worse pull times the party's lowest own readiness
r = PR.DungeonRating(vc, g.PR.DungeonPanelPlayers())
own = min(x for x in (PR.Readiness(p) for p in ps) if x is not None)
want = round(min(PR.DungeonPullScore(r.ratio), PR.DungeonPullScore(r.bossRatio)) * own / 100)
check_eq(r.score, want, "dungeon rating: the worse of the two pulls' scores times the lowest own readiness")
check_eq(r.own, own, "dungeon rating: own readiness is the lowest of the players who have a score")

# No "No tank, no healer" any more (Holger in game, 20 Dec 2026: "drop text no tank no healer")
check(getattr(f, "missing", None) is None, "top bar: no missing roles at its right edge")

# The hovers
dm = tile(g, "The Deadmines")
dm.sc.OnEnter(dm)
tl = tip_lines(g)
check(tl[0] == "The Deadmines" and any(l.startswith("Levels") for l in tl) and any(l.startswith("Readiness") for l in tl)
      and any("Edwin VanCleef, " in l and l.startswith("Hardest pull") for l in tl)
      and any(l.startswith("Highest boss") and "(21)" in l for l in tl) and any(l.startswith("Runs") for l in tl)
      and any(l.startswith("Quests") for l in tl),
      "dungeon hover: the name, Levels, Readiness, Hardest pull, Highest boss (level), Runs, Quests", tl)
dm.sc.OnLeave(dm)
st = tile(g, "Stratholme")
st.sc.OnEnter(st)
tl = tip_lines(g)
check(any("over 200%" in l for l in tl), "dungeon hover: a pull above 200% of the party reads over 200%", tl)
check(any("the party would wipe" in l for l in tl), "dungeon hover: the footer says why a red tile is dimmed", tl)
st.sc.OnLeave(st)
pt = g.PR.DungeonPanelPlayerTiles().Get(g.PR.DungeonPanelPlayerTiles(), w.guid(BORIN))
pt.sc.OnEnter(pt)
tl = tip_lines(g)
keys = [k for k in ("Role", "Level", "Location", "Readiness", "Experience", "Hearthstone", "Quests ready")
        if not any(l.startswith(k) for l in tl)]
check_eq(keys, [], "player hover: Role, Level, Location, Readiness, Experience, Hearthstone, Quests ready")
check(any("Click for Borin's details panel." in l for l in tl), "player hover: the footer says what a click does", tl)
pt.sc.OnLeave(pt)
et = g.PR.DungeonPanelPlayerTiles().Get(g.PR.DungeonPanelPlayerTiles(), w.guid(ELI))
et.sc.OnEnter(et)
tl = tip_lines(g)
check(any(l.startswith("Offline") and "the last values AllSet heard" in l for l in tl),
      "player hover: an offline player's footer starts with Offline ...: the last values AllSet heard", tl)
et.sc.OnLeave(et)

# The clicks: a dungeon tile selects (again: unselects); a player tile opens that player's details panel
dm.sc.OnClick(dm, "LeftButton")
check(PR.DungeonPanelSelected() == "The Deadmines" and dm.rim[1].shown, "dungeon tile: a click selects it, a gold rim")
dm.sc.OnClick(dm, "LeftButton")
check(PR.DungeonPanelSelected() is None and not dm.rim[1].shown, "dungeon tile: a second click unselects it")
pt.sc.OnClick(pt, "LeftButton")
check(g.AllSetDetailsPanel.shown and g.AllSetDetailsPanel.guid == w.guid(BORIN),
      "player tile: a click opens that player's details panel")
PR.HideDetailsPanel()

# ---------------------------------------------------------------------------------------------------------------------
# A party change: a player going offline gets the line; the bars glide and the tiles fade (motion)
# ---------------------------------------------------------------------------------------------------------------------
w.members[1]["online"] = False; roster_update(w); play(w, LEAD, 3)
check(PR.DungeonPlayerLine(w.guid(BORIN))[0].startswith("Offline"), "player tile: a player who goes offline says it")
w.members[1]["online"] = True; roster_update(w); play(w, LEAD, 6)

before = {n: fill_share(tile(g, n)) for n in shown}
alpha0 = {n: tile(g, n).GetAlpha(tile(g, n)) for n in shown}
for m in w.members:
    m["level"] = 40
roster_update(w)
w.run(0.6)
f.sc.OnUpdate(f, 0.6)          # the panel's next look: new targets
d = g.PR.Motion.driver
w.run(0.2)
d.sc.OnUpdate(d, 0.2)
mid_bar = [n for n in shown if abs(fill_share(tile(g, n)) - before[n]) > 0.01
           and abs(fill_share(tile(g, n)) - PR.DungeonRating(tile(g, n).d, g.PR.DungeonPanelPlayers()).score / 100) > 0.01]
mid_fade = [n for n in shown if 0.42 + 0.01 < tile(g, n).GetAlpha(tile(g, n)) < 0.99]
check(mid_bar, "dungeon panel motion: a party change glides the bars (some mid-way)")
check(mid_fade, "dungeon panel motion: a party change fades tiles between dimmed and not (some mid-way)")
play(w, LEAD, 2)
landed = [n for n in shown if abs(fill_share(tile(g, n)) - PR.DungeonRating(tile(g, n).d, g.PR.DungeonPanelPlayers()).score / 100) > 0.01
          or (tile(g, n).GetAlpha(tile(g, n)) < 1) != bool(PR.DungeonRating(tile(g, n).d, g.PR.DungeonPanelPlayers()).dimmed)]
check_eq(landed, [], "dungeon panel motion: the bars and fades land on the party's new ratings")
check(not tile(g, "Scarlet Monastery (Cathedral)").GetAlpha(tile(g, "Scarlet Monastery (Cathedral)")) < 1
      or not PR.DungeonRating(find(g, "Scarlet Monastery (Cathedral)"), g.PR.DungeonPanelPlayers()).dimmed,
      "dungeon panel: a party of 40 sees the dungeons around 40 lit")

# Missing roles: everyone a damage dealer
for m in w.members:
    m["role"] = "DAMAGER"
roster_update(w); play(w, LEAD, 2)
check(getattr(f, "missing", None) is None, "top bar: no words for the missing roles, also with none there")
PR.HideDungeonPanel()
check(not f.IsShown(f), "dungeon panel: closes")

# ---------------------------------------------------------------------------------------------------------------------
# Alone, and the Horde
# ---------------------------------------------------------------------------------------------------------------------
solo = World([dict(name="Solo Person", cls="MAGE", addon=True, level=22, map="Elwynn Forest", faction="Horde")])
solo.fire(LEAD if LEAD in solo.clients else list(solo.clients)[0], "PLAYER_ENTERING_WORLD", True, False)
me = list(solo.clients)[0]
solo.run(10)
sg = solo.g(me)
sg.PR.Slash("dungeons")
solo.run(1)
sf = sg.AllSetDungeonPanel
check(sf.IsShown(sf), "dungeon panel: opens alone too")
check_eq(len(sg.PR.DungeonPanelPlayers()), 1, "dungeon panel: alone, your own tile only")
sshown = {n for n, t in sg.PR.DungeonPanelTiles().items() if t.IsShown(t)}
check("Ragefire Chasm" in sshown and "The Stockade" not in sshown, "dungeon panel: a Horde player sees the Horde's grid",
      sorted(sshown))

# Holger in game (20 Dec 2026, alone, Thorlas Verringtan): the name ran over the bars. Without a role it starts at the
# tile's edge, it fits on one line beside the level, and the bars and the line go under it.
th = World([dict(name="Thorlas Verringtan", cls="PALADIN", addon=True, level=25, map="Elwynn Forest")])
tme = list(th.clients)[0]
th.fire(tme, "PLAYER_ENTERING_WORLD", True, False)
th.run(10)
tg = th.g(tme)
tg.PR.Slash("dungeons")
th.run(1)
tt = tg.PR.DungeonPanelPlayerTiles().Get(tg.PR.DungeonPanelPlayerTiles(), tg.PR.myGUID)
# (the fake client places nothing on screen outside the visual tests: the anchors and sizes as AllSet sets them)
np_ = list(tt.name.GetPoint(tt.name))
rp_ = list(tt.ready.track.GetPoint(tt.ready.track))
check_eq((np_[0], np_[3], np_[4]), ("TOPLEFT", 5, -3), "player tile: without a role the name starts at the tile's edge")
check(not tt.role.IsShown(tt.role), "player tile: no role, no disc")
one = tt.name.GetStringHeight(tt.name)
check(one <= 12 and tt.name.GetStringWidth(tt.name) <= tt.name.GetWidth(tt.name),
      "player tile: Thorlas Verringtan fits on one line beside the level",
      (one, tt.name.GetStringWidth(tt.name), tt.name.GetWidth(tt.name)))
check_eq(5 + tt.name.GetWidth(tt.name) + 3 + max(14, tt.lvl.GetStringWidth(tt.lvl)) + 5, tt.GetWidth(tt),
         "player tile: the name's room stops before the level")
check_eq((rp_[0], rp_[3], rp_[4]), ("TOPLEFT", 5, -(3 + max(11, math.ceil(one)) + 4)),
         "player tile: the bars start under the name")
check(tt.GetHeight(tt) >= 3 + one + 4 + 2 * 3 + 2 + 4 + tt.line.GetStringHeight(tt.line),
      "player tile: the tile as tall as the name, the bars and the line", tt.GetHeight(tt))

# The Horde's own runs and quests (20 Dec 2026: the Horde research, dungeon-quest-filter/ladder/data/horde.json)
check_eq([d.name for d in PR.DUNGEON_RANGES.values() if d.estimate], [],
         "dungeon data: no dungeon is an estimate any more, the five Horde-only ones researched too")
brd = find(g, "Blackrock Depths (front)")
check_eq(list(PR.DungeonFacts(brd, "Horde")), ["3-4", 12], "dungeon facts: the Horde's runs and quests where they differ")
check_eq(list(PR.DungeonFacts(brd, "Alliance")), ["3-5", 10], "dungeon facts: the Alliance's runs and quests")
# Ruins of Lordaeron for both factions (Holger, 20 Dec 2026): in both grids, each faction's own runs and quests
ruins = find(g, "Ruins of Lordaeron")
check("Ruins of Lordaeron" in [d.name for d in PR.DungeonsFor("Alliance").values()]
      and "Ruins of Lordaeron" in [d.name for d in PR.DungeonsFor("Horde").values()],
      "dungeon grid: Ruins of Lordaeron in the Alliance's grid and the Horde's")
check_eq([list(PR.DungeonFacts(ruins, "Alliance")), list(PR.DungeonFacts(ruins, "Horde"))], [["1-2", 4], ["1", 6]],
         "dungeon facts: Ruins of Lordaeron's runs and quests for each faction")
check_eq(list(PR.DungeonFacts(find(g, "Ragefire Chasm"), "Horde")), ["5-8", 5],
         "dungeon facts: a Horde-only dungeon's own runs and quests")
check_eq(list(PR.DungeonFacts(find(g, "Stratholme"), "Horde")), ["1", 8],
         "dungeon facts: a Horde quest count without Horde runs keeps the runs")
for name, runs, quests in (("Blackrock Depths (front)", "3-4", "12"), ("Ragefire Chasm", "5-8", "5")):
    t = tile(sg, name)
    t.sc.OnEnter(t)
    tl = tip_lines(sg)
    check(any(l.startswith("Runs") and l.endswith(runs) for l in tl)
          and any(l.startswith("Quests") and l.endswith(quests) for l in tl),
          "dungeon hover: a Horde player reads the Horde's runs and quests (" + name + ")", tl)
    t.sc.OnLeave(t)
