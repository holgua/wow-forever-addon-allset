-- Layer: rules
-- AllSet: readiness, the rules layer's one word on a whole player (Holger, 6 Dec 2026; proposal and model B:
-- https://claude.ai/artifact/5WnfQofdTRGPgtKaazr29b). A score from 0 to 100 out of the grades the details panel
-- already colours (Grades.lua), and the phrase that says it. The phrase is shown in the details panel's header, in
-- the badge's lines in the unit tooltip and in the minimap button's tooltip; the number only in the tooltip of the
-- panel's phrase, with the checks that fail (PR.ReadinessFails).
--
-- The score (Holger's least-worst score, 7 Dec 2026, pictures in the project files: readiness-hover-b/): it starts at
-- 100 and every check that isn't green multiplies it down by its weight, a red one by 1 - weight/35 (15: 0.57, 10:
-- 0.71, 5: 0.86), an orange one by 1 - weight/140 (15: 0.89, 10: 0.93, 5: 0.96). How many checks a class has changes
-- nothing, and a few red checks spread players over the whole scale. Rounded, never 100 while anything isn't green or
-- is unknown, never 0 while something is kept. No hold: the phrase and its colour come from the score alone (Holger's
-- pick C, 11 Dec 2026, reversing 7 Dec's "the colour comes from the checks": PR.READINESS_GRADES, green from 80, orange
-- from 50, red below), so a Not ready player can read orange or green; red means not ready still holds for the checks,
-- the panel's rows and the badge's rule, not for the phrase. Mock-up: https://claude.ai/artifact/LjMNYRzKyd3M6WFWZvss1B
-- No score (nil) for a player the badge shows as Checking, No AllSet or Offline (never yourself), and without grades
-- (the UI works with no rules: the layer rule, CLAUDE.md). Reads only the cache (through the rules' own helpers) and
-- the grades; decides no colour (the display turns the grade into one).
local _, ns = ...
local PR = ns.PR

-- The eleven phrases, best first: the one place that names them (Holger, 6 Dec 2026: "we will swap out one or the other
-- phrase in the future"). Each: the lowest score it covers and the phrase as it starts a line. Holger's picks and
-- their order from a simulated card sort over WoW players, 6 Dec 2026, kept for their humour (7 Dec 2026), and "Born
-- ready" only at 100, when every check is green.
PR.READINESS_PHRASES = {
    { min = 100, text = "Born ready" },
    { min = 90, text = "Properly ready" },
    { min = 80, text = "As ready as it gets" },
    { min = 70, text = "Acceptably ready" },
    { min = 60, text = "Ready enough, I suppose" },
    { min = 50, text = "Kind of ready" },
    { min = 40, text = "Ready-adjacent" },
    { min = 30, text = "Not ready, but trying" },
    { min = 20, text = "Ready if you squint" },
    { min = 10, text = "Ready to disappoint" },
    { min = 0, text = "Technically present" },
}

-- The phrase's colour, by thirds of the list above (Holger's pick C, 11 Dec 2026): the one place the edges sit, each
-- the lowest score of its grade, best first. Green: Born ready to As ready as it gets; orange: Acceptably ready to Kind
-- of ready; red: Ready-adjacent and down.
PR.READINESS_GRADES = {
    { min = 80, grade = "good" },
    { min = 50, grade = "warn" },
    { min = 0, grade = "bad" },
}

-- The checks and their weights are Checks.lua's (PR.CHECKS, the one place that judges, Holger, 7 Dec 2026): a check
-- that doesn't apply to a player (false) or has no word ("none", Checks.lua) counts nothing; one not known yet (nil) or
-- not counted yet at this level (PR.CheckWaits) keeps the score below 100: Born ready needs every row to count
-- (Holger's pick, 7 Dec 2026).
local DIVISOR = { warn = 140, bad = 35 }

local score, unknown, worst, mask
local record            -- PR.ReadinessFails: each check that isn't green, flat (check, grade), or nil (the score alone)
local function Checks(guid)
    for i, c in ipairs(PR.CHECKS) do
        local grade = PR.CheckGrade(guid, c.id)
        if grade == nil or (grade == false and PR.CheckWaits(guid, c.id)) then
            unknown = true
        elseif DIVISOR[grade] then
            score = score * math.max(0, 1 - c.weight / DIVISOR[grade])
            if grade == "bad" or not worst then worst = grade end
            mask = mask + (grade == "bad" and 2 or 1) * 3 ^ i
            if record then record[#record + 1] = c; record[#record + 1] = grade end
        end
    end
end

local function Run(guid)
    if not (PR.Grade and guid) then return nil end
    -- yourself: you have AllSet and your rows are your own, so no check is needed first (the minimap button alone)
    local look = guid == PR.myGUID and (PR.NotReady(guid) and "notready" or "installed") or PR.Look(guid)
    if look ~= "installed" and look ~= "notready" then return nil end
    score, unknown, worst, mask = 1, false, nil, 0
    Checks(guid)
    if look == "notready" then worst = "bad" end
    local n = math.floor(score * 100 + 0.5)
    if n == 100 and (score < 1 or unknown) then n = 99 end
    if n == 0 and score > 0 then n = 1 end
    return n
end

-- The score, 0 to 100, or nil (see the top of the file)
function PR.Readiness(guid) return Run(guid) end

-- The first entry of a list, best first, whose min the score reaches (the last one below them all)
local function Covering(list, n)
    for _, e in ipairs(list) do if n >= e.min then return e end end
    return list[#list]
end

-- The phrase for a score: its entry in PR.READINESS_PHRASES ({ min, text })
function PR.ReadinessPhraseFor(n) return Covering(PR.READINESS_PHRASES, n) end

-- The phrase's grade for a score: "good", "warn" or "bad" (PR.READINESS_GRADES)
function PR.ReadinessGradeFor(n) return Covering(PR.READINESS_GRADES, n).grade end

-- This player's phrase and its colour, { text, grade }, or nil without a score; one table, filled again on each call
local phrase = {}
function PR.ReadinessPhrase(guid)
    local n = Run(guid)
    if not n then return nil end
    phrase.text, phrase.grade = PR.ReadinessPhraseFor(n).text, PR.ReadinessGradeFor(n)
    return phrase
end

-- The checks that fail, for the phrase's tooltip (Holger, 6 Dec 2026: "just show the ones that fail"; 7 Dec 2026, his
-- pick A: each as the panel's row shows it): each check that isn't green, in the panel's order, as { key (the check's
-- id), check, grade }. Nil without a score; an empty list when every check is green. Makes tables: only for the
-- tooltip, while the mouse is on it.
local flat = {}
function PR.ReadinessFails(guid)
    for i = #flat, 1, -1 do flat[i] = nil end
    record = flat
    local n = Run(guid)
    record = nil
    if not n then return nil end
    local list = {}
    for i = 1, #flat, 2 do
        list[#list + 1] = { key = flat[i].id, check = flat[i], grade = flat[i + 1] }
    end
    return list
end

-- What the phrase's tooltip shows changes with this (the details panel's tip stamp): the score, which checks aren't
-- green and how, and whether the badge says Not ready
function PR.ReadinessStamp(guid)
    local n = Run(guid)
    if not n then return nil end
    return (mask * 1000 + n) * 2 + (worst == "bad" and 1 or 0)
end

-- The check that holds this player back most (the dungeon panel's player tile, Holger, 20 Dec 2026): the one that
-- takes the score down furthest, a red one before any orange one (red means not ready, whatever its weight), then by
-- weight, then the panel's order. { key, check, grade } as PR.ReadinessFails gives it, or nil (no score, or every
-- check green).
function PR.ReadinessWorst(guid)
    local best
    for _, f in ipairs(PR.ReadinessFails(guid) or {}) do
        if not best or (f.grade == "bad" and best.grade ~= "bad")
           or (f.grade == best.grade and f.check.weight > best.check.weight) then
            best = f
        end
    end
    return best
end
