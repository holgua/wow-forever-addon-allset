"""The Dungeon Climb page (Holger, 23 Dec 2026: written from the central dungeon file, so page and add-on never differ):
scripts/climb.py builds it from docs/dungeons/, the add-on's own rating and docs/climb/. Every sentence, name and tooltip
its facts need is there in both languages, each mistake planted in a copy is found, the levels and percentages are the
add-on's as the game works them out, a fact changed once changes on the page, and the built page, run in node on a small
stand-in for a browser, shows every dungeon, boss and quest of both factions in both languages with no gap and no ID.

Run alone: python tests/run_tests.py climb   (the harness: tests/harness.py; needs node)
"""
import copy
import html as html_lib
import io
import json
import re
import subprocess
import tempfile
from contextlib import redirect_stdout

from harness import *  # noqa: F401,F403

sys.path.insert(0, os.path.join(REPO, "scripts"))
import climb  # noqa: E402
import dungeons  # noqa: E402

FACTS, NAMES = dungeons.load()
OWN = climb.load()


def dungeon(facts, key):
    return next(d for d in facts["dungeons"] if d["id"] == key)


# ---------------------------------------------------------------------------------------------------------------------
# 1. The files as they are, and every kind of mistake in them
out = io.StringIO()
with redirect_stdout(out):
    code = climb.main(["check"])
check(code == 0, "climb: every sentence, name and tooltip the facts need (python scripts/climb.py check)", out.getvalue())


def boss_of(facts, npc=639):
    return next(b for b in dungeon(facts, "deadmines")["bosses"] if b["npc"] == npc)


def quest_of(facts, i=214):
    return next(q for q in dungeon(facts, "deadmines")["quests"] if q["id"] == i)


def new_quest(facts, names, own):
    dungeon(facts, "deadmines")["quests"].append(dict(quest_of(facts), id=999999))
    names["quest"]["999999"] = "A New Quest"


def new_drop(facts, names, own):
    boss_of(facts)["drops"].append([999999, 12.5])
    names["item"]["999999"] = "A New Sword"


MISTAKES = [
    ("a new quest without a sentence", new_quest, "quest 999999 (A New Quest) has no sentence"),
    ("a new drop without a tooltip", new_drop, "item 999999 (A New Sword), a drop, has none"),
    ("a quest that went, its sentence left", lambda f, n, o: dungeon(f, "deadmines")["quests"].remove(quest_of(f)),
     "quest 214 isn't in the central file any more"),
    ("a boss that went, his adds left", lambda f, n, o: dungeon(f, "deadmines")["bosses"].remove(boss_of(f)),
     "boss 639 isn't in the central file any more"),
    ("a drop that went, its tooltip left", lambda f, n, o: boss_of(f)["drops"].pop(0), "item 5191 isn't a drop"),
    ("a sentence in one language only", lambda f, n, o: o["texts"]["de"]["quest"].pop("214"), "quest 214 is in one language"),
    ("a value the German sentence leaves out", lambda f, n, o: o["texts"]["de"]["page"].update(xp="Erfahrung"),
     "page xp takes other values"),
    ("a quest without coordinates or a place", lambda f, n, o: quest_of(f).pop("at"), "quest 214 (Red Silk Bandanas) has no coord"),
    ("a zone typed into a place", lambda f, n, o: o["texts"]["en"]["quest"]["214"].update(place="Westfall, {at}"),
     "its place doesn't start with {zone}"),
    ("a note on an item the quest doesn't give", lambda f, n, o: o["texts"]["en"]["quest"]["214"].update(rewardNotes={"5191": "x"}),
     "a note for 5191"),
    ("a German name nothing uses", lambda f, n, o: o["names"]["npc"].update({"999999": "Niemand"}), "npc 999999 isn't in names.json"),
    ("a drop chance typed into a tooltip", lambda f, n, o: o["tips"]["en"].update(
        {"5191": o["tips"]["en"]["5191"].replace("{chance}", "20.70")}), "item 5191 has its drop chance typed"),
    ("a chance no longer known, its line left", lambda f, n, o: boss_of(f)["drops"][0].__setitem__(1, None),
     "its line for the drop chance doesn't fit"),
    ("a boss's new text without its German one", lambda f, n, o: o["bosses"]["de"].pop("639"), "boss 639 (Edwin VanCleef) has no German fight"),
    ("a title the German text leaves out", lambda f, n, o: o["bosses"]["de"]["639"].pop("title"), "(Edwin VanCleef) has no German title"),
    ("a boss's text that went, its German one left", lambda f, n, o: o["bosses"]["en"].pop("639"), "its story has no English one"),
    ("a German text that isn't whole", lambda f, n, o: o["bosses"]["de"]["639"].update(place="Er wartet"), "its place isn't a text of whole"),
    ("an English pronoun in the German texts", lambda f, n, o: o["bosses"]["de"]["639"].update(pronoun="him"), "pronoun him, not one of"),
    ("a quest found in two places", lambda f, n, o: o["sources"]["quests"]["wt"].append(214), "quest 214 isn't in the central file once"),
    ("a start that moved, its neighbours' runs left", lambda f, n, o: boss_of(f).update(level=24), "lordaeron: runs"),
    ("a last level that moved, its runs left", lambda f, n, o: dungeon(f, "deadmines")["enemies"].update(byLevel=[[25, 188]]), "deadmines: runs"),
    ("a neighbour's last level that moved, its own runs left", lambda f, n, o: dungeon(f, "deadmines")["enemies"].update(byLevel=[[25, 188]]),
     "stockade: runs"),
    ("a dungeon nobody knows", lambda f, n, o: o["sources"]["enemies"]["wiki"].append("mines"), "no dungeon mines"),
]
check_eq(climb.faults(FACTS, NAMES, OWN), [], "climb: no fault as it is")
check(boss_of(FACTS)["drops"][0][0] == 5191, "climb: Cruel Barb is VanCleef's first drop (the mistakes below use it)")
for what, change, want in MISTAKES:
    files = copy.deepcopy((FACTS, NAMES, OWN))
    change(*files)
    found = climb.faults(*files)
    check(any(want in f for f in found), "climb: %s is found" % what, found)

# ---------------------------------------------------------------------------------------------------------------------
# 2. The add-on's numbers: the same dungeons, order, levels and percentages as in the game, by the whole add-on
DATA = climb.data(FACTS, NAMES, OWN)
w = World(party())
PR = w.g(LEAD).PR
ID = {n: i for i, n in NAMES["dungeon"].items()}
for side in climb.SIDES:
    mine = [(r["id"], r["start"], r["last"]) for r in DATA["ladders"][side]]
    check_eq(mine, [(ID[d.name], d.start, d.last) for d in PR.DungeonsFor(side).values()],
             "climb: %s has the dungeon panel's dungeons, in its order, with its levels" % side)
rating, _, limit = climb.ratings(FACTS, NAMES)
green = PR.READINESS_GRADES[1].min
check_eq(PR.DungeonPullScore(limit / 100), green, "climb: up to %d%% a party is ready, where the add-on's score turns green" % limit)
wrong = []
chart_of = w.clients[LEAD].eval("""function(d, level, ...)
    local party = {}
    for i = 1, select("#", ...) do party[i] = { level = level, role = (select(i, ...)) } end
    return PR.DungeonChart(d, {}, party)
end""")
for d in PR.DUNGEON_RANGES.values():
    r = rating[ID[d.name]]
    chart = chart_of(d, d.start, *climb.PARTY)
    # The add-on's own chart: a standard party of the start level reaches both fights' green levels, one level lower not
    if not (chart.pull.green <= d.start + 0.02 and chart.boss.green <= d.start + 0.02 and max(r["pull"], r["boss"]) <= limit):
        wrong.append((d.name, "not ready at its start", d.start, chart.pull.green, chart.boss.green, r))
    if max(chart.pull.green, chart.boss.green) <= d.start - 1:
        wrong.append((d.name, "ready a level lower", d.start, chart.pull.green, chart.boss.green))
check_eq(wrong, [], "climb: the party behind the percentages is the add-on's standard party: ready at each start, not a level lower")

# One fact changed once moves everything that follows from it
facts = copy.deepcopy(FACTS)
boss_of(facts).update(level=24)
then = next(r for r in climb.data(facts, NAMES, OWN)["ladders"]["Alliance"] if r["id"] == "deadmines")
now = next(r for r in DATA["ladders"]["Alliance"] if r["id"] == "deadmines")
check((now["start"], then["start"]) == (20, 21) and "Edwin VanCleef (24), is at" in then["hover"]["en"][0]
      and "Edwin van Cleef (24), liegt bei" in then["hover"]["de"][0],
      "climb: VanCleef three levels higher moves the start level and both languages' sentences", (now, then))


def hovers(key, lang="en", side="Alliance"):
    return next(r for r in DATA["ladders"][side] if r["id"] == key)["hover"][lang]


check_eq([hovers("deadmines")[1], hovers("shadowfang-back")[1], hovers("scholomance")[1]],
         ["Up to 23: until then at least 90% of the kills give experience (99% at 23, 84% at 24).",
          "Up to 26: until then at least 90% of the kills give experience (100% at 26, 79% at 27).",
          "Up to 60: kills give experience until then; at 60, the highest level, experience no longer counts."],
         "climb: until which level the kills count: with the shares there and one level above, up to the highest level")
check_eq([hovers("deadmines")[-1], hovers("thanes")[-1], hovers("thanes", "de")[-1]],
         ["Enemy levels from Questie's WoW Forever data (%d kinds of enemies, levels %d–%d). " % tuple(
             [dungeon(FACTS, "deadmines")["enemies"]["kinds"]] + dungeon(FACTS, "deadmines")["enemies"]["levels"])
          + "A kill gives no experience once the enemy is grey, the same rule as for quests.",
          "Enemy levels from the Forever wiki (12 kinds of enemies, levels 13–16). "
          "A kill gives no experience once the enemy is grey, the same rule as for quests.",
          "Gegnerstufen aus dem Forever-Wiki (12 Gegnerarten, Stufen 13–16). "
          "Ein Kill gibt keine Erfahrung mehr, sobald der Gegner grau ist, dieselbe Regel wie bei Quests."],
         "climb: where the enemies' levels come from, not how they were counted (Holger, 25 Dec 2026)")
check("a pack of four Ghouls" in hovers("lordaeron")[0] and "ein Rudel aus vier Ghulen" in hovers("lordaeron", "de")[0]
      and "Weaver and Dreamscythe" not in hovers("lordaeron")[0], "climb: a pack by name in both languages")
check("Its adds count at their own level" in hovers("thanes")[0] and "Its adds count" in hovers("ragefire", side="Horde")[0]
      and "Its adds count" not in hovers("deadmines")[0], "climb: adds at their own level are said only where there are any")
check("13,300 experience" in hovers("thanes")[2] and "13.300 Erfahrung" in hovers("thanes", "de")[2],
      "climb: the quests' experience adds up, each language with its own thousands")
check("from 5 recorded runs." in hovers("thanes")[2] and "aus 5 aufgezeichneten Runs." in hovers("thanes", "de")[2]
      and "from 1 recorded run." in hovers("sunken")[2] and "a guess from its kinds of enemies" in hovers("scholomance")[2]
      and "geschätzt aus seinen Gegnerarten" in hovers("scholomance", "de")[2],
      "climb: the hover says how many recorded runs its kills come from, or that they are a guess")

# The runs (25 Dec 2026), by hand: Classic's experience for a kill, and a dungeon alone at one level
check_eq([climb._kill(20, 20), climb._kill(20, 22), climb._kill(20, 30), climb._kill(20, 9 + 5), climb._kill(20, 13)],
         [145, 145 * 1.1, 145 * 1.2, 145 * (1 - 6 / 11), 0], "climb: a kill gives more above your level, less below, none when grey")
alone = {"dungeons": [{"id": "a", "faction": "Alliance", "quests": [{"id": 1, "xp": 14500}],
                       "enemies": {"kills": 100, "levels": [20, 20], "kinds": 1, "byLevel": [[20, 3]]}}]}
# level 20 takes 23,200; 100 kills of 145, 0.336 of each for a player of five, give 4,872 a run, or 6,612 with rest: a quarter
# of 30% of the level (1,740) on top; the quest 14,500
check_eq(climb.runs(alone, {"a": {"start": 20, "last": 20}}), {"a": {"Alliance": [1, 2]}}, "climb: a dungeon's runs, less what its quests give")
alone["dungeons"][0].update(quests=[])
check_eq(climb.runs(alone, {"a": {"start": 20, "last": 20}}), {"a": {"Alliance": [4, 5]}}, "climb: a dungeon's runs without a quest")
few = copy.deepcopy(alone)
few["dungeons"][0]["enemies"].update(kills=10)
check_eq(climb.runs(few, {"a": {"start": 20, "last": 20}}), {"a": {"Alliance": [24, 48]}},
         "climb: rest doubles a kill's experience at most, however few kills there are")
twice = {"dungeons": alone["dungeons"] + [dict(alone["dungeons"][0], id="b")]}
check_eq(climb.runs(twice, {"a": {"start": 20, "last": 20}, "b": {"start": 20, "last": 20}})["a"], {"Alliance": [2, 2]},
         "climb: two dungeons of one level share its experience")

# ---------------------------------------------------------------------------------------------------------------------
# 3. The page itself
PAGE = climb.html(FACTS, NAMES, OWN)
check(PAGE == climb.html(), "climb: the same files give the same bytes, so its checksum tells whether the public copy is this one")
check(climb.SPLIT_AT not in PAGE and PAGE.count("</script>") == 1, "climb: nothing in the data ends the page's script")

# A stand-in for a browser: the elements the page asks for, and a click with the data a button carries
BROWSER = r"""
const el = () => ({ innerHTML: "", textContent: "", dataset: {}, classList: { toggle() {} }, setAttribute() {}, appendChild() {},
  addEventListener() {}, showModal() {}, close() {}, querySelector: () => el() });
const byId = { ladder: el(), intro: el(), foot: el() }, title = el(), dialog = el();
let click;
globalThis.document = { documentElement: {}, body: el(), createElement: () => dialog, getElementById: i => byId[i],
  querySelector: s => s === "header h1" ? title : el(), querySelectorAll: () => [], addEventListener: (_, f) => click = f };
globalThis.location = { search: "" };
globalThis.localStorage = { getItem: () => null, setItem() {} };
const press = (kind, dataset) => click({ target: { closest: s => s.startsWith(kind) ? { dataset } : null } });
require(process.argv[2]);
const plain = h => h.replace(/<[^>]*>/g, " ").replace(/\s+/g, " ").trim(), out = {};
for (const f of ["alliance", "horde"]) for (const l of ["en", "de"]) {
  press(".fac", { f }); press(".lang", { l });
  const page = byId.ladder.innerHTML, dialogs = {};
  for (const [, d, k, i] of page.matchAll(/data-d="([^"]*)" data-([bq])="(\d+)"/g)) {
    press(".qb", { d, [k]: i });
    dialogs[d + " " + k + i] = dialog.innerHTML;
  }
  out[f + " " + l] = { head: [title.textContent, byId.intro.textContent, byId.foot.innerHTML], page, plain: plain(page), dialogs };
}
console.log(JSON.stringify(out));
"""


def browse(page):
    with tempfile.TemporaryDirectory() as tmp:
        script, runner = os.path.join(tmp, "page.js"), os.path.join(tmp, "browser.js")
        open(script, "w", encoding="utf-8").write(page.split("<script>\n")[1].split("</script>")[0])
        open(runner, "w", encoding="utf-8").write(BROWSER)
        return subprocess.run(["node", runner, script], capture_output=True, text=True, encoding="utf-8")


run = browse(PAGE)
check(run.returncode == 0, "climb: the page's script runs without an error in every view", run.stderr[-800:])
SHOWN = json.loads(run.stdout) if run.returncode == 0 else {}
check_eq(sorted(SHOWN), ["alliance de", "alliance en", "horde de", "horde en"], "climb: both factions in both languages")

for view, shown in SHOWN.items():
    side = view.split()[0].capitalize()
    here = [d for d in FACTS["dungeons"] if d["faction"] in ("both", side)]
    boss_count = sum(len(d["bosses"]) for d in here)
    quest_count = sum(len(dungeons.quests_of(d, side)) for d in here)
    check_eq([len(re.findall(p, shown["page"])) for p in ('class="rung"', "data-b=", "data-q=")] + [len(shown["dialogs"])],
             [len(here), boss_count, quest_count, boss_count + quest_count],
             "climb, %s: every dungeon, boss and quest is on the page, each with its window" % view)
    lowest = min(r["start"] for r in DATA["ladders"][side])
    check(re.search(r"\b%d\u2013%d\b" % (lowest, climb.TOP), shown["head"][0]) is not None,
          "climb, %s: the title names this faction's lowest start level (%d), not the other's" % (view, lowest), shown["head"][0])
    texts = dict(shown["dialogs"], page=shown["page"], head=" ".join(shown["head"]))
    gaps = {k: re.findall(r".{0,40}(?:undefined|null|NaN|\{\w+\}).{0,20}", t)[:2] for k, t in texts.items()}
    check_eq({k: g for k, g in gaps.items() if g}, {}, "climb, %s: no value is missing anywhere" % view)
    # An ID is five digits or more, or a quest's or an NPC's number; the page's own large numbers have separators
    check_eq(re.findall(r"(?<![\d.,])\d{5,}", shown["plain"]), [], "climb, %s: no ID in what a visitor reads" % view)

if SHOWN:
    def window(view, key, kind, i):
        """The window of a boss (its place in the file) or a quest (its ID), as text"""
        d, side = dungeon(FACTS, key), view.split()[0].capitalize()
        if kind == "q":
            order = sorted(dungeons.quests_of(d, side), key=lambda q: q["level"] or 0)
            i = [q["id"] for q in order].index(i)
        return re.sub(r"\s+", " ", re.sub(r"<[^>]*>", " ", SHOWN[view]["dialogs"]["%s %s%d" % (key, kind, i)]))

    vc = [b["npc"] for b in dungeon(FACTS, "deadmines")["bosses"]].index(639)
    en, de = window("alliance en", "deadmines", "b", vc), window("alliance de", "deadmines", "b", vc)
    check(all(t in en for t in ("Edwin VanCleef", "Defias Kingpin · Level 21 boss · The Deadmines", "Drop Chance: 20.70%"))
          and all(t in de for t in ("Edwin van Cleef", "Herrscher der Defias · Boss der Stufe 21 · Die Todesminen", "Dropchance: 20.70%")),
          "climb: a boss's window has his title, his level and each drop's chance from the central file", (en[:300], de[:300]))
    # A boss's texts, the add-on's own, only in the window a click on him opens (Holger, 23 Dec 2026), never in the ladder
    plain = re.compile(r"<[^>]*>")
    for view, heads in (("alliance en", ("Story", "The fight", "Where to find %s")),
                        ("horde de", ("Geschichte", "Der Kampf", "Wo Ihr %s findet"))):
        lang, side, wrong, ladder = view[-2:], view.split()[0].capitalize(), [], html_lib.unescape(plain.sub("", SHOWN[view]["page"]))
        for d in FACTS["dungeons"]:
            for i, b in enumerate(d["bosses"] if d["faction"] in ("both", side) else []):
                t, shown = OWN["bosses"][lang].get(dungeons.text_key(b), {}), SHOWN[view]["dialogs"]["%s b%d" % (d["id"], i)]
                shown = html_lib.unescape(plain.sub("|", shown))
                want = ["|%s|%s|" % (head.replace("%s", t["pronoun"]), t[f])
                        for head, f in zip(heads, dungeons.TEXT_FIELDS) if f in t]
                at = [shown.find(x) for x in want]
                if -1 in at or at != sorted(at) or "title" in t and "|%s · " % t["title"] not in shown \
                        or ("fight" in t) == ("|%s|" % OWN["texts"][lang]["page"]["fightsWith"] in shown):
                    wrong.append((d["id"], dungeons.text_key(b), at))
                wrong += [(d["id"], f, "in the ladder") for f in dungeons.TEXT_FIELDS if f in t and t[f] in ladder]
        check_eq(wrong, [], "climb, %s: a boss's window has his title, story, fight and place in this order, the ladder none" % view)
    own = copy.deepcopy(OWN)
    for k in climb.LANGS:
        own["bosses"][k].pop("639")
    bare = re.sub(r"\s+", " ", plain.sub(" ", json.loads(browse(climb.html(FACTS, NAMES, own)).stdout)["alliance en"]["dialogs"]["deadmines b%d" % vc]))
    check("Fights with 2 adds two Defias Blackguards, two more join" in bare and "Story" not in bare and "undefined" not in bare,
          "climb: a boss without texts keeps the count of his adds and the sentence about them", bare[:300])
    # Every drop, not the best three (Holger, 23 Dec 2026); a boss whose chance isn't known has no line for it
    place = [(d["id"], i, len(b["drops"])) for d in FACTS["dungeons"] for i, b in enumerate(d["bosses"])]
    longest = max((p for p in place if dungeon(FACTS, p[0])["faction"] != "Horde"), key=lambda p: p[2])
    raw = SHOWN["alliance en"]["dialogs"]["%s b%d" % longest[:2]]
    check(longest[2] >= 20 and raw.count('<div class="tt">') == longest[2] and "%d drops" % longest[2] in raw,
          "climb: the longest list of drops is there whole, with its number", (longest, raw.count('<div class="tt">')))
    boss_at = {n: (d["id"], i) for d in FACTS["dungeons"] for i, b in enumerate(d["bosses"]) for n in dungeons._list(b["npc"])}
    herod, mograine = (re.split(r'<div class="tt">', SHOWN["alliance en"]["dialogs"]["%s b%d" % boss_at[n]]) for n in (3975, 3976))
    lines = [["Drop Chance" in x or "Dropped by" in x for x in b if "Scarlet Leggings" in x] for b in (herod, mograine)]
    check_eq(lines, [[False], [True]], "climb: an item two bosses share names the boss it is known for, with its chance, only in his window")
    empty = [k for v in SHOWN.values() for k, t in v["dialogs"].items() if re.search(r"(?:Drop Chance|Dropchance): %", t)]
    check_eq(empty, [], "climb: no drop chance without its number, a quest's reward has none")
    q = window("alliance en", "deadmines", "q", 214)
    check(all(t in q for t in ("Red Silk Bandanas", "Level 17 quest, from level 14 · Alliance", "Scout Riell",
                               "Westfall, Sentinel Hill tower, 56.6 47.4", "Defias Blackguard, level 20 (the highest of 10)",
                               "1,250 experience", "Solid Shortblade")),
          "climb: a quest's window has its giver, place, target, experience and rewards", q[:600])
    q = window("horde en", "diremaul-east", "q", 7489)
    check("Talo Thornhoof" in q and "Camp Mojache" in q and "Latronicus" not in "".join(SHOWN["horde en"]["dialogs"].values()),
          "climb: the Horde's Lethtendris's Web is its own, not the Alliance's too", q[:400])
    q = [window("alliance en", d, "q", 1740) for d in ("blackfathom", "shadowfang-back")]
    check("Twilight Acolyte, level 25" in q[0] and "Shadowfang Darksoul, level 21" in q[1],
          "climb: a quest of two dungeons says in each what to do there", [x[:400] for x in q])
    q = [window("alliance en", "kroldok", "q", 94983), window("alliance en", "stockade", "q", 387)]
    check("Not in my source" in q[0] and "No item reward" in q[1],
          "climb: rewards not known and no reward read differently", [x[-300:] for x in q])
