"""The Tome of Formulae itself (docs/tome/, scripts/tome.py; Holger, 25 Dec 2026): it builds, always the same; every chapter
opens in a browser with its words, its picture and no error, at the numbers as they are and with every one of them moved; an
empty chapter says what is to do; every number of the math has one place on "Every number", within its slider; every tooltip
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
EMPTY = ["map", "example", "experience", "runs", "measured", "certainty", "open-questions"]
IDS = tome.chapter_ids()
check_eq(sorted(os.listdir(os.path.join(tome.SOURCE, "chapters"))), sorted(c + ".html" for c in IDS),
         "tome: every chapter of the contents has its file, and no other file is there")
PAGE, TESTER = tome.page_html(), tome.tester_html()
check(PAGE == tome.page_html() and TESTER == tome.tester_html(), "tome: built twice, the same bytes: the checksum can be compared")
check(not re.search(r"@[A-Z_]{3,}@", PAGE + TESTER), "tome: no mark is left unfilled")
check("dungeon-data" not in TESTER and "perLevel\":" not in TESTER and "Deadmines" not in TESTER and "makeParty=(M,PYR,D)=>{\n\n};" in TESTER
      and not re.search(r"standIns|fightImpact|greyTo|json-editions|json-values", TESTER),
      "tome: the testers' page is public, so nothing about dungeons is in it, not even the names of their formulas")


# ------------------------------------------------------------------------------------------------------------------
# 2. No number of the math typed into a sentence
def texts(code):
    """The texts of a script as they are typed: what stands in quotes and backticks, a worked out part as one mark"""
    out, stack, i, text = [], [], 0, ""           # stack: "`" inside a template, "{" inside its ${...}, other braces "x"
    held = []
    while i < len(code):
        c, two = code[i], code[i:i + 2]
        if stack and stack[-1] == "`":
            if c == "\\":
                text, i = text + code[i + 1].replace("n", " "), i + 2
            elif two == "${":
                held.append(text + "\u00a4")
                stack.append("{")
                text, i = "", i + 2
            else:
                if c == "`":
                    stack.pop()
                    out.append(text)
                    text = ""
                else:
                    text += c
                i += 1
        elif two == "//" and (i == 0 or code[i - 1] in " \n;,"):
            i = code.find("\n", i) if "\n" in code[i:] else len(code)
        elif two == "/*":
            i = code.index("*/", i) + 2
        elif c in "'\"":
            m = re.compile(r"%s((?:[^%s\\\n]|\\.)*)%s" % (c, c, c)).match(code, i)
            out.append(m[1].replace("\\n", " "))
            i = m.end()
        else:
            if c == "`":
                stack.append("`")
            elif c == "{":
                stack.append("x")
            elif c == "}" and stack and stack.pop() == "{":
                text = held.pop()
            i += 1
    return out


def prose(name):
    """What a reader sees of a file, piece by piece"""
    source = tome.source(name)
    if name.endswith(".html"):
        source = re.sub(r"<!--.*?-->|<style>.*?</style>", "", source, flags=re.S)
        markup, _, script = source.partition("<script>")
        found = [markup] + texts(script.replace("</script>", ""))
    else:
        found = texts(source)
    for text in found:
        for piece in re.split(r"<[^>]*>", text.replace("\u00a4\"", "\"")):
            piece = " ".join(piece.split())
            if re.search(r"[A-Za-z\u2019]{3,}", piece) and " " in piece and not re.search(r"[={}]|--|\bvar\(|^[MmLH\d .]+$|px", piece):
                yield piece


def sentences(name):
    """The pieces with a number typed"""
    return (x for x in prose(name) if re.search(r"(?<![\w.#-])\d+([.,]\d+)?(?![\w-])", x))


# The start of a sentence that has a number typed, and why that is no number of the math
TYPED = {
    "Power 100": "100 is what Power is counted to", "(100 \u00d7 \u221a(health": "the formula, for an ordinary elite", "An ordinary elite enemy has Power 100": "the unit itself", "An ordinary elite enemy of his level has Power 100": "the unit itself",
    "A damage player with Power 100": "the unit itself", "A weak tank or healer costs the whole party": "Power at its best", "\u00a4 lost to a tank or healer below Power 100": "Power at its best",
    "Lost to a tank or healer below Power 100": "Power at its best", "Impact of a damage player with Power 100": "the unit itself",
    "They are different problems": "Power and Pace at their best", "100 \u00d7 what each signal leaves": "Power at its best",
    "How strong the player is in a fight, 0 to 100": "Power's range", "Power is 100 \u00d7": "the formula, for an ordinary elite", "What an item lacks to Fit 100%": "Fit at its best",
    "For one item. Worn is what its Fit lacks to 100%": "Fit at its best",
    "exactly 100": "the score at its best", "It compares players with themselves": "the score at its best, two levels as examples",
    "The most \u00a4 can take off": "the score at its best", "At its worst \u00a4 stops the party": "the score at its best",
    "10% less Power": "an example", "Average and Max of the last 15 minutes": "how it is measured (measured.html)",
    "Average of the last 15 minutes": "how it is measured (measured.html)", "One lasts 15 minutes": "the game's own, and an expectation",
    "The chance that it breaks in the run": "an expectation", "The length of the run Pace is worked out for": "measured, what the number was chosen from",
    "The middle of its two numbers": "a potion's own words", "An older AllSet that doesn\u2019t send it": "the score below its best",
    "It stays at 99": "the score below its best", "Costs nothing, Readiness stays at 99": "the score below its best",
    "One player further above an enemy": "the date of the game's rule", "Age limit at level": "the names of two numbers",
    "Nobody recorded his hits": "a fact about bosses, no number of the math", "Some facts are estimates. In 8 of 10": "how a range was worked out",
    "The black line is how strong": "how a dungeon's last level was chosen", "Five typical players are orange": "how a dungeon's last level was chosen",
    "Show up to which level": "how a dungeon's last level was chosen", "Explain what Min, Avg and Max mean": "what to write there",
    "Run time and Pace were a switch": "what the Thunder Dome had",
    "AllSet shows how ready each player": "the number of signals, a version", "8 levels below": "how far the chart goes",
    "Everyone \u22121 level": "a button's own step", "Everyone +1 level": "a button's own step", "8 above": "how far the chart goes", "0%, broken": "a broken item", "over 200%": "where the text stops counting",
    "A kill gives a player no experience": "the game's own rule, as party.js has it (greyTo)",
    "1 or more, \u00a4 at most so far": "the lowest level there is", "How strong someone is for their level": "Power at its best, and the unit itself",
    "How well the run flows": "Pace at its best", "The common enemy of a dungeon": "the unit itself",
    "trinket 1": "a slot", "trinket 2": "a slot", "ring 1": "a slot", "ring 2": "a slot", "1. An item ages": "a heading",
    "2. Worn items lose worth": "a heading", "3. Worn out items break": "a heading",
}
FILES = ["player.js", "player-view.js", "party.js", "party-view.js", "sets.js", "open.js", "tester.html"] + ["chapters/%s.html" % c for c in IDS]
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
found = ["%s: %s" % (name, text) for name in ENEMIES for text in prose(name) if OTHER.search(text)]
found += ["checks.json, %s: %s" % (v, x) for v, x in tome.values().items() if OTHER.search(x["name"] + " " + x["is"] + " " + x["unit"])]
check(len(ENEMIES) == 6 and found == [], "tome: an enemy has Power and Impact, never a size, a weight or strength", found)

# ------------------------------------------------------------------------------------------------------------------
# 3. In a browser: every chapter opens, with the numbers as they are and with all of them moved
LOOK = """
const REPORT={chapters:{},numbers:null,errors:[]};addEventListener('error',e=>REPORT.errors.push((open?.id||'contents')+': '+e.message));
try{const tips=()=>{const none=[];for(const e of document.querySelectorAll('#leaf [data-t]')){const[t,a]=e.dataset.t.split(':'),q=view?.tip?.(t,a,e,e.getBoundingClientRect().left+20);if(!q||/undefined|NaN|\\[object/.test([q].flat().join(' ')))none.push(e.dataset.t)}return none};
const visit=()=>(B.player.sel=B.player.FI)&&Object.fromEntries(LIST.map(x=>{history.replaceState(null,'','#'+x.id);show();const p=$('page').innerText;return[x.id,{title:document.querySelector('h1')?.innerText||'',words:$('wd')?.innerText||'',formula:$('fx')?.innerText||'',todo:document.querySelector('.todo')?.innerText||'',page:x.id=='editions'?p:'',said:x.id!='words'?null:Object.fromEntries([...document.querySelectorAll('#leaf [data-w]')].map(e=>[e.dataset.w,[document.querySelectorAll(`#leaf [data-w="${e.dataset.w}"]`).length,e.innerText,[...e.closest('section').querySelectorAll('a')].map(a=>a.hash.slice(1))]])),leaf:$('leaf')?$('leaf').querySelectorAll('*').length:0,sources:$('src')?$('src').children.length:0,bad:/undefined|NaN|\\[object|Infinity/.exec(p)?.[0]||'',tips:tips(),text:$('src')?$('src').innerText:''}]}));
REPORT.chapters=visit();
const rows=B.sets().flatMap(g=>g.rows),fixed=FIXED(NUM).map(r=>r[0]);
REPORT.numbers={rows:rows.map(r=>r.path),fixed,out:rows.filter(r=>{const v=B.get(r.path);return typeof v!='number'||v<r.lo||v>r.hi}).map(r=>r.path)};
// every number moved by one step inside its slider; a curve's points keep their order
for(const r of rows){const v=B.get(r.path),n=B.sets().flatMap(g=>g.rows).find(x=>x.path==r.path);B.set(r.path,+(v+r.step<=n.hi?v+r.step:v-r.step).toFixed(4))}
REPORT.moved=Object.keys(B.changed()).length;REPORT.after=visit();B.reset();REPORT.back=Object.keys(B.changed()).length;REPORT.again=visit()}catch(e){REPORT.errors.push((open?.id||'')+': '+e.message+' '+(e.stack||'').split('\\n')[1])}
const out=document.createElement('script');out.type='application/json';out.id='report';out.textContent=JSON.stringify(REPORT).replace(/</g,'\\\\u003c');document.body.append(out);
"""


if BROWSER:
    said = tome_draft.opened(PAGE, LOOK)
    check(said["errors"] == [], "tome: every chapter opens with no error, before and after every number is moved", said["errors"][:4])
if BROWSER and not said["errors"]:
    first, after = said["chapters"], said["after"]
    check_eq(list(first), IDS, "tome: the chapters in the order of the contents")
    check_eq([i for i, c in first.items() if c["todo"]], EMPTY, "tome: the empty chapters are the ones known as empty")
    check([i for i in EMPTY if len(first[i]["todo"]) < 90] == [], "tome: every empty chapter says what is to do")
    full = [i for i in IDS if i not in EMPTY]
    check([i for i in full if not (first[i]["title"] and first[i]["words"] and first[i]["formula"] and first[i]["leaf"] > 10
                                   and (first[i]["sources"] or i in ("words", "numbers", "editions")))] == [],
          "tome: every other chapter has its title, formula, words, picture and the numbers behind it")
    for when, chapters in (("as they are", first), ("all moved", after)):
        check_eq([(i, c["bad"]) for i, c in chapters.items() if c["bad"]], [], "tome: no broken value on a page, the numbers " + when)
        check_eq([(i, c["tips"][:5]) for i, c in chapters.items() if c["tips"]], [], "tome: every tooltip answers, the numbers " + when)
    numbers = [".".join(map(str, p)) for p in (lambda f: f(f, tome.numbers(), ()))(
        lambda f, v, p: [x for k, c in (v.items() if isinstance(v, dict) else enumerate(v)) for x in f(f, c, p + (k,))]
        if isinstance(v, (dict, list)) else [p])]
    listed = said["numbers"]["rows"] + said["numbers"]["fixed"]
    phrases = [n for n in numbers if n.startswith("player.phrases.")]
    check_eq(sorted(set(numbers) - set(phrases) - set(listed)), [], "tome: every number of the math is on \u201cEvery number\u201d")
    check_eq(sorted(n for n in set(listed) if listed.count(n) > 1 or n not in numbers and n != "player.phrases"), [],
             "tome: each once, and none that the math doesn't have")
    check_eq(said["numbers"]["out"], [], "tome: every number lies within its slider")
    check(said["moved"] >= len(said["numbers"]["rows"]) and said["back"] == 0 and said["again"] == first,
          "tome: every slider moves its number, and going back gives the book as it was", (said["moved"], len(said["numbers"]["rows"]), said["back"], [i for i in IDS if said["again"][i] != first[i]]))
    check_eq([i for i in full if i != "colors" and first[i]["text"] and first[i]["text"] == after[i]["text"]], [],
             "tome: the numbers behind a chapter follow (When a value turns red has 31, it only counts them)")
    WORDS = ("readiness", "pace", "impact", "score", "start-level")        # these say numbers of the math in their words
    check_eq([i for i in WORDS if first[i]["words"] == after[i]["words"]], [], "tome: the words that say a number follow it")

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

    tester = tome_draft.opened(TESTER, """
const REPORT={errors:[],text:document.body.innerText};try{REPORT.score=B.player.mix().shown;REPORT.signals=document.querySelectorAll('#s button').length;for(const e of document.querySelectorAll('[data-t]')){const[t,a]=e.dataset.t.split(':');if(!view.tip(t,a,e,40))REPORT.errors.push(e.dataset.t)}}catch(e){REPORT.errors.push(e.message)}
const out=document.createElement('script');out.type='application/json';out.id='report';out.textContent=JSON.stringify(REPORT).replace(/</g,'\\\\u003c');document.body.append(out);""")
    check(tester["errors"] == [], "tome: the testers' page opens with every tooltip", tester["errors"][:4])
    if not tester["errors"]:
        check(tester["score"] == 100 and tester["signals"] == len(tome.numbers()["player"]["scales"])
              and "How AllSet works out Readiness" in tester["text"] and not re.search(r"Impact|undefined|NaN", tester["text"]),
              "tome: the testers' page starts at 100 with every signal and doesn't name what isn't public")
