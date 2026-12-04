-- AllSet: add-ons. This client's state per add-on (read for its addons row, Items.lua), setting the required list
-- (a setting of the required-addons rule, Rules.lua; no command since Holger, 4 Dec 2026: a config UI will), and the wording.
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
-- The list
---------------------------------------------------------------------------
-- The list changed: the rule judges the rows this client already holds again; nothing is sent
PR.requiredStamp = 0       -- counts changes to the list, so the details panel's AddOns list knows to make its text again

-- Replace the required list (folder names); for the config UI to come, and the tests
function PR.SetRequired(names)
    local list = PR.Required()
    for i = #list, 1, -1 do list[i] = nil end
    for i, n in ipairs(names) do list[i] = n end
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
