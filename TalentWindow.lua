-- Layer: presentation
-- AllSet: the talent window (Holger, 4 Dec 2026, his pick A of three mockups: the game's talent window). Clicking
-- the Unspent talent points row in the details panel's Talents group opens it
-- beside the panel, right of its side tabs: that
-- player's three talent trees side by side as the game's talent window draws them, each tree's icon, name and points
-- on top, then every talent in its tier and column, an untaken one dark, a taken one in colour in a gold frame with
-- its rank, the prerequisite arrows (gold from a taken talent, grey otherwise); hovering a talent shows the game's
-- spell tooltip and the player's rank, "Rank 3/5". The trees are the talents row (Items.lua), asked for only while the
-- details panel shows the player: "Checking..." until it is here; your own is read at once. It follows the details
-- panel: another player's side tab shows their trees, closing the panel closes it. A click on the same row, the close
-- button or Esc closes it; it and the bag window take turns. Reads only the cache; draws again only when what it shows
-- changed.
local _, ns = ...
local PR = ns.PR

local ICON, GAP_X, GAP_Y, PAD, TREE_PAD, TREE_GAP = 37, 12, 12, 14, 10, 8
local MIN_ICON = 24         -- the smallest the talents get where the screen has no room beside the panel
local HEAD_H, TITLE_H = 34, 30
local MIN_COLS, MIN_TIERS = 4, 7
local ROW_STATUS = PR.ROW_STATUS   -- why a row isn't here (Util.lua)
local NOT_GIVEN = PR.NOT_GIVEN
local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local FRAME = "Interface\\Common\\WhiteIconFrame"
local GOLD, GREY = { 1, 0.82, 0 }, { 0.35, 0.35, 0.35 }
PR.TALENTS_CLICK_TEXT = "Click: show the talent trees"
PR.TALENTS_CLOSE_TEXT = "Click: close the talent trees"

---------------------------------------------------------------------------
-- What it shows, from the cache: { title, status (a text when there are no trees to show), trees (the row's, as
-- decoded: name, treeID, groupID, points, icon, talents), icons (game.spellIcons), names (game.talentNames: each
-- tab in this client's language), cols, tiers }
---------------------------------------------------------------------------
local model = {}
local titles = {}
local NONE = {}
function PR.TalentWindowModel(guid)
    local name = PR.Get(guid, "game.displayName") or PR.Get(guid, "game.name") or "Unknown"
    titles[name] = titles[name] or (name .. ": Talents")
    model.title = titles[name]
    model.status, model.trees, model.icons, model.names = nil, NONE, nil, nil
    model.cols, model.tiers = MIN_COLS, MIN_TIERS
    -- Below the talent level there are no trees to fetch (Holger, 6 Dec 2026: the window said "Checking..." for ever
    -- for a player of level 7): the final state at once, and nothing is asked for
    if PR.BelowTalentLevel(guid) then
        model.status = "No talents before level " .. PR.TALENT_LEVEL
        return model
    end
    local status = PR.RowStatus(guid, "talents")
    local row = PR.Row(guid, "talents")            -- the trees held, also while newer ones are on their way
    if not row then
        -- an ask given up (no answer after every try) isn't "Checking..." any more
        if status == "pending" and PR.AskGaveUp(guid, "talents") then model.status = "Unknown, no answer" end
        model.status = model.status or ROW_STATUS[status] or "Unknown"
        return model
    end
    if not row.known or #row.trees == 0 then model.status = NOT_GIVEN; return model end
    model.trees, model.icons, model.names = row.trees, PR.Get(guid, "game.spellIcons"), PR.Get(guid, "game.talentNames")
    for _, tree in ipairs(row.trees) do
        for _, t in ipairs(tree.talents) do
            if t.col + 1 > model.cols then model.cols = t.col + 1 end
            if t.tier + 1 > model.tiers then model.tiers = t.tier + 1 end
        end
    end
    return model
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local f = CreateFrame("Frame", "AllSetTalentWindow", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
PR.talentWindow = f
f:SetSize(300, 120)
PR.Stacked(f, function(w) return w.host or PR.detailsPanel end)   -- with the window it was opened from
f:SetClampedToScreen(true)
f:EnableMouse(true)
f:Hide()
if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                    edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    f:SetBackdropColor(0.07, 0.05, 0.03, 0.97)
    f:SetBackdropBorderColor(0.62, 0.52, 0.30)
end
tinsert(UISpecialFrames, "AllSetTalentWindow")     -- Esc closes it
f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
f.title:SetPoint("TOP", f, "TOP", 0, -9)
f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
f.close:SetPoint("TOPRIGHT", f, "TOPRIGHT", 2, 2)
PR.Mouse(f.close, { click = function() f:Hide() end, does = "closes", name = function() return "Talent window's close button" end })
f.status = f:CreateFontString(nil, "OVERLAY", "GameFontDisable")
f.status:SetPoint("TOP", f, "TOP", 0, -TITLE_H - 14)
f.trees, f.talents, f.arrows = {}, {}, {}

local function Tree(i)
    local t = f.trees[i]
    if t then return t end
    t = CreateFrame("Frame", nil, f)
    t.bg = t:CreateTexture(nil, "BACKGROUND")
    t.bg:SetAllPoints()
    t.bg:SetColorTexture(0.04, 0.03, 0.02, 0.9)
    t.icon = t:CreateTexture(nil, "ARTWORK")
    t.icon:SetSize(22, 22)
    t.icon:SetPoint("TOPLEFT", t, "TOPLEFT", TREE_PAD, -6)
    t.label = t:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    t.label:SetPoint("LEFT", t.icon, "RIGHT", 6, 0)
    t.label:SetJustifyH("LEFT")
    t.spent = t:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t.spent:SetPoint("TOPRIGHT", t, "TOPRIGHT", -TREE_PAD, -10)
    t.spent:SetJustifyH("RIGHT")
    t.line = t:CreateTexture(nil, "ARTWORK")        -- under the header, as in the game's window
    t.line:SetColorTexture(0.62, 0.52, 0.30, 0.6)
    t.line:SetHeight(1)
    t.line:SetPoint("TOPLEFT", t, "TOPLEFT", TREE_PAD, -HEAD_H + 2)
    t.line:SetPoint("TOPRIGHT", t, "TOPRIGHT", -TREE_PAD, -HEAD_H + 2)
    f.trees[i] = t
    return t
end

-- The game's spell tooltip for a talent, then this player's rank in it. It stands right of the talent, or left of it when
-- its width would not fit the screen there (Holger's run, 7 Dec 2026: the game's own clamp left a tooltip 6 px past the
-- right edge and its text sticking out of the box); laid out again one frame later, when the spell's text has come in
-- (the game fills a spell's numbers in as its data loads, "by 0%" before) and the width has changed.
local rankText = {}
local TIP_MARGIN = 16             -- screen room kept beside the tooltip
local function FillTalentTip(self, anchor)
    GameTooltip:SetOwner(self, anchor)
    if self.spellID then GameTooltip:SetSpellByID(self.spellID)
    else GameTooltip:SetText("Unknown talent", 1, 1, 1) end
    local key = self.ranks * 100 + self.maxRanks
    rankText[key] = rankText[key] or ("Rank %d/%d"):format(self.ranks, self.maxRanks)
    GameTooltip:AddLine(rankText[key], 1, 1, 1)
    GameTooltip:Show()
    PR.FitTooltip()
end
local function PlaceTalentTip(self)
    FillTalentTip(self, "ANCHOR_RIGHT")
    local left, _, w = self:GetRect()
    local screen, width = UIParent:GetRight() or UIParent:GetWidth(), GameTooltip:GetWidth()
    if left and w and screen and width and left + w + width + TIP_MARGIN > screen then FillTalentTip(self, "ANCHOR_LEFT") end
end
local function TalentEnter(self)
    if not GameTooltip then return end
    PlaceTalentTip(self)
    C_Timer.After(0, function()
        if GameTooltip:IsShown() and GameTooltip:GetOwner() == self then PlaceTalentTip(self) end
    end)
end
local function TalentLeave() if GameTooltip then GameTooltip:Hide() end end
local function Talent(i)
    local s = f.talents[i]
    if s then return s end
    s = CreateFrame("Frame", nil, f)
    s:SetFrameLevel(f:GetFrameLevel() + 3)
    s.icon = s:CreateTexture(nil, "ARTWORK")
    s.icon:SetAllPoints()
    s.frame = s:CreateTexture(nil, "OVERLAY")
    s.frame:SetTexture(FRAME)
    s.frame:SetAllPoints()
    s.rank = s:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    s.rank:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -2, 2)
    s.rank:SetJustifyH("RIGHT")
    s:EnableMouse(true)
    PR.Mouse(s, { enter = TalentEnter, leave = TalentLeave, name = function() return ("Talent %d"):format(i) end })
    f.talents[i] = s
    return s
end
local function Arrow(i)
    local a = f.arrows[i]
    if a then return a end
    a = f:CreateLine(nil, "ARTWORK")
    a:SetThickness(2)
    f.arrows[i] = a
    return a
end

local numberText = {}
local function Num(n) numberText[n] = numberText[n] or tostring(n); return numberText[n] end
-- The talents' size and the gaps between them: 37 px 12 px apart, as in the game's window; smaller where the screen
-- has room for the window on neither side of the panel, down to MIN_ICON
local function Gap(icon) return math.max(6, math.floor(icon / 3)) end
local function TreeWidth(m, icon) return 2 * TREE_PAD + m.cols * icon + (m.cols - 1) * (icon == ICON and GAP_X or Gap(icon)) end
local function Width(m, icon)
    local n = #m.trees
    return math.max(300, 2 * PAD + n * TreeWidth(m, icon) + (n - 1) * TREE_GAP)
end
local function Draw(m, icon)
    f.title:SetText(m.title)
    local gapX, gapY = icon == ICON and GAP_X or Gap(icon), icon == ICON and GAP_Y or Gap(icon)
    local treeW = TreeWidth(m, icon)
    local treeH = HEAD_H + 10 + m.tiers * icon + (m.tiers - 1) * gapY + TREE_PAD
    local n = #m.trees
    local width = Width(m, icon)
    f:SetWidth(width)
    f.title:SetWidth(width - 2 * PAD - 40)
    f.status:SetShown(m.status ~= nil)
    if m.status then f.status:SetText(m.status) end
    local nTalent, nArrow = 0, 0
    for i, tree in ipairs(m.trees) do
        local t = Tree(i)
        local x0 = PAD + (i - 1) * (treeW + TREE_GAP)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", f, "TOPLEFT", x0, -TITLE_H)
        t:SetSize(treeW, treeH)
        if tree.icon then t.icon:SetTexture(tree.icon); t.icon:Show() else t.icon:Hide() end
        t.label:SetText(m.names and tree.groupID and m.names[tree.groupID] or tree.name)   -- this client's word first
        t.label:SetWidth(treeW - 2 * TREE_PAD - 28 - 30)
        t.spent:SetText(Num(tree.points))
        t:Show()
        local top = -TITLE_H - HEAD_H - 10
        local function At(tier, col) return x0 + TREE_PAD + col * (icon + gapX), top - tier * (icon + gapY) end
        for _, talent in ipairs(tree.talents) do
            nTalent = nTalent + 1
            local s = Talent(nTalent)
            local x, y = At(talent.tier, talent.col)
            s:ClearAllPoints()
            s:SetSize(icon, icon)
            s:SetPoint("TOPLEFT", f, "TOPLEFT", x, y)
            s.spellID, s.ranks, s.maxRanks = talent.spellID or false, talent.rank, talent.max
            s.icon:SetTexture((talent.spellID and m.icons and m.icons[talent.spellID]) or UNKNOWN_ICON)
            local taken = talent.rank > 0
            s.icon:SetDesaturated(not taken)
            if taken then s.icon:SetVertexColor(1, 1, 1) else s.icon:SetVertexColor(0.45, 0.45, 0.45) end
            local c = taken and GOLD or GREY
            s.frame:SetVertexColor(c[1], c[2], c[3])
            if taken then s.rank:SetText(Num(talent.rank)); s.rank:Show() else s.rank:SetText(""); s.rank:Hide() end
            s:Show()
            for _, to in ipairs(talent.arrows) do
                nArrow = nArrow + 1
                local a = Arrow(nArrow)
                local tx, ty = At(to.tier, to.col)
                a:ClearAllPoints()
                if to.tier == talent.tier then          -- across: from the right side to the left side
                    local dir = to.col > talent.col and 1 or -1
                    a:SetStartPoint("TOPLEFT", f, x + (dir > 0 and icon or 0), y - icon / 2)
                    a:SetEndPoint("TOPLEFT", f, tx + (dir > 0 and 0 or icon), ty - icon / 2)
                else                                    -- down: from the bottom to the top
                    a:SetStartPoint("TOPLEFT", f, x + icon / 2, y - icon)
                    a:SetEndPoint("TOPLEFT", f, tx + icon / 2, ty)
                end
                local ac = taken and GOLD or GREY
                a:SetColorTexture(ac[1], ac[2], ac[3], 1)
                a:Show()
            end
        end
    end
    for i = n + 1, #f.trees do f.trees[i]:Hide() end
    for i = nTalent + 1, #f.talents do f.talents[i]:Hide(); f.talents[i].spellID = false end
    for i = nArrow + 1, #f.arrows do f.arrows[i]:Hide() end
    f:SetHeight(n > 0 and (TITLE_H + treeH + PAD) or (TITLE_H + 44 + PAD))
end

-- Beside the details panel, right of its side tabs; left of the panel when the screen has room for it there only (it
-- is wider than the bag window: three trees side by side); with room on neither side, on the side with more room, its
-- talents smaller to fit there (FitIcon)
local function Room()
    local panel = f.host or PR.detailsPanel
    local left, _, width = panel:GetRect()
    local screen = UIParent:GetWidth()
    if not (left and width and screen) then return nil end
    return screen - (left + width + (panel.tabsW or 0) + 4), left - 4
end
local function FitIcon(m)
    local right, left = Room()
    if not right or #m.trees == 0 then return ICON end
    local room = math.max(right, left)
    if Width(m, ICON) <= room then return ICON end
    for icon = ICON - 1, MIN_ICON, -1 do if Width(m, icon) <= room then return icon end end
    return MIN_ICON
end
local function Place()
    local panel = f.host or PR.detailsPanel
    f:ClearAllPoints()
    local right, left = Room()
    local need = f:GetWidth()
    if right and right < need and (left >= need or left > right) then
        f:SetPoint("TOPRIGHT", panel, "TOPLEFT", -4, 0)
    else
        f:SetPoint("TOPLEFT", panel, "TOPRIGHT", (panel.tabsW or 0) + 4, 0)
    end
end

-- What it shows changed: another player, the row, or a talent's icon or a tab's name arriving
local function Stamp(guid)
    return guid, PR.RowStatus(guid, "talents"), PR.RowFp(guid, "talents"), PR.UpdatedAt(guid, "game.spellIcons"),
           PR.Get(guid, "game.displayName"), PR.BelowTalentLevel(guid), PR.AskGaveUp(guid, "talents"),
           PR.UpdatedAt(guid, "game.talentNames")
end

-- Drawn again with the window it was opened from (the details panel or the party panel, 9 Dec 2026), twice a second,
-- only when what it shows changed; from the party panel, the player whose column was clicked
function PR.RefreshTalentWindow()
    if not f:IsShown() then return end
    local panel = f.host or PR.detailsPanel
    local guid = panel and panel:IsShown() and (f.fixed or panel.guid)
    if guid and not PR.HasPlayer(guid) then guid = nil end
    if not guid then f:Hide(); return end
    if not PR.BelowTalentLevel(guid) then PR.AskOnDemand(guid, "talents") end
    PR.RefreshSpellIcons(guid)
    PR.RefreshTalentNames(guid)
    local m = PR.TalentWindowModel(guid)
    local icon = FitIcon(m)
    local a, b, c, d, e, lowLevel, asked, named = Stamp(guid)
    if not (a == f.s1 and b == f.s2 and c == f.s3 and d == f.s4 and e == f.s5 and icon == f.s6 and lowLevel == f.s7
            and asked == f.s8 and named == f.s9) then
        f.s1, f.s2, f.s3, f.s4, f.s5, f.s6, f.s7, f.s8, f.s9 = a, b, c, d, e, icon, lowLevel, asked, named
        f.guid = guid
        Draw(m, icon)
    end
    Place()
end

-- A click on one of those rows: the trees, or closed when they already show. host: the window clicked (the details
-- panel when not given); guid: whose trees (the party panel's column; nil: the player the details panel shows)
function PR.ToggleTalentWindow(host, guid)
    host = host or PR.detailsPanel
    if f:IsShown() and f.host == host and f.fixed == guid then f:Hide(); return end
    if PR.bagWindow then PR.bagWindow:Hide() end
    local before = f:IsShown() and f.host
    f.host, f.fixed = host, guid
    f.s1 = nil
    f:Show()
    PR.ToFront(f)
    PR.RefreshTalentWindow()
    if before and before ~= host and before.Refresh and before:IsShown() then before.Refresh() end
    if host and host.Refresh then host.Refresh() end     -- the row's outline
end
-- Whether it shows, opened from that window (the details panel when not given), for that player (any when not given)
function PR.TalentWindowShows(host, guid)
    return f:IsShown() and f.host == (host or PR.detailsPanel) and (guid == nil or f.guid == guid)
end
f:SetScript("OnHide", function()
    f.s1 = nil
    local host = f.host
    if host and host:IsShown() and host.Refresh then host.Refresh() end
end)
