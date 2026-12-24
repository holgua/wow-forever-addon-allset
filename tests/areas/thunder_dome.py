"""The math that grades a party against a dungeon, against its spec, the Thunder Dome (docs/dungeons/thunder-dome.html;
Holger, 24 Dec 2026: it "will keep in sync with the code at all times"): the add-on's numbers are the page's
(PR.DUNGEON_SPEC in DungeonData.lua, none typed into DungeonRating.lua), and the page's own math, run in node, agrees with
the add-on's on random parties with a fixed seed against every dungeon: both fights, the score with its color and phrase,
the party's level, each dungeon's start and the levels it needs. Then every number of the page is changed in turn: both
move, and still agree. The page's Pace is off and moves nothing, and so is Impact, one unit
for the party and the encounter; switched on, it is compared with its formula written out here. The page's pyramid takes each fight's weight apart: its
steps add up to the weight the math uses, and it shows every boss and spell the dungeon files know. The expected numbers come from the page at test time.

Run alone: python tests/run_tests.py thunder_dome   (the harness: tests/harness.py; needs node)
"""
import copy
import json
import random
import shutil
import subprocess

from lupa.lua51 import LuaRuntime

from harness import *  # noqa: F401,F403

sys.path.insert(0, os.path.join(REPO, "scripts"))
import dungeons  # noqa: E402
import readiness_spec  # noqa: E402

PAGE = dungeons.load_page()
SPEC = dungeons.spec()
PYRAMID = open(readiness_spec.PAGE, encoding="utf-8").read()
FACTS, NAMES = dungeons.load()
NODE = shutil.which("node")
check(NODE is not None, "thunder dome: node runs the page's math (missing: the add-on's math can't be compared with its spec)")


def block(page, name):
    return json.loads(re.search(r'id="%s">(.*?)</script>' % name, page, re.S)[1])


def with_spec(page, spec, name="spec"):
    """The page with other numbers in its spec block, or in another block"""
    return re.sub(r'(id="%s">).*?(</script>)' % name, lambda m: m[1] + json.dumps(spec) + m[2], page, flags=re.S)


# ------------------------------------------------------------------------------------------------------------------
# 1. One home for every number
source = lambda name: open(os.path.join(ADDON_DIR, name), encoding="utf-8").read()
check(readiness_spec._lua(SPEC) in source("DungeonData.lua") and "PR.DUNGEON_SPEC = {" in source("DungeonData.lua"),
      "thunder dome: DungeonData.lua has the page's numbers (python scripts/dungeons.py writes it)")


def leaves(v, path=()):
    """Every number of a block with its place: (("roles", "Tank"), 2)"""
    if isinstance(v, (dict, list)):
        return [x for k, c in (v.items() if isinstance(v, dict) else enumerate(v)) for x in leaves(c, path + (k,))]
    return [(path, v)]


# 0, 1, 2 and 100 are arithmetic, 0.5 rounds; every other number of the page has no place in the Lua
numbers = {float(n) for _, n in leaves(SPEC)} - {0.0, 1.0, 2.0, 100.0, 0.5}
typed = []
for i, text in enumerate(source("DungeonRating.lua").splitlines(), 1):
    text = re.sub(r'"(?:[^"\\]|\\.)*"', '""', text).split("--")[0]
    typed += ["%d: %s" % (i, n) for n in re.findall(r"(?<![\w.])(\d+\.?\d*|\.\d+)(?![\w.])", text) if float(n) in numbers]
check(typed == [], "thunder dome: no number of the page typed into DungeonRating.lua", typed)

BUILT = dungeons.page_html()
check('"@' not in BUILT and len(block(BUILT, "facts")) == len(FACTS["dungeons"]) and block(BUILT, "spec") == SPEC,
      "thunder dome: the page is built with every dungeon and its own numbers")
pyramid = readiness_spec.load()
check_eq(block(BUILT, "pyramid"), {"split": pyramid["split"], "colors": pyramid["readinessColors"], "phrases": pyramid["phrases"]},
         "thunder dome: Power's and Pace's shares, the colors and the phrases are the double pyramid's")
traces, ids = block(PAGE, "traces"), {d["id"] for d in FACTS["dungeons"]}
check(set(traces["pulls"]) | set(traces["scaledDown"]) | set(traces["weakAdds"]) <= ids,
      "thunder dome: the traces of the hardest pulls' weights name dungeons there are")

# ------------------------------------------------------------------------------------------------------------------
# 2. Parties: random ones with a fixed seed, and each kind that is special
ROLES = {"Tank": "TANK", "Healer": "HEALER", "Damage": "DAMAGER"}
FIVE = ["Tank", "Healer", "Damage", "Damage", "Damage"]
dice = random.Random(24)


def party(roles, base, spread=4, power=None):
    """Players of these roles around a level; Power random (None for one in six: AllSet can't read them)"""
    return [dict(role=r, level=max(1, min(60, base + dice.randint(-spread, spread))), pace=dice.randint(5, 100),
                 power=power if power is not None else None if dice.random() < 1 / 6 else dice.randint(0, 100)) for r in roles]


some = lambda n: [dice.choice(["Tank", "Healer", "Damage", "Damage"]) for _ in range(n)]
PARTIES = ([party(FIVE, dice.randint(8, 60)) for _ in range(50)] + [party(some(5), dice.randint(8, 60)) for _ in range(30)]
           + [party(some(n), dice.randint(8, 60)) for n in (1, 2, 3, 4) for _ in range(10)]          # empty seats
           + [party(["Damage"] + FIVE[1:], n) for n in (20, 45, 60)]                                  # no tank
           + [party(["Tank"] + ["Damage"] * 4, n) for n in (20, 45, 60)]                             # no healer
           + [party(FIVE, n, 0, 88) for n in (12, 30, 60)] + [party(FIVE, 30, 0, 0)]                  # nobody has any Power
           + [[dict(m, power=None) for m in party(FIVE, n)] for n in (18, 40)])                        # nobody's Power known

JS = """const RUNS=%s,D=%s,P=%s,RECOUNT=false;
const near=x=>x===Infinity?'endless':x;
console.log(JSON.stringify(RUNS.map(([M,PYR,n,pace,impactCounts])=>{M.paceCounts=pace;M.impact.counts=impactCounts;
%s
return{
dungeons:D.map(d=>[start(d),...[pullOf(d),bossOf(d)].flatMap(q=>[needs(q,PYR.colors.green),needs(q,PYR.colors.orange)])]),
parties:P.slice(0,n).map(p=>{p=p.map(m=>({...m,power:m.power??M.typical.power}));return D.map(d=>{const r=rate(d,p);
return[r.ready,grade(r.ready),phrase(r.ready),near(r.pull),near(r.boss),r.worse,r.noXp,partyLevel(d,r)]})})}})))"""


def page_says(runs):
    """What the page's own math says; a run: (the page, the pyramid, how many parties, whether Pace counts,
    whether Impact does)"""
    if not NODE:
        return []
    args = []
    for page, pyr, n, pace, impact in runs:
        p = readiness_spec.load(pyr)
        args.append([{**block(page, "spec"), **block(page, "ready")},
                     {"split": p["split"], "colors": p["readinessColors"], "phrases": p["phrases"]}, n, pace, impact])
    js = JS % (json.dumps(args), json.dumps(block(BUILT, "facts")), json.dumps(PARTIES), readiness_spec.math(PAGE))
    out = subprocess.run([NODE, "-"], input=js, capture_output=True, text=True)
    if out.returncode:
        check(False, "thunder dome: the page's math runs in node: %s" % out.stderr[:600])
        return []
    return json.loads(out.stdout)


def addon_says(page, pyr, n):
    """What DungeonRating.lua says with the numbers of this page and this pyramid, in the same shape"""
    lua = LuaRuntime()
    shipped = page == PAGE and pyr == PYRAMID
    files = [source("ReadinessSpec.lua") if shipped else readiness_spec.lua(pyr),
             source("DungeonData.lua") if shipped else dungeons.lua(FACTS, NAMES, page),
             source("Readiness.lua"), source("DungeonRating.lua")]
    says = lua.eval("""function(files, names, parties)
        local ns = { PR = {} }
        local PR = ns.PR
        for _, text in ipairs(files) do assert(loadstring(text))("AllSet", ns) end
        local by, out = {}, { dungeons = {}, parties = {} }
        for _, d in ipairs(PR.DUNGEON_RANGES) do by[d.name] = d end
        local near = function(x) return x == math.huge and "endless" or x end
        for i, members in ipairs(parties) do
            local guids, row = {}, {}
            for k in ipairs(members) do guids[k] = k end
            for k, name in ipairs(names) do
                local d = by[name]
                local r, c = PR.DungeonRating(d, guids, members), PR.DungeonChart(d, guids, members)
                row[k] = { r.score, r.grade, r.phrase, near(r.ratio), near(r.bossRatio), r.worse, r.nobodyXp, c.party }
                out.dungeons[k] = { d.start, c.pull.green, c.pull.warn, c.boss.green, c.boss.warn }
            end
            out.parties[i] = row
        end
        return out
    end""")(lua.table_from(files), lua.table_from([d["name"] for d in block(BUILT, "facts")]), lua.table_from(
        [lua.table_from([lua.table_from({k: v for k, v in dict(guid=i, level=m["level"], role=ROLES[m["role"]], power=m["power"]).items()
                                         if v is not None}) for i, m in enumerate(p, 1)]) for p in PARTIES[:n]]))
    rows = lambda t: [list(r.values()) for r in t.values()]
    return {"dungeons": rows(says["dungeons"]), "parties": [rows(p) for p in says["parties"].values()]}


def same(a, b):
    if isinstance(a, (int, float)) and isinstance(b, (int, float)):
        return abs(a - b) <= 1e-6 * max(1, abs(b))
    return a == b


def differences(ours, theirs):
    """Where the add-on and the page disagree, by dungeon and party"""
    out = []
    for d, a, b in zip(FACTS["dungeons"], ours["dungeons"], theirs["dungeons"]):
        out += [] if len(a) == len(b) and all(map(same, a, b)) else ["%s: add-on %s, page %s" % (d["id"], a, b)]
    for p, ra, rb in zip(PARTIES, ours["parties"], theirs["parties"]):
        out += ["%s, %s:\n    add-on %s\n    page   %s" % (d["id"], p, a, b) for d, a, b in zip(FACTS["dungeons"], ra, rb)
                if len(a) != len(b) or not all(map(same, a, b))]
    return out


# ------------------------------------------------------------------------------------------------------------------
# 3. The page's math and the add-on's: with the numbers as they are, with each changed in turn, and with Pace on
def changed(number):
    """Another number, small enough that the score's corners stay in order: a whole one one higher, else a tenth more"""
    return number + 1 if isinstance(number, int) else round(number * 1.1, 2)


def replaced(spec, path, value):
    spec = copy.deepcopy(spec)
    at = spec
    for k in path[:-1]:
        at = at[k]
    at[path[-1]] = value
    return spec


FEW = 12
places = leaves(SPEC)
runs = [(PAGE, PYRAMID, len(PARTIES), "no"), (PAGE, PYRAMID, len(PARTIES), "score")]
runs += [(with_spec(PAGE, replaced(SPEC, path, changed(n))), PYRAMID, FEW, "no") for path, n in places]
edges = [("green", 5), ("orange", 5)]
runs += [(PAGE, with_spec(PYRAMID, replaced(pyramid, ("readinessColors", k), pyramid["readinessColors"][k] + n)), FEW, "no") for k, n in edges]
# the parties the few run with: five, one with empty seats, one without a tank, one without a healer among them
PARTIES = [PARTIES[i] for i in (0, 1, 2, 50, 51, 80, 90, 100, 110, 120, 123, 126)] + PARTIES
runs = [(p, y, len(PARTIES) if n != FEW else n, pace, "no") for p, y, n, pace in runs]
READY = block(PAGE, "ready")
OTHER = with_spec(PAGE, replaced(READY, ("impact", "perLevel"), changed(READY["impact"]["perLevel"])), "ready")      # another worth of a level
runs += [(PAGE, PYRAMID, len(PARTIES), "no", "yes"), (OTHER, PYRAMID, FEW, "no", "yes"), (OTHER, PYRAMID, FEW, "no", "no")]
pages = page_says(runs)
if pages:
    base, paced = pages[:2]
    ours = addon_says(PAGE, PYRAMID, len(PARTIES))
    bad = differences(ours, base)
    check(len(ours["parties"]) == len(base["parties"]) == len(PARTIES) and not bad,
          "thunder dome: %d parties against %d dungeons, the add-on and the page agree" % (len(PARTIES), len(FACTS["dungeons"])), bad[:3])
    seen = {row[k] for p in ours["parties"] for row in p for k in (1, 5, 6)}
    check(seen == {"good", "warn", "bad", "pull", "boss", True, False},
          "thunder dome: the parties reach every color, either fight as the worse one, with and without experience", seen)
    few = {"dungeons": base["dungeons"], "parties": base["parties"][:FEW]}
    for name, run, theirs in zip([".".join(map(str, p)) for p, _ in places] + ["the pyramid's " + k for k, _ in edges], runs[2:], pages[2:]):
        bad = differences(addon_says(*run[:3]), theirs)
        check(theirs != few and not bad, "thunder dome: %s changed on the page moves the add-on the same way" % name,
              bad[:2] or "nothing moved")
    # Pace: off on the page as in the add-on. Every party above has its own Paces, and the add-on knows none of them; the
    # page with Pace on gives other scores, so it is really off
    check(block(PAGE, "ready")["paceCounts"] == "no" and paced["parties"] != base["parties"] and paced["dungeons"] == base["dungeons"],
          "thunder dome: Pace is ready on the page, off, and moves nothing")

    # Impact, one unit for the party and the encounter: off, and nothing of it reaches the add-on
    impact, moved, idle = pages[-3:]
    check(READY["impact"]["counts"] == "no" and idle == few, "thunder dome: Impact is ready on the page, off, and moves nothing")
    check(dungeons.lua(FACTS, NAMES, OTHER) == source("DungeonData.lua") and "impact" not in source("DungeonData.lua").lower(),
          "thunder dome: nothing of Impact goes into DungeonData.lua")
    check(moved["parties"] != impact["parties"][:FEW] and moved["dungeons"] != impact["dungeons"],
          "thunder dome: with Impact on, what a level is worth moves the scores and the levels the dungeons need")
    # On: the formula written out here. A player: role x Power x level; an enemy: weight x level; the party's loses for a weak tank
    # or healer; an enemy past the cliff counts more for that player alone
    worth = lambda level: READY["impact"]["unit"] * READY["impact"]["perLevel"] ** (level - READY["impact"]["unitLevel"])
    steep, first = SPEC["curve"]["cliff"] / READY["impact"]["perLevel"], SPEC["curve"]["cliffAt"]
    shown = {d["id"]: d for d in block(BUILT, "facts")}

    def weighed(d):
        high = SPEC["highestBoss"]
        return d["pull"], [[d["bossLevel"], high["boss"]]] + ([[d["bossLevel"], high["add"] * d["bossAdds"]]] if d["bossAdds"] else [])

    def by_hand(fight, members):
        """The encounter's Impact, the party's before enemies far above are counted, and the ratio the page should give"""
        members = [dict(m, power=SPEC["typical"]["power"] if m["power"] is None else m["power"]) for m in members]
        own = [SPEC["roles"][m["role"]] * m["power"] / 100 * worth(m["level"]) for m in members]
        keeps = 1
        for role in ("Tank", "Healer"):
            keeps *= SPEC["missing"] + (1 - SPEC["missing"]) * max([m["power"] / 100 for m in members if m["role"] == role] + [0])
        encounter = sum(w * worth(l) for l, w in fight)
        left = [o * encounter / sum(w * worth(l) * steep ** max(0, l - m["level"] - first) for l, w in fight) for o, m in zip(own, members)]
        return encounter, sum(own) * keeps, encounter / (sum(left) * keeps) if sum(left) else "endless"

    off, plain, far = [], 0, 0
    for p, row in zip(PARTIES, impact["parties"]):
        if len(p) != SPEC["seats"]:
            continue                                                             # the stand-ins are part 3's
        for d, says in zip(FACTS["dungeons"], row):
            for fight, ratio in zip(weighed(shown[d["id"]]), says[3:5]):
                encounter, team, expected = by_hand(fight, p)
                above = any(l - m["level"] > first and m["power"] != 0 for l, _ in fight for m in p)
                simple = encounter / team if team else "endless"
                plain, far = plain + (not above), far + above
                if not same(ratio, expected) or (ratio <= simple * (1 + 1e-9) if above else not same(ratio, simple)):
                    off.append((d["id"], p, ratio, expected, simple))
    check(not off and plain > 500 and far > 500, "thunder dome: with Impact on, a fight is the encounter's Impact against the party's, and "
          "harder than that only with an enemy past the cliff (%d and %d fights)" % (plain, far), off[:2])
    starts = {d["id"]: (a[0], b[0]) for d, a, b in zip(FACTS["dungeons"], base["dungeons"], impact["dungeons"]) if a[0] != b[0]}
    check_eq(starts, {"drowned": (39, 38), "shapers": (59, 60)}, "thunder dome: Impact would move two dungeons' starts, by one level each")

# ------------------------------------------------------------------------------------------------------------------
# 4. The pyramid: what a fight's weight is made of. Its steps add up to the weight, whichever fight and whichever rule
STEPS = """const M=%s,PYR=%s,D=%s,TR=%s,OUT={};let RECOUNT=false;
%s
%s
for(const again of[false,true]){RECOUNT=again;for(const d of D)for(const w of['pull','boss']){const s=steps(d,w);
OUT[[again?'counted again':'as in the add-on',d.id,w]]=[weight(s.q),s.rule,s.o.map(x=>[x.id,x.n,x.each,x.w,x.lv,x.why,x.im]),encounterImpact(s.q)]}}
RECOUNT=false;M.impact.counts='yes';
const five=[['Tank',21,90],['Healer',20,85],['Damage',20,92],['Damage',19,80],['Damage',20,88]].map(([role,level,power])=>({role,level,power})),vc=pullOf(D.find(d=>d.id=='deadmines')),low=five.map(m=>({...m,level:15}));
OUT.example=[partyImpact(vc,five),encounterImpact(vc),score(ratio(vc,five)),sum(low.map(impact)),sum(low.map(m=>impactIn(vc,m))),ratio(vc,low),encounterImpact(vc)/partyImpact(vc,low)];
console.log(JSON.stringify(OUT))"""
if NODE:
    pyr = {"split": pyramid["split"], "colors": pyramid["readinessColors"], "phrases": pyramid["phrases"]}
    js = STEPS % (json.dumps({**block(PAGE, "spec"), **block(PAGE, "ready")}), json.dumps(pyr), json.dumps(block(BUILT, "facts")),
                  json.dumps(traces), readiness_spec.math(PAGE), PAGE.split("// STEPS:")[1].split("\n", 1)[1].split("// END STEPS")[0])
    ran = subprocess.run([NODE, "-"], input=js, capture_output=True, text=True)
    check(ran.returncode == 0, "thunder dome: the pyramid's steps run in node", ran.stderr[:600])
    fights = json.loads(ran.stdout) if ran.returncode == 0 else {}
    example = fights.pop("example", [0] * 7)
    check_eq(len(fights), 4 * len(FACTS["dungeons"]), "thunder dome: both fights of every dungeon taken apart, by both rules")
    off = {k: v for k, v in fights.items() if abs(sum(x[3] for x in v[2]) - v[0]) > 1e-9 or any(abs(x[1] * x[2] - x[3]) > 1e-9 for x in v[2])}
    check(off == {}, "thunder dome: the steps add up to the fight's weight, and each is its count times what one weighs", dict(list(off.items())[:3]))
    blank = {k: v for k, v in fights.items() if not v[1] or any(not x[5] or x[3] and not x[4] for x in v[2])
             or re.search(r"undefined|NaN|Infinity|null", json.dumps(v))}
    check(blank == {}, "thunder dome: every step says why, and one that weighs something has its level", dict(list(blank.items())[:3]))
    apart = {k: v for k, v in fights.items() if not same(sum(x[6] for x in v[2]), v[3]) or any(bool(x[6]) != bool(x[3]) for x in v[2])}
    check(apart == {}, "thunder dome: the steps' Impacts add up to the encounter's, and only what weighs something has one", dict(list(apart.items())[:3]))
    # The party Holger was shown (24 Dec 2026): 218 against VanCleef's 207, a score of 83. At level 15 he is past the cliff
    check_eq([round(x) for x in example[:3]], [218, 207, 83], "thunder dome: five players around level 20 against VanCleef, both in Impact")
    check(example[4] < example[3] and same(example[5], example[6]), "thunder dome: what an enemy past the cliff takes from the party's Impact is in "
          "the number shown, which gives the score", example)
    # The fight the page's own words were worked out on: VanCleef's 4.17, and its two halves
    vancleef = {x[0]: x[1:4] for x in fights["as in the add-on,deadmines,pull"][2]}
    check(vancleef["boss"][2] == 1.5 and vancleef["adds"][0] == vancleef["later"][0] == 2
          and same(vancleef["adds"][1], 2 * vancleef["later"][1]), "thunder dome: VanCleef weighs 1.5, his later adds half of the first two", vancleef)

shown, spells = {d["id"]: d for d in block(BUILT, "facts")}, block(BUILT, "spells")
check([len(shown[d["id"]]["fights"]) for d in FACTS["dungeons"]] == [len(d["bosses"]) for d in FACTS["dungeons"]],
      "thunder dome: the pyramid has every boss of every dungeon")
wrong = [d["id"] for d in shown.values() if d["fights"][d["bossAt"]]["name"] != d["bossName"]
         or (d["pack"][1] not in d["pullName"] if d["pullAt"] is None else d["fights"][d["pullAt"]]["name"] != d["pullName"])]
check_eq(wrong, [], "thunder dome: the two weighed fights are the ones it names")
check_eq({str(i) for d in shown.values() for b in d["fights"] for i in b.get("spells", [])}, set(spells),
         "thunder dome: every spell of a boss is on the page, and no other")
check_eq([i for i, s in spells.items() if not s.get("name")], [], "thunder dome: every spell has its name")
