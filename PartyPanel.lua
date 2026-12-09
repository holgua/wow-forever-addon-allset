-- Layer: presentation
-- AllSet: the party panel (Holger, 9 Dec 2026, mockup rounds 13 to 16; task: refine/group-panel/task.md in the
-- project files). Every player of the party side by side, one column each in the order of the game's party frames
-- (game.frameOrder, Roster.lua), one row per check: the header (name, level and class, zone, the readiness phrase or the
-- player's state), System (AddOns, Framerate, Network), Talents (Unspent talent points, Spells to learn, Weapon skills),
-- Bags, Consumables (Food & Drinks, Potions, Others: the class reagent and pet food as icons), Quests (Recently turned in,
-- Ready to turn in, Open: each player's, the quests the party shares joined by a line from player to player, dotted
-- where it passes behind a player who doesn't have it), Equipment (Condition and a small paper doll). "Dim what's fine"
-- draws every green value, green slot, slot with no bar and quest chain that is fine at 30%. A quest that moves while the
-- panel is open is lit gold for 3 s, then fades.
-- Every value is the details panel's: each column is the details panel's model for that player (PR.DetailsPanelModel),
-- drawn small; the hovers are the details panel's tooltips (PR.DetailsTooltip), with two of its own: a quest line (each
-- player in column order with their state for that quest) and an Others icon (PR.OthersTooltip). Whether a quest chain
-- is fine is the rules' (PR.QuestChains, Checks.lua); everything else that is "fine" is a green grade. A player's state
-- is said once, in the header ("Checking...", "No AllSet", "Offline for 12 min"), and their column stays empty; a row
-- still on its way says "Checking..." in its cell alone. Every row is as tall as its tallest cell, so a key sits on the
-- same line for every player. Reads only the cache; draws again only the column whose player changed, and the chains.
-- Opened by a right-click on the minimap button (Minimap.lua); while open it watches every player in it (Watch.lua).
local _, ns = ...
local PR = ns.PR

local PAD, TOP = 12, 30                  -- the window's edge to the body; the title bar
local KEY_X, KEY_W = 10, 110             -- the keys
local COL0, COL_W, CELL_W = 120, 175, 165  -- where the first column starts, a column's width, what a cell may use
local COL_IN = 5                         -- a cell's left edge inside its column
local LINE_H = 12                        -- a quest line (the small font)
local DIM = 0.3                          -- "Dim what's fine"
local MAX_COLUMNS = 5                    -- a party (raids are not supported)
local HIGHLIGHT, FADE = 3, 1             -- a moved quest: lit for 3 s, then fading for 1 s
local GOLD = { 1, 0.82, 0 }
local WHITE = { 1, 1, 1 }
local STATE_GREY = { 0.62, 0.62, 0.62 }
local SEP = { 0.45, 0.4, 0.3 }

-- The bars' and texts' green: what the grades call good (the details panel's colours)
local function Green(c) return c ~= nil and (c == PR.GRADE_BAR.good or c == PR.GRADE_TEXT.good) end

-- The window: the game's own (ButtonFrameTemplate) when it has it, like the details panel, without a portrait
local window = C_XMLUtil and C_XMLUtil.GetTemplateInfo and C_XMLUtil.GetTemplateInfo("ButtonFrameTemplate") and true or false
local f = CreateFrame("Frame", "AllSetPartyPanel", UIParent,
                      window and "ButtonFrameTemplate" or (BackdropTemplateMixin and "BackdropTemplate" or nil))
PR.partyPanel = f
f.window = window
if window and ButtonFrameTemplate_HideButtonBar then ButtonFrameTemplate_HideButtonBar(f) end
if window and ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(f) end
f:SetSize(COL0 + COL_W + 2 * PAD, 200)
f:SetFrameStrata("DIALOG")
f:SetClampedToScreen(true)
f:EnableMouse(true)
f:Hide()
if not window and f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                    edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    f:SetBackdropColor(0.05, 0.05, 0.07, 0.96)
    f:SetBackdropBorderColor(0.62, 0.52, 0.30)
end
tinsert(UISpecialFrames, "AllSetPartyPanel")     -- Esc closes it
f:SetMovable(true)
f:RegisterForDrag("LeftButton")
PR.Mouse(f, { dragStart = function(self) self:StartMoving() end,
              dragStop = function(self)
                  self:StopMovingOrSizing()
                  local left, top = self:GetLeft(), self:GetTop()
                  if not (left and top) then return end
                  local x, y = math.floor(left + 0.5), math.floor(top + 0.5)
                  PR.SetSetting("partyPanelPos", { x = x, y = y })
                  self:ClearAllPoints()
                  self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
              end, does = "drag", name = function() return "the window" end })
if window and f.CloseButton then
    f.close = f.CloseButton
else
    f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    f.close:SetPoint("TOPRIGHT", 2, 2)
end
PR.MouseListed(f.close, { does = "closes", name = function() return "the close button" end })

-- The title, "Party", on a layer above the template's title bar art (TreePanel.lua: it covered the window's own text)
f.titleLayer = CreateFrame("Frame", nil, f)
f.titleLayer:SetAllPoints()
f.titleLayer:SetFrameLevel(f:GetFrameLevel() + 20)
f.title = f.titleLayer:CreateFontString(nil, "OVERLAY", "GameFontNormal")
f.title:SetPoint("TOP", f, "TOP", 0, -5)
f.title:SetText("Party")

local function Text(parent, font, width, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", font)
    if width then fs:SetWidth(width) end
    fs:SetJustifyH(justify or "LEFT")
    fs:SetJustifyV("TOP")
    fs:SetWordWrap(true)
    if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(false) end   -- wrap between words only, never inside one
    return fs
end
local function H(fs) return math.ceil(fs:GetStringHeight() or 12) end

-- The body: below the title bar; the chains on a layer under the cells, so a line passes behind the text
f.body = CreateFrame("Frame", nil, f)
f.body:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -TOP)
f.chains = CreateFrame("Frame", nil, f.body)
f.chains:SetAllPoints()
f.cellLayer = CreateFrame("Frame", nil, f.body)
f.cellLayer:SetAllPoints()
f.cellLayer:SetFrameLevel(f.chains:GetFrameLevel() + 2)

---------------------------------------------------------------------------
-- The rows (bands): each as tall as its tallest cell, every column's cells anchored to it, so a row that grows moves
-- only the bands below it
---------------------------------------------------------------------------
local BANDS = {
    { id = "name", head = true }, { id = "level", head = true }, { id = "zone", head = true },
    { id = "state", head = true, gapAfter = 6 },
    { id = "system", key = "System", stripe = true }, { id = "talents", key = "Talents" },
    { id = "bags", key = "Bags", stripe = true },
    { id = "consumables", cat = "Consumables" },
    { id = "food", key = "Food & Drinks" }, { id = "potions", key = "Potions", stripe = true },
    { id = "others", key = "Others" },
    { id = "quests", cat = "Quests" },
    { id = "turnedIn", key = "Recently turned in", quests = true },
    { id = "ready", key = "Ready to turn in", quests = true, stripe = true },
    { id = "open", key = "Open", quests = true },
    { id = "equipment", cat = "Equipment" },
    { id = "condition", key = "Condition" }, { id = "doll", doll = true },
}
local BAND = {}
for i, b in ipairs(BANDS) do
    BAND[b.id] = b
    b.frame = CreateFrame("Frame", nil, f.cellLayer)
    b.frame:SetSize(1, 1)
    if b.key then
        b.label = Text(b.frame, "GameFontNormal", KEY_W)
        b.label:SetPoint("TOPLEFT", b.frame, "TOPLEFT", KEY_X, -3)
        b.label:SetText(b.key)
    elseif b.cat then
        b.label = Text(b.frame, "GameFontHighlight")
        b.label:SetPoint("TOPLEFT", b.frame, "TOPLEFT", KEY_X, -8)
        b.label:SetText(b.cat)
        b.line = b.frame:CreateTexture(nil, "ARTWORK")
        b.line:SetColorTexture(0.6, 0.5, 0.25, 0.8)
        b.line:SetHeight(1)
    end
    if b.stripe then
        b.stripeTex = f.chains:CreateTexture(nil, "BACKGROUND")
        b.stripeTex:SetColorTexture(1, 1, 1, 0.05)
    end
    b.index = i
end

---------------------------------------------------------------------------
-- The hovers and clicks: every cell is a frame of its own on PR.Mouse's list
---------------------------------------------------------------------------
local function TipFill(self)
    local T = GameTooltip
    if self.quest then PR.PartyQuestTooltip(self.quest, self.questLevel, self.questColor)
    elseif self.other then PR.OthersTooltip(self.guid, self.other, self.otherText, self.otherColor)
    else PR.DetailsTooltip(self.tip, self.guid, f) end
    T:Show()
    PR.FitTooltip()
end
local function TipEnter(self)
    if not (GameTooltip and self.guid and (self.tip ~= nil or self.quest or self.other)) then return end
    if self.tip == PR.READINESS_TIP then
        -- the readiness hover above the window, never over the headers (TreePanel.lua: the game's tooltip is
        -- see-through); beside the phrase when the screen has no room above
        GameTooltip:SetOwner(self, "ANCHOR_NONE")
        TipFill(self)
        local _, bottom, _, height = f:GetRect()
        local screenH = UIParent:GetHeight()
        GameTooltip:ClearAllPoints()
        if not (bottom and height and screenH) or screenH - (bottom + height) >= (GameTooltip:GetHeight() or 0) + 4 then
            GameTooltip:SetPoint("BOTTOM", self, "TOP", 0, (f:GetTop() or 0) - (self:GetTop() or 0) + 4)
        else
            GameTooltip:SetPoint("TOPLEFT", self, "TOPRIGHT", 4, 0)
        end
    else
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        TipFill(self)
    end
    if self.tip ~= nil then self.stampA, self.stampB = PR.DetailsTipStamp(self.tip, self.guid) end
end
local function TipLeave() if GameTooltip then GameTooltip:Hide() end end
local function Click(self, button)
    if not (self.click and self.guid and (button == nil or button == "LeftButton")) then return end
    self.click(self.guid)
    f.Refresh()
    if GameTooltip and GameTooltip:IsShown() and GameTooltip:GetOwner() == self then TipEnter(self) end
end
local function HasTip(self) return self.guid ~= nil and (self.tip ~= nil or self.quest ~= nil or self.other ~= nil) end
-- What the tooltip checks compare a cell's tooltip with (TooltipChecks.lua), as the details panel gives its rows
-- (TreePanel.lua): the cell as drawn (its row's key, text without colour codes, the bar's or the text's colour), every
-- row of its column as drawn, a slot's bar; nil for a tooltip they don't read (PR.DetailsTipKind)
local function DrawnCell(c)
    if not (c.key and c:IsShown()) then return nil end
    local d = { key = c.key }
    if c.bar and c.bar:IsShown() then
        d.text, d.tail = c.bar.text:GetText() or "", c.bar.tailPart
        local r, g, b = c.bar:GetStatusBarColor()
        d.color = { r, g, b }
    else
        d.text = c.text:GetText() or ""
        d.color = PR.TextColor(d.text, c.text:GetTextColor())
    end
    d.text = PR.PlainText(d.text)
    return d
end
local function Agree(self)
    local kind = self.tip ~= nil and PR.DetailsTipKind(self.tip)
    local col = self.col
    if not (kind and col) then return nil end
    local rows = {}
    for _, c in ipairs(col.drawnCells) do rows[#rows + 1] = DrawnCell(c) end
    -- one check per player and tooltip: every column's rows have their own
    local ctx = { kind = kind, rows = rows, id = (self.guid or "") .. tostring(self.tip) }
    if self == col.head.state then
        local text = self.text:GetText() or ""
        ctx.row = { key = "", text = PR.PlainText(text), color = PR.TextColor(text, self.text:GetTextColor()) }
        ctx.name = (col.name or "a player") .. "'s Readiness"
    elseif self.slot then
        ctx.fill, ctx.fillColor = self.barFill, self.barColor
    else
        ctx.row = DrawnCell(self)
    end
    return ctx
end
-- A cell: a frame in its column's place in a band, mouse on for its tooltip (and click)
local function Cell(name, w, h)
    local c = CreateFrame("Frame", nil, f.cellLayer)
    c:SetSize(w, h or PR.BAR_H)
    c:EnableMouse(true)
    c.allsetPanel = f
    PR.Mouse(c, { enter = TipEnter, leave = TipLeave, up = Click, tip = HasTip, does = "toggle", agree = Agree,
                  clickable = function(self) return self.click ~= nil and self.guid ~= nil end,
                  state = function(self) return self.selected ~= nil and self.selected(self.guid) or false end,
                  name = function(self) return (self.who and self.who() or "") .. name end })
    return c
end
local function TextCell(name, w, font, justify)
    local c = Cell(name, w, LINE_H)
    c.text = Text(c, font or "GameFontHighlightSmall", w, justify or "CENTER")
    c.text:SetPoint("TOPLEFT", c, "TOPLEFT", 0, 0)
    return c
end
local function BarCell(name, w)
    local c = Cell(name, w, PR.BAR_H)
    c.bar = PR.NewBar(c, w)
    c.bar:SetPoint("TOPLEFT", c, "TOPLEFT", 0, 0)
    return c
end
-- The gold outline of what a click opened (the bag window, the talent window)
local function Outline(c)
    if not c.sel then
        c.sel = CreateFrame("Frame", nil, c, BackdropTemplateMixin and "BackdropTemplate" or nil)
        if c.sel.SetBackdrop then
            c.sel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8",
                                edgeSize = 1 })
            c.sel:SetBackdropColor(1, 0.82, 0, 0.12)
            c.sel:SetBackdropBorderColor(1, 0.82, 0, 1)
        end
        c.sel:SetPoint("TOPLEFT", c, "TOPLEFT", -3, 3)
        c.sel:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", 3, -3)
    end
    return c.sel
end

---------------------------------------------------------------------------
-- The small paper doll: the details panel's slots (its cells: icon, quality frame, the bar up the inner side, the level
-- a slot opens at), 22 px, around the 3D character or the class crest
---------------------------------------------------------------------------
local SLOT, SLOT_GAP, DOLL_W = 22, 2, 150
local DOLL_LEFT, DOLL_RIGHT, DOLL_BOTTOM = { 1, 2, 3, 15, 5, 4, 19, 9 }, { 10, 6, 7, 8, 11, 12, 13, 14 }, { 16, 17, 18 }
local WEAPONS_Y = 8 * (SLOT + SLOT_GAP) + 6
local DOLL_H = WEAPONS_Y + SLOT
local SLOT_AT, SLOT_SIDE = {}, {}
for i, slot in ipairs(DOLL_LEFT) do SLOT_AT[slot], SLOT_SIDE[slot] = { 0, (i - 1) * (SLOT + SLOT_GAP) }, "left" end
for i, slot in ipairs(DOLL_RIGHT) do
    SLOT_AT[slot], SLOT_SIDE[slot] = { DOLL_W - SLOT, (i - 1) * (SLOT + SLOT_GAP) }, "right"
end
for i, slot in ipairs(DOLL_BOTTOM) do
    SLOT_AT[slot], SLOT_SIDE[slot] = { math.floor((DOLL_W - (3 * SLOT + 2 * 7)) / 2) + (i - 1) * (SLOT + 7), WEAPONS_Y },
                                     "bottom"
end
local CIRCLES = "Interface\\TargetingFrame\\UI-Classes-Circles"
local function Slot(doll, slot)
    local c = Cell(PR.SlotName(slot) .. " slot", SLOT, SLOT)
    c:SetParent(doll)
    c:SetFrameLevel(doll:GetFrameLevel() + 3)
    c:SetPoint("TOPLEFT", doll, "TOPLEFT", SLOT_AT[slot][1], -SLOT_AT[slot][2])
    c.edge = c:CreateTexture(nil, "BACKGROUND")
    c.edge:SetAllPoints()
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetPoint("TOPLEFT", c, "TOPLEFT", 1, -1)
    c.icon:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -1, 1)
    c.corner = c:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    c.corner:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -1, 1)
    c.track = c:CreateTexture(nil, "OVERLAY")
    c.track:SetSize(3, SLOT)
    if SLOT_SIDE[slot] == "left" then c.track:SetPoint("TOPLEFT", c, "TOPRIGHT", 1, 0)
    else c.track:SetPoint("TOPRIGHT", c, "TOPLEFT", -1, 0) end
    c.track:SetColorTexture(0, 0, 0, 0.9)
    c.fill = c:CreateTexture(nil, "OVERLAY", nil, 1)
    c.fill:SetPoint("BOTTOMLEFT", c.track, "BOTTOMLEFT", 0, 0)
    c.fill:SetWidth(3)
    c.arrow = c:CreateTexture(nil, "OVERLAY", nil, 2)
    c.arrow:SetSize(9, 9)
    c.arrow:SetPoint("TOPLEFT", c, "TOPLEFT", 0, 0)
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("bags-greenarrow") then
        c.arrow:SetAtlas("bags-greenarrow")
    else
        c.arrow:SetTexture("Interface\\AddOns\\Pawn\\Textures\\UpgradeArrow")
    end
    c.slot = slot
    return c
end
local function Doll(col)
    local d = CreateFrame("Frame", nil, f.cellLayer)
    d:SetSize(DOLL_W, DOLL_H)
    d.crest = d:CreateTexture(nil, "ARTWORK")
    d.crest:SetSize(64, 64)
    d.crest:SetPoint("CENTER", d, "TOP", 0, -(8 * (SLOT + SLOT_GAP)) / 2)
    d.figure = CreateFrame("PlayerModel", nil, d)
    d.figure:SetSize(DOLL_W - 2 * (SLOT + 6), 8 * (SLOT + SLOT_GAP))
    d.figure:SetPoint("TOP", d, "TOP", 0, 0)
    d.figure:SetFrameLevel(d:GetFrameLevel() + 1)
    d.figure:Hide()
    d.slots = {}
    for _, slot in ipairs(PR.EQUIPMENT_SLOTS) do
        d.slots[slot] = Slot(d, slot)
        d.slots[slot].who, d.slots[slot].col = col.who, col
    end
    return d
end

---------------------------------------------------------------------------
-- A column: its cells, one column per player (keyed by GUID: a column re-sorted to another place is the same column,
-- never another player's cells), and what it shows (copied from the details panel's model, which is one pooled table)
---------------------------------------------------------------------------
local columns = {}             -- the columns shown, in the order of the party frames
f.columns = columns
local Motion = PR.Motion
local function Who(col) return function() return (col.name or "a player") .. "'s " end end
local QuestLine, ReleaseLine, OtherCell, ReleaseOther
local function NewColumn()
    local col = { rows = {}, cells = {}, quests = {}, lines = { turnedIn = {}, ready = {}, open = {} },
                  sections = {}, moved = {}, others = {}, drawnCells = {} }
    col.who = Who(col)
    local function Mark(c) c.who, c.col = col.who, col; return c end
    col.name = nil
    col.head = {}
    for _, id in ipairs({ "name", "level", "zone", "state" }) do
        local c = Mark(TextCell(" " .. id, CELL_W, id == "name" and "GameFontNormal"
                                  or id == "zone" and "GameFontDisable" or "GameFontHighlight"))
        col.head[id] = c
    end
    col.addons = Mark(BarCell("AddOns bar", 50))
    col.fps = Mark(TextCell("Framerate", 50))
    col.ms = Mark(TextCell("Network", 50))
    col.unspent = Mark(TextCell("Unspent talent points", 50))
    col.unspent.click = function(g) PR.ToggleTalentWindow(f, g) end
    col.unspent.selected = function(g) return PR.TalentWindowShows(f, g) end
    col.spells = Mark(TextCell("Spells to learn", 50))
    col.weapons = Mark(BarCell("Weapon skills bar", 50))
    col.seps = {}
    for k = 1, 4 do
        local t = f.cellLayer:CreateTexture(nil, "ARTWORK")
        t:SetColorTexture(SEP[1], SEP[2], SEP[3], 0.8)
        t:SetSize(1, 12)
        col.seps[k] = t
    end
    col.bags = Mark(BarCell("Bags bar", 155))
    col.bags.click = function(g) PR.ToggleBagWindow("", f, g) end
    col.bags.selected = function(g) return PR.BagWindowShows("", f, g) end
    col.food = {}
    for k, key in ipairs({ "Buff food", "Drinks", "Healing potions", "Mana potions" }) do
        local c = Mark(BarCell(key .. " bar", 62))
        c.icon = c:CreateTexture(nil, "ARTWORK")
        c.icon:SetSize(12, 12)
        c.icon:SetPoint("RIGHT", c, "LEFT", -2, 0)
        col.food[k] = c
    end
    -- Others: the class reagent and pet food, each its own cell (keyed by its row's key), in the first free place
    col.otherList = Motion.List(f, "", function() return OtherCell(col) end, ReleaseOther)
    col.condition = Mark(BarCell("Condition bar", 155))
    col.doll = Doll(col)
    col.fixedCells = { col.addons, col.fps, col.ms, col.unspent, col.spells, col.weapons, col.bags, col.food[1],
                       col.food[2], col.food[3], col.food[4] }
    col.status = {}            -- a quest section's "Checking..."
    for _, sec in ipairs({ "turnedIn", "ready", "open" }) do
        col.status[sec] = Text(f.cellLayer, "GameFontHighlightSmall", CELL_W)
    end
    -- the quest lines, keyed by quest ID: a quest that changes section keeps its line
    col.questLines = Motion.List(f, "", function() return QuestLine(col) end, ReleaseLine)
    return col
end

-- A column in its place (the i-th column), placed again only when its place changes
local function PlaceColumn(col, i)
    local x = COL0 + (i - 1) * COL_W + COL_IN
    if col.x == x then return false end
    col.x = x
    local function At(c, band, dx, dy)
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", BAND[band].frame, "TOPLEFT", x + dx, -(dy or 3))
    end
    for _, id in ipairs({ "name", "level", "zone", "state" }) do At(col.head[id], id, 0, 0) end
    At(col.addons, "system", 0); At(col.fps, "system", 57); At(col.ms, "system", 113)
    At(col.unspent, "talents", 0); At(col.spells, "talents", 57); At(col.weapons, "talents", 113)
    for k, t in ipairs(col.seps) do At(t, k <= 2 and "system" or "talents", k % 2 == 1 and 54 or 110, 4) end
    At(col.bags, "bags", 5)
    At(col.food[1], "food", 14); At(col.food[2], "food", 98)
    At(col.food[3], "potions", 14); At(col.food[4], "potions", 98)
    At(col.condition, "condition", 5)
    At(col.doll, "doll", 7, 2)
    for _, sec in ipairs({ "turnedIn", "ready", "open" }) do At(col.status[sec], sec, 0, 4) end
    return true
end

-- An Others cell: its text and icon
OtherCell = function(col)
    local c = TextCell("Others icon", 66, "GameFontHighlightSmall", "LEFT")
    c.who, c.col = col.who, col
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetSize(12, 12)
    c.icon:SetPoint("TOPRIGHT", c, "TOPLEFT", -2, 1)
    return c
end
ReleaseOther = function(c)
    c:Hide()
    c.other, c.key, c.guid = nil, nil, nil
end

-- A quest line of a column: the text, its hover, and the gold light of a quest that moved
QuestLine = function(col)
    local q = TextCell("quest line", CELL_W, "GameFontHighlightSmall", "LEFT")
    q.who = col.who
    q.glow = CreateFrame("Frame", nil, q, BackdropTemplateMixin and "BackdropTemplate" or nil)
    if q.glow.SetBackdrop then
        q.glow:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        q.glow:SetBackdropColor(1, 0.82, 0, 0.18)
        q.glow:SetBackdropBorderColor(1, 0.82, 0, 1)
    end
    q.glow:SetPoint("TOPLEFT", q, "TOPLEFT", -2, 1)
    q.glow:SetPoint("BOTTOMRIGHT", q, "BOTTOMRIGHT", 2, -1)
    q.glow:Hide()
    return q
end
ReleaseLine = function(q)
    q:Hide()
    q.glow:Hide()
    q.quest, q.lit, q.sec = nil, nil, nil
end

---------------------------------------------------------------------------
-- What a column shows, copied from the details panel's model
---------------------------------------------------------------------------
local pass = 0
local function Copy(col, key, e)
    local r = col.rows[key]
    if not r then r = {}; col.rows[key] = r end
    r.text, r.part, r.total, r.color, r.tcolor, r.tip, r.tail, r.tailColor = e[2], e[3], e[4], e[5], e[7], e[9], e[16], e[17]
    r.key, r.pass = key, pass
end
local function Snapshot(col, guid)
    pass = pass + 1
    local m = PR.DetailsPanelModel(guid)
    col.guid = guid
    if not m then col.gone = true; return end
    col.gone = false
    col.name, col.class = m.name, m.class
    col.sub1, col.zone, col.phrase, col.phraseTip = m.sub1, m.sub2, m.sub3, m.sub3Tip
    col.figureUnit, col.figureGear = m.figureUnit, m.figureGear
    local state = PR.State(guid)
    col.state = state
    if state == "offline" then col.stateText, col.zone = PR.OfflineText(guid) or "Offline", nil
    elseif state == "missing" then col.stateText = "No AllSet"
    elseif state == "checking" then col.stateText = PR.ROW_STATUS.pending
    else col.stateText = nil end
    col.dollPass = nil
    for _, g in ipairs(m.groups) do
        for _, e in ipairs(g.rows) do
            if e[11] then
                col.dollPass = pass
                for _, c in ipairs(e[11]) do
                    local s = col.cells[c[1]]
                    if not s then s = {}; col.cells[c[1]] = s end
                    s.icon, s.border, s.text, s.textColor, s.dashed, s.empty = c[3], c[4], c[2], c[5], c[6], c[7]
                    s.tip, s.bar, s.barColor, s.upgrade = c[10], c[8], c[9], c[12]
                end
            elseif e[1] ~= "" then
                Copy(col, e[1], e)
            end
        end
    end
end
local function Row(col, key)
    local r = col.rows[key]
    return r and r.pass == pass and r or nil
end

---------------------------------------------------------------------------
-- Drawing a column
---------------------------------------------------------------------------
local dimOn = true
local function Alpha(fine) return (dimOn and fine) and DIM or 1 end
local function PaintText(c, r, guid)
    if not r then c:Hide(); return 0 end
    c.text:SetText(r.text or "")
    local tc = r.tcolor or WHITE
    c.text:SetTextColor(tc[1], tc[2], tc[3])
    c.tip, c.guid, c.key = r.tip, guid, r.key
    c:SetHeight(math.max(LINE_H, H(c.text)))
    c:SetAlpha(Alpha(Green(r.tcolor)))
    c:Show()
    return H(c.text)
end
local function PaintBarCell(c, r, guid)
    if not r then c:Hide(); return 0 end
    if r.part then
        c.bar:Show()
        PR.PaintBar(c.bar, r.text or "", r.part, r.total or 1, r.color, r.tail, r.tailColor)
        if c.text then c.text:Hide() end
        c:SetHeight(PR.BAR_H)
        c:SetAlpha(Alpha(Green(r.color)))
        c.tip, c.guid, c.key = r.tip, guid, r.key
        c:Show()
        return PR.BAR_H
    end
    -- no bar: the row's words where the bar would be ("Checking...", "Unknown")
    c.bar:Hide()
    if not c.text then
        c.text = Text(c, "GameFontHighlightSmall", c:GetWidth(), "CENTER")
        c.text:SetPoint("TOPLEFT", c, "TOPLEFT", 0, 0)
    end
    c.text:SetText(r.text or "")
    local tc = r.tcolor or WHITE
    c.text:SetTextColor(tc[1], tc[2], tc[3])
    c.text:Show()
    c:SetHeight(math.max(PR.BAR_H, H(c.text)))
    c:SetAlpha(Alpha(Green(r.tcolor)))
    c.tip, c.guid, c.key = r.tip, guid, r.key
    c:Show()
    return H(c.text)
end

local FOOD_ICON = { "Interface\\Icons\\INV_Misc_Food_15", "Interface\\Icons\\INV_Drink_07",
                    "Interface\\Icons\\INV_Potion_51", "Interface\\Icons\\INV_Potion_72" }
local FOOD_KEY = { "Buff food", "Drinks", "Healing potions", "Mana potions" }
local AMMO_ICON, PET_FOOD_ICON = "Interface\\Icons\\INV_Ammo_Arrow_02", "Interface\\Icons\\INV_Misc_Food_14"
local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local function OthersIcon(guid, key)
    if key == "Pet food" then return PET_FOOD_ICON end
    local def = PR.REAGENTS[PR.Get(guid, "game.classFile") or ""]
    if def and def.ammo then return AMMO_ICON end
    local items = PR.Get(guid, "game.items")
    local it = def and def.counts and items and items[def.counts[1].item]
    return it and it.icon or UNKNOWN_ICON
end

-- The quest sections of one player: the last turned in (the latest first), then ready and open, each by level, then
-- title (as the Quest log's tooltip)
local function ByLevel(a, b)
    if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
    if a.title ~= b.title then return a.title < b.title end
    return a.id < b.id
end
local SECTIONS = { "turnedIn", "ready", "open" }
local function QuestEntries(col, guid)
    local row = PR.Row(guid, "questList")
    for _, sec in ipairs(SECTIONS) do
        local out = col.quests[sec]
        if not out then out = {}; col.quests[sec] = out end
        for k = #out, 1, -1 do out[k] = nil end
    end
    if not (type(row) == "table" and row.known) then
        return row and PR.NOT_GIVEN or (PR.ROW_STATUS[PR.RowStatus(guid, "questList")] or "Unknown")
    end
    local titles = PR.Get(guid, "game.questTitles")
    col.qpool = col.qpool or {}
    local n = 0
    for _, sec in ipairs(SECTIONS) do
        local out = col.quests[sec]
        for _, q in ipairs(row[sec]) do
            n = n + 1
            local e = col.qpool[n]
            if not e then e = {}; col.qpool[n] = e end
            e.id, e.level, e.at, e.sec = q.id, q.level, q.at, sec
            e.title = titles and titles[q.id] or ("Quest " .. q.id)
            out[#out + 1] = e
        end
        if sec ~= "turnedIn" then table.sort(out, ByLevel) end
    end
    return nil
end

local lineText = {}
local function LineText(e)
    local k = (e.level or -1) .. ":" .. e.title
    local t = lineText[k]
    if not t then t = (e.level and ("[" .. e.level .. "] ") or "") .. e.title; lineText[k] = t end
    return t
end

-- One column, drawn from what Snapshot copied; returns the heights its cells need in each band
local need = {}
local function DrawColumn(col, now)
    local guid = col.guid
    for k in pairs(need) do need[k] = nil end
    local function Need(band, h) if h > (need[band] or 0) then need[band] = h end end
    local hd = col.head
    hd.name.text:SetText(col.name or "")
    hd.name.text:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    hd.name:SetHeight(H(hd.name.text)); hd.name:Show()
    Need("name", H(hd.name.text))
    hd.level.text:SetText(col.sub1 or ""); hd.level:SetHeight(H(hd.level.text)); hd.level:Show()
    Need("level", H(hd.level.text))
    if col.zone then
        hd.zone.text:SetText(col.zone); hd.zone:SetHeight(H(hd.zone.text)); hd.zone:Show()
        Need("zone", H(hd.zone.text))
    else
        hd.zone:Hide()
    end
    local st = hd.state
    if col.stateText then
        st.text:SetText(col.stateText)
        st.text:SetTextColor(STATE_GREY[1], STATE_GREY[2], STATE_GREY[3])
        st.tip, st.guid = nil, guid
    else
        st.text:SetText(col.phrase or "")
        st.text:SetTextColor(1, 1, 1)
        st.tip, st.guid = col.phrase and col.phraseTip or nil, guid
    end
    -- the phrase's hover on its words alone
    local w = math.min(st.text:GetStringWidth() or 0, CELL_W)
    st:SetWidth(CELL_W)
    st:SetHeight(H(st.text))
    st.hoverW = w
    st:Show()
    Need("state", H(st.text))

    local content = not col.stateText
    local function Shown(c) if content then return true end; c:Hide(); return false end
    -- System
    if Shown(col.addons) then Need("system", PaintBarCell(col.addons, Row(col, "AddOns"), guid)) end
    if Shown(col.fps) then Need("system", PaintText(col.fps, Row(col, "Framerate"), guid)) end
    if Shown(col.ms) then Need("system", PaintText(col.ms, Row(col, "Network"), guid)) end
    -- Talents: Unspent talent points opens the talent window
    if Shown(col.unspent) then
        Need("talents", PaintText(col.unspent, Row(col, "Unspent talent points"), guid))
    end
    if Shown(col.spells) then Need("talents", PaintText(col.spells, Row(col, "Spells to learn"), guid)) end
    if Shown(col.weapons) then Need("talents", PaintBarCell(col.weapons, Row(col, "Weapon skills"), guid)) end
    for _, t in ipairs(col.seps) do t:SetShown(content) end
    -- Bags: the bar opens the bag window
    if Shown(col.bags) then
        Need("bags", PaintBarCell(col.bags, Row(col, "Bags"), guid))
    end
    -- Food & Drinks, Potions: an icon before each bar
    for k, c in ipairs(col.food) do
        if Shown(c) then
            local r = Row(col, FOOD_KEY[k])
            local h = PaintBarCell(c, r, guid)
            if r then
                c.icon:SetTexture(FOOD_ICON[k])
                Need(k <= 2 and "food" or "potions", h)
            end
        end
    end
    -- Others: the class reagent, pet food
    local nOther = 0
    local others = col.others
    for k = #others, 1, -1 do others[k] = nil end
    col.otherList:Begin()
    if content then
        local def = PR.REAGENTS[PR.Get(guid, "game.classFile") or ""]
        for _, key in ipairs({ def and def.label or false, "Pet food" }) do
            local r = key and Row(col, key)
            if r and nOther < 2 then
                nOther = nOther + 1
                local c = col.otherList:Use(key)
                others[nOther] = c
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", BAND.others.frame, "TOPLEFT", col.x + (nOther == 1 and 14 or 98), -4)
                local text = r.text == PR.NO_SPELL_TEXT and "not yet" or r.text
                c.text:SetText(text or "")
                local tc = r.tcolor or (r.part and r.color) or (r.text == PR.NO_SPELL_TEXT and STATE_GREY) or WHITE
                if r.part then tc = r.color == PR.GRADE_BAR.good and PR.GRADE_TEXT.good
                    or r.color == PR.GRADE_BAR.bad and PR.GRADE_TEXT.bad
                    or r.color == PR.GRADE_BAR.warn and PR.GRADE_TEXT.warn or WHITE end
                c.text:SetTextColor(tc[1], tc[2], tc[3])
                c.icon:SetTexture(OthersIcon(guid, key))
                c.guid, c.other, c.otherText, c.otherColor, c.key = guid, key, r.text, tc ~= WHITE and tc or nil, key
                c:SetHeight(math.max(LINE_H, H(c.text)))
                c:SetAlpha(Alpha(Green(tc)))
                c:Show()
                Need("others", H(c.text))
            end
        end
    end
    col.otherList:End()
    -- the cells the tooltip checks compare with: the fixed ones, then the Others shown, then Condition
    local dc = col.drawnCells
    for k = #dc, 1, -1 do dc[k] = nil end
    for k, c in ipairs(col.fixedCells) do dc[k] = c end
    for _, c in ipairs(others) do dc[#dc + 1] = c end
    dc[#dc + 1] = col.condition
    -- Condition and the paper doll
    if Shown(col.condition) then Need("condition", PaintBarCell(col.condition, Row(col, "Condition"), guid)) end
    local d = col.doll
    if content and col.dollPass == pass then
        local unit = col.figureUnit
        local ch = d.figure
        if unit then
            if ch.guidShown ~= guid or ch.unitShown ~= unit or ch.gearShown ~= col.figureGear or not ch:IsShown() then
                ch:SetUnit(unit)
                if ch.SetPortraitZoom then ch:SetPortraitZoom(0) end
                ch.guidShown, ch.unitShown, ch.gearShown = guid, unit, col.figureGear
            end
            ch:Show()
            d.crest:Hide()
        else
            ch:Hide()
            local tc = CLASS_ICON_TCOORDS and col.class and CLASS_ICON_TCOORDS[col.class]
            d.crest:SetTexture(CIRCLES)
            if tc then d.crest:SetTexCoord(tc[1], tc[2], tc[3], tc[4]) end
            d.crest:SetShown(tc ~= nil)
        end
        for slot, c in pairs(d.slots) do
            local s = col.cells[slot]
            if s then
                c.icon:SetTexture(s.icon)
                c.icon:SetDesaturated(s.empty and true or false)
                c.icon:SetAlpha(s.empty and 0.35 or 1)
                local b = s.border
                if b then c.edge:SetColorTexture(b[1], b[2], b[3], s.dashed and 0.6 or 1)
                else c.edge:SetColorTexture(0.25, 0.22, 0.18, 1) end
                c.corner:SetText(s.text or "")
                local fill, fc = s.bar, s.barColor
                c.track:SetShown(fill ~= nil)
                if fill and fill > 0 and fc then
                    c.fill:SetHeight(SLOT * math.min(fill, 1))
                    c.fill:SetColorTexture(fc[1], fc[2], fc[3])
                    c.fill:Show()
                elseif fill == 0 and fc then
                    c.fill:SetHeight(SLOT)
                    c.fill:SetColorTexture(fc[1] * 0.45, fc[2] * 0.45, fc[3] * 0.45)
                    c.fill:Show()
                else
                    c.fill:Hide()
                end
                c.arrow:SetShown(s.upgrade and true or false)
                c.tip, c.guid = s.tip, guid
                c.barFill, c.barColor = fill, fc
                -- dimmed: a green slot, and a slot with no bar
                c:SetAlpha(Alpha(fill == nil or Green(fc)))
                c:Show()
            else
                c:Hide()
            end
        end
        d:Show()
        Need("doll", DOLL_H + 4)
    else
        d:Hide()
        d.figure:Hide()
    end

    -- The quests: the entries, a section's status when the list isn't here
    local why = content and QuestEntries(col, guid) or nil
    local moved, sections = col.moved, col.sections
    local first = col.drewQuests == nil
    col.questLines:Begin()
    for _, sec in ipairs(SECTIONS) do
        local list = content and not why and col.quests[sec] or nil
        local y = 0
        local n = list and #list or 0
        local drawn = col.lines[sec]
        for k = #drawn, 1, -1 do drawn[k] = nil end
        for k = 1, n do
            local e = list[k]
            local q = col.questLines:Use(e.id)
            drawn[k] = q
            q:ClearAllPoints()
            q:SetPoint("TOPLEFT", BAND[sec].frame, "TOPLEFT", col.x, -(4 + y))
            q.text:SetText(LineText(e))
            local c = e.sec == "turnedIn" and WHITE
                or PR.QUEST_COLOR[PR.QuestDifficulty(e.level, PR.Get(guid, "game.level")) or ""] or WHITE
            q.text:SetTextColor(c[1], c[2], c[3])
            q.guid, q.quest, q.questLevel, q.questColor, q.sec = guid, e.id, e.level, c, sec
            q.textW = math.min(q.text:GetStringWidth() or 0, CELL_W)
            local h = math.max(LINE_H, H(q.text))
            q:SetHeight(h)
            q.y = y + 4
            q.mid = y + 4 + math.min(h, LINE_H) / 2
            q:Show()
            -- a quest that moved to another section while the panel was open: lit
            if not first and sections[e.id] and sections[e.id] ~= sec then moved[e.id] = now end
            y = y + h
        end
        local status = col.status[sec]
        if content and why and sec == "turnedIn" then
            status:SetText(why); status:Show(); y = H(status)
        else
            status:Hide()
        end
        Need(sec, y + 6)
    end
    col.questLines:End()
    for id in pairs(sections) do sections[id] = nil end
    if content and not why then
        for _, sec in ipairs(SECTIONS) do
            for _, e in ipairs(col.quests[sec]) do sections[e.id] = sections[e.id] or sec end
        end
        col.drewQuests = true
    end
    col.need = col.need or {}
    for band in pairs(col.need) do col.need[band] = 0 end
    for band, h in pairs(need) do col.need[band] = h end
    col.content = content
end

---------------------------------------------------------------------------
-- Placing the bands, the chains, the dimming of quests
---------------------------------------------------------------------------
local nCols = 0
local bandTop = {}
local function Layout()
    local y = 0
    for _, b in ipairs(BANDS) do
        local h = 0
        for i = 1, nCols do
            local n = columns[i].need and columns[i].need[b.id] or 0
            if n > h then h = n end
        end
        if b.key then h = math.max(h + 7, H(b.label) + 12)
        elseif b.cat then h = H(b.label) + 16
        elseif b.head then h = math.max(h, 1) + 2 end
        bandTop[b.id] = y
        b.frame:ClearAllPoints()
        b.frame:SetPoint("TOPLEFT", f.body, "TOPLEFT", 0, -y)
        b.height = h
        if b.stripeTex then
            b.stripeTex:ClearAllPoints()
            b.stripeTex:SetPoint("TOPLEFT", f.body, "TOPLEFT", 0, -y)
            b.stripeTex:SetSize(COL0 + nCols * COL_W, h)
        end
        if b.line then
            b.line:ClearAllPoints()
            b.line:SetPoint("LEFT", b.label, "RIGHT", 8, 0)
            b.line:SetWidth(math.max(10, COL0 + nCols * COL_W - KEY_X - (b.label:GetStringWidth() or 0) - 8))
        end
        y = y + h + (b.gapAfter or 0)
    end
    local w, h = COL0 + nCols * COL_W, y
    f.body:SetSize(w, h)
    f:SetSize(w + 2 * PAD, TOP + h + PAD)
    f.height = TOP + h + PAD
    -- the readiness phrase's hover over its words alone
    for i = 1, nCols do
        local st = columns[i].head.state
        if st.hoverW then st:SetWidth(math.max(1, st.hoverW)) end
        st:ClearAllPoints()
        st:SetPoint("TOP", BAND.state.frame, "TOPLEFT", columns[i].x + CELL_W / 2, 0)
        st.text:ClearAllPoints()
        st.text:SetPoint("TOP", st, "TOP", 0, 0)
    end
end

-- The chains: from a quest's line in one column to the same quest in the next column that has it, curved; dotted where
-- it passes behind a column that doesn't; in the colour of the quest on the left; dimmed when fine
local linePool, usedLines = {}, 0
local function Segment(x1, y1, x2, y2, c, a)
    usedLines = usedLines + 1
    local l = linePool[usedLines]
    if not l then l = f.chains:CreateLine(nil, "ARTWORK"); linePool[usedLines] = l end
    l:SetThickness(1)
    l:SetColorTexture(c[1], c[2], c[3], a)
    l:SetStartPoint("TOPLEFT", f.body, x1, -y1)
    l:SetEndPoint("TOPLEFT", f.body, x2, -y2)
    l:Show()
end
local function Curve(x1, y1, x2, y2, c, a, dotted)
    local n = dotted and 16 or 8
    local px, py = x1, y1
    for k = 1, n do
        local t = k / n
        local s = t * t * (3 - 2 * t)
        local x, y = x1 + (x2 - x1) * t, y1 + (y2 - y1) * s
        if not dotted or k % 2 == 1 then Segment(px, py, x, y, c, a) end
        px, py = x, y
    end
end
local where = {}             -- [quest ID] = { [column] = its line } while the chains are drawn
local guids = {}
local function DrawChains()
    usedLines = 0
    for id in pairs(where) do for k in pairs(where[id]) do where[id][k] = nil end end
    for i = 1, nCols do
        local col = columns[i]
        if col.content then
            for _, sec in ipairs(SECTIONS) do
                for _, q in ipairs(col.lines[sec]) do
                    if q:IsShown() and q.quest then
                        local w = where[q.quest]
                        if not w then w = {}; where[q.quest] = w end
                        w[i] = q
                    end
                end
            end
        end
    end
    local chains = PR.QuestChains(guids)
    for id, w in pairs(where) do
        local c = chains.quests[id]
        local fine = c and c.fine or false
        local prev, prevI
        for i = 1, nCols do
            local q = w[i]
            if q then
                q:SetAlpha(Alpha(fine))
                if prev then
                    local x1 = columns[prevI].x + prev.textW + 3
                    local x2 = columns[i].x - 3
                    local y1 = bandTop[prev.sec or ""] or 0
                    local y2 = bandTop[q.sec or ""] or 0
                    Curve(x1, y1 + prev.mid, x2, y2 + q.mid, prev.questColor or WHITE, fine and dimOn and 0.25 or 0.8,
                          i - prevI > 1)
                end
                prev, prevI = q, i
            end
        end
    end
    for k = usedLines + 1, #linePool do linePool[k]:Hide() end
end

---------------------------------------------------------------------------
-- The window's look: twice a second, only what changed
---------------------------------------------------------------------------
-- The players in the order of the game's party frames (game.frameOrder, Roster.lua), you alone when solo
local order = {}
local function ByFrame(a, b)
    local x, y = PR.Get(a, "game.frameOrder") or 99, PR.Get(b, "game.frameOrder") or 99
    if x ~= y then return x < y end
    return a < b
end
local function Players()
    for k = #order, 1, -1 do order[k] = nil end
    for guid in PR.EachPlayer() do
        if PR.Get(guid, "game.unit") then order[#order + 1] = guid end
    end
    table.sort(order, ByFrame)
    for k = #order, MAX_COLUMNS + 1, -1 do order[k] = nil end
    return order
end

local function ColumnStamp(guid)
    local _, minutes = PR.OfflineText(guid)
    return PR.PlayerStamp(guid) * 1000 + (minutes or 0)
end
f.redraws, f.columnDraws = 0, 0
local panel = {}
-- A column whose player left: hidden, its quest lines and Others released, back to the pool for the next player
local function ReleaseColumn(col)
    for _, c in pairs(col.head) do c:Hide() end
    for _, c in ipairs({ col.addons, col.fps, col.ms, col.unspent, col.spells, col.weapons, col.bags, col.condition,
                         col.doll }) do c:Hide() end
    for _, c in ipairs(col.food) do c:Hide() end
    for _, t in ipairs(col.seps) do t:Hide() end
    col.questLines:Clear()
    col.otherList:Clear()
    for _, sec in ipairs(SECTIONS) do
        for k = #col.lines[sec], 1, -1 do col.lines[sec][k] = nil end
        col.status[sec]:Hide()
    end
    for k = #col.others, 1, -1 do col.others[k] = nil end
    col.guid, col.content, col.stamp, col.x, col.drewQuests = nil, nil, nil, nil, nil
    for id in pairs(col.moved) do col.moved[id] = nil end
    for id in pairs(col.sections) do col.sections[id] = nil end
end
local colList = Motion.List(f, "", NewColumn, ReleaseColumn)
f.columnList = colList
local function Redraw(force)
    local list = Players()
    local tabsAt, settingsAt, requiredAt, count = PR.DetailsTabsStamp(), PR.settingsStamp, PR.requiredStamp, #list
    if tabsAt ~= panel[1] or settingsAt ~= panel[2] or requiredAt ~= panel[3] or count ~= panel[4] then force = true end
    panel[1], panel[2], panel[3], panel[4] = tabsAt, settingsAt, requiredAt, count
    dimOn = PR.Setting("dimFine") and true or false
    local changed = false
    local before = nCols
    nCols = #list
    for i = 1, #guids do guids[i] = nil end
    for i = #columns, 1, -1 do columns[i] = nil end
    local now = GetTime()
    colList:Begin()
    for i, guid in ipairs(list) do
        guids[i] = guid
        local col = colList:Use(guid)
        columns[i] = col
        local moved = PlaceColumn(col, i)
        local s = ColumnStamp(guid)
        if force or moved or col.guid ~= guid or col.stamp ~= s then
            Snapshot(col, guid)
            DrawColumn(col, now)
            col.stamp = s
            changed = true
            f.columnDraws = f.columnDraws + 1
        end
    end
    -- the details panel's own model back as it was: the model is one pooled table
    if changed then
        local dp = PR.detailsPanel
        if dp and dp:IsShown() and dp.guid then PR.DetailsPanelModel(dp.guid) end
    end
    colList:End()
    if changed or before ~= nCols then
        Layout()
        DrawChains()
        f.redraws = f.redraws + 1
    end
end

-- The outline of what a click opened, and the light of quests that moved: looked at on every tick (and every frame
-- while a light fades)
local function Lights()
    local now = GetTime()
    local lighting = false
    for i = 1, nCols do
        local col = columns[i]
        for _, c in ipairs({ col.unspent, col.bags }) do
            local on = c:IsShown() and c.selected ~= nil and c.guid ~= nil and c.selected(c.guid) or false
            if on then
                local o = Outline(c)
                if not o:IsShown() then o:Show() end
            elseif c.sel and c.sel:IsShown() then c.sel:Hide() end
        end
        for _, sec in ipairs(SECTIONS) do
            for _, q in ipairs(col.lines[sec]) do
                local at = q:IsShown() and q.quest and col.moved[q.quest]
                local age = at and now - at
                if age and age < HIGHLIGHT + FADE then
                    q.glow:SetAlpha(age <= HIGHLIGHT and 1 or 1 - (age - HIGHLIGHT) / FADE)
                    if not q.glow:IsShown() then q.glow:Show() end
                    q.lit = true
                    lighting = true
                elseif q.lit then
                    q.glow:Hide()
                    q.lit = nil
                    if at then col.moved[q.quest] = nil end
                end
            end
        end
    end
    f.lighting = lighting
end

-- A tooltip of ours still open: filled again when what it shows changed (a row fetched on hover arrived)
local function CheckTip()
    local owner = GameTooltip and GameTooltip:IsShown() and GameTooltip:GetOwner()
    if not (owner and owner.allsetPanel == f and owner:IsShown() and owner.guid) then return end
    if owner.tip ~= nil then
        local a, b = PR.DetailsTipStamp(owner.tip, owner.guid)
        if a ~= owner.stampA or b ~= owner.stampB then TipEnter(owner) end
    end
end

-- Tell the watch what it shows (Watch.lua): every player in it, their Bags rows' and quests' lists, the bag and talent
-- windows opened from it
local showing = {}
function f.ReportShowing(now)
    local open = f:IsShown()
    showing.bagList = open or nil
    showing.questList = open or nil
    showing.talents = open and PR.TalentWindowShows(f) or nil
    showing.bagContents = open and PR.bagWindow ~= nil and PR.bagWindow:IsShown() and PR.bagWindow.host == f or nil
    PR.Showing("party", open and guids or nil, showing, open and f:IsMouseOver() or false, now)
end

-- The game's view of every player read into the cache first (zone, level, items' names, quest titles), the lists asked for
local function Update()
    for _, guid in ipairs(Players()) do
        PR.RefreshMember(guid)
        PR.RefreshQuestTitles(guid)
        PR.AskOnDemand(guid, "questList")
        PR.AskOnDemand(guid, "bagList")
    end
end

function f.Tick()
    if not f:IsShown() then return end
    Update()
    Redraw(false)
    Lights()
    CheckTip()
    f.ReportShowing()
    PR.RefreshBagWindow()
    PR.RefreshTalentWindow()
end
-- Always redrawn: opening, the checkbox, a click
function f.Refresh()
    if not f:IsShown() then return end
    Update()
    Redraw(true)
    Lights()
end
PR.RefreshPartyPanel = f.Tick

local acc = 0
f:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (elapsed or 0)
    if acc >= 0.5 then acc = 0; f.Tick()
    elseif f.lighting then Lights() end            -- a moved quest's light fades between the ticks
end)

-- "Dim what's fine": a box with a check mark, its label beside it, top left (Holger, 9 Dec 2026: on by default)
do
    local b = CreateFrame("Button", nil, f.cellLayer, BackdropTemplateMixin and "BackdropTemplate" or nil)
    b:SetSize(18, 18)
    b:SetPoint("TOPLEFT", BAND.name.frame, "TOPLEFT", KEY_X - 2, -2)
    if b.SetBackdrop then
        b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        b:SetBackdropColor(0.06, 0.05, 0.04, 1)
        b:SetBackdropBorderColor(0.62, 0.52, 0.30, 1)
    end
    b.check = {}
    for k, pts in ipairs({ { 4, -9, 7, -13 }, { 7, -13, 14, -4 } }) do
        local l = b:CreateLine(nil, "OVERLAY")
        l:SetThickness(2)
        l:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
        l:SetStartPoint("TOPLEFT", b, pts[1], pts[2])
        l:SetEndPoint("TOPLEFT", b, pts[3], pts[4])
        b.check[k] = l
    end
    b.label = Text(b, "GameFontNormalSmall", KEY_W - 24)
    b.label:SetPoint("TOPLEFT", b, "TOPRIGHT", 4, -3)
    b.label:SetText("Dim what's fine")
    function b.Paint()
        local on = PR.Setting("dimFine") and true or false
        for _, l in ipairs(b.check) do l:SetShown(on) end
    end
    PR.Mouse(b, { click = function()
                      PR.SetSetting("dimFine", not PR.Setting("dimFine"))
                      b.Paint()
                      f.Refresh()
                  end,
                  does = "toggle", tip = function() return false end,
                  state = function() return PR.Setting("dimFine") and true or false end,
                  name = function() return "Dim what's fine" end })
    f.dim = b
end

-- The quest line's tooltip (Holger's pick A, 9 Dec 2026, round 15): "[15] Elmore's Task" in its colour, then every player
-- in column order with their state for that quest: "Turned in 4 min ago", "Ready to turn in", "Open", "Not in quest
-- log"; a player whose list isn't known says why ("No AllSet", "Offline for 12 min", "Checking...")
function PR.PartyQuestTooltip(id, level, color)
    local T = GameTooltip
    local title
    for i = 1, nCols do
        local titles = PR.Get(columns[i].guid, "game.questTitles")
        title = title or (titles and titles[id])
    end
    local c = color or WHITE
    T:SetText((level and ("[" .. level .. "] ") or "") .. (title or ("Quest " .. id)), c[1], c[2], c[3])
    for i = 1, nCols do
        local col = columns[i]
        local guid = col.guid
        local state
        if col.stateText then state = col.stateText
        else
            local row = PR.Row(guid, "questList")
            if not (type(row) == "table" and row.known) then
                state = row and PR.NOT_GIVEN or (PR.ROW_STATUS[PR.RowStatus(guid, "questList")] or "Unknown")
            else
                state = "Not in quest log"
                for _, q in ipairs(row.turnedIn) do
                    if q.id == id then state = "Turned in " .. PR.QuestAgo(q.at); break end
                end
                if state == "Not in quest log" then
                    for _, q in ipairs(row.ready) do if q.id == id then state = "Ready to turn in"; break end end
                end
                if state == "Not in quest log" then
                    for _, q in ipairs(row.open) do if q.id == id then state = "Open"; break end end
                end
            end
        end
        local grey = state == "Not in quest log" or col.stateText ~= nil
        local v = grey and 0.62 or 1
        T:AddDoubleLine(col.name or "Unknown", state, 1, 1, 1, v, v, v)
    end
end

-- Opens where it was last dragged to; until then below and left of what was clicked (the minimap button)
function PR.ShowPartyPanel(anchor)
    PR.Call("RefreshSelf")
    f:ClearAllPoints()
    local pos = PR.Setting("partyPanelPos")
    if pos then f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.x, pos.y)
    elseif anchor then f:SetPoint("TOPRIGHT", anchor, "BOTTOMLEFT", 0, 0)
    else f:SetPoint("CENTER") end
    f:Show()
    f.dim.Paint()
    panel[1] = nil
    f.Refresh()
    f.ReportShowing(true)
end
-- Closed: the windows opened from it close too, and the watch hears it at once (OnHide does the same for Esc and X)
function PR.HidePartyPanel()
    f:Hide()
    PR.HideWindowsOf(f)
    f.ReportShowing()
end
-- The minimap button's right-click: open or close
function PR.TogglePartyPanel(anchor)
    if f:IsShown() then PR.HidePartyPanel() else PR.ShowPartyPanel(anchor) end
end
f:HookScript("OnHide", function()
    f.ReportShowing()
    PR.HideWindowsOf(f)
end)
