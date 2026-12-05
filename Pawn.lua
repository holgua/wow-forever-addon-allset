-- AllSet: Pawn upgrades, read on this client through Pawn's globals and decoded on every other: the pawn row.
-- Schema: Items.lua.
local _, ns = ...
local PR = ns.PR

-- The equipment slots an item in the bags is a Pawn upgrade for (Holger, 3 Dec 2026: Pawn's upgrade arrow on the paper
-- doll). Pawn is another add-on; when it is installed, AllSet asks it, through its global functions, about every item
-- in the bags whose level the player has: PawnGetItemData and PawnIsItemAnUpgrade, whose answer names the equipped
-- item it would replace. That item's slot gets the arrow; for an empty slot, or when Pawn names none, the slots the
-- item fits (its inventory type), an empty one first, else the one with the lowest item level. Sent as one number,
-- a bit per slot 1 to 19, in base 36 ("0": no upgrade); "-" without Pawn.
local INVTYPE_SLOTS = PR.INVTYPE_SLOTS
local upgradesPending = false   -- an item in the bags Pawn or the game hasn't loaded at the last read
local function ItemIDOf(link) return type(link) == "string" and tonumber(link:match("item:(%d+)")) end
local function UpgradeSlot(equipLoc, replaces)
    local fits = INVTYPE_SLOTS[equipLoc]
    if not fits then return nil end
    local replacedID = ItemIDOf(replaces)
    if replacedID then
        for _, slot in ipairs(fits) do
            if GetInventoryItemID("player", slot) == replacedID then return slot end
        end
    end
    local best, bestLevel
    for _, slot in ipairs(fits) do
        local id = GetInventoryItemID("player", slot)
        if not id then return slot end
        local link = GetInventoryItemLink and GetInventoryItemLink("player", slot)
        local lvl = link and C_Item.GetDetailedItemLevelInfo and C_Item.GetDetailedItemLevelInfo(link) or 0
        if not best or lvl < bestLevel then best, bestLevel = slot, lvl end
    end
    return best
end
local function ReadUpgrades()
    local getData, isUpgrade = _G.PawnGetItemData, _G.PawnIsItemAnUpgrade
    if not (getData and isUpgrade) then return "-" end
    local c = C_Container
    if not (c and c.GetContainerNumSlots and c.GetContainerItemInfo and C_Item and C_Item.GetItemInfo
            and C_Item.GetItemInfoInstant and GetInventoryItemID) then return "unknown-api" end
    if _G.PawnIsInitialized == false then upgradesPending = true; return "0" end
    upgradesPending = false
    local found, level = {}, UnitLevel("player")
    for _, slot in ipairs(PR.BAG_SLOTS) do
        local slots = c.GetContainerNumSlots(slot.bag)
        for i = 1, (type(slots) == "number" and not PR.Secret(slots)) and slots or 0 do
            local info = c.GetContainerItemInfo(slot.bag, i)
            local link = info and info.hyperlink
            if type(link) == "string" and not PR.Secret(link) then
                local _, _, _, equipLoc = C_Item.GetItemInfoInstant(link)
                if INVTYPE_SLOTS[equipLoc] then
                    local _, _, _, _, minLevel = C_Item.GetItemInfo(link)
                    if minLevel == nil then
                        upgradesPending = true
                    elseif type(level) ~= "number" or minLevel <= level then
                        local ok, item = pcall(getData, link)
                        if ok and item and item.Link == nil then
                            upgradesPending = true        -- Pawn has no stats for it yet
                        elseif ok and item then
                            local ok2, info2, levelIncrease = pcall(isUpgrade, item)
                            local replaces = ok2 and type(info2) == "table" and info2[1] and info2[1].ExistingItemLink
                            local pawnCommon = _G.PawnCommon
                            local byLevel = levelIncrease and type(pawnCommon) == "table" and pawnCommon.ShowItemLevelUpgrades
                            if ok2 and (info2 ~= nil or byLevel) then
                                local at = UpgradeSlot(equipLoc, replaces)
                                if at then found[at] = true end
                            end
                        end
                    end
                end
            end
        end
    end
    local mask, b = 0, 1
    for slot = 1, 19 do
        if found[slot] then mask = mask + b end
        b = b * 2
    end
    return PR.ToBase36(mask)
end
-- { known = true, pawn = false } without Pawn, else { known = true, pawn = true, slots = { [slot] = true } }
local function DecodeUpgrades(value)
    if value == "-" then return { known = true, pawn = false, slots = {} } end
    if value == "unknown" then return { known = false, slots = {} } end
    local mask = type(value) == "string" and value:match("^[0-9a-z]+$") and tonumber(value, 36)
    if not mask then return { known = false, slots = {} } end
    local slots = {}
    for slot = 1, 19 do
        if mask % 2 == 1 then slots[slot] = true end
        mask = math.floor(mask / 2)
    end
    return { known = true, pawn = true, slots = slots }
end

-- True when an item in the bags wasn't loaded at the last read (PR.FoodPending)
function PR.UpgradesPending() return upgradesPending end

-- The rows this file reads and decodes (PR.ITEMS, Items.lua)
PR.ReadUpgrades, PR.DecodeUpgrades = ReadUpgrades, DecodeUpgrades
