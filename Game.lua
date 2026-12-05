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
    -- "Alliance" or "Horde", for the weapon masters in the details panel's Weapon skills tooltip; nil otherwise
    local faction = UnitFactionGroup and Known(UnitFactionGroup(unit))
    Put(guid, "game.faction", (faction == "Alliance" or faction == "Horde") and faction or (faction == KEEP and KEEP or nil))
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
    -- the most health and mana the member has, for the details panel's potion tooltips ("Each heals at least 10% of
    -- full health (94)"); no mana is nil
    local health = UnitHealthMax and Known(UnitHealthMax(unit))
    Put(guid, "game.healthMax", health == KEEP and KEEP or (type(health) == "number" and health > 0 and health or nil))
    local mana = UnitPowerMax and Known(UnitPowerMax(unit, Enum and Enum.PowerType and Enum.PowerType.Mana or 0))
    Put(guid, "game.manaMax", mana == KEEP and KEEP or (type(mana) == "number" and mana > 0 and mana or nil))
    return true
end

-- The names of the items in a member's equipment row, and of the bags, food, drinks and potions in their bagList and
-- foodList rows and of everything in their bagContents row once fetched (the details panel's tooltips, the bag
-- window), as this client's game knows them: game.itemNames = { [item ID] = name }, for those items now, and with
-- them, by item ID, their quality (0 Poor to 7 Heirloom, for the colour of the name, game.itemQualities), the level
-- they require (0 for none, game.itemRequiredLevels) and their icon (a file ID, game.itemIcons), all from
-- C_Item.GetItemInfo, and where it is worn (the equip location, "INVTYPE_2HWEAPON", game.itemEquipLocs, from
-- C_Item.GetItemInfoInstant: an empty off hand next to a two-hander can't be filled). Names don't change, so the
-- game is asked only for an ID that has none yet (and to load it when it hasn't), and the cache is written only when
-- a name is added or an item is gone.
-- Read for the player whose panel is open, right before it redraws.
local itemIDs = {}          -- reused: the item IDs in the rows, [id] = true
local NONE = {}
local function Held(guid, item)
    local row = PR.Row(guid, item)                              -- the row held, even while a newer one is on its way
    return type(row) == "table" and row or nil
end
function PR.RefreshItemNames(guid)
    for id in pairs(itemIDs) do itemIDs[id] = nil end
    local any = false
    local row = Held(guid, "equipment")
    if row and row.slots then
        for _, s in pairs(row.slots) do if s.itemID then itemIDs[s.itemID] = true; any = true end end
    end
    local bags = Held(guid, "bagList")
    for _, b in ipairs(bags and bags.bags or NONE) do
        if b.itemID and b.itemID > 0 then itemIDs[b.itemID] = true; any = true end
    end
    local contents = Held(guid, "bagContents")
    for _, b in ipairs(contents and contents.bags or NONE) do
        if b.itemID and b.itemID > 0 then itemIDs[b.itemID] = true; any = true end
        for _, it in pairs(b.slots) do if it.itemID then itemIDs[it.itemID] = true; any = true end end
    end
    local food = Held(guid, "foodList")
    for _, it in ipairs(food and food.items or NONE) do itemIDs[it.itemID] = true; any = true end
    local names = PR.Get(guid, "game.itemNames")
    if not any and not names then return end
    local missing, gone = false, false
    -- An item without a name is a change only once the game has it (asked to load it meanwhile): nothing is made while
    -- it hasn't, as an item that never loads would otherwise cost new tables on every redraw
    for id in pairs(itemIDs) do
        if not (names and names[id]) and C_Item and C_Item.GetItemInfo then
            local name = C_Item.GetItemInfo(id)
            if type(name) == "string" and not Secret(name) and name ~= "" then missing = true
            elseif C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
        end
    end
    for id in pairs(names or NONE) do if not itemIDs[id] then gone = true end end
    if not (missing or gone) then return end
    local quals, reqs, icons = PR.Get(guid, "game.itemQualities"), PR.Get(guid, "game.itemRequiredLevels"),
                               PR.Get(guid, "game.itemIcons")
    local locs = PR.Get(guid, "game.itemEquipLocs")
    local new, newQ, newR, newI, newE, added = {}, {}, {}, {}, {}, false
    local function Number(v) return type(v) == "number" and not Secret(v) and v or nil end
    for id in pairs(itemIDs) do
        local name, q, req, icon = names and names[id], quals and quals[id], reqs and reqs[id], icons and icons[id]
        local loc = locs and locs[id]
        if not loc and C_Item and C_Item.GetItemInfoInstant then
            loc = select(4, C_Item.GetItemInfoInstant(id))
        end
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
        newE[id] = type(loc) == "string" and not Secret(loc) and loc ~= "" and loc or nil
    end
    if added or gone then
        Put(guid, "game.itemNames", new)
        Put(guid, "game.itemQualities", newQ)
        Put(guid, "game.itemRequiredLevels", newR)
        Put(guid, "game.itemEquipLocs", newE)
        Put(guid, "game.itemIcons", newI)
    end
end

-- The icons of the talents in a member's talents row once fetched (the talent window), as this client's game knows
-- them: game.spellIcons = { [spell ID] = file ID }, from C_Spell.GetSpellTexture, for any class's spell. The game is
-- asked only for a spell without an icon yet (and to load it when it hasn't one); the cache is written only when an
-- icon is added or a talent is gone. Read for the player whose talent window is open, right before it redraws.
local spellIDs = {}         -- reused: the spell IDs in the row, [id] = true
function PR.RefreshSpellIcons(guid)
    for id in pairs(spellIDs) do spellIDs[id] = nil end
    local row = Held(guid, "talents")
    for _, tree in ipairs(row and row.trees or NONE) do
        for _, t in ipairs(tree.talents) do if t.spellID then spellIDs[t.spellID] = true end end
    end
    local icons = PR.Get(guid, "game.spellIcons")
    if not next(spellIDs) and not icons then return end
    local get = C_Spell and C_Spell.GetSpellTexture
    local added, gone = false, false
    for id in pairs(spellIDs) do
        if not (icons and icons[id]) and get then
            local icon = get(id)
            if (type(icon) == "number" or type(icon) == "string") and not Secret(icon) then added = true
            elseif C_Spell.RequestLoadSpellData then C_Spell.RequestLoadSpellData(id) end
        end
    end
    for id in pairs(icons or NONE) do if not spellIDs[id] then gone = true end end
    if not (added or gone) then return end
    local new = {}
    for id in pairs(spellIDs) do
        local icon = icons and icons[id]
        if not icon and get then
            icon = get(id)
            if not ((type(icon) == "number" or type(icon) == "string") and not Secret(icon)) then icon = nil end
        end
        new[id] = icon
    end
    Put(guid, "game.spellIcons", new)
end

-- A flag event (AFK, DND, dead, ghost) for one unit: only its status
function PR.RefreshGameStatus(unit)
    local guid = unit and UnitGUID(unit)
    if not guid or Secret(guid) or not PR.HasPlayer(guid) then return false end
    return PR.Put(guid, "game.status", Status(unit), "local")    -- true when it changed
end

-- What the game shows about a member, from the cache. No formatting: display does that.
--   zone (name or nil),
--   status ("offline" | "ghost" | "dead" | "afk" | "dnd" | "online"),
--   level (or nil), class (localized), role ("TANK" ...)
local game = {}             -- reused: the panel asks twice a second and must not make garbage
function PR.GameState(guid)
    local get = PR.Get
    game.zone = get(guid, "game.zone")
    game.status = get(guid, "game.status")
    game.level = get(guid, "game.level")
    game.class = get(guid, "game.class")
    game.role = get(guid, "game.role")
    return game
end

-- What a panel shows about a member, read from the game into the cache right before it looks (review PR 5, 5 Dec
-- 2026: called by the details and debug panels' update, no longer by TreePanel.lua itself). false: not in the group.
function PR.RefreshMember(guid)
    if not PR.RefreshGameRows(guid) then return false end
    PR.RefreshItemNames(guid)
    return true
end
