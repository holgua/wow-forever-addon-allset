-- Layer: presentation
-- Everything of AllSet's that takes the mouse, on one list (Holger, 6 Dec 2026: hovers and clicks kept breaking and he
-- checked them by hand after every release). Every hover, click and drag handler is set through PR.Mouse, which keeps
-- what it should do (the list, PR.mouseListed); the interface offers the list, so a sweep can check each window against
-- it. PR.ScreenRect: where a frame sits on screen. A window's dark frame (PR.WindowBackdrop) and its drag that saves
-- where it was left (PR.MouseDragSaved).
local _, ns = ...
local PR = ns.PR

-- frame -> its spec; weak keys: a frame the game throws away (it never does) would not be kept for this
local listed = setmetatable({}, { __mode = "k" })
PR.mouseListed = listed

-- The pointer's light (Holger, 15 Dec 2026, project files refine/hover-light/brief.md; mockup variant A,
-- https://claude.ai/artifact/SFxbtjJ5aHDr8N8kG6AwCd): as in the game, what a click acts on lights while the pointer is
-- on it (the game's HIGHLIGHT layer: on and off at once, no fade) and what it shows drops 1 px right and down while a
-- mouse button is held (the game's PushedTextOffset); what only has a tooltip stays dark, and the pointer never changes.
-- Every listed frame with a click (spec.click or spec.up) gets it here, so a new one can't forget it. spec.light: nil
-- the list light (a soft warm bar over the frame's box, fading at both ends, added on top so a bar's colours stay true),
-- "line" (a quest line: one bar in its text's colour, lightColor(frame) gives it), "tab" (the game's tab glow), "glow"
-- (a small glow, the quest filter's funnel), "own" (a light of its own: the game's button templates, the menus' blue
-- bar, the View button, the fold names). spec.lightOn(frame): the frame whose box lights (a row's bar lights its whole
-- row); spec.press(frame): what drops (default its text, or its bar's). Lit while clickable(frame) is not false and the
-- frame isn't selected (state(frame) of a "toggle" or "select"): the open side tab, a menu line that is grey and a cell
-- with nothing to open stay dark.
local LIGHT = { 1, 0.925, 0.667, 0.16 }        -- the mockup's rgba(255, 236, 170, .16)
local FADE = 0.12                              -- the list light fades over the outer 12% of each end
local LINE_ALPHA = 0.3                         -- a quest line's light: its text's colour at 30%
local PAD = { list = { 4, 1 }, line = { 2, 0 }, tab = { 1, 1 }, glow = { 3, 3 } }
local ART = { tab = "Interface\\Buttons\\ButtonHilight-Square", glow = "Interface\\Buttons\\CheckButtonHilight" }

local function Clicks(spec) return spec.click ~= nil or spec.up ~= nil end
local function Lights(spec) return Clicks(spec) and spec.light ~= "own" end
-- true when a click on it does something now
local function Wanted(frame, spec)
    if spec.clickable and not spec.clickable(frame) then return false end
    if (spec.does == "toggle" or spec.does == "select") and spec.state and spec.state(frame) then return false end
    return true
end
local function Target(frame, spec) return spec.lightOn and spec.lightOn(frame) or frame end

local function Tex(l)
    local t = l:CreateTexture(nil, "OVERLAY")
    t:SetTexture("Interface\\Buttons\\WHITE8x8")
    t:SetBlendMode("ADD")
    return t
end
-- The light of a frame's box, made the first time it lights: a frame of its own above the box's (a row's light goes
-- over its bar), no mouse
local function Build(on, kind)
    local l = CreateFrame("Frame", nil, on)
    l:SetFrameLevel((on:GetFrameLevel() or 0) + 10)
    local pad = PAD[kind]
    l:SetPoint("TOPLEFT", on, "TOPLEFT", -pad[1], pad[2])
    l:SetPoint("BOTTOMRIGHT", on, "BOTTOMRIGHT", pad[1], -pad[2])
    l.kind = kind
    local r, g, b, a = LIGHT[1], LIGHT[2], LIGHT[3], LIGHT[4]
    if kind == "list" then
        l.left, l.mid, l.right = Tex(l), Tex(l), Tex(l)
        l.left:SetPoint("TOPLEFT"); l.left:SetPoint("BOTTOMLEFT")
        l.right:SetPoint("TOPRIGHT"); l.right:SetPoint("BOTTOMRIGHT")
        l.mid:SetPoint("TOPLEFT", l.left, "TOPRIGHT"); l.mid:SetPoint("BOTTOMRIGHT", l.right, "BOTTOMLEFT")
        l.mid:SetVertexColor(r, g, b, a)
        l.left:SetGradient("HORIZONTAL", CreateColor(r, g, b, 0), CreateColor(r, g, b, a))
        l.right:SetGradient("HORIZONTAL", CreateColor(r, g, b, a), CreateColor(r, g, b, 0))
    elseif kind == "line" then
        l.bar = Tex(l)
        l.bar:SetAllPoints()
    else
        local t = l:CreateTexture(nil, "OVERLAY")
        t:SetTexture(ART[kind])
        t:SetBlendMode("ADD")
        t:SetAllPoints()
    end
    l:Hide()
    return l
end
-- Lights frame's box, or puts it out (on false, or when a click does nothing now)
local function Light(frame, spec, on)
    local box = Target(frame, spec)
    local l = box.allsetLight
    if on and Wanted(frame, spec) then
        local kind = spec.light or "list"
        if not (l and l.kind == kind) then
            if l then l:Hide() end
            l = Build(box, kind)
            box.allsetLight = l
        end
        if kind == "list" then
            local w = math.max(2, math.floor(((box:GetWidth() or 0) + 2 * PAD.list[1]) * FADE + 0.5))
            l.left:SetWidth(w); l.right:SetWidth(w)
        elseif kind == "line" then
            local r, g, b = 1, 1, 1
            if spec.lightColor then r, g, b = spec.lightColor(frame) end
            l.bar:SetVertexColor(r or 1, g or 1, b or 1, LINE_ALPHA)
        end
        l:Show()                                                    -- snap: the pointer's light
    elseif l then
        l:Hide()                                                    -- snap: the pointer's light
    end
end

-- The press: what the frame shows, 1 px right and down while a button is held, put back on release (unless a redraw
-- placed it again meanwhile)
local function Pressed(frame, spec)
    if spec.press then return spec.press(frame) or {} end
    return { frame.text or frame.bar and frame.bar.text }
end
local function Points(r)
    local out = {}
    for i = 1, r:GetNumPoints() do
        local p, rel, rp, x, y = r:GetPoint(i)
        if type(rel) == "number" then rel, rp, x, y = r:GetParent(), p, rel, rp end   -- SetPoint(point, x, y)
        out[i] = { p, rel, rp, x or 0, y or 0 }
    end
    return out
end
local function Place(r, pts, dx, dy)
    r:ClearAllPoints()
    for _, p in ipairs(pts) do r:SetPoint(p[1], p[2], p[3], p[4] + dx, p[5] + dy) end   -- snap: the press
end
local function Same(a, b)
    if #a ~= #b then return false end
    for i = 1, #a do
        for k = 1, 5 do if a[i][k] ~= b[i][k] then return false end end
    end
    return true
end
local function Press(frame, spec, down)
    if down then
        if frame.allsetPressed or not Wanted(frame, spec) then return end
        local held = {}
        for _, r in pairs(Pressed(frame, spec)) do
            if r and r.GetNumPoints and r:GetNumPoints() > 0 then
                local pts = Points(r)
                Place(r, pts, 1, -1)
                held[#held + 1] = { r = r, pts = pts, now = Points(r) }
            end
        end
        frame.allsetPressed = held
    elseif frame.allsetPressed then
        for _, h in ipairs(frame.allsetPressed) do
            if Same(Points(h.r), h.now) then Place(h.r, h.pts, 0, 0) end
        end
        frame.allsetPressed = nil
    end
end

-- The light frame's box carries now, or nil (the sweep's check that what is clicked lights, and nothing else does)
function PR.MouseLight(frame)
    local spec = listed[frame]
    local l = spec and Target(frame, spec).allsetLight
    return l and l:IsShown() and l.kind or nil
end
-- true when the frame's click gets AllSet's light (a click, and no light of its own)
function PR.MouseLights(frame)
    local spec = listed[frame]
    return spec ~= nil and Lights(spec)
end

-- The scripts of a frame that lights: the light and the press around its own handlers
local function Hooked(spec)
    local enter, leave, click, down, up = spec.enter, spec.leave, spec.click, spec.down, spec.up
    local s = {}
    s.OnEnter = function(self, ...)
        Light(self, spec, true)
        if enter then return enter(self, ...) end
    end
    s.OnLeave = function(self, ...)
        Press(self, spec, false)
        Light(self, spec, false)
        if leave then return leave(self, ...) end
    end
    s.OnMouseDown = function(self, ...)
        Press(self, spec, true)
        if down then return down(self, ...) end
    end
    -- after a click: a click that selects it puts its light out
    local function Again(self)
        local l = Target(self, spec).allsetLight
        if l and l:IsShown() then Light(self, spec, true) end
    end
    s.OnMouseUp = function(self, ...)
        Press(self, spec, false)
        if up then up(self, ...) end
        Again(self)
    end
    if click then
        s.OnClick = function(self, ...)
            click(self, ...)
            Again(self)
        end
    end
    return s
end

-- spec: enter, leave (OnEnter, OnLeave), click (OnClick), down, up (OnMouseDown, OnMouseUp), dragStart, dragStop;
-- name(frame): what a player calls it ("Bags bar"); tip(frame): true when its hover should show a tooltip (default: it
-- has an OnEnter); does: what a click does, for the sweep: "toggle" (clicked twice, state(frame) must change and come
-- back), "select" (clicked, state(frame) must be true, then undo(frame, remember(frame)) puts back what was selected), or a word
-- for a click the sweep leaves alone ("opens", "closes", "drag", "press"); clickable(frame): false when this frame's
-- click does nothing now (a row without anything to open); agree(frame): what its tooltip is compared with (the
-- window's rows as drawn), or nil; anywhere: true when any free spot of it takes the press and the game moves its own
-- child over it (a scroll bar's track and its thumb, which covers nearly all of it when the list is only a little longer
-- than its window); light,
-- lightOn, lightColor, press: the pointer's light and the press (above)
function PR.Mouse(frame, spec)
    local s = Lights(spec) and Hooked(spec) or {}
    if s.OnEnter or spec.enter then frame:SetScript("OnEnter", s.OnEnter or spec.enter) end
    if s.OnLeave or spec.leave then frame:SetScript("OnLeave", s.OnLeave or spec.leave) end
    if s.OnClick or spec.click then frame:SetScript("OnClick", s.OnClick or spec.click) end
    if s.OnMouseDown or spec.down then frame:SetScript("OnMouseDown", s.OnMouseDown or spec.down) end
    if s.OnMouseUp or spec.up then frame:SetScript("OnMouseUp", s.OnMouseUp or spec.up) end
    if spec.dragStart then frame:SetScript("OnDragStart", spec.dragStart) end
    if spec.dragStop then frame:SetScript("OnDragStop", spec.dragStop) end
    listed[frame] = spec
    return frame
end
-- A frame of the game's that AllSet uses as it is (the close button of the game's window template), on the list too
function PR.MouseListed(frame, spec) listed[frame] = spec; return frame end

-- The game's scroll bar of a UIPanelScrollFrameTemplate (SharedUIPanelTemplates.xml: a Slider ScrollBar with an 18 x 16
-- ScrollUpButton and ScrollDownButton) on the list: the game's own buttons, clicked only by the player (the sweep
-- leaves a scroll alone). Until 157-alpha they weren't, and a check in game failed the changelog window on "a 12 x 10
-- frame" twice (Holger in game, 6 Dec 2026: 18 x 16 at UI scale 0.64)
local SCROLL_NAMES = { ScrollUpButton = "Scroll up button", ScrollDownButton = "Scroll down button" }
local NO_TIP = function() return false end
function PR.MouseScrollBar(scroll)
    local bar = scroll and scroll.ScrollBar
    if not bar then return end
    listed[bar] = { does = "drag", tip = NO_TIP, name = function() return "Scroll bar" end }
    for key, label in pairs(SCROLL_NAMES) do
        if bar[key] then listed[bar[key]] = { does = "press", tip = NO_TIP, name = function() return label end } end
    end
end

-- The game's ScrollBox list (WowScrollBoxList, its wheel) and its MinimalScrollBar (MinimalScrollBar.xml, Forever 1.60.1:
-- an 8 wide bar, the Back and Forward steppers 17 x 11 at its ends, the Track between them with its Thumb) on the list:
-- the game's own, used only by the player (the sweep leaves a scroll alone). The changelog window, 6 Dec 2026.
local BAR_NAMES = { Back = "Scroll up button", Forward = "Scroll down button" }
function PR.MouseScrollBox(box, bar)
    if box then listed[box] = { does = "press", tip = NO_TIP, name = function() return "the list" end } end
    if not bar then return end
    listed[bar] = { does = "drag", tip = NO_TIP, name = function() return "Scroll bar" end }
    for key, label in pairs(BAR_NAMES) do
        if bar[key] then listed[bar[key]] = { does = "press", tip = NO_TIP, name = function() return label end } end
    end
    local track = bar.Track
    if track then
        listed[track] = { does = "press", anywhere = true, tip = NO_TIP,
                          name = function() return "Scroll bar track" end }
        if track.Thumb then
            listed[track.Thumb] = { does = "drag", tip = NO_TIP, name = function() return "Scroll bar thumb" end }
        end
    end
end

-- Where a frame sits on screen, in screen pixels: { left, bottom, right, top }; nil when the game gives no place
function PR.ScreenRect(o)
    if not (o and o.GetRect) then return nil end
    local l, b, w, h = o:GetRect()
    if not (l and b and w and h) or PR.Secret(l) then return nil end
    local s = o.GetEffectiveScale and o:GetEffectiveScale() or 1
    return { l * s, b * s, (l + w) * s, (b + h) * s }
end

-- A window's own dark frame: the game's tooltip border in gold around a plain colour (r, g, b, a)
function PR.WindowBackdrop(f, r, g, b, a)
    if not f.SetBackdrop then return end
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                    edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    f:SetBackdropColor(r, g, b, a)
    f:SetBackdropBorderColor(0.62, 0.52, 0.30)
end

-- A window dragged by its title or background; where it was left is saved under posKey (its top left corner) and it opens
-- there from then on
function PR.MouseDragSaved(f, posKey)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    PR.Mouse(f, { dragStart = function(self) self:StartMoving() end, dragStop = function(self)
        self:StopMovingOrSizing()
        local left, top = self:GetLeft(), self:GetTop()
        if not (left and top) then return end
        local x, y = math.floor(left + 0.5), math.floor(top + 0.5)
        PR.SetSetting(posKey, { x = x, y = y })
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
    end, does = "drag", name = function() return "the window" end })
end

-- Windows that overlap (Holger, 9 Dec 2026: the details panel and the party panel open over each other, "the z-axis is
-- entirely unclear and a mess"). The game draws one strata whole before the next, but within a strata by frame level,
-- and each window's own layers (its title bar, header, paper doll) sit on levels of their own, so two windows on one
-- strata cut through each other. The window in front is on DIALOG, every other on HIGH; a window opened from another
-- (the bag and talent windows, host(window) gives the one it was opened from) goes with that one. Opening a window,
-- or pressing a mouse button anywhere on it, brings it to the front.
local FRONT, BACK = "DIALOG", "HIGH"
local stacked, hostOf, front = {}, {}, nil
local function Top(w) return hostOf[w] and hostOf[w](w) or w end
function PR.Stacked(window, host)
    stacked[#stacked + 1], hostOf[window] = window, host
    window:SetFrameStrata(FRONT)
end
function PR.ToFront(window)
    front = Top(window)
    for _, w in ipairs(stacked) do w:SetFrameStrata(Top(w) == front and FRONT or BACK) end
end
-- A press anywhere (the game's GLOBAL_MOUSE_DOWN, Core.lua: a press on a window's row or button never reaches the
-- window itself): the window under the pointer comes to the front, unless the one in front is under it too
-- A popup (a window's menu, the party panel's quest filter): a press anywhere but on it, on its fly-out (fly, when it has
-- one) or on what opens it closes it
local popups = {}
function PR.Popup(menu, opener, fly) popups[menu] = { opener = opener, fly = fly } end
local function Over(f) return f ~= nil and f:IsVisible() and f:IsMouseOver() end
function PR.WindowPressed()
    for menu, p in pairs(popups) do
        if menu:IsVisible() and not (Over(menu) or Over(p.fly) or Over(p.opener)) then menu:Hide() end
    end
    local hit
    for _, w in ipairs(stacked) do
        if w:IsVisible() and w:IsMouseOver() then
            if Top(w) == front then return end
            hit = hit or Top(w)
        end
    end
    if hit then PR.ToFront(hit) end
end
