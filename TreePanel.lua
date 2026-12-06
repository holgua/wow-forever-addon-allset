-- AllSet: the window both panels are made of (the debug panel and the details panel). A collapsible tree in the
-- style of the game's Statistics tab: each category is a wide bar with its name in gold and a minus (open) or plus
-- (closed) on the right; each subcategory has the small plus/minus button on the left. Keys on the left, values
-- right-aligned. Clicking a category or subcategory opens or closes it, and what is closed stays closed (saved,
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
        e[12], e[13], e[14], e[15], e[16] = nil, nil, nil, nil, nil
        return e
    end
    function p.L()
        usedL = usedL + 1
        local t = lists[usedL]
        if not t then t = {}; lists[usedL] = t end
        for i = #t, 1, -1 do t[i] = nil end
        t.name, t.rows, t.subs, t.head, t.cells, t.note = nil, nil, nil, nil, nil, nil
        return t
    end
    -- A row; returns it, so that p.Look can give it a status icon and a text colour
    function p.Add(rows, k, v)
        local e = p.E(k, v)
        rows[#rows + 1] = e
        return e
    end
    -- A row whose value is a bar: filled part of total, in color ({ r, g, b }), with text on it; tail (optional) a
    -- striped stretch in the same colour right after the fill, something else that counts toward the colour (Plain
    -- food: the buff food, Holger's pick A, 5 Dec 2026)
    function p.Bar(rows, k, text, part, total, color, tail)
        local e = p.Add(rows, k, text)
        e[3], e[4], e[5], e[16] = part, total, color, tail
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
    -- A row that is one paragraph across the key and value columns, no key, wrapped between words (a changelog line)
    function p.Para(rows, text)
        local e = p.Add(rows, "", text)
        e[13] = "para"
        return e
    end
    -- A row that is a graph over its whole width: up (a list of numbers, oldest first) as bars above a line, down below
    -- it, on one scale, with caption under it
    function p.Graph(rows, up, down, caption)
        local e = p.Add(rows, "", caption)
        e[14], e[15] = up, down
        return e
    end
    -- A category that is a table across the whole window, as wide as its columns need (the debug panel's Group
    -- table): head (the column names), then p.GridRow adds a row and p.GridCell a cell to it: its text, dim (grey, for
    -- the usual state, so the others stand out) and what its tooltip shows. note: a line under the table.
    function p.Grid(name, note)
        local g = p.L()
        g.name, g.head, g.cells, g.note = name, p.L(), p.L(), note
        return g
    end
    function p.GridRow(g)
        local r = p.L()
        g.cells[#g.cells + 1] = r
        return r
    end
    function p.GridCell(r, text, dim, tip)
        local c = p.E(text, nil)
        c[3], c[10] = dim or false, tip
        r[#r + 1] = c
        return c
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
--   posKey        the setting (Settings.lua) that keeps where it was dragged to ("debugPos")
--   collapsedKey  the setting that keeps what is closed ("debugCollapsed")
--   closedAtFirst categories closed until opened ({ Cache = true })
--   keyW, valueW  the widths of the key and value columns
--   fit           no scroll bar: the window grows to the tree's height (more columns first, as for any panel)
--   dollW, crestSize  the paper doll's width (300) and its class crest's size (128)
--   figureW           the width of the player's 3D character between the slots (none without)
--   iconW         the width of a column of status icons between them (none when not given)
--   model         function(guid, closed) -> { name, class, groups = { { name, rows = { { key, value } }, subs } } } or
--                 nil when the player isn't in the group any more; closed(path) says what is closed
--   refresh       what is called twice a second (f.Tick when not given)
--   update        function(guid) called before every redraw and tick: reads what the game shows into the cache
--                 (Game.lua); false when the player isn't in the group any more (the window hides)
--   stamp         function(guid) -> up to four values that change whenever anything the model shows does: f.Tick
--                 builds and draws only when they moved (without it, on every tick); the model's tabsStamp does the
--                 same for the side tabs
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
--   topTabs       tabs on top, below the headline ({ "Player", "Cache", "Network" }): one is shown at a time, the
--                 model is asked for that one (its third argument); tabKey: the setting that keeps the one last shown
-- Returns the frame, with f.Refresh() (always redraws), f.Tick() (redraws when the stamp moved), f:ShowFor(guid,
-- place) and f:Collapsed(path).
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
    PR.Mouse(f, { dragStart = function(self)
        self:StartMoving()
    end, dragStop = function(self)
        self:StopMovingOrSizing()
        local left, top = self:GetLeft(), self:GetTop()
        if not (left and top) then return end
        local x, y = math.floor(left + 0.5), math.floor(top + 0.5)
        PR.SetSetting(o.posKey, { x = x, y = y })
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
    end, does = "drag", name = function() return "the window" end })

    f.stripe = f:CreateTexture(nil, "ARTWORK")
    f.stripe:SetPoint("TOPLEFT", 4, -4); f.stripe:SetPoint("TOPRIGHT", -4, -4); f.stripe:SetHeight(3)
    if window and f.CloseButton then
        f.close = f.CloseButton
    else
        f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        f.close:SetPoint("TOPRIGHT", 2, 2)
    end
    PR.MouseListed(f.close, { does = "closes", name = function() return "the close button" end })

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
    -- A text's width on one line (GetUnboundedStringWidth where the game has it: GetStringWidth may give the wrapped one)
    local function W(fs)
        local w = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()
        return math.ceil(w or 0)
    end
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
        local c = PR.Setting(o.collapsedKey)
        local v = c and c[path]
        if v == nil then return CLOSED_AT_FIRST[path] or false end
        return v
    end
    function f.Collapsed(_, path) return Collapsed(path) end

    -- Tabs on top (o.topTabs), below the headline, like the category bars: the one shown in gold on a lighter bar, the
    -- others in a darker gold; a line under them across the window. A click shows that tab.
    local TOP_TAB_H, TOP_TAB_GAP = 24, 4
    if o.topTabs then f.topTabs = {} end
    local function TopTabLook(b)
        local on = b.name == f.topTab
        if b.SetBackdropColor then
            if on then b:SetBackdropColor(0.35, 0.27, 0.12, 1); b:SetBackdropBorderColor(1, 0.82, 0, 1)
            else b:SetBackdropColor(0.14, 0.11, 0.06, 0.95); b:SetBackdropBorderColor(0.43, 0.34, 0.20, 1) end
        end
        if on then b.label:SetTextColor(1, 0.82, 0) else b.label:SetTextColor(0.72, 0.6, 0.3) end
    end
    local function TopTabClick(b)
        if f.topTab == b.name then return end
        f.topTab = b.name
        if o.tabKey then PR.SetSetting(o.tabKey, b.name ~= o.topTabs[1] and b.name or nil) end
        if GameTooltip then GameTooltip:Hide() end
        f.Refresh()
    end
    for i, name in ipairs(o.topTabs or {}) do
        local b = CreateFrame("Button", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
        b.name = name
        if b.SetBackdrop then
            b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        end
        if b.SetHighlightTexture then b:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD") end
        b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        b.label:SetText(name)
        b.label:SetPoint("CENTER", b, "CENTER", 0, 0)
        PR.Mouse(b, { click = TopTabClick, does = "select", name = function(self) return self.name .. " tab" end,
                      state = function(self) return f.topTab == self.name end,
                      clickable = function(self) return f.topTab ~= self.name end,
                      remember = function() return f.topTab end,
                      undo = function(_, name)
                          for _, t in ipairs(f.topTabs) do if t.name == name then TopTabClick(t) end end
                      end })
        f.topTabs[i] = b
    end
    if o.topTabs then
        f.topRule = f:CreateTexture(nil, "ARTWORK")
        f.topRule:SetColorTexture(0.55, 0.45, 0.25)
        f.topRule:SetHeight(1)
    end
    local function PlaceTopTabs(top)
        local x = PAD
        for _, b in ipairs(f.topTabs) do
            b.label:SetWidth(0)
            local w = math.max(70, W(b.label) + 28)
            b.label:SetWidth(w - 8)
            b:SetSize(w, TOP_TAB_H)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", f, "TOPLEFT", x, -top)
            TopTabLook(b)
            b:Show()
            x = x + w + TOP_TAB_GAP
        end
        f.topRule:ClearAllPoints()
        f.topRule:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -top - TOP_TAB_H)
        f.topRule:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -top - TOP_TAB_H)
    end

    local Draw
    local function Toggle(button)
        local closed = not Collapsed(button.path)
        if closed == (CLOSED_AT_FIRST[button.path] or false) then closed = nil end   -- back to how it starts: nothing saved
        local c = {}
        for k, v in pairs(PR.Setting(o.collapsedKey) or {}) do c[k] = v end
        c[button.path] = closed
        PR.SetSetting(o.collapsedKey, c)
        f.Refresh()
    end
    local ToggleSpec = { click = Toggle, does = "toggle", state = function(b) return Collapsed(b.path) end,
                         name = function(b) return b.label and b.label:GetText() end }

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
            PR.Mouse(b, ToggleSpec)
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
            PR.Mouse(b, ToggleSpec)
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
        f.Refresh()                     -- what the click opened or closed: its outline (o.selected) is no stamp's
        if GameTooltip and GameTooltip:IsShown() and GameTooltip:GetOwner() == self then TipEnter(self) end   -- what it says now
    end
    f.RowClick = RowClick
    -- On AllSet's list of what takes the mouse (Mouse.lua): a row's tooltip, and its click when the model opens
    -- something with it (o.clickable), undone by a second click (o.selected: the outline it draws)
    local function HasTip(self) return o.tooltip ~= nil and self.tip ~= nil end
    local function RowSpec(name)
        return { enter = TipEnter, leave = TipLeave, up = RowClick, tip = HasTip, does = "toggle",
                 clickable = function(self)
                     return o.click ~= nil and self.tip ~= nil and o.clickable ~= nil and o.clickable(self.tip)
                 end,
                 state = function(self) return o.selected ~= nil and o.selected(self.tip, f.guid) or false end,
                 name = function() local a, b = name(); return a and (PR.PlainText(a) .. b) end }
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
    local STRIPES, STRIPES_W = "Interface\\AddOns\\AllSet\\Media\\Stripes", 256   -- scripts/stripes_texture.py
    local function Tail(b, part, total, tail, color)
        local from = math.min(part, total)
        local n = tail and math.min(tail, total - from) or 0
        b.tailPart = n > 0 and tail or nil
        if n <= 0 then b.tail:Hide(); return end
        local w = math.min(VALUE_W * n / total, STRIPES_W)
        b.tail:ClearAllPoints()
        b.tail:SetPoint("TOPLEFT", b, "TOPLEFT", VALUE_W * from / total, 0)
        b.tail:SetSize(w, BAR_H)
        b.tail:SetTexCoord(0, w / STRIPES_W, 0, 1)          -- cut, not squeezed: the stripes keep their slant
        b.tail:SetVertexColor(color[1], color[2], color[3])
        b.tail:Show()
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
            b.tail = b:CreateTexture(nil, "ARTWORK")     -- p.Bar's tail: diagonal stripes, tinted, cut to its width
            b.tail:SetTexture(STRIPES)
            b.tail:Hide()
            b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            local file, size = b.text:GetFont()       -- outlined: readable over the fill's bright edge (found in game)
            if file then b.text:SetFont(file, size, "OUTLINE") end
            b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
            b:EnableMouse(true)                          -- the row's tooltip (p.KeyTip), when it has one
            PR.Mouse(b, RowSpec(function() return l.key:GetText(), " bar" end))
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
            PR.Mouse(b, { enter = TipEnter, leave = TipLeave, tip = HasTip,
                          name = function() return ("%s, part %d"):format(l.key:GetText() or "", i) end })
            l.segs[i] = b
        end
        return l.segs[i]
    end
    -- An invisible frame over a key, for its tooltip
    local function KeyHover(l)
        if not l.keyHover then
            local h = CreateFrame("Frame", nil, f.content)
            h:EnableMouse(true)
            PR.Mouse(h, RowSpec(function() return l.key:GetText(), "" end))
            h.allsetPanel = f
            l.keyHover = h
        end
        return l.keyHover
    end

    -- The equipment slots as the game's character window places them and draws them (Holger, 3 Dec 2026: the game's
    -- own slot frames), around the class crest: left, right, then the weapons centred below. The sizes are the game's
    -- (PaperDollFrame.xml): 37 px item buttons 4 px apart, the weapons 5 px apart (7 here since
    -- 4 Dec 2026, Holger: room for their wear & tear bar, 7 px like the others), each in its frame from
    -- Char-Paperdoll-Parts (left 49 x 44, right 50 x 44, the weapons 42 x 53 with end pieces left and right).
    local CELL, CELL_GAP, WEAPON_GAP, FIG_SIZE = 37, 4, 7, o.crestSize or 128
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
    -- the weapons' bar on their left, in the 7 px between them (5 until 0.89-alpha, 6 until 0.95-alpha). Width, and
    -- the gap to the icon
    local CELL_BAR = { left = { 7, 1 }, right = { 7, 1 }, bottom = { 7, 0 } }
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
            c.dark = c:CreateTexture(nil, "OVERLAY", nil, 1)        -- an empty bar: the dark shade, inside the border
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
            PR.Mouse(c, { enter = TipEnter, leave = TipLeave, tip = HasTip,
                          name = function(self) return self.slot and PR.SlotName and PR.SlotName(self.slot) .. " slot" end })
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
                c.dark:ClearAllPoints()
                c.dark:SetPoint("BOTTOMLEFT", c.track, "BOTTOMLEFT", 1, 1)
                c.dark:SetSize(bw - 2, CELL - 2)
                c.barSide = side
            end
            -- nothing left (an item at 0%, an empty slot the player could fill): the whole bar in a dark shade of the
            -- bar's colour, inside the same black border as a filled bar, so it is as wide as the others
            c.track:SetColorTexture(0, 0, 0, 0.9)
            if fill and fill > 0 then
                c.fill:SetHeight((CELL - 2) * math.min(fill, 1))
                c.fill:SetColorTexture(fc[1], fc[2], fc[3])
                c.fill:Show()
            else
                c.fill:Hide()
            end
            c.dark:SetShown(fill == 0 and fc ~= nil)
            if fill == 0 and fc then c.dark:SetColorTexture(fc[1] * 0.45, fc[2] * 0.45, fc[3] * 0.45) end
            c.arrow:SetShown(cell[12] and true or false)
            c.tip = cell[10]
            c:Show()
        end
        for i = #cells + 1, #l.dollCells do l.dollCells[i]:Hide(); l.dollCells[i].tip = nil end
        d:Show()
    end

    local function H(fs) return math.ceil(fs:GetStringHeight() or 12) end

    -- A graph row (p.Graph): bars a second wide, up above the line and down below it, on one scale (the highest of
    -- either), as wide as the row from its key to its value's right edge; the caption under it
    local GRAPH_UP, GRAPH_DOWN, GRAPH_GAP = 30, 30, 1
    local GRAPH_W = COL_W - ROW_X - 8
    local function Graph(l)
        if not l.graph then
            local g = CreateFrame("Frame", nil, f.content)
            g:SetSize(GRAPH_W, GRAPH_UP + GRAPH_DOWN + 1)
            g.line = g:CreateTexture(nil, "ARTWORK")
            g.line:SetColorTexture(0.55, 0.45, 0.25)
            g.line:SetSize(GRAPH_W, 1)
            g.line:SetPoint("TOPLEFT", g, "TOPLEFT", 0, -GRAPH_UP)
            g.up, g.down = {}, {}
            g.caption = Text(f.content, "GameFontDisableSmall", GRAPH_W)
            g.caption:SetPoint("TOPLEFT", g, "BOTTOMLEFT", 0, -4)
            l.graph = g
        end
        return l.graph
    end
    local function GraphBars(g, list, bars, top, room, scale, n, w, light)
        for i = 1, n do
            local v = list[i] or 0
            local t = bars[i]
            if not t then
                t = g:CreateTexture(nil, "ARTWORK")
                bars[i] = t
            end
            if light then t:SetColorTexture(0.75, 0.75, 0.75) else t:SetColorTexture(0.45, 0.45, 0.45) end
            local h = v > 0 and math.max(1, math.floor(room * v / scale + 0.5)) or 0
            t:ClearAllPoints()
            t:SetSize(w, math.max(h, 1))
            if top then t:SetPoint("BOTTOMLEFT", g, "TOPLEFT", (i - 1) * (w + GRAPH_GAP), -GRAPH_UP)
            else t:SetPoint("TOPLEFT", g, "TOPLEFT", (i - 1) * (w + GRAPH_GAP), -GRAPH_UP - 1) end
            t:SetShown(h > 0)
        end
        for i = n + 1, #bars do bars[i]:Hide() end
    end
    local function DrawGraph(l, row)
        local g = Graph(l)
        local up, down = row[14], row[15]
        local n = math.max(#up, #down)
        local scale = 1
        for i = 1, n do scale = math.max(scale, up[i] or 0, down[i] or 0) end
        local w = n > 0 and (GRAPH_W - GRAPH_GAP * (n - 1)) / n or GRAPH_W
        GraphBars(g, up, g.up, true, GRAPH_UP, scale, n, w, true)
        GraphBars(g, down, g.down, false, GRAPH_DOWN, scale, n, w, false)
        g.caption:SetText(row[2])
        g.caption:Show()
        g:Show()
        return GRAPH_UP + GRAPH_DOWN + 1 + 4 + H(g.caption)
    end

    -- A table across the window (p.Grid): column names in gold, then a line per row, every other one on a faint
    -- stripe; each column as wide as its widest text; a cell with a tooltip has a frame over it for the mouse; the
    -- note wraps under it. Its frames are made the first time a table needs them, and reused.
    local GRID_GAP, GRID_ROW, GRID_X = 10, 16, 4
    local grids = {}
    if o.topTabs then f.grids = grids end     -- the debug panel's tables, for the tests (DEBUG_CELL_HOVER)
    local function GridFrame(i)
        if not grids[i] then
            local gf = CreateFrame("Frame", nil, f.content)
            gf.heads, gf.rows, gf.stripes, gf.hovers = {}, {}, {}, {}
            gf.rule = gf:CreateTexture(nil, "ARTWORK")
            gf.rule:SetColorTexture(0.55, 0.45, 0.25)
            gf.note = Text(gf, "GameFontDisableSmall", 100)
            gf.colW, gf.colX = {}, {}
            grids[i] = gf
        end
        return grids[i]
    end
    local function GridText(gf, font)
        local fs = gf:CreateFontString(nil, "OVERLAY", font)
        fs:SetJustifyH("LEFT")
        fs:SetJustifyV("TOP")
        fs:SetWordWrap(false)
        if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(false) end
        return fs
    end
    local function DrawGrid(gf, group)
        local head, cells, colW, colX = group.head, group.cells, gf.colW, gf.colX
        local nc = #head
        for j = 1, nc do
            local fs = gf.heads[j]
            if not fs then fs = GridText(gf, "GameFontNormalSmall"); gf.heads[j] = fs end
            fs:SetWidth(0)
            fs:SetText(head[j])
            colW[j] = W(fs)
            fs:Show()
        end
        for j = nc + 1, #gf.heads do gf.heads[j]:Hide() end
        for r, row in ipairs(cells) do
            local line = gf.rows[r]
            if not line then line = {}; gf.rows[r] = line end
            for j = 1, nc do
                local cell = row[j]
                local fs = line[j]
                if not fs then fs = GridText(gf, "GameFontHighlightSmall"); line[j] = fs end
                fs:SetWidth(0)
                fs:SetText(cell and cell[1] or "")
                if cell and cell[3] then fs:SetTextColor(0.5, 0.5, 0.5) else fs:SetTextColor(1, 1, 1) end
                colW[j] = math.max(colW[j], W(fs))
                fs:Show()
            end
            for j = nc + 1, #line do line[j]:Hide() end
        end
        for r = #cells + 1, #gf.rows do for _, fs in ipairs(gf.rows[r]) do fs:Hide() end end
        local x = GRID_X
        for j = 1, nc do colX[j] = x; x = x + colW[j] + GRID_GAP end
        local width = math.max(COL_W, x - GRID_GAP + GRID_X)
        for j = 1, nc do
            local fs = gf.heads[j]
            fs:SetWidth(colW[j] + 1)
            fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", gf, "TOPLEFT", colX[j], -2)
        end
        gf.rule:ClearAllPoints()
        gf.rule:SetSize(width, 1)
        gf.rule:SetPoint("TOPLEFT", gf, "TOPLEFT", 0, -GRID_ROW - 1)
        local nh = 0
        for r, row in ipairs(cells) do
            local yy = -GRID_ROW - 4 - (r - 1) * GRID_ROW
            local stripe = gf.stripes[r]
            if r % 2 == 0 then
                if not stripe then
                    stripe = gf:CreateTexture(nil, "BACKGROUND")
                    stripe:SetColorTexture(1, 1, 1, 0.05)
                    gf.stripes[r] = stripe
                end
                stripe:ClearAllPoints()
                stripe:SetSize(width, GRID_ROW)
                stripe:SetPoint("TOPLEFT", gf, "TOPLEFT", 0, yy + 2)
                stripe:Show()
            elseif stripe then stripe:Hide() end
            for j = 1, nc do
                local fs = gf.rows[r][j]
                fs:SetWidth(colW[j] + 1)
                fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", gf, "TOPLEFT", colX[j], yy)
                local tip = row[j] and row[j][10]
                if tip ~= nil then
                    nh = nh + 1
                    local h = gf.hovers[nh]
                    if not h then
                        h = CreateFrame("Frame", nil, gf)
                        h:EnableMouse(true)
                        PR.Mouse(h, { enter = TipEnter, leave = TipLeave, tip = HasTip,
                                      name = function(self) return self.cell and self.cell:GetText() end })
                        h.allsetPanel = f
                        gf.hovers[nh] = h
                    end
                    h.tip, h.cell = tip, fs
                    h:ClearAllPoints()
                    h:SetSize(colW[j] + GRID_GAP, GRID_ROW)
                    h:SetPoint("TOPLEFT", gf, "TOPLEFT", colX[j] - GRID_GAP / 2, yy + 2)
                    h:Show()
                end
            end
        end
        for r = #cells + 1, #gf.stripes do if gf.stripes[r] then gf.stripes[r]:Hide() end end
        for i = nh + 1, #gf.hovers do gf.hovers[i]:Hide(); gf.hovers[i].tip = nil end
        local height = GRID_ROW + 4 + #cells * GRID_ROW
        if group.note and group.note ~= "" then
            gf.note:SetWidth(width - 2 * GRID_X)
            gf.note:SetText(group.note)
            gf.note:ClearAllPoints(); gf.note:SetPoint("TOPLEFT", gf, "TOPLEFT", GRID_X, -height - 4)
            gf.note:Show()
            height = height + 4 + H(gf.note)
        else
            gf.note:Hide()
        end
        gf:SetSize(width, height)
        gf:Show()
        return width, height
    end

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
        if l.listSrc ~= row[2] then
            l.listSrc, l.listText = row[2], row[13] == "para" and row[2] or BreakList(row[2])
        end
        l.list:SetText(l.listText)
        l.list:Show()
        if row[9] ~= nil then
            local h = KeyHover(l)
            h.tip = row[9]
            h:Show()
        elseif l.keyHover then l.keyHover.tip = nil; l.keyHover:Hide() end
        if l.doll then l.doll:Hide() end
        Mark("row", l, path, nil, o.plates and PLATE_X or ROW_X)
        local rowH = H(l.list)
        l.rowH, l.nSegs = rowH, 0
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
            if row[9] ~= nil then            -- placed over the whole row (Place)
                local h = KeyHover(l)
                h.tip = row[9]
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
                l.sel:SetPoint("BOTTOMRIGHT", row[3] and Bar(l) or l.keyHover, "BOTTOMRIGHT", 4, -3)
                l.sel:Show()
            elseif l.sel then l.sel:Hide() end
            if row[11] then DrawDoll(l, row[11]) elseif l.doll then l.doll:Hide() end
            local graphH = row[14] and DrawGraph(l, row)
            if not graphH and l.graph then l.graph:Hide(); l.graph.caption:Hide() end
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
                    b.wantColor = s[5]           -- what /allset selftest compares the drawn colour with
                    b.tip = s[10]
                    b:Show()
                end
            end
            for i = l.nSegs + 1, l.segs and #l.segs or 0 do l.segs[i]:Hide(); l.segs[i].tip = nil end
            if l.nSegs > 0 then
                if l.bar then l.bar:Hide() end
                l.value:SetText(""); l.value:Hide()
            elseif graphH then
                if l.bar then l.bar:Hide(); l.bar.tip = nil end
                l.value:SetText(""); l.value:Hide()
            elseif row[3] then
                local b = Bar(l)
                b:SetMinMaxValues(0, math.max(1, row[4]))
                b:SetValue(row[3])
                b:SetStatusBarColor(row[5][1], row[5][2], row[5][3])
                b.wantColor = row[5]             -- what /allset selftest compares the drawn colour with
                Tail(b, row[3], math.max(1, row[4]), row[16], row[5])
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
            l.rowH = rowH
            if l.stripe then l.stripe:SetShown(n % 2 == 0 and not row[11]); l.stripe:SetHeight(rowH + 7) end
            if graphH then y = y - graphH - 5
            elseif row[11] then y = y - DOLL_H - 4      -- 8 before 4 Dec 2026: room for the class trainer rows
            elseif o.plates then y = y - rowH - 8     -- a little more room, for the stripes (8: the details panel with the
            -- class trainer rows still fits a 900 px high screen in one column, 4 Dec 2026; 9 before)
            else y = y - rowH - 5 end
            end
        end
    end

    -- The blocks' heights, where each starts in f.drawn, and the width of a wide one (a table, p.Grid: it doesn't
    -- flow into the columns, it takes the window's whole width; nil for the others); reused, so a redraw makes no tables
    local blockH, blockFirst, blockW = {}, {}, {}
    local nBlocks = 0

    -- The lowest column height that fits the blocks a to b, in order, into at most n columns
    local function Fit(n, a, b)
        local total, tallest = 0, 0
        for i = a, b do total = total + blockH[i]; tallest = math.max(tallest, blockH[i]) end
        local limit = math.max(tallest, math.ceil(total / n))
        while true do
            local cols, cur, nextLimit = 1, 0, math.huge
            for i = a, b do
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

    -- The last block of the run of blocks that flow into columns starting at block a
    local function RunEnd(a)
        local b = a
        while b < nBlocks and not blockW[b + 1] do b = b + 1 end
        return b
    end
    -- The panel's height in n columns: each wide block on its own, each run of the others in columns between them
    local function Height(n)
        local total, i = 0, 1
        while i <= nBlocks do
            if blockW[i] then total, i = total + blockH[i], i + 1
            else
                local b = RunEnd(i)
                total, i = total + Fit(n, i, b), b + 1
            end
        end
        return total
    end

    local function Place(d, colX, top)
        local yy = d.y - top
        if d.kind == "row" then
            local l = d.obj
            l.key:ClearAllPoints(); l.key:SetPoint("TOPLEFT", f.content, "TOPLEFT", colX + d.x, yy)
            if l.list then l.list:ClearAllPoints(); l.list:SetPoint("TOPLEFT", f.content, "TOPLEFT", colX + d.x, yy) end
            l.value:ClearAllPoints(); l.value:SetPoint("TOPRIGHT", f.content, "TOPLEFT", colX + COL_W - 8, yy)
            if l.bar then l.bar:ClearAllPoints(); l.bar:SetPoint("TOPRIGHT", f.content, "TOPLEFT", colX + COL_W - 8, yy) end
            -- A row's tooltip on the whole row: the key, the gap and the value or bar, as tall as the row (Holger,
            -- 4 Dec 2026: "all tooltips to work on the complete row"; before, a text row's only on its key). Over the
            -- bar too, where it does what the bar does.
            if l.keyHover and l.keyHover:IsShown() then
                local h = l.keyHover
                h:ClearAllPoints()
                h:SetPoint("TOPLEFT", f.content, "TOPLEFT", colX + d.x, yy)
                local segs = l.nSegs and l.nSegs > 0       -- segments keep a tooltip each: the key alone then
                h:SetSize(segs and KEY_W or COL_W - 8 - d.x, l.rowH or BAR_H)
            end
            if l.graph and l.graph:IsShown() then
                l.graph:ClearAllPoints()
                l.graph:SetPoint("TOPLEFT", f.content, "TOPLEFT", colX + d.x, yy)
            end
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
            if l.graph then l.graph:Hide(); l.graph.caption:Hide() end
            l.nSegs = 0
        end
        for _, gf in ipairs(grids) do gf:Hide() end
        local nGrid = 0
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
            blockW[nBlocks] = nil
            if group.head then
                -- a table: a block of its own as wide as its columns, its bar as wide as it
                nGrid = nGrid + 1
                local gf = GridFrame(nGrid)
                local gw = 0
                if not closed then
                    local gh
                    gw, gh = DrawGrid(gf, group)
                    Mark("grid", gf, group.name, nil, 0)
                    y = y - gh - 8
                end
                blockW[nBlocks] = math.max(gw, COL_W)
                c:SetWidth(blockW[nBlocks])
            else
                c:SetWidth(INNER)
            end
            if not closed and not group.head then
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
        if o.topTabs then
            PlaceTopTabs(headH - 4)
            headH = headH - 4 + TOP_TAB_H + 10
        end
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
        local cols, wide = 1, 0
        for k = 1, maxCols do
            cols = k
            if Height(k) <= room then break end
        end
        -- A wide table makes the window wide anyway: about as many columns as fit under it
        for i = 1, nBlocks do if blockW[i] then wide = math.max(wide, blockW[i]) end end
        cols = math.max(cols, math.min(maxCols, math.floor(wide / (COL_W + COL_GAP) + 0.5)))

        local tallest, i, used = 0, 1, 1
        while i <= nBlocks do
            if blockW[i] then
                for j = blockFirst[i], blockFirst[i + 1] - 1 do Place(f.drawn[j], 0, tallest) end
                tallest, i = tallest + blockH[i], i + 1
            else
                local b = RunEnd(i)
                local limit = Fit(cols, i, b)
                local col, top, runH = 0, 0, 0
                for k = i, b do
                    if top > 0 and top + blockH[k] > limit then col, top = col + 1, 0 end
                    local colX = col * (COL_W + COL_GAP)
                    for j = blockFirst[k], blockFirst[k + 1] - 1 do Place(f.drawn[j], colX, tallest + top) end
                    top = top + blockH[k]
                    runH = math.max(runH, top)
                end
                used = math.max(used, col + 1)
                tallest, i = tallest + runH, b + 1
            end
        end
        f.columns = used

        local contentW = math.max(f.columns * COL_W + (f.columns - 1) * COL_GAP, wide)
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
        PR.Mouse(b, { click = TabClick, enter = TabEnter, leave = TipLeave, does = "select",
                      tip = function(self) return self.name ~= nil end,
                      name = function(self) return (self.name or "a player") .. "'s side tab" end,
                      state = function(self) return f.guid == self.guid end,
                      clickable = function(self) return self.guid ~= nil and self.guid ~= f.guid end,
                      remember = function() return f.guid end,
                      undo = function(_, guid)
                          if guid and guid ~= f.guid then f.guid, f.portraitFor = guid, nil; f.Refresh() end
                      end })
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

    -- A tooltip of ours still open: filled again when what it shows changed (a row fetched on hover arrived). Looked at
    -- on every tick, also when nothing else is redrawn: a tip stamp may ask for its row (PR.AskOnDemand).
    local function CheckTip()
        local tip = GameTooltip
        local owner = o.tipStamp and tip and tip.GetOwner and tip:IsShown() and tip:GetOwner()
        if owner and owner.allsetPanel == f and owner.tip ~= nil and owner:IsShown() then
            local a, b2 = o.tipStamp(owner.tip, f.guid)
            if a ~= owner.stampA or b2 ~= owner.stampB then TipEnter(owner) end
        end
    end

    -- The panel's update(guid) first (review PR 5, 5 Dec 2026: the window reads nothing from the game itself; the
    -- details and debug panels read the game rows into the cache there). false: the player isn't in the group any
    -- more, and the window hides.
    local function Update()
        if not f:IsShown() or not f.guid then return false end
        if o.update and o.update(f.guid) == false then f:Hide(); return false end
        return true
    end

    -- Build the model and draw it. The stamp (o.stamp) is taken before the model is built: a write the model itself
    -- causes moves it again, and the next tick draws once more rather than never.
    local function Redraw()
        if o.topTabs and not f.topTab then
            local saved = o.tabKey and PR.Setting(o.tabKey)
            f.topTab = o.topTabs[1]
            for _, name in ipairs(o.topTabs) do if name == saved then f.topTab = saved end end
        end
        if o.stamp then
            f.stamp1, f.stamp2, f.stamp3, f.stamp4 = o.stamp(f.guid)
            f.stampFor, f.stampTab = f.guid, f.topTab
        end
        local m = o.model(f.guid, Collapsed, f.topTab)
        if not m then f:Hide(); return end
        f.model = m
        f.redraws = (f.redraws or 0) + 1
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
        -- The side tabs only when they, the player shown or the window's height changed (m.tabsStamp; every time
        -- without one)
        if m.tabsStamp == nil or m.tabsStamp ~= f.tabsDrawn or f.guid ~= f.tabsGUID or f.height ~= f.tabsHeight then
            DrawTabs(m)
            f.tabsDrawn, f.tabsGUID, f.tabsHeight = m.tabsStamp, f.guid, f.height
        end
        CheckTip()
    end

    -- Always redrawn: when the panel opens, switches player or tab, on a click
    function f.Refresh()
        if Update() then Redraw() end
    end

    -- The twice-a-second look (and PR.Changed): with o.stamp, redrawn only when the stamp moved, the player or the tab
    -- changed; otherwise nothing is built or drawn (review PR 5: an idle panel did all its work every 0.5 s).
    function f.Tick()
        if not Update() then return end
        if o.stamp and f.stampFor == f.guid and f.stampTab == f.topTab then
            local a, b, c, d = o.stamp(f.guid)
            if a == f.stamp1 and b == f.stamp2 and c == f.stamp3 and d == f.stamp4 then CheckTip(); return end
        end
        Redraw()
    end

    -- Opens where it was last dragged to; until then where place(f) puts it, or in the middle
    function f.ShowFor(_, guid, place)
        if not guid then return end
        if f.guid ~= guid then f.portraitFor = nil end
        f.guid = guid
        f:ClearAllPoints()
        local pos = PR.Setting(o.posKey)
        if pos then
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
        if acc >= 0.5 then acc = 0; (o.refresh or f.Tick)() end
    end)
    return f
end

-- A picture laid over empty lines at the bottom of GameTooltip (review PR 4, 5 Dec 2026: written once for the item
-- scale, the bars' scales, the Condition strip and the Shift charts, which each had their own copy). w: its width.
-- It draws with lines, font strings, textures and framed icons it keeps and reuses (f.Line, f.Text, f.Rect, f.Icon;
-- f.Reset hides them all before a new drawing), then f.Place(height, lines) makes the room: that many empty lines
-- (by default one per 12 px), the tooltip at least w wide, the picture anchored 10 px in and 8 px up from its bottom
-- left corner. Not GameTooltip_InsertFrame: the game's code does arithmetic on the tooltip's lines, which can be secret
-- values, and errors once AllSet called it (Holger, in game, 3 Dec 2026). Nothing is written to GameTooltip itself, so
-- the game's tooltip stays untainted. It goes with the tooltip (hidden, or cleared for the next one), and gives back
-- the minimum width it set, so the next tooltip, AllSet's or the game's, isn't kept that wide.
local FONT_RGB = { GameFontNormal = { 1, 0.82, 0 }, GameFontNormalSmall = { 1, 0.82, 0 },
                   GameFontDisableSmall = { 0.5, 0.5, 0.5 } }
local WHITE_RGB = { 1, 1, 1 }
function PR.TooltipOverlay(w)
    local f = CreateFrame("Frame", nil, GameTooltip)
    f:SetSize(w, 20)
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
    -- c: the text's colour; without, the font's own (also for a font string that had another colour last time)
    local labels, tused = {}, 0
    function f.Text(font, x, y, text, point, width, c)
        tused = tused + 1
        local t = labels[tused]
        if not t then t = f:CreateFontString(nil, "OVERLAY", font); labels[tused] = t end
        if t.SetFontObject then t:SetFontObject(font) end
        if c or t.coloured then
            local rgb = c or FONT_RGB[font] or WHITE_RGB
            t:SetTextColor(rgb[1], rgb[2], rgb[3])
            t.coloured = c ~= nil
        end
        t:SetWidth(width or 0)
        t:SetJustifyH(point and point:find("RIGHT") and "RIGHT" or point and not point:find("LEFT") and "CENTER" or "LEFT")
        t:SetWordWrap(width ~= nil)
        t:ClearAllPoints(); t:SetPoint(point or "TOPLEFT", f, "TOPLEFT", x, y)
        t:SetText(text); t:Show()
        return t
    end
    local rects, rused = {}, 0
    function f.Rect(x, y, rw, rh, c, layer)
        rused = rused + 1
        local t = rects[rused]
        if not t then t = f:CreateTexture(nil, layer or "ARTWORK"); rects[rused] = t end
        t:SetDrawLayer(layer or "ARTWORK")
        t:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
        t:ClearAllPoints(); t:SetPoint("TOPLEFT", f, "TOPLEFT", x, y); t:SetSize(rw, rh); t:Show()
        return t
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
    function f.Place(height, n)
        f:SetSize(w, height)
        for _ = 1, n or math.ceil(height / 12) do GameTooltip:AddLine(" ") end
        if GameTooltip.SetMinimumWidth then GameTooltip:SetMinimumWidth(w) end
        f.widened = true
        f:SetParent(GameTooltip)
        f:ClearAllPoints()
        f:SetPoint("BOTTOMLEFT", GameTooltip, "BOTTOMLEFT", 10, 8)
        f:Show()
    end
    local function Off()
        f:Hide()
        if f.widened then
            f.widened = false
            if GameTooltip.SetMinimumWidth then GameTooltip:SetMinimumWidth(0) end
        end
    end
    GameTooltip:HookScript("OnHide", Off)
    GameTooltip:HookScript("OnTooltipCleared", Off)
    f:Hide()
    return f
end
