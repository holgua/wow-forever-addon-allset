-- Layer: tools
-- Player names on the self test's screenshots (Holger, 8 Dec 2026, refine/deploy-unattended/task.md): the CurseForge
-- gallery cards are made from them, and no player's name may be readable on a card. The game's own names over players
-- and on nameplates are turned off while the run takes its screenshots and put back after (also after a /reload in
-- the middle of a run: the values are saved first). Every name AllSet-Tests can find drawn on a screen (a FontString
-- whose text holds a group member's name, or the game's shortened form of it) is saved with the screen, in UI units,
-- so the card script (scripts/curseforge_cards.py) covers it with an invented name; one it can't place is saved as
-- unplaced, and the card script makes no card of that screen. The /allset line is shot in a window of AllSet-Tests'
-- own (ChatWindow) that holds only AllSet's lines, drawn word by word in the chat font, so each name's place is known.
local ADDON, ns = ...
local Tests = ns.Tests
local Players, Places, Text = AllSet.Players, AllSet.Places, AllSet.Text

-- The names the game draws over players (yours too) and the nameplates that carry names
Tests.NAME_CVARS = { "UnitNameOwn", "UnitNameFriendlyPlayerName", "UnitNameEnemyPlayerName", "UnitNamePlayerGuild",
                     "UnitNamePlayerPVPTitle", "nameplateShowFriends", "nameplateShowEnemies" }

local function GetCV(name)
    local get = (C_CVar and C_CVar.GetCVar) or GetCVar
    return get and get(name)
end
local function SetCV(name, value)
    local set = (C_CVar and C_CVar.SetCVar) or SetCVar
    return set ~= nil and pcall(set, name, value)
end

-- Puts back what HideWorldNames saved; what the game refuses (a nameplate setting in a fight) waits for the fight's
-- end. Returns how many were put back and how many still wait.
local waiter
function Tests.RestoreWorldNames()
    local before = type(AllSetTests) == "table" and AllSetTests.namesBefore
    if type(before) ~= "table" then return 0, 0 end
    local back, left = 0, 0
    for name, value in pairs(before) do
        if SetCV(name, value) then before[name], back = nil, back + 1 else left = left + 1 end
    end
    if left == 0 then
        AllSetTests.namesBefore = nil
        if waiter then waiter:UnregisterEvent("PLAYER_REGEN_ENABLED") end
    elseif waiter then
        waiter:RegisterEvent("PLAYER_REGEN_ENABLED")
    end
    return back, left
end

-- Turns the names off for the run's screenshots, each setting's value saved first in AllSetTests. Not in a fight
-- (the game refuses nameplate settings then): nil and why.
function Tests.HideWorldNames()
    if InCombatLockdown and InCombatLockdown() then return nil, "in a fight" end
    if type(AllSetTests) ~= "table" then AllSetTests = {} end
    local before = type(AllSetTests.namesBefore) == "table" and AllSetTests.namesBefore or {}   -- an earlier run's wins
    for _, name in ipairs(Tests.NAME_CVARS) do
        local value = GetCV(name)
        if value ~= nil and before[name] == nil then before[name] = value end
    end
    AllSetTests.namesBefore = before
    local n = 0
    for name in pairs(before) do if SetCV(name, "0") then n = n + 1 end end
    return n
end

-- At load: a run that ended in a /reload or a logout put nothing back yet. Listens only until AllSet-Tests is loaded
-- (and, while a setting waits, for the fight's end), so it is idle afterwards.
waiter = CreateFrame("Frame")
Tests.namesWaiter = waiter
waiter:RegisterEvent("ADDON_LOADED")
waiter:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" then
        if name ~= ADDON then return end
        self:UnregisterEvent("ADDON_LOADED")
    end
    Tests.RestoreWorldNames()
end)

-- ---------------------------------------------------------------------------------------------------------------
-- Where names are drawn

local measure
local function Width(font, text)
    if not measure then
        measure = UIParent:CreateFontString(nil, "BACKGROUND")
        measure:Hide()
    end
    if font and font[1] then measure:SetFont(font[1], font[2], font[3]) end
    measure:SetText(text)
    return measure.GetUnboundedStringWidth and measure:GetUnboundedStringWidth() or measure:GetStringWidth()
end

local function UIScale()
    local k = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    return (k and k > 0) and k or 1
end
local function Round(x) return math.floor(x * 10 + 0.5) / 10 end

-- The group: each member's GUID, name (and its forms: without a realm) and role
function Tests.RosterNames()
    local out = {}
    for guid in Players.EachPlayer() do
        local name = Players.Get(guid, "game.name")
        if type(name) == "string" and not Text.Secret(name) and name ~= "" then
            -- the whole name, without a realm, and the first name alone (group frames may show only that)
            local forms = { name }
            local short = name:match("^([^%-]+)%-")
            if short then forms[#forms + 1] = short end
            local first = (short or name):match("^(%S+) ")
            if first then forms[#forms + 1] = first end
            out[#out + 1] = { guid = guid, name = name, forms = forms, first = first, role = Players.Get(guid, "game.role") }
        end
    end
    table.sort(out, function(a, b) return #a.name > #b.name end)     -- "Bo Stone" never inside "Bo Stonehand"'s place
    return out
end

local function Entry(p, rect, size, kind, shown)
    local k = UIScale()
    return { guid = p.guid, role = p.role, who = shown, kind = kind,
             rect = { Round(rect[1] / k), Round(rect[2] / k), Round(rect[3] / k), Round(rect[4] / k) },
             size = Round(size / k) }
end

-- Where form is in plain from `from` on, as whole words only ("Cira" not in "Ciran")
local function Find(plain, form, from)
    while true do
        local s, e = plain:find(form, from, true)
        if not s then return nil end
        local before, after = plain:sub(s - 1, s - 1), plain:sub(e + 1, e + 1)
        if not before:match("[%w\128-\255]") and not after:match("[%w\128-\255]") then return s, e end
        from = s + 1
    end
end

-- The names in one FontString: its text holds a member's name, or is the game's shortened form of one ("Erundin
-- Hamm...", or the whole name with IsTruncated). One line: the name's place from the text's widths in its own font;
-- more than one line: unplaced, unless the whole text is the name.
local function NamesIn(fs, roster, out, unplaced)
    local text = fs.GetText and fs:GetText()
    if type(text) ~= "string" or text == "" or Text.Secret(text) then return end
    local plain = Text.PlainText(text)
    local r = Places.ScreenRect(fs)
    if not r then return end
    local k = fs.GetEffectiveScale and fs:GetEffectiveScale() or 1
    local file, size, flags = fs:GetFont()
    local font = { file, size or 12, flags }
    local cut = fs.IsTruncated and fs:IsTruncated() or false
    for _, p in ipairs(roster) do
        for _, form in ipairs(p.forms) do
            local s, e = Find(plain, form, 1)
            local shortened = cut
            if not s then
                local head = plain:match("^(.-)%.%.%.$") or plain:match("^(.-)\226\128\166$")
                if head and #head >= 2 and form:sub(1, #head) == head and #head < #form then
                    s, e, shortened = 1, #plain, true
                end
            end
            if s then
                local line = (font[2] or 12) * k
                local height = r[4] - r[2]
                local multi = fs.GetStringHeight and fs:GetStringHeight() * k > line * 1.7
                if multi and plain ~= form then
                    unplaced[#unplaced + 1] = { guid = p.guid, who = form }
                else
                    local textW = cut and (r[3] - r[1]) or Width(font, plain) * k
                    local justify = fs.GetJustifyH and fs:GetJustifyH() or "LEFT"
                    local left = r[1]
                    if justify == "CENTER" then left = r[1] + ((r[3] - r[1]) - textW) / 2
                    elseif justify == "RIGHT" then left = r[3] - textW end
                    local x1 = left + (s > 1 and Width(font, plain:sub(1, s - 1)) * k or 0)
                    local x2 = shortened and math.min(r[3], left + textW) or (x1 + Width(font, plain:sub(s, e)) * k)
                    local b, t = r[2], r[4]
                    if height > line * 1.8 then     -- a FontString taller than its line: the line where it is drawn
                        local v = fs.GetJustifyV and fs:GetJustifyV() or "MIDDLE"
                        if v == "TOP" then b = t - line * 1.2
                        elseif v == "BOTTOM" then t = b + line * 1.2
                        else local mid = (b + t) / 2; b, t = mid - line * 0.6, mid + line * 0.6 end
                    end
                    local kind = shortened and "short" or (form == p.first and "first" or "whole")
                    out[#out + 1] = Entry(p, { x1, b, x2, t }, line, kind, form)
                end
                break
            end
        end
    end
end

-- Every name drawn on a screen (the frame and the frames added to it), and those it couldn't place
function Tests.ScreenNames(frames, walk)
    local roster = Tests.RosterNames()
    local out, unplaced = {}, {}
    if #roster == 0 then return out, unplaced end
    for _, f in ipairs(frames) do
        walk(f, function() end, function(region)
            if region.IsObjectType and region:IsObjectType("FontString") and not region.allsetTestsName then
                NamesIn(region, roster, out, unplaced)
            end
        end)
    end
    return out, unplaced
end

-- ---------------------------------------------------------------------------------------------------------------
-- The chat window for the /allset line

-- A chat text as characters with their colours: links keep their words, codes go
local function Characters(text)
    local chars, colours = {}, {}
    local colour, i, n = nil, 1, #text
    while i <= n do
        local c = text:sub(i, i)
        if c == "|" then
            local nxt = text:sub(i + 1, i + 1)
            if nxt == "c" and text:sub(i + 2, i + 9):match("^%x%x%x%x%x%x%x%x$") then colour = text:sub(i + 2, i + 9); i = i + 10
            elseif nxt == "r" then colour = nil; i = i + 2
            elseif nxt == "H" then local e = text:find("|h", i + 2, true); i = e and e + 2 or n + 1
            elseif nxt == "h" then i = i + 2
            elseif nxt == "|" then chars[#chars + 1], colours[#colours + 1] = "|", colour; i = i + 2
            else chars[#chars + 1], colours[#colours + 1] = c, colour; i = i + 1 end
        else
            chars[#chars + 1], colours[#colours + 1] = c, colour
            i = i + 1
        end
    end
    return chars, colours
end

local function Piece(chars, colours, s, e)
    local t, cur = {}, nil
    for i = s, e do
        if colours[i] ~= cur then
            if cur then t[#t + 1] = "|r" end
            if colours[i] then t[#t + 1] = "|c" .. colours[i] end
            cur = colours[i]
        end
        t[#t + 1] = chars[i]
    end
    if cur then t[#t + 1] = "|r" end
    return table.concat(t)
end

-- The words of a line, each name's parts words of their own: { s, e, space (one before it), name, part }
local function Words(plain, roster)
    local marks = {}
    for _, p in ipairs(roster) do
        for _, form in ipairs(p.forms) do
            local from = 1
            while true do
                local s, e = Find(plain, form, from)
                if not s then break end
                local free = true
                for i = s, e do if marks[i] then free = false break end end
                if free then
                    local occ = { p = p, form = form }
                    for i = s, e do marks[i] = occ end
                end
                from = e + 1
            end
        end
    end
    local words, i, n, space = {}, 1, #plain, false
    while i <= n do
        if plain:sub(i, i) == " " then
            space, i = true, i + 1
        else
            local occ = marks[i]
            local j = i
            while j + 1 <= n and plain:sub(j + 1, j + 1) ~= " " and marks[j + 1] == occ do j = j + 1 end
            words[#words + 1] = { s = i, e = j, space = space, occ = occ }
            space, i = false, j + 1
        end
    end
    return words
end

-- Draws lines (chat texts) in a window over the chat frame's place, in the chat frame's font and width, word by
-- word, wrapping as chat wraps (the next lines indented). Returns the window and the names' places.
function Tests.ChatWindow(lines)
    local chat = DEFAULT_CHAT_FRAME
    local ku = UIScale()
    local cr = chat and Places.ScreenRect(chat) or { 0, 0, 430 * ku, 120 * ku }
    local kc = chat and chat.GetEffectiveScale and chat:GetEffectiveScale() or ku
    local file, size, flags
    if chat and chat.GetFont then file, size, flags = chat:GetFont() end
    if not file and ChatFontNormal then file, size, flags = ChatFontNormal:GetFont() end
    size = (size or 14) * kc / ku
    local font = { file or "Fonts\\ARIALN.TTF", size, flags }
    local win = Tests.chatWindow
    if not win then
        win = CreateFrame("Frame", nil, UIParent)
        win.bg = win:CreateTexture(nil, "BACKGROUND")
        win.bg:SetAllPoints(win)
        win.bg:SetColorTexture(0.03, 0.03, 0.04, 0.94)
        win.texts = {}
        Tests.chatWindow = win
    end
    win:SetFrameStrata("DIALOG")
    for _, fs in ipairs(win.texts) do fs:Hide() end
    local pad, width = 4, (cr[3] - cr[1]) / ku
    local inner = width - 2 * pad
    local space = Width(font, "a a") - Width(font, "aa")
    local indent = Width(font, "   ")
    local lineH = math.floor(size * 1.15 + 0.5)
    local roster = Tests.RosterNames()
    local placed, row, used = {}, 0, 0
    for _, text in ipairs(lines) do
        local chars, colours = Characters(text)
        local plain = table.concat(chars)
        local x = 0
        for _, w in ipairs(Words(plain, roster)) do
            local str = Piece(chars, colours, w.s, w.e)
            local ww = Width(font, plain:sub(w.s, w.e))
            local gap = (w.space and x > 0) and space or 0
            if x > 0 and x + gap + ww > inner then row, x, gap = row + 1, indent, 0 end
            used = used + 1
            local fs = win.texts[used]
            if not fs then fs = win:CreateFontString(nil, "OVERLAY"); win.texts[used] = fs; fs.allsetTestsName = true end
            fs:SetFont(font[1], font[2], font[3])
            fs:SetText(str)
            fs:ClearAllPoints()
            fs:SetPoint("TOPLEFT", win, "TOPLEFT", pad + x + gap, -(pad + row * lineH))
            fs:Show()
            if w.occ then placed[#placed + 1] = { occ = w.occ, row = row, x1 = x + gap, x2 = x + gap + ww } end
            x = x + gap + ww
        end
        row, x = row + 1, 0
    end
    local height = row * lineH + 2 * pad
    win:ClearAllPoints()
    win:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", cr[1] / ku, cr[2] / ku)
    win:SetSize(width, height)
    win:Show()
    -- one place per name and line: the parts of a name on one line together, a name wrapped over two lines as its
    -- first and its last part
    local names, byOcc = {}, {}
    local left, top = cr[1] / ku, cr[2] / ku + height
    for _, pl in ipairs(placed) do
        local key = tostring(pl.occ) .. ":" .. pl.row
        local e = byOcc[key]
        if e then e.x2 = pl.x2
        else
            e = { occ = pl.occ, row = pl.row, x1 = pl.x1, x2 = pl.x2 }
            byOcc[key] = e
            names[#names + 1] = e
        end
    end
    local out = {}
    for _, e in ipairs(names) do
        local rows = 0
        for _, o in ipairs(names) do if o.occ == e.occ then rows = rows + 1 end end
        local kind = rows == 1 and "whole" or "first"
        for _, o in ipairs(names) do if o.occ == e.occ and o.row < e.row then kind = "last" break end end
        if e.occ.form == e.occ.p.first then kind = "first" end      -- the first name alone
        local y = top - pad - e.row * lineH
        out[#out + 1] = { guid = e.occ.p.guid, role = e.occ.p.role, who = e.occ.form, kind = kind,
                          rect = { Round(left + pad + e.x1), Round(y - lineH), Round(left + pad + e.x2), Round(y) },
                          size = Round(size) }
    end
    return win, out
end

function Tests.HideChatWindow() if Tests.chatWindow then Tests.chatWindow:Hide() end end

-- AllSet's lines in the chat frame since line `from` (its own: "AllSet: ..."), newest last; nil when the game gives
-- no lines back
function Tests.AllSetLines(from)
    local chat = DEFAULT_CHAT_FRAME
    if not (chat and chat.GetNumMessages and chat.GetMessageInfo) then return nil end
    local out = {}
    for i = (from or 0) + 1, chat:GetNumMessages() do
        local text = chat:GetMessageInfo(i)
        if type(text) == "string" and not Text.Secret(text) and text:find("^|cffffcc00AllSet|r: ") then out[#out + 1] = text end
    end
    return out
end
function Tests.ChatCount()
    local chat = DEFAULT_CHAT_FRAME
    return chat and chat.GetNumMessages and chat:GetNumMessages() or 0
end
