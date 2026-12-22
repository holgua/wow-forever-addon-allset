-- Layer: presentation
-- A menu with fly-outs that AllSet draws itself (Holger, 22 Dec 2026, refine/own-filter-menu/brief.md in the project
-- files, the mock-up's variant A: https://claude.ai/artifact/Pu1JiFzQ5WGpUiyYfsxyQ2). The party panel's quest filter is on it.
-- Until then the filter asked the game's menu system (DropdownButton, MenuUtil), which came up empty or not at all in
-- the game, for no reason anyone found, and which no test could see. No game template, menu or art here: plain frames.
--   PR.NewMenu(name, parent, opener, lines) makes one, closed. lines() gives its lines in order, read again on every
--   Paint. A line: { id, words, tick, radio, click, items, off } or "-" (a divider).
--     words   the line's text, whole (the menu is as wide as its widest line)
--     tick    "all" (ticked), "some" (a dash), "none"; nil: no box. radio: the box is round, its mark a dot
--     click   what a click does; the menu stays open and its opener's redraw calls Paint
--     items   the fly-out's lines; it opens when the pointer comes onto the line, or on a click
--     off     grey, takes no click
-- Closed by its opener, a press anywhere but on the menu, its fly-out or its opener (PR.Popup), or with its parent (Esc).
local _, ns = ...
local PR = ns.PR

local M = {
    row = 20, pad = 8, inset = 4,          -- a line's height; the menu's edge to its lines; a line's edge to its box
    box = 12, gap = 6,                     -- the tick box; from it to the words
    rule = 9,                              -- a divider: a line of 1 with 4 above and below
    arrow = 5, arrowGap = 10,              -- a fly-out's arrow at the right, at least this far from the words
    overlap = 2,                           -- the fly-out over the menu's rim: no gap for the pointer to fall through
    delay = 0.14,                          -- the pointer rests this long on another line before the fly-out changes, so
                                           -- it may cross lines on its way to the fly-out
}
local GOLD, WHITE, GREY = { 1, 0.82, 0 }, { 1, 1, 1 }, { 0.62, 0.62, 0.62 }
local ARROW_COLUMNS = { 9, 7, 5, 3, 1 }                          -- the arrow, column by column, pointing right
local TICK = { { 2, 5 }, { 3, 6 }, { 4, 7 }, { 5, 6 }, { 6, 5 }, { 7, 4 }, { 8, 3 }, { 9, 2 } }   -- x, y; each 1 by 3
local NO_TIP = function() return false end

local function Block(parent, layer, w, h, c, a)
    local t = parent:CreateTexture(nil, layer)
    t:SetColorTexture(c[1], c[2], c[3], a or 1)
    t:SetSize(w, h)
    return t
end
local function Round(parent, t)
    if not parent.CreateMaskTexture then return end
    local mask = parent:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(t)
    t:AddMaskTexture(mask)
end
-- The tick box (round: a radio's), its marks made the first time they show
local function Box(line, round)
    local b = CreateFrame("Frame", nil, line)
    b:SetSize(M.box, M.box)
    b:SetPoint("LEFT", line, "LEFT", M.inset, 0)
    local rim = Block(b, "BACKGROUND", M.box, M.box, { 0.53, 0.53, 0.53 })
    local ground = Block(b, "BORDER", M.box - 2, M.box - 2, { 0.07, 0.07, 0.07 })
    rim:SetPoint("CENTER"); ground:SetPoint("CENTER")
    if round then Round(b, rim); Round(b, ground) end
    b.marks = {}
    function b.Mark(tick)
        b.tick = tick
        local want = tick == "all" and (round and "dot" or "tick") or tick == "some" and "dash" or nil
        if want and not b.marks[want] then
            local set = {}
            b.marks[want] = set
            if want == "tick" then
                for _, p in ipairs(TICK) do
                    local t = Block(b, "ARTWORK", 1, 3, GOLD)
                    t:SetPoint("TOPLEFT", b, "TOPLEFT", p[1], -(p[2] - 1))
                    set[#set + 1] = t
                end
            else
                local t = Block(b, "ARTWORK", want == "dot" and 6 or 8, want == "dot" and 6 or 2, GOLD)
                t:SetPoint("CENTER")
                if want == "dot" then Round(b, t) end
                set[1] = t
            end
        end
        for kind, set in pairs(b.marks) do
            for _, t in ipairs(set) do t:SetShown(kind == want) end
        end
    end
    return b
end

-- The frame of a menu or its fly-out: the View menu's ground and rim
local function Ground(name, parent)
    local m = CreateFrame("Frame", name, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    m:SetClampedToScreen(true)
    m:EnableMouse(true)
    m:Hide()
    if m.SetBackdrop then
        m:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                        edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        m:SetBackdropColor(0.05, 0.05, 0.07, 1)
        m:SetBackdropBorderColor(0.62, 0.62, 0.62)
    end
    m.pool, m.rules, m.lines = {}, {}, {}
    return m
end

function PR.NewMenu(name, parent, opener, lines)
    local menu = Ground(name, parent)
    local fly = Ground(name .. "FlyOut", menu)
    menu.fly = fly
    fly:SetFrameLevel(menu:GetFrameLevel() + 10)

    -- The fly-out: open names the line whose items it lists. The pointer on another line changes it after M.delay, at once
    -- when none is open; into the fly-out: it stays
    local want, wantAt, waiting = nil, 0, false
    local function Look()
        waiting = false
        if want == nil or not menu:IsShown() then return end
        if GetTime() - wantAt < M.delay - 0.01 then
            waiting = true
            PR.Later(name, M.delay - (GetTime() - wantAt), Look)
            return
        end
        menu.open, want = want or nil, nil
        menu.Paint()
    end
    -- id: the line whose fly-out is wanted, false for a line with none
    local function Want(id)
        if (menu.open or false) == id then want = nil; return end
        if not menu.open then menu.open, want = id, nil; menu.Paint(); return end
        want, wantAt = id, GetTime()
        if not waiting then waiting = true; PR.Later(name, M.delay, Look) end
    end

    local function Line(m, k)
        local b = m.pool[k]
        if b then return b end
        b = CreateFrame("Button", nil, m)
        m.pool[k] = b
        b:SetHeight(M.row)
        b.light = b:CreateTexture(nil, "HIGHLIGHT")
        b.light:SetAllPoints()
        b.light:SetColorTexture(0.31, 0.47, 0.78, 0.35)
        b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.text:SetJustifyH("LEFT")
        b.text:SetJustifyV("MIDDLE")
        -- the line whose fly-out is open stays lit
        b.lit = b:CreateTexture(nil, "BACKGROUND")
        b.lit:SetAllPoints()
        b.lit:SetColorTexture(0.31, 0.47, 0.78, 0.35)
        b.arrow = CreateFrame("Frame", nil, b)
        b.arrow:SetSize(M.arrow, ARROW_COLUMNS[1])
        b.arrow:SetPoint("RIGHT", b, "RIGHT", -M.inset, 0)
        for i, h in ipairs(ARROW_COLUMNS) do
            Block(b.arrow, "ARTWORK", 1, h, GOLD):SetPoint("LEFT", b.arrow, "LEFT", i - 1, 0)
        end
        PR.Mouse(b, {
            click = function(self)
                local l = self.line
                if not l or l.off then return end
                if l.items then menu.open, want = l.id, nil end
                if l.click then l.click() end
                menu.Paint()
            end,
            enter = function(self)
                if m == fly then want = nil; return end
                local l = self.line
                Want(l and l.items and not l.off and l.id or false)
            end,
            leave = function() end,
            does = "press", tip = NO_TIP, light = "own",
            clickable = function(self) return self.line ~= nil and not self.line.off end,
            name = function(self) return self.line and self.line.words or "a menu line" end })
        return b
    end

    -- Draws m's lines, one below the other; its size follows its words and never shrinks while it is open
    local function Draw(m, list)
        local n, r, y, w = 0, 0, M.pad, m.wide or 0
        for i = #m.lines, 1, -1 do m.lines[i] = nil end
        for _, l in ipairs(list) do
            if l == "-" then
                r = r + 1
                local t = m.rules[r] or Block(m, "ARTWORK", 1, 1, { 0.62, 0.52, 0.30 }, 0.6)
                m.rules[r] = t
                t:ClearAllPoints()
                t:SetPoint("TOPLEFT", m, "TOPLEFT", M.pad + M.inset, -(y + 4))
                t:SetPoint("TOPRIGHT", m, "TOPRIGHT", -(M.pad + M.inset), -(y + 4))
                t:Show()
                y = y + M.rule
            else
                n = n + 1
                local b = Line(m, n)
                b.line = l
                m.lines[n] = b
                local x = M.inset
                local kind = l.tick and (l.radio and "radio" or "check")
                for _, k in ipairs({ "radio", "check" }) do
                    if kind == k and not b[k] then b[k] = Box(b, k == "radio") end
                    if b[k] then b[k]:SetShown(kind == k) end
                end
                if kind then b[kind].Mark(l.tick); x = x + M.box + M.gap end
                b.text:ClearAllPoints()
                b.text:SetPoint("LEFT", b, "LEFT", x, 0)
                b.text:SetText(l.words)
                local c = l.off and GREY or WHITE
                b.text:SetTextColor(c[1], c[2], c[3])
                b.light:SetShown(not l.off)
                local flies = l.items ~= nil and not l.off
                b.arrow:SetShown(flies)
                b.lit:SetShown(flies and m == menu and menu.open == l.id)
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", m, "TOPLEFT", M.pad, -y)
                b:SetPoint("TOPRIGHT", m, "TOPRIGHT", -M.pad, -y)
                b:Show()
                w = math.max(w, x + math.ceil(b.text:GetStringWidth() or 0) + M.inset
                                + (l.items and M.arrowGap + M.arrow or 0))
                y = y + M.row
            end
        end
        for k = n + 1, #m.pool do m.pool[k].line = nil; m.pool[k]:Hide() end
        for k = r + 1, #m.rules do m.rules[k]:Hide() end
        m.wide = w
        m:SetSize(w + 2 * M.pad, y + M.pad)
    end

    -- The fly-out beside its line, its first line level with it; on the left when the screen has no room on the right
    local function Place(line)
        local s = menu:GetEffectiveScale()
        local at, screen = PR.ScreenRect(menu), PR.ScreenRect(UIParent)
        local left = at and screen and at[3] + (fly:GetWidth() - M.overlap) * s > screen[3]
            and at[1] - (fly:GetWidth() - M.overlap) * s >= screen[1]
        fly.left = left or false
        fly:ClearAllPoints()
        if left then fly:SetPoint("TOPRIGHT", line, "TOPLEFT", -(M.pad - M.overlap), M.pad)
        else fly:SetPoint("TOPLEFT", line, "TOPRIGHT", M.pad - M.overlap, M.pad) end
    end

    -- The menu drawn again as lines() reads now, its fly-out too (closed when its line has none any more)
    function menu.Paint()
        if not menu:IsShown() then return end
        local list = lines()
        local open
        for _, l in ipairs(list) do
            if l ~= "-" and l.id == menu.open and l.items and not l.off then open = l end
        end
        if not open then menu.open = nil end
        Draw(menu, list)
        if fly.id ~= menu.open then fly.id, fly.wide = menu.open, nil end
        if not open then fly:Hide(); return end
        Draw(fly, open.items)
        for _, b in ipairs(menu.lines) do if b.line == open then Place(b) end end
        fly:Show()
    end
    function menu.Toggle()
        if menu:IsShown() then fly:Hide(); menu:Hide(); return end
        PR.HideTips()
        menu.open, want, menu.wide = nil, nil, nil
        menu:Show()
        menu.Paint()
    end
    menu:SetScript("OnHide", function()
        menu:Hide()                               -- hidden with its parent: closed when the parent shows again
        menu.open, want = nil, nil
        fly:Hide()
    end)
    for _, m in ipairs({ menu, fly }) do
        PR.Mouse(m, { does = "press", tip = NO_TIP, name = function() return "the menu" end })
    end
    PR.Popup(menu, opener, fly)
    return menu
end
