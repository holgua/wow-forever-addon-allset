# Changelog fragments (scripts/release_notes.py, run by .github/workflows/release.yml): pull requests write
# changes/<PR number>-<slug>.md, the release moves them into CHANGELOG.md under the next version.
# Run by run_tests.py, which defines check() and REPO.
import importlib.util as _ilu

_spec = _ilu.spec_from_file_location("release_notes", os.path.join(REPO, "scripts", "release_notes.py"))
rn = _ilu.module_from_spec(_spec)
_spec.loader.exec_module(rn)

GOOD = "- **Bag window.** Click a Bags row.\n\nNotes: reread\n"
check(rn.problems("115-bag-window.md", GOOD) == [] and rn.problems("interface-16100.md", GOOD) == [],
      "release notes: a fragment with a line and the Notes marker is fine, with a PR number or without")
check(len(rn.problems("Bag Window.md", GOOD)) == 1 and len(rn.problems("115_bag.md", GOOD)) == 1,
      "release notes: a name not <PR number>-<slug>.md is refused")
check(any("Notes: reread" in p for p in rn.problems("1-a.md", "- **A.** Text.\n")),
      "release notes: a fragment without \"Notes: reread\" at its end is refused (the Notes weren't reread)")
check(any("- " in p for p in rn.problems("1-a.md", "Bag window.\n\nNotes: reread\n")),
      "release notes: a fragment without a changelog line is refused")
check(any("heading" in p for p in rn.problems("1-a.md", "## 0.94-alpha\n\n- A.\n\nNotes: reread\n")),
      "release notes: a fragment with its own version heading is refused")
check(any("ellipsis" in p for p in rn.problems("1-a.md", "- Shows the bags...\n\nNotes: reread\n"))
      and rn.problems("1-a.md", "- Shows \"Checking...\" first.\n\nNotes: reread\n") == [],
      "release notes: an ellipsis is refused, the progress marker \"Checking...\" isn't")
check(rn.order(["120-b.md", "README.md", "interface-16100.md", "9-a.md", "115-c.md"])
      == ["9-a.md", "115-c.md", "120-b.md", "interface-16100.md"],
      "release notes: fragments by PR number (9 before 115), then those without one, README.md left out")

LOG = "# AllSet\n\n## 0.93-alpha\n\n- Old line.\n\n## 0.92-alpha\n\n- Older line.\n"
new = rn.release(LOG, [("120-b.md", "- B.\n\nNotes: reread\n"), ("115-a.md", "\n- A one.\n- A two.\n\nNotes: reread\n")],
                 "0.94-alpha")
check(new == "# AllSet\n\n## 0.94-alpha\n\n- A one.\n- A two.\n- B.\n\n## 0.93-alpha\n\n- Old line.\n\n## 0.92-alpha\n\n- Older line.\n",
      "release notes: the release puts every fragment under the new version on top, in PR order, without the "
      "marker, and keeps the rest: %r" % new)
check(rn.release(LOG, [], "0.94-alpha").startswith("# AllSet\n\n## 0.94-alpha\n\n- No change for players.\n\n## 0.93-alpha"),
      "release notes: a release without fragments says so under its version")
check(rn.release(LOG, [], "94", "0.93-alpha").startswith("# AllSet\n\n## 94\n\n- The same as 0.93-alpha, now as a stable version.\n\n## 0.93-alpha"),
      "release notes: a stable version promoted with no fragment says which alpha it is the same as")
check(rn.release(LOG, [], "93", "0.93-alpha").startswith("# AllSet\n\n## 93\n\n- The same as 0.93-alpha, now as a stable version.\n\n## 0.93-alpha"),
      "release notes: a version promoted under the same number (198-alpha to 198) gets a heading of its own on top")
check(rn.release(LOG, [("1-a.md", GOOD)], "94", "0.93-alpha").startswith("# AllSet\n\n## 94\n\n- **Bag window.**"),
      "release notes: a promoted version with fragments lists them, not the \"same as\" line")
check(rn.release(LOG, [("1-a.md", "- New.\n\nNotes: reread\n")], "0.93-alpha")
      == "# AllSet\n\n## 0.93-alpha\n\n- Old line.\n- New.\n\n## 0.92-alpha\n\n- Older line.\n",
      "release notes: a heading for this version already on top (written by hand) takes the fragments, no second heading")
check(rn.release("# AllSet\n", [("1-a.md", GOOD)], "0.1-alpha") == "# AllSet\n\n## 0.1-alpha\n\n- **Bag window.** Click a Bags row.\n",
      "release notes: the first version in an empty CHANGELOG.md")

# Any alpha can be promoted (Holger, 12 Dec 2026): 291 from 291-alpha while 292-alpha is out goes below 292-alpha
_NEWER = "# AllSet\n\n## 292-alpha\n\n- **Two.** t\n\n## 291-alpha\n\n- **One.** o\n\n## 290\n\n- **Old.** o\n"
_291 = rn.release(_NEWER, [], "291", "291-alpha")
check(_291 == "# AllSet\n\n## 292-alpha\n\n- **Two.** t\n\n## 291\n\n- The same as 291-alpha, now as a stable version.\n\n"
      "## 291-alpha\n\n- **One.** o\n\n## 290\n\n- **Old.** o\n",
      "release notes: a stable version promoted from an older alpha gets its heading by number, below the newer alpha: %r" % _291)
check([v for v, _ in rn.entries(_291)] == ["292-alpha", "291", "291-alpha", "290"]
      and len(rn.stage_changes(_291, "291")) == 1 and len(rn.stage_changes(_291, "292-alpha")) == 1,
      "release notes: with 291 below 292-alpha, 291's stage is 291-alpha's changes and 292-alpha starts the next one")
check(rn.place("# AllSet\n\n## 3-alpha\n\n- c\n", "1", "- a") == "# AllSet\n\n## 3-alpha\n\n- c\n\n## 1\n\n- a\n",
      "release notes: a version older than every heading goes last")
check(rn.section(_291, "291") == "- The same as 291-alpha, now as a stable version." and rn.section(_291, "289") is None,
      "release notes: a version's lines are read from its heading, none for a version not in the changelog")

# A promotion that never shipped (204-beta, 7 Dec 2026: tagged, then its release run failed) is taken out again
_PROMO = "# AllSet\n\n## 205-alpha\n\n- Five.\n\n## 204\n\n- The same as 204-alpha, now as a stable version.\n\n## 204-alpha\n\n- Four.\n"
check(rn.unship(_PROMO, "204") == "# AllSet\n\n## 205-alpha\n\n- Five.\n\n## 204-alpha\n\n- Four.\n",
      "release notes: unship takes a promoted version that never shipped out of the changelog, the rest kept")
check(rn.unship(rn.release(LOG, [], "94", "0.93-alpha"), "94") == LOG,
      "release notes: unship takes out a stable version promoted on top, leaving the changelog as before it")
for _v, _why in (("204-alpha", "an alpha"), ("203", "a version not in the changelog"), ("204-beta", "a beta (none since 8 Dec 2026)")):
    try:
        rn.unship(_PROMO, _v)
        check(False, "release notes: unship refuses %s" % _why)
    except ValueError:
        check(True, "release notes: unship refuses %s" % _why)
try:
    rn.unship(rn.release(LOG, [("1-a.md", GOOD)], "94", "0.93-alpha"), "94")
    check(False, "release notes: unship refuses a stable version with changes of its own")
except ValueError:
    check(True, "release notes: unship refuses a stable version with changes of its own")

# The fragments waiting in changes/ now follow the format (the release refuses to run otherwise)
_dir = os.path.join(REPO, "changes")
_names = rn.order(os.listdir(_dir)) if os.path.isdir(_dir) else []
_bad = [p for n in _names for p in rn.problems(n, open(os.path.join(_dir, n), encoding="utf-8").read())]
check(_bad == [], "release notes: every fragment in changes/ follows the format: %s" % "; ".join(_bad))
_heads = re.findall(r"^## (\S+)", open(os.path.join(REPO, "CHANGELOG.md"), encoding="utf-8").read(), re.M)
check(len(_heads) == len(set(_heads)), "release notes: every version once in CHANGELOG.md")

# Changelog.lua (the debug panel's Changelog tab): written from CHANGELOG.md by the release
LOG2 = ("# AllSet\n\n## 0.3-alpha\n\n- **Bag window.** Click a *Bags* row: `/allset debug`.\n- A plain line, 50% of 1 | 2.\n\n"
        "## 0.2-alpha\n\nNo changes for players. Inside, \"quotes\" and a back\\slash.\n\n## 0.1\n\nFirst release.\n")
check(rn.entries(LOG2) == [("0.3-alpha", [("Bag window.", "Click a Bags row: /allset debug."), ("", "A plain line, 50% of 1 | 2.")]),
                           ("0.2-alpha", [("", "No changes for players. Inside, \"quotes\" and a back\\slash.")]),
                           ("0.1", [("", "First release.")])],
      "release notes: the changelog's versions newest first, each line an entry, its bold headline apart, no Markdown: %r"
      % rn.entries(LOG2))
LOG3 = ("# AllSet\n\n## 202-alpha\n\n- **Bag window.** Click a Bags row.\n- **Code janitor.** Rules: 40 fewer lines.\n"
        "- **Code janitor, tried and dropped.** Merging Grades into Checks.\n\n## 201-alpha\n\n- **Code janitor.** Tests: 3 s quicker.\n")
check(rn.entries(LOG3) == [("202-alpha", [("Bag window.", "Click a Bags row."), ("", "No change for players.")]),
                           ("201-alpha", [("", "No change for players.")])],
      "release notes: the code janitor's lines stay in CHANGELOG.md but are one \"No change for players.\" in the game's "
      "changelog window, which leaves that out: %r" % rn.entries(LOG3))
check(rn.plain("**A** *b* `c` 2 * 3 * 4") == "A b c 2 * 3 * 4", "release notes: Markdown marks out, a lone * kept")
from lupa import lua51 as _lua51
_rt = _lua51.LuaRuntime()
_rt.execute("ns = { PR = {} }")
_rt.execute("local f = assert(loadstring(...)); f('AllSet', ns)", rn.lua(LOG2))
_cl = _rt.eval("ns.PR.CHANGELOG")
check(rn.lua(LOG2).startswith("-- Layer: presentation\n"),
      "release notes: Changelog.lua starts with its layer line (tests/areas/layers.py)")
check(len(_cl) == 3 and _cl[1][1] == "0.3-alpha" and _cl[1][2][1][1] == "Bag window." and _cl[1][2][2][2] == "A plain line, 50% of 1 || 2."
      and _cl[2][2][1][2] == "No changes for players. Inside, \"quotes\" and a back\\slash." and _cl[3][1] == "0.1",
      "release notes: Changelog.lua loads in Lua and holds every version and line, \"|\" doubled for the game's font")

# Summaries (Holger, 9 Dec 2026): summaries/<version>.md, 5 to 8 lines "- **Headline.** Text.", checked for form only
def _sum(n, line="- **Head.** Some text for players."):
    return "\n".join([line] * n) + "\n"
_V = ["229", "229-alpha", "0.93-alpha", "0.1"]
check(rn.summary_problems("229.md", _sum(5), _V) == [] and rn.summary_problems("229.md", _sum(8), _V) == [],
      "summaries: 5 and 8 lines pass")
check(len(rn.summary_problems("229.md", _sum(4), _V)) == 1 and len(rn.summary_problems("229.md", _sum(9), _V)) == 1,
      "summaries: 4 and 9 lines fail")
for _line, _why in (("- Some text without a headline.", "a line without a headline"),
                    ("- **Head.** Since 229, the badges are round.", "a version named by its number"),
                    ("- **Head.** New in 229-alpha.", "an alpha named"),
                    ("- **Head.** As in 0.93.", "an old version named"),
                    ("- **Head.** " + "x" * 151, "more than 150 characters of text"),
                    ("- **Head.** The self test checks it.", "the self test named"),
                    ("- **Head.** Cut short...", "an ellipsis")):
    check(rn.summary_problems("229.md", _sum(4) + _line + "\n", _V) != [], "summaries: %s fails" % _why)
check(rn.summary_problems("229.md", _sum(4) + "- **Head.** Parties of 5 players, " + "x" * 115 + "\n", _V) == [],
      "summaries: a plain number (5 players) and exactly 150 characters of text pass")
check(rn.summary_problems("229-alpha.md", _sum(5), _V) != [] and rn.summary_problems("notes.md", _sum(5), _V) != [],
      "summaries: only a stable version's name: 229.md")
check(rn.summary_items("- **Bags.** Click `Bags`.\n- **Gear.** Worn *out*.\n") == [("Bags.", "Click Bags."), ("Gear.", "Worn out.")],
      "summaries: each line's headline and text, Markdown taken out")
_SD = os.path.join(REPO, "summaries")
_sv = [v for v, _ in rn.entries(open(os.path.join(REPO, "CHANGELOG.md"), encoding="utf-8").read())]
_sbad = [p for n in sorted(os.listdir(_SD)) if n.endswith(".md") and n != "README.md"
         for p in rn.summary_problems(n, open(os.path.join(_SD, n), encoding="utf-8").read(), _sv)]
check(os.path.exists(os.path.join(_SD, "229.md")) and _sbad == [],
      "summaries: summaries/229.md and every other summary pass the check: %s" % "; ".join(_sbad))

# A stable version with more than 8 changes needs its summary; 8 or fewer none (Holger, 9 Dec 2026)
def _log(n, stable="12", janitor=True):
    alphas = "".join("## %d-alpha\n\n- **Change %d.** Text.\n\n" % (i, i) for i in range(n + 10, 10, -1))
    extra = "## 10-alpha\n\n- **Code janitor.** Rules.\n- No change for players.\n- **Self test steps.** More.\n\n" if janitor else ""
    return "# AllSet\n\n## %s\n\n- The same as %d-alpha, now as a stable version.\n\n%s%s## 9\n\n- **Old.** o\n" % (
        stable, n + 10, alphas, extra)
check(len(rn.stage_changes(_log(9), "12")) == 9 and len(rn.stage_changes(_log(9), "19-alpha")) == 9,
      "summaries: a stage's changes counted as the window counts them, janitor, no change, self test and \"the same\" "
      "left out, back to the stable version before")
check(rn.refused(_log(9), "12", {}) is not None and "summaries/12.md" in rn.refused(_log(9), "12", {}),
      "summaries: a stable version with 9 changes and no summary is refused, with the file to write")
check(rn.refused(_log(9), "12", {"12": _sum(5)}) is None and rn.refused(_log(8), "12", {}) is None
      and rn.refused(_log(9), "19-alpha", {}) is None,
      "summaries: with its summary, with 8 changes or fewer, or as an alpha, the release goes ahead")
# main: a refused release writes nothing (the Release workflow stops, nothing is tagged)
import tempfile as _tf
_tmp = _tf.mkdtemp()
os.makedirs(os.path.join(_tmp, "changes")); os.makedirs(os.path.join(_tmp, "summaries"))
_before = _log(9).replace("## 12\n\n- The same as 19-alpha, now as a stable version.\n\n", "")
open(os.path.join(_tmp, "CHANGELOG.md"), "w").write(_before)
_keep = (rn.ROOT, rn.CHANGES, rn.SUMMARIES)
rn.ROOT, rn.CHANGES, rn.SUMMARIES = _tmp, os.path.join(_tmp, "changes"), os.path.join(_tmp, "summaries")
try:
    import contextlib as _cx, io as _io
    with _cx.redirect_stdout(_io.StringIO()):
        _code = rn.main(["release", "19", "19-alpha"])
    check(_code == 1 and open(os.path.join(_tmp, "CHANGELOG.md")).read() == _before
          and not os.path.exists(os.path.join(_tmp, "Changelog.lua")),
          "summaries: release refuses a stable version with more than 8 changes and no summary, and writes nothing")
    open(os.path.join(_tmp, "summaries", "19.md"), "w").write(_sum(5))
    with _cx.redirect_stdout(_io.StringIO()):
        _code = rn.main(["release", "19", "19-alpha"])
    check(_code == 0 and "summary = {" in open(os.path.join(_tmp, "Changelog.lua")).read()
          and open(os.path.join(_tmp, "CURSEFORGE_NOTES.md")).read().startswith("# AllSet 19\n\n- **Head.**"),
          "summaries: with its summary it is released, Changelog.lua and CURSEFORGE_NOTES.md written")
finally:
    rn.ROOT, rn.CHANGES, rn.SUMMARIES = _keep

# The Release workflow on a promotion from an older alpha: release on the played alpha's code (--root), then place
# its heading in main's CHANGELOG.md by number
_tag, _main = _tf.mkdtemp(), _tf.mkdtemp()
for _d, _text in ((_tag, "# AllSet\n\n## 291-alpha\n\n- **One.** o\n"), (_main, _NEWER)):
    open(os.path.join(_d, "CHANGELOG.md"), "w").write(_text)
os.makedirs(os.path.join(_main, "changes"))
open(os.path.join(_main, "changes", "300-later.md"), "w").write(GOOD)
try:
    with _cx.redirect_stdout(_io.StringIO()):
        _c1 = rn.main(["--root", _tag, "release", "291", "291-alpha"])
        _c2 = rn.main(["--root", _main, "place", "291", os.path.join(_tag, "CHANGELOG.md")])
        _c3 = rn.main(["--root", _main, "place", "291", os.path.join(_tag, "CHANGELOG.md")])
        _c4 = rn.main(["--root", _main, "place", "289", os.path.join(_tag, "CHANGELOG.md")])
    check(_c1 == 0 and open(os.path.join(_tag, "CHANGELOG.md")).read().startswith("# AllSet\n\n## 291\n\n- The same as 291-alpha")
          and open(os.path.join(_tag, "CURSEFORGE_NOTES.md")).read().startswith("# AllSet 291\n"),
          "release notes: --root releases on another checkout (the played alpha's code), its notes for 291")
    check(_c2 == 0 and open(os.path.join(_main, "CHANGELOG.md")).read() == _291
          and os.path.exists(os.path.join(_main, "changes", "300-later.md"))
          and "\"291\"" in open(os.path.join(_main, "Changelog.lua")).read(),
          "release notes: place copies 291's heading into main's CHANGELOG.md by number, writes Changelog.lua and "
          "leaves main's waiting fragments for the next alpha")
    check(_c3 == 1 and _c4 == 1, "release notes: place refuses a version already there and one the other changelog lacks")
finally:
    rn.ROOT, rn.CHANGES, rn.SUMMARIES = _keep

# Changelog.lua: a stable version's summary on its entry, nothing for an alpha
_rt.execute("ns = { PR = {} }")
_rt.execute("local f = assert(loadstring(...)); f('AllSet', ns)", rn.lua(_log(9), {"12": _sum(5), "19-alpha": _sum(5)}))
_cl = _rt.eval("ns.PR.CHANGELOG")
check(_cl[1][1] == "12" and len(_cl[1].summary) == 5 and _cl[1].summary[1][1] == "Head." and _cl[1][2][1][2].startswith("The same")
      and _cl[2]["summary"] is None,
      "summaries: Changelog.lua carries a stable version's summary on its entry, an alpha's never")

# CURSEFORGE_NOTES.md: the summary, then every change since the stable version before; an alpha its changes since the
# newest stable version
_n = rn.curseforge_notes(_log(9), {"12": _sum(5)})
check(_n.startswith("# AllSet 12\n\n" + _sum(5) + "\n## Every change since 9\n\n- **Change 19.** Text.\n")
      and _n.count("- **Change") == 9 and "janitor" not in _n and "No change" not in _n and "The same" not in _n
      and "Self test" not in _n and "Old." not in _n,
      "summaries: the notes of a stable version: its summary, then its changes since 9, janitor, no change, the same "
      "and self test lines left out: %r" % _n)
check(rn.curseforge_notes(_log(9), {}).startswith("# AllSet 12\n\n## Every change since 9\n\n- **Change 19.**"),
      "summaries: a stable version without a summary and no change of its own lists the changes since the stable version before")
_a = rn.curseforge_notes(rn.release(_log(3), [("1-a.md", "- **New.** n\n\nNotes: reread\n")], "14-alpha"), {"12": _sum(5)})
check(_a == "# AllSet 14-alpha\n\n## Every change since 12\n\n- **New.** n\n",
      "summaries: the notes of an alpha: its changes since the newest stable version, no summary: %r" % _a)
check(rn.curseforge_notes("# AllSet\n\n## 2-alpha\n\n- No change for players.\n\n## 1-alpha\n\n- **One.** o\n", {})
      == "# AllSet 2-alpha\n\n## Every change\n\n- **One.** o\n",
      "summaries: with no stable version yet, every change")
