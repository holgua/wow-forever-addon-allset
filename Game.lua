-- Layer: game
-- AllSet: what the game shows about any group member, written into the cache as local rows (Cache.lua).
-- The only file that reads a member's class, level, role, zone and status from the game, and the names and facts of
-- the items in their rows.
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
    local mapID = PR.GameAPI.GetBestMapForUnit and PR.GameAPI.GetBestMapForUnit(unit)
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
    if Flag(PR.GameAPI.UnitIsGhost, unit) then return "ghost" end
    if Flag(PR.GameAPI.UnitIsDead, unit) then return "dead" end
    if Flag(PR.GameAPI.UnitIsAFK, unit) then return "afk" end
    if Flag(PR.GameAPI.UnitIsDND, unit) then return "dnd" end
    return "online"
end

-- The member's unit now: the one cached at the last roster scan, or found again if the group was reordered
local function UnitOf(guid)
    local unit = PR.Get(guid, "game.unit")
    local g = unit and PR.GameAPI.UnitGUID(unit)
    if not Secret(g) and g == guid then return unit end
    return PR.UnitForGUID(guid)
end

local function Put(guid, key, value)
    if value ~= KEEP then PR.Put(guid, key, value, "local") end
end
local function Known(v) if Secret(v) then return KEEP end return v end

-- Read everything the game shows about one member into the cache. Returns false when they aren't in the group.

function PR.RefreshGameRows(guid, unit)
    unit = unit or UnitOf(guid)
    if not unit then
        -- The game hides some members' GUIDs in a fight (an encounter): this one can't be found, which isn't gone. A
        -- player the cache holds stays, as the roster scan keeps them (Core.lua); the panels showing them stay open
        -- and go on when the GUIDs are readable again (10 Dec 2026: an open details panel closed itself in a fight).
        if PR.HasPlayer(guid) then
            local _, complete = PR.Roster()
            if not complete then return true end
        end
        return false
    end
    Put(guid, "game.unit", unit)
    Put(guid, "game.name", PR.FullName(unit) or KEEP)
    Put(guid, "game.displayName", PR.DisplayName(unit) or KEEP)
    local class, classFile = PR.GameAPI.UnitClass(unit)
    Put(guid, "game.class", Known(class))
    Put(guid, "game.classFile", Known(classFile))
    -- "Alliance" or "Horde", for the weapon masters in the details panel's Weapon skills tooltip; nil otherwise
    local faction = PR.GameAPI.UnitFactionGroup and Known(PR.GameAPI.UnitFactionGroup(unit))
    Put(guid, "game.faction", (faction == "Alliance" or faction == "Horde") and faction or (faction == KEEP and KEEP or nil))
    local level = Known(PR.GameAPI.UnitLevel(unit))
    if level ~= KEEP and not (level and level > 0) then level = nil end
    Put(guid, "game.level", level)
    Put(guid, "game.role", PR.GameAPI.UnitGroupRolesAssigned and Known(PR.GameAPI.UnitGroupRolesAssigned(unit)) or nil)
    local status = Status(unit)
    local zone = status ~= "offline" and Zone(unit) or nil
    Put(guid, "game.zone", zone)
    Put(guid, "game.status", status)
    -- whether this client's game draws the member's character now (near enough, in the same zone): the 3D model in
    -- the details panel, else the class crest
    Put(guid, "game.visible", status ~= "offline" and Flag(PR.GameAPI.UnitIsVisible, unit))
    -- the most health and mana the member has, for the details panel's potion tooltips ("Each heals at least 10% of
    -- full health (94)"); no mana is nil
    local health = PR.GameAPI.UnitHealthMax and Known(PR.GameAPI.UnitHealthMax(unit))
    Put(guid, "game.healthMax", health == KEEP and KEEP or (type(health) == "number" and health > 0 and health or nil))
    local mana = PR.GameAPI.UnitPowerMax and Known(PR.GameAPI.UnitPowerMax(unit, Enum and Enum.PowerType and Enum.PowerType.Mana or 0))
    Put(guid, "game.manaMax", mana == KEEP and KEEP or (type(mana) == "number" and mana > 0 and mana or nil))
    -- whether the game hides them now (secret, in combat or an encounter): a potion's tooltip says "Unknown in combat"
    -- where it would name its share of a maximum this client never got (Hover.lua, the one hover, 13 Dec 2026)
    Put(guid, "game.maximaHidden", (health == KEEP or mana == KEEP) or nil)
    -- this player's own durability, exact (the group gets it in 5% steps: the durability row, Equipment.lua); text, so
    -- that an unchanged one is no change
    if unit == "player" then
        Put(guid, "game.durability", PR.OwnDurabilityText() or nil)
        -- where you stand, for the party panel's place filters (Holger, 10 Dec 2026: "other continent" and "other
        -- zones" are seen from the player looking at the panel): your zone's map (a dungeon's: the zone of its
        -- entrance) and its continent; kept while the game keeps them secret
        local mapID = status ~= "offline" and PR.GameAPI.GetBestMapForUnit and PR.GameAPI.GetBestMapForUnit(unit)
        if Secret(mapID) then
            Put(guid, "game.mapID", KEEP); Put(guid, "game.continent", KEEP)
        else
            local here, continent = PR.MapPlace(mapID)
            Put(guid, "game.mapID", here)
            Put(guid, "game.continent", continent)
        end
    end
    return true
end

-- A map's place: its zone (the map itself, or the zone above it: a dungeon's entrance zone, a city's floor's city) and
-- its continent, map IDs from C_Map's parents; nil for what the game doesn't say
local CONTINENT_MAP, ZONE_MAP = 2, 3      -- Enum.UIMapType.Continent and .Zone
local function MapInfo(id)
    local info = type(id) == "number" and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(id)
    if type(info) ~= "table" or Secret(info.mapType) then return nil end
    return info
end
function PR.MapPlace(mapID)
    local info = MapInfo(mapID)
    if not info then return nil, nil end
    local zone, continent
    local id, steps = mapID, 0
    while info and steps < 10 do
        if not zone and info.mapType == ZONE_MAP then zone = id end
        if info.mapType == CONTINENT_MAP then continent = id; break end
        id = info.parentMapID
        info = MapInfo(id)
        steps = steps + 1
    end
    return zone or mapID, continent
end

-- Where the game's party frames put every member (PR.FrameOrder, Roster.lua): 1 first. Read at a roster scan, which
-- also follows a role change and a change of the frames' Sort By setting; the details panel's side tabs sort by it.
function PR.RefreshFrameOrder()
    local order = PR.FrameOrder()
    for i = 1, #order do Put(order[i], "game.frameOrder", i) end
end

-- The items in a member's equipment row, and the bags, food, drinks and potions in their bagList and foodList rows and
-- everything in their bagContents row once fetched (the details panel's tooltips, the bag window), as this client's
-- game knows them: game.items = { [item ID] = { name, quality, requiredLevel, icon, equipLoc } }, for those items now.
-- name, quality (0 Poor to 7 Heirloom, for the colour of the name), requiredLevel (0 for none) and icon (a file ID)
-- from C_Item.GetItemInfo; equipLoc where it is worn ("INVTYPE_2HWEAPON", from C_Item.GetItemInfoInstant: an empty
-- off hand next to a two-hander can't be filled; known before the rest is loaded). Names don't
-- change, so the game is asked only for an ID that has none yet (and to load it when it hasn't), and the cache is
-- written only when an item is added or gone: a new map then, never an edited one.
-- Read for the player whose panel is open, right before it redraws.
local ids = {}              -- reused: the IDs in the rows a refresh reads, [id] = true (refreshes never nest)
local function ClearIDs() for id in pairs(ids) do ids[id] = nil end end
local NONE = {}
local function Held(guid, item)
    local row = PR.Row(guid, item)                              -- the row held, even while a newer one is on its way
    return type(row) == "table" and row or nil
end
local function Number(v) return type(v) == "number" and not Secret(v) and v or nil end
local function Name(v) return type(v) == "string" and not Secret(v) and v ~= "" and v or nil end
local function Icon(v) return (type(v) == "number" or type(v) == "string") and not Secret(v) and v or nil end
-- One item's facts from the game; only equipLoc (or nil) while it hasn't loaded the rest (asked to load them meanwhile)
local function ReadItem(id)
    local loc = C_Item and C_Item.GetItemInfoInstant and Name(select(4, C_Item.GetItemInfoInstant(id)))
    local name, quality, requiredLevel, icon, _
    if C_Item and C_Item.GetItemInfo then
        name, _, quality, _, requiredLevel, _, _, _, _, icon = C_Item.GetItemInfo(id)
    end
    name = Name(name)
    if not name then
        if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
        return loc and { equipLoc = loc } or nil
    end
    return { name = name, quality = Number(quality), requiredLevel = Number(requiredLevel),
             icon = Icon(icon),
             equipLoc = loc }
end
function PR.RefreshItemNames(guid)
    ClearIDs()
    local any = false
    local row = Held(guid, "equipment")
    if row and row.slots then
        for _, s in pairs(row.slots) do if s.itemID then ids[s.itemID] = true; any = true end end
    end
    local bags = Held(guid, "bagList")
    for _, b in ipairs(bags and bags.bags or NONE) do
        if b.itemID and b.itemID > 0 then ids[b.itemID] = true; any = true end
    end
    local contents = Held(guid, "bagContents")
    for _, b in ipairs(contents and contents.bags or NONE) do
        if b.itemID and b.itemID > 0 then ids[b.itemID] = true; any = true end
        for _, it in pairs(b.slots) do if it.itemID then ids[it.itemID] = true; any = true end end
    end
    local food = Held(guid, "foodList")
    for _, it in ipairs(food and food.items or NONE) do ids[it.itemID] = true; any = true end
    -- the class reagent's first item (the party panel's Others icon, 9 Dec 2026)
    local reagent = PR.REAGENTS[PR.Get(guid, "game.classFile") or ""]
    if reagent and reagent.counts then ids[reagent.counts[1].item] = true; any = true end
    local items = PR.Get(guid, "game.items")
    if not any and not items then return end
    local missing, gone = false, false
    -- An item the game hasn't loaded is a change only once it has (asked to load it meanwhile): nothing is made while
    -- it hasn't, as an item that never loads would otherwise cost new tables on every redraw
    for id in pairs(ids) do
        if not (items and items[id] and items[id].name) and C_Item and C_Item.GetItemInfo then
            if Name(C_Item.GetItemInfo(id)) then missing = true
            elseif C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
        end
    end
    for id in pairs(items or NONE) do if not ids[id] then gone = true end end
    if not (missing or gone) then return end
    local new = {}
    for id in pairs(ids) do
        local old = items and items[id]
        new[id] = old and old.name and old or ReadItem(id)
    end
    Put(guid, "game.items", new)
end

-- A map of the IDs in ids to what this client's game knows of them, cached under key: the game is read (read) only
-- for an ID the map lacks, and asked to load (load, if given) one it doesn't know yet; the cache is written only
-- when an entry is added or an ID is gone.
local found = {}            -- reused: what the game says about the IDs the map lacks, [id] = read(id)
local function RefreshMap(guid, key, read, load)
    local map = PR.Get(guid, key)
    if not next(ids) and not map then return end
    local added, gone = false, false
    for id in pairs(ids) do
        if not (map and map[id]) then
            found[id] = read(id)
            if found[id] then added = true elseif load then load(id) end
        end
    end
    for id in pairs(map or NONE) do if not ids[id] then gone = true end end
    if added or gone then
        local new = {}
        for id in pairs(ids) do new[id] = map and map[id] or found[id] end
        Put(guid, key, new)
    end
    for id in pairs(found) do found[id] = nil end
end
local function LoadSpell(id)
    if C_Spell and C_Spell.RequestLoadSpellData then C_Spell.RequestLoadSpellData(id) end
end

-- The icons of the talents in a member's talents row once fetched (the talent window), as this client's game knows
-- them: game.spellIcons = { [spell ID] = file ID }, from C_Spell.GetSpellTexture, for any class's spell. The game is
-- asked only for a spell without an icon yet (and to load it when it hasn't one); the cache is written only when an
-- icon is added or a talent is gone. Read for the player whose talent window is open, right before it redraws.
local function SpellIcon(id)
    local get = C_Spell and C_Spell.GetSpellTexture
    return get and Icon(get(id)) or nil
end
function PR.RefreshSpellIcons(guid)
    ClearIDs()
    local row = Held(guid, "talents")
    for _, tree in ipairs(row and row.trees or NONE) do
        for _, t in ipairs(tree.talents) do if t.spellID then ids[t.spellID] = true end end
    end
    -- without the game's icons there is nothing to load them for
    RefreshMap(guid, "game.spellIcons", SpellIcon, C_Spell and C_Spell.GetSpellTexture and LoadSpell)
end

-- The trainer spells in a member's spells row once fetched (the Spells to learn tooltip), in this client's language:
-- game.spellNames = { [spell ID] = { name, rank, icon } }, from C_Spell.GetSpellName, C_Spell.GetSpellSubtext (the
-- rank, "Rank 2" or "Rang 2", kept only when it has a number) and C_Spell.GetSpellTexture. Rows carry spell IDs only
-- (8 Dec 2026: Holger's English client showed a German player's spells in German). The game is asked only for a spell
-- without a name yet (and to load it when it doesn't know it: SPELL_DATA_LOAD_RESULT redraws, Core.lua); the cache is
-- written only when a name is added or a spell is gone. Read while the tooltip shows (DetailsPanel.lua).
local function SpellInfo(id)
    local name = C_Spell and C_Spell.GetSpellName and Name(C_Spell.GetSpellName(id))
    if not name then return nil end
    local sub = C_Spell.GetSpellSubtext and Name(C_Spell.GetSpellSubtext(id))
    return { name = name, rank = sub and sub:match("%d") and sub or nil, icon = SpellIcon(id) }
end
function PR.RefreshSpellNames(guid)
    ClearIDs()
    local row = Held(guid, "spells")
    for _, sp in ipairs(row and row.known and row.spells or NONE) do if sp.id then ids[sp.id] = true end end
    -- the spell the class reagent is for ("Reagent for Reincarnation": the party panel's Others tooltip, 9 Dec 2026)
    local reagent = PR.REAGENTS[PR.Get(guid, "game.classFile") or ""]
    if reagent and reagent.counts then ids[reagent.counts[1].spells[1]] = true end
    RefreshMap(guid, "game.spellNames", SpellInfo, LoadSpell)
end

-- The names of the tabs of a member's talents row once fetched (the talent window), in this client's language:
-- game.talentNames = { [group ID] = name }, from C_Traits.GetGroupDisplayInfoByTreeID with the tab's tree ID (8 Dec
-- 2026: the row carried only the owner's names). A tab the game doesn't name keeps the owner's (TalentWindow.lua).
-- Written only when a name is added or a tab is gone.
local function TreeNames(trees)
    local get = C_Traits and C_Traits.GetGroupDisplayInfoByTreeID
    local out, asked = {}, {}
    if not get then return out end
    for _, tree in ipairs(trees) do
        if tree.treeID and not asked[tree.treeID] then
            asked[tree.treeID] = true
            local ok, groups = pcall(get, tree.treeID)
            for _, g in ipairs(ok and type(groups) == "table" and groups or NONE) do
                if type(g) == "table" and type(g.groupID) == "number" then out[g.groupID] = Name(g.displayName) end
            end
        end
    end
    return out
end
function PR.RefreshTalentNames(guid)
    local row = Held(guid, "talents")
    local trees = row and row.trees or NONE
    local names = PR.Get(guid, "game.talentNames")
    local missing, gone, groups = false, false, {}
    for _, tree in ipairs(trees) do
        if tree.groupID then
            groups[tree.groupID] = true
            if not (names and names[tree.groupID]) then missing = true end
        end
    end
    for id in pairs(names or NONE) do if not groups[id] then gone = true end end
    if not (missing or gone) then return end
    local read = missing and TreeNames(trees) or NONE
    local new, changed = {}, gone
    for id in pairs(groups) do
        new[id] = names and names[id] or read[id]
        if new[id] and not (names and names[id]) then changed = true end
    end
    if changed then Put(guid, "game.talentNames", new) end
end

-- The titles of the quests in a member's questList row once fetched (the Quest log bar's tooltip), in this client's
-- language: game.questTitles = { [quest ID] = title }, from C_QuestLog.GetTitleForQuestID. Rows carry quest IDs only
-- (Holger, 7 Dec 2026: the same in every language, a German leader reads German titles). The game is asked only for a
-- quest without a title yet (and to load it when it doesn't know it: QUEST_DATA_LOAD_RESULT redraws, Core.lua); the
-- cache is written only when a title is added or a quest is gone. Read while the Quest log bar's tooltip shows (DetailsPanel.lua),
-- not with every redraw.
local function QuestTitle(id)
    local get = C_QuestLog and C_QuestLog.GetTitleForQuestID
    return get and Name(get(id)) or nil
end
local function LoadQuest(id)
    if C_QuestLog and C_QuestLog.RequestLoadQuestByID then C_QuestLog.RequestLoadQuestByID(id) end
end
-- The places of the maps its quests' headers name (the party panel's quest filter, Holger, 10 Dec 2026):
-- game.questPlaces = { [map ID] = { name, zone, continent, zoneName, continentName, dungeon } }, the zone a dungeon's
-- entrance zone (PR.MapPlace), the names in this client's language, dungeon true for a dungeon's map (the quest filter's
-- dungeons, Holger, 20 Dec 2026; a listed dungeon quest's dungeon map too, DungeonData.lua PR.DUNGEONS); and the
-- professions they name: game.professionNames = { [skill line] = name }. Read with the titles.
local function MapName(id)
    local info = MapInfo(id)
    return info and Name(info.name) or nil
end
-- Enum.UIMapType.Dungeon. WoW Forever has no dungeon maps (client 1.60.1, 23 Dec 2026: its 62 maps are the world, the
-- continents, the zones and six old ones): a dungeon quest is known by its ID alone (PR.DUNGEON_OF_QUEST, GameData.lua)
local DUNGEON_MAP = 4
local function QuestPlace(mapID)
    local zone, continent = PR.MapPlace(mapID)
    if not zone then return nil end
    local info = MapInfo(mapID)
    return { name = MapName(mapID), zone = zone, continent = continent, zoneName = MapName(zone),
             continentName = continent and MapName(continent), dungeon = info and info.mapType == DUNGEON_MAP or nil }
end
local function ProfessionName(id)
    local get = C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillDisplayName
    return get and Name(get(id)) or nil
end
function PR.RefreshQuestTitles(guid)
    ClearIDs()
    local row = Held(guid, "questList")
    if row and row.known then
        for _, list in ipairs({ row.ready, row.open, row.turnedIn }) do
            for _, q in ipairs(list) do ids[q.id] = true end
        end
    end
    RefreshMap(guid, "game.questTitles", QuestTitle, LoadQuest)
    ClearIDs()
    if row and row.known then
        for _, list in ipairs({ row.ready, row.open }) do
            for _, q in ipairs(list) do
                if q.map then ids[q.map] = true end
                local d = PR.DUNGEON_OF_QUEST[q.id]          -- a listed dungeon quest: its dungeon's name and place
                if d and d.map then ids[d.map] = true end
            end
        end
    end
    RefreshMap(guid, "game.questPlaces", QuestPlace)
    ClearIDs()
    if row and row.known then
        for _, list in ipairs({ row.ready, row.open }) do
            for _, q in ipairs(list) do if q.prof and q.prof > 0 then ids[q.prof] = true end end
        end
    end
    RefreshMap(guid, "game.professionNames", ProfessionName)
end

-- The quest panel (Holger, 11 Dec 2026): what it shows of a quest from this client's own game, read right before it
-- looks, for the quest it shows (id) and the page it draws (page: a decoded questPage row, this player's own or one that
-- came from another player's game). On this player's entry:
--   game.questPage   { id, page, tracked, shareable }: this player's own page of the quest (nil when it isn't in their
--                    log), read once per quest (the game's selection is moved for its text and put back); whether it is
--                    tracked and can be shared, read every time
--   game.questCounts { id, counts = "6/10.2/8", objs = { { have, need } } }: this player's own counts of it, every
--                    time
--   game.rewardItems { [item ID] = { name, quality, icon } }: the page's reward items, named in this client's language
-- A value is written only when it changed.
local function OwnPage(me, id)
    local held = PR.Get(me, "game.questPage")
    local page = held and held.id == id and held.page or nil
    if not PR.QuestInLog(id) then page = nil
    elseif not page then                                  -- read once while the quest is in the log
        local raw = PR.ReadQuestPage(id)
        page = raw and PR.DecodeQuestPage(raw, true) or nil
        if page and not page.known then page = nil end
    end
    local tracked, shareable = page and PR.QuestTracked(id) or nil, page and PR.QuestShareable(id) or false
    if not (held and held.id == id and held.page == page and held.tracked == tracked and held.shareable == shareable) then
        Put(me, "game.questPage", { id = id, page = page, tracked = tracked, shareable = shareable })
    end
    return page
end
-- An item as the game names it; nil until it has loaded it (an equippable one has its slot at once, its name later)
local function NamedItem(id)
    local item = ReadItem(id)
    return item and item.name and item or nil
end
local function LoadItem(id)
    if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
end
function PR.RefreshQuestPage(id, page)
    local me = PR.myGUID
    if not (me and id) then return end
    local own = OwnPage(me, id)
    local counts = own and PR.OwnQuestCounts(id) or nil
    local held = PR.Get(me, "game.questCounts")
    if not (held and held.id == id and held.counts == counts) then
        local decoded = counts and PR.DecodeQuestCounts(id .. ":" .. counts .. ",") or nil
        Put(me, "game.questCounts", { id = id, counts = counts,
                                      objs = decoded and decoded.known and decoded.quests[id] or nil })
    end
    page = own or page
    ClearIDs()
    if page then
        for _, list in ipairs({ page.choices, page.rewards }) do
            for _, it in ipairs(list) do ids[it.id] = true end
        end
    end
    RefreshMap(me, "game.rewardItems", NamedItem, LoadItem)
end

-- The Dungeons tab's side panel (Holger, 23 Dec 2026): what this client's game calls the quests listed there (quests: { {
-- id } }), and the boss window's drops (drops: { { item ID } }), on this player's own entry:
--   game.dungeonQuests { [quest ID] = title }
--   game.dungeonItems  { [item ID] = { name, quality, icon, slot, use } }: slot in the game's words: a weapon's and a shield's
--                      kind ("Two-Handed Swords", "Shields"), armour's place and material ("Legs Leather"), else the place
--                      ("Finger", a cloak's "Back"); nil for what isn't worn; use: who can (PR.ItemUse, GameData.lua)
local WEAPON, ARMOUR, MATERIALS, SHIELD = 2, 4, 4, 6         -- the game's item classes; cloth to plate are armour's 1 to 4
local function SlotWords(id)
    local get = C_Item and C_Item.GetItemInfoInstant
    if not get then return nil end
    local _, _, kind, loc, _, class, sub = get(id)
    kind, loc = Name(kind), Name(loc)
    local place = loc and loc ~= "" and Name(_G[loc]) or nil
    if class == WEAPON or (class == ARMOUR and sub == SHIELD) then return kind end
    local material = class == ARMOUR and loc ~= "INVTYPE_CLOAK" and Number(sub) and sub >= 1 and sub <= MATERIALS
    if material and place and kind then return place .. " " .. kind end
    return place
end
local function DropItem(id)
    local item = NamedItem(id)
    if item then
        item.slot = SlotWords(id)
        local get = C_Item and C_Item.GetItemInfoInstant
        if get then
            local _, _, _, loc, _, class, sub = get(id)
            item.use = PR.ItemUse(Number(class), Number(sub), Name(loc))
        end
    end
    return item
end
function PR.RefreshDungeonNames(quests)
    local me = PR.myGUID
    if not me then return end
    ClearIDs()
    for _, q in ipairs(quests) do ids[q.id] = true end
    RefreshMap(me, "game.dungeonQuests", QuestTitle, LoadQuest)
end
function PR.RefreshDropNames(drops)
    local me = PR.myGUID
    if not me then return end
    ClearIDs()
    for _, d in ipairs(drops) do ids[d[1]] = true end
    RefreshMap(me, "game.dungeonItems", DropItem, LoadItem)
end

-- A flag event (AFK, DND, dead, ghost) for one unit: only its status
function PR.RefreshGameStatus(unit)
    local guid = unit and PR.GameAPI.UnitGUID(unit)
    if not guid or Secret(guid) or not PR.HasPlayer(guid) then return false end
    return PR.Put(guid, "game.status", Status(unit), "local")    -- true when it changed
end

-- What a panel shows about a member, read from the game into the cache right before it looks (review PR 5, 5 Dec
-- 2026: called by the details panel's update, no longer by TreePanel.lua itself). false: not in the group.
function PR.RefreshMember(guid)
    if not PR.RefreshGameRows(guid) then return false end
    PR.RefreshItemNames(guid)
    return true
end
