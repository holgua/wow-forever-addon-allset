"""The tome janitor's calculations (.claude/skills/tome-janitor/SKILL.md; Holger, 25 Dec 2026: "make sure that the math is
entirely clean and elegant and in itself correct throughout the whole tome"): which chapter tonight, what its numbers and
steps do, and the proof that a simpler formula gives the same results.

  python scripts/tome_janitor.py next <folder> <model>      tonight's chapter with its findings, or "skip: <why>"
  python scripts/tome_janitor.py question <chapter>         what a fresh Claude gets to work out its own formula: the question
                                                            and the numbers, none of the book's formula and none of its words
  python scripts/tome_janitor.py question <chapter> <answer.js>   where its answers differ from the book's
  python scripts/tome_janitor.py look <chapter>             what one step of each input does, what 10% on each number does,
                                                            the numbers written into the formulas, and what the chapter
                                                            says or draws that stands somewhere else too
  python scripts/tome_janitor.py same [ref]                 whether this folder's math gives what the edition at ref
                                                            (origin/main) gives, and whether it is simpler
  python scripts/tome_janitor.py add <folder> <chapter> <kind> "<what>"       a new finding; kind: same (the results stay) or
                                                            moves (a result moves, so Holger decides): then what is the id of
                                                            its question in docs/tome/questions.json, the only list of them
  python scripts/tome_janitor.py note <folder> <id> <status> "<why>"          a finding's new state: open, asked, yes, done, dropped
  python scripts/tome_janitor.py seen <folder> <chapter> <model> <file> ...   after the night's work: the chapter as it is now, and
                                                            the add-on's files its sentences were compared with

The folder holds findings.json and seen.json: /mnt/project-files/tome-janitor.
"""
import datetime
import json
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tome  # noqa: E402
import tome_draft  # noqa: E402

REPOSITORY = "repos/holgua/wow-forever-addon-allset"
MATH = ("docs/tome/", "docs/dungeons/")      # an open pull request that changes one of these: somebody else is at the math
KINDS, STATES = ("same", "moves"), ("open", "asked", "yes", "done", "dropped")
WAITING = 3                                  # so many questions unanswered, and no night asks another
PLAYERS = ("readiness", "power", "gear", "pace", "colors")        # the chapters asked about a whole player


# ----- What the book is asked -----

# MAKE[chapter]() is one random question as checks.js' ask takes it; no dungeon's facts in it, so a corrected fact is no change
LAB = """const A=askTome(N,PLAYER,PARTY,DUNGEONS),z=A.dice(SEED),pick=l=>[[l+z.int(-3,7),z.int(80,400)],...(z.is(.4)?[[l+z.int(-3,5),z.int(40,200)]]:[])];
const kills=a=>[...Array(z.int(1,6)).keys()].map(k=>[a+k,z.int(1,60)]),person=()=>A.somebody(z);
const MAKE={readiness:person,power:person,gear:person,pace:person,colors:person,
impact:()=>{const l=z.int(8,60),ms=A.party(z,l);return{member:ms[0],members:ms,fight:pick(l)}},
'boss-power':()=>{const l=z.int(8,60);return z.is(.3)?{level:l,adds:z.int(0,4)}:{level:l,counted:{health:z.int(10,80)/10,damage:z.int(5,40)/10,control:z.int(0,6)/10,helpers:[...Array(z.int(0,3))].map(()=>({level:l-z.int(0,3),n:z.int(1,4),power:z.int(10,100)}))}}},
score:()=>{const l=z.int(8,58);return{members:A.party(z,l,z.int(1,5)),pull:pick(l),boss:pick(l),...(z.is(.3)?{}:{kills:kills(l-z.int(0,9))})}},
'start-level':()=>{const l=z.int(8,55);return{pull:pick(l),boss:pick(l),last:z.int(20,60)}},
experience:()=>{const k=z.int(0,2),l=z.int(8,55);return k==0?{level:z.int(1,60)}:k==1?{kills:kills(l)}:{kills:kills(l),levels:[0,1,2,3,4].slice(0,z.int(1,5)).map(()=>Math.min(60,l+z.int(-2,12)))}},
runs:()=>{const l=z.int(5,55);return z.is(.3)?{level:l,enemy:Math.max(1,l+z.int(-14,8))}:{perRun:z.int(20,300),kills:kills(l),levels:[l,l+z.int(0,4)],quests:z.is(.2)?0:z.int(0,60000),others:[...Array(z.int(0,4))].map(()=>{const s=l+z.int(-5,4);return[s,s+z.int(0,8)]})}},
measured:()=>{const k=z.int(0,3),f=z.int(18,165),h=z.int(400,200000),time=(low,most)=>[...Array(z.int(1,4))].map(()=>[z.int(5,200),z.int(low,most),...(z.is(.3)?[z.one(['loading','afk','still'])]:[])]);
return k==0?{durability:[z.int(0,f),f]}:k==1?{experience:[z.int(0,h),h,z.int(0,h)]}:k==2?{framerate:time(4,120),cap:z.one([8,30,60])}:{latency:time(20,900)}}};
// a chapter newer than this list is asked its questions of the blind rebuild
const told=(L,C,n,qs)=>MAKE[C]?(qs??[...Array(n)].map(()=>MAKE[C]())).map(q=>L.ask[C](q)):L.cases(C,n).map(q=>q.out);
"""

READ = """;const LJ={},GJ=B.sets();for(const x of LIST)if(x.formula){B.go(x.id);show();const d=document.createElement('div'),f=document.createElement('div');d.innerHTML=x.words();f.innerHTML=x.formula();
LJ[x.id]={title:x.title,question:x.question,formula:f.textContent,words:d.textContent,numbers:(x.uses||[]).map(id=>{const g=GJ.find(g=>g.id==id);
return{title:g.title,rows:g.rows.map(r=>[r.path,`${r.label}: ${B.show(B.get(r.path),r.unit)}`])}})}}
const RJ=document.createElement('script');RJ.type='application/json';RJ.id='report';RJ.textContent=JSON.stringify(LJ).replace(/</g,'\\\\u003c');document.body.append(RJ);"""


def chapters():
    """The chapters with math, in the book's order"""
    math = tome_draft.checks()["chain"]
    return [c for part in json.loads(tome.source("contents.json")) for c in part["chapters"] if c in math]


def read():
    """What the open book says in each chapter with a formula"""
    return tome_draft.opened(tome.page_html(), READ)


def lab(script, seed=4242, **given):
    return tome_draft.asked(LAB + script, SEED=seed, **dict(tome_draft.book(), **given))


def leaves(v, path=()):
    """Every number of a piece of the numbers: (path, value); a long list (a table of the game's) counts as one"""
    if isinstance(v, bool) or not isinstance(v, (int, float, dict, list)):
        return []
    if isinstance(v, (int, float)) or isinstance(v, list) and len(v) > 20:
        return [(path, v)]
    return [x for k, c in (v.items() if isinstance(v, dict) else enumerate(v)) for x in leaves(c, path + (str(k),))]


def numbers_of(said):
    """The numbers behind a chapter, by path"""
    found = {}
    for path in [r[0] for g in said["numbers"] for r in g["rows"]]:
        v, keys = tome.numbers(), tuple(path.split("."))
        for k in keys:
            v = v[int(k) if isinstance(v, list) else k]
        found.update(leaves(v, keys))
    return found


def part_of(said):
    """player or party: the part of the math whose numbers a chapter stands on"""
    return next(iter(numbers_of(said)), ("player",))[0]


# ----- Tonight's chapter -----

def what_of(finding, questions):
    """What a finding says: one that moves a result is a question of the book's (docs/tome/questions.json), named by its id"""
    q = next((q for q in questions if q["id"] == finding["what"]), None)
    return finding["what"] if finding["kind"] == "same" else " ".join([q["id"] + ":"] + [q[k] for k in ("asks", "now", "then", "notes") if k in q]) if q else (
        "%s: no longer among the open questions, so it was answered: note it done or dropped" % finding["what"])


def print_of(chapter, said):
    """A chapter as it is: its words, its numbers and what it answers. A shorter formula with the same answers is the same print"""
    answers = lab("return told(A,C,200)", C=chapter)
    rounded = json.loads(json.dumps(answers), parse_float=lambda x: float("%.6g" % float(x)))
    return tome_draft.print_of([said["formula"], said["words"], [[".".join(p), v] for p, v in sorted(numbers_of(said).items())], rounded])


def code_of(files):
    """The add-on's files a chapter was compared with, as they are, without their comments"""
    read_ = lambda f: open(os.path.join(tome.REPO, f), encoding="utf-8").read() if os.path.exists(os.path.join(tome.REPO, f)) else ""
    return tome_draft.print_of([[f, re.sub(r"--.*", "", read_(f)).split()] for f in sorted(files)])


def stored(folder, name, empty):
    path = os.path.join(folder, name)
    return json.load(open(path, encoding="utf-8")) if os.path.exists(path) else empty


def store(folder, name, v):
    with open(os.path.join(folder, name), "w", encoding="utf-8") as f:
        f.write(json.dumps(v, ensure_ascii=False, indent=1) + "\n")


def at_the_math():
    """The open pull requests that change the math, drafts too"""
    def get(path):
        ran = subprocess.run(["gh", "api", path], capture_output=True, text=True)
        if ran.returncode:
            sys.exit("gh api %s: %s" % (path, ran.stderr.strip()[:200]))
        return json.loads(ran.stdout)
    return ["#%d" % pr["number"] for pr in get(REPOSITORY + "/pulls?state=open&per_page=100")
            if any(f["filename"].startswith(MATH) for f in get("%s/pulls/%d/files?per_page=100" % (REPOSITORY, pr["number"])))]


def tonight(order, findings, seen, model, prints, busy=(), codes=code_of):
    """(chapter, why) or (None, why): first what Holger said yes to, then the open findings, then what changed. prints: chapter
    to its print, asked only when it comes to that; codes: the add-on's files to theirs"""
    if busy:
        return None, "open pull requests change the math (%s)" % ", ".join(busy)
    by = lambda test: [c for c in order if any(f["chapter"] == c and test(f) for f in findings)]
    full = sum(f["state"] == "asked" for f in findings) >= WAITING
    for why, found in (("Holger said yes", by(lambda f: f["state"] == "yes")),
                       ("an open finding", by(lambda f: f["state"] == "open" and (f["kind"] == "same" or not full)))):
        if found:
            return found[0], why
    for why, new in (("never looked at", lambda c: c not in seen), ("it changed", lambda c: seen[c]["print"] != prints(c)),
                     ("another Claude model", lambda c: seen[c]["model"] != model),
                     ("its code in the add-on changed", lambda c: seen[c]["code"] != codes(seen[c]["files"]))):
        found = [c for c in order if new(c)]
        if found:
            return found[0], why
    return None, "no chapter changed" + (", and %d questions wait" % WAITING if full else "")


# ----- What its inputs and numbers do -----

STEPS = """const top={level:60,rarity:5,power:100,low:100},hold=/^(waits|kind|role)/,out={},GO=C=>MAKE[C]?[...Array(1500)].map(()=>MAKE[C]()):[];
const cells=(v,p=[])=>typeof v=='number'?[p]:v&&typeof v=='object'?Object.entries(v).flatMap(([k,x])=>cells(x,[...p,k])):[];
const flat=o=>Object.fromEntries(cells(o).map(p=>[p.join(' '),p.reduce((x,k)=>x[k],o)])),few=x=>+x.toFixed(3);
const color=o=>Object.fromEntries(Object.entries(o).map(([k,v])=>[k,A.COLORS.includes(v)?A.COLORS.indexOf(v):v]));
for(const q of GO(C)){const was=flat(color(A.ask[C](q)));for(const p of cells(q)){const key=p[p.length-1],q2=JSON.parse(JSON.stringify(q)),at=p.slice(0,-1).reduce((x,k)=>x[k],q2);
if(p[0]=='v'&&p[1]=='Bags'&&p[2]=='1')continue;at[key]=at[key]+(/^(health|damage|control)$/.test(key)?.1:1);
if(at[key]>(p[0]=='v'?A.T.S[A.at[p[1]]][5][key].max:top[key]??Infinity)||q2.levels?.[0]>q2.levels?.[1]&&C=='runs'||q2.v?.Network?.[0]>q2.v?.Network?.[1])continue;
if(p.length==1&&key=='level'&&q2.v?.Bags)q2.v.Bags[1]=q2.level;const now=flat(color(A.ask[C](q2))),name=p.map((k,i)=>/^\\d+$/.test(k)&&p[0]!='v'&&i<p.length-(p[0]=='levels'?0:1)?'each':k).join(' ');
for(const k in now){if(!(k in was)||/^(shown|parts)/.test(k))continue;const d=now[k]-was[k];if(!(Math.abs(d)>1e-9))continue;const r=(out[name]??={})[k]??={up:0,down:0,most:0};d>0?r.up++:r.down++;
if(Math.abs(d)>r.most){r.most=few(Math.abs(d));r.from=few(was[k]);r.to=few(now[k]);r.step=[at[key]-(/^(health|damage|control)$/.test(key)?.1:1),at[key]].map(few);r.example=q}}}}
return out"""

SWEEP = """const folk=[...Array(1200)].map(person),D=DUNGEONS,own=MAKE[C]&&[...Array(400)].map(()=>MAKE[C]()),near=l=>Math.max(6,Math.min(60,l+z.int(-6,6)));
const starts=D.map(d=>A.Q.start(d)),bouts=PART=='party'?[...Array(700)].map(()=>{const k=z.int(0,D.length-1);return[k,A.party(z,near(starts[k]))]}):[];
const sees=L=>PART=='player'?{score:folk.map(p=>L.player(p).readiness),colors:folk.map(p=>L.player(p).color)}:{score:bouts.map(([k,ms])=>L.Q.rate(D[k],ms).fights),greyed:bouts.map(([k,ms])=>L.Q.rate(D[k],ms).noXp),
starts:D.map(d=>L.Q.start(d)),'last levels':D.map(d=>L.Q.lastLevel(d)),runs:['Alliance','Horde'].flatMap(f=>L.Q.runsFor(f).map(r=>[r.rested.runs,r.tired.runs]))};
const said=L=>told(L,C,400,own),was=sees(A),first=said(A),same=(a,b)=>JSON.stringify(a)==JSON.stringify(b);
return PATHS.map(p=>{const r={path:p.join('.'),mean:0,most:0,moved:{},own:0};for(const f of[1.1,.9]){const n=JSON.parse(JSON.stringify(N)),at=p.slice(0,-1).reduce((x,k)=>x[k],n),k=p[p.length-1],v=at[k];
if(v===0&&f<1)continue;at[k]=Array.isArray(v)?v.map(x=>x*f):v===0?1:v*f;try{const L=askTome(n,PLAYER,PARTY,D),now=sees(L),d=now.score.map((x,i)=>Math.abs(x-was.score[i]));
r.most=Math.max(r.most,...d);r.mean=Math.max(r.mean,d.reduce((a,b)=>a+b,0)/d.length);r.own=Math.max(r.own,said(L).filter((x,i)=>!same(x,first[i])).length/first.length);
for(const s in now)if(s!='score')r.moved[s]=Math.max(r.moved[s]||0,now[s].filter((x,i)=>!same(x,was[s][i])).length)}catch(e){r.error=e.message}}return r})"""


def code(text):
    """A formula file without its comments and sentences"""
    text = re.sub(r"(?m)//.*$", "", text)
    return re.sub(r"'(?:\\.|[^'\\\n])*'|`(?:\\.|[^`\\])*`", "''", text)


def typed(text):
    """The numbers written into the formulas: each with how often, and the code around the first. 0, 1, 2 and 100 say nothing by
    themselves, and a slider's ends are no math"""
    found = {}
    for line in re.sub(r"\bR\([^()]*\)", "R", code(text)).split("\n"):
        for m in re.finditer(r"(?<![\w.$])(\d+(?:\.\d+)?|\.\d+)(?:e-?\d+)?(?![\w.])", line):
            if m[0] not in ("0", "1", "2", "100"):
                found.setdefault(m[0], []).append(line[max(0, m.start() - 45):m.end() + 25].strip())
    return [(n, len(at), at[0]) for n, at in found.items()]


SMALL = set("a an and are as at be by for from has have in is it its no not of on or so than that the their them there they this to was what when which with".split())
SHARED = ("player.js", "player-view.js", "party.js", "party-view.js", "sets.js")      # what more than one chapter shows


def said_in(name):
    """The sentences of a file of the book, each with the words that say something; one of three words says too little"""
    pieces = [x["is"] for x in tome.values().values()] if name == "checks.json" else tome_draft.prose(name)
    for s in dict.fromkeys(s.strip() for piece in pieces for s in re.split(r"(?<=[.:?!])\s+", piece)):
        words = frozenset(re.findall(r"[a-z\u2019]+", s.lower())) - SMALL
        if len(words) > 3:
            yield s, words


def repeats(chapter, others=None):
    """(how alike, the chapter's sentence, where it stands again, how it reads there): at least three of five words are the same"""
    own = "chapters/%s.html" % chapter
    here, out = list(said_in(own)), []
    alike = lambda a, b: len(a & b) / len(a | b)
    for i, (s, words) in enumerate(here):
        out += [(alike(words, w), s, own, x) for x, w in here[i + 1:]]
        for name in others or SHARED + ("checks.json",) + tuple("chapters/%s.html" % c for c in tome.chapter_ids() if c != chapter):
            out += [(alike(words, w), s, name, x) for x, w in said_in(name)]
    return sorted((x for x in out if x[0] >= .6), key=lambda x: (-x[0], x[1:]))


def drawn(chapter):
    """The pictures and boxes a chapter shares with others: {what draws it (player-view.js, party-view.js): the other chapters}"""
    def calls(c, f):
        """Whether a chapter takes f from the shared files and calls it; one of the same name may be its own"""
        js = tome.chapter(c)[2]
        return any(f in x.split(",") for x in re.findall(r"\{([\w,$]+)\}=", js)) and re.search(r"(?<![\w$])%s\(" % re.escape(f), js)
    draws = [m[1] for name in ("player-view.js", "party-view.js") for m in re.finditer(r"(?ms)^const (\w+)=(?:\([^()]*\)|\w+)=>(.*?)(?=^const |^//|^/\*|^return\{|\Z)", tome.source(name))
             if re.search(r"<(?:svg|div|i|button|label)[ >]", m[2])]
    found = {f: [c for c in tome.chapter_ids() if c != chapter and calls(c, f)] for f in draws if calls(chapter, f)}
    return {f: cs for f, cs in found.items() if cs}


def look(chapter):
    pages = read()
    said, part = pages[chapter], part_of(pages[chapter])
    steps = lab(STEPS, C=chapter)          # none for a chapter without its questions in LAB
    lines = ["# %s, %s" % (chapter, said["title"]), "", "## One step of each input: the most a result moves", ""]
    for name, results in steps.items():
        for k, r in sorted(results.items(), key=lambda x: -x[1]["most"])[:4]:
            both = ", up %d times and down %d" % (r["up"], r["down"]) if r["up"] and r["down"] else ""
            lines.append("- %s, %s to %s: %s %s to %s%s" % (name, *r["step"], k, r["from"], r["to"], both))
    book, mine = tome.numbers(), set(numbers_of(said))
    grouped = {p for x in pages.values() for p in numbers_of(x)}
    paths = [(part,) + p for p, _ in leaves(book[part]) if p[0] != "phrases" and ((part,) + p in mine or (part,) + p not in grouped)]
    lines += ["", "## Each number 10%% up and down: %s" % ("Readiness of 1,200 players" if part == "player" else "the score of 700 parties"), ""]
    for r in sorted(lab(SWEEP, C=chapter, PATHS=paths, PART=part), key=lambda r: r["most"]):
        if tuple(r["path"].split(".")) not in mine and not r["own"]:
            continue                       # it has no slider, so it stands with no chapter: this one doesn't use it
        moved = "at most %.2f, on average %.3f" % (r["most"], r["mean"]) if r["most"] >= .005 else "none"
        lines.append("- %s: %s; this chapter answers otherwise in %.1f%%%s%s" % (
            r["path"], moved, 100 * r["own"], "".join("; %s: %d" % x for x in r["moved"].items() if x[1]),
            "; " + r["error"] if "error" in r else ""))
    lines += ["", "## Numbers written into %s.js" % part, ""] + ["- %s, %d times, first in `%s`" % x for x in typed(tome.source(part + ".js"))]
    lines += ["", "## Said here and somewhere else, the most alike first", ""] + ["- %d%%: \"%s\"\n  %s: \"%s\"" % (100 * n, s, where, x) for n, s, where, x in repeats(chapter)]
    lines += ["", "## Drawn here and in other chapters", ""] + ["- %s: %s" % (f, ", ".join(cs)) for f, cs in drawn(chapter).items()]
    return "\n".join(lines), steps


# ----- The question, for a formula of its own -----

def question(chapter):
    """The chapter's question, the numbers behind it and what is asked: nothing of how the book answers it"""
    said, shapes, signals = read()[chapter], {}, {}
    for c in tome_draft.blind_cases(chapter, 60):
        signals.update(c["in"].get("signals") or {})
        shapes.setdefault((str(sorted(c["in"])), str(c["in"].get("signal")), str(sorted(c["out"]))), c)
    lines = ["# %s" % said["title"], "", said["question"], "", "## The numbers there are", ""]
    for g in said["numbers"]:
        lines += ["### " + g["title"]] + ["- " + r[1] for r in g["rows"]]
    part = part_of(said)
    own = {k: v for k, v in tome.numbers()[part].items() if k != "phrases"}
    lines += ["", "Every number of this part of the book, this chapter's or not:", "", "```", json.dumps(own), "```", "", "## What is asked", "", "Write `const answer = (input, given) => ({ ... })` in plain JavaScript. It gets inputs like these "
              "and gives an object with the names listed, not rounded.", ""]
    for c in shapes.values():
        lines += ["- input `%s`" % json.dumps(c["in"], ensure_ascii=False), "  gives " + ", ".join("`%s`" % k for k in c["out"])]
    lines += ["", "Every signal there can be, with its readings: `%s`" % json.dumps(signals, ensure_ascii=False)] if signals else []
    lines += ["", tome_draft.NAMES[chapter]] if chapter in tome_draft.NAMES else []
    if chapter in tome_draft.GIVEN:
        lines += ["", "What other chapters work out is given as functions:", tome_draft.GIVEN[chapter]]
    return "\n".join(lines) + "\n"


# ----- The proof -----

def simple(numbers, texts):
    """How much there is to know: the numbers, the special cases and the functions of the formulas"""
    js = code("\n".join(texts))
    count = lambda x: len(re.findall(x, js))
    size = sum(len(v) if isinstance(v, list) else 1 for _, v in leaves(numbers))
    return {"numbers": size, "special cases": count(r"\?(?![.?])") + count(r"\bif\b") + count(r"\bMath\.(?:min|max)\b"),
            "functions": count(r"=>"), "signs": len(re.sub(r"\s", "", js))}


def differ(a, b, path=""):
    """The first place where two results aren't the same; a number may differ by what a computer's rounding does"""
    if isinstance(a, (int, float)) and isinstance(b, (int, float)) and not isinstance(a, bool) and not isinstance(b, bool):
        return None if abs(a - b) <= 1e-7 * max(1, abs(a)) else "%s: %s to %s" % (path, a, b)
    if isinstance(a, dict) and isinstance(b, dict):
        alone = sorted(set(a) ^ set(b))
        return "%s: only one of them has %s" % (path, ", ".join(alone[:3])) if alone else next(
            (d for d in (differ(a[k], b[k], ("%s %s" % (path, k)).strip()) for k in a) if d), None)
    if isinstance(a, list) and isinstance(b, list) and len(a) == len(b):
        return next((d for d in (differ(x, y, ("%s %d" % (path, i)).strip()) for i, (x, y) in enumerate(zip(a, b))) if d), None)
    return None if a == b else "%s: %s to %s" % (path, a, b)


ANSWERS = """const A=askTome(N,PLAYER,PARTY,DUNGEONS),tell=(f,q)=>{try{return f(q)}catch(e){return'error: '+e.message}};
return{results:A.results(SET),players:FOLK.map(p=>tell(A.player,p)),asked:Object.fromEntries(Object.entries(ASKS).map(([c,l])=>[c,l.map(q=>tell(A.ask[c],q))])),
parties:BOUTS.map(q=>tell(A.ask.score,q)),questions:Object.fromEntries(CHAPTERS.map(c=>[c,A.cases(c,MANY/10)]))}"""


def same(ref="origin/main", new=None, many=3000):
    """(the places where a result differs, what was compared, simple before, simple after). new: the book to prove, this
    folder's when left out; many: how many random players and parties"""
    hand, new = tome_draft.checks(), new or tome_draft.book()
    with tome_draft.edition_at(ref):
        old, order = tome_draft.book(), chapters()
    order = [c for c in chapters() if c in order]          # a chapter written since has nothing to be the same as
    given = lab("""const D=DUNGEONS;return{FOLK:[...Array(MANY)].map(person),ASKS:Object.fromEntries(CHAPTERS.filter(c=>MAKE[c]&&!FULL.includes(c)).map(c=>[c,[...Array(MANY/2)].map(()=>MAKE[c]())])),
BOUTS:[...Array(MANY)].map(()=>{const d=z.one(D);return{dungeon:d.id,members:A.party(z,Math.max(6,Math.min(60,A.Q.lastLevel(d)-z.int(-3,16))),z.int(1,5))}})}""",
                seed=20261225, MANY=many, CHAPTERS=order, FULL=PLAYERS, **new)
    ask = lambda b: tome_draft.asked(ANSWERS, SET=tome_draft.the_set(b["N"], hand), MANY=many, CHAPTERS=order, **given, **b)
    now, after = ask(new), simple(new["N"], [new["PLAYER"], new["PARTY"]])
    with tome_draft.edition_at(ref):
        was, before = ask(old), simple(old["N"], [old["PLAYER"], old["PARTY"]])
    out = []
    for what in was:
        pairs = was[what].items() if isinstance(was[what], dict) else enumerate(was[what])
        for k, x in pairs:
            y = now[what].get(k) if isinstance(now[what], dict) else now[what][k]
            d = str(y) if str(y).startswith("error: ") else differ(x, y)       # a question that breaks proves nothing
            if d:
                out.append("%s, %s: %s" % (what, k, d))
    count = "%s results of the fixed set and all dungeons, {0:,} players, {0:,} parties in a dungeon, %s questions".format(many) % (
        "{:,}".format(sum(map(len, now["results"].values()))), "{:,}".format(many // 2 * len(given["ASKS"]) + many // 10 * len(order)))
    return out, count, before, after


def simpler(before, after):
    """At least one number, special case or function fewer, all together, and no more formula to read than 300 signs for it"""
    less = sum(before[k] - after[k] for k in ("numbers", "special cases", "functions"))
    return less > 0 and after["signs"] - before["signs"] <= 300


def main(argv):
    what, rest = (argv or [""])[0], argv[1:]
    if what == "next" and len(rest) == 2:
        folder, model = rest
        findings, seen, said, asked = stored(folder, "findings.json", []), stored(folder, "seen.json", {}), {}, {}

        def prints(c):
            said.update(said or read())
            asked[c] = asked.get(c) or print_of(c, said[c])
            return asked[c]
        chapter, why = tonight(chapters(), findings, seen, model, prints, at_the_math())
        print("%s: %s" % (chapter or "skip", why))
        for f in findings:
            if f["state"] == "asked" or chapter == f["chapter"] and f["state"] != "done":
                print("- %d, %s, %s, %s: %s%s" % (f["id"], f["chapter"], f["kind"], f["state"], what_of(f, tome.questions()), " (%s)" % f["why"] if f.get("why") else ""))
        return 0
    if what in ("question", "look") and rest and rest[0] in chapters():
        if what == "look":
            text, steps = look(rest[0])
            path = os.path.join(tome.REPO, "_tome", "look-%s.json" % rest[0])
            os.makedirs(os.path.dirname(path), exist_ok=True)
            json.dump(steps, open(path, "w", encoding="utf-8"), ensure_ascii=False)
            print(text + "\n\nThe player or party behind each step: %s" % path)
        elif len(rest) == 1:
            print(question(rest[0]), end="")
        else:
            wrong = tome_draft.compared(rest[0], open(rest[1], encoding="utf-8").read())
            print("%d of 200 answers differ from the book's" % len(wrong))
            for q, book, got in wrong[:5]:
                print("- %s\n  the book: %s\n  the answer: %s" % tuple(json.dumps(x, ensure_ascii=False) for x in (q, book, got)))
        return 0
    if what == "same" and len(rest) <= 1:
        out, count, before, after = same(*rest)
        print("%s: %s" % ("%d differ" % len(out) if out else "All the same", count))
        print("\n".join("- " + x[:300] for x in out[:15]))
        print("; ".join("%s: %d to %d" % (k, before[k], after[k]) for k in before))
        print("simpler" if simpler(before, after) else "not simpler")
        return 0 if not out and simpler(before, after) else 1
    today = datetime.date.today().isoformat()
    if what == "add" and len(rest) == 4 and rest[1] in chapters() and rest[2] in KINDS:
        if rest[2] == "moves" and (rest[3], rest[1]) not in [(q["id"], q["chapter"]) for q in tome.questions()]:
            sys.exit("no question %s of the chapter %s in docs/tome/questions.json: write it there first" % (rest[3], rest[1]))
        findings = stored(rest[0], "findings.json", [])
        findings.append(dict(id=max([f["id"] for f in findings] or [0]) + 1, chapter=rest[1], kind=rest[2], state="open", since=today, what=rest[3]))
        store(rest[0], "findings.json", findings)
        print("finding %d" % findings[-1]["id"])
        return 0
    if what == "note" and len(rest) == 4 and rest[2] in STATES:
        findings = stored(rest[0], "findings.json", [])
        found = [f for f in findings if str(f["id"]) == rest[1]]
        if not found:
            sys.exit("no finding %s" % rest[1])
        found[0].update(state=rest[2], why=rest[3], since=today)
        store(rest[0], "findings.json", findings)
        return 0
    if what == "seen" and len(rest) > 3 and rest[1] in chapters() and all(os.path.exists(os.path.join(tome.REPO, f)) for f in rest[3:]):
        seen = stored(rest[0], "seen.json", {})
        seen[rest[1]] = dict(print=print_of(rest[1], read()[rest[1]]), model=rest[2], date=today, files=rest[3:], code=code_of(rest[3:]))
        store(rest[0], "seen.json", seen)
        return 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
