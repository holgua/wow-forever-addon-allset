-- AllSet: a tab of its own among the character window's side tabs (Holger, 3 Dec 2026: "in the exact same style"),
-- below the last one. Forever's side tabs aren't documented, so AllSet finds them where they are, a column of square
-- buttons on the window's right edge, and copies the last one's textures (frame, highlight, checked) around AllSet's
-- icon. A click opens your own details panel next to the tabs and lights the tab; a second click closes it. Display
-- only: it decides nothing, reads no player state, and touches none of the game's tabs.
local _, ns = ...
local PR = ns.PR

local ICON = "Interface\\AddOns\\AllSet\\Media\\AllSet"
local SLACK = 8                    -- how far off the window's right edge a side tab may start
local MIN_SIZE, MAX_SIZE = 20, 80  -- a side tab is a square button about this big
local DEFAULT_GAP = 4

local tab

-- A shown, square button that starts at the window's right edge, within its height
local function IsSideTab(b, window)
    if b == tab or not (b.IsObjectType and b:IsObjectType("Button")) or not b:IsShown() then return false end
    local l, r, t, bt = b:GetLeft(), b:GetRight(), b:GetTop(), b:GetBottom()
    local wr, wt, wb = window:GetRight(), window:GetTop(), window:GetBottom()
    if not (l and r and t and bt and wr and wt and wb) then return false end
    local w, h = r - l, t - bt
    return l >= wr - SLACK and l <= wr + SLACK and w >= MIN_SIZE and w <= MAX_SIZE and math.abs(w - h) <= SLACK
           and t <= wt + SLACK and bt >= wb - SLACK
end

-- The side tabs, top to bottom: children of the window and of its child frames
local found = {}
local function Collect(window, parent, depth, ...)
    for i = 1, select("#", ...) do
        local c = select(i, ...)
        if IsSideTab(c, window) then found[#found + 1] = c
        elseif depth < 2 and c.GetChildren then Collect(window, c, depth + 1, c:GetChildren()) end
    end
end
function PR.CharacterSideTabs(window)
    for i = #found, 1, -1 do found[i] = nil end
    if window and window.GetChildren then Collect(window, window, 1, window:GetChildren()) end
    table.sort(found, function(a, b) return a:GetTop() > b:GetTop() end)
    return found
end

-- One texture made like another: layer, file or atlas, part of it, colour, blend, size and place; a point on the
-- source tab (or one of its textures) becomes the same point on ours
local function CopyTexture(src, owner, map)
    local layer, sub = src:GetDrawLayer()
    local t = owner:CreateTexture(nil, layer or "ARTWORK", nil, sub)
    local atlas = src.GetAtlas and src:GetAtlas()
    if atlas then t:SetAtlas(atlas) else t:SetTexture(src:GetTexture()) end
    if src.GetTexCoord then
        local a, b, c, d, e, f, g, h = src:GetTexCoord()
        if h then t:SetTexCoord(a, b, c, d, e, f, g, h) end
    end
    local blend = src.GetBlendMode and src:GetBlendMode()
    if blend then t:SetBlendMode(blend) end
    if src.GetVertexColor then
        local r, g, b, a = src:GetVertexColor()
        if r then t:SetVertexColor(r, g, b, a) end
    end
    local w, h = src:GetSize()
    if w and h then t:SetSize(w, h) end
    map[src] = t
    return t
end
local function CopyPoints(src, t, from, owner, map)
    local n = src.GetNumPoints and src:GetNumPoints() or 0
    if n == 0 then t:SetAllPoints(owner) return end
    for i = 1, n do
        local p, rel, rp, x, y = src:GetPoint(i)
        if rel == from then rel = owner elseif rel and map[rel] then rel = map[rel] end
        t:SetPoint(p, rel, rp, x, y)
    end
end

-- The style of the last side tab, around AllSet's icon; the classic side-tab look when there is none to copy
local function Dress(b, model)
    if not model then
        b:SetSize(32, 32)
        local bg = b:CreateTexture(nil, "BACKGROUND")
        bg:SetTexture("Interface\\SpellBook\\SpellBook-SkillLineTab")
        bg:SetSize(64, 64)
        bg:SetPoint("TOPLEFT", b, "TOPLEFT", -3, 11)
        local icon = b:CreateTexture(nil, "ARTWORK")
        icon:SetTexture(ICON)
        icon:SetAllPoints(b)
        b.icon = icon
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        b:SetCheckedTexture("Interface\\Buttons\\CheckButtonHilight")
        return
    end
    b:SetSize(model:GetSize())
    local icon = (model.GetNormalTexture and model:GetNormalTexture()) or model.Icon or model.icon
    local hl = model.GetHighlightTexture and model:GetHighlightTexture()
    local ck = model.GetCheckedTexture and model:GetCheckedTexture()
    local pushed = model.GetPushedTexture and model:GetPushedTexture()
    local disabled = model.GetDisabledTexture and model:GetDisabledTexture()
    local map, copies = {}, {}
    for i = 1, select("#", model:GetRegions()) do
        local r = select(i, model:GetRegions())
        if r.IsObjectType and r:IsObjectType("Texture") and r ~= hl and r ~= ck and r ~= pushed and r ~= disabled then
            local t = CopyTexture(r, b, map)
            if r == icon then t:SetTexture(ICON); b.icon = t end
            t:SetShown(r:IsShown())
            copies[#copies + 1] = r
        end
    end
    for _, r in ipairs(copies) do CopyPoints(r, map[r], model, b, map) end
    if not b.icon then                      -- an icon the regions didn't show: in the middle, like a button's own
        local t = b:CreateTexture(nil, "ARTWORK")
        t:SetTexture(ICON)
        t:SetAllPoints(b)
        b.icon = t
    end
    if hl then
        local t = CopyTexture(hl, b, map); CopyPoints(hl, t, model, b, map); b:SetHighlightTexture(t)
    end
    if ck and b.SetCheckedTexture then
        local t = CopyTexture(ck, b, map); CopyPoints(ck, t, model, b, map); b:SetCheckedTexture(t)
    end
end

local function OwnPanelOpen()
    local p = PR.detailsPanel
    return p and p:IsShown() and p.guid ~= nil and p.guid == UnitGUID("player") or false
end

-- Below the last side tab, as far from it as the tabs are from each other
local function Place(window)
    local tabs = PR.CharacterSideTabs(window)
    local last, prev = tabs[#tabs], tabs[#tabs - 1]
    tab:ClearAllPoints()
    if not last then tab:SetPoint("TOPLEFT", window, "TOPRIGHT", 0, -36); tab.panelAnchor = tab; return end
    local gap = prev and prev:GetBottom() and last:GetTop() and (prev:GetBottom() - last:GetTop()) or DEFAULT_GAP
    tab:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -gap)
    tab.panelAnchor = tabs[1]
end

local function Make(window)
    local tabs = PR.CharacterSideTabs(window)
    local last = tabs[#tabs]
    local b = CreateFrame("CheckButton", "AllSetCharacterTab", last and last:GetParent() or window)
    b:RegisterForClicks("LeftButtonUp")
    Dress(b, last)
    b:SetScript("OnClick", function(self)
        if OwnPanelOpen() then PR.HideDetailsPanel()
        else PR.ShowOwnDetailsPanel(self.panelAnchor or self, false) end
        self:SetChecked(OwnPanelOpen())
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("AllSet")
        GameTooltip:AddLine("Click: your details panel", 1, 1, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- Lit while your own details panel is open, however it was opened or closed
    local acc = 0
    b:SetScript("OnUpdate", function(self, elapsed)
        acc = acc + (elapsed or 0)
        if acc < 0.2 then return end
        acc = 0
        local open = OwnPanelOpen()
        if self:GetChecked() ~= open then self:SetChecked(open) end
    end)
    return b
end

-- Made the first time the character window opens (its tabs are laid out by then), placed again every time: the game
-- adds tabs as a character levels
function PR.UpdateCharacterTab()
    local window = CharacterFrame
    if not window then return end
    tab = tab or Make(window)
    Place(window)
    tab:SetChecked(OwnPanelOpen())
end

function PR.CharacterTab() return tab end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function()
    if CharacterFrame and CharacterFrame.HookScript then
        CharacterFrame:HookScript("OnShow", function() PR.UpdateCharacterTab() end)
    end
end)
