-- Layer: presentation
-- Motion (Holger, 9 Dec 2026: value change animations; architecture https://claude.ai/artifact/8Zg2DoErYKfr3pUAiYe2cp):
-- the one motion layer every window uses. A window hands it targets, never values in between: Motion.To(owner, key,
-- prop, target, kind, apply, ctx) for a number (a point's x or y, a width, a height, an alpha, a bar's value, a
-- colour's part), Motion.Text(owner, key, fs, text, kind, r, g, b) for a font string's text and colour. It moves what
-- is drawn from wherever it is now to the target, and calls apply(ctx, value) with the value of each frame.
--
--   One clock, one driver   one frame for every window; its OnUpdate reads GetTime once and moves every channel with
--                           that time. It is set only while something moves and cleared when the last one lands, so a
--                           still panel costs nothing per frame. Timed by the clock, never by frames: after a hitch or
--                           a loading screen each channel is where its time says; time going back moves nothing back.
--   Retarget, speed kept    a new target mid-way starts from the value drawn at that moment and keeps its speed when
--                           that speed points to the new target, capped at SPEED_CAP x |distance| / duration so the
--                           cubic Hermite curve never passes its target; a speed pointing away is dropped, so a value
--                           never moves the wrong way. From rest the curve is the ease-in-out 3u^2 - 2u^3.
--   Dedupe                  the same target again starts nothing and wakes nothing (the twice-a-second redraw).
--   Gates                   motion off (the setting motion), a kind that is off, an owner held (a panel opening or
--                           switching player: Motion.Hold) or hidden, and a channel's first target: the same call,
--                           duration 0, snapping. Off is never a second path.
--   Kinds                   Motion.KINDS: each kind's duration (and every, for values that may move at most once per
--                           so many seconds: Framerate and Network); Hermite for all, so all motion shares one feel.
--   Text                    Counter when only the numbers differ (each digit a column stepping a third of a line, the
--                           numbers on the same retargeting curve, the unit still), else Flip-through (each changed
--                           character steps through ALPHABET, each column's width gliding from the old character's to
--                           the new one's; a character outside the alphabet turns over in one step). While it moves,
--                           one font string per character from a pool, laid out in the lines the game wraps the new
--                           text into, each sitting on the baseline of the text at rest (only a flip's own travel moves
--                           a glyph up or down); when it lands, the one font string again. The font string holds the
--                           new text from the start (hidden while the glyphs move), so whatever reads it reads the
--                           target. A text with colour codes or textures snaps.
--   Pixels                  positions and sizes of the pixel kinds are rounded to whole screen pixels as they are
--                           applied, the whole pixel short of an end rather than one past it (the channel keeps the exact value; the
--                           target itself is applied as it is).
--
-- No table per frame: channels, glyph cells and glyphs come from pools. Reads no cache and no rules, sends nothing.
local _, ns = ...
local PR = ns.PR

local Motion = {}
PR.Motion = Motion

-- Durations in seconds. off = true: the kind snaps. every: at most one start per that many seconds; a target that
-- comes sooner waits and the newest one goes when the time is up. count: a Counter's duration (Flip-through uses
-- duration). pixel: rounded to screen pixels while it moves.
Motion.KINDS = {
    bar     = { duration = 0.65 },                          -- a bar's value
    layout  = { duration = 0.65, pixel = true },            -- a point's x or y, a width, a height
    color   = { duration = 0.65 },                          -- a colour's r, g or b
    fade    = { duration = 0.4 },                           -- an alpha
    enter   = { duration = 0.4, pixel = true },             -- an item coming in: its height, then its alpha
    leave   = { duration = 0.4, pixel = true },             -- an item going: its alpha, then its height
    text    = { duration = 1.0, count = 0.9 },              -- a text: Flip-through, or Counter
    perf    = { duration = 1.0, count = 0.9, every = 2 },   -- Framerate and Network: at most once every 2 s
    offline = { duration = 0, count = 0 },                  -- "Offline for 28 min": counts up every minute, snaps
    snap    = { duration = 0, count = 0 },                  -- snaps on purpose (PR.ROW_MOTION: a value that moving
                                                            -- would only make harder to read)
}
Motion.SPEED_CAP = 3            -- the speed kept on a retarget, at most this x |distance| / duration
Motion.TRAVEL = 1 / 3           -- a flipping character's travel, in lines
Motion.SPAN = 0.7               -- Flip-through: each character's part of the duration (the rest is the stagger)
Motion.ALPHABET = " abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.,:/-'()%"
Motion.starts = 0               -- channels started (a target that moves), for the tests
Motion.ticks = 0                -- frames the driver ran

local KINDS = Motion.KINDS
local floor, abs, max, min = math.floor, math.abs, math.max, math.min

local ALPH, ALPH_AT = {}, {}
for ch in Motion.ALPHABET:gmatch(".") do ALPH[#ALPH + 1] = ch; ALPH_AT[ch] = #ALPH end
local NALPH = #ALPH
local DIGIT = {}
for d = 0, 9 do DIGIT[d] = tostring(d) end

---------------------------------------------------------------------------
-- The curve: cubic Hermite from (p0, speed v0) to (p1, speed 0) over dur seconds from t0
---------------------------------------------------------------------------
-- A curve's value and speed at time t; at or after its end exactly its target and 0
function Motion.Sample(c, t)
    local d = c.dur
    local u = (t - c.t0) / d
    if u >= 1 then return c.p1, 0 end
    if u <= 0 then return c.p0, c.v0 end
    local u2 = u * u
    local u3 = u2 * u
    local dp, vd = c.p1 - c.p0, c.v0 * d
    local v = c.p0 + dp * (3 * u2 - 2 * u3) + vd * (u3 - 2 * u2 + u)
    -- monotone from p0 to p1 (the speed cap); a float that strays past either end is put back
    local lo, hi = c.p0, c.p1
    if lo > hi then lo, hi = hi, lo end
    if v < lo then v = lo elseif v > hi then v = hi end
    return v, (dp * (6 * u - 6 * u2) + vd * (3 * u2 - 4 * u + 1)) / d
end
local Sample = Motion.Sample

-- Aim a curve at to, starting now from value from at speed speed: the speed kept when it points to the target,
-- capped so the curve can't pass it, else dropped
function Motion.Aim(c, now, from, speed, to, dur)
    local delta = to - from
    if delta == 0 or speed * delta <= 0 then
        speed = 0
    else
        local cap = Motion.SPEED_CAP * abs(delta) / dur
        if speed > cap then speed = cap elseif speed < -cap then speed = -cap end
    end
    c.p0, c.v0, c.p1, c.t0, c.dur = from, speed, to, now, dur
end
local Aim = Motion.Aim

local function Smooth(u)
    if u <= 0 then return 0 elseif u >= 1 then return 1 end
    return u * u * (3 - 2 * u)
end

---------------------------------------------------------------------------
-- The clock, the driver and the gates
---------------------------------------------------------------------------
local clock = 0
-- The time motion runs on: GetTime, never going back
function Motion.Now()
    local t = GetTime()
    if t > clock then clock = t end
    return clock
end
local Now = Motion.Now

local driver = CreateFrame("Frame")
Motion.driver = driver
-- Two font strings that measure: one on a line of its own (a character's width, a line's height), one as wide as the
-- text that wraps (where the game breaks its lines)
local measure = driver:CreateFontString(nil, "ARTWORK")
local wrapMeasure = driver:CreateFontString(nil, "ARTWORK")
measure:SetAlpha(0); wrapMeasure:SetAlpha(0)

local state = setmetatable({}, { __mode = "k" })   -- [owner][key][prop] = the value at rest, or a moving channel
local held = setmetatable({}, { __mode = "k" })    -- [owner] = true: its targets snap
local moving = {}                                  -- the channels moving (or waiting for their every)
local channelPool, cellPool = {}, {}
local glyphPool = setmetatable({}, { __mode = "k" })   -- [parent frame] = { font string, ... }

local Tick

-- Whether nothing moves on screen (a screenshot waits for it; AllSet.Windows.MotionIdle): a Framerate that landed and
-- waits out its 2 s before the next change (Motion.KINDS.perf) is still
function PR.MotionIdle()
    for i = 1, #moving do
        if not moving[i].waiting then return false end
    end
    return true
end

local function Hidden(owner)
    return type(owner) == "table" and owner.IsVisible ~= nil and not owner:IsVisible()
end

-- How long a change of this kind takes for this owner now: 0 means it snaps
local function TimeFor(owner, kind)
    local k = KINDS[kind]
    if not k then error("AllSet: no motion kind " .. tostring(kind)) end
    if k.off or held[owner] or not PR.Setting("motion") or Hidden(owner) then return 0, k end
    return k.duration, k
end

-- Whether something of this owner may move now (the hovers' waiting dots, Hover.lua): motion on, the owner not held
-- and shown; the same gates as a change's
function Motion.Moves(owner) return (TimeFor(owner, "fade")) > 0 end

-- Screen pixels per UI unit, read once per frame (the UI scale can change)
local perUnit = 1
local function ReadScale()
    local _, h = GetPhysicalScreenSize()
    perUnit = (h and h > 0) and h / 768 * UIParent:GetEffectiveScale() or 1
end
-- A position or size on whole screen pixels
function Motion.Pixel(v) return floor(v * perUnit + 0.5) / perUnit end
local Pixel = Motion.Pixel

local function Wake()
    if not driver:GetScript("OnUpdate") then driver:SetScript("OnUpdate", Tick) end
end

local function Track(c)
    if c.at then return end
    moving[#moving + 1] = c
    c.at = #moving
    Wake()
end

local function Untrack(c)
    local i = c.at
    if not i then return end
    local n = #moving
    local last = moving[n]
    moving[i], last.at = last, i
    moving[n] = nil
    c.at = nil
end

local function Slot(owner, key)
    local o = state[owner]
    if not o then o = {}; state[owner] = o end
    local s = o[key]
    if not s then s = {}; o[key] = s end
    return s
end

local function NewChannel(owner, key, prop, kind)
    local c = table.remove(channelPool) or {}
    c.owner, c.key, c.prop, c.kind = owner, key, prop, kind
    return c
end

---------------------------------------------------------------------------
-- Text: glyph cells
---------------------------------------------------------------------------
local function Chars(s, out)
    local n = 0
    local i, len = 1, #s
    while i <= len do                       -- no gmatch: its closure would be garbage on every text that moves
        local e = select(2, s:find("^[%z\1-\127\194-\244][\128-\191]*", i)) or i
        n = n + 1; out[n] = s:sub(i, e)
        i = e + 1
    end
    for k = #out, n + 1, -1 do out[k] = nil end
    return n
end

local function FontFrom(m, fs)
    local fo = fs.GetFontObject and fs:GetFontObject()
    if fo then m:SetFontObject(fo) end
    local file, size, flags = fs:GetFont()
    if file then m:SetFont(file, size, flags) end
    -- what a SetFont on the font string may have left different from its font object (shadow, line spacing), so a
    -- moving glyph is drawn exactly as the text that lands (15 Dec 2026: the bars' words jumped when they landed)
    if fs.GetShadowOffset and m.SetShadowOffset then
        m:SetShadowOffset(fs:GetShadowOffset())
        m:SetShadowColor(fs:GetShadowColor())
    end
    if fs.GetSpacing and m.SetSpacing then m:SetSpacing(fs:GetSpacing() or 0) end
end

local function Width(ch)
    if ch == " " then
        -- a space as it is inside a text: a lone space is measured by itself (the game may give it more than it takes
        -- between two letters, which showed as two spaces between a number and its unit)
        measure:SetText("aa")
        local without = measure:GetStringWidth()
        measure:SetText("a a")
        return measure:GetStringWidth() - without
    end
    measure:SetText(ch)
    return measure:GetStringWidth()
end

local function TakeGlyph(parent, fs)
    local list = glyphPool[parent]
    local g = list and table.remove(list)
    if not g then
        g = parent:CreateFontString(nil, fs.GetDrawLayer and fs:GetDrawLayer() or "OVERLAY")
        g.motionText = false
    end
    FontFrom(g, fs)
    g:SetText("")
    g.motionText = ""
    g:Show()
    return g
end

local function GiveGlyph(parent, g)
    g:Hide()
    g:ClearAllPoints()
    local list = glyphPool[parent]
    if not list then list = {}; glyphPool[parent] = list end
    list[#list + 1] = g
end

local function TakeCell(c, parent, fs)
    local cell = table.remove(cellPool) or {}
    cell.a, cell.b = TakeGlyph(parent, fs), TakeGlyph(parent, fs)
    cell.k, cell.f, cell.w, cell.vis, cell.num, cell.col = 0, 0, 0, 1, false, false
    c.n = c.n + 1
    c.cells[c.n] = cell
    return cell
end

local function ReleaseCells(c)
    local parent = c.parent
    for i = 1, c.n do
        local cell = c.cells[i]
        GiveGlyph(parent, cell.a); GiveGlyph(parent, cell.b)
        cell.a, cell.b = nil, nil
        cellPool[#cellPool + 1] = cell
        c.cells[i] = nil
    end
    c.n = 0
end

local function SetGlyph(g, ch, r, gr, b, alpha)
    if g.motionText ~= ch then g:SetText(ch); g.motionText = ch end
    g:SetTextColor(r, gr, b)
    g:SetAlpha(alpha)
end

-- The characters on screen right now (a flip that changes again goes on from them)
local SHOWN_ = {}
local function Shown(c, now)
    local out = SHOWN_
    if c.mode == "count" then
        local j = 0
        return (c.to:gsub("%d+", function()
            j = j + 1
            return tostring(floor(Sample(c.nums[j], now) + 0.5))
        end))
    end
    for i = #out, c.n + 1, -1 do out[i] = nil end
    for i = 1, c.n do
        local cell = c.cells[i]
        local ch
        if cell.steps == 0 then ch = cell.cb
        else
            local j = cell.f > 0.5 and cell.k + 1 or cell.k
            ch = j <= 0 and cell.ca or j >= cell.steps and cell.cb or ALPH[(cell.s0 + j - 1) % NALPH + 1]
        end
        out[i] = ch
    end
    return (table.concat(out):gsub(" +$", ""))
end

-- Where the game breaks `text` (its characters in B) into lines in a font string as wide as fs: each character's
-- line in lineOf (0 is the first); the number of lines. A space where a line breaks takes no width (zero[i]).
local wholeW                       -- the whole text's width, as Wrap last measured it (nil when it didn't)
local function Wrap(fs, B, n, lineOf, zero)
    for i = 1, n do lineOf[i] = 0; zero[i] = false end
    wholeW = nil
    local w = fs:GetWidth()
    if not w or w <= 0 then return 1 end
    measure:SetText(table.concat(B, "", 1, n))
    wholeW = measure:GetStringWidth()
    if wholeW <= w + 0.5 then return 1 end
    FontFrom(wrapMeasure, fs)
    wrapMeasure:SetWidth(w)
    measure:SetText("0")
    local lh = measure:GetStringHeight()
    local sp = fs.GetSpacing and fs:GetSpacing() or 0
    local line, i = 0, 1
    while i <= n do
        while i <= n and B[i] == " " do lineOf[i] = line; i = i + 1 end
        local s = i
        while i <= n and B[i] ~= " " do i = i + 1 end
        if s > n then break end
        wrapMeasure:SetText(table.concat(B, "", 1, i - 1))
        local lines = floor((wrapMeasure:GetStringHeight() + sp) / (lh + sp) + 0.5) - 1
        if lines > line then
            line = lines
            if s > 1 and B[s - 1] == " " then zero[s - 1] = true end
        end
        for j = s, i - 1 do lineOf[j] = line end
    end
    return line + 1
end

local A_, B_, LINE_, ZERO_, FROM_NUMS_, TO_NUMS_ = {}, {}, {}, {}, {}, {}
-- The numbers of a text into out (no gmatch: no garbage); how many
local function Numbers(t, out)
    local n, at = 0, 1
    while true do
        local a, b = t:find("%d+", at)
        if not a then break end
        n = n + 1; out[n] = tonumber(t:sub(a, b))
        at = b + 1
    end
    for x = #out, n + 1, -1 do out[x] = nil end
    return n
end

-- The characters' widths measured one by one add up to a little more or less than the whole text (kerning and the
-- game's rounding): the text would then be a little wider or narrower than its glyphs, a squeeze on the last frame, and
-- on the first one too until 367-alpha. On one line, the difference is shared among the cells that show: at the end
-- (side "wb", the text it lands on) and at the start (side "wa", the text at rest it starts from).
local function FitWidths(c, side, text, whole)
    if c.lines ~= 1 or text == "" then return end
    local sum, shown = 0, 0
    for i = 1, c.n do
        local w = c.cells[i][side]
        sum = sum + w
        if w > 0 then shown = shown + 1 end
    end
    if shown == 0 then return end
    if not whole then measure:SetText(text); whole = measure:GetStringWidth() end
    local d = (whole - sum) / shown
    if d == 0 then return end
    for i = 1, c.n do
        local cell = c.cells[i]
        if cell[side] > 0 then cell[side] = cell[side] + d end
    end
end
-- Both ends of a layout; a text turned while it moves starts from its glyphs as they are, so only its end is fitted
local function FitEnds(c, from, turned)
    local whole = wholeW
    FitWidths(c, "wb", c.to, whole)
    if turned then return end
    FitWidths(c, "wa", from, c.restW)
    c.restW = nil
    for i = 1, c.n do c.cells[i].w = c.cells[i].wa end
end

-- Lay a text channel out from the text drawn (from) to its target (c.to): its cells, lines and widths. old: the
-- cells before (a Counter retargeting keeps each column's width as drawn). turned: it moved already.
local function Layout(c, from, now, old, oldN, turned)
    local fs = c.fs
    FontFrom(measure, fs)
    local na, nb = Chars(from, A_), Chars(c.to, B_)
    local lines = Wrap(fs, B_, nb, LINE_, ZERO_)
    if not wholeW or nb == 0 then measure:SetText("0") end     -- a line's height: Wrap's whole text is one line too
    c.lh = measure:GetStringHeight()
    c.sp = fs.GetSpacing and fs:GetSpacing() or 0
    c.lines = lines
    local textH = lines * c.lh + (lines - 1) * c.sp
    local boxH = fs:GetHeight() or 0
    c.voff = 0
    if boxH > textH + 0.5 then
        local jv = fs.GetJustifyV and fs:GetJustifyV() or "MIDDLE"
        c.voff = jv == "TOP" and 0 or jv == "BOTTOM" and boxH - textH or (boxH - textH) / 2
    end
    c.n = 0
    local parent = c.parent
    if c.mode == "count" then
        -- the text's parts: each number a column per digit, the rest still
        local fromNums = FROM_NUMS_
        Numbers(from, fromNums)
        local i, num = 1, 0
        while i <= nb do
            if B_[i]:find("^%d$") then
                local e = i
                while e < nb and B_[e + 1]:find("^%d$") do e = e + 1 end
                num = num + 1
                local curve = c.nums[num]
                local a = fromNums[num] or 0
                local cols = #tostring(floor(max(abs(curve.p0), abs(curve.p1), a) + 0.5))
                for k = cols - 1, 0, -1 do
                    local cell = TakeCell(c, parent, fs)
                    cell.num, cell.col, cell.line, cell.steps = num, k, 0, 1
                    local p10 = 10 ^ k
                    cell.wa = (k == 0 or a >= p10) and Width(DIGIT[floor(a / p10) % 10]) or 0
                    local b = curve.p1
                    cell.wb = (k == 0 or b >= p10) and Width(DIGIT[floor(b / p10) % 10]) or 0
                    for o = 1, oldN or 0 do
                        local oc = old[o]
                        if oc.num == num and oc.col == k then cell.wa = oc.w end
                    end
                    cell.w = cell.wa
                end
                i = e + 1
            else
                local cell = TakeCell(c, parent, fs)
                cell.ca, cell.cb, cell.steps, cell.line = B_[i], B_[i], 0, 0
                cell.wa = Width(B_[i]); cell.wb = cell.wa; cell.w = cell.wa
                i = i + 1
            end
        end
        FitEnds(c, from, turned)
        return
    end
    local n = max(na, nb)
    for i = 1, n do
        local cell = TakeCell(c, parent, fs)
        local ca, cb = A_[i] or " ", B_[i] or " "
        cell.ca, cell.cb = ca, cb
        local ia, ib = ALPH_AT[ca], ALPH_AT[cb]
        if ca == cb then cell.steps = 0
        elseif not ia or not ib then cell.steps = 1
        else cell.steps = (ib - ia) % NALPH end
        cell.s0 = ia or 1
        cell.wa = A_[i] and Width(ca) or 0
        cell.wb = (B_[i] and not ZERO_[i]) and Width(cb) or 0
        cell.w = cell.wa
        cell.line = i <= nb and LINE_[i] or LINE_[nb] or 0
    end
    FitEnds(c, from, turned)
end

local LINE_W = {}
-- Draw a text channel at time now; true once it has landed
local function DrawText(c, now)
    local u = (now - c.t0) / c.dur
    if u > 1 then u = 1 elseif u < 0 then u = 0 end
    local e = Smooth(u)
    local r, g, b = c.r0 + (c.r1 - c.r0) * e, c.g0 + (c.g1 - c.g0) * e, c.b0 + (c.b1 - c.b0) * e
    c.r, c.g, c.b = r, g, b
    local landed = u >= 1
    local n = c.n
    for l = 1, c.lines do LINE_W[l] = 0 end
    local stag = n > 1 and (1 - Motion.SPAN) / (n - 1) or 0
    for i = 1, n do
        local cell = c.cells[i]
        if cell.num then
            local v = Sample(c.nums[cell.num], now)
            if v < 0 then v = 0 end
            local k = cell.col
            local p10 = 10 ^ k
            local pos
            if k == 0 then pos = v % 10
            else pos = floor(v / p10) % 10 + max(0, v % p10 - (p10 - 1)) end
            local fl = floor(pos)
            cell.k, cell.f = fl % 10, pos - fl
            cell.vis = k == 0 and 1 or min(1, max(0, v - (p10 - 1)))
            cell.w = cell.wa + (cell.wb - cell.wa) * e
            if now - c.nums[cell.num].t0 < c.nums[cell.num].dur then landed = false end
        else
            local ei = Smooth((u - (i - 1) * stag) / Motion.SPAN)
            cell.w = cell.wa + (cell.wb - cell.wa) * ei
            if cell.steps > 0 then
                local pos = ei * cell.steps
                local k = floor(pos)
                cell.k, cell.f = k, k >= cell.steps and 0 or pos - k
            else
                cell.k, cell.f = 0, 0
            end
        end
        local l = cell.line + 1
        LINE_W[l] = LINE_W[l] + cell.w
    end
    -- where each line starts, from the font string's edge its text is aligned to
    local fs, align = c.fs, c.align
    local relPoint = align == "RIGHT" and "TOPRIGHT" or align == "CENTER" and "TOP" or "TOPLEFT"
    local travel = Motion.TRAVEL * c.lh
    local x, line = 0, -1
    for i = 1, n do
        local cell = c.cells[i]
        if cell.line ~= line then line = cell.line; x = 0 end
        local lw = LINE_W[line + 1]
        local x0 = align == "RIGHT" and -lw or align == "CENTER" and -lw / 2 or 0
        local cx = Pixel(x0 + x + cell.w / 2)
        local base = Pixel(-(c.voff + line * (c.lh + c.sp) + c.lh))
        local out, inn
        if cell.num then
            out, inn = DIGIT[cell.k], DIGIT[(cell.k + 1) % 10]
        elseif cell.steps == 0 then
            out, inn = cell.cb, cell.cb
        else
            local k = cell.k
            out = k <= 0 and cell.ca or k >= cell.steps and cell.cb or ALPH[(cell.s0 + k - 1) % NALPH + 1]
            local k1 = k + 1
            inn = k1 >= cell.steps and cell.cb or ALPH[(cell.s0 + k1 - 1) % NALPH + 1]
        end
        local f, vis = cell.f, cell.vis
        cell.a:SetPoint("BOTTOM", fs, relPoint, cx, base + (f > 0 and Pixel(f * travel) or 0))
        SetGlyph(cell.a, out, r, g, b, (1 - f) * vis)
        cell.b:SetPoint("BOTTOM", fs, relPoint, cx, base - (f > 0 and Pixel((1 - f) * travel) or 0))
        SetGlyph(cell.b, inn, r, g, b, f > 0 and f * vis or 0)
        x = x + cell.w
    end
    return landed
end

-- Whether two texts are the same but for their numbers (each number as #), read in place: no strings made
local byte = string.byte
local function Same(a, i, ie, b, j, je)
    if ie - i ~= je - j then return false end
    for k = 0, ie - i do if byte(a, i + k) ~= byte(b, j + k) then return false end end
    return true
end
local function SameTemplate(a, b)
    local i, j = 1, 1
    while true do
        local a1, a2 = a:find("%d+", i)
        local b1, b2 = b:find("%d+", j)
        if not (a1 and b1) then return not a1 and not b1 and Same(a, i, #a, b, j, #b) end
        if not Same(a, i, a1 - 1, b, j, b1 - 1) then return false end
        i, j = a2 + 1, b2 + 1
    end
end

local function Plain(t) return not t:find("|", 1, true) and not t:find("\n", 1, true) end

-- Start (or turn) a text channel from what is drawn (from) toward c.to: Counter when only the numbers differ and the
-- text keeps to one line, else Flip-through. A Counter that turns keeps its numbers' speed and its columns' widths.
local function BeginText(c, from, now, dur, countDur)
    FontFrom(measure, c.fs)
    local same = SameTemplate(from, c.to)
    local keep = c.mode == "count" and same
    local oldCells, oldN = c.cells, c.n
    local turned = oldN > 0
    c.cells, c.n, c.spare = c.spare or {}, 0, nil
    if same and from ~= c.to and from:find("%d")
        and Wrap(c.fs, B_, Chars(c.to, B_), LINE_, ZERO_) == 1 then
        c.nums = c.nums or {}
        local j = Numbers(c.to, TO_NUMS_)
        Numbers(from, FROM_NUMS_)
        for x = 1, j do
            local d = TO_NUMS_[x]
            local curve = c.nums[x]
            if keep and curve then
                local v, s = Sample(curve, now)
                Aim(curve, now, v, s, d, countDur)
            else
                curve = curve or {}
                c.nums[x] = curve
                Aim(curve, now, FROM_NUMS_[x] or 0, 0, d, countDur)
            end
        end
        for i = #c.nums, j + 1, -1 do c.nums[i] = nil end
        c.mode, c.dur = "count", countDur
    else
        if c.nums then for i = #c.nums, 1, -1 do c.nums[i] = nil end end
        c.mode, c.dur = "flip", dur
    end
    c.t0 = now
    Layout(c, from, now, keep and oldCells or nil, keep and oldN or 0, turned)
    -- the cells before go back to their pools
    for i = 1, oldN do
        local cell = oldCells[i]
        GiveGlyph(c.parent, cell.a); GiveGlyph(c.parent, cell.b)
        cell.a, cell.b = nil, nil
        cellPool[#cellPool + 1] = cell
        oldCells[i] = nil
    end
    c.spare = oldCells
    Motion.starts = Motion.starts + 1
end

---------------------------------------------------------------------------
-- Landing and snapping
---------------------------------------------------------------------------
local function Release(c)
    Untrack(c)
    if c.fs then
        ReleaseCells(c)
        c.fs, c.parent = nil, nil
    end
    c.owner, c.key, c.ctx, c.apply, c.pending, c.waiting, c.started = nil, nil, nil, nil, nil, nil, nil
    c.isText, c.mode = nil, nil
    channelPool[#channelPool + 1] = c
end

local function RestText(fs, text, r, g, b, alpha)
    fs:SetText(text)
    if r then fs:SetTextColor(r, g, b) end
    if alpha then fs:SetAlpha(alpha) end
end

-- Land a channel on its newest target at once, and put that target to rest
local function Land(c)
    local slot = Slot(c.owner, c.key)
    if c.isText then
        local final = c.pending or c.to
        local fr, fg, fb = c.r1, c.g1, c.b1
        if c.pending then fr, fg, fb = c.pr or fr, c.pg or fg, c.pb or fb end
        RestText(c.fs, final, fr, fg, fb, c.alpha0)
        slot.text, slot.r, slot.g, slot.b = final, fr, fg, fb
    else
        local final = c.pending or c.p1
        c.apply(c.ctx, final)
        slot[c.prop] = final
    end
    Release(c)
end
Motion.Land = Land

-- Every channel of an owner (nil: of every owner) lands on its target now: a panel closing, switching player, motion
-- turned off
function Motion.Settle(owner)
    for i = #moving, 1, -1 do
        local c = moving[i]
        if c and (owner == nil or c.owner == owner) then Land(c) end
    end
    if not moving[1] then driver:SetScript("OnUpdate", nil) end
end

-- While an owner is held, its targets snap (a panel drawing what it already knows: opening, another player); holding
-- lands what moves
function Motion.Hold(owner, on)
    held[owner] = on and true or nil
    if on then Motion.Settle(owner) end
end

-- Forget an owner's key (a released item) or the whole owner: its channels land, its values at rest go
function Motion.Forget(owner, key)
    for i = #moving, 1, -1 do
        local c = moving[i]
        if c and c.owner == owner and (key == nil or c.key == key) then Land(c) end
    end
    local o = state[owner]
    if o then
        if key == nil then state[owner] = nil else o[key] = nil end
    end
end

---------------------------------------------------------------------------
-- Targets
---------------------------------------------------------------------------
-- A number: move what is drawn to target; apply(ctx, value) draws it. The first target of a channel is drawn at once.
function Motion.To(owner, key, prop, target, kind, apply, ctx)
    local slot = Slot(owner, key)
    local e = slot[prop]
    local dur, k = TimeFor(owner, kind)
    if e == nil then slot[prop] = target; apply(ctx, target); return end
    local now
    if type(e) == "table" then
        e.apply, e.ctx = apply, ctx
        if e.pending ~= nil then
            if e.pending == target then return end
        elseif e.p1 == target then return end
        if dur == 0 then e.pending = nil; e.p1 = target; Land(e); return end
        now = Now()
        if k.every and e.started and now - e.started < k.every then e.pending = target; return end
        local v, s = Sample(e, now)
        if e.waiting then v, s = e.p1, 0 end
        e.waiting, e.pending = nil, nil
        Aim(e, now, v, s, target, dur)
        e.started = now
        Motion.starts = Motion.starts + 1
        return
    end
    if e == target then return end
    if dur == 0 then slot[prop] = target; apply(ctx, target); return end
    now = Now()
    local c = NewChannel(owner, key, prop, kind)
    c.apply, c.ctx = apply, ctx
    c.p0, c.v0, c.p1, c.t0, c.dur = e, 0, e, now, dur
    Aim(c, now, e, 0, target, dur)
    c.started = now
    slot[prop] = c
    Track(c)
    Motion.starts = Motion.starts + 1
end

-- A text at rest keeps its colour beside it (slot.r, slot.g, slot.b), so the same colour again starts nothing (the
-- game may hand a colour back rounded); a number of the same key must not be named text, r, g or b
local function Rest(slot, fs, text, r, g, b)
    slot.text = text
    if r then slot.r, slot.g, slot.b = r, g, b end
    RestText(fs, text, r, g, b)
end

-- A font string's text (and colour, when r, g, b are given): Counter or Flip-through from what is drawn. The first
-- text of a key is drawn at once. kind: "text" (the default), "perf" or "offline".
function Motion.Text(owner, key, fs, text, kind, r, g, b)
    text = text or ""
    kind = kind or "text"
    local slot = Slot(owner, key)
    local e = slot.text
    local dur, k = TimeFor(owner, kind)
    local countDur = dur > 0 and (k.count or dur) or 0
    if type(e) == "table" then
        if e.fs ~= fs then Land(e); slot.text = nil; return Motion.Text(owner, key, fs, text, kind, r, g, b) end
        local cur = e.pending or e.to
        local cr, cg, cb = e.r1, e.g1, e.b1
        if e.pending then cr, cg, cb = e.pr or cr, e.pg or cg, e.pb or cb end
        if cur == text and (r == nil or (cr == r and cg == g and cb == b)) then return end
        e.pending, e.pr, e.pg, e.pb = text, r or cr, g or cg, b or cb
        if dur == 0 or not Plain(text) then Land(e); return end
        local now = Now()
        if k.every and e.started and now - e.started < k.every then return end
        local from = e.waiting and e.to or Shown(e, now)
        if e.waiting then e.r, e.g, e.b = e.r1, e.g1, e.b1 end
        e.r0, e.g0, e.b0 = e.r, e.g, e.b
        e.r1, e.g1, e.b1 = e.pr, e.pg, e.pb
        e.to, e.waiting, e.pending = text, nil, nil
        e.started = now
        fs:SetText(text)
        fs:SetTextColor(e.r1, e.g1, e.b1)
        fs:SetAlpha(0)
        BeginText(e, from, now, dur, countDur)
        DrawText(e, now)
        return
    end
    if e == nil then Rest(slot, fs, text, r, g, b); Motion.Wait(owner, fs, text); return end
    if e == text and (r == nil or (slot.r == r and slot.g == g and slot.b == b)) then Motion.Wait(owner, fs, text); return end
    if dur == 0 or not (Plain(e) and Plain(text)) then Rest(slot, fs, text, r, g, b); Motion.Wait(owner, fs, text); return end
    local now = Now()
    local r0, g0, b0 = slot.r, slot.g, slot.b
    if r0 == nil then r0, g0, b0 = fs:GetTextColor() end
    local c = NewChannel(owner, key, "text", kind)
    c.isText, c.fs, c.parent = true, fs, fs:GetParent()
    c.cells, c.n = c.cells or {}, 0
    c.align = fs.GetJustifyH and fs:GetJustifyH() or "LEFT"
    if c.align ~= "RIGHT" and c.align ~= "CENTER" then c.align = "LEFT" end
    c.to, c.mode = text, nil
    c.r0, c.g0, c.b0 = r0, g0, b0
    c.r1, c.g1, c.b1 = r or r0, g or g0, b or b0
    c.r, c.g, c.b = r0, g0, b0
    c.alpha0 = fs:GetAlpha()
    c.started = now
    c.restW = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or nil     -- the text at rest, as wide as it is
    slot.text = c
    fs:SetText(text)
    fs:SetTextColor(c.r1, c.g1, c.b1)
    fs:SetAlpha(0)
    BeginText(c, e, now, dur, countDur)
    Track(c)
    DrawText(c, now)
    Motion.Wait(owner, fs, text)
end

---------------------------------------------------------------------------
-- Waiting words (Holger, 13 Dec 2026, the waiting rule): a value on its way reads "Checking...", "Measuring..." or
-- "Loading...", its three dots lighting up one after another while it shows. One timer for every window and hover
-- (OnUpdate only while a waiting word shows and may move: motion on, its owner shown and not held; with motion off
-- the word stands still). Every text that ends in "..." is a waiting word (no text is ever cut short, so "..." only
-- ever means waiting): Motion.Text registers it, the hovers (Hover.lua) register their lines. The font string keeps
-- the word; a step writes it with one dot lit, and the word as it is goes back when it stops.
---------------------------------------------------------------------------
Motion.WAIT_STEP = 0.35         -- seconds each dot stays lit
local LIT, DIM = "|cffdcdcdc.|r", "."
local dotted = {}
local waits = setmetatable({}, { __mode = "k" })   -- [font string] = { owner, word, k }
local waitFrame
-- Whether a text is a waiting word
function Motion.IsWaiting(text) return type(text) == "string" and text:sub(-3) == "..." and #text > 3 end
-- The word with its k-th dot lit (k 0: the word as it is)
function Motion.WaitText(word, k)
    if k == 0 then return word end
    local key = word .. k
    local t = dotted[key]
    if not t then
        local base = word:sub(1, -4)
        t = base .. (k == 1 and LIT or DIM) .. (k == 2 and LIT or DIM) .. (k == 3 and LIT or DIM)
        dotted[key] = t
    end
    return t
end
local function Unlit(t) return type(t) == "string" and (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) or t end
local function StopWait(fs, w)
    if fs.GetText and Unlit(fs:GetText()) == w.word and fs:GetText() ~= w.word then fs:SetText(w.word) end
    waits[fs] = nil
end
local waitAcc = 0
local function WaitTick(_, elapsed)
    waitAcc = waitAcc + (elapsed or 0)
    if waitAcc < 0.05 then return end
    waitAcc = 0
    local k = floor(Now() / Motion.WAIT_STEP) % 3 + 1
    for fs, w in pairs(waits) do
        -- the word went (a new text), or its owner may no longer move: the word as it is, and it stops
        if not (fs.GetText and Unlit(fs:GetText()) == w.word) or not Motion.Moves(w.owner) then
            StopWait(fs, w)
        elseif w.k ~= k then
            w.k = k
            fs:SetText(Motion.WaitText(w.word, k))
        end
    end
    if not next(waits) then waitFrame:SetScript("OnUpdate", nil) end
end
-- A font string of owner shows a waiting word: its dots light up while owner may move (again on every call: a window
-- shown again calls it with the same text)
function Motion.Wait(owner, fs, word)
    if not (fs and Motion.IsWaiting(word) and Motion.Moves(owner)) then return end
    -- a word wider than its box wraps, and a wrap inside a colour code draws the code as letters ("|cffdcdc..."):
    -- it keeps its dots still (a box of no width of its own never wraps)
    local boxW = fs.GetWidth and fs:GetWidth() or 0
    if boxW > 0 and fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() > boxW then return end
    local w = waits[fs]
    if w and w.owner == owner and w.word == word then return end
    waits[fs] = { owner = owner, word = word }
    if not waitFrame then waitFrame = CreateFrame("Frame"); Motion.waitFrame = waitFrame end
    waitFrame:SetScript("OnUpdate", WaitTick)
end
-- Every waiting word of owner stops now, each put back as it is (a hover cleared or hidden)
function Motion.Unwait(owner)
    for fs, w in pairs(waits) do
        if w.owner == owner then StopWait(fs, w) end
    end
    if waitFrame and not next(waits) then waitFrame:SetScript("OnUpdate", nil) end
end
-- Whether the waiting dots' timer runs (the tests)
function Motion.WaitRuns() return waitFrame ~= nil and waitFrame:GetScript("OnUpdate") ~= nil end

-- The value a key shows at rest or is moving to (what tooltips and tests read: the target, never a value in between)
function Motion.Target(owner, key, prop)
    local o = state[owner]
    local e = o and o[key] and o[key][prop]
    if type(e) == "table" then
        if e.isText then return e.pending or e.to end
        return e.pending or e.p1
    end
    return e
end

-- The channel moving a key's prop, or nil at rest (the tests)
function Motion.Channel(owner, key, prop)
    local o = state[owner]
    local e = o and o[key] and o[key][prop]
    return type(e) == "table" and e or nil
end

-- How many channels move, and how many cells and channels wait in the pools (the tests)
function Motion.Counts()
    local glyphs = 0
    for _, list in pairs(glyphPool) do glyphs = glyphs + #list end
    return #moving, #channelPool, #cellPool, glyphs
end

---------------------------------------------------------------------------
-- Keyed items: one item per key, never two (a column by player GUID, a row by its key, a quest line by quest ID)
---------------------------------------------------------------------------
-- A window's keyed list. Each redraw: list:Begin(), list:Use(key) for every key it shows, in any order, then list:End().
-- Use hands back the key's item: the one it already has, else one from the list's pool, else make(key). An item's
-- state: "entering" (a new key), "shown", "leaving" (a key not used in a pass), then released: release(item, key)
-- hides it, it goes back to the pool (never handed out while it still leaves) and Motion forgets item.motionKey. A key
-- used again while leaving turns round with the same item; a key that comes back after its release gets its old
-- item again while it waits in the pool. enter and leave are the kinds that time the two states
-- (Motion.KINDS, with the same gates as every channel); nil: they pass in the same pass, as while nothing moves yet.
-- item.motionKey (prefix .. key) is the key its channels go by, so two lists of one owner never share a channel.
local List = {}
List.__index = List

function Motion.List(owner, prefix, make, release, enter, leave)
    return setmetatable({ owner = owner, prefix = prefix or "", make = make, release = release, enter = enter,
                          leave = leave, items = {}, state = {}, since = {}, used = {}, pool = {}, pass = 0, made = 0,
                          turned = 0 }, List)
end

-- A state's time for this list's owner now (0: it passes at once)
function List:Time(which)
    local kind = self[which]
    if not kind then return 0 end
    return (TimeFor(self.owner, kind))
end

function List:Begin() self.pass = self.pass + 1 end

-- The key's item and its state
function List:Use(key)
    local it = self.items[key]
    local s = self.state[key]
    if it then
        if s == "leaving" then
            s = "entering"
            self.since[key] = Now()
            self.turned = self.turned + 1
        end
    else
        -- from the pool: the item this key had last, when it is still there (a paper doll keeps its 3D model), else
        -- the last one in
        local pool = self.pool
        local n = #pool
        local at = n
        for i = n, 1, -1 do if pool[i].lastKey == key then at = i; break end end
        it = pool[at]
        if it then pool[at] = pool[n]; pool[n] = nil end
        if not it then
            it = self.make(key)
            self.made = self.made + 1
        end
        self.items[key] = it
        s = "entering"
        self.since[key] = Now()
    end
    if it.keyOf ~= key then it.keyOf, it.motionKey = key, self.prefix .. tostring(key) end
    self.state[key] = s
    self.used[key] = self.pass
    return it, s
end

local function Free(self, key)
    local it = self.items[key]
    Motion.Forget(self.owner, it.motionKey)       -- first: landing a fade in flight draws the item shown, the release hides it
    self.release(it, key)
    it.keyOf, it.motionKey, it.lastKey = nil, nil, key
    self.items[key], self.state[key], self.since[key], self.used[key] = nil, nil, nil, nil
    self.pool[#self.pool + 1] = it
end

-- The pass ends: a key not used leaves; states whose time is up pass on (leaving: released)
function List:End()
    local now = Now()
    local enterT, leaveT = self:Time("enter"), self:Time("leave")
    for key in pairs(self.items) do
        local s = self.state[key]
        if self.used[key] ~= self.pass and s ~= "leaving" then
            s = "leaving"
            self.state[key], self.since[key] = s, now
        end
        if s == "leaving" then
            if now - self.since[key] >= leaveT then Free(self, key) end
        elseif s == "entering" and now - self.since[key] >= enterT then
            self.state[key] = "shown"
        end
    end
end

-- States whose time is up pass on between two passes (entering: shown; leaving: released), so a leaving item doesn't
-- wait for its window's next redraw to go back to the pool; true when one was released
function List:Step()
    local now = Now()
    local enterT, leaveT = self:Time("enter"), self:Time("leave")
    local freed = false
    for key in pairs(self.items) do
        local s = self.state[key]
        if s == "leaving" and now - self.since[key] >= leaveT then Free(self, key); freed = true
        elseif s == "entering" and now - self.since[key] >= enterT then self.state[key] = "shown" end
    end
    return freed
end

-- Every item at its end state now: entering ones shown, leaving ones released (a window closing)
function List:Settle()
    for key in pairs(self.items) do
        if self.state[key] == "leaving" then Free(self, key) else self.state[key] = "shown" end
    end
end

-- Every key gone at once (nothing to show)
function List:Clear()
    self:Begin()
    self:End()
    self:Settle()
end

function List:Get(key) return self.items[key] end
-- Whether the key was used in this pass (before End: a key not used yet will leave)
function List:Used(key) return self.used[key] == self.pass end
function List:State(key) return self.state[key] end

-- How many items the list holds, how many wait in its pool, how many it ever made, and turned round (the tests)
function List:Counts()
    local n = 0
    for _ in pairs(self.items) do n = n + 1 end
    return n, #self.pool, self.made, self.turned
end

---------------------------------------------------------------------------
-- The driver's frame
---------------------------------------------------------------------------
local function Step(c, now)
    local k = KINDS[c.kind]
    if c.waiting then
        if now - c.started < k.every then return end
        if c.pending ~= nil then
            local target = c.pending
            c.pending, c.waiting = nil, nil
            c.started = now
            if c.isText then
                local from = c.to
                c.to = target
                c.r0, c.g0, c.b0 = c.r1, c.g1, c.b1
                c.r1, c.g1, c.b1 = c.pr or c.r1, c.pg or c.g1, c.pb or c.b1
                c.fs:SetText(target)
                c.fs:SetTextColor(c.r1, c.g1, c.b1)
                c.fs:SetAlpha(0)
                BeginText(c, from, now, k.duration, k.count or k.duration)
                DrawText(c, now)
            else
                Aim(c, now, c.p1, 0, target, k.duration)
                Motion.starts = Motion.starts + 1
            end
            return
        end
        Land(c)
        return
    end
    if c.isText then
        if DrawText(c, now) then
            if k.every then
                ReleaseCells(c)
                RestText(c.fs, c.to, c.r1, c.g1, c.b1, c.alpha0)
                c.waiting = true
            else
                Land(c)
            end
        end
        return
    end
    local v = Sample(c, now)
    if now - c.t0 >= c.dur then
        if k.every then c.apply(c.ctx, c.p1); c.waiting = true else Land(c) end
        return
    end
    if k.pixel then
        -- on a whole screen pixel, never past either end (a height rounded past its target grew, then shrank back)
        local pv, lo, hi = Pixel(v), c.p0, c.p1
        if lo > hi then lo, hi = hi, lo end
        if pv > hi then pv = floor(hi * perUnit) / perUnit
        elseif pv < lo then pv = math.ceil(lo * perUnit) / perUnit end
        if pv >= lo and pv <= hi then v = pv end           -- else both ends within one pixel: as it is
    end
    c.apply(c.ctx, v)
end

local function StepOne(c, now, off)
    if off or held[c.owner] or Hidden(c.owner) then Land(c) else Step(c, now) end
end

Tick = function()
    local now = Now()
    Motion.ticks = Motion.ticks + 1
    ReadScale()
    local off = not PR.Setting("motion")
    for i = #moving, 1, -1 do
        local c = moving[i]
        if c and not PR.Guard("motion", StepOne, c, now, off) then
            -- a channel that fails is dropped: one stuck channel stopped every other one, every frame (10 Dec 2026)
            Untrack(c)
        end
    end
    if not moving[1] then driver:SetScript("OnUpdate", nil) end
end
ReadScale()
