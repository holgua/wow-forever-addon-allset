"""The checks on a change to the Tome of Formulae (Holger, 25 Dec 2026: "a test system that tests each change to the tome for
correctness and that the math doesnt drift apart or is conflicting or contradicting"). What is written by hand and approved
by him is docs/tome/checks.json; docs/tome/checks.js asks the book's own formulas, scripts/tome_draft.py runs it. The eight:

 1 examples by hand: every chapter has at least three, each step's arithmetic holds and the book gives the same
 2 blind rebuild: by a fresh Claude, once per new or changed chapter (the skill tome); here only that every chapter can be asked
 3 the same answer everywhere: power_pace.py, thunder_dome.py, climb.py; here the fixed set in the add-on too
 4 one home for each number: power_pace.py, thunder_dome.py (the add-on), tome_book.py (sentences)
 5 what moves: the results of the fixed set are the edition's (docs/tome/results.json), and every move has its entry
 6 the chain: every value comes from one chapter, no chapter needs itself, and what a number moves is what the chain says
 7 laws: thousands of random cases; what breaks one is on its list of exceptions, and every exception still happens
 8 tests of the tests: every number and every formula broken on purpose, one at a time; a check must notice
And the written formulas (the chapter All formulas): worked out on their own they give what the book's math gives

Run alone: python tests/run_tests.py tome_checks   (the harness: tests/harness.py; needs node)
"""
import json
import os
import re
import subprocess
from concurrent.futures import ThreadPoolExecutor

from harness import *  # noqa: F401,F403

sys.path.insert(0, os.path.join(REPO, "scripts"))
import tome  # noqa: E402
import tome_draft  # noqa: E402

HAND, NUMBERS, BOOK = tome_draft.checks(), tome.numbers(), tome_draft.book()
VALUES, CHAIN, LAWS = HAND["values"], HAND["chain"], {x["id"]: x for x in HAND["laws"]}
ASKED = "const A=askTome(N,PLAYER,PARTY,DUNGEONS);"
check(tome_draft.NODE is not None, "tome checks: node runs the book's math")

# ------------------------------------------------------------------------------------------------------------------
# 1. Examples worked out by hand
MATH = [c for c in tome.chapter_ids() if "uses:[" in tome.chapter(c)[2]]        # the chapters with math of their own
EXAMPLES = HAND["examples"]


def close(value, written):
    """Whether the book's value is the one written, to the last digit written"""
    if isinstance(written, bool) or not isinstance(written, (int, float)):
        return value == written
    return isinstance(value, (int, float)) and abs(value - written) <= 0.5 * 10 ** -len(repr(written).partition(".")[2]) * 1.001 \
        if isinstance(written, float) else value == written or abs(value - written) < 1e-6 or abs(value) > 100 and abs(value - written) <= .5


check_eq([c for c in MATH if sum(e["chapter"] == c for e in EXAMPLES) < 3], [], "examples: every chapter with math has at least three")
said = tome_draft.asked(ASKED + "return X.map(e=>A.ask[e.chapter](e.in))", X=EXAMPLES, **BOOK)
check_eq([(e["title"], k, v, s.get(k)) for e, s in zip(EXAMPLES, said) for k, v in e["out"].items() if not close(s.get(k), v)], [],
         "examples: the book gives what was worked out by hand")

STEP = re.compile(r"(?<![\w.,])((?:√?\(|[\d.]|√)[\d.,()+−×÷^√ ]*) = ([\d.,]+\d|\d)(?![\d.]*\d)")


def arithmetic(step):
    """The sums of a step that don't come out: "(80 + 2 × 170) ÷ 3 = 140 ms", to the digits written"""
    wrong, found = [], 0
    for left, right in STEP.findall(step):
        code = re.sub(r"√(\([^()]*\)|[\d.]+)", r"(\1)**0.5", left.replace(",", "")).replace("−", "-").replace("×", "*").replace("÷", "/").replace("^", "**")
        if not re.search(r"[-+*/]", code.strip()):
            continue
        found += 1
        right = right.replace(",", "")
        room = 0.5 * 10 ** -len(right.partition(".")[2]) + 2e-4 * abs(float(right))      # what earlier steps were rounded to
        if abs(eval(code, {"__builtins__": {}}) - float(right)) > room:
            wrong.append("%s = %s" % (left, right))
    return wrong, found


sums = [arithmetic(s) for e in EXAMPLES for s in e["steps"]]
check(not sum((w for w, _ in sums), []) and sum(n for _, n in sums) > 50,
      "examples: every step's sum comes out (%d sums)" % sum(n for _, n in sums), sum((w for w, _ in sums), []))
check(arithmetic("(80 + 2 × 170) ÷ 3 = 141 ms")[0] != [] and arithmetic("100 × √(2.25 × 1) = 150")[1:] == (1,), "examples: a wrong sum is found")
check_eq([f for f in os.listdir(os.path.join(REPO, "scripts")) if f.endswith(".py") and re.search(
    r"checks\.json[^\n]*[\"']w[\"']", open(os.path.join(REPO, "scripts", f), encoding="utf-8").read())], [], "examples: no script writes them")

# ------------------------------------------------------------------------------------------------------------------
# 2. Every chapter can be asked, so it can be rebuilt blind
check_eq([c for c in MATH if not tome_draft.blind_cases(c, 5)], [], "blind rebuild: every chapter with math has its questions")

# ------------------------------------------------------------------------------------------------------------------
# 5. What moves
KEPT, NOW = tome_draft.kept(), tome_draft.results()
moved = tome_draft.moves(KEPT["results"], NOW) + [(v, c, "kept", "gone") for v in KEPT["results"] for c in KEPT["results"][v] if c not in NOW.get(v, {})] \
    + [(v, c, "new", x) for v in NOW for c, x in NOW[v].items() if c not in KEPT["results"].get(v, {})]
check(not moved, "what moves: the results are the edition's; a change that moves one keeps them with its reason "
      "(python scripts/tome_draft.py keep)", tome_draft.in_words(VALUES, moved, 4))
entries = KEPT["entries"]
check(entries and entries[-1]["results"] == tome_draft.print_of(KEPT["results"]),
      "what moves: the results kept are the last entry's, nobody changed them by hand")
check(all(e["why"].strip() and re.fullmatch(r"\d{4}-\d\d-\d\d", e["date"]) for e in entries)
      and all(b["edition"] - a["edition"] in (0, 1) and b["date"] >= a["date"] for a, b in zip([dict(edition=0, date="")] + entries, entries)),
      "what moves: every entry has its edition, date and reason, in order")
check(all(bool((b.get("decision") or "").strip()) == (b["edition"] > a["edition"]) for a, b in zip([dict(edition=0)] + entries, entries)),
      "what moves: every edition has Holger's yes in his words, and a corrected fact starts none")
check([m[0] for m in tome_draft.moves({"start": {"a": 18}, "score": {"b": 77}}, {"start": {"a": 19}, "score": {"b": 77}, "pays": {"c": 1}})] == ["start"],
      "what moves: a result that differs is found, a new case is none")

# ------------------------------------------------------------------------------------------------------------------
# 6. The chain
def leaves(v, path=()):
    if isinstance(v, (dict, list)):
        return [x for k, c in (v.items() if isinstance(v, dict) else enumerate(v)) for x in leaves(c, path + (str(k),))]
    return [(".".join(path), v)] if isinstance(v, (int, float)) else []


GROUPS = tome_draft.asked(tome.source("sets.js") + """
const g=[...PLAYER_SETS(N.player),...PARTY_SETS(N.party,{})].map(([id,,rows])=>[id,rows.map(r=>r[0])]);return Object.fromEntries(g)""", N=NUMBERS)
# the numbers with no slider, by the group they belong to
GROUPS["split"].append("player.split.pace")
GROUPS["keeps"].append("party.seats")
GROUPS["experience"] += ["party.experience.maxLevel", "party.gray.none"] + ["party.gray.steps.%d.%s" % (i, k) for i, s in enumerate(NUMBERS["party"]["gray"]["steps"]) for k in s]
GROUPS["rounded"] += ["player.measured.experience.steps.%d" % i for i in range(len(NUMBERS["player"]["measured"]["experience"]["steps"]))]
GROUPS["runs"] += [p for p, _ in leaves(NUMBERS["party"]["runs"], ("party", "runs")) if p not in GROUPS["runs"]]
GROUPS["score"] += ["party.score.%d.1" % i for i in range(len(NUMBERS["party"]["score"]))]
GROUP = {p: g for g, paths in GROUPS.items() for p in paths}
USES = {c: re.findall(r"'(\w+)'", re.search(r"uses:\[(.*?)\]", tome.chapter(c)[2])[1]) for c in MATH}
GIVES = {c: [v for v in VALUES if VALUES[v]["from"] == c] for c in MATH}
OUTSIDE = [v for v in VALUES if VALUES[v]["from"] in ("the game", "docs/dungeons/")]
check_eq(sorted(CHAIN), sorted(MATH), "chain: every chapter with math says what it takes")
check_eq([v for v in VALUES if v not in OUTSIDE and VALUES[v]["from"] not in MATH or not all(VALUES[v].get(k) for k in ("name", "range", "unit", "is"))], [],
         "chain: every value has its name, its range, its unit and the one chapter it comes from")
check_eq([c for c in MATH if not GIVES[c] or not CHAIN[c]["takes"]], [], "chain: every chapter takes something and gives something")
check_eq([(c, v) for c in CHAIN for v in CHAIN[c]["takes"] + CHAIN[c].get("shows", []) if v not in VALUES or v in GIVES[c]], [],
         "chain: a chapter takes values the chain knows, from other chapters")
check_eq(sorted(set(VALUES) - set(OUTSIDE)), sorted(NOW), "chain: the fixed set has a result for every value")


def upstream(chapter, seen=()):
    """The chapters a chapter's values rest on; None when it needs itself"""
    out = set()
    for v in CHAIN[chapter]["takes"]:
        source = VALUES[v]["from"]
        if source in MATH:
            if source in seen + (chapter,):
                return None
            more = upstream(source, seen + (chapter,))
            if more is None:
                return None
            out |= {source} | more
    return out


UP = {c: upstream(c) for c in MATH}
check_eq([c for c in MATH if UP[c] is None], [], "chain: no chapter needs itself")
same = [(a, b) for i, a in enumerate(NOW) for b in list(NOW)[i + 1:] if NOW[a] == NOW[b]]
check_eq(same, [], "chain: no two values are the same thing under two names")

# ------------------------------------------------------------------------------------------------------------------
# 7. The laws
broken = tome_draft.asked(ASKED + "return A.laws(1500)", **BOOK)
check_eq(sorted(broken), sorted(LAWS), "laws: every law on the approved list is tried, and no other")
listed = {i: {x["id"] for x in LAWS[i].get("exceptions", [])} for i in LAWS}
for i, found in broken.items():
    against = [case for case, why in found if why not in listed.get(i, ())]
    check(not against, "law: %s" % LAWS[i]["says"], "%d cases, the first: %s" % (len(against), against[:2]))
# rare ones need more cases to turn up
RARE = tome_draft.asked(ASKED + "return A.laws(6000,X)", X=[i for i in listed if listed[i] - {w for _, w in broken[i]}], **BOOK)
check_eq([(i, x) for i in listed for x in listed[i] if x not in {w for _, w in broken[i] + RARE.get(i, [])}], [], "laws: every exception on the list still happens")
check_eq([x["id"] for law in HAND["laws"] for x in law.get("exceptions", []) if not (x["when"] and x["why"])], [], "laws: every exception says when and why")

# ------------------------------------------------------------------------------------------------------------------
# 8. Tests of the tests: a number or a formula broken on purpose, one at a time
# A number: one step more, a big one a hundredth. What moves is what the chain says: only values of a chapter that uses its group, or that rest on one
NO_MATH = {"party.gray.steps.0.to": "both steps of the gray rule give the same at level 40",
           "player.ankh.fromLevel": "said in a sentence: the game tells whether Reincarnation is learned",
           "player.rebirthSeeds.fromLevel": "said in a sentence: the game tells whether Rebirth is learned",
           "player.split.power": "the rest of split.pace, which the formula reads: together they are 100, checked below",
           "player.gear.slotFromLevel.back": "no slot counts before emptyFromLevel, which is later",
           "player.gear.itemCurve.0.0": "the curve is flat there",
           "player.measured.experience.steps.5": "no level takes enough for this step",
           "player.measured.experience.steps.6": "no level takes enough for this step",
           "player.scales.Bags.redBelow": "stands for no free slot at all, so anything below one slot is the same"}


def moved_number(path, n):
    numbers = json.loads(json.dumps(NUMBERS))
    *way, last = path.split(".")
    at = numbers
    for k in way:
        at = at[int(k) if isinstance(at, list) else k]
    at[int(last) if isinstance(at, list) else last] = n + (max(1, n // 100) if isinstance(n, int) else round(n * .1, 4))
    return numbers


PATHS = [(p, n) for p, n in leaves(NUMBERS) if not p.startswith("player.phrases.")]
check_eq([p for p, _ in PATHS if p not in GROUP], [], "chain: every number belongs to a group of the book")


def side_by_side(jobs, run, parts=max(2, os.cpu_count() or 2)):
    """The jobs' answers, the jobs in parts next to each other"""
    with ThreadPoolExecutor(parts) as pool:
        done = list(pool.map(run, [jobs[i::parts] for i in range(parts)]))
    return [done[i % parts][i // parts] for i in range(len(jobs))]


def number_runs(paths):
    sets = [moved_number(p, n) for p, n in paths]
    return tome_draft.asked("""const same=(a,b)=>a===b||typeof a=='number'&&typeof b=='number'&&Math.abs(a-b)<=2e-4*Math.max(1,Math.abs(b));
return RUNS.map(r=>{const o=askTome(r.N,PLAYER,PARTY,DUNGEONS).results(r.SET);return Object.keys(o).filter(v=>Object.keys(o[v]).some(c=>!same(o[v][c],WAS[v][c])))})""",
                            RUNS=[dict(N=n, SET=tome_draft.the_set(n, HAND)) for n in sets], WAS=NOW, PLAYER=BOOK["PLAYER"], PARTY=BOOK["PARTY"],
                            DUNGEONS=BOOK["DUNGEONS"])


MOVES = dict(zip([p for p, _ in PATHS], side_by_side(PATHS, number_runs)))
still = [p for p in MOVES if not MOVES[p] and p not in NO_MATH]
check(not still, "tests of the tests: every number of the math moves a result of the fixed set", still)
check_eq([p for p in NO_MATH if MOVES.get(p, [])], [], "tests of the tests: the ones known to move nothing still move nothing")
check_eq(NUMBERS["player"]["split"]["power"] + NUMBERS["player"]["split"]["pace"], 100, "one home: Power's and Pace's part are 100 together")
astray = [(p, v) for p in MOVES for v in MOVES[p] if not any(GROUP[p] in USES[c] for c in {VALUES[v]["from"]} | UP[VALUES[v]["from"]])]
check(not astray, "chain: a number moves only what the chain says rests on it", astray[:8])
idle = [(c, g) for c in MATH for g in USES[c] if not any(v in GIVES[c] + CHAIN[c].get("shows", []) for p in GROUPS[g] for v in MOVES.get(p, []))]
check(not idle, "chain: every group of numbers behind a chapter moves something the chapter gives or shows", idle)
unused = [(c, v) for c in MATH for v in CHAIN[c]["takes"] if v not in OUTSIDE
          and not any(v in MOVES[p] and set(MOVES[p]) & set(GIVES[c]) for p in MOVES)]
check(not unused, "chain: what a chapter takes does change what it gives", unused)

# A formula: every operator, limit and number in player.js and party.js changed, one at a time. What notices is a check
# above: a result kept (5, and through the fixed set the add-on, 3), an example (1) or a law (7)
SWAP = {"**": ["*"], "+": ["-"], "-": ["+"], "*": ["/"], "/": ["*"], "<=": ["<", ">"], "<": ["<=", ">="], ">=": [">", "<"], ">": [">=", "<="],
        "==": ["!="], "&&": ["||"], "||": ["&&"], "??": ["&&"], "Math.max": ["Math.min"], "Math.min": ["Math.max"],
        "Math.floor": ["Math.ceil"], "Math.round": ["Math.floor"]}
TOKEN = re.compile(r"""(?P<skip>//[^\n]*|/\*.*?\*/|'(?:[^'\\\n]|\\.)*'|"(?:[^"\\\n]|\\.)*"|=>|\+\+|--|[-+*/]=|\.\.\.|(?<=[(,])/(?:[^/\\\n]|\\.)+/)
|(?P<op>\*\*|<=|>=|==|&&|\|\||\?\?|Math\.(?:max|min|floor|round)\b|[-+*/<>])|(?P<num>(?<![\w.$])\d+(?:\.\d+)?(?:e-?\d+)?\b)|(?P<tick>`)|(?P<open>\{)|(?P<close>\})""", re.S | re.X)


# Not the math: what the sliders reach from and to, and the words beside them
WORDS = re.compile(r"""\bR\((?:[^()]|\([^()]*\))*\)|\bR=\(name.*?\}\)|\bf1=x=>.*?;|const slotsIn=.*""")
# The breaks no check can notice, because every result stays the same: the line, with "[" before what is broken, and why
SAME = {
    "player": [
        ("if(x[<=", "on its own points a curve gives the same from either side"),
        ("slotFromLevel[s]||[1", "no slot counts before level 10, so 1 or 2 is the same for a slot with no level of its own"),
        ("SL.map((s,i)=>i[<2", "slot 3 reads the same slider either way"), ("SL.map((s,i)=>i<[2", "slot 3 reads the same slider either way"),
        ("i-2<d[3]:i[<9", "a trinket can't break either way"), ("i-2<d[3]:i<[9", "a trinket can't break either way"),
        ("['Soul Shards',[0", "a signal with minutes is weighed by them, this number isn't read"),
        ("['Durability',[0", "the same"), ("['Drinks',[0", "the same"), ("['Bags',[0", "the same"), ("['AddOns',[0", "the same"), ("['Ankh',[0", "the same"),
        ("M.drinks.mageMinutes:[99", "stands for no limit"),
        ("return a[>0?", "the gear never loses all of Power, this only guards the division"), ("return a>[0?", "the same"), ("(1-z/a):[0}", "the same"),
        ("part=i=>Math.min([1", "a signal never costs more than its most (the law most), this only guards the bar"),
        ("return n==100&&(x[<100-1e-9", "a billionth, against rounding"),
        ("c.redFrom!=null&&x+e[>=", "a billionth, against rounding"), ("c.redBelow!=null&&x+e[<", "a billionth, against rounding"),
        ("c.orangeFrom!=null&&x+e[>=", "a billionth, against rounding"), ("c.orangeBelow!=null&&x+e[<", "a billionth, against rounding"),
    ],
    "party": [
        ("if(r[<=", "on its own points a curve gives the same from either side"),
        ("steep=x=>x[<=", "at the cliff itself the cliff counts to the power of 0, which is 1"),
        ("return p[>0?", "divided by 0 is endless too"),
        ("l=1;l[<last", "every dungeon starts below its last level (the law start-last)"),
        ("typical(l))))[>=G.green", "no score is exactly the edge at a whole level"),
        ("power:M.typical.power,stand:[1", "1 or 2 both say yes"),
        ("while(b-a[>.01", "the search stops one step sooner or later, far below what is shown"),
        ("typical(l)))[>=e-1e-9", "a billionth, against rounding"), ("typical(l)))>=e[-1e-9", "a billionth, against rounding"),
        ("lastLevel(d))=>{for(let l=[1", "no dungeon starts at level 1"),
        ("typical(l))[<=r[r.worse]+1e-9", "a billionth, against rounding"), ("typical(l))<=r[r.worse][+1e-9", "a billionth, against rounding"),
        ("while(l>[1&&paying", "every dungeon's last level is far above 1"), ("while(l[>1&&paying", "the same"),
        ("typical(l))[<M.experience.worth-1e-9", "a billionth, against rounding"), ("if(l[<=g.none", "at level 5 the next step gives 0 too"),
        ("put('boss',!h[&&f.adds?", "only picks a name"),
        ("perLevel*l)*(n[<0?", "at the player's own level both rules give the same"), ("perLevel*l)*(n<[0?", "the same"),
        ("[d.levels[0]+i,[1]", "every level as often as the others, once or twice"),
    ],
}


def breaks(code):
    """Every way to break a formula by one sign or number: (place, what stands there, what instead). What a sentence works
    out for itself (inside a template's ${...}) is left out: it is no part of the math"""
    out, stack, i = [], [], 0
    words = {i for m in WORDS.finditer(code) for i in range(*m.span())}
    while i < len(code):
        if stack and stack[-1] == "`":
            if code.startswith("${", i):
                stack.append("$")
                i += 2
            else:
                if code[i] == "`":
                    stack.pop()
                i += 2 if code[i] == "\\" else 1
            continue
        m = TOKEN.match(code, i)
        if not m:
            i += 1
            continue
        what, text = m.lastgroup, m[0]
        if what in ("tick", "open"):
            stack.append(text)
        elif what == "close":
            stack.pop()
        elif "$" not in stack and what == "op" and not (text in "+-" and code[:i].rstrip()[-1:] in "(,=<>?:&|[+-*/{;"):
            out += [(i, text, x) for x in SWAP[text]]
        elif "$" not in stack and what == "num":
            out.append((i, text, repr(float(text) + 1).removesuffix(".0")))
        i = m.end()
    return [x for x in out if x[0] not in words]


BREAK = """const vm=require('vm'),same=(a,b)=>a===b||typeof a=='number'&&typeof b=='number'&&Math.abs(a-b)<=2e-4*Math.max(1,Math.abs(b));
const SMALL={...SET,parties:PART=='player'?{}:SET.parties},DS=PART=='player'?[]:DUNGEONS,PL=['readiness','power','gear','pace','colors','measured'],MINE=k=>k=='edges'||LAWS.find(x=>x.id==k).part==PART;
const text=x=>JSON.stringify(x),X=EXAMPLES.filter(e=>PL.includes(e.chapter)==(PART=='player'));
const go=(pl,pa)=>{const A=askTome(N,pl,pa,DS),out={};const R=A.results(SMALL);out.r=R;return A};
const base=askTome(N,PLAYER,PARTY,DS),R0=base.results(SMALL),E0=text(X.map(e=>base.ask[e.chapter](e.in))),SOON=['most','slots-sliders','steps','shares','alone','experience'],names=[...new Set([...SOON,...Object.keys(base.LAWS)])].filter(MINE);
globalThis.notice=(pl,pa)=>{const A=askTome(N,pl,pa,DS);if(PART=='party'&&text(X.map(e=>A.ask[e.chapter](e.in)))!=E0)return'example';
const R=A.results(SMALL);for(const v in R0)for(const c in R0[v])if(!same(R0[v][c],R[v]?.[c]))return'result';
if(text(X.map(e=>A.ask[e.chapter](e.in)))!=E0)return'example';
for(const k of names){const b=A.laws(150,[k])[k];if(b.some(x=>x[1]==null))return'law '+k}return null};
return CHANGES.map(([i,was,now])=>{const s=PART=='player'?PLAYER:PARTY,m=s.slice(0,i)+now+s.slice(i+was.length);globalThis.ARGS=PART=='player'?[m,PARTY]:[PLAYER,m];
try{return vm.runInThisContext('notice(...ARGS)',{timeout:1500})}catch(e){return e.code=='ERR_SCRIPT_EXECUTION_TIMEOUT'?'never ends':'error'}})"""


def formula_runs(part):
    return lambda changes: tome_draft.asked(BREAK, PART=part, CHANGES=changes, SET=tome_draft.the_set(NUMBERS, HAND), EXAMPLES=EXAMPLES,
                                            LAWS=HAND["laws"], **BOOK)


for part in ("player", "party"):
    code = tome.math(part)
    changes = breaks(code)
    seen = side_by_side(changes, formula_runs(part))
    line = lambda i: (code[max(0, i - 60):i] + "[" + code[i:i + 45]).replace("\n", " ")
    left = [(a, b, line(i)) for (i, a, b), s in zip(changes, seen) if s is None]
    check(not (x := ["%s to %s: %s" % l for l in left if not any(s in l[2] for s, _ in SAME[part])]),
          "tests of the tests: %d ways to break a formula of %s.js, a check notices each" % (len(changes), part), "\n".join(x))
    check_eq([s for s, _ in SAME[part] if not any(s in l[2] for l in left)], [],
             "tests of the tests: the %d breaks of %s.js known to change nothing still change nothing" % (len(SAME[part]), part))

# ------------------------------------------------------------------------------------------------------------------
# 9. The written formulas (docs/tome/formulas.json, the chapter All formulas): worked out from what is written alone they give
# what player.js and party.js give, which the add-on is compared with; each is written once, after what it takes; every number
# of the math is in one; and one sign, number or limit of theirs changed is noticed
FORMULAS = tome.formulas()
WRITTEN = dict(BOOK, WF=FORMULAS, TEXT=tome.source("formulas.js"))
wrong = tome_draft.asked(ASKED + "return A.written(WF,TEXT).differs(200)", **WRITTEN)
check(wrong == [], "written formulas: 200 questions of every chapter and every dungeon, the same answers as the book's math", json.dumps(wrong[:2], ensure_ascii=False)[:900])
# every name a formula uses, every number and every number typed, in order; what a sum goes through and what a formula is given are its own
found = tome_draft.asked("""const {readFormula}=new Function(TEXT+'\\nreturn{readFormula}')(),out=[];
for(const s of WF.sections)for(const f of s.formulas){const names=f.names||[f.name],l=[],put=x=>x!=null&&(Array.isArray(x)?x.forEach(put):typeof x=='object'?Object.values(x).forEach(put):l.push(x));put(f.is||f.rows);
const o={names,of:f.of||[],value:f.value||null,uses:[],calls:[],paths:[],typed:[],own:[...(f.of||[])]};
const walk=t=>{if(Array.isArray(t?.[0]))return t.forEach(walk);if(!Array.isArray(t)){if(t&&typeof t=='object'){if(t.path||t.from)o.own.push(t.of);else o.uses.push(t.of);if(t.path)o.paths.push(t.path);[t.when,t.what,t.which,t.from,t.to].forEach(walk)}return}
if(t[0]=='name'){(t[2]?o.calls:o.uses).push(t[2]?[t[1],t[2].length]:t[1]);t[2]?.forEach(walk);return}if(t[0]=='number'){o.paths.push(t[1]);const m=/\\[(.*)\\]/.exec(t[1]);if(m)o.uses.push(m[1]);return}if(t[0]=='typed')return o.typed.push(t[1]);t.slice(1).forEach(walk)};
l.forEach(x=>walk(readFormula(x)));if(f.by)o.uses.push(f.by);out.push(o)}return out""", WF=FORMULAS, TEXT=WRITTEN["TEXT"])
INPUTS = [n for names in FORMULAS["inputs"].values() for n in names]
defined, early, twice = {}, [], []
POINTS = {"x\u2081", "x\u2082", "y\u2081", "y\u2082", "y of the nearest point"}          # a curve's and a row's own
for f in found:
    twice += [n for n in f["names"] if n in defined or n in INPUTS]
    here = dict(defined, **{n: 0 for n in f["names"]}) if len(f["names"]) > 1 else defined
    early += [(f["names"][0], n) for n in f["uses"] if n not in INPUTS and n not in f["own"] and n not in POINTS and here.get(n) != 0]
    early += [(f["names"][0], n) for n, given in f["calls"] if defined.get(n) != given]
    defined.update({n: len(f["of"]) for n in f["names"]})
check_eq(twice, [], "written formulas: each is written once, and none has the name of something read")
check_eq(early, [], "written formulas: a formula takes only what stands above it, what is read, or what it is given")
used = {n for f in found for n in f["uses"] + [c[0] for c in f["calls"]]}
check_eq(sorted(set(INPUTS) - used), [], "written formulas: everything named as read is in a formula")
ENDS = {f["names"][0] for f in found if f["value"]} | {"Curve", "Row", "Minutes they span"}
check_eq(sorted(set(defined) - used - ENDS), [], "written formulas: every one is taken by another or gives a value of the chain")
check_eq(sorted(set(VALUES) - set(OUTSIDE) - {f["value"] for f in found}), [], "written formulas: every value of the chain has its formula")
IN_NONE = {"player.measured.every.framerate": "how often the game is read, no result is worked out with it", "player.measured.every.latency": "the same"}
paths = {re.sub(r"\.\[.*", "", p) for f in found for p in f["paths"]}
held = lambda p: any(p == x or p.startswith(x + ".") for x in paths)  # noqa: E731
check_eq([p for p, _ in leaves(NUMBERS) if not held(p) and p not in IN_NONE], [], "written formulas: every number of the math is in one")
check_eq([p for p in IN_NONE if held(p)], [], "written formulas: the ones known to be in none are in none")
check_eq(sorted({n for f in found for n in f["typed"]} - {0, .5, 1, 10, 60, 90, 99, 100}), [],
         "written formulas: no number of the math is typed: only 0, a half and 1, 60 minutes, 99 and 100, the levels a limit is given at (10, 60) and 90, where the search ends")
check_eq([c for c in MATH if "formula:()=>B.formula(" not in tome.chapter(c)[2]], ["colors"],
         "written formulas: every chapter with math has its own from here; When a value turns red has a table of them")

TURNS = {"+": ["−"], "−": ["+"], "×": ["÷"], "÷": ["×"], "^": ["×"], "<": ["≤", ">"], "≤": ["<", "≥"], ">": ["≥", "<"], "≥": [">", "≤"], "=": ["≠"], "≠": ["="],
         " and ": [" or "], " or ": [" and "], "not ": [""], "max(": ["min("], "min(": ["max("], "highest(": ["lowest("], "lowest(": ["highest("], "count(": [], "⌊": [], "⌈": []}
NAMES_ = re.compile(r"\[[^\]]+\]|\{[^}]+\}|'[^']*'")


def turned(text):
    """The text with one sign, limit or number changed, every way"""
    kept_, out = [(m.start(), m.end()) for m in NAMES_.finditer(text)], []
    free = lambda i: not any(a <= i < b for a, b in kept_)  # noqa: E731
    for sign, others in TURNS.items():
        for m in re.finditer(re.escape(sign), text):
            if free(m.start() + (sign[0] == " ")):
                out += [text[:m.start()] + x + text[m.end():] for x in others]
    if "⌊" in text or "⌈" in text:
        out.append(text.translate(str.maketrans("⌊⌋⌈⌉", "⌈⌉⌊⌋")))
    out += [text[:m.start()] + "(%s + 1)" % m[0] + text[m.end():] for m in re.finditer(r"(?<![\w.])\d+(\.\d+)?", text) if free(m.start())]
    out += [text[:m.start()] + "(%s + 1)" % m[0] + text[m.end():] for m in NAMES_.finditer(text) if m[0][0] == "{" and " in " + m[0] not in text
            and not re.search(r"curve\([^,]*, $|row\([^,]*, $|nth\($", text[:m.start()])]
    return out


def spots(v, way=()):
    if isinstance(v, str):
        return [(way, v)]
    return [x for k, c in (v.items() if isinstance(v, dict) else enumerate(v or [])) for x in spots(c, way + (k,))]


CHANGED = [(s.get("chapter", ""), [i, j, part, *way], new, (f.get("name") or f["names"][0], old))
           for i, s in enumerate(FORMULAS["sections"]) for j, f in enumerate(s["formulas"]) for part in ("is", "rows") if part in f
           for way, old in spots(f[part]) for new in turned(old)]
unseen = side_by_side(CHANGED, lambda jobs: tome_draft.asked(ASKED + """return JOBS.map(([c,way,now])=>{const F=JSON.parse(JSON.stringify(WF));let o=F.sections[way[0]].formulas[way[1]];const w=way.slice(2),z=w.pop();for(const k of w)o=o[k];o[z]=now;
try{return A.written(F,TEXT).differs(60,1,c).length}catch(e){return 1}})""", JOBS=[x[:3] for x in jobs], **WRITTEN))
# a change that gives the same: the formula, the text it leaves, and why
SAME_WRITTEN = [
    ("Curve", "[x\u2081] ≤ [x] and [x] < [x\u2082]", "on a point both lines give the point"),
    ("The highest gray enemy", "[level] < {party.gray.none}", "at level 5 the next line gives 0 too"),
    ("The highest gray enemy", "[level] < {party.gray.steps.0.to}", "at level 39 both lines give 31"),
    ("The highest gray enemy", "[level] ≤ ({party.gray.steps.0.to} + 1)", "at level 40 both lines give 31"),
    ("A dungeon’s last level", "last([l] from (1 + 1) to {party.experience.maxLevel}: [Share that pays]([l], [l]) ≥ {party.experience.worth})", "with none it is 1 as well"),
    ("The party’s level on the scale", "edge([l] from 1 to 90: [Fight against party]([The fight that decides], [Typical party]([l])) < [Fight against party]([The fight that decides], [All seats]))", "the edge itself, a point on a line without steps"),
    ("The level a fight needs", "edge([l] from 1 to 90: [Score of a fight]([Enemies], [Typical party]([l])) > {player.readinessColors.green})", "the same"),
    ("The first green level", "first([l] from 1 to {party.experience.maxLevel}: [Score of both fights]([Typical party]([l])) > {player.readinessColors.green})", "no fight gives exactly 80 at a whole level"),
    ("The first green level", "first([l] from 1 to ({party.experience.maxLevel} + 1): [Score of both fights]([Typical party]([l])) ≥ {player.readinessColors.green})", "the last level, at most 60, is the lower one then"),
    ("A kill alone", "[enemy] ≤ [level]", "at the player's own level both lines give the full experience"),
    ("Enemies of a level", "(1 + 1)", "as many of every level, however many"),
]
left = [(x[3][0], x[2]) for x, n in zip(CHANGED, unseen) if not n]
check_eq([x for x in left if x not in [(a, b) for a, b, _ in SAME_WRITTEN]], [], "tests of the tests: %d ways to break a written formula, the comparison notices each" % len(CHANGED))
check_eq([x[:2] for x in SAME_WRITTEN if x[:2] not in left], [], "tests of the tests: the ones known to change nothing still change nothing")

# ------------------------------------------------------------------------------------------------------------------
# 10. The commands (scripts/tome_draft.py)
TEXT = tome.source("numbers.json")
check_eq([p for p, n in PATHS if tome_draft._put(TEXT, p.split("."), n) != TEXT], [],
         "draft: a number is written where it stands, every other byte of numbers.json as it was")
bumped = json.loads(tome_draft._put(TEXT, "player.score".split(".")[:1] + ["split", "power"], 61))
check(bumped["player"]["split"]["power"] == 61, "draft: and a moved one arrives", bumped["player"]["split"])
cases = {c: tome_draft.blind_cases(c, 5) for c in MATH}
check(all(len(v) == 5 and all(q["in"] and q["out"] for q in v) for v in cases.values()), "blind rebuild: every chapter with math has questions",
      [c for c, v in cases.items() if len(v) != 5])
wrong = tome_draft.compared("pace", "const answer = q => ({ minutes: 0, pace: 100 })", 50)
right = tome_draft.compared("readiness", """const answer = q => { const x = q.power * (q.pace / 100) ** (40 / 60), n = Math.round(x);
const shown = n == 100 && (x < 100 - 1e-9 || !q.everythingKnown) ? 99 : n == 0 && x > 0 ? 1 : n;
return { shown, phrase: %s.filter(p => shown >= p[0]).pop()[1], color: shown >= 80 ? "green" : shown >= 50 ? "orange" : "red" } }"""
                            % json.dumps(NUMBERS["player"]["phrases"]))
check(len(wrong) > 10 and right == [], "blind rebuild: a wrong formula is told from a right one", (len(wrong), right[:1]))
if tome_draft.BROWSER:
    brief = tome_draft.blind("start-level")
    check("Formula: " in brief and "given.score(" in brief and "const " not in brief.replace("`const answer", "") and '"start"' not in brief,
          "blind rebuild: its page has the words and the questions, no code and no answer")
    # a draft that moves one number: the page says so, opens with no error, and comes before the book
    typical = NUMBERS["party"]["typical"]["power"]
    real, tome.source = tome.source, lambda n: tome_draft._put(TEXT, ["party", "typical", "power"], typical - 8) if n == "numbers.json" else real(n)
    try:
        data = tome_draft.draft("A test, <b>80</b>", "HEAD", "The lead\n# A heading\nA line", 50)
        page = tome_draft.draft_page(data)
    finally:
        tome.source = real
    said = tome_draft.opened(page, """;const e=[];addEventListener('error',x=>e.push(x.message));show();const o=document.createElement('script');o.type='application/json';
o.id='report';o.textContent=JSON.stringify({open:open?.id,first:LIST[0].id,text:$('dr').innerText,h1:document.querySelector('h1').textContent,errors:e}).replace(/</g,'\\u003c');document.body.append(o);""")
    check_eq(data["numbers"], [["party.typical.power", typical, typical - 8]], "draft: the page's data names the number that moved")
    check(any(d["start"][0] < d["start"][1] for d in data["dungeons"]) and data["moves"] and any(e.get("gives") for e in data["examples"]),
          "draft: with the starts that move, what moves by value, and the examples that give something else now")
    check(said["errors"] == [] and said["open"] == said["first"] == "draft" and said["h1"] == "A test, <b>80</b>"
          and all(x in said["text"] for x in ("A heading", "Power of a typical player", "What moves", "Deadmines")),
          "draft: its page opens first in the book and shows all of it", str(said)[:300])
    check("const KEY='tome-draft-" in page and "<title>Draft: A test, &lt;b&gt;80&lt;/b&gt;</title>" in page, "draft: it keeps its own numbers between visits, and says draft")
