-- Layer: presentation
-- AllSet: the bag window (Holger, 4 Dec 2026). A click on a row in the details panel's Bags group opens it beside the
-- panel, right of its side tabs: that player's bags of that row's type, the normal bags for "Bags", the bags of one
-- special type for its row ("Reagent Bag"), each bag with its name in its quality colour, "2/16 free" and its slots
-- in order, 8 to a line: the item's icon framed in its quality colour, the stack count, the game's item tooltip on
-- hover. What is in the bags is the bagContents row (Items.lua), asked for only while this window shows it
-- (PR.AskOnDemand): "Checking..." until the first one is here, then the last one held while a newer one is on its
-- way; your own is read at once. It follows the details panel: another player's side tab shows their bags of the
-- same type, closing the panel closes it. A click on the same row, the close button or Esc closes it; the other row
-- switches. Reads only the cache; draws again only when what it shows
-- changed.
local _, ns = ...
local PR = ns.PR

local SLOT, GAP, COLS, PAD = 37, 3, 8, 14
local HEAD_H, TITLE_H, SECTION_H = 20, 30, 24
local WIDTH = 2 * PAD + COLS * SLOT + (COLS - 1) * GAP
local ROW_STATUS = PR.ROW_STATUS   -- why a row isn't here (Util.lua)
local NOT_GIVEN = PR.NOT_GIVEN
local BACKPACK_ICON = "Interface\\Buttons\\Button-Backpack-Up"
local BAG_ICON = "Interface\\Icons\\INV_Misc_Bag_08"
local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
-- An empty slot, drawn by AllSet itself: a dark square in a thin bronze edge (Holger's pick A, 8 Dec 2026). The game's
-- UI-Backpack-EmptySlot drew nothing on Forever (229's gallery card), so every empty slot was blank space.
local SLOT_EDGE, SLOT_FILL = { 0.23, 0.20, 0.15 }, { 0.04, 0.03, 0.03 }

---------------------------------------------------------------------------
-- What it shows, from the cache: { title, status (a text when there are no bags to show), bags = { { name, quality,
-- icon, free (text), total, slots = { [i] = { itemID, count, suffix, icon, quality } or { unknown = true } } } } }.
-- kind: "" for the normal bags, else the special bag's type ("1.11"). Reused: no tables made on a redraw.
---------------------------------------------------------------------------
local model = { bags = {} }
-- The party panel's kind (Holger, 20 Dec 2026, special bags A): the normal bags, then a section per special bag type,
-- under its gold heading ("Soul Bag"), in the order the player's bags come
PR.BAG_WINDOW_ALL = "*"
local kindsSeen = {}
local bagPool = {}
local freeText = {}
local function FreeText(free, total)
    local key = free * 1000 + total
    freeText[key] = freeText[key] or ("%d/%d free"):format(free, total)
    return freeText[key]
end
local titles = {}
function PR.BagWindowModel(guid, kind)
    local name = PR.Get(guid, "game.displayName") or PR.Get(guid, "game.name") or "Unknown"
    local all = kind == PR.BAG_WINDOW_ALL
    local what = (kind == "" or all) and "Bags" or PR.BagTypeName(kind)
    local tkey = name .. "\1" .. what
    titles[tkey] = titles[tkey] or (name .. ": " .. what)
    model.title = titles[tkey]
    model.status = nil
    for i = #model.bags, 1, -1 do model.bags[i] = nil end
    local status = PR.RowStatus(guid, "bagContents")
    -- the bags held, also while newer ones are on their way (Holger, 8 Dec 2026: an open window gave way to
    -- "Checking..." each time the player's bags changed); "Checking..." only while none was ever here
    local row = PR.Row(guid, "bagContents")
    if not row then
        -- an ask given up (no answer after every try) isn't "Checking..." any more
        if status == "pending" and PR.AskGaveUp(guid, "bagContents") then model.status = "Unknown, no answer" end
        model.status = model.status or ROW_STATUS[status] or "Unknown"
        return model
    end
    if not row.known then model.status = NOT_GIVEN; return model end
    local items = PR.Get(guid, "game.items")
    -- the kinds to list, in order: one, or (all) the normal bags first, then each special type as it first comes
    for k = #kindsSeen, 1, -1 do kindsSeen[k] = nil end
    kindsSeen[1] = all and "" or kind
    if all then
        for _, b in ipairs(row.bags) do
            local bk = b.kind or ""
            local seen = false
            for _, k in ipairs(kindsSeen) do if k == bk then seen = true end end
            if not seen then kindsSeen[#kindsSeen + 1] = bk end
        end
    end
    for ki, want in ipairs(kindsSeen) do
        local first = true
        for _, b in ipairs(row.bags) do
            if (b.kind or "") == want then
                local n = #model.bags + 1
                local m = bagPool[n] or {}
                bagPool[n] = m
                local id = b.itemID
                local it = id and id > 0 and items and items[id]
                m.name = it and it.name or b.label
                m.quality = it and it.quality or nil
                m.icon = (id == 0 and BACKPACK_ICON) or (it and it.icon) or BAG_ICON
                m.free, m.total, m.slots = FreeText(b.free, b.total), b.total, b.slots
                m.items = items
                -- a special type's first bag carries its section's heading (the party panel's window)
                m.section = (ki > 1 and first) and PR.BagTypeName(want) or nil
                first = false
                model.bags[n] = m
            end
        end
    end
    if #model.bags == 0 then model.status = "None" end
    return model
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local f = CreateFrame("Frame", "AllSetBagWindow", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
PR.bagWindow = f
f:SetSize(WIDTH, 120)
PR.Stacked(f, function(w) return w.host or PR.detailsPanel end)   -- with the window it was opened from
f:SetClampedToScreen(true)
f:EnableMouse(true)
f:Hide()
PR.WindowBackdrop(f, 0.07, 0.05, 0.03, 0.97)
tinsert(UISpecialFrames, "AllSetBagWindow")     -- Esc closes it
f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
f.title:SetPoint("TOP", f, "TOP", 0, -9)
f.title:SetWidth(WIDTH - 2 * PAD - 40)
f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
f.close:SetPoint("TOPRIGHT", f, "TOPRIGHT", 2, 2)
PR.Mouse(f.close, { click = function() f:Hide() end, does = "closes", light = "own",
                    name = function() return "Bag window's close button" end })
f.status = f:CreateFontString(nil, "OVERLAY", "GameFontDisable")
f.status:SetPoint("TOP", f, "TOP", 0, -TITLE_H - 14)
f.heads, f.slots, f.sections = {}, {}, {}

local function Head(i)
    local h = f.heads[i]
    if h then return h end
    h = {}
    h.icon = f:CreateTexture(nil, "ARTWORK")
    h.icon:SetSize(16, 16)
    h.name = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    h.name:SetPoint("LEFT", h.icon, "RIGHT", 5, 0)
    h.name:SetJustifyH("LEFT")
    h.free = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    h.free:SetJustifyH("RIGHT")
    f.heads[i] = h
    return h
end

-- The game's item tooltip for the item in a slot: with its random suffix when it has one
local function SlotFill(self)
    if self.suffix then GameTooltip:SetHyperlink(("item:%d:0:0:0:0:0:%d"):format(self.itemID, self.suffix))
    else GameTooltip:SetItemByID(self.itemID) end
end
local function SlotEnter(self)
    if not (self.itemID and GameTooltip) then return end
    PR.TooltipBeside(self, SlotFill)        -- left of the slot where the screen has no room right of it
end
local function SlotLeave() if GameTooltip then GameTooltip:Hide() end end
local function Slot(i)
    local s = f.slots[i]
    if s then return s end
    s = CreateFrame("Frame", nil, f)
    s:SetSize(SLOT, SLOT)
    s.bg = s:CreateTexture(nil, "BACKGROUND")
    s.bg:SetColorTexture(SLOT_EDGE[1], SLOT_EDGE[2], SLOT_EDGE[3], 1)
    s.bg:SetAllPoints()
    s.fill = s:CreateTexture(nil, "BACKGROUND", nil, 1)
    s.fill:SetColorTexture(SLOT_FILL[1], SLOT_FILL[2], SLOT_FILL[3], 1)
    s.fill:SetPoint("TOPLEFT", s, "TOPLEFT", 2, -2)
    s.fill:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -2, 2)
    s.icon = s:CreateTexture(nil, "ARTWORK")
    s.icon:SetAllPoints()
    s.quality = s:CreateTexture(nil, "OVERLAY")         -- the item's quality colour, as on the game's bag slots
    s.quality:SetTexture("Interface\\Common\\WhiteIconFrame")
    s.quality:SetAllPoints()
    s.count = s:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    s.count:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -3, 2)
    s.count:SetJustifyH("RIGHT")
    s:EnableMouse(true)
    PR.Mouse(s, { enter = SlotEnter, leave = SlotLeave, tip = function(self) return self.itemID and true or false end,
                  name = function(self) return ("Bag slot %d"):format(i) end })
    f.slots[i] = s
    return s
end

local countText = {}
local function Draw(m)
    f.title:SetText(m.title)
    local y = -TITLE_H
    local nSlot = 0
    f.status:SetShown(m.status ~= nil)
    if m.status then
        f.status:SetText(m.status)
        y = y - 44
    end
    local nSec = 0
    for i, b in ipairs(m.bags) do
        local h = Head(i)
        if b.section then
            -- a special bag type's section: its name in gold
            nSec = nSec + 1
            local s = f.sections[nSec]
            if not s then
                s = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                s:SetJustifyH("LEFT")
                f.sections[nSec] = s
            end
            s:ClearAllPoints()
            s:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, y - 10)
            s:SetText(b.section)
            s:Show()
            y = y - SECTION_H
        end
        y = y - 6
        h.icon:ClearAllPoints()
        h.icon:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, y - 2)
        h.icon:SetTexture(b.icon)
        h.name:SetText(b.name)
        local c = b.quality and PR.QUALITY_RGB[b.quality]
        if c then h.name:SetTextColor(c[1], c[2], c[3]) else h.name:SetTextColor(1, 1, 1) end
        h.free:ClearAllPoints()
        h.free:SetPoint("RIGHT", f, "TOPRIGHT", -PAD, y - 10)
        h.free:SetText(b.free)
        h.name:SetWidth(WIDTH - 2 * PAD - 21 - 80)
        h.icon:Show(); h.name:Show(); h.free:Show()
        y = y - HEAD_H
        for k = 1, b.total do
            nSlot = nSlot + 1
            local s = Slot(nSlot)
            local col, line = (k - 1) % COLS, math.floor((k - 1) / COLS)
            s:ClearAllPoints()
            s:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + col * (SLOT + GAP), y - line * (SLOT + GAP))
            local it = b.slots[k]
            s.itemID, s.suffix = it and it.itemID or false, it and it.suffix or false
            if it then
                local known = it.itemID and b.items and b.items[it.itemID]
                s.icon:SetTexture(known and known.icon or UNKNOWN_ICON)
                s.icon:Show()
                local q = known and known.quality
                local qc = q and q >= 1 and PR.QUALITY_RGB[q]
                if qc then s.quality:SetVertexColor(qc[1], qc[2], qc[3]); s.quality:Show() else s.quality:Hide() end
                local n = it.count or 1
                if n > 1 then
                    countText[n] = countText[n] or tostring(n)
                    s.count:SetText(countText[n]); s.count:Show()
                else s.count:SetText(""); s.count:Hide() end
            else
                s.icon:Hide(); s.quality:Hide(); s.count:SetText(""); s.count:Hide()
            end
            s:Show()
        end
        y = y - math.ceil(b.total / COLS) * (SLOT + GAP) + GAP
    end
    for i = nSec + 1, #f.sections do f.sections[i]:Hide() end
    for i = #m.bags + 1, #f.heads do local h = f.heads[i]; h.icon:Hide(); h.name:Hide(); h.free:Hide() end
    for i = nSlot + 1, #f.slots do f.slots[i]:Hide(); f.slots[i].itemID = false end
    f:SetHeight(-y + PAD + 2)
end

-- Beside the window it was opened from (the details panel or the party panel, 9 Dec 2026), right of its side tabs; left
-- of it when the screen has no room on the right and more on the left (as the talent window does), so it never lands
-- over the window and its tabs
local function Place()
    local panel = f.host or PR.detailsPanel
    f:ClearAllPoints()
    local left, _, width = panel:GetRect()
    local screen = UIParent:GetWidth()
    if left and width and screen then
        local right, before = screen - (left + width + (panel.tabsW or 0) + 4), left - 4
        if right < WIDTH and before > right then
            f:SetPoint("TOPRIGHT", panel, "TOPLEFT", -4, 0)
            return
        end
    end
    f:SetPoint("TOPLEFT", panel, "TOPRIGHT", (panel.tabsW or 0) + 4, 0)
end

-- What it shows changed: another player, another type, the row, or an item's name, quality or icon arriving
local function Stamp(guid, kind)
    local name = PR.Get(guid, "game.displayName")
    return guid, kind, PR.RowStatus(guid, "bagContents"), PR.RowFp(guid, "bagContents"), PR.UpdatedAt(guid, "game.items"), name
end

-- Drawn again with the window it was opened from, twice a second, only when what it shows changed; asks for the row
-- meanwhile. Opened from the details panel it follows the player the panel shows (its side tabs); from the party
-- panel it stays on the player whose column was clicked.
function PR.RefreshBagWindow()
    if not f:IsShown() then return end
    local panel = f.host or PR.detailsPanel
    local guid = panel and panel:IsShown() and (f.fixed or panel.guid)
    if guid and not PR.HasPlayer(guid) then guid = nil end
    if not guid then f:Hide(); return end
    if guid == PR.myGUID then PR.Call("RefreshSelf") end
    PR.AskOnDemand(guid, "bagContents")
    Place()
    local a, b, c, d, e, g = Stamp(guid, f.kind)
    if a == f.s1 and b == f.s2 and c == f.s3 and d == f.s4 and e == f.s5 and g == f.s6 then return end
    f.s1, f.s2, f.s3, f.s4, f.s5, f.s6 = a, b, c, d, e, g
    f.guid = guid
    Draw(PR.BagWindowModel(guid, f.kind))
end

-- A click on a Bags row: its bags, or closed when they already show. host: the window clicked (the details panel when
-- not given); guid: the player whose bags (the party panel's column; nil: the player the details panel shows)
function PR.ToggleBagWindow(kind, host, guid)
    host = host or PR.detailsPanel
    if f:IsShown() and f.kind == kind and f.host == host and f.fixed == guid then f:Hide(); return end
    if PR.talentWindow then PR.talentWindow:Hide() end      -- the two windows take turns beside the panel
    local before = f:IsShown() and f.host
    f.kind, f.host, f.fixed = kind, host, guid
    f.s1 = nil
    f:Show()
    PR.ToFront(f)
    PR.RefreshBagWindow()
    if before and before ~= host and before.Refresh and before:IsShown() then before.Refresh() end
    if host and host.Refresh then host.Refresh() end     -- the row's outline
end
-- Whether it shows bags of that type, opened from that window (the details panel when not given), of that player (any
-- when not given)
function PR.BagWindowShows(kind, host, guid)
    return f:IsShown() and f.kind == kind and f.host == (host or PR.detailsPanel) and (guid == nil or f.guid == guid)
end
f:SetScript("OnHide", function()
    f.s1 = nil
    local host = f.host
    if host and host:IsShown() and host.Refresh then host.Refresh() end
end)
-- Closing the window it was opened from closes it (PR.HideWindowsOf)
function PR.HideWindowsOf(host)
    if f.host == host then f:Hide() end
    if PR.talentWindow and PR.talentWindow.host == host then PR.talentWindow:Hide() end
end
if PR.detailsPanel then PR.detailsPanel:HookScript("OnHide", function() PR.HideWindowsOf(PR.detailsPanel) end) end
