-- Layer: presentation
-- AllSet: the boss window (Holger, 23 Dec 2026: "i want them clickable like the quests and show a boss panel/window similar
-- in look and style like the quest panel/window"; boss-window/ in the project files, the mock-up's round 3:
-- https://claude.ai/artifact/4c2d3f6JTkvsNjjeAbEjmt). A click on a boss of the Dungeons tab's side panel
-- (DungeonDetails.lua) opens it where the quest panel opens, as wide, on the same parchment (PR.SideWindow, QuestPanel.lua).
-- Never both: opening one closes the other. From the top:
--   the banner: the dungeon's painting, darker; at its foot on the left the boss's name and "Level 21 Defias Kingpin",
--   the game's own title, and "optional" or "rare"; right of them its 3D model, drawn by the game from its NPC ID
--   (a pair's or group's first), which a drag turns. A game that draws no model leaves the painting. The names have their
--   column, the model its own: neither covers the other;
--   under it, scrolling where it would be higher than the AllSet window:
--   the parchment: how many adds, unless the fight's text names them; "Needs lvl 20.0" and your party's level on a strip
--   in the chart's red, orange and green, from the same math (PR.DungeonBossFight, DungeonRating.lua); without a level
--   neither; Story, The fight and Where to find him, each only where AllSet knows it: texts of their own (docs/dungeons/
--   bosses.json) that the game loads with the first boss clicked (PR.LoadBossTexts, AddOns.lua). Without them the rest stays;
--   Drops, the epic ones first, then by chance (DungeonData.lua's order): icon, name and slot, who of the party it is for
--   (its class's own armour at its level, the weapons it can use: PR.ClassUses), the chance, the game's own item hover.
--   A boss without a known drop has no such plate.
-- Clicking the same line again, Esc or the close button closes it; it closes with the Dungeons tab and with another
-- dungeon selected. It moves (Motion.lua): opening it or another boss draws in place; a party that changes glides the mark
-- and flips the texts. Reads only the cache and static data; draws again only when what it shows changed.
local _, ns = ...
local PR = ns.PR
local Motion = PR.Motion

local S = PR.SideWindow
local SIDE, SHEET_W, IN, TEXT_W = S.SIDE, S.SHEET_W, S.IN, S.TEXT_W
local BANNER_H, FOOT_H = 172, 60
local NAME_X, NAME_W = 10, 146            -- the banner's left edge to the names; their column
local MODEL_X = NAME_X + NAME_W + 2       -- the model's column, from there to the banner's right edge
local BAR_W, BAR_H = TEXT_W - S.NAME_W - S.COUNT_W - 6, S.BAR_H    -- the strip
local TOP, HEAD_GAP, TEXT_GAP = 10, 12, 3 -- the parchment's edge to its text; over a heading, under it
local AROUND = 4                          -- the strip's levels below orange and above green
local MARK_W, MARK_H = 2, 12
local ICON, ROW_GAP, HEAD_H = 28, S.BOX_GAP, 30
local ROW_W, CHANCE_W = SHEET_W - 12, 36
local DROP_W = ROW_W - ICON - 7 - CHANCE_W - 6
local SCROLL_W, THUMB_MIN, WHEEL = 8, 24, 40
local SMALL = "GameFontHighlightSmall"
local GOLD, WHITE, MUTED = { 1, 0.82, 0 }, { 1, 1, 1 }, PR.HOVER.MUTED
local GREY, GREY_CODE = { 0.66, 0.66, 0.66 }, "|cffa8a8a8"
local NONE = {}
local FLAT = "Interface\\Buttons\\WHITE8x8"
local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
-- The grades' colours as ink on the parchment
local INK_GRADE = { good = { 0.21, 0.35, 0.11 }, warn = { 0.46, 0.30, 0 }, bad = { 0.56, 0.12, 0.09 } }
-- An item's quality colour, blue and purple lighter: small on a dark plate the game's own are hard to read (the design
-- review of 23 Dec 2026)
local LIGHTER = { [3] = { 0.23, 0.61, 1 }, [4] = { 0.75, 0.48, 0.96 } }

---------------------------------------------------------------------------
-- What it says (PR.BossPanelModel)
---------------------------------------------------------------------------
-- "Level 21 Defias Kingpin, optional": the level, the game's own title without its "The", the kind
local function Sub(b, title)
    title = title and title:gsub("^The ", "")
    local sub = b.level and "Level " .. b.level .. (title and " " .. title or "")
                or title and title .. ", level unknown" or "Level unknown"
    return sub .. (b.kind and ", " .. b.kind or "")
end
-- A drop chance: whole percents, a decimal under 1%; "" when it isn't known
local function Chance(c)
    if not c then return "" end
    return (c < 1 and ("%.1f"):format(c) or tostring(math.floor(c + 0.5))) .. "%"
end
-- "For: Aldric, Brakka", "For: everyone", "For: nobody in your party" (alone "For: other classes"); a player whose class
-- isn't known is left out, and nil when that leaves nothing to say
local function For(use, players)
    if not use then return nil end
    local names, unknown = {}, false
    for _, guid in ipairs(players) do
        local uses = PR.ClassUses(use, PR.Get(guid, "game.classFile"), PR.Get(guid, "game.level"))
        if uses == nil then unknown = true
        elseif uses then
            local c = PR.ClassRGB(guid)
            names[#names + 1] = ("|cff%02x%02x%02x%s|r"):format(c[1] * 255, c[2] * 255, c[3] * 255, PR.FirstName(guid))
        end
    end
    if names[1] then
        return "For: " .. (#players > 1 and #names == #players and "everyone" or table.concat(names, ", "))
    end
    if unknown then return nil end
    return "For: " .. (#players > 1 and "nobody in your party" or "other classes")
end
-- d: the dungeon; i: the boss's place in its list; players: the players rated (guids). Returns { name, sub, npc, adds (nil: the
-- fight's text names them), texts = { { heading, text } }, fight (PR.DungeonBossFight's, or nil), needs ("Needs lvl 20.0"),
-- party ("lvl 22.1"), drops = { { id, text, color, icon, chance, who } } }
function PR.BossPanelModel(d, i, players)
    local b = PR.DungeonDetails(d.name).bosses[i]
    local t = PR.BossText(b.npc) or NONE
    local m = { name = b.name, npc = b.npc, sub = Sub(b, t.title), texts = {}, drops = {} }
    if not t.fight then m.adds = PR.DungeonAddsText(b):gsub("^%l", string.upper) end
    for _, part in ipairs({ { "Story", t.story }, { "The fight", t.fight }, { "Where to find " .. (t.who or "him"), t.place } }) do
        if part[2] then m.texts[#m.texts + 1] = part end
    end
    local fight = PR.DungeonBossFight(d, b, players)
    if fight then
        m.fight = fight
        m.needs = ("Needs %slvl %.1f"):format(fight.atLeast and "at least " or "", fight.green)
        m.party = fight.party and ("lvl %.1f"):format(fight.party) or nil
    end
    local items = PR.myGUID and PR.Get(PR.myGUID, "game.dungeonItems")
    for k, drop in ipairs(b.drops) do
        local item = items and items[drop[1]]
        m.drops[k] = { id = drop[1], chance = Chance(drop[2]), icon = item and item.icon or UNKNOWN_ICON,
                       text = item and (item.name .. (item.slot and (" " .. GREY_CODE .. item.slot .. "|r") or "")) or PR.LOADING,
                       color = item and (LIGHTER[item.quality] or PR.QUALITY_RGB[item.quality] or WHITE) or MUTED,
                       who = item and For(item.use, players) or "" }
    end
    return m
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local host = PR.dungeonPanel
local f = S.New("AllSetBossPanel", host)
PR.bossPanel = f

-- The banner: the painting, a shade over it, the model, and over that the foot's shade with the names
local banner = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
f.banner = banner
banner:SetPoint("TOPLEFT", f, "TOPLEFT", SIDE, -SIDE)
banner:SetSize(SHEET_W, BANNER_H)
host.Painting(banner, 1)
banner.dim = banner:CreateTexture(nil, "BORDER")
banner.dim:SetAllPoints()
banner.dim:SetColorTexture(0, 0, 0, 0.38)
if banner.SetBackdrop then
    banner:SetBackdrop({ edgeFile = FLAT, edgeSize = 1 })
    banner:SetBackdropBorderColor(0.48, 0.35, 0.21)
end
f.figure = CreateFrame("PlayerModel", nil, banner)
f.figure:SetSize(SHEET_W - MODEL_X - 3, BANNER_H - 4)
f.figure:SetPoint("TOPLEFT", banner, "TOPLEFT", MODEL_X, -3)
local front = CreateFrame("Frame", nil, banner)
f.front = front
front:SetAllPoints()
front.foot = front:CreateTexture(nil, "BACKGROUND")
front.foot:SetPoint("BOTTOMLEFT", 1, 0)
front.foot:SetPoint("BOTTOMRIGHT", -1, 0)
front.foot:SetHeight(FOOT_H)
front.foot:SetTexture(FLAT)
if CreateColor then front.foot:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0.85), CreateColor(0, 0, 0, 0)) end
front.sub = PR.WrapText(front, SMALL, NAME_W)
front.sub:SetPoint("BOTTOMLEFT", front, "BOTTOMLEFT", NAME_X, 9)
front.sub:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
front.name = PR.WrapText(front, "AllSetDungeonBanner", NAME_W)
front.name:SetPoint("BOTTOMLEFT", front.sub, "TOPLEFT", 0, 2)
-- One over the other: the painting, the model, the names, the close button; over all of the host's own layers where the
-- window covers its list
local function Levels()
    local level = host:GetFrameLevel() + 100
    f:SetFrameLevel(level)
    banner:SetFrameLevel(level + 1)
    f.figure:SetFrameLevel(level + 2)
    front:SetFrameLevel(level + 4)
    f.close:SetFrameLevel(level + 6)
end

-- The model: the game loads it, and may first have to ask its server about the NPC, so it is asked again (with each
-- refresh, twice a second) until it has one, at most MODEL_ASKS times
local MODEL_ASKS = 20
function f.ModelDrawn()
    local id = f.figure.GetModelFileID and f.figure:GetModelFileID()
    return type(id) == "number" and not PR.Secret(id) and id > 0
end
local function AskModel()
    if f.ModelDrawn() or f.asked >= MODEL_ASKS then return end
    f.asked = f.asked + 1
    PR.GameAPI.SetModelCreature(f.figure, f.npc)
    f.figure:SetPortraitZoom(0)                       -- the whole body
end
local function SetModel(npc)
    if f.npc == npc then return end
    f.npc, f.asked, f.turned = npc, 0, 0
    f.figure:ClearModel()
    f.figure:SetFacing(0)
end
f.figure:SetScript("OnModelLoaded", function(self) self:SetPortraitZoom(0) end)
-- A drag on the banner turns it: once around over the banner's width
local dragX
local function Turn()
    local x = GetCursorPosition()
    if PR.Secret(x) then return end
    f.turned = (f.turned + (x - dragX) / (banner:GetEffectiveScale() * SHEET_W) * 2 * math.pi) % (2 * math.pi)
    dragX = x
    f.figure:SetFacing(f.turned)
end
local NO_TIP = function() return false end
banner:EnableMouse(true)
banner:RegisterForDrag("LeftButton")
PR.Mouse(banner, { does = "drag", tip = NO_TIP, name = function() return "the boss's model" end,
    dragStart = function() dragX = GetCursorPosition(); if not PR.Secret(dragX) then banner:SetScript("OnUpdate", Turn) end end,
    dragStop = function() banner:SetScript("OnUpdate", nil) end })

-- What scrolls under it, and its slim bar in the window's edge
f.scroll = CreateFrame("ScrollFrame", nil, f)
f.scroll:SetPoint("TOPLEFT", banner, "BOTTOMLEFT", 0, 0)
f.scroll:SetSize(SHEET_W, 100)
f.content = CreateFrame("Frame", nil, f.scroll)
f.content:SetSize(SHEET_W, 100)
f.scroll:SetScrollChild(f.content)
f.bar = CreateFrame("Slider", nil, f)
f.bar:SetOrientation("VERTICAL")
f.bar:SetPoint("TOPLEFT", f.scroll, "TOPRIGHT", -1, 0)       -- 8 wide, 1 over the parchment: 3 short of the border
f.bar:SetPoint("BOTTOMLEFT", f.scroll, "BOTTOMRIGHT", -1, 0)
f.bar:SetWidth(SCROLL_W)
f.bar:EnableMouse(true)
f.bar.track = f.bar:CreateTexture(nil, "BACKGROUND")
f.bar.track:SetAllPoints()
f.bar.track:SetColorTexture(0.04, 0.035, 0.035, 1)
f.bar.thumb = f.bar:CreateTexture(nil, "ARTWORK")
f.bar.thumb:SetSize(SCROLL_W, THUMB_MIN)
f.bar.thumb:SetColorTexture(0.49, 0.42, 0.27, 1)
f.bar:SetThumbTexture(f.bar.thumb)
f.bar:SetMinMaxValues(0, 0)
f.bar:SetValue(0)
f.bar:Hide()
f.bar:SetScript("OnValueChanged", function(_, v) f.scroll:SetVerticalScroll(v) end)
PR.MouseListed(f.bar, { does = "drag", tip = NO_TIP, name = function() return "Scroll bar" end })
f.scroll:EnableMouseWheel(true)
f.scroll:SetScript("OnMouseWheel", function(_, delta)
    local to = math.max(0, math.min(f.over or 0, f.scroll:GetVerticalScroll() - delta * WHEEL))
    f.bar:SetValue(to)              -- snap: the wheel scrolls at once
end)

-- The parchment: the adds, the level it needs, your party's on the strip, the texts
local sheet = S.Sheet(f.content)
f.sheet = sheet
sheet:SetPoint("TOPLEFT", f.content, "TOPLEFT", 0, 0)
local function SheetText(font, width, c, justify)
    local t = PR.WrapText(sheet, font, width, justify)
    t:SetTextColor(c[1], c[2], c[3])
    return t
end
sheet.adds = SheetText(S.SMALL_FONT, TEXT_W, S.INK_SOFT)
sheet.adds:SetPoint("TOPLEFT", sheet, "TOPLEFT", IN, -TOP)
sheet.needs = SheetText(S.BODY_FONT, TEXT_W, S.INK)
local strip = CreateFrame("Frame", nil, sheet)
sheet.strip = strip
strip:SetPoint("TOPLEFT", sheet.needs, "BOTTOMLEFT", 0, -2)
strip:SetSize(TEXT_W, S.LINE_H)
strip.who = PR.WrapText(strip, S.SMALL_FONT, S.NAME_W)
strip.who:SetPoint("TOPLEFT", strip, "TOPLEFT", 0, 0)
strip.who:SetTextColor(S.INK_SOFT[1], S.INK_SOFT[2], S.INK_SOFT[3])
strip.who:SetText("Your party")
strip.lvl = PR.WrapText(strip, S.SMALL_FONT, S.COUNT_W, "RIGHT")
strip.lvl:SetPoint("TOPRIGHT", strip, "TOPRIGHT", 0, 0)
strip.zones = {}
for k, grade in ipairs({ "good", "warn", "bad" }) do          -- green whole, orange over it up to green, red up to orange
    local z, c = strip:CreateTexture(nil, "ARTWORK", nil, k), PR.GRADE_BAR[grade]
    z:SetColorTexture(c[1], c[2], c[3], 1)
    z:SetPoint("TOPLEFT", strip, "TOPLEFT", S.NAME_W, -math.floor((S.LINE_H - BAR_H) / 2))
    z:SetSize(BAR_W, BAR_H)
    strip.zones[k] = z
end
strip.rim = strip:CreateTexture(nil, "OVERLAY", nil, 1)
strip.rim:SetSize(MARK_W + 2, MARK_H + 2)
strip.rim:SetColorTexture(0.91, 0.84, 0.69, 1)
strip.mark = strip:CreateTexture(nil, "OVERLAY", nil, 2)
strip.mark:SetSize(MARK_W, MARK_H)
strip.mark:SetColorTexture(0.10, 0.05, 0, 1)
strip.mark:SetPoint("CENTER", strip.rim, "CENTER", 0, 0)
sheet.texts = {}
for k = 1, 3 do
    sheet.texts[k] = { head = SheetText(S.TITLE_FONT, TEXT_W, S.INK_TITLE), body = SheetText(S.BODY_FONT, TEXT_W, S.INK) }
end

-- The drops
local plate = S.Plate(f.content, "Drops")
f.plate = plate
plate.count = plate:CreateFontString(nil, "OVERLAY", SMALL)
plate.count:SetPoint("RIGHT", plate.band, "RIGHT", -6, 0)
plate.count:SetTextColor(GREY[1], GREY[2], GREY[3])
plate.rows = {}
local function DropFill(self) GameTooltip:SetItemByID(self.item) end
local function DropEnter(self) if self.item and GameTooltip then PR.TooltipBeside(self, DropFill) end end
local function DropRow(i)
    local r = plate.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, plate)
    r:SetSize(ROW_W, ICON)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(ICON, ICON)
    r.icon:SetPoint("TOPLEFT")
    r.rim = CreateFrame("Frame", nil, r, BackdropTemplateMixin and "BackdropTemplate" or nil)
    r.rim:SetAllPoints(r.icon)
    if r.rim.SetBackdrop then r.rim:SetBackdrop({ edgeFile = FLAT, edgeSize = 1 }) end
    r.ground = r:CreateTexture(nil, "BORDER")
    r.ground:SetColorTexture(0, 0, 0, 0.45)
    r.ground:SetPoint("TOPLEFT", r, "TOPLEFT", ICON + 2, 0)
    r.ground:SetPoint("BOTTOMRIGHT")
    r.text = PR.WrapText(r, SMALL, DROP_W)
    r.text:SetPoint("TOPLEFT", r, "TOPLEFT", ICON + 7, -2)
    r.who = PR.WrapText(r, SMALL, DROP_W)
    r.chance = PR.WrapText(r, SMALL, CHANCE_W, "RIGHT")
    r.chance:SetPoint("TOPRIGHT", r, "TOPRIGHT", -6, -8)
    r.chance:SetTextColor(S.PLATE_TEXT[1], S.PLATE_TEXT[2], S.PLATE_TEXT[3])
    r:EnableMouse(true)
    PR.Mouse(r, { enter = DropEnter, leave = function() PR.HideTips() end, tip = function(self) return self.item ~= nil end,
                  name = function() return "Boss drop" end })
    plate.rows[i] = r
    return r
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local room = 752                          -- as high as the AllSet window, less where it covers that window's list
-- Motion's Apply functions: what it hands back, drawn. The content's height gives the window's
local function ApplyContentH(r, h)
    r.drawnH = h
    r:SetHeight(math.max(1, h))
    local most = room - 2 * SIDE - BANNER_H
    local view = math.min(h, most)
    f.scroll:SetHeight(math.max(1, view))
    f:SetHeight(2 * SIDE + BANNER_H + view)
    f.over = math.max(0, h - view)
    f.bar:SetShown(f.over > 0.5)
    f.bar.thumb:SetHeight(math.max(THUMB_MIN, view * view / math.max(1, h)))
    f.bar:SetMinMaxValues(0, f.over)
    f.bar:SetValue(math.min(f.scroll:GetVerticalScroll(), f.over))
end
local function ApplyH(r, h) r:SetHeight(math.max(1, h)) end
local function ApplyRowY(r, y) r:SetPoint("TOPLEFT", plate, "TOPLEFT", 6, -y) end
local function ApplyWhoY(r, y) r.who:SetPoint("TOPLEFT", r, "TOPLEFT", ICON + 7, -y) end
local function ApplyMark(r, x) r:SetPoint("CENTER", strip, "TOPLEFT", S.NAME_W + x, -math.floor(S.LINE_H / 2)) end
local function Say(fs, key, text, c) Motion.Text(f, key, fs, text, "text", c[1], c[2], c[3]) end

-- The level it needs and the strip, 4 levels below orange to 4 above green, from y down; gives where they end
local function DrawStrip(m, y)
    local fight = m.fight
    sheet.needs:SetShown(fight ~= nil)
    strip:SetShown(m.party ~= nil)
    if not fight then return y end
    y = y + (y > TOP and 8 or 0)
    sheet.needs:SetPoint("TOPLEFT", sheet, "TOPLEFT", IN, -y)        -- snap: another boss is drawn in place
    sheet.needs:SetText(m.needs)                                     -- snap: static data
    y = y + S.Height(S.BODY_FONT, TEXT_W, m.needs)
    if not m.party then return y end
    local lo, hi = fight.warn - AROUND, fight.green + AROUND
    local function X(v) return math.max(0.01, math.min(0.99, (v - lo) / (hi - lo))) * BAR_W end
    strip.zones[2]:SetWidth(X(fight.green))                          -- snap: static data
    strip.zones[3]:SetWidth(X(fight.warn))                           -- snap: static data
    Motion.To(f, "mark", "x", X(fight.party), "bar", ApplyMark, strip.rim)
    Say(strip.lvl, "party", m.party, INK_GRADE[fight.grade])
    return y + 2 + S.LINE_H
end
-- Story, The fight, Where to find him: a heading and its text each, from y down; gives where they end
local function DrawTexts(m, y)
    for k, line in ipairs(sheet.texts) do
        local part = m.texts[k]
        line.head:SetShown(part ~= nil)
        line.body:SetShown(part ~= nil)
        if part then
            y = y + (y > TOP and HEAD_GAP or 0)
            line.head:SetPoint("TOPLEFT", sheet, "TOPLEFT", IN, -y)  -- snap: another boss is drawn in place
            line.head:SetText(part[1])                               -- snap: static data
            y = y + S.Height(S.TITLE_FONT, TEXT_W, part[1]) + TEXT_GAP
            line.body:SetPoint("TOPLEFT", sheet, "TOPLEFT", IN, -y)  -- snap: another boss is drawn in place
            line.body:SetText(part[2])                               -- snap: static data
            y = y + S.Height(S.BODY_FONT, TEXT_W, part[2])
        end
    end
    return y
end
local function DrawDrops(m)
    plate:SetShown(m.drops[1] ~= nil)
    for i = #m.drops + 1, #plate.rows do plate.rows[i]:Hide() end
    if not m.drops[1] then return 0 end
    plate.count:SetText(m.drops[2] and tostring(#m.drops) or "")     -- snap: static data
    local y = HEAD_H
    for i, drop in ipairs(m.drops) do
        local r, key = DropRow(i), "drop:" .. i
        r.item = drop.id
        r.icon:SetTexture(drop.icon)
        if r.rim.SetBackdropBorderColor then r.rim:SetBackdropBorderColor(drop.color[1], drop.color[2], drop.color[3], 1) end
        r.chance:SetText(drop.chance)                                -- snap: static data
        Say(r.text, key .. ":name", drop.text, drop.color)
        Say(r.who, key .. ":who", drop.who, GREY)
        local h = S.Height(SMALL, DROP_W, drop.text)
        Motion.To(f, key, "who", 2 + h, "layout", ApplyWhoY, r)
        h = math.max(ICON, 4 + h + S.Height(SMALL, DROP_W, drop.who))
        Motion.To(f, key, "h", h, "layout", ApplyH, r)
        Motion.To(f, key, "y", y, "layout", ApplyRowY, r)
        r:Show()
        y = y + h + ROW_GAP
    end
    Motion.To(f, "plate", "h", y - ROW_GAP + 6, "layout", ApplyH, plate)
    return y - ROW_GAP + 6
end
local function Draw(m)
    front.name:SetText(m.name)                                       -- snap: another boss is drawn in place
    front.sub:SetText(m.sub)                                         -- snap: as above
    sheet.adds:SetShown(m.adds ~= nil)
    sheet.adds:SetText(m.adds or "")                                 -- snap: as above
    local sheetH = DrawTexts(m, DrawStrip(m, TOP + (m.adds and S.Height(S.SMALL_FONT, TEXT_W, m.adds) or 0))) + 12
    Motion.To(f, "sheet", "h", sheetH, "layout", ApplyH, sheet)
    plate:SetPoint("TOPLEFT", f.content, "TOPLEFT", 0, -(sheetH + 4))      -- snap: under the sheet, whose height is the boss's
    local drops = DrawDrops(m)
    Motion.To(f, "content", "h", sheetH + (drops > 0 and 4 + drops or 0), "layout", ApplyContentH, f.content)
end

-- Twice a second with the Dungeons tab, and at once on a click: the model asked for until it is there, the drops' names
-- read into the cache, then drawn only when something changed
local function Refresh(force)
    if not f:IsShown() then return end
    if not host:IsShown() or PR.DungeonPanelSelected() ~= f.d.name then f:Hide(); return end
    local b = PR.DungeonDetails(f.d.name).bosses[f.boss]
    local players = PR.DungeonPanelPlayers()
    SetModel(b.npc)
    AskModel()
    PR.RefreshDropNames(b.drops)
    local high = host:GetHeight() - S.Place(f)
    if high ~= room then
        room = high
        if f.content.drawnH then ApplyContentH(f.content, f.content.drawnH) end
    end
    local stamp = 0
    for _, g in ipairs(players) do stamp = stamp + PR.PlayerStamp(g) * 7 end
    if not force and stamp == f.stamp then return end
    f.stamp = stamp
    f.model = PR.BossPanelModel(f.d, f.boss, players)
    Draw(f.model)
    f.draws = (f.draws or 0) + 1
end
function PR.RefreshBossPanel() Refresh(false) end

-- A click on a boss's line: that boss, or closed when it already shows. d: the dungeon (an entry of PR.DUNGEON_RANGES); i: the
-- boss's place in its list (PR.DungeonDetails)
function PR.ToggleBossPanel(d, i)
    if f:IsShown() and f.d == d and f.boss == i then f:Hide(); return end
    PR.CloseQuestPanel()            -- either a boss or a quest, whichever window it was opened from
    PR.LoadBossTexts()
    f.d, f.boss = d, i
    f:Show()
    Levels()
    PR.ToFront(f)
    Motion.Hold(f, true)
    host.Paint(banner, d.name)
    f.scroll:SetVerticalScroll(0)
    f.bar:SetValue(0)               -- snap: from its top
    Refresh(true)
    Motion.Hold(f, false)
    host.Refresh()                  -- the boss's light
end
-- The boss it shows, its place in the dungeon's list (nil: closed)
function PR.BossPanelShows() return f:IsShown() and f.boss or nil end
function PR.CloseBossPanel() f:Hide() end
f:SetScript("OnHide", function()
    Motion.Settle(f)
    banner:SetScript("OnUpdate", nil)
    f.d, f.boss, f.model, f.stamp, f.npc = nil, nil, nil, nil, nil
    host.Refresh()
end)
