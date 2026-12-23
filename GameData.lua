-- Layer: shared
-- AllSet: static game data AllSet ships with, Classic's where WoW Forever's isn't checked yet: weapon skills,
-- weapon masters, class reagents, Healthstones, equip locations. Read by the readers, the rules and the panels.
local _, ns = ...
local PR = ns.PR

PR.RECENT_TURN_INS = 5          -- the quests turned in that a player's AllSet keeps and sends, the latest first

-- Weapon skills, Shield and Dual Wield too, in the weaponSkills row's bit order (WeaponSkills.lua): a later AllSet
-- that adds one takes a new key. code (on the panel's side), name, proficiency spell (Classic's IDs, to check in
-- game), cost in copper at a weapon master: 10s each, Polearms 1g from level 20; Wands come with the class (Mage,
-- Priest, Warlock), Shield and Dual Wield from the class trainer.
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
-- Who an item is for (the boss window, Holger, 23 Dec 2026): what it takes to wear it, one word from the game's item class,
-- subclass and equip location: "any" (a neck, a cloak, a ring, a trinket), "armour" and its material (1 cloth to 4 plate),
-- a weapon's code (PR.WEAPON_SKILLS), "shd", "held" (held in the off hand), a relic's; nil for anything else
PR.WEAPON_SUBCLASS = { [0] = "1ha", [1] = "2ha", [2] = "bow", [3] = "gun", [4] = "1hm", [5] = "2hm", [6] = "pol", [7] = "1hs",
                       [8] = "2hs", [10] = "sta", [13] = "fis", [15] = "dag", [16] = "thr", [18] = "cbw", [19] = "wnd" }
local ANYONES = { INVTYPE_NECK = true, INVTYPE_CLOAK = true, INVTYPE_FINGER = true, INVTYPE_TRINKET = true }
local ARMOUR_SUBCLASS = { "armour1", "armour2", "armour3", "armour4", [6] = "shd", [7] = "libram", [8] = "idol", [9] = "totem" }
function PR.ItemUse(class, sub, loc)
    if ANYONES[loc] then return "any" end
    if loc == "INVTYPE_HOLDABLE" then return "held" end
    if class == 2 then return PR.WEAPON_SUBCLASS[sub] end
    return class == 4 and ARMOUR_SUBCLASS[sub] or nil
end
-- Each class's own armour: up to level 39, and from 40, when its trainer teaches the heavier one; and who uses what
-- PR.WEAPON_CLASSES doesn't have: shields, what the casters hold in the off hand, relics
PR.ARMOUR_FROM = 40
PR.CLASS_ARMOUR = {
    WARRIOR = { 3, 4 }, PALADIN = { 3, 4 }, HUNTER = { 2, 3 }, SHAMAN = { 2, 3 }, ROGUE = { 2, 2 }, DRUID = { 2, 2 },
    PRIEST = { 1, 1 }, MAGE = { 1, 1 }, WARLOCK = { 1, 1 },
}
local OFF_HAND = {
    shd = { WARRIOR = true, PALADIN = true, SHAMAN = true }, held = { PRIEST = true, MAGE = true, WARLOCK = true, DRUID = true },
    libram = { PALADIN = true }, idol = { DRUID = true }, totem = { SHAMAN = true },
}
-- Whether an item of that use (PR.ItemUse) is for a class at a level: its own armour, a weapon it can use; nil when the
-- class, or the level its armour goes by, isn't known
function PR.ClassUses(use, classFile, level)
    if use == "any" then return true end
    local own, weapons = PR.CLASS_ARMOUR[classFile or ""], PR.WEAPON_CLASSES[classFile or ""]
    if not (own and weapons) then return nil end
    local material = tonumber(use:match("^armour(%d)$"))
    if material then
        if own[1] == own[2] then return material == own[1] end
        if type(level) ~= "number" then return nil end
        return material == own[level >= PR.ARMOUR_FROM and 2 or 1]
    end
    if OFF_HAND[use] then return OFF_HAND[use][classFile] == true end
    for _, code in ipairs(weapons) do if code == use then return true end end
    return false
end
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

-- The equipment slots each equip location fits (the game's INVTYPE names, INVSLOT numbers), for Pawn's upgrades
PR.INVTYPE_SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_BODY = { 4 }, INVTYPE_CHEST = { 5 },
    INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 },
    INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
    INVTYPE_WEAPON = { 16, 17 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_SHIELD = { 17 },
    INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 },
    INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 }, INVTYPE_TABARD = { 19 },
}

-- Class reagents (the reagents row, Consumables.lua): the one reagent per class that a dungeon run can't do without,
-- and nothing else. Hunter: the ammo in the ammo slot (no ammo, no Auto Shot). Warlock: Soul Shard (Healthstone,
-- Soulstone, summons). Shaman: Ankh (Reincarnation). Druid: the seeds for Rebirth. Spell and item IDs are WoW
-- Forever's (checked against ReReagent's table, built from the Forever client data, Interface 16001).
--   label    what the panel and chat call it
--   scale    the spec's name for it (ReadinessSpec.lua): its colour's scale and its cost
--   from     the level it counts from (no row, rule or readiness before it): a Warlock's Soul Shards from 18, Create
--            Soulstone (Holger, 7 Dec 2026: at 10 Minor Healthstone and the Voidwalker held every new Warlock back); a
--            Rogue's poison from 20
--   shards   true: Soul Shards, counted with the stones already made (the fight row)
--   poison   true: no count, but weapon poison on each hand (the fight row; Holger, 22 Dec 2026)
--   ammo     true: count the ammo slot's item, in the bags (INVSLOT_AMMO: to check in game, the modern client has none)
--   counts   { { item, spells } }: the item is counted (bags only) when this player knows one of its spells; every
--            counted item adds to the one number (Rebirth: each rank's own seed, only for the ranks learned)
-- PR.SHARD_SPELLS: the Warlock spells that use a Soul Shard.
PR.SHARD_SPELLS = { 6366, 17951, 17952, 17953, 6201, 6202, 5699, 11729, 11730, 693, 20752, 20755, 20756, 20757,
                    2362, 17727, 17728, 698, 17877, 18867, 18868, 18869, 18870, 18871, 6353, 17924, 1098, 11725,
                    11726, 691, 713, 712, 697 }
-- The words for a reagent before it counts (Holger, 15 Dec 2026, calm-party-rows round 16): below   below its level
-- (from), words only; before  before a spell uses it, a grey bar in the party panel
PR.REAGENTS = {
    HUNTER = { label = "Ammo", scale = "Ammo", ammo = true },
    ROGUE = { label = "Weapon poison", scale = "Weapon poison", poison = true, from = PR.SPEC.weaponPoison.fromLevel,
              below = "Weapon poison from level " .. PR.SPEC.weaponPoison.fromLevel },
    WARLOCK = { label = "Soul Shard", scale = "Soul Shards", shards = true, from = PR.SPEC.soulShards.fromLevel,
                below = "Soul Shards from level " .. PR.SPEC.soulShards.fromLevel,
                counts = { { item = 6265, spells = PR.SHARD_SPELLS } } },
    SHAMAN = { label = "Ankh", scale = "Ankh", before = "Ankh with Reincarnation",
               counts = { { item = 17030, spells = { 20608, 21169 } } } },
    DRUID = { label = "Rebirth seeds", scale = "Rebirth seeds",
              before = "Seeds from level " .. PR.SPEC.rebirthSeeds.fromLevel, counts = {
        { item = 17034, spells = { 20484 } },     -- Maple Seed, Rebirth rank 1 (level 20)
        { item = 17035, spells = { 20739 } },     -- Stranglethorn Seed, rank 2 (30)
        { item = 17036, spells = { 20742 } },     -- Ashwood Seed, rank 3 (40)
        { item = 17037, spells = { 20747 } },     -- Hornbeam Seed, rank 4 (50)
        { item = 17038, spells = { 20748 } },     -- Ironwood Seed, rank 5 (60)
    } },
}

-- The classes readiness needs the fight row of (Consumables.lua): the talent tree for what gear is worth to them, weapon
-- poison, the stones already made. The others send none
PR.FIGHT_CLASSES = { PALADIN = true, SHAMAN = true, DRUID = true, ROGUE = true, WARLOCK = true }

-- Healthstones by item ID, in every game language: Minor, Lesser, plain, Greater and Major, each with its two
-- Improved Healthstone versions. WoW Forever's items (endgametools.com/en/wow-forever, gamemaps.net; 5509, 19008 and
-- 19009 from warcraft.wiki.gg's Healthstone (Classic) page), 3 Dec 2026.
PR.HEALTHSTONES = {}
for _, id in ipairs({ 5512, 19004, 19005, 5511, 19006, 19007, 5509, 19008, 19009, 5510, 19010, 19011, 9421, 19012,
                      19013 }) do
    PR.HEALTHSTONES[id] = true
end
-- Soulstones by item ID: Minor, Lesser, plain, Greater and Major (the plain one's page on a WoW Forever database, 22 Dec
-- 2026; the others Classic's: to check in game)
PR.SOULSTONES = { [5232] = true, [16892] = true, [16893] = true, [16895] = true, [16896] = true }

-- The classes by the game's class ID (a quest list row names a class quest's class by it, Quests.lua; the same IDs in
-- every language and on every client): Classic's, with the later classes WoW Forever may know
PR.CLASS_BY_ID = { [1] = "WARRIOR", [2] = "PALADIN", [3] = "HUNTER", [4] = "ROGUE", [5] = "PRIEST", [6] = "DEATHKNIGHT",
                   [7] = "SHAMAN", [8] = "MAGE", [9] = "WARLOCK", [10] = "MONK", [11] = "DRUID", [12] = "DEMONHUNTER",
                   [13] = "EVOKER" }
PR.CLASS_ID = {}
for id, file in pairs(PR.CLASS_BY_ID) do PR.CLASS_ID[file] = id end

-- The professions by skill line ID (a quest list row names a profession quest's profession by it, Quests.lua; each
-- client names it in its own language, Game.lua): Classic's, Cooking, First Aid and Fishing too
PR.PROFESSION_SKILL_LINES = { 171, 164, 185, 333, 202, 129, 356, 182, 165, 186, 393, 197, 755, 773 }

-- The quest filter's lookups over the dungeons (PR.DUNGEONS, DungeonData.lua; Holger, 20 Dec 2026,
-- refine/quest-filters/brief.md: a dungeon quest is one under a dungeon's quest log header, or one on this list): the
-- party panel's quest filter lists a dungeon while somebody in the party has one of its quests, and the quest lines read
-- "[18D]"
PR.DUNGEON_OF_QUEST, PR.DUNGEON_BY_KEY, PR.DUNGEON_BY_MAP = {}, {}, {}
for i, d in ipairs(PR.DUNGEONS) do
    d.order = i
    PR.DUNGEON_BY_KEY[d.key] = d
    if d.map then PR.DUNGEON_BY_MAP[d.map] = d end
    for _, id in ipairs(d.quests) do PR.DUNGEON_OF_QUEST[id] = d end
end

-- A dungeon's bosses and quests (PR.DUNGEON_DETAILS, DungeonData.lua), for the Dungeons tab's side panel and the quest
-- panel: made when asked for, only the last one kept
local detailsOf, details
function PR.DungeonDetails(name)
    if detailsOf ~= name then
        local make = PR.DUNGEON_DETAILS[name]
        detailsOf, details = name, make and make() or nil
    end
    return details
end
-- What the boss window tells of a boss, by NPC ID: { title, who ("her"; none: "him"), story, fight, place }, each only
-- where it is known; nil before the add-on that holds them, AllSet_Bosses, has handed them over (PR.LoadBossTexts,
-- AddOns.lua), or without it
local bossTexts
function PR.SetBossTexts(texts) bossTexts = texts end
function PR.BossText(npc) return bossTexts and bossTexts[npc] end
-- A quest that sends you into a dungeon: { id, faction, level, from, giver, zone, x, y, xp, rewards }, or nil; the last one
-- asked for is kept
local questID, quest
function PR.DungeonQuest(id)
    if questID ~= id then
        questID, quest = id, nil
        for _, make in pairs(PR.DUNGEON_DETAILS) do
            for _, q in ipairs(make().quests) do if q.id == id then quest = q; break end end
            if quest then break end
        end
    end
    return quest
end
