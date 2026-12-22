-- Layer: presentation
-- The one hover component (Holger, 13 Dec 2026, "Unify all hover overlays", look A, the game's own; the Hover inventory:
-- https://claude.ai/artifact/XDDTi1puvpRN7w9NATZqZa): the only way AllSet draws a hover, now and later. A hover is a
-- description (PR.HoverNew: header, content, footer), drawn by PR.Hover into a tooltip frame:
--
--   Header   always: the title (white, or a meaning colour: class, item quality, the phrase's grade; never grey) and,
--            on its right, an optional number only when the title names what it measures, on a badge of its grade's
--            colour with dark text (d:Number); or a waiting word in the number's place, muted grey, no badge (d:Wait).
--   Content  optional, after a gap of 6: gold section headings, words only (d:Head), a gap of 6 before every one but
--            the first; rows (d:Row: key and value, leader dots between them, the key never wraps, a long value goes
--            on over the next lines, right-aligned) and lines (d:Line: a name, wraps), not indented under a heading;
--            a row's parts indented and small (part = true: Age and Pawn under Fit, Buff food under Consumables);
--            small grey details after a name (detail: Rank 3); empty sections go; a scale is the content's last item
--            (d:Scale, one shape for all: the text box's width, a 6 bar, its words 2 below, 22 in all); a chart is
--            the content's first item (d:Chart: bars on one scale of whole levels, zoomed to them, its two ends written
--            on the left, a line along the bars' feet, a dashed line across, under each bar its label, name and level;
--            the hover then as wide as a hover gets).
--   Footer   optional, last, after a gap of 8: help text, rules and click hints, one grey (.66), small (d:Foot). An
--            offline player's starts "Offline for 28 min: the last values AllSet heard." (d.offline).
--
-- Waiting (Holger, 13 Dec 2026): a value on its way reads like "Checking...", muted grey, in the value's place, its
-- three dots lighting up one after another while the hover shows (one timer, only while a waiting word shows, gated by
-- Motion.lua: still with motion off). Measurements in game units: padding 10, width 160 to 250, gaps 6 after the
-- header, 6 before a section and the scale, 8 before the footer, badge 10 with padding 2 x 5, key to value 14 at
-- least, dots one every 3, white at 22%, 4 clear on each side.
--
-- The frame (PR.HoverTip): AllSet's own tooltip, made from the game's GameTooltipTemplate, for AllSet's hovers: nothing
-- of the game's shared tooltip to put back, and no other add-on adds lines to it. The game's GameTooltip carries only
-- the game's item and unit hovers; AllSet appends to those after one gap (d.append), never reading or changing the
-- game's lines (they can be secret). The badge, the dots, the details and the scale are drawn on an overlay over the
-- tooltip's own lines, placed from where the game put them (PR.HoverLayout, after Show), never from fixed numbers;
-- small lines and the gaps are lines in a font AllSet sets, put back when the tooltip clears or hides.
-- tests/areas/hover_guard.py: no other file writes lines into a tooltip.
local _, ns = ...
local PR = ns.PR

local H = {}
PR.HOVER = H
H.PAD, H.MIN_W, H.MAX_W, H.FOOT_W = 10, 160, 250, 220
H.GAP_HEAD, H.GAP_SECTION, H.GAP_SCALE, H.GAP_FOOT = 6, 6, 6, 8
H.LINE_GAP = 2                 -- the game's space between two lines of a tooltip
H.SCALE_H, H.BAR_H = 22, 6
-- The chart (Holger, 20 Dec 2026, the dungeon tile's hover, title-tabs/decisions.md in the project files): the bars 56
-- high at most and 36 wide, side by side right of the axis; the shortest a stub of 3. A bar with a warn value is a
-- column of zones as high as the chart (Holger, 22 Dec 2026, dungeon-chart-scale/decisions.md in the project files):
-- red up to warn, orange up to its value, green above, so the dashed line crosses the colour that counts. The scale
-- ends in whole levels, at least a quarter level (CHART_ROOM) from every value, so no bar is cut off at its foot
-- (until 335-alpha a party at exactly 25.0 was); both written left of the bars (the axis: 16 wide, its line along the
-- bars' feet from 12). Under each bar, 3 down, its label, its name and its level, in lines of 9 in a font of 8 (four
-- columns: "Highest boss" and the longest word of a boss's name fit one). The dashed line one unit, dashes of 3 with
-- gaps of 3, white at 55%
H.CHART_H, H.CHART_BAR_W, H.CHART_MIN, H.CHART_GAP, H.CHART_TEXT, H.CHART_FONT = 56, 36, 3, 3, 9, 8
H.CHART_AXIS, H.CHART_AXIS_LINE, H.CHART_AXIS_C = 16, 12, { 0.54, 0.54, 0.54 }
H.CHART_DASH, H.CHART_LINE_ALPHA = 3, 0.55
H.CHART_ROOM = 0.25
H.CHART_ROW = 10               -- the blank lines that keep the chart's room: 10 high each, the last as high as what is left
H.CHART_TOP = 4                -- the room above the scale's top number, which is centred on the top of the bars (half of it, 4, sticks up)
H.INDENT = "    "              -- a row's parts: about 10 in from the rows (the small font's spaces)
-- The palette (every colour has one job): white; gold, headings only; the grades' green, orange and red
-- (PR.GRADE_TEXT); muted grey .50 (nothing there, unknown, waiting); secondary grey .66 (the footer, details); the
-- click blue; and the identity colours callers bring (class, item quality, the game's quest colours)
H.WHITE, H.GOLD = { 1, 1, 1 }, { 1, 0.82, 0 }
H.MUTED, H.SECONDARY = { 0.5, 0.5, 0.5 }, { 0.66, 0.66, 0.66 }
H.CLICK = { 0.25, 0.75, 0.94 }
H.BADGE_TEXT = { 0.05, 0.04, 0.06 }
H.DOTS_ALPHA = 0.22
H.OFFLINE = "%s: the last values AllSet heard."
H.UNKNOWN_IN_COMBAT = "Unknown in combat"

---------------------------------------------------------------------------
-- The description
---------------------------------------------------------------------------
local Desc = {}
Desc.__index = Desc
-- A new hover: its title and the title's colour (nil: white)
function PR.HoverNew(title, color)
    return setmetatable({ title = title, color = color, n = 0 }, Desc)
end
local function Item(d, e) d.n = d.n + 1; d[d.n] = e; return d end
-- The header's number on a badge: text, its grade ("good", "warn", "bad") or a colour; nil text: none
function Desc:Number(text, grade)
    self.number, self.wait = text, nil
    self.badge = type(grade) == "table" and grade or (grade and PR.GRADE_TEXT[grade]) or H.WHITE
    return self
end
-- A waiting word in the number's place: "Checking...", muted grey, its dots lighting up
function Desc:Wait(word) self.wait, self.number = word, nil; return self end
-- A quiet word in the number's place, muted grey, no badge (the minimap button's version)
function Desc:Corner(text) self.corner = text; return self end
function Desc:Head(text) return Item(self, { head = text }) end
-- A row: key and value (a text, or a list of texts the value goes on over), the value's colour (nil: white),
-- part: one of the row above's parts (small, indented); o: { kc = the key's colour, detail = small grey text after the
-- key, nodots = true }
function Desc:Row(key, value, vc, part, o)
    return Item(self, { key = key, value = value, vc = vc, part = part, kc = o and o.kc, detail = o and o.detail,
                        nodots = o and o.nodots })
end
-- A line: a name or a sentence, its colour (nil: white), part: small and indented
function Desc:Line(text, color, part, detail) return Item(self, { text = text, color = color, part = part, detail = detail }) end
-- A line of the header, under the title (or after the game's lines): what the header names that the game didn't
-- (an item's level where the game's item tooltip shows none)
function Desc:HeadLine(text, color)
    self.heads = self.heads or {}
    self.heads[#self.heads + 1] = { text, color }
    return self
end
-- A waiting word as the content's one line (nothing known yet)
function Desc:Waiting(word) return Item(self, { text = word, color = H.MUTED, waiting = true }) end
-- A gap of a section's size without a heading (what stands apart: a total below the list it sums)
function Desc:Gap() return Item(self, { gap = true }) end
-- The chart, always the content's first item: bars (a list of { value, color (the bar's), label, name, level (its value
-- as a text), nameColor (the name's and the level's), warn (nil: a plain bar; else the bar is zones: red up to warn,
-- orange up to value, green above) }, on one scale), line (where the dashed line goes across, on the
-- same scale; nil: none)
function Desc:Chart(bars, line) self.chart, self.chartAt = bars, line; return self end
-- The scale, always the content's last item: kind (PR.HOVER_SCALES), value (where this player is; nil: no mark), arg what
-- the scale depends on (PR.GradeScale: the level for the bags', true for the drinks of one who conjures water)
function Desc:Scale(kind, value, arg) self.scale, self.scaleValue, self.scaleArg = kind, value, arg; return self end
-- A sentence for the footer (they join in one paragraph, in the order given)
function Desc:Foot(text)
    if not text or text == "" then return self end
    self.foot = self.foot or {}
    self.foot[#self.foot + 1] = text:find("[%.!?]$") and text or (text .. ".")
    return self
end
-- A side tab's name alone, as the game's own side tab hovers draw it (Holger, 22 Dec 2026): the box only as wide as the
-- word, the title in gold (H.GOLD, the caller's colour)
function Desc:Tab() self.tab = true; self.color = self.color or H.GOLD; return self end
-- The player is offline: the footer starts with it ("Offline for 28 min: the last values AllSet heard.")
function Desc:Offline(text) self.offline = text; return self end

---------------------------------------------------------------------------
-- The frame and the fonts
---------------------------------------------------------------------------
local own
-- AllSet's own tooltip (made once, on first use)
function PR.HoverTip()
    if not own then
        own = CreateFrame("GameTooltip", "AllSetTooltip", UIParent, "GameTooltipTemplate")
        own.allsetHover = true
    end
    return own
end

local fonts
local function Font(name, size)
    local f = CreateFont(name)
    local file = GameTooltipText and GameTooltipText.GetFont and GameTooltipText:GetFont()
    f:SetFont(file or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, "")
    return f
end
local function Fonts()
    if fonts then return fonts end
    fonts = {
        -- a gap of g between two lines is a blank line g - 2 x LINE_GAP high
        [H.GAP_SECTION] = Font("AllSetHoverGap6", H.GAP_SECTION - 2 * H.LINE_GAP),
        [H.GAP_FOOT] = Font("AllSetHoverGap8", H.GAP_FOOT - 2 * H.LINE_GAP),
        scale = Font("AllSetHoverScale", H.SCALE_H),
        chart = Font("AllSetHoverChart", H.CHART_ROW),
        chartLast = {},                      -- the last blank line's font by its height, made when first needed
        chartText = Font("AllSetHoverChartText", H.CHART_FONT),
        badge = Font("AllSetHoverBadge", 10),
        dots = Font("AllSetHoverDots", 10),
        small = GameTooltipTextSmall,
        text = GameTooltipText,
    }
    return fonts
end
PR.HoverFonts = Fonts
-- The font of the chart's last blank line, h high
local function ChartLastFont(h)
    local F = Fonts()
    if h >= H.CHART_ROW then return F.chart end
    F.chartLast[h] = F.chartLast[h] or Font("AllSetHoverChartLast" .. h, h)
    return F.chartLast[h]
end

---------------------------------------------------------------------------
-- What a hover changed on a frame, put back when it clears or hides
---------------------------------------------------------------------------
local state = setmetatable({}, { __mode = "k" })     -- [frame] = { ... }
local function Line(T, side, i) return _G[(T:GetName() or "GameTooltip") .. "Text" .. side .. i] end

local function Overlay(T, st)
    if st.overlay then return st.overlay end
    local f = CreateFrame("Frame", nil, T)
    f.allsetOverlay = true             -- AllSet's drawing in the tooltip: the tooltip checks find it
    f:SetAllPoints(T)
    f:SetFrameLevel(T:GetFrameLevel() + 5)
    f.texts, f.rects, f.tused, f.rused = {}, {}, 0, 0
    -- a font string kept and reused: font, colour (nil: white), alpha
    function f.Text(font, text, c, a)
        f.tused = f.tused + 1
        local t = f.texts[f.tused]
        if not t then t = f:CreateFontString(nil, "OVERLAY"); f.texts[f.tused] = t end
        t:SetFontObject(font)
        local rgb = c or H.WHITE
        t:SetTextColor(rgb[1], rgb[2], rgb[3], a or 1)
        t:SetWidth(0)
        t:SetWordWrap(false)
        t:SetJustifyH("LEFT")
        t:ClearAllPoints()
        t:SetText(text); t:Show()
        t.allsetOver = nil
        return t
    end
    function f.Rect(c, a)
        f.rused = f.rused + 1
        local t = f.rects[f.rused]
        if not t then t = f:CreateTexture(nil, "ARTWORK"); f.rects[f.rused] = t end
        t:SetColorTexture(c[1], c[2], c[3], a or 1)
        t:ClearAllPoints(); t:Show()
        t.allsetOver = nil
        return t
    end
    function f.Reset()
        for i = 1, f.tused do f.texts[i]:Hide() end
        for i = 1, f.rused do f.rects[i]:Hide() end
        f.tused, f.rused = 0, 0
        f.scaleKind, f.scaleValue, f.scaleTicks, f.badge, f.badgeText = nil, nil, nil, nil, nil
        if f.chart then
            f.chart:Hide()
            f.chart.drawn = nil
        end
    end
    st.overlay = f
    return f
end

local StopWait
local function Restore(T)
    local st = state[T]
    if not st then return end
    local text = GameTooltipText
    for i = 1, #st.fonts do
        local fs = st.fonts[i]
        if fs.SetFontObject and text then fs:SetFontObject(text) end
        st.fonts[i] = nil
    end
    for i = 1, #st.hidden do
        local fs = st.hidden[i]
        if fs.SetAlpha then fs:SetAlpha(1) end
        st.hidden[i] = nil
    end
    if st.overlay then st.overlay.Reset(); st.overlay:Hide() end
    if st.widened and T.SetMinimumWidth then T:SetMinimumWidth(0) end
    st.widened, st.d, st.first = nil, nil, nil
    for k in pairs(st.rows) do st.rows[k] = nil end
    for k in pairs(st.waits) do st.waits[k] = nil end
    st.scaleLine, st.badgeLine, st.chartLine = nil, nil, nil
    StopWait(T)
end
PR.HoverRestore = Restore

local function State(T)
    local st = state[T]
    if not st then
        st = { fonts = {}, hidden = {}, rows = {}, waits = {} }
        state[T] = st
        if T.HookScript then
            T:HookScript("OnHide", Restore)
            T:HookScript("OnTooltipCleared", Restore)
            -- a chart shown again after the hover was away is drawn in place (it glides only while it shows)
            T:HookScript("OnHide", function() if st.overlay then st.overlay.chartFor = nil end end)
        end
    end
    return st
end

-- A line's font, its colour kept (the game gives it the font's own: white for the tooltip's fonts)
local Refont = PR.SetFontKeepColor
local function SetFont(T, st, i, font, both)
    local L = Line(T, "Left", i)
    if L and L.SetFontObject then Refont(L, font); st.fonts[#st.fonts + 1] = L end
    if both then
        local R = Line(T, "Right", i)
        if R and R.SetFontObject then Refont(R, font); st.fonts[#st.fonts + 1] = R end
    end
end

---------------------------------------------------------------------------
-- Drawing the lines
---------------------------------------------------------------------------
local function Gap(T, st, size)
    T:AddLine(" ")
    SetFont(T, st, T:NumLines(), Fonts()[size])
end

-- The content's items as drawn: empty sections dropped (a heading with nothing under it before the next heading or the
-- end), gaps never first, last or twice
local keep = {}
local function Kept(d)
    for k = #keep, 1, -1 do keep[k] = nil end
    for i = 1, d.n do
        local e = d[i]
        if e.head then
            local j = i + 1
            while j <= d.n and d[j].gap do j = j + 1 end
            if j <= d.n and not d[j].head then keep[#keep + 1] = e end
        else
            keep[#keep + 1] = e
        end
    end
    return keep
end

local function Value(v) return type(v) == "table" and v or { v } end

local measure
local function Width(font, text)
    if not measure then
        measure = UIParent:CreateFontString(nil, "ARTWORK")
        measure:SetAlpha(0)
    end
    measure:SetFontObject(font)
    measure:SetText(text)
    return measure:GetStringWidth() or 0
end

-- A row's value as the lines it takes in a hover at most MAX_W wide (a key and its value never wrap in a tooltip, so a
-- long value would widen it: Holger's side tab came out about 300): while every line fits, the lines as given; else the
-- whole value again, broken after a comma where it can ("Fill Finger 1, Finger 2," and "Back, Off Hand"), else between
-- words
local fitted = {}
local function Fit(key, vals, font)
    local room = H.MAX_W - 2 * H.PAD - Width(font, key) - 14
    local over = false
    for _, v in ipairs(vals) do
        if type(v) == "string" and Width(font, v) > room and v:find(" ", 1, true) then over = true; break end
    end
    if not over then return vals end
    for k = #fitted, 1, -1 do fitted[k] = nil end
    local line
    local function Put(piece)
        local try = line and (line .. " " .. piece) or piece
        if line and Width(font, try) > room then fitted[#fitted + 1] = line; line = piece else line = try end
    end
    for _, v in ipairs(vals) do
        for part in tostring(v):gmatch("[^,]+,?") do
            part = part:gsub("^%s+", "")
            if part ~= "" then
                if Width(font, part) > room then
                    for word in part:gmatch("%S+") do Put(word) end
                else
                    Put(part)
                end
            end
        end
    end
    if line then fitted[#fitted + 1] = line end
    return fitted
end

-- Fills T with d. T: a tooltip the caller has given its owner (SetOwner clears it); d.append (the game's item, unit and
-- spell hovers): the game's lines are the header, AllSet's content comes after one gap. Show it with PR.HoverShow.
function PR.Hover(T, d)
    local st = State(T)
    Restore(T)
    st.d = d
    local F = Fonts()
    if not d.append then
        if d.number or d.wait or d.corner then
            local right = d.number or d.wait or d.corner      -- the badge is drawn over the number (Desc:Number)
            local rc = d.number and d.badge or H.MUTED
            local tc = d.color or H.WHITE
            T:AddDoubleLine(d.title, right, tc[1], tc[2], tc[3], rc[1], rc[2], rc[3])
            if d.number then st.badgeLine = T:NumLines() end
            if d.wait then st.waits[#st.waits + 1] = { line = T:NumLines(), side = "Right", word = d.wait } end
        else
            local tc = d.color or H.WHITE
            T:AddLine(d.title, tc[1], tc[2], tc[3], true)
        end
    end
    for _, hl in ipairs(d.heads or {}) do
        local c = hl[2] or H.WHITE
        T:AddLine(hl[1], c[1], c[2], c[3], true)
    end
    st.first = T:NumLines() + 1
    local items = Kept(d)
    local drawn, gapNext = 0, false
    if d.chart then
        if T:NumLines() > 0 then Gap(T, st, H.GAP_HEAD) end
        local rows, last = PR.HoverChartRows(d.chart)
        for k = 1, rows do
            T:AddLine(" ", 1, 1, 1)
            SetFont(T, st, T:NumLines(), k == rows and ChartLastFont(last) or F.chart)
            if k == 1 then st.chartLine = T:NumLines() end
        end
        drawn, gapNext = 1, true
    end
    for _, e in ipairs(items) do
        if e.gap then
            gapNext = drawn > 0
        else
            if drawn == 0 then
                if T:NumLines() > 0 then Gap(T, st, H.GAP_HEAD) end
            elseif e.head or gapNext then
                Gap(T, st, H.GAP_SECTION)
            end
            gapNext = false
            drawn = drawn + 1
            if e.head then
                T:AddLine(e.head, H.GOLD[1], H.GOLD[2], H.GOLD[3])
            elseif e.key then
                local key1 = (e.part and H.INDENT or "") .. e.key .. (e.detail and ("        " .. e.detail) or "")
                local vals = Fit(key1, Value(e.value), e.part and F.small or F.text)
                local kc, vc = e.kc or H.WHITE, e.vc or H.WHITE
                for k, v in ipairs(vals) do
                    local key = k == 1 and ((e.part and H.INDENT or "") .. e.key) or " "
                    if k == 1 and e.detail then key = key .. "        " end      -- the detail is drawn in this room
                    T:AddDoubleLine(key, v, kc[1], kc[2], kc[3], vc[1], vc[2], vc[3])
                    local i = T:NumLines()
                    if e.part then SetFont(T, st, i, F.small, true) end
                    if k == 1 then
                        st.rows[i] = { dots = not e.nodots and e.key ~= "" and e.key ~= " ", detail = e.detail,
                                       key = (e.part and H.INDENT or "") .. e.key, part = e.part }
                        if type(v) == "string" and v:find("%.%.%.$") and vc == H.MUTED then
                            st.waits[#st.waits + 1] = { line = i, side = "Right", word = v }
                        end
                    end
                end
            else
                local c = e.color or H.WHITE
                local text = (e.part and H.INDENT or "") .. e.text
                if e.detail then text = text .. "        " end
                T:AddLine(text, c[1], c[2], c[3], true)
                local i = T:NumLines()
                if e.part then SetFont(T, st, i, F.small) end
                if e.detail then st.rows[i] = { detail = e.detail, key = (e.part and H.INDENT or "") .. e.text, part = e.part } end
                if e.waiting then st.waits[#st.waits + 1] = { line = i, side = "Left", word = e.text } end
            end
        end
    end
    if d.scale and PR.HoverScale(d.scale, d.scaleArg) then
        Gap(T, st, drawn > 0 and H.GAP_SCALE or H.GAP_HEAD)
        T:AddLine(" ")
        st.scaleLine = T:NumLines()
        SetFont(T, st, st.scaleLine, F.scale)
    end
    if d.offline or d.foot then
        Gap(T, st, T:NumLines() > 0 and H.GAP_FOOT or H.GAP_HEAD)
        local text = d.offline and H.OFFLINE:format(d.offline) or nil
        if d.foot then text = (text and (text .. " ") or "") .. table.concat(d.foot, " ") end
        local c = H.SECONDARY
        T:AddLine(text, c[1], c[2], c[3], true)
        SetFont(T, st, T:NumLines(), F.small)
    end
    if T.SetMinimumWidth then
        T:SetMinimumWidth(d.tab and 0 or d.chart and H.MAX_W or (d.offline or d.foot) and H.FOOT_W or H.MIN_W)
        st.widened = true
    end
end

-- The game's own lines of an item (C_TooltipInfo), copied as they are into T: the game's item hover as the header of
-- an AllSet hover for the item as its wearer has it; keepLine(left) false skips a line; secret lines go. False when the
-- game gave no lines (T then shows the game's own hover of the link)
local function Rgb(c)
    if type(c) == "table" and c.GetRGB then return c:GetRGB() end
    if type(c) == "table" and c.r then return c.r, c.g, c.b end
    return 1, 1, 1
end
function PR.HoverGameItem(T, link, keepLine)
    local data = C_TooltipInfo and C_TooltipInfo.GetHyperlink and C_TooltipInfo.GetHyperlink(link)
    if not (data and data.lines) then T:SetHyperlink(link); return false end
    local first = true
    for _, ln in ipairs(data.lines) do
        local left, right = ln.leftText, ln.rightText
        if type(left) == "string" and not PR.Secret(left) and (not keepLine or keepLine(left)) then
            local lr, lg, lb = Rgb(ln.leftColor)
            if first then T:SetText(left, lr, lg, lb); first = false
            elseif type(right) == "string" and right ~= "" and not PR.Secret(right) then
                local rr, rg, rb = Rgb(ln.rightColor)
                T:AddDoubleLine(left, right, lr, lg, lb, rr, rg, rb)
            else T:AddLine(left, lr, lg, lb, ln.wrapText and true or false) end
        end
    end
    if first then T:SetHyperlink(link); return false end
    return true
end

---------------------------------------------------------------------------
-- The scale: one shape for every hover
---------------------------------------------------------------------------
-- kind: the grade scale (PR.GradeScale); names: words under the bands (low first) or ticks: words under the edges;
-- wear: the scale counts wear (good first), drawn as what is left
PR.HOVER_SCALES = {
    durability = { kind = "durability", names = { "Repair", "Worn", "Fine" } },
    fit = { kind = "wear", names = { "Old", "Worn", "New" }, wear = true },
    bags = { kind = "bags", ticks = { "%d", "%d", "%d", "%d or more" } },
    buffFood = { kind = "buffFood", ticks = { "%d", "%d", "%d", "%d or more" } },
    drinks = { kind = "drinks", ticks = { "%d", "%d", "%d", "%d or more" } },
    healthPotions = { kind = "healthPotions", ticks = { "%d", "%d", "%d", "%d or more left" } },
    manaPotions = { kind = "manaPotions", ticks = { "%d", "%d", "%d", "%d or more left" } },
}
local tickText, tickAt = {}, {}
-- The scale's bands: { edges (4, in the scale's own units, low first), grades (3), names or ticks (the words), max };
-- nil without grades
function PR.HoverScale(which, arg)
    local def = PR.HOVER_SCALES[which]
    local sc = def and PR.GradeScale and PR.GradeScale(def.kind, arg)
    if not sc then return nil end
    local out = def.out or {}
    def.out = out
    out.edges, out.grades = out.edges or {}, out.grades or {}
    for i = 1, 4 do out.edges[i] = def.wear and 100 - sc.at[5 - i] or sc.at[i] end
    for i = 1, 3 do out.grades[i] = def.wear and sc.grades[4 - i] or sc.grades[i] end
    out.max = def.wear and 100 or (sc.max or 100)
    if def.ticks then
        local t, at = tickText[which], sc.at[1] .. ":" .. sc.at[2] .. ":" .. sc.at[3] .. ":" .. sc.at[4]
        if not t or tickAt[which] ~= at then
            t = {}
            for i = 1, 4 do t[i] = def.ticks[i]:format(sc.at[i]) end
            tickText[which], tickAt[which] = t, at
        end
        out.ticks, out.names = t, nil
    else
        out.names, out.ticks = def.names, nil
    end
    return out
end

local TICK_POINT = { "TOPLEFT", "TOP", "TOP", "TOPRIGHT" }
local TICK_JUSTIFY = { "LEFT", "CENTER", "CENTER", "RIGHT" }
local function DrawScale(T, st, f, w)
    local L = Line(T, "Left", st.scaleLine)
    local sc = PR.HoverScale(st.d.scale, st.d.scaleArg)
    if not (L and sc) then return end
    local function X(v) return math.max(0, math.min(sc.max, v)) * w / sc.max end
    local bars, texts = PR.GRADE_BAR or {}, PR.GRADE_TEXT
    for i = 1, 3 do
        local r = f.Rect(bars[sc.grades[i]] or H.MUTED)
        r:SetPoint("TOPLEFT", L, "TOPLEFT", X(sc.edges[i]), 0)
        r:SetSize(math.max(1, X(sc.edges[i + 1]) - X(sc.edges[i])), H.BAR_H)
        if sc.names then
            local t = f.Text(Fonts().small, sc.names[i], texts[sc.grades[i]])
            t:SetJustifyH("CENTER")
            t:SetPoint("TOP", L, "TOPLEFT", (X(sc.edges[i]) + X(sc.edges[i + 1])) / 2, -H.BAR_H - 2)
        end
    end
    if sc.ticks then
        for i = 1, 4 do
            local t = f.Text(Fonts().small, i > 1 and sc.edges[i] == sc.edges[i - 1] and "" or sc.ticks[i], H.MUTED)
            t:SetJustifyH(TICK_JUSTIFY[i])
            t:SetPoint(TICK_POINT[i], L, "TOPLEFT", X(sc.edges[i]), -H.BAR_H - 2)
        end
    end
    local v = st.d.scaleValue
    f.scaleKind, f.scaleValue, f.scaleTicks = st.d.scale, v, sc.ticks or sc.names
    if v then
        local m = f.Rect(H.WHITE)
        m:SetPoint("TOPLEFT", L, "TOPLEFT", X(v) - 1, 2)
        m:SetSize(2, H.BAR_H + 4)
    end
end

---------------------------------------------------------------------------
-- The chart: bars on one scale, zoomed to them
---------------------------------------------------------------------------
-- A column's width, for n bars in a text box w wide (nil: the widest)
local function ChartColumn(n, w) return ((w or H.MAX_W - 2 * H.PAD) - H.CHART_AXIS) / n end
-- A text's lines under its bar in a column col wide, and the width it takes there: the column's less 4, or its longest
-- word's (never cut)
local function ChartLines(text, col)
    if not text or text == "" then return 0, 0 end
    local room, n, line = col - 4, 1, nil
    for word in text:gmatch("%S+") do room = math.max(room, math.ceil(Width(Fonts().chartText, word))) end
    for word in text:gmatch("%S+") do
        local try = line and (line .. " " .. word) or word
        if line and Width(Fonts().chartText, try) > room then n, line = n + 1, word else line = try end
    end
    return n, room
end
-- The chart's height: the bars and the most lines under one
function PR.HoverChartHeight(bars)
    local lines, col = 0, ChartColumn(#bars)
    for _, b in ipairs(bars) do
        lines = math.max(lines, ChartLines(b.label, col) + ChartLines(b.name, col) + ChartLines(b.level, col))
    end
    return H.CHART_H + H.CHART_GAP + H.CHART_TEXT * lines
end
-- The chart's room: what is above the bars (H.CHART_TOP) and the chart itself
function PR.HoverChartRoom(bars) return H.CHART_TOP + PR.HoverChartHeight(bars) end
-- The blank lines that keep it (Holger, 22 Dec 2026: the gap under the last text was 11 too much, whole lines of 10):
-- full lines of H.CHART_ROW, H.LINE_GAP apart, and a last one as high as what is left (at least 1), so the room
-- ends on the chart's last text. Gives their number and the last one's height
function PR.HoverChartRows(bars)
    local room = PR.HoverChartRoom(bars)
    local n = 1 + math.max(0, math.ceil((room - H.CHART_ROW) / (H.CHART_ROW + H.LINE_GAP)))
    return n, math.min(H.CHART_ROW, math.max(1, room - (n - 1) * (H.CHART_ROW + H.LINE_GAP)))
end
-- The scale's two ends, whole levels, each at least H.CHART_ROOM from every value (the bars', their zones', the line's)
function PR.HoverChartScale(bars, line)
    local lo, hi = line, line
    for _, b in ipairs(bars) do
        local low = b.warn or b.value
        lo = (not lo or low < lo) and low or lo
        hi = (not hi or b.value > hi) and b.value or hi
    end
    return math.floor((lo or 0) - H.CHART_ROOM), math.ceil((hi or 1) + H.CHART_ROOM)
end
-- A value's height on the chart (at least the stub, at most the chart's)
function PR.HoverChartY(v, lo, hi)
    return math.min(H.CHART_H, math.max(H.CHART_MIN, H.CHART_H * (v - lo) / math.max(0.01, hi - lo)))
end

local function ApplyChartH(r, h) r:SetHeight(h) end
local function ApplyChartLine(r, y) r:SetPoint("BOTTOMLEFT", r.anchor, "TOPLEFT", H.CHART_AXIS_LINE, -(H.CHART_H - y)) end
local function ApplyChartRed(r, v) r.cr = v; r:SetColorTexture(v, r.cg or 0, r.cb or 0) end
local function ApplyChartGreen(r, v) r.cg = v; r:SetColorTexture(r.cr or 0, v, r.cb or 0) end
local function ApplyChartBlue(r, v) r.cb = v; r:SetColorTexture(r.cr or 0, r.cg or 0, v) end
local CHART_COLOR = { { "red", ApplyChartRed }, { "green", ApplyChartGreen }, { "blue", ApplyChartBlue } }

-- The chart's own widgets on the overlay, kept (their heights glide while the same hover shows): a frame on the chart's
-- first line, a bar per column, the axis along their feet, the dashed line
local function ChartFrame(f)
    if f.chart then return f.chart end
    local c = CreateFrame("Frame", nil, f)
    c:SetFrameLevel(f:GetFrameLevel())
    c.bars, c.dashes = {}, {}
    c.line = CreateFrame("Frame", nil, c)
    c.line:SetFrameLevel(c:GetFrameLevel() + 1)
    c.line:SetHeight(1)
    c.line.anchor = c
    c.axis = c:CreateTexture(nil, "ARTWORK")
    c.axis:SetColorTexture(H.CHART_AXIS_C[1], H.CHART_AXIS_C[2], H.CHART_AXIS_C[3], 1)
    c.axis:SetHeight(1)
    c.axis:SetPoint("TOPLEFT", c, "TOPLEFT", H.CHART_AXIS_LINE, -H.CHART_H)
    f.chart = c
    return c
end
local function ChartBar(c, i)
    local r = c.bars[i]
    if not r then
        r = c:CreateTexture(nil, "ARTWORK")
        r:SetWidth(H.CHART_BAR_W)
        r:SetColorTexture(1, 1, 1, 1)
        -- its zones, over it: orange up to the bar's value, red up to its warn; the bar itself is then the green one
        r.zones = {}
        for k, grade in ipairs({ "warn", "bad" }) do
            local z = c:CreateTexture(nil, "ARTWORK", nil, k)
            local zc = PR.GRADE_BAR[grade]
            z:SetWidth(H.CHART_BAR_W)
            z:SetColorTexture(zc[1], zc[2], zc[3], 1)
            z:SetPoint("BOTTOM", r, "BOTTOM", 0, 0)
            r.zones[k] = z
        end
        c.bars[i] = r
    end
    return r
end

-- Draws the chart on its lines: w the text box's width. Its bars and line glide while the same hover shows again (the
-- panel's redraw); another hover, or one shown again, draws in place
local function DrawChart(T, st, f, w)
    local L = Line(T, "Left", st.chartLine)
    local bars, at = st.d.chart, st.d.chartAt
    if not (L and bars) then return end
    local c = ChartFrame(f)
    c:ClearAllPoints()
    c:SetPoint("TOPLEFT", L, "TOPLEFT", 0, -H.CHART_TOP)     -- the scale's top number clears what is above
    c:SetSize(w, PR.HoverChartHeight(bars))
    c:Show()
    local same = f.chartFor == st.d.title
    f.chartFor = st.d.title
    local Motion = PR.Motion
    if not same then Motion.Hold(c, true) end
    local lo, hi = PR.HoverChartScale(bars, at)
    local font, col = Fonts().chartText, ChartColumn(#bars, w)
    local values = {}
    c.axis:SetWidth(w - H.CHART_AXIS_LINE)
    for _, e in ipairs({ { hi, 0 }, { lo, -H.CHART_H } }) do     -- the scale's ends, each level with where it is
        f.Text(font, tostring(e[1]), H.SECONDARY):SetPoint("LEFT", c, "TOPLEFT", 0, e[2])
    end
    for i, b in ipairs(bars) do
        local cx = H.CHART_AXIS + (i - 0.5) * col
        local r = ChartBar(c, i)
        r:ClearAllPoints()
        r:SetPoint("BOTTOM", c, "TOPLEFT", cx, -H.CHART_H)
        r:Show()
        local y = b.warn and H.CHART_H or PR.HoverChartY(b.value, lo, hi)
        values[i] = y
        for k, z in ipairs(r.zones) do                 -- red's edge at warn, orange's at the value
            z:SetShown(b.warn ~= nil)
            if b.warn then
                local top = H.CHART_H * ((k == 1 and b.value or b.warn) - lo) / (hi - lo)
                Motion.To(c, "bar" .. i, "zone" .. k, top, "bar", ApplyChartH, z)
            end
        end
        Motion.To(c, "bar" .. i, "height", y, "bar", ApplyChartH, r)
        local bc = b.warn and PR.GRADE_BAR.good or b.color or H.WHITE
        for k, part in ipairs(CHART_COLOR) do Motion.To(c, "bar" .. i, part[1], bc[k], "color", part[2], r) end
        -- under it its label, its name and its level, each under the one above
        local above
        for k, text in ipairs({ b.label or "", b.name or "", b.level or "" }) do
            if text ~= "" then
                local t = f.Text(font, text, k == 1 and H.SECONDARY or b.nameColor)
                local _, room = ChartLines(text, col)
                t:SetWidth(room)
                t:SetWordWrap(true)
                t:SetJustifyH("CENTER")
                if above then t:SetPoint("TOP", above, "BOTTOM", 0, 0)
                else t:SetPoint("TOP", c, "TOPLEFT", cx, -(H.CHART_H + H.CHART_GAP)) end
                above = t
            end
        end
    end
    for i = #bars + 1, #c.bars do
        c.bars[i]:Hide()
        for _, z in ipairs(c.bars[i].zones) do z:Hide() end
    end
    c.values, c.lineAt, c.list, c.lo, c.hi = values, nil, bars, lo, hi
    if at then
        local line = c.line
        line:SetWidth(w - H.CHART_AXIS_LINE)
        local n = math.floor((w - H.CHART_AXIS_LINE) / (2 * H.CHART_DASH))
        for k = 1, n do
            local dash = c.dashes[k]
            if not dash then
                dash = line:CreateTexture(nil, "OVERLAY")
                dash:SetColorTexture(1, 1, 1, H.CHART_LINE_ALPHA)
                dash:SetSize(H.CHART_DASH, 1)
                c.dashes[k] = dash
            end
            dash:ClearAllPoints()
            dash:SetPoint("LEFT", line, "LEFT", (k - 1) * 2 * H.CHART_DASH, 0)
            dash:Show()
        end
        for k = n + 1, #c.dashes do c.dashes[k]:Hide() end
        c.lineAt = PR.HoverChartY(at, lo, hi)
        Motion.To(c, "line", "y", c.lineAt, "bar", ApplyChartLine, line)
        line:Show()
    else
        c.line:Hide()
    end
    if not same then Motion.Hold(c, false) end
    c.drawn = true
end
-- The chart drawn on a tooltip's overlay (the tests and the tooltip checks): its frame (list: its bars as described; lo,
-- hi: its scale), the bars' target heights in order and the dashed line's, or nil
function PR.HoverChartDrawn(T)
    local st = state[T or own]
    local c = st and st.overlay and st.overlay.chart
    if not (c and c.drawn) then return nil end
    return c, c.values, c.lineAt
end

---------------------------------------------------------------------------
-- After Show: what is drawn over the lines, placed from where the game put them
---------------------------------------------------------------------------
local dotW
local function DotWidth(f)
    if dotW then return dotW end
    local t = f.Text(Fonts().dots, "..........")
    local w = t:GetStringWidth()
    t:Hide()
    f.tused = f.tused - 1
    dotW = (w and w > 0) and w / 10 or 3
    return dotW
end
function PR.HoverLayout(T)
    local st = state[T]
    if not (st and st.d) then return end
    local f = Overlay(T, st)
    f.Reset()
    f:Show()
    local F = Fonts()
    local w = (T:GetWidth() or 0) - 2 * H.PAD
    if w <= 0 then w = H.MIN_W - 2 * H.PAD end
    f.textW = w
    -- the badge: a rectangle of the grade's colour and the number in dark text, over the title line's right half
    -- (which keeps the number as invisible text, so the game made room for it)
    if st.badgeLine then
        local R = Line(T, "Right", st.badgeLine)
        if R then
            if R.SetAlpha then R:SetAlpha(0); st.hidden[#st.hidden + 1] = R end
            local t = f.Text(F.badge, st.d.number, H.BADGE_TEXT)
            local tw = t:GetStringWidth() or 0
            local r = f.Rect(st.d.badge)
            r.allsetOver, t.allsetOver = true, true      -- over the number on purpose (the tooltip checks)
            r:SetPoint("TOPRIGHT", R, "TOPRIGHT", 0, 0)
            r:SetSize(tw + 10, 14)
            t:SetPoint("RIGHT", r, "RIGHT", -5, 0)
            f.badge, f.badgeText = r, t
        end
    end
    -- leader dots from a key to its value, and a row's small grey detail after its name
    for i, row in pairs(st.rows) do
        local L, R = Line(T, "Left", i), Line(T, "Right", i)
        local font = row.part and F.small or F.text
        local kw = row.key and Width(font, row.key) or 0
        if row.detail and L then
            local t = f.Text(F.small, row.detail, H.SECONDARY)
            t.allsetOver = true                          -- in the room its name keeps, on purpose (the tooltip checks)
            t:SetPoint("BOTTOMLEFT", L, "BOTTOMLEFT", kw + 3, 1)
            kw = kw + 3 + (t:GetStringWidth() or 0)
        end
        if row.dots and L and R and R.IsShown and R:IsShown() then
            local vw = R:GetStringWidth() or 0
            local room = w - kw - vw - 8
            local n = math.floor(room / DotWidth(f))
            if n >= 2 then
                -- from the value back towards the key: 4 clear of the value, wherever the game put it
                local t = f.Text(F.dots, ("."):rep(n), H.WHITE, H.DOTS_ALPHA)
                t:SetJustifyH("RIGHT")
                t:SetPoint("BOTTOMRIGHT", R, "BOTTOMLEFT", -4, row.part and 0 or 1)
            end
        end
    end
    if st.scaleLine then DrawScale(T, st, f, w) end
    if st.chartLine then DrawChart(T, st, f, w) end
    if st.waits[1] then PR.HoverWaitStart(T) end
end

-- Shows T with what PR.Hover put in it: sized to its text (PR.FitTooltip), then the overlay placed
function PR.HoverShow(T)
    T:Show()
    PR.FitTooltip(T)
    PR.HoverLayout(T)
end

---------------------------------------------------------------------------
-- The waiting dots: Motion.lua's one timer for every waiting word (still with motion off)
---------------------------------------------------------------------------
-- The word with its k-th dot lit ("Checking" and three dots); k 0: the word as it is
function PR.HoverWaitText(word, k) return PR.Motion.WaitText(word, k) end
function PR.HoverWaitStart(T)
    local st = state[T]
    if not st then return end
    for _, wt in ipairs(st.waits) do PR.Motion.Wait(T, Line(T, wt.side, wt.line), wt.word) end
end
StopWait = function(T) PR.Motion.Unwait(T) end
-- Whether the waiting dots' timer runs (the tests)
function PR.HoverWaitRuns() return PR.Motion.WaitRuns() end
-- The overlay drawn over a tooltip's lines (the tests and the tooltip checks)
function PR.HoverOverlay(T) local st = state[T or own]; return st and st.overlay end
