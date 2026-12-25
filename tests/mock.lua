-- Mock WoW client for one player. Python sets: ROSTER, ME, RAID, NOW, COMBAT, VERSION_STR,
-- NET_SEND(prefix, msg, channel, senderName, whisperTarget), CHAT_SEND(msg, channel).
-- WHISPER_FAILS = true: the game refuses add-on whispers (a name it can't resolve).
-- Roster entries: name, guid, class, online, level, role, map, near, afk, dnd, dead, ghost, realm (a player from another
-- realm), subgroup (1 to 8 in a raid).
-- SECRET_UNITS = true: like in an encounter, the game hands back secret names, GUIDs, levels and maps for the other group
-- members (SECRET_UNITS = "names": only names and levels, the GUIDs stay readable).
-- The game's Lua (5.1) rounds a tiny negative number up to -0, which prints "-0"; the tests' Lua gives a plain 0
do
    local ceil = math.ceil
    math.ceil = function(x) local n = ceil(x); if n == 0 and x < 0 then return -0.0 end; return n end
end
-- math.random as each player's own: the tests' Lua takes it from the C library, one sequence for every client in the
-- process, so a client in one scenario changed the numbers another scenario drew (a world made earlier in the file
-- changed how a later raid lost its messages). Each client draws from its own sequence, seeded by Python
-- (RANDOM_SEED: the world's seed and the player's place), the same however many clients came before.
do
    local state
    local function Seed(seed)       -- spread close seeds apart: seeds 1001 and 1002 would otherwise start alike
        state = ((seed or 1) * 48271 + 12345) % 2147483646 + 1
        for _ = 1, 8 do state = (state * 16807) % 2147483647 end
    end
    Seed(RANDOM_SEED)
    math.random = function(m, n)
        state = (state * 16807) % 2147483647
        local r = (state - 1) / 2147483646
        if not m then return r end
        if not n then m, n = 1, m end
        return m + math.floor(r * (n - m + 1))
    end
    math.randomseed = Seed
end
PRINTS = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) PRINTS[#PRINTS + 1] = m end, IsVisible = function() return true end,
                       GetRect = function() return 20, 150, 430, 120 end, GetEffectiveScale = function() return 1 end,
                       -- its lines as the game gives them back (the self test's chat window), and its font
                       GetNumMessages = function() return #PRINTS end, GetMessageInfo = function(_, i) return PRINTS[i] end,
                       GetFont = function() return "Fonts\\ARIALN.TTF", 14, "" end }
SlashCmdList = {}
UISpecialFrames = {}
tinsert = table.insert
LE_PARTY_CATEGORY_INSTANCE = 2
BackdropTemplateMixin = {}
RAID_CLASS_COLORS = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1, colorStr = "ffffffff" } end })
-- Where each class's crest sits in Interface\\TargetingFrame\\UI-Classes-Circles
CLASS_ICON_TCOORDS = { WARRIOR = { 0, 0.25, 0, 0.25 }, MAGE = { 0.25, 0.5, 0, 0.25 }, PALADIN = { 0, 0.25, 0.5, 0.75 },
                       DRUID = { 0.75, 1, 0, 0.25 }, ROGUE = { 0.5, 0.75, 0, 0.25 }, HUNTER = { 0, 0.25, 0.25, 0.5 },
                       SHAMAN = { 0.25, 0.5, 0.25, 0.5 }, PRIEST = { 0.5, 0.75, 0.25, 0.5 },
                       WARLOCK = { 0.75, 1, 0.25, 0.5 } }
-- The game draws a unit's face into a texture
function SetPortraitTexture(tex, unit) tex.portraitUnit = unit end

-- generic UI object: the methods below, the game's methods in GAME_METHODS, and nil for anything else (as in the game)
local function NOOP() end
-- Methods only some tests need, shared by every object so making one costs nothing more
SHARED = {}
-- Calls to the four widget methods a redraw makes most (SetText, SetPoint, Show, SetTextColor), for the panel's
-- performance budget (review PR 5)
WIDGET_CALLS = 0
-- Where a frame sits on screen (left, right, top, bottom set by a test), what it holds, and its textures as the
-- game hands them back
-- a Line: its ends as { point, relativeTo, x, y } (shared, so every fake frame stays as small as before)
function SHARED.CreateLine(self, _, layer) local l = self:CreateTexture(nil, layer); l.kind = "Line"; return l end
function SHARED.SetStartPoint(self, p, rel, x, y) self.from = { p, rel, x, y } end
function SHARED.SetEndPoint(self, p, rel, x, y) self.to = { p, rel, x, y } end
function SHARED.SetThickness(self, t) self.thickness = t end
function SHARED.SetDrawLayer(self, l) self.layer = l; if RECORD then RECORD_MOVED_HOME() end end
function SHARED.GetRight(self) return rawget(self, "right") end
function SHARED.GetBottom(self) return rawget(self, "bottom") end
function SHARED.GetChildren(self) return (table.unpack or unpack)(rawget(self, "frames") or {}) end
function SHARED.GetRegions(self)
    local r = {}
    for _, c in ipairs(self.children) do if c.kind == "Texture" or c.kind == "MaskTexture" or (RECORD and c.kind == "FontString") then r[#r + 1] = c end end
    return (table.unpack or unpack)(r)
end
-- As the game's widget types inherit: a Button, CheckButton, StatusBar and the rest are Frames too
local NOT_FRAMES = { Texture = true, MaskTexture = true, FontString = true, Line = true, GameTooltip = false }
function SHARED.IsObjectType(self, t)
    return self.kind == t or (t == "Button" and self.kind == "CheckButton") or (t == "Frame" and not NOT_FRAMES[self.kind])
end
function SHARED.EnableMouse(self, v) self.mouse = v and true or false end
-- Whether the pointer is over a frame, mouse on or off, as the game works it out from where the frame is: MOUSE_OVER is
-- the frame (or texture) under the pointer, and everything it sits on (its parents) counts as under it too
MOUSE_OVER = nil
function SHARED.IsMouseOver(self)
    local x = MOUSE_OVER
    while x do if x == self then return true end; x = rawget(x, "parent") end
    return false
end
function SHARED.IsMouseEnabled(self) return rawget(self, "mouse") or false end
function SHARED.GetAlpha(self) return rawget(self, "alpha") or 1 end
function SHARED.GetDrawLayer(self) return rawget(self, "layer") end
function SHARED.GetTexture(self) return rawget(self, "tex") end
function SHARED.GetAtlas(self) return rawget(self, "atlasName") end
function SHARED.GetSize(self) return rawget(self, "w"), rawget(self, "h") end
-- RECORD = true (the visual tests, tests/visual.lua): every anchor is kept, as the game keeps them, so each frame's
-- place on screen can be worked out; off, a frame keeps only its last SetPoint, as the other tests read it
function SHARED.ClearAllPoints(self) if RECORD then self.points = nil end end
function SHARED.SetAllPoints(self, rel)
    if RECORD then
        self.points = nil
        RECORD_POINT(self, "TOPLEFT", rel or self.parent, "TOPLEFT", 0, 0)
        RECORD_POINT(self, "BOTTOMRIGHT", rel or self.parent, "BOTTOMRIGHT", 0, 0)
    end
end
function SHARED.SetBackdrop(self, b) if RECORD then self.backdrop = b end end
function SHARED.SetBackdropColor(self, r, g, b, a) if RECORD then self.backdropColor = { r, g, b, a or 1 } end end
function SHARED.SetBackdropBorderColor(self, r, g, b, a) if RECORD then self.backdropBorder = { r, g, b, a or 1 } end end
-- Where the game put a frame, and what a status bar holds (the visual tests: /allset-tests in the test client)
function SHARED.GetRect(self) if RECORD then return VISUAL_RECT(self) end end
function SHARED.GetMinMaxValues(self) return rawget(self, "min"), rawget(self, "max") end
function SHARED.GetValue(self) return rawget(self, "value") end
function SHARED.GetParent(self) return rawget(self, "parent") end
-- A frame's global name (nil for one made without), and its widget type; the names kept beside the frames, not in
-- them: a new key in a frame changes the order pairs() walks it, and the visual tests name a frame by its first key
GLOBAL_NAMES = setmetatable({}, { __mode = "k" })
function SHARED.GetName(self) return GLOBAL_NAMES[self] end
function SHARED.GetObjectType(self) return self.kind end
function SHARED.SetClampedToScreen(self, v) if RECORD then self.clamped = v end end
function SHARED.SetClipsChildren(self, v) self.clips = v and true or false end
-- the game's getter is DoesClipChildren; it has no GetClipsChildren (the self test asked for that one, so the game's
-- list never clipped in its checks: Holger's run on 265-alpha)
function SHARED.DoesClipChildren(self) return self.clips end
-- A scroll frame of the game's template hides its bar while nothing is out of sight, when told to (scrollBarHideable)
SCROLL_OF, CHILD_OF = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
function SHARED.SetScrollChild(self, c)
    if RECORD then self.scrollChild = c end
    SCROLL_OF[c], CHILD_OF[self] = self, c
end
local function ScrollBarShown(o)
    local scroll = SCROLL_OF[o] or CHILD_OF[o] and o
    local bar = scroll and rawget(scroll, "scrollBarHideable") and rawget(scroll, "ScrollBar")
    if bar then bar.shown = (rawget(CHILD_OF[scroll], "h") or 0) > (rawget(scroll, "h") or 0) + 0.5 end
end
function SHARED.SetVerticalScroll(self, v)
    self.vscroll = v
    if self.sc.OnVerticalScroll then self.sc.OnVerticalScroll(self, v) end
end
function SHARED.GetVerticalScroll(self) return self.vscroll or 0 end
function SHARED.SetJustifyH(self, j) self.justifyH = j end
function SHARED.GetJustifyH(self) return rawget(self, "justifyH") or "CENTER" end      -- the game's own default
-- As in the game, a font object brings its colour along (FontColor): a text coloured before its font is set takes the
-- font's colour (in game, 15 Dec 2026: the hovers' small rows came out white)
function SHARED.SetFontObject(self, font)
    self.fontObject = font
    if rawget(self, "r") ~= nil then self.r, self.g, self.b = FontColor(font) end
end
function SHARED.SetDesaturated(self, v) self.desaturated = v end
function SHARED.GetTexCoord(self)
    local l, r, t, b = rawget(self, "tcL") or 0, rawget(self, "tcR") or 1, rawget(self, "tcT") or 0, rawget(self, "tcB") or 1
    return l, t, l, b, r, t, r, b
end
function SHARED.GetNumPoints(self) return rawget(self, "point") and 1 or 0 end
function SHARED.GetPoint(self)
    return rawget(self, "point"), rawget(self, "rel"), rawget(self, "relPoint"), rawget(self, "x"), rawget(self, "y")
end
function SHARED.SetHighlightTexture(self, t) self.highlight = t end
function SHARED.GetHighlightTexture(self) return rawget(self, "highlight") end
function SHARED.SetCheckedTexture(self, t) self.checkedTex = t end
function SHARED.SetBlendMode(self, m) self.blend = m end
-- A texture's colour running across it (the pointer's light, Mouse.lua): from one colour (CreateColor) to the other
function SHARED.SetGradient(self, orientation, from, to) self.gradient = { orientation, from, to } end
function SHARED.GetBlendMode(self) return rawget(self, "blend") or "BLEND" end
function SHARED.GetCheckedTexture(self) return rawget(self, "checkedTex") end
function SHARED.SetChecked(self, v) self.checked = v and true or false end
-- shared, not a field of every object: a new field would change the order pairs() walks a frame's fields in
function SHARED.GetUnboundedStringWidth(self) return self:GetStringWidth() end
function SHARED.GetChecked(self) return rawget(self, "checked") or false end
-- The game's widget methods that AllSet calls only for what they do on screen (strata, dragging, word wrap, zoom), each
-- on the widget types that have it in the game (Blizzard_APIDocumentationGenerated, Forever 1.60.1). Anything else
-- AllSet reads from a widget that the mock doesn't define and no test set is nil, as in the game: a misspelt method or
-- one the widget type doesn't have errors ("attempt to call a nil value"), and a field AllSet never set reads as nil,
-- not as a working function (until 5 Dec 2026 every unknown key was a no-op function, so `not f.topTab` was false
-- before the panel had ever chosen a tab).
local function Scale() return 1 end
local function VertexColor(self) return rawget(self, "vr") or 1, rawget(self, "vg") or 1, rawget(self, "vb") or 1 end
-- Strata and frame level as the game keeps them: a frame without its own takes its parent's strata, and a level one
-- above its parent's (TESTS.MouseSweep: which frame the pointer reaches, Holger, 6 Dec 2026)
local function SetFrameStrata(self, s) self.strata = s end
local function GetFrameStrata(self)
    local x = self
    while x do local s = rawget(x, "strata"); if s then return s end; x = rawget(x, "parent") end
    return "MEDIUM"
end
local FRAME_METHODS = { RegisterForDrag = NOOP, EnableMouseWheel = NOOP, SetFrameStrata = SetFrameStrata, GetFrameStrata = GetFrameStrata,
                        SetMovable = NOOP, StartMoving = NOOP, StopMovingOrSizing = NOOP, GetEffectiveScale = Scale,
                        GetStatusBarColor = function(self) return rawget(self, "r"), rawget(self, "g"), rawget(self, "b") end }
local BUTTON_METHODS = { RegisterForClicks = NOOP,
    -- greyed out: the game neither runs its click nor lights it (the quest panel's buttons, 11 Dec 2026)
    -- greyed out, the template's words turn grey as the game's disabled font does
    SetEnabled = function(self, on)
        self.disabled = not on
        local fs = rawget(self, "Text")
        if fs then fs:SetTextColor(on and 1 or 0.5, on and 0.82 or 0.5, on and 0 or 0.5) end
    end,
    Enable = function(self) self:SetEnabled(true) end,
    Disable = function(self) self:SetEnabled(false) end,
    IsEnabled = function(self) return not rawget(self, "disabled") end,
    GetFontString = function(self) return rawget(self, "Text") end,
    -- as the game's: runs the button's click script, as a left click would
    Click = function(self, button)
        local fn = self.sc and self.sc.OnClick
        if fn and not rawget(self, "disabled") then fn(self, button or "LeftButton", false) end
    end }
GAME_METHODS = {
    Frame = FRAME_METHODS,
    Button = setmetatable(BUTTON_METHODS, { __index = FRAME_METHODS }),
    CheckButton = BUTTON_METHODS,
    -- a PlayerModel of an NPC (the boss window): what it draws, how often it was asked, how far it is turned.
    -- NO_CREATURE_MODEL: the game has none (true), or none yet for these NPC IDs ({ [ID] = true })
    PlayerModel = setmetatable({
        SetPortraitZoom = NOOP,
        SetFacing = function(self, r) self.facing = r end,
        ClearModel = function(self) self.modelNpc = nil end,
        SetCreature = function(self, npc) self.modelNpc = npc; self.creatureAsks = (rawget(self, "creatureAsks") or 0) + 1 end,
        GetModelFileID = function(self)
            local npc, none = rawget(self, "modelNpc"), NO_CREATURE_MODEL
            if npc and not (none == true or none and none[npc]) then return 100000 + npc end
        end }, { __index = FRAME_METHODS }),
    -- a scroll bar AllSet draws itself (the boss window): a value set moves it and runs its script, as the game's
    Slider = setmetatable({ SetOrientation = NOOP, SetThumbTexture = function(self, t) self.thumbTexture = t end,
        GetValue = function(self) return rawget(self, "value") or 0 end,
        SetValue = function(self, v)
            v = math.max(self.min or 0, math.min(self.max or v, v))
            if v == rawget(self, "value") then return end
            self.value = v
            local t = rawget(self, "thumbTexture")
            if t then
                local room = (self:GetHeight() or 0) - (t:GetHeight() or 0)
                t:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -room * v / math.max(1, self.max or 1))
            end
            if self.sc and self.sc.OnValueChanged then self.sc.OnValueChanged(self, v) end
        end }, { __index = FRAME_METHODS }),
    -- IsTruncated: the game says whether a text was cut short; the fake client measures no text, so never, unless a test
    -- says so (fs.truncated)
    FontString = { SetJustifyV = NOOP, SetWordWrap = NOOP, GetEffectiveScale = Scale,
                   GetTextColor = function(self) return rawget(self, "r") or 1, rawget(self, "g") or 1, rawget(self, "b") or 1 end,
                   IsTruncated = function(self) return rawget(self, "truncated") or false end },
    -- the self test's results window: a text to copy (SelfTestWindow.lua)
    EditBox = setmetatable({ SetMultiLine = NOOP, SetAutoFocus = NOOP, SetMaxLetters = NOOP, SetTextInsets = NOOP,
                             HighlightText = function(self) self.highlighted = true end,
                             SetFocus = function(self) self.focused = true end,
                             ClearFocus = function(self) self.focused = false end }, { __index = FRAME_METHODS }),
    Texture = { GetVertexColor = VertexColor, GetEffectiveScale = Scale,
                SetRotation = function(self, r) self.rotation = r end },
    MaskTexture = { GetEffectiveScale = Scale },
    Line = { GetVertexColor = VertexColor, GetEffectiveScale = Scale },
}
OBJ_META = {}
for kind, methods in pairs(GAME_METHODS) do
    OBJ_META[kind] = { __index = function(_, k) return SHARED[k] or methods[k] end }
end
setmetatable(OBJ_META, { __index = function(t, kind)       -- ScrollFrame, StatusBar, GameTooltip: Frames
    local m = { __index = function(_, k) return SHARED[k] or FRAME_METHODS[k] end }
    rawset(t, kind, m)
    return m
end })
local function Obj(kind, parent)
    local o = { kind = kind, parent = parent, shown = true, ev = {}, sc = {}, children = {}, unit = false, guid = false, model = false, edges = false, state = false }
    function o:RegisterEvent(e)
        self.ev[e] = true
        if not EVENT_LISTED[self] then EVENT_LISTED[self] = true; EVENT_FRAMES[#EVENT_FRAMES + 1] = self end
    end
    function o:UnregisterEvent(e) self.ev[e] = nil end
    function o:SetScript(k, fn) self.sc[k] = fn end
    function o:HookScript(k, fn) local old = rawget(self.sc, k); self.sc[k] = function(...) if old then old(...) end; fn(...) end end
    function o:GetScript(k) return self.sc[k] end
    function o:SetText(t) self.text = t; WIDGET_CALLS = WIDGET_CALLS + 1; if RECORD then RECORD_SET(self, "text", t) end end
    function o:GetText() return rawget(self, "text") end
    function o:Show() self.shown = true; WIDGET_CALLS = WIDGET_CALLS + 1; if RECORD then RECORD_SET(self, "shown", true) end end
    function o:Hide()
        local was = self.shown
        self.shown = false; self.hides = (rawget(self, "hides") or 0) + 1
        if RECORD then RECORD_SET(self, "shown", false) end
        if RECORD and was and self.sc.OnHide then self.sc.OnHide(self) end     -- the visual tests: as the game does
    end
    function o:IsShown() return self.shown end
    function o:IsVisible() local x = self; while x do if not rawget(x, "shown") then return false end; x = rawget(x, "parent") end; return true end
    function o:SetShown(v)
        if RECORD and not v then self.hides = (rawget(self, "hides") or 0) + 1 end     -- the visual tests: as Hide
        self.shown = v and true or false
        if RECORD then RECORD_SET(self, "shown", self.shown) end
    end
    function o:SetSize(w, h) self.w, self.h = w, h; if RECORD then RECORD_SET(self, "w", w); RECORD_SET(self, "h", h) end end
    function o:SetWidth(w) self.w = w; if RECORD then RECORD_SET(self, "w", w) end end
    function o:SetHeight(h) self.h = h; ScrollBarShown(self); if RECORD then RECORD_SET(self, "h", h) end end
    function o:GetWidth() return rawget(self, "w") or 0 end
    function o:GetHeight() return rawget(self, "h") or 0 end
    function o:GetFrameLevel()
        local own = rawget(self, "level")
        if own then return own end
        local p = rawget(self, "parent")
        if p and rawget(self, "parentLevel") then return p:GetFrameLevel() end      -- the template's useParentLevel
        return p and p.GetFrameLevel and p:GetFrameLevel() + 1 or 1
    end
    function o:SetFrameLevel(l) self.level = l end
    function o:SetParent(p) self.parent = p; if RECORD then RECORD_MOVED_HOME() end end
    function o:SetShadowOffset(x, y) self.shadowX, self.shadowY = x, y end
    function o:GetShadowOffset()
        if rawget(self, "shadowX") then return self.shadowX, self.shadowY end
        if FONT_EDGE(rawget(self, "fontObject"), self) then return 1, -1 end
        return 0, 0
    end
    function o:SetShadowColor(r, g, b, a) self.shadowC = { r, g, b, a } end
    function o:GetShadowColor()
        local c = FONT_EDGE(rawget(self, "fontObject"), self) or { 0, 0, 0 }
        return c[1], c[2], c[3], c[4] or 1
    end
    function o:SetFont(file, size, flags)
        self.font, self.fontSize, self.fontFlags = file, size, flags
    end
    -- its font's face and size, as the game answers: what SetFont set, else its font object's
    function o:GetFont()
        local face, size = FONT_FACE(rawget(self, "fontObject"), rawget(self, "font"), rawget(self, "fontSize"))
        return FACE_FILE(face), size, rawget(self, "fontFlags") or ""
    end
    -- as high as the lines it takes at its width, as wide as its widest line: by the game's letters (text_measure.lua)
    function o:GetStringHeight()
        local face, size = FONT_FACE(rawget(self, "fontObject"), rawget(self, "font"), rawget(self, "fontSize"))
        return TEXT_HEIGHT(TEXT_LINES(tostring(rawget(self, "text") or ""), size, rawget(self, "w"), face), size)
    end
    function o:GetStringWidth()
        local face, size = FONT_FACE(rawget(self, "fontObject"), rawget(self, "font"), rawget(self, "fontSize"))
        return TEXT_WIDTH(tostring(rawget(self, "text") or ""), size, face)
    end
    function o:SetPoint(point, rel, relPoint, x, y)
        WIDGET_CALLS = WIDGET_CALLS + 1
        self.point, self.rel, self.relPoint, self.x, self.y = point, rel, relPoint, x, y
        if RECORD then RECORD_POINT(self, point, rel, relPoint, x, y); RECORD_SET(self, point, rel, relPoint, x, y) end
    end
    function o:GetLeft() return rawget(self, "left") end
    function o:GetTop() return rawget(self, "top") end
    function o:SetTextColor(r, g, b, a) WIDGET_CALLS = WIDGET_CALLS + 1; self.r, self.g, self.b = r, g, b; if RECORD then self.ca = a end end      -- no table: keeps garbage counts about AllSet
    function o:SetColorTexture(r, g, b, a) self.r, self.g, self.b = r, g, b; if RECORD then self.ca = a end end
    function o:SetTexture(t) self.tex = t; self.atlasName = nil end
    -- useSize: as large as the art (the game's sizes, tests/game_sizes.json)
    function o:SetAtlas(a, useSize)
        self.atlasName = a; self.tex = nil; self.tcL, self.tcR, self.tcT, self.tcB = 0, 1, 0, 1
        local art = useSize and GAME_SIZES.atlases[a]
        if art then self.w, self.h = art.size[1], art.size[2] end
    end
    function o:SetVertexColor(r, g, b, a) self.vr, self.vg, self.vb = r, g, b; if a then self.va = a end end
    function o:SetAlpha(a) self.alpha = a; if RECORD then RECORD_SET(self, "alpha", a) end end
    function o:AddMaskTexture(m) self.mask = m end
    function o:SetTexCoord(l, r, t, b, ...)
        if select("#", ...) == 4 then         -- the eight corners: top left, bottom left, top right, bottom right
            local _, _, rx = ...
            l, r, t, b = l, rx, r, b
        end
        self.tcL, self.tcR, self.tcT, self.tcB = l, r, t, b
    end
    function o:SetNonSpaceWrap(v) self.nonSpaceWrap = v end
    function o:CanNonSpaceWrap() return rawget(self, "nonSpaceWrap") and true or false end
    function o:SetMinMaxValues(lo, hi) self.min, self.max = lo, hi end
    if kind ~= "Slider" then function o:SetValue(v) self.value = v; if RECORD then RECORD_SET(self, "value", v) end end end
    function o:SetStatusBarColor(r, g, b) self.r, self.g, self.b = r, g, b end
    function o:SetStatusBarTexture(t) self.barTexture = t end
    -- a PlayerModel: the unit it draws, and how often the game was given one (it loads the character each time)
    function o:SetUnit(u) self.modelUnit = u; self.setUnits = (rawget(self, "setUnits") or 0) + 1 end
    function o:CreateFontString(_, layer, font)
        local fs = Obj("FontString", self); self.children[#self.children + 1] = fs
        fs.fontObject = font
        if RECORD then fs.layer = layer end
        return fs
    end
    function o:CreateTexture(_, layer, _, sub)
        local t = Obj("Texture", self); t.layer = layer; self.children[#self.children + 1] = t
        if RECORD then t.sublevel = sub end
        return t
    end
    function o:CreateMaskTexture(_, layer)
        local m = Obj("MaskTexture", self); m.layer = layer; self.children[#self.children + 1] = m; return m
    end
    if RECORD then RECORD_MADE(o) end
    return setmetatable(o, OBJ_META[kind or "Frame"])     -- one metatable per widget type: keeps garbage counts about AllSet
end
-- Every frame that registered an event, in the order they first did: the game sends an event to any frame, of any
-- type, named or not (until 5 Dec 2026 only unnamed Frames heard events here)
EVENT_FRAMES, EVENT_LISTED = {}, {}
-- WINDOW_TEMPLATE = true: the game knows ButtonFrameTemplate (C_XMLUtil.GetTemplateInfo), and a frame made from it has
-- its parts: NineSlice, Bg, the portrait in PortraitContainer, CloseButton, Inset
-- STATISTICS_TEMPLATE = false: the game has no StatisticsHeaderTemplate (Forever has it, from Blizzard_Statistics)
function C_XMLUtil_GetTemplateInfo(t)
    if t == "StatisticsHeaderTemplate" then return STATISTICS_TEMPLATE ~= false and { height = 26 } or nil end
    return WINDOW_TEMPLATE and t == "ButtonFrameTemplate" and {} or nil
end
C_XMLUtil = { GetTemplateInfo = function(t) return C_XMLUtil_GetTemplateInfo(t) end }
-- The window without its row of buttons, and with or without the portrait in its corner (SharedUIPanelTemplates.lua)
function ButtonFrameTemplate_HideButtonBar(f)
    f.buttonBarHidden = true
    f.Inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, 4)
end
local function Portrait(f, on)
    f.PortraitContainer.portrait:SetShown(on)
    if RECORD then WINDOW_BORDER(f, on) end
end
function ButtonFrameTemplate_HidePortrait(f) Portrait(f, false) end
function ButtonFrameTemplate_ShowPortrait(f) Portrait(f, true) end
function CreateFrame(kind, name, parent, template)
    if kind == "GameTooltip" then return NEW_TOOLTIP(name, parent) end
    local o = Obj(kind, parent)
    o.template = template or false
    if kind == "Button" or kind == "CheckButton" then o.mouse = true end     -- as the game makes them: they take the mouse
    if template == "ButtonFrameTemplate" then
        o.NineSlice, o.Bg, o.Inset = Obj("Frame", o), Obj("Texture", o), Obj("Frame", o)
        -- the border over the whole window, as the game's template sets it (setAllPoints): a child of the window as big as it
        o.NineSlice:SetAllPoints(o)
        o.PortraitContainer = Obj("Frame", o)
        o.PortraitContainer.portrait = Obj("Texture", o.PortraitContainer)
        o.TitleContainer = Obj("Frame", o)
        o.CloseButton = Obj("Button", o); o.CloseButton.mouse = true
        -- the levels the template sets its parts to, as the game drew them (the 251-alpha self test, 9 Dec 2026): the
        -- border 500, the portrait 400, the title bar and the close button 510, whatever the window's own level
        o.NineSlice.level, o.PortraitContainer.level, o.TitleContainer.level, o.CloseButton.level = 500, 400, 510, 510
        o.Inset.parentLevel = true
        if RECORD then WINDOW_ART(o) end
        -- the window's children (GetChildren): the border; the template's other parts are read by their keys
        o.frames = { o.NineSlice }
    end
    -- UIPanelScrollFrameTemplate (SharedUIPanelTemplates.xml): the scroll bar, a Slider right of the scroll frame, with an
    -- 18 x 16 ScrollUpButton above it and ScrollDownButton below it, Buttons that take the mouse and scroll on a click
    -- (until 6 Dec 2026 the fake client made none, and only the game's self test saw them take the mouse)
    -- UIPanelButtonTemplate: the game's button, its words on a font string of its own (Text), which SetText fills
    if template == "UIPanelButtonTemplate" then
        local fs = o:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        fs:SetPoint("CENTER", o, "CENTER", 0, 0)
        o.Text = fs
        function o:SetText(t) fs:SetText(t) end
        function o:GetText() return fs:GetText() end
    end
    if RECORD and TEMPLATE_ART[template] then TEMPLATE_ART[template](o) end
    if template == "UIPanelScrollFrameTemplate" then
        local bar = Obj("Slider", o)
        o.ScrollBar, o.frames = bar, { bar }
        bar.mouse = true
        bar:SetWidth(16)
        bar:SetPoint("TOPLEFT", o, "TOPRIGHT", 6, -16)
        bar:SetPoint("BOTTOMLEFT", o, "BOTTOMRIGHT", 6, 16)
        bar.frames = {}
        for i, key in ipairs({ "ScrollUpButton", "ScrollDownButton" }) do
            local b = Obj("Button", bar)
            b.mouse = true
            b:SetSize(18, 16)
            b:SetScript("OnClick", NOOP)
            if i == 1 then b:SetPoint("BOTTOM", bar, "TOP", 0, 0) else b:SetPoint("TOP", bar, "BOTTOM", 0, 0) end
            bar[key], bar.frames[i] = b, b
        end
        if RECORD then SCROLL_ART(o) end
    end
    if template and GAME_TEMPLATES[template] then GAME_TEMPLATES[template](o) end
    if parent then parent.frames = rawget(parent, "frames") or {}; parent.frames[#parent.frames + 1] = o end
    if kind ~= "Frame" or name then o.shown = true end
    if name then _G[name] = o; GLOBAL_NAMES[o] = name end
    return o
end
-- The game's ScrollBox tree list (Blizzard_SharedXML, Forever 1.60.1) as far as AllSet uses it (the changelog window,
-- 6 Dec 2026): CreateTreeDataProvider and its nodes (Insert, GetData, GetDepth, SetCollapsed, ToggleCollapsed,
-- IsCollapsed), CreateScrollBoxListTreeListView (padding, spacing, an element factory and an extent calculator),
-- ScrollUtil.InitScrollBoxListWithScrollBar, and the templates WowScrollBoxList, MinimalScrollBar and
-- StatisticsHeaderTemplate (Blizzard_Statistics/Camelot). A change to the data lays the list out again at once (the
-- game does it on its next frame). The list makes a frame only for an element wholly in view (the game makes one for
-- every element in view and clips the last; the pictures don't clip). Frames are pooled by template or frame type and
-- handed out last in, first out, as the game's pools do.
TreeDataProviderConstants = { RetainChildCollapse = false, DoInvalidation = false, SkipInvalidation = true,
                              ExcludeCollapsed = true, IncludeCollapsed = false }
ScrollBoxConstants = { RetainScrollPosition = true, DiscardScrollPosition = false, AlignBegin = 0, AlignCenter = 0.5,
                       AlignEnd = 1, NoScrollInterpolation = true }
local TreeNode = {}
TreeNode.__index = TreeNode
local function NewNode(provider, parent, data)
    return setmetatable({ provider = provider, parent = parent, data = data, nodes = {}, collapsed = false }, TreeNode)
end
function TreeNode:GetData() return self.data end
function TreeNode:GetNodes() return self.nodes end
function TreeNode:GetParent() return self.parent end
function TreeNode:GetDepth() local d, p = 0, self.parent; while p do d = d + 1; p = p.parent end; return d end
function TreeNode:Insert(data)
    local n = NewNode(self.provider, self, data)
    self.nodes[#self.nodes + 1] = n
    self.provider:Invalidate()
    return n
end
function TreeNode:IsCollapsed() return self.collapsed end
function TreeNode:SetCollapsed(c, _, skip)
    self.collapsed = c and true or false
    if not skip then self.provider:Invalidate() end
end
function TreeNode:ToggleCollapsed(_, skip) self:SetCollapsed(not self.collapsed, nil, skip); return self.collapsed end
function CreateTreeDataProvider()
    local p = {}
    p.root = NewNode(p, nil, {})
    function p:Insert(data) return self.root:Insert(data) end
    function p:GetRootNode() return self.root end
    function p:Invalidate() if self.box then self.box:FullUpdate() end end
    -- the nodes the list shows, in order: a closed node, but not what is in it
    function p:Visible()
        local out = {}
        local function Walk(n)
            for _, c in ipairs(n.nodes) do
                out[#out + 1] = c
                if not c.collapsed then Walk(c) end
            end
        end
        Walk(self.root)
        return out
    end
    return p
end
function CreateScrollBoxListTreeListView(indent, top, bottom, left, right, spacing)
    local v = { indent = indent, top = top or 0, bottom = bottom or 0, left = left or 0, right = right or 0,
                spacing = spacing or 0 }
    function v.SetElementFactory(self, fn) self.factory = fn end
    function v.SetElementExtentCalculator(self, fn) self.extent = fn end
    return v
end
ScrollUtil = { InitScrollBoxListWithScrollBar = function(box, bar, view)
    box.view, box.scrollBar, bar.scrollBox = view, bar, box
end }
POOL_KEY = setmetatable({}, { __mode = "k" })     -- beside the frames, not in them (see GLOBAL_NAMES)
GAME_TEMPLATES = {}
function GAME_TEMPLATES.WowScrollBoxList(box)
    box.clips = true                                        -- the game's ScrollBox clips what is scrolled out
    box.ScrollTarget = Obj("Frame", box)
    box.frames = { box.ScrollTarget }
    box.ScrollTarget:SetPoint("TOPLEFT", box, "TOPLEFT", 0, 0)
    box.offset, box.pool, box.active, box.total = 0, {}, {}, 0
    function box.SetDataProvider(self, dp, retain)
        if self.dp then self.dp.box = nil end
        self.dp, dp.box = dp, self
        if not retain then self.offset = 0 end
        self:FullUpdate()
    end
    function box.GetDataProvider(self) return self.dp end
    function box.FullUpdate(self)
        for _, fr in ipairs(self.active) do
            fr:Hide()
            local k = POOL_KEY[fr]
            self.pool[k] = self.pool[k] or {}
            table.insert(self.pool[k], fr)
        end
        self.active = {}
        local view, dp = self.view, self.dp
        if not (view and dp) then return end
        local nodes, ext = dp:Visible(), {}
        local H, W = self:GetHeight(), self:GetWidth()
        local total = view.top
        for i, n in ipairs(nodes) do
            ext[i] = view.extent(i, n)
            total = total + ext[i] + (i > 1 and view.spacing or 0)
        end
        total = total + view.bottom
        self.total = total
        self.offset = math.max(0, math.min(self.offset, total - H))
        self.ScrollTarget:SetSize(W, H)
        local y = view.top
        for i, n in ipairs(nodes) do
            if i > 1 then y = y + view.spacing end
            local top = y - self.offset
            if top >= 0 and top + ext[i] <= H then
                local template, init
                view.factory(function(t, fn) template, init = t, fn end, n)
                local pool = self.pool[template]
                local fr = pool and table.remove(pool)
                if not fr then
                    if GAME_TEMPLATES[template] then fr = CreateFrame("Button", nil, self.ScrollTarget, template)
                    else fr = CreateFrame(template, nil, self.ScrollTarget) end
                    POOL_KEY[fr] = template
                end
                fr:ClearAllPoints()
                fr:SetPoint("TOPLEFT", self.ScrollTarget, "TOPLEFT", view.left, -top)
                fr:SetSize(W - view.left - view.right, ext[i])
                fr:Show()
                self.active[#self.active + 1] = fr
                init(fr, n)
            end
            y = y + ext[i]
        end
        if self.scrollBar then self.scrollBar:Update(H, total, self.offset) end
    end
    -- scrolled by the wheel or the scroll bar; 0 the top, 1 the bottom
    function box.SetScrollPercentage(self, p)
        self.offset = math.max(0, (self.total - self:GetHeight()) * p)
        self:FullUpdate()
    end
    -- the game's ScrollToElementDataByPredicate on a tree list: the first open node the predicate takes, at the list's
    -- top (ScrollBoxConstants.AlignBegin) or bottom (AlignEnd)
    -- (predicate, alignment, offset, noInterpolation) as the game's: its ScrollBox.lua does arithmetic on the offset, a
    -- boolean there is an error in the game (251-alpha's self test run)
    function box.ScrollToElementDataByPredicate(self, pred, align, offset)
        offset = offset or 0
        local _ = offset + 0
        local view, y = self.view, self.view.top
        for i, n in ipairs(self.dp:Visible()) do
            if i > 1 then y = y + view.spacing end
            local e = view.extent(i, n)
            if pred(n) then
                local H = self:GetHeight()
                self.offset = math.max(0, math.min(align == ScrollBoxConstants.AlignEnd and y + e - H or y,
                                                   self.total - H))
                return self:FullUpdate()
            end
            y = y + e
        end
    end

    function box.ScrollToBegin(self) self:SetScrollPercentage(0) end
    function box.ScrollToEnd(self) self:SetScrollPercentage(1) end
    function box.HasScrollableExtent(self) return self.total > self:GetHeight() + 0.5 end
    function box.GetFrames(self) return self.active end
    box:SetScript("OnMouseWheel", function(self, delta)
        self.offset = self.offset - 30 * delta
        self:FullUpdate()
    end)
end
function GAME_TEMPLATES.MinimalScrollBar(bar)
    bar:SetWidth(8)
    local function Stepper(atlas, point, dir)
        local b = Obj("EventButton", bar)
        b.mouse = true
        b:SetSize(17, 11)
        b:SetPoint(point, bar, point, 0, 0)
        b.Texture = b:CreateTexture(nil, "BACKGROUND")
        b.Texture:SetAtlas(atlas)
        b.Texture:SetAllPoints(b)
        b:SetScript("OnMouseDown", function()
            local box = bar.scrollBox
            if box then box.offset = box.offset + 30 * dir; box:FullUpdate() end
        end)
        return b
    end
    bar.Back = Stepper("minimal-scrollbar-arrow-top", "TOP", -1)
    bar.Forward = Stepper("minimal-scrollbar-arrow-bottom", "BOTTOM", 1)
    local track = Obj("Frame", bar)
    track.mouse = true
    track:SetWidth(8)
    track:SetPoint("TOP", bar, "TOP", 0, -19)
    track:SetPoint("BOTTOM", bar, "BOTTOM", 0, 19)
    track:SetScript("OnMouseDown", NOOP)
    track.Middle = track:CreateTexture(nil, "ARTWORK")
    track.Middle:SetAtlas("!minimal-scrollbar-track-middle")
    track.Middle:SetAllPoints(track)
    local thumb = Obj("EventButton", track)
    thumb.mouse = true
    thumb:SetWidth(8)
    thumb:SetScript("OnMouseDown", NOOP)
    thumb.Middle = thumb:CreateTexture(nil, "ARTWORK")
    thumb.Middle:SetAtlas("minimal-scrollbar-small-thumb-middle")
    thumb.Middle:SetAllPoints(thumb)
    track.Thumb = thumb
    track.frames = { thumb }
    bar.Track = track
    bar.frames = { bar.Back, bar.Forward, track }
    function bar.SetHideIfUnscrollable(self, v) self.hideIfUnscrollable = v end
    -- where the thumb sits and how long it is: as much of the track as the list shows, at least 23
    function bar.Update(self, H, total, offset)
        local scrolls = total > H + 0.5
        if rawget(self, "hideIfUnscrollable") then self:SetShown(scrolls) end
        local trackH = H - 6 - 38
        local h = scrolls and math.max(23, trackH * H / total) or trackH
        local y = scrolls and (trackH - h) * offset / (total - H) or 0
        thumb:SetHeight(h)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOP", track, "TOP", 0, -y)
    end
end
-- Blizzard_Statistics/Camelot/StatisticsFrame.xml: StatisticsHeaderTemplate with StatisticsHeaderMixin
function GAME_TEMPLATES.StatisticsHeaderTemplate(b)
    b.mouse = true
    b:SetHeight(26)
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAtlas("common-button-list-collapseExpand")
    bg:SetAllPoints(b)
    b.StateIcon = b:CreateTexture(nil, "BORDER")
    b.StateIcon:SetPoint("RIGHT", b, "RIGHT", -8, -1)
    b.Name = b:CreateFontString(nil, "OVERLAY", "GameFontNormalLeft")
    b.Name:SetHeight(15)
    b.Name:SetJustifyH("LEFT")
    b.Name:SetPoint("LEFT", b, "LEFT", 10, 0)
    function b.Initialize(self, node)
        self.treeNode = node
        self.elementData = node:GetData()
        self.Name:SetText(self.elementData.name)
        self:RefreshStateIcon()
    end
    function b.RefreshStateIcon(self)
        self.StateIcon:SetAtlas(self.treeNode:IsCollapsed() and "common-button-list-plus" or "common-button-list-minus", true)
    end
    b:SetScript("OnClick", function(self)
        self.treeNode:ToggleCollapsed(TreeDataProviderConstants.RetainChildCollapse, TreeDataProviderConstants.DoInvalidation)
        self:RefreshStateIcon()
    end)
    -- the game's: a tooltip only for a name cut short
    b:SetScript("OnEnter", function(self)
        if not self.Name:IsTruncated() then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.Name:GetText())
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self) if GameTooltip:GetOwner() == self then GameTooltip:Hide() end end)
end
-- The changelog window's list as the game shows it: { { kind = "stage", name, count, closed } or { kind = "change",
-- head, text } }, top to bottom
function DEBUG_LIST(box)
    local out = {}
    local sorted = {}
    for _, fr in ipairs(box.active) do sorted[#sorted + 1] = fr end
    table.sort(sorted, function(a, b) return a.y > b.y end)
    for _, fr in ipairs(sorted) do
        if rawget(fr, "allsetEvery") then
            out[#out + 1] = { kind = "every", name = fr.Name:GetText(), count = fr.allsetEveryCount:GetText(),
                              closed = fr.treeNode:IsCollapsed(), icon = fr.StateIcon.atlasName or fr.StateIcon.tex,
                              button = fr }
        elseif rawget(fr, "allsetCount") then
            out[#out + 1] = { kind = "stage", name = fr.Name:GetText(), count = fr.allsetCount:GetText(),
                              closed = fr.treeNode:IsCollapsed(), icon = fr.StateIcon.atlasName or fr.StateIcon.tex,
                              button = fr }
        else
            out[#out + 1] = { kind = "change", head = fr.allsetHead.shown and fr.allsetHead:GetText() or "",
                              text = fr.allsetText:GetText(), h = fr.h, button = fr }
        end
    end
    return out
end
-- What the list holds as open, scrolled into view or not: each stage's name, each change's headline
function DEBUG_NODES(box)
    local out = {}
    for _, n in ipairs(box.dp:Visible()) do
        out[#out + 1] = n.data.stage and n.data.name or n.data.every and "Every change" or n.data.head
    end
    return out
end
UIParent = Obj("Frame")
GLOBAL_NAMES[UIParent] = "UIParent"
UIParent.w, UIParent.h = SCREEN_W or 1600, SCREEN_H or 900     -- the game's UI size at scale 1 on a 16:9 screen
-- The game's tooltip fonts: a line's own, and the small one an explanation may be set in
GameTooltipText = { name = "GameTooltipText" }
GameTooltipTextSmall = { name = "GameTooltipTextSmall" }
GameTooltipHeaderText = { name = "GameTooltipHeaderText" }
-- The game's quest fonts, which the quest and boss windows take when the game has them (it does): dark, no black shadow.
-- Missing here until 23 Dec 2026: every picture of the quest window showed the plain fonts in their place
QuestTitleFont = { name = "QuestTitleFont", r = 0, g = 0, b = 0 }
QuestFont = { name = "QuestFont", r = 0, g = 0, b = 0 }
QuestFontNormalSmall = { name = "QuestFontNormalSmall", r = 0.30, g = 0.18, b = 0 }
-- A colour (the game's ColorMixin): its parts and GetRGBA
function CreateColor(r, g, b, a)
    return { r = r, g = g, b = b, a = a or 1, GetRGBA = function(c) return c.r, c.g, c.b, c.a end }
end
-- The game's PixelUtil: sizes and places on whole pixels (at least minPixels); the fake client is at scale 1, so one
-- unit is one pixel and a size stays as it is, rounded
PixelUtil = {
    GetPixelToUIUnitFactor = function() return 1 end,
    SetWidth = function(r, w, minPixels) r:SetWidth(math.max(minPixels or 0, math.floor(w + 0.5))) end,
    SetHeight = function(r, h, minPixels) r:SetHeight(math.max(minPixels or 0, math.floor(h + 0.5))) end,
    SetPoint = function(r, point, rel, relPoint, x, y)
        r:SetPoint(point, rel, relPoint, math.floor((x or 0) + 0.5), math.floor((y or 0) + 0.5))
    end,
}

-- A font object an add-on makes (CreateFont): its size as SetFont sets it, which the pictures draw a line in
function CreateFont(name)
    local f = { name = name, fontSize = 12 }
    function f:SetFont(file, size, flags) self.file, self.fontSize, self.flags = file, size, flags end
    function f:GetFont() return self.file or "Fonts\\FRIZQT__.TTF", self.fontSize, self.flags end
    function f:SetTextColor(r, g, b, a) self.r, self.g, self.b, self.a = r, g, b, a end
    if name then _G[name] = f end
    return f
end
-- A font object's colour, which a font string takes when its font is set (FontString:SetFontObject): its own, set
-- with SetTextColor, else white (the game's tooltip fonts)
function FontColor(font)
    if type(font) == "table" and rawget(font, "r") then return font.r, font.g, font.b end
    local name = type(font) == "table" and rawget(font, "name") or type(font) == "string" and font or ""
    if name:find("Disable") then return 0.5, 0.5, 0.5 end
    if name:find("Normal") then return 1, 0.82, 0 end
    return 1, 1, 1
end
-- A tooltip line's face and size: the font set on it, else the game's (the first line larger)
function TIP_FONT(T, i, font)
    return FONT_FACE(font or (i == 1 and GameTooltipHeaderText or GameTooltipText))
end
TOOLTIP_METHODS = {}
local TT = TOOLTIP_METHODS
-- A tooltip as the game makes one (GameTooltip, or CreateFrame("GameTooltip", name, parent, "GameTooltipTemplate")):
-- its lines as font strings <name>TextLeft1 and on, a double line's right half in <name>TextRight1 and on
function NEW_TOOLTIP(name, parent)
    local T = Obj("GameTooltip", parent)
    T.tipName = name
    T.lines, T.colors, T.doubles, T.wraps, T.fonts, T.rfonts, T.alphas, T.ralphas = {}, {}, {}, {}, {}, {}, {}, {}
    for k, fn in pairs(TT) do T[k] = fn end
    GLOBAL_NAMES[T] = name
    _G[name] = T
    -- Their colours (a double line's left half its own), and in the visual tests their place on screen, where the
    -- tooltip was laid out beside its owner when shown (VISUAL_TOOLTIP_SHOW, tests/visual.lua): what the checks read
    local function TipLineRect(key)
        local r = RECORD and rawget(T, "lineRects")
        r = r and r[key]
        if r and VISUAL_TIP_LINE then return VISUAL_TIP_LINE(r, T) end
    end
    for i = 1, 80 do
        local L, R
        L = {
            GetText = function()
                local d = rawget(T, "doubles"); d = d and d[i]
                return d and d[1] or T.lines[i]
            end,
            SetText = function(_, t)                 -- the waiting dots (Hover.lua) write the line's text again
                local d = T.doubles[i]
                if d then d[1] = t else T.lines[i] = t end
            end,
            GetTextColor = function()
                local d = T.doubles[i]
                if d then return d[3], d[4], d[5] end
                local c = T.colors[i]
                if c then return c[1], c[2], c[3] end
            end,
            IsShown = function() return T.lines[i] ~= nil end,
            IsVisible = function() return T.lines[i] ~= nil and T.shown end,
            IsTruncated = function() return rawget(T, "cutLine") == i end,     -- a test says so
            -- its font: the game keeps it on the line until it is set again, whatever the tooltip shows next
            -- as in the game, a font object brings its own colour (the game's tooltip fonts white): a line coloured
            -- before its font is set reads white after (in game, 15 Dec 2026: every part row of a hover came out white)
            SetFontObject = function(_, font)
                T.fonts[i] = font ~= GameTooltipText and font or nil
                local r, g, b = FontColor(font)
                local d = T.doubles[i]
                if d then d[3], d[4], d[5] = r, g, b elseif T.lines[i] then T.colors[i] = { r, g, b } end
            end,
            SetTextColor = function(_, r, g, b)
                local d = T.doubles[i]
                if d then d[3], d[4], d[5] = r, g, b elseif T.lines[i] then T.colors[i] = { r, g, b } end
            end,
            GetFontObject = function() return T.fonts[i] or (i == 1 and GameTooltipHeaderText or GameTooltipText) end,
            SetAlpha = function(_, a) T.alphas[i] = a ~= 1 and a or nil end,
            GetAlpha = function() return T.alphas[i] or 1 end,
            GetStringWidth = function()
                local face, size = TIP_FONT(T, i, T.fonts[i])
                return TEXT_WIDTH(tostring(L.GetText() or ""), size, face)
            end,
            GetRect = function() return TipLineRect(i .. "left") end,
            GetParent = function() return T end }
        R = {
            GetText = function()
                local d = rawget(T, "doubles"); d = d and d[i]
                return d and d[2] or nil
            end,
            SetText = function(_, t) local d = T.doubles[i]; if d then d[2] = t end end,
            GetTextColor = function()
                local c = T.colors[i]
                if c then return c[1], c[2], c[3] end
            end,
            IsShown = function() return T.doubles[i] ~= nil end,
            IsVisible = function() return T.doubles[i] ~= nil and T.shown end,
            SetFontObject = function(_, font)
                T.rfonts[i] = font ~= GameTooltipText and font or nil
                if T.doubles[i] then T.colors[i] = { FontColor(font) } end
            end,
            SetTextColor = function(_, r, g, b) if T.doubles[i] then T.colors[i] = { r, g, b } end end,
            GetFontObject = function() return T.rfonts[i] or (i == 1 and GameTooltipHeaderText or GameTooltipText) end,
            SetAlpha = function(_, a) T.ralphas[i] = a ~= 1 and a or nil end,
            GetAlpha = function() return T.ralphas[i] or 1 end,
            GetStringWidth = function()
                local face, size = TIP_FONT(T, i, T.rfonts[i])
                return TEXT_WIDTH(tostring(R.GetText() or ""), size, face)
            end,
            GetRect = function() return TipLineRect(i .. "right") end,
            GetParent = function() return T end }
        _G[name .. "TextLeft" .. i], _G[name .. "TextRight" .. i] = L, R
    end
    return T
end
-- lines: the text of each line (a double line as "left  right"); colors: { r, g, b } of each (of the right side)
local function ClearDoubles(self) local d = rawget(self, "doubles"); for k in pairs(d) do d[k] = nil end end
function TT.SetText(self, t, r, g, b)
    self.lines = { t }; self.colors = { { r or 1, g or 0.82, b or 0 } }
    ClearDoubles(self)
    if RECORD then self.wraps = {} end
end
function TT.AddLine(self, t, r, g, b, wrap)
    self.lines[#self.lines + 1] = t
    self.colors[#self.lines] = { r or 1, g or 0.82, b or 0 }
    if RECORD and wrap then self.wraps[#self.lines] = true end      -- the visual tests: a line that wraps
end
function TT.AddDoubleLine(self, l, rt, lr, lg, lb, r, g, b)
    self.lines[#self.lines + 1] = l .. "  " .. rt
    self.colors[#self.lines] = { r or 1, g or 0.82, b or 0 }
    self.doubles[#self.lines] = { l, rt, lr or 1, lg or 0.82, lb or 0 }      -- its two halves, as the game draws them
end
function TT.ClearLines(self)
    self.lines, self.colors = {}, {}
    ClearDoubles(self)
    if self.sc.OnTooltipCleared then self.sc.OnTooltipCleared(self) end
end
function TT.NumLines(self) return #self.lines end
-- The game fills it with the item's or spell's own lines; here its name stands in for them
function TT.SetItemByID(self, id) self.item = "id:" .. id; self.lines = { "Item " .. id }; self.colors = { { 1, 1, 1 } } end
function TT.SetSpellByID(self, id) self.spell = "id:" .. id; self.lines = { "Spell " .. id }; self.colors = { { 1, 1, 1 } } end
-- An item link's tooltip as the game gives it (C_TooltipInfo.GetHyperlink): the item's name in its quality colour
-- (C_Item.GetItemInfo), "Item <link>" for one it doesn't know, "Binds when equipped", then for an equipped item of the
-- tests (50000 + slot) in a slot with durability the game's "Durability 50 / 50" (a link carries no durability, so the
-- game shows it full); ITEM_LINK_LEVEL adds the game's "Item Level N" line (a client that shows it)
local TIP_QUALITY = { [0] = { 0.62, 0.62, 0.62 }, { 1, 1, 1 }, { 0.12, 1, 0 }, { 0, 0.44, 0.87 }, { 0.64, 0.21, 0.93 },
                      [7] = { 0, 0.8, 1 } }
local NO_DURABILITY = { [2] = true, [4] = true, [11] = true, [12] = true, [13] = true, [14] = true, [19] = true }
function ITEM_LINK_LINES(link)
    LAST_ITEM_LINK = link            -- the last item tooltip the game was asked for (the tests read it)
    local name, _, quality, level = C_Item.GetItemInfo(link)
    local lines = { { leftText = name or ("Item " .. link), leftColor = TIP_QUALITY[quality or 1] or TIP_QUALITY[1] } }
    if ITEM_LINK_LEVEL and level then lines[#lines + 1] = { leftText = ITEM_LEVEL:format(level), leftColor = { 1, 0.82, 0 } } end
    lines[#lines + 1] = { leftText = "Binds when equipped" }
    local slot = (tonumber(link:match("item:(%d+)")) or 0) - 50000
    if slot >= 1 and slot <= 18 and not NO_DURABILITY[slot] then
        lines[#lines + 1] = { leftText = DURABILITY_TEMPLATE:format(50, 50) }
    end
    return lines
end
function TT.SetHyperlink(self, link)
    self.item = link; self.lines = {}; self.colors = {}
    ClearDoubles(self)
    for i, ln in ipairs(ITEM_LINK_LINES(link)) do
        local c = ln.leftColor or { 1, 1, 1 }
        self.lines[i], self.colors[i] = ln.leftText, { c[1], c[2], c[3] }
    end
end
function TT.SetMinimumWidth(self, w) if RECORD then self.minWidth = w end end
-- The game's own way to put a frame in a tooltip: in game it errors for AllSet (arithmetic on a secret value, Forever,
-- 3 Dec 2026), so it must never be called
function GameTooltip_InsertFrame() error("GameTooltip_InsertFrame called: arithmetic on a secret number value") end
function TT.SetOwner(self, o, anchor)
    self.owner = o; self.lines = {}; self.colors = {}
    ClearDoubles(self)
    if RECORD then      -- the visual tests: a new owner clears the tooltip, as the game does
        self.anchor, self.lineRects, self.cutLine = anchor, nil, nil
        self.wraps, self.minWidth = {}, nil
        if self.sc.OnTooltipCleared then self.sc.OnTooltipCleared(self) end
    end
end
function TT.GetOwner(self) return rawget(self, "owner") end
-- The visual tests: shown, it is laid out beside its owner, as the game does (VISUAL_TOOLTIP_SHOW)
function TT.Show(self)
    self.shown = true; WIDGET_CALLS = WIDGET_CALLS + 1
    LAST_TIP = self
    if RECORD and VISUAL_TOOLTIP_SHOW then VISUAL_TOOLTIP_SHOW(self) end
end
-- The game's unit tooltip (TooltipDataProcessor, Midnight): a group frame's OnEnter builds it (UNIT_TOOLTIP), and
-- every post call registered for units runs after the game's own lines; RefreshData builds it again for the same owner
TOOLTIP_POST_CALLS = {}
TooltipDataProcessor = { AddTooltipPostCall = function(kind, fn)
    TOOLTIP_POST_CALLS[kind] = TOOLTIP_POST_CALLS[kind] or {}
    table.insert(TOOLTIP_POST_CALLS[kind], fn)
end }
function UNIT_TOOLTIP(owner, unit)
    GameTooltip:SetOwner(owner)
    GameTooltip.tooltipUnit = unit
    GameTooltip:SetText(UnitName(unit) or "?")
    for _, fn in ipairs(TOOLTIP_POST_CALLS[2] or {}) do fn(GameTooltip, { type = 2 }) end
    GameTooltip:Show()
end
function TT.RefreshData(self)
    self.refreshes = (rawget(self, "refreshes") or 0) + 1
    local owner, unit = rawget(self, "owner"), rawget(self, "tooltipUnit")
    if owner and unit then UNIT_TOOLTIP(owner, unit) end
end
GameTooltip = NEW_TOOLTIP("GameTooltip")
-- The tooltip shown last and still shown (the details panel's hovers are on AllSet's own, AllSetTooltip): what the
-- tests read a hover from
function SHOWN_TIP()
    local t = rawget(_G, "LAST_TIP")
    if t and t.shown and t ~= GameTooltip then return t end
    return GameTooltip
end
function TIP_SHOWN() return SHOWN_TIP().shown and true or false end
function TIP_OWNER() return rawget(SHOWN_TIP(), "owner") end
-- Empties both tooltips' lines (a test about to hover)
function CLEAR_TIPS()
    for _, t in ipairs({ GameTooltip, rawget(_G, "AllSetTooltip") or false }) do
        if t then t.lines, t.colors = {}, {}; for k in pairs(t.doubles) do t.doubles[k] = nil end end
    end
end
-- A line of the tooltip shown: its left font string (side "Right": its right one)
function TIP_LINE(i, side) return _G[SHOWN_TIP().tipName .. "Text" .. (side or "Left") .. i] end
-- Hides every tooltip (the game's and AllSet's own)
function HIDE_TIPS()
    GameTooltip:Hide()
    local own = rawget(_G, "AllSetTooltip")
    if own then own:Hide() end
end
function FIRE(e, ...) for _, fr in ipairs(EVENT_FRAMES) do if fr.ev[e] and fr.sc.OnEvent then fr.sc.OnEvent(fr, e, ...) end end end

function hooksecurefunc(name, fn)
    local orig = _G[name]
    _G[name] = function(...) local r = orig(...); fn(...); return r end
end
function CompactUnitFrame_SetUnit(frame, unit) frame.unit = unit end

EventRegistry = { cbs = {} }
function EventRegistry:RegisterCallback(ev, fn, owner) self.cbs[ev] = { fn = fn, owner = owner } end
function CLICK_LINK(link) local c = EventRegistry.cbs.SetItemRef; if c then c.fn(c.owner, link) end end

-- time
TIMERS = {}
GetTime = function() return NOW end
EPOCH = 1796428800             -- the calendar time (time()) at NOW = 0: 5 Dec 2026
time = function() return EPOCH + math.floor(NOW) end
-- the game's date(): the fake clock in UTC, so a run's date is the same on every machine
date = function(fmt, t) return os.date("!" .. (fmt or "%c"):gsub("^!", ""), t or time()) end
-- The game's Screenshot(): the picture is taken at the end of a later frame, then SCREENSHOT_SUCCEEDED. SHOTS keeps,
-- for each, the names of AllSet's windows (and the game's tooltip) shown when it was taken (the self test must keep
-- its window open till then);
-- SHOT_FAILS: how many of the next ones fail (SCREENSHOT_FAILED)
SHOTS, SHOT_FAILS, SHOT_TIMES = {}, 0, {}      -- SHOT_TIMES: when each Screenshot() was called
local SHOWN_AT_SHOT = { "AllSetPartyPanel", "AllSetBagWindow", "AllSetTalentWindow", "AllSetChangelog",
                        "AllSetDetailsPanel", "CharacterFrame", "GameTooltip", "AllSetTooltip" }
function Screenshot()
    SHOT_TIMES[#SHOT_TIMES + 1] = NOW
    C_Timer.After(0.2, function()
        local shown = {}
        for _, n in ipairs(SHOWN_AT_SHOT) do
            local f = rawget(_G, n)
            if f and f.IsVisible and f:IsVisible() then shown[#shown + 1] = n end
        end
        SHOTS[#SHOTS + 1] = table.concat(shown, ",")
        if SHOT_FAILS > 0 then SHOT_FAILS = SHOT_FAILS - 1; FIRE("SCREENSHOT_FAILED")
        else FIRE("SCREENSHOT_SUCCEEDED") end
    end)
end
-- A timer of a moment's length runs a moment later, as the game runs it in a later frame (a wait worked out from times
-- that aren't whole, as the simulated party's, can leave 1e-15 s: run now, it would ask for itself again for ever)
C_Timer = { After = function(d, fn)
    if d > 0 and d < 1e-6 then d = 1e-6 end
    TIMERS[#TIMERS + 1] = { due = NOW + d, fn = fn }
end }
function NEXT_DUE()
    local m
    for _, t in ipairs(TIMERS) do if not m or t.due < m then m = t.due end end
    return m
end
function RUN_DUE()
    -- the frames between two timers: the motion driver (Motion.lua) runs, as the game runs it every frame while
    -- something moves, so what moved has landed when a timer looks (the self test's screenshots wait for that)
    local d = PR and PR.Motion and PR.Motion.driver
    local step = d and rawget(d.sc, "OnUpdate")
    if step then step(d, 0) end
    local ran = true
    while ran do
        ran = false
        for i, t in ipairs(TIMERS) do
            if t.due <= NOW + 1e-9 then table.remove(TIMERS, i); t.fn(); ran = true; break end
        end
    end
end

-- group
local function Member(unit)
    if unit == "player" then return ROSTER[ME] end
    if unit == "pet" then return PET end
    if unit == "target" then           -- TARGET: a GUID; someone in the group, or anything else (no roster entry)
        if not TARGET then return nil end
        for _, m in ipairs(ROSTER) do if m.guid == TARGET then return m end end
        return { guid = TARGET }
    end
    if RAID then local i = tonumber(unit:match("^raid(%d+)$")); return i and ROSTER[i] end
    local i = tonumber(unit:match("^party(%d+)$")); if not i then return nil end
    local k = 0
    for idx = 1, #ROSTER do if idx ~= ME then k = k + 1; if k == i then return ROSTER[idx] end end end
end
local function Field(u, k) local m = Member(u); return m and m[k] end
IsInRaid = function() return RAID == true end
IsInGroup = function(cat) if cat == LE_PARTY_CATEGORY_INSTANCE then return false end return #ROSTER > 1 end
GetNumGroupMembers = function() return #ROSTER end
GetNumSubgroupMembers = function() return #ROSTER - 1 end
UnitExists = function(u) return Member(u) ~= nil end
-- Secret values as the game hands them to add-ons (warcraft.wiki.gg "Secret aspects", Midnight): type() gives the
-- real type (a secret level is a "number", a secret name a "string"); arithmetic, ordering, indexing and calling one
-- are errors; concatenating one gives a secret string. Not modelled, as Lua 5.1 can't: == with a non-secret of the
-- same type (an error in the game, false here), # and a secret as a table key (errors in the game). SECRET is a
-- secret number, SECRET_STRING a secret name or GUID, SECRET_BOOL a secret yes or no.
SECRET_TYPES = {}
do
    local function Refuse(what) return function() error("attempt to " .. what .. " a secret value", 2) end end
    local function Make(t)
        local s = setmetatable({}, {
            __tostring = function() return "secret" end,
            __index = Refuse("index"), __newindex = Refuse("index"), __call = Refuse("call"),
            __add = Refuse("perform arithmetic on"), __sub = Refuse("perform arithmetic on"),
            __mul = Refuse("perform arithmetic on"), __div = Refuse("perform arithmetic on"),
            __mod = Refuse("perform arithmetic on"), __pow = Refuse("perform arithmetic on"),
            __unm = Refuse("perform arithmetic on"), __lt = Refuse("compare"), __le = Refuse("compare"),
            __concat = function() return SECRET_STRING end,
        })
        SECRET_TYPES[s] = t
        return s
    end
    SECRET, SECRET_STRING, SECRET_BOOL = Make("number"), Make("string"), Make("boolean")
    local rawtype = type
    type = function(v) return SECRET_TYPES[v] or rawtype(v) end
end
issecretvalue = function(v) return SECRET_TYPES[v] ~= nil end
-- An other member's value while the game keeps it secret (SECRET_UNITS)
local function Hidden(u, guidToo)
    if not SECRET_UNITS or Member(u) == nil or Member(u) == ROSTER[ME] then return false end
    return SECRET_UNITS ~= "names" or not guidToo
end
UnitGUID = function(u) if Hidden(u, true) then return SECRET_STRING end return Field(u, "guid") end
-- splitName: like Forever may do, UnitName hands back the first and the last name as two values (to check in game).
-- realm: a player from another realm; UnitName gives the realm as its second value, GetUnitName(u, true) "Name-Realm".
UnitName = function(u)
    if Hidden(u) then return SECRET_STRING, SECRET_STRING end
    local n = Field(u, "name")
    if n and Field(u, "realm") then return n, Field(u, "realm") end
    if n and Field(u, "splitName") then return n:match("^(%S+) (.+)$") end
    return n
end
GetUnitName = function(u, showServer)
    if Hidden(u) then return SECRET_STRING end
    local n, realm = Field(u, "name"), Field(u, "realm")
    if n and realm and showServer then return n .. "-" .. realm end
    return n
end
GetRaidRosterInfo = function(i) local m = RAID and ROSTER[i]; if m then return m.name, 0, m.subgroup end end
UnitClass = function(u) local c = Field(u, "class"); return c and (c:sub(1, 1) .. c:sub(2):lower()), c end
-- faction: "Alliance" (the default) or "Horde"; "none" for a unit without one
UnitFactionGroup = function(u)
    if Member(u) == nil then return nil end
    local f = Field(u, "faction") or "Alliance"
    if f == "none" then return nil end
    return f, f
end
UnitIsConnected = function(u) return Field(u, "online") end
UnitLevel = function(u) if Hidden(u) then return SECRET end return Field(u, "level") or 20 end
UnitGroupRolesAssigned = function(u) return Field(u, "role") or "NONE" end
UnitIsAFK = function(u) return Field(u, "afk") end
-- Framerate and world latency (Performance.lua): FPS and LATENCY a number, or a list taken in turn, one per call, "secret"
-- for a secret value; FPS_MISSING and NET_MISSING: the game has no such function. CVARS: the game's options AllSet reads
-- (the background framerate cap, on at 30 as the game's default). MOVING: the player's character runs.
FPS, LATENCY = FPS or 60, LATENCY or 80
local perfTurn = {}
local function PerfValue(name, v)
    if type(v) == "table" then
        perfTurn[name] = (perfTurn[name] or 0) % #v + 1
        v = v[perfTurn[name]]
    end
    if v == "secret" then return SECRET end
    return v
end
if not FPS_MISSING then GetFramerate = function() return PerfValue("fps", FPS) end end
if not NET_MISSING then GetNetStats = function() return 0.5, 0.2, 40, PerfValue("ms", LATENCY) end end
CVARS = CVARS or { useMaxFPSBk = "1", maxFPSBk = "30", UnitNameOwn = "1", UnitNameFriendlyPlayerName = "1",
                  UnitNameEnemyPlayerName = "1", UnitNamePlayerGuild = "1", UnitNamePlayerPVPTitle = "0",
                  nameplateShowFriends = "0", nameplateShowEnemies = "1" }
-- SetCVar: the game refuses the nameplate settings in a fight (CVAR_COMBAT_REFUSED, to check in game)
C_CVar = { GetCVar = function(name) return CVARS[name] end,
           SetCVar = function(name, value)
               if COMBAT and name:find("^nameplate") then error("blocked in combat") end
               CVARS[name] = tostring(value)
               return true
           end }
SetCVar = C_CVar.SetCVar
GetCVar = C_CVar.GetCVar
GetUnitSpeed = function(u) if u == "player" and MOVING then return 7, 7, 4.5, 4.7 end return 0, 7, 4.5, 4.7 end
UnitAffectingCombat = function(u) return u == "player" and COMBAT == true end
UnitIsDND = function(u) return Field(u, "dnd") end
UnitIsDead = function(u) return Field(u, "dead") end
UnitIsGhost = function(u) return Field(u, "ghost") end
-- Whether the game draws the member's character for this client: online and not out of sight (unseen: too far away
-- or in another zone); always for yourself
UnitIsVisible = function(u) local m = Member(u); return m ~= nil and m.online and (m == ROSTER[ME] or not m.unseen) end
UnitIsGroupLeader = function(u) local m = Member(u); return m ~= nil and m == ROSTER[LEADER_INDEX or 1] end
UnitIsUnit = function(a, b) return UnitGUID(a) ~= nil and UnitGUID(a) == UnitGUID(b) end
-- Like the game: UnitInRange only ever hands add-ons secret values (SecretReturns); UnitDistanceSquared
-- measures. DISTANCE_UNCHECKED = true: the game doesn't say (as in some instances).
UnitInRange = function(u) return SECRET_BOOL, SECRET_BOOL end
UnitDistanceSquared = function(u)
    if DISTANCE_UNCHECKED or UnitIsUnit(u, "player") then return 0, false end
    return Field(u, "near") and 400 or 6400, true
end
-- The maps as the game keeps them (Classic's UI map IDs, the party quest filter's, 10 Dec 2026): [map ID] = { name, type
-- (Enum.UIMapType: 0 cosmic, 1 world, 2 continent, 3 zone, 4 dungeon), parent }. A map named by a string (the tests'
-- "Westfall") is its own name, with no type and no parent.
MAP_INFO = MAP_INFO or {
    [946] = { "Cosmic", 0 }, [947] = { "Azeroth", 1, 946 },
    [1415] = { "Eastern Kingdoms", 2, 947 }, [1414] = { "Kalimdor", 2, 947 },
    [1429] = { "Elwynn Forest", 3, 1415 }, [1436] = { "Westfall", 3, 1415 }, [1431] = { "Duskwood", 3, 1415 },
    [1453] = { "Stormwind City", 3, 1415 }, [1455] = { "Ironforge", 3, 1415 }, [1428] = { "Burning Steppes", 3, 1415 },
    [1422] = { "Western Plaguelands", 3, 1415 }, [1433] = { "Redridge Mountains", 3, 1415 },
    [1439] = { "Darkshore", 3, 1414 }, [1452] = { "Winterspring", 3, 1414 }, [1438] = { "Teldrassil", 3, 1414 },
    [291] = { "The Deadmines", 4, 1436 }, [292] = { "The Deadmines", 4, 1436 },
}
C_Map = {
    GetBestMapForUnit = function(u)
        if Hidden(u) then return SECRET end
        if not Field(u, "online") then return nil end; return Field(u, "map")
    end,
    -- a map's name: MAP_NAMES[id] for a real map ID (the simulated party's, Python sets it), else MAP_INFO's, else the
    -- map as given; its type and parent from MAP_INFO
    GetMapInfo = function(id)
        local m = type(id) == "number" and MAP_INFO[id]
        if m then return { mapID = id, name = MAP_NAMES and MAP_NAMES[id] or m[1], mapType = m[2], parentMapID = m[3] or 0 } end
        return { name = MAP_NAMES and MAP_NAMES[id] or id }
    end,
    -- every map below id (allDescendants) or right below it, as the game lists them: { mapID, name, mapType, parentMapID }
    GetMapChildrenInfo = function(id, _, all)
        local out = {}
        local function Below(p)
            local ids = {}
            for k, m in pairs(MAP_INFO) do if m[3] == p then ids[#ids + 1] = k end end
            table.sort(ids)
            for _, k in ipairs(ids) do
                local m = MAP_INFO[k]
                out[#out + 1] = { mapID = k, name = MAP_NAMES and MAP_NAMES[k] or m[1], mapType = m[2], parentMapID = p }
                if all then Below(k) end
            end
        end
        Below(id)
        return out
    end,
}
-- The class names in the client's language (English here; a test sets others), and the professions' (by skill line)
LOCALIZED_CLASS_NAMES_MALE = LOCALIZED_CLASS_NAMES_MALE or { WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter",
    ROGUE = "Rogue", PRIEST = "Priest", SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid" }
LOCALIZED_CLASS_NAMES_FEMALE = LOCALIZED_CLASS_NAMES_FEMALE or LOCALIZED_CLASS_NAMES_MALE
PROFESSION_NAMES = PROFESSION_NAMES or { [171] = "Alchemy", [164] = "Blacksmithing", [185] = "Cooking",
    [333] = "Enchanting", [202] = "Engineering", [129] = "First Aid", [356] = "Fishing", [182] = "Herbalism",
    [165] = "Leatherworking", [186] = "Mining", [393] = "Skinning", [197] = "Tailoring" }
if not TRADESKILL_MISSING then
    C_TradeSkillUI = { GetTradeSkillDisplayName = function(id) return PROFESSION_NAMES[id] end }
end
InCombatLockdown = function() return COMBAT == true end

-- The talent system as WoW Forever has it (checked in game): one tree, one currency, quantity = unspent.
-- Python sets UNSPENT (a number) or TALENTS_MISSING (no talent API at all).
UNSPENT = UNSPENT or 0
if not TALENTS_MISSING then
    C_ClassTalents = { GetActiveConfigID = function() return 7001 end }
    C_Traits = {
        GetConfigInfo = function(id) return { ID = id, treeIDs = { TALENT_TREE_ID or 790 } } end,
        GetTreeCurrencyInfo = function(_, _, _)
            return { { traitCurrencyID = 3820, quantity = UNSPENT, spent = 13, maxQuantity = 13 + UNSPENT, spentInTree = 13 } }
        end,
    }
end
-- The talent trees as WoW Forever keeps them (ForeverPlusPlus's notes and GW2 UI, 4 Dec 2026): the class's three tabs are display
-- groups of the one tree, each talent a node in the group of its tab, placed by posX/posY (600 apart;
-- each tab 4000 further right). Python sets TALENT_TABS ({ { id, name, icon } }) and TALENT_NODES ({ { tab, tier, col, max,
-- rank, spell, to = { index of the talent an arrow points to } } }, tier and column from 0), or TALENT_TREES_MISSING
-- (no group or node API). By default a level 22 Paladin with 13 points in Retribution, the layout of Holger's
-- screenshot (4 Dec 2026). A system node outside every tab (node 49999) is never a talent.
TALENT_TABS = TALENT_TABS or { { id = 11650, name = "Holy", de = "Heilig", icon = 135920 },
                               { id = 11657, name = "Protection", de = "Schutz", icon = 135893 },
                               { id = 11670, name = "Retribution", de = "Vergeltung", icon = 135873 } }
TALENT_NODES = TALENT_NODES or {
    { tab = 1, tier = 0, col = 1, max = 5, rank = 0, spell = 20262 }, { tab = 1, tier = 0, col = 2, max = 5, rank = 0, spell = 20257 },
    { tab = 1, tier = 1, col = 0, max = 5, rank = 0, spell = 20205 }, { tab = 1, tier = 1, col = 1, max = 3, rank = 0, spell = 20237, to = { 8 } },
    { tab = 1, tier = 1, col = 2, max = 2, rank = 0, spell = 20234 }, { tab = 1, tier = 1, col = 3, max = 2, rank = 0, spell = 20261 },
    { tab = 1, tier = 2, col = 0, max = 3, rank = 0, spell = 20210 }, { tab = 1, tier = 2, col = 1, max = 1, rank = 0, spell = 26573 },
    { tab = 1, tier = 4, col = 1, max = 1, rank = 0, spell = 20216, to = { 10, 11 } }, { tab = 1, tier = 4, col = 2, max = 5, rank = 0, spell = 5923 },
    { tab = 1, tier = 6, col = 1, max = 1, rank = 0, spell = 20473 },
    { tab = 2, tier = 0, col = 1, max = 5, rank = 0, spell = 20138 }, { tab = 2, tier = 0, col = 2, max = 5, rank = 0, spell = 20127, to = { 15 } },
    { tab = 2, tier = 1, col = 0, max = 3, rank = 0, spell = 20189 }, { tab = 2, tier = 2, col = 2, max = 3, rank = 0, spell = 20148 },
    { tab = 2, tier = 6, col = 1, max = 1, rank = 0, spell = 20925 },
    { tab = 3, tier = 0, col = 1, max = 5, rank = 0, spell = 20060 }, { tab = 3, tier = 0, col = 2, max = 5, rank = 5, spell = 20101 },
    { tab = 3, tier = 1, col = 0, max = 2, rank = 2, spell = 25956 }, { tab = 3, tier = 1, col = 1, max = 3, rank = 3, spell = 20335 },
    { tab = 3, tier = 1, col = 2, max = 5, rank = 0, spell = 20042 }, { tab = 3, tier = 2, col = 2, max = 1, rank = 1, spell = 20375, to = { 24 } },
    { tab = 3, tier = 2, col = 3, max = 2, rank = 2, spell = 26022 }, { tab = 3, tier = 5, col = 2, max = 5, rank = 0, spell = 20049 },
    { tab = 3, tier = 6, col = 1, max = 1, rank = 0, spell = 20066 },
}
if C_Traits and not TALENT_TREES_MISSING then
    local function Tab(n) return TALENT_TABS[n.tab] end
    -- Every class's tree is in the game's data: this client's own (TALENT_TREE_ID, TALENT_TABS), and the tests' other
    -- classes by tree ID, the same on every client (8 Dec 2026: the tabs named in the viewer's language)
    local KNOWN_TREES = {
        [790] = { { id = 11650, name = "Holy", de = "Heilig" }, { id = 11657, name = "Protection", de = "Schutz" },
                  { id = 11670, name = "Retribution", de = "Vergeltung" } },
        [791] = { { id = 11750, name = "Arms", de = "Waffen" }, { id = 11757, name = "Fury", de = "Furor" },
                  { id = 11770, name = "Protection", de = "Schutz" } },
    }
    C_Traits.GetGroupDisplayInfoByTreeID = function(treeID)
        local out = {}
        local tabs = treeID == (TALENT_TREE_ID or 790) and TALENT_TABS or KNOWN_TREES[treeID] or {}
        for i, t in ipairs(tabs) do             -- a tab's de: its name on a German client (LOCALE "deDE")
            out[i] = { groupID = t.id, displayName = LOCALE == "deDE" and t.de or t.name, icon = t.icon, orderIndex = i - 1 }
        end
        return out
    end
    C_Traits.GetTreeNodes = function(_)
        local out = { 49999 }
        for i = 1, #TALENT_NODES do out[#out + 1] = 50000 + i end
        return out
    end
    C_Traits.GetNodeInfo = function(_, id)
        if id == 49999 then return { ID = id, posX = 0, posY = 0, maxRanks = 1, activeRank = 1, groupIDs = { 11649 }, entryIDs = {} } end
        local n = TALENT_NODES[id - 50000]
        if not n then return { ID = id } end
        local edges = {}
        for _, to in ipairs(n.to or {}) do edges[#edges + 1] = { targetNode = 50000 + to, type = 2, visualStyle = 4 } end
        return { ID = id, posX = 1000 + (n.tab - 1) * 4000 + n.col * 600, posY = 1500 + n.tier * 600, maxRanks = n.max,
                 activeRank = n.rank, currentRank = n.rank, entryIDs = { id + 100000 }, groupIDs = { 11649, Tab(n).id },
                 visibleEdges = edges, isVisible = true }
    end
    C_Traits.GetEntryInfo = function(_, entry) return { definitionID = entry + 100000, maxRanks = 1 } end
    C_Traits.GetDefinitionInfo = function(def)
        local n = TALENT_NODES[def - 200000 - 50000]
        return { spellID = n and n.spell }
    end
end
-- Spells: an icon for every spell ID (a made-up file ID, or SPELL_DB's), unless Python sets SPELL_ICONS ({ [spellID] =
-- false }: not loaded yet). Names and ranks from SPELL_DB, in the client's language (LOCALE "deDE": de, "Rang"), the
-- spells the tests' trainers teach (Classic's IDs; German names from German Classic databases); a spell not in it has
-- no name. Python may set SPELL_UNLOADED ({ [spellID] = true }: the game hasn't loaded its name yet).
SPELL_DB = SPELL_DB or {
    [7322] = { "Frostbolt", "Frostblitz", 4, 135846 }, [8406] = { "Frostbolt", "Frostblitz", 5 },
    [122] = { "Frost Nova", "Frostnova", 1, 135848 }, [13031] = { "Ice Barrier", "Eisbarriere", 2 },
    [8400] = { "Fireball", "Feuerball", 5, 135812 }, [10] = { "Blizzard", "Blizzard", 1 },
    [6760] = { "Eviscerate", "Ausweiden", 2, 132292 }, [5277] = { "Evasion", "Entrinnen", nil, 136205 },
}
SPELL_ICONS = SPELL_ICONS or {}
SPELL_UNLOADED = SPELL_UNLOADED or {}
local function SpellEntry(id) if not SPELL_UNLOADED[id] then return SPELL_DB[id] end end
C_Spell = {
    GetSpellTexture = function(id)
        if SPELL_ICONS[id] == false then return nil end
        return SPELL_ICONS[id] or (SPELL_DB[id] and SPELL_DB[id][4]) or (900000 + id)
    end,
    GetSpellName = function(id) local s = SpellEntry(id); return s and (LOCALE == "deDE" and s[2] or s[1]) end,
    GetSpellSubtext = function(id)
        local s = SpellEntry(id); if not s then return nil end
        return s[3] and ((LOCALE == "deDE" and "Rang " or "Rank ") .. s[3]) or ""
    end,
    RequestLoadSpellData = function(id) SPELL_LOADS = (SPELL_LOADS or 0) + 1 end,
}
-- Bags as WoW Forever has them: backpack 0, bags 1-4, reagent bag 5. Python sets BAGS: { [bag] = { total, free,
-- family, class, sub } } (a missing slot has no bag), or BAGS_MISSING (no container API at all).
BAGS = BAGS or { [0] = { total = 16, free = 10 }, [1] = { total = 14, free = 4 } }
NUM_BAG_SLOTS, NUM_REAGENTBAG_SLOTS = 4, 1
if not BAGS_MISSING then
    C_Container = {
        GetContainerNumSlots = function(bag) local b = BAGS[bag]; return b and b.total or 0 end,
        GetContainerNumFreeSlots = function(bag) local b = BAGS[bag]; if not b then return 0, nil end
            return b.free, b.family or 0 end,
        ContainerIDToInventoryID = function(bag) return 30 + bag end,
        GetItemCooldown = function(id) return GetItemCooldown(id) end,
        GetContainerItemInfo = function(bag, slot)
            local c = CONTENTS[bag] and CONTENTS[bag][slot]
            if c then      -- c[3]: a random suffix ID, in the link where the game puts it
                local link = c[3] and ("|cff1eff00|Hitem:%d:0:0:0:0:0:%d:0:20:0|h[Item]|h|r"):format(c[1], c[3])
                    or ("|Hitem:" .. c[1] .. "|h")
                return { itemID = c[1], stackCount = c[2], hyperlink = link }
            end
        end,
    }
end
-- Spells, reagents and ammo. Python sets SPELLS ({ [spellID] = true }), ITEMS ({ [itemID] = count in the bags}), AMMO
-- ({ id, count } in the ammo slot, or false: the slot is empty), SPELLBOOK_MISSING (no C_SpellBook) and
-- AMMO_SLOT_MISSING (no INVSLOT_AMMO). By default nothing is known and a Hunter has 1000 arrows.
SPELLS, ITEMS = SPELLS or {}, ITEMS or {}
if AMMO == nil then AMMO = { id = 2512, count = 1000 } end
if not SPELLBOOK_MISSING then C_SpellBook = { IsSpellKnown = function(id) return SPELLS[id] == true end } end
-- The quest log (Quests.lua). Python sets QUESTS ({ { id, level, ready } } in the log's order; a header { header =
-- "Westfall" } and a hidden quest { id, level, hidden = true } take no place), QUEST_MAX (the most the log holds, 35),
-- QUEST_TITLES ({ [id] = title }, the titles this client's game knows, in its language; a quest missing there is loaded
-- by RequestLoadQuestByID: its title from QUEST_LOADABLE comes with QUEST_DATA_LOAD_RESULT a second later) and
-- QUESTLOG_MISSING (no C_QuestLog). GetServerTime is the realm's clock, the same on every client.
QUESTS, QUEST_TITLES, QUEST_LOADABLE, QUEST_LOADS = QUESTS or {}, QUEST_TITLES or {}, QUEST_LOADABLE or {}, {}
QUESTS_DONE = QUESTS_DONE or {}
QUEST_MAX = QUEST_MAX or 35
GetServerTime = function() return EPOCH + math.floor(NOW) end
-- Experience, the Hearthstone and mail (Experience.lua, Hearthstone.lua, Mail.lua). Python sets XP ({ xp, max, rested },
-- each a number or "secret"; "max": the maximum level) or XP_MISSING (no UnitXP); BIND (where the Hearthstone is set,
-- "" before binding) or BIND_MISSING; HEARTH_CD ({ start, duration } on the game's clock, GetTime) or "secret";
-- NO_HEARTHSTONE (not in the bags); NEW_MAIL (unread mail), MAIL_MISSING (no HasNewMail) and INBOX ({ shown, total }:
-- what GetInboxNumItems says while the mailbox is open)
if XP == nil then XP = { 9000, 25000, 0 } end
if BIND == nil then BIND = "Goldshire" end
local function XPValue(v) if v == "secret" then return SECRET end return v end
if not XP_MISSING then
    UnitXP = function(u) if u == "player" and type(XP) == "table" then return XPValue(XP[1]) end return 0 end
    UnitXPMax = function(u) if u == "player" and type(XP) == "table" then return XPValue(XP[2]) end return 0 end
    GetXPExhaustion = function()
        if type(XP) ~= "table" then return nil end
        local r = XPValue(XP[3])
        if r == 0 then return nil end      -- the game says nil without rest
        return r
    end
    IsPlayerAtEffectiveMaxLevel = function() return XP == "max" end
end
GetMaxPlayerLevel = function() return 60 end
if not BIND_MISSING then GetBindLocation = function() return BIND end end
GetItemCooldown = function(id)
    if id ~= 6948 then return 0, 0, 1 end
    if HEARTH_CD == "secret" then return SECRET, SECRET, 1 end
    if type(HEARTH_CD) == "table" then return HEARTH_CD[1], HEARTH_CD[2], 1 end
    return 0, 0, 1
end
if not MAIL_MISSING then HasNewMail = function() return NEW_MAIL == true end end
GetInboxNumItems = function() if type(INBOX) == "table" then return INBOX[1], INBOX[2] end return 0, 0 end
if not QUESTLOG_MISSING then
    C_QuestLog = {
        GetNumQuestLogEntries = function()
            local n = 0
            for _, q in ipairs(QUESTS) do if not q.header and not q.hidden then n = n + 1 end end
            return #QUESTS, n
        end,
        GetInfo = function(i)
            local q = QUESTS[i]
            if not q then return nil end
            if q.header then return { title = q.header, isHeader = true, questID = 0, level = 0 } end
            return { title = QUEST_TITLES[q.id] or "", questID = q.id, level = q.level, isHeader = false,
                     isHidden = q.hidden or false, isTask = false, isBounty = false }
        end,
        ReadyForTurnIn = function(id)
            for _, q in ipairs(QUESTS) do if q.id == id then return q.ready == true end end
            return false
        end,
        GetMaxNumQuestsCanAccept = function() return QUEST_MAX end,
        GetTitleForQuestID = function(id) return QUEST_TITLES[id] end,
        -- the game's completed flag: QUESTS_DONE[id] (Python sets it: the quests this character finished at any time)
        IsQuestFlaggedCompleted = function(id) return QUESTS_DONE[id] == true end,
        -- The quest panel (11 Dec 2026): QUEST_OBJS[id] = { { name, have, need } } (need 0: an objective the game
        -- doesn't count; the text as the game writes it, "Name: 3/10"), QUEST_PAGES[id] = { summary, text, choices,
        -- rewards, xp, money }, QUEST_WATCHED[id] (tracked), QUEST_NO_SHARE[id]; QUEST_SELECTED, the quest log's
        -- selection (QUEST_SELECTS counts how often it moved), QUEST_ACTIONS the buttons' calls, "abandon 176"
        GetLogIndexForQuestID = function(id)
            local n = 0
            for _, q in ipairs(QUESTS) do
                if not q.header then n = n + 1 end
                if q.id == id and not q.hidden then return n end
            end
            return nil
        end,
        GetSelectedQuest = function() return QUEST_SELECTED or 0 end,
        SetSelectedQuest = function(id) QUEST_SELECTED = id; QUEST_SELECTS = (QUEST_SELECTS or 0) + 1 end,
        GetQuestObjectives = function(id)
            local out = {}
            for i, o in ipairs(QUEST_OBJS[id] or {}) do
                local have, need = o[2], o[3]
                if have == "secret" then have = SECRET end
                out[i] = { text = need > 0 and (o[1] .. ": " .. tostring(o[2]) .. "/" .. need) or o[1], type = "monster",
                           finished = need > 0 and o[2] == need or (need == 0 and o[2] == 1),
                           numFulfilled = need > 0 and have or 0, numRequired = need }
            end
            return out
        end,
        GetQuestWatchType = function(id) return QUEST_WATCHED[id] and 0 or nil end,
        AddQuestWatch = function(id) QUEST_WATCHED[id] = true; QUEST_ACTIONS[#QUEST_ACTIONS + 1] = "track " .. id end,
        RemoveQuestWatch = function(id) QUEST_WATCHED[id] = nil; QUEST_ACTIONS[#QUEST_ACTIONS + 1] = "untrack " .. id end,
        SetAbandonQuest = function() QUEST_ACTIONS[#QUEST_ACTIONS + 1] = "abandon " .. tostring(QUEST_SELECTED) end,
        IsPushableQuest = function(id) return not QUEST_NO_SHARE[id] end,
        RequestLoadQuestByID = function(id)
            QUEST_LOADS[#QUEST_LOADS + 1] = id
            if QUEST_LOADABLE[id] then
                C_Timer.After(1, function()
                    QUEST_TITLES[id] = QUEST_LOADABLE[id]
                    if FIRE then FIRE("QUEST_DATA_LOAD_RESULT", id, true) end
                end)
            end
        end,
    }
end
QUEST_OBJS, QUEST_PAGES, QUEST_WATCHED = QUEST_OBJS or {}, QUEST_PAGES or {}, QUEST_WATCHED or {}
QUEST_NO_SHARE, QUEST_ACTIONS = QUEST_NO_SHARE or {}, {}
local function SelectedPage() return QUEST_PAGES[QUEST_SELECTED or 0] or {} end
local function PageOf(id) return QUEST_PAGES[id or QUEST_SELECTED or 0] or {} end
if not QUESTLOG_MISSING then
    GetQuestLogQuestText = function()
        local p = SelectedPage()
        return p.text or "", p.summary or ""
    end
    GetNumQuestLogChoices = function(id) return #(PageOf(id).choices or {}) end
    GetQuestLogChoiceInfo = function(i)
        local c = (SelectedPage().choices or {})[i]
        if not c then return nil end
        return "item " .. c[1], 134400, c[2], 2, true, c[1]
    end
    GetNumQuestLogRewards = function(id) return #(PageOf(id).rewards or {}) end
    GetQuestLogRewardInfo = function(i, id)
        local c = (PageOf(id).rewards or {})[i]
        if not c then return nil end
        return "item " .. c[1], 134400, c[2], 2, true, c[1]
    end
    GetQuestLogRewardXP = function(id) return PageOf(id).xp or 0 end
    GetQuestLogRewardMoney = function(id) return PageOf(id).money or 0 end
    QuestLogPushQuest = function() QUEST_ACTIONS[#QUEST_ACTIONS + 1] = "share " .. tostring(QUEST_SELECTED) end
    StaticPopup_Show = function(which, text) QUEST_ACTIONS[#QUEST_ACTIONS + 1] = "popup " .. which .. " " .. tostring(text) end
end
-- The spellbook by name, as the game's spellbook window shows it: Python sets BOOK, { { name, rank, future } } (rank the
-- subtext, "Rank 3" or ""; future: shown in the spellbook, not learned), in one skill line.
BOOK = BOOK or {}
if not SPELLBOOK_MISSING then
    C_SpellBook.GetNumSpellBookSkillLines = function() return 1 end
    C_SpellBook.GetSpellBookSkillLineInfo = function(i) if i == 1 then return { itemIndexOffset = 0, numSpellBookItems = #BOOK } end end
    C_SpellBook.GetSpellBookItemName = function(slot) local b = BOOK[slot]; if b then return b[1], b[2] or "" end end
    C_SpellBook.GetSpellBookItemType = function(slot) local b = BOOK[slot]; if b then return b[3] and 3 or 1 end end
end
-- A trainer window, as the classic trainer API shows it: Python sets TRAINER, { tradeskill, services = { { name, rank,
-- kind (header, available, unavailable, used), level, cost, icon (a file ID), reqs = { { ability, has } }, collapsed (a header) } } }.
-- The filters (available, unavailable, used) hide services of their kind when off, a collapsed header the services
-- under it, as the game's list does. TRAINER_FILTER starts as the player left it.
TRAINER_FILTER = TRAINER_FILTER or { available = true, unavailable = true, used = true }
local function TrainerList()
    local out, hidden = {}, false
    for _, s in ipairs(TRAINER and TRAINER.services or {}) do
        if s.kind == "header" then out[#out + 1] = s; hidden = s.collapsed
        elseif not hidden and TRAINER_FILTER[s.kind] then out[#out + 1] = s end
    end
    return out
end
GetNumTrainerServices = function() return #TrainerList() end
-- Forever's order (Holger's level 22 Paladin, 4 Dec 2026): name, type, icon, as on the modern client; no rank. A
-- header's 4th value, whether it is open, is an assumption (Forever's Paladin trainer showed no header).
GetTrainerServiceInfo = function(i)
    local s = TrainerList()[i]
    if s then return s.name, s.kind, s.icon, s.kind == "header" and not s.collapsed or nil end
end
GetTrainerServiceLevelReq = function(i) local s = TrainerList()[i]; return s and s.level or 0 end
GetTrainerServiceCost = function(i) local s = TrainerList()[i]; return s and s.cost or 0, 0 end
GetTrainerServiceIcon = function(i) local s = TrainerList()[i]; return s and s.icon end
-- As Forever's trainer does (Holger's level 8 Druid, 7 Dec 2026): in the frame a filter or header changed, the list
-- already has the new spells, but their requirements are not there yet (none); TRAINER_LIST_AT is when it changed
GetTrainerServiceNumAbilityReq = function(i)
    if TRAINER_LIST_AT and GetTime() == TRAINER_LIST_AT then return 0 end
    local s = TrainerList()[i]; return s and s.reqs and #s.reqs or 0
end
GetTrainerServiceAbilityReq = function(i, r) local s = TrainerList()[i]; local q = s and s.reqs and s.reqs[r]
    if q then return q[1], q[2] end end
IsTradeskillTrainer = function() return TRAINER and TRAINER.tradeskill or false end
GetTrainerServiceTypeFilter = function(t) return TRAINER_FILTER[t] end
-- Strict as the game is: no value, or (TRAINER_FILTER_BOOLEAN_ONLY, as the newer client) a number, is an error
SetTrainerServiceTypeFilter = function(t, on)
    if on == nil or (TRAINER_FILTER_BOOLEAN_ONLY and type(on) ~= "boolean") then
        error("Missing on/off parameter in SetTrainerServiceTypeFilter", 2)
    end
    TRAINER_FILTER[t] = on == 1 or on == true
    TRAINER_LIST_AT = GetTime()
end
ExpandTrainerSkillLine = function(i)
    TRAINER_LIST_AT = GetTime()
    for _, s in ipairs(TRAINER and TRAINER.services or {}) do if s.kind == "header" then s.collapsed = false end end
end
CollapseTrainerSkillLine = function(i) local s = TrainerList()[i]; if s and s.kind == "header" then s.collapsed = true end end
if not AMMO_SLOT_MISSING then INVSLOT_AMMO = 0 end
GetInventoryItemID = function(_, inv)
    if inv == 0 then return AMMO and AMMO.id or nil end
    if inv >= 1 and inv <= 19 then
        if EQUIPMENT_MISSING then return nil end
        if EQUIPPED[inv] ~= nil or DURABILITY[inv] ~= nil then return GEAR_IDS and GEAR_IDS[inv] or (50000 + inv) end
        return nil
    end
    local b = BAGS[inv - 30]
    if b and BAG_IDS and BAG_IDS[inv - 30] then return BAG_IDS[inv - 30] end
    return b and b.class and (inv * 1000) or nil
end
GetInventoryItemCount = function(_, inv) if inv == 0 then return AMMO and AMMO.count or 0 end return 0 end
local SUBCLASS = { ["1.0"] = "Bag", ["1.1"] = "Soul Bag", ["1.2"] = "Herb Bag", ["1.11"] = "Reagent Bag",
                   ["11.2"] = "Quiver", ["11.3"] = "Ammo Pouch" }
-- Items as the game knows them: { classID, subClassID, required level, the tooltip's "Use:" line }. ITEM_DB[id].late:
-- the game hasn't loaded it yet (no item info, the tooltip says "Retrieving item information") until Python sets
-- ITEM_DB[id].late = nil. ITEM_DB[id].noUse: item info is there, but the tooltip has no "Use:" line yet. Levels and text as in the game's own items; 90001 is made up (health and mana at once).
ITEM_DB = ITEM_DB or {
    [4540] = { 0, 5, 1, "Use: Restores 61 health over 18 sec. Must remain seated while eating." },  -- Tough Hunk of Bread
    [4542] = { 0, 5, 15, "Use: Restores 552 health over 24 sec. Must remain seated while eating." }, -- Moist Cornbread
    [3220] = { 0, 5, 15, "Use: Restores 552 health over 24 sec. Must remain seated while eating. If you spend at least "
               .. "10 seconds eating you will become well fed and gain 6 Stamina and Spirit for 15 min." },  -- Blood Sausage
    [159] = { 0, 5, 1, "Use: Restores 151 mana over 18 sec. Must remain seated while drinking." },  -- Refreshing Spring Water
    [1205] = { 0, 5, 15, "Use: Restores 835 mana over 24 sec. Must remain seated while drinking." }, -- Melon Juice
    [2288] = { 0, 5, 5, "Use: Restores 437 mana over 24 sec. Must remain seated while drinking." },  -- Conjured Fresh Water
    [8079] = { 0, 5, 55, "Use: Restores 4200 mana over 30 sec. Must remain seated while drinking." }, -- Conjured Crystal Water
    [90001] = { 0, 5, 15, "Use: Restores 552 health and 835 mana over 24 sec. Must remain seated while eating." },
    [3770] = { 0, 5, 15, "Use: Restores 664 health over 24 sec.  Must remain seated while eating." },  -- Mutton Chop (Forever)
    [5525] = { 0, 5, 1, "Use: Restores 72 health over 18 sec.  Must remain seated while eating. If you spend at least 10 "
               .. "sec eating, you will become well fed and gain 1 Stamina for 15 min. Additionally, experience gained "
               .. "from kills is increased by 5%. (1 Sec Cooldown)" },                              -- Boiled Clams (Forever)
    [90002] = { 0, 5, 15, "Use: Feeds you." },                       -- made up: a Food & Drink item that restores nothing
    [118] = { 0, 1, 1, "Use: Restores 70 to 90 health." },                                           -- Minor Healing Potion
    [858] = { 0, 1, 3, "Use: Restores 140 to 180 health." },                                         -- Lesser Healing Potion
    [929] = { 0, 1, 12, "Use: Restores 280 to 360 health." },                                         -- Healing Potion
    [1710] = { 0, 1, 21, "Use: Restores 455 to 585 health." },                                        -- Greater Healing Potion
    [2455] = { 0, 1, 5, "Use: Restores 140 to 180 mana." },                                           -- Minor Mana Potion
    [3385] = { 0, 1, 14, "Use: Restores 280 to 360 mana." },                                          -- Lesser Mana Potion
    [2456] = { 0, 1, 5, "Use: Restores 90 to 150 mana and 112 to 188 health. (2 Min Cooldown)" },  -- Minor Rejuvenation Potion
    -- made up: a food whose name and flavour text say "mana" and "healthy"; it restores health only
    [90004] = { 0, 5, 5, "Use: Restores 21 health over 18 sec. Must remain seated while eating.", name = "Mana Muffin",
                flavor = "A healthy snack, they say. Smells of mana." },
    [2459] = { 0, 1, 5, "Use: Increases run speed by 50% for 15 sec." },                              -- Swiftness Potion
    [3382] = { 0, 1, 2, "Use: Regenerate 2 health every 5 sec for 1 hour." },                          -- Weak Troll's Blood Potion
    [5512] = { 0, 1, 1, "Use: Instantly restores 100 health." },                -- Minor Healthstone, filed as a potion
    [2454] = { 0, 2, 2, "Use: Increases Strength by 4 for 1 hour." },                                 -- Elixir of Lion's Strength
    [1251] = { 0, 7, 1, "Use: Heals 66 damage over 6 sec." },                                         -- Linen Bandage
    -- German items (LOCALE "deDE"): only text quoted from German item databases built from the Forever 1.60.1 client
    [90003] = { 0, 5, 40, de = "Benutzen: Stellt im Verlauf von 30 Sek. 232 Punkt(e) Gesundheit wieder her. Ihr müsst beim "
                .. "Essen sitzen bleiben. Wenn Ihr mindestens 10 Sekunden lang mit Essen verbringt, werdet Ihr satt und "
                .. "erhaltet 15 Min. lang 12 Punkt(e) Ausdauer und Willenskraft." },  -- Muschelette Surprise (ID made up)
    [8078] = { 0, 5, 45, de = "Benutzen: Stellt im Verlauf von 30 Sek. 489 Punkt(e) Mana wieder her. Ihr müsst beim "
               .. "Trinken sitzen bleiben." },                                       -- Herbeigezaubertes Sprudelwasser
    [6149] = { 0, 1, 31, de = "Benutzen: Stellt 700 bis 900 Punkt(e) Mana wieder her. (2 Min. Abklingzeit)" },  -- Großer Manatrank
    [2589] = { 7, 5, 0, nil },                                                                        -- Linen Cloth
    [769] = { 7, 8, 0, nil, diet = "Meat", ilvl = 7 },                                                -- Chunk of Boar Meat
    [8365] = { 7, 8, 0, nil, diet = "Fish", ilvl = 45 },                                              -- Raw Mithril Head Trout
}
-- What a pet eats: the diet of each food above (pet food types, as the game names them)
for id, d in pairs({ [4540] = "Bread", [4542] = "Bread", [3220] = "Meat", [90001] = "Bread" }) do ITEM_DB[id].diet = d end
-- The German text of English items above
ITEM_DB[4540].de = "Benutzen: Stellt im Verlauf von 18 Sek. 76 Punkt(e) Gesundheit wieder her. Ihr müsst beim Essen "
    .. "sitzen bleiben."                                                     -- Zähes Brot (the spell "Essen", 433)
ITEM_DB[2288].de = "Benutzen: Stellt im Verlauf von 21 Sek. insgesamt 436,8 Mana wieder her. Ihr müsst beim Trinken "
    .. "sitzen bleiben."                                                     -- Herbeigezaubertes frisches Wasser
ITEM_DB[5512].de = "Benutzen: Stellt sofort 100 Punkt(e) Gesundheit wieder her."  -- made up: a Healthstone filed as a potion
ITEM_DB[3385].de = "Benutzen: Stellt 280 bis 360 Punkt(e) Mana wieder her. (2 Min. Abklingzeit)"  -- Geringer Manatrank
ITEM_DB[118].de = "Benutzen: Stellt 88 bis 112 Punkt(e) Gesundheit wieder her. (2 Min. Abklingzeit)"  -- Schwacher Heiltrank
-- Forever 1.60.1's own German text (foreverchanges.pro, 5 Dec 2026)
ITEM_DB[2456].de = "Benutzen: Stellt 90 bis 150 Punkt(e) Mana und 112 bis 188 Punkt(e) Gesundheit wieder her. (2 Min. "
    .. "Abklingzeit)"                                                        -- Schwacher Verjüngungstrank
ITEM_DB[2455].de = "Benutzen: Stellt 140 bis 180 Punkt(e) Mana wieder her. (2 Min. Abklingzeit)"  -- Schwacher Manatrank
ITEM_DB[90004].de = "Benutzen: Stellt im Verlauf von 18 Sek. 21 Punkt(e) Gesundheit wieder her. Ihr müsst beim Essen "
    .. "sitzen bleiben."
ITEM_DB[90004].deName, ITEM_DB[90004].deFlavor = "Manamuffin", "Gesund, sagt man. Riecht nach Mana."
for id, l in pairs({ [4540] = 5, [4542] = 25, [3220] = 25 }) do ITEM_DB[id].ilvl = l end
-- A hunter's pet: Python sets PET = { level, diet = { "Meat", "Fish" } }, or nil (no pet out); PET_API_MISSING: no C_PetInfo
if not PET_API_MISSING then
    C_PetInfo = {
        GetPetFoodTypes = function() return PET and PET.diet or {} end,
        CanPetEatItem = function(id)
            local it = ITEM_DB[id]
            if not (PET and it and it.diet) then return false end
            for _, d in ipairs(PET.diet) do if d == it.diet then return true end end
            return false
        end,
    }
end
-- What is in the bags: Python sets CONTENTS = { [bag] = { [slot] = { itemID, count, suffix ID or nil } } }
CONTENTS = CONTENTS or {}
RETRIEVING_ITEM_INFO = "Retrieving item information"
LOAD_REQUESTS = {}
C_TooltipInfo = {
    -- A trainer service's tooltip data: the spell it teaches (the service's id, set by Python), as the modern client
    -- gives it; nothing for a service without one (TRAINER_NO_IDS: a client without this API)
    GetTrainerService = not TRAINER_NO_IDS and function(i)
        local s = TrainerList()[i]
        if s and s.id then return { type = 1, id = s.id, lines = { { leftText = s.name } } } end
    end or nil,
    GetHyperlink = not ITEM_LINK_NO_API and function(link)
        local lines = ITEM_LINK_LINES(link)
        for _, ln in ipairs(lines) do
            local c = ln.leftColor
            if c then ln.leftColor = { r = c[1], g = c[2], b = c[3] } end
        end
        return { lines = lines }
    end or nil,
    GetItemByID = function(id)
        local it = ITEM_DB[id]
        if not it then return nil end
        if it.late then return { lines = { { leftText = RETRIEVING_ITEM_INFO } } } end
        if LOCALE == "deDE" then
            local use = not it.noUse and it.de
            local lines = { { leftText = it.deName or ("Gegenstand " .. id) }, { leftText = "Benötigt Stufe " .. it[3] } }
            if use then lines[#lines + 1] = { leftText = use } end
            if it.deFlavor then lines[#lines + 1] = { leftText = '"' .. it.deFlavor .. '"' } end
            return { lines = lines }
        end
        local use = not it.noUse and it[4]
        -- the name first, the flavour text in quotes last, as the game's tooltip has them
        local lines = { { leftText = it.name or ("Item " .. id) }, { leftText = "Requires Level " .. it[3] } }
        if use then lines[#lines + 1] = { leftText = use } end
        if it.flavor then lines[#lines + 1] = { leftText = '"' .. it.flavor .. '"' } end
        return { lines = lines }
    end,
}
GetLocale = function() return LOCALE or "enUS" end
-- The client's version, build, date and interface number (Forever 1.60.1), and the screen in pixels
GetBuildInfo = function() return "1.60.1", "71139", "Nov 28 2026", 16001 end
GetPhysicalScreenSize = function() return 1600, 900 end
-- Maximum health: HEALTH_MAX (a test sets it), else about what a character has at its level; secret with HEALTH_SECRET
UnitHealthMax = function(u)
    if HEALTH_SECRET then return SECRET end
    if HEALTH_MAX then return HEALTH_MAX end
    local level = UnitLevel(u)
    return type(level) == "number" and not issecretvalue(level) and (40 + 45 * level) or 100
end
UnitPowerMax = function(u, power)
    if MANA_SECRET then return SECRET end
    local c = select(2, UnitClass(u))
    if power == 0 and (c == "WARRIOR" or c == "ROGUE") then return 0 end
    return 1000
end
-- Gear in the bags: GEAR_DB[itemID] = { equip location, required level } (Python or a test sets it)
GEAR_DB = GEAR_DB or {}
local WEAPON_LOC = { INVTYPE_WEAPON = true, INVTYPE_2HWEAPON = true, INVTYPE_WEAPONMAINHAND = true,
                     INVTYPE_WEAPONOFFHAND = true, INVTYPE_SLOT17 = true }
C_Item = {
    GetItemInfo = function(id)
        if type(id) == "string" then id = tonumber(id:match("item:(%d+)")) end
        local gear = GEAR_DB[id]
        if gear then return "Bag gear " .. id, "|Hitem:" .. id .. "|h", 2, 20, gear[2] end
        local it = ITEM_DB[id]
        if not it or it.late then return nil end
        return "Item " .. id, "|Hitem:" .. id .. "|h", 1, it.ilvl or 10, it[3]
    end,
    RequestLoadItemDataByID = function(id) LOAD_REQUESTS[#LOAD_REQUESTS + 1] = id end,
    GetItemInfoInstant = function(id)
        if type(id) == "string" then id = tonumber(id:match("item:(%d+)")) end
        local gear = GEAR_DB[id]
        if gear then
            if WEAPON_LOC[gear[1]] then return id, "Weapon", "", gear[1], 0, 2, 0 end
            return id, "Armor", "", gear[1], 0, 4, 0
        end
        local it = ITEM_DB[id]
        if it then return id, "", "", "", 0, it[1], it[2] end
        local b = BAGS[math.floor(id / 1000) - 30]
        for bag, real in pairs(BAG_IDS or {}) do if real == id then b = BAGS[bag] end end
        if not b then return nil end
        return id, "Container", "", "INVTYPE_BAG", 0, b.class, b.sub
    end,
    GetItemSubClassInfo = function(c, sc) return SUBCLASS[c .. "." .. sc] end,
    GetItemCount = function(id, bank)
        if id == 6948 then return NO_HEARTHSTONE and 0 or 1 end        -- the Hearthstone, in the bags by default
        return ITEMS[id] or 0
    end,
}
-- Equipped items with durability: Python sets DURABILITY: { [slot] = { current, max } }, or DURABILITY_MISSING (no
-- durability API). A slot in DURABILITY is equipped.
-- By default a player in most of their armour (5 Dec 2026: Condition decides readiness, and every empty slot they
-- could fill counts as an item at 0%, so a player with three items was always red): head, chest and main hand
-- as before, shoulders, waist, legs, feet, wrists and hands in good repair; rings, back, off hand and ranged empty
-- (Condition about 70%)
DURABILITY = DURABILITY or { [1] = { 60, 60 }, [3] = { 50, 50 }, [5] = { 90, 100 }, [6] = { 30, 30 }, [7] = { 65, 65 },
                             [8] = { 40, 40 }, [9] = { 30, 30 }, [10] = { 30, 30 }, [16] = { 80, 105 } }
if not DURABILITY_MISSING then
    GetInventoryItemDurability = function(slot) local d = DURABILITY[slot]; if d then return d[1], d[2] end end
end
-- Equipped items' item levels: Python sets EQUIPPED: { [slot] = item level, or false while the game hasn't loaded the
-- item }, or ITEM_LEVEL_MISSING (no item level API), EQUIPMENT_MISSING (no API for equipped items at all). A slot in
-- neither EQUIPPED nor DURABILITY is empty; one only in DURABILITY has item level 20. The item in slot n has item ID
-- 50000 + n and is called "Gear n" on every client, unless Python puts its ID in NAME_LATE: this client's game hasn't
-- loaded its name yet. GEAR_IDS ({ [slot] = item ID }, the simulated party's real items, 9 Dec 2026): that slot's item
-- has this ID instead, its facts in GEAR_DB; BAG_IDS ({ [bag] = item ID }) the same for a bag.
EQUIPPED = EQUIPPED or { [1] = 24, [5] = 27, [16] = 30 }
local function Equipped(slot) return EQUIPPED[slot] ~= nil or DURABILITY[slot] ~= nil end
if not EQUIPMENT_MISSING then
    GetInventoryItemLink = function(_, slot)
        if slot >= 1 and slot <= 19 and Equipped(slot) then
            -- EQUIP_LINK_EXTRA[slot] (Python): the link's fields after the ID, ":15:0:0:0:0:-1203" an enchant and suffix
            return "|Hitem:" .. (GEAR_IDS and GEAR_IDS[slot] or (50000 + slot)) .. (EQUIP_LINK_EXTRA and EQUIP_LINK_EXTRA[slot] or "")
                .. "|h[Item " .. slot .. "]|h"
        end
    end
end
if not ITEM_LEVEL_MISSING then
    C_Item.GetDetailedItemLevelInfo = function(link)
        local id = tonumber(link:match("item:(%d+)"))
        local slot = id - 50000
        for s, real in pairs(GEAR_IDS or {}) do if real == id then slot = s end end
        if EQUIPPED[slot] == nil and DURABILITY[slot] then return 20 end
        return EQUIPPED[slot] or nil
    end
end
NAME_LATE = NAME_LATE or {}
REQ_LEVEL = REQ_LEVEL or {}
QUALITY_OF = QUALITY_OF or {}      -- an item's quality: QUALITY_OF[id] (Python), else Uncommon
local getItemInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id)
    if type(id) == "string" then id = tonumber(id:match("item:(%d+)")) end
    local slot = id - 50000
    if slot >= 1 and slot <= 19 then
        if NAME_LATE[id] then return nil end
        -- required level: REQ_LEVEL[id] (Python), else none (0); icon: a file ID per item
        return "Gear " .. slot, "|Hitem:" .. id .. "|h", QUALITY_OF[id] or 2, 20, REQ_LEVEL[id] or 0, "Armor", "Misc", 1, "", 130000 + slot
    end
    return getItemInfo(id)
end
-- Where an equipped item is worn: Python sets EQUIP_LOC: { [item ID] = "INVTYPE_2HWEAPON" }, else a one-handed
-- weapon in the main hand and "INVTYPE_" .. its slot for the rest
local getItemInfoInstant = C_Item.GetItemInfoInstant
C_Item.GetItemInfoInstant = function(id)
    if type(id) == "string" then id = tonumber(id:match("item:(%d+)")) end
    local slot = id - 50000
    if slot >= 1 and slot <= 19 then
        local loc = EQUIP_LOC and EQUIP_LOC[id] or (slot == 16 and "INVTYPE_WEAPON" or "INVTYPE_SLOT" .. slot)
        if WEAPON_LOC[loc] then return id, "Weapon", "Misc", loc, 130000 + slot, 2, 0 end
        return id, "Armor", "Misc", loc, 130000 + slot, 4, 0
    end
    return getItemInfoInstant(id)
end
-- A dungeon's drops and quest rewards, as Python names them (harness.py, dungeon_names): NAMED_ITEMS[id] = { name, quality,
-- equip location, class, subclass, the subclass's word }; NAMED_LATE[id]: its slot is known, its name not yet.
-- An item a test described itself (GEAR_DB: the simulated party's gear) stays as it said
NAMED_ITEMS, NAMED_LATE = NAMED_ITEMS or {}, NAMED_LATE or {}
local infoBefore, instantBefore = C_Item.GetItemInfo, C_Item.GetItemInfoInstant
C_Item.GetItemInfo = function(id)
    local it = NAMED_ITEMS[id]
    if not it or GEAR_DB[id] then return infoBefore(id) end
    if NAMED_LATE[id] then return nil end
    return it[1], "|Hitem:" .. id .. "|h", it[2], 20, 0, "Armor", it[6], 1, it[3], 130000
end
C_Item.GetItemInfoInstant = function(id)
    local it = NAMED_ITEMS[id]
    if not it or GEAR_DB[id] then return instantBefore(id) end
    return id, "Armor", it[6], it[3], 130000, it[4], it[5]
end
-- Weapon poison: POISON[0] the main hand, POISON[1] the off hand (Python: a member's "poison"); each weapon has a permanent
-- enchant too, as a list per slot (Forever 1.60.1), or only the older GetWeaponEnchantInfo with OLD_ENCHANT_API, or a
-- secret one with POISON_SECRET
POISON = POISON or {}
if not OLD_ENCHANT_API then
    C_Item.GetWeaponEnchantInfo = function(hand)
        if POISON_SECRET then return { { hasEnchant = SECRET, enchantType = 2 } } end
        local list = { { hasEnchant = true, enchantType = 1 } }
        if POISON[hand] then list[2] = { hasEnchant = true, enchantType = 2, timeLeft = 1500000, charges = 60 } end
        return list
    end
else
    GetWeaponEnchantInfo = function()
        return POISON[0] or false, 1500000, 60, 1, POISON[1] or false, 1500000, 60, 1
    end
end
-- the game's item tooltip lines AllSet looks for (DetailsPanel.lua's slot tooltip)
DURABILITY_TEMPLATE, ITEM_LEVEL = "Durability %d / %d", "Item Level %d"
HEADSLOT, CHESTSLOT = "Head", "Chest"     -- the game's words for two slots; the rest come from AllSet's English names
-- This player's AddOns folder. Python sets ADDONS: { { folder, title, state }, ... } with state
-- loaded | disabled | outdated | dep_missing | dep_disabled | ondemand | corrupt
local INFO = { loaded = { true }, disabled = { false, "DISABLED" }, outdated = { false, "INTERFACE_VERSION" },
               dep_missing = { false, "DEP_MISSING" }, dep_disabled = { false, "DEP_DISABLED" },
               ondemand = { true, "DEMAND_LOADED" }, corrupt = { false, "CORRUPT" } }
C_AddOns = {}
local function FindAddOn(x)
    if type(x) == "number" then return ADDONS[x] end
    for _, a in ipairs(ADDONS) do if a.folder:lower() == tostring(x):lower() then return a end end
end
C_AddOns.GetNumAddOns = function() return #ADDONS end
-- TOC fields: AllSet's Version is VERSION_STR; another add-on's Title, Version and X-Category from ADDONS (title,
-- version, category), its RequiredDeps from deps
C_AddOns.GetAddOnMetadata = function(x, field)
    local a = FindAddOn(x)
    if field == "Version" and ((a and a.folder == "AllSet") or (not a and tostring(x) == "AllSet")) then return VERSION_STR end
    -- AllSet-Tests (not on the AddOns list here, so no player's addons row changes): the same version, or TESTS_VERSION
    if field == "Version" and not a and tostring(x) == "AllSet-Tests" then return TESTS_VERSION or VERSION_STR end
    if not a then return nil end
    if field == "Title" then return a.title elseif field == "Version" then return a.version
    elseif field == "X-Category" then return a.category end
end
C_AddOns.GetAddOnDependencies = function(x)
    local a = FindAddOn(x)
    if not (a and a.deps) then return end
    local deps = {}
    for i, d in ipairs(a.deps) do deps[i] = d end
    return (table.unpack or unpack)(deps)
end
C_AddOns.GetAddOnInfo = function(x)
    local a = FindAddOn(x)
    if not a then
        if type(x) == "number" then error("index out of range") end
        return x, nil, nil, false, "MISSING", "INSECURE", false
    end
    local i = INFO[a.state]
    return a.folder, a.title, "", i[1], i[2], "INSECURE", false
end
C_AddOns.IsAddOnLoaded = function(x) local a = FindAddOn(x); return a ~= nil and a.state == "loaded" end
-- Loads an add-on that waits for it: AllSet_Bosses is the only one with files (BOSSES_DIR). LOADED_ON_DEMAND: every ask, by
-- name. Gives true, or nil and why not (its state), as the game does
LOADED_ON_DEMAND = {}
C_AddOns.LoadAddOn = function(x)
    LOADED_ON_DEMAND[#LOADED_ON_DEMAND + 1] = x
    local a = FindAddOn(x)
    if not a then return nil, "MISSING" end
    if a.state == "loaded" then return true end
    if a.state ~= "ondemand" then return nil, INFO[a.state][2] end
    a.state = "loaded"
    if a.folder == "AllSet_Bosses" then
        for line in io.lines(BOSSES_DIR .. "/AllSet_Bosses.toc") do
            local f = line:match("^%s*([^#%s].-%.lua)%s*$")
            if f then assert(loadfile(BOSSES_DIR .. "/" .. f))(a.folder, {}) end
        end
    end
    FIRE("ADDON_LOADED", a.folder)
    return true
end
C_AddOns.GetAddOnEnableState = function(x) local a = FindAddOn(x); if not a or a.state == "disabled" then return 0 end; return 2 end
-- Add-on messages. Modelled on retail (The War Within / Midnight), not yet measured on Forever:
-- each prefix may send THROTTLE_BURST messages at once and gets one more every THROTTLE_REGEN seconds;
-- in restricted content (LOCKDOWN = true) the game refuses add-on messages.
Enum = { TooltipDataType = { Unit = 2 }, SpellBookSpellBank = { Player = 0, Pet = 1 }, SpellBookItemType = { Spell = 1, FutureSpell = 3 },
        SendAddonMessageResult = { Success = 0, InvalidPrefix = 1, InvalidMessage = 2, AddonMessageThrottle = 3,
    InvalidChatType = 4, NotInGroup = 5, TargetRequired = 6, InvalidChannel = 7, ChannelThrottle = 8,
    GeneralError = 9, NotInGuild = 10, AddOnMessageLockdown = 11 } }
-- The party frames' Sort By setting (Edit Mode, Roster.lua): SORT_BY nil leaves the setting out of the layout, as a client
-- that doesn't say; 0 sorts by Role, 1 by Group (Enum.SortPlayersBy); SORT_BY_MISSING: no Edit Mode at all
Enum.EditModeSystem = { UnitFrame = 7 }
Enum.EditModeUnitFrameSystemIndices = { Party = 2 }
Enum.EditModeUnitFrameSetting = { SortPlayersBy = 9 }
Enum.SortPlayersBy = { Role = 0, Group = 1 }
EditModeManagerFrame = { GetActiveLayoutInfo = function()
    if SORT_BY_MISSING then error("no Edit Mode") end
    local settings = SORT_BY ~= nil and { { setting = 9, value = SORT_BY } } or {}
    return { systems = { { system = 7, systemIndex = 2, settings = settings } } }
end }
THROTTLE_BURST, THROTTLE_REGEN = 10, 1
LOCKDOWN = false
SENT_OK, REFUSED = 0, {}          -- counters for the tests: messages that left, refusals by reason
local allowance, allowanceAt = {}, {}
C_ChatInfo = {
    RegisterAddonMessagePrefix = function(p) REGISTERED = REGISTERED or p; REGISTERED_ALL = REGISTERED_ALL or {}; REGISTERED_ALL[p] = true end,
    SendAddonMessage = function(p, m, ch, target)
        assert(#p <= 16, "prefix too long"); assert(#m <= 255, "addon message too long: " .. #m)
        local R = Enum.SendAddonMessageResult
        if LOCKDOWN then REFUSED.lockdown = (REFUSED.lockdown or 0) + 1; return R.AddOnMessageLockdown end
        -- The game refuses a channel the player isn't in: RAID outside a raid, PARTY or RAID alone
        if (ch == "RAID" and not RAID) or ((ch == "PARTY" or ch == "RAID") and #ROSTER < 2) then
            REFUSED.channel = (REFUSED.channel or 0) + 1
            return ch == "RAID" and R.InvalidChatType or R.NotInGroup
        end
        local a = allowance[p] or THROTTLE_BURST
        a = math.min(THROTTLE_BURST, a + (NOW - (allowanceAt[p] or NOW)) / THROTTLE_REGEN)
        allowanceAt[p] = NOW
        if a < 1 then allowance[p] = a; REFUSED.throttle = (REFUSED.throttle or 0) + 1; return R.AddonMessageThrottle end
        allowance[p] = a - 1
        SENT_OK = SENT_OK + 1
        if ch == "WHISPER" and (not target or target == "" or WHISPER_FAILS) then return R.GeneralError end
        NET_SEND(p, m, ch, ROSTER[ME].name, target)
        return R.Success
    end,
}
SendChatMessage = function(m, ch) assert(#m <= 255, "chat line too long: " .. #m); CHAT_SEND(m, ch) end
-- The player's chat box (Midnight's ChatFrameUtil.OpenChat): opened with a text, which the player then sends or not.
-- CHAT_BOX keeps every text it was opened with, newest last; nothing is sent.
CHAT_BOX = {}
ChatFrameUtil = { OpenChat = function(text) CHAT_BOX[#CHAT_BOX + 1] = text end }

-- The minimap (top right), its shape (MINIMAP_SHAPE, nil like the game's own round one) and the cursor
Minimap = CreateFrame("Frame", "Minimap", UIParent)
Minimap:SetSize(140, 140)
function Minimap:GetCenter() return 1000, 700 end
function Minimap:GetEffectiveScale() return 1 end
CURSOR_X, CURSOR_Y = 0, 0
GetCursorPosition = function() return CURSOR_X, CURSOR_Y end
GetMinimapShape = function() return MINIMAP_SHAPE end

-- The game's own player frame (top left)
PlayerFrame = CreateFrame("Button", "PlayerFrame", UIParent)
PlayerFrame.unit = "player"

-- The game's character window: the paper doll (Character tab) and its left column's last slot (CHARACTER_SHEET = false:
-- a client without them)
if CHARACTER_SHEET ~= false then
    CharacterFrame = CreateFrame("Frame", "CharacterFrame", UIParent)
    PaperDollFrame = CreateFrame("Frame", "PaperDollFrame", CharacterFrame)
    -- Forever's frame for the item slots, above the character model (PAPERDOLL_ITEMS_FRAME = false: a client without it)
    if PAPERDOLL_ITEMS_FRAME ~= false then PaperDollItemsFrame = CreateFrame("Frame", "PaperDollItemsFrame", PaperDollFrame) end
    CharacterWristSlot = CreateFrame("Button", "CharacterWristSlot", PaperDollItemsFrame or PaperDollFrame)
    -- GAME_SLOT_FRAMES: every slot button of the character window with a frame behind it.
    -- "forever": as Forever's PaperDollItemSlotButtonTemplate draws it (Blizzard_UIPanels_Game/Camelot/
    -- PaperDollFrame.xml, read 4 Dec 2026): no background texture on the button itself, a 1 x 1 child frame
    -- BorderFrame centred on it, and on that the atlas UI-Character-Info-GearSlot centred at its own size (47 x 47
    -- here, a stand-in: the atlas's real size is the game's).
    -- "bare": the slot buttons with nothing behind them (what 0.75 to 0.90-alpha found on Forever, looking only on the
    -- button). true: a frame texture on the button itself, a cap below the main hand placed on that frame, the icon
    -- above them; "outside": the same, the head's frame placed on something AllSet can't follow (the window)
    if GAME_SLOT_FRAMES == "forever" or GAME_SLOT_FRAMES == "bare" then
        local names = { "CharacterHeadSlot", "CharacterNeckSlot", "CharacterShoulderSlot", "CharacterShirtSlot",
                        "CharacterChestSlot", "CharacterWaistSlot", "CharacterLegsSlot", "CharacterFeetSlot",
                        "CharacterWristSlot", "CharacterHandsSlot", "CharacterFinger0Slot", "CharacterFinger1Slot",
                        "CharacterTrinket0Slot", "CharacterTrinket1Slot", "CharacterBackSlot", "CharacterMainHandSlot",
                        "CharacterSecondaryHandSlot", "CharacterRangedSlot", "CharacterTabardSlot" }
        for _, name in ipairs(names) do
            local b = _G[name] or CreateFrame("Button", name, PaperDollItemsFrame or PaperDollFrame)
            _G[name] = b
            local icon = b:CreateTexture(nil, "BORDER"); icon:SetTexture("Interface\\FakeSlot\\Empty"); b.icon = icon
            icon:SetAllPoints()
            if GAME_SLOT_FRAMES == "forever" then
                local bf = CreateFrame("Frame", nil, b)
                bf:SetSize(1, 1); bf:SetPoint("CENTER")
                b.BorderFrame = bf
                local t = bf:CreateTexture(nil, "BACKGROUND")
                t:SetAtlas("UI-Character-Info-GearSlot"); t:SetSize(47, 47); t:SetPoint("CENTER")
            end
        end
    elseif GAME_SLOT_FRAMES then
        local names = { "CharacterHeadSlot", "CharacterNeckSlot", "CharacterShoulderSlot", "CharacterShirtSlot",
                        "CharacterChestSlot", "CharacterWaistSlot", "CharacterLegsSlot", "CharacterFeetSlot",
                        "CharacterWristSlot", "CharacterHandsSlot", "CharacterFinger0Slot", "CharacterFinger1Slot",
                        "CharacterTrinket0Slot", "CharacterTrinket1Slot", "CharacterBackSlot", "CharacterMainHandSlot",
                        "CharacterSecondaryHandSlot", "CharacterRangedSlot", "CharacterTabardSlot" }
        for slot, name in ipairs(names) do
            local b = _G[name] or CreateFrame("Button", name, PaperDollItemsFrame or PaperDollFrame)
            _G[name] = b
            local icon = b:CreateTexture(nil, "BORDER"); icon:SetTexture("Interface\\FakeSlot\\Empty"); b.icon = icon
            local frame = b:CreateTexture(nil, "BACKGROUND")
            frame:SetTexture("Interface\\FakeForever\\SlotFrame"); frame:SetSize(45, 45)
            frame:SetTexCoord(0.25, 0.5, 0, 0.5)
            if slot == 1 and GAME_SLOT_FRAMES == "outside" then frame:SetPoint("CENTER", CharacterFrame, "TOPLEFT", 20, -20)
            else frame:SetPoint("CENTER", b, "CENTER", 0, 0) end
            if slot == 16 then
                local cap = b:CreateTexture(nil, "BACKGROUND")
                cap:SetAtlas("FakeForever-WeaponCap"); cap:SetSize(45, 6); cap:SetPoint("TOP", frame, "BOTTOM", 0, 1)
            end
        end
    end
    CharacterFrame.left, CharacterFrame.right, CharacterFrame.top, CharacterFrame.bottom = 100, 700, 800, 300
    -- The window's side tabs (SIDE_TABS of them, 0 for none, as Forever's CharacterFrame.xml and Blizzard_SharedXML's
    -- LargeSideTabButtonTemplate make it, read 4 Dec 2026): CharacterFrame.ModeTabs (CharacterFrameModeTabs, 64 x 384,
    -- its top left 30 below the window's top right), and in it the tabs, plain Frames that take clicks (not Buttons),
    -- 2 px apart; each with a Background atlas, an Icon cut by a Mask, a SelectedTexture shown on the open one, a TabGlow
    -- at alpha 0, a HighlightTexture in the HIGHLIGHT layer, and SetChecked from SidePanelTabButtonMixin
    if (SIDE_TABS or 0) > 0 then
        local modeTabs = CreateFrame("Frame", "CharacterFrameModeTabs", CharacterFrame)
        modeTabs.level = 5
        modeTabs:SetSize(64, 384)
        modeTabs:SetPoint("TOPLEFT", CharacterFrame, "TOPRIGHT", 0, -30)
        modeTabs.left, modeTabs.right, modeTabs.top, modeTabs.bottom = 700, 764, 770, 386
        CharacterFrame.ModeTabs = modeTabs
        modeTabs.Tabs = {}
        for i = 1, SIDE_TABS do
            local t = CreateFrame("Frame", "CharacterFrameModeTab" .. i, modeTabs)
            t:EnableMouse(true)
            t.level = 7
            t:SetSize(55, 55)
            if i == 1 then t:SetPoint("TOPLEFT", modeTabs, "TOPLEFT", 0, 0)
            else t:SetPoint("TOPLEFT", modeTabs.Tabs[i - 1], "BOTTOMLEFT", 0, -2) end
            t.left, t.right, t.top, t.bottom = 700, 755, 770 - (i - 1) * 57, 715 - (i - 1) * 57
            t.Background = t:CreateTexture(nil, "BACKGROUND"); t.Background:SetAtlas("common-sidetab")
            t.Background:SetPoint("CENTER", t, "CENTER", 0, 0)
            t.Icon = t:CreateTexture(nil, "ARTWORK"); t.Icon:SetAtlas("FakeForeverIcon" .. i)
            t.Icon:SetSize(50, 50); t.Icon:SetPoint("CENTER", t, "CENTER", -4, 0)
            t.Mask = t:CreateMaskTexture(nil, "ARTWORK"); t.Mask:SetAtlas("common-sidetab-mask")
            t.Mask:SetSize(55, 60); t.Mask:SetPoint("CENTER", t, "CENTER", 0, 0)
            t.Icon:AddMaskTexture(t.Mask)
            t.SelectedTexture = t:CreateTexture(nil, "OVERLAY"); t.SelectedTexture:SetAtlas("common-sidetab-selected")
            t.SelectedTexture:SetPoint("CENTER", t, "CENTER", 0, 0)
            t.SelectedTexture.shown = i == 1
            t.TabGlow = t:CreateTexture(nil, "OVERLAY"); t.TabGlow:SetAtlas("common-sidetab-selected")
            t.TabGlow:SetAlpha(0); t.TabGlow:SetPoint("CENTER", t, "CENTER", 0, 0)
            t.HighlightTexture = t:CreateTexture(nil, "HIGHLIGHT"); t.HighlightTexture:SetAtlas("common-sidetab-hover")
            t.HighlightTexture:SetPoint("CENTER", t, "CENTER", 0, 0)
            t.SetChecked = function(self, v) self.SelectedTexture.shown = v and true or false end
            modeTabs.Tabs[i] = t
        end
    end
    -- The game's window functions: run from AllSet they taint the window (secret values then fail in the game's own
    -- OnShow and OnHide, Holger in game, 4 Dec 2026). AllSet must never call them; each call is kept here
    GAME_WINDOW_CALLS = {}
    for _, fn in ipairs({ "ToggleCharacter", "ShowUIPanel", "HideUIPanel", "ToggleFrame" }) do
        _G[fn] = function(...) GAME_WINDOW_CALLS[#GAME_WINDOW_CALLS + 1] = fn end
    end
end

local ns = {}
-- The add-on's files, in the order AllSet.toc loads them
local files = {}
for line in io.lines(ADDON_DIR .. "/AllSet.toc") do
    if line:match("%.lua%s*$") then files[#files + 1] = line:match("^%s*(.-)%s*$") end
end
for _, f in ipairs(files) do
    local chunk = BYTECODE and BYTECODE[f] and assert(loadstring(BYTECODE[f])) or assert(loadfile(ADDON_DIR .. "/" .. f))
    chunk("AllSet", ns)
end
PR = ns.PR         -- the tests' handle on AllSet's own table (in the game PR is private; _G.AllSet is its interface)
-- How often the expensive work runs: COUNT.Roster, COUNT.UpdateBadges, COUNT.RefreshDetailsPanel, COUNT.PaintMark
-- (one badge worked out and painted again)
COUNT = {}
for _, fn in ipairs({ "Roster", "UpdateBadges", "RefreshDetailsPanel", "PaintMark" }) do
    local orig = PR[fn]
    PR[fn] = function(...) COUNT[fn] = (COUNT[fn] or 0) + 1; return orig(...) end
end
-- and every call into the container API: COUNT["C_Container.GetContainerItemInfo"] ...
for name, orig in pairs(C_Container or {}) do
    C_Container[name] = function(...)
        local key = "C_Container." .. name
        COUNT[key] = (COUNT[key] or 0) + 1
        return orig(...)
    end
end
FIRE("ADDON_LOADED", "AllSet")
FIRE("PLAYER_LOGIN")

-- AllSet-Tests, the self test's add-on (testers only, 8 Dec 2026): loaded only for the simulated players that run the
-- self test or the visual tests (LOAD_TESTS, harness: World.tests), so the budgets measure what players load. Its own
-- namespace, after AllSet as its "## Dependencies: AllSet" makes the game load it; it reaches AllSet only through
-- _G.AllSet. TESTS: the tests' handle on its own names. TESTS_FRAMES: the frames it made while loading (the idle check).
function LOAD_TESTS()
    if TESTS then return TESTS end
    local tns, made = {}, {}
    local create = CreateFrame
    CreateFrame = function(...) local f = create(...); made[#made + 1] = f; return f end
    for line in io.lines(TESTS_DIR .. "/AllSet-Tests.toc") do
        local f = line:match("^%s*([^#%s].-%.lua)%s*$")
        if f then assert(loadfile(TESTS_DIR .. "/" .. f))("AllSet-Tests", tns) end
    end
    CreateFrame = create
    TESTS, TESTS_FRAMES = tns.Tests, made
    FIRE("ADDON_LOADED", "AllSet-Tests")
    return TESTS
end

-- The game's raid-style party/raid frames: one per member, set up after login
UNITFRAMES = {}
function SETUP_FRAMES()
    for _, uf in ipairs(UNITFRAMES) do uf.unit = nil; uf.shown = false end
    local units = {}
    if #ROSTER < 2 then return end              -- alone: the game shows no group frames
    if RAID then for i = 1, #ROSTER do units[#units + 1] = "raid" .. i end
    else units[1] = "player"; for i = 1, #ROSTER - 1 do units[#units + 1] = "party" .. i end end
    for i, unit in ipairs(units) do
        local name = RAID and ("CompactRaidFrame" .. i) or ("CompactPartyFrameMember" .. i)
        local uf = _G[name] or CreateFrame("Button", name, UIParent)
        if RECORD and not rawget(uf, "healthBar") then VISUAL_UNITFRAME(uf) end     -- the visual tests: its parts
        if not rawget(uf, "roleIcon") then          -- the game's role icon, top left: 12 x 12, 3 px in
            uf.roleIcon = uf:CreateTexture(nil, "ARTWORK")
            uf.roleIcon:SetSize(12, 12)
            uf.roleIcon:SetPoint("TOPLEFT", uf, "TOPLEFT", 3, -3)
        end
        if not UNITFRAMES[i] or UNITFRAMES[i] ~= uf then UNITFRAMES[i] = uf end
        uf.shown = true
        CompactUnitFrame_SetUnit(uf, unit)
    end
end
SETUP_FRAMES()

-- Test helpers
-- What AllSet holds about a member's state, rules on top (PR.Look): nil before the first check, or for someone not in
-- the group
function LOOK_OF(guid)
    if not (PR.hasChecked and PR.players[guid]) then return nil end
    return PR.Look(guid)
end
-- A member's badge on the group frames: its state, or nil when they have none you can see
function BADGE_OF(guid)
    local b = PR.BadgeFor(guid)
    return b and b.state or nil
end
function BADGE_ICON(guid)
    local b = PR.BadgeFor(guid)
    return b and b.mark.icon.tex or nil
end
-- The pointer on a member's group frame: on the badge (onBadge) or beside it; the game builds the frame's unit tooltip
function HOVER_FRAME(guid, onBadge)
    for _, uf in ipairs(UNITFRAMES) do
        if uf.shown and UnitGUID(uf.unit) == guid then
            local b = PR.BadgeFor(guid)
            MOUSE_OVER = onBadge and b and b.mark.icon or uf
            UNIT_TOOLTIP(uf, uf.unit)
            return true
        end
    end
    return false
end
function TICK() PR.UpdateBadges(); PR.RefreshPartyPanel() end
-- A player's column of the Details tab (PartyPanel.lua) as drawn, in the shape DEBUG_PANEL gives a panel's rows: each
-- value under the group its row has in the add-on's model ("Talents/Spells to learn"), in its full words where a narrow
-- cell shows short ones (short: what it shows), a quest section's lines joined by "; ". COLUMN: the player World.open,
-- click_minimap or OPEN_COLUMN opened last, whom the DEBUG_ functions below read when they name no other window. nil while the tab
-- is closed or has no column for the player
COLUMN = nil
function OPEN_COLUMN(guid)
    COLUMN = guid
    if not AllSetPartyPanel:IsShown() then PR.ShowPartyPanel() end
end
local COLUMN_ROWS = { { "System", "AddOns", "Framerate", "Network" },
                      { "Talents", "Unspent talent points", "Spells to learn", "Weapon skills" }, { "Bags", "Bags" },
                      { "Consumables", "Buff food", "Drinks", "Healing potions", "Mana potions" }, { "Quests" },
                      { "Equipment", "Durability", "Fit" } }
local function ColumnOf(guid)
    local f = AllSetPartyPanel
    if not f:IsShown() then return nil end
    for _, col in ipairs(f.columns) do if col.guid == (guid or COLUMN) then return col end end
end
local function Rgb(t) return { t.r, t.g, t.b } end
function DEBUG_COLUMN(guid)
    local col = ColumnOf(guid)
    if not col then return nil end
    local out = { guid = col.guid, name = col.hd.name:GetText(), content = col.content and true or false, groups = {},
                  rows = {}, short = {}, bars = {}, textColors = {}, doll = nil }
    local function Colored(path, fs)
        if fs.r and not (fs.r == 1 and fs.g == 1 and fs.b == 1) then out.textColors[path] = Rgb(fs) end
    end
    local function Row(group, parts, key, c)
        if not c.shown then return end
        local path, text = group .. "/" .. key, nil
        local bar = rawget(c, "bar")
        if bar and bar.shown then
            text = bar.text:GetText()
            out.bars[path] = { value = bar.value, max = bar.max, r = bar.r, g = bar.g, b = bar.b,
                               tail = rawget(bar, "tailPart"),
                               empty = bar.track and bar.track.shown and (rawget(bar, "drawnFill") or 0) <= 0
                                   and Rgb(bar.track) or false,
                               track = bar.track and Rgb(bar.track) or false }
        elseif c.text and c.text.shown then
            text = c.text:GetText()
            Colored(path, c.text)
        else return end                                    -- a skeleton's outline: no value
        local full = rawget(c, "full") or rawget(c, "otherText")     -- (a class reagent's or pet food's words)
        if full and full ~= text then out.short[path] = text; text = full end
        out.rows[path] = text
        parts[#parts + 1] = key .. " = " .. text
    end
    for _, g in ipairs(COLUMN_ROWS) do
        local group, parts = g[1], {}
        for i = 2, #g do Row(group, parts, g[i], col.src[g[i]]) end
        if group == "Consumables" then
            for _, c in ipairs(col.others) do Row(group, parts, c.key, c) end
            if col.otherNone.shown then Row(group, parts, "Others", col.otherNone) end
        elseif group == "Quests" then
            for _, b in ipairs(AllSetPartyPanel.bands) do
                if b.quests then
                    local st, lines = col.status[b.id], {}
                    for _, q in ipairs(col.lines[b.id]) do if q.shown then lines[#lines + 1] = q.text:GetText() end end
                    if st.shown then Row(group, parts, b.key, st)
                    elseif #lines > 0 then
                        local text = table.concat(lines, "; ")
                        out.rows[group .. "/" .. b.key] = text
                        parts[#parts + 1] = b.key .. " = " .. text
                    end
                end
            end
        elseif group == "Equipment" and col.doll.shown and col.content then
            -- the paper doll: { [slot] = { icon, border = { r, g, b } (the quality frame's or the dashes' colour) or
            -- false, text, textColor, dashed, dimmed, bar: how full it is, 0 to 1 (0: the dark shade of an empty one),
            -- or false, barColor, hammer: its ring's colour while it shows, or false, arrow } }
            out.doll = {}
            for slot, c in pairs(col.doll.slots) do
                if c.shown then
                    local q, dashed = c.quality, c.dashes[1].shown
                    local share = c.track.shown and (c.fill.shown and c.fill.h / c.track.h or 0) or false
                    if share and c.barFill == 0 then share = 0 end
                    out.doll[slot] = { icon = c.icon.tex, text = c.corner:GetText() or "",
                                       border = dashed and Rgb(c.dashes[1]) or q.shown and { q.vr, q.vg, q.vb } or false,
                                       dimmed = c.icon.alpha ~= nil and c.icon.alpha < 1, dashed = dashed,
                                       textColor = c.corner.r and Rgb(c.corner) or false,
                                       bar = share, barColor = c.fill.shown and Rgb(c.fill) or false,
                                       hammer = c.hammer:GetAlpha() > 0.5
                                           and { c.hammer.border.vr, c.hammer.border.vg, c.hammer.border.vb } or false,
                                       arrow = c.arrow.shown and true or false }
                end
            end
            out.rows["Equipment/"] = "doll"
            parts[#parts + 1] = " = doll"
        end
        out.groups[#out.groups + 1] = #parts > 0 and (group .. ": " .. table.concat(parts, "; ")) or group
    end
    -- the folded Quests' lamp: its ready part and the rest of the log, of its width; its word until the counts are here
    if col.qlamp.shown then out.log = { col.qlamp.readyShare, col.qlamp.openShare } end
    if col.numWord.shown then out.logWord = col.numWord.text:GetText() end
    return out
end
-- What takes the mouse for a value of the column: its cell ("Talents/Spells to learn"), a paper doll slot
-- ("Equipment/", -slot), the folded Quests' lamp ("Quests/Quest log"), a folded section's count ("Quests/Open") or the
-- header ("Header"); nil for none shown
local function ColumnTarget(path, index)
    local col = ColumnOf()
    if not col then return nil end
    if path == "Header" then return col.hd.hover end
    local group, key = path:match("^(.-)/(.*)$")
    local c
    if key == "" then c = col.doll.shown and col.doll.slots[-index] or nil
    elseif path == "Quests/Quest log" then c = col.qlamp
    elseif group == "Quests" then
        for _, b in ipairs(AllSetPartyPanel.bands) do if b.key == key then c = col.status[b.id] end end
    else
        c = col.src[key]
        for _, o in ipairs(col.others) do if o.key == key then c = o end end
    end
    return c and c.shown and c or nil
end
-- A panel of TreePanel.lua as drawn, by its frame's name (the details panel's window, until it goes): { name, groups = { "Player: Location = ...; ...",
-- "AddOns (closed)", ... }, colors = { ["Talents/Unspent talent points"] = "fail", ... }, rows = { ["Player/Status"] = "Online", ... } },
-- or nil when it's closed. A subcategory is "[name]" before its rows.
function DEBUG_PANEL(frameName)
    if not frameName then return DEBUG_COLUMN() end
    local f = _G[frameName]
    if not f:IsShown() or not rawget(f, "model") then return nil end
    local groups, colors, rows, bars, tcolors, doll = {}, {}, {}, {}, {}, nil
    local cur, parts, path
    local notice = false
    local function Flush()
        if cur then groups[#groups + 1] = #parts > 0 and (cur .. ": " .. table.concat(parts, "; ")) or cur end
    end
    for i = 1, f.drawnCount do
        local d = f.drawn[i]
        if d.kind == "cat" then
            Flush()
            cur, parts, path = d.obj.label:GetText(), {}, d.path
            assert(d.obj:IsShown(), "header plate drawn")
        elseif d.kind == "notice" then
            -- the notice in place of the categories (an offline player): its text, the crest's texture or atlas,
            -- whether the crest is greyed, the text's colour
            local n = d.obj
            assert(n:IsShown(), "notice drawn")
            notice = { text = n.text:GetText(), crest = rawget(n.crest, "atlasName") or rawget(n.crest, "tex"),
                       crestShown = n.crest.shown and true or false, desaturated = rawget(n.crest, "desaturated") or false,
                       color = { n.text.r, n.text.g, n.text.b } }
        else
            local l = d.obj
            assert(rawget(l.key, "nonSpaceWrap") == false and rawget(l.value, "nonSpaceWrap") == false,
                "keys and values wrap between words, never inside one")
            local bar = rawget(l, "bar")
            local text = l.value:GetText()
            local key = l.key:GetText()
            if bar and bar.shown then
                assert(not l.value.shown, "a bar's row shows no text value beside it")
                text = bar.text:GetText()
                bars[d.path .. "/" .. key] = { value = bar.value, max = bar.max, r = bar.r, g = bar.g, b = bar.b,
                                                  tail = rawget(bar, "tailPart"),
                                                  empty = bar.track and bar.track.shown and (rawget(bar, "drawnFill") or 0) <= 0
                                                      and { bar.track.r, bar.track.g, bar.track.b } or false,
                                                  track = bar.track and { bar.track.r, bar.track.g, bar.track.b } or false }
            end
            local dl = rawget(l, "doll")
            if dl and dl.shown then
                -- the paper doll: { [slot] = { icon, border = { r, g, b } (the quality frame's or the dashes' colour)
                -- or false, text, textColor, dashed, dimmed, x, y } }
                doll = {}
                for _, c in ipairs(l.dollCells) do
                    if c.shown then
                        local q = c.quality
                        local dashed = c.dashes[1].shown
                        local b = dashed and { c.dashes[1].r, c.dashes[1].g, c.dashes[1].b }
                                  or q.shown and { q.vr, q.vg, q.vb } or false
                        doll[#doll + 1] = { icon = c.icon.tex, border = b, text = c.text.text or "",
                                            dimmed = c.icon.alpha ~= nil and c.icon.alpha < 1,
                                            -- the slot's frame: each part's texture, size, point, place, part, and
                                            -- what it sits on (0 the slot, n the n-th part)
                                            frame = (function()
                                                local parts = {}
                                                for i, t in ipairs(c.parts) do
                                                    if t.shown then
                                                        local on = 0
                                                        for j, u in ipairs(c.parts) do if rawget(t, "rel") == u then on = j end end
                                                        parts[#parts + 1] = { rawget(t, "atlasName") or rawget(t, "tex"), t.w, t.h, t.point,
                                                                              t.x, t.y, t.tcL, on, i }
                                                    end
                                                end
                                                return parts
                                            end)(),
                                            textColor = c.text.r and { c.text.r, c.text.g, c.text.b } or false,
                                            dashed = dashed, slot = c.slot, x = c.x, y = c.y,
                                            -- the bar up the inner side: its height (0 when empty) and colour, or false;
                                            -- where its track is: point, the cell's point, x, width, height
                                            bar = c.track.shown and (c.fill.shown and c.fill.h or 0),
                                            barAt = c.track.shown and { c.track.point, c.track.relPoint, c.track.x,
                                                                        c.track.w, c.track.h } or false,
                                            barColor = c.fill.shown and { c.fill.r, c.fill.g, c.fill.b } or false,
                                            -- an empty bar's dark shade: colour, width, height, point, x (inside the border)
                                            dark = c.dark.shown and { { c.dark.r, c.dark.g, c.dark.b }, c.dark.w, c.dark.h,
                                                                      c.dark.point, c.dark.x, c.dark.y } or false,
                                            fillW = rawget(c.fill, "w") or false,
                                            -- the repair hammer: its ring's colour while it shows, or false
                                            hammer = c.hammer and c.hammer:GetAlpha() > 0.5
                                                and { c.hammer.border.vr, c.hammer.border.vg, c.hammer.border.vb } or false }
                    end
                end
                text = "doll"
            end
            local v = l.value
            if v.shown and v.r and not (v.r == 1 and v.g == 1 and v.b == 1) then
                tcolors[d.path .. "/" .. key] = { v.r, v.g, v.b }
            end
            parts[#parts + 1] = key .. " = " .. text
            rows[d.path .. "/" .. key] = text
            local v = l.value
            local c = (v.r == 1 and v.g == 0.6) and "fail" or (v.g == 0.88 and "pass") or nil
            if c then colors[d.path .. "/" .. key] = c end
        end
    end
    Flush()
    return { title = f.title:GetText(), name = f.model.name, groups = groups, colors = colors, rows = rows, bars = bars,
             textColors = tcolors, doll = doll, notice = notice }
end
-- Put the mouse on a value's cell or a paper doll slot (-slot) in the column (ColumnTarget), or on a row's key (index
-- 0), its bar ("bar") or a slot in the panel named; returns
-- GameTooltip's lines and colours, or nil when nothing there has a tooltip. stay: the mouse stays there (no OnLeave)
-- What the pointer stays on (DEBUG_HOVER with stay): it leaves when the pointer goes to another place (its light goes
-- out, Mouse.lua), as in the game
local POINTED
local function POINT(target)
    if POINTED and POINTED ~= target and POINTED.sc.OnLeave then POINTED.sc.OnLeave(POINTED) end
    POINTED = target
end
local function HoverOf(target, stay)
    if not (target and target.shown and target.sc.OnEnter) then return nil end
    HIDE_TIPS()
    CLEAR_TIPS()
    POINT(target)
    target.sc.OnEnter(target)
    local T = SHOWN_TIP()
    if not T.shown then return nil end                     -- nothing more to say there
    local out = { lines = T.lines, colors = T.colors, doubles = T.doubles, tip = T }
    if not stay then
        if target.sc.OnLeave then target.sc.OnLeave(target) end
        POINTED = nil
    end
    return out
end
function DEBUG_HOVER(rowPath, index, frameName, stay)
    if not frameName then
        local c = ColumnTarget(rowPath, index)
        return c and c.guid and HoverOf(c, stay) or nil
    end
    local f = _G[frameName]
    for i = 1, f.drawnCount do
        local d = f.drawn[i]
        if d.kind == "row" and d.path .. "/" .. d.obj.key:GetText() == rowPath then
            local l = d.obj
            local target = index == "bar" and rawget(l, "bar") or index == 0 and rawget(l, "keyHover")
                           or (rawget(l, "dollCells") and l.dollCells[-index])     -- -n: the doll's nth slot
            return HoverOf(target, stay)
        end
    end
end
-- A left click on a value's cell in the column, or on a row's bar ("bar") or key (0) in the panel named: "Bags/Bags"
function DEBUG_CLICK(rowPath, index, frameName)
    if not frameName then
        local c = ColumnTarget(rowPath, index)
        if not (c and c.guid and c.click) then return false end
        if POINTED ~= c then POINT(nil) end
        c.sc.OnMouseUp(c, "LeftButton")
        return true
    end
    local f = _G[frameName]
    for i = 1, f.drawnCount do
        local d = f.drawn[i]
        if d.kind == "row" and d.path .. "/" .. d.obj.key:GetText() == rowPath then
            local l = d.obj
            local target = index == "bar" and rawget(l, "bar") or rawget(l, "keyHover")
            if not (target and target.shown and target.sc.OnMouseUp) then return false end
            if POINTED ~= target then POINT(nil) end     -- the pointer goes to it from elsewhere
            target.sc.OnMouseUp(target, "LeftButton")
            return true
        end
    end
    return false
end
-- Whether a value of the column (or a row of the panel named) shows the gold outline of what a click opened
function DEBUG_ROW_SELECTED(rowPath, frameName)
    if not frameName then
        local c = ColumnTarget(rowPath)
        if not c then return nil end
        local sel = rawget(c, "sel")
        return sel ~= nil and sel.shown
    end
    local f = _G[frameName]
    for i = 1, f.drawnCount do
        local d = f.drawn[i]
        if d.kind == "row" and d.path .. "/" .. d.obj.key:GetText() == rowPath then
            local sel = rawget(d.obj, "sel")
            return sel ~= nil and sel.shown
        end
    end
    return nil
end
-- What the gold outline of a row is anchored to at its right end: "stripe" (the row's whole width, since 8 Dec 2026), "keyHover", "bar" or "key"
function DEBUG_ROW_SELECTED_END(rowPath, frameName)
    local f = _G[frameName]
    for i = 1, f.drawnCount do
        local d = f.drawn[i]
        if d.kind == "row" and d.path .. "/" .. d.obj.key:GetText() == rowPath then
            local sel = rawget(d.obj, "sel")
            if not (sel and sel.shown) then return nil end
            local rel = rawget(sel, "rel")
            for _, n in ipairs({ "stripe", "keyHover", "bar", "key" }) do
                if rel == rawget(d.obj, n) then return n end
            end
        end
    end
    return nil
end
-- The bag window as drawn: { shown, title, status, bags = { "name  2/16 free" }, slots = { "id xN" or "" per slot } }
function DEBUG_BAGS()
    local f = AllSetBagWindow
    local out = { shown = f.shown, title = f.title.text, status = rawget(f.status, "shown") and f.status.text or false,
                  bags = {}, slots = {}, cells = {} }
    for _, h in ipairs(f.heads) do
        if h.name.shown then out.bags[#out.bags + 1] = h.name.text .. "  " .. h.free.text end
    end
    for _, s in ipairs(f.slots) do
        if s.shown then
            local t = ""
            if rawget(s.icon, "shown") then
                t = tostring(rawget(s, "itemID") or "?") .. (rawget(s.count, "shown") and (" x" .. s.count.text) or "")
            end
            out.slots[#out.slots + 1] = t
            out.cells[#out.cells + 1] = s
        end
    end
    return out
end
-- The talent window as drawn: { shown, title, status, trees = { "Arms 5" }, talents = { "<x>,<y> <spell> <rank>/<max>
-- taken|dark [rank shown]" }, cells, arrows = { "<x1>,<y1>><x2>,<y2> gold|grey" } }, places from the window's top left
function DEBUG_TALENTS()
    local f = AllSetTalentWindow
    local out = { shown = f.shown, title = f.title.text, status = rawget(f.status, "shown") and f.status.text or false,
                  trees = {}, talents = {}, cells = {}, arrows = {} }
    for _, t in ipairs(f.trees) do
        if t.shown then out.trees[#out.trees + 1] = t.label.text .. " " .. t.spent.text end
    end
    for _, s in ipairs(f.talents) do
        if s.shown then
            local taken = s.icon.vr == 1
            out.talents[#out.talents + 1] = ("%d,%d %s %d/%d %s%s"):format(s.x, s.y, tostring(rawget(s, "spellID")),
                s.ranks, s.maxRanks, taken and "taken" or "dark", rawget(s.rank, "shown") and (" " .. s.rank.text) or "")
            out.cells[#out.cells + 1] = s
        end
    end
    for _, a in ipairs(f.arrows) do
        if a.shown then
            out.arrows[#out.arrows + 1] = ("%d,%d>%d,%d %s"):format(a.from[3], a.from[4], a.to[3], a.to[4],
                a.r == 1 and "gold" or "grey")
        end
    end
    return out
end
