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
check(rn.release(LOG, [], "94-beta", "0.93-alpha").startswith("# AllSet\n\n## 94-beta\n\n- The same as 0.93-alpha, now as a beta.\n\n## 0.93-alpha")
      and "- The same as 94-beta, now as a stable version.\n" in rn.release(LOG, [], "95", "94-beta"),
      "release notes: a beta or stable version promoted with no fragment says which version it is the same as")
check(rn.release(LOG, [], "0.93-beta", "0.93-alpha").startswith("# AllSet\n\n## 0.93-beta\n\n- The same as 0.93-alpha, now as a beta.\n\n## 0.93-alpha"),
      "release notes: a version promoted under the same number (198-alpha to 198-beta) gets a heading of its own on top")
check(rn.release(LOG, [("1-a.md", GOOD)], "94-beta", "0.93-alpha").startswith("# AllSet\n\n## 94-beta\n\n- **Bag window.**"),
      "release notes: a promoted version with fragments lists them, not the \"same as\" line")
check(rn.release(LOG, [("1-a.md", "- New.\n\nNotes: reread\n")], "0.93-alpha")
      == "# AllSet\n\n## 0.93-alpha\n\n- Old line.\n- New.\n\n## 0.92-alpha\n\n- Older line.\n",
      "release notes: a heading for this version already on top (written by hand) takes the fragments, no second heading")
check(rn.release("# AllSet\n", [("1-a.md", GOOD)], "0.1-alpha") == "# AllSet\n\n## 0.1-alpha\n\n- **Bag window.** Click a Bags row.\n",
      "release notes: the first version in an empty CHANGELOG.md")

# A promotion that never shipped (204-beta, 7 Dec 2026: tagged, then its release run failed) is taken out again
_PROMO = "# AllSet\n\n## 205-alpha\n\n- Five.\n\n## 204-beta\n\n- The same as 204-alpha, now as a beta.\n\n## 204-alpha\n\n- Four.\n"
check(rn.unship(_PROMO, "204-beta") == "# AllSet\n\n## 205-alpha\n\n- Five.\n\n## 204-alpha\n\n- Four.\n",
      "release notes: unship takes a promoted version that never shipped out of the changelog, the rest kept")
check(rn.unship(rn.release(LOG, [], "94", "0.93-alpha"), "94") == LOG,
      "release notes: unship takes out a stable version promoted on top, leaving the changelog as before it")
for _v, _why in (("204-alpha", "an alpha"), ("203-beta", "a version not in the changelog")):
    try:
        rn.unship(_PROMO, _v)
        check(False, "release notes: unship refuses %s" % _why)
    except ValueError:
        check(True, "release notes: unship refuses %s" % _why)
try:
    rn.unship(rn.release(LOG, [("1-a.md", GOOD)], "94-beta", "0.93-alpha"), "94-beta")
    check(False, "release notes: unship refuses a beta with changes of its own")
except ValueError:
    check(True, "release notes: unship refuses a beta with changes of its own")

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
