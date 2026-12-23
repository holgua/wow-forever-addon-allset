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
--   strength   = the member's role weight * their Power / 100 / (load / the pull's whole weight): tank 2, damage 1,
--                healer 0.75 (no role: damage)
--   capacity   = 5.3 * the sum of the strengths / 5.75, times 0.7 for a missing tank and 0.7 for a missing healer; a
--                weak one is in between: 0.7 + 0.3 * the best tank's (healer's) Power / 100
--   ratio      = the pull's whole weight / capacity
--   pullScore  = 100 up to 60%, 80 at 100%, 50 at 120%, 0 at 150%, in straight lines between
-- score = the worse pullScore, rounded. A dungeon reads each player's Power alone (Holger, 21 Dec 2026; PR.Power,
-- Readiness.lua): how strong they are in a fight, so the whole party suffers from a weak tank or healer. Pace, what
-- makes the party wait, changes nothing here, and there is no cap by the lowest player any more. A player whose Power
-- isn't known (no AllSet, offline) counts as a typical one, 88. A dungeon's
-- grade and phrase are readiness's (PR.ReadinessGradeFor, PR.ReadinessPhraseFor). Nobody
-- in the party gets experience above the dungeon's last level (every level known): nobodyXp, a tile then dimmed.
-- Each dungeon's start comes from the same model, worked out once at load (Holger, 20 Dec 2026: one source for the
-- math, no start numbers shipped): the lowest level where five players of that level (tank, healer, three damage) with
-- typical Power score green on both pulls, at most the last level with experience (PR.DungeonStart; d.start).
-- A party of fewer than five is rated as five (Holger, 20 Dec 2026, title-tabs/decisions.md in the project files): each
-- empty seat gets a stand-in at the party's average level (rounded down) with typical Power, a missing tank first, then
-- a missing healer, then damage (PR.DungeonStandIns). Only the real players count for nobodyXp. The
-- tile hover's chart (PR.DungeonChart) puts the party and the two fights on one
-- scale, in levels of a standard party (tank, healer, three damage, one level): the party's bar is the level of the
-- standard party that does as well as this party on the dungeon's worse fight, each fight's the levels that standard
-- party needs to score green (ratio 100%) and orange (120%) on it.
-- Reads only the cache and static data.
local _, ns = ...
local PR = ns.PR

local M = {
    ROLE_WEIGHT = { TANK = 2, DAMAGER = 1, HEALER = 0.75 },
    CAPACITY = 5.3,             -- what a party of five at the pull's own level, tank and healer, can take
    FULL = 5.75,                -- that party's strength: 2 + 0.75 + 3 * 1
    MISSING = 0.7,              -- a missing tank, a missing healer: each; fades in with a weak one's Power
    TYPICAL = 88,               -- the Power of a player who came as most do: stand-ins, players AllSet can't read, the
                                -- party the starts are worked out for
    -- pullScore's corners: (ratio, score), in order
    SCORE = { { 0.6, 100 }, { 1.0, 80 }, { 1.2, 50 }, { 1.5, 0 } },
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

-- The ratio of a pull (parts: a list of { level, weight }) to what members can take; members: a list of { level, role,
-- power } (role as the game says it: "TANK", "HEALER", "DAMAGER", "NONE" or nil; power nil: typical). nil without a
-- member of known level; endless when they have no Power at all.
function PR.DungeonRatio(parts, members)
    local weight = 0
    for _, part in ipairs(parts) do weight = weight + part[2] end
    local strength, tank, healer, any = 0, 0, 0, false
    for _, m in ipairs(members) do
        local power = (m.power or M.TYPICAL) / 100
        if m.level then
            any = true
            local load = 0
            for _, part in ipairs(parts) do load = load + part[2] * PR.DungeonCurve(part[1] - m.level) end
            strength = strength + (M.ROLE_WEIGHT[m.role] or M.ROLE_WEIGHT.DAMAGER) * power / (load / weight)
        end
        if m.role == "TANK" then tank = math.max(tank, power)
        elseif m.role == "HEALER" then healer = math.max(healer, power) end
    end
    if not any then return nil end
    local fade = 1 - M.MISSING
    local capacity = M.CAPACITY * strength / M.FULL * (M.MISSING + fade * tank) * (M.MISSING + fade * healer)
    return capacity > 0 and weight / capacity or math.huge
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

-- The lowest level where five players of that level (tank, healer, three damage) with typical Power score
-- green on both pulls, at most the dungeon's last level with experience
local REFERENCE = { { role = "TANK" }, { role = "HEALER" }, { role = "DAMAGER" }, { role = "DAMAGER" }, { role = "DAMAGER" } }
function PR.DungeonStart(d)
    local green = PR.READINESS_GRADES[1].min
    for level = 1, d.last do
        for _, m in ipairs(REFERENCE) do m.level = level end
        local worst = math.min(PR.DungeonPullScore(PR.DungeonRatio(d.pullParts, REFERENCE)),
                               PR.DungeonPullScore(PR.DungeonRatio(d.bossParts, REFERENCE)))
        if worst >= green then return level end
    end
    return d.last
end

for _, d in ipairs(PR.DUNGEON_RANGES) do d.start = PR.DungeonStart(d) end

-- The party's members as the rating reads them: { guid, level, role, power } in the order given, power the player's
-- Power (nil: No AllSet, offline or not known yet)
local kept = {}
local function Members(guids)
    for i = #kept, 1, -1 do kept[i] = nil end
    for i, guid in ipairs(guids) do
        local m = { guid = guid, level = PR.Get(guid, "game.level"), role = PR.Get(guid, "game.role"),
                    power = PR.Power(guid) }
        if type(m.level) ~= "number" or PR.Secret(m.level) then m.level = nil end
        if type(m.role) ~= "string" or PR.Secret(m.role) then m.role = nil end
        kept[i] = m
    end
    return kept
end
PR.DungeonMembers = Members

-- The stand-ins for a party of fewer than five (members: Members(guids)): { level, role, stand = true } for each empty
-- seat, at the party's average known level rounded down, a missing tank first, then a missing healer, then damage;
-- none for a party of five or without a level known
M.SEATS = 5
function PR.DungeonStandIns(members)
    local out = {}
    local n = M.SEATS - #members
    if n <= 0 then return out end
    local sum, known = 0, 0
    for _, m in ipairs(members) do
        if m.level then sum, known = sum + m.level, known + 1 end
    end
    if known == 0 then return out end
    local level = math.floor(sum / known)
    local noTank, noHealer = PR.DungeonMissing(members)
    for _ = 1, n do
        local role = "DAMAGER"
        if noTank then role, noTank = "TANK", false
        elseif noHealer then role, noHealer = "HEALER", false end
        out[#out + 1] = { level = level, role = role, stand = true }
    end
    return out
end

-- The party as the fights see it: the members and their stand-ins (a list of its own, the members' entries in it)
local seated = {}
local function Seated(members)
    for i = #seated, 1, -1 do seated[i] = nil end
    for i, m in ipairs(members) do seated[i] = m end
    for _, s in ipairs(PR.DungeonStandIns(members)) do seated[#seated + 1] = s end
    return seated
end

-- The score of a dungeon from its two ratios: the worse fight's, rounded
local function Score(ratio, bossRatio)
    return math.floor(math.min(PR.DungeonPullScore(ratio), PR.DungeonPullScore(bossRatio)) + 0.5)
end

-- The party's rating for one dungeon (d, an entry of PR.DUNGEON_RANGES), for the players guids:
--   { score, grade, phrase, ratio (the hardest pull's), bossRatio, worse ("pull" or "boss": the fight that counts),
-- noXp (a list of the players who get no experience there), nobodyXp (true when nobody does) }; nil when no
-- level is known. The fights are rated with the stand-ins of a party under five; noXp and nobodyXp read only the real
-- players.
-- members: Members(guids), when the caller already has them.
function PR.DungeonRating(d, guids, list)
    list = list or Members(guids)
    local party = Seated(list)
    local ratio = PR.DungeonRatio(d.pullParts, party)
    if not ratio then return nil end
    local bossRatio = PR.DungeonRatio(d.bossParts, party)
    local score = Score(ratio, bossRatio)
    local noXp, known = {}, true
    for _, m in ipairs(list) do
        if not m.level then known = false
        elseif m.level > d.last then noXp[#noXp + 1] = m.guid end
    end
    local nobodyXp = known and #noXp == #list
    local grade = PR.ReadinessGradeFor(score)
    return { score = score, grade = grade, phrase = PR.ReadinessPhraseFor(score).text, ratio = ratio,
             bossRatio = bossRatio, worse = ratio >= bossRatio and "pull" or "boss", noXp = noXp, nobodyXp = nobodyXp }
end

-- How many of the dungeons (a list of PR.DUNGEON_RANGES entries) the party is ready for: green or orange (Holger, 22 Dec
-- 2026: orange reads "Acceptably ready"), and somebody gets experience there; and how many there are
function PR.DungeonReadyCount(dungeons, guids, members)
    members = members or Members(guids)
    local n = 0
    for _, d in ipairs(dungeons) do
        local r = PR.DungeonRating(d, guids, members)
        if r and r.grade ~= "bad" and not r.nobodyXp then n = n + 1 end
    end
    return n, #dungeons
end

-- The lowest level (to a hundredth, between 1 and M.TOP) where test(level) holds for a standard party, test rising
-- with the level; M.TOP when it never does
M.TOP = 90
M.REF_RATIO = { green = 1.0, warn = 1.2 }    -- the ratios of the score's green (80) and orange (50) edges
local function LevelWhere(test)
    local lo, hi = 1, M.TOP
    if not test(hi) then return hi end
    if test(lo) then return lo end
    while hi - lo > 0.01 do
        local mid = (lo + hi) / 2
        if test(mid) then hi = mid else lo = mid end
    end
    return hi
end
local function RefRatio(parts, level)
    for _, m in ipairs(REFERENCE) do m.level = level end
    return PR.DungeonRatio(parts, REFERENCE)
end
-- The fight's levels: the standard party's level to score green on it and orange
local function Need(parts)
    return { green = LevelWhere(function(l) return RefRatio(parts, l) <= M.REF_RATIO.green end),
             warn = LevelWhere(function(l) return RefRatio(parts, l) <= M.REF_RATIO.warn end) }
end
-- The level of the standard party that does as well as party (members and stand-ins) on the dungeon's worse fight, and
-- party's grade there (the tile's); nil when no level is known
local function PartyLevel(d, party)
    local a, b = PR.DungeonRatio(d.pullParts, party), PR.DungeonRatio(d.bossParts, party)
    if not (a and b) then return nil end
    local parts, worse = d.pullParts, a
    if b > a then parts, worse = d.bossParts, b end
    return LevelWhere(function(l) return RefRatio(parts, l) <= worse + 1e-9 end), PR.ReadinessGradeFor(Score(a, b))
end
-- How a party at that level does on a fight (green, warn: the levels it needs)
local function FightGrade(level, fight)
    return level >= fight.green - 1e-6 and "good" or level >= fight.warn - 1e-6 and "warn" or "bad"
end
-- The tile hover's chart, for the players guids (members: Members(guids)), in levels of a standard party:
--   { party, partyGrade (its level and its grade on the worse fight), pull, boss (each { green, warn: the levels it
--     needs; grade: "good" when the party's level reaches green, "warn" orange, else "bad" }), one (the harder of
--     the two when both are the same enemy, else nil) }; nil when no level is known
function PR.DungeonChart(d, guids, members)
    local party = Seated(members or Members(guids))
    local level, grade = PartyLevel(d, party)
    if not level then return nil end
    local out = { party = level, partyGrade = grade, pull = Need(d.pullParts), boss = Need(d.bossParts) }
    for _, fight in ipairs({ out.pull, out.boss }) do
        fight.grade = FightGrade(level, fight)
    end
    if d.pull == d.boss then out.one = out.pull.green >= out.boss.green and out.pull or out.boss end
    return out
end
-- The levels any boss of the dungeon (b, an entry of PR.DungeonDetails) needs, in the chart's levels: { green, warn, atLeast
-- (true: its adds aren't known, so it may need more) }; a fight of the chart has the chart's numbers, any other boss its level
-- and its adds, weighed as the highest boss; nil without a level
local function BossNeed(d, b)
    local level = tonumber(tostring(b.level or ""):match("(%d+)$"))
    if not level then return nil end
    local W = PR.DUNGEON_WEIGHTS
    local out
    if b.name == d.boss then out = Need(d.bossParts) end
    if b.name == d.pull then
        local pull = Need(d.pullParts)
        if not out or pull.green >= out.green then out = pull end
    end
    if not out then
        local parts = { { level, W.boss } }
        if (b.adds or 0) > 0 then parts[2] = { level, W.add * b.adds } end
        out = Need(parts)
    end
    out.atLeast = b.adds == nil
    return out
end
-- Any boss of the dungeon for the players guids (the boss window, Holger, 23 Dec 2026): BossNeed's, with party (the party's
-- level, the chart's; nil when no level is known) and grade (the party's on this boss); nil without a level
function PR.DungeonBossFight(d, b, guids, members)
    local out = BossNeed(d, b)
    if not out then return nil end
    out.party = PartyLevel(d, Seated(members or Members(guids)))
    out.grade = out.party and FightGrade(out.party, out) or nil
    return out
end
-- The places of a dungeon's bosses (PR.DungeonDetails) in the order the side panel lists them (Holger, 23 Dec 2026: "needs be
-- sorted by difficulty to kill"): the level each needs, the highest first (a pull's adds and the weights count, so a boss
-- of a lower level with many adds comes before one of a higher level with none), then by level, a boss with no level last,
-- the rest as the dungeon's file has them. The same for every party, so made once per dungeon shown
local orderOf, order
function PR.DungeonBossOrder(d)
    local bosses = (PR.DungeonDetails(d.name) or { bosses = {} }).bosses
    if orderOf ~= bosses then
        local key = {}
        order = {}
        for i, b in ipairs(bosses) do
            local need = BossNeed(d, b)
            key[i] = { need and need.green or -1, tonumber(tostring(b.level or ""):match("(%d+)$")) or -1 }
            order[i] = i
        end
        table.sort(order, function(x, y)
            local a, b = key[x], key[y]
            if a[1] ~= b[1] then return a[1] > b[1] end
            if a[2] ~= b[2] then return a[2] > b[2] end
            return x < y
        end)
        orderOf = bosses
    end
    return order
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
