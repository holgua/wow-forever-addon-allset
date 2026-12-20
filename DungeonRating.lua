-- Layer: rules
-- AllSet: how ready the party is for each dungeon (Holger, 20 Dec 2026, refine/dungeon-panel/brief.md in the project
-- files; the math page, model D: https://claude.ai/artifact/JKVzQmifpQ4avDEqUwgEuT). A judgement, so it lives with the
-- rules: the dungeon panel (DungeonPanel.lua) only draws what this says.
--
-- Two pulls are rated, the dungeon's hardest pull and its highest-level boss, and the worse of the two counts (Holger,
-- 20 Dec 2026: "Yes! Obviously!"). A pull is a list of parts, each a weight at its own level (adds at theirs: Nandos's
-- wolves are 18 to 21, not 25); rares and optional bosses don't count (DungeonData.lua). For a pull and the members:
--   curve      fC(x) = 1.12^x below 0, 1.04^x up to 3, then 1.04^3 * 1.35^(x - 3)
--   load       a member's load at level p = the sum of each part's weight * fC(part level - p)
--   strength   = the member's role weight / (load / the pull's whole weight): tank 2, damage 1, healer 0.75 (no
--                role: damage)
--   capacity   = 5.3 * the sum of the strengths / 5.75, times 0.7 for a missing tank and 0.7 for a missing healer
--   ratio      = the pull's whole weight / capacity
--   pullScore  = 100 up to 60%, 80 at 100%, 50 at 120%, 0 at 150%, in straight lines between
-- score = the worse pullScore * the party's lowest own readiness (PR.Readiness, Readiness.lua) / 100, rounded; its
-- grade and phrase are readiness's (PR.ReadinessGradeFor, PR.ReadinessPhraseFor). A tile is dimmed when nobody in the
-- party gets experience there any more (every level known and above the dungeon's last) or when its grade is red.
-- Each dungeon's start comes from the same model, worked out once at load (Holger, 20 Dec 2026: one source for the
-- math, no start numbers shipped): the lowest level where five players of that level (tank, healer, three damage) at
-- 90% own readiness score green on both pulls, at most the last level with experience (PR.DungeonStart; d.start).
-- Reads only the cache and static data.
local _, ns = ...
local PR = ns.PR

local M = {
    ROLE_WEIGHT = { TANK = 2, DAMAGER = 1, HEALER = 0.75 },
    CAPACITY = 5.3,             -- what a party of five at the pull's own level, tank and healer, can take
    FULL = 5.75,                -- that party's strength: 2 + 0.75 + 3 * 1
    MISSING = 0.7,              -- a missing tank, a missing healer: each
    -- pullScore's corners: (ratio, score), in order
    SCORE = { { 0.6, 100 }, { 1.0, 80 }, { 1.2, 50 }, { 1.5, 0 } },
    START_OWN = 90,             -- the own readiness of the five players the starts are worked out for
    OVER = 2,                   -- a ratio above this reads "over 200%"
}
PR.DUNGEON_MODEL = M

-- The level curve: how much heavier a pull x levels above a player weighs for that player
function PR.DungeonCurve(x)
    if x < 0 then return 1.12 ^ x end
    if x <= 3 then return 1.04 ^ x end
    return 1.04 ^ 3 * 1.35 ^ (x - 3)
end

-- A ratio (pull / capacity) as a score from 0 to 100
function PR.DungeonPullScore(ratio)
    local s = M.SCORE
    if ratio <= s[1][1] then return s[1][2] end
    for i = 2, #s do
        local a, b = s[i - 1], s[i]
        if ratio <= b[1] then return a[2] + (b[2] - a[2]) * (ratio - a[1]) / (b[1] - a[1]) end
    end
    return s[#s][2]
end

-- The ratio of a pull (parts: a list of { level, weight }) to what members can take; members: a list of { level, role }
-- (role as the game says it: "TANK", "HEALER", "DAMAGER", "NONE" or nil). nil without a member of known level.
function PR.DungeonRatio(parts, members)
    local weight = 0
    for _, part in ipairs(parts) do weight = weight + part[2] end
    local strength, tank, healer, any = 0, false, false, false
    for _, m in ipairs(members) do
        if m.level then
            any = true
            local load = 0
            for _, part in ipairs(parts) do load = load + part[2] * PR.DungeonCurve(part[1] - m.level) end
            strength = strength + (M.ROLE_WEIGHT[m.role] or M.ROLE_WEIGHT.DAMAGER) / (load / weight)
        end
        tank = tank or m.role == "TANK"
        healer = healer or m.role == "HEALER"
    end
    if not any then return nil end
    local capacity = M.CAPACITY * strength / M.FULL * (tank and 1 or M.MISSING) * (healer and 1 or M.MISSING)
    return weight / capacity
end

-- The roles missing from a party: tank, healer (two booleans)
function PR.DungeonMissing(members)
    local tank, healer = false, false
    for _, m in ipairs(members) do
        tank = tank or m.role == "TANK"
        healer = healer or m.role == "HEALER"
    end
    return not tank, not healer
end

-- The lowest level where five players of that level (tank, healer, three damage) at START_OWN own readiness score
-- green on both pulls, at most the dungeon's last level with experience
local REFERENCE = { { role = "TANK" }, { role = "HEALER" }, { role = "DAMAGER" }, { role = "DAMAGER" }, { role = "DAMAGER" } }
function PR.DungeonStart(d)
    local green = PR.READINESS_GRADES[1].min
    for level = 1, d.last do
        for _, m in ipairs(REFERENCE) do m.level = level end
        local worst = math.min(PR.DungeonPullScore(PR.DungeonRatio(d.pullParts, REFERENCE)),
                               PR.DungeonPullScore(PR.DungeonRatio(d.bossParts, REFERENCE)))
        if worst * M.START_OWN / 100 >= green then return level end
    end
    return d.last
end

for _, d in ipairs(PR.DUNGEON_RANGES) do d.start = PR.DungeonStart(d) end

-- The party's members as the rating reads them: { guid, level, role, own } in the order given, own the player's own
-- readiness (nil: No AllSet, offline or not known yet)
local kept = {}
local function Members(guids)
    for i = #kept, 1, -1 do kept[i] = nil end
    for i, guid in ipairs(guids) do
        local m = { guid = guid, level = PR.Get(guid, "game.level"), role = PR.Get(guid, "game.role"),
                    own = PR.Readiness(guid) }
        if type(m.level) ~= "number" or PR.Secret(m.level) then m.level = nil end
        if type(m.role) ~= "string" or PR.Secret(m.role) then m.role = nil end
        kept[i] = m
    end
    return kept
end
PR.DungeonMembers = Members

-- The party's rating for one dungeon (d, an entry of PR.DUNGEON_RANGES), for the players guids:
--   { score, grade, phrase, ratio (the hardest pull's), bossRatio, noXp (a list of the players who get no experience
--   there), nobodyXp (true when nobody does), dimmed, own (the lowest own readiness) }; nil when no level is known.
-- members: Members(guids), when the caller already has them.
function PR.DungeonRating(d, guids, list)
    list = list or Members(guids)
    local ratio = PR.DungeonRatio(d.pullParts, list)
    if not ratio then return nil end
    local bossRatio = PR.DungeonRatio(d.bossParts, list)
    local own
    for _, m in ipairs(list) do
        if m.own and (not own or m.own < own) then own = m.own end
    end
    local pull = math.min(PR.DungeonPullScore(ratio), PR.DungeonPullScore(bossRatio))
    local score = math.floor(pull * (own or 100) / 100 + 0.5)
    local noXp, known = {}, true
    for _, m in ipairs(list) do
        if not m.level then known = false
        elseif m.level > d.last then noXp[#noXp + 1] = m.guid end
    end
    local nobodyXp = known and #noXp == #list
    local grade = PR.ReadinessGradeFor(score)
    return { score = score, grade = grade, phrase = PR.ReadinessPhraseFor(score).text, ratio = ratio,
             bossRatio = bossRatio, noXp = noXp, nobodyXp = nobodyXp, dimmed = nobodyXp or grade == "bad", own = own }
end

-- A dungeon's runs and quest count for a faction ("Horde" takes hordeRuns and hordeQuests where a dungeon has them)
function PR.DungeonFacts(d, faction)
    if faction == "Horde" then return d.hordeRuns or d.runs, d.hordeQuests or d.quests end
    return d.runs, d.quests
end

-- The dungeons of a faction ("Alliance", "Horde"; nil: both), in the grid's order: by start, then by last level
function PR.DungeonsFor(faction)
    local out = {}
    for _, d in ipairs(PR.DUNGEON_RANGES) do
        if d.faction == "both" or not faction or d.faction == faction then out[#out + 1] = d end
    end
    table.sort(out, function(a, b)
        if a.start ~= b.start then return a.start < b.start end
        if a.last ~= b.last then return a.last < b.last end
        return a.name < b.name
    end)
    return out
end

-- The grid's column of a start level: the index in PR.DUNGEON_BANDS
function PR.DungeonColumn(start)
    for i, b in ipairs(PR.DUNGEON_BANDS) do
        if start <= b[2] then return i end
    end
    return #PR.DUNGEON_BANDS
end

-- A dungeon's name and its split part: "Scarlet Monastery (Cathedral)" is "Scarlet Monastery", "Cathedral"; a name
-- without one is itself and nil
function PR.DungeonNameParts(name)
    local base, part = name:match("^(.-) %(([^)]+)%)$")
    if base then return base, part end
    return name, nil
end
