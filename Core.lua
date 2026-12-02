-- AllSet: who has AllSet, the roster, what the game shows about each player, the check, chat lines and commands
local ADDON, ns = ...
local PR = ns.PR

local WAIT = 3              -- seconds to wait for answers
local AUTO_GAP = 10         -- at most one automatic re-check every 10 seconds
local LINE_MAX = 255        -- longest line the game sends to group chat
local CHAT_TAG = "AllSet: "
local GET_IT = "Get it on CurseForge: search AllSet, game version WoW Forever."

PR.players = {}             -- the cache (Cache.lua): [guid] = { [key] = entry }, only the current group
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

-- What badges, the overlay and chat lines show: the state, with rule violations on top of it, calculated on
-- every call. "notready" is a player who has AllSet and breaks a rule (required add-ons, unspent talent points,
-- durability, no class reagent).
function PR.Look(guid)
    local state = PR.State(guid)
    if state == "installed" then
        if #PR.Required() > 0 and PR.RowStatus(guid, "addons") == "pending" then return "checking" end
        if PR.NotReady(guid) then return "notready" end
    end
    return state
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
    local before = PR.Get(guid, "allset.state")
    PR.Put(guid, "allset.state", "yes", "network")
    if version and version ~= "" then PR.Put(guid, "allset.version", version, "network") end
    if before ~= "yes" then PR.Put(guid, "check.badgeSince", GetTime(), "local") end
    local check = PR.check
    if check and check.pending[guid] then
        check.pending[guid] = nil
        PR.Put(guid, "check.answer", "answered", "network")
        -- A late answer: the game held it back (throttle, restricted content). It corrects the result.
        if check.done and checkId == check.id then PR.last = PR.Summary(check.roster) end
    end
    if isHello and before == "no" and PR.hasChecked then
        local name = PR.Get(guid, "game.name")
        if name then PR.Print(name .. " now has AllSet.") end
    end
    Changed()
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

-- "Chest at 18% durability", "Hands, Feet broken"
function PR.DurabilityText(v)
    if #v.broken > 0 then return table.concat(v.broken, ", ") .. " broken" end
    return ("%s at %d%% durability"):format(v.slot, v.percent)
end

-- "2 unspent talent points", "1 unspent talent point"
function PR.TalentPointsText(n)
    return n .. (n == 1 and " unspent talent point" or " unspent talent points")
end

-- "BugSack: Disabled, 2 unspent talent points, no Ankh"
function PR.NotReadyText(info)
    local parts = {}
    if info.problems then parts[#parts + 1] = PR.ProblemText(info.problems) end
    if info.points then parts[#parts + 1] = PR.TalentPointsText(info.points) end
    if info.durability then parts[#parts + 1] = PR.DurabilityText(info.durability) end
    if info.reagent then parts[#parts + 1] = "no " .. info.reagent end
    return table.concat(parts, ", ")
end

-- One player's line after an automatic check, or after they changed a row on their own
local function PlayerLine(guid, required)
    local name = PR.Get(guid, "game.name") or "?"
    local allset = PR.Get(guid, "allset.state")
    local v = PR.NotReadyInfo(guid)
    if allset == "yes" and v then
        PR.Print(name .. " has AllSet. " .. PR.NotReadyText(v) .. ". " .. PR.PostLink())
    elseif allset == "yes" then
        PR.Print(name .. (required and " has AllSet and the required add-ons." or " has AllSet."))
    elseif allset == "no" then
        PR.Print(name .. " doesn't have AllSet. " .. PR.PostLink())
    end
end

-- A row arrived: a late one corrects the last result; one the player changed gets a chat line
function PR.OnRowArrived(guid)
    local check = PR.check
    if check and check.done then PR.last = PR.Summary(check.roster) end
    local before = PR.Get(guid, "check.watch")
    if before ~= nil and PR.Look(guid) ~= "checking" then
        PR.Put(guid, "check.watch", nil, "local")
        PR.Put(guid, "check.badgeSince", GetTime(), "local")    -- a faded badge shows again for its 2 minutes
        if PR.BeforeKey(guid) ~= before and PR.Get(guid, "game.status") ~= "offline" then
            PlayerLine(guid, #PR.Required() > 0)
        end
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
                    channel = PR.GroupChannel(), auto = auto, focus = PR.focus, before = {}, at = GetTime() }
    PR.focus = {}
    for _, m in ipairs(check.roster) do
        check.before[m.guid] = PR.BeforeKey(m.guid)
        PR.Put(m.guid, "check.at", check.at, "local")
        if not PR.CacheEntry(m.guid, "check.watch") then PR.Put(m.guid, "check.watch", nil, "local") end
        -- check.answer: "you" | "offline" (not asked) | "waiting" | "answered" | "noanswer", for the debug panel
        if m.guid == myGUID then PR.Put(m.guid, "check.answer", "you", "local")
        elseif PR.IsOnline(m.unit) then check.pending[m.guid] = true; PR.Put(m.guid, "check.answer", "waiting", "local")
        else PR.Put(m.guid, "check.answer", "offline", "local") end
    end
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
            if PR.Get(guid, "allset.state") ~= "no" then
                PR.Put(guid, "allset.state", "no", "local")
                PR.Put(guid, "check.badgeSince", now, "local")
            end
            PR.Put(guid, "check.answer", "noanswer", "local")
            PR.ForgetShared(guid)
        end
    end
    PR.last = PR.Summary(check.roster)
    if not check.auto then
        PR.Print(PR.SummaryLine(PR.last))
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
    local s = { total = #roster, installed = 0, missing = {}, offline = {}, notready = {}, required = #PR.Required() }
    for _, m in ipairs(roster) do
        local state = PR.Look(m.guid)
        if state == "installed" or (state == "checking" and PR.Get(m.guid, "allset.state") == "yes") then
            s.installed = s.installed + 1
        elseif state == "notready" then
            s.installed = s.installed + 1
            local v = PR.NotReadyInfo(m.guid)
            s.notready[#s.notready + 1] = { name = m.name, problems = v.problems, points = v.points,
                                                 durability = v.durability, reagent = v.reagent }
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
        if x.durability then todo[#todo + 1] = "repair (" .. PR.DurabilityText(x.durability) .. ")" end
        if x.reagent then todo[#todo + 1] = "restock " .. x.reagent end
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
    "/allset durability on|off|<percent>  - the lowest durability an equipped item may have",
    "/allset reagents on|off  - whether no Ammo, Soul Shard, Ankh or Rebirth seeds make a player not ready",
    "/allset minimap on|off  - show or hide the AllSet button on the minimap",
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
    elseif cmd == "durability" then
        local arg = ((msg or ""):match("^%s*%S+%s*(%S*)") or ""):lower()
        local n = tonumber((arg:gsub("%%$", "")))
        if arg == "on" or arg == "off" then
            PR.SetRuleEnabled("durability", arg == "on")
        elseif n and n >= 1 and n <= 100 and n == math.floor(n) then
            PR.SetDurabilityMin(n)
            PR.SetRuleEnabled("durability", true)
        elseif arg ~= "" then
            return PR.Print("Durability takes on, off or a whole percentage from 1 to 100: /allset durability 30")
        end
        local min = PR.RuleSettings("durability").min
        PR.Print(PR.RuleEnabled("durability")
            and ("An equipped item below %d%% durability makes a player not ready. Turn off: /allset durability off")
                :format(min)
            or "Durability doesn't make a player not ready. Turn on: /allset durability on")
    elseif cmd == "reagents" then
        local arg = ((msg or ""):match("^%s*%S+%s*(%S*)") or ""):lower()
        if arg == "on" or arg == "off" then PR.SetRuleEnabled("reagents", arg == "on") end
        PR.Print(PR.RuleEnabled("reagents")
            and "No Ammo, Soul Shard, Ankh or Rebirth seeds make a player not ready. Turn off: /allset reagents off"
            or "No Ammo, Soul Shard, Ankh or Rebirth seeds don't make a player not ready. Turn on: /allset reagents on")
    elseif cmd == "minimap" then
        local arg = ((msg or ""):match("^%s*%S+%s*(%S*)") or ""):lower()
        if arg == "on" or arg == "off" then PR.SetMinimapButton(arg == "on") end
        PR.Print(PR.db.minimap and PR.db.minimap.hide
            and "The minimap button is hidden. Show it: /allset minimap on"
            or "The minimap button is shown. Hide it: /allset minimap off")
    else
        for _, l in ipairs(HELP) do PR.Print(l) end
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
        PR.RefreshGameRows(m.guid, m.unit)
        if was == nil then
            -- first seen: not offline, or already offline when we first saw them (duration unknown)
            PR.Put(m.guid, "game.offlineSince", nil, "local")
            if online and PR.initialized then PR.focus[m.guid] = true; recheck = true end
        elseif was and not online then
            PR.Put(m.guid, "game.offlineSince", now, "local")
            PR.Put(m.guid, "check.badgeSince", now, "local")
        elseif not was and online then
            PR.Put(m.guid, "game.offlineSince", nil, "local")
            PR.focus[m.guid] = true
            recheck = true
        end
    end
    known = fresh
    for guid in pairs(PR.players) do                    -- the cache forgets players who left the group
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
    local talents = PR.RefreshOwnRows("unspentTalentPoints")                  -- talents may load after AllSet
    if PR.RefreshFrequentRows() or talents then PR.StoreOwnRows() end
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

-- Bags and food change with every loot, durability with every death and gear change: read the frequent rows again 1 s after
-- a change, and send an F message at most every 30 s (a check reads them fresh anyway). Nothing is sent before this
-- player's hello. Reagents change with every shot and cast, a new spell can bring one into use (SPELLS_CHANGED) and
-- new ammo goes into the ammo slot (PLAYER_EQUIPMENT_CHANGED).
local FREQUENT_EVENTS = { BAG_UPDATE_DELAYED = true, BAG_CONTAINER_UPDATE = true, UPDATE_INVENTORY_DURABILITY = true,
                          PLAYER_EQUIPMENT_CHANGED = true, SPELLS_CHANGED = true }
for e in pairs(FREQUENT_EVENTS) do pcall(f.RegisterEvent, f, e) end
local FREQUENT_EVERY = 30
local frequentQueued, frequentSentAt = false, -100
local function RefreshFrequent()
    frequentQueued = false
    if PR.RefreshFrequentRows() then
        PR.StoreOwnRows()
        if helloAt >= 0 then frequentSentAt = GetTime(); PR.SendFingerprints() end
        Changed()
    end
end

local function QueueFrequent()
    if PR.loggedIn and not frequentQueued then
        frequentQueued = true
        C_Timer.After(math.max(1, frequentSentAt + FREQUENT_EVERY - GetTime()), RefreshFrequent)
    end
end
-- An item in the bags the game hadn't loaded yet (its food and drink kind is unknown until then)
pcall(f.RegisterEvent, f, "ITEM_DATA_LOAD_RESULT")
-- A hunter's pet comes out, goes away or levels up: what it eats and likes changes (UNIT_PET for "player", UNIT_LEVEL
-- for "pet"; both fire for every unit in the group)
local PET_EVENTS = { UNIT_PET = "player", UNIT_LEVEL = "pet" }
for e in pairs(PET_EVENTS) do pcall(f.RegisterEvent, f, e) end

f:SetScript("OnEvent", function(_, event, a1, a2, a3)
    if FREQUENT_EVENTS[event] then
        QueueFrequent()
    elseif PET_EVENTS[event] then
        if a1 == PET_EVENTS[event] and select(2, UnitClass("player")) == "HUNTER" then QueueFrequent() end
    elseif event == "ITEM_DATA_LOAD_RESULT" then
        if PR.FoodPending() then QueueFrequent() end
    elseif TALENT_EVENTS[event] then
        if event == "PLAYER_LEVEL_UP" then QueueFrequent() end   -- which food and drink fit the level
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
        PR.RefreshGameStatus(a1)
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
