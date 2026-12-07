-- Layer: wiring
-- AllSet: who has AllSet, the roster, what the game shows about each player, the check, chat lines and commands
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
local LINE_MAX = 255        -- longest line the game sends to group chat
local CHAT_TAG = "AllSet: "
local GET_IT = "Get it on CurseForge: search AllSet, game version WoW Forever."

PR.focus = {}               -- players who joined or came online since the last check: [guid] = true
PR.typed = false            -- this player typed /allset (or chose AllSet in the add-on menu) this session: chat lines
local lastFullQuery = -1e9  -- when the last check of the whole group started, ours or another player's
local early = {}            -- [checkId] = { [guid] = true }: answers heard before their query (a shared check)

local function Leader() return UnitIsGroupLeader and UnitIsGroupLeader("player") or false end
PR.IsLeader = Leader

function PR.Print(msg) DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00AllSet|r: " .. tostring(msg)) end

-- Forever (like Midnight) can hand add-ons "secret" values in restricted content; treat them as unknown.
function PR.Secret(v) return issecretvalue ~= nil and issecretvalue(v) or false end
local Secret = PR.Secret

-- A whole number 0 or more in base 36, lower case: 1295 is "zz" (the talents, pawn and weaponSkills rows)
function PR.ToBase36(n)
    local out = ""
    repeat
        local d = n % 36
        out = ("0123456789abcdefghijklmnopqrstuvwxyz"):sub(d + 1, d + 1) .. out
        n = math.floor(n / 36)
    until n == 0
    return out
end

-- Your own rows read fresh and stored, the game's view of you read, nothing sent: what your own details panel, bag
-- window and details panel show is never older than the moment they draw. nil when the game doesn't know you yet.
function PR.RefreshSelf()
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

function PR.IsOnline(unit)
    local c = UnitIsConnected(unit)
    if Secret(c) then return true end
    return c and true or false
end

-- The unit ids of the group, built once: { "raid1" ... "raid40" } or { "player", "party1" ... "party4" }
local RAID_UNITS, PARTY_UNITS = {}, { "player" }
for i = 1, 40 do RAID_UNITS[i] = "raid" .. i end
for i = 1, 4 do PARTY_UNITS[i + 1] = "party" .. i end
local function GroupUnits()
    if IsInRaid and IsInRaid() then return RAID_UNITS, math.min(40, GetNumGroupMembers() or 0) end
    return PARTY_UNITS, math.min(5, 1 + (GetNumSubgroupMembers and GetNumSubgroupMembers() or 0))
end

local function Member(unit, guid)
    local _, class = UnitClass(unit)
    return { unit = unit, guid = guid, name = PR.FullName(unit), class = class }
end

-- Group members in group order: { unit, guid, name, class }. Second value: false when the game kept a member's GUID
-- secret (an encounter), so that someone is missing from the list who is still in the group.
function PR.Roster()
    local units, n = GroupUnits()
    local roster, complete = {}, true
    for i = 1, n do
        local unit = units[i]
        if UnitExists(unit) then
            local guid = UnitGUID(unit)
            if guid and not Secret(guid) then roster[#roster + 1] = Member(unit, guid) else complete = false end
        end
    end
    return roster, complete
end

-- The name for whispers, "Name" or "Name-Realm"; nil while the game keeps it secret
function PR.FullName(unit)
    local name, realm = UnitName(unit)
    if not name or Secret(name) then return nil end
    if realm and realm ~= "" and not Secret(realm) then return name .. "-" .. realm end
    return name
end

-- The name as the game's own unit frames show it (GetUnitName with the realm, as raid frames use it): "Thorlas
-- Verringtan". PR.FullName is the name for whispers, built from UnitName's two values; on Forever the second one is the
-- last name, not a realm, so it is "Thorlas-Verringtan", and a whisper to that arrives (the self test's probes, 6 Dec 2026).
function PR.DisplayName(unit)
    local name = GetUnitName and GetUnitName(unit, true)
    if name and not Secret(name) and name ~= "" then return name end
    return PR.FullName(unit)                  -- nil while secret
end

-- Called twice a second while the panel is open: finds the one unit without building the whole roster
-- Whether a message's sender (CHAT_MSG_ADDON gives "Name-Realm", or "Name") is this unit
local function NameIs(name, sender)
    return name ~= nil and (sender == name or sender:sub(1, #name + 1) == name .. "-")
end
local function SenderIs(unit, sender)
    return NameIs(PR.FullName(unit), sender) or NameIs(PR.DisplayName(unit), sender)
end

-- The group member who sent a message: by the last 8 characters of their GUID, and by the sender's name too when two
-- members share those (players from two realms). nil for someone not in the group. Names are compared only then, so
-- an ordinary message makes no garbage.
local function EndsWith(g, id) return #g >= 8 and g:find(id, #g - 7, true) == #g - 7 end

function PR.SenderGUID(id, sender)
    if not id then return end
    local units, n = GroupUnits()
    local found, count = nil, 0
    for i = 1, n do
        local g = UnitGUID(units[i])
        if g and not Secret(g) and EndsWith(g, id) then found, count = found or g, count + 1 end
    end
    if count <= 1 or not sender then return count == 1 and found or nil end
    for i = 1, n do
        local g = UnitGUID(units[i])
        if g and not Secret(g) and EndsWith(g, id) and SenderIs(units[i], sender) then return g end
    end
end

function PR.UnitForGUID(guid)
    local units, n = GroupUnits()
    for i = 1, n do
        local unit = units[i]
        local g = UnitGUID(unit)
        if g == guid and not Secret(g) then return unit, Member(unit, guid) end
    end
end

---------------------------------------------------------------------------
-- State of one player, from the cache: what was reported, with no judgement.
-- "installed" (has AllSet) | "missing" (no AllSet) | "offline" | "checking" (no answer yet)
---------------------------------------------------------------------------
function PR.State(guid)
    if PR.Get(guid, "game.status") == "offline" then return "offline" end
    local allset = PR.Get(guid, "allset.state")
    local check = PR.check
    local waiting = check and not check.done
    if allset == "yes" then return "installed" end
    if waiting and check.pending[guid] then return "checking" end
    if allset == "no" then return "missing" end
    return "checking"        -- not asked yet, e.g. just joined; the automatic check is on its way
end

-- How long an offline player has been offline, in words (the badge tooltip, the details panel): "Offline for 28 min",
-- "Offline for 1 h 5 min", "Offline for less than 1 min"; just "Offline" when this client didn't see them go offline
-- (offline since before it joined or loaded), so how long is unknown. Also the whole minutes, for a window's stamp
-- (false without them). nil for a player who isn't offline.
function PR.OfflineText(guid)
    if PR.Get(guid, "game.status") ~= "offline" then return nil end
    local updatedAt, enteredAt = PR.UpdatedAt(guid, "game.status")
    if not (updatedAt and enteredAt and updatedAt > enteredAt) then return "Offline", false end
    local m = math.floor(math.max(0, GetTime() - updatedAt) / 60)
    if m < 1 then return "Offline for less than 1 min", m end
    if m < 60 then return "Offline for " .. m .. " min", m end
    return ("Offline for %d h %d min"):format(math.floor(m / 60), m % 60), m
end

-- What badges and chat lines show: the state, with rule violations on top of it, calculated on
-- every call. "notready" is a player who has AllSet and breaks a rule (required add-ons, unspent talent points,
-- durability, no class reagent).
function PR.Look(guid)
    local state = PR.State(guid)
    if state == "installed" then
        -- a row a rule reads still on its way, none held: checking (PR.RuleRowPending)
        if PR.RuleRowPending(guid) then return "checking" end
        if PR.NotReady(guid) then return "notready" end
    end
    return state
end

local PlayerLine           -- below: one player's line in chat

-- Where this client is in its session, in order: "loaded" (ADDON_LOADED, the first roster scan done), "loggedIn"
-- (PLAYER_LOGIN: own rows may be read), "announced" (the first hello went out: F messages may follow it)
local PHASES = { loaded = 1, loggedIn = 2, announced = 3 }
PR.phase = nil
function PR.Reached(phase) return (PHASES[PR.phase] or 0) >= PHASES[phase] end
local function Enter(phase) if not PR.Reached(phase) then PR.phase = phase end end

-- Work that waits: fn runs once, delay seconds from now, however often it is asked for meanwhile under the same key
-- (a burst of events in one frame, five talent points spent one after the other). Returns true when this call
-- scheduled it, false when it was waiting already. PR.timers: [key] = when it runs, for the tests.
PR.timers = {}
function PR.Later(key, delay, fn)
    if PR.timers[key] then return false end
    PR.timers[key] = GetTime() + delay
    C_Timer.After(delay, function()
        PR.timers[key] = nil
        fn()
    end)
    return true
end

-- Badges and the panels are redrawn at most once a frame, however many answers or events arrive in it
local function Redraw()
    if PR.RefreshDetailsPanel then PR.RefreshDetailsPanel() end
end
local function Changed()
    if PR.QueueBadgeUpdate then PR.QueueBadgeUpdate() end
    if PR.RefreshDetailsPanel then PR.Later("redraw", 0, Redraw) end
end
PR.Changed = Changed

-- A rule's setting changed (the required list, a rule switched on or off, the durability minimum): the last check's
-- result is judged again on the rows this client holds, for the next [Post to group]; nothing is sent
function PR.RulesChanged()
    local check = PR.check
    if check and check.done then PR.last = PR.Summary(check.roster) end
    Changed()
end

-- Something told us this player has AllSet: an answer, a query of their own, or their hello.
-- Returns true for a late answer that turns a player shown without AllSet into one with it, after the result was printed.
function PR.OnSeen(guid, version, checkId, isHello)
    -- A player the cache doesn't hold: one who just joined (the roster event may come after their hello) or one who
    -- just left (a late message). The next roster scan keeps the one and forgets the other.
    if not PR.HasPlayer(guid) then PR.QueueRosterScan() end
    local before = PR.Get(guid, "allset.state")
    PR.Put(guid, "allset.state", "yes", "network")
    if version and version ~= "" then PR.Put(guid, "allset.version", version, "network") end
    if before ~= "yes" then PR.Put(guid, "check.badgeSince", GetTime(), "local") end
    local check = PR.check
    local late = false
    if check and check.pending[guid] then
        check.pending[guid] = nil
        PR.Put(guid, "check.answer", "answered", "network")
        -- A late answer: the game held it back (throttle, restricted content, a slow or lossy connection). It corrects
        -- the result, and a check whose line said "Not installed" gets a line about this player.
        if check.done and checkId == check.id then
            PR.last = PR.Summary(check.roster)
            late = (before == "no" or (check.blocked and before ~= "yes")) and not check.auto
        end
    end
    if checkId and checkId ~= "" and not (check and check.id == checkId) then
        early[checkId] = early[checkId] or {}
        early[checkId][guid] = true
    end
    if isHello and before == "no" and PR.typed then
        local name = PR.Get(guid, "game.displayName")
        if name then PR.Print(name .. " now has AllSet.") end
    end
    Changed()
    return late
end

-- A late answer from a player the printed result named as not installed: one line, once their rows are judged
function PR.OnLateAnswer(guid)
    if PR.Look(guid) == "checking" then PR.Put(guid, "check.watch", "no", "local") else PlayerLine(guid, #PR.Required() > 0) end
end

-- What one player breaks, for chat: { problems = add-on problems or nil, points = unspent talent points or nil,
-- durability = the durability violation or nil,
-- reagent = the reagent they carry none of or nil }, or nil when they break nothing
function PR.NotReadyInfo(guid)
    local a = PR.Violation(guid, "required-addons")
    local t = PR.Violation(guid, "unspent-talent-points")
    local d = PR.Violation(guid, "durability")
    local r = PR.Violation(guid, "reagents")
    if not (a or t or d or r) then return nil end
    return { problems = a and a.problems, points = t and t.points, durability = d, reagent = r and r.label }
end

-- "Condition 25% (min. 30%)": the whole character's, as the details panel shows it (Holger, 5 Dec 2026; "Chest at 18%
-- durability" or "Hands, Feet broken" until then)
function PR.DurabilityText(v)
    return ("Condition %d%% (min. %d%%)"):format(v.condition, v.min)
end

-- "2 unspent talent points", "1 unspent talent point"
function PR.TalentPointsText(n)
    return n .. (n == 1 and " unspent talent point" or " unspent talent points")
end

-- What a chat line tells a player to do about an add-on, by its letter (PR.ADDON_STATES)
local ADDON_TELL = {
    O = "turn on %s in the AddOns menu",
    M = "install %s",
    V = "update %s",
    D = "install the add-ons %s needs",
    B = "turn on the add-ons %s needs in the AddOns menu",
    E = "reinstall %s",
}
local TELL_UNKNOWN = "reinstall %s"         -- a letter from a newer AllSet

-- "BugSack: Disabled, Details: Missing"
local function ProblemText(probs)
    local parts = {}
    for _, x in ipairs(probs) do parts[#parts + 1] = x.name .. ": " .. PR.AddOnStateInfo(x.letter).label end
    return table.concat(parts, ", ")
end

-- "BugSack: Disabled, 2 unspent talent points, no Ankh"
function PR.NotReadyText(info)
    local parts = {}
    if info.problems then parts[#parts + 1] = ProblemText(info.problems) end
    if info.points then parts[#parts + 1] = PR.TalentPointsText(info.points) end
    if info.durability then parts[#parts + 1] = PR.DurabilityText(info.durability) end
    if info.reagent then parts[#parts + 1] = "no " .. info.reagent end
    return table.concat(parts, ", ")
end

-- One player's line after an automatic check, or after they changed a row on their own
PlayerLine = function(guid, required)
    if not PR.typed then return end                      -- chat lines only for the player who checks
    local name = PR.Get(guid, "game.displayName") or "?"
    local allset = PR.Get(guid, "allset.state")
    local v = PR.NotReadyInfo(guid)
    if allset == "yes" and v then
        local text = PR.NotReadyText(v)          -- "no Ankh" starts a sentence here: "No Ankh"
        PR.Print(name .. " has AllSet. " .. text:sub(1, 1):upper() .. text:sub(2) .. ". " .. PR.PostLink())
    elseif allset == "yes" then
        PR.Print(name .. (required and " has AllSet and the required add-ons." or " has AllSet."))
    elseif allset == "no" then
        PR.Print(name .. " doesn't have AllSet. " .. PR.PostLink())
    end
end

-- A player announced a row they changed (RowSync.lua): remember what their badge and chat line said, so that a chat
-- line follows once the new row is here and changed it (PR.OnRowArrived)
function PR.WatchForChange(guid)
    PR.Put(guid, "check.watch", PR.BeforeKey(guid), "network")
end

-- A row arrived: a late one corrects the last result; one the player changed gets a chat line
function PR.OnRowArrived(guid)
    PR.RefreshItemNames(guid)               -- a new equipment row: the levels and qualities Condition's age needs
    local check = PR.check
    if check and check.done then PR.last = PR.Summary(check.roster) end
    local before = PR.Get(guid, "check.watch")
    if before ~= nil and PR.Look(guid) ~= "checking" then
        PR.Put(guid, "check.watch", nil, "local")
        PR.Put(guid, "check.badgeSince", GetTime(), "local")    -- when this player's look last changed
        if PR.BeforeKey(guid) ~= before and PR.Get(guid, "game.status") ~= "offline" then
            PlayerLine(guid, #PR.Required() > 0)
        end
    end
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
    if not auto then PR.typed = true end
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
    local myGUID = UnitGUID("player")
    local check = { id = id, roster = PR.Roster(), pending = {}, done = false,
                    channel = PR.GroupChannel(), auto = auto, focus = only or PR.focus, before = {}, at = GetTime(),
                    shared = shared ~= nil }
    if not only then PR.focus = {} end
    local asked = {}
    for _, m in ipairs(check.roster) do
        check.before[m.guid] = PR.BeforeKey(m.guid)
        if not only or only[m.guid] then
            PR.Put(m.guid, "check.at", check.at, "local")
            if not PR.UpdatedAt(m.guid, "check.watch") then PR.Put(m.guid, "check.watch", nil, "local") end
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
    PR.hasChecked = true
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
    -- has AllSet. Nobody becomes No AllSet and no rows are forgotten; those never heard from stay Checking, and an
    -- answer after the lockdown gets its line (PR.OnSeen). Before 6 Dec 2026 every AllSet showed as Not installed.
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
    PR.last = PR.Summary(check.roster)
    if not check.shared then PR.QueryAgain(id, 1) end
    if not check.auto then
        PR.Print((check.blocked and "add-on messages are blocked here. Last known: " or "") .. PR.SummaryLine(PR.last))
        -- a player still Checking gets one line once it is known
        for _, m in ipairs(check.roster) do
            if PR.Look(m.guid) == "checking" and PR.IsOnline(m.unit) then PR.Put(m.guid, "check.watch", "checking", "local") end
        end
    else
        for _, m in ipairs(check.roster) do
            if check.focus[m.guid] and PR.IsOnline(m.unit) then
                if PR.Look(m.guid) == "checking" then
                    -- their row is on its way: the line comes with it
                    PR.Put(m.guid, "check.watch", check.before[m.guid], "local")
                elseif PR.BeforeKey(m.guid) ~= check.before[m.guid] then
                    PlayerLine(m.guid, #PR.Required() > 0)
                end
            end
        end
    end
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

-- What an automatic check compares to decide whether a player is worth a chat line
function PR.BeforeKey(guid)
    local allset = PR.Get(guid, "allset.state")
    if not allset then return nil end
    if allset ~= "yes" then return allset end
    local v = PR.NotReadyInfo(guid)
    return "yes:" .. (v and PR.NotReadyText(v) or "")
end

-- Counts and names for the chat lines
function PR.Summary(roster)
    local s = { total = #roster, installed = 0, missing = {}, offline = {}, notready = {}, checking = {},
                required = #PR.Required() }
    for _, m in ipairs(roster) do
        PR.RefreshItemNames(m.guid)         -- the levels and qualities Condition's age needs (Wear.lua)
        local state = PR.Look(m.guid)
        local name = PR.Get(m.guid, "game.displayName") or m.name or m.unit
        if state == "installed" then
            s.installed = s.installed + 1
        elseif state == "checking" then
            -- has AllSet, a row a rule reads still on its way; or no answer yet (a blocked check, PR.FinishCheck)
            if PR.Get(m.guid, "allset.state") == "yes" then s.installed = s.installed + 1 end
            s.checking[#s.checking + 1] = name
        elseif state == "notready" then
            s.installed = s.installed + 1
            local v = PR.NotReadyInfo(m.guid)
            s.notready[#s.notready + 1] = { name = name, problems = v.problems, points = v.points,
                                                 durability = v.durability, reagent = v.reagent }
        elseif state == "offline" then s.offline[#s.offline + 1] = name
        elseif state == "missing" then s.missing[#s.missing + 1] = name end
    end
    return s
end

---------------------------------------------------------------------------
-- Chat lines. Nothing is ever cut short: long name lists go over several lines.
---------------------------------------------------------------------------
function PR.PostLink() return "|Haddon:AllSet:post|h|cff71d5ff[Post to group]|r|h" end

-- "Cira Moonwhisper (BugSack: Disabled, Details: Missing)"
local function NotReadyText(list)
    local parts = {}
    for _, x in ipairs(list) do parts[#parts + 1] = x.name .. " (" .. PR.NotReadyText(x) .. ")" end
    return table.concat(parts, ", ")
end

-- Only you see this line
function PR.SummaryLine(s)
    local andAddOns = (s.required > 0 and #s.notready == 0 and #s.checking == 0) and " and the required add-ons" or ""
    if #s.missing == 0 and #s.offline == 0 and #s.notready == 0 and #s.checking == 0 then
        return ("all %d have AllSet%s."):format(s.total, andAddOns)
    end
    local parts = {}
    if #s.missing == 0 and #s.offline == 0 and s.installed == s.total then
        parts[1] = ("all %d have AllSet."):format(s.total)
    else
        parts[1] = ("%d of %d have AllSet%s."):format(s.installed, s.total, andAddOns)
    end
    if #s.missing > 0 then parts[#parts + 1] = "Not installed: " .. table.concat(s.missing, ", ") .. "." end
    if #s.notready > 0 then parts[#parts + 1] = "Not ready: " .. NotReadyText(s.notready) .. "." end
    if #s.checking > 0 then parts[#parts + 1] = "Checking: " .. table.concat(s.checking, ", ") .. "." end
    if #s.offline > 0 then parts[#parts + 1] = "Offline: " .. table.concat(s.offline, ", ") .. "." end
    if #s.missing > 0 or #s.notready > 0 then parts[#parts + 1] = PR.PostLink() end
    return table.concat(parts, " ")
end

-- Lines of at most 255 characters: head, then the pieces separated by ", ", ending with "."
-- A line that is full ends with "," and the next one starts with next.
local function Wrap(head, pieces, next_)
    local lines, cur = {}, head
    for i, piece in ipairs(pieces) do
        local text = (cur == head and "" or ", ") .. piece .. (i == #pieces and "." or "")
        if cur ~= head and #cur + #text > LINE_MAX - 1 then
            lines[#lines + 1] = cur .. ","
            cur = next_ .. piece .. (i == #pieces and "." or "")
        else
            cur = cur .. text
        end
    end
    lines[#lines + 1] = cur
    return lines
end

-- What each player who isn't set up has to do, in the words the requirements use
local function NotReadyLines(s)
    local lines = {}
    for _, x in ipairs(s.notready) do
        local todo = {}
        for _, prob in ipairs(x.problems or {}) do
            -- N: their AllSet is newer than the leader's, nothing for them to do
            if prob.letter == "U" then
                todo[#todo + 1] = "update AllSet"
            elseif prob.letter ~= "N" then
                todo[#todo + 1] = (ADDON_TELL[prob.letter] or TELL_UNKNOWN):format(prob.name)
            end
        end
        if x.points then todo[#todo + 1] = "spend " .. PR.TalentPointsText(x.points) end
        if x.durability then todo[#todo + 1] = "repair or replace gear (" .. PR.DurabilityText(x.durability) .. ")" end
        if x.reagent then todo[#todo + 1] = "restock " .. x.reagent end
        local head = CHAT_TAG .. x.name .. ": "
        if #todo > 0 then
            for _, l in ipairs(Wrap(head, todo, head)) do lines[#lines + 1] = l end
        end
    end
    return lines
end

-- What everyone in the group sees after "Post to group": one or more lines, each at most 255 characters
function PR.PostLines(s)
    if #s.missing == 0 and #s.notready == 0 then
        local what = (s.required > 0 and #s.checking == 0) and "AllSet and the required add-ons." or "AllSet."
        if #s.offline > 0 then return { CHAT_TAG .. "everyone online has " .. what } end
        return { CHAT_TAG .. "everyone has " .. what }
    end
    local lines = {}
    if #s.missing > 0 then
        local who = table.concat(s.missing, ", ")
        local one = CHAT_TAG .. who .. (#s.missing == 1 and " doesn't" or " don't") .. " have AllSet yet. " .. GET_IT
        if #one <= LINE_MAX then
            lines[1] = one
        else
            lines = Wrap(CHAT_TAG .. "Not installed yet: ", s.missing, CHAT_TAG)
            lines[#lines + 1] = CHAT_TAG .. GET_IT
        end
    end
    for _, l in ipairs(NotReadyLines(s)) do lines[#lines + 1] = l end
    return lines
end

function PR.Post()
    if not PR.last then return end
    local channel = PR.GroupChannel()
    for _, line in ipairs(PR.PostLines(PR.last)) do
        if channel then SendChatMessage(line, channel) else PR.Print(line:sub(#CHAT_TAG + 1)) end
    end
end

if EventRegistry and EventRegistry.RegisterCallback then
    EventRegistry:RegisterCallback("SetItemRef", function(_, link)
        if type(link) == "string" and link == "addon:AllSet:post" then PR.Post() end
    end, PR)
end

---------------------------------------------------------------------------
-- Commands and add-on menu
---------------------------------------------------------------------------
-- No settings here (Holger, 4 Dec 2026): they come back in a config UI. Every player uses the defaults until then.
local HELP = {
    { "/allset", "check the group now and get the result in chat" },
    { "/allset changelog", "what changed for players in each version" },
    { "/allset selftest", "AllSet checks its own screens and takes a screenshot of each" },
}

function PR.PrintHelp()
    PR.Print("commands")
    for _, l in ipairs(HELP) do DEFAULT_CHAT_FRAME:AddMessage(l[1] .. "  |cffc8c8c8" .. l[2] .. "|r") end
end

function PR.Slash(msg)
    local cmd = ((msg or ""):match("^%s*(%S*)") or ""):lower()
    if cmd == "" then
        PR.StartCheck(false)
    elseif cmd == "changelog" then
        PR.ShowChangelog()
    elseif cmd == "selftest" then
        PR.SelfTest()
    elseif cmd == "help" then
        PR.PrintHelp()
    else
        PR.Print(('No command "%s". The commands: /allset help'):format(((msg or ""):match("^%s*(%S*)"))))
    end
end

SLASH_ALLSET1 = "/allset"
SlashCmdList.ALLSET = function(msg) PR.Slash(msg) end

function AllSet_OnAddonCompartmentClick() PR.StartCheck(false) end
function AllSet_OnAddonCompartmentEnter(_, button) PR.ShowTooltip(button, "ANCHOR_LEFT", false) end
function AllSet_OnAddonCompartmentLeave() GameTooltip:Hide() end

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
        if UnitIsGroupLeader and UnitIsGroupLeader(m.unit) and state ~= "no" and PR.IsOnline(m.unit) then return m.guid end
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
-- at once: nobody is put in focus, and the check is this client's own (3 to 6 s), not one for a join (12 to 15 s)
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
            if online and PR.Reached("loaded") and not arrival then PR.focus[m.guid] = true; recheck = true end
        elseif was and not online then
            PR.Put(m.guid, "check.badgeSince", now, "local")
        elseif not was and online then
            PR.focus[m.guid] = true
            recheck = true
        end
    end
    if not complete then
        -- The game hides some members' GUIDs (an encounter): nobody can be told apart as gone, so nobody is forgotten
        for guid, online in pairs(known) do if fresh[guid] == nil then fresh[guid] = online end end
    end
    known = fresh
    PR.KeepPlayers(fresh)                                -- the cache forgets players who left the group
    PR.ForgetAsksOf(fresh)
    PR.ForgetIncoming(fresh)
    if PR.ForgetWatchers then PR.ForgetWatchers(fresh) end      -- watchers who left or went offline
    if not others then PR.focus = {} end                -- out of the group: nobody to say anything about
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

-- Whether another AllSet is in the group: then rows go out right after their F message (Comm.lua)
function PR.OtherAllSet()
    for guid in PR.EachPlayer() do
        if guid ~= PR.myGUID and PR.Get(guid, "allset.state") == "yes" then return true end
    end
    return false
end

-- Roster events come in bursts (a raid forming fires dozens in one frame): look at the roster once per frame
function PR.QueueRosterScan() PR.Later("rosterScan", 0, PR.RosterChanged) end

local f = CreateFrame("Frame")
PR.frame = f
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "GROUP_JOINED", "CHAT_MSG_ADDON",
                     "GROUP_ROSTER_UPDATE", "UNIT_CONNECTION", "PLAYER_FLAGS_CHANGED", "UNIT_FLAGS",
                     "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
    f:RegisterEvent(e)
end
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
    if PR.RefreshOwnRows("talents") or points then
        PR.StoreOwnRows()
        PR.SendFingerprints()
        Changed()
    end
end

-- Bags and food change with every loot, equipment with every gear change: read the frequent rows again 1 s after a
-- change, so that this player's own panel and figure show it at once, and send an F message at most every 30 s (a check
-- reads them fresh anyway): a change within 30 s of the last F message goes out when the 30 s are over, with the rows as
-- they are then (Holger, 4 Dec 2026: a gear swap right after a loot took up to 30 s to show in your own panel, because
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
PR.FREQUENT_EVERY, PR.QUICK_EVERY = FREQUENT_EVERY, QUICK_EVERY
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
local function RefreshFrequent()
    local changed, quick = PR.RefreshFrequentRows()
    if changed then
        PR.StoreOwnRows()
        PR.SendChangesSoon(quick or (PR.Watched and PR.Watched()))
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
-- An item in the bags the game hadn't loaded yet (its food and drink kind is unknown until then)
pcall(f.RegisterEvent, f, "ITEM_DATA_LOAD_RESULT")
-- A hunter's pet comes out, goes away or levels up: what it eats and likes changes (UNIT_PET for "player", UNIT_LEVEL
-- for "pet"; both fire for every unit in the group)
local PET_EVENTS = { UNIT_PET = "player", UNIT_LEVEL = "pet" }
for e in pairs(PET_EVENTS) do pcall(f.RegisterEvent, f, e) end

-- A trainer window opened (Holger, 4 Dec 2026): when it is this player's class trainer, AllSet keeps the level and the
-- trainer's list (Items.lua), and the group hears the new trainer row right away. A frame later: the list is filled
-- after the event.
pcall(f.RegisterEvent, f, "TRAINER_SHOW")
-- A quest turned in: kept with when (Quests.lua), then the quest rows read again like any frequent row. A quest's title
-- the game hadn't loaded (QUEST_DATA_LOAD_RESULT): the open panel and tooltip name it now (Game.lua).
pcall(f.RegisterEvent, f, "QUEST_TURNED_IN")
pcall(f.RegisterEvent, f, "QUEST_DATA_LOAD_RESULT")
local function TrainerShown()
    if not PR.SaveClassTrainer() then return end
    local list = PR.RefreshOwnRows("spells")
    if PR.RefreshOwnRows("trainer") or list then
        PR.StoreOwnRows()
        if PR.Reached("announced") then PR.SendFingerprints() end
        Changed()
    end
end

f:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
    if event == "TRAINER_SHOW" then
        PR.Later("trainer", 0, TrainerShown)
    elseif FREQUENT_EVENTS[event] then
        QueueFrequent()
    elseif event == "QUEST_TURNED_IN" then
        PR.QuestTurnedIn(a1)
        QueueFrequent()
    elseif event == "QUEST_DATA_LOAD_RESULT" then
        Changed()
    elseif PET_EVENTS[event] then
        if a1 == PET_EVENTS[event] and select(2, UnitClass("player")) == "HUNTER" then QueueFrequent() end
    elseif event == "ITEM_DATA_LOAD_RESULT" then
        if Pending() then QueueFrequent() end
    elseif TALENT_EVENTS[event] then
        if event == "PLAYER_LEVEL_UP" then QueueFrequent() end   -- which food and drink fit the level
        if PR.Reached("loggedIn") then PR.Later("talentRows", 1, RefreshTalents) end
    elseif event == "ADDON_LOADED" and a1 ~= ADDON then
        if PR.Reached("loggedIn") then PR.Later("addonRows", 2, RefreshOwnRows) end
    elseif event == "ADDON_LOADED" then
        PR.LoadSettings()
        PR.myGUID = UnitGUID("player")
        C_ChatInfo.RegisterAddonMessagePrefix(PR.PREFIX)
        PR.inCombat = InCombatLockdown and InCombatLockdown() or false
        PR.RosterChanged()
        Enter("loaded")
    elseif event == "PLAYER_LOGIN" then
        PR.myGUID = UnitGUID("player")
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
        if PR.ScanFrames then PR.ScanFrames() end
    elseif event == "PLAYER_ENTERING_WORLD" or event == "GROUP_JOINED" then
        C_Timer.After(3, Hello)
        -- Logged in or reloaded in a group: the check comes by itself (a loading screen between zones isn't one)
        if event == "PLAYER_ENTERING_WORLD" and (a1 or a2) and PR.Reached("loaded") then
            PR.enteredAt = GetTime()
            PR.ScheduleAuto(true)                                -- no group yet: the first roster with one does it
        end
    elseif event == "CHAT_MSG_ADDON" and a1 == PR.PREFIX then
        PR.OnAddonMessage(a2, a3, a4)
    elseif event == "GROUP_ROSTER_UPDATE" or event == "UNIT_CONNECTION" then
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
end)
