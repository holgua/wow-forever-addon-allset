import math
"""The Dungeons tab of the AllSet window (DungeonPanel.lua, `/allset dungeons`; the window's side tabs, WindowTabs.lua):
the header's count and stand-in line, the faction's dungeons in level bands that fold, each tile's readiness for the
party (DungeonRating.lua, model D, the worse of the hardest pull and the highest boss; a party under five rated with
stand-ins), the tile hover with its chart (Hover.lua's d:Chart), the click, and the motion when the party changes, a
band folds, the tabs switch or the chart changes; the shipped data (DungeonData.lua)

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


def bar_share(r):
    """A tile's bar for a rating: as long as the score, a red one whole (Holger, 22 Dec 2026)"""
    return 1 if r.grade == "bad" and not r.nobodyXp else r.score / 100


def off_tile(t, r):
    """Whether a tile isn't as its rating asks: its bar, dimmed only without experience"""
    return abs(fill_share(t) - bar_share(r)) > 0.01 or (t.GetAlpha(t) < 1) != bool(r.nobodyXp)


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


def members(*spec, power=None):
    """(level, role) or (level, role, power) each; power: everyone's, None the typical player's"""
    lit = ", ".join("{ level = %s, role = %s, power = %s }" % ("nil" if m[0] is None else m[0], '"%s"' % m[1],
                                                                 (m[2] if len(m) > 2 else power) or "nil") for m in spec)
    return w.clients[LEAD].eval("{ %s }" % lit)


five = members((21, "TANK"), (21, "HEALER"), (21, "DAMAGER"), (21, "DAMAGER"), (21, "DAMAGER"))
def pull(*parts):
    return w.clients[LEAD].eval("{ %s }" % ", ".join("{ %d, %s }" % p for p in parts))


# Five at 100 Power make the fight score of before Power (20 Dec 2026): what a dungeon asks for didn't move
FIVE21 = ((21, "TANK"), (21, "HEALER"), (21, "DAMAGER"), (21, "DAMAGER"), (21, "DAMAGER"))
check(abs(PR.DungeonRatio(pull((21, 5.3)), members(*FIVE21, power=100)) - 1.0) < 1e-9,
      "dungeon model: five players at the pull's level and 100 Power, tank and healer, take a pull of 5.3 exactly")
no_healer = members((21, "TANK"), (21, "DAMAGER"), (21, "DAMAGER"), (21, "DAMAGER"), (21, "DAMAGER"), power=100)
strength = (2 + 4) / 5.75
check(abs(PR.DungeonRatio(pull((21, 5.3)), no_healer) - 1 / (strength * 0.7)) < 1e-9,
      "dungeon model: no healer: the roles' weights (a damage dealer in the healer's place) and 0.7")
alone = members((21, "NONE"), power=100)
check(abs(PR.DungeonRatio(pull((21, 5.3)), alone) - 1 / (1 / 5.75 * 0.49)) < 1e-9,
      "dungeon model: alone without a role: a damage dealer's weight, no tank and no healer (0.7 each)")
# A dungeon reads each player's Power (Holger, 21 Dec 2026): their strength times it, and the 0.7 of a missing tank or
# healer fades in with a weak one's; a Power not known is the typical one
weak = lambda **p: members(*[(21, r, p.get(r, 100)) for r in ("TANK", "HEALER", "DAMAGER", "DAMAGER", "DAMAGER")])
ratio = lambda m: PR.DungeonRatio(pull((21, 5.3)), m)
half = 1 / ((2 * 0.5 + 0.75 + 3) / 5.75 * (0.7 + 0.3 * 0.5))
check(abs(ratio(weak(TANK=50)) - half) < 1e-9,
      "dungeon model: a tank at 50 Power: half their strength, and half of what a missing tank costs", (ratio(weak(TANK=50)), half))
typical = PR.DUNGEON_MODEL.TYPICAL
check(ratio(members(*FIVE21)) == ratio(members(*FIVE21, power=typical)) > 1,
      "dungeon model: a Power not known counts as the typical one")
steps = [ratio(weak(**{r: n})) for r in ("TANK", "HEALER", "DAMAGER") for n in range(1, 101, 3)]
check(all(b < a for i in range(3) for a, b in zip(steps[i * 34:(i + 1) * 34], steps[i * 34 + 1:(i + 1) * 34])),
      "dungeon model: more Power never makes a fight harder, for any role")
check_eq(list(PR.DungeonMissing(no_healer)), [False, True], "dungeon model: the missing roles of a party (no healer)")
check(PR.DungeonRatio(pull((20, 3)), members((None, "TANK"))) is None, "dungeon model: no level known, no ratio")
# a pull of parts: each at its own level (a boss of 25 and wolves of 19): a level 20 party's load is each part's weight
# through the curve at its own level
mixed = pull((25, 1.875), (19, 1), (19, 1))
load = 1.875 * 1.04 ** 3 * 1.35 ** 2 + 2 * 1.12 ** -1
fives20 = members((20, "TANK"), (20, "HEALER"), (20, "DAMAGER"), (20, "DAMAGER"), (20, "DAMAGER"), power=100)
check(abs(PR.DungeonRatio(mixed, fives20) - load / 5.3) < 1e-9,
      "dungeon model: a pull's parts each at their own level: the adds below the party weigh less than the boss above")

# The starts, worked out at load by the model (no start ships): the lowest level where five players of that level with
# typical Power score green on both pulls (90% own readiness until 22 Dec 2026: no start moved); the design's own results (refine/dungeon-panel/dungeons.json, 20 Dec 2026)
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
         "dungeon data: every start worked out at load is the design's: five typical players green on both pulls")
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
check_eq(PR.DungeonArt("The Deadmines")[1], PR.DUNGEON_ART_SHAPE.classic,
         "dungeon art: a classic loading screen is cut out of its frame")
check_eq(PR.DungeonArt("Hall of Thanes")[1], PR.DUNGEON_ART_SHAPE.screen, "dungeon art: Forever's loading screens theirs")
c = coords("The Deadmines")                 # 2.46 into 142 x 64 (2.22): the full height, its sides cut
check(c[2] == 0.24 and c[3] == 0.76 and 0.02 < c[0] and abs(c[0] - (1 - c[1])) < 1e-4,
      "dungeon art: a classic painting on a narrower place keeps its height, between the frame's edges", c)
c = [round(v, 4) for v in PR.DungeonArtCoords(PR.DungeonArt("The Deadmines")[1], 165, 54)]     # the tile: 3.06
check(c[0] == 0.02 and c[1] == 0.98 and c[2] > 0.24 and abs((c[1] - c[0]) * 4 / 3 / (c[3] - c[2]) - 165 / 54) < 1e-2,
      "dungeon art: on the tile it keeps its width and its shape, clear of the logo and the wood", c)
c = coords("Hall of Thanes")                # 16:9 into 2.22: the same
check(c[0] == 0 and c[1] == 1 and abs((c[3] - c[2]) - (16 / 9) / (142 / 64)) < 1e-3,
      "dungeon art: a loading screen keeps its width, cut top and bottom", c)
c = [round(v, 4) for v in PR.DungeonArtCoords(w.clients[LEAD].eval("{ 0, 1, 0, 1, 4 }"), 142, 64)]
check(c[2] == 0 and c[3] == 1 and abs((c[1] - c[0]) - (142 / 64) / 4) < 1e-3 and abs(c[0] - (1 - c[1])) < 1e-4,
      "dungeon art: a wider painting keeps its height, its sides cut evenly", c)
lifts = {d.name: PR.DungeonArt(d.name)[2] if len(PR.DungeonArt(d.name)) > 2 else None for d in PR.DUNGEON_RANGES.values()}
check(lifts["The Stockade"] == 1 and lifts["Uldaman (front)"] == lifts["Uldaman (back)"] == 0.6 and lifts["The Deadmines"] == 0
      and lifts["Hall of Thanes"] is None and all(v is None or 0 <= v <= 1 for v in lifts.values()),
      "dungeon art: a dark classic painting is lifted, both parts alike, a bright one not, Forever's never", lifts)
check_eq([n for n in PR.DUNGEON_ART_LIFT if n not in list(PR.DUNGEON_ART)], [], "dungeon art: every lift names a painting")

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
# Unit: stand-ins for a party under five (Holger, 20 Dec 2026, title-tabs/decisions.md): at the party's average level
# rounded down, a missing tank first, then a missing healer, then damage; typical Power; none for five or no level known
# ---------------------------------------------------------------------------------------------------------------------
def stand(*spec):
    return [(s_.level, s_.role) for s_ in PR.DungeonStandIns(members(*spec)).values()]


check_eq(PR.DUNGEON_MODEL.SEATS, 5, "stand-ins: a party is rated as five")
check_eq(stand((25, "DAMAGER")), [(25, "TANK"), (25, "HEALER"), (25, "DAMAGER"), (25, "DAMAGER")],
         "stand-ins: alone, a tank, a healer and two damage dealers at your level")
check_eq(stand((25, "TANK"), (24, "DAMAGER")), [(24, "HEALER"), (24, "DAMAGER"), (24, "DAMAGER")],
         "stand-ins: a tank and a damage dealer (24.5): a healer and two damage dealers at 24, rounded down")
check_eq(stand((20, "HEALER"), (22, "NONE"), (23, "DAMAGER")), [(21, "TANK"), (21, "DAMAGER")],
         "stand-ins: three without a tank (a player without a role counts as damage): a tank, then damage")
check_eq(stand((20, "TANK"), (20, "HEALER"), (20, "DAMAGER"), (20, "DAMAGER")), [(20, "DAMAGER")],
         "stand-ins: four with a tank and a healer: one damage dealer")
check_eq(stand((20, "TANK"), (20, "HEALER"), (20, "DAMAGER"), (20, "DAMAGER"), (20, "DAMAGER")), [],
         "stand-ins: five, none")
check_eq(stand((None, "TANK"), (24, "DAMAGER")), [(24, "HEALER"), (24, "DAMAGER"), (24, "DAMAGER")],
         "stand-ins: a level not known doesn't count for the average")
check_eq(stand((None, "TANK")), [], "stand-ins: no level known, none")
check(all(s_.power is None and s_.stand for s_ in PR.DungeonStandIns(members((25, "DAMAGER"))).values()),
      "stand-ins: none has a Power of its own, so each counts as a typical player")
# The header's stand-in line
lone = members((25, "DAMAGER"))
check_eq(PR.DungeonStandInsLine(1, None, PR.DungeonStandIns(lone)),
         "Rated as a party of five: you and 4 stand-ins at level 25", "header: alone, you and 4 stand-ins")
check_eq(PR.DungeonStandInsLine(4, None, PR.DungeonStandIns(members((20, "TANK"), (20, "HEALER"), (20, "DAMAGER"), (21, "DAMAGER")))),
         "Rated as a party of five: your 4 and 1 stand-in at level 20", "header: four, your 4 and 1 stand-in")
check_eq(PR.DungeonStandInsLine(5, None, PR.DungeonStandIns(five)), "", "header: five, no stand-in line")

# A party under five is rated with its stand-ins: alone at 21 the same fights as five at 21 (a tank, a healer, three
# damage), the dimming from the one real player only
solo21 = members((21, "DAMAGER"))
rs = PR.DungeonRating(vc, None, solo21)
check(abs(rs.ratio - PR.DungeonRatio(vc.pullParts, members((21, "DAMAGER"), (21, "TANK"), (21, "HEALER"), (21, "DAMAGER"),
                                                             (21, "DAMAGER")))) < 1e-9,
      "stand-ins: alone at 21, the fights as a tank, a healer and two damage dealers at 21 beside you")
check(rs.noXp[1] is None and not rs.nobodyXp, "stand-ins: no-experience reads only the real players")

# The chart's levels (title-tabs/decisions.md): a fight's green level is where a standard party's ratio is 100%, its
# orange 120%; the party's level is the standard party that does as well on the worse fight
ch_ = PR.DungeonChart(vc, None, five)
check(abs(PR.DungeonRatio(vc.pullParts, members(*[(ch_.pull.green, r) for r in ("TANK", "HEALER", "DAMAGER", "DAMAGER", "DAMAGER")])) - 1.0) < 0.01,
      "chart: the hardest pull's green level is where a standard party takes it at 100%", ch_.pull.green)
check(abs(PR.DungeonRatio(vc.pullParts, members(*[(ch_.pull.warn, r) for r in ("TANK", "HEALER", "DAMAGER", "DAMAGER", "DAMAGER")])) - 1.2) < 0.01,
      "chart: its orange level is where a standard party takes it at 120%", ch_.pull.warn)
check(ch_.pull.warn < ch_.pull.green, "chart: the orange level is below the green one")
check(abs(ch_.party - 21) < 0.02, "chart: five at 21, a tank, a healer, three damage, are a standard party of 21", ch_.party)
r21 = PR.DungeonRating(vc, None, five)
worse_parts = vc.pullParts if r21.ratio >= r21.bossRatio else vc.bossParts
check_eq(r21.worse, "pull" if r21.ratio >= r21.bossRatio else "boss", "rating: the worse fight is named")
for name_, fight in (("pull", ch_.pull), ("boss", ch_.boss)):
    want_ = "good" if ch_.party >= fight.green - 1e-6 else "warn" if ch_.party >= fight.warn - 1e-6 else "bad"
    check_eq(fight.grade, want_, "chart: the %s's colour: green when the party's level reaches its green, orange its orange" % name_)
weak = members((21, "DAMAGER"), (21, "DAMAGER"), (21, "DAMAGER"), (21, "DAMAGER"), (21, "DAMAGER"))
chw = PR.DungeonChart(vc, None, weak)
check(chw.party < ch_.party, "chart: five damage dealers at 21 do as well as a lower standard party", chw.party)
check(abs(PR.DungeonRatio(worse_parts, members(*[(chw.party, r) for r in ("TANK", "HEALER", "DAMAGER", "DAMAGER", "DAMAGER")]))
          - max(PR.DungeonRatio(vc.pullParts, weak), PR.DungeonRatio(vc.bossParts, weak))) < 0.01,
      "chart: the party's level takes the worse fight as this party does")
check(PR.DungeonChart(vc, None, members((None, "TANK"))) is None, "chart: no level known, no chart")
# The party's level follows its Power (typical Power: 88)
def strong(power, *lr):
    ms = members(*lr)
    for m_ in ms.values():
        m_.power = power
    return ms
chl = PR.DungeonChart(vc, None, strong(60, *FIVE21))
check(chl.party < ch_.party - 0.5, "chart: five at 21 at Power 60 stand lower than at typical Power", (chl.party, ch_.party))
chh = PR.DungeonChart(vc, None, strong(100, *FIVE21))
check(chh.party > ch_.party + 0.2, "chart: at Power 100 higher", (chh.party, ch_.party))
check_eq(chl.partyGrade, PR.DungeonRating(vc, None, strong(60, *FIVE21)).grade, "chart: Your party's colour is the tile's")
# One enemy for both fights: one bar at the harder of the two; two enemies: none
hot = [d_ for d_ in PR.DUNGEON_RANGES.values() if d_.name == "Hall of Thanes"][0]
wcv = [d_ for d_ in PR.DUNGEON_RANGES.values() if d_.name == "Wailing Caverns"][0]
cho = PR.DungeonChart(hot, None, strong(70, (13, "TANK")))
check(cho.one is not None and cho.one.green == max(cho.pull.green, cho.boss.green),
      "chart: Hall of Thanes, one enemy: the harder of the pull and the boss")
check(PR.DungeonChart(wcv, None, five).one is None, "chart: Wailing Caverns, two enemies: no single fight")
check_eq(["%.1f" % x for x in (cho.party, cho.one.green)], ["12.6", "12.2"],
         "chart: Hall of Thanes a tank alone at 13 with Power 70 reads as the mock-up: 12.6, 12.2")
# The starts are the mock-up's (Holger asked, 22 Dec 2026)
MOCK_STARTS = {
    "Hall of Thanes": 13, "Ruins of Lordaeron": 15, "Wailing Caverns": 17,
    "Shadowfang Keep (front)": 19, "The Deadmines": 20, "Shadowfang Keep (back)": 22,
    "Blackfathom Deeps": 23, "The Stockade": 26, "Excavation Site": 26, "Gnomeregan (front)": 28,
    "City of Dalaran": 28, "Gnomeregan (back)": 29, "Scarlet Monastery (Graveyard)": 29,
    "Razorfen Kraul": 28, "Scarlet Monastery (Library)": 32, "Scarlet Monastery (Armory)": 35,
    "Uldaman (front)": 37, "Razorfen Downs": 38, "The Drowned City": 39,
    "Scarlet Monastery (Cathedral)": 39, "Krol'Dok Stronghold": 42, "Uldaman (back)": 43,
    "Zul'Farrak": 44, "Maraudon": 46, "Alcaz Island Prison": 49, "Sunken Temple": 51,
    "Blackrock Depths (front)": 53, "Dire Maul (East)": 53, "Blackrock Depths (back)": 55,
    "Blackrock Spire (Lower)": 56, "Dire Maul (West)": 56, "Blackmaw Hold": 57, "Scholomance": 57,
    "Stratholme": 57, "Dire Maul (North)": 58, "Shaper's Terrace": 59}
check_eq({d_.name: PR.DungeonStart(d_) for d_ in PR.DUNGEON_RANGES.values() if d_.name in MOCK_STARTS}, MOCK_STARTS,
         "dungeon starts: every dungeon's as in the mock-up")
# The count: green and orange, where somebody gets experience (Holger, 22 Dec 2026: at 25 with Shadowfang Keep front and
# back and Blackfathom Deeps green, The Stockade orange, the header said 3)
at25 = members((25, "DAMAGER", 75))
at25[1].guid = "Player-1"                  # who gets no experience is listed by GUID
cnt_, all_ = PR.DungeonReadyCount(PR.DungeonsFor("Alliance"), None, at25)
rated_ = {d.name: PR.DungeonRating(d, None, at25) for d in PR.DungeonsFor("Alliance").values()}
check_eq({n: r_.grade for n, r_ in rated_.items() if r_.grade != "bad" and not r_.nobodyXp},
         {"Shadowfang Keep (front)": "good", "Shadowfang Keep (back)": "good", "Blackfathom Deeps": "good", "The Stockade": "warn"},
         "header: alone at 25, three green dungeons and one orange")
check_eq((cnt_, all_), (4, 36), "header: the count is the green and the orange ones, of 36")

# ---------------------------------------------------------------------------------------------------------------------
# Integration: a party of five (Arin 21 tank, Borin 20 damage, Cira 19 healer, Dax 18 no AllSet, Eli 20 offline)
# ---------------------------------------------------------------------------------------------------------------------
g, f = open_panel(w)
check(f.IsShown(f), "dungeons tab: /allset dungeons opens it")
check_eq(f.title.GetText(f.title), "AllSet", "dungeons tab: the window's title is AllSet")
check_eq(g.PR.WindowTab(), "dungeons", "dungeons tab: the window shows the Dungeons tab")
ps = players(g)
check_eq([PR.Get(p, "game.name") for p in ps], [PR.Get(x, "game.name") for x in PR.FrameOrder().values()],
         "dungeons tab: the party rated is every member, in the order of the party frames")
check(getattr(f, "bar", None) is None, "dungeons tab: no players' top bar (no shared header)")

# The header: the count, no stand-in line for five
faction = PR.Get(PR.myGUID, "game.faction")
mem = PR.DungeonMembers(g.PR.DungeonPanelPlayers())
n_ready, n_all = PR.DungeonReadyCount(PR.DungeonsFor(faction), g.PR.DungeonPanelPlayers())
check_eq(f.count.GetText(f.count), "Your party is ready for %d of %d dungeons" % (n_ready, n_all),
         "header: a party: Your party is ready for N of 36 dungeons")
check_eq(f.stand.GetText(f.stand) or "", "", "header: a party of five, no stand-in line")

# The tiles: each the party's rating, its bar as long as the score (a red one whole), dimmed when nobody gets experience
shown = [n for n, t in g.PR.DungeonPanelTiles().items() if t.IsShown(t)]
check_eq(sorted(shown), sorted(d.name for d in PR.DungeonsFor(faction).values()),
         "dungeons tab: a tile for each of the faction's dungeons")
bad = []
for n in shown:
    t = tile(g, n)
    r = PR.DungeonRating(t.d, g.PR.DungeonPanelPlayers())
    if off_tile(t, r):
        bad.append((n, r.score, fill_share(t), t.GetAlpha(t), r.nobodyXp))
check_eq(bad, [], "dungeon tile: its bar as long as the party's score, whole when red, lit wherever somebody gets experience")
reds = [n for n in shown if PR.DungeonRating(tile(g, n).d, g.PR.DungeonPanelPlayers()).score == 0]
check(reds and all(fill_share(tile(g, n)) == 1 and tile(g, n).GetAlpha(tile(g, n)) == 1 for n in reds),
      "dungeon tile: a red dungeon that scores 0 is lit with its red bar whole", reds)
dm = tile(g, "The Deadmines")
check_eq((dm.GetWidth(dm), dm.GetHeight(dm)), (167, 56), "dungeon tile: 167 x 56")
check_eq(dm.ready.fill.GetHeight(dm.ready.fill), 6, "dungeon tile: its readiness bar 6 high")
def copy_of(name):
    c_ = tile(g, name).copy
    return c_.GetBlendMode(c_), bool(c_.IsShown(c_)), round(c_.GetAlpha(c_), 2)
check_eq([copy_of(n) for n in ("Hall of Thanes", "The Stockade", "Uldaman (front)", "The Deadmines")],
         [("MOD", True, 1), ("ADD", True, 1), ("ADD", True, 0.6), ("ADD", False, 0)],
         "dungeon tile: Forever's painting multiplied with itself, a dark classic one lifted, a bright one alone")
check(getattr(dm, "zone", None) is None, "dungeon tile: no zone on the tile (the hover has it)")
check_eq(dm.range.GetText(dm.range), "%d-%d" % (vc.start, vc.last), "dungeon tile: its levels at the top right")
sm = tile(g, "Scarlet Monastery (Cathedral)")
check(sm.name.GetText(sm.name) == "Scarlet Monastery" and sm.part.GetText(sm.part) == "(Cathedral)"
      and list(sm.part.GetPoint(sm.part))[:3][0] == "TOPLEFT",
      "dungeon tile: a split part on the name's second line")
check_eq([g.AllSetDungeonName.fontSize, g.AllSetDungeonPart.fontSize, g.AllSetDungeonLine.fontSize,
          g.AllSetDungeonCount.fontSize, g.AllSetDungeonStandIns.fontSize], [14, 11, 11, 14, 10],
         "dungeons tab: the name in Morpheus 14 (its part 11), the levels 11, the count 14, the stand-in line 10")
grades = {PR.DungeonRating(tile(g, n).d, g.PR.DungeonPanelPlayers()).grade for n in shown}
check("warn" in grades or "good" in grades, "dungeon tile: a party around 20 is not red everywhere", grades)
hall = PR.DungeonRating(find(g, "Hall of Thanes"), g.PR.DungeonPanelPlayers())
check(hall.noXp[1] is not None and not hall.nobodyXp,
      "dungeon tile: Hall of Thanes (13-18): the players above 18 get no experience, the others still do")
check_eq(PR.DungeonRating(find(g, "Stratholme"), g.PR.DungeonPanelPlayers()).grade, "bad",
         "dungeon tile: Stratholme is red for a party around 20")
r = PR.DungeonRating(vc, g.PR.DungeonPanelPlayers())
want = math.floor(min(PR.DungeonPullScore(r.ratio), PR.DungeonPullScore(r.bossRatio)) + 0.5)
check_eq(r.score, want, "dungeon rating: the worse of the two fights' scores, no cap by the lowest player")
check_eq([m.power for m in PR.DungeonMembers(g.PR.DungeonPanelPlayers()).values()], [PR.Power(p) for p in ps],
         "dungeon rating: each player's own Power, none for a player without a score")
# What only makes the group wait changes no dungeon: Arin's Drinks gone, his readiness falls, every score stays
scores = lambda: [PR.DungeonRating(d, g.PR.DungeonPanelPlayers()).score for d in PR.DUNGEON_RANGES.values()]
before = scores()
arin = w.guid(LEAD)
was = PR.Readiness(arin)
w.clients[LEAD].execute("_G.SAVED_DRINKS, PR.COST.drinks = PR.COST.drinks, function() return 0, 30 end; PR.ForgetCheckGrades()")
check(PR.Readiness(arin) < was and scores() == before,
      "dungeon rating: 30 minutes of drinking lower a player's readiness and move no dungeon", (was, PR.Readiness(arin)))
w.clients[LEAD].execute("PR.COST.drinks = _G.SAVED_DRINKS; PR.ForgetCheckGrades()")
w.clients[LEAD].execute("_G.SAVED_TALENTS, PR.COST.talents = PR.COST.talents, function() return 40, 0 end; PR.ForgetCheckGrades()")
after = scores()
check(all(a <= b for a, b in zip(after, before)) and after != before,
      "dungeon rating: 40% less Power lowers the dungeons, raises none")
w.clients[LEAD].execute("PR.COST.talents = _G.SAVED_TALENTS; PR.ForgetCheckGrades()")

# The bands: in the faction's order, each with its dungeons by start, 6 tiles to a row
bands_ = list(g.PR.DungeonPanelBands().values())
check_eq([b.label.GetText(b.label) for b in bands_],
         ["Level 10 to 19", "Level 20 to 29", "Level 30 to 39", "Level 40 to 49", "Level 50 to 57", "Level 58 to 60"],
         "bands: Level 10 to 19 ... Level 58 to 60")
check_eq(sum(len(b.list) for b in bands_), len(shown), "bands: every tile in one band")
b20 = bands_[1]
pts = [list(tile(g, d.name).GetPoint(tile(g, d.name)))[3:5] for d in b20.list.values()]
check_eq(pts[:7], [[2, -2], [173, -2], [344, -2], [515, -2], [686, -2], [857, -2], [2, -62]],
         "bands: 6 tiles to a row, 171 apart, the next row 60 down (inside the box, 2 in: its clip keeps the rim)")

# The body's height (Holger, 22 Dec 2026): every open band up to the screen's height, scrolled only past it
def body_wants():
    return 4 + 4 + sum(28 + (0 if g.PR.DungeonBandFolded(b.id) else math.ceil(len(b.list) / 6) * 60 + 4) for b in bands_ if len(b.list))
def body():
    return f.scroll.GetHeight(f.scroll)
UI = g.UIParent
tall = UI.h
check_eq(body(), min(PR.DungeonBodyMax(), body_wants()), "body: as high as its open bands, the screen's height at most")
UI.h = 2000
play(w, LEAD, 2)
check_eq((body(), f.GetHeight(f)), (body_wants(), body_wants() + 76), "body: on a high screen every open band shows, nothing to scroll")
UI.h = 600
play(w, LEAD, 2)
check_eq((body(), f.GetHeight(f)), (600 - 40 - 76, 560), "body: on a low screen the window stops 40 short of it, the body scrolls")
UI.h = tall
play(w, LEAD, 2)

# The selected tile's rim (2 around it) has its room on every side (Holger in game, 22 Dec 2026: cut off on the left of the
# first tile in a row): the body is a scroll frame and cuts what stands out of it
RIM = 2
cut = []
for b in bands_:
    hx, hy = list(b.head.GetPoint(b.head))[3:5]
    for d_ in b.list.values():
        t_ = tile(g, d_.name)
        tx, ty = list(t_.GetPoint(t_))[3:5]
        left, top = hx - RIM + tx, -hy + 26 - ty
        if not (left - RIM >= 0 and left + 167 + RIM <= f.scroll.GetWidth(f.scroll) and top - RIM >= 0
                and top + 56 + RIM <= f.content.GetHeight(f.content)):
            cut.append((d_.name, left, top))
check_eq(cut, [], "dungeon tile: the selected one's rim inside the body on every side, in every row")
check_eq(list(f.scroll.GetPoint(f.scroll))[3] + list(bands_[0].head.GetPoint(bands_[0].head))[3], 12,
         "body: the tiles still start 12 from the window's edge, under the header's")

# The hover: the name, the chart, The party, The fights, The dungeon (title-tabs/decisions.md, variant C)
dm.sc.OnEnter(dm)
tl = tip_lines(g)
T = g.SHOWN_TIP()
chart_, bars_, line_ = PR.HoverChartDrawn(T)
ch5 = PR.DungeonChart(vc, g.PR.DungeonPanelPlayers())
heads_ = [l for l in tl if l in ("The party", "The fights", "The dungeon")]
check(tl[0] == "The Deadmines" and heads_ == ["The party", "The fights", "The dungeon"],
      "dungeon hover: the name, then The party, The fights, The dungeon", tl)
for k in ("Arin", "Borin", "Cira", "Dax", "Eli", "Pull and boss", "Suggested level range", "Zone", "Quests"):
    check(any(l.startswith(k) for l in tl), "dungeon hover: a row %s" % k, tl)
for k in ("Readiness", "Runs", "Levels", "No experience"):
    check(not any(l.startswith(k) for l in tl), "dungeon hover: no %s row" % k, tl)
check("Edwin VanCleef" in " ".join(tl[tl.index("The fights"):tl.index("The dungeon")]).replace("    ", " ")
      and any(l.startswith("Zone") and l.endswith("Westfall") for l in tl)
      and any(l.startswith("Suggested level range") and l.endswith("%d-%d" % (vc.start, vc.last)) for l in tl),
      "dungeon hover: the fights by name (no level), the zone, the suggested level range", tl)
check(any(l.startswith("Dax") and l.endswith("No AllSet") for l in tl), "dungeon hover: a player without AllSet says it", tl)
check(chart_ is not None and len(bars_) == 2, "dungeon hover: the chart, two bars (one enemy for both fights)")
check(any(l.startswith("Pull and boss") for l in tl) and not any(l.startswith("Highest boss") for l in tl),
      "dungeon hover: one row for one enemy", tl)
heights = list(bars_.values())
one_ = ch5.one
lo_ = math.floor(min(ch5.party, one_.warn) - 0.25)
hi_ = math.ceil(max(ch5.party, one_.green) + 0.25)
at_ = lambda v: 56 * (v - lo_) / (hi_ - lo_)
check_eq((chart_.lo, chart_.hi), (lo_, hi_), "dungeon hover chart: whole levels, a quarter level clear of every value")
check(abs(heights[0] - at_(ch5.party)) < 1e-6 and heights[1] == 56,
      "dungeon hover chart: Your party's bar at its level, the fight's column as high as the chart", heights)
check(abs(line_ - heights[0]) < 1e-6, "dungeon hover chart: the dashed line at Your party's bar", (line_, heights[0]))
# The fight's zones (Holger, 22 Dec 2026: "go with C colour zones"): red up to its orange level, orange up to its green
def zones(c, i):
    b = c.bars[i]
    return [z.GetHeight(z) for z in b.zones.values() if z.shown]
check_eq(zones(chart_, 1), [], "dungeon hover chart: Your party's bar has no zones")
check(all(abs(a - b) < 1e-6 for a, b in zip(zones(chart_, 2), (at_(one_.green), at_(one_.warn)))) and len(zones(chart_, 2)) == 2,
      "dungeon hover chart: the fight orange up to its green level, red up to its orange", zones(chart_, 2))
rgb = lambda t: tuple(round(x, 2) for x in (t.r, t.g, t.b))
bar_rgb = {k: tuple(round(x, 2) for x in v.values()) for k, v in PR.GRADE_BAR.items()}
check_eq([rgb(chart_.bars[2])] + [rgb(z) for z in chart_.bars[2].zones.values()],
         [bar_rgb["good"], bar_rgb["warn"], bar_rgb["bad"]], "dungeon hover chart: the zones in the grades' colours")
# each fight's name under its bar in its colour; the fights' rows in the same colour
ov = PR.HoverOverlay(T)
grade_text = {k: tuple(round(x, 2) for x in v.values()) for k, v in PR.GRADE_TEXT.items()}
def colour_of(text):
    for i in range(1, ov.tused + 1):
        t_ = ov.texts[i]
        if t_.GetText(t_) == text and t_.shown:
            return tuple(round(x, 2) for x in list(t_.GetTextColor(t_))[:3])
for nm, gr in (("Edwin VanCleef", ch5.one.grade), ("lvl %.1f" % ch5.one.green, ch5.one.grade),
               ("lvl %.1f" % ch5.party, ch5.partyGrade)):
    check_eq(colour_of(nm), grade_text[gr], "dungeon hover chart: %s under its bar in its grade's colour" % nm)
check(all(colour_of(x) is not None for x in ("Your party", "Pull and boss", str(lo_), str(hi_))),
      "dungeon hover chart: the bars' labels and the scale's two ends")
check(chart_.axis.IsShown(chart_.axis) and list(chart_.axis.GetPoint(chart_.axis))[4] == -56,
      "dungeon hover chart: a line along the bars' feet")
scale = lambda text: tuple(PR.HoverChartScale(w.clients[LEAD].eval("{ %s }" % text), None))
check_eq([scale(", ".join("{ value = %s }" % v for v in vs)) for vs in ((12.2, 13.0, 12.6), (25.0, 25.1), (24.9, 25.1), (19.9, 57))],
         [(11, 14), (24, 26), (24, 26), (19, 58)],
         "chart scale: whole levels with room at both ends, a party at exactly 25.0 as at 24.9 (Holger's Stockade)")
check_eq(scale("{ value = 25 }, { value = 25.09, warn = 23.9 }"), (23, 26), "chart scale: a fight's orange level has its room too")
dm.sc.OnLeave(dm)
# Two enemies: three bars and a row for each fight, no text wider than its column by more than the gap of 4
wt = tile(g, "Wailing Caverns")
wt.sc.OnEnter(wt)
c4, b4, l4 = PR.HoverChartDrawn(g.SHOWN_TIP())
check_eq([b.label for b in c4.list.values()], ["Your party", "Hardest pull", "Highest boss"],
         "dungeon hover chart: two enemies, three bars in this order")
check(len(b4) == 3 and [len(zones(c4, i)) for i in (1, 2, 3)] == [0, 2, 2] and abs(l4 - b4[1]) < 1e-6 and all(b.level == "lvl %.1f" % b.value for b in c4.list.values()),
      "dungeon hover chart: each with its exact level, the dashed line at Your party's")
tl = tip_lines(g)
check(any(l.startswith("Hardest pull  ") and l.endswith("Lord Pythas") for l in tl) and any(l.startswith("Highest boss  ") for l in tl),
      "dungeon hover: two enemies, a row each", tl)
# The chart's room (Holger, 22 Dec 2026: the "26" crowded the name, a gap of 22 under the last text where sections have 10):
# 4 above the scale's top number, and blank lines that end exactly on the last text, the last one as high as what is left
rows4, last4 = PR.HoverChartRows(c4.list)
room4 = PR.HoverChartRoom(c4.list)
check_eq(room4, 4 + PR.HoverChartHeight(c4.list), "dungeon hover chart: the room is the chart's height and 4 above it")
check(1 <= last4 <= 10 and 12 * (rows4 - 1) + last4 == room4,
      "dungeon hover chart: the blank lines end on the chart's last text, no spare line height", (rows4, last4, room4))
for bars_n in (1, 2, 3):
    for lines_n in (0, 1, 2, 3, 4, 5):
        fake = w.clients[LEAD].eval("{ %s }" % ", ".join("{ value = 20, label = 'a', name = '%s', level = 'x' }" % " ".join(["w"] * lines_n) for _ in range(bars_n)))
        r_, l_ = PR.HoverChartRows(fake)
        rm_ = PR.HoverChartRoom(fake)
        check(rm_ < 11 or 12 * (r_ - 1) + l_ == rm_, "chart room: %d bars, %d name lines: no spare" % (bars_n, lines_n), (r_, l_, rm_))
check_eq(list(c4.GetPoint(c4))[4], -4, "dungeon hover chart: drawn 4 below its first line, the top number clear of the name")
wt.sc.OnLeave(wt)
# No "no experience" note on a row: Hall of Thanes (13-18) has players above 18
ht = tile(g, "Hall of Thanes")
ht.sc.OnEnter(ht)
ov = PR.HoverOverlay(g.SHOWN_TIP())
check(not any("experience" in (t.GetText(t) or "") for t in ov.texts.values() if t.IsShown(t)),
      "dungeon hover: no \"no experience\" note after a name, the dimmed tile says it")
check(not any("experience" in l for l in tip_lines(g)), "dungeon hover: no experience line", tip_lines(g))
ht.sc.OnLeave(ht)
st = tile(g, "Stratholme")
st.sc.OnEnter(st)
_, sbars, _ = PR.HoverChartDrawn(g.SHOWN_TIP())
sch = PR.DungeonChart(find(g, "Stratholme"), g.PR.DungeonPanelPlayers())
check(sch.pull.grade == "bad" or sch.boss.grade == "bad", "dungeon hover chart: Stratholme's fights red for a party around 20")
st.sc.OnLeave(st)
# The hover's width: as wide as a hover gets (the chart's room)
dm.sc.OnEnter(dm)
check(g.SHOWN_TIP().minWidth in (None, 250), "dungeon hover: as wide as a hover gets (recorded only in the visual tests)")
dm.sc.OnLeave(dm)

# The click: a dungeon tile selects (again: unselects)
dm.sc.OnClick(dm, "LeftButton")
check(PR.DungeonPanelSelected() == "The Deadmines" and dm.rim[1].shown, "dungeon tile: a click selects it, a gold rim")
dm.sc.OnClick(dm, "LeftButton")
check(PR.DungeonPanelSelected() is None and not dm.rim[1].shown, "dungeon tile: a second click unselects it")

# ---------------------------------------------------------------------------------------------------------------------
# A band folds: its tiles fade out, its lamps fade in, the bands below glide up; saved; opens again
# ---------------------------------------------------------------------------------------------------------------------
def band_y(b):
    return -list(b.head.GetPoint(b.head))[4]


b10, b30 = bands_[0], bands_[2]
y30 = band_y(b30)
b10.head.sc.OnClick(b10.head, "LeftButton")
d = g.PR.Motion.driver
w.run(0.2)
d.sc.OnUpdate(d, 0.2)
check(g.PR.DungeonBandFolded("10-19") and PR.Setting("dungeonFolded")["10-19"], "bands: a click folds a band, saved")
check(0 < b10.box.GetAlpha(b10.box) < 1 and 0 < b10.lampRow.GetAlpha(b10.lampRow) < 1,
      "band fold motion: its tiles fade out and its lamps in (mid-way)",
      (b10.box.GetAlpha(b10.box), b10.lampRow.GetAlpha(b10.lampRow)))
check(y30 - 60 < band_y(b30) < y30, "band fold motion: the bands below glide up (mid-way)", (y30, band_y(b30)))
play(w, LEAD, 2)
check(not b10.box.shown and b10.lampRow.GetAlpha(b10.lampRow) == 1 and band_y(b30) == y30 - 64,
      "band fold motion: lands folded, its row (60) and its foot (4) higher", band_y(b30))
lamps_ = [l for l in b10.lamps.values() if l.shown]
check_eq(len(lamps_), len(b10.list), "bands: folded, a lamp per dungeon on its header row")
bar_c = {k: tuple(round(x, 2) for x in v.values()) for k, v in PR.GRADE_BAR.items()}
lc = []
for l in lamps_:
    r_ = PR.DungeonRating(l.d, g.PR.DungeonPanelPlayers())
    got = tuple(round(x, 2) for x in (l.fill.cr, l.fill.cg, l.fill.cb))
    want_ = bar_c[r_.grade] if not r_.nobodyXp else (0.25, 0.24, 0.22)
    if got != want_:
        lc.append((l.d.name, got, want_))
check_eq(lc, [], "bands: each lamp in its dungeon's grade's colour, grey where nobody gets experience")
l0 = lamps_[0]
l0.sc.OnEnter(l0)
check(tip_lines(g)[0] == l0.d.name, "bands: a lamp's hover is its dungeon's")
l0.sc.OnLeave(l0)
b10.head.sc.OnClick(b10.head, "LeftButton")
play(w, LEAD, 2)
check(not g.PR.DungeonBandFolded("10-19") and b10.box.shown and band_y(b30) == y30, "bands: a second click opens it again")

# ---------------------------------------------------------------------------------------------------------------------
# A band opening or folding never draws its tiles over what is below (Holger, 22 Dec 2026: the tiles showed at full size
# while the headers below were still gliding): the box's height moves with the headers and clips its tiles
# ---------------------------------------------------------------------------------------------------------------------
def box_bottom(b):
    return -list(b.head.GetPoint(b.head))[4] + 24 + 2 + b.box.GetHeight(b.box)


def overlaps():
    """Every frame's worst case: how far a visible box reaches below the next visible header's top, and whether
    some box is partly open (so the check isn't empty)."""
    shown_ = [b for b in bands_ if b.list]
    worst, partial = 0, False
    for b, nxt in zip(shown_, shown_[1:]):
        if b.box.shown:
            worst = max(worst, box_bottom(b) - (-list(nxt.head.GetPoint(nxt.head))[4]))
            partial = partial or 0 < b.revealH < b.full
    return worst, partial


def watch(w, seconds):
    worst, partial, steps = 0, False, int(seconds / 0.05)
    for _ in range(steps):
        w.run(0.05)
        if d.sc.OnUpdate:
            d.sc.OnUpdate(d, 0.05)
        o, p_ = overlaps()
        worst, partial = max(worst, o), partial or p_
    return worst, partial


check(all(b.box.clips for b in bands_), "band motion: every band's box clips its tiles")
for label, want in (("folding one band", [b10]), ("opening it again", [b10])):
    b10.head.sc.OnClick(b10.head, "LeftButton")
    worst, partial = watch(w, 0.8)
    check(worst <= 0.001 and partial, "band motion: %s, no tile reaches below the next header at any moment" % label, (worst, partial))
for label, fold in (("folding every band", True), ("opening every band", False)):
    for b in bands_:                                     # what the menu's Collapse all and Expand all do: every band at once
        if b.list and g.PR.DungeonBandFolded(b.id) != fold:
            b.head.sc.OnClick(b.head, "LeftButton")
    worst, partial = watch(w, 0.8)
    check(worst <= 0.001 and partial, "band motion: %s at once, no tile reaches below the next header at any moment" % label, (worst, partial))
play(w, LEAD, 2)
for b in bands_:                                         # open again, as the tests below expect
    if b.list and g.PR.DungeonBandFolded(b.id):
        b.head.sc.OnClick(b.head, "LeftButton")
play(w, LEAD, 2)
check_eq([(b.box.shown, b.box.GetHeight(b.box)) for b in bands_ if b.list],
         [(True, math.ceil(len(b.list) / 6) * 60 - 4 + 4) for b in bands_ if b.list],
         "band motion: lands open, each box its rows and the rim's room")

# ---------------------------------------------------------------------------------------------------------------------
# The View menu (Holger, 22 Dec 2026: the party panel's, on this tab too): Expand all and Collapse all for the bands
# ---------------------------------------------------------------------------------------------------------------------
VM = f.viewMenu
shown_ids = [b.id for b in bands_ if b.list]
check(f.view is not None and VM is not f.view and VM.GetName(VM) == "AllSetDungeonViewMenu" and not VM.IsShown(VM),
      "view: the Dungeons tab has its View button and a closed menu")
f.view.sc.OnClick(f.view, "LeftButton")
check(VM.IsShown(VM), "view: a click on View opens its menu")


def grey_(b):
    return abs(b.label.r - 1) > 0.01


def folded_ids():
    return [i for i in shown_ids if g.PR.DungeonBandFolded(i)]


check(grey_(VM.expand) and not grey_(VM.collapse), "view: all bands open, Expand all is grey and Collapse all isn't")
VM.expand.sc.OnClick(VM.expand, "LeftButton")
check(VM.IsShown(VM) and not folded_ids(), "view: a click on the grey Expand all changes nothing and leaves the menu open")
VM.collapse.sc.OnClick(VM.collapse, "LeftButton")
worst_, partial_ = watch(w, 0.8)                         # the menu's own command, frame by frame
check(worst_ <= 0.001 and partial_, "view: Collapse all moves through the band motion, no tile reaches below the next header",
      (worst_, partial_))
play(w, LEAD, 2)
check(folded_ids() == shown_ids and not VM.IsShown(VM), "view: Collapse all folds every band and closes the menu", folded_ids())
check(set(PR.Setting("dungeonFolded")) == set(shown_ids), "view: Collapse all is saved")
check(all(not b.box.shown and b.lampRow.GetAlpha(b.lampRow) == 1 for b in bands_ if b.list), "view: folded, every band shows its lamps")
f.view.sc.OnClick(f.view, "LeftButton")
check(grey_(VM.collapse) and not grey_(VM.expand), "view: all folded, Collapse all is grey and Expand all isn't")
b10.head.sc.OnClick(b10.head, "LeftButton")
play(w, LEAD, 2)
check(not grey_(VM.collapse) and not grey_(VM.expand), "view: one band opened, both commands white")
VM.expand.sc.OnClick(VM.expand, "LeftButton")
worst_, partial_ = watch(w, 0.8)
check(worst_ <= 0.001 and partial_, "view: Expand all moves through the band motion, no tile reaches below the next header",
      (worst_, partial_))
play(w, LEAD, 2)
check(not folded_ids() and not VM.IsShown(VM) and band_y(b30) == y30, "view: Expand all opens every band and closes the menu")
f.view.sc.OnClick(f.view, "LeftButton")
f.view.sc.OnClick(f.view, "LeftButton")
check(not VM.IsShown(VM), "view: a click on View again closes the menu")
f.view.sc.OnClick(f.view, "LeftButton")
f.sc.OnHide(f)
check(not VM.IsShown(VM), "view: closing the window closes the menu")

# ---------------------------------------------------------------------------------------------------------------------
# The side tabs: Party and Dungeons; a click opens the other in the window's place, its content fading in
# ---------------------------------------------------------------------------------------------------------------------
tabs_ = g.PR.WindowTabButtons(f)
check(tabs_.party is not None and tabs_.dungeons is not None and tabs_.dungeons.checked and not tabs_.party.checked,
      "side tabs: Party and Dungeons on the window, Dungeons lit")
check(tabs_.party.icon.tex.endswith("Media\\AllSet") and tabs_.dungeons.icon.tex.endswith("Media\\Dungeons"),
      "side tabs: AllSet's thumbs-up for Party, the gate for Dungeons")
check_eq((tabs_.party.GetWidth(tabs_.party), tabs_.party.GetHeight(tabs_.party)), (32, 32),
         "side tabs: without the game's window template, the classic 32 px tab")
tabs_.party.sc.OnEnter(tabs_.party)
_ln = g.PR.TooltipLines(g.SHOWN_TIP())[1]
check(_ln and _ln.left == "Details" and abs(_ln.lc[2] - 0.82) < 0.01, "side tabs: the hover is the tab's name in gold, like the game's side tabs'")
tabs_.party.sc.OnLeave(tabs_.party)
f.left, f.top = 300, 700
tabs_.party.sc.OnClick(tabs_.party, "LeftButton")
pp = g.AllSetPartyPanel
check(pp.IsShown(pp) and not f.IsShown(f) and g.PR.WindowTab() == "party", "side tabs: Party opens the party panel in the window")
check_eq(pp.title.GetText(pp.title), "AllSet", "side tabs: the party panel's title is AllSet too")
ppt = list(pp.GetPoint(pp))
check_eq((ppt[0], ppt[3], ppt[4]), ("TOPLEFT", 300, 700), "side tabs: the Party tab opens in the window's place")
w.run(0.15)
d.sc.OnUpdate(d, 0.15)
check(0 < pp.body.GetAlpha(pp.body) < 1, "tab switch motion: the tab's content fades in (mid-way)", pp.body.GetAlpha(pp.body))
play(w, LEAD, 1)
check_eq(pp.body.GetAlpha(pp.body), 1, "tab switch motion: lands shown")
ptabs = g.PR.WindowTabButtons(pp)
# Each window lights only its own tab, after switching both ways (Holger in game, 21 Dec 2026: "both tabs look selected")
def lit_tabs(tabs):
    return [k for k in ("party", "dungeons") if tabs[k].checked or (tabs[k].modern and tabs[k].selected.shown)]
check_eq((lit_tabs(ptabs), lit_tabs(tabs_)), (["party"], ["dungeons"]), "side tabs: Party clicked, each window lights its own tab")
pp.left, pp.top = 300, 700
ptabs.dungeons.sc.OnClick(ptabs.dungeons, "LeftButton")
check(f.IsShown(f) and not pp.IsShown(pp), "side tabs: Dungeons opens the Dungeons tab again")
check_eq((lit_tabs(ptabs), lit_tabs(tabs_)), (["party"], ["dungeons"]), "side tabs: and back, each window still lights its own tab")
tabs_.dungeons.sc.OnClick(tabs_.dungeons, "LeftButton")
check(f.IsShown(f) and lit_tabs(tabs_) == ["dungeons"], "side tabs: a click on the tab shown keeps the window and its light")
check_eq([list(t_.GetPoint(t_))[3:5] for t_ in (ptabs.party, ptabs.dungeons)],
         [list(t_.GetPoint(t_))[3:5] for t_ in (tabs_.party, tabs_.dungeons)], "side tabs: at the same place on both windows")
play(w, LEAD, 1)
# the minimap button (22 Dec 2026): left-click the Party tab, right-click the Dungeons tab, each closes its own tab
g.PR.MinimapClick(None, "RightButton")
check(not f.IsShown(f) and not pp.IsShown(pp), "window: the minimap's right-click closes it on the Dungeons tab")
g.PR.MinimapClick(None, "LeftButton")
check(pp.IsShown(pp) and not f.IsShown(f), "window: closed, the minimap's left-click opens it on Party")
g.PR.MinimapClick(None, "RightButton")
check(f.IsShown(f) and not pp.IsShown(pp), "window: the minimap's right-click on the Party tab switches to Dungeons")
g.PR.MinimapClick(None, "LeftButton")
check(pp.IsShown(pp) and not f.IsShown(f), "window: the minimap's left-click on the Dungeons tab switches to Party")
g.PR.MinimapClick(None, "LeftButton")
check(not pp.IsShown(pp), "window: the minimap's left-click on the Party tab closes it")
g.PR.ShowWindowTab("party")
g.PR.Slash("dungeons")
check(f.IsShown(f) and not pp.IsShown(pp), "window: /allset dungeons from the Party tab switches to Dungeons")
g.PR.Slash("dungeons")
check(not f.IsShown(f), "window: /allset dungeons on the Dungeons tab closes it")
g.PR.Slash("dungeons")
play(w, LEAD, 1)

# ---------------------------------------------------------------------------------------------------------------------
# A party change: the bars glide and the tiles fade (motion); the hover's chart glides while it shows
# ---------------------------------------------------------------------------------------------------------------------
before = {n: fill_share(tile(g, n)) for n in shown}
dm.sc.OnEnter(dm)
_, h0, _ = PR.HoverChartDrawn(g.SHOWN_TIP())
h0 = list(h0.values())
z0 = zones(PR.HoverChartDrawn(g.SHOWN_TIP())[0], 2)
for m in w.members:
    m["level"] = 40
roster_update(w)
w.run(0.6)
f.sc.OnUpdate(f, 0.6)          # the panel's next look: new targets (the hover drawn again too)
w.run(0.2)
d.sc.OnUpdate(d, 0.2)
mid_bar = [n for n in shown if abs(fill_share(tile(g, n)) - before[n]) > 0.01
           and abs(fill_share(tile(g, n)) - bar_share(PR.DungeonRating(tile(g, n).d, g.PR.DungeonPanelPlayers()))) > 0.01]
mid_fade = [n for n in shown if 0.42 + 0.01 < tile(g, n).GetAlpha(tile(g, n)) < 0.99]
check(mid_bar, "dungeons tab motion: a party change glides the bars (some mid-way)")
check(mid_fade, "dungeons tab motion: a party change fades tiles between dimmed and not (some mid-way)")
chart2, h1, _ = PR.HoverChartDrawn(g.SHOWN_TIP())
h1 = list(h1.values())
drawn_h = [chart2.bars[i].GetHeight(chart2.bars[i]) for i in (1, 2)]
check(h1 != h0 and any(abs(a - b) > 0.5 and abs(a - c) > 0.5 for a, b, c in zip(drawn_h, h0, h1)),
      "chart motion: the bars glide to the party's new levels while the hover shows (mid-way)", (h0, drawn_h, h1))
zmid = zones(chart2, 2)
play(w, LEAD, 2)
chart3, h2, _ = PR.HoverChartDrawn(g.SHOWN_TIP())
check(all(abs(chart3.bars[i].GetHeight(chart3.bars[i]) - list(h2.values())[i - 1]) < 1e-6 for i in (1, 2)),
      "chart motion: the bars land on their targets")
z2 = zones(chart3, 2)
check(z0 != z2 and all(min(a, c) + 0.01 < b < max(a, c) - 0.01 for a, b, c in zip(z0, zmid, z2)),
      "chart motion: a fight's zones glide with the scale (mid-way) and land", (z0, zmid, z2))
dm.sc.OnLeave(dm)
landed = [n for n in shown if off_tile(tile(g, n), PR.DungeonRating(tile(g, n).d, g.PR.DungeonPanelPlayers()))]
check_eq(landed, [], "dungeons tab motion: the bars and fades land on the party's new ratings")
# Only the dungeons too low for everyone are dimmed, their bar grey
low_ = [n for n in shown if PR.DungeonRating(tile(g, n).d, g.PR.DungeonPanelPlayers()).nobodyXp]
grey_ = {tuple(round(x, 2) for x in (t_.ready.fill.cr, t_.ready.fill.cg, t_.ready.fill.cb)) for t_ in (tile(g, n) for n in low_)}
check("The Deadmines" in low_ and grey_ == {(0.54, 0.52, 0.49)}, "dungeon tile: nobody gets experience: dimmed, its bar grey", (low_, grey_))
n40 = PR.DungeonReadyCount(PR.DungeonsFor(faction), g.PR.DungeonPanelPlayers())[0]
check_eq(f.count.GetText(f.count), "Your party is ready for %d of %d dungeons" % (n40, n_all), "header: the count follows the party")
for m, lv in zip(w.members, (21, 20, 19, 18, 20)):
    m["level"] = lv
roster_update(w); play(w, LEAD, 3)

# A player leaves (four, then three): stand-ins take the seats, the header says so, tiles and hover follow
dax_ = w.members.pop(3); roster_update(w); play(w, LEAD, 4)
check_eq(len(players(g)), 4, "party change: four players rated")
check_eq(f.stand.GetText(f.stand), "Rated as a party of five: your 4 and 1 stand-in at level 20",
         "header: four, one stand-in at the average level (19.75: 20 rounded... down: 19)" if False else
         "header: four players, one stand-in at their average level rounded down")
eli_ = w.members.pop(3); roster_update(w); play(w, LEAD, 4)
three = PR.DungeonStandIns(PR.DungeonMembers(g.PR.DungeonPanelPlayers()))
check_eq([(s_.level, s_.role) for s_ in three.values()], [(20, "DAMAGER"), (20, "DAMAGER")],
         "party change: three with a tank and a healer: two damage stand-ins at 20")
check_eq(f.stand.GetText(f.stand), "Rated as a party of five: your 3 and 2 stand-ins at level 20",
         "header: three players and 2 stand-ins")
bad = [n for n in shown if off_tile(tile(g, n), PR.DungeonRating(tile(g, n).d, g.PR.DungeonPanelPlayers()))]
check_eq(bad, [], "party change: the tiles follow the party of three with its stand-ins")
dm.sc.OnEnter(dm)
tl = tip_lines(g)
check(any(l.startswith("Arin") for l in tl) and not any(l.startswith("Dax") or l.startswith("Eli") for l in tl),
      "party change: the hover's party lists the three", tl)
dm.sc.OnLeave(dm)
w.members.insert(3, eli_); w.members.insert(3, dax_); roster_update(w); play(w, LEAD, 4)
check_eq(f.stand.GetText(f.stand) or "", "", "party change: five again, no stand-in line")
PR.HideDungeonPanel()
check(not f.IsShown(f), "dungeons tab: closes")

# ---------------------------------------------------------------------------------------------------------------------
# Alone, and the Horde
# ---------------------------------------------------------------------------------------------------------------------
solo = World([dict(name="Solo Person", cls="MAGE", addon=True, level=22, map="Elwynn Forest", faction="Horde", window=True)])
me = list(solo.clients)[0]
solo.fire(me, "PLAYER_ENTERING_WORLD", True, False)
solo.run(10)
sg = solo.g(me)
sg.PR.Slash("dungeons")
solo.run(1)
sf = sg.AllSetDungeonPanel
check(sf.IsShown(sf), "dungeons tab: opens alone too")
check_eq(len(sg.PR.DungeonPanelPlayers()), 1, "dungeons tab: alone, you are rated")
sn, sall = sg.PR.DungeonReadyCount(sg.PR.DungeonsFor("Horde"), sg.PR.DungeonPanelPlayers())
check_eq(sf.count.GetText(sf.count), "You're ready for %d of %d dungeons" % (sn, sall), "header: alone, You're ready for N of 35")
check_eq(sf.stand.GetText(sf.stand), "Rated as a party of five: you and 4 stand-ins at level 22",
         "header: alone, you and 4 stand-ins at your level")
swc = sg.PR.DungeonChart(find(sg, "Wailing Caverns"), sg.PR.DungeonPanelPlayers())
check(swc.pull.grade == "good" and swc.boss.grade == "good" and not sg.PR.DungeonRating(find(sg, "Wailing Caverns"),
      sg.PR.DungeonPanelPlayers()).nobodyXp,
      "dungeons tab: alone at 22, rated with stand-ins, Wailing Caverns' fights are green (no longer red for one)")
sshown = {n for n, t in sg.PR.DungeonPanelTiles().items() if t.IsShown(t)}
check("Ragefire Chasm" in sshown and "The Stockade" not in sshown, "dungeons tab: a Horde player sees the Horde's dungeons",
      sorted(sshown))
wc = sg.PR.DungeonPanelTiles()["Wailing Caverns"]
wc.sc.OnEnter(wc)
tl = tip_lines(sg)
check(any(l.startswith("Your own readiness") for l in tl) and "The party" not in tl,
      "dungeon hover: alone, one row Your own readiness, no party heading", tl)
wc.sc.OnLeave(wc)
# With the game's window template: Forever's side tabs, 44 x 50, the icon filling the tab under its mask
stabs = sg.PR.WindowTabButtons(sf)
check(sf.window and (stabs.party.GetWidth(stabs.party), stabs.party.GetHeight(stabs.party)) == (44, 50)
      and stabs.party.modern and stabs.dungeons.mask is not None and stabs.dungeons.selected.shown
      and not stabs.party.selected.shown,
      "side tabs: with the game's window, Forever's 44 x 50 tabs, the icon under the tab's mask, Dungeons lit")
check_eq(list(stabs.party.GetPoint(stabs.party))[1:5], [sf, "TOPRIGHT", 2, -34],
         "side tabs: 2 right of the window's edge, their art's left side under its border, 34 down")
check_eq(list(stabs.dungeons.GetPoint(stabs.dungeons))[3:5], [2, -91],
         "side tabs: the next one 57 under it (50 and the gap of 7 measured on Forever's: 22 Dec 2026), before the character window has shown its own")
check_eq(dict(sg.PR.ForeverTabMetrics()), dict(w=44, h=50, gap=7), "side tabs: Forever's tab metrics fall back to 44 x 50 and a gap of 7")
# Once the character window has shown Forever's tabs, the AllSet window's follow them (22 Dec 2026: ours overlapped, the
# game's don't): their size and the gap measured between them, placed again each time the window shows
solo.clients[me].execute("CharacterFrame.sc.OnShow(CharacterFrame)")
solo.run(0.1)
check_eq(dict(sg.PR.ForeverTabMetrics()), dict(w=44, h=50, gap=2), "side tabs: Forever's tab metrics as measured (44 x 50, 2 apart in the fake game)")
check_eq(list(stabs.dungeons.GetPoint(stabs.dungeons))[3:5], [2, -86],
         "side tabs: the AllSet window's tabs follow the measured gap at once, shown or not")
solo.clients[me].execute("""local t = CharacterFrame.ModeTabs.Tabs
    t[5].bottom = t[6].top + 9""")
solo.clients[me].execute("CharacterFrame.sc.OnShow(CharacterFrame)")
solo.run(0.1)
sf.sc.OnShow(sf)       # and again when the window shows
check_eq((sg.PR.ForeverTabMetrics().gap, list(stabs.dungeons.GetPoint(stabs.dungeons))[4]), (8, -92),
         "side tabs: a wider gap in the game's tabs (clamped to 8) is the AllSet window's too")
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
for name, quests in (("Blackrock Depths (front)", "12"), ("Ragefire Chasm", "5")):
    t = tile(sg, name)
    t.sc.OnEnter(t)
    tl = tip_lines(sg)
    check(any(l.startswith("Quests") and l.endswith(quests) for l in tl),
          "dungeon hover: a Horde player reads the Horde's quests (" + name + ")", tl)
    t.sc.OnLeave(t)
