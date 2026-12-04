-- AllSet: the debug panel, the one panel AllSet has. A click on a badge opens it for that player, the minimap button
-- for yourself. Everything AllSet holds about one player, as a collapsible tree like the game's Statistics tab, one
-- category per group:
--   Player (what the game shows), AllSet (state, version, protocol, the last check), Talents (unspent talent points),
--   Equipment (every equipment slot: item, item level, durability), Consumables (buff food, plain food, drinks,
--   health potions, mana potions, a hunter's pet food), Reagents (the class reagent: item IDs, count, list version),
--   Bags (normal bags together, each special bag type, every bag slot), AddOns (every add-on with its state and
--   letter) and Cache (the cache as a whole, the same for every player: values, size, sync, unknown values, the keys
--   read and written most and least) and Network (this client's add-on messages: load, response times, problems,
--   the largest messages). Cache and Network start closed.
-- Plain state only: no rule results, no verdict, no colours for pass or fail. Badges and chat lines show those.
-- Every value comes from the cache and carries its source and age: "· local, 41 s ago". A category whose rows all
-- come from one cache entry carries it once, on its first row.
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

-- "less than 1 min", "28 min", "1 h 5 min"
function PR.Duration(seconds)
    seconds = math.max(0, math.floor(seconds))
    if seconds < 60 then return "less than 1 min" end
    local m = math.floor(seconds / 60)
    if m < 60 then return m .. " min" end
    return ("%d h %d min"):format(math.floor(m / 60), m % 60)
end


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
    local names = PR.Get(guid, "game.itemNames")
    local rows = L()
    for i, slot in ipairs(PR.EQUIPMENT_SLOTS) do
        local s, value = row.slots[slot], "Not equipped"
        if s then
            s.text = s.text or {}             -- the text is kept on the row: no new string on every redraw
            local name = s.itemID and names and names[s.itemID]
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
    Add(rows, "Available spells", RowValue(guid, "trainer", function(t)
        if not t.known then return NotKnown(t) end
        if t.count == 0 then return "None" end
        return t.new and ("%d · after the visit from level %d"):format(t.count, t.new) or (t.count .. " · none after the visit")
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

-- Buff food, plain food, drinks, health potions and mana potions that fit the player's level, each row with the source
-- and age of the food row it comes from. No Drinks and no Good mana potions row for a player without mana. Pet food last,
-- for a hunter only, from the petFood row.
local function PetFoodRow(rows, guid)
    if PR.Get(guid, "game.classFile") ~= "HUNTER" then return end
    local row = PR.Row(guid, "petFood")
    if not row then Add(rows, "Pet food", PET_FOOD_STATUS[PR.RowStatus(guid, "petFood")] or "None")
    elseif not row.known then Row(rows, "Pet food", "Unknown, the game didn't say", guid, "petFood")
    elseif not row.pet then Row(rows, "Pet food", "No pet out", guid, "petFood")
    else Row(rows, "Pet food", tostring(row.count), guid, "petFood") end
end
local function FoodGroup(guid)
    local row = PR.Row(guid, "food")
    local rows = L()
    if not row or not row.known then
        local status = row and ("Unknown, the game didn't say" .. Tag(guid, "food")) or ROW_STATUS[PR.RowStatus(guid, "food")]
        Add(rows, "Buff food", status)
        Add(rows, "Plain food", status)
        Add(rows, "Good health potions", status)
    else
        Row(rows, "Buff food", tostring(row.buff), guid, "food")
        Row(rows, "Plain food", tostring(row.food), guid, "food")
        if row.drinks then Row(rows, "Drinks", tostring(row.drinks), guid, "food") end
        if not row.potions then                                              -- an AllSet from before potions
            Row(rows, "Good health potions", ROW_STATUS.older, guid, "food")
            if row.drinks then Row(rows, "Good mana potions", ROW_STATUS.older, guid, "food") end
        else
            Row(rows, "Good health potions", tostring(row.healthPotions), guid, "food")
            if row.manaPotions then Row(rows, "Good mana potions", tostring(row.manaPotions), guid, "food") end
        end
    end
    PetFoodRow(rows, guid)
    return Grp("Consumables", rows)
end

-- The Cache category: the cache as a whole, the same for every player's panel. Built only while it is open, from the
-- entries themselves (PR.countReads is off meanwhile: looking doesn't count as a read).
--   Values           every entry that holds a written value (not nil), and how many of them are local and network
--   Size             the bytes the values hold: a string its length, a number 8, true/false 1, a table its keys and
--                    values; an estimate of the data, not of the game's memory for it
--   Last update      the last write, its key and player; Oldest value: the entry written longest ago
--   Players in sync  players whose every row is held as they announced it; the others with why
--   Unknown values   per player, each row whose value the game didn't give, with why
--   Values per player, then the three most and least read and written keys, with how often on average
local function Name(guid)
    local p = PR.players[guid]
    local e = p and (p["game.displayName"] or p["game.name"])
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
    local e = PR.players[guid]["game.classFile"]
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

local function ByCountThenName(a, b)
    if a.n ~= b.n then return a.n > b.n end
    return a.name < b.name
end

-- What an equipped item can lack, in the Unknown values list
local EQUIPMENT_UNKNOWN = { { "itemID", "item ID unknown" }, { "itemLevel", "item level unknown" },
                            { "durability", "durability unknown" } }
local function CacheGroup(closed)
    local rows, subs = L(), L()
    if closed then return Grp("Cache", rows, subs) end
    PR.countReads = false
    local now = GetTime()
    local all, byLocal, byNet, bytes, seen = 0, 0, 0, 0, {}
    local oldest, oldestGUID, oldestKey
    local players, present = {}, {}
    local unknown = {}
    for guid, p in pairs(PR.players) do
        local n = 0
        for key, e in pairs(p) do
            present[key] = true
            if e.source and e.value ~= nil then             -- a key written nil holds no value
                n = n + 1
                if e.source == "network" then byNet = byNet + 1 else byLocal = byLocal + 1 end
                bytes = bytes + Bytes(e.value, seen)
                if not oldest or e.updatedAt < oldest or (e.updatedAt == oldest and key < oldestKey) then
                    oldest, oldestGUID, oldestKey = e.updatedAt, guid, key
                end
            end
        end
        all = all + n
        players[#players + 1] = { guid = guid, name = Name(guid), n = n }
    end
    Add(rows, "Values", ("%d · %d local, %d network"):format(all, byLocal, byNet))
    Add(rows, "Size", Size(bytes))
    Add(rows, "Last update", PR.lastWriteAt and PR.players[PR.lastWriteGUID or ""]
        and ("%s · %s, %s"):format(PR.Ago(now - PR.lastWriteAt), PR.lastWriteKey, Name(PR.lastWriteGUID)) or "None")
    Add(rows, "Oldest value", oldest and ("%s · %s, %s"):format(PR.Ago(now - oldest), oldestKey, Name(oldestGUID))
        or "None")

    table.sort(players, ByCountThenName)
    local inSync, missing = 0, nil
    for _, pl in ipairs(players) do
        local why = OutOfSync(pl.guid)
        if why then
            local text = ("%s (%s)"):format(pl.name, why)
            missing = missing and (missing .. ", " .. text) or text
        else
            inSync = inSync + 1
        end
        -- Unknown values: the rows whose value the game didn't give, and items not loaded yet
        local p = PR.players[pl.guid]
        for _, item in ipairs(PR.ITEMS) do
            local e = p[item.name]
            if e and e.fp and e.unknown then
                unknown[#unknown + 1] = E(pl.name, item.name .. " · " .. (PR.UNKNOWN_WHY[e.unknown] or PR.UNKNOWN_WHY[""]))
            elseif item.name == "equipment" and e and e.fp and type(e.value) == "table" and e.value.slots then
                -- What the game didn't give for an equipped item: "equipment · item level not loaded: Shoulder"
                for _, what in ipairs(EQUIPMENT_UNKNOWN) do
                    local slots
                    for _, slot in ipairs(PR.EQUIPMENT_SLOTS) do
                        local s = e.value.slots[slot]
                        if s and s[what[1]] == false then
                            slots = slots and (slots .. ", " .. PR.SlotName(slot)) or PR.SlotName(slot)
                        end
                    end
                    if slots then unknown[#unknown + 1] = E(pl.name, "equipment · " .. what[2] .. ": " .. slots) end
                end
            end
        end
    end
    Add(rows, "Players in sync", ("%d of %d"):format(inSync, #players) .. (missing and (" · Missing: " .. missing) or ""))

    local u = L()
    for i, e in ipairs(unknown) do u[i] = e end
    if #u == 0 then Add(u, "None", "") end
    subs[#subs + 1] = Grp("Unknown values", u)
    local per = L()
    for _, pl in ipairs(players) do Add(per, pl.name, tostring(pl.n)) end
    subs[#subs + 1] = Grp("Values per player", per)
    local mostRead, leastRead = Counted(PR.cacheReads, present, "read", "reads")
    local mostWritten, leastWritten = Counted(PR.cacheWrites, present, "write", "writes")
    subs[#subs + 1] = Grp("Most read keys", mostRead)
    subs[#subs + 1] = Grp("Least read keys", leastRead)
    subs[#subs + 1] = Grp("Most written keys", mostWritten)
    subs[#subs + 1] = Grp("Least written keys", leastWritten)
    PR.countReads = true
    return Grp("Cache", rows, subs)
end

-- The Network category: this client's add-on messages, the same for every player's panel. Built only while it is open.
-- The numbers come from Comm.lua (PR.net, PR.NetLoad); response times are measured on this client's clock only.
--   Load, last minute   messages, whole rows and bytes per second, sent and received; the average row (all its parts)
--   Response time       Answer: query to answer; Row: first ask to the row's last part. Average and worst, with who
--   Problems            refusals for the throttle, messages given up, the send queue, rows asked for that aren't
--                       here, rows half received: "None" when there are none
--   Largest messages    the three message types with the longest message, its size and whose it was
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
    if guid and PR.players[guid] then return Name(guid) end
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

local function NetworkGroup(closed)
    local subs = L()
    if closed then return Grp("Network", L(), subs) end
    PR.countReads = false
    local now, net = GetTime(), PR.net
    PR.NetLoad(netLoad)
    local sec = netLoad.seconds
    local rows = L()
    Add(rows, "Messages", ("%s/s sent · %s/s received"):format(Rate(netLoad.sent / sec), Rate(netLoad.received / sec)))
    Add(rows, "Rows", ("%s/s sent · %s/s received"):format(Rate(netLoad.rowsSent / sec), Rate(netLoad.rowsReceived / sec)))
    Add(rows, "Traffic", ("%s KB/s sent · %s KB/s received"):format(Rate(netLoad.sentBytes / 1024 / sec),
                                                                   Rate(netLoad.receivedBytes / 1024 / sec)))
    local nRows = netLoad.rowsSent + netLoad.rowsReceived
    Add(rows, "Average row", nRows > 0 and Size(math.floor(netLoad.rowBytes / nRows + 0.5)) or "None")
    subs[#subs + 1] = Grp("Load, last minute", rows)

    rows = L()
    Add(rows, "Answer", ResponseTime(net.answer))
    Add(rows, "Row", ResponseTime(net.row, true))
    subs[#subs + 1] = Grp("Response time", rows)

    rows = L()
    Add(rows, "Throttled", Times(net.throttled, net.throttledAt, now))
    Add(rows, "Dropped", Times(net.dropped, net.droppedAt, now))
    local waiting, oldest = PR.QueueSize(), PR.QueueOldest()
    Add(rows, "Waiting to send", waiting == 0 and "None" or ("%d %s · oldest queued %s"):format(waiting,
        waiting == 1 and "message" or "messages", PR.Ago(now - oldest)))
    -- Rows asked for that aren't here yet: per player, the items
    local open
    for guid, p in pairs(PR.players) do
        local items
        for _, item in ipairs(PR.ITEMS) do
            local e = p[item.name]
            if e and e.askedFp and e.askedFp == e.heard and e.fp ~= e.heard then items = Append(items, item.name) end
        end
        if items then open = Append(open, ("%s (%s)"):format(Name(guid), items)) end
    end
    Add(rows, "Open asks", open or "None")
    arriving = nil
    PR.EachRowArriving(Arriving)
    Add(rows, "Rows arriving", arriving or "None")
    arriving = nil
    subs[#subs + 1] = Grp("Problems", rows)

    rows = L()
    for i = #largest, 1, -1 do largest[i] = nil end
    for _, l in pairs(net.largest) do largest[#largest + 1] = l end
    table.sort(largest, BySize)
    for i = 1, math.min(3, #largest) do
        local l = largest[i]
        local def = PR.MESSAGE_BY_TYPE[l.kind]
        local who = Who(l.guid, l.name)
        Add(rows, ("%s (%s)"):format(def and def.name or l.kind, l.kind),
            ("%s · %s"):format(Size(l.bytes), l.item and (l.item .. ", " .. who) or who))
    end
    if #rows == 0 then Add(rows, "None", "") end
    subs[#subs + 1] = Grp("Largest messages", rows)
    PR.countReads = true
    return Grp("Network", L(), subs)
end

-- Everything the panel shows for one player, or nil if they are not in the group any more. Reads nothing but the
-- cache. A tree like the game's Statistics tab: groups are categories
-- { name, rows = { { key, value } }, subs = { { name, rows } } }, rows first, then the subcategories. closed(name)
-- says which categories are closed: the Cache category isn't built then. The tables are reused: a model is
-- valid until the next one is made.
local model = { groups = {} }
function PR.DebugPanelModel(guid, closed)
    if not (PR.players[guid] and PR.Get(guid, "game.unit")) then return nil end
    Reuse()
    local g = model.groups
    model.name = PR.Get(guid, "game.displayName") or PR.Get(guid, "game.name")
    model.class = PR.Get(guid, "game.classFile")
    g[1], g[2], g[3], g[4] = PlayerGroup(guid), AllSetGroup(guid), TalentsGroup(guid), EquipmentGroup(guid)
    g[5], g[6], g[7], g[8] = FoodGroup(guid), ReagentsGroup(guid), BagsGroup(guid), AddOnsGroup(guid)
    g[9] = CacheGroup(closed and closed("Cache"))
    g[10] = NetworkGroup(closed and closed("Network"))
    g[11] = nil
    return model
end

-- The frame (TreePanel.lua). The Cache and Network categories start closed: they are for debugging AllSet, not the
-- player.
local f = PR.NewTreePanel({ frameName = "AllSetDebugPanel", headline = " (AllSet Debug Panel)", posKey = "debugPos",
                            collapsedKey = "debugCollapsed", closedAtFirst = { ["Cache"] = true, ["Network"] = true },
                            keyW = KEY_W, valueW = VALUE_W,
                            model = function(guid, closed) return PR.DebugPanelModel(guid, closed) end,
                            refresh = function() PR.RefreshDebugPanel() end })
PR.debugPanel = f

function PR.RefreshDebugPanel() f.Refresh() end

-- Opens where it was last dragged to; until then in the middle
function PR.ShowDebugPanel(guid) f:ShowFor(guid) end

function PR.HideDebugPanel() f:Hide() end

-- Your own rows read fresh and stored, the game's view of you read, nothing sent. False when the game doesn't know
-- you yet.
function PR.ReadOwnPanelRows()
    local me = UnitGUID("player")
    if not me then return nil end
    PR.myGUID = PR.myGUID or me
    PR.RefreshFrequentRows()
    PR.StoreOwnRows()
    PR.Put(me, "allset.state", "yes", "local")
    PR.Put(me, "allset.version", PR.VERSION, "local")
    if not PR.RefreshGameRows(me) then return nil end
    return me
end

-- /allset debug: the debug panel for your target when it is someone in your group, otherwise your own, in a group
-- or not
function PR.ShowDebugCommand()
    local target = UnitGUID("target")
    if target and not PR.Secret(target) and target ~= UnitGUID("player") and PR.players[target] then
        return PR.ShowDebugPanel(target)
    end
    local me = PR.ReadOwnPanelRows()
    if me then PR.ShowDebugPanel(me) end
end
