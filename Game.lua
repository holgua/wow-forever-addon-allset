-- AllSet: what the game shows about any group member, written into the cache as local rows (Cache.lua).
-- The only file that reads a member's class, level, role, zone, distance and status from the game.
-- Written on every roster scan (join, leave, online, offline), on flag events for that member, and twice a
-- second for the one player whose overlay or debug panel is open, right before it redraws.
local _, ns = ...
local PR = ns.PR
local Secret = PR.Secret

local function Flag(fn, unit)
    if not fn then return false end
    local v = fn(unit)
    if Secret(v) then return false end
    return v and true or false
end

local function Zone(unit)
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit(unit)
    if not mapID or Secret(mapID) then return nil end
    local info = C_Map.GetMapInfo(mapID)
    local where = info and info.name
    if not where or Secret(where) or where == "" then return nil end
    return where
end

-- true or false when the game measured the distance, nil when it didn't (yourself, or it wouldn't say).
-- Not UnitInRange: on Forever (like Midnight) it always returns secret values to add-ons
-- (SecretReturns in the game's API documentation), so it could never say "within 40 yd".
local NEAR = 40 * 40
local function Near(unit)
    if not UnitDistanceSquared or (UnitIsUnit and UnitIsUnit(unit, "player")) then return nil end
    local d, checked = UnitDistanceSquared(unit)
    if Secret(d) or Secret(checked) or not checked or type(d) ~= "number" then return nil end
    return d <= NEAR
end

local function Status(unit)
    if not PR.IsOnline(unit) then return "offline" end
    if Flag(UnitIsGhost, unit) then return "ghost" end
    if Flag(UnitIsDead, unit) then return "dead" end
    if Flag(UnitIsAFK, unit) then return "afk" end
    if Flag(UnitIsDND, unit) then return "dnd" end
    return "online"
end

-- The member's unit now: the one cached at the last roster scan, or found again if the group was reordered
local function UnitOf(guid)
    local unit = PR.Get(guid, "game.unit")
    if unit and UnitGUID(unit) == guid then return unit end
    return PR.UnitForGUID(guid)
end

-- Read everything the game shows about one member into the cache. Returns false when they aren't in the group.
function PR.RefreshGameRows(guid, unit)
    unit = unit or UnitOf(guid)
    if not unit then return false end
    local put = PR.Put
    put(guid, "game.guid", guid, "local")
    put(guid, "game.unit", unit, "local")
    put(guid, "game.name", PR.FullName(unit), "local")
    put(guid, "game.displayName", PR.DisplayName(unit), "local")
    local class, classFile = UnitClass(unit)
    put(guid, "game.class", class, "local")
    put(guid, "game.classFile", classFile, "local")
    local level = UnitLevel(unit)
    put(guid, "game.level", (level and not Secret(level) and level > 0) and level or nil, "local")
    put(guid, "game.role", UnitGroupRolesAssigned and UnitGroupRolesAssigned(unit) or nil, "local")
    local status = Status(unit)
    local zone = status ~= "offline" and Zone(unit) or nil
    put(guid, "game.zone", zone, "local")
    local near = nil
    if zone ~= nil then near = Near(unit) end
    put(guid, "game.near", near, "local")
    put(guid, "game.status", status, "local")
    return true
end

-- A flag event (AFK, DND, dead, ghost) for one unit: only its status
function PR.RefreshGameStatus(unit)
    local guid = unit and UnitGUID(unit)
    if not guid or Secret(guid) or not PR.players[guid] then return end
    PR.Put(guid, "game.status", Status(unit), "local")
end

-- What the game shows about a member, from the cache. No formatting: display does that.
--   zone (name or nil), near (within 40 yd: true, false, or nil when unknown),
--   status ("offline" | "ghost" | "dead" | "afk" | "dnd" | "online"),
--   offlineFor (seconds, or nil when unknown), level (or nil), class (localized), role ("TANK" ...)
local game = {}             -- reused: the overlay asks twice a second and must not make garbage
function PR.GameState(guid)
    local get = PR.Get
    game.zone = get(guid, "game.zone")
    game.near = get(guid, "game.near")
    game.status = get(guid, "game.status")
    local since = get(guid, "game.offlineSince")
    game.offlineFor = (game.status == "offline" and since) and (GetTime() - since) or nil
    game.level = get(guid, "game.level")
    game.class = get(guid, "game.class")
    game.role = get(guid, "game.role")
    return game
end
