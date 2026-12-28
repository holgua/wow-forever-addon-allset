-- Layer: game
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
local LABEL = {}        -- [bag] = its label
do
    local bags, reagent = tonumber(NUM_BAG_SLOTS) or 4, tonumber(NUM_REAGENTBAG_SLOTS) or 1
    for bag = 0, bags + reagent do
        local label
        if bag == 0 then label = "Backpack"
        elseif bag <= bags then label = "Bag " .. bag
        else label = reagent > 1 and ("Reagent bag " .. (bag - bags)) or "Reagent bag" end
        PR.BAG_SLOTS[#PR.BAG_SLOTS + 1] = { bag = bag, label = label, reagent = bag > bags }
        LABEL[bag] = label
    end
end

-- One bag slot as the game shows it now: { slot, bag, n (its slots), free (nil when the game doesn't say), itemID (0 for
-- the backpack, nil when the game doesn't say), kind (a special bag's type, "<class>.<subclass>", "?" when the game
-- doesn't say; nil for a normal bag) }; nil when the slot holds no bag or its size is hidden
local function BagInfo(c, slot)
    local bag = slot.bag
    local n = c.GetContainerNumSlots(bag)
    if not (type(n) == "number" and n > 0 and not PR.Secret(n)) then return nil end
    local f, family = c.GetContainerNumFreeSlots(bag)
    f, family = PR.Number(f), PR.Number(family)
    local inv = c.ContainerIDToInventoryID and bag > 0 and c.ContainerIDToInventoryID(bag)
    local itemID = bag == 0 and 0 or (inv and GetInventoryItemID and GetInventoryItemID("player", inv))
    itemID = PR.Number(itemID)
    local kind
    if slot.reagent or (family and family ~= 0) then
        local classID, subClassID
        if itemID and itemID > 0 and C_Item and C_Item.GetItemInfoInstant then
            classID, subClassID = select(6, C_Item.GetItemInfoInstant(itemID))
        end
        kind = (classID and subClassID) and (classID .. "." .. subClassID) or "?"
    end
    return { slot = slot, bag = bag, n = n, free = f, itemID = itemID, kind = kind }
end

-- The bags, read once per refresh (review, 5 Dec 2026: seven readers each walked every slot through C_Container, one
-- second after every loot). PR.BagSnapshot() gives { bags = { BagInfo, ... } } in bag order, nil without the container
-- API; PR.BagItems(bag) what is in one bag's slots, read on the first ask: [i] = false for an empty slot, else
-- { id, count, link }, each nil when the game hides it or doesn't say. Inside PR.WithBagSnapshot(fn) (a refresh of
-- this client's rows) every reader gets the same snapshot; outside one each call reads the bags again.
local snapshot, depth = nil, 0
function PR.WithBagSnapshot(fn)
    depth = depth + 1
    local ok, result, second = pcall(fn)
    depth = depth - 1
    if depth == 0 then snapshot = nil end
    if not ok then error(result, 0) end
    return result, second
end
function PR.BagSnapshot()
    if depth > 0 and snapshot ~= nil then return snapshot or nil end
    local c, s = C_Container, false
    if c and c.GetContainerNumSlots and c.GetContainerNumFreeSlots then
        s = { bags = {} }
        for _, slot in ipairs(PR.BAG_SLOTS) do
            local b = BagInfo(c, slot)
            if b then s.bags[#s.bags + 1] = b end
        end
    end
    if depth > 0 then snapshot = s end
    return s or nil
end
function PR.BagItems(b)
    if b.items then return b.items end
    local c, items = C_Container, {}
    if c and c.GetContainerItemInfo then
        for i = 1, b.n do
            local info = c.GetContainerItemInfo(b.bag, i)
            if info == nil then
                items[i] = false
            else
                local id, count, link = info.itemID, info.stackCount, info.hyperlink
                items[i] = { id = PR.Number(id), count = PR.Number(count),
                             link = type(link) == "string" and not PR.Secret(link) and link or nil }
            end
        end
    end
    b.items = items
    return items
end

function PR.ReadBags()
    local snap = PR.BagSnapshot()
    if not snap then return "unknown-api" end
    local free, total = 0, 0
    local kinds, byKind = {}, {}
    for _, b in ipairs(snap.bags) do
        local n, f, kind = b.n, b.free, b.kind
        if f then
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
function PR.ReadBagList()
    local snap = PR.BagSnapshot()
    if not snap then return "unknown-api" end
    local parts = {}
    for _, b in ipairs(snap.bags) do
        if b.free then
            parts[#parts + 1] = ("%d:%s:%d/%d%s"):format(b.bag, b.itemID and tostring(b.itemID) or "?", b.free, b.n,
                                                         b.kind and (":" .. b.kind) or "")
        end
    end
    return table.concat(parts, ",")
end

-- What is in each bag, for the bag window a click on a Bags row opens (onDemand, Holger, 4 Dec 2026): bags separated by
-- "/", each "<bag>:<bag's item ID>:<slots>[:<class>.<subclass>]=" (the same bag and special-bag type as bagList), then
-- its slots in order, comma-separated: "" an empty slot, "<item ID>", "x<count>" after a stack of more than one, and
-- "s<suffix ID>" after an item with a random suffix ("of the Monkey", from its link), "?" what the game didn't give.
-- Empty slots at a bag's end are left out: "0:0:16=4542x8,,2589x20,15210s1203/5:22250:6:1.11=765x4".
-- Since 28 Dec 2026 a last part, only when an item has bonus IDs: "/+" and "<bag>.<slot>:<bonus ID>[.<bonus ID>...]" for
-- each, comma-separated. On WoW Forever a random suffix ("of Healing") is one, and the link's suffix field is empty
-- (Equipment.lua): "0:0:16=4542x8,2632/+0.2:12920". An AllSet before that skips the part, since it isn't a bag's; behind
-- the item in its slot it would read the whole slot as unknown.
local BONUS_PART = "+"
local function SlotText(item)       -- and the item's bonus IDs, or nil
    if not item then return "" end
    local id, count, link = item.id, item.count, item.link
    if not id then return "?" end
    local text = tostring(id)
    if count and count > 1 then text = text .. "x" .. count end
    local _, suffix, bonus = PR.LinkExtras(link)
    if suffix then text = text .. "s" .. suffix end
    return text, bonus
end
function PR.ReadBagContents()
    local snap = PR.BagSnapshot()
    if not (snap and C_Container.GetContainerItemInfo) then return "unknown-api" end
    local bags, extras = {}, {}
    for _, b in ipairs(snap.bags) do
        if b.free then
            local n, items, slots, last = b.n, PR.BagItems(b), {}, 0
            for i = 1, n do
                local text, bonus = SlotText(items[i])
                slots[i] = text
                if bonus then extras[#extras + 1] = ("%d.%d:%s"):format(b.bag, i, table.concat(bonus, ".")) end
                if text ~= "" then last = i end
            end
            for i = n, last + 1, -1 do slots[i] = nil end
            bags[#bags + 1] = ("%d:%s:%d%s=%s"):format(b.bag, b.itemID and tostring(b.itemID) or "?", n,
                                                       b.kind and (":" .. b.kind) or "", table.concat(slots, ","))
        end
    end
    if #extras > 0 then bags[#bags + 1] = BONUS_PART .. table.concat(extras, ",") end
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
function PR.DecodeBagList(value)
    if value == nil or value:match("^unknown") then return { known = false, bags = {} } end
    local out = { known = true, bags = {} }
    for part in value:gmatch("[^,]+") do
        local bag, id, free, total, kind = part:match("^(%d+):([%d?]+):(%d+)/(%d+):?([%d.?]*)$")
        if bag then
            bag = tonumber(bag)
            out.bags[#out.bags + 1] = { bag = bag, label = LABEL[bag] or ("Bag " .. bag), itemID = tonumber(id),
                                        free = tonumber(free), total = tonumber(total), kind = kind ~= "" and kind or nil }
        end
    end
    return out
end

-- { known, bags = { { bag, label, itemID (0 the backpack, nil unknown), total, free, kind (nil for a normal bag),
--   slots = { [slot] = { itemID, count, suffix, bonus (a list of bonus IDs, or nil) } or { unknown = true } } } } }
-- A bag number or size the game doesn't have, or a bag twice, is left out: the bag window makes a slot for each one
local MAX_BAG, MAX_SLOTS = 20, 100
function PR.DecodeBagContents(value)
    if value == nil or value:match("^unknown") then return { known = false, bags = {} } end
    local out, seen = { known = true, bags = {} }, {}
    for part in value:gmatch("[^/]+") do
        local bag, id, total, kind, list = part:match("^(%d+):([%d?]+):(%d+):?([%d.?]*)=(.*)$")
        bag, total = tonumber(bag), tonumber(total)
        if bag and bag <= MAX_BAG and total <= MAX_SLOTS and not seen[bag] then
            local b = { bag = bag, label = LABEL[bag] or ("Bag " .. bag), itemID = tonumber(id), total = total,
                        free = total, kind = kind ~= "" and kind or nil, slots = {} }
            seen[bag] = b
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
    for entry in (value:match("/%" .. BONUS_PART .. "([^/]*)") or ""):gmatch("[^,]+") do
        local bag, slot, ids = entry:match("^(%d+)%.(%d+):([%d.]+)$")
        local b = seen[tonumber(bag)]
        local it = b and b.slots[tonumber(slot)]
        if it and it.itemID then it.bonus = PR.BonusIDs(ids) end
    end
    return out
end

-- { known, free, total (normal bags), types = { { kind, name, free, total }, ... } (special bags per type, in bag
-- order) }. Names are looked up here, once per row, so the panel reads only the cache.
function PR.DecodeBags(value)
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
