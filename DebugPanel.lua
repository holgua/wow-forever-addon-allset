-- AllSet: the debug panel, the one panel AllSet has. A click on a badge opens it for that player, the minimap button
-- for yourself. Everything AllSet holds about one player, as a collapsible tree like the game's Statistics tab, one
-- category per group:
--   Player (what the game shows), AllSet (state, version, protocol, the last check), Talents (unspent talent points),
--   Equipment (every equipment slot: item, item level, durability), Food and drink (buff
--   food, plain food, drinks, a hunter's pet food), Reagents (the class reagent: item IDs, count, list version),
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

local PAD = 12
-- One column: keys from ROW_X, KEY_W wide; values right-aligned, VALUE_W wide, so that "Player-6937-01F0ADB8 · local,
-- 0 s ago" or "32 of 54 free (59%) · local, 1 min 25 s ago" stays on one line
local ROW_X, SUB_X, KEY_W, VALUE_W = 30, 8, 170, 262
local COL_W = ROW_X + KEY_W + 12 + VALUE_W + 8      -- 482
local COL_GAP = 16
local WIDTH = COL_W + 2 * PAD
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


-- The model is rebuilt every second while the panel is open, so its tables are reused instead of made new: E makes a
-- row, L a list, Grp a category. Everything taken is given back when the next model starts (Reuse).
local entries, lists, usedE, usedL = {}, {}, 0, 0
local function E(k, v)
    usedE = usedE + 1
    local e = entries[usedE]
    if not e then e = {}; entries[usedE] = e end
    e[1], e[2] = k, v
    return e
end
local function L()
    usedL = usedL + 1
    local t = lists[usedL]
    if not t then t = {}; lists[usedL] = t end
    for i = #t, 1, -1 do t[i] = nil end
    t.name, t.rows, t.subs = nil, nil, nil
    return t
end
local function Add(rows, k, v) rows[#rows + 1] = E(k, v) end
local function Grp(name, rows, subs)
    local g = L()
    g.name, g.rows, g.subs = name, rows, subs
    return g
end
local function One(name, k, v)          -- a category with a single row
    local rows = L()
    Add(rows, k, v)
    return Grp(name, rows)
end
local function Reuse() usedE, usedL = 0, 0 end

-- " · local, 41 s ago": where a value in the cache came from and when it was last written or received.
-- Nothing when the cache never held it.
local function Tag(guid, key)
    local e = PR.CacheEntry(guid, key)
    if not (e and e.source) then return "" end
    return " · " .. e.source .. ", " .. PR.Ago(GetTime() - e.updatedAt)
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
    return Grp("Equipment", rows)
end

-- Unspent talent points: "2 · network, 12 s ago"
local function TalentsGroup(guid)
    local status = PR.RowStatus(guid, "unspentTalentPoints")
    local n = PR.Row(guid, "unspentTalentPoints")
    local value
    if status ~= "here" then value = ROW_STATUS[status] .. (status == "older" and Tag(guid, "unspentTalentPoints") or "")
    elseif n == nil then value = "Unknown, the game didn't say" .. Tag(guid, "unspentTalentPoints")
    else value = tostring(n) .. Tag(guid, "unspentTalentPoints") end
    return One("Talents", "Unspent talent points", value)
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

-- Buff food, plain food and drinks that fit the player's level, each row with the source and age of the food row it
-- comes from. No Drinks row for a player without mana. Pet food last, for a hunter only, from the petFood row.
local PET_FOOD_STATUS = { older = "Unknown, older AllSet", newer = "Unknown, newer AllSet", pending = "Checking...", none = "None" }
local function PetFoodRow(rows, guid)
    if PR.Get(guid, "game.classFile") ~= "HUNTER" then return end
    local status = PR.RowStatus(guid, "petFood")
    local row = PR.Row(guid, "petFood")
    if status ~= "here" or not row then Add(rows, "Pet food", PET_FOOD_STATUS[status] or "None")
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
    else
        Row(rows, "Buff food", tostring(row.buff), guid, "food")
        Row(rows, "Plain food", tostring(row.food), guid, "food")
        if row.drinks then Row(rows, "Drinks", tostring(row.drinks), guid, "food") end
    end
    PetFoodRow(rows, guid)
    return Grp("Food and drink", rows)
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
        if Sends(guid, item.name) then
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

---------------------------------------------------------------------------
-- The frame: a collapsible tree in the style of the game's Statistics tab. Each category is a wide bar with its
-- name in gold and a minus (open) or plus (closed) on the right; each subcategory has the small plus/minus button
-- on the left. Keys on the left, values right-aligned. Clicking a category or subcategory opens or closes it, and
-- what is closed stays closed (AllSetDB.debugCollapsed, by "Category" or "Category/Subcategory"). Built from plain
-- frames, so it doesn't depend on the game's own Statistics code. Scrolls when taller than the screen.
---------------------------------------------------------------------------
local f = CreateFrame("Frame", "AllSetDebugPanel", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
f:SetSize(WIDTH, 200)
f:SetFrameStrata("DIALOG")
f:SetClampedToScreen(true)
f:EnableMouse(true)
f:Hide()
if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                    edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    f:SetBackdropColor(0.05, 0.05, 0.07, 0.96)
    f:SetBackdropBorderColor(0.62, 0.52, 0.30)
end
tinsert(UISpecialFrames, "AllSetDebugPanel")     -- Esc closes it
-- Drag it anywhere by its title or background; where it was left is saved (AllSetDB.debugPos, its top left corner)
-- and it opens there from then on, for every player
f:SetMovable(true)
f:RegisterForDrag("LeftButton")
f:SetScript("OnDragStart", function(self) self:StartMoving() end)
f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local left, top = self:GetLeft(), self:GetTop()
    if not (left and top) then return end
    PR.db = PR.db or {}
    PR.db.debugPos = { x = math.floor(left + 0.5), y = math.floor(top + 0.5) }
    self:ClearAllPoints()
    self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", PR.db.debugPos.x, PR.db.debugPos.y)
end)
PR.debugPanel = f

f.stripe = f:CreateTexture(nil, "ARTWORK")
f.stripe:SetPoint("TOPLEFT", 4, -4); f.stripe:SetPoint("TOPRIGHT", -4, -4); f.stripe:SetHeight(3)
f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
f.close:SetPoint("TOPRIGHT", 2, 2)

local function Text(parent, font, width, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", font)
    fs:SetWidth(width)
    fs:SetJustifyH(justify or "LEFT")
    fs:SetJustifyV("TOP")
    fs:SetWordWrap(true)
    if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(false) end   -- wrap between words only, never inside one
    return fs
end

local INNER = COL_W
-- One headline: the player and the window, "Thorlas Verringtan (AllSet Debug Panel)", in the player's class colour
f.title = Text(f, "GameFontNormalLarge", INNER - 24)
f.title:SetPoint("TOPLEFT", PAD, -PAD - 4)

-- The tree sits below the header, in a scroll frame for a screen too small for it
f.scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
f.content = CreateFrame("Frame", nil, f.scroll)
f.content:SetWidth(INNER)
f.scroll:SetScrollChild(f.content)

local CAT_H, SUB_H = 24, 20                  -- the smallest heights of a category bar and a subcategory line
-- One key column in every column: rows start at ROW_X, under a category or a subcategory alike; a subcategory's button
-- sits left of it, its name in it.
local GOLD = { 1, 0.82, 0 }

local cats, subs, lines = {}, {}, {}
f.cats, f.subs, f.lines = cats, subs, lines
f.drawn = {}        -- what the last redraw showed, in order: { kind = "cat" | "sub" | "row", obj, path, collapsed }
f.drawnCount = 0

-- What starts closed until it is opened: the cache and the network are for debugging AllSet, not the player
local CLOSED_AT_FIRST = { ["Cache"] = true, ["Network"] = true }
local function Collapsed(path)
    local c = PR.db and PR.db.debugCollapsed
    local v = c and c[path]
    if v == nil then return CLOSED_AT_FIRST[path] or false end
    return v
end

local Draw
local function Toggle(button)
    PR.db = PR.db or {}
    PR.db.debugCollapsed = PR.db.debugCollapsed or {}
    local closed = not Collapsed(button.path)
    if closed == (CLOSED_AT_FIRST[button.path] or false) then closed = nil end   -- back to how it starts: nothing saved
    PR.db.debugCollapsed[button.path] = closed
    if f.model then Draw(f.model) end
end

-- A category: a wide bar, gold name, minus or plus on the right
local function Cat(i)
    if not cats[i] then
        local b = CreateFrame("Button", nil, f.content, BackdropTemplateMixin and "BackdropTemplate" or nil)
        b:SetWidth(INNER)
        if b.SetBackdrop then
            b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            b:SetBackdropColor(0.20, 0.15, 0.08, 0.95)
            b:SetBackdropBorderColor(0.55, 0.45, 0.25, 1)
        end
        if b.SetHighlightTexture then b:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD") end
        b.label = Text(b, "GameFontNormal", INNER - 44)
        b.label:SetPoint("LEFT", 10, 0)
        b.minus = b:CreateTexture(nil, "OVERLAY")
        b.minus:SetSize(14, 3); b.minus:SetPoint("RIGHT", -12, 0); b.minus:SetColorTexture(GOLD[1], GOLD[2], GOLD[3])
        b.plus = b:CreateTexture(nil, "OVERLAY")              -- the upright stroke that turns the minus into a plus
        b.plus:SetSize(3, 14); b.plus:SetPoint("CENTER", b.minus, "CENTER", 0, 0)
        b.plus:SetColorTexture(GOLD[1], GOLD[2], GOLD[3])
        b:SetScript("OnClick", Toggle)
        cats[i] = b
    end
    return cats[i]
end

-- A subcategory: the small plus/minus button, then the name
local function Sub(i)
    if not subs[i] then
        local b = CreateFrame("Button", nil, f.content)
        b:SetWidth(INNER - SUB_X)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(16, 16); b.icon:SetPoint("LEFT", 0, 0)
        b.label = Text(b, "GameFontHighlight", INNER - ROW_X)
        b.label:SetPoint("LEFT", b, "LEFT", ROW_X - SUB_X, 0)
        if b.SetHighlightTexture then b:SetHighlightTexture("Interface\\Buttons\\UI-PlusButton-Hilight", "ADD") end
        b:SetScript("OnClick", Toggle)
        subs[i] = b
    end
    return subs[i]
end

local function Line(i)
    if not lines[i] then
        lines[i] = { key = Text(f.content, "GameFontHighlightSmall", KEY_W),
                     value = Text(f.content, "GameFontHighlightSmall", VALUE_W, "RIGHT") }
    end
    return lines[i]
end

local function H(fs) return math.ceil(fs:GetStringHeight() or 12) end

-- Each category, and each of its subcategories after the first, is drawn as a block from its own top (y = 0, going down), then the
-- blocks are placed in columns
local y, nCat, nSub, nLine
local function Mark(kind, obj, path, collapsed, x)
    f.drawnCount = f.drawnCount + 1
    local d = f.drawn[f.drawnCount] or {}
    f.drawn[f.drawnCount] = d
    d.kind, d.obj, d.path, d.collapsed, d.x, d.y = kind, obj, path, collapsed, x, y
end

local function DrawRows(rows, path)
    for _, row in ipairs(rows) do
        nLine = nLine + 1
        local l = Line(nLine)
        l.key:SetText(row[1])
        l.value:SetText(row[2])
        l.key:Show(); l.value:Show()
        Mark("row", l, path, nil, ROW_X)
        y = y - math.max(H(l.key), H(l.value)) - 5
    end
end

-- The blocks' heights and where each starts in f.drawn; reused, so a redraw makes no tables
local blockH, blockFirst = {}, {}
local nBlocks = 0

-- The lowest column height that fits the blocks, in order, into at most n columns
local function Fit(n)
    local total, tallest = 0, 0
    for i = 1, nBlocks do total = total + blockH[i]; tallest = math.max(tallest, blockH[i]) end
    local limit = math.max(tallest, math.ceil(total / n))
    while true do
        local cols, cur, nextLimit = 1, 0, math.huge
        for i = 1, nBlocks do
            if cur > 0 and cur + blockH[i] > limit then
                nextLimit = math.min(nextLimit, cur + blockH[i])
                cols, cur = cols + 1, blockH[i]
            else
                cur = cur + blockH[i]
            end
        end
        if cols <= n then return limit end
        limit = nextLimit
    end
end

local function Place(d, colX, top)
    local yy = d.y - top
    if d.kind == "row" then
        local l = d.obj
        l.key:ClearAllPoints(); l.key:SetPoint("TOPLEFT", f.content, "TOPLEFT", colX + d.x, yy)
        l.value:ClearAllPoints(); l.value:SetPoint("TOPRIGHT", f.content, "TOPLEFT", colX + COL_W - 8, yy)
    else
        d.obj:ClearAllPoints(); d.obj:SetPoint("TOPLEFT", f.content, "TOPLEFT", colX + d.x, yy)
    end
    d.col = colX
end

function Draw(m)
    for _, b in ipairs(cats) do b:Hide() end
    for _, b in ipairs(subs) do b:Hide() end
    for _, l in ipairs(lines) do l.key:Hide(); l.value:Hide() end
    nCat, nSub, nLine, nBlocks = 0, 0, 0, 0
    f.drawnCount = 0
    for _, group in ipairs(m.groups) do
        y = 0
        nBlocks = nBlocks + 1
        blockFirst[nBlocks] = f.drawnCount + 1
        nCat = nCat + 1
        local c = Cat(nCat)
        local closed = Collapsed(group.name)
        c.path = group.name
        c.label:SetText(group.name)
        c.plus:SetShown(closed)
        local h = math.max(CAT_H, H(c.label) + 10)
        c:SetHeight(h)
        c:Show()
        Mark("cat", c, group.name, closed, 0)
        y = y - h - 6
        if not closed then
            DrawRows(group.rows, group.name)
            for i, sub in ipairs(group.subs or {}) do
                -- Each subcategory after the first is a block of its own, so that a long category (Cache) can go on
                -- in the next column instead of making the panel scroll; the first stays with the category's bar
                if i > 1 then
                    blockH[nBlocks] = -y
                    y = 0
                    nBlocks = nBlocks + 1
                    blockFirst[nBlocks] = f.drawnCount + 1
                end
                nSub = nSub + 1
                local s = Sub(nSub)
                local path = group.name .. "/" .. sub.name
                local subClosed = Collapsed(path)
                s.path = path
                s.label:SetText(sub.name)
                s.icon:SetTexture(subClosed and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
                local sh = math.max(SUB_H, H(s.label) + 4)
                s:SetHeight(sh)
                s:Show()
                Mark("sub", s, path, subClosed, SUB_X)
                y = y - sh - 4
                if not subClosed then DrawRows(sub.rows, path) end
            end
            y = y - 4
        end
        blockH[nBlocks] = -y
    end
    blockFirst[nBlocks + 1] = f.drawnCount + 1

    -- As few columns as fit the screen's height, at most as many as fit its width
    local headH = PAD + 4 + H(f.title) + 10
    local screenH, screenW = UIParent:GetHeight() or 0, UIParent:GetWidth() or 0
    local maxH = screenH > 300 and (screenH - 40) or 800
    local room = maxH - headH - PAD
    local maxCols = screenW > 300 and math.floor((screenW - 40 - 2 * PAD + COL_GAP) / (COL_W + COL_GAP)) or 1
    maxCols = math.max(1, math.min(maxCols, nBlocks))
    local limit
    for k = 1, maxCols do
        limit = Fit(k)
        if limit <= room then break end
    end

    local col, top, tallest = 0, 0, 0
    for i = 1, nBlocks do
        if top > 0 and top + blockH[i] > limit then col, top = col + 1, 0 end
        local colX = col * (COL_W + COL_GAP)
        for j = blockFirst[i], blockFirst[i + 1] - 1 do Place(f.drawn[j], colX, top) end
        top = top + blockH[i]
        tallest = math.max(tallest, top)
    end
    f.columns = col + 1

    local contentW = f.columns * COL_W + (f.columns - 1) * COL_GAP
    f.content:SetWidth(contentW)
    f.content:SetHeight(tallest)
    f:SetWidth(contentW + 2 * PAD)
    f.title:SetWidth(contentW - 24)
    f:SetHeight(math.min(headH + tallest + PAD, maxH))
    f.scroll:ClearAllPoints()
    f.scroll:SetPoint("TOPLEFT", PAD, -headH)
    f.scroll:SetPoint("BOTTOMRIGHT", -PAD, PAD)
end

function PR.RefreshDebugPanel()
    if not f:IsShown() or not f.guid then return end
    if not PR.RefreshGameRows(f.guid) then f:Hide(); return end   -- the game rows, read again right before drawing
    PR.RefreshItemNames(f.guid)
    local m = PR.DebugPanelModel(f.guid, Collapsed)
    if not m then f:Hide(); return end
    f.model = m
    local color = m.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[m.class]
    local r, g, b = 1, 0.82, 0
    if color then r, g, b = color.r, color.g, color.b end
    f.stripe:SetColorTexture(r, g, b)
    f.title:SetText(m.name .. " (AllSet Debug Panel)")
    f.title:SetTextColor(r, g, b)
    Draw(m)
end

-- Opens where it was last dragged to; until then next to what was clicked: right of a badge, below and left of the
-- minimap button, or in the middle
function PR.ShowDebugPanel(guid, anchor, below)
    if not guid then return end
    f.guid = guid
    f:ClearAllPoints()
    local pos = PR.db and PR.db.debugPos
    if pos and type(pos.x) == "number" and type(pos.y) == "number" then
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.x, pos.y)
    elseif anchor and below then f:SetPoint("TOPRIGHT", anchor, "BOTTOMLEFT", 0, 0)
    elseif anchor then f:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 8, 0)
    else f:SetPoint("CENTER") end
    f:Show()
    PR.RefreshDebugPanel()
end

function PR.HideDebugPanel() f:Hide() end

-- Your own panel (the minimap button), in a group or not: your own rows read fresh and stored, the game's view of you
-- read, nothing sent.
function PR.ShowOwnDebugPanel(anchor, below)
    local me = UnitGUID("player")
    if not me then return end
    PR.myGUID = PR.myGUID or me
    PR.RefreshFrequentRows()
    PR.StoreOwnRows()
    PR.Put(me, "allset.state", "yes", "local")
    PR.Put(me, "allset.version", PR.VERSION, "local")
    if not PR.RefreshGameRows(me) then return end
    PR.ShowDebugPanel(me, anchor, below)
end

-- Times and the game's view change without events: look twice a second
local acc = 0
f:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (elapsed or 0)
    if acc >= 0.5 then acc = 0; PR.RefreshDebugPanel() end
end)
