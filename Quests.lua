-- Layer: game
-- AllSet: the quest log and the quests turned in, read on this client and decoded on every other: the quests and
-- questList rows (Holger, 7 Dec 2026: a leader at a quest giver sees who has turned in and who still has a quest to
-- turn in). Only quest IDs and levels travel, the same in every language: each client names a quest in its own
-- language (Game.lua, PR.RefreshQuestTitles). Schema: Items.lua.
local _, ns = ...
local PR = ns.PR

PR.RECENT_TURN_INS = 5          -- the quests turned in that a player's AllSet keeps and sends, the latest first

-- The game's clock, the same on every client (the realm's): when a quest was turned in, and how long ago, read on
-- another client. The calendar time when the game has no server time.
local function ServerTime()
    if GetServerTime then return GetServerTime() end
    return time and time() or 0
end
PR.QuestServerTime = ServerTime

local function Number(v) return type(v) == "number" and not PR.Secret(v) and v or nil end

-- The quests in the log: { { id, level, ready } } in the log's order, without headers, hidden quests and bonus
-- objectives (they take no place in the log); nil, why when the game has no quest log API. Each quest's level is kept
-- for a turn-in (the game removes the quest from the log as it is turned in).
local levels = {}               -- [quest ID] = level, from the last read
local function ReadLog()
    local Q = C_QuestLog
    if not (Q and Q.GetNumQuestLogEntries and Q.GetInfo) then return nil, "unknown-api" end
    local ready = Q.ReadyForTurnIn or Q.IsComplete
    local out = {}
    local n = Number(Q.GetNumQuestLogEntries()) or 0
    for i = 1, n do
        local info = Q.GetInfo(i)
        local id = info and Number(info.questID)
        if info and PR.Secret(info.questID) then return nil, "unknown-secret" end
        if id and id > 0 and not info.isHeader and not info.isHidden and not info.isTask and not info.isBounty then
            local level = Number(info.level)
            if level and level <= 0 then level = nil end
            levels[id] = level
            out[#out + 1] = { id = id, level = level, ready = ready and ready(id) == true or false }
        end
    end
    return out
end

-- How many quests the log holds at most: the game's number, or nil
local function MaxQuests()
    local Q = C_QuestLog
    local max = Q and Q.GetMaxNumQuestsCanAccept and Number(Q.GetMaxNumQuestsCanAccept())
    return max or Number(MAX_QUESTLOG_QUESTS)
end

-- The quests row (inline, Holger's pick C1, 7 Dec 2026): ready to turn in, in the log, the most the log holds,
-- "<ready>-<in log>-<most>": "3-12-35"
local function ReadQuests()
    local log, why = ReadLog()
    if not log then return why end
    local max = MaxQuests()
    if not max then return "unknown-api" end
    local ready = 0
    for _, q in ipairs(log) do if q.ready then ready = ready + 1 end end
    return ready .. "-" .. #log .. "-" .. max
end
-- { known = false } when the game didn't say, else { known = true, ready, log, max }
local function DecodeQuests(value)
    local r, l, m = (type(value) == "string" and value or ""):match("^(%d+)%-(%d+)%-(%d+)$")
    if not r then return { known = false } end
    return { known = true, ready = r + 0, log = l + 0, max = m + 0 }
end

-- The quests this character turned in, the latest first, at most PR.RECENT_TURN_INS: { { id, level, at } }, kept in
-- the saved file by character (Settings.lua), so a reload or a relog doesn't forget them
local function TurnIns()
    local all = PR.Setting("turnedIn")
    return all and PR.myGUID and all[PR.myGUID] or {}
end
-- QUEST_TURNED_IN: this player turned in a quest. Returns true when the list changed.
function PR.QuestTurnedIn(id)
    id = Number(id)
    if not (id and PR.myGUID) then return false end
    local list = { { id = id, level = levels[id], at = ServerTime() } }
    for _, q in ipairs(TurnIns()) do
        if #list >= PR.RECENT_TURN_INS then break end
        if q.id ~= id then list[#list + 1] = q end
    end
    local all = {}
    for guid, l in pairs(PR.Setting("turnedIn") or {}) do all[guid] = l end
    all[PR.myGUID] = list
    return PR.SetSetting("turnedIn", all)
end

-- The questList row (onDemand: only the Quest log bar's tooltip shows it): every quest in the log, in the log's order,
-- "r<ID>.<level>" when ready to turn in, else "o<ID>.<level>", then the quests turned in, the latest first,
-- "t<ID>.<level>.<server time>"; "?" for a level the game didn't give. Comma-separated:
-- "o176.18,r214.17,t65.17.1796428860"
local function ReadQuestList()
    local log, why = ReadLog()
    if not log then return why end
    local out = {}
    for _, q in ipairs(log) do out[#out + 1] = (q.ready and "r" or "o") .. q.id .. "." .. (q.level or "?") end
    for _, q in ipairs(TurnIns()) do
        out[#out + 1] = "t" .. q.id .. "." .. (q.level or "?") .. "." .. math.floor(q.at)
    end
    return table.concat(out, ",")
end
-- { known = false } when the game didn't say, else { known = true, ready = { { id, level } }, open = { ... },
-- turnedIn = { { id, level, at } } }, each list in the row's order (a level nil when unknown)
local function DecodeQuestList(value)
    if type(value) ~= "string" or value == "unknown" then return { known = false } end
    local out = { known = true, ready = {}, open = {}, turnedIn = {} }
    for e in value:gmatch("[^,]+") do
        local kind, id, level, at = e:match("^([rot])(%d+)%.([%d?]+)%.?(%d*)$")
        if kind then
            local q = { id = id + 0, level = tonumber(level) }
            if kind == "t" then
                q.at = tonumber(at)
                if q.at then out.turnedIn[#out.turnedIn + 1] = q end
            else
                local list = kind == "r" and out.ready or out.open
                list[#list + 1] = q
            end
        end
    end
    return out
end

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

-- The rows this file reads and decodes (PR.ITEMS, Items.lua)
PR.ReadQuests, PR.DecodeQuests = ReadQuests, DecodeQuests
PR.ReadQuestList, PR.DecodeQuestList = ReadQuestList, DecodeQuestList
