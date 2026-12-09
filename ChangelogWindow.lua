-- Layer: presentation
-- AllSet: the changelog window, /allset changelog (Holger, 6 Dec 2026: changes rolled up by stage, only the newest
-- open, easier to read, on the game's own tree list; layout A of three, the Statistics tab's headers of three game
-- lists; mockups in the project files, ui-mockup/changelog-stages/). From PR.CHANGELOG (Changelog.lua, written from
-- CHANGELOG.md with every release).
--
-- Stages (two since 8 Dec 2026, Holger: the beta stage was dropped): a stable version holds every alpha since the
-- stable version before it. The alphas after the newest stable version are one stage of their own, "Since 155" with
-- "156 to 162-alpha" beside it. Newest stage first; only it is open when the window opens.
-- Each stage is a header of the game's Statistics tab (StatisticsHeaderTemplate: a wide bar, the name in gold, plus or
-- minus on the right) with "6 changes" beside the sign; each change a gold diamond, its headline in white, its text
-- in grey below. A line without a headline joins the change above it when that one has a headline. "No change for
-- players." and "The same as 162-alpha, now as a stable version." are left out. The list is the game's ScrollBox tree list
-- (CreateScrollBoxListTreeListView, CreateTreeDataProvider) with its MinimalScrollBar, shown only when it scrolls.
-- A stable version with a summary (summaries/<version>.md, Holger, 9 Dec 2026: variant 2 of three, mockups in the project
-- files, refine/changelog-summary/) opens its stage with the summary's lines, drawn as changes, then the "Every change"
-- line: gold, a thin rule above it, the count and the plus or minus on its right, always closed when the window opens;
-- a click opens the stage's changes right under it. Such a stage's header shows no count: the count sits on the line
-- next to the list it counts.
-- Agreed exception to "no versions" (Holger, 6 Dec 2026): a changelog is by version.
local _, ns = ...
local PR = ns.PR

local NO_CHANGE = "No change for players."
local HEADER = "StatisticsHeaderTemplate"

-- A version's phase from its name: "162-alpha" alpha, "150" or "0.1" stable
function PR.ChangelogPhase(v)
    return v:match("%-(%a+)$") or "stable"
end
local function Number(v) return (v:gsub("%-%a+$", "")) end

-- A line that says nothing on its own once versions are rolled up
local function Empty(head, text)
    return head == "" and (text == NO_CHANGE or text:match("^The same as %S+, now as an? [%a ]+%.$") ~= nil)
end

-- The stages of a changelog (newest version first, as PR.CHANGELOG), newest first: { name, range (or nil), changes =
-- { { head, texts = { text, ... } } }, summary (or nil) = { { head, texts = { text } } } }: the summary of the stable
-- version that closes the stage; a stage without a change is left out
function PR.ChangelogStages(log)
    local stages, pending, last = {}, {}, nil
    for i = #(log or {}), 1, -1 do
        local v = log[i]
        pending[#pending + 1] = v
        if PR.ChangelogPhase(v[1]) ~= "alpha" then     -- a stable version closes its stage
            stages[#stages + 1] = { name = v[1], versions = pending, summary = v.summary }
            pending, last = {}, v[1]
        end
    end
    if #pending > 0 then
        local a, b = pending[1][1], pending[#pending][1]
        local range = a == b and a or ("%s to %s"):format(Number(a), b)
        stages[#stages + 1] = { name = last and ("Since " .. last) or range, range = last and range or nil,
                                versions = pending }
    end
    local out = {}
    for k = #stages, 1, -1 do
        local s = stages[k]
        local changes = {}
        for j = #s.versions, 1, -1 do               -- newest version first
            local prev
            for _, c in ipairs(s.versions[j][2]) do
                local head, text = c[1], c[2]
                if not Empty(head, text) then
                    if head == "" and prev and prev.head ~= "" then
                        prev.texts[#prev.texts + 1] = text
                    else
                        prev = { head = head, texts = { text } }
                        changes[#changes + 1] = prev
                    end
                end
            end
        end
        local summary
        if s.summary and #s.summary > 0 then
            summary = {}
            for _, c in ipairs(s.summary) do summary[#summary + 1] = { head = c[1], texts = { c[2] } } end
        end
        if #changes > 0 then out[#out + 1] = { name = s.name, range = s.range, changes = changes, summary = summary } end
    end
    return out
end

-- The window: AllSet's dark frame, the title in gold, the game's tree list below it
local WIDTH, PAD, TOP = 486, 12, 40
local BAR_ROOM = 14                     -- right of the list: the scroll bar, 8 wide, 5 from the list
local BOX_W = WIDTH - 2 * PAD - BAR_ROOM
local TEXT_X = 26                       -- a change's text, right of its diamond
local TEXT_W = BOX_W - TEXT_X - 6
local HEAD_H = 26                       -- the template's height
local EVERY_H = 24                      -- the "Every change" line
local SPACING = 3                       -- between the list's rows, as the Statistics tab
local GREY = { 0.78, 0.78, 0.78 }

local f = CreateFrame("Frame", "AllSetChangelog", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
PR.changelogWindow = f
f:SetSize(WIDTH, 600)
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
tinsert(UISpecialFrames, "AllSetChangelog")     -- Esc closes it
-- Dragged by its title or background; where it was left is saved (its top left corner) and it opens there from then on
f:SetMovable(true)
f:RegisterForDrag("LeftButton")
PR.Mouse(f, { dragStart = function(self) self:StartMoving() end, dragStop = function(self)
    self:StopMovingOrSizing()
    local left, top = self:GetLeft(), self:GetTop()
    if not (left and top) then return end
    local x, y = math.floor(left + 0.5), math.floor(top + 0.5)
    PR.SetSetting("changelogPos", { x = x, y = y })
    self:ClearAllPoints()
    self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
end, does = "drag", name = function() return "the window" end })
f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
f.title:SetPoint("TOPLEFT", PAD, -PAD - 4)
f.title:SetText("AllSet Changelog")
f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
f.close:SetPoint("TOPRIGHT", 2, 2)
PR.MouseListed(f.close, { does = "closes", name = function() return "the close button" end })

-- Without a changelog: None, where the stages would be
f.none = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
f.none:SetPoint("TOPLEFT", PAD + 10, -TOP - 4)
f.none:SetText("None")
f.none:Hide()

-- A hidden font string of each kind, for a change's height before the game lays the list out
local measure = {}
local function Measure(font, text)
    local fs = measure[font]
    if not fs then
        fs = f:CreateFontString(nil, "OVERLAY", font)
        fs:SetWidth(TEXT_W)
        fs:SetWordWrap(true)
        if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(false) end
        fs:Hide()
        measure[font] = fs
    end
    fs:SetText(text)
    local h = math.ceil(fs:GetStringHeight() or 12)
    fs:SetText("")
    return h
end

-- A stage's header: the game's, as the Statistics tab draws it; its own plain bar when the game has no such template
local hasTemplate = C_XMLUtil and C_XMLUtil.GetTemplateInfo and C_XMLUtil.GetTemplateInfo(HEADER) ~= nil
f.gameHeader = hasTemplate                      -- the game's header, not the plain one (read through the interface)
local function OwnIcon(b)
    local closed = b.treeNode:IsCollapsed()
    if hasTemplate or (C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("common-button-list-plus")) then
        b.StateIcon:SetAtlas(closed and "common-button-list-plus" or "common-button-list-minus", true)
    else
        b.StateIcon:SetTexture(closed and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
        b.StateIcon:SetSize(16, 16)
    end
end
local function OwnHeader(b)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.bg:SetColorTexture(0.17, 0.15, 0.12, 0.95)
    b.StateIcon = b:CreateTexture(nil, "BORDER")
    b.StateIcon:SetPoint("RIGHT", -8, -1)
    b.Name = b:CreateFontString(nil, "OVERLAY", "GameFontNormalLeft")
    b.Name:SetPoint("LEFT", 10, 0)
    b.Initialize = function(self, node)
        self.treeNode = node
        self.Name:SetText(node:GetData().name)
        OwnIcon(self)
    end
    b:SetScript("OnClick", function(self)
        self.treeNode:ToggleCollapsed(TreeDataProviderConstants.RetainChildCollapse,
                                      TreeDataProviderConstants.DoInvalidation)
        OwnIcon(self)
    end)
end
-- The sweep leaves its click alone: opening or closing a stage lays the list out again, and the game may hand this
-- button to another stage on the way; tests/areas/changelog.py clicks them
local HEADER_SPEC = { does = "press",
                      tip = function(b) return b.Name.IsTruncated ~= nil and b.Name:IsTruncated() end,
                      name = function(b) return PR.PlainText(b.Name:GetText() or "") .. " header" end }
local function InitHeader(b, node)
    if not b.allsetCount then
        if not hasTemplate then OwnHeader(b) end
        b.allsetCount = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.allsetCount:SetPoint("RIGHT", b.StateIcon, "LEFT", -8, 0)
        b.allsetCount:SetTextColor(GREY[1], GREY[2], GREY[3])
        PR.MouseListed(b, HEADER_SPEC)
    end
    b:Initialize(node)
    local d = node:GetData()
    if d.range then b.Name:SetText(("%s  |cffc8c8c8%s|r"):format(d.name, d.range)) end
    b.allsetCount:SetText(d.count)
end

-- The "Every change" line under a summary: gold, a thin rule above it, the count and the plus or minus on its right.
-- A CheckButton, not a Button: the list pools its frames by type, and a stage header without the game's template is a
-- Button
local EVERY_SPEC = { does = "press", name = function() return "Every change line" end }
local function InitEvery(b, node)
    if not b.allsetEvery then
        b.allsetEvery = true
        b.rule = b:CreateTexture(nil, "ARTWORK")
        b.rule:SetPoint("TOPLEFT", b, "TOPLEFT", TEXT_X - 16, -1)
        b.rule:SetPoint("TOPRIGHT", b, "TOPRIGHT", -4, -1)
        b.rule:SetHeight(1)
        b.rule:SetColorTexture(0.62, 0.52, 0.30, 0.7)
        b.StateIcon = b:CreateTexture(nil, "ARTWORK")
        b.StateIcon:SetPoint("RIGHT", b, "RIGHT", -8, 0)
        b.Name = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        b.Name:SetPoint("LEFT", b, "LEFT", TEXT_X, 0)
        b.Name:SetText("Every change")
        b.allsetEveryCount = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.allsetEveryCount:SetPoint("RIGHT", b.StateIcon, "LEFT", -8, 0)
        b.allsetEveryCount:SetTextColor(GREY[1], GREY[2], GREY[3])
        b:SetScript("OnClick", function(self)
            self.treeNode:ToggleCollapsed(TreeDataProviderConstants.RetainChildCollapse,
                                          TreeDataProviderConstants.DoInvalidation)
            OwnIcon(self)
        end)
        PR.MouseListed(b, EVERY_SPEC)
    end
    b.treeNode, b.allsetNode = node, node
    b.allsetEveryCount:SetText(node:GetData().count)
    OwnIcon(b)
    b.StateIcon:SetSize(14, 14)                 -- as the header's
end

-- A change: the diamond, the headline in white, the text in grey below
local function InitChange(row, node)
    local d = node:GetData()
    row.allsetNode = node                       -- which change this row shows (read through the interface)
    if not row.allsetHead then
        row.diamond = row:CreateTexture(nil, "ARTWORK")
        row.diamond:SetSize(6, 6)
        row.diamond:SetColorTexture(1, 0.82, 0)
        if row.diamond.SetRotation then row.diamond:SetRotation(math.pi / 4) end
        row.allsetHead = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.allsetText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        for _, fs in ipairs({ row.allsetHead, row.allsetText }) do
            fs:SetWidth(TEXT_W)
            fs:SetJustifyH("LEFT")
            fs:SetJustifyV("TOP")
            fs:SetWordWrap(true)
            if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(false) end
            fs.prose = true                 -- prose: the rules for values don't apply to it
        end
        row.allsetText:SetTextColor(GREY[1], GREY[2], GREY[3])
    end
    local head, text = row.allsetHead, row.allsetText
    head:ClearAllPoints(); text:ClearAllPoints(); row.diamond:ClearAllPoints()
    head:SetPoint("TOPLEFT", row, "TOPLEFT", TEXT_X, -6)
    head:SetText(d.head)
    head:SetShown(d.head ~= "")
    if d.head ~= "" then text:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -2)
    else text:SetPoint("TOPLEFT", row, "TOPLEFT", TEXT_X, -6) end
    text:SetText(d.text)
    row.diamond:SetPoint("CENTER", row, "TOPLEFT", TEXT_X - 10, -12)
end

local box = CreateFrame("Frame", nil, f, "WowScrollBoxList")
local bar = CreateFrame("EventFrame", nil, f, "MinimalScrollBar")
f.ScrollBox, f.ScrollBar = box, bar
box:SetPoint("TOPLEFT", PAD, -TOP)
bar:SetPoint("TOPLEFT", box, "TOPRIGHT", 5, -2)
bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 5, 4)
local view = CreateScrollBoxListTreeListView(0, 0, 4, 0, 0, SPACING)
view:SetElementFactory(function(factory, node)
    local d = node:GetData()
    if d.stage then factory(hasTemplate and HEADER or "Button", InitHeader)
    elseif d.every then factory("CheckButton", InitEvery)
    else factory("Frame", InitChange) end
end)
view:SetElementExtentCalculator(function(_, node)
    local d = node:GetData()
    return d.stage and HEAD_H or d.every and EVERY_H or d.h
end)
ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)
if bar.SetHideIfUnscrollable then bar:SetHideIfUnscrollable(true) end
PR.MouseScrollBox(box, bar)

-- The stages as the list's data, worked out again only when the changelog changes
local built, stages
local function Fit(c)
    c.text = table.concat(c.texts, "\n")
    c.h = 6 + (c.head ~= "" and Measure("GameFontHighlight", c.head) + 2 or 0) + Measure("GameFontHighlightSmall", c.text) + 6
end
local function Stages()
    if built ~= PR.CHANGELOG then
        built, stages = PR.CHANGELOG, PR.ChangelogStages(PR.CHANGELOG)
        for _, s in ipairs(stages) do
            s.count = #s.changes == 1 and "1 change" or (#s.changes .. " changes")
            for _, c in ipairs(s.changes) do Fit(c) end
            for _, c in ipairs(s.summary or {}) do Fit(c) end
        end
    end
    return stages
end

-- A new list every time the window opens: the newest stage open, the others closed. The window is as tall as that
-- list, at most 640 and the screen's height less 80; a stage opened later scrolls
function PR.RefreshChangelog()
    local list = Stages()
    local want = 4
    for i, s in ipairs(list) do
        want = want + HEAD_H + (i > 1 and SPACING or 0)
        if i == 1 and s.summary then
            for _, c in ipairs(s.summary) do want = want + SPACING + c.h end
            want = want + SPACING + EVERY_H
        elseif i == 1 then
            for _, c in ipairs(s.changes) do want = want + SPACING + c.h end
        end
    end
    local screenH = UIParent:GetHeight() or 0
    local h = math.max(120, math.min(TOP + want + PAD, 640, screenH > 300 and screenH - 80 or 640))
    f:SetHeight(h)
    box:SetSize(BOX_W, h - TOP - PAD)
    local dp = CreateTreeDataProvider()
    for i, s in ipairs(list) do
        local node = dp:Insert({ stage = true, name = s.name, range = s.range, count = s.summary and "" or s.count })
        local under = node
        if s.summary then
            for _, c in ipairs(s.summary) do node:Insert({ head = c.head, text = c.text, h = c.h }) end
            under = node:Insert({ every = true, count = s.count })
            under:SetCollapsed(true)
        end
        for _, c in ipairs(s.changes) do under:Insert({ head = c.head, text = c.text, h = c.h }) end
        if i > 1 then node:SetCollapsed(true) end
    end
    box:SetDataProvider(dp)
    f.none:SetShown(#list == 0)
end

-- /allset changelog: opens in the middle until dragged; again closes it
function PR.ShowChangelog()
    if f:IsShown() then return f:Hide() end
    f:ClearAllPoints()
    local pos = PR.Setting("changelogPos")
    if pos then f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.x, pos.y) else f:SetPoint("CENTER") end
    f:Show()
    PR.RefreshChangelog()
end
function PR.HideChangelog() f:Hide() end
