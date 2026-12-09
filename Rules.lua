-- Layer: rules
-- AllSet: the rules, and the one place that defines the rules AllSet ships with.
--
-- AllSet works in layers. Retrieving: each player's AllSet reads its own client and reports it
-- (Items.lua defines what, Comm.lua sends it); the leader's client reads what the game shows about anyone
-- (Game.lua). State: everything is written into the cache (Cache.lua) and read only from there (PR.Get,
-- PR.Row, PR.State). Rules: this file. A rule reads the cache and returns a violation or nothing, calculated
-- on every call and never stored; it never reads the game, sends a message or decides how anything looks.
-- Display: the badge and the panel show the state.
local _, ns = ...
local PR = ns.PR

-- The rules AllSet ships with.
--   name      what the rule is called in code, tests and the saved settings (rulesOff)
--   grade     the check it belongs to (Checks.lua, PR.CHECKS' id); its violations show in the checks' order
--   always    on for everyone, can't be switched off
--   uses      the reported row the rule reads
--   settings  the defaults; a leader's own changes are saved (Settings.lua) and override them
--   check     function(guid, settings) -> a violation table, or nil when the player passes. It reads the
--             player's values in the cache only (PR.Get, PR.Row, PR.RowStatus)
--
-- Red means not ready, and not ready means red (Holger, 7 Dec 2026: "take the current panel colors as the truth",
-- then "combine red and not ready at the rules layer, so that they don't drift apart again"; mockups:
-- /mnt/project-files/not-ready/). A rule breaks exactly when its check (Checks.lua, the one place that judges) is red,
-- and a check can only be red while a rule that is on belongs to it: Checks.lua takes this list as the one map between
-- them and turns a red grade with no rule, or with its rule switched off, orange. So every red value on the details
-- panel is a reason the player is not ready, and every reason is red there. Before, four rules broke and every other
-- red value only lowered the score. A rule here only says what the red value means (the violation's
-- numbers); without grades no check is red, and no rule breaks.
local function Red(guid, id) return PR.CheckGrade and PR.CheckGrade(guid, id) == "bad" end
local function On(s) return s.enabled ~= false end

-- A count below the red edge of its kind (Grades.lua): food, drinks and pet food below 5, potions at none
local function Supply(name, grade, label, kind, count)
    return { name = name, grade = grade, uses = "food", settings = { enabled = true },
      check = function(guid, settings)
          if not (On(settings) and Red(guid, grade)) then return nil end
          return { rule = name, label = label, count = count(guid), min = PR.GradeEdge(kind) }
      end }
end
local function Food(guid) return PR.FoodCounts(guid) or {} end

PR.DEFAULT_RULES = {
    { name = "has-allset", always = true,
      check = function(guid)
          if PR.Get(guid, "allset.state") == "no" then return { rule = "has-allset" } end
      end },
    { name = "required-addons", grade = "required", uses = "addons",
      -- Pawn and Questie until a leader changes the list (Holger's pick C, 4 Dec 2026: the add-ons a new or returning
      -- player needs most; they fill the Required bar in the details panel's AddOns group, and a player without them is not ready)
      settings = { required = { "Pawn", "Questie" } },
      check = function(guid, settings)
          if not Red(guid, "required") then return nil end
          local problems = PR.AddOnProblems(guid, settings.required)
          if problems and #problems > 0 then return { rule = "required-addons", problems = problems } end
          -- red with nothing on the list to name: an AllSet whose rows can't be read (older or newer than this one)
          local newer = PR.RowStatus(guid, "addons") == "newer"
          return { rule = "required-addons", problems = { { name = "Required add-ons", letter = newer and "N" or "U" } } }
      end },
    -- Framerate and Network (Holger, 7 Dec 2026: red is not ready, these too): the average over the last 15 minutes
    { name = "framerate", grade = "framerate", uses = "framerate", settings = { enabled = true },
      check = function(guid, settings)
          if not (On(settings) and Red(guid, "framerate")) then return nil end
          local r = PR.Row(guid, "framerate")
          return { rule = "framerate", value = r.avg, min = PR.GradeEdge("framerate") }
      end },
    { name = "network", grade = "network", uses = "network", settings = { enabled = true },
      check = function(guid, settings)
          if not (On(settings) and Red(guid, "network")) then return nil end
          local r = PR.Row(guid, "network")
          return { rule = "network", value = r.avg, max = PR.GradeEdge("network") }
      end },
    { name = "unspent-talent-points", grade = "talents", uses = "unspentTalentPoints",
      settings = { enabled = true },     -- on: any unspent talent point makes a player not ready
      check = function(guid, settings)
          if not (On(settings) and Red(guid, "talents")) then return nil end
          local points = PR.Row(guid, "unspentTalentPoints")
          if points and points > 0 then return { rule = "unspent-talent-points", points = points } end
      end },
    -- Spells that came in after the last class trainer visit
    { name = "spells-to-learn", grade = "spells", uses = "trainer", settings = { enabled = true },
      check = function(guid, settings)
          if not (On(settings) and Red(guid, "spells")) then return nil end
          local t = PR.Row(guid, "trainer")
          return { rule = "spells-to-learn", new = t.newCount }
      end },
    -- The normal bags at 80% used or more: the fewest free slots that pass
    { name = "bags", grade = "bags", uses = "space", settings = { enabled = true },
      check = function(guid, settings)
          if not (On(settings) and Red(guid, "bags")) then return nil end
          local space = PR.Row(guid, "space")
          return { rule = "bags", free = space.free, total = space.total,
                   minFree = math.floor(space.total * (100 - PR.GradeEdge("bags")) / 100) + 1 }
      end },
    Supply("buff-food", "buffFood", "Buff food", "supply", function(guid) return Food(guid).buff end),
    Supply("drinks", "drinks", "Drinks", "supply", function(guid) return Food(guid).drinks end),
    Supply("healing-potions", "healthPotions", "Healing potions", "potions",
           function(guid) return Food(guid).healthPotions end),
    Supply("mana-potions", "manaPotions", "Mana potions", "potions", function(guid) return Food(guid).manaPotions end),
    { name = "pet-food", grade = "petFood", uses = "petFood", settings = { enabled = true },
      check = function(guid, settings)
          if not (On(settings) and Red(guid, "petFood")) then return nil end
          return { rule = "pet-food", label = "Pet food", count = PR.PetFoodCount(PR.Row(guid, "petFood")),
                   min = PR.GradeEdge("supply") }
      end },
    { name = "reagents", grade = "reagents", uses = "reagents",
      settings = { enabled = true },     -- on: a Hunter, Warlock, Shaman or Druid who carries none of their reagent
      check = function(guid, settings)
          if not (On(settings) and Red(guid, "reagents")) then return nil end
          local def = PR.REAGENTS[PR.Get(guid, "game.classFile") or ""]
          return { rule = "reagents", label = def.label }
      end },
    -- Durability (Holger, 9 Dec 2026: Condition split into Durability and Fit): a player is not ready when the most worn
    -- item's durability is below min (30% unless the leader set another), the Durability the details panel shows
    -- (PR.WearTotals, Wear.lua). durability: the percent left, whole, rounded down
    { name = "durability", grade = "durability", uses = "equipment",
      settings = { enabled = true, min = 30 },   -- on: Durability below 30% makes a player not ready
      check = function(guid, settings)
          if not (On(settings) and Red(guid, "durability")) then return nil end
          local t = PR.WearTotals and PR.WearTotals(guid)
          if t and t.lowDur then
              return { rule = "durability", durability = math.floor(t.lowDur), min = settings.min }
          end
      end },
    -- Fit (Holger, 9 Dec 2026): a player is not ready when the whole character's Fit is red, below 30% (fixed, Grades.lua):
    -- gear outleveled, Pawn's clearly better items in the bags, empty slots to fill. fit: what is left, whole
    { name = "fit", grade = "fit", uses = "equipment", settings = { enabled = true },
      check = function(guid, settings)
          if not (On(settings) and Red(guid, "fit")) then return nil end
          local t = PR.WearTotals and PR.WearTotals(guid)
          if t and t.wear then
              local left = 100 - math.ceil(t.wear - PR.WEAR_EPSILON)
              return { rule = "fit", fit = left > 0 and left or 0 }
          end
      end },
    -- The paper doll (Holger, 7 Dec 2026): an item whose own Fit is red, or an empty slot the player could fill (its bar
    -- is dark red), even while the whole character's Fit passes. slots: PR.ProblemSlots' list
    { name = "items", grade = "items", uses = "equipment", settings = { enabled = true },
      check = function(guid, settings)
          if not (On(settings) and Red(guid, "items")) then return nil end
          return { rule = "items", slots = PR.ProblemSlots(guid) }
      end },
}

-- The paper doll's problem slots, in the slots' order: { { slot, fit, verb, grade } }: fit what is left of the item
-- (nil for an empty slot), verb what to do (Holger, 9 Dec 2026): "Replace" (age), "Fill" (an empty slot the player
-- could fill), "Equip" (Pawn's share the higher: a better item is in the bags), grade the item's (wear grade; "bad"
-- for an empty slot). What the items rule names, and what the readiness hover lists while the rule is off too.
-- grade "warn" (the items check orange): the yellow items too, so the hover names what makes it orange
function PR.ProblemSlots(guid, grade)
    local sw = PR.SlotWear(guid)
    local yellow = grade == "warn"
    local slots = {}
    for _, slot in ipairs(PR.EQUIPMENT_SLOTS) do
        local w = sw and sw.slots[slot]
        local g = w and w.item and w.wear and w.weight > 0 and PR.Grade("wear", w.wear)
        if g == "bad" or (yellow and g == "warn") then
            local left = 100 - math.ceil(w.wear - PR.WEAR_EPSILON)
            slots[#slots + 1] = { slot = slot, fit = left > 0 and left or 0, grade = g,
                                  verb = (w.p and (not w.a or w.p > w.a)) and "Equip" or "Replace" }
        elseif w and not w.item and w.fill then
            slots[#slots + 1] = { slot = slot, verb = "Fill", grade = "bad" }
        end
    end
    return slots
end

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

-- The settings that belong to the rules get their meaning from here (Settings.lua names no file above it): which rule
-- names rulesOff accepts, and the durability minimum's default
PR.SettingFrom("rulesOff", { known = function(name)
    local r = BY_NAME[name]
    return r ~= nil and r.settings ~= nil and r.settings.enabled ~= nil
end })
PR.SettingFrom("durabilityMin", { default = function() return PR.RuleDefault("durability", "min") end })

-- A rule's default setting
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

-- The list changed: the rule judges the rows this client already holds again; nothing is sent
PR.requiredStamp = 0       -- counts changes to the list, so the details panel's AddOns rows know to count again

-- Replace the required list (folder names); for the config UI to come, and the tests. Only saves and says so: what
-- follows from a changed rule is Core.lua's (PR.RulesChanged). Moved here from AddOns.lua (7 Dec 2026, layers review
-- F6: the leader's list is the rules', not the add-on reader's).
function PR.SetRequired(names)
    PR.SaveRequired(names)
    PR.requiredStamp = PR.requiredStamp + 1
    PR.Call("RulesChanged")
end

-- Switch a rule that has an "enabled" setting on or off for this leader (saved)
function PR.SetRuleEnabled(name, on)
    local off = {}
    for k in pairs(PR.Setting("rulesOff") or {}) do off[k] = true end
    off[name] = (not on) or nil
    PR.SetSetting("rulesOff", off)
    PR.Call("RulesChanged")
end

function PR.RuleEnabled(name) return PR.RuleSettings(name).enabled end

-- Set the lowest durability the durability rule allows, 1 to 100 % (saved only when it isn't the default)
function PR.SetDurabilityMin(percent)
    PR.SetSetting("durabilityMin", percent)
    PR.Call("RulesChanged")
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

-- Whether this player breaks any rule other than has-allset: whether any of their checks is red (Checks.lua makes a
-- check red only while a rule that is on belongs to it). Makes no garbage: a raid check asks for 40 players
function PR.NotReady(guid)
    for _, rule in ipairs(PR.DEFAULT_RULES) do
        if rule.grade and Red(guid, rule.grade) then return true end
    end
    return false
end

-- Whether a rule that is on waits for a row of this player's that the cache doesn't hold yet: none held and one
-- announced (an answer carries the fingerprints, the row follows). The panel shows Checking until it is here,
-- never a pass on a row not seen (6 Dec 2026: a slow answer passed a player without Questie). The last row held
-- counts while a newer one is on its way. Makes no garbage.
function PR.RuleRowPending(guid)
    for _, rule in ipairs(PR.DEFAULT_RULES) do
        local item = rule.uses
        if item and not PR.HasRow(guid, item) and PR.RowStatus(guid, item) == "pending" then
            local s = PR.RuleSettings(rule.name)
            if s.enabled ~= false and not (s.required and #s.required == 0) then return true end
        end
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

---------------------------------------------------------------------------
-- Consumables: which food, drinks, potions and pet food count
---------------------------------------------------------------------------
-- Each player's AllSet sends what it carries as raw numbers (the food, foodList and petFood rows: required level,
-- count, what a potion restores; Consumables.lua), and the limits are applied here, on the checker's copy (Holger,
-- 5 Dec 2026: "send the raw numbers"; each player's own AllSet applied them before), with the checker's view of the
-- player's level (game.level, Game.lua) and maximum health and mana (the player's maxima row, Consumables.lua; what
-- this client's game shows, game.healthMax and game.manaMax, for an AllSet without it).
-- Food, drinks and potions count when their required level is at most the player's level and, for plain food, drinks
-- and potions, at most FOOD_LEVEL_WINDOW below it. Buff food counts at any level (Holger, 3 Dec 2026): Forever's
-- cooked buff food mostly requires level 1 or 5, and it is carried for Well Fed, not for the health it restores. Food
-- and water come in tiers 10 levels apart (5, 15, 25, 35, 45) and vendors sell nothing above level 45, so a window of
-- 15 keeps the best tier a vendor sells at every level, up to level 60.
-- A potion is drunk in an emergency, one every 2 minutes, so an older tier still helps as long as it restores a real
-- share of the player's health or mana (Holger, 4 Dec 2026: 5 Lesser Healing Potions at level 22 counted as none). It
-- counts when what it restores ("Restores 140 to 180 health": 160) is at least POTION_MIN_SHARE percent of the
-- player's maximum health (a health potion) or mana (a mana potion; Rejuvenation by health) and its required level at
-- most the player's. A Lesser Healing Potion restores about 16% at level 22 and drops below 10% around level 30; a
-- Minor Healing Potion is under 10% from about level 20. While the checker doesn't know the maximum, or the potion's
-- text had no number, FOOD_LEVEL_WINDOW decides for potions too. Healthstones are not potions (Holger, 3 Dec 2026: a
-- warlock makes them on the spot) and never count. Without the player's level, only the potions' share is judged.
-- A hunter's pet gets less happiness from food far below its level and refuses it 30 levels below, so pet food counts
-- when its item level is at most PET_FOOD_LEVEL_WINDOW below the pet's level (the pet's level is in the row).
PR.FOOD_LEVEL_WINDOW = 15
PR.POTION_MIN_SHARE = 10
PR.PET_FOOD_LEVEL_WINDOW = 20

local function Known(v) return type(v) == "number" and not PR.Secret(v) and v > 0 and v or nil end
-- Whether one food row or food list entry counts: nil when it does, else why not: "s" a Healthstone, "h" above the
-- player's level, "w" a potion that restores less than POTION_MIN_SHARE percent, "l" more than FOOD_LEVEL_WINDOW
-- levels below the player; and, for a potion whose share is known, the percent of the player's health (mana for a mana
-- potion) it restores. level, healthMax, manaMax: the checker's view of the player, nil when unknown.
function PR.FoodFit(e, level, healthMax, manaMax)
    if e.stone then return "s", nil end
    if level and e.level > level then return "h", nil end
    if e.potion then
        local max = e.health and healthMax or manaMax
        local share = e.amount and max and math.floor(e.amount * 100 / max + 0.5) or nil
        if share then return share < PR.POTION_MIN_SHARE and "w" or nil, share end
    elseif e.buff then return nil, nil end
    if level and e.level < level - PR.FOOD_LEVEL_WINDOW then return "l", nil end
    return nil, nil
end
-- The same for one entry of a player's food or foodList row, with this client's view of that player
-- A player's maximum health and mana: their own AllSet's maxima row, else what this client's game shows (an AllSet
-- before the row; the game keeps another player's secret, 216-alpha in game, 8 Dec 2026)
local function Maxima(guid)
    local row = PR.Row(guid, "maxima")
    if type(row) == "table" and row.known then return row.health, row.mana end
    return Known(PR.Get(guid, "game.healthMax")), Known(PR.Get(guid, "game.manaMax"))
end
function PR.FoodItemFit(guid, e)
    local hm, mm = Maxima(guid)
    return PR.FoodFit(e, Known(PR.Get(guid, "game.level")), hm, mm)
end

-- What counts of a player's food row: { known, buff, drinks (nil without mana), healthPotions, manaPotions (nil
-- without mana) }, or nil while no food row is held. Worked out again only when the row, the level or a maximum changed
-- (the panel asks on every redraw); never stored in the cache.
local foodCounts = {}         -- [guid] = { row, level, healthMax, manaMax, out }
local FOOD_UNKNOWN = { known = false }
local foodDropSeen
function PR.FoodCounts(guid)
    if foodDropSeen ~= PR.dropStamp then     -- a player left the cache: forget theirs (a raid's churn keeps nothing)
        foodDropSeen = PR.dropStamp
        for g in pairs(foodCounts) do if not PR.HasPlayer(g) then foodCounts[g] = nil end end
    end
    local row = PR.Row(guid, "food")
    if type(row) ~= "table" then return nil end
    if not row.known then return FOOD_UNKNOWN end
    local level = Known(PR.Get(guid, "game.level"))
    local hm, mm = Maxima(guid)
    local m = foodCounts[guid]
    if m and m.row == row and m.level == level and m.hm == hm and m.mm == mm then return m.out end
    local out = { known = true, buff = 0, drinks = row.mana and 0 or nil, healthPotions = 0,
                  manaPotions = row.mana and 0 or nil }
    for _, e in ipairs(row.entries) do
        if not PR.FoodFit(e, level, hm, mm) then
            if e.buff then out.buff = out.buff + e.count end
            if e.drink and out.drinks then out.drinks = out.drinks + e.count end
            if e.health then out.healthPotions = out.healthPotions + e.count end
            if e.mana and out.manaPotions then out.manaPotions = out.manaPotions + e.count end
        end
    end
    foodCounts[guid] = { row = row, level = level, hm = hm, mm = mm, out = out }
    return out
end

-- How many items of a hunter's petFood row the pet still likes, or nil while no row is held, the row is unknown or no
-- pet is out
function PR.PetFoodCount(row)
    if not (row and row.known and row.pet) then return nil end
    local n = 0
    for _, e in ipairs(row.items) do
        if e.itemLevel >= row.level - PR.PET_FOOD_LEVEL_WINDOW then n = n + e.count end
    end
    return n
end

-- Weapon skills: meaning the panel reads from a decoded weaponSkills row and GameData.lua's tables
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

---------------------------------------------------------------------------
-- State of one player, from the cache: what was reported, with no judgement (moved from Core.lua, review F2).
-- "installed" (has AllSet) | "missing" (no AllSet) | "offline" | "checking" (no answer yet). A check's answer
-- (check.answer, Core.lua) is "waiting" while the running check still waits for this player.
---------------------------------------------------------------------------
function PR.State(guid)
    if PR.Get(guid, "game.status") == "offline" then return "offline" end
    local allset = PR.Get(guid, "allset.state")
    if allset == "yes" then return "installed" end
    if PR.Get(guid, "check.answer") == "waiting" then return "checking" end
    if allset == "no" then return "missing" end
    return "checking"        -- not asked yet, e.g. just joined; the automatic check is on its way
end

-- What the badges and panels show: the state, with rule violations on top of it, calculated on
-- every call. "notready" is a player who has AllSet and breaks a rule (required add-ons, unspent talent points,
-- durability, no class reagent).
function PR.Look(guid)
    local state = PR.State(guid)
    if state == "installed" then
        -- a row a rule reads still on its way, none held: checking (PR.RuleRowPending)
        if PR.RuleRowPending(guid) then return "checking" end
        if PR.NotReady(guid) then return "notready" end
    end
    return state
end
