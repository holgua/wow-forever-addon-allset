-- Layer: presentation
-- AllSet: the party panel (Holger, 9 Dec 2026, mockup rounds 13 to 16; task: refine/group-panel/task.md in the
-- project files; reworked the same evening, party-panel-rework in the project files). Every player of the party side by
-- side, one column each in the order of the game's party frames (game.frameOrder, Roster.lua), one row per check: the
-- header (name with the envelope after it, level and class, zone, the readiness phrase or the player's state, the
-- experience bar; no portrait, every line centred and on one line across the columns), System (AddOns, Framerate,
-- Network), Talents (Unspent talent points, Spells to learn, Weapon skills), Bags, Consumables (Food & Drinks, Potions,
-- Others: the class reagent and pet food, each a bar with its icon), Quests (Recently turned in, Ready to turn in,
-- Open: each player's, by level, Recently turned in the last 24 hours; Not on: the quests the party is on that this player
-- isn't, a row only while a player misses one, "-" for one who doesn't), Equipment (Durability &
-- Fit, two cells like Food & Drinks, and a small paper doll with the details panel's slots and crest). Every value a
-- bar (Holger, 15 Dec 2026, calm-party-rows: Framerate, Network, Unspent talent points and Spells to learn too), lit
-- where to look: a yellow or red bar's track lit, a green one's dim (PR.PaintBar); nothing
-- else dims ("Highlight problems" went, 20 Dec 2026). Pointing at a quest lights it in every column; a quest
-- that moves while the panel is open is lit gold for 3 s, then fades.
-- Every value is the details panel's: each column is the details panel's model for that player (PR.DetailsPanelModel),
-- drawn small; the hovers are the details panel's tooltips (PR.DetailsTooltip), with one of its own: an Others bar
-- (PR.OthersTooltip); a quest line has none. Which quests are fine and which the party is on is the rules'
-- (PR.PartyQuests, Checks.lua); everything else that is "fine" is a green grade. A player's state is said once, in the
-- header ("Checking...", "No AllSet", "Offline for 12 min"), and their column stays empty; a row still on its way says
-- "Checking..." in its cell alone; a quest section with no quest says "None" (Holger's pick A, 9 Dec 2026) and Others
-- with neither a reagent nor pet food the details panel's words ("No class reagent"), in grey, dimmed as fine. Every
-- row is as tall as its tallest cell, so a key sits on the same line for every player. Reads only the cache; draws
-- again only the column whose player (or Not on list) changed.
-- Opened by a right-click on the minimap button (Minimap.lua); while open it watches every player in it (Watch.lua).
-- It moves (Holger, 9 Dec 2026, value change animations, PR 3 of 4; Motion.lua): what changes while it is open goes
-- to its new state instead of jumping there. A bar's fill and colour glide and its words count or flip; a text counts
-- (only its numbers differ) or flips, in the kind PR.ROW_MOTION gives its row (Framerate and Network at most once
-- every 2 s; "Offline for 28 min" snaps); a row that grows moves the rows below it; a quest that changes section flies
-- there, one that comes fades in, one that goes fades out; a column that comes fades in while the others make room,
-- one that goes empties, then closes; what turns fine dims, what stops being fine brightens. Opening it draws what it
-- knows at once (Motion.Hold). Every text, place, size, alpha and bar value goes through Motion (the Apply functions
-- draw what it hands back): tests/areas/motion_guard.py fails on any other.
local _, ns = ...
local PR = ns.PR

local PAD, TOP = 12, 30                  -- the window's edge to the body; the title bar
-- The header on the window's brighter ground, the rows on the template's darker inset (Holger, 9 Dec 2026: the bright
-- ground ended above the Hearthstone and the experience bar): the ground shows from the title bar's foot (21 down) to
-- the inset's top, which is the experience bar's lowest pixel, as in the details panel; the names HEAD_TOP below the
-- body's top (Holger, 9 Dec 2026: "add a bit of padding to the very top"); the first category's header row FOLD.first
-- (4) under the inset's top (Holger, 15 Dec 2026: Basics sat glued to the header)
local HEAD_TOP = 7
-- The View button (Holger, 20 Dec 2026, View B: at the title bar's right end, before the close button): its size, its gap
-- to the close button, on its middle (Holger, 20 Dec 2026: 2 below it read as misaligned), and its menu's smallest width
local VIEW = { icon = 18, gap = 2, down = 0, minW = 120 }
-- The headers' edge (the fold arrow, the rule's left end, the View button); the keys start under the section names
-- (FOLD.keyX, 23), 110 wide, so the key column is 13 wider than the keys' edge and the width (Holger, 15 Dec 2026,
-- section-headers/ in the project files)
local KEY_X, KEY_W = 10, 110
local COL0, COL_W = 133, 175             -- where the first column starts (FOLD.keyX + KEY_W), a column's width
local COL_IN = 5                         -- a column's content box: its left edge inside the column
-- The grid (Holger's pick B, 11 Dec 2026, the 11 Dec design review's findings 2, 3, 7, 8 and todos T1, T3; mock-up
-- party-panel-alignment/ in the project files): every place in a column comes from here, none typed where it is used.
-- Across: one content box per column, 0 to 160 from its left edge; halves and thirds of it. Down: every band's top and
-- height a whole number of 12-unit steps, counted from System's top (Layout), so the rows share one beat with the quest
-- lines and a value that wraps moves the rows below by exactly one step. Why it kept breaking until then: each row was
-- as tall as its contents (max(tallest cell + 7, key + 12)), so one wrap in one column moved every column's rows;
-- words were centred on their box, about a unit above a bar centred the same way; 1.86 px per unit rounds any slip
-- to 1 or 2 px; and the fake client sees neither the font nor pixels (checked in the game)
local GRID = {
    box = 160,                           -- a column's content box: 0 to 160 (Bags, quest lines, words, the header)
    thirds = { 0, 55, 110 }, third = 50, -- System, Talents: three cells of 50, 5 apart (no "|" between them)
    halves = { 0, 84 }, halfBar = 76,    -- two bars of 76, each the whole half (Food & Drinks, Potions, Others,
                                         -- Durability & Fit; an icon of 12 and 2 before a bar of 62 until 15 Dec 2026)
    icon = 10, iconGap = 3,              -- the icon in a bar's words, 3 before its number (Holger, 15 Dec 2026, I2)
    unit = 12,                           -- the beat down the rows: a key row 24, one with a two-line value 36, a
                                         -- category line 24, a quest section 12 per line plus 12
    pad = 6,                             -- a quest section's first line (and its key) below its top; its foot below the
                                         -- last line
    drop = 1,                            -- words on their letters: a text's box this much below a row's middle, where a
                                         -- bar sits; a text box holds the descenders below the letters (measured on
                                         -- the game's font in the game)
}
local CELL_W = GRID.box
-- Whole steps of the grid for something h tall: a line of words (12, 13 in the game's font) or a bar (16) is one, two
-- lines (24 to 27) two
local function Steps(h) return math.max(1, math.ceil((h - 4) / GRID.unit)) end
local LINE_H = 12                        -- a quest line (the small font)
local MAX_COLUMNS = 5                    -- a party (raids are not supported)
local HIGHLIGHT, FADE = 3, 1             -- a moved quest: lit for 3 s, then fading for 1 s
local GOLD = { 1, 0.82, 0 }
-- a quest line's name sits this far below its cell's top, so the light and glow (exactly the cell) hold it in the
-- middle and never reach a neighbour
local QUEST_TEXT_DOWN = 1
local WHITE = { 1, 1, 1 }
local STATE_GREY = { 0.62, 0.62, 0.62 }
local TURNED_IN_GREY = { 0.81, 0.81, 0.81 }   -- #cfcfcf: the turned-in quest lines (Holger, 13 Dec 2026, mockup round 2, A)
local NONE = "None"                      -- an empty quest section
-- Not on for a player who is on every quest the party is on, while another isn't (Holger, 10 Dec 2026); with no player
-- missing one, the Not on row doesn't show (f.notOnShown)
local NOT_ON_NONE = "-"

-- The bars' and texts' green: what the grades call good (the details panel's colours)

-- The window: the game's own (ButtonFrameTemplate) when it has it, like the details panel, without the template's portrait
local window = C_XMLUtil and C_XMLUtil.GetTemplateInfo and C_XMLUtil.GetTemplateInfo("ButtonFrameTemplate") and true or false
local f = CreateFrame("Frame", "AllSetPartyPanel", UIParent,
                      window and "ButtonFrameTemplate" or (BackdropTemplateMixin and "BackdropTemplate" or nil))
PR.partyPanel = f
f.window = window
if window and ButtonFrameTemplate_HideButtonBar then ButtonFrameTemplate_HideButtonBar(f) end
if window and ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(f) end
f:SetSize(COL0 + COL_W + 2 * PAD, 200)
PR.Stacked(f)                              -- DIALOG; behind another window of AllSet's in front of it (Mouse.lua)
f:SetClampedToScreen(true)
f:EnableMouse(true)
f:Hide()
if not window then PR.WindowBackdrop(f, 0.05, 0.05, 0.07, 0.96) end
tinsert(UISpecialFrames, "AllSetPartyPanel")     -- Esc closes it
PR.MouseDragSaved(f, "partyPanelPos")
if window and f.CloseButton then
    f.close = f.CloseButton
else
    f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    f.close:SetPoint("TOPRIGHT", 2, 2)
end
PR.MouseListed(f.close, { does = "closes", name = function() return "the close button" end })

-- The title, "AllSet" (the AllSet window's: its Party tab, WindowTabs.lua; "Party" until 20 Dec 2026),
-- on a layer above the template's title bar art: the game draws its border (NineSlice) at a frame
-- level of its own, far above the window's, so the layer goes above that (until 9 Dec 2026 it sat 20 above the window,
-- under the border, and the game showed no title)
f.titleLayer = CreateFrame("Frame", nil, f)
f.titleLayer:SetAllPoints()
f.titleLayer:SetFrameLevel(math.max(f:GetFrameLevel() + 20, f.NineSlice and f.NineSlice:GetFrameLevel() + 2 or 0))
f.title = f.titleLayer:CreateFontString(nil, "OVERLAY", "GameFontNormal")
f.title:SetPoint("TOP", f, "TOP", 0, -5)
f.title:SetText("AllSet")

local Text = PR.WrapText
local function H(fs) return math.ceil(fs:GetStringHeight() or 12) end

-- Motion: an alpha (a cell's dimming, a column coming and going, a quest line), a text and its colour
local Motion = PR.Motion
local function ApplyAlpha(r, a) r:SetAlpha(a) end
local function Fade(r, key, a, kind) Motion.To(f, key, "alpha", a, kind or "fade", ApplyAlpha, r) end
-- from nothing: a key's first alpha is 0, then it goes to a (held, hidden or motion off: at once)
local function FadeIn(r, key, a, kind)
    if Motion.Target(f, key, "alpha") == nil then Motion.To(f, key, "alpha", 0, kind, ApplyAlpha, r) end
    Motion.To(f, key, "alpha", a, kind, ApplyAlpha, r)
end
local function Say(fs, key, text, kind, c)
    if c then Motion.Text(f, key, fs, text, kind, c[1], c[2], c[3]) else Motion.Text(f, key, fs, text, kind) end
end

-- The body: below the title bar, every cell on one layer of it
f.body = CreateFrame("Frame", nil, f)
f.body:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -TOP)
f.cellLayer = CreateFrame("Frame", nil, f.body)
f.cellLayer:SetAllPoints()
f.cellLayer:SetFrameLevel(f.body:GetFrameLevel() + 2)

---------------------------------------------------------------------------
-- The rows (bands): each as tall as its tallest cell, every column's cells anchored to it, so a row that grows moves
-- only the bands below it. One ground for every row (Holger, 9 Dec 2026: "drop the row-by-row background
-- alternation"). The quest sections' keys sit at the top of their band, on the first quest's line (Holger, 9 Dec 2026):
-- the key and the first line of every cell share one top and one line height, and the lines sit in the middle of their
-- band, QUEST_Y above and below them (Holger, 10 Dec 2026: "make sure that vertical alignment for all elements is good
-- this time"); every other key in the middle of its row
---------------------------------------------------------------------------
local QUEST_Y = GRID.pad                 -- a quest section's first line (and its key) below the band's top, and below
                                         -- its last line the band's foot
local FILTER_W, FILTER_H = 14, 14        -- the quest filter on the Quests line: the funnel, square (Holger, 20 Dec 2026: the
                                         -- funnel again, not the game's button; its menu is still the game's)
local FUNNEL_GREY, FUNNEL_GOLD = { 0.69, 0.65, 0.54 }, GOLD   -- no filter ticked; any
-- The funnel, drawn in rows of one unit (no game art): the cone narrows from the full width to its stem, the stem
-- runs to the foot; each row's colour is the funnel's (ApplyFunnel)
local FUNNEL_ROWS = { 12, 12, 10, 8, 6, 4, 2, 2, 2, 2, 2, 2 }   -- each row's width, top to foot, 1 below the top
local function DrawFunnel(b)
    b.rows = {}
    for i, w in ipairs(FUNNEL_ROWS) do
        local t = b:CreateTexture(nil, "OVERLAY")
        t:SetColorTexture(1, 1, 1, 1)
        t:SetSize(w, 1)               -- snap: a builder
        t:SetPoint("TOP", b, "TOP", 0, -i)   -- snap: a builder
        b.rows[#b.rows + 1] = t
    end
end
-- The funnel's colour: grey to gold (t from 0 to 1)
local function ApplyFunnel(b, t)
    local r = FUNNEL_GREY[1] + (FUNNEL_GOLD[1] - FUNNEL_GREY[1]) * t
    local g = FUNNEL_GREY[2] + (FUNNEL_GOLD[2] - FUNNEL_GREY[2]) * t
    local bl = FUNNEL_GREY[3] + (FUNNEL_GOLD[3] - FUNNEL_GREY[3]) * t
    for _, row in ipairs(b.rows) do row:SetColorTexture(r, g, bl, 1) end
    b.gold = t
end
local RESET_SIZE = 12                    -- the reset cross beside the filter button
local FILTER_GAP, VIEW_GAP = 4, 6        -- the word Quests to the button; the button (or its reset cross) to the view
local BANDS = {
    { id = "head", head = true },                             -- header A (Header.lua)
    { id = "basics", cat = "Basics" },
    { id = "system", key = "System" }, { id = "talents", key = "Talents" },
    { id = "bags", key = "Bags" },
    { id = "consumables", cat = "Consumables" },
    { id = "food", key = "Food & Drinks" }, { id = "potions", key = "Potions" },
    { id = "others", key = "Others" },
    { id = "quests", cat = "Quests" },
    { id = "ready", key = "Ready to turn in", quests = true },
    { id = "open", key = "Open", quests = true },
    { id = "noton", key = "Not on", quests = true },
    { id = "turnedIn", key = "Recently turned in", quests = true },   -- last, in light grey (Holger, 13 Dec 2026)
    { id = "equipment", cat = "Equipment" },
    { id = "equip", key = "Durability & Fit" }, { id = "doll", doll = true },
}
local BAND = {}
-- The categories that fold (Holger, 13 Dec 2026, party-collapse/ in the project files, mockup round 4): a click on a
-- category's name (an arrow before it) folds it into one row on its line, or opens it; each folded or open for every
-- column, saved (partyFolded), every one open at first. Folded, each column shows the category's values as lamps
-- (FOLD.lamps), or the Quests' three numbers; the rows below glide up.
-- FOLD: the folding's places, sizes, words and functions in one table (the file is at Lua's 200 locals)
local FOLD = { ids = { "basics", "consumables", "quests", "equipment" }, known = {}, keyParts = {} }
for _, id in ipairs(FOLD.ids) do FOLD.known[id] = true end
PR.SettingFrom("partyFolded", { known = function(name) return FOLD.known[name] == true end })
-- The lamps of a folded category, in their order, by the row key each stands for (Others: the class reagent and pet
-- food, one lamp, Holger's round 4)
FOLD.lamps = {
    basics = { "AddOns", "Framerate", "Network", "Unspent talent points", "Spells to learn", "Weapon skills", "Bags" },
    consumables = { "Buff food", "Drinks", "Healing potions", "Mana potions", "Others" },
    equipment = { "Durability", "Fit" },
}
FOLD.arrow = 9                           -- the fold arrow before a category's name, square
FOLD.arrowGap = 4                        -- between the arrow and the name
FOLD.arrowRows = { 9, 7, 5, 3, 1 }       -- the triangle, row by row (down: open) or column by column (right: folded)
FOLD.keyX = KEY_X + FOLD.arrow + FOLD.arrowGap   -- every key under the section names (23)
-- A category's header block (Holger's S6, 15 Dec 2026, section-headers/ in the project files): FOLD.above (8) from the
-- last row of the section above (the first: FOLD.first under the inset's top; b.above), the header row FOLD.row (24) with
-- its rule on its foot, FOLD.below (4) under the rule while open: 36 in all, so every row below stays on the 12 grid.
-- Folded, the same 8 above and no 4 below, so a header never moves when its section opens or folds
FOLD.above, FOLD.row, FOLD.below = 8, 2 * GRID.unit, 4
-- The first category: 4 under the inset's top (Holger, 15 Dec 2026: Basics sat glued to the header; 8 would make a party of
-- 5 with 13 quests in a log 904 high, past the 900 of Holger's screen)
FOLD.first = 4
-- The rule: one unit of gold (the kit's --wow-ring) on the header row's foot, from the keys' edge to as far in from the
-- right, fading in and out over FOLD.ruleFade of its length at both ends (a gradient on its two end pieces)
FOLD.ruleColor = { 0.62, 0.52, 0.30, 0.95 }
FOLD.ruleFade = 0.18
-- The arrow, drawn in rows of one unit (no game art): pointing down while open, right while folded
function FOLD.Arrow(parent)
    local a = CreateFrame("Frame", nil, parent)
    a:SetSize(FOLD.arrow, FOLD.arrow)
    a.down, a.right = {}, {}
    for i, n in ipairs(FOLD.arrowRows) do
        local d = a:CreateTexture(nil, "ARTWORK")
        d:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
        d:SetSize(n, 1)
        d:SetPoint("TOP", a, "TOP", 0, -(i + 1))
        a.down[i] = d
        local r = a:CreateTexture(nil, "ARTWORK")
        r:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
        r:SetSize(1, n)
        r:SetPoint("LEFT", a, "LEFT", i + 1, 0)
        r:Hide()
        a.right[i] = r
    end
    return a
end
-- The rule on a header row's foot (FOLD.ruleColor): a frame from the keys' edge, its two ends fading (a gradient each),
-- the middle solid; one unit high on whole pixels (PixelUtil), never blurred over two. Its width: FOLD.ApplyRule
function FOLD.Rule(row)
    local r = CreateFrame("Frame", nil, row)
    r.row = row
    local c = FOLD.ruleColor
    r.left, r.mid, r.right = r:CreateTexture(nil, "ARTWORK"), r:CreateTexture(nil, "ARTWORK"),
                             r:CreateTexture(nil, "ARTWORK")
    r.left:SetColorTexture(1, 1, 1, 1)
    r.right:SetColorTexture(1, 1, 1, 1)
    r.mid:SetColorTexture(c[1], c[2], c[3], c[4])
    r.left:SetPoint("TOPLEFT"); r.left:SetPoint("BOTTOMLEFT")
    r.right:SetPoint("TOPRIGHT"); r.right:SetPoint("BOTTOMRIGHT")
    r.mid:SetPoint("TOPLEFT", r.left, "TOPRIGHT"); r.mid:SetPoint("BOTTOMRIGHT", r.right, "BOTTOMLEFT")
    r.left:SetGradient("HORIZONTAL", CreateColor(c[1], c[2], c[3], 0), CreateColor(c[1], c[2], c[3], c[4]))
    r.right:SetGradient("HORIZONTAL", CreateColor(c[1], c[2], c[3], c[4]), CreateColor(c[1], c[2], c[3], 0))
    return r
end
-- A rule w wide (the window's width less the keys' edge at both ends), its ends FOLD.ruleFade of it, whole units
-- Its height and place on whole pixels at the scale it shows at, so here and not when it is made: PixelUtil reads the
-- scale when called, and the window's isn't the game's yet at load (in game, 15 Dec 2026: the rules came out 0.66 px
-- high at 1.86 px a unit); again when the scale changes (the draw checks it)
function FOLD.ApplyRule(r, w)
    w = math.max(2, math.floor(w))
    local e = math.floor(w * FOLD.ruleFade + 0.5)
    r.w, r.scale = w, r:GetEffectiveScale()
    PixelUtil.SetHeight(r, 1, 1)
    r:ClearAllPoints()
    PixelUtil.SetPoint(r, "BOTTOMLEFT", r.row, "BOTTOMLEFT", KEY_X, 0)
    PixelUtil.SetWidth(r, w)
    r.left:SetWidth(e)
    r.right:SetWidth(e)
end
local folded = {}              -- [category] = true while folded (the setting partyFolded, read on every redraw)
-- Whether a band's rows are folded away
function FOLD.Off(band)
    local b = BAND[band]
    return b ~= nil and b.inFold ~= nil and folded[b.inFold] == true
end
for i, b in ipairs(BANDS) do
    BAND[b.id] = b
    if b.cat then
        b.above = FOLD.inCat and FOLD.above or FOLD.first   -- the first category: FOLD.first under the inset's top
        b.fold = b.id; FOLD.inCat = b.id
    elseif not b.head then b.inFold = FOLD.inCat end
    b.frame = CreateFrame("Frame", nil, f.cellLayer)
    b.frame:SetSize(1, 1)
    if b.key then
        b.label = Text(b.frame, "GameFontNormal", KEY_W)
        if b.quests then b.label:SetPoint("TOPLEFT", b.frame, "TOPLEFT", FOLD.keyX, -QUEST_Y)   -- on the first quest
        else b.label:SetPoint("LEFT", b.frame, "LEFT", FOLD.keyX, -GRID.drop) end   -- on its band's middle by its letters
        b.label:SetText(b.key)
    elseif b.cat then
        -- the header row, b.above below the band's top; the arrow and the name on its middle by their letters
        -- (both GRID.drop below it, as every key and word), the rule on its foot
        b.row = CreateFrame("Frame", nil, b.frame)
        b.row:SetSize(1, FOLD.row)
        b.row:SetPoint("TOPLEFT", b.frame, "TOPLEFT", 0, -b.above)
        b.arrow = FOLD.Arrow(b.row)
        b.arrow:SetPoint("LEFT", b.row, "LEFT", KEY_X, -GRID.drop)
        b.label = Text(b.row, "GameFontHighlight")
        b.label:SetPoint("LEFT", b.row, "LEFT", FOLD.keyX, -GRID.drop)
        b.label:SetText(b.cat)
        b.rule = FOLD.Rule(b.row)
        -- the arrow and the name take the click: the category folds or opens; the name gold under the pointer
        b.toggle = CreateFrame("Button", nil, b.row)
        b.toggle:SetPoint("LEFT", b.row, "LEFT", KEY_X - 2, 0)
        b.toggle:SetSize(FOLD.arrow + FOLD.arrowGap + math.ceil(b.label:GetStringWidth() or 60) + 4, FOLD.row - 4)
        b.toggle.band = b
        PR.Mouse(b.toggle, {
            click = function(self) FOLD.Toggle(self.band.id) end,
            enter = function(self) self.band.label:SetTextColor(GOLD[1], GOLD[2], GOLD[3]) end,  -- snap: the pointer's light
            leave = function(self) self.band.label:SetTextColor(1, 1, 1) end,                   -- snap: the pointer's light
            -- "press": the click sweep leaves it alone (its folding has a step of its own)
            does = "press", tip = function() return false end, light = "own",
            state = function(self) return folded[self.band.id] == true end,
            name = function(self) return self.band.cat .. " category" end })
        if b.id == "quests" then
            -- the quest filter: the game's filter button right after the word, its middle on the word's middle, and
            -- the view's name after it ("Only The Deadmines"); no button where the game has no menu system
            local ok, fb = pcall(CreateFrame, "DropdownButton", nil, b.row, "WowStyle1FilterDropdownTemplate")
            if ok and fb and fb.SetupMenu then
                b.filter = fb
                fb:SetPoint("LEFT", b.label, "RIGHT", FILTER_GAP, 0)
                -- the game's button art goes (its menu and reset cross stay); the funnel is drawn on it
                if fb.GetRegions then
                    for _, r in ipairs({ fb:GetRegions() }) do r:SetAlpha(0) end   -- snap: the template's art, never shown
                end
                if fb.Text then fb.Text:SetAlpha(0); fb.Text:Hide() end              -- snap: same
                DrawFunnel(fb)
                ApplyFunnel(fb, 0)
                -- the game's template sizes itself to its text and hangs its reset cross, 20 big, on the top right
                -- corner (Holger, 20 Dec 2026: "entirely misaligned and too big"): keep the size, put the cross
                -- small, to the right of the button, on its middle
                local fixing
                local function Fit()
                    if fixing then return end
                    fixing = true
                    -- snap: the game's template's own size and place, put right once, not a value that moves
                    if fb:GetWidth() ~= FILTER_W or fb:GetHeight() ~= FILTER_H then
                        fb:SetSize(FILTER_W, FILTER_H)   -- snap: same
                    end
                    local rb = fb.ResetButton
                    if rb and not b.resetFitted then
                        b.resetFitted = true
                        rb:SetSize(RESET_SIZE, RESET_SIZE)             -- snap: same
                        rb:ClearAllPoints()                            -- snap: same
                        rb:SetPoint("LEFT", fb, "RIGHT", 2, 0)         -- snap: same
                    end
                    fixing = false
                end
                b.fitFilter = Fit
                Fit()
                if fb.HookScript then fb:HookScript("OnSizeChanged", Fit) end
            end
            b.view = Text(b.row, "GameFontHighlightSmall")
            b.view:SetPoint("LEFT", b.filter or b.label, "RIGHT", VIEW_GAP, 0)
        end
    end
    b.index = i
    b.motionKey = "band " .. b.id
end

f.bands = BANDS            -- the rows, for the tests (every text sits in the middle of its row)
f.grid = GRID              -- the grid, for the tests (every cell on it)
f.fold = FOLD              -- the headers' places, for the tests (keys under the names, the rule's ends)

---------------------------------------------------------------------------
-- The hovers and clicks: every cell is a frame of its own on PR.Mouse's list
---------------------------------------------------------------------------
-- Every cell's hover is the details panel's for its value (Holger, 13 Dec 2026: "always the bigger hovers. cleaner,
-- simpler"; a narrow cell's short hover, its key and full words, went), a lamp's the hover of the value it stands for;
-- an Others bar's is the Others tooltip, a folded quest number's its own (QuestCountTooltip, below)
-- AllSet's own tooltip (Hover.lua) for every hover but an item's (the game's item hover is its header)
local function TipFrame(self)
    if self.qlog or self.other then return PR.HoverTip() end
    return PR.DetailsTipFrame(self.tip)
end
local function TipFill(self, T)
    if self.qlog then FOLD.LogTooltip(self, T)
    elseif self.other then PR.OthersTooltip(self.guid, self.other, self.otherText, self.otherColor, T)
    else PR.DetailsTooltip(self.tip, self.guid, f) end
end
local function TipEnter(self)
    if not (GameTooltip and self.guid and (self.tip ~= nil or self.other or self.qlog)) then return end
    -- beside the cell, left of it where the screen has no room right of it (the header's one overlay too, Holger's
    -- pick C, 11 Dec 2026)
    PR.TooltipBeside(self, TipFill, TipFrame(self))
    if self.tip ~= nil then self.stampA, self.stampB = PR.DetailsTipStamp(self.tip, self.guid) end
end
local function TipLeave() PR.HideTips() end
local function Click(self, button)
    if not (self.click and self.guid and (button == nil or button == "LeftButton")) then return end
    self.click(self.guid)
    f.Refresh()
    if PR.TipOwnedBy(self) then TipEnter(self) end
end
local function HasTip(self)
    return self.guid ~= nil and (self.tip ~= nil or self.other ~= nil or self.qlog ~= nil)
end
-- What the tooltip checks compare a cell's tooltip with (TooltipChecks.lua), as the details panel gives its rows
-- (TreePanel.lua): the cell as drawn (its row's key, text without colour codes, the bar's or the text's colour), every
-- row of its column as drawn, a slot's bar; nil for a tooltip they don't read (PR.DetailsTipKind)
-- whole: a cell showing short words gives the words it stands for (c.full: "2 unspent" for "2"), so its column's rows
-- read as the details panel's in another cell's tooltip (the readiness hover)
-- A cell folded away (c.folded, hidden) is still the column's row as drawn
local function DrawnCell(c, whole)
    if not (c.key and (c:IsShown() or c.folded)) then return nil end
    local d = { key = c.key }
    if c.bar and c.bar:IsShown() then
        d.text, d.tail = c.bar.text:GetText() or "", c.bar.tailPart
        local r, g, b = c.bar:GetStatusBarColor()
        d.color = { r, g, b }
    else
        d.text = c.text:GetText() or ""
        d.color = PR.TextColor(d.text, c.text:GetTextColor())
    end
    d.text = PR.PlainText(whole and c.full or d.text)
    return d
end
local function Agree(self)
    local kind = self.tip ~= nil and PR.DetailsTipKind(self.tip)
    local col = self.col
    if not (kind and col) then return nil end
    local rows = {}
    for _, c in ipairs(col.drawnCells) do rows[#rows + 1] = DrawnCell(c, true) end
    -- one check per player and tooltip: every column's rows have their own
    local ctx = { kind = kind, rows = rows, id = (self.guid or "") .. tostring(self.tip) }
    if self == col.hd.hover or self == col.hd.invite then   -- the header's one overlay: the header as drawn, its
                                                            -- phrase the score's row
        local head = col.hd.Drawn()
        ctx.head, ctx.named = head, true
        if head.phrase and not head.state then
            ctx.row = { key = "", text = head.phrase, color = head.phraseColor }
        end
        ctx.name = (col.name or "a player") .. "'s header"
    elseif self.slot then
        ctx.fill, ctx.fillColor = self.barFill, self.barColor
    else
        ctx.row = DrawnCell(self.src or self, true)   -- a lamp: the value it stands for, in the details panel's words
    end
    return ctx
end
-- A cell: a frame in its column's place in a band, mouse on for its tooltip (and click); parent: its column's frame
local function Cell(name, w, h, parent)
    local c = CreateFrame("Frame", nil, parent or f.cellLayer)
    c:SetSize(w, h or PR.BAR_H)
    c:EnableMouse(true)
    c.allsetPanel = f
    PR.Mouse(c, { enter = TipEnter, leave = TipLeave, up = Click, tip = HasTip, does = "toggle", agree = Agree,
                  clickable = function(self) return self.click ~= nil and self.guid ~= nil end,
                  state = function(self) return self.selected ~= nil and self.selected(self.guid) or false end,
                  name = function(self) return (self.who and self.who() or "") .. name end })
    return c
end
-- "No AllSet" in a column's header (Header.lua, the whisper invite): its hover the header's one overlay, a left click
-- does click(guid); lit like a quest line, in its text's grey. Not a toggle: the sweep leaves the click alone.
local function InviteCell(name, parent, click)
    local c = CreateFrame("Frame", nil, parent)
    c:SetSize(10, 10)
    c:EnableMouse(true)
    c.allsetPanel = f
    PR.Mouse(c, { enter = TipEnter, leave = TipLeave, tip = HasTip, does = "whisper", agree = Agree, light = "line",
                  up = function(self, button)
                      if self.guid and (button == nil or button == "LeftButton") then click(self.guid) end
                  end,
                  clickable = function(self) return self.guid ~= nil end,
                  lightColor = function(self) return self.col.hd.phrase:GetTextColor() end,
                  press = function(self) return { self.col.hd.phrase } end,
                  name = function(self) return (self.who and self.who() or "") .. name end })
    return c
end
local function TextCell(name, w, font, justify, parent)
    local c = Cell(name, w, LINE_H, parent)
    c.text = Text(c, font or "GameFontHighlightSmall", w, justify or "CENTER")
    c.text:SetPoint("TOPLEFT", c, "TOPLEFT", 0, 0)
    return c
end
local function BarCell(name, w, parent)
    local c = Cell(name, w, PR.BAR_H, parent)
    c.bar = PR.NewBar(c, w)
    c.bar:SetPoint("TOPLEFT", c, "TOPLEFT", 0, 0)
    return c
end
-- The icon in a bar's words (Holger, 15 Dec 2026, calm-party-rows I2: "icon behaves like another character in the
-- text"): 10 by 10 right before the number, 3 apart, the two centred together over the bar, so the icon moves with the
-- number's width and hides no fill; cropped 7% in (the painted rim gone), a black edge 1 round it, corners rounded by
-- the cooldown icons' mask where the game has it, full colour. Food & Drinks, Potions, Others, Durability & Fit
local ICON_MASK = "UI-HUD-CoolDownManager-Mask"
local function BarIcon(c)
    local b = c.bar
    b.text:ClearAllPoints()
    b.text:SetPoint("CENTER", b, "CENTER", math.floor((GRID.icon + GRID.iconGap) / 2), 0)
    c.icon = b:CreateTexture(nil, "OVERLAY")
    c.icon:SetSize(GRID.icon, GRID.icon)
    c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    c.icon:SetPoint("RIGHT", b.text, "LEFT", -GRID.iconGap, 0)
    c.iconEdge = b:CreateTexture(nil, "OVERLAY", nil, -1)
    c.iconEdge:SetColorTexture(0, 0, 0, 1)
    c.iconEdge:SetPoint("TOPLEFT", c.icon, "TOPLEFT", -1, 1)
    c.iconEdge:SetPoint("BOTTOMRIGHT", c.icon, "BOTTOMRIGHT", 1, -1)
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(ICON_MASK) and b.CreateMaskTexture then
        local m = b:CreateMaskTexture()
        m:SetAtlas(ICON_MASK)
        m:SetAllPoints(c.icon)
        c.icon:AddMaskTexture(m)
    end
    return c
end
-- A word in place of a cell's values ("None", "No class reagent", a quest section's "Checking..."): a frame that takes no
-- mouse (there is nothing more to say), its text inside, so the frame fades while the text flips
local function WordCell(parent)
    local w = CreateFrame("Frame", nil, parent)
    w:SetSize(CELL_W, LINE_H)
    w.text = Text(w, "GameFontHighlightSmall", CELL_W)
    w.text:SetPoint("TOPLEFT", w, "TOPLEFT", 0, 0)
    w:Hide()
    return w
end
-- A lamp of a folded category (Holger, 13 Dec 2026, variant C): a cell in its value's bar grade colour (dark grey with
-- no grade), a black edge round it, a light along its top and a shade along its foot; colour only, no marks. Its hover
-- and click are its value's (the cell it stands for, l.src)
FOLD.h, FOLD.gap = 16, 3                 -- a lamp's height; between two lamps (whole units, the spare to the first)
FOLD.top = (FOLD.row - FOLD.h) / 2       -- a lamp's and a quest number's top in its header row (below b.above)
-- a value with no grade (no trainer visit, not yet, checking): a no-grade bar's track, so folding only shrinks a bar
-- into its lamp (0.23, 0.21, 0.20 until 15 Dec 2026; now 0.25, 0.24, 0.22)
FOLD.none = PR.BarTrack(PR.BAR_NEUTRAL, PR.BAR_NONE_LIGHT)
function FOLD.Lamp(key, parent)
    local c = Cell(key .. " lamp", GRID.third, FOLD.h, parent)
    c.edge = c:CreateTexture(nil, "BACKGROUND")
    c.edge:SetColorTexture(0, 0, 0, 1)
    c.edge:SetPoint("TOPLEFT", c, "TOPLEFT", -1, 1)
    c.edge:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", 1, -1)
    c.fill = c:CreateTexture(nil, "ARTWORK")
    c.fill:SetAllPoints()
    c.fill:SetColorTexture(FOLD.none[1], FOLD.none[2], FOLD.none[3], 1)
    c.shine = c:CreateTexture(nil, "ARTWORK", nil, 1)
    c.shine:SetColorTexture(1, 1, 1, 0.22)
    c.shine:SetPoint("TOPLEFT", c, "TOPLEFT", 0, 0)
    c.shine:SetPoint("TOPRIGHT", c, "TOPRIGHT", 0, 0)
    c.shine:SetHeight(1)
    c.shade = c:CreateTexture(nil, "ARTWORK", nil, 1)
    c.shade:SetColorTexture(0, 0, 0, 0.35)
    c.shade:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 0, 0)
    c.shade:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", 0, 0)
    c.shade:SetHeight(1)
    c.lamp = key
    c:SetAlpha(0)
    c:EnableMouse(false)
    c:Hide()
    return c
end
-- A cell's part of its column's content box (Holger, 20 Dec 2026: the boxes grow with every free seat,
-- PartyLayout.lua): a third (System, Talents), a half (Food & Drinks, Potions, Others, Durability & Fit) or the whole box
FOLD.T1, FOLD.T2, FOLD.T3 = { "t", 1 }, { "t", 2 }, { "t", 3 }
FOLD.H1, FOLD.H2, FOLD.BOX = { "h", 1 }, { "h", 2 }, { "box" }
function FOLD.Part(at, box)
    local third, half, thirds, halves = PR.PartyLayoutSizes.Parts(box)
    if at[1] == "t" then return thirds[at[2]], third end
    if at[1] == "h" then return halves[at[2]], half end
    return 0, box
end
-- An offline player's skeleton (Holger, 20 Dec 2026): a grey dotted outline, dots of 2 with 2 between them, in the
-- place of a cell (c.skel, made the first time it is needed), of Others and of the quest sections together. Each side
-- is one texture, Media\Dots (a 2 by 2 dot in a 4 by 4 tile) repeated along it: four textures an outline, not a
-- texture a dot
FOLD.DOTS, FOLD.dotStep, FOLD.dotColor = "Interface\\AddOns\\AllSet\\Media\\Dots", 4, { 0.36, 0.35, 0.33 }
function FOLD.Skel(parent)
    local s = CreateFrame("Frame", nil, parent)
    s:SetSize(10, PR.BAR_H)
    s.sides = {}
    local c = FOLD.dotColor
    for i = 1, 4 do
        local t = s:CreateTexture(nil, "ARTWORK")
        t:SetTexture(FOLD.DOTS, "REPEAT", "REPEAT")
        t:SetVertexColor(c[1], c[2], c[3])
        s.sides[i] = t
    end
    local top, bottom, left, right = s.sides[1], s.sides[2], s.sides[3], s.sides[4]
    top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(1)
    bottom:SetPoint("BOTTOMLEFT"); bottom:SetPoint("BOTTOMRIGHT"); bottom:SetHeight(1)
    left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT"); left:SetWidth(1)
    right:SetPoint("TOPRIGHT"); right:SetPoint("BOTTOMRIGHT"); right:SetWidth(1)
    s:Hide()
    return s
end
function FOLD.SkelOf(c)
    if not c.skel then
        c.skel = FOLD.Skel(c)
        c.skel:SetAllPoints(c)
        FOLD.ApplyDots(c.skel, c:GetWidth(), c:GetHeight())
    end
    return c.skel
end
-- The dots round an outline w by h: each side's tile repeated once every 4 units, the top and bottom along the tile's
-- first row, the sides down its first column
function FOLD.ApplyDots(s, w, h)
    w, h = math.floor(w + 0.5), math.floor(h + 0.5)
    if s.dotW == w and s.dotH == h then return end
    s.dotW, s.dotH = w, h
    local n, row = FOLD.dotStep, 1 / FOLD.dotStep
    s.sides[1]:SetTexCoord(0, w / n, 0, row)
    s.sides[2]:SetTexCoord(0, w / n, 0, row)
    s.sides[3]:SetTexCoord(0, row, 0, h / n)
    s.sides[4]:SetTexCoord(0, row, 0, h / n)
end
-- The folded Quests' lamp (Holger, 20 Dec 2026, folded Quests A): one lamp across the column, filled like the quest
-- log's bar: the quests ready to turn in green, the rest of the log grey, the free places dark; no words, its numbers in
-- its hover (FOLD.LogTooltip)
FOLD.logFree, FOLD.logOpen = { 0.11, 0.10, 0.09 }, { 0.29, 0.27, 0.25 }
function FOLD.LogLamp(parent)
    local c = Cell("Quest log lamp", GRID.box, FOLD.h, parent)
    c.edge = c:CreateTexture(nil, "BACKGROUND")
    c.edge:SetColorTexture(0, 0, 0, 1)
    c.edge:SetPoint("TOPLEFT", c, "TOPLEFT", -1, 1)
    c.edge:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", 1, -1)
    c.fill = c:CreateTexture(nil, "ARTWORK")             -- the free places
    c.fill:SetAllPoints()
    c.fill:SetColorTexture(FOLD.logFree[1], FOLD.logFree[2], FOLD.logFree[3], 1)
    c.ready = c:CreateTexture(nil, "ARTWORK", nil, 1)
    c.ready:SetPoint("TOPLEFT", c, "TOPLEFT", 0, 0)
    c.ready:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 0, 0)
    c.open = c:CreateTexture(nil, "ARTWORK", nil, 1)
    c.open:SetPoint("TOPLEFT", c.ready, "TOPRIGHT", 0, 0)
    c.open:SetPoint("BOTTOMLEFT", c.ready, "BOTTOMRIGHT", 0, 0)
    c.open:SetColorTexture(FOLD.logOpen[1], FOLD.logOpen[2], FOLD.logOpen[3], 1)
    local g = PR.GRADE_BAR.good                          -- the ready quests: a lit green bar's colour, a little dimmed
    c.ready:SetColorTexture(g[1] * 0.75 + 0.01, g[2] * 0.75 + 0.01, g[3] * 0.75 + 0.01, 1)
    c.shine = c:CreateTexture(nil, "ARTWORK", nil, 2)
    c.shine:SetColorTexture(1, 1, 1, 0.22)
    c.shine:SetPoint("TOPLEFT", c, "TOPLEFT", 0, 0)
    c.shine:SetPoint("TOPRIGHT", c, "TOPRIGHT", 0, 0)
    c.shine:SetHeight(1)
    c.readyShare, c.openShare = 0, 0
    c.qlog = true
    c.Inner = FOLD.ApplyLogInner
    FOLD.ApplyLogInner(c)
    c:SetAlpha(0)
    c:EnableMouse(false)
    c:Hide()
    return c
end
-- The lamp's two fills at their shares as drawn, of its width as drawn
function FOLD.ApplyLogInner(c)
    local w = c:GetWidth() or 0
    local r = math.max(0, math.min(1, c.readyShare))
    local o = math.max(0, math.min(1 - r, c.openShare))
    c.ready:SetWidth(math.max(0.01, w * r)); c.ready:SetShown(r > 0)
    c.open:SetWidth(math.max(0.01, w * o)); c.open:SetShown(o > 0)
end
function FOLD.ApplyReady(c, v) c.readyShare = v; FOLD.ApplyLogInner(c) end
function FOLD.ApplyOpen(c, v) c.openShare = v; FOLD.ApplyLogInner(c) end
-- A bar cell's words where its bar would be ("Checking...", "Unknown"), made the first time they are needed
-- A cell with an icon before its bar (Food & Drinks, Potions, Others, Durability & Fit) starts its words where its bar
-- starts, under the bars above it (Holger, 10 Dec 2026: Rebirth seeds' "Not yet", centred until then, sat 12 right
-- of them); the others centre theirs on the cell
local function Words(c)
    if not c.text then
        c.text = Text(c, "GameFontHighlightSmall", c:GetWidth(), c.icon and "LEFT" or "CENTER")
        c.text:SetPoint("TOPLEFT", c, "TOPLEFT", 0, 0)
    end
    return c.text
end
-- The gold outline of what a click opened (the bag window, the talent window)
local function Outline(c)
    if not c.sel then
        c.sel = CreateFrame("Frame", nil, c, BackdropTemplateMixin and "BackdropTemplate" or nil)
        if c.sel.SetBackdrop then
            c.sel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8",
                                edgeSize = 1 })
            c.sel:SetBackdropColor(1, 0.82, 0, 0.12)
            c.sel:SetBackdropBorderColor(1, 0.82, 0, 1)
        end
        c.sel:SetPoint("TOPLEFT", c, "TOPLEFT", -3, 3)
        c.sel:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", 3, -3)
    end
    return c.sel
end

---------------------------------------------------------------------------
-- The small paper doll: the details panel's slots (its cells: icon, the item button's own frame, the quality colour as
-- the character window draws it, dashes round an empty slot to fill, the bar up the inner side, the level a slot opens
-- at), 22 px, around the 3D character or the details panel's class crest (Holger, 9 Dec 2026: the flat colour squares
-- looked like neither the character window nor the details panel). As wide as the content box (Holger's pick A, 15 Dec
-- 2026: it was 150 wide, 7 in, so the left slots sat 7 right of the Durability icon, the right ones 3 short of the Fit
-- bar's end and the figure, crest and weapons on 82): the left slots start at 0, the right ones end at 160, the rest
-- centred on 80
---------------------------------------------------------------------------
local SLOT, SLOT_GAP, DOLL_W = 22, 2, GRID.box
local DOLL_LEFT, DOLL_RIGHT, DOLL_BOTTOM = { 1, 2, 3, 15, 5, 4, 19, 9 }, { 10, 6, 7, 8, 11, 12, 13, 14 }, { 16, 17, 18 }
local WEAPONS_Y = 8 * (SLOT + SLOT_GAP) + 6
local DOLL_H = WEAPONS_Y + SLOT
local SLOT_AT, SLOT_SIDE = {}, {}
FOLD.slotIndex = {}
for _, list in ipairs({ DOLL_LEFT, DOLL_RIGHT, DOLL_BOTTOM }) do
    for i, slot in ipairs(list) do FOLD.slotIndex[slot] = i end
end
for i, slot in ipairs(DOLL_LEFT) do SLOT_AT[slot], SLOT_SIDE[slot] = { 0, (i - 1) * (SLOT + SLOT_GAP) }, "left" end
for i, slot in ipairs(DOLL_RIGHT) do
    SLOT_AT[slot], SLOT_SIDE[slot] = { DOLL_W - SLOT, (i - 1) * (SLOT + SLOT_GAP) }, "right"
end
for i, slot in ipairs(DOLL_BOTTOM) do
    SLOT_AT[slot], SLOT_SIDE[slot] = { math.floor((DOLL_W - (3 * SLOT + 2 * 7)) / 2) + (i - 1) * (SLOT + 7), WEAPONS_Y },
                                     "bottom"
end
local CIRCLES = "Interface\\TargetingFrame\\UI-Classes-Circles"
local CREST = 80                                   -- the class crest: the details panel's Class Trial ring, smaller
local DASH, DASHES = 4, { 2, 9, 16 }               -- an empty slot to fill: three dashes on each side
local function Slot(doll, slot)
    local c = Cell(PR.SlotName(slot) .. " slot", SLOT, SLOT)
    c:SetParent(doll)
    c:SetFrameLevel(doll:GetFrameLevel() + 3)
    c:SetPoint("TOPLEFT", doll, "TOPLEFT", SLOT_AT[slot][1], -SLOT_AT[slot][2])
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetAllPoints()
    c.ring = c:CreateTexture(nil, "ARTWORK", nil, 1)   -- the item button's own frame (the details panel's, 64 for 37)
    c.ring:SetTexture("Interface\\Buttons\\UI-Quickslot2")
    c.ring:SetSize(math.floor(64 * SLOT / 37 + 0.5), math.floor(64 * SLOT / 37 + 0.5))
    c.ring:SetPoint("CENTER", c, "CENTER", 0, -1)
    c.quality = c:CreateTexture(nil, "OVERLAY")         -- the item's quality colour, as in the character window
    c.quality:SetTexture("Interface\\Common\\WhiteIconFrame")
    c.quality:SetAllPoints()
    c.dashes = {}
    for side = 1, 4 do
        for _, at in ipairs(DASHES) do
            local t = c:CreateTexture(nil, "OVERLAY")
            if side <= 2 then
                t:SetSize(DASH, 1)
                t:SetPoint(side == 1 and "TOPLEFT" or "BOTTOMLEFT", c, side == 1 and "TOPLEFT" or "BOTTOMLEFT", at, 0)
            else
                t:SetSize(1, DASH)
                t:SetPoint(side == 3 and "TOPLEFT" or "TOPRIGHT", c, side == 3 and "TOPLEFT" or "TOPRIGHT", 0, -at)
            end
            c.dashes[#c.dashes + 1] = t
        end
    end
    c.corner = c:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    c.corner:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -1, 1)
    c.track = c:CreateTexture(nil, "OVERLAY")
    c.track:SetSize(3, SLOT)
    if SLOT_SIDE[slot] == "left" then c.track:SetPoint("TOPLEFT", c, "TOPRIGHT", 1, 0)
    else c.track:SetPoint("TOPRIGHT", c, "TOPLEFT", -1, 0) end
    c.track:SetColorTexture(0, 0, 0, 0.9)
    c.fill = c:CreateTexture(nil, "OVERLAY", nil, 1)
    c.fill:SetPoint("BOTTOMLEFT", c.track, "BOTTOMLEFT", 0, 0)
    c.fill:SetWidth(3)
    c.hammer = PR.HammerMark(c, 11)                    -- a worn item: the repair hammer (Badges.lua)
    c.hammer:SetAlpha(0)
    c.arrow = c:CreateTexture(nil, "OVERLAY", nil, 2)
    c.arrow:SetSize(9, 9)
    c.arrow:SetPoint("TOPLEFT", c, "TOPLEFT", 0, 0)
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("bags-greenarrow") then
        c.arrow:SetAtlas("bags-greenarrow")
    else
        c.arrow:SetTexture("Interface\\AddOns\\Pawn\\Textures\\UpgradeArrow")
    end
    c.slot, c.side = slot, SLOT_SIDE[slot]          -- its side: left, right or bottom (the weapons)
    c.idx = FOLD.slotIndex[slot]                    -- its place on its side, from the top (the weapons: from the left)
    return c
end
-- The doll at slots of s (Holger, 20 Dec 2026: 37, 31, 27, 24, 22 by the party's size, 14 squeezed; PartyLayout.lua),
-- in a content box box wide: the gap between two slots, the weapons' top and the doll's height
function FOLD.SlotGap(s) return math.max(SLOT_GAP, math.floor(SLOT_GAP * s / SLOT + 0.5)) end
function FOLD.DollH(s) return 8 * (s + FOLD.SlotGap(s)) + 6 + s end
-- Every slot, the crest and the figure at the doll's slot size and width as drawn (col.drawSlot, col.drawBox: they glide
-- when the party or the focus changes)
function FOLD.ApplyDoll(col)
    local d, s = col.doll, col.drawSlot or SLOT
    local box = col.drawBox or DOLL_W
    local g = FOLD.SlotGap(s)
    local wy = 8 * (s + g) + 6
    d:SetSize(box, wy + s)
    local cr = math.floor(CREST * s / SLOT + 0.5)
    d.crest:SetSize(cr, cr)
    d.crest:ClearAllPoints()
    d.crest:SetPoint("CENTER", d, "TOP", 0, -(8 * (s + g)) / 2)
    d.figure:SetSize(math.max(1, box - 2 * (s + 6)), 8 * (s + g))
    local ring = math.floor(64 * s / 37 + 0.5)
    local dash = math.max(2, math.floor(DASH * s / SLOT + 0.5))
    for _, c in pairs(d.slots) do
        local i = c.idx
        local x, y
        if c.side == "left" then x, y = 0, (i - 1) * (s + g)
        elseif c.side == "right" then x, y = box - s, (i - 1) * (s + g)
        else x, y = math.floor((box - (3 * s + 2 * 7)) / 2) + (i - 1) * (s + 7), wy end
        c:SetSize(s, s)
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", d, "TOPLEFT", x, -y)
        c.ring:SetSize(ring, ring)
        c.track:SetSize(3, s)
        local k = 0
        for side = 1, 4 do
            for _, at in ipairs(DASHES) do
                k = k + 1
                local t, a = c.dashes[k], math.floor(at * s / SLOT + 0.5)
                t:ClearAllPoints()
                if side <= 2 then
                    t:SetSize(dash, 1)
                    t:SetPoint(side == 1 and "TOPLEFT" or "BOTTOMLEFT", c, side == 1 and "TOPLEFT" or "BOTTOMLEFT", a, 0)
                else
                    t:SetSize(1, dash)
                    t:SetPoint(side == 3 and "TOPLEFT" or "TOPRIGHT", c, side == 3 and "TOPLEFT" or "TOPRIGHT", 0, -a)
                end
            end
        end
    end
end
local function Doll(col)
    local d = CreateFrame("Frame", nil, col.frame)
    d:SetSize(DOLL_W, DOLL_H)
    d.crest = d:CreateTexture(nil, "ARTWORK")
    d.crest:SetSize(CREST, CREST)
    d.crest:SetPoint("CENTER", d, "TOP", 0, -(8 * (SLOT + SLOT_GAP)) / 2)
    d.figure = CreateFrame("PlayerModel", nil, d)
    d.figure:SetSize(DOLL_W - 2 * (SLOT + 6), 8 * (SLOT + SLOT_GAP))
    d.figure:SetPoint("TOP", d, "TOP", 0, 0)
    d.figure:SetFrameLevel(d:GetFrameLevel() + 1)
    d.figure:Hide()
    d.slots = {}
    for _, slot in ipairs(PR.EQUIPMENT_SLOTS) do
        d.slots[slot] = Slot(d, slot)
        d.slots[slot].who, d.slots[slot].col = col.who, col
    end
    return d
end

---------------------------------------------------------------------------
-- A column: its cells, one column per player (keyed by GUID: a column re-sorted to another place is the same column,
-- never another player's cells), and what it shows (copied from the details panel's model, which is one pooled table)
---------------------------------------------------------------------------
local columns = {}             -- the columns shown, in the order of the party frames
f.columns = columns
local function Who(col) return function() return (col.name or "a player") .. "'s " end end
-- Durability & Fit's cells: their rows' keys and icons (the game's repair hammer, a chest)
local EQUIP_KEY = { "Durability", "Fit" }
local EQUIP_ICON = { "Interface\\Icons\\Trade_BlackSmithing", "Interface\\Icons\\INV_Chest_Chain" }
local QuestLine, ReleaseLine, OtherCell, ReleaseOther
local LISTS = { "turnedIn", "ready", "open" }              -- the player's own quest lists (the questList row)
local SECTIONS = { "turnedIn", "ready", "open", "noton" }  -- and the quests the party is on that the player isn't
local function NewColumn()
    local col = { rows = {}, cells = {}, quests = {}, lines = { turnedIn = {}, ready = {}, open = {}, noton = {} },
                  sections = {}, moved = {}, others = {}, drawnCells = {}, kc = {}, byQuest = {} }
    col.who = Who(col)
    -- every widget of a column on one frame, so the column comes and goes as one (its alpha)
    col.frame = CreateFrame("Frame", nil, f.cellLayer)
    col.frame:SetAllPoints()
    local cf = col.frame
    local function Mark(c) c.who, c.col = col.who, col; return c end
    col.name = nil
    -- header A (Header.lua): its one hover (Holger's pick C, 11 Dec 2026) is a cell of the column, as every other
    col.hd = PR.NewHeader(cf, "small", function(name, click)
        if click then return Mark(InviteCell(" " .. name, cf, click)) end
        return Mark(Cell(" " .. name, 10, 10, cf))
    end)
    col.head = { col.hd.hover, col.hd.invite }
    -- the header's focus click (Holger, 20 Dec 2026, focus A): lit under the pointer, pressed 1 down (FOLD.HeadLight)
    local hv = col.hd.hover
    hv:HookScript("OnEnter", function() FOLD.HeadLight(col, true) end)
    hv:HookScript("OnLeave", function() FOLD.HeadLight(col, false); FOLD.Press(col, false) end)
    hv:HookScript("OnMouseDown", function(_, button) FOLD.Press(col, button == "LeftButton") end)
    hv:HookScript("OnMouseUp", function() FOLD.Press(col, false) end)
    local third = GRID.third
    col.addons = Mark(BarCell("AddOns bar", third, cf))
    col.addons.band = "system"
    col.fps = Mark(BarCell("Framerate bar", third, cf))
    col.ms = Mark(BarCell("Network bar", third, cf))
    col.fps.band, col.ms.band = "system", "system"
    col.unspent = Mark(BarCell("Unspent talent points bar", third, cf))
    col.unspent.click = function(g) PR.ToggleTalentWindow(f, g) end
    col.unspent.selected = function(g) return PR.TalentWindowShows(f, g) end
    col.spells = Mark(BarCell("Spells to learn bar", third, cf))
    col.weapons = Mark(BarCell("Weapon skills bar", third, cf))
    col.unspent.band, col.spells.band, col.weapons.band = "talents", "talents", "talents"
    col.bags = Mark(BarCell("Bags bar", GRID.box, cf))
    col.bags.band = "bags"
    -- the party panel's bag window: the normal bags, then a section per special bag type (BagWindow.lua)
    col.bags.click = function(g) PR.ToggleBagWindow(PR.BAG_WINDOW_ALL, f, g) end
    col.bags.selected = function(g) return PR.BagWindowShows(PR.BAG_WINDOW_ALL, f, g) end
    -- each cell's place in the content box: a third, a half or the whole box (FOLD.Part)
    col.addons.at, col.fps.at, col.ms.at = FOLD.T1, FOLD.T2, FOLD.T3
    col.unspent.at, col.spells.at, col.weapons.at = FOLD.T1, FOLD.T2, FOLD.T3
    col.bags.at = FOLD.BOX
    col.food = {}
    for k, key in ipairs({ "Buff food", "Drinks", "Healing potions", "Mana potions" }) do
        local c = Mark(BarIcon(BarCell(key .. " bar", GRID.halfBar, cf)))
        c.band = k <= 2 and "food" or "potions"
        c.at = k % 2 == 1 and FOLD.H1 or FOLD.H2
        col.food[k] = c
    end
    -- Others: the class reagent and pet food, each its own cell (keyed by its row's key), in the first free place;
    -- the details panel's grey words for a player with neither ("No class reagent", "Soul Shards from level 18")
    col.otherNone = WordCell(cf)
    col.otherNone.band = "others"
    col.otherList = Motion.List(f, "", function() return OtherCell(col) end, ReleaseOther)
    -- Durability & Fit (Holger, 9 Dec 2026): two cells like Food & Drinks, a hammer and a chest icon in the bars
    col.equip = {}
    for k, key in ipairs(EQUIP_KEY) do
        local c = Mark(BarIcon(BarCell(key .. " bar", GRID.halfBar, cf)))
        c.icon:SetTexture(EQUIP_ICON[k])
        c.band = "equip"
        c.at = k == 1 and FOLD.H1 or FOLD.H2
        col.equip[k] = c
    end
    col.doll = Doll(col)
    col.doll.band = "doll"
    -- the cell each lamp stands for (Others: the worst of the Others drawn, DrawColumn)
    col.src = { AddOns = col.addons, Framerate = col.fps, Network = col.ms, ["Unspent talent points"] = col.unspent,
                ["Spells to learn"] = col.spells, ["Weapon skills"] = col.weapons, Bags = col.bags,
                ["Buff food"] = col.food[1], Drinks = col.food[2], ["Healing potions"] = col.food[3],
                ["Mana potions"] = col.food[4], Durability = col.equip[1], Fit = col.equip[2] }
    col.lamps, col.lit = {}, {}
    for cat, keys in pairs(FOLD.lamps) do
        col.lit[cat] = {}
        for _, key in ipairs(keys) do
            local l = Mark(FOLD.Lamp(key, cf))
            l.cat, l.column = cat, col
            col.lamps[#col.lamps + 1] = l
            col.lamps[key] = l
        end
    end
    -- the folded Quests: one lamp, the quest log's fill (FOLD.LogLamp)
    col.qlamp = Mark(FOLD.LogLamp(cf))
    col.qlamp.cat, col.qlamp.column = "quests", col
    col.numWord = WordCell(cf)          -- the folded Quests row's "Checking..."
    -- an offline player's skeleton (Holger, 20 Dec 2026): a dotted outline in the place of each cell, of Others and of
    -- every quest section together (FOLD.Skel)
    col.otherSkel = FOLD.Skel(cf)
    col.otherSkel.at, col.otherSkel.band = FOLD.BOX, "others"
    col.questSkel = FOLD.Skel(cf)
    col.questSkel.cat, col.questSkel.column = "quests", col
    col.questSkel.Inner = function(s) FOLD.ApplyDots(s, s:GetWidth(), s:GetHeight()) end
    col.fixedCells = { col.addons, col.fps, col.ms, col.unspent, col.spells, col.weapons, col.bags, col.food[1],
                       col.food[2], col.food[3], col.food[4] }
    col.status = {}            -- a quest section's "Checking..." or "None"
    for _, sec in ipairs(SECTIONS) do
        col.status[sec] = WordCell(cf)
        col.status[sec].band = sec
    end
    -- the quest lines, keyed by quest ID: a quest that changes section keeps its line
    col.questLines = Motion.List(f, "", function() return QuestLine(col) end, ReleaseLine, "enter", "leave")
    return col
end

-- A key of a column's motion: its player's GUID and what it moves ("<GUID>:Bags"); made once per player, and every one
-- forgotten when the column is released (a column handed to another player starts from nothing)
local function Key(col, name)
    local k = col.kc[name]
    if not k then k = col.motionKey .. ":" .. name; col.kc[name] = k end
    return k
end

-- A lamp or a quest number at its place as drawn: its column's x plus its own, below its category's line (it grows out
-- of the cell it stands for when its category folds, and back into it when it opens)
function FOLD.ApplyPlace(l)
    l:ClearAllPoints()
    l:SetPoint("TOPLEFT", BAND[l.cat].frame, "TOPLEFT", (l.column.drawX or 0) + (l.dx or 0), -(l.dy or 0))
end
function FOLD.ApplyX(l, v) l.dx = v; FOLD.ApplyPlace(l) end
function FOLD.ApplyY(l, v) l.dy = v; FOLD.ApplyPlace(l) end
function FOLD.ApplyW(l, v) l:SetWidth(v); if l.Inner then l.Inner(l) end end
function FOLD.ApplyH(l, v) l:SetHeight(v); if l.Inner then l.Inner(l) end end
function FOLD.ApplyRed(l, v) l.r = v; l.fill:SetColorTexture(l.r, l.g or 0, l.b or 0, 1) end
function FOLD.ApplyGreen(l, v) l.g = v; l.fill:SetColorTexture(l.r or 0, l.g, l.b or 0, 1) end
function FOLD.ApplyBlue(l, v) l.b = v; l.fill:SetColorTexture(l.r or 0, l.g or 0, l.b, 1) end

-- A widget at x (the column's left edge as drawn) plus dx in a band
-- dy: its top below the band's top; nil: centred on the band (every row's cells and keys, so the text sits in the middle
-- of its row whatever the tallest cell of the row is); drop: words, GRID.drop lower, on their letters
local function ApplyAt(c, band, x, dx, dy, drop)
    c.dx = dx                                -- its place in the column (a lamp grows out of it)
    c:ClearAllPoints()
    if dy then c:SetPoint("TOPLEFT", BAND[band].frame, "TOPLEFT", x + dx, -dy)
    else c:SetPoint("LEFT", BAND[band].frame, "LEFT", x + dx, drop and -GRID.drop or 0) end
end
-- A cell's words in the middle of the cell (its height is the tallest of the cell and its words), on their letters:
-- GRID.drop below the box's middle, where a bar's middle is
local function CenterWords(c, fs, h)
    fs:ClearAllPoints()   -- snap: the place of the words inside the cell, not a value that moves
    fs:SetPoint("TOPLEFT", c, "TOPLEFT", 0, -(math.floor((c:GetHeight() - h) / 2) + GRID.drop))   -- snap: same
end
-- A quest line at its place as drawn: its column's x, its y in the body (so a line that changes section flies)
local function ApplyQuestPlace(q)
    q:ClearAllPoints()
    q:SetPoint("TOPLEFT", f.body, "TOPLEFT", q.column.drawX or 0, -(q.drawY or 0))
end
local function ApplyQuestY(q, y) q.drawY = y; ApplyQuestPlace(q) end
-- A column at x as drawn: every widget of it follows
-- A cell at its place in its column's content box as drawn (box: its width as drawn), as wide as its part of it
function FOLD.ApplyCell(c, band, x, box)
    local dx, w = FOLD.Part(c.at, box)
    ApplyAt(c, band, x, dx)
    if c.w == w then return end
    c.w = w
    c:SetWidth(w)
    if c.bar then PR.ApplyBarWidth(c.bar, w) end
    if c.text then c.text:SetWidth(w) end
    local s = c.sides and c or c.skel
    if s then FOLD.ApplyDots(s, w, c:GetHeight()) end
end
local function ApplyColumnX(col, x)
    col.drawX = x
    local box = col.drawBox or GRID.box
    ApplyAt(col.hd.frame, "head", x, 0, col.pressY or 0)
    for _, c in ipairs(col.fixedCells) do FOLD.ApplyCell(c, c.band, x, box) end
    for _, c in ipairs(col.equip) do FOLD.ApplyCell(c, c.band, x, box) end
    ApplyAt(col.doll, "doll", x, 0, 2)
    -- (a quest section's word on the quest lines' baseline, 15 Dec 2026)
    for _, sec in ipairs(SECTIONS) do
        ApplyAt(col.status[sec], sec, x, 0, QUEST_Y + QUEST_TEXT_DOWN)
        col.status[sec]:SetWidth(box); col.status[sec].text:SetWidth(box)
    end
    for _, c in pairs(col.otherList.items) do if c.at then FOLD.ApplyCell(c, "others", x, box) end end
    ApplyAt(col.otherNone, "others", x, 0, nil, true)
    col.otherNone:SetWidth(box); col.otherNone.text:SetWidth(box)
    FOLD.ApplyCell(col.otherSkel, "others", x, box)
    for _, q in pairs(col.questLines.items) do ApplyQuestPlace(q) end
    for _, l in ipairs(col.lamps) do FOLD.ApplyPlace(l) end
    FOLD.ApplyPlace(col.qlamp)
    FOLD.ApplyPlace(col.questSkel)
    ApplyAt(col.numWord, "quests", x, 0, nil, true)
    col.numWord:SetWidth(box); col.numWord.text:SetWidth(box)
end
-- A header pressed (1 down while the button is held on a header that takes the focus click) or let go
function FOLD.Press(col, on)
    local y = (on and col.hd.hover.click ~= nil) and 1 or 0
    if (col.pressY or 0) == y then return end
    col.pressY = y
    if col.drawX then ApplyColumnX(col, col.drawX) end
end
-- The column's content box as drawn (it glides to its new width: PartyLayout.lua), every cell with it
function FOLD.ApplyBox(col, box)
    col.drawBox = box
    if col.drawX then ApplyColumnX(col, col.drawX) end
    FOLD.ApplyDoll(col)
end
function FOLD.ApplySlot(col, s) col.drawSlot = s; FOLD.ApplyDoll(col) end

-- A column at x (its content box's left edge), as wide as its size (col.geo, PartyLayout.lua): it glides there when
-- its place or size changes; true when either changed
local function PlaceColumn(col, x)
    local g = col.geo
    local moved = false
    if col.box ~= g.box then
        col.box, moved = g.box, true
        Motion.To(f, Key(col, "box"), "w", g.box, "layout", FOLD.ApplyBox, col)
    end
    if col.slot ~= g.slot then
        col.slot, moved = g.slot, true
        Motion.To(f, Key(col, "slot"), "h", g.slot, "layout", FOLD.ApplySlot, col)
    end
    if col.x ~= x then
        col.x, moved = x, true
        Motion.To(f, Key(col, "x"), "x", x, "layout", ApplyColumnX, col)
    end
    return moved
end

-- An Others cell: a bar with its icon in it, as Food & Drinks (Holger, 9 Dec 2026: the rebirth seeds aligned
-- like the ammo, the same component)
OtherCell = function(col)
    local c = BarIcon(BarCell("Others bar", GRID.halfBar, col.frame))
    c.who, c.col = col.who, col
    c.band = "others"
    return c
end
ReleaseOther = function(c)
    c:Hide()
    c.other, c.key, c.guid = nil, nil, nil
end

-- A quest line of a column: the text, the soft light while the pointer is on that quest anywhere (no tooltip: Holger,
-- 9 Dec 2026, "drop the hover overlays"), and the gold light of a quest that moved
local Point
local NO_TIP = function() return false end
local function PointEnter(self) if self.quest and not self.leaving then Point(self.quest) end end
local function PointLeave(self) if f.pointed == self.quest then Point(nil) end end
-- A click on a quest line (Holger, 11 Dec 2026): that quest in the quest panel beside this one (QuestPanel.lua), or the
-- panel closed when it already shows it
local function QuestClick(self, button)
    if button == "LeftButton" and self.quest and not self.leaving then
        PR.ToggleQuestPanel(self.quest)
    end
end
QuestLine = function(col)
    local q = TextCell("quest line", CELL_W, "GameFontHighlightSmall", "LEFT", col.frame)
    q.who, q.column = col.who, col
    q.text:ClearAllPoints()
    q.text:SetPoint("TOPLEFT", q, "TOPLEFT", 0, -QUEST_TEXT_DOWN)
    -- its own light in its text's colour, over the gold pointing light that lights the quest in every column
    PR.Mouse(q, { enter = PointEnter, leave = PointLeave, up = QuestClick, tip = NO_TIP, does = "opens",
                  light = "line", lightColor = function(self)
                      local c = self.color or WHITE
                      return c[1], c[2], c[3]
                  end,
                  clickable = function(self) return self.quest ~= nil end,
                  name = function(self) return (self.who and self.who() or "") .. "quest line" end })
    -- the quest the quest panel shows: a gold edge on its left and a light, in every column (not the pointing light,
    -- not the gold frame of a quest that moved)
    q.selLight = q:CreateTexture(nil, "BACKGROUND", nil, 1)
    q.selLight:SetColorTexture(1, 0.82, 0, 0.30)
    q.selLight:SetPoint("TOPLEFT", q, "TOPLEFT", -2, 0)
    q.selLight:SetPoint("BOTTOMRIGHT", q, "BOTTOMRIGHT", 2, 0)
    q.selLight:Hide()
    q.selEdge = q:CreateTexture(nil, "ARTWORK")
    q.selEdge:SetColorTexture(1, 0.82, 0, 1)
    q.selEdge:SetPoint("TOPLEFT", q.selLight, "TOPLEFT", 0, 0)
    q.selEdge:SetPoint("BOTTOMLEFT", q.selLight, "BOTTOMLEFT", 0, 0)
    q.selEdge:SetWidth(2)
    q.selEdge:Hide()
    q.pointLight = q:CreateTexture(nil, "BACKGROUND")
    q.pointLight:SetColorTexture(1, 0.82, 0, 0.16)
    -- the light is exactly the line's cell (the name 1 below its top, the font's descent below the letters), so two
    -- neighbours' lights meet and never overlap (Holger, 11 Dec 2026, after 10 Dec's light 2 above the top)
    q.pointLight:SetPoint("TOPLEFT", q, "TOPLEFT", -2, 0)
    q.pointLight:SetPoint("BOTTOMRIGHT", q, "BOTTOMRIGHT", 2, 0)
    q.pointLight:Hide()
    q.glow = CreateFrame("Frame", nil, q, BackdropTemplateMixin and "BackdropTemplate" or nil)
    if q.glow.SetBackdrop then
        q.glow:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        q.glow:SetBackdropColor(1, 0.82, 0, 0.18)
        q.glow:SetBackdropBorderColor(1, 0.82, 0, 1)
    end
    q.glow:SetPoint("TOPLEFT", q, "TOPLEFT", -2, 0)
    q.glow:SetPoint("BOTTOMRIGHT", q, "BOTTOMRIGHT", 2, 0)
    q.glow:Hide()
    -- a squeezed column's stub (Holger, 20 Dec 2026, flat): 3 high across the line's middle, a black edge round it
    q.stubEdge = q:CreateTexture(nil, "ARTWORK", nil, 1)
    q.stubEdge:SetColorTexture(0, 0, 0, 1)
    q.stubEdge:SetPoint("LEFT", q, "LEFT", -1, 0)
    q.stubEdge:SetPoint("RIGHT", q, "RIGHT", 1, 0)
    q.stubEdge:SetHeight(5)
    q.stub = q:CreateTexture(nil, "ARTWORK", nil, 2)
    q.stub:SetPoint("LEFT", q, "LEFT", 0, 0)
    q.stub:SetPoint("RIGHT", q, "RIGHT", 0, 0)
    q.stub:SetHeight(3)
    q.stub:Hide(); q.stubEdge:Hide()
    return q
end
ReleaseLine = function(q)
    q:Hide()
    q.glow:Hide()
    q.pointLight:Hide()
    q.selLight:Hide()
    q.selEdge:Hide()
    q.stub:Hide(); q.stubEdge:Hide(); q.text:Show()
    q.quest, q.lit, q.sec, q.leaving, q.drawY = nil, nil, nil, nil, nil
end

---------------------------------------------------------------------------
-- What a column shows, copied from the details panel's model
---------------------------------------------------------------------------
local pass = 0
local function Copy(col, key, e)
    local r = col.rows[key]
    if not r then r = {}; col.rows[key] = r end
    r.text, r.part, r.total, r.color, r.tcolor, r.tip, r.tail, r.tailColor = e[2], e[3], e[4], e[5], e[7], e[9], e[16], e[17]
    r.emptyColor = e[18]
    r.key, r.pass = key, pass
end
local function Snapshot(col, guid)
    pass = pass + 1
    local m = PR.DetailsPanelModel(guid)
    col.guid = guid
    if not m then col.gone = true; return end
    col.gone = false
    col.name, col.class = m.name, m.class
    col.sub1, col.zone, col.phrase, col.phraseTip = m.sub1, m.sub2, m.sub3, m.sub3Tip
    -- header A's model, copied (the details panel's is one pooled table)
    local hm = col.headModel or {}
    col.headModel = hm
    for k in pairs(hm) do hm[k] = nil end
    for k, v in pairs(m.head) do hm[k] = v end
    hm.barX, hm.barW, hm.barDrop, hm.titleDrop = nil, nil, nil, nil   -- the details panel's own places
    hm.top, hm.rowH = HEAD_TOP, col.rowH              -- the padding above the names; the party's tallest lines
    col.unit = m.unit
    col.figureUnit, col.figureGear = m.figureUnit, m.figureGear
    local state = PR.State(guid)
    col.state = state
    col.stateText = PR.HeaderStateText(guid)
    if state == "offline" then col.zone = nil end
    if state ~= "installed" then                       -- no AllSet, offline, not known yet: none of the three
        hm.xp, hm.hearth, hm.mail = nil, nil, nil
    end
    hm.zone, hm.stateText, hm.offline = col.zone, col.stateText, state == "offline"
    hm.invite = state == "missing"                     -- "No AllSet": the whisper invite's click (Header.lua)
    col.dollPass = nil
    for _, g in ipairs(m.groups) do
        for _, e in ipairs(g.rows) do
            if e[11] then
                col.dollPass = pass
                for _, c in ipairs(e[11]) do
                    local s = col.cells[c[1]]
                    if not s then s = {}; col.cells[c[1]] = s end
                    s.icon, s.border, s.text, s.textColor, s.dashed, s.empty = c[3], c[4], c[2], c[5], c[6], c[7]
                    s.tip, s.bar, s.barColor, s.upgrade, s.hammer = c[10], c[8], c[9], c[12], c[13]
                end
            elseif e[1] ~= "" then
                Copy(col, e[1], e)
            end
        end
    end
end
local function Row(col, key)
    local r = col.rows[key]
    return r and r.pass == pass and r or nil
end

---------------------------------------------------------------------------
-- Drawing a column
---------------------------------------------------------------------------
-- An empty word's alpha (its frame's: the text's own alpha is Motion.Text's while it flips): hidden once faded out
local function ApplyWordAlpha(r, a) r:SetAlpha(a); r:SetShown(a > 0) end
-- A word in place of a cell's values (Holger's pick A, 9 Dec 2026: "None" under an empty quest section, "None needed"
-- under Others, a quest section's "Checking..."): it fades in where it shows (dimmed when fine), and when what it stood
-- for comes it fades out, then hides; one hidden already stays hidden
-- off: its row folded away (it fades out, then hides; back when its category opens)
local function Word(w, key, text, c, off)
    if text then
        if not off then w:Show() end
        Say(w.text, key, text, "text", c)
        Motion.To(f, key, "alpha", off and 0 or 1, "fade", ApplyWordAlpha, w)
    else
        Motion.To(f, key, "alpha", 0, w:IsShown() and "fade" or "snap", ApplyWordAlpha, w)
    end
end
-- A cell at its alpha (its dimming), or folded away: it fades out, takes no mouse, and hides once out (c.folded: still
-- its column's row as drawn); back, it shows and fades in. noMouse: a frame that takes none (the paper doll)
-- (hidden only at the end of a fade out: one coming in starts from 0 too)
function FOLD.ApplyAlpha(r, a) r:SetAlpha(a); if a <= 0 and r.fadingOut then r:Hide() end end
function FOLD.Alpha(r, k, a)
    r.fadingOut = a <= 0
    Motion.To(f, k, "alpha", a, "fade", FOLD.ApplyAlpha, r)
end
local function Show(c, k, a, noMouse)
    -- a squeezed column (PartyLayout.lua) shows the lamp of a cell in its place (FOLD.PlaceLamps)
    local off = FOLD.Off(c.band) or (c.at ~= nil and c.col ~= nil and c.col.lampMode == true)
    c.folded = off or nil
    if not noMouse then c:EnableMouse(not off) end
    if not off then c:Show() end
    FOLD.Alpha(c, k, off and 0 or a)
end
function FOLD.Gone(c) c.folded, c.painted = nil, nil; c:Hide() end
-- A narrow cell's words: the short ones (PR.ShortText, in grey unless the row has a colour) when the details panel's
-- would wrap, the full ones kept for the cell's hover. Spells to learn without a grade (some to learn, none new: the
-- player's choice) in grey too, as the panel's other words without a judgement (Holger's pick A, 11 Dec 2026, design
-- review finding 9: Brakka's "1" the only white value in its row); still no grade
local UNGRADED_GREY = { ["Spells to learn"] = true }
local function Words1(c, r)
    local short = PR.ShortText(r.text)
    c.full = short and r.text or nil
    return short or r.text or "", r.tcolor or ((short or UNGRADED_GREY[r.key]) and STATE_GREY) or WHITE
end
-- A bar cell: its bar (in a narrow cell with the short words, PR.ShortText, the full ones kept for its hover), never
-- dimmed (Holger, 15 Dec 2026, calm-party-rows round 16: "Highlight problems" fades only words, a bar's track has its
-- light); empty: a row with words only drawn as an empty grey bar (a reagent no spell uses yet)
local function PaintBarCell(col, c, r, guid, wide, empty)
    if not r then FOLD.Gone(c); return 0 end
    local k = Key(col, r.key)
    c.full = nil
    if c.skel then c.skel:Hide() end
    if r.part or empty then
        c.bar:Show()
        local text = r.text or ""
        local short = not wide and PR.ShortText(text)
        if short then text, c.full = short, r.text end
        local color = r.part and r.color or PR.BAR_NEUTRAL
        local kind = PR.TextMotion(r.key, r.tip)
        PR.PaintBar(c.bar, text, r.part or 0, r.total or 1, color, r.tail, r.tailColor, f, k, kind)
        if c.text then c.text:Hide() end
        c:SetHeight(PR.BAR_H)                        -- snap: the hover's height, not drawn
        c.tip, c.guid, c.key = r.tip, guid, r.key
        c.painted, c.grade = true, color
        Show(c, k, 1)
        return PR.BAR_H
    end
    -- no bar: the row's words where the bar would be ("Checking...", "Unknown")
    c.bar:Hide()
    local words = Words(c)
    local text, color = r.text or "", r.tcolor or WHITE
    if not wide then text, color = Words1(c, r) end          -- Bags has the room for the details panel's words
    Say(words, Key(col, r.key .. " words"), text, PR.TextMotion(r.key, r.tip), color)
    words:Show()
    c:SetHeight(math.max(PR.BAR_H, H(words)))       -- snap: the hover's height, not drawn
    CenterWords(c, words, H(words))
    c.tip, c.guid, c.key = r.tip, guid, r.key
    c.painted, c.grade = true, r.tcolor
    Show(c, k, 1)
    return H(words)
end

-- An offline player's cell (Holger, 20 Dec 2026): its dotted outline in its place, nothing to hover
function FOLD.SkelCell(col, c, name)
    c.bar:Hide()
    if c.text then c.text:Hide() end
    c:SetHeight(PR.BAR_H)                            -- snap: the outline's height, a bar's
    FOLD.SkelOf(c):Show()
    c.tip, c.guid, c.painted, c.grade, c.full = nil, nil, nil, nil, nil
    Show(c, Key(col, "skeleton " .. name), 1)
    c:EnableMouse(false)
    return PR.BAR_H
end
local FOOD_ICON = { "Interface\\Icons\\INV_Misc_Food_15", "Interface\\Icons\\INV_Drink_07",
                    "Interface\\Icons\\INV_Potion_51", "Interface\\Icons\\INV_Potion_72" }
local FOOD_KEY = { "Buff food", "Drinks", "Healing potions", "Mana potions" }
local AMMO_ICON, PET_FOOD_ICON = "Interface\\Icons\\INV_Ammo_Arrow_02", "Interface\\Icons\\INV_Misc_Food_14"
local POISON_ICON = "Interface\\Icons\\Ability_Poisons"
local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local function OthersIcon(guid, key)
    if key == "Pet food" then return PET_FOOD_ICON end
    local def = PR.REAGENTS[PR.Get(guid, "game.classFile") or ""]
    if def and def.ammo then return AMMO_ICON end
    if def and def.poison then return POISON_ICON end
    local items = PR.Get(guid, "game.items")
    local it = def and def.counts and items and items[def.counts[1].item]
    return it and it.icon or UNKNOWN_ICON
end

-- The quest sections of one player (Holger, 9 Dec 2026: the details panel's quest overlay, its three lists, each by
-- level, the turned in too): Recently turned in, Ready to turn in, Open; then Not on, the quests the party is on
-- (PR.PartyQuests: at least two known players, more than half of them) that this player isn't. By level, then title
local function ByLevel(a, b)
    if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
    if a.title ~= b.title then return a.title < b.title end
    return a.id < b.id
end
local party                    -- PR.PartyQuests for the columns shown, once per redraw (Redraw)
-- A quest's title as a player who has it sees it (the game's quest log, game.questTitles)
local function TitleOf(id, c)
    for g in pairs(c.sections) do
        local titles = PR.Get(g, "game.questTitles")
        if titles and titles[id] then return titles[id] end
    end
    return "Quest " .. id
end
-- The quests a known player isn't on, as one text (a column is drawn again when it changes: another player's quest
-- log moves this one's Not on list)
local notOnIds = {}
local function NotOnStamp(guid)
    if not (party and party.known[guid]) then return "" end
    for k = #notOnIds, 1, -1 do notOnIds[k] = nil end
    for id, c in pairs(party.quests) do
        if PR.PartyNotOn(c, guid) then notOnIds[#notOnIds + 1] = id end
    end
    table.sort(notOnIds)
    return table.concat(notOnIds, ",")
end
-- Whether any player in the panel (guids) misses a quest the party is on: the Not on row shows only then
local function NotOnShown(guids)
    if not party then return false end
    for _, guid in ipairs(guids) do
        if party.known[guid] then
            for _, c in pairs(party.quests) do
                if PR.PartyNotOn(c, guid) then return true end
            end
        end
    end
    return false
end
local function QuestEntries(col, guid)
    local row = PR.Row(guid, "questList")
    for _, sec in ipairs(SECTIONS) do
        local out = col.quests[sec]
        if not out then out = {}; col.quests[sec] = out end
        for k = #out, 1, -1 do out[k] = nil end
    end
    local byQuest = col.byQuest
    for id in pairs(byQuest) do byQuest[id] = nil end
    if not (type(row) == "table" and row.known) then
        return row and PR.NOT_GIVEN or (PR.ROW_STATUS[PR.RowStatus(guid, "questList")] or "Unknown")
    end
    local titles = PR.Get(guid, "game.questTitles")
    col.qpool = col.qpool or {}
    local n = 0
    local function Entry(id, level, at, sec, title)
        -- A chain's steps share one title and level ("Call of Fire" turned in twice): one line per section, the first
        -- (for turned in, the latest) standing for them (Holger, 11 Dec 2026)
        for _, o in ipairs(col.quests[sec]) do
            if o.title == title and o.level == level then
                byQuest[id] = byQuest[id] or o
                return
            end
        end
        n = n + 1
        local e = col.qpool[n]
        if not e then e = {}; col.qpool[n] = e end
        local c = party and party.quests[id]
        e.id, e.level, e.at, e.sec, e.title = id, level, at, sec, title
        e.dungeon = c and c.dungeon ~= nil or false
        byQuest[id] = byQuest[id] or e
        local out = col.quests[sec]
        out[#out + 1] = e
    end
    for _, sec in ipairs(LISTS) do
        for _, q in ipairs(row[sec]) do
            -- Recently turned in: the last 24 hours (PR.QuestRecent); a quest the ticked filters hide in no section
            local c = party and party.quests[q.id]
            if (sec ~= "turnedIn" or PR.QuestRecent(q.at)) and not (c and c.hidden) then
                Entry(q.id, q.level, q.at, sec, titles and titles[q.id] or ("Quest " .. q.id))
            end
        end
    end
    if party and party.known[guid] then
        for id, c in pairs(party.quests) do
            if PR.PartyNotOn(c, guid) then Entry(id, c.level, nil, "noton", TitleOf(id, c)) end
        end
    end
    for _, sec in ipairs(SECTIONS) do table.sort(col.quests[sec], ByLevel) end
    return nil
end

-- A quest's line: "[18] The Coastal Menace", a dungeon quest's "[18D] Red Silk Bandanas" (Holger, 20 Dec 2026)
local lineText = {}
local function LineText(e)
    local d = e.dungeon and "D" or ""
    local k = (e.level or -1) .. d .. ":" .. e.title
    local t = lineText[k]
    if not t then t = (e.level and ("[" .. e.level .. d .. "] ") or "") .. e.title; lineText[k] = t end
    return t
end

-- An offline player's slot: dashed, empty, nothing to hover (the skeleton)
FOLD.skelSlot = { 0.30, 0.29, 0.27 }
function FOLD.SkelSlot(c)
    c.icon:SetTexture(nil)
    c.quality:Hide(); c.track:Hide(); c.fill:Hide(); c.arrow:Hide(); c.ring:Hide()
    local g = FOLD.skelSlot
    for _, t in ipairs(c.dashes) do t:SetColorTexture(g[1], g[2], g[3]); t:Show() end   -- snap: an outline, no value
    c.corner:SetText("")                              -- snap: an outline has no words
    c.hammer:SetAlpha(0)                              -- snap: nor a hammer
    c.tip, c.guid, c.barFill, c.barColor = nil, nil, nil, nil
    c:SetAlpha(1)                                     -- snap: not dimmed, nothing in it is fine
    c:Show()
end
-- A paper doll slot's bar up its inner side, as drawn
local function ApplySlotFill(c, h) c.fill:SetHeight(h) end
local function ApplyHammer(c, a) c.hammer:SetAlpha(a) end

-- The folded rows (Holger, 13 Dec 2026, party-collapse round 4). A lamp's grade: its value's (the cell's own colour is
-- the grades'), none for dark grey
FOLD.grades = { "bad", "warn", "good" }
function FOLD.Grade(c)
    for _, g in ipairs(FOLD.grades) do
        if c ~= nil and (c == PR.GRADE_BAR[g] or c == PR.GRADE_TEXT[g]) then return g end
    end
    return nil
end
FOLD.rank = { bad = 1, warn = 2, good = 3 }
-- A lamp's colour (Holger, 15 Dec 2026, calm-party-rows L-A): lit, its bar's colour, only when yellow or red; a green
-- lamp unlit, the dimmed green of a green bar's track (PR.BarTrack at PR.BAR_UNLIT); no grade, the dark grey
function FOLD.Color(grade)
    if grade == "good" then
        FOLD.unlit = FOLD.unlit or PR.BarTrack(PR.GRADE_BAR.good, PR.BAR_UNLIT)
        return FOLD.unlit
    end
    return grade and PR.GRADE_BAR[grade] or FOLD.none
end
-- Each category's lamps of a column: one per value its open rows show (no Drinks or Mana potions without mana, no Others
-- without a class reagent or pet food), standing for that cell (its hover, its click); Others for the worst of its
-- cells. Their places and alphas: PlaceLamps (Layout), which knows where the cells are
function FOLD.Lamps(col, content, guid)
    for cat, keys in pairs(FOLD.lamps) do
        local lit = col.lit[cat]
        for k = #lit, 1, -1 do lit[k] = nil end
        if content then
            for _, key in ipairs(keys) do
                local src = col.src[key]
                if key == "Others" then
                    src = nil
                    for _, c in ipairs(col.others) do
                        local g = FOLD.Grade(c.grade)
                        if not src or (FOLD.rank[g] or 4) < (FOLD.rank[FOLD.Grade(src.grade)] or 4) then src = c end
                    end
                end
                if src and src.painted then
                    local l = col.lamps[key]
                    lit[#lit + 1] = l
                    l.src, l.guid, l.key, l.tip = src, guid, src.key, src.tip
                    l.other, l.otherText, l.otherColor = src.other, src.otherText, src.otherColor
                    l.click, l.selected = src.click, src.selected
                    l.grade = FOLD.Grade(src.grade)
                    local c = FOLD.Color(l.grade)
                    local lk = Key(col, key .. " lamp")
                    Motion.To(f, lk, "red", c[1], "color", FOLD.ApplyRed, l)
                    Motion.To(f, lk, "green", c[2], "color", FOLD.ApplyGreen, l)
                    Motion.To(f, lk, "blue", c[3], "color", FOLD.ApplyBlue, l)
                end
            end
        end
    end
    for _, l in ipairs(col.lamps) do
        local on = false
        for _, x in ipairs(col.lit[l.cat]) do if x == l then on = true end end
        if not on then l.src, l.guid, l.tip, l.other, l.click, l.selected = nil, nil, nil, nil, nil, nil end
    end
end
-- The folded Quests' lamp of a column (Holger, 20 Dec 2026): the quest log's shares, ready and the rest of the log,
-- gliding as a bar's; "Checking..." across the column while the quests row is on its way
PR.PARTY_FOLD_ROWS = { "Lamp", "Quest log lamp" }   -- their kinds of motion (PR.ROW_MOTION)
function FOLD.LogFill(col, content, why, guid)
    local l = col.qlamp
    local r = content and Row(col, "Quest log") or nil
    local known = r ~= nil and r.part ~= nil
    if known then
        local total = (r.total and r.total > 0) and r.total or 1
        local k, kind = Key(col, PR.PARTY_FOLD_ROWS[2]), PR.RowMotion(PR.PARTY_FOLD_ROWS[2])
        Motion.To(f, k, "fill", r.part / total, kind, FOLD.ApplyReady, l)
        Motion.To(f, k, "tail", (r.tail or 0) / total, kind, FOLD.ApplyOpen, l)
        l.guid, l.key, l.tip = guid, r.key, r.tip
    else
        l.guid, l.tip = nil, nil
    end
    col.logShown = known
    local word = col.guid and content and not known and (r and r.text or why or "Unknown") or nil
    Word(col.numWord, Key(col, "quest count status"), word, STATE_GREY, not folded.quests)
end
-- A quest line as a squeezed column's stub (c: its quest's colour; false: the line's words)
function FOLD.Stub(q, c)
    q.text:SetShown(not c)
    q.stub:SetShown(c and true or false)
    q.stubEdge:SetShown(c and true or false)
    if c then q.stub:SetColorTexture(c[1] * 0.55, c[2] * 0.55, c[3] * 0.55, 1) end   -- snap: the stub's colour, its quest's
end

-- One column, drawn from what Snapshot copied; returns the heights its cells need in each band
local need = {}
local function DrawColumn(col, now)
    local guid = col.guid
    for k in pairs(need) do need[k] = nil end
    local function Need(band, h) if h > (need[band] or 0) then need[band] = h end end
    -- header A (Header.lua), through Motion: the level counts, the bar glides
    local hdr = col.hd
    for _, c in ipairs(col.head) do c.guid = guid end
    hdr.frame:Show()
    local geo = col.geo
    FOLD.HeadModel(col)
    Need("head", hdr.Draw(col.headModel, f, Key(col, "head "), geo.box))

    local content = not col.stateText
    col.content = content
    col.lampMode = geo.lamp and content           -- squeezed: lamps in the cells' places (FOLD.PlaceLamps)
    -- offline: the skeleton (Holger, 20 Dec 2026), every cell's dotted outline in its place
    local skel = geo.offline and col.state == "offline"
    local function Shown(c)
        if content then return true end
        if skel then FOLD.SkelCell(col, c, c.at[1] .. c.at[#c.at] .. c.band)
        else FOLD.Gone(c); if c.skel then c.skel:Hide() end end
        return false
    end
    -- System
    if Shown(col.addons) then Need("system", PaintBarCell(col, col.addons, Row(col, "AddOns"), guid)) end
    if Shown(col.fps) then Need("system", PaintBarCell(col, col.fps, Row(col, "Framerate"), guid)) end
    if Shown(col.ms) then Need("system", PaintBarCell(col, col.ms, Row(col, "Network"), guid)) end
    -- Talents: Unspent talent points opens the talent window
    if Shown(col.unspent) then
        Need("talents", PaintBarCell(col, col.unspent, Row(col, "Unspent talent points"), guid))
    end
    if Shown(col.spells) then Need("talents", PaintBarCell(col, col.spells, Row(col, "Spells to learn"), guid)) end
    if Shown(col.weapons) then Need("talents", PaintBarCell(col, col.weapons, Row(col, "Weapon skills"), guid)) end
    -- Bags: the bar opens the bag window
    if Shown(col.bags) then
        Need("bags", PaintBarCell(col, col.bags, Row(col, "Bags"), guid, true))
    end
    -- Food & Drinks, Potions: an icon in each bar
    for k, c in ipairs(col.food) do
        if Shown(c) then
            local r = Row(col, FOOD_KEY[k])
            local h = PaintBarCell(col, c, r, guid)
            if r then
                c.icon:SetTexture(FOOD_ICON[k])
                Need(k <= 2 and "food" or "potions", h)
            end
        end
    end
    -- Others: the class reagent, pet food, each a bar with its icon, as Food & Drinks; a reagent no spell uses yet an
    -- empty grey bar with its words and icon across the whole row ("Ankh with Reincarnation"); grey words alone in
    -- place of them for a player with neither ("No class reagent", "Soul Shards from level 18": PR.OTHERS_WORDS)
    local nOther = 0
    local others = col.others
    for k = #others, 1, -1 do others[k] = nil end
    local othersWord
    col.otherList:Begin()
    if content then
        local def = PR.REAGENTS[PR.Get(guid, "game.classFile") or ""]
        for _, key in ipairs({ def and def.label or "Others", "Pet food" }) do
            local r = Row(col, key)
            if r and PR.OTHERS_WORDS[r.text or ""] then othersWord = r.text
            elseif r and nOther < 2 then
                nOther = nOther + 1
                local c = col.otherList:Use(key)
                others[nOther] = c
                local notYet = not r.part and r.tcolor == PR.WORDS_GREY
                -- a not-yet reagent's whole row, else its half (a pooled cell's new place)
                c.at = notYet and FOLD.BOX or (nOther == 1 and FOLD.H1 or FOLD.H2)
                FOLD.ApplyCell(c, "others", col.drawX or col.x, col.drawBox or geo.box)
                local tc = r.tcolor or (r.part and r.color) or WHITE
                if r.part then tc = r.color == PR.GRADE_BAR.good and PR.GRADE_TEXT.good
                    or r.color == PR.GRADE_BAR.bad and PR.GRADE_TEXT.bad
                    or r.color == PR.GRADE_BAR.warn and PR.GRADE_TEXT.warn or WHITE end
                local h = PaintBarCell(col, c, r, guid, notYet, notYet)
                c.icon:SetTexture(OthersIcon(guid, key))
                -- its hover is the Others tooltip (PR.OthersTooltip), not the row's short words
                c.full, c.tip = nil, nil
                c.guid, c.other, c.otherText, c.otherColor, c.key = guid, key, r.text, tc ~= WHITE and tc or nil, key
                Need("others", h)
            end
        end
    end
    col.otherList:End()
    if nOther > 0 then othersWord = nil end
    -- squeezed: no words (the Others lamp stands in their place)
    Word(col.otherNone, Key(col, "Others none"), othersWord, PR.WORDS_GREY, FOLD.Off("others") or col.lampMode)
    if skel then
        col.otherSkel:Show()
        Show(col.otherSkel, Key(col, "skeleton others"), 1, true)
        Need("others", PR.BAR_H)
    else
        col.otherSkel:Hide()
    end
    if othersWord then Need("others", H(col.otherNone.text)) end
    -- the cells the tooltip checks compare with: the fixed ones, then the Others shown, then Durability and Fit
    local dc = col.drawnCells
    for k = #dc, 1, -1 do dc[k] = nil end
    for k, c in ipairs(col.fixedCells) do dc[k] = c end
    for _, c in ipairs(others) do dc[#dc + 1] = c end
    -- Durability & Fit, then the paper doll
    for k, c in ipairs(col.equip) do
        dc[#dc + 1] = c
        if Shown(c) then Need("equip", PaintBarCell(col, c, Row(col, EQUIP_KEY[k]), guid)) end
    end
    local d = col.doll
    if (content and col.dollPass == pass) or skel then
        -- the 3D figure only in a normal or focused column; a squeezed one, and an offline one, the crest (Holger, 20
        -- Dec 2026), the offline one's greyed: the medallion
        local unit = content and geo.figure and col.figureUnit
        local ch = d.figure
        if unit then
            if ch.guidShown ~= guid or ch.unitShown ~= unit or ch.gearShown ~= col.figureGear or not ch:IsShown() then
                PR.GameAPI.SetModelUnit(ch, unit)
                if ch.SetPortraitZoom then ch:SetPortraitZoom(0) end
                ch.guidShown, ch.unitShown, ch.gearShown = guid, unit, col.figureGear
            end
            ch:Show()
            d.crest:Hide()
        else
            -- the details panel's crest: the Class Trial ring when the game has it, else the class circle
            ch:Hide()
            local class = col.class
            local ring = class and ("ClassTrial-" .. class:sub(1, 1) .. class:sub(2):lower() .. "-Ring")
            local tc = CLASS_ICON_TCOORDS and class and CLASS_ICON_TCOORDS[class]
            if ring and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(ring) then
                if d.crest.atlas ~= ring then d.crest:SetAtlas(ring); d.crest.atlas = ring end
                d.crest:Show()
            else
                d.crest:SetTexture(CIRCLES); d.crest.atlas = nil
                if tc then d.crest:SetTexCoord(tc[1], tc[2], tc[3], tc[4]) end
                d.crest:SetShown(tc ~= nil)
            end
            d.crest:SetDesaturated(col.state == "offline")
        end
        local S = geo.slot
        for slot, c in pairs(d.slots) do
            local s = content and col.cells[slot]
            if skel then FOLD.SkelSlot(c)
            elseif s then
                c.ring:Show()
                local sk = Key(col, "slot " .. slot)
                c.icon:SetTexture(s.icon)
                c.icon:SetDesaturated(s.empty and true or false)
                c.icon:SetAlpha(s.empty and 0.35 or 1)             -- snap: an empty slot's icon, as the item changes
                local b = s.border
                c.quality:SetShown(b ~= nil and not s.dashed)
                if b then c.quality:SetVertexColor(b[1], b[2], b[3]) end
                for _, t in ipairs(c.dashes) do
                    if b then t:SetColorTexture(b[1], b[2], b[3]) end
                    t:SetShown(s.dashed and true or false)
                end
                Say(c.corner, sk, s.text or "", "text")
                local fill, fc = s.bar, s.barColor
                c.track:SetShown(fill ~= nil)
                if fill and fill > 0 and fc then
                    Motion.To(f, sk, "fill", S * math.min(fill, 1), "bar", ApplySlotFill, c)
                    c.fill:SetColorTexture(fc[1], fc[2], fc[3])
                    c.fill:Show()
                elseif fill == 0 and fc then
                    Motion.To(f, sk, "fill", S, "bar", ApplySlotFill, c)
                    c.fill:SetColorTexture(fc[1] * 0.45, fc[2] * 0.45, fc[3] * 0.45)
                    c.fill:Show()
                else
                    c.fill:Hide()
                end
                c.arrow:SetShown(s.upgrade and true or false)
                if s.hammer then PR.PaintHammer(c.hammer, s.hammer) end
                Motion.To(f, sk, "hammer", s.hammer and 1 or 0, "fade", ApplyHammer, c)
                c.tip, c.guid = s.tip, guid
                c.barFill, c.barColor = fill, fc
                -- dimmed: a green slot, and a slot with no bar
                Fade(c, sk, 1)
                c:Show()
            else
                c:Hide()
            end
        end
        -- folded away: the doll fades out and its slots take no mouse
        Show(d, Key(col, "doll"), 1, true)
        for _, c in pairs(d.slots) do c:EnableMouse(not d.folded and not skel) end
        Need("doll", FOLD.DollH(S) + 4)
    else
        FOLD.Gone(d)
        d.figure:Hide()
    end

    -- The quests: the entries, a section's status when the list isn't here
    local why = content and QuestEntries(col, guid) or nil
    local moved, sections = col.moved, col.sections
    local first = col.drewQuests == nil
    local lines = col.questLines
    lines:Begin()
    for _, sec in ipairs(SECTIONS) do
        local list = content and not why and col.quests[sec] or nil
        local y = 0
        local n = list and #list or 0
        local drawn = col.lines[sec]
        for k = #drawn, 1, -1 do drawn[k] = nil end
        for k = 1, n do
            local e = list[k]
            local q = lines:Use(e.id)
            drawn[k] = q
            local qk = q.motionKey
            -- a quest that comes while the panel shows the column fades in (its first alpha 0; the quests' dimming
            -- below gives it its target); one that turns round goes on from what it shows
            if not first and Motion.Target(f, qk, "alpha") == nil then Motion.To(f, qk, "alpha", 0, "enter", ApplyAlpha, q) end
            q.leaving = nil
            -- every quest in its difficulty's colour for this player (the details panel's), Not on and turned in too
            -- (Holger, 9 Dec 2026: "follow the other quests coloring"); turned in quests light grey (13 Dec 2026); white
            -- only for a level not known
            local c = PR.QUEST_COLOR[PR.QuestDifficulty(e.level, PR.Get(guid, "game.level")) or ""] or WHITE
            if sec == "turnedIn" then c = TURNED_IN_GREY end         -- Holger, 13 Dec 2026: turned in last, light grey
            -- a long title wraps at its column's width (Holger, 20 Dec 2026)
            if q.boxW ~= geo.box then
                q.boxW = geo.box
                q:SetWidth(geo.box)                                 -- snap: the column's width, the line's wrap
                q.text:SetWidth(geo.box)                            -- snap: the same
            end
            Say(q.text, qk, LineText(e), "text", c)
            q.color = c                                             -- its light's colour (Mouse.lua)
            q.guid, q.quest, q.sec = guid, e.id, sec
            -- a squeezed column: one stub per quest, a line high, in 55% of its colour (FOLD.Stub)
            FOLD.Stub(q, geo.lamp and c)
            local h = geo.lamp and GRID.unit or Steps(H(q.text)) * GRID.unit   -- whole steps of the grid
            q:SetHeight(h)                                          -- snap: the hover's height, not drawn
            q.dy = y + QUEST_Y                                      -- its place in its section (Layout: the band's)
            if not FOLD.Off(sec) then q:Show() end                       -- folded: QuestAlphas fades it out
            -- a quest that moved to another section while the panel was open: lit
            if not first and sections[e.id] and sections[e.id] ~= sec then moved[e.id] = now end
            y = y + h
        end
        -- "Checking..." (the first section) while the list is on its way, "None" under a section with no quest
        local status = col.status[sec]
        local word, wc
        if content and why then
            if sec == "ready" then word, wc = why, WHITE end
        elseif content and n == 0 and sec ~= "noton" then
            word, wc = NONE, STATE_GREY
        elseif content and n == 0 and f.notOnShown then
            word, wc = NOT_ON_NONE, STATE_GREY
        end
        Word(status, Key(col, sec .. " status"), word, wc, FOLD.Off(sec))
        if word then y = Steps(H(status.text)) * GRID.unit end
        Need(sec, y)
    end
    lines:End()
    -- a quest that went: fades out where it was, takes no mouse, and is released when its time is up (List:Step)
    for key, q in pairs(lines.items) do
        if lines:State(key) == "leaving" and not q.leaving then
            q.leaving, q.guid = true, nil
            q.glow:Hide(); q.lit = nil
            Fade(q, q.motionKey, 0, "leave")
        end
    end
    for id in pairs(sections) do sections[id] = nil end
    col.notOnStamp = content and NotOnStamp(guid) or ""
    if content and not why then
        for _, sec in ipairs(SECTIONS) do
            for _, e in ipairs(col.quests[sec]) do sections[e.id] = sections[e.id] or sec end
        end
        col.drewQuests = true
    end
    -- The folded rows: each category's lamps (the values shown, in their order), the Quests' lamp
    FOLD.Lamps(col, content, guid)
    FOLD.LogFill(col, content, why, guid)
    col.need = col.need or {}
    for band in pairs(col.need) do col.need[band] = 0 end
    for band, h in pairs(need) do col.need[band] = h end
end

---------------------------------------------------------------------------
-- Placing the bands, the headers' lines across the columns, the dimming and the pointing of quests
---------------------------------------------------------------------------
local nCols, nPlaced = 0, 0    -- the columns shown; and placed, with those that leave
-- The focus (Holger, 20 Dec 2026, focus A, refine/single-player-panel/task.md): in a group a click anywhere on a header
-- focuses that player (the setting partyFocus: "me" for you, else their GUID), a click on the focused one focuses no one
-- ("none"); a player offline or without AllSet takes no focus click. Saved once per account; PartyLayout.lua sizes the
-- columns by it.
function FOLD.Focusable(col)
    return nCols > 1 and col.guid ~= nil and col.state ~= "offline" and col.state ~= "missing"
end
function FOLD.FocusClick(guid)
    local now = PR.Setting("partyFocus")
    local mine = guid == PR.myGUID
    if (mine and now == "me") or now == guid then PR.SetSetting("partyFocus", "none")
    else PR.SetSetting("partyFocus", mine and "me" or guid) end
end
function FOLD.Focused(guid) return f.focused ~= nil and f.focused == guid end
-- The header lit: under the pointer while it takes the focus click, and while its column is in focus
function FOLD.HeadLight(col, pointed)
    if pointed ~= nil then col.pointed = pointed end
    local state = (col.pointed and col.hd.hover.click) and "point" or (col.focused and nCols > 1) and "focus" or nil
    if col.hd.lightState ~= state then PR.HeaderLight(col.hd, state) end
end
-- Alone (Holger, 20 Dec 2026, portrait A): your round portrait in the window's top left corner over the title bar (the
-- template's, else one of its own in a gold ring), the envelope on its edge while you have mail; in a group none
FOLD.PORTRAIT, FOLD.PORTRAIT_OUT = 62, 7
function FOLD.Portrait(col)
    local P = FOLD.port
    if not P then
        P = {}
        local own = f.window and (f.PortraitContainer and f.PortraitContainer.portrait or rawget(f, "portrait"))
        if own then P.tex = own
        else
            local S, O = FOLD.PORTRAIT, FOLD.PORTRAIT_OUT
            local function Round(sub, size)
                local t = f.titleLayer:CreateTexture(nil, "ARTWORK", nil, sub)
                t:SetSize(size, size)
                t:SetPoint("CENTER", f, "TOPLEFT", S / 2 - O, O - S / 2)
                local m = f.titleLayer:CreateMaskTexture()
                m:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
                m:SetAllPoints(t)
                t:AddMaskTexture(m)
                return t
            end
            P.ring = Round(1, FOLD.PORTRAIT)
            P.ring:SetColorTexture(0.62, 0.52, 0.30)
            P.tex = Round(2, FOLD.PORTRAIT - 6)
        end
        FOLD.port = P
    end
    local on = col ~= nil
    if f.window and f.portraitShown ~= on then
        if on and ButtonFrameTemplate_ShowPortrait then ButtonFrameTemplate_ShowPortrait(f)
        elseif not on and ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(f) end
    end
    P.tex:SetShown(on)
    if P.ring then P.ring:SetShown(on) end
    f.portraitShown = on
    if on and P.guid ~= col.guid and col.unit and PR.GameAPI.SetPortraitTexture then
        P.guid = col.guid
        PR.GameAPI.SetPortraitTexture(P.tex, col.unit)
    elseif not on then P.guid = nil end
end
-- What the header shows that the party panel decides: your gold pip in a group; alone, no envelope (Holger, 20 Dec 2026:
-- not needed on the window's portrait); the focus click and its light
function FOLD.HeadModel(col)
    local hm = col.headModel
    local group = nCols > 1
    hm.me = group and col.guid == PR.myGUID or nil
    hm.mail = nil                       -- no envelope in the party panel (Holger, 20 Dec 2026: not needed)
    local hv = col.hd.hover
    hv.click = FOLD.Focusable(col) and FOLD.FocusClick or nil
    hv.selected = group and FOLD.Focused or nil
    FOLD.HeadLight(col)
end
local bandTop = {}             -- each band's top, where it goes
local guids = {}               -- the players shown, in column order
-- A band at its top and its height as drawn (every cell in it follows)
local function ApplyBandY(b, y) b.frame:ClearAllPoints(); b.frame:SetPoint("TOPLEFT", f.body, "TOPLEFT", 0, -y) end
local function ApplyBandH(b, h) b.frame:SetHeight(h) end
-- The window as wide and as tall as drawn: the body and the categories' rules with it
local function ApplyWidth(_, w)
    f.body:SetWidth(w)
    f:SetWidth(w + 2 * PAD)
    for _, b in ipairs(BANDS) do
        if b.rule then FOLD.ApplyRule(b.rule, w - 2 * KEY_X) end
    end
end
-- A window taller than the room above its middle (a player in focus may make it taller than the screen: Holger's pick,
-- 20 Dec 2026) keeps its title bar on the screen: its top goes to the screen's top, it grows down
local function ApplyHeight(_, h)
    f.body:SetHeight(h)
    f:SetHeight(TOP + h + PAD)
    -- (kept to the screen only while it fits: the game would push a taller one up past the screen's top to keep its
    -- foot on it)
    local over = TOP + h + PAD > (UIParent:GetHeight() or 0)
    if f.overScreen ~= over then
        f.overScreen = over
        f:SetClampedToScreen(not over)
    end
    local left, bottom, _, tall = f:GetRect()
    local uLeft, uBottom, _, uTall = UIParent:GetRect()
    if left and uLeft and not PR.Secret(left) and bottom + tall > uBottom + uTall + 0.5 then
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", left - uLeft, 0)
    end
end
-- The template's darker inset from the experience bars' lowest pixel to the window's foot (the details panel does the
-- same, TreePanel.lua)
local function ApplyInset(_, top)
    if f.window and f.Inset then
        f.Inset:ClearAllPoints()
        f.Inset:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -top)
        f.Inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, 4)
    end
    f.insetTop = top
end

-- The headers' lines on one line across the columns (Holger, 9 Dec 2026: "align ... so that text wrap still makes for
-- proper alignment"): each line (the name, level and class, the zone, the phrase) as tall as the party's tallest of it
-- (Header.lua's rowH), so the level, the zone, the phrase and the experience bar line up however a name or a zone
-- wraps. A header is drawn again only when the party's tallest lines changed.
local LINES = { "name", "level", "zone", "phrase" }
local tallest = { name = 0, level = 0, zone = 0, phrase = 0 }
local function AlignHeads()
    for _, line in ipairs(LINES) do tallest[line] = 0 end
    for i = 1, nCols do
        local lh = columns[i].hd.lineH
        for _, line in ipairs(LINES) do
            if (lh[line] or 0) > tallest[line] then tallest[line] = lh[line] end
        end
    end
    for i = 1, nCols do
        local col = columns[i]
        local r = col.rowH
        if not r then r = {}; col.rowH = r end
        local same = true
        for _, line in ipairs(LINES) do
            if r[line] ~= tallest[line] then same = false; r[line] = tallest[line] end
        end
        if not same and col.headModel then
            col.headModel.rowH = r
            col.need = col.need or {}
            col.need.head = col.hd.Draw(col.headModel, f, Key(col, "head "), col.geo and col.geo.box or CELL_W)
        end
    end
end

-- A lamp's places (Holger's variant C): the column's 160 units shared by its n lamps, FOLD.gap apart, whole units, the
-- spare units to the first lamps; FOLD.h high, in the middle of the category's line
function FOLD.Place(i, n, box)
    -- in whole screen pixels, so the gaps between the lamps are the same on screen (3 units at 1.86 px a unit rounded to
    -- 5 or 6 px lamp by lamp; Holger, 15 Dec 2026: "the spaces between the lamps don't seem equal")
    local u = PixelUtil.GetPixelToUIUnitFactor() / f:GetEffectiveScale()      -- one pixel in units
    local gap
    box, gap = math.floor((box or GRID.box) / u + 0.5), math.floor(FOLD.gap / u + 0.5)
    local room = box - (n - 1) * gap
    local base = math.floor(room / n)
    local spare = room - base * n
    local x = (i - 1) * (base + gap) + math.min(i - 1, spare)
    return x * u, (base + (i <= spare and 1 or 0)) * u
end
-- One lamp (or quest number) to a place below its category's line: x, y, w, h, and its alpha
function FOLD.To(l, k, x, y, w, h, a)
    Motion.To(f, k, "x", x, "layout", FOLD.ApplyX, l)
    Motion.To(f, k, "y", y, "layout", FOLD.ApplyY, l)
    Motion.To(f, k, "w", w, "layout", FOLD.ApplyW, l)
    Motion.To(f, k, "h", h, "layout", FOLD.ApplyH, l)
    FOLD.Alpha(l, k, a)
end
-- Where a column's lamps and numbers go: folded, on their category's line, lit (a green lamp dimmed as its cell, the
-- numbers never) and taking the mouse; open, back into the cell each stands for (the first quest line's place for the
-- numbers), faded out, taking none. Once faded out they hide. Called by Layout, which knows where the rows are
function FOLD.PlaceLamps(col)
    local live = col.content and not col.leaving
    local box = col.geo and col.geo.box or GRID.box
    local squeezed = col.lampMode and live
    for cat, lit in pairs(col.lit) do
        local shut, top = folded[cat] == true, bandTop[cat]
        for i, l in ipairs(lit) do
            local k = Key(col, l.lamp .. " lamp")
            if shut and live then
                l:EnableMouse(true)
                l:Show()
                local x, w = FOLD.Place(i, #lit, box)
                FOLD.To(l, k, x, BAND[cat].above + FOLD.top, w, FOLD.h, 1)     -- a green lamp is unlit, not dimmed
            else
                -- open: in the cell it stands for, faded out; a squeezed column (Holger, 20 Dec 2026): lit there, in
                -- the place of the cell (Others: the whole row), FOLD.h high in the middle of its row
                local src = l.src
                local b = BAND[src.band]
                local x, w = FOLD.Part(l.lamp == "Others" and FOLD.BOX or src.at or FOLD.BOX, box)
                local h = squeezed and FOLD.h or src:GetHeight()
                l:EnableMouse(squeezed)
                if squeezed then l:Show() end
                FOLD.To(l, k, x, bandTop[src.band] - top + math.floor(((b.height or 0) - h) / 2), w, h, squeezed and 1 or 0)
            end
        end
    end
    for _, l in ipairs(col.lamps) do
        if not l.src then
            l:EnableMouse(false)
            FOLD.Alpha(l, Key(col, l.lamp .. " lamp"), 0)
        end
    end
    -- the folded Quests' one lamp across the column, on the category's line; open, in the first quest line's place
    local shut = folded.quests == true and live and col.logShown
    local q = col.qlamp
    q:EnableMouse(shut)
    if shut then q:Show() end
    local key = Key(col, "quest log lamp place")
    if shut then FOLD.To(q, key, 0, BAND.quests.above + FOLD.top, box, FOLD.h, 1)
    else FOLD.To(q, key, 0, bandTop.ready - bandTop.quests + QUEST_Y, box, LINE_H, 0) end
    -- an offline player's quests: one dotted outline over every quest section (the skeleton)
    local s = col.questSkel
    local skel = col.geo and col.geo.offline and col.state == "offline" and not col.leaving and not folded.quests
    local last = bandTop.equipment or bandTop.turnedIn
    local qh = math.max(LINE_H, last - bandTop.ready - 2 * QUEST_Y)
    if skel then s:Show() end
    FOLD.To(s, Key(col, "quest skeleton"), 0, bandTop.ready - bandTop.quests + QUEST_Y, box, qh, skel and 1 or 0)
end

local function Layout()
    local y = 0
    for _, b in ipairs(BANDS) do
        local h = 0
        for i = 1, nCols do
            local n = columns[i].need and columns[i].need[b.id] or 0
            if n > h then h = n end
        end
        -- the 12-unit grid (Holger's pick B, 11 Dec 2026): a quest section its lines' steps and one more (half above,
        -- half below); a key row its tallest cell's steps and one more (24, 36 with a two-line value); a category line
        -- two steps; the paper doll whole steps; the header (above System, where the grid starts) as tall as it is
        local U = GRID.unit
        if b.quests then h = math.max(h, U) + 2 * QUEST_Y
        elseif b.key then h = (Steps(math.max(h, H(b.label))) + 1) * U
        elseif b.cat then h = b.above + FOLD.row + (folded[b.fold] and 0 or FOLD.below)
        elseif b.doll then h = math.ceil(h / U) * U
        elseif b.head then h = math.max(h, 1) end
        -- Not on: no row while no player in the panel misses a quest the party is on; it closes, its key fades. A
        -- folded category's rows close the same way (their cells fade out, DrawColumn)
        if b.inFold then
            local shown = not folded[b.inFold] and (b.id ~= "noton" or f.notOnShown)
            if not shown then h = 0 end
            if b.label then Motion.To(f, b.motionKey, "alpha", shown and 1 or 0, "fade", ApplyWordAlpha, b.label) end
        end
        -- a folded category's arrow points right (its rule stays, its lamps on the header row above it)
        if b.fold then
            local shut = folded[b.fold] == true
            for i = 1, #FOLD.arrowRows do b.arrow.down[i]:SetShown(not shut); b.arrow.right[i]:SetShown(shut) end
        end
        bandTop[b.id] = y
        Motion.To(f, b.motionKey, "y", y, "layout", ApplyBandY, b)
        b.height = h
        Motion.To(f, b.motionKey, "h", h, "layout", ApplyBandH, b)
        y = y + h + (b.gapAfter or 0)
    end
    local w, h = COL0 + (f.placedW or nPlaced * COL_W), y
    Motion.To(f, "window", "w", w, "layout", ApplyWidth)
    for _, b in ipairs(BANDS) do          -- the rules on whole pixels again when the scale changed since they were set
        local r = b.rule
        if r and r.w and r.scale ~= r:GetEffectiveScale() then FOLD.ApplyRule(r, r.w) end
    end
    Motion.To(f, "window", "h", h, "layout", ApplyHeight)
    Motion.To(f, "window", "inset", TOP + BAND.head.height, "layout", ApplyInset)
    f.height = TOP + h + PAD
    -- the quest lines in their bands: a line whose band or place changed flies there
    for i = 1, nCols do
        for _, sec in ipairs(SECTIONS) do
            for _, q in ipairs(columns[i].lines[sec]) do
                Motion.To(f, q.motionKey, "y", bandTop[sec] + q.dy, "layout", ApplyQuestY, q)
            end
        end
        FOLD.PlaceLamps(columns[i])
    end
end

-- The quests' dimming (the rules', PR.PartyQuests: a quest every known player has in the same section is fine) and the
-- pointed quest (Holger's pick F, 9 Dec 2026): pointing at a quest lights it in every column, at full brightness (each
-- player's stage written on the Quests line went, Holger, 10 Dec 2026: "the text that appears on hover over a quest
-- is weird")
local function QuestAlphas()
    local pointed = f.pointed
    local selected = PR.QuestPanelShows()
    for i = 1, nCols do
        for _, sec in ipairs(SECTIONS) do
            for _, q in ipairs(columns[i].lines[sec]) do
                if q.quest then
                    local lit = selected ~= nil and selected == q.quest
                    -- Quests folded: every line fades out and takes no mouse (it hides once out)
                    local off = FOLD.Off(sec)
                    q:EnableMouse(not off)
                    FOLD.Alpha(q, q.motionKey, off and 0 or (1))
                    if pointed ~= nil and pointed == q.quest then q.pointLight:Show() else q.pointLight:Hide() end
                    q.selLight:SetShown(lit)
                    q.selEdge:SetShown(lit)
                end
            end
        end
    end
end
-- The pointer on a quest line (id), or off it (nil)
Point = function(id)
    if f.pointed == id then return end
    f.pointed = id
    QuestAlphas()
end

---------------------------------------------------------------------------
-- The window's look: twice a second, only what changed
---------------------------------------------------------------------------
-- The players in the order of the game's party frames (game.frameOrder, Roster.lua), you alone when solo
local order = {}
local function ByFrame(a, b)
    local x, y = PR.Get(a, "game.frameOrder") or 99, PR.Get(b, "game.frameOrder") or 99
    if x ~= y then return x < y end
    return a < b
end
local function Players()
    for k = #order, 1, -1 do order[k] = nil end
    for guid in PR.EachPlayer() do
        if PR.Get(guid, "game.unit") then order[#order + 1] = guid end
    end
    table.sort(order, ByFrame)
    for k = #order, MAX_COLUMNS + 1, -1 do order[k] = nil end
    return order
end

-- What a column shows changes with: the player's cache, their offline minutes, and their recent turn-ins (one leaves
-- Recently turned in 24 hours after it, with nothing else changing)
local function ColumnStamp(guid)
    local _, minutes = PR.OfflineText(guid)
    return (PR.PlayerStamp(guid) * 1000 + (minutes or 0)) * 8 + PR.RecentTurnIns(PR.Row(guid, "questList"))
end
f.redraws, f.columnDraws = 0, 0
local panel = {}
-- Every cell of a column that takes the mouse
local function EachCell(col, fn)
    for _, c in ipairs(col.head) do fn(c) end
    for _, c in ipairs(col.fixedCells) do fn(c) end
    for _, c in ipairs(col.equip) do fn(c) end
    for _, c in pairs(col.otherList.items) do fn(c) end
    for _, q in pairs(col.questLines.items) do fn(q) end
    for _, c in pairs(col.doll.slots) do fn(c) end
    for _, c in ipairs(col.lamps) do fn(c) end
    fn(col.qlamp)
end
local function NoMouse(c) c.guid = nil end
-- A click on a category's name: it folds, or opens, for every column; saved (partyFolded), the panel drawn again
function FOLD.Toggle(id)
    local saved, out = PR.Setting("partyFolded"), {}
    for _, k in ipairs(FOLD.ids) do
        local on = type(saved) == "table" and saved[k] == true
        if k == id then on = not on end
        if on then out[k] = true end
    end
    PR.SetSetting("partyFolded", next(out) and out or nil)
    f.Refresh()
end
-- A column whose player left: it empties (fades out, takes no mouse) in its place, then is released and the others
-- close up
local function LeaveColumn(col)
    col.leaving = true
    EachCell(col, NoMouse)
    Fade(col.frame, Key(col, "column"), 0, "leave")
end
-- A column released: hidden, its quest lines and Others released, its motion forgotten, back to the pool for the next
-- player
local function ReleaseColumn(col)
    for _, c in ipairs(col.head) do c:Hide() end
    col.hd.frame:Hide()
    col.rowH = nil
    for _, c in ipairs({ col.addons, col.fps, col.ms, col.unspent, col.spells, col.weapons, col.bags, col.doll }) do
        c:Hide()
    end
    for _, c in ipairs(col.food) do c:Hide() end
    for _, c in ipairs(col.equip) do c:Hide() end
    for _, c in ipairs(col.lamps) do c:Hide(); c:EnableMouse(false); c.src, c.guid = nil, nil end
    col.qlamp:Hide(); col.qlamp:EnableMouse(false); col.qlamp.guid = nil
    col.numWord:Hide()
    col.otherSkel:Hide(); col.questSkel:Hide()
    for _, c in ipairs(col.fixedCells) do if c.skel then c.skel:Hide() end end
    for _, c in ipairs(col.equip) do if c.skel then c.skel:Hide() end end
    col.geo, col.box, col.slot, col.drawBox, col.drawSlot, col.pressY = nil, nil, nil, nil, nil, nil
    for _, lit in pairs(col.lit) do for k = #lit, 1, -1 do lit[k] = nil end end
    col.logShown = nil
    col.questLines:Clear()
    col.notOnStamp = nil
    col.otherList:Clear()
    for _, sec in ipairs(SECTIONS) do
        for k = #col.lines[sec], 1, -1 do col.lines[sec][k] = nil end
        col.status[sec]:Hide()
    end
    col.otherNone:Hide()
    for k = #col.others, 1, -1 do col.others[k] = nil end
    for name, k in pairs(col.kc) do Motion.Forget(f, k); col.kc[name] = nil end
    col.guid, col.content, col.stamp, col.x, col.drewQuests = nil, nil, nil, nil, nil
    col.leaving, col.motionFor, col.at, col.drawX = nil, nil, nil, nil
    for id in pairs(col.moved) do col.moved[id] = nil end
    for id in pairs(col.sections) do col.sections[id] = nil end
end
local colList = Motion.List(f, "", NewColumn, ReleaseColumn, "enter", "leave")
f.columnList = colList
local placed, leavingCols = {}, {}
local function ByAt(a, b) return (a.at or 0) < (b.at or 0) end
local function Redraw(force)
    local list = Players()
    local tabsAt, settingsAt, requiredAt, count = PR.DetailsTabsStamp(), PR.settingsStamp, PR.requiredStamp, #list
    if tabsAt ~= panel[1] or settingsAt ~= panel[2] or requiredAt ~= panel[3] or count ~= panel[4] then force = true end
    panel[1], panel[2], panel[3], panel[4] = tabsAt, settingsAt, requiredAt, count
    local saved = PR.Setting("partyFolded")
    for _, id in ipairs(FOLD.ids) do folded[id] = type(saved) == "table" and saved[id] == true or false end
    local changed = false
    for i = 1, #guids do guids[i] = nil end
    for i = #columns, 1, -1 do columns[i] = nil end
    local now = GetTime()
    colList:Begin()
    for i, guid in ipairs(list) do
        guids[i] = guid
        local col = colList:Use(guid)
        columns[i] = col
        if col.motionFor ~= guid then
            -- the column's lists go by its player's keys
            col.questLines.prefix, col.otherList.prefix, col.motionFor = guid .. ":quest ", guid .. ":other ", guid
        end
        if col.leaving then
            -- back while it left: it turns round from what it shows, and is drawn again
            col.leaving, col.stamp = nil, nil
        end
    end
    nCols = #list
    colList:End()
    -- the places: every column shown, and one that leaves keeps its place until it is gone (it empties, then closes)
    for k = #placed, 1, -1 do placed[k] = nil end
    for k = #leavingCols, 1, -1 do leavingCols[k] = nil end
    for i = 1, nCols do placed[i] = columns[i] end
    for key, col in pairs(colList.items) do
        if colList:State(key) == "leaving" then
            leavingCols[#leavingCols + 1] = col
            if not col.leaving then LeaveColumn(col) end
        end
    end
    table.sort(leavingCols, ByAt)
    for _, col in ipairs(leavingCols) do table.insert(placed, math.min(col.at or #placed + 1, #placed + 1), col) end
    -- each column's size (PartyLayout.lua): the seats, the focus; a focused player who vanished takes the focus with
    -- them (Holger, 20 Dec 2026: no focus until the leader picks again)
    -- (worked out again only when a player, a state or the focus changed: PartyLayout makes tables)
    local kp = FOLD.keyParts
    for k = #kp, 1, -1 do kp[k] = nil end
    for i, guid in ipairs(list) do kp[i] = guid .. PR.State(guid) end
    kp[#kp + 1] = #leavingCols                  -- a column that leaves is still a seat until it is gone
    kp[#kp + 1] = PR.Setting("partyFocus") or ""
    local lkey = table.concat(kp, ",")
    if lkey ~= f.layoutKey then
        local seats = {}
        for i, guid in ipairs(list) do seats[i] = { guid = guid, me = guid == PR.myGUID, state = PR.State(guid) } end
        for _ in ipairs(leavingCols) do seats[#seats + 1] = { state = "leaving" } end
        local lay = PR.PartyLayout(seats, PR.Setting("partyFocus"))
        if lay.gone then
            PR.SetSetting("partyFocus", "none")
            lay = PR.PartyLayout(seats, "none")
            kp[#kp] = "none"
            lkey = table.concat(kp, ",")
        end
        f.layout, f.layoutKey, f.focused = lay, lkey, lay.focus and list[lay.focus] or nil
        force = true                    -- every column at its new size: its cells, its words' wrap, its doll
    end
    local lay = f.layout
    for i = 1, nCols do                          -- (a column that leaves keeps the size it has)
        columns[i].geo = lay.cols[i]
        columns[i].focused = lay.focus == i
    end
    local before = nPlaced
    nPlaced = #placed
    local moved = false
    local x = COL0 + COL_IN
    for i, col in ipairs(placed) do
        if PlaceColumn(col, x) then moved = true end
        x = x + col.geo.w
        if not col.leaving then col.at = i end
    end
    f.placedW = x - COL0 - COL_IN
    -- the party's quests first: a column's Not on list follows the others' quest logs; which quests the filters hide
    -- follows every player's level, class and quests, and where you stand: every column is drawn again when it changes
    party = PR.PartyQuests(guids)
    local hiddenNow = table.concat(party.hidden, ",")
    if hiddenNow ~= f.hiddenKey then force, f.hiddenKey = true, hiddenNow end
    -- whether the Not on row shows: every column draws its "-" again when that changes
    local notOn = NotOnShown(guids)
    local flip = notOn ~= f.notOnShown
    f.notOnShown = notOn
    for i, col in ipairs(columns) do
        local guid = guids[i]
        local s = ColumnStamp(guid)
        if force or flip or col.guid ~= guid or col.stamp ~= s
           or (col.content and col.notOnStamp ~= NotOnStamp(guid)) then
            Snapshot(col, guid)
            DrawColumn(col, now)
            col.stamp = s
            changed = true
            f.columnDraws = f.columnDraws + 1
        end
        -- a new column comes in from nothing, one that turned round goes back
        FadeIn(col.frame, Key(col, "column"), 1, "enter")
    end
    -- the details panel's own model back as it was: the model is one pooled table
    if changed then
        local dp = PR.detailsPanel
        if dp and dp:IsShown() and dp.guid then PR.DetailsPanelModel(dp.guid) end
    end
    FOLD.Portrait(nCols == 1 and columns[1] or nil)
    if changed or moved or before ~= nPlaced then
        AlignHeads()
        Layout()
        -- the pointed quest's line may have gone: the pointer is on nothing then
        if f.pointed and not (party.quests[f.pointed]) then f.pointed = nil end
        QuestAlphas()
        f.redraws = f.redraws + 1
    end
    if f.PaintFilter then f.PaintFilter() end
    if f.PaintView then f.PaintView() end
end

-- The outline of what a click opened, and the light of quests that moved: looked at on every tick (and every frame
-- while a light fades)
local function Lights()
    local now = GetTime()
    local lighting = false
    for i = 1, nCols do
        local col = columns[i]
        for _, c in ipairs({ col.unspent, col.bags }) do
            local on = c:IsShown() and c.selected ~= nil and c.guid ~= nil and c.selected(c.guid) or false
            if on then
                local o = Outline(c)
                if not o:IsShown() then o:Show() end
            elseif c.sel and c.sel:IsShown() then c.sel:Hide() end
        end
        for _, sec in ipairs(SECTIONS) do
            for _, q in ipairs(col.lines[sec]) do
                local at = q:IsShown() and q.quest and col.moved[q.quest]
                local age = at and now - at
                if age and age < HIGHLIGHT + FADE then
                    q.glow:SetAlpha(age <= HIGHLIGHT and 1 or 1 - (age - HIGHLIGHT) / FADE)
                    if not q.glow:IsShown() then q.glow:Show() end
                    q.lit = true
                    lighting = true
                elseif q.lit then
                    q.glow:Hide()
                    q.lit = nil
                    if at then col.moved[q.quest] = nil end
                end
            end
        end
    end
    f.lighting = lighting
end

-- A tooltip of ours still open: filled again when what it shows changed (a row fetched on hover arrived)
local function CheckTip()
    local T = PR.ShownTip()
    local owner = T and T:IsShown() and T:GetOwner()
    if not (owner and owner.allsetPanel == f and owner:IsShown() and owner.guid) then return end
    if owner.tip ~= nil then
        local a, b = PR.DetailsTipStamp(owner.tip, owner.guid)
        if a ~= owner.stampA or b ~= owner.stampB then TipEnter(owner) end
    end
end

-- Tell the watch what it shows (Watch.lua): every player in it, their Bags rows' and quests' lists, the bag and talent
-- windows opened from it
local showing = {}
function f.ReportShowing(now)
    local open = f:IsShown()
    showing.bagList = open or nil
    showing.questList = open or nil
    showing.questsDone = open or nil
    -- the quest panel beside it: every player's counts, and the page of the quest it shows (Watch.lua names who sends it)
    local quest = open and PR.QuestPanelShows() or nil
    showing.questCounts = quest and true or nil
    showing.talents = open and PR.TalentWindowShows(f) or nil
    showing.bagContents = open and PR.bagWindow ~= nil and PR.bagWindow:IsShown() and PR.bagWindow.host == f or nil
    PR.Showing("party", open and guids or nil, showing, open and f:IsMouseOver() or false, now, quest)
end

-- The game's view of every player read into the cache first (zone, level, items' names, quest titles), the lists asked for
local function Update()
    for _, guid in ipairs(Players()) do
        PR.RefreshMember(guid)
        PR.RefreshQuestTitles(guid)
        PR.AskOnDemand(guid, "questList")
        PR.AskOnDemand(guid, "questsDone")
        PR.AskOnDemand(guid, "bagList")
    end
end

function f.Tick()
    if not f:IsShown() then return end
    Update()
    -- quest lines that went: released once faded out, between the columns' redraws
    for _, col in pairs(colList.items) do col.questLines:Step() end
    Redraw(false)
    Lights()
    CheckTip()
    f.ReportShowing()
    PR.RefreshBagWindow()
    PR.RefreshTalentWindow()
    PR.RefreshQuestPanel()
end
-- Always redrawn: opening, the checkbox, a click
function f.Refresh()
    if not f:IsShown() then return end
    Update()
    Redraw(true)
    QuestAlphas()                                  -- the quest the quest panel shows, lit
    Lights()
end
-- The players it shows, in column order (the quest panel's order)
function PR.PartyPanelPlayers() return guids end
PR.RefreshPartyPanel = f.Tick

local acc = 0
f:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (elapsed or 0)
    if acc >= 0.5 then acc = 0; PR.Guard("party panel", f.Tick)
    elseif f.lighting then Lights() end            -- a moved quest's light fades between the ticks
end)

-- The View button (Holger, 20 Dec 2026, View B: a menu button at the title bar's right end, before the close button;
-- the corner's dropdown went): three gold bars on the title bar, lit under the pointer and while its menu is open; a
-- click opens the View menu below it (built with the quest filter's menu, below), a click again closes it
do
    local b = CreateFrame("Button", nil, f.titleLayer)
    b:SetSize(VIEW.icon, VIEW.icon)
    b:SetPoint("RIGHT", f.close, "LEFT", -VIEW.gap, -VIEW.down)
    b.light = b:CreateTexture(nil, "HIGHLIGHT")
    b.light:SetAllPoints()
    b.light:SetColorTexture(1, 1, 1, 0.08)
    b.open = b:CreateTexture(nil, "BACKGROUND")
    b.open:SetAllPoints()
    b.open:SetColorTexture(1, 0.82, 0, 0.14)
    b.open:Hide()
    b.bars = {}
    for k = 1, 3 do
        local t = b:CreateTexture(nil, "ARTWORK")
        t:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
        t:SetSize(VIEW.icon - 7, 2)
        t:SetPoint("TOP", b, "TOP", 0, -(4 + (k - 1) * 4))
        b.bars[k] = t
    end
    f.view = b
end
-- Its hover: what it opens
function VIEW.Tip(_, T)
    PR.Hover(T or PR.HoverTip(), PR.HoverNew("View"):Foot("Click: Expand all, Collapse all"))
end

---------------------------------------------------------------------------
-- The quest filter (Holger, 10 Dec 2026, refine/party-quest-filter/task.md; on the game's menu with dungeon quests, 20 Dec
-- 2026, refine/quest-filters/brief.md, the design page's round 9: https://claude.ai/artifact/DFZVvFeiVtdrLN2V2zHhTF): the
-- game's filter button after the word Quests (WowStyle1FilterDropdownTemplate, 14 high, its word one size down), with
-- the game's reset cross while the filter isn't Default, then the view's name ("Only The Deadmines", when one or two
-- kinds are ticked). A click opens the game's menu (MenuUtil, the WowStyle1 look), a tick shows:
--   Select: All | None | Default | Custom          flies out to All, None and Default
--   ----
--   Dungeon Quests                                 ticks every dungeon at once, a dash while only some are; flies out to
--                                                  one tick per dungeon somebody has a quest of, Other Dungeon Quests
--   Class/Race Quests, Profession Quests, Other Quests
--   ----  Other Continents, Other Zones  ----  Red for Someone, Grey for All  ----
--   Hidden: 8 quests                               flies out to the hidden quests, "[16] Aquatic Form" greyed, at most
--                                                  MAX_HIDDEN, then "And 30 more"; "No quests hidden" (grey) with none
-- A click ticks or unticks and the menu stays open. What a line covers is the rules' (PR.PartyQuests, Checks.lua); the
-- words are the menu's.
---------------------------------------------------------------------------
local MENU_PAD, ITEM_H, BOX, BOX_GAP = 10, 16, 12, 6  -- the View menu's edge (its border inside); a line; its tick box; box to label
local MENU_GREY = { 0.62, 0.62, 0.62 }
local NO_MENU_TIP = function() return false end
-- Why the filter hides a quest of PR.PartyQuests (c), in words (the folded Quests' hover): "Druid quest", "Cooking
-- quest", "The Deadmines", "Other quest", "Red for Tobin Ashgrove", "Grey for everyone", "Kalimdor" (the quest's
-- continent), "Duskwood" (the quest's zone or dungeon)
local function Reason(c)
    local h = c.hidden
    if h == "classrace" then
        local names = LOCALIZED_CLASS_NAMES_MALE
        return ((names and names[c.class]) or (c.class:sub(1, 1) .. c.class:sub(2):lower())) .. " quest"
    end
    if h == "profession" then
        local names = c.owner and PR.Get(c.owner, "game.professionNames")
        return ((names and names[c.prof]) or "Profession") .. " quest"
    end
    if h == "red" then
        return "Red for " .. (PR.Get(c.why, "game.displayName") or PR.Get(c.why, "game.name") or "a player")
    end
    if h == "grey" then return "Grey for everyone" end
    if h == "continent" then return c.place.continentName or "Another continent" end
    if h == "zone" then return c.place.name or c.place.zoneName or "Another zone" end
    if h == "other" then return "Other quest" end
    if h == "dother" then return "Dungeon quest" end
    if h then return c.dungeonName or "Dungeon quest" end
    return ""
end
-- "8 quests", "1 quest"
local function Quests(n) return n .. (n == 1 and " quest" or " quests") end
-- in a function of its own: the main chunk is near Lua's 200 locals
(function()
    local MAX_HIDDEN = 10                                 -- hidden quests listed (Holger, 10 Dec 2026), then how many more
    local FILTER_LABEL = { classrace = "Class/Race Quests", profession = "Profession Quests", other = "Other Quests",
                           dother = "Other Dungeon Quests", continent = "Other Continents", zone = "Other Zones",
                           red = "Red for Someone", grey = "Grey for All" }
    local SELECT = { "All", "None", "Default" }
    f.filter = BAND.quests.filter
    f.filterView = BAND.quests.view

    local function CountText(n) return n > 0 and ("Hidden: " .. Quests(n)) or "No quests hidden" end
    local NO_PARTY = { dungeons = {}, hidden = {}, quests = {} }
    local function Party() return party or NO_PARTY end
    -- A line's name: a dungeon's (PR.PartyQuests' dungeons) or the menu's word
    local function LineName(id)
        for _, l in ipairs(Party().dungeons) do if l.id == id then return l.name end end
        return FILTER_LABEL[id] or id
    end
    -- The view's name: "Only The Deadmines", "Only The Deadmines, Other Quests"; "" else
    local function ViewText()
        local v = PR.QuestFilterView(Party())
        if not v then return "" end
        local names = {}
        for i, id in ipairs(v) do names[i] = LineName(id) end
        return "Only " .. table.concat(names, ", ")
    end

    -- The hidden quests, by level, then title
    local hiddenList, hiddenPool = {}, {}
    local function ByHidden(a, b)
        if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
        if a.title ~= b.title then return a.title < b.title end
        return a.id < b.id
    end
    local function Hidden()
        for k = #hiddenList, 1, -1 do hiddenList[k] = nil end
        local p = Party()
        for k, id in ipairs(p.hidden) do
            local c = p.quests[id]
            local e = hiddenPool[k] or {}
            hiddenPool[k] = e
            e.id, e.level, e.title, e.dungeon = id, c.level, TitleOf(id, c), c.dungeon ~= nil
            hiddenList[k] = e
        end
        table.sort(hiddenList, ByHidden)
        return hiddenList
    end

    -- The ticks: a tick shows (the setting keeps what a line hides)
    local function Ticked(id) return not PR.QuestFilterOn(id) end
    -- Dungeon Quests: every dungeon line listed (and Other Dungeon Quests) ticked, none, or some ("some")
    local function DungeonLines()
        local p, ids = Party(), {}
        for _, l in ipairs(p.dungeons) do ids[#ids + 1] = l.id end
        if p.dother then ids[#ids + 1] = "dother" end
        return ids
    end
    local function DungeonState()
        local on, ids = 0, DungeonLines()
        for _, id in ipairs(ids) do if Ticked(id) then on = on + 1 end end
        return on == #ids and "all" or on == 0 and "none" or "some"
    end
    -- After a click: the panel drawn again, the menu kept open with its ticks and words read again; made again when
    -- the hidden quests come or all go (the Hidden line's fly-out), or after Select (whose fly-out it closes)
    local function Changed(again)
        local before = #Party().hidden
        f.Refresh()
        if again or (before == 0) ~= (#Party().hidden == 0) then f.filter:GenerateMenu() end
        return MenuResponse and MenuResponse.Refresh
    end
    local function Flip(id)
        PR.SetQuestFilter(id, not PR.QuestFilterOn(id))
        return Changed()
    end
    -- Dungeon Quests' click: every dungeon ticked unticks them all (the list's every dungeon too, so one taken later stays
    -- hidden), else ticks them all
    local function FlipDungeons()
        local hide = DungeonState() == "all"
        local changes = { dother = hide }
        for _, d in ipairs(PR.DUNGEONS) do changes["d:" .. d.key] = hide end
        for _, id in ipairs(DungeonLines()) do changes[id] = hide end
        PR.SetQuestFilters(changes)
        return Changed()
    end
    -- A line whose words follow the filter (Select's name, the hidden count): set again whenever the menu reads its ticks
    local function SetWords(desc, words)
        desc:AddInitializer(function(button)
            local fs = button.fontString or button.Text
            if fs and fs.SetText then fs:SetText(words()) end  -- snap: the game's menu line
        end)
    end
    local function Check(parent, id)
        parent:CreateCheckbox(LineName(id), function() return Ticked(id) end, function() return Flip(id) end, id)
    end
    -- The menu, as the game asks for it whenever it opens
    local function SelectWords() return "Select: " .. PR.QuestFilterSelect(Party()) end
    local function HiddenWords() return CountText(#Party().hidden) end
    -- A line the game's menu can't take must never blank the whole menu (Holger, 327-alpha: an empty box): each part is
    -- built on its own and a failing one says so in the menu, in words, the error's text as the game reported it
    local function Off(desc) if desc and desc.SetEnabled then desc:SetEnabled(false) end end
    local function Part(root, build)
        local ok, err = pcall(build, root)
        if not ok then Off(root:CreateButton("Error: " .. tostring(err))) end
    end
    local function BuildMenu(_, root)
        local p = Party()
        Part(root, function()
            local sel = root:CreateButton(SelectWords())
            SetWords(sel, SelectWords)
            for _, which in ipairs(SELECT) do
                sel:CreateRadio(which, function() return PR.QuestFilterSelect(Party()) == which end,
                                function() PR.SelectQuestFilters(Party(), which); return Changed(true) end, which)
            end
        end)
        root:CreateDivider()
        Part(root, function()
            local dq = root:CreateCheckbox("Dungeon Quests", function() return DungeonState() == "all" end, FlipDungeons)
            for _, l in ipairs(p.dungeons) do Check(dq, l.id) end
            if p.dother then Check(dq, "dother") end
        end)
        Part(root, function()
            for _, id in ipairs({ "classrace", "profession", "other" }) do Check(root, id) end
            root:CreateDivider()
            for _, id in ipairs({ "continent", "zone" }) do Check(root, id) end
            root:CreateDivider()
            for _, id in ipairs({ "red", "grey" }) do Check(root, id) end
            root:CreateDivider()
        end)
        Part(root, function()
            local list = Hidden()
            local n = #list
            local h = root:CreateButton(HiddenWords())
            SetWords(h, HiddenWords)
            if n == 0 then Off(h) end
            for k = 1, math.min(n, MAX_HIDDEN) do Off(h:CreateButton(LineText(list[k]))) end
            if n > MAX_HIDDEN then Off(h:CreateButton("And " .. (n - MAX_HIDDEN) .. " more")) end
        end)
    end
    if f.filter then
        -- The menu hangs on a button of its own (Holger's probes in game, 22 Dec 2026: the game's menu comes up an empty
        -- box, or not at all, from a button 14 wide, the funnel; from a button 60 or 89 wide it draws all 20 lines): a
        -- plain game button at its template's size, 89 by 18, unseen and taking no mouse, standing on the funnel's
        -- bottom left so the menu opens under the funnel. The funnel's press opens and closes it, and its menu calls go to it
        local menuButton = CreateFrame("DropdownButton", nil, UIParent, "WowStyle1FilterDropdownTemplate")
        menuButton:SetSize(89, 18)  -- snap: the template's own size, the menu's width
        menuButton:SetPoint("BOTTOMLEFT", f.filter, "BOTTOMLEFT", 0, 0)
        menuButton:SetAlpha(0)       -- snap: never seen, only its menu
        menuButton:EnableMouse(false)
        menuButton:SetupMenu(BuildMenu)
        f.filter.menuButton = menuButton
        for _, call in ipairs({ "OpenMenu", "CloseMenu", "IsMenuOpen", "GenerateMenu" }) do
            f.filter[call] = function(_, ...) return menuButton[call](menuButton, ...) end
        end
        -- a press on the funnel is a press on the menu's owner: the game leaves its menu open for it
        f.filter.HandlesGlobalMouseEvent = function(_, button, event)
            return button == "LeftButton" and event == "GLOBAL_MOUSE_DOWN"
        end
        f.filter:SetScript("OnMouseDown", function()
            if menuButton:IsMenuOpen() then menuButton:CloseMenu() return end
            menuButton:OpenMenu()
            -- the game's pop-up menu on the same button draws the same lines when the dropdown's own did not open
            PR.Later("filterMenuFallback", 0.15, function()
                if not menuButton:IsMenuOpen() and MenuUtil and MenuUtil.CreateContextMenu then
                    MenuUtil.CreateContextMenu(menuButton, BuildMenu)
                end
            end)
        end)
        if f.filter.SetDefaultCallback then
            f.filter:SetDefaultCallback(function() PR.SelectQuestFilters(Party(), "Default"); f.Refresh() end)
        end
        if f.filter.SetIsDefaultCallback then
            f.filter:SetIsDefaultCallback(function() return PR.QuestFilterSelect(Party()) == "Default" end)
        end
        -- on the list: the game's own button, its own light and click (the menu); the sweeps know it by name
        PR.Mouse(f.filter, { does = "press", tip = NO_MENU_TIP, light = "own",
                             state = function(self) return self:IsMenuOpen() end,
                             agree = function()
                                 return { kind = "filter", hidden = #Party().hidden, name = "the quest filter" }
                             end,
                             name = function() return "the quest filter" end })
    end
    -- The reset cross and the view's name, after every redraw
    function f.PaintFilter()
        if f.filter and f.filter.ValidateResetState then f.filter:ValidateResetState() end
        if BAND.quests.fitFilter then BAND.quests.fitFilter() end
        if f.filter and f.filter.ResetButton then
            local anchor = f.filter.ResetButton:IsShown() and f.filter.ResetButton or f.filter
            if f.filterView.anchoredTo ~= anchor then
                f.filterView.anchoredTo = anchor
                f.filterView:ClearAllPoints()   -- snap: where the view's name starts follows the cross, which comes and goes
                f.filterView:SetPoint("LEFT", anchor, "RIGHT", VIEW_GAP, 0)   -- snap: same
            end
        end
        Say(f.filterView, "filter view", ViewText(), "text", WHITE)
        if f.filter then
            -- no funnel while the Quests are folded (Holger, 20 Dec 2026): fades out and takes no mouse, closes its menu
            local off = folded.quests == true
            if f.filter.funnelOff ~= off then       -- only when the fold changes: an idle tick makes no widget call
                f.filter.funnelOff = off
                if off then
                    if f.filter.CloseMenu then f.filter:CloseMenu() end
                else
                    f.filter:Show()      -- snap: back from a fade out, it fades in
                end
                FOLD.Alpha(f.filter, "filter icon", off and 0 or 1)
            end
        end
        if f.filter and f.filter.rows then
            local any = false
            for _, id in ipairs(PR.QUEST_FILTERS) do if PR.QuestFilterOn(id) then any = true; break end end
            Motion.To(f, "funnel", "gold", any and 1 or 0, "color", ApplyFunnel, f.filter)
        end
    end
    -- The filter as it reads now, for the tests: Select's name, the view, the lines in the menu's order
    -- with their ticks (Dungeon Quests "some" while only some are), the hidden quests as the menu lists them
    function f.FilterState()
        local out = { select = PR.QuestFilterSelect(Party()), view = ViewText(), lines = {}, hidden = {},
                      count = HiddenWords(), dungeons = DungeonState() }
        for _, id in ipairs(DungeonLines()) do out.lines[#out.lines + 1] = LineName(id) .. "=" .. tostring(Ticked(id)) end
        for _, id in ipairs(PR.QUEST_FILTERS) do
            if id ~= "dother" then out.lines[#out.lines + 1] = LineName(id) .. "=" .. tostring(Ticked(id)) end
        end
        local list = Hidden()
        for k = 1, math.min(#list, MAX_HIDDEN) do out.hidden[k] = LineText(list[k]) end
        if #list > MAX_HIDDEN then out.hidden[#out.hidden + 1] = "And " .. (#list - MAX_HIDDEN) .. " more" end
        return out
    end
    f:HookScript("OnHide", function() if f.filter and f.filter.CloseMenu then f.filter:CloseMenu() end end)
end)()

---------------------------------------------------------------------------
-- The View menu (Holger, 13 Dec 2026, party-corner/ in the project files, variant D; the game's Filter menus): below the
-- View button, in the quest filter menu's look: "Expand all" (every category open) and "Collapse all" (every
-- category folded; the setting partyFolded, as a category's own click, Motion moving it the same way). The one that
-- would change nothing is grey and takes no click. It stays open after a click, as the quest filter's; a click on View
-- again, a press anywhere else or Esc (closing the panel) closes it.
---------------------------------------------------------------------------
VIEW.menu = CreateFrame("Frame", "AllSetViewMenu", f, BackdropTemplateMixin and "BackdropTemplate" or nil)
do
    local m = VIEW.menu
    f.viewMenu = m
    m:SetFrameLevel(f.titleLayer:GetFrameLevel() + 10)
    m:SetClampedToScreen(true)
    m:EnableMouse(true)
    m:Hide()
    if m.SetBackdrop then
        m:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                        edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        m:SetBackdropColor(0.05, 0.05, 0.07, 1)
        m:SetBackdropBorderColor(0.62, 0.62, 0.62)
    end
    m:SetPoint("TOPRIGHT", f.view, "BOTTOMRIGHT", MENU_PAD - 2, -2)
    PR.Mouse(m, { does = "press", tip = NO_MENU_TIP, name = function() return "the View menu" end })
    PR.Popup(m, f.view)
end
-- Whether any category is folded, and whether any is open
function VIEW.Folded()
    local saved, any, open = PR.Setting("partyFolded"), false, false
    for _, k in ipairs(FOLD.ids) do
        if type(saved) == "table" and saved[k] == true then any = true else open = true end
    end
    return any, open
end
-- Every category folded (true) or open
function VIEW.FoldAll(on)
    local out
    if on then out = {}; for _, k in ipairs(FOLD.ids) do out[k] = true end end
    PR.SetSetting("partyFolded", out)
    f.Refresh()
end
-- A command line: its label where the tick lines' labels start; grey and no click while it would change nothing
function VIEW.Command(id, label, fold)
    local m = VIEW.menu
    local b = CreateFrame("Button", nil, m)
    b:SetHeight(ITEM_H)
    b.light = b:CreateTexture(nil, "HIGHLIGHT")
    b.light:SetAllPoints()
    b.light:SetColorTexture(0.31, 0.47, 0.78, 0.35)
    b.label = Text(b, "GameFontHighlightSmall")
    b.label:SetPoint("LEFT", b, "LEFT", 4 + BOX + BOX_GAP, 0)
    b.label:SetJustifyV("MIDDLE")
    b.label:SetText(label)
    b.id = id
    -- it would change something: Expand all while any is folded, Collapse all while any is open
    function b.Live()
        local any, open = VIEW.Folded()
        if fold then return open end
        return any
    end
    PR.Mouse(b, { click = function(self) if self.Live() then VIEW.FoldAll(fold) end end,
                  does = "press", tip = NO_MENU_TIP, light = "own",
                  clickable = function(self) return self.Live() end,
                  name = function() return label end })
    m[id] = b
    return b
end
VIEW.Command("expand", "Expand all", false)
VIEW.Command("collapse", "Collapse all", true)
-- The menu drawn again: the tick, the commands white or grey; its size follows its words
function f.PaintView()
    local m = VIEW.menu
    if not m:IsShown() then return end
    local w = 0
    for _, b in ipairs({ m.expand, m.collapse }) do
        local live = b.Live()
        local c = live and WHITE or MENU_GREY
        b.label:SetTextColor(c[1], c[2], c[3])      -- snap: a menu's line, drawn at once as the game's
        b.light:SetShown(live)
        w = math.max(w, 4 + BOX + BOX_GAP + (b.label:GetStringWidth() or 0) + 4)
    end
    w = math.max(VIEW.minW, math.ceil(w))
    local y = MENU_PAD
    for _, b in ipairs({ m.expand, m.collapse }) do
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", m, "TOPLEFT", MENU_PAD, -y)       -- snap: the commands, one below the other
        b:SetWidth(w)                                           -- snap: as wide as the menu
        y = y + ITEM_H
    end
    m:SetSize(w + 2 * MENU_PAD, y + MENU_PAD)                   -- snap: as large as what it lists
end
PR.Mouse(f.view, { click = function()
                       local m = VIEW.menu
                       if m:IsShown() then m:Hide() else PR.HideTips(); m:Show(); f.PaintView() end
                       f.view.open:SetShown(m:IsShown())
                   end,
                   enter = function(self) if not VIEW.menu:IsShown() then PR.TooltipBeside(self, VIEW.Tip, PR.HoverTip()) end end,
                   leave = function() PR.HideTips() end,
                   does = "toggle", tip = function() return not VIEW.menu:IsShown() end, light = "own",
                   state = function() return VIEW.menu:IsShown() end,
                   name = function() return "View" end })
f:HookScript("OnHide", function() VIEW.menu:Hide() end)
VIEW.menu:HookScript("OnHide", function() f.view.open:Hide() end)

-- Opens where it was last dragged to; until then below and left of what was clicked (the minimap button)
---------------------------------------------------------------------------
-- The folded Quests lamp's hover (Holger, 20 Dec 2026, folded Quests A): the details panel's Quest log hover (the log's
-- count on its badge, the quests by section in their difficulty's colours), and in a group "With the party": In common,
-- Only theirs, Missing (PR.PartyQuestCounts, Checks.lua), then in the footer who and what isn't counted (players
-- offline, without AllSet or still checking; quests the filters hide)
---------------------------------------------------------------------------
FOLD.label = { common = "In common", own = "Only theirs", missing = "Missing" }
function FOLD.FirstName(guid)
    local n = PR.Get(guid, "game.displayName") or PR.Get(guid, "game.name") or "a player"
    return n:match("^(%S+)") or n
end
-- Why a player of the panel isn't counted
function FOLD.NotCounted(guid)
    local state = PR.State(guid)
    if state == "offline" then
        local text = PR.OfflineText(guid) or "Offline"
        return text:sub(1, 1):lower() .. text:sub(2)
    end
    if state == "missing" then return "no AllSet" end
    return "checking"            -- not known yet, or the quest list on its way (the waiting rule)
end
function FOLD.LogTooltip(self, T)
    local guid = self.guid
    local d = PR.DetailsBarHover(self.tip, guid, f)
    local counts = nCols > 1 and party and PR.PartyQuestCounts(party, guid) or nil
    if counts then
        d:Head("With the party")
        for _, kind in ipairs(PR.QUEST_COUNTS) do d:Row(FOLD.label[kind], tostring(#counts[kind])) end
        local who = {}
        for _, g in ipairs(guids) do
            if g ~= guid and not party.known[g] then who[#who + 1] = ("%s (%s)"):format(FOLD.FirstName(g), FOLD.NotCounted(g)) end
        end
        local hidden, n = counts.hidden, 0
        local why, seen = {}, {}
        for _, kind in ipairs(PR.QUEST_COUNTS) do
            for _, id in ipairs(hidden[kind]) do
                n = n + 1
                local r = Reason(party.quests[id])
                if r ~= "" and not seen[r] then seen[r] = true; why[#why + 1] = r end
            end
        end
        table.sort(why)
        if n > 0 then
            who[#who + 1] = ("%s the quest filter hides%s"):format(Quests(n), #why > 0 and (" (" .. table.concat(why, ", ") .. ")") or "")
        end
        if #who > 0 then d:Foot("Not counted: " .. table.concat(who, ", ") .. ".") end
    end
    PR.Hover(T or PR.HoverTip(), d)
    return d
end

-- Opens it: at at ({ x, y }, its top left from the screen's bottom left: the AllSet window's place when it switches
-- tabs), else where it was left, else beside anchor, else in the middle
function PR.ShowPartyPanel(anchor, at)
    PR.Call("RefreshSelf")
    f:ClearAllPoints()
    local pos = at or PR.Setting("partyPanelPos")
    if pos then f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.x, pos.y)
    elseif anchor then f:SetPoint("TOPRIGHT", anchor, "BOTTOMLEFT", 0, 0)
    else f:SetPoint("CENTER") end
    f:Show()
    PR.ToFront(f)
    panel[1] = nil
    -- what it already knows is drawn in place: nothing moves while it opens
    Motion.Hold(f, true)
    f.Refresh()
    for _, col in pairs(colList.items) do col.questLines:Settle() end
    colList:Settle()
    Motion.Hold(f, false)
    f.ReportShowing(true)
end
-- Closed: the windows opened from it close too, and the watch hears it at once (OnHide does the same for Esc and X)
function PR.HidePartyPanel()
    f:Hide()
    Motion.Settle(f)
    PR.HideWindowsOf(f)
    f.ReportShowing()
end
-- The minimap button's right-click: open or close
function PR.TogglePartyPanel(anchor)
    if f:IsShown() then PR.HidePartyPanel() else PR.ShowPartyPanel(anchor) end
end
f:HookScript("OnHide", function()
    Motion.Settle(f)                               -- closed mid-way: everything at its target
    f.ReportShowing()
    PR.HideWindowsOf(f)
end)
