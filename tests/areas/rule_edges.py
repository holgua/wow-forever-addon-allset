"""The rules' numbers at their edges: each threshold, floor and level gate the test coverage audit (8 Dec 2026,
project files test-coverage-audit/coverage.png) found tested only on one side, or not at all. The value right at an
edge and the one next to it, and that the chat words name the same edge the grade uses.

Run alone: python tests/run_tests.py rule_edges   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

B = "Borin Stonehand"

# 1. Durability exactly at the durability minimum (Condition until 9 Dec 2026, the audit's bug was its average): Borin,
# level 5 (no empty slot counts), wears four items at exactly 30% durability, Head, Shoulder, Wrist and Off Hand.
# Durability is the lowest item's, 30%: orange, not Not ready.
p = party()[:2]
p[1]["level"] = 5
p[1]["durability"] = {s: [30, 100] for s in (1, 3, 9, 17)}
p[1]["equipped"] = {s: 5 for s in (1, 3, 9, 17)}
w = World(p)
w.check(LEAD)
g = w.g(LEAD)
b = w.guid(B)
t = g.PR.WearTotals(b)
check(t.n == 4 and t.empty == 0 and t.lowDur == 30 and t.lowDurSlot == 1 and t.wear == 0,
      "durability edge: four items at 30%%, the lowest the first of them, Fit untouched (new items): %r"
      % ((t.lowDur, t.lowDurSlot, t.wear),))
check(g.PR.CheckGrade(b, "durability") == "warn" and w.look(LEAD, B) == "installed"
      and g.PR.Violation(b, "durability") is None,
      "durability edge: Durability exactly 30%% is not red and not Not ready: %r" % w.look(LEAD, B))
check(V(w.open(LEAD, B), "Equipment/Durability") == "30%", "durability edge: the panel says 30%")
# Another player's durability travels in 5% steps: the next step down is red and says 25%
p2 = party()[:2]
p2[1]["level"] = 5
p2[1]["durability"] = {s: [25, 100] for s in (1, 3, 9, 17)}
p2[1]["equipped"] = {s: 5 for s in (1, 3, 9, 17)}
w2 = World(p2)
w2.check(LEAD)
v2 = w2.g(LEAD).PR.Violation(w2.guid(B), "durability")
check(w2.look(LEAD, B) == "notready" and v2 is not None and v2.durability == 25 and v2.min == 30,
      "durability edge: 25%% is red and Not ready, its violation at 25 (min. 30)")
dg = lambda x: g.PR.Grade("durability", x, 100)
check([dg(x) for x in (29, 29.99, 30, 49, 49.99, 50)] == ["bad", "bad", "warn", "warn", "warn", "good"],
      "grades: Durability red below the minimum (30), orange below 50, green from 50: %r"
      % [dg(x) for x in (29, 29.99, 30, 49, 49.99, 50)])
# Fit exactly at its red edge (the audit's bug, 8 Dec 2026): four items at exactly 30% Fit (age at half its limit:
# wear 70) average to a hair above 70 in floating point; the grade allows the margin the words round with
# (PR.WEAR_EPSILON), so 30% is orange and says 30%
avg = w.clients[LEAD].eval("""function()
    local a, sum, n = PR.AgeWear(10, nil, 20), 0, 0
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

# 3. The chat words name the edge the grade uses. Bags: "min. N free" is the fewest free slots whose bags aren't red,
# for every size of bags (its own formula in Rules.lua: floor(total * 20%) + 1)
w.rule(LEAD, "bags", True)
bad = w.clients[LEAD].eval("""function(guid)
    local bad = {}
    for total = 1, 160 do
        -- every free count: red exactly when the rule breaks; the fewest free that isn't red, from the grade itself
        local pass, minFree
        for free = 0, total do
            local v = total .. ":" .. free
            PR.PutRow(guid, "space", v, PR.DecodeBags(free .. "/" .. total), nil, "network")
            local red = PR.CheckGrade(guid, "bags") == "bad"
            local viol = PR.Violation(guid, "bags")
            if red ~= (viol ~= nil) then bad[#bad + 1] = v .. " red " .. tostring(red) end
            if viol then minFree = minFree or viol.minFree end
            if not red and not pass then pass = free end
        end
        -- the rule's words name it
        if minFree and minFree ~= pass then
            bad[#bad + 1] = total .. ": min. " .. minFree .. " free, passes from " .. tostring(pass)
        end
    end
    return table.concat(bad, "; ")
end""")(b)
check(bad == "", "bags rule: red exactly when the rule breaks, and min. free is the fewest that pass, 1 to 160 slots: %s"
      % bad[:300])
w.clients[LEAD].execute("PR.PutRow(%r, 'space', 'edge36', PR.DecodeBags('7/36'), nil, 'network')" % b)
vb_ = g.PR.Violation(b, "bags")
check(vb_ is not None and (vb_.free, vb_.total, vb_.minFree) == (7, 36, 8), "bags rule: 7 of 36 free breaks it, min. 8 free")
w.clients[LEAD].execute("PR.PutRow(%r, 'space', 'edge36b', PR.DecodeBags('8/36'), nil, 'network')" % b)
check(g.PR.Violation(b, "bags") is None, "bags rule: 8 of 36 free passes")
w.rule(LEAD, "bags", False)

# Framerate below 15 fps and Network above 400 ms: the rule breaks right past the edge and names it
w.rule(LEAD, "framerate", True)
w.rule(LEAD, "network", True)
perf = lambda item, avg: w.clients[LEAD].execute(
    "PR.PutRow(%r, %r, %r, PR.DecodeFramerate(%r), nil, 'network')"
    % (b, item, "%s%d" % (item, avg), g.PR.EncodePerf(avg, avg, avg, 15)))
perf("framerate", 15)
check(g.PR.Violation(b, "framerate") is None, "framerate rule: 15 fps passes")
perf("framerate", 14)
vf_ = g.PR.Violation(b, "framerate")
check(vf_ is not None and (vf_.value, vf_.min) == (14, 15), "framerate rule: 14 fps breaks it, the edge 15")
perf("network", 400)
check(g.PR.Violation(b, "network") is None, "network rule: 400 ms passes")
perf("network", 401)
vn_ = g.PR.Violation(b, "network")
check(vn_ is not None and (vn_.value, vn_.max) == (401, 400), "network rule: 401 ms breaks it, the edge 400")

# 4. Level gates on both sides: talents, buff food and potions count from level 10 (PR.TALENT_LEVEL,
# PR.POTIONS_FROM), Soul Shards from 18 (PR.REAGENTS' from)
waits = lambda level, ids: (g.PR.Put(b, "game.level", level, "local"),
                            [g.PR.CheckWaits(b, i) for i in ids])[1]
GATED = ("talents", "buffFood", "healthPotions")
check(waits(9, GATED) == [True] * 3 and waits(10, GATED) == [False] * 3,
      "level gates: talents, buff food and healing potions wait at level 9, count at 10: %r %r"
      % (waits(9, GATED), waits(10, GATED)))
check(g.PR.BelowTalentLevel(b) is False and (waits(9, ()), g.PR.BelowTalentLevel(b))[1] is True,
      "level gates: below the talent level at 9, not at 10")
lock = "Player-0-EDGES"
g.PR.Put(lock, "game.classFile", "WARLOCK", "local")
below = lambda level: (g.PR.Put(lock, "game.level", level, "local"),
                       g.PR.ReagentBelowLevel(lock, g.PR.REAGENTS.WARLOCK))[1]
check(below(17) is True and below(18) is False, "level gates: Soul Shards count from level 18, not at 17")

# 5. Consumables: a potion's share rounds to the nearest percent (9.5% counts, 9.4% doesn't); pet food counts down to
# exactly 20 levels below the pet
fit = w.clients[LEAD].eval("""function(amount)
    local why, share = PR.FoodFit({ potion = true, health = true, amount = amount, level = 1 }, 22, 1000, nil)
    return (why or "counts") .. " " .. tostring(share) end""")
check([fit(95), fit(94)] == ["counts 10", "w 9"], "potions: 9.5%% of the maximum rounds to 10 and counts, 9.4%% doesn't: %r"
      % [fit(95), fit(94)])
pet = w.clients[LEAD].eval("""function(level)
    return PR.PetFoodCount({ known = true, pet = true, level = level,
                             items = { { itemLevel = 20, count = 3 }, { itemLevel = 19, count = 5 } } }) end""")
check([pet(40), pet(39), pet(41)] == [3, 8, 0],
      "pet food: an item exactly 20 levels below the pet counts, 21 below doesn't: %r" % [pet(40), pet(39), pet(41)])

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
