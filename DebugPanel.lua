-- AllSet: the debug panel, the third click (badge, overlay, the name in the overlay). Everything AllSet
-- holds about one player, yourself included (with /allset debug when you're alone), as grouped key/value rows:
--   Player (what the game shows), AllSet (state, version, protocol, the last check), Cache (each shared row's
--   status, fingerprints and times), Rules (each rule's result), Bags (every bag slot: free and total slots, type),
--   Durability (every equipped item that has durability), Reagents (the class reagent: item IDs, count, list
--   version), Food and drink (buff food, plain food, drinks, a hunter's pet food), AddOns (every add-on with its state and letter)
--   and Cache, whole group. Every value comes from the cache and carries its source and age: "· local, 41 s ago".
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
local function Age(t) return t and PR.Ago(GetTime() - t) or "Never" end

-- " · local, 41 s ago": where a value in the cache came from and when it was last written or received.
-- Nothing when the cache never held it.
local function Tag(guid, key)
    local e = PR.CacheEntry(guid, key)
    if not (e and e.source) then return "" end
    return " · " .. e.source .. ", " .. PR.Ago(GetTime() - e.updatedAt)
end

-- One row: a value with its source and age appended
local function Row(rows, label, value, guid, key, color)
    rows[#rows + 1] = { label, value .. Tag(guid, key), color }
end

local CHECK_ANSWER = { you = "Not asked: this is you", offline = "Not asked: offline", waiting = "Waiting",
                       answered = "Answered", noanswer = "No answer" }

local function PlayerGroup(guid)
    local g = PR.GameState(guid)
    local classFile = PR.Get(guid, "game.classFile")
    local rows = {}
    Row(rows, "GUID", guid, guid, "game.guid")
    Row(rows, "Unit", PR.Get(guid, "game.unit") or "Unknown", guid, "game.unit")
    Row(rows, "Class", (g.class or "Unknown") .. (classFile and (" (" .. classFile .. ")") or ""), guid, "game.class")
    Row(rows, "Level", g.level and tostring(g.level) or "Unknown", guid, "game.level")
    Row(rows, "Role", ROLE[g.role] or "No role", guid, "game.role")
    Row(rows, "Location", g.zone or "Unknown", guid, "game.zone")
    Row(rows, "Within 40 yd", g.near == nil and "Unknown" or YesNo(g.near), guid, "game.near")
    Row(rows, "Status", PR.StatusText(g), guid, "game.status")
    return { name = "Player", rows = rows }
end

local function AllSetGroup(guid)
    local look = PR.Look(guid)
    local protocol = PR.Get(guid, "allset.protocol")
    if protocol == "older" then protocol = "Older than " .. PR.PROTOCOL
    elseif protocol then protocol = tostring(protocol)
    else protocol = "Unknown" end
    local rows = {}
    Row(rows, "State", STATE[PR.State(guid)], guid, "allset.state")
    rows[#rows + 1] = { "Shown as", STATE[look], (look == "notready" or look == "missing") and FAIL or nil }   -- calculated
    Row(rows, "Version", PR.Get(guid, "allset.version") or "Unknown", guid, "allset.version")
    Row(rows, "Protocol", protocol, guid, "allset.protocol")
    local at = PR.Get(guid, "check.at")
    Row(rows, "Last check", at and ("Started " .. PR.Ago(GetTime() - at))
        or (PR.check and "None since joining" or "None this session"), guid, "check.at")
    local answer = PR.Get(guid, "check.answer")
    if answer == "waiting" and PR.check and PR.check.done then answer = "noanswer" end
    Row(rows, "Answer", CHECK_ANSWER[answer] or "Not asked: joined later", guid, "check.answer")
    local since = PR.Get(guid, "check.badgeSince")
    Row(rows, "Badge shown since", since and PR.Ago(GetTime() - since) or "Not shown", guid, "check.badgeSince")
    local offlineSince = PR.Get(guid, "game.offlineSince")
    local offline
    if offlineSince then offline = PR.Ago(GetTime() - offlineSince)
    elseif PR.Get(guid, "game.status") ~= "offline" then offline = "Not offline"
    else offline = "Unknown" end
    Row(rows, "Offline since", offline, guid, "game.offlineSince")
    Row(rows, "Waiting for a changed row", YesNo(PR.Get(guid, "check.watch") ~= nil), guid, "check.watch")
    return { name = "AllSet", rows = rows }
end

-- Each item of the group table (Items.lua): its status, value source and age, when it entered the cache, and the
-- fingerprints heard, held and asked for, each with its age. The same keys for every player.
local function CacheGroup(guid)
    local rows = {}
    for _, item in ipairs(PR.ITEMS) do
        local name = item.name
        local e = PR.CacheEntry(guid, name)
        local status = ROW_STATUS[PR.RowStatus(guid, name)] .. ((e and e.fp) and Tag(guid, name) or "")
        if name == "reagents" and not PR.REAGENTS[PR.Get(guid, "game.classFile") or ""] then
            status = "Not sent: no reagent for this class"
        elseif name == "petFood" and PR.Get(guid, "game.classFile") ~= "HUNTER" then
            status = "Not sent: not a Hunter"
        end
        rows[#rows + 1] = { name, status }
        rows[#rows + 1] = { "Entered", e and Age(e.enteredAt) or "Never", nil, true }
        if item.inline then
            rows[#rows + 1] = { "Value (inline)", e and e.heard and (e.heard .. " · " .. Age(e.heardAt)) or "None", nil, true }
        else
            rows[#rows + 1] = { "Fingerprint heard", e and e.heard and (e.heard .. " · " .. Age(e.heardAt)) or "None",
                                nil, true }
            rows[#rows + 1] = { "Fingerprint held", e and e.fp or "None", nil, true }
            local asked = "None"
            if e and e.askedFp then
                asked = ("%s · %s, %d %s this session"):format(e.askedFp, Age(e.askedAt), e.asks,
                                                              e.asks == 1 and "ask" or "asks")
            end
            rows[#rows + 1] = { "Asked for", asked, nil, true }
            rows[#rows + 1] = { "Parts", e and e.parts and ("%d of %d · first %s"):format(e.parts, e.partsTotal,
                                                                                        Age(e.partsAt)) or "None",
                                nil, true }
        end
    end
    return { name = "Cache", rows = rows }
end

-- Each rule (Rules.lua): Pass, Fail with what fails, Off, or not judged while its row isn't here.
-- Calculated on every redraw, never stored, so nothing is appended.
local function RuleText(rule, guid, v, settings)
    if rule.name == "required-addons" then
        if v then return "Fail: " .. PR.ProblemText(v.problems) end
        if #settings.required == 0 then return "Pass: nothing required" end
        return "Pass"
    elseif rule.name == "reagents" then
        local row = PR.Row(guid, "reagents")
        local def = PR.REAGENTS[PR.Get(guid, "game.classFile") or ""]
        if v then return "Fail: no " .. def.label end
        if row and row.known and not row.newer then
            return row.learned and ("Pass: %d %s"):format(row.count, def.label) or "Pass: no spell uses it yet"
        end
        return "Pass: count unknown"
    elseif rule.name == "unspent-talent-points" then
        local n = PR.Row(guid, "unspentTalentPoints")
        local points = n and (n == 1 and "1 point" or (n .. " points")) or "points unknown"
        return (v and "Fail: " or "Pass: ") .. points
    elseif rule.name == "durability" then
        local row = PR.Row(guid, "durability") or { known = false }
        if not row.known then return "Not judged: the game didn't say" end
        local low = row.lowest
        if not low then return ("Pass: no items with durability (min. %d%%)"):format(settings.min) end
        return ("%s: lowest %d%%, %s (min. %d%%)"):format(v and "Fail" or "Pass", PR.Percent(low.current, low.max),
                                                          low.name, settings.min)
    elseif rule.always then
        return v and "Fail (always on)" or "Pass (always on)"
    end
    return v and "Fail" or "Pass"
end

local function RulesGroup(guid)
    local hasAllSet = PR.Get(guid, "allset.state") == "yes"
    local rows = {}
    for _, rule in ipairs(PR.DEFAULT_RULES) do
        local settings = PR.RuleSettings(rule.name)
        local v = PR.Violation(guid, rule.name)
        if settings and settings.enabled == false then
            rows[#rows + 1] = { rule.name, "Off" }
        elseif rule.name == "reagents" and not PR.REAGENTS[PR.Get(guid, "game.classFile") or ""] then
            rows[#rows + 1] = { rule.name, "Not judged: no reagent for this class" }
        elseif not v and not rule.always and not hasAllSet then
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

-- Every add-on in the player's row, in their game's order: "Disabled (O)", orange when a required one fails.
-- It is one cache row, so its source and age sit on the heading.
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
    return { name = ("AddOns: %d of %d loaded"):format(row.loaded, #row.list) .. Tag(guid, "addons"), rows = rows }
end

-- Every bag slot, the same keys for every player: "4 of 16 free, Bag", "4 of 24 free, Soul Bag", "No bag".
-- It is one cache row, so its source and age sit on the heading.
local function BagsGroup(guid)
    local row = PR.Row(guid, "bags")
    if not row then return { name = "Bags: " .. ROW_STATUS[PR.RowStatus(guid, "bags")], rows = {} } end
    if not row.known then return { name = "Bags: Unknown, the game didn't say" .. Tag(guid, "bags"), rows = {} } end
    local rows = {}
    for _, slot in ipairs(PR.BAG_SLOTS) do
        local b = row.bags[slot.bag]
        rows[#rows + 1] = { slot.label, b and ("%d of %d free, %s"):format(b.free, b.total, b.name) or "No bag" }
    end
    return { name = "Bags: " .. PR.FreeText(row.free, row.total) .. " in normal bags" .. Tag(guid, "bags"),
             rows = rows }
end

-- Every equipped item that has durability, in slot order: "Chest = 18 of 100 (18%) · network, 12 s ago". Each row
-- carries the source and age of the durability row it comes from; an item below the rule's minimum is orange.
-- Empty slots and items without durability are left out.
local function DurabilityGroup(guid)
    local row = PR.Row(guid, "durability")
    if not row then return { name = "Durability: " .. ROW_STATUS[PR.RowStatus(guid, "durability")], rows = {} } end
    if not row.known then return { name = "Durability: Unknown, the game didn't say" .. Tag(guid, "durability"), rows = {} } end
    if #row.slots == 0 then return { name = "Durability: No items with durability" .. Tag(guid, "durability"), rows = {} } end
    local settings = PR.RuleSettings("durability")
    local rows = {}
    for _, s in ipairs(row.slots) do
        local low = settings.enabled and s.current * 100 < settings.min * s.max
        Row(rows, s.name, ("%d of %d (%d%%)"):format(s.current, s.max, PR.Percent(s.current, s.max)), guid, "durability",
            low and FAIL or nil)
    end
    return { name = "Durability", rows = rows }
end

-- The class reagent, the same keys for every player: which reagent and its item IDs, the count, the list version.
-- It is one cache row, so its source and age sit on the heading.
local function ReagentsGroup(guid)
    local def = PR.REAGENTS[PR.Get(guid, "game.classFile") or ""]
    local status = PR.RowStatus(guid, "reagents")
    local row = PR.Row(guid, "reagents")
    local name = "Reagents: " .. ROW_STATUS[status] .. ((row or status == "older") and Tag(guid, "reagents") or "")
    if not def then name = "Reagents: None for this class" end
    local items = "None"
    if def and def.ammo then items = "The ammo slot's item"
    elseif def then
        local ids = {}
        for _, c in ipairs(def.counts) do ids[#ids + 1] = tostring(c.item) end
        items = table.concat(ids, ", ")
    end
    local count = "None"
    if row then
        if not row.known then count = "Unknown, the game didn't say"
        elseif row.newer then count = "Unknown, newer AllSet"
        elseif not row.learned then count = "No spell uses it yet"
        else count = tostring(row.count) end
    end
    local v = PR.Violation(guid, "reagents")
    return { name = name, rows = {
        { "Reagent", def and def.label or "None" },
        { "Item IDs", items },
        { "Count", count, v and FAIL or nil },
        { "List version", row and (row.newer and "Newer than " or "") .. PR.REAGENT_LIST or "None" },
    } }
end

-- Buff food, plain food and drinks that fit the player's level, each row with the source and age of the food row it
-- comes from. No Drinks row for a player without mana. Pet food last, for a hunter only, from the petFood row.
local PET_FOOD_STATUS = { older = "Unknown, older AllSet", pending = "Checking...", none = "None" }
local function PetFoodRow(rows, guid)
    if PR.Get(guid, "game.classFile") ~= "HUNTER" then return end
    local status = PR.RowStatus(guid, "petFood")
    local row = PR.Row(guid, "petFood")
    if status ~= "here" or not row then
        rows[#rows + 1] = { "Pet food", PET_FOOD_STATUS[status] or "None" }
    elseif not row.known then Row(rows, "Pet food", "Unknown, the game didn't say", guid, "petFood")
    elseif not row.pet then Row(rows, "Pet food", "No pet out", guid, "petFood")
    else Row(rows, "Pet food", tostring(row.count), guid, "petFood") end
end
local function FoodGroup(guid)
    local row = PR.Row(guid, "food")
    local rows = {}
    local name = "Food and drink"
    if not row then name = "Food and drink: " .. ROW_STATUS[PR.RowStatus(guid, "food")]
    elseif not row.known then name = "Food and drink: Unknown, the game didn't say" .. Tag(guid, "food")
    else
        Row(rows, "Buff food", tostring(row.buff), guid, "food")
        Row(rows, "Plain food", tostring(row.food), guid, "food")
        if row.drinks then Row(rows, "Drinks", tostring(row.drinks), guid, "food") end
    end
    PetFoodRow(rows, guid)
    return { name = name, rows = rows }
end

-- The cache as a whole: how much it holds and what is on its way
local function WholeGroup()
    local players, entries, byLocal, byNet = 0, 0, 0, 0
    for _, p in pairs(PR.players) do
        players = players + 1
        for _, e in pairs(p) do
            if e.source then
                entries = entries + 1
                if e.source == "network" then byNet = byNet + 1 else byLocal = byLocal + 1 end
            end
        end
    end
    local function Last(at, guid, key)
        if not at then return "None" end
        return ("%s (%s, %s)"):format(PR.Ago(GetTime() - at), key, PR.Get(guid, "game.name") or guid)
    end
    return { name = "Cache, whole group", rows = {
        { "Players", tostring(players) },
        { "Entries", ("%d: %d local, %d network"):format(entries, byLocal, byNet) },
        { "Last write", Last(PR.lastWriteAt, PR.lastWriteGUID, PR.lastWriteKey) },
        { "Last network write", Last(PR.lastNetAt, PR.lastNetGUID, PR.lastNetKey) },
        { "Asks waiting", tostring(PR.asksWaiting or 0) },
        { "Rows arriving", tostring(PR.RowsArriving and PR.RowsArriving() or 0) },
        { "Messages waiting", tostring(PR.QueueSize and PR.QueueSize() or 0) },
    } }
end

-- Everything the debug panel shows for one player, or nil if they are not in the group any more. Reads nothing
-- but the cache. Groups are { name, rows = { { key, value, color ("fail" | "pass" | nil), indented } } }.
function PR.DebugPanelModel(guid)
    if not (PR.players[guid] and PR.Get(guid, "game.unit")) then return nil end
    return { name = PR.Get(guid, "game.name"), class = PR.Get(guid, "game.classFile"), groups = {
        PlayerGroup(guid), AllSetGroup(guid), CacheGroup(guid), RulesGroup(guid), BagsGroup(guid), DurabilityGroup(guid),
        ReagentsGroup(guid), FoodGroup(guid), AddOnsGroup(guid), WholeGroup(),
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
    if not PR.RefreshGameRows(f.guid) then f:Hide(); return end   -- the game rows, read again right before drawing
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
