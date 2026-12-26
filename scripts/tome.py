"""The Tome of Formulae: all of AllSet's math in one book (Holger, 25 Dec 2026: "I want one single artifact. We will call it
the tome of formulae").

docs/tome/numbers.json holds every number of the math once: "player", the readiness math (the double pyramid's), and "party",
the math that grades a party against a dungeon (the Thunder Dome's). docs/tome/player.js and party.js hold the formulas,
JavaScript that touches no page element. This writes the player's numbers into ReadinessSpec.lua (PR.SPEC); scripts/dungeons.py
writes the party's into DungeonData.lua (PR.DUNGEON_SPEC). tests/areas/power_pace.py and thunder_dome.py run the book's
formulas against the add-on's, tests/areas/tome.py checks the book itself. docs/tome/README.md has the parts and how to
change something.

  python scripts/tome.py               writes ReadinessSpec.lua
  python scripts/tome.py check         fails when ReadinessSpec.lua isn't what numbers.json gives
  python scripts/tome.py page          builds the book, _tome/index.html, and the testers' page, _tome/tester.html
  python scripts/tome.py sha256        the book's checksum, to compare with the published one
  python scripts/tome.py sha256 tester the testers' page's: chapter 1 alone, public
"""
import hashlib
import json
import os
import re
import sys

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOURCE = os.path.join(REPO, "docs", "tome")
LUA = os.path.join(REPO, "ReadinessSpec.lua")
OUT = os.path.join(REPO, "_tome")
FIRST = "readiness"                  # the one chapter on the testers' page
HEAD = """-- Layer: shared
-- AllSet: the numbers of the readiness math (PR.SPEC): every weight, curve, limit, color edge and phrase. Written by
-- scripts/tome.py from docs/tome/numbers.json, the Tome of Formulae's, which is the spec. Never edit by hand: change that
-- file, then run the script.
local _, ns = ...
ns.PR.SPEC = """


def source(name):
    """One of the book's files"""
    with open(os.path.join(SOURCE, name), encoding="utf-8") as f:
        return f.read()


def numbers():
    """Every number of the math: player and party"""
    return json.loads(source("numbers.json"))


def math(part):
    """The formulas of a part, "player" or "party": JavaScript that touches no page element and reads its numbers from M"""
    return source(part + ".js")


# ----- The add-on's numbers -----

def _key(k):
    return k if re.fullmatch(r"[A-Za-z_]\w*", k) else "[%s]" % json.dumps(k)


def as_lua(v, depth=0):
    """A number, a text, a list or a table as Lua"""
    if isinstance(v, dict):
        pad = "    " * (depth + 1)
        flat = "{ %s }" % ", ".join("%s = %s" % (_key(k), as_lua(x, depth + 1)) for k, x in v.items())
        if depth > 0 and len(flat) + len(pad) <= 100 and "\n" not in flat:
            return flat
        return "{\n%s%s}" % ("".join("%s%s = %s,\n" % (pad, _key(k), as_lua(x, depth + 1)) for k, x in v.items()),
                              "    " * depth)
    if isinstance(v, list):
        flat = "{ %s }" % ", ".join(as_lua(x, depth + 1) for x in v)
        pad = "    " * (depth + 1)
        if len(flat) + 4 * depth <= 100:
            return flat
        return "{\n%s%s}" % ("".join("%s%s,\n" % (pad, as_lua(x, depth + 1)) for x in v), "    " * depth)
    return json.dumps(v, ensure_ascii=False)


def lua(player=None):
    """ReadinessSpec.lua as numbers.json gives it"""
    return HEAD + as_lua(player or numbers()["player"]) + "\n"


# ----- The book -----

def chapter_ids():
    """Every chapter in the book's order"""
    return [c for part in json.loads(source("contents.json")) for c in part["chapters"]]


def chapter(name):
    """A chapter's source: its style, its markup and its script"""
    return parts(source("chapters/%s.html" % name))


def parts(text):
    """A chapter's file in its three parts"""
    text = re.sub(r"\A<!--.*?-->\n", "", text, flags=re.S)
    style = re.match(r"<style>\n(.*?)</style>\n", text, re.S)
    text = text[style.end():] if style else text
    markup, script = re.fullmatch(r"(.*?)<script>\n(.*)</script>\n?", text, re.S).groups()
    return style[1] if style else "", markup, script


def _json(v):
    return json.dumps(v, ensure_ascii=False).replace("<", "\\u003c")       # never ends a script block


def _lines(entries):
    return ",\n".join(entries)


def _fill(text, marks):
    """The text with every mark replaced, each used, none left"""
    for mark, value in marks.items():
        assert "@%s@" % mark in text, "no @%s@" % mark
        text = text.replace("@%s@" % mark, value)
    return text


def _script(chapters, party, opening, read=chapter):
    """The book's script with these chapters, with Part 2's math or without it"""
    return _fill(source("book.js"), {
        "PLAYER": math("player") + source("player-view.js"), "PARTY": math("party") + source("party-view.js") if party else "",
        "SETS": source("sets.js") if party else "", "OPEN": opening,
        "CHAPTER_SCRIPTS": "\n".join("{adding=%s;\n%s}" % (json.dumps(c), read(c)[2]) for c in chapters)})


def entries():
    """Every entry of the editions, as python scripts/tome_draft.py keep wrote them: edition, date, why, decision, moved"""
    return [{k: e.get(k) for k in ("edition", "date", "why", "decision", "moved")} for e in json.loads(source("results.json"))["entries"]]


def values():
    """Every value the chapters hand on, as checks.json says it: name, range, unit, from (its chapter), is (its meaning)"""
    return json.loads(source("checks.json"))["values"]


def chain():
    """What each chapter with math takes from the others, by the values' ids, as checks.json says it"""
    return {c: x["takes"] for c, x in json.loads(source("checks.json"))["chain"].items()}


def formulas():
    """Every formula as it is written, by chapter (docs/tome/formulas.json): the chapter "All formulas" draws them, the other
    chapters take the one over them from here"""
    return json.loads(source("formulas.json") or "null")     # an edition before 26 Dec 2026 has none (tome_draft.edition_at)


def questions():
    """What nobody has settled yet (docs/tome/questions.json): id, chapter (the one it would change), needs (draft, facts, later),
    from (you, janitor, work), date, asks, now, then, links and notes (for whoever drafts it, not in the book); {player.runMinutes} in a text is that number as it is now"""
    return json.loads(source("questions.json") or "[]")      # an edition before 26 Dec 2026 has none (tome_draft.edition_at)


# ----- Where each number comes from (docs/tome/origins.json; the chapter "How sure each number is") -----

MARKS = ("measured", "worked", "estimate", "choice")


def origins():
    """What each number rests on: entries of name, numbers (each a path, with all below it), mark, why, and links, decided
    (the day of Holger's decision), when (it decides from when something counts, not how much), is (origin_print)"""
    return json.loads(source("origins.json") or "[]")        # an edition before 26 Dec 2026 has none (tome_draft.edition_at)


def leaves(v, path=()):
    """Every number by its path"""
    if isinstance(v, (dict, list)):
        return {p: x for k, c in (v.items() if isinstance(v, dict) else enumerate(v)) for p, x in leaves(c, path + (str(k),)).items()}
    return {".".join(path): v}


def _under(entry, path):
    return any(path == n or path.startswith(n + ".") for n in entry["numbers"])


def origin_print(entry, given):
    """A short print of an entry's mark and values: when one of them changes, it no longer fits"""
    return sha256(json.dumps([entry["mark"]] + [[p, v] for p, v in leaves(given).items() if _under(entry, p)]))[:6]


def origin_faults(entries, given):
    """What is wrong with the marks: a number with none or two, a path that is no number, a mark nobody knows, a mark that was
    given to another value, or changed without its print"""
    have, out = leaves(given), []
    for p in have:
        by = [e["name"] for e in entries if _under(e, p)]
        if len(by) != 1:
            out.append("%s has %s" % (p, "two marks: " + ", ".join(by) if by else "no mark"))
    for e in entries:
        out += ["%s: no number %s" % (e["name"], n) for n in e["numbers"] if not any(_under({"numbers": [n]}, p) for p in have)]
        if e["mark"] not in MARKS or not e["why"] or [x["name"] for x in entries].count(e["name"]) != 1:
            out.append("%s: needs one of the marks %s, a reason and a name of its own" % (e["name"], ", ".join(MARKS)))
        if e["is"] != origin_print(e, given):
            out.append("%s: a number or its mark changed. Read whether mark and reason hold, then write \"is\": \"%s\""
                       % (e["name"], origin_print(e, given)))
    return out


def page_html(facts=None, names=None, draft=None, editions=None):
    """The book: every chapter with the formulas, the numbers and the dungeons in it. draft: the page of a draft, put first
    (scripts/tome_draft.py); editions: the entries, with the draft's own"""
    import dungeons                  # it reads the numbers from here
    if facts is None:
        facts, names = dungeons.load()
    ids, pages, contents = chapter_ids(), [], json.loads(source("contents.json"))
    read = chapter
    if draft:
        ids, contents = ["draft"] + ids, [{"title": "The draft", "color": "e", "chapters": ["draft"]}] + contents
        read = lambda c: parts(draft) if c == "draft" else chapter(c)
    for c in ids:
        style, markup, _ = read(c)
        if markup.strip():
            pages.append('<template id="chapter-%s"><style>@scope (#leaf){\n%s}</style>\n%s</template>' % (c, style, markup))
    for name, given in (("editions", entries() if editions is None else editions), ("values", values()), ("chain", chain()),
                        ("questions", [{k: v for k, v in q.items() if k != "notes"} for q in questions()]), ("origins", [{k: v for k, v in e.items() if k != "is"} for e in origins()])) + ((("formulas", formulas()),) if formulas() else ()):
        pages.append('<script type="application/json" id="json-%s">%s</script>' % (name, _json(given)))
    return _fill(source("book.html"), {
        "CSS": source("book.css"), "CONTENTS": _json(contents),
        **({"LOOK": source("look.css")} if source("look.css") else {}),       # an edition before 26 Dec 2026 has none
        "NUMBERS": _json(numbers()),
        "DUNGEONS": "[\n%s\n]" % _lines(_json(d) for d in dungeons.page_facts(facts, names)),
        "SPELLS": "{\n%s\n}" % _lines("%s:%s" % (_json(i), _json(dict(name=names["spell"][i], **s)))
                                      for i, s in dungeons.load_spells()["spells"].items()),
        "SCRIPT": _script(ids, True, _fill(source("open.js"), dict({"TIPS": source("tips.js")}, **({"FORMULAS": source("formulas.js")} if formulas() else {}))), read),
        "CHAPTERS": "\n".join(pages)})             # last: an entry's text is never taken for a mark


def tester_html():
    """The testers' page: chapter 1 with an introduction of its own. It is public, so nothing about dungeons is in it"""
    style, markup, _ = chapter(FIRST)
    return _fill(source("tester.html"), {
        "CSS": source("book.css") + style.replace(":scope", ":root"),
        "CHAPTER": re.sub(r'<span class="book">.*?</span>', "", markup, flags=re.S), "NUMBERS": _json({"player": numbers()["player"]}),
        "SCRIPT": _script([FIRST], False, _fill(source("tester.js"), {"TIPS": source("tips.js")}))})


def sha256(text):
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def main(args):
    if args == ["check"]:
        have = open(LUA, encoding="utf-8").read() if os.path.exists(LUA) else ""
        if have != lua():
            print("ReadinessSpec.lua isn't what docs/tome/numbers.json gives: run python scripts/tome.py")
            return 1
        print("ReadinessSpec.lua is what the tome gives")
        return 0
    if args in (["sha256"], ["sha256", "tester"]):
        print(sha256(tester_html() if len(args) == 2 else page_html()))
        return 0
    if args == ["page"]:
        os.makedirs(OUT, exist_ok=True)
        for name, text in (("index.html", page_html()), ("tester.html", tester_html())):
            with open(os.path.join(OUT, name), "w", encoding="utf-8", newline="\n") as f:
                f.write(text)
            print("built _tome/%s\nsha256 %s" % (name, sha256(text)))
        return 0
    if args:
        print(__doc__)
        return 2
    with open(LUA, "w", encoding="utf-8") as f:
        f.write(lua())
    print("wrote ReadinessSpec.lua")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
