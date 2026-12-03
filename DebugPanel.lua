-- AllSet: the debug panel, the one panel AllSet has. A click on a badge opens it for that player, the minimap button
-- for yourself. Everything AllSet holds about one player, as a collapsible tree like the game's Statistics tab, one
-- category per group:
--   Player (what the game shows), AllSet (state, version, protocol, the last check), Talents (unspent talent points),
--   Durability (every equipped item that has durability), Item level (every equipment slot), Food and drink (buff
--   food, plain food, drinks, a hunter's pet food), Reagents (the class reagent: item IDs, count, list version),
--   Bags (normal bags together, each special bag type, every bag slot), AddOns (every add-on with its state and
--   letter), Cache (one subcategory per shared row: status, fingerprints and times) and Cache, whole group. The last two start closed.
-- Plain state only: no rule results, no verdict, no colours for pass or fail. Badges and chat lines show those.
-- Every value comes from the cache and carries its source and age: "· local, 41 s ago". A category whose rows all
-- come from one cache entry carries it once, on its first row.
-- It only formats; text is never cut short, and a panel taller than the screen scrolls.
local _, ns = ...
local PR = ns.PR

local WIDTH = 440
local PAD = 12
local ROLE = { TANK = "Tank", HEALER = "Healer", DAMAGER = "Damage" }
local STATE = { installed = "Has AllSet", missing = "No AllSet", offline = "Offline", checking = "Checking..." }
local ROW_STATUS = { here = "Here", pending = "Checking...", older = "Unknown, older AllSet", none = "None" }
local STATUS = { ghost = "Ghost", dead = "Dead", afk = "AFK", dnd = "DND", online = "Online" }

-- "less than 1 min", "28 min", "1 h 5 min"
function PR.Duration(seconds)
    seconds = math.max(0, math.floor(seconds))
    if seconds < 60 then return "less than 1 min" end
    local m = math.floor(seconds / 60)
    if m < 60 then return m .. " min" end
    return ("%d h %d min"):format(math.floor(m / 60), m % 60)
end

-- "Offline for 28 min", "Ghost", "Online"
function PR.StatusText(g)
    if g.status == "offline" then
        return g.offlineFor and ("Offline for " .. PR.Duration(g.offlineFor)) or "Offline"
    end
    return STATUS[g.status]
end

-- "12 of 80 free (15%)". Rounded, but never 0% while a slot is free or 100% while one is taken.
function PR.FreeText(free, total)
    if total <= 0 then return ("%d of %d free"):format(free, total) end
    return ("%d of %d free (%d%%)"):format(free, total, PR.Percent(free, total))
end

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

-- The model is rebuilt every second while the panel is open, so its tables are reused instead of made new: E makes a
-- row, L a list, Grp a category. Everything taken is given back when the next model starts (Reuse).
local entries, lists, usedE, usedL = {}, {}, 0, 0
local function E(k, v)
    usedE = usedE + 1
    local e = entries[usedE]
    if not e then e = {}; entries[usedE] = e end
    e[1], e[2] = k, v
    return e
end
local function L()
    usedL = usedL + 1
    local t = lists[usedL]
    if not t then t = {}; lists[usedL] = t end
    for i = #t, 1, -1 do t[i] = nil end
    t.name, t.rows, t.subs = nil, nil, nil
    return t
end
local function Add(rows, k, v) rows[#rows + 1] = E(k, v) end
local function Grp(name, rows, subs)
    local g = L()
    g.name, g.rows, g.subs = name, rows, subs
    return g
end
local function One(name, k, v)          -- a category with a single row
    local rows = L()
    Add(rows, k, v)
    return Grp(name, rows)
end
local function Reuse() usedE, usedL = 0, 0 end

-- " · local, 41 s ago": where a value in the cache came from and when it was last written or received.
-- Nothing when the cache never held it.
local function Tag(guid, key)
    local e = PR.CacheEntry(guid, key)
    if not (e and e.source) then return "" end
    return " · " .. e.source .. ", " .. PR.Ago(GetTime() - e.updatedAt)
end

-- One row: a value with its source and age appended
local function Row(rows, label, value, guid, key)
    Add(rows, label, value .. Tag(guid, key))
end

local CHECK_ANSWER = { you = "Not asked: this is you", offline = "Not asked: offline", waiting = "Waiting",
                       answered = "Answered", noanswer = "No answer" }

local function PlayerGroup(guid)
    local g = PR.GameState(guid)
    local classFile = PR.Get(guid, "game.classFile")
    local rows = L()
    Row(rows, "Name", PR.Get(guid, "game.displayName") or "Unknown", guid, "game.displayName")
    Row(rows, "Name for whispers", PR.Get(guid, "game.name") or "Unknown", guid, "game.name")
    Row(rows, "GUID", guid, guid, "game.guid")
    Row(rows, "Unit", PR.Get(guid, "game.unit") or "Unknown", guid, "game.unit")
    Row(rows, "Class", (g.class or "Unknown") .. (classFile and (" (" .. classFile .. ")") or ""), guid, "game.class")
    Row(rows, "Level", g.level and tostring(g.level) or "Unknown", guid, "game.level")
    Row(rows, "Role", ROLE[g.role] or "No role", guid, "game.role")
    Row(rows, "Location", g.zone or "Unknown", guid, "game.zone")
    Row(rows, "Within 40 yd", g.near == nil and "Unknown" or YesNo(g.near), guid, "game.near")
    Row(rows, "Status", PR.StatusText(g), guid, "game.status")
    return Grp("Player", rows)
end

local function AllSetGroup(guid)
    local protocol = PR.Get(guid, "allset.protocol")
    if protocol == "older" then protocol = "Older than " .. PR.PROTOCOL
    elseif protocol then protocol = tostring(protocol)
    else protocol = "Unknown" end
    local rows = L()
    Row(rows, "State", STATE[PR.State(guid)], guid, "allset.state")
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
    return Grp("AllSet", rows)
end

-- Each item of the group table (Items.lua) as its own subcategory: its status with the value's source and age, when it
-- entered the cache, and the fingerprints heard, held and asked for, each with its age. The same keys for every player.
-- Built only while the category is open.
local function CacheGroup(guid, closed)
    local subs = L()
    if closed then return Grp("Cache", L(), subs) end
    for _, item in ipairs(PR.ITEMS) do
        local name = item.name
        local e = PR.CacheEntry(guid, name)
        local status = ROW_STATUS[PR.RowStatus(guid, name)] .. ((e and e.fp) and Tag(guid, name) or "")
        if name == "reagents" and not PR.REAGENTS[PR.Get(guid, "game.classFile") or ""] then
            status = "Not sent: no reagent for this class"
        elseif name == "petFood" and PR.Get(guid, "game.classFile") ~= "HUNTER" then
            status = "Not sent: not a Hunter"
        end
        local rows = L()
        Add(rows, "Status", status)
        Add(rows, "Entered", e and Age(e.enteredAt) or "Never")
        if item.inline then
            Add(rows, "Value (inline)", e and e.heard and (e.heard .. " · " .. Age(e.heardAt)) or "None")
        else
            Add(rows, "Fingerprint heard", e and e.heard and (e.heard .. " · " .. Age(e.heardAt)) or "None")
            Add(rows, "Fingerprint held", e and e.fp or "None")
            local asked = "None"
            if e and e.askedFp then
                asked = ("%s · %s, %d %s this session"):format(e.askedFp, Age(e.askedAt), e.asks,
                                                              e.asks == 1 and "ask" or "asks")
            end
            Add(rows, "Asked for", asked)
            Add(rows, "Parts", e and e.parts and ("%d of %d · first %s"):format(e.parts, e.partsTotal, Age(e.partsAt))
                               or "None")
        end
        subs[#subs + 1] = Grp(name, rows)
    end
    return Grp("Cache", L(), subs)
end

-- Every add-on in the player's row, in their game's order: "Disabled (O)". The first row, "Loaded add-ons", carries
-- the row's source and age.
local function AddOnsGroup(guid)
    local row = PR.Row(guid, "addons")
    if not row then return One("AddOns", "Loaded add-ons", ROW_STATUS[PR.RowStatus(guid, "addons")]) end
    local rows = L()
    Add(rows, "Loaded add-ons", ("%d of %d"):format(row.loaded, #row.list) .. Tag(guid, "addons"))
    for _, a in ipairs(row.list) do
        Add(rows, a.folder, ("%s (%s)"):format(PR.AddOnStateInfo(a.letter).label, a.letter))
    end
    return Grp("AddOns", rows)
end

-- "Normal bags" first (the backpack and every normal bag together), with the row's source and age, then each special
-- bag type added up ("Soul Bag total" = "4 of 36 free (11%)"), then every bag slot, the same keys for every player:
-- "4 of 16 free, Bag", "4 of 24 free, Soul Bag", "No bag".
local function BagsGroup(guid)
    local row = PR.Row(guid, "bags")
    if not row then return One("Bags", "Normal bags", ROW_STATUS[PR.RowStatus(guid, "bags")]) end
    if not row.known then return One("Bags", "Normal bags", "Unknown, the game didn't say" .. Tag(guid, "bags")) end
    local rows = L()
    Add(rows, "Normal bags", PR.FreeText(row.free, row.total) .. Tag(guid, "bags"))
    for _, t in ipairs(row.types) do Add(rows, t.name .. " total", PR.FreeText(t.free, t.total)) end
    for _, slot in ipairs(PR.BAG_SLOTS) do
        local b = row.bags[slot.bag]
        Add(rows, slot.label, b and ("%d of %d free, %s"):format(b.free, b.total, b.name) or "No bag")
    end
    return Grp("Bags", rows)
end

-- Every equipped item that has durability, in slot order: "Chest = 18 of 100 (18%) · network, 12 s ago", each row with
-- the source and age of the durability row it comes from. Empty slots and items without durability are left out. When
-- there is nothing to list, one row says why: "Equipped items = No items with durability", "Checking..." and so on.
local function DurabilityGroup(guid)
    local row = PR.Row(guid, "durability")
    local key = "Equipped items"
    if not row then return One("Durability", key, ROW_STATUS[PR.RowStatus(guid, "durability")]) end
    if not row.known then return One("Durability", key, "Unknown, the game didn't say" .. Tag(guid, "durability")) end
    if #row.slots == 0 then return One("Durability", key, "No items with durability" .. Tag(guid, "durability")) end
    local rows = L()
    for _, s in ipairs(row.slots) do
        Row(rows, s.name, ("%d of %d (%d%%)"):format(s.current, s.max, PR.Percent(s.current, s.max)), guid, "durability")
    end
    return Grp("Durability", rows)
end

-- Every equipment slot, in slot order, the same keys for every player: "Head = 24", "Shirt = Not equipped". The first
-- slot carries the row's source and age. When there is no row, one row says why: "Equipped items = Checking...".
local function ItemLevelGroup(guid)
    local row = PR.Row(guid, "itemLevels")
    local key = "Equipped items"
    if not row then return One("Item level", key, ROW_STATUS[PR.RowStatus(guid, "itemLevels")]) end
    if not row.known then return One("Item level", key, "Unknown, the game didn't say" .. Tag(guid, "itemLevels")) end
    local rows = L()
    for i, slot in ipairs(PR.EQUIPMENT_SLOTS) do
        local level, value = row.slots[slot], "Not equipped"
        if level then value = tostring(level) elseif level == false then value = "Unknown, the game didn't say" end
        if i == 1 then value = value .. Tag(guid, "itemLevels") end
        Add(rows, PR.SlotName(slot), value)
    end
    return Grp("Item level", rows)
end

-- Unspent talent points: "2 · network, 12 s ago"
local function TalentsGroup(guid)
    local status = PR.RowStatus(guid, "unspentTalentPoints")
    local n = PR.Row(guid, "unspentTalentPoints")
    local value
    if status ~= "here" then value = ROW_STATUS[status] .. (status == "older" and Tag(guid, "unspentTalentPoints") or "")
    elseif n == nil then value = "Unknown, the game didn't say" .. Tag(guid, "unspentTalentPoints")
    else value = tostring(n) .. Tag(guid, "unspentTalentPoints") end
    return One("Talents", "Unspent talent points", value)
end

-- The class reagent, the same keys for every player: which reagent and its item IDs, the count with the row's source
-- and age, the list version.
local itemIDs = {}      -- [reagent definition] = "17034, 17035": made once
local function ReagentsGroup(guid)
    local def = PR.REAGENTS[PR.Get(guid, "game.classFile") or ""]
    local status = PR.RowStatus(guid, "reagents")
    local row = PR.Row(guid, "reagents")
    local items = "None"
    if def and def.ammo then items = "The ammo slot's item"
    elseif def then
        if not itemIDs[def] then
            local ids = {}
            for _, c in ipairs(def.counts) do ids[#ids + 1] = tostring(c.item) end
            itemIDs[def] = table.concat(ids, ", ")
        end
        items = itemIDs[def]
    end
    local count = "None"
    if row then
        if not row.known then count = "Unknown, the game didn't say"
        elseif row.newer then count = "Unknown, newer AllSet"
        elseif not row.learned then count = "No spell uses it yet"
        else count = tostring(row.count) end
        count = count .. Tag(guid, "reagents")
    elseif def then
        count = ROW_STATUS[status] .. (status == "older" and Tag(guid, "reagents") or "")
    end
    local rows = L()
    Add(rows, "Reagent", def and def.label or "None")
    Add(rows, "Item IDs", items)
    Add(rows, "Count", count)
    Add(rows, "List version", row and (row.newer and "Newer than " or "") .. PR.REAGENT_LIST or "None")
    return Grp("Reagents", rows)
end

-- Buff food, plain food and drinks that fit the player's level, each row with the source and age of the food row it
-- comes from. No Drinks row for a player without mana. Pet food last, for a hunter only, from the petFood row.
local PET_FOOD_STATUS = { older = "Unknown, older AllSet", pending = "Checking...", none = "None" }
local function PetFoodRow(rows, guid)
    if PR.Get(guid, "game.classFile") ~= "HUNTER" then return end
    local status = PR.RowStatus(guid, "petFood")
    local row = PR.Row(guid, "petFood")
    if status ~= "here" or not row then Add(rows, "Pet food", PET_FOOD_STATUS[status] or "None")
    elseif not row.known then Row(rows, "Pet food", "Unknown, the game didn't say", guid, "petFood")
    elseif not row.pet then Row(rows, "Pet food", "No pet out", guid, "petFood")
    else Row(rows, "Pet food", tostring(row.count), guid, "petFood") end
end
local function FoodGroup(guid)
    local row = PR.Row(guid, "food")
    local rows = L()
    if not row or not row.known then
        local status = row and ("Unknown, the game didn't say" .. Tag(guid, "food")) or ROW_STATUS[PR.RowStatus(guid, "food")]
        Add(rows, "Buff food", status)
        Add(rows, "Plain food", status)
    else
        Row(rows, "Buff food", tostring(row.buff), guid, "food")
        Row(rows, "Plain food", tostring(row.food), guid, "food")
        if row.drinks then Row(rows, "Drinks", tostring(row.drinks), guid, "food") end
    end
    PetFoodRow(rows, guid)
    return Grp("Food and drink", rows)
end

-- The cache as a whole: how much it holds and what is on its way. Built only while the category is open.
local function Last(at, guid, key)
    if not at then return "None" end
    return ("%s (%s, %s)"):format(PR.Ago(GetTime() - at), key, PR.Get(guid, "game.displayName") or guid)
end
local function WholeGroup(closed)
    local rows = L()
    if closed then return Grp("Cache, whole group", rows) end
    local players, all, byLocal, byNet = 0, 0, 0, 0
    for _, p in pairs(PR.players) do
        players = players + 1
        for _, e in pairs(p) do
            if e.source then
                all = all + 1
                if e.source == "network" then byNet = byNet + 1 else byLocal = byLocal + 1 end
            end
        end
    end
    Add(rows, "Players", tostring(players))
    Add(rows, "Entries", ("%d: %d local, %d network"):format(all, byLocal, byNet))
    Add(rows, "Last write", Last(PR.lastWriteAt, PR.lastWriteGUID, PR.lastWriteKey))
    Add(rows, "Last network write", Last(PR.lastNetAt, PR.lastNetGUID, PR.lastNetKey))
    Add(rows, "Asks waiting", tostring(PR.asksWaiting or 0))
    Add(rows, "Rows arriving", tostring(PR.RowsArriving and PR.RowsArriving() or 0))
    Add(rows, "Messages waiting", tostring(PR.QueueSize and PR.QueueSize() or 0))
    return Grp("Cache, whole group", rows)
end

-- Everything the panel shows for one player, or nil if they are not in the group any more. Reads nothing but the
-- cache. A tree like the game's Statistics tab: groups are categories
-- { name, rows = { { key, value } }, subs = { { name, rows } } }, rows first, then the subcategories. closed(name)
-- says which categories are closed: the two cache categories aren't built then. The tables are reused: a model is
-- valid until the next one is made.
local model = { groups = {} }
function PR.DebugPanelModel(guid, closed)
    if not (PR.players[guid] and PR.Get(guid, "game.unit")) then return nil end
    Reuse()
    local g = model.groups
    model.name = PR.Get(guid, "game.displayName") or PR.Get(guid, "game.name")
    model.class = PR.Get(guid, "game.classFile")
    g[1], g[2], g[3], g[4], g[5] = PlayerGroup(guid), AllSetGroup(guid), TalentsGroup(guid), DurabilityGroup(guid),
                                   ItemLevelGroup(guid)
    g[6], g[7], g[8], g[9] = FoodGroup(guid), ReagentsGroup(guid), BagsGroup(guid), AddOnsGroup(guid)
    g[10] = CacheGroup(guid, closed and closed("Cache"))
    g[11] = WholeGroup(closed and closed("Cache, whole group"))
    return model
end

---------------------------------------------------------------------------
-- The frame: a collapsible tree in the style of the game's Statistics tab. Each category is a wide bar with its
-- name in gold and a minus (open) or plus (closed) on the right; each subcategory has the small plus/minus button
-- on the left. Keys on the left, values right-aligned. Clicking a category or subcategory opens or closes it, and
-- what is closed stays closed (AllSetDB.debugCollapsed, by "Category" or "Category/Subcategory"). Built from plain
-- frames, so it doesn't depend on the game's own Statistics code. Scrolls when taller than the screen.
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
    if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(false) end   -- wrap between words only, never inside one
    return fs
end

local INNER = WIDTH - 2 * PAD
f.name = Text(f, "GameFontNormalLarge", INNER - 24)
f.name:SetPoint("TOPLEFT", PAD, -PAD - 4)
f.sub = Text(f, "GameFontHighlightSmall", INNER)
f.sub:SetText("AllSet")

-- The tree scrolls below the header
f.scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
f.content = CreateFrame("Frame", nil, f.scroll)
f.content:SetWidth(INNER)
f.scroll:SetScrollChild(f.content)

local CAT_H, SUB_H = 24, 20                  -- the smallest heights of a category bar and a subcategory line
-- One column for every key: rows start at ROW_X, under a category or a subcategory alike; a subcategory's button sits
-- left of that column, its name in it.
local ROW_X, SUB_X = 30, 8
local KEY_RIGHT = math.floor(INNER * 0.5)    -- keys end here, values take the rest, right-aligned
local VALUE_W = INNER - KEY_RIGHT - 14
local GOLD = { 1, 0.82, 0 }

local cats, subs, lines = {}, {}, {}
f.cats, f.subs, f.lines = cats, subs, lines
f.drawn = {}        -- what the last redraw showed, in order: { kind = "cat" | "sub" | "row", obj, path, collapsed }
f.drawnCount = 0

-- What starts closed until it is opened: the cache itself is for debugging AllSet, not the player
local CLOSED_AT_FIRST = { ["Cache"] = true, ["Cache, whole group"] = true }
local function Collapsed(path)
    local c = PR.db and PR.db.debugCollapsed
    local v = c and c[path]
    if v == nil then return CLOSED_AT_FIRST[path] or false end
    return v
end

local Draw
local function Toggle(button)
    PR.db = PR.db or {}
    PR.db.debugCollapsed = PR.db.debugCollapsed or {}
    local closed = not Collapsed(button.path)
    if closed == (CLOSED_AT_FIRST[button.path] or false) then closed = nil end   -- back to how it starts: nothing saved
    PR.db.debugCollapsed[button.path] = closed
    if f.model then Draw(f.model) end
end

-- A category: a wide bar, gold name, minus or plus on the right
local function Cat(i)
    if not cats[i] then
        local b = CreateFrame("Button", nil, f.content, BackdropTemplateMixin and "BackdropTemplate" or nil)
        b:SetWidth(INNER)
        if b.SetBackdrop then
            b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            b:SetBackdropColor(0.20, 0.15, 0.08, 0.95)
            b:SetBackdropBorderColor(0.55, 0.45, 0.25, 1)
        end
        if b.SetHighlightTexture then b:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD") end
        b.label = Text(b, "GameFontNormal", INNER - 44)
        b.label:SetPoint("LEFT", 10, 0)
        b.minus = b:CreateTexture(nil, "OVERLAY")
        b.minus:SetSize(14, 3); b.minus:SetPoint("RIGHT", -12, 0); b.minus:SetColorTexture(GOLD[1], GOLD[2], GOLD[3])
        b.plus = b:CreateTexture(nil, "OVERLAY")              -- the upright stroke that turns the minus into a plus
        b.plus:SetSize(3, 14); b.plus:SetPoint("CENTER", b.minus, "CENTER", 0, 0)
        b.plus:SetColorTexture(GOLD[1], GOLD[2], GOLD[3])
        b:SetScript("OnClick", Toggle)
        cats[i] = b
    end
    return cats[i]
end

-- A subcategory: the small plus/minus button, then the name
local function Sub(i)
    if not subs[i] then
        local b = CreateFrame("Button", nil, f.content)
        b:SetWidth(INNER - SUB_X)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(16, 16); b.icon:SetPoint("LEFT", 0, 0)
        b.label = Text(b, "GameFontHighlight", INNER - ROW_X)
        b.label:SetPoint("LEFT", b, "LEFT", ROW_X - SUB_X, 0)
        if b.SetHighlightTexture then b:SetHighlightTexture("Interface\\Buttons\\UI-PlusButton-Hilight", "ADD") end
        b:SetScript("OnClick", Toggle)
        subs[i] = b
    end
    return subs[i]
end

local function Line(i)
    if not lines[i] then
        lines[i] = { key = Text(f.content, "GameFontHighlightSmall", KEY_RIGHT - ROW_X),
                     value = Text(f.content, "GameFontHighlightSmall", VALUE_W, "RIGHT") }
    end
    return lines[i]
end

local function H(fs) return math.ceil(fs:GetStringHeight() or 12) end

local y, nCat, nSub, nLine
local function Mark(kind, obj, path, collapsed)
    f.drawnCount = f.drawnCount + 1
    local d = f.drawn[f.drawnCount] or {}
    f.drawn[f.drawnCount] = d
    d.kind, d.obj, d.path, d.collapsed = kind, obj, path, collapsed
end

local function DrawRows(rows, path)
    local x = ROW_X
    for _, row in ipairs(rows) do
        nLine = nLine + 1
        local l = Line(nLine)
        l.key:SetText(row[1])
        l.value:SetText(row[2])
        l.key:SetWidth(KEY_RIGHT - x)
        l.key:ClearAllPoints(); l.key:SetPoint("TOPLEFT", f.content, "TOPLEFT", x, y); l.key:Show()
        l.value:ClearAllPoints(); l.value:SetPoint("TOPRIGHT", f.content, "TOPRIGHT", -8, y); l.value:Show()
        y = y - math.max(H(l.key), H(l.value)) - 5
        Mark("row", l, path)
    end
end

function Draw(m)
    for _, b in ipairs(cats) do b:Hide() end
    for _, b in ipairs(subs) do b:Hide() end
    for _, l in ipairs(lines) do l.key:Hide(); l.value:Hide() end
    y, nCat, nSub, nLine = 0, 0, 0, 0
    f.drawnCount = 0
    for _, group in ipairs(m.groups) do
        nCat = nCat + 1
        local c = Cat(nCat)
        local closed = Collapsed(group.name)
        c.path = group.name
        c.label:SetText(group.name)
        c.plus:SetShown(closed)
        local h = math.max(CAT_H, H(c.label) + 10)
        c:SetHeight(h)
        c:ClearAllPoints(); c:SetPoint("TOPLEFT", f.content, "TOPLEFT", 0, y); c:Show()
        y = y - h - 6
        Mark("cat", c, group.name, closed)
        if not closed then
            DrawRows(group.rows, group.name)
            for _, sub in ipairs(group.subs or {}) do
                nSub = nSub + 1
                local s = Sub(nSub)
                local path = group.name .. "/" .. sub.name
                local subClosed = Collapsed(path)
                s.path = path
                s.label:SetText(sub.name)
                s.icon:SetTexture(subClosed and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
                local sh = math.max(SUB_H, H(s.label) + 4)
                s:SetHeight(sh)
                s:ClearAllPoints(); s:SetPoint("TOPLEFT", f.content, "TOPLEFT", SUB_X, y); s:Show()
                y = y - sh - 4
                Mark("sub", s, path, subClosed)
                if not subClosed then DrawRows(sub.rows, path) end
            end
            y = y - 4
        end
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
    local m = PR.DebugPanelModel(f.guid, Collapsed)
    if not m then f:Hide(); return end
    f.model = m
    local color = model.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[model.class]
    local r, g, b = 1, 0.82, 0
    if color then r, g, b = color.r, color.g, color.b end
    f.stripe:SetColorTexture(r, g, b)
    f.name:SetText(m.name)
    f.name:SetTextColor(r, g, b)
    Draw(m)
end

-- Opens next to what was clicked: right of a badge, below and left of the minimap button, or in the middle
function PR.ShowDebugPanel(guid, anchor, below)
    if not guid then return end
    f.guid = guid
    f:ClearAllPoints()
    if anchor and below then f:SetPoint("TOPRIGHT", anchor, "BOTTOMLEFT", 0, 0)
    elseif anchor then f:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 8, 0)
    else f:SetPoint("CENTER") end
    f:Show()
    PR.RefreshDebugPanel()
end

function PR.HideDebugPanel() f:Hide() end

-- Your own panel (the minimap button), in a group or not: your own rows read fresh and stored, the game's view of you
-- read, nothing sent.
function PR.ShowOwnDebugPanel(anchor, below)
    local me = UnitGUID("player")
    if not me then return end
    PR.myGUID = PR.myGUID or me
    PR.RefreshFrequentRows()
    PR.StoreOwnRows()
    PR.Put(me, "allset.state", "yes", "local")
    PR.Put(me, "allset.version", PR.VERSION, "local")
    if not PR.RefreshGameRows(me) then return end
    PR.ShowDebugPanel(me, anchor, below)
end

-- Times and the game's view change without events: look twice a second
local acc = 0
f:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (elapsed or 0)
    if acc >= 0.5 then acc = 0; PR.RefreshDebugPanel() end
end)
