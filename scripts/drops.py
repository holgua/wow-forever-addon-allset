"""What the bosses drop, compared with where it comes from (Holger, 23 Dec 2026: every blue or better weapon and armor piece
of every boss).

Asks three public sources and prints every difference to the central dungeon file (docs/dungeons/), by name. It changes
nothing: what is right goes into dungeons.json and names.json by hand, then scripts/dungeons.py writes the add-on's file.

  python scripts/drops.py               asks and compares, about 20 minutes: some 14,000 items, a few at a time
  python scripts/drops.py <folder>      keeps the answers in that folder and asks only for those a day old or missing, to go
                                        on after a break; never a folder inside the repository

The sources: wago.tools (which items can be worn, from the game's own tables), Wowhead's Forever item tooltips (quality, the
boss an item drops from and how often; a tooltip names one boss only) and Questie's WoW Forever data (who else drops it, by
NPC ID, no chances). The network is used here only: the tests give compare() answers they saved.
"""
import concurrent.futures
import csv
import io
import json
import os
import re
import sys
import tempfile
import time
import urllib.error
import urllib.request

import dungeons

WAGO = "https://wago.tools/"
PRODUCT = "wowf"                    # WoW Forever, as Blizzard calls it
WOWHEAD = "https://nether.wowhead.com/forever/tooltip/item/%d"
QUESTIE = "https://raw.githubusercontent.com/Questie/QuestieDB/HEAD/"
QUESTIE_ITEMS = "data/Forever/foreverItemDB.lua"
QUESTIE_FIXES = ("src/corrections/Forever/generated/foreverBaseItem.lua", "src/corrections/Forever/foreverItemFixes.lua")
AT_ONCE, PAUSE = 4, 0.2             # gentle: four at a time, each waits after its answer
GIVE_UP = 20                        # so many failures in a row: the source is down
DAY = 24 * 3600
RARE = 3                            # the game's quality number of a blue item
POINT = 1.0                         # chances move by hundredths every day: only a whole point is a difference
WORLD = 1.0                         # an item that isn't bound and drops more rarely comes from anywhere, not from the boss
# Who else a tooltip names in a boss's fight, and that boss's NPC: himself before he turns, or a partner the central file
# counts among his adds, who has drops of his own
ONE_FIGHT = {"Grand Crusader Dathrohan": 10813, "Shade of Hakkar": 8443, "Sneed": 642, "High Inquisitor Whitemane": 3976,
             "Nekrum Gutchewer": 7275, "Ruuzlu": 7267, "Ogom the Wretched": 5710, "Verek": 9041,
             "Princess Moira Bronzebeard": 9019}
NOT_WORN = ("0", "4", "19")         # the game's equip locations: none, shirt, tabard


# ----- Reading the answers -----

def wearable(items, sparse):
    """The IDs of the weapons and armor in the game's Item table, without those its ItemSparse table says are below blue"""
    quality = {r["ID"]: int(r["OverallQualityID"]) for r in csv.DictReader(io.StringIO(sparse))}
    return [int(r["ID"]) for r in csv.DictReader(io.StringIO(items))
            if r["ClassID"] in ("2", "4") and r["InventoryType"] not in NOT_WORN and quality.get(r["ID"], RARE) >= RARE]


def tooltip(answer):
    """A Wowhead tooltip as { name, quality, bound (binds when picked up), boss, chance }, the last two None when it has
    none; None for no item"""
    if "tooltip" not in answer:
        return None
    boss = re.search(r'whtt-droppedby">[^:<]*: (.*?)</div>', answer["tooltip"])
    chance = re.search(r'whtt-dropchance">[^:<]*: ([\d.]+)%', answer["tooltip"])
    return {"name": answer["name"], "quality": answer.get("quality") or 0,
            "bound": "Binds when picked up" in answer["tooltip"],
            "boss": re.sub(r"<[^>]*>", "", boss[1]).strip() if boss else None,
            "chance": float(chance[1]) if chance and float(chance[1]) > 0 else None}


def _ids(text):
    return {int(i) for i in re.findall(r"\d+", text)}


def questie(items, *fixes):
    """Questie's droppers: { item ID: NPC IDs }, from its item list and the corrections it puts over that, in order"""
    out = {}
    for m in re.finditer(r"^\[(\d+)\] = \{(?:'(?:[^'\\]|\\.)*'|\"(?:[^\"\\]|\\.)*\"),\{([\d,]*)\}", items, re.M):
        out[int(m[1])] = _ids(m[2])
    for text in fixes:
        for m in re.finditer(r"^        \[(\d+)\] = \{(.*?)^        \},", text, re.M | re.S):
            found = {how: _ids(ids) for how, ids in re.findall(r"itemKeys\.npcDrops(\w*)\] = \{([^}]*)\}", m[2])}
            npcs = found.get("", out.get(int(m[1]), set()))
            out[int(m[1])] = (npcs | found.get("_add", set())) - found.get("_remove", set())
    return out


# ----- The lists -----

def bosses(facts):
    """Every boss with its dungeon and its NPC IDs"""
    return [(d, b, set(dungeons._list(b["npc"]))) for d in facts["dungeons"] for b in d["bosses"]]


def found(facts, names, tips, droppers):
    """What the sources say each boss drops, in the central file's order: [{ item ID: chance, None when not known }].
    A tooltip counts for the boss it names, or in whose fight he is (ONE_FIGHT); a name two of the file's NPCs have, for the one Questie lists. Questie counts
    for an item that is bound: the others are world drops, which it lists for whoever had one"""
    by_name = {}
    for _, _, npcs in bosses(facts):
        for npc in npcs:
            by_name.setdefault(names["npc"][str(npc)], set()).add(npc)
    for name, npc in ONE_FIGHT.items():
        by_name.setdefault(name, {npc})
    out = [{} for _ in bosses(facts)]
    for item, tip in sorted(tips.items()):
        if tip["quality"] < RARE:
            continue
        others = droppers.get(item, set())
        named = by_name.get(tip["boss"], set())
        named = named & others if len(named) > 1 else named
        if not tip["bound"] and (tip["chance"] or 0) < WORLD:
            named = set()
        for (_, _, npcs), drops in zip(bosses(facts), out):
            if npcs & named:
                drops[item] = tip["chance"]
            elif tip["bound"] and npcs & others:
                drops[item] = None
    return out


def in_order(drops, tips):
    """A boss's drops as the file lists them: purple before blue, then by chance, not known last"""
    return sorted(drops, key=lambda d: (-tips.get(d[0], {"quality": 0})["quality"], -(d[1] or 0)))


def percent(chance):
    return "chance not known" if chance is None else "%.1f%%" % chance if chance < 1 else "%.0f%%" % chance


def compare(facts, names, tips, droppers):
    """Every difference to the central file, one line each, and the file's drops no source confirms: (lines, lines)"""
    lines, unconfirmed = [], []
    for (d, b, _), now in zip(bosses(facts), found(facts, names, tips, droppers)):
        who = "%s: %s" % (names["dungeon"][d["id"]], dungeons.who(names, b))
        have = dict(map(tuple, b["drops"]))
        for item in sorted(set(have) | set(now)):
            name = tips[item]["name"] if item in tips else names["item"].get(str(item), "no name")
            line = "%s drops %s (%d): " % (who, name, item)
            if item not in have:
                lines.append(line + "new, " + percent(now[item]))
            elif item not in now:
                other = item in tips and tips[item]["boss"]
                unconfirmed.append(line + ("Wowhead names " + other if other else "nobody is named"))
            elif now[item] is not None and (have[item] is None or abs(now[item] - have[item]) >= POINT):
                lines.append(line + "%s \u2192 %s" % (percent(have[item]), percent(now[item])))
            if item in have and name != names["item"][str(item)]:
                lines.append("item %d is called %s, not %s" % (item, name, names["item"][str(item)]))
        if in_order(b["drops"], tips) != b["drops"]:
            lines.append(who + ": the drops aren't in order (purple before blue, then by chance)")
    return list(dict.fromkeys(lines)), unconfirmed


# ----- Asking -----

def fetch(url):
    """An address's text; None when there is nothing (404)"""
    for last in (False, False, True):
        try:
            request = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0 (compatible; drops.py)"})
            with urllib.request.urlopen(request, timeout=60) as answer:
                return answer.read().decode("utf-8")
        except urllib.error.HTTPError as e:
            if e.code == 404:
                return None
            if last:
                raise
        except OSError:
            if last:
                raise
        time.sleep(5)


def ask(items, folder):
    """The tooltips of these items by ID, asked for gently; an answer less than a day old in the folder counts"""
    failed = []

    def one(item):
        path = os.path.join(folder, "%d.json" % item)
        if not os.path.exists(path) or time.time() - os.path.getmtime(path) > DAY:
            if len(failed) >= GIVE_UP:
                return item, None
            try:
                text = fetch(WOWHEAD % item) or "{}"
                json.loads(text)
            except (OSError, ValueError):
                failed.append(item)
                return item, None
            with open(path, "w", encoding="utf-8") as f:
                f.write(text)
            time.sleep(PAUSE)
        with open(path, encoding="utf-8") as f:
            return item, tooltip(json.load(f))
    out = {}
    with concurrent.futures.ThreadPoolExecutor(AT_ONCE) as pool:
        for n, (item, tip) in enumerate(pool.map(one, items), 1):
            if tip:
                out[item] = tip
            if n % 1000 == 0:
                print("%d of %d items asked" % (n, len(items)), file=sys.stderr)
    return out, failed


def main(args):
    if len(args) > 1 or args[:1] in (["-h"], ["--help"]):
        print(__doc__)
        return 2
    folder = os.path.abspath(args[0]) if args else tempfile.mkdtemp(prefix="allset-drops-")
    if os.path.commonpath([folder, dungeons.REPO]) == dungeons.REPO:
        print("The answers never go into the repository: name a folder outside it")
        return 2
    os.makedirs(folder, exist_ok=True)
    facts, names = dungeons.load()
    try:
        build = json.loads(fetch(WAGO + "api/builds/latest"))[PRODUCT]["version"]
        tables = [fetch(WAGO + "db2/%s/csv?build=%s" % (table, build)) for table in ("Item", "ItemSparse")]
        droppers = questie(*(fetch(QUESTIE + path) for path in (QUESTIE_ITEMS,) + QUESTIE_FIXES))
    except (OSError, ValueError, KeyError, TypeError) as e:
        print("wago.tools or Questie's data can't be read: %r" % e)
        return 1
    ours = {item for _, b, _ in bosses(facts) for item, _ in b["drops"]}
    tips, failed = ask(sorted(ours | set(wearable(*tables))), folder)
    if failed:
        print("Wowhead gave no answer for %d items or more: run it again with the folder %s, it asks only for the rest"
              % (len(failed), folder))
        return 1
    lines, unconfirmed = compare(facts, names, tips, droppers)
    print("\n".join(["WoW Forever %s: %d differences to %s" % (build, len(lines), dungeons.FACTS)] + lines))
    print("\n%d drops of the file no source confirms; they stay (a tooltip names one boss only):" % len(unconfirmed))
    print("\n".join(unconfirmed))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
