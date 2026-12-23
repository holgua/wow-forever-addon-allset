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
    ("a kind of name nobody knows", nothing, lambda n: n.update(spell={"1": "X"}), "no kind of ID: spell"),
    ("a dungeon twice", lambda f: f["dungeons"].append(dungeon(f, "deadmines")), None, "dungeon deadmines is there twice"),
    ("a missing ID", lambda f: vc(f)["drops"].append([None, 5]), None, "an ID that isn't one"),
    ("a drop chance over 100%", lambda f: vc(f)["drops"][0].__setitem__(1, 207), None, "a drop chance outside"),
    ("a boss of an unknown kind", lambda f: vc(f).update(kind="elite"), None, "a boss of kind elite"),
    ("a quest from a level above its own", lambda f: bandanas(f).update({"from": 40}), None, "level 17, from 40"),
    ("an unknown faction", lambda f: bandanas(f).update(faction="both"), None, "quest 214: faction both"),
    ("runs missing for a faction", lambda f: dungeon(f, "deadmines")["runs"].pop("Horde"), None, "runs for Alliance"),
    ("a dungeon of no instance", lambda f: dungeon(f, "deadmines").update(instance="mines"), None, "no instance mines"),
    ("a quest told two ways", lambda f: dungeon(f, "blackfathom")["quests"][
        [q["id"] for q in dungeon(f, "blackfathom")["quests"]].index(1740)].update(xp=1), None, "not the same as in the other"),
]
check_eq(dungeons.faults(FACTS, NAMES), [], "dungeon file: no fault as it is")
for what, change, names_too, want in MISTAKES:
    found = broken(change, names_too)
    check(any(want in f for f in found), "dungeon file: %s is found" % what, found)

# ---------------------------------------------------------------------------------------------------------------------
# 3. What follows is worked out


def boss(npc, level, adds, **more):
    return dict(npc=npc, level=level, adds=adds, drops=[], **more)


def highest(*bosses):
    return dungeons.highest_boss({"bosses": list(bosses)})["npc"]


check_eq(highest(boss(1, 20, 3), boss(2, 21, 0)), 2, "highest boss: by level first")
check_eq(highest(boss(1, 21, 1), boss(2, 21, 0)), 1, "highest boss: the one with more adds among equals")
check_eq(highest(boss(1, 21, 0), boss(2, 21, None)), 2, "highest boss: the later one among equals, unknown adds as none")
check_eq(highest(boss(1, 20, 0), boss(2, 25, 0, kind="rare"), boss(3, 25, 0, kind="optional")), 1,
         "highest boss: rares and optional bosses don't count")
check_eq(highest(boss(1, [55, 56], 0), boss(2, 55, 5)), 1, "highest boss: a group counts at its highest level")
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
dungeon(facts, "deadmines")["pull"]["parts"][0][0] = 22
line = dungeons.lua(facts, NAMES)
check("bossLevel = 22" in line.split('name = "The Deadmines"')[1].split('name = "')[0],
      "dungeon data: a boss's level changed once changes the highest boss the add-on gets")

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
then = dungeons.readable(facts, NAMES)
check_eq({k: (now[k], then[k]) for k in now if now[k] != then[k]},
         {("The Deadmines", "Edwin VanCleef (639)", "level"): ("21", "22"),
          ("The Deadmines", "hardest pull", ""): ("Edwin VanCleef, [[21, 4.166]]", "Edwin VanCleef, [[22, 4.166]]")},
         "dungeon file, readable: a change is told by name")
out = io.StringIO()
with redirect_stdout(out):
    code = dungeons.main(["show", "deadmines"])
check(code == 0 and "Edwin VanCleef (639), drops Cruel Barb (5191): 20.7%" in out.getvalue(),
      "dungeons.py show: a dungeon with the names beside its IDs", out.getvalue()[:300])

