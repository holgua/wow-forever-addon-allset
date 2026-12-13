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

-- spec: enter, leave (OnEnter, OnLeave), click (OnClick), down, up (OnMouseDown, OnMouseUp), dragStart, dragStop;
-- name(frame): what a player calls it ("Bags bar"); tip(frame): true when its hover should show a tooltip (default: it
-- has an OnEnter); does: what a click does, for the sweep: "toggle" (clicked twice, state(frame) must change and come
-- back), "select" (clicked, state(frame) must be true, then undo(frame, remember(frame)) puts back what was selected), or a word
-- for a click the sweep leaves alone ("opens", "closes", "drag", "press"); clickable(frame): false when this frame's
-- click does nothing now (a row without anything to open); agree(frame): what its tooltip is compared with (the
-- window's rows as drawn), or nil; anywhere: true when any free spot of it takes the press and the game moves its own
-- child over it (a scroll bar's track and its thumb, which covers nearly all of it when the list is only a little longer
-- than its window)
function PR.Mouse(frame, spec)
    if spec.enter then frame:SetScript("OnEnter", spec.enter) end
    if spec.leave then frame:SetScript("OnLeave", spec.leave) end
    if spec.click then frame:SetScript("OnClick", spec.click) end
    if spec.down then frame:SetScript("OnMouseDown", spec.down) end
    if spec.up then frame:SetScript("OnMouseUp", spec.up) end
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
-- A popup (a window's menu, the party panel's quest filter): a press anywhere but on it or on what opens it closes it
local popups = {}
function PR.Popup(menu, opener) popups[menu] = opener end
function PR.WindowPressed()
    for menu, opener in pairs(popups) do
        if menu:IsVisible() and not menu:IsMouseOver() and not opener:IsMouseOver() then menu:Hide() end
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
