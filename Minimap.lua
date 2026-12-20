-- Layer: presentation
-- AllSet: the round button on the edge of the minimap. It shows that AllSet is loaded; a click opens your own
-- panel (for now), with everything AllSet holds about you. Drag it around the minimap's edge; the position is saved.
-- Hidden only through PR.SetMinimapButton (a config UI to come). Display only: it decides nothing; its tooltip is
-- the readiness hover of your own panel.
local _, ns = ...
local PR = ns.PR

local ICON = "Interface\\AddOns\\AllSet\\Media\\AllSet"
local button

-- Saved (Settings.lua: minimapAngle, minimapHidden) only once the player moves or hides the button. The angle is in
-- degrees, counter-clockwise from the right: 225 by default, lower left, like most minimap buttons.

-- Where the button sits for an angle: on the edge of a round minimap, or along the edge of a square one
function PR.MinimapButtonOffset(angle, width, height, shape)
    local rad = math.rad(angle)
    local x, y = math.cos(rad), math.sin(rad)
    local rx, ry = width / 2 + 10, height / 2 + 10
    if shape == "SQUARE" then
        local m = math.max(math.abs(x), math.abs(y))
        x, y = x / m, y / m
        rx, ry = width / 2 + 5, height / 2 + 5
    end
    return x * rx, y * ry
end

local function Place()
    local shape = GetMinimapShape and GetMinimapShape() or "ROUND"
    local x, y = PR.MinimapButtonOffset(PR.Setting("minimapAngle"), Minimap:GetWidth(), Minimap:GetHeight(), shape)
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

-- While dragging: the angle from the minimap's centre to the cursor
local function FollowCursor()
    local mx, my = Minimap:GetCenter()
    if not mx then return end
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    local angle = math.deg(math.atan2(cy / scale - my, cx / scale - mx)) % 360
    PR.SetSetting("minimapAngle", math.floor(angle * 10 + 0.5) / 10)
    Place()
end

-- The one hover of the minimap button and AllSet's line in the game's add-on menu (Holger, 12 Dec 2026: "use the same
-- menu for the minimap"; Questie's hover, variant A; one hover, 13 Dec 2026): "AllSet" and the version in muted grey
-- on the right, then the two clicks as content rows, the key in the click blue and what it does in white. Your
-- readiness is the details panel's header and its hover.
function PR.MinimapHover()
    local H = PR.HOVER
    return PR.HoverNew("AllSet"):Corner(PR.VERSION or "")
        :Row("Left-click", "Your details", nil, nil, { kc = H.CLICK })
        :Row("Right-click", "Party panel", nil, nil, { kc = H.CLICK })
end
function PR.ShowTooltip(owner, anchor)
    local T = PR.HoverTip()
    PR.HideTips()
    T:SetOwner(owner or UIParent, anchor or "ANCHOR_LEFT")
    PR.Hover(T, PR.MinimapHover())
    PR.HoverShow(T)
end

-- A click on AllSet's line in the game's add-on menu (Holger, 12 Dec 2026): left, your own details panel; right, the
-- AllSet window on its Party tab (WindowTabs.lua); each closes again when it is open.
-- The menu closes on the click, so the panels open by the minimap.
function PR.AddonMenuClick(mouseButton)
    if mouseButton == "RightButton" then
        PR.ToggleWindow(Minimap)
    else
        local p = PR.detailsPanel
        if p and p:IsShown() and p.guid == PR.myGUID then PR.HideDetailsPanel()
        else PR.ShowOwnDetailsPanel(Minimap, true) end
    end
end

local function Make()
    local b = CreateFrame("Button", "AllSetMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(24, 24)
    bg:SetPoint("CENTER", b, "CENTER", 0, 0)

    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ICON)
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", b, "CENTER", 0, 0)
    local mask = b:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(icon)
    icon:AddMaskTexture(mask)
    b.icon = icon

    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)

    -- left: your own details panel; right: the AllSet window on its Party tab (Holger, 9 Dec 2026; one window with the
    -- Dungeons tab since 20 Dec 2026), closed again whichever tab shows
    PR.Mouse(b, { click = function(self, mouseButton)
                      if mouseButton == "RightButton" then PR.ToggleWindow(self) else PR.ShowOwnDetailsPanel(self, true) end
                  end,
                  enter = function(self) PR.ShowTooltip(self, "ANCHOR_LEFT") end,
                  leave = function() PR.HideTips() end,
                  dragStart = function(self)
                      PR.HideTips()
                      self:SetScript("OnUpdate", FollowCursor)
                  end,
                  dragStop = function(self) self:SetScript("OnUpdate", nil) end,
                  does = "opens", light = "own", name = function() return "Minimap button" end })
    return b
end

function PR.UpdateMinimapButton()
    if not (PR.settingsLoaded and Minimap) then return end
    if PR.Setting("minimapHidden") then
        if button then button:Hide() end
        return
    end
    button = button or Make()
    Place()
    button:Show()
end

function PR.MinimapButton() return button end

function PR.SetMinimapButton(shown)
    PR.SetSetting("minimapHidden", not shown or nil)
    PR.UpdateMinimapButton()
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function() PR.UpdateMinimapButton() end)
