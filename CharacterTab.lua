-- Layer: presentation
-- AllSet: a tab of its own on the character window, below the game's side tabs (Holger, 3 Dec 2026; it showed there
-- in 0.78-alpha, was removed in 0.79-alpha on an in-game check that couldn't find Forever's tabs, and is back, Holger,
-- 4 Dec 2026: "BRING IT BACK"). It looks like the tab above it (Holger, 4 Dec 2026: until 0.96-alpha a 32 px classic
-- tab, smaller than Forever's): as big as Forever's last side tab, in the same art (LargeSideTabButtonTemplate, read
-- from that tab: its Background, Mask, SelectedTexture and HighlightTexture atlases), AllSet's icon cut by the mask
-- like theirs; without side tabs or their art, the classic 32 px tab (SpellBook-SkillLineTab). A click opens the AllSet
-- window on its Details tab, the party's (Holger, 23 Dec 2026: it opened your own details panel until then), right of the
-- side tabs and lights the tab; a second click closes it. Display only: it decides nothing,
-- reads no player state, and never shows, hides or changes the character window or its tabs (that taints them: secret
-- values then fail in the game's own code).
local _, ns = ...
local PR = ns.PR

local ICON = "Interface\\AddOns\\AllSet\\Media\\AllSet"
local SIZE = 32
local SLACK = 8                    -- how far off the window's right edge a side tab may start
local MIN_SIZE, MAX_SIZE = 20, 80  -- a side tab is about this big
local MAX_ASPECT = 1.5             -- and about square (Forever's are a little taller than wide)
local MAX_GAP = 8                -- below the last tab: as far as the tabs are apart, never over it
-- Forever's side tabs, used until the character window has shown them: 55 x 55 and 2 apart (the game's files, 23 Dec
-- 2026; 56.8 from tab to tab on Holger's screenshots, 22 Dec). 44 x 50 and 7 until 362-alpha: as far from tab to tab,
-- but the AllSet window's tabs moved 5 right once the character window had been open
local FALLBACK = { w = 55, h = 55, gap = 2 }
local seen                         -- { w, h, gap } read from Forever's last tabs, once the window has shown them
local LOW = 36                     -- with no side tabs: this far above the window's bottom right
local BG_TOP = 11                  -- the classic tab's art reaches this far above the tab: kept clear of the last one
-- Forever's side tabs (Blizzard_SharedXML's LargeSideTabButtonTemplate and SidePanelTabButtonMixin, read 4 Dec 2026):
-- the tab as wide as the common-sidetab atlas and 5 px less tall, each piece of art centred at its atlas size, the icon
-- 50 px (CharacterFrameModeSideTabTemplate's fillToInterior), its edge trimmed, 4 px left of the centre (Forever's own; 3
-- until 362-alpha), 1 px right and down while pressed
local ART = { Background = "common-sidetab", Mask = "common-sidetab-mask", SelectedTexture = "common-sidetab-selected",
              HighlightTexture = "common-sidetab-hover" }
local ICON_SIZE, ICON_X, ICON_TRIM = 50, -4, 0.03125

local tab
local placedBelow, placedCount      -- the last side tab AllSet sits below, and how many there were

-- How a frame's coordinates compare with the window's (a tab column may have a scale of its own)
local function Scale(f, window)
    if f.GetEffectiveScale and window.GetEffectiveScale then
        local a, b = f:GetEffectiveScale(), window:GetEffectiveScale()
        if a and b and b > 0 then return a / b end
    end
    return 1
end

-- A shown frame that takes clicks and is laid out. Forever's side tabs are plain Frames that take clicks
-- (LargeSideTabButtonTemplate in CharacterFrame.ModeTabs, not Buttons): until 0.79-alpha AllSet looked only for Buttons,
-- found none on Forever, and an in-game check said "0 side tabs found"
local function IsShownTab(b)
    if type(b) ~= "table" or b == tab or not (b.IsObjectType and b.IsShown and b.GetTop) then return false end
    if not (b:IsObjectType("Button") or (b:IsObjectType("Frame") and b.IsMouseEnabled and b:IsMouseEnabled())) then
        return false
    end
    return b:IsShown() and b:GetTop() ~= nil
end

-- A shown tab about square that starts at the window's right edge, within its height
local function IsSideTab(b, window)
    if not IsShownTab(b) then return false end
    local l, r, t, bt = b:GetLeft(), b:GetRight(), b:GetTop(), b:GetBottom()
    local wr, wt, wb = window:GetRight(), window:GetTop(), window:GetBottom()
    if not (l and r and t and bt and wr and wt and wb) then return false end
    local k = Scale(b, window)
    l, r, t, bt = l * k, r * k, t * k, bt * k
    local w, h = r - l, t - bt
    return l >= wr - SLACK and l <= wr + SLACK and w >= MIN_SIZE and w <= MAX_SIZE and h >= MIN_SIZE and h <= MAX_SIZE
           and math.max(w, h) <= MAX_ASPECT * math.min(w, h) and t <= wt + SLACK and bt >= wb - SLACK
end

-- The side tabs shown, top to bottom. Forever keeps its own list (CharacterFrame.ModeTabs.Tabs, three levels below the
-- window); otherwise the window's frames that look like side tabs, four levels deep
local found = {}
local function Collect(window, depth, ...)
    for i = 1, select("#", ...) do
        local c = select(i, ...)
        if IsSideTab(c, window) then found[#found + 1] = c
        elseif depth < 4 and c.GetChildren then Collect(window, depth + 1, c:GetChildren()) end
    end
end
local function ByTop(a, b) return a:GetTop() * Scale(a, CharacterFrame or a) > b:GetTop() * Scale(b, CharacterFrame or b) end
function PR.CharacterSideTabs(window)
    for i = #found, 1, -1 do found[i] = nil end
    if not (window and window.GetChildren) then return found end
    local list = type(window.ModeTabs) == "table" and window.ModeTabs.Tabs
    if type(list) == "table" then
        for _, b in pairs(list) do if IsShownTab(b) then found[#found + 1] = b end end
    end
    if #found == 0 then Collect(window, 1, window:GetChildren()) end
    table.sort(found, ByTop)
    return found
end

-- The AllSet window shows its Details tab (WindowTabs.lua)
local function DetailsOpen()
    return PR.WindowTab() == "party"
end

-- Where the window opens from this tab, unless the player has moved it: its top left at the top right of the game's side
-- tabs (CharacterFrame.ModeTabs, Forever's column of them), the character window's right edge without them. Reads where
-- they are, changes nothing on them
local function OpenPlace()
    if PR.Setting("partyPanelPos") then return nil end
    local tabs = CharacterFrame and type(CharacterFrame.ModeTabs) == "table" and CharacterFrame.ModeTabs
    local a = tabs and tabs.GetRight and tabs or CharacterFrame
    local r, t = a and a.GetRight and a:GetRight(), a and a.GetTop and a:GetTop()
    if not (r and t) or PR.Secret(r) or PR.Secret(t) then return nil end
    local k = Scale(a, UIParent)
    return { x = math.floor(r * k + 0.5), y = math.floor(t * k + 0.5) }
end

-- Below the last side tab shown, at its left edge, its art as far from it as the tabs are apart; with none, low on
-- the window's right edge
local function Place(window, tabs)
    local last, prev = tabs[#tabs], tabs[#tabs - 1]
    placedBelow, placedCount = last, #tabs
    tab:ClearAllPoints()
    if not last then
        tab:SetPoint("BOTTOMLEFT", window, "BOTTOMRIGHT", 0, LOW)
        return
    end
    local gap = seen and seen.gap or FALLBACK.gap
    if prev and prev:GetBottom() and last:GetTop() then
        gap = math.min(MAX_GAP, math.max(0, (prev:GetBottom() - last:GetTop()) * Scale(last, window)))
        local w, h = last:GetSize()
        if w and h and w > 0 and h > 0 and not (seen and seen.w == w and seen.h == h and seen.gap == gap) then
            seen = { w = w, h = h, gap = gap }
            PR.Call("PlaceWindowTabs")      -- the AllSet window's tabs follow, shown or not (Core.lua)
        end
    end
    tab:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -(gap + (tab.modern and 0 or BG_TOP)))
end

-- Forever's side tab size and the gap between its tabs: as measured once the character window has shown them (kept for
-- the session), else what they measured on 22 Dec 2026. One table, never changed by the caller; the AllSet window's
-- side tabs (WindowTabs.lua) use it to be spaced like the game's
function PR.ForeverTabMetrics() return seen or FALLBACK end

-- The art of the game's side tab, read from one of them: an atlas name per piece, nil when it has none (no template)
local function GameArt(model)
    local bg = model and type(model.Background) == "table" and model.Background.GetAtlas and model.Background:GetAtlas()
    if not bg then return nil end
    local art = {}
    for key, default in pairs(ART) do
        local t = type(model[key]) == "table" and model[key]
        art[key] = t and t.GetAtlas and t:GetAtlas() or default
    end
    return art
end

-- Lit while the AllSet window shows its Details tab: the game's selected art, or the classic checked look
local function Light(b, on)
    b:SetChecked(on)
    if b.modern then b.selected:SetShown(on) end
end

-- Forever's look: the model tab's size, its art centred at the atlases' own size, the icon masked like theirs
local function DressModern(b, model, art)
    local w, h = model:GetSize()
    local iw, ih
    if type(model.Icon) == "table" and model.Icon.GetSize then iw, ih = model.Icon:GetSize() end
    PR.DressSideTab(b, ICON, art, w, h, iw, ih)
end
-- A side tab in Forever's art (the AllSet window's tabs too, WindowTabs.lua): w x h (55 x 55 by default), the art
-- centred at the atlases' own size (art: ART's keys, its atlases by default), the icon iw x ih (50) 4 left of the
-- centre, its edge trimmed, cut by the mask; lit with b.selected
function PR.DressSideTab(b, iconFile, art, w, h, iw, ih)
    art = art or ART
    b:SetSize(w and w > 0 and w or FALLBACK.w, h and h > 0 and h or FALLBACK.h)
    b.modern = true
    local function Art(layer, atlas)
        local t = b:CreateTexture(nil, layer)
        t:SetAtlas(atlas, true)
        t:SetPoint("CENTER", b, "CENTER", 0, 0)
        return t
    end
    b.bg = Art("BACKGROUND", art.Background)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(iconFile)
    icon:SetSize(iw and iw > 0 and iw or ICON_SIZE, ih and ih > 0 and ih or ICON_SIZE)
    icon:SetTexCoord(ICON_TRIM, 1 - ICON_TRIM, ICON_TRIM, 1 - ICON_TRIM)
    icon:SetPoint("CENTER", b, "CENTER", ICON_X, 0)
    if b.CreateMaskTexture then
        local mask = b:CreateMaskTexture(nil, "ARTWORK")
        mask:SetAtlas(art.Mask, true)
        mask:SetPoint("CENTER", b, "CENTER", 0, 0)
        icon:AddMaskTexture(mask)
        b.mask = mask
    end
    b.icon = icon
    b.selected = Art("OVERLAY", art.SelectedTexture)
    b.selected:Hide()
    b.hover = Art("HIGHLIGHT", art.HighlightTexture)
    b:SetScript("OnMouseDown", function(self, button)        -- on the list with its click (Make)
        if button == "LeftButton" then self.icon:SetPoint("CENTER", self, "CENTER", ICON_X + 1, -1) end
    end)
    b:SetScript("OnMouseUp", function(self)
        self.icon:SetPoint("CENTER", self, "CENTER", ICON_X, 0)
    end)
end

-- The classic side tab, where the game has no side tabs to copy (the AllSet window's too without the game's window)
local function DressClassic(b, iconFile)
    b.modern = false
    b:SetSize(SIZE, SIZE)
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\SpellBook\\SpellBook-SkillLineTab")
    bg:SetSize(64, 64)
    bg:SetPoint("TOPLEFT", b, "TOPLEFT", -3, BG_TOP)
    b.bg = bg
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(iconFile or ICON)
    icon:SetAllPoints(b)
    b.icon = icon
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    -- Added onto the icon, never laid over it: as a plain checked texture it drew a black square with a yellow edge
    -- over the icon while the panel was open (Holger's screenshot, 4 Dec 2026)
    local lit = b:CreateTexture(nil, "OVERLAY")
    lit:SetTexture("Interface\\Buttons\\CheckButtonHilight")
    lit:SetBlendMode("ADD")
    lit:SetAllPoints(b)
    b:SetCheckedTexture(lit)
end
PR.DressSideTabClassic = DressClassic

-- On the window itself, not on the tabs' own frame (it may clip what is outside its tabs), above the window's edge.
-- Dressed like the tab given (the last side tab shown), or classic without one
local function Make(window, model)
    local b = CreateFrame("CheckButton", "AllSetCharacterTab", window)
    b:SetFrameLevel(window:GetFrameLevel() + 10)
    b:RegisterForClicks("LeftButtonUp")
    local art = GameArt(model)
    if art then DressModern(b, model, art) else DressClassic(b) end
    PR.Mouse(b, {
        click = function(self)
            PR.ToggleWindowTab("party", self, OpenPlace())
            Light(self, DetailsOpen())
        end,
        enter = function(self)
            local T = PR.HoverTip()
            PR.HideTips()
            T:SetOwner(self, "ANCHOR_RIGHT")
            PR.Hover(T, PR.HoverNew("AllSet"):Tab())
            PR.HoverShow(T)
        end,
        leave = function() PR.HideTips() end, light = "own",
        does = "toggle", state = function() return DetailsOpen() end,
        name = function() return "AllSet's side tab" end })
    -- Lit while the Details tab shows, however it was opened or closed: at once when the panel shows or hides
    -- (PR.LightCharacterTab, hooked below); this poll, twice a second, places the tab again when the game's side tabs
    -- changed (a new one after a level-up)
    local acc = 0
    b:SetScript("OnUpdate", function(self, elapsed)
        acc = acc + (elapsed or 0)
        if acc < 0.5 then return end
        acc = 0
        local open = DetailsOpen()
        if self:GetChecked() ~= open then Light(self, open) end
        local tabs = PR.CharacterSideTabs(CharacterFrame)
        if tabs[#tabs] ~= placedBelow or #tabs ~= placedCount then Place(CharacterFrame, tabs) end
    end)
    return b
end

-- Made the first time the character window opens, placed again every time and a frame after: the game adds tabs as a
-- character levels, and may lay them out late
function PR.UpdateCharacterTab(late)
    local window = CharacterFrame
    if not window then return end
    local tabs = PR.CharacterSideTabs(window)
    if not tab then
        if #tabs == 0 and not late then
            C_Timer.After(0, function() PR.UpdateCharacterTab(true) end)
            return
        end
        tab = Make(window, tabs[#tabs])
    end
    Place(window, tabs)
    Light(tab, DetailsOpen())
    if not late then C_Timer.After(0, function() PR.UpdateCharacterTab(true) end) end
end

function PR.CharacterTab() return tab end

-- The Details tab opened or closed: the tab lights or goes dark in the same frame
function PR.LightCharacterTab()
    if tab then Light(tab, DetailsOpen()) end
end

-- The player opens the window; AllSet only listens (HookScript runs after the game's own OnShow, untouched)
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function()
    if CharacterFrame and CharacterFrame.HookScript then
        CharacterFrame:HookScript("OnShow", function() PR.UpdateCharacterTab() end)
    end
    if PR.partyPanel and PR.partyPanel.HookScript then
        PR.partyPanel:HookScript("OnShow", function() PR.LightCharacterTab() end)
        PR.partyPanel:HookScript("OnHide", function() PR.LightCharacterTab() end)
    end
end)
