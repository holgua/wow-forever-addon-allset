-- AllSet: the details panel, what a player needs to know about one player, without the debug panel's sources, ages,
-- versions and network. For now the minimap button opens it for yourself, left of your debug panel. Categories:
--   Player     Name, Class, Level, Location
--   Talents    Unspent talent points: "None" in green or "2 unspent" in red
--   Bags       Bags: a bar "8 / 54 free" (free slots of the backpack and every normal bag together), one per type of
--              special bag ("Reagent Bag: 4 / 6 free"); Buff food, Plain food and Drinks each a bar "3 left" (Drinks
--              only with mana). A bar fills with what is left: green, yellow, red.
--   Equipment  every equipment slot 1 to 19 in order: "Sterling Silver Shoulders (Level 27, Durability 100%)", or
--              "Not equipped", or "Available from level 15" for an empty slot no item fits yet at the player's level
-- Reads only the cache, formats only: no rule results. Where a row says whether something needs attention, a bar's
-- colour, a coloured text and an icon say so (Holger's call, 3 Dec 2026). The same window as the debug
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

local function Status(guid, item) return ROW_STATUS[PR.RowStatus(guid, item)] or "None" end

local function PlayerGroup(guid)
    local g = PR.GameState(guid)
    local rows = L()
    Add(rows, "Name", PR.Get(guid, "game.displayName") or "Unknown")
    Add(rows, "Class", g.class or "Unknown")
    Add(rows, "Level", g.level and tostring(g.level) or "Unknown")
    Add(rows, "Location", g.zone or "Unknown")
    return Grp("Player", rows)
end

-- The status icon column (Holger, 3 Dec 2026): on every row that says whether something needs attention, the game's
-- ready check icons, each with one meaning; a yellow row has none. Rows that say nothing of the kind (Player, Equipment)
-- leave the column empty.
local ICON = { good = "Interface\\RaidFrame\\ReadyCheck-Ready",               -- all good
               bad = "Interface\\RaidFrame\\ReadyCheck-NotReady",              -- fix it before the run
               unknown = "Interface\\RaidFrame\\ReadyCheck-Waiting" }          -- unknown, or not here yet
PR.DETAILS_ICON = ICON
-- The bars' colours: the tint of the game's health bar fill, whose gradient runs from about half as bright on the left
-- to this on the right (its green measured at the right end in a WoW Forever screenshot, 3 Dec 2026)
local GREEN, YELLOW, RED = { 0.50, 0.74, 0.29 }, { 0.90, 0.72, 0.20 }, { 0.80, 0.22, 0.18 }
local GREEN_TEXT, RED_TEXT = { 0.25, 0.9, 0.25 }, { 1, 0.3, 0.3 }                            -- coloured text
-- A yellow bar carries no icon (Holger, 3 Dec 2026): only all good and fix it before the run
local ICON_OF = { [GREEN] = ICON.good, [RED] = ICON.bad }

-- Unspent talent points as coloured text: "None" in green, "2 unspent" in red: one point is already too many
local unspentText = {}
local function TalentsGroup(guid)
    local rows = L()
    local key = "Unspent talent points"
    if PR.RowStatus(guid, "unspentTalentPoints") ~= "here" then
        Look(Add(rows, key, Status(guid, "unspentTalentPoints")), ICON.unknown)
    else
        local n = PR.Row(guid, "unspentTalentPoints")
        if not n then Look(Add(rows, key, NOT_GIVEN), ICON.unknown)
        elseif n == 0 then Look(Add(rows, key, "None"), ICON.good, GREEN_TEXT)
        else
            unspentText[n] = unspentText[n] or (n .. " unspent")       -- made once, not on every redraw
            Look(Add(rows, key, unspentText[n]), ICON.bad, RED_TEXT)
        end
    end
    return Grp("Talents", rows)
end

-- Every bar fills with what the player still has, like a health bar: full and green is good, short and red is running
-- out (Holger, 3 Dec 2026). Bags: filled by free slots, "8 / 54 free"; green up to 60% full, yellow below 80%, red
-- from 80%.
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
    Look(Bar(rows, key, Text("free", "%d / %d free", free, total), free, total, color), ICON_OF[color])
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
    Look(Bar(rows, key, Text("left", "%d left", n), math.min(n, SUPPLY_FULL), SUPPLY_FULL, color), ICON_OF[color])
end

-- Bags first, then each type of special bag in bag order; then Buff food, Plain food and Drinks (the food row)
local function BagsGroup(guid)
    local rows = L()
    local space = PR.Row(guid, "space")
    if not space then Look(Add(rows, "Bags", Status(guid, "space")), ICON.unknown)
    elseif not space.known then Look(Add(rows, "Bags", NOT_GIVEN), ICON.unknown)
    else
        Fullness(rows, "Bags", space.free, space.total)
        for _, t in ipairs(space.types) do Fullness(rows, t.name, t.free, t.total) end
    end
    local food = PR.Row(guid, "food")
    if not food or not food.known then
        local why = food and NOT_GIVEN or Status(guid, "food")
        Look(Add(rows, "Buff food", why), ICON.unknown)
        Look(Add(rows, "Plain food", why), ICON.unknown)
        Look(Add(rows, "Drinks", why), ICON.unknown)
    else
        Supply(rows, "Buff food", food.buff)
        Supply(rows, "Plain food", food.food)
        if food.drinks then Supply(rows, "Drinks", food.drinks) end         -- no Drinks without mana
    end
    return Grp("Bags", rows)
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

-- Every equipment slot in order, the same keys for every player
local function EquipmentGroup(guid)
    local row = PR.Row(guid, "equipment")
    if not row then return One("Equipment", "Equipped items", Status(guid, "equipment")) end
    if not row.known then return One("Equipment", "Equipped items", NOT_GIVEN) end
    local names = PR.Get(guid, "game.itemNames")
    local level = PR.GameState(guid).level
    local rows = L()
    for _, slot in ipairs(PR.EQUIPMENT_SLOTS) do
        local s, value = row.slots[slot]
        if not s then value = Empty(slot, level)
        else
            s.detailsText = s.detailsText or {}      -- kept on the row: no new string on every redraw
            local name = s.itemID and names and names[s.itemID]
            value = s.detailsText[name or false]
            if not value then
                local item = name or (s.itemID and ("Item ID " .. s.itemID)) or "Unknown item"
                local ilvl = s.itemLevel and ("Level " .. s.itemLevel) or "Level unknown"
                local d = s.durability
                if d then
                    value = ("%s (%s, Durability %d%%)"):format(item, ilvl, PR.Percent(d[1], d[2]))
                elseif d == false then
                    value = ("%s (%s, Durability unknown)"):format(item, ilvl)
                else
                    value = ("%s (%s)"):format(item, ilvl)
                end
                s.detailsText[name or false] = value
            end
        end
        Add(rows, PR.SlotName(slot), value)
    end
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
    g[1], g[2], g[3], g[4] = PlayerGroup(guid), TalentsGroup(guid), BagsGroup(guid), EquipmentGroup(guid)
    return model
end

local f = PR.NewTreePanel({ frameName = "AllSetDetailsPanel", headline = " (AllSet Details Panel)",
                            posKey = "detailsPos", collapsedKey = "detailsCollapsed", keyW = KEY_W, valueW = VALUE_W, iconW = 18,
                            model = function(guid) return PR.DetailsPanelModel(guid) end,
                            refresh = function() PR.RefreshDetailsPanel() end })
PR.detailsPanel = f

function PR.RefreshDetailsPanel() f.Refresh() end
function PR.HideDetailsPanel() f:Hide() end

-- Until it is dragged somewhere, it sits left of the debug panel and moves with it; dragging the debug panel leaves
-- it where it is
local function Pin()
    if f.Saved() or not f:IsShown() then return end
    local left, top = f:GetLeft(), f:GetTop()
    if not (left and top) then return end
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
end
PR.debugPanel.onDragStart = Pin

-- The minimap button: your details panel on the left, your debug panel on the right
function PR.ShowOwnPanels(anchor, below)
    local me = PR.ReadOwnPanelRows()
    if not me then return end
    PR.ShowDebugPanel(me, anchor, below)
    f:ShowFor(me, function(panel) panel:SetPoint("TOPRIGHT", PR.debugPanel, "TOPLEFT", -8, 0) end)
end
