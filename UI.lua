-- PullReady: the overview window (only the player who runs the check sees it)
local ADDON, ns = ...
local PR = ns.PR

local ROW_H, COL_W, PAD = 16, 250, 16
local MAX_PER_COL = 20
local STATUS = {
    installed = { text = "installed",     r = 0.2, g = 1.0, b = 0.2 },
    missing   = { text = "not installed", r = 1.0, g = 0.3, b = 0.3 },
    offline   = { text = "offline",       r = 0.6, g = 0.6, b = 0.6 },
    checking  = { text = "checking...",   r = 1.0, g = 0.82, b = 0.0 },
}

local frame, rows = nil, {}

local function ClassColor(class)
    local c = class and ((C_ClassColor and C_ClassColor.GetClassColor(class)) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]))
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

local function SavePosition(f)
    local point, _, relPoint, x, y = f:GetPoint()
    PR.db.pos = { point, relPoint, x, y }
end

local function Build()
    frame = CreateFrame("Frame", "PullReadyFrame", UIParent, "BackdropTemplate")
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(f) f:StopMovingOrSizing(); SavePosition(f) end)
    frame:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 11, top = 11, bottom = 11 },
    })
    local pos = PR.db and PR.db.pos
    if pos then frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else frame:SetPoint("CENTER") end

    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    frame.title:SetPoint("TOPLEFT", PAD, -PAD)

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -6, -6)

    frame.again = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    frame.again:SetSize(110, 22)
    frame.again:SetText("Check again")
    frame.again:SetScript("OnClick", function() PR.StartCheck(false) end)

    frame.post = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    frame.post:SetSize(110, 22)
    frame.post:SetText("Post to group")
    frame.post:SetScript("OnClick", function() PR.Post() end)

    tinsert(UISpecialFrames, "PullReadyFrame")   -- Esc closes it
end

local function Row(i)
    local r = rows[i]
    if r then return r end
    r = {}
    r.name = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.version = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    rows[i] = r
    return r
end

function PR.UI_Show(result)
    if not frame then Build() end
    local n = #result.rows
    local cols = n > MAX_PER_COL and 2 or 1
    local perCol = math.ceil(n / cols)

    if result.done then
        frame.title:SetText(("PullReady: %d of %d installed"):format(result.installed, result.total))
    else
        frame.title:SetText("PullReady: checking...")
    end

    for i, data in ipairs(result.rows) do
        local r = Row(i)
        local col = math.floor((i - 1) / perCol)
        local line = (i - 1) % perCol
        local x, y = PAD + col * COL_W, -PAD - 30 - line * ROW_H
        r.name:ClearAllPoints();    r.name:SetPoint("TOPLEFT", x, y)
        r.status:ClearAllPoints();  r.status:SetPoint("TOPLEFT", x + 120, y)
        r.version:ClearAllPoints(); r.version:SetPoint("TOPLEFT", x + 205, y - 1)
        r.name:SetText(data.name); r.name:SetTextColor(ClassColor(data.class))
        local s = STATUS[data.status] or STATUS.checking
        r.status:SetText(s.text); r.status:SetTextColor(s.r, s.g, s.b)
        r.version:SetText(data.version or "")
        r.name:Show(); r.status:Show(); r.version:Show()
    end
    for i = n + 1, #rows do rows[i].name:Hide(); rows[i].status:Hide(); rows[i].version:Hide() end

    local height = 30 + perCol * ROW_H + 50
    frame:SetSize(PAD * 2 + cols * COL_W, math.max(height, 110))
    frame.again:ClearAllPoints(); frame.again:SetPoint("BOTTOMLEFT", PAD, PAD)
    frame.post:ClearAllPoints();  frame.post:SetPoint("LEFT", frame.again, "RIGHT", 8, 0)
    frame.post:SetEnabled(result.done and PR.GroupChannel() ~= nil)
    frame:Show()
end

function PR.UI_Hide() if frame then frame:Hide() end end
function PR.UI_IsShown() return frame ~= nil and frame:IsShown() end
