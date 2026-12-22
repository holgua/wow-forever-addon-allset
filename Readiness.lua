-- Layer: rules
-- AllSet: readiness, the rules layer's one word on a whole player (Holger, 6 Dec 2026). A score from 0 to 100 and the
-- phrase that says it. The phrase is shown in the details panel's header, in the badge's lines in the unit tooltip and
-- in the minimap button's tooltip; the number only in the tooltip of the panel's phrase, with the rows to fix
-- (PR.ReadinessFails).
--
-- The score (Holger, 21 and 22 Dec 2026; the double pyramid, docs/readiness/pyramid.html, is the spec, its math compared
-- with this on every test run, tests/areas/power_pace.py):
--   Power      100 x (1 - loss) for everything that makes the player weaker in a fight: gear, talents, poison, food ...
--   Pace       100 x run / (run + minutes stopped) for everything that makes the group wait: a trip to repair, drinks ...
--   Readiness  Power x (Pace / 100) ^ (Pace's share / Power's share), 60 to 40
-- What each value costs is Checks.lua's (with Costs.lua). Power and Pace are never shown (Holger, 22 Dec 2026: "don't
-- show power or pace at all in the UI for now"); a dungeon reads Power alone (DungeonRating.lua). Rounded, never 100
-- while anything costs something, is unknown or doesn't count yet at the player's level; never 0 while something is left.
-- The phrase and its colour come from the score alone (Holger's pick C, 11 Dec 2026); a red row is something to fix, not
-- a verdict on the player (Holger, 22 Dec 2026: "Not ready" went).
-- No score (nil) for a player the badge shows as Checking, No AllSet or Offline (never yourself), and without grades
-- (the UI works with no rules: the layer rule, CLAUDE.md). Reads only the cache (through the rules' own helpers); decides
-- no colour (the display turns the grade into one).
local _, ns = ...
local PR = ns.PR
local SPEC = PR.SPEC
local SHARE = SPEC.split.pace / SPEC.split.power

-- The eleven phrases, best first, each { min, text }: the lowest score it covers and the phrase as it starts a line; the
-- spec has them (Holger, 6 Dec 2026: "we will swap out one or the other phrase in the future"). Holger's picks and
-- their order from a simulated card sort over WoW players, 6 Dec 2026, kept for their humour (7 Dec 2026).
PR.READINESS_PHRASES = {}
for i = #SPEC.phrases, 1, -1 do
    PR.READINESS_PHRASES[#PR.READINESS_PHRASES + 1] = { min = SPEC.phrases[i][1], text = SPEC.phrases[i][2] }
end

-- The phrase's colour (Holger's pick C, 11 Dec 2026), each the lowest score of its grade, best first
PR.READINESS_GRADES = {
    { min = SPEC.readinessColors.green, grade = "good" },
    { min = SPEC.readinessColors.orange, grade = "warn" },
    { min = 0, grade = "bad" },
}

-- Whether this player gets a score: they have AllSet and its rows are here; yourself always, your rows are your own, so
-- no check is needed first (the minimap button alone)
local function Judged(guid)
    return PR.Grade and guid and (guid == PR.myGUID or PR.Look(guid) == "installed")
end

-- How strong this player is in a fight, 0 to 100, for the dungeons (DungeonRating.lua); nil without a score
function PR.Power(guid)
    return Judged(guid) and (PR.CheckCosts(guid)) or nil
end

-- Power, the minutes stopped, and Readiness as worked out, before it is rounded (the tests compare it with the page's)
function PR.ReadinessExact(guid)
    local power, minutes, waits = PR.CheckCosts(guid)
    if not power then return nil end
    return power * (SPEC.runMinutes / (SPEC.runMinutes + minutes)) ^ SHARE, power, minutes, waits
end

-- The score, 0 to 100, or nil (see the top of the file)
function PR.Readiness(guid)
    if not Judged(guid) then return nil end
    local x, _, _, waits = PR.ReadinessExact(guid)
    local n = math.floor(x + 0.5)
    if n == 100 and (waits or x < 100 - 1e-9) then n = 99 end
    if n == 0 and x > 0 then n = 1 end
    return n
end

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
    local n = PR.Readiness(guid)
    if not n then return nil end
    phrase.text, phrase.grade = PR.ReadinessPhraseFor(n).text, PR.ReadinessGradeFor(n)
    return phrase
end

-- The rows to fix, for the phrase's tooltip (Holger, 6 Dec 2026: "just show the ones that fail"; 7 Dec 2026, his pick A:
-- each as the panel's row shows it): each check that is red or orange, in the panel's order, as { key (the check's id),
-- check, grade }. Nil without a score; an empty list with none (a player can read 94% with every row green: Holger,
-- 22 Dec 2026, "leave the small things out"). Makes tables: only for the tooltip, while the mouse is on it.
function PR.ReadinessFails(guid)
    if not Judged(guid) then return nil end
    local list = {}
    for _, c in ipairs(PR.CHECKS) do
        local grade = PR.CheckGrade(guid, c.id)
        if grade == "warn" or grade == "bad" then list[#list + 1] = { key = c.id, check = c, grade = grade } end
    end
    return list
end

-- What the phrase's tooltip shows changes with this (the details panel's tip stamp): the score, and which checks are
-- orange or red
function PR.ReadinessStamp(guid)
    local n = PR.Readiness(guid)
    if not n then return nil end
    local mask = 0
    for i, c in ipairs(PR.CHECKS) do
        local grade = PR.CheckGrade(guid, c.id)
        if grade == "warn" or grade == "bad" then mask = mask + (grade == "bad" and 2 or 1) * 3 ^ i end
    end
    return mask * 1000 + n
end
