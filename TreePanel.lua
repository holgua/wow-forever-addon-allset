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
        e[1], e[2], e[3], e[4], e[5], e[6], e[7], e[8], e[9], e[10] = k, v, nil, nil, nil, nil, nil, nil, nil, nil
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

-- A new panel. o:
--   frameName     the global name of the frame ("AllSetDebugPanel")
--   headline      what follows the player's name in the headline (" (AllSet Debug Panel)")
--   posKey        where AllSetDB keeps where it was dragged to ("debugPos")
--   collapsedKey  where AllSetDB keeps what is closed ("debugCollapsed")
--   closedAtFirst categories closed until opened ({ Cache = true })
--   keyW, valueW  the widths of the key and value columns
--   iconW         the width of a column of status icons between them (none when not given)
--   model         function(guid, closed) -> { name, class, groups = { { name, rows = { { key, value } }, subs } } } or
--                 nil when the player isn't in the group any more; closed(path) says what is closed
--   refresh       what redraws it twice a second (f.Refresh when not given)
--   portrait      the header of the game's character windows: the player's round portrait over the top left corner,
--                 the name centred in gold, the model's sub1 and sub2 lines below it, a small "AllSet" at the bottom
--                 right; without it, the headline is the name and o.headline in class colour under a class stripe
--   tooltip       function(tip, guid) that fills GameTooltip for a segment or key the mouse is on (p.Seg, p.KeyTip)
-- Returns the frame, with f:Refresh(), f:ShowFor(guid, place) and f:Collapsed(path).
function PR.NewTreePanel(o)
    local ROW_X, SUB_X, KEY_W, VALUE_W = 30, 8, o.keyW, o.valueW
    local ICON_W, ICON = o.iconW or 0, 14
    local COL_W = ROW_X + KEY_W + 12 + ICON_W + VALUE_W + 8
    local WIDTH = COL_W + 2 * PAD
    local CLOSED_AT_FIRST = o.closedAtFirst or {}

    local f = CreateFrame("Frame", o.frameName, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(WIDTH, 200)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:Hide()
    if f.SetBackdrop then
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                        edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(0.05, 0.05, 0.07, 0.96)
        f:SetBackdropBorderColor(0.62, 0.52, 0.30)
    end
    tinsert(UISpecialFrames, o.frameName)     -- Esc closes it
    -- Drag it anywhere by its title or background; where it was left is saved (its top left corner) and it opens
    -- there from then on, for every player. o.onDragStart lets another panel that sits next to it stay where it is.
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if self.onDragStart then self.onDragStart() end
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
    f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    f.close:SetPoint("TOPRIGHT", 2, 2)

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
        f.ring = Round("ARTWORK", PORTRAIT, 1)                   -- a gold ring: a gold disc behind the portrait
        f.ring:SetColorTexture(0.62, 0.52, 0.30)
        f.portrait = Round("ARTWORK", PORTRAIT - 6, 2)
        f.title:ClearAllPoints()
        f.title:SetPoint("TOP", f, "TOP", 0, -PAD - 2)
        f.title:SetJustifyH("CENTER")
        f.sub1 = Text(f, "GameFontHighlight", INNER - 2 * PORTRAIT, "CENTER")
        f.sub1:SetPoint("TOP", f.title, "BOTTOM", 0, -3)
        f.sub2 = Text(f, "GameFontDisable", INNER - 2 * PORTRAIT, "CENTER")
        f.sub2:SetPoint("TOP", f.sub1, "BOTTOM", 0, -2)
        f.brand = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        f.brand:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -PAD, 6)
        f.brand:SetText("AllSet")
        BOTTOM = PAD + 10
    end

    -- The tree sits below the header, in a scroll frame for a screen too small for it
    f.scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    f.content = CreateFrame("Frame", nil, f.scroll)
    f.content:SetWidth(INNER)
    f.scroll:SetScrollChild(f.content)

    local cats, subs, lines = {}, {}, {}
    f.cats, f.subs, f.lines = cats, subs, lines
    f.drawn = {}        -- what the last redraw showed, in order: { kind = "cat" | "sub" | "row", obj, path, collapsed }
    f.drawnCount = 0

    local function Collapsed(path)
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

    -- A category: a wide bar, gold name, minus or plus on the right
    local function Cat(i)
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
            lines[i] = { key = Text(f.content, "GameFontHighlightSmall", KEY_W),
                         value = Text(f.content, "GameFontHighlightSmall", VALUE_W, "RIGHT") }
        end
        return lines[i]
    end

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
            b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
            l.bar = b
        end
        return l.bar
    end

    -- Tooltips: the game's GameTooltip, filled by o.tooltip with what the model handed over (self.tip)
    local function TipEnter(self)
        if not (o.tooltip and self.tip ~= nil and GameTooltip) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        o.tooltip(self.tip, f.guid)
        GameTooltip:Show()
    end
    local function TipLeave() if GameTooltip then GameTooltip:Hide() end end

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
            h:SetAllPoints(l.key)
            h:EnableMouse(true)
            h:SetScript("OnEnter", TipEnter)
            h:SetScript("OnLeave", TipLeave)
            l.keyHover = h
        end
        return l.keyHover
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

    local function DrawRows(rows, path)
        for _, row in ipairs(rows) do
            nLine = nLine + 1
            local l = Line(nLine)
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
            if row[9] ~= nil then local h = KeyHover(l); h.tip = row[9]; h:Show()
            elseif l.keyHover then l.keyHover.tip = nil; l.keyHover:Hide() end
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
                b:Show()
                l.value:SetText(""); l.value:Hide()
            else
                if l.bar then l.bar:Hide() end
                l.value:SetText(row[2])
                l.value:Show()
            end
            Mark("row", l, path, nil, ROW_X)
            local bar = row[3] or l.nSegs > 0
            y = y - math.max(H(l.key), (bar or row[6]) and BAR_H or 0, bar and 0 or H(l.value)) - 5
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
            l.value:ClearAllPoints(); l.value:SetPoint("TOPRIGHT", f.content, "TOPLEFT", colX + COL_W - 8, yy)
            if l.bar then l.bar:ClearAllPoints(); l.bar:SetPoint("TOPRIGHT", f.content, "TOPLEFT", colX + COL_W - 8, yy) end
            local w = l.nSegs and l.nSegs > 0 and (VALUE_W - SEG_GAP * (l.nSegs - 1)) / l.nSegs
            for i = 1, w and l.nSegs or 0 do
                local b = l.segs[i]
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", f.content, "TOPLEFT", colX + COL_W - 8 - VALUE_W + (i - 1) * (w + SEG_GAP), yy)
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
            if l.bar then l.bar:Hide() end
            if l.icon then l.icon:Hide() end
            if l.keyHover then l.keyHover:Hide() end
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

        -- As few columns as fit the screen's height, at most as many as fit its width
        local headH = PAD + 4 + H(f.title) + 10
        if o.portrait then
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
        f.title:SetWidth(o.portrait and (contentW - 2 * PORTRAIT) or (contentW - 24))
        f:SetHeight(math.min(headH + tallest + BOTTOM, maxH))
        f.scroll:ClearAllPoints()
        f.scroll:SetPoint("TOPLEFT", PAD, -headH)
        f.scroll:SetPoint("BOTTOMRIGHT", -PAD, BOTTOM)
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

    -- Whether it is placed next to another frame rather than where it was dragged to
    function f.Saved() local pos = PR.db and PR.db[o.posKey]; return pos and type(pos.x) == "number" end

    -- Times and the game's view change without events: look twice a second
    local acc = 0
    f:SetScript("OnUpdate", function(_, elapsed)
        acc = acc + (elapsed or 0)
        if acc >= 0.5 then acc = 0; (o.refresh or f.Refresh)() end
    end)
    return f
end
