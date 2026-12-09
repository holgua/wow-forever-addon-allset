-- Layer: game
-- AllSet: Pawn upgrades, read on this client through Pawn's globals and decoded on every other: the pawn row.
-- Schema: Items.lua.
local _, ns = ...
local PR = ns.PR

-- The equipment slots an item in the bags is a Pawn upgrade for (Holger, 3 Dec 2026: Pawn's upgrade arrow on the paper
-- doll), and how much of one (Holger, 8 Dec 2026: Condition, now Fit, follows Pawn). Pawn is another add-on; when it is installed,
-- AllSet asks it, through its global functions, about every item in the bags whose level the player has:
-- PawnGetItemData and PawnIsItemAnUpgrade. Its answer lists, per scale the player has turned on (visible), the share
-- the item is better by and the equipped item it would replace. That item's slot gets the upgrade; for an empty slot,
-- or when Pawn names none, the slots the item fits (its inventory type), an empty one first, else the one with the
-- lowest item level. Only upgrades by Pawn's score count: Pawn's "Show item level upgrades" option also calls an item
-- with a higher item level an upgrade whatever its score (a tester's Thallium Choker over the Spectral Necklace Pawn
-- scores 13% higher, 8 Dec 2026), and AllSet counted those until then.
-- The row, inline: "-" without Pawn, "0" with Pawn and no upgrade, else "<scales>_" and 4 characters per slot with an
-- upgrade, by slot, each in base 36: the slot (1 character), how many scales find an upgrade for it (1), the smallest
-- of those scales' best upgrade for it in whole percent (2, 1 to 999); scales: how many scales are turned on. One
-- slot with an upgrade by one scale, 10% better: "1_b10a". Longer than 8 characters only with more than one slot
-- (like the durability value's 19).
local INVTYPE_SLOTS = PR.INVTYPE_SLOTS
local upgradesPending = false   -- an item in the bags Pawn or the game hasn't loaded at the last read
local MAX_PERCENT = 999         -- Pawn calls an item for an empty slot a huge upgrade (PawnBigUpgradeThreshold)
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
-- How many scales the player has turned on in Pawn (PawnCommon.Scales, PawnIsScaleVisible); 1 when Pawn doesn't say
local function VisibleScales()
    local common, visible = _G.PawnCommon, _G.PawnIsScaleVisible
    if not (type(common) == "table" and type(common.Scales) == "table" and visible) then return 1 end
    local n = 0
    for name in pairs(common.Scales) do
        local ok, shown = pcall(visible, name)
        if ok and shown then n = n + 1 end
    end
    return math.max(n, 1)
end
-- One item's answer into found[slot][scale] = the best share any item in the bags is better by for that scale
local function AddUpgrade(found, equipLoc, info)
    for i, e in ipairs(info) do
        if type(e) == "table" then
            local at = UpgradeSlot(equipLoc, e.ExistingItemLink)
            if at then
                local scales = found[at] or {}
                found[at] = scales
                local name = e.ScaleName or e.LocalizedScaleName or i
                local share = tonumber(e.PercentUpgrade) or 0
                if not scales[name] or share > scales[name] then scales[name] = share end
            end
        end
    end
end
local function ReadUpgrades()
    local getData, isUpgrade = _G.PawnGetItemData, _G.PawnIsItemAnUpgrade
    if not (getData and isUpgrade) then return "-" end
    local c = C_Container
    if not (c and c.GetContainerNumSlots and c.GetContainerNumFreeSlots and c.GetContainerItemInfo and C_Item and C_Item.GetItemInfo
            and C_Item.GetItemInfoInstant and GetInventoryItemID) then return "unknown-api" end
    if _G.PawnIsInitialized == false then upgradesPending = true; return "0" end
    upgradesPending = false
    local found, level = {}, PR.GameAPI.UnitLevel("player")
    local snap = PR.BagSnapshot()
    for _, bag in ipairs(snap and snap.bags or {}) do
        for _, slotItem in ipairs(PR.BagItems(bag)) do
            local link = slotItem and slotItem.link
            if link then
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
                            local ok2, info = pcall(isUpgrade, item)
                            if ok2 and type(info) == "table" then AddUpgrade(found, equipLoc, info) end
                        end
                    end
                end
            end
        end
    end
    local parts = {}
    for slot = 1, 19 do
        local scales = found[slot]
        if scales then
            local agree, least = 0, nil
            for _, share in pairs(scales) do
                agree = agree + 1
                if not least or share < least then least = share end
            end
            local pct = math.max(1, math.min(MAX_PERCENT, math.floor((least or 0) * 100 + 0.5)))
            local p36 = PR.ToBase36(pct)
            parts[#parts + 1] = PR.ToBase36(slot) .. PR.ToBase36(math.min(agree, 35)) .. (#p36 < 2 and "0" or "") .. p36
        end
    end
    if #parts == 0 then return "0" end
    return VisibleScales() .. "_" .. table.concat(parts)
end
-- { known = true, pawn = false } without Pawn, else { known = true, pawn = true, scales, slots = { [slot] = true },
-- agree = { [slot] = how many scales }, percent = { [slot] = the share in whole percent, only when every scale agrees } }
local NONE = {}
local function DecodeUpgrades(value)
    if value == "-" then return { known = true, pawn = false, slots = {}, agree = NONE, percent = NONE } end
    if value == "0" then return { known = true, pawn = true, scales = 1, slots = {}, agree = NONE, percent = NONE } end
    local scales, list
    if type(value) == "string" then scales, list = value:match("^(%d+)_([0-9a-z]+)$") end
    scales = tonumber(scales)
    if not (scales and scales > 0) then return { known = false, slots = {}, agree = NONE, percent = NONE } end
    local out = { known = true, pawn = true, scales = scales, slots = {}, agree = {}, percent = {} }
    if #list % 4 ~= 0 then return { known = false, slots = {}, agree = NONE, percent = NONE } end
    for slot, agree, pct in list:gmatch("(%w)(%w)(%w%w)") do
        slot, agree, pct = tonumber(slot, 36), tonumber(agree, 36), tonumber(pct, 36)
        if slot >= 1 and slot <= 19 and agree > 0 then
            out.slots[slot], out.agree[slot] = true, agree
            if agree >= scales then out.percent[slot] = pct end
        end
    end
    return out
end

-- True when an item in the bags wasn't loaded at the last read (PR.FoodPending)
function PR.UpgradesPending() return upgradesPending end

-- The rows this file reads and decodes (PR.ITEMS, Items.lua)
PR.ReadUpgrades, PR.DecodeUpgrades = ReadUpgrades, DecodeUpgrades
