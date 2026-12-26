"""A change to the Tome of Formulae, from draft to edition (Holger, 25 Dec 2026: "a test system that tests each change to
the tome for correctness and that the math doesnt drift apart or is conflicting or contradicting"): what a change moves, a
chapter's blind rebuild, and the draft Holger says yes to.

docs/tome/checks.json holds what is written by hand and approved by him: the examples worked out by hand, the laws with
their exceptions, the chain (what each chapter takes and gives) and the fixed set of players and parties. docs/tome/checks.js
asks the book's own formulas for them. docs/tome/results.json keeps what the edition gives for the fixed set and all
dungeons, with one entry for every time a result moved. tests/areas/tome_checks.py runs the checks; the skill
.claude/skills/tome/ has the steps from an idea to an edition.

  python scripts/tome_draft.py apply <file>       a text of "Copy the changes" (the chapter Every number) into numbers.json
  python scripts/tome_draft.py moves [ref]        what this folder's math moves against the edition at ref (origin/main)
  python scripts/tome_draft.py page "<name>" [ref] [notes.txt]  builds _tome/draft.html: the whole book with the draft's own
                                                  page first. notes: its lead on the first line, then "# Heading" and lines
  python scripts/tome_draft.py keep "<why>"       a corrected fact: keeps the results as they are now, with an entry
  python scripts/tome_draft.py keep --edition "<why>" "<his yes>"   the same as the next edition: after Holger's yes to the
                                                  draft, in his own words or the option he picked
  python scripts/tome_draft.py blind <chapter>    what a fresh Claude gets to write the chapter's formula from: its words, its
                                                  numbers, the questions
  python scripts/tome_draft.py blind <chapter> <answer.js>   whether the formula it wrote gives the book's results
"""
import contextlib
import datetime
import difflib
import hashlib
import html
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dungeons  # noqa: E402
import tome  # noqa: E402

RESULTS = os.path.join(tome.SOURCE, "results.json")
NODE = shutil.which("node")


def checks():
    """What is written by hand: examples, laws, chain, the fixed set"""
    return json.loads(tome.source("checks.json"))


# ----- A player as the game shows them, as the book's readings -----

CLASSES = ["WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID"]
NO_MANA = ("WARRIOR", "ROGUE")
REAGENT = {"HUNTER": "Ammo", "ROGUE": "Weapon poison", "WARLOCK": "Soul Shards", "SHAMAN": "Ankh", "DRUID": "Rebirth seeds"}
CASTER_TREE = {"DRUID": (1, 3), "SHAMAN": (1, 3), "PALADIN": (1,)}
# the page's 17 slots (SL) as the game numbers them, and which of them can break
SLOTS = [16, 17, 1, 5, 7, 3, 10, 6, 8, 13, 14, 2, 15, 9, 11, 12, 18]
SLOT_NAMES = ["main hand", "off hand", "head", "chest", "legs", "shoulders", "hands", "waist", "feet", "trinket 1", "trinket 2",
              "neck", "back", "wrists", "ring 1", "ring 2", "ranged"]
BREAKS = {16, 17, 1, 5, 7, 3, 10, 6, 8, 9, 18}
RELIC_CLASSES = ("PALADIN", "DRUID", "SHAMAN")          # their ranged slot holds a relic: few exist, an empty one never counts


def levels(spec):
    """From which level a signal counts: where its number stands says checks.js (FROM), of the edition that is read. For Ankh
    and Rebirth seeds the game tells whether the spell is learned"""
    home = re.search(r"const FROM=\{(.*?)\}", tome.source("checks.js"))[1]
    return {a or b: spec[group]["fromLevel"] for a, b, group in re.findall(r"(?:'([^']+)'|(\w+)):'(\w+)'", home)
            if (a or b) not in ("Ankh", "Rebirth seeds")}


def best(cls="WARRIOR", level=60, **more):
    """A player with nothing to improve; more: other facts (None: not known). health, mana, drinks: how many that count,
    or kit: every potion and drink as it is, (kind, level it needs, what it restores or None, how many), judged against
    maxima, the full health and mana (None: not known). petFood: the same, or petItems: (item level, how many) for a pet
    of petLevel. slots: levels behind, rarity, durability. pawn: the slots with a better item in the bags and by how many
    percent (None: its scales disagree); relic: the ranged slot holds one"""
    p = dict(cls=cls, role="DAMAGER", level=level, tree=2, net=(40, 60), fps=60, points=0, buff=10, health=5, mana=5,
             drinks=20, reagent=1000, learned=True, poison=(True, True), stones=(False, False), pet=True, petFood=20,
             free=40, missing=0, slots={s: (0, 2, 100) for s in SLOTS}, kit=None, maxima=None, petLevel=None,
             petItems=None, pawn={}, relic=False)
    p.update(more)
    return p


def written(p):
    """A player of checks.json: the facts that aren't at their best, the slots by name, "all" for every other one"""
    p = dict(p)
    if "slots" in p:
        named = dict(p["slots"])
        every = named.pop("all", [0, 2, 100])
        assert set(named) <= set(SLOT_NAMES), "no such slot: %s" % sorted(set(named) - set(SLOT_NAMES))
        p["slots"] = {s: named.get(n, every) for s, n in zip(SLOTS, SLOT_NAMES)}
        p["slots"] = {s: x and tuple(x[:2]) + (x[2] if s in BREAKS else None,) for s, x in p["slots"].items()}
    if "pawn" in p:
        p["pawn"] = {SLOTS[SLOT_NAMES.index(n)]: v for n, v in p["pawn"].items()}
    return best(p.pop("cls"), p.pop("level"), **p)


def kind(p):
    """The page's role: 0 weapon user, 1 tank, 2 caster or healer, 3 Hunter"""
    if p["role"] == "TANK":
        return 1
    if p["role"] == "HEALER":
        return 2
    if p["cls"] == "HUNTER":
        return 3
    if p["cls"] in CASTER_TREE and p["tree"]:
        return 2 if p["tree"] in CASTER_TREE[p["cls"]] else 0
    return 2 if p["cls"] in ("MAGE", "PRIEST", "WARLOCK", "DRUID") else 0


def applies(p, s):
    if s in REAGENT.values():
        return REAGENT.get(p["cls"]) == s and not (s == "Weapon poison" and tuple(p["poison"] or ()) == ("none", "none"))
    if s in ("Mana potions", "Drinks"):
        return p["cls"] not in NO_MANA
    if s == "Pet food":
        return p["cls"] == "HUNTER" and p["pet"]
    if s == "Durability":
        return p["slots"] is None or any(x and x[2] is not None for x in p["slots"].values())
    return True


def kit(p):
    """The potions and drinks a player carries: (kind, level, restores, count)"""
    return p["kit"] if p["kit"] is not None else [(k, p["level"], None, p[f]) for k, f in
                                                  (("health", "health"), ("mana", "mana"), ("drink", "drinks"))]


def pet_food(p):
    """The pet's level and the food for it: (item level, count)"""
    lv = p["petLevel"] or p["level"]
    return lv, p["petItems"] if p["petItems"] is not None else [(lv, p["petFood"])]


def readings(p, spec):
    """The page's readings (v), the signals that wait (waits), and what the page's own math judges: every potion, drink
    and pet food (kit, petFood) and the player's own slots (items)"""
    lv, slots = p["level"], p["slots"] or {}
    durs = [x[2] for x in slots.values() if x and x[2] is not None]
    hand = lambda x: 1 if x in (True, "none") else 0
    v = {"Network": p["net"], "Framerate": (p["fps"],), "Unspent talent points": (p["points"],),
         "Healing potions": (0,), "Mana potions": (0,), "Buff food": (p["buff"],), "Pet food": p["petFood"] is not None and (0,) or None,
         "Ammo": (p["reagent"],), "Rebirth seeds": (p["reagent"],), "Ankh": (p["reagent"],),
         "Weapon poison": p["poison"] and tuple(map(hand, p["poison"])),
         "Soul Shards": (p["reagent"],) + (tuple(map(int, p["stones"])) if p["stones"] else (0, 0)),
         "Durability": (min(durs) if durs else 100, 0, 0, 0, 0, 0, 0),
         "Drinks": (0, int(p["cls"] == "MAGE" and lv >= spec["drinks"]["mageFromLevel"])),
         "Bags": (p["free"], lv), "AddOns": (p["missing"],), "Fit": (lv, kind(p), 0, 0, 0, 0, 0)}
    if p["buff"] is None:           # food, drinks and potions are one row
        v.update({"Healing potions": None, "Mana potions": None, "Drinks": None})
    waits, start = [], levels(spec)
    for s in spec["scales"]:
        if not applies(p, s):
            v[s] = None
        elif (v[s] is None or None in v[s] or lv < start.get(s, 0)
              or s in ("Ammo", "Rebirth seeds", "Ankh", "Soul Shards") and not p["learned"]
              or s in ("Fit", "Durability") and p["slots"] is None):
            waits.append(s)
            v[s] = None
    if "Soul Shards" not in waits and applies(p, "Soul Shards") and not p["stones"] and p["reagent"] < 3:
        waits.append("Soul Shards")         # stones not known, and the shards don't cover them all
        v["Soul Shards"] = None
    items = [dict({"up": s in p["pawn"], "better": p["pawn"].get(s), "relic": s == 18 and p["relic"]},
                  **({"behind": x[0], "rarity": x[1], "broken": x[2] == 0} if x else
                     {"empty": p["slots"] is not None, "can": s != 18 or p["cls"] not in RELIC_CLASSES}))
             for s, x in ((s, slots.get(s)) for s in SLOTS)]
    pet, food = pet_food(p)
    return {"v": v, "waits": waits, "items": items, "level": lv, "kit": kit(p), "max": p["maxima"] or (None, None),
            "pet": pet, "petFood": food}


# ----- What a reader sees of the book's files -----

PATTERN = re.compile(r"/(?:[^/\\\n\[]|\\.|\[(?:[^\]\\\n]|\\.)*\])+/[a-z]*")          # a regular expression: its quotes are no texts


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
        elif c == "/" and code[:i].rstrip()[-1:] in ("", *"(,=:[!&|?{};>") and PATTERN.match(code, i):
            i = PATTERN.match(code, i).end()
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


# ----- Asking the book -----

def asked(script, **given):
    """A script's answer about the book: it runs in node after docs/tome/checks.js, with what is given as constants, and
    gives its result back"""
    assert NODE, "node runs the book's math, and there is none"
    js = "%s\n%s\nconsole.log(JSON.stringify((()=>{%s})()))" % (
        tome.source("checks.js"), "\n".join("const %s=%s;" % (k, json.dumps(v)) for k, v in given.items()), script)
    ran = subprocess.run([NODE, "--stack-size=4000", "-"], input=js, capture_output=True, text=True, encoding="utf-8")
    if ran.returncode:
        raise RuntimeError("the tome's math in node: " + (ran.stderr or ran.stdout)[-800:])
    return json.loads(ran.stdout)


def the_set(numbers, hand=None):
    """The fixed set with these numbers: its players as the book reads them (a level a signal counts from is a number)"""
    hand = hand or checks()
    return {"players": {n: readings(written(p), numbers["player"]) for n, p in hand["players"].items()},
            "readings": hand["readings"], "parties": hand["parties"], "measured": hand.get("measured")}


def book(numbers=None, facts=None, names=None):
    """What askTome takes: the numbers, the two parts' formulas, the dungeons"""
    numbers = numbers or tome.numbers()
    if facts is None:
        facts, names = dungeons.load()
    return dict(N=numbers, PLAYER=tome.math("player"), PARTY=tome.math("party"),
                DUNGEONS=dungeons.page_facts(facts, names, numbers["party"]))


def results(**more):
    """What the math gives for the fixed set and every dungeon, by the values of the chain"""
    b = dict(book(), **more)
    return asked("return askTome(N,PLAYER,PARTY,DUNGEONS).results(SET)", SET=the_set(b["N"]), **b)


# ----- What moves -----

def moves(old, new):
    """What differs: (value, case, old, new); a case only one of them has is no move of a result"""
    out = []
    for value in new:
        for case, x in new[value].items():
            y = old.get(value, {}).get(case, x)
            if x != y and not (isinstance(x, (int, float)) and isinstance(y, (int, float)) and abs(x - y) <= 2e-4 * max(1, abs(y))):
                out.append((value, case, y, x))
    return out


def print_of(v):
    return hashlib.sha256(json.dumps(v, ensure_ascii=False, sort_keys=True).encode("utf-8")).hexdigest()[:16]


def kept(ref=None):
    """results.json, this folder's or the one at a commit (None when it has none)"""
    if ref is None:
        return json.load(open(RESULTS, encoding="utf-8")) if os.path.exists(RESULTS) else None
    text = at(ref, "docs/tome/results.json")
    return json.loads(text) if text else None


def at(ref, path):
    """A file of the repository at a commit, None when it isn't there"""
    ran = subprocess.run(["git", "-C", tome.REPO, "show", "%s:%s" % (ref, path)], capture_output=True, text=True, encoding="utf-8")
    return ran.stdout if ran.returncode == 0 else None


def in_words(chain, moved, most=12):
    """What moved, a line per value: how many of its results, and the first of them"""
    out = []
    for value in dict.fromkeys(m[0] for m in moved):
        mine = [m for m in moved if m[0] == value]
        out.append("%s: %d (%s%s)" % (chain[value]["name"], len(mine), "; ".join("%s: %s to %s" % (c, a, b) for _, c, a, b in mine[:most]),
                                      "; and more" if len(mine) > most else ""))
    return out


def dumps(kept_):
    """results.json as text: the entries, then one line per result, so a change of one is one line of a pull request"""
    j = lambda v: json.dumps(v, ensure_ascii=False)
    return '{\n"entries": [\n%s\n],\n"results": {\n%s\n}\n}\n' % (
        ",\n".join(j(e) for e in kept_["entries"]),
        ",\n".join("%s: {\n%s\n}" % (j(v), ",\n".join("%s: %s" % (j(c), j(x)) for c, x in cases.items())) for v, cases in kept_["results"].items()))


def keep(why, decision=None):
    """Writes results.json: the results as they are now, and an entry that says why they moved. decision: Holger's yes in his
    words, which makes it the next edition; the chapter Editions shows every entry"""
    was = kept() or {"entries": [], "results": {}}
    now = results()
    moved = moves(was["results"], now)
    last = was["entries"][-1]["edition"] if was["entries"] else 0
    assert last or decision, "the first entry is an edition"
    entry = dict(edition=last + 1 if decision else last, date=datetime.date.today().isoformat(), why=why, decision=decision,
                 moved=in_words(checks()["values"], moved), results=print_of(now))
    with open(RESULTS, "w", encoding="utf-8", newline="\n") as f:
        f.write(dumps(dict(entries=was["entries"] + [entry], results=now)))
    return entry


# ----- The blind rebuild -----

def blind_cases(chapter, n=40):
    return asked("return askTome(N,PLAYER,PARTY,DUNGEONS).cases(C,K)", C=chapter, K=n, **book())


# What a chapter takes from others as functions, in words: as GIVEN in checks.js has them
GIVEN = {
    "score": """given.fightImpact(fight): the Impact of a fight, a list of [level, Power]
given.partyImpact(fight, players): the Impact of five players in that fight, what the party loses without a tank or healer taken off
given.killsWithExperience(kills, players): the share of the kills, 0 to 1, that gives somebody in the party experience""",
    "start-level": """given.fightImpact(fight) and given.partyImpact(fight, players): the Impact of both sides
given.score(fight, players): the party's score on one fight, not rounded""",
}
# What the names in the questions mean, where the names don't say it: no word of the formula
NAMES = {
    "power": "`gearLoses`, `brokenLoses`: percent of Power, worked out in the chapter Fit and Durability. A signal that isn't there wasn't read.",
    "pace": "`repairMinutes`: the minutes Durability costs this player, worked out in the chapter Fit and Durability. A signal that isn't there wasn't read.",
    "gear": "`mostWornItem`: its durability in percent. `pawnBetter`: how much better the item in the bags is, in percent. `gearLoses`: percent of Power. `brokenLoses`: percent of the Power that is left after it.",
    "colors": "`color`: green, orange or red; null where the signal doesn't count.",
    "impact": "A fight: a list of [level, Power]. `memberAgainstTheseEnemies`: the member's Impact against this fight, before what a weak "
              "tank or healer takes from the whole party. `party`: what all five bring against it.",
    "boss-power": "`counted` null: nobody has counted this boss. `impact`: the Impact of the whole fight, with everything the page lists.",
    "score": "A fight: a list of [level, Power]. `kills`: [enemy level, how many]; null: not known, and then all count as giving experience. "
             "`score`: the whole number the page shows.",
    "experience": "`kills`: [enemy level, how many]; null: the page has no count of them for this dungeon. `highestGrayEnemy`: 0 for none. "
                  "`killsWithExperience`: a share from 0 to 1, for a party with players of these levels.",
    "runs": "`enemies`: [enemy level, how many of them stand in the dungeon]. `killsPerRun`: how many enemies a run kills, spread over the levels as "
            "`enemies` are. `otherDungeons`: [start level, last level] of every other dungeon of the faction. "
            "`experienceForEachOfFive`: from one elite enemy in a dungeon, not rounded.",
    "measured": "`secondsSinceLoadingScreen`: 0 while one shows, null when there was none. `secondsUntouched`: since the player last did anything. "
                "`backgroundCap` null: it is off. `minutes`: how long the readings span. `min` null: there is nothing to show. "
                "`item`: `judgedAs` is its durability in percent. `sent`: what the level takes, as it is sent; `left` and `rested` too.",
    "start-level": "A fight: a list of [level, Power]. A player: `{ role: \"Tank\", \"Healer\" or \"Damage\", level, power }`. "
                   "`lastLevel`: worked out in the chapter What still gives experience; `start` is never above it.",
}
# One signal after the other, where a chapter shows only the one picked
SIGNALS = {"power": "POWER", "pace": "PACE", "gear": "[2,S.findIndex(q=>q[0]=='Durability')]", "colors": "S.map((q,i)=>i)"}

READ = """;const RD={},Tt=h=>{const d=document.createElement('div');d.innerHTML=h.replace(/<\\/div>(?=<div)/g,'$&\\n');return d.textContent};for(const x of LIST)if(x.formula){B.go(x.id);show();const tips=[];
document.querySelectorAll('#leaf [data-t]').forEach(el=>{const[t,a]=el.dataset.t.split(':'),b=el.getBoundingClientRect();const q=view?.tip?.(t,a,el,b.left+b.width/2);if(q)tips.push((Array.isArray(q)?q.filter(Boolean).join(' '):q).trim())});
const G=B.sets();RD[x.id]={title:x.title,question:x.question,formula:Tt(x.formula()),drawn:x.formula(),words:Tt(x.words()),text:$('leaf').innerText,tips:[...new Set(tips)],
numbers:(x.uses||[]).map(id=>{const g=G.find(g=>g.id==id);return{title:g.title,note:g.note||'',rows:g.rows.map(r=>`${r.label}: ${B.show(B.get(r.path),r.unit)}`)}}),
fixed:FIXED(B.num).map(([p,n,v])=>`${n}: ${v}`)}}
const P7=B.player;RD.signals=Object.fromEntries(Object.entries(ASKED).map(([c,l])=>[c,l(P7).map(i=>[P7.S[i][0],P7.S[i][2],P7.S[i][5].map(r=>r.name),P7.S[i][7](P7.V[i]).map(Tt)])]));
const RO=document.createElement('script');RO.type='application/json';RO.id='report';RO.textContent=JSON.stringify(RD).replace(/</g,'\\u003c');document.body.append(RO);"""


def blind(chapter):
    """What a fresh Claude gets: the chapter's words, its numbers and the questions. Nothing of the formula's code, and no
    answers"""
    read = opened(tome.page_html(), READ.replace("ASKED", "{%s}" % ",".join(
        "'%s':T=>{const{S,POWER,PACE}=T;return %s}" % x for x in SIGNALS.items())))
    r, cases = read[chapter], blind_cases(chapter, 60)
    shapes = {}
    for c in cases:                            # one question of every kind
        shapes.setdefault((str(sorted(c["in"])), str(c["in"].get("signal")), str(sorted(c["out"]))), c)
    lines = ["# %s" % r["title"], "", r["question"], "", "Formula: " + r["formula"], "", r["words"], "", "## The page, with an example",
             "", re.sub(r"\n\s*\n+", "\n", r["text"]).strip(), "", "## Its tooltips", ""] + ["- " + t for t in r["tips"]]
    if chapter in SIGNALS:
        lines += ["", "## What the page says about each signal when it is picked, with the example's readings", ""]
        for name, note, reads, says in read["signals"][chapter]:
            lines += ["### %s%s" % (name, " (%s)" % note if note else ""), "Readings: " + ", ".join(reads)] + ["- " + s for s in says]
    lines += ["", "## The numbers behind it", ""]
    for g in r["numbers"]:
        lines += ["### " + g["title"]] + ([g["note"]] if g["note"] else []) + ["- " + x for x in g["rows"]]
    lines += ["", "Set, with no slider: " + "; ".join(r["fixed"]), "", "## What is asked", "",
              "Write `const answer = (input, given) => ({ ... })` in plain JavaScript. It gets inputs like these and gives an object "
              "with the names listed. Numbers are not rounded unless the page says so.", ""]
    for c in shapes.values():
        lines += ["- input `%s`" % json.dumps(c["in"], ensure_ascii=False), "  gives " + ", ".join("`%s`" % k for k in c["out"])]
    lines += ["", NAMES[chapter]] if chapter in NAMES else []
    if chapter in GIVEN:
        lines += ["", "What other chapters work out is given as functions:", GIVEN[chapter]]
    return "\n".join(lines) + "\n"


def compared(chapter, answer, n=200):
    """The questions whose answer isn't the book's: [question, the book's, the answer's]"""
    return asked("""const A=askTome(N,PLAYER,PARTY,DUNGEONS),f=new Function(TEXT+'\\nreturn answer')(),G=A.GIVEN[C]||{},out=[];
const same=(a,b)=>a===b||a==null&&b==null||typeof a=='number'&&typeof b=='number'&&Math.abs(a-b)<=1e-3*Math.max(1,Math.abs(a));
for(const q of A.cases(C,K)){let got;try{got=f(JSON.parse(JSON.stringify(q.in)),G)}catch(e){got={error:String(e)}}
if(!got||Object.keys(q.out).some(k=>!same(q.out[k],got[k])))out.push([q.in,q.out,got])}return out""", TEXT=answer, C=chapter, K=n, **book())


# ----- The draft's page -----

BROWSER = next((b for b in ("google-chrome", "google-chrome-stable", "chromium", "chromium-browser", "/opt/pw-browsers/chromium")
                if shutil.which(b)), None)


def opened(page, script):
    """A built page in a browser with a script at the end of its own: what the script puts into #report"""
    page = re.sub(r'<link rel="stylesheet"[^>]*>|@font-face\{[^}]*\}', "", page)               # no font from the network
    head, tail = page.rsplit("}</script></body>", 1)
    with tempfile.TemporaryDirectory() as folder:
        path = os.path.join(folder, "page.html")
        with open(path, "w", encoding="utf-8") as f:
            f.write(head + script + "}</script></body>" + tail)
        ran = subprocess.run([BROWSER, "--headless", "--no-sandbox", "--disable-gpu", "--window-size=1280,900",
                              "--user-data-dir=" + os.path.join(folder, "profile"), "--dump-dom", "file://" + path],
                             capture_output=True, text=True, encoding="utf-8", timeout=120)
    found = re.search(r'id="report">(.*?)</script>', ran.stdout, re.S)
    return json.loads(found[1]) if found else {"errors": ["no report: " + ran.stderr[-300:]]}


@contextlib.contextmanager
def edition_at(ref):
    """The tome and the dungeons as they were at a commit"""
    source, read = tome.source, dungeons._read
    tome.source = lambda name: at(ref, "docs/tome/" + name)
    dungeons._read = lambda path, _=None: read(path, ref)
    try:
        yield
    finally:
        tome.source, dungeons._read = source, read


def _leaves(v, path=""):
    if isinstance(v, (dict, list)) and v:
        return {p: x for k, c in (v.items() if isinstance(v, dict) else enumerate(v)) for p, x in _leaves(c, "%s.%s" % (path, k) if path else str(k)).items()}
    return {path: v}


def _pieces(old, new):
    """The lines of a formula that differ, old beside new"""
    a, b, out = old.splitlines(), new.splitlines(), []
    for what, i, j, k, m in difflib.SequenceMatcher(None, a, b, autojunk=False).get_opcodes():
        if what != "equal":
            out.append(["\n".join(a[i:j]), "\n".join(b[k:m])])
    return out


def _said(out):
    """An example's result as a line"""
    if list(out) == ["counts"]:
        return "It counts" if out["counts"] else "It doesn\u2019t count"
    line = ", ".join("%s %s" % (re.sub(r"[A-Z]|-", lambda m: " " + m[0].strip("-").lower(), k),
                                json.dumps(v, ensure_ascii=False).replace('"', "")) for k, v in out.items())
    return line[:1].upper() + line[1:]


def draft(name, ref="origin/main", notes="", cases=2000):
    """What the draft's page shows: this folder's math against the edition at ref"""
    hand, new = checks(), book()
    with edition_at(ref):
        old = book()
        was = asked("return askTome(N,PLAYER,PARTY,DUNGEONS).results(SET)", SET=the_set(old["N"], hand), **old)      # its own checks.js
        before = opened(tome.page_html(), READ.replace("ASKED", "{}"))
    after = opened(tome.page_html(), READ.replace("ASKED", "{}"))
    now = asked("return askTome(N,PLAYER,PARTY,DUNGEONS).results(SET)", SET=the_set(new["N"], hand), **new)
    moved = moves(was, now)
    told = at(ref, "docs/tome/checks.json")
    told = json.loads(told) if told else {"examples": [], "laws": []}
    given = asked("const A=askTome(N,PLAYER,PARTY,DUNGEONS),few=x=>typeof x=='number'?+x.toFixed(3):Array.isArray(x)?x.map(few):x;"
                  "return EX.map(e=>{const o=A.ask[e.chapter](e.in);return Object.fromEntries(Object.keys(e.out).map(k=>[k,few(o[k])]))})",
                  EX=hand["examples"], **new)
    broken = asked("return askTome(N,PLAYER,PARTY,DUNGEONS).laws(K)", K=cases, **new)
    same = lambda a, b: a == b or (isinstance(a, (int, float)) and isinstance(b, (int, float)) and abs(a - b) <= 2e-3 * max(1, abs(a)))
    examples = []
    for e, g in zip(hand["examples"], given):
        off = {k: v for k, v in g.items() if not same(e["out"][k], v)}
        if off or e not in told["examples"]:
            examples.append(dict(chapter=e["chapter"], title=e["title"], steps=e["steps"], says=_said(e["out"]), gives=_said(off)))
    laws = [dict(says=w["says"], exceptions=w.get("exceptions", []), broken=next((x for x, why in broken[w["id"]] if why is None), None))
            for w in hand["laws"]]
    laws = [w for w, h in zip(laws, hand["laws"]) if w["broken"] or h not in told["laws"]]
    texts = [dict(title=after[c]["title"], old=before.get(c), new=after[c]) for c in after
             if c != "signals" and [before.get(c, {}).get(k) for k in ("formula", "words")] != [after[c][k] for k in ("formula", "words")]]
    a, b = _leaves(old["N"]), _leaves(new["N"])
    pair = lambda value, case: [was.get(value, {}).get(case, now[value][case]), now[value][case]]
    lead, *rest = (notes.strip() or "What changes, what moves with it, and what there is to say yes to.").split("\n")
    said, head = [], ""
    for line in rest:
        if line.startswith("# "):
            head = line[2:]
        elif line.strip():
            said.append([head, [x.strip() for x in line.strip()[1:-1].split("|")] if line.startswith("|") else line.strip()])
            head = ""
    ask = " and ".join(x for x in ["%d examples worked out by hand" % len(examples) if examples else "",
                                   "%d laws" % len(laws) if laws else ""] if x)
    return dict(
        name=html.escape(name), lead=html.escape(lead), notes=said, cases="{:,}".format(cases),
        sum=["%d results move" % len(moved) if moved else "No result moves", "To say yes to: %s." % ask if ask else "Every example and every law holds."],
        numbers=[[p, a.get(p), b.get(p)] for p in dict.fromkeys([*a, *b]) if a.get(p) != b.get(p)],
        code=[["%s.js" % part] + x for part in ("player", "party") for x in _pieces(old[part.upper()], new[part.upper()])],
        texts=[dict(t, **{side: t[side] and dict(formula=t[side]["drawn"], words=t[side]["words"]) for side in ("old", "new")}) for t in texts],
        facts=dungeons.changes(ref) or [], moves=in_words(hand["values"], moved), parties=list(hand["parties"]), examples=examples, laws=laws,
        dungeons=[dict(name=d["name"], start=pair("start", d["name"]), last=pair("last", d["name"]),
                       runs=[pair("runs", c) for c in ("%s, %s" % (d["name"], side) for side in dungeons.SIDES) if c in now["runs"]], scores=[pair("score", "%s on %s" % (n, d["name"])) for n in hand["parties"]])
                  for d in new["DUNGEONS"]],
        players=[dict(name=n, moved=any(m[1] == n for m in moved), phrase=pair("phrase", n),
                      **{k: [round(x, 1) if k != "shown" else x for x in pair(v, n)] for k, v in (("shown", "shown"), ("power", "power"), ("pace", "pace"))})
                 for n in hand["players"]])


def draft_page(data):
    """The whole book with the draft's page first, its own storage and its own name"""
    own = dict(edition=None, date=None, why=html.unescape(data["name"]), decision=None, moved=data["moves"])
    page = tome.page_html(draft=tome._fill(tome.source("draft.html"), {"DRAFT": tome._json(data)}), editions=tome.entries() + [own])
    return page.replace("const KEY='tome-", "const KEY='tome-draft-").replace("<title>Tome of Formulae</title>", "<title>Draft: %s</title>" % data["name"])


# ----- The commands -----

def apply(text):
    """The numbers of a text of "Copy the changes" into numbers.json, each checked against the one it replaces"""
    changed = json.loads(text[text.index("{"):text.rindex("}") + 1])
    numbers = tome.numbers()
    for path, value in changed.items():
        *way, last = [int(k) if k.isdigit() else k for k in path.split(".")]
        home = numbers
        for k in way:
            home = home[k]
        assert isinstance(home[last], (int, float)) and isinstance(value, (int, float)), "%s is no number of the math" % path
        home[last] = value
    line, source = [], tome.source("numbers.json")
    for path, value in changed.items():
        source = _put(source, path.split("."), value)
        line.append("%s: %s" % (path, value))
    assert json.loads(source) == numbers, "numbers.json isn't written as this expects: change it by hand"
    with open(os.path.join(tome.SOURCE, "numbers.json"), "w", encoding="utf-8", newline="\n") as f:
        f.write(source)
    return line


def _put(text, path, value):
    """numbers.json with one number changed and every other byte as it was"""
    scan, i = json.JSONDecoder(), 0

    def space(i):
        while text[i] in " \n\t\r":
            i += 1
        return i
    for key in path:
        i = space(i)
        is_list, i, n = text[i] == "[", i + 1, 0
        while True:
            i = space(i)
            if is_list:
                name = str(n)
            else:
                name, i = scan.raw_decode(text, i)
                i = space(space(i) + 1)
            if name == key:
                break
            _, i = scan.raw_decode(text, i)
            i, n = space(i) + 1, n + 1           # over the comma
    _, end = scan.raw_decode(text, i)
    return text[:i] + json.dumps(value) + text[end:]


def main(args):
    what, *more = args or [""]
    if what == "apply" and len(more) == 1:
        print("\n".join(apply(open(more[0], encoding="utf-8").read())))
    elif what == "moves" and len(more) < 2:
        ref, hand = (more or ["origin/main"])[0], checks()
        with edition_at(ref):
            old = results()
        moved = moves(old, results())
        print("\n".join(in_words(hand["values"], moved)) or "Nothing moves against %s" % ref)
    elif what == "page" and 0 < len(more) < 4:
        notes = more.pop() if more[-1].endswith(".txt") else None
        page = draft_page(draft(more[0], *more[1:], notes=open(notes, encoding="utf-8").read() if notes else ""))
        os.makedirs(tome.OUT, exist_ok=True)
        with open(os.path.join(tome.OUT, "draft.html"), "w", encoding="utf-8", newline="\n") as f:
            f.write(page)
        print("built _tome/draft.html\nsha256 " + tome.sha256(page))
    elif what == "keep" and (len(more) == 1 and more[0] != "--edition" or len(more) == 3 and more[0] == "--edition" and more[2].strip()):
        entry = keep(*more[-2:]) if len(more) == 3 else keep(more[0])
        print("edition %d, %s\n%s" % (entry["edition"], entry["why"], "\n".join(entry["moved"]) or "no result moved"))
    elif what == "blind" and len(more) == 1:
        print(blind(more[0]))
    elif what == "blind" and len(more) == 2:
        wrong = compared(more[0], open(more[1], encoding="utf-8").read())
        print("%d of 200 questions answered as the book does" % (200 - len(wrong)))
        for q in wrong[:5]:
            print("asked %s\n  the book %s\n  the answer %s" % tuple(json.dumps(x, ensure_ascii=False) for x in q))
        return 1 if wrong else 0
    else:
        print(__doc__)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
