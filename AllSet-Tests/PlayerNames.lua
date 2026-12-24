-- Layer: tools
-- Player names on the self test's screenshots (Holger, 8 Dec 2026, refine/deploy-unattended/task.md): the CurseForge
-- gallery cards are made from them, and no player's name may be readable on a card. The game's own names over players
-- and on nameplates are turned off while the run takes its screenshots and put back after (also after a /reload in
-- the middle of a run: the values are saved first). Every name AllSet-Tests can find drawn on a screen (a FontString
-- whose text holds a group member's name, or the game's shortened form of it) is saved with the screen, in UI units,
-- so the card script (scripts/curseforge_cards.py) covers it with an invented name; one it can't place is saved as
-- unplaced, and the card script makes no card of that screen.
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

local function Plain(v) return type(v) == "string" and v ~= "" and not Text.Secret(v) and v or nil end

-- The group: each member's GUID, name (and its forms, longest first) and role. The windows draw game.displayName,
-- "Thorlas Verringtan" on Forever, while game.name is the whisper name, "Thorlas-Verringtan" (UnitName gives the last
-- name as its second value): every form is tried, so the place covers the first and the last name, never the first
-- alone (291's gallery cards showed a last name the self test had missed, 12 Dec 2026).
function Tests.RosterNames()
    local out = {}
    for guid in Players.EachPlayer() do
        local whisper, shown = Plain(Players.Get(guid, "game.name")), Plain(Players.Get(guid, "game.displayName"))
        local name = shown or whisper
        if name then
            local forms, seen = {}, {}
            local function Add(f) if f and not seen[f] then seen[f], forms[#forms + 1] = true, f end end
            Add(shown); Add(whisper)
            Add(whisper and whisper:gsub("%-", " ", 1))        -- "Thorlas Verringtan" from "Thorlas-Verringtan"
            Add(whisper and whisper:match("^([^%-]+)%-"))      -- without a realm or a last name
            local first = name:match("^([^%s%-]+)[%s%-]")
            Add(first)                                         -- the first name alone (group frames may show only that)
            table.sort(forms, function(a, b) return #a > #b end)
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

-- The names in one FontString: its text holds a member's name, or is the game's shortened form of one ("Wren
-- Dusk...", or the whole name with IsTruncated). One line: the name's place from the text's widths in its own font;
-- more than one line: unplaced, unless the whole text is the name (also when the window or the game broke it over
-- lines): then the place is the whole FontString, every line of it.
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
    -- A name broken over lines by the window itself (Header.lua breaks a long name after its hyphen: "Maelwyn
    -- Silverbrook-" over "Featherstone"; 16 Dec 2026, the 315 deploy's party cards) is the whole text: placed whole
    local joined = plain:find("\n", 1, true) and plain:gsub("%-\n", "-"):gsub("\n", " ")
    for _, p in ipairs(roster) do
        local whole = joined and joined == p.name
        if whole then
            out[#out + 1] = Entry(p, r, (font[2] or 12) * k, "whole", p.name)
        end
        for _, form in ipairs(whole and {} or p.forms) do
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
                elseif multi and not shortened then
                    -- the game wrapped the name in its narrow column ("Maelwyn Silverbrook-" over "Featherstone"; 24 Dec
                    -- 2026, the 380 deploy's party cards showed the second line)
                    out[#out + 1] = Entry(p, r, line, "whole", form)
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
                    local kind = shortened and "short" or ((form == p.first and form ~= p.name) and "first" or "whole")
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

