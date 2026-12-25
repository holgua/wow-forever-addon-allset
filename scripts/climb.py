"""The Dungeon Climb page (https://claude.ai/artifact/MW2pCG9gwPRowtgmJQu5po), written from the central dungeon file and
the add-on's own math (Holger, 23 Dec 2026: "build it").

Every fact on the page comes from docs/dungeons/ (scripts/dungeons.py), every start level and percentage from
DungeonRating.lua, run here as the game runs it. docs/climb/ has what is the page's own: its look and code (page.html), its
sentences by ID (texts.en.json, texts.de.json), the bosses' texts in German (bosses.de.json; the English ones are the
add-on's own, docs/dungeons/bosses.json), the German names, the item tooltips and where each quest was found. The page
itself is never committed: it is built, the same bytes from the same files, so nothing can differ from them.
tests/areas/climb.py builds it and checks the words against the facts; the code janitor compares the public copy every night.

  python scripts/climb.py            builds _climb/index.html
  python scripts/climb.py check      fails when a sentence, a name or a tooltip is missing, unused or doesn't fit
  python scripts/climb.py runs       writes how many runs each dungeon takes into docs/dungeons/dungeons.json, from its levels
  python scripts/climb.py sha256     the checksum of the page these files give, to compare with the published one

Needs lupa (pip install lupa), as the tests do.
"""
import hashlib
import json
import os
import re
import sys

import dungeons
import tome

REPO = dungeons.REPO
DIR = os.path.join(REPO, "docs", "climb")
OUT = os.path.join(REPO, "_climb", "index.html")
LANGS = ("en", "de")
SIDES = dungeons.SIDES
TOP = 60                                        # the highest level: no experience any more
# What each player of a full group gets of the experience an ordinary enemy would give one player alone (25 Dec 2026): an
# elite's is double, five players share it with 1.4 on top (Classic's rules), and WoW Forever gives 60% of Classic's in a
# dungeon (Blizzard, 10 Nov 2026: https://us.forums.blizzard.com/en/wow/t/2406555/254)
SHARE = 2 * 1.4 / 5 * 0.6
# Rested, a kill gives double while the rest lasts: two days off in an inn give 30% of a level (5% every 8 hours), and a
# play day has 4 runs to use it up. An assumption, as nobody knows how a group plays
RESTED, DAY = 0.3, 4
# Classic's experience from each level to the next, 1 to 59
LEVEL_UP = (400, 900, 1400, 2100, 2800, 3600, 4500, 5400, 6500, 7600, 8800, 10100, 11400, 12900, 14400, 16000, 17700,
            19400, 21300, 23200, 25200, 27300, 29400, 31700, 34000, 36400, 38900, 41400, 44300, 47400, 50800, 54500,
            58600, 62800, 67100, 71600, 76100, 80800, 85700, 90700, 95800, 101000, 106300, 111800, 117500, 123200,
            129100, 135100, 141200, 147500, 153900, 160400, 167100, 173900, 180800, 187900, 195000, 202300, 209800)
# From which level the experience for a lower enemy falls to nothing over so many levels
FADE = ((7, 5), (9, 6), (11, 7), (15, 8), (19, 9), (29, 11), (39, 12), (44, 13), (49, 14), (54, 15), (59, 16))
GRAY = tome.numbers()["party"]["gray"]
PARTY = ("TANK", "HEALER", "DAMAGER", "DAMAGER", "DAMAGER")
SPLIT_AT = '"@CLIMB@"'
BOSS_FIELDS = ("title", "pronoun") + dungeons.TEXT_FIELDS       # what the page takes of a boss's texts
WHO = ("ihn", "sie", "es")                      # the German pronouns: "Wo Ihr ihn findet"
ENEMIES = {"split": "hoverEnemiesSplit", "sightings": "hoverEnemiesSightings", "wiki": "hoverEnemiesWiki"}


def load():
    """The page's words: { texts, names (German), bosses (their texts by text_key), tips, sources }"""
    def read(name):
        return json.load(open(os.path.join(DIR, name), encoding="utf-8"))
    return {"texts": {k: read("texts.%s.json" % k) for k in LANGS}, "names": read("names.de.json"),
            "bosses": {"en": dungeons.load_texts(), "de": read("bosses.de.json")},
            "tips": {k: read("tooltips.%s.json" % k) for k in LANGS}, "sources": read("sources.json")}


# ----- The add-on's math -----

def ratings(facts, names):
    """What DungeonRating.lua says, per dungeon id: { start, last, pays (percent of the kills that give five
    players experience at the last level and one above), pull, boss (both fights at the start, percent of what five typical
    players have) }, the order of each faction's dungeons, and the percent up to which a party is ready"""
    from lupa.lua51 import LuaRuntime             # the game's Lua
    lua = LuaRuntime()
    files = [open(os.path.join(REPO, f), encoding="utf-8").read()
             for f in ("ReadinessSpec.lua", "Grades.lua", "Readiness.lua", "DungeonRating.lua")]
    pr = lua.eval("""function(files)
        local ns = { PR = {} }
        for _, text in ipairs(files) do assert(loadstring(text))("AllSet", ns) end
        return ns.PR
    end""")(lua.table(files[0], dungeons.lua(facts, names), *files[1:]))
    ratio = lua.eval("""function(PR, parts, level, roles)
        local party = {}
        for i, role in ipairs(roles) do party[i] = { role = role, level = level } end
        return PR.DungeonRatio(parts, party)
    end""")
    roles, ids = lua.table(*PARTY), {names["dungeon"][d["id"]]: d["id"] for d in facts["dungeons"]}

    def percent(parts, level):
        return int(100 * ratio(pr, parts, level, roles) + 0.5)

    def pays(r, level):
        """The percent of the kills that give experience; one just under the last level's share or under all never reads as it"""
        share = pr.DungeonPays(r, level)
        shown = int(100 * share + 0.5)
        return shown - any(share < edge - 1e-9 and shown >= 100 * edge for edge in (worth, 1))
    worth = pr.DUNGEON_SPEC.experience.worth
    out = {ids[r.name]: {"start": r.start, "last": r.last, "pays": [pays(r, r.last), pays(r, r.last + 1)],
                         "pull": percent(r.pullParts, r.start), "boss": percent(r.bossParts, r.start)}
           for r in pr.DUNGEON_RANGES.values()}
    order = {side: [ids[r.name] for r in pr.DungeonsFor(side).values()] for side in SIDES}
    return out, order, int(100 * pr.DUNGEON_MODEL.REF_RATIO.green + 0.5)


def _gray(level):
    """The highest level that is grey to a player: the gray rule's numbers in the Tome of Formulae"""
    if level <= GRAY["none"]:
        return 0
    step = next(s for s in GRAY["steps"] if level <= s.get("to", level))
    return level - step["below"] - (level // step["per"] if "per" in step else 0)


def _kill(level, enemy):
    """Classic's experience for one ordinary enemy: more for a higher one, less for a lower one, none for a grey one"""
    if enemy <= _gray(level):
        return 0
    full = level * 5 + 45
    if enemy >= level:
        return full * (1 + 0.05 * min(enemy - level, 4))
    return full * (1 - (level - enemy) / next(z for top, z in FADE if level <= top))


def runs(facts, rating):
    """How many runs take a group from each dungeon's start through its last level, [fewest, most] per dungeon id and
    faction: the experience those levels need, shared evenly with every other dungeon that fits them, less what its quests
    give, over the experience of its kills: the fewest with two days off before each play day, the most with no rest at all."""
    out = {d["id"]: {} for d in facts["dungeons"]}
    for side in SIDES:
        here = [d for d in facts["dungeons"] if d["faction"] in ("both", side)]
        levels = {d["id"]: range(rating[d["id"]]["start"], min(rating[d["id"]]["last"], TOP - 1) + 1) for d in here}
        for d in here:
            e = d["enemies"]
            by = e.get("byLevel") or [[lv, 1] for lv in range(e["levels"][0], e["levels"][1] + 1)]
            quests = sum(q["xp"] or 0 for q in dungeons.quests_of(d, side))
            tired = [SHARE * e["kills"] * sum(n * _kill(lv, m) for m, n in by) / sum(n for _, n in by)
                     for lv in levels[d["id"]]]
            rested = [xp + min(xp, RESTED * LEVEL_UP[lv - 1] / DAY) for lv, xp in zip(levels[d["id"]], tired)]
            row = []
            for each in (rested, tired):
                need = sum(LEVEL_UP[lv - 1] / sum(lv in o for o in levels.values()) / xp for lv, xp in zip(levels[d["id"]], each) if xp)
                row.append(max(1, round(need - quests * len(each) / sum(each))))
            out[d["id"]][side] = row
    return out


def write_runs():
    """The runs into the central file, only their own places in it; the names of the dungeons that changed"""
    path = os.path.join(REPO, dungeons.FACTS)
    text, (facts, names), changed = open(path, encoding="utf-8").read(), dungeons.load(), []
    for i, row in runs(facts, ratings(facts, names)[0]).items():
        at = text.index('"runs": ', text.index('"id": "%s"' % i))
        old = text[at:text.index("}", at) + 1]
        new = '"runs": ' + json.dumps(row)
        text = text[:at] + new + text[at + len(old):]
        changed += ["%s: %s, was %s" % (names["dungeon"][i], new[8:], old[8:])] if new != old else []
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    return changed


# ----- The words -----

def number(n, lang):
    return "{:,}".format(n).replace(",", "." if lang == "de" else ",")


def say(texts, key, **values):
    """A sentence of the page with its values; one of a pair (one, many) by n. The page's own say() does the same"""
    text = texts["page"][key]
    if isinstance(text, dict):
        text = text["one" if str(values["n"]) == "1" else "many"]
    return re.sub(r"\{(\w+)\}", lambda m: str(values[m[1]]), text)


def names_in(names, own, lang):
    """The names of every ID in a language, by kind; English where German has none"""
    if lang == "en":
        return names
    return {kind: dict(ids, **own["names"].get(kind, {})) for kind, ids in names.items()}


def fighter(names, texts, dungeon, entry):
    """A pull's or a boss's name in a sentence"""
    if "count" in entry and "pull" in texts["dungeon"].get(dungeon["id"], {}):
        return texts["dungeon"][dungeon["id"]]["pull"]
    if "group" in entry or "count" in entry:
        return dungeons.who(names, entry)
    who = [names["npc"][str(i)] for i in dungeons._list(entry["npc"])]
    return who[0] if len(who) == 1 else say(texts, "pair", a=who[0], b=who[1])


def hover(facts, names, own, rating, limit, dungeon, side, lang):
    """The sentences behind a dungeon's level range: its fights, its last level, its runs, its enemies"""
    texts, names, r = own["texts"][lang], names_in(names, own, lang), rating[dungeon["id"]]
    boss, pull, enemies = dungeons.highest_boss(dungeon), dungeon["pull"], dungeon["enemies"]
    own_levels = len({level for level, _ in dungeons.pull_fight(dungeon)}) > 1
    out = [say(texts, "hoverFightsAdds" if own_levels else "hoverFights", start=r["start"], limit=limit,
               pull=fighter(names, texts, dungeon, pull), pullShare=r["pull"],
               boss=fighter(names, texts, dungeon, boss), bossLevel=dungeons._top(boss["level"]), bossShare=r["boss"])]

    out.append(say(texts, "hoverEndTop" if r["last"] == TOP else "hoverEnd", end=r["last"], next=r["last"] + 1,
                   share=r["pays"][0], shareNext=r["pays"][1]))

    # The levels that count, and how many of them another dungeon of this faction covers too
    others = [rating[d["id"]] for d in facts["dungeons"] if d["faction"] in ("both", side) and d is not dungeon]
    levels = range(r["start"], min(r["last"], TOP - 1) + 1)
    shared = sum(any(o["start"] <= level <= o["last"] for o in others) for level in levels)
    out.append(say(texts, "hoverRuns", n="–".join(str(n) for n in dict.fromkeys(dungeon["runs"][side])))
               + say(texts, "hoverRunsWhy", n=len(levels), shared=shared)
               + say(texts, "hoverRunsHow", xp=number(sum(q["xp"] or 0 for q in dungeons.quests_of(dungeon, side)), lang))
               + (say(texts, "hoverRunsKills", kills=enemies["kills"], n=enemies["killsRuns"]) if "killsRuns" in enemies
                  else say(texts, "hoverRunsKillsGuess", kills=enemies["kills"])))

    source = next((ENEMIES[k] for k, ids in own["sources"]["enemies"].items() if dungeon["id"] in ids), "hoverEnemies")
    out.append(say(texts, source) + say(texts, "hoverEnemiesLevels", kinds=enemies["kinds"], lowest=enemies["levels"][0],
                                        highest=enemies["levels"][1]))
    return out


# ----- The page -----

def data(facts=None, names=None, own=None):
    """Everything page.html draws: IDs and numbers, the names and the sentences they need"""
    if facts is None:
        facts, names = dungeons.load()
    own = own or load()
    rating, order, limit = ratings(facts, names)
    by_id = {d["id"]: d for d in facts["dungeons"]}
    ladders = {side: [{"id": i, "start": rating[i]["start"], "last": rating[i]["last"],
                       "hover": {k: hover(facts, names, own, rating, limit, by_id[i], side, k) for k in LANGS}}
                      for i in order[side]] for side in SIDES}
    kinds = ("dungeon", "zone", "npc", "group", "object", "quest")
    noted = {i for q in own["texts"]["en"]["quest"].values() for i in q.get("rewardNotes", {})}
    english = dict({k: names[k] for k in kinds}, item={i: n for i, n in names["item"].items()      # the others: a tooltip
                                                       if i in noted or i not in own["tips"]["en"]})
    keep = ("faction", "zone", "new", "runs", "bosses", "quests")
    return {"ladders": ladders,
            "dungeons": {d["id"]: dict({k: d[k] for k in keep if k in d}, bosses=[
                {k: v for k, v in b.items() if k not in dungeons.FIGHT_FACTS + dungeons.POWER_FACTS} for b in d["bosses"]]) for d in facts["dungeons"]},
            "sources": {str(q): k for k, ids in own["sources"]["quests"].items() for q in ids},
            "names": {"en": english, "de": {k: own["names"].get(k, {}) for k in english}},
            "texts": {k: dict(own["texts"][k], page={n: t for n, t in own["texts"][k]["page"].items()
                                                     if not n.startswith("hover")}) for k in LANGS},
            "bosses": {k: {i: {f: t[f] for f in BOSS_FIELDS if f in t} for i, t in own["bosses"][k].items()} for k in LANGS},
            "tips": own["tips"]}


def html(*args):
    """The page"""
    text = json.dumps(data(*args), ensure_ascii=False, separators=(",", ":"))
    text = text.replace("</", "<\\/").replace("\u2028", "\\u2028").replace("\u2029", "\\u2029")
    before, after = open(os.path.join(DIR, "page.html"), encoding="utf-8").read().split(SPLIT_AT)
    return before + text + after


def sha256():
    return hashlib.sha256(html().encode("utf-8")).hexdigest()


# ----- What must hold -----

def _holes(text):
    """The values a text takes: {start}, {n} ... of a sentence, a pair or a list"""
    return sorted(set(re.findall(r"\{(\w+)\}", json.dumps(text))))


def faults(facts=None, names=None, own=None):
    """What is wrong between the facts and the page's words, one line each"""
    if facts is None:
        facts, names = dungeons.load()
    own = own or load()
    out, texts, tips = [], own["texts"], own["tips"]
    wanted = {"dungeon": {d["id"] for d in facts["dungeons"]}, "boss": set(), "quest": set()}
    drops, rewards, tasks = {}, set(), {}
    for d in facts["dungeons"]:
        for b in d["bosses"]:
            wanted["boss"].add(str(b.get("group") or dungeons._list(b["npc"])[0]))
            for i, c in b["drops"]:
                drops.setdefault(str(i), set()).add(c is None)
        for q in d["quests"]:
            wanted["quest"].update([str(q["id"]), "%d@%s" % (q["id"], d["id"])])
            tasks[(d["id"], q["id"])] = q
            rewards.update(str(i) for i in q["rewards"] or [])

    # The sentences: the same in both languages, each with its values, for IDs the facts have
    a, b = (texts[k] for k in LANGS)
    for part in ("page", "dungeon", "boss", "quest"):
        for i in sorted(set(a[part]) ^ set(b[part])):
            out.append("texts: %s %s is in one language only" % (part, i))
        for i in sorted(set(a[part]) & set(b[part])):
            if _holes(a[part][i]) != _holes(b[part][i]) and not (part == "quest" and "giver" in a[part][i]):
                out.append("texts: %s %s takes other values in German than in English" % (part, i))
            if isinstance(a[part][i], dict) and set(a[part][i]) != set(b[part][i]):
                out.append("texts: %s %s has other parts in German than in English" % (part, i))
            if part != "page" and i not in wanted[part]:
                out.append("texts: %s %s isn't in the central file any more" % (part, i))
    for lang in LANGS:
        for (where, i), q in tasks.items():
            text = texts[lang]["quest"].get("%d@%s" % (i, where)) or texts[lang]["quest"].get(str(i)) or {}
            name = "texts.%s: quest %d (%s)" % (lang, i, names["quest"].get(str(i)))
            if not text.get("task"):
                out.append(name + " has no sentence: what to do")
            if "{at}" in text.get("place", "{at}") and "at" not in q:
                out.append(name + " has no coordinates: it needs a sentence for its place")
            if not text.get("place", "{zone}").startswith("{zone}"):
                out.append(name + ": its place doesn't start with {zone}")
            notes = set(text.get("rewardNotes", {})) - {str(r) for r in q["rewards"] or []}
            if notes:
                out.append(name + ": a note for %s, which it doesn't give" % ", ".join(sorted(notes)))

    # The bosses' texts: each English one (scripts/dungeons.py checks those) has its German one, and nothing is left over
    english, german = (own["bosses"][k] for k in LANGS)
    for i in sorted(set(english) | set(german)):
        en, de = set(english.get(i, {})) - {"sources"}, german.get(i, {})
        name = "bosses.de: boss %s (%s)" % (i, names["group"].get(i) or names["npc"].get(i))
        out += ["%s has no German %s" % (name, f) for f in sorted(en - set(de))]
        out += ["%s: its %s has no English one" % (name, f) for f in sorted(set(de) - en)]
        if "pronoun" in de and de["pronoun"] not in WHO:
            out.append("%s: pronoun %s, not one of %s" % (name, de["pronoun"], ", ".join(WHO)))
        for f in dungeons.TEXT_FIELDS:
            if f in de and (de[f] != " ".join(de[f].split()) or de[f][-1:] not in (".", "!", "?")):
                out.append("%s: its %s isn't a text of whole sentences" % (name, f))

    # The names and the tooltips: only for IDs the facts have
    for kind, ids in own["names"].items():
        out += ["names.de: %s %s isn't in names.json" % (kind, i) for i in sorted(set(ids) - set(names.get(kind, {})))]
    for lang in LANGS:
        out += ["tooltips.%s: item %s isn't a drop or a reward any more" % (lang, i)
                for i in sorted(set(tips[lang]) - set(drops) - rewards)]
        out += ["tooltips.%s: item %s (%s), a drop, has none" % (lang, i, names["item"].get(i))
                for i in sorted(set(drops) - set(tips[lang]))]
        for i, text in tips[lang].items():
            if ("{chance}" in text) != (False in drops.get(i, set())):      # known for one boss at least
                out.append("tooltips.%s: item %s (%s): its line for the drop chance doesn't fit the central file"
                           % (lang, i, names["item"].get(i)))
            if re.search(r"(Drop Chance|Dropchance): \d", text):
                out.append("tooltips.%s: item %s has its drop chance typed" % (lang, i))

    # The runs follow from the levels: a start or a last level that moves takes them along
    followed = runs(facts, ratings(facts, names)[0])
    out += ["%s: %s: runs %s, but its levels give %s (python scripts/climb.py runs)" % (dungeons.FACTS, d["id"], d["runs"], row)
            for d, row in ((d, followed[d["id"]]) for d in facts["dungeons"]) if d["runs"] != row]

    # Where a quest or the enemies were found
    listed = [i for ids in own["sources"]["quests"].values() for i in ids]
    out += ["sources: quest %d isn't in the central file once" % i
            for i in sorted(set(listed)) if listed.count(i) > 1 or str(i) not in wanted["quest"]]
    out += ["sources: no way of counting enemies: %s" % k for k in own["sources"]["enemies"] if k not in ENEMIES]
    out += ["sources: no dungeon %s" % i for ids in own["sources"]["enemies"].values() for i in ids
            if i not in wanted["dungeon"]]
    return out


def main(args):
    if args not in ([], ["check"], ["sha256"], ["runs"]):
        print(__doc__)
        return 2
    if args == ["runs"]:
        print("\n".join(write_runs() or ["No dungeon's runs changed"]))
        return 0
    wrong = faults()
    if wrong:
        print("\n".join(wrong))
        return 1
    if args == ["check"]:
        print("The Dungeon Climb page has every sentence, name and tooltip its facts need")
    elif args == ["sha256"]:
        print(sha256())
    else:
        os.makedirs(os.path.dirname(OUT), exist_ok=True)
        with open(OUT, "w", encoding="utf-8", newline="\n") as f:
            f.write(html())
        print("built %s\nsha256 %s" % (os.path.relpath(OUT, REPO), sha256()))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
