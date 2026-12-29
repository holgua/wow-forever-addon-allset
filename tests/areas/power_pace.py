"""The readiness math against its spec, the Tome of Formulae (docs/tome/, its player part; Holger, 22 Dec 2026: the page,
the add-on's code and the test cases never drift apart): the add-on's numbers are the page's (ReadinessSpec.lua, and no
copy in another rules file), and the page's own math, run in node, agrees with the add-on's on every edge of every value
and on random players with a fixed seed: Power, the minutes stopped, Readiness and each value's colour, to 0.001. The
expected numbers come from the page at test time; none is typed here. Then the math's laws, the levels each value counts
from, and what counts on both sides.

Run alone: python tests/run_tests.py power_pace   (the harness: tests/harness.py; needs node)
"""
import json
import random

from harness import *  # noqa: F401,F403

sys.path.insert(0, os.path.join(REPO, "scripts"))
import tome  # noqa: E402
import tome_draft  # noqa: E402
from tome_draft import BREAKS, CLASSES, NODE, NO_MANA, REAGENT, RELIC_CLASSES, SLOTS, applies, best, kit, pet_food  # noqa: E402

SPEC = tome.numbers()["player"]
SCALES = SPEC["scales"]

# ------------------------------------------------------------------------------------------------------------------
# 1. One home for every number
check(tome.main(["check"]) == 0,
      "spec: ReadinessSpec.lua is what docs/tome/numbers.json gives (python scripts/tome.py writes it)")
check("ReadinessSpec.lua" in open(os.path.join(REPO, "AllSet.toc"), encoding="utf-8").read(),
      "spec: ReadinessSpec.lua is in AllSet.toc")

# No number of the spec typed into a rules file: every literal in them that is a number of the spec is on this list with
# what it is there. 0, 1, 2 and 100 are arithmetic. A new one belongs into the page, or here with its reason.
ALLOWED = {
    "Grades.lua": {
        "5": "the bars' and quest difficulty's numbers (PR.GradeFull, PR.QuestDifficulty), and arrays", "3": "the scale's third edge, quest difficulty",
        "4": "the scale's fourth edge", "10": "Buff food's bar and Spells to learn's, full", "20": "food's bar, full",
        "60": "Framerate's bar, full", "600": "Network's bar, full"},
    "Costs.lua": {"60": "minutes in an hour"},
    "Checks.lua": {"3": "the quest section's counts", "5": "the quest section's counts", "10": "the quest section's counts",
                   "4": "the quest section's counts", "8": "the quest section's counts",
                   "1000": "the place of a dungeon off the list"},
    "Readiness.lua": {"3": "the stamp's base", "1000": "the stamp's base", "0.5": "rounding"},
    "Rules.lua": {"0.5": "rounding"},
    "Wear.lua": {"3": "slot and curve indexes", "4": "slot numbers", "5": "slot numbers, a quality",
                 "6": "slot numbers", "7": "slot numbers, an Heirloom's quality", "8": "slot numbers", "10": "the age limit's level",
                 "15": "slot numbers", "60": "the age limit's level", "18": "the Ranged slot"},
    "DungeonRating.lua": {"0.5": "rounding", "90": "the chart's highest level"},
}


def spec_numbers(v, out):
    if isinstance(v, dict):
        for x in v.values():
            spec_numbers(x, out)
    elif isinstance(v, list):
        for x in v:
            spec_numbers(x, out)
    elif isinstance(v, (int, float)):
        out.add(float(v))
    return out


numbers = spec_numbers({k: v for k, v in SPEC.items() if k != "phrases"}, set()) - {0.0, 1.0, 2.0, 100.0}
LITERAL = re.compile(r"(?<![\w.])(?<!e-)(\d+\.?\d*|\.\d+)(?![\w.])")
rules_files = [f for f in sorted(os.listdir(ADDON_DIR)) if f.endswith(".lua")
               and open(os.path.join(ADDON_DIR, f), encoding="utf-8").readline().strip() == "-- Layer: rules"]
typed = []
for f in rules_files:
    for i, text in enumerate(open(os.path.join(ADDON_DIR, f), encoding="utf-8"), 1):
        text = re.sub(r'"(?:[^"\\]|\\.)*"', '""', text).split("--")[0]
        typed += ["%s:%d %s" % (f, i, n) for n in LITERAL.findall(text)
                  if float(n) in numbers and n not in ALLOWED.get(f, {})]
check(typed == [], "spec: no number of the page typed into a rules file: %s" % typed[:20])
check(set(ALLOWED) <= set(rules_files), "spec: the list of allowed numbers names rules files only")

# ------------------------------------------------------------------------------------------------------------------
# 2. Players: what a client holds about one, as facts; the add-on reads them from its cache, the page as its readings
CHECK = {"Network": "network", "Framerate": "framerate", "Fit": "fit", "Unspent talent points": "talents",
         "Healing potions": "healthPotions", "Mana potions": "manaPotions", "Pet food": "petFood", "Buff food": "buffFood",
         "Durability": "durability", "Drinks": "drinks", "Bags": "bags", "AddOns": "required",
         **{s: "reagents" for s in REAGENT.values()}}
SIGNALS = list(SCALES)
LEVELS = tome_draft.levels(SPEC)
check(NODE is not None, "spec: node runs the page's math (missing: the add-on's math can't be compared with its spec)")


def page(rows):
    """What the page's own math says about each player, asked through docs/tome/checks.js"""
    return tome_draft.asked("return ROWS.map(askTome(N,PLAYER,PARTY,[]).player)", ROWS=rows, **dict(BOOK, DUNGEONS=[])) if NODE else []


BOOK = tome_draft.book()
w = World([dict(name="Arin Lightbringer", cls="PALADIN", addon=True, role="TANK", level=21, map="Westfall")])
g, client = w.g(LEAD), w.clients[LEAD]
g.PR.SetRequired(client.table_from(["Need One", "Need Two", "Need Three"]))
client.execute("""
local n = 0
local function Row(guid, name, value)
    n = n + 1
    if value then PR.PutRow(guid, name, "t" .. n, value, nil, "network") else PR.ClearRow(guid, name) end
end
-- one player's facts into this client's cache, decoded as their AllSet's rows would be
function SET_PLAYER(guid, p)
    PR.Put(guid, "allset.state", "yes", "network")
    PR.Put(guid, "game.classFile", p.cls, "local")
    PR.Put(guid, "game.role", p.role, "local")
    PR.Put(guid, "game.level", p.level, "local")
    Row(guid, "fight", PR.DecodeFight(p.fight))
    Row(guid, "network", p.avg and { known = true, min = p.avg, avg = p.avg, max = p.max, minutes = 15 })
    Row(guid, "framerate", p.fps and { known = true, min = p.fps, avg = p.fps, max = p.fps, minutes = 15 })
    Row(guid, "unspentTalentPoints", p.points)
    local mana = p.cls ~= "WARRIOR" and p.cls ~= "ROGUE"
    local food = { { buff = true, level = 1, count = p.buff } }
    for _, x in ipairs(p.kit) do
        food[#food + 1] = { [x.kind] = true, potion = x.kind ~= "drink" or nil, level = x.level, amount = x.restores, count = x.count }
    end
    Row(guid, "food", p.buff and { known = true, mana = mana, entries = food })
    Row(guid, "maxima", p.fullHealth and { known = true, health = p.fullHealth, mana = p.fullMana })
    Row(guid, "reagents", p.reagent and { known = true, learned = p.learned, count = p.learned and p.reagent or nil })
    Row(guid, "petFood", p.petFood and { known = true, pet = p.pet, level = p.petLevel, items = p.petItems })
    Row(guid, "pawn", p.pawnSlots and { known = true, pawn = true, scales = 1, slots = p.pawnSlots, agree = {}, percent = p.pawnPercent })
    Row(guid, "space", p.free and { known = true, free = p.free, total = 100, types = {} })
    local has = { allset = "L" }
    for i, name in ipairs(p.missing and { "need one", "need two", "need three" } or {}) do
        if i > p.missing then has[name] = "L" end
    end
    Row(guid, "addons", p.missing and { byName = has, groups = {} })
    local items, slots, dur = {}, {}, {}
    for slot, x in pairs(p.slots or {}) do
        items[slot] = { name = "Item", requiredLevel = p.level - x[1], quality = x[2],
                        equipLoc = slot == 18 and p.relic and "INVTYPE_RELIC" or "INVTYPE_WEAPON" }
        slots[slot] = { slot = slot, name = "Slot", itemID = slot, itemLevel = 10 }
        if x[3] then dur[slot] = { x[3], 100 } end
    end
    PR.Put(guid, "game.items", items, "local")
    Row(guid, "equipment", p.slots and { known = true, slots = slots })
    Row(guid, "durability", p.slots and { known = true, slots = dur })
    Row(guid, "weaponSkills", { known = true, skills = { dw = true, shd = true, bow = true, wnd = true } })
end
function PLAYER_SAYS(guid)
    local x, power, minutes = PR.ReadinessExact(guid)
    local color = {}
    for _, c in ipairs(PR.CHECKS) do color[c.id] = tostring(PR.CheckGrade(guid, c.id)) end
    return x, power, minutes, PR.Readiness(guid), color, PR.Power(guid)
end
""")
GUID = "Player-9-POWER"
CHAR = {True: "1", False: "0", "none": "-", None: "?"}


def put(p):
    """The player into the add-on's cache"""
    table = client.table_from
    f = {k: v for k, v in p.items() if v is not None and k not in ("net", "poison", "stones", "tree", "slots", "kit", "maxima",
                                                                    "petLevel", "petItems", "pawn")}
    f["kit"] = table([table({k: v for k, v in zip(("kind", "level", "restores", "count"), x) if v is not None}) for x in kit(p)])
    if p["maxima"]:
        f["fullHealth"], f["fullMana"] = p["maxima"]
    pet, food = pet_food(p)
    f["petLevel"], f["petItems"] = pet, table([table(dict(itemLevel=x[0], count=x[1])) for x in food])
    if p["pawn"]:
        f["pawnSlots"] = table({s: 1 for s in p["pawn"]})
        f["pawnPercent"] = table({s: n for s, n in p["pawn"].items() if n is not None})
    f["fight"] = (("?" if p["tree"] is None else str(p["tree"])) + "".join(CHAR[x] for x in p["poison"] or (None, None))
                  + "".join(CHAR[x] for x in p["stones"] or (None, None))) if p["poison"] or p["stones"] or p["tree"] else None
    if p["net"]:
        f["avg"], f["max"] = p["net"]
    if p["slots"] is not None:
        f["slots"] = client.table_from({s: client.table_from([x for x in v if x is not None]) for s, v in p["slots"].items() if v})
    g.SET_PLAYER(GUID, client.table_from({k: v for k, v in f.items() if v is not None}))


def says(p):
    put(p)
    x, power, minutes, shown, color, dungeon = g.PLAYER_SAYS(GUID)
    return dict(readiness=x, power=power, minutes=minutes, shown=shown, color=dict(color.items()), dungeon=dungeon)


COLOR = {0: "good", 1: "warn", 2: "bad"}


def compare(players, label):
    """The page and the add-on on the same players: the differences, as text"""
    ours = [says(p) for p in players]
    rows = [tome_draft.readings(p, SPEC) for p in players]
    theirs, bad, most = page(rows), [], 0.0
    for p, o, t in zip(players, ours, theirs):
        d = max(abs(o[k] - t[k]) for k in ("power", "minutes", "readiness"))
        most = max(most, d)
        color = {s: (o["color"][CHECK[s]], COLOR.get(c)) for s, c in t["color"].items() if o["color"][CHECK[s]] != COLOR.get(c)}
        color.update({s: (o["color"][CHECK[s]], "none") for s in t["waits"] if applies(p, s) and o["color"][CHECK[s]] not in ("nil", "false")})
        if d > 0.001 or o["shown"] != t["shown"] or color or o["dungeon"] != o["power"]:
            bad.append("%s\n    add-on %s\n    page %s colors %s waits %s" % (
                p, {k: o[k] for k in ("power", "minutes", "readiness", "shown")}, {k: t[k] for k in ("power", "minutes", "readiness", "shown")},
                color, t["waits"]))
    check(len(theirs) == len(players) and not bad, "%s: %d players, the add-on and the page agree to 0.001 (largest difference %.6f)%s"
          % (label, len(players), most, "".join("\n  " + b for b in bad[:3])))
    return theirs


# ------------------------------------------------------------------------------------------------------------------
# 3. Each value alone at its best, its worst, and on and beside every number the page has for it
def around(*blocks):
    ns = spec_numbers([SPEC[b] if b in SPEC else SCALES[b] for b in blocks], set())
    return sorted({int(x) + d for x in ns if x <= 2000 for d in (-1, 0, 1) if int(x) + d >= 0} | {0, 5, 2000})


CLASS_OF = {v: k for k, v in REAGENT.items()}
edges = {"best": [best(c) for c in CLASSES]}
edges["Network"] = [best(net=(x, x)) for x in around("network", "Network")] + [best(net=(a, m)) for a, m in ((60, 419), (60, 420), (60, 660), (150, 400), (400, 401))]
edges["Framerate"] = [best(fps=x) for x in around("framerate", "Framerate")]
edges["Unspent talent points"] = [best(points=x) for x in around("talentPoints", "Unspent talent points")]
for s, field, block in (("Healing potions", "health", "healingPotions"), ("Mana potions", "mana", "manaPotions"),
                        ("Buff food", "buff", "buffFood")):
    edges[s] = [best("PRIEST", **{field: x}) for x in around(block, s)]
edges["Pet food"] = [best("HUNTER", petFood=x) for x in around("petFood", "Pet food")] + [best("HUNTER", pet=False, petFood=0)]
edges["Drinks"] = [best(c, level, drinks=x) for c, level in (("PRIEST", 60), ("MAGE", 60), ("MAGE", 3), ("MAGE", 4)) for x in around("drinks", "Drinks")]
edges["Ammo"] = [best("HUNTER", reagent=x) for x in around("ammo", "Ammo")]
edges["Rebirth seeds"] = [best("DRUID", reagent=x) for x in around("rebirthSeeds", "Rebirth seeds")]
edges["Ankh"] = [best("SHAMAN", reagent=x) for x in around("ankh", "Ankh")]
edges["Soul Shards"] = [best("WARLOCK", reagent=x, stones=s) for x in range(6) for s in ((False, False), (True, False), (False, True), (True, True), None)]
edges["Weapon poison"] = [best("ROGUE", poison=(a, b)) for a in (True, False) for b in (True, False)] + [best("ROGUE", poison=("none", "none")), best("ROGUE", poison=(True, "none"))]
edges["Bags"] = [best(level=lv, free=x) for lv in (10, 25, 40, 60) for x in range(0, 41)]
edges["AddOns"] = [best(missing=x) for x in range(4)]
whole = lambda age, dur=100, q=2, **m: best(slots={s: (age, q, dur if s in BREAKS else None) for s in SLOTS}, **m)
edges["Fit"] = [whole(a, level=lv, q=q, cls=c, role=r) for a in range(0, 24, 1) for lv, q, c, r in
                ((60, 2, "WARRIOR", "DAMAGER"), (30, 0, "HUNTER", "DAMAGER"), (45, 4, "PRIEST", "HEALER"), (20, 3, "PALADIN", "TANK"))
                if a < lv]
edges["Fit, one slot"] = [best(cls=c, role=r, slots={**best()["slots"], s: (12, 2, 100)}) for s in SLOTS
                          for c, r in (("ROGUE", "DAMAGER"), ("WARRIOR", "TANK"), ("MAGE", "DAMAGER"), ("HUNTER", "DAMAGER"))]
edges["Fit, one slot empty"] = [best(cls=c, role=r, slots={**best()["slots"], s: None}) for s in SLOTS
                                for c, r in (("ROGUE", "DAMAGER"), ("WARRIOR", "TANK"), ("MAGE", "DAMAGER"), ("HUNTER", "DAMAGER"))]
edges["Fit by class and tree"] = [best(cls=c, tree=t, role=r, slots={**best()["slots"], 16: (12, 2, 100)}) for c in CLASSES
                                  for t in (None, 0, 1, 2, 3) for r in ("DAMAGER", "NONE", "TANK", "HEALER")]
edges["Durability"] = [whole(3, d) for d in around("durability", "Durability") if d <= 100]
edges["Broken"] = [best(cls=c, role=r, slots={**whole(8)["slots"], s: (8, 2, 0)}) for s in sorted(BREAKS)
                   for c, r in (("ROGUE", "DAMAGER"), ("WARRIOR", "TANK"), ("MAGE", "DAMAGER"), ("HUNTER", "DAMAGER"))]
# Which potion, drink, pet food and empty slot counts, and one item's Fit by rarity, Pawn and as a relic: on and beside
# every number the page has for it
least, window, pets = SPEC["potions"]["leastPercent"], SPEC["food"]["levelsBelow"], SPEC["petFood"]["levelsBelow"]
edges["Potions, what one restores"] = [
    best("PRIEST", 40, kit=[("health", need, amount, 3), ("mana", need, amount, 3), ("drink", 40, None, 20)], maxima=(full, full + 50))
    for full in (300, 944, 3000) for amount in {round(full * (least + d) / 100) for d in (-2, -1, -0.5, 0, 0.5, 1, 30)} for need in (1, 40, 41)]
edges["Potions, full health not known"] = [best("PRIEST", 40, kit=[("health", 40 + d, 500, 3), ("mana", 40 + d, None, 3), ("drink", 40, None, 20)])
                                           for d in (-window - 1, -window, 0, 1)]
edges["Drinks by level"] = [best("PRIEST", lv, kit=[("health", lv, None, 3), ("mana", lv, None, 3), ("drink", lv + d, None, 20)])
                            for lv in (20, 40, 60) for d in (-window - 1, -window, -1, 0, 1)]
edges["Pet food by level"] = [best("HUNTER", 60, petLevel=lv, petItems=[(max(1, lv + d), 20)]) for lv in (22, 40, 60)
                              for d in (-pets - 1, -pets, -1, 0, 5)]
opens = sorted({n + d for n in list(SPEC["gear"]["slotFromLevel"].values()) + [SPEC["gear"]["emptyFromLevel"]]
                for d in range(-1, SPEC["gear"]["emptyGrows"] + 1)})
edges["Empty slots by level"] = [best(c, lv, slots={**best()["slots"], s: None}, pawn=up) for lv in opens for s in SLOTS
                                 for c in ("ROGUE", "DRUID") for up in ({}, {s: 12})]
edges["Every slot empty"] = [best(level=lv, slots={}) for lv in opens]
# where Pawn's line begins and ends, and halfway
steps = [round(SPEC["itemAge"]["pawnLimit"] * x) for x in (SPEC["itemAge"]["newUntil"], 0.5, 1)]
edges["Pawn"] = [best(slots={**best()["slots"], 16: (behind, q, 100)}, pawn={16: n}) for behind in (0, 2, 5, 12) for q in (0, 2, 5)
                 for n in sorted({1, 999, *steps, *(x - 1 for x in steps), *(x + 1 for x in steps)}) + [None]]
edges["Relics"] = [best(c, lv, tree=1, relic=True, slots={**best()["slots"], 18: (behind, q, None)}, pawn=up) for c in RELIC_CLASSES
                   for lv in (30, 60) for behind in range(0, lv, 2) for q in (0, 2, 4) for up in ({}, {18: None}, {18: steps[1]})]
single = {}
for name, players in edges.items():
    single[name] = compare(players, "edges, " + name)

# Not known yet, and one level below the level each value counts from: nothing lost, and never 100
FACT = {"net": "Network", "fps": "Framerate", "points": "Unspent talent points", "free": "Bags", "missing": "AddOns", "slots": "Fit",
        "buff": "Buff food"}
unknown = [best(**{k: None}) for k in FACT] + [best(c, reagent=None, poison=None) for c in REAGENT] + [best("HUNTER", petFood=None)]
compare(unknown, "not known")
# the players whose results every edition of the tome keeps (docs/tome/results.json): the add-on gives them too
compare([tome_draft.written(p) for p in tome_draft.checks()["players"].values()], "the tome's fixed set")
# every value that counts from a level, right below it and at it, at its worst
gates = [(s, lv, best(CLASS_OF.get(s, "PRIEST"), lv + d, **worst)) for s, lv, worst in (
    ("Unspent talent points", LEVELS["Unspent talent points"], dict(points=3)), ("Healing potions", LEVELS["Healing potions"], dict(health=0)),
    ("Mana potions", LEVELS["Mana potions"], dict(mana=0)), ("Buff food", LEVELS["Buff food"], dict(buff=0)),
    ("Soul Shards", LEVELS["Soul Shards"], dict(reagent=0)), ("Weapon poison", LEVELS["Weapon poison"], dict(poison=(False, False)))) for d in (-1, 0)]
compare([p for _, _, p in gates], "level gates")
for s, lv, p in gates:
    o = says(p)
    lost = o["power"] < 100 - 1e-9 or o["minutes"] > 0
    check(lost == (p["level"] == lv) and (lost or o["shown"] == 99),
          "level gates: %s at level %d (counts from %d): costs something %s, %s" % (s, p["level"], lv, lost, o["shown"]))
for c in ("SHAMAN", "DRUID", "HUNTER"):
    o = says(best(c, reagent=0, learned=False))
    check((o["power"], o["minutes"], o["shown"]) == (100, 0, 99), "level gates: a %s who hasn't learned what needs the reagent: %r" % (c, o))
from_ = SPEC["gear"]["emptyFromLevel"]
for lv in (from_ - 1, from_):
    o = says(best(level=lv, slots={**best()["slots"], 5: None}))
    check((o["power"] < 100) == (lv == from_), "level gates: an empty chest slot at level %d (counts from %d): %r" % (lv, from_, o["power"]))

# ------------------------------------------------------------------------------------------------------------------
# 4. Random players, a fixed seed, everything at once
R = random.Random(20261222)


def some(p, x):
    return None if R.random() < p else x


def player():
    cls, lv = R.choice(CLASSES), R.randint(1, 60)
    avg = int(10 ** R.uniform(1.3, 3))
    gear = {}
    for s in SLOTS:
        if R.random() < 0.88:
            gear[s] = (min(lv - 1, R.choice([0, R.randint(0, 5), R.randint(0, 24)])), R.randint(0, 5),
                       (R.choice([100, R.randint(1, 100), R.randint(1, 100), 0]) if R.random() < 0.97 else None) if s in BREAKS else None)
    n = lambda top: R.choice([0, R.randint(0, top), R.randint(0, top)])
    return best(cls, lv, role=R.choice(["TANK", "HEALER", "DAMAGER", "NONE"]), tree=some(0.1, R.randint(0, 3)),
                net=some(0.05, (avg, R.randint(avg, 1200))), fps=some(0.05, R.randint(3, 70)), points=some(0.05, n(30)),
                buff=some(0.05, n(12)), health=n(4), mana=n(4), drinks=n(14),
                reagent=some(0.05, n(1000) if cls == "HUNTER" else n(4)), learned=R.random() < 0.9,
                poison=some(0.1, (R.choice([True, False]), R.choice([True, False]))),
                stones=some(0.1, (R.random() < 0.5, R.random() < 0.5)), pet=R.random() < 0.8, petFood=some(0.05, n(12)),
                free=some(0.05, n(30)), missing=some(0.05, R.choice([0, 0, 1, 3])), slots=some(0.03, gear), **bags(cls, lv))


def bags(cls, lv):
    """What a random player carries, as it is, and what Pawn finds"""
    full = R.randint(100, 4000)
    carried = lambda k: (k, max(1, lv + R.randint(-25, 3)), some(0.1, R.randint(10, 900)) if k != "drink" else None, R.randint(1, 8))
    return dict(maxima=some(0.2, (full, R.randint(100, 5000))), petLevel=max(1, lv - R.randint(0, 5)),
                kit=some(0.2, [carried(R.choice(["health", "mana", "drink"])) for _ in range(R.randint(0, 6))]),
                petItems=some(0.2, [(R.randint(1, 60), R.randint(1, 8)) for _ in range(R.randint(0, 3))]),
                pawn={s: some(0.2, R.randint(1, 30)) for s in SLOTS if R.random() < 0.1},
                relic=cls in RELIC_CLASSES)


crowd = [player() for _ in range(500)]
said = compare(crowd, "random")
check(len({round(t["readiness"]) for t in said}) > 40, "random: the players spread over the scale")

# ------------------------------------------------------------------------------------------------------------------
# 5. The laws
share = SPEC["split"]["pace"] / SPEC["split"]["power"]
off = [p for p, o in ((p, says(p)) for p in crowd[:200])
       if abs(o["readiness"] - o["power"] * (SPEC["runMinutes"] / (SPEC["runMinutes"] + o["minutes"])) ** share) > 1e-6]
check(off == [], "law: Readiness is always Power x (Pace / 100) ^ (%d / %d)" % (SPEC["split"]["pace"], SPEC["split"]["power"]))
o = says(dict(best("ROGUE"), net=None, fps=None, points=None, buff=None, reagent=None, poison=None, stones=None, tree=None,
              petFood=None, free=None, missing=None, slots=None))
check((o["power"], o["minutes"], o["shown"]) == (100, 0, 99), "law: nothing known costs nothing and holds 99: %r" % o)
# One value worse, everything else the same: Readiness never higher; what only makes the group wait never moves Power
WORSE = {"net": lambda v: (v[0] + 60, v[1] + 90), "fps": lambda v: max(1, v - 6), "points": lambda v: v + 2, "buff": lambda v: max(0, v - 2),
         "health": lambda v: 0, "mana": lambda v: 0, "drinks": lambda v: max(0, v - 3), "reagent": lambda v: max(0, v - 1 if v < 10 else v - 150),
         "poison": lambda v: (False, v[1]), "stones": lambda v: (False, False), "petFood": lambda v: 0, "free": lambda v: max(0, v - 4),
         "missing": lambda v: 1, "slots": lambda v: {s: (min(x[0] + 4, 60), x[1], x[2] and max(1, x[2] - 20)) for s, x in v.items()}}
up, moved = [], []
for p in crowd[:120]:
    before = says(p)
    for k, f in WORSE.items():
        if p[k] is None or (k == "slots" and p["level"] <= 5):
            continue
        q = dict(p, **{k: f(p[k])})
        if k == "slots":
            q["slots"] = {s: (min(x[0], p["level"] - 1), x[1], x[2]) for s, x in q["slots"].items()}
        after = says(q)
        if after["readiness"] > before["readiness"] + 1e-9:
            up.append((k, p, before["readiness"], after["readiness"]))
        if k in ("drinks", "free", "missing") and after["power"] != before["power"]:
            moved.append((k, p))
check(up == [], "law: one value worse never raises Readiness: %s" % up[:2])
check(moved == [], "law: drinks, bags and add-ons never move Power, so no dungeon: %s" % moved[:2])
# No value costs more than the page's weight for it (its biggest cost, over every edge above)
if NODE:
    weights = tome_draft.asked("const T=askTome(N,PLAYER,PARTY,[]).T;return T.S.map((q,i)=>[q[0],q[1],q[3],T.TWO[i]?T.TWO[i].max:0])",
                               **dict(BOOK, DUNGEONS=[]))
    over = []
    for i, (name, power, minutes, second) in enumerate(weights):
        for t in [t for ts in single.values() for t in ts] + said:
            if t["power1"][i] > (second if minutes else power) + 0.5 or t["minutes1"][i] > minutes + 1e-9:
                over.append((name, t["power1"][i], t["minutes1"][i]))
    check([x[0] for x in weights] == SIGNALS, "law: the page's values and its scales are the same list, in order")
    check(over == [], "law: no value costs more than its weight: %s" % over[:3])

# ------------------------------------------------------------------------------------------------------------------
# 6. Both sides, and what a colour says
o = says(best())
hurt = says(best(slots={**best()["slots"], 16: (0, 2, 0)}))
check(o["shown"] == 100 and hurt["power"] < 100 and hurt["minutes"] == SPEC["durability"]["tripMinutes"],
      "both sides: a broken weapon lowers Power and costs the whole trip: %r" % ((hurt["power"], hurt["minutes"]),))
empty = says(best(slots={**best()["slots"], 16: None}))
check(abs(empty["power"] - hurt["power"]) < 1e-9 and empty["minutes"] == 0, "both sides: broken hurts a fight as an empty slot does")
for n, a, b in ((3, 100, 0), (0, None, SPEC["soulShards"]["soulstoneMinutes"])):
    o = says(best("WARLOCK", reagent=n))
    check((a is None or o["power"] == a) and o["minutes"] == b, "both sides: %d Soul Shards, no stone made: %r" % (n, (o["power"], o["minutes"])))
check(says(best("WARLOCK", reagent=2, stones=None))["shown"] == 99 and says(best("WARLOCK", reagent=3, stones=None))["shown"] == 100,
      "both sides: an AllSet that doesn't say which stones are made: unknown, unless the shards cover everything")
check(says(best(fps=44))["shown"] == 99 and says(best(net=(5000, 9000), fps=1, points=60))["shown"] >= 1,
      "shown: 100 only with nothing lost, never 0 while something is left")
