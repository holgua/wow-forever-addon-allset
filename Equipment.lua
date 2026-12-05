-- AllSet: equipment, read on this client and decoded on every other: the equipment row (every equipped item's
-- ID, item level and durability) and the slots' names. Schema: Items.lua.
local _, ns = ...
local PR = ns.PR

-- Equipment: every equipped item, "<slot>:<item ID>:<item level>:<durability>", comma-separated, in slot order:
-- "1:16846:24:45/50,11:9533:22:-,16:12345:31:80/80". Durability is "<current>/<max>", "-" for an item without
-- durability (rings, trinkets, a shirt). "?" in place of the item ID, item level or durability when the game didn't
-- give it (an item level the game hasn't loaded yet, a secret value). Empty slots are left out, so "" means nothing is
-- equipped; "unknown" when the game has no API for equipped items (durability is "?" when only the durability API
-- is missing, the item level "?" when only the item level API is). Read for this player's own gear only: the item ID
-- (GetInventoryItemID), the item level the tooltip shows (C_Item.GetDetailedItemLevelInfo on the item's link) and
-- current and maximum durability (GetInventoryItemDurability). Slots 1 (head) to 19 (tabard), the game's INVSLOT
-- numbers.
local FIRST_SLOT, LAST_SLOT = 1, 19
-- A number the game gave, not secret
local function Usable(v) return type(v) == "number" and not PR.Secret(v) end
local function ReadEquipment()
    if not (GetInventoryItemLink and GetInventoryItemID) then return "unknown-api" end
    local levelOf = C_Item and C_Item.GetDetailedItemLevelInfo
    local parts = {}
    for slot = FIRST_SLOT, LAST_SLOT do
        local link = GetInventoryItemLink("player", slot)
        local id = GetInventoryItemID("player", slot)
        if link ~= nil or id ~= nil then
            local level = levelOf and type(link) == "string" and not PR.Secret(link) and levelOf(link)
            if not Usable(level) then
                level = "?"
                if C_Item and C_Item.RequestLoadItemDataByID and Usable(id) then C_Item.RequestLoadItemDataByID(id) end
            end
            local durability = "?"
            if GetInventoryItemDurability then
                local cur, max = GetInventoryItemDurability(slot)
                if Usable(cur) and Usable(max) and max > 0 then durability = cur .. "/" .. max
                elseif not (PR.Secret(cur) or PR.Secret(max)) then durability = "-" end
            end
            parts[#parts + 1] = ("%d:%s:%s:%s"):format(slot, Usable(id) and tostring(id) or "?", tostring(level),
                                                      durability)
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

-- PR.EQUIPMENT_SLOTS lists every slot in order, the same keys for every player
PR.EQUIPMENT_SLOTS = {}
for slot = FIRST_SLOT, LAST_SLOT do PR.EQUIPMENT_SLOTS[#PR.EQUIPMENT_SLOTS + 1] = slot end

-- { known, slots = { [slot] = { slot, name, itemID, itemLevel, durability } }, lowest, broken }. A slot not in slots
-- is empty. itemID and itemLevel are numbers, or false when the game didn't give them; durability is
-- { current, max }, false when the game didn't give it, nil for an item without durability. lowest = the slot with the
-- lowest share of its durability (the first one on a tie), broken = { names of the slots at 0 }, in slot order.
-- Names are looked up here, once per row.
local function DecodeEquipment(value)
    if value == "unknown" or value == nil then return { known = false, slots = {}, broken = {} } end
    local out = { known = true, slots = {}, broken = {} }
    for entry in value:gmatch("[^,]+") do
        local a, id, level, dur = entry:match("^(%d+):([%d?]+):([%d?]+):([%d?/-]+)$")
        local slot = tonumber(a)
        if slot then
            local s = { slot = slot, name = PR.SlotName(slot), itemID = tonumber(id) or false,
                        itemLevel = tonumber(level) or false }
            local cur, max = dur:match("^(%d+)/(%d+)$")
            cur, max = tonumber(cur), tonumber(max)
            if max and max > 0 then
                s.durability = { cur, max }
                if cur == 0 then out.broken[#out.broken + 1] = s.name end
                -- cur / max < lowest's, without division
                local low = out.lowest and out.lowest.durability
                if not low or cur * low[2] < low[1] * max then out.lowest = s end
            elseif dur == "?" then
                s.durability = false
            end
            out.slots[slot] = s
        end
    end
    return out
end

-- The rows this file reads and decodes (PR.ITEMS, Items.lua)
PR.ReadEquipment, PR.DecodeEquipment = ReadEquipment, DecodeEquipment
