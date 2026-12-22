-- Layer: game
-- AllSet: consumables, read on this client and decoded on every other: the reagents row (the class reagent),
-- food and foodList (food, drinks and potions from the tooltips), petFood (a hunter's pet), maxima (maximum health and
-- mana, for the potions) and fight (the talent tree, weapon poison, the Warlock's stones). Schema: Items.lua.
local _, ns = ...
local PR = ns.PR

-- Class reagents: how many of the class's one reagent (PR.REAGENTS, GameData.lua) this player carries. Every class
-- without one sends no row.
-- A Rogue's, poison, is no count: it is in the fight row (below), and they send no reagents row either.
-- The list version starts every value: a later AllSet that changes a class's reagent raises it, and an AllSet that
-- doesn't know the number shows "Unknown, newer AllSet" instead of reading the count as the wrong thing.
PR.REAGENT_LIST = 1
-- "<list>_<count>": "1_14"; "1_-" when this player knows none of the spells that use it; "unknown" when the game
-- doesn't say; nil (no row) for a class without a reagent. Bags only, not the bank.
local function ReadReagents()
    local _, class = PR.GameAPI.UnitClass("player")
    local def = PR.REAGENTS[class or ""]
    if not def or def.poison then return nil end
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

-- Food, drink and potions (Holger, 5 Dec 2026: "send the raw numbers"): what this player carries, as raw numbers,
-- each item's required level and what a potion restores; the checker's rules decide what counts (PR.FoodCounts,
-- Rules.lua), with the checker's view of the player's level and maximum health and mana. The food row: "<mana>_" (1
-- for a player with mana, else 0), then "<kinds>:<required level>:<count>", and ":<amount>" for a potion whose text
-- has a number, comma-separated, stacks of the same kinds, level and amount added up, sorted (moving items in the bags
-- changes nothing): "1_b:5:4,f:45:20,d:45:20,h:35:5:500,s:34:1". Kinds: b buff food, f plain food, d drink, h health
-- potion, m mana potion (d and m only for a player with mana), s a Healthstone; amount: what one restores, the average
-- of "Restores 140 to 180 health" (160), rounded. "unknown" when the game has no container, item or tooltip API, or
-- the client's language has no words in PR.TOOLTIP_WORDS (English and German so far; the item text is read in the
-- game's language). An item that restores health and mana is plain food and a drink.
-- Food and drink are the items of the game's Consumable > Food & Drink class (C_Item.GetItemInfoInstant: class 0,
-- subclass 5), potions those of Consumable > Potion (1); bandages (7) and elixirs (2) are neither. What kind it is comes
-- from its "Use:" text on the game's tooltip (C_TooltipInfo.GetItemByID): food restores "health", a drink restores
-- "mana", buff food says "well fed"; a health potion "restores" health, a mana potion "restores" mana, on the same
-- line (a potion that regenerates health over an hour, Troll's Blood, is no health potion), one that restores both
-- (Rejuvenation) is both. Healthstones (PR.HEALTHSTONES, by item ID) are sent as Healthstones, whatever class the game
-- files them under; the rules never count them. The game can hand out the tooltip before the "Use:" text has loaded:
-- then the item is asked for and read again, and only taken for neither once it has been read FOOD_TRIES times over at
-- least FOOD_GIVE_UP seconds (Holger, 4 Dec 2026: a German druid's Lesser Mana Potions were never counted; three reads
-- come within a second at login, when every item loading reads the bags again, before the "Use:" text was there).
-- Conjured food and water read the same as bought food and water, so they count as plain food and drinks. A buff
-- drink (mana and "well fed") counts as buff food and as a drink.
local FOOD_TRIES = 3
PR.FOOD_GIVE_UP = 60
local foodFirstTry = {}  -- [itemID] = when its tooltip was first read without a "Use:" text that says what it restores
local NO_MANA = { WARRIOR = true, ROGUE = true, DEATHKNIGHT = true, DEMONHUNTER = true }
-- [itemID] = { buff, food, drink, health, mana, level, amount } or false (none of them); only for items the game has loaded
local foodKind = {}
local foodTries = {}     -- [itemID] = reads without a "Use:" text that says what it restores
local healthstone = {}   -- [itemID] = its required level: a Healthstone, sent as one (kind s)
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
            foodKind[itemID], healthstone[itemID] = false, level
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

-- True when an item in the bags wasn't loaded at the last read: read again when the game has loaded it, every few
-- seconds (Core.lua, which also reads again a row held while the game hides its values, PR.OwnRowsHeld)
function PR.FoodPending() return foodPending or petFoodPending or PR.UpgradesPending() end

local function HasMana()
    local max = PR.GameAPI.UnitPowerMax and PR.GameAPI.UnitPowerMax("player", Enum and Enum.PowerType and Enum.PowerType.Mana or 0)
    if type(max) == "number" and not PR.Secret(max) then return max > 0 end
    return not NO_MANA[select(2, PR.GameAPI.UnitClass("player")) or ""]
end

-- Every food, drink, potion and Healthstone in the bags, in bag order: each(itemID, count, kinds, level, amount),
-- kinds the letters of the food row ("" for an item of none of them for this player: a drink of a player without
-- mana), amount only for a potion. Returns nil, or why the value is unknown.
local function Kinds(kind, hasMana)
    return (kind.buff and "b" or "") .. (kind.food and "f" or "") .. (kind.drink and hasMana and "d" or "")
        .. (kind.health and "h" or "") .. (kind.mana and hasMana and "m" or "")
end
local function ScanFood(each)
    local c = C_Container
    if not (c and c.GetContainerNumSlots and c.GetContainerNumFreeSlots and c.GetContainerItemInfo and C_Item and C_Item.GetItemInfoInstant
            and C_Item.GetItemInfo and C_TooltipInfo and C_TooltipInfo.GetItemByID) then return "unknown-api" end
    if not Words() then return "unknown-locale" end
    foodPending = false
    local hasMana = HasMana()
    local snap = PR.BagSnapshot()
    for _, bag in ipairs(snap and snap.bags or {}) do
        for _, item in ipairs(PR.BagItems(bag)) do
            local id, count = item and item.id, item and item.count
            if id and count then
                local kind = FoodKind(id)
                if kind then
                    local potion = (kind.health or kind.mana) and not (kind.food or kind.drink or kind.buff)
                    local amount = potion and kind.amount and math.floor(kind.amount + 0.5) or nil
                    each(id, count, Kinds(kind, hasMana), kind.level, amount)
                elseif healthstone[id] then
                    each(id, count, "s", healthstone[id], nil)
                end
            end
        end
    end
end

local function ReadFood()
    local sum, keys = {}, {}
    local unknown = ScanFood(function(_, count, kinds, level, amount)
        if kinds == "" then return end
        local key = ("%s:%d"):format(kinds, level) .. (amount and (":" .. amount) or "")
        if not sum[key] then sum[key] = 0; keys[#keys + 1] = { key = key, kinds = kinds, level = level, amount = amount or -1 } end
        sum[key] = sum[key] + count
    end)
    if unknown then return unknown end
    table.sort(keys, function(x, y)
        if x.kinds ~= y.kinds then return x.kinds < y.kinds end
        if x.level ~= y.level then return x.level < y.level end
        return x.amount < y.amount
    end)
    local parts = {}
    for i, k in ipairs(keys) do
        parts[i] = ("%s:%d:%d"):format(k.kinds, k.level, sum[k.key]) .. (k.amount >= 0 and (":" .. k.amount) or "")
    end
    return (HasMana() and "1_" or "0_") .. table.concat(parts, ",")
end

-- Each food, drink, potion and Healthstone in the bags, for the Consumables bars' tooltips (onDemand, Holger, 3 Dec
-- 2026): "<item ID>:<count>:<kinds>:<required level>", and ":<amount>" for a potion whose text has a number,
-- comma-separated, stacks of the same item added up, in bag order: "4542:8:f:5,3220:4:bf:1,4540:20:f:1,929:2:h:15:160,
-- 5512:1:s:24". Kinds and amount as in the food row; the same scan, so the two always agree. "-" for no such item.
local function ReadFoodList()
    local order, byID = {}, {}
    local unknown = ScanFood(function(id, count, kinds, level, amount)
        if kinds == "" then return end
        local e = byID[id]
        if not e then
            e = { id = id, count = 0, kinds = kinds, level = level, amount = amount }
            byID[id] = e
            order[#order + 1] = e
        end
        e.count = e.count + count
    end)
    if unknown then return unknown end
    if #order == 0 then return "-" end
    local parts = {}
    for i, e in ipairs(order) do
        parts[i] = ("%d:%d:%s:%d"):format(e.id, e.count, e.kinds, e.level) .. (e.amount and (":" .. e.amount) or "")
    end
    return table.concat(parts, ",")
end

-- One entry of either row, from its kinds letters: { buff, food, drink, health, mana, stone, potion (a health or mana
-- potion), level, count, amount (nil when not given) }
local function Entry(kinds, level, count, amount)
    local health, mana = kinds:find("h", 1, true) ~= nil, kinds:find("m", 1, true) ~= nil
    return { buff = kinds:find("b", 1, true) ~= nil, food = kinds:find("f", 1, true) ~= nil,
             drink = kinds:find("d", 1, true) ~= nil, health = health, mana = mana,
             stone = kinds:find("s", 1, true) ~= nil, potion = health or mana,
             level = tonumber(level), count = tonumber(count), amount = tonumber(amount) }
end

-- { known, items = { entry with itemID, ... } } (Entry)
local function DecodeFoodList(value)
    if value == nil or value:match("^unknown") then return { known = false, items = {} } end
    local out = { known = true, items = {} }
    for part in value:gmatch("[^,]+") do
        local id, count, kinds, level, amount = part:match("^(%d+):(%d+):(%a+):(%d+):?(%d*)$")
        if id then
            local e = Entry(kinds, level, count, amount)
            e.itemID = tonumber(id)
            out.items[#out.items + 1] = e
        end
    end
    return out
end

-- { known, mana (the player has mana), entries = { entry, ... } (Entry), all = every item of each kind, no limits
-- applied (what the panel shows without rules): { known, buff, drinks (nil without mana), healthPotions,
-- manaPotions (nil without mana) } }
local function DecodeFood(value)
    local mana, list = (value or ""):match("^([01])_(.*)$")
    if not mana then return { known = false } end
    local out = { known = true, mana = mana == "1", entries = {} }
    local all = { known = true, buff = 0, drinks = out.mana and 0 or nil, healthPotions = 0,
                  manaPotions = out.mana and 0 or nil }
    for kinds, level, count, amount in list:gmatch("(%a+):(%d+):(%d+):?(%d*)") do
        local e = Entry(kinds, level, count, amount)
        out.entries[#out.entries + 1] = e
        if e.buff then all.buff = all.buff + e.count end
        if e.drink and all.drinks then all.drinks = all.drinks + e.count end
        if e.health then all.healthPotions = all.healthPotions + e.count end
        if e.mana and all.manaPotions then all.manaPotions = all.manaPotions + e.count end
    end
    out.all = all
    return out
end

-- Hunter pet food (raw since 5 Dec 2026, the rules decide what the pet still likes: PR.PetFoodCount, Rules.lua):
-- "<pet level>_<item level>:<count>,...", every item in the bags the hunter's current pet eats, counts added up by
-- item level, sorted: "30_5:10,25:20"; "30_" for none. "-" when no pet is out (the game says what a pet eats only
-- while it is out), "unknown" when the game has no pet food API or doesn't say the pet's level; no row for other
-- classes. The game decides what the pet eats (C_PetInfo.CanPetEatItem, WoW Forever 1.60.1); the answer is kept per
-- item until the pet's diet (C_PetInfo.GetPetFoodTypes) changes. An item whose item level the game hasn't loaded is
-- left out until it has.
local petEats, petDiet = {}, nil      -- [itemID] = true | false for the diet petDiet
local function ReadPetFood()
    if select(2, PR.GameAPI.UnitClass("player")) ~= "HUNTER" then return nil end
    local c, p = C_Container, C_PetInfo
    if not (c and c.GetContainerNumSlots and c.GetContainerNumFreeSlots and c.GetContainerItemInfo
            and p and p.CanPetEatItem and p.GetPetFoodTypes and C_Item and C_Item.GetItemInfo) then return "unknown-api" end
    if not PR.GameAPI.UnitExists("pet") then return "-" end
    local level = PR.GameAPI.UnitLevel("pet")
    if PR.Secret(level) then return "unknown-secret" end
    if type(level) ~= "number" or level <= 0 then return "unknown" end
    local types = p.GetPetFoodTypes()
    local diet = type(types) == "table" and table.concat(types, ",") or ""
    if diet ~= petDiet then petEats, petDiet = {}, diet end
    petFoodPending = false
    local byLevel, levels = {}, {}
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
                    else
                        if not byLevel[itemLevel] then byLevel[itemLevel] = 0; levels[#levels + 1] = itemLevel end
                        byLevel[itemLevel] = byLevel[itemLevel] + count
                    end
                end
            end
        end
    end
    table.sort(levels)
    local parts = {}
    for i, l in ipairs(levels) do parts[i] = l .. ":" .. byLevel[l] end
    return level .. "_" .. table.concat(parts, ",")
end

-- { known = false } (the game didn't say), { known, pet = false } (no pet out), { known, pet = true, level (the
-- pet's), items = { { itemLevel, count }, ... } }
local function DecodePetFood(value)
    if value == "-" then return { known = true, pet = false } end
    local level, list = (value or ""):match("^(%d+)_(.*)$")
    if not level then return { known = false } end
    local items = {}
    for l, n in list:gmatch("(%d+):(%d+)") do items[#items + 1] = { itemLevel = tonumber(l), count = tonumber(n) } end
    return { known = true, pet = true, level = tonumber(level), items = items }
end

-- Maximum health and mana (8 Dec 2026, 216-alpha in game: the game keeps a party member's UnitHealthMax and
-- UnitPowerMax secret, also out of combat in a city, so the checker never knew them and judged every potion by the
-- level window alone: a level 31 Druid's 9 Healing Potions counted as none). This player's own, which the game gives
-- (the probe: UnitHealthMax("player") 460), for the potions' share (PR.FoodCounts, Rules.lua): "<health>_<mana>" in
-- base 36, mana 0 without mana: "cs_0". Not part of the food row, so a buff or a level-up sends only this short
-- value. A secret value keeps the last one read ("unknown-secret" before any).
local lastMaxima
local function ReadMaxima()
    if not (PR.GameAPI.UnitHealthMax and PR.GameAPI.UnitPowerMax) then return "unknown-api" end
    local health = PR.GameAPI.UnitHealthMax("player")
    local mana = PR.GameAPI.UnitPowerMax("player", Enum and Enum.PowerType and Enum.PowerType.Mana or 0)
    if PR.Secret(health) or PR.Secret(mana) then return lastMaxima or "unknown-secret" end
    if type(health) ~= "number" or health <= 0 then return "unknown" end
    if type(mana) ~= "number" or mana < 0 then mana = 0 end
    local value = PR.ToBase36(math.floor(health)) .. "_" .. PR.ToBase36(math.floor(mana))
    if #value > 8 then return "unknown" end          -- an inline value's most (Items.lua): above 46655 health
    lastMaxima = value
    return value
end

-- { known = false } or { known = true, health, mana (nil without mana) }
local function DecodeMaxima(value)
    local health, mana = (value or ""):match("^(%w+)_(%w+)$")
    health, mana = tonumber(health or "", 36), tonumber(mana or "", 36)
    if not (health and mana and health > 0) then return { known = false } end
    return { known = true, health = health, mana = mana > 0 and mana or nil }
end

-- The fight row (Holger, 22 Dec 2026): what readiness needs that no other row says, one character each: "2", "111",
-- "2--10". The talent tree with the most points (1 to 3 in the game's order, 0 without a point, ? unknown), for what gear
-- is worth to a Druid, Shaman or Paladin; a Rogue's main hand and off hand, 1 with poison on, 0 without, - with no weapon
-- in it, ? unknown; a Warlock's Healthstone and Soulstone in the bags, 1 made, 0 not, ? unknown. Trailing - left off.
-- A class readiness needs none of it for (PR.FIGHT_CLASSES) sends no row.
-- A weapon's temporary enchants come from C_Item.GetWeaponEnchantInfo (WoW Forever 1.60.1: a list per weapon slot, type 2
-- Temporary, 3 Imbue; to check in game), else from the older GetWeaponEnchantInfo. Any of them counts as poison: a
-- sharpening stone or an oil takes its place.
local ENCHANT_TEMPORARY, ENCHANT_IMBUE = 2, 3
local function PoisonOn(hand)           -- hand: 0 main hand, 1 off hand (Enum.WeaponSlot)
    if not (GetInventoryItemID and C_Item and C_Item.GetItemInfoInstant) then return "?" end
    local id = GetInventoryItemID("player", 16 + hand)
    if PR.Secret(id) then return "?" end
    if not id or select(6, C_Item.GetItemInfoInstant(id)) ~= 2 then return "-" end       -- 2: Weapon
    if C_Item.GetWeaponEnchantInfo then
        local list = C_Item.GetWeaponEnchantInfo(hand)
        if PR.Secret(list) or type(list) ~= "table" then return "?" end
        for _, e in ipairs(list) do
            if PR.Secret(e.hasEnchant) or PR.Secret(e.enchantType) then return "?" end
            if e.hasEnchant and (e.enchantType == ENCHANT_TEMPORARY or e.enchantType == ENCHANT_IMBUE) then return "1" end
        end
        return "0"
    end
    if not GetWeaponEnchantInfo then return "?" end
    local on = select(1 + 4 * hand, GetWeaponEnchantInfo())
    if PR.Secret(on) then return "?" end
    return on and "1" or "0"
end
-- Whether one of these items is in the bags
local function Made(ids)
    if not (C_Item and C_Item.GetItemCount) then return "?" end
    for id in pairs(ids) do
        local n = C_Item.GetItemCount(id, false)
        if PR.Secret(n) or type(n) ~= "number" then return "?" end
        if n > 0 then return "1" end
    end
    return "0"
end
local function ReadFight()
    local _, class = PR.GameAPI.UnitClass("player")
    if not PR.FIGHT_CLASSES[class or ""] then return nil end
    local value = tostring(PR.TopTree() or "?")
    if class == "ROGUE" then value = value .. PoisonOn(0) .. PoisonOn(1)
    elseif class == "WARLOCK" then value = value .. "--" .. Made(PR.HEALTHSTONES) .. Made(PR.SOULSTONES) end
    return (value:gsub("%-+$", ""))
end

-- { known = false } or { known = true, tree (1 to 3; nil unknown or without a point), main, off (true poison on, false
-- none, "none" no weapon in that hand, nil unknown), healthstone, soulstone (true, false, nil unknown or no Warlock) }
local HAND = { ["1"] = true, ["0"] = false, [""] = "none", ["-"] = "none" }
local STONE = { ["1"] = true, ["0"] = false }
local function DecodeFight(value)
    local tree, main, off, healthstone, soulstone = (value or ""):match("^([%d?])([-01?]?)([-01?]?)([-01?]?)([-01?]?)")
    if not tree then return { known = false } end
    tree = tonumber(tree)
    return { known = true, tree = tree and tree > 0 and tree or nil, main = HAND[main], off = HAND[off],
             healthstone = STONE[healthstone], soulstone = STONE[soulstone] }
end

-- The rows this file reads and decodes (PR.ITEMS, Items.lua)
PR.ReadFight, PR.DecodeFight = ReadFight, DecodeFight
PR.ReadReagents, PR.DecodeReagents = ReadReagents, DecodeReagents
PR.ReadFood, PR.DecodeFood = ReadFood, DecodeFood
PR.ReadFoodList, PR.DecodeFoodList = ReadFoodList, DecodeFoodList
PR.ReadPetFood, PR.DecodePetFood = ReadPetFood, DecodePetFood
PR.ReadMaxima, PR.DecodeMaxima = ReadMaxima, DecodeMaxima
