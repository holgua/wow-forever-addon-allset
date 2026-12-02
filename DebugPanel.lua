-- AllSet: the debug panel, the third click (badge, overlay, the name in the overlay). Everything AllSet
-- holds about one player, yourself included (with /allset debug when you're alone), as grouped key/value rows:
--   Player (what the game shows), AllSet (state, version, protocol, the last check), Group table (each item's
--   row and fingerprints), Rules (each rule's result) and AddOns (every add-on with its state and letter).
-- It is for debugging, so it shows what the overlay leaves out on purpose: versions, times, fingerprints.
-- Like the overlay it only formats; text is never cut short, and a panel taller than the screen scrolls.
local _, ns = ...
local PR = ns.PR

local WIDTH = 360
local PAD = 12
local ROLE = { TANK = "Tank", HEALER = "Healer", DAMAGER = "Damage" }
local STATE = { installed = "Has AllSet", missing = "No AllSet", offline = "Offline", checking = "Checking...",
                notready = "Not ready" }
local ROW_STATUS = { here = "Here", pending = "Checking...", older = "Unknown, older AllSet", none = "None" }
local NOT_JUDGED = { pending = "Not judged: waiting for the %s row", older = "Not judged: older AllSet",
                     none = "Not judged: no %s row" }
local FAIL, PASS = "fail", "pass"

-- "8 s ago", "2 min 10 s ago", "1 h 5 min ago"
function PR.Ago(seconds)
    seconds = math.max(0, math.floor(seconds))
    if seconds < 60 then return seconds .. " s ago" end
    local m = math.floor(seconds / 60)
    if m < 60 then return ("%d min %d s ago"):format(m, seconds % 60) end
    return ("%d h %d min ago"):format(math.floor(m / 60), m % 60)
end

local function YesNo(v) return v and "Yes" or "No" end

-- The last check, as this client ran it: when, and what this player did in it
local function CheckRows(rows, guid)
    local check = PR.check
    if not check then
        rows[#rows + 1] = { "Last check", "None this session" }
        return
    end
    rows[#rows + 1] = { "Last check", "Started " .. PR.Ago(GetTime() - check.at) }
    local asked = check.asked and check.asked[guid]
    local answer
    if asked == "you" then answer = "Not asked: this is you"
    elseif asked == "offline" then answer = "Not asked: offline"
    elseif asked == "online" then
        if not check.pending[guid] then answer = "Answered"
        elseif check.done then answer = "No answer"
        else answer = "Waiting" end
    else answer = "Not asked: joined later" end
    rows[#rows + 1] = { "Answer", answer }
end

local function PlayerGroup(unit, guid, m)
    local g = PR.GameState(unit, guid)
    return { name = "Player", rows = {
        { "GUID", guid },
        { "Unit", unit },
        { "Class", (g.class or "Unknown") .. (m.class and (" (" .. m.class .. ")") or "") },
        { "Level", g.level and tostring(g.level) or "Unknown" },
        { "Role", ROLE[g.role] or "No role" },
        { "Location", g.zone or "Unknown" },
        { "Within 40 yd", g.near == nil and "Unknown" or YesNo(g.near) },
        { "Status", PR.StatusText(g) },
    } }
end

local function AllSetGroup(unit, guid)
    local p = PR.players[guid] or {}
    local look = PR.Look(guid, unit)
    local protocol = "Unknown"
    if p.older then protocol = "Older than " .. PR.PROTOCOL
    elseif p.fps then protocol = tostring(PR.PROTOCOL) end
    local rows = {
        { "State", STATE[PR.State(guid, unit)] },
        { "Shown as", STATE[look], (look == "notready" or look == "missing") and FAIL or nil },
        { "Version", p.version or "Unknown" },
        { "Protocol", protocol },
    }
    CheckRows(rows, guid)
    rows[#rows + 1] = { "Badge shown since", p.finalAt and PR.Ago(GetTime() - p.finalAt) or "Not shown" }
    local offline
    if p.offlineSince then offline = PR.Ago(GetTime() - p.offlineSince)
    elseif PR.IsOnline(unit) then offline = "Not offline"
    else offline = "Unknown" end
    rows[#rows + 1] = { "Offline since", offline }
    rows[#rows + 1] = { "Waiting for a changed row", YesNo(p.watch ~= nil) }
    return { name = "AllSet", rows = rows }
end

-- Each item of the group table (Items.lua): its status, and the fingerprints heard, held and asked for
local function TableGroup(guid)
    local p = PR.players[guid] or {}
    local rows = {}
    for _, item in ipairs(PR.ITEMS) do
        local name = item.name
        rows[#rows + 1] = { name, ROW_STATUS[PR.RowStatus(guid, name)] }
        local heard = p.fps and p.fps[name]
        if item.inline then
            rows[#rows + 1] = { "Value (inline)", heard or "None", nil, true }
        else
            local row = p.rows and p.rows[name]
            rows[#rows + 1] = { "Fingerprint heard", heard or "None", nil, true }
            rows[#rows + 1] = { "Fingerprint held", row and row.fp or "None", nil, true }
            rows[#rows + 1] = { "Asked for", p.asked and p.asked[name] or "None", nil, true }
        end
    end
    return { name = "Group table", rows = rows }
end

-- Each rule (Rules.lua): Pass, Fail with what fails, Off, or not judged while its row isn't here
local function RuleText(rule, guid, v, settings)
    if rule.name == "required-addons" then
        if v then return "Fail: " .. PR.ProblemText(v.problems) end
        if #settings.required == 0 then return "Pass: nothing required" end
        return "Pass"
    elseif rule.name == "unspent-talent-points" then
        local n = PR.Row(guid, "unspentTalentPoints")
        local points = n and (n == 1 and "1 point" or (n .. " points")) or "points unknown"
        return (v and "Fail: " or "Pass: ") .. points
    elseif rule.always then
        return v and "Fail (always on)" or "Pass (always on)"
    end
    return v and "Fail" or "Pass"
end

local function RulesGroup(guid)
    local p = PR.players[guid]
    local rows = {}
    for _, rule in ipairs(PR.DEFAULT_RULES) do
        local settings = PR.RuleSettings(rule.name)
        local v = PR.Violation(guid, rule.name)
        if settings and settings.enabled == false then
            rows[#rows + 1] = { rule.name, "Off" }
        elseif not v and not rule.always and not (p and p.allset == "yes") then
            rows[#rows + 1] = { rule.name, "Not judged: no AllSet" }
        elseif not v and rule.uses and PR.RowStatus(guid, rule.uses) ~= "here" then
            rows[#rows + 1] = { rule.name, NOT_JUDGED[PR.RowStatus(guid, rule.uses)]:format(rule.uses) }
        else
            rows[#rows + 1] = { rule.name, RuleText(rule, guid, v, settings), v and FAIL or PASS }
        end
        if rule.name == "required-addons" and #settings.required > 0 then
            rows[#rows + 1] = { "Required", table.concat(settings.required, ", "), nil, true }
        end
    end
    return { name = "Rules", rows = rows }
end

-- Every add-on in the player's row, in their game's order: "Disabled (O)", orange when a required one fails
local function AddOnsGroup(guid)
    local status = PR.RowStatus(guid, "addons")
    local row = PR.Row(guid, "addons")
    if not row then return { name = "AddOns: " .. ROW_STATUS[status], rows = {} } end
    local failing = {}
    local v = PR.Violation(guid, "required-addons")
    if v then for _, x in ipairs(v.problems) do failing[x.name:lower()] = true end end
    local rows = {}
    for _, a in ipairs(row.list) do
        rows[#rows + 1] = { a.folder, ("%s (%s)"):format(PR.AddOnStateInfo(a.letter).label, a.letter),
                            failing[a.folder:lower()] and FAIL or nil }
    end
    return { name = ("AddOns: %d of %d loaded"):format(row.loaded, #row.list), rows = rows }
end

-- Everything the debug panel shows for one player, or nil if they are not in the group any more.
-- Groups are { name, rows = { { key, value, color ("fail" | "pass" | nil), indented } } }.
function PR.DebugPanelModel(guid)
    local unit, m = PR.UnitForGUID(guid)
    if not unit then return nil end
    return { name = m.name, class = m.class, groups = {
        PlayerGroup(unit, guid, m), AllSetGroup(unit, guid), TableGroup(guid), RulesGroup(guid), AddOnsGroup(guid),
    } }
end

---------------------------------------------------------------------------
-- The frame: the overlay's style, one tinted box per group, scrolling when taller than the screen
---------------------------------------------------------------------------
local f = CreateFrame("Frame", "AllSetDebugPanel", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
f:SetSize(WIDTH, 200)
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
tinsert(UISpecialFrames, "AllSetDebugPanel")     -- Esc closes it
PR.debugPanel = f

f.stripe = f:CreateTexture(nil, "ARTWORK")
f.stripe:SetPoint("TOPLEFT", 4, -4); f.stripe:SetPoint("TOPRIGHT", -4, -4); f.stripe:SetHeight(3)
f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
f.close:SetPoint("TOPRIGHT", 2, 2)

local function Text(parent, font, width, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", font)
    fs:SetWidth(width)
    fs:SetJustifyH(justify or "LEFT")
    fs:SetJustifyV("TOP")
    fs:SetWordWrap(true)
    if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(true) end
    return fs
end

local INNER = WIDTH - 2 * PAD
f.name = Text(f, "GameFontNormalLarge", INNER - 24)
f.name:SetPoint("TOPLEFT", PAD, -PAD - 4)
f.sub = Text(f, "GameFontHighlightSmall", INNER)
f.sub:SetText("Debug panel")

-- The groups scroll below the header
f.scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
f.content = CreateFrame("Frame", nil, f.scroll)
f.content:SetWidth(INNER)
f.scroll:SetScrollChild(f.content)

local BOX_INNER = INNER - 16
local boxes, lines = {}, {}
f.boxes, f.lines = boxes, lines
local function Box(i)
    if not boxes[i] then
        local b = CreateFrame("Frame", nil, f.content, BackdropTemplateMixin and "BackdropTemplate" or nil)
        b:SetWidth(INNER)
        if b.SetBackdrop then
            b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            b:SetBackdropColor(0.08, 0.08, 0.09, 1)
            b:SetBackdropBorderColor(0.25, 0.25, 0.28, 1)
        end
        b.title = Text(f.content, "GameFontHighlight", BOX_INNER)
        boxes[i] = b
    end
    return boxes[i]
end
local function Line(i)
    if not lines[i] then
        lines[i] = { key = Text(f.content, "GameFontDisableSmall", math.floor(BOX_INNER * 0.45)),
                     value = Text(f.content, "GameFontHighlightSmall", math.floor(BOX_INNER * 0.53), "RIGHT") }
    end
    return lines[i]
end

local function H(fs) return math.ceil(fs:GetStringHeight() or 12) end

local function Draw(model)
    for _, b in ipairs(boxes) do b:Hide(); b.title:Hide() end
    for _, l in ipairs(lines) do l.key:Hide(); l.value:Hide() end
    local y, n = 0, 0
    for i, group in ipairs(model.groups) do
        local b = Box(i)
        local top = y
        b.from, b.to = n + 1, n + #group.rows
        y = y - 8
        b.title:SetText(group.name)
        b.title:ClearAllPoints(); b.title:SetPoint("TOPLEFT", f.content, "TOPLEFT", 8, y); b.title:Show()
        y = y - H(b.title) - 4
        for _, row in ipairs(group.rows) do
            n = n + 1
            local l = Line(n)
            l.key:SetText(row[1])
            l.value:SetText(row[2])
            if row[3] == "fail" then l.value:SetTextColor(1.00, 0.60, 0.30)
            elseif row[3] == "pass" then l.value:SetTextColor(0.50, 0.88, 0.64)
            else l.value:SetTextColor(1, 1, 1) end
            l.key:SetWidth(math.floor(BOX_INNER * 0.45) - (row[4] and 10 or 0))
            l.key:ClearAllPoints(); l.key:SetPoint("TOPLEFT", f.content, "TOPLEFT", row[4] and 18 or 8, y); l.key:Show()
            l.value:ClearAllPoints(); l.value:SetPoint("TOPRIGHT", f.content, "TOPRIGHT", -8, y); l.value:Show()
            y = y - math.max(H(l.key), H(l.value)) - 3
        end
        y = y - 6
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", f.content, "TOPLEFT", 0, top)
        b:SetHeight(top - y); b:Show()
        y = y - 8
    end
    local contentH = -y
    f.content:SetHeight(contentH)
    local headH = PAD + 4 + H(f.name) + 4 + H(f.sub) + 10
    local screen = UIParent:GetHeight() or 0
    local maxH = screen > 300 and (screen - 40) or 800
    local height = math.min(headH + contentH + PAD, maxH)
    f.sub:ClearAllPoints(); f.sub:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -4)
    f.scroll:ClearAllPoints()
    f.scroll:SetPoint("TOPLEFT", PAD, -headH)
    f.scroll:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    f:SetHeight(height)
end

function PR.RefreshDebugPanel()
    if not f:IsShown() or not f.guid then return end
    local model = PR.DebugPanelModel(f.guid)
    if not model then f:Hide(); return end
    f.model = model
    local color = model.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[model.class]
    local r, g, b = 1, 0.82, 0
    if color then r, g, b = color.r, color.g, color.b end
    f.stripe:SetColorTexture(r, g, b)
    f.name:SetText(model.name)
    f.name:SetTextColor(r, g, b)
    Draw(model)
end

-- Opens next to the overlay
function PR.ShowDebugPanel(guid)
    if not guid then return end
    f.guid = guid
    f:ClearAllPoints()
    if PR.overlay and PR.overlay:IsShown() then f:SetPoint("TOPLEFT", PR.overlay, "TOPRIGHT", 8, 0)
    else f:SetPoint("CENTER") end
    f:Show()
    PR.RefreshDebugPanel()
end

function PR.HideDebugPanel() f:Hide() end

-- Closing the overlay (Esc, its close button) closes the debug panel too
if PR.overlay and PR.overlay.HookScript then PR.overlay:HookScript("OnHide", function() f:Hide() end) end

-- Times and the game's view change without events: look twice a second, like the overlay
local acc = 0
f:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (elapsed or 0)
    if acc >= 0.5 then acc = 0; PR.RefreshDebugPanel() end
end)
