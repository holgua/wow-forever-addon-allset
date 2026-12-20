-- Layer: tools
-- "Lit" on the dungeon panel (Holger in game, 20 Dec 2026: "add a debug button onto the panel that drops the dimming
-- so that i can see how the dungeon tiles look like when fully lit"): a tester's button in the title bar's left corner,
-- only with AllSet-Tests installed; a click turns the dimming off and on again for this session (AllSet.Windows
-- SetDungeonLit). Players never see it: AllSet itself has no debug control (CLAUDE.md, "There is no debug panel").
local _, ns = ...
local Tests = ns.Tests
local Windows, Places = AllSet.Windows, AllSet.Places

local panel = Windows.dungeonPanel
if panel then
    local b = CreateFrame("Button", nil, panel.titleLayer or panel, "UIPanelButtonTemplate")
    b:SetSize(64, 18)
    b:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -2)
    local function Label() b:SetText(Windows.DungeonLit() and "Lit: on" or "Lit: off") end
    Label()
    Places.Mouse(b, { does = "toggle", tip = function() return false end, state = function() return Windows.DungeonLit() end,
                      name = function() return "the dungeon panel's Lit button" end,
                      click = function()
                          Windows.SetDungeonLit(not Windows.DungeonLit())
                          Label()
                      end })
    Tests.dungeonLitButton = b
end
