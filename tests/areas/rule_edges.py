"""The rules' numbers at their edges: each threshold, floor and level gate the test coverage audit (8 Dec 2026,
project files test-coverage-audit/coverage.png) found tested only on one side, or not at all. The value right at an
edge and the one next to it, and that the chat words name the same edge the grade uses.

Run alone: python tests/run_tests.py rule_edges   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

B = "Borin Stonehand"

# 1. Condition exactly at the durability minimum (the audit's bug): Borin, level 5 (no empty slot counts), wears four
# items at exactly 30% durability, Head, Shoulder, Wrist and Off Hand. Their weighted average is 70.00000000000001 in
# floating point, a hair above the red limit 70: he was Not ready while the chat line said "Condition 30% (min. 30%)".
# The grade now allows the same margin the words round with (PR.WEAR_EPSILON), so 30% passes.
p = party()[:2]
p[1]["level"] = 5
p[1]["durability"] = {s: [30, 100] for s in (1, 3, 9, 17)}
p[1]["equipped"] = {s: 5 for s in (1, 3, 9, 17)}
w = World(p)
w.check(LEAD)
g = w.g(LEAD)
b = w.guid(B)
t = g.PR.WearTotals(b)
check(t.n == 4 and t.empty == 0 and 70 < t.total < 70 + 1e-9,
      "condition edge: four items at 30%% average to a hair above 70 in floating point: %r" % t.total)
check(g.PR.CheckGrade(b, "condition") == "warn" and w.look(LEAD, B) == "installed"
      and g.PR.Violation(b, "durability") is None and "Not ready" not in w.prints(LEAD)[-1],
      "condition edge: Condition exactly 30%% is not red and not Not ready: %r %r" % (w.look(LEAD, B), w.prints(LEAD)[-1]))
check(V(w.open(LEAD, B), "Equipment/Condition") == "30%", "condition edge: the panel says 30%")
# The margin is the words' rounding, no more: the next durability step down (others' durability travels in 5% steps)
# is red and says 25%
p2 = party()[:2]
p2[1]["level"] = 5
p2[1]["durability"] = {s: [25, 100] for s in (1, 3, 9, 17)}
p2[1]["equipped"] = {s: 5 for s in (1, 3, 9, 17)}
w2 = World(p2)
w2.check(LEAD)
v2 = w2.g(LEAD).PR.Violation(w2.guid(B), "durability")
check(w2.look(LEAD, B) == "notready" and v2 is not None and v2.condition == 25
      and "Condition 25% (min. 30%)" in w2.prints(LEAD)[-1],
      "condition edge: 25%% is red, Not ready, and says so: %r" % w2.prints(LEAD)[-1])
wg = lambda x: g.PR.Grade("wear", x)
check([wg(x) for x in (50, 50 + 1e-12, 50.001, 70, 70 + 1e-12, 70.001)] == ["good", "good", "warn", "warn", "warn", "bad"],
      "grades: wear & tear on an edge, or a rounding error above it, is still on it; anything more is past it")

# 2. A durability minimum above 50: the red limit never goes below the yellow edge (PR.WearRedLimit's floor), so the
# yellow band closes rather than turning around
g.PR.SetDurabilityMin(60)
check(g.PR.WearRedLimit() == 50 and [wg(x) for x in (50, 50.001)] == ["good", "bad"]
      and g.PR.GradeScale("wear").at[3] == 50,
      "red limit: a minimum of 60%% puts it at 50, never 40; the scale follows: %r" % g.PR.WearRedLimit())
g.PR.SetDurabilityMin(30)
check(g.PR.WearRedLimit() == 70 and g.PR.GradeScale("wear").at[3] == 70, "red limit: back at 70 with the minimum 30%")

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
check("Bags 7 / 36 free (min. 8 free)" in g.PR.NotReadyText(g.PR.NotReadyInfo(b)),
      "bags rule: the chat words: %r" % g.PR.NotReadyText(g.PR.NotReadyInfo(b)))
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
check(g.PR.Violation(b, "framerate") is not None
      and "Framerate 14 fps (min. 15)" in g.PR.NotReadyText(g.PR.NotReadyInfo(b)),
      "framerate rule: 14 fps breaks it and says the edge: %r" % g.PR.NotReadyText(g.PR.NotReadyInfo(b)))
perf("network", 400)
check(g.PR.Violation(b, "network") is None, "network rule: 400 ms passes")
perf("network", 401)
check(g.PR.Violation(b, "network") is not None
      and "Network 401 ms (max. 400)" in g.PR.NotReadyText(g.PR.NotReadyInfo(b)),
      "network rule: 401 ms breaks it and says the edge: %r" % g.PR.NotReadyText(g.PR.NotReadyInfo(b)))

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

# 6. Wear & tear's parts: an item with no durability points (0 / 0) has no durability share, only its age's
check(g.PR.DurabilityWear(w.clients[LEAD].eval("{0, 0}")) is None
      and list(g.PR.WearAndTear(0, w.clients[LEAD].eval("{0, 0}"))) == [0, 0, None],
      "wear: 0 max durability is no durability, age alone counts")

# 7. Quest difficulty: the grey level in each of the game's bands and where they meet (5 below up to level 5, 5 +
# level / 10 below up to 39, 1 + level / 5 below up to 59, 9 below from 60)
D = g.PR.QuestDifficulty
grey = lambda player: max([q for q in range(0, player) if D(q, player) == "trivial"] or [0])
check([grey(lv) for lv in (5, 6, 39, 40, 50, 59, 60)] == [0, 1, 31, 31, 39, 47, 51],
      "quests: the highest grey quest level at player levels 5, 6, 39, 40, 50, 59, 60: %r"
      % [grey(lv) for lv in (5, 6, 39, 40, 50, 59, 60)])
check(D(32, 40) == "standard" and D(40, 50) == "standard" and D(48, 59) == "standard",
      "quests: one level above the grey level is green")
