"""The math that grades a party against a dungeon, against its spec, the Thunder Dome (docs/dungeons/thunder-dome.html;
Holger, 24 Dec 2026: it "will keep in sync with the code at all times"): the add-on's numbers are the page's
(PR.DUNGEON_SPEC in DungeonData.lua, none typed into DungeonRating.lua), and the page's own math, run in node, agrees with
the add-on's on random parties with a fixed seed against every dungeon: both fights, the score with its color and phrase,
the party's level, each dungeon's start and the levels it needs. Then every number of the page is changed in turn: both
move, and still agree. The page's Pace is off and moves nothing. The formula itself, both sides in Impact, is written out
here once more and compared. The page's pyramid takes each boss's fight apart: its steps add up to the Impact the math uses,
and it shows every boss and spell the dungeon files know. The expected numbers come from the page at test time.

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
           + [[dict(m, power=None) for m in party(FIVE, n)] for n in (18, 40)]                         # nobody's Power known
           + [[dict(m, level=n) for m, n in zip(party(FIVE, 20), levels)]                              # one far above the others
              for levels in ([31, 21, 21, 21, 20], [60] * 5, [36, 21, 21, 21, 20], [21, 20, 34, 22, 21], [60, 44, 44, 44, 43])])

JS = """const RUNS=%s,D=%s,P=%s;
const near=x=>x===Infinity?'endless':x;
console.log(JSON.stringify(RUNS.map(([M,PYR,n,pace])=>{M.paceCounts=pace;
%s
return{
dungeons:D.map(d=>[start(d),...[pullOf(d),bossOf(d)].flatMap(q=>[needs(q,PYR.colors.green),needs(q,PYR.colors.orange)])]),
parties:P.slice(0,n).map(p=>{p=p.map(m=>({...m,power:m.power??M.typical.power}));return D.map(d=>{const r=rate(d,p);
return[r.ready,grade(r.ready),phrase(r.ready),near(r.pull),near(r.boss),r.worse,r.noXp,r.xpShare,partyLevel(d,r)]})})}})))"""


def page_says(runs):
    """What the page's own math says; a run: (the page, the pyramid, how many parties, whether Pace
    counts)"""
    if not NODE:
        return []
    args = []
    for page, pyr, n, pace in runs:
        p = readiness_spec.load(pyr)
        args.append([{**block(page, "spec"), **block(page, "ready")},
                     {"split": p["split"], "colors": p["readinessColors"], "phrases": p["phrases"]}, n, pace])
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
             source("Grades.lua"), source("Readiness.lua"), source("DungeonRating.lua")]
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
                row[k] = { r.score, r.grade, r.phrase, near(r.ratio), near(r.bossRatio), r.worse, r.nobodyXp, r.xpShare, c.party }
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


FEW = 15
places = leaves(SPEC)
runs = [(PAGE, PYRAMID, len(PARTIES), "no"), (PAGE, PYRAMID, len(PARTIES), "score")]
runs += [(with_spec(PAGE, replaced(SPEC, path, changed(n))), PYRAMID, FEW, "no") for path, n in places]
edges = [("green", 5), ("orange", 5)]
runs += [(PAGE, with_spec(PYRAMID, replaced(pyramid, ("readinessColors", k), pyramid["readinessColors"][k] + n)), FEW, "no") for k, n in edges]
# the parties the few run with: five, one with empty seats, one without a tank, one without a healer, three by their experience among them
PARTIES = [PARTIES[i] for i in (0, 1, 2, 50, 51, 80, 90, 100, 110, 120, 123, 126, 132, 133, 134)] + PARTIES
runs = [(p, y, len(PARTIES) if n != FEW else n, pace) for p, y, n, pace in runs]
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
    SCALE = ("impact.unit", "impact.unitLevel")               # how large the numbers shown are, on both sides alike
    for name, run, theirs in zip([".".join(map(str, p)) for p, _ in places] + ["the pyramid's " + k for k, _ in edges], runs[2:], pages[2:]):
        bad = differences(addon_says(*run[:3]), theirs)
        if name in SCALE:
            check(not differences(few, theirs) and not bad, "thunder dome: %s is only the scale of Impact, it moves no score" % name, bad[:2])
            continue
        check(theirs != few and not bad, "thunder dome: %s changed on the page moves the add-on the same way" % name,
              bad[:2] or "nothing moved")
    # Pace: off on the page as in the add-on. Every party above has its own Paces, and the add-on knows none of them; the
    # page with Pace on gives other scores, so it is really off
    check(block(PAGE, "ready")["paceCounts"] == "no" and paced["parties"] != base["parties"] and paced["dungeons"] == base["dungeons"],
          "thunder dome: Pace is ready on the page, off, and moves nothing")

    # The formula, written out here from the dungeon file. A player: role x Power x level; an enemy: Power x level; the party's
    # loses for a weak tank or healer; an enemy past the cliff takes from that player alone. A counted boss's Power is 100 x the
    # root of health x damage, his helpers beside him, all of it more by what his control takes from the party
    impact = SPEC["impact"]
    worth = lambda level: impact["unit"] * impact["perLevel"] ** (level - impact["unitLevel"])

    def fight_of(b):
        level = b["level"][1] if isinstance(b["level"], list) else b["level"]
        if "counted" in b:
            c = b["counted"]
            return [[lv, p / (1 - c["control"])] for lv, p in [[level, 100 * math.sqrt(c["health"] * c["damage"])]]
                    + [[lv, n * power] for lv, n, power in c["helpers"]]]
        return b.get("byHand") or [[level, SPEC["byHand"]["boss"] + SPEC["byHand"]["add"] * (b["adds"] or 0)]]

    def fights_of(d):
        pull, places = d["pull"], {str(b["npc"]): b for b in d["bosses"]}
        high = next(x for x in block(BUILT, "facts") if x["id"] == d["id"])["boss"]
        return ([[pull["level"], pull["count"] * pull["power"]]] if "count" in pull else fight_of(places[str(pull["npc"])]),
                fight_of(d["bosses"][high]))

    def by_hand(fight, members):
        """The party's Impact before enemies far above are counted, and the two ratios: without them, and the page's"""
        members = [dict(m, power=SPEC["typical"]["power"] if m["power"] is None else m["power"]) for m in members]
        own = [SPEC["roles"][m["role"]] * m["power"] / 100 * worth(m["level"]) for m in members]
        keeps = 1
        for role in ("Tank", "Healer"):
            keeps *= SPEC["missing"] + (1 - SPEC["missing"]) * max([m["power"] / 100 for m in members if m["role"] == role] + [0])
        enemy = sum(p / 100 * worth(l) for l, p in fight)
        left = [o * enemy / sum(p / 100 * worth(l) * impact["cliff"] ** max(0, l - m["level"] - impact["cliffAt"]) for l, p in fight)
                for o, m in zip(own, members)]
        return enemy / (sum(own) * keeps) if sum(own) else "endless", enemy / (sum(left) * keeps) if sum(left) else "endless"

    off, plain, far = [], 0, 0
    for p, row in zip(PARTIES, base["parties"]):
        if len(p) != SPEC["seats"]:
            continue                                                             # the stand-ins are compared above
        for d, says in zip(FACTS["dungeons"], row):
            for fight, ratio in zip(fights_of(d), says[3:5]):
                simple, expected = by_hand(fight, p)
                above = any(l - m["level"] > impact["cliffAt"] and m["power"] != 0 for l, _ in fight for m in p)
                plain, far = plain + (not above), far + above
                if not same(ratio, expected) or (ratio <= simple * (1 + 1e-9) if above else not same(ratio, simple)):
                    off.append((d["id"], p, ratio, expected, simple))
    check(not off and plain > 500 and far > 500, "thunder dome: a fight is the enemies' Impact against the party's, and harder than "
          "that only with an enemy past the cliff (%d and %d fights)" % (plain, far), off[:2])

# ------------------------------------------------------------------------------------------------------------------
# 4. The pyramid: what a boss's Impact is made of. Its steps add up to it, for every boss and the pack
STEPS = """const M=%s,PYR=%s,D=%s,OUT={fights:[]};
%s
%s
for(const d of D)for(const f of[...d.fights,...(d.pack?[{name:'pack',pack:d.pack,level:d.pack.level}]:[])]){const q=f.pack?pullOf(d):fightOf(f);
OUT.fights.push([d.id,f.name,f.level??null,f.counted?'counted':f.byHand?'by hand':'rule',q&&fightImpact(q),steps(f).map(s=>[s.id,s.t,s.im,s.p,s.lv]),
f.counted?[f.counted.levels,needs(q,PYR.colors.green)]:null])}
const five=[['Tank',21,90],['Healer',20,85],['Damage',20,92],['Damage',19,80],['Damage',20,88]].map(([role,level,power])=>({role,level,power})),vc=bossOf(D.find(d=>d.id=='deadmines')),low=five.map(m=>({...m,level:15}));
OUT.example=[partyImpact(vc,five),fightImpact(vc),score(ratio(vc,five)),sum(low.map(impact)),sum(low.map(m=>impactIn(vc,m))),ratio(vc,low),fightImpact(vc)/partyImpact(vc,low)];
console.log(JSON.stringify(OUT))"""
if NODE:
    pyr = {"split": pyramid["split"], "colors": pyramid["readinessColors"], "phrases": pyramid["phrases"]}
    js = STEPS % (json.dumps({**block(PAGE, "spec"), **block(PAGE, "ready")}), json.dumps(pyr), json.dumps(block(BUILT, "facts")),
                  readiness_spec.math(PAGE), PAGE.split("// STEPS:")[1].split("\n", 1)[1].split("// END STEPS")[0])
    ran = subprocess.run([NODE, "-"], input=js, capture_output=True, text=True)
    check(ran.returncode == 0, "thunder dome: the pyramid's steps run in node", ran.stderr[:600])
    out = json.loads(ran.stdout) if ran.returncode == 0 else {"fights": [], "example": [0] * 7}
    fights, example = out["fights"], out["example"]
    check_eq(len(fights), sum(len(d["bosses"]) + ("count" in d["pull"]) for d in FACTS["dungeons"]), "thunder dome: every boss's fight taken apart, and the pack's")
    check_eq([f[:3] for f in fights if (f[4] is None) != (f[2] is None) or not f[5] and f[2] is not None], [], "thunder dome: a boss has an Impact when his level is known")
    off = [f for f in fights if f[4] is not None and not same(sum(x[2] for x in f[5]), f[4])]
    check(off == [], "thunder dome: the steps' Impacts add up to the fight's", off[:3])
    blank = [f for f in fights if any(not x[1] or not x[2] > 0 or x[0] != "control" and not x[3] or x[0] == "boss" and not x[4] for x in f[5])]
    check(blank == [], "thunder dome: every step has a name and an Impact, the boss's and his helpers' their Power", blank[:3])
    check_eq(sum(f[3] == "counted" for f in fights), sum("counted" in b for d in FACTS["dungeons"] for b in d["bosses"]), "thunder dome: every counted boss is counted there")
    # The levels a counted boss needs in 8 of 10 tries with other guesses, worked out with him: the number shown is among them
    loose = [(f[1], f[6]) for f in fights if f[6] and not f[6][0][0] - 0.5 <= f[6][1] <= f[6][0][1] + 0.5]
    check(loose == [], "thunder dome: the level a counted boss needs lies in the range given for him", loose[:5])
    # Five players around level 20 against VanCleef; at level 15 he is past the cliff
    check_eq([round(x) for x in example[:3]], [216, 187, 87], "thunder dome: five players around level 20 against VanCleef, both in Impact")
    check(example[4] < example[3] and same(example[5], example[6]), "thunder dome: what an enemy past the cliff takes from the party's Impact is in "
          "the number shown, which gives the score", example)

shown, spells = {d["id"]: d for d in block(BUILT, "facts")}, block(BUILT, "spells")
check([len(shown[d["id"]]["fights"]) for d in FACTS["dungeons"]] == [len(d["bosses"]) for d in FACTS["dungeons"]],
      "thunder dome: the pyramid has every boss of every dungeon")
ranges = LuaRuntime().eval("""function(text) local ns = { PR = {} }; assert(loadstring(text))("AllSet", ns); return ns.PR.DUNGEON_RANGES end""")(source("DungeonData.lua"))
names = {r.name: (r.pull, r.boss) for r in ranges.values()}
wrong = [d["id"] for d in shown.values() if d["fights"][d["boss"]]["name"] != names[d["name"]][1]
         or (d["pack"]["name"] not in names[d["name"]][0] if d["pull"] is None else d["fights"][d["pull"]]["name"] != names[d["name"]][0])]
check_eq(wrong, [], "thunder dome: the two fights that stand for a dungeon are the add-on's")
check_eq({str(i) for d in shown.values() for b in d["fights"] for i in b.get("spells", [])}, set(spells),
         "thunder dome: every spell of a boss is on the page, and no other")
check_eq([i for i, s in spells.items() if not s.get("name")], [], "thunder dome: every spell has its name")
