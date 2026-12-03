-- AllSet: the details panel, what a player needs to know about one player, without the debug panel's sources, ages,
-- versions and network. For now the minimap button opens it for yourself, left of your debug panel. Categories:
--   Player     Name, Class, Level, Location
--   Talents    Unspent talent points
--   Bags       Bags "32 of 54 free" (the backpack and every normal bag together), one row per type of special bag
--              ("Reagent Bag: 4 of 6 free"), Food "51x Buff, 10x Plain", Drinks "0x Mana" (only with mana)
--   Equipment  every equipment slot 1 to 19 in order: "Sterling Silver Shoulders (Level 27, Durability 100%)", or
--              "Not equipped"
-- Reads only the cache, formats only: no rule results, no colours for pass or fail. The same window as the debug
-- panel (TreePanel.lua): collapsible categories, columns, dragged anywhere and opened there from then on.
local _, ns = ...
local PR = ns.PR

local KEY_W, VALUE_W = 120, 312                    -- a column 482 wide, like the debug panel's
-- When a row isn't here: why, the same words as the debug panel
local ROW_STATUS = { pending = "Checking...", older = "Unknown, older AllSet", newer = "Unknown, newer AllSet",
                     none = "None" }
local NOT_GIVEN = "Unknown, the game didn't say"

local pool = PR.ModelPool()
local L, Add, Grp, One, Reuse = pool.L, pool.Add, pool.Grp, pool.One, pool.Reuse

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

local function TalentsGroup(guid)
    local value
    if PR.RowStatus(guid, "unspentTalentPoints") ~= "here" then value = Status(guid, "unspentTalentPoints")
    else
        local n = PR.Row(guid, "unspentTalentPoints")
        value = n and tostring(n) or NOT_GIVEN
    end
    return One("Talents", "Unspent talent points", value)
end

-- "32 of 54 free": the slots added up, no share
local freeText = {}         -- ["free/total"] = text: made once, not on every redraw
local function Free(free, total)
    local k = free * 65536 + total
    local t = freeText[k]
    if not t then t = ("%d of %d free"):format(free, total); freeText[k] = t end
    return t
end

-- Bags first, then each type of special bag in bag order, then Food and Drinks (the food row)
local function BagsGroup(guid)
    local rows = L()
    local space = PR.Row(guid, "space")
    if not space then Add(rows, "Bags", Status(guid, "space"))
    elseif not space.known then Add(rows, "Bags", NOT_GIVEN)
    else
        Add(rows, "Bags", Free(space.free, space.total))
        for _, t in ipairs(space.types) do Add(rows, t.name, Free(t.free, t.total)) end
    end
    local food = PR.Row(guid, "food")
    if not food or not food.known then
        local why = food and NOT_GIVEN or Status(guid, "food")
        Add(rows, "Food", why)
        Add(rows, "Drinks", why)
    else
        food.foodText = food.foodText or ("%dx Buff, %dx Plain"):format(food.buff, food.food)   -- kept on the row
        Add(rows, "Food", food.foodText)
        if food.drinks then
            food.drinksText = food.drinksText or ("%dx Mana"):format(food.drinks)
            Add(rows, "Drinks", food.drinksText)
        end
    end
    return Grp("Bags", rows)
end

-- Every equipment slot in order, the same keys for every player
local function EquipmentGroup(guid)
    local row = PR.Row(guid, "equipment")
    if not row then return One("Equipment", "Equipped items", Status(guid, "equipment")) end
    if not row.known then return One("Equipment", "Equipped items", NOT_GIVEN) end
    local names = PR.Get(guid, "game.itemNames")
    local rows = L()
    for _, slot in ipairs(PR.EQUIPMENT_SLOTS) do
        local s, value = row.slots[slot], "Not equipped"
        if s then
            s.detailsText = s.detailsText or {}      -- kept on the row: no new string on every redraw
            local name = s.itemID and names and names[s.itemID]
            value = s.detailsText[name or false]
            if not value then
                local item = name or (s.itemID and ("Item ID " .. s.itemID)) or "Unknown item"
                local level = s.itemLevel and ("Level " .. s.itemLevel) or "Level unknown"
                local d = s.durability
                if d then
                    value = ("%s (%s, Durability %d%%)"):format(item, level, PR.Percent(d[1], d[2]))
                elseif d == false then
                    value = ("%s (%s, Durability unknown)"):format(item, level)
                else
                    value = ("%s (%s)"):format(item, level)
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
                            posKey = "detailsPos", collapsedKey = "detailsCollapsed", keyW = KEY_W, valueW = VALUE_W,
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
