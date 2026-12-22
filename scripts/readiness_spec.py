"""The readiness math's numbers, from the double pyramid into the add-on (Holger, 22 Dec 2026: "this double pyramid
artefact IS and STAYS the spec for the math in the addon").

docs/readiness/pyramid.html holds every number once, as JSON in its <script id="spec"> block. This writes them into
ReadinessSpec.lua (PR.SPEC), the only place the add-on has them; tests/areas/power_pace.py fails when the file isn't what
the page gives, and runs the page's own math against the add-on's.

  python scripts/readiness_spec.py          writes ReadinessSpec.lua
  python scripts/readiness_spec.py check    fails when ReadinessSpec.lua isn't what the page gives

load() gives other scripts the numbers (scripts/site.py reads the phrases), math() the page's math for the tests.
"""
import json
import os
import re
import sys

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PAGE = os.path.join(REPO, "docs", "readiness", "pyramid.html")
LUA = os.path.join(REPO, "ReadinessSpec.lua")
HEAD = """-- Layer: shared
-- AllSet: the numbers of the readiness math (PR.SPEC): every weight, curve, limit, color edge and phrase. Written by
-- scripts/readiness_spec.py from docs/readiness/pyramid.html, the double pyramid, which is the spec. Never edit by hand:
-- change the page, then run the script.
local _, ns = ...
ns.PR.SPEC = """


def _page():
    return open(PAGE, encoding="utf-8").read()


def load(page=None):
    """The spec block's numbers"""
    return json.loads(re.search(r'id="spec">(.*?)</script>', page or _page(), re.S)[1])


def math(page=None):
    """The page's own math: everything between // MATH and // END MATH, JavaScript that touches no page element"""
    return re.search(r"// MATH:[^\n]*\n(.*?)// END MATH", page or _page(), re.S)[1]


def _key(k):
    return k if re.fullmatch(r"[A-Za-z_]\w*", k) else "[%s]" % json.dumps(k)


def _lua(v, depth=0):
    if isinstance(v, dict):
        pad = "    " * (depth + 1)
        flat = "{ %s }" % ", ".join("%s = %s" % (_key(k), _lua(x, depth + 1)) for k, x in v.items())
        if depth > 0 and len(flat) + len(pad) <= 100 and "\n" not in flat:
            return flat
        return "{\n%s%s}" % ("".join("%s%s = %s,\n" % (pad, _key(k), _lua(x, depth + 1)) for k, x in v.items()),
                              "    " * depth)
    if isinstance(v, list):
        flat = "{ %s }" % ", ".join(_lua(x, depth + 1) for x in v)
        pad = "    " * (depth + 1)
        if len(flat) + 4 * depth <= 100:
            return flat
        return "{\n%s%s}" % ("".join("%s%s,\n" % (pad, _lua(x, depth + 1)) for x in v), "    " * depth)
    return json.dumps(v, ensure_ascii=False)


def lua(page=None):
    """ReadinessSpec.lua as the page gives it"""
    return HEAD + _lua(load(page)) + "\n"


def main(args):
    want = lua()
    if args == ["check"]:
        have = open(LUA, encoding="utf-8").read() if os.path.exists(LUA) else ""
        if have != want:
            print("ReadinessSpec.lua isn't what docs/readiness/pyramid.html gives: run python scripts/readiness_spec.py")
            return 1
        print("ReadinessSpec.lua is what the page gives")
        return 0
    if args:
        print(__doc__)
        return 2
    with open(LUA, "w", encoding="utf-8") as f:
        f.write(want)
    print("wrote ReadinessSpec.lua")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
