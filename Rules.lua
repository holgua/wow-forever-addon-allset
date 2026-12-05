-- AllSet: the rules, and the one place that defines the rules AllSet ships with.
--
-- AllSet works in layers. Retrieving: each player's AllSet reads its own client and reports it
-- (Items.lua defines what, Comm.lua sends it); the leader's client reads what the game shows about anyone
-- (Game.lua). State: everything is written into the cache (Cache.lua) and read only from there (PR.Get,
-- PR.Row, PR.State). Rules: this file. A rule reads the cache and returns a violation or nothing, calculated
-- on every call and never stored; it never reads the game, sends a message or decides how anything looks.
-- Display: badges and chat lines show the state with the violations on top; the panel shows the state only.
local _, ns = ...
local PR = ns.PR

-- The rules AllSet ships with, in the order their violations are shown.
--   name      what the rule is called in code and tests
--   always    on for everyone, can't be switched off
--   uses      the reported data the rule reads
--   settings  the defaults; a leader's own changes are saved (Settings.lua) and override them
--   check     function(guid, settings) -> a violation table, or nil when the player passes. It reads the
--             player's values in the cache only (PR.Get, PR.Row, PR.RowStatus)
PR.DEFAULT_RULES = {
    { name = "has-allset", always = true,
      check = function(guid)
          if PR.Get(guid, "allset.state") == "no" then return { rule = "has-allset" } end
      end },
    { name = "required-addons", uses = "addons",
      -- Pawn and Questie until a leader changes the list (Holger's pick C, 4 Dec 2026: the add-ons a new or returning
      -- player needs most; they fill the Required bar in the details panel's AddOns group, and a player without them is not ready)
      settings = { required = { "Pawn", "Questie" } },
      check = function(guid, settings)
          local problems = PR.AddOnProblems(guid, settings.required)
          if problems and #problems > 0 then return { rule = "required-addons", problems = problems } end
      end },
    { name = "unspent-talent-points", uses = "unspentTalentPoints",
      settings = { enabled = true },     -- on: any unspent talent point makes a player not ready
      check = function(guid, settings)
          if not settings.enabled then return nil end
          local points = PR.Row(guid, "unspentTalentPoints")
          if points and points > 0 then return { rule = "unspent-talent-points", points = points } end
      end },
    { name = "durability", uses = "equipment",
      settings = { enabled = true, min = 30 },   -- on: an equipped item below 30% durability makes a player not ready
      check = function(guid, settings)
          if not settings.enabled then return nil end
          local row = PR.Row(guid, "equipment")
          local low = row and row.lowest and row.lowest.durability
          if low and low[1] * 100 < settings.min * low[2] then
              return { rule = "durability", slot = row.lowest.name, percent = PR.Percent(low[1], low[2]),
                       broken = row.broken, min = settings.min }
          end
      end },
    { name = "reagents", uses = "reagents",
      settings = { enabled = true },     -- on: a Hunter, Warlock, Shaman or Druid who carries none of their reagent
      check = function(guid, settings)
          if not settings.enabled then return nil end
          local def = PR.REAGENTS[PR.Get(guid, "game.classFile") or ""]
          local row = def and PR.Row(guid, "reagents")
          if row and row.learned and row.count == 0 then return { rule = "reagents", label = def.label } end
      end },
}

local BY_NAME = {}
for _, r in ipairs(PR.DEFAULT_RULES) do BY_NAME[r.name] = r end
local current = {}          -- [rule name] = the settings table handed to check, reused (no garbage per call)

-- The leader's settings for a rule: their saved changes (Settings.lua), else the defaults. No command changes them
-- since 4 Dec 2026 (a config UI will). Saved: rules switched off (rulesOff), the lowest durability (durabilityMin),
-- the required add-ons as changes to the default list (requiredAdded, requiredRemoved: a new default reaches every
-- leader who didn't take it out).
local requiredList, requiredFor = {}, nil
local function RequiredList(defaults)
    if requiredFor == PR.settingsStamp then return requiredList end
    requiredFor = PR.settingsStamp
    for i = #requiredList, 1, -1 do requiredList[i] = nil end
    local out = {}
    for _, n in ipairs(PR.Setting("requiredRemoved") or {}) do out[n] = true end
    for _, n in ipairs(defaults) do
        if not out[n] then out[n] = true; requiredList[#requiredList + 1] = n end
    end
    for _, n in ipairs(PR.Setting("requiredAdded") or {}) do
        if not out[n] then out[n] = true; requiredList[#requiredList + 1] = n end
    end
    return requiredList
end

function PR.RuleSettings(name)
    local rule = BY_NAME[name]
    if not rule or not rule.settings then return nil end
    if rule.settings.enabled ~= nil then
        current[name] = current[name] or {}
        local off = PR.Setting("rulesOff")
        current[name].enabled = not (off and off[name])
        if rule.settings.min then current[name].min = PR.Setting("durabilityMin") end
        return current[name]
    end
    if name == "required-addons" then
        current[name] = current[name] or {}
        current[name].required = RequiredList(rule.settings.required)
        return current[name]
    end
    return rule.settings
end

-- A rule's default setting (Settings.lua reads the durability minimum's from here)
function PR.RuleDefault(name, setting)
    local rule = BY_NAME[name]
    return rule and rule.settings and rule.settings[setting]
end

-- Save the required list (folder names) as changes to the defaults
function PR.SaveRequired(names)
    local defaults, want, isDefault = BY_NAME["required-addons"].settings.required, {}, {}
    for _, n in ipairs(names) do want[n] = true end
    local added, removed = {}, {}
    for _, n in ipairs(defaults) do
        isDefault[n] = true
        if not want[n] then removed[#removed + 1] = n end
    end
    for _, n in ipairs(names) do if not isDefault[n] then added[#added + 1] = n end end
    PR.SetSetting("requiredAdded", added)
    PR.SetSetting("requiredRemoved", removed)
end

-- Switch a rule that has an "enabled" setting on or off for this leader (saved)
function PR.SetRuleEnabled(name, on)
    local off = {}
    for k in pairs(PR.Setting("rulesOff") or {}) do off[k] = true end
    off[name] = (not on) or nil
    PR.SetSetting("rulesOff", off)
    if PR.Changed then PR.Changed() end
end

function PR.RuleEnabled(name) return PR.RuleSettings(name).enabled end

-- Set the lowest durability the durability rule allows, 1 to 100 % (saved only when it isn't the default)
function PR.SetDurabilityMin(percent)
    PR.SetSetting("durabilityMin", percent)
    if PR.Changed then PR.Changed() end
end

-- "18%": a share of a whole, rounded, but never 0% while something is left or 100% while something is missing
function PR.Percent(part, total)
    if total <= 0 then return 0 end
    local pct = math.floor(part * 100 / total + 0.5)
    if part > 0 and pct == 0 then pct = 1 elseif part < total and pct == 100 then pct = 99 end
    return pct
end

-- The required add-ons list (folder names), as the leader set it
function PR.Required() return PR.RuleSettings("required-addons").required end

---------------------------------------------------------------------------
-- Required add-ons: which add-ons fail for one player
---------------------------------------------------------------------------
-- The required add-ons that fail for this player, in list order: { { name, letter }, ... }.
-- An add-on that isn't in the player's row is missing (M). nil while no row is held (the last one held counts while
-- a newer one is on its way).
function PR.AddOnProblems(guid, required)
    if #required == 0 then return nil end
    local status = PR.RowStatus(guid, "addons")
    if status == "older" then return { { name = "Required add-ons", letter = "U" } } end
    if status == "newer" then return { { name = "Required add-ons", letter = "N" } } end
    local row = PR.Row(guid, "addons")
    if not row then return nil end
    local out = {}
    for _, name in ipairs(required) do
        local letter = row.byName[name:lower()] or "M"
        if letter ~= "L" then out[#out + 1] = { name = name, letter = letter } end
    end
    return out
end

---------------------------------------------------------------------------
-- Applying the rules
---------------------------------------------------------------------------
-- The violation of one rule for this player, or nil
function PR.Violation(guid, name)
    local rule = BY_NAME[name]
    if not rule then return nil end
    return rule.check(guid, PR.RuleSettings(name))
end

-- Whether this player breaks any rule other than has-allset (makes no garbage: badges ask for 40 players)
function PR.NotReady(guid)
    for _, rule in ipairs(PR.DEFAULT_RULES) do
        if not rule.always and rule.check(guid, PR.RuleSettings(rule.name)) then return true end
    end
    return false
end

-- Every violation for this player, in rule order (an empty table when the player passes)
function PR.Violations(guid)
    local out = {}
    for _, rule in ipairs(PR.DEFAULT_RULES) do
        local v = rule.check(guid, PR.RuleSettings(rule.name))
        if v then out[#out + 1] = v end
    end
    return out
end
