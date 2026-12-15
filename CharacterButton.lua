-- Layer: presentation
-- AllSet: a small button at the bottom left of the game's character sheet (the paper doll), across from Pawn's at the
-- bottom right (Holger, 3 Dec 2026). A click opens your own details panel next to the character window, like the
-- minimap button. Display only: it decides nothing and reads no player state.
local _, ns = ...
local PR = ns.PR

local ICON = "Interface\\AddOns\\AllSet\\Media\\AllSet"
local HEIGHT, ICON_SIZE, PAD, GAP = 24, 16, 5, 3     -- as tall as Pawn's button (48 x 24)
local MIN_WIDTH = 48
-- Below the left column's last slot (Wrist), where Pawn puts its own button on Forever when set to the left, so it lines
-- up with Pawn's on the right (Pawn: TOPRIGHT of Trinket 1's BOTTOMRIGHT, 4, -18)
local WRIST_X, WRIST_Y = -6, -18

local button

-- Where the character sheet button and AllSet's side tab open your details panel: right of the window's side tabs
-- (CharacterFrame.ModeTabs), else right of the window. Reads where they are, changes nothing on them
function PR.CharacterPanelAnchor()
    local window = CharacterFrame
    local tabs = window and type(window.ModeTabs) == "table" and window.ModeTabs.GetRight and window.ModeTabs or nil
    return tabs or window
end

-- Its hover (one hover, 13 Dec 2026): "AllSet", then the click as a content row, the key in the click blue
local function Tooltip(self)
    local T = PR.HoverTip()
    PR.HideTips()
    T:SetOwner(self, "ANCHOR_RIGHT")
    PR.Hover(T, PR.HoverNew("AllSet"):Row("Click", "Your details panel", nil, nil, { kc = PR.HOVER.CLICK }))
    PR.HoverShow(T)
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
    if wrist then b:SetPoint("TOPLEFT", wrist, "BOTTOMLEFT", WRIST_X, WRIST_Y)
    else b:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 22, 14) end

    -- Right of the window's side tabs, level with the first (Forever's column of them, CharacterFrame.ModeTabs, 64 px
    -- wide at the window's top right, 30 below its top; Forever's CharacterFrame.xml, read 4 Dec 2026)
    PR.Mouse(b, { click = function(self) PR.ShowOwnDetailsPanel(PR.CharacterPanelAnchor() or self, false) end,
                  enter = Tooltip, leave = function() PR.HideTips() end, does = "opens", light = "own",
                  name = function() return "AllSet's button on the character sheet" end })
    return b
end

-- Off by default (Holger, 4 Dec 2026: AllSet's side tab on the character window opens the panel; the button was a
-- second way in). Made only when the saved variable `characterButton` is true: no command, no setting screen.
-- The character sheet is part of the game's own UI, there from login; without it there is no button.
function PR.UpdateCharacterButton()
    if not PR.Setting("characterButton") then return end
    -- Forever's character model covers PaperDollFrame's own children (found in game, 3 Dec 2026: the button didn't
    -- show), so the button goes on the frame that holds the item slots, as Pawn does on Forever
    local sheet = PaperDollItemsFrame or PaperDollFrame
    if not sheet or button then return end
    button = Make(sheet)
end

function PR.CharacterButton() return button end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function() PR.UpdateCharacterButton() end)
