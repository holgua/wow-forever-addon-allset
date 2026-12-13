-- Layer: presentation
-- AllSet: one badge per player on the game's raid-style group frames, round, right below the frame's role icon and the
-- same size, in the gold ring the role icon has (Holger, 5 Dec 2026, variant B). Two states (Holger, 8 Dec 2026: "only
-- two states from now on: has allset (green), doesnt have allset (grey)"; a party of five level 9 players all showed
-- Not ready from their starting gear):
--   has AllSet:  the AllSet icon, thumbs-up on green (offline too: their AllSet answered before)
--   otherwise:   the grey background alone (no AllSet, or not known yet: just joined, the answer on its way)
-- Whether a player is ready is the details panel's (Not ready, the reasons); the badge doesn't judge.
-- The badge takes no mouse input at all (Holger, 5 Dec 2026: "we will show the badge, but it will do nothing"): every
-- click, hover, click-cast and mouseover macro goes to the group frame under it, as without AllSet (the badges were
-- dropped on 5 Dec 2026 because a clickable one took healers' clicks). What it means is told in the game's own unit
-- tooltip: while the pointer is on the badge, AllSet adds its lines under the game's (PR.BadgeTooltipLines).
-- It stays in combat: nothing of it can be clicked, and an insecure frame may be shown, hidden and anchored any time.
-- Display only: the state comes from the cache (allset.state), the phrase from PR.ReadinessPhrase (Readiness.lua).
local _, ns = ...
local PR = ns.PR

local MEDIA = "Interface\\AddOns\\AllSet\\Media\\"
local LOOK = {
    installed = MEDIA .. "AllSet",
    none      = MEDIA .. "Offline",      -- the grey background alone (Holger's pick A, 8 Dec 2026)
}
-- A badge's state: "installed" once the player's AllSet answered, else "none"
function PR.BadgeState(guid)
    return PR.Get(guid, "allset.state") == "yes" and "installed" or "none"
end

-- The ring's outer edge is 1.55 times the icon (the minimap button's geometry: icon 20, ring about 31)
local RING = 1.55
local ROLE_SIZE = 12        -- the role icon's size when the frame has none to measure
local LIFT = 5              -- the badge sits this far up into the role icon's ring: the rings overlap by about 1 px
                            -- (Holger, 6 Dec 2026, variant B of the alignment mockups)
local NUDGE = -1            -- and this far left: the game's ring art sits off the frame's centre, so the rings' centres line up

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

-- The repair hammer (Holger, 9 Dec 2026, variant C): a round mark like the badges', the game's repair icon inside, its
-- ring orange or red by the item's durability grade (the details panel's and the party panel's paper dolls, in an
-- item icon's top right corner). No mouse of its own: the slot's tooltip shows. size: the whole mark, ring included.
PR.REPAIR_ICON = "Interface\\Icons\\Trade_BlackSmithing"
function PR.HammerMark(parent, size)
    local m = PR.MakeMark(parent, size / RING)
    m.icon:SetTexture(PR.REPAIR_ICON)
    m.border:SetDesaturated(true)
    m:EnableMouse(false)
    m:SetPoint("CENTER", parent, "TOPRIGHT", -size * 0.3, -size * 0.3)
    m:SetFrameLevel(parent:GetFrameLevel() + 3)
    return m
end
-- grade: the durability grade ("warn" orange, "bad" red; PR.GRADE_TEXT); its alpha is the caller's (Motion.lua)
function PR.PaintHammer(m, grade)
    local c = PR.GRADE_TEXT[grade] or PR.GRADE_TEXT.warn
    m.border:SetVertexColor(c[1], c[2], c[3])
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
        b:SetPoint("TOP", uf.roleIcon, "BOTTOM", NUDGE, LIFT)
    else       -- where the game puts the role icon: the frame's top left corner, 3 px in
        b:SetPoint("TOPLEFT", uf, "TOPLEFT", 3 + NUDGE, -(3 + size - LIFT))
    end
    b:SetFrameLevel((uf:GetFrameLevel() or 1) + 10)
    b.mark = PR.MakeMark(b, size / RING)
    b.mark:SetPoint("CENTER")
    b.mark:EnableMouse(false)
    return b
end

-- What a badge's look is worked out from: its player and the player's cache stamp. A badge is worked out again only
-- when one of them moved since it was painted (7 Dec 2026: every message redrew all 40 badges in a raid; now only the
-- sender's).
local function Unchanged(b, guid)
    return b.guid == guid and b.stamp == PR.PlayerStamp(guid) and b:IsShown()
end

function PR.UpdateBadges()
    for uf in pairs(tracked) do
        local unit = uf.unit
        local guid
        local show = false
        if PR.badgesShown and ValidUnit(unit) and uf:IsShown() and PR.GameAPI.UnitExists(unit) then
            guid = PR.GameAPI.UnitGUID(unit)
            if guid and not PR.Secret(guid) and PR.HasPlayer(guid) then show = true end
        end
        local b = badges[uf]
        if show then
            if not b then b = MakeBadge(uf); badges[uf] = b end
            b.unit = unit
            if not Unchanged(b, guid) then
                b.guid, b.state, b.stamp = guid, PR.BadgeState(guid), PR.PlayerStamp(guid)
                PR.PaintMark(b.mark, b.state)
                b:Show()
            end
        elseif b then
            b.guid, b.state, b.stamp = nil, nil, nil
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

-- How many group frames carry a badge you can see, and the one a player has (the tests)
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
-- The colours a grade's text takes, the details panel's too (green, orange, red: Grades.lua's good, warn, bad)
PR.GRADE_TEXT = { good = { 0.25, 0.9, 0.25 }, warn = { 1, 0.6, 0.2 }, bad = { 1, 0.3, 0.3 } }
-- text in a { r, g, b } colour, for a line that mixes colours
function PR.ColorText(text, c)
    return ("|cff%02x%02x%02x%s|r"):format(math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5),
                                           math.floor(c[3] * 255 + 0.5), text)
end

-- The line for one player (Holger, 6 Dec 2026): { { text, colour } }, one line, no name (the game's lines above have
-- it). With AllSet: the readiness phrase in its score's colour (Readiness.lua), "As ready as it gets"; why a player is
-- not ready is in the details panel. Without a phrase: "No AllSet", "Checking...", "Offline for 28 min" (only when
-- this client saw them go offline; offline since before that, how long is unknown: "Offline"), muted grey (the one
-- hover's palette, Hover.lua: nothing there, unknown, waiting); "Has AllSet" (without rules) in the grade green.
function PR.BadgeTooltipLines(guid)
    local state = PR.Look(guid)
    local p = PR.ReadinessPhrase and PR.ReadinessPhrase(guid)
    local MUTED = PR.HOVER.MUTED
    if p then return { { p.text, PR.GRADE_TEXT[p.grade] } } end
    if state == "installed" then return { { "Has AllSet", PR.GRADE_TEXT.good } } end         -- without rules
    if state == "notready" then return { { "Not ready", PR.GRADE_TEXT.bad } } end
    if state == "missing" then return { { "No AllSet", MUTED } } end      -- grey like its badge (8 Dec 2026)
    if state == "checking" then return { { "Checking...", MUTED } } end
    return { { PR.OfflineText(guid) or "Offline", MUTED } }          -- "Offline for 28 min" (Core.lua)
end
-- The badge's hover: its line appended to the game's unit hover, after one gap (PR.Hover's append mode)
function PR.BadgeHover(guid)
    local d = PR.HoverNew()
    d.append = true
    for _, l in ipairs(PR.BadgeTooltipLines(guid)) do
        if PR.Motion.IsWaiting(l[1]) then d:Waiting(l[1]) else d:Line(l[1], l[2]) end
    end
    return d
end

-- The badge under the pointer on this group frame, or nil
local function BadgeUnderPointer(owner)
    local b = owner and tracked[owner] and badges[owner]
    if b and b.guid and b:IsVisible() and b:IsMouseOver() then return b end
end

local function AddLines(tooltip)
    local b = BadgeUnderPointer(tooltip:GetOwner())
    if not b then return end
    PR.Hover(tooltip, PR.BadgeHover(b.guid))
    tooltip:Show()
    PR.HoverLayout(tooltip)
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
