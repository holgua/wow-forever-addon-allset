-- Layer: presentation
-- AllSet: the dungeon's details, the side panel of the Dungeons tab (Holger, 23 Dec 2026, dungeon-side-panel/ in the
-- project files; the mock-up https://claude.ai/artifact/6ytF5DnXPTUm9eb3QzJStq, layout A, always open): right of the list
-- of dungeons (DungeonPanel.lua), the one selected there. It took the place of the tiles' hover. From the top:
--   its painting with its name; below it, scrolling on its own (no folding):
--   Suggested level range, Zone;
--   the chart: on one scale, in levels of a standard party, Your party's bar and a column of zones for the hardest pull
--   and the highest boss ("Pull and boss", one column, when both are the same enemy): red up to the level that scores
--   orange, orange up to the one that scores green, green above; the dashed line, your party's level, crosses the colour
--   each fight is for it; under each its name and the level it needs;
--   Readiness: each player's own phrase (alone one row, "Readiness");
--   Bosses, the highest level first: level, name (the chart's fights in their colour, with "hardest pull" and "highest
--   boss"), rare or optional, how many adds and how many join later. A click opens one in place: its drops, with the
--   chance and the game's own hover. One is open at a time;
--   Quests, the highest level first, your faction's: level, title, experience. A click opens the quest panel
--   (QuestPanel.lua), the same one the party panel opens.
-- What it says is PR.DungeonDetailsModel's, from the cache, the rules (DungeonRating.lua judges) and the static data
-- (DungeonData.lua); this only draws. It moves (Motion.lua): a party change glides the chart and flips the phrases, a boss
-- that opens or closes glides what is below; another dungeon is drawn in place and fades in.
local _, ns = ...
local PR = ns.PR
local Motion = PR.Motion

local f = PR.dungeonPanel
local X, FOOT = f.sideX, 4                -- the window's left edge to the panel; the panel to the window's foot
local TOP, RIGHT = 26, 6                  -- under the title bar; the window's right edge
local BANNER_H = 112
local IN = 4                              -- a line's light reaches this far out on both sides
local LEFT = 10                           -- the panel's left edge to the texts
local W = f:GetWidth() - X - RIGHT        -- the panel's width
local CW = W - LEFT - 29                  -- the texts' width: the scroll bar's lane right of them
local ROW_H, LINE_H = 16, 18
local HEAD_H, HEAD_GAP, HEAD_FOOT = 24, 8, 4
local LEVEL_X, NAME_X, COL_GAP = 14, 54, 6
local DROP_ICON, DROP_GAP, MORE_FOOT = 14, 3, 5
local DROP_W = CW - NAME_X - DROP_ICON - COL_GAP - 38     -- a drop's name: its icon left of it, its chance right
local WHITE, GOLD, GREY = { 1, 1, 1 }, { 1, 0.82, 0 }, { 0.66, 0.66, 0.66 }
local MUTED = PR.HOVER.MUTED
local GREY_CODE = "|cffa8a8a8"
local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
-- An item's quality colour, blue and purple lighter: small on the dark panel the game's own are hard to read (the design
-- review of 23 Dec 2026)
local LIGHTER = { [3] = { 0.23, 0.61, 1 }, [4] = { 0.75, 0.48, 0.96 } }
local SMALL, HEAD = "GameFontHighlightSmall", "GameFontHighlight"

-- The chart (until 23 Dec 2026 on the tile's hover, Hover.lua; Holger's rules of 20 and 22 Dec 2026,
-- dungeon-chart-scale/decisions.md in the project files): the bars 56 high at most and 44 wide; the shortest a stub of 3.
-- The scale ends in whole levels, at least a quarter level (ROOM) from every value, so no bar is cut off at its foot, both
-- ends written left of the bars. Under each bar its label, its name and its level, centred, in lines of 10 (font 9)
local C = { H = 56, BAR = 44, MIN = 3, GAP = 4, TEXT = 10, FONT = 9, AXIS = 16, AXIS_LINE = 12, DASH = 3, ROOM = 0.25,
            ABOVE = 24, BELOW = 4 }
PR.DUNGEON_CHART = C

local bannerFont = CreateFont("AllSetDungeonBanner")
bannerFont:SetFont("Fonts\\MORPHEUS.TTF", 19, "")
local bannerPart = CreateFont("AllSetDungeonBannerPart")
bannerPart:SetFont("Fonts\\MORPHEUS.TTF", 14, "")
local chartFont = CreateFont("AllSetDungeonChart")
chartFont:SetFont("Fonts\\FRIZQT__.TTF", C.FONT, "")
for _, font in ipairs({ bannerFont, bannerPart, chartFont }) do
    if font.SetShadowOffset then font:SetShadowOffset(1, -1); font:SetShadowColor(0, 0, 0, 1) end
end

---------------------------------------------------------------------------
-- What it says (PR.DungeonDetailsModel)
---------------------------------------------------------------------------
local function Cap(text) return (text:gsub("^%l", string.upper)) end
local function NameOf(guid) return PR.Get(guid, "game.displayName") or PR.Get(guid, "game.name") or "Unknown" end
local function FirstName(guid)
    local n = NameOf(guid)
    return type(n) == "string" and not PR.Secret(n) and n:match("^[^%s%-]+") or n
end
local function ClassColour(guid)
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[PR.Get(guid, "game.classFile") or ""]
    return c and { c.r, c.g, c.b } or WHITE
end
-- A player's own readiness, and its colour: the phrase in its score's colour
local function OwnPhrase(guid)
    local state = PR.State(guid)
    if state == "missing" then return "No AllSet", MUTED end
    local n = PR.Readiness(guid)
    if not n then
        if state == "checking" then return PR.ROW_STATUS.pending, MUTED end
        return "Unknown", MUTED
    end
    return PR.ReadinessPhraseFor(n).text, PR.GRADE_TEXT[PR.ReadinessGradeFor(n)]
end
-- A boss's adds in words: "no adds", "1 add", "2 or more adds", "2 adds, 2 later", "1 add later", "adds unknown"
function PR.DungeonAddsText(b)
    local later = b.later and (b.later .. " later")
    if not b.adds then return later and ("adds unknown, " .. later) or "adds unknown" end
    if b.adds == 0 and b.later then return ("%d %s later"):format(b.later, b.later == 1 and "add" or "adds") end
    local now = b.adds == 0 and "no adds" or b.more and (b.adds .. " or more adds")
        or b.adds == 1 and "1 add" or (b.adds .. " adds")
    return later and (now .. ", " .. later) or now
end
-- A drop chance: whole percents, a decimal under 1%; nil when it isn't known
local function Chance(c)
    if not c then return nil end
    return (c < 1 and ("%.1f"):format(c) or tostring(math.floor(c + 0.5))) .. "%"
end

-- d: the dungeon; players: the players rated (guids), in the panel's order. Returns { name, levels, zone, bars (the
-- chart's, each { label, name, level, value, warn, color, nameColor }), at (the dashed line's level), players = { { name,
-- nameColor, text, color } }, bosses = { { level, name, color, tags, adds, drops = { { id, chance } } } }, quests = { { id,
-- level, xp } }, none (the words when there is no quest) }
function PR.DungeonDetailsModel(d, players, members)
    local ch = PR.DungeonChart(d, players, members)
    local m = { name = d.name, levels = d.start == d.last and tostring(d.start) or (d.start .. "-" .. d.last), zone = d.zone,
                bars = {}, players = {}, bosses = {}, quests = {} }
    local fights = {}                        -- by the enemy's name: { label, name, its levels and grade }
    if d.pull == d.boss then fights[1] = { "Pull and boss", d.pull, ch and ch.one }
    else fights[1], fights[2] = { "Hardest pull", d.pull, ch and ch.pull }, { "Highest boss", d.boss, ch and ch.boss } end
    if ch then
        m.at = ch.party
        m.bars[1] = { label = "Your party", level = ("lvl %.1f"):format(ch.party), value = ch.party,
                      color = PR.GRADE_BAR[ch.partyGrade], nameColor = PR.GRADE_TEXT[ch.partyGrade] }
        for i, x in ipairs(fights) do
            m.bars[i + 1] = { label = x[1], name = Cap(x[2]), level = ("needs lvl %.1f"):format(x[3].green), value = x[3].green,
                              warn = x[3].warn, nameColor = PR.GRADE_TEXT[x[3].grade] }
        end
    end
    for i, guid in ipairs(players) do
        local text, c = OwnPhrase(guid)
        m.players[i] = { name = FirstName(guid), nameColor = ClassColour(guid), text = text, color = c }
    end
    local details = PR.DungeonDetails(d.name) or { bosses = {}, quests = {} }
    for i, b in ipairs(details.bosses) do
        local tags, c = {}, WHITE
        if b.kind then tags[1] = b.kind end
        for _, x in ipairs(fights) do
            if x[2] == b.name then
                tags[#tags + 1] = x[1]:lower()
                c = x[3] and PR.GRADE_TEXT[x[3].grade] or c
            end
        end
        m.bosses[i] = { level = b.level and tostring(b.level) or "?", name = b.name, color = c, tags = table.concat(tags, ", "),
                        adds = PR.DungeonAddsText(b), drops = b.drops }
    end
    local faction = PR.myGUID and PR.Get(PR.myGUID, "game.faction")
    if faction ~= "Alliance" and faction ~= "Horde" then faction = nil end
    for _, q in ipairs(details.quests) do
        if not (faction and q.faction) or q.faction == faction then m.quests[#m.quests + 1] = q end
    end
    m.none = ("No %squest sends you here"):format(faction and (faction .. " ") or "")
    return m
end

---------------------------------------------------------------------------
-- The panel
---------------------------------------------------------------------------
local s = CreateFrame("Frame", nil, f, f.window and "InsetFrameTemplate" or nil)
f.side = s
s:SetPoint("TOPLEFT", f, "TOPLEFT", X, -TOP)
s:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -RIGHT, FOOT)
s:SetFrameLevel((f.Inset and f.Inset:GetFrameLevel() or f:GetFrameLevel()) + 1)
if not f.window then
    s.ground = s:CreateTexture(nil, "BACKGROUND")
    s.ground:SetAllPoints()
    s.ground:SetColorTexture(0, 0, 0, 0.35)
end
s.body = CreateFrame("Frame", nil, s)     -- what fades in when another dungeon is shown
s.body:SetAllPoints()

-- The painting and the name over its foot, a split part smaller beside it (under it where the two don't fit)
s.banner = CreateFrame("Frame", nil, s.body)
s.banner:SetPoint("TOPLEFT", s, "TOPLEFT", 3, -3)
s.banner:SetSize(W - 6, BANNER_H)
f.Painting(s.banner)
s.banner.shade = s.banner:CreateTexture(nil, "BORDER")
s.banner.shade:SetPoint("BOTTOMLEFT")
s.banner.shade:SetPoint("BOTTOMRIGHT")
s.banner.shade:SetHeight(BANNER_H * 0.65)
s.banner.shade:SetTexture("Interface\\Buttons\\WHITE8x8")
if CreateColor then s.banner.shade:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0.72), CreateColor(0, 0, 0, 0)) end
s.banner.line = s.banner:CreateTexture(nil, "ARTWORK")
s.banner.line:SetColorTexture(0.62, 0.52, 0.30, 1)
s.banner.line:SetPoint("TOPLEFT", s.banner, "BOTTOMLEFT")
s.banner.line:SetPoint("TOPRIGHT", s.banner, "BOTTOMRIGHT")
s.banner.line:SetHeight(1)
s.banner.name = s.banner:CreateFontString(nil, "OVERLAY", "AllSetDungeonBanner")
s.banner.part = s.banner:CreateFontString(nil, "OVERLAY", "AllSetDungeonBannerPart")

s.scroll = CreateFrame("ScrollFrame", "AllSetDungeonDetailsScroll", s.body, f.window and "UIPanelScrollFrameTemplate" or nil)
s.scroll:SetPoint("TOPLEFT", s, "TOPLEFT", LEFT - IN, -(BANNER_H + 4))
s.scroll:SetSize(CW + 2 * IN, 100)
-- As high as the window leaves it (h: the window's height, set by DungeonPanel.lua before it draws)
function s.SetRoom(h) s.scroll:SetHeight(h - TOP - FOOT - BANNER_H - 7) end
s.content = CreateFrame("Frame", nil, s.scroll)
s.content:SetSize(CW + 2 * IN, 100)
s.scroll:SetScrollChild(s.content)
s.scroll.scrollBarHideable = true
if s.scroll.ScrollBar then s.scroll.ScrollBar:Hide() end
PR.MouseScrollBar(s.scroll)
f.Fade(s, s.scroll, s.content)

---------------------------------------------------------------------------
-- The blocks, one under the other, each as high as it is drawn now: a block that grows or shrinks takes what is below
-- along with its own edge
---------------------------------------------------------------------------
local stack, n, drawing = {}, 0, false
local function ApplyPlaces()
    local y = 0
    for i = 1, n do
        local r = stack[i]
        r:SetPoint("TOPLEFT", s.content, "TOPLEFT", 0, -y)
        y = y + (r.drawnH or 0)
    end
    s.content:SetHeight(math.max(1, y + 10))
end
local function ApplyBlockH(r, h)
    r.drawnH = h
    r:SetHeight(math.max(0.01, h))
    r:SetShown(h > 0.5)
    if not drawing then ApplyPlaces() end
end
local function ApplyShare(r, a) r:SetAlpha(a) end
local function ApplyMore(r, a) r:SetAlpha(a); r:SetShown(a > 0.01) end
local function Block()
    local r = CreateFrame("Frame", nil, s.content)
    r:SetWidth(CW + 2 * IN)
    r:SetClipsChildren(true)
    return r
end
-- A block at the next place, h high
local function SetBlock(r, key, h)
    n = n + 1
    stack[n] = r
    Motion.To(s, key, "h", h, "layout", ApplyBlockH, r)
    r:SetShown((r.drawnH or 0) > 0.5)        -- one hidden with the dungeon before it, back as high as it was
end
local function Say(fs, key, text, c) Motion.Text(s, key, fs, text, "text", c[1], c[2], c[3]) end
-- A text's width and height as it will be drawn, measured on hidden font strings: its own may still show the one before
-- while it flips
local measures = {}
local function Measure(font, text, width)
    local t = measures[font]
    if not t then
        t = s:CreateFontString(nil, "OVERLAY", font)
        t:Hide()
        t:SetWordWrap(true)
        if t.SetNonSpaceWrap then t:SetNonSpaceWrap(false) end
        measures[font] = t
    end
    t:SetWidth(width or 0)
    t:SetText(text)
    return t:GetStringWidth() or 0, t:GetStringHeight() or 0
end

-- A row: its key, its value on the right, dots between
local dotW
local function NewRow(parent)
    local r = CreateFrame("Frame", nil, parent)
    r:SetSize(CW, ROW_H)
    r.key = r:CreateFontString(nil, "OVERLAY", SMALL)
    r.key:SetPoint("LEFT", r, "LEFT", 0, 0)
    r.key:SetJustifyH("LEFT")
    r.value = r:CreateFontString(nil, "OVERLAY", SMALL)
    r.value:SetPoint("RIGHT", r, "RIGHT", 0, 0)
    r.value:SetJustifyH("RIGHT")
    r.dots = r:CreateFontString(nil, "ARTWORK", SMALL)
    r.dots:SetPoint("RIGHT", r.value, "LEFT", -6, 0)
    r.dots:SetWordWrap(false)
    r.dots:SetJustifyH("RIGHT")
    r.dots:SetTextColor(1, 1, 1, PR.HOVER.DOTS_ALPHA)
    if not dotW then
        r.dots:SetText("..........")
        dotW = (r.dots:GetStringWidth() or 0) / 10
        if dotW <= 0 then dotW = 3 end
    end
    return r
end
local function DrawRow(r, key, name, value, nameColor, color)
    Say(r.key, key .. ":key", name, nameColor)
    Say(r.value, key .. ":value", value, color)
    local room = CW - Measure(SMALL, name) - Measure(SMALL, value) - 12
    r.dots:SetText(("."):rep(math.max(0, math.floor(room / dotW))))      -- snap: the dots fill what the two texts leave
end

local facts = Block()
facts.range, facts.zone = NewRow(facts), NewRow(facts)
facts.range:SetPoint("TOPLEFT", facts, "TOPLEFT", IN, -6)
facts.zone:SetPoint("TOPLEFT", facts.range, "BOTTOMLEFT", 0, 0)

local party = Block()
party.rows = {}
local function PartyRow(i)
    local r = party.rows[i]
    if not r then
        r = NewRow(party)
        r:SetPoint("TOPLEFT", party, "TOPLEFT", IN, -(i - 1) * ROW_H)
        party.rows[i] = r
    end
    return r
end

-- A section's heading, its count on the right, the gold line under it
local function NewHead(words)
    local r = Block()
    r.text = r:CreateFontString(nil, "OVERLAY", HEAD)
    r.text:SetPoint("LEFT", r, "TOPLEFT", IN, -(HEAD_GAP + HEAD_H / 2))
    r.text:SetText(words)
    r.count = r:CreateFontString(nil, "OVERLAY", SMALL)
    r.count:SetPoint("RIGHT", r, "TOPRIGHT", -IN, -(HEAD_GAP + HEAD_H / 2))
    r.rule = f.Rule(r, CW)
    r.rule:ClearAllPoints()
    r.rule:SetPoint("TOPLEFT", r, "TOPLEFT", IN, -(HEAD_GAP + HEAD_H - 1))
    r.rule:SetPoint("TOPRIGHT", r, "TOPRIGHT", -IN, -(HEAD_GAP + HEAD_H - 1))
    return r
end
local heads = { party = NewHead("Readiness"), bosses = NewHead("Bosses"), quests = NewHead("Quests") }
local FULL_HEAD = HEAD_GAP + HEAD_H + HEAD_FOOT

---------------------------------------------------------------------------
-- The chart
---------------------------------------------------------------------------
local chart = Block()
chart.bars, chart.dashes = {}, {}
chart.area = CreateFrame("Frame", nil, chart)
chart.area:SetPoint("TOPLEFT", chart, "TOPLEFT", IN, -C.ABOVE)
chart.area:SetSize(CW, C.H)
local function ChartText(c)
    local t = chart.area:CreateFontString(nil, "OVERLAY", "AllSetDungeonChart")
    if c then t:SetTextColor(c[1], c[2], c[3]) end
    return t
end
chart.high, chart.low = ChartText(GREY), ChartText(GREY)
chart.high:SetPoint("LEFT", chart.area, "TOPLEFT", 0, 0)
chart.low:SetPoint("LEFT", chart.area, "BOTTOMLEFT", 0, 0)
chart.axis = chart.area:CreateTexture(nil, "ARTWORK")
chart.axis:SetColorTexture(0.54, 0.54, 0.54, 1)
chart.axis:SetPoint("TOPLEFT", chart.area, "BOTTOMLEFT", C.AXIS_LINE, 0)
chart.axis:SetPoint("TOPRIGHT", chart.area, "BOTTOMRIGHT", 0, 0)
chart.axis:SetHeight(1)
chart.line = CreateFrame("Frame", nil, chart.area)
chart.line:SetSize(CW - C.AXIS_LINE, 1)
for k = 1, math.floor((CW - C.AXIS_LINE) / (2 * C.DASH)) do
    local dash = chart.line:CreateTexture(nil, "OVERLAY")
    dash:SetColorTexture(1, 1, 1, 0.75)
    dash:SetSize(C.DASH, 1)
    dash:SetPoint("LEFT", chart.line, "LEFT", (k - 1) * 2 * C.DASH, 0)
end
-- The scale's two ends, whole levels, each at least C.ROOM from every value (the bars', their zones', the line's)
function PR.DungeonChartScale(bars, line)
    local lo, hi = line, line
    for _, b in ipairs(bars) do
        local low = b.warn or b.value
        lo = (not lo or low < lo) and low or lo
        hi = (not hi or b.value > hi) and b.value or hi
    end
    return math.floor((lo or 0) - C.ROOM), math.ceil((hi or 1) + C.ROOM)
end
-- A value's height on the chart (at least the stub, at most the chart's)
function PR.DungeonChartY(v, lo, hi)
    return math.min(C.H, math.max(C.MIN, C.H * (v - lo) / math.max(0.01, hi - lo)))
end
local function ApplyBarH(r, h) r:SetHeight(math.max(0.01, h)) end
local function ApplyLineY(r, y) r:SetPoint("BOTTOMLEFT", chart.area, "BOTTOMLEFT", C.AXIS_LINE, y) end
local function ApplyRed(r, v) r.cr = v; r:SetColorTexture(v, r.cg or 0, r.cb or 0) end
local function ApplyGreen(r, v) r.cg = v; r:SetColorTexture(r.cr or 0, v, r.cb or 0) end
local function ApplyBlue(r, v) r.cb = v; r:SetColorTexture(r.cr or 0, r.cg or 0, v) end
local PARTS = { { "red", ApplyRed }, { "green", ApplyGreen }, { "blue", ApplyBlue } }
-- A bar: the bar itself (a fight's green), over it a fight's orange up to its value and red up to its warn; its texts
local function ChartBar(i)
    local b = chart.bars[i]
    if b then return b end
    b = { zones = {}, texts = {} }
    b.bar = chart.area:CreateTexture(nil, "ARTWORK")
    b.bar:SetWidth(C.BAR)
    for k, grade in ipairs({ "warn", "bad" }) do
        local z = chart.area:CreateTexture(nil, "ARTWORK", nil, k)
        local c = PR.GRADE_BAR[grade]
        z:SetWidth(C.BAR)
        z:SetColorTexture(c[1], c[2], c[3], 1)
        z:SetPoint("BOTTOM", b.bar, "BOTTOM", 0, 0)
        b.zones[k] = z
    end
    for k = 1, 3 do
        local t = ChartText()
        t:SetJustifyH("CENTER")
        t:SetJustifyV("TOP")
        t:SetWordWrap(true)
        if t.SetNonSpaceWrap then t:SetNonSpaceWrap(false) end
        b.texts[k] = t
    end
    chart.bars[i] = b
    return b
end
-- Draws it; gives its height
local function DrawChart(bars, at)
    local lo, hi = PR.DungeonChartScale(bars, at)
    chart.list, chart.lo, chart.hi, chart.at = bars, lo, hi, at
    Say(chart.high, "chart:high", tostring(hi), GREY)
    Say(chart.low, "chart:low", tostring(lo), GREY)
    local col, most = (CW - C.AXIS) / math.max(1, #bars), 0
    for i, x in ipairs(bars) do
        local b, key = ChartBar(i), "chart:" .. i
        local cx = C.AXIS + (i - 0.5) * col
        b.bar:SetPoint("BOTTOM", chart.area, "BOTTOMLEFT", cx, 0)     -- snap: the columns, by how many there are
        b.bar:Show()
        Motion.To(s, key, "height", x.warn and C.H or PR.DungeonChartY(x.value, lo, hi), "bar", ApplyBarH, b.bar)
        local c = x.warn and PR.GRADE_BAR.good or x.color
        for k, part in ipairs(PARTS) do Motion.To(s, key, part[1], c[k], "color", part[2], b.bar) end
        for k, z in ipairs(b.zones) do                 -- red's edge at warn, orange's at the value
            z:SetShown(x.warn ~= nil)
            if x.warn then
                Motion.To(s, key, "zone" .. k, C.H * ((k == 1 and x.value or x.warn) - lo) / (hi - lo), "bar", ApplyBarH, z)
            end
        end
        local y, above = C.GAP, nil
        for k, text in ipairs({ x.label, x.name or "", x.level }) do
            local t = b.texts[k]
            t:SetWidth(col - 4)                                      -- snap: the column's
            t:ClearAllPoints()
            if above then t:SetPoint("TOP", above, "BOTTOM", 0, 0)   -- snap: under the text above it
            else t:SetPoint("TOP", chart.area, "BOTTOMLEFT", cx, -C.GAP) end     -- snap: under its bar
            Say(t, key .. ":text" .. k, text, k == 1 and GREY or x.nameColor)
            t:SetShown(text ~= "")
            if text ~= "" then
                local _, h = Measure("AllSetDungeonChart", text, col - 4)
                y, above = y + math.max(C.TEXT, math.ceil(h)), t
            end
        end
        most = math.max(most, y)
    end
    for i = #bars + 1, #chart.bars do
        local b = chart.bars[i]
        b.bar:Hide()
        for _, z in ipairs(b.zones) do z:Hide() end
        for _, t in ipairs(b.texts) do t:Hide() end
    end
    chart.line:SetShown(at ~= nil)
    if at then Motion.To(s, "chart:line", "y", PR.DungeonChartY(at, lo, hi), "bar", ApplyLineY, chart.line) end
    return bars[1] and C.ABOVE + C.H + most + C.BELOW or 0
end

---------------------------------------------------------------------------
-- The lines: a boss (a click opens its drops under it), a quest (a click opens the quest panel)
---------------------------------------------------------------------------
local Refresh
local NO_TIP = function() return false end
local function DropFill(self) GameTooltip:SetItemByID(self.item) end
local function DropEnter(self) if self.item and GameTooltip then PR.TooltipBeside(self, DropFill) end end
local function DropRow(more, i)
    local r = more.drops[i]
    if r then return r end
    r = CreateFrame("Frame", nil, more)
    r:SetSize(CW - NAME_X, DROP_ICON)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(DROP_ICON, DROP_ICON)
    r.icon:SetPoint("TOPLEFT")
    r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    r.chance = r:CreateFontString(nil, "OVERLAY", SMALL)
    r.chance:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, -2)
    r.chance:SetTextColor(GREY[1], GREY[2], GREY[3])
    r.text = PR.WrapText(r, SMALL, DROP_W)
    r.text:SetPoint("TOPLEFT", r, "TOPLEFT", DROP_ICON + COL_GAP, -2)
    r:EnableMouse(true)
    PR.Mouse(r, { enter = DropEnter, leave = function() PR.HideTips() end, tip = function(self) return self.item ~= nil end,
                  name = function() return "Boss drop" end })
    more.drops[i] = r
    return r
end
-- A boss's drops, drawn into its line; gives their height
local function DrawDrops(line, key, drops, items)
    local more = line.more
    local y = 0
    for i, drop in ipairs(drops) do
        local r, item = DropRow(more, i), items and items[drop[1]]
        r.item = drop[1]
        r.icon:SetTexture(item and item.icon or UNKNOWN_ICON)
        local q = item and (LIGHTER[item.quality] or PR.QUALITY_RGB[item.quality]) or item and WHITE or MUTED
        local text = item and (item.name .. (item.slot and (" " .. GREY_CODE .. item.slot .. "|r") or "")) or PR.LOADING
        Say(r.text, key .. ":drop" .. i, text, q)
        local _, h = Measure(SMALL, text, DROP_W)
        r.chance:SetText(Chance(drop[2]) or "")                      -- snap: static data
        r:SetPoint("TOPLEFT", more, "TOPLEFT", 0, -y)                -- snap: under the drop above it, inside its boss
        r:SetHeight(math.max(DROP_ICON, math.ceil(h) + 2))           -- snap: a long name wraps
        r:Show()
        y = y + r:GetHeight() + DROP_GAP
    end
    for i = #drops + 1, #more.drops do more.drops[i]:Hide() end
    more.none:SetShown(#drops == 0)
    return (#drops == 0 and ROW_H or y) + MORE_FOOT
end
local function LineClick(self)
    if self.quest then PR.ToggleQuestPanel(self.quest, f); return end
    s.open = s.open ~= self.boss and self.boss or nil
    Refresh()
end
local function NewLine(kind)
    local r = Block()
    r.click = CreateFrame("Button", nil, r)
    r.click:SetPoint("TOPLEFT", r, "TOPLEFT", 0, 0)
    r.click:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, 0)
    r.click:SetHeight(LINE_H)
    r.on = r:CreateTexture(nil, "BACKGROUND")
    r.on:SetAllPoints()
    r.on:SetColorTexture(1, 1, 1, 0.10)
    r.on:Hide()
    r.lvl = r.click:CreateFontString(nil, "OVERLAY", SMALL)
    r.lvl:SetPoint("TOPLEFT", r, "TOPLEFT", IN + LEVEL_X, -4)
    r.lvl:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    r.name = PR.WrapText(r.click, SMALL, CW - NAME_X)
    r.name:SetPoint("TOPLEFT", r, "TOPLEFT", IN + NAME_X, -4)
    r.right = r.click:CreateFontString(nil, "OVERLAY", SMALL)
    r.right:SetPoint("TOPRIGHT", r, "TOPRIGHT", -IN, -4)
    r.right:SetTextColor(GREY[1], GREY[2], GREY[3])
    if kind == "boss" then
        r.arrow = f.Arrow(r.click)
        r.arrow:SetPoint("LEFT", r, "TOPLEFT", IN, -LINE_H / 2)
        r.more = CreateFrame("Frame", nil, r)
        r.more:SetPoint("TOPLEFT", r, "TOPLEFT", IN + NAME_X, 0)
        r.more:SetSize(CW - NAME_X, 1)
        r.more:Hide()
        r.more.drops = {}
        r.more.none = r.more:CreateFontString(nil, "OVERLAY", SMALL)
        r.more.none:SetPoint("TOPLEFT")
        r.more.none:SetText("No drop known")
        r.more.none:SetTextColor(MUTED[1], MUTED[2], MUTED[3])
    end
    local boss = kind == "boss"
    PR.Mouse(r.click, { click = LineClick, tip = NO_TIP, does = boss and "toggle" or "opens",
                        state = boss and function(self) return s.open == self.boss end or nil,
                        press = function() return { r.name } end,
                        name = function() return boss and "Boss line" or "Quest line" end })
    return r
end
local bosses, quests = {}, {}
-- What both kinds of line show; gives the line's own height
local function DrawLine(r, key, level, name, right, c)
    r.lvl:SetText(level)                                           -- snap: static data
    r.right:SetText(right)                                           -- snap: static data
    local w = CW - NAME_X - COL_GAP - math.ceil((Measure(SMALL, right)))
    r.name:SetWidth(w)                                               -- snap: what the right one leaves
    Say(r.name, key .. ":name", name, c)
    local _, h = Measure(SMALL, name, w)
    h = math.max(LINE_H, math.ceil(h) + 8)
    r.click:SetHeight(h)                                             -- snap: a long name wraps
    return h
end
local none = Block()
none.text = none:CreateFontString(nil, "OVERLAY", SMALL)
none.text:SetPoint("TOPLEFT", none, "TOPLEFT", IN, -2)
none.text:SetTextColor(MUTED[1], MUTED[2], MUTED[3])

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local function DrawBanner(name)
    local b = s.banner
    f.Paint(b, name)
    local base, part = PR.DungeonNameParts(name)
    b.name:SetText(base)                                             -- snap: another dungeon is drawn in place
    b.part:SetText(part and ("(" .. part .. ")") or "")              -- snap: as above
    b.part:SetShown(part ~= nil)
    b.name:ClearAllPoints()
    b.part:ClearAllPoints()
    local wide = part and (b.name:GetStringWidth() or 0) + 5 + (b.part:GetStringWidth() or 0) > W - 6 - 2 * LEFT
    b.name:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", LEFT - 3, wide and 24 or 9)     -- snap: as above
    if wide then b.part:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -1)     -- snap: as above
    else b.part:SetPoint("BOTTOMLEFT", b.name, "BOTTOMRIGHT", 5, 1) end      -- snap: as above
end
local drawn = {}                     -- the dungeon, the players and their members drawn last
-- A dungeon's details: d, the players rated and their members (DungeonRating.lua). still: drawn in place (the window
-- opens)
function s.Draw(d, players, members, still)
    local other = s.dungeon ~= d.name
    drawn.d, drawn.players = d, players
    if other then
        s.dungeon, s.open = d.name, nil
        s.scroll:SetVerticalScroll(0)
    end
    local m = PR.DungeonDetailsModel(d, players, members)
    s.model = m
    local opened = s.open and m.bosses[s.open]
    PR.RefreshDungeonNames(m.quests, opened and opened.drops)
    local me = PR.myGUID
    local titles, items = me and PR.Get(me, "game.dungeonQuests"), me and PR.Get(me, "game.dungeonItems")
    if other or still then Motion.Hold(s, true) end
    drawing, n = true, 0
    if other then DrawBanner(d.name) end
    DrawRow(facts.range, "levels", "Suggested level range", m.levels, WHITE, WHITE)
    DrawRow(facts.zone, "zone", "Zone", m.zone, WHITE, WHITE)
    SetBlock(facts, "facts", 6 + 2 * ROW_H)
    SetBlock(chart, "chart", DrawChart(m.bars, m.at))
    -- alone its own row, "Readiness"; in a party a heading and a row for each
    local solo = #m.players == 1
    SetBlock(heads.party, "head:party", solo and HEAD_GAP or FULL_HEAD)
    heads.party.text:SetShown(not solo)
    heads.party.rule:SetShown(not solo)
    for i, p in ipairs(m.players) do
        local r = PartyRow(i)
        DrawRow(r, "party:" .. i, solo and "Readiness" or p.name, p.text, solo and WHITE or p.nameColor, p.color)
        r:Show()
    end
    for i = #m.players + 1, #party.rows do party.rows[i]:Hide() end
    SetBlock(party, "party", #m.players * ROW_H)
    heads.bosses.count:SetText(tostring(#m.bosses))                  -- snap: static data
    SetBlock(heads.bosses, "head:bosses", FULL_HEAD)
    for i, b in ipairs(m.bosses) do
        local r, key = bosses[i] or NewLine("boss"), "boss:" .. i
        bosses[i] = r
        r.click.boss = i
        local open = s.open == i
        local h = DrawLine(r, key, b.level, b.name .. (b.tags ~= "" and (" " .. GREY_CODE .. b.tags .. "|r") or ""), b.adds, b.color)
        r.more:SetPoint("TOPLEFT", r, "TOPLEFT", IN + NAME_X, -h)    -- snap: under its boss's name
        r.on:SetShown(open)
        f.PointArrow(r.arrow, open)
        if open then h = h + DrawDrops(r, key, b.drops, items) end
        Motion.To(s, key, "more", open and 1 or 0, "fade", ApplyMore, r.more)
        SetBlock(r, key, h)
    end
    for i = #m.bosses + 1, #bosses do bosses[i]:Hide() end
    heads.quests.count:SetText(tostring(#m.quests))                  -- snap: static data
    SetBlock(heads.quests, "head:quests", FULL_HEAD)
    none.text:SetText(m.none)                                        -- snap: static data
    SetBlock(none, "none", m.quests[1] and 0 or ROW_H)
    local shows = PR.QuestPanelShows(f)
    for i, q in ipairs(m.quests) do
        local r, key = quests[i] or NewLine("quest"), "quest:" .. i
        quests[i] = r
        r.click.quest = q.id
        local title = titles and titles[q.id]
        local h = DrawLine(r, key, q.level and tostring(q.level) or "?", title or PR.LOADING,
                           q.xp and ((BreakUpLargeNumbers and BreakUpLargeNumbers(q.xp) or tostring(q.xp)) .. " XP")
                           or "XP unknown", title and WHITE or MUTED)
        r.on:SetShown(shows == q.id)
        SetBlock(r, key, h)
    end
    for i = #m.quests + 1, #quests do quests[i]:Hide() end
    drawing = false
    ApplyPlaces()
    if other or still then
        Motion.Hold(s, false)
        if not still then
            Motion.To(s, "body", "alpha", 0, "snap", ApplyShare, s.body)
            Motion.To(s, "body", "alpha", 1, "fade", ApplyShare, s.body)
        end
    end
end
Refresh = function()
    if drawn.d and f:IsShown() then s.Draw(drawn.d, drawn.players) end
    f.Fades()
end

-- What it draws, read from outside: the dungeon's name, its model, the chart (list: its bars; lo, hi: its
-- scale; at: the dashed line's level), the boss and quest lines, the boss open (its place in the list, or nil)
function PR.DungeonDetailsDrawn()
    return { dungeon = s.dungeon, model = s.model, chart = chart, bosses = bosses, quests = quests, open = s.open,
             facts = facts, party = party, heads = heads, none = none, frame = s }
end
f:HookScript("OnHide", function() Motion.Settle(s) end)
