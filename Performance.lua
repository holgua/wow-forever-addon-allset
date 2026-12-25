-- Layer: game
-- AllSet: framerate and network, measured on this client (Holger, 7 Dec 2026: the System category's Framerate and
-- Network rows). A player's AllSet samples its own
-- framerate every second (GetFramerate) and its world latency every 30 s (GetNetStats: the game itself measures it
-- about every 30 s), keeps the last 15 minutes, and every 15 s works out Min, Avg and Max: the 5th, 50th and 95th
-- percentile, exact (Holger: "these numbers need to be exact"; "min", "max" and "avg" as labels, even for percentiles).
--
-- What doesn't count (Holger, 7 Dec 2026: "framerate needs to be skipped also when the game is in background mode"):
-- a loading screen and the seconds right after it, AFK time, a secret value, and a framerate sample while the game
-- looks throttled in the background. The add-on API can't tell whether the window is in front, so a sample counts as
-- background when the game's background cap is on (useMaxFPSBk), the framerate is at or below that cap (maxFPSBk) and
-- the player has done nothing for IDLE seconds (cursor still, not moving, casting or in combat): a fight at 25 fps under
-- a 30 cap still counts, a player who tabbed out doesn't.
--
-- The two values are inline items with the heartbeat flag (Items.lua): they travel in every hello and answer, and while
-- a group member's Details tab shows this player (the watch) a change goes out within 2 s like every other row; when
-- nobody watches, a change waits for the next hello (no F message: exact values change at almost every 15-s update,
-- and an F message every 30 s from every player would be about 80 messages a minute in a raid of 40).
--
-- The value (both rows): "<min>_<avg>_<max>_<minutes>", each a whole number in base 36 (fps; world latency in ms), the
-- minutes the samples span (1 to 15): "9_15_1o_f" is 9, 41 and 60 over the last 15 minutes. "-" before the first
-- sample, "unknown-api" without the game's function, "unknown-secret" when every read was a secret value.
local _, ns = ...
local PR = ns.PR

-- What is kept, read, left out and which percentiles: the Tome of Formulae's (chapter "How values are measured")
local SPEC = PR.SPEC.measured
local WINDOW = SPEC.minutes * 60         -- seconds kept: 15 minutes
local SAMPLE_EVERY, NET_EVERY, STATS_EVERY = SPEC.every.framerate, SPEC.every.latency, 15
-- While a window of this client shows this player (the Details tab), Min, Avg and Max are
-- worked out every LIVE_STATS seconds and the network read every LIVE_NET
-- (Holger, 9 Dec 2026: "values like fps and latency don't update more than every 30 s when looking at the details
-- panel"): the lease only decides when a change is sent to others, and the own column never asked for a faster update.
-- A latency read that differs from the last one kept is a new sample at once; an unchanged one is kept every NET_EVERY,
-- as before.
local LIVE_STATS, LIVE_NET = 2, 5
local IDLE = SPEC.skip.still             -- seconds without input before a capped framerate counts as background
local OVER_CAP = SPEC.skip.overCap       -- how far above the cap a framerate still counts as capped
local AFTER_LOADING = SPEC.skip.afterLoading     -- seconds after a loading screen whose samples don't count

-- A ring of (time, value): the last cap samples
local function Ring(cap) return { cap = cap, n = 0, t = {}, v = {} } end
local function Push(r, t, v)
    r.n = r.n + 1
    local i = (r.n - 1) % r.cap + 1
    r.t[i], r.v[i] = t, v
end
local fps, net = Ring(WINDOW / SAMPLE_EVERY + 1), Ring(WINDOW / LIVE_NET + 1)

-- Min, Avg and Max of a ring's samples in the last WINDOW seconds (nearest rank: the 5th, 50th and 95th percentile),
-- and the minutes they span; nil when there are none. One buffer, sorted again each time: no garbage.
local buf = {}
local function Percentile(n, p) return buf[math.max(1, math.ceil(p * n / 100))] end
local function Stats(r, now)
    local n, oldest = 0, now
    for i = 1, math.min(r.n, r.cap) do
        if now - r.t[i] <= WINDOW then
            n = n + 1
            buf[n] = r.v[i]
            if r.t[i] < oldest then oldest = r.t[i] end
        end
    end
    for i = n + 1, #buf do buf[i] = nil end
    if n == 0 then return nil end
    table.sort(buf)
    local minutes = math.min(WINDOW / 60, math.max(1, math.ceil((now - oldest) / 60)))
    local p = SPEC.percentile
    return Percentile(n, p.min), Percentile(n, p.avg), Percentile(n, p.max), minutes
end
PR.PerfStats = function(values, now)          -- the tests: Stats over a list of { time, value }
    local r = Ring(#values + 1)
    for _, x in ipairs(values) do Push(r, x[1], x[2]) end
    return Stats(r, now)
end

-- Stats, and when the last 15 minutes hold no sample (the game in the background, AFK or a long loading screen the whole
-- time), the last 15 minutes in which there were some, as of the newest sample: a row that had numbers doesn't fall back
-- to "Not measured yet" (Holger, 13 Dec 2026: the party panel's Framerate said "Not yet" with data there before)
local function KeptStats(r, now)
    local lo, mid, hi, minutes = Stats(r, now)
    if lo or r.n == 0 then return lo, mid, hi, minutes end
    local newest = r.t[(r.n - 1) % r.cap + 1]
    return Stats(r, newest)
end

local B = PR.ToBase36
local function Encode(lo, mid, hi, minutes)
    if not lo then return "-" end
    return B(lo) .. "_" .. B(mid) .. "_" .. B(hi) .. "_" .. B(minutes)
end
PR.EncodePerf = Encode

-- What the read functions return: worked out every STATS_EVERY seconds
local value = { framerate = "-", network = "-" }
local secret = { framerate = false, network = false }     -- the last read was a secret value
local function HasFramerate() return GetFramerate ~= nil end
local function HasNetwork() return GetNetStats ~= nil end
function PR.ReadFramerate()
    if not HasFramerate() then return "unknown-api" end
    if value.framerate == "-" and secret.framerate then return "unknown-secret" end
    return value.framerate
end
function PR.ReadNetwork()
    if not HasNetwork() then return "unknown-api" end
    if value.network == "-" and secret.network then return "unknown-secret" end
    return value.network
end

-- The value as the panel uses it: { known, none (no sample yet), min, avg, max, minutes }
local function Decode(v)
    if v == "unknown" or type(v) ~= "string" then return { known = false } end
    if v == "-" then return { known = true, none = true } end
    local a, b, c, d = v:match("^([0-9a-z]+)_([0-9a-z]+)_([0-9a-z]+)_([0-9a-z]+)$")
    if not a then return { known = false } end
    return { known = true, min = tonumber(a, 36), avg = tonumber(b, 36), max = tonumber(c, 36), minutes = tonumber(d, 36) }
end
PR.DecodeFramerate, PR.DecodeNetwork = Decode, Decode

---------------------------------------------------------------------------
-- Sampling
---------------------------------------------------------------------------
local function CVar(name)
    if C_CVar and C_CVar.GetCVar then return C_CVar.GetCVar(name) end
    if GetCVar then return GetCVar(name) end
    return nil
end
-- The game's background framerate cap, or nil when it is off or unknown
local function BackgroundCap()
    if CVar("useMaxFPSBk") == "0" then return nil end
    return tonumber(CVar("maxFPSBk") or "")
end

local loading, loadedAt = false, -100
local lastActive, cursorX, cursorY = -100, nil, nil
local skipped = { loading = 0, afk = 0, secret = 0, background = 0 }
local lastFps, lastMs
-- Asked for secret first: testing a secret yes or no is an error in the game (away inside a dungeon is one, client 1.60.1)
local function Yes(v) return not PR.Secret(v) and v end
-- The player did something since the last sample: the cursor moved, the character moves, casts or fights
local function Active()
    local x, y
    if GetCursorPosition then x, y = GetCursorPosition() end
    local moved = x ~= nil and cursorX ~= nil and not PR.Secret(x) and (x ~= cursorX or y ~= cursorY)
    if x ~= nil and not PR.Secret(x) then cursorX, cursorY = x, y end
    if moved then return true end
    local speed = GetUnitSpeed and GetUnitSpeed("player")
    if Yes(speed) and speed > 0 then return true end
    if UnitAffectingCombat and Yes(UnitAffectingCombat("player")) then return true end
    if UnitCastingInfo and Yes(UnitCastingInfo("player")) then return true end
    if UnitChannelInfo and Yes(UnitChannelInfo("player")) then return true end
    return false
end

local sampledNet, keptNet = -100, -100
-- Whether a window of this client shows this player now (Core.lua answers: the network layer knows)
local function Live() return PR.Call("PerfLive") == true end
local function Sample()
    local now = GetTime()
    if Active() then lastActive = now end
    if loading or now - loadedAt < AFTER_LOADING then skipped.loading = skipped.loading + 1; return end
    if now - sampledNet >= (Live() and LIVE_NET or NET_EVERY) and HasNetwork() then
        local ms = select(4, GetNetStats())
        -- 0: the game hasn't measured yet; asked again next second, not in 30 s (210-alpha in game, 8 Dec 2026: right
        -- after a login the Network row said "Not measured yet" for half a minute)
        if PR.Secret(ms) then secret.network, sampledNet = true, now
        elseif type(ms) == "number" and ms > 0 then
            local changed = lastMs ~= ms
            secret.network, lastMs, sampledNet = false, ms, now
            if changed or now - keptNet >= NET_EVERY then
                keptNet = now
                Push(net, now, math.floor(ms + 0.5))
            end
        end
    end
    if PR.GameAPI.UnitIsAFK and Yes(PR.GameAPI.UnitIsAFK("player")) then skipped.afk = skipped.afk + 1; return end
    if not HasFramerate() then return end
    local v = GetFramerate()
    if PR.Secret(v) then secret.framerate = true; skipped.secret = skipped.secret + 1; return end
    if type(v) ~= "number" then return end
    secret.framerate, lastFps = false, v
    local cap = BackgroundCap()
    if cap and v <= cap + OVER_CAP and now - lastActive >= IDLE then skipped.background = skipped.background + 1; return end
    Push(fps, now, math.floor(v + 0.5))
end

-- Every STATS_EVERY seconds: Min, Avg and Max again; a change goes into this client's own rows (its own column shows it)
-- and, while a group member's panel shows this player, out within 2 s (PR.OwnRowsChanged); otherwise with the next hello
local function Update()
    local now = GetTime()
    value.framerate = Encode(KeptStats(fps, now))
    value.network = Encode(KeptStats(net, now))
    PR.OwnRowsChanged("framerate", "network")    -- RowSync.lua
end

local sinceStats = 0
local function Tick()
    C_Timer.After(SAMPLE_EVERY, Tick)
    PR.Guard("framerate", Sample)
    sinceStats = sinceStats + SAMPLE_EVERY
    if sinceStats >= (Live() and LIVE_STATS or STATS_EVERY) then
        sinceStats = 0
        PR.Guard("framerate", Update)
    end
end

-- The performance report (the interface's Performance group): the last values read, the background cap, the samples kept and skipped
function PR.PerfReport()
    local kept = 0
    for i = 1, math.min(fps.n, fps.cap) do if GetTime() - fps.t[i] <= WINDOW then kept = kept + 1 end end
    return { fps = lastFps, ms = lastMs, cap = BackgroundCap(), kept = kept, skipped = skipped,
             secretFps = secret.framerate, secretMs = secret.network,
             hasFps = HasFramerate(), hasMs = HasNetwork(), live = Live(), statsEvery = Live() and LIVE_STATS or STATS_EVERY }
end

local f = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "LOADING_SCREEN_ENABLED", "LOADING_SCREEN_DISABLED" }) do
    pcall(f.RegisterEvent, f, e)
end
f:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        C_Timer.After(SAMPLE_EVERY, Tick)
    elseif event == "LOADING_SCREEN_ENABLED" then
        loading = true
    else
        loading, loadedAt = false, GetTime()
    end
end)
