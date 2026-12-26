-- Layer: presentation
-- AllSet: the one bar every window shows a value as (PR.NewBar, PR.PaintBar) and its colours, one per grade and one for
-- no grade (PR.GRADE_BAR, PR.BAR_NEUTRAL, PR.BarLight). It only draws: who paints a bar says how full, in which colour
-- and with which words.
local _, ns = ...
local PR = ns.PR

-- The bars' colours, each a flat fill (Holger, 8 Dec 2026: "no emboss"; FLAT below), at 75% of the textured bars'
-- tints (Holger's pick A the same morning: the flat fills at full strength were too bright; 75% is as bright as the old
-- textured bars at their right end). Green was the game's health bar green, measured in a screenshot, 3 Dec 2026.
local GREEN, YELLOW, RED = { 0.38, 0.56, 0.22 }, { 0.68, 0.54, 0.15 }, { 0.6, 0.17, 0.14 }
-- A bar with no grade, and the Quest log's quests not yet ready to turn in: gun metal with a hint of blue, #66737f
-- (Holger, 8 Dec 2026; light gun metal #8a99a4, his pick A of 7 Dec 2026, too bright as a flat fill; the gun metal
-- #39434a, his pick G2 of 7 Dec, almost invisible in game under the textured fill's dark left end; a plain 45% grey before)
-- Since 15 Dec 2026 (Holger, calm-party-rows round 13: every cell with no grade one grey bar, the dark grey of a folded
-- lamp with no grade) a bar with no grade is warm grey, #5a554e, on that lamp's dark grey, its words grey (PR.PaintBar);
-- the Quest log's quests not yet ready stay gun metal (QUEST_TAIL, DetailsRows.lua)
local NEUTRAL = { 0.353, 0.333, 0.306 }

-- Colours come from grades (Grades.lua, the rules layer): a panel turns "good", "warn" and "bad" into a colour and
-- decides nothing itself. Without grades a bar is neutral grey and a text white: plain state (the layer rule).
local BAR_COLOR = { good = GREEN, warn = YELLOW, bad = RED }
PR.GRADE_BAR = BAR_COLOR           -- the tooltip checks read a bar's grade from its colour (TooltipChecks.lua)
-- How lit a bar's track is (Holger, 15 Dec 2026, calm-party-rows round 12: "lit means look here"): a yellow or red
-- bar's track at 62% of its colour, so a problem lights up whatever its fill; a green one's dim, at 24%; one with no
-- grade 68% of its warm grey, the no-grade lamp's dark grey (0.25, 0.24, 0.22: bright enough to tell an empty track
-- from the black behind it). Returns the light and whether the colour is a grade's.
do
    local light = { [GREEN] = 0.24, [YELLOW] = 0.62, [RED] = 0.62 }
    PR.BAR_UNLIT, PR.BAR_NONE_LIGHT = light[GREEN], 0.68
    function PR.BarLight(color)
        local l = light[color]
        if l then return l, true end
        return PR.BAR_NONE_LIGHT, false
    end
end
PR.BAR_NEUTRAL = NEUTRAL           -- a lamp with no grade (PartyPanel.lua) is a no-grade bar's track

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
    b.light = Line(b, "ARTWORK", 2, 1, 1, 1, 0.12)              -- the track's light along the top
    b.light:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    b.light:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, 0)
    b.fillLight = Line(b, "ARTWORK", 3, 1, 1, 1, 0.114)         -- over the fill: 22% with the track's
    b.shade = Line(b, "ARTWORK", 2, 0, 0, 0, 0.35)              -- the shade along the foot
    b.shade:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    b.shade:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    local file, size = b.text:GetFont()       -- outlined: readable over the fill's bright edge (found in game)
    if file then b.text:SetFont(file, size, "OUTLINE") end
    b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
    return b
end
-- What Motion draws on a bar (PR.PaintBar): its fill as a share of the track, its colour, a part at a time, the
-- track's light and the words' grey; the fill's light follows the fill
local function ApplyLit(b)
    local w = b.width * math.min(b.drawnFill or 0, 1)
    if w == b.litW and b.width == b.litOf then return end     -- the light where it is: no calls
    b.litW, b.litOf = w, b.width
    b.fillLight:SetShown(w >= 1)
    b.fillLight:ClearAllPoints()
    b.fillLight:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    b.fillLight:SetWidth(math.max(1, w))
end
-- A bar w wide (the party panel's columns glide their widths): its fill and light at the shares drawn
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
local function ApplyRed(b, v) b.drawnColor[1] = v; ApplyBarColor(b) end
local function ApplyGreen(b, v) b.drawnColor[2] = v; ApplyBarColor(b) end
local function ApplyBlue(b, v) b.drawnColor[3] = v; ApplyBarColor(b) end
local function ApplyLight(b, v) b.drawnLight = v; ApplyBarColor(b) end
-- What a bar shows: text on it, part of total filled in color ({ r, g, b }), in the window owner that moves (Motion.lua)
-- under key: the fill glides (kind bar, as a share of the track, so a new total moves it too), the colour and the
-- track's light glide (kind color), the text counts or flips (kind text); kind (optional) "perf": every part at most
-- once every 2 s (Framerate and Network), "snap": at once. The first paint of a key, a window opening, or motion off:
-- all at once. A bar with no grade (PR.BarLight) has grey words.
local WORDS_GREY = 0.66                    -- #a8a8a8, a no-grade bar's words (Holger, 15 Dec 2026, round 13)
PR.WORDS_GREY = { WORDS_GREY, WORDS_GREY, WORDS_GREY }     -- and words with no grade beside the bars (the Others words)
function PR.PaintBar(b, text, part, total, color, owner, key, kind)
    total = math.max(1, total)
    b:SetMinMaxValues(0, total)
    b.wantColor = color             -- the colour it should be drawn in (read through the interface)
    b.total = total
    local from = math.min(part, total)
    if b.drawnFill then ApplyFill(b, b.drawnFill) end          -- the fill as drawn, on the new scale
    b.drawnColor = b.drawnColor or { color[1], color[2], color[3] }
    local light, graded = PR.BarLight(color)
    local M = PR.Motion
    local slow = (kind == "perf" or kind == "snap") and kind or nil
    M.To(owner, key, "fill", math.max(0, from) / total, slow or "bar", ApplyFill, b)
    M.To(owner, key, "red", color[1], slow or "color", ApplyRed, b)
    M.To(owner, key, "green", color[2], slow or "color", ApplyGreen, b)
    M.To(owner, key, "blue", color[3], slow or "color", ApplyBlue, b)
    M.To(owner, key, "light", light, slow or "color", ApplyLight, b)
    local w = graded and 1 or WORDS_GREY
    M.Text(owner, key, b.text, text, slow or "text", w, w, w)
end
