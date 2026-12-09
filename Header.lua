-- Layer: presentation
-- AllSet: header A (Holger, 9 Dec 2026, refine/more-player-state/task.md), the player's header in the details panel and
-- in each column of the party panel: the round portrait with the level on its rim and an envelope on its edge for
-- unread mail or a full inbox; the name (in the details panel's title bar, centred); the class and the readiness
-- phrase; the zone, then the Hearthstone's icon (greyed while it cools down or isn't in the bags) and the town it is set
-- to (always, also when that is the zone: Holger, 9 Dec 2026), moving whole to its own line when it doesn't fit beside the zone; the
-- experience bar along the header's bottom edge in the game's own bar art (purple, blue while rested with the rested
-- stretch lighter after the fill, full and golden at the maximum level), a mark every 10%, no text on it. Experience,
-- the Hearthstone and mail are information only: no check, no rule, they never move readiness. Only a
-- player's own AllSet shares them; without AllSet, offline or not known yet, none of the three is drawn.
--   PR.HeaderModel(guid, h)  what a header shows, from the cache (the details panel's model carries it as m.head)
--   PR.NewHeader(parent, size, hover)  the widgets: size "large" (the details panel) or "small" (a party column); hover
--                            makes the frame that takes the mouse for one of the hovers (the host's tooltips)
--   h.Draw(head, owner, key, width)  draws a model's head, through Motion when an owner is given; returns the height
--   PR.HeaderTooltip(kind, guid)  the three overlays: "experience", "hearthstone", "mail"
local _, ns = ...
local PR = ns.PR

local Motion = PR.Motion

-- The tooltips' kinds (PR.DetailsTooltip and PR.DetailsTipKind dispatch on them; the hovers carry them as their tip)
PR.HEAD_TIPS = { experience = { head = "experience" }, hearthstone = { head = "hearthstone" }, mail = { head = "mail" } }
local TIPS = PR.HEAD_TIPS

-- The experience bar's colours: the game's own (its experience bar: purple, blue while rested; the rested stretch the
-- same colour, lighter), golden at the maximum level
local XP_COLOR = { normal = { 0.58, 0.0, 0.55 }, rested = { 0.0, 0.39, 0.88 }, max = { 0.9, 0.7, 0.15 } }
local STRETCH = 0.5             -- the rested stretch: the fill's colour, darker
local GOLD = { 1, 0.82, 0 }
local WHITE = { 1, 1, 1 }
local GREY = { 0.62, 0.62, 0.62 }
local SEP = { 0.45, 0.4, 0.3 }
local MARKS = 10                -- the experience bar's parts: a mark every 10% of the level

-- The game's own art, read at runtime: its experience bar's texture (Classic's MainMenuExpBar, else the status bar
-- texture it uses), the Hearthstone's icon, the minimap's envelope and a map pin; each with what is drawn without it.
-- PR.HeaderArt says which was found (on the interface: Windows.HeaderArt).
local art = {}
PR.HeaderArt = art
local function Atlas(name) return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil end
local function BarArt()
    if art.bar then return art.bar end
    local bar = rawget(_G, "MainMenuExpBar")
    local t = bar and bar.GetStatusBarTexture and bar:GetStatusBarTexture()
    local file = t and t.GetTexture and t:GetTexture()
    if type(file) == "string" or type(file) == "number" then
        art.bar, art.barFound = file, true
    else
        art.bar, art.barFound = "Interface\\TargetingFrame\\UI-StatusBar", false
    end
    return art.bar
end
local HEARTH_ICON = "Interface\\Icons\\INV_Misc_Rune_01"
local function HearthIcon()
    if art.hearth then return art.hearth end
    local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(PR.HEARTHSTONE_ID)
    art.hearth, art.hearthFound = icon or HEARTH_ICON, icon ~= nil
    return art.hearth
end
-- The envelope: the minimap's mail icon (the game's atlas where it has one, else the classic minimap's file)
local MAIL_ATLAS, MAIL_FILE = "ui-hud-minimap-mail-up", "Interface\\Minimap\\Tracking\\Mailbox"
local PIN_ATLAS = "Waypoint-MapPin-ChatIcon"

local function Thousands(n)
    local s = tostring(math.floor(n + 0.5))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end

---------------------------------------------------------------------------
-- The model: what a header shows, read from the cache, formatted, judged nowhere (the grades say the overlays' colours)
---------------------------------------------------------------------------
-- The class in its class colour
local function ClassText(class, classFile)
    local c = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
    local name = class or "Unknown class"
    if c and c.colorStr then name = "|c" .. c.colorStr .. name .. "|r" end
    return name
end

-- h: the table to fill (pooled by the caller). shows: the player's own rows may be drawn (has AllSet, online)
function PR.HeaderModel(guid, h, shows)
    local state = PR.GameState(guid)
    h.level = state.level
    h.classText = ClassText(state.class, PR.Get(guid, "game.classFile"))
    h.xp, h.hearth, h.mail = nil, nil, nil
    if not shows then return h end
    local xp = PR.Row(guid, "experience")
    if xp and xp.known then
        h.xpMax = xp.max == true
        h.xpShare = xp.max and 1 or xp.share
        h.xpRested = not xp.max and (xp.rested or 0) > 0
        h.xpRestedEnd = xp.max and 1 or math.min(1, xp.share + (xp.rested or 0) / xp.total)
        h.xp = true
    end
    local hs = PR.Row(guid, "hearthstone")
    if hs and hs.known and hs.town then
        local minutes = PR.HearthstoneMinutesLeft(hs)
        h.hearth = true
        h.town = hs.town
        -- greyed while it cools down or isn't in the bags; plain when ready or its cooldown unknown
        h.hearthGrey = hs.notInBags or (minutes ~= nil and minutes > 0)
    end
    local mail = PR.Row(guid, "mail")
    h.mail = mail and mail.known and (mail.unread or mail.full) and true or nil
    return h
end

-- The whole minutes left on a player's Hearthstone (0 ready, nil unknown): the panels' stamps count it down
function PR.HearthMinutes(guid)
    local hs = PR.Row(guid, "hearthstone")
    return hs and PR.HearthstoneMinutesLeft(hs) or nil
end

---------------------------------------------------------------------------
-- The overlays (AllSet's tooltip style: keys left, values right)
---------------------------------------------------------------------------
local function Line(T, key, value, c)
    c = c or WHITE
    T:AddDoubleLine(key, value, 1, 1, 1, c[1], c[2], c[3])
end
local function Count(n, one, many) return n == 1 and (n .. " " .. one) or (Thousands(n) .. " " .. many) end
function PR.HeaderTooltip(tip, guid)
    local T = GameTooltip
    local kind = tip and tip.head
    if kind == "experience" then
        T:SetText("Experience", 1, 1, 1)
        local xp = PR.Row(guid, "experience")
        if not (xp and xp.known) then Line(T, "Experience", "Unknown", GREY); return end
        if xp.max then T:AddLine("Maximum level", 1, 1, 1); return end
        local level = PR.GameState(guid).level
        Line(T, level and ("To level " .. (level + 1)) or "To the next level", Thousands(xp.toGo) .. " XP")
        Line(T, "Rested", xp.rested > 0 and (Thousands(xp.rested) .. " XP") or "None")
    elseif kind == "hearthstone" then
        T:SetText("Hearthstone", 1, 1, 1)
        local hs = PR.Row(guid, "hearthstone")
        if not (hs and hs.known) then Line(T, "Set to", "Unknown", GREY); Line(T, "Cooldown", "Unknown", GREY); return end
        Line(T, "Set to", hs.town or "Unknown", hs.town and WHITE or GREY)
        local minutes = PR.HearthstoneMinutesLeft(hs)
        local c = PR.GRADE_TEXT[PR.Grade("hearthstone", hs, minutes) or ""] or GREY
        if hs.notInBags then Line(T, "Cooldown", "Not in the bags", c)
        elseif minutes == 0 then Line(T, "Cooldown", "Ready", c)
        elseif minutes then Line(T, "Cooldown", minutes .. " min left", c)
        else Line(T, "Cooldown", "Unknown", GREY) end
    elseif kind == "mail" then
        T:SetText("Mail", 1, 1, 1)
        local m = PR.Row(guid, "mail")
        if not (m and m.known) then Line(T, "At the last mailbox visit", "Unknown", GREY); return end
        if m.unread then T:AddLine("Unread mail", 1, 1, 1) end
        if not m.visited then Line(T, "At the last mailbox visit", "Not opened yet", GREY); return end
        Line(T, "At the last mailbox visit", Count(m.shown, "mail", "mails"))
        if m.full then
            local c = PR.GRADE_TEXT[PR.Grade("inbox", true) or ""] or GREY
            T:AddLine("Inbox full, " .. Thousands(m.waiting) .. " more waiting", c[1], c[2], c[3])
        end
    end
end
-- What the overlay's lines depend on: its row, and the minutes left for the Hearthstone (counting down while open)
function PR.HeaderTipStamp(tip, guid)
    local kind = tip and tip.head
    if kind == "hearthstone" then return PR.RowFp(guid, "hearthstone"), PR.HearthMinutes(guid) end
    if kind == "experience" then return PR.RowFp(guid, "experience"), PR.Get(guid, "game.level") end
    return PR.RowFp(guid, kind), nil
end

---------------------------------------------------------------------------
-- The widgets
---------------------------------------------------------------------------
local SIZES = {
    -- portrait: its size; ring: the level's disc; textX: the lines' left edge from the portrait's left; bar: the
    -- experience bar's height, hover its hover area's
    -- titleFont: the name in the window's title bar (the details panel), the game's title font
    large = { portrait = 64, ring = 22, mail = 18, name = "GameFontNormalLarge", line = "GameFontHighlight",
              titleFont = "GameFontNormal",
              lineGap = 5, icon = 14, bar = 9, hover = 18, barGap = 8, levelFont = "GameFontNormalSmall" },
    small = { portrait = 36, ring = 15, mail = 12, name = "GameFontNormal", line = "GameFontHighlightSmall",
              lineGap = 1, icon = 11, bar = 6, hover = 14, barGap = 5, levelFont = "GameFontNormalSmall" },
}

local function Text(parent, font, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", font)
    fs:SetJustifyH(justify or "LEFT")
    fs:SetJustifyV("TOP")
    fs:SetWordWrap(true)
    if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(false) end   -- wrap between words only, never inside one
    return fs
end
local function H(fs) return math.ceil(fs:GetStringHeight() or 12) end
local function W(fs) return math.ceil(fs:GetStringWidth() or 0) end

-- A name that doesn't fit its width on one line wraps between words, as everything does, and a word that alone is wider
-- than the line (a hyphenated last name: "Silverbrook-Featherstone") breaks after its hyphen, so it never runs into the
-- next column (Holger, 9 Dec 2026). h.measure, a hidden text in the name's font, measures it. A word with no hyphen that
-- is still too wide may break inside, the one place AllSet allows it, because the game would draw it past its column.
-- Returns the name to draw and whether the text may break inside a word.
local function FitName(h, name, width)
    local m = h.measure
    local function Wide(text) m:SetText(text); return W(m) > width end      -- snap: the measuring text, never shown
    if not Wide(name) then return name, false end
    local out = {}
    for word in name:gmatch("%S+") do
        if Wide(word) and word:find("-", 1, true) then word = word:gsub("%-", "-\n"):gsub("\n$", "") end
        out[#out + 1] = word
    end
    name = table.concat(out, " ")
    local inside = false
    for line in (name .. "\n"):gmatch("([^\n]*)\n") do
        if Wide(line) then inside = true end
    end
    return name, inside
end

-- What Motion hands back, drawn (and what draws at once without an owner)
local function ApplyFill(h, v)
    local w = math.max(0, math.min(1, v)) * h.barW
    h.fill:SetWidth(math.max(0.01, w))
    h.fill:SetShown(w >= 0.5)
    h.fillShare = v
end
local function ApplyStretch(h, v)
    local w = math.max(0, math.min(1, v)) * h.barW
    h.stretch:SetWidth(math.max(0.01, w))
    h.stretch:SetShown(w >= 0.5)
    h.stretchShare = v
end
local function ApplyColor(h)
    h.fill:SetVertexColor(h.color[1], h.color[2], h.color[3])
    h.stretch:SetVertexColor(h.color[1] * STRETCH, h.color[2] * STRETCH, h.color[3] * STRETCH)
end
local function ApplyRed(h, v) h.color[1] = v; ApplyColor(h) end
local function ApplyGreen(h, v) h.color[2] = v; ApplyColor(h) end
local function ApplyBlue(h, v) h.color[3] = v; ApplyColor(h) end
-- the Hearthstone's icon and town at their place as drawn (its town's width set by Draw)
local function ApplyHearth(h)
    local x, y = h.hearthX or 0, h.hearthY or 0
    h.hearthIcon:ClearAllPoints()
    h.hearthIcon:SetPoint("TOPLEFT", h.frame, "TOPLEFT", x, -y)
end
local function ApplyHearthX(h, x) h.hearthX = x; ApplyHearth(h) end
local function ApplyHearthY(h, y) h.hearthY = y; ApplyHearth(h) end

-- A number through Motion (owner given) or at once; a text the same way
local function Num(h, owner, key, prop, target, kind, apply)
    if owner then Motion.To(owner, key, prop, target, kind, apply, h) else apply(h, target) end
end
local function ApplyText(fs, text, c)
    fs:SetText(text)
    if c then fs:SetTextColor(c[1], c[2], c[3]) end
end
local function Say(owner, key, fs, text, kind, c)
    if not owner then ApplyText(fs, text, c)
    elseif c then Motion.Text(owner, key, fs, text, kind, c[1], c[2], c[3])
    else Motion.Text(owner, key, fs, text, kind) end
end

-- size: "large" or "small"; parent: the frame the header draws on (its top left is the header's); portrait: the
-- portrait texture when the host has one already (the details panel's template), else the header makes its own;
-- hover(name): a frame that takes the mouse, made by the host, its tooltip set from its tip
function PR.NewHeader(parent, size, hover, portrait)
    local S = SIZES[size]
    local h = { size = size, S = S, color = { 0, 0, 0 } }
    h.frame = CreateFrame("Frame", nil, parent)
    h.frame:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    h.frame:SetSize(1, 1)
    local fr = h.frame
    -- the portrait: round, in a gold ring
    if portrait then
        h.portrait = portrait
    else
        local MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
        local function Round(layer, sz, sub)
            local t = fr:CreateTexture(nil, layer, nil, sub)
            t:SetSize(sz, sz)
            t:SetPoint("CENTER", fr, "TOPLEFT", S.portrait / 2, -S.portrait / 2)
            local m = fr:CreateMaskTexture()
            m:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            m:SetAllPoints(t)
            t:AddMaskTexture(m)
            return t
        end
        h.ring = Round("ARTWORK", S.portrait, 1)
        h.ring:SetColorTexture(0.62, 0.52, 0.30)
        h.portrait = Round("ARTWORK", S.portrait - 4, 2)
    end
    -- the level on the portrait's rim: a dark disc in a gold ring, bottom left
    h.levelLayer = CreateFrame("Frame", nil, fr)
    h.levelLayer:SetAllPoints(fr)
    h.levelLayer:SetFrameLevel(fr:GetFrameLevel() + 3)
    local function Disc(sz, sub, r, g, b)
        local t = h.levelLayer:CreateTexture(nil, "ARTWORK", nil, sub)
        t:SetSize(sz, sz)
        t:SetColorTexture(r, g, b)
        local m = h.levelLayer:CreateMaskTexture()
        m:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        m:SetAllPoints(t)
        t:AddMaskTexture(m)
        return t
    end
    h.levelRing = Disc(S.ring, 1, 0.62, 0.52, 0.30)        -- a gold ring: a gold disc behind a dark one
    h.levelDisc = Disc(S.ring - 3, 2, 0.12, 0.09, 0.06)
    h.level = Text(h.levelLayer, S.levelFont, "CENTER")
    -- the envelope on the portrait's edge, top right
    h.mail = h.levelLayer:CreateTexture(nil, "ARTWORK", nil, 3)
    h.mail:SetSize(S.mail, S.mail * 0.75)
    if Atlas(MAIL_ATLAS) then h.mail:SetAtlas(MAIL_ATLAS); art.mailFound = true
    else h.mail:SetTexture(MAIL_FILE); art.mailFound = C_Texture == nil and nil or false end
    h.mailHover = hover("Mail")
    h.mailHover.tip = TIPS.mail
    -- the lines
    h.name = Text(fr, S.name)
    h.measure = Text(fr, S.name)
    h.measure:SetWidth(10000)                               -- snap: one line
    h.measure:Hide()
    h.class = Text(fr, S.line)
    h.phrase = Text(fr, S.line)
    h.dot = Text(fr, S.line)
    h.phraseHover = hover("Readiness")
    h.zone = Text(fr, S.line)
    h.pin = fr:CreateTexture(nil, "ARTWORK")
    h.pin:SetSize(S.icon - 2, S.icon)
    h.pin:SetAtlas(PIN_ATLAS)
    art.pinFound = C_Texture == nil and nil or Atlas(PIN_ATLAS)
    h.sep = fr:CreateTexture(nil, "ARTWORK")
    h.sep:SetColorTexture(SEP[1], SEP[2], SEP[3], 0.8)
    h.sep:SetSize(1, S.icon)
    h.hearthIcon = fr:CreateTexture(nil, "ARTWORK")
    h.hearthIcon:SetSize(S.icon, S.icon)
    h.hearthIcon:SetTexture(HearthIcon())
    h.town = Text(fr, S.line)
    h.hearthHover = hover("Hearthstone")
    h.hearthHover.tip = TIPS.hearthstone
    -- the experience bar: a dark track in a thin frame, the rested stretch, the fill
    h.barEdge = fr:CreateTexture(nil, "BORDER")
    h.barEdge:SetColorTexture(0.35, 0.3, 0.2, 1)
    h.track = fr:CreateTexture(nil, "ARTWORK", nil, 0)
    h.track:SetColorTexture(0.03, 0.03, 0.03, 0.95)
    h.stretch = fr:CreateTexture(nil, "ARTWORK", nil, 1)
    h.stretch:SetTexture(BarArt())
    h.fill = fr:CreateTexture(nil, "ARTWORK", nil, 2)
    h.fill:SetTexture(BarArt())
    for _, t in ipairs({ h.stretch, h.fill }) do t:SetHeight(S.bar) end
    -- a mark every tenth of the level across the bar, as the game's own experience bar has its marks (Holger's
    -- screenshot, 9 Dec 2026: without them it was a bare band)
    h.marks = {}
    for k = 1, MARKS - 1 do
        local t = fr:CreateTexture(nil, "ARTWORK", nil, 3)
        t:SetColorTexture(0, 0, 0, 0.7)
        t:SetSize(1, S.bar)
        h.marks[k] = t
    end
    h.xpHover = hover("Experience bar")
    h.xpHover.tip = TIPS.experience
    h.fillShare, h.stretchShare, h.barW = 0, 0, 100
    -- what sits at one place for good: the level on the portrait's rim, the envelope on its edge, the dot, what
    -- follows the Hearthstone's icon, the bar's fill and stretch on its track, the hovers over what they describe
    -- centred on the portrait's gold rim at the lower left (Holger, 9 Dec 2026: at the corner + 0.55 ring it sat inside
    -- the small portrait)
    local rim = (S.portrait / 2 - 1) * 0.7071
    h.levelRing:SetPoint("CENTER", h.portrait, "CENTER", -rim, -rim)
    h.levelDisc:SetPoint("CENTER", h.levelRing, "CENTER", 0, 0)
    h.level:SetPoint("CENTER", h.levelRing, "CENTER", 0, 0)
    h.mail:SetPoint("CENTER", h.portrait, "TOPRIGHT", -S.mail * 0.35, -S.mail * 0.3)
    h.mailHover:SetPoint("CENTER", h.mail, "CENTER", 0, 0)
    h.mailHover:SetSize(S.mail + 6, S.mail + 4)
    h.dot:SetText(" \194\183 ")
    h.dot:SetTextColor(GREY[1], GREY[2], GREY[3])
    h.dot:SetWidth(W(h.dot) + 1)
    h.dot:SetPoint("TOPLEFT", h.class, "TOPRIGHT", 0, 0)
    h.phraseHover:SetPoint("TOPLEFT", h.phrase, "TOPLEFT", 0, 0)
    h.town:SetPoint("TOPLEFT", h.hearthIcon, "TOPRIGHT", 4, 1)
    h.hearthHover:SetPoint("TOPLEFT", h.hearthIcon, "TOPLEFT", -2, 2)
    h.fill:SetPoint("TOPLEFT", h.track, "TOPLEFT", 0, 0)
    h.stretch:SetPoint("TOPLEFT", h.track, "TOPLEFT", 0, 0)
    h.xpHover:SetPoint("TOPLEFT", h.track, "TOPLEFT", 0, (S.hover - S.bar) / 2)
    ApplyHearth(h)

    h.Draw = function(m, owner, key, width) return PR.DrawHeader(h, m, owner, key, width) end

    -- What the hovers' tooltip checks compare the overlays with: the header as drawn
    function h.Drawn()
        return { mail = h.mail:IsShown(), xp = h.barShown and (h.fillShare or 0) or nil,
                 stretch = h.barShown and (h.stretchShare or 0) or nil,
                 xpColor = h.barShown and { h.color[1], h.color[2], h.color[3] } or nil,
                 town = h.town:IsShown() and PR.PlainText(h.town:GetText() or "") or nil,
                 titled = h.titled or nil,
                 hearthGrey = h.hearthIcon:IsShown() and h.greyDrawn or nil,
                 level = PR.PlainText(h.level:GetText() or "") }
    end
    return h
end

-- Draw a head (PR.HeaderModel, with name, phrase, phraseTip, zone, offline, stateText; top, barX, barW: the details
-- panel's places) at width; returns its height. key: the motion keys' start (one per player). The texts go through
-- Motion (the level counts, the town flips), the bar's fill, stretch and colour glide, the Hearthstone moving to its own
-- line glides; what is placed after a text (the next line, the dot, the separator, a hover over its words) follows the
-- text as it is drawn: it snaps.
function PR.DrawHeader(h, m, owner, key, width)
    key = key or ""
    local S, size, fr = h.S, h.size, h.frame
    local P = S.portrait
    local textX = P + (size == "large" and 10 or 6)
    local textW = math.max(40, width - textX)
    local inline = size == "large"            -- the details panel: the phrase on the class's line
    Say(owner, key .. "level", h.level, m.level and tostring(m.level) or "?", "text", GOLD)
    h.mail:SetShown(m.mail == true)
    h.mailHover:SetShown(m.mail == true)
    -- the lines, from m.top down (the details panel's portrait reaches above its window)
    local y = m.top or 0
    -- the name: in the window's title bar, centred in the game's title font, as the game's own windows have it (Holger's
    -- pick A, 9 Dec 2026; titleX, titleY, titleW, titleH: the details panel's title bar); a name that doesn't fit on
    -- its one line, and a header without a title bar, the first line instead
    local titled = inline and m.titleW ~= nil and m.name ~= nil   -- a party column copies the details panel's head
    if titled then
        h.name:SetFontObject(S.titleFont)
        h.name:SetJustifyH("CENTER")
        h.name:SetWidth(m.titleW)                                -- snap: the title bar's width, the window's
        Say(owner, key .. "name", h.name, m.name, "text", GOLD)
        titled = H(h.name) <= m.titleH
    end
    h.titled = titled
    h.name:ClearAllPoints()
    if titled then
        local ty = m.titleY + math.floor((m.titleH - H(h.name)) / 2)
        h.name:SetPoint("TOPLEFT", fr, "TOPLEFT", m.titleX, -ty)    -- snap: the title bar, the window's
        y = m.titleY + m.titleH + S.lineGap + 1
    else
        h.name:SetFontObject(S.name)
        h.name:SetJustifyH("LEFT")
        h.name:SetWidth(textW)                                   -- snap: the header's width, the window's
        h.name:SetPoint("TOPLEFT", fr, "TOPLEFT", textX, -y)     -- snap: the header's top, the window's
        local text, inside = FitName(h, m.name or "", textW)
        h.name:SetNonSpaceWrap(inside)                           -- snap: whether a word may break, with the text
        Say(owner, key .. "name", h.name, text, "text", GOLD)
        y = y + H(h.name) + S.lineGap
    end
    h.class:ClearAllPoints()
    h.class:SetPoint("TOPLEFT", fr, "TOPLEFT", textX, -y)        -- snap: below the name as it wraps
    Say(owner, key .. "class", h.class, m.classText or "", "text")
    local phrase = m.stateText or m.phrase
    local pc = m.stateText and GREY or nil
    h.phrase:ClearAllPoints()
    if inline and phrase then
        h.class:SetWidth(math.min(textW, W(h.class) + 1))       -- snap: as wide as its words
        h.dot:Show()
        h.phrase:SetWidth(math.max(20, textW - W(h.class) - W(h.dot)))   -- snap: what the class leaves of the line
        h.phrase:SetPoint("TOPLEFT", h.dot, "TOPRIGHT", 0, 0)    -- snap: after the dot
        y = y + math.max(H(h.class), 1) + S.lineGap
    else
        h.class:SetWidth(textW)                                  -- snap: the header's width, the window's
        h.dot:Hide()
        y = y + H(h.class) + S.lineGap
        h.phrase:SetWidth(textW)                                 -- snap: the header's width, the window's
        h.phrase:SetPoint("TOPLEFT", fr, "TOPLEFT", textX, -y)   -- snap: below the class as it wraps
    end
    Say(owner, key .. "phrase", h.phrase, phrase or "", m.stateText and m.offline and "offline" or "text", pc)
    h.phrase:SetShown(phrase ~= nil)
    if phrase and not inline then y = y + H(h.phrase) + S.lineGap end
    if inline and phrase and H(h.phrase) > H(h.class) then y = y + H(h.phrase) - H(h.class) end
    -- the readiness phrase's hover, over its words alone
    local ph = h.phraseHover
    ph.tip = phrase and not m.stateText and m.phraseTip or nil
    local phW = math.max(1, math.min(W(h.phrase), h.phrase:GetWidth() or W(h.phrase)))
    ph:SetSize(phW, math.max(H(h.phrase), 1))   -- snap: the hover's size, not drawn
    ph:SetShown(ph.tip ~= nil)
    -- the place: the zone, then the Hearthstone; the details panel's beside the portrait, a party column's below it,
    -- across the column (header A's pictures)
    local placeX, placeW, placeY = textX, textW, y + 2
    if size == "small" then placeX, placeW, placeY = 0, width, math.max(y, P) + 3 end
    if m.zone then
        h.pin:ClearAllPoints()
        h.pin:SetPoint("TOPLEFT", fr, "TOPLEFT", placeX, -placeY)          -- snap: below the lines as they wrap
        h.pin:Show()
        local zx = placeX + S.icon + 2
        Say(owner, key .. "zone", h.zone, m.zone, "text")
        h.zone:SetWidth(math.min(placeW - S.icon - 2, W(h.zone) + 1))     -- snap: as wide as its words
        h.zone:ClearAllPoints()
        h.zone:SetPoint("TOPLEFT", fr, "TOPLEFT", zx, -placeY + 1)        -- snap: after the pin
        h.zone:Show()
        local zoneEnd = zx + W(h.zone)
        local lineH = math.max(S.icon, H(h.zone))
        if m.hearth then
            Say(owner, key .. "town", h.town, m.town or "", "text")
            h.hearthIcon:SetDesaturated(m.hearthGrey and true or false)
            local v = m.hearthGrey and 0.6 or 1
            h.hearthIcon:SetVertexColor(v, v, v)
            h.greyDrawn = m.hearthGrey and true or false
            local need = 7 + 1 + 7 + S.icon + 4 + W(h.town)
            local hx, hy
            if zoneEnd + need <= placeX + placeW and H(h.zone) <= S.icon + 4 then
                hx, hy = zoneEnd + 15, placeY                         -- beside the zone, after the separator
                h.sep:ClearAllPoints()
                h.sep:SetPoint("TOPLEFT", fr, "TOPLEFT", zoneEnd + 7, -placeY)   -- snap: after the zone's words
                h.sep:Show()
            else
                hx, hy = placeX, placeY + lineH + S.lineGap + 1       -- whole, on its own line
                lineH = lineH + S.lineGap + 1 + math.max(S.icon, H(h.town))
                h.sep:Hide()
            end
            h.town:SetWidth(math.min(W(h.town) + 1, placeX + placeW - hx - S.icon - 4))   -- snap: as wide as its words
            -- the Hearthstone moving to its own line, or along with the zone: it glides there
            Num(h, owner, key .. "hearth", "x", hx, "layout", ApplyHearthX)
            Num(h, owner, key .. "hearth", "y", hy, "layout", ApplyHearthY)
            h.hearthHover:SetSize(S.icon + 4 + W(h.town) + 4, math.max(S.icon, H(h.town)) + 4)   -- snap: the hover's size, not drawn
            h.hearthIcon:Show(); h.town:Show(); h.hearthHover:Show()
        else
            h.sep:Hide(); h.hearthIcon:Hide(); h.town:Hide(); h.hearthHover:Hide()
        end
        y = placeY + lineH
    else
        h.pin:Hide(); h.zone:Hide(); h.sep:Hide(); h.hearthIcon:Hide(); h.town:Hide(); h.hearthHover:Hide()
    end
    -- the experience bar along the bottom edge, below the portrait too
    local barX = size == "large" and (m.barX or 0) or 0
    local barW = size == "large" and (m.barW or width) or width
    y = math.max(y, P + 2) + S.barGap
    if h.barW ~= barW then
        -- a new width (the window's columns): the fill and stretch drawn again at the share they show
        h.barW = barW
        ApplyFill(h, h.fillShare or 0)
        ApplyStretch(h, h.stretchShare or 0)
    end
    if m.xp then
        h.barEdge:ClearAllPoints()
        h.barEdge:SetPoint("TOPLEFT", fr, "TOPLEFT", barX - 1, -y + 1)   -- snap: below the lines as they wrap
        h.barEdge:SetSize(barW + 2, S.bar + 2)                           -- snap: the header's width, the window's
        h.track:ClearAllPoints()
        h.track:SetPoint("TOPLEFT", fr, "TOPLEFT", barX, -y)             -- snap: below the lines as they wrap
        h.track:SetSize(barW, S.bar)                                     -- snap: the header's width, the window's
        local c = m.xpMax and XP_COLOR.max or m.xpRested and XP_COLOR.rested or XP_COLOR.normal
        -- a level up (experience never goes down otherwise): the bar empties at once, never backwards, then glides
        -- to the new share; whether the level or the row reaches this client first
        local was = owner and Motion.Target(owner, key .. "xp", "fill")
        if was and (m.xpShare or 0) < was and not m.xpMax then
            Motion.To(owner, key .. "xp", "fill", 0, "snap", ApplyFill, h)
            Motion.To(owner, key .. "xp", "stretch", 0, "snap", ApplyStretch, h)
        end
        Num(h, owner, key .. "xp", "fill", m.xpShare or 0, "bar", ApplyFill)
        Num(h, owner, key .. "xp", "stretch", m.xpRested and m.xpRestedEnd or 0, "bar", ApplyStretch)
        Num(h, owner, key .. "xp", "red", c[1], "color", ApplyRed)
        Num(h, owner, key .. "xp", "green", c[2], "color", ApplyGreen)
        Num(h, owner, key .. "xp", "blue", c[3], "color", ApplyBlue)
        for k, t in ipairs(h.marks) do
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", h.track, "TOPLEFT", math.floor(barW * k / MARKS + 0.5), 0)   -- snap: the bar's width, the window's
            t:Show()
        end
        h.barEdge:Show(); h.track:Show()
        h.xpHover:SetSize(barW, S.hover)                                 -- snap: the hover's size, not drawn
        h.xpHover:Show()
        h.barShown = true
        y = y + S.bar + 1
    else
        h.barEdge:Hide(); h.track:Hide(); h.fill:Hide(); h.stretch:Hide()
        for _, t in ipairs(h.marks) do t:Hide() end
        h.xpHover:Hide()
        h.barShown = false
    end
    h.height = y
    return y
end
