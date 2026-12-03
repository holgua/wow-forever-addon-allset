-- AllSet: a small button at the bottom left of the game's character sheet (the paper doll), across from Pawn's at the
-- bottom right (Holger, 3 Dec 2026). A click opens your own details panel next to the character window, like the
-- minimap button. Display only: it decides nothing and reads no player state.
local _, ns = ...
local PR = ns.PR

local ICON = "Interface\\AddOns\\AllSet\\Media\\AllSet"
local HEIGHT, ICON_SIZE, PAD, GAP = 19, 14, 4, 3
local MIN_WIDTH = 46
-- Below the left column's last slot (Wrist), its bottom in line with Pawn's button on the right
local BELOW_WRIST = -31

local button

local function Tooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("AllSet")
    GameTooltip:AddLine("Click: your details panel", 1, 1, 1)
    GameTooltip:Show()
end

local function Make(parent)
    local b = CreateFrame("Button", "AllSetCharacterButton", parent,
                          BackdropTemplateMixin and "BackdropTemplate" or nil)
    b:SetHeight(HEIGHT)
    b:SetFrameLevel((parent:GetFrameLevel() or 1) + 5)
    b:RegisterForClicks("LeftButtonUp")
    -- A dark button with a thin grey rounded border, like Pawn's next to it
    if b.SetBackdrop then
        b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                        edgeSize = 10, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        b:SetBackdropColor(0.03, 0.03, 0.04, 0.95)
        b:SetBackdropBorderColor(0.55, 0.55, 0.55, 1)
    end
    local gloss = b:CreateTexture(nil, "BORDER")
    gloss:SetColorTexture(1, 1, 1, 0.07)
    gloss:SetPoint("TOPLEFT", b, "TOPLEFT", 3, -3)
    gloss:SetPoint("BOTTOMRIGHT", b, "RIGHT", -3, 0)
    b.gloss = gloss

    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ICON)
    icon:SetSize(ICON_SIZE, ICON_SIZE)
    icon:SetPoint("LEFT", b, "LEFT", PAD, 0)
    b.icon = icon

    local label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", icon, "RIGHT", GAP, 0)
    label:SetText("AllSet")
    b.label = label
    -- As wide as its label needs: never cut short
    local textW = label.GetStringWidth and label:GetStringWidth()
    local w = PAD + ICON_SIZE + GAP + (type(textW) == "number" and math.ceil(textW) or 0) + PAD + 2
    b:SetWidth(math.max(MIN_WIDTH, w))

    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")

    local wrist = CharacterWristSlot
    if wrist then b:SetPoint("BOTTOMLEFT", wrist, "BOTTOMLEFT", 0, BELOW_WRIST)
    else b:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 22, 14) end

    -- Right of the window's side tabs, level with the first; right of the window without them
    b:SetScript("OnClick", function(self)
        local tabs = CharacterFrame and PR.CharacterSideTabs(CharacterFrame)
        PR.ShowOwnDetailsPanel(tabs and tabs[1] or CharacterFrame or self, false)
    end)
    b:SetScript("OnEnter", Tooltip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

-- The character sheet is part of the game's own UI, there from login; without it there is no button
function PR.UpdateCharacterButton()
    local sheet = PaperDollFrame
    if not sheet or button then return end
    button = Make(sheet)
end

function PR.CharacterButton() return button end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function() PR.UpdateCharacterButton() end)
