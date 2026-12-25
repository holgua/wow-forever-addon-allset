"""Experience, the Hearthstone and mail: each player's AllSet shares them (rows E, H and M), the Details tab's and the
party panel's headers show them, information only (Holger, 9 Dec 2026, refine/more-player-state/task.md)

Run alone: python tests/run_tests.py player_state   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

B, C, D, E = "Borin Stonehand", "Cira Moonwhisper", "Dax Ironfoot", "Eli Dawnshade"

# ---------------------------------------------------------------------------
# Unit: the rounding step, the rows' values and their decoders
# ---------------------------------------------------------------------------
w = World(party()[:2])
P = w.g(LEAD).PR
steps = [(t, P.ExperienceStep(t)[0]) for t in (400, 2800, 13000, 19999, 20000, 25000, 49999, 50000, 99000, 210000,
                                               500000, 2000000)]
check(steps == [(400, 100), (2800, 100), (13000, 100), (19999, 100), (20000, 200), (25000, 200), (49999, 200),
                (50000, 500), (99000, 500), (210000, 2000), (500000, 5000), (2000000, 10000)],
      "experience: the step is the largest of 100, 200, 500, 1,000 ... not above 1%% of the level, never below 100: %r"
      % steps)


def read_xp(xp, total, rested):
    w.g(LEAD).XP = w.clients[LEAD].table_from([xp, total, rested])
    return P.ReadExperience()


check(read_xp(21800, 25000, 1600) == "23h0g08",
      "experience: level 21, step 200: 25,000 is 125 steps, 3,200 to go 16, rested 1,600 8: %s" % read_xp(21800, 25000, 1600))
check(read_xp(24999, 25000, 0) == "23h0100", "experience: 1 XP to go is one step up, never 0: %s" % read_xp(24999, 25000, 0))
check(read_xp(21750, 25000, 1699) == "23h0h08",
      "experience: to go rounds up (3,250 -> 17 steps), rested to the nearest (1,699 -> 8): %s"
      % read_xp(21750, 25000, 1699))
check(read_xp(0, 2800, 0) == "10s0s00", "experience: a new level, nothing done, no rest: %s" % read_xp(0, 2800, 0))
w.g(LEAD).XP = "max"
check(P.ReadExperience() == "M", "experience: the maximum level is M")
w.g(LEAD).XP = w.clients[LEAD].table_from(["secret", 25000, 0])
check(P.ReadExperience() == "unknown-secret", "experience: a secret value is unknown-secret")
d = P.DecodeExperience("23h0g08")
check((d.known, d.step, d.total, d.toGo, d.rested, d.percent) == (True, 200, 25000, 3200, 1600, 87),
      "experience: the value reads back in XP, the share whole and rounded down: %r"
      % ((d.known, d.step, d.total, d.toGo, d.rested, d.percent),))
d = P.DecodeExperience("23h0100")
check(d.percent == 99, "experience: never 100%% before the level is reached: %r" % d.percent)
check(P.DecodeExperience("M").max and not P.DecodeExperience("unknown").known
      and not P.DecodeExperience("x").known and not P.DecodeExperience("Z3h0100").known,
      "experience: the maximum level, unknown and broken values")
check(all(len(read_xp(x, t, r)) <= 8 for x, t, r in ((0, 2000000, 3000000), (1, 400, 0))),
      "experience: short enough to travel inline, the most rest too")

# The Hearthstone: "<cooldown>:<town>", the cooldown's end in the realm's time, tens of seconds, base 36
g = w.g(LEAD)
check(P.ReadHearthstone() == "0:Goldshire", "hearthstone: ready, set in Goldshire: %s" % P.ReadHearthstone())
g.NOW = 1000
g.HEARTH_CD = w.clients[LEAD].table_from([900, 1800])          # used 100 s ago: 1,700 s left
v = P.ReadHearthstone()
ends = int(v.split(":")[0], 36) * 10
server = g.GetServerTime()
check(1700 <= ends - server < 1710 and v.endswith(":Goldshire"),
      "hearthstone: on cooldown, its end in the realm's time, to the next 10 s: %s (%d s left)" % (v, ends - server))
g.NOW = 1003
check(P.ReadHearthstone() == v, "hearthstone: the same cooldown read again later gives the same value")
h = P.DecodeHearthstone(v)
check(h.known and h.town == "Goldshire" and P.HearthstoneMinutesLeft(h) == 29,
      "hearthstone: 1,697 s left are 29 min, rounded up: %r" % P.HearthstoneMinutesLeft(h))
g.NOW = 2710
check(P.HearthstoneMinutesLeft(h) == 0, "hearthstone: the countdown ends at 0 by the realm's clock")
g.HEARTH_CD = "secret"
check(P.ReadHearthstone() == v, "hearthstone: a secret cooldown keeps the last end, which keeps counting down")
g.NO_HEARTHSTONE = True
check(P.ReadHearthstone() == "-:Goldshire" and P.DecodeHearthstone("-:Goldshire").notInBags,
      "hearthstone: not in the bags: %s" % P.ReadHearthstone())
g.NO_HEARTHSTONE, g.HEARTH_CD, g.BIND = False, None, ""
h = P.DecodeHearthstone(P.ReadHearthstone())
check(h.known and h.town is None and h.ready, "hearthstone: not set yet: no town")
h = P.DecodeHearthstone("?:Goldshire")
check(h.unknownCooldown and P.HearthstoneMinutesLeft(h) is None, "hearthstone: an unknown cooldown has no minutes")
check(not P.DecodeHearthstone("unknown").known, "hearthstone: unknown")
check([P.Grade("hearthstone", P.DecodeHearthstone(x), m) for x, m in (("0:A", 0), ("2yz6to:A", 23), ("-:A", None),
                                                                     ("?:A", None))] == ["good", "warn", "warn", None],
      "hearthstone: ready is green, cooling down or not in the bags orange, unknown no word")
g.BIND = "Goldshire"

# Mail: unread, then the mails shown and waiting at the last visit
check(P.ReadMail() == "0????", "mail: no unread mail, the mailbox never opened: %s" % P.ReadMail())
g.NEW_MAIL = True
check(P.ReadMail() == "1????", "mail: unread mail")
g.INBOX = w.clients[LEAD].table_from([37, 37])
check(P.MailboxSeen() and P.ReadMail() == "11100", "mail: a mailbox visit keeps the count: %s" % P.ReadMail())
check(not P.MailboxSeen(), "mail: the same count again changes nothing")
g.INBOX = w.clients[LEAD].table_from([100, 112])
P.MailboxSeen()
m = P.DecodeMail(P.ReadMail())
check(P.ReadMail() == "12s0c" and m.full and m.shown == 100 and m.waiting == 12,
      "mail: a full inbox, 12 more waiting: %s" % P.ReadMail())
m0 = P.DecodeMail("0????")
check(m0.known and not m0.unread and m0.visited is False and not P.DecodeMail("unknown").known,
      "mail: never opened; unknown")
check(P.Grade("inbox", True) == "warn" and P.Grade("inbox", False) is None, "mail: a full inbox is orange")


# ---------------------------------------------------------------------------
# Integration: the rows travel, experience at most once per step and every 30 s, the Hearthstone and mail at once
# ---------------------------------------------------------------------------
def xp_party():
    p = party()
    p[0]["xp"] = (21800, 25000, 1600)
    p[0]["new_mail"] = True
    p[1]["xp"] = (5000, 24000, 0)
    p[1]["hearth_cd"] = (0, 0)
    p[1]["inbox"] = (37, 37)
    return p


w = World(xp_party())
w.check(LEAD)
w.settle()
gB = w.guid(B)
row = lambda viewer, who, item: w.row(viewer, who, item)[0]
eb = row(LEAD, B, "experience")
check(eb and eb.known and eb.total == 24000 and eb.toGo == 19000,
      "experience: the leader holds Borin's experience after a check")
check(row(LEAD, B, "hearthstone").town == "Goldshire" and row(LEAD, B, "hearthstone").ready,
      "hearthstone: the leader holds where Borin's Hearthstone is set")
check(row(B, LEAD, "mail").unread, "mail: Borin knows the leader has unread mail")
check(row(LEAD, D, "experience") is None and row(LEAD, E, "experience") is None,
      "no AllSet and offline: none of the three is held")

# 20 kills of 100 XP each, 3 s apart: E is announced at most once per step (200 here, step 200 for 24,000) and never
# twice within 30 s
start = len(w.sent)
gb = w.g(B)
xp = 5000
announced = []
for i in range(20):
    xp += 100
    gb.XP = w.clients[B].table_from([xp, 24000, 0])
    w.fire(B, "PLAYER_XP_UPDATE", "player")
    w.run(3)
w.run(35)
fs = [(t, m) for t, (s_, m, _) in enumerate(w.sent[start:]) if s_ == B and ("E=" in m) and not is_hello(m)]
values = [wire(m)[1] for _, m in fs]
e_values = [re.search(r"E=(\w+)", m).group(1) for _, m in fs]
check(1 <= len(fs) <= 3 and len(set(e_values)) == len(e_values),
      "experience: 20 kills announce E in at most 3 F messages (every 30 s), never the same value twice: %r" % e_values)
check(row(LEAD, B, "experience").toGo == 17000,
      "experience: the leader ends with Borin's 2,000 XP gained: %r" % row(LEAD, B, "experience").toGo)

# A level up goes out at once
start = len(w.sent)
gb.XP = w.clients[B].table_from([0, 27000, 0])
w.fire(B, "PLAYER_LEVEL_UP", 21)
w.run(3)
check(row(LEAD, B, "experience").total == 27000,
      "experience: a level up reaches the leader within 3 s: %r" % row(LEAD, B, "experience").total)

# The Hearthstone used: the row follows its announcement unasked; every client counts down the same
start = len(w.sent)
gb.HEARTH_CD = w.clients[B].table_from([w.now, 1800])
w.fire(B, "BAG_UPDATE_COOLDOWN")
w.run(3)
asks = [m for s_, m, _ in w.sent[start:] if is_kind(m, "K")]
hl, hc = row(LEAD, B, "hearthstone"), row(C, B, "hearthstone")
check(hl.endsAt and hc.endsAt == hl.endsAt and not hl.ready,
      "hearthstone: used, the new row reaches every client within 3 s, the same end: %r" % hl.endsAt)
check(not [m for s_, m, _ in w.sent[start:] if s_ != B and wire(m)[1].get("item") == "H"],
      "hearthstone: the row follows unasked")
mins = [w.g(v).PR.HearthstoneMinutesLeft(row(v, B, "hearthstone")) for v in (LEAD, C)]
check(mins[0] == mins[1] == 30, "hearthstone: every client counts down the same: %r" % mins)
w.run(600)
check(w.g(LEAD).PR.HearthstoneMinutesLeft(row(LEAD, B, "hearthstone")) == 20,
      "hearthstone: 10 min later, 20 min left, with nothing sent: %r"
      % w.g(LEAD).PR.HearthstoneMinutesLeft(row(LEAD, B, "hearthstone")))

# Mail arriving, and a mailbox visit
gb.NEW_MAIL = True
w.fire(B, "UPDATE_PENDING_MAIL")
w.run(3)
check(row(LEAD, B, "mail").unread, "mail: unread mail reaches the leader within 3 s")
gb.INBOX = w.clients[B].table_from([100, 108])
w.fire(B, "MAIL_INBOX_UPDATE")
w.run(3)
mb = row(LEAD, B, "mail")
check(mb.full and mb.waiting == 8, "mail: a full inbox at the mailbox reaches the leader: %r" % mb.waiting)

# A reload keeps the mailbox count (the saved file, by character): the file as the game wrote it, loaded again
check(saved(gb, "mailbox") is not None, "mail: the mailbox at the last visit is in the saved file")
w.clients[B].execute("""
    local copy = { format = AllSetDB.format, settings = AllSetDB.settings, window = AllSetDB.window,
                   memory = { mailbox = { [PR.myGUID] = { at = 5, shown = 100, total = 108 } } } }
    AllSetDB = copy
    PR.LoadSettings()""")
gb.NEW_MAIL = False
check(gb.PR.ReadMail() == "02s08", "mail: after a reload the mailbox count is still known: %s" % gb.PR.ReadMail())

# ---------------------------------------------------------------------------------------------------------------------
# Readiness stays as it was (task, "Not judged"): the three rows add facts, no check. A Hearthstone cooling down or not
# in the bags, unread mail, a full inbox or experience gained leave the score, the phrase and the badge the same
# ---------------------------------------------------------------------------------------------------------------------
wr = World(party()[:3])
for n_ in wr.clients:
    wr.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
wr.check(LEAD); wr.settle(); wr.run(70)
gr = wr.g(B)
bg = wr.guid(B)


def judged():
    P_ = wr.g(LEAD).PR
    ph = P_.ReadinessPhrase(bg)
    return (P_.Readiness(bg), ph and ph.text, ph and ph.grade, P_.Look(bg))


before = judged()
gr.HEARTH_CD = wr.clients[B].table_from([wr.now, 1800])
wr.fire(B, "BAG_UPDATE_COOLDOWN")
gr.NEW_MAIL = True
wr.fire(B, "UPDATE_PENDING_MAIL")
gr.INBOX = wr.clients[B].table_from([100, 140])
wr.fire(B, "MAIL_INBOX_UPDATE")
gr.XP = wr.clients[B].table_from([20000, 25000, 4000])
wr.fire(B, "PLAYER_XP_UPDATE", "player")
wr.run(40)
hb, mb_ = wr.row(LEAD, B, "hearthstone")[0], wr.row(LEAD, B, "mail")[0]
check(hb.endsAt and mb_.full and mb_.unread, "readiness: the cooldown, unread mail and a full inbox reached the leader")
check(judged() == before, "readiness: a cooldown, mail, a full inbox and experience leave the score, the phrase and "
      "the badge as they were: %r, then %r" % (before, judged()))
gr.NO_HEARTHSTONE = True
wr.fire(B, "BAG_UPDATE")
wr.fire(B, "BAG_UPDATE_COOLDOWN")
wr.run(40)
check(wr.row(LEAD, B, "hearthstone")[0].notInBags and judged() == before,
      "readiness: no Hearthstone in the bags leaves them as they were too")

# The three in the header's hover on the Details tab (25 Dec 2026: the old details panel's Location, Experience and Mail
# hovers, whose tests went with them, said the same)

def header_hover():
    """Borin's header hover for the leader, his Hearthstone, Experience and Mail sections as "key  value" lines"""
    wr.clients[LEAD].execute("""
        local T, row = PR.HoverTip(), PR.Row
        if HIDE_ROWS then PR.Row = function(guid, item)
            if item ~= "hearthstone" and item ~= "experience" and item ~= "mail" then return row(guid, item) end
        end end
        T:SetOwner(UIParent, "ANCHOR_NONE")
        PR.HeaderTooltip("%s", T)
        PR.Row = row
    """ % bg)
    said = list(wr.g(LEAD).AllSetTooltip.lines.values())
    return [x for x in said[said.index("Hearthstone"):-1] if x.strip()]


hh = header_hover()
check(hh == ["Hearthstone", "Set to  Goldshire", "Cooldown  Not in the bags", "Experience", "To level 21  5,000 XP",
             "Rested  4,000 XP", "Mail", "Unread mail  Yes", "At the last mailbox visit  100 mails",
             "Waiting  40 more, inbox full"], "header hover: no Hearthstone in the bags, rested, a full inbox: %r" % hh)
wr.g(LEAD).HIDE_ROWS = True
hh = header_hover()
check(hh == ["Hearthstone", "Set to  Unknown", "Cooldown  Unknown", "Experience", "To level 21  Unknown", "Rested  Unknown",
             "Mail", "Unread mail  Unknown", "At the last mailbox visit  Unknown"],
      "header hover: an AllSet that sends none of the three, every key in its place, Unknown: %r" % hh)
