-- Layer: tools
-- The rules a screen must meet, in one place: `/allset-tests` applies them in the real game, the visual tests
-- (tests/visual.py) in the fake client (Holger, 6 Dec 2026: until then the visual tests had their own copy in Python, and
-- the two had drifted apart). Facts about a text, a bar or a place only: they read nothing from the game and change nothing.
local _, ns = ...
ns.Tests = {}           -- the self test's own names; AllSet's it reads through its interface, _G.AllSet
local Tests = ns.Tests
local Text = AllSet.Text

local Plain = Text.PlainText

-- A minus zero ("-0", "-0.0", "-0,00") not after a letter, digit or dot (a name such as "Item-0" is none)
local function MinusZero(t)
    local from = 1
    while true do
        local s, e = t:find("%-0[.,]?0*", from)
        if not s then return false end
        local before, after = t:sub(s - 1, s - 1), t:sub(e + 1, e + 1)
        if not before:find("[%w.]") and not after:find("%d") then return true end
        from = e + 1
    end
end

-- What is wrong with a text a player reads, or nil. names: the names the game gave (a quest's title: "What Comes
-- Around..."), which AllSet shows as they are; the ellipsis rule is for AllSet's own words (CLAUDE.md), so they are left
-- out of that one rule (Holger's run, 7 Dec 2026). A set { [name] = true }.
function Tests.TextFault(t, names)
    t = Plain(t)
    if MinusZero(t) then return "minus zero" end
    if t:find("%f[%a]nil%f[%A]") then return "nil" end
    if t:find("%f[%a][Nn]a[Nn]%f[%A]") or t:find("%f[%a]%-?inf%f[%A]") or t:find("#IND") or t:find("#INF") then
        return "not a number"
    end
    -- tostring of a table or function: "table: 0x55d3c2a8" (the changelog's "the group table: a line" is words)
    if t:find("%f[%a]table: [0x]*%x%x%x%x%x%x") or t:find("%f[%a]function: [0x]*%x%x%x%x%x%x") then
        return "a Lua value"
    end
    if t:find("%%[-+#0-9.]*[dsfgiqx]") then return "a format code" end
    -- the waiting words (Motion.lua: Checking..., Measuring..., Loading..., Soon... in a narrow cell), also where a text names one (the
    -- changelog); a hover's leader dots, a text of dots only, are no ellipsis either
    if t:find("^%.+$") then return nil end
    local u = t:gsub("Checking%.%.%.", ""):gsub("Measuring%.%.%.", ""):gsub("Loading%.%.%.", ""):gsub("Soon%.%.%.", "")
    if names then
        for name in pairs(names) do
            if name:find("%.%.%.") or name:find("\226\128\166") then
                local from, to = u:find(name, 1, true)
                while from do u = u:sub(1, from - 1) .. u:sub(to + 1); from, to = u:find(name, from, true) end
            end
        end
    end
    if u:find("%.%.%.") or u:find("\226\128\166") then return "an ellipsis" end
end

-- Two places on screen, { left, bottom, right, top }: do they share more than slack each way, is a inside b give or take it
function Tests.RectsOverlap(a, b, slack)
    return math.min(a[3], b[3]) - math.max(a[1], b[1]) > slack and math.min(a[4], b[4]) - math.max(a[2], b[2]) > slack
end
function Tests.RectInside(a, b, slack)
    return a[1] >= b[1] - slack and a[2] >= b[2] - slack and a[3] <= b[3] + slack and a[4] <= b[4] + slack
end

-- How wide text is on one line in a font string's font, in its units: a hidden text of the self test's own measures it
local measure
function Tests.TextWidth(fs, text)
    if not measure then
        measure = UIParent:CreateFontString(nil, "BACKGROUND")
        measure:Hide()
    end
    local file, size, flags = fs:GetFont()
    if file then measure:SetFont(file, size, flags) end
    measure:SetText(text)
    return measure.GetUnboundedStringWidth and measure:GetUnboundedStringWidth() or measure:GetStringWidth() or 0
end

-- Whether a text (or a bar) sits in the middle of the row it is on, or nil: its bottom and top and the row's, in screen
-- pixels (Places.ScreenRect); more than 1 px off is a fault, says which way
-- (Holger, 9 Dec 2026: "System" sat too high on its stripe in the party panel).
function Tests.CenterFault(bottom, top, bandBottom, bandTop)
    if not (bottom and top and bandBottom and bandTop) then return nil end
    local off = (bottom + top) / 2 - (bandBottom + bandTop) / 2
    if off > 1.01 then return ("%.1f px too high"):format(off) end
    if off < -1.01 then return ("%.1f px too low"):format(-off) end
end

-- How full a bar must be for the text on it, as a share from 0 to 1: "8/54 free" (filled by what is used), "2/7"
-- (filled by the first number; the Quest log's "12/35": the quests ready to turn in and the bar's tail, the rest of the
-- log, together), "3 left" (by what is left, up to the bar's maximum), "76%", "Broken" (Durability at 0: empty), "less
-- than 5%" (Durability's lowest step: "less", any fill under 5%). A full bar behind a plain
-- count or "None" (the AddOns Others row: a label on a full bar, Holger, 4 Dec 2026) is "label". Anything else is nil:
-- a bar the rules can't read, which `/allset-tests` and the visual tests count as a fault, so a new kind of bar comes
-- with its rule here (6 Dec 2026: five of the details panel's eleven bars matched no rule and passed unread).
function Tests.BarShare(text, hi, value)
    local t = Plain(text)
    local free, total = t:match("^(%d+)/(%d+) free$")
    if free then return total + 0 > 0 and (total - free) / total or 0 end
    local have, of = t:match("^(%d+)/(%d+)$")
    if have then return of + 0 > 0 and math.min(have + 0, of + 0) / of or 0 end
    if t == "Broken" then return 0 end
    if t == "less than 5%" then return "less" end
    local pct = t:match("^(%d+)%%$") or t:match("^(%d+)%% left$")
    if pct then return pct / 100 end
    local left = t:match("^(%d+) left$")
    if left then return hi > 0 and math.min(left + 0, hi) / hi or 0 end
    if (t:match("^%d+$") or t == "None") and value and hi and value >= hi then return "label" end
    -- the bars of 15 Dec 2026 (calm-party-rows): Framerate and Network ("41 fps", "85 ms", full at the bar's maximum),
    -- Unspent talent points ("2 unspent", "2": of the points the level gives) and Spells to learn ("12, 2 new", "2": the
    -- spells left, full at 10); words on an empty bar: nothing to count yet ("None", "Measuring...", "No trainer visit
    -- seen", "None before level 10", the party panel's "Not yet", "Soon...", "Seeds from level 20")
    -- a Rogue's Weapon poison (22 Dec 2026): full with every weapon poisoned, half with one of two; "None" is empty
    if t == "Both weapons" or t == "Main hand" or t == "Off hand" then return 1 end
    if t == "Main hand only" or t == "Off hand only" then return 0.5 end
    local n = t:match("^(%d+) fps$") or t:match("^(%d+) ms$") or t:match("^(%d+) unspent$") or t:match("^(%d+)$")
        or t:match("^(%d+), %d+ new$") or t:match("^(%d+), new spells$")
    if n then return hi > 0 and math.min(n + 0, hi) / hi or 0 end
    if value == 0 and (not t:find("%d") or t:find("level %d+$")) then return 0 end
    -- the party panel's short words for Spells to learn ("5 new" for "12, 5 new", "7, new"): the count is the hover's
    if t:match("^%d+ new$") or t:match("^%d+, new$") then return "label" end
end

-- What is wrong with an empty bar's track ({ r, g, b }, drawn while the fill is 0), or nil: too dark to tell from the
-- black behind it (brightest channel below EMPTY_TRACK_MIN; the gun metal's dark shade, 0.23, was: Holger's screenshot,
-- 9 Dec 2026; the dark red shade, 0.27, and the grey of an ungraded "0 left", 0.35, stand out)
Tests.EMPTY_TRACK_MIN = 0.25
function Tests.EmptyTrackFault(c)
    local top = math.max(c[1], c[2], c[3])
    if top < Tests.EMPTY_TRACK_MIN then
        return ("an empty track too dark to see (%.2f %.2f %.2f)"):format(c[1], c[2], c[3])
    end
end

-- What is wrong with a bar's shape, or nil (Holger, 10 Dec 2026: "all horizontal bar charts need to use the same
-- component and same design, whether they show a value, or 0 left, or broken"; an empty bar's layer sat 1 unit inside
-- the rim until then, 12 high in a black frame beside 14-high fills). bar: the bar's screen rect { left, bottom, right,
-- top }; height: the height every bar has (AllSet's BAR_H, times the scale); parts: { { name, rect, whole } } the
-- parts shown: a whole part (the track) covers the bar edge to edge, the others (fill, tail) its full height.
Tests.BAR_SLACK = 0.5
function Tests.BarShapeFault(text, bar, height, parts)
    if not bar then return nil end
    local function Off(a, b) return math.abs(a - b) > Tests.BAR_SLACK end
    if height and Off(bar[4] - bar[2], height) then
        return ("\"%s\": a bar %.1f high, every bar %.1f"):format(Plain(text or ""), bar[4] - bar[2], height)
    end
    for _, p in ipairs(parts) do
        local r = p.rect
        if r and (Off(r[2], bar[2]) or Off(r[4], bar[4]) or (p.whole and (Off(r[1], bar[1]) or Off(r[3], bar[3])))) then
            return ("\"%s\": its %s %.1f x %.1f, %.1f in from the bar's left, %.1f down from its top; the bar %.1f x %.1f")
                :format(Plain(text or ""), p.name, r[3] - r[1], r[4] - r[2], r[1] - bar[1], bar[4] - r[4],
                        bar[3] - bar[1], bar[4] - bar[2])
        end
    end
end

-- What is wrong with a light behind a line of text (the party panel's pointed quest), or nil: the text not in its
-- middle, more than 1 more room above it than below or the other way (Holger, 10 Dec 2026: the names sat high, 1
-- above and 3 below). light, text: screen rects { left, bottom, right, top }.
-- Vertical alignment (Holger, 10 Dec 2026: "make sure that vertical alignment for all elements is good this time"):
-- what is wrong with two things that should share their middle, a and b (screen rects { left, bottom, right, top }),
-- or nil; within 1 unit of the frame's scale (scale: screen pixels per unit, 1 when not given)
function Tests.AlignFault(a, b, scale)
    if not (a and b) then return nil end
    local off = ((a[2] + a[4]) - (b[2] + b[4])) / 2 / (scale or 1)
    if math.abs(off) > 1.01 then return ("%.1f %s"):format(math.abs(off), off > 0 and "above" or "below") end
end

function Tests.LightFault(light, text)
    if not (light and text) then return nil end
    local above, below = light[4] - text[4], text[2] - light[2]
    if math.abs(above - below) > 1 + Tests.BAR_SLACK then
        return ("a name %.1f below its light's top, %.1f above its foot"):format(above, below)
    end
end

-- What is wrong with a bar, or nil: its fill against its text (lo, hi and value from the StatusBar)
function Tests.BarFault(text, lo, hi, value, tail)
    if not (text and lo and hi and value) or hi <= lo then return nil end
    local want = Tests.BarShare(text, hi, value)
    if want == "label" then return nil end
    if want == nil then return ("\"%s\": a bar the self test can't read"):format(Plain(text)) end
    local share = (value + (tail or 0) - lo) / (hi - lo)       -- a tail is part of the fill (the Quest log)
    if want == "less" then
        if share >= 0.05 then return ("\"%s\" on a bar %d%% full"):format(Plain(text), math.floor(share * 100 + 0.5)) end
        return nil
    end
    if math.abs(share - want) > 0.015 then
        return ("\"%s\" on a bar %d%% full"):format(Plain(text), math.floor(share * 100 + 0.5))
    end
end
