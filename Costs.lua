-- Layer: rules
-- AllSet: what each value costs a run (Holger, 21 and 22 Dec 2026; the double pyramid, docs/readiness/pyramid.html, is the
-- spec: its math and these functions are compared on every test run, tests/areas/power_pace.py). Every value costs a
-- share of a player's Power, their strength in a fight, or minutes of the group's time (Pace), or both; Readiness.lua
-- puts them together. Neither is shown in the game: Readiness and its phrase are.
-- Pure functions of the values handed in: no cache, no game API, no colour. Every number is PR.SPEC's (ReadinessSpec.lua,
-- written from the page). Each returns the percent of Power lost and the minutes stopped; Checks.lua hands them on.
local _, ns = ...
local PR = ns.PR
local S = PR.SPEC

-- A curve's value at x: a list of { x, y } in order, straight lines between, flat beyond the ends
function PR.Curve(points, x)
    local first = points[1]
    if x <= first[1] then return first[2] end
    for i = 2, #points do
        local a, b = points[i - 1], points[i]
        if x <= b[1] then return a[2] + (b[2] - a[2]) * (x - a[1]) / (b[1] - a[1]) end
    end
    return points[#points][2]
end
local Curve = PR.Curve
-- The share still missing of what is enough: 1 at none, 0 from enough
local function Short(n, enough) return math.max(0, 1 - n / enough) end

-- One latency from the average and the spikes (Max is the 95th percentile): spikes count more
function PR.NetworkLatency(avg, max)
    local spikes = S.network.spikes
    return (avg + spikes * (max or avg)) / (1 + spikes)
end
-- The free slots a run needs at this level: later dungeons take longer
function PR.BagsEnough(level) return S.bags.enough + S.bags.percentOfLevel / 100 * level end
-- What all gear together is worth of a player's Power, by the kind of player (GearKind, Wear.lua)
local WORTH = { weapon = S.gear.weaponUser, hunter = S.gear.weaponUser, tank = S.gear.tank, caster = S.gear.caster }

PR.COST = {
    network = function(avg, max) return Curve(S.network.curve, PR.NetworkLatency(avg, max)), 0 end,
    framerate = function(fps) return Curve(S.framerate.curve, fps), 0 end,
    talents = function(points) return math.min(S.talentPoints.most, S.talentPoints.each * points), 0 end,
    buffFood = function(n) return S.buffFood.worth * Short(n, S.buffFood.enough), 0 end,
    healthPotions = function(n) return n > 0 and 0 or S.healingPotions.worth, 0 end,
    manaPotions = function(n) return n > 0 and 0 or S.manaPotions.worth, 0 end,
    petFood = function(n) return n > 0 and 0 or S.petFood.worth, 0 end,
    -- main, off: whether there is poison on that weapon (true too for a hand without one)
    poison = function(main, off)
        return (main and 0 or S.weaponPoison.mainHand) + (off and 0 or S.weaponPoison.offHand), 0
    end,
    -- Drinks: a Mage who conjures water stops a minute at most
    drinks = function(n, conjures)
        local d = S.drinks
        local stop = d.enough * d.minutesEachPerHour * S.runMinutes / 60 * Short(n, d.enough)
        return 0, conjures and math.min(d.mageMinutes, stop) or stop
    end,
    bags = function(free, level) return 0, S.bags.minutesIfFull * Short(free, PR.BagsEnough(level)) end,
    addons = function(missing) return 0, missing > 0 and S.addOns.minutes or 0 end,
    -- Fit: loss, the worth lost over all slots in percent (Wear.lua)
    fit = function(loss, kind) return WORTH[kind] * loss / 100, 0 end,
    -- Durability: the chance that the most worn item (low, percent left) breaks in the run times the trip to repair, and
    -- what the broken items take from Power on top of Fit's own loss (broken: the loss with them as empty slots)
    durability = function(low, loss, broken, kind)
        local fit = 100 - WORTH[kind] * loss / 100
        return fit > 0 and 100 * (1 - (100 - WORTH[kind] * broken / 100) / fit) or 0,
               S.durability.tripMinutes * Curve(S.durability.breaks, low) / 100
    end,
    -- The class reagents, by their scale's name (PR.REAGENTS, GameData.lua)
    ["Ammo"] = function(n) return S.ammo.worth * Short(n, S.ammo.enough), 0 end,
    ["Rebirth seeds"] = function(n) return S.rebirthSeeds.worth * Short(n, S.rebirthSeeds.enough), 0 end,
    ["Ankh"] = function(n) return 0, n > 0 and 0 or S.ankh.minutes end,
    -- Soul Shards: a run wants a Healthstone, a Soulstone and a shard for a new demon; a stone already made counts, the
    -- shards fill what is missing, in that order
    ["Soul Shards"] = function(n, healthstone, soulstone)
        local q = S.soulShards
        if not healthstone and n > 0 then n, healthstone = n - 1, true end
        if not soulstone and n > 0 then n, soulstone = n - 1, true end
        return (healthstone and 0 or q.healthstone) + (n > 0 and 0 or q.demon), soulstone and 0 or q.soulstoneMinutes
    end,
}
