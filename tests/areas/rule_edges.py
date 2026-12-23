"""The rules' numbers at their edges: each threshold, floor and level gate the test coverage audit (8 Dec 2026,
project files test-coverage-audit/coverage.png) found tested only on one side, or not at all. The value right at an
edge and the one next to it, and that the chat words name the same edge the grade uses.

Run alone: python tests/run_tests.py rule_edges   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

sys.path.insert(0, os.path.join(REPO, "scripts"))
import readiness_spec  # noqa: E402

SPEC = readiness_spec.load()            # the pyramid's numbers (docs/readiness/pyramid.html): no edge is typed here

B = "Borin Stonehand"

# 1. Durability exactly at the durability minimum (Condition until 9 Dec 2026, the audit's bug was its average): Borin,
# level 5 (no empty slot counts), wears four items at exactly 30% durability, Head, Shoulder, Wrist and Off Hand.
# Durability is the lowest item's, 30%: orange, no rule broken.
p = party()[:2]
p[1]["level"] = 5
p[1]["durability"] = {s: [30, 100] for s in (1, 3, 9, 17)}
p[1]["equipped"] = {s: 5 for s in (1, 3, 9, 17)}
w = World(p)
w.check(LEAD)
g = w.g(LEAD)
b = w.guid(B)
t = g.PR.WearTotals(b)
check(t.empty == 0 and t.lowDur == 30 and t.lowDurSlot == 1 and t.wear == 0,
      "durability edge: four items at 30%%, the lowest the first of them, Fit untouched (new items): %r"
      % ((t.lowDur, t.lowDurSlot, t.wear),))
check(g.PR.CheckGrade(b, "durability") == "warn" and w.look(LEAD, B) == "installed"
      and g.PR.Violation(b, "durability") is None,
      "durability edge: Durability exactly 30%% is not red and breaks no rule: %r" % w.look(LEAD, B))
check(V(w.open(LEAD, B), "Equipment/Durability") == "30%", "durability edge: the panel says 30%")
# Another player's durability travels in 5% steps: the next step down is red and says 25%
p2 = party()[:2]
p2[1]["level"] = 5
p2[1]["durability"] = {s: [25, 100] for s in (1, 3, 9, 17)}
p2[1]["equipped"] = {s: 5 for s in (1, 3, 9, 17)}
w2 = World(p2)
w2.check(LEAD)
v2 = w2.g(LEAD).PR.Violation(w2.guid(B), "durability")
check(w2.look(LEAD, B) == "broken" and v2 is not None and v2.durability == 25 and v2.min == 30,
      "durability edge: 25%% is red and breaks the durability rule, its violation at 25 (min. 30)")
dg = lambda x: g.PR.Grade("durability", x, 100)
check([dg(x) for x in (29, 29.99, 30, 49, 49.99, 50)] == ["bad", "bad", "warn", "warn", "warn", "good"],
      "grades: Durability red below the minimum (30), orange below 50, green from 50: %r"
      % [dg(x) for x in (29, 29.99, 30, 49, 49.99, 50)])
# Fit exactly at its red edge (the audit's bug, 8 Dec 2026): four items at exactly 30% Fit (age at half its limit:
# wear 70) average to a hair above 70 in floating point; the grade allows the margin the words round with
# (PR.WEAR_EPSILON), so 30% is orange and says 30%
avg = w.clients[LEAD].eval("""function()
    local a, sum, n = PR.AgeWear(10, 20), 0, 0
    for _, slot in ipairs({ 1, 3, 9, 17 }) do sum, n = sum + a * PR.SlotWeight(slot), n + PR.SlotWeight(slot) end
    return a, sum / n, PR.Grade("wear", sum / n) end""")()
check(avg[0] == 70 and 70 < avg[1] < 70 + 1e-9 and avg[2] == "warn",
      "fit edge: four items at 30%% average to a hair above 70 in floating point, still orange: %r" % (avg,))
wg = lambda x: g.PR.Grade("wear", x)
check([wg(x) for x in (50, 50 + 1e-12, 50.001, 70, 70 + 1e-12, 70.001)] == ["good", "good", "warn", "warn", "warn", "bad"],
      "grades: Fit's wear on an edge, or a rounding error above it, is still on it; anything more is past it")
check([wg(100 - x) for x in (29.99, 30, 49.99, 50)] == ["bad", "warn", "warn", "good"],
      "grades: Fit red below 30%%, orange below 50%%, green from 50%%: %r" % [wg(100 - x) for x in (29.99, 30, 49.99, 50)])

# 2. The durability minimum moves Durability only, never Fit (Holger's pick B, 9 Dec 2026: Fit's edges are fixed). A
# minimum above 50 closes Durability's yellow band rather than turning it around.
g.PR.SetDurabilityMin(60)
check([dg(x) for x in (59, 60)] == ["bad", "good"] and list(g.PR.GradeScale("durability").at.values()) == [0, 60, 60, 100]
      and list(g.PR.GradeScale("wear").at.values()) == [0, 50, 70, 100] and [wg(x) for x in (50.001, 70.001)] == ["warn", "bad"],
      "durability minimum 60%%: Durability red below 60, no yellow band; Fit's edges stay at 50 and 30: %r"
      % list(g.PR.GradeScale("durability").at.values()))
g.PR.SetDurabilityMin(30)
check(list(g.PR.GradeScale("durability").at.values()) == [0, 30, 50, 100],
      "durability minimum back at 30%: the scale follows")

# 3. Every colour edge of the pyramid, the value at it and the one next to it on the side that is better: each scale's
# orangeBelow and redBelow (less is worse), orangeFrom and redFrom (more is worse). What the cache holds to reach a value,
# by scale; each through the check, so the value takes the way it takes in the game
c_ = w.clients[LEAD]
E = "Player-0-EDGE"
c_.execute("""function EDGE(cls, level, name, row, id)
    PR.Put(%r, "game.classFile", cls, "local"); PR.Put(%r, "game.level", level, "local")
    PR.PutRow(%r, name, "e" .. GetTime() .. tostring(row), row, nil, "network")
    PR.ForgetCheckGrades()
    return PR.CheckGrade(%r, id)
end""" % ((E,) * 4))
food = lambda **f: "{ known = true, mana = true, entries = { { %s, level = 1, count = %%d } } }" % ", ".join(
    "%s = true" % k for k in f)
REACH = {      # scale: (class, level, row, the row holding the value %d, check)
    "Network": ("MAGE", 60, "network", "{ known = true, min = 1, avg = %d, max = nil, minutes = 15 }", "network"),
    "Framerate": ("MAGE", 60, "framerate", "{ known = true, min = 1, avg = %d, max = 99, minutes = 15 }", "framerate"),
    "Unspent talent points": ("MAGE", 60, "unspentTalentPoints", "%d", "talents"),
    "Healing potions": ("MAGE", 60, "food", food(health=1, potion=1).replace("level = 1", "level = 60"), "healthPotions"),
    "Mana potions": ("MAGE", 60, "food", food(mana=1, potion=1).replace("level = 1", "level = 60"), "manaPotions"),
    "Buff food": ("MAGE", 60, "food", food(buff=1), "buffFood"),
    "Drinks": ("PRIEST", 60, "food", food(drink=1).replace("level = 1", "level = 60"), "drinks"),
    "Pet food": ("HUNTER", 60, "petFood", "{ known = true, pet = true, level = 1, items = { { itemLevel = 1, count = %d } } }", "petFood"),
    "Ammo": ("HUNTER", 60, "reagents", "{ known = true, learned = true, count = %d }", "reagents"),
    "Rebirth seeds": ("DRUID", 60, "reagents", "{ known = true, learned = true, count = %d }", "reagents"),
    "Ankh": ("SHAMAN", 60, "reagents", "{ known = true, learned = true, count = %d }", "reagents")}
c_.execute("PR.PutRow(%r, 'fight', 'e', { known = true, healthstone = false, soulstone = false }, nil, 'network')" % E)
REACH["Soul Shards"] = ("WARLOCK", 60) + REACH["Ankh"][2:]
ORDER = {"good": 0, "warn": 1, "bad": 2}


def edge_values(scale):
    """(value, its colour) at each edge and next to it, as the page gives them"""
    out = {}
    more = "orangeFrom" in scale or "redFrom" in scale
    red, orange = scale.get("redFrom" if more else "redBelow"), scale.get("orangeFrom" if more else "orangeBelow")
    for at in (red, orange):
        for v in () if at is None else (at - 1, at):
            is_ = lambda edge: edge is not None and (v >= edge if more else v < edge)
            out[v] = "bad" if is_(red) else "warn" if is_(orange) else "good"
    return sorted(out.items())


wrong = {}
for name, (cls, level, row, lua, check_id) in REACH.items():
    for v, want in edge_values(SPEC["scales"][name]):
        got = g.EDGE(cls, level, row, c_.eval(lua % v), check_id)
        if got != want:
            wrong[name, v] = (got, want)
check(not wrong and len(REACH) == 12, "colour edges: each value at its edge and next to it, as the pyramid says: %r" % wrong)
bags_ = {}
for level in (10, 20, 45, 60):
    enough = SPEC["bags"]["enough"] + SPEC["bags"]["percentOfLevel"] / 100 * level
    for free in range(0, 25):
        want = "bad" if free == 0 else "warn" if free < SPEC["scales"]["Bags"]["orangeBelow"] * enough - 1e-9 else "good"
        got = g.EDGE("MAGE", level, "space", c_.eval("{ known = true, free = %d, total = 60, types = {} }" % free), "bags")
        if got != want:
            bags_[level, free] = (got, want)
check(not bags_, "colour edges: bags by the free slots a run needs at the level, red only with none free: %r" % bags_)
poison_ = [g.EDGE("ROGUE", 60, "fight", c_.eval("{ known = true, main = %s, off = %s }" % x), "reagents")
           for x in (("true", "true"), ("true", "false"), ("false", "true"), ("false", "false"), ("true", '"none"'),
                     ("false", '"none"'), ('"none"', '"none"'), ("nil", "true"))]
check(poison_ == ["good", "warn", "warn", "bad", "good", "bad", "none", None],
      "colour edges: weapon poison: one weapon without orange, none red, an empty hand goes with the other: %r" % poison_)
c_.execute("PR.PutRow(%r, 'fight', 'e2', { known = true, healthstone = true, soulstone = false }, nil, 'network')" % E)
shards_ = [g.EDGE("WARLOCK", 60, "reagents", c_.eval("{ known = true, learned = true, count = %d }" % n), "reagents") for n in (0, 1, 2)]
check(shards_ == ["warn", "good", "good"], "colour edges: a stone already made counts as the shard it took: %r" % shards_)

# The rules name the edge the grade uses. Bags: broken exactly when red, no slot free, "min. 1 free"
w.rule(LEAD, "bags", True)
bad = c_.eval("""function(guid)
    local bad = {}
    for total = 1, 160 do
        for free = 0, total do
            local v = total .. ":" .. free
            PR.PutRow(guid, "space", v, PR.DecodeBags(free .. "/" .. total), nil, "network")
            local viol = PR.Violation(guid, "bags")
            if (PR.CheckGrade(guid, "bags") == "bad") ~= (viol ~= nil) or (viol ~= nil) ~= (free == 0)
               or viol and (viol.minFree ~= 1 or viol.free ~= 0 or viol.total ~= total) then bad[#bad + 1] = v end
        end
    end
    return table.concat(bad, "; ")
end""")(b)
check(bad == "", "bags rule: broken exactly when no slot is free, 1 to 160 slots: %s" % bad[:300])
w.rule(LEAD, "bags", False)

# Framerate and Network: the rule breaks right past the edge and names it
w.rule(LEAD, "framerate", True)
w.rule(LEAD, "network", True)
perf = lambda item, avg, max_=None: c_.execute(
    "PR.PutRow(%r, %r, %r, PR.DecodeFramerate(%r), nil, 'network')"
    % (b, item, "%s%d_%s" % (item, avg, max_), g.PR.EncodePerf(1, avg, max_ or avg, 15)))
fps_, ms_ = SPEC["scales"]["Framerate"]["redBelow"], SPEC["scales"]["Network"]["redFrom"]
perf("framerate", fps_)
check(g.PR.Violation(b, "framerate") is None, "framerate rule: %d fps passes" % fps_)
perf("framerate", fps_ - 1)
vf_ = g.PR.Violation(b, "framerate")
check(vf_ is not None and (vf_.value, vf_.min) == (fps_ - 1, fps_), "framerate rule: %d fps breaks it, the edge %d" % (fps_ - 1, fps_))
perf("network", ms_ - 1)
check(g.PR.Violation(b, "network") is None, "network rule: %d ms passes" % (ms_ - 1))
perf("network", ms_)
vn_ = g.PR.Violation(b, "network")
check(vn_ is not None and (vn_.value, vn_.max) == (ms_, ms_), "network rule: %d ms breaks it, the edge itself" % ms_)
# Spikes count (Holger, 22 Dec 2026): a good average with a bad Max is red too, its value the two together
perf("network", 80, 500)
vn_ = g.PR.Violation(b, "network")
spikes = SPEC["network"]["spikes"]
check(vn_ is not None and abs(vn_.value - (80 + spikes * 500) / (1 + spikes)) < 1e-9,
      "network rule: 80 ms with spikes of 500 breaks it: %r" % (vn_ and vn_.value))

# 4. Level gates on both sides: talents, buff food and potions count from the pyramid's levels (each value's cost there:
# power_pace.py), Soul Shards and weapon poison from theirs
GATED = {"talents": "talentPoints", "buffFood": "buffFood", "healthPotions": "healingPotions"}


def waits(level, id_):
    g.PR.Put(b, "game.level", level, "local")
    return g.PR.CheckWaits(b, id_)


gates_ = {i: (waits(SPEC[k]["fromLevel"] - 1, i), waits(SPEC[k]["fromLevel"], i)) for i, k in GATED.items()}
check(set(gates_.values()) == {(True, False)}, "level gates: talents, buff food and healing potions wait one level below: %r" % gates_)
tl_ = SPEC["talentPoints"]["fromLevel"]
check((waits(tl_, "talents"), g.PR.BelowTalentLevel(b))[1] is False and (waits(tl_ - 1, "talents"), g.PR.BelowTalentLevel(b))[1] is True,
      "level gates: below the talent level at %d, not at %d" % (tl_ - 1, tl_))
lock = "Player-0-EDGES"
below = lambda cls, level: (g.PR.Put(lock, "game.level", level, "local"), g.PR.ReagentBelowLevel(lock, g.PR.REAGENTS[cls]))[1]
for cls, key in (("WARLOCK", "soulShards"), ("ROGUE", "weaponPoison")):
    from_ = SPEC[key]["fromLevel"]
    check(below(cls, from_ - 1) is True and below(cls, from_) is False,
          "level gates: a %s's row counts from level %d, not at %d" % (cls, from_, from_ - 1))

# 5. Consumables: a potion's share rounds to the nearest percent (9.5% counts as 10%, 9.4% doesn't); pet food counts
# down to exactly as many levels below the pet as the pyramid says
fit = w.clients[LEAD].eval("""function(amount)
    local why, share = PR.FoodFit({ potion = true, health = true, amount = amount, level = 1 }, 22, 1000, nil)
    return (why or "counts") .. " " .. tostring(share) end""")
least = SPEC["potions"]["leastPercent"]
check([fit(least * 10 - 5), fit(least * 10 - 6)] == ["counts %d" % least, "w %d" % (least - 1)],
      "potions: half a percent below %d%% rounds up and counts, 0.6%% below doesn't: %r" % (least, [fit(least * 10 - 5), fit(least * 10 - 6)]))
pet = w.clients[LEAD].eval("""function(level)
    return PR.PetFoodCount({ known = true, pet = true, level = level,
                             items = { { itemLevel = 20, count = 3 }, { itemLevel = 19, count = 5 } } }) end""")
far = 20 + SPEC["petFood"]["levelsBelow"]           # the pet's level at which the item of level 20 still counts
check([pet(far), pet(far - 1), pet(far + 1)] == [3, 8, 0],
      "pet food: an item exactly %d levels below the pet counts, one more doesn't: %r" % (far - 20, [pet(far), pet(far - 1), pet(far + 1)]))

# 6. Durability left: an item with no durability points (0 / 0) has none; 45 of 50 is 90%
check(g.PR.DurabilityLeft(w.clients[LEAD].eval("{0, 0}")) is None
      and g.PR.DurabilityLeft(w.clients[LEAD].eval("{45, 50}")) == 90,
      "durability: 0 max durability is no durability, 45 of 50 is 90%")

# 7. Quest difficulty: the grey level in each of the game's bands and where they meet (5 below up to level 5, 5 +
# level / 10 below up to 39, 1 + level / 5 below up to 59, 9 below from 60)
D = g.PR.QuestDifficulty
grey = lambda player: max([q for q in range(0, player) if D(q, player) == "trivial"] or [0])
check([grey(lv) for lv in (5, 6, 39, 40, 50, 59, 60)] == [0, 1, 31, 31, 39, 47, 51],
      "quests: the highest grey quest level at player levels 5, 6, 39, 40, 50, 59, 60: %r"
      % [grey(lv) for lv in (5, 6, 39, 40, 50, 59, 60)])
check(D(32, 40) == "standard" and D(40, 50) == "standard" and D(48, 59) == "standard",
      "quests: one level above the grey level is green")
