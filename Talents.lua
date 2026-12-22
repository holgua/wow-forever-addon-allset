-- Layer: game
-- AllSet: talents, read on this client and decoded on every other: the unspentTalentPoints row and the talents
-- row (the three trees as the game's talent window draws them, for TalentWindow.lua). Schema: Items.lua.
local _, ns = ...
local PR = ns.PR

-- Unspent talent points, from the game's talent system: "0", "2", or "unknown" when the game doesn't say.
-- WoW Forever has C_ClassTalents and C_Traits (checked in game on 2 Dec 2026: quantity is the unspent
-- points, maxQuantity is level - 9); it has no GetTalentTabInfo and no UnitCharacterPoints.
PR.TALENT_LEVEL = PR.SPEC.talentPoints.fromLevel        -- the first talent point comes at level 10 (maxQuantity is level - 9)
-- The active talent config: its ID, its info and C_Traits; info nil when the game doesn't say
local function ActiveConfig()
    local ct, tr = C_ClassTalents, C_Traits
    local config = ct and ct.GetActiveConfigID and ct.GetActiveConfigID()
    return config, config and tr and tr.GetConfigInfo and tr.GetConfigInfo(config), tr
end
local function ReadUnspentTalentPoints()
    local config, info, tr = ActiveConfig()
    if not (info and info.treeIDs and tr.GetTreeCurrencyInfo) then return "unknown-api" end
    local total, found, secret = 0, false, false
    for _, treeID in ipairs(info.treeIDs) do
        for _, c in ipairs(tr.GetTreeCurrencyInfo(config, treeID, false) or {}) do
            if PR.Secret(c.quantity) then secret = true
            elseif type(c.quantity) == "number" then total, found = total + c.quantity, true end
        end
    end
    if found then return tostring(total) end
    return secret and "unknown-secret" or "unknown"
end

-- The talent trees (Holger, 4 Dec 2026, his pick A: the game's talent window for any player), for the talent window
-- (TalentWindow.lua). WoW Forever keeps the three trees of a class in one trait tree (treeIDs has one ID): each tab is
-- a display group (C_Traits.GetGroupDisplayInfoByTreeID: groupID, displayName, icon, orderIndex), a talent belongs to
-- the tab whose groupID is among its node's groupIDs (from ForeverPlusPlus's notes on Forever's API, 4 Dec 2026). The
-- owner sends the layout with the ranks, so the checker never needs another class's tree from its own game:
-- tabs in the game's order separated by "/", each "<points>:<icon>:<tree ID>.<group ID>:<name>=" then its talents by
-- tier and column,
-- comma-separated, each "<tier><column><rank><max ranks>" (one base-36 digit each, from 0) then its spell ID in base 36,
-- then ">" and the tier and column of each talent its arrow points to: "5:135920:790.11650:Holy=015013cj,1035o6>21,...".
-- The tab's IDs (key 1, 8 Dec 2026; key g had only the name): every client names the tab in its own language from them
-- (Game.lua, PR.RefreshTalentNames), the owner's name only where its game doesn't say (a German player's "Heilig").
-- Tier and column come from the node's posX/posY (TalentSlots). An arrow only points down or across within a tab.
-- Points are the ranks added up (the number above the
-- tab in the game's window). The rank is activeRank (what is learned; currentRank also counts changes not applied).
-- "unknown-api" without the API.
local function TalentNumber(v) return type(v) == "number" and not PR.Secret(v) and v or nil end
-- The game places the talents freely at posX and posY and the tabs 4000 apart; positions closer than 300 share a column
-- (a tier), and the smallest distance between two of them is one column (one tier). The same arithmetic as GW2 UI's
-- talent window for Forever (Games/Forever/Character/talentsData.lua, read 4 Dec 2026), so a tab whose first column
-- is empty still starts at column 1.
PR.TALENT_TAB_SPACING, PR.TALENT_OVERLAP = 4000, 300
local function TalentSlots(values)
    table.sort(values)
    local slotOf, starts, last = {}, {}, nil
    for _, v in ipairs(values) do
        if not last or v - last > PR.TALENT_OVERLAP then starts[#starts + 1] = v end
        slotOf[v] = starts[#starts]
        last = v
    end
    local step
    for i = 2, #starts do
        local d = starts[i] - starts[i - 1]
        if not step or d < step then step = d end
    end
    return slotOf, starts[1] or 0, step or 1
end
local topTree, treesRead           -- the tree with the most points at the last read: 1 to 3, 0 without a point, nil unknown
local function ReadTalents()
    topTree, treesRead = nil, true
    local config, info, tr = ActiveConfig()
    if not (info and info.treeIDs and tr.GetGroupDisplayInfoByTreeID and tr.GetTreeNodes and tr.GetNodeInfo) then
        return "unknown-api"
    end
    local tabs, byGroup, nodes, xs, ys = {}, {}, {}, {}, {}
    for _, treeID in ipairs(info.treeIDs) do
        local groups = tr.GetGroupDisplayInfoByTreeID(treeID) or {}
        for _, g in ipairs(groups) do
            if type(g.groupID) == "number" and not byGroup[g.groupID] then
                local tab = { groupID = g.groupID, treeID = treeID, order = TalentNumber(g.orderIndex) or #tabs,
                              name = (type(g.displayName) == "string" and not PR.Secret(g.displayName)
                                      and g.displayName or ""):gsub("[/=,:]", " "),
                              icon = TalentNumber(g.icon), nodes = {}, points = 0 }
                tabs[#tabs + 1] = tab
                byGroup[g.groupID] = tab
            end
        end
        for _, nodeID in ipairs(tr.GetTreeNodes(treeID) or {}) do
            local n = tr.GetNodeInfo(config, nodeID)
            local tab
            for _, gid in ipairs(n and n.groupIDs or {}) do if byGroup[gid] then tab = byGroup[gid] end end
            local x, y, max = n and TalentNumber(n.posX), n and TalentNumber(n.posY), n and TalentNumber(n.maxRanks)
            if tab and x and y and max and max > 0 and n.isVisible ~= false and n.entryIDs and #n.entryIDs > 0 then
                local rank = TalentNumber(n.activeRank) or TalentNumber(n.currentRank) or 0
                local entry = n.entryIDs[1]
                local e = entry and tr.GetEntryInfo and tr.GetEntryInfo(config, entry)
                local d = e and e.definitionID and tr.GetDefinitionInfo and tr.GetDefinitionInfo(e.definitionID)
                local spell = d and TalentNumber(d.spellID) or 0
                local node = { id = nodeID, tab = tab, x = x, y = y, rank = rank, max = max, spell = spell,
                               edges = n.visibleEdges }
                nodes[#nodes + 1] = node
                tab.nodes[#tab.nodes + 1] = node
                tab.points = tab.points + rank
                xs[#xs + 1], ys[#ys + 1] = x, y
            end
        end
    end
    if #tabs == 0 then return "unknown" end
    table.sort(tabs, function(a, b) return a.order < b.order end)
    topTree = 0
    for i, tab in ipairs(tabs) do
        tab.index = i
        if tab.points > (tabs[topTree] and tabs[topTree].points or 0) then topTree = i end
    end
    local slotX, _, stepX = TalentSlots(xs)
    local slotY, minY, stepY = TalentSlots(ys)
    local originX = math.huge            -- the first column of every tab, each tab the spacing further right
    for _, node in ipairs(nodes) do
        originX = math.min(originX, slotX[node.x] - (node.tab.index - 1) * PR.TALENT_TAB_SPACING)
    end
    local byID = {}
    for _, node in ipairs(nodes) do
        local tabX = originX + (node.tab.index - 1) * PR.TALENT_TAB_SPACING
        node.col = math.max(0, math.min(35, math.floor((slotX[node.x] - tabX) / stepX + 0.5)))
        node.tier = math.max(0, math.min(35, math.floor((slotY[node.y] - minY) / stepY + 0.5)))
        byID[node.id] = node
    end
    local parts = {}
    for _, tab in ipairs(tabs) do
        table.sort(tab.nodes, function(a, b) if a.tier ~= b.tier then return a.tier < b.tier end return a.col < b.col end)
        local list = {}
        for _, node in ipairs(tab.nodes) do
            local s = PR.ToBase36(node.tier) .. PR.ToBase36(node.col) .. PR.ToBase36(math.min(35, node.rank))
                .. PR.ToBase36(math.min(35, node.max)) .. PR.ToBase36(node.spell)
            for _, edge in ipairs(type(node.edges) == "table" and node.edges or {}) do
                local to = byID[edge.targetNode]
                if to and to.tab == tab and to.tier >= node.tier then s = s .. ">" .. PR.ToBase36(to.tier) .. PR.ToBase36(to.col) end
            end
            list[#list + 1] = s
        end
        parts[#parts + 1] = tab.points .. ":" .. (tab.icon or "") .. ":" .. tab.treeID .. "." .. tab.groupID .. ":"
            .. tab.name .. "=" .. table.concat(list, ",")
    end
    return table.concat(parts, "/")
end
function PR.TopTree()
    if not treesRead then ReadTalents() end         -- a query heard before the talents row was first read
    return topTree
end
-- { known, trees = { { name (the owner's), treeID, groupID, points, icon (a file ID or nil), talents = { { tier, col,
-- rank, max, spellID (nil for none), arrows = { { tier, col } } } } } } }
local function DecodeTalents(value)
    if type(value) ~= "string" or value:match("^unknown") then return { known = false, trees = {} } end
    local out = { known = true, trees = {} }
    for part in value:gmatch("[^/]+") do
        local points, icon, treeID, groupID, name, list = part:match("^(%d+):(%d*):(%d+)%.(%d+):([^=]*)=(.*)$")
        if points then
            local tree = { name = name, treeID = tonumber(treeID), groupID = tonumber(groupID), points = tonumber(points),
                           icon = tonumber(icon), talents = {} }
            for t in list:gmatch("[^,]+") do
                local tier, col, rank, max, spell, rest = t:match("^(%w)(%w)(%w)(%w)(%w+)(.*)$")
                if tier then
                    local talent = { tier = tonumber(tier, 36), col = tonumber(col, 36), rank = tonumber(rank, 36),
                                     max = tonumber(max, 36), spellID = tonumber(spell, 36), arrows = {} }
                    if talent.spellID == 0 then talent.spellID = nil end
                    for at, ac in rest:gmatch(">(%w)(%w)") do
                        talent.arrows[#talent.arrows + 1] = { tier = tonumber(at, 36), col = tonumber(ac, 36) }
                    end
                    tree.talents[#tree.talents + 1] = talent
                end
            end
            out.trees[#out.trees + 1] = tree
        end
    end
    return out
end

-- The rows this file reads and decodes (PR.ITEMS, Items.lua)
PR.ReadUnspentTalentPoints, PR.ReadTalents, PR.DecodeTalents = ReadUnspentTalentPoints, ReadTalents, DecodeTalents
