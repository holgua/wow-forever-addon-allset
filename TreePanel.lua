-- Layer: presentation
-- AllSet: what a player's rows are made of: the pool a model takes its rows and categories from (PR.ModelPool) and the
-- bar a value is shown as (PR.NewBar, PR.PaintBar). It only formats: a model says what to show, and text is never cut
-- short. (The file is named after the window it held until 25 Dec 2026, the details panel.)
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

-- A value shown as a bar, as low as a row of text, the text centred on it (the Details tab's cells). width: the bar's.
-- Since 15 Dec 2026 (Holger, "the bar is a lamp", L3, calm-party-rows round 18) a bar is drawn as the party panel's
-- folded lamps are (FOLD.Lamp): 16 high, the whole bar a lamp of its grade, dimmed (the track), the filled part the
-- same lamp lit (the fill), a light along the top (white 22% over the fill, 12% over the track) and a shade along the
-- foot (black 35%), a black edge 1 outside; no line where the fill ends (Holger, 22 Dec 2026: it landed a pixel short
-- of the snapped fill and left a bright sliver). The track's light says where to look (PR.BarLight): a yellow or red
-- bar's track lit, a green one's dim.
PR.BAR_H = 16
-- Every fill flat, one colour at any length, no texture (Holger, 8 Dec 2026: "no emboss", every bar like the
-- empty ones; the modern unit frames' health fill atlas until then, whose dark-to-light gradient and dark inner
-- edge were stretched over each fill's length: a short fill a squeezed stub, the Quest log's open quests dark
-- again after the green, a full bar embossed and an empty one flat)
local FLAT = "Interface\\Buttons\\WHITE8x8"
-- The ground a track's colour is dimmed towards (#0b0a09, the panel's dark)
PR.BAR_GROUND = { 0.043, 0.039, 0.035 }
local GROUND = PR.BAR_GROUND
-- A track's colour: color at light (0 to 1) over the ground, into out
function PR.BarTrack(color, light, out)
    out = out or {}
    for i = 1, 3 do out[i] = color[i] * light + GROUND[i] * (1 - light) end
    return out
end
local function Line(b, layer, sub, r, g, bl, a)
    local t = b:CreateTexture(nil, layer, nil, sub)
    t:SetColorTexture(r, g, bl, a)
    t:SetHeight(1)
    return t
end
function PR.NewBar(parent, width)
    local b = CreateFrame("StatusBar", nil, parent)
    b:SetSize(width, PR.BAR_H)
    b.width = width
    b:SetStatusBarTexture(FLAT)
    b.edge = b:CreateTexture(nil, "BACKGROUND", nil, -8)       -- the black edge, 1 outside, as a lamp's
    b.edge:SetColorTexture(0, 0, 0, 1)
    b.edge:SetPoint("TOPLEFT", b, "TOPLEFT", -1, 1)
    b.edge:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 1, -1)
    -- the track: the whole bar, edge to edge, its colour dimmed (lit or not, PR.BarLight), so an empty bar ("0 left",
    -- "Broken") shows its grade too (Holger's screenshot, 7 Dec 2026: a red "0 left" black on the panel)
    b.track = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    b.track:SetAllPoints(b)
    b.tail = b:CreateTexture(nil, "ARTWORK")     -- p.Bar's tail: the fill texture in the tail's colour
    b.tail:Hide()
    b.light = Line(b, "ARTWORK", 2, 1, 1, 1, 0.12)              -- the track's light along the top
    b.light:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    b.light:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, 0)
    b.fillLight = Line(b, "ARTWORK", 3, 1, 1, 1, 0.114)         -- over the fill and tail: 22% with the track's
    b.shade = Line(b, "ARTWORK", 2, 0, 0, 0, 0.35)              -- the shade along the foot
    b.shade:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    b.shade:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    local file, size = b.text:GetFont()       -- outlined: readable over the fill's bright edge (found in game)
    if file then b.text:SetFont(file, size, "OUTLINE") end
    b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
    return b
end
-- What Motion draws on a bar (PR.PaintBar): its fill as a share of the track, its tail (the Quest log's open quests:
-- the same flat fill in the tail's colour, right after the fill as drawn, as long as its share of the track), its
-- colour, a part at a time, the track's light and the words' grey; the fill's light follows the fill and tail
local function ApplyLit(b)
    local fill = math.min(b.drawnFill or 0, 1)
    local n = math.min(b.drawnTail or 0, 1 - fill)
    if n <= 0 or not b.tailColor then b.tail:Hide(); n = 0
    else
        b.tail:ClearAllPoints()
        b.tail:SetPoint("TOPLEFT", b, "TOPLEFT", b.width * fill, 0)
        b.tail:SetSize(b.width * n, PR.BAR_H)
        b.tail:Show()
    end
    local w = b.width * (fill + n)
    if w == b.litW and b.width == b.litOf then return end     -- the light where it is: no calls
    b.litW, b.litOf = w, b.width
    b.fillLight:SetShown(w >= 1)
    b.fillLight:ClearAllPoints()
    b.fillLight:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    b.fillLight:SetWidth(math.max(1, w))
end
-- A bar w wide (the party panel's columns glide their widths): its fill, tail and light at the shares drawn
function PR.ApplyBarWidth(b, w)
    if b.width == w then return end
    b:SetWidth(w)
    b.width = w
    ApplyLit(b)
end
local function ApplyBarColor(b)
    local c = b.drawnColor
    b:SetStatusBarColor(c[1], c[2], c[3])
    b.trackColor = PR.BarTrack(c, b.drawnLight or 0, b.trackColor)  -- the track as drawn (read through the interface)
    local t = b.trackColor
    b.track:SetColorTexture(t[1], t[2], t[3])
end
local function ApplyFill(b, v)
    b.drawnFill = v
    b:SetValue(v * b.total)
    ApplyLit(b)
end
local function ApplyTail(b, v) b.drawnTail = v; ApplyLit(b) end
local function ApplyRed(b, v) b.drawnColor[1] = v; ApplyBarColor(b) end
local function ApplyGreen(b, v) b.drawnColor[2] = v; ApplyBarColor(b) end
local function ApplyBlue(b, v) b.drawnColor[3] = v; ApplyBarColor(b) end
local function ApplyLight(b, v) b.drawnLight = v; ApplyBarColor(b) end
-- What a bar shows: text on it, part of total filled in color ({ r, g, b }), and an optional tail (in tailColor), in
-- the window owner that moves (Motion.lua) under key: the fill and the tail glide (kind bar, as a share of the track,
-- so a new total moves them too), the colour and the track's light glide (kind color), the text counts or flips (kind
-- text); kind (optional) "perf": every part at most once every 2 s (Framerate and Network), "snap": at once. The
-- first paint of a key, a window opening or switching player, or motion off: all at once. A bar with no grade
-- (PR.BarLight) has grey words.
local WORDS_GREY = 0.66                    -- #a8a8a8, a no-grade bar's words (Holger, 15 Dec 2026, round 13)
PR.WORDS_GREY = { WORDS_GREY, WORDS_GREY, WORDS_GREY }     -- and words with no grade beside the bars (the Others words)
function PR.PaintBar(b, text, part, total, color, tail, tailColor, owner, key, kind)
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
    local light, graded = PR.BarLight(color)
    local M = PR.Motion
    local slow = (kind == "perf" or kind == "snap") and kind or nil
    M.To(owner, key, "fill", math.max(0, from) / total, slow or "bar", ApplyFill, b)
    M.To(owner, key, "tail", math.max(0, n) / total, slow or "bar", ApplyTail, b)
    M.To(owner, key, "red", color[1], slow or "color", ApplyRed, b)
    M.To(owner, key, "green", color[2], slow or "color", ApplyGreen, b)
    M.To(owner, key, "blue", color[3], slow or "color", ApplyBlue, b)
    M.To(owner, key, "light", light, slow or "color", ApplyLight, b)
    local w = graded and 1 or WORDS_GREY
    M.Text(owner, key, b.text, text, slow or "text", w, w, w)
end
