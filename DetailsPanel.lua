-- AllSet: the details panel, what a player needs to know about one player, without the debug panel's sources, ages,
-- versions and network. For now the minimap button opens it for yourself, left of your debug panel. The header is
-- the game's character window's (Holger, 3 Dec 2026): the round portrait over the top left corner, the name in gold,
-- "Level 22 Paladin" (the class in its class colour) and the location in grey below it. Categories:
--   AddOns     Required: a bar "1 / 3", the required add-ons loaded out of all of them, green or red; Others: how many
--              other add-ons; hovering either lists them with their versions or why not loaded
--   Talents    Unspent talent points: "None" in green or "2 unspent" in red; Last class trainer visit: "Level 16", red
--              when a trainer spell came in after it; Spells to learn: "None" in green or the number, a tooltip lists them;
--              Weapon skills: a bar "5 / 14", green with all, yellow otherwise, a tooltip with where to learn the rest
--   Bags       Bags: a bar "8 / 54 free" (free slots of the backpack and every normal bag together), one per type of
--              special bag ("Reagent Bag: 4 / 6 free"), filled by used slots: green, yellow, red.
--   Consumables  Buff food, Plain food, Drinks, Good health potions and Good mana potions each a bar "3 left" (Drinks
--              and Good mana potions only with mana), filled by what is left: green, yellow, red.
--   Equipment  The paper doll: every slot where the game's character window has it, the item's icon and age
-- Reads only the cache, formats only: no rule results. Where a row says whether something needs attention, a bar's
-- colour or a coloured text says so (Holger, 3 Dec 2026: no icons, the colours say it). The same window as the debug
-- panel (TreePanel.lua): collapsible categories, columns, dragged anywhere and opened there from then on.
local _, ns = ...
local PR = ns.PR

-- 300 px wide (Holger, 3 Dec 2026; 270 before): keys 110, values 136, the paper doll 234 wide around a 120 px crest
local KEY_W, VALUE_W, DOLL_W, CREST, FIGURE_W = 110, 136, 234, 120, 170
-- When a row isn't here: why, the same words as the debug panel
local ROW_STATUS = { pending = "Checking...", older = "Unknown, older AllSet", newer = "Unknown, newer AllSet",
                     none = "Unknown" }        -- no fingerprint heard: no AllSet, or no check yet
local NOT_GIVEN = "Unknown, the game didn't say"

local pool = PR.ModelPool()
local L, Add, Bar, Look, Grp, One, Reuse = pool.L, pool.Add, pool.Bar, pool.Look, pool.Grp, pool.One, pool.Reuse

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

-- The bars' colours: the tint of the game's health bar fill, whose gradient runs from about half as bright on the left
-- to this on the right (its green measured at the right end in a WoW Forever screenshot, 3 Dec 2026)
local GREEN, YELLOW, RED = { 0.50, 0.74, 0.29 }, { 0.90, 0.72, 0.20 }, { 0.80, 0.22, 0.18 }
local NEUTRAL = { 0.45, 0.45, 0.45 }       -- a bar with no target to meet: Others, full and grey
local GREEN_TEXT, RED_TEXT = { 0.25, 0.9, 0.25 }, { 1, 0.3, 0.3 }                            -- coloured text

-- AddOns, two rows (Holger's pick C, 4 Dec 2026; one comma list of every add-on until then). Required: a bar of the
-- required add-ons the player has loaded out of all of them, "1 / 3", green when all are, red otherwise (one is
-- enough for Not ready); the required ones are AllSet and the add-ons this client requires (PR.Required: Pawn and
-- Questie until the leader changes the list). Others: how many other main add-ons the row holds, loaded or not, on a full
-- grey bar (Holger, 4 Dec 2026: the same look as Required, no target to meet).
-- Hovering Required lists each required one, AllSet first, then the list's order, with its version in green, or
-- in orange its state, "Disabled", "Missing"; hovering Others lists the others with their full title and version,
-- the ones not loaded in grey with their state. Made again only when the row or the required list changes.
local REQUIRED_TIP, OTHERS_TIP = "addons.required", "addons.others"
local ORANGE_TEXT = { 1, 0.6, 0.2 }
local function NotLoaded(g) return g.letter ~= "L" end
local function StateWord(letter) return PR.AddOnStateInfo(letter).label end
-- Is this add-on (a folder name) a required one: AllSet, or on the required list
local function IsKey(folder)
    if folder == "AllSet" then return true end
    local l = folder:lower()
    for _, n in ipairs(PR.Required()) do if n:lower() == l then return true end end
    return false
end
-- The required add-ons in order, AllSet first: { name, group (the row's, or nil when the player doesn't have it) }
local required = {}
local function RequiredOf(row)
    for k in pairs(required) do required[k] = nil end
    local byFolder = {}
    for _, g in ipairs(row.groups) do byFolder[g.folder:lower()] = g end
    local seen = { allset = true }
    required[1] = { name = "AllSet", group = byFolder.allset }
    for _, n in ipairs(PR.Required()) do
        local l = n:lower()
        if not seen[l] then
            seen[l] = true
            local g = byFolder[l]
            if not g and row.byName[l] then          -- held, but not a main add-on of its own: its letter only
                g = { folder = n, letter = row.byName[l], name = n, title = n }
            end
            required[#required + 1] = { name = g and g.name or n, group = g }
        end
    end
    return required
end
local addonsRow, addonsStamp, addonsLast = nil, nil, {}
local function AddOnsCounts(row)
    if row == addonsRow and PR.requiredStamp == addonsStamp then return addonsLast end
    local have, others = 0, 0
    local req = RequiredOf(row)
    for _, r in ipairs(req) do if r.group and not NotLoaded(r.group) then have = have + 1 end end
    for _, g in ipairs(row.groups) do if not IsKey(g.folder) then others = others + 1 end end
    addonsRow, addonsStamp = row, PR.requiredStamp        -- only the latest: a row is replaced, never edited
    addonsLast.have, addonsLast.total, addonsLast.others = have, #req, others
    addonsLast.text = ("%d / %d"):format(have, #req)
    addonsLast.othersText = others == 0 and "None" or tostring(others)
    return addonsLast
end
-- The other add-ons in the tooltip's order: loaded first, then the others
function PR.AddOnsInOrder(row)
    local out = {}
    for _, g in ipairs(row.groups) do if not NotLoaded(g) and not IsKey(g.folder) then out[#out + 1] = g end end
    for _, g in ipairs(row.groups) do if NotLoaded(g) and not IsKey(g.folder) then out[#out + 1] = g end end
    return out
end
local function AddOnsGroup(guid)
    local rows = L()
    local row = PR.Row(guid, "addons")         -- the row held, also while a newer one is on its way
    if not row then
        local why = Status(guid, "addons")
        Add(rows, "Required", why)
        Add(rows, "Others", why)
    else
        local c = AddOnsCounts(row)
        pool.KeyTip(Bar(rows, "Required", c.text, c.have, c.total, c.have == c.total and GREEN or RED), REQUIRED_TIP)
        pool.KeyTip(Bar(rows, "Others", c.othersText, 1, 1, NEUTRAL), OTHERS_TIP)
    end
    return Grp("AddOns", rows)
end

-- The class trainer (Holger, 4 Dec 2026), two rows under Unspent talent points. Last class trainer visit: "Level 16",
-- red when a trainer spell came in after it (forgotten or due, the same to a leader), green otherwise. Available
-- spells: the trainer spells the player has the level for and hasn't learned, "None" in green, else the number in
-- white (leaving a spell out is the player's choice); its tooltip lists them. Both "Unknown" before AllSet saw the
-- player at their class trainer, and for an AllSet without these rows; "Checking..." while the row is on its way.
local SPELLS_TIP = { item = "spells", title = "Spells to learn" }
local VISIT_KEY, SPELLS_KEY = "Last class trainer visit", "Spells to learn"
local visitText, countText = {}, {}       -- made once, not on every redraw
local function TrainerRows(rows, guid)
    local t = PR.Row(guid, "trainer")          -- the row held, also while a newer one is on its way
    if not (t and t.known) then
        local why = not t and PR.RowStatus(guid, "trainer") == "pending" and ROW_STATUS.pending or "Unknown"
        Add(rows, VISIT_KEY, why)
        Add(rows, SPELLS_KEY, why)
        return
    end
    visitText[t.visit] = visitText[t.visit] or ("Level " .. t.visit)
    Look(Add(rows, VISIT_KEY, visitText[t.visit]), nil, t.new and RED_TEXT or GREEN_TEXT)
    if t.count == 0 then
        pool.KeyTip(Look(Add(rows, SPELLS_KEY, "None"), nil, GREEN_TEXT), SPELLS_TIP)
    else
        countText[t.count] = countText[t.count] or tostring(t.count)
        pool.KeyTip(Add(rows, SPELLS_KEY, countText[t.count]), SPELLS_TIP)
    end
end

-- Talent trees (Holger, 4 Dec 2026): the trees with points, most first, "Retribution 13, Holy 5", "None" with no point
-- spent, in white (where the points go is the player's choice); "Checking..." while the talents row is on its way, the
-- row asked for while the panel shows the player (building this row asks). A click opens the talent window
-- (TalentWindow.lua); the tooltip says so.
local TALENTS_TIP = { item = "talents", title = "Talent trees" }
PR.TALENTS_TIP = TALENTS_TIP
local function TalentTreesRow(rows, guid)
    local key = "Talent trees"
    PR.AskOnDemand(guid, "talents")         -- while the panel shows the player: their trees, for this row
    local row = PR.Row(guid, "talents")
    local text = PR.TalentTreesText(row)
    if text then pool.KeyTip(Add(rows, key, text), TALENTS_TIP); return end
    pool.KeyTip(Add(rows, key, row and NOT_GIVEN or Status(guid, "talents")), TALENTS_TIP)
end

-- Weapon skills (Holger's pick B, 4 Dec 2026, never red: a missing weapon is something to do, not a fault): a bar of
-- the weapons the player knows out of all their class can use (PR.WEAPON_CLASSES), "5 / 14", green with all, yellow
-- otherwise; its tooltip lists the missing ones by weapon master. "Unknown" for a class AllSet has no list for.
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
    pool.KeyTip(Bar(rows, WEAPON_KEY, weaponText[key], have, total, have == total and GREEN or YELLOW), WEAPON_TIP)
end

-- Unspent talent points as coloured text: "None" in green, "2 unspent" in red: one point is already too many
local unspentText = {}
local function TalentsGroup(guid)
    local rows = L()
    local key = "Unspent talent points"
    local n = PR.Row(guid, "unspentTalentPoints")
    if not PR.HasRow(guid, "unspentTalentPoints") then
        Add(rows, key, Status(guid, "unspentTalentPoints"))
    else
        if not n then Add(rows, key, NOT_GIVEN)
        elseif n == 0 then Look(Add(rows, key, "None"), nil, GREEN_TEXT)
        else
            unspentText[n] = unspentText[n] or (n .. " unspent")       -- made once, not on every redraw
            Look(Add(rows, key, unspentText[n]), nil, RED_TEXT)
        end
    end
    TalentTreesRow(rows, guid)
    TrainerRows(rows, guid)
    WeaponRow(rows, guid)
    return Grp("Talents", rows)
end

-- A fuller bar is more of the thing: a fuller bag, or more food left (Holger's user test, 3 Dec 2026: players read a
-- short bag bar as an empty bag). Bags: filled by used slots, the text the free ones, "8 / 54 free"; green up to 60%
-- full, yellow below 80%, red from 80%.
function PR.FullnessColor(used, total)
    if total <= 0 or used <= 0.6 * total then return GREEN end
    if used < 0.8 * total then return YELLOW end
    return RED
end
local texts = {}            -- [kind][number(s)] = text: made once, not on every redraw
local function Text(kind, fmt, a, b)
    local t = texts[kind]
    if not t then t = {}; texts[kind] = t end
    local k = a * 65536 + (b or 0)
    local v = t[k]
    if not v then v = fmt:format(a, b); t[k] = v end
    return v
end
local function Fullness(rows, key, free, total, tip)
    local used = math.max(0, total - free)
    local color = PR.FullnessColor(used, total)
    pool.KeyTip(Bar(rows, key, Text("free", "%d / %d free", free, total), used, total, color), tip)  -- filled by what is used
end

-- Buff food, plain food and drinks (plain food like buff food, Holger, 3 Dec 2026): filled by what is left up to
-- SUPPLY_FULL (full at 20 or more), "3 left"; red below 5, yellow below 10, green from 10.
local SUPPLY_FULL = 20
function PR.SupplyColor(n)
    if n < 5 then return RED end
    if n < 10 then return YELLOW end
    return GREEN
end
-- with (Plain food: the buff food, Holger's pick A, 5 Dec 2026: every buff food heals too, and a player with plenty
-- of it may live on it alone) counts toward the colour and shows as a striped tail after the fill; the text stays n.
local function Supply(rows, key, n, tip, with)
    local color = PR.SupplyColor(n + (with or 0))
    pool.KeyTip(Bar(rows, key, Text("left", "%d left", n), math.min(n, SUPPLY_FULL), SUPPLY_FULL, color, with), tip)
end

-- Health and mana potions (Holger, 3 Dec 2026): filled by what is left up to POTIONS_FULL (full at 5 or more), "2 left";
-- red at none, yellow at 1 or 2, green from 3. Fewer than food: a potion is drunk at most once every 2 minutes.
local POTIONS_FULL = 5
function PR.PotionColor(n)
    if n < 1 then return RED end
    if n < 3 then return YELLOW end
    return GREEN
end
local function Potions(rows, key, n, tip)
    pool.KeyTip(Bar(rows, key, Text("left", "%d left", n), math.min(n, POTIONS_FULL), POTIONS_FULL, PR.PotionColor(n)), tip)
end

-- What each bar's tooltip shows (Holger, 3 Dec 2026): the row it lists (fetched only while the mouse is on the bar),
-- which part of it, and its colour scale. Made once.
local TIP = {
    bags = { item = "bagList", title = "Bags", scale = "bags" },
    buff = { item = "foodList", title = "Buff food", kind = "buff", scale = "supply" },
    food = { item = "foodList", title = "Plain food", kind = "food", scale = "supply" },
    drink = { item = "foodList", title = "Drinks", kind = "drink", scale = "supply" },
    health = { item = "foodList", title = "Good health potions", kind = "health", scale = "potions" },
    mana = { item = "foodList", title = "Good mana potions", kind = "mana", scale = "potions" },
}
local specialTip = {}       -- [bag type] = the tooltip of that type's bar
local function SpecialTip(t)
    local tip = specialTip[t.kind]
    if not tip or tip.title ~= t.name then
        tip = { item = "bagList", title = t.name, bagKind = t.kind, scale = "bags" }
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
        Fullness(rows, "Bags", space.free, space.total, TIP.bags)
        for _, t in ipairs(space.types) do Fullness(rows, t.name, t.free, t.total, SpecialTip(t)) end
    end
    return Grp("Bags", rows)
end

-- Consumables, the game's word for them (Holger, 3 Dec 2026): Buff food, Plain food, Drinks, Good health potions and
-- Good mana potions, all from the food row. No Drinks and no Good mana potions without mana. "Good" (Holger, 4 Dec 2026,
-- after user tests: players didn't see that only potions strong enough count; "Useful health potions" didn't fit the
-- 110 px key column): a potion that restores at least PR.POTION_MIN_SHARE percent, the count left on the bar.
local function ConsumablesGroup(guid)
    local rows = L()
    local food = PR.Row(guid, "food")
    if not food or not food.known then
        local why = food and NOT_GIVEN or Status(guid, "food")
        Add(rows, "Buff food", why)
        Add(rows, "Plain food", why)
        Add(rows, "Drinks", why)
        Add(rows, "Good health potions", why)
        Add(rows, "Good mana potions", why)
    else
        Supply(rows, "Buff food", food.buff, TIP.buff)
        Supply(rows, "Plain food", food.food, TIP.food, food.buff)
        if food.drinks then Supply(rows, "Drinks", food.drinks, TIP.drink) end    -- no Drinks without mana
        if not food.potions then                                            -- an AllSet from before potions
            Add(rows, "Good health potions", ROW_STATUS.older)
            if food.drinks then Add(rows, "Good mana potions", ROW_STATUS.older) end
        else
            Potions(rows, "Good health potions", food.healthPotions, TIP.health)
            if food.manaPotions then Potions(rows, "Good mana potions", food.manaPotions, TIP.mana) end
        end
    end
    return Grp("Consumables", rows)
end

-- The level from which an empty slot counts (Holger, 4 Dec 2026): Head and Neck 25, Trinkets 30, Shoulders 15, from
-- when leveling guides and the auction houses show items for them (Azure Silk Hood at 24, about 140 on the auction
-- house; trinkets only from rare drops before level 50; Rough Bronze Shoulders at 17); Rings 15 and Cloaks 3, the
-- lowest level any item for them requires on WoW Forever (wowforever.wiki.fextralife.com, 3 Dec 2026). An empty slot
-- below that level says when it can first be filled. The other slots have items from level 1: "Not equipped".
local FIRST_LEVEL = { [1] = 25, [2] = 25, [3] = 15, [11] = 15, [12] = 15, [13] = 30, [14] = 30, [15] = 3 }
PR.SLOT_FIRST_LEVEL = FIRST_LEVEL
local availableText = {}        -- [slot] = "Available from level 15": made once
local function Empty(slot, level)
    local first = FIRST_LEVEL[slot]
    if not (first and level and level < first) then return "Not equipped" end
    availableText[slot] = availableText[slot] or ("Available from level %d"):format(first)
    return availableText[slot]
end

-- An item's durability in its tooltip: red below the durability rule's minimum (30% unless the leader set another),
-- yellow below 50%, green.
local WORN = 50
local function DurabilityMin()
    local s = PR.RuleSettings and PR.RuleSettings("durability")
    return s and s.min or 30
end
function PR.DurabilityColor(cur, max, min)
    if cur * 100 < (min or DurabilityMin()) * max then return RED end
    if cur * 100 < WORN * max then return YELLOW end
    return GREEN
end
local Age, Levels
-- The game's item quality colours, Poor to Heirloom (ITEM_QUALITY_COLORS)
local QUALITY = { [0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000", "e6cc80", "00ccff" }
-- the same as { r, g, b } for the slots' quality frame
local QUALITY_RGB = {}
for q, hex in pairs(QUALITY) do
    QUALITY_RGB[q] = { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255 }
end
PR.QUALITY, PR.QUALITY_RGB = QUALITY, QUALITY_RGB          -- the bag window's too
local function ItemName(guid, s)
    local names, quals = PR.Get(guid, "game.itemNames"), PR.Get(guid, "game.itemQualities")
    local name = s.itemID and names and names[s.itemID]
    if not name then return s.itemID and ("Item ID " .. s.itemID) or "Unknown item" end
    local q = quals and QUALITY[quals[s.itemID]]
    return q and ("|cff" .. q .. name .. "|r") or name
end
local function Pct(d) return PR.Percent(d[1], d[2]) end

-- An item's age (Holger, 3 Dec 2026): how many levels the player is past the level the item requires, so the higher,
-- the sooner it wants replacing; false for an item that requires no level, nil while the game hasn't loaded it.
-- An item that requires no level (the game says 0, as for the Ring of Iron Will on Forever, Holger in game, 3 Dec
-- 2026) is aged from its item level instead; a shirt or tabard has no age.
-- An Heirloom (quality 7) scales with its wearer, so it is always new (Holger, 4 Dec 2026): age 0.
Age = function(guid, s)
    local reqs, level = PR.Get(guid, "game.itemRequiredLevels"), PR.GameState(guid).level
    local req = s.itemID and reqs and reqs[s.itemID]
    local quals = PR.Get(guid, "game.itemQualities")
    if s.itemID and quals and quals[s.itemID] == 7 then return 0, level end
    if req == 0 then
        if s.slot == 4 or s.slot == 19 then return false end
        req = s.itemLevel
    end
    if not (req and level) then return nil end
    return math.max(0, level - req), req
end
-- An item's age limit for its wearer's level and its rarity
local function Limit(guid, s)
    local quals = PR.Get(guid, "game.itemQualities")
    return PR.AgeLimit(PR.GameState(guid).level, s.itemID and quals and quals[s.itemID])
end

-- Wear & tear (Holger, 3 Dec 2026): one share, 0 to 100%, for how much an item wants repairing or replacing; the worse
-- of what its durability has lost (100% minus durability) and its age, scaled so that the limits fall together: a
-- quarter of the item's age limit is 50% (durability 50%, where yellow starts), half of it is where red starts (100%
-- minus the durability rule's minimum, 70% unless the leader set another), the limit itself is 100%. Green up to 50%,
-- yellow up to the red limit, red above.
local WEAR_YELLOW = 50
local function RedLimit() return math.max(WEAR_YELLOW, 100 - DurabilityMin()) end
-- The age limit, levels behind at 100% (Holger, 3 Dec 2026): higher up gear wants replacing sooner, better gear lasts
-- longer. 20 levels up to wearer level 10, down to 8 at level 60 in a straight line, times the item's rarity: Poor
-- 0.75, Common 0.9, Uncommon 1, Rare 1.25, Epic 1.5, Legendary and Artifact 1.75 (Holger, 4 Dec 2026; an Heirloom is
-- always new, see Age).
PR.RARITY_LIFE = { [0] = 0.75, 0.9, 1, 1.25, 1.5, 1.75 }
function PR.AgeLimit(level, quality)
    local n = 20
    if level and level >= 60 then n = 8 elseif level and level > 10 then n = 20 - 12 * (level - 10) / 50 end
    local f = quality and (PR.RARITY_LIFE[quality] or (quality > 5 and PR.RARITY_LIFE[5])) or 1
    return n * f
end
function PR.AgeWear(age, red, limit)
    red, limit = red or RedLimit(), limit or 20
    local q = limit / 4
    if age <= q then return age * WEAR_YELLOW / q end
    if age <= 2 * q then return WEAR_YELLOW + (age - q) * (red - WEAR_YELLOW) / q end
    return math.min(100, red + (age - 2 * q) * (100 - red) / (2 * q))
end
local function DurabilityWear(d) return d[2] > 0 and 100 - d[1] * 100 / d[2] or nil end
-- An item's wear & tear, its share from age and its share from durability (nil where it has none or it's unknown)
function PR.WearAndTear(age, d, limit)
    local a = age and PR.AgeWear(age, nil, limit) or nil
    local w = d and DurabilityWear(d) or nil
    if a and w then return math.max(a, w), a, w end
    return a or w, a, w
end
function PR.WearColor(w, red)
    if w <= WEAR_YELLOW then return GREEN end
    if w <= (red or RedLimit()) then return YELLOW end
    return RED
end
-- Age in the game world's words (Holger's pick A, 4 Dec 2026), one per band of the scale: New up to a quarter of the age
-- limit (green), Worn up to half (yellow), Old beyond (red). a: age's share of wear & tear (PR.AgeWear).
function PR.AgeWord(a, red)
    if a <= WEAR_YELLOW then return "New" end
    if a <= (red or RedLimit()) then return "Worn" end
    return "Old"
end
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
    local n = math.ceil(w - 1e-9)
    return n > 0 and n or 0
end
-- What is left of an item, or of the whole character, as every bar and tooltip shows wear & tear: 100% minus it, 100%
-- new, 0% worn out ("76%"; Holger, 4 Dec 2026: no "left", the number always reads 100% good, 0% bad)
local leftText = {}
local function Left(w)
    local n = 100 - Whole(w)
    leftText[n] = leftText[n] or (n .. "%")
    return n, leftText[n]
end
local WEAR_TIP = "wear"                -- what the total's row hands its tooltip

-- The scale at the bottom of an item's tooltip: a strip of what is left of the item, worn out on the left in red to new
-- on the right in green, like every wear & tear bar (Holger, 3 Dec 2026: "less is more wear and red"); age read on top
-- (all, half, a quarter of the item's age limit, 0), durability below (0%, the rule's minimum, 50%, 100%), a white mark
-- for the item on each
local SCALE_W, SCALE_LABEL_W, SCALE_H, STRIP_H = 300, 62, 46, 6
local SCALE_LINES = 4                  -- the empty lines under the text the scale covers
local scale
local function ScaleFrame()
    if scale then return scale end
    local f = CreateFrame("Frame", nil, GameTooltip)
    f:SetSize(SCALE_W, SCALE_H)
    local function Label(font) return f:CreateFontString(nil, "OVERLAY", font) end
    f.ageLabel = Label("GameFontHighlightSmall"); f.ageLabel:SetPoint("LEFT", f, "TOPLEFT", 0, -9)
    f.ageLabel:SetText("Age")
    f.durLabel = Label("GameFontHighlightSmall"); f.durLabel:SetPoint("LEFT", f, "TOPLEFT", 0, -37)
    f.durLabel:SetText("Durability")
    f.bands, f.top, f.bottom = {}, {}, {}
    for i, c in ipairs({ GREEN, YELLOW, RED }) do
        local t = f:CreateTexture(nil, "ARTWORK")
        t:SetColorTexture(c[1], c[2], c[3])
        t:SetHeight(STRIP_H)
        f.bands[i] = t
    end
    for i = 1, 4 do f.top[i] = Label("GameFontDisableSmall"); f.bottom[i] = Label("GameFontDisableSmall") end
    f.top[1]:SetText("0 levels"); f.top[2]:SetText("5"); f.top[3]:SetText("10"); f.top[4]:SetText("20")
    f.bottom[1]:SetText("100%"); f.bottom[2]:SetText("50%"); f.bottom[4]:SetText("0%")
    f.ageMark = f:CreateTexture(nil, "OVERLAY"); f.ageMark:SetColorTexture(1, 1, 1); f.ageMark:SetSize(2, 9)
    f.durMark = f:CreateTexture(nil, "OVERLAY"); f.durMark:SetColorTexture(1, 1, 1); f.durMark:SetSize(2, 9)
    -- a tooltip the game or another add-on shows next does not keep it
    local function Off() f:Hide() end
    GameTooltip:HookScript("OnHide", Off)
    GameTooltip:HookScript("OnTooltipCleared", Off)
    f:Hide()
    scale = f
    PR.wearScale = f
    return f
end
local STRIP_W = SCALE_W - SCALE_LABEL_W - 8
local function X(w) return SCALE_LABEL_W + (100 - w) * STRIP_W / 100 end      -- w: wear & tear; 0 on the right
local STRIP_TOP = -20
local function ShowScale(a, w, limit, noDurability)
    local f = ScaleFrame()
    -- an item without durability (a ring, an idol): age only, the durability line and its percentages are left out
    f.durLabel:SetShown(not noDurability)
    for i = 1, 4 do f.bottom[i]:SetShown(not noDurability) end
    limit = limit or 20
    -- the unit on the right end ("0 levels"): on the left, "17.4 levels" ran into the half mark (Holger's screenshot,
    -- 4 Dec 2026)
    f.top[2]:SetText(Levels(limit / 4, true)); f.top[3]:SetText(Levels(limit / 2, true))
    f.top[4]:SetText(Levels(limit, true))
    local red, min = RedLimit(), DurabilityMin()
    local at = { 0, WEAR_YELLOW, red, 100 }
    for i = 1, 3 do
        local b = f.bands[i]
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", f, "TOPLEFT", X(at[i + 1]), STRIP_TOP)
        b:SetWidth(X(at[i]) - X(at[i + 1]))
    end
    f.bottom[3]:SetText(min .. "%")
    local POINT = { "RIGHT", "", "", "LEFT" }
    for i = 1, 4 do
        f.top[i]:ClearAllPoints(); f.bottom[i]:ClearAllPoints()
        f.top[i]:SetPoint("BOTTOM" .. POINT[i], f, "TOPLEFT", X(at[i]), STRIP_TOP + 2)
        f.bottom[i]:SetPoint("TOP" .. POINT[i], f, "TOPLEFT", X(at[i]), STRIP_TOP - STRIP_H - 2)
    end
    f.ageMark:SetShown(a ~= nil); f.durMark:SetShown(w ~= nil)
    if a then f.ageMark:ClearAllPoints(); f.ageMark:SetPoint("BOTTOM", f, "TOPLEFT", X(a), STRIP_TOP - STRIP_H + 2) end
    if w then f.durMark:ClearAllPoints(); f.durMark:SetPoint("TOP", f, "TOPLEFT", X(w), STRIP_TOP - 2) end
    -- Room made with empty lines, the scale laid over them. Not GameTooltip_InsertFrame: the game's code does
    -- arithmetic on the tooltip's lines, which can be secret values, and errors once AllSet called it (Holger, in game,
    -- 3 Dec 2026). Nothing is written to GameTooltip itself, so the game's tooltip stays untainted.
    for _ = 1, SCALE_LINES do GameTooltip:AddLine(" ") end
    if GameTooltip.SetMinimumWidth then GameTooltip:SetMinimumWidth(SCALE_W) end
    f:SetParent(GameTooltip)
    f:ClearAllPoints()
    f:SetPoint("BOTTOMLEFT", GameTooltip, "BOTTOMLEFT", 10, 8)
    f:Show()
end
local CHILD = "    "                   -- the indent of a row that is part of the one above it
local EXPLAIN = { 0.66, 0.66, 0.66 }   -- an explanation: grey, it matters less than the values (Holger, 4 Dec 2026)
PR.UPGRADE_TEXT = "Pawn: an upgrade for this slot is in the bags"
PR.SHIFT_TEXT = "Shift: how it is worked out"
PR.BAGS_CLICK_TEXT = "Click: what is in them"
PR.BAGS_CLOSE_TEXT = "Click: close the bag window"
PR.AGE_ONLY_TEXT = "Condition is what age leaves: the levels the item is behind its wearer. Age wears faster at higher "
    .. "levels; better items last longer."
PR.WEAR_TEXT = "Condition is the lower of two things: durability left, and what age leaves (levels the item is behind its "
    .. "wearer). Age wears faster at higher levels; better items last longer."

-- The bars' tooltips (Holger, 3 Dec 2026): what the bar counts, item by item, then its colour scale with this player
-- marked. The list is a row of its own (bagList, foodList), fetched only while the mouse is on the bar
-- (PR.AskOnDemand): "Checking..." until it is here.
local BAR_SCALES = {          -- bands (from, to, colour), the tick labels at 0, the 1st and 2nd edge and the end
    bags = { max = 100, at = { 0, 60, 80, 100 }, colors = { GREEN, YELLOW, RED }, ticks = { "0% used", "60%", "80%", "100%" } },
    supply = { max = SUPPLY_FULL, at = { 0, 5, 10, SUPPLY_FULL }, colors = { RED, YELLOW, GREEN },
               ticks = { "0", "5", "10", SUPPLY_FULL .. " or more" } },
    potions = { max = POTIONS_FULL, at = { 0, 1, 3, POTIONS_FULL }, colors = { RED, YELLOW, GREEN },
                ticks = { "0", "1", "3", POTIONS_FULL .. " or more left" } },     -- the bar's words
}
local BAR_SCALE_W, BAR_STRIP_W, BAR_SCALE_LINES = 240, 224, 2
local barScale
local function BarScaleFrame()
    if barScale then return barScale end
    local f = CreateFrame("Frame", nil, GameTooltip)
    f:SetSize(BAR_SCALE_W, 26)
    f.bands, f.ticks = {}, {}
    for i = 1, 3 do
        local t = f:CreateTexture(nil, "ARTWORK")
        t:SetHeight(STRIP_H)
        f.bands[i] = t
    end
    for i = 1, 4 do f.ticks[i] = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall") end
    f.mark = f:CreateTexture(nil, "OVERLAY"); f.mark:SetColorTexture(1, 1, 1); f.mark:SetSize(2, 10)
    local function Off() f:Hide() end
    GameTooltip:HookScript("OnHide", Off)
    GameTooltip:HookScript("OnTooltipCleared", Off)
    f:Hide()
    barScale = f
    PR.barScale = f
    return f
end
local function ShowBarScale(kind, value)
    local sc, f = BAR_SCALES[kind], BarScaleFrame()
    local function BX(v) return 8 + math.min(v, sc.max) * BAR_STRIP_W / sc.max end
    for i = 1, 3 do
        local b, c = f.bands[i], sc.colors[i]
        b:SetColorTexture(c[1], c[2], c[3])
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", f, "TOPLEFT", BX(sc.at[i]), -2)
        b:SetWidth(BX(sc.at[i + 1]) - BX(sc.at[i]))
    end
    local POINT = { "TOPLEFT", "TOP", "TOP", "TOPRIGHT" }
    for i = 1, 4 do
        local t = f.ticks[i]
        t:SetText(sc.ticks[i])
        t:ClearAllPoints()
        t:SetPoint(POINT[i], f, "TOPLEFT", BX(sc.at[i]), -2 - STRIP_H - 2)
    end
    f.value = value
    f.mark:SetShown(value ~= nil)
    if value then f.mark:ClearAllPoints(); f.mark:SetPoint("TOP", f, "TOPLEFT", BX(value), 0) end
    for _ = 1, BAR_SCALE_LINES do GameTooltip:AddLine(" ") end
    if GameTooltip.SetMinimumWidth then GameTooltip:SetMinimumWidth(BAR_SCALE_W) end
    f:SetParent(GameTooltip)
    f:ClearAllPoints()
    f:SetPoint("BOTTOMLEFT", GameTooltip, "BOTTOMLEFT", 10, 8)
    f:Show()
end

local GREY = 0.5
local function Level(req) return req and req > 0 and ("Level " .. req) or (req == 0 and "No level" or "Level unknown") end
local WHY = { l = "too low", h = "too high", w = "too little" }
local DIM = 0.72
local function BagsTooltip(T, guid, tip, list)
    local any = false
    for _, b in ipairs(list.bags) do
        if b.kind == tip.bagKind then
            local name = b.itemID and b.itemID > 0 and ItemName(guid, b) or b.label
            T:AddDoubleLine(name, ("%d / %d free"):format(b.free, b.total), 1, 1, 1, 1, 1, 1)
            any = true
        end
    end
    if not any then T:AddLine("None", GREY, GREY, GREY) end
end
-- Food and drink: what counts, its count and required level, then what doesn't and why ("Level 1, too low")
local function FoodTooltip(T, guid, tip, list)
    local reqs = PR.Get(guid, "game.itemRequiredLevels")
    local any, out = false, false
    for _, it in ipairs(list.items) do
        if it[tip.kind] and not it.why then
            T:AddDoubleLine(ItemName(guid, it) .. " |cffffffff×" .. it.count .. "|r", Level(reqs and reqs[it.itemID]),
                            1, 1, 1, 1, 1, 1)
            any = true
        elseif it[tip.kind] then out = true end
    end
    if not any then T:AddLine("None", GREY, GREY, GREY) end
    if tip.kind == "food" then          -- the colour counts the buff food too (Holger's pick A, 5 Dec 2026)
        local food = PR.Row(guid, "food")
        if food and food.known and food.buff > 0 then
            T:AddDoubleLine("With buff food", tostring(food.food + food.buff), 1, 0.82, 0, 1, 1, 1)
        end
    end
    if not out then return end
    T:AddLine("Not counted", 1, 0.82, 0)
    local names = PR.Get(guid, "game.itemNames")
    for _, it in ipairs(list.items) do
        if it[tip.kind] and it.why then
            local name = names and names[it.itemID] or ("Item ID " .. it.itemID)
            local why = reqs and reqs[it.itemID] and (Level(reqs[it.itemID]) .. ", " .. WHY[it.why])
                or (WHY[it.why]:gsub("^%l", string.upper))
            T:AddDoubleLine(name .. " ×" .. it.count, why, GREY, GREY, GREY, GREY, GREY, GREY)
        end
    end
end
-- Good health and mana potions (Holger, 4 Dec 2026, after user tests: players didn't see which potions count, nor why):
-- the rule once, in plain words, under the title, "Each heals at least 10% of full health (94)" (the number from this
-- client's view of the player's maximum, game.healthMax and game.manaMax, left out when unknown); then each potion that
-- counts with what one of them restores, "heals 34%"; then "Not counted", each with why: "heals only 9%", "needs level
-- 21". Healthstones aren't potions and are left out. A potion judged by level (the owner's game didn't say the maximum)
-- shows its level, as food does.
local POTION_WORDS = {
    health = { rule = "Each heals at least %d%% of full health", verb = "heals", max = "game.healthMax" },
    mana = { rule = "Each restores at least %d%% of full mana", verb = "restores", max = "game.manaMax" },
}
local function PotionTooltip(T, guid, tip, list)
    local w, min = POTION_WORDS[tip.kind], PR.POTION_MIN_SHARE
    local rule = w.rule:format(min)
    local max = PR.Get(guid, w.max)
    if type(max) == "number" and max > 0 then rule = ("%s (%d)"):format(rule, math.ceil(max * min / 100)) end
    T:AddLine(rule, DIM, DIM, DIM, true)
    local reqs = PR.Get(guid, "game.itemRequiredLevels")
    local any, out = false, false
    for _, it in ipairs(list.items) do
        if it[tip.kind] and not it.why then
            T:AddDoubleLine(ItemName(guid, it) .. " |cffffffff×" .. it.count .. "|r",
                            it.share and ("%s %d%%"):format(w.verb, it.share) or Level(reqs and reqs[it.itemID]),
                            1, 1, 1, 1, 1, 1)
            any = true
        elseif it[tip.kind] and it.why ~= "s" then out = true end
    end
    if not any then T:AddLine("None", GREY, GREY, GREY) end
    if not out then return end
    T:AddLine("Not counted", 1, 0.82, 0)
    local names = PR.Get(guid, "game.itemNames")
    for _, it in ipairs(list.items) do
        if it[tip.kind] and it.why and it.why ~= "s" then
            local name = names and names[it.itemID] or ("Item ID " .. it.itemID)
            local req = reqs and reqs[it.itemID]
            local why
            if it.why == "w" and it.share then why = ("%s only %d%%"):format(w.verb, it.share)
            elseif it.why == "h" and req then why = "needs level " .. req
            elseif req then why = Level(req) .. ", " .. WHY[it.why]
            else why = WHY[it.why]:gsub("^%l", string.upper) end
            T:AddDoubleLine(name .. " ×" .. it.count, why, GREY, GREY, GREY, GREY, GREY, GREY)
        end
    end
end
-- Spells to learn: the ones that came in after the last class trainer visit in red, then the ones left at a visit in
-- white, each with its icon, the level it needs and its cost, then what they cost in all
function PR.Money(copper)
    local g, si, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = g .. "g" end
    if si > 0 then parts[#parts + 1] = si .. "s" end
    if c > 0 or #parts == 0 then parts[#parts + 1] = c .. "c" end
    return table.concat(parts, " ")
end
local function SpellName(s) return s.rank ~= "" and (s.name .. " (" .. s.rank .. ")") or s.name end
-- Variant C (Holger, 4 Dec 2026): each spell's icon (the trainer's, a question mark for a list kept before icons
-- were) beside its name, and under the name its level and cost in grey, indented past the icon
local SPELL_ICON, NO_ICON = "|T%s:24:24|t ", "Interface\\Icons\\INV_Misc_QuestionMark"
local SPELL_INDENT = "|TInterface\\Common\\spacer:1:24|t "      -- as wide as the icon: an empty texture, then the space
local function SpellsTooltip(T, guid, list)
    local t = PR.Row(guid, "trainer")
    local visit = t and t.known and t.visit or 0
    local cost = 0
    for pass = 1, 2 do
        local header = false
        for _, s in ipairs(list.spells) do
            if (pass == 1) == (s.level > visit) then
                if not header then
                    T:AddLine(pass == 1 and "New since the last visit" or "Left at a visit", 1, 0.82, 0)
                    header = true
                end
                local c = pass == 1 and RED_TEXT or { 1, 1, 1 }
                T:AddLine(SPELL_ICON:format(s.icon or NO_ICON) .. SpellName(s), c[1], c[2], c[3])
                T:AddLine(SPELL_INDENT .. "Level " .. s.level .. " · " .. PR.Money(s.cost or 0), GREY, GREY, GREY)
                cost = cost + (s.cost or 0)
            end
        end
    end
    if #list.spells == 0 then T:AddLine("None", GREY, GREY, GREY); return end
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
    local food = PR.Row(guid, "food")
    if not (food and food.known) then return nil end
    if tip.kind == "food" then return food.food + food.buff end     -- the colour counts the buff food too
    return ({ buff = food.buff, drink = food.drinks, health = food.healthPotions, mana = food.manaPotions })[tip.kind]
end
-- The AddOns rows' tooltips. Required: each required add-on, its version in green ("Unknown" in grey without one;
-- AllSet's from allset.version), or its state in orange, "Disabled", "Missing". Others: each other add-on by its full
-- title with its version, as its TOC writes it (or its title, "Questie v12.17.1"); the ones not loaded in grey with
-- their state.
local function AddOnsTooltip(guid, tip)
    local T = GameTooltip
    local isRequired = tip == REQUIRED_TIP
    T:SetText(isRequired and "Required" or "Others", 1, 1, 1)
    local row = PR.Row(guid, "addons")
    if not row then T:AddLine(ROW_STATUS[PR.RowStatus(guid, "addons")] or "Unknown", GREY, GREY, GREY); return end
    if isRequired then
        local G, O = GREEN_TEXT, ORANGE_TEXT
        for _, r in ipairs(RequiredOf(row)) do
            local g = r.group
            if not g then T:AddDoubleLine(r.name, StateWord("M"), O[1], O[2], O[3], O[1], O[2], O[3])
            elseif NotLoaded(g) then T:AddDoubleLine(r.name, StateWord(g.letter), O[1], O[2], O[3], O[1], O[2], O[3])
            else
                local v = g.version or (g.folder == "AllSet" and PR.Get(guid, "allset.version")) or nil
                if v then T:AddDoubleLine(r.name, v, G[1], G[2], G[3], G[1], G[2], G[3])
                else T:AddDoubleLine(r.name, "Unknown", G[1], G[2], G[3], GREY, GREY, GREY) end
            end
        end
        return
    end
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
                local o = ORANGE_TEXT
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
local function BarTooltip(tip, guid)
    local T = GameTooltip
    T:SetText(tip.title, 1, 1, 1)
    local list = PR.Row(guid, tip.item)          -- the last list held, while a newer one is on its way too
    if not list then T:AddLine(ROW_STATUS[PR.RowStatus(guid, tip.item)] or "Unknown", GREY, GREY, GREY)
    elseif not list.known then T:AddLine(NOT_GIVEN, GREY, GREY, GREY)
    elseif tip.item == "bagList" then BagsTooltip(T, guid, tip, list)
    elseif tip.item == "spells" then SpellsTooltip(T, guid, list); return
    elseif POTION_WORDS[tip.kind] then PotionTooltip(T, guid, tip, list)
    else FoodTooltip(T, guid, tip, list) end
    if tip.item == "bagList" then        -- the row opens the bag window (BagWindow.lua)
        local open = PR.BagWindowShows and PR.BagWindowShows(tip.bagKind or "")
        T:AddLine(open and PR.BAGS_CLOSE_TEXT or PR.BAGS_CLICK_TEXT, 0.25, 0.9, 0.25)
    end
    if tip.scale then ShowBarScale(tip.scale, BarValue(guid, tip)) end
end
-- What a bar's tooltip shows changes when its row arrives or changes, or an item's name loads. Asks for the row too.
function PR.DetailsTipStamp(tip, guid)
    if tip == WEAR_TIP then return "shift", IsShiftKeyDown and IsShiftKeyDown() or false end
    if tip == REQUIRED_TIP or tip == OTHERS_TIP then
        local e = PR.CacheEntry(guid, "addons"); return e and e.fp, PR.requiredStamp
    end
    if tip == WEAPON_TIP then
        local e = PR.CacheEntry(guid, "weaponSkills"); return e and e.fp, PR.Get(guid, "game.level")
    end
    if type(tip) ~= "table" or not tip.item then return nil, nil end
    PR.AskOnDemand(guid, tip.item)
    local e = PR.players[guid] and PR.players[guid][tip.item]
    local names = PR.CacheEntry(guid, "game.itemNames")
    return e and e.fp or PR.RowStatus(guid, tip.item), names and names.updatedAt
end

-- The tooltips (only while the mouse is on them, so they may make strings). An item's slot: the slot in grey, the item
-- in its quality colour, the item level, then Condition with Durability and Age under it, each in its colour, what
-- condition is in grey, then the scale.
function PR.DetailsTooltip(tip, guid)
    local T = GameTooltip
    if tip == REQUIRED_TIP or tip == OTHERS_TIP then AddOnsTooltip(guid, tip); return end
    if tip == TALENTS_TIP then             -- the row opens the talent window (TalentWindow.lua)
        T:SetText(tip.title, 1, 1, 1)
        local open = PR.TalentWindowShows and PR.TalentWindowShows()
        T:AddLine(open and PR.TALENTS_CLOSE_TEXT or PR.TALENTS_CLICK_TEXT, 0.25, 0.9, 0.25)
        return
    end
    if tip == WEAPON_TIP then WeaponTooltip(guid); return end
    if type(tip) == "table" and tip.item then BarTooltip(tip, guid); return end
    if type(tip) == "table" then
        local s, d = tip, tip.durability
        T:SetText(s.name, 0.6, 0.6, 0.6)
        T:AddLine(ItemName(guid, s), 1, 1, 1)
        T:AddLine(s.itemLevel and ("Item level " .. s.itemLevel) or "Item level unknown", 1, 1, 1)
        local up = PR.Row(guid, "pawn")
        if up and up.known and up.slots[s.slot] then T:AddLine(PR.UPGRADE_TEXT, 0.25, 0.9, 0.25) end
        local age = Age(guid, s)
        local limit = Limit(guid, s)
        local wear, a, w = PR.WearAndTear(age, d, limit)
        -- one block (Holger, 4 Dec 2026): Condition, then Durability and Age indented under it, an empty line before and
        -- after; then the explanation in grey; then the scale
        T:AddLine(" ")
        if wear then
            local c = PR.WearColor(wear)
            T:AddDoubleLine("Condition", select(2, Left(wear)), 1, 1, 1, c[1], c[2], c[3])
        else
            T:AddDoubleLine("Condition", "Unknown", 1, 1, 1, 0.6, 0.6, 0.6)
        end
        -- an item without durability (d nil: a ring, an idol) is judged by age alone, so it has no Durability row
        if d then
            local c = PR.DurabilityColor(d[1], d[2])
            T:AddDoubleLine(CHILD .. "Durability", Pct(d) .. "%", 1, 1, 1, c[1], c[2], c[3])
        elseif d == false then
            T:AddDoubleLine(CHILD .. "Durability", "Unknown", 1, 1, 1, 0.6, 0.6, 0.6)
        end
        if age then
            local c = PR.WearColor(a)
            T:AddDoubleLine(CHILD .. "Age", PR.AgeWord(a), 1, 1, 1, c[1], c[2], c[3])
        else
            T:AddDoubleLine(CHILD .. "Age", age == false and "None" or "Unknown", 1, 1, 1, 0.6, 0.6, 0.6)
        end
        T:AddLine(" ")
        T:AddLine(d == nil and PR.AGE_ONLY_TEXT or PR.WEAR_TEXT, EXPLAIN[1], EXPLAIN[2], EXPLAIN[3], true)
        ShowScale(a, w, limit, d == nil)
        return
    end
    if tip == WEAR_TIP then                -- the whole character's wear & tear
        if PR.wearCharts then PR.wearCharts:Hide() end
        if PR.wearMap then PR.wearMap:Hide() end
        local total, slot, worst, reds, n, empty = PR.TotalWear(guid)
        if not total then return end
        local red = RedLimit()
        T:SetText("Equipment", 0.6, 0.6, 0.6)
        local c = PR.WearColor(total, red)
        T:AddDoubleLine("Condition", select(2, Left(total)), 1, 1, 1, c[1], c[2], c[3])
        if worst then
            local wc = PR.WearColor(worst, red)
            T:AddDoubleLine("Worst item", ("%s %s%s|r"):format(ItemName(guid, PR.Row(guid, "equipment").slots[slot]),
                ("|cff%02x%02x%02x"):format(wc[1] * 255, wc[2] * 255, wc[3] * 255), select(2, Left(worst))), 1, 1, 1, 1, 1, 1)
        else
            T:AddDoubleLine("Worst item", "None", 1, 1, 1, 0.6, 0.6, 0.6)
        end
        local rc = reds > 0 and RED_TEXT or GREEN_TEXT
        T:AddDoubleLine("Items in red", reds > 0 and ("%d of %d"):format(reds, n) or "None", 1, 1, 1, rc[1], rc[2], rc[3])
        local ec = empty > 0 and RED_TEXT or GREEN_TEXT
        T:AddDoubleLine("Empty slots", empty > 0 and tostring(empty) or "None", 1, 1, 1, ec[1], ec[2], ec[3])
        if IsShiftKeyDown and IsShiftKeyDown() then PR.ShowWearCharts(guid); return end
        T:AddLine(PR.SHIFT_TEXT, 0.25, 0.9, 0.25)
        PR.ShowWearMap(guid, slot)
        return
    end
    if type(tip) == "number" then          -- an empty slot
        T:SetText(PR.SlotName(tip), 0.6, 0.6, 0.6)
        if PR.FillableSlot(guid, tip) then          -- counts as an item at 0%
            T:AddLine("Not equipped", ORANGE_TEXT[1], ORANGE_TEXT[2], ORANGE_TEXT[3])
            local c = PR.WearColor(100, RedLimit())
            T:AddDoubleLine("Condition", "0%", 1, 1, 1, c[1], c[2], c[3])
        else
            local can = PR.UnusableSlot(guid, tip)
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
        local up = PR.Row(guid, "pawn")
        if up and up.known and up.slots[tip] then T:AddLine(PR.UPGRADE_TEXT, 0.25, 0.9, 0.25) end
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
    local icons, level = PR.Get(guid, "game.itemIcons"), PR.GameState(guid).level
    local quals = PR.Get(guid, "game.itemQualities")
    local up = PR.Row(guid, "pawn")
    local upgrades = up and up.known and up.slots
    local red = RedLimit()
    for _, slot in ipairs(PR.EQUIPMENT_SLOTS) do
        local s = row.slots[slot]
        if s then
            local wear = PR.WearAndTear(Age(guid, s), s.durability, Limit(guid, s))
            local icon = s.itemID and icons and icons[s.itemID] or UNKNOWN_ICON
            local q = s.itemID and quals and quals[s.itemID]
            pool.Cell(e, slot, icon, q and q >= 1 and QUALITY_RGB[q] or nil, nil, nil, false, false, s,
                      wear and (100 - wear) / 100, wear and PR.WearColor(wear, red), upgrades and upgrades[slot])
        else
            local first = FIRST_LEVEL[slot]
            local later = first and level and level < first
            -- an empty slot gets the arrow too (Holger, 4 Dec 2026): a one-handed weapon in the bags with the off hand
            -- empty is a Pawn upgrade for the off hand, and the arrow showed nowhere
            -- one the player could fill: an empty bar, an item at 0% (Holger's pick B, 4 Dec 2026)
            local fill = not later and PR.FillableSlot(guid, slot, row, upgrades or false)
            -- one the player can't use (Holger's pick B, 4 Dec 2026): dimmed in a dashed frame, like one that opens later,
            -- with no level in the corner
            local off = later or PR.UnusableSlot(guid, slot, upgrades or false) ~= nil
            pool.Cell(e, slot, EMPTY_ICON[slot], off and LATER or nil, later and Number(first) or nil,
                      later and LATER or nil, off, off, slot, fill and 0 or nil, fill and PR.WearColor(100, red) or nil,
                      upgrades and upgrades[slot])
        end
    end
end

-- The whole character's wear & tear (Holger, 3 Dec 2026, his pick C): the weighted average of the equipped items'
-- wear & tear, each slot counted as much as the game makes it worth (its share of an item's power): head, chest, legs
-- and the main hand 1; shoulders, hands, waist, feet 0.75; trinkets 0.7; neck, back, wrists, rings, the off hand and
-- the ranged slot 0.55 (for hunters the ranged slot 1 and the main hand 0.55); shirt and tabard don't count. Items
-- whose wear & tear isn't known are left out. Returns the total (nil when no item counts), the worst item's slot and
-- its wear & tear, how many items are red and how many count.
PR.SLOT_WEIGHT = { 1, 0.55, 0.75, 0, 1, 0.75, 1, 0.75, 0.55, 0.75, 0.55, 0.55, 0.7, 0.7, 0.55, 1, 0.55, 0.55, 0 }
local function SlotWeight(slot, class)
    if class == "HUNTER" then
        if slot == 18 then return 1 elseif slot == 16 then return 0.55 end
    end
    return PR.SLOT_WEIGHT[slot] or 0
end
-- An empty slot the player could fill (Holger's pick B, 4 Dec 2026: it counts in Condition as an item at 0%): the slot
-- counts for something (never Shirt or Tabard), it is open at the player's level (PR.SLOT_FIRST_LEVEL, the others from
-- level 1), the off hand only next to a main hand that isn't two-handed (game.itemEquipLocs; not while that isn't
-- known), the ranged slot not for Paladins, Druids and Shamans (relics: few, none at low level). A Pawn upgrade in the
-- bags for the slot makes any other empty slot one: the item is already there.
local RELIC_CLASS = { PALADIN = true, DRUID = true, SHAMAN = true }

-- An empty Ranged slot the player can't use (Holger's pick B, 4 Dec 2026): their weaponSkills row is here and holds
-- none of Bows, Crossbows, Guns, Thrown and Wands, and no Pawn upgrade for the slot is in the bags. Returns the names of
-- those their class can learn (PR.WEAPON_CLASSES, in PR.WEAPON_SKILLS' order; empty for a Paladin, Druid or Shaman, or
-- a class AllSet has no list for), else nil. Only the Ranged slot: any class can hold an off-hand item.
local RANGED_SKILLS = { "bow", "cbw", "gun", "thr", "wnd" }
local rangedOfClass = {}        -- [classFile] = the names of the ranged weapons it can learn
function PR.UnusableSlot(guid, slot, upgrades)
    if slot ~= 18 then return nil end
    local skills = PR.Row(guid, "weaponSkills")
    if not (skills and skills.known and skills.skills) then return nil end
    for _, code in ipairs(RANGED_SKILLS) do
        if skills.skills[code] then return nil end
    end
    if upgrades == nil then
        local up = PR.Row(guid, "pawn")
        upgrades = up and up.known and up.slots or false
    end
    if upgrades and upgrades[slot] then return nil end
    local class = PR.Get(guid, "game.classFile") or ""
    local can = rangedOfClass[class]
    if not can then                 -- made once per class: the panel redraws twice a second
        can = {}
        for _, code in ipairs(RANGED_SKILLS) do
            for _, c in ipairs(PR.WEAPON_CLASSES[class] or {}) do
                if c == code then can[#can + 1] = PR.WEAPON_SKILL_BY_CODE[code].name end
            end
        end
        rangedOfClass[class] = can
    end
    return can
end

function PR.FillableSlot(guid, slot, row, upgrades)
    row = row or PR.Row(guid, "equipment")
    if not (row and row.known) or row.slots[slot] then return false end
    local class = PR.Get(guid, "game.classFile")
    if SlotWeight(slot, class) == 0 then return false end
    if upgrades == nil then
        local up = PR.Row(guid, "pawn")
        upgrades = up and up.known and up.slots or false
    end
    if upgrades and upgrades[slot] then return true end
    local first = FIRST_LEVEL[slot]
    if first then
        local level = PR.GameState(guid).level
        if not (level and level >= first) then return false end
    end
    if slot == 17 then
        local main = row.slots[16]
        if main then
            local locs = PR.Get(guid, "game.itemEquipLocs")
            local loc = main.itemID and locs and locs[main.itemID]
            if not loc or loc == "INVTYPE_2HWEAPON" then return false end
        end
    elseif slot == 18 then
        if not class or RELIC_CLASS[class] or PR.UnusableSlot(guid, slot, upgrades) then return false end
    end
    return true
end

function PR.TotalWear(guid, row)
    row = row or PR.Row(guid, "equipment")
    if not (row and row.known) then return nil end
    local class, red = PR.Get(guid, "game.classFile"), RedLimit()
    local up = PR.Row(guid, "pawn")
    local upgrades = up and up.known and up.slots or false
    local sum, weights, worstSlot, worst, reds, n, empty = 0, 0, nil, nil, 0, 0, 0
    for _, slot in ipairs(PR.EQUIPMENT_SLOTS) do
        local s = row.slots[slot]
        local k = SlotWeight(slot, class)
        if s and k > 0 then
            local w = PR.WearAndTear(Age(guid, s), s.durability, Limit(guid, s))
            if w then
                sum, weights, n = sum + w * k, weights + k, n + 1
                if w > red then reds = reds + 1 end
                if not worst or w > worst then worstSlot, worst = slot, w end
            end
        elseif not s and k > 0 and PR.FillableSlot(guid, slot, row, upgrades) then
            sum, weights, empty = sum + 100 * k, weights + k, empty + 1      -- an item at 0%
        end
    end
    if weights == 0 then return nil end
    return sum / weights, worstSlot, worst, reds, n, empty
end
-- The whole character's wear & tear with Shift held (Holger, 3 Dec 2026: "all of the explainer in the tooltip on
-- shift", then only its two charts): side by side, what age leaves of an item (its curve, worn out at the bottom in red
-- like every wear & tear bar, durability's straight line, a dot per item of this player's in its quality colour) and
-- the age limit by level per rarity, marked at the player's level. Laid over empty lines like the item scale.
local CHART_COL_W, CHART_GAP, PLOT_H, LIMIT_PLOT_W = 230, 20, 110, 100
local CHARTS_W = 2 * CHART_COL_W + CHART_GAP
local RARITY_NAMES = { [0] = "Poor", "Common", "Uncommon", "Rare", "Epic", "Legendary" }
-- A frame laid over a tooltip's empty lines, drawing with lines, font strings and textures it keeps and reuses; it
-- goes with the tooltip
local function NewChartFrame()
    local f = CreateFrame("Frame", nil, GameTooltip)
    f:SetSize(CHARTS_W, 200)
    local lines, used = {}, 0
    function f.Line(x1, y1, x2, y2, c, thick)
        used = used + 1
        local l = lines[used]
        if not l then l = f:CreateLine(nil, "ARTWORK"); lines[used] = l end
        l:SetThickness(thick or 2)
        l:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
        l:SetStartPoint("TOPLEFT", f, x1, y1); l:SetEndPoint("TOPLEFT", f, x2, y2)
        l:Show()
    end
    local labels, tused = {}, 0
    function f.Text(font, x, y, text, point, width)
        tused = tused + 1
        local t = labels[tused]
        if not t then t = f:CreateFontString(nil, "OVERLAY", font); labels[tused] = t end
        if t.SetFontObject then t:SetFontObject(font) end
        t:SetWidth(width or 0)
        t:SetJustifyH(point and point:find("RIGHT") and "RIGHT" or point and not point:find("LEFT") and "CENTER" or "LEFT")
        t:SetWordWrap(width ~= nil)
        t:ClearAllPoints(); t:SetPoint(point or "TOPLEFT", f, "TOPLEFT", x, y)
        t:SetText(text); t:Show()
        return t
    end
    local rects, rused = {}, 0
    function f.Rect(x, y, w, h, c, layer)
        rused = rused + 1
        local t = rects[rused]
        if not t then t = f:CreateTexture(nil, layer or "ARTWORK"); rects[rused] = t end
        t:SetDrawLayer(layer or "ARTWORK")
        t:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
        t:ClearAllPoints(); t:SetPoint("TOPLEFT", f, "TOPLEFT", x, y); t:SetSize(w, h); t:Show()
    end
    -- an icon centred on x, y, size px, in a 1 px frame of colour c
    local icons, iused = {}, 0
    function f.Icon(x, y, size, texture, c)
        local h = size / 2
        f.Rect(x - h, y + h, size, size, c, "ARTWORK")
        iused = iused + 1
        local t = icons[iused]
        if not t then t = f:CreateTexture(nil, "OVERLAY"); icons[iused] = t end
        t:SetTexture(texture)
        t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        t:ClearAllPoints(); t:SetPoint("TOPLEFT", f, "TOPLEFT", x - h + 1, y + h - 1); t:SetSize(size - 2, size - 2)
        t:Show()
        return t
    end
    function f.Reset()
        for i = 1, used do lines[i]:Hide() end
        for i = 1, tused do labels[i]:Hide() end
        for i = 1, rused do rects[i]:Hide() end
        for i = 1, iused do icons[i]:Hide() end
        used, tused, rused, iused = 0, 0, 0, 0
    end
    f.counts = function() return used, tused, rused, iused end
    local function Off() f:Hide() end
    GameTooltip:HookScript("OnHide", Off)
    GameTooltip:HookScript("OnTooltipCleared", Off)
    f:Hide()
    return f
end
local charts
local function ChartsFrame()
    if charts then return charts end
    charts = NewChartFrame()
    PR.wearCharts = charts
    return charts
end
local GRID, AXIS, DOT_EDGE = { 1, 1, 1, 0.15 }, { 0.75, 0.75, 0.75 }, { 0, 0, 0 }
local DUR_LINE = { 0.6, 0.67, 0.73 }
local function Fraction(n)
    if n == 0.25 then return "1/4 limit" elseif n == 0.5 then return "1/2 limit" elseif n == 1 then return "limit" end
    return "0"
end
-- The items the total counts with a known age: { age, limit, share, quality }; only while the tooltip is built
local function AgedItems(guid)
    local row, out = PR.Row(guid, "equipment"), {}
    if not (row and row.known) then return out end
    local class, quals = PR.Get(guid, "game.classFile"), PR.Get(guid, "game.itemQualities")
    for _, slot in ipairs(PR.EQUIPMENT_SLOTS) do
        local s = row.slots[slot]
        if s and SlotWeight(slot, class) > 0 then
            local age = Age(guid, s)
            if age then
                local limit = Limit(guid, s)
                out[#out + 1] = { age = age, limit = limit, share = PR.AgeWear(age, nil, limit),
                                  quality = s.itemID and quals and quals[s.itemID] }
            end
        end
    end
    return out
end
function PR.ShowWearCharts(guid)
    local f = ChartsFrame()
    f.Reset()
    local red, level = RedLimit(), PR.GameState(guid).level
    -- Left: what age leaves of an item
    local head = 0
    f.Text("GameFontNormal", 0, head, "Age share")
    local t1 = f.Text("GameFontHighlightSmall", 0, head - 16, ("What age leaves of an item: %d%% at a quarter of its "
        .. "age limit, %d%% (the durability minimum) at half, none at the limit. Durability lost counts straight.")
        :format(100 - WEAR_YELLOW, 100 - red), "TOPLEFT", CHART_COL_W)
    t1:SetTextColor(0.6, 0.6, 0.6)
    -- Right: the age limit by level, per rarity
    local rx = CHART_COL_W + CHART_GAP
    f.Text("GameFontNormal", rx, head, level and ("Age limit at level %d"):format(level) or "Age limit")
    local t2 = f.Text("GameFontHighlightSmall", rx, head - 16,
        "20 levels up to level 10, down to 8 at level 60, times the item's rarity.", "TOPLEFT", CHART_COL_W)
    t2:SetTextColor(0.6, 0.6, 0.6)
    local top = head - 16 - math.max(t1:GetStringHeight(), t2:GetStringHeight()) - 14
    -- the left plot: x a share of the age limit, y what is left (100% at the top)
    local lx, lw = 30, CHART_COL_W - 40
    local function LX(share) return lx + share * lw end
    local function LY(left) return top - (100 - left) * PLOT_H / 100 end
    local bands = { { 100, 100 - WEAR_YELLOW, GREEN }, { 100 - WEAR_YELLOW, 100 - red, YELLOW }, { 100 - red, 0, RED } }
    for _, b in ipairs(bands) do
        f.Rect(lx, LY(b[1]), lw, LY(b[1]) - LY(b[2]), { b[3][1], b[3][2], b[3][3], 0.22 }, "BACKGROUND")
    end
    for _, v in ipairs({ 100, 100 - WEAR_YELLOW, 100 - red, 0 }) do
        f.Line(lx, LY(v), lx + lw, LY(v), GRID, 1)
        f.Text("GameFontDisableSmall", lx - 3, LY(v) + 5, v .. "%", "TOPRIGHT")
    end
    for _, x in ipairs({ 0, 0.25, 0.5, 1 }) do
        f.Line(LX(x), top, LX(x), LY(0), GRID, 1)
        f.Text("GameFontDisableSmall", LX(x), LY(0) - 3, Fraction(x), x == 1 and "TOPRIGHT" or x == 0 and "TOPLEFT" or "TOP")
    end
    for i = 0, 9 do                                   -- durability: straight, dashed
        local a, b = i / 10, i / 10 + 0.05
        f.Line(LX(a), LY(100 - a * 100), LX(b), LY(100 - b * 100), DUR_LINE, 1.5)
    end
    f.Text("GameFontDisableSmall", LX(0.66), LY(38), "Durability", "BOTTOMLEFT"):SetTextColor(DUR_LINE[1], DUR_LINE[2], DUR_LINE[3])
    local curve = { { 0, 100 }, { 0.25, 100 - WEAR_YELLOW }, { 0.5, 100 - red }, { 1, 0 } }
    local GOLD = { 1, 0.82, 0 }
    for i = 1, 3 do
        f.Line(LX(curve[i][1]), LY(curve[i][2]), LX(curve[i + 1][1]), LY(curve[i + 1][2]), GOLD, 2.5)
    end
    f.Text("GameFontNormalSmall", LX(0.74), LY(10), "Age", "TOPRIGHT")
    for _, it in ipairs(AgedItems(guid)) do
        local x, y = LX(math.min(1, it.age / it.limit)), LY(100 - it.share)
        local c = QUALITY_RGB[it.quality] or QUALITY_RGB[1]
        f.Rect(x - 4, y + 4, 8, 8, DOT_EDGE, "OVERLAY")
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
        local lab = f.Text("GameFontHighlightSmall", PX(60) + 8, labelYs[q] + lift,
            ("%s x%s"):format(RARITY_NAMES[q], ("%g"):format(PR.RARITY_LIFE[q])), "TOPLEFT")
        lab:SetTextColor(c[1], c[2], c[3])
    end
    local height = -(PY(0)) + 16
    f:SetSize(CHARTS_W, height)
    for _ = 1, math.ceil(height / 12) do GameTooltip:AddLine(" ") end
    if GameTooltip.SetMinimumWidth then GameTooltip:SetMinimumWidth(CHARTS_W) end
    f:SetParent(GameTooltip)
    f:ClearAllPoints()
    f:SetPoint("BOTTOMLEFT", GameTooltip, "BOTTOMLEFT", 10, 8)
    f:Show()
end


-- Where every item sits (Holger's pick A, 4 Dec 2026; drawn as his pick A1, "soft field", 4 Dec 2026), on hovering
-- Condition: a map, age across (new on the left, at its age limit on the right, past it at the edge), durability up
-- (100% at the top). Its ground is one picture (Media/ConditionField, scripts/condition_map_textures.py): every point
-- shaded by the condition an item there would have, one smooth blend from deep red through amber to green, with a
-- soft vignette and round corners; both axes are shares, so it is the same for every player. Condition is the lower
-- of the two, so where it is 75%, 50% and the durability minimum is an L, drawn as a line with a round corner and its
-- number at the top. Items without durability (neck, rings, trinkets) sit in a strip above it (Media/ConditionStrip,
-- the same blend by age), at their age; every empty slot the player could fill in the bottom right corner, its empty
-- slot picture in a red ring, with "Empty". Each item is its icon, round, in a ring of its quality colour, on a glow
-- of its condition colour (green, yellow, red), bigger the more its slot counts (PR.SLOT_WEIGHT: 18 px at 0.55 to 25
-- px at 1), the worst item in a white ring. Items whose age or durability isn't known aren't drawn. Laid over empty
-- lines like the charts.
local MAP_W, MAP_LEFT, MAP_PLOT_H, MAP_STRIP_H = 440, 44, 180, 22
local MAP_EMPTY_TEXT, MAP_NONE_TEXT, MAP_AGE_TEXT = "Empty", "None", "Age: levels behind, a share of its age limit"
PR.MAP_AGE_TEXT = MAP_AGE_TEXT
local MAP_MEDIA = "Interface\\AddOns\\AllSet\\Media\\"
local ROUND_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local WHITE = { 1, 1, 1 }
local CONTOUR, CONTOUR_FAINT = { 1, 1, 1, 0.8 }, { 1, 1, 1, 0.35 }
local function IconSize(k) return math.floor(15 + (k - 0.55) / 0.45 * 7 + 0.5) + 3 end
PR.MapIconSize = IconSize
-- The share of the age limit at which age leaves c% (PR.AgeWear turned round)
function PR.ShareLeaving(c, red)
    local w = 100 - c
    if w <= WEAR_YELLOW then return w / WEAR_YELLOW * 0.25 end
    if w <= red and red > WEAR_YELLOW then return 0.25 + (w - WEAR_YELLOW) / (red - WEAR_YELLOW) * 0.25 end
    return math.min(1, 0.5 + (w - red) / (100 - red) * 0.5)
end
local map
-- A picture from Media/ (or any file) at x, y (top left), w x h, tinted c; round = masked round, an icon's border cut
local images, imagesUsed = {}, 0
local function Image(f, x, y, w, h, file, layer, c, round)
    imagesUsed = imagesUsed + 1
    local key = (round and "r" or "p") .. imagesUsed
    local t = images[key]
    if not t then
        t = f:CreateTexture(nil, layer)
        if round then
            local m = f:CreateMaskTexture()
            m:SetTexture(ROUND_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            m:SetAllPoints(t)
            t:AddMaskTexture(m)
        end
        images[key] = t
    end
    t:SetDrawLayer(layer)
    t:SetTexture(file)
    if round then t:SetTexCoord(0.08, 0.92, 0.08, 0.92) else t:SetTexCoord(0, 1, 0, 1) end
    t:SetVertexColor(c and c[1] or 1, c and c[2] or 1, c and c[3] or 1)
    t:SetAlpha(c and c[4] or 1)
    t:ClearAllPoints(); t:SetPoint("TOPLEFT", f, "TOPLEFT", x, y); t:SetSize(w, h); t:Show()
    return t
end
local function HideImages()
    for _, t in pairs(images) do t:Hide() end
    imagesUsed = 0
end
function PR.ShowWearMap(guid, worstSlot)
    if not map then map = NewChartFrame(); PR.wearMap = map end
    local f = map
    f.Reset(); HideImages()
    local red, row = RedLimit(), PR.Row(guid, "equipment")
    local x0, x1 = MAP_LEFT, MAP_W - 12
    local stripY = -16                                           -- the strip's top
    local top = stripY - MAP_STRIP_H - 8                         -- the plot's top
    local bottom = top - MAP_PLOT_H
    local function AtAge(share) return x0 + math.min(1, share) * (x1 - x0) end
    local function AtDur(d) return bottom + d * MAP_PLOT_H / 100 end
    Image(f, x0, top, x1 - x0, MAP_PLOT_H, MAP_MEDIA .. "ConditionField", "BACKGROUND")
    Image(f, x0, stripY, x1 - x0, MAP_STRIP_H, MAP_MEDIA .. "ConditionStrip", "BACKGROUND")
    f.Text("GameFontHighlightSmall", 0, 0, "Durability", "TOPLEFT")
    f.Text("GameFontDisableSmall", x0 - 4, stripY - MAP_STRIP_H / 2 + 5, MAP_NONE_TEXT, "TOPRIGHT")
    local dmin = 100 - red
    for _, v in ipairs({ 100, 100 - WEAR_YELLOW, dmin, 0 }) do
        f.Text("GameFontDisableSmall", x0 - 4, AtDur(v) + 5, v .. "%", "TOPRIGHT")
    end
    for _, x in ipairs({ 0, 0.25, 0.5, 1 }) do
        f.Text("GameFontDisableSmall", AtAge(x), bottom - 3, Fraction(x), x == 1 and "TOPRIGHT" or x == 0 and "TOPLEFT" or "TOP")
    end
    f.Text("GameFontHighlightSmall", (x0 + x1) / 2, bottom - 18, MAP_AGE_TEXT, "TOP")
    -- where condition is 75%, 50% and the minimum: along durability c from the left, a round corner, up at the age
    -- that leaves c, on through the strip
    for _, c in ipairs({ 75, 100 - WEAR_YELLOW, dmin }) do
        local col, thick = c == 75 and CONTOUR_FAINT or CONTOUR, c == 75 and 1 or 1.5
        local cx, cy = AtAge(PR.ShareLeaving(c, red)), AtDur(c)
        local r = math.min(8, cx - x0, top - cy)
        f.Line(x0, cy, cx - r, cy, col, thick)
        local px, py = cx - r, cy
        for i = 1, 4 do
            local a = i * math.pi / 8
            local nx, ny = cx - r + r * math.sin(a), cy + r - r * math.cos(a)
            f.Line(px, py, nx, ny, col, thick)
            px, py = nx, ny
        end
        f.Line(cx, cy + r, cx, top, col, thick)
        f.Line(cx, stripY - MAP_STRIP_H, cx, stripY, col, thick)
        f.Text("GameFontHighlightSmall", cx + 3, top - 3, c .. "%", "TOPLEFT")
    end
    local items, empties = {}, {}
    if row and row.known then
        local class, quals = PR.Get(guid, "game.classFile"), PR.Get(guid, "game.itemQualities")
        local icons = PR.Get(guid, "game.itemIcons")
        local up = PR.Row(guid, "pawn")
        local upgrades = up and up.known and up.slots or false
        for _, slot in ipairs(PR.EQUIPMENT_SLOTS) do
            local s, k = row.slots[slot], SlotWeight(slot, class)
            if s and k > 0 then
                local age, d = Age(guid, s), s.durability
                if age and d ~= false and not (d and d[2] <= 0) then
                    local q = s.itemID and quals and quals[s.itemID]
                    local limit = Limit(guid, s)
                    items[#items + 1] = { slot = slot, k = k, share = age / limit,
                                          dur = d and d[1] * 100 / d[2], q = q,
                                          wear = PR.WearAndTear(age, d or nil, limit),
                                          icon = s.itemID and icons and icons[s.itemID] or UNKNOWN_ICON }
                end
            elseif not s and k > 0 and PR.FillableSlot(guid, slot, row, upgrades) then
                empties[#empties + 1] = { slot = slot, k = k }
            end
        end
    end
    -- the bigger ones first, so a smaller one on top of one stays in sight; the worst item last
    table.sort(items, function(a, b)
        if (a.slot == worstSlot) ~= (b.slot == worstSlot) then return b.slot == worstSlot end
        if a.k ~= b.k then return a.k > b.k end
        return a.slot < b.slot
    end)
    for _, it in ipairs(items) do
        local size = IconSize(it.k)
        local h = size / 2
        local x, y = AtAge(it.share), it.dur and AtDur(it.dur) or stripY - MAP_STRIP_H / 2
        x = math.max(x0 + h, math.min(x1 - h, x))
        y = math.max(bottom + h, math.min(stripY - h, y))
        local g = size * 1.9
        local c = PR.WearColor(it.wear, red)
        Image(f, x - g / 2, y + g / 2, g, g, MAP_MEDIA .. "Glow", "BORDER", { c[1], c[2], c[3], 0.9 })
        if it.slot == worstSlot then
            Image(f, x - h - 3, y + h + 3, size + 6, size + 6, MAP_MEDIA .. "Ring", "BORDER", WHITE)
        end
        local ih = size * 0.39
        Image(f, x - ih, y + ih, 2 * ih, 2 * ih, it.icon, "ARTWORK", nil, true)
        Image(f, x - h, y + h, size, size, MAP_MEDIA .. "Ring", "OVERLAY", QUALITY_RGB[it.q] or QUALITY_RGB[1])
    end
    local ex = x1 - 4
    for _, e in ipairs(empties) do
        local size = IconSize(e.k)
        local h, ih = size / 2, size * 0.39
        local x, y = ex - h, bottom + 4 + h
        Image(f, x - ih, y + ih, 2 * ih, 2 * ih, EMPTY_ICON[e.slot], "ARTWORK", nil, true)
        Image(f, x - h, y + h, size, size, MAP_MEDIA .. "Ring", "OVERLAY", RED_TEXT)
        ex = ex - size - 3
    end
    if #empties > 0 then
        f.Text("GameFontHighlightSmall", ex - 2, bottom + 16, MAP_EMPTY_TEXT, "TOPRIGHT")
            :SetTextColor(RED_TEXT[1], RED_TEXT[2], RED_TEXT[3])
    end
    local height = -(bottom - 32)
    f:SetSize(MAP_W, height)
    for _ = 1, math.ceil(height / 12) do GameTooltip:AddLine(" ") end
    if GameTooltip.SetMinimumWidth then GameTooltip:SetMinimumWidth(MAP_W) end
    f:SetParent(GameTooltip)
    f:ClearAllPoints()
    f:SetPoint("BOTTOMLEFT", GameTooltip, "BOTTOMLEFT", 10, 8)
    f:Show()
    return #items, #empties
end

-- The paper doll (Holger, 3 Dec 2026: no Durability row, each slot's wear & tear covers it), the whole character's
-- wear & tear in a row above it (Holger, 3 Dec 2026): a bar of what is left, like the slot bars ("less is worse"), with
-- that number on it, "76%", in the wear & tear's colour (Holger, 3 Dec 2026: "24%" on a bar three quarters full
-- didn't add up; 4 Dec 2026: "76% left" before, the "left" dropped). Its label is "Condition" (Holger, 4 Dec 2026:
-- "Wear & tear" until then, which read backwards with 100% good)
local function EquipmentGroup(guid)
    local row = PR.Row(guid, "equipment")
    if not row then return One("Equipment", "Equipped items", Status(guid, "equipment")) end
    if not row.known then return One("Equipment", "Equipped items", NOT_GIVEN) end
    local rows = L()
    local total = PR.TotalWear(guid, row)
    if total then
        local left, text = Left(total)
        pool.KeyTip(Bar(rows, "Condition", text, left, 100, PR.WearColor(total, RedLimit())), WEAR_TIP)
    else
        Add(rows, "Condition", "Unknown")
    end
    DollRow(rows, guid, row)
    return Grp("Equipment", rows)
end

-- The group's members as side tabs (Holger, 3 Dec 2026), in group order, from the cache; none for a player alone
local UNIT_ORDER = { player = 0 }
for i = 1, 4 do UNIT_ORDER["party" .. i] = i end
for i = 1, 40 do UNIT_ORDER["raid" .. i] = i end
local tabs, tabPool = {}, {}
local function ByUnit(a, b)
    if a.order ~= b.order then return a.order < b.order end
    return a.guid < b.guid
end
local function Tabs(open)
    local n = 0
    for guid in pairs(PR.players) do
        local unit = PR.Get(guid, "game.unit")
        if unit then
            n = n + 1
            local t = tabPool[n] or {}
            tabPool[n] = t
            t.guid, t.order, t.open = guid, UNIT_ORDER[unit] or 99, guid == open
            t.class = PR.Get(guid, "game.classFile")
            t.name = PR.Get(guid, "game.displayName") or PR.Get(guid, "game.name")
            tabs[n] = t
        end
    end
    for i = #tabs, n + 1, -1 do tabs[i] = nil end
    if n < 2 then for i = n, 1, -1 do tabs[i] = nil end end
    table.sort(tabs, ByUnit)
    return tabs
end

-- Everything the details panel shows for one player, or nil if they are not in the group any more
local model = { groups = {} }
function PR.DetailsPanelModel(guid)
    if not (PR.players[guid] and PR.Get(guid, "game.unit")) then return nil end
    Reuse()
    local g = model.groups
    model.name = PR.Get(guid, "game.displayName") or PR.Get(guid, "game.name")
    model.class = PR.Get(guid, "game.classFile")
    model.unit = PR.Get(guid, "game.unit")
    -- the character in 3D between the slots while the game draws it, redrawn when their equipment changes
    model.figureUnit = PR.Get(guid, "game.visible") and model.unit or nil
    local gear = PR.CacheEntry(guid, "equipment")
    model.figureGear = gear and gear.fp
    local state = PR.GameState(guid)
    model.sub1 = LevelClass(state.level, state.class, model.class)
    model.sub2 = state.zone or "Location unknown"
    g[1], g[2], g[3], g[4], g[5], g[6] = AddOnsGroup(guid), TalentsGroup(guid), BagsGroup(guid), ConsumablesGroup(guid),
                                         EquipmentGroup(guid), nil
    model.tabs = Tabs(guid)
    return model
end

local f = PR.NewTreePanel({ frameName = "AllSetDetailsPanel", portrait = true, plates = true, fit = true,
                            posKey = "detailsPos", collapsedKey = "detailsCollapsed", keyW = KEY_W, valueW = VALUE_W,
                            dollW = DOLL_W, crestSize = CREST, figureW = FIGURE_W,
                            model = function(guid) return PR.DetailsPanelModel(guid) end,
                            tooltip = function(tip, guid) PR.DetailsTooltip(tip, guid) end,
                            tipStamp = function(tip, guid) return PR.DetailsTipStamp(tip, guid) end,
                            -- a Bags row opens that player's bags of its type (BagWindow.lua, Holger, 4 Dec 2026)
                            click = function(tip, guid)
                                if type(tip) == "table" and tip.item == "bagList" and PR.ToggleBagWindow then
                                    PR.ToggleBagWindow(guid, tip.bagKind or "")
                                elseif tip == TALENTS_TIP and PR.ToggleTalentWindow then
                                    PR.ToggleTalentWindow()      -- the Talent trees row (TalentWindow.lua)
                                end
                            end,
                            selected = function(tip)
                                if tip == TALENTS_TIP then return PR.TalentWindowShows ~= nil and PR.TalentWindowShows() end
                                return type(tip) == "table" and tip.item == "bagList" and PR.BagWindowShows ~= nil
                                    and PR.BagWindowShows(tip.bagKind or "")
                            end,
                            refresh = function() PR.RefreshDetailsPanel() end })
PR.detailsPanel = f

function PR.RefreshDetailsPanel()
    f.Refresh()
    if PR.RefreshBagWindow then PR.RefreshBagWindow() end
    if PR.RefreshTalentWindow then PR.RefreshTalentWindow() end
end
function PR.HideDetailsPanel()
    f:Hide()
    if PR.bagWindow then PR.bagWindow:Hide() end
    if PR.talentWindow then PR.talentWindow:Hide() end
end

-- Opens where it was last dragged to; until then next to what was clicked: right of a badge, below and left of the
-- minimap button
function PR.ShowDetailsPanel(guid, anchor, below)
    f:ShowFor(guid, anchor and function(panel)
        if below then panel:SetPoint("TOPRIGHT", anchor, "BOTTOMLEFT", 0, 0)
        else panel:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 8, 0) end
    end)
end

-- The minimap button: your own details panel, in a group or not
function PR.ShowOwnDetailsPanel(anchor, below)
    local me = PR.ReadOwnPanelRows()
    if me then PR.ShowDetailsPanel(me, anchor, below) end
end

-- Shift pressed or let go while the whole character's wear & tear tooltip shows: filled again at once, not only on the
-- panel's next redraw
local shiftWatch = CreateFrame("Frame")
shiftWatch:RegisterEvent("MODIFIER_STATE_CHANGED")
shiftWatch:SetScript("OnEvent", function()
    local owner = GameTooltip and GameTooltip:IsShown() and GameTooltip:GetOwner()
    local panel = owner and owner.tip == WEAR_TIP and owner.allsetPanel
    if panel and panel.TipEnter and owner:IsShown() then panel.TipEnter(owner) end
end)
