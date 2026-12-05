-- AllSet: the cache. Every value the panel, badges, chat lines and rules use is read from here,
-- for every player in the group, yourself included. Nothing else holds a value the UI shows.
--
--   PR.players[guid][key] = entry
--   entry = { value, source = "local" | "network", enteredAt, updatedAt, ... }
--   updatedAt is when the value (or its source) last changed: writing a value the entry already holds is no write.
--
-- A value gets in one of two ways. Local: this client wrote it (what the game shows about a member, Game.lua;
-- the check and session state, Core.lua; your own shared rows, Items.lua). Network: another player's AllSet
-- sent it (Comm.lua). Everything heard over the network lands here. Local rows that aren't shared items are
-- never sent. The cache records where a value came from and when; it judges nothing (no expiry, no validity).
--
-- The keys: PR.KEYS below, and one per item (Items.lua), the group table: one row per player and item;
-- entry.unknown says why its value is unknown ("api", "secret", "locale", "" for no reason given; nil when known).
--
-- The group table. Every client keeps the fingerprints it hears (answers, hellos, F messages) in the item's
-- entry (heard, heardAt). A client that shows something (it ran /allset this session) also keeps the rows
-- (value, fp): it asks for a row only when it doesn't hold one with the announced fingerprint, and the owner
-- sends it to the group.
--
-- The border. Only this file touches PR.players (a test checks it): everyone else reads through PR.Get, PR.Row,
-- PR.RowFp, PR.RowStatus, PR.CacheEntry, PR.HasPlayer and PR.EachPlayer, and writes through PR.Put and the row
-- calls below. The roster scan (Core.lua) says who is in the group: PR.KeepPlayers forgets everyone else.
local _, ns = ...
local PR = ns.PR

-- Every key besides the items, and the file that writes it. A test checks that every key the add-on reads or writes
-- is here or an item, and that every key here is used.
PR.KEYS = {
    ["game.unit"] = "Game.lua", ["game.name"] = "Game.lua",            -- game.name: the name for whispers
    ["game.displayName"] = "Game.lua", ["game.class"] = "Game.lua", ["game.classFile"] = "Game.lua",
    ["game.faction"] = "Game.lua", ["game.level"] = "Game.lua", ["game.role"] = "Game.lua", ["game.zone"] = "Game.lua",
    ["game.status"] = "Game.lua", ["game.visible"] = "Game.lua", ["game.healthMax"] = "Game.lua",
    ["game.manaMax"] = "Game.lua", ["game.itemNames"] = "Game.lua", ["game.itemQualities"] = "Game.lua",
    ["game.itemRequiredLevels"] = "Game.lua", ["game.itemIcons"] = "Game.lua", ["game.itemEquipLocs"] = "Game.lua",
    ["game.spellIcons"] = "Game.lua",
    ["allset.state"] = "Core.lua",          -- "yes" | "no"
    ["allset.version"] = "Core.lua",
    ["allset.protocol"] = "Cache.lua",      -- 3 | "older" | "newer"
    ["allset.heardAt"] = "Comm.lua",        -- the last message heard from their AllSet
    ["check.at"] = "Core.lua", ["check.answer"] = "Core.lua", ["check.badgeSince"] = "Core.lua",
    ["check.watch"] = "Cache.lua",
}

PR.players = {}             -- [guid] = { [key] = entry }: only the current group

local ASK_DELAY = 0.3       -- asks arriving together (39 answers) go out as one or two messages
local ASK_LATER = 1.5       -- the asks of a client that didn't send the query: 1.5 to 2.5 s
local ASK_SPREAD = 1
local ASK_AGAIN = 8         -- a row asked for that isn't here 8 s later is asked for again (the ask or a part got lost),
local ASK_TRIES = 6         -- up to 6 times per fingerprint
PR.ASK_TRIES = ASK_TRIES    -- the debug panel: a row asked for this often that isn't here is given up

local wanted = {}           -- [item] = { [guid] = true }: rows to ask for in the next batch
local askQueued = false
PR.asksWaiting = 0

---------------------------------------------------------------------------
-- Entries: write and read
---------------------------------------------------------------------------
-- The entry for one player and key, made on first use
function PR.Entry(guid, key)
    local p = PR.players[guid]
    if not p then p = {}; PR.players[guid] = p end
    local e = p[key]
    if not e then e = { enteredAt = GetTime() }; p[key] = e end
    return e
end

-- Reads and writes per key, all players together, since the add-on loaded: PR.cacheReads[key] and
-- PR.cacheWrites[key] = { n, first } (the time of the first). For the panel's Cache category. A read only counts:
-- the clock is read once per key, not on every read. PR.countReads is false while the panel works out that
-- category, so that looking doesn't count.
PR.cacheReads, PR.cacheWrites, PR.countReads = {}, {}, true
local function Count(t, key)
    local c = t[key]
    if c then c.n = c.n + 1
    else t[key] = { n = 1, first = GetTime() } end
end

-- Record a write on an entry: who wrote it and when. Called only when the value or its source changed (or the
-- entry is new): writing what the cache already holds is no write, so it moves no time and counts nothing.
local function Stamp(guid, key, e, source)
    local now = GetTime()
    e.source, e.updatedAt = source, now
    PR.lastWriteAt, PR.lastWriteGUID, PR.lastWriteKey = now, guid, key
    Count(PR.cacheWrites, key)
end

-- Write a value. Returns true when the value changed. The same value from the same source is no write.
function PR.Put(guid, key, value, source)
    local e = PR.Entry(guid, key)
    local changed = e.value ~= value
    if changed or e.source ~= source or not e.updatedAt then
        e.value = value
        Stamp(guid, key, e, source)
    end
    return changed
end

-- A value, or nil when it was never written
function PR.Get(guid, key)
    if PR.countReads then Count(PR.cacheReads, key) end
    local p = PR.players[guid]
    local e = p and p[key]
    if e then return e.value end
end

-- The whole entry (source, times, fingerprints), for the debug panel; nil when there is none
function PR.CacheEntry(guid, key)
    if PR.countReads then Count(PR.cacheReads, key) end
    local p = PR.players[guid]
    return p and p[key]
end

-- The whole entry without counting a read: for the debug panel and the network statistics, which look at the cache
-- without being one of its readers
function PR.Peek(guid, key)
    local p = PR.players[guid]
    return p and p[key]
end

---------------------------------------------------------------------------
-- Players: who the cache holds
---------------------------------------------------------------------------
local NONE = {}

-- Whether the cache holds this player (they are in the group, or a message from them is waiting for the roster scan)
function PR.HasPlayer(guid)
    return guid ~= nil and PR.players[guid] ~= nil
end

-- for guid in PR.EachPlayer(): every player the cache holds, in no order; makes no garbage
local function NextPlayer(_, guid) return (next(PR.players, guid)) end
function PR.EachPlayer() return NextPlayer, nil, nil end

-- for key, entry in PR.EachEntry(guid): every entry the cache holds for a player, for the debug panel (not a read)
function PR.EachEntry(guid) return next, PR.players[guid] or NONE, nil end

-- The roster scan (Core.lua): forget every player not in the set given ([guid] = anything but nil), with every entry
function PR.KeepPlayers(inGroup)
    for guid in pairs(PR.players) do
        if inGroup[guid] == nil then PR.players[guid] = nil end
    end
end

---------------------------------------------------------------------------
-- The group table: asks
---------------------------------------------------------------------------
local function FlushAsks()
    askQueued = false
    local channel = PR.GroupChannel()
    for item, set in pairs(wanted) do
        local guids = {}
        for guid in pairs(set) do
            if PR.players[guid] then guids[#guids + 1] = guid end
        end
        table.sort(guids)
        if channel and #guids > 0 then PR.SendAsk(item, guids, channel) end
    end
    wanted = {}
    PR.asksWaiting = 0
end

local againQueued = false
local AskAgain

local function Ask(guid, item, e, fp)
    if e.askedFp ~= fp then e.tries = 0 end
    if e.askStartFp ~= fp then e.askStartFp, e.askStartAt = fp, GetTime() end    -- the Row response time starts
    e.askedFp, e.askedAt, e.asks, e.tries = fp, GetTime(), (e.asks or 0) + 1, (e.tries or 0) + 1
    wanted[item] = wanted[item] or {}
    wanted[item][guid] = true
    PR.asksWaiting = PR.asksWaiting + 1
    -- The player who checks (typed /allset, or leads the group) asks first; everyone else waits a little longer, so
    -- that they hear that ask (or the row itself, which comes to the whole group) and don't send their own (PR.OnAskHeard)
    local first = PR.typed or (PR.IsLeader and PR.IsLeader())
    if not askQueued then
        askQueued = true
        C_Timer.After(first and ASK_DELAY or (ASK_LATER + math.random() * ASK_SPREAD), FlushAsks)
    end
    if not againQueued then againQueued = true; C_Timer.After(ASK_AGAIN, AskAgain) end
end

-- Rows asked for that haven't arrived: ask again, ASK_AGAIN seconds after the last ask, at most ASK_TRIES times
AskAgain = function()
    againQueued = false
    if not PR.hasChecked then return end
    local now, waiting = GetTime(), false
    for guid, p in pairs(PR.players) do
        for _, item in ipairs(PR.ITEMS) do
            local e = p[item.name]
            if e and e.askedFp and e.askedFp == e.heard and e.fp ~= e.heard and (e.tries or 0) < ASK_TRIES then
                if now - (e.askedAt or 0) >= ASK_AGAIN - 0.01 then Ask(guid, item.name, e, e.askedFp) end
                waiting = true
            end
        end
    end
    if waiting and not againQueued then againQueued = true; C_Timer.After(ASK_AGAIN, AskAgain) end
end

-- Another player asked for a row (ids: short GUIDs of its owners): it comes to the whole group, so a row we lack and
-- were about to ask for counts as asked (asked again later if it doesn't arrive)
local function Covered(guid, item, fp)
    local e = PR.players[guid] and PR.players[guid][item]
    if not (e and fp and e.fp ~= fp) then return end
    if wanted[item] and wanted[item][guid] then
        wanted[item][guid] = nil
        PR.asksWaiting = math.max(0, PR.asksWaiting - 1)
    end
    if e.askedFp ~= fp then e.tries = 0 end
    if e.askStartFp ~= fp then e.askStartFp, e.askStartAt = fp, GetTime() end
    e.askedFp, e.askedAt, e.coveredAt = fp, GetTime(), GetTime()
    if not againQueued then againQueued = true; C_Timer.After(ASK_AGAIN, AskAgain) end
end

function PR.OnAskHeard(item, ids)
    if not PR.hasChecked or not PR.ITEM_BY_NAME[item] then return end
    local set = {}
    for id in ids:gmatch("[^,]+") do set[id] = true end
    for guid, p in pairs(PR.players) do
        local e = p[item]
        if e and set[PR.ShortId(guid)] then Covered(guid, item, e.heard) end
    end
end

-- An ask of ours about to leave (queued at the time given): the short ids of the players whose row nobody else has
-- asked for or started sending since, comma-separated, or nil when there are none left
function PR.StillToAsk(item, ids, queuedAt)
    local keep, seen = {}, {}
    for guid, p in pairs(PR.players) do
        local id, e = PR.ShortId(guid), p[item]
        if not seen[id] and ("," .. ids .. ","):find("," .. id .. ",", 1, true) and e and e.heard and e.fp ~= e.heard
           and not (e.coveredAt and e.coveredAt >= queuedAt) then
            seen[id] = true
            keep[#keep + 1] = id
        end
    end
    if #keep == 0 then return nil end
    table.sort(keep)
    return table.concat(keep, ",")
end

-- Whether a row heard on its way is worth keeping: from a player in the group, on a client that shows something, and
-- not one we hold already, nor another version while we hold the one announced (rows go to the whole group, so most
-- of what passes by is for someone else)
function PR.WantsRow(guid, item, fp)
    local p = PR.players[guid]
    if not p or not PR.hasChecked then return false end
    local e = p[item]
    return not (e and (e.fp == fp or (e.fp and e.fp == e.heard)))
end

-- Ask for every row this player announced that we don't hold yet, once per fingerprint (asked again if it doesn't come)
function PR.AskMissing(guid)
    local p = PR.players[guid]
    if not (p and PR.hasChecked) or guid == PR.myGUID then return end
    for _, item in ipairs(PR.ITEMS) do
        local e = p[item.name]
        local fp = e and e.heard
        if fp and not item.inline and not item.onDemand and e.fp ~= fp and e.askedFp ~= fp then Ask(guid, item.name, e, fp) end
    end
end

-- An onDemand row (Items.lua) is asked for only here: while the mouse is on a bar that shows it (the details panel's
-- tooltips, Holger, 3 Dec 2026), once per fingerprint, asked again like any row if it doesn't come
function PR.AskOnDemand(guid, item)
    local p = PR.players[guid]
    if not (p and PR.hasChecked) or guid == PR.myGUID then return end
    local e = p[item]
    local fp = e and e.heard
    if fp and e.fp ~= fp and e.askedFp ~= fp then Ask(guid, item, e, fp) end
end

-- A new check may ask again for rows that never arrived
function PR.ForgetAsks()
    for _, p in pairs(PR.players) do
        for _, item in ipairs(PR.ITEMS) do
            if p[item.name] then p[item.name].askedFp = nil end
        end
    end
end

---------------------------------------------------------------------------
-- The group table: writes
---------------------------------------------------------------------------
-- This client's own rows go straight into the table: local writes, the same path as everyone else's
function PR.StoreOwnRows()
    local me = PR.myGUID
    if not me then return end
    local now = GetTime()
    for _, item in ipairs(PR.ITEMS) do
        local own = PR.OwnRow(item.name)
        local e = PR.Entry(me, item.name)
        local changed = e.fp ~= own.fp or e.source ~= "local" or not e.updatedAt
        if e.fp ~= own.fp then e.value, e.unknown = PR.DecodeRow(item, own.value); e.fp = own.fp end
        e.heard, e.heardAt = own.fp, now
        if changed then Stamp(me, item.name, e, "local") end
    end
    PR.Put(me, "allset.protocol", PR.PROTOCOL, "local")
end

-- A player's shared rows are gone (no answer to a check): what we held no longer counts
function PR.ForgetShared(guid)
    local p = PR.players[guid]
    if not p then return end
    for _, item in ipairs(PR.ITEMS) do
        local e = p[item.name]
        if e and (e.value ~= nil or e.fp or e.heard) then
            e.value, e.fp, e.heard, e.parts, e.unknown = nil, nil, nil, nil, nil
            Stamp(guid, item.name, e, "local")
        elseif e then e.parts = nil end
    end
    if p["allset.protocol"] then PR.Put(guid, "allset.protocol", nil, "local") end
end

-- A player announced their fingerprints ("older" or "newer": their AllSet speaks an older or a newer protocol than
-- this one, so their fingerprints can't be read).
-- announce: a hello or F message, sent by the player on their own, not an answer to a check.
-- partial: an F message, which names only the items that changed (protocol 3): the others stay as they were.
-- hello: the player's AllSet just started or came out of a loading screen, so it missed whatever was sent meanwhile,
-- our asks too: rows still missing are asked for again.
function PR.OnFingerprints(guid, fps, announce, hello, partial)
    if not PR.players[guid] and PR.QueueRosterScan then PR.QueueRosterScan() end   -- joined or left: see PR.OnSeen
    if not PR.players[guid] then PR.players[guid] = {} end
    if fps == "older" or fps == "newer" then
        PR.Put(guid, "allset.protocol", fps, "network")
        PR.Changed()
        return
    end
    PR.Put(guid, "allset.protocol", PR.PROTOCOL, "network")
    local p = PR.players[guid]
    -- A row the player changed (a reload, an add-on turned on): say so in chat once the new row is here.
    -- Not for a frequent item (bags change with every loot, durability with every death).
    if announce and PR.hasChecked then
        for name, fp in pairs(fps) do
            local e, item = p[name], PR.ITEM_BY_NAME[name]
            if e and e.fp and e.fp ~= fp and not (item and item.frequent) then
                PR.Put(guid, "check.watch", PR.BeforeKey(guid), "network")
            end
        end
    end
    local now = GetTime()
    local arrived = false
    for _, item in ipairs(PR.ITEMS) do
        local fp = fps[item.name]
        -- An F message names only the items that changed (protocol 3): the others stay as they were
        local e = (fp or (p[item.name] and not partial)) and PR.Entry(guid, item.name)
        if e then
            e.heard, e.heardAt = fp, now
            if hello then e.askedFp = nil end
            -- An inline item's value came with the fingerprints: it is its own row, nothing to ask for. Kept,
            -- like every row, only on a client that shows something.
            if fp and item.inline and PR.hasChecked then
                local changed = e.fp ~= fp or e.source ~= "network" or not e.updatedAt
                if e.fp ~= fp then e.value, e.unknown = PR.DecodeRow(item, fp); e.fp = fp; arrived = true end
                if changed then Stamp(guid, item.name, e, "network") end
            end
        end
    end
    PR.AskMissing(guid)
    if arrived and PR.OnRowArrived then PR.OnRowArrived(guid) end
    PR.Changed()
end

-- Part of a row arrived (got of total)
function PR.OnRowPart(guid, item, got, total, fp)
    local p = PR.players[guid]
    if not p or not PR.hasChecked then return end
    local e = PR.Entry(guid, item)
    if e.fp and e.fp == e.heard and fp ~= e.heard then return end   -- an older version, late: we hold the newest
    if not e.parts or got == 1 then e.partsAt = GetTime() end
    if fp == e.heard then Covered(guid, item, fp) end        -- on its way: no need to ask
    e.parts, e.partsTotal = got, total
end

-- A row's parts all arrived, but together they don't give its fingerprint: nothing is applied, no parts are left
function PR.OnRowLost(guid, item)
    local e = PR.players[guid] and PR.players[guid][item]
    if e then e.parts, e.partsTotal, e.partsAt = nil, nil, nil end
end

-- A whole row arrived. Only the row the player announced last is applied: a late copy of an older one (the player
-- changed it while it was on its way) would replace the newer row, or one that isn't asked for again.
function PR.OnRow(guid, item, fp, value)
    local p = PR.players[guid]
    if not p or not PR.hasChecked then return end            -- not in the group, or we show nothing
    local e = PR.Entry(guid, item)
    if fp ~= e.heard then e.parts = nil; return end
    local changed = e.fp ~= fp or e.source ~= "network" or not e.updatedAt
    if e.askStartFp == fp and e.askStartAt then                   -- a row we asked for is here: how long it took
        if PR.NoteRowTime then PR.NoteRowTime(guid, item, GetTime() - e.askStartAt) end
        e.askStartFp, e.askStartAt = nil, nil
    end
    e.value, e.unknown = PR.DecodeRow(PR.ITEM_BY_NAME[item], value)
    e.fp, e.parts = fp, nil
    if changed then Stamp(guid, item, e, "network") end
    if PR.OnRowArrived then PR.OnRowArrived(guid) end
    PR.Changed()
end

---------------------------------------------------------------------------
-- The group table: reads
---------------------------------------------------------------------------
-- "here" (the row matches what the player announced), "pending" (announced, not here yet),
-- "older" (their AllSet can't send this row), "newer" (their AllSet speaks a newer protocol than this one),
-- "none" (no AllSet, or never heard from)
function PR.RowStatus(guid, item)
    if PR.countReads then Count(PR.cacheReads, item) end
    local p = PR.players[guid]
    if not p or PR.Get(guid, "allset.state") ~= "yes" then return "none" end
    local protocol = PR.Get(guid, "allset.protocol")
    if protocol == "older" or protocol == "newer" then return protocol end
    local e = p[item]
    local fp = e and e.heard
    if protocol and not fp then return "older" end            -- their AllSet doesn't know this item yet
    if e and e.fp and (not fp or e.fp == fp) then return "here" end
    if fp then return "pending" end
    return "none"
end

-- The fingerprint of the row held (the newest or not), or nil when the cache holds none: what a window compares to
-- know whether the row it shows changed
function PR.RowFp(guid, item)
    if PR.countReads then Count(PR.cacheReads, item) end
    local e = PR.players[guid] and PR.players[guid][item]
    return e and e.fp
end

-- Whether the cache holds a whole row of this item for this player, the newest or not
function PR.HasRow(guid, item)
    local e = PR.players[guid] and PR.players[guid][item]
    return (e and e.fp) and true or false
end

-- The decoded row (Items.lua decode) whenever the cache holds one: also while a newer one is announced or arriving
-- in parts (Holger, 4 Dec 2026: the cache always hands out the data it has, even old or being written, so the panel
-- keeps the last equipment, bags and food instead of "Checking..." until the new row is here). nil when it holds none;
-- PR.RowStatus says whether the row is the newest. The value itself may be nil (unknown, the game didn't say) while a
-- row is held: PR.HasRow tells them apart.
function PR.Row(guid, item)
    if PR.countReads then Count(PR.cacheReads, item) end
    local e = PR.players[guid] and PR.players[guid][item]
    if not (e and e.fp) then return nil end
    return e.value
end
