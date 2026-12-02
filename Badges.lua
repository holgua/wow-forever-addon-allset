-- AllSet: one badge per player on Forever's default raid-style group frames
--   installed: green disc with a tick      not installed, or a required add-on fails ("not ready"):
--                                          orange disc with "!" and an orange frame outline
--   offline:   grey disc with "-"           checking:      gold ring with "..."
-- Click a badge: that player's overlay. Right-click: hide all badges.
-- Debug (/allset debug, not in a group): your own badge on your player frame.
local _, ns = ...
local PR = ns.PR

local FADE = 120            -- green and grey badges go away 2 minutes after they settle
local SIZE = 16

local LOOK = {
    installed = { disc = { 0.07, 0.48, 0.23 }, glyph = nil,   tick = true },
    missing   = { disc = { 1.00, 0.48, 0.10 }, glyph = "!",   glyphColor = { 0.10, 0.04, 0.00 } },
    notready  = { disc = { 1.00, 0.48, 0.10 }, glyph = "!",   glyphColor = { 0.10, 0.04, 0.00 } },
    offline   = { disc = { 0.36, 0.36, 0.40 }, glyph = "-",   glyphColor = { 1, 1, 1 } },
    checking  = { disc = { 1.00, 0.82, 0.00 }, glyph = "...", glyphColor = { 1.00, 0.82, 0.00 }, ring = true },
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

-- Paint a round mark (used by badges and by the overlay's verdict mark)
function PR.MakeMark(parent, size)
    local m = CreateFrame("Frame", nil, parent)
    m:SetSize(size, size)
    local mask = m:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIONAL", "CLAMPTOBLACKADDITIONAL")
    mask:SetAllPoints()
    m.disc = m:CreateTexture(nil, "ARTWORK")
    m.disc:SetAllPoints()
    m.disc:AddMaskTexture(mask)
    local innerMask = m:CreateMaskTexture()
    innerMask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIONAL", "CLAMPTOBLACKADDITIONAL")
    innerMask:SetPoint("TOPLEFT", 2, -2); innerMask:SetPoint("BOTTOMRIGHT", -2, 2)
    m.inner = m:CreateTexture(nil, "ARTWORK", nil, 1)
    m.inner:SetPoint("TOPLEFT", 2, -2); m.inner:SetPoint("BOTTOMRIGHT", -2, 2)
    m.inner:AddMaskTexture(innerMask)
    m.inner:SetColorTexture(0.10, 0.08, 0.06)
    m.tick = m:CreateTexture(nil, "OVERLAY")
    m.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    m.tick:SetDesaturated(true)
    m.tick:SetVertexColor(1, 1, 1)
    m.tick:SetPoint("CENTER", 0, 0)
    m.tick:SetSize(size * 0.9, size * 0.9)
    m.glyph = m:CreateFontString(nil, "OVERLAY", size >= 20 and "GameFontNormalLarge" or "GameFontNormalSmall")
    m.glyph:SetPoint("CENTER", 0, 1)
    return m
end

function PR.PaintMark(m, state)
    local look = LOOK[state]
    m.disc:SetColorTexture(look.disc[1], look.disc[2], look.disc[3])
    m.inner:SetShown(look.ring == true)
    m.tick:SetShown(look.tick == true)
    if look.glyph then
        m.glyph:SetText(look.glyph)
        m.glyph:SetTextColor(look.glyphColor[1], look.glyphColor[2], look.glyphColor[3])
        m.glyph:Show()
    else
        m.glyph:Hide()
    end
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
    b:SetPoint("TOPRIGHT", uf, "TOPRIGHT", -2, -2)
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
        if button == "RightButton" then PR.HideBadges() else PR.ShowOverlay(self.guid, self) end
    end)
    b:SetScript("OnEnter", function(self)
        local _, m = PR.UnitForGUID(self.guid)
        if not m then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(m.name)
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
    local p = PR.players[guid]
    local since = math.max(PR.shownAt or 0, (p and p.finalAt) or 0)
    return GetTime() - since < FADE
end

function PR.UpdateBadges()
    local playerFrame = _G.PlayerFrame
    for uf in pairs(tracked) do
        local unit = uf.unit
        local guid, state
        local show = false
        if uf == playerFrame then unit = PR.Debugging() and "player" or nil end   -- only in debug
        if PR.badgesShown and not PR.inCombat and ValidUnit(unit) and uf:IsShown() and UnitExists(unit) then
            guid = UnitGUID(unit)
            if guid and not PR.Secret(guid) then
                state = PR.Look(guid, unit)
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
    Track(_G.PlayerFrame)                                  -- your own badge in debug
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
