-- AllSet: hidden add-on messages between group members: the send queue, and what AllSet does with each
-- message it hears. The message formats are defined in one place, Messages.lua (PR.MESSAGES); every
-- message here is built with PR.Encode and read with PR.Decode. Unknown types are ignored.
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
PR.GROUP = "GROUP"          -- for PR.Send: the group channel at the moment the message leaves (a party may become a raid)
function PR.GroupChannel()
    if IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if IsInRaid and IsInRaid() then return "RAID" end
    if IsInGroup and IsInGroup() then return "PARTY" end
    return nil
end

-- Outgoing queue: one message every 0.1 s. The game may refuse a message: over the per-prefix allowance
-- (throttle) or in restricted content (lockdown). Those are sent again every second; a message still
-- waiting after a minute is dropped, since its check is long over. A hello or F message is never dropped (a boss fight
-- can block messages for minutes, and the fingerprints are still news after it), and only the newest one waits: a new
-- one takes the place of one still waiting.
-- The queue keeps to the allowance it expects (ALLOWANCE messages at once, one more every REGEN seconds: the retail
-- numbers, not yet measured on Forever), so it waits instead of being refused, and an ask still waiting takes in
-- new asks for the same row (PR.SendAsk) instead of adding a message.
local queue, sending = {}, false
local SEND_GAP = 0.1
local RETRY = 1
local MAX_AGE = 60
local ALLOWANCE, REGEN = 10, 1
local allowance, allowanceAt = ALLOWANCE, nil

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
    if name:find("Lockdown") then PR.lockdownAt = GetTime() end    -- restricted content: nobody hears anybody
    if name:find("Throttle") or name:find("Lockdown") then return "retry" end
    return "drop"
end

local function Pump()
    while queue[1] and not queue[1].announce and GetTime() - queue[1].at > MAX_AGE do table.remove(queue, 1) end
    local item = queue[1]
    if not item then sending = false; return end
    local now = GetTime()
    allowance = math.min(ALLOWANCE, allowance + (allowanceAt and (now - allowanceAt) / REGEN or 0))
    allowanceAt = now
    if allowance < 1 then                        -- wait for the allowance instead of being refused
        C_Timer.After((1 - allowance) * REGEN + 0.01, Pump)
        return
    end
    local channel = item.channel
    if channel == PR.GROUP then channel = PR.GroupChannel() end
    if not channel then                          -- no longer in a group: nobody to send it to
        table.remove(queue, 1)
        C_Timer.After(SEND_GAP, Pump)
        return
    end
    local outcome = Outcome(C_ChatInfo.SendAddonMessage(PR.PREFIX, item.msg, channel, item.target))
    if outcome == "retry" then
        allowance = 0                            -- the game's allowance is smaller than expected, or lockdown
        C_Timer.After(RETRY, Pump)
        return
    end
    allowance = allowance - 1
    table.remove(queue, 1)
    if outcome == "drop" and item.channel == "WHISPER" then
        -- The game wouldn't whisper this player (a name it can't resolve): the group channel reaches them too
        PR.Send(item.msg, PR.GROUP)
    end
    C_Timer.After(SEND_GAP, Pump)
end

function PR.Send(msg, channel, target, ask)
    if not channel then return end
    queue[#queue + 1] = { msg = msg, channel = channel, target = target, at = GetTime(), ask = ask }
    if not sending then sending = true; Pump() end
end

-- A hello or F message: the newest fingerprints. One still waiting in the queue takes them instead (a hello stays a
-- hello, so that its version is heard too).
local function Announce(kind)
    if not PR.GroupChannel() then return end
    local fields = { version = PR.VERSION, guid = UnitGUID("player") or "", fingerprints = PR.OwnFingerprints() }
    for _, q in ipairs(queue) do
        if q.announce then
            if kind == "H" then q.announce = "H" end
            q.msg = PR.Encode(q.announce, fields)
            return
        end
    end
    queue[#queue + 1] = { msg = PR.Encode(kind, fields), channel = PR.GROUP, at = GetTime(), announce = kind }
    if not sending then sending = true; Pump() end
end

-- Messages waiting to be sent (all = false: not counting a hello or F message, which is never dropped)
function PR.QueueSize(all)
    local n = 0
    for _, q in ipairs(queue) do if all ~= false or not q.announce then n = n + 1 end end
    return n
end

local function MyGUID() return UnitGUID("player") or "" end

-- A query to the whole group, or again to the players with these GUIDs only (their answer didn't arrive)
function PR.SendQuery(checkId, guids)
    local ids = {}
    for i, guid in ipairs(guids or {}) do ids[i] = PR.ShortId(guid) end
    local head = PR.Encode("Q", { checkId = checkId, guid = MyGUID(), ids = "" })
    local cur = ""
    for _, id in ipairs(ids) do                  -- as few messages as fit 255 bytes each
        if cur ~= "" and #head + #cur + 1 + #id > PR.MSG_MAX then PR.Send(head .. cur, PR.GROUP); cur = "" end
        cur = cur == "" and id or (cur .. "," .. id)
    end
    if cur ~= "" or #ids == 0 then PR.Send(head .. cur, PR.GROUP) end
end

local function SendAnswer(checkId)
    PR.Send(PR.Encode("A", { checkId = checkId, version = PR.VERSION, guid = MyGUID(),
                             fingerprints = PR.OwnFingerprints() }), PR.GROUP)
end

function PR.SendHello() Announce("H") end

function PR.SendFingerprints() Announce("F") end

-- Ask the players with these GUIDs for a row: as few messages as fit 255 bytes each. An ask for the same row
-- that is still waiting in the queue takes in as many of them as fit.
function PR.SendAsk(item, guids, channel)
    local head = PR.Encode("K", { guid = MyGUID(), item = item, ids = "" })        -- ends with ";"
    local waiting = {}
    for _, q in ipairs(queue) do
        if q.ask == item and q.channel == channel then waiting[#waiting + 1] = q end
    end
    local cur = ""
    for _, guid in ipairs(guids) do
        local id = PR.ShortId(guid)
        local merged = false
        for _, q in ipairs(waiting) do
            if ("," .. q.msg:sub(#head + 1) .. ","):find("," .. id .. ",", 1, true) then merged = true; break end
            if #q.msg + 1 + #id <= PR.MSG_MAX then q.msg = q.msg .. "," .. id; merged = true; break end
        end
        -- Two players whose GUIDs end the same (from different realms) share an id: it is asked for once, both answer
        if not merged and ("," .. cur .. ","):find("," .. id .. ",", 1, true) then merged = true end
        if not merged then
            if cur ~= "" and #head + #cur + 1 + #id > PR.MSG_MAX then PR.Send(head .. cur, channel, nil, item); cur = "" end
            cur = cur == "" and id or (cur .. "," .. id)
        end
    end
    if cur ~= "" then PR.Send(head .. cur, channel, nil, item) end
end

-- One of this client's rows, split so that no message is longer than the game allows
function PR.RowMessages(item, row)
    local head = function(part, parts)
        return PR.Encode("I", { guid = MyGUID(), item = item, fp = row.fp, part = part .. "/" .. parts, value = "" })
    end
    local room = PR.MSG_MAX - #head(99, 99)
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
    -- The name for the whisper: the game's, or the one cached before it turned secret (an encounter); else the group
    local target = m.name or PR.Get(askerGUID, "game.name")
    local row = PR.OwnRow(item)
    if not row.fp then return end                            -- no such row (reagents for a Warrior)
    local key = askerGUID .. "|" .. item .. "|" .. row.fp
    if lastRowTo[key] and GetTime() - lastRowTo[key] < 5 then return end
    lastRowTo[key] = GetTime()
    for _, msg in ipairs(PR.RowMessages(item, row)) do
        if target then PR.Send(msg, "WHISPER", target) else PR.Send(msg, PR.GROUP) end
    end
end

-- ["<guid>|<item>|<fp>"] = { parts = { [i] = text }, total, at }: one per fingerprint, so that parts of an older and a
-- newer value arriving mixed up (the row changed while it was on its way) both complete instead of undoing each other.
-- A row that stops arriving (a part lost) is forgotten after INCOMING_MAX seconds; an ask sent again brings it whole.
local incoming = {}
local INCOMING_MAX = 30
local function Expire(key, r)
    C_Timer.After(INCOMING_MAX, function()
        if incoming[key] ~= r then return end
        if GetTime() - r.at >= INCOMING_MAX - 0.01 then incoming[key] = nil else Expire(key, r) end
    end)
end

-- Rows half received right now, for the debug panel
function PR.RowsArriving()
    local n = 0
    for _ in pairs(incoming) do n = n + 1 end
    return n
end

-- Forget half-received rows from players who left the group
function PR.ForgetIncoming(inGroup)
    for key in pairs(incoming) do
        if not inGroup[key:match("^(.-)|")] then incoming[key] = nil end
    end
end

local function Valid(guid) return guid and guid ~= "" and guid ~= MyGUID() end

-- The fingerprints field as a table; nil from an AllSet older than protocol 2, "newer" from one newer than this one
local function Fingerprints(protocol, text)
    protocol = tonumber(protocol)
    if protocol and protocol > PR.PROTOCOL then return "newer" end
    if protocol ~= PR.PROTOCOL or not text then return nil end
    return PR.DecodeFingerprints(text)
end

-- Whether a query is for this player: to everyone, or naming this player (asked again, the answer didn't arrive)
local function ForMe(ids)
    if not ids or ids == "" then return true end
    return ("," .. ids .. ","):find("," .. PR.ShortId(MyGUID()) .. ",", 1, true) ~= nil
end

-- Incoming
function PR.OnAddonMessage(text, channel)
    local kind, m = PR.Decode(text)
    -- Any message from another player's AllSet: it is still there (Core.lua watches for one that goes silent)
    if kind and Valid(m.guid) and PR.players[m.guid] then PR.Put(m.guid, "allset.heardAt", GetTime(), "network") end
    if kind == "Q" then
        if not m.checkId or m.checkId == "" or not Valid(m.guid) then return end   -- broken, or our own query
        -- Answer even in combat: Forever blocks some add-on messages in combat, but where it doesn't,
        -- the leader still sees this player correctly.
        if ForMe(m.ids) then
            if PR.RefreshFrequentRows() then PR.StoreOwnRows() end       -- bags, durability: as they are right now
            SendAnswer(m.checkId)
        end
        if PR.OnSeen then PR.OnSeen(m.guid, nil) end          -- whoever asks has AllSet too
    elseif kind == "A" then
        if not (m.checkId and Valid(m.guid) and PR.OnSeen) then return end
        local late = PR.OnSeen(m.guid, m.version, m.checkId)
        PR.OnFingerprints(m.guid, Fingerprints(m.protocol, m.fingerprints))
        if late and PR.OnLateAnswer then PR.OnLateAnswer(m.guid) end
    elseif kind == "H" then
        if not (Valid(m.guid) and PR.OnSeen) then return end
        PR.OnSeen(m.guid, m.version, nil, true)
        PR.OnFingerprints(m.guid, Fingerprints(m.protocol, m.fingerprints), true, true)
    elseif kind == "F" then
        local fps = Fingerprints(m.protocol, m.fingerprints)
        if Valid(m.guid) and type(fps) == "table" and PR.OnFingerprints then PR.OnFingerprints(m.guid, fps, true) end
    elseif kind == "K" then
        if tonumber(m.protocol) ~= PR.PROTOCOL or not Valid(m.guid) or not m.item or not m.ids then return end
        local me = PR.ShortId(MyGUID())
        for id in m.ids:gmatch("[^,]+") do
            if id == me then SendRow(m.guid, m.item); break end
        end
    elseif kind == "I" then
        local guid, item, fp, value = m.guid, m.item, m.fp, m.value
        local part, total = (m.part or ""):match("^(%d+)/(%d+)$")
        part, total = tonumber(part), tonumber(total)
        if tonumber(m.protocol) ~= PR.PROTOCOL or not Valid(guid) or not PR.ITEM_BY_NAME[item] or not fp or fp == ""
           or not part or not total or part < 1 or part > total or total > 40 or not value then return end
        local key = guid .. "|" .. item .. "|" .. fp
        local r = incoming[key]
        if not r or r.total ~= total then r = { parts = {}, total = total }; incoming[key] = r; Expire(key, r) end
        r.parts[part], r.at = value, GetTime()
        local got = 0
        for i = 1, r.total do if r.parts[i] then got = got + 1 end end
        if PR.OnRowPart then PR.OnRowPart(guid, item, got, r.total, fp) end
        if got < r.total then return end
        incoming[key] = nil
        local whole = table.concat(r.parts)
        if PR.Fingerprint(whole) ~= fp then                     -- a part from another version of the row
            if PR.OnRowLost then PR.OnRowLost(guid, item) end
            return
        end
        if PR.OnRow then PR.OnRow(guid, item, fp, whole) end
    end
    -- any other type: ignored on purpose
end
