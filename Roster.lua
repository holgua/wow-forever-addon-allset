-- Layer: game
-- AllSet: the group as the game shows it: who is in it, in group order, online or not, their names, the leader, who
-- sent a message and a player's unit. Moved here from Core.lua (layers review F2, 7 Dec 2026); the network layer asks
-- it who sent a message (PR.SenderGUID) and for a player's unit (PR.UnitForGUID).
local _, ns = ...
local PR = ns.PR
local Secret = PR.Secret

function PR.IsLeader() return UnitIsGroupLeader and UnitIsGroupLeader("player") or false end

function PR.IsOnline(unit)
    local c = UnitIsConnected(unit)
    if Secret(c) then return true end
    return c and true or false
end

-- The unit ids of the group, built once: { "raid1" ... "raid40" } or { "player", "party1" ... "party4" }
local RAID_UNITS, PARTY_UNITS = {}, { "player" }
for i = 1, 40 do RAID_UNITS[i] = "raid" .. i end
for i = 1, 4 do PARTY_UNITS[i + 1] = "party" .. i end
local function GroupUnits()
    if IsInRaid and IsInRaid() then return RAID_UNITS, math.min(40, GetNumGroupMembers() or 0) end
    return PARTY_UNITS, math.min(5, 1 + (GetNumSubgroupMembers and GetNumSubgroupMembers() or 0))
end

local function Member(unit, guid)
    local _, class = UnitClass(unit)
    return { unit = unit, guid = guid, name = PR.FullName(unit), class = class }
end

-- Group members in group order: { unit, guid, name, class }. Second value: false when the game kept a member's GUID
-- secret (an encounter), so that someone is missing from the list who is still in the group.
function PR.Roster()
    local units, n = GroupUnits()
    local roster, complete = {}, true
    for i = 1, n do
        local unit = units[i]
        if UnitExists(unit) then
            local guid = UnitGUID(unit)
            if guid and not Secret(guid) then roster[#roster + 1] = Member(unit, guid) else complete = false end
        end
    end
    return roster, complete
end

-- The name for whispers, "Name" or "Name-Realm"; nil while the game keeps it secret
function PR.FullName(unit)
    local name, realm = UnitName(unit)
    if not name or Secret(name) then return nil end
    if realm and realm ~= "" and not Secret(realm) then return name .. "-" .. realm end
    return name
end

-- The name as the game's own unit frames show it (GetUnitName with the realm, as raid frames use it): "Thorlas
-- Verringtan". PR.FullName is the name for whispers, built from UnitName's two values; on Forever the second one is the
-- last name, not a realm, so it is "Thorlas-Verringtan", and a whisper to that arrives (the self test's probes, 6 Dec 2026).
function PR.DisplayName(unit)
    local name = GetUnitName and GetUnitName(unit, true)
    if name and not Secret(name) and name ~= "" then return name end
    return PR.FullName(unit)                  -- nil while secret
end

-- Called twice a second while the panel is open: finds the one unit without building the whole roster
-- Whether a message's sender (CHAT_MSG_ADDON gives "Name-Realm", or "Name") is this unit
local function NameIs(name, sender)
    return name ~= nil and (sender == name or sender:sub(1, #name + 1) == name .. "-")
end
local function SenderIs(unit, sender)
    return NameIs(PR.FullName(unit), sender) or NameIs(PR.DisplayName(unit), sender)
end

-- The group member who sent a message: by the last 8 characters of their GUID, and by the sender's name too when two
-- members share those (players from two realms). nil for someone not in the group. Names are compared only then, so
-- an ordinary message makes no garbage.
local function EndsWith(g, id) return #g >= 8 and g:find(id, #g - 7, true) == #g - 7 end

function PR.SenderGUID(id, sender)
    if not id then return end
    local units, n = GroupUnits()
    local found, count = nil, 0
    for i = 1, n do
        local g = UnitGUID(units[i])
        if g and not Secret(g) and EndsWith(g, id) then found, count = found or g, count + 1 end
    end
    if count <= 1 or not sender then return count == 1 and found or nil end
    for i = 1, n do
        local g = UnitGUID(units[i])
        if g and not Secret(g) and EndsWith(g, id) and SenderIs(units[i], sender) then return g end
    end
end

function PR.UnitForGUID(guid)
    local units, n = GroupUnits()
    for i = 1, n do
        local unit = units[i]
        local g = UnitGUID(unit)
        if g == guid and not Secret(g) then return unit, Member(unit, guid) end
    end
end
