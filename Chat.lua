-- Layer: presentation
-- AllSet: the chat's words: how long a player has been offline (the badge tooltip, the details panel), the commands'
-- help and the whisper invite. AllSet writes no other chat line (Holger, 9 Dec 2026: no result line, no player lines,
-- no [Post to group]); the commands' own answers are in Core.lua. The whisper invite (Holger, 16 Dec 2026, project
-- files whisper-invite/decision.md) only fills your own chat box on a click: you press Enter or Escape, AllSet never
-- sends it.
local _, ns = ...
local PR = ns.PR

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

-- The whisper invite: a click on "No AllSet" (a party column's header, the details panel's third line) opens your chat
-- box with a whisper to that player (game.name, "Thorlas-Verringtan": the name whispers reach, PR.FullName) asking them
-- to install AllSet. Holger's text, 16 Dec 2026; this is its one place.
PR.WHISPER_INVITE = "Please install AllSet from CurseForge so I can check if we're ready. Thanks!"
-- What goes into the chat box: "/w Dax-Stonehew Please install ..." (nil without a name: unknown or secret)
function PR.WhisperInviteText(guid)
    local name = PR.Get(guid, "game.name")
    if type(name) ~= "string" or PR.Secret(name) or name == "" then return nil end
    return "/w " .. name .. " " .. PR.WHISPER_INVITE
end
-- Opens your chat box with the whisper to that player; true when it did. Sends nothing and writes no chat line.
function PR.WhisperInvite(guid)
    local text = PR.WhisperInviteText(guid)
    local open = PR.GameAPI.OpenChat
    if not (text and open) then return false end
    open(text)
    return true
end
-- The hover's footer on "No AllSet": what a click does, the player by their first name ("Dax")
function PR.WhisperInviteHint(guid)
    local name = PR.Get(guid, "game.displayName") or PR.Get(guid, "game.name")
    local first = type(name) == "string" and not PR.Secret(name) and name:match("^[^%s%-]+") or "them"
    return ('Click "No AllSet": your chat box opens with a whisper asking %s to install AllSet.'):format(first)
end

-- No settings here (Holger, 4 Dec 2026): they come back in a config UI. Every player uses the defaults until then.
local HELP = {
    { "/allset", "check the group now: the badges and details panels show the result" },
    { "/allset dungeons", "the dungeons for your party's levels and how ready it is for each" },
    { "/allset changelog", "what changed for players in each version" },
    { "/allset errors", "the errors AllSet caught while it ran by itself (for a bug report)" },
}

-- The errors AllSet caught (PR.Guard, Util.lua): each one's place, how often and its text, newest last
function PR.PrintErrors()
    if #PR.errors == 0 then PR.Print("no errors caught"); return end
    PR.Print(("%d errors caught, %d different"):format(PR.errorCount, #PR.errors))
    for _, e in ipairs(PR.errors) do
        DEFAULT_CHAT_FRAME:AddMessage(("%s (%dx): %s"):format(e.name, e.count, e.text))
    end
end

function PR.PrintHelp()
    PR.Print("commands")
    for _, l in ipairs(HELP) do DEFAULT_CHAT_FRAME:AddMessage(l[1] .. "  |cffc8c8c8" .. l[2] .. "|r") end
end
