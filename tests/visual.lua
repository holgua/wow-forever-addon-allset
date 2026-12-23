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

-- The game's font objects and their sizes
FONT_SIZE = { GameFontNormal = 12, GameFontHighlight = 12, GameFontNormalLarge = 16, GameFontHighlightLarge = 16,
              GameFontNormalSmall = 10, GameFontHighlightSmall = 10, GameFontDisableSmall = 10, GameFontNormalLeft = 12,
              NumberFontNormalSmall = 10, GameFontNormalHuge = 20, GameTooltipText = 12,
              GameTooltipTextSmall = 10 }
CHAR_W = 0.5            -- an average character's width, in font sizes (Friz Quadrata)

-- A text without its colour codes; an inline texture ("|T<file>:<height>:<width>|t") counts as characters as wide as it is
function PLAIN(text)
    text = tostring(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return (text:gsub("|T[^:|]*:(%d+):?(%d*)[^|]*|t", function(h, w)
        return ("#"):rep(math.ceil(tonumber(w ~= "" and w or h) / (12 * CHAR_W)))
    end))
end
-- The tallest inline texture in a text, or 0
function ICON_HEIGHT(text)
    local h = 0
    for n in tostring(text):gmatch("|T[^:|]*:(%d+)[^|]*|t") do h = math.max(h, tonumber(n)) end
    return h
end
function FONT_OF(fs)
    local fo = rawget(fs, "fontObject")
    if type(fo) == "table" then return rawget(fs, "fontSize") or fo.fontSize or FONT_SIZE[fo.name or ""] or 12 end
    -- a font object by its name: the game's sizes above, else AllSet's own (CreateFont)
    local own = fo and not FONT_SIZE[fo] and _G[fo]
    local size = rawget(fs, "fontSize") or FONT_SIZE[fo or ""] or type(own) == "table" and own.fontSize or 12
    return size
end
-- Lines a text takes at a width (nil: one line), wrapping between words
function TEXT_LINES(text, size, width)
    local plain = PLAIN(text)
    local per = width and width > 0 and math.max(1, math.floor(width / (size * CHAR_W))) or math.huge
    local lines, cur = 0, 0
    for para in (plain .. "\n"):gmatch("(.-)\n") do
        lines, cur = lines + 1, 0
        for word in para:gmatch("%S+") do
            local n = #word
            if cur == 0 then cur = n
            elseif cur + 1 + n <= per then cur = cur + 1 + n
            else lines = lines + 1; cur = n end
        end
    end
    return lines
end
function TEXT_SIZE(fs)
    local text = rawget(fs, "text") or ""
    local size = FONT_OF(fs)
    -- a width of 0 is no width in the game: the text is as wide as it is (the charts' labels, SetWidth(0))
    local w = rawget(fs, "w")
    if w == 0 then w = nil end
    local widest = 0
    for para in (PLAIN(text) .. "\n"):gmatch("(.-)\n") do widest = math.max(widest, #para) end
    local natural = widest * size * CHAR_W
    local lines = TEXT_LINES(text, size, w)
    return w or natural, rawget(fs, "h") or (lines * size + (lines - 1) * 2), natural
end

local function AnchorXY(r, p)
    local x = p:find("LEFT") and r[1] or p:find("RIGHT") and r[3] or (r[1] + r[3]) / 2
    local y = p:find("BOTTOM") and r[2] or p:find("TOP") and r[4] or (r[2] + r[4]) / 2
    return x, y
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
        if rawget(o, "template") == "UIPanelCloseButton" then w, h = w or 24, h or 24 end     -- the template's size
        if pts and #pts > 0 then
            local L, R, B, T, CX, CY
            local ok = true
            for _, pt in ipairs(pts) do
                local rr = RECT(pt.rel)
                if not rr then ok = false; break end
                local ax, ay = AnchorXY(rr, pt.relp)
                ax, ay = ax + pt.x, ay + pt.y
                if pt.p:find("LEFT") then L = ax elseif pt.p:find("RIGHT") then R = ax else CX = ax end
                if pt.p:find("BOTTOM") then B = ay elseif pt.p:find("TOP") then T = ay else CY = ay end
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
            -- placed by the game: a scroll frame's child at its top left, a window template's parts where the template
            -- puts them
            local p = rawget(o, "parent")
            local pr = p and RECT(p)
            if pr then
                local L, T = pr[1], pr[4]
                if rawget(p, "scrollChild") == o then
                    local v = rawget(p, "vscroll") or 0      -- scrolled: the child moves up by as much
                    r = { L, T - (h or 0) + v, L + (w or 0), T + v }
                elseif o == rawget(p, "NineSlice") or o == rawget(p, "Bg") then r = { pr[1], pr[2], pr[3], pr[4] }
                elseif o == rawget(p, "PortraitContainer") then r = { L - 5, T - 57, L + 57, T + 5 }
                elseif o == rawget(p, "CloseButton") then r = { pr[3] - 22, T - 20, pr[3] + 2, T + 4 }
                elseif p == rawget(rawget(p, "parent") or {}, "PortraitContainer") then r = { pr[1], pr[2], pr[3], pr[4] }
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

-- root's objects as the game draws them: frames by level (a frame without one is one above its parent), each frame's
-- backdrop, then its textures and font strings by layer, a bar's fill on ARTWORK
function DUMP(root)
    rects, busy, names, globals = {}, {}, {}, {}
    for k, v in pairs(_G) do if type(k) == "string" and type(v) == "table" and not globals[v] then globals[v] = k end end
    local kids = Collect(root)
    local frames, seq = {}, 0
    -- a scroll frame's child is drawn only where the scroll frame shows it (the Dungeons tab's body, 20 Dec 2026): what
    -- lies wholly outside goes, what lies partly outside is cut to it
    local function Walk(o, level, clip)
        if not Shown(o) then return end
        seq = seq + 1
        local lv = rawget(o, "level") or level
        local p = rawget(o, "parent")
        if p and rawget(p, "scrollChild") == o then clip = RECT(p) end
        frames[#frames + 1] = { o = o, level = lv, seq = seq, clip = clip }
        for _, c in ipairs(kids[o] or {}) do
            local k = rawget(c, "kind")
            if k ~= "Texture" and k ~= "FontString" and k ~= "MaskTexture" then Walk(c, lv + 1, clip) end
        end
    end
    Walk(root, rawget(root, "level") or 1)
    table.sort(frames, function(a, b) if a.level ~= b.level then return a.level < b.level end return a.seq < b.seq end)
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
        local hidden = p and (rawget(p, "highlight") == o or (rawget(p, "checkedTex") == o and not rawget(p, "checked")))
        if not hidden then
            Node(o, { t = "frame", level = fr.level, template = rawget(o, "template") or nil, checked = rawget(o, "checked"),
                      backdrop = rawget(o, "backdrop") and true or nil, bg = rawget(o, "backdropColor"),
                      border = rawget(o, "backdropBorder"), edge = rawget(o, "backdrop") and rawget(o, "backdrop").edgeSize,
                      modelUnit = rawget(o, "modelUnit"), disabled = rawget(o, "disabled") or nil,
                      bgFile = rawget(o, "backdrop") and rawget(o, "backdrop").bgFile or nil,
                      edgeFile = rawget(o, "backdrop") and rawget(o, "backdrop").edgeFile or nil })
            -- an edit box's text (the self test's results window), as many lines as its scroll frame shows
            local etext = rawget(o, "kind") == "EditBox" and rawget(o, "text")
            if etext and etext ~= "" then
                local r, size, w = RECT(o), FONT_OF(o), rawget(o, "w")
                local clip = p and RECT(p)
                if r then
                    local room = clip and (r[4] - clip[2]) or math.huge
                    local keep, used = {}, 0
                    for line in (etext .. "\n"):gmatch("(.-)\n") do
                        local h = TEXT_LINES(line, size, w) * (size + 2)
                        if used + h > room then break end
                        keep[#keep + 1], used = line, used + h
                    end
                    out[#out + 1] = { t = "text", name = NameOf(o) .. ".text", kind = "FontString",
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
            local regions = {}
            for i, c in ipairs(kids[o] or {}) do
                local k = rawget(c, "kind")
                if (k == "Texture" or k == "FontString" or k == "Line") and Shown(c) and rawget(c, "layer") ~= "HIGHLIGHT"
                   and rawget(o, "highlight") ~= c and not (rawget(o, "checkedTex") == c and not rawget(o, "checked")) then
                    regions[#regions + 1] = { c = c, l = LAYER[rawget(c, "layer") or "ARTWORK"] or 3, i = i }
                end
            end
            table.sort(regions, function(a, b) if a.l ~= b.l then return a.l < b.l end return a.i < b.i end)
            for _, rg in ipairs(regions) do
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
                              gradient = Gradient(c),
                              tc = rawget(c, "tcL") and { c.tcL, c.tcR, c.tcT, c.tcB } or nil })
                else
                    local text = rawget(c, "text")
                    if text and text ~= "" then
                        local _, _, natural = TEXT_SIZE(c)
                        Node(c, { t = "text", text = text, size = FONT_OF(c), color = Color(c),
                                  font = rawget(c, "fontObject"), justify = rawget(c, "justifyH"),
                                  -- the changelog's paragraphs (prose) are set to the top (SetJustifyV); the other
                                  -- texts are drawn in the middle of where they sit, as before 6 Dec 2026
                                  valign = rawget(c, "prose") and "TOP" or nil,
                                  outline = rawget(c, "fontFlags"), natural = natural, width = rawget(c, "w") })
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
local function Size(T, i, f)
    if i == 1 then return 14 end
    if f and f.fontSize then return f.fontSize end
    return f == GameTooltipTextSmall and 10 or 12
end
function VISUAL_TOOLTIP(atL, atT, T)
    T = T or SHOWN_TIP()
    local name = T.tipName
    local lines, out = T.lines, {}
    local width = rawget(T, "minWidth") or 0
    local sizes = {}
    for i, t in ipairs(lines) do
        local size = Size(T, i, T.fonts[i])
        sizes[i] = size
        local d = T.doubles[i]
        if not T.wraps[i] then
            local rsize = d and Size(T, i, T.rfonts[i]) or size
            width = math.max(width, d and (#PLAIN(d[1]) * size + #PLAIN(d[2]) * rsize + 3 * size) * CHAR_W or #PLAIN(t) * size * CHAR_W)
        end
    end
    width = math.max(width, 120)
    local heights, h = {}, TIP_PAD * 2
    for i, t in ipairs(lines) do
        local n = T.wraps[i] and TEXT_LINES(t, sizes[i], width) or 1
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
            local rsize = Size(T, i, T.rfonts[i])
            local rw = #PLAIN(d[2]) * rsize * CHAR_W
            if fsL then At(fsL, TIP_PAD, #PLAIN(d[1]) * size * CHAR_W) end
            if fsR then At(fsR, T.w - TIP_PAD - rw, rw) end
            out[#out + 1] = { t = "text", text = d[1], size = size, color = { d[3], d[4], d[5], T.alphas[i] or 1 }, justify = "LEFT",
                              rect = { L + TIP_PAD, bottom, L + TIP_PAD + #(PLAIN(d[1]):gsub("%s+$", "")) * size * CHAR_W, top },
                              name = name .. ".line" .. i .. "left" }
            if (T.ralphas[i] or 1) > 0 then
                out[#out + 1] = { t = "text", text = d[2], size = rsize, color = { c[1], c[2], c[3], T.ralphas[i] or 1 }, justify = "RIGHT",
                                  rect = { L + T.w - TIP_PAD - rw, bottom, L + T.w - TIP_PAD, top },
                                  name = name .. ".line" .. i .. "right" }
            end
        elseif t ~= " " then
            local wrap = T.wraps[i]
            out[#out + 1] = { t = "text", text = t, size = size, color = { c[1], c[2], c[3], 1 }, justify = "LEFT",
                              width = wrap and width or nil,
                              rect = { L + TIP_PAD, bottom, L + TIP_PAD + (wrap and width or #PLAIN(t) * size * CHAR_W), top },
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
