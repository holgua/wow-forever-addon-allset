-- Layer: network
-- AllSet: the row sync. Decides which rows of the group table (Items.lua) this client asks for and which it keeps,
-- and puts them into the cache (Cache.lua: PR.PutRow, PR.SetHeard, PR.ClearRow). The cache stores; this file decides.
--
-- Every client keeps the fingerprints it hears (answers, hellos, F messages). A client that shows something (it ran
-- /allset this session, PR.hasChecked) also keeps the rows: it asks for a row only when it doesn't hold one with the
-- announced fingerprint and nobody else asked for it, and the owner sends it to the group. Only the row announced
-- last is applied: a late copy of an older one is dropped.
--
-- What it keeps for itself, per player and item (PR.SyncRecord): the fingerprint asked for (askedFp, askedAt), how
-- often (tries for this fingerprint, asks in all), when the wait for it began (askStartFp, askStartAt: the debug
-- panel's response time) and when another player's ask or the row's parts counted as asked (coveredAt). Parts
-- arriving are Comm.lua's (PR.PartsArriving).
local _, ns = ...
local PR = ns.PR

local ASK_DELAY = 0.3       -- asks arriving together (39 answers) go out as one or two messages
local ASK_LATER = 1.5       -- the asks of a client that didn't send the query: 1.5 to 2.5 s
local ASK_SPREAD = 1
local ASK_AGAIN = 8         -- a row asked for that isn't here 8 s later is asked for again (the ask or a part got lost),
local ASK_TRIES = 6         -- up to 6 times per fingerprint
PR.ASK_TRIES = ASK_TRIES    -- the debug panel: a row asked for this often that isn't here is given up

local wanted = {}           -- [item] = { [guid] = true }: rows to ask for in the next batch
local askQueued = false
PR.asksWaiting = 0          -- asks in the next batch (the tests)
local records = {}          -- [guid] = { [item] = record }: see the top of this file
local early = {}            -- [guid] = { [item] = { fp, value, at } }: a row that arrived before its announcement
local EARLY_KEEP = 30

local function Record(guid, item)
    local p = records[guid]
    if not p then p = {}; records[guid] = p end
    local r = p[item]
    if not r then r = {}; p[item] = r end
    return r
end

-- What this client keeps about asking for one player's row, or nil when it never asked (the debug panel, the tests)
function PR.SyncRecord(guid, item)
    return records[guid] and records[guid][item]
end

-- The roster scan (Core.lua): forget what we asked of players who left, with the cache's entries (PR.KeepPlayers)
function PR.ForgetAsksOf(inGroup)
    for guid in pairs(records) do
        if inGroup[guid] == nil then records[guid] = nil end
    end
    for guid in pairs(early) do
        if inGroup[guid] == nil then early[guid] = nil end
    end
end

-- Whether a row asked for is still awaited: "asked" or "gave up" (asked ASK_TRIES times), and how often; nil when
-- it isn't asked for or is here
function PR.AskState(guid, item)
    local r, e = PR.SyncRecord(guid, item), PR.Peek(guid, item)
    if not (r and r.askedFp and e and r.askedFp == e.heard and e.fp ~= e.heard) then return nil end
    return (r.tries or 0) >= ASK_TRIES and "gave up" or "asked", r.tries or 1
end

---------------------------------------------------------------------------
-- Asks
---------------------------------------------------------------------------
local function FlushAsks()
    askQueued = false
    local channel = PR.GroupChannel()
    for item, set in pairs(wanted) do
        local guids = {}
        for guid in pairs(set) do
            if PR.HasPlayer(guid) then guids[#guids + 1] = guid end
        end
        table.sort(guids)
        if channel and #guids > 0 then PR.SendAsk(item, guids, channel) end
    end
    wanted = {}
    PR.asksWaiting = 0
end

local againAt = nil         -- when AskAgain runs next: one timer, moved earlier when a sooner one is due
local AskAgain
local function AgainIn(wait)
    local at = GetTime() + wait
    if againAt and againAt <= at + 0.01 then return end
    againAt = at
    C_Timer.After(wait, function()
        if againAt == at then againAt = nil; AskAgain() end
    end)
end

-- A row counts as asked for this fingerprint: by us (asks counted) or by someone else (covered)
local function MarkAsked(r, fp)
    if r.askedFp ~= fp then r.tries = 0 end
    if r.askStartFp ~= fp then r.askStartFp, r.askStartAt = fp, GetTime() end    -- the Row response time starts
    r.askedFp, r.askedAt = fp, GetTime()
    AgainIn(ASK_AGAIN)
end

local function Ask(guid, item, fp)
    local r = Record(guid, item)
    MarkAsked(r, fp)
    r.asks, r.tries = (r.asks or 0) + 1, (r.tries or 0) + 1
    if r.tries >= ASK_TRIES then PR.SetAskGaveUp(guid, item, fp) end      -- the windows say so (PR.AskGaveUp)
    wanted[item] = wanted[item] or {}
    wanted[item][guid] = true
    PR.asksWaiting = PR.asksWaiting + 1
    -- The player who checks (typed /allset, or leads the group) asks first; everyone else waits a little longer, so
    -- that they hear that ask (or the row itself, which comes to the whole group) and don't send their own (PR.OnAskHeard)
    local first = PR.typed or PR.IsLeader()
    if not askQueued then
        askQueued = true
        C_Timer.After(first and ASK_DELAY or (ASK_LATER + math.random() * ASK_SPREAD), FlushAsks)
    end
end

-- Rows asked for that haven't arrived: ask again, ASK_AGAIN seconds after the last ask, at most ASK_TRIES times
AskAgain = function()
    if not PR.hasChecked then return end
    local now, soonest = GetTime(), nil
    for guid, p in pairs(records) do
        for item, r in pairs(p) do
            local e = PR.Peek(guid, item)
            if e and r.askedFp and r.askedFp == e.heard and e.fp ~= e.heard and (r.tries or 0) < ASK_TRIES then
                if now - (r.askedAt or 0) >= ASK_AGAIN - 0.01 then Ask(guid, item, r.askedFp) end
                local due = (r.askedAt or now) + ASK_AGAIN - now        -- look again when the first one is due
                soonest = math.max(0.1, math.min(soonest or due, due))
            end
        end
    end
    if soonest then AgainIn(soonest) end
end

-- Another player asked for a row, or its parts are arriving: it comes to the whole group, so a row we lack and were
-- about to ask for counts as asked (asked again later if it doesn't arrive)
local function Covered(guid, item, fp)
    local e = PR.Peek(guid, item)
    if not (e and fp and e.fp ~= fp) then return end
    if wanted[item] and wanted[item][guid] then
        wanted[item][guid] = nil
        PR.asksWaiting = math.max(0, PR.asksWaiting - 1)
    end
    local r = Record(guid, item)
    MarkAsked(r, fp)
    r.coveredAt = GetTime()
end

-- Another player asked for a row (ids: short GUIDs of its owners)
function PR.OnAskHeard(item, ids)
    if not PR.hasChecked or not PR.ITEM_BY_NAME[item] then return end
    local set = {}
    for id in ids:gmatch("[^,]+") do set[id] = true end
    for guid in PR.EachPlayer() do
        local e = PR.Peek(guid, item)
        if e and set[PR.ShortId(guid)] then Covered(guid, item, e.heard) end
    end
end

-- An ask of ours about to leave (queued at the time given): the short ids of the players whose row nobody else has
-- asked for or started sending since, comma-separated, or nil when there are none left
function PR.StillToAsk(item, ids, queuedAt)
    local keep, seen = {}, {}
    for guid in PR.EachPlayer() do
        local id, e, r = PR.ShortId(guid), PR.Peek(guid, item), PR.SyncRecord(guid, item)
        if not seen[id] and ("," .. ids .. ","):find("," .. id .. ",", 1, true) and e and e.heard and e.fp ~= e.heard
           and not (r and r.coveredAt and r.coveredAt >= queuedAt) then
            seen[id] = true
            keep[#keep + 1] = id
        end
    end
    if #keep == 0 then return nil end
    table.sort(keep)
    return table.concat(keep, ",")
end

-- Whether a row heard on its way is worth keeping: from a player in the group, on a client that shows something, and
-- not the one we hold already (rows go to the whole group), nor one announced before (older). Another version may be
-- the next one, arriving before its announcement (PR.OnRow keeps it a while). The one announced last is always
-- wanted, also when it was announced before too (Holger, 8 Dec 2026: an item put on and taken off again brings the
-- bags back to a fingerprint they had; dropped as older, the row was asked for again and again and never taken).
function PR.WantsRow(guid, item, fp)
    if not PR.HasPlayer(guid) or not PR.hasChecked then return false end
    local e, r = PR.Peek(guid, item), PR.SyncRecord(guid, item)
    if e and e.fp == fp then return false end
    if e and e.heard == fp then return true end
    for _, old in ipairs(r and r.older or {}) do
        if old == fp then return false end
    end
    return true
end

-- Ask for every row this player announced that we don't hold yet, once per fingerprint (asked again if it doesn't come)
function PR.AskMissing(guid)
    if not (PR.HasPlayer(guid) and PR.hasChecked) or guid == PR.myGUID then return end
    for _, item in ipairs(PR.ITEMS) do
        local e, r = PR.Peek(guid, item.name), PR.SyncRecord(guid, item.name)
        local fp = e and e.heard
        if fp and not item.inline and not item.onDemand and e.fp ~= fp and not (r and r.askedFp == fp) then
            Ask(guid, item.name, fp)
        end
    end
end

-- An onDemand row (Items.lua) is asked for only here: while the mouse is on a bar that shows it (the details panel's
-- tooltips, Holger, 3 Dec 2026), once per fingerprint, asked again like any row if it doesn't come
function PR.AskOnDemand(guid, item)
    if not (PR.HasPlayer(guid) and PR.hasChecked) or guid == PR.myGUID then return end
    local e, r = PR.Peek(guid, item), PR.SyncRecord(guid, item)
    local fp = e and e.heard
    if fp and e.fp ~= fp and not (r and r.askedFp == fp) then Ask(guid, item, fp) end
end

-- A new check may ask again for rows that never arrived
function PR.ForgetAsks()
    for _, p in pairs(records) do
        for _, r in pairs(p) do r.askedFp = nil end
    end
end

---------------------------------------------------------------------------
-- Rows in
---------------------------------------------------------------------------
-- A reader with a timer of its own (Performance.lua, every 15 s) says its rows may have changed: read them again, and
-- when one changed store it, announce it within 2 s while a group member watches this player (else it waits for the
-- next hello) and redraw. ...: the rows' names.
function PR.OwnRowsChanged(...)
    local changed = false
    for i = 1, select("#", ...) do
        if PR.RefreshOwnRows((select(i, ...))) then changed = true end
    end
    if not changed then return end
    PR.StoreOwnRows()
    if PR.Watched() then PR.Call("SendChangesSoon", true) end
    PR.Call("Changed")
end

-- Hand a row to the cache, decoded (the cache knows no item): decoded only when its fingerprint is new to the cache
local function PutRow(guid, def, fp, raw, source)
    local value, unknown
    local e = PR.Peek(guid, def.name)
    if not (e and e.fp == fp) then value, unknown = PR.DecodeRow(def, raw) end
    return PR.PutRow(guid, def.name, fp, value, unknown, source)
end

-- This client's own rows go straight into the table: local writes, the same path as everyone else's
function PR.StoreOwnRows()
    local me = PR.myGUID
    if not me then return end
    for _, item in ipairs(PR.ITEMS) do
        local own = PR.OwnRow(item.name)
        PutRow(me, item, own.fp, own.value, "local")
        PR.SetHeard(me, item.name, own.fp)
    end
    PR.Put(me, "allset.protocol", PR.PROTOCOL, "local")
end

-- A player's shared rows are gone (no answer to a check): what we held no longer counts
function PR.ForgetShared(guid)
    if not PR.HasPlayer(guid) then return end
    for _, item in ipairs(PR.ITEMS) do PR.ClearRow(guid, item.name) end
    if PR.Peek(guid, "allset.protocol") then PR.Put(guid, "allset.protocol", nil, "local") end
end

-- Whether a hello or F message announces a row the player changed (a reload, an add-on turned on) that isn't a
-- frequent item (bags change with every loot, durability with every death) or a heartbeat item (framerate and network
-- change with every update). Writes nothing.
local function AnnouncesChange(guid, fps)
    if not PR.hasChecked or type(fps) ~= "table" then return false end
    for name, fp in pairs(fps) do
        local e, item = PR.Peek(guid, name), PR.ITEM_BY_NAME[name]
        if e and e.fp and e.fp ~= fp and not (item and (item.frequent or item.beat)) then return true end
    end
    return false
end

-- A player announced their fingerprints ("older" or "newer": their AllSet speaks an older or a newer protocol than
-- this one, so their fingerprints can't be read).
-- announce: a hello or F message, sent by the player on their own, not an answer to a check: a row they changed gets
-- a chat line once it is here (Core.lua, PR.WatchForChange, told before anything is stored).
-- partial: an F message, which names only the items that changed (protocol 3): the others stay as they were.
-- hello: the player's AllSet just started or came out of a loading screen, so it missed whatever was sent meanwhile,
-- our asks too: rows still missing are asked for again.
function PR.OnFingerprints(guid, fps, announce, hello, partial)
    if not PR.HasPlayer(guid) then PR.Call("QueueRosterScan") end   -- joined or left: see PR.OnSeen
    if fps == "older" or fps == "newer" then
        PR.Put(guid, "allset.protocol", fps, "network")
        PR.Call("Changed")
        return
    end
    if announce and AnnouncesChange(guid, fps) then PR.Call("WatchForChange", guid) end
    PR.Put(guid, "allset.protocol", PR.PROTOCOL, "network")
    local arrived, pushed = false, nil
    for _, item in ipairs(PR.ITEMS) do
        local fp = fps[item.name]
        -- A hello or F message that changes a fingerprint we heard before is followed by that row, unasked (Comm.lua;
        -- an onDemand one only if our watch asked for it): no ask for it, only if it doesn't come (ASK_AGAIN)
        local before = announce and fp and not item.inline and PR.Peek(guid, item.name)
        if before and before.heard and before.heard ~= fp
           and (not item.onDemand or PR.WatchingRow(guid, item.name)) then
            pushed = pushed or {}
            pushed[item.name] = fp
        end
        -- The fingerprint announced before this one: its rows still passing by are older, not worth keeping
        local was = PR.Peek(guid, item.name)
        if fp and was and was.heard and was.heard ~= fp then
            local r = Record(guid, item.name)
            r.older = r.older or {}
            table.insert(r.older, 1, was.heard)
            r.older[5] = nil
        end
        -- An F message names only the items that changed (protocol 3): the others stay as they were
        if fp or (PR.Peek(guid, item.name) and not partial) then
            PR.SetHeard(guid, item.name, fp)
            -- A hello: the player may have missed our ask (a loading screen), ask again; not for a row on its way
            -- (pushed after an F message, or asked for by someone else, in the last ASK_AGAIN seconds)
            local r = hello and PR.SyncRecord(guid, item.name)
            if r and not (r.coveredAt and GetTime() - r.coveredAt < ASK_AGAIN) then r.askedFp = nil end
            -- An inline item's value came with the fingerprints: it is its own row, nothing to ask for. Kept,
            -- like every row, only on a client that shows something. A heartbeat item's new value (framerate,
            -- network) judges nothing, so it isn't the row a chat line waits for (PR.OnRowArrived): with a reload's
            -- hello it would take that line's turn before the add-ons row came.
            if fp and item.inline and PR.hasChecked and PutRow(guid, item, fp, fp, "network")
               and not item.beat then
                arrived = true
            end
            -- The row came before the message that announces it (messages overtake each other, or the owner sent it
            -- to someone's ask just before): it is here
            local x = fp and early[guid] and early[guid][item.name]
            if x and x.fp == fp then
                early[guid][item.name] = nil
                if GetTime() - x.at < EARLY_KEEP and PR.hasChecked and PutRow(guid, item, fp, x.value, "network") then
                    arrived = true
                end
            end
        end
    end
    for name, fp in pairs(pushed or {}) do Covered(guid, name, fp) end
    PR.AskMissing(guid)
    if arrived then PR.Call("OnRowArrived", guid) end
    PR.Call("Changed")
end

-- Part of a row arrived: the newest one on its way needs no ask of ours
function PR.OnRowPart(guid, item, fp)
    if not (PR.HasPlayer(guid) and PR.hasChecked) then return end
    local e = PR.Peek(guid, item)
    if e and fp == e.heard then Covered(guid, item, fp) end
end

-- A whole row arrived. Only the row the player announced last is applied: a late copy of an older one (the player
-- changed it while it was on its way) would replace the newer row, or one that isn't asked for again.
function PR.OnRow(guid, item, fp, value)
    if not (PR.HasPlayer(guid) and PR.hasChecked) then return end     -- not in the group, or we show nothing
    local e = PR.Peek(guid, item)
    if not e or fp ~= e.heard then
        -- Not announced (yet): kept a while, in case its announcement is still on its way (PR.OnFingerprints)
        if not (e and e.fp == fp) then
            early[guid] = early[guid] or {}
            early[guid][item] = { fp = fp, value = value, at = GetTime() }
        end
        return
    end
    local r = PR.SyncRecord(guid, item)
    if r and r.askStartFp == fp and r.askStartAt then              -- a row we asked for is here: how long it took
        PR.NoteRowTime(guid, item, GetTime() - r.askStartAt)
        r.askStartFp, r.askStartAt = nil, nil
    end
    PutRow(guid, PR.ITEM_BY_NAME[item], fp, value, "network")
    PR.Call("OnRowArrived", guid)
    PR.Call("Changed")
end
