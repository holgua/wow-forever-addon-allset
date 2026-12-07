-- The test client's facts about one player: what the debug panel's Player tab showed until it went (6 Dec 2026), as
-- a fixed text from the cache, so the tests can check what each client holds about every player end to end: Player,
-- AllSet, Talents, Equipment, Consumables, Reagents, Bags, AddOns, each value with its source and age
-- (" · local, 41 s ago"). Test code only: loaded by mock.lua after the add-on, never shipped.
local PR = AllSet
-- One column: keys from ROW_X, KEY_W wide; values right-aligned, VALUE_W wide, so that "Player-6937-01F0ADB8 · local,
-- 0 s ago" or "32 of 54 free (59%) · local, 1 min 25 s ago" stays on one line
local KEY_W, VALUE_W = 170, 262                    -- a column 482 wide
local ROLE = { TANK = "Tank", HEALER = "Healer", DAMAGER = "Damage" }
local ROW_STATUS = { here = "Here", pending = "Checking...", older = "Unknown, older AllSet", newer = "Unknown, newer AllSet",
                     none = "None" }


-- "12 of 80 free (15%)". Rounded, but never 0% while a slot is free or 100% while one is taken.
local function FreeText(free, total)
    if total <= 0 then return ("%d of %d free"):format(free, total) end
    return ("%d of %d free (%d%%)"):format(free, total, PR.Percent(free, total))
end



-- The model's tables are reused (TreePanel.lua): E makes a row, L a list, Grp a category
local function L() return {} end
local function Add(rows, k, v) rows[#rows + 1] = { k, v }; return rows[#rows] end
local function Grp(name, rows, subs) return { name = name, rows = rows, subs = subs } end
local function One(name, k, v) local rows = {}; Add(rows, k, v); return Grp(name, rows) end

-- " · local, 41 s ago": where a value in the cache came from and when it was last written or received.
-- Nothing when the cache never held it.
-- A shared row held while a newer one is announced (PR.Row hands out the one held): " · newer on its way"
local function Tag(guid, key)
    local e = PR.CacheEntry(guid, key)
    if not (e and e.source) then return "" end
    local tag = " · " .. e.source .. ", " .. PR.Ago(GetTime() - e.updatedAt)
    if e.fp and e.heard and e.fp ~= e.heard then tag = tag .. " · newer on its way" end
    return tag
end

-- One row: a value with its source and age appended
local function Row(rows, label, value, guid, key)
    Add(rows, label, value .. Tag(guid, key))
end

local function PlayerGroup(guid)
    local g = PR.GameState(guid)
    local rows = L()
    Row(rows, "Name", PR.Get(guid, "game.displayName") or "Unknown", guid, "game.displayName")
    Row(rows, "Class", g.class or "Unknown", guid, "game.class")
    Row(rows, "Level", g.level and tostring(g.level) or "Unknown", guid, "game.level")
    Row(rows, "Role", ROLE[g.role] or "No role", guid, "game.role")
    Row(rows, "Location", g.zone or "Unknown", guid, "game.zone")
    return Grp("Player", rows)
end

local function AllSetGroup(guid)
    local protocol = PR.Get(guid, "allset.protocol")
    if protocol == "older" then protocol = "Older than " .. PR.PROTOCOL
    elseif protocol == "newer" then protocol = "Newer than " .. PR.PROTOCOL
    elseif protocol then protocol = tostring(protocol)
    else protocol = "Unknown" end
    local rows = L()
    -- One row for whether AllSet is installed and which one: the version, or why there is none
    local state, version = PR.State(guid), PR.Get(guid, "allset.version")
    if state == "missing" then Row(rows, "Version", "Not installed", guid, "allset.state")
    elseif version then Row(rows, "Version", version, guid, "allset.version")
    elseif state == "checking" then Row(rows, "Version", "Checking...", guid, "allset.state")
    else Row(rows, "Version", "Unknown", guid, "allset.version") end
    Row(rows, "Protocol Version", protocol, guid, "allset.protocol")
    return Grp("AllSet", rows)
end

-- Every add-on in the player's row, in their game's order: "Disabled (O)". The first row, "Loaded add-ons", carries
-- the row's source and age.
local function AddOnsGroup(guid)
    local row = PR.Row(guid, "addons")
    if not row then return One("AddOns", "Loaded add-ons", ROW_STATUS[PR.RowStatus(guid, "addons")]) end
    local rows = L()
    Add(rows, "Loaded add-ons", ("%d of %d"):format(row.loaded, #row.list) .. Tag(guid, "addons"))
    for _, a in ipairs(row.list) do
        Add(rows, a.folder, ("%s (%s)"):format(PR.AddOnStateInfo(a.letter).label, a.letter))
    end
    return Grp("AddOns", rows)
end

-- One row per kind of bag, the slots added up: "Normal bags" first (the backpack and every normal bag), with the row's
-- source and age, then each special bag type in bag order ("Reagent Bags" = "4 of 6 free (67%)").
local function Plural(name) return name:find("ch$") and (name .. "es") or (name .. "s") end
local function BagsGroup(guid)
    local row = PR.Row(guid, "space")
    if not row then return One("Bags", "Normal bags", ROW_STATUS[PR.RowStatus(guid, "space")]) end
    if not row.known then return One("Bags", "Normal bags", "Unknown, the game didn't say" .. Tag(guid, "space")) end
    local rows = L()
    Add(rows, "Normal bags", FreeText(row.free, row.total) .. Tag(guid, "space"))
    for _, t in ipairs(row.types) do
        t.plural = t.plural or Plural(t.name)                   -- once per row: no new string on every redraw
        Add(rows, t.plural, FreeText(t.free, t.total))
    end
    return Grp("Bags", rows)
end

-- Every equipment slot, in slot order, the same keys for every player: the item's name (its item ID while this
-- client's game hasn't loaded it), its item level and its durability, "Chest = Robe of the Moccasin · iLvl 27 · 55 of
-- 55 (100%)" (your own), "Chest = Robe of the Moccasin · iLvl 27 · about 85%" (another player's), "Finger 1 = Seal of Wrynn · iLvl 22", "Shirt = Not equipped". The first slot carries the row's source
-- and age. When there is no row, one row says why: "Equipped items = Checking...".
local PET_FOOD_STATUS = { older = "Unknown, older AllSet", newer = "Unknown, newer AllSet", pending = "Checking...", none = "None" }
-- The slots an item in the bags is a Pawn upgrade for (the pawn row): "Head, Finger 1", "None", or "No Pawn"
local function UpgradesRow(rows, guid)
    local row = PR.Row(guid, "pawn")
    if not row then Add(rows, "Pawn upgrades", PET_FOOD_STATUS[PR.RowStatus(guid, "pawn")] or "None"); return end
    if not row.known then Row(rows, "Pawn upgrades", "Unknown, the game didn't say", guid, "pawn"); return end
    if not row.pawn then Row(rows, "Pawn upgrades", "No Pawn", guid, "pawn"); return end
    if not row.text then
        local names = {}
        for _, slot in ipairs(PR.EQUIPMENT_SLOTS) do
            if row.slots[slot] then names[#names + 1] = PR.SlotName(slot) end
        end
        row.text = #names > 0 and table.concat(names, ", ") or "None"
    end
    Row(rows, "Pawn upgrades", row.text, guid, "pawn")
end
local function EquipmentGroup(guid)
    local row = PR.Gear(guid)
    local key = "Equipped items"
    if not row then return One("Equipment", key, ROW_STATUS[PR.RowStatus(guid, "equipment")]) end
    if not row.known then return One("Equipment", key, "Unknown, the game didn't say" .. Tag(guid, "equipment")) end
    local items = PR.Get(guid, "game.items")
    local rows = L()
    for i, slot in ipairs(PR.EQUIPMENT_SLOTS) do
        local s, value = row.slots[slot], "Not equipped"
        if s then
            s.text = s.text or {}             -- the text is kept on the row: no new string on every redraw
            local it = s.itemID and items and items[s.itemID]
            local name = it and it.name
            value = s.text[name or false]
            if not value then
                local item = name or (s.itemID and ("Item ID " .. s.itemID)) or "Unknown item"
                local level = s.itemLevel and ("iLvl " .. s.itemLevel) or "iLvl unknown"
                local d = s.durability
                if d and d.step then           -- another player's: a 5% step, in the panel's words
                    value = ("%s · %s · %s"):format(item, level, PR.DurabilityWords(d))
                elseif d then
                    value = ("%s · %s · %d of %d (%d%%)"):format(item, level, d[1], d[2], PR.Percent(d[1], d[2]))
                elseif d == false then
                    value = ("%s · %s · Durability unknown"):format(item, level)
                else
                    value = ("%s · %s"):format(item, level)
                end
                s.text[name or false] = value
            end
        end
        if i == 1 then value = value .. Tag(guid, "equipment") end
        Add(rows, PR.SlotName(slot), value)
    end
    UpgradesRow(rows, guid)
    return Grp("Equipment", rows)
end

-- Unspent talent points: "2 · network, 12 s ago". The class trainer: the level of the last visit AllSet saw, and the
-- trainer spells the player has the level for and hasn't learned, "5 · after the visit from level 18".
local function RowValue(guid, item, fmt)
    local row = PR.Row(guid, item)
    if not PR.HasRow(guid, item) then             -- the row held counts, also while a newer one is on its way
        local status = PR.RowStatus(guid, item)
        return ROW_STATUS[status] .. (status == "older" and Tag(guid, item) or "")
    end
    return fmt(row) .. Tag(guid, item)
end
local function NotKnown(t) return t.seen == false and "Unknown, not seen at a class trainer" or "Unknown, the game didn't say" end
local function TalentsGroup(guid)
    local rows = L()
    Add(rows, "Unspent talent points", RowValue(guid, "unspentTalentPoints", function(n)
        return n == nil and "Unknown, the game didn't say" or tostring(n) end))
    Add(rows, "Last class trainer visit", RowValue(guid, "trainer", function(t)
        return t.known and ("Level " .. t.visit) or NotKnown(t) end))
    Add(rows, "Spells to learn", RowValue(guid, "trainer", function(t)
        if not t.known then return NotKnown(t) end
        if t.count == 0 then return "None" end
        return t.new and ("%d · after the visit from level %d"):format(t.count, t.new) or (t.count .. " · none after the visit")
    end))
    -- every weapon skill the player knows, Shield and Dual Wield too, by name in PR.WEAPON_SKILLS' order
    Add(rows, "Weapon skills", RowValue(guid, "weaponSkills", function(k)
        if not k.known then return "Unknown, the game didn't say" end
        local names = {}
        for _, w in ipairs(PR.WEAPON_SKILLS) do if k.skills[w.code] then names[#names + 1] = w.name end end
        return #names == 0 and "None" or table.concat(names, ", ")
    end))
    return Grp("Talents", rows)
end

-- The class reagent, the same keys for every player: which reagent and its item IDs, the count with the row's source
-- and age, the list version.
local itemIDs = {}      -- [reagent definition] = "17034, 17035": made once
local function ReagentsGroup(guid)
    local def = PR.REAGENTS[PR.Get(guid, "game.classFile") or ""]
    local status = PR.RowStatus(guid, "reagents")
    local row = PR.Row(guid, "reagents")
    local items = "None"
    if def and def.ammo then items = "The ammo slot's item"
    elseif def then
        if not itemIDs[def] then
            local ids = {}
            for _, c in ipairs(def.counts) do ids[#ids + 1] = tostring(c.item) end
            itemIDs[def] = table.concat(ids, ", ")
        end
        items = itemIDs[def]
    end
    local count = "None"
    if row then
        if not row.known then count = "Unknown, the game didn't say"
        elseif row.newer then count = "Unknown, newer AllSet"
        elseif not row.learned then count = "No spell uses it yet"
        else count = tostring(row.count) end
        count = count .. Tag(guid, "reagents")
    elseif def then
        count = ROW_STATUS[status] .. (status == "older" and Tag(guid, "reagents") or "")
    end
    local rows = L()
    Add(rows, "Reagent", def and def.label or "None")
    Add(rows, "Item IDs", items)
    Add(rows, "Count", count)
    Add(rows, "List version", row and (row.newer and "Newer than " or "") .. PR.REAGENT_LIST or "None")
    return Grp("Reagents", rows)
end

-- Buff food, plain food, drinks, health potions, mana potions and Healthstones as the food row has them, raw (facts,
-- no limits applied: Holger, 5 Dec 2026, the rules apply them): each required level with its count, "20 (level 45), 4
-- (level 5)", a potion with what one restores, "5 (level 35, restores 500 health)" (a Rejuvenation Potion's
-- health, the rules judge it by that). Each row with the source and age of the
-- food row. No Drinks and no Mana potions row for a player without mana. Pet food last, for a hunter only, from the
-- petFood row: the pet's level, then each item level with its count.
local FOOD_KINDS = { { "Buff food", "buff" }, { "Plain food", "food" }, { "Drinks", "drink", true },
                     { "Health potions", "health" }, { "Mana potions", "mana", true }, { "Healthstones", "stone" } }
local function FoodEntries(row, kind)
    local order, sum = {}, {}          -- one part per required level and amount, by level (an item that is plain food
    for _, e in ipairs(row.entries) do -- and a drink is its own entry in the row)
        if e[kind] then
            local text = e.amount and ("level %d, restores %d %s"):format(e.level, e.amount, e.health and "health" or "mana")
                or ("level %d"):format(e.level)
            if not sum[text] then sum[text] = 0; order[#order + 1] = { text = text, level = e.level, amount = e.amount or 0 } end
            sum[text] = sum[text] + e.count
        end
    end
    table.sort(order, function(x, y) if x.level ~= y.level then return x.level < y.level end return x.amount < y.amount end)
    local parts = {}
    for i, o in ipairs(order) do parts[i] = ("%d (%s)"):format(sum[o.text], o.text) end
    return #parts > 0 and table.concat(parts, ", ") or "None"
end
local function PetFoodEntries(row)
    local parts = {}
    for _, e in ipairs(row.items) do parts[#parts + 1] = ("%d (item level %d)"):format(e.count, e.itemLevel) end
    return ("Pet level %d: %s"):format(row.level, #parts > 0 and table.concat(parts, ", ") or "none")
end
local function PetFoodRow(rows, guid)
    if PR.Get(guid, "game.classFile") ~= "HUNTER" then return end
    local row = PR.Row(guid, "petFood")
    if not row then Add(rows, "Pet food", PET_FOOD_STATUS[PR.RowStatus(guid, "petFood")] or "None")
    elseif not row.known then Row(rows, "Pet food", "Unknown, the game didn't say", guid, "petFood")
    elseif not row.pet then Row(rows, "Pet food", "No pet out", guid, "petFood")
    else Row(rows, "Pet food", PetFoodEntries(row), guid, "petFood") end
end
local function FoodGroup(guid)
    local row = PR.Row(guid, "food")
    local rows = L()
    if not row or not row.known then
        local status = row and ("Unknown, the game didn't say" .. Tag(guid, "food")) or ROW_STATUS[PR.RowStatus(guid, "food")]
        Add(rows, "Buff food", status)
        Add(rows, "Plain food", status)
        Add(rows, "Health potions", status)
        Add(rows, "Healthstones", status)
    else
        for _, k in ipairs(FOOD_KINDS) do
            if row.mana or not k[3] then Row(rows, k[1], FoodEntries(row, k[2]), guid, "food") end
        end
    end
    PetFoodRow(rows, guid)
    return Grp("Consumables", rows)
end

-- FACTS(guid): { name, groups = { "Player: Name = ...; Class = ...", ... }, rows = { ["Player/Class"] = "Druid · local, 0 s ago" } },
-- or nil when the player isn't in the group; reads the game's view of them into the cache first, as a panel does
function FACTS(guid)
    if PR.RefreshMember then PR.RefreshMember(guid) end
    if not (PR.HasPlayer(guid) and PR.Get(guid, "game.unit")) then return nil end
    local groups = { PlayerGroup(guid), AllSetGroup(guid), TalentsGroup(guid), EquipmentGroup(guid), FoodGroup(guid),
                     ReagentsGroup(guid), BagsGroup(guid), AddOnsGroup(guid) }
    local out = { name = PR.Get(guid, "game.displayName") or PR.Get(guid, "game.name"), groups = {}, rows = {} }
    for i, g in ipairs(groups) do
        local parts = {}
        for _, r in ipairs(g.rows) do
            parts[#parts + 1] = r[1] .. " = " .. r[2]
            out.rows[g.name .. "/" .. r[1]] = r[2]
        end
        out.groups[i] = g.name .. ": " .. table.concat(parts, "; ")
    end
    return out
end

-- LOAD_CHARACTER(guid, key, literal, source): one line of a character fingerprint (CharacterFingerprint.lua, saved by
-- /allset selftest) put into this client's cache, as the network or the game would have: a shared row with its
-- fingerprint and the one announced, any other key as a value. source, when given, replaces a row's saved one (your
-- own rows were local on your client; on this one they are another player's, from the network).
function LOAD_CHARACTER(guid, key, literal, source)
    local chunk = assert(loadstring("return " .. literal))
    setfenv(chunk, {})
    local e = chunk()
    if PR.ITEM_BY_NAME[key] then
        if e.fp then PR.PutRow(guid, key, e.fp, e.value, e.unknown, source or e.source or "network") end
        if e.heard or e.fp then PR.SetHeard(guid, key, e.heard or e.fp) end
    elseif e.source then
        PR.Put(guid, key, e.value, e.source)          -- what a client finds out itself: local on every client
    end
end
