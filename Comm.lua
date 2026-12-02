-- AllSet: hidden add-on messages between group members. Protocol 2 (fields split by ";"):
--   Q;<checkId>;2;<GUID>                               /allset: who has AllSet? Sent to the group
--   A;<checkId>;2;<version>;<GUID>;<fingerprints>      answer to Q, to the group
--   H;2;<version>;<GUID>;<fingerprints>                hello, when AllSet loads or joins a group
--   F;2;<GUID>;<fingerprints>                          a row changed without a reload
--   K;2;<askerGUID>;<item>;<id>,<id>,...               ask: the players with these ids send that row
--                                                      (id = the last 8 characters of their GUID)
--   I;2;<GUID>;<item>;<fp>;<part>/<parts>;<value>      a row, whispered to whoever asked, in parts of 255 bytes
-- <fingerprints> is "addons=k7Qx2m" (one name=fp per item in Items.lua). Unknown types are ignored.
local ADDON, ns = ...
local PR = {}
ns.PR = PR
_G.AllSet = PR

PR.PREFIX = "AllSet"
PR.PROTOCOL = 2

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
    local outcome = Outcome(C_ChatInfo.SendAddonMessage(PR.PREFIX, item.msg, item.channel, item.target))
    if outcome == "retry" then
        C_Timer.After(RETRY, Pump)
        return
    end
    table.remove(queue, 1)
    if outcome == "drop" and item.channel == "WHISPER" then
        -- The game wouldn't whisper this player (a name it can't resolve): the group channel reaches them too
        PR.Send(item.msg, PR.GroupChannel())
    end
    C_Timer.After(SEND_GAP, Pump)
end

function PR.Send(msg, channel, target)
    if not channel then return end
    queue[#queue + 1] = { msg = msg, channel = channel, target = target, at = GetTime() }
    if not sending then sending = true; Pump() end
end

function PR.QueueSize() return #queue end

local function MyGUID() return UnitGUID("player") or "" end

function PR.ShortId(guid) return (guid or ""):sub(-8) end

function PR.SendQuery(checkId, channel)
    PR.Send(table.concat({ "Q", checkId, PR.PROTOCOL, MyGUID() }, ";"), channel)
end

local function SendAnswer(checkId, channel)
    PR.Send(table.concat({ "A", checkId, PR.PROTOCOL, PR.VERSION, MyGUID(), PR.OwnFingerprints() }, ";"), channel)
end

function PR.SendHello()
    local channel = PR.GroupChannel()
    if channel then PR.Send(table.concat({ "H", PR.PROTOCOL, PR.VERSION, MyGUID(), PR.OwnFingerprints() }, ";"), channel) end
end

function PR.SendFingerprints()
    local channel = PR.GroupChannel()
    if channel then PR.Send(table.concat({ "F", PR.PROTOCOL, MyGUID(), PR.OwnFingerprints() }, ";"), channel) end
end

local MSG_MAX = 255

-- Ask the players with these GUIDs for a row: as few messages as fit 255 bytes each
function PR.SendAsk(item, guids, channel)
    local head = table.concat({ "K", PR.PROTOCOL, MyGUID(), item }, ";") .. ";"
    local cur = ""
    for _, guid in ipairs(guids) do
        local id = PR.ShortId(guid)
        if cur ~= "" and #head + #cur + 1 + #id > MSG_MAX then PR.Send(head .. cur, channel); cur = "" end
        cur = cur == "" and id or (cur .. "," .. id)
    end
    if cur ~= "" then PR.Send(head .. cur, channel) end
end

-- One of this client's rows, split so that no message is longer than the game allows
function PR.RowMessages(item, row)
    local head = function(part, parts)
        return table.concat({ "I", PR.PROTOCOL, MyGUID(), item, row.fp, part .. "/" .. parts }, ";") .. ";"
    end
    local room = MSG_MAX - #head(99, 99)
    local chunks, value = {}, row.value
    repeat
        chunks[#chunks + 1] = value:sub(1, room)
        value = value:sub(room + 1)
    until value == ""
    local msgs = {}
    for i, c in ipairs(chunks) do msgs[i] = head(i, #chunks) .. c end
    return msgs
end

local lastRowTo = {}       -- ["<asker>|<item>|<fp>"] = time: one answer per asker and row within 5 s
local function SendRow(askerGUID, item)
    local unit, m = PR.UnitForGUID(askerGUID)
    if not unit or not PR.ITEM_BY_NAME[item] then return end
    local row = PR.OwnRow(item)
    local key = askerGUID .. "|" .. item .. "|" .. row.fp
    if lastRowTo[key] and GetTime() - lastRowTo[key] < 5 then return end
    lastRowTo[key] = GetTime()
    for _, msg in ipairs(PR.RowMessages(item, row)) do PR.Send(msg, "WHISPER", m.name) end
end

local incoming = {}        -- ["<guid>|<item>"] = { fp, parts = { [i] = text }, total }

-- Forget half-received rows from players who left the group
function PR.ForgetIncoming(inGroup)
    for key in pairs(incoming) do
        if not inGroup[key:match("^(.-)|")] then incoming[key] = nil end
    end
end

local function Valid(guid) return guid and guid ~= "" and guid ~= MyGUID() end

-- "addons=k7Qx2m,bags=Zm81cQ" -> { addons = "k7Qx2m", bags = "Zm81cQ" }; nil from an AllSet older than protocol 2
local function Fingerprints(protocol, text)
    if tonumber(protocol) ~= PR.PROTOCOL or not text then return nil end
    local t = {}
    for name, fp in text:gmatch("([%w_]+)=([%w_%-]+)") do t[name] = fp end
    return t
end

-- Incoming
function PR.OnAddonMessage(text, channel)
    local f = PR.Split(text or "", ";")
    local kind = f[1]
    if kind == "Q" then
        local checkId, senderGUID = f[2], f[4]
        if not checkId or checkId == "" or not Valid(senderGUID) then return end   -- broken, or our own query
        -- Answer even in combat: Forever blocks some add-on messages in combat, but where it doesn't,
        -- the leader still sees this player correctly.
        SendAnswer(checkId, PR.GroupChannel() or channel)
        if PR.OnSeen then PR.OnSeen(senderGUID, nil) end          -- whoever asks has AllSet too
    elseif kind == "A" then
        local checkId, version, guid = f[2], f[4], f[5]
        if not (checkId and Valid(guid) and PR.OnSeen) then return end
        PR.OnSeen(guid, version, checkId)
        PR.OnFingerprints(guid, Fingerprints(f[3], f[6]))
    elseif kind == "H" then
        local version, guid = f[3], f[4]
        if not (Valid(guid) and PR.OnSeen) then return end
        PR.OnSeen(guid, version, nil, true)
        PR.OnFingerprints(guid, Fingerprints(f[2], f[5]), true)
    elseif kind == "F" then
        local guid = f[3]
        local fps = Fingerprints(f[2], f[4])
        if Valid(guid) and fps and PR.OnFingerprints then PR.OnFingerprints(guid, fps, true) end
    elseif kind == "K" then
        local asker, item, ids = f[3], f[4], f[5]
        if tonumber(f[2]) ~= PR.PROTOCOL or not Valid(asker) or not item or not ids then return end
        local me = PR.ShortId(MyGUID())
        for id in ids:gmatch("[^,]+") do
            if id == me then SendRow(asker, item); break end
        end
    elseif kind == "I" then
        local guid, item, fp, partOf, value = f[3], f[4], f[5], f[6], f[7]
        local part, total = (partOf or ""):match("^(%d+)/(%d+)$")
        part, total = tonumber(part), tonumber(total)
        if tonumber(f[2]) ~= PR.PROTOCOL or not Valid(guid) or not PR.ITEM_BY_NAME[item] or not fp or fp == ""
           or not part or not total or part < 1 or part > total or total > 40 or not value then return end
        local key = guid .. "|" .. item
        local r = incoming[key]
        if not r or r.fp ~= fp or r.total ~= total then r = { fp = fp, parts = {}, total = total }; incoming[key] = r end
        r.parts[part] = value
        for i = 1, r.total do if not r.parts[i] then return end end
        incoming[key] = nil
        local whole = table.concat(r.parts)
        if PR.Fingerprint(whole) ~= fp then return end          -- a part from another version of the row
        if PR.OnRow then PR.OnRow(guid, item, fp, whole) end
    end
    -- any other type: ignored on purpose
end
