-- Layer: presentation
-- AllSet: the AllSet window's side tabs (Holger, 20 Dec 2026, refine/dungeons-tab/brief.md and title-tabs/decisions.md
-- in the project files; the window mock-up https://claude.ai/artifact/TGSYW5NQZuPngX346Qyn85, D). One window titled
-- "AllSet" with Forever's side tabs on its right edge, as the character window has them: Party (AllSet's thumbs-up, the
-- party panel, PartyPanel.lua) and Dungeons (the gate, the Dungeons tab, DungeonPanel.lua). Each tab is its own frame
-- of the game's window template; a click on a side tab opens the other in the window's place (its top left kept) and
-- closes the one shown, and the new tab's content fades in (Motion.lua). The tab shown is lit (the game's selected art).
-- Forever's art (LargeSideTabButtonTemplate's atlases, CharacterTab.lua's PR.DressSideTab): 55 x 55, the icon filling
-- the tab under its mask; without the game's window template the classic 32 px tab. Esc, X, the minimap button's
-- right-click and `/allset dungeons` close the window, whichever tab shows. Display only: reads no player state.
local _, ns = ...
local PR = ns.PR
local Motion = PR.Motion

local MEDIA = "Interface\\AddOns\\AllSet\\Media\\"
PR.WINDOW_TABS = {
    { id = "party", name = "Details", icon = MEDIA .. "AllSet" },
    { id = "dungeons", name = "Dungeons", icon = MEDIA .. "Dungeons" },
}
local CENTER_X, CENTER_Y = 24, 61.5 -- the first tab's middle, right of and below the window's top right corner: Forever's
                                   -- art, centred on it, then starts under the middle of the window's border (4 further
                                   -- left it showed inside the window; Holger in game, 21 and 22 Dec 2026). The middle,
                                   -- so the tabs stay put whatever size the character window measured
local CLASSIC_X, CLASSIC_TOP = 2, 34 -- the classic tab's left edge and top
local GAP_CLASSIC = 14             -- between two classic tabs (their art reaches 11 above each)

local frames = { party = PR.partyPanel, dungeons = PR.dungeonPanel }
local show = { party = PR.ShowPartyPanel, dungeons = PR.ShowDungeonPanel }
local hide = { party = PR.HidePartyPanel, dungeons = PR.HideDungeonPanel }
-- What fades in when a tab opens from the other: the tab's content, not its frame or its tabs
local content = { party = { PR.partyPanel.body },
                  dungeons = { PR.dungeonPanel.header, PR.dungeonPanel.scroll, PR.dungeonPanel.side } }

-- The tab the window shows, or nil when it is closed
function PR.WindowTab()
    if frames.dungeons:IsShown() then return "dungeons" end
    if frames.party:IsShown() then return "party" end
    return nil
end

local function ApplyFade(list, a) for _, r in ipairs(list) do r:SetAlpha(a) end end

-- A window opened at a place of its own (a tab of the character window): moved left as far as its side tabs need to stay
-- on the screen, as wide as the party made it. Its top stays.
local function KeepTabsOnScreen(win, place)
    local screen, width = UIParent:GetWidth(), win:GetWidth()
    if not (screen and width) then return end
    local over = place.x + width + PR.WindowTabsReach(win) - screen
    if over <= 0 then return end
    win:ClearAllPoints()
    win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", math.max(0, math.floor(place.x - over)), place.y)
end

-- Opens the window on a tab: in the place of the tab shown (closed then), else as the tab opens by itself (anchor), or at
-- a place given (at: { x, y } of its top left, which a saved place of the window still beats)
function PR.ShowWindowTab(id, anchor, place)
    local cur = PR.WindowTab()
    if cur == id or not frames[id] then return end
    local at = place
    if cur then
        local left, top = frames[cur]:GetLeft(), frames[cur]:GetTop()
        if left and top and not PR.Secret(left) then at = { x = math.floor(left + 0.5), y = math.floor(top + 0.5) } end
        hide[cur]()
    end
    show[id](anchor, at)
    local win = frames[id]
    if place and not cur and not PR.Setting("partyPanelPos") then KeepTabsOnScreen(win, place) end
    Motion.To(win, "tab", "alpha", cur and 0 or 1, "snap", ApplyFade, content[id])
    Motion.To(win, "tab", "alpha", 1, "fade", ApplyFade, content[id])
end
-- The window closed (Esc, X, a toggle): whichever tab shows
function PR.HideWindow()
    local cur = PR.WindowTab()
    if cur then hide[cur]() end
end
-- `/allset dungeons` and the minimap button's right-click: the window closes while it shows that tab, else it opens on
-- it (from the other tab: in its place)
function PR.ToggleWindowTab(id, anchor, place)
    if PR.WindowTab() == id then hide[id]() else PR.ShowWindowTab(id, anchor, place) end
end
-- The minimap button's right-click: the window closes, whichever tab shows; closed, it opens on Party
function PR.ToggleWindow(anchor)
    if PR.WindowTab() then PR.HideWindow() else PR.ShowWindowTab("party", anchor) end
end

-- A window's side tabs, by tab id (read from outside AllSet only)
local made = {}
function PR.WindowTabButtons(win) return made[win] end

-- How far the tabs reach right of a window's edge (0 with none), so a window docked on that side clears them
function PR.WindowTabsReach(win)
    local reach = 0
    for _, b in pairs(made[win] or {}) do
        local w = b:GetWidth() or 0
        reach = math.max(reach, b.modern and CENTER_X + w / 2 or CLASSIC_X + w)
    end
    return reach
end

local function Light(b, on)
    b:SetChecked(on)
    if b.modern then b.selected:SetShown(on) end
end

-- Placed like the game's side tabs: Forever's size and the gap between its tabs (`PR.ForeverTabMetrics`: what the
-- character window measured, else what was measured on 22 Dec 2026), again each time the window shows
local function PlaceTabs(win)
    local m = PR.ForeverTabMetrics()
    for _, b in pairs(made[win] or {}) do
        local x, top, h
        if b.modern then
            b:SetSize(m.w, m.h)
            x, top, h = CENTER_X - m.w / 2, CENTER_Y - m.h / 2, m.h + m.gap
        else
            x, top, h = CLASSIC_X, CLASSIC_TOP, b:GetHeight() + GAP_CLASSIC
        end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", win, "TOPRIGHT", x, -(top + (b.index - 1) * h))
    end
    win.tabsW = PR.WindowTabsReach(win)     -- the bag and talent windows and the hovers beside the window clear its tabs
end

function PR.PlaceWindowTabs()
    for win in pairs(made) do PlaceTabs(win) end
end

local function MakeTabs(win, own)
    local tabs = {}
    made[win] = tabs
    for i, spec in ipairs(PR.WINDOW_TABS) do
        local b = CreateFrame("CheckButton", nil, win)
        b:SetFrameLevel(win:GetFrameLevel() + 10)
        b:RegisterForClicks("LeftButtonUp")
        b.tabId = spec.id
        if win.window then PR.DressSideTab(b, spec.icon) else PR.DressSideTabClassic(b, spec.icon) end
        b.index = i
        Light(b, spec.id == own)
        PR.Mouse(b, {
            click = function(self)
                PR.ShowWindowTab(self.tabId)
                -- the game checks a button at the click: each window lights only its own tab, whichever opens (until
                -- 334-alpha the tab clicked stayed lit on the window it closed)
                Light(self, self.tabId == own)
            end,
            enter = function(self)
                local T = PR.HoverTip()
                PR.HideTips()
                T:SetOwner(self, "ANCHOR_RIGHT")
                PR.Hover(T, PR.HoverNew(spec.name):Tab())
                PR.HoverShow(T)
            end,
            leave = function() PR.HideTips() end,
            -- the mouse list names one kind of place, whichever tab
            does = "opens", name = function() return "AllSet window side tab" end })
        tabs[spec.id] = b
    end
    PlaceTabs(win)
    win:HookScript("OnShow", PlaceTabs)
end
MakeTabs(frames.party, "party")
MakeTabs(frames.dungeons, "dungeons")
