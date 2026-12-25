-- Layer: wiring
-- AllSet: the wiring: the check (manual and automatic), the heartbeat, the events, the slash commands; what follows
-- from what a lower layer says (PR.Handle, at the end). The roster is Roster.lua, the commands' help Chat.lua. A
-- check writes nothing to chat (Holger, 9 Dec 2026): the badges and the Details tab show its result.
local ADDON, ns = ...
local PR = ns.PR

local WAIT = 3              -- seconds to wait for answers
local ASK_AGAIN = 5         -- players whose answer didn't arrive are asked again every 5 s after the check,
local ASK_TIMES = 3         -- up to 3 times (a lost or slow message): a late answer corrects the result
local HEARTBEAT = 60        -- every AllSet in a group sends a hello every 60 s, changed or not
local SILENT = 150          -- an AllSet not heard from for 2 heartbeats and a half is asked again (a check of its own)
local AUTO_GAP = 10         -- at most one automatic re-check every 10 seconds
local AUTO_LEAD = 1         -- an automatic check starts 1 s after a join on the leader's client (later if it checked in
local AUTO_OTHERS = 12      -- the last 10 s), 12 to 15 s after it on everyone else's: so the leader's query comes first,
local AUTO_SPREAD = 3       -- and everyone takes part in it (when the leader has no AllSet: the AllSet with the lowest GUID)
local AUTO_OWN = 3          -- after this client's own login or reload, 3 to 6 s: nobody else checks for it
local LOCKDOWN_HOLD = 150   -- no automatic check while the game refused a message for lockdown in the last 150 s
                            -- (restricted content: nobody could answer, and every AllSet would turn orange)

local lastFullQuery = -1e9  -- when the last check of the whole group started, ours or another player's
local early = {}            -- [checkId] = { [guid] = true }: answers heard before their query (a shared check)

local Leader = PR.IsLeader

-- Your own rows read fresh and stored, the game's view of you read, nothing sent: what your own bag window
-- shows is never older than the moment it draws. nil when the game doesn't know you yet.
function PR.RefreshSelf()
    local me = PR.GameAPI.UnitGUID("player")
    if not me then return nil end
    if not PR.myGUID then PR.SetMe(me) end
    PR.RefreshFrequentRows()
    PR.StoreOwnRows()
    PR.Put(me, "allset.state", "yes", "local")
    PR.Put(me, "allset.version", PR.VERSION, "local")
    if not PR.RefreshGameRows(me) then return nil end
    return me
end

-- Where this client is in its session, in order: "loaded" (ADDON_LOADED, the first roster scan done), "loggedIn"
-- (PLAYER_LOGIN: own rows may be read), "announced" (the first hello went out: F messages may follow it)
local PHASES = { loaded = 1, loggedIn = 2, announced = 3 }
PR.phase = nil
function PR.Reached(phase) return (PHASES[PR.phase] or 0) >= PHASES[phase] end
local function Enter(phase) if not PR.Reached(phase) then PR.phase = phase end end

-- Badges, the bag window and the talent window are redrawn at most once a frame, however many answers or events arrive
-- in it; the AllSet window looks twice a second by itself
local function RefreshWindows()
    PR.RefreshBagWindow()
    PR.RefreshTalentWindow()
end
local function Changed()
    PR.QueueBadgeUpdate()
    PR.Later("redraw", 0, RefreshWindows)
end
PR.Changed = Changed

-- A rule's setting changed (the required list, a rule switched on or off, the durability minimum): the badges and
-- panels judge again on the rows this client holds; nothing is sent
PR.RulesChanged = Changed

-- Something told us this player has AllSet: an answer, a query of their own, or their hello.
function PR.OnSeen(guid, version, checkId)
    -- A player the cache doesn't hold: one who just joined (the roster event may come after their hello) or one who
    -- just left (a late message). The next roster scan keeps the one and forgets the other.
    if not PR.HasPlayer(guid) then PR.QueueRosterScan() end
    local before = PR.Get(guid, "allset.state")
    PR.Put(guid, "allset.state", "yes", "network")
    if version and version ~= "" then PR.Put(guid, "allset.version", PR.SafeText(version), "network") end
    if before ~= "yes" then PR.Put(guid, "check.badgeSince", GetTime(), "local") end
    local check = PR.check
    if check and check.pending[guid] then
        -- a late answer (the game held it back: throttle, restricted content, a slow or lossy connection) corrects the
        -- result like any other
        check.pending[guid] = nil
        PR.Put(guid, "check.answer", "answered", "network")
    end
    if checkId and checkId ~= "" and not (check and check.id == checkId) then
        early[checkId] = early[checkId] or {}
        early[checkId][guid] = true
    end
    Changed()
end

-- A row arrived (item: its name, when one whole row came)
local QuestListArrived
function PR.OnRowArrived(guid, item)
    PR.RefreshItemNames(guid)               -- a new equipment row: the levels and qualities Fit's age needs
    -- another player's quest list: which of its quests this player finished long ago (the questsDone row, Quests.lua)
    if item == "questList" and QuestListArrived then QuestListArrived() end
end

---------------------------------------------------------------------------
-- The check
---------------------------------------------------------------------------
PR.counter = 0

-- auto: an automatic check (a join, a player online again). only: { [guid] = true }, a check of these players alone
-- (their AllSet went silent): only they are asked, everyone else keeps what we know. shared: the id of another
-- player's check of the whole group, just heard: this client takes part in it without a query of its own (the answers
-- go to the whole group), so that one query brings every player in the group up to date.
function PR.StartCheck(auto, only, shared)
    if InCombatLockdown and InCombatLockdown() then
        if shared then return end
        -- After the fight, through PR.ScheduleAuto: the first checker goes first and the others take part in its
        -- check. A check of silent players isn't kept: the heartbeat looks for them again.
        if auto and not only and not PR.autoAfter then PR.autoAfter, PR.autoSince = "combat", GetTime()
        elseif not auto then PR.Print("Not during combat. Try again after the fight.") end
        return
    end
    if auto and not shared and PR.lockdownAt and GetTime() - PR.lockdownAt < LOCKDOWN_HOLD then
        if not only and not PR.autoAfter then
            PR.autoAfter, PR.autoSince = "lockdown", GetTime()
            C_Timer.After(PR.lockdownAt + LOCKDOWN_HOLD - GetTime() + 0.1, PR.AutoAfterLockdown)
        end
        return
    end
    if not auto then PR.SetTyped() end
    -- One check at a time; /allset takes over from another player's check this client takes part in. An automatic
    -- check of the whole group asked for meanwhile is scheduled when this one is done (PR.FinishCheck).
    if PR.check and not PR.check.done and (auto or not PR.check.shared) then
        if auto and not only and not PR.autoAfterCheck then PR.autoAfterCheck = GetTime() end
        return
    end

    if not PR.GroupChannel() then
        if not auto then PR.Print("You're not in a group. To see your own details: click the AllSet minimap button.") end
        return
    end

    PR.counter = PR.counter + 1
    local id = shared or (tostring(math.floor((GetTime() * 100) % 1000000)) .. PR.counter)
    local myGUID = PR.GameAPI.UnitGUID("player")
    local check = { id = id, roster = PR.Roster(), pending = {}, done = false,
                    channel = PR.GroupChannel(), auto = auto, at = GetTime(), shared = shared ~= nil }
    local asked = {}
    for _, m in ipairs(check.roster) do
        if not only or only[m.guid] then
            PR.Put(m.guid, "check.at", check.at, "local")
            -- check.answer: "you" | "offline" (not asked) | "waiting" | "answered" | "noanswer", for the sync report
            if m.guid == myGUID then PR.Put(m.guid, "check.answer", "you", "local")
            elseif PR.IsOnline(m.unit) then
                check.pending[m.guid] = true; asked[#asked + 1] = m.guid
                PR.Put(m.guid, "check.answer", "waiting", "local")
            else PR.Put(m.guid, "check.answer", "offline", "local") end
        end
    end
    if shared and early[shared] then                     -- answers that came in before we heard the query
        for guid in pairs(early[shared]) do
            if check.pending[guid] then check.pending[guid] = nil; PR.Put(guid, "check.answer", "answered", "network") end
        end
    end
    early = {}
    if only and #asked == 0 then return end
    if myGUID then
        PR.Put(myGUID, "allset.state", "yes", "local")
        PR.Put(myGUID, "allset.version", PR.VERSION, "local")
        if not PR.Get(myGUID, "check.badgeSince") then PR.Put(myGUID, "check.badgeSince", GetTime(), "local") end
    end
    PR.check = check
    PR.SetChecked()
    PR.RefreshFrequentRows()
    PR.StoreOwnRows()
    PR.ForgetAsks()
    PR.lastAuto = GetTime()
    PR.ShowBadges()

    if not only then lastFullQuery = GetTime() end
    if not shared then PR.SendQuery(id, only and asked) end
    if next(check.pending) then
        Changed()
        C_Timer.After(WAIT, function() PR.FinishCheck(id) end)
    else
        PR.FinishCheck(id)                                    -- everyone else is offline: nobody to wait for
    end
end

function PR.FinishCheck(id)
    local check = PR.check
    if not check or check.id ~= id or check.done then return end
    check.done = true
    local now = GetTime()
    -- The game refused a message for lockdown during the wait (restricted content): the silence says nothing about who
    -- has AllSet. Nobody becomes No AllSet and no rows are forgotten; those never heard from stay Checking until
    -- an answer after the lockdown (PR.OnSeen). Before 6 Dec 2026 every AllSet showed as Not installed.
    check.blocked = PR.lockdownAt ~= nil and PR.lockdownAt >= check.at
    local inGroup = {}
    for _, m in ipairs(PR.Roster()) do inGroup[m.guid] = true end
    for guid in pairs(check.pending) do
        if check.blocked then
            if inGroup[guid] then PR.Put(guid, "check.answer", "noanswer", "local") end
        elseif inGroup[guid] then                         -- players who left during the wait are forgotten
            if PR.Get(guid, "allset.state") ~= "no" then
                PR.Put(guid, "allset.state", "no", "local")
                PR.Put(guid, "check.badgeSince", now, "local")
            end
            PR.Put(guid, "check.answer", "noanswer", "local")
            PR.ForgetShared(guid)
        end
    end
    for _, m in ipairs(check.roster) do
        PR.RefreshItemNames(m.guid)         -- the levels and qualities Fit's age needs (Wear.lua)
    end
    if not check.shared then PR.QueryAgain(id, 1) end
    Changed()
    if PR.autoAfterCheck then
        local since = PR.autoAfterCheck
        PR.autoAfterCheck = nil
        PR.ScheduleAuto(false, since)
    end
end

-- Players online whose answer hasn't arrived are asked again, ASK_AGAIN seconds apart, ASK_TIMES times: a query or an
-- answer may have been lost, or the player was behind a loading screen. Only they answer.
function PR.QueryAgain(id, n)
    C_Timer.After(ASK_AGAIN, function()
        local check = PR.check
        if not check or check.id ~= id or n > ASK_TIMES then return end
        local guids = {}
        for _, m in ipairs(PR.Roster()) do
            if check.pending[m.guid] and PR.IsOnline(m.unit) then guids[#guids + 1] = m.guid end
        end
        if #guids == 0 then return end
        PR.SendQuery(id, guids)
        PR.QueryAgain(id, n + 1)
    end)
end

---------------------------------------------------------------------------
-- Commands and add-on menu
---------------------------------------------------------------------------
function PR.Slash(msg)
    local cmd = ((msg or ""):match("^%s*(%S*)") or ""):lower()
    if cmd == "" then
        PR.StartCheck(false)
    elseif cmd == "changelog" then
        PR.ShowChangelog()
    elseif cmd == "dungeons" then
        PR.ToggleWindowTab("dungeons")
    elseif cmd == "errors" then
        PR.PrintErrors()
    elseif cmd == "help" then
        PR.PrintHelp()
    else
        PR.Print(('No command "%s". The commands: /allset help'):format(((msg or ""):match("^%s*(%S*)"))))
    end
end

SLASH_ALLSET1 = "/allset"
SlashCmdList.ALLSET = function(msg) PR.Slash(msg) end

function AllSet_OnAddonCompartmentClick(_, mouseButton) PR.AddonMenuClick(mouseButton) end
function AllSet_OnAddonCompartmentEnter(_, button) PR.ShowTooltip(button, "ANCHOR_LEFT") end
function AllSet_OnAddonCompartmentLeave() PR.HideTips() end

---------------------------------------------------------------------------
-- Roster and connection changes
---------------------------------------------------------------------------
local known = {}            -- [guid] = online (true/false) at the last look

-- Every AllSet in a group checks it on its own when a player joins or comes online, so that every player's panels are up to
-- date without typing /allset. The leader's goes first; the others wait a little longer and, when they hear a query
-- meanwhile, take part in that check instead of sending their own (PR.OnQueryHeard).
-- own: after this client's login or reload. since: when the check was first asked for (held back by a fight, a
-- lockdown or a check running): a full query heard since then covers it
-- The AllSet that goes first, the same on every client without a message: the leader, unless the leader is offline or
-- known to have no AllSet; then the online AllSet with the lowest GUID (this client counts as one)
function PR.FirstChecker()
    local first
    for _, m in ipairs(PR.Roster()) do
        local state = m.guid == PR.myGUID and "yes" or PR.Get(m.guid, "allset.state")
        local leads = PR.GameAPI.UnitIsGroupLeader and PR.GameAPI.UnitIsGroupLeader(m.unit)
        if not PR.Secret(leads) and leads and state ~= "no" and PR.IsOnline(m.unit) then return m.guid end
        if state == "yes" and PR.IsOnline(m.unit) and (not first or m.guid < first) then first = m.guid end
    end
    return first
end

function PR.ScheduleAuto(own, since)
    if not PR.GroupChannel() or PR.autoPending then return end
    PR.autoPending = true
    since = since or GetTime()
    local wait = math.max(0, AUTO_GAP - (GetTime() - (PR.lastAuto or -AUTO_GAP)))
    local first = PR.myGUID and PR.FirstChecker() == PR.myGUID
    local extra = first and AUTO_LEAD or ((own and AUTO_OWN or AUTO_OTHERS) + math.random() * AUTO_SPREAD)
    C_Timer.After(wait + extra, function()
        PR.autoPending = false
        if lastFullQuery >= since then return end         -- another player's check, shared, covered it
        PR.StartCheck(true)
    end)
end

-- An automatic check held back by combat or lockdown: scheduled as any other, once the fight or the lockdown is over
function PR.AutoAfterLockdown()
    if PR.autoAfter ~= "lockdown" then return end
    if PR.lockdownAt and GetTime() - PR.lockdownAt < LOCKDOWN_HOLD then     -- refused again meanwhile: wait on
        C_Timer.After(PR.lockdownAt + LOCKDOWN_HOLD - GetTime() + 0.1, PR.AutoAfterLockdown)
        return
    end
    PR.autoAfter = nil
    PR.ScheduleAuto(false, PR.autoSince)
end

-- Another player's query to the whole group: this client takes part in that check, unless it is in one already
-- (the player who asks has AllSet: they count as answered)
local heardInCombat          -- { id =, at = }: the last query to the whole group heard during a fight
function PR.OnQueryHeard(checkId, guid)
    early[checkId] = early[checkId] or {}
    early[checkId][guid] = true
    -- In a fight this client can't take part yet: it does after the fight (PR.AfterCombat), with the answers heard
    -- meanwhile, instead of a query of its own
    if InCombatLockdown and InCombatLockdown() then heardInCombat = { id = checkId, at = GetTime() }; return end
    lastFullQuery = GetTime()
    if PR.check and not PR.check.done then return end
    PR.StartCheck(true, nil, checkId)
end

-- The fight is over: an automatic check held back by it takes part in a query heard during the fight, when one came
-- after it was held back, or is scheduled as any other (the first checker first, the others take part in its check)
function PR.AfterCombat()
    local heard = heardInCombat
    heardInCombat = nil
    if PR.autoAfter ~= "combat" then return end
    PR.autoAfter = nil
    if heard and heard.at >= PR.autoSince and not (PR.check and not PR.check.done) then
        PR.StartCheck(true, nil, heard.id)
    else
        PR.ScheduleAuto(false, PR.autoSince)
    end
end

-- After a login or reload the game can report the group only after PLAYER_ENTERING_WORLD (Holger, 5 Dec 2026): the
-- first roster with other players within LOGIN_ROSTER seconds of it is this client's own arrival, not everyone joining
-- at once, and the check is this client's own (3 to 6 s), not one for a join (12 to 15 s)
local LOGIN_ROSTER = 10
local sawGroup = false      -- the last roster scan saw other players
function PR.RosterChanged()
    local fresh, now = {}, GetTime()
    local recheck = false
    local roster, complete = PR.Roster()
    local others = false
    for _, m in ipairs(roster) do if m.guid ~= PR.myGUID then others = true end end
    local arrival = others and not sawGroup and PR.enteredAt and now - PR.enteredAt < LOGIN_ROSTER
    for _, m in ipairs(roster) do
        local online = PR.IsOnline(m.unit)
        fresh[m.guid] = online
        local was = known[m.guid]
        PR.RefreshGameRows(m.guid, m.unit)
        if was == nil then
            if online and PR.Reached("loaded") and not arrival then recheck = true end
        elseif was and not online then
            PR.Put(m.guid, "check.badgeSince", now, "local")
        elseif not was and online then
            recheck = true
        end
    end
    if not complete then
        -- The game hides some members' GUIDs (an encounter): nobody can be told apart as gone, so nobody is forgotten
        for guid, online in pairs(known) do if fresh[guid] == nil then fresh[guid] = online end end
    end
    known = fresh
    PR.RefreshFrameOrder()
    PR.KeepPlayers(fresh)                                -- the cache forgets players who left the group
    PR.ForgetAsksOf(fresh)
    PR.ForgetIncoming(fresh)
    PR.ForgetWatchers(fresh)      -- watchers who left or went offline
    sawGroup = others
    if arrival and PR.Reached("loaded") then PR.ScheduleAuto(true)
    elseif recheck then PR.ScheduleAuto() end
    Changed()
end

---------------------------------------------------------------------------
-- An AllSet that goes silent: online, but nothing heard from it for SILENT seconds (every AllSet sends a hello every
-- HEARTBEAT seconds). A client that shows something asks those players again, in a check of their own; no answer makes
-- them No AllSet, like any check. Not while messages are blocked here (restricted content): then nobody hears anybody.
---------------------------------------------------------------------------
function PR.WatchSilence()
    if not ((PR.typed or Leader()) and PR.GroupChannel()) then return end
    local now = GetTime()
    if PR.lockdownAt and now - PR.lockdownAt < SILENT then return end
    if PR.inCombat or (PR.check and not PR.check.done) then return end
    -- Silence counts only from when this client was last awake: after a sleeping computer or a long freeze its clock
    -- jumps, and the others' hellos haven't had a chance to arrive yet
    local since = PR.awakeSince or 0
    local silent
    for _, m in ipairs(PR.Roster()) do
        local guid = m.guid
        if guid ~= PR.myGUID and PR.Get(guid, "allset.state") == "yes" and PR.IsOnline(m.unit)
           and now - math.max(since, PR.Get(guid, "allset.heardAt") or PR.Get(guid, "check.at") or now) >= SILENT then
            silent = silent or {}
            silent[guid] = true
        end
    end
    if silent then PR.StartCheck(true, silent) end
end

-- A message from a player whose AllSet a check took for No AllSet (every answer of theirs lost, 6 Dec 2026: a lossy
-- network in a raid of 40): ask them again, in a check of their own, as for one that went silent
function PR.HeardFromNoAllSet(guid)
    if not ((PR.typed or Leader()) and PR.GroupChannel()) then return end
    if PR.inCombat or (PR.check and not PR.check.done) then return end
    -- not while the check still asks again for the players who didn't answer (PR.QueryAgain)
    if PR.check and GetTime() - PR.check.at < WAIT + ASK_AGAIN * (ASK_TIMES + 1) then return end
    PR.StartCheck(true, { [guid] = true })
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local helloAt = -100
local function Hello()
    -- At most one hello every 10 s; one asked for sooner goes out when the 10 s are over (a loading screen right
    -- after joining a group: the group's messages during it were missed, and the hello is how they find out)
    if GetTime() - helloAt < 10 then
        PR.Later("hello", helloAt + 10 - GetTime(), Hello)
        return
    end
    helloAt = GetTime()
    Enter("announced")
    local talents = PR.RefreshOwnRows("unspentTalentPoints")                  -- talents may load after AllSet
    if PR.RefreshOwnRows("talents") then talents = true end
    if PR.RefreshFrequentRows() or talents then PR.StoreOwnRows() end
    PR.SendHello()
end

-- Roster events come in bursts (a raid forming fires dozens in one frame): look at the roster once per frame
function PR.QueueRosterScan() PR.Later("rosterScan", 0, PR.RosterChanged) end

local f = CreateFrame("Frame")
PR.frame = f
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "GROUP_JOINED", "CHAT_MSG_ADDON",
                     "GROUP_ROSTER_UPDATE", "UNIT_CONNECTION", "PLAYER_FLAGS_CHANGED", "UNIT_FLAGS",
                     "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ROLES_ASSIGNED" }) do
    f:RegisterEvent(e)
end
-- The Sort By setting of the party frames changes with the layout: registered only where the client has the event
pcall(f.RegisterEvent, f, "EDIT_MODE_LAYOUTS_UPDATED")
-- The talent system's events: registered only where the client has them (the game errors on unknown events)
local TALENT_EVENTS = { PLAYER_LEVEL_UP = true, TRAIT_CONFIG_UPDATED = true, TRAIT_TREE_CURRENCY_INFO_UPDATED = true }
for e in pairs(TALENT_EVENTS) do pcall(f.RegisterEvent, f, e) end
-- An add-on loaded after login (load on demand): this player's add-on row may have changed
local function RefreshOwnRows()
    if PR.RefreshOwnRows() then
        PR.StoreOwnRows()
        PR.SendFingerprints()
        Changed()
    end
end

-- A level-up or a talent change: read the unspent talent points and the talent trees again, 1 s later, so that
-- spending five points one after the other sends one F message, not five
local function RefreshTalents()
    local points = PR.RefreshOwnRows("unspentTalentPoints")
    local talents = PR.RefreshOwnRows("talents")
    if PR.RefreshOwnRows("fight") or talents or points then       -- the fight row names the tree with the most points
        PR.StoreOwnRows()
        PR.SendFingerprints()
        Changed()
    end
end

-- Bags and food change with every loot, equipment with every gear change: read the frequent rows again 1 s after a
-- change, so that this player's own column and figure show it at once, and send an F message at most every 30 s (a check
-- reads them fresh anyway): a change within 30 s of the last F message goes out when the 30 s are over, with the rows as
-- they are then (Holger, 4 Dec 2026: a gear swap right after a loot took up to 30 s to show in your own column, because
-- the read waited for the send). A quick item's change (durability in 5% steps, a spell learned, a weapon skill:
-- Items.lua) goes out at most 2 s after the last F message, and so does every change while a group member's details
-- panel shows this player (the watch, Watch.lua; Holger, 6 Dec 2026: "they want to see changes instantly"). Nothing is
-- sent before this player's hello. Reagents change with every shot and cast, a new spell can bring one into use
-- (SPELLS_CHANGED) and new ammo goes into the ammo slot (PLAYER_EQUIPMENT_CHANGED); durability changes with
-- UPDATE_INVENTORY_DURABILITY; the quest log with an accepted, abandoned or finished quest (QUEST_LOG_UPDATE also comes
-- with every objective done) and a turn-in (QUEST_TURNED_IN, below: kept first, Quests.lua).
local FREQUENT_EVENTS = { BAG_UPDATE_DELAYED = true, BAG_CONTAINER_UPDATE = true, UPDATE_INVENTORY_DURABILITY = true,
                          PLAYER_EQUIPMENT_CHANGED = true, SPELLS_CHANGED = true, QUEST_LOG_UPDATE = true,
                          QUEST_ACCEPTED = true, QUEST_REMOVED = true }
for e in pairs(FREQUENT_EVENTS) do pcall(f.RegisterEvent, f, e) end
local FREQUENT_EVERY, QUICK_EVERY = 30, 2
local frequentSentAt = -100
-- An item the game hasn't fully loaded (PR.FoodPending) is read again every PENDING_EVERY seconds, at most PENDING_TRIES
-- times in a row, even when no event comes: the "Use:" text of an item can arrive with no ITEM_DATA_LOAD_RESULT of its
-- own (Holger, 4 Dec 2026: a German druid's Lesser Mana Potions stayed uncounted)
local PENDING_EVERY, PENDING_TRIES = 5, 14
local pendingTries = 0
local QueueFrequent
local function SendFrequent()
    if not PR.ChangedSinceAnnounced() then return end     -- nothing to say: the limit doesn't start again
    frequentSentAt = GetTime()
    PR.SendFingerprints()
end
-- Announce the rows that changed: within QUICK_EVERY of the last F message when quick (a quick item changed, or this
-- player is watched), else within FREQUENT_EVERY. The F message is built as it leaves, with every row changed by then.
function PR.SendChangesSoon(quick)
    if not PR.Reached("announced") then return end
    local wait = frequentSentAt + (quick and QUICK_EVERY or FREQUENT_EVERY) - GetTime()
    if wait <= 0 then SendFrequent() else PR.Later(quick and "quickSend" or "frequentSend", wait, SendFrequent) end
end
-- An item in the bags not loaded yet, or a row held while the game hides its values
local function Pending() return PR.FoodPending() or PR.OwnRowsHeld() end
local function FoodStillPending() if Pending() then QueueFrequent() end end
local ownRowsQuick = {}         -- [row name] = true: announce at once (a level up), whichever read sees it first
local function RefreshFrequent()
    local changed, quick = PR.RefreshFrequentRows()
    if changed then
        PR.StoreOwnRows()
        PR.SendChangesSoon(quick or PR.Watched() or next(ownRowsQuick) ~= nil)
        Changed()
    end
    if not Pending() then
        pendingTries = 0
    elseif pendingTries < PENDING_TRIES and PR.Later("foodPending", PENDING_EVERY, FoodStillPending) then
        pendingTries = pendingTries + 1
    end
end

function QueueFrequent()
    if PR.Reached("loggedIn") then PR.Later("frequentRows", 1, RefreshFrequent) end
end
QuestListArrived = QueueFrequent
-- An item in the bags the game hadn't loaded yet (its food and drink kind is unknown until then)
pcall(f.RegisterEvent, f, "ITEM_DATA_LOAD_RESULT")
-- A hunter's pet comes out, goes away or levels up: what it eats and likes changes (UNIT_PET for "player", UNIT_LEVEL
-- for "pet"; both fire for every unit in the group)
local PET_EVENTS = { UNIT_PET = "player", UNIT_LEVEL = "pet" }
for e in pairs(PET_EVENTS) do pcall(f.RegisterEvent, f, e) end

-- A weapon's poison goes on or runs out (UNIT_INVENTORY_CHANGED; it fires for every unit in the group), for a Rogue
pcall(f.RegisterEvent, f, "UNIT_INVENTORY_CHANGED")

-- A trainer window opened (Holger, 4 Dec 2026): when it is this player's class trainer, AllSet keeps the level and the
-- trainer's list (Items.lua), and the group hears the new trainer row right away. A frame later: the list is filled
-- after the event (and PR.TRAINER_READ_DELAY later when AllSet had to turn a filter on, Trainer.lua).
pcall(f.RegisterEvent, f, "TRAINER_SHOW")
-- A quest turned in: kept with when (Quests.lua), then the quest rows read again like any frequent row. A quest's title
-- the game hadn't loaded (QUEST_DATA_LOAD_RESULT), or a spell's (SPELL_DATA_LOAD_RESULT): the open panel and tooltip
-- name it now (Game.lua).
pcall(f.RegisterEvent, f, "QUEST_TURNED_IN")
pcall(f.RegisterEvent, f, "QUEST_DATA_LOAD_RESULT")
pcall(f.RegisterEvent, f, "SPELL_DATA_LOAD_RESULT")
-- A mouse button pressed anywhere: the window of AllSet's under the pointer comes to the front (Mouse.lua; Holger,
-- 9 Dec 2026: both panels open over each other)
pcall(f.RegisterEvent, f, "GLOBAL_MOUSE_DOWN")
-- Experience, the Hearthstone and mail (Holger, 9 Dec 2026, refine/more-player-state): each read again on its own
-- events only, 1 s after the last (a fight's kills one after the other read once). Experience is frequent (announced
-- at most every 30 s, Items.lua) but a level up goes out at once; the Hearthstone and mail are quick. A mailbox visit
-- keeps the inbox's count first (Mail.lua).
local OWN_ROW_EVENTS = { PLAYER_XP_UPDATE = "experience", UPDATE_EXHAUSTION = "experience",
                         HEARTHSTONE_BOUND = "hearthstone", BAG_UPDATE_COOLDOWN = "hearthstone",
                         UPDATE_PENDING_MAIL = "mail", MAIL_INBOX_UPDATE = "mail" }
for e in pairs(OWN_ROW_EVENTS) do pcall(f.RegisterEvent, f, e) end
local function RefreshOwnRow(name)
    local quick = ownRowsQuick[name] or PR.ITEM_BY_NAME[name].quick
    ownRowsQuick[name] = nil
    if PR.RefreshOwnRows(name) then
        PR.StoreOwnRows()
        PR.SendChangesSoon(quick or PR.Watched())
        Changed()
    end
end
local function OwnRowSoon(name, quick)
    if quick then ownRowsQuick[name] = true end
    if PR.Reached("loggedIn") then PR.Later(name .. "Row", 1, function() RefreshOwnRow(name) end) end
end

local function TrainerSaved(saved)
    if not saved then return end
    local list = PR.RefreshOwnRows("spells")
    if PR.RefreshOwnRows("trainer") or list then
        PR.StoreOwnRows()
        if PR.Reached("announced") then PR.SendFingerprints() end
        Changed()
    end
end

local function OnEvent(_, event, a1, a2, a3, a4)
    if event == "GLOBAL_MOUSE_DOWN" then
        PR.WindowPressed()
    elseif event == "TRAINER_SHOW" then
        PR.Later("trainer", 0, function() PR.SaveClassTrainer(TrainerSaved) end)
    elseif FREQUENT_EVENTS[event] then
        QueueFrequent()
    elseif OWN_ROW_EVENTS[event] then
        if event == "MAIL_INBOX_UPDATE" then PR.MailboxSeen() end
        OwnRowSoon(OWN_ROW_EVENTS[event])
    elseif event == "QUEST_TURNED_IN" then
        PR.QuestTurnedIn(a1)
        QueueFrequent()
    elseif event == "QUEST_DATA_LOAD_RESULT" or event == "SPELL_DATA_LOAD_RESULT" then
        Changed()
    elseif PET_EVENTS[event] then
        if a1 == PET_EVENTS[event] and select(2, PR.GameAPI.UnitClass("player")) == "HUNTER" then QueueFrequent() end
    elseif event == "UNIT_INVENTORY_CHANGED" then
        if a1 == "player" and select(2, PR.GameAPI.UnitClass("player")) == "ROGUE" then QueueFrequent() end
    elseif event == "ITEM_DATA_LOAD_RESULT" then
        if Pending() then QueueFrequent() end
    elseif TALENT_EVENTS[event] then
        if event == "PLAYER_LEVEL_UP" then
            QueueFrequent()                                      -- which food and drink fit the level
            OwnRowSoon("experience", true)                       -- a level up goes out at once
        end
        if PR.Reached("loggedIn") then PR.Later("talentRows", 1, RefreshTalents) end
    elseif event == "ADDON_LOADED" and a1 ~= ADDON then
        if PR.Reached("loggedIn") then PR.Later("addonRows", 2, RefreshOwnRows) end
    elseif event == "ADDON_LOADED" then
        PR.LoadSettings()
        PR.SetMe(PR.GameAPI.UnitGUID("player"))
        C_ChatInfo.RegisterAddonMessagePrefix(PR.PREFIX)
        PR.inCombat = InCombatLockdown and InCombatLockdown() or false
        PR.RosterChanged()
        Enter("loaded")
    elseif event == "PLAYER_LOGIN" then
        PR.SetMe(PR.GameAPI.UnitGUID("player"))
        Enter("loggedIn")
        -- The heartbeat: a hello every HEARTBEAT seconds while in a group, so that a lost hello or F message is made good
        -- within a minute and the group can tell this AllSet is still there; and a look for AllSets that went silent
        local lastBeat = GetTime()
        local function Beat()
            C_Timer.After(HEARTBEAT, Beat)
            if GetTime() - lastBeat > HEARTBEAT * 1.5 then PR.awakeSince = GetTime() end   -- the clock jumped
            lastBeat = GetTime()
            if PR.GroupChannel() then Hello() end
            PR.WatchSilence()
        end
        C_Timer.After(HEARTBEAT, Beat)
        PR.ScanFrames()
    elseif event == "PLAYER_ENTERING_WORLD" or event == "GROUP_JOINED" then
        C_Timer.After(3, Hello)
        -- Logged in or reloaded in a group: the check comes by itself (a loading screen between zones isn't one)
        if event == "PLAYER_ENTERING_WORLD" and (a1 or a2) and PR.Reached("loaded") then
            PR.enteredAt = GetTime()
            PR.ScheduleAuto(true)                                -- no group yet: the first roster with one does it
        end
    elseif event == "CHAT_MSG_ADDON" and a1 == PR.PREFIX then
        PR.OnAddonMessage(a2, a3, a4)
    elseif event == "GROUP_ROSTER_UPDATE" or event == "UNIT_CONNECTION" or event == "PLAYER_ROLES_ASSIGNED"
        or event == "EDIT_MODE_LAYOUTS_UPDATED" then
        PR.QueueRosterScan()
    elseif event == "PLAYER_FLAGS_CHANGED" or event == "UNIT_FLAGS" then
        -- fires for every unit (target, nameplates) many times a second in a fight: a group member's change only,
        -- drawn once a frame
        if PR.RefreshGameStatus(a1) then Changed() end
    elseif event == "PLAYER_REGEN_DISABLED" then
        PR.inCombat = true
        Changed()
    elseif event == "PLAYER_REGEN_ENABLED" then
        PR.inCombat = false
        Changed()
        if PR.OwnRowsHeld() then QueueFrequent() end           -- a row the game hid in combat: read it again now
        PR.AfterCombat()
    end
end
f:SetScript("OnEvent", OnEvent)
-- An event raised to AllSet as the game would raise it (the interface's Game group: what a stand-in for the game
-- seam, Util.lua, says happened; Holger, 9 Dec 2026): the same handler, nothing else
function PR.GameEvent(event, ...) OnEvent(f, event, ...) end

---------------------------------------------------------------------------
-- What follows from what a lower layer says (PR.Call, Util.lua; layers review F2): an answer, a query or a message
-- heard (Comm.lua), a row announced or arrived (RowSync.lua), a watch begun (Watch.lua), a rule changed (Rules.lua),
-- a window about to draw your own bags (BagWindow.lua)
---------------------------------------------------------------------------
PR.Handle("OnSeen", PR.OnSeen)
PR.Handle("OnQueryHeard", PR.OnQueryHeard)
PR.Handle("HeardFromNoAllSet", PR.HeardFromNoAllSet)
PR.Handle("QueueRosterScan", PR.QueueRosterScan)
PR.Handle("OnRowArrived", PR.OnRowArrived)
PR.Handle("PlaceWindowTabs", function() PR.PlaceWindowTabs() end)
PR.Handle("SendChangesSoon", PR.SendChangesSoon)
PR.Handle("Changed", PR.Changed)
PR.Handle("PerfLive", function() return PR.PerfLive() end)
PR.Handle("RulesChanged", PR.RulesChanged)
PR.Handle("RefreshSelf", PR.RefreshSelf)
