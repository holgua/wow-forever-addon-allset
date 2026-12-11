"""Readiness: the score from the panel's grades, the ten phrases, and where the phrase shows (the details panel's
header, the badge's line in the unit tooltip, the minimap button's tooltip)

Run alone: python tests/run_tests.py readiness   (the harness: tests/harness.py)
"""
import glob
import os

from harness import *  # noqa: F401,F403

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

# 1. Unit: the eleven phrases, best first, "Born ready" only at 100, then each band 10 wide, one table; their colour
# from the score by thirds of the list, in its own table beside them (Holger's pick C, 11 Dec 2026)
w = World(talent_party())
w.require(LEAD, "BugSack")
c = w.clients[LEAD]
g = w.g(LEAD)
phrases = [(p.min, p.text, p.grade) for p in g.PR.READINESS_PHRASES.values()]
check(all(gr is None for _, _, gr in phrases), "phrases: the grade isn't on the phrases (PR.READINESS_GRADES has it)")
gf = lambda n: c.eval("PR.ReadinessGradeFor(%d)" % n)
check([gf(n) for n in (100, 99, 80, 79, 50, 49, 1, 0)] == ["good", "good", "good", "warn", "warn", "bad", "bad", "bad"],
      "phrase colour: green from 80, orange from 50, red below: %r" % [gf(n) for n in (100, 99, 80, 79, 50, 49, 1, 0)])
# every phrase one colour: the first three green, the next three orange, the rest red
by_phrase = [gf(mn) for mn, _, _ in phrases]
check(by_phrase == ["good"] * 3 + ["warn"] * 3 + ["bad"] * 5, "phrase colour: by thirds of the list: %r" % by_phrase)
check(all(gf(mn) == gf(phrases[i - 1][0] - 1) if i > 0 else True for i, (mn, _, _) in enumerate(phrases)),
      "phrase colour: one colour across each phrase's band")
pf = lambda n: c.eval("PR.ReadinessPhraseFor(%d).text" % n)
check([pf(n) for n in (100, 99, 90, 89, 50, 49, 40, 39, 9, 0)]
      == ["Born ready", "Properly ready", "Properly ready", "As ready as it gets", "Kind of ready", "Ready-adjacent",
          "Ready-adjacent", "Not ready, but trying", "Technically present", "Technically present"],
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

# 3. The least-worst score (Holger, 7 Dec 2026): every check that isn't green multiplies the score down, red by
# 1 - weight/35, orange by 1 - weight/140; no hold. Borin has AllSet and passes every rule; Cira breaks two rules
# (BugSack disabled, 2 unspent talent points); Dax (no AllSet) and Eli (offline): none
check(g.PR.Look(B) == "installed" and 50 <= score(B) <= 99, "readiness: ready: 50 to 99 (%r)" % score(B))
check(g.PR.Look(C) == "notready" and 0 <= score(C) <= 99, "readiness: not ready: a score (%r)" % score(C))
check(score(D) is None and score(E) is None, "readiness: no AllSet, offline: no score")
# Unit, against the weights in Checks.lua: the product over the checks that aren't green, rounded
weights = {k: v.weight for k, v in ((x.id, x) for x in g.PR.CHECKS.values())}
def expected(grades):
    s_ = 1.0
    for k, gr in grades.items():
        s_ *= 1 - weights[k] / (35.0 if gr == "bad" else 140.0)
    return int(s_ * 100 + 0.5)
def score_with(grades, unknown=()):
    c.execute("_G.SAVED_CG = PR.CheckGrade; _G.GRADES = {%s}; _G.UNK = {%s}; "
              "PR.CheckGrade = function(g, id) if _G.UNK[id] then return nil end "
              "return _G.GRADES[id] or 'good' end; "
              "_G.SAVED_LOOK0 = PR.Look; PR.Look = function() return 'installed' end"
              % (", ".join("%s = %r" % (k, v) for k, v in grades.items()), ", ".join("%s = true" % k for k in unknown)))
    n, p = score(B), c.eval("PR.ReadinessPhrase(%r).grade" % B)
    c.execute("PR.CheckGrade, PR.Look = _G.SAVED_CG, _G.SAVED_LOOK0")
    return n, p
check(score_with({}) == (100, "good") and pf(100) == "Born ready", "score: every check green: 100, Born ready, green")
check(score_with({}, ("trainer" if "trainer" in weights else "spells",))[0] == 99,
      "score: every check green but one unknown: 99, never 100")
for grades in ({"required": "bad"}, {"talents": "bad"}, {"bags": "bad"}, {"durability": "warn"}, {"fit": "warn"},
               {"required": "bad", "durability": "bad", "talents": "warn"}, {"framerate": "warn", "pawn": "warn"},
               {"durability": "bad", "fit": "bad"}):
    want = expected(grades)
    got, colour = score_with(grades)
    check(got == want, "score: %r: %r (want %r)" % (grades, got, want))
    check(colour == gf(want), "score: %r: the colour from the score, not the checks: %r" % (grades, colour))
check(score_with({"required": "bad"})[0] == 57 and score_with({"durability": "warn"})[0] == 89
      and score_with({"fit": "warn"})[0] == 89 and score_with({"bags": "bad"})[0] == 86,
      "score: weight 15 red keeps 57, weight 15 orange 89 (Durability, Fit), weight 5 red 86")
# Two checks at 15 where Condition was one (Holger, 9 Dec 2026, accepted): low on both drops further than one alone
check(score_with({"durability": "bad", "fit": "bad"})[0] == 33 < score_with({"durability": "bad"})[0] == 57,
      "score: Durability and Fit both red keep 33, one of them 57")
# Every check red is far down the scale, never 0
allbad = score_with({k: "bad" for k in weights})[0]
check(1 <= allbad <= 5, "score: every check red: near 0, not 0 (%r)" % allbad)
# The badge's Not ready no longer makes the phrase red (Holger's pick C, 11 Dec 2026): the colour follows the score
c.execute("_G.SAVED_LOOK1 = PR.Look; PR.Look = function() return 'notready' end")
nr, nrs = c.eval("PR.ReadinessPhrase(%r).grade" % B), score(B)
c.execute("PR.Look = _G.SAVED_LOOK1")
check(nr == gf(nrs), "colour: Not ready on the badge: the score's colour (%r at %r)" % (nr, nrs))
# One red check at weight 15 keeps 57: Kind of ready, orange, though Not ready (the brief's example)
check(score_with({"required": "bad"}) == (57, "warn") and pf(57) == "Kind of ready",
      "colour: one red check, 57: Kind of ready in orange: %r" % (score_with({"required": "bad"}),))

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
    return None if f is None else [(x.key, x.grade) for x in f.values()]


# Unit: the checks that aren't green, in the panel's order, each with its grade; greens left out
fc = fails(C)
check(fc and all(gr in ("warn", "bad") for _, gr in fc), "fails: Cira: only checks not green: %r" % fc)
check([k for k, _ in fc][:2] == ["required", "talents"],
      "fails: in the panel's order, her two failing rules first: %r" % fc)
c.execute("_G.SAVED_GRADE = PR.Grade; PR.Grade = function() return 'warn' end")
half = fails(B)
c.execute("PR.Grade = function() return 'good' end")
none = fails(B)
c.execute("PR.Grade = _G.SAVED_GRADE")
check(half and all(gr == "warn" for _, gr in half), "fails: every check orange: each listed orange: %r" % half)
check(none == [], "fails: every check green: an empty list")
check(fails(D) is None, "fails: no AllSet: none")
# Cira's tooltip: the score, the heading, a line per failing check with "points / share"
tc = phrase_tip(C)
# Holger's pick A (7 Dec 2026): each failing check as the panel's row shows it, its key and value, in its grade's colour
dc = w.details(LEAD)
# Holger's pick A with description 2 (7 Dec 2026): the phrase as the title, the score, "Improve these" over the rows,
# the hover's longer labels where it has no category (Required AddOns, Equipment Condition), what Readiness is last
TIP = g.PR.READINESS_TIP
ABOUT = TIP.about.text
phr = g.PR.ReadinessPhraseFor(score(C)).text
# Holger's pick B (7 Dec 2026): the reasons, red, under "Fix these" (Holger, 7 Dec 2026; "Not ready because of" before),
# then the orange rows under "Improve these"; a long value (the paper doll's slots) goes on over the next lines
n_red = len([1 for _, gr in fc if gr == "bad"])
have_, all_ = dc["rows"]["System/AddOns"].split(" / ")
check(TIP.reasons == "Fix these" and tc[:4] == [phr, "Score  %d%%" % score(C), " ", "Fix these"]
      and tc[4:6] == ["Required AddOns  %d missing" % (int(all_) - int(have_)),
                      "Talent points  %s" % dc["rows"]["Talents/Unspent talent points"]]
      and n_red == 2 and tc[6:8] == [" ", "Improve these"] and tc[-2:] == [" ", ABOUT],
      "tooltip: Cira: the phrase, Score, her two reasons as the hover says them (AddOns missing, Talent points), then "
      "the rows to improve, what it is: %r" % tc)
check(ABOUT.startswith("How ready this player is for a dungeon run: 100% when every row in their details panel is green. "
                       "A red row makes them not ready."),
      "tooltip: the explanation says a red row makes the player not ready: %r" % ABOUT)
# By category (Holger, 9 Dec 2026): Consumables a heading over its four rows, indented; Fit alone in Equipment says it,
# "Equipment Fit", its slots to fill as a sentence going on over the next line, three to a line
improve = tc[8:-2]
check(improve == ["Consumables", "    Buff food  0 left", "    Drinks  0 left", "    Healing potions  0 left",
                  "    Mana potions  0 left", "Equipment Fit  Fill Finger 1, Finger 2, Back,", "   Off Hand."],
      "tooltip: by category, Consumables over its rows, Fit alone as Equipment Fit with its slots to fill: %r" % improve)
# Every line is a panel row with the same key (or the hover's label for it) and value, and every counted row the
# panel colours yellow or red is a line
LABEL_KEY = {"Required AddOns": "AddOns", "Talent points": "Unspent talent points", "Repair All Items": "Durability",
             "Equipment Fit": "Fit"}
fails_lines = [l.strip() for l in tc[4:6] + improve if "  " in l.strip() and not l.startswith("   O")]
rows_c = {k.split("/", 1)[1]: v for k, v in dc["rows"].items()}
check(all(rows_c.get(LABEL_KEY.get(l.split("  ")[0], l.split("  ")[0])) == l.split("  ", 1)[1]
          for l in fails_lines if l.split("  ")[0] not in ("Required AddOns", "Equipment Fit")),
      "tooltip: each line is the panel's row, key and value: %r" % fails_lines)
# The explanation in the game's small font; the line gets its own font back once the tooltip is cleared or hidden
c.execute("GameTooltip.lines, GameTooltip.colors = {}, {}")
hov.sc.OnEnter(hov)
n_about = c.eval("GameTooltip:NumLines()")
small = c.eval("GameTooltipTextLeft%d:GetFontObject() == GameTooltipTextSmall" % n_about)
hov.sc.OnLeave(hov)
c.execute("if GameTooltip.sc.OnHide then GameTooltip.sc.OnHide(GameTooltip) end")
back = c.eval("GameTooltipTextLeft%d:GetFontObject() == GameTooltipText" % n_about)
check(small and back, "tooltip: the explanation in the small font, the line back to the normal one after: %r %r"
      % (small, back))
counted = {x.id for x in g.PR.CHECKS.values() if x.weight > 0 and x.id not in ("pawn",)}
red_rows = {"Fit" if x.id == "items" else x.key for x in g.PR.CHECKS.values() if x.id in counted and x.key
            and c.eval("PR.CheckGrade(%r, %r)" % (C, x.id)) in ("warn", "bad")}
check(sorted(red_rows) == sorted(LABEL_KEY.get(l.split("  ")[0], l.split("  ")[0]) for l in fails_lines),
      "tooltip: lists exactly the counted checks that aren't green: %r %r" % (red_rows, fails_lines))
# Borin with every check green: the score alone
c.execute("_G.SAVED_GRADE = PR.Grade; PR.Grade = function() return 'good' end")
tb = phrase_tip(B)
all_good = score(B)
c.execute("PR.Grade = _G.SAVED_GRADE")
check(tb == [g.PR.ReadinessPhraseFor(all_good).text, "Score  %d%%" % all_good, " ", ABOUT],
      "tooltip: nothing fails: the phrase, the score and what it is, no heading: %r" % tb)
# Dax (no AllSet): no phrase, nothing to hover
g.PR.ShowDetailsPanel(D)
g.PR.RefreshDetailsPanel()
check(not hov.shown, "details: no phrase (no AllSet): nothing takes the mouse there")
g.PR.ShowDetailsPanel(B)
g.PR.RefreshDetailsPanel()

# the badge's line: the phrase alone, in the same colour
lines = [(l[1], tuple(round(x, 2) for x in l[2].values())) for l in g.PR.BadgeTooltipLines(C).values()]
pc = g.PR.ReadinessPhrase(C)
check(pc.grade == g.PR.ReadinessGradeFor(score(C))
      and lines == [(pc.text, tuple(round(x, 2) for x in g.PR.GRADE_TEXT[pc.grade].values()))],
      "badge: Cira's line is her phrase in her score's colour: %r" % lines)
check([l[1] for l in g.PR.BadgeTooltipLines(D).values()] == ["No AllSet"], "badge: no AllSet")
g.PR.HideDetailsPanel()

# 5. Without grades (the layer rule): no score; the panel shows the location alone, the badge the state, the minimap
# button its name
c.execute("_G.SAVED_GRADE = PR.Grade; PR.Grade = nil")
check(score(B) is None, "no grades: no score")
# the rules read the checks, which need the grades (one judge, 7 Dec 2026): without them nothing makes a player Not ready
check([l[1] for l in g.PR.BadgeTooltipLines(B).values()] == ["Has AllSet"]
      and [l[1] for l in g.PR.BadgeTooltipLines(C).values()] == ["Has AllSet"],
      "no grades: no check judges, the badge says the state: %r" % [l[1] for l in g.PR.BadgeTooltipLines(C).values()])
c.execute("PR.ShowTooltip(UIParent, 'ANCHOR_LEFT', true)")
check(list(g.GameTooltip.lines.values()) == ["AllSet", "Right-click: the party panel"],
      "no grades: the minimap button says AllSet, then its right-click (the party panel, 9 Dec 2026): %r" % list(g.GameTooltip.lines.values()))
g.PR.ShowDetailsPanel(B)
g.PR.RefreshDetailsPanel()
check(w.details(LEAD)["sub2"] == "Westfall" and w.details(LEAD)["sub3"] == "",
      "no grades: the location alone, no third line")
g.PR.HideDetailsPanel()
c.execute("PR.Grade = _G.SAVED_GRADE")

# 6. The minimap button: the panel's readiness hover, the same lines (Holger, 8 Dec 2026), then its right-click's hint
# (9 Dec 2026)
c.execute("PR.ShowTooltip(UIParent, 'ANCHOR_LEFT', true)")
mm = list(g.GameTooltip.lines.values())
g.PR.ShowDetailsPanel(w.guid(LEAD))
g.PR.RefreshDetailsPanel()
g.GameTooltip.Hide(g.GameTooltip)
c.execute("PR.DetailsTooltip(PR.READINESS_TIP, %r)" % w.guid(LEAD))
panel_tip = list(g.GameTooltip.lines.values())
g.PR.HideDetailsPanel()
check(mm and mm == panel_tip + ["Right-click: the party panel"],
      "minimap: the hover is the panel's readiness hover, then \"Right-click: the party panel\": %r vs %r" % (mm, panel_tip))

# 6a. Integration (Holger's pick C, 11 Dec 2026): Not ready with one red check (AddOns, weight 15) scores 57, "Kind of
# ready", orange in all four places: the header, the phrase's hover (title and Score), the minimap button's tooltip and
# the badge's line; "Fix these" keeps the check's red
ME = w.guid(LEAD)
c.execute("_G.SAVED_CG6 = PR.CheckGrade; PR.CheckGrade = function(g, id) return id == 'required' and 'bad' or 'good' end; "
          "_G.SAVED_NR6 = PR.NotReady; PR.NotReady = function() return true end")
ORANGE = tuple(g.PR.GRADE_TEXT.warn.values())
rgb = lambda i: tuple(round(x, 2) for x in g.GameTooltip.colors[i].values())[:3]
check(score(ME) == 57 and g.PR.ReadinessPhrase(ME).text == "Kind of ready", "one red check: 57, Kind of ready")
g.PR.ShowDetailsPanel(ME)
g.NOW = w.now
g.PR.RefreshDetailsPanel()
check(w.details(LEAD)["sub3"] == "%sKind of ready|r" % hexc("warn"),
      "one red check: the header's phrase in orange: %r" % w.details(LEAD)["sub3"])
c.execute("GameTooltip.lines, GameTooltip.colors = {}, {}")
hov.sc.OnEnter(hov)
ht = [str(x) for x in g.GameTooltip.lines.values()]
hc = [rgb(i) for i in range(1, len(ht) + 1)]
hov.sc.OnLeave(hov)
fix = ht.index("Fix these") if "Fix these" in ht else -1
check(ht[:2] == ["Kind of ready", "Score  57%"] and hc[0] == ORANGE and hc[1] == ORANGE
      and fix > 0 and hc[fix] == tuple(g.PR.GRADE_TEXT.bad.values()),
      "one red check: the hover's title and Score in orange, Fix these in red: %r %r" % (ht, hc))
g.PR.HideDetailsPanel()
g.GameTooltip.Hide(g.GameTooltip)
c.execute("PR.ShowTooltip(UIParent, 'ANCHOR_LEFT', true)")
mt = [str(x) for x in g.GameTooltip.lines.values()]
check(mt[:2] == ["Kind of ready", "Score  57%"] and rgb(1) == ORANGE and rgb(2) == ORANGE,
      "one red check: the minimap button's tooltip in orange: %r" % mt)
g.GameTooltip.Hide(g.GameTooltip)
bl = [(l[1], tuple(l[2].values())) for l in g.PR.BadgeTooltipLines(ME).values()]
check(bl == [("Kind of ready", ORANGE)], "one red check: the badge's line in orange: %r" % bl)
c.execute("PR.CheckGrade, PR.NotReady = _G.SAVED_CG6, _G.SAVED_NR6")

# 6b. The details panel's side tabs (Holger's pick A, 8 Dec 2026): under the player's name, their readiness hover as it
# is, the same lines as their panel's phrase; a player without a score, the badge's line; filled again when their
# state moves, while the panel shows someone else
g.PR.ShowDetailsPanel(B)
g.PR.RefreshDetailsPanel()
tab_of = lambda guid: [t for t in list(c.eval("AllSetDetailsPanel.tabs").values()) if t.shown and t.guid == guid][0]
g.GameTooltip.Hide(g.GameTooltip)
c.execute("PR.DetailsTooltip(PR.READINESS_TIP, %r)" % C)
cira_tip = list(g.GameTooltip.lines.values())
g.GameTooltip.Hide(g.GameTooltip)
tc_ = tab_of(C)
tc_.sc.OnEnter(tc_)
tab_tip = list(g.GameTooltip.lines.values())
check(tab_tip == ["Cira Moonwhisper"] + cira_tip and len(cira_tip) > 3 and ABOUT in tab_tip,
      "side tab: Cira's name, then her readiness hover as her phrase shows it: %r vs %r" % (tab_tip, cira_tip))
cc = g.RAID_CLASS_COLORS["DRUID"]
check(c.eval("GameTooltip:GetOwner().guid") == C
      and tuple(round(x, 2) for x in g.GameTooltip.colors[1].values())[:3] == tuple(round(x, 2) for x in (cc.r, cc.g, cc.b)),
      "side tab: the hover belongs to the tab, the name in the class colour")
# her state moves while the pointer stays on the tab: the panel's tick fills the hover again
c.execute("PR.Put(%r, 'game.level', (PR.Get(%r, 'game.level') or 1) + 1, 'local')" % (C, C))
c.execute("_G.TAB_TIP_FILLS = 0; local f = PR.DetailsTabTooltip; PR.DetailsTabTooltip = function(...) "
          "TAB_TIP_FILLS = TAB_TIP_FILLS + 1; return f(...) end")
c.execute("AllSetDetailsPanel.Tick(); AllSetDetailsPanel.Tick()")
check(c.eval("TAB_TIP_FILLS") == 1, "side tab: her cache moved: the hover is filled again, once: %r" % c.eval("TAB_TIP_FILLS"))
tc_.sc.OnLeave(tc_)
td_ = tab_of(D)
td_.sc.OnEnter(td_)
check(list(g.GameTooltip.lines.values()) == ["Dax Ironfoot", "No AllSet"],
      "side tab: no AllSet, no score: the name and the badge's line: %r" % list(g.GameTooltip.lines.values()))
td_.sc.OnLeave(td_)
g.PR.HideDetailsPanel()

# 7. One judge (Holger's architecture decision, 7 Dec 2026): every check in Checks.lua is a panel row (Pawn upgrades:
# the paper doll's arrows), and the panel colours that row with the check's grade, the one the score, the phrase's
# tooltip and the rules read. Walked for every player with a panel: Borin, Cira and yourself.
BAR_RGB = {"good": (0.38, 0.56, 0.22), "warn": (0.68, 0.54, 0.15), "bad": (0.6, 0.17, 0.14)}
NEUTRAL_RGB = (0.4, 0.45, 0.5)
TEXT_RGB = {k: tuple(round(x, 2) for x in v.values()) for k, v in g.PR.GRADE_TEXT.items()}
bad_rows = []
seen_ids = set()
for who in (B, C, w.guid(LEAD)):
    g.PR.ShowDetailsPanel(who)
    g.NOW = w.now
    g.PR.RefreshDetailsPanel()
    d = w.details(LEAD)
    by_key = {k.split("/", 1)[1]: k for k in d["rows"]}
    for ch in g.PR.CHECKS.values():
        grade = c.eval("PR.CheckGrade(%r, %r)" % (who, ch.id))
        key = c.eval("PR.CheckKey(%r, PR.Check(%r))" % (who, ch.id))
        if ch.id == "pawn" or grade in (None, False):
            continue
        seen_ids.add(ch.id)
        if ch.id == "items":        # no row: the paper doll's bars, red ones exactly while the check is red, and with
            # none red, yellow ones exactly while it is orange (Holger, 7 Dec 2026: yellow bars are not green)
            colours = [tuple(round(v, 2) for v in (x.get("barColor") or ())) for x in d["doll"].values()]
            reds, yellows = colours.count(BAR_RGB["bad"]), colours.count(BAR_RGB["warn"])
            empties = c.eval("PR.WearTotals(%r) and PR.WearTotals(%r).empty or 0" % (who, who))
            if bool(reds) != (grade == "bad") or (not reds and not empties and bool(yellows) != (grade == "warn")):
                bad_rows.append((who, ch.id, grade, reds, yellows))
            continue
        path = by_key.get(key)
        if not path:
            bad_rows.append((who, ch.id, "no row %r" % key))
        elif path in d["bars"]:
            want = BAR_RGB.get(grade, NEUTRAL_RGB)
            if tuple(round(x, 2) for x in d["bars"][path][2]) != want:
                bad_rows.append((who, ch.id, grade, d["bars"][path][2]))
        else:
            got = d["textColors"].get(path)
            got = got and tuple(round(x, 2) for x in got)
            if got != TEXT_RGB.get(grade):
                bad_rows.append((who, ch.id, grade, got))
g.PR.HideDetailsPanel()
check(not bad_rows and len(seen_ids) >= 8,
      "checks: each graded check's row in the panel has the check's colour (%d checks seen): %r" % (len(seen_ids), bad_rows))
# The rules break exactly when their check is red: Cira's two failing rules are her red required and talents checks
viol = sorted(v.rule for v in (g.PR.Violations(C) or {}).values())
red_rule_checks = sorted(ch.rule for ch in g.PR.CHECKS.values()
                         if ch.rule and c.eval("PR.CheckGrade(%r, %r)" % (C, ch.id)) == "bad")
check(viol == red_rule_checks == ["required-addons", "unspent-talent-points"],
      "checks: Cira's broken rules are her red checks that have a rule: %r %r" % (viol, red_rule_checks))
# Framerate and Network are graded in the panel but count nothing (Holger, 7 Dec 2026): weight 0, never in the tooltip
# Since 7 Dec 2026 (Holger: "everything that can go red, needs to also go into the score (properly weighted of course)")
# every check has a weight, in three tiers: 15 stops a run, 10 costs every pull, 5 the rest
check(all(ch.weight in (5, 10, 15) for ch in g.PR.CHECKS.values()),
      "checks: every check has a weight of one of the three tiers, none 0: %r" % {ch.id: ch.weight for ch in g.PR.CHECKS.values()})

# 8. Below level 10 (Holger's screenshot, 7 Dec 2026: a level 6 Rogue): Buff food and the potions have no grade, grey
# in the panel and not in the tooltip (no Plain food since 7 Dec 2026: no food is graded below level 10)
c.execute("_G.SAVED_GET = PR.Get; PR.Get = function(g, k) if g == %r and k == 'game.level' then return 6 end "
          "return _G.SAVED_GET(g, k) end; PR.ForgetCheckGrades()" % C)
low = {i: c.eval("PR.CheckGrade(%r, %r)" % (C, i)) for i in ("buffFood", "healthPotions", "manaPotions", "talents")}
waits = {i: c.eval("PR.CheckWaits(%r, %r)" % (C, i)) for i in ("buffFood", "healthPotions", "manaPotions", "talents",
                                                                 "drinks", "bags")}
tl = phrase_tip(C)
dl = w.details(LEAD)
# Born ready needs every row to count (Holger's pick, 7 Dec 2026): with every graded check green, the rows that don't
# count yet hold the score at 99
c.execute("_G.SAVED_CG6 = PR.CheckGrade; PR.CheckGrade = function(g, id) local r = _G.SAVED_CG6(g, id) "
          "if r == false then return false end return 'good' end; "
          "_G.SAVED_LOOK6 = PR.Look; PR.Look = function() return 'installed' end")
low_score = score(C)
c.execute("PR.CheckGrade, PR.Look = _G.SAVED_CG6, _G.SAVED_LOOK6")
c.execute("PR.Get = _G.SAVED_GET; PR.ForgetCheckGrades()")
check(waits == {"buffFood": True, "healthPotions": True, "manaPotions": True, "talents": True, "drinks": False,
                "bags": False}, "level 6: buff food, potions and talents don't count yet, drinks and bags do: %r" % waits)
check(low_score == 99, "level 6: every graded row green, the rows not counted yet hold the score at 99 (%r)" % low_score)
check(low["buffFood"] is False and low["healthPotions"] is False and low["manaPotions"] is False
      and low["talents"] is False,
      "level 6: no grade for buff food, potions and talents: %r" % low)
check(dl["bars"]["Consumables/Buff food"][2] == NEUTRAL_RGB and dl["bars"]["Consumables/Healing potions"][2] == NEUTRAL_RGB,
      "level 6: Buff food and Healing potions grey in the panel: %r" % {k: v for k, v in dl["bars"].items()
                                                                       if k.startswith("Consumables/")})
check(not any(l.startswith(("Buff food", "Healing potions", "Mana potions")) for l in tl),
      "level 6: the tooltip lists no buff food and no potions: %r" % tl)

# 9. Pawn upgrades have no row: Fit's line names their slots as Equip (Holger, 9 Dec 2026), after the slots to fill
c.execute("_G.SAVED_ROW = PR.Row; PR.Row = function(g, item) if g == %r and item == 'pawn' then "
          "return { known = true, pawn = true, slots = { [7] = true, [16] = true }, percent = {} } end "
          "return _G.SAVED_ROW(g, item) end; PR.ForgetCheckGrades()" % C)
pv = list(c.eval("PR.ReadinessTipValue(%r, { key = 'pawn', check = PR.Check('pawn'), grade = 'warn' })" % C).values())
c.execute("PR.Row = _G.SAVED_ROW; PR.ForgetCheckGrades()")
check(pv == ["Fill Finger 1, Finger 2, Back,", "Off Hand. Equip Legs, Main Hand."],
      "pawn: Fit's value names the slots with an upgrade as Equip, after Fill, three slots a line: %r" % pv)

# 10. Red means not ready, and not ready means red (Holger, 7 Dec 2026: "red means not ready, and not ready has to mean
# red"; "combine red and not ready at the rules layer, so that they don't drift apart again"). With AllSet's own rules,
# for every player the details panel shows: a value drawn red anywhere on the panel (a bar, a text, a paper doll bar;
# not the phrase, coloured by its score since 11 Dec 2026) exactly when the player is Not ready, and then the badge is the red Not ready one. The fixtures carry
# little, so everyone starts with red values; the leader then switches Borin's reasons off one by one until he has none
RED_BAR, RED_TEXT = BAR_RGB["bad"], TEXT_RGB["bad"]
_pr = details_party()                                # Arin (you, AllSet's own rules), Borin, Cira
_pr[2]["unspent"] = 2
wr = World(_pr)
for n_ in wr.clients:
    wr.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
wr.run(4); wr.check(LEAD); wr.run(5)
gr, cr = wr.g(LEAD), wr.clients[LEAD]


def red_or_not(who):
    """Whether the panel draws a red value for this player, whether they are Not ready, and the check's verdict"""
    guid = wr.guid(who)
    gr.PR.ShowDetailsPanel(guid); gr.NOW = wr.now; gr.PR.RefreshDetailsPanel()
    d = wr.details(LEAD)
    # a bar shows red only when it has a red fill, or is empty and its dark shade is red's (Holger's screenshot, 7 Dec
    # 2026: Plain food "0 left" red in the hover, an empty black bar on the panel)
    dark_red = tuple(round(v * 0.45, 2) for v in RED_BAR)
    reds = [k for k, v in d["bars"].items() if tuple(round(x, 2) for x in v[2]) == RED_BAR and v[0] > 0]
    reds += [k for k, v in d["empties"].items() if tuple(round(x, 2) for x in v) == dark_red]
    reds += [k for k, v in d["textColors"].items() if v and tuple(round(x, 2) for x in v) == RED_TEXT]
    reds += ["doll %d" % s for s, x in d["doll"].items()
             if tuple(round(v, 2) for v in (x.get("barColor") or ())) == RED_BAR]
    # an empty slot to fill: no fill, the whole bar in a dark shade of red (0.45 of it, TreePanel.lua)
    reds += ["doll %d empty" % s for s, x in d["doll"].items()
             if x.get("dark") and tuple(round(v, 2) for v in x["dark"][0]) == dark_red]
    phrase_red = "|cffff4d4d" in (d["sub3"] or "")
    notready = gr.PR.NotReady(guid)
    look = gr.PR.Look(guid) if who != LEAD else ("notready" if notready else "installed")
    violations = [v.rule for v in gr.PR.Violations(guid).values() if v.rule != "has-allset"]
    # a red phrase always names its reasons (Holger's screenshot, 7 Dec 2026: "Ready-adjacent" in red with no reason
    # in the hover): the hover's "Not ready because of" with a line for each, exactly when the player is Not ready
    hv_ = gr.AllSetDetailsPanel.sub3Hover
    cr.execute("GameTooltip.lines, GameTooltip.colors = {}, {}")
    hv_.sc.OnEnter(hv_)
    tip_ = [str(x) for x in gr.GameTooltip.lines.values()]
    hv_.sc.OnLeave(hv_); gr.GameTooltip.Hide(gr.GameTooltip)
    named = tip_[4:tip_.index(" ", 4)] if "Fix these" in tip_ and " " in tip_[4:] else []
    # the phrase is the exception (Holger's pick C, 11 Dec 2026): red exactly when its score is below 50, Not ready or not
    sc_ = gr.PR.Readiness(guid)
    phrase_ok = phrase_red == (sc_ is not None and gr.PR.ReadinessGradeFor(sc_) == "bad")
    ok = bool(reds) == notready == bool(violations) == bool(named) and (look == "notready") == notready and phrase_ok
    if ok and who != LEAD:
        gr.TICK()
        ok = gr.BADGE_OF(guid) == "installed"        # the badge says only "has AllSet" (8 Dec 2026), ready or not
    return ok, reds, notready, violations


for who in ("Arin Lightbringer", "Borin Stonehand", "Cira Moonwhisper"):
    ok, reds, notready, violations = red_or_not(who)
    check(ok, "red means not ready: %s: red values %r, Not ready %r, reasons %r" % (who, reds, notready, violations))
B_ = wr.guid("Borin Stonehand")
gr.PR.ShowDetailsPanel(B_)
_db = wr.details(LEAD)
check(sorted(k for k, v in _db["empties"].items() if tuple(round(x, 2) for x in v) == tuple(round(x * 0.45, 2) for x in RED_BAR))
      == ["Consumables/Buff food", "Consumables/Healing potions"]
      and _db["bars"]["Consumables/Buff food"][0] == 0,
      "red means not ready: an empty red bar (0 left) is drawn in a dark shade of red, not black: %r" % _db["empties"])
# The new reasons as violations: the value and the limit it breaks
_vb = [(v.rule, v.label, v.count, v.min) for v in gr.PR.Violations(B_).values() if v.rule != "items"]
check(_vb == [("buff-food", "Buff food", 0, 5), ("healing-potions", "Healing potions", 0, 1)]
      and gr.PR.Violation(B_, "items") is not None,
      "red means not ready: each red value is a violation with its limit, the empty slots one too: %r" % _vb)
# The hover names every reason too (Holger's pick B, 7 Dec 2026), those that count nothing in the score as well: the
# paper doll's empty slots as "Equipment", under "Not ready because of" with the others
hv = gr.AllSetDetailsPanel.sub3Hover
gr.PR.ShowDetailsPanel(B_); gr.NOW = wr.now; gr.PR.RefreshDetailsPanel()
cr.execute("GameTooltip.lines, GameTooltip.colors = {}, {}")
hv.sc.OnEnter(hv)
btip = [str(x) for x in gr.GameTooltip.lines.values()]
hv.sc.OnLeave(hv)
gr.GameTooltip.Hide(gr.GameTooltip)
at = btip.index("Fix these") if "Fix these" in btip else -1
check(at == 3 and btip[at + 1:at + 5] == ["Consumables", "    Buff food  0 left", "    Healing potions  0 left",
                                          "Equipment Fit  Fill Finger 1, Finger 2, Back."],
      "red means not ready: the hover names Borin's reasons, the empty slots to fill under Equipment Fit: %r" % btip)
# One reason after the other switched off: each one's red goes orange with it, and with the last he is ready, no red
steps = []
for rule in [v.rule for v in gr.PR.Violations(B_).values() if v.rule != "has-allset"]:
    gr.PR.SetRuleEnabled(rule, False)
    ok, reds, notready, violations = red_or_not("Borin Stonehand")
    steps.append((rule, ok, len(reds), notready))
check(all(ok for _, ok, _, _ in steps) and steps and steps[-1][2:] == (0, False),
      "red means not ready: Borin's reasons switched off one by one, red and Not ready go together: %r" % steps)
# Every check that can turn red has its rule (Rules.lua's list is the one map), and a judge made to say "bad" for
# Pawn upgrades, which have no rule, is orange
rules_of = {r.grade: r.name for r in gr.PR.DEFAULT_RULES.values() if r.grade}
check(set(rules_of) == {ch.id for ch in gr.PR.CHECKS.values()} - {"pawn"},
      "red means not ready: every check but Pawn upgrades has a rule: %r" % rules_of)
cr.execute("_G.SAVED_PAWN = PR.Check('pawn').judge; PR.Check('pawn').judge = function() return 'bad' end; "
           "PR.ForgetCheckGrades()")
check(cr.eval("PR.CheckGrade(%r, 'pawn')" % B_) == "warn", "red means not ready: a check without a rule is never red")
cr.execute("PR.Check('pawn').judge = _G.SAVED_PAWN; PR.ForgetCheckGrades()")

# 12. Yellow item bars (Holger, 7 Dec 2026: "look at the equipment! its by far not green! how could it be 100%"):
# an item whose bar is yellow makes the Equipment check orange, and the hover names it. Since 9 Dec 2026 the bars are
# Fit's: a chest at 40% durability is Durability's (orange, "Repair All Items  40%"), its Fit bar stays green
wy = World(talent_party())
gy = wy.g(LEAD)
gy.SlashCmdList.ALLSET("")
wy.deliver()
wy.run(5)
cy, gby, By = wy.clients[LEAD], wy.g("Borin Stonehand"), wy.guid("Borin Stonehand")
check([cy.eval("PR.Grade('problems', %d, %d)" % a) for a in ((0, 0), (0, 2), (1, 0), (1, 3))]
      == ["good", "warn", "bad", "bad"], "items: no problem good, yellow items orange, red items or empty slots red")
for v_ in gby.DURABILITY.values():
    if v_:
        v_[1] = v_[2]
wy.now += 200
wy.run(0)
wy.fire("Borin Stonehand", "UPDATE_INVENTORY_DURABILITY")
wy.run(5)
check(cy.eval("PR.WearTotals(%r).warns" % By) == 0, "items: every item repaired: none yellow")
gby.DURABILITY[5][1] = int(gby.DURABILITY[5][2] * 0.4)
wy.now += 200
wy.run(0)
wy.fire("Borin Stonehand", "UPDATE_INVENTORY_DURABILITY")
wy.run(5)
warn_slots = [(e.slot, e.fit) for e in cy.eval("PR.ProblemSlots(%r, 'warn')" % By).values() if e.fit]
tipv = list(cy.eval("PR.ReadinessTipValue(%r, { key = 'durability', check = PR.Check('durability'), grade = 'warn' }, "
                    "PR.READINESS_TIP.Model(%r))" % (By, By)).values())
check(cy.eval("PR.WearTotals(%r).warns" % By) == 0 and warn_slots == [] and cy.eval("PR.CheckGrade(%r, 'durability')" % By)
      == "warn" and tipv == ["40%"],
      "items: a chest at 40%% durability: no Fit bar yellow, Durability orange, \"40%%\" in the hover: %r %r"
      % (warn_slots, tipv))

# Holger's own characters on 201-alpha (7 Dec 2026), rebuilt from the character fingerprints their /allset-tests
# saved (tests/data/selftest-201-alpha-*.txt; the Rogue's and the Druid's
# names and GUIDs made up, Thorlas Verringtan's kept with Holger's OK of 6 Dec 2026): each draws what the game showed and gets the phrase the game showed,
# "Properly ready", for the reasons the rules give. A regression fixture: a change that moves one of these on purpose
# updates the expected values here.
FIXTURES = os.path.join(ROOT, "tests", "data")


def rebuilt(fixture, name):
    with open(os.path.join(FIXTURES, fixture), encoding="utf-8") as fh:
        text = fh.read()
    w = World([dict(name=LEAD, cls="WARRIOR", addon=True, role="TANK", level=22, map="Westfall"),
               character_member(text, name)])
    w.run(5)
    load_character(w, LEAD, text, name)
    w.open(LEAD, name)
    d = w.details(LEAD)
    P, g = w.g(LEAD).PR, w.guid(name)
    fails = sorted((f.key, f.grade) for f in P.ReadinessFails(g).values())
    return text, d["rows"], P.Readiness(g), P.ReadinessPhrase(g).text, fails, P.Look(g)


for fixture_, name_, rows_, score_, fails_ in [
    # Level 22 Paladin: Shield is a weapon skill but not a weapon, so 4 of the class's 7 weapons (the self test's words);
    # 7 trainer spells left at a visit at this level: white, none new; 2 mana potions and items aging: orange
    ("selftest-201-alpha-paladin.txt", "Thorlas Verringtan",
     {"Talents/Weapon skills": "4 / 7", "Talents/Spells to learn": "7", "Consumables/Mana potions": "2 left",
      "Consumables/Drinks": "10 left", "Equipment/Durability": "100%", "Equipment/Fit": "89%",
      "Bags/Bags": "26 / 54 free"},
     93, [("items", "warn"), ("manaPotions", "warn")]),
    # Level 6 Rogue: no trainer visit seen (unknown), no food at all (buff food and potions count from level 10, a
    # Rogue has no mana): the score held below 100 by the unknown row, never Born ready
    ("selftest-201-alpha-rogue.txt", "Mara Lowhill",
     {"Talents/Spells to learn": "No trainer visit seen", "Talents/Weapon skills": "3 / 9",
      "Consumables/Buff food": "0 left", "Talents/Unspent talent points": "None before level 10"},
     96, [("items", "warn")]),
    # Level 8 Druid: 6 drinks (orange below 10), the visit at level 6 listed no spell for a later level
    ("selftest-201-alpha-druid.txt", "Elan Fernsap",
     {"Talents/Spells to learn": "None", "Talents/Weapon skills": "2 / 5", "Consumables/Drinks": "6 left",
      "Consumables/Rebirth seeds": "No spell uses it yet"},
     90, [("drinks", "warn"), ("items", "warn")]),
]:
    text_, rows, score, phrase, fails, look = rebuilt(fixture_, name_)
    check_eq({k: rows.get(k) for k in rows_}, rows_, "Holger's %s, rebuilt: the details panel's rows" % name_)
    check(score == score_ and phrase == "Properly ready" and fails == fails_ and look == "installed"
          and '"Properly ready" on the panel header' in text_,
          "Holger's %s, rebuilt: %r, %r as in game, for these checks: %r" % (name_, score, phrase, fails))

# ---------------------------------------------------------------------------------------------------------------------
# Durability and Fit apart (Holger, 9 Dec 2026, refine/condition-and-fit), on the drawn panel, its hover and the rules:
# Lia, a level 30 Warrior in gear she just bought (every item requires level 30: Fit green), dies six times
# ---------------------------------------------------------------------------------------------------------------------
GEAR = [1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18]
DURABLE = [1, 3, 5, 6, 7, 8, 9, 10, 16, 17, 18]
LIA = "Lia Brightforge"
wd = World([dict(name=LIA, cls="WARRIOR", addon=True, role="TANK", level=30, map="Westfall", new_rules=True,
                 equipped={s: 30 for s in GEAR}, req={50000 + s: 30 for s in GEAR},
                 durability={s: [100, 100] for s in DURABLE},
                 contents={0: {1: [3220, 20], 2: [929, 5]}})])   # buff food and Healing Potions: nothing else red
for n_ in wd.clients:
    wd.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
wd.run(4); wd.check(LIA); wd.run(5)
gd, cd_ = wd.g(LIA), wd.clients[LIA]
LG = wd.guid(LIA)


def lia(dur=None, req=None):
    """Her gear's durability (every item the same) and the levels some items require; the panel, its hover, her rules"""
    if dur is not None:
        gd.DURABILITY = cd_.table_from({s: cd_.table_from([dur, 100]) for s in DURABLE})
        wd.fire(LIA, "UPDATE_INVENTORY_DURABILITY")
    if req is not None:
        reqs = {50000 + s: 30 for s in GEAR}
        reqs.update(req)
        gd.REQ_LEVEL = cd_.table_from(reqs)
        gd.PR.Put(LG, "game.items", None, "local")
        wd.fire(LIA, "PLAYER_EQUIPMENT_CHANGED", 6)
    wd.run(3)
    gd.PR.ShowDetailsPanel(LG); gd.NOW = wd.now; gd.PR.RefreshDetailsPanel()
    d = wd.details(LIA)
    hv_ = gd.AllSetDetailsPanel.sub3Hover
    cd_.execute("GameTooltip.lines, GameTooltip.colors = {}, {}")
    hv_.sc.OnEnter(hv_)
    tip_ = [str(x) for x in gd.GameTooltip.lines.values()]
    hv_.sc.OnLeave(hv_); gd.GameTooltip.Hide(gd.GameTooltip)
    rules = sorted(v.rule for v in gd.PR.Violations(LG).values() if v.rule != "has-allset")
    hammers = {s: x["hammer"] for s, x in d["doll"].items() if x.get("hammer")}
    return d, tip_, rules, hammers


def under(tip_, heading):
    """The lines of a hover's section, up to the next blank line"""
    if heading not in tip_:
        return []
    i = tip_.index(heading) + 1
    return tip_[i:tip_.index(" ", i)] if " " in tip_[i:] else tip_[i:]


ORANGE_BAR, ORANGE_TEXT = BAR_RGB["warn"], TEXT_RGB["warn"]
d0, t0, r0, h0 = lia()
check(d0["rows"]["Equipment/Durability"] == "100%" and d0["rows"]["Equipment/Fit"] == "100%" and not h0
      and not any(l.strip().startswith(("Repair", "Equipment", "Fit")) for l in t0),
      "durability and fit: Lia in new gear: Durability 100%%, Fit 100%%, no hammer, nothing in the hover: %r"
      % (((d0["rows"].get("Equipment/Durability"), d0["rows"].get("Equipment/Fit")), h0, t0),))
# six deaths, 10% each: 40%, orange; Fit stays green; "Repair All Items  40%" under Improve these; no reason
d1, t1, r1, h1 = lia(dur=40)
check(d1["rows"]["Equipment/Durability"] == "40%"
      and tuple(round(x, 2) for x in d1["bars"]["Equipment/Durability"][2]) == ORANGE_BAR
      and d1["rows"]["Equipment/Fit"] == "100%" and "Repair All Items  40%" in under(t1, "Improve these")
      and "Fix these" not in t1 and r1 == [] and set(h1) == set(DURABLE)
      and all(tuple(round(v, 2) for v in c) == ORANGE_TEXT for c in h1.values()),
      "durability and fit: died six times: Durability 40%% orange, Fit green, Repair All Items under Improve these, "
      "an orange hammer on every item that wears, ready: %r" % ((d1["rows"].get("Equipment/Durability"), t1, r1, h1),))
# below the minimum (30%): red, Not ready, the line under Fix these, red hammers
d2, t2, r2, h2 = lia(dur=25)
check(d2["rows"]["Equipment/Durability"] == "25%" and "Repair All Items  25%" in under(t2, "Fix these")
      and r2 == ["durability"] and gd.PR.NotReady(LG) and d2["rows"]["Equipment/Fit"] == "100%"
      and all(tuple(round(v, 2) for v in c) == TEXT_RGB["bad"] for c in h2.values()),
      "durability and fit: below 30%%: Durability red, Not ready by durability alone, Repair All Items under Fix these, "
      "red hammers: %r" % ((d2["rows"].get("Equipment/Durability"), t2, r2),))
# repaired: ready, no hammer, no line
d3, t3, r3, h3 = lia(dur=100)
check(d3["rows"]["Equipment/Durability"] == "100%" and not h3 and r3 == [] and not gd.PR.NotReady(LG)
      and not any("Repair" in l for l in t3),
      "durability and fit: repaired: ready, no hammer, no line: %r" % ((t3, r3, h3),))
# repaired, but legs and waist 12 levels behind: their doll bars red, Not ready by the items check (and Fit if the
# total falls below 30%) only, Durability green, the hover names them: "Replace Waist, Legs."
d4, t4, r4, h4 = lia(req={50006: 18, 50007: 18})
reds4 = sorted(s for s, x in d4["doll"].items() if tuple(round(v, 2) for v in (x.get("barColor") or ())) == BAR_RGB["bad"])
check(reds4 == [6, 7] and "items" in r4 and set(r4) <= {"items", "fit"} and gd.PR.NotReady(LG)
      and d4["rows"]["Equipment/Durability"] == "100%" and not h4
      and any("Replace Waist, Legs." in l for l in under(t4, "Fix these")),
      "durability and fit: legs and waist 12 levels behind: their Fit red, Not ready by Fit's checks only, Durability "
      "green, the hover says Replace Waist, Legs.: %r" % ((reds4, r4, d4["rows"].get("Equipment/Durability"), t4),))
