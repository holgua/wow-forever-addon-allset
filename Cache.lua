-- AllSet: the group table. One row per player and item (Items.lua), each written only by its player.
-- Every client keeps the fingerprints it hears (answers, hellos, F messages). A client that shows
-- something (it ran /allset this session) also keeps the rows: it asks for a row only when it doesn't
-- hold one with the announced fingerprint, and the owner whispers it back. Players who leave the group
-- are forgotten with the rest of their state (Core.lua).
local _, ns = ...
local PR = ns.PR

local ASK_DELAY = 0.3       -- asks arriving together (39 answers) go out as one or two messages

local wanted = {}           -- [item] = { [guid] = true }: rows to ask for in the next batch
local askQueued = false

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
end

-- Ask for every row this player announced that we don't hold yet, once per fingerprint
function PR.AskMissing(guid)
    local p = PR.players[guid]
    if not (p and p.fps and PR.hasChecked) or guid == PR.myGUID then return end
    p.asked = p.asked or {}
    for name, fp in pairs(p.fps) do
        local row = p.rows and p.rows[name]
        local item = PR.ITEM_BY_NAME[name]
        if item and not item.inline and (not row or row.fp ~= fp) and p.asked[name] ~= fp then
            p.asked[name] = fp
            wanted[name] = wanted[name] or {}
            wanted[name][guid] = true
            if not askQueued then askQueued = true; C_Timer.After(ASK_DELAY, FlushAsks) end
        end
    end
end

-- A new check may ask again for rows that never arrived
function PR.ForgetAsks()
    for _, p in pairs(PR.players) do p.asked = nil end
end

-- This client's own rows go straight into the table
function PR.StoreOwnRows()
    if not PR.myGUID then return end
    local me = PR.Player(PR.myGUID)
    me.fps, me.rows = me.fps or {}, me.rows or {}
    for _, item in ipairs(PR.ITEMS) do
        local own = PR.OwnRow(item.name)
        if not (me.rows[item.name] and me.rows[item.name].fp == own.fp) then
            me.rows[item.name] = { fp = own.fp, value = item.decode(own.value) }
        end
        me.fps[item.name] = own.fp
    end
end

-- A player announced their fingerprints (nil: their AllSet is older than protocol 2).
-- announce: a hello or F message, sent by the player on their own, not an answer to a check.
function PR.OnFingerprints(guid, fps, announce)
    local p = PR.Player(guid)
    if not fps then
        p.older, p.fps = true, nil
        PR.Changed()
        return
    end
    p.older = nil
    -- A row the player changed (a reload, an add-on turned on): say so in chat once the new row is here
    if announce and PR.hasChecked and p.rows then
        for name, fp in pairs(fps) do
            if p.rows[name] and p.rows[name].fp ~= fp then p.watch = PR.BeforeKey(guid) end
        end
    end
    p.fps = fps
    -- An inline item's value came with the fingerprints: it is its own row, nothing to ask for. Kept, like
    -- every row, only on a client that shows something.
    local arrived = false
    if PR.hasChecked then
        for name, value in pairs(fps) do
            local item = PR.ITEM_BY_NAME[name]
            if item and item.inline and not (p.rows and p.rows[name] and p.rows[name].fp == value) then
                p.rows = p.rows or {}
                p.rows[name] = { fp = value, value = item.decode(value) }
                arrived = true
            end
        end
    end
    PR.AskMissing(guid)
    if arrived and PR.OnRowArrived then PR.OnRowArrived(guid) end
    PR.Changed()
end

-- A whole row arrived
function PR.OnRow(guid, item, fp, value)
    local p = PR.players[guid]
    if not p or not PR.hasChecked then return end            -- not in the group, or we show nothing
    p.rows = p.rows or {}
    p.rows[item] = { fp = fp, value = PR.ITEM_BY_NAME[item].decode(value) }
    if PR.OnRowArrived then PR.OnRowArrived(guid) end
    PR.Changed()
end

-- "here" (the row matches what the player announced), "pending" (announced, not here yet),
-- "older" (their AllSet can't send this row), "none" (no AllSet, or never heard from)
function PR.RowStatus(guid, item)
    local p = PR.players[guid]
    if not p or p.allset ~= "yes" then return "none" end
    if p.older then return "older" end
    local fp = p.fps and p.fps[item]
    if p.fps and not fp then return "older" end           -- their AllSet doesn't know this item yet
    local row = p.rows and p.rows[item]
    if row and (not fp or row.fp == fp) then return "here" end
    if fp then return "pending" end
    return "none"
end

-- The decoded row (Items.lua decode), or nil when it isn't here
function PR.Row(guid, item)
    if PR.RowStatus(guid, item) ~= "here" then return nil end
    return PR.players[guid].rows[item].value
end
