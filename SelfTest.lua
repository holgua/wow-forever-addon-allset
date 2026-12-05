-- /allset selftest: AllSet looks at its own screens in the real game and says in chat what is wrong. It opens
-- your details panel, your bag window and your talent window for a moment, then the debug panel's tabs, asks you to open the character
-- window (it never opens or closes the game's windows itself: that taints them), reads back where the game put each
-- frame, and checks what the test client can't: the game's own frames (group frames, the character sheet, the
-- minimap), its textures, and the 3D character.
-- "/allset selftest shots" also takes a screenshot of each screen (the game's Screenshots folder).
-- Display only: it reads frames and changes nothing but what it opens and closes again.
local _, ns = ...
local PR = ns.PR

local results, shots, running

local function Report(ok, text) results[#results + 1] = { ok = ok and true or false, text = text } end

-- Where a frame or region is on screen, in screen pixels: { left, bottom, right, top }, or nil
local function Rect(o)
    if not (o and o.GetRect) then return nil end
    local l, b, w, h = o:GetRect()
    if not (l and b and w and h) then return nil end
    local s = o.GetEffectiveScale and o:GetEffectiveScale() or 1
    return { l * s, b * s, (l + w) * s, (b + h) * s }
end
local function Overlap(a, b, slack)
    return math.min(a[3], b[3]) - math.max(a[1], b[1]) > slack and math.min(a[4], b[4]) - math.max(a[2], b[2]) > slack
end
local function Inside(a, b, slack)
    return a[1] >= b[1] - slack and a[2] >= b[2] - slack and a[3] <= b[3] + slack and a[4] <= b[4] + slack
end
local function Visible(o) return o and o.IsVisible and o:IsVisible() end
local function Secret(v) return issecretvalue and issecretvalue(v) end

-- Every shown frame and region below a frame
local function Walk(frame, onFrame, onRegion)
    if not Visible(frame) then return end
    onFrame(frame)
    if frame.GetRegions then
        for i = 1, select("#", frame:GetRegions()) do
            local r = select(i, frame:GetRegions())
            if Visible(r) then onRegion(r, frame) end
        end
    end
    if frame.GetChildren then
        for i = 1, select("#", frame:GetChildren()) do Walk(select(i, frame:GetChildren()), onFrame, onRegion) end
    end
end

local function Plain(t) return (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
-- What is wrong with a text a player reads, or nil
local function TextFault(t)
    t = Plain(t)
    if t:find("%-0%f[^%d.,]") or t:find("%-0[.,]0+%f[^%d]") then return "minus zero" end
    if t:find("%f[%a]nil%f[%A]") then return "nil" end
    if t:find("%f[%a][Nn]a[Nn]%f[%A]") or t:find("%f[%a]inf%f[%A]") or t:find("#IND") or t:find("#INF") then
        return "not a number"
    end
    if t:find("table: ") or t:find("function: ") then return "a Lua value" end
    if t:find("%%[-+#0-9.]*[dsfgiqx]") then return "a format code" end
    if (t:find("%.%.%.") or t:find("\226\128\166")) and t ~= "Checking..." then return "an ellipsis" end
end
-- How full a bar should be for the number on it, or nil when AllSet has no such bar
local function Expected(t, hi)
    t = Plain(t)
    local free, total = t:match("^(%d+) / (%d+) free$")
    if free then return total + 0 > 0 and (total - free) / total or 0 end
    local pct = t:match("^(%d+)%%$")
    if pct then return pct / 100 end
    local left = t:match("^(%d+) left$")
    if left then return hi > 0 and math.min(left + 0, hi) / hi or 0 end
end

-- A frame's texts, bars, textures and same-size neighbours, checked; returns how many of each were looked at
local function CheckFrame(name, frame)
    local texts, bars, atlases, frames = {}, {}, {}, {}
    local textFaults, barFaults, atlasFaults, overlaps = {}, {}, {}, {}
    Walk(frame, function(f)
        if f.IsObjectType and f:IsObjectType("StatusBar") then bars[#bars + 1] = f end
        frames[#frames + 1] = f
    end, function(r)
        if r.IsObjectType and r:IsObjectType("FontString") then
            local t = r:GetText()
            if t and not Secret(t) and t ~= "" then
                texts[#texts + 1] = r
                local fault = TextFault(t)
                if fault then textFaults[#textFaults + 1] = ("%s in \"%s\""):format(fault, Plain(t)) end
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
        if text and lo and hi and v and hi > lo and not Secret(v) then
            local want = Expected(text, hi)
            local share = (v - lo) / (hi - lo)
            if want and math.abs(share - want) > 0.015 then
                barFaults[#barFaults + 1] = ("\"%s\" on a bar %d%% full"):format(Plain(text), math.floor(share * 100 + 0.5))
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
    for i = 1, #texts do
        local ra = Rect(texts[i])
        for j = i + 1, #texts do
            local rb = Rect(texts[j])
            if ra and rb and Overlap(ra, rb, 1) then
                overlaps[#overlaps + 1] = ("\"%s\" over \"%s\""):format(Plain(texts[i]:GetText()), Plain(texts[j]:GetText()))
            end
        end
    end
    local function List(t) return table.concat(t, "; ", 1, math.min(#t, 3)) .. (#t > 3 and ("; and %d more"):format(#t - 3) or "") end
    Report(#textFaults == 0, #textFaults == 0 and ("%s: %d texts, none shows minus zero, nil or an ellipsis"):format(name, #texts)
        or ("%s: %s"):format(name, List(textFaults)))
    if #bars > 0 then
        Report(#barFaults == 0, #barFaults == 0 and ("%s: %d bars, each as full as its number says"):format(name, #bars)
            or ("%s: %s"):format(name, List(barFaults)))
    end
    Report(#overlaps == 0, #overlaps == 0 and ("%s: nothing overlaps"):format(name)
        or ("%s: overlapping, %s"):format(name, List(overlaps)))
    if #atlases > 0 and C_Texture and C_Texture.GetAtlasInfo then
        Report(#atlasFaults == 0, #atlasFaults == 0 and ("%s: %d textures, the game knows each"):format(name, #atlases)
            or ("%s: textures the game doesn't know, %s"):format(name, List(atlasFaults)))
    end
    local r, screen = Rect(frame), Rect(UIParent)
    if r and screen then
        Report(Inside(r, screen, 1), ("%s: %s the screen"):format(name, Inside(r, screen, 1) and "inside" or "not inside"))
    end
end

local function Shot() if shots and Screenshot then Screenshot(); shots = shots + 1 end end

-- The steps, each run after the one before has had time to draw
local steps = {}
steps[#steps + 1] = function()
    -- Badges: one on every group member's group frame, inside it, right below its role icon, taking no mouse input
    if not (IsInGroup and IsInGroup()) then
        Report(true, "Badges: not in a group, not looked at")
        return 0
    end
    local n, bad = 0, {}
    for guid in PR.EachPlayer() do
        local b = PR.BadgeFor and PR.BadgeFor(guid)
        local who = PR.Get(guid, "game.name") or guid
        if not Visible(b) then
            bad[#bad + 1] = ("%s has none"):format(who)
        else
            n = n + 1
            local rb, ru = Rect(b), Rect(b:GetParent())
            if not (rb and ru and Inside(rb, ru, 1)) then bad[#bad + 1] = ("%s's sticks out of the frame"):format(who) end
            local role = b:GetParent().roleIcon
            local rr = role and Rect(role)
            if rr and rb and rb[4] > rr[2] + 0.5 then bad[#bad + 1] = ("%s's covers the role icon"):format(who) end
            if b:IsMouseEnabled() or b.mark:IsMouseEnabled() then bad[#bad + 1] = ("%s's takes the mouse"):format(who) end
        end
    end
    Report(#bad == 0, #bad == 0 and ("Badges: on %d group frames, each inside its frame below the role icon, no mouse"):format(n)
        or ("Badges: %s"):format(table.concat(bad, "; ")))
    Shot()
    return 0.3
end
steps[#steps + 1] = function()
    -- The minimap button: on the minimap's edge
    local b = PR.MinimapButton and PR.MinimapButton()
    if PR.Setting("minimapHidden") then
        Report(true, "Minimap button: hidden, not looked at")
    elseif not Visible(b) then
        Report(false, "Minimap button: not shown")
    else
        local rb, rm = Rect(b), Rect(Minimap)
        if rb and rm then
            local dx, dy = (rb[1] + rb[3] - rm[1] - rm[3]) / 2, (rb[2] + rb[4] - rm[2] - rm[4]) / 2
            local d, radius = math.sqrt(dx * dx + dy * dy), (rm[3] - rm[1]) / 2
            local onEdge = d >= radius - 25 and d <= radius * 1.5 + 25
            Report(onEdge, onEdge and "Minimap button: on the minimap's edge"
                or ("Minimap button: %d px from the minimap's centre, its edge is at %d"):format(d, radius))
        else
            Report(false, "Minimap button: no place on screen")
        end
    end
    return 0
end
-- The character window: the player opens it. AllSet never shows or hides it itself: the game's own code it runs on
-- show and hide then runs tainted by AllSet and fails on secret values (Holger in game, 4 Dec 2026: ToggleCharacter
-- from here broke the player frame's health text). It waits up to WAIT_FOR_WINDOW seconds for the window.
local WAIT_FOR_WINDOW, waited, asked = 20, 0, false
steps[#steps + 1] = function()
    if not CharacterFrame then
        Report(true, "Character window: the game has none, not looked at")
        return 0
    end
    if CharacterFrame:IsShown() then return 0.5 end
    if not asked then
        asked = true
        PR.Print(("Open your character window (C) to check AllSet's tab; the test goes on without it in %d s.")
            :format(WAIT_FOR_WINDOW))
    end
    if waited >= WAIT_FOR_WINDOW then
        Report(true, ("Character window: not opened within %d s, not looked at"):format(WAIT_FOR_WINDOW))
        return 0
    end
    waited = waited + 0.25
    return 0.25, true
end
steps[#steps + 1] = function()
    if not (CharacterFrame and CharacterFrame:IsShown()) then return 0 end
    -- AllSet's side tab: shown, below the last of the game's side tabs (Forever's are Frames, not Buttons: until
    -- 0.79-alpha this check looked for Buttons and said "0 side tabs found"), touching none of them; with none, on the
    -- window's right edge
    local tab = PR.CharacterTab and PR.CharacterTab()
    local tabs = PR.CharacterSideTabs and PR.CharacterSideTabs(CharacterFrame) or {}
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
        local size = rl and ("%d x %d"):format(math.floor(rl[3] - rl[1] + 0.5), math.floor(rl[4] - rl[2] + 0.5)) or "?"
        Report(same, same and ("Character window: AllSet's side tab as big as the game's (%s)"):format(size)
            or ("Character window: AllSet's side tab %d x %d, the game's %s"):format(
                math.floor(rt[3] - rt[1] + 0.5), math.floor(rt[4] - rt[2] + 0.5), size))
    else
        local ok = rw and math.abs(rt[1] - rw[3]) <= 2
        Report(ok, ok and "Character window: no side tabs found, AllSet's side tab on the window's right edge"
            or "Character window: no side tabs found, AllSet's side tab not on the window's right edge")
    end
    -- Lit while your details panel is open: the lit art adds light or is the game's own selected frame, never a
    -- texture laid over the icon (until 0.97-alpha a black square with a yellow edge, Holger's screenshot, 4 Dec 2026)
    if Visible(tab) and rt then
        local lit = tab.GetCheckedTexture and tab:GetCheckedTexture()
        local ok = not (type(lit) == "table" and lit.GetBlendMode and lit:GetBlendMode() ~= "ADD"
            and not (lit.GetAtlas and lit:GetAtlas()))
        Report(ok, ok and "Character window: AllSet's side tab lit keeps its icon visible"
            or "Character window: AllSet's side tab lit covers its icon")
    end
    local button = _G.AllSetCharacterButton
    if button then
        local rb = Rect(button)
        local ok = Visible(button) and rb and rw and Inside(rb, rw, 1)
        Report(ok, ok and "Character window: AllSet's button on the character sheet"
            or "Character window: AllSet's button not shown inside the window")
    end
    Shot()
    return 0.2
end
steps[#steps + 1] = function()
    PR.ShowOwnDetailsPanel()
    PR.RefreshDetailsPanel()
    return 0.6
end
-- The 3D character: it must not be hidden for a moment while the panel redraws (the game reloads it: a black frame)
local hides, watched = 0, {}
local function CountHide() if running then hides = hides + 1 end end
local function Model(frame)
    local found
    Walk(frame, function(f) if not found and f.IsObjectType and f:IsObjectType("PlayerModel") then found = f end end,
        function() end)
    return found
end
steps[#steps + 1] = function()
    local f = PR.detailsPanel
    if not Visible(f) then
        Report(false, "Details panel: didn't open")
        return 0
    end
    CheckFrame("Details panel", f)
    -- Each paper doll slot in the frame of the game's own character window (Holger, 3 Dec 2026: Forever's bronze ones
    -- with gold studs): the grey retail frames only when the game has neither a slot button to read nor Forever's slot
    -- atlas (0.75 to 0.90-alpha drew them on Forever, Holger's screenshot, 4 Dec 2026)
    if PR.DollFrameSource and PR.GAME_SLOT then
        local atlas = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(PR.GEAR_SLOT_ATLAS) and true
        local grey, n = {}, 0
        for slot = 1, 19 do
            local source = PR.DollFrameSource(slot)
            if source ~= "retail" then n = n + 1
            elseif atlas or _G[PR.GAME_SLOT[slot]] then grey[#grey + 1] = PR.SlotName(slot) end
        end
        if #grey > 0 then
            Report(false, ("Equipment slots: %d in the grey retail frame, not the character window's: %s")
                :format(#grey, table.concat(grey, ", ")))
        elseif n > 0 then
            Report(true, ("Equipment slots: %d in the character window's frame"):format(n))
        else
            Report(true, "Equipment slots: the game has no slot frames of its own, not looked at")
        end
    end
    -- Weapon skills: every class starts with a weapon, so knowing none means the game doesn't know the proficiency
    -- spells AllSet reads (Classic's IDs, PR.WEAPON_SKILLS)
    local me = PR.myGUID
    local row = me and PR.Row(me, "weaponSkills")
    local have, total = PR.WeaponSkillCounts(PR.Get(me, "game.classFile"), row)
    if not (row and row.known) then
        Report(false, "Weapon skills: the game didn't say which weapons you know")
    elseif not have then
        Report(true, "Weapon skills: AllSet has no weapon list for your class, not looked at")
    else
        Report(have > 0, ("Weapon skills: the game says you know %d of your class's %d weapons"):format(have, total)
            .. (have > 0 and "" or ", but every class starts with one"))
    end
    Shot()
    local m = Model(f)
    hides = 0
    local o = m
    while o and o ~= f do
        if not watched[o] and o.HookScript then o:HookScript("OnHide", CountHide); watched[o] = true end
        o = o:GetParent()
    end
    return m and 2 or 0
end
steps[#steps + 1] = function()
    local m = Model(PR.detailsPanel)
    if m then
        Report(hides == 0 and Visible(m), hides == 0 and "3D character: on screen through 4 redraws, never hidden"
            or ("3D character: hidden %d times in 2 s while the panel redrew (it flickers)"):format(hides))
    else
        Report(true, "3D character: not shown for you (the class crest instead), not looked at")
    end
    -- the bag window, as a click on your Bags row opens it
    if PR.ToggleBagWindow and PR.detailsPanel.guid then PR.ToggleBagWindow("") end
    return 0.6
end
steps[#steps + 1] = function()
    local f, panel = PR.bagWindow, PR.detailsPanel
    if f then
        if not Visible(f) then
            Report(false, "Bag window: didn't open")
        else
            CheckFrame("Bag window", f)
            local rb, rp = Rect(f), Rect(panel)
            local ok = rb and rp and not Overlap(rb, rp, 1)
            Report(ok, ok and "Bag window: beside the details panel" or "Bag window: over the details panel")
            Shot()
        end
    end
    -- the talent window, as a click on your Unspent talent points row opens it
    if PR.ToggleTalentWindow and PR.detailsPanel.guid then PR.ToggleTalentWindow() end
    return 0.6
end
-- Your talent trees as AllSet reads them from the game (the talents row): every tab with talents, no two talents in
-- one place (the tier and column worked out from posX/posY); then the window; then, for each other class in the
-- group whose trees are here, whether this client's game has their talents' icons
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
steps[#steps + 1] = function()
    local me = PR.myGUID
    local fault, n = TalentFaults(me and PR.Row(me, "talents"))
    Report(not fault, fault and ("Talent trees: " .. fault)
        or ("Talent trees: %d tabs, %d talents read from the game"):format(#PR.Row(me, "talents").trees, n))
    local f, panel = PR.talentWindow, PR.detailsPanel
    if f then
        if not Visible(f) then
            Report(false, "Talent window: didn't open")
        else
            CheckFrame("Talent window", f)
            local rt, rp = Rect(f), Rect(panel)
            local ok = rt and rp and not Overlap(rt, rp, 1)
            Report(ok, ok and "Talent window: beside the details panel" or "Talent window: over the details panel")
            Shot()
        end
    end
    local myClass = me and PR.Get(me, "game.classFile")
    local done = {}
    for guid in PR.EachPlayer() do
        local class = PR.Get(guid, "game.classFile")
        local row = guid ~= me and PR.Row(guid, "talents")
        if class and class ~= myClass and not done[class] and row and row.known and #row.trees > 0 then
            done[class] = true
            PR.RefreshSpellIcons(guid)
            local icons, have, total = PR.Get(guid, "game.spellIcons"), 0, 0
            for _, tree in ipairs(row.trees) do
                for _, t in ipairs(tree.talents) do
                    total = total + 1
                    if t.spellID and icons and icons[t.spellID] then have = have + 1 end
                end
            end
            Report(have == total, ("Talent icons of another class (%s): %d of %d"):format(class, have, total))
        end
    end
    PR.HideDetailsPanel()
    return 0
end

-- The debug panel (/allset debug): each of its tabs, for yourself; it is left as it was (closed, or open on its tab)
local debugWas
for _, tab in ipairs(PR.DEBUG_TABS) do
    steps[#steps + 1] = function()
        local f = PR.debugPanel
        if tab == PR.DEBUG_TABS[1] then
            debugWas = { shown = f:IsShown(), guid = f.guid, tab = f.topTab }
            local me = PR.RefreshSelf()
            if not me then
                Report(false, "Debug panel: the game doesn't know you yet")
                return 0
            end
            if not f:IsShown() or f.guid ~= me then PR.ShowDebugPanel(me) end
        end
        PR.ShowDebugTab(tab)
        PR.RefreshDebugPanel()
        return 0.6
    end
    steps[#steps + 1] = function()
        local f = PR.debugPanel
        if not Visible(f) then
            Report(false, ("Debug panel, %s tab: didn't open"):format(tab))
            return 0
        end
        CheckFrame(("Debug panel, %s tab"):format(tab), f)
        Shot()
        if tab == PR.DEBUG_TABS[#PR.DEBUG_TABS] and debugWas then
            if debugWas.tab then PR.ShowDebugTab(debugWas.tab) end
            if not debugWas.shown then PR.HideDebugPanel()
            elseif debugWas.guid and debugWas.guid ~= f.guid then PR.ShowDebugPanel(debugWas.guid) end
            debugWas = nil
        end
        return 0
    end
end

local function Finish()
    running = false
    local failed = 0
    PR.Print(("Self-test, %d checks:"):format(#results))
    for _, r in ipairs(results) do
        if not r.ok then failed = failed + 1 end
        PR.Print((r.ok and "|cff40ff40Pass|r " or "|cffff4040Fail|r ") .. r.text)
    end
    PR.Print(("%d passed, %d failed."):format(#results - failed, failed)
        .. (shots and shots > 0 and (" Screenshots: %d, in the game's Screenshots folder."):format(shots) or ""))
    PR.selfTest = results
end

function PR.SelfTest(arg)
    if running then return PR.Print("The self-test is still running.") end
    if InCombatLockdown and InCombatLockdown() then
        return PR.Print("No self-test in combat: it opens windows. Try again after the fight.")
    end
    results, running, waited, asked = {}, true, 0, false
    shots = (arg == "shots") and 0 or nil
    local i = 0
    local function Next()
        i = i + 1
        if not steps[i] then return Finish() end
        local ok, wait, again = pcall(steps[i])
        if not ok then Report(false, ("Step %d stopped: %s"):format(i, tostring(wait))); wait, again = 0, false end
        if again then i = i - 1 end             -- the step waits for something and runs again
        C_Timer.After(wait or 0, Next)
    end
    Next()
end
