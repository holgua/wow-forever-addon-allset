-- Layer: tools
-- /allset-tests (AllSet-Tests, the self test's own add-on for testers since 8 Dec 2026; AllSet knows nothing of it and
-- it reaches AllSet only through AllSet's interface, _G.AllSet): AllSet's self test looks at AllSet's screens in the
-- real game and says what is wrong, in its own results window (SelfTestWindow.lua), never in chat (Holger, 6 Dec 2026);
-- chat says only that it started (alone: which screens it skips), stopped or ended, and how (Holger, 9 Dec 2026).
-- Since 12 Dec 2026 (Holger, refine/allset-tests-command) the run starts only with `/allset-tests screenshot`;
-- `/allset-tests` alone shows the commands and what AllSet-Tests keeps, `purge` removes what it keeps, and every answer
-- in chat has one shape (Tests.Reply): a title, then blocks of `key ... value` lines.
-- It opens the AllSet window, your bag window and your talent window and the changelog window for a moment, asks you
-- to open the character window (it never opens or closes the game's windows itself: that taints them), reads back where
-- the game put each frame, and checks what the test client can't: the game's own frames (group frames, the character
-- sheet, the minimap), its textures, its fonts, the 3D character, every hover and click of AllSet's (MouseSweep.lua),
-- what the game answers to a few questions the tests can only assume (probes), and whether the game blocked anything
-- AllSet or AllSet-Tests did meanwhile (taint).
-- Each result is Pass, Fail or Skipped (a step that couldn't look: the character window not opened, not in a group).
-- The last run is kept in the saved variable AllSetTests (AllSet-Tests.lua), written by the game on the next /reload or
-- logout, with each screen's place and every piece drawn on it (scripts/selftest_report.py compares them with the fake
-- client's). Every run takes a screenshot of each screen on the screen list (Screens.lua) and of each kind of hover and
-- click (Holger, 8 Dec 2026: "selftest only makes the screenshots - all of them"; the design review judges them), the
-- game's Screenshots folder, its window kept open until the game took it.
-- Display only: it reads frames and changes nothing but what it opens and closes again.
local ADDON, ns = ...
local Tests = ns.Tests
local Checks, Network, Performance = AllSet.Checks, AllSet.Network, AllSet.Performance
local Places, Players, Session, Text, Windows = AllSet.Places, AllSet.Players, AllSet.Session, AllSet.Text, AllSet.Windows
local Game = AllSet.Game

-- AllSet-Tests' answers in chat, every one in one shape (Holger, 12 Dec 2026, mockup
-- https://claude.ai/artifact/E2haKE3CbZJiCPC47QtgRs): "AllSet-Tests: <title>", an empty line, then blocks, each a label
-- line ("commands:") and one line per key, indented two spaces, "key ... value", an empty line between two blocks.
-- blocks = { { label, { { key, value }, ... } }, ... }. Values stay short: no line wraps in the default chat frame.
local CHAT_TITLE, CHAT_LABEL, CHAT_KEY, CHAT_DOTS, CHAT_VALUE = "ffffcc00", "ffffd100", "ffffff66", "ff8a8a8a", "ffffffff"
local function Color(hex, text) return ("|c%s%s|r"):format(hex, text) end
function Tests.ChatLines(title, blocks)
    local lines = { Color(CHAT_TITLE, "AllSet-Tests") .. ": " .. title }
    for _, b in ipairs(blocks or {}) do
        lines[#lines + 1] = " "
        lines[#lines + 1] = Color(CHAT_LABEL, b[1] .. ":")
        for _, kv in ipairs(b[2]) do
            lines[#lines + 1] = ("  %s %s %s"):format(Color(CHAT_KEY, kv[1]), Color(CHAT_DOTS, "..."), Color(CHAT_VALUE, kv[2]))
        end
    end
    return lines
end
function Tests.Reply(title, blocks)
    for _, line in ipairs(Tests.ChatLines(title, blocks)) do DEFAULT_CHAT_FRAME:AddMessage(line) end
end

local run                 -- the run in progress, nil between runs (state lives here, made fresh by every run)
local STEP_LIMIT = 3      -- seconds a step waits for what it needs, unless it says otherwise
local TICK = 0.1          -- how often a waiting step looks again
local WAIT_FOR_WINDOW = 20

local function Report(ok, text) run.results[#run.results + 1] = { status = ok and "pass" or "fail", text = text } end
local function Skip(text) run.results[#run.results + 1] = { status = "skip", text = text } end

local Rect = Places.ScreenRect
-- One physical screen pixel in Rect's coordinates (at most 1): an edge sits on the pixel the game snaps it to, so two
-- edges that meet can differ by a pixel (Holger's run on 290-alpha, UI scale 0.64: the experience bar's foot and the
-- inset's top 1 unit and a fraction apart, 0.0 below by a rounding)
local function Pixel()
    local ph = 0
    if GetPhysicalScreenSize then ph = select(2, GetPhysicalScreenSize()) or 0 end
    local top = UIParent and UIParent.GetHeight and UIParent:GetHeight()
    local es = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()
    if not (ph and ph > 0 and top and es) then return 1 end
    return math.min(1, es * top / ph)
end
local Overlap, Inside = Tests.RectsOverlap, Tests.RectInside
local function Visible(o) return o and o.IsVisible and o:IsVisible() end
local function Click(b) b:GetScript("OnClick")(b, "LeftButton") end
local Secret = Text.Secret
local Plain = Text.PlainText

-- Every shown frame and region below a frame
local function Walk(frame, onFrame, onRegion)
    if not Visible(frame) then return end
    onFrame(frame)
    if frame.GetRegions then
        for _, r in ipairs({ frame:GetRegions() }) do
            if Visible(r) then onRegion(r, frame) end
        end
    end
    if frame.GetChildren then
        for _, c in ipairs({ frame:GetChildren() }) do Walk(c, onFrame, onRegion) end
    end
end

local function List(t) return table.concat(t, "; ", 1, math.min(#t, 3)) .. (#t > 3 and ("; and %d more"):format(#t - 3) or "") end
local function Round(x) return math.floor(x + 0.5) end
-- One result for a list of faults: a Pass that says what is right (good) with none, else a Fail naming them
local function ReportFaults(name, faults, good, report)
    local ok = #faults == 0
    report = report or Report
    report(ok, ("%s: %s"):format(name, ok and good or List(faults)))
end

-- One piece of a screen as it is drawn, for the saved run: kind, place, layer, strata and level, art or colour, text
local function Piece(o, kind)
    local r = Rect(o)
    if not r then return nil end
    local art = ""
    if o.GetAtlas and o:GetAtlas() and not Secret(o:GetAtlas()) then art = "atlas:" .. o:GetAtlas()
    elseif o.GetTexture and kind == "Texture" and o:GetTexture() then art = "tex:" .. tostring(o:GetTexture()) end
    local text = kind == "FontString" and o:GetText() or ""
    if Secret(text) then text = "" end
    local strata = o.GetFrameStrata and o:GetFrameStrata() or ""
    local level = o.GetFrameLevel and o:GetFrameLevel() or ""
    local layer = o.GetDrawLayer and o:GetDrawLayer() or ""
    return ("%s|%d,%d,%d,%d|%s|%s|%s|%s|%s"):format(kind, Round(r[1]), Round(r[2]), Round(r[3]), Round(r[4]),
        tostring(layer or ""), tostring(strata), tostring(level), art, Plain(text or ""))
end

-- A screenshot of the screen just checked (every run, Holger, 6 Dec 2026: "it simply always runs"), and the screen's
-- place, for the saved run
-- also: frames whose place is added to the screen's (a tooltip beside its window, every group frame, the windows a
-- click opened; for the card). extra (the hovers and clicks, MouseShots below): group, kind, state, phase ("before" or "after" a
-- click), place (the frame that takes the mouse: its box is saved, for the report's outline on a review copy; the
-- screenshot stays clean, Holger, 8 Dec 2026), tip (the tooltip it shows: its pieces are saved, not the window's again),
-- noPieces (a click's "before": the window's pieces are its screen's), names (player names' places known already,
-- PlayerNames.lua)
local function UI(r)
    -- in the UI's own units, like the header's uiSize: Rect gives them times the effective scale (found 6 Dec 2026:
    -- at UI scale 0.64 the panel was cut out at 0.64 of its place)
    local k = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    if not k or k <= 0 then k = 1 end
    return { Round(r[1] / k), Round(r[2] / k), Round(r[3] / k), Round(r[4] / k) }
end
local function Screen(name, frame, also, extra)
    -- one screenshot per step (a step's screens are all open at once); the step's window stays open until the game
    -- says the picture is taken (SCREENSHOT_SUCCEEDED, in game 6 Dec 2026: shots taken while the next step closed the
    -- window caught nothing of AllSet's, and the game dropped those taken within the same second)
    local shot = run.stepShot
    if Screenshot and not shot then
        Screenshot()
        run.lastShot = GetTime and GetTime() or nil
        run.shots = run.shots + 1
        shot = run.shots
        run.stepShot, run.shotPending = shot, true
    end
    local r = Rect(frame)
    also = { unpack(also or {}) }
    if frame and frame.view and frame.close then
        also[#also + 1] = frame.view     -- the party panel's View button, level with the close button, rises above the window
    end
    for _, o in ipairs(also) do
        local ro = Visible(o) and Rect(o)
        if ro and r then
            r = { math.min(r[1], ro[1]), math.min(r[2], ro[2]), math.max(r[3], ro[3]), math.max(r[4], ro[4]) }
        end
    end
    local s = { name = name, shot = shot, at = time and time() or 0 }
    if r then s.rect = UI(r) end
    extra = extra or {}
    s.group, s.kind, s.state, s.phase = extra.group, extra.kind, extra.state, extra.phase
    local place = extra.place and Rect(extra.place)
    if place then s.place = UI(place) end
    -- what must still be shown when the game takes the picture (SCREENSHOT_SUCCEEDED): seen, for the report
    if shot then
        local w = run.shotWatch[shot] or {}
        w[#w + 1] = { s = s, frame = frame, tipOf = extra.tip and extra.place or nil }
        run.shotWatch[shot] = w
    end
    -- every player name drawn on it, for the cards' invented names (PlayerNames.lua); names: places known already
    local frames = { frame }
    for _, o in ipairs(also or {}) do frames[#frames + 1] = o end
    local found, unplaced = Tests.ScreenNames(frames, Walk)
    for _, n in ipairs(extra.names or {}) do found[#found + 1] = n end
    s.names, s.unplaced = found, unplaced
    s.pieces = {}
    Walk(extra.tip and Places.ShownTip() or (not extra.noPieces and frame), function(f)
        local p = Piece(f, f.IsObjectType and f:IsObjectType("StatusBar") and "StatusBar" or "Frame")
        if p then s.pieces[#s.pieces + 1] = p end
    end, function(r2)
        local kind = r2.IsObjectType and r2:IsObjectType("FontString") and "FontString" or "Texture"
        local p = Piece(r2, kind)
        if p then s.pieces[#s.pieces + 1] = p end
    end)
    -- the tooltip's lines, where the game keeps them outside its frame's regions
    if extra.tip then
        local have = {}
        for _, p in ipairs(s.pieces) do have[p] = true end
        local T = Places.ShownTip()
        for i = 1, T.NumLines and T:NumLines() or 0 do
            for _, side in ipairs({ "Left", "Right" }) do
                local fs = _G[(T:GetName() or "GameTooltip") .. "Text" .. side .. i]
                local p = Visible(fs) and Piece(fs, "FontString")
                if p and not have[p] then s.pieces[#s.pieces + 1] = p; have[p] = true end
            end
        end
    end
    run.screens[#run.screens + 1] = s
end

-- A frame's texts, bars, textures and same-size neighbours, checked
-- tall: the window may be taller than the screen (the party panel of two to four players, whose big paper dolls may
-- outgrow it: Holger's pick, 20 Dec 2026); then only its sides and top count
local function CheckFrame(name, frame, report, tall)
    report = report or Report
    tall = tall or (frame == Windows.partyPanel and #frame.columns > 1 and #frame.columns < 5)
    local texts, bars, atlases, frames = {}, {}, {}, {}
    local textFaults, cut, barFaults, colourFaults, atlasFaults, overlaps = {}, {}, {}, {}, {}, {}
    local shapeFaults = {}
    local canCut = false
    local names = Tests.GameNames()     -- a quest's title as the game gave it keeps its "...": "[25] What Comes Around..."
    Walk(frame, function(f)
        if f.IsObjectType and f:IsObjectType("StatusBar") then bars[#bars + 1] = f end
        frames[#frames + 1] = f
    end, function(r)
        if r.IsObjectType and r:IsObjectType("FontString") then
            local t = r:GetText()
            if t and not Secret(t) and t ~= "" then
                texts[#texts + 1] = r
                -- prose (a changelog paragraph) may quote "-0%" or "nil" on purpose: only cut short counts there
                local fault = not r.prose and Tests.TextFault(t, names)
                if fault then textFaults[#textFaults + 1] = ("%s in \"%s\""):format(fault, Plain(t)) end
                if r.IsTruncated then
                    canCut = true
                    if r:IsTruncated() then cut[#cut + 1] = ("\"%s\""):format(Plain(t)) end
                end
            end
        elseif r.GetAtlas then
            local a = r:GetAtlas()
            if a and not Secret(a) then
                atlases[#atlases + 1] = a
                if C_Texture and C_Texture.GetAtlasInfo and not C_Texture.GetAtlasInfo(a) then
                    atlasFaults[#atlasFaults + 1] = a
                end
            end
        end
    end)
    for _, b in ipairs(bars) do
        local text = b.text and b.text.GetText and b.text:GetText()
        local lo, hi = b:GetMinMaxValues()
        local v = b:GetValue()
        if text and text ~= "" and not Secret(v) then
            local fault = Tests.BarFault(text, lo, hi, v)
            if fault then barFaults[#barFaults + 1] = fault end
        end
        -- every bar the same shape, full, part or empty ("0 left", "Broken"): its height AllSet's BAR_H, the track over the
        -- whole bar, the fill its whole height (Tests.BarShapeFault)
        local br = Rect(b)
        if br then
            local s = b.GetEffectiveScale and b:GetEffectiveScale() or 1
            local fillTex = b.GetStatusBarTexture and b:GetStatusBarTexture()
            local shape = Tests.BarShapeFault(text, br, Windows.BAR_H and Windows.BAR_H * s, {
                { name = "track", rect = Visible(b.track) and Rect(b.track) or nil, whole = true },
                { name = "fill", rect = (v or 0) > (lo or 0) and Visible(fillTex) and Rect(fillTex) or nil } })
            if shape then shapeFaults[#shapeFaults + 1] = shape end
        end
        -- an empty supply bar's ("0 left") track stands out from the black behind it (Holger's screenshot, 9 Dec 2026: a rogue's "0 left"
        -- on a gun metal shade too dark to see read as a missing bar)
        local es = b.trackColor
        if es and (v or 0) <= (lo or 0) and Plain(text or ""):find(" left$") and Tests.EmptyTrackFault(es) then
            colourFaults[#colourFaults + 1] = ("\"%s\": %s"):format(Plain(text or ""), Tests.EmptyTrackFault(es))
        end
        -- drawn in the colour the panel gave it (its grade, Grades.lua)
        local want = b.wantColor
        if want and b.GetStatusBarColor then
            local r, g, bl = b:GetStatusBarColor()
            if r and not Secret(r) and (math.abs(r - want[1]) > 0.02 or math.abs(g - want[2]) > 0.02
               or math.abs(bl - want[3]) > 0.02) then
                colourFaults[#colourFaults + 1] = ("\"%s\" drawn %.2f %.2f %.2f, its grade %.2f %.2f %.2f"):format(
                    Plain(text or ""), r, g, bl, want[1], want[2], want[3])
            end
        end
    end
    -- frames of the same size under the same parent (slots, tabs) never overlap; nor do two texts
    local rects = {}
    for _, f in ipairs(frames) do rects[f] = Rect(f) end
    -- A layer over its whole parent isn't one of a row: the window's border (NineSlice) and AllSet's title layer are
    -- both as big as the window (Holger in game, 4 Dec 2026: "two 191x519 frames", a false failure)
    local function Layer(f)
        local p = f.GetParent and f:GetParent()
        local rf, rp = rects[f], p and (rects[p] or Rect(p))
        if not (rf and rp) then return false end
        for k = 1, 4 do if math.abs(rf[k] - rp[k]) > 0.5 then return false end end
        return true
    end
    for i, a in ipairs(frames) do
        local ra = rects[a]
        if ra and ra[3] - ra[1] >= 10 and ra[4] - ra[2] >= 10 and not Layer(a) then
            for j = i + 1, #frames do
                local b = frames[j]
                local rb = rects[b]
                if rb and not Layer(b) and b:GetParent() == a:GetParent() and math.abs((ra[3] - ra[1]) - (rb[3] - rb[1])) < 0.5
                   and math.abs((ra[4] - ra[2]) - (rb[4] - rb[2])) < 0.5 and Overlap(ra, rb, 1) then
                    overlaps[#overlaps + 1] = ("two %dx%d frames"):format(ra[3] - ra[1], ra[4] - ra[2])
                end
            end
        end
    end
    -- texts: each measured once, then compared only with those starting above its bottom (sorted by top)
    local tr = {}
    for _, t in ipairs(texts) do
        -- a text Motion is drawing by glyphs holds its target at alpha 0 under them, and each glyph pair stands on one
        -- place on purpose (Holger's run on 402-alpha: "64 ms" over " ", "8", "9": a Network value that changed): neither
        -- is a text a player reads over another; every frame of a movement is checked in movements_party.py
        local a = t:GetAlpha()
        local r = not (t.motionText ~= nil or (a and not Secret(a) and a < 0.05)) and Rect(t) or nil
        -- the game's list clips what is scrolled out of it: only the part inside every clipping parent is drawn (the
        -- game asks DoesClipChildren; a GetClipsChildren it doesn't have left the changelog's scrolled-out lines
        -- unclipped, "AllSet Changelog" over "A details panel for every player.", Holger's run on 265-alpha)
        local p = t.GetParent and t:GetParent()
        while r and p do
            if p.DoesClipChildren and p:DoesClipChildren() then
                local rp = Rect(p)
                if rp then
                    r = { math.max(r[1], rp[1]), math.max(r[2], rp[2]), math.min(r[3], rp[3]), math.min(r[4], rp[4]) }
                    if r[1] >= r[3] or r[2] >= r[4] then r = nil end
                end
            end
            p = p.GetParent and p:GetParent()
        end
        if r then tr[#tr + 1] = { t = t, r = r } end
    end
    table.sort(tr, function(x, y) return x.r[4] > y.r[4] end)
    for i = 1, #tr do
        local a = tr[i]
        for j = i + 1, #tr do
            local b = tr[j]
            if b.r[4] <= a.r[2] + 1 then break end          -- every later one starts below this one's bottom
            if Overlap(a.r, b.r, 1) then
                overlaps[#overlaps + 1] = ("\"%s\" over \"%s\""):format(Plain(a.t:GetText()), Plain(b.t:GetText()))
            end
        end
    end
    ReportFaults(name, textFaults, ("%d texts, each reads right"):format(#texts), report)
    if canCut then
        report(#cut == 0, #cut == 0 and ("%s: no text cut short"):format(name)
            or ("%s: cut short, %s"):format(name, List(cut)))
    end
    if #bars > 0 then
        ReportFaults(name, barFaults, ("%d bars, each as full as its number says"):format(#bars), report)
        ReportFaults(name, colourFaults, "every bar in its grade's colour", report)
        ReportFaults(name, shapeFaults, "every bar the same shape, empty ones too", report)
    end
    report(#overlaps == 0, #overlaps == 0 and ("%s: nothing overlaps"):format(name)
        or ("%s: overlapping, %s"):format(name, List(overlaps)))
    if #atlases > 0 and C_Texture and C_Texture.GetAtlasInfo then
        report(#atlasFaults == 0, #atlasFaults == 0 and ("%s: %d textures, the game knows each"):format(name, #atlases)
            or ("%s: textures the game doesn't know, %s"):format(name, List(atlasFaults)))
    end
    local r, screen = Rect(frame), Rect(UIParent)
    if r and screen and tall and (r[4] - r[2]) > (screen[4] - screen[2]) then
        local ok = r[1] >= screen[1] - 1 and r[3] <= screen[3] + 1 and r[4] <= screen[4] + 1
        local where = ok and "" or (" " .. table.concat(UI(r), ",") .. " in " .. table.concat(UI(screen), ","))
        report(ok, ("%s: %s the screen's sides and top, %.0f taller than the screen%s"):format(name,
               ok and "inside" or "not inside", (UI(r)[4] - UI(r)[2]) - (UI(screen)[4] - UI(screen)[2]), where))
    elseif r and screen then
        report(Inside(r, screen, 1), ("%s: %s the screen"):format(name, Inside(r, screen, 1) and "inside" or "not inside"))
    end
end

-- How often each of the words a quest's stage was said in (until 10 Dec 2026) shows under a frame: { [word] = n },
-- "Turned in" for any "Turned in 4 min ago"; what the pointed quest's step compares before and after it points
Tests.STAGE_WORDS = { "Ready to turn in", "Open", "Not on it", "Turned in", "No AllSet", "Checking..." }
function Tests.StageWords(frame)
    local out = {}
    for _, w in ipairs(Tests.STAGE_WORDS) do out[w] = 0 end
    Walk(frame, function() end, function(r)
        if r.IsObjectType and r:IsObjectType("FontString") and r:GetAlpha() > 0 then
            local t = r:GetText()
            if t and not Secret(t) then
                t = Plain(t)
                if t:find("^Turned in ") then t = "Turned in" end
                if out[t] then out[t] = out[t] + 1 end
            end
        end
    end)
    return out
end

-- The same checks on any frame, for the tests: { { ok = true or false, text = ... } }
function Tests.CheckScreen(name, frame)
    local out = {}
    CheckFrame(name, frame, function(ok, text) out[#out + 1] = { ok = ok and true or false, text = text } end)
    return out
end

-- Every hover and click of AllSet's in a window (Mouse.lua); a tooltip that disagrees with its window is a Fail line of
-- its own, up to AGREE_LINES of them
local AGREE_LINES = 10
local function N(n, one, many) return ("%d %s"):format(n, n == 1 and one or many) end
local function CheckMouse(name, frame, opts)
    local res = Tests.MouseSweep(frame, opts)
    if #res.faults == 0 then
        Report(true, ("%s: %s, each reached; %s, %s lit under the pointer, %s"):format(name,
            N(res.n, "place that takes the mouse", "places that take the mouse"), N(res.tips, "tooltip", "tooltips"),
            res.lit, N(res.clicks, "click", "clicks")))
    else
        Report(false, ("%s: %s"):format(name, List(res.faults)))
    end
    -- its tooltips as drawn, where the game gives their place, and what they say against the window (TooltipChecks.lua)
    if res.drawn > 0 then
        ReportFaults(name, res.drawFaults, ("%s drawn right, inside the screen, no text cut short or over another, clear "
            .. "of what each describes"):format(N(res.drawn, "tooltip", "tooltips")))
    end
    if res.agreed > 0 then
        if #res.agreeFaults == 0 then
            Report(true, ("%s: %s say what the window shows"):format(name, N(res.agreed, "tooltip", "tooltips")))
        end
        for i, t in ipairs(res.agreeFaults) do
            if i <= AGREE_LINES then Report(false, ("%s, %s"):format(name, t)) end
        end
        if #res.agreeFaults > AGREE_LINES then
            Report(false, ("%s: and %d more tooltips that disagree"):format(name, #res.agreeFaults - AGREE_LINES))
        end
    end
end

-- Steps queued by a step's check, run right after it, before its after() (a window's hovers and clicks, each other
-- player's panel): one screenshot each
local function Queue(sub)
    sub.sub = true
    run.queue = run.queue or {}
    run.queue[#run.queue + 1] = sub
end

-- Every hover and click as a screenshot (Holger, 8 Dec 2026: "interactions are covered by screenshots too"): one per
-- kind of place and state, the first time the run meets that pair (one bag slot, one talent, each panel row once,
-- each grade it is drawn in, each owner: a second player in the same state adds none). A hover: one screenshot of the
-- window with the place's tooltip. A click (one that toggles or selects, as the sweep runs it): one before and one
-- after, then undone. The game's screenshots show no pointer and an add-on can't move it, so the self test calls
-- the hover or click itself, as the sweep does; the place's box is saved for the report's outline.
local GRADES = { "good", "warn", "bad" }
local function Near(a, b)
    return type(a) == "table" and type(b) == "table" and a[1] and b[1] and not Secret(a[1])
        and math.abs(a[1] - b[1]) < 0.03 and math.abs(a[2] - b[2]) < 0.03 and math.abs(a[3] - b[3]) < 0.03
end
-- The grade a place is drawn in (a bar's fill, a row's text, a slot's bar), read back from its colour as the tooltip
-- checks do; "plain" for none
local function GradeOf(f, spec)
    local ctx
    if spec.agree then
        local ok, c = pcall(spec.agree, f)
        ctx = ok and c or nil
    end
    local colours = { f.wantColor, f.line and f.line.bar and f.line.bar:IsShown() and f.line.bar.wantColor,
                      f.barColor, ctx and ctx.fillColor, ctx and ctx.row and ctx.row.color }
    for _, c in pairs(colours) do
        for _, g in ipairs(GRADES) do
            if Near(c, Checks.GRADE_BAR and Checks.GRADE_BAR[g]) or Near(c, Checks.GRADE_TEXT and Checks.GRADE_TEXT[g]) then
                return g, ctx
            end
        end
    end
    return "plain", ctx
end
-- A place's kind: its name without numbers or a player's name; a row's key and its bar are one kind (one tooltip);
-- every paper doll slot is one kind (a cell with its bar's track, PartyPanel.lua)
local function DollSlot(f) return f.slot ~= nil and f.track ~= nil and f.arrow ~= nil end
local function KindOf(f, spec)
    if DollSlot(f) then return "Equipment slot" end
    local ok, n = pcall(spec.name or function() return "" end, f)
    n = Plain(ok and n or "")
    n = n:gsub("%d+", "#"):gsub(" bar$", "")
    if f.who then n = n:gsub("^.-'s ", "", 1) end           -- the party panel: a kind of place, whoever's column
    return n
end
local function Clipped(f)
    local p = f.GetParent and f:GetParent()
    while p do
        if p.IsObjectType and p:IsObjectType("ScrollFrame") then
            local r, c = Rect(f), Rect(p)
            if not (r and c) then return true end
            local x, y = (r[1] + r[3]) / 2, (r[2] + r[4]) / 2
            return not (x >= c[1] and x <= c[3] and y >= c[2] and y <= c[4])
        end
        p = p.GetParent and p:GetParent()
    end
    return false
end
-- Whose window it is, in Tests.OWNER_STATES' keys: yours, or the other player's look (the badge's, Rules.lua)
local function OwnerOf(guid)
    if not guid or guid == Session.myGUID then return "own" end
    return Checks.Look(guid) or "checking"
end
-- The windows a click may have opened, for the "after" screenshot's place
local function OpenWindows()
    local out = {}
    for _, f in ipairs({ Windows.partyPanel, Windows.bagWindow, Windows.talentWindow }) do
        if Visible(f) then out[#out + 1] = f end
    end
    return out
end
-- group: the screen list's name of the window ("Party panel"); roots: the frames to look under; frame: the screen's
-- frame; owner: Tests.OWNER_STATES' key; opts.noClicks: hovers only
local function MouseShots(group, roots, frame, owner, opts)
    opts = opts or {}
    local places, seen = {}, {}
    for _, root in ipairs(roots) do
        Walk(root, function(f)
            local spec = Places.mouseListed[f]
            if spec and not seen[f] and f.IsMouseEnabled and f:IsMouseEnabled() and Rect(f) and not Clipped(f) then
                seen[f] = true
                places[#places + 1] = f
            end
        end, function() end)
    end
    for _, f in ipairs(places) do
        local spec = Places.mouseListed[f]
        local grade = GradeOf(f, spec)
        local kind = KindOf(f, spec)
        local state = Tests.OWNER_STATES[owner] .. ", " .. grade
        if DollSlot(f) then
            if f.barFill == nil then state = state .. ", no bar" elseif f.barFill == 0 then state = state .. ", empty bar" end
            if f.arrow:IsShown() then state = state .. ", an upgrade in the bags" end
        end
        local enter, leave = f:GetScript("OnEnter"), f:GetScript("OnLeave")
        local okTip, wantTip = pcall(function() return enter ~= nil and (spec.tip == nil or spec.tip(f)) end)
        local key = ("%s|%s|%s"):format(group, kind, state)
        run.met[owner], run.met[grade] = true, true
        if okTip and wantTip and GameTooltip and not run.pairs[key] then
            run.pairs[key] = true
            Queue({ name = group .. " hover", check = function()
                if not Visible(f) then return Skip(("%s hover, %s: no longer shown"):format(group, kind)) end
                Places.HideTips()
                local ok = pcall(enter, f)
                if not (ok and Places.TipOwnedBy(f)) then
                    return Report(false, ("%s hover, %s: no tooltip for its screenshot"):format(group, kind))
                end
                Screen(group .. " hover", frame, { Places.ShownTip() },
                    { group = group, kind = kind, state = state, place = f, tip = true })
            end, after = function()
                if leave then pcall(leave, f) end
                Places.HideTips()
            end })
        end
        local click = f:GetScript("OnClick") or f:GetScript("OnMouseUp")
        local okClick, clickable = pcall(function() return spec.clickable == nil or spec.clickable(f) end)
        key = key .. "|click"
        if click and not opts.noClicks and (spec.does == "toggle" or spec.does == "select") and okClick and clickable
           and not run.pairs[key] then
            run.pairs[key] = true
            local extra = { group = group, kind = kind, state = state, place = f }
            Queue({ name = group .. " click", check = function()
                if not Visible(f) then return Skip(("%s click, %s: no longer shown"):format(group, kind)) end
                extra.phase, extra.noPieces = "before", true
                Screen(group .. " click", frame, nil, extra)
            end })
            local token
            Queue({ name = group .. " click", check = function()
                if not Visible(f) then return end
                token = spec.remember and spec.remember(f)
                Places.HideTips()
                local ok, err = pcall(click, f, "LeftButton")
                Places.HideTips()
                if not ok then return Report(false, ("%s click, %s: stopped, %s"):format(group, kind, tostring(err))) end
                extra.phase, extra.noPieces = "after", nil
                Screen(group .. " click", frame, OpenWindows(), extra)
            end, after = function()
                if spec.does == "toggle" then pcall(click, f, "LeftButton")
                elseif spec.undo then pcall(spec.undo, f, token) end
                Places.HideTips()
            end })
        end
    end
end

-- The steps, in order. Each: name; prepare() opens what it needs; ready() is true once it can look (asked again every
-- 0.1 s up to limit seconds); check() looks. When ready() never comes true, timeout() reports why (a Fail by default).
local steps = {}
local function Step(s) steps[#steps + 1] = s end

-- Who is in the party as AllSet's roster has it (B5: a real party or the simulated one; the game itself sees no
-- simulated player)
local function Others()
    local out = {}
    for _, m in ipairs(Session.Roster()) do
        if m.guid ~= Session.myGUID and Players.HasPlayer(m.guid) then out[#out + 1] = m.guid end
    end
    table.sort(out, function(a, b) return (Players.Get(a, "game.name") or a) < (Players.Get(b, "game.name") or b) end)
    return out
end
local function WithAllSet(guid) return Checks.Look(guid) == "installed" end
local function Columns(f)
    local out = {}
    for _, col in ipairs(f.columns) do if col.guid and col.geo then out[#out + 1] = col end end
    return out
end
local function ColumnOf(guid)
    for _, col in ipairs(Columns(Windows.partyPanel)) do if col.guid == guid then return col end end
end
local function NameOf(guid) return guid == Session.myGUID and "you" or Players.Get(guid, "game.name") or guid end
local function Whose(guid) return guid == Session.myGUID and "your" or NameOf(guid) .. "'s" end

-- A party panel column's quest lines, its sections one after the other (sections: these only)
local QUEST_SECTIONS = { "turnedIn", "ready", "open", "noton" }
local LOG_SECTIONS = { "ready", "open" }           -- the quests in that player's log
local function QuestLines(col, sections)
    local out = {}
    if not col.guid then return out end
    for _, sec in ipairs(sections or QUEST_SECTIONS) do
        for _, q in ipairs(col.lines[sec]) do out[#out + 1] = q end
    end
    return out
end

-- A party panel step's prepare(): the party panel open
local function PartyPanelAlone()
    if not Windows.partyPanel:IsShown() then Windows.ShowPartyPanel() end
end
-- A step on the party panel: opened by PartyPanelAlone unless the step says how, looked at once it shows, or once ready
local function PartyStep(s)
    s.prepare = s.prepare or PartyPanelAlone
    s.ready = s.ready or function() return Visible(Windows.partyPanel) end
    s.timeout = s.timeout or function() Report(false, s.name .. ": the party panel didn't open") end
    Step(s)
end

Step({ name = "Badges", check = function()
    -- one on every group member's group frame, inside it, right below its role icon, taking no mouse input
    -- the game's own group frames: a real group only (the simulated party has none, Holger, 9 Dec 2026)
    if not (IsInGroup and IsInGroup()) then
        return Skip(Tests.Simulating() and "Badges: the simulated party has no group frames" or "Badges: not in a group")
    end
    local n, bad, frames = 0, {}, {}
    for guid in Players.EachPlayer() do
        local b = Windows.BadgeFor and Windows.BadgeFor(guid)
        local who = Players.Get(guid, "game.name") or guid
        if not Visible(b) then
            bad[#bad + 1] = ("%s has none"):format(who)
        else
            n = n + 1
            frames[#frames + 1] = b:GetParent()
            local rb, ru = Rect(b), Rect(b:GetParent())
            if not (rb and ru and Inside(rb, ru, 1)) then bad[#bad + 1] = ("%s's sticks out of the frame"):format(who) end
            local role = b:GetParent().roleIcon
            local rr = role and Rect(role)
            if rr and rb and rb[4] > rr[2] + 5.5 then bad[#bad + 1] = ("%s's covers the role icon"):format(who) end
            if b:IsMouseEnabled() or b.mark:IsMouseEnabled() then bad[#bad + 1] = ("%s's takes the mouse"):format(who) end
        end
    end
    Report(#bad == 0, #bad == 0 and ("Badges: on %d group frames, each inside its frame below the role icon, no mouse"):format(n)
        or ("Badges: %s"):format(table.concat(bad, "; ")))
    -- the group frames with their badges, for the CurseForge gallery's badges card
    if frames[1] then Screen("Group frames", table.remove(frames, 1), frames) end
end })

-- Framerate and network (Holger, 7 Dec 2026): what this client reads, so a run tells whether the game gives them (the
-- names, a secret value in combat), the background cap, and how many samples counted or were skipped
Step({ name = "Framerate and network", check = function()
    local r = Performance.PerfReport and Performance.PerfReport()
    if not r then return Skip("Framerate and network: not measured") end
    if not (r.hasFps and r.hasMs) then
        return Report(false, ("Framerate and network: the game has no %s"):format(
            not r.hasFps and (not r.hasMs and "GetFramerate and no GetNetStats" or "GetFramerate") or "GetNetStats"))
    end
    -- each value on its own: "last read 60 fps and 41 ms", "last read 60 fps; network not read yet" (210-alpha self
    -- test, 8 Dec 2026: "60 fps and none yet read last")
    local read, notYet = {}, {}
    if r.fps then read[#read + 1] = ("%d fps"):format(math.floor(r.fps + 0.5)) else notYet[#notYet + 1] = "framerate" end
    if r.ms then read[#read + 1] = ("%d ms"):format(math.floor(r.ms + 0.5)) else notYet[#notYet + 1] = "network" end
    local said = {}
    if read[1] then said[#said + 1] = "last read " .. table.concat(read, " and ") end
    if notYet[1] then said[#said + 1] = table.concat(notYet, " and ") .. " not read yet" end
    local sk = r.skipped
    Report(not (r.secretFps or r.secretMs), ("Framerate and network: %s%s; background cap %s; "
        .. "%d samples in the last 15 min, skipped %d loading, %d AFK, %d secret, %d background"):format(
        table.concat(said, "; "), (r.secretFps or r.secretMs) and ", the last read secret" or "",
        r.cap and (r.cap .. " fps") or "off", r.kept, sk.loading, sk.afk, sk.secret, sk.background))
end })

-- Live values (Holger, 9 Dec 2026: Framerate and Network on his own open panel moved every 30 s): with your own column
-- open, AllSet works the two values out every 2 s, not every 15 s
PartyStep({ name = "Framerate and network live",
    check = function()
        local r = Performance.PerfReport and Performance.PerfReport()
        if not r then return Skip("Framerate and network live: not measured") end
        Report(r.live == true and r.statsEvery == 2, ("Framerate and network live: your column open, updated every %s s%s")
            :format(tostring(r.statsEvery), r.live and "" or " (not live)"))
    end,
    after = function() Windows.HidePartyPanel() end })

Step({ name = "Minimap button", check = function()
    local b = Windows.MinimapButton and Windows.MinimapButton()
    if Session.Setting("minimapHidden") then return Skip("Minimap button: hidden") end
    if not Visible(b) then return Report(false, "Minimap button: not shown") end
    local rb, rm = Rect(b), Rect(Minimap)
    if not (rb and rm) then return Report(false, "Minimap button: no place on screen") end
    local dx, dy = (rb[1] + rb[3] - rm[1] - rm[3]) / 2, (rb[2] + rb[4] - rm[2] - rm[4]) / 2
    local d, radius = math.sqrt(dx * dx + dy * dy), (rm[3] - rm[1]) / 2
    local onEdge = d >= radius - 25 and d <= radius * 1.5 + 25
    Report(onEdge, onEdge and "Minimap button: on the minimap's edge"
        or ("Minimap button: %d px from the minimap's centre, its edge is at %d"):format(d, radius))
    CheckMouse("Minimap button", b)
    Screen("Minimap button", b, { Minimap })
    MouseShots("Minimap button", { b }, b, "own")
end })

-- AllSet's line in the game's add-on menu (Holger, 12 Dec 2026): its hover, "AllSet" and the version, the two clicks.
-- The menu itself is the game's; the step calls what the game calls on entering the line, beside the minimap.
Step({ name = "Add-on menu hover", check = function()
    if not (GameTooltip and Windows.ShowTooltip and Minimap) then return Skip("Add-on menu hover: no tooltip or minimap") end
    Places.HideTips()
    Windows.ShowTooltip(Minimap, "ANCHOR_LEFT")
    local lines = Places.TooltipLines()
    local ok = #lines >= 4 and lines[1].left == "AllSet" and lines[1].right == AllSet.Version
        and lines[3].left == "Left-click" and lines[3].right == "Details"
        and lines[4].left == "Right-click" and lines[4].right == "Dungeons"
    Report(ok, ok and "Add-on menu hover: AllSet and its version, Left-click: Details, Right-click: Dungeons"
        or "Add-on menu hover: the lines are not AllSet, the version and the two clicks")
    Screen("Add-on menu hover", Minimap, { Places.ShownTip() }, { tip = true, place = Minimap })
end, after = function() Places.HideTips() end })

-- The character window: the player opens it. AllSet never shows or hides it itself: the game's own code it runs on
-- show and hide then runs tainted by AllSet and fails on secret values (Holger in game, 4 Dec 2026: ToggleCharacter
-- from here broke the player frame's health text).
Step({ name = "Character window", limit = WAIT_FOR_WINDOW,
    prepare = function()
        if CharacterFrame and not CharacterFrame:IsShown() then
            Tests.Reply("open your character window (C)", { { "run", {
                { "checks", "AllSet's tab on it" }, { "goes on", ("without it in %d s"):format(WAIT_FOR_WINDOW) } } } })
        end
    end,
    ready = function() return not CharacterFrame or CharacterFrame:IsShown() end,
    timeout = function() Skip(("Character window: not opened within %d s"):format(WAIT_FOR_WINDOW)) end,
    check = function()
        if not CharacterFrame then return Skip("Character window: the game has none") end
        -- AllSet's side tab: shown, below the last of the game's side tabs (Forever's are Frames, not Buttons: until
        -- 0.79-alpha this check looked for Buttons and said "0 side tabs found"), touching none of them; with none, on
        -- the window's right edge
        local tab = Windows.CharacterTab and Windows.CharacterTab()
        local tabs = Windows.CharacterSideTabs and Windows.CharacterSideTabs(CharacterFrame) or {}
        local last, rt, rw = tabs[#tabs], Rect(tab), Rect(CharacterFrame)
        if not (Visible(tab) and rt) then
            Report(false, ("Character window: AllSet's side tab not shown (%d side tabs found)"):format(#tabs))
        elseif last then
            local rl = Rect(last)
            local ok = rl and rt[4] <= rl[2] + 1 and math.abs(rt[1] - rl[1]) <= 2
            for _, t in ipairs(tabs) do
                local r = Rect(t)
                if r and Overlap(r, rt, 1) then ok = false end
            end
            Report(ok, ok and ("Character window: AllSet's side tab below the last of %d side tabs"):format(#tabs)
                or ("Character window: AllSet's side tab not below the last of %d side tabs"):format(#tabs))
            -- As big as the tab above it (until 0.96-alpha a 32 px classic tab, smaller than Forever's, Holger, 4 Dec 2026)
            local same = rl and math.abs((rt[3] - rt[1]) - (rl[3] - rl[1])) <= 1 and math.abs((rt[4] - rt[2]) - (rl[4] - rl[2])) <= 1
            local size = rl and ("%d x %d"):format(Round(rl[3] - rl[1]), Round(rl[4] - rl[2])) or "?"
            Report(same, same and ("Character window: AllSet's side tab as big as the game's (%s)"):format(size)
                or ("Character window: AllSet's side tab %d x %d, the game's %s"):format(
                    Round(rt[3] - rt[1]), Round(rt[4] - rt[2]), size))
        else
            local ok = rw and math.abs(rt[1] - rw[3]) <= 2
            Report(ok, ok and "Character window: no side tabs found, AllSet's side tab on the window's right edge"
                or "Character window: no side tabs found, AllSet's side tab not on the window's right edge")
        end
        -- Lit while the Details tab shows: the lit art adds light or is the game's own selected frame, never a
        -- texture laid over the icon (until 0.97-alpha a black square with a yellow edge, Holger's screenshot, 4 Dec 2026)
        if Visible(tab) and rt then
            local lit = tab.GetCheckedTexture and tab:GetCheckedTexture()
            local ok = not (type(lit) == "table" and lit.GetBlendMode and lit:GetBlendMode() ~= "ADD"
                and not (lit.GetAtlas and lit:GetAtlas()))
            Report(ok, ok and "Character window: AllSet's side tab lit keeps its icon visible"
                or "Character window: AllSet's side tab lit covers its icon")
            CheckMouse("Character window, AllSet's side tab", tab)
        end
        Screen("Character window", CharacterFrame)
        run.characterOpen = true
        MouseShots("Character window", { tab }, CharacterFrame, "own")
    end })

Step({ name = "Weapon skills", check = function()
    -- Weapon skills: every class starts with a weapon, so knowing none means the game doesn't know the proficiency
    -- spells AllSet reads (Classic's IDs, AllSet's weapon skills in GameData.lua)
    local me = Session.myGUID
    local row = me and Players.Row(me, "weaponSkills")
    local have, total = Checks.WeaponSkillCounts(Players.Get(me, "game.classFile"), row)
    if not (row and row.known) then
        Report(false, "Weapon skills: the game didn't say which weapons you know")
    elseif not have then
        Skip("Weapon skills: AllSet has no weapon list for your class")
    else
        Report(have > 0, ("Weapon skills: the game says you know %d of your class's %d weapons"):format(have, total)
            .. (have > 0 and "" or ", but every class starts with one"))
    end
end })

-- What the party panel's steps look at is fetched while it is open, some of it only once a hover or a window asks: every
-- player's food, bag and quest lists are asked for first and waited for, up to ON_HOVER_LIMIT seconds, so the steps meet
-- the newest (223-alpha: a check ran with an hour-old bag list) and find quests to point at. Then they run with what came.
local ON_HOVER, ON_HOVER_LIMIT = { "foodList", "bagList", "questList" }, 5
local function ListsMissing()
    local out = {}
    for _, guid in ipairs(Others()) do
        if WithAllSet(guid) then
            for _, item in ipairs(ON_HOVER) do
                if not Players.Row(guid, item) or Players.RowStatus(guid, item) == "pending" then
                    out[#out + 1] = ("%s's %s"):format(NameOf(guid), item)
                end
            end
        end
    end
    return out
end
PartyStep({ name = "Party panel lists", limit = ON_HOVER_LIMIT,
    prepare = function()
        PartyPanelAlone()
        for _, guid in ipairs(Others()) do
            if WithAllSet(guid) then for _, item in ipairs(ON_HOVER) do Network.AskOnDemand(guid, item) end end
        end
    end,
    ready = function() return Visible(Windows.partyPanel) and #ListsMissing() == 0 end,
    timeout = function()
        if not Visible(Windows.partyPanel) then return Report(false, "Party panel lists: the party panel didn't open") end
        local text = ("Party panel lists: not here after %d s: %s"):format(ON_HOVER_LIMIT, List(ListsMissing()))
        -- a real player's AllSet may be busy; the simulated party answers at once
        if run.simulated then Report(false, text) else Skip(text) end
    end,
    check = function()
        local n = 0
        for _, guid in ipairs(Others()) do if WithAllSet(guid) then n = n + 1 end end
        if n == 0 then return Skip("Party panel lists: no party member with AllSet") end
        Report(true, ("Party panel lists: the food, bag and quest lists of %d %s here"):format(n, n == 1 and "player" or "players"))
    end,
    after = function() Windows.HidePartyPanel() end })

-- The 3D figures in the columns: never hidden for a moment while the panel redraws (the game reloads them: a black
-- frame). The panel is redrawn 4 times, 0.3 s apart, and every OnHide of the figures and their parents counted.
local REDRAWS = 4
PartyStep({ name = "3D character", limit = REDRAWS * 0.3 + 2,
    prepare = function()
        PartyPanelAlone()
        local f = Windows.partyPanel
        run.models, run.hides, run.redraws = {}, 0, 0
        for _, col in ipairs(Columns(f)) do
            local m = col.doll.figure
            if Visible(m) then
                run.models[#run.models + 1] = m
                local o = m
                while o and o ~= f do
                    if not run.watched[o] and o.HookScript then
                        -- a hook stays for the session (the game has no way to take one off): it counts only during a run
                        o:HookScript("OnHide", function() if run and run.hides then run.hides = run.hides + 1 end end)
                        run.watched[o] = true
                    end
                    o = o:GetParent()
                end
            end
        end
        for i = 1, REDRAWS do
            C_Timer.After(0.3 * i, function()
                if run and run.redraws and f.Refresh then f.Refresh(); run.redraws = run.redraws + 1 end
            end)
        end
    end,
    ready = function() return Visible(Windows.partyPanel) and (#run.models == 0 or run.redraws >= REDRAWS) end,
    check = function()
        local n, seen = #run.models, 0
        if n == 0 then return Skip("3D character: no column shows a figure (the class crest instead)") end
        for _, m in ipairs(run.models) do if Visible(m) then seen = seen + 1 end end
        local ok = run.hides == 0 and seen == n
        Report(ok, ok and ("3D character: %d in the columns, on screen through %d redraws, never hidden"):format(n, run.redraws)
            or ("3D character: hidden %d times in %d redraws, %d of %d still shown (it flickers)"):format(run.hides,
                run.redraws, seen, n))
    end,
    after = function()
        run.hides = nil
        Windows.HidePartyPanel()
    end })

-- A window opened from your column of the party panel: checked, beside the panel (where neither side has room for it, a
-- party of five on a narrow screen, over its edge but whole on the screen), its screenshot, its hovers and clicks
local function CheckSideWindow(name, f)
    CheckFrame(name, f)
    local p = Windows.partyPanel
    local rf, rp, rs = Rect(f), Rect(p), Rect(UIParent)
    if not (rf and rp and rs) then
        Report(false, name .. ": no place on screen")
    else
        local tabs, gap = (p.tabsW or 0) * p:GetEffectiveScale(), 4 * p:GetEffectiveScale()
        local wide = rf[3] - rf[1] + gap
        local room = rp[1] - rs[1] >= wide or rs[3] - rp[3] - tabs >= wide
        local beside = not Overlap(rf, rp, 1)
        Report(beside or not room, name .. (beside and ": beside the party panel"
            or room and ": over the party panel, with room beside it"
            or ": no room for it on either side of the party panel, over its edge"))
    end
    Screen(name, f, { p })
    CheckMouse(name, f)
    MouseShots(name, { f }, f, "own")
end
-- A click on a value of your column that opens a window (Bags, Unspent talent points), and what closes both again
local function ClickOwn(cell)
    PartyPanelAlone()
    local col = ColumnOf(Session.myGUID)
    local c = col and col[cell]
    if c and c.click then c.click(col.guid) end
end
local function CloseSideWindow(f)
    if Visible(f) then f:Hide() end
    Windows.HidePartyPanel()
end

-- The bag window, as a click on your Bags opens it
Step({ name = "Bag window",
    prepare = function() ClickOwn("bags") end,
    ready = function() return Visible(Windows.bagWindow) end,
    timeout = function() Report(false, "Bag window: didn't open") end,
    check = function() CheckSideWindow("Bag window", Windows.bagWindow) end,
    after = function() CloseSideWindow(Windows.bagWindow) end })

-- Your talent trees as AllSet reads them from the game (the talents row): every tab with talents, no two talents in
-- one place (the tier and column worked out from posX/posY)
local function TalentFaults(row)
    if not (row and row.known and #row.trees > 0) then return "not read from the game" end
    local n = 0
    for _, tree in ipairs(row.trees) do
        if #tree.talents == 0 then return tree.name .. " has no talents" end
        local seen = {}
        for _, t in ipairs(tree.talents) do
            local at = t.tier * 100 + t.col
            if seen[at] then return ("%s: two talents in tier %d, column %d"):format(tree.name, t.tier + 1, t.col + 1) end
            seen[at] = true
            n = n + 1
        end
    end
    return nil, n
end
Step({ name = "Talent trees", check = function()
    local me = Session.myGUID
    local fault, n = TalentFaults(me and Players.Row(me, "talents"))
    Report(not fault, fault and ("Talent trees: " .. fault)
        or ("Talent trees: %d tabs, %d talents read from the game"):format(#Players.Row(me, "talents").trees, n))
end })

-- The talent window, as a click on your Unspent talent points opens it; then, for each other class in the group
-- whose trees are here, whether this client's game has their talents' icons
-- The talents drawn without their icon: the window is up before the game has the icons (in Holger's run of 28 Dec 2026 the
-- screenshot showed question marks). A talent counts as drawn once its button holds the icon the cache has for its spell.
-- Talents with no spell of the game's, or a window with none (a player below the talent level), have nothing to wait for.
local function TalentsWithoutIcon()
    local f = Windows.talentWindow
    local icons = f and f.guid and Players.Get(f.guid, "game.spellIcons")
    local missing = 0
    for _, s in ipairs(f and f.talents or {}) do
        if Visible(s) and s.spellID and not (icons and icons[s.spellID] and s.icon:GetTexture() == icons[s.spellID]) then
            missing = missing + 1
        end
    end
    return missing
end
local TalentWindowCheck
Step({ name = "Talent window", limit = 10,
    prepare = function() ClickOwn("unspent") end,
    ready = function() return Visible(Windows.talentWindow) and TalentsWithoutIcon() == 0 end,
    timeout = function()
        if not Visible(Windows.talentWindow) then return Report(false, "Talent window: didn't open") end
        Report(false, ("Talent window: %d talents still without their icon after 10 s"):format(TalentsWithoutIcon()))
        TalentWindowCheck()                 -- the rest, and the screenshot of what the player would have seen
    end,
    check = function() TalentWindowCheck() end,
    after = function() CloseSideWindow(Windows.talentWindow) end })
function TalentWindowCheck()
    CheckSideWindow("Talent window", Windows.talentWindow)
    local me = Session.myGUID
    local myClass = me and Players.Get(me, "game.classFile")
    local done, any = {}, false
    for guid in Players.EachPlayer() do
        local class = Players.Get(guid, "game.classFile")
        local row = guid ~= me and Players.Row(guid, "talents")
        if class and class ~= myClass and not done[class] and row and row.known and #row.trees > 0 then
            done[class], any = true, true
            Windows.RefreshSpellIcons(guid)
            local icons, have, total = Players.Get(guid, "game.spellIcons"), 0, 0
            for _, tree in ipairs(row.trees) do
                for _, t in ipairs(tree.talents) do
                    total = total + 1
                    if t.spellID and icons and icons[t.spellID] then have = have + 1 end
                end
            end
            Report(have == total, ("Talent icons of another class (%s): %d of %d"):format(class, have, total))
            -- 8 Dec 2026: each tab named in this client's language from its IDs; the owner's word where it can't
            Windows.RefreshTalentNames(guid)
            local names, named = Players.Get(guid, "game.talentNames"), 0
            for _, tree in ipairs(row.trees) do
                if names and tree.groupID and names[tree.groupID] then named = named + 1 end
            end
            -- the simulated party's trees are the tests' (scripts/simulated_party.py): a tree ID this game has no
            -- tabs for can't be named, which says nothing about AllSet (in game, 15 Dec 2026: the druid's 798)
            local get, foreign = C_Traits and C_Traits.GetGroupDisplayInfoByTreeID, nil
            if named == 0 and Tests.Simulating() and get then
                local got, groups = pcall(get, row.trees[1].treeID)
                if not (got and type(groups) == "table" and groups[1]) then foreign = row.trees[1].treeID end
            end
            if foreign then
                Skip(("Talent tabs of another class (%s): the simulated tree %s isn't one this game knows")
                    :format(class, tostring(foreign)))
            else
                Report(named == #row.trees, ("Talent tabs of another class (%s) in this client's language: %d of %d")
                    :format(class, named, #row.trees))
            end
        end
    end
    if not any then Skip("Talent icons of another class: no other class's trees here") end
end

-- The repair hammer (Holger, 9 Dec 2026, refine/condition-and-fit): a worn item's hammer on the paper doll, yours or the
-- first party member's with one (you first), orange below 50% durability, red below the leader's minimum; then that
-- column's header hover, which says Repair All Items. Nobody's gear below 50%: Skipped, the screens not taken.
local function Hammers(col)
    local out = {}
    for _, c in pairs(col.doll.slots) do
        local h = c.hammer
        if Visible(c) and h:GetAlpha() > 0.5 then
            local r, g, b = h.border:GetVertexColor()
            local grade
            for name, colour in pairs(Checks.GRADE_TEXT) do
                if Near({ r, g, b }, colour) then grade = name end
            end
            out[#out + 1] = { slot = c, grade = grade }
        end
    end
    return out
end
-- wornGuid: whose paper doll has a hammer once the columns stand still, by their order, you first
local function FindWorn()
    run.wornGuid, run.wornMet = nil, false
    local cols = {}
    for _, col in ipairs(Columns(Windows.partyPanel)) do
        if col.content then table.insert(cols, col.guid == Session.myGUID and 1 or #cols + 1, col) end
    end
    for _, col in ipairs(cols) do
        if #Hammers(col) > 0 then
            run.wornGuid, run.wornMet = col.guid, true
            return
        end
    end
end
-- A hover step's after(): what it pointed at left, the tooltips hidden, the party panel closed
local function LeaveHovered()
    local f = run.hovered
    run.hovered = nil
    local leave = f and f:GetScript("OnLeave")
    if leave then pcall(leave, f) end
    Places.HideTips()
    Windows.HidePartyPanel()
end
PartyStep({ name = "Repair hammer",
    check = function()
        FindWorn()
        if not run.wornGuid then return Skip("Repair hammer: no item of yours or your party's below 50% durability") end
        local hs, bad = Hammers(ColumnOf(run.wornGuid)), 0
        for _, h in ipairs(hs) do if h.grade ~= "warn" and h.grade ~= "bad" then bad = bad + 1 end end
        Screen("Repair hammer", Windows.partyPanel)
        local whose = Whose(run.wornGuid)
        Report(#hs > 0 and bad == 0, bad == 0 and ("Repair hammer: %d on %s paper doll, each orange or red"):format(#hs, whose)
               or ("Repair hammer: %d of %d on %s paper doll neither orange nor red"):format(bad, #hs, whose))
    end,
    after = function() Windows.HidePartyPanel() end })
-- Points at a column's header; its hover's lines, or nil without one
local function HeaderLines(guid)
    local col = guid and ColumnOf(guid)
    local hov = col and Visible(col.hd.hover) and col.hd.hover
    local enter = hov and hov:GetScript("OnEnter")
    if not (enter and GameTooltip) then return nil end
    Places.HideTips()
    enter(hov)
    run.hovered = hov
    return Places.TipOwnedBy(hov) and Places.TooltipLines(Places.ShownTip()) or nil
end
PartyStep({ name = "Readiness repair line",
    check = function()
        if not run.wornGuid then return Skip("Readiness repair line: no worn item") end
        local line
        for _, ln in ipairs(HeaderLines(run.wornGuid) or {}) do
            local l = Text.PlainText(ln.left or ""):gsub("^%s+", "")
            if l:find("^Repair All Items") then line = l .. (ln.right and ("  " .. Text.PlainText(ln.right)) or "") end
        end
        Screen("Readiness repair line", Windows.partyPanel, { Places.ShownTip() })
        Report(line ~= nil, line and ("Readiness repair line: %s header hover says \"%s\""):format(Whose(run.wornGuid), line)
               or ("Readiness repair line: a hammer on %s paper doll, but no Repair All Items in the header hover")
                   :format(Whose(run.wornGuid)))
    end,
    after = LeaveHovered })

-- Your own column's header hover, in one screenshot with the panel (Holger, 8 Dec 2026: every card's screenshot comes
-- from the self test): the score, then your Hearthstone, your experience and your mail
PartyStep({ name = "Party panel header hover",
    check = function()
        local name = "Party panel, your header's hover"
        local lines = HeaderLines(Session.myGUID)
        if not lines then return Report(false, name .. ": no tooltip") end
        local has, missing = {}, {}
        for _, ln in ipairs(lines) do
            has[(Text.PlainText(ln.left or ""):gsub("^%s+", ""))] = ln.right and Text.PlainText(ln.right) or true
        end
        for _, h in ipairs({ "Hearthstone", "Experience", "Mail" }) do
            if not has[h] then missing[#missing + 1] = "no " .. h end
        end
        Report(#missing == 0, #missing == 0 and name .. ": its Hearthstone, Experience and Mail"
               or ("%s: %s"):format(name, table.concat(missing, ", ")))
        Screen(name, Windows.partyPanel, { Places.ShownTip() }, { tip = true, place = run.hovered })
    end,
    after = LeaveHovered })

-- A party panel step that needs the party's quests drawn: the party panel open with the quest filters off, put back by
-- QuestFiltersBack (Holger's run, 23 Dec 2026: at level 25 the grey filter hid all 39 quests of the simulated party, so
-- the steps that point at a quest or fold a section found none; what a step meets must not depend on the viewer's level)
local function QuestFiltersOff()
    PartyPanelAlone()
    run.filtersOff = run.filtersOff or {}
    for _, id in ipairs(Checks.QUEST_FILTERS) do
        if run.filtersOff[id] == nil and Checks.QuestFilterOn(id) then
            run.filtersOff[id] = true
            Checks.SetQuestFilter(id, false)
        end
    end
    Windows.RefreshPartyPanel()
end
local function QuestFiltersBack()
    for id in pairs(run and run.filtersOff or {}) do Checks.SetQuestFilter(id, true) end
    if run then run.filtersOff = nil end
end

-- The readiness phrase where it shows (Holger, 7 Dec 2026): in the header of a player's column, the same words in their
-- badge's tooltip ("You are ready to go")
local function Phrase(col)
    local header = col.hd.phrase:IsShown() and Plain(col.hd.phrase:GetText() or "") or ""
    if header == "" then return end
    local who = NameOf(col.guid)
    local badge = Checks.BadgeTooltipLines and Checks.BadgeTooltipLines(col.guid)
    badge = badge and badge[1] and Plain(badge[1][1] or "")
    Report(badge == nil or badge == header, badge == nil and ("Readiness phrase, %s: \"%s\" on the column header"):format(who, header)
        or badge == header and ("Readiness phrase, %s: \"%s\" on the column header, the badge tooltip"):format(who, header)
        or ("Readiness phrase, %s: \"%s\" on the column header, the badge tooltip \"%s\""):format(who, header, badge))
end

-- The party panel (left-click on the minimap button, 9 Dec 2026): every player of the party side by side, alone your
-- own column; its hovers and clicks, each place by whose column it is in; closed again once its screenshots are taken
PartyStep({ name = "Party panel",
    timeout = function() Report(false, "Party panel: didn't open") end,
    check = function()
        local f = Windows.partyPanel
        CheckFrame("Party panel", f)
        local n = 0
        for _, col in ipairs(f.columns) do if col.guid and col.hd.name:IsShown() then n = n + 1 end end
        local want = 0
        for _ in Players.EachPlayer() do want = want + 1 end
        want = math.min(want, 5)
        Report(n == want, ("Party panel: %d of the party's %d players in a column"):format(n, want))
        -- the header: one hover per column over the whole of it, from above the name to below the experience bar
        -- (Holger's pick C, 11 Dec 2026); its overlay is compared with the header by the sweep (TooltipChecks.lua)
        local badHead
        for _, col in ipairs(f.columns) do
            if col.guid and col.hd.name:IsShown() then
                local hv, name = col.hd.hover, col.hd.name:GetText() or "?"
                local hr, nr = hv and Rect(hv), Rect(col.hd.name)
                local br = col.hd.track:IsShown() and Rect(col.hd.track)
                -- and, for a player without AllSet, the whisper invite's click over "No AllSet" (16 Dec 2026)
                local inv = col.hd.invite
                if col.head[1] ~= hv or not (hv and hv:IsShown() and hr) then badHead = name .. " has no one header hover"
                elseif inv and inv:IsShown() ~= (Checks.Look(col.guid) == "missing") then
                    badHead = name .. (inv:IsShown() and " has AllSet, but \"No AllSet\" takes a click"
                                       or " has no AllSet, but \"No AllSet\" takes no click")
                elseif nr and not Inside(nr, hr, 1) then badHead = name .. "'s name outside the header hover"
                elseif br and not Inside(br, hr, 1) then badHead = name .. "'s experience bar outside the header hover" end
            end
        end
        Report(badHead == nil, badHead and ("Party panel: " .. badHead)
               or "Party panel: one hover over each column's whole header, its name to its experience bar")
        -- keyed (value change animations, 9 Dec 2026): one column per player, one line per quest in each column
        local cols, twice = {}, nil
        for _, col in ipairs(f.columns) do
            if col.guid then
                if cols[col.guid] then twice = "a player in two columns" end
                cols[col.guid] = true
                local lines = {}
                for _, q in ipairs(QuestLines(col)) do
                    if lines[q.quest] then twice = "a quest twice in one column (turned in and ready, 10 Dec 2026)" end
                    lines[q.quest] = true
                end
            end
        end
        Report(twice == nil, twice and ("Party panel: " .. twice)
               or "Party panel: one column per player, one line per quest in each column")
        -- no key with nothing beside it (Holger, 9 Dec 2026: a character with no quests showed the three quest keys
        -- bare): every quest section of a column with content has its quests or a word ("None", "Checking..." in the
        -- first), Others its cells or the details panel's words ("No class reagent")
        local bare
        for _, col in ipairs(f.columns) do
            if col.guid and col.content then
                local name = col.hd.name:GetText() or "?"
                local first = col.status.ready
                local checking = first:IsShown() and not first.count and first.filtered ~= true
                    and first.text:GetText() ~= "None"                       -- the list on its way
                for _, sec in ipairs(QUEST_SECTIONS) do
                    local word = col.status[sec]
                    local said = word:IsShown() and (word.text:GetText() or "") ~= ""
                    -- Not on has no row (key faded, band 0 high) while no player misses a quest the party is on
                    local shown = sec ~= "noton" or f.notOnShown
                    if shown and #col.lines[sec] == 0 and not said and not checking then bare = name .. "'s " .. sec end
                end
                if #col.others == 0 and not col.otherNone:IsShown() then bare = name .. "'s Others" end
            end
        end
        Report(bare == nil, bare and ("Party panel: nothing beside " .. bare)
               or "Party panel: every quest section and Others says something in each column")
        -- a long name stays inside its column (Holger, 9 Dec 2026: Maelwyn Silverbrook-Featherstone ran into the next
        -- column's portrait): the game wraps a name between its words and at its line breaks, so only a word wider than
        -- the name's width runs past it, unless the name may break inside a word. Each word measured alone in the name's
        -- font: the game's GetStringWidth strings a wrapped text's lines end to end (Holger's run on 265-alpha: it called
        -- "Maelwyn Silverbrook-" and "Featherstone", each inside, too wide)
        local over
        for _, col in ipairs(f.columns) do
            if col.guid and col.hd.name:IsShown() then
                local name = col.hd.name
                local width = (name:GetWidth() or 0) + 1
                if not (name.CanNonSpaceWrap and name:CanNonSpaceWrap()) then
                    for word in Plain(name:GetText() or ""):gmatch("%S+") do
                        if Tests.TextWidth(name, word) > width then
                            over = Plain(name:GetText()):gsub("%-\n", "-"):gsub("\n", " ")
                        end
                    end
                end
            end
        end
        Report(over == nil, over and ("Party panel: the name " .. over .. " runs past its column")
               or "Party panel: every name inside its column")
        -- the columns in the order of the party frames (their Edit Mode Sort By), as the game says it this run
        local last, inOrder, known = -1, true, 0
        for _, col in ipairs(f.columns) do
            local at = col.guid and col.hd.name:IsShown() and Players.Get(col.guid, "game.frameOrder")
            if at then
                known = known + 1
                inOrder = inOrder and at > last
                last = at
            end
        end
        if known > 1 then
            Report(inOrder, inOrder and "Party panel: its columns in the order of the party frames"
                   or "Party panel: its columns not in the order of the party frames")
        end
        Tests.PartyHeaderGround(f, Report)
        -- the headers' lines on one line across the columns, however a name or a zone wraps (Holger, 9 Dec 2026): the
        -- level, the phrase and the experience bar at the same height in every column
        local uneven
        for _, part in ipairs({ "class", "phrase", "track" }) do
            local top
            for _, col in ipairs(f.columns) do
                local o = col.guid and col.hd.name:IsShown() and col.hd[part]
                local r = o and o:IsVisible() and Rect(o)
                if r then
                    if top and math.abs(r[4] - top) > 1 then uneven = part end
                    top = top or r[4]
                end
            end
        end
        Report(uneven == nil, uneven and ("Party panel: the headers' " .. uneven .. " lines not on one line")
               or "Party panel: the headers' level, phrase and experience bar on one line across the columns")
        -- a quest section's key at the top of its band, on its first quest (Holger, 9 Dec 2026)
        local keyOff
        for _, b in ipairs(f.bands) do
            if b.quests then
                local kr = Rect(b.label)
                for _, col in ipairs(f.columns) do
                    local q = col.guid and col.lines[b.id] and col.lines[b.id][1]
                    local qr = q and q:IsVisible() and Rect(q.text)
                    if kr and qr and math.abs(kr[4] - qr[4]) > 3 then keyOff = b.key end
                end
            end
        end
        Report(keyOff == nil, keyOff and ("Party panel: the key " .. keyOff .. " not on its first quest")
               or "Party panel: every quest section's key on its first quest")
        -- every key and every cell in the middle of its row (the tall Talents row too); a quest section's key at its top.
        -- Words by their letters (the 12-unit grid, Holger's pick B, 11 Dec 2026): a text's box sits GRID.drop below the
        -- row's middle, as the letters sit that much above the box's middle; a bar by its box
        local G = f.grid
        local ppu = f:GetEffectiveScale()                    -- screen pixels per unit (Places.ScreenRect's)
        local lift = G.drop * ppu
        local rects, off, checked = {}, {}, 0
        for _, b in ipairs(f.bands) do rects[b] = b.frame:IsVisible() and Rect(b.frame) end
        local function Band(r)
            local mid = (r[2] + r[4]) / 2
            for _, b in ipairs(f.bands) do
                local br = rects[b]
                if b.key and br and mid >= br[2] and mid <= br[4] then return br, b end
            end
        end
        local function Test(what, r, words)
            if not r then return end
            local br, b = Band(r)
            if not br then return end
            checked = checked + 1
            local up = words and lift or 0
            local fault = Tests.CenterFault(r[2] + up, r[4] + up, br[2], br[4])
            if fault then off[#off + 1] = ("%s in %s: %s"):format(what, b.key, fault) end
        end
        for _, b in ipairs(f.bands) do
            if b.key and not b.quests and rects[b] then
                local r = Rect(b.label)
                if r then   -- the key is centred in its own row: its middle is the row's
                    checked = checked + 1
                    local fault = Tests.CenterFault(r[2] + lift, r[4] + lift, rects[b][2], rects[b][4])
                    if fault then off[#off + 1] = ("the key %s: %s"):format(b.key, fault) end
                end
            end
        end
        for _, col in ipairs(f.columns) do
            if col.guid and col.content then
                for _, c in ipairs(col.drawnCells) do
                    if c.IsVisible and c:IsVisible() then
                        local bar = c.bar and c.bar:IsShown()
                        local shown = bar and c.bar or c.text
                        Test(tostring(c.key), shown and shown.IsVisible and shown:IsVisible() and Rect(shown) or nil, not bar)
                    end
                end
            end
        end
        Report(#off == 0, #off == 0 and ("Party panel: every key and cell centred on its row (%d checked)"):format(checked)
               or ("Party panel: off the middle of its row: " .. table.concat(off, "; ")))
        Tests.PartyGrid(f, Report)
        Tests.PartyHeaders(f, Report, "Party panel")
        -- the narrow cells (System, Talents, Food & Drinks, Potions, Durability & Fit) on one line each: the details
        -- panel's long words ("None before level 10") wrapped there and pushed rows down (Holger, 9 Dec 2026, pick A:
        -- short grey words, the full ones in the hover)
        local tall, cells = nil, 0
        for _, col in ipairs(f.columns) do
            if col.guid then
                for _, list in ipairs({ col.fixedCells, col.equip }) do
                    for _, c in ipairs(list) do
                        if c:IsShown() and c.text and c.text:IsShown() and c:GetWidth() < 100 then
                            cells = cells + 1
                            if (c.text:GetStringHeight() or 0) >= 18 then tall = tall or (c.text:GetText() or "") end
                        end
                    end
                end
            end
        end
        Report(tall == nil, tall and ("Party panel: \"%s\" wraps in its narrow cell"):format(tall)
               or ("Party panel: %d narrow cells with words, each on one line"):format(cells))
        Screen("Party panel", f)
        CheckMouse("Party panel", f)
        for _, col in ipairs(Columns(f)) do
            run.met[OwnerOf(col.guid)] = true             -- whose column the screenshot shows
            Phrase(col)
        end
        MouseShots("Party panel", { f }, f, "party")      -- one shot per kind of place, whoever's column
        Queue({ name = "Party panel", check = function() Windows.HidePartyPanel() end })
    end })

-- The whisper invite (Holger, 16 Dec 2026, project files whisper-invite/decision.md): "No AllSet" in the column of a
-- party member without AllSet (alone: Tobin) lights under the pointer, its hover says what a click does, and a click
-- opens your chat box with the whisper asking them to install AllSet (the game's own chat box, through a stand-in on the
-- game seam that notes the text); the chat box is emptied and closed again at once, nothing is ever sent
local function ChatBox()
    local util = rawget(_G, "ChatFrameUtil")
    local get = util and util.GetActiveWindow or rawget(_G, "ChatEdit_GetActiveWindow")
    return get and get() or nil
end
local function CloseChatBox()
    local eb = ChatBox()
    if not eb then return end
    eb:SetText("")
    local util = rawget(_G, "ChatFrameUtil")
    local close = util and util.DeactivateChat or rawget(_G, "ChatEdit_DeactivateChat")
    if close then pcall(close, eb) else eb:ClearFocus() end
end
local function GameOpenChat(text)
    local util = rawget(_G, "ChatFrameUtil")
    local open = util and util.OpenChat or rawget(_G, "ChatFrame_OpenChat")
    if open then open(text) end
end
local function InviteCell(f)
    for _, col in ipairs(f.columns) do
        local inv = col.guid and col.hd.invite
        if inv and inv:IsVisible() and Checks.Look(col.guid) == "missing" then return inv, col.guid end
    end
end
PartyStep({ name = "Whisper invite",
    ready = function() return Visible(Windows.partyPanel) and InviteCell(Windows.partyPanel) ~= nil end,
    limit = 3,
    timeout = function() Skip("Whisper invite: nobody in the party without AllSet") end,
    check = function()
        local f = Windows.partyPanel
        local inv, guid = InviteCell(f)
        local want = Text.WhisperInviteText(guid)
        Places.HideTips()
        inv:GetScript("OnEnter")(inv)
        Report(Places.MouseLight(inv) == "line", "Whisper invite: No AllSet lights under the pointer like a quest line")
        Report(Places.TipOwnedBy(inv) and true or false, "Whisper invite: its hover shows")
        local opened = {}
        Game.SetGameAPI("OpenChat", function(text) opened[#opened + 1] = text; GameOpenChat(text) end)
        local ok, err = pcall(inv:GetScript("OnMouseUp"), inv, "LeftButton")
        Game.SetGameAPI("OpenChat", nil)
        run.inviteOpened = ok and #opened == 1
        Report(ok and #opened == 1 and opened[1] == want and want ~= nil,
               ok and ("Whisper invite: a click opens your chat box with \"%s\""):format(tostring(opened[1]))
               or ("Whisper invite: the click stopped, %s"):format(tostring(err)))
        Screen("Whisper invite", f, { Places.ShownTip() })
    end,
    after = function()
        local inv = InviteCell(Windows.partyPanel)
        if inv then pcall(inv:GetScript("OnLeave"), inv) end
        Places.HideTips()
        Windows.HidePartyPanel()
    end })
-- The game's chat box fills a frame or more after OpenChat, and "/w Name text" may be split into a whisper target and
-- the text: so look a few frames later, at every chat box of the game's, for the invite's text (alone or whole)
local function ChatBoxBody()
    local boxes, seen = {}, {}
    local function Add(eb) if eb and not seen[eb] then seen[eb] = true; boxes[#boxes + 1] = eb end end
    Add(ChatBox())
    for i = 1, tonumber(rawget(_G, "NUM_CHAT_WINDOWS")) or 10 do Add(rawget(_G, "ChatFrame" .. i .. "EditBox")) end
    local bodies = {}
    for _, eb in ipairs(boxes) do
        local text = eb.GetText and eb:GetText() or ""
        if type(text) == "string" and not Secret(text) and text ~= "" then bodies[#bodies + 1] = text end
    end
    return #boxes, table.concat(bodies, " | ")
end
Step({ name = "Whisper invite chat box",
    ready = function()
        if not run.inviteOpened then return true end
        local n, body = ChatBoxBody()
        return n == 0 or body:find(Text.WHISPER_INVITE, 1, true) ~= nil
    end,
    limit = 2,
    timeout = function()
        run.inviteOpened = nil
        local _, body = ChatBoxBody()
        Report(false, ("Whisper invite: the game's chat box holds the text (\"%s\")"):format(body))
        CloseChatBox()
    end,
    check = function()
        if not run.inviteOpened then return end
        run.inviteOpened = nil
        local n = ChatBoxBody()
        if n == 0 then Skip("Whisper invite: no chat box of the game's to look at")
        else Report(true, "Whisper invite: the game's chat box holds the text") end
        CloseChatBox()
    end })

-- Pointing at a quest on the party panel (Holger's pick F, 9 Dec 2026): the quest lit in every column that shows it,
-- every player's stage for it on the Quests category's line, no tooltip; the pointer off, all gone again
local function FirstQuestLine(f)
    for _, col in ipairs(f.columns) do
        for _, q in ipairs(QuestLines(col)) do
            if q:IsVisible() and q.quest then return q end
        end
    end
end
PartyStep({ name = "Party panel quest pointed",
    prepare = QuestFiltersOff,
    check = function()
        local f = Windows.partyPanel
        local q = FirstQuestLine(f)
        run.partyQuestMet = run.partyQuestMet or q ~= nil
        if not q then
            local text = "Party panel quest pointed: no quest in the party, nothing to point at"
            if run.simulated then return Report(false, text) end         -- the simulated party always has some
            return Skip(text)
        end
        Places.HideTips()
        run.pointedWords = Tests.StageWords(f)
        q:GetScript("OnEnter")(q)
        run.pointed = { at = GetTime(), line = q, quest = q.quest }
        Queue({ name = "Party panel quest lit",
            ready = function() return GetTime() - run.pointed.at >= 0.6 and Windows.MotionIdle() end,
            check = function()
                local id = run.pointed.quest
                Report(not (Places.TipOwnedBy(run.pointed.line)),
                       "Party panel quest pointed: no tooltip on a quest line")
                local unlit, offCentre = 0, {}
                for _, col in ipairs(f.columns) do
                    if col.guid and col.hd.name:IsShown() then
                        for _, l in ipairs(QuestLines(col)) do
                            if l.quest == id and l:IsVisible() and not l.pointLight:IsShown() then
                                unlit = unlit + 1
                            elseif l.quest == id and l:IsVisible() then
                                -- the name in the middle of its light (Holger, 10 Dec 2026: "too high")
                                local fault = Tests.LightFault(Rect(l.pointLight), Rect(l.text))
                                if fault then offCentre[#offCentre + 1] = fault end
                                -- and inside its own line's cell: no neighbour's line under it (Holger, 11 Dec 2026)
                                local lr, cr = Rect(l.pointLight), Rect(l)
                                if lr and cr and (lr[4] > cr[4] + 0.5 or lr[2] < cr[2] - 0.5) then
                                    offCentre[#offCentre + 1] = "its light reaches past its line's cell"
                                end
                            end
                        end
                    end
                end
                Report(unlit == 0, unlit == 0 and "Party panel quest pointed: the quest lit in every column"
                       or ("Party panel quest pointed: %d of its lines not lit"):format(unlit))
                ReportFaults("Party panel quest pointed", offCentre, "each name in the middle of its light")
                -- pointing writes nothing (Holger, 10 Dec 2026: each player's stage on the Quests line went)
                local now, said = Tests.StageWords(f), {}
                for _, w in ipairs(Tests.STAGE_WORDS) do
                    if now[w] > run.pointedWords[w] then said[#said + 1] = ("\"%s\""):format(w) end
                end
                Report(#said == 0, #said == 0 and "Party panel quest pointed: no text written"
                       or ("Party panel quest pointed: written on pointing, %s"):format(List(said)))
                -- its own line lit too, in its quest's colour (the pointer's light, Holger, 15 Dec 2026)
                Report(Places.MouseLight(q) == "line", Places.MouseLight(q) == "line"
                       and "Party panel quest pointed: its own line lit in its quest's colour"
                       or "Party panel quest pointed: its own line not lit")
                CheckFrame("Party panel quest pointed", f)
                Screen("Party panel, a quest pointed", f)
                q:GetScript("OnLeave")(q)
            end })
    end,
    after = function()
        local p = run and run.pointed
        if p and p.line and p.line:GetScript("OnLeave") then p.line:GetScript("OnLeave")(p.line) end
        QuestFiltersBack()
        Windows.HidePartyPanel()
    end })

-- The quest panel (11 Dec 2026, refine/quest-panel/task.md): a click on a quest line opens it beside the party panel
-- (4 apart, top edges level, or left of it), the quest lit in every column; your own quest at once with its buttons
-- on; another player's quest "Checking..." and then that player's page, "Text from X's game", the buttons greyed
-- out; a click on the same line closes it
-- A quest line in your column (own), or in another player's for a quest not in your log
local function QuestLineOf(f, own)
    local mine, first, others = {}, nil, {}
    for _, col in ipairs(f.columns) do
        for _, q in ipairs(QuestLines(col, LOG_SECTIONS)) do
            if q:IsVisible() and q.quest then
                if col.guid == Session.myGUID then mine[q.quest], first = true, first or q
                else others[#others + 1] = q end
            end
        end
    end
    if own then return first end
    for _, q in ipairs(others) do if not mine[q.quest] then return q end end
end
local function QuestPanelPlaced(qp, pp)
    local a, b = Rect(qp), Rect(pp)
    if not (a and b) then return "not on screen" end
    -- { left, bottom, right, top } in screen pixels; 4 units apart at the panel's scale (2 until 23 Dec 2026), on the
    -- right beyond the window's side tabs, which stand right of its edge (the game's, 377-alpha: 36 pixels more)
    local gap = 4 * (qp:GetEffectiveScale() or 1)
    local edge = b[3]
    for _, tab in pairs(Windows.WindowTabButtons(pp) or {}) do
        local r = Rect(tab)
        if r then edge = math.max(edge, r[3]) end
    end
    local right, left = math.abs(a[1] - edge - gap) <= 1, math.abs(b[1] - a[3] - gap) <= 1
    local screen = UIParent:GetWidth() * UIParent:GetEffectiveScale()
    if not (right or left) and screen - edge - gap < a[3] - a[1] and b[1] - gap < a[3] - a[1] then
        return nil, "no room beside the party panel, on screen over its edge"
    end
    if not (right or left) then return ("%.0f from the party panel's tabs, not 4"):format(a[1] - edge) end
    if math.abs(a[4] - b[4]) > 1 then return ("top edge %.0f off the party panel's"):format(a[4] - b[4]) end
end
local function QuestLit(f, id)
    local unlit = 0
    for _, col in ipairs(f.columns) do
        for _, l in ipairs(QuestLines(col)) do
            if l.quest == id and l:IsVisible() and not l.selLight:IsShown() then unlit = unlit + 1 end
        end
    end
    return unlit
end
-- No two lines of the sheet overlap (Holger's game, 11 Dec 2026: a wrapped name and the Turned in list wrote over the
-- lines below them), and no line that is not a player's shows a bar or a count; returns what is wrong, or nil
local function QuestLinesFault(qp)
    local rows = {}
    for key, r in pairs(qp.lines.items) do
        if r:IsShown() and (r:GetAlpha() or 1) > 0.05 and qp.lines.state[key] ~= "leaving" then
            local l, b, _, h = r:GetRect()
            if l then rows[#rows + 1] = { key = tostring(key), b = b, t = b + h } end
            if not tostring(key):find("^obj:%d+:") and (r.track:IsShown() or r.count:IsShown()) then
                return ("%s shows a bar or a count"):format(tostring(key))
            end
        end
    end
    for _, r in ipairs(qp.lines.pool) do         -- a line put away (the quest before) draws nothing
        if r:IsShown() or (r.text:GetText() or "") ~= "" then return "a line of the quest before is still drawn" end
    end
    for i = 1, #rows do
        for j = i + 1, #rows do
            local a, c = rows[i], rows[j]
            if math.min(a.t, c.t) - math.max(a.b, c.b) > 2 then
                return ("%s and %s overlap"):format(a.key, c.key)
            end
        end
    end
end
local function QuestButtons(qp, on)
    return qp.abandon:IsEnabled() == on and qp.track:IsEnabled() == on and (on or not qp.share:IsEnabled())
end
PartyStep({ name = "Quest panel",
    prepare = QuestFiltersOff,
    check = function()
        local pp, qp = Windows.partyPanel, Windows.questPanel
        local q, other = QuestLineOf(pp, true), QuestLineOf(pp, false)
        run.questMet, run.questOtherMet = q ~= nil, other ~= nil
        if not (q or other) then return end           -- the screens list says it: "needs a quest in your log"
        -- each screenshot its own step: the window stays as it is until the game has taken it
        if q then
            Queue({ name = "Quest panel, your quest",
                prepare = function() q:GetScript("OnMouseUp")(q, "LeftButton") end,
                ready = function() return Windows.QuestPanelShows() == q.quest and Windows.MotionIdle() end,
                timeout = function() Report(false, "Quest panel: a click on your quest didn't open it") end,
                check = function()
                    local fault, note = QuestPanelPlaced(qp, pp)
                    Report(not fault, ("Quest panel: %s"):format(fault or note or "beside the party panel"))
                    local unlit = QuestLit(pp, q.quest)
                    Report(unlit == 0, unlit == 0 and "Quest panel: the quest lit in every column"
                           or ("Quest panel: %d of its lines not lit"):format(unlit))
                    local m = Windows.QuestPanelModel(q.quest, Windows.PartyPanelPlayers())
                    Report(m.page ~= nil and m.from == nil, "Quest panel: your quest from your own game, at once")
                    Report(QuestButtons(qp, true), "Quest panel: Abandon and Track on for your quest")
                    local lines = QuestLinesFault(qp)
                    Report(not lines, "Quest panel: " .. (lines or "no line over another, bars only on a player's line"))
                    CheckFrame("Quest panel", qp)
                    Screen("Quest panel, your quest", qp, { pp })
                    MouseShots("Quest panel", { qp }, qp, "own")
                end })
        end
        if other then
            Queue({ name = "Quest panel, another's quest", limit = 10,
                prepare = function() other:GetScript("OnMouseUp")(other, "LeftButton") end,
                ready = function()
                    local mo = Windows.QuestPanelModel(other.quest, Windows.PartyPanelPlayers())
                    return Windows.QuestPanelShows() == other.quest and mo.page ~= nil and Windows.MotionIdle()
                end,
                timeout = function()
                    local mo = Windows.QuestPanelModel(other.quest, Windows.PartyPanelPlayers())
                    Report(false, ("Quest panel: no page of quest %d in 10 s (%s)"):format(other.quest, tostring(mo.status)))
                end,
                check = function()
                    local mo = Windows.QuestPanelModel(other.quest, Windows.PartyPanelPlayers())
                    Report(mo.from ~= nil, mo.from and ("Quest panel: text from %s's game"):format(mo.from)
                           or "Quest panel: another player's page says nobody's game")
                    Report(QuestButtons(qp, false), "Quest panel: the buttons greyed out on another's quest")
                    CheckFrame("Quest panel, another's quest", qp)
                    Screen("Quest panel, another's quest", qp, { pp })
                    MouseShots("Quest panel", { qp }, qp, "party")
                end })
        end
        local last = other or q
        Queue({ name = "Quest panel closed",
            prepare = function() last:GetScript("OnMouseUp")(last, "LeftButton") end,
            check = function()
                Report(not Windows.QuestPanelShows(), "Quest panel: a click on the same line closes it")
            end })
    end,
    after = function()
        if Windows.QuestPanelShows() then Windows.questPanel:Hide() end
        QuestFiltersBack()
        Windows.HidePartyPanel()
    end })

-- The quest filter (Holger, 10 Dec 2026, refine/party-quest-filter/task.md; on AllSet's own menu, Menu.lua, since 22 Dec
-- 2026, refine/own-filter-menu/brief.md): the funnel after the word Quests; each line ticked and
-- unticked (the kinds, the dungeons somebody has a quest of, the places, red and grey), the Hidden line's count and
-- list against the quests the columns leave out; the vertical alignment on the game's fonts (the quest keys on their
-- first lines, the lines in the middle of their band, the funnel on the word Quests); the menu opened by a click on
-- the funnel, a line clicked, each fly-out opened by the pointer, every line drawn inside its menu and on the screen; a
-- screenshot with the menu and the Hidden (or Dungeon Quests) fly-out open; the ticks as they were
local function FilterFault(f)
    local guids = {}
    for _, col in ipairs(f.columns) do if col.guid then guids[#guids + 1] = col.guid end end
    local party = Checks.PartyQuests(guids)
    local hidden, n = {}, #party.hidden
    for _, id in ipairs(party.hidden) do hidden[id] = true end
    local state = f.FilterState()
    local want = n == 0 and "No quests hidden" or ("Hidden: %d quest%s"):format(n, n == 1 and "" or "s")
    if state.count ~= want then return ("the menu says \"%s\", the filter hides %d"):format(state.count, n) end
    if #state.hidden ~= math.min(n, 10) + (n > 10 and 1 or 0) then
        return ("%d hidden, %d lines in the menu"):format(n, #state.hidden)
    end
    for _, col in ipairs(f.columns) do
        local row = col.guid and col.content and Players.Row(col.guid, "questList")
        if type(row) == "table" and row.known then
            local drawn = {}
            for _, q in ipairs(QuestLines(col, LOG_SECTIONS)) do drawn[q.quest] = true end
            for _, sec in ipairs(LOG_SECTIONS) do
                for _, q in ipairs(row[sec]) do
                    if hidden[q.id] and drawn[q.id] then return ("quest %d hidden, still in a column"):format(q.id) end
                    if not hidden[q.id] and not drawn[q.id] then return ("quest %d left out, not hidden"):format(q.id) end
                end
            end
        end
    end
end
local function FilterAlignFaults(f)
    local out, s = {}, f.GetEffectiveScale and f:GetEffectiveScale() or 1
    for _, b in ipairs(f.bands) do
        if b.quests and b.frame:IsVisible() and (b.height or 0) > 0 then
            local br, foot = Rect(b.frame), nil
            for _, col in ipairs(f.columns) do
                local lines = col.guid and col.lines[b.id]
                local q = lines and lines[1]
                if q and q:IsVisible() then
                    local fault = Tests.AlignFault(Rect(b.label), Rect(q.text), s)
                    if fault then out[#out + 1] = ("%s's key %s its first quest"):format(b.key, fault) end
                    local last = Rect(lines[#lines])
                    if last and (foot == nil or last[2] < foot) then foot = last[2] end
                end
            end
            local first = Rect(b.label)
            if br and foot and first then
                local above, below = (br[4] - first[4]) / s, (foot - br[2]) / s
                if math.abs(above - below) > 1.01 then
                    out[#out + 1] = ("%s: %.1f above its lines, %.1f below"):format(b.key, above, below)
                end
            end
        end
    end
    local quests
    for _, b in ipairs(f.bands) do if b.id == "quests" then quests = b end end
    local fault = Tests.AlignFault(Rect(f.filter), Rect(quests.label), s)
    if fault then out[#out + 1] = "the funnel " .. fault .. " the word Quests" end
    return out
end
-- What is wrong with the open menu as drawn: a line without words or outside its menu, words in its arrow, a line over the
-- one above, a menu off the screen
local function FilterMenuFaults(menu)
    local out, screen = {}, Rect(UIParent)
    for _, m in ipairs({ menu, menu.fly }) do
        local mr = m:IsVisible() and Rect(m)
        if mr then
            local slack, last = Pixel(), nil
            if screen and (mr[1] < screen[1] - slack or mr[2] < screen[2] - slack or mr[3] > screen[3] + slack
                           or mr[4] > screen[4] + slack) then out[#out + 1] = "a menu off the screen" end
            if #m.lines == 0 then out[#out + 1] = "an empty menu" end
            for _, b in ipairs(m.lines) do
                local words, r, t = b.text:GetText(), Rect(b), Rect(b.text)
                if not (r and t and b:IsVisible() and words and words ~= "") then out[#out + 1] = "a line without words"
                else
                    local edge = b.arrow:IsShown() and Rect(b.arrow)
                    if t[3] > (edge and edge[1] or r[3]) + slack then out[#out + 1] = ("\"%s\" runs too far"):format(words) end
                    if r[1] < mr[1] or r[3] > mr[3] + slack or r[2] < mr[2] - slack or (last and r[4] > last + slack) then
                        out[#out + 1] = ("\"%s\" out of its place"):format(words)
                    end
                    last = r[2]
                end
            end
        end
    end
    return out
end
local function FilterLine(menu, id)
    for _, b in ipairs(menu.lines) do if b.line.id == id then return b end end
end
PartyStep({ name = "Party panel quest filter",
    check = function()
        local f = Windows.partyPanel
        local fb = f.filter
        local guids = {}
        for _, col in ipairs(f.columns) do if col.guid then guids[#guids + 1] = col.guid end end
        local lines = {}
        for _, id in ipairs(Checks.QUEST_FILTERS) do lines[#lines + 1] = id end
        for _, l in ipairs(Checks.PartyQuests(guids).dungeons) do lines[#lines + 1] = l.id end
        local before, wrong = {}, {}
        for _, id in ipairs(lines) do before[id] = Checks.QuestFilterOn(id) end
        local fault = FilterFault(f)
        if fault then wrong[#wrong + 1] = "as ticked: " .. fault end
        for _, id in ipairs(lines) do
            for _ = 1, 2 do
                Checks.SetQuestFilter(id, not Checks.QuestFilterOn(id))
                f.Refresh()
                fault = FilterFault(f)
                if fault then
                    wrong[#wrong + 1] = ("%s %s: %s"):format(id, Checks.QuestFilterOn(id) and "unticked" or "ticked", fault)
                end
            end
        end
        local same = true
        for _, id in ipairs(lines) do if Checks.QuestFilterOn(id) ~= before[id] then same = false end end
        ReportFaults("Party panel quest filter", wrong, "each line ticked and unticked, the Hidden line's count and list "
                     .. "the quests the columns leave out")
        Report(same, "Party panel quest filter: the ticks as they were")
        local menu, bad = f.filterMenu, {}
        Click(fb)
        if not menu:IsVisible() then return Report(false, "Party panel quest filter: a click on the funnel opens no menu") end
        -- a click on Other Quests unticks it, a second ticks it again, the menu stays open
        local was = Checks.QuestFilterOn("other")
        for i = 1, 2 do
            local b = FilterLine(menu, "other")
            Click(b)
            if Checks.QuestFilterOn("other") ~= (was ~= (i == 1)) or not menu:IsVisible() then
                bad[#bad + 1] = "a click on Other Quests"
            end
        end
        local shown = {}
        for _, id in ipairs({ "select", "dungeons", "hidden" }) do
            local b = FilterLine(menu, id)
            if b and b.line.items then
                menu.open = nil                -- each opened at once, as the first one the pointer comes to
                b:GetScript("OnEnter")(b)
                if menu.fly:IsVisible() and menu.open == id then shown[#shown + 1] = b.text:GetText()
                else bad[#bad + 1] = b.text:GetText() .. " opens no fly-out" end
                for _, fault_ in ipairs(FilterMenuFaults(menu)) do bad[#bad + 1] = fault_ end
            end
        end
        ReportFaults("Party panel quest filter", bad, ("the funnel opens the menu, a click ticks a line, the fly-outs of %s, "
                     .. "every line in its place"):format(List(shown)))
        run.filterAt = GetTime()
        Queue({ name = "Party panel quest filter settled",
            ready = function() return GetTime() - run.filterAt >= 0.6 and Windows.MotionIdle() end,
            check = function()
                ReportFaults("Party panel quest filter", FilterAlignFaults(f), "keys on their first quests, lines in the "
                             .. "middle of their bands, the funnel on Quests")
                Screen("Party panel, quest filter", f)
                Click(fb)
                Report(not menu:IsVisible() and not menu.fly:IsVisible(), "Party panel quest filter: the funnel closes the menu")
            end })
    end,
    after = function()
        Windows.partyPanel.filterMenu:Hide()
        Windows.HidePartyPanel()
    end })

-- Quests the filter hides (Holger, 27 Dec 2026, refine/hidden-quests/brief.md): with every line unticked each section says
-- how many it hides ("6 hidden", with the funnel), never "None" while its player has quests in it, and never the other
-- way round; its hover lists them (`agree`), a click opens the filter's menu; then the ticks as they were
local function QuestsOf(guid, sec)                 -- as the panel counts them: a chain's steps of one title and level once
    local row, titles = Players.Row(guid, "questList"), Players.Get(guid, "game.questTitles") or {}
    if not (type(row) == "table" and row.known) then return nil end
    local seen, n = {}, 0
    for _, q in ipairs(row[sec]) do
        local k = (titles[q.id] or q.id) .. ":" .. tostring(q.level)
        if not seen[k] then seen[k] = true; n = n + 1 end
    end
    return n
end
PartyStep({ name = "Party panel hidden quests",
    check = function()
        local f, name = Windows.partyPanel, "Party panel hidden quests"
        local guids = {}
        for _, col in ipairs(f.columns) do if col.guid then guids[#guids + 1] = col.guid end end
        run.hiddenBack = {}
        for _, id in ipairs(Checks.QUEST_FILTERS) do run.hiddenBack[id] = Checks.QuestFilterOn(id) end
        for _, l in ipairs(Checks.PartyQuests(guids).dungeons) do run.hiddenBack[l.id] = Checks.QuestFilterOn(l.id) end
        for id in pairs(run.hiddenBack) do Checks.SetQuestFilter(id, true) end
        f.Refresh()
        run.hiddenAt = GetTime()
        Queue({ name = name .. " settled",
            ready = function() return GetTime() - run.hiddenAt >= 0.8 and Windows.MotionIdle() end,
            check = function()
                f.Refresh()                        -- the lines that faded out are released now, not at the panel's next tick
                -- the redraw starts what the panel held back (a Framerate or Network change waits out its 2 s): the
                -- check comes when that has landed, and starts nothing itself (Holger's run on 402-alpha)
                Queue({ name = name .. " redrawn", ready = function() return Windows.MotionIdle() end, check = function()
                    local off, n, first = {}, 0, nil
                    for _, col in ipairs(f.columns) do
                        for _, sec in ipairs(LOG_SECTIONS) do
                            local want = col.guid and col.content and QuestsOf(col.guid, sec)
                            if want then
                                local w = col.status[sec]
                                local text = w:IsVisible() and w.text:GetText() or ""
                                if text ~= (want > 0 and want .. " hidden" or "None") or w.funnel:IsShown() ~= (want > 0) then
                                    off[#off + 1] = ("%s's %s says \"%s\" for %d"):format(col.name or "?", sec, text, want)
                                end
                                if want > 0 then n = n + 1; first = first or w end
                            end
                        end
                    end
                    Report(#off == 0, #off == 0 and ("%s: %d sections say how many the filter hides"):format(name, n)
                           or ("%s: %s"):format(name, List(off)))
                    CheckFrame(name, f)
                    if not first then return Skip(name .. ": no player has a quest") end
                    run.partyQuestMet = true
                    Screen("Party panel, hidden quests", f)
                    Queue({ name = "Party panel, hidden quests' hover", check = function()
                        Places.HideTips()
                        first:GetScript("OnEnter")(first)
                        if not Places.TipOwnedBy(first) then return Report(false, name .. ": no tooltip") end
                        local faults = {}
                        Tests.TooltipAgreeFaults(Places.mouseListed[first].agree(first), name, faults)
                        Report(#faults == 0, #faults == 0 and name .. ": the hover lists what the panel counts" or List(faults))
                        Screen("Party panel, hidden quests' hover", f, { Places.ShownTip() }, { tip = true, place = first })
                    end, after = function()
                        first:GetScript("OnLeave")(first)
                        Places.HideTips()
                        first:GetScript("OnMouseUp")(first, "LeftButton")
                        Report(f.filterMenu:IsVisible(), name .. ": a click opens the filter's menu")
                        f.filterMenu:Hide()
                    end })
                end })
            end })
    end,
    after = function()
        for id, on in pairs(run.hiddenBack or {}) do Checks.SetQuestFilter(id, on) end
        run.hiddenBack = nil
        Windows.HidePartyPanel()
    end })

-- The party panel's categories folded (Holger, 13 Dec 2026, party-collapse): a click on each category's name folds it;
-- each column's lamps sit on their category's line inside the column, apart, in its middle; the Quests' one lamp (20
-- Dec 2026) the same; a screenshot of the folded panel, one of a lamp's hover (its value's, as the open cell's: `agree`)
-- and one of the Quests lamp's (the details panel's Quest log hover); then every category back as it was
local function FoldFaults(f)
    local out, s = {}, f.GetEffectiveScale and f:GetEffectiveScale() or 1
    local lamps, nums = 0, 0
    for _, col in ipairs(f.columns) do
        if col.guid and col.content then
            local hx = Rect(col.hd.frame)            -- the column's content box: its header's left, 160 wide
            local box = col.geo and col.geo.box or (f.grid and f.grid.box) or 160     -- its column's (PartyLayout.lua)
            local cx = hx and { hx[1], 0, hx[1] + box * s, 0 }
            for cat, lit in pairs(col.lit) do
                local band
                for _, b in ipairs(f.bands) do if b.id == cat then band = b end end
                local br = band and Rect(band.row or band.frame)   -- the header row, where lamps and numbers sit
                local last
                for _, l in ipairs(lit) do
                    local r = l:IsVisible() and Rect(l)
                    if r and br then
                        lamps = lamps + 1
                        if math.abs((r[2] + r[4]) / 2 - (br[2] + br[4]) / 2) / s > 1 then
                            out[#out + 1] = ("%s's %s lamp off its category's middle"):format(col.name or "?", l.lamp)
                        end
                        if cx and (r[1] < cx[1] - 0.5 or r[3] > cx[3] + 0.5) then
                            out[#out + 1] = ("%s's %s lamp outside the column"):format(col.name or "?", l.lamp)
                        end
                        if last and r[1] < last[3] + 2 * s then
                            out[#out + 1] = ("%s's %s lamp on the one before it"):format(col.name or "?", l.lamp)
                        end
                        last = r
                    end
                end
            end
            if col.qlamp and col.qlamp:IsVisible() then nums = nums + 1 end
        end
    end
    return out, lamps, nums
end
PartyStep({ name = "Party panel folded",
    check = function()
        local f = Windows.partyPanel
        run.folds = {}
        for _, b in ipairs(f.bands) do
            local spec = b.toggle and Places.mouseListed[b.toggle]
            if spec and not spec.state(b.toggle) then
                Click(b.toggle)
                run.folds[#run.folds + 1] = b.toggle
            end
        end
        run.foldAt = GetTime()
        Queue({ name = "Party panel folded settled",
            ready = function() return GetTime() - run.foldAt >= 0.8 and Windows.MotionIdle() end,
            check = function()
                local off, lamps, nums = FoldFaults(f)
                Report(#off == 0 and lamps > 0, #off == 0 and lamps > 0
                       and ("Party panel folded: %d lamps and %d Quests lamps on their categories' lines, inside their "
                            .. "columns, apart"):format(lamps, nums)
                       or ("Party panel folded: %s"):format(#off > 0 and List(off) or "no lamp shown"))
                -- the narrow columns' lamps as dotted outlines, seven, five and two (Holger, 23 Dec 2026)
                local bare, short = 0, {}
                for _, col in ipairs(f.columns) do
                    if col.guid and col.geo.skeleton then
                        bare = bare + 1
                        local n = col.questSkel:IsVisible() and 1 or 0
                        for _, list in pairs(col.outlines) do
                            for _, s in ipairs(list) do if s:IsVisible() then n = n + 1 end end
                        end
                        if n ~= 15 then short[#short + 1] = ("%s %d of 15"):format(col.name or "?", n) end
                    end
                end
                if bare > 0 then
                    Report(#short == 0, ("Party panel folded: a narrow column's lamps are dotted outlines%s"):format(
                           #short > 0 and (" (not: " .. table.concat(short, ", ") .. ")") or ""))
                end
                CheckFrame("Party panel folded", f)
                Tests.PartyHeaders(f, Report, "Party panel folded")
                Screen("Party panel, folded", f)
                -- a lamp's hover, then the Quests lamp's: each in a screenshot with the panel
                local lamp, num
                for _, col in ipairs(f.columns) do
                    for _, l in ipairs(col.lamps) do if not lamp and l:IsVisible() and l.tip ~= nil then lamp = l end end
                    if not num and col.qlamp and col.qlamp:IsVisible() and col.qlamp.tip ~= nil then num = col.qlamp end
                end
                for _, it in ipairs({ { lamp, "Party panel, a lamp's hover", "lamp" },
                                      { num, "Party panel, the folded Quests' hover", "Quests lamp" } }) do
                    local c, name, what = it[1], it[2], it[3]
                    Queue({ name = name, check = function()
                        if not (c and Visible(c)) then return Skip(("%s: no %s shown"):format(name, what)) end
                        Places.HideTips()
                        c:GetScript("OnEnter")(c)
                        if not (Places.TipOwnedBy(c)) then
                            return Report(false, ("%s: no tooltip"):format(name))
                        end
                        local faults, spec = {}, Places.mouseListed[c]
                        local n = spec and spec.agree and Tests.TooltipAgreeFaults(spec.agree(c), name, faults) or 0
                        Report(#faults == 0, #faults == 0 and ("%s: %s"):format(name, n > 0
                                   and "it says what the panel draws" or "shown")
                               or List(faults))
                        Screen(name, f, { Places.ShownTip() }, { tip = true, place = c })
                    end, after = function()
                        if c and c:GetScript("OnLeave") then c:GetScript("OnLeave")(c) end
                        Places.HideTips()
                    end })
                end
            end })
    end,
    after = function()
        for _, t in ipairs(run.folds or {}) do Click(t) end
        run.folds = nil
        Windows.HidePartyPanel()
    end })

-- The quest sections (Holger, 23 Dec 2026, quest-sections-fold/ in the project files): each folded by a click on its name:
-- a player's lines gone, a count that is as many as they were (or "None", "-") in the column; a screenshot of the four
-- folded and one of a count's hover (compared with the lines: `agree`); then each section as it was
local function PartsNow(f)
    local was = {}
    for _, b in ipairs(f.bands) do
        if b.part then was[b.part] = Places.mouseListed[b.part].state(b.part) and true or false end
    end
    return was
end
local function PartsBack(was)
    for part, on in pairs(was or {}) do
        if (Places.mouseListed[part].state(part) and true or false) ~= on then Click(part) end
    end
end
PartyStep({ name = "Party panel quest sections",
    prepare = QuestFiltersOff,
    check = function()
        local f = Windows.partyPanel
        run.parts = PartsNow(f)
        for part, on in pairs(run.parts) do if not on then Click(part) end end
        run.partsAt = GetTime()
        Queue({ name = "Party panel quest sections settled",
            ready = function() return GetTime() - run.partsAt >= 0.8 and Windows.MotionIdle() end,
            check = function()
                local off, counts, first = {}, 0, nil
                for _, col in ipairs(f.columns) do
                    if col.guid and col.content then
                        for _, sec in ipairs(QUEST_SECTIONS) do
                            local w, n = col.status[sec], #col.lines[sec]
                            local text = w:IsVisible() and w.text:GetText() or ""
                            for _, q in ipairs(col.lines[sec]) do
                                if q:IsVisible() then off[#off + 1] = ("%s's %s shows a line"):format(col.name or "?", sec); break end
                            end
                            if n > 0 then
                                counts = counts + 1
                                if text ~= n .. (n == 1 and " quest" or " quests") then
                                    off[#off + 1] = ("%s's %s says \"%s\" for %d"):format(col.name or "?", sec, text, n)
                                end
                                first = first or (w.guid and w)
                            end
                        end
                    end
                end
                Report(#off == 0, #off == 0 and ("Party panel quest sections: folded, %d counts as many as the quests"):format(counts)
                       or ("Party panel quest sections: %s"):format(List(off)))
                CheckFrame("Party panel quest sections", f)
                Tests.PartyHeaders(f, Report, "Party panel quest sections")
                Screen("Party panel, quest sections folded", f)
                local name = "Party panel, a folded section's hover"
                Queue({ name = name, check = function()
                    if not (first and Visible(first)) then return Skip(name .. ": no player has a quest") end
                    run.partyQuestMet = true
                    Places.HideTips()
                    first:GetScript("OnEnter")(first)
                    if not Places.TipOwnedBy(first) then return Report(false, name .. ": no tooltip") end
                    local faults = {}
                    Tests.TooltipAgreeFaults(Places.mouseListed[first].agree(first), name, faults)
                    Report(#faults == 0, #faults == 0 and name .. ": it lists what the count counts" or List(faults))
                    Screen(name, f, { Places.ShownTip() }, { tip = true, place = first })
                end, after = function()
                    if first and first:GetScript("OnLeave") then first:GetScript("OnLeave")(first) end
                    Places.HideTips()
                end })
            end })
    end,
    after = function()
        PartsBack(run.parts)
        run.parts = nil
        QuestFiltersBack()
        Windows.HidePartyPanel()
    end })

-- The columns' widths (Holger, 23 Dec 2026, refine/remove-focus-mode/brief.md): the party's size alone gives them, 284
-- wide for one to three players, 219 for four, 175 for five; alone with your portrait in the corner; a header takes no
-- click. A player who is offline or has no AllSet: a column 115 wide with its grey dotted skeleton
local PARTY_WIDTH, PARTY_SLOT = { 284, 284, 284, 219, 175 }, { 37, 37, 37, 28, 22 }
PartyStep({ name = "Party panel widths",
    check = function()
        local f = Windows.partyPanel
        local cols = Columns(f)
        local n = #cols
        local widths, off, clicks = {}, {}, {}
        for _, col in ipairs(cols) do
            widths[#widths + 1] = ("%d"):format(col.geo.w)
            local state = Checks.State(col.guid)
            local bare = state == "offline" or state == "missing"
            -- (one without AllSet, asked again by a check, stays narrow: "Checking..." can be either)
            if state ~= "checking" and (col.geo.w ~= (bare and 115 or PARTY_WIDTH[n])
                                        or col.geo.slot ~= (bare and 14 or PARTY_SLOT[n])) then
                off[#off + 1] = col.name or "?"
            end
            if col.hd.hover.click then clicks[#clicks + 1] = col.name or "?" end
        end
        Report(#off == 0, ("Party panel widths: %d %s, %s wide%s"):format(n, n == 1 and "player" or "players",
               table.concat(widths, ", "), #off > 0 and (" (wrong: " .. table.concat(off, ", ") .. ")") or ""))
        Report(#clicks == 0, #clicks == 0 and "Party panel widths: no header takes a click"
               or ("Party panel widths: a header takes a click (%s)"):format(table.concat(clicks, ", ")))
        Report((f.portraitShown == true) == (n == 1), ("Party panel widths: %s, %s"):format(n == 1 and "alone" or "in a party",
               f.portraitShown and "your portrait in the corner" or "no portrait in the corner"))
    end,
    after = function() Windows.HidePartyPanel() end })
-- The skeleton of the first column whose player is in this state: narrow, dotted outlines, the class medallion and no
-- 3D figure; a screenshot of it. met: the run's flag for what the screen needs
local function SkeletonStep(step, state, who, met, screen)
    PartyStep({ name = step,
        check = function()
            local f = Windows.partyPanel
            local col
            for _, c in ipairs(Columns(f)) do if not col and Checks.State(c.guid) == state then col = c end end
            if not col then return Skip(("%s: no party member %s"):format(step, who)) end
            run[met] = true
            local dotted, cells = 0, 0
            for _, c in ipairs(col.fixedCells) do
                cells = cells + 1
                if c.skel and c.skel:IsVisible() then dotted = dotted + 1 end
            end
            local figure, crest = col.doll.figure:IsShown(), col.doll.crest:IsShown()
            Report(col.geo.w == 115 and dotted == cells and crest and not figure,
                   ("%s: the column %d wide, %d of %d cells as dotted outlines, %s, %s"):format(step, col.geo.w, dotted,
                   cells, crest and "the class medallion" or "no class medallion", figure and "the 3D figure" or "no 3D figure"))
            Screen(screen, f)
        end,
        after = function() Windows.HidePartyPanel() end })
end
SkeletonStep("Party panel offline", "offline", "offline", "offlineMet", "Party panel, an offline player")
SkeletonStep("Party panel without AllSet", "missing", "without AllSet", "missingMet", "Party panel, a player without AllSet")
-- A special bag under its own heading in the party Bags hover and the bag window (20 Dec 2026)
PartyStep({ name = "Party panel special bags",
    check = function()
        local f = Windows.partyPanel
        local cols = Columns(f)
        run.specialAt = 1
        local function Next()
            local col = cols[run.specialAt]
            if not col then return Skip("Party panel special bags: no player with a special bag") end
            local bags = col.bags
            if not (bags and bags:IsVisible() and bags.click) then run.specialAt = run.specialAt + 1; return Next() end
            if not (Windows.bagWindow and Windows.bagWindow:IsShown()) then bags.click(col.guid) end
            Queue({ name = "Party panel special bags open",
                ready = function() return Visible(Windows.bagWindow) end,
                check = function()
                    local heads = {}
                    for _, s in ipairs(Windows.bagWindow.sections or {}) do
                        if s:IsVisible() then heads[#heads + 1] = s:GetText() end
                    end
                    if #heads == 0 then
                        bags.click(col.guid)
                        run.specialAt = run.specialAt + 1
                        return Next()
                    end
                    run.specialMet = true
                    Report(true, ("Party panel special bags: the bag window from a party Bags bar, %s in a section of "
                                  .. "its own"):format(table.concat(heads, ", ")))
                    CheckFrame("Bag window, special bags", Windows.bagWindow)
                    Screen("Bag window, special bags", Windows.bagWindow, { f })
                    -- then the Bags hover, once the bag window's screenshot is taken and it is closed
                    Queue({ name = "Party panel, the Bags hover with special bags", check = function()
                        if Windows.bagWindow:IsShown() then bags.click(col.guid) end
                        Places.HideTips()
                        bags:GetScript("OnEnter")(bags)
                        local found = {}
                        for _, l in ipairs(Places.TooltipLines(Places.ShownTip())) do
                            local left = Text.PlainText(l.left or ""):gsub("^%s+", "")
                            for _, h in ipairs(heads) do if left == h and not l.right then found[#found + 1] = h end end
                        end
                        Report(#found == #heads, ("Party panel special bags: the Bags hover lists %d of %d special "
                                                  .. "bag types under their headings"):format(#found, #heads))
                        Screen("Party panel, the Bags hover with special bags", f, { Places.ShownTip() },
                               { tip = true, place = bags })
                    end, after = function()
                        if bags:GetScript("OnLeave") then bags:GetScript("OnLeave")(bags) end
                        Places.HideTips()
                    end })
                end,
                after = function()
                    if Windows.bagWindow and Windows.bagWindow:IsShown() then bags.click(col.guid) end
                end })
        end
        Next()
    end,
    after = function()
        if Windows.bagWindow and Windows.bagWindow:IsShown() then Windows.bagWindow:Hide() end
        Windows.HidePartyPanel()
    end })

-- The View menu (Holger, 13 Dec 2026, party-corner/ in the project files, variant D): a click on View opens the menu
-- below it; Collapse all folds every category and Expand all opens them again (the setting partyFolded, as each
-- category's own click), the one that would change nothing taking no click; a click on one that does closes the menu
-- (22 Dec 2026), the menu opened again by View for its screenshot and closed by View. A screenshot of the menu open; what was
-- folded before is put back after
local function ViewMenuFaults(f)
    local m, faults = f.viewMenu, {}
    local vr, mr = Rect(f.view), Rect(m)
    if not (vr and mr) then return { "no View button or menu on screen" } end
    if mr[4] > vr[2] + Pixel() then faults[#faults + 1] = "the menu isn't below the View button" end
    local x
    for _, b in ipairs({ m.expand, m.collapse }) do
        local r = Rect(b.label)
        if r then
            if x and math.abs(r[1] - x) > Pixel() then faults[#faults + 1] = "the menu's words don't start in one place" end
            x = x or r[1]
            if r[3] > mr[3] then faults[#faults + 1] = ("\"%s\" runs out of the menu"):format(b.label:GetText() or "?") end
        end
    end
    return faults
end
-- Collapse all, Expand all and a grey line clicked, then the menu open for its screenshot, on the panel f. what: its foldable
-- parts in words; Folded: how many are folded now; allFolded: whether that many is all
local function CheckViewMenu(panel, what, f, Folded, allFolded)
    local name, m = panel .. " View menu", f.viewMenu
    Click(f.view)
    if not m:IsShown() then return Report(false, name .. ": a click on View opens no menu") end
    Click(m.collapse)
    local all, closedA = Folded(), not m:IsShown()
    Click(f.view)
    Click(m.expand)
    local none, closedB = Folded(), not m:IsShown()
    Click(f.view)
    Click(m.expand)                -- grey: nothing changes, the menu stays open
    local still, keptOpen = Folded(), m:IsShown()
    local good = allFolded(all) and none == 0 and still == 0 and closedA and closedB and keptOpen
    Report(good, good
           and ("%s: Collapse all and Expand all fold and open the %s and close the menu"):format(name, what)
           or ("%s: Collapse all left %d folded (closed %s), Expand all %d (closed %s), grey %d (open %s)")
              :format(name, all, tostring(closedA), none, tostring(closedB), still, tostring(keptOpen)))
    run.viewAt = GetTime()
    if not m:IsShown() then Click(f.view) end
    Queue({ name = name .. " settled",
        ready = function() return GetTime() - run.viewAt >= 0.8 and Windows.MotionIdle() end,
        check = function()
            ReportFaults(name, ViewMenuFaults(f), "below the View button, its words in one column inside it")
            CheckFrame(name, m)
            Tests.PartyHeaders(f, Report, name)          -- says nothing of a panel without section headers
            Screen(panel .. ", View menu", f)
            Click(f.view)
            Report(not m:IsShown(), name .. ": a click on View again " .. (m:IsShown() and "leaves it open" or "closes it"))
        end })
end
local function FoldedNow()
    local saved, n = Session.Setting("partyFolded"), 0
    if type(saved) == "table" then for _, on in pairs(saved) do if on then n = n + 1 end end end
    return n
end
PartyStep({ name = "Party panel View menu",
    check = function()
        local f = Windows.partyPanel
        run.viewWas = { bands = {}, parts = PartsNow(f) }    -- (Expand all opens the quest sections too)
        for _, b in ipairs(f.bands) do
            local spec = b.toggle and Places.mouseListed[b.toggle]
            if spec then run.viewWas.bands[b.toggle] = spec.state(b.toggle) and true or false end
        end
        CheckViewMenu("Party panel", "categories", f, FoldedNow, function(n) return n == 4 end)
    end,
    after = function()
        local was = run and run.viewWas
        if was then                    -- each category folded or open as before
            for t, on in pairs(was.bands) do
                if (Places.mouseListed[t].state(t) and true or false) ~= on then Click(t) end
            end
            PartsBack(was.parts)
            run.viewWas = nil
        end
        Windows.partyPanel.viewMenu:Hide()
        Windows.HidePartyPanel()
    end })

-- The party panel's header on the window's bright ground and its rows on the darker inset (Holger, 9 Dec 2026: the
-- ground ended above the Hearthstone and the experience bar, and the title was under the window's border art): every
-- part of every column's header above the inset's top, the View button on the title bar at its right end (Holger, 20
-- Dec 2026, View B: on the close button's middle, left of it; in the middle of the bright ground until then), the
-- title "Party" above the border
function Tests.PartyHeaderGround(f, report)
    local inset = f.window and f.Inset
    local fr, ir = Rect(f), inset and Rect(inset)
    if not (fr and ir) then return end                 -- no template window (the game always has one): nothing to check
    local s = f.GetEffectiveScale and f:GetEffectiveScale() or 1
    local insetTop, low, lowName = ir[4], nil, nil
    local PARTS = { "name", "class", "phrase", "zone", "barEdge", "track" }
    for _, col in ipairs(f.columns) do
        if col.guid and col.hd and col.hd.name:IsShown() then
            for _, k in ipairs(PARTS) do
                local r = col.hd[k]
                local rr = r and r.IsVisible and r:IsVisible() and Rect(r)
                if rr and (low == nil or rr[2] < low) then low, lowName = rr[2], k end
            end
        end
    end
    local above = low ~= nil and low >= insetTop - Pixel()   -- a pixel the game snaps an edge by
    report(above, above and "Party panel: every header on the bright ground, above the inset"
           or ("Party panel: a header's %s on the inset, %.1f below its top"):format(lowName or "?",
                                                                                    (insetTop - (low or insetTop)) / s))
    -- the experience bar 10 tall, its frame on the inset's top (Holger's pick A at 10, 15 Dec 2026: 6 tall until then)
    local bar
    for _, col in ipairs(f.columns) do
        local e = col.guid and col.hd and col.hd.barEdge
        local er = e and e:IsVisible() and Rect(e)
        if er and not bar then bar = { (er[4] - er[2]) / s, (er[2] - insetTop) / s } end
    end
    if bar then
        local ok = math.abs(bar[1] - 10) <= 1 and math.abs(bar[2]) <= 1
        report(ok, ("Party panel: the experience bar %.1f tall, its lowest pixel %.1f from the inset's top")
               :format(bar[1], bar[2]))
    end
    -- the View button on the close button's middle (it rises above the window's top with it), left of the close
    -- button; off: how far its middle is from the close button's
    local dr, cr, wr = f.view and Rect(f.view), f.close and Rect(f.close), Rect(f)
    if dr and cr and wr then
        local off = ((dr[2] + dr[4]) / 2 - (cr[2] + cr[4]) / 2) / s
        local ok = math.abs(off) <= 1 and dr[3] <= cr[1] + Pixel()
        report(ok, ("Party panel: the View button %s the title bar, before the close button (%.1f off)")
               :format(ok and "on" or "not on", off))
    end
    local over = f.NineSlice and f.titleLayer and f.titleLayer:GetFrameLevel() > f.NineSlice:GetFrameLevel()
    report(over and f.title:IsVisible() and true or false,
           over and "Party panel: its title above the window's border art"
           or "Party panel: its title under the window's border art")
end

-- The party panel's section headers on the real frames, in screen pixels (Holger's S6, 15 Dec 2026, section-headers/
-- in the project files): every key and every section name starting on one x (the fold's keyX, 23, within 1 px); each
-- header's rule a whole number of the screen's pixels high (PixelUtil's factor), at most one unit rounded up (never
-- blurred over two), on its header row's foot, from the keys' edge (10) to as far in from the body's right, and shown
-- folded or open; each header row 8 below
-- its band's top (Basics' on it, the inset's top), so a header never moves when its section folds or opens
function Tests.PartyHeaders(f, report, name)
    local F, br = f.fold, f.body and Rect(f.body)
    if not (F and br) then return end
    local s = f.GetEffectiveScale and f:GetEffectiveScale() or 1
    local off, n, heads = {}, 0, 0
    local x0 = br[1] + F.keyX * s
    for _, b in ipairs(f.bands) do
        local l = b.label and b.label:IsVisible() and Rect(b.label)
        if l and (b.key or b.cat) then
            n = n + 1
            if math.abs(l[1] - x0) > 1 then off[#off + 1] = ("%s starts at %.1f"):format(b.id, (l[1] - br[1]) / s) end
        end
        local r, row, band = b.rule and Rect(b.rule), b.row and Rect(b.row), b.cat and b.frame:IsVisible() and Rect(b.frame)
        if b.cat and not (r and row and band and b.rule:IsVisible()) then
            off[#off + 1] = b.id .. "'s rule not shown"
        elseif b.cat then
            heads = heads + 1
            -- in the screen's own pixels (PixelUtil's factor: the screen rect's units per pixel), not the rect's units
            -- (Holger's run on 313-alpha, 15 Dec 2026: a rule 2 pixels high at 1.86 pixels a unit read "0.69 px")
            local px = PixelUtil and PixelUtil.GetPixelToUIUnitFactor and PixelUtil.GetPixelToUIUnitFactor() or 1
            local h = (r[4] - r[2]) / px
            if h < 1 or h > math.ceil(s / px - 0.01) + 0.01 or math.abs(h - math.floor(h + 0.5)) > 0.01 then
                off[#off + 1] = ("%s's rule %.2f px high"):format(b.id, h)
            end
            if math.abs(r[2] - row[2]) > 1 then off[#off + 1] = b.id .. "'s rule off its row's foot" end
            local l0, r0 = (r[1] - br[1]) / s, (br[3] - r[3]) / s
            if math.abs(l0 - 10) > 1 / s or math.abs(r0 - 10) > 1 / s then
                off[#off + 1] = ("%s's rule from %.1f to %.1f in from the right"):format(b.id, l0, r0)
            end
            if math.abs((band[4] - row[4]) / s - (b.above or F.above)) > 1 / s then
                off[#off + 1] = ("%s's header not %d down"):format(b.id, b.above or F.above)
            end
        end
    end
    report(#off == 0 and heads == 4, #off == 0 and heads == 4
           and ("%s: %d keys and section names on one x, 4 rules from 10 to 10 in on their rows' feet"):format(name, n)
           or ("%s: headers off: %s"):format(name, #off > 0 and table.concat(off, "; ") or (heads .. " rules")))
end

-- The party panel's grid on the real frames, in screen pixels (Holger's pick B, 11 Dec 2026, the 11 Dec design review's
-- findings 2, 3, 7, 8 and todo T1): every band's top and height a whole number of 12-unit steps from System's top and
-- every row's middle on the half step, so the steps between rows are equal (within 1 px); every cell inside its
-- column's content box (0 to 160 units; since 20 Dec 2026 each column's own, col.geo, PartyLayout.lua), its left edge on
-- one of its thirds or halves (0, 55, 84 or 110 in a box of 160) (an icon in its bar's words since 15 Dec
-- 2026, calm-party-rows I2, inside the bar: its bar's rect), its bar 16 high; and the words'
-- drop measured on the game's font: its box as much taller than its letters' size below as above, GRID.drop each side
function Tests.PartyGrid(f, report)
    local G, br = f.grid, f.body and Rect(f.body)
    if not (G and br) then return end
    local s = f.GetEffectiveScale and f:GetEffectiveScale() or 1
    local sys, off = nil, {}
    for _, b in ipairs(f.bands) do
        if b.id == "system" then sys = b.frame:IsVisible() and Rect(b.frame) end
    end
    if not sys then return end
    local function OnBeat(px, step) return math.abs(px - math.floor(px / step + 0.5) * step) <= 1 end
    local bands = 0
    for _, b in ipairs(f.bands) do
        local r = not b.head and (b.height or 0) > 0 and b.frame:IsVisible() and Rect(b.frame)
        if r and sys[4] - r[4] < -1 then r = nil end   -- above System, where the grid starts: Basics' header
        if r then
            bands = bands + 1
            local top, h = sys[4] - r[4], r[4] - r[2]
            if not OnBeat(top, G.unit * s) then off[#off + 1] = ("%s's top %.1f units below System"):format(b.id, top / s) end
            if not OnBeat(h, G.unit * s) then off[#off + 1] = ("%s %.1f units tall"):format(b.id, h / s) end
            if b.key and not b.quests and not OnBeat(sys[4] - (r[2] + r[4]) / 2, G.unit / 2 * s) then
                off[#off + 1] = ("%s's middle off the beat"):format(b.id)
            end
        end
    end
    report(#off == 0, #off == 0 and ("Party panel: %d rows on the 12-unit grid, their middles equal steps apart"):format(bands)
           or ("Party panel: off the 12-unit grid: " .. table.concat(off, "; ")))
    off = {}
    local left, cells, colBox = { 0, 55, 84, 110 }, 0, G.box
    local function In(what, o, x0)
        local r = o and o.IsVisible and o:IsVisible() and Rect(o)
        local rr = r
        if not r then return end
        local ir = o.icon and o.icon:IsVisible() and Rect(o.icon)
        if ir and (ir[1] < r[1] - 1 / s or ir[3] > r[3] + 1 / s) then
            off[#off + 1] = ("%s's icon outside its bar"):format(what)
        end
        cells = cells + 1
        local l, e = (r[1] - x0) / s, (rr[3] - x0) / s
        local on = false
        for _, x in ipairs(left) do if math.abs(l - x) <= 1 / s then on = true end end
        if not on then off[#off + 1] = ("%s starts at %.1f"):format(what, l) end
        if e > colBox + 1 / s then off[#off + 1] = ("%s ends at %.1f"):format(what, e) end
    end
    for _, col in ipairs(f.columns) do
        if col.guid and col.content and col.drawX then
            local g = col.geo
            if g then colBox, left = g.box, { g.thirds[1], g.thirds[2], g.thirds[3], g.halves[2] } end
            local x0 = br[1] + col.drawX * s
            for _, c in ipairs(col.drawnCells) do In(tostring(c.key), c, x0) end
            for _, q in ipairs(QuestLines(col)) do In("a quest line", q, x0) end
            In("the experience bar", col.hd.barEdge, x0)
        end
    end
    report(#off == 0, #off == 0 and ("Party panel: %d cells inside their columns' boxes, on their thirds and halves"):format(cells)
           or ("Party panel: off the columns' grid: " .. table.concat(off, "; ")))
    -- measured on a key the panel itself draws, shown and placed, in the font it uses (Holger's run on 290-alpha: a
    -- hidden probe string "Ag" in GameFontHighlightSmall gave a box of 10.2 for 10-unit letters, which isn't how the panel's
    -- own texts are laid out): the first one-line key of a shown band
    local size, box
    for _, b in ipairs(f.bands) do
        local fs = b.key and b.label and b.label:IsVisible() and b.label
        if fs then
            local _, sz = fs:GetFont()
            local h = fs:GetStringHeight() or 0
            if sz and sz > 0 and h > 0 and h < 1.5 * sz then size, box = sz, h; break end
        end
    end
    if not size then
        local m = Tests.gridMeasure or UIParent:CreateFontString(nil, "BACKGROUND", "GameFontHighlightSmall")
        Tests.gridMeasure = m
        m:Hide()
        m:SetText("Ag")
        local _, sz = m:GetFont()
        size, box = sz, m:GetStringHeight() or 0
    end
    -- the game's own box for a 12-unit font is 11.8 high (Holger's run on 291-alpha: -0.1 each side), the fake client's
    -- 12 for 10 (1 each side, the grid's drop): the real one has no leading to read the drop from, so what is checked
    -- is the box neither shorter than the letters (by more than a rounding of 0.5) nor taller than the drop's room
    local lead = size and (box - size) / 2
    local fits = lead ~= nil and lead >= -0.5 and lead <= G.drop + 0.5
    report(fits,
           ("Party panel: the words' box %s the font (%.1f for %s-unit letters, %.1f each side; the grid's drop %d, give or take 0.5)")
           :format(fits and "fits" or "doesn't fit", box, tostring(size), lead or 0, G.drop))
    -- the paper doll on the columns' edges (Holger's pick A, 15 Dec 2026): the left slots start at 0 and the right
    -- slots end at 160, under the Durability icon and the Fit bar's end; the weapon row centred on 80
    off = {}
    local slots = 0
    for _, col in ipairs(f.columns) do
        local d = col.guid and col.content and col.drawX and col.doll
        if d and d:IsVisible() then
            local x0, bottom = br[1] + col.drawX * s, {}
            local cb = col.geo and col.geo.box or G.box             -- the column's own box (PartyLayout.lua)
            for _, c in pairs(d.slots) do
                local r = Rect(c)
                slots = slots + 1
                local l, e = (r[1] - x0) / s, (r[3] - x0) / s
                local name = (col.name or "a player") .. "'s slot " .. tostring(c.slot)
                if c.side == "left" and math.abs(l) > 1 / s then off[#off + 1] = ("%s starts at %.1f"):format(name, l) end
                if c.side == "right" and math.abs(e - cb) > 1 / s then
                    off[#off + 1] = ("%s ends at %.1f"):format(name, e)
                end
                if c.side == "bottom" then bottom[#bottom + 1] = { l, e } end
            end
            if #bottom > 0 then
                local lo, hi = math.huge, -math.huge
                for _, b in ipairs(bottom) do lo, hi = math.min(lo, b[1]), math.max(hi, b[2]) end
                local mid = (lo + hi) / 2
                if math.abs(mid - cb / 2) > 1 / s then
                    off[#off + 1] = ("%s's weapons centred on %.1f"):format(col.name or "a player", mid)
                end
            end
        end
    end
    if slots > 0 then
        report(#off == 0, #off == 0
               and ("Party panel: %d paper doll slots on their columns' edges, the weapons on their middles"):format(slots)
               or ("Party panel: the paper doll off the columns' edges: " .. table.concat(off, "; ")))
    end
end

-- The party panel moving (value change animations, 9 Dec 2026, PR 3 of 4): a real change on a real panel, through the
-- same code as any other: "Collapse all" (in the View menu, "Expand all" when every category is folded) folds or opens the
-- categories, put back after. A screenshot mid-way,
-- one settled; the frames it took, and the longest of them, as a probe (how it feels at a real framerate is the
-- player's to see). Every other screenshot waits until nothing moves.
local motionFrames = CreateFrame("Frame")
local function ClickFold(f, expand)
    local item = f.viewMenu and (expand and f.viewMenu.expand or f.viewMenu.collapse)
    local click = item and item:GetScript("OnClick")
    if click then click(item, "LeftButton") end
    return click ~= nil
end
PartyStep({ name = "Party panel motion",
    check = function()
        local f = Windows.partyPanel
        local folded = FoldedNow()
        run.motion = { frames = 0, longest = 0, expand = folded == 4, parts = PartsNow(f) }
        if not ClickFold(f, run.motion.expand) then
            return Report(false, "Party panel motion: no Collapse all or Expand all in the View menu to click")
        end
        run.motion.at = GetTime()
        motionFrames:SetScript("OnUpdate", function(_, elapsed)
            local m = run and run.motion
            if not m or Windows.MotionIdle() then motionFrames:SetScript("OnUpdate", nil); return end
            m.frames = m.frames + 1
            if elapsed > m.longest then m.longest = elapsed end
        end)
        Report(not Windows.MotionIdle(), Windows.MotionIdle()
               and "Party panel motion: the categories folded or opened, but nothing moves"
               or "Party panel motion: the categories fold or open, the panel moves")
        Queue({ name = "Party panel moving", moving = true,
            ready = function() return GetTime() - run.motion.at >= 0.15 end,
            check = function()
                Report(not Windows.MotionIdle(), Windows.MotionIdle()
                       and "Party panel moving: landed before its screenshot (the screenshot shows it settled)"
                       or "Party panel moving: its screenshot taken mid-way")
                Screen("Party panel moving", Windows.partyPanel)
            end })
        Queue({ name = "Party panel settled",
            ready = function() return Windows.MotionIdle() end,
            check = function()
                local m = run.motion
                CheckFrame("Party panel settled", Windows.partyPanel)
                -- landed where the setting says: nothing left half dimmed
                local half = 0
                for _, col in ipairs(Windows.partyPanel.columns) do
                    for _, c in ipairs(col.fixedCells or {}) do
                        local a = c:IsShown() and c:GetAlpha()
                        if a and not Secret(a) and a > 0.31 and a < 0.99 then half = half + 1 end
                    end
                end
                Report(half == 0, half == 0 and "Party panel settled: every cell at its alpha, none half way"
                       or ("Party panel settled: %d cells half way"):format(half))
                Report(true, ("Party panel motion: %d frames moving, the longest %d ms"):format(m.frames,
                       Round(m.longest * 1000)))
                Screen("Party panel settled", Windows.partyPanel)
            end })
    end,
    after = function()
        motionFrames:SetScript("OnUpdate", nil)
        if run and run.motion and run.motion.at then
            ClickFold(Windows.partyPanel, not run.motion.expand)
            PartsBack(run.motion.parts)
        end
        Windows.HidePartyPanel()
    end })

-- The simulated party moving (refine/simulate-group, Holger, 9 Dec 2026): alone, the recording one change forward while
-- the party panel is open; the change comes in as a real player's would (F message, rows), the panel moves and lands
Step({ name = "Simulated party moving", limit = 5, moving = true,
    prepare = function()
        if not Tests.Simulating() then return end
        PartyPanelAlone()
        run.simStep = { at = GetTime(), who = Tests.SimulationStep() or {} }
    end,
    ready = function()
        if not Tests.Simulating() then return true end
        Windows.RefreshPartyPanel()             -- what the panel's own twice-a-second look does, asked at once
        return Visible(Windows.partyPanel) and not Windows.MotionIdle()
    end,
    timeout = function()
        Report(false, ("Simulated party moving: %s changed, but the party panel didn't move"):format(
            List(run.simStep and run.simStep.who or {})))
    end,
    check = function()
        if not Tests.Simulating() then return end         -- a real group: nothing simulated to look at
        Report(true, ("Simulated party moving: %s changed, the party panel moves"):format(List(run.simStep.who)))
        Queue({ name = "Simulated party settled",
            ready = function() return Windows.MotionIdle() end,
            check = function() CheckFrame("Simulated party settled", Windows.partyPanel) end })
    end,
    after = function() Windows.HidePartyPanel() end })

-- The simulated party's names (refine/simulate-group): every item, spell, quest and map the recording names, as the
-- real game names them in this client's language (the tests' fake client names them all); asked for once, then
-- waited for up to 5 s
local function SimulatedNames()
    local ids, missing = Tests.SIMULATED_PARTY.ids, {}
    local function Want(kind, id, name)
        if name == nil or name == "" or Secret(name) then missing[#missing + 1] = kind .. " " .. id end
    end
    for _, id in ipairs(ids.items) do Want("item", id, C_Item.GetItemInfo(id)) end
    for _, id in ipairs(ids.spells) do Want("spell", id, C_Spell.GetSpellName(id)) end
    for _, id in ipairs(ids.quests) do Want("quest", id, C_QuestLog.GetTitleForQuestID(id)) end
    for _, id in ipairs(ids.maps) do
        local info = C_Map.GetMapInfo(id)
        Want("map", id, info and info.name)
    end
    return missing, #ids.items + #ids.spells + #ids.quests + #ids.maps
end
Step({ name = "Simulated party's names", limit = 5,
    prepare = function()
        if not Tests.Simulating() then return end
        local ids = Tests.SIMULATED_PARTY.ids
        for _, id in ipairs(ids.items) do C_Item.RequestLoadItemDataByID(id) end
        for _, id in ipairs(ids.spells) do C_Spell.RequestLoadSpellData(id) end
        for _, id in ipairs(ids.quests) do C_QuestLog.RequestLoadQuestByID(id) end
    end,
    ready = function() return not Tests.Simulating() or #SimulatedNames() == 0 end,
    timeout = function()
        local missing = SimulatedNames()
        Report(false, ("Simulated party's names: the game names none of %s"):format(List(missing)))
    end,
    check = function()
        if not Tests.Simulating() then return end
        local _, all = SimulatedNames()
        Report(true, ("Simulated party's names: the game names all %d items, spells, quests and maps"):format(all))
    end })

-- One quest in three states on the simulated party (Holger, 12 Dec 2026): The Defias Brotherhood [18] (135) ready to
-- turn in for Aldric, in Brakka's log, not started by Maelwyn, on the party panel's lines and in the quest panel's list;
-- the quest filters off for the step (a grey quest for a high level viewer is hidden) and put back after
local THREE_QUEST, THREE_STATES = 135, { "ready", "", "open" }     -- Aldric, Maelwyn, Brakka
local function ThreeStatesFault()
    local f, sections = Windows.partyPanel, {}
    for _, col in ipairs(f.columns) do
        if col.guid then
            local found = {}
            for _, sec in ipairs({ "turnedIn", "ready", "open" }) do
                for _, q in ipairs(col.lines[sec]) do if q.quest == THREE_QUEST and q:IsShown() then found[#found + 1] = sec end end
            end
            sections[col.guid] = table.concat(found, ",")
        end
    end
    local wrong = {}
    for i, want in ipairs(THREE_STATES) do
        local p = Tests.SIMULATED_PARTY.players[i]
        if sections[p.guid] ~= want then
            wrong[#wrong + 1] = ("%s %s"):format(p.display, sections[p.guid] == "" and "without it"
                or ("in " .. tostring(sections[p.guid])))
        end
    end
    if #wrong > 0 then return ("the party panel draws %s"):format(List(wrong)) end
    local states = {}
    for _, e in ipairs(Windows.QuestPanelModel(THREE_QUEST, Windows.PartyPanelPlayers()).states) do
        states[#states + 1] = Plain(e.text)
    end
    local maelwyn = Tests.SIMULATED_PARTY.players[2].display
    for _, t in ipairs(states) do if t:find(maelwyn, 1, true) and t:find(":", 1, true) then return nil end end
    return ("the quest panel doesn't list %s (%s)"):format(maelwyn, table.concat(states, "; "))
end
Step({ name = "Simulated party's quest", limit = 5,
    prepare = function()
        if not Tests.Simulating() then return end
        run.filtersWere = {}
        local ids = { "d:deadmines" }              -- The Defias Brotherhood is a Deadmines quest
        for _, id in ipairs(Checks.QUEST_FILTERS) do ids[#ids + 1] = id end
        for _, id in ipairs(ids) do
            run.filtersWere[id] = Checks.QuestFilterOn(id)
            Checks.SetQuestFilter(id, false)
        end
        if not Windows.partyPanel:IsShown() then Windows.ShowPartyPanel() end
        Windows.RefreshPartyPanel()
    end,
    ready = function() return not Tests.Simulating() or (Visible(Windows.partyPanel) and ThreeStatesFault() == nil) end,
    timeout = function() Report(false, ("Simulated party's quest: %s"):format(ThreeStatesFault() or "?")) end,
    check = function()
        if not Tests.Simulating() then return end
        Report(true, "Simulated party's quest: The Defias Brotherhood ready for Aldric, in Brakka's log, Maelwyn not on it")
    end,
    after = function()
        for id, on in pairs(run.filtersWere or {}) do Checks.SetQuestFilter(id, on) end
        run.filtersWere = nil
        Windows.HidePartyPanel()
    end })

-- The changelog window (/allset changelog): opened for a moment, left as it was
-- The AllSet window's Dungeons tab (/allset dungeons, 20 Dec 2026; one window with the Details tab, its side tabs): the
-- header's count, the faction's dungeons in level bands, each with a readiness bar, the click that selects one, and the side
-- panel with its details (agreed with its tile, TooltipChecks.lua, Tests.DungeonSideFaults); then a boss open in the
-- boss window, a quest open in the quest panel, a band folded (its lamps), and
-- the Party side tab, which opens the party panel in the window's place; closed again once its screenshots are taken
-- The simulated party's Hunter is at the maximum level (the Details tab's maximum-level experience bar), and with a player
-- at 60 beside the others at about 20 no dungeon has an enemy that gives anybody experience: in Holger's run of 28 Dec 2026
-- the tab said "ready for 0 of 36 dungeons" with every tile dim, no picture for the CurseForge page. So the Dungeons steps run
-- with the simulated party held at the others' level (SIMULATED_LEVEL), and the step after them puts every level back.
-- A real group is shown as it is.
local SIMULATED_LEVEL = 20
local function SimulatedLevelsAbove()
    local out = {}
    for _, guid in ipairs(Others()) do
        local level = tonumber(Players.Get(guid, "game.level"))
        if level and level > SIMULATED_LEVEL then out[#out + 1] = guid end
    end
    return out
end
Step({ name = "Dungeons party",
    prepare = function()
        if Tests.Simulating() then Tests.SimulationLevelCap(SIMULATED_LEVEL) end
    end,
    ready = function() return not Tests.Simulating() or #SimulatedLevelsAbove() == 0 end,
    timeout = function() Report(false, "Dungeons party: the simulated players' levels didn't come down to " .. SIMULATED_LEVEL) end,
    check = function()
        if not Tests.Simulating() then return Skip("Dungeons party: a real group, shown as it is") end
        Report(true, ("Dungeons party: the simulated party held at level %d or lower for the Dungeons tab"):format(SIMULATED_LEVEL))
    end })

Step({ name = "Dungeons tab",
    prepare = function()
        Windows.HideWindow()
        Windows.ShowWindowTab("dungeons")
    end,
    ready = function() return Visible(Windows.dungeonPanel) and Windows.MotionIdle() end,
    timeout = function() Report(false, "Dungeons tab: didn't open") end,
    check = function()
        local f = Windows.dungeonPanel
        CheckFrame("Dungeons tab", f)
        local count = f.count:GetText() or ""
        Report(count:find("^You're ready for %d+ of %d+ dungeons$") ~= nil
               or count:find("^Your party is ready for %d+ of %d+ dungeons$") ~= nil,
               ('Dungeons tab: the header says "%s"'):format(count))
        if Tests.Simulating() then
            local ready = tonumber(count:match("ready for (%d+) of"))
            Report(ready ~= nil and ready > 0, ('Dungeons tab: the simulated party is ready for at least one dungeon, "%s"'):format(count))
        end
        local tabs = Windows.WindowTabButtons(f)
        Report(tabs and Visible(tabs.party) and Visible(tabs.dungeons) and tabs.dungeons:GetChecked() and true or false,
               "Dungeons tab: the tabs Party and Dungeons beside the window, Dungeons lit")
        -- spaced like the game's side tabs (22 Dec 2026): the gap between them is the one Forever's tabs have
        local m = Windows.ForeverTabMetrics()
        local py = tabs and tabs.party and select(5, tabs.party:GetPoint())
        local dy = tabs and tabs.dungeons and select(5, tabs.dungeons:GetPoint())
        local apart = py and dy and tabs.party:GetHeight() and (py - dy) - tabs.party:GetHeight()
        Report(m ~= nil and apart ~= nil and math.abs(apart - m.gap) < 0.6,
               ("Dungeons tab: Party and Dungeons tabs %s apart, Forever's gap is %s"):format(
                   apart and ("%.1f"):format(apart) or "?", m and tostring(m.gap) or "?"))
        Report(f.title:GetText() == "AllSet", ('Dungeons tab: the window\'s title is "%s"'):format(f.title:GetText() or ""))
        local shown, bars, red, off = 0, 0, 0, {}
        local lifted, bare = 0, {}
        for name, t in pairs(Windows.DungeonPanelTiles()) do
            if t:IsShown() then
                shown = shown + 1
                if t.ready.fill:IsShown() then bars = bars + 1 end
                -- its painting set; a dark classic one lifted by a copy added to it (22 Dec 2026)
                if not t.art:GetTexture() then bare[#bare + 1] = name end
                if t.copy:IsShown() and t.copy:GetBlendMode() == "ADD" then lifted = lifted + 1 end
                -- dimmed only without enough experience (25 Dec 2026: under half of the kills); a red one lit, its bar whole (22 Dec 2026)
                local a = Windows.DungeonTileRating(t)
                if a then
                    local isRed = a.grade == "bad" and not a.nobodyXp
                    if isRed then red = red + 1 end
                    if (t:GetAlpha() < 0.99) ~= (a.nobodyXp and true or false)
                        or (isRed and t.ready.fill:GetWidth() < t.ready.w - 0.5) then off[#off + 1] = name end
                end
            end
        end
        Report(#off == 0, ("Dungeons tab: only the dungeons with too little experience dimmed, %d red ones lit, whole bar"):format(red)
               .. (off[1] and (", but not " .. table.concat(off, ", ")) or ""))
        Report(#bare == 0 and lifted > 0, ("Dungeons tab: every tile has its painting, %d dark ones lifted"):format(lifted)
               .. (bare[1] and (", none on " .. table.concat(bare, ", ")) or ""))
        Report(shown >= 20, ("Dungeons tab: %d dungeons in their bands, %d with a readiness bar"):format(shown, bars))
        -- the gold rim of a selected tile, 2 around it, isn't cut by the scroll frame beside any tile (22 Dec 2026)
        local view, cut = Rect(f.scroll), {}
        local rim = 2 * f:GetEffectiveScale()
        for name, t in pairs(Windows.DungeonPanelTiles()) do
            local r = view and t:IsVisible() and Rect(t)
            if r and (r[1] - rim < view[1] - 0.5 or r[3] + rim > view[3] + 0.5) then cut[#cut + 1] = name end
        end
        Report(#cut == 0, "Dungeons tab: room for the selection's rim beside every tile"
               .. (cut[1] and (", but not " .. table.concat(cut, ", ")) or ""))
        local d = Windows.DungeonDetailsDrawn()
        local tile = Windows.DungeonPanelTiles()[Windows.DungeonPanelSelected() or ""]
        local faults = tile and Tests.DungeonSideFaults(d, tile, Windows.DungeonTileRating(tile)) or { "no dungeon selected" }
        Report(#faults == 0, "Dungeons tab, side panel: " .. (faults[1] and table.concat(faults, "; ")
               or ("%s, its chart as its tile, %s bosses, %s quests"):format(d.dungeon, d.heads.bosses.count:GetText(),
                                                                          d.heads.quests.count:GetText())))
        Report(tile ~= nil and tile.rim[1]:IsShown(), "Dungeons tab: the gold rim on the dungeon the side panel shows")
        -- as high as the window's fixed size or the screen allows, with a scroll bar when more is there (23 Dec 2026)
        local body, all, bar = f.scroll:GetHeight(), f.content:GetHeight(), f.scroll.ScrollBar
        Report(math.abs(f:GetHeight() - math.min(752, UIParent:GetHeight() - 40)) < 1
               and (not bar or bar:IsShown() == (body < all - 1)),
               ("Dungeons tab: %d of its %d shown, the window %d high on a screen of %d, the scroll bar %s"):format(body, all,
                f:GetHeight(), UIParent:GetHeight(), bar and bar:IsShown() and "shown" or "hidden"))
        Screen("Dungeons tab", f)
        CheckMouse("Dungeons tab", f)
        MouseShots("Dungeons tab", { f }, f, "party")
    end })

-- The boss window (Holger, 23 Dec 2026): a boss's drops named by this game, his model drawn by it. What it says against
-- its own model and the game: his name, the model inside the banner and clear of the names, every drop with its icon and
-- who it is for, nothing over another, as high as the AllSet window at most. His texts (Story, The fight, Where to find
-- him) as his model has them, whole, one under the other on the parchment; they come from an add-on of their own that the
-- game loads with the first boss clicked
local BOSS_TEXTS = "AllSet_Bosses"
local textsBefore                         -- whether they were loaded before the run's first boss
local function TextsLoaded() return C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(BOSS_TEXTS) and true or false end
local function TextFaults(bp, Fault)
    local last, sheet = nil, Rect(bp.sheet)
    for k, line in ipairs(bp.sheet.texts) do
        local part = bp.model.texts[k]
        if line.head:IsShown() ~= (part ~= nil) or line.body:IsShown() ~= (part ~= nil) then
            Fault("text " .. k .. (part and " missing" or " left over"))
        end
        if part and line.head:IsShown() and line.body:IsShown() then
            if line.head:GetText() ~= part[1] or line.body:GetText() ~= part[2] then Fault("the text under " .. part[1]) end
            for _, fs in ipairs({ line.head, line.body }) do
                local r = Rect(fs)
                if fs.IsTruncated and fs:IsTruncated() then Fault(part[1] .. " cut short") end
                if r and last and r[4] > last + 1 then Fault(part[1] .. " over the text above") end
                if r and sheet and (r[1] < sheet[1] - 1 or r[3] > sheet[3] + 1 or r[2] < sheet[2] - 1) then
                    Fault(part[1] .. " past the parchment")
                end
                last = r and r[2] or last
            end
        end
    end
end
local function BossLoading()
    for _, r in ipairs(Windows.bossPanel.plate.rows) do
        if r:IsShown() and Plain(r.text:GetText() or ""):find("^Loading") then return "its drops still loading" end
    end
    return not Windows.bossPanel.ModelDrawn() and "the game draws no model" or nil
end
local function BossFaults()
    local bp, out = Windows.bossPanel, {}
    local function Fault(text) out[#out + 1] = text end
    local m, front = bp.model, bp.front
    if not (m and Visible(bp)) then return { "not open" } end
    local banner, figure, name, sub = Rect(bp.banner), Rect(bp.figure), Rect(front.name), Rect(front.sub)
    if front.name:GetText() ~= m.name then Fault("its name") end
    if not (banner and figure and name and sub) then return { "no place on screen" } end
    if figure[1] < banner[1] - 1 or figure[2] < banner[2] - 1 or figure[3] > banner[3] + 1 or figure[4] > banner[4] + 1 then
        Fault("the model past the banner")
    end
    if figure[1] < math.max(name[3], sub[3]) - 1 then Fault("the model over the names") end
    if name[4] > banner[4] or name[2] < sub[4] - 1 or sub[2] < banner[2] then Fault("the names past the banner") end
    TextFaults(bp, Fault)
    local below, n = nil, 0
    for _, r in ipairs(bp.plate.rows) do
        if r:IsShown() then
            n = n + 1
            local row, text, who = Rect(r), Rect(r.text), Rect(r.who)
            if not r.icon:GetTexture() then Fault("no icon on " .. Plain(r.text:GetText() or "?")) end
            if (r.who:GetText() or "") == "" then Fault("nobody named for " .. Plain(r.text:GetText() or "?")) end
            if below and row and row[4] > below + 1 then Fault("a drop over the one above") end
            if text and who and row and (who[4] > text[2] + 1 or who[2] < row[2] - 1) then Fault("two lines of a drop over each other") end
            below = row and row[2]
        end
    end
    if n ~= #m.drops then Fault(("%d drops drawn, %d known"):format(n, #m.drops)) end
    -- One boss, one fight (25 Dec 2026): the level he needs here is the one under his bar of the side panel's chart
    for _, bar in ipairs(Windows.DungeonDetailsDrawn().model.bars) do
        local needs = bar.name == m.name and bar.level:match("[%d%.]+$")
        if needs and (m.needs or ""):match("[%d%.]+$") ~= needs then
            Fault(('"%s", the chart says %s'):format(m.needs or "no level", needs))
        end
    end
    if bp:GetHeight() > Windows.dungeonPanel:GetHeight() + 1 then Fault("higher than the AllSet window") end
    return out, n
end
local function BossReport(name)
    local faults, n = BossFaults()
    local drawn, id = Windows.bossPanel.ModelDrawn(), Windows.bossPanel.npc
    Report(#faults == 0, ("%s: %s"):format(name, faults[1] and table.concat(faults, "; ")
           or ("%s, %d texts, %d drops with their icons and who they are for"):format(Windows.bossPanel.model.name,
               #Windows.bossPanel.model.texts, n)))
    Report(drawn, ("%s: the game %s the model of NPC %s"):format(name, drawn and "draws" or "doesn't draw", tostring(id)))
end
-- A click opens it, his line lit; never with the quest panel, in both orders; a second click closes it
Step({ name = "Dungeons tab boss", limit = 10,
    prepare = function()
        Windows.ShowWindowTab("dungeons")
        textsBefore = TextsLoaded()
        local first = Windows.DungeonDetailsDrawn().model.bosses[1]           -- the hardest, its place in the dungeon's list
        if Windows.BossPanelShows() ~= first.place then Click(Windows.DungeonDetailsDrawn().bosses[1].click) end
    end,
    ready = function() return Visible(Windows.dungeonPanel) and Windows.MotionIdle() and not BossLoading() end,
    timeout = function() Report(false, ("Dungeons tab boss: %s after 10 s"):format(BossLoading() or "still moving")) end,
    check = function()
        local f, bp, d = Windows.dungeonPanel, Windows.bossPanel, Windows.DungeonDetailsDrawn()
        local line = d.bosses[1]
        Report(Windows.BossPanelShows() == d.model.bosses[1].place and Visible(bp) and line.on:IsShown(),
               "Dungeons tab boss: a click opens the boss window, its line lit")
        if textsBefore then
            Skip("Dungeons tab boss: the bosses' texts were loaded before this run, /reload and run it again to see them wait")
        else
            Report(true, "Dungeons tab boss: the bosses' texts not loaded before the first boss")
        end
        Report(TextsLoaded(), "Dungeons tab boss: " .. BOSS_TEXTS .. (TextsLoaded() and " loaded by the first boss"
               or " not loaded: not installed, turned off or of another version"))
        BossReport("Dungeons tab boss")
        local b, w, side = Rect(bp), Rect(f), Rect(f.side)
        local beside, over = b and w and b[1] >= w[3], b and side and b[3] <= side[1] + 1 and b[1] >= w[1]
        Report(beside or over or false, "Dungeons tab boss: the boss window " .. (beside and "right of the AllSet window"
               or over and "over the list, the side panel clear" or "covers the side panel"))
        CheckFrame("Dungeons tab boss", bp)
        Screen("Dungeons tab, a boss open", f, { bp })
        CheckMouse("Boss window", bp)
        MouseShots("Boss window", { bp }, bp, "party")
        Queue({ name = "Dungeons tab boss or quest", check = function()
            local quest
            for _, l in ipairs(d.quests) do if l:IsShown() then quest = l; break end end
            if quest then
                Click(quest.click)
                local first = Visible(Windows.questPanel) and not Visible(bp)
                Click(line.click)
                Report(first and Visible(bp) and not Visible(Windows.questPanel) or false,
                       "Dungeons tab boss: a quest closes the boss window, a boss the quest panel")
            end
            Click(line.click)
            Report(not Windows.BossPanelShows(), "Dungeons tab boss: a click on the same line closes it")
        end })
    end,
    after = function() if Windows.BossPanelShows() then Windows.bossPanel:Hide() end end })

-- The models of a large boss, a small one and a pair (its first), each on a screenshot: a boss's model has any size, and
-- only the game knows how it sits in the banner; true: one with texts, which must show
local BOSS_MODELS = { { "a large boss", "Maraudon", "Princess Theradras" }, { "a small boss", "The Deadmines", "Cookie", true },
                      { "a pair", nil, " and " } }
Step({ name = "Boss window models",
    prepare = function() Windows.ShowWindowTab("dungeons") end,
    ready = function() return Visible(Windows.dungeonPanel) and Windows.MotionIdle() end,
    timeout = function() Report(false, "Boss window models: didn't open") end,
    check = function()
        local tiles, first = Windows.DungeonPanelTiles(), Windows.DungeonPanelSelected()
        -- where the boss is: the dungeon (its name begins so) and its line
        local function Find(dungeon, boss)
            local names = {}
            for name, t in pairs(tiles) do
                if t:IsShown() and (not dungeon or name:find(dungeon, 1, true) == 1) then names[#names + 1] = name end
            end
            table.sort(names)
            for _, name in ipairs(names) do
                if Windows.DungeonPanelSelected() ~= name then Click(tiles[name]) end
                for i, b in ipairs(Windows.DungeonDetailsDrawn().model.bosses) do
                    if b.name:find(boss, 1, true) then return name, i, b.place end
                end
            end
        end
        for _, want in ipairs(BOSS_MODELS) do
            local found
            Queue({ name = "Boss window, " .. want[1], limit = 10,
                prepare = function()
                    local name, i, place = Find(want[2], want[3])
                    found = name ~= nil
                    if found and Windows.BossPanelShows() ~= place then Click(Windows.DungeonDetailsDrawn().bosses[i].click) end
                end,
                ready = function() return not found or Windows.MotionIdle() and not BossLoading() end,
                timeout = function() Report(false, ("Boss window, %s: %s after 10 s"):format(want[1], BossLoading() or "still moving")) end,
                check = function()
                    if not found then return Report(false, ("Boss window, %s: %s not on the list"):format(want[1], want[3])) end
                    BossReport("Boss window, " .. want[1])
                    if want[4] then
                        Report(#Windows.bossPanel.model.texts > 0, ("Boss window, %s: its texts show"):format(want[1]))
                    end
                    CheckFrame("Boss window, " .. want[1], Windows.bossPanel)
                    Screen("Boss window, " .. want[1], Windows.dungeonPanel, { Windows.bossPanel })
                end })
        end
        Queue({ name = "Boss window models seen", check = function()
            if Windows.BossPanelShows() then Windows.bossPanel:Hide() end
            if first and tiles[first] and Windows.DungeonPanelSelected() ~= first then Click(tiles[first]) end
        end })
    end,
    after = function() if Windows.BossPanelShows() then Windows.bossPanel:Hide() end end })

-- A quest of the side panel: a click opens it in the quest panel, beside the window or over its list, never over the side
-- panel; its line lit; a second click closes it
Step({ name = "Dungeons tab quest",
    prepare = function()
        Windows.ShowWindowTab("dungeons")
        run.sideQuest = nil
        for _, line in ipairs(Windows.DungeonDetailsDrawn().quests) do
            if line:IsShown() then run.sideQuest = line; break end
        end
        if run.sideQuest and not Windows.QuestPanelShows() then Click(run.sideQuest.click) end
    end,
    ready = function() return Visible(Windows.dungeonPanel) and Windows.MotionIdle() end,
    timeout = function() Report(false, "Dungeons tab quest: didn't settle") end,
    check = function()
        local f, qp, line = Windows.dungeonPanel, Windows.questPanel, run.sideQuest
        if not line then return Skip("Dungeons tab quest: no quest sends you into this dungeon") end
        Report(Windows.QuestPanelShows() == line.click.quest and Visible(qp) and line.on:IsShown(),
               ("Dungeons tab quest: a click opens quest %d in the quest panel, its line lit"):format(line.click.quest))
        local q, w, side = Rect(qp), Rect(f), Rect(f.side)
        local beside, over = q and w and q[1] >= w[3], q and side and q[3] <= side[1] + 1 and q[1] >= w[1]
        Report(beside or over or false, "Dungeons tab quest: the quest panel " .. (beside and "right of the window"
               or over and "over the list, the side panel clear" or "covers the side panel"))
        Report(not over or qp:GetFrameLevel() > f.scroll:GetFrameLevel() + 30, "Dungeons tab quest: the quest panel in front of the list")
        local lines = QuestLinesFault(qp)
        Report(not lines, "Dungeons tab quest: " .. (lines or "no line over another"))
        CheckFrame("Dungeons tab quest", qp)
        Screen("Dungeons tab, a quest open", f, { qp })
        Queue({ name = "Dungeons tab quest closed", check = function()
            Click(line.click)
            Report(not Windows.QuestPanelShows(), "Dungeons tab quest: a click on the same line closes it")
        end })
    end,
    after = function() if Windows.QuestPanelShows() then Windows.questPanel:Hide() end end })

-- Every dungeon selected once (Holger, 23 Dec 2026: the self test finds out how it looks in the game, not he): its side panel
-- as its tile, no text over another or cut short in the game's own font, its quests named by this game, every
-- drop of its bosses a weapon or armor this game knows; no screenshots
Step({ name = "Dungeons tab, every dungeon",
    prepare = function() Windows.ShowWindowTab("dungeons") end,
    ready = function() return Visible(Windows.dungeonPanel) and Windows.MotionIdle() end,
    timeout = function() Report(false, "Dungeons tab, every dungeon: didn't open") end,
    check = function()
        local tiles, first = Windows.DungeonPanelTiles(), Windows.DungeonPanelSelected()
        local names, faults, unnamed, quests, strange, drops = {}, {}, {}, 0, {}, 0
        for name, t in pairs(tiles) do if t:IsShown() then names[#names + 1] = name end end
        table.sort(names)
        local function Named()
            for _, line in ipairs(Windows.DungeonDetailsDrawn().quests) do
                if line:IsShown() and Plain(line.name:GetText() or ""):find("^Loading") then return false end
            end
            return true
        end
        local function Look(name)
            local d = Windows.DungeonDetailsDrawn()
            for _, fault in ipairs(Tests.DungeonSideFaults(d, tiles[name], Windows.DungeonTileRating(tiles[name]))) do
                faults[#faults + 1] = name .. ": " .. fault
            end
            CheckFrame(name, Windows.dungeonPanel.side, function(ok, text) if not ok then faults[#faults + 1] = text end end)
            for _, line in ipairs(d.quests) do if line:IsShown() then quests = quests + 1 end end
            for _, b in ipairs(d.model.bosses) do
                for _, drop in ipairs(b.drops) do
                    local _, _, _, slot, _, class = C_Item.GetItemInfoInstant(drop[1])
                    drops = drops + 1
                    if not (class == 2 or class == 4) or (slot or "") == "" then
                        strange[#strange + 1] = b.name .. " " .. drop[1]
                    end
                end
            end
        end
        for _, name in ipairs(names) do
            Queue({ name = "Dungeons tab, " .. name, limit = 5,
                prepare = function() if Windows.DungeonPanelSelected() ~= name then Click(tiles[name]) end end,
                ready = function() return Windows.MotionIdle() and Named() end,
                timeout = function() unnamed[#unnamed + 1] = name; Look(name) end,
                check = function() Look(name) end })
        end
        Queue({ name = "Dungeons tab, every dungeon seen", check = function()
            Report(#faults == 0, ("Dungeons tab, every dungeon: %d side panels, each as its tile, no text over another"):format(#names)
                   .. (faults[1] and (", but %d faults: %s"):format(#faults, List(faults)) or ""))
            Report(#unnamed == 0, ("Dungeons tab, every dungeon: the game names all %d quests"):format(quests)
                   .. (unnamed[1] and (", but not after 5 s in " .. table.concat(unnamed, ", ")) or ""))
            Report(#strange == 0, ("Dungeons tab, every dungeon: the game knows all %d drops as weapons and armor"):format(drops)
                   .. (strange[1] and (", but not %d: %s"):format(#strange, List(strange)) or ""))
            if first and tiles[first] then Click(tiles[first]) end
        end })
    end })

-- A band folded: a lamp per dungeon on its header row, the bands below up; opened again as it was
Step({ name = "Dungeons tab folded",
    prepare = function()
        Windows.ShowWindowTab("dungeons")
        local b = Windows.DungeonPanelBands()[1]
        run.bandWas = Windows.DungeonBandFolded(b.id)
        if not run.bandWas then b.head:Click() end
    end,
    ready = function() return Visible(Windows.dungeonPanel) and Windows.MotionIdle() end,
    timeout = function() Report(false, "Dungeons tab folded: didn't settle") end,
    check = function()
        local f = Windows.dungeonPanel
        local b = Windows.DungeonPanelBands()[1]
        local lamps = 0
        for _, l in ipairs(b.lamps) do if Visible(l) then lamps = lamps + 1 end end
        Report(Windows.DungeonBandFolded(b.id) and not b.box:IsShown() and lamps == #b.list,
               ("Dungeons tab folded: %s folded, %d lamps for its %d dungeons"):format(b.name, lamps, #b.list))
        Screen("Dungeons tab folded", f)
        Queue({ name = "Dungeons tab folded", check = function()
            if not run.bandWas then b.head:Click() end
        end })
    end })

-- The Dungeons tab's View menu (Holger, 22 Dec 2026: the party panel's on this tab too): Collapse all folds every band and
-- closes the menu, Expand all opens them, the grey one leaves it open; a screenshot of the menu open; the bands as they were
local function BandsFolded()
    local n = 0
    for _, b in ipairs(Windows.DungeonPanelBands()) do if Windows.DungeonBandFolded(b.id) then n = n + 1 end end
    return n
end
Step({ name = "Dungeons tab View menu",
    prepare = function()
        Windows.ShowWindowTab("dungeons")
        run.bandsWas = {}
        for _, b in ipairs(Windows.DungeonPanelBands()) do run.bandsWas[b.id] = Windows.DungeonBandFolded(b.id) end
    end,
    ready = function() return Visible(Windows.dungeonPanel) and Windows.MotionIdle() end,
    timeout = function() Report(false, "Dungeons tab View menu: the Dungeons tab didn't open") end,
    check = function()
        local f = Windows.dungeonPanel
        if BandsFolded() > 0 then Click(f.view); Click(f.viewMenu.expand) end
        local shown = 0
        for _, b in ipairs(Windows.DungeonPanelBands()) do if b.list[1] then shown = shown + 1 end end
        CheckViewMenu("Dungeons tab", "bands", f, BandsFolded, function(n) return n >= shown end)
    end,
    after = function()
        local was = run and run.bandsWas
        if was then                    -- each band folded or open as before
            for _, b in ipairs(Windows.DungeonPanelBands()) do
                if Windows.DungeonBandFolded(b.id) ~= (was[b.id] or false) then b.head:Click() end
            end
            run.bandsWas = nil
        end
        Windows.dungeonPanel.viewMenu:Hide()
    end })

-- The simulated party's own levels again, after the last Dungeons step (Dungeons party, above)
Step({ name = "Dungeons party back",
    prepare = function() if Tests.Simulating() then Tests.SimulationLevelCap(nil) end end,
    ready = function() return not Tests.Simulating() or #SimulatedLevelsAbove() > 0 end,
    timeout = function() Report(false, "Dungeons party: the simulated players' own levels didn't come back") end,
    check = function()
        if Tests.Simulating() then Report(true, "Dungeons party: the simulated players at their own levels again") end
    end })

-- The Party side tab: the party panel opens in the window's place (its top left kept); its Dungeons tab opens the
-- Dungeons tab again. Each window lights only its own tab, after switching both ways too (Holger in game, 21 Dec 2026:
-- both looked selected), and has its tabs at the same place on its right edge; then closed
Step({ name = "Window tabs",
    prepare = function() Windows.ShowWindowTab("dungeons") end,
    ready = function() return Visible(Windows.dungeonPanel) and Windows.MotionIdle() end,
    timeout = function() Report(false, "Window tabs: the Dungeons tab didn't open") end,
    check = function()
        local d, p = Windows.dungeonPanel, Windows.partyPanel
        local left, top = d:GetLeft(), d:GetTop()
        Windows.WindowTabButtons(d).party:Click()
        local ok = Visible(p) and not d:IsShown() and Windows.WindowTab() == "party"
        local pl, pt = p:GetLeft(), p:GetTop()
        Report(ok and (not left or (pl and math.abs(pl - left) < 1 and math.abs(pt - top) < 1)) and true or false,
               "Window tabs: the Details tab opens the party panel in the window's place")
        if ok then Windows.WindowTabButtons(p).dungeons:Click() end
        Report(Visible(d) and not p:IsShown() and true or false, "Window tabs: the Dungeons tab opens again from the Details tab")
        for _, w in ipairs({ { d, "dungeons", "Dungeons" }, { p, "party", "Details" } }) do
            local lit = {}
            for id, b in pairs(Windows.WindowTabButtons(w[1])) do
                if b:GetChecked() or (b.modern and b.selected:IsShown()) then lit[#lit + 1] = id end
            end
            Report(#lit == 1 and lit[1] == w[2],
                   ("Window tabs: after switching both ways, the %s window lights %s"):format(w[3], table.concat(lit, " and ")))
        end
        local _, _, _, dx, dy = Windows.WindowTabButtons(d).party:GetPoint()
        local _, _, _, px, py = Windows.WindowTabButtons(p).party:GetPoint()
        Report(dx == px and dy == py, "Window tabs: at the same place on both windows")
        Queue({ name = "Window tabs", check = function() Windows.HideWindow() end })
    end })

Step({ name = "Changelog window",
    prepare = function()
        local f = Windows.changelogWindow
        run.changelogWas = f:IsShown()
        if not f:IsShown() then Windows.ShowChangelog() end
    end,
    ready = function() return Visible(Windows.changelogWindow) end,
    timeout = function() Report(false, "Changelog window: didn't open") end,
    check = function()
        CheckFrame("Changelog window", Windows.changelogWindow)
        Screen("Changelog window", Windows.changelogWindow)
        CheckMouse("Changelog window", Windows.changelogWindow)
    end })

-- In the order of AllSet's windows (25 Dec 2026): opened while the AllSet window shows, the changelog is in front of it
-- on DIALOG and the AllSet window behind it on HIGH (the game's own frame order is the game's: only the strata is read).
-- Both are left as they were.
Step({ name = "Changelog window order",
    prepare = function()
        local f, p = Windows.changelogWindow, Windows.partyPanel
        run.orderWas = { f:IsShown(), p:IsShown() }
        if f:IsShown() then Windows.HideChangelog() end
        if not p:IsShown() then Windows.ShowPartyPanel() end
        Windows.ShowChangelog()
    end,
    ready = function() return Visible(Windows.changelogWindow) and Visible(Windows.partyPanel) end,
    timeout = function() Report(false, "Changelog window order: the two windows didn't open") end,
    check = function()
        local f, p = Windows.changelogWindow, Windows.partyPanel
        Report(f:GetFrameStrata() == "DIALOG" and p:GetFrameStrata() == "HIGH",
               ("Changelog window order: in front of the AllSet window, on %s over %s"):format(f:GetFrameStrata(), p:GetFrameStrata()))
        if not run.orderWas[1] then Windows.HideChangelog() end
        if not run.orderWas[2] then Windows.HidePartyPanel() end
    end })

-- Its stages (6 Dec 2026): the game's header, only the newest open, a click on its header closes and opens it again,
-- and with every stage open the list scrolls to the last change. Each waits for the list, which the game lays out
-- again on its next frame. The window is left as it was: the stages as on opening, closed if it was closed.
local function ChangelogStages()
    local box = Windows.changelogWindow.ScrollBox
    local dp = box and box:GetDataProvider()
    return dp and dp:GetRootNode():GetNodes() or {}, box
end
local function ChangelogFrame(match)
    local _, box = ChangelogStages()
    for _, fr in ipairs(box and box:GetFrames() or {}) do
        if fr:IsVisible() and match(fr) then return fr end
    end
end
local function HeaderOf(node) return ChangelogFrame(function(fr) return fr.treeNode == node end) end
local function ChangeOf(node) return ChangelogFrame(function(fr) return fr.allsetNode == node end) end
local function ShowsOpen(node)
    local b = HeaderOf(node)
    local icon = b and b.StateIcon and b.StateIcon.GetAtlas and b.StateIcon:GetAtlas()
    local first = node:GetNodes()[1]
    return first and ChangeOf(first) ~= nil and (icon == nil or icon == "common-button-list-minus")
end
local function ShowsClosed(node)
    local b = HeaderOf(node)
    local icon = b and b.StateIcon and b.StateIcon.GetAtlas and b.StateIcon:GetAtlas()
    local first = node:GetNodes()[1]
    return b ~= nil and not (first and ChangeOf(first)) and (icon == nil or icon == "common-button-list-plus")
end

-- A stable version's summary (Holger, 9 Dec 2026): its stage opens with the summary's lines and the "Every change" line,
-- closed, with the count; a click opens every change right under it. The stage with a summary is opened alone and
-- scrolled to the line; afterwards the list is as on opening again, for the stage steps below.
local function EveryNode()
    for _, stage in ipairs((ChangelogStages())) do
        for _, n in ipairs(stage:GetNodes()) do
            if n:GetData().every then return stage, n end
        end
    end
end
local function EveryLine(node) return ChangelogFrame(function(fr) return fr.allsetEvery and fr.treeNode == node end) end
local function ScrollTo(node, align)
    local _, box = ChangelogStages()
    if box and box.ScrollToElementDataByPredicate then
        -- (predicate, alignment, offset, noInterpolation): the game's ScrollBox.lua adds the offset, so a boolean third
        -- argument threw in 251-alpha's run
        box:ScrollToElementDataByPredicate(function(n) return n == node end, align, 0, ScrollBoxConstants.NoScrollInterpolation)
    end
end
Step({ name = "Changelog summary",
    prepare = function()
        run.clSumStage, run.clEvery = EveryNode()
        if not run.clEvery then return end
        for _, stage in ipairs((ChangelogStages())) do stage:SetCollapsed(stage ~= run.clSumStage) end
        run.clEvery:SetCollapsed(true)
        ScrollTo(run.clEvery, ScrollBoxConstants.AlignEnd)
    end,
    ready = function() return not run.clEvery or EveryLine(run.clEvery) ~= nil end,
    timeout = function() Report(false, "Changelog summary: the Every change line didn't come into view") end,
    check = function()
        if not run.clEvery then return Skip("Changelog summary: no stable version with a summary in the changelog") end
        local f, line = Windows.changelogWindow, EveryLine(run.clEvery)
        local count = line.allsetEveryCount and line.allsetEveryCount:GetText() or ""
        local summary = #run.clSumStage:GetNodes() - 1
        local first = run.clEvery:GetNodes()[1]
        local ok = count:match("^%d+ changes?$") ~= nil and not (first and ChangeOf(first))
        Report(ok, ok and ("Changelog summary: %d summary lines, then Every change closed with \"%s\""):format(summary, count)
            or ("Changelog summary: Every change says \"%s\" and is %s"):format(count,
                (first and ChangeOf(first)) and "open" or "closed"))
        CheckFrame("Changelog window, summary", f)
        Screen("Changelog window, summary", f)
        CheckMouse("Changelog window, Every change line", line)     -- the line alone: the list is scrolled, its thumb on the track
        line = EveryLine(run.clEvery)
        if line then line:Click() end
    end })
Step({ name = "Changelog every change",
    prepare = function() if run.clEvery then ScrollTo(run.clEvery, ScrollBoxConstants.AlignBegin) end end,
    ready = function()
        if not run.clEvery then return true end
        local first = run.clEvery:GetNodes()[1]
        return first ~= nil and ChangeOf(first) ~= nil
    end,
    timeout = function() Report(false, "Changelog every change: a click on Every change didn't open the changes under it") end,
    check = function()
        if not run.clEvery then return end
        Report(true, ("Changelog every change: a click on Every change opens the %d changes under it"):format(
            #run.clEvery:GetNodes()))
        local f = Windows.changelogWindow
        CheckFrame("Changelog window, every change", f)
        Screen("Changelog window, every change", f)
    end,
    after = function()
        run.clSumStage, run.clEvery = nil, nil
        Windows.RefreshChangelog()
    end })

Step({ name = "Changelog stages",
    check = function()
        local f = Windows.changelogWindow
        Report(f.gameHeader, f.gameHeader and "Changelog stages: the game's header (Statistics tab)"
            or "Changelog stages: the plain header, the game has no StatisticsHeaderTemplate")
        local stages = ChangelogStages()
        if #stages == 0 then return Skip("Changelog stages: no changelog") end
        local closed = 0
        for i = 2, #stages do if stages[i]:IsCollapsed() then closed = closed + 1 end end
        local ok = not stages[1]:IsCollapsed() and closed == #stages - 1 and ShowsOpen(stages[1])
        Report(ok, ok and ("Changelog stages: the newest open, the other %d closed"):format(#stages - 1)
            or ("Changelog stages: the newest %s, %d of %d others closed"):format(
                stages[1]:IsCollapsed() and "closed" or "open", closed, #stages - 1))
        local b = HeaderOf(stages[1])     -- the newest's: at the top; the others may be below the window's edge
        if not b then run.clStage = nil; return Report(false, "Changelog stages: the newest stage's header isn't shown") end
        run.clStage = stages[1]
        b:Click()
    end })
Step({ name = "Changelog stage closed",
    ready = function() return not run.clStage or ShowsClosed(run.clStage) end,
    timeout = function() Report(false, "Changelog stages: a click on an open stage's header didn't close it") end,
    check = function()
        if not run.clStage then return end
        Report(true, "Changelog stages: a click on an open stage's header closes it")
        local b = HeaderOf(run.clStage)
        if b then b:Click() end
    end })
Step({ name = "Changelog stage opened",
    ready = function() return not run.clStage or ShowsOpen(run.clStage) end,
    timeout = function() Report(false, "Changelog stages: a click on a closed stage's header didn't open it") end,
    check = function()
        if run.clStage then Report(true, "Changelog stages: a click on a closed stage's header opens it") end
        local stages = ChangelogStages()
        for _, node in ipairs(stages) do node:SetCollapsed(false) end
        local last = stages[#stages]
        run.clLast = last and last:GetNodes()[#last:GetNodes()]
        run.clScrolled = false
    end })
Step({ name = "Changelog scrolled",
    ready = function()
        if not run.clLast then return true end
        local _, box = ChangelogStages()
        if not run.clScrolled and box:HasScrollableExtent() then box:ScrollToEnd(true); run.clScrolled = true end
        return ChangeOf(run.clLast) ~= nil
    end,
    timeout = function() Report(false, "Changelog scrolled: the last change didn't come into view with every stage open") end,
    check = function()
        if not run.clLast then return Skip("Changelog scrolled: no changelog") end
        local f = Windows.changelogWindow
        local rl, rb = Rect(ChangeOf(run.clLast)), Rect(f.ScrollBox)
        local inView = rl and rb and Inside(rl, rb, 1)
        local bar = f.ScrollBar:IsVisible() and true or false
        local ok = inView and bar == (run.clScrolled and true or false)
        Report(ok, ok and ("Changelog scrolled: every stage open, %s"):format(run.clScrolled
                and "the scroll bar shown, the last change in view at the end" or "all of it fits, no scroll bar")
            or ("Changelog scrolled: the last change %s, the scroll bar %s, the list %s"):format(
                inView and "in view" or "outside the list", bar and "shown" or "hidden",
                run.clScrolled and "scrolls" or "fits"))
        CheckFrame("Changelog window, scrolled", f)
        Screen("Changelog window, scrolled", f)
    end,
    after = function()
        if run.changelogWas then Windows.RefreshChangelog() else Windows.HideChangelog() end
        run.changelogWas, run.clStage, run.clLast, run.clScrolled = nil, nil, nil, nil
    end })

-- Probes: what the game answers to the questions the fake client can only assume (docs/TESTING.md, "Not covered by
-- the tests"). Each is a fact, recorded with the run and compared with the fake client's answer by
-- scripts/selftest_report.py; here only an answer the game didn't give at all is a Fail.
local PROBE_PREFIX = "AllSetProbe"
local probeListener
local function Probe(name, value)
    run.probes[#run.probes + 1] = { name = name, value = value }
    if value == nil then Report(false, ("Probe, %s: the game gave no answer"):format(name))
    else Report(true, ("Probe, %s: %s"):format(name, value)) end
end
local function Answer(v)
    if v == nil then return nil end
    if Secret(v) then return "secret" end
    return tostring(v)
end
Step({ name = "Probes", limit = 5,
    prepare = function()
        run.whisper = nil
        if not (C_ChatInfo and UnitName) then return end
        if not probeListener then
            probeListener = CreateFrame("Frame")
            probeListener:RegisterEvent("CHAT_MSG_ADDON")
            probeListener:SetScript("OnEvent", function(_, _, prefix, msg, _, sender)
                if run and prefix == PROBE_PREFIX and msg == run.whisperId then run.whisper = sender end
            end)
            C_ChatInfo.RegisterAddonMessagePrefix(PROBE_PREFIX)
        end
        run.whisperId = "probe" .. tostring(time and time() or 0)
        local name, realm = UnitName("player")
        local to = name and (realm and realm ~= "" and (name .. "-" .. realm) or name)
        if to and not Secret(to) then C_ChatInfo.SendAddonMessage(PROBE_PREFIX, run.whisperId, "WHISPER", to) end
    end,
    ready = function() return run.whisper ~= nil end,
    timeout = function() Skip("Probe, the sender name of your own whisper: no answer in 5 s") end,
    check = function()
        if run.whisper then Probe("the sender name of your own whisper", Answer(run.whisper)) end
    end,
    after = function()
        local version, build, _, interface
        if GetBuildInfo then version, build, _, interface = GetBuildInfo() end
        Probe("client", version and ("%s (%s), interface %s"):format(Answer(version), Answer(build), Answer(interface)))
        local name, realm = UnitName("player")
        Probe("UnitName(\"player\")", Answer(name) and (Answer(name) .. (realm and (", realm " .. Answer(realm)) or ", no realm")))
        Probe("GetUnitName(\"player\", true)", Answer(GetUnitName and GetUnitName("player", true)))
        Probe("your zone's map", Answer(C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")))
        if Tests.Simulating() then Probe("party1's map", "simulated party")
        elseif IsInGroup and IsInGroup() and UnitExists and UnitExists("party1") then
            Probe("party1's map", Answer(C_Map.GetBestMapForUnit("party1")) or "none")
        end
        local slots = {}
        for slot = 1, 19 do
            local cur = GetInventoryItemDurability and GetInventoryItemDurability(slot)
            if cur ~= nil then slots[#slots + 1] = Secret(cur) and (slot .. " secret") or tostring(slot) end
        end
        Probe("slots with durability", #slots > 0 and table.concat(slots, ", ") or "none")
        local levels = 0
        for slot = 1, 19 do
            local link = GetInventoryItemLink and GetInventoryItemLink("player", slot)
            if link and C_Item and C_Item.GetDetailedItemLevelInfo and C_Item.GetDetailedItemLevelInfo(link) then
                levels = levels + 1
            end
        end
        Probe("equipped items with an item level", tostring(levels))
        -- 11 Dec 2026: the slots' tooltip is the game's item tooltip for the item's link with its enchant and random
        -- suffix (C_TooltipInfo.GetHyperlink), without the game's Durability line, AllSet's item level only when the
        -- game's has none. How many equipped items carry an enchant or a suffix, and what the game's tooltip shows
        local extras, durLine, levelLine = 0, "no", "no"
        local enchants = {}
        for slot = 1, 19 do
            local link = GetInventoryItemLink and GetInventoryItemLink("player", slot)
            local e, sfx
            if type(link) == "string" and not Secret(link) then
                e, sfx = link:match("item:%-?%d+:(%-?%d*):%-?%d*:%-?%d*:%-?%d*:%-?%d*:(%-?%d*)")
                if (tonumber(e) or 0) ~= 0 then enchants[#enchants + 1] = slot .. ": field 2 = " .. e end
            end
            if (tonumber(e) or 0) ~= 0 or (tonumber(sfx) or 0) ~= 0 then extras = extras + 1 end
            local data = link and C_TooltipInfo and C_TooltipInfo.GetHyperlink and C_TooltipInfo.GetHyperlink(link)
            for _, ln in ipairs(data and data.lines or {}) do
                local t = ln.leftText
                if type(t) == "string" and not Secret(t) then
                    if t:find("%d+ / %d+$") then durLine = "yes" end
                    if type(ITEM_LEVEL) == "string" and t:find((ITEM_LEVEL:gsub("%%d", "%%d+"))) then levelLine = "yes" end
                end
            end
        end
        Probe("equipped items with an enchant or random suffix", tostring(extras))
        Probe("equipped items with an enchant in the link's enchant field", #enchants > 0 and table.concat(enchants, ", ") or "none")
        -- 27 Dec 2026: on WoW Forever a random suffix ("of Healing") is a bonus ID in the item's link, and the slots'
        -- tooltip is built from a link AllSet makes from the equipment row (Players.GearLink): its first line must be the
        -- real link's, "Curved Dagger of Healing". How many equipped items carry bonus IDs, and how many of them are
        -- titled like the real link
        local function Title(link)
            local data = C_TooltipInfo and C_TooltipInfo.GetHyperlink and C_TooltipInfo.GetHyperlink(link)
            local line = data and data.lines and data.lines[1]
            local t = line and line.leftText
            return type(t) == "string" and not Secret(t) and t or nil
        end
        local withBonus, same, first
        local function Compare(where, s, real)
            if not (s and s.bonus and type(real) == "string" and not Secret(real)) then return end
            withBonus = withBonus + 1
            local a, b = Title(real), Title(Players.GearLink(s))
            if a and a == b then
                same = same + 1
            else
                first = first or (where .. ": " .. tostring(a) .. " / " .. tostring(b))
            end
        end
        local gear = Players.Gear(Session.myGUID)
        withBonus, same, first = 0, 0, nil
        for slot = 1, 19 do
            Compare("slot " .. slot, gear and gear.slots and gear.slots[slot],
                    GetInventoryItemLink and GetInventoryItemLink("player", slot))
        end
        Probe("equipped items with bonus IDs", tostring(withBonus))
        Probe("their rebuilt link's tooltip titled like the real link",
              withBonus == 0 and "none to compare" or (same .. " of " .. withBonus))
        if first then Probe("the first rebuilt link titled differently", first) end
        -- 28 Dec 2026: the same for the items in your bags, whose hovers in the bag window use such a link too
        local contents = Players.Row(Session.myGUID, "bagContents")
        withBonus, same, first = 0, 0, nil
        for _, bag in ipairs(contents and contents.bags or {}) do
            for i, s in pairs(bag.slots) do
                local info = C_Container.GetContainerItemInfo(bag.bag, i)
                Compare("bag " .. bag.bag .. " slot " .. i, s, info and info.hyperlink)
            end
        end
        Probe("items in the bags with bonus IDs", tostring(withBonus))
        Probe("their rebuilt link titled like the real link",
              withBonus == 0 and "none to compare" or (same .. " of " .. withBonus))
        if first then Probe("the first item in the bags titled differently", first) end
        Probe("C_TooltipInfo.GetHyperlink", C_TooltipInfo and C_TooltipInfo.GetHyperlink and "yes" or "no")
        Probe("DURABILITY_TEMPLATE", Answer(DURABILITY_TEMPLATE))
        Probe("ITEM_LEVEL", Answer(ITEM_LEVEL))
        Probe("an item link's tooltip shows a durability line", durLine)
        Probe("an item link's tooltip shows the item level", levelLine)
        Probe("UnitHealthMax(\"player\")", Answer(UnitHealthMax and UnitHealthMax("player")))
        Probe("UnitPowerMax(\"player\", mana)", Answer(UnitPowerMax and UnitPowerMax("player", 0)))
        -- 8 Dec 2026: 216-alpha's run held no game.healthMax for party1 out of combat (a secret, the maxima row since)
        if Tests.Simulating() then
            Probe("UnitHealthMax(\"party1\")", "simulated party")
            Probe("UnitPowerMax(\"party1\", mana)", "simulated party")
        elseif IsInGroup and IsInGroup() and UnitExists and UnitExists("party1") then
            Probe("UnitHealthMax(\"party1\")", Answer(UnitHealthMax and UnitHealthMax("party1")))
            Probe("UnitPowerMax(\"party1\", mana)", Answer(UnitPowerMax and UnitPowerMax("party1", 0)))
        end
        Probe("locale", Answer(GetLocale and GetLocale()))
        -- secret inside a dungeon, about yourself too (the game's documentation, 23 Dec 2026)
        Probe("UnitIsAFK(\"player\")", UnitIsAFK and Answer(UnitIsAFK("player")) or "none")
        -- the professions in the skill window, for the quest log's profession headers (Quests.lua)
        local skills = C_SkillInfo and C_SkillInfo.GetNumSkillLines and C_SkillInfo.GetNumSkillLines()
        Probe("C_SkillInfo.GetNumSkillLines", Answer(skills) or "none")
        -- 8 Dec 2026: the spells row travels by spell ID, each client names the spells in its own language. Does the
        -- trainer give spell IDs (C_TooltipInfo.GetTrainerService), and how many of the last visit's spells have one?
        Probe("C_TooltipInfo.GetTrainerService", C_TooltipInfo and C_TooltipInfo.GetTrainerService and "yes" or "no")
        local visit = (Session.Setting("trainer") or {})[Session.myGUID or ""]
        local withID, all = 0, 0
        for _, sp in ipairs(visit and visit.spells or {}) do
            all = all + 1
            if sp.id then withID = withID + 1 end
        end
        Probe("trainer spells kept with a spell ID", ("%d of %d"):format(withID, all))
        -- 9 Dec 2026, header A: experience, the Hearthstone and mail as this client's game gives them (secret anywhere?
        -- the names GetBindLocation gives, the Hearthstone's item ID), and the art the experience bar is drawn with
        Probe("UnitXP, UnitXPMax, GetXPExhaustion", UnitXP and ("%s, %s, %s"):format(Answer(UnitXP("player")),
              Answer(UnitXPMax and UnitXPMax("player")), Answer(GetXPExhaustion and GetXPExhaustion()) or "none") or nil)
        Probe("IsPlayerAtEffectiveMaxLevel", IsPlayerAtEffectiveMaxLevel and Answer(IsPlayerAtEffectiveMaxLevel()) or "none")
        Probe("GetBindLocation", GetBindLocation and Answer(GetBindLocation()) or nil)
        local count = C_Item and C_Item.GetItemCount and C_Item.GetItemCount(6948)
        local start, duration
        if C_Container and C_Container.GetItemCooldown then start, duration = C_Container.GetItemCooldown(6948) end
        Probe("the Hearthstone (6948): in the bags, cooldown", ("%s, %s for %s s"):format(Answer(count) or "?",
              Answer(start) or "?", Answer(duration) or "?"))
        Probe("HasNewMail", HasNewMail and Answer(HasNewMail()) or nil)
        local box = (Session.Setting("mailbox") or {})[Session.myGUID or ""]
        Probe("the mailbox at your last visit", box and ("%d shown of %d"):format(box.shown, box.total) or "not opened yet")
        local art = Windows.HeaderArt or {}
        Probe("the experience bar's art", ("%s (%s)"):format(tostring(art.bar), art.barFound and "the game's bar"
              or "not found: the drawn bar"))
        Probe("header icons found", ("envelope %s"):format(tostring(art.mailFound)))
        -- 22 Dec 2026, Power and Pace: what the game answers about a weapon's temporary enchant (weapon poison), hand by
        -- hand, as the list C_Item gives or the older function; and what AllSet makes of it: the tree with the most
        -- points, a Rogue's poison, a Warlock's stones; and the ammo slot
        local function Enchants(hand)
            if not (C_Item and C_Item.GetWeaponEnchantInfo) then return "no C_Item.GetWeaponEnchantInfo" end
            local list = C_Item.GetWeaponEnchantInfo(hand)
            if Secret(list) or type(list) ~= "table" then return Answer(list) or "nothing" end
            local out = {}
            for _, e in ipairs(list) do
                out[#out + 1] = ("%s of type %s"):format(Answer(e.hasEnchant) or "?", Answer(e.enchantType) or "?")
            end
            return #out > 0 and table.concat(out, ", ") or "an empty list"
        end
        Probe("a temporary enchant on the main hand", Enchants(0))
        Probe("a temporary enchant on the off hand", Enchants(1))
        if GetWeaponEnchantInfo then
            Probe("GetWeaponEnchantInfo, main hand and off hand", ("%s, %s"):format(Answer((GetWeaponEnchantInfo())) or "none",
                  Answer((select(5, GetWeaponEnchantInfo()))) or "none"))
        end
        local fight = Players.Row(Session.myGUID, "fight")
        Probe("AllSet's fight row", fight and ("talent tree %s, poison main hand %s, off hand %s, Healthstone %s, Soulstone %s")
              :format(tostring(fight.tree), tostring(fight.main), tostring(fight.off), tostring(fight.healthstone),
                      tostring(fight.soulstone)))
        Probe("the ammo slot", ("item %s, count %s"):format(Answer(GetInventoryItemID and GetInventoryItemID("player", 0)) or "none",
              Answer(GetInventoryItemCount and GetInventoryItemCount("player", 0)) or "none"))
    end })

-- The run's first lines: what it ran on
local function Header()
    local h = {}
    local version, build, _, interface
    if GetBuildInfo then version, build, _, interface = GetBuildInfo() end
    h.allset = AllSet.Version or "?"
    h.client = version and ("%s (%s), interface %s"):format(tostring(version), tostring(build), tostring(interface)) or "?"
    h.locale = GetLocale and GetLocale() or "?"
    local scale = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    h.uiScale = ("%.2f"):format(scale)
    local pw, ph
    if GetPhysicalScreenSize then pw, ph = GetPhysicalScreenSize() end
    h.screen = pw and ("%d x %d"):format(pw, ph) or "?"
    h.uiSize = UIParent and ("%d x %d"):format(Round(UIParent:GetWidth()), Round(UIParent:GetHeight())) or "?"
    local n = GetNumGroupMembers and GetNumGroupMembers() or 0
    h.group = n == 0 and "alone" or (IsInRaid and IsInRaid() and ("raid of %d"):format(n) or ("party of %d"):format(n))
    -- the simulated party (C1): the run's players are made up, and its report says so
    if n == 0 and Tests.Simulating() then h.group, h.party = "alone, a simulated party of 5", "simulated" end
    -- Alone, and before any panel was opened, the cache doesn't hold you yet: read yourself first (found 6 Dec 2026: "Level ? ?")
    if Session.RefreshSelf then Session.RefreshSelf() end
    local class = Session.myGUID and Players.Get(Session.myGUID, "game.class")
    local level = Session.myGUID and Players.Get(Session.myGUID, "game.level")
    h.character = ("Level %s %s"):format(tostring(level or "?"), tostring(class or "?"))
    h.date = date and date("%Y-%m-%d %H:%M:%S") or ""
    h.started = time and time() or 0
    return h
end

-- Errors the game raised against AllSet during the run: taint ("AddOn action blocked") and blocked actions
local watch = CreateFrame("Frame")
watch:SetScript("OnEvent", function(_, event, addon, what)
    if not run then return end
    if event == "PLAYER_REGEN_DISABLED" then return Tests.SelfTestStop("a fight started") end
    if event == "SCREENSHOT_SUCCEEDED" or event == "SCREENSHOT_FAILED" then
        if event == "SCREENSHOT_FAILED" then run.shotsFailed = (run.shotsFailed or 0) + 1 end
        -- what the picture holds: its window still shown, a hover's tooltip still its place's (the report names a
        -- screenshot taken at the wrong moment)
        for _, w in ipairs(run.stepShot and run.shotWatch[run.stepShot] or {}) do
            w.s.seen = event == "SCREENSHOT_SUCCEEDED" and Visible(w.frame) and (not w.tipOf
                or (GameTooltip and Places.TipOwnedBy(w.tipOf))) and true or false
        end
        run.shotPending = nil
        return
    end
    run.blocked[#run.blocked + 1] = { event = event, addon = tostring(addon), what = tostring(what) }
end)
local WATCHED = { "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN", "PLAYER_REGEN_DISABLED", "SCREENSHOT_SUCCEEDED",
                  "SCREENSHOT_FAILED" }
local SHOT_GAP = 1.1      -- seconds between two screenshots
local SHOT_LIMIT = 3      -- seconds a step waits for its screenshot

-- The screens of earlier runs that this run lacks (Holger, 8 Dec 2026: a run alone replaced the group run's badges and
-- chat line, whose screenshot files stayed on disk with nothing pointing at them): the earlier run's screens with a
-- screenshot, without their pieces, each with the header of the run that took them, so the files still match.
-- Only of the same version's number (a screen of older code isn't the UI now), and a screen the new run took wins.
local EARLIER_MAX = 3
local function Number(v) return tostring(v or ""):match("^(%d+)") end
function Tests.EarlierScreens(prev, now)
    local out = {}
    if type(prev) ~= "table" or type(prev.header) ~= "table" or not now.header
        or Number(prev.header.allset) ~= Number(now.header.allset) then return out end
    local have = {}
    for _, s in ipairs(now.screens or {}) do have[s.name] = true end
    local runs = { { header = prev.header, screens = prev.screens } }
    for _, e in ipairs(prev.earlier or {}) do runs[#runs + 1] = e end
    for _, r in ipairs(runs) do
        -- every screenshot of a screen this run and the later ones lack (a window's hovers are many of one name)
        local kept, names = {}, {}
        for _, s in ipairs(r.screens or {}) do
            if s.shot and s.at and s.rect and not have[s.name] then
                kept[#kept + 1] = { name = s.name, shot = s.shot, at = s.at, rect = s.rect, place = s.place,
                                    group = s.group, kind = s.kind, state = s.state, phase = s.phase, seen = s.seen,
                                    names = s.names, unplaced = s.unplaced }
                names[s.name] = true
            end
        end
        for n in pairs(names) do have[n] = true end
        if #kept > 0 and #out < EARLIER_MAX then out[#out + 1] = { header = r.header, screens = kept } end
    end
    return out
end

-- The run's last lines (Holger, 8 Dec 2026): the screens on the list it took, each one it didn't and why (a screen it
-- should have taken is a Fail), and the states on the list no screenshot met
local MET_BY = { character = "characterOpen", worn = "wornMet", quest = "questMet",
                 questOther = "questOtherMet", partyQuest = "partyQuestMet", offline = "offlineMet", missing = "missingMet",
                 specialBag = "specialMet" }     -- the run's flags
local function NeedsMet(needs)
    if needs == "groupFrames" then return IsInGroup and IsInGroup() or false end
    if needs == "party" then
        for _, guid in ipairs(Others()) do if WithAllSet(guid) then return true end end
        return false
    end
    local flag = MET_BY[needs]
    return flag == nil or (run[flag] and true or false)
end
local function ScreenLines()
    local taken = {}
    for _, s in ipairs(run.screens) do if s.shot then taken[s.name] = true end end
    local n, notTaken = 0, {}
    for _, e in ipairs(Tests.SCREENS) do
        if taken[e.name] then n = n + 1
        elseif not NeedsMet(e.needs) then notTaken[#notTaken + 1] = ("%s, %s"):format(e.name, Tests.SCREEN_NEEDS[e.needs])
        elseif e.mouse then notTaken[#notTaken + 1] = ("%s, %s"):format(e.name, Tests.SCREEN_NEEDS[e.mouse])
        else Report(false, ("Screens: %s not taken"):format(e.name)) end
    end
    Report(true, ("Screens: %d of the %d on the list taken"):format(n, #Tests.SCREENS))
    if #notTaken > 0 then Skip(("Screens not taken: %s"):format(table.concat(notTaken, "; "))) end
    local owners, grades = {}, {}
    for _, k in ipairs(Tests.OWNER_ORDER) do
        if not run.met[k] then owners[#owners + 1] = Tests.OWNER_STATES[k] end
    end
    for _, g in ipairs(Tests.GRADE_STATES) do
        if not run.met[g] then grades[#grades + 1] = g end
    end
    local unmet = {}
    if #owners > 0 then unmet[#unmet + 1] = "whose panel, " .. table.concat(owners, ", ") end
    if #grades > 0 then unmet[#unmet + 1] = "grade, " .. table.concat(grades, ", ") end
    if #unmet > 0 then Skip(("States no screenshot met: %s"):format(table.concat(unmet, "; "))) end
end

-- The saved settings that change what a window shows (Holger's run of 376-alpha, 23 Dec 2026: the party panel's four
-- categories were folded from an earlier session, so five steps found nothing to check). The run sets each to its first
-- state and puts it back when it ends, is stopped, or after a /reload in the middle (the values are saved first, in
-- AllSetTests, as the names over players are). Window positions aren't here: a window takes its place when it opens.
Tests.RUN_SETTINGS = { "partyFolded", "questSections", "questFilters", "dungeonFolded", "motion", "rulesOff",
                       "durabilityMin", "requiredAdded", "requiredRemoved", "minimapHidden" }
local function CopyOf(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = CopyOf(x) end
    return out
end
-- Puts back what SettingsToFirst saved, if a run still owes it. Returns how many were put back
function Tests.RestoreSettings()
    local before = type(AllSetTests) == "table" and AllSetTests.settingsBefore
    if type(before) ~= "table" then return 0 end
    local n = 0
    for _, key in ipairs(Tests.RUN_SETTINGS) do
        if Session.SetSetting(key, CopyOf(before[key])) then n = n + 1 end
    end
    AllSetTests.settingsBefore = nil
    return n
end
-- Saves the settings (an earlier run's save wins: it holds the player's own), sets each to its first state
function Tests.SettingsToFirst()
    if type(AllSetTests) ~= "table" then AllSetTests = {} end
    if type(AllSetTests.settingsBefore) ~= "table" then
        local before = {}
        for _, key in ipairs(Tests.RUN_SETTINGS) do before[key] = CopyOf(Session.Setting(key)) end
        AllSetTests.settingsBefore = before
    end
    for _, key in ipairs(Tests.RUN_SETTINGS) do Session.SetSetting(key, nil) end
end
-- At load: a run that ended in a /reload or a logout put nothing back yet
local settingsWaiter = CreateFrame("Frame")
settingsWaiter:RegisterEvent("ADDON_LOADED")
settingsWaiter:SetScript("OnEvent", function(self, _, name)
    if name ~= ADDON then return end
    self:UnregisterEvent("ADDON_LOADED")
    Tests.RestoreSettings()
end)

local function Finish(stopped)
    if not run then return end
    if run.settingsSet then Tests.RestoreSettings() end
    -- the simulated party lives on after the run, and leaves 10 s after the last AllSet window closes
    if run.simulated then Tests.SimulationLevelCap(nil); Tests.SimulationHold(false) end
    for _, e in ipairs(WATCHED) do watch:UnregisterEvent(e) end
    local mine, others = {}, 0
    for _, b in ipairs(run.blocked) do
        if b.addon == "AllSet" or b.addon == ADDON then mine[#mine + 1] = ("%s, %s"):format(b.what, b.event)
        else others = others + 1 end
    end
    Report(#mine == 0, #mine == 0 and ("Taint and blocked actions: none of AllSet's or AllSet-Tests' during the run%s"):format(
        others > 0 and (", %d of other add-ons'"):format(others) or "") or ("Taint and blocked actions: %s"):format(List(mine)))
    if (run.shots or 0) > 0 then
        local failed = run.shotsFailed or 0
        Report(failed == 0, failed == 0 and ("Screenshots: %d, each taken with its window open"):format(run.shots)
            or ("Screenshots: %d of %d not taken"):format(failed, run.shots))
    end
    if run.namesHidden then
        local back, left = Tests.RestoreWorldNames()
        Report(left == 0, left == 0 and ("Names over players: off for the screenshots, %d settings put back"):format(back)
            or ("Names over players: %d settings put back, %d wait for the fight's end"):format(back, left))
    end
    if not stopped then ScreenLines() end
    if stopped then Report(false, ("Stopped at %s: %s; the results so far"):format(run.stepName or "the start", stopped)) end
    local counts = { pass = 0, fail = 0, skip = 0 }
    for _, r in ipairs(run.results) do counts[r.status] = counts[r.status] + 1 end
    run.counts = counts
    local saved = { format = 1, header = run.header, results = run.results, counts = counts, times = run.times,
                    screens = run.screens, probes = run.probes, blocked = run.blocked, shots = run.shots or 0,
                    sync = Tests.SyncReport(), character = Tests.CharacterFingerprint() }
    saved.earlier = Tests.EarlierScreens(AllSetTests, saved)
    saved.stoppedAt = stopped and (run.stepName or "the start") or nil
    saved.namesBefore = type(AllSetTests) == "table" and AllSetTests.namesBefore or nil    -- settings still waiting
    saved.shotTimes = type(AllSetTests) == "table" and AllSetTests.shotTimes or nil        -- purged runs' screenshots
    saved.ended = time and time() or nil
    AllSetTests = saved
    Tests.selfTest = saved
    local took = math.floor((GetTime and run.startedAt) and (GetTime() - run.startedAt) or 0)
    run = nil
    -- One answer in chat when it ends (Holger, 9 Dec 2026): the results stay in the window, chat says it ended and how
    local result = { { "took", Tests.Duration(took) } }
    if stopped then
        result[#result + 1] = { "at", saved.stoppedAt }
        result[#result + 1] = { "why", stopped }
    end
    result[#result + 1] = { "passed", tostring(counts.pass) }
    result[#result + 1] = { "failed", tostring(counts.fail) }
    result[#result + 1] = { "skipped", tostring(counts.skip) }
    result[#result + 1] = { "written", "at your next /reload" }
    Tests.Reply(stopped and "self test stopped" or "self test done", { { "result", result } })
    if Tests.ShowSelfTestResults then Tests.ShowSelfTestResults(saved) end
end

-- "2 min 14 s", "48 s"
function Tests.Duration(seconds)
    if seconds < 60 then return seconds .. " s" end
    return ("%d min %d s"):format(math.floor(seconds / 60), seconds % 60)
end

-- Stops the run in progress (a fight started), keeping what it found
function Tests.SelfTestStop(why) if run then Finish(why) end end

local function Clock() return debugprofilestop and debugprofilestop() or (GetTime and GetTime() * 1000) or 0 end

local RESULTS_LINE = { "results", "a window opens at the end" }
function Tests.SelfTest()
    if run then return Tests.Reply("self test still running", { { "run", { RESULTS_LINE } } }) end
    if InCombatLockdown and InCombatLockdown() then
        return Tests.Reply("no self test in combat", { { "run", { { "opens", "windows" }, { "again", "after the fight" } } } })
    end
    run = { results = {}, screens = {}, probes = {}, blocked = {}, times = {}, watched = (Tests.selfTestWatched or {}),
            steps = {}, pairs = {}, met = {}, shotWatch = {} }
    for k, s in ipairs(steps) do run.steps[k] = s end
    run.startedAt = GetTime and GetTime() or nil
    -- Alone, the simulated party stands in for one (Holger, 9 Dec 2026, refine/simulate-group: B5): started for the
    -- party steps and held while the run lasts, its replay paused, so the party stands still for the screenshots
    local alone = not (IsInGroup and IsInGroup())
    if alone and not Tests.Simulating() then
        Tests.SimulateGroup()
        Windows.HidePartyPanel()                -- each step opens what it shows
    end
    run.simulated = alone and Tests.Simulating()
    if run.simulated then Tests.SimulationHold(true) end
    -- about 85 screenshots alone, 125 in a party, 1.1 s apart (Holger, 8 Dec 2026: "how will I know in-game when
    -- a run is done?"); alone, the screens it skips are named (Holger, 9 Dec 2026)
    local members = Session.Roster and #Session.Roster() or 1
    local lines = { { "party", run.simulated and ("alone, %d simulated players"):format(members - 1)
                               or members > 1 and ("a party of %d"):format(members) or "alone" },
                    { "takes", "2 to 3 min, hands off" } }
    if alone then
        local skipped = 0
        for _, screen in ipairs(Tests.SCREENS or {}) do
            if screen.needs == "groupFrames" or (screen.needs == "party" and not run.simulated) then skipped = skipped + 1 end
        end
        if skipped > 0 then
            lines[#lines + 1] = { "skipped", ("%d %s a group"):format(skipped, skipped == 1 and "screen needs" or "screens need") }
        end
    end
    lines[#lines + 1] = RESULTS_LINE
    Tests.Reply("self test started", { { "run", lines } })
    Tests.selfTestWatched = run.watched
    run.shots = 0
    run.header = Header()
    -- the game's names over players and on nameplates off for the screenshots, put back when the run ends
    Tests.SettingsToFirst()
    run.settingsSet = true
    local hidden, why = Tests.HideWorldNames()
    if hidden then run.namesHidden = true
    else Skip(("Names over players: left on, %s"):format(why or "the game has no setting for them")) end
    for _, e in ipairs(WATCHED) do watch:RegisterEvent(e) end
    local i, waited, gating = 0, 0, false
    local Next, AfterShot
    function Next()
        if not run then return end
        local s
        if waited == 0 and not gating then
            i = i + 1
            s = run.steps[i]
            if not s then return Finish() end
            run.stepName = s.name
            if s.prepare then
                local ok, err = pcall(s.prepare)
                if not ok then
                    Report(false, ("%s: stopped while opening, %s"):format(s.name, tostring(err)))
                    return C_Timer.After(0, Next)
                end
            end
        else
            s = run.steps[i]
        end
        local okReady, ready = pcall(s.ready or function() return true end)
        -- a screenshot waits until nothing moves (value change animations, Motion.lua), but for a step that
        -- photographs the motion itself (moving)
        if okReady and ready and not s.moving and Windows.MotionIdle and not Windows.MotionIdle() then ready = false end
        if okReady and not ready and waited < (s.limit or STEP_LIMIT) then
            waited = waited + TICK
            return C_Timer.After(TICK, Next)
        end
        -- the game names a screenshot by the second and a later one overwrites an earlier one: at least SHOT_GAP
        -- seconds between two (found 6 Dec 2026: 5 shots became 3 files)
        if okReady and ready and run.lastShot and GetTime and GetTime() - run.lastShot < SHOT_GAP then
            gating = true
            return C_Timer.After(TICK, Next)
        end
        gating = false
        waited = 0
        local t0 = Clock()
        local ok, err = true, nil
        if not okReady then ok, err = false, ready
        elseif not ready then
            if s.timeout then ok, err = pcall(s.timeout)
            else Report(false, ("%s: not ready after %d s"):format(s.name, s.limit or STEP_LIMIT)) end
        else
            ok, err = pcall(s.check)
        end
        if not ok then Report(false, ("%s: stopped, %s"):format(s.name, tostring(err))) end
        AfterShot(s, t0)
    end
    -- the step's screenshot taken (or given up on), then its after() closes what it opened
    function AfterShot(s, t0, waitedShot)
        if not run then return end
        waitedShot = waitedShot or 0
        if run.shotPending and waitedShot < SHOT_LIMIT then
            return C_Timer.After(TICK, function() AfterShot(s, t0, waitedShot + TICK) end)
        end
        if run.shotPending then run.shotsFailed = (run.shotsFailed or 0) + 1 end
        run.shotPending, run.stepShot = nil, nil
        -- the steps it queued run next, its after() once they are done
        local queued = run.queue
        run.queue = nil
        if queued then
            if s.after then queued[#queued + 1] = { name = s.name, sub = true, check = function() end, after = s.after } end
            for k, q in ipairs(queued) do table.insert(run.steps, i + k, q) end
            if not s.sub then run.times[#run.times + 1] = { step = s.name, ms = Round(Clock() - t0) } end
            return C_Timer.After(0.1, Next)
        end
        if run and s.after then
            local okAfter, errAfter = pcall(s.after)
            if not okAfter then Report(false, ("%s: stopped, %s"):format(s.name, tostring(errAfter))) end
        end
        if run and not s.sub then run.times[#run.times + 1] = { step = s.name, ms = Round(Clock() - t0) } end
        C_Timer.After(0.1, Next)
    end
    Next()
end

-- AllSet-Tests' version: its toc's, "dev" in a checkout (as AllSet's own)
local function OwnVersion()
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local v = get and get(ADDON, "Version")
    if not v or v == "" or v:find("@", 1, true) then return "dev" end
    return v
end
Tests.VERSION = OwnVersion()

-- What AllSet-Tests keeps (AllSetTests) and how to say it: "11 Dec, 21:40"
local function When(t)
    if not (t and date) then return "?" end
    return ("%d %s"):format(tonumber(date("%d", t)) or 0, date("%b, %H:%M", t))
end
-- The runs AllSetTests holds: the last and the earlier runs' screens it carries
local function RunsOf(saved)
    if type(saved) ~= "table" or type(saved.header) ~= "table" then return {} end
    local runs = { saved }
    for _, e in ipairs(saved.earlier or {}) do runs[#runs + 1] = e end
    return runs
end
-- Each run's screenshots as scripts/selftest_report.py --purge finds them: the run's date and start, and the time
-- each screenshot was taken (the first screen of each shot), in the order taken
local function ShotTimes(r)
    local at, seen = {}, {}
    for _, s in ipairs(r.screens or {}) do
        if s.shot and s.at and not seen[s.shot] then seen[s.shot] = true; at[#at + 1] = { s.shot, s.at } end
    end
    table.sort(at, function(a, b) return a[1] < b[1] end)
    local out = {}
    for k, a in ipairs(at) do out[k] = a[2] end
    return { date = r.header.date, started = r.header.started, at = out }
end
-- How many screenshot files AllSet-Tests knows of: the runs' and those of runs purged since
function Tests.ShotCount(saved)
    local n = 0
    for _, r in ipairs(RunsOf(saved)) do n = n + #ShotTimes(r).at end
    for _, r in ipairs(type(saved) == "table" and saved.shotTimes or {}) do n = n + #(r.at or {}) end
    return n
end
local function Files(n) return ("%d %s"):format(n, n == 1 and "file" or "files") end
function Tests.StateBlock(saved)
    local items = {}
    if #RunsOf(saved) > 0 then
        local c = saved.counts or {}
        items[#items + 1] = { "last run", When(saved.header.started) }
        items[#items + 1] = { "results", ("%d passed, %d failed, %d skipped"):format(c.pass or 0, c.fail or 0, c.skip or 0) }
        if saved.earlier and #saved.earlier > 0 then
            items[#items + 1] = { "earlier runs", ("%d, their screens"):format(#saved.earlier) }
        end
        if saved.sync then items[#items + 1] = { "sync report", When(saved.ended or saved.header.started) } end
        if saved.character then items[#items + 1] = { "character fingerprint", When(saved.ended or saved.header.started) } end
    end
    local shots = Tests.ShotCount(saved)
    if shots > 0 then items[#items + 1] = { "screenshots taken", tostring(shots) } end
    if type(saved) == "table" and type(saved.namesBefore) == "table" and next(saved.namesBefore) then
        items[#items + 1] = { "names over players", "put back after the fight" }
    end
    if #items == 0 then items[1] = { "kept", "nothing" } end
    return { "state", items }
end

-- The commands (Holger, 12 Dec 2026): only `screenshot` starts the self test; `simulate` was `simulate-group`
Tests.COMMANDS = { { "screenshot", "runs the self test" }, { "simulate", "adds four simulated players" },
                   { "purge", "removes everything in state" } }
local function CommandsBlock()
    local items = {}
    for k, c in ipairs(Tests.COMMANDS) do items[k] = { c[1], c[2] } end
    return { "commands", items }
end
-- Edit distance (Levenshtein): how many letters to add, remove or change to make one word the other
function Tests.Distance(a, b)
    local row = {}
    for j = 0, #b do row[j] = j end
    for i = 1, #a do
        local prev = row[0]
        row[0] = i
        for j = 1, #b do
            local here = row[j]
            row[j] = math.min(row[j] + 1, row[j - 1] + 1, prev + (a:sub(i, i) == b:sub(j, j) and 0 or 1))
            prev = here
        end
    end
    return row[#b]
end
-- What was typed: "help" (nothing or help), a command's name, or nil, the word and the command closest to it (nil when
-- none is near: at most 4 letters off, or the word starts with a command or a command with the word, from 3 letters)
local NEAR = 4
function Tests.ParseCommand(msg)
    local word = tostring(msg or ""):lower():match("^%s*(.-)%s*$")
    if word == "" or word == "help" then return "help" end
    local best, bestD
    for _, c in ipairs(Tests.COMMANDS) do
        if word == c[1] then return c[1] end
        local d = Tests.Distance(word, c[1])
        if word:sub(1, #c[1]) == c[1] or (#word >= 3 and c[1]:sub(1, #word) == word) then d = 0 end
        if d <= NEAR and (not bestD or d < bestD) then best, bestD = c[1], d end
    end
    return nil, word, best
end

-- `/allset-tests purge` (Holger, 12 Dec 2026: at once, no question, no /reload): the names over players put back first
-- if a run still owes them, then AllSetTests emptied (the saved run, the earlier runs' screens, the sync report, the
-- character fingerprint). Add-ons can't delete files: the screenshots stay, and AllSetTests keeps only when each was
-- taken (shotTimes), so scripts/selftest_report.py --purge finds them after the next /reload too. A purge with only
-- those times left removes them.
function Tests.Purge()
    if run then return Tests.Reply("self test still running", { { "run", { RESULTS_LINE } } }) end
    local saved = type(AllSetTests) == "table" and AllSetTests or {}
    local _, left = Tests.RestoreWorldNames()
    Tests.RestoreSettings()
    local runs, times = RunsOf(saved), saved.shotTimes or {}
    local owed = left > 0 and AllSetTests.namesBefore or nil
    if #runs == 0 and #times == 0 then
        if not owed then AllSetTests = nil end
        return Tests.Reply("nothing to purge", { Tests.StateBlock(AllSetTests) })
    end
    local shots = Tests.ShotCount(saved)
    local removed, keep = {}, {}
    if #runs > 0 then
        for _, r in ipairs(times) do keep[#keep + 1] = r end
        for _, r in ipairs(runs) do
            local t = ShotTimes(r)
            if #t.at > 0 then keep[#keep + 1] = t end
        end
        removed[#removed + 1] = { "runs", ("%d, the last %s"):format(#runs, When(saved.header.started)) }
        if saved.sync then removed[#removed + 1] = { "sync report", When(saved.ended or saved.header.started) } end
        if saved.character then
            removed[#removed + 1] = { "character fingerprint", When(saved.ended or saved.header.started) }
        end
    else
        removed[#removed + 1] = { "screenshot times", Files(shots) }
    end
    local notRemoved = {}
    if shots > 0 then
        notRemoved[#notRemoved + 1] = { "screenshots", Files(shots) .. ", in your Screenshots folder" }
        notRemoved[#notRemoved + 1] = { "remove them", #keep > 0 and "selftest_report.py --purge" or "by hand" }
    end
    if owed then notRemoved[#notRemoved + 1] = { "names over players", "put back after the fight" } end
    AllSetTests = (#keep > 0 or owed) and { shotTimes = #keep > 0 and keep or nil, namesBefore = owed } or nil
    Tests.selfTest = nil
    local blocks = { { "removed", removed } }
    if #notRemoved > 0 then blocks[#blocks + 1] = { "not removed", notRemoved } end
    blocks[#blocks + 1] = { "written", { { "AllSet-Tests.lua", "at your next /reload" } } }
    Tests.Reply("purged", blocks)
end

-- /allset-tests, registered by AllSet-Tests itself (Holger, 8 Dec 2026: AllSet doesn't know it). It runs only on the
-- AllSet version it was built with: the two zips of one release carry the same version.
SLASH_ALLSETTESTS1 = "/allset-tests"
-- `/allset-tests` (or help): the commands and what AllSet-Tests keeps; a typo: the closest command and the commands;
-- screenshot runs the self test, simulate fills your party with four simulated players (SimulateGroup.lua), purge
-- removes what AllSet-Tests keeps. The two that run AllSet's code refuse another AllSet version.
SlashCmdList.ALLSETTESTS = function(msg)
    local cmd, word, near = Tests.ParseCommand(msg)
    if cmd == "help" then
        return Tests.Reply(Tests.VERSION, { CommandsBlock(), Tests.StateBlock(AllSetTests) })
    elseif not cmd then
        return Tests.Reply(('no command "%s"%s'):format(word:gsub("|", "||"), near and (". Did you mean %s?"):format(near) or ""),
            { CommandsBlock() })
    elseif cmd == "purge" then
        return Tests.Purge()
    end
    if Tests.VERSION ~= AllSet.Version then
        return Tests.Reply(("no %s: versions differ"):format(cmd), { { "versions", {
            { "AllSet-Tests", Tests.VERSION }, { "AllSet", tostring(AllSet.Version) },
            { "install", "both from the same release" } } } })
    end
    if cmd == "simulate" then return Tests.SimulateCommand() end
    Tests.SelfTest()
end
