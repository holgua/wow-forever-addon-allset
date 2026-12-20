-- Layer: presentation
-- AllSet: the dungeon panel (Holger, 20 Dec 2026, refine/dungeon-panel/brief.md in the project files; the look: the
-- mock-up https://claude.ai/artifact/3cSrWicHJdY5Ghx42AwjSx, grid round 4). `/allset dungeons` opens it, alone or in a
-- party, for either faction. The window "Dungeons": the top bar, one tile per party member in the order of the party
-- frames, centred; then the grid, the faction's dungeons in level columns (PR.DUNGEON_BANDS), each in the column of
-- its start level, by start, then by last level.
--   A dungeon's tile (144 x 66): its painting scaled up to cover it, "Rich" (a second copy multiplied over it, darker at
--   the top behind the texts); the name white in Morpheus, a split part in brackets smaller ("Dire Maul (East)"); under
--   it the levels in gold and the zone; the party's readiness for it as a bar along the bottom edge, as long as the
--   score, in its grade's colour (DungeonRating.lua judges, this only draws). Dimmed (.42, texts grey) when nobody in
--   the party gets experience there any more or its grade is red (then slightly red too). Its hover: the name, Levels, Readiness, Hardest
--   pull, Highest boss, Runs, Quests, No experience, and why it is dimmed. A click selects it (a gold rim); nothing
--   more yet.
--   A player's tile (150 wide): the role, the name in its class colour (the bars go under it however it wraps), the
--   level; readiness as a thin bar in its grade's colour, the experience under it (rested in blue), no numbers; one
--   line: the check that holds the player back most (in its colour), else the readiness phrase, "Offline for 28 min"
--   or "No AllSet". No words for missing roles (Holger in game, 20 Dec 2026). Its hover: Role, Level, Location,
--   Readiness, Experience, Hearthstone, Quests ready, Holds back; a click opens that player's details panel.
-- It moves (Motion.lua): a party change glides the bars and fades the tiles between dimmed and not; a player's tile
-- fades in and out and the others move to stay centred. Opening it draws in place. Reads only the cache and the rules.
local _, ns = ...
local PR = ns.PR
local Motion = PR.Motion

local TILE_W, TILE_H, GAP = 144, 66, 4    -- a dungeon's tile, the space between two tiles and two columns
local HEAD_H = 16                         -- a column's level heading and its space to the first tile
local PAD = 12                            -- the window's edge to the grid
local TOP = 28                            -- the title bar
local BAR_GAP = 10                        -- the top bar to the grid
local PLAYER_W, PLAYER_GAP = 150, 6       -- a player's tile, the space between two
local IN = 5                              -- a player's tile's edge to what it shows
local THIN = 3                            -- a player's thin bars
local ROLE = 11                           -- the role's disc
local EDGE = 1                            -- a dungeon tile's frame
local RD_H = 6                            -- a dungeon tile's readiness bar
local DIM = 0.42                          -- a dimmed tile
local RED_A = 0.3                         -- the red over a red tile's painting
local SEL = 2                             -- the selected tile's gold rim

local WHITE, GOLD, GREY = { 1, 1, 1 }, { 1, 0.82, 0 }, { 0.62, 0.62, 0.62 }
local ZONE = { 0.85, 0.82, 0.75 }
local MUTED = PR.HOVER.MUTED
local FRAME_C = { 0.29, 0.23, 0.16 }      -- a tile's bronze edge
local GROUND = { 0.14, 0.11, 0.08 }       -- a tile's ground under the painting
local RED_C = { 0.75, 0.05, 0.02 }        -- the red over a red tile
local TRACK = { 0, 0, 0, 0.55 }           -- an empty bar
local XP_C, RESTED_C = { 0.58, 0.0, 0.55 }, { 0.0, 0.39, 0.88 }    -- the game's experience bar's colours
local ROLE_WORD = { TANK = "Tank", HEALER = "Healer", DAMAGER = "Damage" }
local FLAT = "Interface\\Buttons\\WHITE8x8"

-- The fonts: Morpheus, the game's own, for the names (it swaps it by locale itself), 11 and its part about 72%; the
-- levels and zone under it in the game's UI font at 9 (Holger in game, 20 Dec 2026: the name a size larger, the line
-- under it a size smaller)
local nameFont = CreateFont("AllSetDungeonName")
nameFont:SetFont("Fonts\\MORPHEUS.TTF", 11, "")
local partFont = CreateFont("AllSetDungeonPart")
partFont:SetFont("Fonts\\MORPHEUS.TTF", 8, "")
local lineFont = CreateFont("AllSetDungeonLine")
lineFont:SetFont("Fonts\\FRIZQT__.TTF", 9, "")
for _, font in ipairs({ nameFont, partFont, lineFont }) do
    if font.SetShadowOffset then font:SetShadowOffset(1, -1); font:SetShadowColor(0, 0, 0, 1) end
end

-- The paintings: the game's dungeon backgrounds (Interface/LFGFrame) and Forever's loading screens, by file ID where
-- known (Holger's thread, 20 Dec 2026; in game: Hall of Thanes, Ruins of Lordaeron, Blackmaw Hold, The Drowned City
-- and The Deadmines draw; the rest is on the in-game list in docs/TESTING.md)
local LFG = "Interface\\LFGFrame\\UI-LFG-BACKGROUND-"
PR.DUNGEON_ART = {
    ["Hall of Thanes"] = 7963781, ["Ruins of Lordaeron"] = 7963782, ["Excavation Site"] = 7963777,
    ["City of Dalaran"] = 7963775, ["The Drowned City"] = 7963741, ["Krol'Dok Stronghold"] = 7963780,
    ["Alcaz Island Prison"] = 7963734, ["Blackmaw Hold"] = 7963784, ["Shaper's Terrace"] = 7963783,
    ["Ragefire Chasm"] = 340682, ["Wailing Caverns"] = 340702, ["The Deadmines"] = LFG .. "Deadmines",
    ["Shadowfang Keep"] = 340687, ["Blackfathom Deeps"] = 340655, ["The Stockade"] = 340688,
    ["Gnomeregan"] = 340665, ["Razorfen Kraul"] = 340684, ["Scarlet Monastery"] = 340685, ["Razorfen Downs"] = 340683,
    ["Uldaman"] = 340697, ["Zul'Farrak"] = 340704, ["Maraudon"] = 340677, ["Sunken Temple"] = 340690,
    ["Blackrock Depths"] = 340656, ["Blackrock Spire"] = 340657, ["Dire Maul"] = 340663, ["Stratholme"] = 340689,
    ["Scholomance"] = 340686,
}
-- Where the painting sits in its file (left, right, top, bottom) and its width over its height in pixels: the game's
-- dungeon backgrounds are 512 x 256 files, the Dungeon Finder showing their left 330 (its frame is that wide);
-- Forever's loading screens are taken as 16:9 paintings filling the file; Shaper's Terrace's loading screen has a
-- frame and the logo, the painting cut out of it. Last, how strong the multiplied copy is ("Rich"): the game's
-- backgrounds are darker paintings, so theirs is weaker (Holger in game, 20 Dec 2026: "the classic dungeon images seem
-- much darker"). Measured in game is still to do (docs/TESTING.md).
PR.DUNGEON_ART_SHAPE = {
    lfg = { 0, 330 / 512, 0, 1, 330 / 256, 0.25 },
    screen = { 0, 1, 0, 1, 16 / 9, 0.6 },
    ["Shaper's Terrace"] = { 0.1, 0.9, 0.12, 0.72, 16 / 9 * 0.8 / 0.6, 0.6 },
}
-- A dungeon's painting: by its name, else by the name without its part; and where it sits in its file
function PR.DungeonArt(name)
    local base = PR.DungeonNameParts(name)
    local file = PR.DUNGEON_ART[name] or PR.DUNGEON_ART[base]
    local shape = PR.DUNGEON_ART_SHAPE[name]
        or ((type(file) == "string" or (type(file) == "number" and file < 1000000)) and PR.DUNGEON_ART_SHAPE.lfg)
        or PR.DUNGEON_ART_SHAPE.screen
    return file, shape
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
f.window = window
if window and ButtonFrameTemplate_HideButtonBar then ButtonFrameTemplate_HideButtonBar(f) end
if window and ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(f) end
local GRID_W = #PR.DUNGEON_BANDS * (TILE_W + GAP) - GAP
f:SetSize(GRID_W + 2 * PAD, 400)
PR.Stacked(f)
f:SetClampedToScreen(true)
f:EnableMouse(true)
f:Hide()
if not window then PR.WindowBackdrop(f, 0.05, 0.05, 0.07, 0.96) end
tinsert(UISpecialFrames, "AllSetDungeonPanel")     -- Esc closes it
PR.MouseDragSaved(f, "dungeonPanelPos")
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
f.title:SetText("Dungeons")

-- Motion's Apply functions
local function ApplyAlpha(r, a) r:SetAlpha(a) end
local function ApplyWidth(t, w) t:SetWidth(math.max(0.01, w)); t:SetShown(w > 0.5) end
local function ApplyX(r, x) r.drawnX = x; r:SetPoint("TOPLEFT", r.parentFrame, "TOPLEFT", x, r.drawnY or 0) end
local function ApplyRed(t, v) t.cr = v; t:SetColorTexture(v, t.cg or 0, t.cb or 0) end
local function ApplyGreen(t, v) t.cg = v; t:SetColorTexture(t.cr or 0, v, t.cb or 0) end
local function ApplyBlue(t, v) t.cb = v; t:SetColorTexture(t.cr or 0, t.cg or 0, v) end
local function ApplyHeight(r, h) r:SetHeight(h) end
local function ApplyInset(_, top)
    if f.window and f.Inset then
        f.Inset:ClearAllPoints()
        f.Inset:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -top)
        f.Inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, 4)
    end
end
local function Colour(key, t, c)
    Motion.To(f, key, "red", c[1], "color", ApplyRed, t)
    Motion.To(f, key, "green", c[2], "color", ApplyGreen, t)
    Motion.To(f, key, "blue", c[3], "color", ApplyBlue, t)
end
local function Say(fs, key, text, c) Motion.Text(f, key, fs, text, "text", c[1], c[2], c[3]) end

-- A bar: a dark track and its fill (the fill's width and colour glide)
local function Bar(parent, w, h)
    local track = parent:CreateTexture(nil, "ARTWORK", nil, 1)
    track:SetColorTexture(TRACK[1], TRACK[2], TRACK[3], TRACK[4])
    track:SetSize(w, h)
    local fill = parent:CreateTexture(nil, "ARTWORK", nil, 3)
    fill:SetPoint("TOPLEFT", track, "TOPLEFT")
    fill:SetHeight(h)
    fill:SetWidth(0.01)
    fill:Hide()
    return { track = track, fill = fill, w = w }
end
local function Fill(bar, key, share, c)
    Motion.To(f, key, "width", bar.w * math.max(0, math.min(1, share or 0)), "bar", ApplyWidth, bar.fill)
    if c then Colour(key, bar.fill, c) end
end

f.bar = CreateFrame("Frame", nil, f)               -- the top bar: the players' tiles
f.bar:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -TOP)
f.bar:SetSize(GRID_W, 40)
f.grid = CreateFrame("Frame", nil, f)
f.grid:SetSize(GRID_W, 100)
f.heads = {}
for i, band in ipairs(PR.DUNGEON_BANDS) do
    local h = f.grid:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    h:SetPoint("TOP", f.grid, "TOPLEFT", (i - 1) * (TILE_W + GAP) + TILE_W / 2, 0)
    h:SetText(band[1] .. "-" .. band[2])
    f.heads[i] = h
end

---------------------------------------------------------------------------
-- The players: who is shown, in the order of the party frames, you alone when solo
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

local function NameOf(guid) return PR.Get(guid, "game.displayName") or PR.Get(guid, "game.name") or "Unknown" end
local function FirstName(guid)
    local n = NameOf(guid)
    return type(n) == "string" and not PR.Secret(n) and n:match("^[^%s%-]+") or n
end
local function ClassColour(guid)
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[PR.Get(guid, "game.classFile") or ""]
    return c and { c.r, c.g, c.b } or WHITE
end
local function RoleOf(guid)
    local r = PR.Get(guid, "game.role")
    return type(r) == "string" and not PR.Secret(r) and ROLE_WORD[r] and r or nil
end

-- The words of the check that holds a player back most: its key as the readiness hover says it and its value
-- ("Drinks 4 (min. 10)", "Repair All Items 18%"), and its grade; worked out again only when the player's readiness
-- changed (PR.ReadinessStamp)
local held = {}
function PR.HoldsBack(guid)
    local stamp = PR.ReadinessStamp(guid)
    local h = held[guid]
    if h and h.stamp == stamp then return h.text, h.grade end
    local w = stamp and PR.ReadinessWorst(guid)
    local text, grade
    if w then
        local T = PR.READINESS_TIP
        local e = T.Entries({ w })[1]
        local m = T.Model(guid)
        local value = PR.ReadinessTipValue(guid, e, m)
        T.Back(guid)
        local label = (T.alone[e.key]) or T.labels[e.key] or PR.CheckKey(guid, e.check)
        local v = type(value) == "table" and value[1] and table.concat(value, " ") or nil
        text, grade = v and (label .. " " .. v) or label, w.grade
    end
    held[guid] = { stamp = stamp, text = text, grade = grade }
    return text, grade
end

-- A player tile's line: its text and colour
local function PlayerLine(guid)
    local state = PR.State(guid)
    if state == "offline" then return PR.OfflineText(guid) or "Offline", GREY end
    if state == "missing" then return "No AllSet", GREY end
    if state == "checking" and guid ~= PR.myGUID then return PR.ROW_STATUS.pending, MUTED end
    local text, grade = PR.HoldsBack(guid)
    if text then return text, PR.GRADE_TEXT[grade] end
    local p = PR.ReadinessPhrase(guid)
    if p then return p.text, PR.GRADE_TEXT[p.grade] end
    return PR.ROW_STATUS.pending, MUTED
end
PR.DungeonPlayerLine = PlayerLine

---------------------------------------------------------------------------
-- A player's tile and its hover
---------------------------------------------------------------------------
local PlayerTip
local function PlayerEnter(self)
    if self.guid then PR.TooltipBeside(self, function(o, T) PR.Hover(T, PlayerTip(o.guid)) end, PR.HoverTip()) end
end
local function PlayerClick(self)
    if self.guid then PR.ShowDetailsPanel(self.guid, f) end
end

local function MakePlayer()
    local t = CreateFrame("Button", nil, f.bar, BackdropTemplateMixin and "BackdropTemplate" or nil)
    t.parentFrame = f.bar
    t:SetSize(PLAYER_W, 44)
    t:SetAlpha(0)
    t.ground = t:CreateTexture(nil, "BACKGROUND")
    t.ground:SetAllPoints()
    t.ground:SetColorTexture(GROUND[1], GROUND[2], GROUND[3], 0.9)
    t.edge = t:CreateTexture(nil, "BACKGROUND", nil, -1)
    t.edge:SetPoint("TOPLEFT", -EDGE, EDGE)
    t.edge:SetPoint("BOTTOMRIGHT", EDGE, -EDGE)
    t.edge:SetColorTexture(FRAME_C[1], FRAME_C[2], FRAME_C[3], 1)
    t.role = t:CreateTexture(nil, "ARTWORK")
    t.role:SetSize(ROLE, ROLE)
    t.role:SetPoint("TOPLEFT", t, "TOPLEFT", IN, -3)
    t.role:SetTexture("Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES")
    t.lvl = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    t.lvl:SetPoint("TOPRIGHT", t, "TOPRIGHT", -IN, -3)
    t.name = t:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    t.name:SetJustifyH("LEFT")
    t.name:SetWordWrap(true)
    t.ready = Bar(t, PLAYER_W - 2 * IN, THIN)
    t.xp = Bar(t, PLAYER_W - 2 * IN, THIN)
    t.xp.track:SetPoint("TOPLEFT", t.ready.track, "BOTTOMLEFT", 0, -2)
    t.rested = t:CreateTexture(nil, "ARTWORK", nil, 2)
    t.rested:SetColorTexture(RESTED_C[1], RESTED_C[2], RESTED_C[3], 1)
    t.rested:SetHeight(THIN)
    t.rested:SetWidth(0.01)
    t.rested:Hide()
    t.line = PR.WrapText(t, "GameFontHighlightSmall", PLAYER_W - 2 * IN)
    t.line:SetPoint("TOPLEFT", t.xp.track, "BOTTOMLEFT", 0, -4)
    t.who = true                     -- the mouse list names one kind of place, whoever's tile
    PR.Mouse(t, { enter = PlayerEnter, leave = function() PR.HideTips() end, click = PlayerClick, does = "opens",
                  name = function(self) return (self.guid and NameOf(self.guid) or "a player") .. "'s player tile" end })
    return t
end
local function ReleasePlayer(t) t:Hide(); t.guid = nil end
f.players = Motion.List(f, "p:", MakePlayer, ReleasePlayer, "enter", "leave")

-- A role's small round icon (the game's portrait role icons), hidden without a role
local function RoleIcon(tex, role)
    local coords = role and GetTexCoordsForRoleSmallCircle and { GetTexCoordsForRoleSmallCircle(role) }
    if coords and coords[1] then tex:SetTexCoord(coords[1], coords[2], coords[3], coords[4]) end
    tex:SetShown(role ~= nil)                                     -- snap: the role as the game shows it
end

local function DrawPlayer(t, guid, state)
    t.guid = guid
    local key = t.motionKey
    local role = RoleOf(guid)
    RoleIcon(t.role, role)
    local level = PR.Get(guid, "game.level")
    Say(t.lvl, key .. ":level", type(level) == "number" and tostring(level) or "", WHITE)
    -- the name after the role's disc (from the edge without a role), as wide as the level leaves; it may wrap, and the
    -- bars go under it however many lines it takes (Holger in game, 20 Dec 2026: a long name ran over the bars)
    local nameX = IN + (role and ROLE + 3 or 0)
    t.name:ClearAllPoints()                                       -- snap: the name's place follows the role as shown
    t.name:SetPoint("TOPLEFT", t, "TOPLEFT", nameX, -3)           -- snap: the name's place follows the role as shown
    t.name:SetWidth(PLAYER_W - nameX - IN - 3 - math.max(14, math.ceil(t.lvl:GetStringWidth() or 0)))  -- snap: as above
    Say(t.name, key .. ":name", NameOf(guid), ClassColour(guid))
    local nameH = math.max(ROLE, math.ceil(t.name:GetStringHeight() or 10))
    t.ready.track:ClearAllPoints()                                -- snap: the bars under the name as it wraps
    t.ready.track:SetPoint("TOPLEFT", t, "TOPLEFT", IN, -(3 + nameH + 4))  -- snap: the bars under the name as it wraps
    local n = PR.Readiness(guid)
    Fill(t.ready, key .. ":ready", n and n / 100 or 0, PR.GRADE_BAR[n and PR.ReadinessGradeFor(n) or "bad"])
    local xp = PR.Row(guid, "experience")
    local share, rest = 0, 0
    if xp and xp.known then
        share = xp.max and 1 or xp.share
        rest = xp.max and 0 or math.min(1 - share, (xp.rested or 0) / math.max(1, xp.total))
    end
    Fill(t.xp, key .. ":xp", share, XP_C)
    t.rested:ClearAllPoints()                                     -- snap: the stretch follows the fill as drawn
    t.rested:SetPoint("TOPLEFT", t.xp.fill, "TOPRIGHT")           -- snap: the stretch follows the fill as drawn
    Motion.To(f, key .. ":rested", "width", t.xp.w * rest, "bar", ApplyWidth, t.rested)
    local text, c = PlayerLine(guid)
    Say(t.line, key .. ":line", text, c)
    local h = 3 + nameH + 4 + 2 * THIN + 2 + 4 + math.ceil(t.line:GetStringHeight() or 12) + 4
    Motion.To(f, key, "height", h, "layout", ApplyHeight, t)
    local shown = state ~= "leaving"
    Motion.To(f, key, "alpha", shown and 1 or 0, shown and "enter" or "leave", ApplyAlpha, t)
    t:Show()
    return h
end

---------------------------------------------------------------------------
-- A dungeon's tile and its hover
---------------------------------------------------------------------------
local selected                       -- the dungeon clicked (its name), or nil
local tiles = {}                     -- by dungeon name
local DungeonTip
local function TileEnter(self)
    PR.TooltipBeside(self, function(o, T) PR.Hover(T, DungeonTip(o.d)) end, PR.HoverTip())
end
local function Select(self)
    selected = selected ~= self.d.name and self.d.name or nil
    for _, t in pairs(tiles) do t.rim:SetShown(t.d.name == selected) end     -- snap: the click's selection, at once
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

local function MakeTile(d)
    local t = CreateFrame("Button", nil, f.grid)
    t.d = d
    t:SetSize(TILE_W, TILE_H)
    t.frame = t:CreateTexture(nil, "BACKGROUND", nil, -2)
    t.frame:SetAllPoints()
    t.frame:SetColorTexture(FRAME_C[1], FRAME_C[2], FRAME_C[3], 1)
    t.ground = t:CreateTexture(nil, "BACKGROUND", nil, -1)
    t.ground:SetPoint("TOPLEFT", EDGE, -EDGE)
    t.ground:SetPoint("BOTTOMRIGHT", -EDGE, EDGE)
    t.ground:SetColorTexture(GROUND[1], GROUND[2], GROUND[3], 1)
    -- the painting, "Rich": the texture, a second copy multiplied over it (.6, the game's darker backgrounds .25)
    local file, shape = PR.DungeonArt(d.name)
    local l, r, top, bottom = PR.DungeonArtCoords(shape, TILE_W - 2 * EDGE, TILE_H - 2 * EDGE)
    t.art, t.mod = t:CreateTexture(nil, "BACKGROUND", nil, 1), t:CreateTexture(nil, "BACKGROUND", nil, 2)
    for _, x in ipairs({ t.art, t.mod }) do
        x:SetPoint("TOPLEFT", EDGE, -EDGE)
        x:SetPoint("BOTTOMRIGHT", -EDGE, EDGE)
        if file then x:SetTexture(file) end
        x:SetTexCoord(l, r, top, bottom)
    end
    t.mod:SetBlendMode("MOD")
    t.mod:SetAlpha(shape[6])
    -- darker at the top, behind the texts: from .72 at the top to .35 halfway, then to .05 at the bottom
    t.shadeTop, t.shadeLow = t:CreateTexture(nil, "BORDER"), t:CreateTexture(nil, "BORDER")
    t.shadeTop:SetPoint("TOPLEFT", EDGE, -EDGE)
    t.shadeTop:SetPoint("TOPRIGHT", -EDGE, -EDGE)
    t.shadeTop:SetHeight((TILE_H - 2 * EDGE) / 2)
    t.shadeLow:SetPoint("TOPLEFT", t.shadeTop, "BOTTOMLEFT")
    t.shadeLow:SetPoint("BOTTOMRIGHT", -EDGE, EDGE)
    for _, x in ipairs({ t.shadeTop, t.shadeLow }) do x:SetTexture(FLAT) end
    if CreateColor then
        t.shadeTop:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0.35), CreateColor(0, 0, 0, 0.72))
        t.shadeLow:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0.05), CreateColor(0, 0, 0, 0.35))
    end
    -- red over the painting while the party would wipe there (Holger in game, 20 Dec 2026: "if a dungeon is red, make
    -- the dimming slightly red"); a dungeon without experience dims without it
    t.red = t:CreateTexture(nil, "BORDER", nil, 2)
    t.red:SetPoint("TOPLEFT", EDGE, -EDGE)
    t.red:SetPoint("BOTTOMRIGHT", -EDGE, EDGE)
    t.red:SetColorTexture(RED_C[1], RED_C[2], RED_C[3], 1)
    t.red:SetAlpha(0)
    -- the name, its part, the levels and the zone
    local base, part = PR.DungeonNameParts(d.name)
    t.name = PR.WrapText(t, "AllSetDungeonName", TILE_W - 12)
    t.name:SetPoint("TOPLEFT", t, "TOPLEFT", 6, -5)
    t.name:SetText(base)
    local below = t.name
    if part then
        -- as wide as its words (with room to spare: the base names are short), so its part goes after them
        local w = math.min(TILE_W - 12, math.ceil(t.name:GetStringWidth() or 0) + 4)
        t.name:SetWidth(w)
        t.part = t:CreateFontString(nil, "OVERLAY", "AllSetDungeonPart")
        t.part:SetText("(" .. part .. ")")
        if w + 1 + (t.part:GetStringWidth() or 0) <= TILE_W - 12 then
            t.part:SetPoint("BOTTOMLEFT", t.name, "BOTTOMLEFT", w + 1, 1)
        else
            t.part:SetPoint("TOPLEFT", t.name, "BOTTOMLEFT", 0, -1)
            below = t.part
        end
    end
    t.range = t:CreateFontString(nil, "OVERLAY", "AllSetDungeonLine")
    t.range:SetPoint("TOPLEFT", below, "BOTTOMLEFT", 0, -2)
    t.range:SetText(d.start == d.last and tostring(d.start) or (d.start .. "-" .. d.last))
    t.zone = PR.WrapText(t, "AllSetDungeonLine", TILE_W - 12 - math.ceil(t.range:GetStringWidth() or 0) - 4)
    t.zone:SetPoint("TOPLEFT", t.range, "TOPRIGHT", 4, 0)
    t.zone:SetText(d.zone)
    -- the readiness bar along the bottom edge
    t.ready = Bar(t, TILE_W - 2 * EDGE, RD_H)
    t.ready.track:SetPoint("BOTTOMLEFT", t, "BOTTOMLEFT", EDGE, EDGE)
    t.ready.track:SetColorTexture(0, 0, 0, 0.35)
    t.rim = Edge(t, "OVERLAY", GOLD, SEL)
    t.rim.SetShown = function(rim, on) for _, x in ipairs(rim) do x:SetShown(on) end end
    t.rim:SetShown(false)
    PR.Mouse(t, { enter = TileEnter, leave = function() PR.HideTips() end, click = Select, does = "toggle",
                  state = function(self) return selected == self.d.name end,
                  -- the mouse list names one kind of place, whichever dungeon
                  name = function() return "Dungeon tile" end })
    return t
end

---------------------------------------------------------------------------
-- The hovers
---------------------------------------------------------------------------
local function Percent(ratio)
    if not ratio then return "Unknown" end
    if ratio > PR.DUNGEON_MODEL.OVER then return "over " .. math.floor(PR.DUNGEON_MODEL.OVER * 100) .. "%" end
    return math.floor(ratio * 100 + 0.5) .. "%"
end
local function Levels(d) return d.start == d.last and tostring(d.start) or (d.start .. "-" .. d.last) end
local function Names(list)
    local out = {}
    for i, guid in ipairs(list) do out[i] = FirstName(guid) end
    return table.concat(out, ", ")
end

-- The dungeon tile's hover (a description for Hover.lua)
function PR.DungeonHover(d, players)
    players = players or guids
    local r = PR.DungeonRating(d, players)
    local h = PR.HoverNew(d.name)
    h:Row("Levels", Levels(d) .. (d.estimate and " (estimate)" or ""))
    if r then
        h:Row("Readiness", r.phrase .. " " .. r.score .. "%", PR.GRADE_TEXT[r.grade])
    else
        h:Row("Readiness", "Unknown", MUTED)
    end
    h:Row("Hardest pull", d.pull .. ", " .. Percent(r and r.ratio))
    h:Row("Highest boss", d.boss .. " (" .. d.bossLevel .. "), " .. Percent(r and r.bossRatio))
    local runs, quests = PR.DungeonFacts(d, PR.myGUID and PR.Get(PR.myGUID, "game.faction"))
    if runs then h:Row("Runs", runs) end
    h:Row("Quests", tostring(quests))
    if r and r.noXp[1] then
        h:Row("No experience", r.nobodyXp and (#players == 1 and FirstName(players[1]) or "Everyone") or Names(r.noXp),
              MUTED)
    end
    if r and r.nobodyXp then h:Foot("Dimmed: no one in the party gets experience here any more")
    elseif r and r.dimmed then h:Foot("Dimmed: red, the party would wipe on its hardest pull or highest boss") end
    return h
end
DungeonTip = PR.DungeonHover

-- The player tile's hover
function PR.DungeonPlayerHover(guid)
    local h = PR.HoverNew(NameOf(guid), ClassColour(guid))
    local role = RoleOf(guid)
    h:Row("Role", role and ROLE_WORD[role] or "None", not role and MUTED or nil)
    local level = PR.Get(guid, "game.level")
    h:Row("Level", type(level) == "number" and tostring(level) or "Unknown", type(level) ~= "number" and MUTED or nil)
    local zone = PR.GameState(guid).zone
    h:Row("Location", zone or "Unknown", not zone and MUTED or nil)
    local state = PR.State(guid)
    if state == "missing" then
        h:Foot("No AllSet: only what the game shows")
    elseif state ~= "checking" or guid == PR.myGUID then
        local n = PR.Readiness(guid)
        if n then
            h:Row("Readiness", PR.ReadinessPhraseFor(n).text .. " " .. n .. "%", PR.GRADE_TEXT[PR.ReadinessGradeFor(n)])
        end
        local xp = PR.Row(guid, "experience")
        if xp and xp.known and xp.max then h:Row("Experience", "Maximum level")
        elseif xp and xp.known then
            local rested = math.floor((xp.rested or 0) / math.max(1, xp.total) * 100 + 0.5)
            h:Row("Experience", math.floor(xp.share * 100) .. "% to level " .. ((level or 0) + 1)
                  .. (rested > 0 and (", " .. rested .. "% rested") or ""))
        else
            h:Row("Experience", "Unknown", MUTED)
        end
        local hs = PR.Row(guid, "hearthstone")
        if hs and hs.known and hs.notInBags then h:Row("Hearthstone", "Not in the bags", MUTED)
        elseif hs and hs.known then
            local minutes = PR.HearthstoneMinutesLeft(hs)
            h:Row("Hearthstone", (hs.town or "Unknown") .. (minutes == 0 and ", ready"
                  or minutes and (", in " .. minutes .. " min") or ""))
        else
            h:Row("Hearthstone", "Unknown", MUTED)
        end
        local q = PR.Row(guid, "quests")
        h:Row("Quests ready", q and q.known and tostring(q.ready) or "Unknown", not (q and q.known) and MUTED or nil)
        local text, grade = PR.HoldsBack(guid)
        if text then h:Row("Holds back", text, PR.GRADE_TEXT[grade]) end
    end
    if state == "offline" then h:Offline(PR.OfflineText(guid) or "Offline") end
    h:Foot("Click for " .. FirstName(guid) .. "'s details panel")
    return h
end
PlayerTip = PR.DungeonPlayerHover

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local shownFaction                   -- the faction the grid is laid out for
local list = {}                      -- the dungeons shown, in the grid's order

local function Faction()
    local fac = PR.myGUID and PR.Get(PR.myGUID, "game.faction")
    return (fac == "Alliance" or fac == "Horde") and fac or nil
end

-- The grid laid out for a faction: each tile in its column, the window as tall as the longest column
local gridH = 0
local function Layout(faction)
    shownFaction = faction or "both"
    list = PR.DungeonsFor(faction)
    for _, t in pairs(tiles) do t:Hide() end
    local rows = {}
    for _, d in ipairs(list) do
        local col = PR.DungeonColumn(d.start)
        rows[col] = (rows[col] or 0) + 1
        local t = tiles[d.name] or MakeTile(d)
        tiles[d.name] = t
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", f.grid, "TOPLEFT", (col - 1) * (TILE_W + GAP), -(HEAD_H + (rows[col] - 1) * (TILE_H + GAP)))
        t:Show()
    end
    local most = 0
    for _, n in pairs(rows) do most = math.max(most, n) end
    gridH = HEAD_H + most * (TILE_H + GAP) - GAP
    f.grid:SetHeight(gridH)
end

local lit                            -- no dimming for now (a tester's look at the tiles fully lit)
local function DrawTile(t, r)
    local key = "d:" .. t.d.name
    local dim = r and r.dimmed and not lit
    Motion.To(f, key, "alpha", dim and DIM or 1, "fade", ApplyAlpha, t)
    Motion.To(f, key .. ":red", "alpha", dim and not r.nobodyXp and RED_A or 0, "fade", ApplyAlpha, t.red)
    Say(t.name, key .. ":name", t.name:GetText() or "", dim and GREY or WHITE)
    if t.part then Say(t.part, key .. ":part", t.part:GetText() or "", dim and GREY or WHITE) end
    Say(t.range, key .. ":range", t.range:GetText() or "", dim and GREY or GOLD)
    Say(t.zone, key .. ":zone", t.zone:GetText() or "", dim and GREY or ZONE)
    Fill(t.ready, key .. ":ready", r and r.score / 100 or 0, PR.GRADE_BAR[r and r.grade or "bad"])
end

local function Redraw()
    local players = Players()
    local faction = Faction() or "both"
    if faction ~= shownFaction then Layout(faction ~= "both" and faction or nil) end
    -- the top bar: the players' tiles, centred
    local barH = 0
    f.players:Begin()
    local drawn = {}
    for _, guid in ipairs(players) do
        local t, state = f.players:Use(guid)
        barH = math.max(barH, DrawPlayer(t, guid, state))
        drawn[#drawn + 1] = t
    end
    f.players:End()
    local width = #drawn * (PLAYER_W + PLAYER_GAP) - PLAYER_GAP
    for i, t in ipairs(drawn) do
        local x = (GRID_W - width) / 2 + (i - 1) * (PLAYER_W + PLAYER_GAP)
        if Motion.Target(f, t.motionKey, "x") == nil then ApplyX(t, x) end
        Motion.To(f, t.motionKey, "x", x, "layout", ApplyX, t)
    end
    local members = PR.DungeonMembers(players)
    Motion.To(f, "bar", "height", barH, "layout", ApplyHeight, f.bar)
    -- the grid
    local gridY = TOP + barH + BAR_GAP
    f.grid:ClearAllPoints()                                       -- snap: under the top bar as it is now
    f.grid:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -gridY)         -- snap: under the top bar as it is now
    Motion.To(f, "window", "inset", gridY - 6, "layout", ApplyInset)
    Motion.To(f, "window", "height", gridY + gridH + PAD, "layout", ApplyHeight, f)
    for _, d in ipairs(list) do DrawTile(tiles[d.name], PR.DungeonRating(d, players, members)) end
end

local function Update()
    for _, guid in ipairs(Players()) do PR.RefreshMember(guid) end
end

-- Tell the watch what it shows (Watch.lua): every player in it, so their changes come within 2 s
function f.ReportShowing(now)
    local open = f:IsShown()
    PR.Showing("dungeons", open and guids or nil, nil, open and f:IsMouseOver() or false, now)
end

local function CheckTip()
    local T = PR.ShownTip()
    local owner = T and T:IsShown() and T:GetOwner()
    if owner and owner:GetParent() == f.bar and owner.guid then PlayerEnter(owner)
    elseif owner and owner.d and owner:GetParent() == f.grid then TileEnter(owner) end
end

function f.Tick()
    if not f:IsShown() then return end
    Update()
    Redraw()
    f.ReportShowing()
end
PR.RefreshDungeonPanel = f.Tick

local acc = 0
f:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (elapsed or 0)
    if acc >= 0.5 then
        acc = 0
        PR.Guard("dungeon panel", f.Tick)
        PR.Guard("dungeon panel", CheckTip)
    end
end)

-- The selected dungeon (its name), or nil; the tiles drawn (by name) and the players' list, for the tests
function PR.DungeonPanelSelected() return selected end
function PR.DungeonPanelTiles() return tiles end
function PR.DungeonPanelPlayerTiles() return f.players end

function PR.ShowDungeonPanel()
    PR.Call("RefreshSelf")
    f:ClearAllPoints()
    local pos = PR.Setting("dungeonPanelPos")
    if pos then f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.x, pos.y) else f:SetPoint("CENTER") end
    f:Show()
    PR.ToFront(f)
    -- what it already knows is drawn in place: nothing moves while it opens
    Motion.Hold(f, true)
    Update()
    Redraw()
    f.players:Settle()
    Motion.Hold(f, false)
    f.ReportShowing(true)
end
function PR.HideDungeonPanel() f:Hide() end
function PR.ToggleDungeonPanel()
    if f:IsShown() then PR.HideDungeonPanel() else PR.ShowDungeonPanel() end
end
f:HookScript("OnHide", function()
    Motion.Settle(f)
    f.players:Settle()
    f.ReportShowing()
end)

-- The tiles without dimming, for a look at them fully lit (Holger in game, 20 Dec 2026), and whether they are; set from
-- outside AllSet only
function PR.SetDungeonLit(on)
    lit = on and true or nil
    if not f:IsShown() then return end
    Motion.Hold(f, true)                 -- drawn in place, as on opening: a look, not a change of the party
    Redraw()
    Motion.Hold(f, false)
end
function PR.DungeonLit() return lit == true end
