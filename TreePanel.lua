-- AllSet: the window both panels are made of (the debug panel and the details panel). A collapsible tree in the
-- style of the game's Statistics tab: each category is a wide bar with its name in gold and a minus (open) or plus
-- (closed) on the right; each subcategory has the small plus/minus button on the left. Keys on the left, values
-- right-aligned. Clicking a category or subcategory opens or closes it, and what is closed stays closed (in AllSetDB,
-- by "Category" or "Category/Subcategory"). The categories flow, in order, into as few columns as it takes to fit the
-- screen's height, as many as the screen is wide; only a panel that still doesn't fit scrolls. Dragged anywhere, it
-- opens there from then on. Built from plain frames, so it doesn't depend on the game's own Statistics code.
-- It only formats: a model says what to show, and text is never cut short.
local _, ns = ...
local PR = ns.PR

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
        e[1], e[2], e[3], e[4], e[5], e[6], e[7], e[8], e[9], e[10], e[11] = k, v, nil, nil, nil, nil, nil, nil, nil, nil, nil
        e[12], e[13] = nil, nil
        return e
    end
    function p.L()
        usedL = usedL + 1
        local t = lists[usedL]
        if not t then t = {}; lists[usedL] = t end
        for i = #t, 1, -1 do t[i] = nil end
        t.name, t.rows, t.subs = nil, nil, nil
        return t
    end
    -- A row; returns it, so that p.Look can give it a status icon and a text colour
    function p.Add(rows, k, v)
        local e = p.E(k, v)
        rows[#rows + 1] = e
        return e
    end
    -- A row whose value is a bar: filled part of total, in color ({ r, g, b }), with text on it
    function p.Bar(rows, k, text, part, total, color)
        local e = p.Add(rows, k, text)
        e[3], e[4], e[5] = part, total, color
        return e
    end
    -- A row's status icon (a texture path, shown in the icon column) and its value's text colour ({ r, g, b })
    function p.Look(e, icon, color)
        e[6], e[7] = icon, color
        return e
    end
    -- A row whose value is a row of small bars side by side, one per thing (Durability: one per item), each filled
    -- part of total in color; p.Seg adds one. tip is handed to the panel's tooltip function when the mouse is on it.
    function p.Segments(rows, k)
        local e = p.Add(rows, k, "")
        e[8] = p.L()
        return e
    end
    function p.Seg(e, part, total, color, tip)
        local s = p.E(nil, nil)
        s[3], s[4], s[5], s[10] = part, total, color, tip
        e[8][#e[8] + 1] = s
        return s
    end
    -- A row that is the game's character window's equipment slots around the player's class crest (p.Cell adds one slot): the slot
    -- number, its icon (a file ID or path), border and corner text colours ({ r, g, b }), the corner text, dashed (a
    -- slot not usable yet), empty (the icon dimmed), what its tooltip shows, and a bar up its inner side: how full (0 to
    -- 1, nil for none) and its colour, and upgrade (Pawn's upgrade arrow in its top left corner)
    function p.Doll(rows)
        local e = p.Add(rows, "", "")
        e[11] = p.L()
        return e
    end
    function p.Cell(e, slot, icon, border, text, textColor, dashed, empty, tip, bar, barColor, upgrade)
        local c = p.E(slot, text)
        c[3], c[4], c[5], c[6], c[7], c[10] = icon, border, textColor, dashed, empty, tip
        c[8], c[9], c[12] = bar, barColor, upgrade or false
        e[11][#e[11] + 1] = c
        return c
    end
    -- A row that is one text across the key and value columns, no key: a list, "AllSet, Bagnon, Questie", wrapped
    -- only after its ", " (never inside a name, Holger, 4 Dec 2026); tip is what its tooltip shows
    function p.List(rows, text, tip)
        local e = p.Add(rows, "", text)
        e[9], e[13] = tip, true
        return e
    end
    -- What the tooltip of a row's key shows (handed to the panel's tooltip function)
    function p.KeyTip(e, tip) e[9] = tip; return e end
    function p.Grp(name, rows, subs)
        local g = p.L()
        g.name, g.rows, g.subs = name, rows, subs
        return g
    end
    function p.One(name, k, v)          -- a category with a single row
        local rows = p.L()
        p.Add(rows, k, v)
        return p.Grp(name, rows)
    end
    function p.Reuse() usedE, usedL = 0, 0 end
    return p
end

local PAD = 12
local COL_GAP = 16
local CAT_H, SUB_H = 24, 20                  -- the smallest heights of a category bar and a subcategory line
local GOLD = { 1, 0.82, 0 }
local WINDOW_TOP = 24                        -- the height of the title bar of the game's windows (ButtonFrameTemplate)

-- A new panel. o:
--   frameName     the global name of the frame ("AllSetDebugPanel")
--   headline      what follows the player's name in the headline (" (AllSet Debug Panel)")
--   posKey        where AllSetDB keeps where it was dragged to ("debugPos")
--   collapsedKey  where AllSetDB keeps what is closed ("debugCollapsed")
--   closedAtFirst categories closed until opened ({ Cache = true })
--   keyW, valueW  the widths of the key and value columns
--   fit           no scroll bar: the window grows to the tree's height (more columns first, as for any panel)
--   dollW, crestSize  the paper doll's width (300) and its class crest's size (128)
--   figureW           the width of the player's 3D character between the slots (none without)
--   iconW         the width of a column of status icons between them (none when not given)
--   model         function(guid, closed) -> { name, class, groups = { { name, rows = { { key, value } }, subs } } } or
--                 nil when the player isn't in the group any more; closed(path) says what is closed
--   refresh       what redraws it twice a second (f.Refresh when not given)
--   portrait      the header of the game's character windows: the player's round portrait over the top left corner,
--                 the name centred in gold, the model's sub1 and sub2 lines below it, a small "AllSet" at the bottom
--                 right, in the game's own window (ButtonFrameTemplate) when it has it; without it, the headline is
--                 the name and o.headline in class colour under a class stripe
--   plates        categories as the character window's stat groups (Holger, 3 Dec 2026): a header plate with the name
--                 centred, always open, nothing to click; gold keys, every other row on a faint stripe
--   tooltip       function(tip, guid) that fills GameTooltip for a segment or key the mouse is on (p.Seg, p.KeyTip;
--                 a bar row's KeyTip is on its bar too)
--   tipStamp      function(tip, guid) -> two values that change when that tooltip's content does: on every redraw
--                 while the mouse stays on it, the tooltip is filled again when they changed (a row fetched on hover)
--   click         function(tip, guid) for a left click on a row with a tooltip (its key, or its bar on a bar row)
--   selected      function(tip, guid) -> true for the row to show as open (a gold outline): what a click opened
-- Returns the frame, with f:Refresh(), f:ShowFor(guid, place) and f:Collapsed(path).
function PR.NewTreePanel(o)
    local ROW_X, SUB_X, KEY_W, VALUE_W = 30, 8, o.keyW, o.valueW
    local PLATE_X = 10                         -- where the keys start under a header plate
    local ICON_W, ICON = o.iconW or 0, 14
    local COL_W = (o.plates and PLATE_X or ROW_X) + KEY_W + 12 + ICON_W + VALUE_W + 8
    local WIDTH = COL_W + 2 * PAD
    local CLOSED_AT_FIRST = o.closedAtFirst or {}

    -- The details panel is a window of the game's own kind (Holger, 3 Dec 2026: like the Character and Reputation
    -- windows): ButtonFrameTemplate, its frame, dark brown background, title bar, portrait and close button. Without
    -- the template (C_XMLUtil doesn't know it), the panel's own dark frame.
    local window = o.portrait and C_XMLUtil and C_XMLUtil.GetTemplateInfo
                   and C_XMLUtil.GetTemplateInfo("ButtonFrameTemplate") and true or false
    local f = CreateFrame("Frame", o.frameName, UIParent,
                          window and "ButtonFrameTemplate" or (BackdropTemplateMixin and "BackdropTemplate" or nil))
    f.window = window
    if window and ButtonFrameTemplate_HideButtonBar then ButtonFrameTemplate_HideButtonBar(f) end
    f:SetSize(WIDTH, 200)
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
    tinsert(UISpecialFrames, o.frameName)     -- Esc closes it
    -- Drag it anywhere by its title or background; where it was left is saved (its top left corner) and it opens
    -- there from then on, for every player.
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local left, top = self:GetLeft(), self:GetTop()
        if not (left and top) then return end
        PR.db = PR.db or {}
        PR.db[o.posKey] = { x = math.floor(left + 0.5), y = math.floor(top + 0.5) }
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", PR.db[o.posKey].x, PR.db[o.posKey].y)
    end)

    f.stripe = f:CreateTexture(nil, "ARTWORK")
    f.stripe:SetPoint("TOPLEFT", 4, -4); f.stripe:SetPoint("TOPRIGHT", -4, -4); f.stripe:SetHeight(3)
    if window and f.CloseButton then
        f.close = f.CloseButton
    else
        f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        f.close:SetPoint("TOPRIGHT", 2, 2)
    end

    local function Text(parent, font, width, justify)
        local fs = parent:CreateFontString(nil, "OVERLAY", font)
        fs:SetWidth(width)
        fs:SetJustifyH(justify or "LEFT")
        fs:SetJustifyV("TOP")
        fs:SetWordWrap(true)
        if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(false) end   -- wrap between words only, never inside one
        return fs
    end

    local INNER = COL_W
    -- One headline: the player and the window, "Thorlas Verringtan (AllSet Debug Panel)", in the player's class colour
    f.title = Text(f, "GameFontNormalLarge", INNER - 24)
    f.title:SetPoint("TOPLEFT", PAD, -PAD - 4)
    -- Or the character window's header: portrait, name, then the two lines below it, centred
    local PORTRAIT, PORTRAIT_OUT, BOTTOM = 64, 12, PAD
    if o.portrait then
        f.stripe:Hide()
        local MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
        local function Round(layer, size, sub)
            local t = f:CreateTexture(nil, layer, nil, sub)
            t:SetSize(size, size)
            t:SetPoint("CENTER", f, "TOPLEFT", PORTRAIT / 2 - PORTRAIT_OUT, PORTRAIT_OUT - PORTRAIT / 2)
            local m = f:CreateMaskTexture()
            m:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            m:SetAllPoints(t)
            t:AddMaskTexture(m)
            return t
        end
        local own = window and (f.PortraitContainer and f.PortraitContainer.portrait or rawget(f, "portrait"))
        if own then
            f.portrait = own                    -- the template's: round, in its gold ring over the corner
        else
            f.ring = Round("ARTWORK", PORTRAIT, 1)               -- a gold ring: a gold disc behind the portrait
            f.ring:SetColorTexture(0.62, 0.52, 0.30)
            f.portrait = Round("ARTWORK", PORTRAIT - 6, 2)
        end
        f.title:ClearAllPoints()
        f.title:SetJustifyH("CENTER")
        local MID_W = WIDTH - 2 * (PORTRAIT - PORTRAIT_OUT + 4)   -- centred, clear of the portrait on both sides
        f.title:SetWidth(MID_W)
        f.sub1 = Text(f, "GameFontHighlight", MID_W, "CENTER")
        if window then                          -- the name in the title bar, the two lines below it
            -- on a layer above the template's frame, whose title bar art covers the window's own text (found in game)
            f.titleLayer = CreateFrame("Frame", nil, f)
            f.titleLayer:SetAllPoints()
            f.titleLayer:SetFrameLevel(f:GetFrameLevel() + 20)
            f.title:SetParent(f.titleLayer)
            f.title:SetFontObject(GameFontNormal)
            f.title:SetPoint("TOP", f, "TOP", 0, -5)
            f.sub1:SetPoint("TOP", f, "TOP", 0, -WINDOW_TOP - 6)
        else
            f.title:SetPoint("TOP", f, "TOP", 0, -PAD - 2)
            f.sub1:SetPoint("TOP", f.title, "BOTTOM", 0, -3)
        end
        f.sub2 = Text(f, "GameFontDisable", MID_W, "CENTER")
        f.sub2:SetPoint("TOP", f.sub1, "BOTTOM", 0, -2)
    end

    -- The tree sits below the header, in a scroll frame for a screen too small for it
    -- (fit: no scroll bar, the window is as tall as the tree; Holger, 3 Dec 2026, the details panel)
    f.scroll = CreateFrame("ScrollFrame", nil, f, not o.fit and "UIPanelScrollFrameTemplate" or nil)
    f.content = CreateFrame("Frame", nil, f.scroll)
    f.content:SetWidth(INNER)
    f.scroll:SetScrollChild(f.content)

    local cats, subs, lines = {}, {}, {}
    f.cats, f.subs, f.lines = cats, subs, lines
    f.drawn = {}        -- what the last redraw showed, in order: { kind = "cat" | "sub" | "row", obj, path, collapsed }
    f.drawnCount = 0

    local function Collapsed(path)
        if o.plates then return false end
        local c = PR.db and PR.db[o.collapsedKey]
        local v = c and c[path]
        if v == nil then return CLOSED_AT_FIRST[path] or false end
        return v
    end
    function f.Collapsed(_, path) return Collapsed(path) end

    local Draw
    local function Toggle(button)
        PR.db = PR.db or {}
        PR.db[o.collapsedKey] = PR.db[o.collapsedKey] or {}
        local closed = not Collapsed(button.path)
        if closed == (CLOSED_AT_FIRST[button.path] or false) then closed = nil end   -- back to how it starts: nothing saved
        PR.db[o.collapsedKey][button.path] = closed
        if f.model then Draw(f.model) end
    end

    -- A category: a wide bar, gold name, minus or plus on the right; or (o.plates) the character window's header plate,
    -- the name centred, nothing to click (the game's atlas when it has it, a plate drawn like it when it doesn't)
    local PLATE, STRIPE = "UI-Character-Info-Title", "UI-Character-Info-Line-Bounce"
    local function Atlas(name) return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) and true end
    local function Plate(i)
        if not cats[i] then
            local b = CreateFrame("Frame", nil, f.content, BackdropTemplateMixin and "BackdropTemplate" or nil)
            b:SetWidth(INNER)
            if Atlas(PLATE) then
                b.plate = b:CreateTexture(nil, "BACKGROUND")
                b.plate:SetAtlas(PLATE)
                b.plate:SetAllPoints()
            elseif b.SetBackdrop then
                b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 2 })
                b:SetBackdropColor(0.17, 0.13, 0.08, 0.98)
                b:SetBackdropBorderColor(0.43, 0.34, 0.20, 1)
            end
            b.label = Text(b, "GameFontHighlight", INNER - 44, "CENTER")
            b.label:SetPoint("CENTER", 0, 0)
            b.minus = b:CreateTexture(nil, "OVERLAY"); b.minus:Hide()
            b.plus = b:CreateTexture(nil, "OVERLAY"); b.plus:Hide()
            cats[i] = b
        end
        return cats[i]
    end
    local function Cat(i)
        if o.plates then return Plate(i) end
        if not cats[i] then
            local b = CreateFrame("Button", nil, f.content, BackdropTemplateMixin and "BackdropTemplate" or nil)
            b:SetWidth(INNER)
            if b.SetBackdrop then
                b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
                b:SetBackdropColor(0.20, 0.15, 0.08, 0.95)
                b:SetBackdropBorderColor(0.55, 0.45, 0.25, 1)
            end
            if b.SetHighlightTexture then b:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD") end
            b.label = Text(b, "GameFontNormal", INNER - 44)
            b.label:SetPoint("LEFT", 10, 0)
            b.minus = b:CreateTexture(nil, "OVERLAY")
            b.minus:SetSize(14, 3); b.minus:SetPoint("RIGHT", -12, 0); b.minus:SetColorTexture(GOLD[1], GOLD[2], GOLD[3])
            b.plus = b:CreateTexture(nil, "OVERLAY")              -- the upright stroke that turns the minus into a plus
            b.plus:SetSize(3, 14); b.plus:SetPoint("CENTER", b.minus, "CENTER", 0, 0)
            b.plus:SetColorTexture(GOLD[1], GOLD[2], GOLD[3])
            b:SetScript("OnClick", Toggle)
            cats[i] = b
        end
        return cats[i]
    end

    -- A subcategory: the small plus/minus button, then the name
    local function Sub(i)
        if not subs[i] then
            local b = CreateFrame("Button", nil, f.content)
            b:SetWidth(INNER - SUB_X)
            b.icon = b:CreateTexture(nil, "ARTWORK")
            b.icon:SetSize(16, 16); b.icon:SetPoint("LEFT", 0, 0)
            b.label = Text(b, "GameFontHighlight", INNER - ROW_X)
            b.label:SetPoint("LEFT", b, "LEFT", ROW_X - SUB_X, 0)
            if b.SetHighlightTexture then b:SetHighlightTexture("Interface\\Buttons\\UI-PlusButton-Hilight", "ADD") end
            b:SetScript("OnClick", Toggle)
            subs[i] = b
        end
        return subs[i]
    end

    local function Line(i)
        if not lines[i] then
            lines[i] = { key = Text(f.content, o.plates and "GameFontNormalSmall" or "GameFontHighlightSmall", KEY_W),
                         value = Text(f.content, "GameFontHighlightSmall", VALUE_W, "RIGHT") }
            if o.plates then                    -- the faint stripe behind every other row
                local t = f.content:CreateTexture(nil, "BACKGROUND")
                if Atlas(STRIPE) then t:SetAtlas(STRIPE); t:SetAlpha(0.3) else t:SetColorTexture(1, 1, 1, 0.05) end
                t:Hide()
                lines[i].stripe = t
            end
        end
        return lines[i]
    end

    -- Tooltips: the game's GameTooltip, filled by o.tooltip with what the model handed over (self.tip)
    local function TipEnter(self)
        if not (o.tooltip and self.tip ~= nil and GameTooltip) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if o.tipStamp then self.stampA, self.stampB = o.tipStamp(self.tip, f.guid) end
        o.tooltip(self.tip, f.guid)
        GameTooltip:Show()
    end
    f.TipEnter = TipEnter
    local function TipLeave() if GameTooltip then GameTooltip:Hide() end end
    -- A left click on a row with a tooltip: handed to o.click with what the model handed over
    local function RowClick(self, button)
        if not (o.click and self.tip ~= nil and (button == nil or button == "LeftButton")) then return end
        o.click(self.tip, f.guid)
        if GameTooltip and GameTooltip:IsShown() and GameTooltip:GetOwner() == self then TipEnter(self) end   -- what it says now
    end
    f.RowClick = RowClick

    -- A value shown as a bar, as low as a row of text: the unit frames' health bar fill on a dark track with a thin
    -- dark border, the text centred on it. Made the first time a row needs one.
    local BAR_H = 14
    -- The fill of the modern unit frames (Dragonflight and later): the white "-Status" atlas the game tints, its
    -- gradient running from darker on the left to lighter on the right. The old UI-StatusBar texture (a bright top
    -- highlight) only when the game doesn't have the atlas.
    local MODERN_BAR = "UI-HUD-UnitFrame-Player-PortraitOff-Bar-Health-Status"
    local function BarTexture()
        if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(MODERN_BAR) then return MODERN_BAR end
        return "Interface\\TargetingFrame\\UI-StatusBar"
    end
    local function Bar(l)
        if not l.bar then
            local b = CreateFrame("StatusBar", nil, f.content, BackdropTemplateMixin and "BackdropTemplate" or nil)
            b:SetSize(VALUE_W, BAR_H)
            b:SetStatusBarTexture(BarTexture())
            if b.SetBackdrop then
                b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
                b:SetBackdropColor(0, 0, 0, 0.6)
                b:SetBackdropBorderColor(0, 0, 0, 1)
            end
            b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            local file, size = b.text:GetFont()       -- outlined: readable over the fill's bright edge (found in game)
            if file then b.text:SetFont(file, size, "OUTLINE") end
            b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
            b:EnableMouse(true)                          -- the row's tooltip (p.KeyTip), when it has one
            b:SetScript("OnEnter", TipEnter)
            b:SetScript("OnLeave", TipLeave)
            b:SetScript("OnMouseUp", RowClick)
            b.allsetPanel = f
            l.bar = b
        end
        return l.bar
    end


    -- A row's segments: small bars made the first time a row needs that many, each with its own tooltip
    local SEG_GAP = 2
    local function Seg(l, i)
        l.segs = l.segs or {}
        if not l.segs[i] then
            local b = CreateFrame("StatusBar", nil, f.content, BackdropTemplateMixin and "BackdropTemplate" or nil)
            b:SetHeight(BAR_H)
            b:SetStatusBarTexture(BarTexture())
            if b.SetBackdrop then
                b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
                b:SetBackdropColor(0, 0, 0, 0.6)
                b:SetBackdropBorderColor(0, 0, 0, 1)
            end
            b:EnableMouse(true)
            b:SetScript("OnEnter", TipEnter)
            b:SetScript("OnLeave", TipLeave)
            l.segs[i] = b
        end
        return l.segs[i]
    end
    -- An invisible frame over a key, for its tooltip
    local function KeyHover(l)
        if not l.keyHover then
            local h = CreateFrame("Frame", nil, f.content)
            h:EnableMouse(true)
            h:SetScript("OnEnter", TipEnter)
            h:SetScript("OnLeave", TipLeave)
            h:SetScript("OnMouseUp", RowClick)
            h.allsetPanel = f
            l.keyHover = h
        end
        return l.keyHover
    end

    -- The equipment slots as the game's character window places them and draws them (Holger, 3 Dec 2026: the game's
    -- own slot frames), around the class crest: left, right, then the weapons centred below. The sizes are the game's
    -- (PaperDollFrame.xml): 37 px item buttons 4 px apart, the weapons 5 px apart (6 here since
    -- 4 Dec 2026, Holger: room for their wear & tear bar 1 px wider, like the others), each in its frame from
    -- Char-Paperdoll-Parts (left 49 x 44, right 50 x 44, the weapons 42 x 53 with end pieces left and right).
    local CELL, CELL_GAP, WEAPON_GAP, FIG_SIZE = 37, 4, 6, o.crestSize or 128
    local CIRCLES = "Interface\\TargetingFrame\\UI-Classes-Circles"
    local DOLL_W = o.dollW or 300
    local WEAPONS_Y = 8 * (CELL + CELL_GAP) + 8   -- clear of the left and right frames: a weapon's frame starts 8 px above it
    local DOLL_H = WEAPONS_Y + CELL + 8
    local FIG_Y = (8 * (CELL + CELL_GAP) - CELL_GAP) / 2     -- the middle of the two columns
    local DOLL_LEFT, DOLL_RIGHT, DOLL_BOTTOM = { 1, 2, 3, 15, 5, 4, 19, 9 }, { 10, 6, 7, 8, 11, 12, 13, 14 }, { 16, 17, 18 }
    local CELL_AT, CELL_SIDE = {}, {}
    for i, slot in ipairs(DOLL_LEFT) do CELL_AT[slot], CELL_SIDE[slot] = { 0, (i - 1) * (CELL + CELL_GAP) }, "left" end
    for i, slot in ipairs(DOLL_RIGHT) do
        CELL_AT[slot], CELL_SIDE[slot] = { DOLL_W - CELL, (i - 1) * (CELL + CELL_GAP) }, "right"
    end
    local bottomX = math.floor((DOLL_W - (3 * CELL + 2 * WEAPON_GAP)) / 2)
    for i, slot in ipairs(DOLL_BOTTOM) do
        CELL_AT[slot], CELL_SIDE[slot] = { bottomX + (i - 1) * (CELL + WEAPON_GAP), WEAPONS_Y }, "bottom"
    end
    PR.DOLL_CELL_AT = CELL_AT
    -- Each slot's frame is the one the game's own character window draws around that slot (Holger, 3 Dec 2026: Forever's
    -- are bronze with gold studs, not the grey stone of the retail texture AllSet drew before, found in game): its
    -- background textures are read from the game's slot button (file or atlas, part, colour, size, place) the first
    -- time the slot is drawn, and drawn the same around AllSet's slot. Without the game's slot button
    -- the frames of the retail character window (CharacterFrame.xml): Char-Paperdoll-Parts, left 49 x 44, right
    -- 50 x 44, the weapons 42 x 53 with end pieces left and right
    local PARTS = "Interface\\CharacterFrame\\Char-Paperdoll-Parts"
    local function Part(w, h, point, x, y, l, r, t, b, rel, relPoint, sub)
        return { file = PARTS, w = w, h = h, layer = "BACKGROUND", sub = sub or -1, tc = { l, t, l, b, r, t, r, b },
                 points = { { point, rel or 0, relPoint or point, x, y } } }
    end
    local LEFT_FRAME = Part(49, 44, "TOPLEFT", -4, 0, 0.20703125, 0.39843750, 0.59375000, 0.93750000)
    local RIGHT_FRAME = Part(50, 44, "TOPRIGHT", 4, 0, 0.00390625, 0.19921875, 0.59375000, 0.93750000)
    local BOTTOM_FRAME = Part(42, 53, "TOPLEFT", -4, 8, 0.67187500, 0.83593750, 0.00781250, 0.42187500)
    local SLOT_FRAME = {
        left = { LEFT_FRAME }, right = { RIGHT_FRAME },
        [16] = { BOTTOM_FRAME, Part(6, 54, "TOPRIGHT", 0, 0, 0.70703125, 0.73046875, 0.43750000, 0.85937500, 1, "TOPLEFT", 0) },
        [17] = { BOTTOM_FRAME },
        [18] = { BOTTOM_FRAME, Part(7, 54, "TOPLEFT", 0, 0, 0.67187500, 0.69921875, 0.43750000, 0.85937500, 1, "TOPRIGHT", 0) },
    }
    PR.SLOT_FRAME = SLOT_FRAME
    local GAME_SLOT = { "CharacterHeadSlot", "CharacterNeckSlot", "CharacterShoulderSlot", "CharacterShirtSlot",
                        "CharacterChestSlot", "CharacterWaistSlot", "CharacterLegsSlot", "CharacterFeetSlot",
                        "CharacterWristSlot", "CharacterHandsSlot", "CharacterFinger0Slot", "CharacterFinger1Slot",
                        "CharacterTrinket0Slot", "CharacterTrinket1Slot", "CharacterBackSlot", "CharacterMainHandSlot",
                        "CharacterSecondaryHandSlot", "CharacterRangedSlot", "CharacterTabardSlot" }
    PR.GAME_SLOT = GAME_SLOT
    -- The game's frame around one slot: the background textures of its slot button and of the button's BorderFrame
    -- (Forever, Blizzard_UIPanels_Game/Camelot/PaperDollFrame.xml, read 4 Dec 2026: PaperDollItemSlotButtonTemplate
    -- draws its frame, the atlas UI-Character-Info-GearSlot at its own size, on a 1 x 1 child frame BorderFrame
    -- centred on the button, not on the button itself; 0.75 to 0.90-alpha read only the button and so drew the grey
    -- retail frames), each with its points on the button or on another of them (index); a point on BorderFrame is
    -- moved onto the button's centre. nil when the game has no such button or draws nothing behind it
    local SIGN = { LEFT = -1, RIGHT = 1, TOP = 1, BOTTOM = -1 }
    local function Offset(point, w, h)
        local x, y = 0, 0
        for word, sign in pairs(SIGN) do
            if point:find(word, 1, true) then
                if word == "LEFT" or word == "RIGHT" then x = sign * (w or 0) / 2 else y = sign * (h or 0) / 2 end
            end
        end
        return x, y
    end
    -- BorderFrame's centre from the button's, when it is placed by its centre on the button's centre
    local function BorderAt(b)
        local bf = b.BorderFrame
        if not (type(bf) == "table" and bf.GetRegions and bf.GetNumPoints and bf:GetNumPoints() == 1) then return nil end
        local p, rel, rp, x, y = bf:GetPoint(1)
        if p ~= "CENTER" or (rel ~= nil and rel ~= b) or (rp or p) ~= "CENTER" then return nil end
        local w, h = bf:GetSize()
        return bf, x or 0, y or 0, w, h
    end
    local gameFrames = {}
    local function ReadGameFrame(slot)
        local b = _G[GAME_SLOT[slot]]
        if not (b and b.GetRegions) then return nil end
        local icon = b.icon or b.Icon or _G[GAME_SLOT[slot] .. "IconTexture"]
        local bf, bx, by, bw, bh = BorderAt(b)
        local found, index = {}, {}
        local function Take(owner, ...)
            for _, r in ipairs({ ... }) do
                local layer = r.IsObjectType and r:IsObjectType("Texture") and r ~= icon and r:GetDrawLayer()
                if layer == "BACKGROUND" then found[#found + 1] = { r, owner }; index[r] = #found end
            end
        end
        Take(b, b:GetRegions())
        if bf then Take(bf, bf:GetRegions()) end
        local parts = {}
        for i, e in ipairs(found) do
            local r, owner = e[1], e[2]
            local _, sub = r:GetDrawLayer()
            local w, h = r:GetSize()
            local atlas = r.GetAtlas and r:GetAtlas()
            local file = not atlas and r:GetTexture()
            local np = r.GetNumPoints and r:GetNumPoints() or 0
            local part = { atlas = atlas, file = file, w = w, h = h, layer = "BACKGROUND", sub = sub,
                           shown = not r.IsShown or r:IsShown(), points = {} }
            if r.GetTexCoord and not atlas then             -- an atlas brings its own
                local tc = { r:GetTexCoord() }
                if #tc == 8 then part.tc = tc end
            end
            if r.GetVertexColor then
                local cr, cg, cb, ca = r:GetVertexColor()
                if cr then part.color = { cr, cg, cb, ca or 1 } end
            end
            for k = 1, np do
                local p, rel, rp, x, y = r:GetPoint(k)
                rel = rel or owner
                rp, x, y = rp or p, x or 0, y or 0
                if rel == b then
                    part.points[#part.points + 1] = { p, 0, rp, x, y }
                elseif bf and rel == bf then
                    local ox, oy = Offset(rp, bw, bh)
                    part.points[#part.points + 1] = { p, 0, "CENTER", x + bx + ox, y + by + oy }
                elseif index[rel] then
                    part.points[#part.points + 1] = { p, index[rel], rp, x, y }
                else
                    part.points = nil; break
                end
            end
            if (atlas or file) and part.points and #part.points > 0 and w and h and w >= 1 and h >= 1 then
                parts[i] = part
            end
        end
        -- every part kept, and each one placed on the button or on a kept part
        for i = 1, #found do if not parts[i] then return nil end end
        return #found > 0 and parts or nil
    end
    -- Without a frame read from the game: Forever's slot frame atlas itself, centred, at its own size, when the game
    -- knows it; then the retail frames
    local GEAR_SLOT = "UI-Character-Info-GearSlot"
    PR.GEAR_SLOT_ATLAS = GEAR_SLOT
    local atlasFrame
    local function AtlasFrame()
        if atlasFrame == nil then
            local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(GEAR_SLOT)
            local w, h = info and info.width, info and info.height
            atlasFrame = (w and h and w >= 1 and h >= 1)
                and { { atlas = GEAR_SLOT, w = w, h = h, layer = "BACKGROUND", sub = 0,
                        points = { { "CENTER", 0, "CENTER", 0, 0 } } } } or false
        end
        return atlasFrame or nil
    end
    -- A slot's frame parts and where they came from: "game" (read from the game's slot button), "atlas" (Forever's
    -- atlas), "retail" (Char-Paperdoll-Parts)
    local function FrameParts(slot, side)
        local parts = gameFrames[slot]
        if parts == nil then parts = ReadGameFrame(slot) or false; gameFrames[slot] = parts end   -- read once
        if parts then return parts, "game" end
        local a = AtlasFrame()
        if a then return a, "atlas" end
        return SLOT_FRAME[slot] or SLOT_FRAME[side], "retail"
    end
    PR.DollFrameParts = FrameParts
    function PR.DollFrameSource(slot)
        local _, source = FrameParts(slot, CELL_SIDE[slot])
        return source
    end
    local DASH, DASHES = 7, { 3, 15, 27 }          -- a dashed border: three dashes on each side
    -- The wear & tear bar (Holger, 3 Dec 2026, option B: the bar along the bottom got lost on busy icons): up the slot's
    -- inner side, on the slot frame between the icon and the character, as tall as the slot, filling from the bottom
    -- (7 px since 4 Dec 2026, Holger: 1 px wider, grown toward the character; the icon side stays put);
    -- the weapons' bar on their left, in the 6 px between them (5 until 0.89-alpha). Width, and the gap to the icon
    local CELL_BAR = { left = { 7, 1 }, right = { 7, 1 }, bottom = { 6, 0 } }
    PR.DOLL_BAR = CELL_BAR
    local function Cell(l, i)
        local doll = l.doll
        if not l.dollCells[i] then
            local c = CreateFrame("Frame", nil, doll)
            c:SetSize(CELL, CELL)
            c.parts = {}                                          -- the game's slot frame (FrameParts)
            c.icon = c:CreateTexture(nil, "ARTWORK")
            c.icon:SetAllPoints()
            c.ring = c:CreateTexture(nil, "ARTWORK", nil, 1)     -- the item button's own frame, as on every item button
            c.ring:SetTexture("Interface\\Buttons\\UI-Quickslot2")
            c.ring:SetSize(64, 64)
            c.ring:SetPoint("CENTER", 0, -1)
            c.quality = c:CreateTexture(nil, "OVERLAY")           -- the item's quality colour, as in the character window
            c.quality:SetTexture("Interface\\Common\\WhiteIconFrame")
            c.quality:SetAllPoints()
            c.dashes = {}
            for side = 1, 4 do
                for _, at in ipairs(DASHES) do
                    local t = c:CreateTexture(nil, "OVERLAY")
                    if side <= 2 then
                        t:SetSize(DASH, 1)
                        t:SetPoint(side == 1 and "TOPLEFT" or "BOTTOMLEFT", at, 0)
                    else
                        t:SetSize(1, DASH)
                        t:SetPoint(side == 3 and "TOPLEFT" or "TOPRIGHT", 0, -at)
                    end
                    c.dashes[#c.dashes + 1] = t
                end
            end
            c.track = c:CreateTexture(nil, "OVERLAY")          -- the bar up the inner side, outside the icon, on a dark track
            c.track:SetColorTexture(0, 0, 0, 0.9)
            c.fill = c:CreateTexture(nil, "OVERLAY", nil, 1)
            c.arrow = c:CreateTexture(nil, "OVERLAY", nil, 2)  -- an upgrade in the bags: the game's green bag arrow
            c.arrow:SetSize(14, 14)
            c.arrow:SetPoint("TOPLEFT", 1, -1)
            if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("bags-greenarrow") then
                c.arrow:SetAtlas("bags-greenarrow")
            else
                c.arrow:SetTexture("Interface\\AddOns\\Pawn\\Textures\\UpgradeArrow")
            end
            c.text = c:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
            c.text:SetPoint("BOTTOMRIGHT", -3, 3)
            c:SetFrameLevel((doll:GetFrameLevel() or 0) + 2)
            c:EnableMouse(true)
            c:SetScript("OnEnter", TipEnter)
            c:SetScript("OnLeave", TipLeave)
            l.dollCells[i] = c
        end
        return l.dollCells[i]
    end
    local function Doll(l)
        if not l.doll then
            local d = CreateFrame("Frame", nil, f.content)
            d:SetSize(DOLL_W, DOLL_H)
            d.figure = d:CreateTexture(nil, "BACKGROUND")      -- the player's class crest, centred between the slots
            d.figure:SetSize(FIG_SIZE, FIG_SIZE)
            d.figure:SetPoint("CENTER", d, "TOP", 0, -FIG_Y)
            d.figure:SetTexture(CIRCLES)
            if o.figureW then
                -- the player's character in 3D, like the game's Character window: the whole body between the slot
                -- columns, from the top to the bottom of the doll, below the slots (they are two levels up)
                d.character = CreateFrame("PlayerModel", nil, d)
                d.character:SetSize(o.figureW, DOLL_H)
                d.character:SetPoint("TOP", d, "TOP", 0, 0)
                d.character:SetFrameLevel((d:GetFrameLevel() or 0) + 1)
                d.character:Hide()
                d.character.guidShown, d.character.unitShown, d.character.gearShown = false, false, false
            end
            l.doll, l.dollCells = d, {}
        end
        return l.doll
    end
    -- A cell's frame from its parts, made again only when they change
    local function DressFrame(c, parts)
        for i, t in ipairs(c.parts) do if not parts[i] then t:Hide() end end
        for i = 1, #parts do
            if not c.parts[i] then c.parts[i] = c:CreateTexture(nil, "BACKGROUND") end
        end
        for i, part in ipairs(parts) do
            local t = c.parts[i]
            t:SetDrawLayer(part.layer, part.sub or 0)
            if part.atlas then t:SetAtlas(part.atlas) else t:SetTexture(part.file) end
            local tc = part.tc
            if tc then t:SetTexCoord(tc[1], tc[2], tc[3], tc[4], tc[5], tc[6], tc[7], tc[8]) end
            local col = part.color
            if col then t:SetVertexColor(col[1], col[2], col[3], col[4]) else t:SetVertexColor(1, 1, 1, 1) end
            t:SetSize(part.w, part.h)
            t:ClearAllPoints()
            for _, p in ipairs(part.points) do
                t:SetPoint(p[1], p[2] == 0 and c or c.parts[p[2]], p[3], p[4], p[5])
            end
            t:SetShown(part.shown ~= false)
        end
        c.frameParts = parts
    end
    local function DrawDoll(l, cells)
        local d = Doll(l)
        -- the Class Trial ring (188 px, Holger, 3 Dec 2026: sharp at 128) when the game has it, else the 64 px circle
        local class = f.model and f.model.class
        local ring = class and ("ClassTrial-" .. class:sub(1, 1) .. class:sub(2):lower() .. "-Ring")
        local crest = CLASS_ICON_TCOORDS and class and CLASS_ICON_TCOORDS[class]
        -- The character in 3D while the game draws them (the model's figureUnit), the crest otherwise (out of range,
        -- another zone, offline). The game is given the unit again only when the player, their unit or their
        -- equipment changes, or the character comes back into view: not on every redraw
        local unit, ch = f.model and f.model.figureUnit, d.character
        if ch and unit then
            local gear = f.model.figureGear
            if ch.guidShown ~= f.guid or ch.unitShown ~= unit or ch.gearShown ~= gear or not ch:IsShown() then
                ch:SetUnit(unit)
                ch:SetPortraitZoom(0)                  -- the whole body
                ch.guidShown, ch.unitShown, ch.gearShown = f.guid, unit, gear
            end
            ch:Show()
        elseif ch then
            ch:Hide()
        end
        if ch and unit then
            d.figure:Hide()
        elseif ring and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(ring) then
            if d.figure.atlas ~= ring then d.figure:SetAtlas(ring); d.figure.atlas = ring end
            d.figure:Show()
        else
            if d.figure.atlas then d.figure:SetTexture(CIRCLES); d.figure.atlas = nil end
            d.figure:SetShown(crest ~= nil)
            if crest then d.figure:SetTexCoord(crest[1], crest[2], crest[3], crest[4]) end
        end
        for i, cell in ipairs(cells) do
            local c = Cell(l, i)
            local at = CELL_AT[cell[1]]
            c.slot = cell[1]
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", d, "TOPLEFT", at[1], -at[2])
            local parts = FrameParts(cell[1], CELL_SIDE[cell[1]])
            if c.frameParts ~= parts then DressFrame(c, parts) end
            c.icon:SetTexture(cell[3])
            c.icon:SetDesaturated(cell[7] and true or false)
            c.icon:SetAlpha(cell[7] and 0.35 or 1)
            local b = cell[4]
            c.quality:SetShown(b and not cell[6] and true or false)
            if b then c.quality:SetVertexColor(b[1], b[2], b[3]) end
            for _, t in ipairs(c.dashes) do
                if b then t:SetColorTexture(b[1], b[2], b[3]) end
                t:SetShown(cell[6] and true or false)
            end
            c.text:SetText(cell[2] or "")
            local tc = cell[5]
            if tc then c.text:SetTextColor(tc[1], tc[2], tc[3]) else c.text:SetTextColor(1, 1, 1) end
            local fill, fc = cell[8], cell[9]
            c.track:SetShown(fill ~= nil)
            local side = CELL_SIDE[cell[1]]
            if fill ~= nil and c.barSide ~= side then
                local bw, gap = CELL_BAR[side][1], CELL_BAR[side][2]
                c.track:ClearAllPoints()
                c.track:SetSize(bw, CELL)
                if side == "left" then c.track:SetPoint("TOPLEFT", c, "TOPRIGHT", gap, 0)
                else c.track:SetPoint("TOPRIGHT", c, "TOPLEFT", -gap, 0) end
                c.fill:ClearAllPoints()
                c.fill:SetPoint("BOTTOMLEFT", c.track, "BOTTOMLEFT", 1, 1)
                c.fill:SetWidth(bw - 2)
                c.barSide = side
            end
            if fill and fill > 0 then
                c.fill:SetHeight((CELL - 2) * math.min(fill, 1))
                c.fill:SetColorTexture(fc[1], fc[2], fc[3])
                c.fill:Show()
            else
                c.fill:Hide()
            end
            c.arrow:SetShown(cell[12] and true or false)
            c.tip = cell[10]
            c:Show()
        end
        for i = #cells + 1, #l.dollCells do l.dollCells[i]:Hide(); l.dollCells[i].tip = nil end
        d:Show()
    end

    local function H(fs) return math.ceil(fs:GetStringHeight() or 12) end


    -- Each category, and each of its subcategories after the first, is drawn as a block from its own top (y = 0,
    -- going down), then the blocks are placed in columns
    local y, nCat, nSub, nLine
    local function Mark(kind, obj, path, collapsed, x)
        f.drawnCount = f.drawnCount + 1
        local d = f.drawn[f.drawnCount] or {}
        f.drawn[f.drawnCount] = d
        d.kind, d.obj, d.path, d.collapsed, d.x, d.y = kind, obj, path, collapsed, x, y
    end

    -- A list row (p.List): its text across the key and value columns, broken into lines only after a ", ", so a
    -- name of several words stays on one line; broken again only when the text changes
    local LIST_W = KEY_W + 12 + ICON_W + VALUE_W
    local measure
    local function Width(s)
        measure:SetText(s)
        return measure:GetStringWidth() or 0
    end
    local function BreakList(text)
        if not measure then
            measure = f.content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            measure:Hide()
        end
        local out, line = {}, nil
        for item in (text .. ", "):gmatch("(.-), ") do
            if not line then line = item
            elseif Width(line .. ", " .. item .. ",") <= LIST_W then line = line .. ", " .. item
            else out[#out + 1] = line .. ","; line = item end
        end
        out[#out + 1] = line or ""
        measure:SetText("")
        return table.concat(out, "\n")
    end
    local function ListRow(l, row, n, path)
        if not l.list then l.list = Text(f.content, "GameFontHighlightSmall", LIST_W) end
        l.key:SetText("")
        if l.listSrc ~= row[2] then l.listSrc, l.listText = row[2], BreakList(row[2]) end
        l.list:SetText(l.listText)
        l.list:Show()
        if row[9] ~= nil then
            local h = KeyHover(l)
            h.tip = row[9]
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", l.list, "TOPLEFT")
            h:SetPoint("BOTTOMRIGHT", l.list, "BOTTOMRIGHT")
            h:Show()
        elseif l.keyHover then l.keyHover.tip = nil; l.keyHover:Hide() end
        if l.doll then l.doll:Hide() end
        Mark("row", l, path, nil, o.plates and PLATE_X or ROW_X)
        local rowH = H(l.list)
        if l.stripe then l.stripe:SetShown(n % 2 == 0); l.stripe:SetHeight(rowH + 8) end
        if o.plates then y = y - rowH - 9 else y = y - rowH - 5 end
    end

    local function DrawRows(rows, path)
        for n, row in ipairs(rows) do
            nLine = nLine + 1
            local l = Line(nLine)
            if row[13] then ListRow(l, row, n, path) else
            l.key:SetText(row[1])
            l.key:Show()
            if row[6] then
                if not l.icon then l.icon = f.content:CreateTexture(nil, "ARTWORK"); l.icon:SetSize(ICON, ICON) end
                l.icon:SetTexture(row[6])
                l.icon:Show()
            elseif l.icon then
                l.icon:Hide()
            end
            local c = row[7]
            if c then l.value:SetTextColor(c[1], c[2], c[3]) else l.value:SetTextColor(1, 1, 1) end
            if row[9] ~= nil then
                local h = KeyHover(l)
                h.tip = row[9]
                h:ClearAllPoints()                 -- the key, and the bar with it on a bar row: the whole row
                h:SetPoint("TOPLEFT", l.key, "TOPLEFT")
                h:SetPoint("BOTTOMRIGHT", row[3] and Bar(l) or l.key, "BOTTOMRIGHT")
                h:Show()
            elseif l.keyHover then l.keyHover.tip = nil; l.keyHover:Hide() end
            -- What a click on the row opened: a gold outline around the row (o.selected)
            local sel = o.selected and row[9] ~= nil and o.selected(row[9], f.guid)
            if sel then
                if not l.sel then
                    l.sel = CreateFrame("Frame", nil, f.content, BackdropTemplateMixin and "BackdropTemplate" or nil)
                    if l.sel.SetBackdrop then
                        l.sel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8",
                                            edgeSize = 1 })
                        l.sel:SetBackdropColor(1, 0.82, 0, 0.12)
                        l.sel:SetBackdropBorderColor(1, 0.82, 0, 1)
                    end
                end
                l.sel:ClearAllPoints()
                l.sel:SetPoint("TOPLEFT", l.key, "TOPLEFT", -4, 3)
                l.sel:SetPoint("BOTTOMRIGHT", row[3] and Bar(l) or l.key, "BOTTOMRIGHT", 4, -3)
                l.sel:Show()
            elseif l.sel then l.sel:Hide() end
            if row[11] then DrawDoll(l, row[11]) elseif l.doll then l.doll:Hide() end
            local segs = row[8]
            l.nSegs = segs and #segs or 0
            if l.nSegs > 0 then
                local w = (VALUE_W - SEG_GAP * (l.nSegs - 1)) / l.nSegs
                for i, s in ipairs(segs) do
                    local b = Seg(l, i)
                    b:SetWidth(w)
                    b:SetMinMaxValues(0, math.max(1, s[4]))
                    b:SetValue(s[3])
                    b:SetStatusBarColor(s[5][1], s[5][2], s[5][3])
                    b.tip = s[10]
                    b:Show()
                end
            end
            for i = l.nSegs + 1, l.segs and #l.segs or 0 do l.segs[i]:Hide(); l.segs[i].tip = nil end
            if l.nSegs > 0 then
                if l.bar then l.bar:Hide() end
                l.value:SetText(""); l.value:Hide()
            elseif row[3] then
                local b = Bar(l)
                b:SetMinMaxValues(0, math.max(1, row[4]))
                b:SetValue(row[3])
                b:SetStatusBarColor(row[5][1], row[5][2], row[5][3])
                b.text:SetText(row[2])
                b.tip = row[9]
                b:Show()
                l.value:SetText(""); l.value:Hide()
            else
                if l.bar then l.bar:Hide(); l.bar.tip = nil end
                l.value:SetText(row[2])
                l.value:Show()
            end
            Mark("row", l, path, nil, o.plates and PLATE_X or ROW_X)
            local bar = row[3] or l.nSegs > 0
            local rowH = math.max(H(l.key), (bar or row[6]) and BAR_H or 0, bar and 0 or H(l.value))
            if l.stripe then l.stripe:SetShown(n % 2 == 0 and not row[11]); l.stripe:SetHeight(rowH + 7) end
            if row[11] then y = y - DOLL_H - 4      -- 8 before 4 Dec 2026: room for the class trainer rows
            elseif o.plates then y = y - rowH - 8     -- a little more room, for the stripes (8: the details panel with the
            -- class trainer rows still fits a 900 px high screen in one column, 4 Dec 2026; 9 before)
            else y = y - rowH - 5 end
            end
        end
    end

    -- The blocks' heights and where each starts in f.drawn; reused, so a redraw makes no tables
    local blockH, blockFirst = {}, {}
    local nBlocks = 0

    -- The lowest column height that fits the blocks, in order, into at most n columns
    local function Fit(n)
        local total, tallest = 0, 0
        for i = 1, nBlocks do total = total + blockH[i]; tallest = math.max(tallest, blockH[i]) end
        local limit = math.max(tallest, math.ceil(total / n))
        while true do
            local cols, cur, nextLimit = 1, 0, math.huge
            for i = 1, nBlocks do
                if cur > 0 and cur + blockH[i] > limit then
                    nextLimit = math.min(nextLimit, cur + blockH[i])
                    cols, cur = cols + 1, blockH[i]
                else
                    cur = cur + blockH[i]
                end
            end
            if cols <= n then return limit end
            limit = nextLimit
        end
    end

    local function Place(d, colX, top)
        local yy = d.y - top
        if d.kind == "row" then
            local l = d.obj
            l.key:ClearAllPoints(); l.key:SetPoint("TOPLEFT", f.content, "TOPLEFT", colX + d.x, yy)
            if l.list then l.list:ClearAllPoints(); l.list:SetPoint("TOPLEFT", f.content, "TOPLEFT", colX + d.x, yy) end
            l.value:ClearAllPoints(); l.value:SetPoint("TOPRIGHT", f.content, "TOPLEFT", colX + COL_W - 8, yy)
            if l.bar then l.bar:ClearAllPoints(); l.bar:SetPoint("TOPRIGHT", f.content, "TOPLEFT", colX + COL_W - 8, yy) end
            if l.doll and l.doll:IsShown() then
                l.doll:ClearAllPoints()
                l.doll:SetPoint("TOPLEFT", f.content, "TOPLEFT", colX + (COL_W - DOLL_W) / 2, yy - 4)
            end
            local w = l.nSegs and l.nSegs > 0 and (VALUE_W - SEG_GAP * (l.nSegs - 1)) / l.nSegs
            for i = 1, w and l.nSegs or 0 do
                local b = l.segs[i]
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", f.content, "TOPLEFT", colX + COL_W - 8 - VALUE_W + (i - 1) * (w + SEG_GAP), yy)
            end
            if l.stripe then
                l.stripe:ClearAllPoints()
                l.stripe:SetPoint("TOPLEFT", f.content, "TOPLEFT", colX, yy + 4)
                l.stripe:SetWidth(COL_W)
            end
            if l.icon then
                l.icon:ClearAllPoints()
                l.icon:SetPoint("TOPLEFT", f.content, "TOPLEFT", colX + ROW_X + KEY_W + 12 + (ICON_W - ICON) / 2, yy)
            end
        else
            d.obj:ClearAllPoints(); d.obj:SetPoint("TOPLEFT", f.content, "TOPLEFT", colX + d.x, yy)
        end
        d.col = colX
    end

    function Draw(m)
        for _, b in ipairs(cats) do b:Hide() end
        for _, b in ipairs(subs) do b:Hide() end
        for _, l in ipairs(lines) do
            l.key:Hide(); l.value:Hide()
            if l.list then l.list:Hide() end
            if l.stripe then l.stripe:Hide() end
            if l.bar then l.bar:Hide() end
            if l.icon then l.icon:Hide() end
            if l.keyHover then l.keyHover:Hide() end
            if l.sel then l.sel:Hide() end
            -- not the paper doll: hiding it for a moment makes the game reload the 3D character, a black frame on
            -- every redraw (Holger in game, 3 Dec 2026); a line drawn without one hides it, and so does an unused line
            if l.segs then for _, b in ipairs(l.segs) do b:Hide() end end
            l.nSegs = 0
        end
        nCat, nSub, nLine, nBlocks = 0, 0, 0, 0
        f.drawnCount = 0
        for _, group in ipairs(m.groups) do
            y = 0
            nBlocks = nBlocks + 1
            blockFirst[nBlocks] = f.drawnCount + 1
            nCat = nCat + 1
            local c = Cat(nCat)
            local closed = Collapsed(group.name)
            c.path = group.name
            c.label:SetText(group.name)
            c.plus:SetShown(closed)
            local h = math.max(CAT_H, H(c.label) + 10)
            c:SetHeight(h)
            c:Show()
            Mark("cat", c, group.name, closed, 0)
            y = y - h - 6
            if not closed then
                DrawRows(group.rows, group.name)
                for i, sub in ipairs(group.subs or {}) do
                    -- Each subcategory after the first is a block of its own, so that a long category (Cache) can go
                    -- on in the next column instead of making the panel scroll; the first stays with the category's bar
                    if i > 1 then
                        blockH[nBlocks] = -y
                        y = 0
                        nBlocks = nBlocks + 1
                        blockFirst[nBlocks] = f.drawnCount + 1
                    end
                    nSub = nSub + 1
                    local s = Sub(nSub)
                    local path = group.name .. "/" .. sub.name
                    local subClosed = Collapsed(path)
                    s.path = path
                    s.label:SetText(sub.name)
                    s.icon:SetTexture(subClosed and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
                    local sh = math.max(SUB_H, H(s.label) + 4)
                    s:SetHeight(sh)
                    s:Show()
                    Mark("sub", s, path, subClosed, SUB_X)
                    y = y - sh - 4
                    if not subClosed then DrawRows(sub.rows, path) end
                end
                y = y - 4
            end
            blockH[nBlocks] = -y
        end
        blockFirst[nBlocks + 1] = f.drawnCount + 1
        for i = nLine + 1, #lines do if lines[i].doll then lines[i].doll:Hide() end end

        -- As few columns as fit the screen's height, at most as many as fit its width
        local headH = PAD + 4 + H(f.title) + 10
        if window then
            headH = math.max(66, WINDOW_TOP + 6 + H(f.sub1) + 2 + H(f.sub2) + 14)
        elseif o.portrait then
            headH = math.max(PORTRAIT - PORTRAIT_OUT + 6, PAD + 2 + H(f.title) + 3 + H(f.sub1) + 2 + H(f.sub2) + 10)
        end
        local screenH, screenW = UIParent:GetHeight() or 0, UIParent:GetWidth() or 0
        local maxH = screenH > 300 and (screenH - 40) or 800
        local room = maxH - headH - BOTTOM
        local maxCols = screenW > 300 and math.floor((screenW - 40 - 2 * PAD + COL_GAP) / (COL_W + COL_GAP)) or 1
        maxCols = math.max(1, math.min(maxCols, nBlocks))
        local limit
        for k = 1, maxCols do
            limit = Fit(k)
            if limit <= room then break end
        end

        local col, top, tallest = 0, 0, 0
        for i = 1, nBlocks do
            if top > 0 and top + blockH[i] > limit then col, top = col + 1, 0 end
            local colX = col * (COL_W + COL_GAP)
            for j = blockFirst[i], blockFirst[i + 1] - 1 do Place(f.drawn[j], colX, top) end
            top = top + blockH[i]
            tallest = math.max(tallest, top)
        end
        f.columns = col + 1

        local contentW = f.columns * COL_W + (f.columns - 1) * COL_GAP
        f.content:SetWidth(contentW)
        f.content:SetHeight(tallest)
        f:SetWidth(contentW + 2 * PAD)
        f.title:SetWidth(o.portrait and (contentW + 2 * PAD - 2 * (PORTRAIT - PORTRAIT_OUT + 4)) or (contentW - 24))
        f.height = o.fit and (headH + tallest + BOTTOM) or math.min(headH + tallest + BOTTOM, maxH)
        f:SetHeight(f.height)
        f.scroll:ClearAllPoints()
        f.scroll:SetPoint("TOPLEFT", PAD, -headH)
        f.scroll:SetPoint("BOTTOMRIGHT", -PAD, BOTTOM)
        if window and f.Inset then              -- the template's darker inset holds the tree
            f.Inset:ClearAllPoints()
            f.Inset:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -headH + 6)
            f.Inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, 4)
        end
    end

    -- Side tabs (the model's tabs: guid, class, name, open), one per group member down the right edge, like the
    -- character window's tabs: the class crest, lit for the open player, the name on hover; clicking one shows that
    -- player in the same place. As many columns as the window's height needs (two in a raid of 40).
    local TAB, TAB_GAP, TAB_TOP = 32, 3, 40
    f.tabs = {}
    local function TabClick(b)
        if b.guid and b.guid ~= f.guid then f.guid, f.portraitFor = b.guid, nil; f.Refresh() end
    end
    local function TabEnter(b)
        if not b.name then return end
        local c = RAID_CLASS_COLORS and b.class and RAID_CLASS_COLORS[b.class]
        GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
        GameTooltip:SetText(b.name, c and c.r or 1, c and c.g or 1, c and c.b or 1)
        GameTooltip:Show()
    end
    local TAB_EDGE = { { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 },
                       { "TOPRIGHT", "BOTTOMRIGHT", 1, nil } }
    local function Tab(i)
        local b = f.tabs[i]
        if b then return b end
        b = CreateFrame("Button", nil, f)
        b:SetSize(TAB, TAB)
        b.bg = b:CreateTexture(nil, "BACKGROUND")
        b.bg:SetAllPoints()
        b.bg:SetColorTexture(0.09, 0.07, 0.04)
        b.edges = {}
        for k, e in ipairs(TAB_EDGE) do               -- top, bottom and the outer side; the inner side joins the window
            local t = b:CreateTexture(nil, "BORDER")
            t:SetPoint(e[1]); t:SetPoint(e[2])
            if e[3] then t:SetWidth(2) else t:SetHeight(2) end
            b.edges[k] = t
        end
        b.crest = b:CreateTexture(nil, "ARTWORK")
        b.crest:SetPoint("TOPLEFT", 4, -4); b.crest:SetPoint("BOTTOMRIGHT", -5, 4)
        b.crest:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
        b:SetScript("OnClick", TabClick)
        b:SetScript("OnEnter", TabEnter)
        b:SetScript("OnLeave", TipLeave)
        f.tabs[i] = b
        return b
    end
    local function DrawTabs(m)
        local list = m.tabs
        local n = list and #list or 0
        local perCol = math.max(1, math.floor(((f.height or 0) - TAB_TOP + TAB_GAP) / (TAB + TAB_GAP)))
        for i = 1, n do
            local t, b = list[i], Tab(i)
            local col, row = math.floor((i - 1) / perCol), (i - 1) % perCol
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", f, "TOPRIGHT", -2 + col * (TAB + TAB_GAP), -TAB_TOP - row * (TAB + TAB_GAP))
            b.guid, b.name = t.guid, t.name
            if b.class ~= t.class then
                b.class = t.class
                local tc = CLASS_ICON_TCOORDS and t.class and CLASS_ICON_TCOORDS[t.class]
                if tc then b.crest:SetTexCoord(tc[1], tc[2], tc[3], tc[4]); b.crest:Show() else b.crest:Hide() end
            end
            if b.open ~= t.open then
                b.open = t.open
                local r, g, bl = 0.43, 0.34, 0.20                      -- the window's bronze; gold for the open one
                if t.open then r, g, bl = 1, 0.82, 0 end
                for _, e in ipairs(b.edges) do e:SetColorTexture(r, g, bl) end
                b.bg:SetColorTexture(t.open and 0.25 or 0.09, t.open and 0.19 or 0.07, t.open and 0.11 or 0.04)
            end
            b:Show()
        end
        for i = n + 1, #f.tabs do f.tabs[i]:Hide() end
        -- how far the side tabs stick out right of the window (what opens beside it goes beyond them)
        f.tabsW = n > 0 and (math.floor((n - 1) / perCol) + 1) * (TAB + TAB_GAP) - 2 or 0
    end

    -- The game rows read again right before drawing; hidden when the player isn't in the group any more
    function f.Refresh()
        if not f:IsShown() or not f.guid then return end
        if not PR.RefreshGameRows(f.guid) then f:Hide(); return end
        PR.RefreshItemNames(f.guid)
        local m = o.model(f.guid, Collapsed)
        if not m then f:Hide(); return end
        f.model = m
        local color = m.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[m.class]
        local r, g, b = 1, 0.82, 0
        if color then r, g, b = color.r, color.g, color.b end
        if o.portrait then
            f.title:SetText(m.name)
            f.title:SetTextColor(1, 0.82, 0)
            f.sub1:SetText(m.sub1 or "")
            f.sub2:SetText(m.sub2 or "")
            -- The face only when the player changes (the game draws it), the class icon when there is no unit
            if f.portraitFor ~= f.guid then
                f.portraitFor = f.guid
                if m.unit and SetPortraitTexture then
                    f.portrait:SetTexCoord(0, 1, 0, 1)
                    SetPortraitTexture(f.portrait, m.unit)
                else
                    local tc = CLASS_ICON_TCOORDS and m.class and CLASS_ICON_TCOORDS[m.class]
                    f.portrait:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
                    if tc then f.portrait:SetTexCoord(tc[1], tc[2], tc[3], tc[4]) end
                end
            end
        else
            f.stripe:SetColorTexture(r, g, b)
            f.title:SetText(m.name .. o.headline)
            f.title:SetTextColor(r, g, b)
        end
        Draw(m)
        DrawTabs(m)
        -- A tooltip of ours still open: filled again when what it shows changed (a row fetched on hover arrived)
        local tip = GameTooltip
        local owner = o.tipStamp and tip and tip.GetOwner and tip:IsShown() and tip:GetOwner()
        if owner and owner.allsetPanel == f and owner.tip ~= nil and owner:IsShown() then
            local a, b2 = o.tipStamp(owner.tip, f.guid)
            if a ~= owner.stampA or b2 ~= owner.stampB then TipEnter(owner) end
        end
    end

    -- Opens where it was last dragged to; until then where place(f) puts it, or in the middle
    function f.ShowFor(_, guid, place)
        if not guid then return end
        if f.guid ~= guid then f.portraitFor = nil end
        f.guid = guid
        f:ClearAllPoints()
        local pos = PR.db and PR.db[o.posKey]
        if pos and type(pos.x) == "number" and type(pos.y) == "number" then
            f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.x, pos.y)
        elseif place then place(f)
        else f:SetPoint("CENTER") end
        f:Show()
        f.Refresh()
    end

    -- Times and the game's view change without events: look twice a second
    local acc = 0
    f:SetScript("OnUpdate", function(_, elapsed)
        acc = acc + (elapsed or 0)
        if acc >= 0.5 then acc = 0; (o.refresh or f.Refresh)() end
    end)
    return f
end
