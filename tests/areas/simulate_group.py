"""`/allset-tests simulate` (AllSet-Tests' SimulateGroup.lua, refine/simulate-group, Holger, 9 Dec 2026; `simulate-group`
until 12 Dec 2026): alone, four simulated players stand in for a party through AllSet's game seam, built by scripts/simulated_party.py.

What it must prove: AllSet can't tell. The same party built in the harness as five real clients (world A) and replayed
to you alone (world B) leaves the same cache and draws the same party panel, every column the same. Then: the four answer
queries, asks in parts and watch leases, say hello every 60 s, replay the recording as F messages and rows; the party
is refused in a group, ends at once (nothing lost) when a real group forms, and leaves 10 s after the last AllSet
window closed, never while a self test holds it. The saved party file is what the tests build now.

Run alone: python tests/run_tests.py simulate_group   (the harness: tests/harness.py)
"""
import importlib.util

from harness import *  # noqa: F401,F403
import harness as h

_spec = importlib.util.spec_from_file_location("simulated_party", os.path.join(REPO, "scripts", "simulated_party.py"))
sp = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(sp)

YOU = sp.YOU
FOUR_GUIDS = [sp.GUIDS[n] for n in sp.FOUR]
# what differs between two runs by when a message came, not by what it said
TIMES = ("allset.heardAt", "check.at", "check.badgeSince")

# Every widget the party panel draws, by what it shows (party_panel.py's picture, without places: a column's x is
# the same, its y waits on motion)
PICTURE = """function()
    local f = AllSetPartyPanel
    local out = {}
    local function Put(name, c)
        if not c then return end
        if not c.shown then out[#out + 1] = name .. ";hidden"; return end
        -- what shows: a text drawn once while its row was on its way and hidden since doesn't
        local t = c.text and c.text.GetText and c.text:IsShown() and c.text:GetText() or ""
        if c.bar and c.bar.shown then t = t .. "|bar " .. tostring(c.bar.text:GetText()) .. " " .. tostring(c.bar.value) end
        out[#out + 1] = table.concat({ name, tostring(c.shown), tostring(c.w), tostring(c.h), t }, ";")
    end
    for _, col in ipairs(f.columns) do
        local g = col.guid
        if g then
            for id, c in pairs(col.head) do Put(g .. " head " .. id, c) end
            for _, k in ipairs({ "addons", "fps", "ms", "unspent", "spells", "weapons", "bags" }) do Put(g .. " " .. k, col[k]) end
            for k, c in ipairs(col.equip) do Put(g .. " equip " .. k, c) end
            for k, c in ipairs(col.food) do Put(g .. " food " .. k, c) end
            for _, c in ipairs(col.others) do Put(g .. " other " .. tostring(c.key), c) end
            for _, sec in ipairs({ "turnedIn", "ready", "open" }) do
                for _, q in ipairs(col.lines[sec]) do Put(g .. " quest " .. sec .. " " .. q.quest, q) end
            end
        end
    end
    table.sort(out)
    return table.concat(out, "\\n")
end"""


def fingerprint(w):
    """Every value the viewer's cache holds about each player (AllSet-Tests' CharacterFingerprint), the times left out"""
    lines = list(w.tests(YOU).CharacterFingerprint().values())
    return sorted(l for l in lines if not any("/%s = " % t in l for t in TIMES))


def details_rows(w, guid):
    """The player's column on the Details tab: its groups and rows in full words"""
    g = w.g(YOU)
    g.NOW = w.now
    g.OPEN_COLUMN(guid)
    play(w, YOU, 3)
    d = w.details(YOU)
    g.PR.HidePartyPanel()
    return d and (d["groups"], d["rows"])


def alone(data=None, at=None):
    """You alone, the simulated party started (data: the party file's text, the saved one when None), at the World's
    time `at` when given; returns (w, g, T)"""
    w = World([dict(sp.world_members()[0])])
    w.fire(YOU, "PLAYER_ENTERING_WORLD", True, False)
    w.run((at or 10) - w.now)
    g, T = w.g(YOU), w.tests(YOU)
    w.knows_simulated_party(YOU)
    if data is not None:
        w.clients[YOU].eval("function(t) assert(loadstring(t))('AllSet-Tests', { Tests = TESTS }) end")(data)
    g.NOW = w.now
    g.SlashCmdList.ALLSETTESTS("simulate")
    return w, g, T


# --------------------------------------------------------------------------------------------------------------------
# 1. AllSet can't tell: five real clients (A) against you alone with the four simulated (B), from the same moment
_, wa, start = sp.build(h)
text = sp.lua_text(sp.facts(h, wa), start, [])          # the party as it is now, nothing replayed
wb, gb, Tb = alone(text, at=wa.now)
ga = wa.g(YOU)
ga.NOW = wa.now
ga.PR.ShowPartyPanel()
check(Tb.Simulating() and gb.AllSetPartyPanel.IsShown(gb.AllSetPartyPanel),
      "simulate: alone, the party comes and the party panel opens")
check_eq(chat_plain(list(gb.PRINTS.values()))[-10:],
         ["AllSet-Tests: simulated party joined", " ", "party:", "  Aldric Thornwood ... Warrior 20",
          "  Maelwyn Silverbrook-Featherstone ... Druid 19", "  Brakka Ironhide ... Hunter 60",
          "  Tobin Ashgrove ... Priest 18, no AllSet", " ", "leaves:", "  after ... 10 s with no AllSet window"],
         "simulate: says who joined, their class and level, and when they leave (Holger, 12 Dec 2026)")
play(wa, YOU, 40)
play(wb, YOU, 40)
fa, fb = fingerprint(wa), fingerprint(wb)
check(fa == fb, "AllSet can't tell: the cache holds the same values for the four simulated as for four real players",
      "only real: %r; only simulated: %r" % ([l[:160] for l in fa if l not in fb][:6], [l[:160] for l in fb if l not in fa][:6]))
pa, pb = wa.clients[YOU].eval(PICTURE)(), wb.clients[YOU].eval(PICTURE)()
check(pa == pb and len(pa.split("\n")) > 80,      # a whole panel (100 widgets; over 100 before the quest filter hid some)
      "AllSet can't tell: the party panel draws the same widgets with the same texts",
      "only simulated %r; only real %r" % ([x for x in pb.split("\n") if x not in pa.split("\n")][:4],
                                           [x for x in pa.split("\n") if x not in pb.split("\n")][:4]))
# One quest in three states (Holger, 12 Dec 2026): The Defias Brotherhood [18] (135) ready to turn in for Aldric, in
# Brakka's log, not started by Maelwyn; the party panel's lines and the quest panel's list say so
THREE = """function(guids)
    local list, out = {}, {}
    for i = 1, #guids do list[i] = guids[i] end
    for _, col in ipairs(AllSetPartyPanel.columns) do
        if col.guid then
            local secs = {}
            for _, sec in ipairs({ "turnedIn", "ready", "open" }) do
                for _, q in ipairs(col.lines[sec]) do if q.quest == 135 and q.shown then secs[#secs + 1] = sec end end
            end
            out[col.guid] = table.concat(secs, ",")
        end
    end
    local states = {}
    for _, s in ipairs(PR.QuestPanelModel(135, list).states) do states[#states + 1] = s.text end
    out.states = table.concat(states, "; ")
    return out
end"""
three = wb.clients[YOU].eval(THREE)(wb.clients[YOU].table_from(FOUR_GUIDS))
check_eq(dict(three), {sp.GUIDS[sp.ALDRIC]: "ready", sp.GUIDS[sp.BRAKKA]: "open", sp.GUIDS[sp.MAELWYN]: "",
                       sp.GUIDS[sp.TOBIN]: "", wb.guid(YOU): "",
                       "states": "Not on quest: Maelwyn Silverbrook-Featherstone; No AllSet: Tobin Ashgrove"},
         "simulated party: The Defias Brotherhood [18] ready for Aldric, in Brakka's log, Maelwyn not on it")
# The party panel's value formats (design review, 11 Dec 2026, Holger's picks): Maelwyn's spells with new ones say only
# the new, "2 new", on a grey bar (they don't count in readiness, Holger, 22 Dec 2026; a bar since 15 Dec 2026, calm-party-rows), the hover keeping "3, 2 new" (finding 5);
# Brakka's one spell to learn, no grade, a grey bar with grey words (finding 9); his Ammo a bar like his Pet food, full
# and green while any is left (finding 4)
CELLS = """function()
    local out = {}
    for _, col in ipairs(AllSetPartyPanel.columns) do
        if col.guid then
            local s, o = col.spells, {}
            for _, c in ipairs(col.others) do
                o[c.key] = { shown = c.bar.shown, text = c.bar.text:GetText(), value = c.bar.value, r = c.bar.r, g = c.bar.g }
            end
            out[col.guid] = { text = s.bar.text:GetText(), full = s.full, r = s.bar.r, g = s.bar.g, b = s.bar.b,
                              wr = s.bar.text.r, others = o }
        end
    end
    return out
end"""
cells = wb.clients[YOU].eval(CELLS)()
mae, bra = cells[sp.GUIDS[sp.MAELWYN]], cells[sp.GUIDS[sp.BRAKKA]]
check(mae.text == "2 new" and mae.full == "3, 2 new" and abs(mae.r - 0.353) < 0.01 and abs(mae.g - 0.333) < 0.01
      and abs(mae.wr - 0.66) < 0.01,
      "party panel: spells with new ones say only the new, \"2 new\" on a grey bar, the hover the whole words: "
      "%r" % ((mae.text, mae.full, mae.r, mae.g),))
check(bra.text == "1" and bra.full is None and abs(bra.r - 0.353) < 0.01 and abs(bra.wr - 0.66) < 0.01,
      "party panel: a spell to learn with no grade a grey bar, its words grey, not white: %r"
      % ((bra.text, bra.r, bra.g, bra.b, bra.wr),))
am = bra.others["Ammo"]
check(am and am.shown and am.text == "1200 left" and am.value == 1 and abs(am.g - 0.56) < 0.01,
      "party panel: Ammo a bar like Pet food, full and green while any is left: %r"
      % (am and (am.shown, am.text, am.value, am.r, am.g),))
for name in sp.FOUR:
    ra, rb = details_rows(wa, sp.GUIDS[name]), details_rows(wb, sp.GUIDS[name])
    check(ra == rb and ra is not None, "AllSet can't tell: %s's column says the same, in full words" % name,
          "%r" % ([k for k in (rb[1] if rb else {}) if ra and ra[1].get(k) != rb[1].get(k)][:6]))
for name in sp.FOUR:
    check(ga.PR.State(sp.GUIDS[name]) == gb.PR.State(sp.GUIDS[name]),
          "AllSet can't tell: %s's badge state is the same (%s)" % (name, gb.PR.State(sp.GUIDS[name])))
wb.tests(YOU).SimulationEnd()

# --------------------------------------------------------------------------------------------------------------------
# 2. On the wire: a check's query answered by the three with AllSet, the rows asked for in parts, the watch lease
# answered with changes within 2 s, a hello every 60 s
w2, g2, T2 = alone()
w2.run(3)
s0 = T2.SimulationState()
said0 = dict(s0.said.items())
check(said0.get("F", 0) + said0.get("H", 0) >= 3, "the four: the three with AllSet say hello when the party comes %r" % said0)
g2.NOW = w2.now
g2.SlashCmdList.ALLSET("")
w2.run(3)
s1 = T2.SimulationState()
heard1, said1 = dict(s1.heard.items()), dict(s1.said.items())
check(heard1.get("Q", 0) >= 1 and said1.get("H", 0) >= 3 * heard1.get("Q", 0),
      "the four: every query of AllSet's answered by each of the three with AllSet (heard %r, said %r)" % (heard1, said1))
check(all(g2.PR.State(gd) in ("installed", "broken") for gd in FOUR_GUIDS[:3])
      and g2.PR.State(FOUR_GUIDS[3]) == "missing",
      "the four: Aldric, Maelwyn and Brakka have AllSet, Tobin hasn't %r" % [g2.PR.State(gd) for gd in FOUR_GUIDS])
check(heard1.get("K", 0) >= 1 and said1.get("I", 0) > heard1.get("K", 0),
      "the four: the rows AllSet asks for come back, the long ones in parts (asked %d, parts %d)"
      % (heard1.get("K", 0), said1.get("I", 0)))
long_rows = [g2.PR.Row(FOUR_GUIDS[1], "bagContents"), g2.PR.Row(FOUR_GUIDS[2], "talents")]
g2.PR.ShowPartyPanel()
play(w2, YOU, 3)
s2 = T2.SimulationState()
check(dict(s2.heard.items()).get("W", 0) >= 1, "the four: the party panel's watch lease (W) reaches them")
# a hello every 60 s from each of the three, the party panel kept open
h0 = dict(s2.said.items()).get("H", 0)
play(w2, YOU, 125, step=1)
h1 = dict(T2.SimulationState().said.items()).get("H", 0)
check(h1 - h0 >= 6, "the four: each of the three with AllSet says hello every 60 s (%d in 125 s)" % (h1 - h0))

# 3. The replay: the recording's changes arrive as F messages and rows, the party panel moves and lands
w3, g3, T3 = alone()
g3.PR.ShowPartyPanel()
play(w3, YOU, 5)
aldric = sp.GUIDS[sp.ALDRIC]
data = w3.tests(YOU).SIMULATED_PARTY
first = data.changes[1]
check(first.at == 20 and first.who == 1 and first.row == "space",
      "the recording starts with Aldric's loot at 20 s (%s %s %s)" % (first.at, first.who, first.row))
free0 = g3.PR.Row(aldric, "space").free
f0 = dict(T3.SimulationState().said.items()).get("F", 0)
moved = False
for _ in range(80):
    play(w3, YOU, 0.25)
    if not g3.PR.MotionIdle():
        moved = True
    if g3.PR.Row(aldric, "space").free != free0 and moved:
        break
play(w3, YOU, 3)
check(g3.PR.Row(aldric, "space").free == 29 and free0 == 30,
      "the replay: Aldric's loot arrives, 30 free bag slots become 29 (%s, %s)" % (free0, g3.PR.Row(aldric, "space").free))
check(dict(T3.SimulationState().said.items()).get("F", 0) > f0, "the replay: the change comes as an F message")
check(moved and g3.PR.MotionIdle(), "the replay: the party panel moves and lands")
# the whole cycle: every change is applied, the recording starts again where it began
cycle = data.cycle
play(w3, YOU, cycle + 5, step=2)
st = T3.SimulationState()
check(st.loop >= 1 and T3.Simulating(), "the replay: after %d s the recording starts again (loop %d)" % (cycle, st.loop))
T3.SimulationEnd()

# --------------------------------------------------------------------------------------------------------------------
# 4. Refused in a group: one line, nothing replaced
wg = World([dict(name="Arin Lightbringer", cls="PALADIN", addon=True), dict(name="Borin Stonehand", cls="WARRIOR", addon=True)])
wg.run(5)
gg = wg.g("Arin Lightbringer")
Tg = wg.tests("Arin Lightbringer")
n0 = len(gg.PRINTS)
gg.NOW = wg.now
gg.SlashCmdList.ALLSETTESTS("simulate")
said_g = list(gg.PRINTS.values())[n0:]
check(chat_plain(said_g) == ["AllSet-Tests: simulate works only alone", " ", "party:", "  yours ... 2 players, a real group"]
      and not Tg.Simulating(), "simulate: refused in a group, in the answers' shape %r" % said_g)

# 5. A real group forms while the party is there: the stand-ins answer with the game's own at once, the party ends,
# and AllSet's messages go out to the real group (nothing lost)
joiner = dict(name="Cira Moonwhisper", cls="DRUID", addon=True)
w5 = World([dict(sp.world_members()[0]), joiner])
w5.members = [w5.members[0]]
w5.sync_roster()
w5.run(5)
g5, T5 = w5.g(YOU), w5.tests(YOU)
w5.knows_simulated_party(YOU)
g5.NOW = w5.now
g5.SlashCmdList.ALLSETTESTS("simulate")
play(w5, YOU, 5)
check(T5.Simulating() and g5.PR.GameAPI.GetNumGroupMembers() == 5, "a real group: before, the simulated party of 5")
w5.members.append(joiner)
w5.sync_roster()
n5 = len(w5.sent)
check(g5.PR.GameAPI.GetNumGroupMembers() == 2 and g5.PR.GameAPI.UnitName("party1") == "Cira Moonwhisper",
      "a real group: the stand-ins answer with the game's own the moment the game says you're in a group")
for n in list(w5.clients):
    w5.fire(n, "GROUP_ROSTER_UPDATE")
w5.run(10)
cira = w5.guid("Cira Moonwhisper")
check(not T5.Simulating(), "a real group: the simulated party ends")
check(any(s == YOU for s, _, _ in w5.sent[n5:]) and g5.PR.State(cira) in ("installed", "broken"),
      "a real group: AllSet's messages reach the real party, and Cira shows as having AllSet (%s)" % g5.PR.State(cira))
check(not any(g5.PR.Get(gd, "game.unit") for gd in FOUR_GUIDS),
      "a real group: none of the four is left in AllSet's roster")

# --------------------------------------------------------------------------------------------------------------------
# 6. The 10 s rule: no AllSet window shown for 10 s ends it; a self test's hold keeps it
w6, g6, T6 = alone()
play(w6, YOU, 3)
g6.PR.HidePartyPanel()
w6.run(5)
check(T6.Simulating(), "the 10 s rule: 5 s after the last window closed the party is still there")
w6.run(7)
check(not T6.Simulating() and not any(g6.PR.Get(gd, "game.unit") for gd in FOUR_GUIDS),
      "the 10 s rule: 12 s after it, the party is gone, the four out of AllSet's roster")
w7, g7, T7 = alone()
T7.SimulationHold(True)
g7.PR.HidePartyPanel()
w7.run(30)
check(T7.Simulating() and T7.SimulationState().paused, "the 10 s rule: held by a self test, the party stays, paused")
T7.SimulationHold(False)
w7.run(12)
check(not T7.Simulating(), "the 10 s rule: released, it leaves 10 s later")

# The self test's moving step takes the next change the panel shows (22 Dec 2026): Maelwyn's durability at 45 s moves
# nothing (the most worn item stays the same), so it is put in with the moments before and Brakka's AFK at 60 s is the step
w8, g8, T8 = alone()
w8.run(30)                                     # the replay is past 20 s, 45 s is next
T8.SimulationHold(True)
who = list(T8.SimulationStep().values())
check(who == ["Brakka Ironhide"], "the moving step: skips a durability change nothing shows, takes the next one",
      repr(who))

# 6b. The Dungeons tab with the party's Hunter at the maximum level (Holger's run of 28 Dec 2026): nobody gets experience
# from any dungeon, "ready for 0 of 36"; the self test holds the party's levels at 20 for its Dungeons steps and puts them back
w9, g9, T9 = alone()
T9.SimulationHold(True)               # as the self test holds it: the 10 s rule waits
w9.run(5)
BRAKKA = sp.GUIDS[sp.BRAKKA]
level = lambda: g9.PR.Get(BRAKKA, "game.level")
def dungeons_count():
    g9.NOW = w9.now
    if not g9.AllSetDungeonPanel.IsShown(g9.AllSetDungeonPanel):
        g9.PR.Slash("dungeons")
    play(w9, YOU, 2)
    c = g9.AllSetDungeonPanel.count
    return c.GetText(c)
check(level() == 60 and dungeons_count().endswith("ready for 0 of 36 dungeons"),
      "the level cap: the Hunter at 60 beside players of about 20 leaves no dungeon with experience", (level(), dungeons_count()))
check(T9.SimulationLevelCap(20) is True, "the level cap: held at level 20, the party is there")
play(w9, YOU, 2)
check(level() == 20 and not dungeons_count().endswith("ready for 0 of 36 dungeons"),
      "the level cap: AllSet reads Brakka at 20 and the Dungeons tab is ready for some dungeons", (level(), dungeons_count()))
T9.SimulationLevelCap(None)
play(w9, YOU, 2)
check(level() == 60, "the level cap: with no level, everyone back at their own", level())
check(alone()[2].SimulationLevelCap(20) is True and World([dict(sp.world_members()[0])]).tests(YOU).SimulationLevelCap(20) is False,
      "the level cap: nothing to hold without the party")

# The self test alone with them: its Dungeons steps run on the held party, which comes back
wa, ga, Ta = alone()
ga.LOAD_TESTS().selfTest = None
wa.selftest(YOU)
wa.run(400)
lines = ga.LOAD_TESTS().SelfTestText(ga.LOAD_TESTS().selfTest).split("\n")
need = ["Pass Dungeons party: the simulated party held at level 20 or lower for the Dungeons tab",
        "Pass Dungeons party: the simulated players at their own levels again"]
check(all(l in lines for l in need) and any(l.startswith("Pass Dungeons tab: the simulated party is ready for at least one dungeon")
                                          for l in lines),
      "the self test alone: the Dungeons tab on the party held at level 20, ready for some dungeons, the levels back %r"
      % [l for l in lines if "Dungeons party" in l or "ready for" in l])

# 7. The saved party file is what the tests build now (run python scripts/simulated_party.py after changing it)
with open(sp.OUT, encoding="utf-8") as fh:
    check(fh.read() == sp.generate(), "AllSet-Tests/SimulatedParty.lua is what scripts/simulated_party.py builds now")
