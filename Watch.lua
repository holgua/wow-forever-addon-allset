-- Layer: network
-- AllSet: the watch (Holger, 6 Dec 2026: "one player looks at the status panel of another player: they want to see
-- changes instantly"). A client whose details panel shows another player says so in a W message (Messages.lua); that
-- player's AllSet then sends its changes within 2 s instead of 30 s (Core.lua, PR.SendChangesSoon) and the rows right
-- after them (Comm.lua), the talent and bag windows' rows too while the W names them.
--
-- The lease ends by itself: the watched player's AllSet decides, by its own clock. A W counts for LEASE seconds;
-- the watcher sends one again every RENEW seconds while the panel stays on that player, so one lost W is survived and
-- two are not. Nothing has to arrive for a lease to end: a watcher who crashes, goes offline, leaves the group or is
-- behind a loading screen, and messages blocked in an encounter, all end it within LEASE seconds; closing the panel or
-- switching to another player sends one W, which ends it at once. A watcher stops renewing while AFK, or IDLE seconds
-- after the mouse was last on the panel. The roster scan drops the leases of players who left or went offline.
local _, ns = ...
local PR = ns.PR

local LEASE, RENEW, IDLE, TICK, SETTLE = 75, 30, 600, 2, 0.5
PR.WATCH_LEASE, PR.WATCH_RENEW, PR.WATCH_IDLE = LEASE, RENEW, IDLE

---------------------------------------------------------------------------
-- The watched player's side: who watches this player, until when
---------------------------------------------------------------------------
local watchers = {}         -- [guid] = { till = time, items = { [item name] = true } }

-- Whether a group member's panel shows this player now (leases that ran out are dropped here)
function PR.Watched()
    local now = GetTime()
    for guid, w in pairs(watchers) do
        if now >= w.till then watchers[guid] = nil end
    end
    return next(watchers) ~= nil
end

-- The onDemand rows the watchers' windows show: { [item name] = true }
local NONE = {}
function PR.WatchedItems()
    if not PR.Watched() then return NONE end
    local out
    for _, w in pairs(watchers) do
        for name in pairs(w.items) do out = out or {}; out[name] = true end
    end
    return out or NONE
end

-- A W message from a group member: watching this player (ids is this player's id) or somebody else, or nobody
function PR.OnWatch(guid, ids, keys)
    if not PR.HasPlayer(guid) then return end
    if ids ~= PR.ShortId(PR.myGUID) then
        watchers[guid] = nil
        return
    end
    local before = PR.Watched()
    local items = {}
    for key in (keys or ""):gmatch("%w") do
        local item = PR.ITEM_BY_KEY[key]
        if item and item.onDemand then items[item.name] = true end
    end
    watchers[guid] = { till = GetTime() + LEASE, items = items }
    -- a change that was waiting for the 30 s goes out now
    if not before and PR.SendChangesSoon then PR.SendChangesSoon(true) end
end

-- The roster scan (Core.lua): online[guid] is true for a member online. Leases of anyone else end now.
function PR.ForgetWatchers(online)
    for guid in pairs(watchers) do
        if not online[guid] then watchers[guid] = nil end
    end
end

-- How many leases are running and how long the longest has left, for the sync report
function PR.WatchLeases()
    local n, left = 0, 0
    if PR.Watched() then
        for _, w in pairs(watchers) do n, left = n + 1, math.max(left, w.till - GetTime()) end
    end
    return n, left
end

---------------------------------------------------------------------------
-- The watcher's side: the player this client's details panel shows
---------------------------------------------------------------------------
local sent = { guid = nil, items = "", at = -1000 }     -- the last W sent
local mouseAt = -1000                                     -- when the mouse was last on the panel

-- What the windows say they show (PR.Showing): the player, and the keys of the onDemand rows their windows show
local shown = { guid = nil, keys = "" }

-- The player to say this client watches, and the keys of the onDemand rows its windows show; nil when nobody
local function Target()
    local guid = shown.guid
    if not guid or guid == PR.myGUID or not PR.HasPlayer(guid) then return nil end
    if GetTime() - mouseAt >= IDLE then return nil end
    if UnitIsAFK and UnitIsAFK("player") then return nil end
    if PR.Get(guid, "allset.state") ~= "yes" then return nil end      -- no AllSet: nobody to tell
    return guid, shown.keys
end

local looping = false
local Loop
local function Check()
    local guid, keys = Target()
    keys = keys or ""
    local now = GetTime()
    if not PR.GroupChannel() then
        sent.guid, sent.items = nil, ""
    elseif guid ~= sent.guid or keys ~= sent.items or (guid and now - sent.at >= RENEW) then
        PR.SendWatch(guid and PR.ShortId(guid) or "", keys)
        sent.guid, sent.items, sent.at = guid, keys, now
    end
    -- while it watches somebody, look every TICK seconds: the panel may close without a redraw (Esc)
    if sent.guid and not looping then
        looping = true
        C_Timer.After(TICK, Loop)
    end
end
Loop = function()
    looping = false
    Check()
end

-- The windows say what they show (the details panel twice a second while it is open, and when it opens, switches
-- player or closes): guid, the player it shows (nil: closed); items, { [item name] = true } for the onDemand rows the
-- talent and bag windows show (nil: none); mouse, true while the mouse is on the panel; now, true when the panel was
-- opened or switched by the mouse or a command. It is looked at SETTLE seconds later, so that clicking through the
-- side tabs sends one W, not one per tab. The watch never looks at a window itself.
function PR.Showing(guid, items, mouse, now)
    if mouse or now then mouseAt = GetTime() end
    local keys = ""
    if items then
        for _, item in ipairs(PR.ITEMS) do
            if items[item.name] then keys = keys .. item.key end
        end
    end
    local changed = guid ~= shown.guid or keys ~= shown.keys
    shown.guid, shown.keys = guid, keys
    if guid or sent.guid or changed then PR.Later("watch", SETTLE, Check) end
end

-- Whether this client's last W asked this player for this onDemand row (it then comes after the player's F unasked)
function PR.WatchingRow(guid, item)
    local def = PR.ITEM_BY_NAME[item]
    return def and guid == sent.guid and sent.items:find(def.key, 1, true) ~= nil or false
end

-- The watched player's AllSet said hello: it may have restarted and forgotten its leases
function PR.OnWatchedHello(guid)
    if guid and guid == sent.guid then
        sent.at = -1000
        PR.Later("watch", SETTLE, Check)
    end
end
