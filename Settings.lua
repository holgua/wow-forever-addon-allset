-- Layer: shared
-- AllSet: the saved file (AllSetDB). The one place that defines what AllSet saves (PR.SETTINGS) and the only file that
-- reads or writes AllSetDB. Every other file reads a setting with PR.Setting and changes one with PR.SetSetting.
--
-- The saved file is treated like a message from another AllSet: it is checked against PR.SETTINGS before anything
-- trusts it (Holger, 5 Dec 2026: "never makes a user run into errors, and can always fall back to the latest
-- defaults"). Plan: https://claude.ai/artifact/3MixCYavfcs6UEFqrCxpSw
--
--   AllSetDB = { format = 1, settings = { ... }, window = { ... }, memory = { ... } }
--   settings  the leader's choices: converted by a step when the format changes (from 1.0 on)
--   window    where things are (the windows' places, the minimap button's angle): dropped when the format
--             changes
--   memory    game data AllSet keeps (class trainer visits, the last quests turned in): dropped when the format changes, a visit after
--             TRAINER_KEEP_DAYS
--
-- On load (PR.LoadSettings): every key is checked by its kind; one that fails is dropped and its default applies. A
-- value equal to its default is never kept, so a new default reaches everyone who didn't change it. The file:
--   not a table             start empty
--   the current format      checked key by key
--   older or no format      before 1.0, start on the defaults (no old settings are kept until the first stable
--                           version); from 1.0, PR.SETTINGS_STEPS convert it one format at a time
--   a newer format          checked key by key, read-only: the file stays as the game loaded it
--   any error on the way    the defaults, read-only
-- Read-only: changes last until logout, the file isn't touched (a newer or fixed AllSet can still use it).
-- In normal mode the checked copy becomes AllSetDB, so the file only ever holds checked values.
local _, ns = ...
local PR = ns.PR

PR.SETTINGS_FORMAT = 1
PR.TRAINER_KEEP_DAYS = 90
-- Steps from 1.0 on: [n] = function(file) that turns a file of format n - 1 into format n, in place on a copy, safe to
-- run twice. Before 1.0 there are none: an older file starts on the defaults.
PR.SETTINGS_STEPS = {}

---------------------------------------------------------------------------
-- The kinds: each check returns the value to keep, or nil when it fails
---------------------------------------------------------------------------
local function Finite(v) return type(v) == "number" and v == v and v > -math.huge and v < math.huge end

local CHECK = {}
-- a number from min to max
function CHECK.number(v, def)
    if Finite(v) and v >= def.min and v <= def.max then return v end
end
-- a whole number from min to max
function CHECK.int(v, def)
    if CHECK.number(v, def) and v == math.floor(v) then return v end
end
-- true, or nothing
function CHECK.flag(v) if v == true then return true end end
-- true or false (a setting whose default is true keeps only false)
function CHECK.bool(v) if v == true or v == false then return v end end
-- the party panel's focus: "me", "none" or a player's GUID ("Player-1-0A2B3C4D")
function CHECK.focus(v)
    if v == "me" or v == "none" then return v end
    if type(v) == "string" and #v <= 100 and v:match("^Player%-[%w%-]+$") then return v end
end
-- A keyed table, checked entry by entry: { [string key] = what keep(value) returns }, an entry left out where it
-- returns nil (false is a value of its own) or where def.known, if the setting has one, refuses its key; nil when
-- nothing is kept
local function Keyed(v, def, keep)
    if type(v) ~= "table" then return nil end
    local out
    for k, x in pairs(v) do
        local kept
        if type(k) == "string" then kept = keep(x) end
        if kept ~= nil and (not def.known or def.known(k)) then
            out = out or {}
            out[k] = kept
        end
    end
    return out
end

-- { [name] = true } of names def.known accepts; unknown names dropped
function CHECK.names(v, def)
    return Keyed(v, def, CHECK.flag)
end
-- { [name] = true | false } of names def.known accepts, each switched on or off (unknown names dropped): unlike a names
-- setting, all off is a value of its own, kept
function CHECK.switches(v, def)
    return Keyed(v, def, CHECK.bool)
end
-- a list of add-on folder names, without repeats
function CHECK.list(v)
    if type(v) ~= "table" then return nil end
    local out, seen = {}, {}
    for _, x in ipairs(v) do
        if type(x) == "string" and x ~= "" and #x <= 100 and not seen[x] then
            seen[x] = true
            out[#out + 1] = x
        end
    end
    return out[1] and out or nil
end
-- a window's top left corner on the screen: { x, y }
function CHECK.point(v)
    if type(v) == "table" and Finite(v.x) and Finite(v.y) and math.abs(v.x) < 100000 and math.abs(v.y) < 100000 then
        return { x = v.x, y = v.y }
    end
end
-- { [GUID] = visit }: the class trainer visits, each { at, level, spells = { { name, rank, level, cost, icon, higher, id } } }
local function Spell(s)
    if type(s) ~= "table" or type(s.name) ~= "string" then return nil end
    return { name = s.name, rank = type(s.rank) == "string" and s.rank or nil,
             level = Finite(s.level) and s.level or 0, cost = Finite(s.cost) and s.cost or 0,
             icon = Finite(s.icon) and s.icon or nil, higher = s.higher == true or nil,
             id = Finite(s.id) and s.id > 0 and s.id or nil }
end
function CHECK.visits(v, def)
    local now, keep = def.now and def.now() or nil, PR.TRAINER_KEEP_DAYS * 86400
    return Keyed(v, def, function(visit)
        if type(visit) == "table" and Finite(visit.at) and Finite(visit.level) and type(visit.spells) == "table"
            and not (now and now - visit.at > keep) then
            local spells = {}
            for _, s in ipairs(visit.spells) do spells[#spells + 1] = Spell(s) end
            return { at = visit.at, level = visit.level, spells = spells }
        end
    end)
end

-- { [GUID] = { { id, level, at } } }: the quests each character turned in, the latest first, at most
-- PR.RECENT_TURN_INS (GameData.lua); a quest without a whole ID or time dropped
function CHECK.turnins(v, def)
    return Keyed(v, def, function(list)
        if type(list) ~= "table" then return nil end
        local keep = {}
        for _, q in ipairs(list) do
            if #keep >= PR.RECENT_TURN_INS then break end
            if type(q) == "table" and Finite(q.id) and q.id > 0 and q.id == math.floor(q.id) and Finite(q.at) then
                keep[#keep + 1] = { id = q.id, at = q.at, level = Finite(q.level) and q.level or nil }
            end
        end
        return keep[1] and keep or nil
    end)
end

-- { [GUID] = { at, shown, total } }: the mailbox at each character's last visit (Mail.lua): how many mails it showed
-- and how many it held; a visit without whole counts dropped
function CHECK.mailbox(v, def)
    return Keyed(v, def, function(m)
        if type(m) == "table" and Finite(m.at) and Finite(m.shown) and Finite(m.total) and m.shown >= 0
            and m.total >= m.shown and m.shown == math.floor(m.shown) and m.total == math.floor(m.total) then
            return { at = m.at, shown = m.shown, total = m.total }
        end
    end)
end

---------------------------------------------------------------------------
-- What AllSet saves. key: its name in its part of the file; default: a value or a function (read when asked, so it
-- can come from the file that owns it); nil means none. The file that owns a setting's meaning hands over its default
-- and what a names setting knows (PR.SettingFrom: the rules, Rules.lua); this file names no file above it.
---------------------------------------------------------------------------
local function Now() return time and time() or nil end

PR.SETTINGS = {
    { key = "rulesOff", part = "settings", kind = "names" },          -- rules switched off (known: Rules.lua)
    { key = "durabilityMin", part = "settings", kind = "int", min = 1, max = 100 },  -- the durability rule's minimum, %
                                                                                      -- (its default: Rules.lua)
    { key = "requiredAdded", part = "settings", kind = "list" },      -- required add-ons added to the defaults
    { key = "requiredRemoved", part = "settings", kind = "list" },    -- default required add-ons taken out
    { key = "characterButton", part = "settings", kind = "flag" },    -- the button on the character sheet
    { key = "minimapHidden", part = "settings", kind = "flag" },      -- the minimap button hidden
    { key = "minimapAngle", part = "window", kind = "number", min = 0, max = 360, default = 225 },
    { key = "detailsPos", part = "window", kind = "point" },
    { key = "changelogPos", part = "window", kind = "point" },
    { key = "partyPanelPos", part = "window", kind = "point" },
    { key = "dungeonFolded", part = "window", kind = "names" },        -- the Dungeons tab's folded level bands (known:
                                                                       -- DungeonPanel.lua); none folded at first
    { key = "partyFolded", part = "window", kind = "names" },          -- the party panel's folded categories (known:
                                                                       -- PartyPanel.lua); none folded at first
    { key = "partyFocus", part = "window", kind = "focus", default = "me" },  -- the party panel's focused player:
                                                                       -- "me", "none" or a GUID (PartyLayout.lua)
    { key = "questFilters", part = "settings", kind = "switches" },    -- the party panel's quest filters, each on or
                                                                       -- off (known and default: Checks.lua)
    { key = "motion", part = "settings", kind = "bool", default = true },  -- values move to their new state (Motion.lua);
                                                                            -- false: every change snaps
    { key = "trainer", part = "memory", kind = "visits", now = Now },  -- class trainer visits by character GUID
    { key = "turnedIn", part = "memory", kind = "turnins" },          -- the last quests turned in, by character GUID
    { key = "mailbox", part = "memory", kind = "mailbox" },           -- the mailbox at the last visit, by character GUID
}
local BY_KEY = {}
for _, def in ipairs(PR.SETTINGS) do BY_KEY[def.key] = def end

-- The file that owns a setting's meaning hands over what this file can't know: default (a value or a function) and
-- known (a names setting: which names it accepts). Called at load, before the saved file is read.
function PR.SettingFrom(key, fields)
    local def = BY_KEY[key]
    for k, v in pairs(fields) do def[k] = v end
end

local function Default(def)
    if type(def.default) == "function" then return def.default() end
    return def.default
end

---------------------------------------------------------------------------
-- The file as AllSet holds it
---------------------------------------------------------------------------
local function Empty()
    return { format = PR.SETTINGS_FORMAT, settings = {}, window = {}, memory = {} }
end
local file = Empty()
PR.settingsMode = "normal"      -- "normal" | "read-only"
PR.settingsLoad = "not loaded"  -- how the file was found: "as saved", "started empty", "older format", ...
PR.settingsDropped = {}         -- [key] = why it was dropped on load
PR.settingsStamp = 0            -- one more with every change, for what is worked out from settings (the required list)

-- The checked copy of a file: only keys that pass, none equal to their default
local function Decode(raw, dropped)
    local out = Empty()
    for _, def in ipairs(PR.SETTINGS) do
        local part = raw[def.part]
        local v
        if type(part) == "table" then v = part[def.key] end
        if v ~= nil then
            local clean = CHECK[def.kind](v, def)
            if clean == nil then dropped[def.key] = "wrong type or out of range"
            elseif clean ~= Default(def) then out[def.part][def.key] = clean end
        end
    end
    return out
end

local function Copy(t)
    if type(t) ~= "table" then return t end
    local c = {}
    for k, v in pairs(t) do c[k] = Copy(v) end
    return c
end

-- Load the file the game handed over (AllSetDB). Never raises an error.
function PR.LoadSettings()
    local raw = AllSetDB
    local dropped = {}
    local ok, err = pcall(function()
        if type(raw) ~= "table" then
            file, PR.settingsMode = Empty(), "normal"
            PR.settingsLoad = raw == nil and "started empty" or "not a table, started empty"
            return
        end
        local fmt = raw.format
        if fmt == PR.SETTINGS_FORMAT then
            file, PR.settingsMode, PR.settingsLoad = Decode(raw, dropped), "normal", "as saved"
        elseif type(fmt) == "number" and fmt > PR.SETTINGS_FORMAT then
            file, PR.settingsMode = Decode(raw, dropped), "read-only"
            PR.settingsLoad = ("made by a newer AllSet (format %d)"):format(fmt)
        else
            -- Older or no format: the steps, one format at a time, on a copy; none for a format before the first
            local from = type(fmt) == "number" and fmt >= 1 and fmt == math.floor(fmt) and fmt or 0
            local copy = Copy(raw)
            for n = from + 1, PR.SETTINGS_FORMAT do
                local step = PR.SETTINGS_STEPS[n]
                if not step then copy = nil; break end
                step(copy)
                copy.format = n
            end
            if copy then
                file, PR.settingsLoad = Decode(copy, dropped), ("converted from format %d"):format(from)
            else
                file, PR.settingsLoad = Empty(), "older format, started on the defaults"
            end
            PR.settingsMode = "normal"
        end
    end)
    if not ok then
        file, PR.settingsMode, dropped = Empty(), "read-only", {}
        PR.settingsLoad = "error, started on the defaults: " .. tostring(err)
    end
    PR.settingsDropped = dropped
    PR.settingsLoaded = true
    if PR.settingsMode == "normal" then AllSetDB = file end
    PR.settingsStamp = PR.settingsStamp + 1
end

-- A setting: the saved value if there is one, else its default. Tables handed out are AllSet's own: never change one,
-- hand a new one to PR.SetSetting. An undefined key raises an error (a test finds it; no player can cause one).
function PR.Setting(key)
    local def = BY_KEY[key]
    if not def then error("AllSet: no setting " .. tostring(key)) end
    local v = file[def.part][key]
    if v == nil then return Default(def) end
    return v
end

-- Where a setting comes from: "saved" or "default"
function PR.SettingSource(key)
    local def = BY_KEY[key]
    return def and file[def.part][key] ~= nil and "saved" or "default"
end

-- Change a setting. A value that fails its check changes nothing (returns false); nil or the default removes the
-- saved one.
function PR.SetSetting(key, value)
    local def = BY_KEY[key]
    if not def then error("AllSet: no setting " .. tostring(key)) end
    local clean
    if value ~= nil then
        clean = CHECK[def.kind](value, def)
        if clean == nil then
            if not (type(value) == "table" and next(value) == nil) then return false end   -- {}: nothing to keep
        elseif clean == Default(def) then
            clean = nil
        end
    end
    file[def.part][key] = clean
    PR.settingsStamp = PR.settingsStamp + 1
    return true
end

-- A setting kept by character GUID: this character's entry, nil when none or while the game hasn't said who this
-- player is
function PR.OwnSetting(key)
    local all = PR.Setting(key)
    return all and PR.myGUID and all[PR.myGUID] or nil
end
-- Change this character's entry, the other characters' kept: returns what PR.SetSetting returns
function PR.SetOwnSetting(key, value)
    local all = {}
    for guid, v in pairs(PR.Setting(key) or {}) do all[guid] = v end
    all[PR.myGUID] = value
    return PR.SetSetting(key, all)
end
