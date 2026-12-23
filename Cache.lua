-- Layer: cache
-- AllSet: the cache. Every value the panels, badges and rules use is read from here,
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
-- source is who wrote the entry last: a network row cleared because its owner stopped answering is a local write.
--
-- Values are handed out as they are held: a table from PR.Get or PR.Row is the cache's own, read it, never change
-- it. A write compares by value, so a table is a new value only when it is a new table: writers (Game.lua) build a
-- new one only when something in it changed.
--
-- The keys: PR.KEYS below, and one per item (Items.lua), the group table: one row per player and item;
-- entry.unknown says why its value is unknown ("api", "secret", "locale", "" for no reason given; nil when known).
--
-- The group table. An item's entry holds the fingerprint its owner announced last (heard, heardAt) and, on a client
-- that shows something (it ran /allset this session), the row held (fp, value, unknown). RowSync.lua decides what is
-- asked for and stored; the cache only stores it (PR.PutRow, PR.SetHeard, PR.ClearRow).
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
    ["game.frameOrder"] = "Game.lua",
    ["game.status"] = "Game.lua", ["game.visible"] = "Game.lua", ["game.healthMax"] = "Game.lua", ["game.maximaHidden"] = "Game.lua",
    ["game.manaMax"] = "Game.lua", ["game.items"] = "Game.lua",
    ["game.spellIcons"] = "Game.lua", ["game.questTitles"] = "Game.lua",
    ["game.spellNames"] = "Game.lua", ["game.talentNames"] = "Game.lua",
    ["game.durability"] = "Game.lua",       -- this player's own durability, exact (others': the durability row)
    ["game.mapID"] = "Game.lua", ["game.continent"] = "Game.lua",   -- your own zone (a dungeon's entrance zone), continent
    ["game.questPlaces"] = "Game.lua", ["game.professionNames"] = "Game.lua",
    ["game.questPage"] = "Game.lua", ["game.questCounts"] = "Game.lua",   -- the quest panel: your own page and counts
    ["game.dungeonQuests"] = "Game.lua", ["game.dungeonItems"] = "Game.lua",      -- the Dungeons tab's side panel
    ["game.rewardItems"] = "Game.lua",      -- the quest panel's reward items, named in this client's language
    ["allset.state"] = "Core.lua",          -- "yes" | "no"
    ["allset.version"] = "Core.lua",
    ["allset.protocol"] = "RowSync.lua",      -- 3 | "older" | "newer"
    ["allset.heardAt"] = "Comm.lua",        -- the last message heard from their AllSet
    ["check.at"] = "Core.lua", ["check.answer"] = "Core.lua", ["check.badgeSince"] = "Core.lua",
}

PR.players = {}             -- [guid] = { [key] = entry }: only the current group

---------------------------------------------------------------------------
-- Entries: write and read
---------------------------------------------------------------------------
-- The entry for one player and key, made on first use: the cache's own writes, and tests that build a row by hand
function PR.Entry(guid, key)
    local p = PR.players[guid]
    if not p then p = {}; PR.players[guid] = p end
    local e = p[key]
    if not e then e = { enteredAt = GetTime() }; p[key] = e end
    return e
end

-- Reads and writes per key, all players together, since the add-on loaded: PR.cacheReads[key] and
-- PR.cacheWrites[key] = { n, first } (the time of the first). For the sync report. A read only counts: the clock is
-- read once per key, not on every read. PR.countReads is false while the sync report and the character fingerprint
-- look (PR.Uncounted), so that looking doesn't count.
PR.cacheReads, PR.cacheWrites, PR.countReads = {}, {}, true

-- Run fn(...) without counting its reads (the sync report or the character fingerprint looking at the cache), and
-- switch counting back on even when fn raises an error, so that one broken look can't turn counting off for the
-- session. Returns fn's results.
function PR.Uncounted(fn, ...)
    local was = PR.countReads
    PR.countReads = false
    local ok, a, b, c = pcall(fn, ...)
    PR.countReads = was
    if not ok then error(a, 0) end
    return a, b, c
end
local function Count(t, key)
    local c = t[key]
    if c then c.n = c.n + 1
    else t[key] = { n = 1, first = GetTime() } end
end

-- Change stamps (review PR 5, 5 Dec 2026), for a window to know whether what it shows may have changed without
-- looking at it: every change takes the next number, and the player and the key it was on keep it. A change is a write
-- (below), a new fingerprint announced for a row (it changes PR.RowStatus), or a player leaving the cache. Numbers are
-- never handed out twice, so a player who leaves and comes back can't come back to a stamp a window already saw
-- (PR.cacheWrites is for the sync report, and tests reset it).
local changes, playerChanged, keyChanged = 0, {}, {}
PR.dropStamp = 0
function PR.PlayerStamp(guid) return playerChanged[guid] or 0 end
function PR.KeyStamp(key) return keyChanged[key] or 0 end
local function Changed(guid, key)
    changes = changes + 1
    playerChanged[guid], keyChanged[key] = changes, changes
end

-- Record a write on an entry: who wrote it and when. Called only when the value or its source changed (or the
-- entry is new): writing what the cache already holds is no write, so it moves no time and counts nothing.
local function Stamp(guid, key, e, source)
    local now = GetTime()
    e.source, e.updatedAt = source, now
    PR.lastWriteAt, PR.lastWriteGUID, PR.lastWriteKey = now, guid, key
    Count(PR.cacheWrites, key)
    Changed(guid, key)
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

-- When an entry was last written and when it entered the cache (nil when there is none): what a window compares to know
-- whether what it shows changed
function PR.UpdatedAt(guid, key)
    if PR.countReads then Count(PR.cacheReads, key) end
    local e = PR.players[guid] and PR.players[guid][key]
    if e then return e.updatedAt, e.enteredAt end
end

-- The whole entry (source, times, fingerprints), for the sync report and the tests; nil when there is none
function PR.CacheEntry(guid, key)
    if PR.countReads then Count(PR.cacheReads, key) end
    local p = PR.players[guid]
    return p and p[key]
end

-- The whole entry without counting a read: for the sync report, the network statistics and the row sync, which look
-- at the cache without being one of its readers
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

-- for key, entry in PR.EachEntry(guid): every entry the cache holds for a player, for the sync report and the character
-- fingerprint (not a read)
function PR.EachEntry(guid) return next, PR.players[guid] or NONE, nil end

-- The roster scan (Core.lua): forget every player not in the set given ([guid] = anything but nil), with every entry
function PR.KeepPlayers(inGroup)
    for guid in pairs(PR.players) do
        if inGroup[guid] == nil then
            PR.players[guid], playerChanged[guid] = nil, nil
            changes = changes + 1
            PR.dropStamp = changes
        end
    end
end

---------------------------------------------------------------------------
-- The group table: writes (RowSync.lua decides when; the cache only stores)
---------------------------------------------------------------------------
-- Store a row: its fingerprint, its value as decoded (the row sync decodes it, PR.DecodeRow: the cache knows no item)
-- and why it is unknown ("" when the reason isn't given, nil when it isn't unknown). A row with the fingerprint the
-- entry holds already is no write. Returns true when the row held changed.
function PR.PutRow(guid, item, fp, value, unknown, source)
    local e = PR.Entry(guid, item)
    local changed = e.fp ~= fp
    if changed then e.value, e.unknown, e.fp = value, unknown, fp end
    if changed or e.source ~= source or not e.updatedAt then Stamp(guid, item, e, source) end
    return changed
end

-- The fingerprint a player announced for an item (nil: their AllSet doesn't send it). Not a write: it changes what
-- PR.RowStatus says, not the row held.
function PR.SetHeard(guid, item, fp)
    local e = PR.Entry(guid, item)
    if e.heard ~= fp then Changed(guid, item) end
    e.heard, e.heardAt = fp, GetTime()
end

-- The row sync gave up asking for the row with this fingerprint (no answer after its last try, RowSync.lua): what a
-- window shows instead of Checking. Not a write of the row.
function PR.SetAskGaveUp(guid, item, fp)
    local e = PR.Entry(guid, item)
    if e.gaveUp ~= fp then e.gaveUp = fp; Changed(guid, item) end
end

-- Whether the row announced is still awaited and the row sync gave up asking for it
function PR.AskGaveUp(guid, item)
    local e = PR.players[guid] and PR.players[guid][item]
    return (e and e.heard and e.gaveUp == e.heard and e.fp ~= e.heard) and true or false
end

-- Forget a row and what was announced for it (the player's AllSet stopped answering): a local write
function PR.ClearRow(guid, item)
    local e = PR.players[guid] and PR.players[guid][item]
    if e and (e.value ~= nil or e.fp or e.heard) then
        e.value, e.fp, e.heard, e.unknown = nil, nil, nil, nil
        Stamp(guid, item, e, "local")
    end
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

-- What the game shows about a member, from the cache. No formatting: display does that.
-- (Moved here from Game.lua, review F9: it reads only the cache.)
--   zone (name or nil),
--   status ("offline" | "ghost" | "dead" | "afk" | "dnd" | "online"),
--   level (or nil), class (localized), role ("TANK" ...)
local game = {}             -- reused: the panel asks twice a second and must not make garbage
function PR.GameState(guid)
    local get = PR.Get
    game.zone = get(guid, "game.zone")
    game.status = get(guid, "game.status")
    game.level = get(guid, "game.level")
    game.class = get(guid, "game.class")
    game.role = get(guid, "game.role")
    return game
end

---------------------------------------------------------------------------
-- Quest pages by quest ID (the quest panel, Holger, 11 Dec 2026): the last QUEST_PAGES_KEPT pages that arrived this
-- session, each with whose game it came from, so clicking back to a quest shows it at once. Only the text: counts and
-- states are always the latest rows.
---------------------------------------------------------------------------
PR.QUEST_PAGES_KEPT = 20
local pages, pageOrder, pagesStamp = {}, {}, 0
-- page: a decoded questPage row; guid and name: whose game it came from
function PR.KeepQuestPage(page, guid, name)
    local id = page.id
    local old = pages[id]
    if old and old.page == page then return end
    for i = #pageOrder, 1, -1 do if pageOrder[i] == id then table.remove(pageOrder, i) end end
    pageOrder[#pageOrder + 1] = id
    while #pageOrder > PR.QUEST_PAGES_KEPT do pages[table.remove(pageOrder, 1)] = nil end
    pages[id] = { page = page, guid = guid, name = name }
    pagesStamp = pagesStamp + 1
end
-- The page kept for a quest: { page, guid, name } or nil; and a number that changes with every page kept
function PR.KeptQuestPage(id) return pages[id] end
function PR.QuestPagesStamp() return pagesStamp end
