"""The changelog window: /allset changelog, every version that changed something for players, newest first

Run alone: python tests/run_tests.py changelog   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

_rn_spec = importlib.util.spec_from_file_location("release_notes_cl", os.path.join(REPO, "scripts", "release_notes.py"))
rn = importlib.util.module_from_spec(_rn_spec); _rn_spec.loader.exec_module(rn)
_log = open(os.path.join(REPO, "CHANGELOG.md"), encoding="utf-8").read()
check(open(os.path.join(ADDON_DIR, "Changelog.lua"), encoding="utf-8").read() == rn.lua(_log),
      "changelog: Changelog.lua is written from CHANGELOG.md as it is (python scripts/release_notes.py lua)")
vers = rn.entries(_log)

w = World(party()[:2])
g = w.g(LEAD)
check(len(g.PR.CHANGELOG) == len(vers) and g.PR.CHANGELOG[1][1] == vers[0][0] and g.PR.CHANGELOG[len(vers)][1] == vers[-1][0],
      "changelog: the game holds every version of CHANGELOG.md, newest first (%d)" % len(vers))


def window():
    g.NOW = w.now
    g.PR.changelogWindow.Refresh()
    d = g.DEBUG_PANEL("AllSetChangelog")
    return None if d is None else {"title": d.title, "groups": list(d.groups.values())}


check(window() is None, "changelog: closed until asked for")
sent = len(w.sent)
w.slash(LEAD, "changelog")
d = window()
shown = [v for v, items in vers if not (len(items) == 1 and items[0] == ("", "No change for players."))]
names = [x.split(":")[0] for x in d["groups"]]
check(d["title"] == "AllSet Changelog" and names == shown,
      "changelog: every version that changed something for players, newest first, the others left out (%d of %d)"
      % (len(names), len(vers)))
head, text = next(items for v, items in vers if v == shown[0])[0]
check(("|cffffffff%s|r |cffc8c8c8%s|r" % (head, text)) in d["groups"][0] if head else text in d["groups"][0],
      "changelog: each change a paragraph, its headline in white, the rest in grey: %r" % d["groups"][0][:200])
check(all("**" not in x and "`" not in x for x in d["groups"]), "changelog: no Markdown marks left")
check(not any("(closed)" in x for x in d["groups"]), "changelog: nothing to open: every version shows its changes")
f = g.AllSetChangelog
check(f.columns == 1 and f.point == "CENTER", "changelog: one column, in the middle until dragged")
check(len(w.sent) == sent and len(w.chat) == 0, "changelog: nothing sent")
f.left, f.top = 300.4, 700.6
f.sc.OnDragStart(f); f.sc.OnDragStop(f)
w.slash(LEAD, "changelog")
check(window() is None, "changelog: /allset changelog again closes it")
w.slash(LEAD, "changelog")
check((f.point, f.x, f.y) == ("TOPLEFT", 300, 701) and saved(g, "changelogPos").x == 300,
      "changelog: opens where it was left, kept in changelogPos")
# Unit: a version whose only line is "No change for players." is left out; one with more is shown
T = w.clients[LEAD].table_from
check(not g.PR.ChangelogShows(T(["1-alpha", T([T(["", "No change for players."])])]))
      and g.PR.ChangelogShows(T(["2-alpha", T([T(["", "No change for players."]), T(["", "Faster bags."])])]))
      and g.PR.ChangelogShows(T(["3-alpha", T([T(["Bags.", "No change for players."])])])),
      "changelog: only a version whose one line is \"No change for players.\" is left out")
g.PR.CHANGELOG = T([])
check(window()["groups"] == ["Changelog: Changelog = None"], "changelog: without a changelog, None")
# Unit: the screen rule for a Lua value (ScreenChecks.lua) knows "the group table: a line" (the changelog's words) from
# what tostring gives for a table or function
TF = g.PR.TextFault
check(TF("Cache shows the group table: a line per player") is None and TF("a function: of the window") is None
      and TF(w.clients[LEAD].eval("tostring({})")) == "a Lua value" and TF("function: 0x55d3c2a8") == "a Lua value"
      and TF("table: 000001AB2C3D4E5F") == "a Lua value",
      "screen rules: a table or function printed is a Lua value, the words \"table: \" in a sentence aren't")
check(TF('Shows "Checking..." for a second') is None and TF("Checking...") is None and TF("Long name cut...") == "an ellipsis",
      "screen rules: \"Checking...\" is the progress marker, also inside a sentence; any other ... is an ellipsis")
