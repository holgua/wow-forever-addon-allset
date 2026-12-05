-- AllSet: bags, read on this client and decoded on every other: the space row (free and total slots), bagList
-- (each bag) and bagContents (every slot, for BagWindow.lua). Schema: Items.lua.
local _, ns = ...
local PR = ns.PR

-- Bag space, added up on this client per kind of bag: "<free>/<total>" for the normal bags (the backpack and every
-- normal bag together), then ",<class>.<subclass>:<free>/<total>" (the bag's item class) for each type of special
-- bag, in bag order, its bags added up: "8/30,1.1:4/24,1.11:18/18". "?" for a special bag whose type the game
-- doesn't say (Holger, 3 Dec 2026). "unknown" when the game
-- has no container API. A bag is special when the game gives it a bag family (only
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

-- One bag slot: its slots and free slots, the bag's item ID (0 for the backpack, nil when the game doesn't say) and,
-- for a special bag, its type ("<class>.<subclass>", "?" when the game doesn't say); nil when the slot holds no bag
local function BagInfo(slot)
    local c, bag = C_Container, slot.bag
    local n = c.GetContainerNumSlots(bag)
    local f, family = c.GetContainerNumFreeSlots(bag)
    if not (type(n) == "number" and n > 0 and not PR.Secret(n) and type(f) == "number" and not PR.Secret(f)) then return end
    local inv = c.ContainerIDToInventoryID and bag > 0 and c.ContainerIDToInventoryID(bag)
    local itemID = bag == 0 and 0 or (inv and GetInventoryItemID and GetInventoryItemID("player", inv))
    if PR.Secret(itemID) or type(itemID) ~= "number" then itemID = nil end
    local kind
    if slot.reagent or (type(family) == "number" and not PR.Secret(family) and family ~= 0) then
        local classID, subClassID
        if itemID and itemID > 0 and C_Item and C_Item.GetItemInfoInstant then
            classID, subClassID = select(6, C_Item.GetItemInfoInstant(itemID))
        end
        kind = (classID and subClassID) and (classID .. "." .. subClassID) or "?"
    end
    return n, f, itemID, kind
end

local function ReadBags()
    local c = C_Container
    if not (c and c.GetContainerNumSlots and c.GetContainerNumFreeSlots) then return "unknown-api" end
    local free, total = 0, 0
    local kinds, byKind = {}, {}
    for _, slot in ipairs(PR.BAG_SLOTS) do
        local n, f, _, kind = BagInfo(slot)
        if n then
            if kind then
                local t = byKind[kind]
                if not t then
                    t = { kind = kind, free = 0, total = 0 }
                    byKind[kind] = t
                    kinds[#kinds + 1] = t
                end
                t.free, t.total = t.free + f, t.total + n
            else
                free, total = free + f, total + n
            end
        end
    end
    local parts = { ("%d/%d"):format(free, total) }
    for _, t in ipairs(kinds) do parts[#parts + 1] = ("%s:%d/%d"):format(t.kind, t.free, t.total) end
    return table.concat(parts, ",")
end

-- Each bag on its own, for the Bags bars' tooltips (onDemand, Holger, 3 Dec 2026): "<bag>:<item ID>:<free>/<total>",
-- and ":<class>.<subclass>" after a special bag (the same test as the space row), comma-separated in bag order:
-- "0:0:2/16,1:4245:2/14,5:22250:4/12:1.11". The backpack's item ID is 0, "?" when the game doesn't say.
local function ReadBagList()
    local c = C_Container
    if not (c and c.GetContainerNumSlots and c.GetContainerNumFreeSlots) then return "unknown-api" end
    local parts = {}
    for _, slot in ipairs(PR.BAG_SLOTS) do
        local n, f, itemID, kind = BagInfo(slot)
        if n then
            parts[#parts + 1] = ("%d:%s:%d/%d%s"):format(slot.bag, itemID and tostring(itemID) or "?", f, n,
                                                         kind and (":" .. kind) or "")
        end
    end
    return table.concat(parts, ",")
end

-- What is in each bag, for the bag window a click on a Bags row opens (onDemand, Holger, 4 Dec 2026): bags separated by
-- "/", each "<bag>:<bag's item ID>:<slots>[:<class>.<subclass>]=" (the same bag and special-bag type as bagList), then
-- its slots in order, comma-separated: "" an empty slot, "<item ID>", "x<count>" after a stack of more than one, and
-- "s<suffix ID>" after an item with a random suffix ("of the Monkey", from its link), "?" what the game didn't give.
-- Empty slots at a bag's end are left out: "0:0:16=4542x8,,2589x20,15210s1203/5:22250:6:1.11=765x4".
local function SlotText(c, bag, i)
    local info = c.GetContainerItemInfo(bag, i)
    if info == nil then return "" end
    local id, count, link = info.itemID, info.stackCount, info.hyperlink
    if type(id) ~= "number" or PR.Secret(id) then return "?" end
    local text = tostring(id)
    if type(count) == "number" and not PR.Secret(count) and count > 1 then text = text .. "x" .. count end
    local suffix = type(link) == "string" and not PR.Secret(link)
        and link:match("item:%-?%d+:%-?%d*:%-?%d*:%-?%d*:%-?%d*:%-?%d*:(%-?%d+)")
    if suffix and suffix ~= "0" then text = text .. "s" .. suffix end
    return text
end
local function ReadBagContents()
    local c = C_Container
    if not (c and c.GetContainerNumSlots and c.GetContainerNumFreeSlots and c.GetContainerItemInfo) then
        return "unknown-api"
    end
    local bags = {}
    for _, slot in ipairs(PR.BAG_SLOTS) do
        local n, _, itemID, kind = BagInfo(slot)
        if n then
            local slots, last = {}, 0
            for i = 1, n do
                local text = SlotText(c, slot.bag, i)
                slots[i] = text
                if text ~= "" then last = i end
            end
            for i = n, last + 1, -1 do slots[i] = nil end
            bags[#bags + 1] = ("%d:%s:%d%s=%s"):format(slot.bag, itemID and tostring(itemID) or "?", n,
                                                       kind and (":" .. kind) or "", table.concat(slots, ","))
        end
    end
    return table.concat(bags, "/")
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

-- { known, bags = { { bag, label, itemID (0 the backpack, nil unknown), free, total, kind (nil for a normal bag) } } }
local function DecodeBagList(value)
    if value == nil or value:match("^unknown") then return { known = false, bags = {} } end
    local label = {}
    for _, slot in ipairs(PR.BAG_SLOTS) do label[slot.bag] = slot.label end
    local out = { known = true, bags = {} }
    for part in value:gmatch("[^,]+") do
        local bag, id, free, total, kind = part:match("^(%d+):([%d?]+):(%d+)/(%d+):?([%d.?]*)$")
        if bag then
            bag = tonumber(bag)
            out.bags[#out.bags + 1] = { bag = bag, label = label[bag] or ("Bag " .. bag), itemID = tonumber(id),
                                        free = tonumber(free), total = tonumber(total), kind = kind ~= "" and kind or nil }
        end
    end
    return out
end

-- { known, bags = { { bag, label, itemID (0 the backpack, nil unknown), total, free, kind (nil for a normal bag),
--   slots = { [slot] = { itemID, count, suffix } or { unknown = true } } } } }
local function DecodeBagContents(value)
    if value == nil or value:match("^unknown") then return { known = false, bags = {} } end
    local label = {}
    for _, slot in ipairs(PR.BAG_SLOTS) do label[slot.bag] = slot.label end
    local out = { known = true, bags = {} }
    for part in value:gmatch("[^/]+") do
        local bag, id, total, kind, list = part:match("^(%d+):([%d?]+):(%d+):?([%d.?]*)=(.*)$")
        if bag then
            bag, total = tonumber(bag), tonumber(total)
            local b = { bag = bag, label = label[bag] or ("Bag " .. bag), itemID = tonumber(id), total = total,
                        free = total, kind = kind ~= "" and kind or nil, slots = {} }
            local i = 0
            for text in (list .. ","):gmatch("([^,]*),") do
                i = i + 1
                if i > total then break end
                if text == "?" then
                    b.slots[i] = { unknown = true }; b.free = b.free - 1
                elseif text ~= "" then
                    local item, count, suffix = text:match("^(%d+)x?(%d*)s?(%-?%d*)$")
                    if item then
                        b.slots[i] = { itemID = tonumber(item), count = tonumber(count) or 1, suffix = tonumber(suffix) }
                    else
                        b.slots[i] = { unknown = true }
                    end
                    b.free = b.free - 1
                end
            end
            out.bags[#out.bags + 1] = b
        end
    end
    return out
end

-- { known, free, total (normal bags), types = { { kind, name, free, total }, ... } (special bags per type, in bag
-- order) }. Names are looked up here, once per row, so the panel reads only the cache.
local function DecodeBags(value)
    if value == "unknown" or value == nil then return { known = false, free = 0, total = 0, types = {} } end
    local out = { known = true, free = 0, total = 0, types = {} }
    for part in value:gmatch("[^,]+") do
        local kind, free, total = part:match("^([%d.?]+):(%d+)/(%d+)$")
        if not kind then
            free, total = part:match("^(%d+)/(%d+)$")
            if free then out.free, out.total = tonumber(free), tonumber(total) end
        else
            out.types[#out.types + 1] = { kind = kind, name = PR.BagTypeName(kind), free = tonumber(free),
                                          total = tonumber(total) }
        end
    end
    return out
end

-- The rows this file reads and decodes (PR.ITEMS, Items.lua)
PR.ReadBags, PR.DecodeBags = ReadBags, DecodeBags
PR.ReadBagList, PR.DecodeBagList = ReadBagList, DecodeBagList
PR.ReadBagContents, PR.DecodeBagContents = ReadBagContents, DecodeBagContents
