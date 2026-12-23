-- Layer: game
-- AllSet: the group as the game shows it: who is in it, in group order, online or not, their names, the leader, who
-- sent a message and a player's unit. Moved here from Core.lua (layers review F2, 7 Dec 2026); the network layer asks
-- it who sent a message (PR.SenderGUID) and for a player's unit (PR.UnitForGUID).
local _, ns = ...
local PR = ns.PR
local Secret = PR.Secret

function PR.IsLeader() return PR.GameAPI.UnitIsGroupLeader and PR.GameAPI.UnitIsGroupLeader("player") or false end

function PR.IsOnline(unit)
    local c = PR.GameAPI.UnitIsConnected(unit)
    if Secret(c) then return true end
    return c and true or false
end

-- The unit ids of the group, built once: { "raid1" ... "raid40" } or { "player", "party1" ... "party4" }
local RAID_UNITS, PARTY_UNITS = {}, { "player" }
for i = 1, 40 do RAID_UNITS[i] = "raid" .. i end
for i = 1, 4 do PARTY_UNITS[i + 1] = "party" .. i end
local function GroupUnits()
    if PR.GameAPI.IsInRaid and PR.GameAPI.IsInRaid() then return RAID_UNITS, math.min(40, PR.GameAPI.GetNumGroupMembers() or 0) end
    return PARTY_UNITS, math.min(5, 1 + (PR.GameAPI.GetNumSubgroupMembers and PR.GameAPI.GetNumSubgroupMembers() or 0))
end

local function Member(unit, guid)
    return { unit = unit, guid = guid, name = PR.FullName(unit) }
end

-- Group members in group order: { unit, guid, name }. Second value: false when the game kept a member's GUID
-- secret (an encounter), so that someone is missing from the list who is still in the group.
function PR.Roster()
    local units, n = GroupUnits()
    local roster, complete = {}, true
    for i = 1, n do
        local unit = units[i]
        if PR.GameAPI.UnitExists(unit) then
            local guid = PR.GameAPI.UnitGUID(unit)
            if guid and not Secret(guid) then roster[#roster + 1] = Member(unit, guid) else complete = false end
        end
    end
    return roster, complete
end

-- How the game's raid-style party frames sort the party: its Edit Mode "Sort By" setting for party frames (Role or
-- Group). "role", "group", or nil when this client doesn't say (no Edit Mode, no such setting, not a number). The
-- layout is the active one, asked of Edit Mode itself (GetActiveLayoutInfo), else found in the account's layouts after
-- the game's two presets. Read in a pcall: a client that words it differently only leaves the order to the game's party
-- order (to be checked in game, docs/TESTING.md).
local function SettingOf(layout)
    local E = Enum
    local sys, idx, set = E and E.EditModeSystem, E and E.EditModeUnitFrameSystemIndices, E and E.EditModeUnitFrameSetting
    if not (layout and layout.systems and sys and idx and set and sys.UnitFrame and idx.Party and set.SortPlayersBy) then return end
    for _, s in ipairs(layout.systems) do
        if s.system == sys.UnitFrame and s.systemIndex == idx.Party then
            for _, v in ipairs(s.settings or {}) do
                if v.setting == set.SortPlayersBy then return v.value end
            end
        end
    end
end
local function ActiveLayout()
    if EditModeManagerFrame and EditModeManagerFrame.GetActiveLayoutInfo then return EditModeManagerFrame:GetActiveLayoutInfo() end
    local all = C_EditMode and C_EditMode.GetLayouts and C_EditMode.GetLayouts()
    if all and all.layouts and all.activeLayout then return all.layouts[all.activeLayout - 2] end
end
function PR.FrameSortBy()
    local ok, value = pcall(function() return SettingOf(ActiveLayout()) end)
    local by = Enum and Enum.SortPlayersBy
    if not (ok and by and type(value) == "number") then return nil end
    if value == by.Role then return "role" end
    if value == by.Group then return "group" end
end

-- The party in the order the game's raid-style party frames show it: a list of GUIDs. Sort By Role: tanks, healers,
-- then damage (no role last), ties in the game's order; Sort By Group, or a setting this client doesn't say: the
-- game's party order, you first. A raid keeps the game's order. The details panel's side tabs follow it.
local function Known(v) if Secret(v) then return "NONE" end return v end
local RANK = { TANK = 1, HEALER = 2, DAMAGER = 3 }
function PR.FrameOrder()
    local roster = PR.Roster()
    local byRole = not (PR.GameAPI.IsInRaid and PR.GameAPI.IsInRaid()) and PR.FrameSortBy() == "role"
    local rank = {}
    for i, m in ipairs(roster) do
        rank[m.guid] = byRole and RANK[Known(PR.GameAPI.UnitGroupRolesAssigned(m.unit))] or 4
        roster[i] = m.guid
    end
    if byRole then
        local place = {}
        for i, g in ipairs(roster) do place[g] = i end
        table.sort(roster, function(a, b)
            if rank[a] ~= rank[b] then return rank[a] < rank[b] end
            return place[a] < place[b]
        end)
    end
    return roster
end

-- The name for whispers, "Name" or "Name-Realm"; nil while the game keeps it secret
function PR.FullName(unit)
    local name, realm = PR.GameAPI.UnitName(unit)
    if not name or Secret(name) then return nil end
    if realm and not Secret(realm) and realm ~= "" then return name .. "-" .. realm end
    return name
end

-- The name as the game's own unit frames show it (GetUnitName with the realm, as raid frames use it): "Thorlas
-- Verringtan". PR.FullName is the name for whispers, built from UnitName's two values; on Forever the second one is the
-- last name, not a realm, so it is "Thorlas-Verringtan", and a whisper to that arrives (in game, 6 Dec 2026).
function PR.DisplayName(unit)
    local name = PR.GameAPI.GetUnitName and PR.GameAPI.GetUnitName(unit, true)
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
-- members share those (players from two realms). nil for someone not in the group, and for a message whose sender's
-- name is another member's and not that player's: only a player's own AllSet speaks for them. A name that is nobody's
-- in the group (the game words it another way, or hasn't loaded it) decides nothing. A player's sender name is
-- compared once, so an ordinary message makes no garbage.
local function EndsWith(g, id) return #g >= 8 and g:find(id, #g - 7, true) == #g - 7 end

local senderOf = {}         -- [guid] = the sender's name of their last message, known to be theirs
local function SentByAnother(guid, sender)
    if senderOf[guid] == sender then return false end
    local units, n = GroupUnits()
    local another = false
    for i = 1, n do
        local g = PR.GameAPI.UnitGUID(units[i])
        if g and not Secret(g) and SenderIs(units[i], sender) then
            if g == guid then senderOf[guid] = sender; return false end
            another = true
        end
    end
    return another
end

function PR.SenderGUID(id, sender)
    if not id then return end
    if Secret(sender) then sender = nil end
    local units, n = GroupUnits()
    local found, count = nil, 0
    for i = 1, n do
        local g = PR.GameAPI.UnitGUID(units[i])
        if g and not Secret(g) and EndsWith(g, id) then found, count = found or g, count + 1 end
    end
    if count <= 1 or not sender then
        if count ~= 1 or (sender and SentByAnother(found, sender)) then return nil end
        return found
    end
    for i = 1, n do
        local g = PR.GameAPI.UnitGUID(units[i])
        if g and not Secret(g) and EndsWith(g, id) and SenderIs(units[i], sender) then return g end
    end
end

function PR.UnitForGUID(guid)
    local units, n = GroupUnits()
    for i = 1, n do
        local unit = units[i]
        local g = PR.GameAPI.UnitGUID(unit)
        if not Secret(g) and g == guid then return unit, Member(unit, guid) end
    end
end
