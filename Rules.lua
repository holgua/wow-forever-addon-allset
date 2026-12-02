-- AllSet: the rules, and the one place that defines the rules AllSet ships with.
--
-- AllSet works in layers. Retrieving: each player's AllSet reads its own client and reports it
-- (Items.lua defines what, Comm.lua sends it); the leader's client reads what the game shows about anyone
-- (Core.lua). State: what was reported, kept per player (PR.players, the group table in Cache.lua, PR.State). Rules: this file. A rule reads a
-- player's state and returns a violation or nothing; it never reads the game, sends a message or
-- decides how anything looks. Display: badges, the overlay and chat lines show the state, and the
-- violations on top of it.
local _, ns = ...
local PR = ns.PR

-- The rules AllSet ships with, in the order their violations are shown.
--   name      what the rule is called in code and tests
--   always    on for everyone, can't be switched off
--   uses      the reported data the rule reads
--   settings  the defaults; a leader's own changes are saved in AllSetDB and override them
--   check     function(guid, settings) -> a violation table, or nil when the player passes. It reads the
--             player's state only (PR.players, PR.Row, PR.RowStatus)
PR.DEFAULT_RULES = {
    { name = "has-allset", always = true,
      check = function(guid)
          local p = PR.players[guid]
          if p and p.allset == "no" then return { rule = "has-allset" } end
      end },
    { name = "required-addons", uses = "addons",
      settings = { required = {} },     -- empty: nothing is required until a leader adds an add-on
      check = function(guid, settings)
          local problems = PR.AddOnProblems(guid, settings.required)
          if problems and #problems > 0 then return { rule = "required-addons", problems = problems } end
      end },
}

local BY_NAME = {}
for _, r in ipairs(PR.DEFAULT_RULES) do BY_NAME[r.name] = r end
local current = {}          -- [rule name] = the settings table handed to check, reused (no garbage per call)

-- The leader's settings for a rule: their saved overrides, else a copy of the defaults
function PR.RuleSettings(name)
    local rule = BY_NAME[name]
    if not rule or not rule.settings then return nil end
    PR.db = PR.db or {}
    if name == "required-addons" then
        if not PR.db.required then
            PR.db.required = {}
            for i, n in ipairs(rule.settings.required) do PR.db.required[i] = n end
        end
        current[name] = current[name] or {}
        current[name].required = PR.db.required
        return current[name]
    end
    return rule.settings
end

-- The required add-ons list (folder names), as the leader set it
function PR.Required() return PR.RuleSettings("required-addons").required end

---------------------------------------------------------------------------
-- Required add-ons: which add-ons fail for one player
---------------------------------------------------------------------------
-- The required add-ons that fail for this player, in list order: { { name, letter }, ... }.
-- An add-on that isn't in the player's row is missing (M). nil while their row isn't here.
function PR.AddOnProblems(guid, required)
    if #required == 0 then return nil end
    local status = PR.RowStatus(guid, "addons")
    if status == "older" then return { { name = "Required add-ons", letter = "U" } } end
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

-- Every violation for this player, in rule order (an empty table when the player passes)
function PR.Violations(guid)
    local out = {}
    for _, rule in ipairs(PR.DEFAULT_RULES) do
        local v = rule.check(guid, PR.RuleSettings(rule.name))
        if v then out[#out + 1] = v end
    end
    return out
end
