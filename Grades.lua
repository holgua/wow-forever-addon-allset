-- Layer: rules
-- AllSet: grades, the rules layer's word on one value: "good", "warn" or "bad" (nil: no word). The Details tab turns a
-- grade into a colour and decides nothing itself (the layer rule, CLAUDE.md, decided 2 Dec 2026); without this file it
-- draws every bar and value neutral, as plain state. Each kind's edges are defined once here, and the tooltips' colour
-- scales are drawn from the same edges (PR.GradeScale), so a bar's colour and its scale can't disagree.
-- Reads no game API and no cache: only the values it is handed, the spec and the durability rule's minimum
-- (PR.RuleSettings).
local _, ns = ...
local PR = ns.PR

-- The colour edges are the Tome of Formulae's (Holger, 25 Dec 2026: docs/tome/ is the spec), one scale per
-- value, PR.SPEC.scales in ReadinessSpec.lua: orangeBelow and redBelow where less is worse, orangeFrom and redFrom
-- where more is. What a value costs a run is Costs.lua's; a colour only says whether it wants fixing.
local SCALES = PR.SPEC.scales
-- How far a value may sit off an edge and still count as on it: the whole character's Fit is a weighted average, and
-- four items at exactly 30% (Head, Neck, Chest, Wrist) average to 30.000000000000014 or a hair below, which was red
-- while every line said 30% (the test coverage audit, 8 Dec 2026). The grade and the words (what is left, 100 minus the
-- wear rounded up: Rules.lua, DetailsPanel.lua) both read this, so they can't disagree.
PR.WEAR_EPSILON = 1e-9
local EPS = PR.WEAR_EPSILON
-- x's grade on a scale of the spec; red: another red edge below (the durability minimum the leader set)
local function Band(scale, x, red)
    red = red or scale.redBelow
    if (scale.redFrom and x + EPS >= scale.redFrom) or (red and x + EPS < red) then return "bad" end
    if (scale.orangeFrom and x + EPS >= scale.orangeFrom) or (scale.orangeBelow and x + EPS < scale.orangeBelow) then
        return "warn"
    end
    return "good"
end

-- The durability rule's minimum, the spec's unless the leader set another: an item's durability is bad below it
function PR.DurabilityMin()
    local s = PR.RuleSettings and PR.RuleSettings("durability")
    return s and s.min or SCALES.Durability.redBelow
end

local GRADE = {}
-- The counts and measures graded as they are: each kind's scale. The class reagents go by their scale's name (PR.REAGENTS)
local PLAIN = { buffFood = "Buff food", drinks = "Drinks", petFood = "Pet food", healthPotions = "Healing potions",
                manaPotions = "Mana potions", framerate = "Framerate", unspent = "Unspent talent points",
                ["Ammo"] = "Ammo", ["Ankh"] = "Ankh", ["Rebirth seeds"] = "Rebirth seeds" }
for kind, name in pairs(PLAIN) do
    local scale = SCALES[name]
    GRADE[kind] = function(n) return Band(scale, n) end
end
-- The normal bags: the free slots as a share of what a run needs at this level (Costs.lua)
function GRADE.bags(free, level) return Band(SCALES.Bags, free / PR.BagsEnough(level)) end
-- Drinks of a Mage who conjures water: never red
function GRADE.conjuredDrinks(n) return Band(SCALES.Drinks, n) == "good" and "good" or "warn" end
-- Network: Avg and Max together (PR.NetworkLatency), so spikes count
function GRADE.network(avg, max) return Band(SCALES.Network, PR.NetworkLatency(avg, max)) end
-- cur, max durability points; min (optional) the minimum in percent, the rule's by default
function GRADE.durability(cur, max, min) return Band(SCALES.Durability, cur * 100 / max, min or PR.DurabilityMin()) end
-- w: Fit's wear in percent, an item's or the whole character's (0 good, 100 worn out; Fit is 100% minus it, Wear.lua).
-- Fixed edges since Durability and Fit went apart (Holger's pick B, 9 Dec 2026): the durability minimum never moves it.
function GRADE.wear(w) return Band(SCALES.Fit, 100 - w) end
-- Required add-ons, how many are missing: never red (Holger, 22 Dec 2026: "addons never go red. they go orange only.")
function GRADE.required(missing) return Band(SCALES.AddOns, missing) end
-- Weapon poison: how many of the two hands need none any more (a hand without a weapon too)
function GRADE.poison(main, off) return Band(SCALES["Weapon poison"], (main and 1 or 0) + (off and 1 or 0)) end
-- Soul Shards with the Healthstone and the Soulstone already made: each counts as the shard it took
GRADE["Soul Shards"] = function(n, healthstone, soulstone)
    return Band(SCALES["Soul Shards"], n + (healthstone and 1 or 0) + (soulstone and 1 or 0))
end
-- Spells to learn: none is good; some is no word (what they are worth is still to be found out: they count in nothing,
-- Holger, 22 Dec 2026)
function GRADE.spells(n) return n == 0 and "good" or nil end
-- Quests ready to turn in (the green part of the Quest log bar): done, good; the rest of the log has no word
-- none ready: nothing good to say, so no grade and a neutral bar (Holger, 8 Dec 2026)
function GRADE.questsReady(ready) if (tonumber(ready) or 0) > 0 then return "good" end end
-- The Hearthstone's cooldown, information only (no check, no rule: it never moves readiness; Holger, 9 Dec 2026):
-- ready is good; cooling down or not in the bags is warn; unknown has no word. h is the decoded hearthstone row,
-- minutes the whole minutes left (PR.HearthstoneMinutesLeft)
function GRADE.hearthstone(h, minutes)
    if not (h and h.known) then return nil end
    if h.notInBags then return "warn" end
    if minutes == 0 then return "good" end
    if minutes then return "warn" end
end
-- The inbox at the last mailbox visit, information only: full (mails waiting beyond what it shows) is warn
function GRADE.inbox(full) if full then return "warn" end end
-- Something not yet within reach (a weapon skill below its level, an empty slot the player could fill): warn
function GRADE.later() return "warn" end

-- Where a kind turns red, for the rules' violations (a limit: "min. 5"): the fewest that pass, for network the most ms.
-- nil for another kind.
function PR.GradeEdge(kind)
    if kind == "network" then return SCALES.Network.redFrom end
    local scale = SCALES[PLAIN[kind] or ""]
    return scale and scale.redBelow
end

-- The grade of a value of this kind, or nil for no word (an unknown kind too)
function PR.Grade(kind, ...)
    local f = GRADE[kind]
    return f and f(...) or nil
end

-- Where a bar of this kind is full, for the eye only (no edge): food at 20 or more, Buff food at 10, potions at 5; and
-- the bars with no colour scale (Holger, 15 Dec 2026, calm-party-rows rounds 12 and 16, the directions players expect):
-- Framerate at 60 fps (more is full), Network at 600 ms (more is full), Spells to learn at 10 left (a fixed scale: the
-- trainer row knows no total)
local FULL = { buffFood = 10, drinks = 20, petFood = 20, healthPotions = 5, manaPotions = 5, framerate = 60,
               network = 600, spells = 10 }
function PR.GradeFull(kind) return FULL[kind] end

-- The colour scale a bar's tooltip draws, from the same edges as the grades: the value range (max), the edges at 0, the
-- first and second edge and the end, and each band's grade, in drawing order (low values first). Made once per kind;
-- the durability scale (percent left, the tooltip of the Durability row) again when the durability minimum changes, the
-- bags' (free slots) for the level it is asked for (arg), the drinks' without a red band for a player who conjures water
-- (arg true). wear: percent worn, so its bands run the other way.
local UP, UP_CONJURED = { "bad", "warn", "good" }, { "warn", "warn", "good" }
local function Scale(max, scale) return { max = max, at = { 0, scale.redBelow, scale.orangeBelow, max }, grades = UP } end
local scales = {
    bags = Scale(1, SCALES.Bags),
    wear = { max = 100, at = { 0, 100 - SCALES.Fit.orangeBelow, 100 - SCALES.Fit.redBelow, 100 },
             grades = { "good", "warn", "bad" } },
    durability = Scale(100, SCALES.Durability),
}
for _, kind in ipairs({ "buffFood", "drinks", "petFood", "healthPotions", "manaPotions" }) do
    scales[kind] = Scale(FULL[kind], SCALES[PLAIN[kind]])
end
function PR.GradeScale(kind, arg)
    local s = scales[kind]
    if kind == "durability" then        -- a minimum above 50 closes the yellow band rather than turning it around
        local min = PR.DurabilityMin()
        s.at[2], s.at[3] = min, math.max(SCALES.Durability.orangeBelow, min)
    elseif kind == "bags" then          -- in free slots, whole ones: the fewest of each band
        if not arg then return nil end
        local enough = PR.BagsEnough(arg)
        s.max = math.ceil(enough - EPS)
        s.at[2] = math.ceil(SCALES.Bags.redBelow * enough - EPS)
        s.at[3], s.at[4] = math.ceil(SCALES.Bags.orangeBelow * enough - EPS), s.max
    elseif kind == "drinks" then
        s.at[2] = arg and 0 or SCALES.Drinks.redBelow
        s.grades = arg and UP_CONJURED or UP
    end
    return s
end

-- The highest level that is gray to a player of this level, for enemies and quests alike: they give no experience. 0:
-- none. The game's rule as the original game has it, its numbers from the Tome of Formulae (chapter 10).
local GRAY = PR.DUNGEON_SPEC.gray
function PR.GrayTo(playerLevel)
    if playerLevel <= GRAY.none then return 0 end
    for _, step in ipairs(GRAY.steps) do
        if not step.to or playerLevel <= step.to then
            return playerLevel - step.below - (step.per and math.floor(playerLevel / step.per) or 0)
        end
    end
end

-- How hard a quest is for a player, as the game colours it: "trivial" (grey: no experience, PR.GrayTo), "standard"
-- (green), "difficult" (yellow, within 2 levels), "verydifficult" (orange, 3 or 4 above), "impossible" (red, 5 or more
-- above). nil when a level is unknown.
function PR.QuestDifficulty(questLevel, playerLevel)
    if not (questLevel and playerLevel) then return nil end
    local diff = questLevel - playerLevel
    if diff >= 5 then return "impossible" end
    if diff >= 3 then return "verydifficult" end
    if diff >= -2 then return "difficult" end
    if questLevel <= PR.GrayTo(playerLevel) then return "trivial" end
    return "standard"
end
