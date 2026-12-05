-- AllSet: one badge per player on the game's raid-style group frames, round, right below the frame's role icon and the
-- same size, in the gold ring the role icon has (Holger, 5 Dec 2026, variant B). AllSet's painted icons:
--   installed: the AllSet icon, thumbs-up on green      not ready: thumbs-down on yellow
--   missing:   thumbs-down on red                        checking:  hourglass on blue
--   offline:   the grey background alone
-- The badge takes no mouse input at all (Holger, 5 Dec 2026: "we will show the badge, but it will do nothing"): every
-- click, hover, click-cast and mouseover macro goes to the group frame under it, as without AllSet (the badges were
-- dropped on 5 Dec 2026 because a clickable one took healers' clicks). What it means is told in the game's own unit
-- tooltip: while the pointer is on the badge, AllSet adds its lines under the game's (PR.BadgeTooltipLines).
-- It stays in combat: nothing of it can be clicked, and an insecure frame may be shown, hidden and anchored any time.
-- Display only: the state comes from PR.Look, the reasons from PR.NotReadyInfo.
local _, ns = ...
local PR = ns.PR

local MEDIA = "Interface\\AddOns\\AllSet\\Media\\"
local LOOK = {
    installed = MEDIA .. "AllSet",
    missing   = MEDIA .. "NoAllSet",
    notready  = MEDIA .. "NotReady",
    offline   = MEDIA .. "Offline",
    checking  = MEDIA .. "Checking",
}
PR.BADGE_LOOK = LOOK

-- The ring's outer edge is 1.55 times the icon (the minimap button's geometry: icon 20, ring about 31)
local RING = 1.55
local ROLE_SIZE = 12        -- the role icon's size when the frame has none to measure
local GAP = 1               -- between the role icon and the badge

local tracked = {}          -- [unit frame] = true
local badges = {}           -- [unit frame] = badge
PR.badgesShown = false

local function ValidUnit(u)
    return type(u) == "string" and (u == "player" or u:match("^party%d$") ~= nil or u:match("^raid%d+$") ~= nil)
end

local function Track(frame)
    if frame and not tracked[frame] and not (frame.IsForbidden and frame:IsForbidden()) then tracked[frame] = true end
end

-- A badge's icon, round like the minimap button: the icon in a circular mask on the minimap's dark disc, inside the
-- game's gold tracking-button ring. size: the icon's width; the ring reaches RING times it.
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

-- The role icon's size, or ROLE_SIZE when the frame has none or its size is unknown (secret, or set by anchors only)
local function RoleSize(uf)
    local r = uf.roleIcon
    local w = r and r.GetWidth and r:GetWidth()
    if type(w) ~= "number" or PR.Secret(w) or w < 6 then return ROLE_SIZE end
    return w
end

-- The badge: as big as the role icon, centred under it. A plain Frame with the mouse off: it can't take a click.
local function MakeBadge(uf)
    local size = RoleSize(uf)
    local b = CreateFrame("Frame", nil, uf)
    b:SetSize(size, size)
    b:EnableMouse(false)
    if uf.roleIcon then
        b:SetPoint("TOP", uf.roleIcon, "BOTTOM", 0, -GAP)
    else       -- where the game puts the role icon: the frame's top left corner, 3 px in
        b:SetPoint("TOPLEFT", uf, "TOPLEFT", 3, -(3 + size + GAP))
    end
    b:SetFrameLevel((uf:GetFrameLevel() or 1) + 10)
    b.mark = PR.MakeMark(b, size / RING)
    b.mark:SetPoint("CENTER")
    b.mark:EnableMouse(false)
    return b
end

function PR.UpdateBadges()
    for uf in pairs(tracked) do
        local unit = uf.unit
        local guid, state
        local show = false
        if PR.badgesShown and ValidUnit(unit) and uf:IsShown() and UnitExists(unit) then
            guid = UnitGUID(unit)
            if guid and not PR.Secret(guid) and PR.HasPlayer(guid) then
                state = PR.Look(guid)
                show = true
            end
        end
        local b = badges[uf]
        if show then
            if not b then b = MakeBadge(uf); badges[uf] = b end
            b.guid, b.unit, b.state = guid, unit, state
            PR.PaintMark(b.mark, state)
            b:Show()
        elseif b then
            b.guid, b.state = nil, nil
            b:Hide()
        end
    end
end

local queued = false
function PR.QueueBadgeUpdate()
    if queued or not PR.badgesShown then return end
    queued = true
    C_Timer.After(0, function() queued = false; PR.UpdateBadges() end)
end

-- After the first check: from then on every group member has a badge
function PR.ShowBadges()
    PR.ScanFrames()
    PR.badgesShown = true
    PR.QueueBadgeUpdate()
end

-- Find the group frames: every frame the game hands a group unit to, plus the ones that exist already. Nameplates and
-- other frames that pass through CompactUnitFrame_SetUnit cost nothing.
local hooked = false
local function TryHook()
    if hooked or not (hooksecurefunc and CompactUnitFrame_SetUnit) then return end
    hooked = true
    hooksecurefunc("CompactUnitFrame_SetUnit", function(frame, unit)
        if not frame or (frame.IsForbidden and frame:IsForbidden()) then return end
        if ValidUnit(unit) then Track(frame) elseif not tracked[frame] then return end
        PR.QueueBadgeUpdate()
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

-- How many group frames carry a badge you can see, and the one a player has (the tests and /allset selftest)
function PR.BadgeCount()
    local n = 0
    for _, b in pairs(badges) do if b:IsVisible() then n = n + 1 end end
    return n
end
function PR.BadgeFor(guid)
    for _, b in pairs(badges) do if b:IsVisible() and b.guid == guid then return b end end
end

---------------------------------------------------------------------------
-- The tooltip: AllSet's lines under the game's own unit tooltip, while the pointer is on a badge
---------------------------------------------------------------------------
local GREEN, YELLOW, RED, BLUE, GREY = { 0.25, 1, 0.25 }, { 1, 0.82, 0 }, { 1, 0.25, 0.25 }, { 0.4, 0.7, 1 }, { 0.6, 0.6, 0.6 }

-- "28 min", "1 h 5 min"; under a minute "less than 1 min"
local function Minutes(seconds)
    local m = math.floor(seconds / 60)
    if m < 1 then return "less than 1 min" end
    if m < 60 then return m .. " min" end
    return ("%d h %d min"):format(math.floor(m / 60), m % 60)
end

-- The lines for one player: { { text, colour }, ... }. "Offline for 28 min" only when this client saw them go offline;
-- offline since before that, how long is unknown: "Offline".
function PR.BadgeTooltipLines(guid)
    local state = PR.Look(guid)
    if state == "installed" then return { { "AllSet: Ready", GREEN } } end
    if state == "missing" then return { { "AllSet: Not installed", RED } } end
    if state == "checking" then return { { "AllSet: Checking...", BLUE } } end
    if state == "offline" then
        local e = PR.CacheEntry(guid, "game.status")
        if e and e.updatedAt and e.enteredAt and e.updatedAt > e.enteredAt then
            return { { "AllSet: Offline for " .. Minutes(GetTime() - e.updatedAt), GREY } }
        end
        return { { "AllSet: Offline", GREY } }
    end
    local lines = { { "AllSet: Not ready", YELLOW } }
    local v = PR.NotReadyInfo(guid)
    if v then
        for _, x in ipairs(v.problems or {}) do
            lines[#lines + 1] = { x.name .. ": " .. PR.AddOnStateInfo(x.letter).label, RED }
        end
        if v.points then lines[#lines + 1] = { PR.TalentPointsText(v.points), RED } end
        if v.durability then lines[#lines + 1] = { PR.DurabilityText(v.durability), RED } end
        if v.reagent then lines[#lines + 1] = { "No " .. v.reagent, RED } end
    end
    return lines
end

-- The badge under the pointer on this group frame, or nil
local function BadgeUnderPointer(owner)
    local b = owner and tracked[owner] and badges[owner]
    if b and b.guid and b:IsVisible() and b:IsMouseOver() then return b end
end

local function AddLines(tooltip)
    local b = BadgeUnderPointer(tooltip:GetOwner())
    if not b then return end
    for _, l in ipairs(PR.BadgeTooltipLines(b.guid)) do tooltip:AddLine(l[1], l[2][1], l[2][2], l[2][3], true) end
    tooltip:Show()
end

-- The pointer moves onto or off a badge inside the same group frame without a new tooltip: while the game's tooltip
-- belongs to a group frame, a small watcher asks the tooltip to build itself again when that changes
local watcher = CreateFrame("Frame")
PR.badgeWatcher = watcher        -- the tests move the pointer and let a frame pass
watcher:Hide()
watcher.over = nil
watcher:SetScript("OnUpdate", function(self)
    local owner = GameTooltip:IsShown() and GameTooltip:GetOwner()
    if not (owner and tracked[owner]) then self.over = nil; self:Hide(); return end
    local over = BadgeUnderPointer(owner)
    if over ~= self.over then
        self.over = over
        if GameTooltip.RefreshData then GameTooltip:RefreshData() end
    end
end)

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tooltip)
        if tooltip ~= GameTooltip then return end
        local owner = tooltip:GetOwner()
        if not (owner and tracked[owner]) then return end
        watcher.over = BadgeUnderPointer(owner)
        watcher:Show()
        AddLines(tooltip)
    end)
end
