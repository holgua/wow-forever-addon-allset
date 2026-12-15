-- Layer: tools
-- The self test's results window (Holger, 6 Dec 2026: "self test output should not be in the chat, but in a separate
-- short-lived window from which i can copy/paste the output directly"; variant B of the mockups): the counts, the Fails
-- and Skips on their own, then the whole run as one selected text to copy (Ctrl+C). Opened when a run ends, made empty
-- again when closed; the run itself is kept in AllSetTests (SelfTest.lua).
local _, ns = ...
local Tests = ns.Tests
local Places = AllSet.Places

local WIDTH, PAD, BOX_H, TITLE_H = 520, 14, 190, 30
-- The Fails and Skips scroll once they would take the window off the screen (Holger, 15 Dec 2026: 50 Fails made it
-- taller than the screen, its copy box out of reach): the window at most the screen's height less MARGIN, the list at
-- least LIST_MIN high; BAR_W the scroll bar's room on the list's right while it scrolls
local MARGIN, LIST_MIN, BAR_W = 40, 60, 24
local STATUS = { pass = "Pass", fail = "Fail", skip = "Skipped" }
local COLOUR = { pass = "|cff40ff40", fail = "|cffff4040", skip = "|cffaaaaaa" }

-- The run as text to paste: the counts, what it ran on, every result in order, how long each step took
function Tests.SelfTestText(saved)
    local c, h = saved.counts, saved.header or {}
    local lines = {
        ("AllSet self test: %d passed, %d failed, %d skipped"):format(c.pass, c.fail, c.skip),
        ("AllSet %s, client %s, %s, %s"):format(tostring(h.allset), tostring(h.client), tostring(h.locale),
            tostring(h.character)),
        ("UI scale %s, UI %s, screen %s, %s, %s"):format(tostring(h.uiScale), tostring(h.uiSize), tostring(h.screen),
            tostring(h.group), tostring(h.date)),
    }
    for _, r in ipairs(saved.results) do lines[#lines + 1] = STATUS[r.status] .. " " .. r.text end
    local times = {}
    for _, t in ipairs(saved.times or {}) do times[#times + 1] = ("%s %d ms"):format(t.step, t.ms) end
    if #times > 0 then lines[#lines + 1] = "Times: " .. table.concat(times, ", ") end
    if saved.sync and #saved.sync > 0 then         -- the sync report (SyncReport.lua), for a group that didn't sync
        lines[#lines + 1] = "Sync:"
        for _, l in ipairs(saved.sync) do lines[#lines + 1] = l end
    end
    if saved.character and #saved.character > 0 then   -- every player's values (CharacterFingerprint.lua), for the tests
        lines[#lines + 1] = "Character fingerprint:"
        for _, l in ipairs(saved.character) do lines[#lines + 1] = l end
    end
    return table.concat(lines, "\n")
end

local f
local function Make()
    f = CreateFrame("Frame", "AllSetSelfTestWindow", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(WIDTH, 300)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    if f.SetBackdrop then
        f:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
                        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 24,
                        insets = { left = 6, right = 6, top = 6, bottom = 6 } })
    end
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    Places.Mouse(f, { dragStart = function(self) self:StartMoving() end,
                  dragStop = function(self) self:StopMovingOrSizing() end,
                  does = "drag", name = function() return "the self test's window" end })
    tinsert(UISpecialFrames, "AllSetSelfTestWindow")     -- Esc closes it
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -12)
    f.title:SetJustifyH("LEFT")
    f.title:SetText("AllSet self test")
    f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    f.close:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    Places.Mouse(f.close, { click = function() f:Hide() end, does = "closes",
                        name = function() return "the self test's close button" end })
    f.counts = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.counts:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -TITLE_H - 4)
    f.counts:SetWidth(WIDTH - 2 * PAD)
    f.counts:SetJustifyH("LEFT")
    f.tags, f.items = {}, {}
    -- the Fails and Skips: a list that scrolls when the screen has no room for all of them
    f.list = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    f.list:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -TITLE_H - 26)
    Places.MouseScrollBar(f.list)
    f.listChild = CreateFrame("Frame", nil, f.list)
    f.listChild:SetSize(WIDTH - 2 * PAD, 1)
    f.list:SetScrollChild(f.listChild)
    -- the whole run, selected: a multi-line edit box in a scroll frame
    f.scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    f.scroll:SetSize(WIDTH - 2 * PAD - 24, BOX_H)
    Places.MouseScrollBar(f.scroll)
    f.box = CreateFrame("EditBox", nil, f.scroll)
    f.box:SetMultiLine(true)
    f.box:SetAutoFocus(false)
    f.box:SetFontObject("ChatFontNormal")
    f.box:SetWidth(WIDTH - 2 * PAD - 24)
    f.box:SetScript("OnEscapePressed", function() f:Hide() end)
    -- the text stays as the run left it: typing in it puts it back, selected
    f.box:SetScript("OnTextChanged", function(self, typed)
        if typed and f.text then self:SetText(f.text); self:HighlightText() end
    end)
    f.scroll:SetScrollChild(f.box)
    f.boxBg = f:CreateTexture(nil, "BACKGROUND")
    f.boxBg:SetColorTexture(0, 0, 0, 0.6)
    f.boxBg:SetPoint("TOPLEFT", f.scroll, "TOPLEFT", -4, 4)
    f.boxBg:SetPoint("BOTTOMRIGHT", f.scroll, "BOTTOMRIGHT", 4, -4)
    f.hint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.hint:SetJustifyH("LEFT")
    f.hint:SetText("Ctrl+C copies all · Esc closes")
    f:SetScript("OnHide", function()
        f.text = nil
        f.box:SetText("")
        f.box:ClearFocus()
    end)
    f:Hide()
end

local function Item(i)
    if not f.items[i] then
        f.tags[i] = f.listChild:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        f.tags[i]:SetWidth(56)
        f.tags[i]:SetJustifyH("LEFT")
        f.items[i] = f.listChild:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        f.items[i]:SetJustifyH("LEFT")
        f.items[i]:SetWordWrap(true)
    end
    return f.tags[i], f.items[i]
end

-- Opens the window on a finished run (AllSetTests' shape)
function Tests.ShowSelfTestResults(saved)
    if not f then Make() end
    local c = saved.counts
    f.counts:SetText(("%s%d passed|r, %s%d failed|r, %s%d skipped|r"):format(COLOUR.pass, c.pass, COLOUR.fail, c.fail,
        COLOUR.skip, c.skip))
    -- the room the list has: the screen's height less the margin and the rest of the window
    local top = TITLE_H + 26
    local room = math.max(LIST_MIN, (UIParent:GetHeight() or 768) - MARGIN - top - 8 - BOX_H - 36)
    local listH
    for pass = 1, 2 do                 -- again with the scroll bar's room taken when the list is taller than its room
        local w = WIDTH - 2 * PAD - (pass == 2 and BAR_W or 0)
        local y, n = 0, 0
        for _, r in ipairs(saved.results) do
            if r.status ~= "pass" then
                n = n + 1
                local tag, item = Item(n)
                item:SetWidth(w - 60)
                tag:SetText(COLOUR[r.status] .. STATUS[r.status] .. "|r")
                item:SetText(r.text)
                tag:ClearAllPoints(); tag:SetPoint("TOPLEFT", f.listChild, "TOPLEFT", 0, y)
                item:ClearAllPoints(); item:SetPoint("TOPLEFT", f.listChild, "TOPLEFT", 60, y)
                tag:Show(); item:Show()
                y = y - math.max(14, item:GetStringHeight()) - 4
            end
        end
        for i = n + 1, #f.items do f.tags[i]:Hide(); f.items[i]:Hide() end
        f.listChild:SetSize(w, math.max(1, -y))
        f.list:SetWidth(w)
        listH = math.min(-y, room)
        f.scrolls = -y > room
        if not f.scrolls then break end
    end
    f.list:SetHeight(math.max(1, listH))
    f.list.ScrollBar:SetShown(f.scrolls)
    f.list:SetVerticalScroll(0)
    local y = -top - listH - 8
    f.scroll:ClearAllPoints()
    f.scroll:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 4, y)
    f.hint:ClearAllPoints()
    f.hint:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, y - BOX_H - 10)
    f:SetHeight(-y + BOX_H + 36)
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)       -- on the screen whole, wherever it was dragged before
    f.text = Tests.SelfTestText(saved)
    f.box:SetText(f.text)
    f:Show()
    f.box:SetFocus()
    f.box:HighlightText()
end
