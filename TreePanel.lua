-- Layer: presentation
-- AllSet: the window the details panel is made of, in the game's own window (ButtonFrameTemplate) with the character
-- windows' header. Each category is a header plate like the character window's stat groups, its name centred, always
-- open, nothing to click; keys on the left in gold, values right-aligned, every other row on a faint stripe. The
-- categories flow, in order, into as few columns as it takes to fit the screen's height, as many as the screen is
-- wide; the window is as tall as the tree. Dragged anywhere, it opens there from then on. It only formats: a model
-- says what to show, and text is never cut short. (On 6 Dec 2026 went what only others used: collapsible category
-- bars, subcategories, row icons, rows of small bars and comma lists, the debug panel's; the class-coloured headline,
-- paragraphs, a column cap and the scroll bar, the changelog window's, which is the game's tree list now.)
local _, ns = ...
local PR = ns.PR
local Motion = PR.Motion
local WHITE = { 1, 1, 1 }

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
        e[1], e[2], e[3], e[4], e[5], e[7], e[9], e[10], e[11] = k, v, nil, nil, nil, nil, nil, nil, nil
        e[12], e[16], e[17], e[18] = nil, nil, nil, nil
        return e
    end
    function p.L()
        usedL = usedL + 1
        local t = lists[usedL]
        if not t then t = {}; lists[usedL] = t end
        for i = #t, 1, -1 do t[i] = nil end
        t.name, t.rows = nil, nil
        return t
    end
    -- A row; returns it, so that p.Look can give its value a text colour
    function p.Add(rows, k, v)
        local e = p.E(k, v)
        rows[#rows + 1] = e
        return e
    end
    -- A row whose value is a bar: filled part of total, in color ({ r, g, b }), with text on it; tail (optional, with
    -- tailColor) a solid stretch in that colour right after the fill (the Quest log: the quests not yet ready to turn
    -- in, light gun metal, Holger, 7 Dec 2026)
    function p.Bar(rows, k, text, part, total, color, tail, tailColor)
        local e = p.Add(rows, k, text)
        e[3], e[4], e[5], e[16], e[17] = part, total, color, tail, tailColor
        return e
    end
    -- A bar row's track colour while it is empty (PR.PaintBar's emptyColor)
    function p.EmptyTrack(e, color)
        e[18] = color
        return e
    end
    -- A row's value's text colour ({ r, g, b })
    function p.Look(e, color)
        e[7] = color
        return e
    end
    -- A row that is the game's character window's equipment slots around the player's class crest (p.Cell adds one slot): the slot
    -- number, its icon (a file ID or path), border and corner text colours ({ r, g, b }), the corner text, dashed (a
    -- slot not usable yet), empty (the icon dimmed), what its tooltip shows, and a bar up its inner side: how full (0 to
    -- 1, nil for none) and its colour, upgrade (Pawn's upgrade arrow in its top left corner) and hammer (the repair
    -- hammer in its top right corner: "warn" orange, "bad" red, nil for none)
    function p.Doll(rows)
        local e = p.Add(rows, "", "")
        e[11] = p.L()
        return e
    end
    function p.Cell(e, slot, icon, border, text, textColor, dashed, empty, tip, bar, barColor, upgrade, hammer)
        local c = p.E(slot, text)
        c[3], c[4], c[5], c[6], c[7], c[10] = icon, border, textColor, dashed, empty, tip
        c[8], c[9], c[12], c[13] = bar, barColor, upgrade or false, hammer or false
        e[11][#e[11] + 1] = c
        return c
    end
    -- What the tooltip of a row's key shows (handed to the panel's tooltip function)
    function p.KeyTip(e, tip) e[9] = tip; return e end
    function p.Grp(name, rows)
        local g = p.L()
        g.name, g.rows = name, rows
        return g
    end
    function p.Reuse() usedE, usedL = 0, 0 end
    return p
end

-- A value shown as a bar, as low as a row of text: a flat fill in its colour on a dark track with a thin dark border,
-- the text centred on it (the details panel's rows, and the party panel's cells, 9 Dec 2026). width: the bar's.
PR.BAR_H = 14
-- Every fill flat, one colour at any length, no texture (Holger, 8 Dec 2026: "no emboss", every bar like the
-- empty ones; the modern unit frames' health fill atlas until then, whose dark-to-light gradient and dark inner
-- edge were stretched over each fill's length: a short fill a squeezed stub, the Quest log's open quests dark
-- again after the green, a full bar embossed and an empty one flat)
local FLAT = "Interface\\Buttons\\WHITE8x8"
function PR.NewBar(parent, width)
    local b = CreateFrame("StatusBar", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    b:SetSize(width, PR.BAR_H)
    b.width = width
    b:SetStatusBarTexture(FLAT)
    if b.SetBackdrop then
        b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        b:SetBackdropColor(0, 0, 0, 0.6)
        b:SetBackdropBorderColor(0, 0, 0, 1)
    end
    -- an empty bar (0 left, Broken): the whole track in a dark shade of its colour, as the paper doll's empty slots, so
    -- a red 0 shows red (Holger's screenshot, 7 Dec 2026: Plain food "0 left" red in the hover, black on the panel).
    -- The fill's own rectangle, edge to edge over the rim as the fill and the tail are (Holger's pick A, 10 Dec 2026:
    -- 1 unit inside the rim until then, an empty bar 12 high in a black frame beside 14-high fills)
    b.empty = b:CreateTexture(nil, "ARTWORK", nil, -1)
    b.empty:SetAllPoints(b)
    b.empty:Hide()
    b.tail = b:CreateTexture(nil, "ARTWORK")     -- p.Bar's tail: the fill texture in the tail's colour
    b.tail:Hide()
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    local file, size = b.text:GetFont()       -- outlined: readable over the fill's bright edge (found in game)
    if file then b.text:SetFont(file, size, "OUTLINE") end
    b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
    return b
end
-- What Motion draws on a bar (PR.PaintBar): its fill as a share of the track, its tail (the Quest log's open quests:
-- the same flat fill in the tail's colour, right after the fill as drawn, as long as its share of the track), and its
-- colour, a part at a time; the empty shade only once the fill drawn is 0
local function ApplyTailPlace(b)
    local n = b.drawnTail or 0
    if n <= 0 or not b.tailColor then b.tail:Hide(); return end
    b.tail:ClearAllPoints()
    b.tail:SetPoint("TOPLEFT", b, "TOPLEFT", b.width * math.min(b.drawnFill or 0, 1), 0)
    b.tail:SetSize(b.width * n, PR.BAR_H)
    b.tail:Show()
end
local function ApplyBarColor(b)
    local c = b.drawnColor
    b:SetStatusBarColor(c[1], c[2], c[3])
    local e = b.emptyColor
    local s = b.emptyShade or {}       -- the empty track's colour as drawn (read through the interface)
    b.emptyShade = s
    if e then s[1], s[2], s[3] = e[1], e[2], e[3]
    else s[1], s[2], s[3] = c[1] * 0.45, c[2] * 0.45, c[3] * 0.45 end
    b.empty:SetColorTexture(s[1], s[2], s[3])
end
local function ApplyFill(b, v)
    b.drawnFill = v
    b:SetValue(v * b.total)
    b.empty:SetShown(v <= 0 and not b.tailPart)
    ApplyTailPlace(b)
end
local function ApplyTail(b, v) b.drawnTail = v; ApplyTailPlace(b) end
local function ApplyRed(b, v) b.drawnColor[1] = v; ApplyBarColor(b) end
local function ApplyGreen(b, v) b.drawnColor[2] = v; ApplyBarColor(b) end
local function ApplyBlue(b, v) b.drawnColor[3] = v; ApplyBarColor(b) end
-- What a bar shows: text on it, part of total filled in color ({ r, g, b }), and an optional tail (in tailColor), in
-- the window owner that moves (Motion.lua) under key: the fill and the tail glide (kind bar, as a share of the track,
-- so a new total moves them too), the colour glides (kind color), the text counts or flips (kind text). The first
-- paint of a key, a window opening or switching player, or motion off: all at once. (Since 9 Dec 2026 every bar moves:
-- the details panel's too, value change animations PR 4.) emptyColor ({ r, g, b }, optional): the track's colour while
-- the bar is empty, in place of the dark shade of its colour (a food or potion bar with no grade: Holger, 9 Dec 2026,
-- "0 left" on a gun metal shade too dark to see read as a missing bar).
function PR.PaintBar(b, text, part, total, color, tail, tailColor, owner, key, emptyColor)
    total = math.max(1, total)
    b:SetMinMaxValues(0, total)
    b.wantColor = color             -- the colour it should be drawn in (read through the interface)
    b.total = total
    local from = math.min(part, total)
    local n = tail and math.min(tail, total - from) or 0
    b.tailPart = n > 0 and tail or nil
    b.tailColor = tailColor
    if tailColor then b.tail:SetColorTexture(tailColor[1], tailColor[2], tailColor[3]) end
    if b.drawnFill then ApplyFill(b, b.drawnFill) end          -- the fill as drawn, on the new scale
    b.drawnColor = b.drawnColor or { color[1], color[2], color[3] }
    if b.emptyColor ~= emptyColor then
        b.emptyColor = emptyColor
        ApplyBarColor(b)                -- the empty track's colour, as drawn: it shows only while the fill drawn is 0
    end
    local M = PR.Motion
    M.To(owner, key, "fill", math.max(0, from) / total, "bar", ApplyFill, b)
    M.To(owner, key, "tail", math.max(0, n) / total, "bar", ApplyTail, b)
    M.To(owner, key, "red", color[1], "color", ApplyRed, b)
    M.To(owner, key, "green", color[2], "color", ApplyGreen, b)
    M.To(owner, key, "blue", color[3], "color", ApplyBlue, b)
    M.Text(owner, key, b.text, text, "text")
end

local PAD = 12
local COL_GAP = 16
local CAT_H = 24                             -- the smallest height of a header plate

-- A new panel. o:
--   frameName     the global name of the frame ("AllSetDetailsPanel")
--   posKey        the setting (Settings.lua) that keeps where it was dragged to ("detailsPos")
--   keyW, valueW  the widths of the key and value columns
--   crestSize         the paper doll's class crest's size (128); its width follows the column (DOLL_W)
--   figureW           the width of the player's 3D character between the slots (none without)
--   model         function(guid) -> { name, class, groups = { { name, rows = { { key, value } } } } } or nil when the
--                 player isn't in the group any more
--   refresh       what is called twice a second (f.Tick when not given)
--   update        function(guid) called before every redraw and tick: reads what the game shows into the cache
--                 (Game.lua); false when the player isn't in the group any more (the window hides)
--   stamp         function(guid) -> up to five values that change whenever anything the model shows does: f.Tick
--                 builds and draws only when they moved (without it, on every tick); the model's tabsStamp does the
--                 same for the side tabs
--   tooltip       function(tip, guid) that fills GameTooltip for a row or paper doll slot the mouse is on (p.KeyTip,
--                 p.Cell; a bar row's KeyTip is on its bar too)
--   tipStamp      function(tip, guid) -> two values that change when that tooltip's content does: on every redraw
--                 while the mouse stays on it, the tooltip is filled again when they changed (a row fetched on hover)
--   click         function(tip, guid) for a left click on a row with a tooltip (its key, or its bar on a bar row)
--   selected      function(tip, guid) -> true for the row to show as open (a gold outline): what a click opened
--   textKind      function(key, tip) -> how a row's words move when they change (Motion.KINDS: text, perf, snap)
-- Returns the frame, with f.Refresh() (always redraws), f.Tick() (redraws when the stamp moved) and f:ShowFor(guid,
-- place).
function PR.NewTreePanel(o)
    local KEY_W, VALUE_W = o.keyW, o.valueW
    local PLATE_X = 10                         -- where the keys start under a header plate
    local COL_W = PLATE_X + KEY_W + 12 + VALUE_W + 8
    local WIDTH = COL_W + 2 * PAD

    -- The details panel is a window of the game's own kind (Holger, 3 Dec 2026: like the Character and Reputation
    -- windows): ButtonFrameTemplate, its frame, dark brown background, title bar, portrait and close button. Without
    -- the template (C_XMLUtil doesn't know it), the panel's own dark frame.
    local window = C_XMLUtil and C_XMLUtil.GetTemplateInfo
                   and C_XMLUtil.GetTemplateInfo("ButtonFrameTemplate") and true or false
    local f = CreateFrame("Frame", o.frameName, UIParent,
                          window and "ButtonFrameTemplate" or (BackdropTemplateMixin and "BackdropTemplate" or nil))
    f.window = window
    if window and ButtonFrameTemplate_HideButtonBar then ButtonFrameTemplate_HideButtonBar(f) end
    f:SetSize(WIDTH, 200)
    PR.Stacked(f)                              -- DIALOG; behind another window of AllSet's in front of it (Mouse.lua)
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
    -- The character window's portrait over the top left corner (the template's, or a round one in a gold ring); header
    -- A (Header.lua) beside it: the level on its rim, the envelope on its edge, the name, the class and readiness
    -- phrase, the zone and the Hearthstone, the experience bar along the header's bottom edge
    local PORTRAIT, PORTRAIT_OUT, BOTTOM = 64, 12, PAD
    -- from the inset's top edge (the experience bar's lowest pixel) to the first category (Holger, 9 Dec 2026: "proper
    -- padding between the header background and the first category")
    local INSET_GAP = 10
    do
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
        -- the header's widgets on a layer above the template's frame, whose title bar art covers the window's own text
        -- (found in game, 3 Dec 2026), and above its portrait: the template sets its parts' levels itself (seen in game,
        -- 9 Dec 2026: the border 500, the portrait 400, the title bar and the close button 510), so 20 over
        -- the window left the name, the level and the envelope under them
        f.titleLayer = CreateFrame("Frame", nil, f)
        f.titleLayer:SetPoint("TOPLEFT", f, "TOPLEFT", -PORTRAIT_OUT, PORTRAIT_OUT)
        f.titleLayer:SetSize(WIDTH, 100)
        local top = f:GetFrameLevel() + 19
        local parts = { f:GetChildren() }
        for _, k in ipairs({ "PortraitContainer", "TitleContainer", "CloseButton" }) do parts[#parts + 1] = rawget(f, k) end
        for _, part in ipairs(parts) do
            if part ~= f.titleLayer and part.GetFrameLevel then top = math.max(top, part:GetFrameLevel()) end
        end
        f.titleLayer:SetFrameLevel(top + 1)
    end

    -- The tree sits below the header, the window as tall as the tree, no scroll bar (Holger, 3 Dec 2026)
    f.scroll = CreateFrame("ScrollFrame", nil, f)
    f.content = CreateFrame("Frame", nil, f.scroll)
    f.content:SetWidth(INNER)
    f.scroll:SetScrollChild(f.content)

    -- The plates and the rows, keyed by what they show (a plate by its category's name, a row by its key in its
    -- category): another player, or a row coming or going above, never hands one row's widgets to another
    local cats, lines = {}, {}        -- what the last redraw drew, in order
    f.cats, f.lines = cats, lines
    f.drawn = {}        -- what the last redraw showed, in order: { kind = "cat" | "row", obj, path }
    f.drawnCount = 0

    -- A category: the character window's header plate, the name centred, nothing to click (the game's atlas when it
    -- has it, a plate drawn like it when it doesn't)
    local PLATE, STRIPE = "UI-Character-Info-Title", "UI-Character-Info-Line-Bounce"
    local function Atlas(name) return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) and true end
    local function NewPlate()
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
        b.frame = b
        return b
    end
    -- A plate or a row comes in from nothing and goes out to nothing (Motion.KINDS enter and leave, 0.4 s): one that
    -- goes takes no mouse, fades out where it is (a row keeps its place among its category's rows), then is released
    local catList = PR.Motion.List(f, "cat:", NewPlate, function(b) b:Hide() end, "enter", "leave")
    f.catList = catList

    -- A row: its own frame, at its place in the tree (where Motion moves it, and what fades it), holding the key, the
    -- value or bar, the stripe, the hover, the outline and the paper doll in their places inside the row
    local function NewLine()
        local fr = CreateFrame("Frame", nil, f.content)
        fr:SetSize(COL_W, 1)
        local l = { frame = fr, key = Text(fr, "GameFontNormalSmall", KEY_W),
                    value = Text(fr, "GameFontHighlightSmall", VALUE_W, "RIGHT") }
        l.value:SetPoint("TOPRIGHT", fr, "TOPLEFT", COL_W - 8, 0)
        local t = fr:CreateTexture(nil, "BACKGROUND")      -- the faint stripe behind every other row
        if Atlas(STRIPE) then t:SetAtlas(STRIPE); t:SetAlpha(0.3) else t:SetColorTexture(1, 1, 1, 0.05) end
        t:SetPoint("TOPLEFT", fr, "TOPLEFT", 0, 4)
        t:SetWidth(COL_W)
        t:Hide()
        l.stripe = t
        return l
    end
    -- A row whose key is gone: every part hidden, the paper doll too, and Motion forgets what its parts drew (the
    -- line goes back to the pool; its key's next widget is drawn in place)
    local function ReleaseLine(l)
        if l.kValue then
            PR.Motion.Forget(f, l.kValue); PR.Motion.Forget(f, l.kBar)
            l.keysFor, l.kValue, l.kBar = nil, nil, nil
        end
        if l.dollCells then
            for _, c in ipairs(l.dollCells) do
                if c.slotKey then PR.Motion.Forget(f, c.slotKey) end
                c.slot, c.slotKey = nil, nil
            end
        end
        l.keyText = nil
        l.frame:Hide()
        l.key:Hide(); l.value:Hide(); l.stripe:Hide()
        if l.bar then l.bar:Hide(); l.bar.tip = nil end
        if l.keyHover then l.keyHover.tip = nil; l.keyHover:Hide() end
        if l.sel then l.sel:Hide() end
        if l.doll then l.doll:Hide() end
    end
    -- One list of rows per category (f.lineLists[name]), each row keyed by its key; a key that comes twice in one
    -- category is the same key with "#2", "#3" after it
    local lineLists = {}
    f.lineLists = lineLists
    local function LineList(name)
        local list = lineLists[name]
        if not list then
            list = PR.Motion.List(f, "row:" .. name .. "/", NewLine, ReleaseLine, "enter", "leave")
            lineLists[name] = list
        end
        return list
    end
    local seenKey, dupKey = {}, {}
    local function RowKey(k)
        local n = (seenKey[k] or 0) + 1
        seenKey[k] = n
        if n == 1 then return k end
        local d = dupKey[k]
        if not d then d = {}; dupKey[k] = d end
        if not d[n] then d[n] = k .. "#" .. n end
        return d[n]
    end

    -- Tooltips: the game's GameTooltip, filled by o.tooltip with what the model handed over (self.tip)
    local function TipEnter(self)
        if not (o.tooltip and self.tip ~= nil and GameTooltip) then return end
        GameTooltip:SetOwner(self, self.place and "ANCHOR_NONE" or self.anchor or "ANCHOR_RIGHT")
        if o.tipStamp then self.stampA, self.stampB = o.tipStamp(self.tip, f.guid) end
        o.tooltip(self.tip, f.guid)
        GameTooltip:Show()
        PR.FitTooltip()       -- the game sizes a wrapped line's box a few px short of its text (Ranged slot, 223-alpha)
        if self.place then self.place(GameTooltip) end      -- placed once it is filled: its size decides where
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
    -- What the tooltip checks compare a row's tooltip with (TooltipChecks.lua): the row as drawn (key, text, colour),
    -- every row of the panel, a slot's bar; nil for a tooltip they don't read (o.tipKind)
    local function DrawnRow(l)
        local key = l.key:GetText()
        if not (l.key:IsShown() and key and key ~= "") then return nil end
        local d = { key = PR.PlainText(key) }
        if l.bar and l.bar:IsShown() then
            d.text = l.bar.text:GetText() or ""
            d.tail = l.bar.tailPart                -- a solid tail: the Quest log's open quests
            local r, g, b = l.bar:GetStatusBarColor()
            d.color = { r, g, b }
        else
            d.text = l.value:GetText() or ""
            d.color = PR.TextColor(d.text, l.value:GetTextColor())
        end
        d.text = PR.PlainText(d.text)
        return d
    end
    function f.DrawnRows()
        local out = {}
        for i = 1, f.drawnCount or 0 do
            local d = f.drawn[i]
            local row = d.kind == "row" and DrawnRow(d.obj)
            if row then out[#out + 1] = row end
        end
        return out
    end
    local function Agree(self)
        local kind = o.tipKind and self.tip ~= nil and o.tipKind(self.tip)
        if not kind then return nil end
        local ctx = { kind = kind, rows = f.DrawnRows(), id = self.tip }
        if self == f.sub3Hover then
            local text = f.sub3:GetText() or ""
            ctx.row = { key = "", text = PR.PlainText(text), color = PR.TextColor(text, f.sub3:GetTextColor()) }
            ctx.name = "Readiness"
        elseif self.headName then              -- the envelope, the experience bar, the Hearthstone: the header as drawn
            ctx.head = f.head.Drawn()
            ctx.name = self.headName
        elseif self.line then
            ctx.row = DrawnRow(self.line)
        elseif self.barFill ~= nil then        -- a paper doll slot: its bar, as drawn
            local track = math.max(1, (self.track:GetHeight() or 0) - 2)
            ctx.fill = self.fill:IsShown() and (self.fill:GetHeight() or 0) / track or 0
            ctx.fillColor = self.barColor
        end
        return ctx
    end
    local function RowSpec(name)
        return { enter = TipEnter, leave = TipLeave, up = RowClick, tip = HasTip, does = "toggle", agree = Agree,
                 clickable = function(self)
                     return o.click ~= nil and self.tip ~= nil and o.clickable ~= nil and o.clickable(self.tip)
                 end,
                 state = function(self) return o.selected ~= nil and o.selected(self.tip, f.guid) or false end,
                 name = function() local a, b = name(); return a and (PR.PlainText(a) .. b) end }
    end

    -- A value shown as a bar (PR.NewBar, below), made the first time a row needs one
    local BAR_H = PR.BAR_H
    local function Bar(l)
        if not l.bar then
            local b = PR.NewBar(l.frame, VALUE_W)
            b:SetPoint("TOPRIGHT", l.frame, "TOPLEFT", COL_W - 8, 0)
            b:EnableMouse(true)                          -- the row's tooltip (p.KeyTip), when it has one
            PR.Mouse(b, RowSpec(function() return l.key:GetText(), " bar" end))
            b.allsetPanel = f
            b.line = l
            l.bar = b
        end
        return l.bar
    end


    -- An invisible frame over the whole row, for its tooltip (Holger, 4 Dec 2026: "all tooltips to work on the
    -- complete row"; before, a text row's only on its key): the key, the gap and the value or bar, as tall as the row
    -- (ApplyRowH). Over the bar too, where it does what the bar does.
    local function KeyHover(l)
        if not l.keyHover then
            local h = CreateFrame("Frame", nil, l.frame)
            h:SetPoint("TOPLEFT", l.frame, "TOPLEFT", PLATE_X, 0)
            h:SetSize(COL_W - 8 - PLATE_X, l.rowH or BAR_H)
            h:EnableMouse(true)
            PR.Mouse(h, RowSpec(function() return l.key:GetText(), "" end))
            h.allsetPanel = f
            h.line = l
            l.keyHover = h
        end
        return l.keyHover
    end

    -- Header A (Header.lua). Its hovers: the readiness phrase (m.phraseTip: the readiness phrase's, Holger, 6 Dec 2026),
    -- the envelope, the experience bar, the Location (the zone, with the Hearthstone). The readiness tooltip goes above
    -- the whole window, clear of the portrait; beside it (the bag window's side) when the screen has no room above.
    -- Never over the header: the game's tooltip is see-through, and the name, level and location showed through it
    -- (Holger's screenshot, 7 Dec 2026).
    local PORTRAIT_OVER = 8                                  -- the portrait's ring above the window's top edge
    local function PlaceAbove(self, T)
        T:ClearAllPoints()
        local left, bottom, width, height = f:GetRect()
        local screenH = UIParent:GetHeight()
        local h = T:GetHeight() or 0
        if not (bottom and height and screenH) or screenH - (bottom + height) >= h + PORTRAIT_OVER then
            T:SetPoint("BOTTOM", f, "TOP", 0, PORTRAIT_OVER)
            self.placed = "above"
            return
        end
        local screenW, tipW = UIParent:GetWidth(), T:GetWidth() or 0
        if left and width and screenW then
            local right, before = screenW - (left + width + (f.tabsW or 0) + 4), left - 4
            if right < tipW and before > right then
                T:SetPoint("TOPRIGHT", f, "TOPLEFT", -4, 0)
                self.placed = "left"
                return
            end
        end
        T:SetPoint("TOPLEFT", f, "TOPRIGHT", (f.tabsW or 0) + 4, 0)
        self.placed = "right"
    end
    local function HeadHover(name)
        local h = CreateFrame("Frame", nil, f.titleLayer)
        h:EnableMouse(true)
        h:SetFrameLevel(f.titleLayer:GetFrameLevel() + 1)       -- above the template's title layer
        h.allsetPanel = f
        h.place = function(T) PlaceAbove(h, T) end
        h:Hide()
        if name == "Readiness" then                             -- named by its phrase
            PR.Mouse(h, RowSpec(function() return f.sub3:GetText(), "" end))
        else
            h.headName = name
            PR.Mouse(h, RowSpec(function() return name, "" end))
        end
        return h
    end
    f.head = PR.NewHeader(f.titleLayer, "large", HeadHover, f.portrait)
    f.title, f.sub1, f.sub2, f.sub3, f.sub3Hover = f.head.name, f.head.class, f.head.zone, f.head.phrase,
                                                   f.head.phraseHover

    -- The equipment slots as the game's character window places them and draws them (Holger, 3 Dec 2026: the game's
    -- own slot frames), around the class crest: left, right, then the weapons centred below. The sizes are the game's
    -- (PaperDollFrame.xml): 37 px item buttons 4 px apart, the weapons 5 px apart (7 here since
    -- 4 Dec 2026, Holger: room for their wear & tear bar, 7 px like the others), each in its frame from
    -- Char-Paperdoll-Parts (left 49 x 44, right 50 x 44, the weapons 42 x 53 with end pieces left and right).
    local CELL, CELL_GAP, WEAPON_GAP, FIG_SIZE = 37, 4, 7, o.crestSize or 128
    local CIRCLES = "Interface\\TargetingFrame\\UI-Classes-Circles"
    -- The doll's slot frames (their art reaches past each item button: 4 px of the retail parts, 5 of the test client's
    -- atlas, about 9 of Forever's own) start at the keys' left edge and end at the bars' right edge (Holger, 8 and 9
    -- Dec 2026, the 229 design review: 7 px in and 9 px short in the test client; 233-alpha's fixed 4 px sat 5 px
    -- outside on both sides in the game). The reach is read from the frame parts the first
    -- time the doll is made (Layout, below)
    local DOLL_W, DOLL_X = COL_W - PLATE_X - 8, PLATE_X
    local WEAPONS_Y = 8 * (CELL + CELL_GAP) + 8   -- clear of the left and right frames: a weapon's frame starts 8 px above it
    local DOLL_H = WEAPONS_Y + CELL + 8
    -- room between the row above (Fit) and the slots' frames (Holger, 9 Dec 2026: "proper padding between gear slots
    -- and the Fit row"; they nearly touched)
    local DOLL_TOP = 6
    local FIG_Y = (8 * (CELL + CELL_GAP) - CELL_GAP) / 2     -- the middle of the two columns
    local DOLL_LEFT, DOLL_RIGHT, DOLL_BOTTOM = { 1, 2, 3, 15, 5, 4, 19, 9 }, { 10, 6, 7, 8, 11, 12, 13, 14 }, { 16, 17, 18 }
    local CELL_AT, CELL_SIDE = {}, {}
    for _, slot in ipairs(DOLL_LEFT) do CELL_SIDE[slot] = "left" end
    for _, slot in ipairs(DOLL_RIGHT) do CELL_SIDE[slot] = "right" end
    for _, slot in ipairs(DOLL_BOTTOM) do CELL_SIDE[slot] = "bottom" end
    -- How far a slot's frame parts reach past the item button on the doll's outer side (parts placed on the button
    -- only; one placed on another part is left out)
    local FrameParts                  -- below
    local function Fraction(point)
        return point:find("LEFT", 1, true) and 0 or point:find("RIGHT", 1, true) and 1 or 0.5
    end
    local function Reach(parts, side)
        local over = 0
        for _, part in ipairs(parts or {}) do
            for _, pt in ipairs(part.points or {}) do
                if pt[2] == 0 and part.w then
                    local left = Fraction(pt[3]) * CELL + (pt[4] or 0) - Fraction(pt[1]) * part.w
                    over = math.max(over, side == "left" and -left or left + part.w - CELL)
                end
            end
        end
        return over
    end
    local laidOut = false
    local function Layout()
        if laidOut then return end
        laidOut = true
        local overL, overR = Reach(FrameParts(DOLL_LEFT[1], "left"), "left"), Reach(FrameParts(DOLL_RIGHT[1], "right"), "right")
        DOLL_X, DOLL_W = PLATE_X + overL, COL_W - PLATE_X - 8 - overL - overR
        for i, slot in ipairs(DOLL_LEFT) do CELL_AT[slot] = { 0, (i - 1) * (CELL + CELL_GAP) } end
        for i, slot in ipairs(DOLL_RIGHT) do CELL_AT[slot] = { DOLL_W - CELL, (i - 1) * (CELL + CELL_GAP) } end
        local bottomX = math.floor((DOLL_W - (3 * CELL + 2 * WEAPON_GAP)) / 2)
        for i, slot in ipairs(DOLL_BOTTOM) do
            CELL_AT[slot] = { bottomX + (i - 1) * (CELL + WEAPON_GAP), WEAPONS_Y }
        end
    end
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
    function FrameParts(slot, side)
        local parts = gameFrames[slot]
        if parts == nil then parts = ReadGameFrame(slot) or false; gameFrames[slot] = parts end   -- read once
        if parts then return parts, "game" end
        local a = AtlasFrame()
        if a then return a, "atlas" end
        return SLOT_FRAME[slot] or SLOT_FRAME[side], "retail"
    end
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
            c.hammer = PR.HammerMark(c, 16)                    -- a worn item: the repair hammer (Badges.lua)
            c.hammer:SetAlpha(0)
            c.text = c:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
            c.text:SetPoint("BOTTOMRIGHT", -3, 3)
            c:SetFrameLevel((doll:GetFrameLevel() or 0) + 2)
            c:EnableMouse(true)
            PR.Mouse(c, { enter = TipEnter, leave = TipLeave, tip = HasTip, agree = Agree,
                          name = function(self) return self.slot and PR.SlotName(self.slot) .. " slot" end })
            l.dollCells[i] = c
        end
        return l.dollCells[i]
    end
    local function Doll(l)
        if not l.doll then
            Layout()
            local d = CreateFrame("Frame", nil, l.frame)
            d:SetSize(DOLL_W, DOLL_H)
            d:SetPoint("TOPLEFT", l.frame, "TOPLEFT", DOLL_X, -4 - DOLL_TOP)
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
    -- A slot's bar as Motion draws it: the fill's height, hidden at 0 (each slot's channels go by SLOT_KEY)
    local SLOT_KEY = {}
    for slot = 1, 19 do SLOT_KEY[slot] = "slot " .. slot end
    local function ApplyHammer(c, a) c.hammer:SetAlpha(a) end
    local function ApplySlotFill(c, h)
        c.drawnFill = h
        if h >= 0.5 and c.fillOn then c.fill:SetHeight(h); c.fill:Show() else c.fill:Hide() end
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
                PR.GameAPI.SetModelUnit(ch, unit)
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
            local sk = SLOT_KEY[cell[1]]
            if c.slot ~= cell[1] then
                c.slot, c.slotKey = cell[1], sk
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", d, "TOPLEFT", at[1], -at[2])      -- snap: each slot has its one place
            end
            local parts = FrameParts(cell[1], CELL_SIDE[cell[1]])
            if c.frameParts ~= parts then DressFrame(c, parts) end
            c.icon:SetTexture(cell[3])
            c.icon:SetDesaturated(cell[7] and true or false)
            c.icon:SetAlpha(cell[7] and 0.35 or 1)              -- snap: an empty slot's icon, as the item changes
            local b = cell[4]
            c.quality:SetShown(b and not cell[6] and true or false)
            if b then c.quality:SetVertexColor(b[1], b[2], b[3]) end
            for _, t in ipairs(c.dashes) do
                if b then t:SetColorTexture(b[1], b[2], b[3]) end
                t:SetShown(cell[6] and true or false)
            end
            local tc = cell[5] or WHITE
            Motion.Text(f, sk, c.text, cell[2] or "", "text", tc[1], tc[2], tc[3])
            local fill, fc = cell[8], cell[9]
            c.track:SetShown(fill ~= nil)
            local side = CELL_SIDE[cell[1]]
            if fill ~= nil and c.barSide ~= side then
                local bw, gap = CELL_BAR[side][1], CELL_BAR[side][2]
                c.track:ClearAllPoints()
                c.track:SetSize(bw, CELL)                                    -- snap: the bar's side, once per slot
                if side == "left" then c.track:SetPoint("TOPLEFT", c, "TOPRIGHT", gap, 0)   -- snap: once per slot
                else c.track:SetPoint("TOPRIGHT", c, "TOPLEFT", -gap, 0) end              -- snap: once per slot
                c.fill:ClearAllPoints()
                c.fill:SetPoint("BOTTOMLEFT", c.track, "BOTTOMLEFT", 1, 1)  -- snap: the bar's side, once per slot
                c.fill:SetWidth(bw - 2)                                      -- snap: the bar's side, once per slot
                c.dark:ClearAllPoints()
                c.dark:SetPoint("BOTTOMLEFT", c.track, "BOTTOMLEFT", 1, 1)  -- snap: the bar's side, once per slot
                c.dark:SetSize(bw - 2, CELL - 2)                             -- snap: the bar's side, once per slot
                c.barSide = side
            end
            -- nothing left (an item at 0%, an empty slot the player could fill): the whole bar in a dark shade of the
            -- bar's colour, inside the same black border as a filled bar, so it is as wide as the others. The fill
            -- glides to its height (kind bar), its colour at once
            c.track:SetColorTexture(0, 0, 0, 0.9)
            c.fillOn = fill ~= nil and fc ~= nil
            if fc then c.fill:SetColorTexture(fc[1], fc[2], fc[3]) end
            Motion.To(f, sk, "fill", (fill and fc and fill > 0) and (CELL - 2) * math.min(fill, 1) or 0, "bar",
                      ApplySlotFill, c)
            c.dark:SetShown(fill == 0 and fc ~= nil)
            if fill == 0 and fc then c.dark:SetColorTexture(fc[1] * 0.45, fc[2] * 0.45, fc[3] * 0.45) end
            c.arrow:SetShown(cell[12] and true or false)
            -- the hammer fades in and out (kind fade), its ring's colour at once
            if cell[13] then PR.PaintHammer(c.hammer, cell[13]) end
            Motion.To(f, sk, "hammer", cell[13] and 1 or 0, "fade", ApplyHammer, c)
            c.tip = cell[10]
            c.barFill, c.barColor = fill, fc          -- what the tooltip checks compare its Fit with
            c:Show()
        end
        for i = #cells + 1, #l.dollCells do l.dollCells[i]:Hide(); l.dollCells[i].tip = nil end
        d:Show()
    end

    local function H(fs) return math.ceil(fs:GetStringHeight() or 12) end

    -- What Motion draws (Holger, 9 Dec 2026, value change animations PR 4): a row's, plate's or notice's place in the
    -- tree (x and y, kind layout), a row's height (its stripe, its key centred on it, its hover), an alpha (a row or
    -- plate coming in from nothing, going out to nothing: kinds enter and leave)
    local function ApplyAnchor(item)
        item.frame:ClearAllPoints()
        item.frame:SetPoint("TOPLEFT", f.content, "TOPLEFT", item.drawX or 0, item.drawY or 0)
    end
    local function ApplyX(item, x) item.drawX = x; ApplyAnchor(item) end
    local function ApplyY(item, v) item.drawY = v; ApplyAnchor(item) end
    local function ApplyAlpha(item, a) item.frame:SetAlpha(a) end
    local function ApplyNoticeAlpha(n, a)
        n:SetAlpha(a)
        if a <= 0 and n.going then n:Hide() end
    end
    local function ApplyRowH(l, h)
        l.drawH = h
        l.frame:SetHeight(math.max(1, h))
        l.stripe:SetHeight(h + 7)
        -- the key centred on the row: next to a bar taller than the text it sat at the top, 1 px above the bar's centre
        -- (Holger's screenshot, 8 Dec 2026)
        l.key:ClearAllPoints()
        l.key:SetPoint("TOPLEFT", l.frame, "TOPLEFT", PLATE_X, -math.floor((h - H(l.key)) / 2))
        if l.keyHover then l.keyHover:SetHeight(math.max(1, h)) end
    end
    -- An alpha to a, from nothing the first time (held, hidden or motion off: at once)
    local function FadeTo(item, a, kind, apply)
        local k = item.motionKey
        if Motion.Target(f, k, "alpha") == nil then Motion.To(f, k, "alpha", 0, kind, apply or ApplyAlpha, item) end
        Motion.To(f, k, "alpha", a, kind, apply or ApplyAlpha, item)
    end
    -- What goes takes no mouse while it fades out
    local function NoMouse(l)
        if l.keyHover then l.keyHover.tip = nil; l.keyHover:Hide() end
        if l.bar then l.bar.tip = nil end
        if l.dollCells then for _, c in ipairs(l.dollCells) do c.tip = nil end end
    end
    -- A row's parts' keys for Motion: its value's text, its bar (its own place, height and alpha go by its motionKey)
    local function PartKeys(l)
        if l.keysFor ~= l.motionKey then
            l.keysFor, l.kValue, l.kBar = l.motionKey, l.motionKey .. " value", l.motionKey .. " bar"
        end
    end

    -- Each category, and each of its subcategories after the first, is drawn as a block from its own top (y = 0,
    -- going down), then the blocks are placed in columns. placed: what is placed, in order, the rows that go among
    -- them; f.drawn: what the model shows (the rows that go left out: whatever reads the panel reads its target)
    local y, nCat, nLine
    local placed, nPlaced = {}, 0
    local function Mark(kind, obj, path, x, ghost)
        nPlaced = nPlaced + 1
        local d = placed[nPlaced] or {}
        placed[nPlaced] = d
        d.kind, d.obj, d.path, d.x, d.y, d.ghost = kind, obj, path, x, y, ghost
        if not ghost then
            f.drawnCount = f.drawnCount + 1
            f.drawn[f.drawnCount] = d
        end
    end

    -- A category's rows: the model's, and those that go (a row that goes keeps its place among them while it fades
    -- out; none while nothing moves), in order
    local seq, ghosts = {}, {}
    local function ByOrder(a, b) return (a.order or 0) < (b.order or 0) end
    local function DrawRows(rows, path)
        local list = LineList(path)
        for k in pairs(seenKey) do seenKey[k] = nil end
        local n = 0
        for _, row in ipairs(rows) do
            local l = list:Use(RowKey(row[1]))
            n = n + 1
            seq[n] = l
            l.row, l.live = row, true
        end
        for i = #seq, n + 1, -1 do seq[i] = nil end
        local ng = 0
        if list:Time("leave") > 0 then
            for key, l in pairs(list.items) do
                if not list:Used(key) then ng = ng + 1; ghosts[ng] = l; l.live = false end
            end
        end
        for i = #ghosts, ng + 1, -1 do ghosts[i] = nil end
        if ng > 0 then
            table.sort(ghosts, ByOrder)
            for i = 1, ng do table.insert(seq, math.min(ghosts[i].order or #seq + 1, #seq + 1), ghosts[i]) end
        end
        local stripes = 0
        for i = 1, #seq do
            local l = seq[i]
            l.order = i
            l.frame:Show()
            if not l.live then
                NoMouse(l)
                Mark("row", l, path, 0, true)
                y = y - (l.hadDoll and DOLL_H + 4 + DOLL_TOP or (l.rowH or BAR_H) + 8)
            else
                local row = l.row
                stripes = stripes + 1
                nLine = nLine + 1
                lines[nLine] = l
                PartKeys(l)
                if l.keyText ~= row[1] then l.keyText = row[1]; l.key:SetText(row[1]) end   -- snap: a row's key is its own
                l.key:Show()
                if row[9] ~= nil then            -- over the whole row
                    local h = KeyHover(l)
                    h.tip = row[9]
                    h:Show()
                elseif l.keyHover then l.keyHover.tip = nil; l.keyHover:Hide() end
                -- What a click on the row opened: a gold outline around the row (o.selected), the row's own width, the
                -- stripe's edges (6 px inside its left and 4 px short of its right before 8 Dec 2026, anchored to the
                -- key and the bar)
                local sel = o.selected and row[9] ~= nil and o.selected(row[9], f.guid)
                if sel then
                    if not l.sel then
                        l.sel = CreateFrame("Frame", nil, l.frame, BackdropTemplateMixin and "BackdropTemplate" or nil)
                        if l.sel.SetBackdrop then
                            l.sel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8",
                                                edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
                            l.sel:SetBackdropColor(1, 0.82, 0, 0.12)
                            l.sel:SetBackdropBorderColor(1, 0.82, 0, 1)
                        end
                        l.sel:SetPoint("TOPLEFT", l.stripe, "TOPLEFT", 0, 0)            -- snap: made once, on the stripe
                        l.sel:SetPoint("BOTTOMRIGHT", l.stripe, "BOTTOMRIGHT", 0, 0)    -- snap: made once, on the stripe
                    end
                    l.sel:Show()
                elseif l.sel then l.sel:Hide() end
                l.hadDoll = row[11] ~= nil
                if row[11] then DrawDoll(l, row[11]) elseif l.doll then l.doll:Hide() end
                -- the value: a bar that glides, or words that count or flip, in their row's kind (o.textKind); a part
                -- that hides forgets what it drew, so it comes back drawn in place
                if row[3] then
                    local b, mk = Bar(l), l.kBar
                    PR.PaintBar(b, row[2], row[3], row[4], row[5], row[16], row[17], f, mk, row[18])
                    b.tip = row[9]
                    b:Show()
                    if l.value:IsShown() then
                        Motion.Forget(f, l.kValue)
                        l.value:SetText("")                  -- snap: the words give way to the bar, hidden
                        l.value:Hide()
                    end
                else
                    if l.bar and l.bar:IsShown() then
                        Motion.Forget(f, l.kBar)
                        l.bar:Hide()
                    end
                    if l.bar then l.bar.tip = nil end
                    local c = row[7] or WHITE
                    Motion.Text(f, l.kValue, l.value, row[2],
                                o.textKind and o.textKind(row[1], row[9]) or "text", c[1], c[2], c[3])
                    l.value:Show()
                end
                Mark("row", l, path, 0)
                local bar = row[3]
                local rowH = math.max(H(l.key), bar and BAR_H or 0, bar and 0 or H(l.value))
                l.rowH = rowH
                Motion.To(f, l.motionKey, "h", rowH, "layout", ApplyRowH, l)
                l.stripe:SetShown(stripes % 2 == 0 and not row[11])
                if row[11] then y = y - DOLL_H - 4 - DOLL_TOP      -- 8 before 4 Dec 2026: room for the class trainer rows
                else y = y - rowH - 8 end                 -- a little more room, for the stripes (8: the details panel
                -- with the class trainer rows still fits a 900 px high screen in one column, 4 Dec 2026; 9 before)
            end
        end
    end

    -- The blocks' heights and where each starts in placed; reused, so a redraw makes no tables
    local blockH, blockFirst = {}, {}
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

    -- A row, plate or notice goes to its place: it glides there (its first place: at once)
    local function Place(d, colX, top)
        local obj = d.obj
        Motion.To(f, obj.motionKey, "x", colX + d.x, "layout", ApplyX, obj)
        Motion.To(f, obj.motionKey, "y", d.y - top, "layout", ApplyY, obj)
        d.col = colX
    end

    -- The model's notice in place of the categories (the details panel's offline player, Holger's pick A1,
    -- 6 Dec 2026): the class medallion as the paper doll draws it (the Class Trial ring when the game has it, else
    -- the 64 px circle), greyed, and the notice's text in grey below it. It comes in and goes out as a row does, but
    -- takes no place while it goes (the categories come in where it was)
    local NOTICE_CREST, NOTICE_TOP = 112, 20
    local function NewNotice()
        local n = CreateFrame("Frame", nil, f.content)
        n:SetWidth(COL_W)
        n.crest = n:CreateTexture(nil, "ARTWORK")
        n.crest:SetSize(NOTICE_CREST, NOTICE_CREST)
        n.crest:SetPoint("TOP", n, "TOP", 0, -NOTICE_TOP)
        n.text = Text(n, "GameFontHighlightLarge", COL_W - 32, "CENTER")
        n.text:SetPoint("TOP", n.crest, "BOTTOM", 0, -12)
        n.frame, n.motionKey = n, "notice"
        f.notice = n
        return n
    end
    local function Notice(m)
        local n = f.notice or NewNotice()
        local class = m.class
        local ring = class and ("ClassTrial-" .. class:sub(1, 1) .. class:sub(2):lower() .. "-Ring")
        local crest = CLASS_ICON_TCOORDS and class and CLASS_ICON_TCOORDS[class]
        if ring and Atlas(ring) then
            if n.crest.atlas ~= ring then n.crest:SetAtlas(ring); n.crest.atlas = ring end
            n.crest:Show()
        else
            n.crest:SetTexture(CIRCLES); n.crest.atlas = nil
            if crest then n.crest:SetTexCoord(crest[1], crest[2], crest[3], crest[4]) end
            n.crest:SetShown(crest ~= nil)
        end
        n.crest:SetDesaturated(true)
        -- "Offline for 28 min" counts up every minute: it snaps (Motion.KINDS.offline)
        Motion.Text(f, "notice", n.text, m.notice, "offline", 0.5, 0.5, 0.5)
        n:SetHeight(NOTICE_TOP + NOTICE_CREST + 12 + H(n.text) + 22)   -- snap: its block's height, not drawn
        n.going = false
        n:Show()
        FadeTo(n, 1, "enter", ApplyNoticeAlpha)
        return n
    end

    -- The window as wide, as tall and with a header as tall as drawn (kind layout): the tree, the title, the inset
    local headDrawn
    local function ApplyHead(_, hh)
        headDrawn = hh
        f.scroll:ClearAllPoints()
        f.scroll:SetPoint("TOPLEFT", PAD, -hh)
        f.scroll:SetPoint("BOTTOMRIGHT", -PAD, BOTTOM)
        if window and f.Inset then              -- the template's darker inset holds the tree
            f.Inset:ClearAllPoints()
            f.Inset:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -hh + INSET_GAP)   -- at the experience bar's lowest pixel
            f.Inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, 4)
        end
    end
    local function ApplyWidth(_, w)
        f.content:SetWidth(w - 2 * PAD)
        f:SetWidth(w)
    end
    local function ApplyHeight(_, h)
        f.content:SetHeight(math.max(1, h - (headDrawn or 0) - BOTTOM))
        f:SetHeight(h)
    end

    local function Draw(m)
        nCat, nLine, nBlocks, nPlaced = 0, 0, 0, 0
        f.drawnCount = 0
        catList:Begin()
        for _, list in pairs(lineLists) do list:Begin() end
        for _, group in ipairs(m.groups) do
            y = 0
            nBlocks = nBlocks + 1
            blockFirst[nBlocks] = nPlaced + 1
            nCat = nCat + 1
            local c = catList:Use(group.name)
            cats[nCat] = c
            c.path = group.name
            Motion.Text(f, c.motionKey, c.label, group.name, "snap")
            local h = math.max(CAT_H, H(c.label) + 10)
            c:SetHeight(h)                      -- snap: a plate as tall as its name, which is its key
            c:Show()
            Mark("cat", c, group.name, 0)
            y = y - h - 6
            DrawRows(group.rows, group.name)
            y = y - 4
            blockH[nBlocks] = -y
        end
        if m.notice then
            y = 0
            nBlocks = nBlocks + 1
            blockFirst[nBlocks] = nPlaced + 1
            local n = Notice(m)
            Mark("notice", n, "notice", 0)
            blockH[nBlocks] = n:GetHeight()
        elseif f.notice and f.notice:IsShown() and not f.notice.going then
            f.notice.going = true
            FadeTo(f.notice, 0, "leave", ApplyNoticeAlpha)
        end
        blockFirst[nBlocks + 1] = nPlaced + 1
        for i = nCat + 1, #cats do cats[i] = nil end
        for i = nLine + 1, #lines do lines[i] = nil end
        catList:End()
        for _, list in pairs(lineLists) do list:End() end
        -- what comes fades in from nothing, what goes fades out where it is and takes no mouse
        for key, c in pairs(catList.items) do
            if catList:State(key) == "leaving" then FadeTo(c, 0, "leave") else FadeTo(c, 1, "enter") end
        end
        for _, list in pairs(lineLists) do
            for key, l in pairs(list.items) do
                if list:State(key) == "leaving" then NoMouse(l); FadeTo(l, 0, "leave") else FadeTo(l, 1, "enter") end
            end
        end

        -- As few columns as fit the screen's height, at most as many as fit its width
        -- The header (Header.lua) at the width it had, then again at the width the columns take
        local function DrawHead(contentW)
            local hd = f.model and f.model.head
            if not hd then return 66 end
            -- the experience bar inside the inset's rim below it (6 to 8 from the window's edges, its 1 pixel frame
            -- included; Holger, 10 Dec 2026: as wide as the inset's outer edge, 4 to 6, it ran past the rim's bright
            -- line), and 1 below the header's foot, its lowest pixel on the inset's top rim (it sat 1 too high)
            local winW = contentW + 2 * PAD
            hd.top, hd.barX, hd.barW, hd.barDrop = PORTRAIT_OUT + 6, PORTRAIT_OUT + 7, winW - 16, 1
            -- the name in the template's title bar (Holger's pick A, 9 Dec 2026): right of the portrait, clear of the
            -- close button, 20 tall at the window's top; none without the template
            if window then
                -- titleDrop: the letters' middle on the bar's dark band, which starts below its top rim (Holger's
                -- screenshot, 10 Dec 2026: the name's capitals 2 above the band's middle)
                hd.titleX, hd.titleY, hd.titleW, hd.titleH = PORTRAIT_OUT + PORTRAIT - 6, PORTRAIT_OUT, winW - 86, 20
                hd.titleDrop = 2
            else
                hd.titleX, hd.titleY, hd.titleW, hd.titleH, hd.titleDrop = nil, nil, nil, nil, nil
            end
            -- through Motion as the rest of the panel: the level counts, the bar glides (another player: drawn in place)
            local hh = f.head.Draw(hd, f, "head ", contentW + 2 * PAD + PORTRAIT_OUT - 28)   -- clear of the close button
            -- the inset's top edge at the bar's lowest pixel, the first category INSET_GAP below it (Holger, 9 Dec
            -- 2026: "the lower pixel of the bright background aligns with the lower pixel of the xp bar")
            return math.max(66, hh - PORTRAIT_OUT + INSET_GAP)
        end
        local headH = DrawHead(f.contentW or COL_W)
        local screenH, screenW = UIParent:GetHeight() or 0, UIParent:GetWidth() or 0
        local maxH = screenH > 300 and (screenH - 40) or 800
        local room = maxH - headH - BOTTOM
        local maxCols = screenW > 300 and math.floor((screenW - 40 - 2 * PAD + COL_GAP) / (COL_W + COL_GAP)) or 1
        maxCols = math.max(1, math.min(maxCols, nBlocks))
        local cols = 1
        for k = 1, maxCols do
            cols = k
            if nBlocks == 0 or Fit(k, 1, nBlocks) <= room then break end
        end

        local tallest, used = 0, 1
        if nBlocks > 0 then
            local limit = Fit(cols, 1, nBlocks)
            local col, top = 0, 0
            for k = 1, nBlocks do
                if top > 0 and top + blockH[k] > limit then col, top = col + 1, 0 end
                local colX = col * (COL_W + COL_GAP)
                for j = blockFirst[k], blockFirst[k + 1] - 1 do Place(placed[j], colX, top) end
                top = top + blockH[k]
                tallest = math.max(tallest, top)
            end
            used = col + 1
        end
        f.columns = used

        local contentW = f.columns * COL_W + (f.columns - 1) * COL_GAP
        f.contentW = contentW
        headH = DrawHead(contentW)
        f.height = headH + tallest + BOTTOM
        Motion.To(f, "window", "head", headH, "layout", ApplyHead)
        Motion.To(f, "window", "w", contentW + 2 * PAD, "layout", ApplyWidth)
        Motion.To(f, "window", "h", f.height, "layout", ApplyHeight)
    end

    -- Side tabs (the model's tabs: guid, class, name, open, offline: its crest greyed), one per group member down the
    -- right edge, like the character window's tabs: the class crest, lit for the open player, the name on hover;
    -- clicking one shows that player in the same place. As many columns as the window's height needs (two in a raid of 40).
    local TAB, TAB_GAP, TAB_TOP = 32, 3, 40
    f.tabs = {}
    -- Another player: drawn in place, nothing moves (Motion.Hold), as when the panel opens
    local function TabSwitch(guid)
        f.guid, f.portraitFor = guid, nil
        f.RefreshInPlace()
    end
    local function TabClick(b)
        if b.guid and b.guid ~= f.guid then TabSwitch(b.guid) end
    end
    -- The hover: the name in its class colour; with o.tabTip (the details panel: Holger's pick A, 8 Dec 2026) what
    -- o.tabTip.show adds under it for that player, filled again when o.tabTip.stamp(guid) moves (CheckTip)
    local TT = o.tabTip
    local function TabEnter(b)
        if not b.name then return end
        local c = RAID_CLASS_COLORS and b.class and RAID_CLASS_COLORS[b.class]
        GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
        GameTooltip:SetText(b.name, c and c.r or 1, c and c.g or 1, c and c.b or 1)
        if TT and b.guid then
            b.tabStamp = TT.stamp and TT.stamp(b.guid)
            TT.show(b.guid)
        end
        GameTooltip:Show()
    end
    -- The tooltip checks for the open player's tab only: its hover against the rows the panel draws for them
    -- (o.tabTip.kind(guid): what they compare it by, nil for a hover they don't read)
    local function TabAgree(b)
        local kind = TT and TT.kind and b.guid and b.guid == f.guid and TT.kind(b.guid)
        if not kind then return nil end
        return { kind = kind, rows = f.DrawnRows(), name = (b.name or "a player") .. "'s side tab" }
    end
    local TAB_EDGE = { { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 },
                       { "TOPRIGHT", "BOTTOMRIGHT", 1, nil } }
    -- One tab per player, keyed by their GUID (Motion.List): a player who joins gets a tab that fades in, one who
    -- leaves keeps its place while it fades out (no mouse), and the tabs below glide to their new places
    local function NewTab()
        local b = CreateFrame("Button", nil, f)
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
        b.allsetTabOf = f
        b.frame = b
        PR.Mouse(b, { click = TabClick, enter = TabEnter, leave = TipLeave, does = "select", agree = TabAgree,
                      tip = function(self) return self.name ~= nil end,
                      name = function(self) return (self.name or "a player") .. "'s side tab" end,
                      state = function(self) return f.guid == self.guid end,
                      clickable = function(self) return self.guid ~= nil and self.guid ~= f.guid end,
                      remember = function() return f.guid end,
                      undo = function(_, guid)
                          if guid and guid ~= f.guid then TabSwitch(guid) end
                      end })
        return b
    end
    local function ReleaseTab(b) b:Hide(); b.guid, b.name = nil, nil end
    local tabList = PR.Motion.List(f, "tab:", NewTab, ReleaseTab, "enter", "leave")
    f.tabList = tabList
    local function ApplyTabAnchor(b)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", f, "TOPRIGHT", b.drawX or 0, b.drawY or 0)
    end
    local function ApplyTabX(b, x) b.drawX = x; ApplyTabAnchor(b) end
    local function ApplyTabY(b, v) b.drawY = v; ApplyTabAnchor(b) end
    local tabGhosts = {}
    local function DrawTabs(m)
        local list = m.tabs
        local n = list and #list or 0
        local perCol = math.max(1, math.floor(((f.height or 0) - TAB_TOP + TAB_GAP) / (TAB + TAB_GAP)))
        local tabs = f.tabs
        tabList:Begin()
        for i = 1, n do
            local t = list[i]
            local b = tabList:Use(t.guid)
            tabs[i] = b
            b.guid, b.name = t.guid, t.name
            if b.class ~= t.class then
                b.class = t.class
                local tc = CLASS_ICON_TCOORDS and t.class and CLASS_ICON_TCOORDS[t.class]
                if tc then b.crest:SetTexCoord(tc[1], tc[2], tc[3], tc[4]); b.crest:Show() else b.crest:Hide() end
            end
            if b.offline ~= t.offline then                          -- an offline player's crest in grey
                b.offline = t.offline
                b.crest:SetDesaturated(t.offline and true or false)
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
        for i = #tabs, n + 1, -1 do tabs[i] = nil end
        -- a tab that goes keeps its place among the others while it fades out (none while nothing moves)
        local ng = 0
        if tabList:Time("leave") > 0 then
            for key, b in pairs(tabList.items) do
                if not tabList:Used(key) then ng = ng + 1; tabGhosts[ng] = b; b.guid, b.name = nil, nil end
            end
        end
        for i = #tabGhosts, ng + 1, -1 do tabGhosts[i] = nil end
        if ng > 0 then
            table.sort(tabGhosts, ByOrder)
            for i = 1, ng do table.insert(tabs, math.min(tabGhosts[i].order or #tabs + 1, #tabs + 1), tabGhosts[i]) end
        end
        tabList:End()
        for i, b in ipairs(tabs) do
            b.order = i
            local col, row = math.floor((i - 1) / perCol), (i - 1) % perCol
            Motion.To(f, b.motionKey, "x", -2 + col * (TAB + TAB_GAP), "layout", ApplyTabX, b)
            Motion.To(f, b.motionKey, "y", -TAB_TOP - row * (TAB + TAB_GAP), "layout", ApplyTabY, b)
        end
        for key, b in pairs(tabList.items) do FadeTo(b, tabList:State(key) == "leaving" and 0 or 1,
                                                    tabList:State(key) == "leaving" and "leave" or "enter") end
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
        elseif owner and owner.allsetTabOf == f and TT and TT.stamp and owner.guid and owner:IsShown()
               and TT.stamp(owner.guid) ~= owner.tabStamp then
            TabEnter(owner)                                 -- a side tab's hover: that player's readiness moved
        end
    end

    -- The panel's update(guid) first (review PR 5, 5 Dec 2026: the window reads nothing from the game itself; the
    -- details panel reads the game rows into the cache there). false: the player isn't in the group any
    -- more, and the window hides.
    local function Update()
        if not f:IsShown() or not f.guid then return false end
        if o.update and o.update(f.guid) == false then f:Hide(); return false end
        return true
    end

    -- Build the model and draw it. The stamp (o.stamp) is taken before the model is built: a write the model itself
    -- causes moves it again, and the next tick draws once more rather than never.
    local function Redraw()
        if o.stamp then
            f.stamp1, f.stamp2, f.stamp3, f.stamp4, f.stamp5 = o.stamp(f.guid)
            f.stampFor = f.guid
        end
        local m = o.model(f.guid)
        if not m then f:Hide(); return end
        f.model = m
        f.redraws = (f.redraws or 0) + 1
        do
            -- The face only when the player changes (the game draws it), the class icon when there is no unit
            if f.portraitFor ~= f.guid then
                f.portraitFor = f.guid
                if m.unit and PR.GameAPI.SetPortraitTexture then
                    f.portrait:SetTexCoord(0, 1, 0, 1)
                    PR.GameAPI.SetPortraitTexture(f.portrait, m.unit)
                else
                    local tc = CLASS_ICON_TCOORDS and m.class and CLASS_ICON_TCOORDS[m.class]
                    f.portrait:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
                    if tc then f.portrait:SetTexCoord(tc[1], tc[2], tc[3], tc[4]) end
                end
            end
            f.portrait:SetDesaturated(m.offline and true or false)        -- an offline player's face in grey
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
        -- what went and has faded out is released between the redraws, and the rest closes the gap
        local freed = catList:Step()
        for _, list in pairs(lineLists) do if list:Step() then freed = true end end
        if tabList:Step() then freed = true; f.tabsDrawn = nil end
        if freed then Redraw(); return end
        if o.stamp and f.stampFor == f.guid then
            local a, b, c, d, e = o.stamp(f.guid)
            if a == f.stamp1 and b == f.stamp2 and c == f.stamp3 and d == f.stamp4 and e == f.stamp5 then
                CheckTip(); return
            end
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
        f.RefreshInPlace()
    end

    -- Drawn in place, nothing moving (Holger, 9 Dec 2026: no animation on open or player switch): what the panel
    -- already knows when it opens or shows another player; what arrives after moves
    function f.RefreshInPlace()
        Motion.Hold(f, true)
        f.Refresh()
        catList:Settle()
        for _, list in pairs(lineLists) do list:Settle() end
        tabList:Settle()
        Motion.Hold(f, false)
    end
    -- Closed mid-way (Esc, X, a function of ours): everything at its target
    f:HookScript("OnHide", function() Motion.Settle(f) end)

    -- Times and the game's view change without events: look twice a second
    local acc = 0
    f:SetScript("OnUpdate", function(_, elapsed)
        acc = acc + (elapsed or 0)
        if acc >= 0.5 then acc = 0; PR.Guard("panel", o.refresh or f.Tick) end
    end)
    return f
end

-- A picture laid over empty lines at the bottom of GameTooltip (review PR 4, 5 Dec 2026: written once for the item
-- scale, the bars' scales, the Condition strip, which each had their own copy). w: its width.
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
    f.allsetOverlay = true             -- AllSet's drawing in the tooltip: the tooltip checks find it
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
