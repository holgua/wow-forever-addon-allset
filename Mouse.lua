-- Layer: presentation
-- Everything of AllSet's that takes the mouse, on one list (Holger, 6 Dec 2026: hovers and clicks kept breaking and he
-- checked them by hand after every release). Every hover, click and drag handler is set through PR.Mouse, which keeps
-- what it should do (the list, PR.mouseListed); the interface offers the list, so a sweep can check each window against
-- it. PR.ScreenRect: where a frame sits on screen.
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
