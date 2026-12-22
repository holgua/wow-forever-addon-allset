"""Readiness: the score from what the panel's values cost (its math: power_pace.py), the eleven phrases, and where the phrase shows (the details panel's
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
# One place names them (Holger, 6 Dec 2026: "we will swap out one or the other phrase"), the pyramid, and with it
# ReadinessSpec.lua: no other Lua file has one
texts = [t for _, t, _ in phrases]
elsewhere = []
for path in glob.glob(os.path.join(ROOT, "*.lua")):
    if os.path.basename(path) in ("ReadinessSpec.lua", "Changelog.lua"):
        continue
    # the code, not its comments (they may quote a phrase as an example)
    src = "\n".join(line.split("--", 1)[0] for line in open(path, encoding="utf-8").read().splitlines())
    elsewhere += ["%s: %s" % (os.path.basename(path), t) for t in texts if '"%s' % t in src]
check(not elsewhere, "phrases: only ReadinessSpec.lua names them: %r" % elsewhere)

# 2. Before the check: no phrase for anyone but yourself (their badge is the hourglass)
g.SlashCmdList.ALLSET("")
B, C, D, E = (w.guid(n) for n in ("Borin Stonehand", "Cira Moonwhisper", "Dax Ironfoot", "Eli Dawnshade"))
score = lambda guid: c.eval("PR.Readiness(%r)" % guid)
check(score(B) is None, "readiness: checking: no score")
check(score(w.guid(LEAD)) is not None, "readiness: yourself: a score before any check")
w.deliver()
w.run(5)

# 3. The score (Holger, 22 Dec 2026): Power and the minutes stopped as the checks' costs give them (Checks.lua), put
# together and rounded; the math against the pyramid's own is power_pace.py's. Borin has AllSet and breaks no rule that
# is on; Cira breaks two (BugSack disabled, 2 unspent talent points); Dax (no AllSet) and Eli (offline): none
check(w.look(LEAD, "Borin Stonehand") == "installed" and 50 <= score(B) <= 99, "readiness: 50 to 99 (%r)" % score(B))
check(w.look(LEAD, "Cira Moonwhisper") == "broken" and 0 <= score(C) < score(B),
      "readiness: broken rules: a score too, below his (%r)" % score(C))
check(score(D) is None and score(E) is None, "readiness: no AllSet, offline: no score")


def score_with(power, minutes=0, waits=False):
    """Borin's score and its phrase's colour with these costs"""
    c.execute("_G.SAVED_CC = PR.CheckCosts; PR.CheckCosts = function() return %r, %r, %s end" % (power, minutes, str(waits).lower()))
    n, p = score(B), c.eval("PR.ReadinessPhrase(%r).grade" % B)
    c.execute("PR.CheckCosts = _G.SAVED_CC")
    return n, p


check(score_with(100) == (100, "good") and pf(100) == "Born ready", "score: nothing lost: 100, Born ready, green")
check(score_with(100, 0, True)[0] == 99, "score: nothing lost but one value unknown: 99, never 100")
check(score_with(99.7)[0] == score_with(100, 0.1)[0] == 99, "score: something lost, however little: 99, never 100")
check(score_with(0.2)[0] == 1 and score_with(0)[0] == 0, "score: never 0 while something is left")
half = score_with(100, g.PR.SPEC.runMinutes)[0]
check(score_with(50)[0] == 50 < half < 100, "score: Power counts whole, a run twice as long less: %r" % half)
for x in (100, 81, 79, 51, 49, 12):
    check(score_with(x)[1] == gf(score_with(x)[0]), "score: %r: the colour from the score, not the checks" % x)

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
              "local T = PR.HoverTip(); T.h, T.w = %d, %d" % (left, top, tip_h, tip_w))
    hov.sc.OnEnter(hov)
    pts = c.eval("(rawget(AllSetTooltip, 'point') or '') .. ' ' .. (rawget(AllSetTooltip, 'relPoint') or '')")
    hov.sc.OnLeave(hov)
    return hov.placed, pts


check(place(600, 600) == ("above", "BOTTOM TOP"), "readiness tooltip: room above: above the window %r" % (place(600, 600),))
check(place(850, 400) == ("right", "TOPLEFT TOPRIGHT"),
      "readiness tooltip: no room above: right of the window and its tabs %r" % (place(850, 400),))
check(place(850, 1250) == ("left", "TOPRIGHT TOPLEFT"),
      "readiness tooltip: no room above or right: left of the window %r" % (place(850, 1250),))
c.execute("AllSetDetailsPanel.GetRect = nil; AllSetTooltip.h, AllSetTooltip.w = nil, nil")


def phrase_tip(guid):
    g.PR.ShowDetailsPanel(guid)
    g.NOW = w.now
    g.PR.RefreshDetailsPanel()
    c.execute("CLEAR_TIPS()")
    hov.sc.OnEnter(hov)
    lines = [str(x) for x in g.SHOWN_TIP().lines.values()]
    hov.sc.OnLeave(hov)
    return lines


def fails(guid):
    f = g.PR.ReadinessFails(guid)
    return None if f is None else [(x.key, x.grade) for x in f.values()]


# Unit: the checks that aren't green, in the panel's order, each with its grade; greens left out
fc = fails(C)
check(fc and all(gr in ("warn", "bad") for _, gr in fc), "fails: Cira: only checks not green: %r" % fc)
check(fc[:2] == [("required", "warn"), ("talents", "bad")],
      "fails: in the panel's order, a missing add-on orange, unspent points red: %r" % fc)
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
have_, all_ = dc["rows"]["System/AddOns"].split("/")
# The unified hover (Holger, 13 Dec 2026): the score on the title's badge, the explanation in the footer. By category
# (Holger, 9 Dec 2026): Consumables a heading over its four rows, indented
check(TIP.reasons == "Fix these" and tc == [
          "%s  %d%%" % (phr, score(C)), " ", "Fix these", "Talent points  %s" % dc["rows"]["Talents/Unspent talent points"],
          "Consumables", "    Buff food  0 left", "    Drinks  0 left", "    Healing potions  0 left",
          "    Mana potions  0 left", " ", "Improve these", "Required AddOns  %d missing" % (int(all_) - int(have_)), " ", ABOUT],
      "tooltip: Cira: the phrase, the score, her red rows, Consumables over its four, then the orange ones, what it is: %r" % tc)
check(ABOUT == "How ready this player is for a dungeon run: 100% with nothing left to improve. "
               "What hurts a run more lowers it more.", "tooltip: the explanation, what Readiness is: %r" % ABOUT)
# Every line is a panel row with the same key (or the hover's label for it) and value, and every counted row the
# panel colours yellow or red is a line
LABEL_KEY = {"Required AddOns": "AddOns", "Talent points": "Unspent talent points", "Repair All Items": "Durability",
             "Equipment Fit": "Fit"}
fails_lines = [l.strip() for l in tc[1:-1] if "  " in l.strip()]
rows_c = {k.split("/", 1)[1]: v for k, v in dc["rows"].items()}
check(all(rows_c.get(LABEL_KEY.get(l.split("  ")[0], l.split("  ")[0])) == l.split("  ", 1)[1]
          for l in fails_lines if l.split("  ")[0] not in ("Required AddOns", "Equipment Fit")),
      "tooltip: each line is the panel's row, key and value: %r" % fails_lines)
# The explanation in the game's small font; the line gets its own font back once the tooltip is cleared or hidden
c.execute("CLEAR_TIPS()")
hov.sc.OnEnter(hov)
n_about = c.eval("SHOWN_TIP():NumLines()")
small = c.eval("TIP_LINE(%d):GetFontObject() == GameTooltipTextSmall" % n_about)
hov.sc.OnLeave(hov)
c.execute("if GameTooltip.sc.OnHide then GameTooltip.sc.OnHide(GameTooltip) end")
back = c.eval("TIP_LINE(%d):GetFontObject() == GameTooltipText" % n_about)
check(small and back, "tooltip: the explanation in the small font, the line back to the normal one after: %r %r"
      % (small, back))
red_rows = {x.key for x in g.PR.CHECKS.values() if x.key and c.eval("PR.CheckGrade(%r, %r)" % (C, x.id)) in ("warn", "bad")}
check(sorted(red_rows) == sorted(LABEL_KEY.get(l.split("  ")[0], l.split("  ")[0]) for l in fails_lines),
      "tooltip: lists exactly the checks that are red or orange: %r %r" % (red_rows, fails_lines))
# Borin with every check green: the score alone
c.execute("_G.SAVED_GRADE = PR.Grade; PR.Grade = function() return 'good' end")
tb = phrase_tip(B)
all_good = score(B)
c.execute("PR.Grade = _G.SAVED_GRADE")
check(tb == ["%s  %d%%" % (g.PR.ReadinessPhraseFor(all_good).text, all_good), " ", ABOUT],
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
# the rules read the checks, which need the grades (one judge, 7 Dec 2026): without them the badge says the state
check([l[1] for l in g.PR.BadgeTooltipLines(B).values()] == ["Has AllSet"]
      and [l[1] for l in g.PR.BadgeTooltipLines(C).values()] == ["Has AllSet"],
      "no grades: no check judges, the badge says the state: %r" % [l[1] for l in g.PR.BadgeTooltipLines(C).values()])
g.PR.ShowDetailsPanel(B)
g.PR.RefreshDetailsPanel()
check(w.details(LEAD)["sub2"] == "Westfall" and w.details(LEAD)["sub3"] == "",
      "no grades: the location alone, no third line")
g.PR.HideDetailsPanel()
c.execute("PR.Grade = _G.SAVED_GRADE")

# 6. The minimap button's hover is no longer the readiness hover (Holger, 12 Dec 2026): AllSet, the version, the two clicks
c.execute("PR.ShowTooltip(UIParent, 'ANCHOR_LEFT')")
mm = list(g.SHOWN_TIP().lines.values())
check(len(mm) == 4 and "Left-click" in mm[2] and "Right-click" in mm[3] and not any("Score" in l for l in mm),
      "minimap: the one hover, no readiness lines: %r" % mm)

# 6a. Integration (Holger's pick C, 11 Dec 2026): a score of 57, "Kind of ready", orange in all three places: the header,
# the phrase's hover (title and score) and the badge's line; "Fix these" keeps the red check's red
ME = w.guid(LEAD)
c.execute("_G.SAVED_CG6 = PR.CheckGrade; PR.CheckGrade = function(g, id) return id == 'talents' and 'bad' or 'good' end; "
          "_G.SAVED_CC6 = PR.CheckCosts; PR.CheckCosts = function() return 57, 0, false end")
ORANGE = tuple(g.PR.GRADE_TEXT.warn.values())
rgb = lambda i: tuple(round(x, 2) for x in g.SHOWN_TIP().colors[i].values())[:3]
check(score(ME) == 57 and g.PR.ReadinessPhrase(ME).text == "Kind of ready", "one red check: 57, Kind of ready")
g.PR.ShowDetailsPanel(ME)
g.NOW = w.now
g.PR.RefreshDetailsPanel()
check(w.details(LEAD)["sub3"] == "%sKind of ready|r" % hexc("warn"),
      "one red check: the header's phrase in orange: %r" % w.details(LEAD)["sub3"])
c.execute("CLEAR_TIPS()")
hov.sc.OnEnter(hov)
ht = [str(x) for x in g.SHOWN_TIP().lines.values()]
hc = [rgb(i) for i in range(1, len(ht) + 1)]
badge_ = tip_badge(g)
hov.sc.OnLeave(hov)
fix = ht.index("Fix these") if "Fix these" in ht else -1
check(ht[:1] == ["Kind of ready  57%"] and hc[0] == ORANGE and badge_ == ("57%", tuple(round(x, 2) for x in ORANGE))
      and fix > 0 and hc[fix] == (1, 0.82, 0) and hc[fix + 1] == tuple(g.PR.GRADE_TEXT.bad.values()),
      "one red check: the hover's title and score in orange, Fix these gold (a heading), its row in red: %r %r %r" % (ht, hc, badge_))
g.PR.HideDetailsPanel()
g.HIDE_TIPS()
bl = [(l[1], tuple(l[2].values())) for l in g.PR.BadgeTooltipLines(ME).values()]
check(bl == [("Kind of ready", ORANGE)], "one red check: the badge's line in orange: %r" % bl)
c.execute("PR.CheckGrade, PR.CheckCosts = _G.SAVED_CG6, _G.SAVED_CC6")

# 6b. The details panel's side tabs (Holger's pick A, 8 Dec 2026): under the player's name, their readiness hover as it
# is, the same lines as their panel's phrase; a player without a score, the badge's line; filled again when their
# state moves, while the panel shows someone else
g.PR.ShowDetailsPanel(B)
g.PR.RefreshDetailsPanel()
tab_of = lambda guid: [t for t in list(c.eval("AllSetDetailsPanel.tabs").values()) if t.shown and t.guid == guid][0]
g.HIDE_TIPS()
c.execute("PR.HoverTip():SetOwner(UIParent, 'ANCHOR_NONE'); PR.DetailsTooltip(PR.READINESS_TIP, %r)" % C)
cira_tip = list(g.AllSetTooltip.lines.values())
g.HIDE_TIPS()
tc_ = tab_of(C)
tc_.sc.OnEnter(tc_)
tab_tip = list(g.SHOWN_TIP().lines.values())
# one hover (13 Dec 2026): her name with the score on its badge, the phrase under it, then the phrase's hover below
# its header line
phr_c = g.PR.ReadinessPhrase(C).text
check(tab_tip == ["Cira Moonwhisper  %d%%" % score(C), phr_c] + cira_tip[1:] and len(cira_tip) > 3 and ABOUT in tab_tip
      and cira_tip[0] == "%s  %d%%" % (phr_c, score(C)),
      "side tab: Cira's name, then her readiness hover as her phrase shows it: %r vs %r" % (tab_tip, cira_tip))
cc = g.RAID_CLASS_COLORS["DRUID"]
check(c.eval("TIP_OWNER().guid") == C
      and tuple(round(x, 2) for x in list(g.SHOWN_TIP().doubles[1].values())[2:5]) == tuple(round(x, 2) for x in (cc.r, cc.g, cc.b)),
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
check(list(g.SHOWN_TIP().lines.values()) == ["Dax Ironfoot", " ", "No AllSet"],
      "side tab: no AllSet, no score: the name and the badge's line: %r" % list(g.SHOWN_TIP().lines.values()))
td_.sc.OnLeave(td_)
g.PR.HideDetailsPanel()

# 7. One judge (Holger's architecture decision, 7 Dec 2026): every check in Checks.lua is a panel row, and the
# panel colours that row with the check's grade, the one the phrase's tooltip and the rules read. Walked for every player
# with a panel: Borin, Cira and yourself.
BAR_RGB = {"good": (0.38, 0.56, 0.22), "warn": (0.68, 0.54, 0.15), "bad": (0.6, 0.17, 0.14)}
NEUTRAL_RGB = (0.353, 0.333, 0.306)    # a bar with no grade: warm grey (15 Dec 2026; gun metal before)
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
        if grade in (None, False) or (ch.id == "spells" and grade == "none"):       # spells: a grey bar with no grade
            continue
        seen_ids.add(ch.id)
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
# The rules break exactly when their check says so: Cira's two, her required add-ons (never red, Holger, 22 Dec 2026: a
# missing one is orange) and her red talents
viol = sorted(v.rule for v in (g.PR.Violations(C) or {}).values())
rule_checks = sorted(r.name for r in g.PR.DEFAULT_RULES.values() if r.grade and g.PR.RuleSettings(r.name).enabled is not False
                     and r.name != "weapon-poison"
                     and c.eval("PR.CheckGrade(%r, %r)" % (C, r.grade)) == ("warn" if r.grade == "required" else "bad"))
check(viol == rule_checks == ["required-addons", "unspent-talent-points"],
      "checks: Cira's broken rules are the rules whose check says so: %r %r" % (viol, rule_checks))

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
          "_G.SAVED_LOOK6 = PR.Look; PR.Look = function() return 'installed' end; "
          "_G.SAVED_CC6 = PR.CheckCosts; PR.CheckCosts = function(g) return 100, 0, (select(3, _G.SAVED_CC6(g))) end")
low_score = score(C)
c.execute("PR.CheckGrade, PR.Look, PR.CheckCosts = _G.SAVED_CG6, _G.SAVED_LOOK6, _G.SAVED_CC6")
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

# 9. Fit's line names what to do (Holger, 9 Dec 2026): the slots to fill, then the ones Pawn has a better item for
c.execute("_G.SAVED_ROW = PR.Row; PR.Row = function(g, item) if g == %r and item == 'pawn' then "
          "return { known = true, pawn = true, slots = { [7] = true, [16] = true }, percent = {} } end "
          "return _G.SAVED_ROW(g, item) end; PR.ForgetCheckGrades()" % C)
pv = list(c.eval("PR.ReadinessTipValue(%r, { key = 'fit', check = PR.Check('fit'), grade = 'warn' })" % C).values())
c.execute("PR.Row = _G.SAVED_ROW; PR.ForgetCheckGrades()")
check(pv == ["Fill Finger 1, Finger 2, Back,", "Off Hand. Equip Legs, Main Hand"],
      "pawn: Fit's value names the slots with an upgrade as Equip, after Fill, three slots a line: %r" % pv)
# Network's names its Max when the spikes make the colour worse than the average alone (Holger, 22 Dec 2026)
def net_line(avg, max_):
    """Network's line in Cira's hover; None without one"""
    c.execute("PR.PutRow(%r, 'network', 'n%d_%d', PR.DecodeNetwork(%r), nil, 'network')"
              % (C, avg, max_, g.PR.EncodePerf(30, avg, max_, 15)))
    return next((l.strip() for l in phrase_tip(C) if l.strip().startswith("Network")), None)


check([net_line(*x) for x in ((85, 90), (85, 290), (300, 310), (200, 200))]
      == [None, "Network  85 ms, max. 290 ms", "Network  300 ms", "Network  200 ms"],
      "tooltip: Network with its Max only when the spikes make the colour: %r"
      % [net_line(*x) for x in ((85, 90), (85, 290), (300, 310), (200, 200))])

# 10. A red row is something to fix, not a verdict (Holger, 22 Dec 2026: "Not ready" went, the badge and the phrase say
# only what the score says). With AllSet's own rules, for every player the details panel shows: the rows drawn red are
# the checks that are red, each named under Fix these, the orange ones under Improve these; the phrase's colour is the
# score's; the badge says "has AllSet" whatever is red. The fixtures carry little, so everyone has red values
RED_BAR, RED_TEXT = BAR_RGB["bad"], TEXT_RGB["bad"]
_pr = details_party()                                # Arin (you, AllSet's own rules), Borin, Cira
_pr[2]["unspent"] = 2
wr = World(_pr)
for n_ in wr.clients:
    wr.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
wr.run(4); wr.check(LEAD); wr.run(5)
gr, cr = wr.g(LEAD), wr.clients[LEAD]
LIT_RED_ = tuple(round(x * 0.62 + g_ * 0.38, 2) for x, g_ in zip(RED_BAR, (0.043, 0.039, 0.035)))
HOVER_KEYS = {"Talent points": "Unspent talent points", "Repair All Items": "Durability", "Equipment Fit": "Fit",
              "Required AddOns": "AddOns"}


def hover_of(guid):
    """The readiness hover's lines on the panel open now, and the keys under Fix these and Improve these"""
    hv_ = gr.AllSetDetailsPanel.sub3Hover
    cr.execute("CLEAR_TIPS()")
    hv_.sc.OnEnter(hv_)
    tip_ = [str(x) for x in gr.SHOWN_TIP().lines.values()]
    hv_.sc.OnLeave(hv_); gr.HIDE_TIPS()
    out, at = {"Fix these": set(), "Improve these": set()}, None
    for l in tip_[1:-1]:
        if l in out:
            at = out[l]
        elif at is not None and "  " in l.strip() and not l.startswith("   ") or l.startswith("    "):
            key = l.strip().split("  ")[0]
            at.add(HOVER_KEYS.get(key, key))
    return tip_, out["Fix these"], out["Improve these"]


def reds_of(who):
    """The rows the panel draws red for this player, the checks that are red, the hover's two groups, the phrase's
    colour against its score's, the badge"""
    guid = wr.guid(who)
    gr.PR.ShowDetailsPanel(guid); gr.NOW = wr.now; gr.PR.RefreshDetailsPanel()
    d = wr.details(LEAD)
    # a bar shows red only when it has a red fill, or is empty and its track is red's (Holger's screenshot, 7 Dec 2026)
    reds = {k for k, v in d["bars"].items() if tuple(round(x, 2) for x in v[2]) == RED_BAR and v[0] > 0}
    reds |= {k for k, v in d["empties"].items() if tuple(round(x, 2) for x in v) == LIT_RED_}
    reds |= {k for k, v in d["textColors"].items() if v and tuple(round(x, 2) for x in v) == RED_TEXT}
    by = {gr_: {cr.eval("PR.CheckKey(%r, PR.Check(%r))" % (guid, x.id)) for x in gr.PR.CHECKS.values()
                if cr.eval("PR.CheckGrade(%r, %r)" % (guid, x.id)) == gr_} for gr_ in ("bad", "warn")}
    tip_, fix_, improve_ = hover_of(guid)
    ok = ({k.split("/", 1)[1] for k in reds} == by["bad"] == fix_ and by["warn"] == improve_
          and ("|cffff4d4d" in (d["sub3"] or "")) == (gr.PR.ReadinessGradeFor(gr.PR.Readiness(guid)) == "bad"))
    if who != LEAD:
        gr.TICK()
        ok = ok and gr.BADGE_OF(guid) == "installed"
    return ok, sorted(reds), by, fix_, improve_, tip_


for who in ("Arin Lightbringer", "Borin Stonehand", "Cira Moonwhisper"):
    ok, *rest_ = reds_of(who)
    check(ok and rest_[0], "red rows: %s: drawn red, the red checks and the hover's Fix these are the same: %r" % (who, rest_))
B_ = wr.guid("Borin Stonehand")
gr.PR.ShowDetailsPanel(B_)
_db = wr.details(LEAD)
check(sorted(k for k, v in _db["empties"].items() if tuple(round(x, 2) for x in v) == LIT_RED_)
      == ["Consumables/Buff food", "Consumables/Healing potions"]
      and _db["bars"]["Consumables/Buff food"][0] == 0,
      "red rows: an empty red bar (0 left) shows its track, red and lit (62%%, 15 Dec 2026), not black: %r" % _db["empties"])
# As violations: the value and the limit it breaks (for a configuration page to come; nothing in the game shows them)
_vb = [(v.rule, v.label, v.count, v.min) for v in gr.PR.Violations(B_).values()]
check(_vb == [("buff-food", "Buff food", 0, 1), ("healing-potions", "Healing potions", 0, 1)],
      "red rows: each red value is a violation with its limit: %r" % _vb)
# A rule switched off names nothing any more; the row keeps its colour and its cost: how ready a player is doesn't hang
# on the leader's list
_sb = gr.PR.ReadinessExact(B_)
for rule in ("buff-food", "healing-potions"):
    gr.PR.SetRuleEnabled(rule, False)
ok, reds, *_ = reds_of("Borin Stonehand")
check(ok and len(reds) == 2 and list(gr.PR.Violations(B_).values()) == [] and gr.PR.ReadinessExact(B_) == _sb,
      "red rows: Borin's rules switched off: no violation, the rows still red, the score the same: %r" % reds)
# Every check has its rule (Rules.lua's list is the one map) but Spells to learn, which count in nothing
rules_of = {r.grade for r in gr.PR.DEFAULT_RULES.values() if r.grade}
check(rules_of == {ch.id for ch in gr.PR.CHECKS.values()} - {"spells"}, "rules: every check that costs something has a rule: %r" % rules_of)

# 12. What an orange Fit and an orange Durability say: a chest at 40% durability is Durability's (orange, "Repair All
# Items  40%"), Fit stays as it was (Holger, 9 Dec 2026)
wy = World(talent_party())
gy = wy.g(LEAD)
gy.SlashCmdList.ALLSET("")
wy.deliver()
wy.run(5)
cy, gby, By = wy.clients[LEAD], wy.g("Borin Stonehand"), wy.guid("Borin Stonehand")
for v_ in gby.DURABILITY.values():
    if v_:
        v_[1] = v_[2]
wy.now += 200
wy.run(0)
wy.fire("Borin Stonehand", "UPDATE_INVENTORY_DURABILITY")
wy.run(5)
fit_before = cy.eval("PR.WearTotals(%r).wear" % By)
gby.DURABILITY[5][1] = int(gby.DURABILITY[5][2] * 0.4)
wy.now += 200
wy.run(0)
wy.fire("Borin Stonehand", "UPDATE_INVENTORY_DURABILITY")
wy.run(5)
tipv = list(cy.eval("PR.ReadinessTipValue(%r, { key = 'durability', check = PR.Check('durability'), grade = 'warn' }, "
                    "PR.READINESS_TIP.Model(%r))" % (By, By)).values())
check(cy.eval("PR.WearTotals(%r).wear" % By) == fit_before and cy.eval("PR.CheckGrade(%r, 'durability')" % By) == "warn"
      and tipv == ["40%"], "durability: a chest at 40%%: Fit as before, Durability orange, \"40%%\" in the hover: %r" % tipv)

# Holger's own characters on 201-alpha (7 Dec 2026), rebuilt from the character fingerprints their /allset-tests
# saved (tests/data/selftest-201-alpha-*.txt; the Rogue's and the Druid's
# names and GUIDs made up, Thorlas Verringtan's kept with Holger's OK of 6 Dec 2026): each draws what the game showed and gets the phrase the game showed,
# "Properly ready", for the reasons the rules give. A regression fixture: a change that moves one of these on purpose
# updates the expected values here (22 Dec 2026, the pyramid: 93, 96 and 90 before; the phrase stayed; their Power and
# Readiness are the ones the model gave on the bench before it was built).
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
     {"Talents/Weapon skills": "4/7", "Talents/Spells to learn": "7", "Consumables/Mana potions": "2 left",
      "Consumables/Drinks": "10 left", "Equipment/Durability": "100%", "Equipment/Fit": "93%",
      "Bags/Bags": "26/54 free"},
     99, [("manaPotions", "warn")]),
    # Level 6 Rogue: no trainer visit seen (unknown), no food at all (buff food and potions count from level 10, a
    # Rogue has no mana): the score held below 100 by the unknown row, never Born ready
    ("selftest-201-alpha-rogue.txt", "Mara Lowhill",
     {"Talents/Spells to learn": "No trainer visit seen", "Talents/Weapon skills": "3/9",
      "Consumables/Buff food": "0 left", "Talents/Unspent talent points": "None before level 10"},
     98, []),
    # Level 8 Druid: 6 drinks (orange below 10), the visit at level 6 listed no spell for a later level
    ("selftest-201-alpha-druid.txt", "Elan Fernsap",
     {"Talents/Spells to learn": "None", "Talents/Weapon skills": "2/5", "Consumables/Drinks": "6 left",
      "Consumables/Rebirth seeds": "Seeds from level 20"},
     91, [("drinks", "warn")]),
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
    cd_.execute("CLEAR_TIPS()")
    hv_.sc.OnEnter(hv_)
    tip_ = [str(x) for x in gd.SHOWN_TIP().lines.values()]
    hv_.sc.OnLeave(hv_); gd.HIDE_TIPS()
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
      "an orange hammer on every item that wears, no rule broken: %r" % ((d1["rows"].get("Equipment/Durability"), t1, r1, h1),))
# below the minimum (30%): red, the line under Fix these, red hammers
d2, t2, r2, h2 = lia(dur=25)
check(d2["rows"]["Equipment/Durability"] == "25%" and "Repair All Items  25%" in under(t2, "Fix these")
      and r2 == ["durability"] and d2["rows"]["Equipment/Fit"] == "100%"
      and all(tuple(round(v, 2) for v in c) == TEXT_RGB["bad"] for c in h2.values()),
      "durability and fit: below 30%%: Durability red, the durability rule alone broken, Repair All Items under Fix these, "
      "red hammers: %r" % ((d2["rows"].get("Equipment/Durability"), t2, r2),))
# repaired: no hammer, no line
d3, t3, r3, h3 = lia(dur=100)
check(d3["rows"]["Equipment/Durability"] == "100%" and not h3 and r3 == []
      and not any("Repair" in l for l in t3),
      "durability and fit: repaired: no hammer, no line: %r" % ((t3, r3, h3),))
# repaired, but legs and waist 12 levels behind: their doll bars orange, red only while Fit is (Holger, 22 Dec 2026); two
# slots leave her Fit green, so the hover has no line for them ("leave the small things out"), yet they cost a little
bars_ = lambda d, grade: sorted(s for s, x in d["doll"].items() if tuple(round(v, 2) for v in (x.get("barColor") or ())) == BAR_RGB[grade])
d4, t4, r4, h4 = lia(req={50006: 18, 50007: 18})
check(bars_(d4, "warn") == [6, 7] and bars_(d4, "bad") == [] and r4 == [] and d4["rows"]["Equipment/Durability"] == "100%"
      and not h4 and gd.PR.CheckGrade(LG, "fit") == "good" and not any("Replace" in l for l in t4) and gd.PR.Power(LG) < 100,
      "durability and fit: legs and waist 12 levels behind: their bars orange, Fit green, no line, a little Power lost: %r"
      % ((bars_(d4, "warn"), r4, d4["rows"].get("Equipment/Fit"), t4, gd.PR.Power(LG)),))
# every item 12 levels behind: Fit red, the bars with it, the fit rule alone broken, the hover's Fix these names them
d5, t5, r5, h5 = lia(req={50000 + s: 18 for s in GEAR})
check(gd.PR.CheckGrade(LG, "fit") == "bad" and bars_(d5, "bad") == GEAR and r5 == ["fit"]
      and any("Replace" in l for l in under(t5, "Fix these")),
      "durability and fit: all gear 12 levels behind: Fit red, every bar red, the fit rule broken, the hover names them: %r"
      % ((d5["rows"].get("Equipment/Fit"), bars_(d5, "bad"), r5, t5),))
