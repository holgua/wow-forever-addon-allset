-- Layer: interface
-- AllSet's interface (Holger, 8 Dec 2026: "AllSet exposes information generically through a defined interface, an
-- API, if you will"): the only global AllSet makes for other code, `_G.AllSet`; PR stays private to AllSet's files.
-- It offers what AllSet has, by group, never who asks: its version, the session, the players as the cache holds them,
-- the checks, the network, the windows, the places that take the mouse, the performance report, static data and the
-- game seam.
--
-- Each group is a list of names, forwarded to PR at the moment one is looked up (re-exports, Holger, 8 Dec 2026: "simply
-- forwarding ... to the right location (pointers)"): nothing is copied, so a value that changes while playing (a window
-- made on first use, the last check, the network counts) is never stale. A name not on a group's list gives nil;
-- writing into the interface is refused. Loaded after every other file of AllSet, so it may read every layer.
-- The interface is the one place in AllSet that may hold names AllSet itself doesn't use (tests/areas/layers.py).
local _, ns = ...
local PR = ns.PR

local function Refuse(_, key) error(("AllSet's interface is read only (%s)"):format(tostring(key)), 2) end

-- A group: a lookup of a listed name answers PR's value of that moment
local function Group(names)
    local listed = {}
    for _, n in ipairs(names) do listed[n] = true end
    return setmetatable({}, {
        __index = function(_, key) if listed[key] then return PR[key] end end,
        __newindex = Refuse,
        __metatable = names,        -- getmetatable() gives the group's names (the tests list them)
    })
end

local groups = {
    -- The helpers: a text without colour codes, a secret value (unknown)
    Text = Group({ "PlainText", "Secret", "WHISPER_INVITE", "WhisperInviteText" }),
    -- This session: who you are, whether you checked, the check running or the last one, combat, the game's
    -- restricted content, the roster, the group's chat channel, the saved settings (read, and set back)
    Session = Group({ "myGUID", "hasChecked", "check", "inCombat", "lockdownAt", "StartCheck", "RefreshSelf",
                      "Roster", "GroupChannel", "Setting", "SetSetting" }),
    -- Every player's values as the cache holds them; the fingerprint of a row's text
    Players = Group({ "EachPlayer", "HasPlayer", "Get", "Row", "RowStatus", "Peek", "EachEntry", "Uncounted", "Gear",
                      "SlotName", "Fingerprint", "HearthMinutes", "cacheReads", "cacheWrites", "lastWriteAt",
                      "lastWriteGUID", "lastWriteKey" }),
    -- The checks and readiness as the panel shows them, and the colours of the grades
    Checks = Group({ "State", "Look", "Check", "CHECKS", "WeaponSkillCounts", "READINESS_TIP", "ReadinessGradeFor", "GRADE_BAR",
                     "GRADE_TEXT", "BadgeTooltipLines", "PartyQuests", "QuestFilterOn", "SetQuestFilter", "QUEST_FILTERS" }),
    -- The group table on the wire: the send queue and its allowance, rows on their way, asks, watch leases, the counts,
    -- the messages' prefix, encoder and decoder
    Network = Group({ "Allowance", "EachRowArriving", "NetLoad", "NetSeconds", "PartsArriving", "QueueOldest",
                      "QueueSize", "QueuedKinds", "net", "AskOnDemand", "AskState", "SyncRecord", "WatchLeases",
                      "MESSAGE_BY_TYPE", "PREFIX", "Encode", "Decode", "EncodeFingerprints", "DecodeFingerprints" }),
    -- The game seam (Util.lua): the list of the game's functions AllSet reaches through it, a function put in for one
    -- of them or the game's own put back (SetGameAPI(name, nil)), an event raised to AllSet as the game would
    Game = Group({ "GAME_API", "SetGameAPI", "GameEvent" }),
    -- AllSet's windows and buttons: open, close, refresh, the frame (made on first use)
    Windows = Group({ "ShowOwnDetailsPanel", "ShowDetailsPanel", "HideDetailsPanel", "RefreshDetailsPanel",
                      "detailsPanel", "ToggleBagWindow", "bagWindow", "ToggleTalentWindow", "talentWindow",
                      "ShowPartyPanel", "HidePartyPanel", "TogglePartyPanel", "RefreshPartyPanel", "partyPanel",
                      "ToggleQuestPanel", "QuestPanelShows", "QuestPanelModel", "RefreshQuestPanel", "questPanel",
                      "ToggleBossPanel", "BossPanelShows", "BossPanelModel", "bossPanel",
                      "PartyPanelPlayers", "ShowDungeonPanel", "HideDungeonPanel", "ToggleDungeonPanel",
                      "RefreshDungeonPanel", "dungeonPanel", "DungeonPanelPlayers", "DungeonPanelTiles",
                      "DungeonPanelBands", "DungeonBandFolded", "DungeonPanelSelected", "DungeonTileRating",
                      "DungeonDetailsDrawn", "ShowWindowTab", "HideWindow", "ToggleWindowTab", "ToggleWindow",
                      "WindowTab", "WindowTabButtons", "WINDOW_TABS",
                      "ShowChangelog", "HideChangelog", "RefreshChangelog", "changelogWindow", "CharacterTab",
                      "CharacterSideTabs", "ForeverTabMetrics", "MinimapButton", "ShowTooltip", "BadgeFor",
                      "DollFrameSource",
                      "RefreshSpellIcons", "RefreshTalentNames", "MotionIdle", "HeaderArt", "BAR_H" }),
    -- Everything that takes the mouse (the list, each place's hover and click), where a frame sits on screen, the
    -- tooltips as drawn (the game's and AllSet's own, the hovers' overlay and measurements)
    Places = Group({ "Mouse", "MouseScrollBar", "mouseListed", "MouseLight", "MouseLights", "ScreenRect", "TooltipLines", "TooltipTextRect",
                     "ShownTip", "HideTips", "TipOwnedBy", "HoverTip", "HoverOverlay", "HoverFonts", "HOVER" }),
    -- This client's framerate and latency
    Performance = Group({ "PerfReport" }),
    -- Static data: the shared items, why a value is unknown, the equipment slots, class reagents, who sends a fight row, the game's
    -- slot frames; the bosses' texts handed over (AllSet_Bosses, loaded on demand)
    Data = Group({ "SetBossTexts", "ITEMS", "UNKNOWN_WHY", "EQUIPMENT_SLOTS", "REAGENTS", "FIGHT_CLASSES", "GAME_SLOT",
                   "GEAR_SLOT_ATLAS" }),
}

local groupNames = { "Version" }
for name in pairs(groups) do groupNames[#groupNames + 1] = name end
table.sort(groupNames)

_G.AllSet = setmetatable({}, {
    __index = function(_, key)
        if key == "Version" then return PR.VERSION end
        return groups[key]
    end,
    __newindex = Refuse,
    __metatable = groupNames,       -- getmetatable() gives the version and the groups' names
})
