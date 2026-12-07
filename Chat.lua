-- Layer: presentation
-- AllSet: the chat lines: the result of a check (only you see it), the lines [Post to group] sends, one player's line
-- after an automatic check, what a player breaks in words, how long a player has been offline, the commands' help.
-- Nothing is ever cut short: long name lists go over several lines. Moved here from Core.lua (layers review F2,
-- 7 Dec 2026); Core.lua runs the check and sends the lines.
local _, ns = ...
local PR = ns.PR

local LINE_MAX = 255        -- longest line the game sends to group chat
local CHAT_TAG = "AllSet: "
PR.CHAT_TAG = CHAT_TAG
local GET_IT = "Get it on CurseForge: search AllSet, game version WoW Forever."

-- How long an offline player has been offline, in words (the badge tooltip, the details panel): "Offline for 28 min",
-- "Offline for 1 h 5 min", "Offline for less than 1 min"; just "Offline" when this client didn't see them go offline
-- (offline since before it joined or loaded), so how long is unknown. Also the whole minutes, for a window's stamp
-- (false without them). nil for a player who isn't offline.
function PR.OfflineText(guid)
    if PR.Get(guid, "game.status") ~= "offline" then return nil end
    local updatedAt, enteredAt = PR.UpdatedAt(guid, "game.status")
    if not (updatedAt and enteredAt and updatedAt > enteredAt) then return "Offline", false end
    local m = math.floor(math.max(0, GetTime() - updatedAt) / 60)
    if m < 1 then return "Offline for less than 1 min", m end
    if m < 60 then return "Offline for " .. m .. " min", m end
    return ("Offline for %d h %d min"):format(math.floor(m / 60), m % 60), m
end

-- What one player breaks, for chat: { list = every violation in the checks' order (Rules.lua; since 7 Dec 2026 every
-- red value on the details panel is one), problems = add-on problems or nil, points = unspent talent points or nil,
-- durability = the durability violation or nil, reagent = the reagent they carry none of or nil }, or nil when they
-- break nothing
function PR.NotReadyInfo(guid)
    local list = {}
    for _, v in ipairs(PR.Violations(guid)) do
        if v.rule ~= "has-allset" then list[#list + 1] = v end
    end
    if #list == 0 then return nil end
    local info = { list = list }
    for _, v in ipairs(list) do
        if v.rule == "required-addons" then info.problems = v.problems
        elseif v.rule == "unspent-talent-points" then info.points = v.points
        elseif v.rule == "durability" then info.durability = v
        elseif v.rule == "reagents" then info.reagent = v.label end
    end
    return info
end

-- "Condition 25% (min. 30%)": the whole character's, as the details panel shows it (Holger, 5 Dec 2026; "Chest at 18%
-- durability" or "Hands, Feet broken" until then)
function PR.DurabilityText(v)
    return ("Condition %d%% (min. %d%%)"):format(v.condition, v.min)
end

-- "2 unspent talent points", "1 unspent talent point"
function PR.TalentPointsText(n)
    return n .. (n == 1 and " unspent talent point" or " unspent talent points")
end

-- What a chat line tells a player to do about an add-on, by its letter (PR.ADDON_STATES)
local ADDON_TELL = {
    O = "turn on %s in the AddOns menu",
    M = "install %s",
    V = "update %s",
    D = "install the add-ons %s needs",
    B = "turn on the add-ons %s needs in the AddOns menu",
    E = "reinstall %s",
}
local TELL_UNKNOWN = "reinstall %s"         -- a letter from a newer AllSet

-- "BugSack: Disabled, Details: Missing"
local function ProblemText(probs)
    local parts = {}
    for _, x in ipairs(probs) do parts[#parts + 1] = x.name .. ": " .. PR.AddOnStateInfo(x.letter).label end
    return table.concat(parts, ", ")
end

-- The paper doll's red slots: "Wrists 12%, Shoulders 20% (min. 30%), Legs empty"; the names alone for what to do
local function SlotsText(v, names)
    local parts, worn = {}, 0
    for _, e in ipairs(v.slots) do
        if e.condition then
            worn = worn + 1
            parts[#parts + 1] = names and PR.SlotName(e.slot) or ("%s %d%%"):format(PR.SlotName(e.slot), e.condition)
        end
    end
    if worn > 0 and not names then parts[#parts] = parts[#parts] .. (" (min. %d%%)"):format(v.min) end
    return parts
end
local function EmptySlots(v)
    local out = {}
    for _, e in ipairs(v.slots) do if not e.condition then out[#out + 1] = PR.SlotName(e.slot) end end
    return out
end
-- "2 new spells", "1 new spell", "new spells" (an older AllSet sends no count)
local function NewSpellsText(n)
    if not n then return "new spells" end
    return n .. (n == 1 and " new spell" or " new spells")
end

-- One violation in words for the summary line, the details as the panel shows them with the limit they break
-- (Holger, 7 Dec 2026: every red value is a reason): "Bags 3 / 36 free (min. 8 free)", "Buff food 0 (min. 5)"
local TEXT = {
    ["required-addons"] = function(v) return ProblemText(v.problems) end,
    ["unspent-talent-points"] = function(v) return PR.TalentPointsText(v.points) end,
    durability = function(v) return PR.DurabilityText(v) end,
    reagents = function(v) return "no " .. v.label end,
    framerate = function(v) return ("Framerate %d fps (min. %d)"):format(v.value, v.min) end,
    network = function(v) return ("Network %d ms (max. %d)"):format(v.value, v.max) end,
    ["spells-to-learn"] = function(v) return NewSpellsText(v.new) end,
    bags = function(v) return ("Bags %d / %d free (min. %d free)"):format(v.free, v.total, v.minFree) end,
    items = function(v)
        local parts = SlotsText(v)
        for _, n in ipairs(EmptySlots(v)) do parts[#parts + 1] = n .. " empty" end
        return table.concat(parts, ", ")
    end,
}
local function SupplyText(v) return ("%s %d (min. %d)"):format(v.label, v.count or 0, v.min) end
local function ViolationText(v) return (TEXT[v.rule] or SupplyText)(v) end

-- "BugSack: Disabled, 2 unspent talent points, no Ankh"
function PR.NotReadyText(info)
    local parts = {}
    for _, v in ipairs(info.list) do parts[#parts + 1] = ViolationText(v) end
    return table.concat(parts, ", ")
end

-- One player's line after an automatic check, or after they changed a row on their own
function PR.PlayerLine(guid, required)
    if not PR.typed then return end                      -- chat lines only for the player who checks
    local name = PR.Get(guid, "game.displayName") or "?"
    local allset = PR.Get(guid, "allset.state")
    local v = PR.NotReadyInfo(guid)
    if allset == "yes" and v then
        local text = PR.NotReadyText(v)          -- "no Ankh" starts a sentence here: "No Ankh"
        PR.Print(name .. " has AllSet. " .. text:sub(1, 1):upper() .. text:sub(2) .. ". " .. PR.PostLink())
    elseif allset == "yes" then
        PR.Print(name .. (required and " has AllSet and the required add-ons." or " has AllSet."))
    elseif allset == "no" then
        PR.Print(name .. " doesn't have AllSet. " .. PR.PostLink())
    end
end

function PR.PostLink() return "|Haddon:AllSet:post|h|cff71d5ff[Post to group]|r|h" end

-- "Cira Moonwhisper (BugSack: Disabled, Details: Missing)"
local function NotReadyText(list)
    local parts = {}
    for _, x in ipairs(list) do parts[#parts + 1] = x.name .. " (" .. PR.NotReadyText(x) .. ")" end
    return table.concat(parts, ", ")
end

-- Only you see this line
function PR.SummaryLine(s)
    local andAddOns = (s.required > 0 and #s.notready == 0 and #s.checking == 0) and " and the required add-ons" or ""
    if #s.missing == 0 and #s.offline == 0 and #s.notready == 0 and #s.checking == 0 then
        return ("all %d have AllSet%s."):format(s.total, andAddOns)
    end
    local parts = {}
    if #s.missing == 0 and #s.offline == 0 and s.installed == s.total then
        parts[1] = ("all %d have AllSet."):format(s.total)
    else
        parts[1] = ("%d of %d have AllSet%s."):format(s.installed, s.total, andAddOns)
    end
    if #s.missing > 0 then parts[#parts + 1] = "Not installed: " .. table.concat(s.missing, ", ") .. "." end
    if #s.notready > 0 then parts[#parts + 1] = "Not ready: " .. NotReadyText(s.notready) .. "." end
    if #s.checking > 0 then parts[#parts + 1] = "Checking: " .. table.concat(s.checking, ", ") .. "." end
    if #s.offline > 0 then parts[#parts + 1] = "Offline: " .. table.concat(s.offline, ", ") .. "." end
    if #s.missing > 0 or #s.notready > 0 then parts[#parts + 1] = PR.PostLink() end
    return table.concat(parts, " ")
end

-- Lines of at most 255 characters: head, then the pieces separated by ", ", ending with "."
-- A line that is full ends with "," and the next one starts with next.
local function Wrap(head, pieces, next_)
    local lines, cur = {}, head
    for i, piece in ipairs(pieces) do
        local text = (cur == head and "" or ", ") .. piece .. (i == #pieces and "." or "")
        if cur ~= head and #cur + #text > LINE_MAX - 1 then
            lines[#lines + 1] = cur .. ","
            cur = next_ .. piece .. (i == #pieces and "." or "")
        else
            cur = cur .. text
        end
    end
    lines[#lines + 1] = cur
    return lines
end

-- What a player does about one violation, added to todo (Holger, 7 Dec 2026: every red value is a reason); Framerate
-- and Network have nothing to do on the spot, so their lines say the value
local function Todo(todo, v)
    local r = v.rule
    if r == "required-addons" then
        for _, prob in ipairs(v.problems) do
            -- N: their AllSet is newer than the leader's, nothing for them to do
            if prob.letter == "U" then
                todo[#todo + 1] = "update AllSet"
            elseif prob.letter ~= "N" then
                todo[#todo + 1] = (ADDON_TELL[prob.letter] or TELL_UNKNOWN):format(prob.name)
            end
        end
    elseif r == "unspent-talent-points" then todo[#todo + 1] = "spend " .. PR.TalentPointsText(v.points)
    elseif r == "durability" then todo[#todo + 1] = "repair or replace gear (" .. PR.DurabilityText(v) .. ")"
    elseif r == "reagents" then todo[#todo + 1] = "restock " .. v.label
    elseif r == "spells-to-learn" then todo[#todo + 1] = "learn the " .. NewSpellsText(v.new) .. " at the class trainer"
    elseif r == "bags" then
        todo[#todo + 1] = ("make room in the bags (%d / %d free, min. %d)"):format(v.free, v.total, v.minFree)
    elseif r == "items" then
        local worn, empty = SlotsText(v, true), EmptySlots(v)
        if #worn > 0 then todo[#todo + 1] = "repair or replace " .. table.concat(worn, ", ") end
        if #empty > 0 then todo[#todo + 1] = "fill " .. table.concat(empty, ", ") end
    elseif r == "framerate" or r == "network" then todo[#todo + 1] = ViolationText(v)
    else todo[#todo + 1] = ("restock %s (%d, min. %d)"):format(v.label, v.count or 0, v.min) end
end

-- What each player who isn't set up has to do, in the words the requirements use
local function NotReadyLines(s)
    local lines = {}
    for _, x in ipairs(s.notready) do
        local todo = {}
        for _, v in ipairs(x.list) do Todo(todo, v) end
        local head = CHAT_TAG .. x.name .. ": "
        if #todo > 0 then
            for _, l in ipairs(Wrap(head, todo, head)) do lines[#lines + 1] = l end
        end
    end
    return lines
end

-- What everyone in the group sees after "Post to group": one or more lines, each at most 255 characters
function PR.PostLines(s)
    if #s.missing == 0 and #s.notready == 0 then
        local what = (s.required > 0 and #s.checking == 0) and "AllSet and the required add-ons." or "AllSet."
        if #s.offline > 0 then return { CHAT_TAG .. "everyone online has " .. what } end
        return { CHAT_TAG .. "everyone has " .. what }
    end
    local lines = {}
    if #s.missing > 0 then
        local who = table.concat(s.missing, ", ")
        local one = CHAT_TAG .. who .. (#s.missing == 1 and " doesn't" or " don't") .. " have AllSet yet. " .. GET_IT
        if #one <= LINE_MAX then
            lines[1] = one
        else
            lines = Wrap(CHAT_TAG .. "Not installed yet: ", s.missing, CHAT_TAG)
            lines[#lines + 1] = CHAT_TAG .. GET_IT
        end
    end
    for _, l in ipairs(NotReadyLines(s)) do lines[#lines + 1] = l end
    return lines
end

-- No settings here (Holger, 4 Dec 2026): they come back in a config UI. Every player uses the defaults until then.
local HELP = {
    { "/allset", "check the group now and get the result in chat" },
    { "/allset changelog", "what changed for players in each version" },
    { "/allset selftest", "AllSet checks its own screens and takes a screenshot of each" },
}

function PR.PrintHelp()
    PR.Print("commands")
    for _, l in ipairs(HELP) do DEFAULT_CHAT_FRAME:AddMessage(l[1] .. "  |cffc8c8c8" .. l[2] .. "|r") end
end
