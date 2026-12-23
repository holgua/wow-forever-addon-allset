"""The changelog window: /allset changelog, every version that changed something for players, newest first

Run alone: python tests/run_tests.py changelog   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

_rn_spec = importlib.util.spec_from_file_location("release_notes_cl", os.path.join(REPO, "scripts", "release_notes.py"))
rn = importlib.util.module_from_spec(_rn_spec); _rn_spec.loader.exec_module(rn)
_log = open(os.path.join(REPO, "CHANGELOG.md"), encoding="utf-8").read()
_sums = rn.read_summaries()
check(open(os.path.join(ADDON_DIR, "Changelog.lua"), encoding="utf-8").read() == rn.lua(_log, _sums),
      "changelog: Changelog.lua is written from CHANGELOG.md and summaries/ as they are (python scripts/release_notes.py lua)")
check(open(os.path.join(REPO, "CURSEFORGE_NOTES.md"), encoding="utf-8").read() == rn.curseforge_notes(_log, _sums),
      "changelog: CURSEFORGE_NOTES.md is written from CHANGELOG.md and summaries/ as they are")
vers = rn.entries(_log)

w = World(party()[:2])
g = w.g(LEAD)
check(len(g.PR.CHANGELOG) == len(vers) and g.PR.CHANGELOG[1][1] == vers[0][0] and g.PR.CHANGELOG[len(vers)][1] == vers[-1][0],
      "changelog: the game holds every version of CHANGELOG.md, newest first (%d)" % len(vers))


def window():
    """The list as the window shows it: [(kind, ...)], or None while the window is closed"""
    if not g.AllSetChangelog.shown:
        return None
    out = []
    for e in g.DEBUG_LIST(g.AllSetChangelog.ScrollBox).values():
        if e.kind == "stage":
            out.append(("stage", e.name, e.count, e.closed, e.icon))
        elif e.kind == "every":
            out.append(("every", e.name, e.count, e.closed, e.icon))
        else:
            out.append(("change", e.head, e.text))
    return out


def stages(log):
    """PR.ChangelogStages of a changelog given as [(version, [(headline, text), ...]), ...], newest first"""
    t = T([T([v, T([T([h, x]) for h, x in items])]) for v, items in log])
    return [(s.name, s.range, [(c.head, list(c.texts.values())) for c in s.changes.values()])
            for s in g.PR.ChangelogStages(t).values()]


T = w.clients[LEAD].table_from


def changes(n):
    """A stage header's count: 1 change, 6 changes"""
    return "%d change%s" % (n, "" if n == 1 else "s")
NONE = "No change for players."
# Unit: the stages (two since 8 Dec 2026, Holger: the beta stage was dropped). A stable version holds every alpha since
# the stable version before it; the alphas after the newest one are a stage of their own
log = [("7-alpha", [("Seven.", "s")]), ("6", [("", "The same as 6-alpha, now as a stable version.")]),
       ("6-alpha", [("Five.", "f"), ("", "five more")]), ("4-alpha", [("", NONE)]), ("3", [("Three.", "t")]),
       ("2-alpha", [("Two.", "w")]), ("1-alpha", [("One.", "o")])]
check(stages(log) == [("Since 6", "7-alpha", [("Seven.", ["s"])]),
                      ("6", None, [("Five.", ["f", "five more"])]),
                      ("3", None, [("Three.", ["t"]), ("Two.", ["w"]), ("One.", ["o"])])],
      "changelog: alphas roll up into the next stable version, newest first: %r" % stages(log))
check(stages([("9-alpha", [("Nine.", "n")]), ("8-alpha", [("", NONE)]), ("7", [("Seven.", "s")]),
              ("6-alpha", [("Six.", "x")]), ("5", [("Five.", "f")])])
      == [("Since 7", "8 to 9-alpha", [("Nine.", ["n"])]), ("7", None, [("Seven.", ["s"]), ("Six.", ["x"])]),
          ("5", None, [("Five.", ["f"])])],
      "changelog: the alphas since the newest stable version show their range")
check(stages([("2-alpha", [("Two.", "w")]), ("1-alpha", [("One.", "o")])]) == [("1 to 2-alpha", None, [("Two.", ["w"]), ("One.", ["o"])])],
      "changelog: without a stable version, the alphas are one stage named by their range")
check(stages([("2", [("", "The same as 2-alpha, now as a stable version.")]), ("1", [("", "First."), ("", "Second.")])])
      == [("1", None, [("", ["First."]), ("", ["Second."])])],
      "changelog: a stage with nothing but \"the same as\" is left out; a line without a headline after another "
      "without one is a change of its own")
check(stages([]) == [], "changelog: no changelog, no stages")
# Promoted versions keep their number (Holger, 7 Dec 2026): 198-alpha and 198 are the same code
check(stages([("199-alpha", [("Nine.", "n")]), ("198", [("", "The same as 198-alpha, now as a stable version.")]),
              ("198-alpha", [("Eight.", "e")]), ("197-alpha", [("Seven.", "s")]), ("196", [("", "Six.")])])
      == [("Since 198", "199-alpha", [("Nine.", ["n"])]), ("198", None, [("Eight.", ["e"]), ("Seven.", ["s"])]),
          ("196", None, [("", ["Six."])])],
      "changelog: a stable version promoted under its alpha's number holds that alpha and the ones before")
# Every phase sequence: alpha after alpha and after a stable version; stable straight from an alpha; a stable version
# whose release failed and that release_notes.py unship took out again: its alphas belong to the next stage
A = lambda n, *heads: ("%d-alpha" % n, [(h, h.lower()) for h in heads] or [("", NONE)])
SAME = lambda v, was: (v, [("", "The same as %s, now as a stable version." % was)])
for name, log2, want in (
    ("alphas after a stable version", [A(12, "C."), A(11, "B."), SAME("10", "10-alpha"), A(10, "A.")],
     [("Since 10", "11 to 12-alpha", ["C.", "B."]), ("10", None, ["A."])]),
    ("a stable version after a stable version", [SAME("12", "12-alpha"), A(12, "C."), A(11, "B."), SAME("10", "10-alpha"),
                                                 A(10, "A."), ("9", [("Old.", "o")])],
     [("12", None, ["C.", "B."]), ("10", None, ["A."]), ("9", None, ["Old."])]),
    ("a stable version straight from an alpha", [SAME("11", "11-alpha"), A(11, "B."), A(10, "A.")],
     [("11", None, ["B.", "A."])]),
    ("alphas only, the newest without a change for players", [A(11), A(10, "A.")], [("10 to 11-alpha", None, ["A."])]),
):
    got = [(n, r, [c[0] for c in cs]) for n, r, cs in stages(log2)]
    check(got == want, "changelog: %s: %r" % (name, got))
# A promotion whose release failed (as 204-beta did, 7 Dec 2026), taken out of CHANGELOG.md
md = "# AllSet\n\n## 205-alpha\n\n- **Five.** f\n\n## 204\n\n- The same as 204-alpha, now as a stable version.\n\n" \
     "## 204-alpha\n\n- **Four.** f\n\n## 0.1\n\n- **First.** f\n"
check([s[:2] for s in stages(rn.entries(md))] == [("Since 204", "205-alpha"), ("204", None), ("0.1", None)],
      "changelog: a stable version still in CHANGELOG.md names the stage after it, whether it shipped or not")
fixed = rn.entries(rn.unship(md, "204"))
check([(n, r, [c[0] for c in cs]) for n, r, cs in stages(fixed)]
      == [("Since 0.1", "204 to 205-alpha", ["Five.", "Four."]), ("0.1", None, ["First."])],
      "changelog: with the version that never shipped taken out, its alphas join the next ones, no stage is named after it")
check([(n, r, [c[0] for c in cs]) for n, r, cs in stages([SAME("206", "206-alpha"), A(206)] + fixed)]
      == [("206", None, ["Five.", "Four."]), ("0.1", None, ["First."])],
      "changelog: the next stable version then holds every alpha since the stable version before it")
check([g.PR.ChangelogPhase(v) for v in ("162-alpha", "0.3-alpha", "150", "0.1")]
      == ["alpha", "alpha", "stable", "stable"], "changelog: a version's phase from its name")

# The window on the real changelog, whatever phase its newest version has: an alpha is a "Since ..." stage with its range
# in grey, a stable version (promoted under its alpha's number) holds the alphas before it
check(window() is None, "changelog: closed until asked for")
sent = len(w.sent)
w.slash(LEAD, "changelog")
d = window()
real = stages(vers)
heads = [x for x in d if x[0] == "stage"]
check(g.AllSetChangelog.title.text == "AllSet Changelog" and len(real) >= 1
      and heads[0][1].startswith(real[0][0]) and heads[0][3] is False
      and (real[0][1] is None or heads[0][1] == "%s  |cffc8c8c8%s|r" % (real[0][0], real[0][1]))
      and (real[0][1] is not None or "|cffc8c8c8" not in heads[0][1]),
      "changelog: today, the newest stage open, its range in grey when it is the alphas after a stable version: %r" % (heads,))
first = real[0]
# A stable version with a summary on top (291, 12 Dec 2026) opens with the summary and no count on its header
summary = rn.summary_items(_sums[first[0]]) if first[0] in _sums else []
check(heads[0][2] == ("" if summary else changes(len(first[2]))) and heads[0][4] == "common-button-list-minus",
      "changelog: the header says how many changes (none with a summary), the game's minus on the open one: %r"
      % (heads[0],))
shown = [x for x in d if x[0] == "change"]
check(len(shown) > 0 and shown[0][1:] == (summary[0] if summary else (first[2][0][0], "\n".join(first[2][0][1]))),
      "changelog: the open stage's summary or changes, newest first, headline and text: %r" % (shown[:1],))
check(all("**" not in x[1] + x[2] and "`" not in x[1] + x[2] for x in shown), "changelog: no Markdown marks left")
box = g.AllSetChangelog.ScrollBox
row = next(e for e in g.DEBUG_LIST(box).values() if e.kind == "change")
check((row.button.allsetText.r, row.button.allsetText.g) == (0.78, 0.78) and row.button.allsetHead.prose
      and row.button.allsetText.prose and row.button.diamond.rotation and row.button.diamond.r == 1,
      "changelog: the text in grey under its headline, a gold diamond before it, both prose for the self test")
check(len(w.sent) == sent and len(w.chat) == 0, "changelog: nothing sent")

# The real changelog as it is when its newest version is promoted to a stable version under the alpha's number. It starts
# at the newest alpha with a change for players: a changelog already promoted (229 on top, as the Release workflow tests
# it), or with only "No change for players" alphas since (230-alpha after 229, as every pull request tests it), is cut
# back to that alpha, so its promotion has changes to show
_base_from = next(v for v, items in vers if v.endswith("-alpha") and items != [("", NONE)])
_base = _log[:_log.index("\n## ")] + _log[_log.index("\n## %s\n" % _base_from):]
alphas = rn.entries(_base)
newest = alphas[0][0].split("-")[0]
for promoted, phase in ((newest, "a stable version"),):
    top = [(promoted, [("", "The same as %s, now as %s." % (alphas[0][0], phase))])]
    st = stages(top + alphas)
    g.PR.CHANGELOG = T([T([v, T([T([h, x]) for h, x in items])]) for v, items in top + alphas])
    w.slash(LEAD, "changelog"); w.slash(LEAD, "changelog")
    hs = [x for x in window() if x[0] == "stage"]
    check(st[0][0] == promoted and st[0][1] is None and hs[0][1] == promoted and hs[0][3] is False
          and hs[0][2] == changes(len(st[0][2]))
          and len(st[0][2]) > 0,
          "changelog: with %s as the newest version its stage holds the alphas before it, open, no range: %r" % (promoted, hs))

# The whole way, as a stable release will run it (Holger, 8 Dec 2026: "test the in-game changelog and how it deals with
# the change", the beta stage dropped): the real CHANGELOG.md, the newest alpha promoted with release_notes.py release,
# Changelog.lua written from it with release_notes.py lua and loaded into the game as the zip would load it, the window
# opened; then the next alpha after it
# (Holger, 8 Dec 2026: the first promotion, 229, failed here on a changelog already promoted), from the cut changelog
_top = alphas[0][0]
_stable = _top.split("-")[0]
_md = rn.release(_base, [], _stable, _top)
_vers_before = [x for x in rn.entries(_md) if x[0] != _stable]
check(_md.split("\n## ")[1].startswith("%s\n\n- The same as %s, now as a stable version." % (_stable, _top)),
      "changelog: the release of %s from %s says it is the same, now as a stable version" % (_stable, _top))
_lc = w.clients[LEAD]
_lc.globals().ALLSET_CHANGELOG_CODE = rn.lua(_md)
_lc.execute("local f = assert(loadstring(ALLSET_CHANGELOG_CODE)); f('AllSet', { PR = PR })")
check(g.PR.CHANGELOG[1][1] == _stable and len(g.PR.CHANGELOG) == len(_vers_before) + 1,
      "changelog: Changelog.lua written for %s loads in the game with %s on top" % (_stable, _stable))
w.slash(LEAD, "changelog"); w.slash(LEAD, "changelog")
_hs = [x for x in window() if x[0] == "stage"]
_want = stages(rn.entries(_md))
_nodes = list(g.DEBUG_NODES(g.AllSetChangelog.ScrollBox).values())
check(_hs[0][1] == _stable and _hs[0][3] is False and [n for n in _nodes if n in [x[0] for x in _want]] == [x[0] for x in _want]
      and _nodes[-1] == _want[-1][0] and len(_nodes) == len(_want) + len(_want[0][2])
      and not any("beta" in n for n in _nodes if n in [x[0] for x in _want]),
      "changelog: after the release of %s its stage is first and open, the older stages (%s) closed below it, no "
      "stage named after a beta: %r" % (_stable, ", ".join(x[0] for x in _want[1:]), _hs))
_since = [x for x in _vers_before if not x[0].endswith("-alpha")][:1]
_alphas_before = [x for x in _vers_before[:_vers_before.index(_since[0])]] if _since else list(_vers_before)
check(_hs[0][2] == changes(len(stages(_alphas_before)[0][2]) if _alphas_before else 0)
      and not any(x[0] == "change" and "The same as" in x[2] for x in window()),
      "changelog: %s holds every change of the alphas since the stable version before it, the \"same as\" line left "
      "out: %r" % (_stable, _hs[0]))
_next = rn.release(_md, [("1-x.md", "- **Next.** After the stable version.\n\nNotes: reread\n")], "%d-alpha" % (int(_stable) + 1))
_lc.globals().ALLSET_CHANGELOG_CODE = rn.lua(_next)
_lc.execute("local f = assert(loadstring(ALLSET_CHANGELOG_CODE)); f('AllSet', { PR = PR })")
w.slash(LEAD, "changelog"); w.slash(LEAD, "changelog")
_hs = [x for x in window() if x[0] == "stage"]
check(_hs[0][1] == "Since %s  |cffc8c8c8%d-alpha|r" % (_stable, int(_stable) + 1) and _hs[0][2] == "1 change"
      and _hs[1][1] == _stable and _hs[1][3] is True
      and [x for x in window() if x[0] == "change"] == [("change", "Next.", "After the stable version.")],
      "changelog: the next alpha is \"Since %s\" with its number in grey, open, %s closed below: %r" % (_stable, _stable, _hs))

# A hand-made changelog with three stages: click the second open, then the first closed
g.PR.CHANGELOG = T([T([v, T([T([h, x]) for h, x in items])]) for v, items in log])
w.slash(LEAD, "changelog"); w.slash(LEAD, "changelog")
d = window()
check([x for x in d if x[0] == "stage"] == [("stage", "Since 6  |cffc8c8c87-alpha|r", "1 change", False, "common-button-list-minus"),
                                            ("stage", "6", "1 change", True, "common-button-list-plus"),
                                            ("stage", "3", "3 changes", True, "common-button-list-plus")]
      and [x for x in d if x[0] == "change"] == [("change", "Seven.", "s")],
      "changelog: \"Since 6\" with its alphas in grey, 1 change, open; the rest closed: %r" % d)
second = [e for e in g.DEBUG_LIST(box).values() if e.kind == "stage"][1]
second.button.sc.OnClick(second.button)
d = window()
check(list(g.DEBUG_NODES(box).values()) == ["Since 6", "Seven.", "6", "Five.", "3"] and d[2][3] is False,
      "changelog: a click on a closed header opens it below the open one: %r" % list(g.DEBUG_NODES(box).values()))
box.SetScrollPercentage(box, 1)
check(("change", "Five.", "f\nfive more") in window(), "changelog: what doesn't fit is scrolled to: %r" % window())
box.ScrollToBegin(box)
top = [e for e in g.DEBUG_LIST(box).values() if e.kind == "stage"][0]
top.button.sc.OnClick(top.button)
check(list(g.DEBUG_NODES(box).values()) == ["Since 6", "6", "Five.", "3"],
      "changelog: a click on the open header closes it")
w.slash(LEAD, "changelog"); w.slash(LEAD, "changelog")
check([x[1] for x in window()] == ["Since 6  |cffc8c8c87-alpha|r", "Seven.", "6", "3"],
      "changelog: opened again, only the newest stage is open")
# A long changelog scrolls: the scroll bar shows, and the list moves
g.PR.CHANGELOG = T([T(["%d-alpha" % i, T([T(["Change %d." % i, "A change that is long enough to wrap onto a second line in the window."])])])
                    for i in range(40, 0, -1)])
w.slash(LEAD, "changelog"); w.slash(LEAD, "changelog")
d = window()
bar = g.AllSetChangelog.ScrollBar
check(bar.shown and d[1][1] == "Change 40." and len(d) < 41, "changelog: a long stage scrolls, its scroll bar shows")
box.SetScrollPercentage(box, 1)
d = window()
check(d[-1][1] == "Change 1.", "changelog: scrolled to the end, the oldest change shows: %r" % (d[-1],))
g.PR.CHANGELOG = T([T(["1-alpha", T([T(["One.", "o"])])])])
w.slash(LEAD, "changelog"); w.slash(LEAD, "changelog")
check(not bar.shown, "changelog: a list that fits shows no scroll bar")
g.PR.CHANGELOG = T([])
w.slash(LEAD, "changelog"); w.slash(LEAD, "changelog")
check(window() == [] and g.AllSetChangelog.none.shown and g.AllSetChangelog.none.text == "None",
      "changelog: without a changelog, None")

# A stable version's summary (Holger, 9 Dec 2026, variant 2): the stage opens with its summary lines, then the "Every
# change" line, closed, with the count; the header shows no count. A stage without a summary draws as before.
def entry(v, items, summary=None):
    e = T([v, T([T([h, x]) for h, x in items])])
    if summary is not None:
        e["summary"] = T([T([h, x]) for h, x in summary])
    return e


SUM = [("Head %d." % i, "Text %d." % i) for i in range(1, 6)]
slog = [entry("13-alpha", [("Thirteen.", "t")]), entry("12", [("", "The same as 12-alpha, now as a stable version.")], SUM),
        entry("12-alpha", [("Twelve.", "w")]), entry("11-alpha", [("Eleven.", "e"), ("", "more")]),
        entry("10-alpha", [("Ten.", "x")]), entry("9", [("Nine.", "n")], []), entry("8-alpha", [("Eight.", "e")])]
st = list(g.PR.ChangelogStages(T(slog)).values())
check([s.name for s in st] == ["Since 12", "12", "9"] and st[0].summary is None and st[2].summary is None
      and [(c.head, list(c.texts.values())) for c in st[1].summary.values()] == [(h, [x]) for h, x in SUM]
      and [c.head for c in st[1].changes.values()] == ["Twelve.", "Eleven.", "Ten."],
      "changelog: PR.ChangelogStages hands a stable stage its summary, an alpha stage and an empty summary none")
g.PR.CHANGELOG = T(slog[1:])
w.slash(LEAD, "changelog"); w.slash(LEAD, "changelog")
d = window()
check(d[0] == ("stage", "12", "", False, "common-button-list-minus")
      and [x[1:] for x in d[1:6]] == [(h, x) for h, x in SUM]
      and d[6] == ("every", "Every change", "3 changes", True, "common-button-list-plus")
      and d[7] == ("stage", "9", "2 changes", True, "common-button-list-plus") and len(d) == 8,
      "changelog: a summarized stage opens with its summary, then Every change closed with the count; no count on "
      "its header; a stage without a summary keeps its count on the header: %r" % d)
every = next(e for e in g.DEBUG_LIST(box).values() if e.kind == "every")
eb = every.button
check(eb.Name.text == "Every change" and eb.rule.h == 1
      and (eb.allsetEveryCount.r, eb.allsetEveryCount.g) == (0.78, 0.78)
      and g.PR.mouseListed[eb] is not None and g.PR.mouseListed[eb].does == "press" and eb.mouse,
      "changelog: the Every change line is gold, a thin rule above it, the count in grey, a mouse target like a header")
eb.sc.OnClick(eb)
check(list(g.DEBUG_NODES(box).values()) == ["12"] + [h for h, _ in SUM] + ["Every change", "Twelve.", "Eleven.", "Ten.", "9"],
      "changelog: a click on Every change opens the stage's changes right under it, the summary above: %r"
      % list(g.DEBUG_NODES(box).values()))
box.ScrollToElementDataByPredicate(box, lambda n: bool(n.data.every), g.ScrollBoxConstants.AlignBegin)
d = window()
check(("every", "Every change", "3 changes", False, "common-button-list-minus") in d
      and ("change", "Eleven.", "e\nmore") in d,
      "changelog: opened, its sign turns to minus and the changes show as today's list: %r" % d)
every = next(e for e in g.DEBUG_LIST(box).values() if e.kind == "every")
check((every.button.StateIcon.w, every.button.StateIcon.h) == (13, 4),
      "changelog: the open list's minus as large as the game's, a line and no block (until 362-alpha 14 x 14)",
      (every.button.StateIcon.w, every.button.StateIcon.h))
every.button.sc.OnClick(every.button)
check(list(g.DEBUG_NODES(box).values()) == ["12"] + [h for h, _ in SUM] + ["Every change", "9"],
      "changelog: a second click closes it again")
w.slash(LEAD, "changelog"); w.slash(LEAD, "changelog")
check(window()[6] == ("every", "Every change", "3 changes", True, "common-button-list-plus"),
      "changelog: opened again, Every change starts closed")
# Not the newest stage: closed, no count on its header; opened, its summary and the closed line
g.PR.CHANGELOG = T(slog)
w.slash(LEAD, "changelog"); w.slash(LEAD, "changelog")
d = window()
check([x for x in d if x[0] == "stage"] == [("stage", "Since 12  |cffc8c8c813-alpha|r", "1 change", False, "common-button-list-minus"),
                                            ("stage", "12", "", True, "common-button-list-plus"),
                                            ("stage", "9", "2 changes", True, "common-button-list-plus")],
      "changelog: the alphas after a summarized stable version are a plain list as today, the summarized stage below "
      "closed with no count: %r" % d)
second = [e for e in g.DEBUG_LIST(box).values() if e.kind == "stage"][1]
second.button.sc.OnClick(second.button)
check(list(g.DEBUG_NODES(box).values()) == ["Since 12", "Thirteen.", "12"] + [h for h, _ in SUM] + ["Every change", "9"],
      "changelog: opening a summarized stage shows its summary and the closed Every change line")
# The real changelog: 229's stage opens with summaries/229.md, its changes under Every change
_lc.globals().ALLSET_CHANGELOG_CODE = rn.lua(_log, _sums)
_lc.execute("local f = assert(loadstring(ALLSET_CHANGELOG_CODE)); f('AllSet', { PR = PR })")
_st = {s.name: s for s in g.PR.ChangelogStages(g.PR.CHANGELOG).values()}
check("229" in _st and len(_st["229"].summary) == len(rn.summary_items(_sums["229"]))
      and len(_st["229"].changes) == len(rn.stage_changes(_log, "229")) > 8,
      "changelog: 229 opens with its summary (%d lines) over its %d changes"
      % (len(rn.summary_items(_sums["229"])), len(rn.stage_changes(_log, "229"))))

# Where it opens
f = g.AllSetChangelog
w.slash(LEAD, "changelog")
w.slash(LEAD, "changelog")
check(f.point == "CENTER", "changelog: in the middle until dragged")
f.left, f.top = 300.4, 700.6
f.sc.OnDragStart(f); f.sc.OnDragStop(f)
w.slash(LEAD, "changelog")
check(window() is None, "changelog: /allset changelog again closes it")
w.slash(LEAD, "changelog")
check((f.point, f.x, f.y) == ("TOPLEFT", 300, 701) and saved(g, "changelogPos").x == 300,
      "changelog: opens where it was left, kept in changelogPos")

# The game without the Statistics tab's header: AllSet's own bar, the same parts, the same clicks
w2 = World([dict(m, no_statistics_template=True) for m in party()[:1]])
g2 = w2.g(LEAD)
g2.PR.CHANGELOG = w2.clients[LEAD].table_from([w2.clients[LEAD].table_from([v, w2.clients[LEAD].table_from(
    [w2.clients[LEAD].table_from([h, x]) for h, x in items])]) for v, items in log])
w2.slash(LEAD, "changelog")
own = [e for e in g2.DEBUG_LIST(g2.AllSetChangelog.ScrollBox).values() if e.kind == "stage"]
check(len(own) == 3 and own[0].button.template is False and own[0].icon.endswith("UI-MinusButton-Up")
      and own[1].icon.endswith("UI-PlusButton-Up"),
      "changelog: without the game's header template, AllSet's own bar with the plus and minus buttons")
own[1].button.sc.OnClick(own[1].button)
check(len(g2.DEBUG_NODES(g2.AllSetChangelog.ScrollBox)) == 5, "changelog: its own bar opens a stage too")
_e2 = w2.clients[LEAD].table_from
_s2 = _e2([_e2(["12", _e2([_e2(["", "The same as 12-alpha, now as a stable version."])])]),
           _e2(["12-alpha", _e2([_e2(["Twelve.", "w"])])])])
_s2[1]["summary"] = _e2([_e2([h, x]) for h, x in SUM])
g2.PR.CHANGELOG = _s2
w2.slash(LEAD, "changelog"); w2.slash(LEAD, "changelog")
_ev = [e for e in g2.DEBUG_LIST(g2.AllSetChangelog.ScrollBox).values() if e.kind == "every"]
check(len(_ev) == 1 and _ev[0].icon.endswith("UI-PlusButton-Up") and _ev[0].button.kind == "CheckButton",
      "changelog: without the game's header template, the Every change line has the plain plus, on a frame of its own kind")
_ev[0].button.sc.OnClick(_ev[0].button)
check(list(g2.DEBUG_NODES(g2.AllSetChangelog.ScrollBox).values())[-1] == "Twelve.",
      "changelog: without the game's header template, a click on Every change opens it")

# Unit: the screen rule for a Lua value (ScreenChecks.lua) knows "the group table: a line" (the changelog's words) from
# what tostring gives for a table or function
TF = g.LOAD_TESTS().TextFault
check(TF("Cache shows the group table: a line per player") is None and TF("a function: of the window") is None
      and TF(w.clients[LEAD].eval("tostring({})")) == "a Lua value" and TF("function: 0x55d3c2a8") == "a Lua value"
      and TF("table: 000001AB2C3D4E5F") == "a Lua value",
      "screen rules: a table or function printed is a Lua value, the words \"table: \" in a sentence aren't")
check(TF('Shows "Checking..." for a second') is None and TF("Checking...") is None and TF("Long name cut...") == "an ellipsis",
      "screen rules: \"Checking...\" is the progress marker, also inside a sentence; any other ... is an ellipsis")
NAMES = w.clients[LEAD].eval('{ ["What Comes Around..."] = true, ["... and that note you found"] = true }')
check(TF('[25] What Comes Around...', NAMES) is None and TF('[22] ... and that note you found', NAMES) is None
      and TF("[25] What Comes Around... and more...", NAMES) == "an ellipsis"
      and TF("[25] What Comes Around...") == "an ellipsis",
      "screen rules: a name the game gave keeps its ellipsis, AllSet's own words don't")
