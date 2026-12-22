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

-- The dungeons and their quests (Holger, 20 Dec 2026, refine/quest-filters/brief.md: a dungeon quest is one under a
-- dungeon's quest log header, or one on this list): the party panel's quest filter lists a dungeon while somebody in
-- the party has one of its quests, and the quest lines read "[18D]". In level order; key: the filter's saved name
-- ("d:deadmines"); name: in English, for a client whose map names don't know it; map: the game's map ID of the dungeon,
-- whose name this client gives in its own language (Questie's areaIdToUiMapId; none where Forever's own map isn't known
-- yet); quests: the quest IDs whose zone is the dungeon in Questie's WoW Forever data (github.com/Questie/QuestieDB,
-- data/Forever and src/corrections/Forever, 20 Dec 2026), both factions, and a few the dungeon ladder's research
-- found inside it (refine/dungeon-climb). Raids are left out (Holger, 8 Dec 2026).
PR.DUNGEONS = {
    { key = "ragefire", name = "Ragefire Chasm", map = 213, quests = { 5722, 5723, 5724, 5725, 5728, 5761 } },
    { key = "thanes", name = "Hall of Thanes", map = nil, quests = { 96393, 96394, 96395, 96403, 98423 } },
    { key = "wailing", name = "Wailing Caverns", map = 279, quests = { 914, 959, 962, 1486, 1487, 1489, 1490, 1491,
        6981 } },
    { key = "deadmines", name = "The Deadmines", map = 291, quests = { 166, 167, 168, 214, 2040, 92753 } },
    { key = "shadowfang", name = "Shadowfang Keep", map = 310, quests = { 1013, 1014, 1098 } },
    { key = "blackfathom", name = "Blackfathom Deeps", map = 221, quests = { 971, 1198, 1199, 1200, 1275, 6561,
        6562, 6563, 6564, 6565, 6921, 78916, 78917 } },
    { key = "stockade", name = "The Stockade", map = 225, quests = { 377, 378, 386, 387, 388, 391 } },
    { key = "excavation", name = "Excavation Site", map = nil, quests = { 95646, 95647, 95663, 95664, 95682, 95697,
        95737, 95772, 95795, 95809, 95810, 98815, 98823, 98824 } },
    { key = "gnomeregan", name = "Gnomeregan", map = 226, quests = { 2841, 2842, 2843, 2904, 2922, 2923, 2924,
        2925, 2926, 2927, 2928, 2929, 2930, 2931, 2945, 2947, 2949, 2951, 2952, 2953, 2962, 4601, 4602, 4603, 4604,
        4605, 4606, 80324, 80325 } },
    { key = "dalaran", name = "City of Dalaran", map = nil, quests = { 92456, 92457, 92458, 92489, 96602, 96603,
        96609, 96812, 96984, 96986, 96987, 96988 } },
    { key = "kraul", name = "Razorfen Kraul", map = 301, quests = { 1101, 1102, 1109, 1142, 1144, 1221 } },
    { key = "scarlet", name = "Scarlet Monastery", map = 302, quests = { 1048, 1049, 1050, 1051, 1053, 1113, 1160,
        1951, 96800 } },
    { key = "drowned", name = "The Drowned City", map = nil, quests = { 95775, 95776, 95787, 95788, 95789, 95791,
        96774, 97130 } },
    { key = "downs", name = "Razorfen Downs", map = 300, quests = { 3341, 3523, 3525, 3636, 6521, 6522, 6626,
        93604, 96773, 97196 } },
    { key = "uldaman", name = "Uldaman", map = 230, quests = { 17, 704, 709, 721, 722, 1139, 1360, 2198, 2199,
        2200, 2201, 2202, 2204, 2240, 2278, 2279, 2280, 2283, 2284, 2318, 2338, 2339, 2340, 2341, 2342, 2361, 2398,
        2418, 3375 } },
    { key = "kroldok", name = "Krol'Dok Stronghold", map = nil, quests = { 94968, 94969, 94972, 94973, 94974,
        94975, 94980, 94981, 94982, 94983, 94984, 94997, 94998, 95056, 96771 } },
    { key = "zulfarrak", name = "Zul'Farrak", map = 219, quests = { 2768, 2770, 2846, 2861, 2864, 2865, 2936, 2991,
        3042, 3527, 96770, 96775 } },
    { key = "maraudon", name = "Maraudon", map = 280, quests = { 7028, 7029, 7041, 7044, 7046, 7064, 7065, 7066,
        7067, 7068, 7070, 93404, 96776 } },
    { key = "alcaz", name = "Alcaz Island Prison", map = nil, quests = { 8970, 95262, 95263, 95309, 95454, 95483,
        96332, 96334, 96335, 96337, 96369, 96376, 96377, 96379, 96381, 96772 } },
    { key = "sunken", name = "The Temple of Atal'Hakkar", map = 220, quests = { 1445, 1446, 1475, 3373, 3380, 3446,
        3447, 3528, 4146, 8733 } },
    { key = "depths", name = "Blackrock Depths", map = 242, quests = { 3801, 3802, 3907, 3981, 3982, 4001, 4002,
        4003, 4004, 4024, 4063, 4081, 4082, 4083, 4121, 4122, 4123, 4126, 4128, 4132, 4133, 4134, 4136, 4201, 4241,
        4242, 4263, 4264, 4282, 4286, 4295, 4322, 4324, 4341, 4342, 4361, 4362, 4363, 7201, 7604, 9015, 82062,
        97197 } },
    { key = "diremaul", name = "Dire Maul", map = 234, quests = { 1193, 1318, 5518, 5519, 5525, 5526, 5528, 7429,
        7441, 7461, 7462, 7463, 7481, 7482, 7483, 7484, 7485, 7488, 7489, 7492, 7494, 7498, 7499, 7500, 7501, 7502,
        7503, 7504, 7505, 7506, 7507, 7508, 7703, 7877, 8948, 8949, 8950, 8967, 8990, 84555, 98685 } },
    { key = "blackmaw", name = "Blackmaw Hold", map = nil, quests = { 6031, 6032, 8461, 8464, 8481, 8484, 8485,
        86798, 92065, 92066, 92067, 92069, 92070, 92343, 92344, 96246, 97173, 97198, 97327 } },
    { key = "spire", name = "Blackrock Spire", map = 253, quests = { 4701, 4724, 4729, 4734, 4735, 4742, 4743,
        4764, 4765, 4766, 4768, 4769, 4788, 4862, 4866, 4867, 4903, 4907, 4974, 4981, 4982, 4983, 5001, 5002, 5047,
        5081, 5089, 5102, 5127, 5160, 6502, 6569, 6602, 7761, 8966, 8989, 8995, 98325 } },
    { key = "stratholme", name = "Stratholme", map = 317, quests = { 5122, 5125, 5212, 5213, 5214, 5243, 5251,
        5262, 5263, 5282, 5463, 5848, 6163, 8945, 8968, 8991 } },
    { key = "scholomance", name = "Scholomance", map = 306, quests = { 4771, 5341, 5343, 5382, 5384, 5466, 5515,
        5529, 5531, 5582, 8969, 8992 } },
}
PR.DUNGEON_OF_QUEST, PR.DUNGEON_BY_KEY, PR.DUNGEON_BY_MAP = {}, {}, {}
for i, d in ipairs(PR.DUNGEONS) do
    d.order = i
    PR.DUNGEON_BY_KEY[d.key] = d
    if d.map then PR.DUNGEON_BY_MAP[d.map] = d end
    for _, id in ipairs(d.quests) do PR.DUNGEON_OF_QUEST[id] = d end
end
