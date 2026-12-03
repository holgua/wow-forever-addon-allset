-- AllSet: the details panel, what a player needs to know about one player, without the debug panel's sources, ages,
-- versions and network. For now the minimap button opens it for yourself, left of your debug panel. The header is
-- the game's character window's (Holger, 3 Dec 2026): the round portrait over the top left corner, the name in gold,
-- "Level 22 Paladin" (the class in its class colour) and the location in grey below it. Categories:
--   Talents    Unspent talent points: "None" in green or "2 unspent" in red
--   Bags       Bags: a bar "8 / 54 free" (free slots of the backpack and every normal bag together), one per type of
--              special bag ("Reagent Bag: 4 / 6 free"), filled by used slots: green, yellow, red.
--   Consumables  Buff food, Plain food, Drinks, Health potions and Mana potions each a bar "3 left" (Drinks and Mana
--              potions only with mana), filled by what is left: green, yellow, red.
--   Equipment  Durability first: one block per equipped item with durability, in slot order, red below the durability
--              rule's minimum (30%), yellow below 50%, green; hover a block for the item, the label for the worn ones.
--              Then the paper doll: every slot where the game's character window has it, the item's icon and age
-- Reads only the cache, formats only: no rule results. Where a row says whether something needs attention, a bar's
-- colour or a coloured text says so (Holger, 3 Dec 2026: no icons, the colours say it). The same window as the debug
-- panel (TreePanel.lua): collapsible categories, columns, dragged anywhere and opened there from then on.
local _, ns = ...
local PR = ns.PR

local KEY_W, VALUE_W = 120, 312                    -- a column 482 wide, like the debug panel's
-- When a row isn't here: why, the same words as the debug panel
local ROW_STATUS = { pending = "Checking...", older = "Unknown, older AllSet", newer = "Unknown, newer AllSet",
                     none = "Unknown" }        -- no fingerprint heard: no AllSet, or no check yet
local NOT_GIVEN = "Unknown, the game didn't say"

local pool = PR.ModelPool()
local L, Add, Bar, Look, Grp, One, Reuse = pool.L, pool.Add, pool.Bar, pool.Look, pool.Grp, pool.One, pool.Reuse
local Segments, Seg, KeyTip = pool.Segments, pool.Seg, pool.KeyTip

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
local GREEN_TEXT, RED_TEXT = { 0.25, 0.9, 0.25 }, { 1, 0.3, 0.3 }                            -- coloured text

-- Unspent talent points as coloured text: "None" in green, "2 unspent" in red: one point is already too many
local unspentText = {}
local function TalentsGroup(guid)
    local rows = L()
    local key = "Unspent talent points"
    if PR.RowStatus(guid, "unspentTalentPoints") ~= "here" then
        Add(rows, key, Status(guid, "unspentTalentPoints"))
    else
        local n = PR.Row(guid, "unspentTalentPoints")
        if not n then Add(rows, key, NOT_GIVEN)
        elseif n == 0 then Look(Add(rows, key, "None"), nil, GREEN_TEXT)
        else
            unspentText[n] = unspentText[n] or (n .. " unspent")       -- made once, not on every redraw
            Look(Add(rows, key, unspentText[n]), nil, RED_TEXT)
        end
    end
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
local function Fullness(rows, key, free, total)
    local used = math.max(0, total - free)
    local color = PR.FullnessColor(used, total)
    Bar(rows, key, Text("free", "%d / %d free", free, total), used, total, color)    -- filled by what is used
end

-- Buff food, plain food and drinks (plain food like buff food, Holger, 3 Dec 2026): filled by what is left up to
-- SUPPLY_FULL (full at 20 or more), "3 left"; red below 5, yellow below 10, green from 10.
local SUPPLY_FULL = 20
function PR.SupplyColor(n)
    if n < 5 then return RED end
    if n < 10 then return YELLOW end
    return GREEN
end
local function Supply(rows, key, n)
    local color = PR.SupplyColor(n)
    Bar(rows, key, Text("left", "%d left", n), math.min(n, SUPPLY_FULL), SUPPLY_FULL, color)
end

-- Health and mana potions (Holger, 3 Dec 2026): filled by what is left up to POTIONS_FULL (full at 5 or more), "2 left";
-- red at none, yellow at 1 or 2, green from 3. Fewer than food: a potion is drunk at most once every 2 minutes.
local POTIONS_FULL = 5
function PR.PotionColor(n)
    if n < 1 then return RED end
    if n < 3 then return YELLOW end
    return GREEN
end
local function Potions(rows, key, n)
    Bar(rows, key, Text("left", "%d left", n), math.min(n, POTIONS_FULL), POTIONS_FULL, PR.PotionColor(n))
end

-- Bags first, then each type of special bag in bag order
local function BagsGroup(guid)
    local rows = L()
    local space = PR.Row(guid, "space")
    if not space then Add(rows, "Bags", Status(guid, "space"))
    elseif not space.known then Add(rows, "Bags", NOT_GIVEN)
    else
        Fullness(rows, "Bags", space.free, space.total)
        for _, t in ipairs(space.types) do Fullness(rows, t.name, t.free, t.total) end
    end
    return Grp("Bags", rows)
end

-- Consumables, the game's word for them (Holger, 3 Dec 2026): Buff food, Plain food, Drinks, Health potions and Mana
-- potions, all from the food row. No Drinks and no Mana potions without mana.
local function ConsumablesGroup(guid)
    local rows = L()
    local food = PR.Row(guid, "food")
    if not food or not food.known then
        local why = food and NOT_GIVEN or Status(guid, "food")
        Add(rows, "Buff food", why)
        Add(rows, "Plain food", why)
        Add(rows, "Drinks", why)
        Add(rows, "Health potions", why)
        Add(rows, "Mana potions", why)
    else
        Supply(rows, "Buff food", food.buff)
        Supply(rows, "Plain food", food.food)
        if food.drinks then Supply(rows, "Drinks", food.drinks) end         -- no Drinks without mana
        if not food.potions then                                            -- an AllSet from before potions
            Add(rows, "Health potions", ROW_STATUS.older)
            if food.drinks then Add(rows, "Mana potions", ROW_STATUS.older) end
        else
            Potions(rows, "Health potions", food.healthPotions)
            if food.manaPotions then Potions(rows, "Mana potions", food.manaPotions) end
        end
    end
    return Grp("Consumables", rows)
end

-- The lowest level any item for these slots requires on WoW Forever, from the item lists of the WoW Forever wiki
-- (wowforever.wiki.fextralife.com: Necklaces 13 to 60, Rings 15 to 60, Trinkets 18 to 60, Cloaks 3 to 60; 3 Dec 2026).
-- An empty slot below that level says when it can first be filled. The other slots have items from level 1, or no
-- known minimum: "Not equipped".
local FIRST_LEVEL = { [2] = 13, [11] = 15, [12] = 15, [13] = 18, [14] = 18, [15] = 3 }
PR.SLOT_FIRST_LEVEL = FIRST_LEVEL
local availableText = {}        -- [slot] = "Available from level 15": made once
local function Empty(slot, level)
    local first = FIRST_LEVEL[slot]
    if not (first and level and level < first) then return "Not equipped" end
    availableText[slot] = availableText[slot] or ("Available from level %d"):format(first)
    return availableText[slot]
end

-- Durability (Holger, 3 Dec 2026): one solid block per equipped item that has durability, in slot order, coloured by
-- its share: red below the durability rule's minimum (30% unless the leader set another), yellow below 50%, green.
-- The exact numbers are in the tooltips. A block whose durability the game didn't give is grey.
local WORN = 50
local GREY = { 0.5, 0.5, 0.5 }
local function DurabilityMin()
    local s = PR.RuleSettings and PR.RuleSettings("durability")
    return s and s.min or 30
end
function PR.DurabilityColor(cur, max, min)
    if cur * 100 < (min or DurabilityMin()) * max then return RED end
    if cur * 100 < WORN * max then return YELLOW end
    return GREEN
end
local DURABILITY_TIP = "durability"           -- the label's tooltip: a summary of every block
local function DurabilityRow(rows, row)
    local e = KeyTip(Segments(rows, "Durability"), DURABILITY_TIP)
    local min = DurabilityMin()
    for _, slot in ipairs(PR.EQUIPMENT_SLOTS) do
        local s = row.slots[slot]
        local d = s and s.durability
        if d then
            Seg(e, 1, 1, PR.DurabilityColor(d[1], d[2], min), s)
        elseif d == false then
            Seg(e, 1, 1, GREY, s)
        end
    end
    if #e[8] == 0 then e[2] = "No item with durability" end
end

local Age
-- The game's item quality colours, Poor to Heirloom (ITEM_QUALITY_COLORS)
local QUALITY = { [0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000", "e6cc80", "00ccff" }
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
Age = function(guid, s)
    local reqs, level = PR.Get(guid, "game.itemRequiredLevels"), PR.GameState(guid).level
    local req = s.itemID and reqs and reqs[s.itemID]
    if req == 0 then return false end
    if not (req and level) then return nil end
    return math.max(0, level - req)
end

-- Wear & tear (Holger, 3 Dec 2026): one share, 0 to 100%, for how much an item wants repairing or replacing; the worse
-- of what its durability has lost (100% minus durability) and its age, scaled so that the limits fall together: age 5
-- is 50% (durability 50%, where yellow starts), age 10 is where red starts (100% minus the durability rule's minimum,
-- 70% unless the leader set another), age 20 is 100%. Green up to 50%, yellow up to the red limit, red above.
local WEAR_YELLOW = 50
local function RedLimit() return math.max(WEAR_YELLOW, 100 - DurabilityMin()) end
function PR.AgeWear(age, red)
    red = red or RedLimit()
    if age <= 5 then return age * WEAR_YELLOW / 5 end
    if age <= 10 then return WEAR_YELLOW + (age - 5) * (red - WEAR_YELLOW) / 5 end
    return math.min(100, red + (age - 10) * (100 - red) / 10)
end
local function DurabilityWear(d) return d[2] > 0 and 100 - d[1] * 100 / d[2] or nil end
-- An item's wear & tear, its share from age and its share from durability (nil where it has none or it's unknown)
function PR.WearAndTear(age, d)
    local a = age and PR.AgeWear(age) or nil
    local w = d and DurabilityWear(d) or nil
    if a and w then return math.max(a, w), a, w end
    return a or w, a, w
end
function PR.WearColor(w, red)
    if w <= WEAR_YELLOW then return GREEN end
    if w <= (red or RedLimit()) then return YELLOW end
    return RED
end
-- A share as a whole number, rounded up, so that a share over a limit never reads as the limit itself
local function Whole(w) return math.ceil(w - 1e-9) end

-- The scale at the bottom of an item's tooltip: a strip of wear & tear from 0 to 100% in its colours, age read on top
-- (0, 5, 10, 20 levels), durability below (100%, 50%, the rule's minimum, 0%), a white mark for the item on each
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
    f.top[1]:SetText("0"); f.top[2]:SetText("5"); f.top[3]:SetText("10"); f.top[4]:SetText("20 levels")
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
local function X(w) return SCALE_LABEL_W + w * STRIP_W / 100 end
local STRIP_TOP = -20
local function ShowScale(a, w)
    local f = ScaleFrame()
    local red, min = RedLimit(), DurabilityMin()
    local at = { 0, WEAR_YELLOW, red, 100 }
    for i = 1, 3 do
        local b = f.bands[i]
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", f, "TOPLEFT", X(at[i]), STRIP_TOP)
        b:SetWidth(X(at[i + 1]) - X(at[i]))
    end
    f.bottom[3]:SetText(min .. "%")
    local POINT = { "LEFT", "", "", "RIGHT" }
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
PR.WEAR_TEXT = "Wear & tear is the worse of two things: durability lost, and age (levels the item is behind its wearer)."

-- The tooltips (only while the mouse is on them, so they may make strings). An item (a slot or a Durability block):
-- the slot in grey, the item in its quality colour, the item level, Wear & tear in its colour, Durability (red or
-- yellow when worn), Age in the colour of its share, what wear & tear is, then the scale. The label: the worn
-- items, weakest first, "Main Hand: Gut Ripper  18%", then the rest in one line, "8 more items, 92 to 100%".
local byShare = {}
local function Weaker(a, b)
    local x, y = a.durability, b.durability
    if x[1] * y[2] ~= y[1] * x[2] then return x[1] * y[2] < y[1] * x[2] end
    return a.slot < b.slot
end
function PR.DetailsTooltip(tip, guid)
    local T = GameTooltip
    if type(tip) == "table" then
        local s, d = tip, tip.durability
        T:SetText(s.name, 0.6, 0.6, 0.6)
        T:AddLine(ItemName(guid, s), 1, 1, 1)
        T:AddLine(s.itemLevel and ("Item level " .. s.itemLevel) or "Item level unknown", 1, 1, 1)
        local age = Age(guid, s)
        local wear, a, w = PR.WearAndTear(age, d)
        if wear then
            local c = PR.WearColor(wear)
            T:AddDoubleLine("Wear & tear", Whole(wear) .. "%", 1, 1, 1, c[1], c[2], c[3])
        else
            T:AddDoubleLine("Wear & tear", "Unknown", 1, 1, 1, 0.6, 0.6, 0.6)
        end
        if d then
            local c = PR.DurabilityColor(d[1], d[2])
            local r, g, b = 1, 1, 1
            if c ~= GREEN then r, g, b = c[1], c[2], c[3] end
            T:AddDoubleLine("Durability", ("%d / %d (%d%%)"):format(d[1], d[2], Pct(d)), 1, 1, 1, r, g, b)
        else
            T:AddDoubleLine("Durability", d == false and "Unknown" or "None", 1, 1, 1, 0.6, 0.6, 0.6)
        end
        if age then
            local c = PR.WearColor(a)
            T:AddDoubleLine("Age", ("%d %s"):format(age, age == 1 and "level" or "levels"), 1, 1, 1, c[1], c[2], c[3])
        else
            T:AddDoubleLine("Age", age == false and "None" or "Unknown", 1, 1, 1, 0.6, 0.6, 0.6)
        end
        T:AddLine(PR.WEAR_TEXT, 1, 0.82, 0, true)
        ShowScale(a, w)
        return
    end
    if type(tip) == "number" then          -- an empty slot
        T:SetText(PR.SlotName(tip), 0.6, 0.6, 0.6)
        T:AddLine(Empty(tip, PR.GameState(guid).level), 1, 1, 1)
        return
    end
    T:SetText("Durability", 1, 1, 1)
    local row = PR.Row(guid, "equipment")
    if not (row and row.known) then return end
    for i = #byShare, 1, -1 do byShare[i] = nil end
    local unknown = 0
    for _, s in pairs(row.slots) do
        if s.durability then byShare[#byShare + 1] = s elseif s.durability == false then unknown = unknown + 1 end
    end
    table.sort(byShare, Weaker)
    local rest, lo, hi = 0, nil, nil
    for _, s in ipairs(byShare) do
        local d = s.durability
        local c = PR.DurabilityColor(d[1], d[2])
        if c ~= GREEN then
            T:AddDoubleLine(s.name .. ": " .. ItemName(guid, s), Pct(d) .. "%", 1, 1, 1, c[1], c[2], c[3])
        else
            rest = rest + 1
            lo, hi = lo or Pct(d), Pct(d)
        end
    end
    if rest > 0 then
        local range = lo == hi and (lo .. "%") or (lo .. " to " .. hi .. "%")
        local what = rest == 1 and "item" or "items"
        if rest < #byShare then what = "more " .. what end
        T:AddLine(("%d %s, %s"):format(rest, what, range), GREEN[1], GREEN[2], GREEN[3])
    end
    if unknown > 0 then
        T:AddLine(("%d %s, durability unknown"):format(unknown, unknown == 1 and "item" or "items"), 0.6, 0.6, 0.6)
    end
end

-- The paper doll (Holger, 3 Dec 2026): every slot where the game's character window has it, around a figure. An
-- item: its icon in a plain grey frame, a bar along the bottom that fills with what is left of it (100% minus its wear &
-- tear), green, yellow or red by wear & tear; no bar while neither its durability nor its age is known. An empty slot:
-- the game's empty slot picture, dimmed; a slot no item fits yet at the player's level: a dashed grey frame and the
-- level it opens at.
local EMPTY_ICON = { "Head", "Neck", "Shoulder", "Shirt", "Chest", "Waist", "Legs", "Feet", "Wrists", "Hands",
                     "Finger", "Finger", "Trinket", "Trinket", "Chest", "MainHand", "SecondaryHand", "Ranged", "Tabard" }
for i, n in ipairs(EMPTY_ICON) do EMPTY_ICON[i] = "Interface\\PaperDoll\\UI-PaperDoll-Slot-" .. n end
local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local ITEM_BORDER, LATER, EMPTY_BORDER = { 0.30, 0.30, 0.33 }, { 0.45, 0.45, 0.45 }, { 0.22, 0.22, 0.25 }
local numberText = {}
local function Number(n) numberText[n] = numberText[n] or tostring(n); return numberText[n] end
local function DollRow(rows, guid, row)
    local e = pool.Doll(rows)
    local icons, level = PR.Get(guid, "game.itemIcons"), PR.GameState(guid).level
    local red = RedLimit()
    for _, slot in ipairs(PR.EQUIPMENT_SLOTS) do
        local s = row.slots[slot]
        if s then
            local wear = PR.WearAndTear(Age(guid, s), s.durability)
            local icon = s.itemID and icons and icons[s.itemID] or UNKNOWN_ICON
            pool.Cell(e, slot, icon, ITEM_BORDER, nil, nil, false, false, s,
                      wear and (100 - wear) / 100, wear and PR.WearColor(wear, red))
        else
            local first = FIRST_LEVEL[slot]
            local later = first and level and level < first
            pool.Cell(e, slot, EMPTY_ICON[slot], later and LATER or EMPTY_BORDER, later and Number(first) or nil,
                      later and LATER or nil, later, true, slot)
        end
    end
end

-- Durability first, then the paper doll
local function EquipmentGroup(guid)
    local row = PR.Row(guid, "equipment")
    if not row then return One("Equipment", "Equipped items", Status(guid, "equipment")) end
    if not row.known then return One("Equipment", "Equipped items", NOT_GIVEN) end
    local rows = L()
    DurabilityRow(rows, row)
    DollRow(rows, guid, row)
    return Grp("Equipment", rows)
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
    local state = PR.GameState(guid)
    model.sub1 = LevelClass(state.level, state.class, model.class)
    model.sub2 = state.zone or "Location unknown"
    g[1], g[2], g[3], g[4], g[5] = TalentsGroup(guid), BagsGroup(guid), ConsumablesGroup(guid), EquipmentGroup(guid), nil
    return model
end

local f = PR.NewTreePanel({ frameName = "AllSetDetailsPanel", portrait = true, plates = true,
                            posKey = "detailsPos", collapsedKey = "detailsCollapsed", keyW = KEY_W, valueW = VALUE_W,
                            model = function(guid) return PR.DetailsPanelModel(guid) end,
                            tooltip = function(tip, guid) PR.DetailsTooltip(tip, guid) end,
                            refresh = function() PR.RefreshDetailsPanel() end })
PR.detailsPanel = f

function PR.RefreshDetailsPanel() f.Refresh() end
function PR.HideDetailsPanel() f:Hide() end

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
