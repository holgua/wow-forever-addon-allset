"""Readiness: the score from the panel's grades, the ten phrases, and where the phrase shows (the details panel's
header, the badge's line in the unit tooltip, the minimap button's tooltip)

Run alone: python tests/run_tests.py readiness   (the harness: tests/harness.py)
"""
import glob
import os

from harness import *  # noqa: F401,F403

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

# 1. Unit: the ten phrases, best first, each band 10 wide, one table
w = World(talent_party())
w.require(LEAD, "BugSack")
c = w.clients[LEAD]
g = w.g(LEAD)
phrases = [(p.min, p.text, p.grade) for p in g.PR.READINESS_PHRASES.values()]
check([m for m, _, _ in phrases] == [90, 80, 70, 60, 50, 40, 30, 20, 10, 0] and len({t for _, t, _ in phrases}) == 10,
      "phrases: ten, best first, one per 10 points: %r" % phrases)
check([gr for _, _, gr in phrases] == ["good"] + ["warn"] * 4 + ["bad"] * 5,
      "phrases: green from 90, orange from 50, red below 50 (Not ready)")
pf = lambda n: c.eval("PR.ReadinessPhraseFor(%d).text" % n)
check([pf(n) for n in (100, 90, 89, 50, 49, 40, 39, 9, 0)]
      == ["Properly ready", "Properly ready", "As ready as it gets", "Kind of ready", "Ready-adjacent", "Ready-adjacent",
          "Not ready, but trying", "Technically present", "Technically present"],
      "phrases: each score finds its band")
# One place names them (Holger, 6 Dec 2026: "we will swap out one or the other phrase"): no other Lua file has one
texts = [t for _, t, _ in phrases]
elsewhere = []
for path in glob.glob(os.path.join(ROOT, "*.lua")):
    if os.path.basename(path) in ("Readiness.lua", "Changelog.lua"):
        continue
    # the code, not its comments (they may quote a phrase as an example)
    src = "\n".join(line.split("--", 1)[0] for line in open(path, encoding="utf-8").read().splitlines())
    elsewhere += ["%s: %s" % (os.path.basename(path), t) for t in texts if '"%s' % t in src]
check(not elsewhere, "phrases: only Readiness.lua names them: %r" % elsewhere)

# 2. Before the check: no phrase for anyone but yourself (their badge is the hourglass)
g.SlashCmdList.ALLSET("")
B, C, D, E = (w.guid(n) for n in ("Borin Stonehand", "Cira Moonwhisper", "Dax Ironfoot", "Eli Dawnshade"))
score = lambda guid: c.eval("PR.Readiness(%r)" % guid)
check(score(B) is None, "readiness: checking: no score")
check(score(w.guid(LEAD)) is not None, "readiness: yourself: a score before any check")
w.deliver()
w.run(5)

# 3. Model B: held on the badge's line. Borin has AllSet and passes every rule: 50 or more; Cira breaks two rules
# (BugSack disabled, 2 unspent talent points): 49 or less; Dax (no AllSet) and Eli (offline): none
check(g.PR.Look(B) == "installed" and 50 <= score(B) <= 99, "readiness: ready: 50 to 99 (%r)" % score(B))
check(g.PR.Look(C) == "notready" and 0 <= score(C) <= 49, "readiness: not ready: below 50 (%r)" % score(C))
check(score(D) is None and score(E) is None, "readiness: no AllSet, offline: no score")
# The hold, with the grades made all one word: every check red but no rule failing is still 50 (the badge says Ready);
# every check green is 99, not 100, while a row is unknown (Borin was never seen at his class trainer)
c.execute("_G.SAVED_GRADE = PR.Grade; PR.Grade = function() return 'bad' end")
all_bad = score(B)
c.execute("PR.Grade = function() return 'good' end")
all_good = score(B)
c.execute("PR.Grade = _G.SAVED_GRADE")
check(all_bad == 50, "readiness: everything red but no rule failing: held at 50 (%r)" % all_bad)
check(all_good == 99 and c.eval("PR.Row(%r, 'trainer') == nil or not PR.Row(%r, 'trainer').known" % (B, B)),
      "readiness: everything green with the trainer row unknown: 99, never 100 (%r)" % all_good)
# A rule failing holds a high share at 49: Cira's rules stubbed to pass would score higher
c.execute("_G.SAVED_NR = PR.NotReady; PR.NotReady = function() return false end; "
          "_G.SAVED_LOOK = PR.Look; PR.Look = function(g) local l = _G.SAVED_LOOK(g); "
          "if l == 'notready' then return 'installed' end return l end")
free = score(C)
c.execute("PR.NotReady, PR.Look = _G.SAVED_NR, _G.SAVED_LOOK")
check(free >= 50 and score(C) <= 49, "readiness: the same player with the rules passing: 50 or more (%r, %r)"
      % (free, score(C)))

# 4. Where it shows: the details panel's header leads with the phrase in its grade's colour
hexc = lambda grade: c.eval("PR.ColorText('', PR.GRADE_TEXT.%s)" % grade)[:10]
pb = g.PR.ReadinessPhrase(B)
g.PR.ShowDetailsPanel(B)
g.NOW = w.now
g.PR.RefreshDetailsPanel()
dt = w.details(LEAD)
check(dt["sub2"] == "Westfall" and dt["sub3"] == "%s%s|r" % (hexc(pb.grade), pb.text),
      "details: the location, then the phrase on its own line in its colour (Holger's option A): %r %r"
      % (dt["sub2"], dt["sub3"]))
# The phrase's tooltip (Holger's pick, 6 Dec 2026): on the words, above them; "Readiness", the score in the phrase's
# colour, then the checks that fail with their points of their share
hov = g.AllSetDetailsPanel.sub3Hover
check(hov.shown and c.eval("AllSetDetailsPanel.sub3Hover.tip == PR.READINESS_TIP"),
      "details: the phrase takes the mouse")


# Where its tooltip goes (Holger's screenshot, 7 Dec 2026: above the phrase it covered the header, which showed through
# the game's see-through tooltip): above the whole window when the screen has room, else beside it, never over it
def place(top, left, tip_h=120, tip_w=220):
    c.execute("AllSetDetailsPanel.GetRect = function() return %d, %d - 600, 340, 600 end; "
              "GameTooltip.h, GameTooltip.w = %d, %d" % (left, top, tip_h, tip_w))
    hov.sc.OnEnter(hov)
    pts = c.eval("(rawget(GameTooltip, 'point') or '') .. ' ' .. (rawget(GameTooltip, 'relPoint') or '')")
    hov.sc.OnLeave(hov)
    return hov.placed, pts


check(place(600, 600) == ("above", "BOTTOM TOP"), "readiness tooltip: room above: above the window %r" % (place(600, 600),))
check(place(850, 400) == ("right", "TOPLEFT TOPRIGHT"),
      "readiness tooltip: no room above: right of the window and its tabs %r" % (place(850, 400),))
check(place(850, 1250) == ("left", "TOPRIGHT TOPLEFT"),
      "readiness tooltip: no room above or right: left of the window %r" % (place(850, 1250),))
c.execute("AllSetDetailsPanel.GetRect = nil; GameTooltip.h, GameTooltip.w = nil, nil")


def phrase_tip(guid):
    g.PR.ShowDetailsPanel(guid)
    g.NOW = w.now
    g.PR.RefreshDetailsPanel()
    c.execute("GameTooltip.lines, GameTooltip.colors = {}, {}")
    hov.sc.OnEnter(hov)
    lines = [str(x) for x in g.GameTooltip.lines.values()]
    hov.sc.OnLeave(hov)
    return lines


def fails(guid):
    f = g.PR.ReadinessFails(guid)
    return None if f is None else [(x.key, x.points, x.of, x.grade) for x in f.values()]


# Unit: the checks that fail, in the panel's order, each its points of its share (rounded); greens left out
fc = fails(C)
check(fc and all(gr != "good" for _, _, _, gr in fc) and all(0 <= p <= o for _, p, o, _ in fc)
      and all(p == 0 for _, p, _, gr in fc if gr == "bad"),
      "fails: Cira: only checks not green, red keeps 0, yellow half: %r" % fc)
check([k for k, _, _, _ in fc][:2] == ["required", "talents"],
      "fails: in the panel's order, her two failing rules first: %r" % fc)
c.execute("_G.SAVED_GRADE = PR.Grade; PR.Grade = function() return 'warn' end")
half = fails(B)
c.execute("PR.Grade = function() return 'good' end")
none = fails(B)
c.execute("PR.Grade = _G.SAVED_GRADE")
check(half and abs(sum(o for _, _, o, _ in half) - 100) <= len(half) and all(abs(p * 2 - o) <= 1 for _, p, o, _ in half),
      "fails: every check yellow: the shares make the 100, each keeps half: %r" % half)
check(none == [], "fails: every check green: an empty list")
check(fails(D) is None, "fails: no AllSet: none")
# Cira's tooltip: the score, the heading, a line per failing check with "points / share"
tc = phrase_tip(C)
check(tc[:4] == ["Readiness", "Score  %d%%" % score(C), " ", "Checks that fail  Points"]
      and tc[4:6] == ["Required add-ons  %d / %d" % fc[0][1:3], "Unspent talent points  %d / %d" % fc[1][1:3]]
      and len(tc) == 4 + len(fc),
      "tooltip: Cira: Readiness, Score, then the checks that fail: %r" % tc)
# Borin with every check green: the score alone
c.execute("_G.SAVED_GRADE = PR.Grade; PR.Grade = function() return 'good' end")
tb = phrase_tip(B)
c.execute("PR.Grade = _G.SAVED_GRADE")
check(tb == ["Readiness", "Score  %d%%" % all_good], "tooltip: nothing fails: the score alone: %r" % tb)
# Dax (no AllSet): no phrase, nothing to hover
g.PR.ShowDetailsPanel(D)
g.PR.RefreshDetailsPanel()
check(not hov.shown, "details: no phrase (no AllSet): nothing takes the mouse there")
g.PR.ShowDetailsPanel(B)
g.PR.RefreshDetailsPanel()

# the badge's line: the phrase alone, in the same colour
lines = [(l[1], tuple(round(x, 2) for x in l[2].values())) for l in g.PR.BadgeTooltipLines(C).values()]
pc = g.PR.ReadinessPhrase(C)
check(lines == [(pc.text, (1, 0.3, 0.3))], "badge: Cira's line is her phrase in red: %r" % lines)
check([l[1] for l in g.PR.BadgeTooltipLines(D).values()] == ["No AllSet"], "badge: no AllSet")
g.PR.HideDetailsPanel()

# 5. Without grades (the layer rule): no score; the panel shows the location alone, the badge the state, the minimap
# button its name
c.execute("_G.SAVED_GRADE = PR.Grade; PR.Grade = nil")
check(score(B) is None, "no grades: no score")
check([l[1] for l in g.PR.BadgeTooltipLines(B).values()] == ["Has AllSet"]
      and [l[1] for l in g.PR.BadgeTooltipLines(C).values()] == ["Not ready"], "no grades: the badge says the state")
check(c.eval("PR.MinimapTooltipText()") == "AllSet", "no grades: the minimap button says AllSet")
g.PR.ShowDetailsPanel(B)
g.PR.RefreshDetailsPanel()
check(w.details(LEAD)["sub2"] == "Westfall" and w.details(LEAD)["sub3"] == "",
      "no grades: the location alone, no third line")
g.PR.HideDetailsPanel()
c.execute("PR.Grade = _G.SAVED_GRADE")

# 6. The minimap button: "You are" and your phrase, its first letter small, in its colour
me = g.PR.ReadinessPhrase(w.guid(LEAD))
check(c.eval("PR.MinimapTooltipText()") == "You are %s%s|r" % (hexc(me.grade), me.text[0].lower() + me.text[1:]),
      "minimap: you are, then your phrase: %r" % c.eval("PR.MinimapTooltipText()"))
