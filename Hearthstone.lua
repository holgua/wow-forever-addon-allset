-- Layer: game
-- AllSet: where the player's Hearthstone is set and whether it is ready, read on this client and decoded on every
-- other: the hearthstone row (Holger, 9 Dec 2026, refine/more-player-state: the leader sees who can hearth back after
-- the run, and to where). The cooldown travels as the moment it ends in the realm's time (GetServerTime, the same on
-- every client), so the row stays the same while every client counts it down. Schema: Items.lua.
local _, ns = ...
local PR = ns.PR

-- The Hearthstone's item ID
PR.HEARTHSTONE_ID = 6948

-- The realm's clock, the same on every client; the calendar time when the game has none
local function ServerTime()
    if GetServerTime then return GetServerTime() end
    return time and time() or 0
end

local function GetCooldown(id)
    local C = C_Container
    if C and C.GetItemCooldown then return C.GetItemCooldown(id) end
    if GetItemCooldown then return GetItemCooldown(id) end
end
local function Count(id)
    if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(id) end
    if GetItemCount then return GetItemCount(id) end
end

-- The cooldown's end as last read, kept with the start and duration it came from: the same cooldown read again gives
-- the same end, though the realm's clock and the game's own clock tick apart
local last = { start = nil, duration = nil, ends = nil, code = nil }

-- The cooldown part: "0" ready, "-" not in the bags, "?" unknown (secret before any was read), else when it ends in
-- tens of seconds of the realm's time, base 36
local function ReadCooldown()
    local count = Count(PR.HEARTHSTONE_ID)
    if count ~= nil and not PR.Secret(count) and count <= 0 then return "-" end
    local start, duration = GetCooldown(PR.HEARTHSTONE_ID)
    if PR.Secret(start) or PR.Secret(duration) then return last.code or "?" end   -- keeps counting down
    if type(start) ~= "number" or type(duration) ~= "number" then return "?" end
    local code
    if start <= 0 or duration <= 1.5 then
        code = "0"                                       -- no cooldown (or the global one)
    elseif start == last.start and duration == last.duration then
        code = last.code
    else
        local left = start + duration - (GetTime and GetTime() or 0)
        if left <= 0 then code = "0" else code = PR.ToBase36(math.ceil((ServerTime() + left) / 10)) end
    end
    last.start, last.duration, last.code = start, duration, code
    return code
end

-- The hearthstone row: "<cooldown>:<town>", the town as the game names it ("0:Goldshire", "2yz6to:Goldshire"); an
-- empty town while it isn't set; "unknown-api" without GetBindLocation
local function ReadHearthstone()
    if not GetBindLocation then return "unknown-api" end
    local town = GetBindLocation()
    if PR.Secret(town) or type(town) ~= "string" then town = "" end
    return ReadCooldown() .. ":" .. town:gsub("[;,]", " ")
end

-- { known = false }; else { known = true, town (nil when not set), ready (true, false, or nil when the cooldown is
-- unknown), notInBags, endsAt (the realm's time the cooldown ends) }
local function DecodeHearthstone(value)
    local cd, town = (type(value) == "string" and value or ""):match("^([%w%-%?]+):(.*)$")
    if not cd then return { known = false } end
    local out = { known = true, town = town ~= "" and town or nil }
    if cd == "0" then out.ready = true
    elseif cd == "-" then out.notInBags = true
    elseif cd ~= "?" then
        local n = tonumber(cd, 36)
        if n then out.endsAt = n * 10 end
    end
    if out.endsAt == nil and not out.ready and not out.notInBags then out.unknownCooldown = true end
    return out
end

-- The whole minutes left on a decoded Hearthstone's cooldown, rounded up, by the realm's clock now: 0 when ready, nil
-- when not known or not in the bags
function PR.HearthstoneMinutesLeft(h)
    if not (h and h.known) then return nil end
    if h.ready then return 0 end
    if not h.endsAt then return nil end
    return math.max(0, math.ceil((h.endsAt - ServerTime()) / 60))
end

-- The rows this file reads and decodes (PR.ITEMS, Items.lua)
PR.ReadHearthstone, PR.DecodeHearthstone = ReadHearthstone, DecodeHearthstone
