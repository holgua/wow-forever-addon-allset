-- AllSet: readiness, the rules layer's one word on a whole player (Holger, 6 Dec 2026; proposal and model B:
-- https://claude.ai/artifact/5WnfQofdTRGPgtKaazr29b). A score from 0 to 100 out of the grades the details panel
-- already colours (Grades.lua), and the phrase that says it. Only the phrase is shown: in the details panel's header,
-- in the badge's lines in the unit tooltip and in the minimap button's tooltip. The number is never on screen.
--
-- The score (model B): every check that applies and is known has a weight; a green check keeps all of it, a yellow one
-- half, a red one none. The score is the share kept, rounded like PR.Percent (never 100 while anything is lost or
-- unknown). Then it is held on the badge's line: 49 at most while a rule fails (the badge's Not ready), 50 at least
-- while none does, so the phrase never disagrees with the badge. No score (nil) for a player the badge shows as
-- Checking, No AllSet or Offline (never yourself), and without grades (the UI works with no rules: the layer rule, CLAUDE.md).
-- Reads only the cache (through the rules' own helpers) and the grades; decides no colour (the display turns a
-- phrase's grade into one).
local _, ns = ...
local PR = ns.PR

-- The ten phrases, best first: the one place that names them (Holger, 6 Dec 2026: "we will swap out one or the other
-- phrase in the future"). Each: the lowest score it covers, the phrase as it starts a line, its grade. Holger's picks
-- and their order from a simulated card sort over WoW players, 6 Dec 2026.
PR.READINESS_PHRASES = {
    { min = 90, text = "Properly ready", grade = "good" },
    { min = 80, text = "As ready as it gets", grade = "warn" },
    { min = 70, text = "Acceptably ready", grade = "warn" },
    { min = 60, text = "Ready enough, I suppose", grade = "warn" },
    { min = 50, text = "Kind of ready", grade = "warn" },
    { min = 40, text = "Ready-adjacent", grade = "bad" },        -- 49 and below: Not ready, a rule fails
    { min = 30, text = "Not ready, but trying", grade = "bad" },
    { min = 20, text = "Ready if you squint", grade = "bad" },
    { min = 10, text = "Ready to disappoint", grade = "bad" },
    { min = 0, text = "Technically present", grade = "bad" },
}

-- Each check's weight. A check that doesn't apply to a player (no mana, not a hunter, no reagent class, below level
-- 10 for talents) or isn't known leaves the total. Not counted, so nothing counts twice and nothing counts a leader
-- would not act on: Buff food (Plain food counts it), empty slots (Condition counts them), Weapon skills (never red),
-- Others (no target), special bags.
PR.READINESS_WEIGHTS = {
    required = 15, talents = 10, condition = 20, reagents = 5,
    bags = 10, food = 10, drinks = 10, healthPotions = 5, manaPotions = 5, petFood = 5,
    spells = 5, pawn = 5,
}
local W = PR.READINESS_WEIGHTS
local LOSS = { good = 0, warn = 0.5, bad = 1 }
local TALENTS_FROM = 10          -- the first talent point comes at level 10

local kept, total, unknown
local function Count(weight, grade)
    local loss = grade and LOSS[grade]
    if not loss then unknown = true; return end
    total = total + weight
    kept = kept + weight * (1 - loss)
end

local status = {}
local function Checks(guid)
    local G = PR.Grade
    -- Required add-ons: all loaded or not; an AllSet whose rows can't be read is unknown here (its rule says Not ready)
    local st = PR.RequiredStatus(guid, status)
    if st.row and not st.state then Count(W.required, G("required", st.have, st.n)) else unknown = true end
    -- Unspent talent points, from level 10
    local level = PR.Get(guid, "game.level")
    if not (level and level < TALENTS_FROM) then
        local n = PR.HasRow(guid, "unspentTalentPoints") and PR.Row(guid, "unspentTalentPoints")
        if n then Count(W.talents, G("unspent", n)) else unknown = true end
    end
    -- Condition, the whole character's (Wear.lua)
    local wear = PR.WearTotals and PR.WearTotals(guid)
    if wear and wear.total then Count(W.condition, G("wear", wear.total)) else unknown = true end
    -- The class reagent, once the class has learned what needs it
    local classFile = PR.Get(guid, "game.classFile")
    if PR.REAGENTS[classFile or ""] then
        local r = PR.Row(guid, "reagents")
        if r and r.learned then Count(W.reagents, r.count == 0 and "bad" or "good") end
    end
    -- Bags (the normal bags)
    local space = PR.Row(guid, "space")
    if space and space.known then Count(W.bags, G("bags", space.total - space.free, space.total)) else unknown = true end
    -- Food, drinks and potions as the rules count them; Plain food with the buff food, as its bar
    local food = PR.FoodCounts(guid)
    if food and food.known then
        Count(W.food, G("supply", food.food + food.buff))
        if food.drinks then Count(W.drinks, G("supply", food.drinks)) end
        Count(W.healthPotions, G("potions", food.healthPotions))
        if food.manaPotions then Count(W.manaPotions, G("potions", food.manaPotions)) end
    else
        unknown = true
    end
    -- Pet food, for a hunter with a pet out: the food's edges
    if classFile == "HUNTER" then
        local n = PR.PetFoodCount(PR.Row(guid, "petFood"))
        if n then Count(W.petFood, G("supply", n)) end
    end
    -- Spells to learn: red only when spells came in after the last trainer visit
    local t = PR.Row(guid, "trainer")
    if t and t.known then Count(W.spells, t.new and "bad" or "good") else unknown = true end
    -- A Pawn upgrade waiting in the bags (players with Pawn)
    local up = PR.Row(guid, "pawn")
    if up and up.known then
        if up.pawn then Count(W.pawn, next(up.slots) and "bad" or "good") end
    else
        unknown = true
    end
end

-- The score, 0 to 100, or nil (see the top of the file)
function PR.Readiness(guid)
    if not (PR.Grade and guid) then return nil end
    -- yourself: you have AllSet and your rows are your own, so no check is needed first (the minimap button alone)
    local look = guid == PR.myGUID and (PR.NotReady(guid) and "notready" or "installed") or PR.Look(guid)
    if look ~= "installed" and look ~= "notready" then return nil end
    kept, total, unknown = 0, 0, false
    Checks(guid)
    local score = total > 0 and math.floor(kept * 100 / total + 0.5) or 100
    if score == 100 and (kept < total or unknown) then score = 99 end
    if score == 0 and kept > 0 then score = 1 end
    if look == "notready" then return math.min(score, 49) end
    return math.max(score, 50)
end

-- The phrase for a score: its entry in PR.READINESS_PHRASES ({ min, text, grade })
function PR.ReadinessPhraseFor(score)
    local list = PR.READINESS_PHRASES
    for _, p in ipairs(list) do if score >= p.min then return p end end
    return list[#list]
end

-- This player's phrase entry, or nil without a score
function PR.ReadinessPhrase(guid)
    local score = PR.Readiness(guid)
    return score and PR.ReadinessPhraseFor(score)
end
