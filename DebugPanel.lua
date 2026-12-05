-- AllSet: the debug panel, opened by /allset debug for your target in the group or yourself. Five tabs on top:
--   Player   everything AllSet holds about one player, as a collapsible tree like the game's Statistics tab, one
--            category per group: Player (what the game shows), AllSet (version, protocol), Talents (unspent talent
--            points, the class trainer), Equipment (every equipment slot: item, item level, durability; Pawn
--            upgrades), Consumables (buff food, plain food, drinks, health potions, mana potions, a hunter's pet
--            food), Reagents (the class reagent: item IDs, count, list version), Bags (normal bags together, each
--            special bag type) and AddOns (every add-on with its state and letter)
--   Cache    the cache as a whole, the same for every player: values, size, sync, the group table (each player's
--            rows as this client holds them), unknown values, the keys read and written most and least
--   Network  this client's add-on messages: combat and lockdown, the send queue, the last check, the last minute's
--            load, response times, problems, the largest messages
--   Settings the saved file: its format and mode, what was dropped on load, every saved key (Settings.lua)
--   Changelog what changed in each version, newest first (Changelog.lua)
-- (Holger, 4 Dec 2026: the Cache and Network tabs only show data AllSet already keeps.)
-- Plain state only: no rule results, no verdict, no colours for pass or fail. Chat lines show those.
-- Every value on the Player tab comes from the cache and carries its source and age: "· local, 41 s ago". A
-- category whose rows all come from one cache entry carries it once, on its first row.
-- It only formats; text is never cut short. The categories flow, in order, into as few columns as it takes to fit
-- the screen's height, as many as the screen is wide; only a panel that still doesn't fit scrolls.
local _, ns = ...
local PR = ns.PR

-- One column: keys from ROW_X, KEY_W wide; values right-aligned, VALUE_W wide, so that "Player-6937-01F0ADB8 · local,
-- 0 s ago" or "32 of 54 free (59%) · local, 1 min 25 s ago" stays on one line
local KEY_W, VALUE_W = 170, 262                    -- a column 482 wide
local ROLE = { TANK = "Tank", HEALER = "Healer", DAMAGER = "Damage" }
local ROW_STATUS = { here = "Here", pending = "Checking...", older = "Unknown, older AllSet", newer = "Unknown, newer AllSet",
                     none = "None" }


-- "12 of 80 free (15%)". Rounded, but never 0% while a slot is free or 100% while one is taken.
function PR.FreeText(free, total)
    if total <= 0 then return ("%d of %d free"):format(free, total) end
    return ("%d of %d free (%d%%)"):format(free, total, PR.Percent(free, total))
end

-- "8 s ago", "2 min 10 s ago", "1 h 5 min ago"
function PR.Ago(seconds)
    seconds = math.max(0, math.floor(seconds))
    if seconds < 60 then return seconds .. " s ago" end
    local m = math.floor(seconds / 60)
    if m < 60 then return ("%d min %d s ago"):format(m, seconds % 60) end
    return ("%d h %d min ago"):format(math.floor(m / 60), m % 60)
end


-- The model's tables are reused (TreePanel.lua): E makes a row, L a list, Grp a category
local pool = PR.ModelPool()
local E, L, Add, Grp, One, Reuse = pool.E, pool.L, pool.Add, pool.Grp, pool.One, pool.Reuse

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
    Add(rows, "Normal bags", PR.FreeText(row.free, row.total) .. Tag(guid, "space"))
    for _, t in ipairs(row.types) do
        t.plural = t.plural or Plural(t.name)                   -- once per row: no new string on every redraw
        Add(rows, t.plural, PR.FreeText(t.free, t.total))
    end
    return Grp("Bags", rows)
end

-- Every equipment slot, in slot order, the same keys for every player: the item's name (its item ID while this
-- client's game hasn't loaded it), its item level and its durability, "Chest = Robe of the Moccasin · iLvl 27 · 55 of
-- 55 (100%)", "Finger 1 = Seal of Wrynn · iLvl 22", "Shirt = Not equipped". The first slot carries the row's source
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
    local row = PR.Row(guid, "equipment")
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
                if d then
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

-- The Cache tab: the cache as a whole, the same for every player's panel. Built only while it shows, from the entries
-- themselves (PR.Uncounted: looking doesn't count as a read).
--   Summary          Values (every entry that holds a written value, how many local and network), Size (the bytes the
--                    values hold, an estimate), Last update, Oldest value, Players in sync (the others with why)
--   Group table      one line per player in group order: their answer to the last check, the last message heard from
--                    them, each shared item's row as this client holds it, their values and size; a cell's tooltip has
--                    its entry (fingerprints held and announced, asks, parts arriving)
--   Unknown values   per player, each row whose value the game didn't give, with why
--   Reads and writes the three most and least read and written keys, with how often on average
local function Name(guid)
    local e = PR.Peek(guid, "game.displayName") or PR.Peek(guid, "game.name")
    return e and e.value or guid
end

local function Bytes(v, seen)
    local t = type(v)
    if t == "string" then return #v end
    if t == "number" then return 8 end
    if t == "boolean" then return 1 end
    if t ~= "table" or seen[v] then return 0 end
    seen[v] = true
    local n = 0
    for k, x in pairs(v) do n = n + Bytes(k, seen) + Bytes(x, seen) end
    return n
end
local function Size(bytes)
    if bytes < 1024 then return bytes .. (bytes == 1 and " byte" or " bytes") end
    return ("%.1f KB"):format(bytes / 1024)
end

-- Whether this player sends the item at all: the reagent only for a class with one, pet food only for a Hunter
local function Sends(guid, name)
    local e = PR.Peek(guid, "game.classFile")
    local class = e and e.value or ""
    if name == "reagents" then return PR.REAGENTS[class] ~= nil end
    if name == "petFood" then return class == "HUNTER" end
    return true
end

-- Why a player isn't in sync, or nil when every row they send is held as they announced it
local function OutOfSync(guid)
    if guid == PR.myGUID then return nil end
    local state = PR.State(guid)
    if state == "offline" then return "Offline" end
    if state == "missing" then return "No AllSet" end
    if state == "checking" then return "Checking" end
    if PR.Get(guid, "allset.protocol") == "older" then return "older AllSet" end
    local waiting, older
    for _, item in ipairs(PR.ITEMS) do
        if not item.onDemand and Sends(guid, item.name) then      -- an onDemand row is fetched only on hover
            local status = PR.RowStatus(guid, item.name)
            if status == "older" then older = true
            elseif status ~= "here" then
                waiting = waiting and (waiting .. ", " .. item.name) or item.name
            end
        end
    end
    if waiting then return PR.hasChecked and ("waiting for " .. waiting) or "no check this session" end
    if older then return "older AllSet" end
end

-- How often on average since the first one: "every 30 s", "every 4 min", "once"
local function Every(c, now)
    if c.n == 1 then return "once" end
    local gap = (now - c.first) / c.n
    if gap <= 0 then return "all at once" end
    if gap < 0.1 then return "more than 10 a second" end
    if gap < 10 then
        local text = ("%.1f"):format(gap):gsub("%.0$", "")
        return "every " .. text .. " s"
    end
    if gap < 120 then return ("every %d s"):format(math.floor(gap + 0.5)) end
    if gap < 7200 then return ("every %d min"):format(math.floor(gap / 60 + 0.5)) end
    return ("every %d h"):format(math.floor(gap / 3600 + 0.5))
end

-- The three keys read (or written) most and least: "412 reads · every 1 s". Every key the cache holds now counts,
-- with 0 when it was never read; a key in Most isn't repeated in Least.
local TOP = 3
local function Counted(counts, present, noun, nouns)
    local keys = {}
    for key in pairs(present) do keys[#keys + 1] = key end
    for key in pairs(counts) do if not present[key] then keys[#keys + 1] = key end end
    local function n(key) return counts[key] and counts[key].n or 0 end
    table.sort(keys, function(x, y) if n(x) ~= n(y) then return n(x) > n(y) end return x < y end)
    local most, least = L(), L()
    local shown = {}
    local function Line(rows, key)
        local c = counts[key]
        if not c then Add(rows, key, "0 " .. nouns); return end
        Add(rows, key, ("%d %s · %s"):format(c.n, c.n == 1 and noun or nouns, Every(c, GetTime())))
    end
    for i = 1, math.min(TOP, #keys) do Line(most, keys[i]); shown[keys[i]] = true end
    table.sort(keys, function(x, y) if n(x) ~= n(y) then return n(x) < n(y) end return x < y end)
    for _, key in ipairs(keys) do
        if #least == TOP then break end
        if not shown[key] then Line(least, key) end
    end
    if #most == 0 then Add(most, "None", "") end
    if #least == 0 then Add(least, "None", "") end
    return most, least
end

-- The players in group order (yourself alone when not in a group); anyone the cache holds who isn't in the roster
-- (an encounter keeps a GUID secret) after them
local function Players()
    local list, seen = {}, {}
    for _, m in ipairs(PR.Roster()) do
        if PR.HasPlayer(m.guid) and not seen[m.guid] then list[#list + 1] = m.guid; seen[m.guid] = true end
    end
    local rest = {}
    for guid in PR.EachPlayer() do if not seen[guid] then rest[#rest + 1] = guid end end
    table.sort(rest, function(a, b) return Name(a) < Name(b) end)
    for _, guid in ipairs(rest) do list[#list + 1] = guid end
    return list
end

-- What an equipped item can lack, in the Unknown values list
local EQUIPMENT_UNKNOWN = { { "itemID", "item ID unknown" }, { "itemLevel", "item level unknown" },
                            { "durability", "durability unknown" } }

-- The Group table's column names for the shared items (Items.lua); an item not named here shows its key
local ITEM_LABEL = { addons = "AddOns", unspentTalentPoints = "Talents", space = "Bags", equipment = "Equipment",
                     reagents = "Reagents", food = "Food", petFood = "Pet food", bagList = "Bag list",
                     foodList = "Food list", pawn = "Pawn", trainer = "Trainer", spells = "Spells",
                     weaponSkills = "Weapons",
                     bagContents = "Bag contents", talents = "Talent trees" }
-- The rows fetched only while the bag window shows them (a click on a Bags row); the other onDemand rows on hover
-- but talents, fetched while the details panel shows the player ("on open")
local ON_CLICK = { bagContents = true }
local ON_OPEN = { talents = true }
local CHECK_ANSWER = { you = "you", answered = "answered", noanswer = "no answer", waiting = "waiting",
                       offline = "offline" }
local GRID_NOTE = "Check: their answer to the last check. Last heard: the last message from them. Then one column per "
    .. "shared item. held: the row as announced · newer: a row is held and shown, a newer one is announced · 2/3: "
    .. "parts here of the row arriving · asked 2: asked twice for it · gave up: asked " .. (PR.ASK_TRIES or 6)
    .. " times, it never arrived · announced: not asked for yet · on hover, on click, on open: fetched only while the "
    .. "details panel's tooltip, the bag window or the details panel shows it · no row: this class doesn't send it · none: nothing held or "
    .. "announced · older AllSet: their AllSet doesn't send it. Hover a cell for its entry."

-- A cell of the Group table: the row of one item for one player as this client holds it, and whether it is the usual
-- state (grey)
local function CellText(guid, item)
    if not Sends(guid, item.name) then return "no row", true end
    local status = PR.RowStatus(guid, item.name)
    if status == "here" then return "held", true end
    if status == "none" then return "none", false end
    if status == "older" then return "older AllSet", false end
    if status == "newer" then return "newer AllSet", false end
    local e = PR.Peek(guid, item.name)
    local detail
    local usual = false
    local got, total = PR.PartsArriving(guid, item.name, e.heard)
    local asked, tries = PR.AskState(guid, item.name)
    if got then detail = ("%d/%d"):format(got, total)
    elseif asked == "gave up" then detail = "gave up"
    elseif asked then detail = "asked " .. tries
    elseif item.onDemand then detail, usual = ON_CLICK[item.name] and "on click" or ON_OPEN[item.name] and "on open" or "on hover", true
    else detail = "announced" end
    if e.fp then return "newer, " .. detail, false end
    return detail, usual
end

local function SummaryGroup(players)
    local rows = L()
    local now = GetTime()
    local all, byLocal, byNet, bytes, seen = 0, 0, 0, 0, {}
    local oldest, oldestGUID, oldestKey
    for _, guid in ipairs(players) do
        for key, e in PR.EachEntry(guid) do
            if e.source and e.value ~= nil then             -- a key written nil holds no value
                all = all + 1
                if e.source == "network" then byNet = byNet + 1 else byLocal = byLocal + 1 end
                bytes = bytes + Bytes(e.value, seen)
                if not oldest or e.updatedAt < oldest or (e.updatedAt == oldest and key < oldestKey) then
                    oldest, oldestGUID, oldestKey = e.updatedAt, guid, key
                end
            end
        end
    end
    Add(rows, "Values", ("%d · %d local, %d network"):format(all, byLocal, byNet))
    Add(rows, "Size", Size(bytes))
    Add(rows, "Last update", PR.lastWriteAt and PR.HasPlayer(PR.lastWriteGUID)
        and ("%s · %s, %s"):format(PR.Ago(now - PR.lastWriteAt), PR.lastWriteKey, Name(PR.lastWriteGUID)) or "None")
    Add(rows, "Oldest value", oldest and ("%s · %s, %s"):format(PR.Ago(now - oldest), oldestKey, Name(oldestGUID))
        or "None")
    local inSync, missing = 0, nil
    for _, guid in ipairs(players) do
        local why = OutOfSync(guid)
        if why then
            local text = ("%s (%s)"):format(Name(guid), why)
            missing = missing and (missing .. ", " .. text) or text
        else
            inSync = inSync + 1
        end
    end
    Add(rows, "Players in sync", ("%d of %d"):format(inSync, #players) .. (missing and (" · Missing: " .. missing) or ""))
    return Grp("Summary", rows)
end

local function GroupTable(players, closed)
    local g = pool.Grid("Group table", GRID_NOTE)
    if closed then return g end
    local head = g.head
    head[1], head[2], head[3] = "Player", "Check", "Last heard"
    for _, item in ipairs(PR.ITEMS) do head[#head + 1] = ITEM_LABEL[item.name] or item.name end
    head[#head + 1] = "Values"
    head[#head + 1] = "Size"
    local now = GetTime()
    for _, guid in ipairs(players) do
        local r = pool.GridRow(g)
        pool.GridCell(r, Name(guid))
        local answer = PR.Get(guid, "check.answer")
        pool.GridCell(r, CHECK_ANSWER[answer] or "none", answer == "you" or answer == "answered")
        local heard = PR.Get(guid, "allset.heardAt")
        pool.GridCell(r, heard and PR.Ago(now - heard) or "none")
        for _, item in ipairs(PR.ITEMS) do
            local text, usual = CellText(guid, item)
            pool.GridCell(r, text, usual, E(guid, item.name))
        end
        local n, bytes, seen = 0, 0, {}
        for _, e in PR.EachEntry(guid) do
            if e.source and e.value ~= nil then n = n + 1; bytes = bytes + Bytes(e.value, seen) end
        end
        pool.GridCell(r, tostring(n))
        pool.GridCell(r, Size(bytes))
    end
    return g
end

local function UnknownGroup(players)
    local u = L()
    for _, guid in ipairs(players) do
        for _, item in ipairs(PR.ITEMS) do
            local e = PR.Peek(guid, item.name)
            if e and e.fp and e.unknown then
                Add(u, Name(guid), item.name .. " · " .. (PR.UNKNOWN_WHY[e.unknown] or PR.UNKNOWN_WHY[""]))
            elseif item.name == "equipment" and e and e.fp and type(e.value) == "table" and e.value.slots then
                -- What the game didn't give for an equipped item: "equipment · item level unknown: Shoulder"
                for _, what in ipairs(EQUIPMENT_UNKNOWN) do
                    local slots
                    for _, slot in ipairs(PR.EQUIPMENT_SLOTS) do
                        local s = e.value.slots[slot]
                        if s and s[what[1]] == false then
                            slots = slots and (slots .. ", " .. PR.SlotName(slot)) or PR.SlotName(slot)
                        end
                    end
                    if slots then Add(u, Name(guid), "equipment · " .. what[2] .. ": " .. slots) end
                end
            end
        end
    end
    if #u == 0 then Add(u, "None", "") end
    return Grp("Unknown values", u)
end

local function ReadsGroup()
    local present = {}
    for guid in PR.EachPlayer() do for key in PR.EachEntry(guid) do present[key] = true end end
    local subs = L()
    local mostRead, leastRead = Counted(PR.cacheReads, present, "read", "reads")
    local mostWritten, leastWritten = Counted(PR.cacheWrites, present, "write", "writes")
    subs[1] = Grp("Most read keys", mostRead)
    subs[2] = Grp("Least read keys", leastRead)
    subs[3] = Grp("Most written keys", mostWritten)
    subs[4] = Grp("Least written keys", leastWritten)
    return Grp("Reads and writes", L(), subs)
end

-- A Group table cell's tooltip: the entry of that player's item, every line in the same place ("None" for what the
-- entry doesn't hold)
local function Fp(fp) return "fingerprint " .. tostring(fp) end
local function CellTooltip(tip)
    local guid, name = tip[1], tip[2]
    local e = PR.Peek(guid, name)
    local now = GetTime()
    local t = GameTooltip
    t:SetText(("%s · %s"):format(Name(guid), name), 1, 1, 1)
    local function Line(k, v) t:AddDoubleLine(k, v, 1, 0.82, 0, 1, 1, 1) end
    e = e or {}
    local r = PR.SyncRecord(guid, name) or {}
    local got, total, firstAt = PR.PartsArriving(guid, name, e.heard)
    Line("Held", e.fp and ("%s · %s"):format(Fp(e.fp), Size(Bytes(e.value, {}))) or "None")
    Line("Written", e.source and e.updatedAt and ("%s · %s · first %s"):format(PR.Ago(now - e.updatedAt), e.source,
        PR.Ago(now - (e.enteredAt or e.updatedAt))) or "None")
    Line("Announced", e.heard and ("%s · %s"):format(Fp(e.heard), PR.Ago(now - (e.heardAt or now))) or "None")
    Line("Asked", r.askedFp and ("for %s %s · %d %s for it · %d %s in all"):format(r.askedFp,
        PR.Ago(now - (r.askedAt or now)), r.tries or 0, (r.tries or 0) == 1 and "time" or "times", r.asks or 0,
        (r.asks or 0) == 1 and "ask" or "asks") or "None")
    -- another player's ask for it, or its parts arriving: it comes to the whole group, so this client doesn't ask
    Line("Counted as asked", r.coveredAt and PR.Ago(now - r.coveredAt) or "None")
    Line("Arriving", got and ("%d of %d parts · first part %s"):format(got, total, PR.Ago(now - (firstAt or now)))
        or "None")
    Line("Unknown", e.fp and e.unknown and (PR.UNKNOWN_WHY[e.unknown] or PR.UNKNOWN_WHY[""]) or "None")
end
function PR.DebugCellTooltip(tip) PR.Uncounted(CellTooltip, tip) end

local function CacheTab(groups, closed)
    PR.Uncounted(function()
        local players = Players()
        groups[1] = SummaryGroup(players)
        groups[2] = GroupTable(players, closed and closed("Group table"))
        groups[3] = UnknownGroup(players)
        groups[4] = ReadsGroup()
        groups[5] = nil
    end)
end

-- The Network tab: this client's add-on messages, the same for every player's panel. Built only while it shows. The
-- numbers come from Comm.lua (PR.net, PR.NetLoad, PR.NetSeconds, the send queue) and Core.lua (PR.check, combat);
-- times are on this client's clock only.
--   Now          combat, the last lockdown refusal, the allowance AllSet expects, the send queue, the group channel
--   Last check   the check running or the last one: when, who started it, players, answers, done or waiting
--   Traffic      the last minute: messages a second as a graph, then the rates, the average row, the busiest second
--   Messages     response times; problems (throttled, dropped, open asks, rows arriving, rows given up after every ask);
--                the three message types with the longest message, its size and whose it was
local netLoad = {}

-- "0.8", "12", "0.02", "less than 0.01": a rate per second, never shown as 0 when something was counted
local function Rate(x)
    if x == 0 then return "0" end
    if x < 0.01 then return "less than 0.01" end
    local text = x < 0.1 and ("%.2f"):format(x) or ("%.1f"):format(x)
    return (text:gsub("%.0+$", ""))
end

local function Sec(x) return ("%.1f s"):format(x) end

-- The player a statistic is about: their name now, or the name they had then (they may have left)
local function Who(guid, name)
    if PR.HasPlayer(guid) then return Name(guid) end
    return name or guid or "Unknown"
end

local function Times(n, at, now)
    if n == 0 then return "None" end
    return ("%d %s · last %s"):format(n, n == 1 and "time" or "times", PR.Ago(now - at))
end

local function ResponseTime(stat, withItem)
    if stat.n == 0 then return "None" end
    local who = Who(stat.worstGUID, stat.worstName)
    if withItem then who = stat.worstItem .. ", " .. who end
    return ("%s average · %s worst, %s"):format(Sec(stat.sum / stat.n), Sec(stat.worst), who)
end

-- Joins "Name (a, b)" parts with ", "
local function Append(text, part) return text and (text .. ", " .. part) or part end

local arriving
local function Arriving(guid, item, got, total)
    arriving = Append(arriving, ("%s (%s, %d of %d parts)"):format(Who(guid), item, got, total))
end

local function BySize(a, b)
    if a.bytes ~= b.bytes then return a.bytes > b.bytes end
    return a.kind < b.kind
end
local largest = {}

local function TypeName(kind)
    local def = PR.MESSAGE_BY_TYPE[kind]
    return ("%s (%s)"):format(def and def.name or kind, kind)
end

local queuedKinds = {}
local function NowGroup(now)
    local rows = L()
    Add(rows, "Combat", PR.inCombat and "In combat" or "Not in combat")
    Add(rows, "Last lockdown", PR.lockdownAt and ("Refused " .. PR.Ago(now - PR.lockdownAt)) or "None")
    local have, most = PR.Allowance()
    Add(rows, "Allowance", ("%d of %d messages (expected, not measured on Forever)"):format(have, most))
    local waiting, oldest = PR.QueueSize(), PR.QueueOldest()
    local kinds
    PR.QueuedKinds(queuedKinds)
    for _, kind in ipairs(queuedKinds) do kinds = Append(kinds, TypeName(kind)) end
    Add(rows, "Waiting to send", waiting == 0 and "None" or ("%d %s · oldest queued %s · %s"):format(waiting,
        waiting == 1 and "message" or "messages", PR.Ago(now - oldest), kinds or ""))
    Add(rows, "Channel", PR.GroupChannel() or "Not in a group")
    return Grp("Now", rows)
end

local function LastCheckGroup(now)
    local rows = L()
    local c = PR.check
    if not c then
        for _, k in ipairs({ "Check", "Started by", "Players", "Answers", "Status" }) do Add(rows, k, "None") end
        return Grp("Last check", rows)
    end
    Add(rows, "Check", ("%s · %s"):format(c.id, PR.Ago(now - c.at)))
    Add(rows, "Started by", c.shared and "Another player's query"
        or (c.auto and "This client, automatically" or "This client, /allset"))
    local players, offline, asked, answered, noAnswer, waiting = 0, 0, 0, 0, nil, nil
    for _, m in ipairs(c.roster) do
        if PR.HasPlayer(m.guid) and PR.Get(m.guid, "check.at") == c.at then
            players = players + 1
            local a = PR.Get(m.guid, "check.answer")
            if a == "offline" then offline = offline + 1
            else
                asked = asked + 1
                if a == "answered" or a == "you" then answered = answered + 1
                elseif a == "noanswer" then noAnswer = Append(noAnswer, Name(m.guid))
                else waiting = Append(waiting, Name(m.guid)) end
            end
        end
    end
    Add(rows, "Players", ("%d · %s offline"):format(players, offline == 0 and "none" or tostring(offline)))
    Add(rows, "Answers", ("%d of %d"):format(answered, asked) .. (noAnswer and (" · no answer: " .. noAnswer) or "")
        .. (waiting and (" · waiting: " .. waiting) or ""))
    Add(rows, "Status", c.done and "Done" or "Waiting for answers")
    return Grp("Last check", rows)
end

local function TrafficGroup()
    PR.NetLoad(netLoad)
    local sec = netLoad.seconds
    local rows = L()
    local up, down = L(), L()
    PR.NetSeconds(up, down)
    pool.Graph(rows, up, down, "Messages a second over the last minute, now on the right: sent above the line, "
        .. "received below")
    Add(rows, "Messages", ("%s/s sent · %s/s received"):format(Rate(netLoad.sent / sec), Rate(netLoad.received / sec)))
    Add(rows, "Rows", ("%s/s sent · %s/s received"):format(Rate(netLoad.rowsSent / sec), Rate(netLoad.rowsReceived / sec)))
    Add(rows, "Traffic", ("%s KB/s sent · %s KB/s received"):format(Rate(netLoad.sentBytes / 1024 / sec),
                                                                   Rate(netLoad.receivedBytes / 1024 / sec)))
    local nRows = netLoad.rowsSent + netLoad.rowsReceived
    Add(rows, "Average row", nRows > 0 and Size(math.floor(netLoad.rowBytes / nRows + 0.5)) or "None")
    local mostUp, mostDown = 0, 0
    for i = 1, #up do mostUp = math.max(mostUp, up[i]) end
    for i = 1, #down do mostDown = math.max(mostDown, down[i]) end
    Add(rows, "Busiest second", ("%d sent · %d received"):format(mostUp, mostDown))
    local subs = L()
    subs[1] = Grp("Load, last minute", rows)
    return Grp("Traffic", L(), subs)
end

local function MessagesGroup(now)
    local net = PR.net
    local subs = L()
    local rows = L()
    Add(rows, "Answer", ResponseTime(net.answer))
    Add(rows, "Row", ResponseTime(net.row, true))
    subs[1] = Grp("Response time", rows)

    rows = L()
    Add(rows, "Throttled", Times(net.throttled, net.throttledAt, now))
    Add(rows, "Dropped", Times(net.dropped, net.droppedAt, now))
    -- Rows asked for that aren't here yet, per player; those asked for every time allowed are given up
    local open, gaveUp
    for guid in PR.EachPlayer() do
        local items
        for _, item in ipairs(PR.ITEMS) do
            local asked, tries = PR.AskState(guid, item.name)
            if asked then
                if asked == "gave up" then
                    gaveUp = Append(gaveUp, ("%s (%s, asked %d times, last %s)"):format(Name(guid), item.name,
                        tries, PR.Ago(now - (PR.SyncRecord(guid, item.name).askedAt or now))))
                else
                    items = Append(items, item.name)
                end
            end
        end
        if items then open = Append(open, ("%s (%s)"):format(Name(guid), items)) end
    end
    Add(rows, "Open asks", open or "None")
    arriving = nil
    PR.EachRowArriving(Arriving)
    Add(rows, "Rows arriving", arriving or "None")
    arriving = nil
    Add(rows, "Rows given up", gaveUp or "None")
    subs[2] = Grp("Problems", rows)

    rows = L()
    for i = #largest, 1, -1 do largest[i] = nil end
    for _, l in pairs(net.largest) do largest[#largest + 1] = l end
    table.sort(largest, BySize)
    for i = 1, math.min(3, #largest) do
        local l = largest[i]
        local who = Who(l.guid, l.name)
        Add(rows, TypeName(l.kind), ("%s · %s"):format(Size(l.bytes), l.item and (l.item .. ", " .. who) or who))
    end
    if #rows == 0 then Add(rows, "None", "") end
    subs[3] = Grp("Largest messages", rows)
    return Grp("Messages", L(), subs)
end

local function NetworkTab(groups)
    PR.Uncounted(function()
        local now = GetTime()
        groups[1] = NowGroup(now)
        groups[2] = LastCheckGroup(now)
        groups[3] = TrafficGroup()
        groups[4] = MessagesGroup(now)
        groups[5] = nil
    end)
end

-- The Settings tab (Holger, 5 Dec 2026): the saved file as Settings.lua holds it. "Saved file": its format, whether
-- this session writes it, how it was found on load and what was dropped; then one category per part of the file
-- (settings, window, memory), every key of PR.SETTINGS in its order with its value and " · saved" or " · default".
local PART_NAMES = { settings = "Settings", window = "Window", memory = "Memory" }
local MODE_TEXT = { normal = "Normal", ["read-only"] = "Read-only, the file isn't written" }
local function Names(t, sorted)
    local out = {}
    for k in pairs(t) do out[#out + 1] = k end
    if sorted then table.sort(out) end
    return out
end
function PR.SettingText(def, v)
    local kind = def.kind
    if kind == "flag" then return v and "On" or "Off" end
    if v == nil then return "None" end
    if kind == "int" or kind == "number" then return tostring(v) end
    if kind == "text" then return v end
    if kind == "list" then return table.concat(v, ", ") end
    if kind == "names" then return table.concat(Names(v, true), ", ") end
    if kind == "point" then return ("x %d, y %d"):format(v.x, v.y) end
    if kind == "paths" then
        local n = #Names(v)
        return n == 1 and "1 category" or (n .. " categories")
    end
    if kind == "visits" then
        local n = #Names(v)
        return n == 1 and "1 character" or (n .. " characters")
    end
    return tostring(v)
end
local function SettingsTab(groups)
    local rows = L()
    Add(rows, "Format", tostring(PR.SettingsFormat()))
    Add(rows, "Mode", MODE_TEXT[PR.settingsMode] or PR.settingsMode)
    local load = PR.settingsLoad or ""
    Add(rows, "Loaded", load:sub(1, 1):upper() .. load:sub(2))
    local dropped = Names(PR.settingsDropped or {}, true)
    if #dropped == 0 then Add(rows, "Dropped on load", "None")
    else for _, k in ipairs(dropped) do Add(rows, "Dropped on load", k .. ": " .. PR.settingsDropped[k]) end end
    groups[1] = Grp("Saved file", rows)
    for i, part in ipairs(PR.SettingsParts()) do
        local prow = L()
        for _, def in ipairs(PR.SETTINGS) do
            if def.part == part then
                Add(prow, def.key, PR.SettingText(def, PR.Setting(def.key)) .. " · " .. PR.SettingSource(def.key))
            end
        end
        groups[i + 1] = Grp(PART_NAMES[part], prow)
    end
    groups[#PR.SettingsParts() + 2] = nil
end

-- The Changelog tab (Holger's pick A, 4 Dec 2026): one category per version for the newest CHANGELOG_RECENT,
-- newest first, then "Older versions" with a subcategory per version, from PR.CHANGELOG (Changelog.lua, written from
-- CHANGELOG.md with every release). The newest is open at first, the rest closed, so 99 versions don't fill three
-- columns with bars. The installed version says so. Each change is a paragraph, its headline in white, the rest in
-- grey. The texts are made once, so a redraw makes no new strings.
local CHANGELOG_RECENT = 10
local OLDER = "Older versions"
local changeTexts, versionNames = {}, {}
local function ChangeText(head, text)
    local key = head .. "\n" .. text
    local t = changeTexts[key]
    if not t then
        if head ~= "" then t = "|cffffffff" .. head .. "|r |cffc8c8c8" .. text .. "|r"
        else t = "|cffc8c8c8" .. text .. "|r" end
        changeTexts[key] = t
    end
    return t
end
function PR.ChangelogCategory(version)
    local n = versionNames[version]
    if not n then
        n = version == PR.VERSION and (version .. " · installed") or version
        versionNames[version] = n
    end
    return n
end
-- Closed until opened: every version but the newest, and the older versions
local closedAtFirst = setmetatable({}, { __index = function(_, path)
    local log = PR.CHANGELOG
    if not (log and log[1]) then return false end
    if path == OLDER or path:sub(1, #OLDER + 1) == OLDER .. "/" then return true end
    for i = 2, math.min(#log, CHANGELOG_RECENT) do
        if path == PR.ChangelogCategory(log[i][1]) then return true end
    end
    return false
end })

local function Changes(rows, v)
    for _, c in ipairs(v[2]) do pool.Para(rows, ChangeText(c[1], c[2])) end
end
local function ChangelogTab(groups, closed)
    local log = PR.CHANGELOG or {}
    local n = 0
    for i = 1, math.min(#log, CHANGELOG_RECENT) do
        local name = PR.ChangelogCategory(log[i][1])
        local rows = L()
        if not (closed and closed(name)) then Changes(rows, log[i]) end
        n = n + 1
        groups[n] = Grp(name, rows)
    end
    if #log > CHANGELOG_RECENT then
        local subs = L()
        if not (closed and closed(OLDER)) then
            for i = CHANGELOG_RECENT + 1, #log do
                local name = PR.ChangelogCategory(log[i][1])
                local rows = L()
                if not (closed and closed(OLDER .. "/" .. name)) then Changes(rows, log[i]) end
                subs[#subs + 1] = Grp(name, rows)
            end
        end
        n = n + 1
        groups[n] = Grp(OLDER, L(), subs)
    end
    if n == 0 then n = 1; groups[1] = One("Changelog", "Changelog", "None") end
    groups[n + 1] = nil
end

-- The debug panel's tabs: the player, then the cache and the network, the same for every player, and the changelog
PR.DEBUG_TABS = { "Player", "Cache", "Network", "Settings", "Changelog" }

-- Everything the panel shows on a tab (tab: "Player", the default, "Cache" or "Network"), or nil if the player is
-- not in the group any more. Reads nothing but the cache (and, on the Network tab, Comm.lua's counts). A tree like
-- the game's Statistics tab: groups are categories { name, rows = { { key, value } }, subs = { { name, rows } } },
-- rows first, then the subcategories, or a table (p.Grid: head, cells, note). closed(name) says which categories are
-- closed. The tables are reused: a model is valid until the next one is made.
local model = { groups = {} }
function PR.DebugPanelModel(guid, closed, tab)
    if not (PR.HasPlayer(guid) and PR.Get(guid, "game.unit")) then return nil end
    Reuse()
    local g = model.groups
    model.name = PR.Get(guid, "game.displayName") or PR.Get(guid, "game.name")
    model.class = PR.Get(guid, "game.classFile")
    model.tab = tab or "Player"
    if model.tab == "Cache" then
        CacheTab(g, closed)
    elseif model.tab == "Network" then
        NetworkTab(g)
    elseif model.tab == "Settings" then
        SettingsTab(g)
    elseif model.tab == "Changelog" then
        ChangelogTab(g, closed)
    else
        g[1], g[2], g[3], g[4] = PlayerGroup(guid), AllSetGroup(guid), TalentsGroup(guid), EquipmentGroup(guid)
        g[5], g[6], g[7], g[8] = FoodGroup(guid), ReagentsGroup(guid), BagsGroup(guid), AddOnsGroup(guid)
        g[9] = nil
    end
    return model
end

-- The frame (TreePanel.lua), with the tabs on top; the tab last shown is kept (the debugTab setting)
local f = PR.NewTreePanel({ frameName = "AllSetDebugPanel", headline = " (AllSet Debug Panel)", posKey = "debugPos",
                            collapsedKey = "debugCollapsed", closedAtFirst = closedAtFirst, topTabs = PR.DEBUG_TABS, tabKey = "debugTab",
                            keyW = KEY_W, valueW = VALUE_W,
                            model = function(guid, closed, tab) return PR.DebugPanelModel(guid, closed, tab) end,
                            tooltip = function(tip) PR.DebugCellTooltip(tip) end,
                            tipStamp = function() return math.floor(GetTime()), 0 end,
                            update = function(guid) return PR.RefreshMember(guid) end,
                            refresh = function() PR.RefreshDebugPanel() end })
PR.debugPanel = f

-- Shows a tab ("Player", "Cache", "Network", "Settings", "Changelog"), as a click on it does
function PR.ShowDebugTab(name)
    for _, b in ipairs(f.topTabs) do
        if b.name == name then b:GetScript("OnClick")(b, "LeftButton"); return true end
    end
    return false
end

function PR.RefreshDebugPanel() f.Refresh() end

-- Opens where it was last dragged to; until then in the middle
function PR.ShowDebugPanel(guid) f:ShowFor(guid) end

function PR.HideDebugPanel() f:Hide() end

-- /allset debug: the debug panel for your target when it is someone in your group, otherwise your own, in a group
-- or not
function PR.ShowDebugCommand()
    local target = UnitGUID("target")
    if target and not PR.Secret(target) and target ~= UnitGUID("player") and PR.HasPlayer(target) then
        return PR.ShowDebugPanel(target)
    end
    local me = PR.RefreshSelf()
    if me then PR.ShowDebugPanel(me) end
end
