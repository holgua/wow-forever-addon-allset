"""The Tome of Formulae itself (docs/tome/, scripts/tome.py; Holger, 25 Dec 2026): it builds, always the same; every chapter
opens in a browser with its words, its picture and no error, at the numbers as they are and with every one of them moved;
every open question stands under the chapter it would change; every number of the math has one place on "Every number", within its slider; every tooltip
answers; a number typed into a sentence is on a list with its reason. And the testers' page: chapter 1 alone, with nothing
about dungeons in it. That the formulas are the add-on's: power_pace.py and thunder_dome.py.

Run alone: python tests/run_tests.py tome_book   (the harness: tests/harness.py; needs Chrome or Chromium)
"""
import json

from harness import *  # noqa: F401,F403

sys.path.insert(0, os.path.join(REPO, "scripts"))
import tome  # noqa: E402
import tome_draft  # noqa: E402

BROWSER = tome_draft.BROWSER
check(BROWSER is not None, "tome: a browser opens the chapters (none found: Chrome or Chromium)")

# ------------------------------------------------------------------------------------------------------------------
# 1. The parts and the build
IDS = tome.chapter_ids()
check_eq(sorted(os.listdir(os.path.join(tome.SOURCE, "chapters"))), sorted(c + ".html" for c in IDS),
         "tome: every chapter of the contents has its file, and no other file is there")
PAGE, TESTER = tome.page_html(), tome.tester_html()
check(PAGE == tome.page_html() and TESTER == tome.tester_html(), "tome: built twice, the same bytes: the checksum can be compared")
check(not re.search(r"@[A-Z_]{3,}@", PAGE + TESTER), "tome: no mark is left unfilled")
check("dungeon-data" not in TESTER and "perLevel\":" not in TESTER and "Deadmines" not in TESTER and "makeParty=(M,PYR,D)=>{\n\n};" in TESTER
      and not re.search(r"standIns|fightImpact|grayTo|json-editions|json-values|json-chain", TESTER),
      "tome: the testers' page is public, so nothing about dungeons is in it, not even the names of their formulas")


# ------------------------------------------------------------------------------------------------------------------
# 1b. What each number rests on (origins.json): every number has one mark, and a change to either is noticed
ORIGINS, NUMBERS = tome.origins(), tome.numbers()
check_eq(tome.origin_faults(ORIGINS, NUMBERS), [], "tome: every number of the math has one mark with its reason, for the value it has")
copy = lambda v: json.loads(json.dumps(v))  # noqa: E731


def planted(change):
    entries, given = copy(ORIGINS), copy(NUMBERS)
    change(entries, given)
    return tome.origin_faults(entries, given)


potions = next(i for i, e in enumerate(ORIGINS) if e["name"] == "Healing potions")
for what, change, says in (
        ("a new number without a mark", lambda e, n: n["party"].update(luck=7), "party.luck has no mark"),
        ("a number that lost its entry", lambda e, n: e.pop(potions), "player.healingPotions.worth has no mark"),
        ("a number with two marks", lambda e, n: e[0]["numbers"].append("player.healingPotions.worth"), "has two marks"),
        ("a wrong mark", lambda e, n: e[potions].update(mark="measured"), "a number or its mark changed"),
        ("a mark nobody knows", lambda e, n: e[potions].update(mark="sure"), "needs one of the marks"),
        ("a number that moved under its mark", lambda e, n: n["player"]["healingPotions"].update(worth=6), "a number or its mark changed"),
        ("a number that is gone", lambda e, n: n["player"].pop("ammo"), "no number player.ammo.worth")):
    check(any(says in x for x in planted(change)), "tome: planted in a copy and found: " + what, planted(change))


# 1c. The open questions (questions.json), the only list of them
def question_faults(entries):
    """What is wrong with the questions: a chapter, a number or a word nobody knows, a name twice, a part missing"""
    have, out = tome.leaves(NUMBERS), []
    for q in entries:
        text = " ".join(q.get(k, "") for k in ("asks", "now", "then"))
        for wrong, says in ((q["chapter"] not in IDS, "no chapter " + q["chapter"]), (q["needs"] not in ("draft", "facts", "later"), "needs " + q["needs"]),
                            (q["from"] not in ("you", "janitor", "work"), "from " + q["from"]), (not all(q.get(k) for k in ("asks", "now", "then")), "a part is missing"),
                            (any(h[0] == "#" and h[1:] not in IDS for _, h in q.get("links", [])), "a link to no chapter"), (not re.fullmatch(r"20\d\d-\d\d-\d\d", q["date"]), "no day"), ([x["id"] for x in entries].count(q["id"]) != 1, "a name twice")):
            out += ["%s: %s" % (q["id"], says)] if wrong else []
        out += ["%s: no number %s" % (q["id"], p) for p in re.findall(r"\{(.*?)\}", text) if p not in have and p not in ("known.all", "known.recorded", "known.some")]
    return out


check_eq(question_faults(tome.questions()), [], "tome: every open question names its chapter, what it waits for and its day, and only numbers there are")
for what, change in (("a chapter that is gone", dict(chapter="luck")), ("a number that is gone", dict(now="{player.luck}")), ("a wait nobody knows", dict(needs="soon")),
                     ("no answer to weigh", dict(then=""))):
    check(len(question_faults([dict(tome.questions()[0], **change)])) == 1, "tome: planted in a question and found: " + what)




# 1d. The shell's styles and the chapters' own (Holger, 26 Dec 2026: the formulas' styles, .ar, .hd, .big ..., squeezed "A dungeon's score"
# and hid the headings of the dungeon lists, because chapters have classes of their own with the same names)
def class_names(css):
    return set(re.findall(r"\.([A-Za-z][\w-]*)", re.sub(r"/\*.*?\*/|url\([^)]*\)|\"[^\"]*\"|\d+\.\d+", "", css, flags=re.S)))


SHELL = tome.source("book.html")
SHELL_STYLE = re.search(r"<style>(.*?)</style>", SHELL, re.S)[1]
SCOPE_AT = SHELL_STYLE.find("@scope") % (len(SHELL_STYLE) + 1)      # none: the whole style is the shell's
scoped = re.search(r"@scope \(([^)]*)\)\{(.*)\n\}\n@LOOK@\n$", SHELL_STYLE[SCOPE_AT:], re.S)
check(scoped is not None and scoped[1] == ".fx,.fo,.wd", "tome: the formulas' styles stand in @scope of where a formula is drawn (over a chapter, on All formulas)")
GLOBAL = class_names(SHELL_STYLE[:SCOPE_AT] + tome.source("book.css"))
FORMULA = class_names(scoped[2]) if scoped else set()
inside = {c for c in FORMULA if c in GLOBAL}
check_eq(sorted(inside), [], "tome: a class of the formulas' styles is in no rule outside @scope")
# A class that a chapter styles itself and the shell styles too is how the two met. These are shared on purpose (the shell's
# buttons, rows, scale and colours), or a rule of the shell with a parent of its own that the chapter doesn't have.
SHARED = {"bad", "good", "warn", "btn", "seg", "row", "tk", "im", "gh", "nm", "l", "t", "c", "e"}
meet = {}
for name in IDS:
    own = set()
    for style in re.findall(r"<style>(.*?)</style>", tome.source("chapters/%s.html" % name), re.S):
        own |= class_names(style)
    meet[name] = sorted((own - SHARED) & GLOBAL)
check_eq({k: v for k, v in meet.items() if v}, {}, "tome: no chapter styles a class that a style of the shell has (.ar, .hd, .big ...): the shell's would reach into it")
# look.css styles the chapters' pieces on purpose; the one class it brings itself is the slot of a chapter's number
check_eq([n for n in IDS if "nr" in class_names(tome.source("chapters/%s.html" % n))], [], "tome: no chapter has a class .nr: it is the slot of a chapter's number (look.css)")


# ------------------------------------------------------------------------------------------------------------------
# 2. No number of the math typed into a sentence
def sentences(name):
    """The pieces with a number typed"""
    return (x for x in tome_draft.prose(name) if re.search(r"(?<![\w.#-])\d+([.,]\d+)?(?![\w-])", x))


# The start of a sentence that has a number typed, and why that is no number of the math
TYPED = {
    "Power 100": "100 is what Power is counted to", "An ordinary elite enemy has Power 100": "the unit itself", "An ordinary elite enemy of his level has Power 100": "the unit itself",
    "A damage player with Power 100": "the unit itself", "A weak tank or healer costs the whole party": "Power at its best", "\u00a4 lost to a tank or healer below Power 100": "Power at its best",
    "Lost to a tank or healer below Power 100": "Power at its best", "Impact of a damage player with Power 100": "the unit itself",
    "100 \u00d7 \u00a4 \u00f7 (\u00a4 + \u00a4 min stopped)": "Pace at its best",
    "They are different problems": "Power and Pace at their best", "100 \u00d7 what each signal leaves": "Power at its best",
    "How strong the player is in a fight, 0 to 100": "Power's range", "Power is 100 \u00d7": "the formula, for an ordinary elite", "What an item lacks to Fit 100%": "Fit at its best",
    "For one item. Worn is what its Fit lacks to 100%": "Fit at its best",
    "exactly 100": "the score at its best", "It compares players with themselves": "the score at its best, two levels as examples",
    "The most \u00a4 can take off": "the score at its best", "At its worst \u00a4 stops the party": "the score at its best",
    "10% less Power": "an example", "0 ms: the game": "what the game gives before it has measured",
    "The game measures latency about every": "the game's own", "Every loss of a point": "a broken item",
    "One lasts 15 minutes": "the game's own, and an expectation",
    "The chance that it breaks in the run": "an expectation", "The length of the run Pace is worked out for": "measured, what the number was chosen from",
    "The middle of its two numbers": "a potion's own words", "An older AllSet that doesn\u2019t send it": "the score below its best",
    "It stays at 99": "the score below its best", "Costs nothing, Readiness stays at 99": "the score below its best",
    "One player further above an enemy": "the date of the game's rule", "Blizzard gave the first in": "a date",
    "The experience its levels take": "the least there is: one run", "[ \u2026 ] is 1 when it holds": "how yes and no are counted", "Age limit at level": "the names of two numbers",
    "Nobody recorded his hits": "a fact about bosses, no number of the math", "Some facts are estimates. In 8 of 10": "how a range was worked out",
    "AllSet shows how ready each player": "the number of signals, a version", "8 levels below": "how far the chart goes",
    "Everyone \u22121 level": "a button's own step", "Everyone +1 level": "a button's own step", "8 above": "how far the chart goes", "0%, broken": "a broken item", "over 200%": "where the text stops counting",
    "1 or more, \u00a4 at most so far": "the lowest level there is", "How strong someone is for their level": "Power at its best, and the unit itself",
    "How well the run flows": "Pace at its best", "The common enemy of a dungeon": "the unit itself",
    "trinket 1": "a slot", "trinket 2": "a slot", "ring 1": "a slot", "ring 2": "a slot", "1. An item ages": "a heading",
    "2. Worn items lose worth": "a heading", "3. Worn out items break": "a heading",
}
FILES = ["player.js", "player-view.js", "party.js", "party-view.js", "sets.js", "open.js", "formulas.js", "tester.html"] + ["chapters/%s.html" % c for c in IDS]
seen, loose = set(), []
for name in FILES:
    for text in sentences(name):
        why = [t for t in TYPED if text.startswith(t)]
        seen.update(why)
        loose += [] if why else ["%s: %s" % (name, text)]
check(loose == [], "tome: a number typed into a sentence is on the list with its reason", loose[:12])
check_eq(sorted(set(TYPED) - seen), [], "tome: every sentence on that list is still in the book")

# Both sides of a fight have Level, Power and Impact: an enemy never has a size, a weight or strength (Holger, 25 Dec 2026)
ENEMIES = ["party.js", "party-view.js"] + ["chapters/%s.html" % c for part in json.loads(tome.source("contents.json"))
                                           if part["title"].startswith("Part 2") for c in part["chapters"]]
OTHER = re.compile(r"\b(siz(e|es|ed)|weigh\w*|strengths?)\b", re.I)
found = ["%s: %s" % (name, text) for name in ENEMIES for text in tome_draft.prose(name) if OTHER.search(text)]
found += ["checks.json, %s: %s" % (v, x) for v, x in tome.values().items() if OTHER.search(x["name"] + " " + x["is"] + " " + x["unit"])]
check(len(ENEMIES) == 6 and found == [], "tome: an enemy has Power and Impact, never a size, a weight or strength", found)

# ------------------------------------------------------------------------------------------------------------------
# 3. In a browser: every chapter opens, with the numbers as they are and with all of them moved
LOOK = """
const REPORT={chapters:{},numbers:null,errors:[]};addEventListener('error',e=>REPORT.errors.push((open?.id||'contents')+': '+e.message));
try{const tips=()=>{const none=[];for(const e of document.querySelectorAll('#leaf [data-t]')){const[t,a]=e.dataset.t.split(':'),q=view?.tip?.(t,a,e,e.getBoundingClientRect().left+20);if(!q||/undefined|NaN|\\[object/.test([q].flat().join(' ')))none.push(e.dataset.t)}return none};
const visit=()=>(B.player.sel=B.player.FI)&&Object.fromEntries(LIST.map(x=>{history.replaceState(null,'','#'+x.id);show();const p=$('page').innerText;return[x.id,{title:document.querySelector('h1')?.innerText||'',words:$('wd')?.innerText||'',formula:$('fx')?.innerText||'',page:x.id=='editions'?p:'',said:x.id!='words'?null:Object.fromEntries([...document.querySelectorAll('#leaf [data-w]')].map(e=>[e.dataset.w,[document.querySelectorAll(`#leaf [data-w="${e.dataset.w}"]`).length,e.innerText,[...e.closest('section').querySelectorAll('a')].map(a=>a.hash.slice(1))]])),leaf:$('leaf')?$('leaf').querySelectorAll('*').length:0,sources:$('src')?$('src').children.length:0,wide:document.documentElement.scrollWidth-innerWidth,shut:[...document.querySelectorAll('#page .hd')].filter(e=>!e.closest('.fx,.fo,.wd')&&e.getBoundingClientRect().width<=1).length,bad:/undefined|NaN|\\[object|Infinity/.exec(p)?.[0]||'',tips:tips(),text:$('src')?$('src').innerText:''}]}));
REPORT.chapters=visit();
// All formulas: what each says, the numbers in them with those marked as moved, and that a name leads to its formula
const written=()=>{history.replaceState(null,'','#formulas');show();const all=[...document.querySelectorAll('#al [data-d]')],on=l=>l.map(e=>e.dataset.t.slice(2));return{names:all.flatMap(e=>e.dataset.d.split('|')),numbers:on([...document.querySelectorAll('#al .nb')]),moved:on([...document.querySelectorAll('#al .nb.mv')]),lost:[...document.querySelectorAll('#al a.f')].filter(a=>{a.click();return!document.querySelector('#al .at')?.dataset.d.split('|').includes(a.dataset.f)}).map(a=>a.dataset.f)}};
REPORT.written=written();
const rows=B.sets().flatMap(g=>g.rows),fixed=FIXED(NUM).map(r=>r[0]);
REPORT.numbers={rows:rows.map(r=>r.path),fixed,out:rows.filter(r=>{const v=B.get(r.path);return typeof v!='number'||v<r.lo||v>r.hi}).map(r=>r.path)};
// every number moved by one step inside its slider; a curve's points keep their order
for(const r of rows){const v=B.get(r.path),n=B.sets().flatMap(g=>g.rows).find(x=>x.path==r.path);B.set(r.path,+(v+r.step<=n.hi?v+r.step:v-r.step).toFixed(4))}
REPORT.moved=Object.keys(B.changed()).length;REPORT.after=visit();REPORT.writtenAfter=written();B.reset();REPORT.back=Object.keys(B.changed()).length;REPORT.again=visit()}catch(e){REPORT.errors.push((open?.id||'')+': '+e.message+' '+(e.stack||'').split('\\n')[1])}
const out=document.createElement('script');out.type='application/json';out.id='report';out.textContent=JSON.stringify(REPORT).replace(/</g,'\\\\u003c');document.body.append(out);
"""


if BROWSER:
    said = tome_draft.opened(PAGE, LOOK)
    check(said["errors"] == [], "tome: every chapter opens with no error, before and after every number is moved", said["errors"][:4])
if BROWSER and not said["errors"]:
    first, after = said["chapters"], said["after"]
    check_eq(list(first), IDS, "tome: the chapters in the order of the contents")
    check([i for i in IDS if not (first[i]["title"] and first[i]["words"] and first[i]["formula"] and first[i]["leaf"] > 10
                                   and (first[i]["sources"] or i in ("map", "words", "example", "numbers", "editions", "certainty", "formulas", "open-questions")))] == [],
          "tome: every chapter has its title, formula, words, picture and the numbers behind it")
    for when, chapters in (("as they are", first), ("all moved", after)):
        check_eq([(i, c["bad"]) for i, c in chapters.items() if c["bad"]], [], "tome: no broken value on a page, the numbers " + when)
        check_eq([(i, c["tips"][:5]) for i, c in chapters.items() if c["tips"]], [], "tome: every tooltip answers, the numbers " + when)
        check_eq([(i, c["wide"]) for i, c in chapters.items() if c["wide"] > 0], [],
                 "tome: no chapter is wider than the window (a style of the shell squeezing a chapter's own), the numbers " + when)
        check_eq([(i, c["shut"]) for i, c in chapters.items() if c["shut"]], [],
                 "tome: no heading of a chapter is clipped to nothing by the formulas' styles, the numbers " + when)
    numbers = [".".join(map(str, p)) for p in (lambda f: f(f, tome.numbers(), ()))(
        lambda f, v, p: [x for k, c in (v.items() if isinstance(v, dict) else enumerate(v)) for x in f(f, c, p + (k,))]
        if isinstance(v, (dict, list)) else [p])]
    listed = said["numbers"]["rows"] + said["numbers"]["fixed"]
    lists = ("player.phrases", "party.runs.levelUp", "party.runs.kill.fade", "player.measured.experience.steps")         # each is one line there
    inside = [n for n in numbers if n.startswith(tuple(x + "." for x in lists))]
    check_eq(sorted(set(numbers) - set(inside) - set(listed)), [], "tome: every number of the math is on \u201cEvery number\u201d")
    check_eq(sorted(n for n in set(listed) if listed.count(n) > 1 or n not in numbers and n not in lists), [],
             "tome: each once, and none that the math doesn't have")
    check_eq(said["numbers"]["out"], [], "tome: every number lies within its slider")
    check(said["moved"] >= len(said["numbers"]["rows"]) and said["back"] == 0 and said["again"] == first,
          "tome: every slider moves its number, and going back gives the book as it was", (said["moved"], len(said["numbers"]["rows"]), said["back"], [i for i in IDS if said["again"][i] != first[i]]))
    check_eq([i for i in IDS if i != "colors" and first[i]["text"] and first[i]["text"] == after[i]["text"]], [],
             "tome: the numbers behind a chapter follow (When a value turns red has 31, it only counts them)")
    WORDS = ("readiness", "pace", "measured", "impact", "score", "start-level")        # these say numbers of the math in their words
    check_eq([i for i in WORDS if first[i]["words"] == after[i]["words"]], [], "tome: the words that say a number follow it")

    # All formulas (what they say is compared with the math in tome_checks.py): each once, with every number of the math, and a moved one is marked
    page, moved = said["written"], said["writtenAfter"]
    check(len(page["names"]) > 100 and len(set(page["names"])) == len(page["names"]) and page["lost"] == [],
          "tome: every formula once on All formulas, and a click on a name goes to it", (len(page["names"]), page["lost"][:5]))
    bare = [n for n in numbers if n not in page["numbers"] and not n.startswith("player.measured.every.")]      # how often the game is read
    check_eq([n for n in bare if not re.search(r"\.to$|^player\.phrases\.\d+\.1$", n)], [], "tome: every number of the math in a formula there")
    check(page["moved"] == [] and set(moved["moved"]) >= set(page["numbers"]) & set(said["numbers"]["rows"]),
          "tome: a moved number is marked there", sorted(set(page["numbers"]) & set(said["numbers"]["rows"]) - set(moved["moved"]))[:9])

    # Words and units: every value of checks.json once, with its range, its unit and its chapter
    said_, values = first["words"]["said"], tome.values()
    SIDES = {"Power": ["power", "boss-power"], "Impact": ["impact", "fight-impact"], "Pace": ["pace"], "Readiness": ["shown", "score"]}
    where = dict({v: v for v in values}, **{v: w for w, vs in SIDES.items() for v in vs})
    at_top = {v for vs in SIDES.values() for v in vs}
    lost = [v for v, x in values.items() if where[v] not in said_ or said_[where[v]][0] != 1
            or not all(x[k].lower() in said_[where[v]][1].lower() for k in ("is", "range", "unit"))
            or v not in at_top and x["name"] not in said_[where[v]][1]
            or x["from"] in IDS and x["from"] not in said_[where[v]][2]]
    check_eq(lost, [], "tome: Words and units shows every value once, with its range, its unit and a link to its chapter")
    twice = [v for v in at_top if v in said_]
    check(twice == [] and set(SIDES) | {"Level"} <= set(said_), "tome: the five words stand at the top, and not again in the list", twice)
    check(said_["Level"][1].count("Range") == 2 and "Has none." in said_["Pace"][1], "tome: level has its range on both sides, and an enemy has no Pace")
    check_eq([w for w in ("Run", "Role", "Stand-in", "Typical party") if said_[w][1] == after["words"]["said"][w][1]], [],
             "tome: a word that says a number follows it")

    # The whole math on one page: every value of the chain once, every box and every line as the chain says, no line through a
    # box or against the reading order, each number the one its chapter shows, and what a moved number moves is marked
    MAP = """const REPORT={at:{}};const all=s=>[...document.querySelectorAll('#map '+s)],said=()=>Object.fromEntries(all('[data-v]').map(e=>[e.dataset.v,(e.querySelector('dd')||e).innerText.trim()]));
const at=id=>{history.replaceState(null,'','#'+id);show();return $('leaf')};party.sendTo('deadmines');at('map');
REPORT.boxes=all('.bx').map(e=>[e.dataset.c,e.querySelector('h2 a')?.hash.slice(1)||'',[...e.querySelectorAll('.fr a')].map(a=>a.hash.slice(1)),[...e.querySelectorAll('[data-v]')].map(v=>v.dataset.v)]);
REPORT.lines=all('.l').map(e=>e.dataset.e);REPORT.words=said();REPORT.through=[];REPORT.wide=[];
for(const d of D){party.sendTo(d.id);show();if($('map').hit.length||all('.l').length!=REPORT.lines.length)REPORT.through.push(d.name+': '+$('map').hit);for(const e of all('.bx'))if(e.scrollWidth>e.clientWidth)REPORT.wide.push(d.name+' '+e.dataset.c);REPORT.at[d.id]=said().start}
party.sendTo('deadmines');const text=(id,q)=>at(id).querySelector(q).innerText.trim();
REPORT.shown={power:text('power','b'),score:String(party.rated().ready),start:text('start-level','.big'),runs:text('runs','.big')};REPORT.power=at('power').innerText;REPORT.pace=at('pace').innerText;REPORT.score=at('score').innerText;
const first=B.sets().flatMap(g=>g.rows).find(r=>r.path=='player.healingPotions.worth');B.set(first.path,B.get(first.path)*2);at('map');REPORT.moved=all('.mv').map(e=>e.dataset.v);REPORT.now=said();REPORT.tip=view.tip('v','power').join(' ');
B.reset();B.set('party.roles.Tank',B.get('party.roles.Tank')*2);at('map');REPORT.tank=all('.mv').map(e=>e.dataset.v);REPORT.left=Object.keys(B.changed());B.reset();show();REPORT.none=all('.mv').length;
party.sit(-1);B.set(first.path,B.get(first.path)*2);at('map');REPORT.alone=all('.mv').map(e=>e.dataset.v);REPORT.apart=$('wd').innerText;B.reset();party.sit(0);show();REPORT.joined=$('wd').innerText;
const ev=(e,t)=>e.dispatchEvent(new PointerEvent(t,{bubbles:true,pointerType:'mouse'}));const lit=e=>{ev(e,'pointerover');return all('.on').filter(x=>x.matches('.bx')).map(x=>x.dataset.c).sort()};
lit(all('[data-v=fit]')[0]);view.resize();REPORT.line=all('.l.on').map(e=>e.dataset.e);REPORT.lit={score:lit(all('[data-c=score] h2')[0]),fit:lit(all('[data-v=fit]')[0]),facts:lit(all('[data-c=facts] h2')[0])};
const out=document.createElement('script');out.type='application/json';out.id='report';out.textContent=JSON.stringify(REPORT).replace(/</g,'\\u003c');document.body.append(out);"""
    drawn, takes = tome_draft.opened(PAGE, MAP), tome.chain()
    home = {v: {"the game": "readings", "docs/dungeons/": "facts"}.get(x["from"], x["from"]) for v, x in values.items()}
    check(not drawn.get("errors"), "tome: the map opens", drawn.get("errors"))
if BROWSER and not said["errors"] and not drawn.get("errors"):
    boxes, order = {b[0]: b for b in drawn["boxes"]}, [b[0] for b in drawn["boxes"]]
    check_eq(sorted(v for b in drawn["boxes"] for v in b[3]), sorted(values), "tome: every value of the chain is on the map once")
    check_eq([(v, b[0]) for b in drawn["boxes"] for v in b[3] if home[v] != b[0] or not drawn["words"][v]], [], "tome: in the box of its chapter, with its number")
    check_eq(sorted(b[1] for b in drawn["boxes"] if b[1]), sorted(takes), "tome: every chapter with math has its box, and the box opens it")
    want = {(home[v], c) for c, vs in takes.items() for v in vs if home[v] in takes} | {("five", "impact")}
    check_eq(sorted(drawn["lines"]), sorted("%s %s" % x for x in want), "tome: a line for every chapter that takes a value of another, and no other")
    check_eq([x for x in want if order.index(x[0]) > order.index(x[1])], [], "tome: no box stands before what it takes")
    check_eq([(c, a) for a, c in want if a != "five" and a not in boxes[c][2]], [], "tome: a small screen names them in the box")
    check_eq((drawn["through"], drawn["wide"]), ([], []), "tome: no line runs through a box, and nothing is wider than its box, in every dungeon")
    kept_now = json.loads(tome.source("results.json"))["results"]["start"]
    names = {d["id"]: d["name"] for d in tome_draft.book()["DUNGEONS"]}
    check_eq([d for d, n in drawn["at"].items() if n != str(kept_now[names[d]])], [], "tome: the map's start level is each dungeon's own")
    words, shown = drawn["words"], drawn["shown"]
    check_eq({k: words[k] for k in ("score", "start", "runs")}, {k: shown[k] for k in ("score", "start", "runs")}, "tome: the map's numbers are the ones of the chapters")
    check(words["power"] in drawn["power"].split() and words["pace"] in drawn["pace"].split() and all(words[v] in drawn["score"] for v in ("party-impact", "fight-impact", "score-says")),
          "tome: Power, Pace, both Impacts and the phrase too", words)
    MINE = {"power", "readiness", "shown", "phrase", "score-color"}
    THEIRS = {"impact", "party-impact", "score", "score-says", "party-level"}
    check({"power", "readiness", "shown", "impact", "party-impact", "score", "party-level"} <= set(drawn["moved"]) <= MINE | THEIRS and drawn["now"]["power"] != words["power"] and "own: " + words["power"] in drawn["tip"],
          "tome: a dearer potion moves the example player and, as one of the five, the party's score, marked, with AllSet's own number beside it", (drawn["moved"], drawn["tip"]))
    check({"impact", "party-impact", "score", "party-level"} <= set(drawn["tank"]) and not set(drawn["tank"]) & (MINE | {"fight-impact", "boss-power"})
          and drawn["left"] == ["party.roles.Tank"] and drawn["none"] == 0, "tome: a tank who counts more moves Part 2 alone; the marking changes no number", (drawn["tank"], drawn["left"], drawn["none"]))
    check({"power", "shown"} <= set(drawn["alone"]) <= MINE and "Nobody" in drawn["apart"] and "Aldric" in drawn["joined"],
          "tome: with nobody in the example player's seat it moves the upper half alone, and the words say so", (drawn["alone"], drawn["apart"], drawn["joined"]))
    check_eq((drawn["lit"]["fit"], drawn["line"]), (["colors", "gear"], ["gear colors"]), "tome: pointing at a value lights who takes it, and the line to them")
    check(set(order) - set(drawn["lit"]["score"]) == {"colors", "readings", "facts"} and set(drawn["lit"]["facts"]) == {"facts"} | {c for c in takes if "facts" in takes[c]},
          "tome: pointing at a box lights all it rests on and all that rests on it", drawn["lit"])

if BROWSER and not said["errors"]:
    # One party, start to finish: each step the number its chapter shows, the same worked out here by hand, in every dungeon,
    # for every seat and everything that can be missing; and the example player is one player in both parts of the book
    WAY = """const REPORT={bad:[],seats:[]};try{const at=id=>{history.replaceState(null,'','#'+id);show();return $('leaf')},t=e=>e.innerText.trim(),side=(k,i)=>{const c=document.querySelector(`[data-step="${k}"]`).children[i];return{n:t(c.querySelector('b')),p:t(c.querySelector('p')),moved:c.matches('.mv')}};
const KEYS=['readings','power','pace','shown','impact','party-impact','score','party-level'],way=()=>Object.fromEntries(KEYS.map(k=>[k,[side(k,1),side(k,2)]])),go=()=>t(document.querySelector('.go'));
at('example');REPORT.way=way();REPORT.go=go();REPORT.gain=[...document.querySelectorAll('.fr[data-i]')].map(b=>[t(b.querySelector('b')),...[...b.querySelectorAll('span')].map(s=>parseFloat(s.innerText))]);
REPORT.level=B.player.V[B.player.FI][0];REPORT.gear=B.player.cost(B.player.FI);REPORT.others=party.S.ms.slice(1).map(m=>[m.role,m.level,m.power]);const d=party.cur();REPORT.fight=party.two(d).map(x=>x[3]);
REPORT.own={power:at('power').innerText,pace:at('pace').innerText,readiness:t(at('readiness').querySelector('#r')),impact:(party.S.sel='p0',at('impact').querySelector('#iv').innerText),score:at('score').querySelector('#rs').innerText,shut:$('power0').disabled&&!$('power1').disabled&&$('st0').value=='me'};
// the potion really bought, in Part 1: every chapter then has the right column's numbers
B.player.V[B.player.S.findIndex(q=>q[0]=='Healing potions')][0]=3;REPORT.bought={shown:t(at('readiness').querySelector('#r')),score:at('score').querySelector('#rs').innerText};begin();REPORT.begun=(at('example'),JSON.stringify(way())==JSON.stringify(REPORT.way));
// one player: a level moved on either side is the other's too, and so is the role
const lv=$('leaf')&&at('score').querySelector('#level0');lv.value=24;lv.dispatchEvent(new Event('input',{bubbles:true}));REPORT.there=[B.player.V[B.player.FI][0],B.player.V[B.player.BA][1]];B.player.setReading(B.player.FI,0,17);B.player.V[B.player.FI][1]=0;REPORT.here=(at('score'),[$('level0').value,$('ro0').value]);
$('leaf').querySelector('[data-p="0"]').click();REPORT.preset=party.mySeat();
// kept between visits, the seat with the player's own readings
begin();party.sit(3);B.player.V[B.player.S.findIndex(q=>q[0]=='Drinks')][0]=2;B.save();const was=JSON.stringify(party.seats());begin();load(JSON.parse(localStorage.getItem(KEY)));REPORT.kept=JSON.stringify(party.seats())==was&&party.mySeat()==3&&B.player.V[B.player.S.findIndex(q=>q[0]=='Drinks')][0]==2;
const look=w=>{const p=$('page').innerText;if(/undefined|NaN|\\[object|Infinity/.test(p))REPORT.bad.push(w)};
for(let k=0;k<6;k++){begin();at('example');[...document.querySelectorAll('#wh button')][k].click();const g=Object.fromEntries([...document.querySelectorAll('.fr[data-i]')].map(b=>[t(b.querySelector('b')),parseFloat(b.querySelectorAll('span')[1].innerText)]));REPORT.seats.push([party.mySeat(),party.S.ms.filter(m=>m.st=='me').length,g['Healing potions'],go(),way().score.map(x=>x.moved)]);
for(const o of [...$('fi').options]){$('fi').value=o.value;$('fi').onchange({target:$('fi')});look(k+' '+o.text)}}
begin();for(const x of D){party.sendTo(x.id);at('example');look(x.name)}
begin();for(const i of B.player.S.keys())B.player.V[i]=B.player.pick(i,0);at('example');REPORT.whole=[t($('all')),way().score.map(x=>x.moved),$('fi').disabled];look('nothing missing');begin()}catch(e){REPORT.errors=[e.message+(e.stack||'').split('\\n')[1]]}
const out=document.createElement('script');out.type='application/json';out.id='report';out.textContent=JSON.stringify(REPORT).replace(/</g,'\\u003c');document.body.append(out);"""
    way = tome_draft.opened(PAGE, WAY)
    check(not way.get("errors"), "tome: the example party's chapter opens", way.get("errors"))
if BROWSER and not said["errors"] and not way.get("errors"):
    # by hand, from the chapters' words: the potion's share off Power, role x Power x level, the tank's and the healer's part
    P, Q = NUMBERS["player"], NUMBERS["party"]
    worth = lambda level: Q["impact"]["unit"] * Q["impact"]["perLevel"] ** (level - Q["impact"]["unitLevel"])  # noqa: E731
    def hand(potion):  # noqa: E301
        power = 100 * (1 - .016) * (1 - way["gear"] / 100) * (1 - .02) * (1 if potion else 1 - P["healingPotions"]["worth"] / 100)   # 140 ms, one point
        five = [["Tank", 21, power]] + way["others"]
        keeps = [Q["missing"] + (1 - Q["missing"]) * five[i][2] / 100 for i in (0, 1)]
        ours = sum(Q["roles"][r] * p / 100 * worth(l) for r, l, p in five) * keeps[0] * keeps[1]
        share = max(sum(p / 100 * worth(l) for l, p in f) / ours for f in way["fight"])
        line = Q["score"]
        i = next(i for i in (1, 2, 3) if share <= line[i][0])
        (x0, y0), (x1, y1) = line[i - 1], line[i]
        return power, Q["roles"]["Tank"] * power / 100 * worth(21), ours, y0 + (y1 - y0) * (share - x0) / (x1 - x0)
    steps = way["way"]
    for side in (0, 1):
        power, own, ours, score = hand(side)
        check(abs(float(steps["power"][side]["p"].split("= ")[-1]) - power) < .06 and abs(float(steps["impact"][side]["n"]) - own) < .51
              and abs(float(steps["party-impact"][side]["n"]) - ours) < .51 and abs(float(steps["score"][side]["p"].split("score of ")[1]) - score) < .006,
              "tome: by hand, the example party %s the potion" % ("with" if side else "without"), (power, own, ours, score, steps))
    check_eq([k for k in steps if steps[k][1]["moved"]], ["readings", "power", "shown", "impact", "party-impact", "score", "party-level"],
             "tome: a potion moves everything on its way, and Pace stays")
    own = way["own"]
    check(steps["power"][0]["n"] in own["power"].split() and steps["pace"][0]["n"] in own["pace"].split() and own["readiness"].endswith(steps["shown"][0]["n"])
          and own["impact"] == steps["impact"][0]["n"] and steps["score"][0]["n"] in own["score"].split() and own["shut"],
          "tome: each step is the number its chapter shows, and the example player's Power can't be set by hand", own)
    check(way["bought"]["shown"].endswith(steps["shown"][1]["n"]) and steps["score"][1]["n"] in way["bought"]["score"].split() and way["begun"],
          "tome: with the potion bought the chapters show the right column, and Start again brings the party back", way["bought"])
    check_eq((way["there"], way["here"], way["preset"], way["kept"]), ([24, 24], ["17", "Damage"], -1, True),
             "tome: the example player has one level and one role in both parts, and stays between visits")
    gain = {g[0]: g[1:] for g in way["gain"]}
    check(gain["Drinks"][1] == gain["Bags"][1] == 0 < gain["Drinks"][0] and gain["Healing potions"][1] > 0, "tome: what costs only Pace leaves the score as it is", gain)
    check([s[0] for s in way["seats"]] == [0, 1, 2, 3, 4, -1] and [s[1] for s in way["seats"]] == [1] * 5 + [0]
          and way["seats"][0][2] > way["seats"][1][2] > max(s[2] for s in way["seats"][2:5]) > 0 == way["seats"][5][2] and "reaches them" in way["seats"][5][3],
          "tome: one seat at a time; the potion counts most for the tank, then the healer; with nobody it reaches no score", way["seats"])
    check(way["bad"] == [] and "Nothing is missing" in way["whole"][0] and way["whole"][1:] == [[False, False], True],
          "tome: no broken value for any seat, signal or dungeon, or with nothing missing", (way["bad"][:5], way["whole"]))

if BROWSER and not said["errors"]:
    # How sure each number is: every number of "Every number" counted once, the weakest first, and two of them by hand
    sure = tome_draft.opened(PAGE, """location.hash='certainty';show();for(const b of document.querySelectorAll('[data-a]'))$('ls').querySelector(`[data-a="${b.dataset.a}"]`).click();
const rows=s=>[...s.querySelectorAll('[data-o]')].map(b=>[b.querySelector('b').textContent,b.querySelector('.ch').textContent,parseFloat(b.querySelector('em')?.textContent??-1)]);
const REPORT={counts:[...document.querySelectorAll('[data-m] b')].map(b=>+b.innerText),lists:[...document.querySelectorAll('#ls .g')].map(rows),dungeons:[...document.querySelectorAll('.dg:not(.hd)')].map(a=>[a.innerText,!!a.querySelector('.ch.c3:not(.no .ch)')])};
[...document.querySelectorAll('[data-o]')].find(b=>b.innerText.includes('Healing potions')).click();REPORT.potions=document.querySelector('.y').innerText;
const n=Object.keys(B.changed()).length;REPORT.kept=n;
const out=document.createElement('script');out.type='application/json';out.id='report';out.textContent=JSON.stringify(REPORT).replace(/</g,'\\u003c');document.body.append(out);""")
    check_eq(sum(sure["counts"]), len(listed), "tome: the chapter counts every number once")
    marks = {e["name"]: e for e in ORIGINS}
    shown = [r[0] for group in sure["lists"] for r in group]
    check_eq(sorted(shown), sorted(marks), "tome: every entry stands in one list")
    WORD = {"measured": "Measured", "worked": "Worked out", "estimate": "Estimate", "choice": "Our choice"}
    check_eq([r[0] for group in sure["lists"] for r in group if r[1] != WORD[marks[r[0]]["mark"]]], [], "tome: each with its own mark")
    ranked = sure["lists"][:3]
    order = [[(r[1] == "Worked out", -r[2]) for r in group] for group in ranked]
    check(all(o == sorted(o) and len(o) > 5 for o in order), "tome: estimates first, then what is worked out, each by what it moves", order)
    check_eq([r[0] for group in ranked for r in group if r[2] <= 0], ["The most that talent points cost"], "tome: every ranked number moves something but the one no example reaches")
    potion = NUMBERS["player"]["healingPotions"]["worth"]
    check("from %d%% to %s%%" % (potion, potion * 1.25) in sure["potions"] and "from %d to %.1f" % (100 - potion, 100 - potion * 1.25 + 1e-9) in sure["potions"],
          "tome: by hand, healing potions a quarter dearer take a quarter more", sure["potions"])
    group5 = {r[0]: r[2] for r in ranked[2]}
    check(group5["A group of five"] == group5["Elite enemies"] > group5["Rest"] and sure["kept"] == 0, "tome: by hand, two factors of one product move the same, and the test leaves no number moved")

    # Open questions: each once, under the chapter it would change, as text and never as markup, its numbers as they are now
    QUESTIONS_LOOK = """try{const at=()=>{history.replaceState(null,'','#open-questions');show();return[...document.querySelectorAll('.oq')].map(s=>[s.querySelector('h2 a').hash.slice(1),[...s.querySelectorAll('.qu')].map(q=>[q.querySelector('h3').innerText,q.querySelector('.ft b').innerText,q.innerText])])};
const REPORT={all:at(),marked:$('ql').querySelectorAll('img').length,by:[...$('nd').children].map((b,i)=>{$('nd').children[i].click();return[b.innerText,document.querySelectorAll('.qu').length,$('nd').children[i].getAttribute('aria-pressed')]})};B.set('player.runMinutes',60);REPORT.moved=at();B.reset();
const out=document.createElement('script');out.type='application/json';out.id='report';out.textContent=JSON.stringify(REPORT).replace(/</g,'\\u003c');document.body.append(out)}catch(e){document.title=e.message}"""
    asked = tome.questions()
    looked = tome_draft.opened(PAGE, QUESTIONS_LOOK)
    bare = lambda t: re.sub(r"\{.*?\}|\d+", "#", t)  # noqa: E731
    check_eq([[c, [bare(q[0]) for q in qs]] for c, qs in looked["all"]], [[c, [bare(q["asks"]) for q in asked if q["chapter"] == c]] for c in IDS if any(q["chapter"] == c for q in asked)],
             "tome: every open question once, under its chapter, in the book's order")
    check([q["id"] for q in asked if q.get("notes") and q["notes"][:40] in PAGE] == [], "tome: what is noted for whoever writes the draft isn't in the book")
    check([q for _, qs in looked["all"] for q in qs if re.search(r"[{}]", q[2])] == [], "tome: every number a question names is filled in")
    NEED = {"draft": "Ready for a draft", "facts": "Waits for facts", "later": "Not now"}
    check_eq([b[1:] for b in looked["by"]], [[len(asked), "true"]] + [[sum(q["needs"] == n for q in asked), "true"] for n in NEED], "tome: the questions by what they wait for")
    check_eq([(a[0], b[0]) for a, b in zip([q for _, qs in looked["all"] for q in qs], [q for _, qs in looked["moved"] for q in qs]) if a != b],
             [(q["asks"],) * 2 for q in asked if "{player.runMinutes}" in q["now"] + q["then"]], "tome: a moved number is the question's too")

    # Editions: every entry of results.json, newest first, as text and never as markup
    kept = tome.entries()
    check([e["why"] for e in kept if first["editions"]["page"].count(e["why"]) != 1 or (e["decision"] or "") not in first["editions"]["page"]] == [],
          "tome: Editions shows every entry with your decision, once each")
    mean = "<img src=x onerror=alert(1)><b>no markup</b> @SCRIPT@"
    last = kept[-1]["edition"] + 1
    more = kept + [dict(edition=last, date="2099-01-02", why="A new curve", decision=mean, moved=[]),
                   dict(edition=last, date="2099-01-03", why=mean, decision=None, moved=[mean] * 5),
                   dict(edition=None, date=None, why="An idea", decision=None, moved=["One: 1 (a: 2 to 3)"])]
    shown = tome_draft.opened(tome.page_html(editions=more), """location.hash='editions';show();document.querySelectorAll('#el details').forEach(d=>d.open=true);
const out=document.createElement('script');out.type='application/json';out.id='report';out.textContent=JSON.stringify({heads:[...document.querySelectorAll('#el h2')].map(h=>h.innerText),text:$('el').innerText,marked:$('el').querySelectorAll('img,b').length,now:$('fx').innerText}).replace(/</g,'\\\\u003c');document.body.append(out);""")
    check_eq(shown["heads"], ["This draft"] + ["Edition %d" % n for n in range(last, 0, -1)], "tome: the newest edition first, a draft's own entry before it")
    check(shown["text"].count(mean) == 7 and shown["marked"] == 0, "tome: an entry is text, never markup", shown["text"][:300])
    check("Edition %d" % last in shown["now"] and "3 January 2099" in shown["now"] and "Corrected on" in shown["text"] and "One: 1 (a: 2 to 3)" in shown["text"],
          "tome: a corrected fact stays in its edition, with its own date and what it moved", shown["now"])

    # The look (look.css): every text of every page stands out from what is behind it, 4.5 to 1, a big one 3 to 1. The colors as
    # the browser paints them: a see-through one over what is under it, a gradient by its first color
    seen = tome_draft.opened(PAGE, """
const REPORT={errors:[],faint:[],texts:0};try{
const cv=document.createElement('canvas').getContext('2d',{willReadFrequently:true}),known={},rgba=c=>known[c]??=(cv.clearRect(0,0,1,1),cv.fillStyle=c,cv.fillRect(0,0,1,1),(d=>[d[0],d[1],d[2],d[3]/255])(cv.getImageData(0,0,1,1).data));
const over=(t,u)=>[0,1,2].map(i=>t[i]*t[3]+u[i]*(1-t[3])).concat(1),light=c=>{const[r,g,b]=c.map(v=>(v/=255)<=.03928?v/12.92:((v+.055)/1.055)**2.4);return .2126*r+.7152*g+.0722*b};
const behind=(e,x,y)=>{const l=[];for(;e;e=e.parentElement){const q=e.getBoundingClientRect(),s=getComputedStyle(e);let c=rgba(s.backgroundColor);if(s.display!='inline'&&(x<q.left||x>q.right||y<q.top||y>q.bottom))continue;if(!c[3]&&!s.backgroundImage.includes(' / ')){const m=/^linear-gradient\\((?:[\\d.]+deg, )?((?:rgb|color)\\([^)]*\\))/.exec(s.backgroundImage);if(m)c=rgba(m[1])}if(c[3])l.push(c);if(c[3]==1)break}return l.reduceRight((u,c)=>over(c,u),[0,0,0,1])};
const look=id=>{history.replaceState(null,'','#'+id);show();const w=document.createTreeWalker(document.body,NodeFilter.SHOW_TEXT),r=document.createRange();for(let n;n=w.nextNode();){const e=n.parentElement;if(!n.data.trim()||e.closest('script,style,template,option,:disabled'))continue;r.selectNodeContents(n);const b=r.getBoundingClientRect(),s=getComputedStyle(e),z=parseFloat(s.fontSize);if(b.width<3||!z||s.visibility=='hidden')continue;
const u=behind(e,b.left+b.width/2,b.top+b.height/2),[a,c]=[light(over(rgba(e.closest('svg')?s.fill:s.color),u)),light(u)],k=(Math.max(a,c)+.05)/(Math.min(a,c)+.05);REPORT.texts++;if(k<(z>=24||z>=18.6&&s.fontWeight>=700?3:4.5))REPORT.faint.push([id,(e.closest('[class]')?.getAttribute('class')||'')+' '+e.tagName,n.data.trim().slice(0,30),+k.toFixed(2)])}};
['contents',...LIST.map(x=>x.id)].forEach(look)}catch(e){REPORT.errors.push(e.message)}
const out=document.createElement('script');out.type='application/json';out.id='report';out.textContent=JSON.stringify(REPORT).replace(/</g,'\\u003c');document.body.append(out);""")
    check(seen["errors"] == [] and seen["texts"] > 2000, "tome: every text's color is read", (seen["errors"], seen.get("texts")))
    check_eq(seen.get("faint"), [], "tome: every text stands out from what is behind it")

    tester = tome_draft.opened(TESTER, """
const REPORT={errors:[],text:document.body.innerText};try{REPORT.score=B.player.mix().shown;REPORT.signals=document.querySelectorAll('#s button').length;for(const e of document.querySelectorAll('[data-t]')){const[t,a]=e.dataset.t.split(':');if(!view.tip(t,a,e,40))REPORT.errors.push(e.dataset.t)}}catch(e){REPORT.errors.push(e.message)}
const out=document.createElement('script');out.type='application/json';out.id='report';out.textContent=JSON.stringify(REPORT).replace(/</g,'\\\\u003c');document.body.append(out);""")
    check(tester["errors"] == [], "tome: the testers' page opens with every tooltip", tester["errors"][:4])
    if not tester["errors"]:
        check(tester["score"] == 100 and tester["signals"] == len(tome.numbers()["player"]["scales"])
              and "How AllSet works out Readiness" in tester["text"] and not re.search(r"Impact|undefined|NaN", tester["text"]),
              "tome: the testers' page starts at 100 with every signal and doesn't name what isn't public")
