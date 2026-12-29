-- Layer: shared
-- AllSet: the add-on's table and the helpers every layer uses: the version, secret values, base 36, shares, work
-- that waits, chat output (the commands' answers); the session's facts (who you are, whether you typed /allset,
-- whether you checked); and the calls up the layers (PR.Call, PR.Handle). Loaded first. Moved here from Core.lua
-- and Comm.lua (layers review F2, 7 Dec 2026).
local ADDON, ns = ...
local PR = {}
ns.PR = PR

local function ReadVersion()
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local v = get and get(ADDON, "Version")
    if not v or v == "" or v:find("@", 1, true) then return "dev" end  -- unpackaged checkout
    return v
end
PR.VERSION = ReadVersion()

function PR.Split(s, sep)
    local t, start = {}, 1
    while true do
        local i = s:find(sep, start, true)
        if not i then t[#t + 1] = s:sub(start); break end
        t[#t + 1] = s:sub(start, i - 1)
        start = i + 1
    end
    return t
end

-- Why a row isn't here, in the words every window shows (one copy; the panel, bag window and talent window each had one)
PR.ROW_STATUS = { pending = "Checking...", older = "Unknown, older AllSet", newer = "Unknown, newer AllSet",
                  none = "Unknown" }        -- none: no fingerprint heard (no AllSet, or no check yet)
PR.NOT_GIVEN = "Unknown, the game didn't say"
-- The waiting rule's other two words (Holger, 13 Dec 2026): Framerate and Network before their first sample, an item or
-- spell the game hasn't named yet ("Checking..." is ROW_STATUS.pending); their dots light up (Motion.lua)
PR.MEASURING, PR.LOADING = "Measuring...", "Loading..."
-- A text as the game draws it: without colour codes (moved here from ScreenChecks.lua, review F9)
function PR.PlainText(t) return (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
-- A text another player's AllSet sent, as plain words: none of the game's "|" codes (colours, textures, links, whose
-- words stay) and no control characters, so it can't draw anything but its own letters
function PR.SafeText(t)
    if not t:find("[|%c]") then return t end
    t = t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:|]*:", ""):gsub("|T.-|t", ""):gsub("|A.-|a", "")
    t = t:gsub("|H.-|h", ""):gsub("|K.-|k", ""):gsub("|n", " "):gsub("|[rhWw]", ""):gsub("%c+", " ")
    return (t:gsub("|", ""))
end

function PR.Print(msg) DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00AllSet|r: " .. tostring(msg)) end

-- Forever (like Midnight) can hand add-ons "secret" values in restricted content; treat them as unknown.
function PR.Secret(v) return issecretvalue ~= nil and issecretvalue(v) or false end
-- A number the game gave, nil when it is anything else or secret
function PR.Number(v) return type(v) == "number" and not PR.Secret(v) and v or nil end
-- Whether a list holds this value
function PR.Holds(list, value)
    for _, v in ipairs(list) do if v == value then return true end end
    return false
end

-- The game seam (Holger, 9 Dec 2026, way B): AllSet reaches the game's group and unit functions, the add-on send, a
-- portrait, a model's unit and the chat box through one table of its own, PR.GameAPI, filled here at load with the game's own
-- functions (PR.GameAPI.UnitGUID is UnitGUID: a plain table, no wrapper, the same one lookup as the global). Nothing in
-- AllSet calls one of these directly (tests/areas/layers.py). Other code may put a function of its own in for one
-- (PR.SetGameAPI, on the interface's Game group) and take it out again; AllSet only holds it.
-- One list (E1): the table is filled from it, the guard test reads it, the interface offers it.
PR.GAME_API = { "IsInGroup", "IsInRaid", "GetNumGroupMembers", "GetNumSubgroupMembers", "UnitExists", "UnitGUID",
                "UnitName", "GetUnitName", "UnitClass", "UnitLevel", "UnitFactionGroup", "UnitGroupRolesAssigned",
                "UnitHealthMax", "UnitPowerMax", "UnitIsConnected", "UnitIsGroupLeader", "UnitIsGhost", "UnitIsDead",
                "UnitIsAFK", "UnitIsDND", "UnitIsVisible", "C_Map.GetBestMapForUnit", "C_ChatInfo.SendAddonMessage",
                "SetPortraitTexture", "SetModelUnit", "SetModelCreature", "ChatFrameUtil.OpenChat" }
-- An entry's key in PR.GameAPI is the name after the dot; its value the game's own function (nil where this client
-- lacks it). SetModelUnit(model, unit) and SetModelCreature(model, npcID) are a model's SetUnit and SetCreature, methods with
-- no global to point at. OpenChat(text) opens
-- the player's own chat box with text in it (the whisper invite, Chat.lua): Midnight's ChatFrameUtil.OpenChat, or the
-- older ChatFrame_OpenChat on a client that has only that; it sends nothing.
local function GameOwn(entry)
    if entry == "SetModelUnit" then return function(model, unit) model:SetUnit(unit) end end
    if entry == "SetModelCreature" then return function(model, npc) model:SetCreature(npc) end end
    if entry == "ChatFrameUtil.OpenChat" then
        local util = rawget(_G, "ChatFrameUtil")
        return util and util.OpenChat or rawget(_G, "ChatFrame_OpenChat")
    end
    local space, key = entry:match("^(.+)%.(.+)$")
    if space then return _G[space] and _G[space][key] end
    return _G[entry]
end
local gameOwn, seamKey = {}, {}
PR.GameAPI = {}
for _, entry in ipairs(PR.GAME_API) do
    local key = entry:match("([^.]+)$")
    seamKey[key], gameOwn[key] = true, GameOwn(entry)
    PR.GameAPI[key] = gameOwn[key]
end
-- Put a function in for one of the seam's (its key: "UnitGUID", "GetBestMapForUnit"); nil puts the game's own back.
-- A name not on the list is refused.
function PR.SetGameAPI(name, fn)
    if not seamKey[name] then error(("AllSet: %s is not one of the game seam's functions"):format(tostring(name)), 2) end
    PR.GameAPI[name] = fn or gameOwn[name]
end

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
-- Two base-36 characters, "0" first below 36: a whole number from 0 to 1295 ("zz"), held there
function PR.ToBase36Two(n)
    local s = PR.ToBase36(math.max(0, math.min(1295, n)))
    return #s < 2 and "0" .. s or s
end

-- "18%": a share of a whole, rounded, but never 0% while something is left or 100% while something is missing
function PR.Percent(part, total)
    if total <= 0 then return 0 end
    local pct = math.floor(part * 100 / total + 0.5)
    if part > 0 and pct == 0 then pct = 1 elseif part < total and pct == 100 then pct = 99 end
    return pct
end

-- A font string's font, its colour kept: the game gives a font string its font object's colour when the font is set
-- (in game, 15 Dec 2026: the hovers' small rows came out white, and a quest panel line redrawn lost its ink, as
-- Motion draws nothing for a colour it already set)
function PR.SetFontKeepColor(fs, font)
    local r, g, b, a = fs:GetTextColor()
    fs:SetFontObject(font)
    if r then fs:SetTextColor(r, g, b, a) end
end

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

-- Work that runs by itself, every frame or tick (a panel's twice-a-second look, the motion driver, the samplers): one
-- error in it must not stop what follows (Holger, 10 Dec 2026: panels frozen after a fight, Framerate and Network
-- too, no error seen). PR.Guard(name, fn, ...) runs fn; an error is kept in PR.errors (the last ERRORS_KEPT, with
-- how often each came) for `/allset errors`, and the call goes on. Returns true when fn ran without one.
PR.errors, PR.errorCount = {}, 0
local ERRORS_KEPT = 8
local function Remember(name, err)
    err = tostring(err)
    PR.errorCount = PR.errorCount + 1
    for _, e in ipairs(PR.errors) do
        if e.name == name and e.text == err then e.count, e.at = e.count + 1, GetTime(); return end
    end
    table.insert(PR.errors, { name = name, text = err, count = 1, at = GetTime() })
    if #PR.errors > ERRORS_KEPT then table.remove(PR.errors, 1) end
end
function PR.Guard(name, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then Remember(name, err) end
    return ok
end

-- The session's facts, written only here (Core.lua sets them): PR.myGUID, this player's GUID once the game knows it;
-- PR.typed, this player typed /allset (or chose AllSet in the add-on menu) this session, so its asks go first;
-- PR.hasChecked, this client checked the group (its own check or one it took part in) and so keeps the rows.
PR.myGUID, PR.typed, PR.hasChecked = nil, false, false
function PR.SetMe(guid) PR.myGUID = guid end
function PR.SetTyped() PR.typed = true end
function PR.SetChecked() PR.hasChecked = true end

-- Calls up the layers: a lower layer says what happened (an answer heard, a row arrived, a rule changed) with
-- PR.Call(name, ...); the wiring (Core.lua) decides what follows, with PR.Handle(name, fn), one handler a name.
-- PR.Call returns the handler's results, nothing while nobody handles the name.
local handlers = {}
function PR.Handle(name, fn)
    assert(not handlers[name], "AllSet: a second handler for " .. tostring(name))
    handlers[name] = fn
end
function PR.Call(name, ...)
    local fn = handlers[name]
    if fn then return fn(...) end
end
