-- Layer: presentation
-- AllSet: header A (Holger, 9 Dec 2026, refine/more-player-state/task.md; reworked the same evening, pick B), the player's
-- header in the details panel and in each column of the party panel: the round portrait with an envelope on its edge
-- for unread mail or a full inbox (no level on it any more: Holger, 9 Dec 2026, "remove the (22) from the avatar
-- again, all panels"); the name (in the details panel's title bar, centred); then three lines, "Level 22 Paladin"
-- (the level in gold, the class in its class colour), the zone (no icon) and the readiness phrase, centred under the
-- name in the details panel, beside the portrait in a party column; the Hearthstone only in the zone's tooltip, the
-- Location overlay (where it is set, its cooldown); the experience bar along the header's bottom edge in the game's
-- own bar art (purple, blue while rested with the rested stretch lighter after the fill, full and golden at the
-- maximum level), a mark every 10%, no text on it. In the details panel the bar's lowest pixel is where the window's
-- bright ground ends and its dark inset begins (TreePanel.lua). Experience, the Hearthstone and mail are information
-- only: no check, no rule, they never move readiness. Only a player's own AllSet shares them; without AllSet, offline
-- or not known yet, none of the three is drawn (the bar's place stays, so the header keeps its height).
--   PR.HeaderModel(guid, h)  what a header shows, from the cache (the details panel's model carries it as m.head)
--   PR.NewHeader(parent, size, hover)  the widgets: size "large" (the details panel) or "small" (a party column); hover
--                            makes the frame that takes the mouse for one of the hovers (the host's tooltips): the
--                            details panel's four (envelope, zone, phrase, experience bar), a party column's one over
--                            the whole header (Holger's pick C, 11 Dec 2026, header-hover/decision.md)
--   h.Draw(head, owner, key, width)  draws a model's head, through Motion when an owner is given; returns the height
--   PR.HeaderTooltip(tip, guid, T)  the overlays, drawn by PR.Hover (PR.HeaderHover their descriptions): "experience",
--                            "location", "mail" (the details panel), "header" (a party column's one overlay: only what
--                            the header doesn't show, in sections)
--   PR.HeaderStateText(guid)  what stands in a party column's phrase's place: "No AllSet", "Checking...", "Offline for
--                            28 min" (nil for a player with AllSet), and whether the player is offline
-- The whisper invite (Holger, 16 Dec 2026, project files whisper-invite/decision.md): "No AllSet" in the phrase's place
-- (a party column's, the details panel's third line) is a click (h.invite, made by the host's hover(name, click) over
-- its words, lit like a quest line): it opens your chat box with a whisper asking that player to install AllSet
-- (PR.WhisperInvite, Chat.lua). Its hover is the party column's one overlay, its footer says what the click does.
local _, ns = ...
local PR = ns.PR

local Motion = PR.Motion

-- The tooltips' kinds (PR.DetailsTooltip and PR.DetailsTipKind dispatch on them; the hovers carry them as their tip)
PR.HEAD_TIPS = { experience = { head = "experience" }, location = { head = "location" }, mail = { head = "mail" },
                 header = { head = "header" } }
local TIPS = PR.HEAD_TIPS

-- The experience bar's colours: the game's own (its experience bar: purple, blue while rested; the rested stretch the
-- same colour, lighter), golden at the maximum level
local XP_COLOR = { normal = { 0.58, 0.0, 0.55 }, rested = { 0.0, 0.39, 0.88 }, max = { 0.9, 0.7, 0.15 } }
local STRETCH = 0.5             -- the rested stretch: the fill's colour, darker
local GOLD = { 1, 0.82, 0 }
local GREY = { 0.62, 0.62, 0.62 }
local MARKS = 10                -- the experience bar's parts: a mark every 10% of the level
local LEVEL_GAP = 4             -- "Level 22" to the class: a space

-- The game's own art, read at runtime: its experience bar's texture (Classic's MainMenuExpBar, else the status bar
-- texture it uses) and the minimap's envelope; each with what is drawn without it. PR.HeaderArt says which was found
-- (on the interface: Windows.HeaderArt).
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
-- The envelope: the minimap's mail icon (the game's atlas where it has one, else the classic minimap's file)
local MAIL_ATLAS, MAIL_FILE = "ui-hud-minimap-mail-up", "Interface\\Minimap\\Tracking\\Mailbox"

local function Thousands(n)
    local s = tostring(math.floor(n + 0.5))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end

---------------------------------------------------------------------------
-- The model: what a header shows, read from the cache, formatted, judged nowhere (the grades say the overlays' colours)
---------------------------------------------------------------------------
-- The class in its class colour: "Level 22" (gold, its own text, so the level counts) and the class make the header's
-- first line, "Level 22 Paladin" (Holger's picture, 9 Dec 2026)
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
    h.xp, h.mail = nil, nil
    if not shows then return h end
    local xp = PR.Row(guid, "experience")
    if xp and xp.known then
        h.xpMax = xp.max == true
        h.xpShare = xp.max and 1 or xp.share
        h.xpRested = not xp.max and (xp.rested or 0) > 0
        h.xpRestedEnd = xp.max and 1 or math.min(1, xp.share + (xp.rested or 0) / xp.total)
        h.xp = true
    end
    local mail = PR.Row(guid, "mail")
    h.mail = mail and mail.known and (mail.unread or mail.full) and true or nil
    return h
end

-- The whole minutes left on a player's Hearthstone (0 ready, nil unknown): the Location overlay counts it down
function PR.HearthMinutes(guid)
    local hs = PR.Row(guid, "hearthstone")
    return hs and PR.HearthstoneMinutesLeft(hs) or nil
end

-- What stands in a party column's phrase's place while the player has no AllSet, is offline or not known yet (nil for
-- one with AllSet); the second value: offline
function PR.HeaderStateText(guid)
    local state = PR.State(guid)
    if state == "offline" then return PR.OfflineText(guid) or "Offline", true end
    if state == "missing" then return "No AllSet", false end
    if state == "checking" then return PR.ROW_STATUS.pending, false end
    return nil, false
end

---------------------------------------------------------------------------
-- The overlays: descriptions drawn by the one hover component (Hover.lua, look A), keys left, values right; the party
-- column's one overlay in sections with the same keys as the details panel's three
---------------------------------------------------------------------------
local MUTED = PR.HOVER.MUTED
local function Count(n, one, many) return n == 1 and (n .. " " .. one) or (Thousands(n) .. " " .. many) end
-- The Hearthstone: where it is set and its cooldown, graded as the grades say (orange while it isn't ready)
local function HearthRows(d, hs)
    if not (hs and hs.known) then
        d:Row("Set to", "Unknown", MUTED)
        d:Row("Cooldown", "Unknown", MUTED)
        return
    end
    d:Row("Set to", hs.town or "Unknown", not hs.town and MUTED or nil)
    local minutes = PR.HearthstoneMinutesLeft(hs)
    local c = PR.GRADE_TEXT[PR.Grade("hearthstone", hs, minutes) or ""] or MUTED
    if hs.notInBags then d:Row("Cooldown", "Not in the bags", c)
    elseif minutes == 0 then d:Row("Cooldown", "Ready", c)
    elseif minutes then d:Row("Cooldown", minutes .. " min left", c)
    else d:Row("Cooldown", "Unknown", MUTED) end
end
-- The experience: to the next level and rested, or the maximum level
local function XpRows(d, guid)
    local xp = PR.Row(guid, "experience")
    if xp and xp.known and xp.max then d:Row("Level", "Maximum level"); return end
    local level = PR.GameState(guid).level
    local key = level and ("To level " .. (level + 1)) or "To the next level"
    if not (xp and xp.known) then
        d:Row(key, "Unknown", MUTED)
        d:Row("Rested", "Unknown", MUTED)
        return
    end
    d:Row(key, Thousands(xp.toGo) .. " XP")
    d:Row("Rested", xp.rested > 0 and (Thousands(xp.rested) .. " XP") or "None")
end
-- The mail: unread, the mails at the last mailbox visit, and with a full inbox how many more wait
local function MailRows(d, guid)
    local m = PR.Row(guid, "mail")
    if not (m and m.known) then
        d:Row("Unread mail", "Unknown", MUTED)
        d:Row("At the last mailbox visit", "Unknown", MUTED)
        return
    end
    d:Row("Unread mail", m.unread and "Yes" or "None")
    if m.visited then d:Row("At the last mailbox visit", Count(m.shown, "mail", "mails"))
    else d:Row("At the last mailbox visit", "Not opened yet", MUTED) end
    if m.full then
        local c = PR.GRADE_TEXT[PR.Grade("inbox", true) or ""] or MUTED
        d:Row("Waiting", Thousands(m.waiting) .. " more, inbox full", c)
    end
end
-- A party column's one overlay (Holger's pick C, 11 Dec 2026; in sections, 13 Dec 2026): only what the header doesn't
-- show. The name in its class colour, the score on its badge; without AllSet, offline or not known yet only the state
-- under it. Else the readiness hover's Fix these and Improve these (PR.ReadinessReasons, DetailsPanel.lua), then the
-- sections Hearthstone, Experience and Mail, each always listed (Unknown, None), so their keys never move. No zone,
-- level, class or phrase (the header shows them), no explanation.
local function WholeHeader(guid)
    local name = PR.Get(guid, "game.displayName") or PR.Get(guid, "game.name") or "Unknown"
    local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[PR.Get(guid, "game.classFile") or ""]
    local d = PR.HoverNew(name, cc and { cc.r, cc.g, cc.b } or nil)
    local state = PR.HeaderStateText(guid)
    if state then
        if PR.Motion.IsWaiting(state) then d:Waiting(state) else d:Line(state, MUTED) end
        if PR.State(guid) == "missing" then d:Foot(PR.WhisperInviteHint(guid)) end
        return d
    end
    local score = PR.Readiness(guid)
    if score then
        local phrase = PR.ReadinessPhrase(guid)
        d:Number(score .. "%", phrase and phrase.grade)
        PR.ReadinessReasons(guid, d)
    end
    d:Head("Hearthstone")
    HearthRows(d, PR.Row(guid, "hearthstone"))
    d:Head("Experience")
    XpRows(d, guid)
    d:Head("Mail")
    MailRows(d, guid)
    -- what the score is (Holger, 20 and 22 Dec 2026)
    d:Foot(PR.READINESS_TIP.about.text)
    return d
end
-- The overlay's description: "header" (a party column's), "experience", "location", "mail" (the details panel's)
local function NewTip(guid, title)
    local d = PR.HoverNew(title)
    local off = PR.OfflineText(guid)
    if off then d:Offline(off) end
    return d
end
function PR.HeaderHover(tip, guid)
    local kind = tip and tip.head
    if kind == "header" then return WholeHeader(guid) end
    if kind == "experience" then
        local d = NewTip(guid, "Experience")
        XpRows(d, guid)
        return d
    elseif kind == "location" then
        -- the zone, then the Hearthstone (Holger, 9 Dec 2026: "show the hearthstone only in the hover overlay for the
        -- location"), from the player's own AllSet; without its row only the zone
        local d = NewTip(guid, "Location")
        local zone = PR.GameState(guid).zone
        d:Row("Zone", zone or "Unknown", not zone and MUTED or nil)
        local hs = PR.Row(guid, "hearthstone")
        if hs then
            d:Head("Hearthstone")
            HearthRows(d, hs)
        end
        return d
    elseif kind == "mail" then
        local d = NewTip(guid, "Mail")
        MailRows(d, guid)
        return d
    end
end
function PR.HeaderTooltip(tip, guid, T)
    local d = PR.HeaderHover(tip, guid)
    if d then PR.Hover(T or PR.HoverTip(), d) end
end
-- What the overlay's lines depend on: its row, and for the Location the zone and the minutes left for the Hearthstone
-- (counting down while open); a party column's one overlay: the player's cache, the settings, the required list and
-- the offline minutes (the side tab's stamp, PR.DetailsTabTipStamp: the readiness, every row and the level), and the
-- Hearthstone's minutes left
function PR.HeaderTipStamp(tip, guid)
    local kind = tip and tip.head
    if kind == "header" then return PR.DetailsTabTipStamp(guid), PR.HearthMinutes(guid) or -1 end
    if kind == "location" then
        return PR.RowFp(guid, "hearthstone"), (PR.HearthMinutes(guid) or -1) .. (PR.Get(guid, "game.zone") or "")
    end
    if kind == "experience" then return PR.RowFp(guid, "experience"), PR.Get(guid, "game.level") end
    return PR.RowFp(guid, kind), nil
end

---------------------------------------------------------------------------
-- The widgets
---------------------------------------------------------------------------
local SIZES = {
    -- portrait: its size; mail: the envelope's; bar: the experience bar's height, hover its hover area's
    -- titleFont: the name in the window's title bar (the details panel), the game's title font
    -- top: from the title bar's foot to the first line; lineGap: between lines; barGap: from the last line (or the
    -- portrait) to the experience bar (the details panel's spacing, Holger's pick B, 9 Dec 2026)
    large = { portrait = 64, mail = 18, name = "GameFontNormalLarge", line = "GameFontHighlight",
              titleFont = "GameFontNormal",
              top = 10, lineGap = 4, bar = 9, hover = 18, barGap = 10 },
    -- a party column: no portrait (Holger, 9 Dec 2026: "drop the portraits on this panel"), every line centred on the
    -- column, the envelope right after the name; frameIn: the bar's frame inside its width and height (bar 10 is the
    -- frame, the track 8), so its edges are the cells' below (Holger's pick A at 10, 15 Dec 2026, party-xp-bar/ in the
    -- project files: 6 tall with the frame 1 outside until then, a thin stripe 1 past the cells on the inset's rim)
    small = { portrait = 0, mail = 12, name = "GameFontNormal", line = "GameFontHighlightSmall",
              top = 0, lineGap = 1, bar = 10, hover = 14, barGap = 5, frameIn = true,
              pip = 5, pipGap = 5, pipDown = 4 },   -- your gold pip: its size, before the name, below the line's top
}

local Text = PR.WrapText
local function H(fs) return math.ceil(fs:GetStringHeight() or 12) end
-- A party column's header lit (Holger, 20 Dec 2026, focus A): "point" under the pointer (a light ground, a gold edge),
-- "focus" while its column is in focus (a faint gold ground, a fainter edge), nil unlit
local LIGHT = { point = { 1, 1, 1, 0.07, 0.35 }, focus = { 1, 0.82, 0, 0.06, 0.25 } }
function PR.HeaderLight(h, state)
    local l = LIGHT[state]
    h.lightState = state
    h.lit:SetShown(l ~= nil)
    if l then h.lit:SetColorTexture(l[1], l[2], l[3], l[4]) end
    for _, t in ipairs(h.edges) do
        t:SetShown(l ~= nil)
        if l then t:SetColorTexture(1, 0.82, 0, l[5]) end
    end
end
local function W(fs) return math.ceil(fs:GetStringWidth() or 0) end

-- A name that doesn't fit its width on one line wraps between words, as everything does, and a word that alone is wider
-- than the line (a hyphenated last name: "Silverbrook-Featherstone") breaks after its hyphen, so it never runs into the
-- next column (Holger, 9 Dec 2026). h.measure, a hidden text in the name's font, measures it. A word with no hyphen that
-- is still too wide may break inside, the one place AllSet allows it, because the game would draw it past its column.
-- Returns the name to draw and whether the text may break inside a word.
local SMALLER_NAMES = { "GameFontNormalSmall" }     -- a name no wrapping fits goes one size down (Holger, 20 Dec 2026: no word breaks)
local function FitName(h, name, width, font, smaller)
    local m = h.measure
    local function Wide(text) m:SetText(text); return W(m) > width end      -- snap: the measuring text, never shown
    if font and m.SetFontObject then m:SetFontObject(font) end              -- snap: the measuring text, never shown
    if not Wide(name) then return name, false, font end
    local out = {}
    for word in name:gmatch("%S+") do
        if Wide(word) and word:find("-", 1, true) then word = word:gsub("%-", "-\n"):gsub("\n$", "") end
        out[#out + 1] = word
    end
    local wrapped = table.concat(out, " ")
    local inside = false
    for line in (wrapped .. "\n"):gmatch("([^\n]*)\n") do
        if Wide(line) then inside = true end
    end
    if inside and font and not smaller then
        for _, small in ipairs(SMALLER_NAMES) do
            local t, still = FitName(h, name, width, small, true)
            if not still then return t, false, small end
        end
    end
    return wrapped, inside, font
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
-- hover(name, click): a frame that takes the mouse, made by the host, its tooltip set from its tip; with click (a
-- function of the player's GUID) a left click does that, lit like a quest line (the whisper invite)
function PR.NewHeader(parent, size, hover, portrait)
    local S = SIZES[size]
    local h = { size = size, S = S, color = { 0, 0, 0 } }
    h.frame = CreateFrame("Frame", nil, parent)
    h.frame:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    h.frame:SetSize(1, 1)
    local fr = h.frame
    -- the portrait: round, in a gold ring (none in a party column)
    if portrait then
        h.portrait = portrait
    elseif S.portrait > 0 then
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
    -- the envelope on the portrait's edge, top right, on a layer above the portrait
    h.mailLayer = CreateFrame("Frame", nil, fr)
    h.mailLayer:SetAllPoints(fr)
    h.mailLayer:SetFrameLevel(fr:GetFrameLevel() + 3)
    h.mail = h.mailLayer:CreateTexture(nil, "ARTWORK", nil, 3)
    h.mail:SetSize(S.mail, S.mail * 0.75)
    if Atlas(MAIL_ATLAS) then h.mail:SetAtlas(MAIL_ATLAS); art.mailFound = true
    else h.mail:SetTexture(MAIL_FILE); art.mailFound = C_Texture == nil and nil or false end
    -- the hovers: a party column's one over the whole header, from above the name to below the experience bar, no
    -- highlight (Holger's pick C, 11 Dec 2026); the details panel's four over what each describes
    local one = size == "small"
    if one then
        h.hover = hover("Header")
        h.hover.tip = TIPS.header
        -- the focus light (the party panel, Holger, 20 Dec 2026): a light ground and a thin gold edge over the whole
        -- header, under the pointer and while the column is in focus (PR.HeaderLight)
        h.lit = h.hover:CreateTexture(nil, "BACKGROUND")
        h.lit:SetAllPoints()
        h.edges = {}
        for k, pts in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" },
                               { "TOPRIGHT", "BOTTOMRIGHT" } }) do
            local t = h.hover:CreateTexture(nil, "BORDER")
            t:SetPoint(pts[1], h.hover, pts[1], 0, 0)
            t:SetPoint(pts[2], h.hover, pts[2], 0, 0)
            if k <= 2 then t:SetHeight(1) else t:SetWidth(1) end
            h.edges[k] = t
        end
        -- your own column in a group: a gold pip before your name
        h.pip = fr:CreateTexture(nil, "ARTWORK")
        h.pip:SetSize(S.pip, S.pip)
        h.pip:SetColorTexture(1, 0.82, 0.25, 1)
        if h.pip.SetRotation then h.pip:SetRotation(math.pi / 4) end
        h.pip:Hide()
        PR.HeaderLight(h, nil)
    else
        h.mailHover = hover("Mail")
        h.mailHover.tip = TIPS.mail
    end
    -- the lines: the name, "Level 22 Paladin" (the level and the class, two texts on one line), the zone, the
    -- readiness phrase
    h.name = Text(fr, S.name)
    h.measure = Text(fr, S.name)
    h.measure:SetWidth(10000)                               -- snap: one line
    h.measure:Hide()
    h.level = Text(fr, S.line)
    h.class = Text(fr, S.line)
    h.zone = Text(fr, S.line)
    if not one then
        h.zoneHover = hover("Location")
        h.zoneHover.tip = TIPS.location
    end
    h.phrase = Text(fr, S.line)
    if not one then h.phraseHover = hover("Readiness") end
    -- "No AllSet" in the phrase's place: the whisper invite's click, over its words, above the party column's one hover
    h.invite = hover("No AllSet", PR.WhisperInvite)
    h.invite.tip = TIPS.header
    h.invite:SetFrameLevel(fr:GetFrameLevel() + 4)
    h.invite:Hide()
    -- the experience bar: a dark track in a thin frame, the rested stretch, the fill
    h.barEdge = fr:CreateTexture(nil, "BORDER")
    h.barEdge:SetColorTexture(0.35, 0.3, 0.2, 1)
    h.track = fr:CreateTexture(nil, "ARTWORK", nil, 0)
    h.track:SetColorTexture(0.03, 0.03, 0.03, 0.95)
    h.stretch = fr:CreateTexture(nil, "ARTWORK", nil, 1)
    h.stretch:SetTexture(BarArt())
    h.fill = fr:CreateTexture(nil, "ARTWORK", nil, 2)
    h.fill:SetTexture(BarArt())
    local trackH = S.frameIn and S.bar - 2 or S.bar     -- the track inside the frame (frameIn) or the frame around it
    for _, t in ipairs({ h.stretch, h.fill }) do t:SetHeight(trackH) end
    -- a mark every tenth of the level across the bar, as the game's own experience bar has its marks (Holger's
    -- screenshot, 9 Dec 2026: without them it was a bare band)
    h.marks = {}
    for k = 1, MARKS - 1 do
        local t = fr:CreateTexture(nil, "ARTWORK", nil, 3)
        t:SetColorTexture(0, 0, 0, 0.7)
        t:SetSize(1, trackH)
        h.marks[k] = t
    end
    if not one then
        h.xpHover = hover("Experience bar")
        h.xpHover.tip = TIPS.experience
    end
    h.fillShare, h.stretchShare, h.barW = 0, 0, 100
    h.lineH = { name = 0, level = 0, zone = 0, phrase = 0 }
    -- what sits at one place for good: the envelope on the portrait's edge, the bar's fill and stretch on its track,
    -- the hovers over what they describe
    if h.portrait then h.mail:SetPoint("CENTER", h.portrait, "TOPRIGHT", -S.mail * 0.35, -S.mail * 0.3) end
    h.fill:SetPoint("TOPLEFT", h.track, "TOPLEFT", 0, 0)
    h.stretch:SetPoint("TOPLEFT", h.track, "TOPLEFT", 0, 0)
    if not one then
        h.mailHover:SetPoint("CENTER", h.mail, "CENTER", 0, 0)
        h.mailHover:SetSize(S.mail + 6, S.mail + 4)
        h.xpHover:SetPoint("TOPLEFT", h.track, "TOPLEFT", 0, (S.hover - trackH) / 2)
    end

    h.Draw = function(m, owner, key, width) return PR.DrawHeader(h, m, owner, key, width) end

    -- What the hovers' tooltip checks compare the overlays with: the header as drawn
    function h.Drawn()
        -- the fill and stretch as they show: a hidden one is 0, whatever share it holds (the simulated players' empty
        -- bars, 11 Dec 2026, held their share while hidden, so a check of the hover against the bar saw a full one)
        return { mail = h.mail:IsShown(), xp = h.barShown and (h.fill:IsShown() and h.fillShare or 0) or nil,
                 stretch = h.barShown and (h.stretch:IsShown() and h.stretchShare or 0) or nil,
                 xpColor = h.barShown and { h.color[1], h.color[2], h.color[3] } or nil,
                 zone = h.zone:IsShown() and PR.PlainText(h.zone:GetText() or "") or nil,
                 titled = h.titled or nil,
                 name = PR.PlainText(h.name:GetText() or ""), state = h.stateText, invite = h.invite:IsShown(),
                 phrase = h.phrase:IsShown() and PR.PlainText(h.phrase:GetText() or "") or nil,
                 phraseColor = h.phrase:IsShown() and PR.TextColor(h.phrase:GetText() or "", h.phrase:GetTextColor())
                     or nil,
                 level = h.level:IsShown() and (PR.PlainText(h.level:GetText() or ""):match("(%d+)$")) or "" }
    end
    return h
end

-- One line of the header at (x, y), w wide, centred or from the left; its hover (if any) over its words alone. Placed
-- again only when its place changed (a redraw with the same place makes no widget calls for it: the raid budget)
local function PlaceLine(fs, fr, x, y, w, centred, hov)
    local at = fs.allsetAt
    if not at then at = {}; fs.allsetAt = at end
    if at[1] ~= x or at[2] ~= y or at[3] ~= w or at[4] ~= centred then
        at[1], at[2], at[3], at[4] = x, y, w, centred
        fs:ClearAllPoints()
        fs:SetJustifyH(centred and "CENTER" or "LEFT")
        fs:SetWordWrap(true)                                     -- snap: wraps again after a one-line move (OneLine)
        fs:SetWidth(w)                                           -- snap: the header's width, the window's
        fs:SetPoint("TOPLEFT", fr, "TOPLEFT", x, -y)             -- snap: below the line before as it wraps
        if hov then
            hov:ClearAllPoints()
            local corner = centred and "TOP" or "TOPLEFT"
            hov:SetPoint(corner, fs, corner, 0, 0)               -- snap: over the line's words, the hover not drawn
        end
    end
    if hov then
        local hw, hh = math.max(1, math.min(W(fs), w)), math.max(H(fs), 1)
        if at[5] ~= hw or at[6] ~= hh then
            at[5], at[6] = hw, hh
            hov:SetSize(hw, hh)                                  -- snap: the hover's size, not drawn
        end
    end
end

-- Draw a head (PR.HeaderModel, with name, phrase, phraseTip, zone, offline, stateText, invite; top, barX, barW, titleX, titleY,
-- titleW, titleH, barDrop, titleDrop: the details panel's places) at width; returns its height, to the bar's lowest pixel. key: the motion
-- keys' start (one per player). The texts go through Motion (the level counts), the bar's fill, stretch and colour
-- glide; what is placed after a text (the next line, a hover over its words) follows the text as it is drawn: it snaps.
-- The details panel: the lines centred under the name in the title bar (Holger's pick B, 9 Dec 2026); a party
-- column: no portrait, every line centred on the column, the envelope after the name. m.rowH (a party column): each
-- line's height at least the party's tallest of it (name, level, zone, phrase), so the level, the zone, the phrase
-- and the bar sit on one line across the columns however a name or a zone wraps; h.lineH: each line's own height
-- as drawn (0 for a line not shown), which the party panel takes the tallest of.
function PR.DrawHeader(h, m, owner, key, width)
    key = key or ""
    local S, size, fr = h.S, h.size, h.frame
    local P = S.portrait
    local large = size == "large"
    local textX = P > 0 and P + (large and 10 or 6) or 0
    local textW = math.max(40, width - textX)
    h.mail:SetShown(m.mail == true)
    if h.mailHover then h.mailHover:SetShown(m.mail == true) end
    local y = m.top or 0
    -- the name: in the window's title bar, centred in the game's title font, as the game's own windows have it (Holger's
    -- pick A, 9 Dec 2026; titleX, titleY, titleW, titleH: the details panel's title bar); a name that doesn't fit on
    -- its one line, and a header without a title bar, the first line instead
    local titled = large and m.titleW ~= nil and m.name ~= nil   -- a party column copies the details panel's head
    if titled then
        PR.SetFontKeepColor(h.name, S.titleFont)
        h.name:SetJustifyH("CENTER")
        h.name:SetWidth(m.titleW)                                -- snap: the title bar's width, the window's
        Say(owner, key .. "name", h.name, m.name, "text", GOLD)
        titled = H(h.name) <= m.titleH
    end
    h.titled = titled
    -- the lines' column: under the title bar's name, centred, in the details panel; beside the portrait otherwise
    local lineX, lineW, centred = textX, textW, false
    if large and m.titleW then lineX, lineW, centred = m.titleX, m.titleW, true
    elseif P == 0 then lineX, lineW, centred = 0, width, true end
    local R, LH = m.rowH, h.lineH
    local nameY, zoneY, phraseY
    local function Tall(line, height)                     -- a line's height: its own, or the party's tallest of it
        LH[line] = height
        return math.max(height, R and R[line] or 0)
    end
    h.name:ClearAllPoints()
    if titled then
        local ty = m.titleY + math.floor((m.titleH - H(h.name)) / 2) + (m.titleDrop or 0)
        h.name:SetPoint("TOPLEFT", fr, "TOPLEFT", m.titleX, -ty)    -- snap: the title bar, the window's
        y = m.titleY + m.titleH + S.top
    else
        -- without a portrait the name keeps room for the envelope on both sides while it shows, so it stays centred
        -- (only then since 20 Dec 2026: a squeezed party column, 100 wide, wrapped every name for an envelope it hadn't),
        -- and for your gold pip in a group
        local room = math.max(m.mail and (S.mail + 3) or 0, m.me and S.pip and (S.pip + S.pipGap) or 0)
        local nameW = P == 0 and math.max(40, lineW - 2 * room) or lineW
        local nameX = lineX + math.floor((lineW - nameW) / 2)
        PR.SetFontKeepColor(h.name, S.name)
        h.name:SetJustifyH(centred and "CENTER" or "LEFT")
        h.name:SetWidth(nameW)                                   -- snap: the header's width, the window's
        h.name:SetPoint("TOPLEFT", fr, "TOPLEFT", nameX, -y)     -- snap: the header's top, the window's
        local text, inside, font = FitName(h, m.name or "", nameW, S.name)
        if font ~= S.name then PR.SetFontKeepColor(h.name, font) end
        h.name:SetNonSpaceWrap(inside)                           -- snap: whether a word may break, with the text
        if h.oneLine then h.name:SetWordWrap(true) end           -- snap: wraps again after a one-line move (OneLine)
        nameY = y
        Say(owner, key .. "name", h.name, text, "text", GOLD)
        if P == 0 then
            -- the envelope right after the name's words (its widest line)
            local mx = nameX + math.floor((nameW + math.min(W(h.name), nameW)) / 2) + 3
            h.mail:ClearAllPoints()
            h.mail:SetPoint("TOPLEFT", fr, "TOPLEFT", mx, -(y + 2))   -- snap: after the name, as it is drawn
        end
        if h.pip then
            -- the pip before the name's words (its widest line), on its first line's middle
            local px = nameX + math.floor((nameW - math.min(W(h.name), nameW)) / 2) - S.pip - S.pipGap
            h.pip:ClearAllPoints()
            h.pip:SetPoint("TOPLEFT", fr, "TOPLEFT", px, -(y + S.pipDown))   -- snap: before the name, as drawn
            h.pip:SetShown(m.me == true)
        end
        y = y + Tall("name", H(h.name)) + S.lineGap
    end
    -- "Level 22 Paladin": the level (it counts) and the class side by side, the pair centred or from the left; the
    -- class alone while the level isn't known
    Say(owner, key .. "level", h.level, m.level and ("Level " .. m.level) or "", "text", GOLD)
    Say(owner, key .. "class", h.class, m.classText or "", "text")
    h.level:SetShown(m.level ~= nil)
    local lw = m.level and W(h.level) + LEVEL_GAP or 0
    local cw = math.min(W(h.class) + 1, lineW - lw)
    local x0 = centred and lineX + math.floor((lineW - lw - cw) / 2) or lineX
    PlaceLine(h.level, fr, x0, y, math.max(1, lw), false)
    PlaceLine(h.class, fr, x0 + lw, y, math.max(20, cw), false)
    y = y + Tall("level", math.max(H(h.class), H(h.level), 1))
    -- the zone, its Location overlay over its words (the Hearthstone is in it)
    if m.zone then
        y = y + S.lineGap
        Say(owner, key .. "zone", h.zone, m.zone, "text")
        PlaceLine(h.zone, fr, lineX, y, lineW, centred, h.zoneHover)
        zoneY = y
        h.zone:Show()
        if h.zoneHover then h.zoneHover:Show() end
        y = y + Tall("zone", H(h.zone))
    else
        h.zone:Hide()
        if h.zoneHover then h.zoneHover:Hide() end
        local keep = Tall("zone", 0)                     -- another column's zone: its line kept empty here
        if keep > 0 then y = y + S.lineGap + keep end
    end
    -- the readiness phrase (or what stands in its place: "Offline for 28 min"), its hover over its words
    local phrase = m.stateText or m.phrase
    local ph = h.phraseHover
    if ph then ph.tip = phrase and not m.stateText and m.phraseTip or nil end
    h.stateText = m.stateText
    Say(owner, key .. "phrase", h.phrase, phrase or "", m.stateText and m.offline and "offline" or "text",
        m.stateText and GREY or nil)
    h.phrase:SetShown(phrase ~= nil)
    if phrase then
        y = y + S.lineGap
        PlaceLine(h.phrase, fr, lineX, y, lineW, centred, ph)
        phraseY = y
        y = y + Tall("phrase", H(h.phrase))
    else
        local keep = Tall("phrase", 0)
        if keep > 0 then y = y + S.lineGap + keep end
    end
    if ph then ph:SetShown(ph.tip ~= nil) end
    -- the whisper invite over "No AllSet"'s words, while the player has no AllSet
    local inv = h.invite
    if m.invite and phrase then
        local iw, ih = math.max(4, math.min(W(h.phrase), lineW)), math.max(H(h.phrase), 4)
        local at = inv.allsetAt
        if not at then at = {}; inv.allsetAt = at end
        if at[1] ~= iw or at[2] ~= ih or at[3] ~= centred then
            at[1], at[2], at[3] = iw, ih, centred
            local corner = centred and "TOP" or "TOPLEFT"
            inv:ClearAllPoints()
            inv:SetPoint(corner, h.phrase, corner, 0, 0)                 -- snap: over the line's words, not drawn
            inv:SetSize(iw, ih)                                          -- snap: the click's size, not drawn
        end
        inv:Show()
    else
        inv:Hide()
    end
    -- the experience bar along the bottom edge, below the portrait too; its place kept without it, so the header
    -- keeps its height (the details panel's bright ground ends at its lowest pixel)
    local barX = large and (m.barX or 0) or 0
    local barW = large and (m.barW or width) or width
    -- the frame 1 outside the track (the details panel), or the track 1 inside the frame (frameIn, a party column: the
    -- frame is the column's width and S.bar tall); either way what comes below starts right under the frame
    local rim = S.frameIn and 1 or 0
    local frameX, frameW, frameH = barX - 1 + rim, barW + 2 - 2 * rim, S.bar + 2 - 2 * rim
    barX, barW = barX + rim, barW - 2 * rim
    local trackH = S.bar - 2 * rim
    y = math.max(y, P + 2) + S.barGap
    if h.barW ~= barW then
        -- a new width (the window's columns): the fill and stretch drawn again at the share they show
        h.barW = barW
        ApplyFill(h, h.fillShare or 0)
        ApplyStretch(h, h.stretchShare or 0)
    end
    -- the bar barDrop below the header's foot (the details panel: on the inset's rim), the height kept: the inset's
    -- top stays where the height puts it
    local by = y + (large and m.barDrop or 0)
    if m.xp then
        h.barEdge:ClearAllPoints()
        h.barEdge:SetPoint("TOPLEFT", fr, "TOPLEFT", frameX, -by + 1 - rim)   -- snap: below the lines as they wrap
        h.barEdge:SetSize(frameW, frameH)                                -- snap: the header's width, the window's
        h.track:ClearAllPoints()
        h.track:SetPoint("TOPLEFT", fr, "TOPLEFT", barX, -by - rim)      -- snap: below the lines as they wrap
        h.track:SetSize(barW, trackH)                                    -- snap: the header's width, the window's
        -- a bar hidden until now (offline, no AllSet, not known yet) shows its fill and stretch as Motion has them: the
        -- same share again starts nothing there, and its fill stayed hidden (design review, 11 Dec 2026: the simulated
        -- players' bars empty in game, Brakka's golden one too)
        if not h.barShown then
            ApplyFill(h, h.fillShare or 0)
            ApplyStretch(h, h.stretchShare or 0)
        end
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
        if h.xpHover then
            h.xpHover:SetSize(barW, S.hover)                             -- snap: the hover's size, not drawn
            h.xpHover:Show()
        end
        h.barShown = true
    else
        h.barEdge:Hide(); h.track:Hide(); h.fill:Hide(); h.stretch:Hide()
        for _, t in ipairs(h.marks) do t:Hide() end
        if h.xpHover then h.xpHover:Hide() end
        h.barShown = false
    end
    y = y + S.bar + 1 - rim
    h.height = y
    -- a party column's one hover: the whole header, from its top to below the experience bar (its place kept without
    -- the bar)
    local hv = h.hover
    if hv then
        local at = hv.allsetAt
        if not at then at = {}; hv.allsetAt = at end
        if at[1] ~= width or at[2] ~= y then
            at[1], at[2] = width, y
            hv:ClearAllPoints()
            hv:SetPoint("TOPLEFT", fr, "TOPLEFT", 0, 0)                  -- snap: the header's place, the hover not drawn
            hv:SetSize(width, y)                                         -- snap: the header's size, the hover not drawn
        end
        hv:Show()
    end
    -- while a column glides to its new size (m.oneLine: the party panel): the name, the zone and the phrase one line
    -- each, centred on the header, as wide as their words (no width, so the game adds no dots); heights, places of
    -- the lines below and the experience bar are as the final wrap has them (Holger, 22 Dec 2026, Fix C)
    h.oneLine = m.oneLine == true and P == 0 or nil
    if h.oneLine then
        local cx = width / 2
        local function One(fs, at)
            fs:SetWordWrap(false)                                -- snap: one line while the column moves
            fs:SetWidth(0)                                       -- snap: as wide as its words, never cut by a width
            fs:ClearAllPoints()
            fs:SetPoint("TOP", fr, "TOPLEFT", cx, -at)           -- snap: on the header's centre
            fs.allsetAt = nil                                    -- placed again by the next draw
        end
        if nameY then
            One(h.name, nameY)
            local nw = W(h.name)
            h.mail:ClearAllPoints()
            h.mail:SetPoint("TOPLEFT", fr, "TOPLEFT", cx + math.floor(nw / 2) + 3, -(nameY + 2))    -- snap: after the name
            if h.pip then
                h.pip:ClearAllPoints()
                local px = cx - math.floor(nw / 2) - S.pip - S.pipGap
                h.pip:SetPoint("TOPLEFT", fr, "TOPLEFT", px, -(nameY + S.pipDown))   -- snap: before the name
            end
        end
        if zoneY then One(h.zone, zoneY) end
        if phraseY then One(h.phrase, phraseY) end
    end
    return y
end
