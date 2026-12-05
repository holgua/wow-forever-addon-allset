-- AllSet: consumables, read on this client and decoded on every other: the reagents row (the class reagent),
-- food and foodList (food, drinks and potions from the tooltips) and petFood (a hunter's pet). Schema: Items.lua.
local _, ns = ...
local PR = ns.PR

-- Class reagents: how many of the class's one reagent (PR.REAGENTS, GameData.lua) this player carries. Every class
-- without one sends no row.
-- The list version starts every value: a later AllSet that changes a class's reagent raises it, and an AllSet that
-- doesn't know the number shows "Unknown, newer AllSet" instead of reading the count as the wrong thing.
PR.REAGENT_LIST = 1
-- "<list>_<count>": "1_14"; "1_-" when this player knows none of the spells that use it; "unknown" when the game
-- doesn't say; nil (no row) for a class without a reagent. Bags only, not the bank.
local function ReadReagents()
    local _, class = UnitClass("player")
    local def = PR.REAGENTS[class or ""]
    if not def then return nil end
    local prefix = PR.REAGENT_LIST .. "_"
    if def.ammo then
        -- WoW Forever 1.60.1: the ammo slot is still to be checked in game; without it the count is unknown
        if not (INVSLOT_AMMO and GetInventoryItemID and GetInventoryItemCount) then return "unknown-api" end
        if not GetInventoryItemID("player", INVSLOT_AMMO) then return prefix .. "0" end
        local n = GetInventoryItemCount("player", INVSLOT_AMMO)
        if PR.Secret(n) then return "unknown-secret" end
        if type(n) ~= "number" then return "unknown" end
        return prefix .. n
    end
    local known = C_SpellBook and C_SpellBook.IsSpellKnown
    local count = C_Item and C_Item.GetItemCount
    if not (known and count) then return "unknown-api" end
    local learned, total = false, 0
    for _, c in ipairs(def.counts) do
        local has = false
        for _, spell in ipairs(c.spells) do
            if known(spell) then has = true; break end
        end
        if has then
            learned = true
            local n = count(c.item, false)
            if PR.Secret(n) then return "unknown-secret" end
            if type(n) ~= "number" then return "unknown" end
            total = total + n
        end
    end
    return learned and (prefix .. total) or (prefix .. "-")
end

-- { known = false } (the game didn't say), { known, newer = true } (a list this AllSet doesn't know),
-- { known, learned = false } (no spell that uses it), { known, learned, count }
local function DecodeReagents(value)
    local list, n = (value or ""):match("^(%d+)_(.+)$")
    if not list then return { known = false } end
    if tonumber(list) ~= PR.REAGENT_LIST then return { known = true, newer = true } end
    if n == "-" then return { known = true, learned = false } end
    return { known = true, learned = true, count = tonumber(n) or 0 }
end

-- Food, drink and potions: how many items of buff food, plain food, drinks, health potions and mana potions this
-- player carries that fit their level, as "<buff>,<plain>,<drinks>,<health potions>,<mana potions>": "5,20,40,3,2".
-- Drinks and mana potions are "-" for a player without mana (warriors, rogues): "10,30,-,2,-".
-- "unknown" when the game has no container, item or tooltip API, or the client's language has no words in
-- PR.TOOLTIP_WORDS (English and German so far; the item text is read in the game's language). Stacks are added up;
-- an item that restores health and mana counts as plain food and as a drink.
-- Food and drink are the items of the game's Consumable > Food & Drink class (C_Item.GetItemInfoInstant: class 0,
-- subclass 5), potions those of Consumable > Potion (1); bandages (7) and elixirs (2) are neither. What kind it is comes
-- from its "Use:" text on the game's tooltip (C_TooltipInfo.GetItemByID): food restores "health", a drink restores
-- "mana", buff food says "well fed"; a health potion "restores" health, a mana potion "restores" mana, on the same
-- line (a potion that regenerates health over an hour, Troll's Blood, is no health potion), one that restores both
-- (Rejuvenation) counts in both. Healthstones are not potions (Holger, 3 Dec 2026: a warlock makes them on the spot),
-- whatever class the game files them under. The game can hand out the tooltip before the "Use:" text has loaded: then
-- the item is asked for and read again, and only taken for neither once it has been read FOOD_TRIES times over at
-- least FOOD_GIVE_UP seconds (Holger, 4 Dec 2026: a German druid's Lesser Mana Potions were never counted; three reads
-- come within a second at login, when every item loading reads the bags again, before the "Use:" text was there).
-- Conjured food and water read the same as bought food and water, so they count as plain food and drinks. A buff
-- drink (mana and "well fed") counts as buff food and as a drink.
-- It fits the player's level when its required level (C_Item.GetItemInfo) is at most the player's level and, for plain
-- food, drinks and potions, at most FOOD_LEVEL_WINDOW below it. Buff food counts at any level (Holger, 3 Dec 2026):
-- Forever's cooked buff food mostly requires level 1 or 5, and it is carried for Well Fed, not for the health it
-- restores. Food and water come in tiers 10 levels apart (5, 15, 25, 35, 45) and vendors sell nothing above level 45,
-- so a window of 15 keeps the best tier a vendor sells at every level, up to level 60.
-- A potion is drunk in an emergency, one every 2 minutes, so an older tier still helps as long as it restores a real
-- share of the player's health or mana (Holger, 4 Dec 2026: 5 Lesser Healing Potions at level 22 counted as none). It
-- counts when its average ("Restores 140 to 180 health": 160) is at least POTION_MIN_SHARE percent of the player's
-- maximum health (a health potion) or mana (a mana potion; Rejuvenation by health) and its required level at most the
-- player's. A Lesser Healing Potion restores about 16% at level 22 and drops below 10% around level 30; a Minor
-- Healing Potion is under 10% from about level 20. Until the game has said the player's maximum (it can be secret in
-- combat; the last one known is kept) or when the tooltip has no number, FOOD_LEVEL_WINDOW decides for potions too.
PR.FOOD_LEVEL_WINDOW = 15
PR.POTION_MIN_SHARE = 10
local FOOD_TRIES = 3
PR.FOOD_GIVE_UP = 60
local foodFirstTry = {}  -- [itemID] = when its tooltip was first read without a "Use:" text that says what it restores
local NO_MANA = { WARRIOR = true, ROGUE = true, DEATHKNIGHT = true, DEMONHUNTER = true }
-- [itemID] = { buff, food, drink, health, mana, level, amount } or false (none of them); only for items the game has loaded
local foodKind = {}
local foodTries = {}     -- [itemID] = reads without a "Use:" text that says what it restores
local healthstone = {}   -- [itemID] = true: a Healthstone, never counted, listed in the foodList row
local foodPending, petFoodPending = false, false
-- The tooltip words FoodKind looks for, per game language (GetLocale), lower case. Checked against the Forever 1.60.1
-- client's own tooltips in English and German as foreverchanges.pro shows them (5 Dec 2026): bread "Use: Restores 21
-- health over 18 sec." / "Benutzen: Stellt im Verlauf von 18 Sek. 21 Punkt(e) Gesundheit wieder her.", water "Use:
-- Restores 191 mana over 18 sec." / "... insgesamt ? Mana wieder her.", buff food (Goretusk Liver Pie) "... you will
-- become well fed and gain ..." / "... werdet Ihr satt und erhaltet ...", potions "Use: Restores 140 to 180 mana." /
-- "Benutzen: Stellt 140 bis 180 Punkt(e) Mana wieder her.", Rejuvenation both. Troll's Blood is an Elixir on Forever
-- ("1 Stunde lang alle 5 Sekunden 2 Punkt(e) Gesundheit regenerieren"), never a potion. German puts the amount and the
-- word between "Stellt" and "wieder her", so a potion's line must hold both ends.
--   health, mana   plain text that says what it restores
--   wellFed        a pattern for buff food ("satt" as a whole word, not in "Sattel")
--   restores, restoresEnd   a potion restores health or mana: "restores" before the word, "restoresEnd" (if any) after
-- A game language not listed here sends "unknown-locale".
local ENGLISH = { health = "health", mana = "mana", wellFed = "well fed", restores = "restores" }
PR.TOOLTIP_WORDS = {
    enUS = ENGLISH, enGB = ENGLISH,
    deDE = { health = "gesundheit", mana = "mana", wellFed = "%f[%a]satt%f[%A]", restores = "stellt",
             restoresEnd = "wieder her" },
}
local words, restoresHealth, restoresMana
local function Words()
    local w = PR.TOOLTIP_WORDS[GetLocale and GetLocale() or "enUS"]
    if w and w ~= words then
        words = w
        local tail = w.restoresEnd and ("[^\n]*" .. w.restoresEnd) or ""
        restoresHealth = w.restores .. "[^\n]*" .. w.health .. tail
        restoresMana = w.restores .. "[^\n]*" .. w.mana .. tail
    end
    return w
end

-- What a potion restores of one resource, from its "Use:" text: the average of the range right before the word ("140 to
-- 180 health": 160), or the one number there ("restores 100 health"); thousands separators of either language ("1,050",
-- "1.050") are dropped. A Rejuvenation Potion names both ranges ("Restores 90 to 150 mana and 112 to 188 health", Forever
-- 1.60.1; German "Stellt 90 bis 150 Punkt(e) Mana und 112 bis 188 Punkt(e) Gesundheit wieder her"): the health is the
-- range before "health", not the first one. Without a word, the last range or number in the text. nil without one.
function PR.PotionAmount(text, word)
    text = text:gsub("(%d)[,.](%d%d%d)%f[%D]", "%1%2")
    local at = word and text:find(word, 1, true)
    local before = at and text:sub(1, at - 1) or text
    local a, b = before:match("(%d+)%s+%a+%s+(%d+)%D*$")
    if a then return (tonumber(a) + tonumber(b)) / 2 end
    a = before:match("(%d+)%D*$")
    return a and tonumber(a) or nil
end

local function FoodKind(itemID)
    local known = foodKind[itemID]
    if known ~= nil then return known end
    local classID, subClassID = select(6, C_Item.GetItemInfoInstant(itemID))
    local potion = classID == 0 and subClassID == 1                                         -- Consumable > Potion
    if not potion and (classID ~= 0 or subClassID ~= 5) then foodKind[itemID] = false; return false end   -- > Food & Drink
    local level = select(5, C_Item.GetItemInfo(itemID))
    local data = C_TooltipInfo.GetItemByID(itemID)
    -- Every line but the item's name (the first) and its flavour text (in quotes): "Mana Biscuit" or a flavour line that
    -- mentions mana or "healthy" says nothing about what the item restores (review of item reading, 5 Dec 2026)
    local text = {}
    for i, line in ipairs(data and data.lines or {}) do
        local t = line.leftText
        if type(t) == "string" and not PR.Secret(t) and (i > 1 or #data.lines == 1) and not t:find('^%s*"') then
            text[#text + 1] = t:lower()
        end
    end
    text = table.concat(text, "\n")
    if type(level) ~= "number" or PR.Secret(level) or text == "" or (RETRIEVING_ITEM_INFO
        and text:find(RETRIEVING_ITEM_INFO:lower(), 1, true)) then
        if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(itemID) end
        foodPending = true
        return nil                                                   -- not loaded yet: asked for, read again later
    end
    local kind = false
    if potion then
        if PR.HEALTHSTONES[itemID] then
            foodKind[itemID], healthstone[itemID] = false, true
            return false
        end
        local hs, he = text:find(restoresHealth)
        local ms, me = text:find(restoresMana)
        if hs or ms then
            kind = { health = hs ~= nil, mana = ms ~= nil, level = level,
                     amount = hs and PR.PotionAmount(text:sub(hs, he), words.health)
                         or PR.PotionAmount(text:sub(ms, me), words.mana) }
        end
    else
        local buff = text:find(words.wellFed) ~= nil
        local health, mana = text:find(words.health, 1, true) ~= nil, text:find(words.mana, 1, true) ~= nil
        if buff or health or mana then kind = { buff = buff, food = health and not buff, drink = mana, level = level } end
    end
    if not kind then
        foodTries[itemID] = (foodTries[itemID] or 0) + 1
        foodFirstTry[itemID] = foodFirstTry[itemID] or GetTime()
        if foodTries[itemID] < FOOD_TRIES or GetTime() - foodFirstTry[itemID] < PR.FOOD_GIVE_UP then   -- not loaded yet
            if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(itemID) end
            foodPending = true
            return nil
        end
    end
    foodKind[itemID] = kind
    return kind
end

-- True when an item in the bags wasn't loaded at the last read, or a row is held while the game hides its values: read
-- again when the game has loaded it, every few seconds (Core.lua) and after combat
function PR.FoodPending() return foodPending or petFoodPending or PR.UpgradesPending() or PR.OwnRowsHeld() end

local function HasMana()
    local max = UnitPowerMax and UnitPowerMax("player", Enum and Enum.PowerType and Enum.PowerType.Mana or 0)
    if type(max) == "number" and not PR.Secret(max) then return max > 0 end
    return not NO_MANA[select(2, UnitClass("player")) or ""]
end

-- The player's maximum health and mana for the potions' share: the game's, or the last one it gave while it is secret
local lastMax = {}
local function MaxOf(key, value)
    if type(value) == "number" and not PR.Secret(value) and value > 0 then lastMax[key] = value end
    return lastMax[key]
end

-- Whether a potion counts: nil when it does, l or w when not, and the share of health or mana it restores (nil unknown)
function PR.PotionFit(amount, max, level, required)
    local share = amount and max and math.floor(amount * 100 / max + 0.5) or nil
    if share then return share < PR.POTION_MIN_SHARE and "w" or nil, share end
    return required < level - PR.FOOD_LEVEL_WINDOW and "l" or nil, nil
end

-- Every stack in the bags: each(itemID, count, kind, why, share) for food, drinks, potions and Healthstones (kind false
-- for a Healthstone), in bag order; share only for a potion, the percent of health or mana it restores. Returns nil, or
-- why the value is unknown.
local function ScanFood(each)
    local c = C_Container
    if not (c and c.GetContainerNumSlots and c.GetContainerNumFreeSlots and c.GetContainerItemInfo and C_Item and C_Item.GetItemInfoInstant
            and C_Item.GetItemInfo and C_TooltipInfo and C_TooltipInfo.GetItemByID) then return "unknown-api" end
    if not Words() then return "unknown-locale" end
    local level = UnitLevel("player")
    if PR.Secret(level) then return "unknown-secret" end
    if type(level) ~= "number" then return "unknown" end
    foodPending = false
    local maxHealth = MaxOf("health", UnitHealthMax and UnitHealthMax("player"))
    local maxMana = MaxOf("mana", UnitPowerMax and UnitPowerMax("player", Enum and Enum.PowerType and Enum.PowerType.Mana or 0))
    local snap = PR.BagSnapshot()
    for _, bag in ipairs(snap and snap.bags or {}) do
        for _, item in ipairs(PR.BagItems(bag)) do
            local id, count = item and item.id, item and item.count
            if id and count then
                local kind = FoodKind(id)
                if kind and (kind.health or kind.mana) and not (kind.food or kind.drink or kind.buff) then   -- a potion
                    local why, share = PR.PotionFit(kind.amount, kind.health and maxHealth or maxMana, level, kind.level)
                    each(id, count, kind, kind.level > level and "h" or why, share)
                elseif kind then
                    local why = kind.level > level and "h"
                        or (not kind.buff and kind.level < level - PR.FOOD_LEVEL_WINDOW and "l") or nil
                    each(id, count, kind, why)
                elseif healthstone[id] then
                    each(id, count, false, "s")
                end
            end
        end
    end
end

local function ReadFood()
    local buff, food, drink, health, mana = 0, 0, 0, 0, 0
    local unknown = ScanFood(function(_, count, kind, why)
        if why then return end
        if kind.buff then buff = buff + count end
        if kind.food then food = food + count end
        if kind.drink then drink = drink + count end
        if kind.health then health = health + count end
        if kind.mana then mana = mana + count end
    end)
    if unknown then return unknown end
    local hasMana = HasMana()
    return ("%d,%d,%s,%d,%s"):format(buff, food, hasMana and tostring(drink) or "-", health,
                                     hasMana and tostring(mana) or "-")
end

-- Each food, drink, potion and Healthstone in the bags, for the Consumables bars' tooltips (onDemand, Holger, 3 Dec
-- 2026): "<item ID>:<count>:<kinds>", then ":<why><share>" when it doesn't count or is a potion whose share is known,
-- comma-separated, stacks of the same item added up, in bag order: "4542:8:f,3220:4:bf,1205:6:d,4540:20:f:l,929:2:h:32,
-- 118:5:h:w8,5512:1:h:s". Kinds: b buff food, f plain food, d drink, h health potion, m mana potion (d and m only for a
-- player with mana); why: l more than FOOD_LEVEL_WINDOW levels below the player, w a potion restoring less than
-- POTION_MIN_SHARE percent, h above the player's level, s a Healthstone; share: the percent of the player's health
-- (mana for a mana potion) a potion restores. The same scan as the food row, so the two always agree; "-" for no such
-- item.
local function ReadFoodList()
    local order, byID = {}, {}
    local hasMana = HasMana()
    local unknown = ScanFood(function(id, count, kind, why, share)
        local e = byID[id]
        if not e then
            local k = not kind and "h" or ((kind.buff and "b" or "") .. (kind.food and "f" or "")
                .. (kind.drink and hasMana and "d" or "") .. (kind.health and "h" or "") .. (kind.mana and hasMana and "m" or ""))
            if k == "" then return end
            e = { id = id, count = 0, kinds = k, why = why, share = share }
            byID[id] = e
            order[#order + 1] = e
        end
        e.count = e.count + count
    end)
    if unknown then return unknown end
    if #order == 0 then return "-" end
    local parts = {}
    for i, e in ipairs(order) do
        local tail = (e.why or "") .. (e.share and e.why ~= "h" and tostring(e.share) or "")
        parts[i] = ("%d:%d:%s%s"):format(e.id, e.count, e.kinds, tail ~= "" and (":" .. tail) or "")
    end
    return table.concat(parts, ",")
end

-- { known, items = { { itemID, count, buff, food, drink, health, mana, why, share }, ... } }, why nil when it counts,
-- share the percent a potion restores (nil when not known)
local function DecodeFoodList(value)
    if value == nil or value:match("^unknown") then return { known = false, items = {} } end
    local out = { known = true, items = {} }
    for part in value:gmatch("[^,]+") do
        local id, count, kinds, why, share = part:match("^(%d+):(%d+):(%a+):?(%a?)(%d*)$")
        if id then
            out.items[#out.items + 1] = { itemID = tonumber(id), count = tonumber(count), why = why ~= "" and why or nil,
                share = tonumber(share),
                buff = kinds:find("b", 1, true) ~= nil, food = kinds:find("f", 1, true) ~= nil,
                drink = kinds:find("d", 1, true) ~= nil, health = kinds:find("h", 1, true) ~= nil,
                mana = kinds:find("m", 1, true) ~= nil }
        end
    end
    return out
end

-- { known, buff, food, drinks (nil for a player without mana), healthPotions, manaPotions (nil for a player without
--   mana) }
local function DecodeFood(value)
    value = value or ""
    local buff, food, drink, health, mana = value:match("^(%d+),(%d+),([%d-]+),(%d+),([%d-]+)$")
    if not buff then return { known = false } end
    return { known = true, buff = tonumber(buff), food = tonumber(food), drinks = tonumber(drink),
             healthPotions = tonumber(health), manaPotions = tonumber(mana) }
end

-- Hunter pet food: how many items in the bags the hunter's current pet eats and still likes, as a number: "40". "-"
-- when no pet is out (the game says what a pet eats only while it is out), "unknown" when the game has no pet food
-- API or doesn't say the pet's level; no row for other classes. The game decides what the pet eats
-- (C_PetInfo.CanPetEatItem, WoW Forever 1.60.1); the answer is kept per item until the pet's diet
-- (C_PetInfo.GetPetFoodTypes) changes. A pet gets less happiness from food far below its level and refuses it 30
-- levels below, so an item counts when its item level is at most PET_FOOD_LEVEL_WINDOW below the pet's level.
PR.PET_FOOD_LEVEL_WINDOW = 20
local petEats, petDiet = {}, nil      -- [itemID] = true | false for the diet petDiet
local function ReadPetFood()
    if select(2, UnitClass("player")) ~= "HUNTER" then return nil end
    local c, p = C_Container, C_PetInfo
    if not (c and c.GetContainerNumSlots and c.GetContainerNumFreeSlots and c.GetContainerItemInfo
            and p and p.CanPetEatItem and p.GetPetFoodTypes and C_Item and C_Item.GetItemInfo) then return "unknown-api" end
    if not UnitExists("pet") then return "-" end
    local level = UnitLevel("pet")
    if PR.Secret(level) then return "unknown-secret" end
    if type(level) ~= "number" or level <= 0 then return "unknown" end
    local types = p.GetPetFoodTypes()
    local diet = type(types) == "table" and table.concat(types, ",") or ""
    if diet ~= petDiet then petEats, petDiet = {}, diet end
    petFoodPending = false
    local total = 0
    local snap = PR.BagSnapshot()
    for _, bag in ipairs(snap and snap.bags or {}) do
        for _, item in ipairs(PR.BagItems(bag)) do
            local id, count = item and item.id, item and item.count
            if id and count then
                local eats = petEats[id]
                if eats == nil then
                    local can = p.CanPetEatItem(id)
                    if not PR.Secret(can) then eats = can == true; petEats[id] = eats end
                end
                if eats then
                    local itemLevel = select(4, C_Item.GetItemInfo(id))
                    if type(itemLevel) ~= "number" or PR.Secret(itemLevel) then
                        if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
                        petFoodPending = true
                    elseif itemLevel >= level - PR.PET_FOOD_LEVEL_WINDOW then
                        total = total + count
                    end
                end
            end
        end
    end
    return tostring(total)
end

-- { known = false } (the game didn't say), { known, pet = false } (no pet out), { known, pet = true, count }
local function DecodePetFood(value)
    if value == "-" then return { known = true, pet = false } end
    local n = tonumber(value or "")
    if not n then return { known = false } end
    return { known = true, pet = true, count = n }
end

-- The rows this file reads and decodes (PR.ITEMS, Items.lua)
PR.ReadReagents, PR.DecodeReagents = ReadReagents, DecodeReagents
PR.ReadFood, PR.DecodeFood = ReadFood, DecodeFood
PR.ReadFoodList, PR.DecodeFoodList = ReadFoodList, DecodeFoodList
PR.ReadPetFood, PR.DecodePetFood = ReadPetFood, DecodePetFood
