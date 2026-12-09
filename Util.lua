-- Layer: shared
-- AllSet: the add-on's table and the helpers every layer uses: the version, secret values, base 36, shares, work
-- that waits, chat output (the commands' answers); the session's facts (who you are, whether you typed /allset, whether you checked); and the
-- calls up the layers (PR.Call, PR.Handle). Loaded first. Moved here from Core.lua and Comm.lua (layers review F2,
-- 7 Dec 2026).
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

-- A text as the game draws it: without colour codes (moved here from ScreenChecks.lua, review F9)
-- Why a row isn't here, in the words every window shows (one copy; the panel, bag window and talent window each had one)
PR.ROW_STATUS = { pending = "Checking...", older = "Unknown, older AllSet", newer = "Unknown, newer AllSet",
                  none = "Unknown" }        -- none: no fingerprint heard (no AllSet, or no check yet)
PR.NOT_GIVEN = "Unknown, the game didn't say"
function PR.PlainText(t) return (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

function PR.Print(msg) DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00AllSet|r: " .. tostring(msg)) end

-- Forever (like Midnight) can hand add-ons "secret" values in restricted content; treat them as unknown.
function PR.Secret(v) return issecretvalue ~= nil and issecretvalue(v) or false end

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

-- "18%": a share of a whole, rounded, but never 0% while something is left or 100% while something is missing
function PR.Percent(part, total)
    if total <= 0 then return 0 end
    local pct = math.floor(part * 100 / total + 0.5)
    if part > 0 and pct == 0 then pct = 1 elseif part < total and pct == 100 then pct = 99 end
    return pct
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
