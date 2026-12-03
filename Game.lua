-- AllSet: what the game shows about any group member, written into the cache as local rows (Cache.lua).
-- The only file that reads a member's class, level, role, zone and status from the game, and the names of the items
-- in their equipment row.
-- Written on every roster scan (join, leave, online, offline), on flag events for that member, and twice a
-- second for the one player whose panel is open, right before it redraws. Reading is cheap; only a value that
-- changed is a write (PR.Put), so the cache's write counts say how often the game's view really changes.
local _, ns = ...
local PR = ns.PR
local Secret = PR.Secret

local function Flag(fn, unit)
    if not fn then return false end
    local v = fn(unit)
    if Secret(v) then return false end
    return v and true or false
end

-- A value the game keeps secret (an encounter) leaves the cached one as it is: unknown for now isn't a new value
local KEEP = {}
local function Zone(unit)
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit(unit)
    if Secret(mapID) then return KEEP end
    if not mapID then return nil end
    local info = C_Map.GetMapInfo(mapID)
    local where = info and info.name
    if Secret(where) then return KEEP end
    if not where or where == "" then return nil end
    return where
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

local function Put(guid, key, value)
    if value ~= KEEP then PR.Put(guid, key, value, "local") end
end
local function Known(v) if Secret(v) then return KEEP end return v end

-- Read everything the game shows about one member into the cache. Returns false when they aren't in the group.

function PR.RefreshGameRows(guid, unit)
    unit = unit or UnitOf(guid)
    if not unit then return false end
    Put(guid, "game.unit", unit)
    Put(guid, "game.name", PR.FullName(unit) or KEEP)
    Put(guid, "game.displayName", PR.DisplayName(unit) or KEEP)
    local class, classFile = UnitClass(unit)
    Put(guid, "game.class", Known(class))
    Put(guid, "game.classFile", Known(classFile))
    local level = Known(UnitLevel(unit))
    if level ~= KEEP and not (level and level > 0) then level = nil end
    Put(guid, "game.level", level)
    Put(guid, "game.role", UnitGroupRolesAssigned and Known(UnitGroupRolesAssigned(unit)) or nil)
    local status = Status(unit)
    local zone = status ~= "offline" and Zone(unit) or nil
    Put(guid, "game.zone", zone)
    Put(guid, "game.status", status)
    -- whether this client's game draws the member's character now (near enough, in the same zone): the 3D model in
    -- the details panel, else the class crest
    Put(guid, "game.visible", status ~= "offline" and Flag(UnitIsVisible, unit))
    return true
end

-- The names of the items in a member's equipment row, as this client's game knows them: game.itemNames =
-- { [item ID] = name }, for the items equipped now, and with them, by item ID, their quality (0 Poor to 7 Heirloom,
-- for the colour of the name, game.itemQualities), the level they require (0 for none, game.itemRequiredLevels) and
-- their icon (a file ID, game.itemIcons), all from C_Item.GetItemInfo. Names don't change, so the game
-- is asked only for an ID that has none yet (and to load it when it hasn't), and the cache is written only when a
-- name is added or an item is gone.
-- Read for the player whose panel is open, right before it redraws.
function PR.RefreshItemNames(guid)
    local row = PR.Row(guid, "equipment")
    if not (row and row.slots) then return end
    local names = PR.Get(guid, "game.itemNames")
    local missing, gone = false, false
    for _, s in pairs(row.slots) do
        if s.itemID and not (names and names[s.itemID]) then missing = true end
    end
    if names then
        local equipped = {}
        for _, s in pairs(row.slots) do if s.itemID then equipped[s.itemID] = true end end
        for id in pairs(names) do if not equipped[id] then gone = true end end
    end
    if not (missing or gone) then return end
    local quals, reqs, icons = PR.Get(guid, "game.itemQualities"), PR.Get(guid, "game.itemRequiredLevels"),
                               PR.Get(guid, "game.itemIcons")
    local new, newQ, newR, newI, added = {}, {}, {}, {}, false
    local function Number(v) return type(v) == "number" and not Secret(v) and v or nil end
    for _, s in pairs(row.slots) do
        local id = s.itemID
        if id and not new[id] then
            local name, q, req, icon = names and names[id], quals and quals[id], reqs and reqs[id], icons and icons[id]
            if not name and C_Item and C_Item.GetItemInfo then
                local _
                name, _, q, _, req, _, _, _, _, icon = C_Item.GetItemInfo(id)
                if type(name) ~= "string" or Secret(name) or name == "" then
                    name, q, req, icon = nil, nil, nil, nil
                    if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
                else
                    added = true
                end
            end
            new[id] = name
            newQ[id], newR[id] = Number(q), Number(req)
            newI[id] = (type(icon) == "number" or type(icon) == "string") and not Secret(icon) and icon or nil
        end
    end
    if added or gone then
        Put(guid, "game.itemNames", new)
        Put(guid, "game.itemQualities", newQ)
        Put(guid, "game.itemRequiredLevels", newR)
        Put(guid, "game.itemIcons", newI)
    end
end

-- A flag event (AFK, DND, dead, ghost) for one unit: only its status
function PR.RefreshGameStatus(unit)
    local guid = unit and UnitGUID(unit)
    if not guid or Secret(guid) or not PR.players[guid] then return end
    PR.Put(guid, "game.status", Status(unit), "local")
end

-- What the game shows about a member, from the cache. No formatting: display does that.
--   zone (name or nil),
--   status ("offline" | "ghost" | "dead" | "afk" | "dnd" | "online"),
--   offlineFor (seconds, or nil when unknown), level (or nil), class (localized), role ("TANK" ...)
local game = {}             -- reused: the panel asks twice a second and must not make garbage
function PR.GameState(guid)
    local get = PR.Get
    game.zone = get(guid, "game.zone")
    game.status = get(guid, "game.status")
    local since = get(guid, "game.offlineSince")
    game.offlineFor = (game.status == "offline" and since) and (GetTime() - since) or nil
    game.level = get(guid, "game.level")
    game.class = get(guid, "game.class")
    game.role = get(guid, "game.role")
    return game
end
