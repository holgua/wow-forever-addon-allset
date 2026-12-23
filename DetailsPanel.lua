-- Layer: presentation
-- AllSet: the details panel, what a player needs to know about one player, without sources, ages, versions and
-- network. The minimap button opens it for yourself, the side tabs for the other players. The header is
-- the game's character window's (Holger, 3 Dec 2026): the round portrait over the top left corner, the name in gold,
-- "Level 22 Paladin" (the class in its class colour) and the location in grey below it. Categories:
--   System     AddOns: a bar "1/3", the required add-ons loaded out of all of them, green or red; hovering lists them,
--              then every other add-on, with their versions or why not loaded. Framerate "41 fps" and Network
--              "85 ms": the Avg of the last 15 minutes, green, orange or red; hovering shows Min, Avg and Max
--   Talents    Unspent talent points: "None" in green or "2 unspent" in red; Spells to learn: "None" in green, the
--              number, or "7, 2 new" when spells came in after the last class trainer visit; a tooltip lists them;
--              Weapon skills: a bar "5/14", always green, a tooltip with where to learn the rest
--   Bags       Bags: a bar "46/54 used" (used slots of the backpack and every normal bag together), one per type of
--              special bag ("Reagent Bag: 2/6 used"), filled by used slots, the number its text names (Holger, 23 Dec 2026):
--              green, yellow, red by the free slots a run needs.
--   Consumables  Buff food, Drinks, Healing potions and Mana potions each a bar "3 left" (Drinks
--              and Mana potions only with mana), filled by what is left: green, yellow, red; the class reagent
--              (Ammo, Soul Shard, Ankh, Rebirth seeds) for a class that has one: "12 left" in green, "None" in red.
--   Equipment  The paper doll: every slot where the game's character window has it, the item's icon and age
-- Reads only the cache, formats only: no rule results. Where a row says whether something needs attention, a bar's
-- colour or a coloured text says so (Holger, 3 Dec 2026: no icons, the colours say it). The window is TreePanel.lua's:
-- categories, columns, dragged anywhere and opened there from then on.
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
-- Since 15 Dec 2026 (Holger, calm-party-rows round 13: every cell with no grade one grey bar, the dark grey of a folded
-- lamp with no grade) a bar with no grade is warm grey, #5a554e, on that lamp's dark grey, its words grey (PR.PaintBar);
-- the Quest log's quests not yet ready stay gun metal (QUEST_TAIL)
local NEUTRAL = { 0.353, 0.333, 0.306 }
local QUEST_TAIL = { 0.4, 0.45, 0.5 }
local GREEN_TEXT, RED_TEXT = PR.GRADE_TEXT.good, PR.GRADE_TEXT.bad          -- coloured text (Badges.lua)
local ORANGE_TEXT = PR.GRADE_TEXT.warn
local WHITE_TEXT = { 1, 1, 1 }

-- Colours come from grades (Grades.lua, the rules layer): the panel turns "good", "warn" and "bad" into a colour and
-- decides nothing itself. Without grades a bar is neutral grey and a text white: plain state (the layer rule).
local BAR_COLOR = { good = GREEN, warn = YELLOW, bad = RED }
PR.GRADE_BAR = BAR_COLOR           -- the tooltip checks read a bar's grade from its colour (TooltipChecks.lua)
-- How lit a bar's track is (Holger, 15 Dec 2026, calm-party-rows round 12: "lit means look here"): a yellow or red
-- bar's track at 62% of its colour, so a problem lights up whatever its fill; a green one's dim, at 24%; one with no
-- grade 68% of its warm grey, the no-grade lamp's dark grey (0.25, 0.24, 0.22: bright enough to tell an empty track
-- from the black behind it). Returns the light and whether the colour is a grade's.
do
    local light = { [GREEN] = 0.24, [YELLOW] = 0.62, [RED] = 0.62 }
    PR.BAR_UNLIT, PR.BAR_NONE_LIGHT = light[GREEN], 0.68
    function PR.BarLight(color)
        local l = light[color]
        if l then return l, true end
        return PR.BAR_NONE_LIGHT, false
    end
end
PR.BAR_NEUTRAL = NEUTRAL           -- a lamp with no grade (PartyPanel.lua) is a no-grade bar's track
local TEXT_COLOR = { good = GREEN_TEXT, warn = ORANGE_TEXT, bad = RED_TEXT }
local function Grade(kind, ...) return PR.Grade and PR.Grade(kind, ...) end
local function BarColor(kind, ...) return BAR_COLOR[Grade(kind, ...)] or NEUTRAL end
local function TextColor(kind, ...) return TEXT_COLOR[Grade(kind, ...)] end       -- nil: white
-- A graded row's colour is its check's (Checks.lua, the one place that judges, Holger, 7 Dec 2026), the same grade the
-- readiness score, its tooltip and the badge read: a bar's fill, or a text's colour (nil: white)
local function CheckBar(guid, id) return BAR_COLOR[PR.CheckGrade and PR.CheckGrade(guid, id)] or NEUTRAL end
local function CheckText(guid, id) return TEXT_COLOR[PR.CheckGrade and PR.CheckGrade(guid, id)] end

-- System (Holger, 7 Dec 2026; the AddOns category with two rows, Required and Others, until then). AddOns: a bar of the
-- required add-ons the player has loaded out of all of them, "1/3", green when all are, orange otherwise (never red,
-- Holger, 22 Dec 2026); the required ones are AllSet and the add-ons this client requires (PR.Required: Pawn and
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
    addonsLast.text = ("%d/%d"):format(req.have, req.n)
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
-- words count or flip; text: they count or flip; perf: a bar or words that move at most once every 2 s (Framerate,
-- Network: bars since 15 Dec 2026); snap: at once, on purpose. A special bag's row is keyed by the game's name for its type: a bar.
PR.ROW_MOTION = {
    AddOns = "bar", Framerate = "perf", Network = "perf",
    ["Unspent talent points"] = "bar", ["Spells to learn"] = "bar", ["Weapon skills"] = "bar",
    Bags = "bar",
    ["Buff food"] = "bar", Drinks = "bar", ["Healing potions"] = "bar", ["Mana potions"] = "bar", ["Pet food"] = "bar",
    Ammo = "bar", ["Soul Shard"] = "bar", Ankh = "bar", ["Rebirth seeds"] = "bar",
    ["Weapon poison"] = "bar", Others = "text",
    ["Quest log"] = "bar", Durability = "bar", Fit = "bar",
    -- the quest panel's (QuestPanel.lua, PR.QUEST_PANEL_ROWS)
    ["Quest page"] = "snap", ["Quest objective"] = "text", ["Quest progress"] = "bar", ["Quest states"] = "text",
    ["Quest rewards"] = "text",
    -- the party panel's folded rows (PartyPanel.lua, PR.PARTY_FOLD_ROWS): a lamp's colour glides as a bar's, the Quests
    -- lamp's fill too
    Lamp = "bar", ["Quest log lamp"] = "bar",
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

-- Framerate and Network (Holger's pick A, 7 Dec 2026): the Avg of the last 15 minutes, "41 fps", "85 ms", a bar in its
-- check's colour (Network's from Avg and Max together, since 22 Dec 2026) since 15 Dec 2026 (calm-party-rows round 12:
-- Framerate fills up over 0 to 60 fps, Network with the ms over 0 to 600, more is full; PR.GradeFull); the tooltip Min,
-- Avg and Max (the 5th, 50th and 95th percentile, Performance.lua) under
-- "Framerate, last 15 min" (the minutes sampled, fewer right after a login). "Measuring..." before the first
-- sample (the waiting rule); the row's status, as every row, while there is no row. One table, PERF.Row and
-- PERF.Tooltip in it: the file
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
    if r.none then Bar(rows, p.key, PR.MEASURING, 0, 1, NEUTRAL); return end      -- an empty grey bar (15 Dec 2026)
    local full = PR.GradeFull(name)
    pool.KeyTip(Bar(rows, p.key, Text(name, p.unit, r.avg), math.min(r.avg, full), full, CheckBar(guid, name)), p.tip)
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
-- "None" in green, else the number on a grey bar (leaving a spell out is the player's choice), "7, 2 new" when spells
-- came in after the last visit, grey too: they don't count in readiness (Holger, 22 Dec 2026);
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
        if t and t.seen == false then            -- an empty grey bar, as every value with no grade (15 Dec 2026)
            Bar(rows, SPELLS_KEY, NO_VISIT, 0, 1, NEUTRAL)
            return
        end
        Add(rows, SPELLS_KEY, not t and PR.RowStatus(guid, "trainer") == "pending" and ROW_STATUS.pending or "Unknown")
        return
    end
    local key = t.new and ("%d_%s"):format(t.count, t.newCount or "?") or t.count
    countText[key] = countText[key] or (t.count == 0 and "None" or not t.new and tostring(t.count)
        or t.newCount and ("%d, %d new"):format(t.count, t.newCount) or (t.count .. ", new spells"))
    local full = PR.GradeFull("spells")
    pool.KeyTip(Bar(rows, SPELLS_KEY, countText[key], math.min(t.count, full), full, CheckBar(guid, "spells")), SPELLS_TIP)
end

-- Weapon skills (Holger's pick B, 4 Dec 2026; always green, Holger 5 Dec 2026: a missing weapon is something to do,
-- not a fault): a bar of
-- the weapons the player knows out of all their class can use (PR.WEAPON_CLASSES), "5/14"; its tooltip lists the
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
    weaponText[key] = weaponText[key] or ("%d/%d"):format(have, total)
    pool.KeyTip(Bar(rows, WEAPON_KEY, weaponText[key], have, total, GREEN), WEAPON_TIP)
end

-- Unspent talent points: "None" in green, "2 unspent" in red: one point is already too many; below level 10 "None
-- before level 10" with no grade
local BELOW_TALENTS = "None before level " .. PR.TALENT_LEVEL
-- The party panel's short words (Holger's pick A, 9 Dec 2026): its System and Talents cells are 50 wide and its
-- consumable and equipment bars 62, about ten letters, and the words above wrapped onto two or three lines there,
-- pushing the row down for the whole party. There it shows these, in grey, and the cell's hover says the row's key and
-- the details panel's words, which stay as they are; Framerate and Network before
-- their first sample "Soon...", a waiting word whose dots move (Holger, 13 Dec 2026: "Measuring..." is 60 of 50). No
-- locals: the file is at Lua's 200.
PR.SHORT_TEXT = { [BELOW_TALENTS] = "Not yet", [NO_VISIT] = "No visit", [PR.MEASURING] = "Soon...",
                  [ROW_STATUS.older] = "Unknown", [ROW_STATUS.newer] = "Unknown", [NOT_GIVEN] = "Unknown" }
-- "Checking..." is 51 to 55 wide and the System and Talents cells 50 (a bar's 62 and 76 fit it): there, narrow, it is
-- "Soon..." too, so no waiting word ever wraps (Holger, 23 Dec 2026: "|cffdcdc..." showed on its second line)
PR.SHORT_NARROW = { [ROW_STATUS.pending] = "Soon..." }
-- The short words for text, nil for words that fit (narrow: the cell is one of the 50 wide); "7, new spells" (an
-- AllSet that doesn't send how many) is "7, new";
-- "2 unspent" is "2" (Holger, 9 Dec 2026: "2 unspent" wrapped badly in the party panel); "12, 5 new" is "5 new", the
-- part to act on (Holger's pick A, 11 Dec 2026, design review finding 5: "12, 5" / "new" on two lines)
function PR.ShortText(text, narrow)
    if not text then return nil end
    local s = PR.SHORT_TEXT[text] or narrow and PR.SHORT_NARROW[text]
    if s then return s end
    if text:find("^%d+ unspent$") then
        s = text:match("^(%d+)")
    elseif text:find("^%d+, %d+ new$") then
        s = text:match("(%d+ new)$")
    elseif text:find(", new spells", 1, true) then
        s = text:gsub(", new spells$", ", new")
    else
        return nil
    end
    PR.SHORT_TEXT[text] = s                     -- made once per count
    return s
end
local unspentText = {}
-- Unspent talent points as a bar since 15 Dec 2026 (Holger, calm-party-rows round 12): filled by the unspent share of
-- the points the level gives (one a level from PR.TALENT_LEVEL: level - 9), "2 unspent" in red, "None" an empty green
-- bar, below level 10 an empty grey one. The points given: at least n, so n alone fills it while the level is unknown.
function PR.TalentPointsGiven(guid, n)
    local level = PR.Get(guid, "game.level")
    if type(level) ~= "number" or PR.Secret(level) then return math.max(1, n) end
    return math.max(1, n, level - PR.TALENT_LEVEL + 1)
end
local function TalentsGroup(guid)
    local rows = L()
    local key = "Unspent talent points"
    local n = PR.Row(guid, "unspentTalentPoints")
    if PR.BelowTalentLevel and PR.BelowTalentLevel(guid) then     -- as the talent window says (Holger, 7 Dec 2026)
        pool.KeyTip(Bar(rows, key, BELOW_TALENTS, 0, 1, NEUTRAL), TALENTS_TIP)
    elseif not PR.HasRow(guid, "unspentTalentPoints") then
        pool.KeyTip(Add(rows, key, Status(guid, "unspentTalentPoints")), TALENTS_TIP)
    elseif not n then pool.KeyTip(Add(rows, key, NOT_GIVEN), TALENTS_TIP)
    else
        unspentText[n] = unspentText[n] or (n == 0 and "None" or n .. " unspent")    -- made once, not on every redraw
        pool.KeyTip(Bar(rows, key, unspentText[n], n, PR.TalentPointsGiven(guid, n), CheckBar(guid, "talents")),
                    TALENTS_TIP)
    end
    TrainerRow(rows, guid)
    WeaponRow(rows, guid)
    return Grp("Talents", rows)
end

-- A fuller bar is more of the thing: a fuller bag, or more food left (Holger's user test, 3 Dec 2026: players read a
-- short bag bar as an empty bag). Bags: filled by used slots and the text names them, "46/54 used" (Holger, 23 Dec 2026: the text said
-- free ones under a bar of used ones); coloured by the free slots a run needs at the player's level (the "bags" grade).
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
    pool.KeyTip(Bar(rows, key, Text("used", "%d/%d used", used, total), used, total, color), tip)  -- filled by what is used
end

-- Buff food and drinks: filled by what is left (full at 10 Buff food, 20 drinks: PR.GradeFull), "3 left", in the
-- check's colour. No Plain food row since 7 Dec 2026 (Holger: "we will, from now on,
-- only count buff foods. nothing else. readiness is about being able to get buffed by food").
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
end
-- kind: the grade's (PR.GradeFull says where its bar is full). "0 left" with no grade (below the level it counts from,
-- 10): the grey bar of every value with no grade (its track
-- the no-grade lamp's dark grey since 15 Dec 2026; a lighter grey of its own, EMPTY_GREY, from 9 Dec 2026)
local function SupplyBar(rows, key, n, full, tip, color)
    pool.KeyTip(Bar(rows, key, Text("left", "%d left", n), math.min(n, full), full, color), tip)
end
local function Supply(rows, key, n, kind, tip, color) SupplyBar(rows, key, n, PR.GradeFull(kind), tip, color) end

-- What each bar's tooltip shows (Holger, 3 Dec 2026): the row it lists (fetched only while the mouse is on the bar),
-- which part of it, and its colour scale. Made once.
local TIP = {
    bags = { item = "bagList", title = "Bags", scale = "bags" },
    buff = { item = "foodList", title = "Buff food", kind = "buff", scale = "buffFood" },
    drink = { item = "foodList", title = "Drinks", kind = "drink", scale = "drinks" },
    health = { item = "foodList", title = "Healing potions", kind = "health", scale = "healthPotions" },
    mana = { item = "foodList", title = "Mana potions", kind = "mana", scale = "manaPotions" },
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

-- The class reagent (6 Dec 2026), for a class that has one (PR.REAGENTS: Hunter, Rogue, Warlock, Shaman, Druid), keyed
-- by its name: a bar like Pet food's, full while any is left, "1200 left", empty at none, "0 left", in the check's
-- colour (it has no "full" number; Holger's pick B, 11 Dec 2026, design review finding 4); a Rogue's Weapon poison (22
-- Dec 2026) which weapons have it, "Both weapons", "Main hand only", "None", the bar filled for as many; else the row's
-- status or "Unknown, the game didn't say". Before it counts, grey words (Holger, 15 Dec 2026, calm-party-rows round
-- 16; "None needed" in the party panel and no row here, or "No spell uses it yet", until then): "Soul Shards from level
-- 18" below its level (def.below), "Ankh with Reincarnation", "Seeds from level 20" before a spell uses it (def.before,
-- a grey bar in the party panel), "No class reagent" under Others for a class with none.
local NO_SPELL = "No spell uses it yet"     -- a reagent with no words of its own before a spell uses it (a Warlock)
local NO_REAGENT = "No class reagent"
local function PoisonRow(rows, guid, key)
    if not PR.HasRow(guid, "fight") then Add(rows, key, Status(guid, "fight")); return end
    local main, off = PR.Poisons(guid)
    if main == nil then Add(rows, key, NOT_GIVEN); return end
    if main == "none" and off == "none" then Look(Add(rows, key, "No weapon"), PR.WORDS_GREY); return end
    local n = (main == true and 1 or 0) + (off == true and 1 or 0)
    local weapons = (main ~= "none" and 1 or 0) + (off ~= "none" and 1 or 0)
    local text = n == 0 and "None" or n == 2 and "Both weapons" or main == true and "Main hand" or "Off hand"
    if n < weapons and n > 0 then text = text .. " only" end
    pool.KeyTip(Bar(rows, key, text, n, weapons, CheckBar(guid, "reagents")), nil)
end
local function ReagentRow(rows, guid, classFile)
    if not classFile then return end
    local def = PR.REAGENTS[classFile]
    if not def then Look(Add(rows, "Others", NO_REAGENT), PR.WORDS_GREY); return end
    if PR.ReagentBelowLevel(guid, def) then Look(Add(rows, def.label, def.below or NO_SPELL), PR.WORDS_GREY); return end
    if def.poison then PoisonRow(rows, guid, def.label); return end
    local key, r = def.label, PR.Row(guid, "reagents")
    if not PR.HasRow(guid, "reagents") then Add(rows, key, Status(guid, "reagents"))
    elseif not (type(r) == "table" and r.known) then Add(rows, key, NOT_GIVEN)
    elseif r.newer then Add(rows, key, ROW_STATUS.newer)
    elseif not r.learned then Look(Add(rows, key, def.before or NO_SPELL), PR.WORDS_GREY)
    else SupplyBar(rows, key, r.count, 1, nil, CheckBar(guid, "reagents")) end
end
-- The Others words that stand alone in the party panel, in place of its bars: no class reagent, or below its level
PR.OTHERS_WORDS = { [NO_REAGENT] = true }
for _, def in pairs(PR.REAGENTS) do if def.below then PR.OTHERS_WORDS[def.below] = true end end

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
        Supply(rows, "Buff food", food.buff, "buffFood", TIP.buff, CheckBar(guid, "buffFood"))      -- grey below level 10
        if food.drinks then Supply(rows, "Drinks", food.drinks, "drinks", TIP.drink, CheckBar(guid, "drinks")) end  -- with mana
        Supply(rows, "Healing potions", food.healthPotions, "healthPotions", TIP.health,
               CheckBar(guid, "healthPotions"))
        if food.manaPotions then
            Supply(rows, "Mana potions", food.manaPotions, "manaPotions", TIP.mana, CheckBar(guid, "manaPotions"))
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
        else Supply(rows, "Pet food", PR.PetFoodCount(pf), "petFood", nil, CheckBar(guid, "petFood")) end
    end
    ReagentRow(rows, guid, classFile)
    return Grp("Consumables", rows)
end

-- Quests (Holger's pick C1, 7 Dec 2026), after Consumables: one Quest log bar out of the most the log holds, the quests
-- ready to turn in filled green, the rest of the log after them in light gun metal, "12/35" (quests in the log of
-- the most it holds; Holger, 8 Dec 2026: no "ready" in it); its tooltip names them (QuestTooltip).
local questText = {}        -- [ready, in log, most] = "12/35": made once
local function QuestText(q)
    local k = (q.ready * 256 + q.log) * 256 + q.max
    local t = questText[k]
    if not t then t = ("%d/%d"):format(q.log, q.max); questText[k] = t end
    return t
end
local function QuestsGroup(guid)
    local rows = L()
    local q = PR.Row(guid, "quests")
    if not PR.HasRow(guid, "quests") then pool.KeyTip(Add(rows, "Quest log", Status(guid, "quests")), TIP.quests)
    elseif not (type(q) == "table" and q.known) then Add(rows, "Quest log", NOT_GIVEN)
    else
        pool.KeyTip(Bar(rows, "Quest log", QuestText(q), q.ready, q.max, BarColor("questsReady", q.ready), q.log - q.ready,
                        QUEST_TAIL),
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
-- (moved here from Equipment.lua, review F10: display words live with the display). plain: no "about" (the Durability
-- hover's list of slots, the one hover, 13 Dec 2026: "10%", the 5% step is the list's own)
function PR.DurabilityWords(d, plain)
    if d.about == "less" then return "less than 5%" elseif d.about == "more" then return "more than 95%" end
    local pct = PR.Percent(d[1], d[2]) .. "%"
    return (d.about and not plain) and ("about " .. pct) or pct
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
-- An item's grade by its Fit: green down to 50%, orange down to 30%, red below (the "wear" grade), and red only while
-- the player's Fit is red and the item weighs anything for them (Holger, 22 Dec 2026: the items are part of Fit). One
-- grade for its bar on the paper doll, its hover and the Fit hover's lines.
local function FitRed(guid) return PR.CheckGrade and PR.CheckGrade(guid, "fit") == "bad" or false end
local function ItemGrade(w, weight, fitRed)
    local g = Grade("wear", w)
    if g == "bad" and not (fitRed and (weight or 0) > 0) then return "warn" end
    return g
end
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

-- The hovers (Holger, 13 Dec 2026: one hover component, Hover.lua, look A): each a description PR.Hover draws, header
-- (the title, the row's value on a badge of its grade's colour), content, scale, footer. The scales are the one shape
-- Hover.lua draws (PR.HOVER_SCALES): Durability's Repair, Worn, Fine and Fit's Old, Worn, New under their bands, the
-- bars' ticks under their edges (Holger, 3 and 9 Dec 2026), the bands' edges the grade's (PR.GradeScale).
local Hv = PR.HOVER
local MUTED, SECONDARY = Hv.MUTED, Hv.SECONDARY
PR.UPGRADE_TEXT = "Pawn: an upgrade for this slot is in the bags"
-- An upgrade only some of the player's Pawn scales find (Holger, 8 Dec 2026): named, but no part of Fit
PR.UPGRADE_SOME_TEXT = "Pawn: an upgrade for %d of %d scales is in the bags"
-- Fit's Pawn row: how much better the upgrade every scale finds is (Wear.lua, PR.PawnWear); none, or no Pawn
PR.PAWN_WORDS = "%d%% better in the bags"
PR.PAWN_NONE, PR.PAWN_INSTALL = "No upgrade in the bags", "Install Pawn for upgrades"
-- A hint (Click): in the footer since the one hover (13 Dec 2026), the footer's grey
PR.HINT_COLOR = { 0.75, 0.75, 0.75 }
PR.BAGS_CLICK_TEXT = "Click: what is in them"
-- Network's colour, and Spells to learn's lack of one (Holger, 22 Dec 2026)
PR.NETWORK_TEXT = "The color comes from Avg and Max together. Max counts double, because spikes hurt most."
PR.SPELLS_TEXT = "Doesn't count in readiness."
PR.BAGS_CLOSE_TEXT = "Click: close the bag window"
-- What an item's tooltip says Durability and Fit are (Holger, 9 Dec 2026): an item with durability; one without (a
-- ring, a trinket); a relic's (Wear.lua: slower age, no further than Worn without a better one in the bags; Holger,
-- 8 Dec 2026)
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

-- The phrase's tooltip (Holger's pick, 6 Dec 2026; the panel's rows, his pick A, 7 Dec 2026; one hover, 13 Dec 2026):
-- the phrase in its grade's colour as the title, the score on a badge of the same colour; then every counted check that
-- isn't green as the panel shows it, its value in its grade's colour ("Bags  35/36 used"), its key as the panel's row
-- says it, or as the hover says it (labels: "Required AddOns  2 missing", "Talent points  2 unspent",
-- "Repair All Items  10%"); last, in the footer, what Readiness is. Above or beside the window, never
-- over its header (TreePanel.lua).
-- Two sections (Holger's pick B, 7 Dec 2026): Fix these, every red check, then
-- Improve these, the orange ones; gold headings (13 Dec 2026), the values carry the colours. In each the rows in the
-- panel's order; Consumables and Equipment are rows with their parts under them, small and indented, when two or more
-- of their rows are in that section; a row alone stands alone, Fit then as "Equipment Fit". Equipment says what to do:
-- "Repair All Items  10%" (Durability), and Fit as its slots with verbs, "Replace Waist, Legs. Fill Hands" (the paper
-- doll's items and Pawn's upgrades are part of Fit). A player with every row green can read 94% with no section at all
-- (Holger, 22 Dec 2026: "leave the small things out").
local READINESS_TIP = {
    reasons = "Fix these",
    heading = "Improve these",
    labels = { required = "Required AddOns", talents = "Talent points", durability = "Repair All Items", fit = "Fit" },
    alone = { fit = "Equipment Fit" },
    cats = { buffFood = "Consumables", drinks = "Consumables", healthPotions = "Consumables", manaPotions = "Consumables",
             petFood = "Consumables", reagents = "Consumables", durability = "Equipment", fit = "Equipment" },
    about = { text = "How ready this player is for a dungeon run: 100% with nothing left to improve. "
        .. "What hurts a run more lowers it more." },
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
-- readiness hover's sentences ("Replace Waist, Legs. Fill Hands"), a list of slots ends without a full stop (Holger,
-- 13 Dec 2026)
function PR.SlotLines(slots, verb, lines)
    lines = lines or {}
    local n = lines.n or 0
    if verb and slots[1] and lines[1] then lines[#lines] = lines[#lines] .. "." end    -- the verb before ends its sentence
    for i, slot in ipairs(slots) do
        local word = (verb and i == 1 and (verb .. " ") or "") .. PR.SlotName(slot) .. (i < #slots and "," or "")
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
-- without one), as the hover says it: Required AddOns how many are missing, Network its Max too when that makes the
-- colour worse than Avg alone; Fit what to do. Returns the value's lines.
local row1 = {}
function PR.ReadinessTipValue(guid, f, m)
    if f.key == "fit" then
        local advice = PR.FitAdvice(guid, f.grade == "bad" and "bad" or "warn")
        if advice then return advice end
    end
    local key = PR.CheckKey(guid, f.check)
    m = m or PR.detailsPanel and PR.detailsPanel.model
    for _, grp in ipairs(m and m.groups or {}) do
        for _, e in ipairs(grp.rows or {}) do
            if e[1] == key then
                local text = e[2]
                if f.key == "required" and e[3] and e[4] then text = (e[4] - e[3]) .. " missing"
                elseif f.key == "network" then
                    local r = PR.Row(guid, "network")
                    if r and r.max and Grade("network", r.avg) ~= f.grade then
                        text = ("%d ms, max. %d ms"):format(r.avg, r.max)
                    end
                end
                row1[1] = text
                return row1
            end
        end
    end
    return nil
end
READINESS_TIP.groups = { { key = "reasons", red = true }, { key = "heading", red = false } }
-- The rows' values for the tooltip: the model the panel drew when it shows this player; otherwise (the panel closed
-- or on someone else, the party panel) one built now; READINESS_TIP.Back puts the panel's own back as it was once the
-- values are read, as the model is one pooled table
function READINESS_TIP.Model(guid)
    local panel = PR.detailsPanel
    if panel and panel:IsShown() and panel.guid == guid and panel.model then return panel.model end
    return PR.DetailsPanelModel(guid)
end
function READINESS_TIP.Back(guid)
    local panel = PR.detailsPanel
    if panel and panel:IsShown() and panel.guid and panel.guid ~= guid then PR.DetailsPanelModel(panel.guid) end
end
-- A row's value and grade as the panel draws it for this player: the row the tooltip tip is on (its text, and the
-- grade its colour says: the bar's, or the text's; nil for white or grey). What the header's badge shows.
local GRADE_OF = {}
for g, c in pairs(BAR_COLOR) do GRADE_OF[c] = g end
for g, c in pairs(TEXT_COLOR) do GRADE_OF[c] = g end
local function RowOf(guid, tip, m)
    local own = not m
    m = m or READINESS_TIP.Model(guid)
    local text, grade
    for _, grp in ipairs(m and m.groups or {}) do
        for _, e in ipairs(grp.rows or {}) do
            if e[9] == tip then text, grade = e[2], GRADE_OF[e[7]] or GRADE_OF[e[5]]; break end
        end
        if text then break end
    end
    if own then READINESS_TIP.Back(guid) end
    return text, grade
end
-- A hover for a player: its title, and the offline footer for a player who left (Holger, 13 Dec 2026: "Offline for
-- 28 min: the last values AllSet heard.")
local function NewTip(guid, title, color)
    local d = PR.HoverNew(title, color)
    local off = PR.OfflineText(guid)
    if off then d:Offline(off) end
    return d
end
-- A row that isn't here: "Checking..." while on its way (waiting), else why, muted grey
local function Why(d, text)
    if text == ROW_STATUS.pending then d:Waiting(text) else d:Line(text or "Unknown", MUTED) end
    return d
end
-- The header's number: the row's value on a badge of its grade's colour, while the row shows one
local function Badge(d, guid, tip, m)
    local text, grade = RowOf(guid, tip, m)
    -- the bags' hover counts free slots (its rows, its scale), so its number does too, whatever the bar's text says
    if text and tip.item == "bagList" then
        local used, total = text:match("^(%d+)/(%d+) used$")
        if used then text = ("%d/%d free"):format(total - used, total) end
    end
    if text and text ~= "" then d:Number(text, grade) end
    return d
end
-- Readiness: the phrase and score in the header, the reasons, what Readiness is in the footer. named: the title is
-- the player's name in their class colour (a side tab's hover), the phrase the header's second line.
local function ReadinessTip(d, guid, named)
    local score = PR.Readiness(guid)
    if not score then return d end
    local phrase = PR.ReadinessPhrase(guid)
    local c = PR.GRADE_TEXT[phrase.grade]
    if named then d:HeadLine(phrase.text, c) else d.title, d.color = phrase.text, c end
    d:Number(score .. "%", phrase.grade)
    PR.ReadinessReasons(guid, d)
    d:Foot(READINESS_TIP.about.text)
    return d
end
-- The readiness hover's Fix these and Improve these, each a section (none for a player with nothing to fix): also a
-- party column's header overlay (Header.lua), which hands its own description
function PR.ReadinessReasons(guid, d)
    local fails = PR.ReadinessFails(guid)
    local m = fails and fails[1] and READINESS_TIP.Model(guid)
    -- the red ones first, then the orange ones
    local entries = fails or {}
    for _, group in ipairs(READINESS_TIP.groups) do
        local headed, inCat = false, {}
        for _, e in ipairs(entries) do
            local cat = READINESS_TIP.cats[e.key]
            if cat and (e.grade == "bad") == group.red then inCat[cat] = (inCat[cat] or 0) + 1 end
        end
        local catShown = {}
        for _, e in ipairs(entries) do
            if (e.grade == "bad") == group.red then
                if not headed then d:Head(READINESS_TIP[group.key]); headed = true end
                local cat = READINESS_TIP.cats[e.key]
                local under = cat and inCat[cat] > 1
                if under and not catShown[cat] then
                    d:Line(cat)
                    catShown[cat] = true
                end
                local label = (not under and READINESS_TIP.alone[e.key]) or READINESS_TIP.labels[e.key]
                    or PR.CheckKey(guid, e.check)
                local value = PR.ReadinessTipValue(guid, e, m)
                local v = value and value[1] and value or ""
                if type(v) == "table" then
                    local copy = {}
                    for i, t in ipairs(v) do copy[i] = t end
                    v = copy
                end
                d:Row(label, v, PR.GRADE_TEXT[e.grade], under or nil)
            end
        end
    end
    if m then READINESS_TIP.Back(guid) end
    return d
end

-- The repair hammer (Holger, 9 Dec 2026, variant C): on an item below 50% durability, orange, red below the durability
-- minimum (the "durability" grade): the grade, or nil for none. dur: the item's durability left in percent
function EQUIP_TIP.Hammer(dur)
    if not dur then return nil end
    local g = Grade("durability", dur, 100)
    return (g == "bad" or g == "warn") and g or nil
end
-- The Durability and Fit rows' tooltips, one structure (Holger, 13 Dec 2026): the key and its value on the badge
-- ("Durability  18%", "Fit  27%"); the list (Durability: every item with durability, lowest first, "Feet  10%" in its
-- grade's colour; Fit: Fill, Replace, Equip each with its slots, three a line, or "All good" in green); the scale
-- (Repair, Worn, Fine; Old, Worn, New) marked at the value; what it is in the footer.
local durList = {}
function EQUIP_TIP.Show(which, guid)
    local t, gear, sw = PR.WearTotals(guid), PR.Gear(guid), PR.SlotWear(guid)
    if which == "durability" then
        local d = NewTip(guid, "Durability")
        if not (t and gear and gear.known and sw) then return Why(d, "Unknown") end
        if t.lowDur then
            local low = t.lowDurSlot and gear.slots[t.lowDurSlot] and gear.slots[t.lowDurSlot].durability
            d:Number(PR.DurabilityText(t, low), PR.CheckGrade and PR.CheckGrade(guid, "durability"))
        else
            d:Line(t.durNone and "None" or "Unknown", MUTED)
        end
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
            local dur = gear.slots[slot].durability
            d:Row(PR.SlotName(slot), PR.DurabilityWords(dur, true), TextColor("durability", dur[1], dur[2]))
        end
        if t.lowDur then d:Scale("durability", t.lowDur) end
        return d:Foot(PR.DURABILITY_TEXT)
    end
    local d = NewTip(guid, "Fit")
    if not (t and gear and gear.known and sw and t.wear) then return Why(d, "Unknown") end
    local left, wearText = Left(t.wear)
    d:Number(wearText, PR.CheckGrade and PR.CheckGrade(guid, "fit"))
    local by, worst = PR.FitSlots(guid, "warn")
    local fitRed = FitRed(guid)
    for _, verb in ipairs(EQUIP_TIP.FIT_ORDER) do
        local lines = PR.SlotLines(by[verb])
        if lines[1] then
            local g = worst[verb]
            if g == "bad" and not fitRed then g = "warn" end
            lines.n = nil
            d:Row(verb, lines, TEXT_COLOR[g])
        else       -- nothing to do there (Holger, 10 Dec 2026: "All good" in place of "None")
            d:Row(verb, "All good", GREEN_TEXT)
        end
    end
    d:Scale("fit", left)
    return d:Foot(PR.FIT_TEXT)
end
EQUIP_TIP.FIT_ORDER = { "Fill", "Replace", "Equip" }

local function Level(req) return req and req > 0 and ("Level " .. req) or (req == 0 and "No level" or "Level unknown") end
local WHY = { l = "too low", h = "too high", w = "too little" }
-- Bags: each bag of the hovered kind with its free slots (the scale under them counts free slots too, so the hover
-- says free whatever the bar's text says, Holger, 23 Dec 2026); while a newer bag list is on its way (TIP.stale) each
-- bag's free slots wait ("Checking..."): those are the last list's and would not add up to the row (223-alpha in game:
-- "23/42 free" in the tooltip, "35/42 used" on the row)
-- The party panel's Bags hover (Holger, 20 Dec 2026, special bags A; its window has no special bag rows): the normal
-- bags, then a gold heading per special type with its bags (the details panel keeps its own rows, so none there)
local function BagsTooltip(d, guid, tip, list, all)
    local kinds = { tip.bagKind or "" }
    if all then
        for _, b in ipairs(list.bags) do
            local known = false
            for _, k in ipairs(kinds) do if k == (b.kind or "") then known = true end end
            if not known then kinds[#kinds + 1] = b.kind end
        end
    end
    for i, kind in ipairs(kinds) do
        if i > 1 then d:Head(PR.BagTypeName(kind)) end
        for _, b in ipairs(list.bags) do
            if (b.kind or "") == kind then
                local name = b.itemID and b.itemID > 0 and ItemName(guid, b) or b.label
                if TIP.stale then d:Row(name, ROW_STATUS.pending, MUTED)
                else d:Row(name, ("%d/%d free"):format(b.free, b.total)) end
            end
        end
    end
end
-- An item's name as this client's game knows it (game.items), nil while it doesn't
local function GameName(items, id)
    local it = items and items[id]
    if it then return it.name end
end
-- Food and drink grouped as the potions are (Holger, 6 Dec 2026): the rule in the footer ("Each must be level 5 to
-- 20", "Each must be level 20 or lower" for buff food, which is never too low); a section Counts, each item that
-- counts, name and count on the left, "level 15" on the right, highest level first; then Doesn't count, each with
-- why: "not yet usable" (a higher level than the player) or "level 1, too low". Gold headings without counts (Holger,
-- 13 Dec 2026: the lines carry the colours, the header the count). No rule without rules or while the level is unknown.
local function LevelText(req) return Level(req):lower() end
local function ByLevel(a, b)
    if (a[1].level or 0) ~= (b[1].level or 0) then return (a[1].level or 0) > (b[1].level or 0) end
    return a[1].itemID < b[1].itemID
end
local function FoodTooltip(d, guid, tip, list)
    local items = PR.Get(guid, "game.items")
    local level, window = PR.Get(guid, "game.level"), PR.FOOD_LEVEL_WINDOW
    if type(level) == "number" and level > 0 and window then
        local low = tip.kind == "buff" and 0 or level - window
        d:Foot(low > 1 and ("Each must be level %d to %d"):format(low, level)
               or ("Each must be level %d or lower"):format(level))
    end
    local counts, out = {}, {}
    for _, it in ipairs(list.items) do
        if it[tip.kind] then
            local why = Fit(guid, it)
            if why then out[#out + 1] = { it, why } else counts[#counts + 1] = { it } end
        end
    end
    table.sort(counts, ByLevel); table.sort(out, ByLevel)
    d:Head("Counts")
    for _, e in ipairs(counts) do
        local it = e[1]
        d:Row(ItemName(guid, it) .. " ×" .. it.count, LevelText(it.level))
    end
    d:Head("Doesn't count")
    for _, e in ipairs(out) do
        local it, why = e[1], e[2]
        local name = GameName(items, it.itemID) or ("Item ID " .. it.itemID)
        d:Row(name .. " ×" .. it.count, why == "h" and "not yet usable" or (LevelText(it.level) .. ", " .. WHY[why]),
              MUTED, nil, { kc = MUTED })
    end
end
-- Healing and Mana potions (Holger, 4 Dec 2026, after user tests: players didn't see which potions count, nor why;
-- grouped as his pick C, 6 Dec 2026): the rule in the footer, "Each must heal at least 10% of full health and be usable
-- at level 20" (the level only when known; no rule without rules); Counts with each potion that counts, name and count
-- on the left, "heals 34%" on the right; then Doesn't count with each other potion, "heals 8%" (under the minimum) or
-- "not yet usable" (a higher level than the player). A potion judged by level (this client doesn't know the maximum)
-- shows its level, as food does; "heals Unknown in combat" while the game hides the maximum (game.maximaHidden).
-- Healthstones aren't potions and are left out (PR.FoodItemFit, Rules.lua).
local POTION_WORDS = {
    health = { rule = "Each must heal at least %d%% of full health", verb = "heals", hidden = "full health" },
    mana = { rule = "Each must restore at least %d%% of full mana", verb = "restores", hidden = "full mana" },
}
local function PotionTooltip(d, guid, tip, list)
    local w, min = POTION_WORDS[tip.kind], PR.POTION_MIN_SHARE
    if min then
        local rule = w.rule:format(min)
        local level = PR.Get(guid, "game.level")
        if type(level) == "number" and level > 0 then rule = ("%s and be usable at level %d"):format(rule, level) end
        d:Foot(rule)
    end
    -- hidden: the game hides the maximum now and the player's own AllSet hasn't sent it either (the maxima row)
    local mx = PR.Row(guid, "maxima")
    local hidden = PR.Get(guid, "game.maximaHidden") and not (type(mx) == "table" and mx.known)
    if hidden then d:Foot(("The game hides %s in combat"):format(w.hidden)) end
    local items = PR.Get(guid, "game.items")
    local counts, out = {}, {}
    for _, it in ipairs(list.items) do
        if it[tip.kind] then
            local why, share = Fit(guid, it)
            if not why then counts[#counts + 1] = { it, share }
            elseif why ~= "s" then out[#out + 1] = { it, share, why } end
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
    d:Head("Counts")
    for _, e in ipairs(counts) do
        local it, share = e[1], e[2]
        if share then d:Row(ItemName(guid, it) .. " ×" .. it.count, ("%s %d%%"):format(w.verb, share))
        elseif hidden then d:Row(ItemName(guid, it) .. " ×" .. it.count, w.verb .. " " .. Hv.UNKNOWN_IN_COMBAT, MUTED)
        else d:Row(ItemName(guid, it) .. " ×" .. it.count, LevelText(it.level)) end
    end
    d:Head("Doesn't count")
    for _, e in ipairs(out) do
        local it, share, why = e[1], e[2], e[3]
        local name = GameName(items, it.itemID) or ("Item ID " .. it.itemID)
        local text
        if why == "w" then text = ("%s %d%%"):format(w.verb, share)
        elseif why == "h" then text = "not yet usable"
        else text = LevelText(it.level) .. ", " .. WHY[why] end
        d:Row(name .. " ×" .. it.count, text, MUTED, nil, { kc = MUTED })
    end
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
-- word when it gives one, else "Rank 2" from the row's number. A spell the game hasn't named yet: "Loading..." (the
-- waiting rule, 13 Dec 2026). A list from a visit saved before spell IDs were kept carries the owner's name.
local function SpellName(s, names)
    local info = s.id and names and names[s.id]
    local name = info and info.name or s.name
    local rank = info and info.rank or ((s.rank or 0) > 0 and ("Rank " .. s.rank)) or nil
    return name, rank
end
-- Spells to learn (Holger's pick A, 5 Dec 2026; one hover, 13 Dec 2026): the last visit's level, then one gold section
-- per level, "Level 20"; a level whose spells came in after the last class trainer visit "Level 24, new" (the header
-- says how many are new); under it each spell on one line, its icon and name, its rank small and grey after it, its
-- cost on the right; then apart, the Total training cost.
local SPELL_ICON, NO_ICON = "|T%s:16:16|t ", "Interface\\Icons\\INV_Misc_QuestionMark"
local NEW_LEVEL = "Level %d, new"
local function SpellsTooltip(d, guid, list)
    local t = PR.Row(guid, "trainer")
    if t and t.known then d:Row("Last class trainer visit", "Level " .. t.visit) end
    if #list.spells == 0 then return end
    local visit = t and t.known and t.visit or 0
    local cost, level = 0, nil
    local names = PR.Get(guid, "game.spellNames")
    for _, s in ipairs(list.spells) do             -- the row comes by level
        if s.level ~= level then
            level = s.level
            d:Head(level > visit and NEW_LEVEL:format(level) or ("Level " .. level))
        end
        local info = s.id and names and names[s.id]
        local name, rank = SpellName(s, names)
        local icon = SPELL_ICON:format(info and info.icon or s.icon or NO_ICON)
        if name then d:Row(icon .. name, PR.Money(s.cost or 0), nil, nil, { detail = rank })
        else d:Row(icon .. PR.LOADING, PR.Money(s.cost or 0), nil, nil, { kc = MUTED }) end
        cost = cost + (s.cost or 0)
    end
    d:Gap()
    d:Row("Total training cost", PR.Money(cost))
end
-- Where this player is on the bar's scale: the free slots of the normal bags, or how many are left; and what the scale
-- depends on (PR.GradeScale): the level, or whether they conjure their water
local function BarValue(guid, tip)
    if tip.scale == "bags" then
        local space = PR.Row(guid, "space")
        return space and space.known and space.free or nil, PR.Get(guid, "game.level")
    end
    local food = FoodCounts(guid)
    if not (food and food.known) then return nil end
    return ({ buff = food.buff, drink = food.drinks, health = food.healthPotions, mana = food.manaPotions })[tip.kind],
           tip.kind == "drink" and PR.ConjuresWater and PR.ConjuresWater(guid) or nil
end
-- The AddOns row's tooltip (Holger, 7 Dec 2026; one hover, 13 Dec 2026: the title the row's key, two sections):
-- Required, each required add-on with its version in green ("Unknown" muted without one; AllSet's from
-- allset.version), or its state in its check's colour (orange), "Disabled", "Missing";
-- Others, each other add-on by its full title with its version, as its TOC writes it; the ones not loaded muted with
-- their state. The versions stay (Holger, 13 Dec 2026): they let the leader compare players.
local function AddOnsTooltip(guid)
    local d = NewTip(guid, "AddOns")
    local row = PR.Row(guid, "addons")
    if not row then return Why(d, ROW_STATUS[PR.RowStatus(guid, "addons")] or "Unknown") end
    Badge(d, guid, REQUIRED_TIP)
    local G = GREEN_TEXT
    local bad = CheckText(guid, "required") or ORANGE_TEXT
    local st = RequiredOf(guid, row)
    d:Head("Required")
    for i = 1, st.n do
        local r = st[i]
        local g = r.group
        if not g then d:Row(r.name, StateWord("M"), bad)
        elseif NotLoaded(g) then d:Row(r.name, StateWord(g.letter), bad)
        else
            local v = g.version or (g.folder == "AllSet" and PR.Get(guid, "allset.version")) or nil
            d:Row(r.name, v or "Unknown", v and G or MUTED)
        end
    end
    d:Head("Others")
    for _, g in ipairs(PR.AddOnsInOrder(row)) do
        if NotLoaded(g) then d:Row(g.title, StateWord(g.letter), MUTED, nil, { kc = MUTED })
        else d:Row(g.title, g.version or "Unknown", not g.version and MUTED or nil) end
    end
    return d
end
-- Framerate and Network (one hover, 13 Dec 2026): the average on the header's badge in the row's colour, then Min, Avg
-- and Max (a set, so Avg stays), Framerate's each in its own grade's colour; how long they span in the footer, and for
-- Network that its colour comes from Avg and Max together (Holger, 22 Dec 2026); "Measuring..." before the first sample
function PERF.Tooltip(guid, tip)
    local d = NewTip(guid, tip.title)
    local r = PR.Row(guid, tip.perf)
    if not (r and r.known and not r.none) then
        if r and r.known then return d:Waiting("Measuring...") end
        return Why(d, r and NOT_GIVEN or (ROW_STATUS[PR.RowStatus(guid, tip.perf)] or "Unknown"))
    end
    d:Number(PERF[tip.perf].unit:format(r.avg), PR.CheckGrade and PR.CheckGrade(guid, tip.perf))
    for _, x in ipairs({ { "Min", r.min }, { "Avg", r.avg }, { "Max", r.max } }) do
        d:Row(x[1], PERF[tip.perf].unit:format(x[2]), tip.perf == "framerate" and TextColor("framerate", x[2]) or nil)
    end
    d:Foot(("Min, Avg and Max over the last %d min"):format(r.minutes or 15))
    if tip.perf == "network" and PR.Grade then d:Foot(PR.NETWORK_TEXT) end
    return d
end
-- Weapon skills: one section per weapon master of the player's faction (PR.WeaponRoute) with the weapons to learn
-- there and their cost ("Level 20" in orange for one the player hasn't the level for yet), then Already learned and
-- the weapons known, muted, then apart the Total training cost.
local function WeaponTooltip(guid)
    local d = NewTip(guid, WEAPON_KEY)
    local row = PR.Row(guid, "weaponSkills")
    if not (row and row.known) then
        return Why(d, row and NOT_GIVEN or (ROW_STATUS[PR.RowStatus(guid, "weaponSkills")] or "Unknown"))
    end
    Badge(d, guid, WEAPON_TIP)
    local classFile = PR.Get(guid, "game.classFile")
    local have, _, missing = PR.WeaponSkillCounts(classFile, row)
    if not have then return Why(d, "Unknown") end
    local level = PR.Get(guid, "game.level")
    local cost = 0
    for _, stop in ipairs(PR.WeaponRoute(missing, PR.Get(guid, "game.faction"))) do
        local m = stop.master
        d:Head(m and (m.name .. ", " .. m.city) or "To learn")
        for _, w in ipairs(stop.skills) do
            if w.level and not (level and level >= w.level) then
                d:Row(w.name, "Level " .. w.level, TextColor("later"))
            else
                d:Row(w.name, w.cost and PR.Money(w.cost) or "Unknown", not w.cost and MUTED or nil)
            end
            cost = cost + (w.cost or 0)
        end
    end
    if have > 0 then
        d:Head("Already learned")
        for _, w in ipairs(PR.WEAPON_SKILLS) do
            for _, code in ipairs(PR.WEAPON_CLASSES[classFile]) do
                if code == w.code and row.skills[code] then d:Line(w.name, MUTED) end
            end
        end
    end
    if #missing > 0 then d:Gap(); d:Row("Total training cost", PR.Money(cost)) end
    return d
end
-- The Quest log bar's tooltip (Holger, 7 Dec 2026; one hover, 13 Dec 2026): Turned in (the last
-- PR.RECENT_TURN_INS within 24 hours, PR.QuestRecent, the latest first, how long ago small and grey on the right),
-- Ready to turn in, Open (each by quest level, lowest first, then by title), gold headings; an empty section goes,
-- "No quests" with none at all. Each quest "[18] The Defias Brotherhood" in its difficulty colour for this player's
-- level, the title in this client's language (Game.lua), "Loading..." while the game loads it.
local QUEST_COLOR = { trivial = { 0.5, 0.5, 0.5 }, standard = { 0.25, 0.75, 0.25 }, difficult = { 1, 1, 0 },
                      verydifficult = { 1, 0.5, 0.25 }, impossible = { 1, 0.1, 0.1 } }
local function QuestAgo(at)
    local m = math.floor(math.max(0, PR.QuestServerTime() - at) / 60)
    if m < 1 then return "less than 1 min ago" end
    if m < 60 then return m .. " min ago" end
    return ("%d h %d min ago"):format(math.floor(m / 60), m % 60)
end
PR.QUEST_COLOR = QUEST_COLOR      -- the party panel's quest lines too
PR.QuestAgo = QuestAgo            -- its folded Turned in's hover too
local function QuestsByLevel(a, b)
    if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
    return a.title < b.title
end
local function QuestTooltip(d, guid, list)
    local titles = PR.Get(guid, "game.questTitles")
    local level = PR.Get(guid, "game.level")
    local any = false
    local function Group(head, quests, sorted)
        local out = {}
        for _, q in ipairs(quests) do
            if not q.at or PR.QuestRecent(q.at) then          -- a turn-in older than 24 hours isn't recent
                out[#out + 1] = { id = q.id, level = q.level, at = q.at, title = titles and titles[q.id] }
            end
        end
        if #out == 0 then return end
        any = true
        d:Head(head)
        for _, q in ipairs(out) do q.title = q.title or PR.LOADING end
        if sorted then table.sort(out, QuestsByLevel) end
        for _, q in ipairs(out) do
            local c = QUEST_COLOR[PR.QuestDifficulty(q.level, level) or ""] or Hv.WHITE
            local text = (q.level and ("[" .. q.level .. "] ") or "") .. q.title
            if q.at then d:Row(text, QuestAgo(q.at), SECONDARY, nil, { kc = c, nodots = true })
            else d:Line(text, c) end
        end
    end
    Group("Turned in", list.turnedIn, false)
    Group("Ready to turn in", list.ready, true)
    Group("Open", list.open, true)
    if not any then d:Line("No quests", MUTED) end
end

-- The party panel's Others icons (Holger's pick A, 9 Dec 2026, round 15; one hover, 13 Dec 2026): the class
-- reagent's name, the row's value on the badge ("12 left") or "No spell uses it yet" muted; a Rogue's Weapon poison
-- each hand, "Main Hand  Poison on", "Off Hand  No poison" (22 Dec 2026); what it is for in the
-- footer ("Reagent for Reincarnation", the spell in this client's language, game.spellNames; none for Ammo); pet food
-- the same without the spell. key: the row's key, text and color: its value as the details panel shows it.
function PR.OthersTooltip(guid, key, text, color, T)
    local d = NewTip(guid, key)
    local def = PR.REAGENTS[PR.Get(guid, "game.classFile") or ""]
    local spell = def and def.label == key and def.counts and def.counts[1].spells[1]
    if spell then
        local names = PR.Get(guid, "game.spellNames")
        local info = names and names[spell]
        if info and info.name then d:Foot("Reagent for " .. info.name) end     -- once the game names the spell
    end
    if text and color == PR.WORDS_GREY then d:Line(text, MUTED)
    elseif text and text ~= "" then d:Number(text, GRADE_OF[color]) end
    if def and def.poison and def.label == key and color ~= PR.WORDS_GREY then
        local main, off = PR.Poisons(guid)
        if main ~= nil then
            d:Head("Weapons")
            for _, hand in ipairs({ { 16, main }, { 17, off } }) do
                if hand[2] == "none" then d:Row(PR.SlotName(hand[1]), "Not equipped", MUTED)
                else d:Row(PR.SlotName(hand[1]), hand[2] and "Poison on" or "No poison",
                           hand[2] and GREEN_TEXT or CheckText(guid, "reagents")) end
            end
        end
    end
    PR.Hover(T or PR.HoverTip(), d)
    return d
end

local BarTooltip
-- A bar row's hover, undrawn (the party panel's folded Quests lamp adds to the Quest log's)
function PR.DetailsBarHover(tip, guid, host) return BarTooltip(tip, guid, host) end
BarTooltip = function(tip, guid, host)
    local d = NewTip(guid, tip.title)
    local list = PR.Row(guid, tip.item)          -- the last list held, while a newer one is on its way too
    -- Held while the new one comes, but its totals aren't shown (223-alpha in game: "Counts: 19" under a bar that said
    -- 18 left, the bag changed since the last hover): the bags' free slots wait until the new list is here
    TIP.stale = list and PR.RowStatus(guid, tip.item) == "pending"
    if tip.item ~= "spells" or (list and list.known) then Badge(d, guid, tip) end
    if tip.item == "spells" then
        local t = PR.Row(guid, "trainer")
        if not (list and list.known) and t and t.known then d:Row("Last class trainer visit", "Level " .. t.visit) end
    end
    if not list then Why(d, ROW_STATUS[PR.RowStatus(guid, tip.item)] or "Unknown")
    elseif not list.known then Why(d, NOT_GIVEN)
    elseif tip.item == "bagList" then
        BagsTooltip(d, guid, tip, list, host ~= nil and host ~= PR.detailsPanel and tip.bagKind == nil)
    elseif tip.item == "spells" then SpellsTooltip(d, guid, list)
    elseif tip.item == "questList" then QuestTooltip(d, guid, list)
    elseif POTION_WORDS[tip.kind] then PotionTooltip(d, guid, tip, list)
    else FoodTooltip(d, guid, tip, list) end
    if tip.item == "bagList" then        -- the row opens the bag window (BagWindow.lua)
        local kind = tip.bagKind or ""
        if host ~= nil and host ~= PR.detailsPanel and tip.bagKind == nil then kind = PR.BAG_WINDOW_ALL end   -- the party panel's
        d:Foot(PR.BagWindowShows(kind, host, guid) and PR.BAGS_CLOSE_TEXT or PR.BAGS_CLICK_TEXT)
    end
    if tip.item == "spells" and list and list.known and #list.spells > 0 then d:Foot(PR.SPELLS_TEXT) end
    if tip.scale then d:Scale(tip.scale, BarValue(guid, tip)) end
    return d
end
-- What a bar's tooltip shows changes when its row arrives or changes, or an item's name loads. Asks for the row too.
-- An offline player's footer counts the minutes.
local function TipStamp(tip, guid)
    if tip == READINESS_TIP then return PR.Readiness(guid), PR.ReadinessStamp and PR.ReadinessStamp(guid) end
    if type(tip) == "table" and tip.equip then
        return PR.PlayerStamp(guid), nil
    end
    if tip == REQUIRED_TIP then
        return PR.RowFp(guid, "addons"), PR.requiredStamp
    end
    if type(tip) == "table" and tip.perf then return PR.RowFp(guid, tip.perf), nil end
    if type(tip) == "table" and tip.head then return PR.HeaderTipStamp(tip, guid) end
    if tip == WEAPON_TIP then
        return PR.RowFp(guid, "weaponSkills"), PR.Get(guid, "game.level")
    end
    -- an item's slot: the game's item tooltip filled again once the item has loaded (Game.lua reads its name then)
    if type(tip) == "table" and tip.slot and tip.itemID then return PR.PlayerStamp(guid), PR.UpdatedAt(guid, "game.items") end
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
function PR.DetailsTipStamp(tip, guid)
    local a, b = TipStamp(tip, guid)
    local _, minutes = PR.OfflineText(guid)
    if minutes then b = tostring(b) .. ":" .. minutes end
    return a, b
end

-- A side tab's hover (Holger's pick A, 8 Dec 2026: "build A"; one hover, 13 Dec 2026): the player's name in their
-- class colour as the title, the score on its badge, the phrase under it, then the readiness hover's sections and its
-- footer. Without a score, the badge's line: "No AllSet", "Checking...", "Offline for 28 min" (PR.BadgeTooltipLines),
-- muted. Filled again when the player's cache, the settings, the required list or the offline minutes move
-- (PR.DetailsTabTipStamp).
function PR.DetailsTabTooltip(guid, name, color, T)
    local d = PR.HoverNew(name, color)
    if PR.Readiness(guid) then
        ReadinessTip(d, guid, true)
    else
        for _, l in ipairs(PR.BadgeTooltipLines(guid)) do
            if l[1]:find("%.%.%.$") then d:Waiting(l[1]) else d:Line(l[1], MUTED) end
        end
    end
    PR.Hover(T or PR.HoverTip(), d)
    return d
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
    if tip.head then return tip.head end           -- "experience", "location", "mail" (Header.lua)
    if tip.equip then return tip.equip end         -- "durability", "fit"
    if tip.perf then return "perf" end
    if tip.item == "bagList" then return "bags" end
    if tip.item == "foodList" then return "counts" end
    if tip.slot and not tip.item then return "slot" end
end
-- Which tooltip a hover goes on: the game's for an item's slot (the game's item lines are its header), AllSet's own
-- (PR.HoverTip) for the rest
function PR.DetailsTipFrame(tip)
    if type(tip) == "table" and tip.slot and PR.GearLink(tip) then return GameTooltip end
    return PR.HoverTip()
end

-- The game's item tooltip for a link (C_TooltipInfo.GetHyperlink), its lines put in T by the game's own
-- SetHyperlink-like copy with their colours, without its Durability line (Holger, 11 Dec 2026: Durability is
-- AllSet's, in its own block below; for an item it knows by its link alone the game shows full durability). Returns
-- whether it shows the item level. The patterns come from the game's own strings (DURABILITY_TEMPLATE "Durability %d /
-- %d", ITEM_LEVEL "Item Level %d"), made once. Without the API: the game's own tooltip, its Durability line too.
-- The link the game's item tooltip is shown for (the paper doll's slots, PR.Gear's slot): the item with the enchant
-- and random suffix its wearer has, "item:6473:15:0:0:0:0:-1203"; nil without an item ID
function PR.GearLink(s)
    if not (s and s.itemID) then return nil end
    return ("item:%d:%d:0:0:0:0:%d"):format(s.itemID, s.enchant or 0, s.suffix or 0)
end
local DUR_PATTERN, LEVEL_PATTERN
local function TemplatePattern(template, fallback)
    template = type(template) == "string" and template or fallback
    local p = template:gsub("%%d", "\1"):gsub("[%%%(%)%.%+%-%*%?%[%]%^%$]", "%%%0"):gsub("\1", "%%d+")
    return "^" .. p .. "$"
end
-- The game's lines, as they are (PR.HoverGameItem): a line skipped only when it is Durability's; true when the game
-- shows the item level itself
local function GameItemLines(T, link)
    if not DUR_PATTERN then
        DUR_PATTERN = TemplatePattern(DURABILITY_TEMPLATE, "Durability %d / %d")
        LEVEL_PATTERN = TemplatePattern(ITEM_LEVEL, "Item Level %d")
    end
    local level = false
    local copied = PR.HoverGameItem(T, link, function(left)
        if left:match(DUR_PATTERN) then return false end
        if left:match(LEVEL_PATTERN) then level = true end
        return true
    end)
    return copied and level
end

-- An item's slot (one hover, 13 Dec 2026): the game's own item tooltip is the header (Holger's pick A, 11 Dec 2026),
-- for the item as its wearer has it (enchant, random suffix), the item level once (the game's line, or AllSet's); then
-- after one gap AllSet's rows: Durability (the hammer before it while the slot has one), Fit with Age and Pawn as its
-- parts (Pawn always: the upgrade, "No upgrade in the bags", or "Install Pawn for upgrades" without Pawn; Holger,
-- 13 Dec 2026), Fit's scale, and what they are in the footer.
local function SlotTip(T, guid, s)
    local d = s.durability
    local sw = SlotWear(guid, s.slot) or NO_WEAR
    local hammer = d and EQUIP_TIP.Hammer(sw.dur)
    local icon = hammer and ("|T" .. PR.REPAIR_ICON .. ":14|t ") or ""
    local link = PR.GearLink(s)
    local levelShown
    local h
    if link then
        levelShown = GameItemLines(T, link)
        h = PR.HoverNew()
        h.append = true
    else
        h = NewTip(guid, ItemName(guid, s))
    end
    if not levelShown then h:HeadLine(s.itemLevel and ("Item level " .. s.itemLevel) or "Item level unknown") end
    local up = PR.Row(guid, "pawn")       -- an upgrade for some of the player's Pawn scales, under the item
    if up and up.known and PR.UpgradeSlots(guid, up)[s.slot] and not up.percent[s.slot] then
        h:HeadLine(PR.UPGRADE_SOME_TEXT:format(up.agree[s.slot] or 1, up.scales or 1), GREEN_TEXT)
    end
    local age, wear, a, fitRed = sw.age, sw.wear, sw.a, FitRed(guid)
    -- words in a tooltip have the text colours (Holger, 8 Dec 2026: the bars' are too dark for words)
    local function WearText(w) return TEXT_COLOR[ItemGrade(w, sw.weight, fitRed)] or WHITE_TEXT end
    -- an item without durability (d nil: a ring, an idol) has no Durability line
    if d then
        h:Row(icon .. "Durability", PR.DurabilityWords(d), TextColor("durability", d[1], d[2]) or WHITE_TEXT)
    elseif d == false then
        h:Row("Durability", "Unknown", MUTED)
    end
    if wear then h:Row("Fit", select(2, Left(wear)), WearText(wear))
    else h:Row("Fit", "Unknown", MUTED) end
    if age then h:Row("Age", PR.AgeWord(a) or Levels(age), WearText(a), true)
    else h:Row("Age", age == false and "None" or "Unknown", MUTED, true) end
    if sw.p then h:Row("Pawn", PR.PAWN_WORDS:format(sw.pct), WearText(sw.p), true)
    elseif up and up.known and up.pawn then h:Row("Pawn", PR.PAWN_NONE, nil, true)
    elseif up and up.known then h:Row("Pawn", PR.PAWN_INSTALL, MUTED, true) end
    h:Scale("fit", wear and (100 - Whole(wear)) or nil)
    h:Foot(d ~= nil and PR.WEAR_TEXT or sw.relic and not sw.p and PR.RELIC_TEXT or PR.AGE_ONLY_TEXT)
    PR.Hover(T, h)
end
-- An empty slot: the slot's name as the title; "Not equipped" while it counts, red while Fit is red, else orange (its
-- Fit 0% went,
-- Holger, 13 Dec 2026), what the player could learn for it, or why not; Pawn's upgrade in the bags
local function EmptyTip(guid, slot)
    local d = NewTip(guid, PR.SlotName(slot))
    local sw = SlotWear(guid, slot) or NO_WEAR
    if sw.fill then                             -- counts as an item at 0%
        d:Line("Not equipped", FitRed(guid) and RED_TEXT or ORANGE_TEXT)
    else
        local can = sw.unusable
        if can then       -- Holger's pick B: what they could learn for it, or that their class has none
            d:Line("No weapon skill for it")
            if #can > 0 then d:Line(table.concat(can, ", ") .. ": not learned", MUTED)
            else d:Line((PR.Get(guid, "game.class") or "This class") .. ": none to learn", MUTED) end
        else
            d:Line(Empty(slot, PR.GameState(guid).level))
        end
    end
    local up = PR.UpgradeSlots(guid)
    if up and up[slot] then d:Line(PR.UPGRADE_TEXT, GREEN_TEXT) end
    return d
end

-- The tooltips (only while the mouse is on them, so they may make strings and tables), drawn by PR.Hover into the
-- tooltip PR.DetailsTipFrame names. host: the window the row is on (the party panel's rows have the same tooltips; the
-- details panel when not given), for the click hints of the rows that open the bag and talent windows.
function PR.DetailsTooltip(tip, guid, host)
    local T = PR.DetailsTipFrame(tip)
    if type(tip) == "table" and tip.head then PR.HeaderTooltip(tip, guid, T); return end   -- header A's (Header.lua)
    if type(tip) == "table" and tip.slot and PR.GearLink(tip) then SlotTip(T, guid, tip); return end
    local d
    if tip == REQUIRED_TIP then d = AddOnsTooltip(guid)
    elseif type(tip) == "table" and tip.perf then d = PERF.Tooltip(guid, tip)
    elseif tip == TALENTS_TIP then             -- the row opens the talent window (TalentWindow.lua)
        d = Badge(NewTip(guid, "Unspent talent points"), guid, tip)
        d:Foot(PR.TalentWindowShows(host, guid) and PR.TALENTS_CLOSE_TEXT or PR.TALENTS_CLICK_TEXT)
    elseif tip == WEAPON_TIP then d = WeaponTooltip(guid)
    elseif tip == READINESS_TIP then
        d = PR.HoverNew("Readiness")
        ReadinessTip(d, guid)
    elseif type(tip) == "table" and tip.item then d = BarTooltip(tip, guid, host)
    elseif type(tip) == "table" and tip.equip then d = EQUIP_TIP.Show(tip.equip, guid)
    elseif type(tip) == "table" then          -- an item the game has no link for: its name and AllSet's rows
        SlotTip(T, guid, tip); return
    elseif type(tip) == "number" then d = EmptyTip(guid, tip) end
    if d then PR.Hover(T, d) end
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
    local fitRed = FitRed(guid)
    local function SlotColor(w, weight) return BAR_COLOR[ItemGrade(w, weight, fitRed)] or NEUTRAL end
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
                      wear and (100 - wear) / 100, wear and SlotColor(wear, ws.weight), upgrades and upgrades[slot],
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


-- Equipment (Holger, 9 Dec 2026: Condition split in two): Durability, a bar of the most worn item's durability left,
-- "10%" (the percentage only), its colour the durability check's; "Broken" at 0, red, the bar empty; "None" in grey
-- with nothing with durability equipped. Fit, a bar of what age, Pawn and the empty slots leave, "27%", its colour the
-- fit check's. Then the paper doll. Without the row: Durability says why, where its value would be.
local function EquipmentGroup(guid)
    local row = PR.Gear(guid)
    local rows = L()
    if not (row and row.known) then        -- both keys, in their places, with the one reason
        local why = row and NOT_GIVEN or Status(guid, "equipment")
        Add(rows, "Durability", why)
        Add(rows, "Fit", why)
        return Grp("Equipment", rows)
    end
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

-- The header's third line, under the location: the readiness phrase in its score's colour (Holger's option A, 6 Dec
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
    -- Header A (Header.lua): "Level 22 Paladin", the zone (the Hearthstone in its overlay), the readiness phrase, the
    -- experience bar and the envelope; the bar, the envelope and the Hearthstone only from an online player's own AllSet
    local head = PR.HeaderModel(guid, model.head, not offline)
    model.head = head
    -- without AllSet, "No AllSet" in the phrase's place, the whisper invite's click (Holger, 16 Dec 2026); offline has
    -- its own picture
    local missing = PR.State(guid) == "missing"
    head.name, head.offline = model.name, offline
    head.stateText, head.invite = missing and (PR.HeaderStateText(guid)) or nil, missing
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
                            tipFrame = function(tip) return PR.DetailsTipFrame(tip) end,
                            tooltip = function(tip, guid) PR.DetailsTooltip(tip, guid) end,
                            tipStamp = function(tip, guid) return PR.DetailsTipStamp(tip, guid) end,
                            tipKind = function(tip) return PR.DetailsTipKind(tip) end,
                            -- how a row's words move when they change (PR.ROW_MOTION)
                            textKind = function(key, tip) return PR.TextMotion(key, tip) end,
                            -- the side tabs' hover: that player's readiness under their name
                            tabTip = { show = function(guid, name, color, T) PR.DetailsTabTooltip(guid, name, color, T) end,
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
-- from those; a row fetched on hover change only a tooltip (PR.DetailsTipStamp). Five numbers, compared one
-- by one: no string is made.
function PR.DetailsPanelStamp(guid)
    local _, minutes = PR.OfflineText(guid)          -- "Offline for 28 min" counts up while nothing else changes
    return PR.PlayerStamp(guid), PR.DetailsTabsStamp(), PR.settingsStamp, PR.requiredStamp, minutes or 0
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
    PR.ToFront(f)
    f.ReportShowing(true)
end
-- Closed any way (Esc too, which calls no function of ours): the watch hears it at once
f:HookScript("OnHide", function() f.ReportShowing() end)

-- The minimap button: your own details panel, in a group or not
function PR.ShowOwnDetailsPanel(anchor, below)
    local me = PR.Call("RefreshSelf")
    if me then PR.ShowDetailsPanel(me, anchor, below) end
end
