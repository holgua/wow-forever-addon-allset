-- Layer: game
-- AllSet: the class trainer, read on this client and decoded on every other: each visit saved, and the trainer
-- and spells rows (spells this player has the level for and hasn't learned). Schema: Items.lua.
local _, ns = ...
local PR = ns.PR

-- The class trainer (Holger, 4 Dec 2026): when this player last opened a class trainer of their class, and the trainer
-- spells they have the level for and haven't learned. Only the game's own data, no spell table shipped with AllSet
-- (Holger: "no problems with updates then"): at every visit AllSet saves the level and the trainer's list, every spell
-- it shows (also the ones for later levels) with the level it needs and its cost, in the saved trainer setting by
-- GUID (Settings.lua). Between visits it compares that list with the level and the spellbook. Not seen at a class trainer yet: unknown.
-- The trainer itself leaves out quest spells and the other faction's; a spell that needs a spell this player doesn't
-- have and the trainer doesn't teach (the first rank of a talent this player hasn't taken) is left out here.
function PR.RankNumber(text) return tonumber(type(text) == "string" and text:match("(%d+)") or "") or 0 end

-- The spellbook: { [name] = highest rank learned (0 for a spell without ranks) }, or nil when the game has no API for
-- it. A future spell (shown in the spellbook, not learned) isn't in it. Read at most once per frame.
local bookAt, book
local function Spellbook()
    local now = GetTime()
    if bookAt == now and book then return book end
    local sb, bank = C_SpellBook, Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
    local future = Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.FutureSpell
    if not (sb and sb.GetNumSpellBookSkillLines and sb.GetSpellBookSkillLineInfo and sb.GetSpellBookItemName) then
        return nil
    end
    local ranks = {}
    for line = 1, sb.GetNumSpellBookSkillLines() or 0 do
        local info = sb.GetSpellBookSkillLineInfo(line)
        local first = info and info.itemIndexOffset
        for slot = (first or 0) + 1, (first or 0) + (info and info.numSpellBookItems or 0) do
            local kind = sb.GetSpellBookItemType and sb.GetSpellBookItemType(slot, bank)
            local name, sub = sb.GetSpellBookItemName(slot, bank)
            if type(name) == "string" and not PR.Secret(name) and (future == nil or kind ~= future) then
                local rank = PR.RankNumber(sub)
                if not ranks[name] or rank > ranks[name] then ranks[name] = rank end
            end
        end
    end
    bookAt, book = now, ranks
    return ranks
end
-- Whether the spellbook has this spell at this rank or a higher one (a Paladin's aura keeps only its newest rank). A
-- higher rank the trainer gave no rank for (MarkHigher, below) is never learned by the spellbook's word: only the next
-- visit, whose list leaves it out once learned, says so. higher: it is one.
local function Learned(ranks, spell, higher)
    if higher then return false end
    local have = ranks[spell.name]
    return have ~= nil and have >= PR.RankNumber(spell.rank)
end
-- Forever's trainer gives some spells' higher ranks without a requirement of the rank below, so without a rank (Holger's
-- level 22 Paladin's saved visit, 7 Dec 2026: Exorcism at 20, 36 and 44, Seal of Fury at 10, 26, 34, 42 and 50, Turn
-- Undead at 24, 38 and 52, each ""). The spellbook names them alike, so once the first rank was learned every later one
-- counted as learned too, and never came in as new. Such a spell is a higher rank when the same list has the name
-- without a rank at a lower level, or, read at the trainer, when the spellbook already has it (Forever's trainer lists no
-- learned spells, and the game's own "used" ones are left out before). list: { { name, rank, level } }; marks[spell] =
-- true for each higher rank.
local function MarkHigher(list, ranks, marks)
    local lowest = {}
    for _, s in ipairs(list) do
        if s.rank == "" then
            if not lowest[s.name] or (s.level or 0) < lowest[s.name] then lowest[s.name] = s.level or 0 end
        end
    end
    for _, s in ipairs(list) do
        if s.rank == "" and ((s.level or 0) > lowest[s.name] or (ranks and ranks[s.name] ~= nil)) then
            marks[s] = true
        end
    end
    return marks
end

-- The trainer window that is open, read as this player's class trainer: { level, spells = { { name, rank, level,
-- cost } } } with every spell it shows that this player hasn't learned, or nil for any other trainer (a profession,
-- a weapon master, a pet trainer: none of its spells is in the spellbook). Every filter is turned on and every header
-- opened for the read, then put back as they were.
local TRAINER_FILTERS = { "available", "unavailable", "used" }
-- Forever's trainer gives each spell's name and type, not its rank (GetTrainerServiceInfo: name, type, icon, as on
-- the modern client; Holger's level 22 Paladin, 4 Dec 2026: read in Classic's order, every rank was "available", so
-- Seal of the Crusader 2 and Devotion Aura 3 counted as learned). The rank comes from the spell's requirement of its
-- own lower rank: needs "Seal of the Crusader (Rank 1)", so it is Rank 2, in the client's own word. A spell without
-- one is a first rank or has no ranks: "", which counts as learned once the spell is in the spellbook at all.
local function SpellRank(name, reqs)
    for _, q in ipairs(reqs) do
        local n = PR.RankNumber(q.rank)
        if q.base == name and n > 0 then return (q.rank:gsub("%d+", tostring(n + 1), 1)) end
    end
    return ""
end
-- Turns one trainer filter on or off. The game's own argument is 1/0 on older clients and true/false on newer ones, so
-- the number is tried first, then the boolean; a refusal never reaches the player as an error.
function PR.SetTrainerFilter(t, on)
    if not SetTrainerServiceTypeFilter then return false end
    if pcall(SetTrainerServiceTypeFilter, t, on and 1 or 0) then return true end
    return (pcall(SetTrainerServiceTypeFilter, t, on and true or false))
end

-- The spell a trainer service teaches, by its ID (8 Dec 2026, Holger's English client showed a German player's spells in
-- German: the row carried their names). The trainer API gives no ID; the game's tooltip data for the service does
-- (C_TooltipInfo.GetTrainerService, its id). nil when the game doesn't say.
local function ServiceSpellID(i)
    local get = C_TooltipInfo and C_TooltipInfo.GetTrainerService
    local ok, data = false, nil
    if get then ok, data = pcall(get, i) end
    local id = ok and type(data) == "table" and data.id or nil
    if type(id) == "number" and not PR.Secret(id) and id > 0 and id == math.floor(id) then return id end
    return nil
end

-- Every spell the open trainer shows that this player hasn't learned, and whether any of its spells is in the
-- spellbook (a class trainer of this player's class). Run with every filter on and every header open.
local function ReadServices(ranks)
    local services, taught, ours = {}, {}, false
    for i = 1, GetNumTrainerServices() or 0 do
        local name, kind = GetTrainerServiceInfo(i)
        if type(name) == "string" and kind ~= "header" then
            local reqs = {}
            local numReqs = GetTrainerServiceAbilityReq and GetTrainerServiceNumAbilityReq
            for r = 1, numReqs and numReqs(i) or 0 do
                local ability, has = GetTrainerServiceAbilityReq(i, r)
                if type(ability) == "string" and ability ~= "" then
                    local base, req = ability:match("^(.-)%s*%((.-)%)$")
                    reqs[#reqs + 1] = { base = base or ability, rank = req or "", has = has }
                end
            end
            local rank = SpellRank(name, reqs)
            if ranks[name] then ours = true end
            taught[name .. "|" .. PR.RankNumber(rank)] = true
            local level = GetTrainerServiceLevelReq and tonumber(GetTrainerServiceLevelReq(i)) or 0
            services[#services + 1] = { i, name, rank, kind, reqs, name = name, rank = rank, level = level,
                                        id = ServiceSpellID(i) }
        end
    end
    local higher = MarkHigher(services, ranks, {})
    local spells = {}
    for _, s in ipairs(services) do
        local i, name, rank, kind = s[1], s[2], s[3], s[4]
        local blocked = false            -- needs a spell this player lacks and this trainer doesn't teach
        for _, q in ipairs(s[5]) do
            if not q.has then
                local base, req = q.base, q.rank
                -- The game's own trainer window doesn't trust hasReq alone either ("hasReq or used"), and Forever's
                -- trainer lists no learned spells: a spell in the spellbook, at any rank, isn't one this player lacks
                -- (Seal of the Crusader 2 and Devotion Aura 3 were left out for a level 22 Paladin, 4 Dec 2026)
                if not (taught[base .. "|" .. PR.RankNumber(req)] or ranks[base]) then blocked = true end
            end
        end
        local spell = { name = name, rank = rank, higher = higher[s], id = s.id }
        if kind ~= "used" and not blocked and not Learned(ranks, spell, spell.higher) then
            spell.level = s.level
            spell.cost = GetTrainerServiceCost and tonumber((GetTrainerServiceCost(i))) or 0
            spell.icon = GetTrainerServiceIcon and tonumber((GetTrainerServiceIcon(i))) or nil     -- a file ID
            spells[#spells + 1] = spell
        end
    end
    return spells, ours
end

-- How long after turning a filter on or opening a header AllSet waits before it reads the list (Holger's level 8 Druid,
-- 7 Dec 2026): read in the same frame, Forever's list already had the spells the filter adds, but most of their
-- requirements were missing or another spell's, so their ranks came back empty and some were left out as blocked (119
-- spells, most higher ranks without a rank; 132, each with its rank, with "Unavailable" ticked by the player). The
-- filters show for that long, then go back.
PR.TRAINER_READ_DELAY = 0.5

-- Turns every filter on and opens every header, as the player had them before in the returned state
local function OpenList()
    local state = { filters = {}, closed = {}, changed = false }
    if GetTrainerServiceTypeFilter and SetTrainerServiceTypeFilter then
        for _, t in ipairs(TRAINER_FILTERS) do
            state.filters[t] = GetTrainerServiceTypeFilter(t) and true or false
            if not state.filters[t] then
                PR.SetTrainerFilter(t, true)
                state.changed = true
            end
        end
    end
    for i = 1, GetNumTrainerServices() or 0 do
        local name, kind, _, expanded = GetTrainerServiceInfo(i)
        if kind == "header" and not expanded and name then state.closed[name] = true end
    end
    if next(state.closed) and ExpandTrainerSkillLine then
        pcall(ExpandTrainerSkillLine, 0)
        state.changed = true
    end
    return state
end
-- Puts the filters and headers back as the player had them
local function CloseList(state)
    if next(state.closed) and CollapseTrainerSkillLine then
        pcall(function()
            for i = GetNumTrainerServices() or 0, 1, -1 do
                local name, kind = GetTrainerServiceInfo(i)
                if kind == "header" and state.closed[name] then CollapseTrainerSkillLine(i) end
            end
        end)
    end
    for t, on in pairs(state.filters) do if not on then PR.SetTrainerFilter(t, false) end end
end

-- Reads the open trainer as this player's class trainer (see ReadServices) and calls done(visit) with { level, spells },
-- or done(nil) for any other trainer or a read that failed. Right away when every filter is on and every header open,
-- else PR.TRAINER_READ_DELAY later (above); the read runs protected and the filters and headers always go back.
function PR.ReadClassTrainer(done)
    if not (GetNumTrainerServices and GetTrainerServiceInfo) then return done(nil) end
    if IsTradeskillTrainer and IsTradeskillTrainer() then return done(nil) end
    if not Spellbook() then return done(nil) end
    local state = OpenList()
    local function Read()
        local ranks = Spellbook()
        local ok, spells, ours = false, nil, false
        if ranks then ok, spells, ours = pcall(ReadServices, ranks) end
        CloseList(state)
        local level = PR.GameAPI.UnitLevel("player")
        if not (ok and ours) or type(level) ~= "number" or PR.Secret(level) then return done(nil) end
        return done({ level = level, spells = spells })
    end
    if not state.changed then return Read() end
    if not PR.Later("trainerRead", PR.TRAINER_READ_DELAY, Read) then CloseList(state); return done(nil) end
end

-- The class trainer window opened: keep what it shows for this character. Calls done(true) when it was a class trainer
-- and the visit was saved, done(false) otherwise.
function PR.SaveClassTrainer(done)
    PR.ReadClassTrainer(function(visit)
        if not (visit and PR.myGUID and time) then return done(false) end
        visit.at = time()                  -- a visit not renewed in PR.TRAINER_KEEP_DAYS is dropped (Settings.lua)
        local all = {}
        for guid, v in pairs(PR.Setting("trainer") or {}) do all[guid] = v end
        all[PR.myGUID] = visit
        return done(PR.SetSetting("trainer", all))
    end)
end

-- The spells this player has the level for and hasn't learned, from the last visit's list, by level then name; and
-- the visit. nil, why when it is unknown.
local function Unlearned()
    local trainer = PR.Setting("trainer")
    local visit = trainer and PR.myGUID and trainer[PR.myGUID]
    if not visit then return nil, "x" end
    local ranks = Spellbook()
    if not ranks then return nil, "unknown-api" end
    local level = PR.GameAPI.UnitLevel("player")
    if PR.Secret(level) then return nil, "unknown-secret" end
    local out = {}
    -- A higher rank without a rank counts as not learned only above the visit's level: one at or below it may have been
    -- bought at that visit, after AllSet read the list, and the spellbook can't tell (it errs toward learned there; a
    -- new rank since the visit is never missed). A visit saved before 202-alpha has no marks: worked out from the list.
    local higher = MarkHigher(visit.spells or {}, nil, {})
    for _, s in ipairs(visit.spells or {}) do
        local above = (s.level or 0) > (visit.level or 0)
        if (s.level or 0) <= (tonumber(level) or 0) and not Learned(ranks, s, above and (s.higher or higher[s]))
        then
            out[#out + 1] = s
        end
    end
    table.sort(out, function(a, b)
        if a.level ~= b.level then return a.level < b.level end
        return a.name .. a.rank < b.name .. b.rank
    end)
    return out, visit
end

-- "<available>_<visit level>_<lowest level of a spell that came in after the visit, or ->_<how many came in after it>":
-- "5_16_18_2", "2_24_-_0"; "x" before this character's first class trainer visit AllSet saw (not unknown: the game
-- wasn't asked yet). The count since 6 Dec 2026, for "7, 2 new" in the details panel; a value without it still decodes.
local function ReadTrainer()
    local list, visit = Unlearned()
    if not list then return visit end
    local new, newCount = nil, 0
    for _, s in ipairs(list) do
        if s.level > visit.level then
            newCount = newCount + 1
            if not new or s.level < new then new = s.level end
        end
    end
    return ("%d_%d_%s_%d"):format(#list, visit.level, new or "-", newCount)
end
-- { known = false, seen = false } before a visit AllSet saw, { known = false } when the game didn't say, or
-- { known = true, count, visit, new (nil when no spell came in after the visit), newCount (how many did; nil from an
-- AllSet that didn't send it) }
local function DecodeTrainer(value)
    if value == "x" then return { known = false, seen = false } end
    local count, visit, new, rest = (value or ""):match("^(%d+)_(%d+)_([%d%-]+)(.*)$")
    if not count then return { known = false } end
    local newCount = rest:match("^_(%d+)$")
    if rest ~= "" and not newCount then return { known = false } end
    return { known = true, count = tonumber(count), visit = tonumber(visit), new = tonumber(new),
             newCount = tonumber(newCount) }
end

-- The spells row (key d, 8 Dec 2026; key x carried each spell's name and rank in the owner's language, so a leader on
-- an English client read a German player's spells in German): each spell of the trainer row, by level, as
-- "<level>:<cost in copper>:<rank number>:<spell ID>", comma-separated: "18:1800:4:116,24:5000:5:145". Every client
-- names the spell, its rank and its icon in its own language from the ID (Game.lua, PR.RefreshSpellNames). The rank
-- number is the one the trainer's requirements gave, 0 for none. A spell from a visit saved before spell IDs were kept
-- has no ID: "<level>:<cost>:<rank number>::<icon file ID>:<name>", its name as the owner's game gave it, until the
-- next visit. "," ":" and ";" are left out of names. "-" for none, "x" before a visit AllSet saw.
local function Clean(text) return (text:gsub("[,:;]", "")) end
local function ReadTrainerList()
    local list, visit = Unlearned()
    if not list then return visit end
    if #list == 0 then return "-" end
    local parts = {}
    for i, s in ipairs(list) do
        local head = ("%d:%d:%d:"):format(s.level, s.cost or 0, PR.RankNumber(s.rank))
        parts[i] = s.id and (head .. s.id) or (head .. ":" .. (s.icon or "") .. ":" .. Clean(s.name))
    end
    return table.concat(parts, ",")
end
-- { known = false } or { known = true, spells = { { level, cost, rank (a number, 0 for none), id (nil from a visit
-- saved before IDs were kept), icon and name (only without an ID) } } }
local function DecodeTrainerList(value)
    if value == "x" then return { known = false, seen = false } end
    if value == "-" then return { known = true, spells = {} } end
    local spells = {}
    for part in (value or ""):gmatch("[^,]+") do
        local level, cost, rank, id, rest = part:match("^(%d+):(%d+):(%d+):(%d*)(.*)$")
        if level then
            local s = { level = tonumber(level), cost = tonumber(cost), rank = tonumber(rank), id = tonumber(id) }
            if not s.id then
                local icon, name = rest:match("^:(%d*):([^:]+)$")
                if not name then return { known = false } end
                s.icon, s.name = tonumber(icon), name
            elseif rest ~= "" then
                return { known = false }
            end
            spells[#spells + 1] = s
        end
    end
    if #spells == 0 then return { known = false } end
    return { known = true, spells = spells }
end

-- The rows this file reads and decodes (PR.ITEMS, Items.lua)
PR.ReadTrainer, PR.DecodeTrainer = ReadTrainer, DecodeTrainer
PR.ReadTrainerList, PR.DecodeTrainerList = ReadTrainerList, DecodeTrainerList
