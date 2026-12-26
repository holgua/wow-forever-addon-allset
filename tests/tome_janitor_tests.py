# The tome janitor's script (scripts/tome_janitor.py, .claude/skills/tome-janitor/SKILL.md; Holger, 25 Dec 2026): which
# chapter comes next, the proof that a simpler formula gives the same results, what one step and what each number does, the
# question without the book's answer. Run by run_tests.py, which defines check() and REPO.
import contextlib as _cl
import io as _io
import json as _json
import tempfile as _tf

sys.path.insert(0, os.path.join(REPO, "scripts"))
import tome as _tome  # noqa: E402
import tome_draft as _draft  # noqa: E402
import tome_janitor as tj  # noqa: E402

# Tonight's chapter: his yes, then the open findings, then what changed, then nothing
_order = ["readiness", "gear", "runs"]
_find = lambda i, c, kind="moves", state="open": dict(id=i, chapter=c, kind=kind, state=state, what="x")
_seen = {c: dict(print="p", model="m", files=[c + ".lua"], code="k") for c in _order}
_next = lambda findings=(), seen=_seen, model="m", prints=lambda c: "p", busy=(), codes=lambda files: "k": tj.tonight(_order, findings, seen, model, prints, busy, codes)
check_eq(_next([_find(1, "gear"), _find(2, "runs", state="yes")]), ("runs", "Holger said yes"), "tome janitor: what he said yes to comes first")
check_eq(_next([_find(1, "runs"), _find(2, "gear"), _find(3, "readiness", state="dropped")])[0], "gear",
         "tome janitor: an open finding by the book's order; a dropped one is none")
_asked = [_find(i, "readiness", state="asked") for i in range(tj.WAITING)]
check_eq(_next(_asked + [_find(8, "gear"), _find(9, "runs", "same")])[0], "runs",
         "tome janitor: three questions wait, so no night asks another; what moves no result goes on")
check_eq(_next(_asked + [_find(8, "gear")])[0], None, "tome janitor: only questions left and three wait: a skip")
check_eq(_next(prints=lambda c: "new" if c == "gear" else "p"), ("gear", "it changed"), "tome janitor: a chapter that changed")
check_eq(_next(seen={c: _seen[c] for c in ("readiness", "gear")}), ("runs", "never looked at"), "tome janitor: a chapter never looked at")
check_eq(_next(model="n"), ("readiness", "another Claude model"), "tome janitor: another Claude model looks again")
check_eq(_next(codes=lambda files: "l" if files == ["runs.lua"] else "k"), ("runs", "its code in the add-on changed"),
         "tome janitor: the add-on's file a chapter was compared with changed")
check_eq(_next(), (None, "no chapter changed"), "tome janitor: nothing changed: a skip")
check_eq(_next([_find(1, "gear")], busy=["#9"]), (None, "open pull requests change the math (#9)"),
         "tome janitor: a skip while somebody else's pull request is at the math")

# The proof, on the edition as it is: the 59 numbers of the experience per level as the formula they come from
_book = _draft.book()
_shorter = _json.loads(_json.dumps(_book["N"]))
_shorter["party"]["runs"]["levelUp"] = {"kill": 8, "base": 45, "perLevel": 5, "late": [1, 3, 6], "from": 28, "each": 5}
_party = _book["PARTY"].replace("const restXp", "const toNext=l=>{const u=M.runs.levelUp,n=l-u.from;return 100*Math.round((u.kill*l+(n<1?0:u.late[n-1]"
                                "??u.each*(n-2)))*(u.base+u.perLevel*l)/100)};\nconst restXp", 1).replace("M.runs.levelUp[l-1]", "toNext(l)")
_source, _reads = _tome.source, _draft.edition_at


def _new_checks(name):
    """checks.js as the change would leave it: the table's reader asks the formula"""
    text = _source(name)
    return text.replace("N.party.runs.levelUp[l-1]", "Q.toNext(+l)").replace("restXp,countRuns", "restXp,toNext,countRuns") \
        .replace("R=N.party.runs.levelUp", "R=[...Array(59)].map((_,i)=>Q.toNext(i+1))") if name == "checks.js" else text


@_cl.contextmanager
def _as_it_is(ref):
    """The edition to compare with is this folder's, so the test needs no history"""
    _tome.source, now = _source, _tome.source
    try:
        yield
    finally:
        _tome.source = now


_tome.source, _draft.edition_at = _new_checks, _as_it_is
try:
    _out, _count, _before, _after = tj.same("", dict(_book, N=_shorter, PARTY=_party), 600)
    check(not _out and tj.simpler(_before, _after) and _before["numbers"] - _after["numbers"] == 51,
          "tome janitor: a table as the formula it comes from is the same and simpler", (_out[:3], _before, _after))
    _off = _json.loads(_json.dumps(_shorter))
    _off["party"]["runs"]["levelUp"]["late"][0] = 2
    check(any("rest-xp: level 29" in x for x in tj.same("", dict(_book, N=_off, PARTY=_party), 100)[0]),
          "tome janitor: one level's experience a little off is found")
finally:
    _tome.source, _draft.edition_at = _source, _reads
check(not tj.simpler(_before, _before), "tome janitor: the same formula again is not simpler")
check(not tj.simpler(_before, dict(_before, numbers=_before["numbers"] - 1, signs=_before["signs"] + 400)),
      "tome janitor: one number less for much more formula is not simpler")
check_eq([tj.differ(1, 1 + 1e-12), tj.differ({"a": [1, True]}, {"a": [1, True]}), tj.differ({"a": [99, 1]}, {"a": [100, 1]}),
          tj.differ({"a": 1}, {"b": 1}), tj.differ(None, 0)],
         [None, None, "a 0: 99 to 100", ": only one of them has a, b", ": None to 0"],
         "tome janitor: a computer's rounding is no difference, every other one is named")

# What one step does
_steps = tj.lab(tj.STEPS, C="gear")
check(_steps["level"]["gearLoses"]["step"] == [9, 10] and _steps["level"]["gearLoses"]["most"] > 20,
      "tome janitor: the step where empty slots start to count stands out", _steps["level"])
check_eq(sorted(set(tj.chapters()) ^ set(tj.lab("return Object.keys(MAKE).filter(c=>A.ask[c](MAKE[c]()))"))), [],
         "tome janitor: every chapter with math has its questions in LAB (scripts/tome_janitor.py)")
_nothing = _json.loads(_json.dumps(_book["N"]))
_nothing["player"]["spare"] = 7
_swept = tj.lab(tj.SWEEP, C="pace", PATHS=[["player", "spare"], ["player", "drinks", "enough"]], PART="player", N=_nothing)
check(_swept[0]["most"] == 0 and _swept[0]["own"] == 0 and _swept[1]["most"] > .5 and _swept[1]["own"] > 0,
      "tome janitor: a number nothing needs is seen, and one that counts", _swept)
check_eq(tj.typed("// 7 things\nconst a=x=>x*99+M.top.5+100,b=[R('5 to 7',0,30)],c='8',d=`${9}`,e=x/99;"),
         [("99", 2, "const a=x=>x*99+M.top.5+100,b=[R],c='',d='',e=x/99"[:len("const a=x=>x*99") + 25])],
         "tome janitor: the numbers typed into a formula, without comments, sentences and sliders")

# An edition whose level stands somewhere else (26 Dec 2026: `same` stopped with a KeyError): checks.js says where it reads it
_moved = _json.loads(_json.dumps(_book["N"]["player"]))
_moved["snacks"] = {"fromLevel": 7}
_tome.source = lambda name: _source(name).replace("'Buff food':'food'", "'Buff food':'snacks'") if name == "checks.js" else _source(name)
try:
    _levels = _draft.levels(_moved)
finally:
    _tome.source = _source
check_eq((_levels["Buff food"], _levels["Mana potions"], "Ankh" in _levels), (7, _moved["food"]["fromLevel"], False),
         "tome janitor: from which level a signal counts is read where the edition has it")

# What stands twice: sentences planted in two chapters and in a file every chapter shares, and a box two chapters draw
_plant = {"chapters/pace.html": ("<script>", "<p>A broken wagon wheel stops everybody for hours. It never rains there.</p><p>Everybody stops for hours when a wagon wheel is broken.</p><script>"),
          "chapters/gear.html": ("<script>", "<p>One broken wagon wheel stops everybody for many hours.</p><script>"),
          "sets.js": ("const ", "const WHEEL='A broken wagon wheel is no reason to sell the horse';\nconst ")}
_as_is = tj.repeats("pace")
_tome.source = lambda name: _source(name).replace(*_plant[name], 1) if name in _plant else _source(name)
try:
    _twice = [x for x in tj.repeats("pace") if "wagon" in x[1]]
finally:
    _tome.source = _source
check_eq([(round(n, 2), s[:8], where, x[:8]) for n, s, where, x in _twice],
         [(1, "A broken", "chapters/pace.html", "Everybod"), (.75, "A broken", "chapters/gear.html", "One brok"), (.75, "Everybod", "chapters/gear.html", "One brok")],
         "tome janitor: a sentence that stands again, in its own chapter and in another, the most alike first; one that only shares words is none")
check_eq([x for x in _as_is if "wagon" in x[1]], [], "tome janitor: nothing planted, nothing found")
check_eq({c: sorted(tj.drawn(c)) for c in ("start-level", "impact", "measured")},
         {"start-level": ["levelBar", "listed"], "impact": ["chart", "drawImpact"], "measured": []},
         "tome janitor: the pictures a chapter shares with others")
check("score" in tj.drawn("impact")["drawImpact"] and "impact" not in tj.drawn("impact")["drawImpact"], "tome janitor: and which chapters draw them too")

# The questions for a formula of its own; what the open book says
if _draft.BROWSER:
    _brief, _said = tj.question("start-level"), tj.read()
    check("What is asked" in _brief and "`start`" in _brief and _said["start-level"]["formula"] not in _brief
          and _said["start-level"]["words"] not in _brief and "const start" not in _brief,
          "tome janitor: the question holds nothing of the book's formula and words", _brief[:300])
    check(set(tj.chapters()) <= set(_said) and tj.print_of("runs", _said["runs"]) == tj.print_of("runs", _said["runs"])
          != tj.print_of("runs", dict(_said["runs"], words="other")), "tome janitor: a chapter's print is the same until it changes")

# The findings' file; what would move a result is a question of the book's, and only named here
_q = next(q for q in tj.tome.questions() if q["chapter"] in tj.chapters())
def _refused(what):  # noqa: E302
    with _tf.TemporaryDirectory() as d:
        try:
            return tj.main(["add", d, _q["chapter"], "moves", what]) and False
        except SystemExit as e:
            return "write it there first" in str(e)
check(_refused("two curves"), "tome janitor: a finding that moves a result needs its question in the book")  # noqa: E305
_asked = [tj.what_of(dict(kind=k, what=w), tj.tome.questions()) for k, w in (("same", "two curves"), ("moves", _q["id"]), ("moves", "gone"))]
check(_asked[0] == "two curves" and _q["asks"] in _asked[1] and _q["then"] in _asked[1] and "answered" in _asked[2],
      "tome janitor: a finding says the question's own words, or that it was answered", _asked)
with _tf.TemporaryDirectory() as _d, _cl.redirect_stdout(_io.StringIO()):
    _codes = [tj.main(a) for a in (["add", _d, "gear", "same", "two curves"], ["add", _d, _q["chapter"], "moves", _q["id"]],
                                   ["note", _d, "2", "asked", "a link"], ["add", _d, "nowhere", "same", "x"], ["note", _d, "1", "gone", "x"], ["seen", _d, "gear", "m"], ["seen", _d, "gear", "m", "NoFile.lua"])]
    _kept = [(f["id"], f["chapter"], f["kind"], f["state"]) for f in tj.stored(_d, "findings.json", [])]
check_eq((_codes, _kept), ([0, 0, 0, 2, 2, 2, 2], [(1, "gear", "same", "open"), (2, _q["chapter"], "moves", "asked")]),
         "tome janitor: findings are added and noted, a wrong chapter or state is refused; a chapter seen names the add-on's files")
check(tj.code_of(["Costs.lua"]) == tj.code_of(["Costs.lua"]) != tj.code_of(["Wear.lua"]) and tj.code_of(["Costs.lua", "Wear.lua"]) == tj.code_of(["Wear.lua", "Costs.lua"]),
      "tome janitor: the add-on's files have a print of their own, in any order")
