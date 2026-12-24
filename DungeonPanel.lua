-- Layer: presentation
-- AllSet: the Dungeons tab of the AllSet window (Holger, 20 Dec 2026, refine/dungeons-tab/brief.md and
-- title-tabs/decisions.md in the project files; the mock-up https://claude.ai/artifact/FKpDezYfWz58p5Pzj5WtuY). The
-- window "AllSet" has two side tabs (WindowTabs.lua): Party (the party panel) and Dungeons, this. `/allset dungeons`
-- opens it on this tab, alone or in a party, for either faction.
--   The header: "You're ready for N of 36 dungeons" alone, "Your party is ready for N of 36 dungeons" in a party (green
--   and orange count), and under it in grey while stand-ins count, "Rated as a party of five: you and 4 stand-ins
--   at level 25" (DungeonRating.lua rates a party under five with stand-ins).
--   The window is always the same size (Holger, 23 Dec 2026, dungeon-side-panel/ in the project files): the list on the left,
--   the details of the dungeon selected in its side panel (DungeonDetails.lua) on the right, each scrolling on its own.
--   The list: the faction's dungeons in level bands (PR.DUNGEON_BANDS, "Level 10 to 19"), each by its start level, 4 tiles
--   to a row. A band folds like the party panel's categories (a click on its name, an arrow before it; saved,
--   dungeonFolded): folded, a lamp per dungeon on its header row in its grade's colour (grey when nobody gets experience
--   there), and the bands below glide up.
--   A dungeon's tile (167 x 56): its painting scaled up to cover it, Forever's "Rich" (a second copy multiplied over
--   it), a dark classic one lifted (a copy added to it), darker at the top behind the texts; the name white in
--   Morpheus 14, a split part on its second line smaller; its levels in gold at the top right; the party's readiness
--   for it as a bar along the bottom edge (6 high), as long as the score, in its grade's colour (DungeonRating.lua
--   judges, this only draws); a red one always whole, as most red dungeons score 0. Dimmed (.42, texts and bar grey)
--   when nobody in the party gets experience there any more, and only then (Holger, 22 Dec 2026,
--   dungeon-chart-scale/decisions.md in the project files). A click on it, or on its lamp, selects it (a gold rim). One is
--   always selected: until a click this session, the highest one the party is ready for (green, else orange) with
--   experience for somebody. No hover (until 23 Dec 2026 a tile and a lamp had one): the side panel says it all.
-- It moves (Motion.lua): a party change glides the bars and fades the tiles between dimmed and not, the header's count
-- counts; a band folding covers its tiles from the bottom (its box, which clips them, shrinks) while they fade out and its
-- lamps fade in, the bands below glide with the box's edge, never over a tile (Holger, 22 Dec 2026).
-- Opening it or switching to it draws in place. Reads only the cache and the rules.
local _, ns = ...
local PR = ns.PR
local Motion = PR.Motion

local TILE_W, TILE_H = 167, 56            -- a dungeon's tile
local COLS, GAP, ROW = 4, 4, 60           -- tiles to a row, the space between two, a row's height with its space
local PAD = 12                            -- the window's left edge to the tiles
local TOP = 30                            -- the window's top to the header
local HEAD_H = 36                         -- the header: the count and the stand-in line, centred
local SEP = 2                             -- the header's line to the body
local BODY_H = 676                        -- the list's height: the window is 752 high
local SCREEN = 40                         -- the window stays this much lower than the screen
local FOOT = 8                            -- the body to the window's foot
local SEL = 2                             -- the selected tile's gold rim, around it: the body has this room beside the tiles
local LANE = 22 + SEL                     -- right of the tiles: the rim's room and the scroll bar's lane
local SIDE_GAP = 4                        -- the lane to the side panel
local SIDE_W = 340                        -- the side panel (DungeonDetails.lua)
local RIGHT = 6                           -- the side panel to the window's right edge
local INSET_TOP = 26                      -- the template's darker inset, under the title bar
local BAND_H, BAND_GAP, BAND_FOOT = 24, 4, 4   -- a band's header row, its space to the tiles, under its last row
local BODY_TOP = 4                        -- the body's top to the first band
local ARROW, ARROW_GAP = 9, 5             -- the fold arrow (square) and its space to the band's name
local ARROW_ROWS = { 9, 7, 5, 3, 1 }      -- the arrow, row by row (down: open) or column by column (right: folded)
local LAMP_X, LAMP_W, LAMP_H, LAMP_STEP = 118, 30, 12, 34    -- a folded band's lamps, from the tiles' left edge
local EDGE = 1                            -- a tile's frame
local RD_H, TRACK_H = 6, 4                -- a tile's readiness bar, its track
local DIM = 0.42                          -- a dimmed tile
local GRID_W = COLS * TILE_W + (COLS - 1) * GAP
local SIDE_X = PAD + GRID_W + LANE + SIDE_GAP
local W = SIDE_X + SIDE_W + RIGHT

local WHITE, GOLD, GREY = { 1, 1, 1 }, { 1, 0.82, 0 }, { 0.62, 0.62, 0.62 }
local STAND_GREY = { 0.66, 0.66, 0.66 }   -- the header's stand-in line
local FRAME_C = { 0.29, 0.23, 0.16 }      -- a tile's bronze edge
local GROUND = { 0.14, 0.11, 0.08 }       -- a tile's ground under the painting
local SEP_C = { 0.23, 0.16, 0.09 }        -- the header's line
local RULE_C = { 0.62, 0.52, 0.30, 0.95 } -- a band's rule (the party panel's categories')
local LAMP_NONE = { 0.25, 0.24, 0.22 }    -- a lamp of a dungeon nobody gets experience in
local BAR_NONE = { 0.54, 0.52, 0.49 }     -- the bar of a dungeon nobody gets experience in (dimmed with its tile)
local FLAT = "Interface\\Buttons\\WHITE8x8"

-- The fonts: Morpheus, the game's own, for the names (it swaps it by locale itself), 14 and its part 11
-- (Holger, 22 Dec 2026: 13 and 10 were still too small); the levels beside it in the game's UI font at 11; the header's
-- count at 14, its stand-in line at 10
local nameFont = CreateFont("AllSetDungeonName")
nameFont:SetFont("Fonts\\MORPHEUS.TTF", 14, "")
local partFont = CreateFont("AllSetDungeonPart")
partFont:SetFont("Fonts\\MORPHEUS.TTF", 11, "")
local lineFont = CreateFont("AllSetDungeonLine")
lineFont:SetFont("Fonts\\FRIZQT__.TTF", 11, "")
local countFont = CreateFont("AllSetDungeonCount")
countFont:SetFont("Fonts\\FRIZQT__.TTF", 14, "")
local standFont = CreateFont("AllSetDungeonStandIns")
standFont:SetFont("Fonts\\FRIZQT__.TTF", 10, "")
for _, font in ipairs({ nameFont, partFont, lineFont, countFont, standFont }) do
    if font.SetShadowOffset then font:SetShadowOffset(1, -1); font:SetShadowColor(0, 0, 0, 1) end
end

-- The paintings, by file ID: Forever's loading screens for its own dungeons, the game's loading screens for the classic
-- ones (Holger, 22 Dec 2026, dungeon-art-bright/decisions.md in the project files: the dungeon backgrounds of
-- Interface/LFGFrame, until 341-alpha, hold the same paintings half as bright and an eighth as wide)
PR.DUNGEON_ART = {
    ["Hall of Thanes"] = 7963781, ["Ruins of Lordaeron"] = 7963782, ["Excavation Site"] = 7963777,
    ["City of Dalaran"] = 7963775, ["The Drowned City"] = 7963741, ["Krol'Dok Stronghold"] = 7963780,
    ["Alcaz Island Prison"] = 7963734, ["Blackmaw Hold"] = 7963784, ["Shaper's Terrace"] = 7963783,
    ["Ragefire Chasm"] = 131862, ["Wailing Caverns"] = 131882, ["The Deadmines"] = 131833,
    ["Shadowfang Keep"] = 131869, ["Blackfathom Deeps"] = 131823, ["The Stockade"] = 131870,
    ["Gnomeregan"] = 131841, ["Razorfen Kraul"] = 131865, ["Scarlet Monastery"] = 131852, ["Razorfen Downs"] = 131864,
    ["Uldaman"] = 131876, ["Zul'Farrak"] = 131885, ["Maraudon"] = 131850, ["Sunken Temple"] = 131872,
    ["Blackrock Depths"] = 131824, ["Blackrock Spire"] = 131825, ["Dire Maul"] = 131835, ["Stratholme"] = 131871,
    ["Scholomance"] = 131868,
}
-- How much of itself a classic painting darker than the others gets added, so its part on the tile is about as bright
-- as theirs (a quarter of white): .25 / its own brightness - 1, at most 1, measured on the files of client 1.60.1
PR.DUNGEON_ART_LIFT = {
    ["The Stockade"] = 1, ["Stratholme"] = 0.8, ["Uldaman"] = 0.6, ["Blackrock Depths"] = 0.31, ["Ragefire Chasm"] = 0.25,
    ["Wailing Caverns"] = 0.12, ["Razorfen Downs"] = 0.12, ["Zul'Farrak"] = 0.09, ["Blackrock Spire"] = 0.08,
    ["Shadowfang Keep"] = 0.07,
}
-- Where the painting sits in its file (left, right, top, bottom) and its width over its height in pixels: a classic
-- loading screen is a 4:3 picture in a square file with a wooden frame and the logo, the painting cut out between them;
-- Forever's are 16:9 and fill the file, but Shaper's Terrace's has a frame and the logo too.
PR.DUNGEON_ART_SHAPE = {
    classic = { 0.02, 0.98, 0.24, 0.76, 4 / 3 * 0.96 / 0.52 },
    screen = { 0, 1, 0, 1, 16 / 9 },
    ["Shaper's Terrace"] = { 0.1, 0.9, 0.12, 0.72, 16 / 9 * 0.8 / 0.6 },
}
-- A dungeon's painting: by its name, else by the name without its part; where it sits in its file; how much of itself
-- is added (a classic one), nil for Forever's, which are multiplied with themselves ("Rich")
function PR.DungeonArt(name)
    local base = PR.DungeonNameParts(name)
    local file = PR.DUNGEON_ART[name] or PR.DUNGEON_ART[base]
    if file and file < 1000000 then return file, PR.DUNGEON_ART_SHAPE.classic, PR.DUNGEON_ART_LIFT[base] or 0 end
    return file, PR.DUNGEON_ART_SHAPE[name] or PR.DUNGEON_ART_SHAPE.screen
end
-- The painting scaled up to cover a w x h place, keeping its shape, what goes over cut evenly on both sides
-- (Holger in game, 20 Dec 2026): the texture coordinates left, right, top, bottom
function PR.DungeonArtCoords(shape, w, h)
    local l, r, t, b, aspect = shape[1], shape[2], shape[3], shape[4], shape[5]
    local want = w / h
    if aspect > want then
        local cut = (r - l) * (1 - want / aspect) / 2
        return l + cut, r - cut, t, b
    end
    local cut = (b - t) * (1 - aspect / want) / 2
    return l, r, t + cut, b - cut
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local window = C_XMLUtil and C_XMLUtil.GetTemplateInfo and C_XMLUtil.GetTemplateInfo("ButtonFrameTemplate") and true or false
local f = CreateFrame("Frame", "AllSetDungeonPanel", UIParent,
                      window and "ButtonFrameTemplate" or (BackdropTemplateMixin and "BackdropTemplate" or nil))
PR.dungeonPanel = f
f.sideX = SIDE_X
f.window = window
if window and ButtonFrameTemplate_HideButtonBar then ButtonFrameTemplate_HideButtonBar(f) end
if window and ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(f) end
f:SetSize(W, TOP + HEAD_H + SEP + BODY_H + FOOT)
PR.Stacked(f)
f:SetClampedToScreen(true)
f:EnableMouse(true)
f:Hide()
if not window then PR.WindowBackdrop(f, 0.05, 0.05, 0.07, 0.96) end
tinsert(UISpecialFrames, "AllSetDungeonPanel")     -- Esc closes it
PR.MouseDragSaved(f, "partyPanelPos")              -- one window: the Details tab's place is its place
if window and f.CloseButton then
    f.close = f.CloseButton
else
    f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    f.close:SetPoint("TOPRIGHT", 2, 2)
end
PR.MouseListed(f.close, { does = "closes", name = function() return "the close button" end })
f.titleLayer = CreateFrame("Frame", nil, f)
f.titleLayer:SetAllPoints()
f.titleLayer:SetFrameLevel(math.max(f:GetFrameLevel() + 20, f.NineSlice and f.NineSlice:GetFrameLevel() + 2 or 0))
f.title = f.titleLayer:CreateFontString(nil, "OVERLAY", "GameFontNormal")
f.title:SetPoint("TOP", f, "TOP", 0, -5)
f.title:SetText("AllSet")
if window and f.Inset then
    f.Inset:ClearAllPoints()
    f.Inset:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -INSET_TOP)
    f.Inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMLEFT", SIDE_X - 2, 4)
end

-- Motion's Apply functions
local function ApplyAlpha(r, a) r:SetAlpha(a) end
local function ApplyShownAlpha(r, a) r:SetAlpha(a); r:SetShown(a > 0.01) end
local function ApplyWidth(t, w) t:SetWidth(math.max(0.01, w)); t:SetShown(w > 0.5) end
local function ApplyRed(t, v) t.cr = v; t:SetColorTexture(v, t.cg or 0, t.cb or 0) end
local function ApplyGreen(t, v) t.cg = v; t:SetColorTexture(t.cr or 0, v, t.cb or 0) end
local function ApplyBlue(t, v) t.cb = v; t:SetColorTexture(t.cr or 0, t.cg or 0, v) end
local function ApplyHeight(r, h) r:SetHeight(h) end
local bands = {}                     -- in PR.DUNGEON_BANDS' order: { id, name, head, arrow, label, rule, box, lamps, list }
-- Each header sits under the band above as that band's box is drawn now (Holger, 22 Dec 2026: the tiles overlapped the
-- bands below while a band opened or folded): the box's revealed height is what moves, the headers follow it on the
-- same curve, so nothing is ever drawn over what is below
local function ApplyBands()
    local y = BODY_TOP
    for _, b in ipairs(bands) do
        if b.list[1] then
            b.head:SetPoint("TOPLEFT", f.content, "TOPLEFT", SEL, -y)
            local h, full = b.revealH or 0, b.full or 0
            y = y + BAND_H + BAND_GAP + h + (BAND_GAP + BAND_FOOT) * (full > 0 and math.min(1, h / full) or 0)
        end
    end
end
-- A band's box clips its tiles: it reveals them from the top as its height grows, and covers them as it shrinks; it is
-- hidden while closed or faded out
local function ShowBox(b) b.box:SetShown((b.revealH or 0) > 0.01 and (b.boxAlpha or 0) > 0.01) end
local function ApplyBoxH(b, h)
    b.revealH = h
    -- the rim's room under the last row comes in with the tiles, so the box never reaches below the next header
    b.box:SetHeight(h + SEL + SEL * ((b.full or 0) > 0 and math.min(1, h / b.full) or 0))
    ShowBox(b)
    ApplyBands()
end
local function ApplyBoxAlpha(b, a)
    b.boxAlpha = a
    b.box:SetAlpha(a)
    ShowBox(b)
end
-- The list's height, less where the screen is lower than the window
local function BodyHeight()
    local screenH = UIParent:GetHeight() or 0
    return screenH > 300 and math.min(BODY_H, screenH - SCREEN - (TOP + HEAD_H + SEP + FOOT)) or BODY_H
end
local function Colour(key, t, c)
    Motion.To(f, key, "red", c[1], "color", ApplyRed, t)
    Motion.To(f, key, "green", c[2], "color", ApplyGreen, t)
    Motion.To(f, key, "blue", c[3], "color", ApplyBlue, t)
end
local function Say(fs, key, text, c) Motion.Text(f, key, fs, text, "text", c[1], c[2], c[3]) end

-- A bar: a dark track and its fill (the fill's width and colour glide)
local function Bar(parent, w, h, trackH)
    local track = parent:CreateTexture(nil, "ARTWORK", nil, 1)
    track:SetColorTexture(0, 0, 0, 0.55)
    track:SetSize(w, trackH or h)
    local fill = parent:CreateTexture(nil, "ARTWORK", nil, 3)
    fill:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT")
    fill:SetHeight(h)
    fill:SetWidth(0.01)
    fill:Hide()
    return { track = track, fill = fill, w = w }
end
local function Fill(bar, key, share, c)
    Motion.To(f, key, "width", bar.w * math.max(0, math.min(1, share or 0)), "bar", ApplyWidth, bar.fill)
    if c then Colour(key, bar.fill, c) end
end

-- The header: the count and the stand-in line, centred over the body; its line under it
f.header = CreateFrame("Frame", nil, f)
f.header:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -TOP)
f.header:SetSize(GRID_W, HEAD_H)
-- above the template's inset (a frame of its own, drawn over the window's own layers)
f.header:SetFrameLevel((f.Inset and f.Inset:GetFrameLevel() or f:GetFrameLevel()) + 2)
f.count = f.header:CreateFontString(nil, "OVERLAY", "AllSetDungeonCount")
f.count:SetJustifyH("CENTER")
f.stand = f.header:CreateFontString(nil, "OVERLAY", "AllSetDungeonStandIns")
f.stand:SetJustifyH("CENTER")
f.stand:SetPoint("TOP", f.count, "BOTTOM", 0, -2)
f.sep = f.header:CreateTexture(nil, "ARTWORK")
f.sep:SetColorTexture(SEP_C[1], SEP_C[2], SEP_C[3], 1)
f.sep:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -(TOP + HEAD_H - 2))
f.sep:SetPoint("TOPRIGHT", f, "TOPLEFT", SIDE_X - 4, -(TOP + HEAD_H - 2))
f.sep:SetHeight(1)

-- The body: a scroll frame (the game's, with its scroll bar in the lane right of the tiles) and its content
f.scroll = CreateFrame("ScrollFrame", "AllSetDungeonScroll", f, window and "UIPanelScrollFrameTemplate" or nil)
-- wider than the tiles by the selected one's rim on each side: a scroll frame cuts what stands out of it (Holger in game,
-- 22 Dec 2026: the rim of the first tile in a row had no left side)
f.scroll:SetPoint("TOPLEFT", f, "TOPLEFT", PAD - SEL, -(TOP + HEAD_H + SEP))
f.scroll:SetSize(GRID_W + 2 * SEL, BODY_H)
f.content = CreateFrame("Frame", nil, f.scroll)
f.content:SetSize(GRID_W + 2 * SEL, BODY_H)
f.scroll:SetScrollChild(f.content)
-- the scroll bar only while there is something to scroll (the game's template shows and hides it then)
f.scroll.scrollBarHideable = true
if f.scroll.ScrollBar then f.scroll.ScrollBar:Hide() end
PR.MouseScrollBar(f.scroll)
-- ... and shown or hidden here too, the moment the content or the scroll frame changes its height: the template learns of a
-- new range only on its next layout, and in game (377-alpha) the bar stayed hidden beside 916 of content in a 675 high
-- frame (also used by the Dungeons tab's side panel)
function f.SyncBar(scroll, content)
    local bar = scroll.ScrollBar
    if not bar then return end
    local more = (content:GetHeight() or 0) > (scroll:GetHeight() or 0) + 0.5
    bar:SetShown(more)
    if bar.ScrollUpButton then bar.ScrollUpButton:SetShown(more) end
    if bar.ScrollDownButton then bar.ScrollDownButton:SetShown(more) end
end
local function ApplyContentHeight(c, h)
    c:SetHeight(h)
    f.SyncBar(f.scroll, c)
end

-- The foot of a scrolling part (the list, the side panel) is darker while there is more below it: no text looks cut off
local FADE_H = 44
local fades = {}
local function ApplyFade(t, a) t:SetAlpha(a); t:SetShown(a > 0.01) end
function f.Fades()
    for i, t in ipairs(fades) do
        local below = (t.content:GetHeight() or 0) - (t.scroll:GetHeight() or 0) - (t.scroll:GetVerticalScroll() or 0)
        Motion.To(f, "fade:" .. i, "alpha", below > 4 and 1 or 0, "fade", ApplyFade, t)
    end
end
function f.Fade(parent, scroll, content)
    local over = CreateFrame("Frame", nil, parent)
    over:SetPoint("BOTTOMLEFT", scroll, "BOTTOMLEFT")
    over:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT")
    over:SetHeight(FADE_H)
    over:SetFrameLevel(scroll:GetFrameLevel() + 30)
    local t = over:CreateTexture(nil, "OVERLAY")
    t:SetAllPoints()
    t:SetTexture(FLAT)
    if CreateColor then t:SetGradient("VERTICAL", CreateColor(0.05, 0.05, 0.05, 0.95), CreateColor(0.05, 0.05, 0.05, 0)) end
    t:SetAlpha(0)
    t:Hide()
    t.scroll, t.content = scroll, content
    fades[#fades + 1] = t
    scroll:HookScript("OnVerticalScroll", f.Fades)
end
f.Fade(f, f.scroll, f.content)

---------------------------------------------------------------------------
-- The players: who is rated, in the order of the party frames, you alone when solo
---------------------------------------------------------------------------
local guids = {}
local function ByFrame(a, b)
    local x, y = PR.Get(a, "game.frameOrder") or 99, PR.Get(b, "game.frameOrder") or 99
    if x ~= y then return x < y end
    return a < b
end
local function Players()
    for k = #guids, 1, -1 do guids[k] = nil end
    for guid in PR.EachPlayer() do
        if PR.Get(guid, "game.unit") then guids[#guids + 1] = guid end
    end
    table.sort(guids, ByFrame)
    for k = #guids, 6, -1 do guids[k] = nil end
    if not guids[1] and PR.myGUID then guids[1] = PR.myGUID end
    return guids
end
function PR.DungeonPanelPlayers() return guids end

---------------------------------------------------------------------------
-- The bands and the tiles
---------------------------------------------------------------------------
local selected                       -- the dungeon the side panel shows (its name)
local tiles = {}                     -- by dungeon name
local folded = {}                    -- [band id] = true while folded (the setting dungeonFolded)
local BAND_IDS = {}
for i, b in ipairs(PR.DUNGEON_BANDS) do BAND_IDS[b[1] .. "-" .. b[2]] = i end
PR.SettingFrom("dungeonFolded", { known = function(name) return BAND_IDS[name] ~= nil end })

local picked = false                 -- a click chose it: kept for the session; else the window chooses as it opens
local Redraw
local function Select(self)
    if selected == self.d.name then return end
    selected, picked = self.d.name, true
    PR.CloseQuestPanel(f)            -- a quest or a boss of the dungeon before
    PR.CloseBossPanel()
    Redraw()
end
-- What the mouse list says of a tile and a lamp: a click selects, another selection puts it back
local function SelectSpec(name)
    return { click = Select, does = "select", tip = function() return false end,
             state = function(self) return selected == self.d.name end,
             remember = function() return selected end,
             undo = function(_, was) if was and tiles[was] then Select(tiles[was]) end end,
             -- the mouse list names one kind of place, whichever dungeon
             name = function() return name end }
end
local function Edge(parent, layer, c, size)
    local e = {}
    for i, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local x = parent:CreateTexture(nil, layer)
        x:SetColorTexture(c[1], c[2], c[3], 1)
        if i <= 2 then
            x:SetPoint(side .. "LEFT", parent, side .. "LEFT", -size, i == 1 and size or -size)
            x:SetPoint(side .. "RIGHT", parent, side .. "RIGHT", size, i == 1 and size or -size)
            x:SetHeight(size)
        else
            x:SetPoint("TOP" .. side, parent, "TOP" .. side, side == "LEFT" and -size or size, size)
            x:SetPoint("BOTTOM" .. side, parent, "BOTTOM" .. side, side == "LEFT" and -size or size, -size)
            x:SetWidth(size)
        end
        e[i] = x
    end
    return e
end

-- The gold rim of the dungeon selected, around its tile or its lamp
local function Rim(parent)
    local rim = Edge(parent, "OVERLAY", GOLD, SEL)
    rim.SetShown = function(self, on) for _, x in ipairs(self) do x:SetShown(on) end end
    rim:SetShown(false)
    return rim
end

-- A dungeon's painting on a frame (r.art) and a second copy of it over it (r.copy): Forever's multiplied ("Rich"; the game
-- multiplies at full strength whatever the copy's alpha, measured on Holger's screenshot, 22 Dec 2026), a dark classic one's
-- added; edge: the frame's edge around it. The tiles' and the side panel's
local function Painting(r, edge)
    r.artEdge = edge or 0
    r.art, r.copy = r:CreateTexture(nil, "BACKGROUND", nil, 1), r:CreateTexture(nil, "BACKGROUND", nil, 2)
    for _, x in ipairs({ r.art, r.copy }) do
        x:SetPoint("TOPLEFT", r.artEdge, -r.artEdge)
        x:SetPoint("BOTTOMRIGHT", -r.artEdge, r.artEdge)
    end
end
local function Paint(r, name)
    local file, shape, lift = PR.DungeonArt(name)
    local left, right, top, bottom = PR.DungeonArtCoords(shape, r:GetWidth() - 2 * r.artEdge, r:GetHeight() - 2 * r.artEdge)
    for _, x in ipairs({ r.art, r.copy }) do
        if file then x:SetTexture(file) end
        x:SetTexCoord(left, right, top, bottom)
    end
    r.copy:SetBlendMode(lift and "ADD" or "MOD")
    r.copy:SetAlpha(lift or 1)                                    -- snap: how much of itself is added, by the painting
    r.copy:SetShown(lift ~= 0)
end
f.Painting, f.Paint = Painting, Paint

local function MakeTile(d, parent)
    local t = CreateFrame("Button", nil, parent)
    t.d = d
    t:SetSize(TILE_W, TILE_H)
    t.frame = t:CreateTexture(nil, "BACKGROUND", nil, -2)
    t.frame:SetAllPoints()
    t.frame:SetColorTexture(FRAME_C[1], FRAME_C[2], FRAME_C[3], 1)
    t.ground = t:CreateTexture(nil, "BACKGROUND", nil, -1)
    t.ground:SetPoint("TOPLEFT", EDGE, -EDGE)
    t.ground:SetPoint("BOTTOMRIGHT", -EDGE, EDGE)
    t.ground:SetColorTexture(GROUND[1], GROUND[2], GROUND[3], 1)
    Painting(t, EDGE)
    Paint(t, d.name)
    -- darker at the top, behind the texts: from .55 at the top to .22 a little under halfway, then to none at the bottom
    -- (Holger, 22 Dec 2026: "C, Lighter"; .72, .35 and .05 until 341-alpha)
    t.shadeTop, t.shadeLow = t:CreateTexture(nil, "BORDER"), t:CreateTexture(nil, "BORDER")
    t.shadeTop:SetPoint("TOPLEFT", EDGE, -EDGE)
    t.shadeTop:SetPoint("TOPRIGHT", -EDGE, -EDGE)
    t.shadeTop:SetHeight((TILE_H - 2 * EDGE) * 0.45)
    t.shadeLow:SetPoint("TOPLEFT", t.shadeTop, "BOTTOMLEFT")
    t.shadeLow:SetPoint("BOTTOMRIGHT", -EDGE, EDGE)
    for _, x in ipairs({ t.shadeTop, t.shadeLow }) do x:SetTexture(FLAT) end
    if CreateColor then
        t.shadeTop:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0.22), CreateColor(0, 0, 0, 0.55))
        t.shadeLow:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0), CreateColor(0, 0, 0, 0.22))
    end
    -- the levels at the top right, the name beside them on two lines at most, a split part on the second
    t.range = t:CreateFontString(nil, "OVERLAY", "AllSetDungeonLine")
    t.range:SetPoint("TOPRIGHT", t, "TOPRIGHT", -6, -6)
    t.range:SetText(d.start == d.last and tostring(d.start) or (d.start .. "-" .. d.last))
    local base, part = PR.DungeonNameParts(d.name)
    t.name = PR.WrapText(t, "AllSetDungeonName", TILE_W - 12 - math.ceil(t.range:GetStringWidth() or 0) - 6)
    t.name:SetPoint("TOPLEFT", t, "TOPLEFT", 6, -5)
    t.name:SetText(base)
    if part then
        t.part = t:CreateFontString(nil, "OVERLAY", "AllSetDungeonPart")
        t.part:SetText("(" .. part .. ")")
        t.part:SetPoint("TOPLEFT", t.name, "BOTTOMLEFT", 0, -1)
    end
    -- the readiness bar along the bottom edge, on a thinner track
    t.ready = Bar(t, TILE_W - 2 * EDGE, RD_H, TRACK_H)
    t.ready.track:SetPoint("BOTTOMLEFT", t, "BOTTOMLEFT", EDGE, EDGE)
    t.lit = t:CreateTexture(nil, "HIGHLIGHT")
    t.lit:SetAllPoints()
    t.lit:SetColorTexture(1, 1, 1, 0.08)
    t.lit:SetBlendMode("ADD")
    t.rim = Rim(t)
    PR.Mouse(t, SelectSpec("Dungeon tile"))
    return t
end

-- A band's header row: the arrow, the name, the rule along its foot; a click folds or opens it
local function Arrow(parent)
    local a = CreateFrame("Frame", nil, parent)
    a:SetSize(ARROW, ARROW)
    a.down, a.right = {}, {}
    for i, n in ipairs(ARROW_ROWS) do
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
local function Rule(parent, width)
    local r = CreateFrame("Frame", nil, parent)
    r:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 0, 0)
    r:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
    r:SetHeight(1)
    local c, e = RULE_C, math.floor(width * 0.18 + 0.5)
    r.left, r.mid, r.right = r:CreateTexture(nil, "ARTWORK"), r:CreateTexture(nil, "ARTWORK"), r:CreateTexture(nil, "ARTWORK")
    r.left:SetColorTexture(1, 1, 1, 1)
    r.right:SetColorTexture(1, 1, 1, 1)
    r.mid:SetColorTexture(c[1], c[2], c[3], c[4])
    r.left:SetPoint("TOPLEFT"); r.left:SetPoint("BOTTOMLEFT"); r.left:SetWidth(e)
    r.right:SetPoint("TOPRIGHT"); r.right:SetPoint("BOTTOMRIGHT"); r.right:SetWidth(e)
    r.mid:SetPoint("TOPLEFT", r.left, "TOPRIGHT"); r.mid:SetPoint("BOTTOMRIGHT", r.right, "BOTTOMLEFT")
    if CreateColor then
        r.left:SetGradient("HORIZONTAL", CreateColor(c[1], c[2], c[3], 0), CreateColor(c[1], c[2], c[3], c[4]))
        r.right:SetGradient("HORIZONTAL", CreateColor(c[1], c[2], c[3], c[4]), CreateColor(c[1], c[2], c[3], 0))
    end
    return r
end
f.Rule = Rule                            -- the side panel's too
local function Fold(self)
    local b = self.band
    folded[b.id] = not folded[b.id] or nil
    local names = {}
    for id in pairs(folded) do names[id] = true end
    PR.SetSetting("dungeonFolded", names)
    Redraw()
end
local function Lamp(parent)
    local l = CreateFrame("Button", nil, parent)
    l:SetSize(LAMP_W, LAMP_H)
    l.edge = l:CreateTexture(nil, "BACKGROUND")
    l.edge:SetColorTexture(0, 0, 0, 1)
    l.edge:SetPoint("TOPLEFT", l, "TOPLEFT", -1, 1)
    l.edge:SetPoint("BOTTOMRIGHT", l, "BOTTOMRIGHT", 1, -1)
    l.fill = l:CreateTexture(nil, "ARTWORK")
    l.fill:SetAllPoints()
    l.fill:SetColorTexture(LAMP_NONE[1], LAMP_NONE[2], LAMP_NONE[3], 1)
    l.shine = l:CreateTexture(nil, "ARTWORK", nil, 1)
    l.shine:SetColorTexture(1, 1, 1, 0.22)
    l.shine:SetPoint("TOPLEFT"); l.shine:SetPoint("TOPRIGHT")
    l.shine:SetHeight(1)
    l.rim = Rim(l)
    PR.Mouse(l, SelectSpec("Dungeon lamp"))
    return l
end
local function MakeBand(i, spec)
    local b = { id = spec[1] .. "-" .. spec[2], name = "Level " .. spec[1] .. " to " .. spec[2], index = i, list = {},
                lamps = {} }
    b.head = CreateFrame("Button", nil, f.content)
    b.head:SetSize(GRID_W, BAND_H)
    b.head.band = b
    b.arrow = Arrow(b.head)
    b.arrow:SetPoint("LEFT", b.head, "LEFT", 0, 0)
    b.label = b.head:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    b.label:SetPoint("LEFT", b.arrow, "RIGHT", ARROW_GAP, 0)
    b.label:SetText(b.name)
    b.rule = Rule(b.head, GRID_W)
    b.box = CreateFrame("Frame", nil, f.content)
    -- SEL bigger than the tiles' area on every side, so a selected tile's gold rim (2 outside it) isn't clipped
    b.box:SetPoint("TOPLEFT", b.head, "BOTTOMLEFT", -SEL, -BAND_GAP + SEL)
    b.box:SetSize(GRID_W + 2 * SEL, 2 * SEL)
    b.box:SetClipsChildren(true)
    b.lampRow = CreateFrame("Frame", nil, b.head)
    b.lampRow:SetAllPoints()
    b.lampRow:SetAlpha(0)
    b.lampRow:Hide()
    PR.Mouse(b.head, { click = Fold, does = "toggle", state = function(self) return folded[self.band.id] == true end,
                       tip = function() return false end,
                       -- the mouse list names one kind of place, whichever band
                       name = function() return "Level band" end })
    return b
end
for i, spec in ipairs(PR.DUNGEON_BANDS) do bands[i] = MakeBand(i, spec) end

-- The arrow: down while open, right while folded
local function PointArrow(a, open)
    for i = 1, #a.down do
        a.down[i]:SetShown(open)                                  -- snap: the arrow turns at the click, as the game's
        a.right[i]:SetShown(not open)                             -- snap: the arrow turns at the click, as the game's
    end
end


-- A tile's rating as drawn: its grade and whether nobody gets experience there (read from outside)
function PR.DungeonTileRating(tile)
    local r = PR.DungeonRating(tile.d, guids)
    return r and { grade = r.grade, nobodyXp = r.nobodyXp } or nil
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local shownFaction                   -- the faction the bands are laid out for
local list = {}                      -- the dungeons shown, by band and start

local function Faction()
    local fac = PR.myGUID and PR.Get(PR.myGUID, "game.faction")
    return (fac == "Alliance" or fac == "Horde") and fac or nil
end

-- The bands laid out for a faction: each dungeon's tile in its band's box, COLS to a row
local function Layout(faction)
    shownFaction = faction or "both"
    list = PR.DungeonsFor(faction)
    for _, t in pairs(tiles) do t:Hide() end
    for _, b in ipairs(bands) do
        for k = #b.list, 1, -1 do b.list[k] = nil end
        for _, l in ipairs(b.lamps) do l:Hide() end
    end
    for _, d in ipairs(list) do
        local b = bands[PR.DungeonColumn(d.start)]
        b.list[#b.list + 1] = d
        local k = #b.list
        local t = tiles[d.name] or MakeTile(d, b.box)
        tiles[d.name] = t
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", b.box, "TOPLEFT", SEL + ((k - 1) % COLS) * (TILE_W + GAP), -SEL - math.floor((k - 1) / COLS) * ROW)
        t:Show()
        local l = b.lamps[k] or Lamp(b.lampRow)
        b.lamps[k] = l
        l.d = d
        l:ClearAllPoints()
        l:SetPoint("TOPLEFT", b.lampRow, "TOPLEFT", LAMP_X + (k - 1) * LAMP_STEP, -(BAND_H - LAMP_H) / 2)
        l:Show()
    end
    for _, b in ipairs(bands) do
        b.rows = math.ceil(#b.list / COLS)
        b.full = math.max(0, b.rows * ROW - GAP)        -- the tiles' height when open
        b.head:SetShown(#b.list > 0)
    end
end

local function DrawTile(t, r)
    local key = "d:" .. t.d.name
    local none = r and r.nobodyXp
    local dim = none
    Motion.To(f, key, "alpha", dim and DIM or 1, "fade", ApplyAlpha, t)
    Say(t.name, key .. ":name", t.name:GetText() or "", dim and GREY or WHITE)
    if t.part then Say(t.part, key .. ":part", t.part:GetText() or "", dim and GREY or WHITE) end
    Say(t.range, key .. ":range", t.range:GetText() or "", dim and GREY or GOLD)
    -- a red one whole: most red dungeons score 0 and would show no bar
    local share = r and (r.grade == "bad" and not none and 1 or r.score / 100) or 0
    Fill(t.ready, key .. ":ready", share, none and BAR_NONE or PR.GRADE_BAR[r and r.grade or "bad"])
end
local function DrawLamp(l, r, key)
    local c = (r and not r.nobodyXp) and PR.GRADE_BAR[r.grade] or LAMP_NONE
    Colour(key, l.fill, c)
end

-- The header's words: the count, and who stands in
local function StandInsLine(n, players, stand)
    if not stand[1] then return "" end
    local who = n == 1 and "you" or ("your " .. n)
    return ("Rated as a party of five: %s and %d stand-in%s at level %d"):format(who, #stand, #stand == 1 and "" or "s",
                                                                             stand[1].level)
end
PR.DungeonStandInsLine = StandInsLine

-- The dungeon the window opens on while no click chose one: the highest the party is ready for, green before orange, where
-- somebody gets experience; else the lowest that still gives some; else the last
local function Best(players, members)
    local green, orange, first
    for _, d in ipairs(list) do
        local r = PR.DungeonRating(d, players, members)
        if r and not r.nobodyXp then
            first = first or d
            if r.grade == "good" then green = d elseif r.grade == "warn" then orange = d end
        end
    end
    return (green or orange or first or list[#list]).name
end

local opening = false                -- while the window opens: the side panel is drawn in place, and may choose
Redraw = function()
    local players = Players()
    local faction = Faction() or "both"
    if faction ~= shownFaction then Layout(faction ~= "both" and faction or nil) end
    for id in pairs(folded) do folded[id] = nil end
    for id in pairs(PR.Setting("dungeonFolded") or {}) do folded[id] = true end
    local members = PR.DungeonMembers(players)
    if not (selected and tiles[selected] and tiles[selected]:IsShown()) or (opening and not picked) then
        selected = Best(players, members)
    end
    for _, b in ipairs(bands) do
        for k, d in ipairs(b.list) do
            tiles[d.name].rim:SetShown(d.name == selected)        -- snap: the selection, at once
            b.lamps[k].rim:SetShown(d.name == selected)           -- snap: as above
            local r = PR.DungeonRating(d, players, members)
            DrawTile(tiles[d.name], r)
            DrawLamp(b.lamps[k], r, "lamp:" .. d.name)
        end
    end
    -- the header
    local stand = PR.DungeonStandIns(members)
    local text = (#players == 1 and "You're ready for %d of %d dungeons" or "Your party is ready for %d of %d dungeons")
        :format(PR.DungeonReadyCount(list, players, members))
    Say(f.count, "count", text, GOLD)
    local line = StandInsLine(#players, players, stand)
    Say(f.stand, "stand", line, STAND_GREY)
    f.count:ClearAllPoints()                                      -- snap: the count centred with or without its line
    f.count:SetPoint("CENTER", f.header, "CENTER", 0, line ~= "" and 7 or 0)   -- snap: as above
    -- the bands: each under the one above, a folded one only its header row
    local y = BODY_TOP
    for _, b in ipairs(bands) do
        if b.list[1] then
            local key = "band:" .. b.id
            local open = not folded[b.id]
            PointArrow(b.arrow, open)
            Motion.To(f, key .. ":tiles", "h", open and b.full or 0, "layout", ApplyBoxH, b)
            Motion.To(f, key .. ":tiles", "alpha", open and 1 or 0, "fade", ApplyBoxAlpha, b)
            Motion.To(f, key .. ":lamps", "alpha", open and 0 or 1, "fade", ApplyShownAlpha, b.lampRow)
            y = y + BAND_H + BAND_GAP + (open and (b.rows * ROW + BAND_FOOT) or 0)
        end
    end
    ApplyBands()                                                  -- a band that came or went with the faction
    Motion.To(f, "content", "height", y, "layout", ApplyContentHeight, f.content)
    local h = BodyHeight()
    f.scroll:SetHeight(h)                                         -- snap: by the screen's height alone
    f.SyncBar(f.scroll, f.content)
    f:SetHeight(TOP + HEAD_H + SEP + h + FOOT)                    -- snap: as above
    f.side.SetRoom(TOP + HEAD_H + SEP + h + FOOT)
    f.side.Draw(tiles[selected].d, players, members, opening)
    f.Fades()
    if f.PaintView then f.PaintView() end
end

local function Update()
    for _, guid in ipairs(Players()) do PR.RefreshMember(guid) end
end

-- Tell the watch what it shows (Watch.lua): every player in it, so their changes come within 2 s; while the quest panel is
-- open beside it, their quests, counts and that quest's page too
local QUEST_ROWS = { questList = true, questsDone = true, questCounts = true }
function f.ReportShowing(now)
    local open = f:IsShown()
    local quest = open and PR.QuestPanelShows(f) or nil
    PR.Showing("dungeons", open and guids or nil, quest and QUEST_ROWS or nil, open and f:IsMouseOver() or false, now, quest)
end

function f.Tick()
    if not f:IsShown() then return end
    Update()
    Redraw()
    f.ReportShowing()
    PR.RefreshQuestPanel()
    PR.RefreshBossPanel()
end
PR.RefreshDungeonPanel = f.Tick
function f.Refresh() if f:IsShown() then Redraw() end end          -- a quest's or a boss's light (QuestPanel.lua, BossPanel.lua)

-- The View button and its menu (Menu.lua's PR.NewViewMenu, the party panel's): Expand all and Collapse all for the level
-- bands shown (the setting dungeonFolded, the bands gliding as for one band's click)
do
    local v = PR.NewViewMenu(f, { name = "AllSetDungeonViewMenu", setting = "dungeonFolded", refresh = function() Redraw() end,
                                  ids = function()
                                      local out = {}
                                      for _, b in ipairs(bands) do if b.list[1] then out[#out + 1] = b.id end end
                                      return out
                                  end })
    f.view, f.viewMenu, f.PaintView = v.button, v.menu, v.Paint
end

local acc = 0
f:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (elapsed or 0)
    if acc >= 0.5 then
        acc = 0
        PR.Guard("dungeon panel", f.Tick)
    end
end)

-- The selected dungeon (its name); the tiles drawn (by name), the bands (in order) and whether one is folded,
-- for the tests
function PR.DungeonPanelSelected() return selected end
function PR.DungeonPanelTiles() return tiles end
function PR.DungeonPanelBands() return bands end
function PR.DungeonBandFolded(id) return folded[id] == true end

-- The list scrolled to the dungeon selected when it is out of sight as the window opens: a frame later, once the game
-- knows how far the list scrolls
local function ShowSelected()
    PR.Later("dungeonScroll", 0, function()
        local t = f:IsShown() and tiles[selected]
        if not (t and t:IsVisible()) then return end
        local top, bottom, tTop, tBottom = f.scroll:GetTop(), f.scroll:GetBottom(), t:GetTop(), t:GetBottom()
        if not (top and bottom and tTop and tBottom) or (tBottom >= bottom and tTop <= top) then return end
        local want = f.scroll:GetVerticalScroll() + (top + bottom - tTop - tBottom) / 2
        f.scroll:SetVerticalScroll(math.max(0, math.min(f.content:GetHeight() - f.scroll:GetHeight(), want)))
    end)
end

-- Opens it: at at ({ x, y }, its top left from the screen's bottom left: the window's place when it switches tabs), else
-- where it was left, else beside anchor, else in the middle
function PR.ShowDungeonPanel(anchor, at)
    PR.Call("RefreshSelf")
    f:ClearAllPoints()
    local pos = at or PR.Setting("partyPanelPos")
    if pos then f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.x, pos.y)
    elseif anchor then f:SetPoint("TOPRIGHT", anchor, "BOTTOMLEFT", 0, 0)
    else f:SetPoint("CENTER") end
    f:Show()
    PR.ToFront(f)
    -- what it already knows is drawn in place: nothing moves while it opens
    Motion.Hold(f, true)
    opening = true
    Update()
    Redraw()
    opening = false
    Motion.Hold(f, false)
    ShowSelected()
    f.ReportShowing(true)
end
function PR.HideDungeonPanel() f:Hide() end
function PR.ToggleDungeonPanel(anchor)
    if f:IsShown() then PR.HideDungeonPanel() else PR.ShowDungeonPanel(anchor) end
end
f:HookScript("OnHide", function()
    Motion.Settle(f)
    PR.CloseQuestPanel(f)
    PR.CloseBossPanel()
    f.ReportShowing()
end)
