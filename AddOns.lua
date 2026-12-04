-- AllSet: add-ons. This client's state per add-on (read for its addons row, Items.lua), the commands
-- that edit the required list (a setting of the required-addons rule, Rules.lua), and the wording.
local ADDON, ns = ...
local PR = ns.PR

PR.REQUIRED_MAX = 10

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
-- The list
---------------------------------------------------------------------------
local function Installed()
    local list = {}
    local num = API("GetNumAddOns")
    local getInfo = API("GetAddOnInfo")
    if not (num and getInfo) then return list end
    for i = 1, num() do
        local folder, title = getInfo(i)
        if folder then
            title = tostring(title or folder):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            list[#list + 1] = { folder = folder, title = title }
        end
    end
    return list
end

local function Find(part)
    local q = part:lower()
    local exact, found = nil, {}
    local seen = {}
    local function Consider(folder, title)
        local f, t = folder:lower(), title:lower()
        if seen[f] then return end
        if f == q or t == q then exact = folder end
        if f:find(q, 1, true) or t:find(q, 1, true) then found[#found + 1] = folder; seen[f] = true end
    end
    for _, a in ipairs(Installed()) do Consider(a.folder, a.title) end
    -- Add-ons other players in the group have, from the rows this client holds: a leader can require
    -- an add-on they don't use themselves
    for guid in pairs(PR.players) do
        local row = PR.Row(guid, "addons")
        if row then for _, a in ipairs(row.list) do Consider(a.folder, a.folder) end end
    end
    if exact then return { exact } end
    return found
end

local function PrintList()
    local list = PR.Required()
    if #list == 0 then
        PR.Print("No required add-ons. Add one: /allset require <name>")
    else
        PR.Print(("Required add-ons (%d of %d): %s."):format(#list, PR.REQUIRED_MAX, table.concat(list, ", ")))
    end
end
PR.PrintRequired = PrintList

-- The list changed: the rule judges the rows this client already holds again; nothing is sent
PR.requiredStamp = 0       -- counts changes to the list, so the details panel's AddOns list knows to make its text again
local function ListChanged()
    PR.requiredStamp = PR.requiredStamp + 1
    PrintList()
    if PR.check and PR.check.done then PR.last = PR.Summary(PR.check.roster) end
    PR.Changed()
end

function PR.Require(part)
    part = (part or ""):match("^%s*(.-)%s*$")
    if part == "" then return PR.Print("Type the add-on's name or part of it: /allset require <name>") end
    local list = PR.Required()
    if #list >= PR.REQUIRED_MAX then
        return PR.Print(("The list already has %d add-ons. Remove one first: /allset unrequire <name>"):format(PR.REQUIRED_MAX))
    end
    local found = Find(part)
    if #found == 0 then return PR.Print(('No add-on matches "%s", neither yours nor in your group.'):format(part)) end
    if #found > 1 then
        return PR.Print(('Several add-ons match "%s": %s. Type more of the name.'):format(part, table.concat(found, ", ")))
    end
    local name = found[1]
    if name == ADDON then return PR.Print("AllSet itself is always checked.") end
    if name:find("[,:;]") then return PR.Print(('%s can\'t be checked: its folder name contains "," ":" or ";".'):format(name)) end
    for _, n in ipairs(list) do
        if n:lower() == name:lower() then return PR.Print(name .. " is already required.") end
    end
    list[#list + 1] = name
    ListChanged()
end

function PR.Unrequire(part)
    part = (part or ""):match("^%s*(.-)%s*$"):lower()
    local list = PR.Required()
    if part == "" then return PR.Print("Type the add-on's name or part of it: /allset unrequire <name>") end
    local hits = {}
    for i, n in ipairs(list) do
        if n:lower() == part then hits = { i }; break end
        if n:lower():find(part, 1, true) then hits[#hits + 1] = i end
    end
    if #hits == 0 then return PR.Print(('No required add-on matches "%s".'):format(part)) end
    if #hits > 1 then
        local names = {}
        for _, i in ipairs(hits) do names[#names + 1] = list[i] end
        return PR.Print(('Several required add-ons match "%s": %s. Type more of the name.'):format(part, table.concat(names, ", ")))
    end
    table.remove(list, hits[1])
    ListChanged()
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
