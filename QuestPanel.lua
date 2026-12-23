-- Layer: presentation
-- AllSet: the quest panel (Holger, 11 Dec 2026, refine/quest-panel/task.md in the project files; the look: the
-- mock-up's last round, https://claude.ai/artifact/Wbnu9LioeHCmHeWRYDgZpA). A click on any quest line of the party
-- panel opens it right of the party panel (left of it when the screen has no room on the right), top edges level, 4
-- apart; a click on a quest of the Dungeons tab's side panel (DungeonDetails.lua, Holger, 23 Dec 2026) right of that
-- window, or over its list of dungeons, beside the side panel, when the screen has no room there: that quest as the
-- world map's quest details show it, drawn by AllSet on the game's parchment. The title; the objectives summary; per
-- objective its line ("10× Red Silk Bandana") and one line per player with the quest in their log, in the party panel's
-- order: name, a bar, "6/10", dimmed once that player is done with it; one block below, a line per state with the names
-- in party order ("Turned in: Aldric, Brakka", "Not on quest: Seren", "Offline: Seren", "No AllSet: Dax"), a state with
-- nobody left out; for a dungeon's quest (DungeonData.lua) Quest giver: who, where, from which level; then Description
-- and its text, and on a quest not in your log "Text from Tobin's game".
-- Under the sheet the dark Rewards plate (the items to choose from, the ones always given, the experience and the
-- money, named by this client's game) and at the foot Abandon, Share and Track or Untrack: they work on a quest in your
-- own log and are greyed out, in the same place, on any other. A dungeon's quest nobody in the party has shows what
-- AllSet ships with of it: its title, quest giver, experience and the items to choose from.
-- Your own quest comes from your own game at once (Game.lua, PR.RefreshQuestPage); another player's page from the one
-- player the watch names (Watch.lua, PR.QuestPageSender: your game language first, then party order), "Checking..."
-- until it is here, kept for the session by quest ID (the last 20, PR.KeptQuestPage); every player's counts from their
-- questCounts row, asked while this panel is open; the states from PR.PartyQuests as the party panel's. Clicking the
-- same quest line again, Esc or the close button closes it; it closes with the window it was opened from (its host: the party
-- panel or the Dungeons tab) and moves with it.
-- It moves (Motion.lua): opening it and clicking another quest draw in place; a count glides its bar and counts its
-- number; a line that comes fades in, one that goes fades out and the lines below move up; the window glides to its new
-- height. Every text, place, size and alpha goes through Motion (the Apply functions draw what it hands back):
-- tests/areas/motion_guard.py fails on any other. Reads only the cache; draws again only when what it shows changed.
local _, ns = ...
local PR = ns.PR
local Motion = PR.Motion

local W = 330                       -- the window's width
local TOP = 26                      -- the close button's room above the sheet
local SIDE = 10                     -- the window's edge to the sheet and the plate
local SHEET_W = W - 2 * SIDE
local IN = 12                       -- the sheet's edge to its text
local TEXT_W = SHEET_W - 2 * IN
local NAME_W, COUNT_W, BAR_H = 140, 50, 6   -- a player's line: the name (a first and a last name), the bar, the count
                                            -- ("Checking..." fits)
local LINE_H = 13                   -- a player's line
local GAP = 4                       -- the party panel's edge to this window (2 until 23 Dec 2026, Holger: 2 px more)
local BUTTON_H, BUTTON_GAP = 22, 5
local BOX_H, BOX_GAP = 26, 4        -- a reward's box: its icon as tall
local DIM = 0.55                    -- a player done with an objective
local FROM_GREY = { 0.43, 0.35, 0.24 }
local INK = { 0.16, 0.10, 0.04 }    -- the parchment's text
local INK_TITLE = { 0.10, 0.05, 0 }
local INK_SOFT = { 0.29, 0.23, 0.16 }
local PLATE_TEXT = { 0.85, 0.82, 0.75 }
local CHECKING = PR.ROW_STATUS.pending
-- The kinds of motion of what it draws (PR.ROW_MOTION, DetailsPanel.lua): the page's texts snap (a new sender's text
-- changes in place), an objective's line and the states flip, a player's bar glides and their count counts, the reward
-- lines flip
PR.QUEST_PANEL_ROWS = { "Quest page", "Quest objective", "Quest progress", "Quest states", "Quest rewards" }
-- The game's own words where it has them (Description, Rewards, the reward lines), its English ones else
local function Word(global, english)
    local v = _G[global]
    return type(v) == "string" and v ~= "" and v or english
end
local WORDS = {
    description = Word("QUEST_DESCRIPTION", "Description"), rewards = Word("REWARDS", "Rewards"),
    choose = Word("REWARD_CHOICES", "You will be able to choose one of these rewards:"),
    receive = Word("REWARD_ITEMS_ONLY", "You will receive:"), also = Word("REWARD_ITEMS", "You will also receive:"),
    abandon = Word("ABANDON_QUEST_ABBREV", "Abandon"), share = Word("SHARE_QUEST_ABBREV", "Share"),
    giver = "Quest giver", track = Word("TRACK_QUEST_ABBREV", "Track"), untrack = Word("UNTRACK_QUEST_ABBREV", "Untrack"),
}
-- The states' words (design rules): one line each, the names after them
local STATES = { { "turnedIn", "Turned in: " }, { "noton", "Not on quest: " }, { "offline", "Offline: " },
                 { "noallset", "No AllSet: " } }
-- The world map's fonts when the game has them, else the game's plain ones
local function Font(name, fallback) return _G[name] and name or fallback end
local TITLE_FONT = Font("QuestTitleFont", "GameFontNormalLarge")
local BODY_FONT = Font("QuestFont", "GameFontHighlight")
local SMALL_FONT = Font("QuestFontNormalSmall", "GameFontHighlightSmall")
local PARCHMENT = "Interface\\QuestFrame\\QuestBG"
local MONEY_ICON = "Interface\\Icons\\INV_Misc_Coin_01"
local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local COINS = { { 10000, "Interface\\MoneyFrame\\UI-GoldIcon" }, { 100, "Interface\\MoneyFrame\\UI-SilverIcon" },
                { 1, "Interface\\MoneyFrame\\UI-CopperIcon" } }

---------------------------------------------------------------------------
-- What it shows, from the cache (PR.QuestPanelModel): one table, reused, read before the next call
---------------------------------------------------------------------------
local model = { objectives = {}, states = {}, choices = {}, rewards = {} }
local NONE = {}
local function NameOf(guid) return PR.Get(guid, "game.displayName") or PR.Get(guid, "game.name") or "Unknown" end
local function TitleOf(id, guids)
    for _, g in ipairs(guids) do
        local t = PR.Get(g, "game.questTitles")
        if t and t[id] then return t[id] end
    end
    local own = PR.myGUID and PR.Get(PR.myGUID, "game.dungeonQuests")
    return own and own[id] or PR.DungeonQuest(id) and PR.LOADING or "Quest " .. id
end
-- The page of a dungeon's quest nobody in the party has, from what AllSet ships with: its rewards and experience (several
-- items are a choice); the last one is kept
local shipped = {}
local function ShippedPage(id)
    local q = PR.DungeonQuest(id)
    if not q then return nil end
    if shipped.id ~= id then
        local items = {}
        for i, item in ipairs(q.rewards or NONE) do items[i] = { id = item, count = 1 } end
        shipped.id = id
        shipped.page = { summary = "", text = "", objectives = NONE, choices = items[2] and items or NONE,
                         rewards = items[2] and NONE or items, xp = q.xp or 0, money = 0 }
    end
    return shipped.page
end
-- A player's counts of the quest: { { have, need } } (nil: not here yet)
local function CountsOf(guid, id)
    if guid == PR.myGUID then
        local own = PR.Get(guid, "game.questCounts")
        return own and own.id == id and own.objs or nil
    end
    local row = PR.Row(guid, "questCounts")
    if not (type(row) == "table" and row.known) then return nil end
    return row.quests[id] or nil
end
-- "1|T...GoldIcon...|t 20|T...SilverIcon...|t": the money in coins, the largest first, none of 0
local function Coins(money)
    local out = {}
    for _, c in ipairs(COINS) do
        local n = math.floor(money / c[1])
        money = money - n * c[1]
        if n > 0 then out[#out + 1] = n .. "|T" .. c[2] .. ":12:12:2:0|t" end
    end
    return table.concat(out, " ")
end
local function Pool(t, n)
    local e = t[n]
    if not e then e = {}; t[n] = e end
    return e
end
local function Trim(t, n) for k = #t, n + 1, -1 do t[k] = nil end end
local lists = { turnedIn = {}, noton = {}, offline = {}, noallset = {} }
-- The reward items of a page as this client's game names them
local function Rewards(out, list, names)
    local n = 0
    for _, it in ipairs(list or NONE) do
        n = n + 1
        local e = Pool(out, n)
        local item = names and names[it.id]
        e.id, e.count = it.id, it.count
        e.name = item and item.name or PR.LOADING          -- the waiting rule, until the game names it
        e.icon = item and item.icon or UNKNOWN_ICON
        e.quality = item and item.quality or 1
    end
    Trim(out, n)
end
-- id: the quest; guids: the host's players in its order. Returns { id, title, giver (a dungeon quest's: its lines), own (in your
-- log), page (the page drawn, nil while there is none), status ("Checking..." while another player's page is on its way), from (whose game
-- the page came from, nil for your own), objectives = { { label, players = { { guid, name, have, need, done } } } }
-- (have nil: the counts not here yet), states = { { key, text } }, choices and rewards = { { id, count, name, icon,
-- quality } }, xp, money, buttons = { on, share, tracked } }
function PR.QuestPanelModel(id, guids)
    local m, me = model, PR.myGUID
    m.id, m.title = id, TitleOf(id, guids)
    local held = me and PR.Get(me, "game.questPage")
    local own = held and held.id == id and held.page or nil
    local party = PR.PartyQuests(guids)
    local c = party.quests[id]
    local anyLog = own ~= nil
    for _, l in pairs(lists) do Trim(l, 0) end
    local onQuest, nOn = {}, 0
    for _, g in ipairs(guids) do
        local sec = c and c.sections[g]
        if PR.Get(g, "game.status") == "offline" then table.insert(lists.offline, NameOf(g))
        elseif PR.Get(g, "allset.state") == "no" then table.insert(lists.noallset, NameOf(g))
        elseif party.known[g] then
            if sec == "ready" or sec == "open" then
                nOn = nOn + 1
                onQuest[nOn] = g
                anyLog = true
            elseif sec == "turnedIn" or (c and c.done[g]) then table.insert(lists.turnedIn, NameOf(g))
            else table.insert(lists.noton, NameOf(g)) end
        end
    end
    m.own = own ~= nil
    m.page, m.from, m.status = own, nil, nil
    if not own and anyLog then
        local kept = PR.KeptQuestPage(id)
        if kept then m.page, m.from = kept.page, kept.name else m.status = CHECKING end
    end
    if not anyLog then m.page = ShippedPage(id) end
    local q = PR.DungeonQuest(id)
    m.giver = q and q.giver and { q.giver, q.zone and (q.x and ("%s, %s %s"):format(q.zone, q.x, q.y) or q.zone) or nil } or nil
    if m.giver and q.from then m.giver[#m.giver + 1] = "From level " .. q.from end
    local page = m.page
    -- the objectives, each with the players on the quest
    local nObj = 0
    for i, o in ipairs(page and page.objectives or NONE) do
        nObj = nObj + 1
        local e = Pool(m.objectives, nObj)
        e.label = o.need .. "× " .. o.name
        e.players = e.players or {}
        local n = 0
        for _, g in ipairs(onQuest) do
            n = n + 1
            local p = Pool(e.players, n)
            local counts = CountsOf(g, id)
            local x = counts and counts[i]
            p.guid, p.name = g, NameOf(g)
            p.have, p.need = x and x.have or nil, x and x.need or o.need
            p.done = x ~= nil and x.have >= x.need
        end
        Trim(e.players, n)
    end
    Trim(m.objectives, nObj)
    local nState = 0
    for _, s in ipairs(STATES) do
        local names = lists[s[1]]
        if names[1] then
            nState = nState + 1
            local e = Pool(m.states, nState)
            e.key, e.text = s[1], s[2] .. table.concat(names, ", ")
        end
    end
    Trim(m.states, nState)
    local names = me and PR.Get(me, "game.rewardItems")
    Rewards(m.choices, page and page.choices, names)
    Rewards(m.rewards, page and page.rewards, names)
    m.xp, m.money = page and page.xp or 0, page and page.money or 0
    m.buttons = m.buttons or {}
    m.buttons.on = own ~= nil
    m.buttons.share = own ~= nil and held.shareable == true
    m.buttons.tracked = own ~= nil and held.tracked == true
    return m
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
-- What the quest panel and the boss window (BossPanel.lua) have in common, made here once: the window itself (opened from
-- a host, in front with it, Esc and its close button close it), the parchment sheet, the dark plate with its heading,
-- the place beside the host, the sizes, fonts and inks
local function NewWindow(name, host)
    local w = CreateFrame("Frame", name, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    w:SetSize(W, 200)
    w.host = host                       -- the window it was opened from
    PR.Stacked(w, function() return w.host end)            -- with its host (Mouse.lua)
    w:SetClampedToScreen(true)
    w:EnableMouse(true)
    w:Hide()
    PR.WindowBackdrop(w, 0.07, 0.05, 0.03, 0.97)
    tinsert(UISpecialFrames, name)                         -- Esc closes it
    w.close = CreateFrame("Button", nil, w, "UIPanelCloseButton")
    w.close:SetPoint("TOPRIGHT", 2, 2)
    PR.MouseListed(w.close, { does = "closes", name = function() return "the close button" end })
    return w
end
-- The game's parchment over its own colour (the colour shows where the game has no such file)
local function NewSheet(parent)
    local s = CreateFrame("Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    s:SetSize(SHEET_W, 120)
    s.ground = s:CreateTexture(nil, "BACKGROUND", nil, -2)
    s.ground:SetAllPoints()
    s.ground:SetColorTexture(0.91, 0.84, 0.69)
    s.parchment = s:CreateTexture(nil, "BACKGROUND", nil, -1)
    s.parchment:SetAllPoints()
    s.parchment:SetTexture(PARCHMENT)
    s.parchment:SetTexCoord(0, 0.586, 0, 0.66)
    if s.SetBackdrop then
        s:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        s:SetBackdropBorderColor(0.48, 0.35, 0.21)
    end
    return s
end
-- A dark plate, its heading on a band
local function NewPlate(parent, words)
    local p = CreateFrame("Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    p:SetSize(SHEET_W, 60)
    if p.SetBackdrop then
        p:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        p:SetBackdropColor(0.15, 0.10, 0.06, 1)
        p:SetBackdropBorderColor(0.36, 0.27, 0.19)
    end
    p.band = p:CreateTexture(nil, "ARTWORK")
    p.band:SetPoint("TOPLEFT", p, "TOPLEFT", 1, -1)
    p.band:SetPoint("TOPRIGHT", p, "TOPRIGHT", -1, -1)
    p.band:SetHeight(24)
    p.band:SetColorTexture(0.23, 0.16, 0.10, 1)
    p.head = p:CreateFontString(nil, "OVERLAY", TITLE_FONT)
    p.head:SetPoint("TOP", p, "TOP", 0, -6)
    p.head:SetTextColor(0.94, 0.89, 0.77)
    p.head:SetText(words)
    return p
end

local f = NewWindow("AllSetQuestPanel", PR.partyPanel)     -- its host: the party panel or the Dungeons tab
PR.questPanel = f
f.sheet = NewSheet(f)
f.sheet:SetPoint("TOPLEFT", f, "TOPLEFT", SIDE, -TOP)
f.plate = NewPlate(f, WORDS.rewards)
f.plate:SetPoint("TOPLEFT", f, "TOPLEFT", SIDE, -TOP - 120)

local Text = PR.WrapText
-- A text's height as it will be drawn, measured on a hidden font string of its own: the line's own may still show the
-- text before while it flips
local measure = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
measure:Hide()
measure:SetWordWrap(true)
if measure.SetNonSpaceWrap then measure:SetNonSpaceWrap(false) end
local function H(font, width, text)
    if text == "" then return 0 end
    measure:SetFontObject(_G[font] or font)
    measure:SetWidth(width)
    measure:SetText(text)
    return math.ceil(measure:GetStringHeight() or 12)
end

-- Motion's Apply functions: what it hands back, drawn
local function ApplyAlpha(r, a) r:SetAlpha(a); r:SetShown(a > 0) end
local function ApplyY(r, y)
    r.drawnY = y
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", r.anchor, "TOPLEFT", r.drawnX or r.x or 0, -y)
end
local function ApplyX(r, x) r.drawnX = x; ApplyY(r, r.drawnY or 0) end
local function ApplyHeight(r, h) r:SetHeight(math.max(1, h)) end
local function ApplyFill(r, share)
    r.fill:SetWidth(math.max(0.01, r.barW * share))
    r.fill:SetShown(share > 0 and r.track:IsShown())     -- a line reused for a text shows no bar
end
local function ApplyPlateY(r, y) r:ClearAllPoints(); r:SetPoint("TOPLEFT", f, "TOPLEFT", SIDE, -y) end
local function ApplyButtonsY(_, y)
    for i, b in ipairs(f.buttons) do
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", f, "TOPLEFT", SIDE + (i - 1) * (b:GetWidth() + BUTTON_GAP), -y)
    end
end

-- A line of the sheet: a text (the title, the summary, an objective, a state, the description ...), or a player's
-- line under an objective (name, bar, count)
local function SheetLine()
    local r = CreateFrame("Frame", nil, f.sheet)
    r.anchor, r.x = f.sheet, IN
    r:SetSize(TEXT_W, LINE_H)
    r.text = Text(r, BODY_FONT, TEXT_W)
    r.text:SetPoint("TOPLEFT", r, "TOPLEFT", 0, 0)
    r.count = Text(r, SMALL_FONT, COUNT_W, "RIGHT")
    r.count:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, 0)
    r.barW = TEXT_W - NAME_W - COUNT_W - 6
    r.track = r:CreateTexture(nil, "ARTWORK")
    r.track:SetColorTexture(0.24, 0.16, 0.06, 0.18)
    r.track:SetPoint("TOPLEFT", r, "TOPLEFT", NAME_W, -math.floor((LINE_H - BAR_H) / 2))
    r.track:SetSize(r.barW, BAR_H)
    r.fill = r:CreateTexture(nil, "ARTWORK", nil, 1)
    r.fill:SetColorTexture(0.48, 0.35, 0.16, 1)
    r.fill:SetPoint("TOPLEFT", r.track, "TOPLEFT", 0, 0)
    r.fill:SetSize(0.01, BAR_H)
    r.fill:Hide()
    return r
end
-- A line released: its name's and count's channels go too (they are keyed under the line's own, and Motion forgets only
-- that one), else the next text this line shows is drawn over by the player it was
local function ReleaseLine(r)
    if r.motionKey then
        Motion.Forget(f, r.motionKey .. ":name")
        Motion.Forget(f, r.motionKey .. ":count")
    end
    r.text:SetText("")           -- snap: a released line shows nothing, whatever still draws it
    r.count:SetText("")          -- snap: the same
    r.track:Hide()
    r.fill:Hide()
    r:Hide()
end
-- A box of the Rewards plate: an icon and a name (an item, the experience, the money), or a line of words
local function PlateBox()
    local r = CreateFrame("Frame", nil, f.plate)
    r.anchor = f.plate
    r:SetSize(SHEET_W - 12, BOX_H)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(BOX_H, BOX_H)
    r.icon:SetPoint("TOPLEFT", r, "TOPLEFT", 0, 0)
    r.rim = CreateFrame("Frame", nil, r, BackdropTemplateMixin and "BackdropTemplate" or nil)
    r.rim:SetAllPoints(r.icon)
    if r.rim.SetBackdrop then r.rim:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 }) end
    r.mark = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")     -- "XP" on its box; a stack's count
    r.mark:SetPoint("BOTTOMRIGHT", r.icon, "BOTTOMRIGHT", -2, 2)
    r.name = r:CreateTexture(nil, "BORDER")
    r.name:SetColorTexture(0, 0, 0, 0.45)
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 2, 0)
    r.name:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", 0, 0)
    r.text = Text(r, "GameFontHighlightSmall", nil)
    r.text:SetPoint("LEFT", r.icon, "RIGHT", 7, 0)
    return r
end
local function ReleaseBox(r) r:Hide() end
f.lines = Motion.List(f, "q:", SheetLine, ReleaseLine, "enter", "leave")
f.boxes = Motion.List(f, "r:", PlateBox, ReleaseBox, "enter", "leave")

-- The buttons at the foot: the game's own, three side by side
f.buttons = {}
local BUTTON_W = math.floor((SHEET_W - 2 * BUTTON_GAP) / 3)
local function Button(word, spec)
    local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    b:SetSize(BUTTON_W, BUTTON_H)
    b:SetText(word)
    spec.name = spec.name or function() return "the " .. word .. " button" end
    -- no tooltip: the word on the game's button says it (the game's template has an OnEnter of its own that shows
    -- nothing, which the sweep took for a hover that should draw one; Holger's run on 290-alpha)
    spec.tip = spec.tip or function() return false end
    spec.light = "own"                       -- the game's button lights itself
    PR.Mouse(b, spec)
    f.buttons[#f.buttons + 1] = b
    return b
end
local Refresh
f.abandon = Button(WORDS.abandon, { does = "press", click = function() if f.quest then PR.AbandonQuest(f.quest) end end })
f.share = Button(WORDS.share, { does = "press", click = function() if f.quest then PR.ShareQuest(f.quest) end end })
f.track = Button(WORDS.track, {
    does = "toggle", name = function() return "the Track button" end,
    state = function() local m = f.model; return m ~= nil and m.buttons.tracked or false end,
    clickable = function() local m = f.model; return m ~= nil and m.buttons.on end,
    click = function()
        local m = f.model
        if not (f.quest and m and m.buttons.on) then return end
        PR.TrackQuest(f.quest, not m.buttons.tracked)
        Refresh(true)
    end })

---------------------------------------------------------------------------
-- Drawing the model: every line of the sheet and every box of the plate at its place, through Motion
---------------------------------------------------------------------------
-- A line of the sheet at y: its text in its font and colour, faded in when it comes; returns its height
local function Put(key, y, font, text, c, kind)
    local r, s = f.lines:Use(key)
    PR.SetFontKeepColor(r.text, _G[font] or font)  -- snap: the line's font, before its text and height are drawn
    r.text:SetWidth(TEXT_W)                        -- snap: a text line spans the sheet
    r.track:Hide()
    r.fill:Hide()
    r.count:Hide()
    r.text.prose = key == "summary" or key == "desc"     -- the quest's own words: the rules for values don't apply
    Motion.Text(f, r.motionKey, r.text, text, PR.TextMotion(kind or "Quest page"), c[1], c[2], c[3])
    local h = math.max(H(font, TEXT_W, text), 1)
    Motion.To(f, r.motionKey, "h", h, "layout", ApplyHeight, r)
    Motion.To(f, r.motionKey, "y", y, "layout", ApplyY, r)
    if s == "entering" and Motion.Target(f, r.motionKey, "alpha") == nil then
        Motion.To(f, r.motionKey, "alpha", 0, "enter", ApplyAlpha, r)
    end
    Motion.To(f, r.motionKey, "alpha", 1, "enter", ApplyAlpha, r)
    return h
end
-- A player's line under an objective: name, bar and count; dimmed when done
local function PutPlayer(key, y, p)
    local r, s = f.lines:Use(key)
    PR.SetFontKeepColor(r.text, _G[SMALL_FONT] or SMALL_FONT)   -- snap: the line's font
    r.text:SetWidth(NAME_W - 4)                          -- snap: the name's column
    r.track:Show()
    r.fill:SetShown(r.fill:GetWidth() > 0.01)          -- snap: its bar back as it was drawn last, from a text line
    r.count:Show()
    Motion.Text(f, r.motionKey .. ":name", r.text, p.name, "text", INK_SOFT[1], INK_SOFT[2], INK_SOFT[3])
    local count = p.have and (p.have .. "/" .. p.need) or CHECKING
    Motion.Text(f, r.motionKey .. ":count", r.count, count, PR.TextMotion("Quest progress"), INK_SOFT[1], INK_SOFT[2],
                INK_SOFT[3])
    Motion.To(f, r.motionKey, "fill", p.have and p.have / math.max(1, p.need) or 0, PR.ROW_MOTION["Quest progress"],
              ApplyFill, r)
    local h = math.max(LINE_H, H(SMALL_FONT, NAME_W - 4, p.name) + 1)    -- a long name wraps: the lines below make room
    Motion.To(f, r.motionKey, "h", h, "layout", ApplyHeight, r)
    Motion.To(f, r.motionKey, "y", y, "layout", ApplyY, r)
    if s == "entering" and Motion.Target(f, r.motionKey, "alpha") == nil then
        Motion.To(f, r.motionKey, "alpha", 0, "enter", ApplyAlpha, r)
    end
    Motion.To(f, r.motionKey, "alpha", p.done and DIM or 1, "fade", ApplyAlpha, r)
    return h
end
-- A box of the plate (an item, the experience, the money) at x, y, or a line of words when icon is nil
local function PutBox(key, x, y, w, text, c, icon, mark, rim)
    local r, s = f.boxes:Use(key)
    r:SetWidth(w)                                   -- snap: a box's width follows the plate's columns
    local boxed = icon ~= nil
    r.icon:SetShown(boxed)
    r.rim:SetShown(boxed)
    r.name:SetShown(boxed)
    r.mark:SetShown(boxed and mark ~= nil)
    r.text:ClearAllPoints()
    if boxed then
        if type(icon) == "table" then r.icon:SetColorTexture(icon[1], icon[2], icon[3], 1) else r.icon:SetTexture(icon) end
        if r.rim.SetBackdropBorderColor then r.rim:SetBackdropBorderColor(rim[1], rim[2], rim[3], 1) end
        r.mark:SetText(mark or "")                  -- snap: a stack's count on its icon, read with the item
        r.text:SetPoint("LEFT", r.icon, "RIGHT", 7, 0)    -- snap: the name beside its icon, in its box
        r.text:SetWidth(w - BOX_H - 12)             -- snap: the name inside its box
    else
        r.text:SetPoint("TOPLEFT", r, "TOPLEFT", 0, 0)    -- snap: a line of words at its box's top
        r.text:SetWidth(w)                          -- snap: a line of words spans the plate
    end
    Motion.Text(f, r.motionKey, r.text, text, PR.TextMotion("Quest rewards"), c[1], c[2], c[3])
    local h = boxed and BOX_H or H("GameFontHighlightSmall", w, text)
    Motion.To(f, r.motionKey, "h", h, "layout", ApplyHeight, r)
    Motion.To(f, r.motionKey, "x", x, "layout", ApplyX, r)
    Motion.To(f, r.motionKey, "y", y, "layout", ApplyY, r)
    if s == "entering" and Motion.Target(f, r.motionKey, "alpha") == nil then
        Motion.To(f, r.motionKey, "alpha", 0, "enter", ApplyAlpha, r)
    end
    Motion.To(f, r.motionKey, "alpha", 1, "enter", ApplyAlpha, r)
    return h
end

local XP_ICON = { 0.45, 0.2, 0.7 }
local function Draw(m)
    f.lines:Begin()
    local y = 10
    y = y + Put("title", y, TITLE_FONT, m.title, INK_TITLE) + 3
    local page = m.page
    if page and page.summary ~= "" then y = y + Put("summary", y, BODY_FONT, page.summary, INK) end
    if m.status then y = y + 4 + Put("checking", y + 4, BODY_FONT, m.status, FROM_GREY) end
    for i, o in ipairs(m.objectives) do
        y = y + 8
        y = y + Put("obj:" .. i, y, BODY_FONT, o.label, INK, "Quest objective") + 2
        for _, p in ipairs(o.players) do y = y + PutPlayer("obj:" .. i .. ":" .. p.guid, y, p) end
    end
    if m.states[1] then y = y + 6 end
    for _, s in ipairs(m.states) do y = y + 2 + Put("state:" .. s.key, y + 2, SMALL_FONT, s.text, INK_SOFT, "Quest states") end
    if m.giver then
        y = y + 12
        y = y + Put("giverhead", y, TITLE_FONT, WORDS.giver, INK_TITLE) + 3
        for i, text in ipairs(m.giver) do y = y + Put("giver:" .. i, y, BODY_FONT, text, INK) end
    end
    if page and page.text ~= "" then
        y = y + 12
        y = y + Put("deschead", y, TITLE_FONT, WORDS.description, INK_TITLE) + 3
        y = y + Put("desc", y, BODY_FONT, page.text, INK)
    end
    if m.from then y = y + 8 + Put("from", y + 8, SMALL_FONT, "Text from " .. m.from .. "'s game", FROM_GREY) end
    f.lines:End()
    for key, st in pairs(f.lines.state) do        -- a line that goes fades out where it was
        if st == "leaving" then
            local r = f.lines.items[key]
            Motion.To(f, r.motionKey, "alpha", 0, "fade", ApplyAlpha, r)
        end
    end
    local sheetH = math.max(80, y + 14)
    Motion.To(f, "sheet", "h", sheetH, "layout", ApplyHeight, f.sheet)
    -- the Rewards plate
    f.boxes:Begin()
    local py, half = 30, math.floor((SHEET_W - 12 - BOX_GAP) / 2)
    local items = 0
    local function Boxes(list)
        for i, it in ipairs(list) do
            local col = (i - 1) % 2
            if col == 0 and i > 1 then py = py + BOX_H + BOX_GAP end
            local q = PR.QUALITY_RGB[it.quality] or PR.QUALITY_RGB[1]
            PutBox(list == m.choices and ("c" .. i) or ("r" .. i), 6 + col * (half + BOX_GAP), py, half, it.name, q,
                   it.icon, it.count > 1 and tostring(it.count) or nil, q)
        end
        if list[1] then py = py + BOX_H + 6 end
        items = items + #list
    end
    if m.choices[1] then
        py = py + PutBox("choose", 6, py, SHEET_W - 12, WORDS.choose, PLATE_TEXT) + 3
        Boxes(m.choices)
    end
    if m.rewards[1] then
        py = py + PutBox("receive", 6, py, SHEET_W - 12, items > 0 and WORDS.also or WORDS.receive, PLATE_TEXT) + 3
        Boxes(m.rewards)
    end
    if m.xp > 0 or m.money > 0 then
        py = py + PutBox("also", 6, py, SHEET_W - 12, items > 0 and WORDS.also or WORDS.receive, PLATE_TEXT) + 3
        local col = 0
        if m.xp > 0 then
            PutBox("xp", 6, py, half, BreakUpLargeNumbers and BreakUpLargeNumbers(m.xp) or tostring(m.xp), PLATE_TEXT,
                   XP_ICON, "XP", { 0.16, 0.1, 0.25 })
            col = 1
        end
        if m.money > 0 then
            PutBox("money", 6 + col * (half + BOX_GAP), py, half, Coins(m.money), PLATE_TEXT, MONEY_ICON, nil,
                   { 0.29, 0.2, 0.06 })
        end
        py = py + BOX_H + 6
    end
    f.boxes:End()
    local plate = items > 0 or m.xp > 0 or m.money > 0
    local plateH = plate and py or 0
    Motion.To(f, "plate", "alpha", plate and 1 or 0, "fade", ApplyAlpha, f.plate)
    Motion.To(f, "plate", "h", math.max(1, plateH), "layout", ApplyHeight, f.plate)
    local plateY = TOP + sheetH + 4
    Motion.To(f, "plate", "y", plateY, "layout", ApplyPlateY, f.plate)
    local buttonsY = plateY + (plate and plateH + 6 or 2)
    Motion.To(f, "buttons", "y", buttonsY, "layout", ApplyButtonsY, f)
    Motion.To(f, "window", "h", buttonsY + BUTTON_H + 10, "layout", ApplyHeight, f)
    -- the buttons: in the same place, greyed out on a quest not in your log
    local b = m.buttons
    f.abandon:SetEnabled(b.on)
    f.share:SetEnabled(b.share)
    f.track:SetEnabled(b.on)
    local fs = f.track:GetFontString()
    if fs then Motion.Text(f, "trackWord", fs, b.tracked and WORDS.untrack or WORDS.track, "snap") end
end

-- Right of its host, top edges level, GAP apart; when the screen has no room on the right, left of the party panel, or
-- over the Dungeons tab's list, its right edge at the side panel (host.sideX), below the title bar. Anchored to it, so
-- it moves with it when that is dragged. Gives how far below its host's top it sits.
local OVER_Y = 28
local function Place(w)
    local panel = w.host
    local left, _, width = panel:GetRect()
    local screen = UIParent:GetWidth()
    local reach = PR.WindowTabsReach(panel)    -- the side tabs stand right of the panel: dock beyond them
    local right = left and width and screen and screen - (left + width + GAP + reach) or W
    w:ClearAllPoints()
    if right < W and panel.sideX then
        w:SetPoint("TOPRIGHT", panel, "TOPLEFT", panel.sideX - GAP, -OVER_Y)
        return OVER_Y
    elseif right < W and left and left - GAP >= W then
        w:SetPoint("TOPRIGHT", panel, "TOPLEFT", -GAP, 0)
    else
        w:SetPoint("TOPLEFT", panel, "TOPRIGHT", GAP + reach, 0)
    end
    return 0
end
PR.SideWindow = { New = NewWindow, Sheet = NewSheet, Plate = NewPlate, Place = Place, Height = H, W = W, SIDE = SIDE,
                  SHEET_W = SHEET_W, IN = IN, TEXT_W = TEXT_W, NAME_W = NAME_W, COUNT_W = COUNT_W, BAR_H = BAR_H,
                  LINE_H = LINE_H, BOX_GAP = BOX_GAP, TITLE_FONT = TITLE_FONT, BODY_FONT = BODY_FONT,
                  SMALL_FONT = SMALL_FONT, INK = INK, INK_TITLE = INK_TITLE, INK_SOFT = INK_SOFT, PLATE_TEXT = PLATE_TEXT }

-- What it shows changed: the quest, any player's cache, the pages kept
local function Stamp(guids)
    local s = PR.QuestPagesStamp()
    for _, g in ipairs(guids) do s = s + PR.PlayerStamp(g) * 7 end
    return s
end

-- Twice a second with its host (PR.RefreshPartyPanel, PR.RefreshDungeonPanel), and at once on a click: your own page, counts and the
-- reward items' names read into the cache first, the counts asked of every player shown, then drawn only when
-- something changed
Refresh = function(force)
    if not f:IsShown() then return end
    local panel = f.host
    local guids = panel == PR.partyPanel and PR.PartyPanelPlayers() or PR.DungeonPanelPlayers()
    if not (panel and panel:IsShown() and f.quest) then f:Hide(); return end
    local kept = PR.KeptQuestPage(f.quest)
    PR.RefreshQuestPage(f.quest, kept and kept.page or ShippedPage(f.quest))
    -- every player's counts (a page comes after its sender's F message unasked, and is asked again if it doesn't)
    for _, g in ipairs(guids) do PR.AskOnDemand(g, "questCounts") end
    if panel ~= PR.partyPanel then              -- the party panel asks for these for its own quest lines
        for _, g in ipairs(guids) do
            PR.AskOnDemand(g, "questList")
            PR.AskOnDemand(g, "questsDone")
            PR.RefreshQuestTitles(g)
        end
    end
    local stamp = Stamp(guids)
    if force or stamp ~= f.stamp or f.drawnQuest ~= f.quest then
        f.stamp, f.drawnQuest = stamp, f.quest
        f.model = PR.QuestPanelModel(f.quest, guids)
        Draw(f.model)
        f.draws = (f.draws or 0) + 1
    end
    Place(f)
end
function PR.RefreshQuestPanel()
    if f:IsShown() then f.lines:Step(); f.boxes:Step() end
    Refresh(false)
end

-- Opened (or switched) on a quest: drawn in place, nothing moves while it opens
local function Open(id, host)
    PR.CloseBossPanel()             -- either the quest or a boss, whichever window it was opened from (BossPanel.lua)
    local switching = f:IsShown()
    f.quest, f.host = id, host
    f:Show()
    f:SetFrameLevel(host:GetFrameLevel() + 100)      -- over all of the host's own layers where it covers its list
    PR.ToFront(f)
    Motion.Hold(f, true)
    if not switching then
        f.lines:Clear()
        f.boxes:Clear()
    end
    Refresh(true)
    f.lines:Settle()
    f.boxes:Settle()
    Motion.Hold(f, false)
    host.Refresh()                  -- the quest's light
    host.ReportShowing(true)        -- the watch hears it at once
end
-- A click on a quest line of host (the party panel by default, or the Dungeons tab): that quest, or closed when it already
-- shows
function PR.ToggleQuestPanel(id, host)
    host = host or PR.partyPanel
    if PR.QuestPanelShows(host) == id then f:Hide(); return end
    if f.host ~= host then f:Hide() end
    Open(id, host)
end
-- The quest it shows (nil: closed); with host only when it was opened from there
function PR.QuestPanelShows(host) return f:IsShown() and (not host or f.host == host) and f.quest or nil end
-- Closed while it was opened from host (nil: from any)
function PR.CloseQuestPanel(host) if PR.QuestPanelShows(host) then f:Hide() end end
f:SetScript("OnHide", function()
    Motion.Settle(f)
    f.quest, f.model, f.stamp = nil, nil, nil
    local host = f.host
    if host:IsShown() then host.Refresh() end
    host.ReportShowing()
end)
PR.partyPanel:HookScript("OnHide", function() PR.CloseQuestPanel(PR.partyPanel) end)     -- the Dungeons tab's: DungeonPanel.lua
