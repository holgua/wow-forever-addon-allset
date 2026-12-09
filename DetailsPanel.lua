-- Layer: presentation
-- AllSet: the details panel, what a player needs to know about one player, without the debug panel's sources, ages,
-- versions and network. For now the minimap button opens it for yourself, left of your debug panel. The header is
-- the game's character window's (Holger, 3 Dec 2026): the round portrait over the top left corner, the name in gold,
-- "Level 22 Paladin" (the class in its class colour) and the location in grey below it. Categories:
--   System     AddOns: a bar "1 / 3", the required add-ons loaded out of all of them, green or red; hovering lists them,
--              then every other add-on, with their versions or why not loaded. Framerate "41 fps" and Network
--              "85 ms": the Avg of the last 15 minutes, green, orange or red; hovering shows Min, Avg and Max
--   Talents    Unspent talent points: "None" in green or "2 unspent" in red; Spells to learn: "None" in green, the
--              number, or "7, 2 new" in red when spells came in after the last class trainer visit; a tooltip lists them;
--              Weapon skills: a bar "5 / 14", always green, a tooltip with where to learn the rest
--   Bags       Bags: a bar "8 / 54 free" (free slots of the backpack and every normal bag together), one per type of
--              special bag ("Reagent Bag: 4 / 6 free"), filled by used slots: green, yellow, red.
--   Consumables  Buff food, Drinks, Healing potions and Mana potions each a bar "3 left" (Drinks
--              and Mana potions only with mana), filled by what is left: green, yellow, red; the class reagent
--              (Ammo, Soul Shard, Ankh, Rebirth seeds) for a class that has one: "12 left" in green, "None" in red.
--   Equipment  The paper doll: every slot where the game's character window has it, the item's icon and age
-- Reads only the cache, formats only: no rule results. Where a row says whether something needs attention, a bar's
-- colour or a coloured text says so (Holger, 3 Dec 2026: no icons, the colours say it). The same window as the debug
-- panel (TreePanel.lua): collapsible categories, columns, dragged anywhere and opened there from then on.
local _, ns = ...
local PR = ns.PR

-- 300 px wide (Holger, 3 Dec 2026; 270 before): keys 110, values 136, the paper doll as wide as the column (TreePanel.lua)
-- around a 120 px crest
local KEY_W, VALUE_W, CREST, FIGURE_W = 110, 136, 120, 170
local ROW_STATUS = PR.ROW_STATUS   -- why a row isn't here (Util.lua)
local NOT_GIVEN = PR.NOT_GIVEN

local pool = PR.ModelPool()
local L, Add, Bar, Look, Grp, Reuse = pool.L, pool.Add, pool.Bar, pool.Look, pool.Grp, pool.Reuse

local function Status(guid, item) return ROW_STATUS[PR.RowStatus(guid, item)] or "None" end

-- The header's line below the name, "Level 22 Paladin", the class in its class colour: made again only when the
-- level or class changes
local sub = {}
local function LevelClass(level, class, classFile)
    if sub.level == level and sub.class == class and sub.classFile == classFile then return sub.text end
    sub.level, sub.class, sub.classFile = level, class, classFile
    local c = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
    local name = class or "Unknown class"
    if c and c.colorStr then name = "|c" .. c.colorStr .. name .. "|r" end
    sub.text = (level and ("Level " .. level) or "Level unknown") .. " " .. name
    return sub.text
end

-- The bars' colours, each a flat fill (Holger, 8 Dec 2026: "no emboss"; TreePanel.lua), at 75% of the textured bars'
-- tints (Holger's pick A the same morning: the flat fills at full strength were too bright; 75% is as bright as the old
-- textured bars at their right end). Green was the game's health bar green, measured in a screenshot, 3 Dec 2026.
local GREEN, YELLOW, RED = { 0.38, 0.56, 0.22 }, { 0.68, 0.54, 0.15 }, { 0.6, 0.17, 0.14 }
-- A bar with no grade, and the Quest log's quests not yet ready to turn in: gun metal with a hint of blue, #66737f
-- (Holger, 8 Dec 2026; light gun metal #8a99a4, his pick A of 7 Dec 2026, too bright as a flat fill; the gun metal
-- #39434a, his pick G2 of 7 Dec, almost invisible in game under the textured fill's dark left end; a plain 45% grey before)
local NEUTRAL = { 0.4, 0.45, 0.5 }
local GREEN_TEXT, RED_TEXT = PR.GRADE_TEXT.good, PR.GRADE_TEXT.bad          -- coloured text (Badges.lua)
local ORANGE_TEXT = PR.GRADE_TEXT.warn
local WHITE_TEXT, GOLD_TEXT = { 1, 1, 1 }, { 1, 0.82, 0 }

-- Colours come from grades (Grades.lua, the rules layer): the panel turns "good", "warn" and "bad" into a colour and
-- decides nothing itself. Without grades a bar is neutral grey and a text white: plain state (the layer rule).
local BAR_COLOR = { good = GREEN, warn = YELLOW, bad = RED }
PR.GRADE_BAR = BAR_COLOR           -- the tooltip checks read a bar's grade from its colour (TooltipChecks.lua)
local TEXT_COLOR = { good = GREEN_TEXT, warn = ORANGE_TEXT, bad = RED_TEXT }
local function Grade(kind, ...) return PR.Grade and PR.Grade(kind, ...) end
local function BarColor(kind, ...) return BAR_COLOR[Grade(kind, ...)] or NEUTRAL end
local function TextColor(kind, ...) return TEXT_COLOR[Grade(kind, ...)] end       -- nil: white
-- A graded row's colour is its check's (Checks.lua, the one place that judges, Holger, 7 Dec 2026), the same grade the
-- readiness score, its tooltip and the badge read: a bar's fill, or a text's colour (nil: white)
local function CheckBar(guid, id) return BAR_COLOR[PR.CheckGrade and PR.CheckGrade(guid, id)] or NEUTRAL end
local function CheckText(guid, id) return TEXT_COLOR[PR.CheckGrade and PR.CheckGrade(guid, id)] end
-- A colour scale's edges and band colours (PR.GradeScale), or nil without grades
local function Scale(kind)
    local sc = PR.GradeScale and PR.GradeScale(kind)
    if not sc then return nil end
    sc.colors = sc.colors or {}
    for i, g in ipairs(sc.grades) do sc.colors[i] = BAR_COLOR[g] end
    return sc
end

-- System (Holger, 7 Dec 2026; the AddOns category with two rows, Required and Others, until then). AddOns: a bar of the
-- required add-ons the player has loaded out of all of them, "1 / 3", green when all are, red otherwise (one is
-- enough for Not ready); the required ones are AllSet and the add-ons this client requires (PR.Required: Pawn and
-- Questie until the leader changes the list). Hovering it lists each required one, AllSet first, then the list's
-- order, with its version in green, or in orange its state, "Disabled", "Missing"; then, under "Other AddOns", every
-- other main add-on with its full title and version, the ones not loaded in grey with their state. Made again only
-- when the row or the required list changes.
local REQUIRED_TIP = "addons.required"
local function NotLoaded(g) return g.letter ~= "L" end
local function StateWord(letter) return PR.AddOnStateInfo(letter).label end
-- Is this add-on (a folder name) a required one: AllSet, or on the required list
local function IsKey(folder)
    if folder == "AllSet" then return true end
    local l = folder:lower()
    for _, n in ipairs(PR.Required()) do if n:lower() == l then return true end end
    return false
end
-- The required add-ons in order, AllSet first (PR.RequiredStatus, the rule's check too): each { name, letter, group
-- (the row's main add-on, or nil when the player doesn't have it as one) }, with out.have and out.n
local required = {}
local function RequiredOf(guid, row)
    local st = PR.RequiredStatus(guid, required)
    local byFolder = {}
    for _, g in ipairs(row.groups) do byFolder[g.folder:lower()] = g end
    for i = 1, st.n do
        local e = st[i]
        local g = byFolder[e.key]
        if not g and e.letter ~= "M" then          -- held, but not a main add-on of its own: its letter only
            g = { folder = e.name, letter = e.letter, name = e.name, title = e.name }
        end
        e.group = g
        if g and g.name then e.name = g.name end
    end
    return st
end
local addonsRow, addonsStamp, addonsLast = nil, nil, {}
local function AddOnsCounts(guid, row)
    if row == addonsRow and PR.requiredStamp == addonsStamp then return addonsLast end
    local req = RequiredOf(guid, row)
    addonsRow, addonsStamp = row, PR.requiredStamp        -- only the latest: a row is replaced, never edited
    addonsLast.have, addonsLast.total = req.have, req.n
    addonsLast.text = ("%d / %d"):format(req.have, req.n)
    return addonsLast
end
-- The other add-ons in the tooltip's order: loaded first, then the others
function PR.AddOnsInOrder(row)
    local out = {}
    for _, g in ipairs(row.groups) do if not NotLoaded(g) and not IsKey(g.folder) then out[#out + 1] = g end end
    for _, g in ipairs(row.groups) do if NotLoaded(g) and not IsKey(g.folder) then out[#out + 1] = g end end
    return out
end
-- How each row moves when its value changes (Holger, 9 Dec 2026, value change animations; the kinds are Motion.KINDS):
-- the one list, by row key, that every panel drawing these rows reads, so a row can't be added without saying how it
-- moves (tests/areas/motion_guard.py fails on a key a model draws without one). bar: the fill and colour glide, the
-- words count or flip; text: they count or flip; perf: the same, at most once every 2 s (Framerate, Network); snap: at
-- once, on purpose. A special bag's row is keyed by the game's name for its type: a bar.
PR.ROW_MOTION = {
    AddOns = "bar", Framerate = "perf", Network = "perf",
    ["Unspent talent points"] = "text", ["Spells to learn"] = "text", ["Weapon skills"] = "bar",
    Bags = "bar",
    ["Buff food"] = "bar", Drinks = "bar", ["Healing potions"] = "bar", ["Mana potions"] = "bar", ["Pet food"] = "bar",
    Ammo = "text", ["Soul Shard"] = "text", Ankh = "text", ["Rebirth seeds"] = "text",
    ["Quest log"] = "bar", Durability = "bar", Fit = "bar",
}
-- A row's kind of motion (nil: none said, which the guard test fails); tip: the row's tooltip (a special bag's names
-- its bag type)
function PR.RowMotion(key, tip)
    return PR.ROW_MOTION[key] or (type(tip) == "table" and tip.bagKind ~= nil and "bar") or nil
end
-- The kind a text of that row moves by (Motion.Text: text, perf or snap; a bar's words count like a text)
function PR.TextMotion(key, tip)
    local k = PR.RowMotion(key, tip)
    return (k == "perf" or k == "snap") and k or "text"
end

-- Framerate and Network (Holger's pick A, 7 Dec 2026): the Avg of the last 15 minutes as text, "41 fps", "85 ms", in
-- its grade's colour; the tooltip Min, Avg and Max (the 5th, 50th and 95th percentile, Performance.lua) under
-- "Framerate, last 15 min" (the minutes sampled, fewer right after a login). "Not measured yet" before the first
-- sample; the row's status, as every row, while there is no row. One table, PERF.Row and PERF.Tooltip in it: the file
-- is at Lua's 200 locals.
local PERF = {
    framerate = { key = "Framerate", unit = "%d fps", tip = { perf = "framerate", title = "Framerate" } },
    network = { key = "Network", unit = "%d ms", tip = { perf = "network", title = "Network" } },
}
local Text
function PERF.Row(rows, guid, name)
    local p = PERF[name]
    local r = PR.Row(guid, name)
    if not r then Add(rows, p.key, Status(guid, name)); return end
    if not r.known then Add(rows, p.key, NOT_GIVEN); return end
    if r.none then Add(rows, p.key, "Not measured yet"); return end
    pool.KeyTip(Look(Add(rows, p.key, Text(name, p.unit, r.avg)), CheckText(guid, name)), p.tip)
end
local function SystemGroup(guid)
    local rows = L()
    local row = PR.Row(guid, "addons")         -- the row held, also while a newer one is on its way
    if not row then
        Add(rows, "AddOns", Status(guid, "addons"))
    else
        local c = AddOnsCounts(guid, row)
        pool.KeyTip(Bar(rows, "AddOns", c.text, c.have, c.total, CheckBar(guid, "required")), REQUIRED_TIP)
    end
    PERF.Row(rows, guid, "framerate")
    PERF.Row(rows, guid, "network")
    return Grp("System", rows)
end

-- The talent window (Holger, 5 Dec 2026): a click on the Unspent talent points row
-- opens it (TalentWindow.lua), the player's three trees; their tooltip says so. The window asks for the trees itself.
local TALENTS_TIP = { item = "talents", title = "Talent trees" }

-- The class trainer (Holger, 4 Dec 2026; one row since Holger's pick A, 6 Dec 2026: "Last class trainer visit" and
-- "Spells to learn" until then). Spells to learn: the trainer spells the player has the level for and hasn't learned,
-- "None" in green, else the number in white (leaving a spell out is the player's choice), "7, 2 new" in red when
-- spells came in after the last visit (forgotten or due, the same to a leader; the words say it, not the colour alone;
-- "7, new spells" from an AllSet that doesn't send how many). Its tooltip: the last visit's level, then the spells.
-- "No trainer visit seen" before AllSet saw the player at their class trainer (Holger's screenshot, 7 Dec
-- 2026: "Unknown" said nothing), "Unknown" for an AllSet without the row; "Checking..." while the row is on its way.
local NO_VISIT = "No trainer visit seen"
local SPELLS_TIP = { item = "spells", title = "Spells to learn" }
local SPELLS_KEY = "Spells to learn"
local countText = {}       -- made once, not on every redraw
local function TrainerRow(rows, guid)
    local t = PR.Row(guid, "trainer")          -- the row held, also while a newer one is on its way
    if not (t and t.known) then
        local why = not t and PR.RowStatus(guid, "trainer") == "pending" and ROW_STATUS.pending
            or t and t.seen == false and NO_VISIT or "Unknown"
        Add(rows, SPELLS_KEY, why)
        return
    end
    if t.count == 0 then
        pool.KeyTip(Look(Add(rows, SPELLS_KEY, "None"), CheckText(guid, "spells")), SPELLS_TIP)
        return
    end
    local key = t.new and ("%d_%s"):format(t.count, t.newCount or "?") or t.count
    countText[key] = countText[key] or (not t.new and tostring(t.count)
        or t.newCount and ("%d, %d new"):format(t.count, t.newCount) or (t.count .. ", new spells"))
    pool.KeyTip(Look(Add(rows, SPELLS_KEY, countText[key]), CheckText(guid, "spells")), SPELLS_TIP)
end

-- Weapon skills (Holger's pick B, 4 Dec 2026; always green, Holger 5 Dec 2026: a missing weapon is something to do,
-- not a fault): a bar of
-- the weapons the player knows out of all their class can use (PR.WEAPON_CLASSES), "5 / 14"; its tooltip lists the
-- missing ones by weapon master. "Unknown" for a class AllSet has no list for.
local WEAPON_TIP, WEAPON_KEY = "weaponSkills", "Weapon skills"
local weaponText = {}       -- made once per count, not on every redraw
local function WeaponRow(rows, guid)
    if not PR.HasRow(guid, "weaponSkills") then Add(rows, WEAPON_KEY, Status(guid, "weaponSkills")); return end
    local row = PR.Row(guid, "weaponSkills")
    if not (row and row.known) then Add(rows, WEAPON_KEY, NOT_GIVEN); return end
    local have, total = PR.WeaponSkillCounts(PR.Get(guid, "game.classFile"), row)
    if not have then Add(rows, WEAPON_KEY, "Unknown"); return end
    local key = have * 100 + total
    weaponText[key] = weaponText[key] or ("%d / %d"):format(have, total)
    pool.KeyTip(Bar(rows, WEAPON_KEY, weaponText[key], have, total, GREEN), WEAPON_TIP)
end

-- Unspent talent points as coloured text: "None" in green, "2 unspent" in red: one point is already too many; below
-- level 10 "None before level 10" in white
local BELOW_TALENTS = "None before level " .. PR.TALENT_LEVEL
-- The party panel's short words (Holger's pick A, 9 Dec 2026): its System and Talents cells are 50 wide and its
-- consumable and equipment bars 62, about ten letters, and the words above wrapped onto two or three lines there,
-- pushing the row down for the whole party. There it shows these, in grey, and the cell's hover says the row's key and
-- the details panel's words, which stay as they are. "Not yet" as the Others row says it. No locals: the file is at
-- Lua's 200.
PR.SHORT_TEXT = { [BELOW_TALENTS] = "Not yet", [NO_VISIT] = "No visit", ["Not measured yet"] = "Not yet",
                  [ROW_STATUS.older] = "Unknown", [ROW_STATUS.newer] = "Unknown", [NOT_GIVEN] = "Unknown" }
-- The short words for text, nil for words that fit; "7, new spells" (an AllSet that doesn't send how many) is "7, new"
function PR.ShortText(text)
    if not text then return nil end
    local s = PR.SHORT_TEXT[text]
    if s or not text:find(", new spells", 1, true) then return s end
    s = text:gsub(", new spells$", ", new")
    PR.SHORT_TEXT[text] = s                     -- made once per count
    return s
end
local unspentText = {}
local function TalentsGroup(guid)
    local rows = L()
    local key = "Unspent talent points"
    local n = PR.Row(guid, "unspentTalentPoints")
    if PR.BelowTalentLevel and PR.BelowTalentLevel(guid) then     -- as the talent window says (Holger, 7 Dec 2026)
        pool.KeyTip(Add(rows, key, BELOW_TALENTS), TALENTS_TIP)
    elseif not PR.HasRow(guid, "unspentTalentPoints") then
        pool.KeyTip(Add(rows, key, Status(guid, "unspentTalentPoints")), TALENTS_TIP)
    else
        if not n then pool.KeyTip(Add(rows, key, NOT_GIVEN), TALENTS_TIP)
        elseif n == 0 then pool.KeyTip(Look(Add(rows, key, "None"), CheckText(guid, "talents")), TALENTS_TIP)
        else
            unspentText[n] = unspentText[n] or (n .. " unspent")       -- made once, not on every redraw
            pool.KeyTip(Look(Add(rows, key, unspentText[n]), CheckText(guid, "talents")), TALENTS_TIP)
        end
    end
    TrainerRow(rows, guid)
    WeaponRow(rows, guid)
    return Grp("Talents", rows)
end

-- A fuller bar is more of the thing: a fuller bag, or more food left (Holger's user test, 3 Dec 2026: players read a
-- short bag bar as an empty bag). Bags: filled by used slots, the text the free ones, "8 / 54 free"; green up to 60%
-- full, yellow below 80%, red from 80% (the "bags" grade).
local texts = {}            -- [kind][number(s)] = text: made once, not on every redraw
function Text(kind, fmt, a, b)
    local t = texts[kind]
    if not t then t = {}; texts[kind] = t end
    local k = a * 65536 + (b or 0)
    local v = t[k]
    if not v then v = fmt:format(a, b); t[k] = v end
    return v
end
local function Fullness(rows, key, free, total, tip, color)
    local used = math.max(0, total - free)
    pool.KeyTip(Bar(rows, key, Text("free", "%d / %d free", free, total), used, total, color), tip)  -- filled by what is used
end

-- Buff food and drinks: filled by what is left up to SUPPLY_FULL (full at 20 or more), "3 left"; red below 5, yellow
-- below 10, green from 10 (the "supply" grade). No Plain food row since 7 Dec 2026 (Holger: "we will, from now on,
-- only count buff foods. nothing else. readiness is about being able to get buffed by food").
local SUPPLY_FULL = PR.GradeFull("supply")
-- What the Consumables bars count: the rules' counts (PR.FoodCounts, Rules.lua: the limits on level and potion
-- strength), or without rules every item the food row lists. nil while no food row is held.
local function FoodCounts(guid)
    if PR.FoodCounts then return PR.FoodCounts(guid) end
    local row = PR.Row(guid, "food")
    if type(row) ~= "table" then return nil end
    return row.known and row.all or row
end
-- Why a food list entry doesn't count (nil when it does) and a potion's share, from the rules; without rules all count
local function Fit(guid, it)
    if PR.FoodItemFit then return PR.FoodItemFit(guid, it) end
    return nil, nil
end
local function Supply(rows, key, n, tip, color)
    pool.KeyTip(Bar(rows, key, Text("left", "%d left", n), math.min(n, SUPPLY_FULL), SUPPLY_FULL, color), tip)
end

-- Health and mana potions (Holger, 3 Dec 2026): filled by what is left up to POTIONS_FULL (full at 5 or more), "2 left";
-- red at none, yellow at 1 or 2, green from 3 (the "potions" grade). Fewer than food: a potion is drunk at most once
-- every 2 minutes. Below PR.POTIONS_FROM (level 10) grey: no grade (Holger, 7 Dec 2026).
local POTIONS_FULL = PR.GradeFull("potions")
local function Potions(rows, key, n, tip, color)
    pool.KeyTip(Bar(rows, key, Text("left", "%d left", n), math.min(n, POTIONS_FULL), POTIONS_FULL, color), tip)
end

-- What each bar's tooltip shows (Holger, 3 Dec 2026): the row it lists (fetched only while the mouse is on the bar),
-- which part of it, and its colour scale. Made once.
local TIP = {
    bags = { item = "bagList", title = "Bags", scale = "bags" },
    buff = { item = "foodList", title = "Buff food", kind = "buff", scale = "supply" },
    drink = { item = "foodList", title = "Drinks", kind = "drink", scale = "supply" },
    health = { item = "foodList", title = "Healing potions", kind = "health", scale = "potions" },
    mana = { item = "foodList", title = "Mana potions", kind = "mana", scale = "potions" },
    quests = { item = "questList", title = "Quest log" },
}
local specialTip = {}       -- [bag type] = the tooltip of that type's bar
local function SpecialTip(t)
    local tip = specialTip[t.kind]
    if not tip or tip.title ~= t.name then
        tip = { item = "bagList", title = t.name, bagKind = t.kind }        -- no grade, no colour scale
        specialTip[t.kind] = tip
    end
    return tip
end

-- Bags first, then each type of special bag in bag order
local function BagsGroup(guid)
    local rows = L()
    local space = PR.Row(guid, "space")
    if not space then Add(rows, "Bags", Status(guid, "space"))
    elseif not space.known then Add(rows, "Bags", NOT_GIVEN)
    else
        Fullness(rows, "Bags", space.free, space.total, TIP.bags, CheckBar(guid, "bags"))
        -- special bags: their plain numbers, no grade (Holger, 7 Dec 2026: a full quiver or soul bag is no problem, and
        -- what they hold has its own row)
        for _, t in ipairs(space.types) do Fullness(rows, t.name, t.free, t.total, SpecialTip(t), NEUTRAL) end
    end
    return Grp("Bags", rows)
end

-- The class reagent (6 Dec 2026: the reagents rule made a player Not ready, and the badge thumbs-down, while nothing in
-- the panel said why), only for a class that has one (PR.REAGENTS: Hunter, Warlock, Shaman, Druid), keyed by its name:
-- "12 left" in green, "None" in red (the "reagent" grade), "No spell uses it yet" before the class learned a spell
-- that needs it (a Shaman below Reincarnation), else the row's status or "Unknown, the game didn't say".
local NO_SPELL = "No spell uses it yet"
local function ReagentRow(rows, guid, classFile)
    local def = PR.REAGENTS[classFile or ""]
    if not def or PR.ReagentBelowLevel(guid, def) then return end      -- Soul Shards: no row before level 18
    local key, r = def.label, PR.Row(guid, "reagents")
    if not PR.HasRow(guid, "reagents") then Add(rows, key, Status(guid, "reagents"))
    elseif not (type(r) == "table" and r.known) then Add(rows, key, NOT_GIVEN)
    elseif r.newer then Add(rows, key, ROW_STATUS.newer)
    elseif not r.learned then Add(rows, key, NO_SPELL)
    elseif r.count == 0 then Look(Add(rows, key, "None"), CheckText(guid, "reagents"))
    else Look(Add(rows, key, Text("left", "%d left", r.count)), CheckText(guid, "reagents")) end
end

-- Consumables, the game's word for them (Holger, 3 Dec 2026): Buff food, Drinks, Healing potions and
-- Mana potions, all from the food row as the rules count it (PR.FoodCounts). No Drinks and no Mana potions
-- without mana. "Good" (Holger, 4 Dec 2026,
-- after user tests: players didn't see that only potions strong enough count; "Useful health potions" didn't fit the
-- 110 px key column): a potion that restores at least PR.POTION_MIN_SHARE percent, the count left on the bar.
local function ConsumablesGroup(guid)
    local rows = L()
    local food = FoodCounts(guid)
    if not food or not food.known then
        local why = food and NOT_GIVEN or Status(guid, "food")
        Add(rows, "Buff food", why)
        Add(rows, "Drinks", why)
        Add(rows, "Healing potions", why)
        Add(rows, "Mana potions", why)
    else
        Supply(rows, "Buff food", food.buff, TIP.buff, CheckBar(guid, "buffFood"))      -- grey below level 10
        if food.drinks then Supply(rows, "Drinks", food.drinks, TIP.drink, CheckBar(guid, "drinks")) end  -- with mana
        Potions(rows, "Healing potions", food.healthPotions, TIP.health, CheckBar(guid, "healthPotions"))
        if food.manaPotions then
            Potions(rows, "Mana potions", food.manaPotions, TIP.mana, CheckBar(guid, "manaPotions"))
        end
    end
    -- Pet food (Holger, 7 Dec 2026: it counted in the readiness phrase while no row showed it), for hunters: what the pet
    -- still likes (PR.PetFoodCount), on the food's bar; "No pet out" without a pet
    local classFile = PR.Get(guid, "game.classFile")
    if classFile == "HUNTER" then
        local pf = PR.Row(guid, "petFood")
        if not PR.HasRow(guid, "petFood") then Add(rows, "Pet food", Status(guid, "petFood"))
        elseif not (pf and pf.known) then Add(rows, "Pet food", NOT_GIVEN)
        elseif not pf.pet then Add(rows, "Pet food", "No pet out")
        else Supply(rows, "Pet food", PR.PetFoodCount(pf), nil, CheckBar(guid, "petFood")) end
    end
    ReagentRow(rows, guid, classFile)
    return Grp("Consumables", rows)
end

-- Quests (Holger's pick C1, 7 Dec 2026), after Consumables: one Quest log bar out of the most the log holds, the quests
-- ready to turn in filled green, the rest of the log after them in light gun metal, "12 / 35" (quests in the log of
-- the most it holds; Holger, 8 Dec 2026: no "ready" in it); its tooltip names them (QuestTooltip).
local questText = {}        -- [ready, in log, most] = "12 / 35": made once
local function QuestText(q)
    local k = (q.ready * 256 + q.log) * 256 + q.max
    local t = questText[k]
    if not t then t = ("%d / %d"):format(q.log, q.max); questText[k] = t end
    return t
end
local function QuestsGroup(guid)
    local rows = L()
    local q = PR.Row(guid, "quests")
    if not PR.HasRow(guid, "quests") then pool.KeyTip(Add(rows, "Quest log", Status(guid, "quests")), TIP.quests)
    elseif not (type(q) == "table" and q.known) then Add(rows, "Quest log", NOT_GIVEN)
    else
        pool.KeyTip(Bar(rows, "Quest log", QuestText(q), q.ready, q.max, BarColor("questsReady", q.ready), q.log - q.ready, NEUTRAL),
                    TIP.quests)
    end
    return Grp("Quests", rows)
end

-- An empty slot below the level it opens at (PR.SLOT_FIRST_LEVEL, Wear.lua) says when it can first be filled; the others
-- "Not equipped".
local FIRST_LEVEL = PR.SLOT_FIRST_LEVEL
local availableText = {}        -- [slot] = "Available from level 15": made once
local function Empty(slot, level)
    local first = FIRST_LEVEL[slot]
    if not (first and level and level < first) then
        if level and PR.EMPTY_SLOTS_FROM and level < PR.EMPTY_SLOTS_FROM then
            return ("Not equipped, counts from level %d"):format(PR.EMPTY_SLOTS_FROM)
        end
        return "Not equipped"
    end
    availableText[slot] = availableText[slot] or ("Available from level %d"):format(first)
    return availableText[slot]
end

-- An item's durability in words: "85%" for this player's own, "about 85%", "less than 5%" or "more than 95%" for another
-- player's 5% step (Holger, 6 Dec 2026: "use 'more than' and 'less than' for the edges"), "0%" for a broken item
-- (moved here from Equipment.lua, review F10: display words live with the display)
function PR.DurabilityWords(d)
    if d.about == "less" then return "less than 5%" elseif d.about == "more" then return "more than 95%" end
    local pct = PR.Percent(d[1], d[2]) .. "%"
    return d.about and ("about " .. pct) or pct
end

-- The whole character's Durability in words (Holger, 9 Dec 2026: the percentage only, never a slot name): the most
-- worn item's, "10%" (another player's 5% step without "about"; "less than 5%" at the lowest step), "Broken" at 0,
-- "100%" at full durability (another player's top step too). t: PR.WearTotals' table; d: that item's durability
function PR.DurabilityText(t, d)
    if t.lowDur <= 0 then return "Broken" end
    if d and d.about == "less" then return "less than 5%" end
    if d and d.about == "more" then return "100%" end
    return PR.Percent(t.lowDur, 100) .. "%"
end

-- An item's durability in its tooltip: red below the durability rule's minimum (30% unless the leader set another),
-- yellow below 50%, green (the "durability" grade).
local Levels
-- The game's item quality colours, Poor to Heirloom (ITEM_QUALITY_COLORS)
local QUALITY = { [0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000", "e6cc80", "00ccff" }
-- the same as { r, g, b } for the slots' quality frame
local QUALITY_RGB = {}
for q, hex in pairs(QUALITY) do
    QUALITY_RGB[q] = { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255 }
end
PR.QUALITY_RGB = QUALITY_RGB          -- the bag window's too
local function ItemName(guid, s)
    local items = PR.Get(guid, "game.items")
    local it = s.itemID and items and items[s.itemID]
    local name = it and it.name
    if not name then return s.itemID and ("Item ID " .. s.itemID) or "Unknown item" end
    local q = QUALITY[it.quality]
    return q and ("|cff" .. q .. name .. "|r") or name
end

-- Durability and Fit: the model is Wear.lua's (PR.SlotWear: every slot's and the whole character's, worked out once
-- per change). The panel only draws it. Where its colours bend: the grades' edges (Grades.lua), read, never copied
-- (review F10): without colours (no PR.Grade) the strips keep their shape and are light gun metal.
local NO_WEAR = {}               -- a slot the model has nothing on (no equipment row)
local function SlotWear(guid, slot)
    local t = PR.SlotWear(guid)
    return t and t.slots[slot]
end
-- Fit's colour: green down to 50%, yellow down to 30%, red below (the "wear" grade)
local function WearColor(w) return BarColor("wear", w) end
-- the same grade as words in a tooltip: the text colours (Holger, 8 Dec 2026: the bars' colours went darker for the
-- flat fills, too dark for words; the panel's rule, text green, orange, red)
local function WearText(w) return TextColor("wear", w) or WHITE_TEXT end
-- Age in the game world's words (Holger's pick A, 4 Dec 2026), one per band of the scale: New up to a quarter of the age
-- limit (green), Worn up to half (yellow), Old beyond (red). a: age's share of Fit's wear (PR.AgeWear). nil without
-- grades.
local AGE_WORD = { good = "New", warn = "Worn", bad = "Old" }
function PR.AgeWord(a) return AGE_WORD[Grade("wear", a)] end
-- Levels as the tooltip writes them: whole, or with one decimal ("11.5 levels"); bare for the scale's inner ticks
Levels = function(n, bare)
    local t = math.abs(n - math.floor(n + 0.5)) < 0.05 and ("%d"):format(math.floor(n + 0.5)) or ("%.1f"):format(n)
    if bare then return t end
    return t .. (t == "1" and " level" or " levels")
end
-- A share as a whole number, rounded up, so that a share over a limit never reads as the limit itself
-- Never below 0: in the game's Lua, math.ceil of a tiny negative number is -0, which prints "-0" (Holger in game,
-- 3 Dec 2026: "-0%" on a ring with no wear & tear)
local function Whole(w)
    local n = math.ceil(w - PR.WEAR_EPSILON)
    return n > 0 and n or 0
end
-- What is left of an item's Fit, or of the whole character's, as every bar and tooltip shows it: 100% minus its wear,
-- 100% new, 0% worn out ("76%"; Holger, 4 Dec 2026: no "left", the number always reads 100% good, 0% bad)
local leftText = {}
local function Left(w)
    local n = 100 - Whole(w)
    leftText[n] = leftText[n] or (n .. "%")
    return n, leftText[n]
end
-- What the two rows hand their tooltips (Holger, 9 Dec 2026: Condition split into Durability and Fit)
local EQUIP_TIP = { durability = { equip = "durability" }, fit = { equip = "fit" } }

-- A strip of what is left, 0% on the left in red to 100% on the right in green (Holger, 3 Dec 2026: "less is more wear
-- and red"), drawn on a tooltip overlay (PR.TooltipOverlay) by an item's tooltip, the Durability and the Fit tooltip;
-- its bands named, each in its band's colour: Fit's Old, Worn, New (Holger's pick C, 5 Dec 2026), Durability's Repair,
-- Worn, Fine (Holger, 9 Dec 2026). The bands' edges are the grade's (PR.GradeScale: Fit's "wear", Durability's
-- "durability"). A white mark at the value, what is left. Without grades the strip is grey and the words the font's grey.
-- The strip runs the overlay's whole width: it starts at the tooltip text's left edge and ends at its right edge, the
-- same for the item's, Durability's and Fit's tooltip (Holger, 9 Dec 2026, review of 229 row 6: it began 8 px in and
-- stopped 8 px short)
local STRIP_H, STRIP_X, STRIP_W = 6, 0, 300
local STRIP = {
    -- kind: the grade scale; names: low first; left: the bands' edges in percent left, low first, from the scale's
    fit = { kind = "wear", names = { "Old", "Worn", "New" } },
    durability = { kind = "durability", names = { "Repair", "Worn", "Fine" } },
}
local function SX(left) return STRIP_X + math.max(0, math.min(100, left)) * STRIP_W / 100 end
local MARK = { 1, 1, 1 }
local SCALE_W, SCALE_TOP = STRIP_W, -20
-- f: the overlay; which: STRIP's; value: what is left, in percent, or nil for no mark
local function PercentStrip(f, which, value)
    local st = STRIP[which]
    local sc = Scale(st.kind)
    local at = sc and sc.at or (which == "fit" and { 0, PR.WEAR_WARN, PR.WEAR_RED, 100 } or { 0, 30, 50, 100 })
    -- in percent left, low first: the wear scale counts wear (good first), the durability scale percent left
    local edges = {}
    for i = 1, 4 do edges[i] = st.kind == "wear" and 100 - at[5 - i] or at[i] end
    for i = 1, 3 do
        local g = sc and (st.kind == "wear" and sc.grades[4 - i] or sc.grades[i]) or nil
        local col = g and BAR_COLOR[g] or NEUTRAL
        f.Rect(SX(edges[i]), SCALE_TOP, SX(edges[i + 1]) - SX(edges[i]), STRIP_H, col, "ARTWORK")
        f.Text("GameFontDisableSmall", (SX(edges[i]) + SX(edges[i + 1])) / 2, SCALE_TOP + 2, st.names[i], "BOTTOM", nil,
               g and TEXT_COLOR[g] or nil)
    end
    f.mark = value and f.Rect(SX(value) - 1, SCALE_TOP + 2, 2, STRIP_H + 4, MARK, "OVERLAY") or nil
    f.Place(28, 2)
end
local scale
local function ShowScale(which, value)
    if not scale then scale = PR.TooltipOverlay(SCALE_W); PR.wearScale = scale end
    scale.Reset()
    PercentStrip(scale, which, value)
end
local CHILD = "    "                   -- the indent of a row that is part of the one above it
local EXPLAIN = { 0.66, 0.66, 0.66 }   -- an explanation: grey, it matters less than the values (Holger, 4 Dec 2026)
PR.UPGRADE_TEXT = "Pawn: an upgrade for this slot is in the bags"
-- An upgrade only some of the player's Pawn scales find (Holger, 8 Dec 2026): named, but no part of Fit
PR.UPGRADE_SOME_TEXT = "Pawn: an upgrade for %d of %d scales is in the bags"
-- Fit's Pawn row: how much better the upgrade every scale finds is (Wear.lua, PR.PawnWear)
PR.PAWN_WORDS = "%d%% better in the bags"
PR.SHIFT_TEXT = "Shift: how it is worked out"
-- A hint (Click, Shift): grey, never the green that means good on the rest of the panel (Holger, 8 Dec 2026)
PR.HINT_COLOR = { 0.75, 0.75, 0.75 }
PR.BAGS_CLICK_TEXT = "Click: what is in them"
PR.BAGS_CLOSE_TEXT = "Click: close the bag window"
-- What an item's tooltip says Durability and Fit are, in grey (Holger, 9 Dec 2026): an item with durability; one
-- without (a ring, a trinket); a relic's (Wear.lua: slower age, no further than Worn without a better one in the bags;
-- Holger, 8 Dec 2026)
PR.WEAR_TEXT = "Durability is durability left; Repair All Items restores it. Fit is what age and Pawn leave: the levels "
    .. "the item is behind its wearer, or how much better an item in the bags is."
PR.AGE_ONLY_TEXT = "Fit is what age and Pawn leave: the levels the item is behind its wearer, or how much better an item "
    .. "in the bags is."
PR.RELIC_TEXT = "Fit is what age leaves: the levels the item is behind its wearer. Relics age at a third of the "
    .. "speed; without a better one in the bags, a relic stays at Worn or better."
-- The Durability and the Fit row's tooltips (Holger, 9 Dec 2026)
PR.DURABILITY_TEXT = "Durability is durability left: the most worn item's. Repair All Items at any repair vendor "
    .. "restores every item at once."
PR.FIT_TEXT = "Fit is how well the gear suits the player now: each item's age (levels behind its wearer) or how much "
    .. "better a Pawn upgrade in the bags is, and empty slots at 0%."
-- What to do about Fit, in this order (the readiness hover, Holger, 9 Dec 2026; the Fit tooltip lists Fill first)
PR.FIT_VERBS = { "Replace", "Fill", "Equip" }

-- The bars' tooltips (Holger, 3 Dec 2026): what the bar counts, item by item, then its colour scale with this player
-- marked. The list is a row of its own (bagList, foodList), fetched only while the mouse is on the bar
-- (PR.AskOnDemand): "Checking..." until it is here.
-- The bands and their edges are the grade's (PR.GradeScale); the tick labels at 0, the 1st and 2nd edge and the end are
-- the bar's words, made once per kind. No scale without grades.
local TICK_WORDS = { bags = { "%d%% used", "%d%%", "%d%%", "%d%%" }, supply = { "%d", "%d", "%d", "%d or more" },
                     potions = { "%d", "%d", "%d", "%d or more left" } }
local tickText = {}
local function Ticks(kind, at)
    local t = tickText[kind]
    if not t then
        t = {}
        for i = 1, 4 do t[i] = TICK_WORDS[kind][i]:format(at[i]) end
        tickText[kind] = t
    end
    return t
end
local BAR_SCALE_W, BAR_SCALE_LINES = 240, 2     -- the bars' strip runs the overlay's whole width, like the Fit strip
local BAR_TICK_POINT = { "TOPLEFT", "TOP", "TOP", "TOPRIGHT" }
local barScale
local function ShowBarScale(kind, value)
    local sc = Scale(kind)
    if not sc then return end
    if not barScale then barScale = PR.TooltipOverlay(BAR_SCALE_W); barScale.ticks = {}; PR.barScale = barScale end
    local f, ticks = barScale, Ticks(kind, sc.at)
    f.Reset()
    local function BX(v) return math.min(v, sc.max) * BAR_SCALE_W / sc.max end
    for i = 1, 3 do f.Rect(BX(sc.at[i]), -2, BX(sc.at[i + 1]) - BX(sc.at[i]), STRIP_H, sc.colors[i], "ARTWORK") end
    for i = 1, 4 do
        f.ticks[i] = f.Text("GameFontDisableSmall", BX(sc.at[i]), -2 - STRIP_H - 2, ticks[i], BAR_TICK_POINT[i])
    end
    f.value = value
    if value then f.Rect(BX(value) - 1, 0, 2, 10, MARK, "OVERLAY") end
    f.Place(26, BAR_SCALE_LINES)
end

-- The phrase's tooltip (Holger's pick, 6 Dec 2026; the panel's rows, his pick A, 7 Dec 2026; this layout, his pick A
-- with description 2, 7 Dec 2026): the phrase in its colour as the title, the score in the same colour, then every
-- counted check that isn't green as the panel shows it: its value in its grade's colour ("Bags  1 / 36 free"), its
-- key as the panel's row says it, or as the hover says it (labels: "Required AddOns  2 missing", "Talent points
-- 2 unspent", "Spells to learn  2 new", "Repair All Items  10%"). Last, in small grey type, what Readiness is. Above
-- or beside the window, never over its header (TreePanel.lua).
-- Two groups since red came to mean not ready (Holger's pick B, 7 Dec 2026): first, under "Fix these" in red (Holger,
-- 7 Dec 2026; "Not ready because of" before), every red check; then, under "Improve these", the orange ones.
-- By category (Holger, 9 Dec 2026): in each group the rows in the panel's order; Consumables and Equipment are headings
-- with their rows indented, shown only when two or more of their rows are in that group; a row alone stands alone,
-- Fit then as "Equipment Fit". Equipment says what to do: "Repair All Items  10%" (Durability), and Fit as its slots
-- with verbs, "Replace Waist, Legs. Fill Hands. Equip Neck." (the paper doll's items and Pawn's upgrades are part of
-- Fit's line, never lines of their own).
local READINESS_TIP = {
    reasons = "Fix these",
    heading = "Improve these",
    labels = { required = "Required AddOns", talents = "Talent points", durability = "Repair All Items", fit = "Fit" },
    alone = { fit = "Equipment Fit" },
    cats = { buffFood = "Consumables", drinks = "Consumables", healthPotions = "Consumables", manaPotions = "Consumables",
             petFood = "Consumables", reagents = "Consumables", durability = "Equipment", fit = "Equipment" },
    merged = { items = "fit", pawn = "fit" },
    about = { text = "How ready this player is for a dungeon run: 100% when every row in their details panel is green. "
        .. "A red row makes them not ready. Each orange or red row lowers the score, the important ones more.", w = 240 },
}
PR.READINESS_TIP = READINESS_TIP
READINESS_TIP.perLine = 3
-- What to do about Fit, by verb (Rules.lua, PR.ProblemSlots: Replace, Fill, Equip), each a list of slots in the slots'
-- order, and each verb's worst grade. grade "warn": the yellow items too. Pawn's upgrades in the bags are Equip, unless
-- a slot already has its verb.
function PR.FitSlots(guid, grade)
    local by, worst, seen = { Replace = {}, Fill = {}, Equip = {} }, {}, {}
    for _, e in ipairs(PR.ProblemSlots and PR.ProblemSlots(guid, grade) or {}) do
        local l = by[e.verb]
        l[#l + 1] = e.slot
        seen[e.slot] = true
        if worst[e.verb] ~= "bad" then worst[e.verb] = e.grade end
    end
    local up = PR.UpgradeSlots(guid)
    if up and next(up) then
        local l = by.Equip
        for _, slot in ipairs(PR.EQUIPMENT_SLOTS) do
            if up[slot] and not seen[slot] then l[#l + 1] = slot end
        end
        table.sort(l)
        worst.Equip = worst.Equip or "warn"
    end
    return by, worst
end
-- The slots as lines of the tooltip, three a line, commas between: { "Waist, Legs, Wrist,", "Hands" }; verbs: the
-- readiness hover's sentences ("Replace Waist, Legs. Fill Hands.")
function PR.SlotLines(slots, verb, lines)
    lines = lines or {}
    local n = lines.n or 0
    for i, slot in ipairs(slots) do
        local word = (verb and i == 1 and (verb .. " ") or "") .. PR.SlotName(slot)
            .. (i < #slots and "," or (verb and "." or ""))
        if n % READINESS_TIP.perLine == 0 then lines[#lines + 1] = word
        else lines[#lines] = lines[#lines] .. " " .. word end
        n = n + 1
    end
    lines.n = n
    return lines
end
-- The readiness hover's Fit line: each verb's sentence, in PR.FIT_VERBS' order, three slots a line; nil with none
function PR.FitAdvice(guid, grade)
    local by = PR.FitSlots(guid, grade)
    local lines = {}
    for _, verb in ipairs(PR.FIT_VERBS) do PR.SlotLines(by[verb], verb, lines) end
    lines.n = nil
    return lines[1] and lines or nil
end
-- A failing check's value: the one the panel shows on the row with its key, from the model it drew last (nil
-- without one), as the hover says it: Required AddOns how many are missing, Spells to learn how many are new; Fit
-- (with the paper doll's items and Pawn's upgrades) what to do. Returns the value's lines.
local row1 = {}
function PR.ReadinessTipValue(guid, f, m)
    if f.key == "fit" or READINESS_TIP.merged[f.key] then
        local advice = PR.FitAdvice(guid, f.grade == "bad" and "bad" or "warn")
        if advice then return advice end
        f = { key = "fit", check = PR.Check and PR.Check("fit") or f.check }
    end
    local key = PR.CheckKey(guid, f.check)
    m = m or PR.detailsPanel and PR.detailsPanel.model
    for _, grp in ipairs(m and m.groups or {}) do
        for _, e in ipairs(grp.rows or {}) do
            if e[1] == key then
                local text = e[2]
                if f.key == "required" and e[3] and e[4] then text = (e[4] - e[3]) .. " missing"
                elseif f.key == "spells" then text = (text or ""):match("(%d+ new)") or text end
                row1[1] = text
                return row1
            end
        end
    end
    return nil
end
-- The hover's entries for a player's failing checks, in the panel's order: { id, grade } with the paper doll's items
-- and Pawn's upgrades folded into Fit's (the worst grade of the three)
function READINESS_TIP.Entries(fails)
    local out, at = {}, {}
    for _, f in ipairs(fails or {}) do
        local id = READINESS_TIP.merged[f.key] or f.key
        local e = at[id]
        if not e then
            e = { key = id, check = f.check, grade = f.grade }
            out[#out + 1] = e
            at[id] = e
        elseif f.grade == "bad" then
            e.grade = "bad"
        end
    end
    return out
end
-- The explanation's line in the game's small tooltip font, the tooltip at least about.w wide so it wraps into a few
-- lines, not a column; both go back when the tooltip is cleared or hidden, as the game reuses its lines for every
-- tooltip (about.line: the line it made small; about.widened: it set the minimum width)
function READINESS_TIP.about.Restore()
    local ABOUT = READINESS_TIP.about
    if ABOUT.line and GameTooltipText then ABOUT.line:SetFontObject(GameTooltipText) end
    if ABOUT.widened and GameTooltip.SetMinimumWidth then GameTooltip:SetMinimumWidth(0) end
    ABOUT.line, ABOUT.widened = nil, nil
end
if GameTooltip and GameTooltip.HookScript then
    GameTooltip:HookScript("OnHide", READINESS_TIP.about.Restore)
    GameTooltip:HookScript("OnTooltipCleared", READINESS_TIP.about.Restore)
end
READINESS_TIP.groups = { { key = "reasons", red = true }, { key = "heading", red = false } }
READINESS_TIP.gold = { 1, 0.82, 0 }
-- The rows' values for the tooltip: the model the panel drew when it shows this player; otherwise (the minimap
-- button's hover, the panel closed or on someone else) one built now, and the panel's own put back as it was, as the
-- model is one pooled table
function READINESS_TIP.Model(guid)
    local panel = PR.detailsPanel
    if panel and panel:IsShown() and panel.guid == guid and panel.model then return panel.model end
    local m = PR.DetailsPanelModel(guid)
    if panel and panel:IsShown() and panel.guid then PR.DetailsPanelModel(panel.guid) end
    return m
end
-- named: the tooltip already has the player's name as its title (a side tab's hover), so the phrase goes under it
local function ReadinessTooltip(guid, named)
    local T, ABOUT = GameTooltip, READINESS_TIP.about
    local score = PR.Readiness(guid)
    if not score then
        if not named then T:SetText("Readiness", 0.6, 0.6, 0.6) end
        return
    end
    local phrase = PR.ReadinessPhrase(guid)
    local c = PR.GRADE_TEXT[phrase.grade]
    if named then T:AddLine(phrase.text, c[1], c[2], c[3]) else T:SetText(phrase.text, c[1], c[2], c[3]) end
    T:AddDoubleLine("Score", score .. "%", 1, 1, 1, c[1], c[2], c[3])
    local fails = PR.ReadinessFails(guid)
    local m = fails and fails[1] and READINESS_TIP.Model(guid)
    -- the reasons (red) first, then what only lowers the score (orange)
    local entries = READINESS_TIP.Entries(fails)
    for _, group in ipairs(READINESS_TIP.groups) do
        local headed, inCat = false, {}
        for _, e in ipairs(entries) do
            local cat = READINESS_TIP.cats[e.key]
            if cat and (e.grade == "bad") == group.red then inCat[cat] = (inCat[cat] or 0) + 1 end
        end
        local catShown = {}
        for _, e in ipairs(entries) do
            if (e.grade == "bad") == group.red then
                if not headed then
                    T:AddLine(" ")
                    local hc = group.red and PR.GRADE_TEXT.bad or READINESS_TIP.gold
                    T:AddLine(READINESS_TIP[group.key], hc[1], hc[2], hc[3])
                    headed = true
                end
                local cat = READINESS_TIP.cats[e.key]
                local under = cat and inCat[cat] > 1
                if under and not catShown[cat] then
                    T:AddLine(cat, 1, 1, 1)
                    catShown[cat] = true
                end
                local fc = PR.GRADE_TEXT[e.grade]
                local label = (not under and READINESS_TIP.alone[e.key]) or READINESS_TIP.labels[e.key]
                    or PR.CheckKey(guid, e.check)
                -- a long value (Fit's slots) goes on over the next lines, three slots to a line
                local value = PR.ReadinessTipValue(guid, e, m)
                for i, text in ipairs(value and value[1] and value or { "" }) do
                    T:AddDoubleLine(i == 1 and ((under and CHILD or "") .. label) or " ", text, 1, 1, 1, fc[1], fc[2], fc[3])
                end
            end
        end
    end
    T:AddLine(" ")
    T:AddLine(ABOUT.text, EXPLAIN[1], EXPLAIN[2], EXPLAIN[3], true)
    local line = _G["GameTooltipTextLeft" .. T:NumLines()]
    if line and line.SetFontObject and GameTooltipTextSmall then
        line:SetFontObject(GameTooltipTextSmall)
        ABOUT.line = line
    end
    if T.SetMinimumWidth then T:SetMinimumWidth(ABOUT.w); ABOUT.widened = true end
end

-- The repair hammer (Holger, 9 Dec 2026, variant C): on an item below 50% durability, orange, red below the durability
-- minimum (the "durability" grade): the grade, or nil for none. dur: the item's durability left in percent
function EQUIP_TIP.Hammer(dur)
    if not dur then return nil end
    local g = Grade("durability", dur, 100)
    return (g == "bad" or g == "warn") and g or nil
end
-- The Durability row's tooltip (Holger, 9 Dec 2026): "Durability" in grey; every item with durability, lowest first,
-- "Feet  about 10%" in its grade's colour; what Durability is in grey; the scale, Repair, Worn, Fine, marked at the
-- value. The Fit row's: "Fit  27%" as the title line; Fill, Replace, Equip each with its slots (three a line) or "None"
-- in grey; what Fit is in grey; "Shift: how it is worked out", the charts with Shift held.
local durList = {}
function EQUIP_TIP.Show(which, guid)
    local T = GameTooltip
    if PR.wearCharts then PR.wearCharts:Hide() end
    local t, gear, sw = PR.WearTotals(guid), PR.Gear(guid), PR.SlotWear(guid)
    if not (t and gear and gear.known and sw) then return end
    if which == "durability" then
        T:SetText("Durability", 0.6, 0.6, 0.6)
        for k = #durList, 1, -1 do durList[k] = nil end
        for _, slot in ipairs(PR.EQUIPMENT_SLOTS) do
            if sw.slots[slot].dur then durList[#durList + 1] = slot end
        end
        table.sort(durList, function(x, y)
            local a, b = sw.slots[x].dur, sw.slots[y].dur
            if a ~= b then return a < b end
            return x < y
        end)
        for _, slot in ipairs(durList) do
            local d = gear.slots[slot].durability
            local c = TextColor("durability", d[1], d[2]) or WHITE_TEXT
            T:AddDoubleLine(PR.SlotName(slot), PR.DurabilityWords(d), 1, 1, 1, c[1], c[2], c[3])
        end
        if not durList[1] then T:AddLine(t.durNone and "None" or "Unknown", 0.6, 0.6, 0.6) end
        T:AddLine(" ")
        T:AddLine(PR.DURABILITY_TEXT, EXPLAIN[1], EXPLAIN[2], EXPLAIN[3], true)
        if t.lowDur then ShowScale("durability", t.lowDur) end
        return
    end
    if not t.wear then return end
    local c = CheckText(guid, "fit") or WHITE_TEXT
    T:AddDoubleLine("Fit", select(2, Left(t.wear)), 1, 1, 1, c[1], c[2], c[3])
    T:AddLine(" ")
    local by, worst = PR.FitSlots(guid, "warn")
    local itemsRed = PR.CheckGrade and PR.CheckGrade(guid, "items") == "bad"
    for _, verb in ipairs(EQUIP_TIP.FIT_ORDER) do
        local lines = PR.SlotLines(by[verb])
        if lines[1] then
            local g = worst[verb]
            if g == "bad" and not itemsRed then g = "warn" end
            local vc = TEXT_COLOR[g] or WHITE_TEXT
            for i, text in ipairs(lines) do
                T:AddDoubleLine(i == 1 and verb or " ", text, 1, 1, 1, vc[1], vc[2], vc[3])
            end
        else
            T:AddDoubleLine(verb, "None", 1, 1, 1, 0.6, 0.6, 0.6)
        end
    end
    T:AddLine(" ")
    T:AddLine(PR.FIT_TEXT, EXPLAIN[1], EXPLAIN[2], EXPLAIN[3], true)
    if IsShiftKeyDown and IsShiftKeyDown() then PR.ShowWearCharts(guid); return end
    T:AddLine(PR.SHIFT_TEXT, PR.HINT_COLOR[1], PR.HINT_COLOR[2], PR.HINT_COLOR[3])
end
EQUIP_TIP.FIT_ORDER = { "Fill", "Replace", "Equip" }

local GREY = 0.5
local function Level(req) return req and req > 0 and ("Level " .. req) or (req == 0 and "No level" or "Level unknown") end
local WHY = { l = "too low", h = "too high", w = "too little" }
local DIM = 0.72
-- While a newer bag list is on its way (TIP.stale), each bag says its size, not its free slots: those are the last
-- list's and would not add up to the row (223-alpha in game: "23 / 42 free" in the tooltip, "7 / 42 free" on the row)
local function BagsTooltip(T, guid, tip, list)
    local any = false
    for _, b in ipairs(list.bags) do
        if b.kind == tip.bagKind then
            local name = b.itemID and b.itemID > 0 and ItemName(guid, b) or b.label
            local right = TIP.stale and ("%d slots"):format(b.total) or ("%d / %d free"):format(b.free, b.total)
            T:AddDoubleLine(name, right, 1, 1, 1, 1, 1, 1)
            any = true
        end
    end
    if not any then T:AddLine("None", GREY, GREY, GREY) end
end
-- Food and drink: what counts, its count and required level (from the row), then what doesn't and why ("Level 1, too
-- low", the rules' word, PR.FoodItemFit)
-- An item's name as this client's game knows it (game.items), nil while it doesn't
local function GameName(items, id)
    local it = items and items[id]
    if it then return it.name end
end
-- Food and drink grouped as the potions are (Holger, 6 Dec 2026: "the new ones are better"): the rule once in light grey
-- ("Each must be level 5 to 20", "Each must be level 20 or lower" for buff food, which is never too low), a green
-- "Counts: 17", each item that counts, name and count on the left, "level 15" on the right, highest level first; plain
-- food lists the buff food with it, "(buff food)", as its colour counts it (Holger's pick A, 5 Dec 2026); then a grey
-- "Doesn't count: 22", each with why: "not yet usable" (a higher level than the player) or "level 1, too low". No rule
-- line without rules or while the level is unknown.
local function LevelText(req) return Level(req):lower() end
local function ByLevel(a, b)
    if (a[1].level or 0) ~= (b[1].level or 0) then return (a[1].level or 0) > (b[1].level or 0) end
    return a[1].itemID < b[1].itemID
end
local function FoodTooltip(T, guid, tip, list)
    local items = PR.Get(guid, "game.items")
    local level, window = PR.Get(guid, "game.level"), PR.FOOD_LEVEL_WINDOW
    if type(level) == "number" and level > 0 and window then
        local low = tip.kind == "buff" and 0 or level - window
        T:AddLine(low > 1 and ("Each must be level %d to %d"):format(low, level)
                  or ("Each must be level %d or lower"):format(level), DIM, DIM, DIM, true)
        T:AddLine(" ")
    end
    local counts, out, nCounts, nOut = {}, {}, 0, 0
    for _, it in ipairs(list.items) do
        if it[tip.kind] then
            local why = Fit(guid, it)
            if why then out[#out + 1] = { it, why }; nOut = nOut + it.count
            else counts[#counts + 1] = { it }; nCounts = nCounts + it.count end
        end
    end
    table.sort(counts, ByLevel); table.sort(out, ByLevel)
    T:AddLine("Counts" .. (TIP.stale and "" or ": " .. nCounts), GREEN_TEXT[1], GREEN_TEXT[2], GREEN_TEXT[3])
    for _, e in ipairs(counts) do
        local it = e[1]
        T:AddDoubleLine(ItemName(guid, it) .. " |cffffffff×" .. it.count .. "|r",
                        LevelText(it.level), 1, 1, 1, 1, 1, 1)
    end
    if #out == 0 then T:AddLine(" "); return end
    T:AddLine(" ")
    T:AddLine("Doesn't count" .. (TIP.stale and "" or ": " .. nOut), GREY, GREY, GREY)
    for _, e in ipairs(out) do
        local it, why = e[1], e[2]
        local name = GameName(items, it.itemID) or ("Item ID " .. it.itemID)
        T:AddDoubleLine(name .. " ×" .. it.count, why == "h" and "not yet usable" or (LevelText(it.level) .. ", " .. WHY[why]),
                        GREY, GREY, GREY, GREY, GREY, GREY)
    end
    T:AddLine(" ")
end
-- Healing and Mana potions (Holger, 4 Dec 2026, after user tests: players didn't see which potions count, nor why;
-- grouped as his pick C, 6 Dec 2026): the rule once under the title, "Each must heal at least 10% of full health and
-- be usable at level 20" (no health or mana total; the level only when known; no rule line without rules); then a green
-- "Counts: 7" with each potion that counts, name and count on the left, "heals 34%" on the right; then a grey "Doesn't
-- count: 4" with each other potion, "heals 8%" (under the minimum) or "not yet usable" (a higher level than the player).
-- A potion judged by level (this client doesn't know the maximum) shows its level, as food does. Healthstones aren't
-- potions and are left out (PR.FoodItemFit, Rules.lua).
local POTION_WORDS = {
    health = { rule = "Each must heal at least %d%% of full health", verb = "heals" },
    mana = { rule = "Each must restore at least %d%% of full mana", verb = "restores" },
}
local function PotionTooltip(T, guid, tip, list)
    local w, min = POTION_WORDS[tip.kind], PR.POTION_MIN_SHARE
    if min then
        local rule = w.rule:format(min)
        local level = PR.Get(guid, "game.level")
        if type(level) == "number" and level > 0 then rule = ("%s and be usable at level %d"):format(rule, level) end
        T:AddLine(rule, DIM, DIM, DIM, true)
        T:AddLine(" ")
    end
    local items = PR.Get(guid, "game.items")
    local counts, out, nCounts, nOut = {}, {}, 0, 0
    for _, it in ipairs(list.items) do
        if it[tip.kind] then
            local why, share = Fit(guid, it)
            if not why then counts[#counts + 1] = { it, share }; nCounts = nCounts + it.count
            elseif why ~= "s" then out[#out + 1] = { it, share, why }; nOut = nOut + it.count end
        end
    end
    -- strongest first within a group: the bigger amount, then the higher level (Holger, 6 Dec 2026)
    local function Strongest(a, b)
        local x, y = a[1], b[1]
        if (x.amount or 0) ~= (y.amount or 0) then return (x.amount or 0) > (y.amount or 0) end
        if (x.level or 0) ~= (y.level or 0) then return (x.level or 0) > (y.level or 0) end
        return x.itemID < y.itemID
    end
    table.sort(counts, Strongest); table.sort(out, Strongest)
    T:AddLine("Counts" .. (TIP.stale and "" or ": " .. nCounts), GREEN_TEXT[1], GREEN_TEXT[2], GREEN_TEXT[3])
    for _, e in ipairs(counts) do
        local it, share = e[1], e[2]
        T:AddDoubleLine(ItemName(guid, it) .. " |cffffffff×" .. it.count .. "|r",
                        share and ("%s %d%%"):format(w.verb, share) or LevelText(it.level), 1, 1, 1, 1, 1, 1)
    end
    if #out == 0 then T:AddLine(" "); return end
    T:AddLine(" ")
    T:AddLine("Doesn't count" .. (TIP.stale and "" or ": " .. nOut), GREY, GREY, GREY)
    for _, e in ipairs(out) do
        local it, share, why = e[1], e[2], e[3]
        local name = GameName(items, it.itemID) or ("Item ID " .. it.itemID)
        local text
        if why == "w" then text = ("%s %d%%"):format(w.verb, share)
        elseif why == "h" then text = "not yet usable"
        else text = LevelText(it.level) .. ", " .. WHY[why] end
        T:AddDoubleLine(name .. " ×" .. it.count, text, GREY, GREY, GREY, GREY, GREY, GREY)
    end    T:AddLine(" ")
end
-- Money with the game's coin icons, as the trainer shows it (Holger's pick A, 5 Dec 2026; "1g 29s 60c" until then):
-- "1|Tgold|t 29|Tsilver|t 60|Tcopper|t", a coin left out at 0, "0|Tcopper|t" for nothing
local COINS = { { 10000, "Interface\\MoneyFrame\\UI-GoldIcon" }, { 100, "Interface\\MoneyFrame\\UI-SilverIcon" },
                { 1, "Interface\\MoneyFrame\\UI-CopperIcon" } }
local COIN_ICON = "|T%s:12:12:2:0|t"
function PR.Money(copper)
    local parts = {}
    for i, coin in ipairs(COINS) do
        local n = math.floor(copper / coin[1])
        if i > 1 then n = n % 100 end
        if n > 0 or (i == #COINS and #parts == 0) then
            parts[#parts + 1] = n .. COIN_ICON:format(coin[2])
        end
    end
    return table.concat(parts, " ")
end
-- A spell's name and rank in this client's language (game.spellNames, from its spell ID; 8 Dec 2026): the game's rank
-- word when it gives one, else "Rank 2" from the row's number. A spell the game hasn't named yet: "Spell 116". A list
-- from a visit saved before spell IDs were kept carries the owner's name.
local function SpellName(s, names)
    local info = s.id and names and names[s.id]
    local name = info and info.name or s.name or ("Spell " .. (s.id or "?"))
    local rank = info and info.rank or ((s.rank or 0) > 0 and ("Rank " .. s.rank)) or nil
    return rank and (name .. " (" .. rank .. ")") or name
end
-- Spells to learn (Holger's pick A, 5 Dec 2026; two lines per spell, variant C, until then): one gold header per level,
-- "Level 20", an empty line above each but the first; a level whose spells came in after the last class trainer visit
-- in red, "Level 24, new since the last visit"; under it each spell on one line, its icon (the trainer's, a question
-- mark for a list kept before icons were) and name, its cost on the right; then an empty line and the Training cost.
local SPELL_ICON, NO_ICON = "|T%s:16:16|t ", "Interface\\Icons\\INV_Misc_QuestionMark"
local NEW_LEVEL = "Level %d, new since the last visit"
-- The tooltip's first line, above the spells (Holger's pick A, 6 Dec 2026: the visit's level moved here from its row):
-- "Last class trainer visit", "Level 20" on the right, then an empty line.
local function VisitLine(T, guid)
    local t = PR.Row(guid, "trainer")
    if not (t and t.known) then return end
    T:AddDoubleLine("Last class trainer visit", "Level " .. t.visit, 1, 1, 1, 1, 1, 1)
    T:AddLine(" ")
end
local function SpellsTooltip(T, guid, list)
    if #list.spells == 0 then T:AddLine("None", GREY, GREY, GREY); return end
    local t = PR.Row(guid, "trainer")
    local visit = t and t.known and t.visit or 0
    local cost, level = 0, nil
    local names = PR.Get(guid, "game.spellNames")
    for _, s in ipairs(list.spells) do             -- the row comes by level
        if s.level ~= level then
            if level then T:AddLine(" ") end
            level = s.level
            local c = level > visit and TextColor("trainer", true) or nil
            if level > visit then T:AddLine(NEW_LEVEL:format(level), (c or GOLD_TEXT)[1], (c or GOLD_TEXT)[2], (c or GOLD_TEXT)[3])
            else T:AddLine("Level " .. level, 1, 0.82, 0) end
        end
        local info = s.id and names and names[s.id]
        T:AddDoubleLine(SPELL_ICON:format(info and info.icon or s.icon or NO_ICON) .. SpellName(s, names),
                        PR.Money(s.cost or 0),
                        1, 1, 1, 1, 1, 1)
        cost = cost + (s.cost or 0)
    end
    T:AddLine(" ")
    T:AddDoubleLine("Training cost", PR.Money(cost), 1, 1, 1, 1, 1, 1)
end
-- Where this player is on the bar's scale: used slots in percent, or how many are left
local function BarValue(guid, tip)
    if tip.scale == "bags" then
        local space = PR.Row(guid, "space")
        if not (space and space.known) then return nil end
        local free, total = space.free, space.total
        if tip.bagKind then
            free, total = nil, nil
            for _, t in ipairs(space.types) do if t.kind == tip.bagKind then free, total = t.free, t.total end end
        end
        return total and total > 0 and (total - free) * 100 / total or nil
    end
    local food = FoodCounts(guid)
    if not (food and food.known) then return nil end
    return ({ buff = food.buff, drink = food.drinks, health = food.healthPotions, mana = food.manaPotions })[tip.kind]
end
-- The AddOns row's tooltip (Holger, 7 Dec 2026: the Others row's add-ons moved into it). "Required AddOns": each
-- required add-on, its version in green ("Unknown" in grey without one; AllSet's from allset.version), or its state in
-- orange, "Disabled", "Missing". Then "Other AddOns" in gold: each other add-on by its full title with its version, as
-- its TOC writes it (or its title, "Questie v12.17.1"); the ones not loaded in grey with their state; "None" without.
local function AddOnsTooltip(guid)
    local T = GameTooltip
    T:SetText("Required AddOns", 1, 1, 1)
    local row = PR.Row(guid, "addons")
    if not row then T:AddLine(ROW_STATUS[PR.RowStatus(guid, "addons")] or "Unknown", GREY, GREY, GREY); return end
    local G, O = GREEN_TEXT, ORANGE_TEXT
    local st = RequiredOf(guid, row)
    for i = 1, st.n do
        local r = st[i]
        local g = r.group
        if not g then T:AddDoubleLine(r.name, StateWord("M"), O[1], O[2], O[3], O[1], O[2], O[3])
        elseif NotLoaded(g) then T:AddDoubleLine(r.name, StateWord(g.letter), O[1], O[2], O[3], O[1], O[2], O[3])
        else
            local v = g.version or (g.folder == "AllSet" and PR.Get(guid, "allset.version")) or nil
            if v then T:AddDoubleLine(r.name, v, G[1], G[2], G[3], G[1], G[2], G[3])
            else T:AddDoubleLine(r.name, "Unknown", G[1], G[2], G[3], GREY, GREY, GREY) end
        end
    end
    T:AddLine(" ")
    T:AddLine("Other AddOns", GOLD_TEXT[1], GOLD_TEXT[2], GOLD_TEXT[3])
    local any = false
    for _, g in ipairs(PR.AddOnsInOrder(row)) do
        any = true
        if NotLoaded(g) then T:AddDoubleLine(g.title, StateWord(g.letter), GREY, GREY, GREY, GREY, GREY, GREY)
        elseif g.version then T:AddDoubleLine(g.title, g.version, 1, 1, 1, 1, 1, 1)
        else T:AddDoubleLine(g.title, "Unknown", 1, 1, 1, GREY, GREY, GREY) end
    end
    if not any then T:AddLine("None", GREY, GREY, GREY) end
end
-- Weapon skills: each weapon master of the player's faction (PR.WeaponRoute) in gold with the weapons to learn there,
-- indented, and their cost ("Level 20" in orange for one the player hasn't the level for yet), then "Learned" and the
-- weapons known, indented in grey, then what the missing ones cost in all.
-- Framerate and Network: "Framerate, last 15 min" (the minutes the samples span), then Min, Avg and Max, each in its
-- grade's colour
function PERF.Tooltip(guid, tip)
    local T = GameTooltip
    local r = PR.Row(guid, tip.perf)
    if not (r and r.known and not r.none) then
        T:SetText(tip.title, 1, 1, 1)
        T:AddLine(r and (r.known and "Not measured yet" or NOT_GIVEN) or (ROW_STATUS[PR.RowStatus(guid, tip.perf)] or "Unknown"),
                  GREY, GREY, GREY)
        return
    end
    T:SetText(("%s, last %d min"):format(tip.title, r.minutes or 15), 1, 1, 1)
    for _, x in ipairs({ { "Min", r.min }, { "Avg", r.avg }, { "Max", r.max } }) do
        local c = TextColor(tip.perf, x[2]) or WHITE_TEXT
        T:AddDoubleLine(x[1], PERF[tip.perf].unit:format(x[2]), 1, 1, 1, c[1], c[2], c[3])
    end
end
local function WeaponTooltip(guid)
    local T = GameTooltip
    T:SetText(WEAPON_KEY, 1, 1, 1)
    local row = PR.Row(guid, "weaponSkills")
    if not (row and row.known) then
        T:AddLine(row and NOT_GIVEN or (ROW_STATUS[PR.RowStatus(guid, "weaponSkills")] or "Unknown"), GREY, GREY, GREY)
        return
    end
    local classFile = PR.Get(guid, "game.classFile")
    local have, _, missing = PR.WeaponSkillCounts(classFile, row)
    if not have then T:AddLine("Unknown", GREY, GREY, GREY); return end
    local level = PR.Get(guid, "game.level")
    local cost = 0
    for _, stop in ipairs(PR.WeaponRoute(missing, PR.Get(guid, "game.faction"))) do
        local m = stop.master
        T:AddLine(m and (m.name .. ", " .. m.city) or "To learn", 1, 0.82, 0)
        for _, w in ipairs(stop.skills) do
            if w.level and not (level and level >= w.level) then
                local o = TextColor("later") or WHITE_TEXT
                T:AddDoubleLine(CHILD .. w.name, "Level " .. w.level, 1, 1, 1, o[1], o[2], o[3])
            else
                T:AddDoubleLine(CHILD .. w.name, w.cost and PR.Money(w.cost) or "Unknown", 1, 1, 1, 1, 1, 1)
            end
            cost = cost + (w.cost or 0)
        end
    end
    if have > 0 then
        T:AddLine("Learned", 1, 0.82, 0)
        for _, w in ipairs(PR.WEAPON_SKILLS) do
            for _, code in ipairs(PR.WEAPON_CLASSES[classFile]) do
                if code == w.code and row.skills[code] then T:AddLine(CHILD .. w.name, GREY, GREY, GREY) end
            end
        end
    end
    if #missing > 0 then T:AddDoubleLine("Training cost", PR.Money(cost), 1, 1, 1, 1, 1, 1) end
end
-- The Quest log bar's tooltip (Holger, 7 Dec 2026): Recently turned in (the last PR.RECENT_TURN_INS, the latest first,
-- each with how long ago), Ready to turn in, Open (each by quest level, lowest first, then by title), an empty line
-- between them; "None" under an empty group. Each quest "[18] The Defias Brotherhood" in its difficulty colour for this
-- player's level, the title in this client's language (Game.lua), "Quest 176" while the game loads it.
local QUEST_COLOR = { trivial = { 0.5, 0.5, 0.5 }, standard = { 0.25, 0.75, 0.25 }, difficult = { 1, 1, 0 },
                      verydifficult = { 1, 0.5, 0.25 }, impossible = { 1, 0.1, 0.1 } }
local function QuestAgo(at)
    local m = math.floor(math.max(0, PR.QuestServerTime() - at) / 60)
    if m < 1 then return "less than 1 min ago" end
    if m < 60 then return m .. " min ago" end
    return ("%d h %d min ago"):format(math.floor(m / 60), m % 60)
end
PR.QUEST_COLOR, PR.QuestAgo = QUEST_COLOR, QuestAgo      -- the party panel's quest lines and their tooltip too
local function QuestsByLevel(a, b)
    if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
    return a.title < b.title
end
local function QuestTooltip(T, guid, list)
    local titles = PR.Get(guid, "game.questTitles")
    local level = PR.Get(guid, "game.level")
    local function Line(q, right)
        local c = QUEST_COLOR[PR.QuestDifficulty(q.level, level) or ""] or WHITE_TEXT
        local text = (q.level and ("[" .. q.level .. "] ") or "") .. q.title
        if right then T:AddDoubleLine(text, right, c[1], c[2], c[3], 1, 1, 1) else T:AddLine(text, c[1], c[2], c[3]) end
    end
    local function Group(head, color, quests, sorted)
        T:AddLine(" ")
        T:AddLine(head, color[1], color[2], color[3])
        if #quests == 0 then T:AddLine("None", GREY, GREY, GREY); return end
        local out = {}
        for i, q in ipairs(quests) do
            out[i] = { id = q.id, level = q.level, at = q.at, title = titles and titles[q.id] or ("Quest " .. q.id) }
        end
        if sorted then table.sort(out, QuestsByLevel) end
        for _, q in ipairs(out) do Line(q, q.at and QuestAgo(q.at)) end
    end
    Group("Recently turned in", GOLD_TEXT, list.turnedIn, false)
    Group("Ready to turn in", GREEN_TEXT, list.ready, true)
    Group("Open", { GREY, GREY, GREY }, list.open, true)
end

-- The party panel's Others icons (Holger's pick A, 9 Dec 2026, round 15: like the potions tooltip): the class reagent's
-- name, "Reagent for Reincarnation" in grey (the spell it is for, in this client's language, game.spellNames; none for
-- Ammo), an empty line, then what the row says in its colour ("12 left", "None", "No spell uses it yet"); pet food the
-- same without the spell. key: the row's key, text and color: its value as the details panel shows it.
function PR.OthersTooltip(guid, key, text, color)
    local T = GameTooltip
    T:SetText(key, 1, 1, 1)
    local def = PR.REAGENTS[PR.Get(guid, "game.classFile") or ""]
    local spell = def and def.label == key and def.counts and def.counts[1].spells[1]
    if spell then
        local names = PR.Get(guid, "game.spellNames")
        local info = names and names[spell]
        T:AddLine("Reagent for " .. (info and info.name or ("Spell " .. spell)), GREY, GREY, GREY)
    end
    T:AddLine(" ")
    local c = color or (text == NO_SPELL and { GREY, GREY, GREY }) or WHITE_TEXT
    T:AddLine(text, c[1], c[2], c[3])
end
PR.NO_SPELL_TEXT = NO_SPELL

local function BarTooltip(tip, guid, host)
    local T = GameTooltip
    T:SetText(tip.title, 1, 1, 1)
    if tip.item == "spells" then VisitLine(T, guid) end
    local list = PR.Row(guid, tip.item)          -- the last list held, while a newer one is on its way too
    -- Held while the new one comes, but its totals aren't shown (223-alpha in game: "Counts: 19" under a bar that said
    -- 18 left, the bag changed since the last hover): the food tooltips say "Counts" alone, the bags their sizes, until
    -- the new list is here
    TIP.stale = list and PR.RowStatus(guid, tip.item) == "pending"
    if not list then T:AddLine(ROW_STATUS[PR.RowStatus(guid, tip.item)] or "Unknown", GREY, GREY, GREY)
    elseif not list.known then T:AddLine(NOT_GIVEN, GREY, GREY, GREY)
    elseif tip.item == "bagList" then BagsTooltip(T, guid, tip, list)
    elseif tip.item == "spells" then SpellsTooltip(T, guid, list); return
    elseif tip.item == "questList" then QuestTooltip(T, guid, list)
    elseif POTION_WORDS[tip.kind] then PotionTooltip(T, guid, tip, list)
    else FoodTooltip(T, guid, tip, list) end
    if tip.item == "bagList" then        -- the row opens the bag window (BagWindow.lua)
        local open = PR.BagWindowShows(tip.bagKind or "", host, guid)
        T:AddLine(open and PR.BAGS_CLOSE_TEXT or PR.BAGS_CLICK_TEXT, PR.HINT_COLOR[1], PR.HINT_COLOR[2], PR.HINT_COLOR[3])
    end
    if tip.scale then ShowBarScale(tip.scale, BarValue(guid, tip)) end
end
-- What a bar's tooltip shows changes when its row arrives or changes, or an item's name loads. Asks for the row too.
function PR.DetailsTipStamp(tip, guid)
    if tip == READINESS_TIP then return PR.Readiness(guid), PR.ReadinessStamp and PR.ReadinessStamp(guid) end
    if type(tip) == "table" and tip.equip then
        return PR.PlayerStamp(guid), tip.equip == "fit" and IsShiftKeyDown and IsShiftKeyDown() or false
    end
    if tip == REQUIRED_TIP then
        return PR.RowFp(guid, "addons"), PR.requiredStamp
    end
    if type(tip) == "table" and tip.perf then return PR.RowFp(guid, tip.perf), nil end
    if type(tip) == "table" and tip.head then return PR.HeaderTipStamp(tip, guid) end
    if tip == WEAPON_TIP then
        return PR.RowFp(guid, "weaponSkills"), PR.Get(guid, "game.level")
    end
    if type(tip) ~= "table" or not tip.item then return nil, nil end
    PR.AskOnDemand(guid, tip.item)
    if tip.item == "spells" then            -- the names in this client's language as they load
        PR.RefreshSpellNames(guid)
        return PR.RowFp(guid, tip.item) or PR.RowStatus(guid, tip.item), PR.UpdatedAt(guid, "game.spellNames")
    end
    if tip.item == "questList" then         -- the titles as they load, and the minutes of "4 min ago"
        PR.RefreshQuestTitles(guid)
        return PR.RowFp(guid, tip.item) or PR.RowStatus(guid, tip.item),
               (PR.UpdatedAt(guid, "game.questTitles") or 0) * 100000 + math.floor(PR.QuestServerTime() / 60)
    end
    return PR.RowFp(guid, tip.item) or PR.RowStatus(guid, tip.item), PR.UpdatedAt(guid, "game.items")
end

-- A side tab's hover (Holger's pick A, 8 Dec 2026: "build A"): under the player's name (TreePanel.lua) the readiness
-- hover, as it is, for that player: phrase, Score, Fix these, Improve these, what Readiness is. Without a score, the
-- badge's line: "No AllSet", "Checking...", "Offline for 28 min" (PR.BadgeTooltipLines). Filled again when the
-- player's cache, the settings, the required list or the offline minutes move (PR.DetailsTabTipStamp).
function PR.DetailsTabTooltip(guid)
    if PR.Readiness(guid) then ReadinessTooltip(guid, true); return end
    for _, l in ipairs(PR.BadgeTooltipLines(guid)) do GameTooltip:AddLine(l[1], l[2][1], l[2][2], l[2][3], true) end
end
function PR.DetailsTabTipStamp(guid)
    local _, minutes = PR.OfflineText(guid)
    return PR.PlayerStamp(guid) .. ":" .. PR.settingsStamp .. ":" .. PR.requiredStamp .. ":" .. PR.dropStamp .. ":"
        .. (minutes or 0)
end

-- What the tooltip checks compare a tooltip with its row by (TooltipChecks.lua): readiness, addons, perf, bags, counts
-- (food, drinks, potions), slot, durability or fit; nil for one they don't read (talents, spells, weapons, quests)
function PR.DetailsTipKind(tip)
    if tip == READINESS_TIP then return "readiness" end
    if tip == REQUIRED_TIP then return "addons" end
    if type(tip) ~= "table" then return nil end
    if tip.head then return tip.head end           -- "experience", "hearthstone", "mail" (Header.lua)
    if tip.equip then return tip.equip end         -- "durability", "fit"
    if tip.perf then return "perf" end
    if tip.item == "bagList" then return "bags" end
    if tip.item == "foodList" then return "counts" end
    if tip.slot and not tip.item then return "slot" end
end

-- The tooltips (only while the mouse is on them, so they may make strings). An item's slot: the slot in grey, the item
-- in its quality colour, the item level, then Durability, Fit with Age and Pawn under it, each in its colour, what
-- they are in grey, then Fit's scale. host: the window the row is on (the party panel's rows have the same
-- tooltips; the details panel when not given), for the click hints of the rows that open the bag and talent windows.
function PR.DetailsTooltip(tip, guid, host)
    local T = GameTooltip
    if type(tip) == "table" and tip.head then PR.HeaderTooltip(tip, guid); return end   -- header A's (Header.lua)
    if tip == REQUIRED_TIP then AddOnsTooltip(guid); return end
    if type(tip) == "table" and tip.perf then PERF.Tooltip(guid, tip); return end
    if tip == TALENTS_TIP then             -- the row opens the talent window (TalentWindow.lua)
        T:SetText(tip.title, 1, 1, 1)
        local open = PR.TalentWindowShows(host, guid)
        T:AddLine(open and PR.TALENTS_CLOSE_TEXT or PR.TALENTS_CLICK_TEXT, PR.HINT_COLOR[1], PR.HINT_COLOR[2], PR.HINT_COLOR[3])
        return
    end
    if tip == WEAPON_TIP then WeaponTooltip(guid); return end
    if tip == READINESS_TIP then ReadinessTooltip(guid); return end
    if type(tip) == "table" and tip.item then BarTooltip(tip, guid, host); return end
    if type(tip) == "table" and tip.equip then EQUIP_TIP.Show(tip.equip, guid); return end
    if type(tip) == "table" then
        local s, d = tip, tip.durability
        T:SetText(s.name, 0.6, 0.6, 0.6)
        T:AddLine(ItemName(guid, s), 1, 1, 1)
        T:AddLine(s.itemLevel and ("Item level " .. s.itemLevel) or "Item level unknown", 1, 1, 1)
        local up = PR.Row(guid, "pawn")
        if up and up.known and PR.UpgradeSlots(guid, up)[s.slot] and not up.percent[s.slot] then
            T:AddLine(PR.UPGRADE_SOME_TEXT:format(up.agree[s.slot] or 1, up.scales or 1), 0.25, 0.9, 0.25)
        end
        local sw = SlotWear(guid, s.slot) or NO_WEAR
        local age, wear, a = sw.age, sw.wear, sw.a
        -- Durability, then Fit with Age and Pawn indented under it (Holger, 9 Dec 2026), an empty line before and
        -- after; then the explanation in grey; then Fit's scale. The hammer before Durability while the slot has one
        T:AddLine(" ")
        -- an item without durability (d nil: a ring, an idol) has no Durability line
        if d then
            local c = TextColor("durability", d[1], d[2]) or WHITE_TEXT
            local hammer = EQUIP_TIP.Hammer(sw.dur)
            T:AddDoubleLine((hammer and ("|T" .. PR.REPAIR_ICON .. ":14|t ") or "") .. "Durability",
                            PR.DurabilityWords(d), 1, 1, 1, c[1], c[2], c[3])
        elseif d == false then
            T:AddDoubleLine("Durability", "Unknown", 1, 1, 1, 0.6, 0.6, 0.6)
        end
        if wear then
            local c = WearText(wear)
            T:AddDoubleLine("Fit", select(2, Left(wear)), 1, 1, 1, c[1], c[2], c[3])
        else
            T:AddDoubleLine("Fit", "Unknown", 1, 1, 1, 0.6, 0.6, 0.6)
        end
        if age then
            local c = WearText(a)
            T:AddDoubleLine(CHILD .. "Age", PR.AgeWord(a) or Levels(age), 1, 1, 1, c[1], c[2], c[3])
        else
            T:AddDoubleLine(CHILD .. "Age", age == false and "None" or "Unknown", 1, 1, 1, 0.6, 0.6, 0.6)
        end
        if sw.p then
            local c = WearText(sw.p)
            T:AddDoubleLine(CHILD .. "Pawn", PR.PAWN_WORDS:format(sw.pct), 1, 1, 1, c[1], c[2], c[3])
        end
        T:AddLine(" ")
        local text = d ~= nil and PR.WEAR_TEXT or sw.relic and not sw.p and PR.RELIC_TEXT or PR.AGE_ONLY_TEXT
        T:AddLine(text, EXPLAIN[1], EXPLAIN[2], EXPLAIN[3], true)
        ShowScale("fit", wear and (100 - Whole(wear)) or nil)
        return
    end
    if type(tip) == "number" then          -- an empty slot
        T:SetText(PR.SlotName(tip), 0.6, 0.6, 0.6)
        local sw = SlotWear(guid, tip) or NO_WEAR
        if sw.fill then                             -- counts as an item at 0%
            local o = TextColor("later") or WHITE_TEXT
            T:AddLine("Not equipped", o[1], o[2], o[3])
            local c = WearText(100)
            T:AddDoubleLine("Fit", "0%", 1, 1, 1, c[1], c[2], c[3])
        else
            local can = sw.unusable
            if can then       -- Holger's pick B: what they could learn for it, or that their class has none
                T:AddLine("No weapon skill for it", 1, 1, 1)
                if #can > 0 then
                    T:AddLine(table.concat(can, ", ") .. ": not learned", 0.6, 0.6, 0.6, true)
                else
                    T:AddLine((PR.Get(guid, "game.class") or "This class") .. ": none to learn", 0.6, 0.6, 0.6, true)
                end
            else
                T:AddLine(Empty(tip, PR.GameState(guid).level), 1, 1, 1)
            end
        end
        local up = PR.UpgradeSlots(guid)
        if up and up[tip] then T:AddLine(PR.UPGRADE_TEXT, 0.25, 0.9, 0.25) end
        return
    end
end

-- The paper doll (Holger, 3 Dec 2026): every slot where the game's character window has it, around a figure, in the
-- game's own slot frames. An item: its icon, framed in its quality colour from Common up as in the character window, a
-- bar up the slot's inner side that fills with what is left of it (100% minus its wear & tear), green, yellow or red by wear &
-- tear; no bar while neither its durability nor its age is known. An empty slot: the game's empty slot picture; a slot
-- no item fits yet at the player's level: dimmed, a dashed grey frame and the level it opens at.
local EMPTY_ICON = { "Head", "Neck", "Shoulder", "Shirt", "Chest", "Waist", "Legs", "Feet", "Wrists", "Hands",
                     "Finger", "Finger", "Trinket", "Trinket", "Chest", "MainHand", "SecondaryHand", "Ranged", "Tabard" }
for i, n in ipairs(EMPTY_ICON) do EMPTY_ICON[i] = "Interface\\PaperDoll\\UI-PaperDoll-Slot-" .. n end
local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local LATER = { 0.45, 0.45, 0.45 }
local numberText = {}
local function Number(n) numberText[n] = numberText[n] or tostring(n); return numberText[n] end
local function DollRow(rows, guid, row)
    local e = pool.Doll(rows)
    local items, level = PR.Get(guid, "game.items"), PR.GameState(guid).level
    local upgrades = PR.UpgradeSlots(guid)
    local sw = PR.SlotWear(guid)
    -- red only while the items check is red (Checks.lua: red means not ready; its rule switched off, orange)
    local itemsRed = PR.CheckGrade and PR.CheckGrade(guid, "items") == "bad"
    local function SlotColor(w, weight)
        local c = WearColor(w)
        if c == RED and not (itemsRed and weight > 0) then return YELLOW end
        return c
    end
    for _, slot in ipairs(PR.EQUIPMENT_SLOTS) do
        local s = row.slots[slot]
        local ws = sw and sw.slots[slot] or NO_WEAR
        if s then
            local wear = ws.wear
            local it = s.itemID and items and items[s.itemID]
            local icon = it and it.icon or UNKNOWN_ICON
            local q = it and it.quality
            -- the bar: the item's Fit (Holger, 9 Dec 2026); the hammer: its durability below 50%
            pool.Cell(e, slot, icon, q and q >= 1 and QUALITY_RGB[q] or nil, nil, nil, false, false, s,
                      wear and (100 - wear) / 100, wear and SlotColor(wear, ws.weight or 0), upgrades and upgrades[slot],
                      EQUIP_TIP.Hammer(ws.dur))
        else
            local first = FIRST_LEVEL[slot]
            local later = first and level and level < first
            -- an empty slot gets the arrow too (Holger, 4 Dec 2026): a one-handed weapon in the bags with the off hand
            -- empty is a Pawn upgrade for the off hand, and the arrow showed nowhere
            -- one the player could fill: an empty bar, an item at 0% (Holger's pick B, 4 Dec 2026)
            local fill = not later and ws.fill
            -- one the player can't use (Holger's pick B, 4 Dec 2026): dimmed in a dashed frame, like one that opens later,
            -- with no level in the corner
            local off = later or ws.unusable ~= nil
            pool.Cell(e, slot, EMPTY_ICON[slot], off and LATER or nil, later and Number(first) or nil,
                      later and LATER or nil, off, off, slot, fill and 0 or nil, fill and SlotColor(100, 1) or nil,
                      upgrades and upgrades[slot])
        end
    end
end

-- The Fit tooltip with Shift held (Holger, 3 Dec 2026: "all of the explainer in the tooltip on shift", then only its
-- two charts; Fit's since 9 Dec 2026, durability's line gone): side by side, what age and Pawn leave of an item (one
-- curve, worn out at the bottom in red like every Fit bar, read on two lanes below it: the age limit's fractions and
-- how much better Pawn's upgrade is; a dot per item of this player's at its age in its quality colour, a green-edged
-- one at its Pawn upgrade) and the age limit by level per rarity, marked at the player's level. Laid over empty lines
-- like the item scale.
local CHART_COL_W, CHART_GAP, PLOT_H, LIMIT_PLOT_W = 230, 20, 110, 100
local CHARTS_W = 2 * CHART_COL_W + CHART_GAP
local RARITY_NAMES = { [0] = "Poor", "Common", "Uncommon", "Rare", "Epic", "Legendary" }
local charts
local function ChartsFrame()
    if charts then return charts end
    charts = PR.TooltipOverlay(CHARTS_W)
    PR.wearCharts = charts
    return charts
end
local CHART_NOTE = { 0.6, 0.6, 0.6 }
local GRID, AXIS, DOT_EDGE = { 1, 1, 1, 0.15 }, { 0.75, 0.75, 0.75 }, { 0, 0, 0 }
local PAWN_EDGE = { 0.25, 0.9, 0.25 }
local function Fraction(n)
    if n == 0.25 then return "1/4 limit" elseif n == 0.5 then return "1/2 limit" elseif n == 1 then return "limit" end
    return "0"
end
-- Where Pawn's percent sits on the age limit's lane: 5% at a quarter, 10% at half, 20% at the limit (PR.PawnWear's bends)
local function PawnX(pct)
    if pct <= PR.PAWN_WARN then return pct / PR.PAWN_WARN * 0.25 end
    if pct <= PR.PAWN_RED then return 0.25 + (pct - PR.PAWN_WARN) / (PR.PAWN_RED - PR.PAWN_WARN) * 0.25 end
    return math.min(1, 0.5 + (pct - PR.PAWN_RED) / (PR.PAWN_MAX - PR.PAWN_RED) * 0.5)
end
-- The items Fit counts with a known age: { x, share, quality, pawn }, and a second dot for each with a Pawn share;
-- only while the tooltip is built
local function AgedItems(guid)
    local sw, out = PR.SlotWear(guid), {}
    if not sw then return out end
    for _, slot in ipairs(PR.EQUIPMENT_SLOTS) do
        local it = sw.slots[slot]
        if it.item and it.weight > 0 and it.age then
            out[#out + 1] = { x = math.min(1, it.age / it.limit), share = it.a, quality = it.quality }
        end
        if it.item and it.weight > 0 and it.p then
            out[#out + 1] = { x = PawnX(it.pct), share = it.p, quality = it.quality, pawn = true }
        end
    end
    return out
end
function PR.ShowWearCharts(guid)
    local f = ChartsFrame()
    f.Reset()
    local red, level, WEAR_YELLOW = PR.WEAR_RED, PR.GameState(guid).level, PR.WEAR_WARN
    -- Left: what age leaves of an item
    local head = 0
    f.Text("GameFontNormal", 0, head, "Age and Pawn")
    local t1 = f.Text("GameFontHighlightSmall", 0, head - 16, ("What age or Pawn leaves of an item's Fit: %d%% at a "
        .. "quarter of its age limit or %d%% better in the bags, %d%% at half or %d%% better, %d%% from the limit or "
        .. "%d%% better on. The lower one counts."):format(100 - WEAR_YELLOW, PR.PAWN_WARN, 100 - red, PR.PAWN_RED,
        100 - PR.AgeWearMax(red), PR.PAWN_MAX), "TOPLEFT", CHART_COL_W, CHART_NOTE)
    -- Right: the age limit by level, per rarity
    local rx = CHART_COL_W + CHART_GAP
    f.Text("GameFontNormal", rx, head, level and ("Age limit at level %d"):format(level) or "Age limit")
    local t2 = f.Text("GameFontHighlightSmall", rx, head - 16,
        "20 levels up to level 10, down to 8 at level 60, times the item's rarity.", "TOPLEFT", CHART_COL_W, CHART_NOTE)
    local top = head - 16 - math.max(t1:GetStringHeight(), t2:GetStringHeight()) - 14
    -- the left plot: x a share of the age limit, y what is left (100% at the top)
    local lx, lw = 30, CHART_COL_W - 40
    local function LX(share) return lx + share * lw end
    local function LY(left) return top - (100 - left) * PLOT_H / 100 end
    local sc = Scale("wear")
    local c1, c2, c3 = sc and sc.colors[1] or NEUTRAL, sc and sc.colors[2] or NEUTRAL, sc and sc.colors[3] or NEUTRAL
    local bands = { { 100, 100 - WEAR_YELLOW, c1 }, { 100 - WEAR_YELLOW, 100 - red, c2 }, { 100 - red, 0, c3 } }
    for _, b in ipairs(bands) do
        f.Rect(lx, LY(b[1]), lw, LY(b[1]) - LY(b[2]), { b[3][1], b[3][2], b[3][3], 0.22 }, "BACKGROUND")
    end
    for _, v in ipairs({ 100, 100 - WEAR_YELLOW, 100 - red, 0 }) do
        f.Line(lx, LY(v), lx + lw, LY(v), GRID, 1)
        f.Text("GameFontDisableSmall", lx - 3, LY(v) + 5, v .. "%", "TOPRIGHT")
    end
    local PAWN_TICK = { [0] = "0%", [0.25] = PR.PAWN_WARN .. "%", [0.5] = PR.PAWN_RED .. "%", [1] = PR.PAWN_MAX .. "% better" }
    for _, x in ipairs({ 0, 0.25, 0.5, 1 }) do
        local point = x == 1 and "TOPRIGHT" or x == 0 and "TOPLEFT" or "TOP"
        f.Line(LX(x), top, LX(x), LY(0), GRID, 1)
        f.Text("GameFontDisableSmall", LX(x), LY(0) - 3, Fraction(x), point)
        f.Text("GameFontDisableSmall", LX(x), LY(0) - 15, PAWN_TICK[x], point, nil, PAWN_EDGE)
    end
    local curve = { { 0, 100 }, { 0.25, 100 - WEAR_YELLOW }, { 0.5, 100 - red }, { 1, 100 - PR.AgeWearMax(red) } }
    local GOLD = { 1, 0.82, 0 }
    for i = 1, 3 do
        f.Line(LX(curve[i][1]), LY(curve[i][2]), LX(curve[i + 1][1]), LY(curve[i + 1][2]), GOLD, 2.5)
    end
    f.Text("GameFontNormalSmall", LX(0.74), LY(10), "Age, Pawn", "TOPRIGHT")
    for _, it in ipairs(AgedItems(guid)) do
        local x, y = LX(it.x), LY(100 - it.share)
        local c = QUALITY_RGB[it.quality] or QUALITY_RGB[1]
        f.Rect(x - 4, y + 4, 8, 8, it.pawn and PAWN_EDGE or DOT_EDGE, "OVERLAY")
        f.Rect(x - 3, y + 3, 6, 6, c, "OVERLAY")
    end
    -- the right plot: wearer level 1 to 60 across, the age limit up to 40 levels (Legendary reaches 35)
    local px = rx + 22
    local function PX(lv) return px + (lv - 1) * LIMIT_PLOT_W / 59 end
    local function PY(n) return top - (40 - n) * PLOT_H / 40 end
    for _, n in ipairs({ 0, 10, 20, 30, 40 }) do
        f.Line(px, PY(n), px + LIMIT_PLOT_W, PY(n), GRID, 1)
        f.Text("GameFontDisableSmall", px - 3, PY(n) + 5, tostring(n), "TOPRIGHT")
    end
    for _, lv in ipairs({ 1, 10, 30, 60 }) do
        f.Text("GameFontDisableSmall", PX(lv), PY(0) - 3, tostring(lv), "TOP")
    end
    if level then f.Line(PX(math.min(60, level)), top, PX(math.min(60, level)), PY(0), AXIS, 1) end
    -- the rarity labels, one under the other, never on top of each other, the lowest no lower than the plot's bottom
    local labelYs, labelY = {}, nil
    for q = 5, 0, -1 do
        labelY = math.min(PY(PR.AgeLimit(60, q)) + 6, labelY and labelY - 12 or 0)
        labelYs[q] = labelY
    end
    local lift = math.max(0, PY(0) + 10 - labelYs[0])
    for q = 5, 0, -1 do
        local c = QUALITY_RGB[q]
        f.Line(PX(1), PY(PR.AgeLimit(1, q)), PX(10), PY(PR.AgeLimit(10, q)), c, 2)
        f.Line(PX(10), PY(PR.AgeLimit(10, q)), PX(60), PY(PR.AgeLimit(60, q)), c, 2)
        if level then
            local y = PY(PR.AgeLimit(level, q))
            f.Rect(PX(math.min(60, level)) - 3, y + 3, 6, 6, c, "OVERLAY")
        end
        f.Text("GameFontHighlightSmall", PX(60) + 8, labelYs[q] + lift,
            ("%s x%s"):format(RARITY_NAMES[q], ("%g"):format(PR.RARITY_LIFE[q])), "TOPLEFT", nil, c)
    end
    f.Place(-(PY(0)) + 28)
end


-- Equipment (Holger, 9 Dec 2026: Condition split in two): Durability, a bar of the most worn item's durability left,
-- "10%" (the percentage only), its colour the durability check's; "Broken" at 0, red, the bar empty; "None" in grey
-- with nothing with durability equipped. Fit, a bar of what age, Pawn and the empty slots leave, "27%", its colour the
-- fit check's. Then the paper doll. Without the row: Durability says why, where its value would be.
local function EquipmentGroup(guid)
    local row = PR.Gear(guid)
    if not (row and row.known) then        -- both keys, in their places, with the one reason
        local why = row and NOT_GIVEN or Status(guid, "equipment")
        local rows = L()
        Add(rows, "Durability", why)
        Add(rows, "Fit", why)
        return Grp("Equipment", rows)
    end
    local rows = L()
    local t = PR.WearTotals(guid)
    if t and t.lowDur then
        local d = row.slots[t.lowDurSlot] and row.slots[t.lowDurSlot].durability
        pool.KeyTip(Bar(rows, "Durability", PR.DurabilityText(t, d), t.lowDur, 100, CheckBar(guid, "durability")),
                    EQUIP_TIP.durability)
    elseif t and t.durNone then
        Look(Add(rows, "Durability", "None"), PR.HINT_COLOR)
    else
        Add(rows, "Durability", PR.Row(guid, "durability") and "Unknown" or Status(guid, "durability"))
    end
    if t and t.wear then
        local left, text = Left(t.wear)
        pool.KeyTip(Bar(rows, "Fit", text, left, 100, CheckBar(guid, "fit")), EQUIP_TIP.fit)
    else
        Add(rows, "Fit", "Unknown")
    end
    DollRow(rows, guid, row)
    return Grp("Equipment", rows)
end

-- The group's members as side tabs (Holger, 3 Dec 2026), in group order, from the cache; none for a player alone
-- in the order of the game's party frames (PR.FrameOrder, read into the cache as game.frameOrder)
local tabs, tabPool = {}, {}
local function ByUnit(a, b)
    if a.order ~= b.order then return a.order < b.order end
    return a.guid < b.guid
end
-- What the side tabs show changes only with these keys or a player leaving (review PR 5: 40 players' tabs were read
-- and sorted on every redraw)
local TAB_KEYS = { "game.unit", "game.frameOrder", "game.classFile", "game.displayName", "game.name", "game.status" }
function PR.DetailsTabsStamp()
    local n = PR.dropStamp
    for i = 1, #TAB_KEYS do n = math.max(n, PR.KeyStamp(TAB_KEYS[i])) end
    return n
end
local tabsFor, tabsOpen
local function Tabs(open)
    local stamp = PR.DetailsTabsStamp()
    if stamp == tabsFor and open == tabsOpen then return tabs, stamp end
    tabsFor, tabsOpen = stamp, open
    local n = 0
    for guid in PR.EachPlayer() do
        local unit = PR.Get(guid, "game.unit")
        if unit then
            n = n + 1
            local t = tabPool[n] or {}
            tabPool[n] = t
            t.guid, t.order, t.open = guid, PR.Get(guid, "game.frameOrder") or 99, guid == open
            t.class = PR.Get(guid, "game.classFile")
            t.name = PR.Get(guid, "game.displayName") or PR.Get(guid, "game.name")
            t.offline = PR.Get(guid, "game.status") == "offline"          -- its crest greyed
            tabs[n] = t
        end
    end
    for i = #tabs, n + 1, -1 do tabs[i] = nil end
    if n < 2 then for i = n, 1, -1 do tabs[i] = nil end end
    table.sort(tabs, ByUnit)
    return tabs, stamp
end

-- The header's third line, under the location: the readiness phrase in its grade's colour (Holger's option A, 6 Dec
-- 2026; option D, leading the location, until then: "Ready enough, I suppose in Teldrassil" didn't read), "Properly
-- ready"; nil without a phrase (Checking, no AllSet, Offline, no grades): no third line
local function Phrase(guid)
    local p = PR.ReadinessPhrase and PR.ReadinessPhrase(guid)
    return p and PR.ColorText(p.text, PR.GRADE_TEXT[p.grade])
end

-- Everything the details panel shows for one player, or nil if they are not in the group any more
local model = { groups = {}, head = {} }
function PR.DetailsPanelModel(guid)
    if not (PR.HasPlayer(guid) and PR.Get(guid, "game.unit")) then return nil end
    Reuse()
    local g = model.groups
    model.name = PR.Get(guid, "game.displayName") or PR.Get(guid, "game.name")
    model.class = PR.Get(guid, "game.classFile")
    model.unit = PR.Get(guid, "game.unit")
    -- the character in 3D between the slots while the game draws it, redrawn when their equipment changes
    model.figureUnit = PR.Get(guid, "game.visible") and model.unit or nil
    model.figureGear = PR.RowFp(guid, "equipment")
    local state = PR.GameState(guid)
    model.sub1 = LevelClass(state.level, state.class, model.class)
    -- Offline (Holger's pick A1, 6 Dec 2026, instead of every row "Unknown"): no categories, no location, the face
    -- greyed, and one picture in their place, the class medallion greyed over "Offline for 28 min" (PR.OfflineText)
    local offline = PR.State(guid) == "offline"
    model.offline = offline
    model.notice = offline and PR.OfflineText(guid) or nil
    -- Header A (Header.lua): the level on the portrait, the class and phrase, the zone and the Hearthstone, the
    -- experience bar and the envelope; the last three only from an online player's own AllSet
    local head = PR.HeaderModel(guid, model.head, not offline)
    model.head = head
    head.name, head.offline, head.stateText = model.name, offline, nil
    if offline then
        model.sub2, model.sub3 = nil, nil
        head.zone, head.phrase, head.phraseTip = nil, nil, nil
        g[1] = nil
    else
        model.sub2 = state.zone or "Location unknown"
        model.sub3 = Phrase(guid)
        model.sub3Tip = READINESS_TIP
        head.zone, head.phrase, head.phraseTip = model.sub2, model.sub3, READINESS_TIP
        g[1], g[2], g[3], g[4], g[5], g[6], g[7] = SystemGroup(guid), TalentsGroup(guid), BagsGroup(guid),
                                                   ConsumablesGroup(guid), QuestsGroup(guid), EquipmentGroup(guid), nil
    end
    model.tabs, model.tabsStamp = Tabs(guid)
    return model
end

local f = PR.NewTreePanel({ frameName = "AllSetDetailsPanel",
                            posKey = "detailsPos", keyW = KEY_W, valueW = VALUE_W,
                            crestSize = CREST, figureW = FIGURE_W,
                            model = function(guid) return PR.DetailsPanelModel(guid) end,
                            tooltip = function(tip, guid) PR.DetailsTooltip(tip, guid) end,
                            tipStamp = function(tip, guid) return PR.DetailsTipStamp(tip, guid) end,
                            tipKind = function(tip) return PR.DetailsTipKind(tip) end,
                            -- how a row's words move when they change (PR.ROW_MOTION)
                            textKind = function(key, tip) return PR.TextMotion(key, tip) end,
                            -- the side tabs' hover: that player's readiness under their name
                            tabTip = { show = function(guid) PR.DetailsTabTooltip(guid) end,
                                       stamp = function(guid) return PR.DetailsTabTipStamp(guid) end,
                                       kind = function(guid) return PR.Readiness(guid) and "readiness" or nil end },
                            -- a Bags row opens that player's bags of its type (BagWindow.lua, Holger, 4 Dec 2026)
                            click = function(tip, guid)
                                if type(tip) == "table" and tip.item == "bagList" and PR.ToggleBagWindow then
                                    PR.ToggleBagWindow(tip.bagKind or "", PR.detailsPanel)
                                elseif tip == TALENTS_TIP and PR.ToggleTalentWindow then
                                    PR.ToggleTalentWindow(PR.detailsPanel)   -- the Talent trees row (TalentWindow.lua)
                                end
                            end,
                            clickable = function(tip)
                                return tip == TALENTS_TIP or type(tip) == "table" and tip.item == "bagList"
                            end,
                            selected = function(tip)
                                if tip == TALENTS_TIP then return PR.TalentWindowShows ~= nil and PR.TalentWindowShows() end
                                return type(tip) == "table" and tip.item == "bagList" and PR.BagWindowShows ~= nil
                                    and PR.BagWindowShows(tip.bagKind or "")
                            end,
                            update = function(guid) return PR.RefreshMember(guid) end,
                            stamp = function(guid) return PR.DetailsPanelStamp(guid) end,
                            refresh = function() PR.RefreshDetailsPanel() end })
PR.detailsPanel = f

-- Redrawn twice a second and on PR.Changed only when this moved (review PR 5, 5 Dec 2026): the shown player's cache
-- (every key, and rows announced), the side tabs, the settings (the durability minimum, rules on or off) and the
-- required list, and for an offline player the whole minutes they have been offline. Everything the model shows comes
-- from those; Shift and a row fetched on hover change only a tooltip (PR.DetailsTipStamp). Five numbers, compared one
-- by one: no string is made.
function PR.DetailsPanelStamp(guid)
    local _, minutes = PR.OfflineText(guid)          -- "Offline for 28 min" counts up while nothing else changes
    -- and the Hearthstone's minutes count down (its icon turns plain when it is ready): both in one number
    return PR.PlayerStamp(guid), PR.DetailsTabsStamp(), PR.settingsStamp, PR.requiredStamp,
           (minutes or 0) * 100000 + (PR.HearthMinutes(guid) or 99999)
end

-- Tell the watch what the windows show (Watch.lua, PR.Showing): the player, the talent and bag windows' rows, and
-- whether the mouse is on the panel; now: opened or switched by the mouse or a command
f.showingItems = {}       -- (on the frame: the file's main chunk is at Lua's 200 locals)
function f.ReportShowing(now)
    if not PR.Showing then return end
    local open, items = f:IsShown(), f.showingItems
    items.talents = open and PR.TalentWindowShows ~= nil and PR.TalentWindowShows(f) or nil
    items.bagContents = open and PR.bagWindow ~= nil and PR.bagWindow:IsShown() and PR.bagWindow.host == f or nil
    -- The Bags rows' list, fetched while the panel shows the player and pushed with each change (223-alpha in game:
    -- fetched only on a hover, the list held was an hour old when the next hover came)
    items.bagList = open or nil
    if open and f.guid then PR.AskOnDemand(f.guid, "bagList") end
    PR.Showing("details", open and f.guid or nil, items, open and f:IsMouseOver() or false, now)
end

function PR.RefreshDetailsPanel()
    f.Tick()
    f.ReportShowing()                                 -- the player it shows may have changed
    PR.RefreshBagWindow()
    PR.RefreshTalentWindow()
end
function PR.HideDetailsPanel()
    f:Hide()
    PR.Motion.Settle(f)                               -- closed mid-way: everything at its target (OnHide does it too)
    PR.HideWindowsOf(f)
    f.ReportShowing()
end

-- Opens where it was last dragged to; until then next to what was clicked: below and left of the
-- minimap button
function PR.ShowDetailsPanel(guid, anchor, below)
    f:ShowFor(guid, anchor and function(panel)
        if below then panel:SetPoint("TOPRIGHT", anchor, "BOTTOMLEFT", 0, 0)
        else panel:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 8, 0) end
    end)
    f.ReportShowing(true)
end
-- Closed any way (Esc too, which calls no function of ours): the watch hears it at once
f:HookScript("OnHide", function() f.ReportShowing() end)

-- The minimap button: your own details panel, in a group or not
function PR.ShowOwnDetailsPanel(anchor, below)
    local me = PR.Call("RefreshSelf")
    if me then PR.ShowDetailsPanel(me, anchor, below) end
end

-- Shift pressed or let go while the Fit tooltip shows: filled again at once, not only on the
-- panel's next redraw
local shiftWatch = CreateFrame("Frame")
shiftWatch:RegisterEvent("MODIFIER_STATE_CHANGED")
shiftWatch:SetScript("OnEvent", function()
    local owner = GameTooltip and GameTooltip:IsShown() and GameTooltip:GetOwner()
    local panel = owner and owner.tip == EQUIP_TIP.fit and owner.allsetPanel
    if panel and panel.TipEnter and owner:IsShown() then panel.TipEnter(owner) end
end)
