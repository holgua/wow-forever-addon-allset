-- AllSet: the changelog window, /allset changelog (Holger's pick B, 6 Dec 2026; the debug panel's Changelog tab until
-- then): every version's changes on one page, newest first, nothing to open; a version whose only line is "No change
-- for players." is left out. Each version is a header plate, each change a paragraph, its headline in white, the rest
-- in grey. From PR.CHANGELOG (Changelog.lua, written from CHANGELOG.md with every release). One column; it scrolls.
-- Agreed exception to "no versions" (Holger, 6 Dec 2026): a changelog is by version.
local _, ns = ...
local PR = ns.PR

local NO_CHANGE = "No change for players."
local pool = PR.ModelPool()
local L, Grp, Reuse = pool.L, pool.Grp, pool.Reuse

-- The texts are made once, so a redraw makes no new strings
local changeTexts = {}
local function ChangeText(head, text)
    local key = head .. "\n" .. text
    local t = changeTexts[key]
    if not t then
        if head ~= "" then t = "|cffffffff" .. head .. "|r |cffc8c8c8" .. text .. "|r"
        else t = "|cffc8c8c8" .. text .. "|r" end
        changeTexts[key] = t
    end
    return t
end

-- Whether a version changed anything for players
function PR.ChangelogShows(v)
    local items = v[2]
    return not (#items == 1 and items[1][1] == "" and items[1][2] == NO_CHANGE)
end

-- The model: one group per version that changed something for players, newest first; "None" without a changelog
local model = { groups = {}, name = "AllSet Changelog" }
function PR.ChangelogModel()
    Reuse()
    local g, n = model.groups, 0
    for _, v in ipairs(PR.CHANGELOG or {}) do
        if PR.ChangelogShows(v) then
            local rows = L()
            for _, c in ipairs(v[2]) do pool.Para(rows, ChangeText(c[1], c[2])) end
            n = n + 1
            g[n] = Grp(v[1], rows)
        end
    end
    if n == 0 then n = 1; g[1] = pool.One("Changelog", "Changelog", "None") end
    for i = #g, n + 1, -1 do g[i] = nil end
    return model
end

local f = PR.NewTreePanel({ frameName = "AllSetChangelog", headline = "", posKey = "changelogPos", plates = true,
                            maxColumns = 1, keyW = 170, valueW = 262,
                            model = function() return PR.ChangelogModel() end,
                            stamp = function() return PR.CHANGELOG end })
PR.changelogWindow = f

-- /allset changelog: opens in the middle until dragged; again closes it
function PR.ShowChangelog()
    if f:IsShown() then return f:Hide() end
    f:ShowFor("changelog")
end
function PR.HideChangelog() f:Hide() end
