-- Layer: tools
-- The sweep (Holger, 6 Dec 2026: hovers and clicks kept breaking and he checked them by hand after every release):
-- Tests.MouseSweep checks a window against AllSet's list of everything that takes the mouse (Mouse.lua), the same way in
-- the fake client (the visual tests) and in the game (`/allset-tests`): every shown frame that takes the mouse is on
-- the list, the pointer at its centre would reach it (no frame of AllSet's above it), its tooltip shows and reads right,
-- it lights exactly when a click on it does something (Holger, 15 Dec 2026, the game's rule), and its click does what
-- it should and is undone.
local _, ns = ...
local Tests = ns.Tests
local Places, Players, Text = AllSet.Places, AllSet.Players, AllSet.Text

local Rect = Places.ScreenRect
local listed = Places.mouseListed
local STRATA = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7,
                 TOOLTIP = 8 }
local function Visible(o) return o and o.IsVisible and o:IsVisible() end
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
    if n and n ~= "" then return Text.PlainText(n) end
    local r = Rect(f)
    local kind = f.GetObjectType and f:GetObjectType() or "frame"
    local text = r and ("a %d x %d %s"):format(r[3] - r[1] + 0.5, r[4] - r[2] + 0.5, kind)
                 or ((kind:find("^[AEIOUaeiou]") and "an " or "a ") .. kind)
    local path = Path(f)
    return path ~= "" and ("%s (%s)"):format(text, path) or text
end

-- The tooltip's lines, plain (the one shown: AllSet's own or the game's, its TextLeft1..n and their right halves)
local function TooltipTexts()
    local out = {}
    local T = Places.ShownTip()
    local n = T and T.NumLines and T:NumLines() or 0
    for i = 1, n do
        for _, side in ipairs({ "Left", "Right" }) do
            local fs = _G[(T:GetName() or "GameTooltip") .. "Text" .. side .. i]
            local t = fs and fs.GetText and fs:GetText()
            if t and not Text.Secret(t) and t ~= "" then out[#out + 1] = t end
        end
    end
    return out
end

-- The names the game gave that the cache holds (quest titles), AllSet's texts show them as they are; the self test's
-- screen checks (SelfTest.lua) pass them to Tests.TextFault too
function Tests.GameNames()
    local names = {}
    for guid in Players.EachPlayer() do
        -- the quests in a log, and a dungeon's on the Dungeons tab ("Oh Brother...", 23 Dec 2026)
        for _, key in ipairs({ "game.questTitles", "game.dungeonQuests" }) do
            local titles = Players.Get(guid, key)
            if type(titles) == "table" then
                for _, title in pairs(titles) do
                    if type(title) == "string" and not Text.Secret(title) then names[title] = true end
                end
            end
        end
    end
    return names
end

-- Checks every frame below root that takes the mouse. Returns a table: n (frames on the list that were looked at), tips
-- (tooltips shown), lit (frames lit under the pointer, Mouse.lua's light), clicks (clicks run), outOfView (scrolled out
-- of their window), and faults (one text each); drawn (tooltips whose place the game gave) and drawFaults, agreed
-- (tooltips compared with their window, spec.agree) and agreeFaults (TooltipChecks.lua).
-- opts.noClicks: hover only (a window the sweep must not change).
function Tests.MouseSweep(root, opts)
    opts = opts or {}
    local res = { n = 0, tips = 0, lit = 0, clicks = 0, outOfView = 0, faults = {}, drawn = 0, drawFaults = {}, agreed = 0,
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
                -- a window is dragged by any free spot of it: its centre is under its rows, as it should be; a
                -- frame pressed anywhere (a scroll bar's track) may be under its own child (its thumb), never another
                -- a place only partly covered (a folded band's header with its lamps in the middle) is still
                -- reached: it is a fault only when no point of it is free, the first cover found named
                local function Cover(px, py)
                    for _, t in ipairs(spec.does == "drag" and {} or takers) do
                        if t.f ~= f and Inside(px, py, t.r) and (t.s > s or (t.s == s and t.l > l))
                            and not (spec.anywhere and t.f:GetParent() == f) then
                            return t
                        end
                    end
                end
                local cover = Cover(x, y)
                if cover then
                    for row = 1, 3 do
                        for col = 1, 9 do
                            if cover and not Cover(r[1] + (r[3] - r[1]) * col / 10, r[2] + (r[4] - r[2]) * row / 4) then
                                cover = nil
                            end
                        end
                    end
                end
                if cover then Fault(("%s is under %s"):format(name, Name(cover.f, listed[cover.f]))) end
                -- its hover: a tooltip owned by it, every line readable; gone again on leave
                local enter, leave = f:GetScript("OnEnter"), f:GetScript("OnLeave")
                -- its own hover (the pointer's light gives every clickable an OnEnter of its own, Mouse.lua)
                local wantTip = spec.tip == nil and spec.enter ~= nil or (spec.tip and spec.tip(f))
                -- the pointer's light (Holger, 15 Dec 2026): lit while the pointer is on what a click acts on now,
                -- never on what only has a tooltip
                local wantLight = Places.MouseLights(f) and not (spec.clickable and not spec.clickable(f))
                                  and not ((spec.does == "toggle" or spec.does == "select") and spec.state and spec.state(f))
                if enter and GameTooltip then
                    Places.HideTips()
                    local ok, err = pcall(enter, f)
                    local lit = ok and Places.MouseLight(f) ~= nil
                    if ok and lit ~= (wantLight and true or false) then
                        Fault(wantLight and ("%s: a click does something, but it doesn't light"):format(name)
                              or ("%s lights, but a click does nothing"):format(name))
                    elseif lit then
                        res.lit = res.lit + 1
                    end
                    if not ok then
                        Fault(("%s: its hover stopped, %s"):format(name, tostring(err)))
                    elseif wantTip then
                        if not (Places.TipOwnedBy(f)) then
                            Fault(("%s: no tooltip on hover"):format(name))
                        else
                            res.tips = res.tips + 1
                            local texts = TooltipTexts()
                            if #texts == 0 then Fault(("%s: an empty tooltip"):format(name)) end
                            local names = Tests.GameNames()
                            for _, t in ipairs(texts) do
                                local bad = Tests.TextFault(t, names)
                                if bad then Fault(("%s's tooltip: %s in \"%s\""):format(name, bad, Text.PlainText(t))) end
                            end
                            -- how it is drawn, and whether it says what its window shows (TooltipChecks.lua)
                            local drawn = Tests.TooltipDrawFaults(f, name)
                            if drawn then
                                res.drawn = res.drawn + 1
                                for _, t in ipairs(drawn) do res.drawFaults[#res.drawFaults + 1] = t end
                            end
                            local ctx = spec.agree and spec.agree(f)
                            -- a row's key and bar show one tooltip: compared once
                            if ctx and ctx.id ~= nil then
                                if agreedIds[ctx.id] then ctx = nil else agreedIds[ctx.id] = true end
                            end
                            if ctx then res.agreed = res.agreed + Tests.TooltipAgreeFaults(ctx, name, res.agreeFaults) end
                        end
                    end
                    if leave then pcall(leave, f) end
                    if Places.MouseLight(f) then Fault(("%s: its light stays after the pointer leaves"):format(name)) end
                    if wantTip and Places.TipOwnedBy(f) then
                        Fault(("%s: its tooltip stays after the pointer leaves"):format(name))
                    end
                    Places.HideTips()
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
