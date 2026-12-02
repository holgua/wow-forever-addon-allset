-- AllSet: who has AllSet, the roster, what the game shows about each player, the check, chat lines and commands
local ADDON, ns = ...
local PR = ns.PR

local WAIT = 3              -- seconds to wait for answers
local AUTO_GAP = 10         -- at most one automatic re-check every 10 seconds
local LINE_MAX = 255        -- longest line the game sends to group chat
local CHAT_TAG = "AllSet: "
local GET_IT = "Get it on CurseForge: search AllSet, game version WoW Forever."

PR.players = {}             -- [guid] = { allset = "yes" | "no", version, finalAt, offlineSince,
                            --            fps = { [item] = fp }, rows = { [item] = { fp, value } }, older, asked, watch }
PR.focus = {}               -- players who joined or came online since the last check: [guid] = true

function PR.Print(msg) DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00AllSet|r: " .. tostring(msg)) end

-- Forever (like Midnight) can hand add-ons "secret" values in restricted content; treat them as unknown.
function PR.Secret(v) return issecretvalue ~= nil and issecretvalue(v) or false end
local Secret = PR.Secret

function PR.Player(guid)
    local p = PR.players[guid]
    if not p then p = {}; PR.players[guid] = p end
    return p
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

-- Group members in group order: { unit, guid, name, class }
function PR.Roster()
    local units, n = GroupUnits()
    local roster = {}
    for i = 1, n do
        local unit = units[i]
        if UnitExists(unit) then
            local guid = UnitGUID(unit)
            if guid and not Secret(guid) then roster[#roster + 1] = Member(unit, guid) end
        end
    end
    return roster
end

function PR.FullName(unit)
    local name, realm = UnitName(unit)
    if not name or Secret(name) then return unit end
    if realm and realm ~= "" and not Secret(realm) then return name .. "-" .. realm end
    return name
end

-- Called twice a second while an overlay is open: finds the one unit without building the whole roster
function PR.UnitForGUID(guid)
    local units, n = GroupUnits()
    for i = 1, n do
        local unit = units[i]
        local g = UnitGUID(unit)
        if g == guid and not Secret(g) then return unit, Member(unit, guid) end
    end
end

---------------------------------------------------------------------------
-- State of one player: what was reported, with no judgement.
-- "installed" (has AllSet) | "missing" (no AllSet) | "offline" | "checking" (no answer yet)
---------------------------------------------------------------------------
function PR.State(guid, unit)
    if unit and not PR.IsOnline(unit) then return "offline" end
    local p = PR.players[guid]
    local check = PR.check
    local waiting = check and not check.done
    if p and p.allset == "yes" then return "installed" end
    if waiting and check.pending[guid] then return "checking" end
    if p and p.allset == "no" then return "missing" end
    return "checking"        -- not asked yet, e.g. just joined; the automatic check is on its way
end

-- What badges, the overlay and chat lines show: the state, with rule violations on top of it.
-- "notready" is a player who has AllSet and breaks a rule (required add-ons, unspent talent points).
function PR.Look(guid, unit)
    local state = PR.State(guid, unit)
    if state == "installed" then
        if #PR.Required() > 0 and PR.RowStatus(guid, "addons") == "pending" then return "checking" end
        if PR.NotReady(guid) then return "notready" end
    end
    return state
end

-- What the game shows about any group member, read on this client. No formatting: display does that.
--   zone (name or nil), near (within 40 yd: true, false, or nil when unknown),
--   status ("offline" | "ghost" | "dead" | "afk" | "dnd" | "online"),
--   offlineFor (seconds, or nil when unknown), level (or nil), class (localized), role ("TANK" ...)
local function Flag(fn, unit)
    if not fn then return false end
    local v = fn(unit)
    if Secret(v) then return false end
    return v and true or false
end

local function Zone(unit)
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit(unit)
    if not mapID or Secret(mapID) then return nil end
    local info = C_Map.GetMapInfo(mapID)
    local where = info and info.name
    if not where or Secret(where) or where == "" then return nil end
    return where
end

-- true or false when the game measured the distance, nil when it didn't (yourself, or it wouldn't say).
-- Not UnitInRange: on Forever (like Midnight) it always returns secret values to add-ons
-- (SecretReturns in the game's API documentation), so it could never say "within 40 yd".
local NEAR = 40 * 40
local function Near(unit)
    if not UnitDistanceSquared or (UnitIsUnit and UnitIsUnit(unit, "player")) then return nil end
    local d, checked = UnitDistanceSquared(unit)
    if Secret(d) or Secret(checked) or not checked or type(d) ~= "number" then return nil end
    return d <= NEAR
end

local function Status(unit, guid)
    if not PR.IsOnline(unit) then
        local p = PR.players[guid]
        return "offline", p and p.offlineSince and (GetTime() - p.offlineSince) or nil
    end
    if Flag(UnitIsGhost, unit) then return "ghost" end
    if Flag(UnitIsDead, unit) then return "dead" end
    if Flag(UnitIsAFK, unit) then return "afk" end
    if Flag(UnitIsDND, unit) then return "dnd" end
    return "online"
end

local game = {}             -- reused: the overlay asks twice a second and must not make garbage
function PR.GameState(unit, guid)
    local online = PR.IsOnline(unit)
    game.zone = online and Zone(unit) or nil
    game.near = nil
    if online and game.zone ~= nil then game.near = Near(unit) end
    game.status, game.offlineFor = Status(unit, guid)
    local level = UnitLevel(unit)
    game.level = (level and not Secret(level) and level > 0) and level or nil
    game.class = UnitClass(unit)
    game.role = UnitGroupRolesAssigned and UnitGroupRolesAssigned(unit) or nil
    return game
end

-- Badges, the overlay and the debug panel are redrawn at most once a frame, however many answers or events arrive in it
local overlayQueued = false
local function Changed()
    if PR.QueueBadgeUpdate then PR.QueueBadgeUpdate() end
    if PR.RefreshOverlay and not overlayQueued then
        overlayQueued = true
        C_Timer.After(0, function()
            overlayQueued = false
            PR.RefreshOverlay()
            if PR.RefreshDebugPanel then PR.RefreshDebugPanel() end
        end)
    end
end
PR.Changed = Changed

-- Something told us this player has AllSet: an answer, a query of their own, or their hello
function PR.OnSeen(guid, version, checkId, isHello)
    local p = PR.Player(guid)
    local before = p.allset
    p.allset = "yes"
    if version and version ~= "" then p.version = version end
    if before ~= "yes" then p.finalAt = GetTime() end
    local check = PR.check
    if check and check.pending[guid] then
        check.pending[guid] = nil
        -- A late answer: the game held it back (throttle, restricted content). It corrects the result.
        if check.done and checkId == check.id then PR.last = PR.Summary(check.roster) end
    end
    if isHello and before == "no" and PR.hasChecked then
        local _, m = PR.UnitForGUID(guid)
        if m then PR.Print(m.name .. " now has AllSet.") end
    end
    Changed()
end

-- What one player breaks, for chat: { problems = add-on problems or nil, points = unspent talent points or nil },
-- or nil when they break nothing
function PR.NotReadyInfo(guid)
    local a = PR.Violation(guid, "required-addons")
    local t = PR.Violation(guid, "unspent-talent-points")
    if not (a or t) then return nil end
    return { problems = a and a.problems, points = t and t.points }
end

-- "2 unspent talent points", "1 unspent talent point"
function PR.TalentPointsText(n)
    return n .. (n == 1 and " unspent talent point" or " unspent talent points")
end

-- "BugSack: Disabled, 2 unspent talent points"
function PR.NotReadyText(info)
    local parts = {}
    if info.problems then parts[#parts + 1] = PR.ProblemText(info.problems) end
    if info.points then parts[#parts + 1] = PR.TalentPointsText(info.points) end
    return table.concat(parts, ", ")
end

-- One player's line after an automatic check, or after they changed a row on their own
local function PlayerLine(m, required)
    local p = PR.players[m.guid]
    local v = PR.NotReadyInfo(m.guid)
    if p.allset == "yes" and v then
        PR.Print(m.name .. " has AllSet. " .. PR.NotReadyText(v) .. ". " .. PR.PostLink())
    elseif p.allset == "yes" then
        PR.Print(m.name .. (required and " has AllSet and the required add-ons." or " has AllSet."))
    elseif p.allset == "no" then
        PR.Print(m.name .. " doesn't have AllSet. " .. PR.PostLink())
    end
end

-- A row arrived: a late one corrects the last result; one the player changed gets a chat line
function PR.OnRowArrived(guid)
    local check = PR.check
    if check and check.done then PR.last = PR.Summary(check.roster) end
    local p = PR.players[guid]
    if p.watch ~= nil and PR.Look(guid) ~= "checking" then
        local before = p.watch
        p.watch = nil
        p.finalAt = GetTime()                              -- a faded badge shows again for its 2 minutes
        local unit, m = PR.UnitForGUID(guid)
        if unit and PR.BeforeKey(guid) ~= before and PR.IsOnline(unit) then PlayerLine(m, #PR.Required() > 0) end
    end
end

---------------------------------------------------------------------------
-- The check
---------------------------------------------------------------------------
PR.counter = 0

function PR.StartCheck(auto)
    if InCombatLockdown and InCombatLockdown() then
        if auto then PR.retryAfterCombat = true else PR.Print("Not during combat. Try again after the fight.") end
        return
    end
    if PR.check and not PR.check.done then               -- one check at a time
        if auto then C_Timer.After(WAIT + 0.5, function() PR.StartCheck(true) end) end
        return
    end

    if not PR.GroupChannel() and not PR.debug then
        if not auto then PR.Print("You're not in a group. To see your own badge and details: /allset debug") end
        return
    end

    PR.counter = PR.counter + 1
    local id = tostring(math.floor((GetTime() * 100) % 1000000)) .. PR.counter
    local myGUID = UnitGUID("player")
    local check = { id = id, roster = PR.Roster(), pending = {}, done = false,
                    channel = PR.GroupChannel(), auto = auto, focus = PR.focus, before = {}, at = GetTime(),
                    asked = {} }    -- asked: [guid] = "online" (asked) | "offline" | "you", for the debug panel
    PR.focus = {}
    for _, m in ipairs(check.roster) do
        check.before[m.guid] = PR.BeforeKey(m.guid)
        if m.guid == myGUID then check.asked[m.guid] = "you"
        elseif PR.IsOnline(m.unit) then check.pending[m.guid] = true; check.asked[m.guid] = "online"
        else check.asked[m.guid] = "offline" end
    end
    if myGUID then
        local me = PR.Player(myGUID)
        me.allset, me.version = "yes", PR.VERSION
        me.finalAt = me.finalAt or GetTime()
    end
    PR.check = check
    PR.hasChecked = true
    PR.StoreOwnRows()
    PR.ForgetAsks()
    PR.lastAuto = GetTime()
    PR.ShowBadges()

    if check.channel then PR.SendQuery(id, check.channel) end      -- debug, alone: nobody to ask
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
    local inGroup = {}
    for _, m in ipairs(PR.Roster()) do inGroup[m.guid] = true end
    for guid in pairs(check.pending) do
        if inGroup[guid] then                             -- players who left during the wait are forgotten
            local p = PR.Player(guid)
            if p.allset ~= "no" then p.allset = "no"; p.finalAt = now end
            p.fps, p.rows, p.older = nil, nil, nil
        end
    end
    PR.last = PR.Summary(check.roster)
    if not check.auto then
        PR.Print(PR.SummaryLine(PR.last))
    else
        for _, m in ipairs(check.roster) do
            local p = PR.players[m.guid]
            if check.focus[m.guid] and PR.IsOnline(m.unit) then
                if PR.Look(m.guid, m.unit) == "checking" then
                    p.watch = check.before[m.guid]            -- their row is on its way: the line comes with it
                elseif PR.BeforeKey(m.guid) ~= check.before[m.guid] then
                    PlayerLine(m, #PR.Required() > 0)
                end
            end
        end
    end
    Changed()
end

-- What an automatic check compares to decide whether a player is worth a chat line
function PR.BeforeKey(guid)
    local p = PR.players[guid]
    if not p or not p.allset then return nil end
    if p.allset ~= "yes" then return p.allset end
    local v = PR.NotReadyInfo(guid)
    return "yes:" .. (v and PR.NotReadyText(v) or "")
end

-- Counts and names for the chat lines
function PR.Summary(roster)
    local s = { total = #roster, installed = 0, missing = {}, offline = {}, notready = {}, required = #PR.Required() }
    for _, m in ipairs(roster) do
        local state = PR.Look(m.guid, m.unit)
        if state == "installed" or (state == "checking" and PR.players[m.guid] and PR.players[m.guid].allset == "yes") then
            s.installed = s.installed + 1
        elseif state == "notready" then
            s.installed = s.installed + 1
            local v = PR.NotReadyInfo(m.guid)
            s.notready[#s.notready + 1] = { name = m.name, problems = v.problems, points = v.points }
        elseif state == "offline" then s.offline[#s.offline + 1] = m.name
        elseif state == "missing" then s.missing[#s.missing + 1] = m.name end
    end
    return s
end

---------------------------------------------------------------------------
-- Chat lines. Nothing is ever cut short: long name lists go over several lines.
---------------------------------------------------------------------------
function PR.PostLink()
    if EventRegistry then return "|Haddon:AllSet:post|h|cff71d5ff[Post to group]|r|h" end
    return "Type /allset post to tell the group."
end

-- "Cira Moonwhisper (BugSack: Disabled, Details: Missing)"
local function NotReadyText(list)
    local parts = {}
    for _, x in ipairs(list) do parts[#parts + 1] = x.name .. " (" .. PR.NotReadyText(x) .. ")" end
    return table.concat(parts, ", ")
end

-- Only you see this line
function PR.SummaryLine(s)
    local andAddOns = (s.required > 0 and #s.notready == 0) and " and the required add-ons" or ""
    if #s.missing == 0 and #s.offline == 0 and #s.notready == 0 then
        return ("all %d have AllSet%s."):format(s.total, andAddOns)
    end
    local parts = {}
    if #s.missing == 0 and #s.offline == 0 then
        parts[1] = ("all %d have AllSet."):format(s.total)
    else
        parts[1] = ("%d of %d have AllSet%s."):format(s.installed, s.total, andAddOns)
    end
    if #s.missing > 0 then parts[#parts + 1] = "Not installed: " .. table.concat(s.missing, ", ") .. "." end
    if #s.notready > 0 then parts[#parts + 1] = "Not ready: " .. NotReadyText(s.notready) .. "." end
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
            if prob.letter == "U" then
                todo[#todo + 1] = "update AllSet"
            else
                todo[#todo + 1] = PR.AddOnStateInfo(prob.letter).tell:format(prob.name)
            end
        end
        if x.points then todo[#todo + 1] = "spend " .. PR.TalentPointsText(x.points) end
        local head = CHAT_TAG .. x.name .. ": "
        for _, l in ipairs(Wrap(head, todo, head)) do lines[#lines + 1] = l end
    end
    return lines
end

-- What everyone in the group sees after "Post to group": one or more lines, each at most 255 characters
function PR.PostLines(s)
    if #s.missing == 0 and #s.notready == 0 then
        local what = s.required > 0 and "AllSet and the required add-ons." or "AllSet."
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
    if not PR.last then return PR.Print("Run a check first: /allset") end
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
-- Debug: while you're not in a group, your own badge on your player frame and your own details.
-- Off after every reload and as soon as you join a group. Sends nothing.
---------------------------------------------------------------------------
PR.debug = false

function PR.Debugging() return PR.debug and not PR.GroupChannel() end

function PR.SetDebug(on)
    if on and PR.GroupChannel() then
        PR.debug = false
        return PR.Print("Debug is for when you're not in a group.")
    end
    PR.debug = on
    if on then
        PR.Print("Debug on: your badge is on your player frame. Turn off: /allset debug")
        PR.StartCheck(false)
    else
        PR.Print("Debug off.")
        if PR.HideOverlay then PR.HideOverlay() end
        Changed()
    end
end

---------------------------------------------------------------------------
-- Commands and add-on menu
---------------------------------------------------------------------------
local HELP = {
    "/allset  - check who in the group has AllSet",
    "/allset post  - tell the group who still needs AllSet",
    "/allset hide  - hide the badges",
    "/allset addons  - list the add-ons everyone must have",
    "/allset require <name>  - add one of your add-ons to that list",
    "/allset unrequire <name>  - remove an add-on from that list",
    "/allset talentpoints on|off  - whether unspent talent points make a player not ready",
    "/allset debug  - while you're not in a group: your own badge on your player frame",
}

function PR.Slash(msg)
    local cmd = ((msg or ""):match("^%s*(%S*)") or ""):lower()
    if cmd == "" or cmd == "check" then
        PR.StartCheck(false)
    elseif cmd == "post" then
        PR.Post()
    elseif cmd == "hide" then
        PR.HideBadges()
    elseif cmd == "addons" then
        PR.PrintRequired()
    elseif cmd == "require" then
        PR.Require((msg or ""):match("^%s*%S+%s*(.*)$"))
    elseif cmd == "unrequire" then
        PR.Unrequire((msg or ""):match("^%s*%S+%s*(.*)$"))
    elseif cmd == "debug" then
        PR.SetDebug(not PR.debug)
    elseif cmd == "talentpoints" then
        local arg = ((msg or ""):match("^%s*%S+%s*(%S*)") or ""):lower()
        if arg == "on" or arg == "off" then PR.SetRuleEnabled("unspent-talent-points", arg == "on") end
        PR.Print(PR.RuleEnabled("unspent-talent-points")
            and "Unspent talent points make a player not ready. Turn off: /allset talentpoints off"
            or "Unspent talent points don't make a player not ready. Turn on: /allset talentpoints on")
    else
        for _, l in ipairs(HELP) do PR.Print(l) end
    end
end

SLASH_ALLSET1 = "/allset"
SlashCmdList.ALLSET = function(msg) PR.Slash(msg) end

function AllSet_OnAddonCompartmentClick() PR.StartCheck(false) end
function AllSet_OnAddonCompartmentEnter(_, button)
    GameTooltip:SetOwner(button or UIParent, "ANCHOR_LEFT")
    GameTooltip:SetText("AllSet")
    GameTooltip:AddLine("Click: check who in the group has AllSet", 1, 1, 1)
    GameTooltip:Show()
end
function AllSet_OnAddonCompartmentLeave() GameTooltip:Hide() end

---------------------------------------------------------------------------
-- Roster and connection changes
---------------------------------------------------------------------------
local known = {}            -- [guid] = online (true/false) at the last look

function PR.ScheduleAuto()
    if not (PR.hasChecked and PR.GroupChannel()) or PR.autoPending then return end
    PR.autoPending = true
    local wait = math.max(0, AUTO_GAP - (GetTime() - (PR.lastAuto or 0)))
    C_Timer.After(wait + 1, function() PR.autoPending = false; PR.StartCheck(true) end)
end

function PR.RosterChanged()
    if PR.debug and PR.GroupChannel() then          -- joined a group: debug ends, the group frames take over
        PR.debug = false
        PR.Print("Debug off: you're in a group.")
    end
    local fresh, now = {}, GetTime()
    local recheck = false
    for _, m in ipairs(PR.Roster()) do
        local online = PR.IsOnline(m.unit)
        fresh[m.guid] = online
        local was = known[m.guid]
        local p = PR.Player(m.guid)
        if was == nil then
            if not online then p.offlineSince = nil end   -- already offline when we first saw them: duration unknown
            if online and PR.initialized then PR.focus[m.guid] = true; recheck = true end
        elseif was and not online then
            p.offlineSince = now
            p.finalAt = now
        elseif not was and online then
            p.offlineSince = nil
            PR.focus[m.guid] = true
            recheck = true
        end
    end
    known = fresh
    for guid in pairs(PR.players) do                    -- forget players who left the group
        if fresh[guid] == nil then PR.players[guid] = nil end
    end
    if PR.ForgetIncoming then PR.ForgetIncoming(fresh) end
    if recheck then PR.ScheduleAuto() end
    Changed()
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local helloAt = -100
local function Hello()
    if GetTime() - helloAt < 10 then return end
    helloAt = GetTime()
    if PR.RefreshOwnRows("unspentTalentPoints") then PR.StoreOwnRows() end   -- talents may load after AllSet
    PR.SendHello()
end

local rosterQueued = false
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
local refreshQueued = false
local function RefreshOwnRows()
    refreshQueued = false
    if PR.RefreshOwnRows() then
        PR.StoreOwnRows()
        PR.SendFingerprints()
        Changed()
    end
end

-- A level-up or a talent change: read the unspent talent points again, 1 s later, so that spending five
-- points one after the other sends one F message, not five
local talentsQueued = false
local function RefreshTalents()
    talentsQueued = false
    if PR.RefreshOwnRows("unspentTalentPoints") then
        PR.StoreOwnRows()
        PR.SendFingerprints()
        Changed()
    end
end

f:SetScript("OnEvent", function(_, event, a1, a2, a3)
    if TALENT_EVENTS[event] then
        if PR.loggedIn and not talentsQueued then
            talentsQueued = true
            C_Timer.After(1, RefreshTalents)
        end
    elseif event == "ADDON_LOADED" and a1 ~= ADDON then
        if PR.loggedIn and not refreshQueued then
            refreshQueued = true
            C_Timer.After(2, RefreshOwnRows)
        end
    elseif event == "ADDON_LOADED" then
        AllSetDB = AllSetDB or {}
        PR.db = AllSetDB
        PR.myGUID = UnitGUID("player")
        C_ChatInfo.RegisterAddonMessagePrefix(PR.PREFIX)
        PR.inCombat = InCombatLockdown and InCombatLockdown() or false
        PR.RosterChanged()
        PR.initialized = true
    elseif event == "PLAYER_LOGIN" then
        PR.myGUID = UnitGUID("player")
        PR.loggedIn = true
        if PR.ScanFrames then PR.ScanFrames() end
    elseif event == "PLAYER_ENTERING_WORLD" or event == "GROUP_JOINED" then
        C_Timer.After(3, Hello)
    elseif event == "CHAT_MSG_ADDON" and a1 == PR.PREFIX then
        PR.OnAddonMessage(a2, a3)
    elseif event == "GROUP_ROSTER_UPDATE" or event == "UNIT_CONNECTION" then
        -- These come in bursts (a raid forming fires dozens in one frame): look at the roster once per frame
        if not rosterQueued then
            rosterQueued = true
            C_Timer.After(0, function() rosterQueued = false; PR.RosterChanged() end)
        end
    elseif event == "PLAYER_FLAGS_CHANGED" or event == "UNIT_FLAGS" then
        if PR.RefreshOverlay then PR.RefreshOverlay() end
    elseif event == "PLAYER_REGEN_DISABLED" then
        PR.inCombat = true
        Changed()
    elseif event == "PLAYER_REGEN_ENABLED" then
        PR.inCombat = false
        Changed()
        if PR.retryAfterCombat then
            PR.retryAfterCombat = false
            PR.StartCheck(true)
        end
    end
end)
