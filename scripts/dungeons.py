"""The dungeons, one central file for the add-on and the Dungeon Climb page (Holger, 23 Dec 2026: "mostly IDs and numbers
and data structures").

docs/dungeons/dungeons.json holds every fact once, as IDs and numbers: no names, no sentences, no translations.
docs/dungeons/names.json has one English name per ID. This writes DungeonData.lua from both, the only place the add-on has
its dungeons; tests/areas/dungeon_data.py fails when the file isn't what they give. scripts/climb.py writes the Dungeon
Climb page from the same two. What follows from the facts is never
typed: a boss's Power, the highest boss, the number of quests, the quest filter's list (here), the start levels
(DungeonRating.lua). docs/dungeons/README.md has every field.

docs/dungeons/thunder-dome.html, the Thunder Dome, is the spec of the math that grades a party against a dungeon (Holger, 24
Dec 2026: "another code-connected artifact like the double pyramid"): every number of it once, in its <script id="spec">
block, which becomes PR.DUNGEON_SPEC in DungeonData.lua. The page itself is built from it, the facts above and the double
pyramid's numbers; tests/areas/thunder_dome.py runs its math against the add-on's.

docs/dungeons/spells.json holds what each spell of a boss does, by its spell ID, for that page alone, and
docs/dungeons/fights.json the words behind the numbers a boss's Power is counted from: his helpers, his spells, by boss.

docs/dungeons/bosses.json holds what the boss window tells of a boss, by its NPC ID (a group by its name in dungeons.json).
It becomes AllSet_Bosses/BossTexts.lua, an add-on of its own that the game loads with the first click on a boss.

  python scripts/dungeons.py                 writes DungeonData.lua and AllSet_Bosses/BossTexts.lua
  python scripts/dungeons.py check           fails on a fault in the files, or when the Lua isn't what they give
  python scripts/dungeons.py texts           what is missing in the boss texts, by dungeon
  python scripts/dungeons.py show deadmines  a dungeon with the names beside its IDs
  python scripts/dungeons.py changes [ref]   what changed since a git ref (origin/main), by name: for the pull request
  python scripts/dungeons.py page            builds the Thunder Dome, _thunder-dome/index.html
  python scripts/dungeons.py sha256          the checksum of that page, to compare with the published one
"""
import hashlib
import json
import os
import re
import subprocess
import sys

import readiness_spec

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FACTS = "docs/dungeons/dungeons.json"
NAMES = "docs/dungeons/names.json"
TEXTS = "docs/dungeons/bosses.json"
SPELLS = "docs/dungeons/spells.json"
FIGHTS = "docs/dungeons/fights.json"
PAGE = "docs/dungeons/thunder-dome.html"
LUA = os.path.join(REPO, "DungeonData.lua")
TEXTS_LUA = os.path.join(REPO, "AllSet_Bosses", "BossTexts.lua")
PAGE_OUT = os.path.join(REPO, "_thunder-dome", "index.html")
SIDES = ("Alliance", "Horde")
TIMED = ("recorded", "videos", "half")          # where a run time comes from (docs/dungeons/README.md)
# What a boss's entry has for the math: his Power is counted from it, or was set by hand (docs/dungeons/README.md)
POWER_FACTS = ("counted", "byHand")
# What it has for the Thunder Dome alone: known, but in no math
FIGHT_FACTS = ("wowheadLevel", "health", "healthFrom", "spells")
MEASURED = ("classic", "forever")                 # whose health it is
TIMERS = ("logged", "original timer", "middle timer")      # where a spell's timer comes from: recorded groups, Classic, a guess
CONTROLS = ("stun", "fear", "confuse", "silence", "charm", "disarm")
# What a spell does, in the words of spells.json
DOES = ("Stuns", "Fears", "Sleeps", "Mind control", "Transforms", "Holds in place", "Silences", "Disarms", "Knocks back", "Calls help",
        "Heals", "Cuts healing", "Shields", "Hits harder", "Weakens", "Damage to all near", "Damage")
COUNTS = {2: "two", 3: "three", 4: "four", 5: "five", 6: "six"}
WIDTH = 120
HEAD = """-- Layer: shared
-- AllSet: the dungeons, for the dungeon panel and the quest filter. Written by scripts/dungeons.py from
-- docs/dungeons/dungeons.json (IDs and numbers), docs/dungeons/names.json and docs/dungeons/thunder-dome.html (the math's
-- numbers). Never edit by hand: change those, then run the script.
-- PR.DUNGEON_BANDS: the dungeon panel's level columns.
-- PR.DUNGEON_RANGES: 37 dungeons, Classic's split ones by their parts. Each: its name (a split part in brackets), faction
-- ("Alliance", "Horde" or "both"), zone, last (the last level where about 9 of 10 kills give experience; no start:
-- DungeonRating.lua works each out once at load, with the function that scores a party), kills (how the kills spread over
-- the enemies' levels, each { level, how many }; none: all of them give experience up to the highest level), runs (how
-- many runs take a group from its start through its last level), quests (the
-- Alliance's for a dungeon of both; hordeRuns and hordeQuests: the Horde's, where they differ), new (new in WoW Forever);
-- the hardest pull (pull, its name, and pullParts) and the highest boss (boss, bossLevel and bossParts), often one and the
-- same. A fight's parts are its enemies by level, each { level, Power }: a boss's Power and his helpers', more by what his
-- control takes from the party. Rares and optional bosses don't count.
-- PR.DUNGEON_SPEC: the numbers of the math that grades a party against a dungeon (DungeonRating.lua), as the Thunder Dome,
-- its spec, has them; byHand, the Power of a boss nobody has counted and of each of his adds, is in the parts already.
-- PR.DUNGEONS: the quest filter's dungeons in level order (GameData.lua builds its lookups from it). Each: key, the
-- filter's saved name ("d:deadmines"); name, in English, for a client whose map names don't know it; map, the game's map ID,
-- whose name this client gives in its own language (none where Forever's own map isn't known yet); quests, the quest IDs.
-- PR.DUNGEON_DETAILS: each dungeon's bosses and quests by its name, for its side panel and the quest panel, the highest level
-- first; a function that makes them (GameData.lua keeps the one shown), so the 36 others cost next to nothing. A boss: name,
-- npc (the game's NPC ID, whose model the boss window draws; a pair's or a group's first), level (or "52-53"; none: not
-- known), parts (his fight's, the same wherever he stands; none without a level), adds (none: not known), more (at least
-- that many), later (how many more join during the fight), kind ("rare" or
-- "optional"), drops, each { item ID, chance in percent (none: not known) }. A quest: id, faction (none: everyone who can
-- enter), level, from (the level it can be taken at), giver, zone and x, y (where the giver is), xp (none: not known),
-- rewards (item IDs). Quest and item names come from the game.
local _, ns = ...
local PR = ns.PR

"""
TEXTS_HEAD = """-- Layer: texts
-- AllSet_Bosses: what the boss window (AllSet's BossPanel.lua) tells of a boss. Written by scripts/dungeons.py from
-- docs/dungeons/bosses.json. Never edit by hand: change that, then run the script.
-- An add-on of its own that the game loads on demand: Lua keeps a file's texts in memory from the moment the file is
-- loaded, so only who clicks a boss pays for them (23 Dec 2026).
-- By NPC ID, a pair's or a group's first as DungeonData.lua has it. Each: title (the game's own, under the name), who
-- ("her", "it" or "them", for "Where to find her"; none: "him"), story, fight, place; what nobody knows is left out.
AllSet.Data.SetBossTexts({
"""
TEXT_FIELDS = ("story", "fight", "place")
PRONOUNS = ("him", "her", "it", "them")
JARGON = re.compile(r"\b(adds?|aggro|CC|DPS|mobs?)\b|\.\.\.|\u2026")     # not in a text (refine/boss-texts: quest-text prose)


def _read(path, ref=None):
    if ref:
        run = subprocess.run(["git", "show", "%s:%s" % (ref, path)], cwd=REPO, capture_output=True, text=True, encoding="utf-8")
        return json.loads(run.stdout) if run.returncode == 0 else None
    return json.load(open(os.path.join(REPO, path), encoding="utf-8"))


def load():
    """The facts and the names"""
    return _read(FACTS), _read(NAMES)


def load_texts():
    """The bosses' texts"""
    return _read(TEXTS)


def load_spells():
    """What the bosses' spells do, and the spells known by name only"""
    return _read(SPELLS)


def load_fights():
    """The words behind the counted bosses' numbers"""
    return _read(FIGHTS)


def load_page():
    """The Thunder Dome's source"""
    return open(os.path.join(REPO, PAGE), encoding="utf-8").read()


def spec(page=None):
    """The numbers of the math that grades a party against a dungeon"""
    return readiness_spec.load(page or load_page())


def _list(v):
    return v if isinstance(v, list) else [v]


def who(names, entry):
    """A boss's or a pull's name: its group's, or its NPCs' ("Weaver and Dreamscythe", "a pack of four Ghouls")"""
    if "group" in entry:
        return names["group"][entry["group"]]
    name = " and ".join(names["npc"][str(i)] for i in _list(entry["npc"]))
    return "a pack of %s %ss" % (COUNTS[entry["count"]], name) if "count" in entry else name


def _top(level):
    return max(v or 0 for v in _list(level))


def fight(boss, numbers=None):
    """A boss's fight, the same wherever he stands: [level, Power] of him and of his helpers, or None without a level. Counted:
    his Power from his health and damage (times an ordinary elite's, whose Power is 100), and all of it more by what his
    control takes from the party. Else set by hand, else the Thunder Dome's rule for a boss nobody has counted (`byHand`).
    The page's fightOf is the spec of this"""
    level, rule = _top(boss["level"]), (numbers or spec())["byHand"]
    if "counted" in boss:
        c = boss["counted"]
        parts = [[level, 100 * (c["health"] * c["damage"]) ** 0.5]] + [[lv, n * power] for lv, n, power in c["helpers"]]
        return [[lv, power / (1 - c["control"])] for lv, power in parts]
    if "byHand" in boss:
        return boss["byHand"]
    return [[level, rule["boss"]]] + ([[level, rule["add"] * boss["adds"]]] if boss["adds"] else []) if level else None


def pull_boss(dungeon):
    """The boss of the hardest pull, None for a pack"""
    npcs = set(_list(dungeon["pull"]["npc"]))
    return None if "count" in dungeon["pull"] else next(b for b in dungeon["bosses"] if npcs == set(_list(b["npc"])))


def pull_fight(dungeon, numbers=None):
    """The hardest pull's fight"""
    pull, boss = dungeon["pull"], pull_boss(dungeon)
    return fight(boss, numbers) if boss else [[pull["level"], pull["count"] * pull["power"]]]


def highest_boss(dungeon, numbers=None):
    """The highest boss, the one with the most Impact among equals, the later one among those; no rares, no optional ones"""
    numbers = numbers or spec()

    def rank(b):
        return _top(b["level"]), sum(power * numbers["impact"]["perLevel"] ** level for level, power in fight(b, numbers) or [])
    best = None
    for b in dungeon["bosses"]:
        if "kind" not in b and (best is None or rank(b) >= rank(best)):
            best = b
    return best


def quests_of(dungeon, side):
    """The dungeon's quests a player of that faction can do"""
    if dungeon["faction"] not in ("both", side):
        return []
    return [q for q in dungeon["quests"] if q.get("faction", side) == side]


def filter_quests(facts, key):
    """The quest filter's quest IDs of one of the game's dungeons"""
    ids = {q["id"] for d in facts["dungeons"] if d["instance"] == key for q in d["quests"] if q.get("filter", True)}
    return sorted(ids.union(next(i for i in facts["instances"] if i["key"] == key).get("otherQuests", [])))


# ----- The Lua -----

def _q(v):
    return json.dumps(v, ensure_ascii=False)


def _wrap(parts, first, rest):
    """The parts joined with ", ", broken into lines of at most WIDTH"""
    lines, line = [], first
    for i, p in enumerate(parts):
        p += "," if i < len(parts) - 1 else ""
        if len(line) + len(p) + 1 > WIDTH:
            lines.append(line.rstrip())
            line = rest
        line += p + " "
    return "\n".join(lines + [line.rstrip()])


def _parts(parts):
    """A fight's parts, those of one level together"""
    by_level = {}
    for level, power in parts:
        by_level[level] = by_level.get(level, 0) + power
    return "{ %s }" % ", ".join("{ %d, %s }" % (lv, ("%.4f" % p).rstrip("0").rstrip(".")) for lv, p in by_level.items())


def _runs(r):
    return "-".join(str(v) for v in dict.fromkeys(r))


def _range(names, d, numbers):
    home = "Horde" if d["faction"] == "Horde" else "Alliance"
    out = ["name = " + _q(names["dungeon"][d["id"]]), "faction = " + _q(d["faction"]),
           "zone = " + _q(names["zone"][str(d["zone"])]), "last = %d" % d["lastLevel"]]
    if "byLevel" in d["enemies"]:
        levels = ["{ %d, %s }" % (lv, n) for lv, n in d["enemies"]["byLevel"]]
        levels[0], levels[-1] = "kills = { " + levels[0], levels[-1] + " }"
        out += levels
    out += ["runs = " + _q(_runs(d["runs"][home])), "quests = %d" % len(quests_of(d, home))]
    if d["faction"] == "both":
        if d["runs"]["Horde"] != d["runs"]["Alliance"]:
            out.append("hordeRuns = " + _q(_runs(d["runs"]["Horde"])))
        if len(quests_of(d, "Horde")) != len(quests_of(d, "Alliance")):
            out.append("hordeQuests = %d" % len(quests_of(d, "Horde")))
    if d.get("new"):
        out.append("new = true")
    boss = highest_boss(d, numbers)
    fights = ["pull = " + _q(who(names, pull_boss(d) or d["pull"])), "pullParts = " + _parts(pull_fight(d, numbers)),
              "boss = " + _q(who(names, boss)), "bossLevel = %d" % _top(boss["level"]),
              "bossParts = %s }," % _parts(fight(boss, numbers))]
    return _wrap(out + [""], "    { ", "      ").rstrip() + "\n" + _wrap(fights, "      ", "      ")


def _levels(level):
    """A level as it is read: "21", "52-53" for a group"""
    return str(level) if not isinstance(level, list) else _q("%d-%d" % tuple(level))


def highest_first(entries):
    """The bosses or quests by level, the highest first; as the file has them among equals"""
    def rank(e):
        levels = [v or 0 for v in _list(e["level"])]
        return -levels[-1], -levels[0]
    return sorted(entries, key=rank)


def giver(names, quest):
    """Who or what gives the quest, by name: an NPC, an item or an object"""
    kind, i = next(iter(quest["giver"].items())) if isinstance(quest["giver"], dict) else ("npc", quest["giver"])
    return names[kind][str(i)]


def _details(names, d, numbers):
    out = ["    [%s] = function() return {" % _q(names["dungeon"][d["id"]]), "      bosses = {"]
    for b in highest_first(d["bosses"]):
        f = ["name = " + _q(who(names, b)), "npc = %d" % _list(b["npc"])[0]]
        f += ["level = " + _levels(b["level"]), "parts = " + _parts(fight(b, numbers))] if b["level"] else []
        f += ["adds = %d" % b["adds"]] if b["adds"] is not None else []
        f += ["more = true"] if b.get("more") else []
        f += ["later = %d" % b["later"]] if b.get("later") else []
        f += ["kind = " + _q(b["kind"])] if "kind" in b else []
        drops = ["{ %s }" % ", ".join(str(v) for v in drop if v is not None) for drop in b["drops"]]
        if drops:                                         # one by one: a long list goes on over the next lines
            drops[0] = "drops = { " + drops[0]
            drops[-1] += " } },"
        f += drops or ["drops = {} },"]
        out.append(_wrap(f, "        { ", "          "))
    out += ["      },", "      quests = {"]
    for q in highest_first(d["quests"]):
        f = ["id = %d" % q["id"]]
        f += ["faction = " + _q(q["faction"])] if "faction" in q else []
        f += ["level = %d" % q["level"]] if q["level"] else []
        f += ["from = %d" % q["from"]] if q["from"] else []
        f += ["giver = " + _q(giver(names, q)), "zone = " + _q(names["zone"][str(q["zone"])])]
        f += ["x = %s, y = %s" % tuple(q["at"])] if q.get("at") else []
        f += ["xp = %d" % q["xp"]] if q["xp"] else []
        f += ["rewards = { %s } }," % ", ".join(str(i) for i in q["rewards"]) if q["rewards"] else "rewards = {} },"]
        out.append(_wrap(f, "        { ", "          "))
    return "\n".join(out + ["      } } end,"])


def lua(facts=None, names=None, page=None):
    """DungeonData.lua as the two files and the Thunder Dome give it"""
    if facts is None:
        facts, names = load()
    numbers = spec(page)
    out = [HEAD + "PR.DUNGEON_BANDS = { %s }\n" % ", ".join("{ %d, %d }" % tuple(b) for b in facts["bands"]),
           "PR.DUNGEON_SPEC = %s\n" % readiness_spec._lua(numbers), "PR.DUNGEON_RANGES = {"]
    out += [_range(names, d, numbers) for d in facts["dungeons"]] + ["}\n", "PR.DUNGEONS = {"]
    for i in facts["instances"]:
        ids = [str(q) for q in filter_quests(facts, i["key"])]
        ids[0], ids[-1] = "quests = { " + ids[0], ids[-1] + " } },"
        if len(ids) == 1:
            ids = ["quests = { %s } }," % filter_quests(facts, i["key"])[0]]
        out.append(_wrap(["key = " + _q(i["key"]), "name = " + _q(names["instance"][i["key"]]),
                          "map = %s" % (i.get("map") or "nil")] + ids, "    { ", "        "))
    out += ["}\n", "PR.DUNGEON_DETAILS = {"] + [_details(names, d, numbers) for d in facts["dungeons"]]
    return "\n".join(out + ["}", ""])


def text_key(boss):
    """Where a boss's texts stand in bosses.json: its group's name, else its NPC ID, a pair's first"""
    return boss["group"] if "group" in boss else str(_list(boss["npc"])[0])


def texts_lua(facts=None, names=None, texts=None):
    """AllSet_Bosses/BossTexts.lua as the files give it, in the dungeons' order"""
    if facts is None:
        facts, names = load()
    texts = load_texts() if texts is None else texts
    out = []
    for d in facts["dungeons"]:
        told = [b for b in d["bosses"] if text_key(b) in texts]
        out += ["    -- " + names["dungeon"][d["id"]]] if told else []
        for b in told:
            t = texts[text_key(b)]
            f = [("title", t.get("title")), ("who", t["pronoun"] if t["pronoun"] != "him" else None)]
            f = ["%s = %s" % (k, _q(v)) for k, v in f + [(k, t.get(k)) for k in TEXT_FIELDS] if v]
            out.append("    [%d] = { %s }," % (_list(b["npc"])[0], ",\n      ".join(f)))
    return TEXTS_HEAD + "\n".join(out + ["})", ""])


# ----- The Thunder Dome -----

def page_facts(facts, names, numbers=None):
    """The dungeons as the Thunder Dome takes them: the levels, the run time and what is known about every boss (`fights`),
    with the places of the hardest pull's (`pull`; none for a pack, which is `pack`) and the highest boss (`boss`) among them"""
    texts, named, words, out = load_texts(), load_spells()["named"], load_fights(), []
    for d in facts["dungeons"]:
        pull, own = d["pull"], pull_boss(d)
        entry = {"id": d["id"], "name": names["dungeon"][d["id"]], "faction": d["faction"], "last": d["lastLevel"],
                 "minutes": d["minutes"], "how": d["minutesFrom"], "pull": d["bosses"].index(own) if own else None,
                 "boss": d["bosses"].index(highest_boss(d, numbers))}
        if not own:
            entry["pack"] = {"n": pull["count"], "name": names["npc"][str(pull["npc"])], "level": pull["level"], "power": pull["power"]}
        if "byLevel" in d["enemies"]:
            entry["kills"] = d["enemies"]["byLevel"]
        out.append(dict(entry, fights=[_fight(names, b, texts, named, words) for b in d["bosses"]]))
    return out


def _fight(names, boss, texts, named, words):
    """What is known about a boss, as the Thunder Dome's pyramid shows it"""
    key = text_key(boss)
    out = dict({"name": who(names, boss)}, **{k: boss[k] for k in ("level", "adds", "byHand") + FIGHT_FACTS if k in boss})
    out.update({"kind": boss["kind"]} if "kind" in boss else {})
    out.update((k, v) for k, v in (("named", named.get(key)), ("fight", texts.get(key, {}).get("fight"))) if v)
    if "counted" in boss:
        w = words[key]
        helpers = [dict(level=lv, n=n, power=p, **said) for (lv, n, p), said in zip(boss["counted"]["helpers"], w["helpers"])]
        kept = [dict({k: v for k, v in h.items() if k != "count"}, n=h["count"]) for h in w.get("kept", [])]
        out["counted"] = dict(boss["counted"], **dict(w, helpers=helpers, kept=kept))
    return out


def page_html(facts=None, names=None, page=None):
    """The Thunder Dome: its source with the double pyramid's numbers and the dungeons in it"""
    if facts is None:
        facts, names = load()
    page, pyramid = page or load_page(), readiness_spec.load()
    numbers = {k: pyramid[v] for k, v in (("split", "split"), ("colors", "readinessColors"), ("phrases", "phrases"))}
    lines = ",\n".join(json.dumps(d, ensure_ascii=False) for d in page_facts(facts, names, spec(page)))
    spells = ",\n".join("%s:%s" % (_q(i), json.dumps(dict(name=names["spell"][i], **s), ensure_ascii=False))
                       for i, s in load_spells()["spells"].items())
    for mark, text in (("@PYRAMID@", json.dumps(numbers, ensure_ascii=False)), ("@FACTS@", "[\n%s\n]" % lines),
                       ("@SPELLS@", "{\n%s\n}" % spells)):
        page = page.replace(_q(mark), text)
    return page


def page_sha256():
    return hashlib.sha256(page_html().encode("utf-8")).hexdigest()


# ----- What must hold -----

def used_ids(facts):
    """Every ID and key the facts use, by the names' groups. A dungeon's otherQuests need no name: the game gives it"""
    used = {k: set() for k in ("dungeon", "instance", "zone", "npc", "group", "item", "quest", "object", "spell")}
    used["instance"].update(i["key"] for i in facts["instances"])
    for d in facts["dungeons"]:
        used["dungeon"].add(d["id"])
        used["zone"].add(d["zone"])
        for b in d["bosses"] + [d["pull"]]:
            used["npc"].update(_list(b["npc"]))
            used["group"].update([b["group"]] if "group" in b else [])
            used["item"].update(i for i, _ in b.get("drops", []))
            used["spell"].update(b.get("spells", []))
        for q in d["quests"]:
            used["quest"].add(q["id"])
            used["zone"].add(q["zone"])
            used["item"].update(q["rewards"] or [])
            used["npc"].update([q["target"]["npc"]] if "target" in q else [])
            for kind, i in (q["giver"].items() if isinstance(q["giver"], dict) else [("npc", q["giver"])]):
                used[kind].add(i)
    return {k: {str(i) for i in v} for k, v in used.items()}


def _strings(v):
    if isinstance(v, dict):
        return [s for x in v.values() for s in _strings(x)]
    return [s for x in v for s in _strings(x)] if isinstance(v, list) else [v] if isinstance(v, str) else []


def _is_id(v):
    return isinstance(v, int) and not isinstance(v, bool) and v > 0


def faults(facts=None, names=None):
    """What is wrong in the two files, one line each"""
    if facts is None:
        facts, names = load()
    out = ["%s: %r is a text, not an ID or a number" % (FACTS, s) for s in _strings(facts)
           if s not in SIDES and not re.fullmatch(r"[a-z]+(-[a-z]+)*", s)]
    used = used_ids(facts)
    for kind in used:
        have = set(names.get(kind, {}))
        out += ["%s: %s %s has no name" % (NAMES, kind, i) for i in sorted(used[kind] - have)]
        out += ["%s: %s %s (%s) isn't used any more" % (NAMES, kind, i, names[kind][i]) for i in sorted(have - used[kind])]
    out += ["%s: no kind of ID: %s" % (NAMES, k) for k in names if k not in used]
    keys = [i["key"] for i in facts["instances"]]
    for what, ids in (("instance", keys), ("dungeon", [d["id"] for d in facts["dungeons"]])):
        out += ["%s: %s %s is there twice" % (FACTS, what, i) for i in sorted({i for i in ids if ids.count(i) > 1})]
    out += ["%s: instance %s has no quests" % (FACTS, k) for k in keys if not filter_quests(facts, k)]
    quests = {}
    for d in facts["dungeons"]:
        def bad(text):
            out.append("%s: %s: %s" % (FACTS, d["id"], text))
        if d["instance"] not in keys:
            bad("no instance " + str(d["instance"]))
        if d["faction"] not in SIDES + ("both",):
            bad("faction " + str(d["faction"]))
        if set(d["runs"]) != (set(SIDES) if d["faction"] == "both" else {d["faction"]}):
            bad("runs for " + ", ".join(d["runs"]))
        if not _is_id(d.get("minutes")) or d.get("minutesFrom") not in TIMED:
            bad("minutes %s from %s" % (d.get("minutes"), d.get("minutesFrom")))
        if not any("kind" not in b and b["level"] for b in d["bosses"]):
            bad("no boss that counts")
        pull = d["pull"]
        if set(pull) != {"npc", "count", "level", "power"} and (set(pull) != {"npc"} or pull["npc"] not in [b["npc"] for b in d["bosses"]]):
            bad("a hardest pull that is neither a pack nor one of its bosses: %s" % pull)
        for b in d["bosses"]:
            if b.get("kind") not in (None, "rare", "optional"):
                bad("a boss of kind " + str(b["kind"]))
            if "later" in b and not _is_id(b["later"]):
                bad("boss %s: later %s" % (b["npc"], b["later"]))
            if not all(_is_id(i) for i in _list(b["npc"])) or not all(_is_id(i) for i, _ in b["drops"]):
                bad("boss %s: an ID that isn't one" % b["npc"])
            if not all(_is_id(v) for v in _list(b.get("wowheadLevel", 1))):
                bad("boss %s: Wowhead's level %s" % (b["npc"], b["wowheadLevel"]))
            if not all(_is_id(h) and _is_id(level) for h, level in b.get("health", [])) or len(b.get("health", [])) > len(_list(b["npc"])):
                bad("boss %s: health %s" % (b["npc"], b["health"]))
            if ("health" in b) != (b.get("healthFrom") in MEASURED):
                bad("boss %s: health from %s" % (b["npc"], b.get("healthFrom")))
            c = b.get("counted")
            if c and not (set(c) == {"health", "damage", "control", "helpers"} and c["health"] > 0 and c["damage"] > 0
                          and 0 <= c["control"] < 1 and b["level"] and b["adds"] is not None
                          and all(_is_id(lv) and n > 0 and power > 0 for lv, n, power in c["helpers"])):
                bad("boss %s: counted %s" % (b["npc"], c))
            if "byHand" in b and (c or not 1 <= len(b["byHand"]) <= 2 or not all(_is_id(lv) and p > 0 for lv, p in b["byHand"])):
                bad("boss %s: Power by hand %s" % (b["npc"], b["byHand"]))
            if not all(_is_id(i) for i in b.get("spells", [])) or len(set(b.get("spells", []))) < len(b.get("spells", [])):
                bad("boss %s: spells %s" % (b["npc"], b["spells"]))
            if not all(c is None or 0 < c <= 100 for _, c in b["drops"]):
                bad("boss %s: a drop chance outside 0 to 100" % b["npc"])
        e = d["enemies"]
        if not 1 <= e["levels"][0] <= e["levels"][1] <= 60 + 3 or e["kinds"] < 1 or e["kills"] < 1:
            bad("enemies %s" % e)
        if ("xpShare" in e) != (d["lastLevel"] < 60) or not all(v is None or 0 <= v <= 100 for v in e.get("xpShare", [])):
            bad("xpShare %s with last level %d" % (e.get("xpShare"), d["lastLevel"]))
        by = e.get("byLevel", [])
        if bool(by) != (d["lastLevel"] < 60) or [lv for lv, _ in by] != sorted({lv for lv, _ in by}) or not all(
                1 <= lv <= 60 + 3 and n > 0 for lv, n in by):
            bad("byLevel %s with last level %d" % (by, d["lastLevel"]))
        for q in d["quests"]:
            if not all(_is_id(i) for i in [q["id"], q["zone"]] + (q["rewards"] or [])):
                bad("quest %s: an ID that isn't one" % q["id"])
            if d["faction"] != "both" and "faction" in q:
                bad("quest %s: a faction in a dungeon of one" % q["id"])
            if q.get("faction") not in (None,) + SIDES:
                bad("quest %s: faction %s" % (q["id"], q["faction"]))
            if q["level"] and not 1 <= q["from"] <= q["level"] <= 60 + 3:
                bad("quest %s: level %s, from %s" % (q["id"], q["level"], q["from"]))
            if "target" in q and not (_is_id(q["target"]["npc"]) and q["target"]["level"] and q["target"]["of"] >= 1):
                bad("quest %s: target %s" % (q["id"], q["target"]))
            same = {k: v for k, v in q.items() if k not in ("filter", "target")}
            if quests.setdefault(q["id"], same) != same:
                bad("quest %s: not the same as in the other dungeon" % q["id"])
    return out


def text_faults(facts=None, texts=None):
    """What is wrong in the bosses' texts, one line each; a boss without a text is none (missing_texts names it)"""
    facts = load()[0] if facts is None else facts
    texts = load_texts() if texts is None else texts
    keys = [text_key(b) for d in facts["dungeons"] for b in d["bosses"]]
    out = ["%s: %s is no boss of %s" % (TEXTS, k, FACTS) for k in texts if k not in keys]
    out += ["%s: boss %s is in two dungeons" % (FACTS, k) for k in sorted(set(texts)) if keys.count(k) > 1]
    for k, t in texts.items():
        def bad(text):
            out.append("%s: %s: %s" % (TEXTS, k, text))
        for f in sorted(set(t) - {"title", "pronoun", "sources"} - set(TEXT_FIELDS)):
            bad("no field " + f)
        if t.get("pronoun") not in PRONOUNS:
            bad("pronoun %s, not one of %s" % (t.get("pronoun"), ", ".join(PRONOUNS)))
        if not t.get("sources") or not all(isinstance(s, str) and s.startswith("https://") for s in t["sources"]):
            bad("sources: at least one address")
        for f in ("title",) + TEXT_FIELDS:
            v = t.get(f, "x.")
            if not isinstance(v, str) or not v or v != " ".join(v.split()) or f != "title" and v[-1] not in ".!?":
                bad(f + " isn't a text of whole sentences")
            elif JARGON.search(v):
                bad("%s: %r isn't in a quest text's words" % (f, JARGON.search(v).group(0)))
    return out


def spell_faults(facts=None, spells=None):
    """What is wrong in the bosses' spells, one line each"""
    facts = load()[0] if facts is None else facts
    spells = load_spells() if spells is None else spells
    used, keys = used_ids(facts)["spell"], {text_key(b) for d in facts["dungeons"] for b in d["bosses"]}
    out = ["%s: no spell %s, but a boss has it" % (SPELLS, i) for i in sorted(used - set(spells["spells"]))]
    out += ["%s: no boss has spell %s" % (SPELLS, i) for i in sorted(set(spells["spells"]) - used)]
    out += ["%s: %s is no boss of %s" % (SPELLS, k, FACTS) for k in spells["named"] if k not in keys]
    for i, s in spells["spells"].items():
        cast, again = s.get("cast", 1), s.get("again", 1)
        wrong = sorted(set(s) - {"does", "text", "cast", "again", "at60"}) + [w for w in s.get("does", []) if w not in DOES]
        if wrong or cast != "channeled" and not (isinstance(cast, (int, float)) and cast > 0) or not again > 0:
            out.append("%s: spell %s: %s" % (SPELLS, i, ", ".join(wrong) or "cast %s, again after %s" % (cast, again)))
    return out


def fight_faults(facts=None, fights=None):
    """What is wrong in the words behind the counted bosses' numbers, one line each"""
    facts = load()[0] if facts is None else facts
    fights = load_fights() if fights is None else fights
    counted = {text_key(b): b["counted"] for d in facts["dungeons"] for b in d["bosses"] if "counted" in b}
    out = ["%s: nothing on %s, but the boss is counted" % (FIGHTS, k) for k in counted if k not in fights]
    out += ["%s: %s is no counted boss of %s" % (FIGHTS, k, FACTS) for k in fights if k not in counted]
    for k, w in fights.items():
        def bad(text):
            out.append("%s: %s: %s" % (FIGHTS, k, text))
        if set(w) - {"kept"} != {"recorded", "hits", "levels", "helpers", "spells"} or not 0 <= w["hits"] <= 100 or w["levels"] != sorted(w["levels"]):
            bad("not its fields, or a number out of place")
            continue
        if k in counted and len(w["helpers"]) != len(counted[k]["helpers"]):
            bad("%d helpers in words, %d in numbers" % (len(w["helpers"]), len(counted[k]["helpers"])))
        if not all(h.get("what") and set(h) <= {"what", "why"} for h in w["helpers"]):
            bad("a helper without a name")
        if not all(h.get("what") and set(h) - {"why"} == {"what", "level", "count", "power"} for h in w.get("kept", [])):
            bad("a helper kept out without a name, level, count or Power")
        for s in w["spells"]:
            if (set(s) - {"name", "again", "timer", "damage", "control", "how", "heals", "harder"} or not s.get("name") or not s["again"] > 0
                    or s["timer"] not in TIMERS or s.get("how", "stun") not in CONTROLS):
                bad("spell %s" % s)
    return out


def missing_texts(facts=None, names=None, texts=None):
    """What the boss texts lack, one line a dungeon: "The Deadmines: Miner Johnson (story)" """
    if facts is None:
        facts, names = load()
    texts = load_texts() if texts is None else texts
    out = []
    for d in facts["dungeons"]:
        lack = []
        for b in d["bosses"]:
            t = texts.get(text_key(b))
            gone = [f for f in TEXT_FIELDS if t and f not in t]
            if not t or gone:
                lack.append(who(names, b) + (" (%s)" % ", ".join(gone) if t else ""))
        if lack:
            out.append("%s: %s" % (names["dungeon"][d["id"]], ", ".join(lack)))
    return out


# ----- For a reader -----

def readable(facts, names):
    """Every fact as "where: value" with names for the IDs: {("The Deadmines", "Edwin VanCleef", "level"): "21"}"""
    def n(kind, i):
        return "%s (%s)" % (names.get(kind, {}).get(str(i), "no name"), i)
    out = {}
    for i in facts["instances"]:
        name = "Quest filter: " + names["instance"].get(i["key"], i["key"])
        out[(name, "", "map")] = str(i.get("map"))
        for q in i.get("otherQuests", []):
            out[(name, "quest %d" % q, "")] = "listed"
    for d in facts["dungeons"]:
        name = names["dungeon"].get(d["id"], d["id"])
        for k in ("faction", "lastLevel", "minutes", "minutesFrom", "new", "runs"):
            out[(name, "", k)] = str(d.get(k, False))
        out[(name, "", "zone")] = n("zone", d["zone"])
        for k, v in d.get("enemies", {}).items():         # not in the file before 23 Dec 2026
            out[(name, "enemies", k)] = str(v)
        out[(name, "hardest pull", "")] = "%s%s" % (who(names, d["pull"]), "".join(", %s %s" % (k, v) for k, v in d["pull"].items() if k != "npc"))
        for b in d["bosses"]:
            boss = " and ".join(n("npc", i) for i in _list(b["npc"]))
            for k in ("level", "adds", "more", "later", "kind", "wowheadLevel") + POWER_FACTS:
                if k in b:
                    out[(name, boss, k)] = str(b[k])
            if "health" in b:
                out[(name, boss, "health")] = "%s (%s)" % (", ".join("%d at level %d" % (h, v) for h, v in b["health"]), b["healthFrom"])
            for i in b.get("spells", []):
                out[(name, boss, "spell " + n("spell", i))] = "known"
            for i, c in b["drops"]:
                out[(name, boss, "drops " + n("item", i))] = "%s%%" % c if c else "chance not known"
        for q in d["quests"]:
            for k, v in q.items():
                if k == "giver":
                    kind, i = next(iter(v.items())) if isinstance(v, dict) else ("npc", v)
                    v = n(kind, i)
                elif k == "zone":
                    v = n("zone", v)
                elif k == "rewards":
                    v = "not known" if v is None else ", ".join(n("item", i) for i in v) or "none"
                elif k == "target":
                    v = "%s, level %s, of %s" % (n("npc", v["npc"]), v["level"], v["of"])
                if k != "id":
                    out[(name, "quest " + n("quest", q["id"]), k)] = str(v)
    return out


def _line(key, text):
    return "%s: %s" % (", ".join(k for k in key if k), text)


def changes(ref):
    """What changed since a git ref, by name; None when the ref has no central file"""
    facts, names = _read(FACTS, ref), _read(NAMES, ref)
    if facts is None or names is None:
        return None
    old, new = readable(facts, names), readable(*load())
    return ([_line(k, "%s → %s" % (old[k], new[k])) for k in new if k in old and old[k] != new[k]]
            + [_line(k, "new, " + new[k]) for k in new if k not in old] + [_line(k, "gone, was " + old[k]) for k in old if k not in new])


def main(args):
    if args == ["check"]:
        wrong = faults() + text_faults() + spell_faults() + fight_faults()
        for path, text in () if wrong else ((LUA, lua()), (TEXTS_LUA, texts_lua())):
            if (open(path, encoding="utf-8").read() if os.path.exists(path) else "") != text:
                wrong.append("%s isn't what docs/dungeons/ gives: run python scripts/dungeons.py" % os.path.basename(path))
        print("\n".join(wrong) or "The dungeons are in order, and DungeonData.lua and BossTexts.lua are what docs/dungeons/ gives")
        return 1 if wrong else 0
    if args == ["sha256"]:
        print(page_sha256())
        return 0
    if args == ["page"]:
        os.makedirs(os.path.dirname(PAGE_OUT), exist_ok=True)
        with open(PAGE_OUT, "w", encoding="utf-8", newline="\n") as f:
            f.write(page_html())
        print("built %s\nsha256 %s" % (os.path.relpath(PAGE_OUT, REPO), page_sha256()))
        return 0
    if args == ["texts"]:
        print("\n".join(missing_texts()) or "Every boss has a story, a fight and a place")
        return 0
    if len(args) == 2 and args[0] == "show":
        facts, names = load()
        found = [_line(k[1:], v) for k, v in readable(facts, names).items() if k[0] == names["dungeon"].get(args[1])]
        print("\n".join(found) or "No dungeon %s. There are: %s" % (args[1], ", ".join(names["dungeon"])))
        return 0 if found else 1
    if args[:1] == ["changes"] and len(args) <= 2:
        ref = args[1] if len(args) == 2 else "origin/main"
        found = changes(ref)
        print("%s has no central dungeon file yet" % ref if found is None else "\n".join(found) or "Nothing changed")
        return 0
    if args:
        print(__doc__)
        return 2
    wrong = faults() + text_faults() + spell_faults() + fight_faults()
    if wrong:
        print("\n".join(wrong))
        return 1
    for path, text in ((LUA, lua()), (TEXTS_LUA, texts_lua())):
        with open(path, "w", encoding="utf-8") as f:
            f.write(text)
        print("wrote " + os.path.relpath(path, REPO).replace(os.sep, "/"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
