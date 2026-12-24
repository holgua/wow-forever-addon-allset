"""The math that grades a party against a dungeon, against its spec, the Thunder Dome (docs/dungeons/thunder-dome.html;
Holger, 24 Dec 2026: it "will keep in sync with the code at all times"): the add-on's numbers are the page's
(PR.DUNGEON_SPEC in DungeonData.lua, none typed into DungeonRating.lua), and the page's own math, run in node, agrees with
the add-on's on random parties with a fixed seed against every dungeon: both fights, the score with its color and phrase,
the party's level, each dungeon's start and the levels it needs. Then every number of the page is changed in turn: both
move, and still agree. The page's Pace is off and moves nothing. The expected numbers come from the page at test time.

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


def with_spec(page, spec):
    """The page with other numbers in its spec block"""
    return re.sub(r'(id="spec">).*?(</script>)', lambda m: m[1] + json.dumps(spec) + m[2], page, flags=re.S)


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
console.log(JSON.stringify(RUNS.map(([M,PYR,n,pace])=>{M.paceCounts=pace;
%s
return{
dungeons:D.map(d=>[start(d),...[pullOf(d),bossOf(d)].flatMap(q=>[needs(q,PYR.colors.green),needs(q,PYR.colors.orange)])]),
parties:P.slice(0,n).map(p=>{p=p.map(m=>({...m,power:m.power??M.typical.power}));return D.map(d=>{const r=rate(d,p);
return[r.ready,grade(r.ready),phrase(r.ready),near(r.pull),near(r.boss),r.worse,r.noXp,partyLevel(d,r)]})})}})))"""


def page_says(runs):
    """What the page's own math says; a run: (the page, the pyramid, how many parties, whether Pace counts)"""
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
    for name, run, theirs in zip([".".join(map(str, p)) for p, _ in places] + ["the pyramid's " + k for k, _ in edges], runs[2:], pages[2:]):
        bad = differences(addon_says(*run[:3]), theirs)
        check(theirs != few and not bad, "thunder dome: %s changed on the page moves the add-on the same way" % name,
              bad[:2] or "nothing moved")
    # Pace: off on the page as in the add-on. Every party above has its own Paces, and the add-on knows none of them; the
    # page with Pace on gives other scores, so it is really off
    check(block(PAGE, "ready")["paceCounts"] == "no" and paced["parties"] != base["parties"] and paced["dungeons"] == base["dungeons"],
          "thunder dome: Pace is ready on the page, off, and moves nothing")
