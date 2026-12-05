-- AllSet: the one place that defines what players send.
--
-- Each item is one row about a player in the group table: its value and a fingerprint of that value.
-- A player's AllSet reads its own rows from its own client and is the only one that writes them.
-- Every other client keeps the fingerprints it hears and asks for a row only when it shows something
-- (Cache.lua). If something isn't in this table, AllSet doesn't send it.
--   name    the row's name in the cache, the rules and the panels
--   key     the row's name on the wire, one letter (protocol 3, Holger, 4 Dec 2026): never reused for another item, a
--           new format of an item gets a new key
--   what    what the row holds, in words
--   read    function() -> the encoded value, read on this client only
--   decode  function(value) -> what the rules and the panel use
--   inline  true: the value is so short that it travels in place of a fingerprint (queries, hellos and
--           F messages carry "key=value"), so it is never asked for. Only letters, digits, "_" and "-",
--           at most 8 characters; an unknown value travels short ("?s", PR.WireValue)
--   frequent true: the value changes all the time (bags with every loot, equipment with every death and
--           gear change). Read again right before every answer and check, announced in an F message at
--           most every 30 s (Core.lua), and a change writes no chat line (Cache.lua)
--   onDemand true: only the details panel's tooltips and the bag window use it (Holger, 3 and 4 Dec 2026). Its
--           fingerprint travels like any other, but a client asks for the row only while the mouse is on a bar that
--           shows it, or while the bag window shows it (PR.AskOnDemand), never in a check: a raid of 40 would otherwise
--           send twice as much while playing
local _, ns = ...
local PR = ns.PR

local function API(name) return (C_AddOns and C_AddOns[name]) or _G[name] end

-- Every installed add-on as "folder:letter", in the game's order: "BugSack:L,Details:O,Questie:V".
-- Letters as PR.ADDON_STATES (L loaded, O disabled, V out of date, D/B dependency missing/disabled,
-- E can't load). Folder names with "," ":" or ";" are left out: they can't be told apart on the wire.
-- After the letter, how the add-on is grouped (Holger, 4 Dec 2026: the details panel lists each add-on once, Questie,
-- not its libraries and modules), worked out here because only this client can read its add-ons' TOC files:
--   ">3"     a module: part of the 3rd add-on in the row (its group's main add-on)
--   "!"      a library: never listed
--   a main add-on: "=version" when its TOC has a Version (Holger, 4 Dec 2026: shown when hovering the list), then
--            ":Title" when its title (colour codes and textures taken out) isn't its folder name
-- AllSet's own version isn't here: every answer and hello carries it (allset.version).
-- e.g. "DBM-Core:L=10.2.21:Deadly Boss Mods,DBM-StatusBarTimers:L>2,Ace3:L!,Questie:L=9.5.1". The versions travel
-- here, not in a row of their own fetched on hover: they change only with a reload, as the row does, and a row of
-- their own would add a fingerprint to every answer and hello.

-- A title or version as plain text: no colour codes, textures or atlases, no "," or ";" (nor ":" in a version),
-- single spaces; nil when nothing is left
function PR.PlainAddOnText(s, version)
    if type(s) ~= "string" then return nil end
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|A.-|a", "")
    s = s:gsub(version and "[|,;:]" or "[|,;]", " "):gsub("%s+", " "):match("^%s*(.-)%s*$")
    return s ~= "" and s or nil
end

-- A library: a folder named Lib..., !Lib... (LibStub, Lib-1.0; not Liberty) or Ace3, or one whose TOC files it under libraries (X-Category)
function PR.IsLibraryAddOn(folder, category)
    if folder:match("^!*[Ll]ib[%u%d%-_%.]") or folder:lower() == "ace3" then return true end
    return type(category) == "string" and category:lower():match("^lib") ~= nil
end

-- A version written into a title (Questie's "Questie v12.17.1", Holger's screenshot, 4 Dec 2026): the title without
-- it and the version, or the title and nil. A version at the end: "v12.17.1", "1.2.3", "(1.2)", "[v2]", after a
-- space or " - "; a number without a dot or a "v" ("Plus 2") isn't one.
function PR.SplitTitleVersion(title)
    if type(title) ~= "string" then return title, nil end
    local head, v = title:match("^(.-)%s*[%(%[]%s*([vV]?%d[%w%.%-]*)%s*[%)%]]$")
    if not (head and v and (v:find("%.") or v:find("^[vV]"))) then
        head, v = title:match("^(.-)%s+%-?%s*([vV]%d[%w%.%-]*)$")
        if not head then head, v = title:match("^(.-)%s+%-?%s*(%d+%.%d[%w%.%-]*)$") end
    end
    head = head and head:gsub("%s*%-$", "")
    if not head or head == "" then return title, nil end
    return head, v
end

-- The name the details panel lists an add-on by (Holger's pick C, 4 Dec 2026: short names; the tooltip has the full
-- title): the tag a title starts with ("<DBM> Deadly Boss Mods": DBM), the part before a colon ("PRR: Professions
-- Recipes Reagents": PRR), the folder name when the title only adds words to it ("Details! Damage Meter", folder
-- Details: Details, spelled as in the title), otherwise the title
function PR.AddOnShortName(title, folder)
    if type(title) ~= "string" or title == "" then return folder end
    local tag = title:match("^[<%[%(]%s*([^>%]%)]-)%s*[>%]%)]")
    if tag and tag:find("%w") then return tag end
    local before = title:match("^(.-):")
    if before and before:find("%w") then return (before:gsub("%s+$", "")) end
    local want = type(folder) == "string" and folder:lower():gsub("[^%w]", "") or ""
    local have = title:lower():gsub("[^%w]", "")
    if want ~= "" and #have > #want and have:sub(1, #want) == want then
        local n, i = 0, 0
        while n < #want do i = i + 1; if title:sub(i, i):find("%w") then n = n + 1 end end
        return title:sub(1, i)
    end
    return title
end

-- The add-on an add-on is part of by its name: the longest other folder name it starts with, followed by "_", "-",
-- "." (Bagnon_Config, DBM-Party) or a capital letter or digit (QuestieDB, MacroManagerData, Holger's screenshot,
-- 4 Dec 2026; not Pawnshop); libraries never. The entry number, or nil.
local function NameParent(list, n)
    local folder, best, parent = list[n].folder, 0, nil
    local f = folder:lower()
    for j, b in ipairs(list) do
        local g = b.folder:lower()
        if j ~= n and not b.lib and #g > best and #g < #f and f:sub(1, #g) == g
           and folder:sub(#g + 1, #g + 1):match("[_%-%.%u%d]") then
            parent, best = j, #g
        end
    end
    return parent
end

-- Follows each entry's parent up to the main add-on; a circle of add-ons requiring each other stops
local function ToMainAddOn(list)
    for _, a in ipairs(list) do
        local root, steps = a.parent, 0
        while root and list[root].parent and steps < #list do root, steps = list[root].parent, steps + 1 end
        if root and (list[root].parent == nil) then a.parent = root
        elseif root then a.parent = nil end
    end
end

-- This client's add-ons, grouped: { { folder, letter, index (the game's), lib, parent (an entry number) }, ... },
-- parent being the group's main add-on. A module is an add-on that requires another installed add-on that isn't a
-- library (RequiredDeps, the first one), or else one whose folder name starts with another's (NameParent); followed
-- up to the main add-on.
local function AddOnGroups()
    local num, getInfo = API("GetNumAddOns"), API("GetAddOnInfo")
    if not (num and getInfo) then return {} end
    local getMeta, getDeps = API("GetAddOnMetadata"), API("GetAddOnDependencies")
    local list, byName = {}, {}
    for i = 1, num() do
        local folder = getInfo(i)
        if type(folder) == "string" and folder ~= "" and not folder:find("[,:;]") then
            local category = getMeta and getMeta(i, "X-Category")
            list[#list + 1] = { folder = folder, letter = PR.AddOnState(folder), index = i,
                                lib = PR.IsLibraryAddOn(folder, category) }
            byName[folder:lower()] = #list
        end
    end
    for n, a in ipairs(list) do
        local deps = getDeps and { getDeps(a.index) } or {}
        for _, dep in ipairs(deps) do
            local j = type(dep) == "string" and byName[dep:lower()]
            if j and j ~= n and not list[j].lib then a.parent = j; break end
        end
        if not a.parent then a.parent = NameParent(list, n) end
    end
    ToMainAddOn(list)
    return list
end
PR.AddOnGroups = AddOnGroups

local function ReadAddOns()
    local getMeta, getInfo = API("GetAddOnMetadata"), API("GetAddOnInfo")
    local parts = {}
    for _, a in ipairs(AddOnGroups()) do
        local s = a.folder .. ":" .. a.letter
        if a.parent then s = s .. ">" .. a.parent
        elseif a.lib then s = s .. "!"
        else
            -- AllSet's own version travels in every answer and hello already (allset.version)
            local version = a.folder ~= "AllSet" and getMeta and PR.PlainAddOnText(getMeta(a.index, "Version"), true)
            local title = PR.PlainAddOnText(getMeta and getMeta(a.index, "Title") or select(2, getInfo(a.index)))
            local inTitle
            title, inTitle = PR.SplitTitleVersion(title)          -- the version goes to the tooltip, not the list
            version = version or (a.folder ~= "AllSet" and PR.PlainAddOnText(inTitle, true)) or nil
            if version then s = s .. "=" .. version end
            if title and title ~= a.folder then s = s .. ":" .. title end
        end
        parts[#parts + 1] = s
    end
    return table.concat(parts, ",")
end

-- { list = { { folder, letter, parent, lib, title, version }, ... }, byName = { [folder:lower()] = letter },
--   loaded = n, groups = { { folder, letter, name, title, version }, ... } } the main add-ons, not libraries, A to Z
--   by name (PR.AddOnShortName; letters and digits only), title the full one for the tooltip. The owner's AllSet
--   groups them and takes versions out of titles (AddOnGroups, PR.SplitTitleVersion).
local function DecodeAddOns(value)
    local list, byName, loaded, groups = {}, {}, 0, {}
    for entry in (value or ""):gmatch("[^,]+") do
        local folder, letter, rest = entry:match("^([^:]+):(%a)(.*)$")
        if folder then
            local a = { folder = folder, letter = letter }
            if rest == "!" then a.lib = true
            elseif rest:match("^>%d+$") then a.parent = tonumber(rest:sub(2))
            else
                local v = rest:match("^=([^:]*)")
                if v then a.version, rest = v ~= "" and v or nil, rest:sub(#v + 2) end
                if rest:sub(1, 1) == ":" and #rest > 1 then a.title = rest:sub(2) end
            end
            list[#list + 1] = a
            byName[folder:lower()] = letter
            if letter == "L" then loaded = loaded + 1 end
        end
    end
    for _, a in ipairs(list) do
        if a.parent and not list[a.parent] then a.parent = nil end         -- a part that doesn't add up: its own
    end
    ToMainAddOn(list)                                                         -- a part of a part: its main add-on
    for _, a in ipairs(list) do
        if not a.parent and not a.lib then
            local title = a.title or a.folder
            local name = PR.AddOnShortName(title, a.folder)
            groups[#groups + 1] = { folder = a.folder, letter = a.letter, name = name, title = title,
                                    version = a.version,
                                    sortKey = name:lower():gsub("[^%w]", "") }
        end
    end
    table.sort(groups, function(x, y)
        if x.sortKey ~= y.sortKey then return x.sortKey < y.sortKey end
        return x.folder < y.folder
    end)
    return { list = list, byName = byName, loaded = loaded, groups = groups }
end

-- Unspent talent points, from the game's talent system: "0", "2", or "unknown" when the game doesn't say.
-- WoW Forever has C_ClassTalents and C_Traits (checked in game on 2 Dec 2026: quantity is the unspent
-- points, maxQuantity is level - 9); it has no GetTalentTabInfo and no UnitCharacterPoints.
local function ReadUnspentTalentPoints()
    local ct, tr = C_ClassTalents, C_Traits
    local config = ct and ct.GetActiveConfigID and ct.GetActiveConfigID()
    local info = config and tr and tr.GetConfigInfo and tr.GetConfigInfo(config)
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
-- tabs in the game's order separated by "/", each "<points>:<icon>:<name>=" then its talents by tier and column,
-- comma-separated, each "<tier><column><rank><max ranks>" (one base-36 digit each, from 0) then its spell ID in base 36,
-- then ">" and the tier and column of each talent its arrow points to: "5:135920:Holy=015013cj,1035o6>21,...".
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
local function ReadTalents()
    local ct, tr = C_ClassTalents, C_Traits
    local config = ct and ct.GetActiveConfigID and ct.GetActiveConfigID()
    local info = config and tr and tr.GetConfigInfo and tr.GetConfigInfo(config)
    if not (info and info.treeIDs and tr.GetGroupDisplayInfoByTreeID and tr.GetTreeNodes and tr.GetNodeInfo) then
        return "unknown-api"
    end
    local tabs, byGroup, nodes, xs, ys = {}, {}, {}, {}, {}
    for _, treeID in ipairs(info.treeIDs) do
        local groups = tr.GetGroupDisplayInfoByTreeID(treeID) or {}
        for _, g in ipairs(groups) do
            if type(g.groupID) == "number" and not byGroup[g.groupID] then
                local tab = { groupID = g.groupID, order = TalentNumber(g.orderIndex) or #tabs,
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
    for i, tab in ipairs(tabs) do tab.index = i end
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
        parts[#parts + 1] = tab.points .. ":" .. (tab.icon or "") .. ":" .. tab.name .. "=" .. table.concat(list, ",")
    end
    return table.concat(parts, "/")
end
-- { known, trees = { { name, points, icon (a file ID or nil), talents = { { tier, col, rank, max, spellID (nil for
-- none), arrows = { { tier, col } } } } } } }
local function DecodeTalents(value)
    if type(value) ~= "string" or value:match("^unknown") then return { known = false, trees = {} } end
    local out = { known = true, trees = {} }
    for part in value:gmatch("[^/]+") do
        local points, icon, name, list = part:match("^(%d+):(%d*):([^=]*)=(.*)$")
        if points then
            local tree = { name = name, points = tonumber(points), icon = tonumber(icon), talents = {} }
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

-- Bag space, added up on this client per kind of bag: "<free>/<total>" for the normal bags (the backpack and every
-- normal bag together), then ",<class>.<subclass>:<free>/<total>" (the bag's item class) for each type of special
-- bag, in bag order, its bags added up: "8/30,1.1:4/24,1.11:18/18". "?" for a special bag whose type the game
-- doesn't say (Holger, 3 Dec 2026). "unknown" when the game
-- has no container API. A bag is special when the game gives it a bag family (only
-- some items fit: soul shards, herbs, arrows) or it sits in the reagent bag slot. The keyring is left out: it
-- holds only keys. WoW Forever 1.60.1: C_Container.GetContainerNumFreeSlots (free slots and bag family) and
-- GetContainerNumSlots, neither secret; the backpack (0), four bag slots (1-4) and a reagent bag slot (5).
-- The bag slots, in the game's order: { { bag = 0, label = "Backpack" }, { bag = 1, label = "Bag 1" }, ...,
-- { bag = 5, label = "Reagent bag" } }
PR.BAG_SLOTS = {}
do
    local bags, reagent = tonumber(NUM_BAG_SLOTS) or 4, tonumber(NUM_REAGENTBAG_SLOTS) or 1
    for bag = 0, bags + reagent do
        local label
        if bag == 0 then label = "Backpack"
        elseif bag <= bags then label = "Bag " .. bag
        else label = reagent > 1 and ("Reagent bag " .. (bag - bags)) or "Reagent bag" end
        PR.BAG_SLOTS[#PR.BAG_SLOTS + 1] = { bag = bag, label = label, reagent = bag > bags }
    end
end

-- One bag slot: its slots and free slots, the bag's item ID (0 for the backpack, nil when the game doesn't say) and,
-- for a special bag, its type ("<class>.<subclass>", "?" when the game doesn't say); nil when the slot holds no bag
local function BagInfo(slot)
    local c, bag = C_Container, slot.bag
    local n = c.GetContainerNumSlots(bag)
    local f, family = c.GetContainerNumFreeSlots(bag)
    if not (type(n) == "number" and n > 0 and not PR.Secret(n) and type(f) == "number" and not PR.Secret(f)) then return end
    local inv = c.ContainerIDToInventoryID and bag > 0 and c.ContainerIDToInventoryID(bag)
    local itemID = bag == 0 and 0 or (inv and GetInventoryItemID and GetInventoryItemID("player", inv))
    if PR.Secret(itemID) or type(itemID) ~= "number" then itemID = nil end
    local kind
    if slot.reagent or (type(family) == "number" and not PR.Secret(family) and family ~= 0) then
        local classID, subClassID
        if itemID and itemID > 0 and C_Item and C_Item.GetItemInfoInstant then
            classID, subClassID = select(6, C_Item.GetItemInfoInstant(itemID))
        end
        kind = (classID and subClassID) and (classID .. "." .. subClassID) or "?"
    end
    return n, f, itemID, kind
end

local function ReadBags()
    local c = C_Container
    if not (c and c.GetContainerNumSlots and c.GetContainerNumFreeSlots) then return "unknown-api" end
    local free, total = 0, 0
    local kinds, byKind = {}, {}
    for _, slot in ipairs(PR.BAG_SLOTS) do
        local n, f, _, kind = BagInfo(slot)
        if n then
            if kind then
                local t = byKind[kind]
                if not t then
                    t = { kind = kind, free = 0, total = 0 }
                    byKind[kind] = t
                    kinds[#kinds + 1] = t
                end
                t.free, t.total = t.free + f, t.total + n
            else
                free, total = free + f, total + n
            end
        end
    end
    local parts = { ("%d/%d"):format(free, total) }
    for _, t in ipairs(kinds) do parts[#parts + 1] = ("%s:%d/%d"):format(t.kind, t.free, t.total) end
    return table.concat(parts, ",")
end

-- Each bag on its own, for the Bags bars' tooltips (onDemand, Holger, 3 Dec 2026): "<bag>:<item ID>:<free>/<total>",
-- and ":<class>.<subclass>" after a special bag (the same test as the space row), comma-separated in bag order:
-- "0:0:2/16,1:4245:2/14,5:22250:4/12:1.11". The backpack's item ID is 0, "?" when the game doesn't say.
local function ReadBagList()
    local c = C_Container
    if not (c and c.GetContainerNumSlots and c.GetContainerNumFreeSlots) then return "unknown-api" end
    local parts = {}
    for _, slot in ipairs(PR.BAG_SLOTS) do
        local n, f, itemID, kind = BagInfo(slot)
        if n then
            parts[#parts + 1] = ("%d:%s:%d/%d%s"):format(slot.bag, itemID and tostring(itemID) or "?", f, n,
                                                         kind and (":" .. kind) or "")
        end
    end
    return table.concat(parts, ",")
end

-- What is in each bag, for the bag window a click on a Bags row opens (onDemand, Holger, 4 Dec 2026): bags separated by
-- "/", each "<bag>:<bag's item ID>:<slots>[:<class>.<subclass>]=" (the same bag and special-bag type as bagList), then
-- its slots in order, comma-separated: "" an empty slot, "<item ID>", "x<count>" after a stack of more than one, and
-- "s<suffix ID>" after an item with a random suffix ("of the Monkey", from its link), "?" what the game didn't give.
-- Empty slots at a bag's end are left out: "0:0:16=4542x8,,2589x20,15210s1203/5:22250:6:1.11=765x4".
local function SlotText(c, bag, i)
    local info = c.GetContainerItemInfo(bag, i)
    if info == nil then return "" end
    local id, count, link = info.itemID, info.stackCount, info.hyperlink
    if type(id) ~= "number" or PR.Secret(id) then return "?" end
    local text = tostring(id)
    if type(count) == "number" and not PR.Secret(count) and count > 1 then text = text .. "x" .. count end
    local suffix = type(link) == "string" and not PR.Secret(link)
        and link:match("item:%-?%d+:%-?%d*:%-?%d*:%-?%d*:%-?%d*:%-?%d*:(%-?%d+)")
    if suffix and suffix ~= "0" then text = text .. "s" .. suffix end
    return text
end
local function ReadBagContents()
    local c = C_Container
    if not (c and c.GetContainerNumSlots and c.GetContainerNumFreeSlots and c.GetContainerItemInfo) then
        return "unknown-api"
    end
    local bags = {}
    for _, slot in ipairs(PR.BAG_SLOTS) do
        local n, _, itemID, kind = BagInfo(slot)
        if n then
            local slots, last = {}, 0
            for i = 1, n do
                local text = SlotText(c, slot.bag, i)
                slots[i] = text
                if text ~= "" then last = i end
            end
            for i = n, last + 1, -1 do slots[i] = nil end
            bags[#bags + 1] = ("%d:%s:%d%s=%s"):format(slot.bag, itemID and tostring(itemID) or "?", n,
                                                       kind and (":" .. kind) or "", table.concat(slots, ","))
        end
    end
    return table.concat(bags, "/")
end

-- The game's names for special bags (C_Item.GetItemSubClassInfo gives them in the player's language); these
-- English ones only when it doesn't. Item class 1 is Container, 11 is Quiver.
local BAG_TYPE_NAMES = {
    ["1.0"] = "Bag", ["1.1"] = "Soul Bag", ["1.2"] = "Herb Bag", ["1.3"] = "Enchanting Bag", ["1.4"] = "Engineering Bag",
    ["1.5"] = "Gem Bag", ["1.6"] = "Mining Bag", ["1.7"] = "Leatherworking Bag", ["1.8"] = "Inscription Bag",
    ["1.9"] = "Tackle Box", ["1.10"] = "Cooking Bag", ["1.11"] = "Reagent Bag",
    ["11.2"] = "Quiver", ["11.3"] = "Ammo Pouch",
}
function PR.BagTypeName(kind)
    local classID, subClassID = (kind or ""):match("^(%d+)%.(%d+)$")
    local name = classID and C_Item and C_Item.GetItemSubClassInfo
        and C_Item.GetItemSubClassInfo(tonumber(classID), tonumber(subClassID))
    if type(name) == "string" and name ~= "" then return name end
    return BAG_TYPE_NAMES[kind] or "Special bag"
end

-- { known, bags = { { bag, label, itemID (0 the backpack, nil unknown), free, total, kind (nil for a normal bag) } } }
local function DecodeBagList(value)
    if value == nil or value:match("^unknown") then return { known = false, bags = {} } end
    local label = {}
    for _, slot in ipairs(PR.BAG_SLOTS) do label[slot.bag] = slot.label end
    local out = { known = true, bags = {} }
    for part in value:gmatch("[^,]+") do
        local bag, id, free, total, kind = part:match("^(%d+):([%d?]+):(%d+)/(%d+):?([%d.?]*)$")
        if bag then
            bag = tonumber(bag)
            out.bags[#out.bags + 1] = { bag = bag, label = label[bag] or ("Bag " .. bag), itemID = tonumber(id),
                                        free = tonumber(free), total = tonumber(total), kind = kind ~= "" and kind or nil }
        end
    end
    return out
end

-- { known, bags = { { bag, label, itemID (0 the backpack, nil unknown), total, free, kind (nil for a normal bag),
--   slots = { [slot] = { itemID, count, suffix } or { unknown = true } } } } }
local function DecodeBagContents(value)
    if value == nil or value:match("^unknown") then return { known = false, bags = {} } end
    local label = {}
    for _, slot in ipairs(PR.BAG_SLOTS) do label[slot.bag] = slot.label end
    local out = { known = true, bags = {} }
    for part in value:gmatch("[^/]+") do
        local bag, id, total, kind, list = part:match("^(%d+):([%d?]+):(%d+):?([%d.?]*)=(.*)$")
        if bag then
            bag, total = tonumber(bag), tonumber(total)
            local b = { bag = bag, label = label[bag] or ("Bag " .. bag), itemID = tonumber(id), total = total,
                        free = total, kind = kind ~= "" and kind or nil, slots = {} }
            local i = 0
            for text in (list .. ","):gmatch("([^,]*),") do
                i = i + 1
                if i > total then break end
                if text == "?" then
                    b.slots[i] = { unknown = true }; b.free = b.free - 1
                elseif text ~= "" then
                    local item, count, suffix = text:match("^(%d+)x?(%d*)s?(%-?%d*)$")
                    if item then
                        b.slots[i] = { itemID = tonumber(item), count = tonumber(count) or 1, suffix = tonumber(suffix) }
                    else
                        b.slots[i] = { unknown = true }
                    end
                    b.free = b.free - 1
                end
            end
            out.bags[#out.bags + 1] = b
        end
    end
    return out
end

-- { known, free, total (normal bags), types = { { kind, name, free, total }, ... } (special bags per type, in bag
-- order) }. Names are looked up here, once per row, so the panel reads only the cache.
local function DecodeBags(value)
    if value == "unknown" or value == nil then return { known = false, free = 0, total = 0, types = {} } end
    local out = { known = true, free = 0, total = 0, types = {} }
    for part in value:gmatch("[^,]+") do
        local kind, free, total = part:match("^([%d.?]+):(%d+)/(%d+)$")
        if not kind then
            free, total = part:match("^(%d+)/(%d+)$")
            if free then out.free, out.total = tonumber(free), tonumber(total) end
        else
            out.types[#out.types + 1] = { kind = kind, name = PR.BagTypeName(kind), free = tonumber(free),
                                          total = tonumber(total) }
        end
    end
    return out
end

-- Equipment: every equipped item, "<slot>:<item ID>:<item level>:<durability>", comma-separated, in slot order:
-- "1:16846:24:45/50,11:9533:22:-,16:12345:31:80/80". Durability is "<current>/<max>", "-" for an item without
-- durability (rings, trinkets, a shirt). "?" in place of the item ID, item level or durability when the game didn't
-- give it (an item level the game hasn't loaded yet, a secret value). Empty slots are left out, so "" means nothing is
-- equipped; "unknown" when the game has no API for equipped items (durability is "?" when only the durability API
-- is missing, the item level "?" when only the item level API is). Read for this player's own gear only: the item ID
-- (GetInventoryItemID), the item level the tooltip shows (C_Item.GetDetailedItemLevelInfo on the item's link) and
-- current and maximum durability (GetInventoryItemDurability). Slots 1 (head) to 19 (tabard), the game's INVSLOT
-- numbers.
local FIRST_SLOT, LAST_SLOT = 1, 19
local function Known(v) return type(v) == "number" and not PR.Secret(v) end
local function ReadEquipment()
    if not (GetInventoryItemLink and GetInventoryItemID) then return "unknown-api" end
    local levelOf = C_Item and C_Item.GetDetailedItemLevelInfo
    local parts = {}
    for slot = FIRST_SLOT, LAST_SLOT do
        local link = GetInventoryItemLink("player", slot)
        local id = GetInventoryItemID("player", slot)
        if link ~= nil or id ~= nil then
            local level = levelOf and type(link) == "string" and not PR.Secret(link) and levelOf(link)
            if not Known(level) then
                level = "?"
                if C_Item and C_Item.RequestLoadItemDataByID and Known(id) then C_Item.RequestLoadItemDataByID(id) end
            end
            local durability = "?"
            if GetInventoryItemDurability then
                local cur, max = GetInventoryItemDurability(slot)
                if Known(cur) and Known(max) and max > 0 then durability = cur .. "/" .. max
                elseif not (PR.Secret(cur) or PR.Secret(max)) then durability = "-" end
            end
            parts[#parts + 1] = ("%d:%s:%s:%s"):format(slot, Known(id) and tostring(id) or "?", tostring(level),
                                                      durability)
        end
    end
    return table.concat(parts, ",")
end

-- The slots' names: the game's own words (its global strings, in the player's language), these English ones only
-- when it has none
local SLOT_NAMES = {
    [1] = { "HEADSLOT", "Head" }, [2] = { "NECKSLOT", "Neck" }, [3] = { "SHOULDERSLOT", "Shoulder" },
    [4] = { "SHIRTSLOT", "Shirt" }, [5] = { "CHESTSLOT", "Chest" }, [6] = { "WAISTSLOT", "Waist" },
    [7] = { "LEGSSLOT", "Legs" }, [8] = { "FEETSLOT", "Feet" }, [9] = { "WRISTSLOT", "Wrist" },
    [10] = { "HANDSSLOT", "Hands" }, [11] = { "FINGER0SLOT", "Finger 1" }, [12] = { "FINGER1SLOT", "Finger 2" },
    [13] = { "TRINKET0SLOT", "Trinket 1" }, [14] = { "TRINKET1SLOT", "Trinket 2" }, [15] = { "BACKSLOT", "Back" },
    [16] = { "MAINHANDSLOT", "Main Hand" }, [17] = { "SECONDARYHANDSLOT", "Off Hand" }, [18] = { "RANGEDSLOT", "Ranged" },
    [19] = { "TABARDSLOT", "Tabard" },
}
function PR.SlotName(slot)
    local n = SLOT_NAMES[slot]
    if not n then return "Slot " .. slot end
    local name = _G[n[1]]
    if type(name) == "string" and name ~= "" then return name end
    return n[2]
end

-- PR.EQUIPMENT_SLOTS lists every slot in order, the same keys for every player
PR.EQUIPMENT_SLOTS = {}
for slot = FIRST_SLOT, LAST_SLOT do PR.EQUIPMENT_SLOTS[#PR.EQUIPMENT_SLOTS + 1] = slot end

-- { known, slots = { [slot] = { slot, name, itemID, itemLevel, durability } }, lowest, broken }. A slot not in slots
-- is empty. itemID and itemLevel are numbers, or false when the game didn't give them; durability is
-- { current, max }, false when the game didn't give it, nil for an item without durability. lowest = the slot with the
-- lowest share of its durability (the first one on a tie), broken = { names of the slots at 0 }, in slot order.
-- Names are looked up here, once per row.
local function DecodeEquipment(value)
    if value == "unknown" or value == nil then return { known = false, slots = {}, broken = {} } end
    local out = { known = true, slots = {}, broken = {} }
    for entry in value:gmatch("[^,]+") do
        local a, id, level, dur = entry:match("^(%d+):([%d?]+):([%d?]+):([%d?/-]+)$")
        local slot = tonumber(a)
        if slot then
            local s = { slot = slot, name = PR.SlotName(slot), itemID = tonumber(id) or false,
                        itemLevel = tonumber(level) or false }
            local cur, max = dur:match("^(%d+)/(%d+)$")
            cur, max = tonumber(cur), tonumber(max)
            if max and max > 0 then
                s.durability = { cur, max }
                if cur == 0 then out.broken[#out.broken + 1] = s.name end
                -- cur / max < lowest's, without division
                local low = out.lowest and out.lowest.durability
                if not low or cur * low[2] < low[1] * max then out.lowest = s end
            elseif dur == "?" then
                s.durability = false
            end
            out.slots[slot] = s
        end
    end
    return out
end

-- Class reagents: the one reagent per class that a dungeon run can't do without, and nothing else (decided with
-- the user on 2 Dec 2026). Hunter: the ammo in the ammo slot (no ammo, no Auto Shot). Warlock: Soul Shard
-- (Healthstone, Soulstone, summons). Shaman: Ankh (Reincarnation). Druid: the seeds for Rebirth. Every other class
-- sends no row. Spell and item IDs are WoW Forever's (checked against ReReagent's table, built from the Forever
-- client data, Interface 16001).
--   label    what the panel and chat call it
--   ammo     true: count the ammo slot's item, in the bags
--   counts   { { item, spells } }: the item is counted (bags only) when this player knows one of its spells; every
--            counted item adds to the one number (Rebirth: each rank's own seed, only for the ranks learned)
-- The list version starts every value: a later AllSet that changes a class's reagent raises it, and an AllSet that
-- doesn't know the number shows "Unknown, newer AllSet" instead of reading the count as the wrong thing.
PR.REAGENT_LIST = 1
local SHARD_SPELLS = { 6366, 17951, 17952, 17953, 6201, 6202, 5699, 11729, 11730, 693, 20752, 20755, 20756, 20757,
                       2362, 17727, 17728, 698, 17877, 18867, 18868, 18869, 18870, 18871, 6353, 17924, 1098, 11725,
                       11726, 691, 713, 712, 697 }
PR.REAGENTS = {
    HUNTER = { label = "Ammo", ammo = true },
    WARLOCK = { label = "Soul Shard", counts = { { item = 6265, spells = SHARD_SPELLS } } },
    SHAMAN = { label = "Ankh", counts = { { item = 17030, spells = { 20608, 21169 } } } },
    DRUID = { label = "Rebirth seeds", counts = {
        { item = 17034, spells = { 20484 } },     -- Maple Seed, Rebirth rank 1 (level 20)
        { item = 17035, spells = { 20739 } },     -- Stranglethorn Seed, rank 2 (30)
        { item = 17036, spells = { 20742 } },     -- Ashwood Seed, rank 3 (40)
        { item = 17037, spells = { 20747 } },     -- Hornbeam Seed, rank 4 (50)
        { item = 17038, spells = { 20748 } },     -- Ironwood Seed, rank 5 (60)
    } },
}

-- "<list>_<count>": "1_14"; "1_-" when this player knows none of the spells that use it; "unknown" when the game
-- doesn't say; nil (no row) for a class without a reagent. Bags only, not the bank.
local function ReadReagents()
    local _, class = UnitClass("player")
    local def = PR.REAGENTS[class or ""]
    if not def then return nil end
    local prefix = PR.REAGENT_LIST .. "_"
    if def.ammo then
        -- WoW Forever 1.60.1: the ammo slot is still to be checked in game; without it the count is unknown
        if not (INVSLOT_AMMO and GetInventoryItemID and GetInventoryItemCount) then return "unknown-api" end
        if not GetInventoryItemID("player", INVSLOT_AMMO) then return prefix .. "0" end
        local n = GetInventoryItemCount("player", INVSLOT_AMMO)
        if PR.Secret(n) then return "unknown-secret" end
        if type(n) ~= "number" then return "unknown" end
        return prefix .. n
    end
    local known = C_SpellBook and C_SpellBook.IsSpellKnown
    local count = C_Item and C_Item.GetItemCount
    if not (known and count) then return "unknown-api" end
    local learned, total = false, 0
    for _, c in ipairs(def.counts) do
        local has = false
        for _, spell in ipairs(c.spells) do
            if known(spell) then has = true; break end
        end
        if has then
            learned = true
            local n = count(c.item, false)
            if PR.Secret(n) then return "unknown-secret" end
            if type(n) ~= "number" then return "unknown" end
            total = total + n
        end
    end
    return learned and (prefix .. total) or (prefix .. "-")
end

-- { known = false } (the game didn't say), { known, newer = true } (a list this AllSet doesn't know),
-- { known, learned = false } (no spell that uses it), { known, learned, count }
local function DecodeReagents(value)
    local list, n = (value or ""):match("^(%d+)_(.+)$")
    if not list then return { known = false } end
    if tonumber(list) ~= PR.REAGENT_LIST then return { known = true, newer = true } end
    if n == "-" then return { known = true, learned = false } end
    return { known = true, learned = true, count = tonumber(n) or 0 }
end

-- Food, drink and potions: how many items of buff food, plain food, drinks, health potions and mana potions this
-- player carries that fit their level, as "<buff>,<plain>,<drinks>,<health potions>,<mana potions>": "5,20,40,3,2".
-- Drinks and mana potions are "-" for a player without mana (warriors, rogues): "10,30,-,2,-".
-- "unknown" when the game has no container, item or tooltip API, or the client's language has no words in
-- PR.TOOLTIP_WORDS (English and German so far; the item text is read in the game's language). Stacks are added up;
-- an item that restores health and mana counts as plain food and as a drink.
-- Food and drink are the items of the game's Consumable > Food & Drink class (C_Item.GetItemInfoInstant: class 0,
-- subclass 5), potions those of Consumable > Potion (1); bandages (7) and elixirs (2) are neither. What kind it is comes
-- from its "Use:" text on the game's tooltip (C_TooltipInfo.GetItemByID): food restores "health", a drink restores
-- "mana", buff food says "well fed"; a health potion "restores" health, a mana potion "restores" mana, on the same
-- line (a potion that regenerates health over an hour, Troll's Blood, is no health potion), one that restores both
-- (Rejuvenation) counts in both. Healthstones are not potions (Holger, 3 Dec 2026: a warlock makes them on the spot),
-- whatever class the game files them under. The game can hand out the tooltip before the "Use:" text has loaded: then
-- the item is asked for and read again, and only taken for neither once it has been read FOOD_TRIES times over at
-- least FOOD_GIVE_UP seconds (Holger, 4 Dec 2026: a German druid's Lesser Mana Potions were never counted; three reads
-- come within a second at login, when every item loading reads the bags again, before the "Use:" text was there).
-- Conjured food and water read the same as bought food and water, so they count as plain food and drinks. A buff
-- drink (mana and "well fed") counts as buff food and as a drink.
-- It fits the player's level when its required level (C_Item.GetItemInfo) is at most the player's level and, for plain
-- food, drinks and potions, at most FOOD_LEVEL_WINDOW below it. Buff food counts at any level (Holger, 3 Dec 2026):
-- Forever's cooked buff food mostly requires level 1 or 5, and it is carried for Well Fed, not for the health it
-- restores. Food and water come in tiers 10 levels apart (5, 15, 25, 35, 45) and vendors sell nothing above level 45,
-- so a window of 15 keeps the best tier a vendor sells at every level, up to level 60.
-- A potion is drunk in an emergency, one every 2 minutes, so an older tier still helps as long as it restores a real
-- share of the player's health or mana (Holger, 4 Dec 2026: 5 Lesser Healing Potions at level 22 counted as none). It
-- counts when its average ("Restores 140 to 180 health": 160) is at least POTION_MIN_SHARE percent of the player's
-- maximum health (a health potion) or mana (a mana potion; Rejuvenation by health) and its required level at most the
-- player's. A Lesser Healing Potion restores about 16% at level 22 and drops below 10% around level 30; a Minor
-- Healing Potion is under 10% from about level 20. Until the game has said the player's maximum (it can be secret in
-- combat; the last one known is kept) or when the tooltip has no number, FOOD_LEVEL_WINDOW decides for potions too.
PR.FOOD_LEVEL_WINDOW = 15
PR.POTION_MIN_SHARE = 10
local FOOD_TRIES = 3
PR.FOOD_GIVE_UP = 60
local foodFirstTry = {}  -- [itemID] = when its tooltip was first read without a "Use:" text that says what it restores
local NO_MANA = { WARRIOR = true, ROGUE = true, DEATHKNIGHT = true, DEMONHUNTER = true }
-- [itemID] = { buff, food, drink, health, mana, level, amount } or false (none of them); only for items the game has loaded
local foodKind = {}
local foodTries = {}     -- [itemID] = reads without a "Use:" text that says what it restores
local healthstone = {}   -- [itemID] = true: a Healthstone, never counted, listed in the foodList row
local foodPending, petFoodPending, upgradesPending = false, false, false
-- The tooltip words FoodKind looks for, per game language (GetLocale), lower case. German from the Forever 1.60.1
-- client's own text, quoted by German item databases (3 Dec 2026): food "Stellt im Verlauf von 18 Sek. 76 Punkt(e)
-- Gesundheit wieder her.", water "... Punkt(e) Mana wieder her.", buff food "... werdet Ihr satt und erhaltet ...",
-- potions "Benutzen: Stellt 88 bis 112 Punkt(e) Gesundheit wieder her.". German puts the amount and the word between
-- "Stellt" and "wieder her", so a potion's line must hold both ends.
--   health, mana   plain text that says what it restores
--   wellFed        a pattern for buff food ("satt" as a whole word, not in "Sattel")
--   restores, restoresEnd   a potion restores health or mana: "restores" before the word, "restoresEnd" (if any) after
-- A game language not listed here sends "unknown-locale".
local ENGLISH = { health = "health", mana = "mana", wellFed = "well fed", restores = "restores" }
PR.TOOLTIP_WORDS = {
    enUS = ENGLISH, enGB = ENGLISH,
    deDE = { health = "gesundheit", mana = "mana", wellFed = "%f[%a]satt%f[%A]", restores = "stellt",
             restoresEnd = "wieder her" },
}
-- Healthstones by item ID, in every game language: Minor, Lesser, plain, Greater and Major, each with its two
-- Improved Healthstone versions. WoW Forever's items (endgametools.com/en/wow-forever, gamemaps.net; 5509, 19008 and
-- 19009 from warcraft.wiki.gg's Healthstone (Classic) page), 3 Dec 2026.
PR.HEALTHSTONES = {}
for _, id in ipairs({ 5512, 19004, 19005, 5511, 19006, 19007, 5509, 19008, 19009, 5510, 19010, 19011, 9421, 19012,
                      19013 }) do
    PR.HEALTHSTONES[id] = true
end
local words, restoresHealth, restoresMana
local function Words()
    local w = PR.TOOLTIP_WORDS[GetLocale and GetLocale() or "enUS"]
    if w and w ~= words then
        words = w
        local tail = w.restoresEnd and ("[^\n]*" .. w.restoresEnd) or ""
        restoresHealth = w.restores .. "[^\n]*" .. w.health .. tail
        restoresMana = w.restores .. "[^\n]*" .. w.mana .. tail
    end
    return w
end

-- What a potion restores, from its "Use:" text from "restores" to the word: the average of "140 to 180" (160), or the one
-- number ("restores 100 health"); thousands separators of either language ("1,050", "1.050") are dropped. nil without one.
function PR.PotionAmount(text)
    text = text:gsub("(%d)[,.](%d%d%d)%f[%D]", "%1%2")
    local a, b = text:match("(%d+)%D+(%d+)")
    if a then return (tonumber(a) + tonumber(b)) / 2 end
    a = text:match("%d+")
    return a and tonumber(a) or nil
end

local function FoodKind(itemID)
    local known = foodKind[itemID]
    if known ~= nil then return known end
    local classID, subClassID = select(6, C_Item.GetItemInfoInstant(itemID))
    local potion = classID == 0 and subClassID == 1                                         -- Consumable > Potion
    if not potion and (classID ~= 0 or subClassID ~= 5) then foodKind[itemID] = false; return false end   -- > Food & Drink
    local level = select(5, C_Item.GetItemInfo(itemID))
    local data = C_TooltipInfo.GetItemByID(itemID)
    local text = {}
    for _, line in ipairs(data and data.lines or {}) do
        local t = line.leftText
        if type(t) == "string" and not PR.Secret(t) then text[#text + 1] = t:lower() end
    end
    text = table.concat(text, "\n")
    if type(level) ~= "number" or PR.Secret(level) or text == "" or (RETRIEVING_ITEM_INFO
        and text:find(RETRIEVING_ITEM_INFO:lower(), 1, true)) then
        if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(itemID) end
        foodPending = true
        return nil                                                   -- not loaded yet: asked for, read again later
    end
    local kind = false
    if potion then
        if PR.HEALTHSTONES[itemID] then
            foodKind[itemID], healthstone[itemID] = false, true
            return false
        end
        local hs, he = text:find(restoresHealth)
        local ms, me = text:find(restoresMana)
        if hs or ms then
            kind = { health = hs ~= nil, mana = ms ~= nil, level = level,
                     amount = PR.PotionAmount(text:sub(hs or ms, he or me)) }
        end
    else
        local buff = text:find(words.wellFed) ~= nil
        local health, mana = text:find(words.health, 1, true) ~= nil, text:find(words.mana, 1, true) ~= nil
        if buff or health or mana then kind = { buff = buff, food = health and not buff, drink = mana, level = level } end
    end
    if not kind then
        foodTries[itemID] = (foodTries[itemID] or 0) + 1
        foodFirstTry[itemID] = foodFirstTry[itemID] or GetTime()
        if foodTries[itemID] < FOOD_TRIES or GetTime() - foodFirstTry[itemID] < PR.FOOD_GIVE_UP then   -- not loaded yet
            if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(itemID) end
            foodPending = true
            return nil
        end
    end
    foodKind[itemID] = kind
    return kind
end

-- True when an item in the bags wasn't loaded at the last read, or a row is held while the game hides its values: read
-- again when the game has loaded it, every few seconds (Core.lua) and after combat
function PR.FoodPending() return foodPending or petFoodPending or upgradesPending or PR.OwnRowsHeld() end

local function HasMana()
    local max = UnitPowerMax and UnitPowerMax("player", Enum and Enum.PowerType and Enum.PowerType.Mana or 0)
    if type(max) == "number" and not PR.Secret(max) then return max > 0 end
    return not NO_MANA[select(2, UnitClass("player")) or ""]
end

-- The player's maximum health and mana for the potions' share: the game's, or the last one it gave while it is secret
local lastMax = {}
local function MaxOf(key, value)
    if type(value) == "number" and not PR.Secret(value) and value > 0 then lastMax[key] = value end
    return lastMax[key]
end

-- Whether a potion counts: nil when it does, l or w when not, and the share of health or mana it restores (nil unknown)
function PR.PotionFit(amount, max, level, required)
    local share = amount and max and math.floor(amount * 100 / max + 0.5) or nil
    if share then return share < PR.POTION_MIN_SHARE and "w" or nil, share end
    return required < level - PR.FOOD_LEVEL_WINDOW and "l" or nil, nil
end

-- Every stack in the bags: each(itemID, count, kind, why, share) for food, drinks, potions and Healthstones (kind false
-- for a Healthstone), in bag order; share only for a potion, the percent of health or mana it restores. Returns nil, or
-- why the value is unknown.
local function ScanFood(each)
    local c = C_Container
    if not (c and c.GetContainerNumSlots and c.GetContainerItemInfo and C_Item and C_Item.GetItemInfoInstant
            and C_Item.GetItemInfo and C_TooltipInfo and C_TooltipInfo.GetItemByID) then return "unknown-api" end
    if not Words() then return "unknown-locale" end
    local level = UnitLevel("player")
    if PR.Secret(level) then return "unknown-secret" end
    if type(level) ~= "number" then return "unknown" end
    foodPending = false
    local maxHealth = MaxOf("health", UnitHealthMax and UnitHealthMax("player"))
    local maxMana = MaxOf("mana", UnitPowerMax and UnitPowerMax("player", Enum and Enum.PowerType and Enum.PowerType.Mana or 0))
    for _, slot in ipairs(PR.BAG_SLOTS) do
        local total = c.GetContainerNumSlots(slot.bag)
        for i = 1, (type(total) == "number" and not PR.Secret(total)) and total or 0 do
            local info = c.GetContainerItemInfo(slot.bag, i)
            local id, count = info and info.itemID, info and info.stackCount
            if type(id) == "number" and type(count) == "number" and not PR.Secret(id) and not PR.Secret(count) then
                local kind = FoodKind(id)
                if kind and (kind.health or kind.mana) and not (kind.food or kind.drink or kind.buff) then   -- a potion
                    local why, share = PR.PotionFit(kind.amount, kind.health and maxHealth or maxMana, level, kind.level)
                    each(id, count, kind, kind.level > level and "h" or why, share)
                elseif kind then
                    local why = kind.level > level and "h"
                        or (not kind.buff and kind.level < level - PR.FOOD_LEVEL_WINDOW and "l") or nil
                    each(id, count, kind, why)
                elseif healthstone[id] then
                    each(id, count, false, "s")
                end
            end
        end
    end
end

local function ReadFood()
    local buff, food, drink, health, mana = 0, 0, 0, 0, 0
    local unknown = ScanFood(function(_, count, kind, why)
        if why then return end
        if kind.buff then buff = buff + count end
        if kind.food then food = food + count end
        if kind.drink then drink = drink + count end
        if kind.health then health = health + count end
        if kind.mana then mana = mana + count end
    end)
    if unknown then return unknown end
    local hasMana = HasMana()
    return ("%d,%d,%s,%d,%s"):format(buff, food, hasMana and tostring(drink) or "-", health,
                                     hasMana and tostring(mana) or "-")
end

-- Each food, drink, potion and Healthstone in the bags, for the Consumables bars' tooltips (onDemand, Holger, 3 Dec
-- 2026): "<item ID>:<count>:<kinds>", then ":<why><share>" when it doesn't count or is a potion whose share is known,
-- comma-separated, stacks of the same item added up, in bag order: "4542:8:f,3220:4:bf,1205:6:d,4540:20:f:l,929:2:h:32,
-- 118:5:h:w8,5512:1:h:s". Kinds: b buff food, f plain food, d drink, h health potion, m mana potion (d and m only for a
-- player with mana); why: l more than FOOD_LEVEL_WINDOW levels below the player, w a potion restoring less than
-- POTION_MIN_SHARE percent, h above the player's level, s a Healthstone; share: the percent of the player's health
-- (mana for a mana potion) a potion restores. The same scan as the food row, so the two always agree; "-" for no such
-- item.
local function ReadFoodList()
    local order, byID = {}, {}
    local hasMana = HasMana()
    local unknown = ScanFood(function(id, count, kind, why, share)
        local e = byID[id]
        if not e then
            local k = not kind and "h" or ((kind.buff and "b" or "") .. (kind.food and "f" or "")
                .. (kind.drink and hasMana and "d" or "") .. (kind.health and "h" or "") .. (kind.mana and hasMana and "m" or ""))
            if k == "" then return end
            e = { id = id, count = 0, kinds = k, why = why, share = share }
            byID[id] = e
            order[#order + 1] = e
        end
        e.count = e.count + count
    end)
    if unknown then return unknown end
    if #order == 0 then return "-" end
    local parts = {}
    for i, e in ipairs(order) do
        local tail = (e.why or "") .. (e.share and e.why ~= "h" and tostring(e.share) or "")
        parts[i] = ("%d:%d:%s%s"):format(e.id, e.count, e.kinds, tail ~= "" and (":" .. tail) or "")
    end
    return table.concat(parts, ",")
end

-- { known, items = { { itemID, count, buff, food, drink, health, mana, why, share }, ... } }, why nil when it counts,
-- share the percent a potion restores (nil when not known)
local function DecodeFoodList(value)
    if value == nil or value:match("^unknown") then return { known = false, items = {} } end
    local out = { known = true, items = {} }
    for part in value:gmatch("[^,]+") do
        local id, count, kinds, why, share = part:match("^(%d+):(%d+):(%a+):?(%a?)(%d*)$")
        if id then
            out.items[#out.items + 1] = { itemID = tonumber(id), count = tonumber(count), why = why ~= "" and why or nil,
                share = tonumber(share),
                buff = kinds:find("b", 1, true) ~= nil, food = kinds:find("f", 1, true) ~= nil,
                drink = kinds:find("d", 1, true) ~= nil, health = kinds:find("h", 1, true) ~= nil,
                mana = kinds:find("m", 1, true) ~= nil }
        end
    end
    return out
end

-- { known, buff, food, drinks (nil for a player without mana), healthPotions, manaPotions (nil for a player without
--   mana) }
local function DecodeFood(value)
    value = value or ""
    local buff, food, drink, health, mana = value:match("^(%d+),(%d+),([%d-]+),(%d+),([%d-]+)$")
    if not buff then return { known = false } end
    return { known = true, buff = tonumber(buff), food = tonumber(food), drinks = tonumber(drink),
             healthPotions = tonumber(health), manaPotions = tonumber(mana) }
end

-- Hunter pet food: how many items in the bags the hunter's current pet eats and still likes, as a number: "40". "-"
-- when no pet is out (the game says what a pet eats only while it is out), "unknown" when the game has no pet food
-- API or doesn't say the pet's level; no row for other classes. The game decides what the pet eats
-- (C_PetInfo.CanPetEatItem, WoW Forever 1.60.1); the answer is kept per item until the pet's diet
-- (C_PetInfo.GetPetFoodTypes) changes. A pet gets less happiness from food far below its level and refuses it 30
-- levels below, so an item counts when its item level is at most PET_FOOD_LEVEL_WINDOW below the pet's level.
PR.PET_FOOD_LEVEL_WINDOW = 20
local petEats, petDiet = {}, nil      -- [itemID] = true | false for the diet petDiet
local function ReadPetFood()
    if select(2, UnitClass("player")) ~= "HUNTER" then return nil end
    local c, p = C_Container, C_PetInfo
    if not (c and c.GetContainerNumSlots and c.GetContainerItemInfo and p and p.CanPetEatItem and p.GetPetFoodTypes
            and C_Item and C_Item.GetItemInfo) then return "unknown-api" end
    if not UnitExists("pet") then return "-" end
    local level = UnitLevel("pet")
    if PR.Secret(level) then return "unknown-secret" end
    if type(level) ~= "number" or level <= 0 then return "unknown" end
    local types = p.GetPetFoodTypes()
    local diet = type(types) == "table" and table.concat(types, ",") or ""
    if diet ~= petDiet then petEats, petDiet = {}, diet end
    petFoodPending = false
    local total = 0
    for _, slot in ipairs(PR.BAG_SLOTS) do
        local slots = c.GetContainerNumSlots(slot.bag)
        for i = 1, (type(slots) == "number" and not PR.Secret(slots)) and slots or 0 do
            local info = c.GetContainerItemInfo(slot.bag, i)
            local id, count = info and info.itemID, info and info.stackCount
            if type(id) == "number" and type(count) == "number" and not PR.Secret(id) and not PR.Secret(count) then
                local eats = petEats[id]
                if eats == nil then
                    local can = p.CanPetEatItem(id)
                    if not PR.Secret(can) then eats = can == true; petEats[id] = eats end
                end
                if eats then
                    local itemLevel = select(4, C_Item.GetItemInfo(id))
                    if type(itemLevel) ~= "number" or PR.Secret(itemLevel) then
                        if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
                        petFoodPending = true
                    elseif itemLevel >= level - PR.PET_FOOD_LEVEL_WINDOW then
                        total = total + count
                    end
                end
            end
        end
    end
    return tostring(total)
end

-- { known = false } (the game didn't say), { known, pet = false } (no pet out), { known, pet = true, count }
local function DecodePetFood(value)
    if value == "-" then return { known = true, pet = false } end
    local n = tonumber(value or "")
    if not n then return { known = false } end
    return { known = true, pet = true, count = n }
end

-- The equipment slots an item in the bags is a Pawn upgrade for (Holger, 3 Dec 2026: Pawn's upgrade arrow on the paper
-- doll). Pawn is another add-on; when it is installed, AllSet asks it, through its global functions, about every item
-- in the bags whose level the player has: PawnGetItemData and PawnIsItemAnUpgrade, whose answer names the equipped
-- item it would replace. That item's slot gets the arrow; for an empty slot, or when Pawn names none, the slots the
-- item fits (its inventory type), an empty one first, else the one with the lowest item level. Sent as one number,
-- a bit per slot 1 to 19, in base 36 ("0": no upgrade); "-" without Pawn.
local INVTYPE_SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_BODY = { 4 }, INVTYPE_CHEST = { 5 },
    INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 },
    INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
    INVTYPE_WEAPON = { 16, 17 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_SHIELD = { 17 },
    INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 },
    INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 }, INVTYPE_TABARD = { 19 },
}
PR.INVTYPE_SLOTS = INVTYPE_SLOTS
local function ItemIDOf(link) return type(link) == "string" and tonumber(link:match("item:(%d+)")) end
local function UpgradeSlot(equipLoc, replaces)
    local fits = INVTYPE_SLOTS[equipLoc]
    if not fits then return nil end
    local replacedID = ItemIDOf(replaces)
    if replacedID then
        for _, slot in ipairs(fits) do
            if GetInventoryItemID("player", slot) == replacedID then return slot end
        end
    end
    local best, bestLevel
    for _, slot in ipairs(fits) do
        local id = GetInventoryItemID("player", slot)
        if not id then return slot end
        local link = GetInventoryItemLink and GetInventoryItemLink("player", slot)
        local lvl = link and C_Item.GetDetailedItemLevelInfo and C_Item.GetDetailedItemLevelInfo(link) or 0
        if not best or lvl < bestLevel then best, bestLevel = slot, lvl end
    end
    return best
end
local function ReadUpgrades()
    local getData, isUpgrade = _G.PawnGetItemData, _G.PawnIsItemAnUpgrade
    if not (getData and isUpgrade) then return "-" end
    local c = C_Container
    if not (c and c.GetContainerNumSlots and c.GetContainerItemInfo and C_Item and C_Item.GetItemInfo
            and C_Item.GetItemInfoInstant and GetInventoryItemID) then return "unknown-api" end
    if _G.PawnIsInitialized == false then upgradesPending = true; return "0" end
    upgradesPending = false
    local found, level = {}, UnitLevel("player")
    for _, slot in ipairs(PR.BAG_SLOTS) do
        local slots = c.GetContainerNumSlots(slot.bag)
        for i = 1, (type(slots) == "number" and not PR.Secret(slots)) and slots or 0 do
            local info = c.GetContainerItemInfo(slot.bag, i)
            local link = info and info.hyperlink
            if type(link) == "string" and not PR.Secret(link) then
                local _, _, _, equipLoc = C_Item.GetItemInfoInstant(link)
                if INVTYPE_SLOTS[equipLoc] then
                    local _, _, _, _, minLevel = C_Item.GetItemInfo(link)
                    if minLevel == nil then
                        upgradesPending = true
                    elseif type(level) ~= "number" or minLevel <= level then
                        local ok, item = pcall(getData, link)
                        if ok and item and item.Link == nil then
                            upgradesPending = true        -- Pawn has no stats for it yet
                        elseif ok and item then
                            local ok2, info2, levelIncrease = pcall(isUpgrade, item)
                            local replaces = ok2 and type(info2) == "table" and info2[1] and info2[1].ExistingItemLink
                            local pawnCommon = _G.PawnCommon
                            local byLevel = levelIncrease and type(pawnCommon) == "table" and pawnCommon.ShowItemLevelUpgrades
                            if ok2 and (info2 ~= nil or byLevel) then
                                local at = UpgradeSlot(equipLoc, replaces)
                                if at then found[at] = true end
                            end
                        end
                    end
                end
            end
        end
    end
    local mask, b = 0, 1
    for slot = 1, 19 do
        if found[slot] then mask = mask + b end
        b = b * 2
    end
    return PR.ToBase36(mask)
end
function PR.ToBase36(n)
    local out = ""
    repeat
        local d = n % 36
        out = ("0123456789abcdefghijklmnopqrstuvwxyz"):sub(d + 1, d + 1) .. out
        n = math.floor(n / 36)
    until n == 0
    return out
end
-- { known = true, pawn = false } without Pawn, else { known = true, pawn = true, slots = { [slot] = true } }
local function DecodeUpgrades(value)
    if value == "-" then return { known = true, pawn = false, slots = {} } end
    if value == "unknown" then return { known = false, slots = {} } end
    local mask = type(value) == "string" and value ~= "unknown" and value:match("^[0-9a-z]+$") and tonumber(value, 36)
    if not mask then return { known = false, slots = {} } end
    local slots = {}
    for slot = 1, 19 do
        if mask % 2 == 1 then slots[slot] = true end
        mask = math.floor(mask / 2)
    end
    return { known = true, pawn = true, slots = slots }
end

-- The class trainer (Holger, 4 Dec 2026): when this player last opened a class trainer of their class, and the trainer
-- spells they have the level for and haven't learned. Only the game's own data, no spell table shipped with AllSet
-- (Holger: "no problems with updates then"): at every visit AllSet saves the level and the trainer's list, every spell
-- it shows (also the ones for later levels) with the level it needs and its cost, in the saved trainer setting by
-- GUID (Settings.lua). Between visits it compares that list with the level and the spellbook. Not seen at a class trainer yet: unknown.
-- The trainer itself leaves out quest spells and the other faction's; a spell that needs a spell this player doesn't
-- have and the trainer doesn't teach (the first rank of a talent this player hasn't taken) is left out here.
function PR.RankNumber(text) return tonumber(type(text) == "string" and text:match("(%d+)") or "") or 0 end

-- The spellbook: { [name] = highest rank learned (0 for a spell without ranks) }, or nil when the game has no API for
-- it. A future spell (shown in the spellbook, not learned) isn't in it. Read at most once per frame.
local bookAt, book
local function Spellbook()
    local now = GetTime()
    if bookAt == now and book then return book end
    local sb, bank = C_SpellBook, Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
    local future = Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.FutureSpell
    if not (sb and sb.GetNumSpellBookSkillLines and sb.GetSpellBookSkillLineInfo and sb.GetSpellBookItemName) then
        return nil
    end
    local ranks = {}
    for line = 1, sb.GetNumSpellBookSkillLines() or 0 do
        local info = sb.GetSpellBookSkillLineInfo(line)
        local first = info and info.itemIndexOffset
        for slot = (first or 0) + 1, (first or 0) + (info and info.numSpellBookItems or 0) do
            local kind = sb.GetSpellBookItemType and sb.GetSpellBookItemType(slot, bank)
            local name, sub = sb.GetSpellBookItemName(slot, bank)
            if type(name) == "string" and not PR.Secret(name) and (future == nil or kind ~= future) then
                local rank = PR.RankNumber(sub)
                if not ranks[name] or rank > ranks[name] then ranks[name] = rank end
            end
        end
    end
    bookAt, book = now, ranks
    return ranks
end
-- Whether the spellbook has this spell at this rank or a higher one (a Paladin's aura keeps only its newest rank)
local function Learned(ranks, spell)
    local have = ranks[spell.name]
    return have ~= nil and have >= PR.RankNumber(spell.rank)
end

-- The trainer window that is open, read as this player's class trainer: { level, spells = { { name, rank, level,
-- cost } } } with every spell it shows that this player hasn't learned, or nil for any other trainer (a profession,
-- a weapon master, a pet trainer: none of its spells is in the spellbook). Every filter is turned on and every header
-- opened for the read, then put back as they were.
local TRAINER_FILTERS = { "available", "unavailable", "used" }
-- Forever's trainer gives each spell's name and type, not its rank (GetTrainerServiceInfo: name, type, icon, as on
-- the modern client; Holger's level 22 Paladin, 4 Dec 2026: read in Classic's order, every rank was "available", so
-- Seal of the Crusader 2 and Devotion Aura 3 counted as learned). The rank comes from the spell's requirement of its
-- own lower rank: needs "Seal of the Crusader (Rank 1)", so it is Rank 2, in the client's own word. A spell without
-- one is a first rank or has no ranks: "", which counts as learned once the spell is in the spellbook at all.
local function SpellRank(name, reqs)
    for _, q in ipairs(reqs) do
        local n = PR.RankNumber(q.rank)
        if q.base == name and n > 0 then return (q.rank:gsub("%d+", tostring(n + 1), 1)) end
    end
    return ""
end
-- Turns one trainer filter on or off. The game's own argument is 1/0 on older clients and true/false on newer ones, so
-- the number is tried first, then the boolean; a refusal never reaches the player as an error.
function PR.SetTrainerFilter(t, on)
    if not SetTrainerServiceTypeFilter then return false end
    if pcall(SetTrainerServiceTypeFilter, t, on and 1 or 0) then return true end
    return (pcall(SetTrainerServiceTypeFilter, t, on and true or false))
end

-- Every spell the open trainer shows that this player hasn't learned, and whether any of its spells is in the
-- spellbook (a class trainer of this player's class). Run with every filter on and every header open.
local function ReadServices(ranks)
    local services, taught, ours = {}, {}, false
    for i = 1, GetNumTrainerServices() or 0 do
        local name, kind = GetTrainerServiceInfo(i)
        if type(name) == "string" and kind ~= "header" then
            local reqs = {}
            local numReqs = GetTrainerServiceAbilityReq and GetTrainerServiceNumAbilityReq
            for r = 1, numReqs and numReqs(i) or 0 do
                local ability, has = GetTrainerServiceAbilityReq(i, r)
                if type(ability) == "string" and ability ~= "" then
                    local base, req = ability:match("^(.-)%s*%((.-)%)$")
                    reqs[#reqs + 1] = { base = base or ability, rank = req or "", has = has }
                end
            end
            local rank = SpellRank(name, reqs)
            if ranks[name] then ours = true end
            taught[name .. "|" .. PR.RankNumber(rank)] = true
            services[#services + 1] = { i, name, rank, kind, reqs }
        end
    end
    local spells = {}
    for _, s in ipairs(services) do
        local i, name, rank, kind = s[1], s[2], s[3], s[4]
        local blocked = false            -- needs a spell this player lacks and this trainer doesn't teach
        for _, q in ipairs(s[5]) do
            if not q.has then
                local base, req = q.base, q.rank
                -- The game's own trainer window doesn't trust hasReq alone either ("hasReq or used"), and Forever's
                -- trainer lists no learned spells: a spell in the spellbook, at any rank, isn't one this player lacks
                -- (Seal of the Crusader 2 and Devotion Aura 3 were left out for a level 22 Paladin, 4 Dec 2026)
                if not (taught[base .. "|" .. PR.RankNumber(req)] or ranks[base]) then blocked = true end
            end
        end
        local spell = { name = name, rank = rank }
        if kind ~= "used" and not blocked and not Learned(ranks, spell) then
            spell.level = GetTrainerServiceLevelReq and tonumber(GetTrainerServiceLevelReq(i)) or 0
            spell.cost = GetTrainerServiceCost and tonumber((GetTrainerServiceCost(i))) or 0
            spell.icon = GetTrainerServiceIcon and tonumber((GetTrainerServiceIcon(i))) or nil     -- a file ID
            spells[#spells + 1] = spell
        end
    end
    return spells, ours
end

function PR.ReadClassTrainer()
    if not (GetNumTrainerServices and GetTrainerServiceInfo) then return nil end
    if IsTradeskillTrainer and IsTradeskillTrainer() then return nil end
    local ranks = Spellbook()
    if not ranks then return nil end
    local filters = {}
    if GetTrainerServiceTypeFilter and SetTrainerServiceTypeFilter then
        for _, t in ipairs(TRAINER_FILTERS) do
            filters[t] = GetTrainerServiceTypeFilter(t) and true or false
            if not filters[t] then PR.SetTrainerFilter(t, true) end
        end
    end
    local closed = {}
    for i = 1, GetNumTrainerServices() or 0 do
        local name, kind, _, expanded = GetTrainerServiceInfo(i)
        if kind == "header" and not expanded and name then closed[name] = true end
    end
    if next(closed) and ExpandTrainerSkillLine then pcall(ExpandTrainerSkillLine, 0) end
    -- The read runs protected: whatever happens in it, the filters and headers go back as the player had them
    local ok, spells, ours = pcall(ReadServices, ranks)
    if next(closed) and CollapseTrainerSkillLine then
        pcall(function()
            for i = GetNumTrainerServices() or 0, 1, -1 do
                local name, kind = GetTrainerServiceInfo(i)
                if kind == "header" and closed[name] then CollapseTrainerSkillLine(i) end
            end
        end)
    end
    for t, on in pairs(filters) do if not on then PR.SetTrainerFilter(t, false) end end
    if not (ok and ours) then return nil end
    local level = UnitLevel("player")
    if type(level) ~= "number" or PR.Secret(level) then return nil end
    return { level = level, spells = spells }
end

-- The class trainer window opened: keep what it shows for this character. Returns true when it was a class trainer.
function PR.SaveClassTrainer()
    local visit = PR.ReadClassTrainer()
    if not (visit and PR.myGUID and time) then return false end
    visit.at = time()                      -- a visit not renewed in PR.TRAINER_KEEP_DAYS is dropped (Settings.lua)
    local all = {}
    for guid, v in pairs(PR.Setting("trainer") or {}) do all[guid] = v end
    all[PR.myGUID] = visit
    return PR.SetSetting("trainer", all)
end

-- The spells this player has the level for and hasn't learned, from the last visit's list, by level then name; and
-- the visit. nil, why when it is unknown.
local function Unlearned()
    local trainer = PR.Setting("trainer")
    local visit = trainer and PR.myGUID and trainer[PR.myGUID]
    if not visit then return nil, "x" end
    local ranks = Spellbook()
    if not ranks then return nil, "unknown-api" end
    local level = UnitLevel("player")
    if PR.Secret(level) then return nil, "unknown-secret" end
    local out = {}
    for _, s in ipairs(visit.spells or {}) do
        if (s.level or 0) <= (tonumber(level) or 0) and not Learned(ranks, s) then out[#out + 1] = s end
    end
    table.sort(out, function(a, b)
        if a.level ~= b.level then return a.level < b.level end
        return a.name .. a.rank < b.name .. b.rank
    end)
    return out, visit
end

-- "<available>_<visit level>_<lowest level of a spell that came in after the visit, or ->": "5_16_18", "2_24_-";
-- "x" before this character's first class trainer visit AllSet saw (not unknown: the game wasn't asked yet)
local function ReadTrainer()
    local list, visit = Unlearned()
    if not list then return visit end
    local new
    for _, s in ipairs(list) do
        if s.level > visit.level and (not new or s.level < new) then new = s.level end
    end
    return ("%d_%d_%s"):format(#list, visit.level, new or "-")
end
-- { known = false, seen = false } before a visit AllSet saw, { known = false } when the game didn't say, or
-- { known = true, count, visit, new (nil when no spell came in after the visit) }
local function DecodeTrainer(value)
    if value == "x" then return { known = false, seen = false } end
    local count, visit, new = (value or ""):match("^(%d+)_(%d+)_([%d%-]+)$")
    if not count then return { known = false } end
    return { known = true, count = tonumber(count), visit = tonumber(visit), new = tonumber(new) }
end

-- The spells row: each spell of the trainer row, by level: "<level>:<cost in copper>:<name>:<rank>:<icon file ID>",
-- comma-separated: "18:1800:Frostbolt:Rank 4:135846,24:5000:Fireball:Rank 5:". The icon is empty when the trainer
-- gave none (a visit saved before icons were kept). "," ":" and ";" are left out of names. "-" for none, "x" before a
-- visit AllSet saw.
local function Clean(text) return (text:gsub("[,:;]", "")) end
local function ReadTrainerList()
    local list, visit = Unlearned()
    if not list then return visit end
    if #list == 0 then return "-" end
    local parts = {}
    for i, s in ipairs(list) do
        parts[i] = ("%d:%d:%s:%s:%s"):format(s.level, s.cost or 0, Clean(s.name), Clean(s.rank), s.icon or "")
    end
    return table.concat(parts, ",")
end
-- { known = false } or { known = true, spells = { { level, cost, name, rank, icon (nil when not given) } } }
local function DecodeTrainerList(value)
    if value == "x" then return { known = false, seen = false } end
    if value == "-" then return { known = true, spells = {} } end
    local spells = {}
    for level, cost, name, rank, icon in (value or ""):gmatch("(%d+):(%d+):([^:,]+):([^:,]*):?([^:,]*)") do
        spells[#spells + 1] = { level = tonumber(level), cost = tonumber(cost), name = name, rank = rank,
                                icon = tonumber(icon) }
    end
    if #spells == 0 then return { known = false } end
    return { known = true, spells = spells }
end

-- Weapon skills (Holger, 4 Dec 2026): which weapon skills this player knows, Shield and Dual Wield too (the details
-- panel's Weapon skills bar counts the weapons; the paper doll reads the ranged ones, Shield and Dual Wield for the
-- slots a player can fill). Read from the proficiency spells (WoW Forever 1.60.1 keeps Classic's IDs; to check in
-- game), one bit per skill in PR.WEAPON_SKILLS' order, in base 36: "2u9r"; "0" for none. A later AllSet that adds a
-- skill takes a new key. Weapon masters teach the weapons for 10s each, Polearms for 1g from level 20; Wands come with
-- the class (Mage, Priest, Warlock) and Shield and Dual Wield from the class trainer.
PR.WEAPON_SKILLS = {
    { code = "1ha", name = "One-Handed Axes", spell = 196, cost = 1000 },
    { code = "2ha", name = "Two-Handed Axes", spell = 197, cost = 1000 },
    { code = "1hm", name = "One-Handed Maces", spell = 198, cost = 1000 },
    { code = "2hm", name = "Two-Handed Maces", spell = 199, cost = 1000 },
    { code = "1hs", name = "One-Handed Swords", spell = 201, cost = 1000 },
    { code = "2hs", name = "Two-Handed Swords", spell = 202, cost = 1000 },
    { code = "pol", name = "Polearms", spell = 200, cost = 10000, level = 20 },
    { code = "sta", name = "Staves", spell = 227, cost = 1000 },
    { code = "dag", name = "Daggers", spell = 1180, cost = 1000 },
    { code = "fis", name = "Fist Weapons", spell = 15590, cost = 1000 },
    { code = "bow", name = "Bows", spell = 264, cost = 1000 },
    { code = "cbw", name = "Crossbows", spell = 5011, cost = 1000 },
    { code = "gun", name = "Guns", spell = 266, cost = 1000 },
    { code = "thr", name = "Thrown", spell = 2567, cost = 1000 },
    { code = "wnd", name = "Wands", spell = 5009 },
    { code = "shd", name = "Shield", spell = 9116 },
    { code = "dw", name = "Dual Wield", spell = 674 },
}
PR.WEAPON_SKILL_BY_CODE = {}
for _, w in ipairs(PR.WEAPON_SKILLS) do PR.WEAPON_SKILL_BY_CODE[w.code] = w end
-- The weapons each class can use, the ones it starts with too (Wowhead's and LFCarry's WoW Forever weapon master
-- guides, 4 Dec 2026; Druid Polearms left out: the guides disagree). The details panel's bar counts these.
PR.WEAPON_CLASSES = {
    WARRIOR = { "1ha", "2ha", "1hm", "2hm", "1hs", "2hs", "pol", "sta", "dag", "fis", "bow", "cbw", "gun", "thr" },
    PALADIN = { "1ha", "2ha", "1hm", "2hm", "1hs", "2hs", "pol" },
    HUNTER = { "1ha", "2ha", "1hs", "2hs", "pol", "sta", "dag", "fis", "bow", "cbw", "gun", "thr" },
    ROGUE = { "1ha", "1hm", "1hs", "dag", "fis", "bow", "cbw", "gun", "thr" },
    SHAMAN = { "1ha", "2ha", "1hm", "2hm", "sta", "dag", "fis" },
    DRUID = { "1hm", "2hm", "sta", "dag", "fis" },
    PRIEST = { "1hm", "sta", "dag", "wnd" },
    MAGE = { "1hs", "sta", "dag", "wnd" },
    WARLOCK = { "1hs", "sta", "dag", "wnd" },
}
-- The weapon masters of each faction and what each teaches (the same guides)
PR.WEAPON_MASTERS = {
    Alliance = {
        { name = "Buliwyf Stonehand", city = "Ironforge", teaches = { "1ha", "2ha", "1hm", "2hm", "fis", "gun" } },
        { name = "Woo Ping", city = "Stormwind", teaches = { "1hs", "2hs", "pol", "sta", "dag", "cbw" } },
        { name = "Bixi Wobblebonk", city = "Ironforge", teaches = { "dag", "cbw", "thr" } },
        { name = "Ilyenia Moonfire", city = "Darnassus", teaches = { "sta", "dag", "fis", "bow", "thr" } },
    },
    Horde = {
        { name = "Sayoc", city = "Orgrimmar", teaches = { "1ha", "2ha", "sta", "dag", "fis", "bow", "thr" } },
        { name = "Archibald", city = "Undercity", teaches = { "1hs", "2hs", "pol", "dag", "cbw" } },
        { name = "Ansekhwa", city = "Thunder Bluff", teaches = { "1hm", "2hm", "sta", "gun" } },
        { name = "Hanashi", city = "Orgrimmar", teaches = { "1ha", "2ha", "sta", "bow", "thr" } },
    },
}

-- A class's weapons (PR.WEAPON_CLASSES) against a decoded weaponSkills row: how many it knows, how many the class
-- can use, and the ones it lacks in PR.WEAPON_SKILLS' order. nil for a class AllSet has no list for.
function PR.WeaponSkillCounts(classFile, row)
    local list = PR.WEAPON_CLASSES[classFile or ""]
    if not (list and row and row.known) then return nil end
    local have, missing = 0, {}
    for _, w in ipairs(PR.WEAPON_SKILLS) do
        for _, code in ipairs(list) do
            if code == w.code then
                if row.skills[code] then have = have + 1 else missing[#missing + 1] = w end
            end
        end
    end
    return have, #list, missing
end
-- Where to learn the missing weapons (a list from PR.WeaponSkillCounts): the fewest weapon masters of the faction,
-- the one who teaches the most of them first (ties: PR.WEAPON_MASTERS' order), each { master, skills } in
-- PR.WEAPON_SKILLS' order; a weapon no master of the faction teaches (Wands) in a last entry without a master.
-- Without a known faction, one entry without a master.
function PR.WeaponRoute(missing, faction)
    local masters = PR.WEAPON_MASTERS[faction or ""] or {}
    local left = {}
    for _, w in ipairs(missing) do left[w.code] = w end
    local route = {}
    while true do
        local best, bestN = nil, 0
        for _, m in ipairs(masters) do
            local n = 0
            for _, code in ipairs(m.teaches) do if left[code] then n = n + 1 end end
            if n > bestN then best, bestN = m, n end
        end
        if not best then break end
        local skills = {}
        for _, w in ipairs(missing) do
            for _, code in ipairs(best.teaches) do
                if code == w.code and left[code] then skills[#skills + 1] = w; left[code] = nil end
            end
        end
        route[#route + 1] = { master = best, skills = skills }
    end
    local rest = {}
    for _, w in ipairs(missing) do if left[w.code] then rest[#rest + 1] = w end end
    if #rest > 0 then route[#route + 1] = { skills = rest } end
    return route
end

local function ReadWeaponSkills()
    local isKnown = C_SpellBook and C_SpellBook.IsSpellKnown
    if not isKnown then return "unknown-api" end
    local mask, bit = 0, 1
    for _, w in ipairs(PR.WEAPON_SKILLS) do
        if isKnown(w.spell) then mask = mask + bit end
        bit = bit * 2
    end
    return PR.ToBase36(mask)
end
-- { known = false } when the game didn't say, else { known = true, skills = { ["bow"] = true, ... } }
local function DecodeWeaponSkills(value)
    local mask = type(value) == "string" and value ~= "unknown" and value:match("^[0-9a-z]+$") and tonumber(value, 36)
    if not mask then return { known = false } end
    local set = {}
    for _, w in ipairs(PR.WEAPON_SKILLS) do
        if mask % 2 == 1 then set[w.code] = true end
        mask = math.floor(mask / 2)
    end
    return { known = true, skills = set }
end

PR.ITEMS = {
    { name = "addons", key = "a",
      what = "Every installed add-on: folder name, state, and its group (module, library, or version and title)",
      read = ReadAddOns, decode = DecodeAddOns },
    { name = "unspentTalentPoints", key = "t", what = "How many talent points are unspent, or unknown", inline = true,
      read = ReadUnspentTalentPoints, decode = function(value) return tonumber(value) end },
    { name = "space", key = "s", what = "Free and total slots of the normal bags, and of each type of special bag", frequent = true,
      read = ReadBags, decode = DecodeBags },
    { name = "equipment", key = "e", what = "Every equipped item: slot, item ID, item level and durability",
      frequent = true, read = ReadEquipment, decode = DecodeEquipment },
    { name = "reagents", key = "r", what = "How many of the class's one reagent this player carries (no row for other classes)",
      inline = true, frequent = true, read = ReadReagents, decode = DecodeReagents },
    { name = "food", key = "f", what = "How many items of buff food, plain food, drinks, health and mana potions fit the player's level",
      frequent = true, read = ReadFood, decode = DecodeFood },
    { name = "petFood", key = "p", what = "How many items a hunter's pet eats and still likes (no row for other classes)",
      inline = true, frequent = true, read = ReadPetFood, decode = DecodePetFood },
    { name = "bagList", key = "b", what = "Each bag: its item ID, free and total slots, and a special bag's type",
      frequent = true, onDemand = true, read = ReadBagList, decode = DecodeBagList },
    { name = "bagContents", key = "c", what = "What is in each bag: every slot's item ID, stack count and random suffix",
      frequent = true, onDemand = true, read = ReadBagContents, decode = DecodeBagContents },
    { name = "foodList", key = "l", what = "Each food, drink, potion and Healthstone in the bags: count, kind and why it doesn't count",
      frequent = true, onDemand = true, read = ReadFoodList, decode = DecodeFoodList },
    { name = "pawn", key = "w", what = "The equipment slots an item in the bags is a Pawn upgrade for, or no Pawn",
      inline = true, frequent = true, read = ReadUpgrades, decode = DecodeUpgrades },
    { name = "trainer", key = "n",
      what = "The level of the last class trainer visit, how many trainer spells this player has the level for "
          .. "and hasn't learned, and the lowest level of one that came in after the visit",
      inline = true, frequent = true, read = ReadTrainer, decode = DecodeTrainer },
    { name = "spells", key = "x",
      what = "Each trainer spell this player has the level for and hasn't learned: level, cost, name, rank, icon",
      frequent = true, onDemand = true, read = ReadTrainerList, decode = DecodeTrainerList },
    { name = "weaponSkills", key = "k", what = "Which weapon skills this player knows, Shield and Dual Wield too",
      inline = true, frequent = true, read = ReadWeaponSkills, decode = DecodeWeaponSkills },
    { name = "talents", key = "g",
      what = "The talent trees: each tab's name, icon and points, every talent's place, rank, spell and arrows",
      onDemand = true, read = ReadTalents, decode = DecodeTalents },
}

PR.ITEM_BY_NAME = {}
for _, item in ipairs(PR.ITEMS) do PR.ITEM_BY_NAME[item.name] = item end
-- By key, as messages name them; an item added later (a test's made-up item) is found too
PR.ITEM_BY_KEY = setmetatable({}, { __index = function(_, key)
    for _, item in ipairs(PR.ITEMS) do if item.key == key then return item end end
end })

-- Every item's value can be "unknown" when the game doesn't give it, with why after a hyphen when this client knows:
-- "unknown-api" (the game has no API for it), "unknown-secret" (a secret value, Midnight's restricted content),
-- "unknown-locale" (read from item text, and PR.TOOLTIP_WORDS has no words for the client's language). The reason
-- travels with the value and its
-- fingerprint; decoders see plain "unknown". PR.UNKNOWN_WHY has the panel's words; a reason not in it (a newer
-- AllSet's) reads like plain "unknown".
PR.UNKNOWN_WHY = { [""] = "the game didn't say", api = "the game has no API for it", secret = "secret value",
                   locale = "game not in English or German" }
-- The decoded value, and why it is unknown ("" when the reason isn't given) or nil when it isn't
function PR.DecodeRow(item, raw)
    local why = type(raw) == "string" and raw:match("^unknown%-?([%w]*)$")
    if why then return item.decode("unknown"), why end
    return item.decode(raw), nil
end

-- A 6-character fingerprint of a value: the same value always gives the same fingerprint, on every
-- client and across reloads. Two 32-bit string hashes, 18 bits of each, in 64 safe characters.
local DIGITS = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_"
function PR.Fingerprint(s)
    local h1, h2 = 5381, 0
    for i = 1, #s do
        local c = s:byte(i)
        h1 = (h1 * 33 + c) % 4294967296
        h2 = (c + h2 * 65599) % 4294967296
    end
    local out = {}
    for _, h in ipairs({ h1 % 262144, h2 % 262144 }) do
        for _ = 1, 3 do
            local d = h % 64
            out[#out + 1] = DIGITS:sub(d + 1, d + 1)
            h = (h - d) / 64
        end
    end
    return table.concat(out)
end

-- This client's own rows: { [name] = { value, fp } }, read again when Refresh is called
local own = {}
function PR.OwnRow(name)
    if not own[name] then
        local item = PR.ITEM_BY_NAME[name]
        local value = item.read()        -- nil: this player has no such row (reagents for a Warrior)
        local fp = value
        if value ~= nil and not item.inline then fp = PR.Fingerprint(value) end
        own[name] = { value = value, fp = fp }
    end
    return own[name]
end

-- Read rows again (only this one when a name is given); returns true if a fingerprint changed. A read that comes back
-- "unknown-secret" (the game hides a value in combat or an encounter) keeps the last row known: hidden for now isn't a
-- new value, and announcing it would replace a good row on every other client with Unknown. Such a row is held
-- (PR.OwnRowsHeld) and read again after combat and with the items still loading.
local held = {}          -- [name] = true: the last read was secret, the row before it is kept
function PR.RefreshOwnRows(only)
    local changed = false
    for _, item in ipairs(PR.ITEMS) do
        if not only or only == item.name then
            local before = own[item.name]
            own[item.name] = nil
            local now = PR.OwnRow(item.name)
            held[item.name] = nil
            if type(now.value) == "string" and now.value:match("^unknown%-secret") and before
               and type(before.value) == "string" and not before.value:match("^unknown") then
                own[item.name], held[item.name] = before, true
            elseif now.fp ~= (before and before.fp) then
                changed = true
            end
        end
    end
    return changed
end

-- True while a row is held because the game hid its values at the last read
function PR.OwnRowsHeld() return next(held) ~= nil end

-- Read the frequent rows again (bags, equipment, reagents, food and potions, pet food); returns true if a fingerprint changed
function PR.RefreshFrequentRows()
    local changed = false
    for _, item in ipairs(PR.ITEMS) do
        if item.frequent and PR.RefreshOwnRows(item.name) then changed = true end
    end
    return changed
end

-- The fingerprints field of an answer, hello or F message (Messages.lua): "addons=k7Qx2m", one entry per item
function PR.OwnFingerprints()
    local list = {}
    for _, item in ipairs(PR.ITEMS) do
        local fp = PR.OwnRow(item.name).fp
        if fp then list[#list + 1] = { item.name, fp } end
    end
    return PR.EncodeFingerprints(list)
end
