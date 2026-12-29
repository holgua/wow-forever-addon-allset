-- Layer: rules
-- AllSet: how ready the party is for each dungeon (20 Dec 2026). A judgement, so it lives with the rules: the dungeon
-- panel (DungeonPanel.lua) only draws what this says.
--
-- The math's spec is the Tome of Formulae, docs/tome/ (chapters 6 to 9; Holger, 25 Dec 2026): every number comes from
-- there (PR.DUNGEON_SPEC, DungeonData.lua), and tests/areas/thunder_dome.py runs the tome's own math against this. A
-- change starts in the tome, never here.
--
-- In short: both sides are counted in one unit, Impact (25 Dec 2026). A dungeon is two fights, its hardest pull and its
-- highest boss, each a list of parts, a Power at a level. An enemy's Impact is Power x what the level is worth, a
-- member's role x Power (PR.Power; Pace changes nothing here) x what theirs is worth, less against enemies far above
-- them. The fight's Impact as a share of the party's gives the score, and the worse fight counts. A dungeon's grade and
-- phrase are readiness's (PR.ReadinessGradeFor, PR.ReadinessPhraseFor). An empty seat gets a stand-in
-- (PR.DungeonStandIns), a player whose Power isn't known (no AllSet, offline) counts as a typical one. A tile is
-- dimmed (nobodyXp) when nobody in the party gets experience from at least half of the dungeon's kills (Holger, 25 Dec
-- 2026: "dim under half"; until then when everyone was above its last level), by the game's two rules: an enemy grey to a
-- player gives them nothing, and one player more than 12 levels above an enemy stops its experience for the whole group
-- (Blizzard, 14 Nov 2026: https://us.forums.blizzard.com/en/wow/t/2416343). Only the real players count for it.
-- Each dungeon's start and last level come from the same math, worked out once at load (one source, no such numbers shipped;
-- PR.DungeonStart, d.start). The side panel's chart (PR.DungeonChart) puts the party and the two fights on one scale, in
-- levels of a standard party (tank, healer, three damage, one level, typical Power): the party's bar is the level of the
-- standard party that does as well as this party on the dungeon's worse fight, each fight's the levels that standard party
-- needs to score green and orange on it.
-- Reads only the cache and static data.
local _, ns = ...
local PR = ns.PR

local S = PR.DUNGEON_SPEC
-- A standard party: the levels a dungeon needs are worked out for five of them
local REFERENCE = { { role = "TANK" }, { role = "HEALER" }, { role = "DAMAGER" }, { role = "DAMAGER" }, { role = "DAMAGER" } }

local M = {
    ROLE_WEIGHT = { TANK = S.roles.Tank, HEALER = S.roles.Healer, DAMAGER = S.roles.Damage },
    MISSING = S.missing,            -- a missing tank, a missing healer: each; fades in with a weak one's Power
    TYPICAL = S.typical.power,      -- the Power of a player who came as most do: stand-ins, players AllSet can't read, the
                                    -- standard party
    SEATS = S.seats,                -- a party of fewer is rated with stand-ins in the empty seats
    SCORE = S.score,                -- pullScore's corners: { ratio, score }, in order
    OVER = 2,                       -- a ratio above this reads "over 200%"
}
PR.DUNGEON_MODEL = M

-- What Power 100 is worth at a level, in Impact, the one unit for players and enemies
local I = S.impact
local function Value(level) return I.unit * I.perLevel ^ (level - I.unitLevel) end
-- The cliff: how much less a player's Impact counts against an enemy that many levels above them (crushing blows, spells
-- that miss); 1 until it starts
local function Steep(above) return above > I.cliffAt and I.cliff ^ (above - I.cliffAt) or 1 end

-- A fight's Impact (parts: a list of { level, Power })
function PR.DungeonImpact(parts)
    local sum = 0
    for _, part in ipairs(parts) do sum = sum + part[2] / 100 * Value(part[1]) end
    return sum
end

-- A ratio (the fight's Impact / the party's) as a score from 0 to 100
function PR.DungeonPullScore(ratio)
    local s = M.SCORE
    if ratio <= s[1][1] then return s[1][2] end
    for i = 2, #s do
        local a, b = s[i - 1], s[i]
        if ratio <= b[1] then return a[2] + (b[2] - a[2]) * (ratio - a[1]) / (b[1] - a[1]) end
    end
    return s[#s][2]
end

-- The ratio up to which a fight still gives this score
local function RatioFor(score)
    local s = M.SCORE
    for i = 2, #s do
        local a, b = s[i - 1], s[i]
        if score >= b[2] then return a[1] + (b[1] - a[1]) * (a[2] - score) / (a[2] - b[2]) end
    end
    return s[#s][1]
end
M.REF_RATIO = { green = RatioFor(PR.READINESS_GRADES[1].min), warn = RatioFor(PR.READINESS_GRADES[2].min) }

-- The ratio of a fight's Impact (parts: a list of { level, Power }) to the party's; members: a list of { level, role,
-- power } (role as the game says it: "TANK", "HEALER", "DAMAGER", "NONE" or nil; power nil: typical). nil without a
-- member of known level; endless when they have no Power at all.
function PR.DungeonRatio(parts, members)
    local fight = PR.DungeonImpact(parts)
    local party, tank, healer, any = 0, 0, 0, false
    for _, m in ipairs(members) do
        local power = (m.power or M.TYPICAL) / 100
        if m.level then
            any = true
            local steep = 0                   -- the fight's Impact as it weighs on this member
            for _, part in ipairs(parts) do steep = steep + part[2] / 100 * Value(part[1]) * Steep(part[1] - m.level) end
            party = party + (M.ROLE_WEIGHT[m.role] or M.ROLE_WEIGHT.DAMAGER) * power * Value(m.level) * fight / steep
        end
        if m.role == "TANK" then tank = math.max(tank, power)
        elseif m.role == "HEALER" then healer = math.max(healer, power) end
    end
    if not any then return nil end
    local fade = 1 - M.MISSING
    party = party * (M.MISSING + fade * tank) * (M.MISSING + fade * healer)
    return party > 0 and fight / party or math.huge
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

-- The share of a dungeon's kills (d.kills, by the enemies' levels; none listed: every one) that give experience to the
-- player they give the most, 0 to 1. That is always the lowest one: what is grey to them is grey to everyone. Nobody has
-- any at the highest level. With a level not known only the players above the enemies count: one alone can stop it
local X = S.experience
local function PayingShare(d, members)
    if not d.kills then return 1 end
    local lowest, highest, known = math.huge, 0, true
    for _, m in ipairs(members) do
        if m.level then lowest, highest = math.min(lowest, m.level), math.max(highest, m.level) else known = false end
    end
    if known and lowest >= X.maxLevel then return 0 end
    local gray = known and PR.GrayTo(lowest) or 0
    local sum, pays = 0, 0
    for _, k in ipairs(d.kills) do
        sum = sum + k[2]
        if k[1] >= highest - X.above and k[1] > gray then
            pays = pays + k[2]
        end
    end
    return pays / sum
end

-- The same share for five players of one level
local equals = { {} }
function PR.DungeonPays(d, level)
    equals[1].level = level
    return PayingShare(d, equals)
end

-- A dungeon's last level: the highest at which enough of its kills still give five players of that level experience
-- (Holger, 25 Dec 2026; typed until then)
function PR.DungeonLast(d)
    for level = X.maxLevel, 2, -1 do
        if PR.DungeonPays(d, level) >= X.worth - 1e-9 then return level end
    end
    return 1
end

-- The standard party's ratio on a fight at that level; it only falls as the level rises
local function RefRatio(parts, level)
    for _, m in ipairs(REFERENCE) do m.level = level end
    return PR.DungeonRatio(parts, REFERENCE)
end

-- The lowest level where five players of that level (tank, healer, three damage) with typical Power score
-- green on both pulls, at most the dungeon's last level. Every level above it is green too, so half of the levels left
-- goes with each try
function PR.DungeonStart(d)
    local function Green(parts, level)
        return PR.DungeonPullScore(RefRatio(parts, level)) >= PR.READINESS_GRADES[1].min
    end
    local low, high = 1, d.last
    while low < high do
        local level = math.floor((low + high) / 2)
        if Green(d.pullParts, level) and Green(d.bossParts, level) then high = level else low = level + 1 end
    end
    return low
end

for _, d in ipairs(PR.DUNGEON_RANGES) do
    d.last = PR.DungeonLast(d)
    d.start = PR.DungeonStart(d)
end

-- The party's members as the rating reads them: { guid, level, role, power } in the order given, power the player's
-- Power (nil: No AllSet, offline or not known yet)
local kept = {}
local function Members(guids)
    for i = #kept, 1, -1 do kept[i] = nil end
    for i, guid in ipairs(guids) do
        local m = { guid = guid, level = PR.Number(PR.Get(guid, "game.level")), role = PR.Get(guid, "game.role"),
                    power = PR.Power(guid) }
        if type(m.role) ~= "string" or PR.Secret(m.role) then m.role = nil end
        kept[i] = m
    end
    return kept
end
PR.DungeonMembers = Members

-- The stand-ins for a party of fewer than five (members: Members(guids)): { level, role, stand = true } for each empty
-- seat, at the party's average known level rounded down, a missing tank first, then a missing healer, then damage;
-- none for a party of five or without a level known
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
-- xpShare (PayingShare), nobodyXp (true when that is too little to come for) }; nil when no level is known. The fights are
-- rated with the stand-ins of a party under five; xpShare and nobodyXp read only the real players.
-- members: Members(guids), when the caller already has them.
function PR.DungeonRating(d, guids, list)
    list = list or Members(guids)
    local party = Seated(list)
    local ratio = PR.DungeonRatio(d.pullParts, party)
    if not ratio then return nil end
    local bossRatio = PR.DungeonRatio(d.bossParts, party)
    local score = Score(ratio, bossRatio)
    local xpShare = PayingShare(d, list)
    local grade = PR.ReadinessGradeFor(score)
    return { score = score, grade = grade, phrase = PR.ReadinessPhraseFor(score).text, ratio = ratio,
             bossRatio = bossRatio, worse = ratio >= bossRatio and "pull" or "boss", xpShare = xpShare,
             nobodyXp = xpShare < X.share }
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
--     needs; grade: "good" when the party's level reaches green, "warn" orange, else "bad" }); one and the same table when
--     both are the same enemy }; nil when no level is known
function PR.DungeonChart(d, guids, members)
    local party = Seated(members or Members(guids))
    local level, grade = PartyLevel(d, party)
    if not level then return nil end
    local out = { party = level, partyGrade = grade, pull = Need(d.pullParts) }
    out.boss = d.pull == d.boss and out.pull or Need(d.bossParts)
    for _, fight in ipairs({ out.pull, out.boss }) do
        fight.grade = FightGrade(level, fight)
    end
    return out
end
-- The levels a boss (b, an entry of PR.DungeonDetails) needs, in the chart's levels: { green, warn, atLeast (true: its adds
-- aren't known, so it may need more) }; the same number wherever the boss stands, the chart's too; nil without a level
local function BossNeed(b)
    if not b.parts then return nil end
    local out = Need(b.parts)
    out.atLeast = b.adds == nil
    return out
end
-- Any boss of the dungeon for the players guids (the boss window, Holger, 23 Dec 2026): BossNeed's, with party (the party's
-- level, the chart's; nil when no level is known) and grade (the party's on this boss); nil without a level
function PR.DungeonBossFight(d, b, guids, members)
    local out = BossNeed(b)
    if not out then return nil end
    out.party = PartyLevel(d, Seated(members or Members(guids)))
    out.grade = out.party and FightGrade(out.party, out) or nil
    return out
end
-- The places of a dungeon's bosses (PR.DungeonDetails) in the order the side panel lists them (Holger, 23 Dec 2026: "needs be
-- sorted by difficulty to kill"): the level each needs, the highest first (Power and helpers count, so a strong
-- boss of a lower level comes before a weak one of a higher level), then by level, a boss with no level last,
-- the rest as the dungeon's file has them. The same for every party, so made once per dungeon shown
local orderOf, order
function PR.DungeonBossOrder(d)
    local bosses = (PR.DungeonDetails(d.name) or { bosses = {} }).bosses
    if orderOf ~= bosses then
        local key = {}
        order = {}
        for i, b in ipairs(bosses) do
            local need = BossNeed(b)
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
    return base or name, part
end
