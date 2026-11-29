-- PullReady: the check, the roster, the chat line and commands
local ADDON, ns = ...
local PR = ns.PR

local WAIT = 3              -- seconds to wait for answers
local AUTO_GAP = 10         -- at most one automatic re-check every 10 seconds
local CHAT_TAG = "PullReady: "

function PR.Print(msg) DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00PullReady|r: " .. tostring(msg)) end

-- Group members in group order: { unit, guid, name, class }
function PR.Roster()
    local units = {}
    if IsInRaid and IsInRaid() then
        for i = 1, (GetNumGroupMembers() or 0) do units[#units + 1] = "raid" .. i end
    else
        units[1] = "player"
        for i = 1, (GetNumSubgroupMembers and GetNumSubgroupMembers() or 0) do units[#units + 1] = "party" .. i end
    end
    local roster = {}
    for _, unit in ipairs(units) do
        if UnitExists(unit) then
            local _, class = UnitClass(unit)
            roster[#roster + 1] = { unit = unit, guid = UnitGUID(unit), name = UnitName(unit) or unit, class = class }
        end
    end
    return roster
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

    PR.counter = PR.counter + 1
    local id = tostring(math.floor((GetTime() * 100) % 1000000)) .. PR.counter
    local myGUID = UnitGUID("player")
    local check = { id = id, roster = PR.Roster(), answers = {}, done = false, channel = PR.GroupChannel(), auto = auto }
    if myGUID then check.answers[myGUID] = PR.VERSION end   -- you obviously have it
    PR.check = check
    PR.hasChecked = true
    PR.lastAuto = GetTime()

    if check.channel then
        PR.SendQuery(id, check.channel)
        -- an automatic re-check only refreshes the window if it is already open
        if PR.UI_Show and (not auto or (PR.UI_IsShown and PR.UI_IsShown())) then PR.UI_Show(PR.Results(check)) end
        C_Timer.After(WAIT, function() PR.FinishCheck(id) end)
    else
        PR.FinishCheck(id)                                    -- solo: just you
    end
end

function PR.OnAnswer(checkId, guid, version)
    local check = PR.check
    if check and not check.done and check.id == checkId then
        check.answers[guid] = version or "?"
    end
end

-- One result row per player: status = "installed" | "missing" | "offline" | "checking"
function PR.Results(check)
    local rows, installed = {}, 0
    for _, m in ipairs(check.roster) do
        local status
        local version = m.guid and check.answers[m.guid]
        if version then
            status = "installed"; installed = installed + 1
        elseif UnitIsConnected and not UnitIsConnected(m.unit) then
            status = "offline"
        elseif check.done then
            status = "missing"
        else
            status = "checking"
        end
        rows[#rows + 1] = { name = m.name, class = m.class, status = status, version = version }
    end
    return { rows = rows, installed = installed, total = #rows, done = check.done }
end

function PR.FinishCheck(id)
    local check = PR.check
    if not check or check.id ~= id or check.done then return end
    check.done = true
    PR.last = PR.Results(check)
    if not check.auto or (PR.UI_IsShown and PR.UI_IsShown()) then
        if PR.UI_Show then PR.UI_Show(PR.last) end
    elseif PR.last.installed + PR.CountStatus(PR.last, "offline") < PR.last.total then
        PR.Print(PR.ChatLine(PR.last):sub(#CHAT_TAG + 1) .. " (/pr post to tell them)")
    end
end

function PR.CountStatus(result, status)
    local n = 0
    for _, r in ipairs(result.rows) do if r.status == status then n = n + 1 end end
    return n
end

---------------------------------------------------------------------------
-- Chat line
---------------------------------------------------------------------------
function PR.ChatLine(result)
    local missing = {}
    for _, r in ipairs(result.rows) do
        if r.status == "missing" then missing[#missing + 1] = r.name end
    end
    if #missing == 0 then
        local offline = result.total - result.installed
        if offline > 0 then return CHAT_TAG .. "everyone online has PullReady." end
        return CHAT_TAG .. "everyone has PullReady."
    end
    local who = table.concat(missing, ", ")
    local line = CHAT_TAG .. who .. (#missing == 1 and " doesn't" or " don't")
        .. " have PullReady yet. Get it on CurseForge: search PullReady, game version WoW Forever."
    if #line > 255 then
        line = CHAT_TAG .. #missing .. " players don't have PullReady yet. Get it on CurseForge: search PullReady."
    end
    return line
end

function PR.Post()
    if not PR.last then return PR.Print("Run a check first: /pr") end
    local channel = PR.GroupChannel()
    local line = PR.ChatLine(PR.last)
    if channel then SendChatMessage(line, channel) else PR.Print(line:sub(#CHAT_TAG + 1)) end
end

---------------------------------------------------------------------------
-- Commands and add-on menu
---------------------------------------------------------------------------
local HELP = {
    "/pr  - check who in the group has PullReady",
    "/pr post  - post the last result to group chat",
    "/pr hide  - close the overview",
}

function PR.Slash(msg)
    local cmd = ((msg or ""):match("^%s*(%S*)") or ""):lower()
    if cmd == "" or cmd == "check" then
        PR.StartCheck(false)
    elseif cmd == "post" then
        PR.Post()
    elseif cmd == "hide" then
        if PR.UI_Hide then PR.UI_Hide() end
    else
        for _, l in ipairs(HELP) do PR.Print(l) end
    end
end

SLASH_PULLREADY1 = "/pr"
SLASH_PULLREADY2 = "/pullready"
SlashCmdList.PULLREADY = function(msg) PR.Slash(msg) end

function PullReady_OnAddonCompartmentClick() PR.StartCheck(false) end
function PullReady_OnAddonCompartmentEnter(_, button)
    GameTooltip:SetOwner(button or UIParent, "ANCHOR_LEFT")
    GameTooltip:SetText("PullReady")
    GameTooltip:AddLine("Click to check who in the group has PullReady.", 1, 1, 1)
    GameTooltip:Show()
end
function PullReady_OnAddonCompartmentLeave() GameTooltip:Hide() end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local knownGUIDs = {}

local function RosterChanged()
    local fresh = {}
    local someoneNew = false
    for _, m in ipairs(PR.Roster()) do
        if m.guid then
            fresh[m.guid] = true
            if not knownGUIDs[m.guid] then someoneNew = true end
        end
    end
    knownGUIDs = fresh
    -- Re-check on its own only for players who have used PullReady this session
    if someoneNew and PR.hasChecked and PR.GroupChannel() then
        local wait = math.max(0, AUTO_GAP - (GetTime() - (PR.lastAuto or 0)))
        if not PR.autoPending then
            PR.autoPending = true
            C_Timer.After(wait + 1, function() PR.autoPending = false; PR.StartCheck(true) end)
        end
    end
end

local f = CreateFrame("Frame")
PR.frame = f
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("CHAT_MSG_ADDON")
f:RegisterEvent("GROUP_ROSTER_UPDATE")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:SetScript("OnEvent", function(_, event, a1, a2, a3)
    if event == "ADDON_LOADED" and a1 == ADDON then
        PullReadyDB = PullReadyDB or {}
        PR.db = PullReadyDB
        C_ChatInfo.RegisterAddonMessagePrefix(PR.PREFIX)
        for _, m in ipairs(PR.Roster()) do if m.guid then knownGUIDs[m.guid] = true end end
    elseif event == "CHAT_MSG_ADDON" and a1 == PR.PREFIX then
        PR.OnAddonMessage(a2, a3)
    elseif event == "GROUP_ROSTER_UPDATE" then
        RosterChanged()
    elseif event == "PLAYER_REGEN_ENABLED" and PR.retryAfterCombat then
        PR.retryAfterCombat = false
        PR.StartCheck(true)
    end
end)
