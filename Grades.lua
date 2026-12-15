-- Layer: rules
-- AllSet: grades, the rules layer's word on one value: "good", "warn" or "bad" (nil: no word). The details panel turns a
-- grade into a colour and decides nothing itself (the layer rule, CLAUDE.md, decided 2 Dec 2026); without this file it
-- draws every bar and value neutral, as plain state. Each kind's edges are defined once here, and the tooltips' colour
-- scales are drawn from the same edges (PR.GradeScale), so a bar's colour and its scale can't disagree.
-- Reads no game API and no cache: only the values it is handed, and the durability rule's minimum (PR.RuleSettings).
local _, ns = ...
local PR = ns.PR

-- The durability rule's minimum, 30% unless the leader set another: an item's durability is bad below it
function PR.DurabilityMin()
    local s = PR.RuleSettings and PR.RuleSettings("durability")
    return s and s.min or 30
end
-- Fit's wear (0 good, 100 worn out; Fit is 100% minus it, Wear.lua): good up to WEAR_WARN (Fit 50%), warn up to
-- WEAR_RED (Fit 30%), bad above. Fixed edges since Durability and Fit went apart (Holger's pick B, 9 Dec 2026): the
-- durability minimum moves Durability only, never Fit. Age's and Pawn's bends (Wear.lua) read these.
local WEAR_WARN, WEAR_RED = 50, 70
PR.WEAR_WARN, PR.WEAR_RED = WEAR_WARN, WEAR_RED

-- A bag is fuller the worse (Holger's user test, 3 Dec 2026): good up to 60% used, warn below 80%, bad from 80%
local BAGS_WARN, BAGS_BAD = 60, 80
-- Food and drink left: bad below 5, warn below 10, good from 10; the bar is full at 20 or more
local SUPPLY_BAD, SUPPLY_WARN, SUPPLY_FULL = 5, 10, 20
-- Potions left (one every 2 min at most, so fewer than food): bad at none, warn at 1 or 2, good from 3; full at 5
local POTIONS_BAD, POTIONS_WARN, POTIONS_FULL = 1, 3, 5
-- An item's durability: bad below the rule's minimum, warn below half
local DURABILITY_WARN = 50

local GRADE = {}
-- A grade for a count where more is better: bad below the first edge, warn below the second, good from it
local function Below(bad, warn)
    return function(n)
        if n < bad then return "bad" end
        if n < warn then return "warn" end
        return "good"
    end
end
-- used, total slots
function GRADE.bags(used, total)
    if total <= 0 or used * 100 <= BAGS_WARN * total then return "good" end
    if used * 100 < BAGS_BAD * total then return "warn" end
    return "bad"
end
-- n left
GRADE.supply = Below(SUPPLY_BAD, SUPPLY_WARN)
GRADE.potions = Below(POTIONS_BAD, POTIONS_WARN)
-- cur, max durability points; min (optional) the minimum in percent, the rule's by default
function GRADE.durability(cur, max, min)
    if cur * 100 < (min or PR.DurabilityMin()) * max then return "bad" end
    if cur * 100 < DURABILITY_WARN * max then return "warn" end
    return "good"
end
-- How far a wear may sit above an edge and still count as on it: the whole character's Fit is a weighted average, and
-- four items at exactly 30% (Head, Neck, Chest, Wrist) average to 70.000000000000014, which was red while every line
-- said 30% (the test coverage audit, 8 Dec 2026). The grade and the words (what is left, 100 minus the wear rounded
-- up: Rules.lua, DetailsPanel.lua) both read this, so they can't disagree. Durability is the lowest item and needs none.
PR.WEAR_EPSILON = 1e-9
local EPS = PR.WEAR_EPSILON
-- w: Fit's wear in percent (an item's or the whole character's)
function GRADE.wear(w)
    if w <= WEAR_WARN + EPS then return "good" end
    if w <= WEAR_RED + EPS then return "warn" end
    return "bad"
end
-- Required add-ons loaded, have of total: all of them or not (one missing is enough for Not ready)
function GRADE.required(have, total) return have == total and "good" or "bad" end
-- Unspent talent points: one is already too many
function GRADE.unspent(n) return n == 0 and "good" or "bad" end
-- The class reagent carried (Ammo, Soul Shard, Ankh, Rebirth seeds), once a spell uses it: none is bad (the reagents
-- rule's Not ready), any is good
function GRADE.reagent(n) return n == 0 and "bad" or "good" end
-- The last class trainer visit: bad when a trainer spell came in after it (forgotten or due, the same to a leader)
function GRADE.trainer(newSince) return newSince and "bad" or "good" end
-- Spells to learn: none is good; some is no word (leaving a spell out is the player's choice)
function GRADE.spells(n) return n == 0 and "good" or nil end
-- A count of problems (items in red, empty slots that count): any is bad; else a count of items in yellow: any is
-- warn (Holger, 7 Dec 2026: a paper doll with yellow bars is not green); none is good
function GRADE.problems(n, warns) return n > 0 and "bad" or (warns or 0) > 0 and "warn" or "good" end
-- Quests ready to turn in (the green part of the Quest log bar): done, good; the rest of the log has no word
-- none ready: nothing good to say, so no grade and a neutral bar (Holger, 8 Dec 2026)
function GRADE.questsReady(ready) if (tonumber(ready) or 0) > 0 then return "good" end end
-- Framerate, the frames per second (Holger, 7 Dec 2026): bad below 15, warn below 30, good from 30
local FPS_BAD, FPS_WARN = 15, 30
GRADE.framerate = Below(FPS_BAD, FPS_WARN)
-- Network, the world latency in ms: good below 150, warn up to 400, bad above
local MS_WARN, MS_BAD = 150, 400
function GRADE.network(ms)
    if ms > MS_BAD then return "bad" end
    if ms >= MS_WARN then return "warn" end
    return "good"
end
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

-- Where a kind turns red, for the rules' violations (a limit: "min. 5", "min. 8 free"):
-- supply and potions the fewest that pass, bags the percent used that is red, framerate the fewest fps that pass,
-- network the most ms that pass. nil for another kind.
local RED_EDGE = { supply = SUPPLY_BAD, potions = POTIONS_BAD, bags = BAGS_BAD, framerate = FPS_BAD, network = MS_BAD }
function PR.GradeEdge(kind) return RED_EDGE[kind] end

-- The grade of a value of this kind, or nil for no word (an unknown kind too)
function PR.Grade(kind, ...)
    local f = GRADE[kind]
    return f and f(...) or nil
end

-- The colour scale a bar's tooltip draws, from the same edges as the grades: the value range (max), the edges at 0, the
-- first and second edge and the end, and each band's grade, in drawing order (low values first). Made once per kind;
-- the durability scale (percent left, the tooltip of the Durability row) again when the durability minimum changes.
local scales = {
    bags = { max = 100, at = { 0, BAGS_WARN, BAGS_BAD, 100 }, grades = { "good", "warn", "bad" } },
    supply = { max = SUPPLY_FULL, at = { 0, SUPPLY_BAD, SUPPLY_WARN, SUPPLY_FULL }, grades = { "bad", "warn", "good" } },
    potions = { max = POTIONS_FULL, at = { 0, POTIONS_BAD, POTIONS_WARN, POTIONS_FULL }, grades = { "bad", "warn", "good" } },
    wear = { max = 100, at = { 0, WEAR_WARN, WEAR_RED, 100 }, grades = { "good", "warn", "bad" } },
    durability = { max = 100, at = { 0, 30, DURABILITY_WARN, 100 }, grades = { "bad", "warn", "good" } },
}
function PR.GradeScale(kind)
    local s = scales[kind]
    if kind == "durability" then        -- a minimum above 50 closes the yellow band rather than turning it around
        local min = PR.DurabilityMin()
        s.at[2], s.at[3] = min, math.max(DURABILITY_WARN, min)
    end
    return s
end
-- Where a bar of this kind is full: SUPPLY_FULL food, POTIONS_FULL potions; and the bars with no colour scale (Holger,
-- 15 Dec 2026, calm-party-rows rounds 12 and 16, the directions players expect): Framerate at 60 fps (more is full),
-- Network at 600 ms (more is full), Spells to learn at 10 left (a fixed scale: the trainer row knows no total)
local FULL = { framerate = 60, network = 600, spells = 10 }
function PR.GradeFull(kind) return FULL[kind] or scales[kind] and scales[kind].max end

-- How hard a quest is for a player, as the game colours it: "trivial" (grey: no experience), "standard" (green),
-- "difficult" (yellow, within 2 levels), "verydifficult" (orange, 3 or 4 above), "impossible" (red, 5 or more above).
-- The grey level is the game's (Classic's): 5 below up to level 5, then 5 + level / 10 below up to 39, 1 + level / 5
-- below up to 59, 9 below from 60. nil when a level is unknown.
function PR.QuestDifficulty(questLevel, playerLevel)
    if not (questLevel and playerLevel) then return nil end
    local diff = questLevel - playerLevel
    if diff >= 5 then return "impossible" end
    if diff >= 3 then return "verydifficult" end
    if diff >= -2 then return "difficult" end
    local grey
    if playerLevel <= 5 then grey = 0
    elseif playerLevel < 40 then grey = playerLevel - 5 - math.floor(playerLevel / 10)
    elseif playerLevel < 60 then grey = playerLevel - 1 - math.floor(playerLevel / 5)
    else grey = playerLevel - 9 end
    if questLevel <= grey then return "trivial" end
    return "standard"
end
