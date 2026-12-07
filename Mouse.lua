-- Layer: presentation
-- Everything of AllSet's that takes the mouse, on one list (Holger, 6 Dec 2026: hovers and clicks kept breaking and he
-- checked them by hand after every release). Every hover, click and drag handler is set through PR.Mouse, which keeps
-- what it should do; PR.MouseSweep then checks a window against that list, the same way in the fake client (the visual
-- tests) and in the game (`/allset selftest`): every shown frame that takes the mouse is on the list, the pointer at its
-- centre would reach it (no frame of AllSet's above it), its tooltip shows and reads right, and its click does what it
-- should and is undone.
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
-- click does nothing now (a row without anything to open); agree(frame): what its tooltip is compared with (PR.TooltipAgreeFaults'
-- ctx), or nil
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
-- leaves a scroll alone). Until 157-alpha they weren't, and the self test failed the changelog window on "a 12 x 10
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
        listed[track] = { does = "press", tip = NO_TIP, name = function() return "Scroll bar track" end }
        if track.Thumb then
            listed[track.Thumb] = { does = "drag", tip = NO_TIP, name = function() return "Scroll bar thumb" end }
        end
    end
end

local STRATA = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7,
                 TOOLTIP = 8 }
local function Visible(o) return o and o.IsVisible and o:IsVisible() end
local function Rect(o)
    if not (o and o.GetRect) then return nil end
    local l, b, w, h = o:GetRect()
    if not (l and b and w and h) or PR.Secret(l) then return nil end
    local s = o.GetEffectiveScale and o:GetEffectiveScale() or 1
    return { l * s, b * s, (l + w) * s, (b + h) * s }
end
PR.ScreenRect = Rect
local function Order(o)
    local s = o.GetFrameStrata and STRATA[o:GetFrameStrata()] or STRATA.MEDIUM
    return s, o.GetFrameLevel and o:GetFrameLevel() or 0
end
local function Inside(x, y, r) return x >= r[1] and x <= r[3] and y >= r[2] and y <= r[4] end
local function Frames(root, out)
    if not Visible(root) then return out end
    out[#out + 1] = root
    if root.GetChildren then
        for i = 1, select("#", root:GetChildren()) do Frames(select(i, root:GetChildren()), out) end
    end
    return out
end
-- The scroll frame a frame scrolls in, if any
local function Clip(f)
    local p = f.GetParent and f:GetParent()
    while p do
        if p.IsObjectType and p:IsObjectType("ScrollFrame") then return p end
        p = p.GetParent and p:GetParent()
    end
end

local function Takes(f)
    return f.IsMouseEnabled and f:IsMouseEnabled() and (f:GetScript("OnEnter") or f:GetScript("OnClick")
        or f:GetScript("OnMouseUp") or f:GetScript("OnMouseDown") or f:GetScript("OnDragStart"))
end
-- Where a frame sits, from the nearest named frame down, each step by the key its parent keeps it under
-- ("AllSetChangelog.scroll.ScrollBar.ScrollUpButton"); "?" for a step kept under no key
local function Path(f)
    local parts, x = {}, f
    while x do
        local n = x.GetName and x:GetName()
        if n and n ~= "" then table.insert(parts, 1, n); break end
        local p = x.GetParent and x:GetParent()
        if not p then break end
        local key = x.GetParentKey and x:GetParentKey()
        if not key then
            for k, v in pairs(p) do
                if v == x and type(k) == "string" then key = k; break end
            end
        end
        table.insert(parts, 1, key or "?")
        x = p
    end
    return table.concat(parts, ".")
end
-- A frame's name: its spec's, or (a frame not on the list) its widget type, where it sits and its size on screen
-- ("a 12 x 10 Button (AllSetChangelog.scroll.ScrollBar.ScrollUpButton)"; until 157-alpha only "a 12 x 10 frame")
local function Name(f, spec)
    local n = spec and spec.name and spec.name(f)
    if n and n ~= "" then return PR.PlainText(n) end
    local r = Rect(f)
    local kind = f.GetObjectType and f:GetObjectType() or "frame"
    local text = r and ("a %d x %d %s"):format(r[3] - r[1] + 0.5, r[4] - r[2] + 0.5, kind)
                 or ((kind:find("^[AEIOUaeiou]") and "an " or "a ") .. kind)
    local path = Path(f)
    return path ~= "" and ("%s (%s)"):format(text, path) or text
end

-- The game's tooltip lines, plain (GameTooltipTextLeft1..n and their right halves)
local function TooltipTexts()
    local out = {}
    local n = GameTooltip and GameTooltip.NumLines and GameTooltip:NumLines() or 0
    for i = 1, n do
        for _, side in ipairs({ "Left", "Right" }) do
            local fs = _G["GameTooltipText" .. side .. i]
            local t = fs and fs.GetText and fs:GetText()
            if t and not PR.Secret(t) and t ~= "" then out[#out + 1] = t end
        end
    end
    return out
end

-- The names the game gave that the cache holds (quest titles), AllSet's texts show them as they are
local function GameNames()
    local names = {}
    for guid in PR.EachPlayer() do
        local titles = PR.Get(guid, "game.questTitles")
        if type(titles) == "table" then
            for _, title in pairs(titles) do
                if type(title) == "string" and not PR.Secret(title) then names[title] = true end
            end
        end
    end
    return names
end

-- Checks every frame below root that takes the mouse. Returns a table: n (frames on the list that were looked at), tips
-- (tooltips shown), clicks (clicks run), outOfView (scrolled out of their window), and faults (one text each); drawn
-- (tooltips whose place the game gave) and drawFaults, agreed (tooltips compared with their window, spec.agree) and
-- agreeFaults (TooltipChecks.lua).
-- opts.noClicks: hover only (a window the sweep must not change).
function PR.MouseSweep(root, opts)
    opts = opts or {}
    local res = { n = 0, tips = 0, clicks = 0, outOfView = 0, faults = {}, drawn = 0, drawFaults = {}, agreed = 0,
                  agreeFaults = {} }
    local function Fault(text) res.faults[#res.faults + 1] = text end
    local agreedIds = {}
    local all = Frames(root, {})
    -- the frames that would take a pointer: shown, mouse enabled, with a place on screen
    local takers = {}
    for _, f in ipairs(all) do
        if f.IsMouseEnabled and f:IsMouseEnabled() then
            local r = Rect(f)
            if r then takers[#takers + 1] = { f = f, r = r, s = select(1, Order(f)), l = select(2, Order(f)) } end
        end
    end
    local entries = {}
    for _, f in ipairs(all) do
        local spec = listed[f]
        if spec and f.IsMouseEnabled and f:IsMouseEnabled() then entries[#entries + 1] = f
        elseif Takes(f) then Fault(("%s takes the mouse but isn't on AllSet's list"):format(Name(f, nil))) end
    end
    for _, f in ipairs(entries) do
        local spec = listed[f]
        local name = Name(f, spec)
        local r = Rect(f)
        local clip = Clip(f)
        local cr = clip and Rect(clip)
        if not r then
            Fault(("%s has no place on screen"):format(name))
        elseif r[3] - r[1] < 4 or r[4] - r[2] < 4 then
            Fault(("%s is %d x %d, too small to point at"):format(name, r[3] - r[1] + 0.5, r[4] - r[2] + 0.5))
        else
            local x, y = (r[1] + r[3]) / 2, (r[2] + r[4]) / 2
            if cr and not Inside(x, y, cr) then
                res.outOfView = res.outOfView + 1
            else
                res.n = res.n + 1
                local s, l = Order(f)
                -- a window is dragged by any free spot of it: its centre is under its rows, as it should be
                for _, t in ipairs(spec.does == "drag" and {} or takers) do
                    if t.f ~= f and Inside(x, y, t.r) and (t.s > s or (t.s == s and t.l > l)) then
                        Fault(("%s is under %s"):format(name, Name(t.f, listed[t.f])))
                        break
                    end
                end
                -- its hover: a tooltip owned by it, every line readable; gone again on leave
                local enter, leave = f:GetScript("OnEnter"), f:GetScript("OnLeave")
                local wantTip = spec.tip == nil and enter ~= nil or (spec.tip and spec.tip(f))
                if enter and GameTooltip then
                    GameTooltip:Hide()
                    local ok, err = pcall(enter, f)
                    if not ok then
                        Fault(("%s: its hover stopped, %s"):format(name, tostring(err)))
                    elseif wantTip then
                        if not (GameTooltip:IsShown() and GameTooltip:GetOwner() == f) then
                            Fault(("%s: no tooltip on hover"):format(name))
                        else
                            res.tips = res.tips + 1
                            local texts = TooltipTexts()
                            if #texts == 0 then Fault(("%s: an empty tooltip"):format(name)) end
                            local names = GameNames()
                            for _, t in ipairs(texts) do
                                local bad = PR.TextFault(t, names)
                                if bad then Fault(("%s's tooltip: %s in \"%s\""):format(name, bad, PR.PlainText(t))) end
                            end
                            -- how it is drawn, and whether it says what its window shows (TooltipChecks.lua)
                            local drawn = PR.TooltipDrawFaults(f, name)
                            if drawn then
                                res.drawn = res.drawn + 1
                                for _, t in ipairs(drawn) do res.drawFaults[#res.drawFaults + 1] = t end
                            end
                            local ctx = spec.agree and spec.agree(f)
                            -- a row's key and bar show one tooltip: compared once
                            if ctx and ctx.id ~= nil then
                                if agreedIds[ctx.id] then ctx = nil else agreedIds[ctx.id] = true end
                            end
                            if ctx then res.agreed = res.agreed + PR.TooltipAgreeFaults(ctx, name, res.agreeFaults) end
                        end
                    end
                    if leave then pcall(leave, f) end
                    if wantTip and GameTooltip:IsShown() and GameTooltip:GetOwner() == f then
                        Fault(("%s: its tooltip stays after the pointer leaves"):format(name))
                    end
                    GameTooltip:Hide()
                end
                -- its click
                local click = f:GetScript("OnClick") or f:GetScript("OnMouseUp")
                local does = spec.does
                if click and not opts.noClicks and (does == "toggle" or does == "select")
                   and (spec.clickable == nil or spec.clickable(f)) then
                    local before = spec.state and spec.state(f)
                    local token = spec.remember and spec.remember(f)
                    local ok, err = pcall(click, f, "LeftButton")
                    if not ok then
                        Fault(("%s: its click stopped, %s"):format(name, tostring(err)))
                    else
                        res.clicks = res.clicks + 1
                        local after = spec.state and spec.state(f)
                        if does == "toggle" then
                            if spec.state and after == before then Fault(("%s: its click changed nothing"):format(name)) end
                            ok, err = pcall(click, f, "LeftButton")
                            if not ok then Fault(("%s: its second click stopped, %s"):format(name, tostring(err)))
                            elseif spec.state and spec.state(f) ~= before then
                                Fault(("%s: a second click didn't undo the first"):format(name))
                            end
                        else
                            if spec.state and not after then Fault(("%s: its click didn't select it"):format(name)) end
                            if spec.undo then pcall(spec.undo, f, token) end
                        end
                    end
                end
            end
        end
    end
    return res
end
