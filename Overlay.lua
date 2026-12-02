-- AllSet: the overlay a badge opens. One player, always the latest state:
--   name, assigned role, level and class; the verdict; Location; Status;
--   and, when a required add-on fails, an AddOns group listing only the failing ones.
-- Text is never cut short: every line wraps and the overlay grows to fit.
local ADDON, ns = ...
local PR = ns.PR

local WIDTH = 260
local PAD = 12
local ROLE = { TANK = "Tank", HEALER = "Healer", DAMAGER = "Damage" }
local VERDICT = { installed = "Has AllSet", notready = "Not ready", missing = "No AllSet", checking = "Checking..." }
local OFFLINE_VERDICT = { yes = "Had AllSet before going offline", no = "Didn't have AllSet before going offline" }

local Secret = PR.Secret

local function Flag(fn, unit)
    if not fn then return false end
    local v = fn(unit)
    if Secret(v) then return false end
    return v and true or false
end

function PR.Duration(seconds)
    seconds = math.max(0, math.floor(seconds))
    if seconds < 60 then return "less than 1 min" end
    local m = math.floor(seconds / 60)
    if m < 60 then return m .. " min" end
    return ("%d h %d min"):format(math.floor(m / 60), m % 60)
end

function PR.LocationText(unit)
    if not PR.IsOnline(unit) then return "Unknown" end
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit(unit)
    if not mapID or Secret(mapID) then return "Unknown" end
    local info = C_Map.GetMapInfo(mapID)
    local where = info and info.name
    if not where or Secret(where) or where == "" then return "Unknown" end
    if UnitInRange and not (UnitIsUnit and UnitIsUnit(unit, "player")) then
        local inRange, checked = UnitInRange(unit)
        if not Secret(inRange) and not Secret(checked) and checked and inRange then
            where = where .. " (within 40 yd)"
        end
    end
    return where
end

function PR.StatusText(unit, guid)
    if not PR.IsOnline(unit) then
        local p = PR.players[guid]
        if p and p.offlineSince then return "Offline for " .. PR.Duration(GetTime() - p.offlineSince) end
        return "Offline"
    end
    if Flag(UnitIsGhost, unit) then return "Ghost" end
    if Flag(UnitIsDead, unit) then return "Dead" end
    if Flag(UnitIsAFK, unit) then return "AFK" end
    if Flag(UnitIsDND, unit) then return "DND" end
    return "Online"
end

-- Everything the overlay shows for one player, or nil if they are not in the group any more
function PR.Model(guid)
    local unit, m = PR.UnitForGUID(guid)
    if not unit then return nil end
    local state = PR.State(guid, unit)
    local verdict = VERDICT[state]
    if state == "offline" then
        local p = PR.players[guid]
        verdict = OFFLINE_VERDICT[p and p.allset or ""] or "Not checked before going offline"
        if p and p.allset == "yes" and PR.HasAddOnProblems(p) then verdict = "Not ready before going offline" end
    end
    local groups = {}
    local p = PR.players[guid]
    if (state == "notready" or state == "offline") and p and p.allset == "yes" and PR.HasAddOnProblems(p) then
        local items = {}
        for _, x in ipairs(PR.AddOnProblems(p)) do
            items[#items + 1] = { x.name, PR.AddOnStateInfo(x.letter).label }
        end
        groups[1] = { name = "AddOns", items = items }
    end
    local className = UnitClass(unit)
    local level = UnitLevel(unit)
    local role = UnitGroupRolesAssigned and UnitGroupRolesAssigned(unit)
    return {
        name = m.name,
        class = m.class,
        role = ROLE[role] or "No role",
        line = ((level and not Secret(level) and level > 0) and ("Level " .. level) or "Level unknown")
               .. " " .. (className or ""),
        state = state,
        verdict = verdict,
        rows = { { "Location", PR.LocationText(unit) }, { "Status", PR.StatusText(unit, guid) } },
        groups = groups,
    }
end

---------------------------------------------------------------------------
-- The frame
---------------------------------------------------------------------------
local f = CreateFrame("Frame", "AllSetOverlay", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
f:SetSize(WIDTH, 120)
f:SetFrameStrata("DIALOG")
f:SetClampedToScreen(true)
f:EnableMouse(true)
f:Hide()
if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                    edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    f:SetBackdropColor(0.05, 0.05, 0.07, 0.96)
    f:SetBackdropBorderColor(0.62, 0.52, 0.30)
end
tinsert(UISpecialFrames, "AllSetOverlay")     -- Esc closes it
PR.overlay = f

f.stripe = f:CreateTexture(nil, "ARTWORK")
f.stripe:SetPoint("TOPLEFT", 4, -4); f.stripe:SetPoint("TOPRIGHT", -4, -4); f.stripe:SetHeight(3)

f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
f.close:SetPoint("TOPRIGHT", 2, 2)

local function Text(font, width, justify, parent)
    local fs = (parent or f):CreateFontString(nil, "OVERLAY", font)
    fs:SetWidth(width)
    fs:SetJustifyH(justify or "LEFT")
    fs:SetJustifyV("TOP")
    fs:SetWordWrap(true)
    if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(true) end
    return fs
end

local INNER = WIDTH - 2 * PAD
f.name = Text("GameFontNormalLarge", INNER - 24)
f.sub = Text("GameFontHighlightSmall", INNER)

f.verdictBox = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
f.verdictBox:SetWidth(INNER)
if f.verdictBox.SetBackdrop then
    f.verdictBox:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
end
f.mark = PR.MakeMark(f.verdictBox, 24)
f.mark:SetPoint("TOPLEFT", 8, -8)
f.verdict = f.verdictBox:CreateFontString(nil, "OVERLAY", "GameFontNormal")
f.verdict:SetWidth(INNER - 8 - 24 - 8 - 8)
f.verdict:SetJustifyH("LEFT")
f.verdict:SetWordWrap(true)
f.verdict:SetPoint("TOPLEFT", f.mark, "TOPRIGHT", 8, -5)

f.rows = {}
for i = 1, 2 do
    f.rows[i] = { key = Text("GameFontDisableSmall", math.floor(INNER * 0.36)),
                  value = Text("GameFontHighlightSmall", math.floor(INNER * 0.62), "RIGHT") }
end

-- Groups of failing checks (only AddOns so far): a tinted box, the group's name, one line per failing item
f.groupBox = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
f.groupBox:SetWidth(INNER)
if f.groupBox.SetBackdrop then
    f.groupBox:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    f.groupBox:SetBackdropColor(0.11, 0.07, 0.05, 1)
    f.groupBox:SetBackdropBorderColor(0.35, 0.18, 0.07, 1)
end
f.groupBox:Hide()
f.groupName = Text("GameFontHighlight", INNER - 16, "LEFT", f.groupBox)
f.items = {}
local function Item(i)
    if not f.items[i] then
        local key = Text("GameFontHighlightSmall", math.floor((INNER - 16) * 0.5), "LEFT", f.groupBox)
        local value = Text("GameFontNormalSmall", math.floor((INNER - 16) * 0.48), "RIGHT", f.groupBox)
        value:SetTextColor(1.00, 0.60, 0.30)
        f.items[i] = { key = key, value = value }
    end
    return f.items[i]
end

local VERDICT_COLORS = {      -- background, border, text
    installed = { { 0.06, 0.14, 0.10 }, { 0.12, 0.35, 0.20 }, { 0.50, 0.88, 0.64 } },
    missing   = { { 0.16, 0.09, 0.04 }, { 0.48, 0.23, 0.06 }, { 1.00, 0.70, 0.48 } },
    notready  = { { 0.16, 0.09, 0.04 }, { 0.48, 0.23, 0.06 }, { 1.00, 0.70, 0.48 } },
    offline   = { { 0.10, 0.11, 0.13 }, { 0.20, 0.20, 0.25 }, { 0.82, 0.82, 0.85 } },
    checking  = { { 0.12, 0.10, 0.06 }, { 0.35, 0.29, 0.10 }, { 1.00, 0.85, 0.40 } },
}

local function H(fs) return math.ceil(fs:GetStringHeight() or 12) end

local function Layout()
    local y = -PAD - 4
    f.name:ClearAllPoints(); f.name:SetPoint("TOPLEFT", PAD, y)
    y = y - H(f.name) - 4
    f.sub:ClearAllPoints(); f.sub:SetPoint("TOPLEFT", PAD, y)
    y = y - H(f.sub) - 10
    local vh = math.max(24, H(f.verdict) + 10) + 16
    f.verdictBox:SetHeight(vh)
    f.verdictBox:ClearAllPoints(); f.verdictBox:SetPoint("TOPLEFT", PAD, y)
    y = y - vh - 10
    for _, r in ipairs(f.rows) do
        r.key:ClearAllPoints(); r.key:SetPoint("TOPLEFT", PAD, y)
        r.value:ClearAllPoints(); r.value:SetPoint("TOPRIGHT", -PAD, y)
        y = y - math.max(H(r.key), H(r.value)) - 6
    end
    local group = f.model and f.model.groups[1]
    for _, it in ipairs(f.items) do it.key:Hide(); it.value:Hide() end
    if group then
        y = y - 4
        local top = y
        y = y - 8
        f.groupName:ClearAllPoints(); f.groupName:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 8, y); f.groupName:Show()
        y = y - H(f.groupName) - 6
        for i in ipairs(group.items) do
            local it = Item(i)
            it.key:ClearAllPoints(); it.key:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 8, y); it.key:Show()
            it.value:ClearAllPoints(); it.value:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD - 8, y); it.value:Show()
            y = y - math.max(H(it.key), H(it.value)) - 5
        end
        y = y - 4
        f.groupBox:ClearAllPoints(); f.groupBox:SetPoint("TOPLEFT", PAD, top)
        f.groupBox:SetHeight(top - y); f.groupBox:Show()
        y = y - 6
    else
        f.groupBox:Hide(); f.groupName:Hide()
    end
    f:SetHeight(-y + PAD - 2)
end

function PR.RefreshOverlay()
    if not f:IsShown() or not f.guid then return end
    local model = PR.Model(f.guid)
    if not model then f:Hide(); return end
    f.model = model
    local color = model.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[model.class]
    local r, g, b = 1, 0.82, 0
    if color then r, g, b = color.r, color.g, color.b end
    f.stripe:SetColorTexture(r, g, b)
    f.name:SetText(model.name)
    f.name:SetTextColor(r, g, b)
    f.sub:SetText(model.role .. "  ·  " .. model.line)
    local c = VERDICT_COLORS[model.state]
    if f.verdictBox.SetBackdropColor then
        f.verdictBox:SetBackdropColor(c[1][1], c[1][2], c[1][3], 1)
        f.verdictBox:SetBackdropBorderColor(c[2][1], c[2][2], c[2][3], 1)
    end
    PR.PaintMark(f.mark, model.state)
    f.verdict:SetText(model.verdict)
    f.verdict:SetTextColor(c[3][1], c[3][2], c[3][3])
    for i, row in ipairs(model.rows) do
        f.rows[i].key:SetText(row[1])
        f.rows[i].value:SetText(row[2])
    end
    local group = model.groups[1]
    if group then
        f.groupName:SetText(group.name)
        for i, item in ipairs(group.items) do
            Item(i).key:SetText(item[1])
            Item(i).value:SetText(item[2])
        end
    end
    Layout()
end

function PR.ShowOverlay(guid, anchor)
    if not guid then return end
    f.guid = guid
    f:ClearAllPoints()
    if anchor then f:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 8, 0) else f:SetPoint("CENTER") end
    f:Show()
    PR.RefreshOverlay()
end

function PR.HideOverlay() f:Hide() end

-- Location, status and offline time change without any event we get for other players: look twice a second
local acc = 0
f:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (elapsed or 0)
    if acc >= 0.5 then acc = 0; PR.RefreshOverlay() end
end)
