-- AllSet: the one place that defines what players send.
--
-- Each item is one row about a player in the group table: its value and a fingerprint of that value.
-- A player's AllSet reads its own rows from its own client and is the only one that writes them.
-- Every other client keeps the fingerprints it hears and asks for a row only when it shows something
-- (Cache.lua). If something isn't in this table, AllSet doesn't send it.
--   name    the row's name on the wire
--   what    what the row holds, in words
--   read    function() -> the encoded value, read on this client only
--   decode  function(value) -> what the rules and the overlay use
--   inline  true: the value is so short that it travels in place of a fingerprint (answers, hellos and
--           F messages carry "name=value"), so it is never asked for. Only letters, digits, "_" and "-",
--           at most 8 characters
--   frequent true: the value changes all the time (bags with every loot, durability with every death). Read
--           again right before every answer and check, announced in an F message at most every 30 s (Core.lua), and a change neither
--           brings a faded badge back nor writes a chat line (Cache.lua)
local _, ns = ...
local PR = ns.PR

local function API(name) return (C_AddOns and C_AddOns[name]) or _G[name] end

-- Every installed add-on as "folder:letter", in the game's order: "BugSack:L,Details:O,Questie:V".
-- Letters as PR.ADDON_STATES (L loaded, O disabled, V out of date, D/B dependency missing/disabled,
-- E can't load). Folder names with "," ":" or ";" are left out: they can't be told apart on the wire.
local function ReadAddOns()
    local num, getInfo = API("GetNumAddOns"), API("GetAddOnInfo")
    if not (num and getInfo) then return "" end
    local parts = {}
    for i = 1, num() do
        local folder = getInfo(i)
        if type(folder) == "string" and folder ~= "" and not folder:find("[,:;]") then
            parts[#parts + 1] = folder .. ":" .. PR.AddOnState(folder)
        end
    end
    return table.concat(parts, ",")
end

-- { list = { { folder, letter }, ... }, byName = { [folder:lower()] = letter }, loaded = n }
local function DecodeAddOns(value)
    local list, byName, loaded = {}, {}, 0
    for folder, letter in (value or ""):gmatch("([^,:]+):(%a)") do
        list[#list + 1] = { folder = folder, letter = letter }
        byName[folder:lower()] = letter
        if letter == "L" then loaded = loaded + 1 end
    end
    return { list = list, byName = byName, loaded = loaded }
end

-- Unspent talent points, from the game's talent system: "0", "2", or "unknown" when the game doesn't say.
-- WoW Forever has C_ClassTalents and C_Traits (checked in game on 2 Dec 2026: quantity is the unspent
-- points, maxQuantity is level - 9); it has no GetTalentTabInfo and no UnitCharacterPoints.
local function ReadUnspentTalentPoints()
    local ct, tr = C_ClassTalents, C_Traits
    local config = ct and ct.GetActiveConfigID and ct.GetActiveConfigID()
    local info = config and tr and tr.GetConfigInfo and tr.GetConfigInfo(config)
    if not (info and info.treeIDs and tr.GetTreeCurrencyInfo) then return "unknown" end
    local total, found = 0, false
    for _, treeID in ipairs(info.treeIDs) do
        for _, c in ipairs(tr.GetTreeCurrencyInfo(config, treeID, false) or {}) do
            if type(c.quantity) == "number" and not PR.Secret(c.quantity) then
                total, found = total + c.quantity, true
            end
        end
    end
    return found and tostring(total) or "unknown"
end

-- Bag space, per bag slot: "<bag>:<free>/<total>", and ":<class>.<subclass>" (the bag's item class) for a
-- special bag, comma-separated: "0:4/16,1:0/14,2:4/24:1.1,5:18/18:1.11". A slot without a bag is left out;
-- "unknown" when the game has no container API. A bag is special when the game gives it a bag family (only
-- some items fit: soul shards, herbs, arrows) or it sits in the reagent bag slot. The keyring is left out: it
-- holds only keys. WoW Forever 1.60.1: C_Container.GetContainerNumFreeSlots (free slots and bag family) and
-- GetContainerNumSlots, neither secret; the backpack (0), four bag slots (1-4) and a reagent bag slot (5).
-- The bag slots, in the game's order: { { bag = 0, label = "Backpack" }, { bag = 1, label = "Bag 1" }, ...,
-- { bag = 5, label = "Reagent bag" } }
PR.BAG_SLOTS = {}
do
    local bags, reagent = tonumber(NUM_BAG_SLOTS) or 4, tonumber(NUM_REAGENTBAG_SLOTS) or 1
    for bag = 0, bags + reagent do
        local label
        if bag == 0 then label = "Backpack"
        elseif bag <= bags then label = "Bag " .. bag
        else label = reagent > 1 and ("Reagent bag " .. (bag - bags)) or "Reagent bag" end
        PR.BAG_SLOTS[#PR.BAG_SLOTS + 1] = { bag = bag, label = label, reagent = bag > bags }
    end
end

local function ReadBags()
    local c = C_Container
    if not (c and c.GetContainerNumSlots and c.GetContainerNumFreeSlots) then return "unknown" end
    local parts = {}
    for _, slot in ipairs(PR.BAG_SLOTS) do
        local bag = slot.bag
        local total = c.GetContainerNumSlots(bag)
        local free, family = c.GetContainerNumFreeSlots(bag)
        if type(total) == "number" and total > 0 and not PR.Secret(total) and type(free) == "number"
            and not PR.Secret(free) then
            local part = ("%d:%d/%d"):format(bag, free, total)
            local special = slot.reagent or (type(family) == "number" and not PR.Secret(family) and family ~= 0)
            if special then
                local inv = c.ContainerIDToInventoryID and bag > 0 and c.ContainerIDToInventoryID(bag)
                local itemID = inv and GetInventoryItemID and GetInventoryItemID("player", inv)
                local classID, subClassID
                if itemID and C_Item and C_Item.GetItemInfoInstant then
                    classID, subClassID = select(6, C_Item.GetItemInfoInstant(itemID))
                end
                part = part .. ":" .. ((classID and subClassID) and (classID .. "." .. subClassID) or "?")
            end
            parts[#parts + 1] = part
        end
    end
    return table.concat(parts, ",")
end

-- The game's names for special bags (C_Item.GetItemSubClassInfo gives them in the player's language); these
-- English ones only when it doesn't. Item class 1 is Container, 11 is Quiver.
local BAG_TYPE_NAMES = {
    ["1.0"] = "Bag", ["1.1"] = "Soul Bag", ["1.2"] = "Herb Bag", ["1.3"] = "Enchanting Bag", ["1.4"] = "Engineering Bag",
    ["1.5"] = "Gem Bag", ["1.6"] = "Mining Bag", ["1.7"] = "Leatherworking Bag", ["1.8"] = "Inscription Bag",
    ["1.9"] = "Tackle Box", ["1.10"] = "Cooking Bag", ["1.11"] = "Reagent Bag",
    ["11.2"] = "Quiver", ["11.3"] = "Ammo Pouch",
}
function PR.BagTypeName(kind)
    local classID, subClassID = (kind or ""):match("^(%d+)%.(%d+)$")
    local name = classID and C_Item and C_Item.GetItemSubClassInfo
        and C_Item.GetItemSubClassInfo(tonumber(classID), tonumber(subClassID))
    if type(name) == "string" and name ~= "" then return name end
    return BAG_TYPE_NAMES[kind] or "Special bag"
end

-- { known, bags = { [bag] = { free, total, kind, name } }, free, total (normal bags), types = { { kind, name, free,
-- total }, ... } (special bags, added up per type, in bag order). Names are looked up here, once per row, so the
-- overlay and the debug panel read only the cache.
local function DecodeBags(value)
    if value == "unknown" or value == nil then return { known = false, bags = {}, free = 0, total = 0, types = {} } end
    local out = { known = true, bags = {}, free = 0, total = 0, types = {} }
    local byKind = {}
    for part in value:gmatch("[^,]+") do
        local bag, free, total, kind = part:match("^(%d+):(%d+)/(%d+):?(.*)$")
        if bag then
            bag, free, total = tonumber(bag), tonumber(free), tonumber(total)
            kind = kind ~= "" and kind or nil
            out.bags[bag] = { free = free, total = total, kind = kind, name = PR.BagTypeName(kind or "1.0") }
            if kind then
                local t = byKind[kind]
                if not t then
                    t = { kind = kind, name = out.bags[bag].name, free = 0, total = 0 }
                    byKind[kind] = t
                    out.types[#out.types + 1] = t
                end
                t.free, t.total = t.free + free, t.total + total
            else
                out.free, out.total = out.free + free, out.total + total
            end
        end
    end
    return out
end

-- Equipment durability, per equipped item that has durability: "<slot>:<current>/<max>", comma-separated, in slot
-- order: "1:52/60,5:18/100,10:0/35". Empty slots and items without durability (rings, trinkets, a shirt) are left
-- out, so "" means nothing equipped has durability; "unknown" when the game has no durability API.
-- GetInventoryItemDurability(slot) gives current and maximum for this player's own gear only; the game shows
-- nobody else's. Slots 1 (head) to 19 (tabard), the game's INVSLOT numbers.
local FIRST_SLOT, LAST_SLOT = 1, 19
local function ReadDurability()
    if not GetInventoryItemDurability then return "unknown" end
    local parts = {}
    for slot = FIRST_SLOT, LAST_SLOT do
        local cur, max = GetInventoryItemDurability(slot)
        if type(cur) == "number" and type(max) == "number" and not PR.Secret(cur) and not PR.Secret(max) and max > 0 then
            parts[#parts + 1] = ("%d:%d/%d"):format(slot, cur, max)
        end
    end
    return table.concat(parts, ",")
end

-- The slots' names: the game's own words (its global strings, in the player's language), these English ones only
-- when it has none
local SLOT_NAMES = {
    [1] = { "HEADSLOT", "Head" }, [2] = { "NECKSLOT", "Neck" }, [3] = { "SHOULDERSLOT", "Shoulder" },
    [4] = { "SHIRTSLOT", "Shirt" }, [5] = { "CHESTSLOT", "Chest" }, [6] = { "WAISTSLOT", "Waist" },
    [7] = { "LEGSSLOT", "Legs" }, [8] = { "FEETSLOT", "Feet" }, [9] = { "WRISTSLOT", "Wrist" },
    [10] = { "HANDSSLOT", "Hands" }, [11] = { "FINGER0SLOT", "Finger 1" }, [12] = { "FINGER1SLOT", "Finger 2" },
    [13] = { "TRINKET0SLOT", "Trinket 1" }, [14] = { "TRINKET1SLOT", "Trinket 2" }, [15] = { "BACKSLOT", "Back" },
    [16] = { "MAINHANDSLOT", "Main Hand" }, [17] = { "SECONDARYHANDSLOT", "Off Hand" }, [18] = { "RANGEDSLOT", "Ranged" },
    [19] = { "TABARDSLOT", "Tabard" },
}
function PR.SlotName(slot)
    local n = SLOT_NAMES[slot]
    if not n then return "Slot " .. slot end
    local name = _G[n[1]]
    if type(name) == "string" and name ~= "" then return name end
    return n[2]
end

-- { known, slots = { { slot, name, current, max }, ... } in slot order, lowest = the slot with the lowest share
-- (the first one on a tie), broken = { names of the slots at 0 } }. Names are looked up here, once per row.
local function DecodeDurability(value)
    if value == "unknown" or value == nil then return { known = false, slots = {}, broken = {} } end
    local out = { known = true, slots = {}, broken = {} }
    for a, b, c in value:gmatch("(%d+):(%d+)/(%d+)") do
        local slot, cur, max = tonumber(a), tonumber(b), tonumber(c)
        if max > 0 then
            local s = { slot = slot, name = PR.SlotName(slot), current = cur, max = max }
            out.slots[#out.slots + 1] = s
            if cur == 0 then out.broken[#out.broken + 1] = s.name end
            -- cur / max < low.current / low.max, without division
            if not out.lowest or cur * out.lowest.max < out.lowest.current * max then out.lowest = s end
        end
    end
    return out
end

-- Food and drink: how many items of buff food, plain food and drinks this player carries that fit their level, as
-- "<buff>,<plain>,<drinks>": "5,20,40". Drinks are "-" for a player without mana (warriors, rogues): "10,30,-".
-- "unknown" when the game has no container, item or tooltip API, or the client isn't in English (the item text is
-- read in English). Stacks are added up; an item that restores health and mana counts as plain food and as a drink.
-- What an item is comes from its "Use:" text on the game's tooltip (C_TooltipInfo.GetItemByID):
--   food and drink say "Must remain seated while eating/drinking" (potions and bandages don't),
--   food restores "health", a drink restores "mana", buff food says "well fed".
-- Conjured food and water read the same as bought food and water, so they count as plain food and drinks. A buff
-- drink (mana and "well fed") counts as buff food and as a drink.
-- It fits the player's level when its required level (C_Item.GetItemInfo) is at most the player's level and at most
-- FOOD_LEVEL_WINDOW below it. Food and water come in tiers 10 levels apart (5, 15, 25, 35, 45) and vendors sell
-- nothing above level 45, so a window of 15 keeps the best tier a vendor sells at every level, up to level 60.
PR.FOOD_LEVEL_WINDOW = 15
local NO_MANA = { WARRIOR = true, ROGUE = true, DEATHKNIGHT = true, DEMONHUNTER = true }
local foodKind = {}     -- [itemID] = { buff, food, drink, level } or false (not food or drink); only for items the game has loaded
local foodPending = false
local function FoodKind(itemID)
    local known = foodKind[itemID]
    if known ~= nil then return known end
    local classID = select(6, C_Item.GetItemInfoInstant(itemID))
    if classID ~= 0 then foodKind[itemID] = false; return false end   -- 0: Consumable
    local level = select(5, C_Item.GetItemInfo(itemID))
    local data = C_TooltipInfo.GetItemByID(itemID)
    local text = {}
    for _, line in ipairs(data and data.lines or {}) do
        local t = line.leftText
        if type(t) == "string" and not PR.Secret(t) then text[#text + 1] = t:lower() end
    end
    text = table.concat(text, "\n")
    if type(level) ~= "number" or PR.Secret(level) or text == "" or (RETRIEVING_ITEM_INFO
        and text:find(RETRIEVING_ITEM_INFO:lower(), 1, true)) then
        if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(itemID) end
        foodPending = true
        return nil                                                   -- not loaded yet: asked for, read again later
    end
    local kind = false
    if text:find("remain seated", 1, true) then
        local buff = text:find("well fed", 1, true) ~= nil
        local health, mana = text:find("health", 1, true) ~= nil, text:find("mana", 1, true) ~= nil
        if buff or health or mana then
            kind = { buff = buff, food = health and not buff, drink = mana, level = level }
        end
    end
    foodKind[itemID] = kind
    return kind
end

-- True when an item in the bags wasn't loaded at the last read: read again when the game has loaded it
function PR.FoodPending() return foodPending end

local function HasMana()
    local max = UnitPowerMax and UnitPowerMax("player", Enum and Enum.PowerType and Enum.PowerType.Mana or 0)
    if type(max) == "number" and not PR.Secret(max) then return max > 0 end
    return not NO_MANA[select(2, UnitClass("player")) or ""]
end

local function ReadFood()
    local c = C_Container
    if not (c and c.GetContainerNumSlots and c.GetContainerItemInfo and C_Item and C_Item.GetItemInfoInstant
            and C_Item.GetItemInfo and C_TooltipInfo and C_TooltipInfo.GetItemByID) then return "unknown" end
    local locale = GetLocale and GetLocale()
    if locale and locale ~= "enUS" and locale ~= "enGB" then return "unknown" end
    local level = UnitLevel("player")
    if type(level) ~= "number" or PR.Secret(level) then return "unknown" end
    foodPending = false
    local buff, food, drink = 0, 0, 0
    for _, slot in ipairs(PR.BAG_SLOTS) do
        local total = c.GetContainerNumSlots(slot.bag)
        for i = 1, (type(total) == "number" and not PR.Secret(total)) and total or 0 do
            local info = c.GetContainerItemInfo(slot.bag, i)
            local id, count = info and info.itemID, info and info.stackCount
            if type(id) == "number" and type(count) == "number" and not PR.Secret(id) and not PR.Secret(count) then
                local kind = FoodKind(id)
                if kind and kind.level <= level and kind.level >= level - PR.FOOD_LEVEL_WINDOW then
                    if kind.buff then buff = buff + count end
                    if kind.food then food = food + count end
                    if kind.drink then drink = drink + count end
                end
            end
        end
    end
    return ("%d,%d,%s"):format(buff, food, HasMana() and tostring(drink) or "-")
end

-- { known, buff, food, drinks (nil for a player without mana) }
local function DecodeFood(value)
    local buff, food, drink = (value or ""):match("^(%d+),(%d+),([%d-]+)$")
    if not buff then return { known = false } end
    return { known = true, buff = tonumber(buff), food = tonumber(food), drinks = tonumber(drink) }
end

PR.ITEMS = {
    { name = "addons", what = "Every installed add-on: folder name and state",
      read = ReadAddOns, decode = DecodeAddOns },
    { name = "unspentTalentPoints", what = "How many talent points are unspent, or unknown", inline = true,
      read = ReadUnspentTalentPoints, decode = function(value) return tonumber(value) end },
    { name = "bags", what = "Free and total slots of every bag, and the type of each special bag", frequent = true,
      read = ReadBags, decode = DecodeBags },
    { name = "durability", what = "Current and maximum durability of every equipped item that has durability",
      frequent = true, read = ReadDurability, decode = DecodeDurability },
    { name = "food", what = "How many items of buff food, plain food and drinks fit the player's level",
      frequent = true, read = ReadFood, decode = DecodeFood },
}

PR.ITEM_BY_NAME = {}
for _, item in ipairs(PR.ITEMS) do PR.ITEM_BY_NAME[item.name] = item end

-- A 6-character fingerprint of a value: the same value always gives the same fingerprint, on every
-- client and across reloads. Two 32-bit string hashes, 18 bits of each, in 64 safe characters.
local DIGITS = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_"
function PR.Fingerprint(s)
    local h1, h2 = 5381, 0
    for i = 1, #s do
        local c = s:byte(i)
        h1 = (h1 * 33 + c) % 4294967296
        h2 = (c + h2 * 65599) % 4294967296
    end
    local out = {}
    for _, h in ipairs({ h1 % 262144, h2 % 262144 }) do
        for _ = 1, 3 do
            local d = h % 64
            out[#out + 1] = DIGITS:sub(d + 1, d + 1)
            h = (h - d) / 64
        end
    end
    return table.concat(out)
end

-- This client's own rows: { [name] = { value, fp } }, read again when Refresh is called
local own = {}
function PR.OwnRow(name)
    if not own[name] then
        local item = PR.ITEM_BY_NAME[name]
        local value = item.read()
        own[name] = { value = value, fp = item.inline and value or PR.Fingerprint(value) }
    end
    return own[name]
end

-- Read rows again (only this one when a name is given); returns true if a fingerprint changed
function PR.RefreshOwnRows(only)
    local changed = false
    for _, item in ipairs(PR.ITEMS) do
        if not only or only == item.name then
            local before = own[item.name] and own[item.name].fp
            own[item.name] = nil
            if PR.OwnRow(item.name).fp ~= before then changed = true end
        end
    end
    return changed
end

-- Read the frequent rows again (bags, durability, food); returns true if a fingerprint changed
function PR.RefreshFrequentRows()
    local changed = false
    for _, item in ipairs(PR.ITEMS) do
        if item.frequent and PR.RefreshOwnRows(item.name) then changed = true end
    end
    return changed
end

-- The fingerprints field of an answer, hello or F message (Messages.lua): "addons=k7Qx2m", one entry per item
function PR.OwnFingerprints()
    local list = {}
    for i, item in ipairs(PR.ITEMS) do list[i] = { item.name, PR.OwnRow(item.name).fp } end
    return PR.EncodeFingerprints(list)
end
