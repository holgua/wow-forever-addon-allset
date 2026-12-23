-- The visual tests' layer over the fake client (tests/mock.lua): with RECORD on, every anchor is kept, and DUMP(root)
-- works out where each of the root's frames, textures and font strings sits on screen, the way the game would, and
-- hands them back in the order the game draws them. tests/visual.py checks them and tests/visual_report.py draws them.
-- Run before mock.lua, so that the add-on's frames are recorded from the start.
RECORD = true

-- SetPoint(point [, relativeTo [, relativePoint]] [, x, y]): one anchor per point, a later one replacing it
function RECORD_POINT(o, point, rel, relPoint, x, y)
    if type(rel) == "number" then rel, relPoint, x, y = nil, nil, rel, relPoint
    elseif type(relPoint) == "number" then relPoint, x, y = nil, relPoint, x end
    if type(rel) == "string" then rel = _G[rel] end
    local pts = rawget(o, "points") or {}
    o.points = pts
    for i = #pts, 1, -1 do if pts[i].p == point then table.remove(pts, i) end end
    pts[#pts + 1] = { p = point, rel = rel or rawget(o, "parent"), relp = relPoint or point, x = x or 0, y = y or 0 }
end

-- The tallest inline texture in a text, or 0
function ICON_HEIGHT(text)
    local h = 0
    for n in tostring(text):gmatch("|T[^:|]*:(%d+)[^|]*|t") do h = math.max(h, tonumber(n)) end
    return h
end
-- A font string's face and size, and its own width and height, with the width of its text on one line
-- (text_measure.lua)
function FONT_OF(fs)
    return FONT_FACE(rawget(fs, "fontObject"), rawget(fs, "font"), rawget(fs, "fontSize"))
end
function TEXT_SIZE(fs)
    local text = tostring(rawget(fs, "text") or "")
    local face, size = FONT_OF(fs)
    -- a width of 0 is no width in the game: the text is as wide as it is (the charts' labels, SetWidth(0))
    local w = rawget(fs, "w")
    if w == 0 then w = nil end
    local natural = TEXT_WIDTH(text, size, face)
    local lines = TEXT_LINES(text, size, w, face)
    return w or natural, rawget(fs, "h") or (lines * size + (lines - 1) * 2), natural
end

-- The game's window templates as its own files build them (WoW Forever 1.60.1: Blizzard_SharedXML's
-- SharedUIPanelTemplates.xml, PortraitFrame.xml, NineSlice.lua, Mainline/NineSliceLayouts.lua with Camelot's overrides,
-- SecureScrollTemplates.xml, SecureUIPanelTemplates.xml): every piece of art with its place, its size
-- (tests/game_sizes.json), its layer and its frame's level. mock.lua makes the frames and calls these.
local function Art(frame, layer, sub, atlas)
    local t = frame:CreateTexture(nil, layer, nil, sub)
    t:SetAtlas(atlas, true)
    return t
end
-- A border of eight pieces: the corners at their offsets, each edge between two corners (NineSliceUtil.ApplyLayout)
local function NineSlice(f, layer, sub, art)
    local p = f.pieces
    if not p then
        p = {}
        for _, k in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT", "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
            p[k] = f:CreateTexture(nil, layer, nil, sub)
        end
        f.pieces = p
    end
    for k, t in pairs(p) do
        t:SetAtlas(art[k][1], true)
        t:ClearAllPoints()
        if #k > 6 then t:SetPoint(k, f, k, art[k][2] or 0, art[k][3] or 0) end
    end
    p.TOP:SetPoint("TOPLEFT", p.TOPLEFT, "TOPRIGHT"); p.TOP:SetPoint("TOPRIGHT", p.TOPRIGHT, "TOPLEFT")
    p.BOTTOM:SetPoint("BOTTOMLEFT", p.BOTTOMLEFT, "BOTTOMRIGHT"); p.BOTTOM:SetPoint("BOTTOMRIGHT", p.BOTTOMRIGHT, "BOTTOMLEFT")
    p.LEFT:SetPoint("TOPLEFT", p.TOPLEFT, "BOTTOMLEFT"); p.LEFT:SetPoint("BOTTOMLEFT", p.BOTTOMLEFT, "TOPLEFT")
    p.RIGHT:SetPoint("TOPRIGHT", p.TOPRIGHT, "BOTTOMRIGHT"); p.RIGHT:SetPoint("BOTTOMRIGHT", p.BOTTOMRIGHT, "TOPRIGHT")
end
local INSET_BORDER = { TOPLEFT = { "UI-Frame-InnerTopLeft" }, TOPRIGHT = { "UI-Frame-InnerTopRight" },
                       BOTTOMLEFT = { "UI-Frame-InnerBotLeftCorner", 0, -1 }, BOTTOMRIGHT = { "UI-Frame-InnerBotRight", 0, -1 },
                       TOP = { "_UI-Frame-InnerTopTile" }, BOTTOM = { "_UI-Frame-InnerBotTile" },
                       LEFT = { "!UI-Frame-InnerLeftTile" }, RIGHT = { "!UI-Frame-InnerRightTile" } }
local function InsetArt(f)
    f.Bg = f:CreateTexture(nil, "BACKGROUND", nil, -5)
    f.Bg:SetTexture("Interface\\FrameGeneral\\UI-Background-Marble")
    f.Bg:SetAllPoints(f)
    f.Bg.tiled = 256
    NineSlice(f, "BORDER", -5, INSET_BORDER)
end
-- The window's border with a portrait in its corner or without (PortraitFrameTemplate, ButtonFrameTemplateNoPortrait)
function WINDOW_BORDER(o, portrait)
    NineSlice(o.NineSlice, "OVERLAY", 0, {
        TOPLEFT = portrait and { "UI-Frame-PortraitMetal-CornerTopLeft", -13, 16 } or { "UI-Frame-Metal-CornerTopLeft", -8, 16 },
        TOPRIGHT = { "UI-Frame-Metal-CornerTopRight", 2, 16 },
        BOTTOMLEFT = { "UI-Frame-Metal-CornerBottomLeft", portrait and -13 or -8, -8 },
        BOTTOMRIGHT = { "UI-Frame-Metal-CornerBottomRight", 2, -8 },
        TOP = { "_UI-Frame-Metal-EdgeTop" }, BOTTOM = { "_UI-Frame-Metal-EdgeBottom" },
        LEFT = { "!UI-Frame-Metal-EdgeLeft" }, RIGHT = { "!UI-Frame-Metal-EdgeRight" } })
    o.Bg:SetPoint("TOPLEFT", o, "TOPLEFT", portrait and 2 or 7, -21)
end
function WINDOW_ART(o)
    local bg = o:CreateTexture(nil, "BACKGROUND", nil, -6)
    o.Bg = bg
    bg:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock")
    bg.tiled = 256
    bg:SetPoint("TOPLEFT", o, "TOPLEFT", 2, -21); bg:SetPoint("BOTTOMRIGHT", o, "BOTTOMRIGHT", -2, 2)
    o.TopTileStreaks = Art(o, "BORDER", 0, "_UI-Frame-TopTileStreaks")
    o.TopTileStreaks:SetPoint("TOPLEFT", o, "TOPLEFT", 6, -21); o.TopTileStreaks:SetPoint("TOPRIGHT", o, "TOPRIGHT", -2, -21)
    o.PortraitContainer:SetSize(1, 1)
    o.PortraitContainer:SetPoint("TOPLEFT", o, "TOPLEFT", 0, 0)
    local face = o.PortraitContainer:CreateTexture(nil, "OVERLAY")
    o.PortraitContainer.portrait = face
    face:SetSize(62, 62)
    face:SetPoint("TOPLEFT", o.PortraitContainer, "TOPLEFT", -5, 7)
    face.mask = true
    o.TitleContainer:SetHeight(20)
    o.TitleContainer:SetPoint("TOPLEFT", o, "TOPLEFT", 58, -1); o.TitleContainer:SetPoint("TOPRIGHT", o, "TOPRIGHT", -24, -1)
    TEMPLATE_ART.UIPanelCloseButton(o.CloseButton)
    o.CloseButton:SetSize(28, 28)
    o.CloseButton:SetPoint("TOPRIGHT", o, "TOPRIGHT", 0, 3)
    o.Inset:SetPoint("TOPLEFT", o, "TOPLEFT", 4, -60); o.Inset:SetPoint("BOTTOMRIGHT", o, "BOTTOMRIGHT", -6, 26)
    InsetArt(o.Inset)
    WINDOW_BORDER(o, true)
end
TEMPLATE_ART = {
    InsetFrameTemplate = function(o)
        o.parentLevel = true
        InsetArt(o)
    end,
    UIPanelCloseButton = function(o)
        o.level = 510
        o:SetSize(24, 24)
        Art(o, "ARTWORK", 0, "RedButton-Exit"):SetAllPoints(o)
    end,
    -- the red button: its two ends 12 wide, its middle between them, each a part of one picture
    UIPanelButtonTemplate = function(o)
        o:SetSize(40, 22)
        o.art = {}
        for i, tc in ipairs({ { 0, 0.09375 }, { 0.09375, 0.53125 }, { 0.53125, 0.625 } }) do
            local t = o:CreateTexture(nil, "BACKGROUND")
            t:SetTexture("Interface\\Buttons\\UI-Panel-Button-Up")
            t:SetTexCoord(tc[1], tc[2], 0, 0.6875)
            t:SetPoint(i == 3 and "TOPRIGHT" or "TOPLEFT", o, i == 3 and "TOPRIGHT" or "TOPLEFT", i == 2 and 12 or 0, 0)
            t:SetPoint(i == 1 and "BOTTOMLEFT" or "BOTTOMRIGHT", o, i == 1 and "BOTTOMLEFT" or "BOTTOMRIGHT", i == 2 and -12 or 0, 0)
            if i ~= 2 then t:SetWidth(12) end
            o.art[i] = t
        end
    end,
}
-- The scroll bar of a UIPanelScrollFrameTemplate: its two buttons' arrows and its knob (18 x 24); it has no track
function SCROLL_ART(o)
    local bar = o.ScrollBar
    for _, k in ipairs({ "Up", "Down" }) do
        local b = bar["Scroll" .. k .. "Button"]
        local t = b:CreateTexture(nil, "ARTWORK")
        t:SetTexture("Interface\\Buttons\\UI-ScrollBar-Scroll" .. k .. "Button-Up")
        t:SetTexCoord(0.20, 0.80, 0.25, 0.75)
        t:SetAllPoints(b)
    end
    bar.knob = bar:CreateTexture(nil, "ARTWORK")
    bar.knob:SetTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
    bar.knob:SetTexCoord(0.20, 0.80, 0.125, 0.875)
    bar.knob:SetSize(18, 24)
end
-- The knob as far down the bar as the list is scrolled
local function PlaceKnob(scroll)
    local bar = rawget(scroll, "ScrollBar")
    local r, child = RECT(bar), rawget(scroll, "scrollChild")
    local range = (child and rawget(child, "h") or 0) - (rawget(scroll, "h") or 0)
    local at = range > 0 and math.min(1, (rawget(scroll, "vscroll") or 0) / range) or 0
    bar.knob:ClearAllPoints()
    bar.knob:SetPoint("TOP", bar, "TOP", 0, r and -(r[4] - r[2] - 24) * at or 0)
end

-- The atlases the game has, with their sizes; one the numbers file doesn't know stops the test, so no screen falls back
-- to other art than the game's without a word
C_Texture = { GetAtlasInfo = function(name)
    local art = GAME_SIZES.atlases[name]
    assert(art, "tests/game_sizes.json has no atlas " .. tostring(name)
        .. ": add it to ATLASES in scripts/true_pictures.py and run it with --numbers")
    return { width = art.size[1], height = art.size[2] }
end }

-- Which edge a point is on, across and up: "L", "R" or "C"; "B", "T" or "C" (looked up once a point: RECT asks a lot)
local ACROSS = setmetatable({}, { __index = function(t, p)
    t[p] = p:find("LEFT") and "L" or p:find("RIGHT") and "R" or "C"; return t[p]
end })
local UP = setmetatable({}, { __index = function(t, p)
    t[p] = p:find("BOTTOM") and "B" or p:find("TOP") and "T" or "C"; return t[p]
end })
local function AnchorXY(r, p)
    local x, y = ACROSS[p], UP[p]
    return x == "L" and r[1] or x == "R" and r[3] or (r[1] + r[3]) / 2, y == "B" and r[2] or y == "T" and r[4] or (r[2] + r[4]) / 2
end

-- Where an object sits on screen: { left, bottom, right, top }, or nil when it has no place (no anchor, or anchored
-- to something without one)
local rects, busy
function RECT(o)
    if o == nil then return nil end
    local r = rects[o]
    if r ~= nil then return r or nil end
    if busy[o] then return nil end              -- anchored in a circle: no place
    busy[o] = true
    if o == UIParent then r = { 0, 0, UIParent.w, UIParent.h }
    else
        local pts = rawget(o, "points")
        local w, h = rawget(o, "w"), rawget(o, "h")
        if rawget(o, "kind") == "FontString" then w, h = TEXT_SIZE(o) end
        if pts and #pts > 0 then
            local L, R, B, T, CX, CY
            local ok = true
            for _, pt in ipairs(pts) do
                local rr = RECT(pt.rel)
                if not rr then ok = false; break end
                local ax, ay = AnchorXY(rr, pt.relp)
                ax, ay = ax + pt.x, ay + pt.y
                local x, y = ACROSS[pt.p], UP[pt.p]
                if x == "L" then L = ax elseif x == "R" then R = ax else CX = ax end
                if y == "B" then B = ay elseif y == "T" then T = ay else CY = ay end
            end
            if ok then
                w, h = w or 0, h or 0
                if L and R then elseif L then R = L + w elseif R then L = R - w else L = (CX or 0) - w / 2; R = L + w end
                if B and T then elseif B then T = B + h elseif T then B = T - h else B = (CY or 0) - h / 2; T = B + h end
                r = { L, B, R, T }
            end
        elseif rawget(o, "left") and rawget(o, "top") then
            r = { o.left, o.bottom, o.right, o.top }
        else
            -- placed by the game: a scroll frame's child at its top left
            local p = rawget(o, "parent")
            local pr = p and RECT(p)
            if pr then
                local L, T = pr[1], pr[4]
                if rawget(p, "scrollChild") == o then
                    local v = rawget(p, "vscroll") or 0      -- scrolled: the child moves up by as much
                    r = { L, T - (h or 0) + v, L + (w or 0), T + v }
                end
            end
        end
    end
    if r and rawget(o, "clamped") then      -- kept on screen by the game
        local dx = r[1] < 0 and -r[1] or (r[3] > UIParent.w and UIParent.w - r[3] or 0)
        local dy = r[2] < 0 and -r[2] or (r[4] > UIParent.h and UIParent.h - r[4] or 0)
        r = { r[1] + dx, r[2] + dy, r[3] + dx, r[4] + dy }
    end
    busy[o] = nil
    rects[o] = r or false
    return r
end

local LAYER = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }
local function Shown(o)
    local x = o
    while x do
        if rawget(x, "shown") == false then return false end
        x = rawget(x, "parent")
    end
    return true
end
local function Alpha(o)
    local a, x = 1, o
    while x do a = a * (rawget(x, "alpha") or 1); x = rawget(x, "parent") end
    return a
end
-- The name a frame or region goes by: its global name, or its parent's name and the field it is kept in (the first
-- in sort order when two fields keep it, the game template's CloseButton before AllSet's close: not whichever pairs
-- meets first, which changed with every field added to the panel)
local function Field(parent, o)
    local best
    if parent then
        for k, v in pairs(parent) do
            if v == o and type(k) == "string" and (not best or k < best) then best = k end
        end
    end
    return best
end
local names, globals
local function NameOf(o)
    if names[o] then return names[o] end
    local n = globals[o]
    if not n then
        local p = rawget(o, "parent")
        local k = Field(p, o)
        if not k and p then
            for _, list in ipairs({ rawget(p, "frames") or {}, rawget(p, "children") or {} }) do
                for i, v in ipairs(list) do if v == o then k = rawget(o, "kind") .. i; break end end
                if k then break end
            end
        end
        n = (p and NameOf(p) or "?") .. "." .. (k or "?")
    end
    names[o] = n
    return n
end

-- Every object below root (frames, textures, font strings), by the parent each has now
local function Collect(root)
    local seen, kids, order = {}, {}, {}
    local function Add(o)
        if type(o) ~= "table" or seen[o] then return end
        seen[o] = true
        order[#order + 1] = o
        for _, list in ipairs({ rawget(o, "frames") or {}, rawget(o, "children") or {} }) do
            for _, c in ipairs(list) do Add(c) end
        end
        for _, k in ipairs({ "NineSlice", "Bg", "Inset", "PortraitContainer", "CloseButton", "portrait" }) do
            local c = rawget(o, k)
            if type(c) == "table" and rawget(c, "parent") == o then Add(c) end
        end
    end
    Add(UIParent); Add(GameTooltip); if rawget(_G, "AllSetTooltip") then Add(AllSetTooltip) end
    for _, o in ipairs(order) do
        local p = rawget(o, "parent")
        if p then kids[p] = kids[p] or {}; kids[p][#kids[p] + 1] = o end
    end
    return kids
end

local function Color(o)
    local r = rawget(o, "r")
    if r then return { r, rawget(o, "g"), rawget(o, "b"), rawget(o, "ca") or 1 } end
end
local function Vertex(o)
    local r = rawget(o, "vr")
    if r then return { r, rawget(o, "vg"), rawget(o, "vb") } end
end

-- A colour running across a texture (SetGradient): its direction, the two colours' alphas, and the first's colour
local function Gradient(o)
    local gr = rawget(o, "gradient")
    if gr then return { gr[1], gr[2].a, gr[3].a, { gr[2].r, gr[2].g, gr[2].b } } end
end

-- Where one end of a line is on screen: { x, y } from SetStartPoint/SetEndPoint's { point, frame, x, y }
local LINE_X = { LEFT = 0, TOPLEFT = 0, BOTTOMLEFT = 0, TOP = 0.5, CENTER = 0.5, BOTTOM = 0.5, RIGHT = 1, TOPRIGHT = 1,
                 BOTTOMRIGHT = 1 }
local LINE_Y = { TOP = 1, TOPLEFT = 1, TOPRIGHT = 1, LEFT = 0.5, CENTER = 0.5, RIGHT = 0.5, BOTTOM = 0,
                 BOTTOMLEFT = 0, BOTTOMRIGHT = 0 }
function LINE_END(e)
    local r = e and RECT(e[2])
    if not r then return nil end
    return { r[1] + (r[3] - r[1]) * (LINE_X[e[1]] or 0) + (e[3] or 0), r[2] + (r[4] - r[2]) * (LINE_Y[e[1]] or 0) + (e[4] or 0) }
end

local function Cut(a, b)
    if not (a and b) then return a or b end
    return { math.max(a[1], b[1]), math.max(a[2], b[2]), math.min(a[3], b[3]), math.min(a[4], b[4]) }
end
-- root and the frames shown below it in the order the game draws them (by level, a frame without one is one above its
-- parent), each with what it is cut to: a scroll frame's child is drawn only where the scroll frame shows it (the
-- Dungeons tab's body, 20 Dec 2026), and what a frame that clips holds only inside it (SetClipsChildren)
local function FramesDrawn(root, kids)
    local frames, seq = {}, 0
    local function Walk(o, level, clip, alpha)
        if rawget(o, "shown") == false then return end
        seq = seq + 1
        local lv = rawget(o, "level") or rawget(o, "parentLevel") and level - 1 or level
        if rawget(o, "template") == "UIPanelScrollFrameTemplate" then PlaceKnob(o) end
        local p = rawget(o, "parent")
        if p and rawget(p, "scrollChild") == o then clip = Cut(clip, RECT(p)) end
        if rawget(o, "clips") then clip = Cut(clip, RECT(o)) end
        alpha = alpha * (rawget(o, "alpha") or 1)
        frames[#frames + 1] = { o = o, level = lv, seq = seq, clip = clip, alpha = alpha }
        for _, c in ipairs(kids[o] or {}) do
            local k = rawget(c, "kind")
            if k ~= "Texture" and k ~= "FontString" and k ~= "MaskTexture" then Walk(c, lv + 1, clip, alpha) end
        end
    end
    if Shown(root) then Walk(root, rawget(root, "level") or 1, nil, Alpha(rawget(root, "parent"))) end
    table.sort(frames, function(a, b) if a.level ~= b.level then return a.level < b.level end return a.seq < b.seq end)
    return frames
end
-- A highlight, or the light of a box that isn't ticked
local function Undrawn(o)
    local p = rawget(o, "parent")
    return p and (rawget(p, "highlight") == o or (rawget(p, "checkedTex") == o and not rawget(p, "checked")))
end
-- A frame's textures, lines and font strings as the game draws them: by layer, then its sublevel; in one layer the texts
-- over the textures
local function Under(a, b)
    if a.l ~= b.l then return a.l < b.l end
    if a.sub ~= b.sub then return a.sub < b.sub end
    return a.i < b.i
end
local function RegionsDrawn(o, kids)
    local all = kids[o]
    if not all then return {} end
    local order = kids.order and kids.order[o]       -- FRAME keeps it from frame to frame: only what is made is new
    if not order or order.of ~= #all then
        order = { of = #all }
        for i, c in ipairs(all) do
            local k = rawget(c, "kind")
            if (k == "Texture" or k == "FontString" or k == "Line") and rawget(c, "layer") ~= "HIGHLIGHT" then
                order[#order + 1] = { c = c, l = LAYER[rawget(c, "layer") or "ARTWORK"] or 3, i = i,
                                      sub = k == "FontString" and 100 or rawget(c, "sublevel") or 0 }
            end
        end
        table.sort(order, Under)
        if kids.order then kids.order[o] = order end
    end
    local regions = {}
    for _, rg in ipairs(order) do
        if rawget(rg.c, "shown") ~= false and not Undrawn(rg.c) then regions[#regions + 1] = rg end
    end
    return regions
end

-- root's objects as the game draws them: frames by level (a frame without one is one above its parent), each frame's
-- backdrop, then its textures and font strings by layer, a bar's fill on ARTWORK
function DUMP(root)
    rects, busy, names, globals = {}, {}, {}, {}
    for k, v in pairs(_G) do if type(k) == "string" and type(v) == "table" and not globals[v] then globals[v] = k end end
    local kids = Collect(root)
    local frames = FramesDrawn(root, kids)
    local out = {}
    local clip
    local function Node(o, t)
        local r = RECT(o)
        if r and clip then
            if r[3] <= clip[1] or r[1] >= clip[3] or r[4] <= clip[2] or r[2] >= clip[4] then return end
            if t.t == "text" and (r[2] < clip[2] or r[4] > clip[4]) then return end
            r = { math.max(r[1], clip[1]), math.max(r[2], clip[2]), math.min(r[3], clip[3]), math.min(r[4], clip[4]) }
        end
        if not r then t.unplaced = true end
        t.rect, t.name, t.kind, t.alpha = r, NameOf(o), rawget(o, "kind"), Alpha(o)
        if rawget(o, "allsetOver") then t.over = true end      -- drawn over a tooltip line on purpose (Hover.lua)
        t.parent = rawget(o, "parent") and NameOf(rawget(o, "parent")) or nil
        out[#out + 1] = t
    end
    for _, fr in ipairs(frames) do
        local o = fr.o
        clip = fr.clip
        local p = rawget(o, "parent")
        if not Undrawn(o) then
            Node(o, { t = "frame", level = fr.level, template = rawget(o, "template") or nil, checked = rawget(o, "checked"),
                      backdrop = rawget(o, "backdrop") and true or nil, bg = rawget(o, "backdropColor"),
                      border = rawget(o, "backdropBorder"), edge = rawget(o, "backdrop") and rawget(o, "backdrop").edgeSize,
                      modelUnit = rawget(o, "modelUnit"), disabled = rawget(o, "disabled") or nil,
                      bgFile = rawget(o, "backdrop") and rawget(o, "backdrop").bgFile or nil,
                      edgeFile = rawget(o, "backdrop") and rawget(o, "backdrop").edgeFile or nil })
            -- an edit box's text (the self test's results window), as many lines as its scroll frame shows
            local etext = rawget(o, "kind") == "EditBox" and rawget(o, "text")
            if etext and etext ~= "" then
                local r, w = RECT(o), rawget(o, "w")
                local face, size = FONT_OF(o)
                local clip = p and RECT(p)
                if r then
                    local room = clip and (r[4] - clip[2]) or math.huge
                    local keep, used = {}, 0
                    for line in (etext .. "\n"):gmatch("(.-)\n") do
                        local h = TEXT_LINES(line, size, w, face) * (size + 2)
                        if used + h > room then break end
                        keep[#keep + 1], used = line, used + h
                    end
                    local breaks = {}
                    TEXT_LINES(table.concat(keep, "\n"), size, w, face, breaks)
                    out[#out + 1] = { t = "text", name = NameOf(o) .. ".text", kind = "FontString", face = FACE_NAME(face),
                                      breaks = breaks,
                                      text = table.concat(keep, "\n"), size = size, font = rawget(o, "fontObject"),
                                      justify = "LEFT", valign = "TOP", width = w, rect = { r[1], r[4] - used, r[1] + (w or 0), r[4] } }
                end
            end
            -- a bar's fill on its draw layer, ARTWORK (as the game draws a StatusBar's texture): over a BACKGROUND track
            -- (the lamp bars' since 15 Dec 2026), under its ARTWORK and OVERLAY regions
            local fillDrawn = rawget(o, "kind") ~= "StatusBar"
            local function Fill()
                if fillDrawn then return end
                fillDrawn = true
                Node(o, { t = "fill", value = rawget(o, "value"), min = rawget(o, "min"), max = rawget(o, "max"),
                          color = Color(o), tex = rawget(o, "barTexture"), tail = rawget(o, "tailPart") })
            end
            for _, rg in ipairs(RegionsDrawn(o, kids)) do
                local c = rg.c
                if rg.l >= LAYER.ARTWORK then Fill() end
                if rawget(c, "kind") == "Line" then        -- a line (CreateLine): its two ends on screen
                    local a, b = LINE_END(rawget(c, "from")), LINE_END(rawget(c, "to"))
                    if a and b then
                        local th = rawget(c, "thickness") or 1
                        out[#out + 1] = { t = "line", name = NameOf(c), kind = "Line", alpha = Alpha(c), p1 = a, p2 = b,
                                          thickness = th, color = Color(c) or Vertex(c),
                                          rect = { math.min(a[1], b[1]) - th, math.min(a[2], b[2]) - th,
                                                   math.max(a[1], b[1]) + th, math.max(a[2], b[2]) + th } }
                    end
                elseif rawget(c, "kind") == "Texture" then
                    Node(c, { t = "tex", layer = rawget(c, "layer"), tex = rawget(c, "tex"), atlas = rawget(c, "atlasName"),
                              color = Color(c), vertex = Vertex(c), masked = rawget(c, "mask") and true or nil,
                              portrait = rawget(c, "portraitUnit"), desaturated = rawget(c, "desaturated"),
                              rotation = rawget(c, "rotation"), blend = rawget(c, "blend"), va = rawget(c, "va"),
                              gradient = Gradient(c), tiled = rawget(c, "tiled"),
                              tc = rawget(c, "tcL") and { c.tcL, c.tcR, c.tcT, c.tcB } or nil })
                else
                    local text = rawget(c, "text")
                    if text and text ~= "" then
                        local _, _, natural = TEXT_SIZE(c)
                        local face, size = FONT_OF(c)
                        local breaks = {}
                        local shadow, edge = FONT_EDGE(rawget(c, "fontObject"), c)
                        TEXT_LINES(text, size, rawget(c, "w"), face, breaks)
                        Node(c, { t = "text", text = text, size = size, face = FACE_NAME(face), breaks = breaks, color = Color(c),
                                  font = rawget(c, "fontObject"), justify = rawget(c, "justifyH"),
                                  -- the changelog's paragraphs (prose) are set to the top (SetJustifyV); the other
                                  -- texts are drawn in the middle of where they sit, as before 6 Dec 2026
                                  valign = rawget(c, "prose") and "TOP" or nil,
                                  outline = rawget(c, "fontFlags") or edge, shadow = shadow, natural = natural, width = rawget(c, "w"),
                                  wide = WORD_CUT(text, size, rawget(c, "w"), face) or nil })
                    end
                end
            end
            Fill()                                      -- a bar with no region on ARTWORK or above
        end
    end
    return out
end

local function Enc(v)
    local t = type(v)
    if t == "table" then
        if #v > 0 or next(v) == nil then local p = {}; for i, x in ipairs(v) do p[i] = Enc(x) end; return "[" .. table.concat(p, ",") .. "]" end
        local p = {}
        for k, x in pairs(v) do if type(k) == "string" then p[#p + 1] = string.format("%q", k) .. ":" .. Enc(x) end end
        return "{" .. table.concat(p, ",") .. "}"
    elseif t == "string" then
        return '"' .. v:gsub('[%c"\\]', function(c) return string.format("\\u%04x", c:byte()) end) .. '"'
    elseif t == "boolean" then return tostring(v)
    elseif t == "number" then
        if v ~= v or v == math.huge or v == -math.huge then return '"' .. tostring(v) .. '"' end
        return string.format("%.3f", v)
    end
    return "null"
end
function DUMP_JSON(root) return Enc(DUMP(root)) end
function ENC(v) return Enc(v) end

-- The parts of a group frame AllSet anchors to: the health bar across its top, the role icon in its top left corner
-- (12 x 12, 3 px in, in a gold ring as Forever draws it), the name right of it
function VISUAL_UNITFRAME(uf)
    uf.healthBar = CreateFrame("StatusBar", nil, uf)
    uf.healthBar:SetPoint("TOPLEFT", uf, "TOPLEFT", 1, -1); uf.healthBar:SetPoint("BOTTOMRIGHT", uf, "BOTTOMRIGHT", -1, 9)
    uf.healthBar:SetMinMaxValues(0, 1); uf.healthBar:SetValue(1)
    uf.roleIcon = uf.healthBar:CreateTexture(nil, "OVERLAY")       -- over the health bar, as the game draws it
    uf.roleIcon:SetSize(12, 12)
    uf.roleIcon:SetPoint("TOPLEFT", uf, "TOPLEFT", 3, -3)
    uf.roleIcon:SetTexture("Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES")
    uf.nameText = uf.healthBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    uf.nameText:SetPoint("TOPLEFT", uf, "TOPLEFT", 17, -4)
    uf.nameText:SetWidth(52)
end

-- The game's own frames where the game has them on a 1600x900 screen: the minimap at the top right, the group frames
-- down the left (72 x 36 each, five to a column in a raid), each with its member's name and class colour
local CLASS_COLORS = { WARRIOR = { 0.78, 0.61, 0.43 }, PALADIN = { 0.96, 0.55, 0.73 }, HUNTER = { 0.67, 0.83, 0.45 },
                       ROGUE = { 1, 0.96, 0.41 }, PRIEST = { 1, 1, 1 }, SHAMAN = { 0, 0.44, 0.87 },
                       MAGE = { 0.25, 0.78, 0.92 }, WARLOCK = { 0.53, 0.53, 0.93 }, DRUID = { 1, 0.49, 0.04 } }
function VISUAL_SETUP()
    if CharacterFrame then
        PaperDollFrame:SetAllPoints(CharacterFrame)
        if PaperDollItemsFrame then PaperDollItemsFrame:SetAllPoints(PaperDollFrame) end
        CharacterWristSlot:SetSize(37, 37)
        CharacterWristSlot:SetPoint("TOPLEFT", CharacterFrame, "TOPLEFT", 21, -340)
        -- the other slot buttons where the client has them (GAME_SLOT_FRAMES), 6 px apart as in Forever's
        -- PaperDollFrame.xml: Head to Wrist down the left, Hands to Trinket 2 down the right, the weapons at the bottom
        local left = { "Head", "Neck", "Shoulder", "Back", "Chest", "Shirt", "Tabard" }
        local right = { "Hands", "Waist", "Legs", "Feet", "Finger0", "Finger1", "Trinket0", "Trinket1" }
        local bottom = { "MainHand", "SecondaryHand", "Ranged" }
        for i, n in ipairs(left) do
            local b = rawget(_G, "Character" .. n .. "Slot")
            if b then b:SetSize(37, 37); b:SetPoint("TOPLEFT", CharacterFrame, "TOPLEFT", 21, -340 + (8 - i) * 43) end
        end
        for i, n in ipairs(right) do
            local b = rawget(_G, "Character" .. n .. "Slot")
            if b then b:SetSize(37, 37); b:SetPoint("TOPRIGHT", CharacterFrame, "TOPRIGHT", -21, -39 - (i - 1) * 43) end
        end
        for i, n in ipairs(bottom) do
            local b = rawget(_G, "Character" .. n .. "Slot")
            if b then b:SetSize(37, 37); b:SetPoint("BOTTOM", CharacterFrame, "BOTTOM", -43 + (i - 1) * 43, 30) end
        end
    end
    for k, c in pairs(CLASS_COLORS) do
        RAID_CLASS_COLORS[k] = { r = c[1], g = c[2], b = c[3], colorStr = string.format("ff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) }
    end
    Minimap:SetPoint("CENTER", UIParent, "BOTTOMLEFT", 1490, 790)
    for i, uf in ipairs(UNITFRAMES) do
        uf:SetSize(72, 36)
        local col, row = math.floor((i - 1) / 5), (i - 1) % 5
        uf:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 20 + col * 76, -220 - row * 38)
        local unit = rawget(uf, "unit")
        if unit then
            -- the first name: the game cuts a name short to one line on its group frames (the game's text, not AllSet's)
            uf.nameText:SetText(((UnitName(unit)) or ""):match("^%S*"))
            local _, class = UnitClass(unit)
            local c = RAID_CLASS_COLORS[class or ""]
            uf.healthBar:SetStatusBarColor(c.r, c.g, c.b)
        end
    end
end

-- The tooltip as the game would lay it out: 10 px in from its edges, the first line in a larger font, a line set in
-- GameTooltipTextSmall smaller, one in a font an add-on made (CreateFont: the hovers' gaps and scale) its size, a
-- double line's right side against the right edge (drawn at its alpha: the hover's badge hides it), at least as wide
-- as SetMinimumWidth; its frames (the scales, the badge, the dots) anchored to its lines.
-- Returns the lines as nodes, after placing the tooltip (T: the one shown, GameTooltip or AllSetTooltip) at the top
-- left of the screen (or its top left at atL, atT).
local TIP_PAD, TIP_GAP = 10, 2
local DOUBLE_GAP = 1.5          -- at least so far between a double line's two sides, in font sizes
function VISUAL_TOOLTIP(atL, atT, T)
    T = T or SHOWN_TIP()
    local name = T.tipName
    local lines, out = T.lines, {}
    local width = rawget(T, "minWidth") or 0
    local sizes, faces = {}, {}
    for i, t in ipairs(lines) do
        local face, size = TIP_FONT(T, i, T.fonts[i])
        faces[i], sizes[i] = face, size
        local d = T.doubles[i]
        if not T.wraps[i] then
            local w = TEXT_WIDTH(d and d[1] or t, size, face)
            if d then
                local rface, rsize = TIP_FONT(T, i, T.rfonts[i])
                w = w + TEXT_WIDTH(d[2], rsize, rface) + DOUBLE_GAP * size
            end
            width = math.max(width, w)
        end
    end
    width = math.max(width, 120)
    local heights, h = {}, TIP_PAD * 2
    for i, t in ipairs(lines) do
        local n = T.wraps[i] and TEXT_LINES(t, sizes[i], width, faces[i]) or 1
        heights[i] = t == " " and sizes[i] or math.max(n * sizes[i] + (n - 1) * 2, ICON_HEIGHT(t))      -- an inline icon makes its line taller
        h = h + heights[i] + (i > 1 and TIP_GAP or 0)
    end
    T.w, T.h = width + TIP_PAD * 2, h
    T.points = nil
    if atL then RECORD_POINT(T, "TOPLEFT", UIParent, "BOTTOMLEFT", atL, atT)
    else RECORD_POINT(T, "TOPLEFT", UIParent, "TOPLEFT", 20, -20) end
    local L, TOP = atL or 20, atT or (UIParent.h - 20)
    local y = TOP - TIP_PAD
    for i, t in ipairs(lines) do
        local size, c, d = sizes[i], T.colors[i], T.doubles[i]
        local top, bottom = y, y - heights[i]
        -- the line's place for what is anchored to it (an inline strip, the badge, the dots)
        -- anchored to the tooltip's top left, so they move with it when a window places it after Show
        local fsL, fsR = _G[name .. "TextLeft" .. i], _G[name .. "TextRight" .. i]
        local function At(fs, x, w)
            fs.points = { { p = "TOPLEFT", rel = T, relp = "TOPLEFT", x = x, y = top - TOP } }
            fs.w, fs.h = w, top - bottom
        end
        if fsL then At(fsL, TIP_PAD, width) end
        if d then
            local rface, rsize = TIP_FONT(T, i, T.rfonts[i])
            local rw = TEXT_WIDTH(d[2], rsize, rface)
            if fsL then At(fsL, TIP_PAD, TEXT_WIDTH(d[1], size, faces[i])) end
            if fsR then At(fsR, T.w - TIP_PAD - rw, rw) end
            out[#out + 1] = { t = "text", text = d[1], size = size, face = FACE_NAME(faces[i]), color = { d[3], d[4], d[5], T.alphas[i] or 1 }, justify = "LEFT",
                              rect = { L + TIP_PAD, bottom, L + TIP_PAD + TEXT_WIDTH((d[1]:gsub("%s+$", "")), size, faces[i]), top },
                              name = name .. ".line" .. i .. "left" }
            if (T.ralphas[i] or 1) > 0 then
                out[#out + 1] = { t = "text", text = d[2], size = rsize, face = FACE_NAME(rface), color = { c[1], c[2], c[3], T.ralphas[i] or 1 }, justify = "RIGHT",
                                  rect = { L + T.w - TIP_PAD - rw, bottom, L + T.w - TIP_PAD, top },
                                  name = name .. ".line" .. i .. "right" }
            end
        elseif t ~= " " then
            local wrap = T.wraps[i]
            local breaks = {}
            TEXT_LINES(t, size, wrap and width, faces[i], breaks)
            out[#out + 1] = { t = "text", text = t, size = size, face = FACE_NAME(faces[i]), breaks = breaks, color = { c[1], c[2], c[3], 1 }, justify = "LEFT",
                              width = wrap and width or nil,
                              rect = { L + TIP_PAD, bottom, L + TIP_PAD + (wrap and width or TEXT_WIDTH(t, size, faces[i])), top },
                              name = name .. ".line" .. i }
        end
        y = bottom - TIP_GAP
    end
    return out
end
-- The tooltip where the game shows it (Show in the fake client): beside its owner by SetOwner's anchor
-- (ANCHOR_RIGHT, the default: its bottom left at the owner's top right; ANCHOR_LEFT: its bottom right at the owner's
-- top left; ANCHOR_TOP: above it, centred; ANCHOR_BOTTOM: below it, centred), kept on the screen as the game keeps it;
-- each line's place kept for its font string's GetRect (the tooltip checks, TooltipChecks.lua)
function VISUAL_TOOLTIP_SHOW(T)
    T = T or GameTooltip
    VISUAL_TOOLTIP(nil, nil, T)                            -- its size
    rects, busy = {}, {}
    local owner = rawget(T, "owner")
    local o = owner and RECT(owner)
    local w, h = T.w, T.h
    local L, TOP = 20, UIParent.h - 20
    if o then
        local a = rawget(T, "anchor") or "ANCHOR_RIGHT"
        if a == "ANCHOR_TOP" then L, TOP = (o[1] + o[3]) / 2 - w / 2, o[4] + h
        elseif a == "ANCHOR_BOTTOM" then L, TOP = (o[1] + o[3]) / 2 - w / 2, o[2]
        elseif a == "ANCHOR_LEFT" then L, TOP = o[1] - w, o[4] + h
        else L, TOP = o[3], o[4] + h end
        L = math.max(0, math.min(L, UIParent.w - w))
        TOP = math.min(UIParent.h, math.max(TOP, h))
    end
    local out = {}
    local pat = "^" .. T.tipName .. "%.line(%d+)(%a*)$"
    for _, n in ipairs(VISUAL_TOOLTIP(L, TOP, T)) do      -- each line from the tooltip's top left: it moves with it
        local i, side = n.name:match(pat)
        local r = n.rect
        if i then out[i .. (side ~= "" and side or "left")] = { r[1] - L, r[2] - TOP, r[3] - L, r[4] - TOP } end
    end
    T.lineRects = out
end
-- A line's place now: where the tooltip is (a panel may place it after Show, ANCHOR_NONE)
function VISUAL_TIP_LINE(off, T)
    rects, busy = {}, {}
    local t = RECT(T or GameTooltip)
    if t then return t[1] + off[1], t[4] + off[2], off[3] - off[1], off[4] - off[2] end
end

-- The tooltip as drawn: its box, its lines, then its frames
function TOOLTIP_JSON()
    local T = SHOWN_TIP()
    local lines = VISUAL_TOOLTIP(nil, nil, T)
    local nodes = DUMP(T)
    local out = { { t = "tooltip", rect = RECT(T), name = T.tipName, kind = "GameTooltip", alpha = 1 } }
    for _, n in ipairs(lines) do n.kind, n.alpha = "FontString", 1; out[#out + 1] = n end
    for i = 2, #nodes do out[#out + 1] = nodes[i] end
    return out
end
function RAW(o, k) return rawget(o, k) end
-- Every row of a panel with a tooltip: its path and key, and where its hover frame, key, value and bar are, as
-- { left, bottom, right, top } (nil for one not shown)
function ROW_HOVERS(frameName)
    local f, out = _G[frameName], {}
    local function R(o) if o and rawget(o, "shown") then rects, busy = {}, {}; return RECT(o) end end
    for i = 1, f.drawnCount do
        local d = f.drawn[i]
        local l = d.kind == "row" and d.obj
        local h = l and rawget(l, "keyHover")
        if h and h.shown then
            out[#out + 1] = { path = d.path, key = l.key:GetText(), hover = R(h), keyRect = R(l.key), value = R(l.value),
                              bar = R(rawget(l, "bar")) }
        end
    end
    return out
end

-- Where the game put an object, as GetRect hands it back: left, bottom, width, height
function VISUAL_RECT(o)
    rects, busy = {}, {}
    local r = RECT(o)
    if r then return r[1], r[2], r[3] - r[1], r[4] - r[2] end
end

-- One frame of a movement (tests/frames.py), told as cheaply as it can be (Holger, 23 Dec 2026: every frame of every
-- movement; a DUMP takes 50 ms, a frame here a tenth of that): FRAMES_START(roots) begins, FRAME() tells every text and
-- drawn piece of the roots as it is now, one line each in the order the game draws them:
--   object, look, left, bottom, right, top, alpha, and what the piece is cut to when something cuts it
-- The look (its text and font, its art and colour) is a number FRAME_LOOKS explains once, as DUMP's nodes. The glyphs of
-- a text that moves (Motion.lua) are one piece, the text's: as wide and high as the glyphs that show.
local live                       -- { roots, kids, ids, objects, looks, new }
local sets                       -- what was placed, sized or written since the frame before: { [object] = { by, ... } }
local lastSet = setmetatable({}, { __mode = "k" })
MOTION_BY = nil                  -- why what Motion draws right now is drawn at once (FRAMES_START's wrappers), or nil
local function SnapLine(file, line)
    SNAP_LINES = SNAP_LINES or {}
    local lines = SNAP_LINES[file]
    if not lines then
        lines = {}
        SNAP_LINES[file] = lines
        local n = 0
        for l in io.lines(file) do n = n + 1; lines[n] = l:find("%-%-%s*snap:") ~= nil end
    end
    return lines[line]
end
-- A widget's setter ran (mock.lua): kept when it changed something, with who called it, the add-on's own line
function RECORD_SET(o, key, a, b, c, d)
    if not live then return end
    local was = lastSet[o]
    if not was then was = {}; lastSet[o] = was end
    local e = was[key]
    if e and e[1] == a and e[2] == b and e[3] == c and e[4] == d then return end
    was[key] = { a, b, c, d }
    local by, level = nil, 3
    while true do
        local i = debug.getinfo(level, "Sl")
        if not i then break end
        if i.source:sub(1, 1) == "@" then
            local file = i.source:sub(2)
            by = file:match("[^/\\]+$") .. ":" .. i.currentline
            if SnapLine(file, i.currentline) then by = by .. " (snap)" end
            break
        end
        level = level + 1
    end
    if key == "alpha" or key == "shown" then sets = sets or {}; return end      -- drawn again, but in its place
    if MOTION_BY then by = (by or "?") .. " (" .. MOTION_BY .. ")" end
    sets = sets or {}
    local l = sets[o]
    if not l then l = {}; sets[o] = l end
    l[#l + 1] = key .. " by " .. (by or "the game")
end
-- An object made while frames are told: where the game keeps it
function RECORD_MADE(o)
    if live and live.kids and o.parent then
        local k = live.kids[o.parent]
        if not k then k = {}; live.kids[o.parent] = k end
        k[#k + 1] = o
    end
end
function RECORD_MOVED_HOME() if live then live.kids = nil end end

-- Which files' values moved, by the line that asked Motion for it: { ["PartyPanel.lua:1046"] = true }
MOTION_ASKED = {}
function FRAMES_START(roots, Motion)
    live = { roots = {}, ids = {}, objects = {}, looks = {}, lines = {}, new = {}, nlooks = 0 }
    for _, r in ipairs(roots) do live.roots[#live.roots + 1] = r end
    sets = nil
    if Motion.toldFrames then return end
    Motion.toldFrames = true
    local held = {}
    local function Why(owner, key, prop, kind)
        local k = Motion.KINDS[kind]
        if held[owner] then return "held" end
        if Motion.Target(owner, key, prop) == nil then return "first drawing" end
        if k.duration == 0 then return "kind " .. kind end
    end
    local function Around(why, fn, ...)
        local before = MOTION_BY
        MOTION_BY = why
        fn(...)
        MOTION_BY = before
    end
    local function Asked(starts)
        if Motion.starts == starts then return end
        local level = 3
        local i = debug.getinfo(level, "Sl")
        while i and i.source:find("Motion.lua", 1, true) do level = level + 1; i = debug.getinfo(level, "Sl") end
        if i then MOTION_ASKED[(i.source:match("[^/\\]+$") or i.source) .. ":" .. i.currentline] = true end
    end
    local To, Text, Hold = Motion.To, Motion.Text, Motion.Hold
    function Motion.To(owner, key, prop, target, kind, apply, ctx)
        local n = Motion.starts
        Around(Why(owner, key, prop, kind), To, owner, key, prop, target, kind, apply, ctx)
        Asked(n)
    end
    function Motion.Text(owner, key, fs, text, kind, r, g, b)
        local n = Motion.starts
        local why = Why(owner, key, "text", kind or "text")
        -- a text with a colour code or a picture snaps (Motion.lua, Plain)
        local was = Motion.Target(owner, key, "text")
        if not why and ((text or "") .. tostring(was)):find("[|\n]") then why = "colour code" end
        Around(why, Text, owner, key, fs, text, kind, r, g, b)
        Asked(n)
    end
    function Motion.Hold(owner, on)
        held[owner] = on and true or nil
        Around("held", Hold, owner, on)
    end
end
function FRAMES_STOP() live = nil; sets = nil end
-- Whether anything was drawn since the frame before
function FRAME_DRAWN() return sets ~= nil end

-- The number of an object's look, by what it is made of; the object's own last one first, so a piece that only moves
-- costs a few comparisons. nil and the key when no object looked like that yet
local lookOf = setmetatable({}, { __mode = "k" })
local function Look(o, kind, a, b, c, d, e, f, g)
    local was = lookOf[o]
    if was and was[1] == kind and was[2] == a and was[3] == b and was[4] == c and was[5] == d and was[6] == e and was[7] == f
       and was[8] == g and was.live == live then return live.looks[was.key], was.key end
    local key = table.concat({ kind, tostring(a), tostring(b), tostring(c), tostring(d), tostring(e), tostring(f), tostring(g) }, "\1")
    lookOf[o] = { kind, a, b, c, d, e, f, g, key = key, live = live }
    return live.looks[key], key
end
local function NewLook(key, t)
    live.nlooks = live.nlooks + 1
    live.looks[key] = live.nlooks
    live.new[#live.new + 1] = { live.nlooks, t }
    return live.nlooks
end
local function Id(o)
    local id = live.ids[o]
    if not id then
        id = #live.objects + 1
        live.objects[id], live.ids[o] = o, id
    end
    return id
end

local format = string.format
function FRAME()
    rects, busy = {}, {}
    if not live.kids then live.kids = Collect(); live.kids.order = {} end
    local kids, out = live.kids, {}
    local function Put(o, look, r, alpha, clip)
        if clip and (r[3] <= clip[1] or r[1] >= clip[3] or r[4] <= clip[2] or r[2] >= clip[4]) then return end
        local c1, c2, c3, c4
        if clip then c1, c2, c3, c4 = clip[1], clip[2], clip[3], clip[4] end
        local mine = live.lines[o]                  -- its line of the frame before, by its look
        if not mine then mine = {}; live.lines[o] = mine end
        local l = mine[look]
        if not (l and l[1] == r[1] and l[2] == r[2] and l[3] == r[3] and l[4] == r[4] and l[5] == alpha and l[6] == c1
                and l[7] == c2 and l[8] == c3 and l[9] == c4) then
            l = { r[1], r[2], r[3], r[4], alpha, c1, c2, c3, c4 }
            l.text = format(clip and "%d %d %.3f %.3f %.3f %.3f %.3f %.3f %.3f %.3f %.3f" or "%d %d %.3f %.3f %.3f %.3f %.3f",
                            Id(o), look, unpack(l, 1, clip and 9 or 5))
            mine[look] = l
        end
        out[#out + 1] = l.text
    end
    for rootN, root in ipairs(live.roots) do
        if Shown(root) then
            local look, key = Look(root, "window", rootN)
            Put(root, look or NewLook(key, { t = "window", root = rootN }), RECT(root), Alpha(root))
        end
        for _, fr in ipairs(FramesDrawn(root, kids)) do
            local o, clip, base = fr.o, fr.clip, fr.alpha
            if base >= 0.02 and not Undrawn(o) then
                if rawget(o, "clips") then              -- its edge is where what it holds is cut
                    local look, key = Look(root, "clip", rootN)
                    Put(o, look or NewLook(key, { t = "clip", root = rootN }), RECT(o), base)
                end
                local bg = rawget(o, "backdrop") and rawget(o, "backdropColor")
                local r = (bg or rawget(o, "kind") == "StatusBar") and RECT(o)
                if bg and r then
                    local look, key = Look(o, "frame", rootN, bg[1], bg[2], bg[3], bg[4])
                    Put(o, look or NewLook(key, { t = "frame", root = rootN, backdrop = true, bg = bg }), r, base, clip)
                end
                local fillDrawn = rawget(o, "kind") ~= "StatusBar"
                local function Fill()
                    if fillDrawn then return end
                    fillDrawn = true
                    local v, lo, hi = rawget(o, "value"), rawget(o, "min") or 0, rawget(o, "max")
                    if not (r and v and hi and hi ~= lo) then return end
                    local look, key = Look(fr, "fill", rootN)
                    local w = (r[3] - r[1]) * math.max(0, math.min(1, (v - lo) / (hi - lo)))
                    Put(o, look or NewLook(key, { t = "fill", root = rootN }), { r[1], r[2], r[1] + w, r[4] }, base, clip)
                end
                local glyphs
                for _, rg in ipairs(RegionsDrawn(o, kids)) do
                    local c = rg.c
                    if rg.l >= LAYER.ARTWORK then Fill() end
                    local alpha, kind = base * (rawget(c, "alpha") or 1), rawget(c, "kind")
                    if kind == "FontString" then alpha = alpha * (rawget(c, "ca") or 1) end
                    if kind == "FontString" and rawget(c, "motionText") then        -- a glyph of a text that moves
                        local a = rawget(c, "alpha") or 1
                        if a >= 0.5 and rawget(c, "text") ~= " " and rawget(c, "text") ~= "" then
                            local of, gr = rawget(c, "points")[1].rel, RECT(c)
                            glyphs = glyphs or {}
                            local g = glyphs[of]
                            local look, key = Look(c, "glyph", rootN)
                            Put(c, look or NewLook(key, { t = "glyph", root = rootN }), gr, alpha, clip)
                            if not g then glyphs[of] = { gr[1], gr[2], gr[3], gr[4] }
                            else
                                g[1], g[2] = math.min(g[1], gr[1]), math.min(g[2], gr[2])
                                g[3], g[4] = math.max(g[3], gr[3]), math.max(g[4], gr[4])
                            end
                        end
                    elseif alpha >= 0.02 then
                        if kind == "FontString" then
                            local text = rawget(c, "text")
                            if text and text ~= "" then
                                local face, size = FONT_OF(c)
                                local wide, w = rawget(c, "w"), nil
                                local look, key = Look(c, "text", rootN, text, size, FACE_NAME(face), wide, rawget(c, "justifyH"),
                                                       rawget(c, "allsetOver"))
                                if not look then
                                    look = NewLook(key, { t = "text", root = rootN, text = text, size = size,
                                                          natural = TEXT_WIDEST(text, size, wide, face),
                                                          lines = TEXT_LINES(text, size, wide, face), justify = rawget(c, "justifyH"),
                                                          over = rawget(c, "allsetOver") and true or nil })
                                end
                                w = RECT(c)
                                if w then Put(c, look, w, alpha, clip) end
                            end
                        elseif kind == "Texture" then
                            local w = RECT(c)
                            if w and w[3] > w[1] and w[4] > w[2] then
                                local col, gr = Color(c), Gradient(c)
                                local look, key = Look(c, "tex", rootN, rawget(c, "tex"), rawget(c, "atlasName"),
                                                       col and (col[4] >= 0.5 and "solid" or "clear") or rawget(c, "va"),
                                                       rawget(c, "blend"), gr and true or nil, rawget(c, "portraitUnit"))
                                if not look then
                                    look = NewLook(key, { t = "tex", root = rootN, tex = rawget(c, "tex"), atlas = rawget(c, "atlasName"),
                                                          color = col, blend = rawget(c, "blend"), va = rawget(c, "va"),
                                                          gradient = gr, portrait = rawget(c, "portraitUnit"),
                                                          over = rawget(c, "allsetOver") and true or nil })
                                end
                                Put(c, look, w, alpha, clip)
                            end
                        end
                    end
                end
                Fill()
                if glyphs then
                    for of, g in pairs(glyphs) do
                        local text = rawget(of, "text")
                        local look, key = Look(g, "glyphs", rootN, text)
                        if not look then
                            local face, size = FONT_OF(of)
                            look = NewLook(key, { t = "text", root = rootN, text = text, glyphs = true,
                                                  lines = TEXT_LINES(text, size, rawget(of, "w"), face) })
                        end
                        Put(of, look, g, base, clip)
                    end
                end
            end
        end
    end
    local looks = live.new
    live.new = {}
    local why = sets
    sets = nil
    return table.concat(out, "\n"), #looks > 0 and Enc(looks) or nil, why
end
-- An object's name, for a report
function FRAME_NAME(id)
    if not globals then globals = {} end
    names = names or {}
    if not next(globals) then
        for k, v in pairs(_G) do if type(k) == "string" and type(v) == "table" and not globals[v] then globals[v] = k end end
    end
    return NameOf(live.objects[id])
end
-- What was set (why: one frame's sets, FRAME's third value) on whatever decides where an object is: itself, what it is
-- anchored to, and so on up: { "AllSetPartyPanel.count: x by DungeonPanel.lua:671 (snap)", ... }
function FRAME_WHY(id, why)
    local out, seen = {}, {}
    local function Look_(o)
        if type(o) ~= "table" or seen[o] or o == UIParent then return end
        seen[o] = true
        for _, s in ipairs(why and why[o] or {}) do out[#out + 1] = s end
        for _, pt in ipairs(rawget(o, "points") or {}) do Look_(pt.rel) end
        local p = rawget(o, "parent")
        if p and rawget(p, "scrollChild") == o then Look_(p) end
    end
    Look_(live.objects[id])
    return out
end
