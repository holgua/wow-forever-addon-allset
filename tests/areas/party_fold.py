"""The party panel's categories that fold (PartyPanel.lua; Holger, 13 Dec 2026, refine/party-collapse/brief.md in the
project files, mockup round 4): a click on a category's name folds it into one row on its line, lamps for Basics,
Consumables and Equipment, one lamp for Quests (20 Dec 2026; three numbers until then); every hover the details panel's;
saved for every column; folding and opening move (Motion.lua)

Run alone: python tests/run_tests.py party_fold   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

# ---------------------------------------------------------------------------------------------------------------------
# Unit: PR.PartyQuestCounts on a party built by hand: in common, only theirs, missing; a turned-in quest (lately or long
# ago) is never missing (Holger: no); a quest the filter hides counts in none; a player not known has no numbers
# ---------------------------------------------------------------------------------------------------------------------
uw = World(party()[:2])
U = uw.g(LEAD).PR
L = uw.clients[LEAD]
T = L.table_from


def q(sections, done=None, level=10, hidden=None):
    return T({"sections": T(sections), "done": T(done or {}), "level": level, "hidden": hidden})


p_ = T({"known": T({"a": True, "b": True, "c": True}), "quests": T({
    1: q({"a": "open", "b": "ready"}, level=12),                 # a and b: in common
    2: q({"a": "open"}, level=11),                               # only a's
    3: q({"b": "open"}, done={"a": True}, level=13),             # b's; a finished it long ago: not missing for a
    4: q({"c": "open", "a": "turnedIn"}, level=14),              # c's; a turned it in lately: not missing for a
    5: q({"c": "ready"}, level=9),                               # c's: missing for a and b
    6: q({"a": "open", "b": "open"}, level=8, hidden="grey"),    # in common, but hidden by the filter
    7: q({"b": "turnedIn"}, level=5),                            # nobody has it in their log: in no number
})})


def counts(guid):
    c = U.PartyQuestCounts(p_, guid)
    if c is None:
        return None
    return {k: list(c[k].values()) for k in ("common", "own", "missing")} | \
        {"hidden": {k: sorted(c.hidden[k].values()) for k in ("common", "own", "missing")}}


ca, cb, cc = counts("a"), counts("b"), counts("c")
check(ca == {"common": [1], "own": [2], "missing": [5], "hidden": {"common": [6], "own": [], "missing": []}},
      "quest counts: a has 1 in common with b, 2 alone; missing only 5 (3 finished long ago, 4 turned in lately), "
      "6 hidden by the filter: %r" % ca)
check(cb == {"common": [1], "own": [3], "missing": [5, 2, 4], "hidden": {"common": [6], "own": [], "missing": []}},
      "quest counts: b in common 1, alone 3, missing 5, 2 and 4 by level, 6 hidden: %r" % cb)
check(cc == {"common": [], "own": [5, 4], "missing": [2, 1, 3], "hidden": {"common": [], "own": [], "missing": [6]}},
      "quest counts: c alone on 5 and 4; missing 2, 1 and 3 by level; 7 (only turned in) in no number: %r" % cc)
check(counts("d") is None, "quest counts: a player who isn't known (offline, no AllSet, no list) has none")

# ---------------------------------------------------------------------------------------------------------------------
# Integration: a party of five (Dax without AllSet, Eli offline), the panel open
# ---------------------------------------------------------------------------------------------------------------------


def quest_world():
    p = party()
    p[0]["quests"] = [(135, 18, False), (153, 18, True), (103, 19, False), (9, 14, False)]
    p[1]["quests"] = [(135, 18, False), (103, 19, False), (9, 14, False)]
    p[2]["quests"] = [(65, 17, True), (135, 18, False), (153, 18, True), (103, 19, False), (9, 14, False)]
    return p


w = World(quest_world())
for n_ in w.clients:
    w.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
w.check(LEAD); w.settle(); w.run(70)
g = w.g(LEAD)
P, F = g.PR, g.AllSetPartyPanel
A, B, C, D, E = (w.guid(n) for n in (LEAD, BORIN, CIRA, DAX, ELI))
P.ShowPartyPanel()
play(w, LEAD, 6)


def land():
    play(w, LEAD, 2, step=1 / 30)


def band(id_):
    return next(b for b in F.bands.values() if b.id == id_)


def col(guid):
    return next(c for c in F.columns.values() if c.guid == guid)


def tip_lines():
    T_ = g.SHOWN_TIP()             # AllSet's own tooltip or the game's, whichever shows (the one hover, 13 Dec 2026)
    return [T_.lines[i] for i in range(1, len(T_.lines) + 1)]


def hover(c):
    g.HIDE_TIPS()
    c.sc.OnEnter(c)
    t = tip_lines() if g.TIP_SHOWN() else None
    c.sc.OnLeave(c)
    return t


def click(id_):
    b = band(id_)
    b.toggle.sc.OnClick(b.toggle, "LeftButton")


def alpha(o):
    v = o.alpha
    return 1 if v is None else v


cats = [b.id for b in F.bands.values() if b.cat]
check(cats == ["basics", "consumables", "quests", "equipment"] and band("basics").label.GetText(band("basics").label) == "Basics",
      "fold: four categories, Basics (new) over System, Talents and Bags, then Consumables, Quests, Equipment: %r" % cats)
check(saved(g, "partyFolded") is None and all(b.height > 0 for b in F.bands.values() if b.key and b.id != "noton"),
      "fold: every category open at first, nothing saved")

# the hovers of the open panel's cells, to compare with the lamps': the details panel's (Holger: "always the bigger
# hovers"), a narrow cell's too
bc = col(B)
open_tips = {k: hover(bc.src[k]) for k in ("AddOns", "Framerate", "Network", "Unspent talent points", "Weapon skills",
                                           "Bags", "Buff food", "Healing potions", "Durability", "Fit")}
check(open_tips["Framerate"] and open_tips["Framerate"][0].startswith("Framerate")
      and open_tips["Durability"] and open_tips["Durability"][0].startswith("Durability"),
      "hovers: a narrow cell shows the details panel's hover (Framerate: %r)" % open_tips["Framerate"])

# The headers (Holger's S6, 15 Dec 2026, section-headers/ in the project files): every header row 8 below the last row of
# the section above, 24 high, 4 under its rule while open: a block of 36; the rule on the row's foot from the keys' edge
# (10) to as far in from the right, fading in and out at both ends
heads_open = {i: band(i).frame.y for i in cats}
check(band("basics").height == 32 and all(band(i).height == 36 for i in cats[1:]),
      "headers: open, a block of 36 (8, the row 24, 4), Basics' 32 (4 under the inset's top, not glued to the header): %r" % [band(i).height for i in cats])
body_w = F.body.GetWidth(F.body)
ru = band("basics").rule
RC = F.fold.ruleColor
check(all(band(i).rule.point == "BOTTOMLEFT" and g.rawequal(band(i).rule.rel, band(i).row) and band(i).rule.relPoint == "BOTTOMLEFT"
          and band(i).rule.x == 10 and band(i).rule.y == 0 and band(i).rule.GetHeight(band(i).rule) == 1
          and band(i).rule.GetWidth(band(i).rule) == body_w - 20 for i in cats),
      "headers: each rule 1 high on its header row's foot, from x 10 to 10 in from the right (body %r)" % body_w)
e = ru.left.GetWidth(ru.left)
check(e == round((body_w - 20) * 0.18) and ru.right.GetWidth(ru.right) == e
      and ru.left.gradient[2].a == 0 and abs(ru.left.gradient[3].a - RC[4]) < 1e-6
      and abs(ru.right.gradient[2].a - RC[4]) < 1e-6 and ru.right.gradient[3].a == 0,
      "headers: the rule fades in over its first 18%% and out over its last 18%%, solid between (%r wide ends)" % e)

# Basics folds: its rows close, their keys and cells fade out and take no mouse, seven lamps on its line per player
click("basics")
land()
check(band("basics").frame.y == heads_open["basics"] and band("basics").row.y == -4,
      "headers: a header stays where it was when its section folds (Basics' 4 under the inset's top)")
check(dict(saved(g, "partyFolded").items()) == {"basics": True}, "fold: saved for every column (partyFolded)")
check(all(band(i).height == 0 for i in ("system", "talents", "bags")) and band("basics").height == 28,
      "fold: Basics folded, its three rows close, its header block 28 (4 above, the row, nothing below): %r"
      % [band(i).height for i in ("system", "talents", "bags")])
check(not any(band(i).label.shown for i in ("system", "talents", "bags")), "fold: its keys fade out, then hide")
check(not any(bc[k].shown or bc[k].IsMouseEnabled(bc[k]) for k in ("addons", "fps", "ms", "unspent", "spells", "weapons",
                                                                    "bags")),
      "fold: its cells fade out, hide and take no mouse")
check(band("consumables").frame.y == band("basics").frame.y - 28,
      "fold: the rows below glide up, Consumables' header 8 under Basics' rule")
check(band("basics").rule.shown and alpha(band("basics").rule) == 1,
      "fold: the category's rule stays (its lamps above it, on the header row)")
check(band("basics").arrow.right[1].shown and not band("basics").arrow.down[1].shown,
      "fold: the arrow points right while folded, down while open")


def lamps(c, cat):
    return [l for l in c.lit[cat].values()]


for guid, name in ((A, LEAD), (B, BORIN), (C, CIRA)):
    ls = lamps(col(guid), "basics")
    xs = [round(l.dx) for l in ls]
    ws = [round(l.w) for l in ls]
    check(len(ls) == 7 and all(l.shown and l.IsMouseEnabled(l) and round(l.h) == 16 for l in ls)
          and xs[0] == 0 and xs[-1] + ws[-1] == 160 and all(xs[k + 1] - (xs[k] + ws[k]) == 3 for k in range(6))
          and max(ws) - min(ws) <= 1 and ws == sorted(ws, reverse=True),
          "lamps: %s's seven lamps share the column's 160 units, 3 apart, whole units, the spare ones to the first, "
          "16 high: %r %r" % (name, xs, ws))
    # At 1.86 pixels a unit (Holger, 15 Dec 2026: the gaps between the lamps looked unequal) every gap is the same whole
# number of pixels, and the lamps' widths differ by at most one pixel
scaled = w.clients[LEAD].eval("""function()
    local pf, es = PixelUtil.GetPixelToUIUnitFactor, AllSetPartyPanel.GetEffectiveScale
    PixelUtil.GetPixelToUIUnitFactor = function() return 1 end
    AllSetPartyPanel.GetEffectiveScale = function() return 1.86 end
    local out = {}
    for i = 1, 7 do local x, w = AllSetPartyPanel.fold.Place(i, 7); out[i] = { x, w } end
    PixelUtil.GetPixelToUIUnitFactor, AllSetPartyPanel.GetEffectiveScale = pf, es
    return out
end""")()
sl = [(round(scaled[i][1] * 1.86), round(scaled[i][2] * 1.86)) for i in range(1, 8)]
gaps = {sl[k + 1][0] - (sl[k][0] + sl[k][1]) for k in range(6)}
check(len(gaps) == 1 and max(b for _, b in sl) - min(b for _, b in sl) <= 1 and sl[-1][0] + sl[-1][1] == round(160 * 1.86),
      "lamps: at 1.86 px a unit the seven gaps are one whole number of pixels: %r" % sl)
check([l.lamp for l in ls] == ["AddOns", "Framerate", "Network", "Unspent talent points", "Spells to learn",
                                    "Weapon skills", "Bags"], "lamps: %s's in the brief's order" % name)
check(not lamps(col(D), "basics") and not lamps(col(E), "basics"),
      "lamps: none in a column whose header says the player's state (Dax no AllSet, Eli offline)")
# Lit only when yellow or red (Holger, 15 Dec 2026, calm-party-rows L-A): a yellow or red lamp in its bar's colour, a
# green one unlit, the dimmed green of a green bar's track (24% of the green over the ground #0b0a09), no grade the
# no-grade bar's track (0.25, 0.24, 0.22)
grade_bar = {k: tuple(round(x, 3) for x in v.values()) for k, v in P.GRADE_BAR.items()}
GROUND = (0.043, 0.039, 0.035)
grade_bar["good"] = tuple(round(x * 0.24 + g_ * 0.76, 3) for x, g_ in zip(grade_bar["good"], GROUND))
NONE_LAMP = tuple(round(x * 0.68 + g_ * 0.32, 3) for x, g_ in zip((0.353, 0.333, 0.306), GROUND))
wrong = []
for l in lamps(bc, "basics"):
    want = grade_bar.get(l.grade) if l.grade else NONE_LAMP
    if (round(l.r, 3), round(l.g, 3), round(l.b, 3)) != want:
        wrong.append((l.lamp, l.grade, l.r, l.g, l.b))
check(not wrong and any(l.grade == "good" for l in lamps(bc, "basics")),
      "lamps: lit in their bar's colour only when yellow or red, a green one unlit, dark grey with no grade: %r" % wrong)
# the lamp's hover is the details panel's hover of its value, as the open cell showed it
bl = {l.lamp: l for l in lamps(bc, "basics")}
diff = {k: (hover(bl[k]), open_tips[k]) for k in ("AddOns", "Framerate", "Network", "Unspent talent points",
                                                  "Weapon skills", "Bags") if hover(bl[k]) != open_tips[k]}
check(not diff, "lamps: a lamp's hover is its value's, the details panel's: %r" % diff)
# a lamp's click is its cell's: Bags opens the bag window, Unspent talent points the talent window
bl["Bags"].sc.OnMouseUp(bl["Bags"], "LeftButton")
check(P.BagWindowShows(P.BAG_WINDOW_ALL, F, B), "lamps: a click on the Bags lamp opens the bag window, as the bar does")
bl["Bags"].sc.OnMouseUp(bl["Bags"], "LeftButton")

# Nothing dims (15 Dec 2026, calm-party-rows; "Highlight problems" went 20 Dec 2026): a green lamp is unlit, never dimmed
P.RefreshPartyPanel(); F.Refresh(); land()
greens = [l for l in lamps(bc, "basics") if l.grade == "good"]
check(greens and all(alpha(l) == 1 for l in lamps(bc, "basics")),
      "lamps: every lamp at full, a green one unlit instead")

# Consumables and Equipment: a lamp only where the open panel shows a value
click("consumables"); click("equipment"); land()
for guid, name in ((A, LEAD), (B, BORIN), (C, CIRA)):
    c_ = col(guid)
    want = [k for k in ("Buff food", "Drinks", "Healing potions", "Mana potions") if c_.src[k].painted] \
        + (["Others"] if len(list(c_.others.values())) > 0 else [])
    got = [l.lamp for l in lamps(c_, "consumables")]
    check(got == want, "lamps: %s's Consumables lamps are the values the open rows show: %r" % (name, got))
    check([l.lamp for l in lamps(c_, "equipment")] == ["Durability", "Fit"], "lamps: %s's Equipment two" % name)
check("Drinks" not in [l.lamp for l in lamps(bc, "consumables")] and "Others" not in [l.lamp for l in lamps(bc, "consumables")],
      "lamps: Borin (a Warrior, no mana, no reagent) has no Drinks, no Mana potions and no Others lamp")
check(not col(B).doll.shown and not any(s.IsMouseEnabled(s) for s in col(B).doll.slots.values()),
      "fold: Equipment folded, the paper doll fades out and its slots take no mouse")
el = {l.lamp: l for l in lamps(bc, "equipment")}
check(hover(el["Durability"]) == open_tips["Durability"] and hover(el["Fit"]) == open_tips["Fit"],
      "lamps: Durability's and Fit's hovers are the details panel's")

# Quests folds (Holger, 20 Dec 2026, folded Quests A): one lamp per known player across the column, filled like the
# quest log's bar (the ready quests green, the rest of the log grey, the free places dark), no words; its hover the
# details panel's Quest log hover with In common, Only theirs and Missing (PR.PartyQuestCounts); quest lines fade out
click("quests"); land()


def log_lamp(c):
    l = c.qlamp
    r = c.rows["Quest log"]
    return l, r


ql, qr = log_lamp(col(A))
check(ql.shown and ql.IsMouseEnabled(ql) and round(ql.dx) == 0 and round(ql.w) == 160 and round(ql.h) == 16
      and alpha(ql) == 1,
      "quests lamp: one lamp across Arin's column, 160 wide, 16 high, never dimmed")
check(abs(ql.readyShare - qr.part / qr.total) < 1e-6 and abs(ql.openShare - qr.tail / qr.total) < 1e-6
      and qr.part == 1 and qr.tail == 3 and ql.ready.shown and ql.open.shown
      and abs(ql.ready.w - 160 * qr.part / qr.total) < 0.5,
      "quests lamp: filled as the quest log's bar, Arin's 1 ready quest green, 3 more grey, the rest dark: %r %r %r"
      % (ql.readyShare, ql.openShare, (qr.part, qr.tail, qr.total)))
check(not any(qq.shown or qq.IsMouseEnabled(qq) for c_ in F.columns.values() for qq in c_.questLines["items"].values()),
      "fold: Quests folded, every quest line fades out and takes no mouse")
check(not col(D).qlamp.shown, "quests lamp: none for Dax (no AllSet)")
t_ = hover(col(B).qlamp)
t_ = t_ and [g.PR.PlainText(x) for x in t_]
check(t_ and t_[0].startswith("Quest log") and "Open" in t_ and "With the party" in t_
      and t_[t_.index("With the party") + 1:t_.index("With the party") + 4] == ["In common  3", "Only theirs  0",
                                                                                  "Missing  2"],
      "quests lamp hover: the details panel's Quest log hover, then With the party: in common 3, only theirs 0, "
      "missing 2: %r" % t_)
check(t_ and "Not counted: Dax (no AllSet), Eli (offline" in t_[-1],
      "quests lamp hover: who isn't counted in its footer: %r" % (t_ and t_[-1]))

# Opening again: everything back, the lamps fade out and take no mouse
for i in ("basics", "consumables", "quests", "equipment"):
    click(i)
land()
check(saved(g, "partyFolded") is None, "fold: every category open again, nothing saved")
check(all(bc[k].shown and bc[k].IsMouseEnabled(bc[k]) for k in ("addons", "fps", "bags"))
      and not any(l.shown or l.IsMouseEnabled(l) for l in bc.lamps.values())
      and not bc.qlamp.shown,
      "open: the cells back and taking the mouse, the lamps gone")
check(all(band(i).height > 0 for i in ("system", "talents", "bags", "food", "equip", "doll")),
      "open: every row back")

# Saved across a reload: the file read again with Quests folded, the panel opens with it folded
g.AllSetDB.window.partyFolded = w.clients[LEAD].table_from({"quests": True})
P.LoadSettings()
P.HidePartyPanel(); P.ShowPartyPanel(); play(w, LEAD, 3)
check(band("turnedIn").height == 0 and col(A).qlamp.shown and band("system").height > 0,
      "fold: after a reload the panel opens with Quests folded, as saved, the others open")
check(not F.filter.IsShown(F.filter) and alpha(F.filter) == 0, "fold: Quests folded: no filter funnel (Holger, 20 Dec 2026)")
click("quests"); land()
check(F.filter.IsShown(F.filter) and alpha(F.filter) == 1, "fold: Quests open again: the funnel is back")

# ---------------------------------------------------------------------------------------------------------------------
# Motion: folding grows each lamp out of its cell and the rows below glide up; a lamp's colour glides while folded
# ---------------------------------------------------------------------------------------------------------------------
F.Refresh(); land()
lamp = bc.lamps["Bags"]
cell_w = bc.bags.w
click("basics")
ws_, ys_ = [], []
for _ in range(60):
    play(w, LEAD, 1 / 60, step=1 / 60)
    ws_.append(lamp.w)
    ys_.append(band("consumables").frame.y)
check(abs(ws_[0] - cell_w) < cell_w and ws_[0] > ws_[-1] and all(b <= a + 1e-6 for a, b in zip(ws_, ws_[1:])),
      "motion: the Bags lamp shrinks out of its 160-wide cell into its lamp, never growing back: %r" % ws_[:5])
check(len(set(round(y) for y in ys_)) > 5 and all(b >= a - 1e-6 for a, b in zip(ys_, ys_[1:])),
      "motion: the rows below glide up, frame by frame")
land()
# Borin's bags fill to red while folded: the lamp's colour glides there
gb = w.g(BORIN)
before = (lamp.r, lamp.g, lamp.b)
gb.BAGS[0].free = 0
for k in range(1, 5):
    if gb.BAGS[k] is not None:
        gb.BAGS[k].free = 0
w.fire(BORIN, "BAG_UPDATE_DELAYED")
play(w, LEAD, 1)
mid = (lamp.r, lamp.g, lamp.b)
land()
after = (lamp.r, lamp.g, lamp.b)
check(lamp.grade != "good" and after != before,
      "motion: Borin's bags fill, his Bags lamp turns %s: %r -> %r" % (lamp.grade, before, after))
check(after != mid or mid != before, "motion: the colour moves (Motion.lua), it doesn't jump")
click("basics"); land()

# ---------------------------------------------------------------------------------------------------------------------
# The quest sections fold on their own (Holger, 23 Dec 2026, quest-sections-fold/ in the project files, variant A):
# Turned in folded at first, the others open; folded, a player's quests are a count whose hover lists them
# ---------------------------------------------------------------------------------------------------------------------
SECS = ("ready", "open", "noton", "turnedIn")


def press(id_):
    b = band(id_)
    b.part.sc.OnClick(b.part, "LeftButton")


def word(c, sec):
    st = c.status[sec]
    return st.text.GetText(st.text) if st.shown and alpha(st) > 0 else None


def drawn(c, sec):
    return [q_ for q_ in c.lines[sec].values() if q_.shown and alpha(q_) > 0]


def plain(lines):
    return [g.PR.PlainText(x) for x in lines or [] if x.strip()]


ac, cc_ = col(A), col(C)
check([band(i).label.GetText(band(i).label) for i in SECS] == ["Ready to turn in", "Open", "Not on", "Turned in"],
      "sections: named Ready to turn in, Open, Not on and Turned in")
check(saved(g, "questSections") is None and [F.fold.part[i] for i in SECS] == [False, False, False, True]
      and band("turnedIn").arrow.right[1].shown and band("open").arrow.down[1].shown and not band("open").arrow.right[1].shown,
      "sections: Turned in folded at first, the others open, nothing saved")
check(all(word(c, "turnedIn") == "None" and not c.status["turnedIn"].IsMouseEnabled(c.status["turnedIn"])
          and hover(c.status["turnedIn"]) is None for c in (ac, bc, cc_)),
      "sections: nothing turned in: None, which takes no mouse")

# Cira turns in 65 while Turned in is folded: her line fades out where it was, the count comes, no gold light
line = next(q_ for q_ in cc_.lines["ready"].values() if q_.quest == 65)
y0 = line.drawY
cl = w.clients[CIRA]
w.g(CIRA).QUESTS = cl.table_from([cl.table_from({"id": i, "level": l_, "ready": d}) for i, l_, d in
                                  ((135, 18, False), (153, 18, True), (103, 19, False), (9, 14, False))])
w.fire(CIRA, "QUEST_TURNED_IN", 65, 500, 0); w.fire(CIRA, "QUEST_REMOVED", 65)
seen = []
for _ in range(150):
    play(w, LEAD, 1 / 30, step=1 / 30)
    if line.shown:
        seen.append((round(line.drawY), alpha(line), bool(line.glow.shown)))
check(seen and {y for y, _, _ in seen} == {round(y0)} and seen[-1][1] < 0.5 and not any(l_ for _, _, l_ in seen) and not line.shown,
      "sections: a turn-in into the folded section fades out where it was, unlit: %r" % seen[-3:])
st = cc_.status["turnedIn"]
check(word(cc_, "turnedIn") == "1 quest" and st.IsMouseEnabled(st) and word(ac, "turnedIn") == "None",
      "sections: Cira's folded Turned in says 1 quest, Arin's None: %r" % word(cc_, "turnedIn"))
t_ = plain(hover(st))
check(t_ and t_[0] == "Turned in" and t_[1].startswith("[17] ") and t_[-1].endswith("ago") and not any("[" in x for x in t_[2:]),
      "sections: its hover lists the quest and when: %r" % t_)

# Opened: the line in its place, no count, saved; folded again as at first, nothing saved
press("turnedIn"); land()
on_ = drawn(cc_, "turnedIn")
check([q_.quest for q_ in on_] == [65] and word(cc_, "turnedIn") is None and hover(st) is None
      and on_[0].IsMouseEnabled(on_[0]) and abs(on_[0].drawY + band("turnedIn").frame.y - 6) < 1e-6,
      "sections: opened, Cira's turned in quest on the section's first line, no count")
check(dict((saved(g, "questSections") or {}).items()) == {"turnedIn": False}, "sections: Turned in open is saved")
press("turnedIn"); land()
check(saved(g, "questSections") is None and not drawn(cc_, "turnedIn") and word(cc_, "turnedIn") == "1 quest",
      "sections: folded again, nothing saved, the count back")

# Open folds: a line high for every column, the sections below up, counts by the lists, their hovers as the lines read
want = {c.guid: [g.PR.PlainText(q_.text.GetText(q_.text)) for q_ in c.lines["open"].values()] for c in (ac, bc, cc_)}
h0, y0 = band("open").height, band("noton").frame.y
keys0 = {i: band(i).label.x for i in SECS}


def film(what):
    both, past = [], []
    for _ in range(60):
        play(w, LEAD, 1 / 60, step=1 / 60)
        b = band("open")
        foot = -b.frame.y + b.frame.GetHeight(b.frame)
        for c in (ac, bc, cc_):
            if drawn(c, "open") and word(c, "open"):
                both.append(c.name)
            past += [(c.name, q_.quest) for q_ in drawn(c, "open") if q_.drawY + q_.h > foot + 1]
    check(not both and not past, "sections: %s, never a line and its count together, no line past the section's foot: %r %r"
          % (what, both[:3], past[:3]))


press("open"); film("folding"); land()
check(h0 > 24 and band("open").height == 24 and band("noton").frame.y == y0 + h0 - 24,
      "sections: Open folded is one line, 24 high, the rows below up by the rest: %r" % h0)
check(all(word(c, "open") == ("1 quest" if len(want[c.guid]) == 1 else "%d quests" % len(want[c.guid])) and not drawn(c, "open")
          and not any(q_.IsMouseEnabled(q_) for q_ in c.lines["open"].values()) for c in (ac, bc, cc_)),
      "sections: each player's count, no line shown or taking the mouse: %r" % [word(c, "open") for c in (ac, bc, cc_)])
check(all(plain(hover(c.status["open"])) == ["Open"] + want[c.guid] for c in (ac, bc, cc_)),
      "sections: a count's hover is its lines, under the section's name: %r" % hover(ac.status["open"]))
check(all(band(i).label.shown and band(i).label.x == keys0[i] for i in SECS), "sections: no name moves")
check(all(word(col(x), "open") is None and not col(x).status["open"].IsMouseEnabled(col(x).status["open"]) for x in (D, E)),
      "sections: no count for a player without AllSet or offline")

# Quests folded and opened again: each section as it was left; opened, filmed; read again from the file
click("quests"); land()
check(word(ac, "open") is None and not band("open").part.IsMouseEnabled(band("open").part) and not band("open").arrow.shown,
      "sections: Quests folded, no count, no arrow, no click on a section")
click("quests"); land()
check(word(ac, "open") and band("open").arrow.shown and band("open").part.IsMouseEnabled(band("open").part)
      and drawn(ac, "ready"), "sections: Quests open again, Open still folded, Ready to turn in open")
press("open"); film("opening"); land()
check(all([g.PR.PlainText(q_.text.GetText(q_.text)) for q_ in drawn(c, "open")] == want[c.guid] and word(c, "open") is None
          for c in (ac, bc, cc_)) and band("open").height == h0, "sections: opened, every line back in its place")
g.AllSetDB.window.questSections = w.clients[LEAD].table_from({"open": True, "ready": "yes", "bogus": True})
P.LoadSettings()
check(dict((saved(g, "questSections") or {}).items()) == {"open": True},
      "sections: after a reload as saved, a wrong value and an unknown name dropped")
P.HidePartyPanel(); P.ShowPartyPanel(); play(w, LEAD, 3)
check(word(ac, "open") and [F.fold.part[i] for i in SECS] == [False, True, False, True], "sections: the panel opens with them so")

# The menu: Expand all opens the sections too, Collapse all leaves them
F.view.sc.OnClick(F.view, "LeftButton")
F.viewMenu.expand.sc.OnClick(F.viewMenu.expand, "LeftButton"); land()
check(not any(F.fold.part[i] for i in SECS) and drawn(ac, "open") and drawn(cc_, "turnedIn"), "sections: Expand all opens every section")
F.view.sc.OnClick(F.view, "LeftButton")
F.viewMenu.collapse.sc.OnClick(F.viewMenu.collapse, "LeftButton"); land()
check(not any(F.fold.part[i] for i in SECS), "sections: Collapse all folds the categories, the sections stay open")
P.SetSetting("partyFolded", None); P.SetSetting("questSections", None); F.Refresh(); land()

# ---------------------------------------------------------------------------------------------------------------------
# The View menu (Holger, 13 Dec 2026, party-corner/ in the project files, variant D): a click on View opens it below the
# button; "Expand all" and "Collapse all" open or fold every category (the saved
# partyFolded, moving as a category's own click); the one that would change nothing is grey and does nothing; a click
# on a live command closes the menu (Holger, 22 Dec 2026), a grey one leaves it open; View again closes it too
# ---------------------------------------------------------------------------------------------------------------------
VM = F.viewMenu
check(not VM.IsShown(VM), "view: the menu starts closed")
F.view.sc.OnClick(F.view, "LeftButton")
check(VM.IsShown(VM), "view: a click on View opens its menu")
words = [VM.expand.label.GetText(VM.expand.label), VM.collapse.label.GetText(VM.collapse.label)]
check(words == ["Expand all", "Collapse all"], "view: its two lines %r" % words)

def grey(b):
    r = b.label.r                 # the mock's text colour (GetTextColor's red)
    return r is not None and abs(r - 1) > 0.01


def folded_all():
    s = P.Setting("partyFolded")
    return {k: bool(s and s[k]) for k in ("basics", "consumables", "quests", "equipment")}


# every category open: Expand all grey, Collapse all white
P.SetSetting("partyFolded", None); open_turned_in(w); F.Refresh(); land()
check(grey(VM.expand) and not grey(VM.collapse), "view: all open, Expand all is grey and Collapse all isn't")
VM.expand.sc.OnClick(VM.expand, "LeftButton"); land()
check(not any(folded_all().values()), "view: a click on the grey Expand all changes nothing")
check(VM.IsShown(VM), "view: a click on the grey Expand all leaves the menu open")
# Collapse all: every category folds (how it moves: movements_party.py)
VM.collapse.sc.OnClick(VM.collapse, "LeftButton"); land()
check(all(folded_all().values()), "view: Collapse all folds all four %r" % folded_all())
check(all(l.IsShown(l) for l in lamps(bc, "basics")) and all(l.IsShown(l) for l in lamps(bc, "equipment")),
      "view: folded, Borin's lamps show")
check(not VM.IsShown(VM), "view: a click on Collapse all closes the menu")
F.view.sc.OnClick(F.view, "LeftButton"); land()
check(VM.IsShown(VM) and grey(VM.collapse) and not grey(VM.expand),
      "view: opened again, all folded, Collapse all is grey and Expand all isn't")
# one category opened by its own arrow: both commands live again, while the menu is open
click("quests"); land()
check(not grey(VM.collapse) and not grey(VM.expand), "view: one category open, both commands white")
VM.expand.sc.OnClick(VM.expand, "LeftButton"); land()
check(not any(folded_all().values()), "view: Expand all opens all four %r" % folded_all())
check(not VM.IsShown(VM), "view: a click on Expand all closes the menu")
# View opens it again, View again closes it; closing the panel closes it
F.view.sc.OnClick(F.view, "LeftButton")
F.view.sc.OnClick(F.view, "LeftButton")
check(not VM.IsShown(VM), "view: a click on View again closes the menu")
F.view.sc.OnClick(F.view, "LeftButton")
P.HidePartyPanel()
F.sc.OnHide(F)                  # the game runs OnHide on a Hide; the mock only in the visual tests
check(not VM.IsShown(VM), "view: closing the panel closes the menu")
