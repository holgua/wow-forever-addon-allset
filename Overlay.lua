-- AllSet: the overlay a badge opens. One player, always the latest state:
--   name, assigned role, level and class; the verdict; Location; Status; Unspent talent points; Durability (the
--   equipped item with the lowest durability, or the broken ones); Food and drink (buff food, plain food and drinks
--   that fit the player's level, and a hunter's pet food); the class reagent (Ammo, Soul Shard, Ankh, Rebirth
--   seeds: only for those classes, once a spell uses it, last so that every other key stays in its place); the Bag
--   space group:
--   free slots of the normal bags, then of each special bag type; and the AddOns group: how many add-ons are loaded
--   and every one that isn't. A required one that fails is orange.
-- Text is never cut short: every line wraps and the overlay grows to fit. Clicking the name opens the debug panel.
local _, ns = ...
local PR = ns.PR

local WIDTH = 260
local PAD = 12
local ROLE = { TANK = "Tank", HEALER = "Healer", DAMAGER = "Damage" }
local VERDICT = { installed = "Has AllSet", notready = "Not ready", missing = "No AllSet", checking = "Checking..." }
local OFFLINE_VERDICT = { yes = "Had AllSet before going offline", no = "Didn't have AllSet before going offline" }

local STATUS = { ghost = "Ghost", dead = "Dead", afk = "AFK", dnd = "DND", online = "Online" }

function PR.Duration(seconds)
    seconds = math.max(0, math.floor(seconds))
    if seconds < 60 then return "less than 1 min" end
    local m = math.floor(seconds / 60)
    if m < 60 then return m .. " min" end
    return ("%d h %d min"):format(math.floor(m / 60), m % 60)
end

-- "Westfall (within 40 yd)"
function PR.LocationText(g)
    if not g.zone then return "Unknown" end
    return g.near and (g.zone .. " (within 40 yd)") or g.zone
end

-- "Offline for 28 min", "Ghost", "Online"
function PR.StatusText(g)
    if g.status == "offline" then
        return g.offlineFor and ("Offline for " .. PR.Duration(g.offlineFor)) or "Offline"
    end
    return STATUS[g.status]
end

-- "2" (failing when the rule is broken), "Checking...", "Unknown, older AllSet", "Unknown"
function PR.TalentPointsRow(guid, violation)
    local status = PR.RowStatus(guid, "unspentTalentPoints")
    if status == "older" then return "Unknown, older AllSet" end
    if status == "pending" then return "Checking..." end
    local n = PR.Row(guid, "unspentTalentPoints")
    if not n then return "Unknown" end
    return tostring(n), violation and true or false
end

-- "Lowest 18% (Chest)", with ", min. 30%" when the durability rule fails; "Broken: Hands, Feet" when an item is
-- at 0; "No items with durability"; "Checking...", "Unknown, older AllSet", "Unknown". Formatted once per row.
local durabilityText = setmetatable({}, { __mode = "k" })   -- [decoded row] = text
function PR.DurabilityRow(guid, violation)
    local status = PR.RowStatus(guid, "durability")
    if status == "older" then return "Unknown, older AllSet" end
    if status == "pending" then return "Checking..." end
    local row = PR.Row(guid, "durability")
    if not (row and row.known) then return "Unknown" end
    if not durabilityText[row] then
        local low = row.lowest
        if not low then durabilityText[row] = "No items with durability"
        elseif #row.broken > 0 then durabilityText[row] = "Broken: " .. table.concat(row.broken, ", ")
        else durabilityText[row] = ("Lowest %d%% (%s)"):format(PR.Percent(low.current, low.max), low.name) end
    end
    if violation and #row.broken == 0 then return durabilityText[row] .. ", min. " .. violation.min .. "%", true end
    return durabilityText[row], violation and true or false
end

-- The class reagent row: { "Ankh", "3" }, orange when the rule fails; nil for a class without one, and while the
-- player knows no spell that uses it. Made once per row: the overlay redraws twice a second.
local REAGENT_STATUS = { older = "Unknown, older AllSet", pending = "Checking...", unknown = "Unknown",
                         newer = "Unknown, newer AllSet" }
local reagentRows = setmetatable({}, { __mode = "k" })     -- [decoded row] = { [true | false] = row }
local reagentStatus = {}                                    -- [label] = { [status] = row }
function PR.ReagentRow(guid, violation)
    local def = PR.REAGENTS[PR.Get(guid, "game.classFile") or ""]
    if not def then return nil end
    local status = PR.RowStatus(guid, "reagents")
    local row = PR.Row(guid, "reagents")
    if status == "here" and row and row.known and not row.newer then
        if not row.learned then return nil end
        local fail = violation and true or false
        local t = reagentRows[row]
        if not t then t = {}; reagentRows[row] = t end
        t[fail] = t[fail] or { def.label, tostring(row.count), fail }
        return t[fail]
    end
    if status == "here" then status = (row and row.newer) and "newer" or "unknown" end
    if not REAGENT_STATUS[status] then status = "unknown" end
    local t = reagentStatus[def.label]
    if not t then t = {}; reagentStatus[def.label] = t end
    t[status] = t[status] or { def.label, REAGENT_STATUS[status] }
    return t[status]
end

-- A hunter's pet food, appended to the food and drink line: ", 40 pet food", ", no pet out", ", pet food unknown";
-- nothing for other classes. Made once per row.
local PET_STATUS = { older = ", pet food unknown, older AllSet", pending = ", pet food checking...", none = ", pet food unknown" }
local petText = setmetatable({}, { __mode = "k" })   -- [decoded row] = text
local function PetFoodSuffix(guid)
    if PR.Get(guid, "game.classFile") ~= "HUNTER" then return "" end
    local status = PR.RowStatus(guid, "petFood")
    if status ~= "here" then return PET_STATUS[status] end
    local row = PR.Row(guid, "petFood")
    if not (row and row.known) then return PET_STATUS.none end
    if not petText[row] then
        petText[row] = row.pet and (", %d pet food"):format(row.count) or ", no pet out"
    end
    return petText[row]
end

-- "5 buff food, 20 plain food, 40 drinks"; no drinks for a player without mana: "10 buff food, 30 plain food"; a
-- hunter's pet food last: "10 buff food, 30 plain food, 40 drinks, 25 pet food"; "Checking...", "Unknown, older
-- AllSet", "Unknown". Formatted once per row and pet food text.
local foodText = setmetatable({}, { __mode = "k" })   -- [decoded row] = { text, [pet food text] = line }
function PR.FoodRow(guid)
    local status = PR.RowStatus(guid, "food")
    if status == "older" then return "Unknown, older AllSet" end
    if status == "pending" then return "Checking..." end
    local row = PR.Row(guid, "food")
    if not (row and row.known) then return "Unknown" end
    local t = foodText[row]
    if not t then
        local text = ("%d buff food, %d plain food"):format(row.buff, row.food)
        if row.drinks then text = text .. (", %d %s"):format(row.drinks, row.drinks == 1 and "drink" or "drinks") end
        t = { text = text }
        foodText[row] = t
    end
    local pet = PetFoodSuffix(guid)
    if not t[pet] then t[pet] = t.text .. pet end
    return t[pet]
end

-- The AddOns group: "AddOns: 56 of 58 loaded", then every add-on that isn't loaded with its state,
-- then every loaded one.
-- Items are { name, label, failing }; failing ones break the required-addons rule.
function PR.AddOnsGroup(guid, violation)
    local status = PR.RowStatus(guid, "addons")
    if status == "older" then return { name = "AddOns: Unknown, older AllSet", items = {} } end
    if status == "pending" then return { name = "AddOns: Checking...", items = {} } end
    local row = PR.Row(guid, "addons")
    if not row then return { name = "AddOns: Unknown", items = {} } end
    local failing = {}
    if violation then for _, x in ipairs(violation.problems) do failing[x.name:lower()] = true end end
    local items = {}
    for _, a in ipairs(row.list) do
        if a.letter ~= "L" then
            local req = failing[a.folder:lower()] or false
            local label = PR.AddOnStateInfo(a.letter).label
            items[#items + 1] = { a.folder, req and (label .. ", required") or label, req }
        end
    end
    if violation then                                   -- required, but not installed at all
        for _, x in ipairs(violation.problems) do
            if x.letter == "M" then items[#items + 1] = { x.name, "Missing, required", true } end
        end
    end
    for _, a in ipairs(row.list) do                     -- then every loaded add-on
        if a.letter == "L" then items[#items + 1] = { a.folder, "Loaded", false } end
    end
    return { name = ("AddOns: %d of %d loaded"):format(row.loaded, #row.list), items = items }
end

-- "12 of 80 free (15%)". Rounded, but never 0% while a slot is free or 100% while one is taken.
function PR.FreeText(free, total)
    if total <= 0 then return ("%d of %d free"):format(free, total) end
    return ("%d of %d free (%d%%)"):format(free, total, PR.Percent(free, total))
end

-- The Bag space group: "Bag space: 12 of 80 free (15%)" for the backpack and the normal bags, then one line per
-- special bag type ("Soul Bag", "4 of 24 free (17%)"), bags of the same type added up. Formatted once per row:
-- the overlay redraws twice a second.
local BAGS_OLDER = { name = "Bag space: Unknown, older AllSet", items = {} }
local BAGS_PENDING = { name = "Bag space: Checking...", items = {} }
local BAGS_UNKNOWN = { name = "Bag space: Unknown", items = {} }
local bagsFormatted = setmetatable({}, { __mode = "k" })   -- [decoded row] = group
function PR.BagsGroup(guid)
    local status = PR.RowStatus(guid, "bags")
    if status == "older" then return BAGS_OLDER end
    if status == "pending" then return BAGS_PENDING end
    local row = PR.Row(guid, "bags")
    if not (row and row.known) then return BAGS_UNKNOWN end
    if not bagsFormatted[row] then
        local items = {}
        for _, t in ipairs(row.types) do items[#items + 1] = { t.name, PR.FreeText(t.free, t.total), false } end
        bagsFormatted[row] = { name = "Bag space: " .. PR.FreeText(row.free, row.total), items = items }
    end
    return bagsFormatted[row]
end

-- Everything the overlay shows for one player, or nil if they are not in the group any more.
-- It only formats, and reads nothing but the cache: the state comes from PR.State and PR.GameState, the
-- judgement from the rules.
function PR.Model(guid)
    if not (PR.players[guid] and PR.Get(guid, "game.unit")) then return nil end
    local state = PR.Look(guid)
    local allset = PR.Get(guid, "allset.state")
    local addonViolation = allset == "yes" and PR.Violation(guid, "required-addons")
    local verdict = VERDICT[state]
    if state == "offline" then
        verdict = OFFLINE_VERDICT[allset or ""] or "Not checked before going offline"
        if addonViolation then verdict = "Not ready before going offline" end
    end
    local talentViolation = allset == "yes" and PR.Violation(guid, "unspent-talent-points")
    local durabilityViolation = allset == "yes" and PR.Violation(guid, "durability")
    if state == "offline" and (talentViolation or durabilityViolation) then verdict = "Not ready before going offline" end
    local talents, talentsFail = PR.TalentPointsRow(guid, talentViolation)
    local durability, durabilityFail = PR.DurabilityRow(guid, durabilityViolation)
    local g = PR.GameState(guid)
    local reagentViolation = allset == "yes" and PR.Violation(guid, "reagents")
    if state == "offline" and reagentViolation then verdict = "Not ready before going offline" end
    local rows = { { "Location", PR.LocationText(g) }, { "Status", PR.StatusText(g) },
                   { "Unspent talent points", talents, talentsFail }, { "Durability", durability, durabilityFail },
                   { "Food and drink", PR.FoodRow(guid) }, PR.ReagentRow(guid, reagentViolation) }
    local groups = { PR.BagsGroup(guid), PR.AddOnsGroup(guid, addonViolation) }
    return {
        name = PR.Get(guid, "game.name"),
        class = PR.Get(guid, "game.classFile"),
        role = ROLE[g.role] or "No role",
        line = (g.level and ("Level " .. g.level) or "Level unknown") .. " " .. (g.class or ""),
        state = state,
        verdict = verdict,
        rows = rows,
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

-- The name opens the debug panel: everything AllSet holds about this player (DebugPanel.lua)
f.nameButton = CreateFrame("Button", nil, f)
f.nameButton:SetPoint("TOPLEFT", f.name, "TOPLEFT")
f.nameButton:SetPoint("BOTTOMRIGHT", f.name, "BOTTOMRIGHT")
f.nameButton:SetScript("OnClick", function() if PR.ShowDebugPanel then PR.ShowDebugPanel(f.guid) end end)
f.nameButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Click: debug panel")
    GameTooltip:Show()
end)
f.nameButton:SetScript("OnLeave", function() GameTooltip:Hide() end)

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
for i = 1, 6 do      -- Location, Status, Unspent talent points, Durability, Food and drink, the class reagent (some classes)
    f.rows[i] = { key = Text("GameFontDisableSmall", math.floor(INNER * 0.36)),
                  value = Text("GameFontHighlightSmall", math.floor(INNER * 0.62), "RIGHT") }
end

-- Groups (Bag space, AddOns): each a tinted box with the group's name and one line per item. Made on first use.
f.groups = {}
local function Group(n)
    if not f.groups[n] then
        local box = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
        box:SetWidth(INNER)
        if box.SetBackdrop then
            box:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            box:SetBackdropColor(0.08, 0.08, 0.09, 1)
            box:SetBackdropBorderColor(0.25, 0.25, 0.28, 1)
        end
        box:Hide()
        f.groups[n] = { box = box, name = Text("GameFontHighlight", INNER - 16, "LEFT", box), items = {} }
    end
    return f.groups[n]
end
local function Item(g, i)
    if not g.items[i] then
        local key = Text("GameFontHighlightSmall", math.floor((INNER - 16) * 0.5), "LEFT", g.box)
        local value = Text("GameFontNormalSmall", math.floor((INNER - 16) * 0.48), "RIGHT", g.box)
        g.items[i] = { key = key, value = value }
    end
    return g.items[i]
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
    local shown = f.model and #f.model.rows or #f.rows
    for i, r in ipairs(f.rows) do
        if i <= shown then
            r.key:ClearAllPoints(); r.key:SetPoint("TOPLEFT", PAD, y); r.key:Show()
            r.value:ClearAllPoints(); r.value:SetPoint("TOPRIGHT", -PAD, y); r.value:Show()
            y = y - math.max(H(r.key), H(r.value)) - 6
        else
            r.key:Hide(); r.value:Hide()
        end
    end
    local groups = f.model and f.model.groups or {}
    for n, g in ipairs(f.groups) do
        for _, it in ipairs(g.items) do it.key:Hide(); it.value:Hide() end
        if not groups[n] then g.box:Hide(); g.name:Hide() end
    end
    for n, group in ipairs(groups) do
        local g = Group(n)
        y = y - 4
        local top = y
        y = y - 8
        g.name:ClearAllPoints(); g.name:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 8, y); g.name:Show()
        y = y - H(g.name) - 6
        for i in ipairs(group.items) do
            local it = Item(g, i)
            it.key:ClearAllPoints(); it.key:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 8, y); it.key:Show()
            it.value:ClearAllPoints(); it.value:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD - 8, y); it.value:Show()
            y = y - math.max(H(it.key), H(it.value)) - 5
        end
        y = y - 4
        g.box:ClearAllPoints(); g.box:SetPoint("TOPLEFT", PAD, top)
        g.box:SetHeight(top - y); g.box:Show()
        y = y - 6
    end
    f:SetHeight(-y + PAD - 2)
end

function PR.RefreshOverlay()
    if not f:IsShown() or not f.guid then return end
    -- Location, status and distance change without events: the game rows are read again right before drawing
    if not PR.RefreshGameRows(f.guid) then PR.HideOverlay(); return end
    local model = PR.Model(f.guid)
    if not model then PR.HideOverlay(); return end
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
        if row[3] then f.rows[i].value:SetTextColor(1.00, 0.60, 0.30) else f.rows[i].value:SetTextColor(1, 1, 1) end
    end
    for n, group in ipairs(model.groups) do
        local box = Group(n)
        box.name:SetText(group.name)
        for i, item in ipairs(group.items) do
            local it = Item(box, i)
            it.key:SetText(item[1])
            it.value:SetText(item[2])
            if item[3] then it.value:SetTextColor(1.00, 0.60, 0.30) else it.value:SetTextColor(0.85, 0.85, 0.85) end
        end
    end
    Layout()
end

function PR.ShowOverlay(guid, anchor)
    if not guid then return end
    if guid ~= f.guid and PR.HideDebugPanel then PR.HideDebugPanel() end   -- the debug panel belongs to the old player
    f.guid = guid
    f:ClearAllPoints()
    if anchor then f:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 8, 0) else f:SetPoint("CENTER") end
    f:Show()
    PR.RefreshOverlay()
end

function PR.HideOverlay()
    f:Hide()
    if PR.HideDebugPanel then PR.HideDebugPanel() end
end

-- Location, status and offline time change without any event we get for other players: look twice a second
local acc = 0
f:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (elapsed or 0)
    if acc >= 0.5 then acc = 0; PR.RefreshOverlay() end
end)
