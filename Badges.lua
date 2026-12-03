-- AllSet: one badge per player on Forever's default raid-style group frames, AllSet's own painted icons, round in the
-- minimap button's gold ring:
--   installed: the AllSet icon, thumbs-up on green      not ready: thumbs-down on yellow, orange frame outline
--   missing:   thumbs-down on red, orange frame outline  checking:  hourglass on blue
--   offline:   the grey background alone
-- Click a badge: that player's panel (DebugPanel.lua). Right-click: hide all badges.
local _, ns = ...
local PR = ns.PR

local FADE = 120            -- green and grey badges go away 2 minutes after they settle
local SIZE = 20

local MEDIA = "Interface\\AddOns\\AllSet\\Media\\"
local LOOK = {
    installed = MEDIA .. "AllSet",
    missing   = MEDIA .. "NoAllSet",
    notready  = MEDIA .. "NotReady",
    offline   = MEDIA .. "Offline",
    checking  = MEDIA .. "Checking",
}
PR.BADGE_LOOK = LOOK

local STATE_TEXT = { installed = "Has AllSet", missing = "No AllSet", notready = "Not ready", offline = "Offline", checking = "Checking" }

local tracked = {}          -- [unit frame] = true
local badges = {}           -- [unit frame] = badge
PR.badgesShown = false
PR.shownAt = 0

local function ValidUnit(u)
    return type(u) == "string" and (u == "player" or u:match("^party%d$") ~= nil or u:match("^raid%d+$") ~= nil)
end

local function Track(frame)
    if frame and not tracked[frame] then tracked[frame] = true end
end

-- A badge's icon, round like the minimap button (Holger, 3 Dec 2026): the icon in a circular mask on the minimap's
-- dark disc, inside the game's gold tracking-button ring. size: the icon's width; the ring reaches a little beyond it.
-- The same geometry as Minimap.lua's button, scaled (there: icon 20 in a 31 button, ring 53 from the button's corner).
function PR.MakeMark(parent, size)
    local k = size / 20
    local m = CreateFrame("Frame", nil, parent)
    m:SetSize(size, size)
    m.bg = m:CreateTexture(nil, "BACKGROUND")
    m.bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    m.bg:SetSize(24 * k, 24 * k)
    m.bg:SetPoint("CENTER")
    m.icon = m:CreateTexture(nil, "ARTWORK")
    m.icon:SetAllPoints()
    local mask = m:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(m.icon)
    m.icon:AddMaskTexture(mask)
    m.border = m:CreateTexture(nil, "OVERLAY")
    m.border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    m.border:SetSize(53 * k, 53 * k)
    m.border:SetPoint("TOPLEFT", m, "TOPLEFT", -5.5 * k, 5.5 * k)
    return m
end

function PR.PaintMark(m, state)
    m.icon:SetTexture(LOOK[state])
end

local function Outline(holder, r, g, b)
    holder.edges = holder.edges or {}
    local e = holder.edges
    if #e == 0 then
        for i = 1, 4 do e[i] = holder:CreateTexture(nil, "OVERLAY") end
        e[1]:SetPoint("TOPLEFT"); e[1]:SetPoint("TOPRIGHT"); e[1]:SetHeight(2)
        e[2]:SetPoint("BOTTOMLEFT"); e[2]:SetPoint("BOTTOMRIGHT"); e[2]:SetHeight(2)
        e[3]:SetPoint("TOPLEFT"); e[3]:SetPoint("BOTTOMLEFT"); e[3]:SetWidth(2)
        e[4]:SetPoint("TOPRIGHT"); e[4]:SetPoint("BOTTOMRIGHT"); e[4]:SetWidth(2)
    end
    for i = 1, 4 do e[i]:SetColorTexture(r, g, b) end
end

local function MakeBadge(uf)
    local b = CreateFrame("Button", nil, uf)
    b:SetSize(SIZE, SIZE)
    b:SetPoint("TOPRIGHT", uf, "TOPRIGHT", -3, -3)          -- the ring reaches about 1.5 px beyond the icon
    b:SetFrameLevel((uf:GetFrameLevel() or 1) + 10)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.mark = PR.MakeMark(b, SIZE)
    b.mark:SetPoint("CENTER")
    b.outline = CreateFrame("Frame", nil, uf)
    b.outline:SetAllPoints(uf)
    b.outline:SetFrameLevel((uf:GetFrameLevel() or 1) + 9)
    Outline(b.outline, 1.00, 0.48, 0.10)
    b.outline:Hide()
    b:SetScript("OnClick", function(self, button)
        if button == "RightButton" then PR.HideBadges() else PR.ShowDetailsPanel(self.guid, self) end
    end)
    b:SetScript("OnEnter", function(self)
        local name = PR.Get(self.guid, "game.displayName")
        if not name then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(name)
        GameTooltip:AddLine(STATE_TEXT[self.state] or "", 1, 1, 1)
        GameTooltip:AddLine("Click: show details", 0.8, 0.8, 0.8)
        GameTooltip:AddLine("Right-click: hide all badges", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

local function Visible(guid, state)
    if state == "missing" or state == "notready" or state == "checking" then return true end
    local since = math.max(PR.shownAt or 0, PR.Get(guid, "check.badgeSince") or 0)
    return GetTime() - since < FADE
end

function PR.UpdateBadges()
    for uf in pairs(tracked) do
        local unit = uf.unit
        local guid, state
        local show = false
        if PR.badgesShown and not PR.inCombat and ValidUnit(unit) and uf:IsShown() and UnitExists(unit) then
            guid = UnitGUID(unit)
            if guid and not PR.Secret(guid) then
                state = PR.Look(guid)
                show = Visible(guid, state)
            end
        end
        local b = badges[uf]
        if show then
            if not b then b = MakeBadge(uf); badges[uf] = b end
            b.guid, b.unit, b.state = guid, unit, state
            PR.PaintMark(b.mark, state)
            b:Show()
            b.outline:SetShown(state == "missing" or state == "notready")
        elseif b then
            b:Hide()
            b.outline:Hide()
        end
    end
end

local queued = false
function PR.QueueBadgeUpdate()
    if queued then return end
    queued = true
    C_Timer.After(0, function() queued = false; PR.UpdateBadges() end)
end

function PR.ShowBadges()
    PR.ScanFrames()
    PR.badgesShown = true
    PR.shownAt = GetTime()
    C_Timer.After(FADE + 0.1, PR.QueueBadgeUpdate)
    PR.QueueBadgeUpdate()
end

function PR.HideBadges()
    PR.badgesShown = false
    PR.UpdateBadges()
end

-- Badges whose fade time is reached are removed on the next update; make sure one happens
local fadeTicker = CreateFrame("Frame")
local elapsedSum = 0
fadeTicker:SetScript("OnUpdate", function(_, elapsed)
    if not PR.badgesShown then return end
    elapsedSum = elapsedSum + (elapsed or 0)
    if elapsedSum >= 5 then elapsedSum = 0; PR.UpdateBadges() end
end)

-- Find the group frames: every frame the game hands a unit to, plus the ones that exist already
local hooked = false
local function TryHook()
    if hooked or not (hooksecurefunc and CompactUnitFrame_SetUnit) then return end
    hooked = true
    hooksecurefunc("CompactUnitFrame_SetUnit", function(frame, unit)
        if ValidUnit(unit) then Track(frame) end
        if PR.badgesShown then PR.QueueBadgeUpdate() end
    end)
end
TryHook()

function PR.ScanFrames()
    TryHook()
    for i = 1, 5 do Track(_G["CompactPartyFrameMember" .. i]) end
    for i = 1, 40 do Track(_G["CompactRaidFrame" .. i]) end
    for g = 1, 8 do for m = 1, 5 do Track(_G["CompactRaidGroup" .. g .. "Member" .. m]) end end
    PR.QueueBadgeUpdate()
end

-- How many group frames carry badges right now (used by the chat fallback and the tests)
function PR.BadgeCount()
    local n = 0
    for _, b in pairs(badges) do if b:IsShown() then n = n + 1 end end
    return n
end
function PR.BadgeFor(guid)
    for _, b in pairs(badges) do if b:IsShown() and b.guid == guid then return b end end
end
