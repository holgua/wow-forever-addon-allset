-- Layer: game
-- AllSet: equipment, read on this client and decoded on every other: the equipment row (every equipped item's ID and
-- item level), the durability row (each slot's durability in 5% steps) and the slots' names. Schema: Items.lua.
local _, ns = ...
local PR = ns.PR

-- Equipment (key q since 6 Dec 2026; key e carried each item's durability too, and went out again with every point
-- lost): every equipped item, "<slot>:<item ID>:<item level>", comma-separated, in slot order: "1:16846:24,11:9533:22".
-- "?" in place of the item ID or item level when the game didn't give it (an item level the game hasn't loaded yet, a
-- secret value). Empty slots are left out, so "" means nothing is equipped; "unknown" when the game has no API for
-- equipped items (the item level "?" when only the item level API is missing). Read for this player's own gear only:
-- the item ID (GetInventoryItemID) and the item level the tooltip shows (C_Item.GetDetailedItemLevelInfo on the item's
-- link). Slots 1 (head) to 19 (tabard), the game's INVSLOT numbers. Since 11 Dec 2026 (key G; q until then), for the
-- game's item tooltip on the slots: ":e<enchant ID>" after an enchanted item and ":s<suffix ID>" after one with a random
-- suffix ("of the Monkey"), both read from its link: "5:6473:21:e15:s-1203", so the tooltip shows what the player wears.
-- Since 27 Dec 2026 ":b<bonus ID>[.<bonus ID>...]" after those, the link's bonus IDs: on WoW Forever a random suffix
-- ("of Healing") is a bonus ID, and the link's suffix field is empty ("item:2632::::::::13:1484:::1:12920" is a Curved
-- Dagger of Healing): "16:2632:12:b12920". An AllSet before that reads only ":e" and ":s", so it skips the token.
local FIRST_SLOT, LAST_SLOT = 1, 19
-- The bonus IDs an item link lists: field 13 of "item:..." is how many, the IDs follow. At most MAX_BONUS (an item
-- has one or two; the row stays short)
local MAX_BONUS = 6
local BONUS_COUNT_FIELD = 13
-- One match, nothing made for an item without bonus IDs: the bag contents row reads every bag slot after every loot
local BONUS_FIELDS = "item:" .. ("[^:|]*:"):rep(BONUS_COUNT_FIELD - 1) .. "(%d+):([%-%d:]*)"
local function LinkBonus(link)
    local count, list = link:match(BONUS_FIELDS)
    if not count then return nil end
    local ids, n = {}, 0
    for field in list:gmatch("([^:]*):?") do
        n = n + 1
        if n > math.min(tonumber(count), MAX_BONUS) then break end
        local id = tonumber(field)
        if id and id > 0 then ids[#ids + 1] = id end
    end
    return #ids > 0 and ids or nil
end
-- An item link's enchant and random suffix IDs (fields 2 and 7 of "item:..."), nil for none (0 or missing), and its
-- bonus IDs (a list, or nil for none); the bag contents row reads them too (Bags.lua)
function PR.LinkExtras(link)
    if type(link) ~= "string" or PR.Secret(link) then return nil, nil, nil end
    local enchant, suffix = link:match("item:%-?%d+:(%-?%d*):%-?%d*:%-?%d*:%-?%d*:%-?%d*:(%-?%d*)")
    enchant, suffix = tonumber(enchant), tonumber(suffix)
    return enchant ~= 0 and enchant or nil, suffix ~= 0 and suffix or nil, LinkBonus(link)
end
function PR.ReadEquipment()
    if not (GetInventoryItemLink and GetInventoryItemID) then return "unknown-api" end
    local levelOf = C_Item and C_Item.GetDetailedItemLevelInfo
    local parts = {}
    for slot = FIRST_SLOT, LAST_SLOT do
        local link = GetInventoryItemLink("player", slot)
        local id = GetInventoryItemID("player", slot)
        if link ~= nil or id ~= nil then
            local itemID = PR.Number(id)
            local level = levelOf and type(link) == "string" and not PR.Secret(link) and levelOf(link)
            if not PR.Number(level) then
                level = "?"
                if itemID and C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(itemID) end
            end
            local enchant, suffix, bonus = PR.LinkExtras(link)
            parts[#parts + 1] = ("%d:%s:%s"):format(slot, tostring(itemID or "?"), tostring(level))
                .. (enchant and (":e" .. enchant) or "") .. (suffix and (":s" .. suffix) or "")
                .. (bonus and (":b" .. table.concat(bonus, ".")) or "")
        end
    end
    return table.concat(parts, ",")
end

-- Durability in steps (Holger, 6 Dec 2026: "it really doesnt matter much if an item has 100% durability or 99%", 5%
-- steps shown as "about 85%", the edges "less than 5%" and "more than 95%"): each slot's durability rounded to the
-- nearest 5%, one character per slot from slot 1 to 19, the trailing "-" left out: the step as one base-36 digit, 0 to
-- 20 (0%, 5% ... 100%; 0 is above 0 and below 2.5%, 20 is 97.5% and up), "x" for a broken item (0 points), "-" for an
-- empty slot or an item without durability (a ring, a trinket, a shirt), "?" for a slot whose durability the game
-- didn't give (a secret value). "-" when no slot has durability; "unknown-api" without GetInventoryItemDurability. At
-- most 19 characters, so it travels inline (Items.lua): an item crosses at most 21 steps between two repairs, and a
-- death (10% off everything) is one change.
-- The step and what a step of 0 counts as: the Tome of Formulae's (chapter "How values are measured"). Every AllSet reads
-- the characters as these steps: another step needs a new key
local STEP, LEAST = PR.SPEC.measured.durability.step, PR.SPEC.measured.durability.least
local DIGITS = "0123456789abcdefghijk"
local BROKEN = "x"
-- The step of cur out of max points, 0 to 100; nil for a broken item (0 points)
function PR.DurabilityStep(cur, max)
    if cur <= 0 then return nil end
    return math.floor(cur * 100 / (max * STEP) + 0.5) * STEP
end
-- This player's own durability, exact: { [slot] = { current, max } or false (not given) }; nil without the API. Only
-- for this player's own column (Game.lua puts it in the cache): the group gets the steps.
function PR.ReadOwnDurability()
    if not GetInventoryItemDurability then return nil end
    local out = {}
    for slot = FIRST_SLOT, LAST_SLOT do
        local cur, max = GetInventoryItemDurability(slot)
        if PR.Number(cur) and PR.Number(max) and max > 0 then out[slot] = { cur, max }
        elseif PR.Secret(cur) or PR.Secret(max) then out[slot] = false end
    end
    return out
end
-- The same as text, which the cache compares: "1:45/50,5:90/100,7:?"
function PR.OwnDurabilityText()
    local d = PR.ReadOwnDurability()
    if not d then return nil end
    local parts = {}
    for slot = FIRST_SLOT, LAST_SLOT do
        local v = d[slot]
        if v then parts[#parts + 1] = slot .. ":" .. v[1] .. "/" .. v[2]
        elseif v == false then parts[#parts + 1] = slot .. ":?" end
    end
    return table.concat(parts, ",")
end
function PR.ReadDurability()
    local d = PR.ReadOwnDurability()
    if not d then return "unknown-api" end
    local chars = {}
    for slot = FIRST_SLOT, LAST_SLOT do
        local v = d[slot]
        if v then
            local step = PR.DurabilityStep(v[1], v[2])
            chars[slot] = step and DIGITS:sub(step / STEP + 1, step / STEP + 1) or BROKEN
        else
            chars[slot] = v == false and "?" or "-"
        end
    end
    local value = table.concat(chars):gsub("%-+$", "")
    return value == "" and "-" or value
end
-- A step as everybody judges it, this player too: { percent, 100, about, step }; nil (broken): 0%
local function Judged(step)
    if not step then return { 0, 100, step = true } end
    if step == 0 then return { LEAST, 100, about = "less", step = true } end
    return { step, 100, about = step == 100 and "more" or "about", step = true }
end
-- { known, slots = { [slot] = { percent, 100, about } or false (not given) } }: about says how the percent is meant,
-- "about" (within 2.5% of it), "less" (above 0, less than 5%: percent 1), "more" (more than 95%: percent 100); nil for a
-- broken item (0%, exact). step: a 5% step, not points. A slot not in slots has no durability.
function PR.DecodeDurability(value)
    if value == "unknown" or value == nil then return { known = false, slots = {} } end
    local out = { known = true, slots = {} }
    for slot = FIRST_SLOT, math.min(LAST_SLOT, #value) do
        local c = value:sub(slot, slot)
        local n = DIGITS:find(c, 1, true)
        if n then
            out.slots[slot] = Judged((n - 1) * STEP)
        elseif c == BROKEN then
            out.slots[slot] = Judged(nil)
        elseif c == "?" then
            out.slots[slot] = false
        end
    end
    return out
end
-- This player's own, "1:45/50,5:90/100,7:?" -> { [slot] = the step as the group gets it, with points = { current, max },
-- or false }: judged by the step, so their own screen says what the others' say (Holger, 25 Dec 2026)
local function DecodeExact(text)
    local out = {}
    for slot, v in (text or ""):gmatch("(%d+):([%d/?]+)") do
        local cur, max = v:match("^(%d+)/(%d+)$")
        cur, max = tonumber(cur), tonumber(max)
        local d = cur and Judged(PR.DurabilityStep(cur, max)) or false
        if d then d.points = { cur, max } end
        out[tonumber(slot)] = d
    end
    return out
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

-- PR.EQUIPMENT_SLOTS lists every slot in order, the same keys for every player
PR.EQUIPMENT_SLOTS = {}
for slot = FIRST_SLOT, LAST_SLOT do PR.EQUIPMENT_SLOTS[#PR.EQUIPMENT_SLOTS + 1] = slot end

-- The bonus IDs of a row's text, "12920.5237" (this row's and bagContents'), at most MAX_BONUS; nil for none
function PR.BonusIDs(text)
    local ids
    for n in (text or ""):gmatch("%d+") do
        ids = ids or {}
        if #ids < MAX_BONUS then ids[#ids + 1] = tonumber(n) end
    end
    return ids
end

-- { known, slots = { [slot] = { slot, name, itemID, itemLevel, enchant, suffix, bonus } } }. A slot not in slots is empty.
-- itemID and itemLevel are numbers, or false when the game didn't give them; enchant and suffix numbers or nil; bonus
-- a list of bonus IDs or nil. Names
-- are looked up here, once per row. Durability is the durability row's (PR.Gear).
function PR.DecodeEquipment(value)
    if value == "unknown" or value == nil then return { known = false, slots = {} } end
    local out = { known = true, slots = {} }
    for entry in value:gmatch("[^,]+") do
        local a, id, level, rest = entry:match("^(%d+):([%d?]+):([%d?]+)(.*)$")
        local slot = tonumber(a)
        if slot then
            local s = { slot = slot, name = PR.SlotName(slot), itemID = tonumber(id) or false,
                        itemLevel = tonumber(level) or false }
            for kind, n in rest:gmatch(":([es])(%-?%d+)") do
                if kind == "e" then s.enchant = tonumber(n) else s.suffix = tonumber(n) end
            end
            s.bonus = PR.BonusIDs(rest:match(":b([%d.]+)"))
            out.slots[slot] = s
        end
    end
    return out
end

-- A player's gear as the panel, the wear model and the rules use it: the equipment row with each item's durability
-- from the durability row (this player's own: the same steps from the cache's game.durability), or nil without the equipment
-- row. { known, slots = { [slot] = { slot, name, itemID, itemLevel, durability, enchant, suffix, bonus } } }: durability is
-- { percent, 100, about, step }, the 5% step (DecodeDurability above), this player's own with points = { current, max },
-- which only an item's own hover shows; false when the game didn't give it, nil for an item without
-- durability or while the durability row isn't here. Made again only when one of its rows changed (the cache puts
-- a new table in for a new row).
local gearOf = setmetatable({}, { __mode = "k" })     -- [equipment row] = { dur, exact, out }
function PR.Gear(guid)
    local row = PR.Row(guid, "equipment")
    if type(row) ~= "table" then return nil end
    if not row.known then return row end
    local dur = PR.Row(guid, "durability")
    local exact = PR.Get(guid, "game.durability")
    local m = gearOf[row]
    if m and m.dur == dur and m.exact == exact then return m.out end
    local values = exact and DecodeExact(exact) or (type(dur) == "table" and dur.slots) or nil
    local unknown = not exact and type(dur) == "table" and not dur.known      -- the game has no durability API
    -- durKnown: this player's durability is known (their own exact values, or the durability row here and known)
    local out = { known = true, slots = {}, durKnown = exact and true or (type(dur) == "table" and dur.known == true) }
    for _, slot in ipairs(PR.EQUIPMENT_SLOTS) do
        local s = row.slots[slot]
        if s then
            local d = values and values[slot]
            if unknown then d = false end
            out.slots[slot] = { slot = s.slot, name = s.name, itemID = s.itemID, itemLevel = s.itemLevel, durability = d,
                                enchant = s.enchant, suffix = s.suffix, bonus = s.bonus }
        end
    end
    gearOf[row] = { dur = dur, exact = exact, out = out }
    return out
end
