-- Layer: tools
-- AllSet: the character fingerprint (not a row's fingerprint, the one in Items.lua), what `/allset selftest`
-- saves next to its sync report (Holger, 7 Dec 2026: "add all kinds of character fingerprint data to the selftest
-- output"). Everything this client's cache holds about each player, every value whole, so a run pasted from a real
-- group rebuilds those players in the tests (tests/harness.py: character_member, load_character). Facts only, on no
-- screen but the results window's text to copy. A row fetched only when shown (on hover, on click, on open in the sync
-- report) that this client hasn't fetched has only the fingerprint announced. Lines, in the sync report's order of players and then by key:
--   Character/<name> = {guid="Player-...", you=true}
--   Character/<name>/<key> = {source="network", value=..., fp="...", heard="...", unknown="api"}
-- Each value is one Lua table literal on one line: strings quoted with their line breaks and control characters
-- escaped, numbers exact, keys sorted; a value Lua can't write (a function, a cycle) is nil. A field the entry doesn't
-- hold is left out. Times aren't in it: the sync report has the ages. Reads the cache without counting (Players.Uncounted).
local _, ns = ...
local Tests = ns.Tests
local Players, Session = AllSet.Players, AllSet.Session

local ESCAPE = { ["\\"] = "\\\\", ['"'] = '\\"', ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }
local function Quote(s)
    return '"' .. s:gsub('[%c\\"]', function(c) return ESCAPE[c] or ("\\%03d"):format(c:byte()) end) .. '"'
end

-- A number as Lua reads it back to the same number: 19, 0.5, 1/0 for an endless one
local function Number(x)
    if x ~= x then return "0/0" end
    if x == math.huge then return "1/0" end
    if x == -math.huge then return "-1/0" end
    if x == math.floor(x) and math.abs(x) < 2 ^ 53 then return ("%d"):format(x) end
    local s = ("%.14g"):format(x)
    if tonumber(s) ~= x then s = ("%.17g"):format(x) end
    return s
end

local KIND = { boolean = 1, number = 2, string = 3 }
local function Before(a, b)
    local ka, kb = KIND[type(a)] or 4, KIND[type(b)] or 4
    if ka ~= kb then return ka < kb end
    if ka == 1 then return (not a) and b end
    if ka == 4 then return tostring(a) < tostring(b) end
    return a < b
end

local IDENT = "^[%a_][%w_]*$"
local Write
-- A table: its list part first as plain values, then every other key sorted, ["game.level"]= or name=
local function Table(t, out, seen)
    if seen[t] then out[#out + 1] = "nil"; return end
    seen[t] = true
    out[#out + 1] = "{"
    local n, first = #t, true
    for i = 1, n do
        if not first then out[#out + 1] = "," end
        first = false
        Write(t[i], out, seen)
    end
    local keys = {}
    for k in pairs(t) do
        local kt = type(k)
        local inList = kt == "number" and k >= 1 and k <= n and k == math.floor(k)
        if not inList and (kt == "string" or kt == "number" or kt == "boolean") then keys[#keys + 1] = k end
    end
    table.sort(keys, Before)
    for _, k in ipairs(keys) do
        if not first then out[#out + 1] = "," end
        first = false
        if type(k) == "string" and k:match(IDENT) then out[#out + 1] = k .. "="
        elseif type(k) == "string" then out[#out + 1] = "[" .. Quote(k) .. "]="
        elseif type(k) == "number" then out[#out + 1] = "[" .. Number(k) .. "]="
        else out[#out + 1] = "[" .. tostring(k) .. "]=" end
        Write(t[k], out, seen)
    end
    out[#out + 1] = "}"
    seen[t] = nil
end
Write = function(v, out, seen)
    local t = type(v)
    if t == "string" then out[#out + 1] = Quote(v)
    elseif t == "number" then out[#out + 1] = Number(v)
    elseif t == "boolean" then out[#out + 1] = tostring(v)
    elseif t == "table" then Table(v, out, seen)
    else out[#out + 1] = "nil" end
end

-- Any value as one line of Lua that reads back to the same value
function Tests.Literal(v)
    local out = {}
    Write(v, out, {})
    return table.concat(out)
end

local ENTRY = { "source", "value", "fp", "heard", "unknown" }
local function Name(guid)
    local e = Players.Peek(guid, "game.displayName") or Players.Peek(guid, "game.name")
    return e and e.value or guid
end

-- The character fingerprint: a new list of lines, every player the cache holds in the sync report's order (Tests.ReportPlayers)
function Tests.CharacterFingerprint()
    local lines = {}
    Players.Uncounted(function()
        for _, guid in ipairs(Tests.ReportPlayers()) do
            local name = Name(guid)
            lines[#lines + 1] = ("Character/%s = %s"):format(name, Tests.Literal({ guid = guid, you = guid == Session.myGUID }))
            local keys = {}
            for key, e in Players.EachEntry(guid) do
                if e.source or e.heard then keys[#keys + 1] = key end
            end
            table.sort(keys)
            for _, key in ipairs(keys) do
                local e, entry = Players.Peek(guid, key), {}
                for _, f in ipairs(ENTRY) do entry[f] = e[f] end
                lines[#lines + 1] = ("Character/%s/%s = %s"):format(name, key, Tests.Literal(entry))
            end
        end
    end)
    return lines
end
