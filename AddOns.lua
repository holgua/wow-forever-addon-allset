-- AllSet: add-ons. This client's state per add-on, the addons row (every add-on, grouped, read here and decoded on
-- every other client; schema: Items.lua), setting the required list (a setting of the required-addons rule, Rules.lua;
-- no command, a config UI will), and the wording.
local _, ns = ...
local PR = ns.PR

-- One letter per add-on in the addons row. M is never sent: an add-on that isn't in the row is missing.
-- Labels use the words of the game's AddOns menu.
PR.ADDON_STATES = {
    L = { label = "Loaded" },
    O = { label = "Disabled",            tell = "turn on %s in the AddOns menu" },
    M = { label = "Missing",             tell = "install %s" },
    V = { label = "Out of date",         tell = "update %s" },
    D = { label = "Dependency missing",  tell = "install the add-ons %s needs" },
    B = { label = "Dependency disabled", tell = "turn on the add-ons %s needs in the AddOns menu" },
    E = { label = "Can't load",          tell = "reinstall %s" },
    U = { label = "Unknown, older AllSet" },             -- never sent: the player's AllSet didn't answer
    N = { label = "Unknown, newer AllSet" },             -- never sent: the player's AllSet speaks a newer protocol
}
local UNKNOWN_LETTER = { label = "Not loaded", tell = "reinstall %s" }   -- a letter from a newer AllSet

function PR.AddOnStateInfo(letter) return PR.ADDON_STATES[letter] or UNKNOWN_LETTER end

local function API(name) return (C_AddOns and C_AddOns[name]) or _G[name] end

-- This client's state for one add-on folder name
function PR.AddOnState(name)
    local getInfo = API("GetAddOnInfo")
    if not getInfo then return "E" end
    local ok, folder, _, _, loadable, reason = pcall(getInfo, name)
    if not ok or not folder or reason == "MISSING" then return "M" end
    local isLoaded = API("IsAddOnLoaded")
    if isLoaded and isLoaded(name) then return "L" end
    local getEnable = API("GetAddOnEnableState")
    local enabled = getEnable and getEnable(name, UnitName("player"))
    if reason == "DISABLED" or enabled == 0 then return "O" end
    if reason == "INTERFACE_VERSION" then return "V" end
    if reason == "DEP_MISSING" then return "D" end
    if reason == "DEP_DISABLED" then return "B" end
    if loadable or reason == "DEMAND_LOADED" then return "L" end
    return "E"
end

---------------------------------------------------------------------------
-- The addons row: every add-on, grouped (only this client can read its add-ons' TOC files)
---------------------------------------------------------------------------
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
PR.ReadAddOns, PR.DecodeAddOns = ReadAddOns, DecodeAddOns

---------------------------------------------------------------------------
-- The list
---------------------------------------------------------------------------
-- The list changed: the rule judges the rows this client already holds again; nothing is sent
PR.requiredStamp = 0       -- counts changes to the list, so the details panel's AddOns rows know to count again

-- Replace the required list (folder names); for the config UI to come, and the tests
function PR.SetRequired(names)
    PR.SaveRequired(names)
    PR.requiredStamp = PR.requiredStamp + 1
    if PR.check and PR.check.done then PR.last = PR.Summary(PR.check.roster) end
    PR.Changed()
end

---------------------------------------------------------------------------
-- Wording for chat lines and the panel
---------------------------------------------------------------------------
-- "BugSack: Disabled, Details: Missing"
function PR.ProblemText(probs)
    local parts = {}
    for _, x in ipairs(probs) do parts[#parts + 1] = x.name .. ": " .. PR.AddOnStateInfo(x.letter).label end
    return table.concat(parts, ", ")
end
