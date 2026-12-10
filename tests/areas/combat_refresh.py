"""A panel open during a fight goes on after it (Holger, 10 Dec 2026: "panels don't refresh after a fight")

In an encounter the game hides other members' GUIDs, names and levels. An open details panel used to close itself when
its player's unit couldn't be found by a GUID; both panels must stay and show what changed once the fight is over.

Run alone: python tests/run_tests.py combat_refresh
"""
from harness import *  # noqa: F401,F403


def scenario(secret, panel):
    w = World(details_party())
    for m_ in w.members:
        m_["no_fps"] = m_["no_net"] = True
    w.slash(LEAD, ""); w.run(20)
    g = w.g(LEAD)
    borin = w.guid("Borin Stonehand")
    if panel == "details":
        g.PR.ShowDetailsPanel(borin); w.run(1)
        frame = g.AllSetDetailsPanel
        text = lambda: frame.head.level.text
    else:
        g.PR.ShowPartyPanel(); w.run(1)
        frame = g.AllSetPartyPanel
        text = lambda: next((c.hd.Drawn().level for c in frame.columns.values() if c.guid == borin), None)
    play(w, LEAD, 2)
    g.COMBAT = True
    g.SECRET_UNITS = secret
    w.fire(LEAD, "PLAYER_REGEN_DISABLED")
    w.members[1]["level"] = 21; w.sync_roster(frames=False)
    play(w, LEAD, 120)
    check(frame.shown, "%s panel, %r hidden: still open in the fight" % (panel, secret))
    g.COMBAT = False
    g.SECRET_UNITS = None
    w.fire(LEAD, "PLAYER_REGEN_ENABLED")
    play(w, LEAD, 3)
    check(frame.shown and str(text()).endswith("21"),
          "%s panel, %r hidden: after the fight it shows the new level: %r" % (panel, secret, text()))
    w.members[1]["level"] = 22; w.sync_roster(frames=False)
    play(w, LEAD, 2)
    check(str(text()).endswith("22"), "%s panel, %r hidden: and goes on refreshing: %r" % (panel, secret, text()))


for secret_ in (True, "names"):
    for panel_ in ("details", "party"):
        scenario(secret_, panel_)


# ---------------------------------------------------------------------------
# The whole party in an encounter: messages blocked (lockdown), values secret, everybody in combat. After it the open
# party panel shows what the others change, within seconds (Holger, 10 Dec 2026: "stays open but frozen")
# ---------------------------------------------------------------------------
pq = details_party()
wq = World(pq)
for n_ in wq.clients:
    wq.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
wq.check(LEAD); wq.settle(); wq.run(70)
gq = wq.g(LEAD)
BQ = "Borin Stonehand"
bq = wq.guid(BQ)
gq.PR.ShowPartyPanel(); play(wq, LEAD, 6)
DUR = """function(guid)
    for _, col in pairs(AllSetPartyPanel.columns) do
        if col.guid == guid then return col.rows.Durability and col.rows.Durability.text end
    end
end"""


def dur():
    return wq.clients[LEAD].eval(DUR)(bq)


def chest(cur):
    wq.g(BQ).DURABILITY[5] = wq.clients[BQ].table_from([cur, 100])
    wq.fire(BQ, "UPDATE_INVENTORY_DURABILITY")


chest(60); play(wq, LEAD, 10)
before_q = dur()
for n_ in wq.clients:
    wq.g(n_).COMBAT = True; wq.g(n_).LOCKDOWN = True
    wq.fire(n_, "PLAYER_REGEN_DISABLED")
wq.g(LEAD).SECRET_UNITS = True
chest(40); play(wq, LEAD, 120)
for n_ in wq.clients:
    wq.g(n_).COMBAT = False; wq.g(n_).LOCKDOWN = False
    wq.fire(n_, "PLAYER_REGEN_ENABLED")
wq.g(LEAD).SECRET_UNITS = None
play(wq, LEAD, 40)
mid_q = dur()
chest(20); play(wq, LEAD, 40)
after_q = dur()
check(mid_q != before_q and after_q != mid_q, "party after an encounter: %r -> %r -> %r" % (before_q, mid_q, after_q))


# ---------------------------------------------------------------------------
# Rows announced in a fight that never arrived: the asks run out (RowSync.lua: 6 tries, then given up) and the row would
# stay as it was until the player's next change. After the fight everything open is asked for again.
# ---------------------------------------------------------------------------
BAGS = """function(guid)
    for _, col in pairs(AllSetPartyPanel.columns) do
        if col.guid == guid then return col.rows.Bags and col.rows.Bags.text end
    end
end"""
wq.clients[BQ].execute("""
local send = PR.GameAPI.SendAddonMessage
SWALLOW_ROWS = false
PR.GameAPI.SendAddonMessage = function(p, m, ch, t)
    if SWALLOW_ROWS and m:sub(1, 1) == "I" then return Enum.SendAddonMessageResult.Success end
    return send(p, m, ch, t)
end""")
bags0 = wq.clients[LEAD].eval(BAGS)(bq)
wq.clients[BQ].execute("SWALLOW_ROWS = true")
wq.g(BQ).BAGS[0].free = wq.g(BQ).BAGS[0].free - 5
wq.fire(BQ, "BAG_UPDATE_DELAYED")
play(wq, LEAD, 120)
check(wq.clients[LEAD].eval(BAGS)(bq) == bags0, "rows lost in the fight: Borin's bags are as they were: %r" % bags0)
wq.clients[BQ].execute("SWALLOW_ROWS = false")
for n_ in wq.clients:
    wq.g(n_).COMBAT = False
    wq.fire(n_, "PLAYER_REGEN_ENABLED")
play(wq, LEAD, 20)
bags1 = wq.clients[LEAD].eval(BAGS)(bq)
check(bags1 != bags0, "after the fight the party panel asks again and shows Borin's bags: %r -> %r" % (bags0, bags1))


# ---------------------------------------------------------------------------
# Every value the game gives about the others secret at once, in a fight: no error in either panel's tick, and the
# panels draw the new state when the values are readable again
# ---------------------------------------------------------------------------
SECRETS = """
local api = PR.GameAPI
HIDE_SAVED = HIDE_SAVED or {}
for _, name in ipairs({ "UnitClass", "UnitLevel", "UnitGroupRolesAssigned", "UnitIsConnected", "UnitIsGhost", "UnitIsDead",
                        "UnitIsAFK", "UnitIsDND", "UnitIsVisible", "UnitHealthMax", "UnitPowerMax", "UnitFactionGroup",
                        "GetUnitName", "UnitName" }) do
    if api[name] then
        HIDE_SAVED[name] = HIDE_SAVED[name] or api[name]
        api[name] = function(u, ...) if u ~= "player" then return SECRET, SECRET end return HIDE_SAVED[name](u, ...) end
    end
end
api.C_Map = nil
"""
UNSECRET = """for name, fn in pairs(HIDE_SAVED) do PR.GameAPI[name] = fn end"""
gq.COMBAT = True
wq.clients[LEAD].execute(SECRETS)
wq.members[1]["level"] = 25; wq.sync_roster(frames=False)
play(wq, LEAD, 30)
check(gq.AllSetPartyPanel.shown, "everything secret: the party panel is open")
gq.COMBAT = False
wq.clients[LEAD].execute(UNSECRET)
wq.fire(LEAD, "PLAYER_REGEN_ENABLED")
play(wq, LEAD, 5)
lv = wq.clients[LEAD].eval("function(guid) for _, c in pairs(AllSetPartyPanel.columns) do if c.guid == guid then return c.hd.Drawn().level end end end")(bq)
check(str(lv).endswith("25"), "everything secret, then readable: the party panel shows the new level: %r" % lv)


# ---------------------------------------------------------------------------
# One error in a panel's look, the motion driver or the sampler stops nothing (PR.Guard, Util.lua) and `/allset errors`
# says what it was (Holger, 10 Dec 2026: panels frozen after a fight, no error seen)
# ---------------------------------------------------------------------------
cl = wq.clients[LEAD]
check(cl.eval("PR.Guard('t', function() error('boom') end)") is False
      and cl.eval("PR.Guard('t', function() end)") is True, "guard: false after an error, true without one")
cl.execute("PR.Guard('t', function() error('boom') end); PR.Guard('t', function() error('boom') end)")
check(cl.eval("#PR.errors") == 1 and cl.eval("PR.errors[1].count") == 3,
      "guard: the same error counts, it isn't listed again")
# a panel's tick that errors: the next one still runs
cl.execute("""
TICKED = 0
local f = AllSetDetailsPanel
SAVED_TICK = f.Tick
f.Tick = function() TICKED = TICKED + 1; error('tick failed') end
""")
dpf = gq.AllSetDetailsPanel
gq.PR.ShowDetailsPanel(bq)
cl.execute("AllSetDetailsPanel.Tick = function() TICKED = TICKED + 1; error('tick failed') end")
play(wq, LEAD, 3)
check(cl.eval("TICKED") >= 4, "an error in the details panel's tick doesn't stop the next ones: %r" % cl.eval("TICKED"))
check(cl.eval("PR.errors[#PR.errors].text:find('tick failed') ~= nil"), "the tick's error is kept")
# the motion driver: a channel that errors is dropped, the others land
cl.execute("""
local M = PR.Motion
local owner = {}
local a = CreateFrame("Frame"); local b = CreateFrame("Frame")
a:SetAlpha(1); b:SetAlpha(1)
local fail = false
local function Bad() if fail then error("apply failed") end end
M.To(owner, "bad", "alpha", 1, "fade", Bad, a)
M.To(owner, "ok", "alpha", 1, "fade", function(f, v) f:SetAlpha(v) end, b)
fail = true
M.To(owner, "bad", "alpha", 0, "fade", Bad, a)
M.To(owner, "ok", "alpha", 0, "fade", function(f, v) f:SetAlpha(v) end, b)
OK_FRAME = b
""")
play(wq, LEAD, 2)
check(cl.eval("OK_FRAME:GetAlpha()") == 0, "a motion channel that errors doesn't stop the others")
out = []
wq.clients[LEAD].execute("PRINTED = {}; local add = DEFAULT_CHAT_FRAME.AddMessage; DEFAULT_CHAT_FRAME.AddMessage = function(self, m) table.insert(PRINTED, m) end")
wq.slash(LEAD, "errors")
check(cl.eval("#PRINTED") >= 2 and "boom" in str(cl.eval("table.concat(PRINTED, '|')")),
      "/allset errors lists what was caught")
