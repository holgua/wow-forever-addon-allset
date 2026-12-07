-- Layer: rules
-- AllSet: readiness, the rules layer's one word on a whole player (Holger, 6 Dec 2026; proposal and model B:
-- https://claude.ai/artifact/5WnfQofdTRGPgtKaazr29b). A score from 0 to 100 out of the grades the details panel
-- already colours (Grades.lua), and the phrase that says it. The phrase is shown in the details panel's header, in
-- the badge's lines in the unit tooltip and in the minimap button's tooltip; the number only in the tooltip of the
-- panel's phrase, with the checks that fail (PR.ReadinessFails).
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

-- The checks and their weights are Checks.lua's (PR.CHECKS, the one place that judges, Holger, 7 Dec 2026): a check
-- that doesn't apply to a player (false) or has no word ("none", Checks.lua) leaves the total; one not known yet (nil) too,
-- and keeps the score below 100. A weight of 0 (Framerate, Network) counts nothing.
local LOSS = { good = 0, warn = 0.5, bad = 1 }

local kept, total, unknown
local weightless        -- the red checks of weight 0, one bit each (none since 7 Dec 2026: everything red counts)
local record            -- PR.ReadinessFails: each counted check, flat (check, weight, grade), or nil (the score alone)
local function Checks(guid)
    weightless = 0
    for i, c in ipairs(PR.CHECKS) do
        local grade = c.weight > 0 and PR.CheckGrade(guid, c.id)
        if c.weight == 0 and PR.CheckGrade(guid, c.id) == "bad" then
            -- red counts nothing in the score but makes the player not ready (red means not ready, 7 Dec 2026): the
            -- tooltip names it with the other reasons (Holger's pick B, 7 Dec 2026)
            weightless = weightless + 2 ^ i
            if record then record[#record + 1] = c; record[#record + 1] = 0; record[#record + 1] = "bad" end
        elseif grade == nil then
            unknown = true
        elseif LOSS[grade] then
            local loss = LOSS[grade]
            total = total + c.weight
            kept = kept + c.weight * (1 - loss)
            if record then record[#record + 1] = c; record[#record + 1] = c.weight; record[#record + 1] = grade end
        end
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

-- The checks that fail, for the phrase's tooltip (Holger, 6 Dec 2026: "just show the ones that fail ... with 1 / 13";
-- 7 Dec 2026, his pick A: each as the panel's row shows it): each counted check that isn't green, and each red check
-- of weight 0 (points and of 0: it makes the player not ready, Holger's pick B, 7 Dec 2026), in the panel's order,
-- as { key (the check's id), check, points, of, grade }: of is the check's share of
-- the 100 (its weight over the weights that count for this player), points what it kept of it (half for a yellow one,
-- none for a red one), both rounded. The score's hold (49 or 50) is not spread over them. Nil without a score; an
-- empty list when every counted check is green. Makes tables: only for the tooltip, while the mouse is on it.
local flat = {}
function PR.ReadinessFails(guid)
    if not PR.Readiness(guid) then return nil end
    for i = #flat, 1, -1 do flat[i] = nil end
    kept, total, unknown = 0, 0, false
    record = flat
    Checks(guid)
    record = nil
    local list = {}
    for i = 1, #flat, 3 do
        local c, weight, grade = flat[i], flat[i + 1], flat[i + 2]
        if grade ~= "good" then
            local of = total > 0 and weight * 100 / total or 0
            list[#list + 1] = { key = c.id, check = c, points = math.floor(of * (1 - LOSS[grade]) + 0.5), of = math.floor(of + 0.5),
                                grade = grade }
        end
    end
    return list
end

-- What the phrase's tooltip shows changes with this (the details panel's tip stamp): what was kept of what counted,
-- and which checks of weight 0 are red
function PR.ReadinessStamp(guid)
    if not PR.Readiness(guid) then return nil end
    return weightless * 1000000 + kept * 1000 + total
end
