"""The badges on the group frames: one per member, round, below the role icon; they take no mouse input, and say what
they mean in the game's own unit tooltip while the pointer is on them

Run alone: python tests/run_tests.py badges   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

MEDIA = "Interface\\AddOns\\AllSet\\Media\\"


def badge(w, viewer, member):
    g = w.g(viewer)
    g.NOW = w.now
    g.TICK()
    return g.BADGE_OF(w.guid(member))


def tip(w, viewer, member, on_badge=True):
    """The game's tooltip for the member's group frame, the pointer on the badge or beside it: its lines"""
    g = w.g(viewer)
    g.NOW = w.now
    g.TICK()
    ok = g.HOVER_FRAME(w.guid(member), on_badge)
    lines = list(g.GameTooltip.lines.values()) if ok else None
    g.MOUSE_OVER = None
    return lines


def tip_colors(w, viewer):
    g = w.g(viewer)
    return [tuple(round(x, 2) for x in c.values()) for c in g.GameTooltip.colors.values()]


# 1. A party after a check: a badge on every group frame, one icon per state
w = World(talent_party())
w.require(LEAD, "BugSack")
check(badge(w, LEAD, "Borin Stonehand") is None, "no badge before the first check")
w.g(LEAD).SlashCmdList.ALLSET("")          # query sent, answers not delivered yet
check(badge(w, LEAD, "Borin Stonehand") == "checking", "checking: the hourglass while the answer is on its way")
check(tip(w, LEAD, "Borin Stonehand") == ["Borin Stonehand", "Checking..."], "tooltip: checking")
w.deliver()
w.run(5)
check_all("every state has its badge",
          you=badge(w, LEAD, LEAD) == "installed",
          borin=badge(w, LEAD, "Borin Stonehand") == "installed",
          cira=badge(w, LEAD, "Cira Moonwhisper") == "notready",
          dax=badge(w, LEAD, "Dax Ironfoot") == "missing",
          eli=badge(w, LEAD, "Eli Dawnshade") == "offline")
g = w.g(LEAD)
check_all("each state its own icon",
          installed=g.BADGE_ICON(w.guid("Borin Stonehand")) == MEDIA + "AllSet",
          notready=g.BADGE_ICON(w.guid("Cira Moonwhisper")) == MEDIA + "NotReady",
          missing=g.BADGE_ICON(w.guid("Dax Ironfoot")) == MEDIA + "NoAllSet",
          offline=g.BADGE_ICON(w.guid("Eli Dawnshade")) == MEDIA + "Offline")
check(g.PR.BadgeCount() == 5, "5 badges, one per group frame (%d)" % g.PR.BadgeCount())
check(badge(w, "Borin Stonehand", "Dax Ironfoot") == "missing",
      "every player in the group has the badges, not only the one who checked")

# 2. It does nothing: no mouse, no clicks, no scripts; the group frame keeps every click and its hover
b = g.PR.BadgeFor(w.guid("Borin Stonehand"))
check_all("the badge takes no mouse input",
          frame=b.kind == "Frame",
          mouse_off=not b.IsMouseEnabled(b) and not b.mark.IsMouseEnabled(b.mark),
          no_scripts=not any(k in b.sc for k in ("OnClick", "OnEnter", "OnLeave", "OnMouseDown", "OnMouseUp")))

# 3. Where: right below the role icon, centred on it, as big as it
uf = b.parent
check_all("below the role icon, the same size",
          anchored=b.point == "TOP" and w.clients[LEAD].execute("return function(b) return b.rel == b.parent.roleIcon end")(b)
          and b.relPoint == "BOTTOM" and b.x == -1 and b.y == 5,
          size=b.w == 12 and b.h == 12,
          ring_fits=abs(b.mark.w * 1.55 - 12) < 0.01)

# 4. The tooltip: the game's own, AllSet's lines under it only while the pointer is on the badge
check(tip(w, LEAD, "Borin Stonehand", on_badge=False) == ["Borin Stonehand"],
      "pointer on the frame beside the badge: the game's tooltip alone")
# One line, the readiness phrase in its grade's colour, no name (Holger, 6 Dec 2026): Borin scores 87 (the scenarios
# switch the rules red values gained on 7 Dec 2026 off, so his empty food bars are orange, harness.NEW_RULES)
check(tip(w, LEAD, "Borin Stonehand") == ["Borin Stonehand", "As ready as it gets"], "tooltip: ready, the phrase alone")
check(tip_colors(w, LEAD)[1] == (1, 0.6, 0.2), "a phrase with an orange check and no red one is orange")
check(tip(w, LEAD, "Dax Ironfoot") == ["Dax Ironfoot", "No AllSet"], "tooltip: no AllSet")
check(tip_colors(w, LEAD)[1] == (1, 0.25, 0.25), "not installed is red")
check(tip(w, LEAD, "Eli Dawnshade") == ["Eli Dawnshade", "Offline"],
      "tooltip: offline since before this client saw them, how long is unknown")
lines = tip(w, LEAD, "Cira Moonwhisper")
check(lines == ["Cira Moonwhisper", "Not ready, but trying"],
      "tooltip: not ready, one line, the phrase (the reasons are in the details panel): %r" % lines)
check(tip_colors(w, LEAD)[1:] == [(1, 0.3, 0.3)], "a phrase of a player who isn't ready is red")
# A tooltip of anything else (a nameplate, the target frame) gets nothing
g.MOUSE_OVER = b.mark.icon
g.UNIT_TOOLTIP(g.PlayerFrame, "player")
check(list(g.GameTooltip.lines.values()) == ["Arin Lightbringer"], "another frame's unit tooltip: no AllSet lines")
g.MOUSE_OVER = None

# The pointer moves onto the badge and off it inside the same frame: the tooltip is built again each time
g.HOVER_FRAME(w.guid("Borin Stonehand"), False)
watcher = g.PR.badgeWatcher
check(watcher.shown, "the watcher runs while a group frame's tooltip is up")
g.MOUSE_OVER = b.mark.icon
watcher.sc.OnUpdate(watcher, 0.02)
check(list(g.GameTooltip.lines.values()) == ["Borin Stonehand", "As ready as it gets"], "onto the badge: AllSet's line comes")
watcher.sc.OnUpdate(watcher, 0.02)
n_refresh = g.GameTooltip.refreshes
watcher.sc.OnUpdate(watcher, 0.02)
check(g.GameTooltip.refreshes == n_refresh, "pointer still on the badge: the tooltip isn't built again every frame")
g.MOUSE_OVER = uf
watcher.sc.OnUpdate(watcher, 0.02)
check(list(g.GameTooltip.lines.values()) == ["Borin Stonehand"], "off the badge: AllSet's line goes")
g.GameTooltip.Hide(g.GameTooltip)
watcher.sc.OnUpdate(watcher, 0.02)
check(not watcher.shown, "the tooltip gone: the watcher stops")
g.MOUSE_OVER = None

# 5. Offline while this client watched: how long
w.members[1]["online"] = False
w.sync_roster()
w.fire(LEAD, "UNIT_CONNECTION")
w.run(28 * 60 + 5)
check(badge(w, LEAD, "Borin Stonehand") == "offline", "Borin went offline: grey")
lines = tip(w, LEAD, "Borin Stonehand")
check(lines == ["Borin Stonehand", "Offline for 28 min"], "tooltip: offline for how long: %r" % lines)

# 6. Combat: the badges stay, nothing of them can be clicked
w6 = World(party())
w6.slash(LEAD, ""); w6.run(5)
g6 = w6.g(LEAD)
g6.COMBAT = True
w6.fire(LEAD, "PLAYER_REGEN_DISABLED")
w6.run(1)
check(badge(w6, LEAD, "Borin Stonehand") == "installed" and g6.PR.BadgeCount() == 5, "in combat: every badge stays")
check(tip(w6, LEAD, "Borin Stonehand") == ["Borin Stonehand", "As ready as it gets"], "in combat: the tooltip too")
g6.COMBAT = False
w6.fire(LEAD, "PLAYER_REGEN_ENABLED")

# 7. Nameplates pass through CompactUnitFrame_SetUnit too: they cost no badge pass
w6.run(1)
before = g6.COUNT.UpdateBadges or 0
for i in range(20):
    plate = g6.CreateFrame("Frame", None, g6.UIParent)
    g6.CompactUnitFrame_SetUnit(plate, "nameplate%d" % (i + 1))
w6.run(1)
check((g6.COUNT.UpdateBadges or 0) == before, "20 nameplates: no badge pass (%d)" % ((g6.COUNT.UpdateBadges or 0) - before))
# A forbidden frame (the game's own, closed to add-ons) is never touched
forbidden = g6.CreateFrame("Button", None, g6.UIParent)
w6.clients[LEAD].execute("return function(f) f.IsForbidden = function() return true end end")(forbidden)
g6.CompactUnitFrame_SetUnit(forbidden, "party1")
w6.run(1)
check(g6.PR.BadgeCount() == 5 and not forbidden.frames, "a forbidden frame gets no badge")

# 8. A secret GUID (restricted content): no badge rather than an error
w8 = World(party())
w8.slash(LEAD, ""); w8.run(5)
w8.g(LEAD).SECRET_UNITS = True
check(badge(w8, LEAD, "Borin Stonehand") is None and badge(w8, LEAD, LEAD) == "installed",
      "secret GUIDs: no badge for them, yours stays")

# 9. A raid of 40: a badge on every raid frame
wr = World(big_raid(), raid=True)
wr.slash(RL, ""); wr.run(10)
gr = wr.g(RL)
gr.TICK()
check(gr.PR.BadgeCount() == 40, "a badge on every raid frame (%d)" % gr.PR.BadgeCount())

# 10. Alone: no group frames, no badges
ws = World([dict(name=SOLO, cls="MAGE", addon=True)])
gs = ws.g(SOLO)
gs.TICK()
check(gs.PR.BadgeCount() == 0, "alone: no badge")

# 11. Unit: the tooltip's lines for a player built by hand
wu = World(party())
wu.slash(LEAD, ""); wu.run(5)
gu = wu.g(LEAD)
lines = [l[1] for l in gu.PR.BadgeTooltipLines(wu.guid(LEAD)).values()]
check(lines == ["Acceptably ready"], "BadgeTooltipLines: your own phrase, no name (the weights of 7 Dec 2026): %r" % lines)

# 12. Unit: the Not ready icon (Media/NotReady.tga, Holger, 7 Dec 2026) is the neutral fist on a swirl, red since red
# came to mean not ready the same day (yellow before): a near-black navy corner like the green and red icons, a red
# glow in the middle, and it differs from both neighbours (the fist, not No AllSet's thumbs-down)
import os
# Pillow reads the icon files. The Release workflow's test step installs only lupa, so without Pillow these icon checks
# are skipped with a line saying so (CI's Tests workflow installs Pillow and runs them)
try:
    from PIL import Image
except ImportError:
    Image = None
if Image is None:
    print("badges: Pillow is not installed, so the icon pictures are not checked here")
else:
    _media = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "Media")
    _icons = {n: Image.open(os.path.join(_media, n + ".tga")).convert("RGB") for n in ("AllSet", "NotReady", "NoAllSet")}
    _ni = _icons["NotReady"]
    check(_ni.size == (64, 64), "NotReady icon is 64x64 (%r)" % (_ni.size,))
    _corner = _ni.getpixel((1, 1))
    check(max(_corner) < 40, "NotReady icon: dark navy at the edge, like the green and red ones %r" % (_corner,))
    _mid = _ni.crop((12, 12, 52, 52))
    _red = sum(1 for p in _mid.getdata() if p[0] > 150 and p[0] > 2 * p[1] and p[0] > 2 * p[2])
    _amber = sum(1 for p in _mid.getdata() if p[0] > 150 and p[1] > 120 and p[2] < 100)
    check(_red > 200 and _amber < 20, "NotReady icon: a red glow in the middle, no amber left (%d red, %d amber)"
          % (_red, _amber))
    check(_icons["NotReady"].tobytes() != _icons["NoAllSet"].tobytes() and _icons["NotReady"].tobytes() != _icons["AllSet"].tobytes(),
          "NotReady icon differs from the green and red ones")

# 13. A badge is worked out again only when its player's data, the rules or the group changed (7 Dec 2026: every
# message redrew all 40 badges in a raid). It still turns on time: a row arriving, a rule switched, the required list,
# a player leaving.
wt = World(talent_party())
wt.slash(LEAD, ""); wt.run(5)
gt = wt.g(LEAD)


def paints(fn):
    """Badges painted again while fn runs (each badge worked out once more counts one)"""
    gt.NOW = wt.now
    gt.TICK()
    before = gt.COUNT.PaintMark or 0
    fn()
    gt.NOW = wt.now
    gt.TICK()
    return (gt.COUNT.PaintMark or 0) - before


check(badge(wt, LEAD, "Cira Moonwhisper") == "notready", "redraw: Cira has unspent talent points, Not ready")
check(paints(lambda: None) == 0, "redraw: nothing changed, no badge painted again")
n = paints(lambda: wt.run(30))
check(n <= 1, "redraw: 30 s with nothing new from the others, at most your own badge painted again (your Framerate and "
      "Network rows are new) (%d)" % n)
# a rule switched off and on: every badge is worked out again, Cira's turns
n = paints(lambda: wt.rule(LEAD, "unspent-talent-points", False))
check(badge(wt, LEAD, "Cira Moonwhisper") == "installed" and n == 5,
      "redraw: the talent rule switched off, Cira green, the 5 badges worked out again (%d)" % n)
wt.rule(LEAD, "unspent-talent-points", True)
check(badge(wt, LEAD, "Cira Moonwhisper") == "notready", "redraw: the talent rule switched on again, Cira Not ready")
# a row arrives: Cira spends her points; only her badge is painted again
gc_ = wt.g("Cira Moonwhisper")


def spend():
    gc_.UNSPENT = 0
    wt.fire("Cira Moonwhisper", "TRAIT_TREE_CURRENCY_INFO_UPDATED")
    wt.run(3)


n = paints(spend)
check(badge(wt, LEAD, "Cira Moonwhisper") == "installed", "redraw: Cira's talents row arrives, her badge turns green")
check(n == 1, "redraw: only Cira's badge is painted again (%d)" % n)
# the required list: Cira has BugSack disabled
wt.require(LEAD, "BugSack")
check(badge(wt, LEAD, "Cira Moonwhisper") == "notready", "redraw: BugSack required, Cira Not ready")
wt.set_required(LEAD, [])
check(badge(wt, LEAD, "Cira Moonwhisper") == "installed", "redraw: nothing required, Cira green again")
# a player leaves: the group frames move up, each badge shows the player now on its frame
wt.require(LEAD, "BugSack")
wt.members.pop(1)                 # Borin leaves; Cira, Dax and Eli move up a frame
wt.sync_roster()
wt.fire(LEAD, "GROUP_ROSTER_UPDATE"); wt.run(1)
check_all("redraw: Borin left, every badge follows its player",
          gone=badge(wt, LEAD, "Borin Stonehand") is None,
          count=gt.PR.BadgeCount() == 4,
          cira=badge(wt, LEAD, "Cira Moonwhisper") == "notready"
          and gt.BADGE_ICON(wt.guid("Cira Moonwhisper")) == MEDIA + "NotReady",
          dax=badge(wt, LEAD, "Dax Ironfoot") == "missing" and gt.BADGE_ICON(wt.guid("Dax Ironfoot")) == MEDIA + "NoAllSet",
          eli=badge(wt, LEAD, "Eli Dawnshade") == "offline" and gt.BADGE_ICON(wt.guid("Eli Dawnshade")) == MEDIA + "Offline")
