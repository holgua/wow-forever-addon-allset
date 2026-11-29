-- PullReady: hidden add-on messages between group members
--
-- Wire format (fields split by ";"):
--   Q;<checkId>;<protocol>;<senderGUID>              query, sent by whoever runs a check
--   A;<checkId>;<protocol>;<version>;<senderGUID>     answer, sent by every PullReady that hears a query
-- Unknown message types are ignored, so later versions can add new ones.
local ADDON, ns = ...
local PR = {}
ns.PR = PR
_G.PullReady = PR

PR.PREFIX = "PullReady"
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

-- Outgoing queue: one message every 0.1 s keeps us well under the add-on message throttle
local queue, sending = {}, false
local SEND_GAP = 0.1

local function Pump()
    local item = table.remove(queue, 1)
    if not item then sending = false; return end
    C_ChatInfo.SendAddonMessage(PR.PREFIX, item.msg, item.channel)
    C_Timer.After(SEND_GAP, Pump)
end

function PR.Send(msg, channel)
    if not channel then return end
    queue[#queue + 1] = { msg = msg, channel = channel }
    if not sending then sending = true; Pump() end
end

function PR.SendQuery(checkId, channel)
    PR.Send(table.concat({ "Q", checkId, PR.PROTOCOL, UnitGUID("player") or "" }, ";"), channel)
end

local function SendAnswer(checkId, channel)
    PR.Send(table.concat({ "A", checkId, PR.PROTOCOL, PR.VERSION, UnitGUID("player") or "" }, ";"), channel)
end

-- Incoming
function PR.OnAddonMessage(text, channel)
    local f = PR.Split(text or "", ";")
    local kind = f[1]
    if kind == "Q" then
        local checkId, senderGUID = f[2], f[4]
        if not checkId or senderGUID == UnitGUID("player") then return end   -- our own query
        -- Answer even in combat: Forever blocks some add-on messages in combat, but where it doesn't,
        -- the leader still sees this player correctly.
        SendAnswer(checkId, channel)
    elseif kind == "A" then
        local checkId, version, guid = f[2], f[4], f[5]
        if checkId and guid and guid ~= "" and PR.OnAnswer then PR.OnAnswer(checkId, guid, version) end
    end
    -- any other type: ignored on purpose
end
