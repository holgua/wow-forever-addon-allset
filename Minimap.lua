-- AllSet: the round button on the edge of the minimap. It shows that AllSet is loaded; a click opens your own
-- panel (for now), with everything AllSet holds about you. Drag it around the minimap's edge; the position is saved.
-- Hidden only through PR.SetMinimapButton (a config UI to come). Display only: it decides nothing and reads no player state.
local _, ns = ...
local PR = ns.PR

local ICON = "Interface\\AddOns\\AllSet\\Media\\AllSet"
local DEFAULT_ANGLE = 225           -- degrees, counter-clockwise from the right: lower left, like most minimap buttons

local button

-- Saved in AllSetDB.minimap (angle, hide) only once the player moves or hides the button
local NONE = {}
local function Settings() return PR.db.minimap or NONE end
local function Save(k, v)
    PR.db.minimap = PR.db.minimap or {}
    PR.db.minimap[k] = v
end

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
    local s = Settings()
    local shape = GetMinimapShape and GetMinimapShape() or "ROUND"
    local x, y = PR.MinimapButtonOffset(s.angle or DEFAULT_ANGLE, Minimap:GetWidth(), Minimap:GetHeight(), shape)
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
    Save("angle", math.floor(angle * 10 + 0.5) / 10)
    Place()
end

-- The tooltip, shared with the add-on menu next to the minimap
function PR.ShowTooltip(owner, anchor, dragLine)
    GameTooltip:SetOwner(owner or UIParent, anchor or "ANCHOR_LEFT")
    GameTooltip:SetText("AllSet")
    if dragLine then           -- the minimap button
        GameTooltip:AddLine("Click: your details panel", 1, 1, 1)
        GameTooltip:AddLine("Drag: move around the minimap", 1, 1, 1)
    else                       -- the add-on menu
        GameTooltip:AddLine("Click: check who in the group has AllSet", 1, 1, 1)
    end
    GameTooltip:Show()
end

local function Make()
    local b = CreateFrame("Button", "AllSetMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp")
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

    b:SetScript("OnClick", function(self) PR.ShowOwnDetailsPanel(self, true) end)
    b:SetScript("OnEnter", function(self) PR.ShowTooltip(self, "ANCHOR_LEFT", true) end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnDragStart", function(self)
        GameTooltip:Hide()
        self:SetScript("OnUpdate", FollowCursor)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    return b
end

function PR.UpdateMinimapButton()
    if not (PR.db and Minimap) then return end
    if Settings().hide then
        if button then button:Hide() end
        return
    end
    button = button or Make()
    Place()
    button:Show()
end

function PR.MinimapButton() return button end

function PR.SetMinimapButton(shown)
    Save("hide", not shown or nil)
    PR.UpdateMinimapButton()
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function() PR.UpdateMinimapButton() end)
