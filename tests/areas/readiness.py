"""Readiness: the score from the panel's grades, the ten phrases, and where the phrase shows (the details panel's
header, the badge's line in the unit tooltip, the minimap button's tooltip)

Run alone: python tests/run_tests.py readiness   (the harness: tests/harness.py)
"""
import glob
import os

from harness import *  # noqa: F401,F403

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

# 1. Unit: the eleven phrases, best first, "Born ready" only at 100, then each band 10 wide, one table; no colour of
# their own (the colour comes from the checks, Holger, 7 Dec 2026)
w = World(talent_party())
w.require(LEAD, "BugSack")
c = w.clients[LEAD]
g = w.g(LEAD)
phrases = [(p.min, p.text, p.grade) for p in g.PR.READINESS_PHRASES.values()]
check(all(gr is None for _, _, gr in phrases), "phrases: no grade of their own")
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
for grades in ({"required": "bad"}, {"talents": "bad"}, {"bags": "bad"}, {"condition": "warn"},
               {"required": "bad", "condition": "bad", "talents": "warn"}, {"framerate": "warn", "pawn": "warn"}):
    want = expected(grades)
    got, colour = score_with(grades)
    check(got == want, "score: %r: %r (want %r)" % (grades, got, want))
    check(colour == ("bad" if "bad" in grades.values() else "warn"), "score: %r: the colour from the worst check: %r"
          % (grades, colour))
check(score_with({"required": "bad"})[0] == 57 and score_with({"condition": "warn"})[0] == 89
      and score_with({"bags": "bad"})[0] == 86, "score: weight 15 red keeps 57, weight 15 orange 89, weight 5 red 86")
# Every check red is far down the scale, never 0
allbad = score_with({k: "bad" for k in weights})[0]
check(1 <= allbad <= 5, "score: every check red: near 0, not 0 (%r)" % allbad)
# The badge's Not ready makes the phrase red even when no counted check is: the colour follows the badge
c.execute("_G.SAVED_LOOK1 = PR.Look; PR.Look = function() return 'notready' end")
nr = c.eval("PR.ReadinessPhrase(%r).grade" % B)
c.execute("PR.Look = _G.SAVED_LOOK1")
check(nr == "bad", "colour: Not ready on the badge: red (%r)" % nr)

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
n_more = len([l for l in tc if l.startswith("   ")])
check(TIP.reasons == "Fix these" and tc[:4] == [phr, "Score  %d%%" % score(C), " ", "Fix these"]
      and tc[4:6] == ["Required AddOns  %s" % dc["rows"]["System/AddOns"],
                      "Unspent talent points  %s" % dc["rows"]["Talents/Unspent talent points"]]
      and n_red == 2 and tc[6:8] == [" ", "Improve these"]
      and tc[-2:] == [" ", ABOUT] and len(tc) == 8 + len(fc) + n_more,
      "tooltip: Cira: the phrase, Score, her two reasons, then the rows to improve, as the panel's rows, what it is: %r" % tc)
check(ABOUT.startswith("How ready this player is for a dungeon run: 100% when every row in their details panel is green. "
                       "A red row makes them not ready."),
      "tooltip: the explanation says a red row makes the player not ready: %r" % ABOUT)
fails_lines = tc[4:6] + tc[8:-2]
equipment_line = [l for l in fails_lines if l.startswith("Equipment  ")]
# the paper doll's slots have no row of their own: the Equipment line names them, its value going on over the next line
fails_lines = [l for l in fails_lines if not l.startswith(("Equipment  ", "   "))]
check(equipment_line and "Finger 1 empty" in equipment_line[0],
      "tooltip: the paper doll's empty slots under Equipment: %r" % equipment_line)
# Every line is a panel row with the same key (or the hover's label for it) and value, and every counted row the
# panel colours yellow or red is a line
LABEL_KEY = {"Required AddOns": "AddOns", "Equipment Condition": "Condition"}
rows_c = {k.split("/", 1)[1]: v for k, v in dc["rows"].items()}
check(all(rows_c.get(LABEL_KEY.get(l.split("  ")[0], l.split("  ")[0])) == l.split("  ", 1)[1] for l in fails_lines),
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
counted = {x.id for x in g.PR.CHECKS.values() if x.weight > 0 and x.id != "items"}
red_rows = [x.key for x in g.PR.CHECKS.values() if x.id in counted and x.key
            and c.eval("PR.CheckGrade(%r, %r)" % (C, x.id)) in ("warn", "bad")]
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
check(lines == [(pc.text, (1, 0.3, 0.3))], "badge: Cira's line is her phrase in red: %r" % lines)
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

# 9. Pawn upgrades have no row: the tooltip names the slots with an arrow
c.execute("_G.SAVED_ROW = PR.Row; PR.Row = function(g, item) if g == %r and item == 'pawn' then "
          "return { known = true, pawn = true, slots = { [7] = true, [16] = true } } end return _G.SAVED_ROW(g, item) end"
          % C)
pv = c.eval("PR.ReadinessTipValue(%r, { key = 'pawn', check = PR.Check('pawn') })" % C)
c.execute("PR.Row = _G.SAVED_ROW")
check(pv == "%s, %s" % (c.eval("PR.SlotName(7)"), c.eval("PR.SlotName(16)")),
      "pawn: the tooltip's value is the slots with an upgrade: %r" % pv)

# 10. Red means not ready, and not ready means red (Holger, 7 Dec 2026: "red means not ready, and not ready has to mean
# red"; "combine red and not ready at the rules layer, so that they don't drift apart again"). With AllSet's own rules,
# for every player the details panel shows: a value drawn red anywhere on the panel (a bar, a text, a paper doll bar,
# the phrase) exactly when the player is Not ready, and then the badge is the red Not ready one. The fixtures carry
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
    ok = bool(reds) == notready == phrase_red == bool(violations) == bool(named) and (look == "notready") == notready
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
# The chat words for the new reasons: the value and the limit it breaks
line = gr.PR.NotReadyText(gr.PR.NotReadyInfo(B_))
check(line == "Buff food 0 (min. 5), Healing potions 0 (min. 1), Finger 1 empty, Finger 2 empty, "
      "Back empty", "red means not ready: the chat line names each red value with its limit: %r" % line)
wr.post(LEAD)
posted = [m for _, m, _ in wr.chat if "Borin" in m]
check(posted == ["AllSet: Borin Stonehand: restock Buff food (0, min. 5), restock Healing "
                 "potions (0, min. 1), fill Finger 1, Finger 2, Back."],
      "red means not ready: [Post to group] tells him what to do: %r" % posted)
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
check(at == 3 and btip[at + 1:at + 4] == ["Buff food  0 left", "Healing potions  0 left",
                                          "Equipment  Finger 1 empty, Finger 2 empty, Back empty"],
      "red means not ready: the hover names Borin's reasons, the empty slots as Equipment: %r" % btip)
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
# an item whose bar is yellow makes the Equipment check orange, and the hover names it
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
warn_slots = [(e.slot, e.condition) for e in cy.eval("PR.ProblemSlots(%r, 'warn')" % By).values() if e.condition]
red_slots = [e.slot for e in cy.eval("PR.ProblemSlots(%r)" % By).values() if e.condition]
tipv = cy.eval("PR.ReadinessTipValue(%r, { key = 'items', grade = 'warn' })" % By)
check(cy.eval("PR.WearTotals(%r).warns" % By) == 1 and warn_slots == [(5, 40)] and red_slots == []
      and "Chest 40%" in tipv,
      "items: a chest at 40%% durability is yellow: counted, named orange in the hover, not red: %r %r %r"
      % (warn_slots, red_slots, tipv))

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
      "Consumables/Drinks": "10 left", "Equipment/Condition": "89%", "Bags/Bags": "26 / 54 free"},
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
