-- Layer: game
-- AllSet: the quest log and the quests turned in, read on this client and decoded on every other: the quests and
-- questList rows (Holger, 7 Dec 2026: a leader at a quest giver sees who has turned in and who still has a quest to
-- turn in). Only quest IDs and levels travel, the same in every language: each client names a quest in its own
-- language (Game.lua, PR.RefreshQuestTitles). Schema: Items.lua.
local _, ns = ...
local PR = ns.PR


-- The game's clock, the same on every client (the realm's): when a quest was turned in, and how long ago, read on
-- another client. The calendar time when the game has no server time.
local function ServerTime()
    if GetServerTime then return GetServerTime() end
    return time and time() or 0
end
PR.QuestServerTime = ServerTime
-- Recently turned in: within the last 24 hours (Holger, 10 Dec 2026: "a quest that has been turned in more than 24h
-- ago, is not recently turned in anymore"); the row keeps the last PR.RECENT_TURN_INS all the same, and the party's
-- quests (PR.PartyQuests) still count an older one as done, so it never shows under Not on
PR.RECENT_TURN_IN_SECONDS = 24 * 60 * 60
function PR.QuestRecent(at) return at ~= nil and ServerTime() - at < PR.RECENT_TURN_IN_SECONDS end
-- How many of a decoded questList row's turn-ins are recent (0 without a row): what a panel's stamp follows
function PR.RecentTurnIns(row)
    local n = 0
    if type(row) == "table" and row.turnedIn then
        for _, q in ipairs(row.turnedIn) do if PR.QuestRecent(q.at) then n = n + 1 end end
    end
    return n
end

local function Number(v) return type(v) == "number" and not PR.Secret(v) and v or nil end

-- The quest log's headers (Holger, 10 Dec 2026, refine/party-quest-filter/task.md): the header above a quest says what
-- kind of quest it is, in this client's language. A class name (the game's class names, male and female) gives the
-- class ID, ":c11"; a profession's name (every profession the game names, and this player's own skill lines) gives its
-- skill line, ":p185" (":p" when nothing says its number); a zone's name gives its map ID (a dungeon's has none in WoW
-- Forever, whose client has no dungeon maps, 23 Dec 2026: its quests are known by their IDs, GameData.lua),
-- "@1436" (a name-to-ID table from C_Map, built once); any other header (Seasonal, Special ...) places nothing, "".
-- Each header's place is worked out once a session.
local ZONE_MAP, DUNGEON_MAP = 3, 4      -- Enum.UIMapType.Zone and .Dungeon
local placed = {}                       -- [header] = its suffix
local mapNames, preferred               -- [map name] = map ID; [map name] = true for a zone's or a dungeon's
local function MapNames()
    if mapNames then return mapNames end
    mapNames, preferred = {}, {}
    local get = C_Map and C_Map.GetMapChildrenInfo
    if not get then return mapNames end
    for _, root in ipairs({ 946, 947 }) do                  -- the Cosmic map, else Azeroth: every map below it
        local ok, list = pcall(get, root, nil, true)
        if ok and type(list) == "table" and list[1] then
            for _, m in ipairs(list) do
                local name, id = m.name, m.mapID
                if type(name) == "string" and not PR.Secret(name) and type(id) == "number" then
                    local zone = m.mapType == ZONE_MAP or m.mapType == DUNGEON_MAP
                    if not mapNames[name] or (zone and not preferred[name]) then
                        mapNames[name], preferred[name] = id, zone or nil
                    end
                end
            end
            break
        end
    end
    return mapNames
end
local function ClassOf(header)
    for _, names in ipairs({ LOCALIZED_CLASS_NAMES_MALE, LOCALIZED_CLASS_NAMES_FEMALE }) do
        if type(names) == "table" then
            for file, name in pairs(names) do
                if name == header and PR.CLASS_ID[file] then return PR.CLASS_ID[file] end
            end
        end
    end
end
local function ProfessionOf(header)
    local get = C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillDisplayName
    if get then
        for _, id in ipairs(PR.PROFESSION_SKILL_LINES) do
            local ok, name = pcall(get, id)
            if ok and name == header then return id end
        end
    end
    -- this player's own skill window: a profession is a skill line the player can unlearn
    local S = C_SkillInfo
    if S and S.GetNumSkillLines and S.GetSkillLineInfo then
        for i = 1, Number(S.GetNumSkillLines()) or 0 do
            local info = S.GetSkillLineInfo(i)
            if info and info.name == header and not info.isHeader and info.isAbandonable then return Number(info.skillID) or 0 end
        end
    end
end
local function Place(header)
    if type(header) ~= "string" or PR.Secret(header) or header == "" then return "" end
    local p = placed[header]
    if p then return p end
    local class = ClassOf(header)
    if class then p = ":c" .. class
    else
        local prof = ProfessionOf(header)
        if prof then p = ":p" .. (prof > 0 and prof or "")
        else
            local map = MapNames()[header]
            p = map and ("@" .. map) or ""
        end
    end
    placed[header] = p
    return p
end
-- A test changes the game's names: work them out again
function PR.ForgetQuestHeaders()
    for k in pairs(placed) do placed[k] = nil end
    mapNames, preferred = nil, nil
end

-- The quests in the log: { { id, level, ready, place } } in the log's order, without headers, hidden quests and bonus
-- objectives (they take no place in the log), each with its header's place (above); nil, why when the game has no quest
-- log API. Each quest's level is kept for a turn-in (the game removes the quest from the log as it is turned in).
local levels = {}               -- [quest ID] = level, from the last read
-- Quests turned in whose entry the game's log may still show: QUEST_TURNED_IN comes before the log drops the quest, and
-- a read in between listed it as ready as well as turned in (Holger, 10 Dec 2026). Kept out of the log's quests until
-- a read finds the quest gone from the log.
local justTurnedIn = {}
local function ReadLog()
    local Q = C_QuestLog
    if not (Q and Q.GetNumQuestLogEntries and Q.GetInfo) then return nil, "unknown-api" end
    local ready = Q.ReadyForTurnIn or Q.IsComplete
    local out = {}
    local n = Number(Q.GetNumQuestLogEntries()) or 0
    local header
    local seen = {}
    for i = 1, n do
        local info = Q.GetInfo(i)
        local id = info and Number(info.questID)
        if info and PR.Secret(info.questID) then return nil, "unknown-secret" end
        if info and info.isHeader then header = info.title end
        if id and id > 0 and not info.isHeader and not info.isHidden and not info.isTask and not info.isBounty then
            local level = Number(info.level)
            if level and level <= 0 then level = nil end
            levels[id] = level
            seen[id] = true
            if not justTurnedIn[id] then
                out[#out + 1] = { id = id, level = level, ready = ready and ready(id) == true or false, place = Place(header) }
            end
        end
    end
    for id in pairs(justTurnedIn) do if not seen[id] then justTurnedIn[id] = nil end end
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
local function TurnIns() return PR.OwnSetting("turnedIn") or {} end
-- QUEST_TURNED_IN: this player turned in a quest. Returns true when the list changed.
function PR.QuestTurnedIn(id)
    id = Number(id)
    if not (id and PR.myGUID) then return false end
    justTurnedIn[id] = true
    local list = { { id = id, level = levels[id], at = ServerTime() } }
    for _, q in ipairs(TurnIns()) do
        if #list >= PR.RECENT_TURN_INS then break end
        if q.id ~= id then list[#list + 1] = q end
    end
    return PR.SetOwnSetting("turnedIn", list)
end

-- The questList row (onDemand: the Quest log bar's tooltip and the party panel show it; key Q since 10 Dec 2026, z
-- without the headers until then): every quest in the log, in the log's order, "r<ID>.<level>" when ready to turn in,
-- else "o<ID>.<level>", each followed by its header's place ("@<map ID>", ":c<class ID>", ":p<skill line>" or nothing);
-- then the quests turned in, the latest first, "t<ID>.<level>.<server time>"; "?" for a level the game didn't give.
-- Comma-separated: "o176.18@1436,r214.17:c11,t65.17.1796428860"
local function ReadQuestList()
    local log, why = ReadLog()
    if not log then return why end
    local out = {}
    for _, q in ipairs(log) do out[#out + 1] = (q.ready and "r" or "o") .. q.id .. "." .. (q.level or "?") .. q.place end
    for _, q in ipairs(TurnIns()) do
        out[#out + 1] = "t" .. q.id .. "." .. (q.level or "?") .. "." .. math.floor(q.at)
    end
    return table.concat(out, ",")
end
-- { known = false } when the game didn't say, else { known = true, ready = { { id, level, map, class, prof } },
-- open = { ... }, turnedIn = { { id, level, at } } }, each list in the row's order (a level nil when unknown; map the
-- header's map ID, class its class file, prof its skill line, 0 when not known: at most one of the three, none for a
-- quest under no header AllSet places, or a place a newer AllSet writes)
local function DecodeQuestList(value)
    if type(value) ~= "string" or value == "unknown" then return { known = false } end
    local out = { known = true, ready = {}, open = {}, turnedIn = {} }
    for e in value:gmatch("[^,]+") do
        local kind, id, level, rest = e:match("^([rot])(%d+)%.([%d?]+)(.*)$")
        if kind then
            local q = { id = id + 0, level = tonumber(level) }
            if kind == "t" then
                q.at = tonumber(rest:match("^%.(%d+)$"))
                if q.at then out.turnedIn[#out.turnedIn + 1] = q end
            else
                local map, class, prof = rest:match("^@(%d+)$"), rest:match("^:c(%d+)$"), rest:match("^:p(%d*)$")
                q.map = tonumber(map)
                q.class = class and PR.CLASS_BY_ID[class + 0] or nil
                q.prof = prof and (tonumber(prof) or 0) or nil
                local list = kind == "r" and out.ready or out.open
                list[#list + 1] = q
            end
        end
    end
    return out
end

-- The questsDone row (key D, onDemand like the quest list; Holger, 10 Dec 2026: "done long ago"): which of the party's
-- quests this player finished at any time, by the game's completed flag (C_QuestLog.IsQuestFlaggedCompleted). The
-- party's quests are the ones in the quest list rows this client holds for the other players (they come while a party
-- panel shows them); a quest in this player's own log or turn-ins isn't asked. Sorted quest IDs, comma-separated:
-- "65,176,214"; "" when none.
local others, done = {}, {}       -- reused: the party's quest IDs, the finished ones
local function ReadQuestsDone()
    local Q = C_QuestLog
    if not (Q and Q.IsQuestFlaggedCompleted) then return "unknown-api" end
    for k in pairs(others) do others[k] = nil end
    local any = false
    for guid in PR.EachPlayer() do
        local row = guid ~= PR.myGUID and PR.Row(guid, "questList")
        if type(row) == "table" and row.known then
            for _, list in ipairs({ row.ready, row.open, row.turnedIn }) do
                for _, q in ipairs(list) do others[q.id] = true; any = true end
            end
        end
    end
    if not any then return "" end
    local log, why = ReadLog()
    if not log then return why end
    for _, q in ipairs(log) do others[q.id] = nil end
    for _, q in ipairs(TurnIns()) do others[q.id] = nil end
    for k = #done, 1, -1 do done[k] = nil end
    for id in pairs(others) do
        local flag = Q.IsQuestFlaggedCompleted(id)
        if not PR.Secret(flag) and flag == true then done[#done + 1] = id end
    end
    table.sort(done)
    return table.concat(done, ",")
end
-- { known = false } when the game didn't say, else { known = true, ids = { [quest ID] = true } }
local function DecodeQuestsDone(value)
    if type(value) ~= "string" or value == "unknown" then return { known = false } end
    local out = { known = true, ids = {} }
    for id in value:gmatch("%d+") do out.ids[id + 0] = true end
    return out
end

-- The quest panel (Holger, 11 Dec 2026, refine/quest-panel/task.md in the project files): the leader clicks any quest
-- in the party panel and reads it beside it, with every player's progress per objective.

-- The language row (key L, inline, in every hello): this client's game language, GetLocale(), "deDE". The leader's
-- AllSet asks a player of its own language for a quest's page first (Watch.lua). It never changes.
local function ReadLanguage()
    local lang = GetLocale and GetLocale()
    if type(lang) ~= "string" or PR.Secret(lang) or not lang:match("^%a%a%a%a$") then return "unknown-api" end
    return lang
end
-- { known = false } when the game didn't say, else { known = true, lang = "deDE" }
local function DecodeLanguage(value)
    local lang = type(value) == "string" and value:match("^%a%a%a%a$")
    if not lang then return { known = false } end
    return { known = true, lang = lang }
end

-- One quest's objectives as the game counts them: { { have, need, text } } in the game's order, nil when the game has
-- no API, false when a value is secret. An objective the game doesn't count (an event: "Explore the mine") is 1 of 1
-- when finished, else 0 of 1.
local function Objectives(id)
    local get = C_QuestLog and C_QuestLog.GetQuestObjectives
    if not get then return nil end
    local ok, list = pcall(get, id)
    if not ok or type(list) ~= "table" then return {} end
    local out = {}
    for _, o in ipairs(list) do
        if PR.Secret(o.numFulfilled) or PR.Secret(o.numRequired) or PR.Secret(o.text) or PR.Secret(o.finished) then
            return false
        end
        local need = Number(o.numRequired)
        local have = Number(o.numFulfilled) or 0
        if not need or need <= 0 then need, have = 1, o.finished and 1 or 0 end
        out[#out + 1] = { have = math.min(have, need), need = need, text = type(o.text) == "string" and o.text or "" }
    end
    return out
end
-- Objectives' counts as the questCounts row writes them: "6/10.2/8"
local function CountsText(objs)
    local parts = {}
    for i, o in ipairs(objs) do parts[i] = o.have .. "/" .. o.need end
    return table.concat(parts, ".")
end

-- Whether the quest is in this player's own log (the game didn't keep it secret)
local function InLog(id)
    local Q = C_QuestLog
    local index = Q and Q.GetLogIndexForQuestID and Q.GetLogIndexForQuestID(id)
    return not PR.Secret(index) and Number(index) ~= nil
end
PR.QuestInLog = InLog

-- One quest's counts in this player's own log, as the questCounts row writes them ("6/10.2/8"; "" with no objectives),
-- nil when the quest isn't in the log or the game didn't say: the quest panel's own bars (Game.lua)
function PR.OwnQuestCounts(id)
    if not InLog(id) then return nil end
    local objs = Objectives(id)
    return objs and CountsText(objs) or nil
end

-- The questCounts row (key C, onDemand, quick: only while a group member's quest panel is open, Items.lua): every quest
-- in the log with its objectives' counts, "<quest ID>:<have>/<need>.<have>/<need>", comma-separated, in the log's
-- order; a quest with no objectives "<quest ID>:". "176:6/10.2/8,214:0/1"
local function ReadQuestCounts()
    local log, why = ReadLog()
    if not log then return why end
    local out = {}
    for _, q in ipairs(log) do
        local objs = Objectives(q.id)
        if objs == nil then return "unknown-api" end
        if objs == false then return "unknown-secret" end
        out[#out + 1] = q.id .. ":" .. CountsText(objs)
    end
    return table.concat(out, ",")
end
-- { known = false } when the game didn't say, else { known = true, quests = { [quest ID] = { { have, need } } } }
local function DecodeQuestCounts(value)
    if type(value) ~= "string" or value == "unknown" then return { known = false } end
    local out = { known = true, quests = {} }
    for id, list in value:gmatch("(%d+):([%d/%.]*)") do
        local objs = {}
        for have, need in list:gmatch("(%d+)/(%d+)") do objs[#objs + 1] = { have = have + 0, need = need + 0 } end
        out.quests[id + 0] = objs
    end
    return out
end

-- A quest's page travels as text: its fields apart by "^", a list's entries by "*", and each text with "~" escapes for
-- what the message or the row's own marks would break (";" ends a message's field, "|" starts the game's codes)
local ESC = { ["~"] = "~t", ["^"] = "~h", ["*"] = "~a", [";"] = "~s", ["|"] = "~p", ["\n"] = "~n" }
local UNESC = { t = "~", h = "^", a = "*", s = ";", p = "|", n = "\n" }
local function Escape(s) return ((s or ""):gsub("\r", ""):gsub("[~%^%*;|\n]", ESC)) end
local function Unescape(s) return (s:gsub("~(%a)", UNESC)) end
-- The same for another player's text: plain words, its line breaks kept (PR.SafeText)
local function UnescapeSafe(s)
    local lines = PR.Split(Unescape(s), "\n")
    for i, line in ipairs(lines) do lines[i] = PR.SafeText(line) end
    return table.concat(lines, "\n")
end

-- An objective's name without the game's count: "Red Silk Bandana: 6/10" and "6/10 Red Silk Bandana" are
-- "Red Silk Bandana" (each player's count is their own, the questCounts row)
local function ObjectiveName(text)
    local name = text:match("^(.-)%s*:%s*%d+%s*/%s*%d+%s*$") or text:match("^%d+%s*/%s*%d+%s+(.+)$")
    return name or text
end

local function Text(v) return type(v) == "string" and not PR.Secret(v) and v or nil end
-- The reward items of the selected quest: { "<item ID>.<count>" }; the game names them on each client (game.rewardItems)
local function RewardItems(n, info, id)
    local out = {}
    for i = 1, n do
        local _, num, item
        if info == "choice" then
            _, _, num, _, _, item = GetQuestLogChoiceInfo(i)
        else
            _, _, num, _, _, item = GetQuestLogRewardInfo(i, id)
        end
        local itemID, count = Number(item), Number(num) or 1
        if itemID then out[#out + 1] = itemID .. "." .. count end
    end
    return table.concat(out, "*")
end

-- The questPage row (key P, onDemand): one quest's page from this player's quest log, for the quest a group member's
-- quest panel shows when its AllSet named this player to send it (Watch.lua): its summary and description, each
-- objective's count needed and name, the reward items to choose from and the ones always given (item IDs and counts),
-- the experience and the money (copper), in this client's language:
-- "<quest ID>^<summary>^<description>^<need>.<name>*...^<item>.<n>*...^<item>.<n>*...^<xp>^<money>". The quest is
-- selected in the game's quest log for its text, and the selection put back. Also this player's own page for the
-- quest panel (Game.lua, no network). nil when the quest isn't in the log.
local function ReadQuestPage(id)
    id = Number(id)
    local Q = C_QuestLog
    if not (id and Q and Q.GetLogIndexForQuestID and Q.SetSelectedQuest and GetQuestLogQuestText) then
        return id and "unknown-api" or nil
    end
    local index = Q.GetLogIndexForQuestID(id)
    if PR.Secret(index) then return "unknown-secret" end
    if not Number(index) then return nil end
    local before = Q.GetSelectedQuest and Q.GetSelectedQuest()
    Q.SetSelectedQuest(id)
    local ok, desc, summary = pcall(GetQuestLogQuestText, index)
    local objs = Objectives(id)
    local choices = GetNumQuestLogChoices and GetQuestLogChoiceInfo
        and RewardItems(Number(GetNumQuestLogChoices(id)) or 0, "choice", id) or ""
    local rewards = GetNumQuestLogRewards and GetQuestLogRewardInfo
        and RewardItems(Number(GetNumQuestLogRewards(id)) or 0, "reward", id) or ""
    local xp = GetQuestLogRewardXP and Number(GetQuestLogRewardXP(id)) or 0
    local money = GetQuestLogRewardMoney and Number(GetQuestLogRewardMoney(id)) or 0
    Q.SetSelectedQuest(Number(before) or 0)            -- the game's selection as it was
    if not ok or PR.Secret(desc) or PR.Secret(summary) or objs == false then return "unknown-secret" end
    local names = {}
    for i, o in ipairs(objs or {}) do names[i] = o.need .. "." .. Escape(ObjectiveName(o.text)) end
    return table.concat({ id, Escape(Text(summary)), Escape(Text(desc)), table.concat(names, "*"), choices, rewards,
                          xp, money }, "^")
end
-- { known = false } when the game didn't say, else { known = true, id, summary, text (the description), objectives =
-- { { need, name } }, choices = { { id, count } }, rewards = { { id, count } }, xp, money }
local function Items(list)
    local out = {}
    for item, count in (list or ""):gmatch("(%d+)%.(%d+)") do out[#out + 1] = { id = item + 0, count = count + 0 } end
    return out
end
-- own: this player's own page, straight from its game (Game.lua), whose texts keep the game's codes
local function DecodeQuestPage(value, own)
    local Words = own and Unescape or UnescapeSafe
    if type(value) ~= "string" or value == "unknown" then return { known = false } end
    local f = PR.Split(value, "^")
    local id = tonumber(f[1])
    if not id or #f < 8 then return { known = false } end
    local objectives = {}
    if f[4] ~= "" then
        for _, o in ipairs(PR.Split(f[4], "*")) do
            local need, name = o:match("^(%d+)%.(.*)$")
            if need then objectives[#objectives + 1] = { need = need + 0, name = Words(name) } end
        end
    end
    return { known = true, id = id, summary = Words(f[2]), text = Words(f[3]), objectives = objectives,
             choices = Items(f[5]), rewards = Items(f[6]), xp = tonumber(f[7]) or 0, money = tonumber(f[8]) or 0 }
end

-- The quest panel's three buttons, on a quest in this player's own log only (the panel greys them out on any other).
-- Abandon: the game's own confirmation first (the world map's way, when the game has it). Share: to the group, when the
-- game says the quest can be shared. Track or Untrack: the objective tracker.
function PR.AbandonQuest(id)
    if not InLog(id) then return false end
    if QuestMapQuestOptions_AbandonQuest then QuestMapQuestOptions_AbandonQuest(id); return true end
    local Q = C_QuestLog
    if not (Q.SetSelectedQuest and Q.SetAbandonQuest) then return false end
    Q.SetSelectedQuest(id)
    Q.SetAbandonQuest()
    if StaticPopup_Show then StaticPopup_Show("ABANDON_QUEST", Text(Q.GetTitleForQuestID and Q.GetTitleForQuestID(id)) or "") end
    return true
end
function PR.QuestShareable(id)
    local Q = C_QuestLog
    if not (InLog(id) and Q.IsPushableQuest and (QuestMapQuestOptions_ShareQuest or QuestLogPushQuest)) then return false end
    local ok, can = pcall(Q.IsPushableQuest, id)
    return ok and can == true
end
function PR.ShareQuest(id)
    if not PR.QuestShareable(id) then return false end
    if QuestMapQuestOptions_ShareQuest then QuestMapQuestOptions_ShareQuest(id); return true end
    local before = C_QuestLog.GetSelectedQuest and C_QuestLog.GetSelectedQuest()
    C_QuestLog.SetSelectedQuest(id)
    QuestLogPushQuest()
    C_QuestLog.SetSelectedQuest(Number(before) or 0)
    return true
end
-- Whether the quest is tracked; nil when the game can't say
function PR.QuestTracked(id)
    local Q = C_QuestLog
    if not (InLog(id) and Q.GetQuestWatchType) then return nil end
    local t = Q.GetQuestWatchType(id)
    if PR.Secret(t) then return nil end
    return t ~= nil
end
-- Track it (on) or untrack it
function PR.TrackQuest(id, on)
    local Q = C_QuestLog
    if not (InLog(id) and Q.AddQuestWatch and Q.RemoveQuestWatch) then return false end
    if on then Q.AddQuestWatch(id) else Q.RemoveQuestWatch(id) end
    return true
end

-- The rows this file reads and decodes (PR.ITEMS, Items.lua)
PR.ReadQuests, PR.DecodeQuests = ReadQuests, DecodeQuests
PR.ReadQuestList, PR.DecodeQuestList = ReadQuestList, DecodeQuestList
PR.ReadQuestsDone, PR.DecodeQuestsDone = ReadQuestsDone, DecodeQuestsDone
PR.ReadLanguage, PR.DecodeLanguage = ReadLanguage, DecodeLanguage
PR.ReadQuestCounts, PR.DecodeQuestCounts = ReadQuestCounts, DecodeQuestCounts
PR.ReadQuestPage, PR.DecodeQuestPage = ReadQuestPage, DecodeQuestPage
