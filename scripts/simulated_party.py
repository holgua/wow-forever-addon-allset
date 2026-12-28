"""The simulated party's data (Holger, 9 Dec 2026, refine/simulate-group/task.md, pick B): the Python tests build the
party on the fake client (tests/harness.py), with real item, spell, quest and map IDs and their facts put into it; each
simulated player's own AllSet reads its rows there; this script saves them, with the four players' game facts and a
recording of ten minutes of their changes, into AllSet-Tests/SimulatedParty.lua, which `/allset-tests simulate`
replays (AllSet-Tests/SimulateGroup.lua). A test (tests/areas/simulate_group.py) fails when the saved file differs from
what the tests build now; one command writes it again:

Run:  python scripts/simulated_party.py           write AllSet-Tests/SimulatedParty.lua
      python scripts/simulated_party.py --check   exit 1 when the saved file differs from what the tests build now

The party (picture: still-party.png in the project files): you stay yourself, the four are made up.
  Aldric Thornwood, Warrior 20, Tank, has AllSet: everything green, same zone, far, Pawn without upgrades, rested,
      unread mail, Hearthstone ready, The Defias Brotherhood [18] ready to turn in (Brakka has it in the log, Maelwyn
      hasn't started it: one quest in three states, Holger, 12 Dec 2026).
  Maelwyn Silverbrook-Featherstone, Druid 19, Healer, has AllSet: every check red at once, Hearthstone on cooldown,
      inbox full, quests ready to turn in, a Druid class quest, another zone, far. The long name tests wrapping.
  Brakka Ironhide, Hunter at the maximum level, Damage, has AllSet: in between, golden experience bar, pet food and
      ammo, a quiver, a Pawn upgrade in the bags, AFK, shares a quest chain with Aldric, finished most of the
      party's other quests long ago (his done row).
  Tobin Ashgrove, Priest 18, Healer, no AllSet, dead.
Times inside rows (the Hearthstone's cooldown end, quests turned in) are the realm's: the file marks each as an offset
from the moment AllSet-Tests puts the row in ({t:-75}, decimal seconds; {t36:+2700}, base 36 tens of seconds, rounded
up), and AllSet-Tests fills in the realm time and works out the fingerprint again with AllSet's own (B2).
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "AllSet-Tests", "SimulatedParty.lua")
sys.path.insert(0, os.path.join(ROOT, "tests"))

YOU = "Ysolde Brightwater"
ALDRIC = "Aldric Thornwood"
MAELWYN = "Maelwyn Silverbrook-Featherstone"
BRAKKA = "Brakka Ironhide"
TOBIN = "Tobin Ashgrove"
FOUR = [ALDRIC, MAELWYN, BRAKKA, TOBIN]
GUIDS = {ALDRIC: "Player-1-0A1D51C1", MAELWYN: "Player-1-0A1D51C2", BRAKKA: "Player-1-0A1D51C3",
         TOBIN: "Player-1-0A1D51C4"}
# Real map IDs (UI map IDs): your zone is Westfall in the tests; in the game "same" is your own zone
WESTFALL, STORMWIND, DUSKWOOD = 1436, 1453, 1431
WARMUP = 16 * 60          # the framerate and latency rows cover their 15 minutes
CYCLE = 600               # the recording: ten minutes, ending where it starts (B6)
STEP = 5                  # how often the recording reads the rows

# The quests of the party (Westfall's Defias chain and its neighbours), named as an English client names them
QUEST_TITLES = {65: "The Defias Brotherhood", 132: "The Defias Brotherhood", 135: "The Defias Brotherhood",
                141: "The Defias Brotherhood", 142: "The Defias Brotherhood", 153: "Red Leather Bandanas",
                103: "Keeper of the Flame", 9: "The Killing Fields", 116: "Dry Times", 22: "Goretusk Liver Pie",
                38: "Westfall Stew", 12: "The People's Militia", 102: "Patrolling Westfall",
                151: "Poor Old Blanchy", 36: "Westfall Stew", 176: "Wanted: \"Hogger\"", 88: "Princess Must Die!",
                60: "Kobold Candles", 47: "Gold Dust Exchange", 106: "Young Lovers", 111: "Speak with Gramma",
                5545: "A Bundle of Trouble", 83: "Red Linen Goods", 147: "The Collector", 4182: "Dragonkin Menace",
                386: "What Comes Around...", 5921: "Moonglade"}

# The quest panel (Holger, 11 Dec 2026): each one's objectives as their game counts them, and the pages of their quests
# in their game's language (Maelwyn's game is German: a leader's English game asks Aldric for a quest both have)
DEFIAS = dict(summary="Kill 15 Defias Trappers and 15 Defias Smugglers, then return to Gryan Stoutmantle.",
              text="The Defias Brotherhood has moved into the farmsteads of Westfall. Thin out their numbers and "
                   "report back to me.", choices=[(2000, 1), (2001, 1)], rewards=[], xp=1450, money=1200)
QUEST_DATA = {
    ALDRIC: dict(objs={135: [("Defias Trapper slain", 15, 15), ("Defias Smuggler slain", 15, 15)],
                       153: [("Red Leather Bandana", 6, 15)], 88: [("Princess slain", 0, 1)]},
                 pages={135: DEFIAS,
                        153: dict(summary="Bring 15 Red Leather Bandanas to Scout Riell at the Sentinel Hill tower.",
                                  text="The Defias wear red bandanas as a mark of their brotherhood. Take them.",
                                  choices=[], rewards=[(3000, 1)], xp=780, money=50),
                        88: dict(summary="Kill Princess and bring her collar to Ma Stonefield.",
                                 text="That pig has eaten our crops for the last time!", choices=[], rewards=[],
                                 xp=500, money=0)}),
    MAELWYN: dict(objs={88: [("Prinzessin getötet", 1, 1)], 60: [("Kerze der Kobolde", 8, 8)],
                        5921: [("Mit Loganaar sprechen", 0, 0)]},
                  pages={88: dict(summary="Tötet Prinzessin und bringt ihr Halsband zu Ma Steinfeld.",
                                  text="Dieses Schwein hat zum letzten Mal unsere Ernte gefressen!", choices=[],
                                  rewards=[], xp=500, money=0),
                         60: dict(summary="Bringt 8 Kerzen der Kobolde zu William Pestle in Goldhain.",
                                  text="Die Kobolde in der Mine tragen Kerzen auf dem Kopf. Bringt mir welche.",
                                  choices=[], rewards=[], xp=420, money=75),
                         5921: dict(summary="Sprecht mit Loganaar auf der Mondlichtung.",
                                    text="Euer Weg als Druide führt Euch zur Mondlichtung.", choices=[], rewards=[],
                                    xp=650, money=0)}),
    BRAKKA: dict(objs={135: [("Defias Trapper slain", 15, 15), ("Defias Smuggler slain", 11, 15)],
                       142: [("Defias Pathstalker slain", 4, 10)]},
                 pages={135: DEFIAS}),
}

# What the fake client knows of the party's items (every client: the viewer names them, the owners read them).
# GEAR_DB[id] = { equip location, required level }; ITEM_DB[id] = { class, subclass, required level, "Use:" line }
GEAR = {
    # Aldric: a level 20 warrior from the Deadmines and Westfall
    2264: ("INVTYPE_SHOULDER", 16), 10399: ("INVTYPE_CHEST", 17), 10403: ("INVTYPE_WAIST", 17),
    10400: ("INVTYPE_LEGS", 17), 10402: ("INVTYPE_FEET", 17), 1182: ("INVTYPE_WRIST", 17),
    10401: ("INVTYPE_HAND", 17), 2933: ("INVTYPE_FINGER", 17), 1076: ("INVTYPE_FINGER", 17),
    5193: ("INVTYPE_CLOAK", 16), 5191: ("INVTYPE_WEAPON", 16), 6320: ("INVTYPE_SHIELD", 18),
    3021: ("INVTYPE_RANGED", 18),
    # Maelwyn: a level 19 druid from Wailing Caverns
    6473: ("INVTYPE_CHEST", 17), 6460: ("INVTYPE_WAIST", 16), 10410: ("INVTYPE_LEGS", 18),
    6461: ("INVTYPE_FEET", 16), 10413: ("INVTYPE_HAND", 18), 6629: ("INVTYPE_CLOAK", 16),
    6505: ("INVTYPE_2HWEAPON", 17),
    # Brakka: a hunter at the maximum level
    16677: ("INVTYPE_HEAD", 56), 15411: ("INVTYPE_NECK", 56), 16679: ("INVTYPE_SHOULDER", 56),
    16674: ("INVTYPE_CHEST", 56), 16680: ("INVTYPE_WAIST", 56), 16678: ("INVTYPE_LEGS", 56),
    16675: ("INVTYPE_FEET", 56), 16681: ("INVTYPE_WRIST", 56), 16676: ("INVTYPE_HAND", 56),
    13098: ("INVTYPE_FINGER", 58), 17713: ("INVTYPE_FINGER", 58), 13965: ("INVTYPE_TRINKET", 58),
    11815: ("INVTYPE_TRINKET", 58), 13340: ("INVTYPE_CLOAK", 58), 12940: ("INVTYPE_WEAPON", 58),
    12939: ("INVTYPE_WEAPON", 58), 18713: ("INVTYPE_RANGED", 60),
    12587: ("INVTYPE_HEAD", 58),                      # Eye of Rend, in Brakka's bags: a Pawn upgrade for the head
}
# The armour subclass of the gear the game would give each of them (the Item class 4 subclasses: 2 leather, 3 mail), for
# who a dungeon's boss drop is for (28 Dec 2026: the fake client answered "miscellaneous" for all of it, so a drop of the
# same kind named nobody)
ARMOUR = {**{i: 3 for i in (2264, 10399, 10403, 10400, 10402, 1182, 10401)},         # Aldric, a warrior
          **{i: 2 for i in (6473, 6460, 10410, 6461, 10413)},                        # Maelwyn, a druid
          **{i: 3 for i in (16677, 16679, 16674, 16680, 16678, 16675, 16681, 16676, 12587)}}   # Brakka, a hunter
FOOD = {
    3220: (0, 5, 15, "Use: Restores 552 health over 24 sec. Must remain seated while eating. If you spend at least 10 "
                     "seconds eating you will become well fed and gain 6 Stamina and Spirit for 15 min."),
    4542: (0, 5, 15, "Use: Restores 552 health over 24 sec. Must remain seated while eating."),
    4540: (0, 5, 1, "Use: Restores 61 health over 18 sec. Must remain seated while eating."),
    929: (0, 1, 12, "Use: Restores 280 to 360 health."),
    118: (0, 1, 1, "Use: Restores 70 to 90 health."),
    12218: (0, 5, 45, "Use: Restores 2148 health over 30 sec. Must remain seated while eating. If you spend at least 10 "
                      "seconds eating you will become well fed and gain 12 Stamina and Spirit for 15 min."),
    8952: (0, 5, 45, "Use: Restores 2148 health over 30 sec. Must remain seated while eating."),
    8957: (0, 5, 45, "Use: Restores 2148 health over 30 sec. Must remain seated while eating."),
    8766: (0, 5, 45, "Use: Restores 4200 mana over 30 sec. Must remain seated while drinking."),
    13446: (0, 1, 45, "Use: Restores 1050 to 1750 health."),
    13444: (0, 1, 49, "Use: Restores 1350 to 2250 mana."),
}
PET_DIET = {3220: ("Meat", 25), 8952: ("Meat", 55), 8957: ("Fish", 55)}
OTHER = {2589: (7, 5, 0), 2592: (7, 5, 0), 4306: (7, 5, 0), 765: (7, 9, 0), 2447: (7, 9, 0), 785: (7, 9, 0),
         2449: (7, 9, 0), 2450: (7, 9, 0), 2452: (7, 9, 0), 4537: (0, 5, 5), 1468: (15, 0, 0), 2672: (7, 8, 0),
         11285: (6, 2, 37),
         4245: (1, 0, 0), 4500: (1, 0, 0), 5762: (1, 0, 0), 22250: (1, 11, 0), 14046: (1, 0, 0), 18714: (11, 2, 0)}


def items_lua(keep=False):
    """The facts of the party's items, as Lua for every client of the party's world. keep: a client of another world
    (an alone self test's, which starts the party): its own facts kept, only what it lacks added (names for the probe)"""
    def put(table, i, value):
        return ("%s[%d] = %s[%d] or %s" % (table, i, table, i, value)) if keep else ("%s[%d] = %s" % (table, i, value))
    out = ["MAP_NAMES = MAP_NAMES or {}", "QUEST_TITLES = QUEST_TITLES or {}", "GEAR_DB = GEAR_DB or {}"]
    for i, name in ((WESTFALL, "Westfall"), (STORMWIND, "Stormwind City"), (DUSKWOOD, "Duskwood")):
        out.append(put("MAP_NAMES", i, '"%s"' % name))
    if keep:
        for i, title in sorted(QUEST_TITLES.items()):
            out.append(put("QUEST_TITLES", i, '"%s"' % title.replace('"', '\\"')))
    for i, (loc, req) in sorted(GEAR.items()):
        out.append(put("GEAR_DB", i, '{ "%s", %d%s }' % (loc, req, (", %d" % ARMOUR[i]) if i in ARMOUR else "")))
    for i, (c, s, req, use) in sorted(FOOD.items()):
        diet = PET_DIET.get(i)
        extra = (', diet = "%s", ilvl = %d' % diet) if diet else ""
        out.append(put("ITEM_DB", i, '{ %d, %d, %d, "%s"%s }' % (c, s, req, use.replace('"', '\\"'), extra)))
    for i, (c, s, req) in sorted(OTHER.items()):
        out.append("ITEM_DB[%d] = ITEM_DB[%d] or { %d, %d, %d }" % (i, i, c, s, req))
    # the spells: the trainers' by name and rank, the talents' by their ID (the fake client's names)
    for name, rank, _, _, sid in TRAINER_SPELLS:
        out.append(put("SPELL_DB", sid, '{ "%s", "%s", %s }' % (name, name, rank.split()[-1] if rank else "nil")))
    for sid in sorted(TALENT_SPELLS):
        out.append('SPELL_DB[%d] = SPELL_DB[%d] or { "Talent %d", "Talent %d" }' % (sid, sid, sid, sid))
    return "\n".join(out) + "\n"


PAWN_LUA = """
PawnIsInitialized = true
PAWN_UP = PAWN_UP or {}
function PawnGetItemData(link) return { Link = link, ID = tonumber(link:match("item:(%d+)")) } end
function PawnIsItemAnUpgrade(item)
    local u = PAWN_UP[item.ID]
    if u == nil then return nil end
    return { { LocalizedScaleName = "Marksmanship", PercentUpgrade = 0.06, ExistingItemLink = u } }
end
"""

# The talent trees (tab group ID, name, icon) and talents (tab, tier, column, max ranks, rank, spell ID, arrows: the
# index in the list, from 1, of the talent an arrow points to). Only talents whose spell WoW Forever knows: its own trees
# differ from these, and Iron Will (12300), Defiance (12303), Wyvern Sting (19386), 19559 and 19575 have no spell there
# (Holger's run on 265-alpha: the game named none of them, so their tooltips said nothing)
WARRIOR_TABS = [(11750, "Arms", 132355), (11757, "Fury", 132347), (11770, "Protection", 134952)]
WARRIOR_NODES = [
    (1, 0, 0, 3, 0, 12282), (1, 0, 1, 5, 0, 16462), (1, 0, 2, 3, 0, 12286), (1, 1, 0, 2, 0, 12285),
    (1, 1, 2, 3, 0, 12295), (1, 2, 0, 2, 0, 12290), (1, 2, 1, 1, 0, 12296),
    (1, 2, 2, 2, 0, 12834), (1, 3, 1, 5, 0, 12163), (1, 4, 1, 1, 0, 12292), (1, 6, 1, 1, 0, 12294),
    (2, 0, 1, 5, 0, 12321), (2, 0, 2, 5, 0, 12320), (2, 1, 0, 5, 0, 12324), (2, 1, 1, 3, 0, 12318),
    (2, 1, 2, 5, 0, 12317), (2, 2, 0, 1, 0, 12862), (2, 2, 2, 5, 0, 12322), (2, 3, 1, 5, 0, 12319),
    (2, 4, 1, 1, 0, 12328), (2, 6, 1, 1, 0, 23881),
    (3, 0, 0, 5, 5, 12297), (3, 0, 1, 5, 5, 12301), (3, 1, 0, 3, 1, 12298), (3, 1, 1, 2, 0, 12299),
    (3, 1, 2, 5, 0, 12302), (3, 3, 0, 3, 0, 12308), (3, 3, 2, 3, 0, 12312),
    (3, 4, 1, 1, 0, 12809), (3, 6, 1, 1, 0, 23922)]
DRUID_TABS = [(11790, "Balance", 136096), (11791, "Feral Combat", 132276), (11792, "Restoration", 136041)]
DRUID_NODES = [
    (1, 0, 0, 5, 0, 16814), (1, 0, 1, 1, 0, 16689), (1, 1, 0, 4, 0, 17245), (1, 1, 1, 3, 0, 16918),
    (1, 1, 2, 5, 0, 16821), (1, 2, 0, 5, 0, 16902), (1, 2, 1, 3, 0, 16833), (1, 2, 2, 3, 0, 16836),
    (1, 3, 1, 1, 0, 16864), (1, 4, 0, 2, 0, 16819), (1, 4, 1, 5, 0, 16909), (1, 6, 1, 1, 0, 24858),
    (2, 0, 1, 5, 0, 16934), (2, 0, 2, 5, 0, 16858), (2, 1, 0, 5, 0, 16947), (2, 1, 1, 3, 0, 16940),
    (2, 1, 2, 5, 0, 16929), (2, 2, 0, 2, 0, 17002), (2, 2, 1, 1, 0, 16979), (2, 2, 2, 3, 0, 16942),
    (2, 4, 1, 5, 0, 17003), (2, 6, 1, 1, 0, 17007),
    (3, 0, 1, 5, 5, 17050), (3, 0, 2, 5, 3, 17056), (3, 1, 0, 5, 0, 17069), (3, 1, 1, 5, 0, 17063),
    (3, 1, 2, 2, 0, 17079), (3, 2, 0, 3, 0, 17106), (3, 2, 1, 1, 0, 5570), (3, 2, 2, 5, 0, 17118),
    (3, 3, 1, 3, 0, 17111), (3, 4, 1, 1, 0, 17116, [13]), (3, 4, 2, 5, 0, 17104), (3, 6, 1, 1, 0, 18562)]
HUNTER_TABS = [(11780, "Beast Mastery", 132164), (11781, "Marksmanship", 132222), (11782, "Survival", 132215)]
HUNTER_NODES = [
    (1, 0, 1, 5, 0, 19552), (1, 0, 2, 5, 0, 19583), (1, 1, 0, 2, 0, 19557), (1, 1, 1, 3, 0, 19549),
    (1, 1, 2, 2, 0, 19609), (1, 2, 2, 1, 0, 19596),
    (1, 3, 1, 5, 0, 19616), (1, 4, 1, 1, 0, 19577), (1, 5, 2, 5, 0, 19621), (1, 6, 1, 1, 0, 19574),
    (2, 0, 1, 5, 0, 19407), (2, 0, 2, 5, 5, 19416), (2, 1, 1, 5, 5, 19421), (2, 1, 2, 5, 5, 19426),
    (2, 2, 0, 1, 1, 19434, [6]), (2, 2, 1, 5, 2, 19454), (2, 2, 3, 3, 3, 19498), (2, 3, 1, 5, 5, 19485),
    (2, 4, 0, 1, 1, 19503), (2, 4, 1, 3, 3, 19461), (2, 5, 1, 5, 0, 19507), (2, 6, 1, 1, 1, 19506),
    (3, 0, 0, 3, 3, 24293), (3, 0, 1, 3, 3, 19151), (3, 0, 2, 5, 5, 19295), (3, 1, 0, 5, 0, 19184),
    (3, 1, 2, 2, 2, 19159), (3, 2, 0, 3, 0, 19228), (3, 2, 1, 5, 5, 19255), (3, 2, 2, 1, 1, 19263),
    (3, 3, 1, 2, 1, 19376), (3, 4, 2, 1, 0, 19306)]


TRAINER_SPELLS = [("Heroic Strike", "Rank 3", 16, 600, 1608), ("Rend", "Rank 3", 20, 1000, 6547),
                  ("Cleave", "Rank 1", 20, 1000, 845), ("Execute", "Rank 2", 24, 3000, 20658),
                  ("Rejuvenation", "Rank 3", 16, 1800, 1430), ("Healing Touch", "Rank 4", 18, 2000, 5188),
                  ("Entangling Roots", "Rank 2", 18, 2000, 1062), ("Thorns", "Rank 3", 24, 3000, 1075),
                  ("Arcane Shot", "Rank 8", 60, 0, 14287), ("Multi-Shot", "Rank 5", 60, 46000, 2643),
                  ("Serpent Sting", "Rank 8", 58, 0, 13555)]
TALENT_SPELLS = sorted({n[5] for n in WARRIOR_NODES + DRUID_NODES + HUNTER_NODES})


def trainer(*names):
    return [t for t in TRAINER_SPELLS if t[0] + " " + t[1] in names]


def members():
    """The party as World members: you first, then the four in their party order"""
    # the game's background framerate cap off: a player who sits still at a low framerate still counts (Performance.lua)
    common = dict(addon=True, splitName=True, lua=items_lua(), quest_titles=QUEST_TITLES, cvars={"useMaxFPSBk": "0"})
    you = dict({k: v for k, v in common.items() if k != "cvars"}, name=YOU, cls="PALADIN", role="DAMAGER", level=20, map=WESTFALL, new_rules=True,
               required=None, xp=(6400, 18500, 0), bind="Sentinel Hill", window=True)
    aldric = dict(
        common, name=ALDRIC, guid=GUIDS[ALDRIC], cls="WARRIOR", role="TANK", level=20, map=WESTFALL, unseen=True,
        addons={"Pawn": dict(state="loaded", version="2.9.2"), "Questie": dict(state="loaded", version="9.5.1",
                deps=["Ace3"]), "Ace3": "loaded", "Details": dict(state="loaded", title="Details! Damage Meter")},
        lua=items_lua() + PAWN_LUA,
        xp=(8400, 18500, 6000), new_mail=True, bind="Sentinel Hill",
        bags={0: dict(total=16, free=7), 1: dict(total=14, free=6), 2: dict(total=14, free=8),
              3: dict(total=16, free=9)},
        bag_ids={1: 4245, 2: 4245, 3: 4500},
        contents={0: [[3220, 20], [4542, 20], [929, 5], [4537, 6]], 1: [[2592, 8]]},
        durability={3: [60, 60], 5: [100, 100], 6: [35, 35], 7: [75, 75], 8: [50, 50], 9: [35, 35],
                    10: [35, 35], 16: [90, 90], 17: [85, 85], 18: [55, 55]},
        equipped={3: 23, 5: 24, 6: 24, 7: 24, 8: 24, 9: 23, 10: 24, 11: 23, 12: 23, 15: 24, 16: 24, 17: 25, 18: 23},
        gear_ids={3: 2264, 5: 10399, 6: 10403, 7: 10400, 8: 10402, 9: 1182, 10: 10401, 11: 2933, 12: 1076,
                  15: 5193, 16: 5191, 17: 6320, 18: 3021},
        spells=[201, 198, 196, 202, 264, 9116, 674],
        book=[("Heroic Strike", "Rank 3"), ("Rend", "Rank 3"), ("Cleave", "Rank 1"), ("Battle Shout", "Rank 2"),
              ("Shield Block", ""), ("Sunder Armor", "Rank 2")],
        trainer_visit=dict(level=20, spells=trainer("Heroic Strike Rank 3", "Rend Rank 3", "Cleave Rank 1",
                                                    "Execute Rank 2")),
        talent_tree=791, talent_tabs=WARRIOR_TABS, talent_nodes=WARRIOR_NODES,
        quests=["Westfall", (135, 18, True), (153, 18, False), (103, 19, False), (9, 14, True), (116, 16, False),
                "Elwynn Forest", (88, 12, False), "Stormwind City", (386, 25, False)],
        quest_objs=QUEST_DATA[ALDRIC]["objs"], quest_pages=QUEST_DATA[ALDRIC]["pages"],
        turned_in=[(132, 17, -70), (65, 17, -420), (12, 16, -1500)],
        fps=60, latency=45)
    maelwyn = dict(
        common, name=MAELWYN, guid=GUIDS[MAELWYN], cls="DRUID", role="HEALER", level=19, map=STORMWIND, unseen=True,
        addons={"Pawn": dict(state="disabled", version="2.9.2"), "Details": dict(state="loaded",
                title="Details! Damage Meter"), "Bagnon": dict(state="loaded", version="10.2.4")},
        unspent=2, xp=(12000, 17700, 0), bind="Stormwind City", inbox=(50, 64), hearth_left=2700,
        bags={0: dict(total=16, free=0), 1: dict(total=14, free=0), 2: dict(total=8, free=0),
              5: dict(total=12, free=0, **{"class": 1, "sub": 11})},
        bag_ids={1: 4245, 2: 5762, 5: 22250},
        contents={0: [[4540, 3], [118, 1], [2589, 20], [2592, 7], [4306, 4], [2672, 5], [1468, 1]],
                  5: [[765, 20], [2447, 20], [785, 12], [2449, 18], [2450, 9], [2452, 4]]},
        durability={5: [10, 100], 6: [12, 30], 7: [13, 65], 8: [0, 45], 10: [6, 30], 16: [70, 85]},
        equipped={5: 21, 6: 21, 7: 22, 8: 21, 10: 22, 15: 21, 16: 24},
        gear_ids={5: 6473, 6: 6460, 7: 10410, 8: 6461, 10: 10413, 15: 6629, 16: 6505},
        spells=[227, 198, 1180],
        book=[("Healing Touch", "Rank 3"), ("Rejuvenation", "Rank 2"), ("Moonfire", "Rank 3"), ("Wrath", "Rank 3")],
        trainer_visit=dict(level=16, spells=trainer("Rejuvenation Rank 3", "Healing Touch Rank 4",
                                                    "Entangling Roots Rank 2", "Thorns Rank 3")),
        talent_tree=798, talent_tabs=DRUID_TABS, talent_nodes=DRUID_NODES,
        quests=["Elwynn Forest", (88, 12, True), (60, 11, True), (47, 7, False), (106, 10, True), (111, 10, False),
                (5545, 7, False), (83, 9, False), "Druid", (5921, 16, False)],
        quest_objs=QUEST_DATA[MAELWYN]["objs"], quest_pages=QUEST_DATA[MAELWYN]["pages"], german=True,
        turned_in=[(176, 10, -2400)],
        fps=11, latency=520)
    brakka = dict(
        common, name=BRAKKA, guid=GUIDS[BRAKKA], cls="HUNTER", role="DAMAGER", level=60, map=WESTFALL, unseen=True,
        afk_after_warmup=True,
        addons={"Pawn": dict(state="loaded", version="2.9.2"), "Questie": dict(state="loaded", version="9.5.1",
                deps=["Ace3"]), "Ace3": "loaded", "Details": dict(state="loaded", title="Details! Damage Meter"),
                "WeakAuras": dict(state="loaded", version="5.12.0"), "Auctionator": dict(state="disabled", version="10.2.5")},
        lua=items_lua() + PAWN_LUA + "PAWN_UP[12587] = \"|Hitem:16677|h\"\n",
        xp="max", bind="Ironforge",
        pet=(60, ["Meat", "Fish"]), ammo={"id": 11285, "count": 1200},
        bags={0: dict(total=16, free=3), 1: dict(total=16, free=5), 2: dict(total=16, free=4),
              3: dict(total=14, free=4), 4: dict(total=18, free=6, family=1, **{"class": 11, "sub": 2})},
        bag_ids={1: 14046, 2: 14046, 3: 4245, 4: 18714},
        contents={0: [[12218, 6], [8952, 12], [8957, 10], [8766, 7], [13446, 2], [13444, 4], [12587, 1]],
                  4: [[11285, 200]] * 12},
        durability={1: [60, 60], 3: [36, 70], 5: [52, 120], 6: [40, 40], 7: [90, 90], 8: [30, 60], 9: [40, 40],
                    10: [24, 40], 16: [90, 90], 17: [90, 90], 18: [72, 90]},
        equipped={1: 58, 2: 62, 3: 58, 5: 58, 6: 58, 7: 58, 8: 58, 9: 58, 10: 58, 11: 63, 12: 63, 13: 63, 14: 58,
                  15: 63, 16: 63, 17: 63, 18: 75},
        gear_ids={1: 16677, 2: 15411, 3: 16679, 5: 16674, 6: 16680, 7: 16678, 8: 16675, 9: 16681, 10: 16676,
                  11: 13098, 12: 17713, 13: 13965, 14: 11815, 15: 13340, 16: 12940, 17: 12939, 18: 18713},
        spells=[264, 266, 5011, 201, 202, 196, 197, 1180, 200, 15590, 674, 2567],
        book=[("Arcane Shot", "Rank 8"), ("Multi-Shot", "Rank 4"), ("Aimed Shot", "Rank 5"), ("Serpent Sting", "Rank 8")],
        trainer_visit=dict(level=60, spells=trainer("Arcane Shot Rank 8", "Multi-Shot Rank 5", "Serpent Sting Rank 8")),
        talent_tree=793, talent_tabs=HUNTER_TABS, talent_nodes=HUNTER_NODES,
        quests=["Westfall", (135, 18, False), (142, 20, False), "Burning Steppes", (4182, 59, True)],
        quest_objs=QUEST_DATA[BRAKKA]["objs"], quest_pages=QUEST_DATA[BRAKKA]["pages"],
        # the party's quests a player at the maximum level finished long ago (the game's completed flag)
        quests_done=[153, 103, 9, 116, 88, 60, 47, 106, 111, 5545, 83, 386],
        turned_in=[(132, 17, -90), (65, 17, -430)],
        fps=40, latency=160)
    tobin = dict(name=TOBIN, guid=GUIDS[TOBIN], cls="PRIEST", role="HEALER", level=18, map=DUSKWOOD, unseen=True,
                 addon=False, dead=True, splitName=True)
    for m in (aldric, maelwyn, brakka):
        m["quest_pages"] = every_page(m["quests"], m["quest_pages"], m.get("german"))
    return [you, aldric, maelwyn, brakka, tobin]


def every_page(quests, written, german=False):
    """A page for every quest in a log: the pages written out above, a short one for the rest (whichever quest the self
    test clicks, its page comes)"""
    import harness
    out = dict(written)
    for q in quests:
        if isinstance(q, tuple) and q[0] not in out:
            title = harness.QUEST_DB.get(q[0], "Quest %d" % q[0])
            out[q[0]] = (dict(summary="Schließt „%s“ ab." % title, text="%s, wie der Questgeber es erzählt." % title,
                              choices=[], rewards=[], xp=300, money=0) if german else
                         dict(summary="Finish %s." % title, text="%s, as the quest giver tells it." % title,
                              choices=[], rewards=[], xp=300, money=0))
    return out


def _member_lua(m):
    """What a member's own client needs beyond the World's fields: real gear and bag IDs"""
    out = []
    if m.get("gear_ids"):
        out.append("GEAR_IDS = { %s }" % ", ".join("[%d] = %d" % kv for kv in sorted(m["gear_ids"].items())))
    if m.get("bag_ids"):
        out.append("BAG_IDS = { %s }" % ", ".join("[%d] = %d" % kv for kv in sorted(m["bag_ids"].items())))
    if m.get("ammo"):
        out.append("AMMO = { id = %d, count = %d }" % (m["ammo"]["id"], m["ammo"]["count"]))
    return "\n".join(out) + "\n"


# What fills the rest of a bag (its used slots beyond the items named): cloth and a few odds and ends
JUNK = [[2589, 20], [4306, 14], [2592, 20], [2589, 9], [4306, 6], [2592, 11], [2672, 5]]


def padded(m):
    """A member's bags slot by slot: the items named, then junk up to the bag's used slots (total minus free), so the
    bag window and the Bags row agree"""
    out = {}
    for b, bag in m.get("bags", {}).items():
        items = [list(x) for x in m.get("contents", {}).get(b, [])]
        used = bag["total"] - bag["free"]
        k = 0
        while len(items) < used:
            items.append(list(JUNK[(k + b) % len(JUNK)]))
            k += 1
        out[b] = {i + 1: x for i, x in enumerate(items[:used])}
    return out


def world_members():
    """The members as the World takes them: the bags filled slot by slot, the real IDs and the ammo in each one's own
    Lua"""
    out = []
    for m in members():
        m = dict(m)
        if "bags" in m:
            m["contents"] = padded(m)
        m["lua"] = m.get("lua", "") + _member_lua(m)
        m.pop("ammo", None)
        out.append(m)
    return out


def _setup(h, w):
    """What the World's fields can't say: the class trainer's last visit, the quests turned in, the Hearthstone's
    cooldown (on the game's clock, from now)"""
    # Maelwyn's game is German (her language row, her quests' pages): the fake client's item texts are English only, so
    # her client reads them as an English one would and only the language row says German
    for m in members():
        if m.get("german"):
            w.clients[m["name"]].execute('PR.ITEM_BY_NAME.language.read = function() return "deDE" end')
    for m in members():
        if not m["addon"]:
            continue
        c = w.clients[h.key_of(m)]
        visit = m.get("trainer_visit")
        if visit:
            spells = ", ".join('{ name = "%s", rank = "%s", level = %d, cost = %d, id = %d }' % s for s in visit["spells"])
            c.execute('PR.SetSetting("trainer", { [UnitGUID("player")] = { at = time(), level = %d, spells = { %s } } })'
                      % (visit["level"], spells))
        if m.get("turned_in"):
            done = ", ".join("{ id = %d, level = %d, at = GetServerTime() + (%d) }" % q for q in m["turned_in"])
            c.execute('PR.SetSetting("turnedIn", { [UnitGUID("player")] = { %s } })' % done)
        c.execute("PR.RefreshOwnRows(); PR.StoreOwnRows()")


# The game facts of the four, as the stand-ins answer them, read from the viewer's fake client (E3)
FACTS_LUA = """function(unit)
    local first, last = UnitName(unit)
    local class, classFile = UnitClass(unit)
    return { guid = UnitGUID(unit), first = first, last = last or "", display = GetUnitName(unit, true),
             class = class, classFile = classFile, level = UnitLevel(unit), faction = (UnitFactionGroup(unit)),
             role = UnitGroupRolesAssigned(unit), connected = UnitIsConnected(unit) and true or false,
             ghost = UnitIsGhost(unit) and true or false, dead = UnitIsDead(unit) and true or false,
             afk = UnitIsAFK(unit) and true or false, dnd = UnitIsDND(unit) and true or false,
             visible = UnitIsVisible(unit) and true or false, healthMax = UnitHealthMax(unit),
             manaMax = UnitPowerMax(unit, 0), map = C_Map.GetBestMapForUnit(unit) }
end"""
FACT_KEYS = ["guid", "first", "last", "display", "class", "classFile", "level", "faction", "role", "connected", "ghost",
             "dead", "afk", "dnd", "visible", "healthMax", "manaMax", "map"]


def facts(h, w):
    c = w.clients[YOU]
    read = c.eval(FACTS_LUA)
    out = []
    for i in range(1, 5):
        t = read("party%d" % i)
        out.append({k: t[k] for k in FACT_KEYS})
    return out


def own_rows(h, w, name):
    """A player's rows as their own AllSet reads them now: [(item name, value)] in Items.lua's order"""
    c = w.clients[name]
    c.execute("PR.RefreshOwnRows()")
    g = c.globals()
    out = []
    for item in g.PR.ITEMS.values():
        v = g.PR.OwnRow(item.name).value
        if v is None and item.name == "questCounts":      # read only while a quest panel watches: the party always has it
            v = g.PR.ReadQuestCounts()
        if v is not None:
            out.append((item.name, v))
    return out


def pages(h, w, name):
    """The pages of a player's quests, as their own AllSet reads one when a quest panel asks: {quest ID: value}"""
    g = w.g(name)
    out = {}
    member = next((m for m in members() if m["name"] == name), {})
    for q in sorted(member.get("quest_pages", {})):
        v = g.PR.ReadQuestPage(q)
        if v:
            out[q] = v
    return out


def realm_now(w):
    return 1796428800 + int(w.now)       # the fake client's GetServerTime at this moment (EPOCH in mock.lua)


def tokens(value, now, item):
    """A row's realm times as offsets from now: decimal seconds as {t:<offset>}, a Hearthstone's cooldown end (base 36,
    tens of seconds, at the start of the row) as {t36:<offset>}. Only times within a day of now count."""
    def dec(m):
        n = int(m.group(0))
        return "{t:%+d}" % (n - now) if abs(n - now) < 86400 else m.group(0)
    if item == "questList":
        value = re.sub(r"(?<=\.)\d{10}(?!\w)", dec, value)
    m = re.match(r"^([0-9a-z]{5,7}):", value) if item == "hearthstone" else None
    if m:
        ends = int(m.group(1), 36) * 10
        if abs(ends - now) < 86400:
            value = "{t36:%+d}" % (ends - now) + value[len(m.group(1)):]
    return value


def fill(value, now):
    """The tokens back to realm times (what AllSet-Tests does, for the tests): the inverse of tokens()"""
    def b36(n):
        digits, out = "0123456789abcdefghijklmnopqrstuvwxyz", ""
        while True:
            n, r = divmod(n, 36)
            out = digits[r] + out
            if n == 0:
                return out
    value = re.sub(r"\{t:([+-]\d+)\}", lambda m: str(now + int(m.group(1))), value)
    return re.sub(r"\{t36:([+-]\d+)\}", lambda m: b36(-(-(now + int(m.group(1))) // 10)), value)


def _flag(h, w, name, key, value):
    """A member's flag (afk) as every client's game shows it"""
    idx = [h.key_of(m) for m in w.members].index(name)
    w.members[idx][key] = value
    keys = [h.key_of(m) for m in w.members]
    for viewer, c in w.clients.items():
        c.globals().ROSTER[idx + 1][key] = value
        me = keys.index(viewer)
        unit = "player" if me == idx else "party%d" % (idx + 1 if idx < me else idx)
        c.globals().FIRE("PLAYER_FLAGS_CHANGED", unit)


def build(h=None):
    """The party's world at the start: you and the four, each with their own AllSet, every row read and the framerate
    and latency rows full. Returns (h, w, start): start is {member: [(item, tokenized value)]} for the three with AllSet"""
    if h is None:
        import harness as h
    w = h.World(world_members())
    _setup(h, w)
    for name in w.clients:
        w.fire(name, "PLAYER_ENTERING_WORLD", True, False)
    w.run(WARMUP)
    for m in members():
        if m.get("afk_after_warmup"):       # AFK only now: an AFK player's framerate isn't sampled (Performance.lua)
            _flag(h, w, m["name"], "afk", True)
        if m.get("inbox"):                  # the mailbox visited
            w.fire(m["name"], "MAIL_INBOX_UPDATE")
        # the Hearthstone used a while ago: its cooldown counts down from now
        if m.get("hearth_left"):
            w.g(m["name"]).HEARTH_CD = w.clients[m["name"]].table_from([w.now - (3600 - m["hearth_left"]), 3600])
            w.fire(m["name"], "BAG_UPDATE_COOLDOWN")
    w.run(5)
    # the party panel open a while: every player holds the others' quest lists, so each one's done row is read
    w.g(YOU).PR.ShowPartyPanel()
    w.run(12)
    w.g(YOU).PR.HidePartyPanel()
    w.run(5)
    now = realm_now(w)
    start = {name: [(item, tokens(v, now, item)) for item, v in own_rows(h, w, name)] for name in (ALDRIC, MAELWYN, BRAKKA)}
    return h, w, start


# The recording (B6: a cycle, ending where it starts): (seconds into the cycle, player, what happens)
def _script(h, w):
    def g(name):
        return w.g(name)

    def loot(name, b, item):
        gg = g(name)
        slot = gg.BAGS[b].total - gg.BAGS[b].free + 1
        gg.CONTENTS[b][slot] = w.clients[name].table_from(item)
        gg.BAGS[b].free = gg.BAGS[b].free - 1
        w.fire(name, "BAG_UPDATE_DELAYED")

    def sell(name, b):
        gg = g(name)
        slot = gg.BAGS[b].total - gg.BAGS[b].free
        gg.CONTENTS[b][slot] = None
        gg.BAGS[b].free = gg.BAGS[b].free + 1
        w.fire(name, "BAG_UPDATE_DELAYED")

    def stack(name, b, slot, count):
        g(name).CONTENTS[b][slot][2] = count
        w.fire(name, "BAG_UPDATE_DELAYED")

    def wear(name, slot, cur):
        g(name).DURABILITY[slot][1] = cur
        w.fire(name, "UPDATE_INVENTORY_DURABILITY")

    def flag(name, key, value):
        _flag(h, w, name, key, value)

    def perf(name, fps, ms):
        g(name).FPS, g(name).LATENCY = fps, ms

    def ammo(name, count):
        g(name).AMMO.count = count
        w.fire(name, "BAG_UPDATE_DELAYED")

    def kill(name, quest, objective, have):
        g(name).QUEST_OBJS[quest][objective][2] = have
        w.fire(name, "QUEST_LOG_UPDATE")

    start = {name: {k: v[1] for k, v in g(name).DURABILITY.items()} for name in (ALDRIC, MAELWYN, BRAKKA)}
    return [
        (20, lambda: loot(ALDRIC, 1, [2592, 3])),                            # Aldric loots Wool Cloth
        (45, lambda: wear(MAELWYN, 16, 52)),                                 # Maelwyn's staff wears
        (60, lambda: flag(BRAKKA, "afk", False)),                            # Brakka is back
        (75, lambda: perf(BRAKKA, 22, 310)),                                 # Brakka in a fight
        (95, lambda: ammo(BRAKKA, 1080)),
        (110, lambda: wear(BRAKKA, 5, 40)),
        (120, lambda: wear(ALDRIC, 5, 80)),                                  # Aldric tanks it
        (125, lambda: wear(ALDRIC, 17, 60)),
        (140, lambda: perf(BRAKKA, 40, 160)),                                # the fight is over
        (150, lambda: loot(BRAKKA, 0, [4306, 6])),                           # Brakka loots Silk Cloth
        (200, lambda: stack(ALDRIC, 0, 2, 19)),                              # Aldric eats Moist Cornbread
        (230, lambda: stack(ALDRIC, 0, 3, 4)),                               # and drinks a Healing Potion
        (260, lambda: ammo(BRAKKA, 960)),
        (300, lambda: loot(ALDRIC, 0, [2589, 4])),                           # Aldric loots Linen Cloth
        (330, lambda: wear(MAELWYN, 16, 40)),
        (360, lambda: flag(BRAKKA, "afk", True)),                            # Brakka goes AFK again
        (420, lambda: wear(ALDRIC, 16, 70)),
        (170, lambda: kill(ALDRIC, 153, 1, 7)),                              # Aldric takes a Red Leather Bandana
        (250, lambda: kill(BRAKKA, 135, 2, 12)),                             # Brakka kills a Defias Smuggler
        (560, lambda: [kill(ALDRIC, 153, 1, 6), kill(BRAKKA, 135, 2, 11)]),  # the cycle ends where it starts
        (540, lambda: [wear(n, s, cur) for n in (ALDRIC, MAELWYN, BRAKKA) for s, cur in start[n].items()]),  # repair
        (555, lambda: [sell(ALDRIC, 1), sell(ALDRIC, 0), stack(ALDRIC, 0, 2, 20), stack(ALDRIC, 0, 3, 5),
                       sell(BRAKKA, 0), ammo(BRAKKA, 1200)]),                # loot sold, food and arrows bought
    ]


def record(h, w):
    """Ten minutes of the party living (B6: a cycle): [(seconds, member, kind, name, value)], kind "row" (an item's
    value, tokenized) or "fact" (afk); read every STEP seconds"""
    script = sorted(_script(h, w), key=lambda x: x[0])
    last = {name: dict(own_rows(h, w, name)) for name in (ALDRIC, MAELWYN, BRAKKA)}
    facts_before = {f["guid"]: f for f in facts(h, w)}
    out, t0, i = [], w.now, 0
    for t in range(STEP, CYCLE + 1, STEP):
        while i < len(script) and script[i][0] <= t:
            w.run(t0 + script[i][0] - w.now)
            script[i][1]()
            i += 1
        w.run(t0 + t - w.now)
        now = realm_now(w)
        for name in (ALDRIC, MAELWYN, BRAKKA):
            rows = dict(own_rows(h, w, name))
            for item, v in rows.items():
                if last[name].get(item) != v:
                    out.append((t, FOUR.index(name) + 1, "row", item, tokens(v, now, item)))
            last[name] = rows
        for f in facts(h, w):
            before = facts_before[f["guid"]]
            for k in ("afk", "dead", "dnd", "ghost"):
                if f[k] != before[k]:
                    out.append((t, [GUIDS[n] for n in FOUR].index(f["guid"]) + 1, "fact", k, f[k]))
            facts_before[f["guid"]] = f
    return out


def ids():
    """Every item, spell, quest and map of the party the game must name: the self test checks the real game knows them"""
    items, quests = set(), set()
    for m in members():
        items |= set(m.get("gear_ids", {}).values()) | set(m.get("bag_ids", {}).values())
        for b in m.get("contents", {}).values():
            items |= {x[0] for x in b}
        if m.get("ammo"):
            items.add(m["ammo"]["id"])
        quests |= {q[0] for q in m.get("quests", []) if not isinstance(q, str)} | {q[0] for q in m.get("turned_in", [])}
    items |= {x[0] for x in JUNK}
    spells = {t[4] for t in TRAINER_SPELLS} | set(TALENT_SPELLS)
    return {"items": sorted(items), "spells": sorted(spells), "quests": sorted(quests), "maps": [STORMWIND, DUSKWOOD]}


def lua_string(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def lua_value(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if v is None:
        return "nil"
    if isinstance(v, (int, float)):
        return repr(v)
    return lua_string(v)


def lua_text(players, start, changes, pages_of=None):
    """AllSet-Tests/SimulatedParty.lua: the four, their rows at the start, the recording"""
    out = ["-- Layer: tools",
           "-- The simulated party (AllSet-Tests' simulate, Holger, 9 Dec 2026): written by scripts/simulated_party.py",
           "-- from the party the Python tests build on the fake client; never edit by hand (python scripts/simulated_party.py",
           "-- writes it again, and a test fails when it differs from what the tests build now). players: the four as the game",
           "-- shows them (map \"same\": your own zone), with the rows their own AllSet read (Items.lua's order; {t:...} and",
           "-- {t36:...} are realm times, offsets from the moment a row goes in) and the pages of their quests by quest ID (sent",
           "-- when a quest panel's W names them); changes: ten minutes of them living, a cycle.",
           "local _, ns = ...",
           "local Tests = ns.Tests",
           "",
           "Tests.SIMULATED_PARTY = {",
           "    cycle = %d," % CYCLE,
           "    players = {"]
    for f, name in zip(players, FOUR):
        out.append("        {")
        for k in FACT_KEYS:
            v = f[k]
            if k == "map" and name in (ALDRIC, BRAKKA):
                v = "same"
            out.append("            %s = %s," % (k, lua_value(v)))
        rows = start.get(name)
        out.append("            allset = %s," % lua_value(rows is not None))
        if pages_of and pages_of.get(name):
            out.append("            pages = {")
            for q, v in sorted(pages_of[name].items()):
                out.append("                [%d] = %s," % (q, lua_string(v)))
            out.append("            },")
        if rows is not None:
            out.append("            rows = {")
            for item, v in rows:
                out.append("                { %s, %s }," % (lua_string(item), lua_string(v)))
            out.append("            },")
        out.append("        },")
    out.append("    },")
    out.append("    ids = {")
    for k, v in sorted(ids().items()):
        out.append("        %s = { %s }," % (k, ", ".join(str(x) for x in v)))
    out.append("    },")
    out.append("    changes = {")
    for t, who, kind, name, v in changes:
        out.append("        { at = %d, who = %d, %s = %s, value = %s }," % (t, who, kind, lua_string(name), lua_value(v)))
    out.append("    },")
    out.append("}")
    return "\n".join(out) + "\n"


def generate():
    """The file's text as the tests build the party now"""
    h, w, start = build()
    players = facts(h, w)
    pages_of = {name: pages(h, w, name) for name in (ALDRIC, MAELWYN, BRAKKA)}
    changes = record(h, w)
    return lua_text(players, start, changes, pages_of)


def main(argv):
    text = generate()
    if "--check" in argv:
        same = os.path.isfile(OUT) and open(OUT, encoding="utf-8").read() == text
        print("AllSet-Tests/SimulatedParty.lua is %s" % ("what the tests build" if same else
              "not what the tests build: run python scripts/simulated_party.py"))
        return 0 if same else 1
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    print("wrote %s" % os.path.relpath(OUT, ROOT))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
