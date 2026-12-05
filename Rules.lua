-- AllSet: the rules, and the one place that defines the rules AllSet ships with.
--
-- AllSet works in layers. Retrieving: each player's AllSet reads its own client and reports it
-- (Items.lua defines what, Comm.lua sends it); the leader's client reads what the game shows about anyone
-- (Game.lua). State: everything is written into the cache (Cache.lua) and read only from there (PR.Get,
-- PR.Row, PR.State). Rules: this file. A rule reads the cache and returns a violation or nothing, calculated
-- on every call and never stored; it never reads the game, sends a message or decides how anything looks.
-- Display: chat lines show the state with the violations on top; the panel shows the state only.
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
    -- Condition (Holger, 5 Dec 2026, his answer to the details panel review: "Condition over Durability"; the lowest
    -- item's durability until then): a player is not ready when the whole character's Condition is red, the same
    -- Condition the details panel shows (PR.WearTotals, Wear.lua: wear & tear from durability, age and the empty slots to
    -- fill). Red is wear & tear above the red limit, 100% minus min (30% unless the leader set another), so Condition
    -- below min. Still called "durability" in code and in the saved settings (durabilityMin, rulesOff).
    { name = "durability", uses = "equipment",
      settings = { enabled = true, min = 30 },   -- on: Condition below 30% makes a player not ready
      check = function(guid, settings)
          if not settings.enabled then return nil end
          local t = PR.WearTotals and PR.WearTotals(guid)
          local total = t and t.total
          if total and total > math.max(PR.WEAR_WARN or 50, 100 - settings.min) then
              local left = 100 - math.ceil(total - 1e-9)
              return { rule = "durability", condition = left > 0 and left or 0, min = settings.min }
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
    PR.RulesChanged()
end

function PR.RuleEnabled(name) return PR.RuleSettings(name).enabled end

-- Set the lowest durability the durability rule allows, 1 to 100 % (saved only when it isn't the default)
function PR.SetDurabilityMin(percent)
    PR.SetSetting("durabilityMin", percent)
    PR.RulesChanged()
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
-- The one required add-ons check, for the rule and the details panel (they each wrote it before).
-- PR.RequiredStatus(guid, out) fills `out` (a new table without one; pass the same one again to make no garbage) from
-- the player's `addons` row: out[1..n] = { name, letter }, AllSet first (out[1].allset), then the leader's list in its
-- order without repeats; out.n = how many; out.have = how many are loaded (letter "L"); out.row = the row (nil while
-- none is held: the last one held counts while a newer one is on its way); out.state = the row's status, "older" or
-- "newer" for an AllSet whose rows can't be read, else nil. An add-on that isn't in the row is missing (letter "M").
local function AddRequired(out, row, n, name, allset)
    local l = name:lower()
    for i = 1, n do if out[i].key == l then return n end end
    n = n + 1
    local e = out[n]
    if not e then e = {}; out[n] = e end
    e.name, e.key, e.letter, e.allset, e.group = name, l, row.byName[l] or "M", allset, nil
    return n
end
function PR.RequiredStatus(guid, out)
    out = out or {}
    local status = PR.RowStatus(guid, "addons")
    out.state = (status == "older" or status == "newer") and status or nil
    local row = PR.Row(guid, "addons")
    out.row, out.have, out.n = row, 0, 0
    if not row then return out end
    local n = AddRequired(out, row, 0, "AllSet", true)
    for _, name in ipairs(PR.Required()) do n = AddRequired(out, row, n, name, nil) end
    for i = n + 1, #out do out[i] = nil end
    local have = 0
    for i = 1, n do if out[i].letter == "L" then have = have + 1 end end
    out.n, out.have = n, have
    return out
end

-- The required add-ons that fail for this player, in list order: { { name, letter }, ... }; AllSet is the has-allset
-- rule's. nil while no row is held, or with nothing on the list. None failing: one shared empty list, never changed, so
-- that a player who passes costs no garbage (the badges ask for every group member on every change)
local status_scratch = {}
local NONE = {}
function PR.AddOnProblems(guid, required)
    if #required == 0 then return nil end
    local st = PR.RequiredStatus(guid, status_scratch)
    if st.state == "older" then return { { name = "Required add-ons", letter = "U" } } end
    if st.state == "newer" then return { { name = "Required add-ons", letter = "N" } } end
    if not st.row then return nil end
    local out
    for i = 1, st.n do
        local e = st[i]
        if not e.allset and e.letter ~= "L" then
            out = out or {}
            out[#out + 1] = { name = e.name, letter = e.letter }
        end
    end
    return out or NONE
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

-- Whether this player breaks any rule other than has-allset (makes no garbage: a raid check asks for 40 players)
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

-- Weapon skills: meaning the panel and the self-test read from a decoded weaponSkills row and GameData.lua's tables
-- A class's weapons (PR.WEAPON_CLASSES) against a decoded weaponSkills row: how many it knows, how many the class
-- can use, and the ones it lacks in PR.WEAPON_SKILLS' order. nil for a class AllSet has no list for.
function PR.WeaponSkillCounts(classFile, row)
    local list = PR.WEAPON_CLASSES[classFile or ""]
    if not (list and row and row.known) then return nil end
    local have, missing = 0, {}
    for _, w in ipairs(PR.WEAPON_SKILLS) do
        for _, code in ipairs(list) do
            if code == w.code then
                if row.skills[code] then have = have + 1 else missing[#missing + 1] = w end
            end
        end
    end
    return have, #list, missing
end
-- Where to learn the missing weapons (a list from PR.WeaponSkillCounts): the fewest weapon masters of the faction,
-- the one who teaches the most of them first (ties: PR.WEAPON_MASTERS' order), each { master, skills } in
-- PR.WEAPON_SKILLS' order; a weapon no master of the faction teaches (Wands) in a last entry without a master.
-- Without a known faction, one entry without a master.
function PR.WeaponRoute(missing, faction)
    local masters = PR.WEAPON_MASTERS[faction or ""] or {}
    local left = {}
    for _, w in ipairs(missing) do left[w.code] = w end
    local route = {}
    while true do
        local best, bestN = nil, 0
        for _, m in ipairs(masters) do
            local n = 0
            for _, code in ipairs(m.teaches) do if left[code] then n = n + 1 end end
            if n > bestN then best, bestN = m, n end
        end
        if not best then break end
        local skills = {}
        for _, w in ipairs(missing) do
            for _, code in ipairs(best.teaches) do
                if code == w.code and left[code] then skills[#skills + 1] = w; left[code] = nil end
            end
        end
        route[#route + 1] = { master = best, skills = skills }
    end
    local rest = {}
    for _, w in ipairs(missing) do if left[w.code] then rest[#rest + 1] = w end end
    if #rest > 0 then route[#route + 1] = { skills = rest } end
    return route
end
