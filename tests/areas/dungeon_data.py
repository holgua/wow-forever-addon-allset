"""The central dungeon file (Holger, 23 Dec 2026): docs/dungeons/dungeons.json holds IDs and numbers only,
docs/dungeons/names.json one name per ID, and DungeonData.lua is what scripts/dungeons.py writes from them; every kind of
mistake in the two files is found; what follows from the facts is worked out, never typed; the changes read by name"""
import copy
import io
import sys
from contextlib import redirect_stdout

from harness import *  # noqa: F401,F403

sys.path.insert(0, os.path.join(REPO, "scripts"))
import dungeons  # noqa: E402

FACTS, NAMES = dungeons.load()


def dungeon(facts, key):
    return next(d for d in facts["dungeons"] if d["id"] == key)


# ---------------------------------------------------------------------------------------------------------------------
# 1. The files as they are
out = io.StringIO()
with redirect_stdout(out):
    code = dungeons.main(["check"])
check(code == 0, "dungeon file: in order, and DungeonData.lua is what it gives (python scripts/dungeons.py writes it)",
      out.getvalue())
toc = open(os.path.join(REPO, "AllSet.toc"), encoding="utf-8").read()
check("DungeonData.lua\nGameData.lua\n" in toc, "dungeon file: DungeonData.lua loads right before GameData.lua, which reads it")
check_eq([k for k in ("dungeons", "npc", "item") if '"name"' in open(os.path.join(REPO, dungeons.FACTS), encoding="utf-8").read()],
         [], "dungeon file: no name field in the central file")
check_eq(len(FACTS["dungeons"]), 37, "dungeon file: 37 dungeons")

# ---------------------------------------------------------------------------------------------------------------------
# 2. Every kind of mistake is found, and only that one


def broken(change, names_too=None):
    facts, names = copy.deepcopy(FACTS), copy.deepcopy(NAMES)
    change(facts)
    if names_too:
        names_too(names)
    return dungeons.faults(facts, names)


def vc(facts):
    return next(b for b in dungeon(facts, "deadmines")["bosses"] if b["npc"] == 639)


def bandanas(facts):
    return next(q for q in dungeon(facts, "deadmines")["quests"] if q["id"] == 214)


def nothing(facts):
    pass


MISTAKES = [
    ("a name in the central file", lambda f: vc(f).update(name="Edwin VanCleef"), None, "is a text"),
    ("a German text in the central file", lambda f: bandanas(f).update(task="Sammelt 10 rote Seidenkopftücher"), None, "is a text"),
    ("a new boss without a name", lambda f: vc(f).update(npc=999999), None, "npc 999999 has no name"),
    ("a new drop without a name", lambda f: vc(f)["drops"].append([999999, 12.5]), None, "item 999999 has no name"),
    ("a name nothing uses", nothing, lambda n: n["npc"].update({"999999": "Nobody"}), "npc 999999 (Nobody) isn't used"),
    ("a kind of name nobody knows", nothing, lambda n: n.update(mount={"1": "X"}), "no kind of ID: mount"),
    ("a spell without a name", lambda f: vc(f)["spells"].append(999999), None, "spell 999999 has no name"),
    ("a spell twice", lambda f: vc(f)["spells"].append(vc(f)["spells"][0]), None, "boss 639: spells"),
    ("health without its level", lambda f: vc(f).update(health=[[4168, None]]), None, "boss 639: health [[4168, None]]"),
    ("health of one enemy too many", lambda f: vc(f)["health"].append([4168, 21]), None, "boss 639: health"),
    ("health without whose it is", lambda f: vc(f).pop("healthFrom"), None, "health from None"),
    ("Wowhead's level that is none", lambda f: vc(f).update(wowheadLevel=[21, None]), None, "Wowhead's level [21, None]"),
    ("a dungeon twice", lambda f: f["dungeons"].append(dungeon(f, "deadmines")), None, "dungeon deadmines is there twice"),
    ("a missing ID", lambda f: vc(f)["drops"].append([None, 5]), None, "an ID that isn't one"),
    ("a drop chance over 100%", lambda f: vc(f)["drops"][0].__setitem__(1, 207), None, "a drop chance outside"),
    ("a boss of an unknown kind", lambda f: vc(f).update(kind="elite"), None, "a boss of kind elite"),
    ("a counted boss without his damage", lambda f: vc(f)["counted"].pop("damage"), None, "boss 639: counted"),
    ("control that takes everything", lambda f: vc(f)["counted"].update(control=1), None, "boss 639: counted"),
    ("a helper without a Power", lambda f: vc(f)["counted"]["helpers"].append([20, 1, 0]), None, "boss 639: counted"),
    ("a boss counted and set by hand", lambda f: vc(f).update(byHand=[[21, 300]]), None, "boss 639: Power by hand"),
    ("a hardest pull that is no boss there", lambda f: dungeon(f, "deadmines")["pull"].update(npc=3654), None, "neither a pack nor one of its bosses"),
    ("adds that join later without a count", lambda f: vc(f).update(later="two"), None, "later two"),
    ("a quest from a level above its own", lambda f: bandanas(f).update({"from": 40}), None, "level 17, from 40"),
    ("an unknown faction", lambda f: bandanas(f).update(faction="both"), None, "quest 214: faction both"),
    ("runs missing for a faction", lambda f: dungeon(f, "deadmines")["runs"].pop("Horde"), None, "runs for Alliance"),
    ("a run time without its source", lambda f: dungeon(f, "deadmines").pop("minutesFrom"), None, "minutes 34 from None"),
    ("a dungeon whose kills nobody has by level", lambda f: dungeon(f, "deadmines")["enemies"].pop("byLevel"), None, "deadmines: byLevel []"),
    ("a level's kills twice", lambda f: dungeon(f, "deadmines")["enemies"]["byLevel"].append([20, 5]), None, "deadmines: byLevel"),
    ("a dungeon without a run time", lambda f: dungeon(f, "deadmines").pop("minutes"), None, "minutes None from recorded"),
    ("a dungeon of no instance", lambda f: dungeon(f, "deadmines").update(instance="mines"), None, "no instance mines"),
    ("a quest told two ways", lambda f: dungeon(f, "blackfathom")["quests"][
        [q["id"] for q in dungeon(f, "blackfathom")["quests"]].index(1740)].update(xp=1), None, "not the same as in the other"),
]
check_eq(dungeons.faults(FACTS, NAMES), [], "dungeon file: no fault as it is")
for what, change, names_too, want in MISTAKES:
    found = broken(change, names_too)
    check(any(want in f for f in found), "dungeon file: %s is found" % what, found)

# What the bosses' spells do (docs/dungeons/spells.json, 24 Dec 2026), for the Tome of Formulae
SPELLS = dungeons.load_spells()
ONE = next(iter(SPELLS["spells"]))
FIGHTS = dungeons.load_fights()


def broken_fights(change):
    fights = copy.deepcopy(FIGHTS)
    change(fights)
    return dungeons.fight_faults(FACTS, fights)


# The words behind the counted bosses' numbers (docs/dungeons/fights.json, 25 Dec 2026), for the Tome of Formulae
check_eq(dungeons.fight_faults(FACTS, FIGHTS), [], "boss fights: no fault as they are")
for what, change, want in (
        ("a counted boss without his words", lambda f: f.pop("639"), "nothing on 639, but the boss is counted"),
        ("a boss nobody has counted", lambda f: f.update({"9156": f["639"]}), "9156 is no counted boss"),
        ("a helper too many", lambda f: f["639"]["helpers"].append({"what": "a pirate"}), "639: 2 helpers in words, 1 in numbers"),
        ("a helper kept out without his Power", lambda f: f["639"]["kept"][0].pop("power"), "639: a helper kept out"),
        ("a timer from nowhere", lambda f: f["639"]["spells"][0].update(timer="heard"), "639: spell"),
        ("a field missing", lambda f: f["639"].pop("levels"), "639: not its fields")):
    found = broken_fights(change)
    check(len(found) == 1 and want in found[0], "boss fights: %s is found" % what, found)


def broken_spells(change):
    spells = copy.deepcopy(SPELLS)
    change(spells)
    return dungeons.spell_faults(FACTS, spells)


check_eq(dungeons.spell_faults(FACTS, SPELLS), [], "boss spells: no fault as they are")
for what, change, want in (
        ("a boss's spell that is missing", lambda s: s["spells"].pop(ONE), "no spell %s, but a boss has it" % ONE),
        ("a spell nobody has", lambda s: s["spells"].update({"999999": {}}), "no boss has spell 999999"),
        ("an unknown word for what it does", lambda s: s["spells"][ONE].update(does=["Bores"]), "spell %s: Bores" % ONE),
        ("an unknown field", lambda s: s["spells"][ONE].update(range=30), "spell %s: range" % ONE),
        ("a cast time that is none", lambda s: s["spells"][ONE].update(cast="long"), "cast long"),
        ("a name for nobody's spell", lambda s: s["named"].update({"999999": ["Bite"]}), "999999 is no boss")):
    found = broken_spells(change)
    check(len(found) == 1 and want in found[0], "boss spells: %s is found" % what, found)

# The release takes the maintainer's name out of every comment (scripts/zip_names.py): a written file with it in would no
# longer be what docs/dungeons/ gives
import zip_names  # noqa: E402

for path, text in ((dungeons.LUA, dungeons.lua()), (dungeons.TEXTS_LUA, dungeons.texts_lua())):
    check(zip_names.clean(text, path) == text, "dungeon file: %s goes into the zip as it is written" % path.rsplit("/", 1)[-1])
# The bosses' texts (docs/dungeons/bosses.json, 23 Dec 2026): AllSet_Bosses/BossTexts.lua is what they give (1. above)
TEXTS = dungeons.load_texts()


def broken_text(key, **change):
    texts = copy.deepcopy(TEXTS)
    texts.setdefault(key, copy.deepcopy(TEXTS["639"])).update(change)
    return dungeons.text_faults(FACTS, texts)


check_eq(dungeons.text_faults(FACTS, TEXTS), [], "boss texts: no fault as they are")
for what, key, change, want in (
        ("a text for nobody", "999999", {}, "999999 is no boss"), ("an unknown field", "639", {"lore": "X."}, "no field lore"),
        ("no pronoun", "639", {"pronoun": None}, "pronoun None"), ("no source", "639", {"sources": []}, "at least one address"),
        ("an unfinished sentence", "639", {"story": "He waits"}, "story isn't a text"),
        ("an empty text", "639", {"place": ""}, "place isn't a text"), ("a double space", "639", {"fight": "He  waits."}, "fight isn't a text"),
        ("jargon", "639", {"fight": "Kill the adds."}, "'adds' isn't in"), ("an ellipsis", "639", {"story": "He waits... long."}, "'...' isn't in")):
    found = broken_text(key, **change)
    check(len(found) == 1 and want in found[0], "boss texts: %s is found" % what, found)
missing = dungeons.missing_texts(FACTS, NAMES, TEXTS)
check("The Deadmines: Miner Johnson (story)" in missing and len(missing) <= 37, "boss texts: what is missing is named, by dungeon", missing[:3])
# Every boss has a text: only a story no source tells is missing
check_eq(missing, ["Hall of Thanes: Plunder (story)",
                   "Ruins of Lordaeron: Viktor the Vile (story), The Abandoned (story), Bjork (story)",
                   "The Deadmines: Miner Johnson (story)", "The Stockade: Bruegal Ironknuckle (story)",
                   "Excavation Site: Saltspine (story), Shadetooth (story)",
                   "Scarlet Monastery (Graveyard): Ironspine (story)", "Razorfen Kraul: Earthcaller Halmgar (story)",
                   "The Drowned City: Umbra (story), Gill (story)", "Krol'Dok Stronghold: Kroog (story)",
                   "Zul'Farrak: Dustwraith (story), Sandarr Dunereaver (story), Zerillis (story)",
                   "Maraudon: Meshlok the Harvester (story)", "Sunken Temple: Spawn of Hakkar (story)",
                   "Blackrock Depths (back): Panzor the Invincible (story)",
                   "Blackrock Spire (Lower): Spirestone Butcher (story), Spirestone Battle Lord (story), Spirestone Lord Magus (story), Crystal Fang (story)",
                   "Blackmaw Hold: Moontouched Wanderer (story), Gortek the Apprentice (story), Sabella No-Eyes (story), Tunnelweb Matriarch (story), Mopes (story)",
                   "Scholomance: Rattlegore (story)", "Stratholme: Skul (story), Stonespine (story)",
                   "Shaper's Terrace: Titanosaur (story), Tor'Rel and Izha'Rel (story), Direhorn Matriarch (story), Thunderhoof (story), King Op (story)"],
         "boss texts: every boss of every dungeon has a text")
group = dungeons.texts_lua(FACTS, NAMES, {"the-seven": {"title": "The Doomed", "pronoun": "them", "place": "Here."},
                                          "5720": {"pronoun": "him", "story": "Two."}})
check('[9035] = { title = "The Doomed",\n      who = "them",\n      place = "Here." },' in group and '[5720] = { story = "Two." },' in group,
      "boss texts: a group's by its name, a pair's by its first NPC, each under the NPC ID the boss window knows", group[-300:])

# ---------------------------------------------------------------------------------------------------------------------
# 3. What follows is worked out


def boss(npc, level, adds, **more):
    return dict(npc=npc, level=level, adds=adds, drops=[], **more)


def counted(health, damage, control=0, *helpers):
    return dict(health=health, damage=damage, control=control, helpers=list(helpers))


def highest(*bosses):
    return dungeons.highest_boss({"bosses": list(bosses)})["npc"]


check_eq(highest(boss(1, 20, 3), boss(2, 21, 0)), 2, "highest boss: by level first")
check_eq(highest(boss(1, 21, 1), boss(2, 21, 0)), 1, "highest boss: the one with more adds among equals")
check_eq(highest(boss(1, 21, 0), boss(2, 21, None)), 2, "highest boss: the later one among equals, unknown adds as none")
check_eq(highest(boss(1, 21, 0, counted=counted(2, 2)), boss(2, 21, 3, counted=counted(1, 1))), 1,
         "highest boss: the one with the most Impact among equals, not the one with the most adds")
check_eq(highest(boss(1, 20, 0), boss(2, 25, 0, kind="rare"), boss(3, 25, 0, kind="optional")), 1,
         "highest boss: rares and optional bosses don't count")
check_eq(highest(boss(1, [55, 56], 0), boss(2, 55, 5)), 1, "highest boss: a group counts at its highest level")
# A boss's fight, [level, Power] of him and his helpers (25 Dec 2026)
rounded = lambda parts: parts and [[lv, round(p, 2)] for lv, p in parts]
check_eq([rounded(dungeons.fight(b)) for b in (
    boss(1, 20, 2, counted=counted(2, 2)), boss(1, 20, 2, counted=counted(4, 1, 0.2, [19, 2, 50])), boss(1, 20, 2, byHand=[[21, 300]]),
    boss(1, 20, 0), boss(1, 20, 3), boss(1, [50, 52], None), boss(1, None, 2))],
         [[[20, 200]], [[20, 250], [19, 125]], [[21, 300]], [[20, 187.5]], [[20, 187.5], [20, 150]], [[52, 187.5]], None],
         "boss's fight: counted from health, damage, helpers and control; set by hand; the rule; none without a level")
check_eq([dungeons.who(NAMES, e) for e in ({"npc": 639}, {"npc": [5720, 5721]}, {"npc": 250627, "count": 4},
                                           {"npc": [9035], "group": "the-seven"})],
         ["Edwin VanCleef", "Weaver and Dreamscythe", "a pack of four Ghouls", "The Seven"],
         "dungeon names: a boss, a pair, a pack, a group with a name of its own")

w = World(party())
g = w.g(LEAD)
PR = g.PR
ranges = {d.name: d for d in PR.DUNGEON_RANGES.values()}
counts = {}
for d in FACTS["dungeons"]:
    r = ranges[NAMES["dungeon"][d["id"]]]
    for side in dungeons.SIDES:
        if d["faction"] in ("both", side):
            shown = r.hordeQuests if side == "Horde" and r.hordeQuests is not None else r.quests
            counts[(d["id"], side)] = (shown, sum(1 for q in d["quests"] if q.get("faction", side) == side))
check_eq({k: v for k, v in counts.items() if v[0] != v[1]}, {}, "dungeon data: each faction's quests are counted from the file")
check_eq(counts[("diremaul-east", "Horde")][0], 4,
         "dungeon data: Dire Maul (East) has 4 Horde quests, not the Alliance's Lethtendris's Web too")

# One number changed moves what follows from it, on every side: VanCleef one level higher
facts = copy.deepcopy(FACTS)
vc(facts).update(level=22)
line = dungeons.lua(facts, NAMES)
part = line.split('"The Deadmines"')[1].split("name = ")[0]
check("bossLevel = 22" in part and "bossParts = { { 22, " in part and line.count("parts = { { 22, 190.8979 }, { 20, 200 } }") == 1,
      "dungeon data: a boss's level changed once changes his fight everywhere the add-on has it", part)

# The side panel's bosses and quests (23 Dec 2026): every one of the file's, by the names of its IDs, the highest level first
check_eq([e["n"] for e in dungeons.highest_first([dict(n=1, level=20), dict(n=2, level=[52, 53]), dict(n=3, level=None),
                                                  dict(n=4, level=53), dict(n=5, level=20)])], [4, 2, 1, 5, 3],
         "dungeon details: the highest level first, a group by its highest, unknown last, the file's order among equals")
bad, n_quests = [], 0
for d in FACTS["dungeons"]:
    got = PR.DungeonDetails(NAMES["dungeon"][d["id"]])
    want = [(dungeons.who(NAMES, b), b["adds"], b.get("later"), b.get("kind"), [tuple(x)[0] for x in b["drops"]])
            for b in dungeons.highest_first(d["bosses"])]
    have = [(b.name, b.adds, b.later, b.kind, [x[1] for x in b.drops.values()]) for b in got.bosses.values()]
    if have != want:
        bad.append((d["id"], "bosses"))
    want = [(q["id"], q.get("faction"), q["level"] or None, dungeons.giver(NAMES, q), NAMES["zone"][str(q["zone"])], q["xp"] or None,
             list(q["rewards"] or [])) for q in dungeons.highest_first(d["quests"])]
    have = [(q.id, q.faction, q.level, q.giver, q.zone, q.xp, list(q.rewards.values())) for q in got.quests.values()]
    n_quests += len(have)
    if have != want:
        bad.append((d["id"], "quests"))
check_eq(bad, [], "dungeon details: every dungeon's bosses and quests as the file has them")
check(n_quests > 200, "dungeon details: every quest that sends you into a dungeon", n_quests)
vc_ = PR.DungeonDetails("The Deadmines")
check(vc_.bosses[1].name == "Edwin VanCleef" and vc_.bosses[1].adds == 2 and vc_.bosses[1].later == 2,
      "dungeon details: VanCleef's two adds and the two that join later")
check(PR.DungeonQuest(214).giver == "Scout Riell" and PR.DungeonQuest(1) is None and PR.DungeonDetails("Nowhere") is None,
      "dungeon details: a quest found by its ID, none for another quest or dungeon")

# ---------------------------------------------------------------------------------------------------------------------
# 4. The quest filter's list: the quests of a dungeon's parts and its other quests, without those marked
for i in FACTS["instances"]:
    d = PR.DUNGEON_BY_KEY[i["key"]]
    check_eq(list(d.quests.values()) if d else None, dungeons.filter_quests(FACTS, i["key"]),
             "quest filter: %s has its quests" % NAMES["instance"][i["key"]])
check_eq([PR.DUNGEON_OF_QUEST[q] and PR.DUNGEON_OF_QUEST[q].key for q in (214, 95250, 92401, 95790, 373, 1740)],
         ["deadmines", "lordaeron", "lordaeron", "shapers", None, None],
         "quest filter: Ruins of Lordaeron and Shaper's Terrace are on it (23 Dec 2026), a quest marked filter: false isn't")
check_eq(PR.DUNGEON_BY_MAP[291].key, "deadmines", "quest filter: a dungeon by the game's map ID")

# ---------------------------------------------------------------------------------------------------------------------
# 5. For a reader: names beside the IDs
now = dungeons.readable(FACTS, NAMES)
check_eq(now[("The Deadmines", "Edwin VanCleef (639)", "level")], "21", "dungeon file, readable: a boss by name")
check_eq([now[(d, "hardest pull", "")] for d in ("The Deadmines", "Ruins of Lordaeron")],
         ["Mr. Smite", "a pack of four Ghouls, count 4, level 16, power 100"], "dungeon file, readable: a dungeon's hardest pull")
then = dungeons.readable(facts, NAMES)
check_eq({k: (now[k], then[k]) for k in now if now[k] != then[k]},
         {("The Deadmines", "Edwin VanCleef (639)", "level"): ("21", "22")},
         "dungeon file, readable: a change is told by name")
out = io.StringIO()
with redirect_stdout(out):
    code = dungeons.main(["show", "deadmines"])
check(code == 0 and "Edwin VanCleef (639), drops Cruel Barb (5191): 20.7%" in out.getvalue(),
      "dungeons.py show: a dungeon with the names beside its IDs", out.getvalue()[:300])

