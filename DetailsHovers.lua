-- Layer: presentation
-- AllSet: the hovers of a player's rows on the AllSet window's Details tab (PR.DetailsTooltip), the rows themselves
-- DetailsRows.lua's (PR.DetailsModel). Each is a description Hover.lua draws; only while the mouse is on a row, so they
-- may make strings and tables. Reads only the cache, formats only: the colours are the grades'.
local _, ns = ...
local PR = ns.PR

local ROW_STATUS = PR.ROW_STATUS   -- why a row isn't here (Util.lua)
local NOT_GIVEN = PR.NOT_GIVEN

local GREEN_TEXT, RED_TEXT = PR.GRADE_TEXT.good, PR.GRADE_TEXT.bad          -- coloured text (Badges.lua)
local ORANGE_TEXT = PR.GRADE_TEXT.warn
local WHITE_TEXT = { 1, 1, 1 }
local TEXT_COLOR = { good = GREEN_TEXT, warn = ORANGE_TEXT, bad = RED_TEXT }
local function Grade(kind, ...) return PR.Grade and PR.Grade(kind, ...) end
local function TextColor(kind, ...) return TEXT_COLOR[Grade(kind, ...)] end       -- nil: white
-- A graded row's colour is its check's (Checks.lua, the one place that judges, Holger, 7 Dec 2026)
local function CheckText(guid, id) return TEXT_COLOR[PR.CheckGrade and PR.CheckGrade(guid, id)] end

-- The tips of the AddOns and the Weapon skills row (DetailsRows.lua); every other row's is a table
local REQUIRED_TIP, WEAPON_TIP = "addons.required", "weaponSkills"

local function NotLoaded(g) return g.letter ~= "L" end
local function StateWord(letter) return PR.AddOnStateInfo(letter).label end
-- Is this add-on (a folder name) a required one: AllSet, or on the required list
local function IsKey(folder)
    if folder == "AllSet" then return true end
    local l = folder:lower()
    for _, n in ipairs(PR.Required()) do if n:lower() == l then return true end end
    return false
end
-- The other add-ons in the tooltip's order: loaded first, then the others
function PR.AddOnsInOrder(row)
    local out = {}
    for _, g in ipairs(row.groups) do if not NotLoaded(g) and not IsKey(g.folder) then out[#out + 1] = g end end
    for _, g in ipairs(row.groups) do if NotLoaded(g) and not IsKey(g.folder) then out[#out + 1] = g end end
    return out
end

-- Why a food list entry doesn't count (nil when it does) and a potion's share, from the rules; without rules all count
local function Fit(guid, it)
    if PR.FoodItemFit then return PR.FoodItemFit(guid, it) end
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

-- An item's durability in words: "87%", exact, for this player's own (judged by its 5% step like everybody's, 25 Dec
-- 2026; plain says the step), "about 85%", "less than 5%" or "more than 95%" for another
-- player's 5% step (Holger, 6 Dec 2026: "use 'more than' and 'less than' for the edges"), "0%" for a broken item
-- (moved here from Equipment.lua, review F10: display words live with the display). plain: no "about" (the Durability
-- hover's list of slots, the one hover, 13 Dec 2026: "10%", the 5% step is the list's own)
function PR.DurabilityWords(d, plain)
    if d.points and not plain then return PR.Percent(d.points[1], d.points[2]) .. "%" end
    if d.about == "less" then return "less than 5%" elseif d.about == "more" then return "more than 95%" end
    local pct = PR.Percent(d[1], d[2]) .. "%"
    return (d.about and not plain) and ("about " .. pct) or pct
end

local function ItemName(guid, s)
    local items = PR.Get(guid, "game.items")
    local it = s.itemID and items and items[s.itemID]
    local name = it and it.name
    if not name then return s.itemID and ("Item ID " .. s.itemID) or "Unknown item" end
    local q = PR.QUALITY_RGB[it.quality]
    return q and PR.ColorText(name, q) or name
end

-- Durability and Fit: the model is Wear.lua's (PR.SlotWear: every slot's and the whole character's, worked out once
-- per change). The panel only draws it. Where its colours bend: the grades' edges (Grades.lua), read, never copied
-- (review F10): without colours (no PR.Grade) the strips keep their shape and are light gun metal.
local NO_WEAR = {}               -- a slot the model has nothing on (no equipment row)
local function SlotWear(guid, slot)
    local t = PR.SlotWear(guid)
    return t and t.slots[slot]
end
-- Age in the game world's words (Holger's pick A, 4 Dec 2026), one per band of the scale: New up to a quarter of the age
-- limit (green), Worn up to half (yellow), Old beyond (red). a: age's share of Fit's wear (PR.AgeWear). nil without
-- grades.
local AGE_WORD = { good = "New", warn = "Worn", bad = "Old" }
function PR.AgeWord(a) return AGE_WORD[Grade("wear", a)] end
-- Levels as the tooltip writes them: whole, or with one decimal ("11.5 levels"); bare for the scale's inner ticks
local function Levels(n, bare)
    local t = math.abs(n - math.floor(n + 0.5)) < 0.05 and ("%d"):format(math.floor(n + 0.5)) or ("%.1f"):format(n)
    if bare then return t end
    return t .. (t == "1" and " level" or " levels")
end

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
-- over its header (PR.TooltipBeside, Tooltips.lua).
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
-- A failing check's value: the one the player's model (m) has on the row with its key, as the hover says it: Required
-- AddOns how many are missing, Network its Max too when that makes the colour worse than Avg alone; Fit what to do.
-- Returns the value's lines.
local row1 = {}
function PR.ReadinessTipValue(guid, f, m)
    if f.key == "fit" then
        local advice = PR.FitAdvice(guid, f.grade == "bad" and "bad" or "warn")
        if advice then return advice end
    end
    local key = PR.CheckKey(guid, f.check)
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
-- A row's value and grade as the panel draws it for this player: the row the tooltip tip is on (its text, and the
-- grade its colour says: the bar's, or the text's; nil for white or grey). What the header's badge shows.
local GRADE_OF = {}
for g, c in pairs(PR.GRADE_BAR) do GRADE_OF[c] = g end
for g, c in pairs(TEXT_COLOR) do GRADE_OF[c] = g end
local function RowOf(guid, tip)
    local m = PR.DetailsModel(guid)
    local text, grade
    for _, grp in ipairs(m and m.groups or {}) do
        for _, e in ipairs(grp.rows or {}) do
            if e[9] == tip then text, grade = e[2], GRADE_OF[e[7]] or GRADE_OF[e[5]]; break end
        end
        if text then break end
    end
    return text, grade
end
-- A row that isn't here: "Checking..." while on its way (waiting), else why, muted grey
local function Why(d, text)
    if text == ROW_STATUS.pending then d:Waiting(text) else d:Line(text or "Unknown", MUTED) end
    return d
end
-- The header's number: the row's value on a badge of its grade's colour, while the row shows one
local function Badge(d, guid, tip)
    local text, grade = RowOf(guid, tip)
    -- the bags' hover counts free slots (its rows, its scale), so its number does too, whatever the bar's text says
    if text and tip.item == "bagList" then
        local used, total = text:match("^(%d+)/(%d+) used$")
        if used then text = ("%d/%d free"):format(total - used, total) end
    end
    if text and text ~= "" then d:Number(text, grade) end
    return d
end
-- Fix these and Improve these, each a section (none for a player with nothing to fix), into the description of a
-- column's header hover (Header.lua)
function PR.ReadinessReasons(guid, d)
    local fails = PR.ReadinessFails(guid)
    local m = fails and fails[1] and PR.DetailsModel(guid)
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
    return d
end

-- The Durability and Fit rows' tooltips, one structure (Holger, 13 Dec 2026): the key and its value on the badge
-- ("Durability  18%", "Fit  27%"); the list (Durability: every item with durability, lowest first, "Feet  10%" in its
-- grade's colour; Fit: Fill, Replace, Equip each with its slots, three a line, or "All good" in green); the scale
-- (Repair, Worn, Fine; Old, Worn, New) marked at the value; what it is in the footer.
local durList = {}
local FIT_ORDER = { "Fill", "Replace", "Equip" }
local function EquipTooltip(which, guid)
    local t, gear, sw = PR.WearTotals(guid), PR.Gear(guid), PR.SlotWear(guid)
    if which == "durability" then
        local d = PR.HoverNew("Durability")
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
    local d = PR.HoverNew("Fit")
    if not (t and gear and gear.known and sw and t.wear) then return Why(d, "Unknown") end
    local left, wearText = PR.FitLeft(t.wear)
    d:Number(wearText, PR.CheckGrade and PR.CheckGrade(guid, "fit"))
    local by, worst = PR.FitSlots(guid, "warn")
    local fitRed = PR.FitRed(guid)
    for _, verb in ipairs(FIT_ORDER) do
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

local function Level(req) return req and req > 0 and ("Level " .. req) or (req == 0 and "No level" or "Level unknown") end
local WHY = { l = "too low", h = "too high", w = "too little" }
-- Bags: each bag with its free slots (the scale under them counts free slots too, so the hover
-- says free whatever the bar's text says, Holger, 23 Dec 2026); while a newer bag list is on its way (stale) each
-- bag's free slots wait ("Checking..."): those are the last list's and would not add up to the row (223-alpha in game:
-- "23/42 free" in the tooltip, "35/42 used" on the row)
-- The normal bags, then a gold heading per special type with its bags (Holger, 20 Dec 2026, special bags A)
local stale = false
local function BagsTooltip(d, guid, list)
    local kinds = { "" }
    for _, b in ipairs(list.bags) do
        local known = false
        for _, k in ipairs(kinds) do if k == (b.kind or "") then known = true end end
        if not known then kinds[#kinds + 1] = b.kind end
    end
    for i, kind in ipairs(kinds) do
        if i > 1 then d:Head(PR.BagTypeName(kind)) end
        for _, b in ipairs(list.bags) do
            if (b.kind or "") == kind then
                local name = b.itemID and b.itemID > 0 and ItemName(guid, b) or b.label
                if stale then d:Row(name, ROW_STATUS.pending, MUTED)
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
    local food = PR.ShownFood(guid)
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
    local d = PR.HoverNew("AddOns")
    local row = PR.Row(guid, "addons")
    if not row then return Why(d, ROW_STATUS[PR.RowStatus(guid, "addons")] or "Unknown") end
    Badge(d, guid, REQUIRED_TIP)
    local G = GREEN_TEXT
    local bad = CheckText(guid, "required") or ORANGE_TEXT
    local st = PR.RequiredOf(guid, row)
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
local function PerfTooltip(guid, tip)
    local d = PR.HoverNew(tip.title)
    local r = PR.Row(guid, tip.perf)
    if not (r and r.known and not r.none) then
        if r and r.known then return d:Waiting("Measuring...") end
        return Why(d, r and NOT_GIVEN or (ROW_STATUS[PR.RowStatus(guid, tip.perf)] or "Unknown"))
    end
    d:Number(tip.unit:format(r.avg), PR.CheckGrade and PR.CheckGrade(guid, tip.perf))
    for _, x in ipairs({ { "Min", r.min }, { "Avg", r.avg }, { "Max", r.max } }) do
        d:Row(x[1], tip.unit:format(x[2]), tip.perf == "framerate" and TextColor("framerate", x[2]) or nil)
    end
    d:Foot(("Min, Avg and Max over the last %d min"):format(r.minutes or 15))
    if tip.perf == "network" and PR.Grade then d:Foot(PR.NETWORK_TEXT) end
    return d
end
-- Weapon skills: one section per weapon master of the player's faction (PR.WeaponRoute) with the weapons to learn
-- there and their cost ("Level 20" in orange for one the player hasn't the level for yet), then Already learned and
-- the weapons known, muted, then apart the Total training cost.
local function WeaponTooltip(guid)
    local d = PR.HoverNew("Weapon skills")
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
-- the same without the spell. key: the row's key, text and color: its value as the Details tab shows it.
function PR.OthersTooltip(guid, key, text, color, T)
    PR.RefreshSpellNames(guid)               -- the spell's name for the footer, on the first hover too
    local d = PR.HoverNew(key)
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
    local d = PR.HoverNew(tip.title)
    local list = PR.Row(guid, tip.item)          -- the last list held, while a newer one is on its way too
    -- Held while the new one comes, but its totals aren't shown (223-alpha in game: "Counts: 19" under a bar that said
    -- 18 left, the bag changed since the last hover): the bags' free slots wait until the new list is here
    stale = list and PR.RowStatus(guid, tip.item) == "pending"
    if tip.item ~= "spells" or (list and list.known) then Badge(d, guid, tip) end
    if tip.item == "spells" then
        local t = PR.Row(guid, "trainer")
        if not (list and list.known) and t and t.known then d:Row("Last class trainer visit", "Level " .. t.visit) end
    end
    if not list then Why(d, ROW_STATUS[PR.RowStatus(guid, tip.item)] or "Unknown")
    elseif not list.known then Why(d, NOT_GIVEN)
    elseif tip.item == "bagList" then
        BagsTooltip(d, guid, list)
    elseif tip.item == "spells" then SpellsTooltip(d, guid, list)
    elseif tip.item == "questList" then QuestTooltip(d, guid, list)
    elseif POTION_WORDS[tip.kind] then PotionTooltip(d, guid, tip, list)
    else FoodTooltip(d, guid, tip, list) end
    if tip.item == "bagList" then        -- the row opens the bag window (BagWindow.lua)
        d:Foot(PR.BagWindowShows(host, guid) and PR.BAGS_CLOSE_TEXT or PR.BAGS_CLICK_TEXT)
    end
    if tip.item == "spells" and list and list.known and #list.spells > 0 then d:Foot(PR.SPELLS_TEXT) end
    if tip.scale then d:Scale(tip.scale, BarValue(guid, tip)) end
    return d
end
-- What a bar's tooltip shows changes when its row arrives or changes, or an item's name loads. Asks for the row too.
function PR.DetailsTipStamp(tip, guid)
    if type(tip) == "table" and tip.equip then
        return PR.PlayerStamp(guid), nil
    end
    if tip == REQUIRED_TIP then
        return PR.RowFp(guid, "addons"), PR.requiredStamp
    end
    if type(tip) == "table" and tip.perf then return PR.RowFp(guid, tip.perf), nil end
    if type(tip) == "table" and tip.head then return PR.HeaderTipStamp(guid) end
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

-- What an Others bar's hover shows changes when the spell the class reagent is for gets its name (the party panel's
-- CheckTip fills it again then)
function PR.OthersTipStamp(guid)
    PR.RefreshSpellNames(guid)
    return PR.UpdatedAt(guid, "game.spellNames") or 0
end

-- What the tooltip checks compare a tooltip with its row by (TooltipChecks.lua): header, addons, perf, bags, counts
-- (food, drinks, potions), slot, durability or fit; nil for one they don't read (talents, spells, weapons, quests)
function PR.DetailsTipKind(tip)
    if tip == REQUIRED_TIP then return "addons" end
    if type(tip) ~= "table" then return nil end
    if tip.head then return tip.head end           -- "header" (Header.lua)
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
-- and random suffix its wearer has, "item:6473:15:0:0:0:0:-1203", and its bonus IDs (27 Dec 2026: on WoW Forever
-- "of Healing" is one): "item:2632:0:0:0:0:0:0::::::1:12920", the fields after the suffix empty up to the count of
-- bonus IDs (field 13); nil without an item ID
function PR.GearLink(s)
    if not (s and s.itemID) then return nil end
    local link = ("item:%d:%d:0:0:0:0:%d"):format(s.itemID, s.enchant or 0, s.suffix or 0)
    if s.bonus and #s.bonus > 0 then link = link .. "::::::" .. #s.bonus .. ":" .. table.concat(s.bonus, ":") end
    return link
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
    local hammer = d and PR.Hammer(sw.dur)
    local icon = hammer and ("|T" .. PR.REPAIR_ICON .. ":14|t ") or ""
    local link = PR.GearLink(s)
    local levelShown
    local h
    if link then
        levelShown = GameItemLines(T, link)
        h = PR.HoverNew()
        h.append = true
    else
        h = PR.HoverNew(ItemName(guid, s))
    end
    if not levelShown then h:HeadLine(s.itemLevel and ("Item level " .. s.itemLevel) or "Item level unknown") end
    local up = PR.Row(guid, "pawn")       -- an upgrade for some of the player's Pawn scales, under the item
    if up and up.known and PR.UpgradeSlots(guid, up)[s.slot] and not up.percent[s.slot] then
        h:HeadLine(PR.UPGRADE_SOME_TEXT:format(up.agree[s.slot] or 1, up.scales or 1), GREEN_TEXT)
    end
    local age, wear, a, fitRed = sw.age, sw.wear, sw.a, PR.FitRed(guid)
    -- words in a tooltip have the text colours (Holger, 8 Dec 2026: the bars' are too dark for words)
    local function WearText(w) return TEXT_COLOR[PR.ItemGrade(w, sw.weight, fitRed)] or WHITE_TEXT end
    -- an item without durability (d nil: a ring, an idol) has no Durability line
    -- An item's durability in its tooltip: red below the durability rule's minimum (30% unless the leader set another),
    -- yellow below 50%, green (the "durability" grade).
    if d then
        h:Row(icon .. "Durability", PR.DurabilityWords(d), TextColor("durability", d[1], d[2]) or WHITE_TEXT)
    elseif d == false then
        h:Row("Durability", "Unknown", MUTED)
    end
    if wear then h:Row("Fit", select(2, PR.FitLeft(wear)), WearText(wear))
    else h:Row("Fit", "Unknown", MUTED) end
    if age then h:Row("Age", PR.AgeWord(a) or Levels(age), WearText(a), true)
    else h:Row("Age", age == false and "None" or "Unknown", MUTED, true) end
    if sw.p then h:Row("Pawn", PR.PAWN_WORDS:format(sw.pct), WearText(sw.p), true)
    elseif up and up.known and up.pawn then h:Row("Pawn", PR.PAWN_NONE, nil, true)
    elseif up and up.known then h:Row("Pawn", PR.PAWN_INSTALL, MUTED, true) end
    h:Scale("fit", wear and PR.FitLeft(wear) or nil)
    h:Foot(d ~= nil and PR.WEAR_TEXT or sw.relic and not sw.p and PR.RELIC_TEXT or PR.AGE_ONLY_TEXT)
    PR.Hover(T, h)
end
-- An empty slot: the slot's name as the title; "Not equipped" while it counts, red while Fit is red, else orange (its
-- Fit 0% went,
-- Holger, 13 Dec 2026), what the player could learn for it, or why not; Pawn's upgrade in the bags
local function EmptyTip(guid, slot)
    local d = PR.HoverNew(PR.SlotName(slot))
    local sw = SlotWear(guid, slot) or NO_WEAR
    if sw.fill then                             -- counts as an item at 0%
        d:Line("Not equipped", PR.FitRed(guid) and RED_TEXT or ORANGE_TEXT)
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
-- tooltip PR.DetailsTipFrame names. host: the window the row is on, for the click hints of the rows that open the bag
-- and talent windows.
function PR.DetailsTooltip(tip, guid, host)
    local T = PR.DetailsTipFrame(tip)
    if type(tip) == "table" and tip.head then PR.HeaderTooltip(guid, T); return end   -- a column's header (Header.lua)
    if type(tip) == "table" and tip.slot and PR.GearLink(tip) then SlotTip(T, guid, tip); return end
    local d
    if tip == REQUIRED_TIP then d = AddOnsTooltip(guid)
    elseif type(tip) == "table" and tip.perf then d = PerfTooltip(guid, tip)
    elseif type(tip) == "table" and tip.item == "talents" then     -- the row opens the talent window (TalentWindow.lua)
        d = Badge(PR.HoverNew("Unspent talent points"), guid, tip)
        d:Foot(PR.TalentWindowShows(host, guid) and PR.TALENTS_CLOSE_TEXT or PR.TALENTS_CLICK_TEXT)
    elseif tip == WEAPON_TIP then d = WeaponTooltip(guid)
    elseif type(tip) == "table" and tip.item then d = BarTooltip(tip, guid, host)
    elseif type(tip) == "table" and tip.equip then d = EquipTooltip(tip.equip, guid)
    elseif type(tip) == "table" then          -- an item the game has no link for: its name and AllSet's rows
        SlotTip(T, guid, tip); return
    elseif type(tip) == "number" then d = EmptyTip(guid, tip) end
    if d then PR.Hover(T, d) end
end
