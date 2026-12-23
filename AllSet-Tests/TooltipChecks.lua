-- Layer: tools
-- The tooltip checks (Holger, 7 Dec 2026: "the selftest doesnt test hover content"): Tests.MouseSweep (MouseSweep.lua) hovers
-- every place that takes the mouse; once a tooltip shows, these check how it is drawn and whether it says what the
-- window beside it shows. One copy for `/allset-tests` in the game and for the visual tests in the fake client.
--
-- Drawn (every tooltip): its texts and drawings inside the screen, no line cut short, a line's two halves apart, no text over another text,
-- AllSet's drawings in it (the scales AllSet draws) inside it and over no text, and clear of what it describes.
-- Agrees (the details panel's rows): the tooltip against what the panel draws, the row hovered and the other rows, and
-- its own sums; never against the code that builds it. Reads what is drawn only: no cache, no rules.
local _, ns = ...
local Tests = ns.Tests
local Checks, Places, Text = AllSet.Checks, AllSet.Places, AllSet.Text

local function Plain(t) return t and Text.PlainText(t) or "" end
local function Shown(o) return o and (not o.IsShown or o:IsShown()) and (not o.GetAlpha or o:GetAlpha() > 0) end
local Overlap, Inside = Tests.RectsOverlap, Tests.RectInside

-- Which side a rect leaves the screen by
local function Sides(r, s)
    local out = {}
    if r[1] < s[1] - 1 then out[#out + 1] = ("%d px left"):format(s[1] - r[1]) end
    if r[3] > s[3] + 1 then out[#out + 1] = ("%d px right"):format(r[3] - s[3]) end
    if r[4] > s[4] + 1 then out[#out + 1] = ("%d px above"):format(r[4] - s[4]) end
    if r[2] < s[2] - 1 then out[#out + 1] = ("%d px below"):format(s[2] - r[2]) end
    return table.concat(out, ", ")
end

-- Every region of AllSet's drawings in the tooltip (the frames AllSet made for it, shown)
local function Drawings(out)
    local T = Places.ShownTip()
    if not (T and T.GetChildren) then return out end
    for i = 1, select("#", T:GetChildren()) do
        local c = select(i, T:GetChildren())
        if c and c.allsetOverlay and c.IsVisible and c:IsVisible() then
            for k = 1, select("#", c:GetRegions()) do
                local r = select(k, c:GetRegions())
                if r and r.IsVisible and r:IsVisible() then out[#out + 1] = r end
            end
        end
    end
    return out
end

-- How the tooltip shown now is drawn: nil when the game gives no place for it (nothing to measure), else a list of
-- faults (empty when it is drawn right). owner: the frame hovered; name: what a player calls it.
function Tests.TooltipDrawFaults(owner, name)
    local Rect = Places.ScreenRect
    local T = Places.ShownTip() and Rect(Places.ShownTip())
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
    for _, ln in ipairs(Places.TooltipLines()) do
        local halves = {}
        for _, h in ipairs({ { ln.lfs, ln.left }, { ln.rfs, ln.right } }) do
            local fs, text = h[1], h[2]
            if fs and text and text:find("%S") and Shown(fs) then
                local frame = Rect(fs)
                local r = frame and Places.TooltipTextRect(fs, frame)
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
            -- the badge over its number and a detail in the room its name keeps are drawn there on purpose (Hover.lua)
            for _, t in ipairs(texts) do
                if not d.allsetOver and Overlap(r, t.r, 1) then Fault(("%s over \"%s\""):format(what, t.text)); break end
            end
        end
    end
    local o = owner and Rect(owner)
    if o and Overlap(T, o, 2) then Fault("covers what it describes") end
    for _, f in ipairs(Tests.HoverShapeFaults() or {}) do Fault(f) end
    return faults
end

-- The one hover's shape (Hover.lua, 13 Dec 2026), on AllSet's own tooltip: the header first (a title, not small, not
-- gold), a gap before the content, a gold heading never last, the chart the content's first item, the scale its last,
-- the footer the last line after a gap of 8 and the only one after it; nil when AllSet's own tooltip doesn't show
function Tests.HoverShapeFaults()
    local T = Places.ShownTip()
    local F = Places.HoverFonts and Places.HoverFonts()
    if not (T and F and T.allsetHover and T:IsShown()) then return nil end
    local H = Places.HOVER
    local faults = {}
    local lines = Places.TooltipLines(T)
    local function Kind(ln)
        local font = ln.lfs and ln.lfs.GetFontObject and ln.lfs:GetFontObject()
        if font == F[H.GAP_SECTION] then return "gap" end
        if font == F[H.GAP_FOOT] then return "gap8" end
        if font == F.scale then return "scale" end
        if F.chart and font == F.chart then return "chart" end
        local c = ln.lc
        if c and math.abs(c[1] - H.GOLD[1]) < 0.02 and math.abs(c[2] - H.GOLD[2]) < 0.02 and math.abs(c[3] - H.GOLD[3]) < 0.02 then
            return "head"
        end
        return font == F.small and "small" or "text"
    end
    local kinds = {}
    for i, ln in ipairs(lines) do kinds[i] = Kind(ln) end
    local n = #kinds
    if n == 0 then return faults end
    -- a side tab's name alone is gold like the game's own (Desc:Tab)
    local tabName = n == 1 and kinds[1] == "head"
    if (kinds[1] ~= "text" and not tabName) or not (lines[1].left and lines[1].left:find("%S")) then
        faults[#faults + 1] = "its header isn't first (a title, white or in a meaning colour)"
    end
    local firstGap, seenGap
    for i = 2, n do
        local k = kinds[i]
        if k == "gap" or k == "gap8" then seenGap = true; firstGap = firstGap or i
        elseif not seenGap and (k == "head" or k == "small" or k == "scale") then
            faults[#faults + 1] = ("no gap between the header and \"%s\""):format(Plain(lines[i].left))
            seenGap = true
        end
        if k == "head" and (i == n or kinds[i + 1] == "gap" or kinds[i + 1] == "gap8") then
            faults[#faults + 1] = ("the heading \"%s\" has nothing under it"):format(Plain(lines[i].left))
        end
        if k == "chart" and not (kinds[i - 1] == "chart" or (i == 3 and kinds[2] == "gap")) then
            faults[#faults + 1] = "its chart isn't the content's first item"
        end
        if k == "scale" and not (i == n or (kinds[i + 1] == "gap8" and i + 2 == n)) then
            faults[#faults + 1] = "something follows its scale other than the footer"
        end
        if k == "gap8" and i + 1 ~= n then
            faults[#faults + 1] = "its footer isn't the last line"
        end
        if (k == "gap" or k == "gap8") and (kinds[i - 1] == "gap" or kinds[i - 1] == "gap8") then
            faults[#faults + 1] = "two gaps one after the other"
        end
    end
    if kinds[n] == "gap" or kinds[n] == "gap8" then faults[#faults + 1] = "it ends in a gap" end
    return faults
end

-- ----------------------------------------------------------------------------------------------------------------------
-- Agrees: the tooltip against the window it belongs to

-- A colour as the grade it shows: the panel's bars (Checks.GRADE_BAR) and texts (Checks.GRADE_TEXT); nil for any other colour
-- (white, grey: no grade)
function Tests.GradeOfColor(c)
    if not c then return nil end
    for _, set in ipairs({ Checks.GRADE_BAR or {}, Checks.GRADE_TEXT or {} }) do
        for grade, g in pairs(set) do
            if math.abs(c[1] - g[1]) < 0.03 and math.abs(c[2] - g[2]) < 0.03 and math.abs(c[3] - g[3]) < 0.03 then
                return grade
            end
        end
    end
end
local GradeOf = Tests.GradeOfColor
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
-- potions red on the panel, missing from the hover): the phrase as its title, it and the score in the score's colour
-- (Checks.ReadinessGradeFor, Holger's pick C, 11 Dec 2026); under
-- it, after an empty line and a heading, every row the panel draws yellow or red, by its key (or the hover's label for
-- it, Checks.READINESS_TIP.labels and .alone), with its value as the panel shows it (Required AddOns how many are
-- missing, Network its Max too when that makes the colour, Fit the slots to Replace, Fill or Equip) and in its colour,
-- and nothing else. Two blocks (Holger's pick B, 7 Dec 2026): every red row under the reasons heading
-- (Checks.READINESS_TIP.reasons), the orange ones under the heading. By category (Holger, 9 Dec 2026): a category's name
-- on a line of its own, its rows indented under it.
-- A hover value against its row's: AddOns "2 missing" for "1/3", Network "85 ms, max. 290 ms" for "85 ms", Fit's
-- slots (no value of the row's to compare)
local function SameValue(key, value, text)
    if key == "AddOns" then
        local have, n = (text or ""):match("^(%d+)/(%d+)$")
        if have then return value == (tonumber(n) - tonumber(have)) .. " missing" end
    end
    if key == "Network" then return value == text or value:match("^(.-), max%. %d+ ms$") == text end
    if key == "Fit" then return true end
    return value == text
end
function agree.readiness(ctx, Fault)
    local lines = ctx.lines
    -- the score: on the title's badge (the one hover, 13 Dec 2026), or a Score line (a party column's header overlay)
    local at, s = Find(lines, "Score")
    local phraseAt
    if not s and lines[1] and lines[1].right and Num(lines[1].right) then
        at, s = 1, lines[1]
        -- a side tab: the name is the title, the phrase the header's line under it (no gap between them)
        local under = lines[2] and lines[2].left:find("%S") and not lines[2].right
        phraseAt = under and 2 or 1
        if under then at, ctx.named = 2, true end
    end
    if not (s and s.right and Num(s.right)) then return Fault("no score") end
    if ctx.row and not ctx.named and lines[1] and lines[1].left ~= ctx.row.text then
        Fault(("its title is \"%s\", the phrase \"%s\""):format(lines[1].left, ctx.row.text))
    end
    if ctx.row and GradeOf(s.rc) ~= GradeOf(ctx.row.color) then
        Fault(("the score is %s, the phrase \"%s\" %s"):format(Word(GradeOf(s.rc)), ctx.row.text, Word(GradeOf(ctx.row.color))))
    end
    -- the phrase's colour is its score's (Holger's pick C, 11 Dec 2026: green from 80, orange from 50, red below), on
    -- the title and the Score alike, whatever the checks under it say
    local want = Checks.ReadinessGradeFor and Checks.ReadinessGradeFor(Num(s.right))
    -- the line above the Score (under the player's name on a side tab's hover); none in a party column's header
    -- overlay, whose title is the name (the header draws the phrase)
    local title = not ctx.head and (phraseAt and lines[phraseAt] or lines[at - 1])
    if want and title and GradeOf(title.lc) ~= want then
        Fault(("the phrase \"%s\" is %s at %s, its score's colour is %s"):format(title.left, Word(GradeOf(title.lc)),
            s.right, Word(want)))
    end
    -- the badge carries the score's colour (Hover.lua draws it in the right half's colour)
    if want and GradeOf(s.rc) ~= want then
        Fault(("the score %s is %s, its colour is %s"):format(s.right, Word(GradeOf(s.rc)), Word(want)))
    end
    local tip = Checks.READINESS_TIP or {}
    local keyOf, cats = {}, {}  -- a hover label back to its panel row's key; the categories' names
    for _, set in ipairs({ tip.labels or {}, tip.alone or {} }) do
        for id, label in pairs(set) do
            local c = Checks.Check and Checks.Check(id)
            if c and c.key then keyOf[label] = c.key end
        end
    end
    for _, cat in pairs(tip.cats or {}) do cats[cat] = true end
    local listed = {}
    local from = at + 1
    -- the blocks after the score: an empty line, a heading, the rows (Holger's pick B, 7 Dec 2026: the reasons, red,
    -- under tip.reasons, then the orange rows under tip.heading)
    while lines[from] and not lines[from].left:find("%S") and lines[from + 1] do
        local head = lines[from + 1].left
        -- the header's one overlay goes on with the Hearthstone after a gap: no failing rows there
        if lines[from + 1].right and not ctx.named then Fault("the failing rows have no heading"); break end
        if head ~= tip.reasons and head ~= tip.heading then break end
        local block, last = Block(lines, from + 1), nil
        for _, ln in ipairs(block) do
            local g = GradeOf(ln.rc)
            local label = ln.left:gsub("^%s+", "")
            if not ln.left:find("%S") and last then          -- a long value goes on over the next lines (Fit's slots)
                last.value = last.value .. " " .. (ln.right or "")
                if g ~= last.grade then Fault(("\"%s\" goes on in another colour"):format(last.text)) end
            elseif not ln.right and cats[label] then          -- a category's heading
                last = nil
            else
            if (head == tip.reasons) ~= (g == "bad") then
                Fault(("\"%s\" is %s under \"%s\""):format(ln.left, Word(g), head))
            end
            last = { grade = g, value = ln.right or "", text = label }
            listed[keyOf[label] or label] = last
            end
        end
        from = from + 2 + #block
    end
    for _, row in ipairs(ctx.rows or {}) do
        local g = GradeOf(row.color)
        local l = listed[row.key]
        if (g == "bad" or g == "warn") and not l then
            Fault(("%s is %s on the panel (%s) but not in it"):format(row.key, Word(g), row.text))
        elseif l then
            l.row = true
            if l.grade ~= g then
                Fault(("%s is %s on the panel (%s), %s in it"):format(row.key, Word(g), row.text, Word(l.grade)))
            elseif not SameValue(row.key, l.value, row.text) then
                Fault(("%s is \"%s\" on the panel, \"%s\" in it"):format(row.key, row.text, l.value))
            end
        end
    end
    for _, l in pairs(listed) do
        if not l.row then Fault(("\"%s\" is in it but not a row on the panel"):format(l.text)) end
    end
end

-- Food, drinks and potions: the items under "Counts" ("Name ×3") add up to the bar's number (and its tail, if it has one)
local function Items(lines, at)
    local sum = 0
    for _, ln in ipairs(Block(lines, at)) do sum = sum + (tonumber(ln.left:match("×(%d+)")) or 0) end
    return sum
end
function agree.counts(ctx, Fault)
    local lines = ctx.lines
    -- the one hover (13 Dec 2026): the count on the title's badge, the items under "Counts" add up to it (with the
    -- bar's tail, if it has one); the badge says what the row says
    local n = lines[1] and Num(lines[1].right)
    local at = Find(lines, "Counts")
    if not (n and at) then return end
    local sum = Items(lines, at)
    local shown = ctx.row and Num(ctx.row.text)
    local tail = ctx.row and ctx.row.tail or 0
    if sum ~= n + tail then
        Fault(("the badge says %d%s, the items under \"Counts\" add up to %d"):format(n,
            tail > 0 and (" and the tail " .. tail) or "", sum))
    end
    if shown and shown ~= n then Fault(("the badge says %d, the row says %s"):format(n, ctx.row.text)) end
end

-- Bags: each bag's "a / b free" adds up to the row's "N / M used" (the free ones are its total less the used ones)
function agree.bags(ctx, Fault)
    local free, total, any = 0, 0, false
    for i, ln in ipairs(ctx.lines) do
        if i == 1 then ln = {} end                -- the title's badge says the row's number
        -- the party panel's special bags (20 Dec 2026) come after, each under its gold heading: not in the row's number
        if any and (ln.left or ""):find("%S") and not (ln.right or ""):find("%S") then break end
        local a, b = (ln.right or ""):match("^(%d+)/(%d+) free$")
        if a then free, total, any = free + tonumber(a), total + tonumber(b), true end
    end
    local ru, rt = (ctx.row and ctx.row.text or ""):match("(%d+)/(%d+) used")
    if any and ru and (tonumber(rt) - tonumber(ru) ~= free or tonumber(rt) ~= total) then
        Fault(("the bags add up to %d/%d free, the row says %s"):format(free, total, ctx.row.text))
    end
end

-- AddOns: the row's "a / b" is the required add-ons listed under "Required" (b) and the green ones among them (a)
function agree.addons(ctx, Fault)
    local have, want = (ctx.row and ctx.row.text or ""):match("^(%d+)/(%d+)$")
    if not have then return end
    local n, green = 0, 0
    local at = Find(ctx.lines, "Required")
    for _, ln in ipairs(at and Block(ctx.lines, at) or {}) do
        n = n + 1
        if GradeOf(ln.rc) == "good" then green = green + 1 end
    end
    if n ~= tonumber(want) or green ~= tonumber(have) then
        Fault(("%d of %d required add-ons green in it, the row says %s"):format(green, n, ctx.row.text))
    end
end

-- Framerate and Network: Min, Avg, Max in that order of size; the row shows Avg, in the colour of the title's badge.
-- Framerate's Avg has that colour too; Network's comes from Avg and Max together, so its values have none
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
    local badge = GradeOf(ctx.lines[1].rc)
    if ctx.row and badge ~= GradeOf(ctx.row.color) then
        Fault(("the badge is %s, the row %s"):format(Word(badge), Word(GradeOf(ctx.row.color))))
    end
    if GradeOf(c.Avg) and GradeOf(c.Avg) ~= badge then
        Fault(("Avg is %s, the badge %s"):format(Word(GradeOf(c.Avg)), Word(badge)))
    end
end

-- An equipment slot: its bar beside the slot is as full as the Fit the tooltip says, in the same colour (Holger,
-- 9 Dec 2026: the slot bars show each item's Fit only)
function agree.slot(ctx, Fault)
    -- the game's item tooltip on top without the game's own Durability line (Holger, 11 Dec 2026: it shows a linked
    -- item's durability full; AllSet's block says what is left)
    if C_TooltipInfo and C_TooltipInfo.GetHyperlink and type(DURABILITY_TEMPLATE) == "string" then
        local word = DURABILITY_TEMPLATE:match("^(.-)%s*%%d")
        for _, l in ipairs(ctx.lines) do
            if word and type(l.left) == "string" and l.left:find(word .. " %d+ / %d+$") then
                Fault(("the game's own %s line shows: %s"):format(word, l.left))
            end
        end
    end
    local _, ln = Find(ctx.lines, "Fit")
    local words = ln and ln.right
    if not (words and ctx.fill) then return end
    local pct = tonumber(words:match("^(%d+)%%$") or "")
    if not pct then return end
    if math.abs(ctx.fill * 100 - pct) > 1.5 then
        Fault(("its bar is %d%% full, the tooltip says Fit %s"):format(math.floor(ctx.fill * 100 + 0.5), words))
    end
    if ctx.fillColor and GradeOf(ctx.fillColor) ~= GradeOf(ln.rc) then
        Fault(("its bar is %s, Fit in the tooltip %s"):format(Word(GradeOf(ctx.fillColor)), Word(GradeOf(ln.rc))))
    end
end

-- Durability (Holger, 9 Dec 2026): the items listed lowest first, and the first one's durability is the row's ("10%"
-- for "about 10%", "Broken" for 0%, "100%" for "more than 95%"), in the same colour
local function DurPct(words)
    if words == "Broken" then return 0 end
    if words == "less than 5%" then return 1 end
    if words == "more than 95%" then return 100 end
    return tonumber((words or ""):match("^about (%d+)%%$") or (words or ""):match("^(%d+)%%$") or "")
end
function agree.durability(ctx, Fault)
    local first, last
    for i = 2, #ctx.lines do
        local ln = ctx.lines[i]
        local pct = ln.right and DurPct(ln.right)
        if pct then
            if last and pct < last then Fault(("%s %s after a higher one: not lowest first"):format(ln.left, ln.right)) end
            last = last and math.max(last, pct) or pct
            first = first or ln
        elseif first or ln.right then
            break                    -- the list ended (before it: the gap under the title line)
        end
    end
    -- the title line's value is the row's, in the same colour (Holger, 13 Dec 2026)
    local _, title = Find(ctx.lines, "Durability")
    if title and ctx.row then
        if title.right ~= ctx.row.text then Fault(("says Durability %s, the row %s"):format(tostring(title.right), ctx.row.text)) end
        if GradeOf(title.rc) ~= GradeOf(ctx.row.color) then
            Fault(("Durability is %s in it, the row %s"):format(Word(GradeOf(title.rc)), Word(GradeOf(ctx.row.color))))
        end
    end
    if not (first and ctx.row) then return end
    local row = DurPct(ctx.row.text)
    if row and row ~= DurPct(first.right) then
        Fault(("the lowest item is %s %s, the row says %s"):format(first.left, first.right, ctx.row.text))
    end
    if GradeOf(first.rc) ~= GradeOf(ctx.row.color) then
        Fault(("the lowest item is %s, the row %s"):format(Word(GradeOf(first.rc)), Word(GradeOf(ctx.row.color))))
    end
end
-- Fit: its title line's value is the row's, in the same colour
function agree.fit(ctx, Fault)
    local _, ln = Find(ctx.lines, "Fit")
    if not (ln and ctx.row) then return end
    if ln.right ~= ctx.row.text then Fault(("says Fit %s, the row %s"):format(tostring(ln.right), ctx.row.text)) end
    if GradeOf(ln.rc) ~= GradeOf(ctx.row.color) then
        Fault(("Fit is %s in it, the row %s"):format(Word(GradeOf(ln.rc)), Word(GradeOf(ctx.row.color))))
    end
end

-- Header A's overlays (Holger, 9 Dec 2026, refine/more-player-state) against the header as drawn (ctx.head: the
-- envelope, the experience bar's fill, rested stretch and colour, the zone, the level in "Level 22 Paladin")
local function Plain0(s) return (s or ""):gsub(",", "") end
-- Experience: "Maximum level" exactly when the bar is full and golden; else To level N one more than the header's
-- level, its XP and the bar's fill agreeing within the rounding step; Rested "None" exactly when there is no stretch
function agree.experience(ctx, Fault)
    local h = ctx.head
    if not (h and h.xp) then Fault("the overlay shows with no experience bar drawn"); return end
    -- "Level  Maximum level" (the one hover, 13 Dec 2026: the words are the value, right of their key)
    local _, ex = Find(ctx.lines, "Level")
    local maxLine = ex and ex.right == "Maximum level" or nil
    local golden = h.xpColor and h.xpColor[1] > 0.8 and h.xpColor[2] > 0.6
    if (maxLine ~= nil) ~= (golden and h.xp >= 0.999 or false) then
        Fault(maxLine and "says Maximum level, the bar isn't full and golden" or "the bar is full and golden, no Maximum level")
    end
    if maxLine then return end
    for _, ln in ipairs(ctx.lines) do
        local n = ln.left:match("^To level (%d+)$")
        if n and tonumber(n) ~= (tonumber(h.level) or -1) + 1 then
            Fault(("says %s, the header's level %s"):format(ln.left, tostring(h.level)))
        end
    end
    local _, rested = Find(ctx.lines, "Rested")
    if not rested then Fault("no Rested line"); return end
    local none = rested.right == "None"
    local stretch = (h.stretch or 0) > (h.xp or 0) + 1e-6
    if none == stretch then
        Fault(none and "Rested None, the bar draws a rested stretch" or "a rested amount, the bar draws no stretch")
    end
end
-- The Location: its Zone the zone the header draws; the Hearthstone (only from the player's own AllSet) with both its
-- lines, Set to and Cooldown, the cooldown orange while it isn't ready
function agree.location(ctx, Fault)
    local h = ctx.head
    if not (h and h.zone) then Fault("the overlay shows with no zone drawn"); return end
    local _, zone = Find(ctx.lines, "Zone")
    if not zone then Fault("no Zone line"); return end
    if zone.right ~= h.zone then Fault(("Zone %s, the header says %s"):format(zone.right, h.zone)) end
    local _, set = Find(ctx.lines, "Set to")
    local _, cd = Find(ctx.lines, "Cooldown")
    if not (set or cd) then return end
    if not (set and cd) then Fault(set and "no Cooldown line" or "no Set to line"); return end
    if cd.right ~= "Ready" and cd.right ~= "Unknown" and Tests.GradeOfColor(cd.rc) ~= "warn" then
        Fault(("Cooldown %s isn't orange"):format(cd.right))
    end
end
-- Mail: only while the envelope is drawn, and with a reason for it (unread mail, or a full inbox)
function agree.mail(ctx, Fault)
    local h = ctx.head
    if not (h and h.mail) then Fault("the overlay shows with no envelope drawn"); return end
    local _, u = Find(ctx.lines, "Unread mail")
    local unread = u ~= nil and u.right == "Yes"
    local full = Find(ctx.lines, "Waiting") ~= nil
    if not (unread or full) then Fault("an envelope, the overlay says neither unread mail nor a full inbox") end
    local _, at = Find(ctx.lines, "At the last mailbox visit")
    if not at then Fault("no line for the last mailbox visit") end
    if at and full and not Num(Plain0(at.right)) then Fault("a full inbox, no count at the last visit") end
end

-- A party column's header, its one overlay (Holger's pick C, 11 Dec 2026; in sections, 13 Dec 2026) against the header
-- as drawn: its title the name the header draws; without AllSet, offline or not known yet only the state the header
-- says under it. Else the score on the title's badge and its reasons as the readiness hover (agree.readiness, the
-- phrase the header draws), the Hearthstone's Set to and Cooldown (orange while it isn't ready), "Level  Maximum
-- level" exactly when the bar is full and golden, else To level N one more than the header's level and Rested "None"
-- exactly when the bar draws no rested stretch; Unread mail and the last mailbox visit always listed, no envelope
local function Squash(s) return ((s or ""):gsub("%s", "")) end
function agree.header(ctx, Fault)
    local h, lines = ctx.head, ctx.lines
    if not h then Fault("no header to compare"); return end
    if not (lines[1] and Squash(lines[1].left) == Squash(h.name)) then
        Fault(("its title is \"%s\", the header's name \"%s\""):format(lines[1] and lines[1].left or "", h.name or ""))
    end
    if h.state then
        local said = {}
        for i = 2, #lines do if lines[i].left:find("%S") then said[#said + 1] = Plain0(lines[i].left) end end
        -- "No AllSet" is the whisper invite's click (Holger, 16 Dec 2026): its footer says what the click does
        local hint = h.invite and said[2] or nil
        local want = h.invite and 2 or 1
        if #said ~= want or said[1] ~= h.state then
            Fault(("the header says \"%s\", the overlay should say only that under the name"):format(h.state))
        elseif h.invite and not hint:find('^Click "No AllSet": your chat box opens with a whisper asking %S+ to install AllSet%.$') then
            Fault(("\"No AllSet\" is a click, its footer says \"%s\""):format(hint))
        end
        return
    end
    for _, gone in ipairs({ "Zone", "Location", "Readiness", h.phrase or "" }) do
        if gone ~= "" and Find(lines, gone) then Fault(("says \"%s\", which the header shows or leaves out"):format(gone)) end
    end
    if lines[1] and lines[1].right and Num(lines[1].right) then agree.readiness(ctx, Fault)
    elseif h.phrase then Fault("the header draws a readiness phrase, no score on the badge") end
    local _, hs = Find(lines, "Set to")
    local _, cd = Find(lines, "Cooldown")
    if not (hs and cd) then Fault("no Set to and Cooldown lines")
    elseif cd.right ~= "Ready" and cd.right ~= "Unknown" and GradeOf(cd.rc) ~= "warn" then
        Fault(("Cooldown %s isn't orange"):format(cd.right))
    end
    local _, ex = Find(lines, "Level")
    local golden = h.xpColor and h.xpColor[1] > 0.8 and h.xpColor[2] > 0.6 and (h.xp or 0) >= 0.999 or false
    if (ex ~= nil and ex.right == "Maximum level") ~= golden then
        Fault(golden and "the bar is full and golden, no Level  Maximum level" or "says Maximum level, the bar isn't full and golden")
    end
    if not ex then
        local to
        for _, ln in ipairs(lines) do
            local n = ln.left:match("^To level (%d+)$")
            if n then to = true end
            if n and h.level ~= "" and tonumber(n) ~= (tonumber(h.level) or -1) + 1 then
                Fault(("says %s, the header's level %s"):format(ln.left, tostring(h.level)))
            end
        end
        local _, rested = Find(lines, "Rested")
        if not (to and rested) then Fault("no To level and Rested lines")
        elseif h.xp and rested.right ~= "Unknown" and (rested.right == "None") == ((h.stretch or 0) > h.xp + 1e-6) then
            Fault(rested.right == "None" and "Rested None, the bar draws a rested stretch"
                  or "a rested amount, the bar draws no stretch")
        end
    end
    local _, unread = Find(lines, "Unread mail")
    local _, at = Find(lines, "At the last mailbox visit")
    if not (unread and at) then Fault("no Unread mail and last mailbox visit lines"); return end
    local full = Find(lines, "Waiting") ~= nil
    if h.mail then Fault("an envelope: the party panel's header draws none (20 Dec 2026)") end
    if full and not Num(Plain0(at.right)) then Fault("a full inbox, no count at the last visit") end
end

-- A folded quest section's count (Holger, 23 Dec 2026): its title is the section's name, the count as many as it lists,
-- every quest as its line says it, in the lines' order
function agree.section(ctx, Fault)
    local lines, said = ctx.lines, {}
    if not (lines[1] and Plain(lines[1].left) == ctx.title) then
        Fault(("its title is \"%s\", the section \"%s\""):format(lines[1] and Plain(lines[1].left) or "", ctx.title))
    end
    for i = 2, #lines do said[#said + 1] = Squash(Plain(lines[i].left)) end
    local all, at, listed = table.concat(said), 1, 0
    for _, text in ipairs(said) do if text:find("^%[") then listed = listed + 1 end end
    if Num(ctx.row.text) ~= #ctx.quests or listed ~= #ctx.quests then
        Fault(("it lists %d quests, the panel says %s"):format(listed, ctx.row.text))
    end
    for _, text in ipairs(ctx.quests) do
        local _, to = all:find(Squash(Plain(text)), at, true)
        if not to then Fault(("%s isn't in it, or not in its place"):format(Plain(text))); return end
        at = to + 1
    end
end

-- The Dungeons tab's side panel against the tile it is about (no tooltip any more, 23 Dec 2026): faults, a list of texts.
-- Its dungeon the tile's, its Suggested level range the tile's levels; its chart: Your party in the tile's own colour, and a
-- column of zones per fight (one when the hardest pull and the highest boss are the same enemy), each with the level it
-- needs, the scale ending in whole levels with room under and over every bar, the dashed line crossing each fight's own
-- colour; the bosses and the quests as many as their headings say, the quests the highest level first (the bosses go by how
-- hard they are to kill, DungeonRating.lua's `DungeonBossOrder`, which the tests check)
function Tests.DungeonSideFaults(d, tile, rating)
    local out = {}
    local function Fault(text) out[#out + 1] = text end
    if d.dungeon ~= tile.d.name then Fault(('it shows "%s", the tile "%s"'):format(d.dungeon or "", tile.d.name)) end
    if d.facts.range.value:GetText() ~= tile.range:GetText() then
        Fault(('Suggested level range says "%s", the tile "%s"'):format(d.facts.range.value:GetText() or "",
                                                                       tile.range:GetText() or ""))
    end
    local chart = d.chart
    local list = chart.list or {}
    local want = tile.d.pull == tile.d.boss and { "Your party", "Pull and boss" }
        or { "Your party", "Hardest pull", "Highest boss" }
    if #list ~= #want then Fault(("a chart of %d bars, not %d"):format(#list, #want)) end
    for i, label in ipairs(want) do
        local b = list[i]
        if b then
            if b.label ~= label then Fault(('the chart\'s bar %d says "%s", not "%s"'):format(i, b.label or "", label)) end
            if not b.level:find(i == 1 and "^lvl %d+%.%d$" or "^needs lvl %d+%.%d$") then
                Fault(('the bar "%s" has no level'):format(label))
            end
            if i > 1 then
                local v = list[1].value + 1e-6
                local zone = v >= b.value and "good" or v >= b.warn and "warn" or "bad"
                if zone ~= GradeOf(b.nameColor) then Fault(('Your party\'s line crosses "%s" in another colour'):format(label)) end
            end
            if not (chart.lo < (b.warn or b.value) and chart.hi > b.value) then
                Fault(('the bar "%s" is cut off by the scale'):format(label))
            end
        end
    end
    if list[1] and rating and GradeOf(list[1].nameColor) ~= rating.grade then
        Fault("Your party's bar isn't in the tile's colour")
    end
    if list[1] and not (chart.lo == math.floor(chart.lo) and chart.hi == math.floor(chart.hi) and chart.hi > chart.lo) then
        Fault("the chart's scale doesn't end in whole levels")
    end
    for _, kind in ipairs({ "bosses", "quests" }) do
        local n, before = 0, math.huge
        for _, line in ipairs(d[kind]) do
            if line:IsShown() then
                n = n + 1
                local level = tonumber((line.lvl:GetText() or ""):match("%d+$")) or 0       -- "52-53": its highest
                if kind == "quests" and level > before then Fault(("%s: level %d below level %d"):format(kind, level, before)) end
                before = level
            end
        end
        if tostring(n) ~= d.heads[kind].count:GetText() then
            Fault(("%d %s listed, the heading says %s"):format(n, kind, d.heads[kind].count:GetText() or "nothing"))
        end
    end
    return out
end

-- The tooltip shown now against its window: ctx = { kind, lines (Places.TooltipLines), row (the row hovered, as drawn:
-- key, text, color), rows (every row of the window, as drawn), fill, fillColor (a slot's bar), name (what to call it,
-- else name) }. Returns how many
-- checks ran (0 for a kind without any) and adds each fault to faults, named after name.
function Tests.TooltipAgreeFaults(ctx, name, faults)
    local fn = ctx and agree[ctx.kind or ""]
    if not fn then return 0 end
    ctx.lines = ctx.lines or Places.TooltipLines()
    name = ctx.name or name
    fn(ctx, function(text) faults[#faults + 1] = ("%s tooltip: %s"):format(name, text) end)
    return 1
end
