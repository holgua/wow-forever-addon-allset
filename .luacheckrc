-- luacheck settings for AllSet (run: luacheck .). Catches stray globals, typos in API names and unused code.
-- The game's Lua: Lua 5.1 without io, debug, package, require, loadfile and dofile, and os with only time, date and
-- clock (the tests' Lua has them all, so luacheck is what keeps AllSet off them)
stds.wow_lua = {
    globals = { _G = { other_fields = true, read_only = false } },
    read_globals = {
        "_VERSION", "assert", "collectgarbage", "error", "gcinfo", "getfenv", "getmetatable", "ipairs",
        "loadstring", "next", "pairs", "pcall", "print", "rawequal", "rawget", "rawset", "select", "setfenv",
        "setmetatable", "tonumber", "tostring", "type", "unpack", "xpcall",
        coroutine = { other_fields = true }, math = { other_fields = true }, string = { other_fields = true },
        table = { other_fields = true }, os = { fields = { "time", "date", "clock" } },
    },
}
std = "wow_lua"
max_line_length = 140
exclude_files = { "tests/", ".release/", ".release-tests/" }
ignore = {
    "212",          -- unused argument: event handlers and hooks receive arguments they don't need
}

-- What AllSet itself puts in the global table
globals = {
    "AllSet",
    "AllSetDB",
    "SLASH_ALLSET1",
    "AllSet_OnAddonCompartmentClick",
    "AllSet_OnAddonCompartmentEnter",
    "AllSet_OnAddonCompartmentLeave",
    SlashCmdList = { other_fields = true, read_only = false },
}

-- The game's API that AllSet reads. A name missing here is a typo or a new API: add it on purpose.
read_globals = {
    "BackdropTemplateMixin", "CreateColor", "GetTexCoordsForRoleSmallCircle", "PixelUtil", "CreateScrollBoxListTreeListView", "CreateTreeDataProvider", "ScrollUtil",
    "TreeDataProviderConstants", "ScrollBoxConstants", "C_AddOns", "C_Container", "C_Item", "C_PetInfo", "C_SpellBook", "C_Spell", "C_TooltipInfo", "GameTooltipText", "GameTooltipTextSmall", "CreateFont", "STANDARD_TEXT_FONT", "C_QuestLog", "GetServerTime", "MAX_QUESTLOG_QUESTS", "GetInventoryItemCount",
    "LOCALIZED_CLASS_NAMES_MALE", "LOCALIZED_CLASS_NAMES_FEMALE", "C_TradeSkillUI", "GetNumSkillLines", "GetSkillLineInfo",
    "GetLocale", "GetQuestLogQuestText", "GetNumQuestLogChoices", "GetQuestLogChoiceInfo", "GetNumQuestLogRewards",
    "GetQuestLogRewardInfo", "GetQuestLogRewardXP", "GetQuestLogRewardMoney", "QuestLogPushQuest", "StaticPopup_Show",
    "QuestMapQuestOptions_AbandonQuest", "QuestMapQuestOptions_ShareQuest", "BreakUpLargeNumbers", "GetUnitName", "time", "RETRIEVING_ITEM_INFO", "DURABILITY_TEMPLATE", "ITEM_LEVEL", "UnitPowerMax", "UnitHealthMax",
    "GetInventoryItemDurability", "GetInventoryItemID", "GetInventoryItemLink", "GetWeaponEnchantInfo", "INVSLOT_AMMO", "NUM_BAG_SLOTS",
    "NUM_REAGENTBAG_SLOTS", "C_ClassTalents", "C_Texture", "SetPortraitTexture", "GameTooltip_InsertFrame", "C_XMLUtil", "ButtonFrameTemplate_HideButtonBar", "ButtonFrameTemplate_HidePortrait", "ButtonFrameTemplate_ShowPortrait", "GameFontNormal", "CLASS_ICON_TCOORDS", "C_Traits", "C_ChatInfo", "C_Map", "C_Timer", "CompactUnitFrame_SetUnit", "TooltipDataProcessor", "UnitIsGroupLeader",
    "CreateFrame", "DEFAULT_CHAT_FRAME", "GetAddOnEnableState", "Enum", "EditModeManagerFrame", "C_EditMode", "EventRegistry", "GameTooltip", "GetAddOnMetadata",
    "GetNumGroupMembers", "GetNumSubgroupMembers", "GetTime", "InCombatLockdown", "IsInGroup", "IsInRaid",
    "LE_PARTY_CATEGORY_INSTANCE", "RAID_CLASS_COLORS", "SendChatMessage", "UIParent", "UISpecialFrames",
    "UnitClass", "UnitFactionGroup", "UnitExists", "UnitGUID", "UnitGroupRolesAssigned", "UnitIsAFK",
    "GetFramerate", "GetNetStats", "C_CVar", "GetCVar", "SetCVar", "ChatFontNormal", "GetUnitSpeed", "UnitAffectingCombat", "UnitCastingInfo", "UnitChannelInfo",
    "UnitIsConnected", "UnitIsDND", "UnitIsDead", "UnitIsGhost", "UnitIsVisible", "UnitIsUnit", "UnitLevel", "UnitName",
    "hooksecurefunc", "issecretvalue", "tinsert", "GetCursorPosition", "GetMinimapShape", "Minimap",
    "GetNumTrainerServices", "GetTrainerServiceInfo", "GetTrainerServiceLevelReq", "GetTrainerServiceCost",
    "GetTrainerServiceNumAbilityReq", "GetTrainerServiceAbilityReq", "IsTradeskillTrainer", "GetTrainerServiceTypeFilter",
    "SetTrainerServiceTypeFilter", "GetTrainerServiceIcon", "ExpandTrainerSkillLine", "CollapseTrainerSkillLine",
    "CharacterFrame", "CharacterWristSlot", "PaperDollFrame", "PaperDollItemsFrame", "ToggleCharacter", "Screenshot",
    "date", "GetBuildInfo", "GetPhysicalScreenSize", "debugprofilestop",
    "UnitXP", "UnitXPMax", "GetXPExhaustion", "IsPlayerAtEffectiveMaxLevel", "GetMaxPlayerLevel", "GetBindLocation",
    "GetItemCooldown", "GetItemCount", "HasNewMail", "GetInboxNumItems", "MainMenuExpBar",
    "ChatFrameUtil", "ChatFrame_OpenChat",
}

-- Written by scripts/release_notes.py from CHANGELOG.md: one changelog line per Lua line
files["Changelog.lua"] = { max_line_length = false }
-- Written by scripts/dungeons.py from docs/dungeons/bosses.json: a boss's story, fight or place is one string
files["AllSet_Bosses/BossTexts.lua"] = { max_line_length = false }
-- Written by scripts/simulated_party.py, never by hand: a row is one string, as long as AllSet sends it
files["AllSet-Tests/SimulatedParty.lua"] = { max_line_length = false }

-- AllSet-Tests, the self test's add-on for testers (its own folder, 8 Dec 2026): its saved run and its command
files["AllSet-Tests/"] = { globals = { "AllSetTests", "SLASH_ALLSETTESTS1" } }
