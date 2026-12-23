-- Layer: network
-- AllSet: the watch (Holger, 6 Dec 2026: "one player looks at the status panel of another player: they want to see
-- changes instantly"). A client whose details panel or party panel shows other players says so in one W message
-- (Messages.lua), every player either window shows in it (9 Dec 2026); each of those players' AllSet then sends its
-- changes within 2 s instead of 30 s (Core.lua, PR.SendChangesSoon) and the rows right after them (Comm.lua), the
-- talent and bag windows' rows too while the W names them.
--
-- The lease ends by itself: the watched player's AllSet decides, by its own clock. A W counts for LEASE seconds;
-- the watcher sends one again every RENEW seconds while the panel stays on that player, so one lost W is survived and
-- two are not. Nothing has to arrive for a lease to end: a watcher who crashes, goes offline, leaves the group or is
-- behind a loading screen, and messages blocked in an encounter, all end it within LEASE seconds; closing the panel or
-- switching to another player sends one W, which ends it at once. A watcher stops renewing while AFK, or IDLE seconds
-- after the mouse was last on a window. The roster scan drops the leases of players who left or went offline.
local _, ns = ...
local PR = ns.PR

local LEASE, RENEW, IDLE, TICK, SETTLE = 75, 30, 600, 2, 0.5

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

-- An onDemand row whose reader needs a row of every other player (Items.lua, needs: the done quests read the party's
-- quest lists, Holger, 10 Dec 2026): while a watcher's window shows it, this client asks for those rows as a window of
-- its own would (once per fingerprint, RowSync.lua); called when a W comes and when a player announces new fingerprints
function PR.AskNeeded()
    for name in pairs(PR.WatchedItems()) do
        local need = PR.ITEM_BY_NAME[name] and PR.ITEM_BY_NAME[name].needs
        if need then
            for guid in PR.EachPlayer() do
                if guid ~= PR.myGUID then PR.AskOnDemand(guid, need) end
            end
        end
    end
end

-- Whether a W message's ids name this player: every player the watcher's windows show, their short ids run together
-- (8 characters each, 9 Dec 2026: the party panel watches the whole party); a list of one is an older AllSet's W
local function Names(ids, me)
    if ids == me then return true end
    for i = 1, #ids - 7, 8 do
        if ids:sub(i, i + 7) == me then return true end
    end
    return false
end

-- The quest a watcher's quest panel shows when its W names this player to send that quest's page (the questPage row,
-- Items.lua): the newest such W's, nil when none
function PR.PageAsked()
    if not PR.Watched() then return nil end
    local id, at
    for _, w in pairs(watchers) do
        if w.page and (not at or w.at > at) then id, at = w.page, w.at end
    end
    return id
end

-- The quest panel's rows (Items.lua: questCounts and questPage) exist only while a watcher asks for them: read again
-- when that changes. A watcher that asks anew hears their fingerprints in the next F message even when they are the
-- ones it heard before, and the rows follow it (Comm.lua)
local QUEST_ROWS = { "questCounts", "questPage" }
local function QuestAsks()
    local items = PR.WatchedItems()
    return (items.questCounts and "C" or "") .. (PR.PageAsked() or "")
end
local function QuestRowsAsked(before, fresh)
    local changed = false
    for _, name in ipairs(QUEST_ROWS) do
        if PR.RefreshOwnRows(name) then changed = true end
        if fresh[name] then PR.Unannounce(name); changed = true end
    end
    if changed or QuestAsks() ~= before then
        PR.StoreOwnRows()
        PR.Call("SendChangesSoon", true)
    end
end

-- A W message from a group member: watching this player (their id is in ids) or others, or nobody; page: the quest
-- its quest panel shows and the player it names to send that quest's page, "<quest ID>:<short id>" (an AllSet before
-- the quest panel sends none, one before 11 Dec 2026 ignores it)
function PR.OnWatch(guid, ids, keys, page)
    if not PR.HasPlayer(guid) then return end
    local asks = QuestAsks()
    local was = watchers[guid]
    local me = PR.ShortId(PR.myGUID)
    if not Names(ids or "", me) then
        watchers[guid] = nil
        if was and asks ~= QuestAsks() then QuestRowsAsked(asks, {}) end
        return
    end
    local before = PR.Watched()
    local items = {}
    for key in (keys or ""):gmatch("%w") do
        local item = PR.ITEM_BY_KEY[key]
        if item and item.onDemand then items[item.name] = true end
    end
    local qid, sender = (page or ""):match("^(%d+):(%w+)$")
    local pageID = sender == me and tonumber(qid) or nil
    watchers[guid] = { till = GetTime() + LEASE, items = items, page = pageID, at = GetTime() }
    -- what this watcher asks for anew: its rows go out even when the fingerprint is one sent before
    local fresh = {}
    local wasLive = was and GetTime() < was.till
    if items.questCounts and not (wasLive and was.items.questCounts) then fresh.questCounts = true end
    if pageID and not (wasLive and was.page == pageID) then fresh.questPage = true end
    if next(fresh) or asks ~= QuestAsks() then QuestRowsAsked(asks, fresh) end
    -- a change that was waiting for the 30 s goes out now
    if not before then PR.Call("SendChangesSoon", true) end
    PR.AskNeeded()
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
-- The watcher's side: the players this client's windows show
---------------------------------------------------------------------------
local sent = { ids = "", items = "", page = "", at = -1000, set = {} }  -- the last W sent; set: [guid] = true for each
                                                                       -- player in it
local mouseAt = -1000                                          -- when the mouse was last on a window

-- What each window says it shows (PR.Showing): [window] = { guids = { guid, ... }, keys = "" }
local shown = {}
local WINDOWS = { "details", "party", "dungeons" }     -- the order their players go into the W

-- Who sends a quest's page to the quest panel (Holger, 11 Dec 2026): among the players shown (guids, in the party
-- panel's order) who have the quest in their log (their questList row), are online and have an AllSet that knows the
-- page (its language row is here), first those whose game language is this client's, then the first of them in that
-- order. Each client orders its party frames its own way, so the players can't agree on "first" by themselves: the
-- watcher names the one. nil when nobody can send it.
local function InLog(guid, id)
    local row = PR.Row(guid, "questList")
    if not (type(row) == "table" and row.known) then return false end
    for _, list in ipairs({ row.ready, row.open }) do
        for _, q in ipairs(list) do if q.id == id then return true end end
    end
    return false
end
function PR.QuestPageSender(id, guids)
    local own = PR.myGUID and PR.Row(PR.myGUID, "language")
    local mine = type(own) == "table" and own.lang
    local first
    for _, guid in ipairs(guids or {}) do
        local row = PR.Row(guid, "language")
        local lang = type(row) == "table" and row.known and row.lang
        if guid ~= PR.myGUID and lang and PR.HasPlayer(guid) and PR.Get(guid, "game.status") ~= "offline"
           and PR.Get(guid, "allset.state") == "yes" and InLog(guid, id) then
            if lang == mine then return guid end
            first = first or guid
        end
    end
    return first
end
-- Whether a quest is in this player's own log: its page comes from this client's game, nobody sends it
function PR.QuestInOwnLog(id) return PR.myGUID ~= nil and InLog(PR.myGUID, id) end

-- The players to say this client watches, run together as short ids, the keys of the onDemand rows the windows show,
-- the set of those players, and the quest page asked for ("<quest ID>:<short id>"); "" when nobody
local target = { set = {} }
local function Target()
    local set = target.set
    for g in pairs(set) do set[g] = nil end
    local ids, keys, page = "", "", ""
    -- away is secret inside a dungeon: the mouse alone says idle there
    local away = PR.GameAPI.UnitIsAFK and PR.GameAPI.UnitIsAFK("player")
    local idle = GetTime() - mouseAt >= IDLE or not PR.Secret(away) and away
    if not idle then
        local want = {}
        for _, name in ipairs(WINDOWS) do
            local s = shown[name]
            if s then
                for _, guid in ipairs(s.guids) do
                    if not set[guid] and guid ~= PR.myGUID and PR.HasPlayer(guid)
                       and PR.Get(guid, "allset.state") == "yes" then      -- no AllSet: nobody to tell
                        set[guid] = true
                        ids = ids .. PR.ShortId(guid)
                    end
                end
                for k in s.keys:gmatch("%w") do want[k] = true end
                -- the quest panel beside it: the page of a quest not in this player's own log, from one player
                local sender = s.quest and not PR.QuestInOwnLog(s.quest) and PR.QuestPageSender(s.quest, s.guids)
                if sender and set[sender] then
                    page = s.quest .. ":" .. PR.ShortId(sender)
                    want[PR.ITEM_BY_NAME.questPage.key] = true
                end
            end
        end
        if ids ~= "" then
            for _, item in ipairs(PR.ITEMS) do
                if want[item.key] then keys = keys .. item.key end
            end
        end
    end
    if ids == "" then page = "" end
    return ids, keys, set, page
end

local looping = false
local Loop
local function Check()
    local ids, keys, set, page = Target()
    local now = GetTime()
    if not PR.GroupChannel() then
        sent.ids, sent.items, sent.page = "", "", ""
        for g in pairs(sent.set) do sent.set[g] = nil end
    elseif ids ~= sent.ids or keys ~= sent.items or page ~= sent.page or (ids ~= "" and now - sent.at >= RENEW) then
        PR.SendWatch(ids, keys, page)
        sent.ids, sent.items, sent.page, sent.at = ids, keys, page, now
        for g in pairs(sent.set) do sent.set[g] = nil end
        for g in pairs(set) do sent.set[g] = true end
    end
    -- while it watches somebody, look every TICK seconds: a window may close without a redraw (Esc)
    if sent.ids ~= "" and not looping then
        looping = true
        C_Timer.After(TICK, Loop)
    end
end
Loop = function()
    looping = false
    Check()
end

-- A window says what it shows (the details panel, the party panel and the dungeon panel twice a second while open,
-- and when they open, switch player or close): window, "details", "party" or "dungeons"; guids, the players it shows
-- (a GUID, a list of them, or nil: closed); items, { [item name] = true } for the onDemand rows it and the windows
-- opened from it show (nil: none); mouse, true while the mouse is on it; now, true when it was opened or switched by
-- the mouse or a command. It is looked at SETTLE seconds later, so that clicking through the side tabs sends one W, not
-- one per tab. Every window's players go into one W (9 Dec 2026). quest: the quest the quest panel beside the window
-- shows (the party panel's, 11 Dec 2026), nil when none: its page is asked of one player (PR.QuestPageSender). The
-- watch never looks at a window itself.
local ONE = {}              -- a single GUID as a list of one, reused
function PR.Showing(window, guids, items, mouse, now, quest)
    if mouse or now then mouseAt = GetTime() end
    local s = shown[window]
    if not s then s = { guids = {}, keys = "" }; shown[window] = s end
    local questChanged = s.quest ~= quest
    s.quest = quest
    if type(guids) == "string" then
        ONE[1] = guids
        guids = ONE
    end
    local list = s.guids
    local before = #list
    local n = guids and #guids or 0
    local changed = n ~= before
    for i = 1, n do
        if list[i] ~= guids[i] then changed = true; list[i] = guids[i] end
    end
    for i = before, n + 1, -1 do list[i] = nil end
    local keys = ""
    if items then
        for _, item in ipairs(PR.ITEMS) do
            if items[item.name] then keys = keys .. item.key end
        end
    end
    changed = changed or keys ~= s.keys or questChanged
    s.keys = keys
    if list[1] or sent.ids ~= "" or changed then PR.Later("watch", SETTLE, Check) end
end

-- Whether a window of this client shows this player's own rows: Performance.lua then works out its values every 2 s
-- instead of every 15. A lease alone doesn't: the watcher's F messages would then come every 2 s and hold back its quick
-- rows (a turn-in) by that much.
function PR.PerfLive()
    for _, s in pairs(shown) do
        for _, guid in ipairs(s.guids) do
            if guid == PR.myGUID then return true end
        end
    end
    return false
end

-- Whether this client's last W asked this player for this onDemand row (it then comes after the player's F unasked)
function PR.WatchingRow(guid, item)
    local def = PR.ITEM_BY_NAME[item]
    return def and sent.set[guid] == true and sent.items:find(def.key, 1, true) ~= nil or false
end

-- A watched player's AllSet said hello: it may have restarted and forgotten its leases
function PR.OnWatchedHello(guid)
    if guid and sent.set[guid] then
        sent.at = -1000
        PR.Later("watch", SETTLE, Check)
    end
end
