-- AllSet: hidden add-on messages between group members
--
-- Wire format (fields split by ";"):
--   Q;<checkId>;<protocol>;<senderGUID>              query, sent by whoever runs a check
--   A;<checkId>;<protocol>;<version>;<senderGUID>     answer, sent by every AllSet that hears a query
--   H;<protocol>;<version>;<senderGUID>               hello, sent when AllSet loads or joins a group
--   R;<checkId>;<protocol>;<part>/<parts>;<senderGUID>;<name>,<name>,...
--                                                     required add-ons (folder names), sent after a query
--                                                     when the checker has a list; split into parts to fit 255 bytes
--   S;<checkId>;<protocol>;<senderGUID>;<states>       one letter per required add-on, in list order (PR.ADDON_STATES)
-- Unknown message types are ignored, so later versions can add new ones.
local ADDON, ns = ...
local PR = {}
ns.PR = PR
_G.AllSet = PR

PR.PREFIX = "AllSet"
PR.PROTOCOL = 1

local function ReadVersion()
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local v = get and get(ADDON, "Version")
    if not v or v == "" or v:find("@", 1, true) then return "dev" end  -- unpackaged checkout
    return v
end
PR.VERSION = ReadVersion()

function PR.Split(s, sep)
    local t, start = {}, 1
    while true do
        local i = s:find(sep, start, true)
        if not i then t[#t + 1] = s:sub(start); break end
        t[#t + 1] = s:sub(start, i - 1)
        start = i + 1
    end
    return t
end

-- Which channel reaches the whole group
function PR.GroupChannel()
    if IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if IsInRaid and IsInRaid() then return "RAID" end
    if IsInGroup and IsInGroup() then return "PARTY" end
    return nil
end

-- Outgoing queue: one message every 0.1 s. The game may refuse a message: over the per-prefix allowance
-- (throttle) or in restricted content (lockdown). Those are sent again every second; a message still
-- waiting after a minute is dropped, since its check is long over.
local queue, sending = {}, false
local SEND_GAP = 0.1
local RETRY = 1
local MAX_AGE = 60

local resultNames
local function Outcome(result)
    -- Older clients return true/false (or nothing), newer ones an Enum.SendAddonMessageResult
    if result == nil or result == true or result == 0 then return "sent" end
    if result == false then return "retry" end
    if not resultNames then
        resultNames = {}
        for name, value in pairs(Enum and Enum.SendAddonMessageResult or {}) do resultNames[value] = name end
    end
    local name = resultNames[result] or ""
    if name == "Success" then return "sent" end
    if name:find("Throttle") or name:find("Lockdown") then return "retry" end
    return "drop"
end

local function Pump()
    while queue[1] and GetTime() - queue[1].at > MAX_AGE do table.remove(queue, 1) end
    local item = queue[1]
    if not item then sending = false; return end
    if Outcome(C_ChatInfo.SendAddonMessage(PR.PREFIX, item.msg, item.channel)) == "retry" then
        C_Timer.After(RETRY, Pump)
        return
    end
    table.remove(queue, 1)
    C_Timer.After(SEND_GAP, Pump)
end

function PR.Send(msg, channel)
    if not channel then return end
    queue[#queue + 1] = { msg = msg, channel = channel, at = GetTime() }
    if not sending then sending = true; Pump() end
end

function PR.QueueSize() return #queue end

local function MyGUID() return UnitGUID("player") or "" end

function PR.SendQuery(checkId, channel)
    PR.Send(table.concat({ "Q", checkId, PR.PROTOCOL, MyGUID() }, ";"), channel)
end

local function SendAnswer(checkId, channel)
    PR.Send(table.concat({ "A", checkId, PR.PROTOCOL, PR.VERSION, MyGUID() }, ";"), channel)
end

function PR.SendHello()
    local channel = PR.GroupChannel()
    if channel then PR.Send(table.concat({ "H", PR.PROTOCOL, PR.VERSION, MyGUID() }, ";"), channel) end
end

-- Required add-ons, split so that no message is longer than the game allows
local MSG_MAX = 255
function PR.RequiredMessages(checkId, names)
    local head = function(part, parts) return table.concat({ "R", checkId, PR.PROTOCOL, part .. "/" .. parts, MyGUID() }, ";") .. ";" end
    local room = MSG_MAX - #head(99, 99)
    local chunks, cur = {}, ""
    for _, name in ipairs(names) do
        local piece = (cur == "" and "" or ",") .. name
        if cur ~= "" and #cur + #piece > room then chunks[#chunks + 1] = cur; cur = name else cur = cur .. piece end
    end
    chunks[#chunks + 1] = cur
    local msgs = {}
    for i, c in ipairs(chunks) do msgs[i] = head(i, #chunks) .. c end
    return msgs
end

function PR.SendRequired(checkId, names, channel)
    for _, m in ipairs(PR.RequiredMessages(checkId, names)) do PR.Send(m, channel) end
end

local incoming = {}        -- [senderGUID] = { checkId, parts = { [i] = names }, total }

-- Forget half-received lists from players who left the group
function PR.ForgetIncoming(inGroup)
    for guid in pairs(incoming) do if not inGroup[guid] then incoming[guid] = nil end end
end

local function Valid(guid) return guid and guid ~= "" and guid ~= MyGUID() end

-- Incoming
function PR.OnAddonMessage(text, channel)
    local f = PR.Split(text or "", ";")
    local kind = f[1]
    if kind == "Q" then
        local checkId, senderGUID = f[2], f[4]
        if not checkId or checkId == "" or not Valid(senderGUID) then return end   -- broken, or our own query
        -- Answer even in combat: Forever blocks some add-on messages in combat, but where it doesn't,
        -- the leader still sees this player correctly.
        SendAnswer(checkId, channel)
        if PR.OnSeen then PR.OnSeen(senderGUID, nil) end          -- whoever asks has AllSet too
    elseif kind == "A" then
        local checkId, version, guid = f[2], f[4], f[5]
        if checkId and Valid(guid) and PR.OnSeen then PR.OnSeen(guid, version, checkId) end
    elseif kind == "R" then
        local checkId, partOf, guid, names = f[2], f[4], f[5], f[6]
        local part, total = (partOf or ""):match("^(%d+)/(%d+)$")
        part, total = tonumber(part), tonumber(total)
        if not checkId or checkId == "" or not part or not total or part < 1 or part > total or total > 10
           or not Valid(guid) or not names then return end
        local r = incoming[guid]
        if not r or r.checkId ~= checkId then r = { checkId = checkId, parts = {}, total = total }; incoming[guid] = r end
        r.parts[part] = names
        for i = 1, r.total do if not r.parts[i] then return end end
        incoming[guid] = nil
        local list = {}
        for i = 1, r.total do
            for name in r.parts[i]:gmatch("[^,]+") do list[#list + 1] = name end
        end
        local states = {}
        for i, name in ipairs(list) do states[i] = PR.AddOnState(name) end
        PR.Send(table.concat({ "S", checkId, PR.PROTOCOL, MyGUID(), table.concat(states) }, ";"), channel)
    elseif kind == "S" then
        local checkId, guid, states = f[2], f[4], f[5]
        if checkId and Valid(guid) and states and PR.OnAddOnStates then PR.OnAddOnStates(guid, checkId, states) end
    elseif kind == "H" then
        local version, guid = f[3], f[4]
        if Valid(guid) and PR.OnSeen then PR.OnSeen(guid, version, nil, true) end
    end
    -- any other type: ignored on purpose
end
