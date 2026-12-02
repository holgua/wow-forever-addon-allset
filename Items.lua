-- AllSet: the one place that defines what players send.
--
-- Each item is one row about a player in the group table: its value and a fingerprint of that value.
-- A player's AllSet reads its own rows from its own client and is the only one that writes them.
-- Every other client keeps the fingerprints it hears and asks for a row only when it shows something
-- (Cache.lua). If something isn't in this table, AllSet doesn't send it.
--   name    the row's name on the wire
--   what    what the row holds, in words
--   read    function() -> the encoded value, read on this client only
--   decode  function(value) -> what the rules and the overlay use
--   inline  true: the value is so short that it travels in place of a fingerprint (answers, hellos and
--           F messages carry "name=value"), so it is never asked for. Only letters, digits, "_" and "-",
--           at most 8 characters
local _, ns = ...
local PR = ns.PR

local function API(name) return (C_AddOns and C_AddOns[name]) or _G[name] end

-- Every installed add-on as "folder:letter", in the game's order: "BugSack:L,Details:O,Questie:V".
-- Letters as PR.ADDON_STATES (L loaded, O disabled, V out of date, D/B dependency missing/disabled,
-- E can't load). Folder names with "," ":" or ";" are left out: they can't be told apart on the wire.
local function ReadAddOns()
    local num, getInfo = API("GetNumAddOns"), API("GetAddOnInfo")
    if not (num and getInfo) then return "" end
    local parts = {}
    for i = 1, num() do
        local folder = getInfo(i)
        if type(folder) == "string" and folder ~= "" and not folder:find("[,:;]") then
            parts[#parts + 1] = folder .. ":" .. PR.AddOnState(folder)
        end
    end
    return table.concat(parts, ",")
end

-- { list = { { folder, letter }, ... }, byName = { [folder:lower()] = letter }, loaded = n }
local function DecodeAddOns(value)
    local list, byName, loaded = {}, {}, 0
    for folder, letter in (value or ""):gmatch("([^,:]+):(%a)") do
        list[#list + 1] = { folder = folder, letter = letter }
        byName[folder:lower()] = letter
        if letter == "L" then loaded = loaded + 1 end
    end
    return { list = list, byName = byName, loaded = loaded }
end

-- Unspent talent points, from the game's talent system: "0", "2", or "unknown" when the game doesn't say.
-- WoW Forever has C_ClassTalents and C_Traits (checked in game on 2 Dec 2026: quantity is the unspent
-- points, maxQuantity is level - 9); it has no GetTalentTabInfo and no UnitCharacterPoints.
local function ReadUnspentTalentPoints()
    local ct, tr = C_ClassTalents, C_Traits
    local config = ct and ct.GetActiveConfigID and ct.GetActiveConfigID()
    local info = config and tr and tr.GetConfigInfo and tr.GetConfigInfo(config)
    if not (info and info.treeIDs and tr.GetTreeCurrencyInfo) then return "unknown" end
    local total, found = 0, false
    for _, treeID in ipairs(info.treeIDs) do
        for _, c in ipairs(tr.GetTreeCurrencyInfo(config, treeID, false) or {}) do
            if type(c.quantity) == "number" and not PR.Secret(c.quantity) then
                total, found = total + c.quantity, true
            end
        end
    end
    return found and tostring(total) or "unknown"
end

PR.ITEMS = {
    { name = "addons", what = "Every installed add-on: folder name and state",
      read = ReadAddOns, decode = DecodeAddOns },
    { name = "unspentTalentPoints", what = "How many talent points are unspent, or unknown", inline = true,
      read = ReadUnspentTalentPoints, decode = function(value) return tonumber(value) end },
}

PR.ITEM_BY_NAME = {}
for _, item in ipairs(PR.ITEMS) do PR.ITEM_BY_NAME[item.name] = item end

-- A 6-character fingerprint of a value: the same value always gives the same fingerprint, on every
-- client and across reloads. Two 32-bit string hashes, 18 bits of each, in 64 safe characters.
local DIGITS = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_"
function PR.Fingerprint(s)
    local h1, h2 = 5381, 0
    for i = 1, #s do
        local c = s:byte(i)
        h1 = (h1 * 33 + c) % 4294967296
        h2 = (c + h2 * 65599) % 4294967296
    end
    local out = {}
    for _, h in ipairs({ h1 % 262144, h2 % 262144 }) do
        for _ = 1, 3 do
            local d = h % 64
            out[#out + 1] = DIGITS:sub(d + 1, d + 1)
            h = (h - d) / 64
        end
    end
    return table.concat(out)
end

-- This client's own rows: { [name] = { value, fp } }, read again when Refresh is called
local own = {}
function PR.OwnRow(name)
    if not own[name] then
        local item = PR.ITEM_BY_NAME[name]
        local value = item.read()
        own[name] = { value = value, fp = item.inline and value or PR.Fingerprint(value) }
    end
    return own[name]
end

-- Read rows again (only this one when a name is given); returns true if a fingerprint changed
function PR.RefreshOwnRows(only)
    local changed = false
    for _, item in ipairs(PR.ITEMS) do
        if not only or only == item.name then
            local before = own[item.name] and own[item.name].fp
            own[item.name] = nil
            if PR.OwnRow(item.name).fp ~= before then changed = true end
        end
    end
    return changed
end

-- The fingerprints field of an answer, hello or F message (Messages.lua): "addons=k7Qx2m", one entry per item
function PR.OwnFingerprints()
    local list = {}
    for i, item in ipairs(PR.ITEMS) do list[i] = { item.name, PR.OwnRow(item.name).fp } end
    return PR.EncodeFingerprints(list)
end
