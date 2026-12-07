-- Layer: presentation
-- The tooltip checks (Holger, 7 Dec 2026: "the selftest doesnt test hover content"): PR.MouseSweep (Mouse.lua) hovers
-- every place that takes the mouse; once a tooltip shows, these check how it is drawn and whether it says what the
-- window beside it shows. One copy for `/allset selftest` in the game and for the visual tests in the fake client.
--
-- Drawn (every tooltip): its texts and drawings inside the screen, no line cut short, a line's two halves apart, no text over another text,
-- AllSet's drawings in it (the scales, PR.TooltipOverlay) inside it and over no text, and clear of what it describes.
-- Agrees (the details panel's rows): the tooltip against what the panel draws, the row hovered and the other rows, and
-- its own sums; never against the code that builds it. Reads what is drawn only: no cache, no rules.
local _, ns = ...
local PR = ns.PR

local function Plain(t) return t and PR.PlainText(t) or "" end
local function Shown(o) return o and (not o.IsShown or o:IsShown()) end
local function Overlap(a, b, slack)
    return math.min(a[3], b[3]) - math.max(a[1], b[1]) > slack and math.min(a[4], b[4]) - math.max(a[2], b[2]) > slack
end
local function Inside(a, b, slack)
    return a[1] >= b[1] - slack and a[2] >= b[2] - slack and a[3] <= b[3] + slack and a[4] <= b[4] + slack
end

-- The colour a text is drawn in: its first colour code ("|cffff4d4d"), else the font string's own (r, g, b)
function PR.TextColor(text, r, g, b)
    local hex = text and not PR.Secret(text) and text:match("^|c%x%x(%x%x%x%x%x%x)")
    if hex then
        return { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255 }
    end
    if r == nil or PR.Secret(r) then return nil end
    return { r, g, b }
end

-- The tooltip's lines as drawn: { left, right (nil on a single line), lc, rc (colours), lfs, rfs (the font strings) }
function PR.TooltipLines()
    local out = {}
    local n = GameTooltip and GameTooltip.NumLines and GameTooltip:NumLines() or 0
    for i = 1, n do
        local L, R = _G["GameTooltipTextLeft" .. i], _G["GameTooltipTextRight" .. i]
        local lt = L and L.GetText and L:GetText()
        local rt = R and Shown(R) and R.GetText and R:GetText()
        if PR.Secret(lt) then lt = nil end
        if PR.Secret(rt) or rt == "" then rt = nil end
        local lc = L and L.GetTextColor and PR.TextColor(lt, L:GetTextColor())
        local rc = rt and R.GetTextColor and PR.TextColor(rt, R:GetTextColor()) or nil
        out[i] = { left = Plain(lt), right = rt and Plain(rt) or nil, lfs = L, rfs = rt and R or nil, lc = lc, rc = rc }
    end
    return out
end

-- Which side a rect leaves the screen by
local function Sides(r, s)
    local out = {}
    if r[1] < s[1] - 1 then out[#out + 1] = ("%d px left"):format(s[1] - r[1]) end
    if r[3] > s[3] + 1 then out[#out + 1] = ("%d px right"):format(r[3] - s[3]) end
    if r[4] > s[4] + 1 then out[#out + 1] = ("%d px above"):format(r[4] - s[4]) end
    if r[2] < s[2] - 1 then out[#out + 1] = ("%d px below"):format(s[2] - r[2]) end
    return table.concat(out, ", ")
end

-- Every region of AllSet's drawings in the tooltip (the frames PR.TooltipOverlay made, shown)
local function Drawings(out)
    if not (GameTooltip and GameTooltip.GetChildren) then return out end
    for i = 1, select("#", GameTooltip:GetChildren()) do
        local c = select(i, GameTooltip:GetChildren())
        if c and c.allsetOverlay and c.IsVisible and c:IsVisible() then
            for k = 1, select("#", c:GetRegions()) do
                local r = select(k, c:GetRegions())
                if r and r.IsVisible and r:IsVisible() then out[#out + 1] = r end
            end
        end
    end
    return out
end

-- Where a line's text is drawn: its font string's rect cut to the text's own width. The game gives a wrapped line's font
-- string the widest room it may have, and sizes the tooltip to the text, so the font string can stand wider than the
-- tooltip with every letter inside it (Holger's run on 189-alpha, 7 Dec 2026: the long description lines of spell and
-- item tooltips "stuck out" by the frame, the text didn't). The text is what a player sees, so it is what is checked.
local function TextRect(fs, r)
    local w = fs.GetStringWidth and fs:GetStringWidth()
    if not w or PR.Secret(w) or w <= 0 or w >= r[3] - r[1] then return r end
    if fs.GetJustifyH and fs:GetJustifyH() == "RIGHT" then return { r[3] - w, r[2], r[3], r[4] } end
    return { r[1], r[2], r[1] + w, r[4] }
end

-- Makes the game's tooltip as wide as its text (Holger's run on 194-alpha, 7 Dec 2026: on a spell or item tooltip the
-- game's own box came out 3 to 8 px narrower than its wrapped lines, text 774 to 921 in a box 767 to 918, the same size
-- again on every try). Measures the lines once the tooltip is shown; a line past the right edge widens the box by that
-- and the room the line keeps on the left, and the tooltip is shown again. A tooltip that already holds its text is left.
function PR.FitTooltip()
    local T = GameTooltip and PR.ScreenRect(GameTooltip)
    if not (T and GameTooltip.SetMinimumWidth) then return end
    local over, pad = 0, 0
    for _, ln in ipairs(PR.TooltipLines()) do
        local fs = ln.lfs
        local r = fs and Shown(fs) and ln.left ~= "" and PR.ScreenRect(fs)
        if r then
            r = TextRect(fs, r)
            if r[3] - T[3] > over then over, pad = r[3] - T[3], math.max(0, r[1] - T[1]) end
        end
    end
    if over <= 0 then return end
    local scale = GameTooltip.GetEffectiveScale and GameTooltip:GetEffectiveScale() or 1
    if scale <= 0 then return end
    GameTooltip:SetMinimumWidth(GameTooltip:GetWidth() + (over + pad) / scale)
    GameTooltip:Show()
end

-- How the tooltip shown now is drawn: nil when the game gives no place for it (nothing to measure), else a list of
-- faults (empty when it is drawn right). owner: the frame hovered; name: what a player calls it.
function PR.TooltipDrawFaults(owner, name)
    local Rect = PR.ScreenRect
    local T = GameTooltip and Rect(GameTooltip)
    if not T then return nil end
    local faults = {}
    local function Fault(text) faults[#faults + 1] = ("%s tooltip: %s"):format(name, text) end
    -- What a player reads must be on the screen; the tooltip's border may not be (in game, 7 Dec 2026, Holger's run at
    -- UI scale 0.64: the game keeps a tooltip clamped at the top with its box 6 px past the edge, its text inside)
    local screen = Rect(UIParent)
    local off
    local function OnScreen(r, what)
        if screen and not off and not Inside(r, screen, 1) then
            off = true
            Fault(("%s outside the screen, %s"):format(what, Sides(r, screen)))
        end
    end
    local texts = {}
    for _, ln in ipairs(PR.TooltipLines()) do
        local halves = {}
        for _, h in ipairs({ { ln.lfs, ln.left }, { ln.rfs, ln.right } }) do
            local fs, text = h[1], h[2]
            if fs and text and text:find("%S") and Shown(fs) then
                local frame = Rect(fs)
                local r = frame and TextRect(fs, frame)
                if fs.IsTruncated and fs:IsTruncated() then Fault(("cut short, \"%s\""):format(text)) end
                if r then
                    OnScreen(r, ("\"%s\""):format(text))
                    if not Inside(r, T, 1) then
                        Fault(("\"%s\" sticks out of it (text %d to %d, tooltip %d to %d, frame %d to %d)")
                              :format(text, r[1], r[3], T[1], T[3], frame[1], frame[3]))
                    end
                    halves[#halves + 1] = { r = r, text = text }
                    texts[#texts + 1] = halves[#halves]
                end
            end
        end
        if halves[2] and halves[1].r[3] > halves[2].r[1] then
            Fault(("\"%s\" runs into \"%s\""):format(halves[1].text, halves[2].text))
            halves[2].pair = halves[1]
        end
    end
    for i = 1, #texts do
        for j = i + 1, #texts do
            local a, b = texts[i], texts[j]
            if b.pair ~= a and Overlap(a.r, b.r, 1) then Fault(("\"%s\" over \"%s\""):format(a.text, b.text)) end
        end
    end
    for _, d in ipairs(Drawings({})) do
        local r = Rect(d)
        if r and r[3] - r[1] > 0 and r[4] - r[2] > 0 then
            local what = d.GetText and d:GetText() and ("its scale's \"" .. Plain(d:GetText()) .. "\"") or "its scale"
            OnScreen(r, what)
            if not Inside(r, T, 1) then Fault(what .. " sticks out of it") end
            for _, t in ipairs(texts) do
                if Overlap(r, t.r, 1) then Fault(("%s over \"%s\""):format(what, t.text)); break end
            end
        end
    end
    local o = owner and Rect(owner)
    if o and Overlap(T, o, 2) then Fault("covers what it describes") end
    return faults
end

-- ----------------------------------------------------------------------------------------------------------------------
-- Agrees: the tooltip against the window it belongs to

-- A colour as the grade it shows: the panel's bars (PR.GRADE_BAR) and texts (PR.GRADE_TEXT); nil for any other colour
-- (white, grey: no grade)
function PR.GradeOfColor(c)
    if not c then return nil end
    for _, set in ipairs({ PR.GRADE_BAR or {}, PR.GRADE_TEXT or {} }) do
        for grade, g in pairs(set) do
            if math.abs(c[1] - g[1]) < 0.03 and math.abs(c[2] - g[2]) < 0.03 and math.abs(c[3] - g[3]) < 0.03 then
                return grade
            end
        end
    end
end
local GradeOf = PR.GradeOfColor
local GRADE_WORD = { good = "green", warn = "yellow", bad = "red" }
local function Word(grade) return GRADE_WORD[grade] or "not coloured" end

local function Find(lines, text)
    for i, ln in ipairs(lines) do if ln.left == text then return i, ln end end
end
local function Num(s) local n = s and s:match("(%d+)"); return n and tonumber(n) end
-- The lines under a heading line, up to the next empty line
local function Block(lines, from)
    local out = {}
    for i = from + 1, #lines do
        if not lines[i].left:find("%S") and not lines[i].right then break end
        out[#out + 1] = lines[i]
    end
    return out
end

local agree = {}
-- The readiness phrase's tooltip (Holger, 7 Dec 2026, the case that started these checks: Buff food and Healing
-- potions red on the panel, missing from the hover): the phrase as its title, the score in the phrase's colour; under
-- it, after an empty line and the heading (PR.READINESS_TIP.heading), every row the panel draws yellow or red, by its
-- key (or the hover's longer label for it, PR.READINESS_TIP.labels), with its value as the panel shows it and in its
-- colour, and nothing else. Since Holger's pick B (7 Dec 2026) in two blocks: every red row under the reasons heading
-- (PR.READINESS_TIP.reasons), weight or not, and the orange ones under the heading; an orange row whose check counts
-- for nothing (weight 0 in PR.CHECKS: Framerate and Network) is not listed. Listed without a row: Pawn upgrades and the
-- paper doll's items ("Equipment", the slots' names, Checks.lua).
local function Weightless(key)
    for _, c in ipairs(PR.CHECKS or {}) do if c.key == key and c.weight == 0 then return true end end
    return false
end
function agree.readiness(ctx, Fault)
    local lines = ctx.lines
    local at, s = Find(lines, "Score")
    if not (s and s.right and Num(s.right)) then return Fault("no score") end
    if ctx.row and lines[1] and lines[1].left ~= ctx.row.text then
        Fault(("its title is \"%s\", the phrase \"%s\""):format(lines[1].left, ctx.row.text))
    end
    if ctx.row and GradeOf(s.rc) ~= GradeOf(ctx.row.color) then
        Fault(("the score is %s, the phrase \"%s\" %s"):format(Word(GradeOf(s.rc)), ctx.row.text, Word(GradeOf(ctx.row.color))))
    end
    local tip = PR.READINESS_TIP or {}
    local keyOf = {}            -- a hover label back to its panel row's key
    for id, label in pairs(tip.labels or {}) do
        local c = PR.Check and PR.Check(id)
        if c and c.key then keyOf[label] = c.key end
    end
    local listed = {}
    local from = at + 1
    -- the blocks after the score: an empty line, a heading, the rows (Holger's pick B, 7 Dec 2026: the reasons, red,
    -- under tip.reasons, then the orange rows under tip.heading)
    while lines[from] and not lines[from].left:find("%S") and lines[from + 1] do
        local head = lines[from + 1].left
        if lines[from + 1].right then Fault("the failing rows have no heading"); break end
        if head ~= tip.reasons and head ~= tip.heading then break end
        local block, last = Block(lines, from + 1), nil
        for _, ln in ipairs(block) do
            local g = GradeOf(ln.rc)
            if not ln.left:find("%S") and last then          -- a long value goes on over the next lines (Equipment)
                last.value = last.value .. ", " .. (ln.right or "")
                if g ~= last.grade then Fault(("\"%s\" goes on in another colour"):format(last.text)) end
            else
            if (head == tip.reasons) ~= (g == "bad") then
                Fault(("\"%s\" is %s under \"%s\""):format(ln.left, Word(g), head))
            end
            last = { grade = g, value = ln.right or "", text = ln.left }
            listed[keyOf[ln.left] or ln.left] = last
            end
        end
        from = from + 2 + #block
    end
    for _, row in ipairs(ctx.rows or {}) do
        local g = GradeOf(row.color)
        local l = listed[row.key]
        -- every red row is a reason, weight or not; an orange one only when it counts in the score
        if (g == "bad" or (g == "warn" and not Weightless(row.key))) and not l then
            Fault(("%s is %s on the panel (%s) but not in it"):format(row.key, Word(g), row.text))
        elseif l then
            l.row = true
            if l.grade ~= g then
                Fault(("%s is %s on the panel (%s), %s in it"):format(row.key, Word(g), row.text, Word(l.grade)))
            elseif l.value ~= row.text then
                Fault(("%s is \"%s\" on the panel, \"%s\" in it"):format(row.key, row.text, l.value))
            end
        end
    end
    local items = PR.Check and PR.Check("items")
    for key, l in pairs(listed) do
        if not l.row and items and key == items.key then l.row = true end    -- the paper doll's slots: no row
    end
    local pawn = PR.Check and PR.Check("pawn")
    for key, l in pairs(listed) do
        if not l.row and not (pawn and key == pawn.key) then
            Fault(("\"%s\" is in it but not a row on the panel"):format(l.text))
        end
    end
end

-- Food, drinks and potions: "Counts: N" is the bar's number with its striped tail (Plain food's buff food, counted in
-- its colour, Holger's pick A, 5 Dec 2026) and the items under it add up to it ("Name ×3"); so do the ones under
-- "Doesn't count: M"
local function Items(lines, at)
    local sum = 0
    for _, ln in ipairs(Block(lines, at)) do sum = sum + (tonumber(ln.left:match("×(%d+)")) or 0) end
    return sum
end
function agree.counts(ctx, Fault)
    local lines = ctx.lines
    for i, ln in ipairs(lines) do
        local head, n = ln.left:match("^(Counts): (%d+)$")
        if not head then head, n = ln.left:match("^(Doesn't count): (%d+)$") end
        if head then
            n = tonumber(n)
            local sum = Items(lines, i)
            if sum ~= n then Fault(("\"%s: %d\", the items under it add up to %d"):format(head, n, sum)) end
            local shown = ctx.row and Num(ctx.row.text)
            local tail = ctx.row and ctx.row.tail or 0
            if head == "Counts" and shown and shown + tail ~= n then
                Fault(("\"Counts: %d\", the row says %s%s"):format(n, ctx.row.text,
                    tail > 0 and (" and its tail " .. tail) or ""))
            end
        end
    end
end

-- Bags: each bag's "a / b free" adds up to the row's "N / M free"
function agree.bags(ctx, Fault)
    local free, total, any = 0, 0, false
    for _, ln in ipairs(ctx.lines) do
        local a, b = (ln.right or ""):match("^(%d+) / (%d+) free$")
        if a then free, total, any = free + tonumber(a), total + tonumber(b), true end
    end
    local rf, rt = (ctx.row and ctx.row.text or ""):match("(%d+) / (%d+) free")
    if any and rf and (tonumber(rf) ~= free or tonumber(rt) ~= total) then
        Fault(("the bags add up to %d / %d free, the row says %s"):format(free, total, ctx.row.text))
    end
end

-- AddOns: the row's "a / b" is the required add-ons listed (b) and the green ones among them (a)
function agree.addons(ctx, Fault)
    local have, want = (ctx.row and ctx.row.text or ""):match("^(%d+) / (%d+)$")
    if not have then return end
    local n, green = 0, 0
    for _, ln in ipairs(Block(ctx.lines, 1)) do
        n = n + 1
        if GradeOf(ln.lc) == "good" then green = green + 1 end
    end
    if n ~= tonumber(want) or green ~= tonumber(have) then
        Fault(("%d of %d required add-ons green in it, the row says %s"):format(green, n, ctx.row.text))
    end
end

-- Framerate and Network: Min, Avg, Max in that order of size; the row shows Avg, in its colour
function agree.perf(ctx, Fault)
    local v, c = {}, {}
    for _, ln in ipairs(ctx.lines) do
        if ln.left == "Min" or ln.left == "Avg" or ln.left == "Max" then v[ln.left], c[ln.left] = Num(ln.right), ln.rc end
    end
    if not (v.Min and v.Avg and v.Max) then return end
    if not (v.Min <= v.Avg and v.Avg <= v.Max) then
        Fault(("Min %d, Avg %d, Max %d"):format(v.Min, v.Avg, v.Max))
    end
    local shown = ctx.row and Num(ctx.row.text)
    if shown and shown ~= v.Avg then Fault(("Avg %d, the row says %s"):format(v.Avg, ctx.row.text)) end
    if ctx.row and GradeOf(c.Avg) ~= GradeOf(ctx.row.color) then
        Fault(("Avg is %s, the row %s"):format(Word(GradeOf(c.Avg)), Word(GradeOf(ctx.row.color))))
    end
end

-- An equipment slot: its bar beside the slot is as full as the Condition the tooltip says, in the same colour
local EDGE = { ["less than 5"] = 1, ["more than 95"] = 100 }
function agree.slot(ctx, Fault)
    local _, ln = Find(ctx.lines, "Condition")
    local words = ln and ln.right
    if not (words and ctx.fill) then return end
    local w = words:match("^about (%d+)%%$") or words:match("^(%d+)%%$")
    local pct = w and tonumber(w) or EDGE[words:match("^(.-)%%$") or ""]
    if not pct then return end
    if math.abs(ctx.fill * 100 - pct) > 1.5 then
        Fault(("its bar is %d%% full, the tooltip says Condition %s"):format(math.floor(ctx.fill * 100 + 0.5), words))
    end
    if ctx.fillColor and GradeOf(ctx.fillColor) ~= GradeOf(ln.rc) then
        Fault(("its bar is %s, Condition in the tooltip %s"):format(Word(GradeOf(ctx.fillColor)), Word(GradeOf(ln.rc))))
    end
end

-- The tooltip shown now against its window: ctx = { kind, lines (PR.TooltipLines), row (the row hovered, as drawn:
-- key, text, color), rows (every row of the window, as drawn), fill, fillColor (a slot's bar), name (what to call it,
-- else name) }. Returns how many
-- checks ran (0 for a kind without any) and adds each fault to faults, named after name.
function PR.TooltipAgreeFaults(ctx, name, faults)
    local fn = ctx and agree[ctx.kind or ""]
    if not fn then return 0 end
    ctx.lines = ctx.lines or PR.TooltipLines()
    name = ctx.name or name
    fn(ctx, function(text) faults[#faults + 1] = ("%s tooltip: %s"):format(name, text) end)
    return 1
end
