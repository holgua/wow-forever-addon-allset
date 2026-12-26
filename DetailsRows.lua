-- Layer: presentation
-- AllSet: what a player's column on the AllSet window's Details tab shows (PR.DetailsModel; PartyPanel.lua draws one
-- column per player from it); the rows' hovers are DetailsHovers.lua's. Categories:
--   System     AddOns: a bar "1/3", the required add-ons loaded out of all of them, green or orange; hovering lists them,
--              then every other add-on, with their versions or why not loaded. Framerate "41 fps" and Network
--              "85 ms": the Avg of the last 15 minutes, green, orange or red; hovering shows Min, Avg and Max
--   Talents    Unspent talent points: "None" in green or "2 unspent" in red; Spells to learn: "None" in green, the
--              number, or "7, 2 new" when spells came in after the last class trainer visit; a tooltip lists them;
--              Weapon skills: a bar "5/14", always green, a tooltip with where to learn the rest
--   Bags       Bags: a bar "46/54 used" (used slots of the backpack and every normal bag together), filled by used
--              slots, the number its text names (Holger, 23 Dec 2026): green, yellow, red by the free slots a run
--              needs. Special bags only in its hover and the bag window
--   Consumables  Buff food, Drinks, Healing potions and Mana potions each a bar "3 left" (Drinks
--              and Mana potions only with mana), filled by what is left: green, yellow, red; the class reagent
--              (Ammo, Soul Shard, Ankh, Rebirth seeds) for a class that has one: "12 left" in green, "None" in red.
--   Quests     Quest log: a bar "12/35", the folded Quests category's
--   Equipment  Durability, Fit and the paper doll: every slot where the game's character window has it
-- Reads only the cache, formats only: no rule results. Where a row says whether something needs attention, a bar's
-- colour or a coloured text says so (Holger, 3 Dec 2026: no icons, the colours say it).
local _, ns = ...
local PR = ns.PR

local ROW_STATUS = PR.ROW_STATUS   -- why a row isn't here (Util.lua)
local NOT_GIVEN = PR.NOT_GIVEN

-- The model is rebuilt twice a second while a panel is open, so its tables are reused instead of made new: E makes a
-- row, L a list, Grp a category. Everything taken is given back when the next model starts (Reuse). Each panel has a
-- pool of its own.
function PR.ModelPool()
    local entries, lists, usedE, usedL = {}, {}, 0, 0
    local p = {}
    function p.E(k, v)
        usedE = usedE + 1
        local e = entries[usedE]
        if not e then e = {}; entries[usedE] = e end
        e[1], e[2], e[3], e[4], e[5], e[7], e[9], e[10], e[11] = k, v, nil, nil, nil, nil, nil, nil, nil
        e[12], e[16], e[17], e[18] = nil, nil, nil, nil
        return e
    end
    function p.L()
        usedL = usedL + 1
        local t = lists[usedL]
        if not t then t = {}; lists[usedL] = t end
        for i = #t, 1, -1 do t[i] = nil end
        t.name, t.rows = nil, nil
        return t
    end
    -- A row; returns it, so that p.Look can give its value a text colour
    function p.Add(rows, k, v)
        local e = p.E(k, v)
        rows[#rows + 1] = e
        return e
    end
    -- A row whose value is a bar: filled part of total, in color ({ r, g, b }), with text on it; tail (optional, with
    -- tailColor) a second part right after it in that colour (the Quest log: the quests not yet ready to turn in, light
    -- gun metal, Holger, 7 Dec 2026; the Quests lamp draws both, PartyPanel.lua)
    function p.Bar(rows, k, text, part, total, color, tail, tailColor)
        local e = p.Add(rows, k, text)
        e[3], e[4], e[5], e[16], e[17] = part, total, color, tail, tailColor
        return e
    end
    -- A row's value's text colour ({ r, g, b })
    function p.Look(e, color)
        e[7] = color
        return e
    end
    -- A row that is the game's character window's equipment slots around the player's class crest (p.Cell adds one slot): the slot
    -- number, its icon (a file ID or path), border and corner text colours ({ r, g, b }), the corner text, dashed (a
    -- slot not usable yet), empty (the icon dimmed), what its tooltip shows, and a bar up its inner side: how full (0 to
    -- 1, nil for none) and its colour, upgrade (Pawn's upgrade arrow in its top left corner) and hammer (the repair
    -- hammer in its top right corner: "warn" orange, "bad" red, nil for none)
    function p.Doll(rows)
        local e = p.Add(rows, "", "")
        e[11] = p.L()
        return e
    end
    function p.Cell(e, slot, icon, border, text, textColor, dashed, empty, tip, bar, barColor, upgrade, hammer)
        local c = p.E(slot, text)
        c[3], c[4], c[5], c[6], c[7], c[10] = icon, border, textColor, dashed, empty, tip
        c[8], c[9], c[12], c[13] = bar, barColor, upgrade or false, hammer or false
        e[11][#e[11] + 1] = c
        return c
    end
    -- What the tooltip of a row's key shows (handed to the panel's tooltip function)
    function p.KeyTip(e, tip) e[9] = tip; return e end
    function p.Grp(name, rows)
        local g = p.L()
        g.name, g.rows = name, rows
        return g
    end
    function p.Reuse() usedE, usedL = 0, 0 end
    return p
end
local pool = PR.ModelPool()
local L, Add, Bar, Look, Grp, Reuse = pool.L, pool.Add, pool.Bar, pool.Look, pool.Grp, pool.Reuse

local function Status(guid, item) return ROW_STATUS[PR.RowStatus(guid, item)] or "None" end

-- The bars' colours (Bar.lua)
local BAR_COLOR, NEUTRAL = PR.GRADE_BAR, PR.BAR_NEUTRAL
local GREEN = BAR_COLOR.good
-- The Quest log's quests not yet ready to turn in: gun metal with a hint of blue, #66737f (why: NEUTRAL, Bar.lua)
local QUEST_TAIL = { 0.4, 0.45, 0.5 }
local function Grade(kind, ...) return PR.Grade and PR.Grade(kind, ...) end
local function BarColor(kind, ...) return BAR_COLOR[Grade(kind, ...)] or NEUTRAL end
-- A graded row's colour is its check's (Checks.lua, the one place that judges, Holger, 7 Dec 2026), the same grade the
-- readiness score, its tooltip and the badge read: a bar's fill (a hover's text colour: CheckText, DetailsHovers.lua)
local function CheckBar(guid, id) return BAR_COLOR[PR.CheckGrade and PR.CheckGrade(guid, id)] or NEUTRAL end

-- System (Holger, 7 Dec 2026; the AddOns category with two rows, Required and Others, until then). AddOns: a bar of the
-- required add-ons the player has loaded out of all of them, "1/3", green when all are, orange otherwise (never red,
-- Holger, 22 Dec 2026); the required ones are AllSet and the add-ons this client requires (PR.Required: Pawn and
-- Questie until the leader changes the list). Hovering it lists each required one, AllSet first, then the list's
-- order, with its version in green, or in orange its state, "Disabled", "Missing"; then, under "Other AddOns", every
-- other main add-on with its full title and version, the ones not loaded in grey with their state. Made again only
-- when the row or the required list changes.
local REQUIRED_TIP = "addons.required"
-- The required add-ons in order, AllSet first (PR.RequiredStatus, the rule's check too): each { name, letter, group
-- (the row's main add-on, or nil when the player doesn't have it as one) }, with out.have and out.n
local required = {}
function PR.RequiredOf(guid, row)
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
    local req = PR.RequiredOf(guid, row)
    addonsRow, addonsStamp = row, PR.requiredStamp        -- only the latest: a row is replaced, never edited
    addonsLast.have, addonsLast.total = req.have, req.n
    addonsLast.text = ("%d/%d"):format(req.have, req.n)
    return addonsLast
end
-- How each row moves when its value changes (Holger, 9 Dec 2026, value change animations; the kinds are Motion.KINDS):
-- the one list, by row key, that every panel drawing these rows reads, so a row can't be added without saying how it
-- moves (tests/areas/motion_guard.py fails on a key a model draws without one). bar: the fill and colour glide, the
-- words count or flip; text: they count or flip; perf: a bar or words that move at most once every 2 s (Framerate,
-- Network: bars since 15 Dec 2026); snap: at once, on purpose.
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
-- The kind a text of that row moves by (Motion.Text: text, perf or snap; a bar's words count like a text)
function PR.TextMotion(key)
    local k = PR.ROW_MOTION[key]
    return (k == "perf" or k == "snap") and k or "text"
end

-- Framerate and Network (Holger's pick A, 7 Dec 2026): the Avg of the last 15 minutes, "41 fps", "85 ms", a bar in its
-- check's colour (Network's from Avg and Max together, since 22 Dec 2026) since 15 Dec 2026 (calm-party-rows round 12:
-- Framerate fills up over 0 to 60 fps, Network with the ms over 0 to 600, more is full; PR.GradeFull); the tooltip Min,
-- Avg and Max (the 5th, 50th and 95th percentile, Performance.lua) under
-- "Framerate, last 15 min" (the minutes sampled, fewer right after a login). "Measuring..." before the first
-- sample (the waiting rule); the row's status, as every row, while there is no row.
local PERF = {
    framerate = { key = "Framerate", tip = { perf = "framerate", title = "Framerate", unit = "%d fps" } },
    network = { key = "Network", tip = { perf = "network", title = "Network", unit = "%d ms" } },
}
local Text
local function PerfRow(rows, guid, name)
    local p = PERF[name]
    local r = PR.Row(guid, name)
    if not r then Add(rows, p.key, Status(guid, name)); return end
    if not r.known then Add(rows, p.key, NOT_GIVEN); return end
    if r.none then Bar(rows, p.key, PR.MEASURING, 0, 1, NEUTRAL); return end      -- an empty grey bar (15 Dec 2026)
    local full = PR.GradeFull(name)
    pool.KeyTip(Bar(rows, p.key, Text(name, p.tip.unit, r.avg), math.min(r.avg, full), full, CheckBar(guid, name)), p.tip)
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
    PerfRow(rows, guid, "framerate")
    PerfRow(rows, guid, "network")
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
-- the Details tab's words, which stay as they are; Framerate and Network before
-- their first sample "Soon...", a waiting word whose dots move (Holger, 13 Dec 2026: "Measuring..." is 60 of 50).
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
    local level = PR.Number(PR.Get(guid, "game.level"))
    if not level then return math.max(1, n) end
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
function PR.ShownFood(guid)
    if PR.FoodCounts then return PR.FoodCounts(guid) end
    local row = PR.Row(guid, "food")
    if type(row) ~= "table" then return nil end
    return row.known and row.all or row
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
-- The normal bags; the special ones are in the Bags hover and the bag window (no grade, Holger, 7 Dec 2026: a full
-- quiver or soul bag is no problem, and what they hold has its own row)
local function BagsGroup(guid)
    local rows = L()
    local space = PR.Row(guid, "space")
    if not space then Add(rows, "Bags", Status(guid, "space"))
    elseif not space.known then Add(rows, "Bags", NOT_GIVEN)
    else
        Fullness(rows, "Bags", space.free, space.total, TIP.bags, CheckBar(guid, "bags"))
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
    local food = PR.ShownFood(guid)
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
-- the most it holds; Holger, 8 Dec 2026: no "ready" in it); its tooltip names them (QuestTooltip, DetailsHovers.lua).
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

-- An empty slot below the level it opens at (Wear.lua)
local FIRST_LEVEL = PR.SLOT_FIRST_LEVEL

-- The whole character's Durability in words (Holger, 9 Dec 2026: the percentage only, never a slot name): the most
-- worn item's, "10%" (another player's 5% step without "about"; "less than 5%" at the lowest step), "Broken" at 0,
-- "100%" at full durability (another player's top step too). t: PR.WearTotals' table; d: that item's durability
function PR.DurabilityText(t, d)
    if t.lowDur <= 0 then return "Broken" end
    if d and d.about == "less" then return "less than 5%" end
    if d and d.about == "more" then return "100%" end
    return PR.Percent(t.lowDur, 100) .. "%"
end

-- The game's item quality colours, Poor to Heirloom (ITEM_QUALITY_COLORS)
local QUALITY = { [0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000", "e6cc80", "00ccff" }
-- the same as { r, g, b } for the slots' quality frame
local QUALITY_RGB = {}
for q, hex in pairs(QUALITY) do
    QUALITY_RGB[q] = { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255 }
end
PR.QUALITY_RGB = QUALITY_RGB          -- the hovers' and the bag window's too

local NO_WEAR = {}               -- a slot the model has nothing on (no equipment row)
-- An item's grade by its Fit: green down to 50%, orange down to 30%, red below (the "wear" grade), and red only while
-- the player's Fit is red and the item weighs anything for them (Holger, 22 Dec 2026: the items are part of Fit). One
-- grade for its bar on the paper doll, its hover and the Fit hover's lines.
function PR.FitRed(guid) return PR.CheckGrade and PR.CheckGrade(guid, "fit") == "bad" or false end
function PR.ItemGrade(w, weight, fitRed)
    local g = Grade("wear", w)
    if g == "bad" and not (fitRed and (weight or 0) > 0) then return "warn" end
    return g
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
function PR.FitLeft(w)
    local n = 100 - Whole(w)
    leftText[n] = leftText[n] or (n .. "%")
    return n, leftText[n]
end
-- What the two rows hand their tooltips (Holger, 9 Dec 2026: Condition split into Durability and Fit)
local EQUIP_TIP = { durability = { equip = "durability" }, fit = { equip = "fit" } }

-- The repair hammer (Holger, 9 Dec 2026, variant C): on an item below 50% durability, orange, red below the durability
-- minimum (the "durability" grade): the grade, or nil for none. dur: the item's durability left in percent
function PR.Hammer(dur)
    if not dur then return nil end
    local g = Grade("durability", dur, 100)
    return (g == "bad" or g == "warn") and g or nil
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
    local fitRed = PR.FitRed(guid)
    local function SlotColor(w, weight) return BAR_COLOR[PR.ItemGrade(w, weight, fitRed)] or NEUTRAL end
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
                      PR.Hammer(ws.dur))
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

local NONE_COLOR = { 0.75, 0.75, 0.75 }     -- "None" on Durability, nothing with durability equipped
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
        Look(Add(rows, "Durability", "None"), NONE_COLOR)
    else
        Add(rows, "Durability", PR.Row(guid, "durability") and "Unknown" or Status(guid, "durability"))
    end
    if t and t.wear then
        local left, text = PR.FitLeft(t.wear)
        pool.KeyTip(Bar(rows, "Fit", text, left, 100, CheckBar(guid, "fit")), EQUIP_TIP.fit)
    else
        Add(rows, "Fit", "Unknown")
    end
    DollRow(rows, guid, row)
    return Grp("Equipment", rows)
end

-- Who is in the party, in the order of the game's party frames (PR.FrameOrder, read into the cache as
-- game.frameOrder), and what they are called: changes only with these keys or a player leaving
local TAB_KEYS = { "game.unit", "game.frameOrder", "game.classFile", "game.displayName", "game.name", "game.status" }
function PR.ColumnsStamp()
    local n = PR.dropStamp
    for i = 1, #TAB_KEYS do n = math.max(n, PR.KeyStamp(TAB_KEYS[i])) end
    return n
end
-- The header's third line, under the location: the readiness phrase in its score's colour (Holger's option A, 6 Dec
-- 2026), "Properly ready"; nil without a phrase (Checking, no AllSet, Offline, no grades): no third line
local function Phrase(guid)
    local p = PR.ReadinessPhrase and PR.ReadinessPhrase(guid)
    return p and PR.ColorText(p.text, PR.GRADE_TEXT[p.grade])
end

-- Everything a column of the Details tab shows for one player, or nil if they are not in the group any more. One pooled
-- table: the next call, for any player, reuses it, so a column copies what it draws (PartyPanel.lua, Snapshot)
local model = { groups = {}, head = {} }
function PR.DetailsModel(guid)
    if not (PR.HasPlayer(guid) and PR.Get(guid, "game.unit")) then return nil end
    Reuse()
    local g = model.groups
    model.name = PR.Get(guid, "game.displayName") or PR.Get(guid, "game.name")
    model.class = PR.Get(guid, "game.classFile")
    model.unit = PR.Get(guid, "game.unit")
    -- the character in 3D between the slots while the game draws it, redrawn when their equipment changes
    model.figureUnit = PR.Get(guid, "game.visible") and model.unit or nil
    model.figureGear = PR.RowFp(guid, "equipment")
    -- Offline: no rows, no location, no phrase
    local offline = PR.State(guid) == "offline"
    -- The header (Header.lua): "Level 22 Paladin", the zone, the readiness phrase, the experience bar and the envelope;
    -- the bar and the envelope only from an online player's own AllSet
    local head = PR.HeaderModel(guid, model.head, not offline)
    head.name = model.name
    if offline then
        head.zone, head.phrase = nil, nil
        g[1] = nil
    else
        head.zone, head.phrase = PR.GameState(guid).zone or "Location unknown", Phrase(guid)
        g[1], g[2], g[3], g[4], g[5], g[6] = SystemGroup(guid), TalentsGroup(guid), BagsGroup(guid),
                                             ConsumablesGroup(guid), QuestsGroup(guid), EquipmentGroup(guid)
    end
    return model
end
