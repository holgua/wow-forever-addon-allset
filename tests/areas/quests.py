"""The quest log: who has a quest ready to turn in and who turned it in (the quests and questList rows, the details
panel's Quests category and its tooltip)

Run alone: python tests/run_tests.py quests   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

# Holger, 7 Dec 2026: at a quest giver the leader sees who has turned in a quest and who still has one to turn in. Each
# player's AllSet sends quest IDs and levels only (the same in every language); the leader's game names them.
C = "Cira Moonwhisper"
GREEN = (0.38, 0.56, 0.22)
NEUTRAL = (0.4, 0.45, 0.5)      # blue-tinted gun metal #66737f (Holger, 8 Dec 2026; light gun metal #8a99a4 before)


def quest_party():
    p = party()
    p[2]["quests"] = ["Westfall", (65, 17, True), (135, 18, False), (153, 18, True), (103, 19, False), (151, 15, False),
                      (102, 15, True), (9, 14, False), "Elwynn Forest", (176, 24, False)]
    return p


# Unit: the decoders, the difficulty colours, the bar's rule
w = World(quest_party())
g = w.g(LEAD)
P = g.PR
q = P.DecodeQuests("3-12-35")
check((q.known, q.ready, q.log, q.max) == (True, 3, 12, 35), "quests: the inline value reads ready, in log and most")
check(not P.DecodeQuests("unknown").known and not P.DecodeQuests("3-12").known and not P.DecodeQuests(None).known,
      "quests: an unknown or broken value is unknown")
ql = P.DecodeQuestList("o135.18,r65.17,o9.?,t12.16.1796428860,t22.12.1796428800,x1.2,t5.3")
check(ql.known and [(e.id, e.level) for e in ql.open.values()] == [(135, 18), (9, None)]
      and [(e.id, e.level) for e in ql.ready.values()] == [(65, 17)]
      and [(e.id, e.level, e.at) for e in ql.turnedIn.values()] == [(12, 16, 1796428860), (22, 12, 1796428800)],
      "quests: the list reads open, ready and turned-in quests in the row's order; an unknown level is none, an entry "
      "it doesn't know or a turn-in without its time is left out")
check(not P.DecodeQuestList("unknown").known and P.DecodeQuestList("").known, "quests: an empty list is known, empty")
D = P.QuestDifficulty
check([D(lv, 19) for lv in (24, 23, 22, 21, 17, 16, 14, 13, 5)] == ["impossible", "verydifficult", "verydifficult", "difficult",
                                                                    "difficult", "standard", "standard", "trivial", "trivial"]
      and D(1, 5) == "standard" and D(51, 60) == "trivial" and D(52, 60) == "standard" and D(None, 19) is None,
      "quests: difficulty as the game colours it: red from 5 levels above, orange 3 or 4, yellow within 2, green, grey "
      "at the grey level (19: 13 and below; 60: 51 and below)")
check(g.LOAD_TESTS().BarFault("12/35", 0, 35, 3, 9) is None and g.LOAD_TESTS().BarFault("12/35", 0, 35, 3) is not None
      and g.LOAD_TESTS().BarFault("12/35", 0, 35, 12) is None,
      "quests: the self test reads the Quest log bar: the ready quests and the tail after them fill it as far as the log")

# The rows on Cira's client: the log without headers, hidden quests and the quests of the most it holds
for n_ in w.clients:
    w.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
w.run(4)
gc = w.g(C)
check(gc.PR.OwnRow("quests").value == "3-8-35", "quests: Cira's inline value: 3 ready, 8 in her log, 35 at most: %s"
      % gc.PR.OwnRow("quests").value)
check(gc.PR.OwnRow("questList").value == "r65.17@1436,o135.18@1436,r153.18@1436,o103.19@1436,o151.15@1436,r102.15@1436,"
                                        "o9.14@1436,o176.24@1429",
      "quests: the list: each quest's ID and level in the log's order, r ready, o open, then its header's map (Westfall "
      "1436, Elwynn Forest 1429): %s"
      % gc.PR.OwnRow("questList").value)
w.check(LEAD)
ans = [m for s_, m, _ in w.sent if is_answer(m) and s_ == C][-1]
check(fps_of(ans).get("quests") == "3-8-35" and len(fps_of(ans).get("questList", "")) == 6,
      "quests: the counts travel inline in the answer, the list as a fingerprint")
cira = w.guid(C)
check(g.PR.Row(cira, "questList") is None, "quests: the leader doesn't fetch the list in a check (on demand only)")

# The details panel: Quests after Consumables, one Quest log bar
g.PR.ShowDetailsPanel(cira)
w.run(1)
dp = w.details(LEAD)
check([x.split(":")[0] for x in dp["groups"]][-2:] == ["Quests", "Equipment"]
      and dp["rows"]["Quests/Quest log"] == "8/35",
      "quests: the Quests category after Consumables, before Equipment: %r" % dp["groups"])
check(dp["bars"]["Quests/Quest log"] == (3, 35, GREEN) and dp["tails"].get("Quests/Quest log") == 5,
      "quests: the bar filled green by the 3 ready of 35, the 5 open after them: %r %r"
      % (dp["bars"]["Quests/Quest log"], dp["tails"]))
# Nothing ready to turn in is nothing good to say: no grade, so the empty track is neutral, not green (Holger, 8 Dec 2026)
check(g.PR.Grade("questsReady", 0) is None and g.PR.Grade("questsReady", 1) == "good",
      "quests: the ready part is graded good only while a quest is ready: %r %r"
      % (g.PR.Grade("questsReady", 0), g.PR.Grade("questsReady", 1)))
tail = w.clients[LEAD].eval("""(function()
    local f = AllSetDetailsPanel
    for i = 1, f.drawnCount do
        local d = f.drawn[i]
        if d.kind == "row" and d.obj.bar and d.obj.bar.shown and d.obj.key:GetText() == "Quest log" then
            local t = d.obj.bar.tail
            return { shown = t.shown, r = t.r, g = t.g, b = t.b, texture = t.tex, atlas = t.atlasName }
        end
    end
end)()""")
check(tail is not None and tail.shown and (round(tail.r, 3), round(tail.g, 3), round(tail.b, 3)) == NEUTRAL
      and tail.texture is None and tail.atlas is None,
      "quests: the open quests a flat light gun metal tail (a colour, no texture), like the fill: %r" % (dict(tail.items()) if tail else None,))

# Bug fix (Holger's screenshot, 8 Dec 2026): a row's key sat at the row's top, 1 px above the centre of the 14 px bar beside
# it; every bar row's key is centred on its bar now (within half a pixel: the key's whole pixels)
off = w.clients[LEAD].eval("""(function()
    local f = AllSetDetailsPanel
    local worst, n = 0, 0
    for i = 1, f.drawnCount do
        local d = f.drawn[i]
        if d.kind == "row" and d.obj.bar and d.obj.bar.shown then
            local _, _, _, _, ky = d.obj.key:GetPoint()
            local _, _, _, _, by = d.obj.bar:GetPoint()
            local kh = math.ceil(d.obj.key:GetStringHeight() or 12)
            local diff = math.abs((ky - kh / 2) - (by - d.obj.bar:GetHeight() / 2))
            n = n + 1
            if diff > worst then worst = diff end
        end
    end
    return { worst = worst, n = n }
end)()""")
check(off.n >= 5 and off.worst <= 0.5,
      "quests: every bar row's key is centred on its bar, Quest log too: %r bars, off by %r px" % (off.n, off.worst))



def tip(world, viewer):
    t = world.g(viewer).DEBUG_HOVER("Quests/Quest log", "bar", "AllSetDetailsPanel", True)
    world.run(2)
    t = world.g(viewer).DEBUG_HOVER("Quests/Quest log", "bar", "AllSetDetailsPanel", True)
    return None if t is None else list(t.lines.values())


lines = tip(w, LEAD)
check(g.PR.Row(cira, "questList") is not None, "quests: the list fetched once the mouse is on the bar")
# one hover (13 Dec 2026): the count on the badge, gold headings, an empty section goes
check(lines == ["Quest log  8/35", " ", "Ready to turn in", "[15] Patrolling Westfall",
                "[17] The Defias Brotherhood", "[18] Red Leather Bandanas", " ", "Open", "[14] The Killing Fields",
                "[15] Poor Old Blanchy", "[18] The Defias Brotherhood", "[19] Keeper of the Flame",
                "[24] Wanted: \"Hogger\""],
      "quests: the tooltip: Ready to turn in, Open, a gap between them, each by level, no Recently turned in with none: %r"
      % lines)
cols = [tuple(round(x, 2) for x in c.values()) for c in g.SHOWN_TIP().colors.values()]
check(cols[lines.index("[24] Wanted: \"Hogger\"")] == (1, 0.1, 0.1) and cols[lines.index("[14] The Killing Fields")] == (0.25, 0.75, 0.25)
      and cols[lines.index("Open")] == (1, 0.82, 0)
      and cols[lines.index("[18] Red Leather Bandanas")] == (1, 1, 0) and cols[lines.index("[15] Poor Old Blanchy")] == (0.25, 0.75, 0.25)
      and cols[lines.index("Ready to turn in")] == (1, 0.82, 0),
      "quests: each quest in its difficulty colour for Cira's level 19 (red, yellow, green), the headings gold: %r" % cols)
g.HIDE_TIPS()

# Cira turns in The Defias Brotherhood: kept with when, and the leader's panel shows it within 2 s
w.run(30)
gc.QUESTS = w.clients[C].table_from([w.clients[C].table_from({"id": 135, "level": 18, "ready": False}),
                                     w.clients[C].table_from({"id": 153, "level": 18, "ready": True}),
                                     w.clients[C].table_from({"id": 103, "level": 19, "ready": False}),
                                     w.clients[C].table_from({"id": 151, "level": 15, "ready": False}),
                                     w.clients[C].table_from({"id": 102, "level": 15, "ready": True}),
                                     w.clients[C].table_from({"id": 9, "level": 14, "ready": False}),
                                     w.clients[C].table_from({"id": 176, "level": 24, "ready": False})])
w.fire(C, "QUEST_TURNED_IN", 65, 500, 0)
w.fire(C, "QUEST_REMOVED", 65)
kept = list(gc.PR.Setting("turnedIn")[cira].values())
check([(k.id, k.level, k.at) for k in kept] == [(65, 17, gc.GetServerTime())],
      "quests: a turn-in kept by character, with its level and the realm's time")
w.run(3)
dp = w.details(LEAD)
check(dp["rows"]["Quests/Quest log"] == "7/35",
      "quests: the leader's panel follows the turn-in within 3 s (quick): %s" % dp["rows"]["Quests/Quest log"])
w.run(125)
lines = tip(w, LEAD)
check(lines[:5] == ["Quest log  7/35", " ", "Recently turned in", "[17] The Defias Brotherhood  2 min ago", " "]
      and "[17] The Defias Brotherhood" not in lines[5:],
      "quests: the turned-in quest under Recently turned in, gone from Ready to turn in: %r" % lines)
g.HIDE_TIPS()

# The game fires QUEST_TURNED_IN before the log drops the quest: a read in between must not list it as ready as well as
# turned in (Holger, 10 Dec 2026); once the log has dropped it, it is just turned in
w.fire(C, "QUEST_TURNED_IN", 153, 500, 0)
w.run(3)
ql_ = gc.PR.OwnRow("questList").value
check(",t153." in ql_ and "r153." not in ql_ and "o153." not in ql_ and gc.PR.OwnRow("quests").value == "1-6-35",
      "quests: a quest turned in but still in the log is only turned in, not ready or open: %s" % ql_)
check(gc.PR.DecodeQuestList(ql_).turnedIn[1].id == 153 and all(q.id != 153 for q in gc.PR.DecodeQuestList(ql_).ready.values()),
      "quests: the decoded list has it turned in only")
gc.QUESTS = w.clients[C].table_from([q for q in gc.QUESTS.values() if q.id != 153])
w.fire(C, "QUEST_LOG_UPDATE")
w.run(3)
check(",t153." in gc.PR.OwnRow("questList").value and "153." not in gc.PR.OwnRow("questList").value.split(",t153.")[0],
      "quests: after the log drops it, still only turned in")

# Only the last 5 turn-ins, the latest first, the same quest once
for i, qid in enumerate((12, 22, 38, 9, 116, 22)):
    w.run(60)
    w.fire(C, "QUEST_TURNED_IN", qid, 100, 0)
kept = [k.id for k in gc.PR.Setting("turnedIn")[cira].values()]
check(kept == [22, 116, 9, 38, 12], "quests: the last 5 turn-ins kept, the latest first, a quest turned in again moved "
      "to the top: %r" % kept)
w.run(3)
check(gc.PR.OwnRow("questList").value.count(",t") == 5, "quests: the list sends the 5")

# Recently turned in is the last 24 hours (Holger, 10 Dec 2026: "a quest that has been turned in more than 24h ago, is
# not recently turned in anymore"): PR.QuestRecent by the realm's clock; the leader's clock 24 h less 150 s later, the
# three turn-ins of the last 2 min still recent, the two before them gone from the tooltip; all five still sent
now_ = g.GetServerTime()
check(P.QuestRecent(now_ - 24 * 3600 + 1) and not P.QuestRecent(now_ - 24 * 3600) and not P.QuestRecent(None),
      "quests: recent is less than 24 hours ago by the realm's clock")
w.run(3)
g.EPOCH = g.EPOCH + 24 * 3600 - 150
lines = tip(w, LEAD)
recent_ = lines[lines.index("Recently turned in") + 1:lines.index("Ready to turn in") - 1]
check(len(recent_) == 3 and all("23 h 5" in l_ for l_ in recent_)
      and P.RecentTurnIns(P.Row(w.guid(C), "questList")) == 3,
      "quests: turn-ins older than 24 hours leave Recently turned in, the last 3 stay with their times: %r" % recent_)
g.EPOCH = g.EPOCH + 3600
lines = tip(w, LEAD)
check("Recently turned in" not in lines and gc.PR.OwnRow("questList").value.count(",t") == 5,
      "quests: none within 24 hours: the section goes; the row still sends the 5: %r" % lines[:5])
g.EPOCH = g.EPOCH - 24 * 3600 + 150 - 3600
g.HIDE_TIPS()

# A saved list that isn't what AllSet wrote is checked like any setting
cs = w.clients[C]
cs.execute("""AllSetDB = { format = 1, memory = { turnedIn = { ["Player-1"] = { { id = 5, at = 10, level = "x" },
    { id = -1, at = 1 }, { id = 2.5, at = 1 }, "junk", { id = 7 }, { id = 8, at = 20, level = 12 } }, [3] = {} } } }
PR.LoadSettings()""")
saved_ = cs.eval("PR.Setting('turnedIn')")
got = {k: [(e.id, e.at, e.level) for e in v.values()] for k, v in saved_.items()}
check(got == {"Player-1": [(5, 10, None), (8, 20, 12)]},
      "quests: a saved turn-in without a whole ID or a time is dropped, a level that isn't a number left out: %r" % got)

# A German leader: the same IDs, the titles from the leader's own game; one it doesn't know yet is loaded
DE = {65: "Die Bruderschaft der Defias", 135: "Die Bruderschaft der Defias", 153: "Rote Lederkopftücher",
      103: "Hüter der Flamme", 151: "Die arme alte Blanchy", 9: "Die Todesfelder"}
pde = quest_party()
pde[0]["quest_titles"] = DE
pde[0]["quest_loadable"] = {102: "Westfall patrouillieren", 176: "Gesucht: \"Hogger\""}
wd = World(pde)
for n_ in wd.clients:
    wd.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
wd.run(4)
wd.check(LEAD)
gd = wd.g(LEAD)
gd.PR.ShowDetailsPanel(wd.guid(C))
wd.run(1)
first = gd.DEBUG_HOVER("Quests/Quest log", "bar", "AllSetDetailsPanel", True)
wd.run(1)
first = list(gd.DEBUG_HOVER("Quests/Quest log", "bar", "AllSetDetailsPanel", True).lines.values())
check("[15] Loading..." in first and "[18] Rote Lederkopftücher" in first,
      "quests: the leader's game names each quest in its own language; one it doesn't know yet is Loading...: %r" % first)
check(102 in list(gd.QUEST_LOADS.values()) and 176 in list(gd.QUEST_LOADS.values()),
      "quests: the leader's game is asked to load the quests it doesn't know")
wd.run(3)
later = list(gd.DEBUG_HOVER("Quests/Quest log", "bar", "AllSetDetailsPanel", True).lines.values())
check("[15] Westfall patrouillieren" in later and "[24] Gesucht: \"Hogger\"" in later,
      "quests: the titles appear once the game has loaded them: %r" % later)

# No quest log API: unknown, not an error
pn = quest_party()
pn[2]["no_questlog"] = True
wn = World(pn)
for n_ in wn.clients:
    wn.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
wn.run(4)
check(wn.g(C).PR.OwnRow("quests").value == "unknown-api" and wn.g(C).PR.OwnRow("questList").value == "unknown-api",
      "quests: without the game's quest log API both rows are unknown-api")
wn.check(LEAD)
wn.g(LEAD).PR.ShowDetailsPanel(wn.guid(C))
wn.run(1)
check(wn.details(LEAD)["rows"]["Quests/Quest log"] == "Unknown, the game didn't say",
      "quests: the leader's panel says the game didn't say")

# ---------------------------------------------------------------------------------------------------------------------
# The quest log's headers (Holger, 10 Dec 2026, refine/party-quest-filter/task.md): each quest goes out with the place
# of the header above it, read in the owner's language: a class name (male or female) as its class ID, a profession
# as its skill line (Cooking, First Aid, Fishing too), a zone or a dungeon as its map ID, any other header as nothing;
# the quest list row moved to key Q (z without the headers until then)
# ---------------------------------------------------------------------------------------------------------------------
check(P.ITEM_BY_NAME["questList"].key == "Q" and P.ITEM_BY_KEY["z"] is None,
      "headers: the quest list's key is Q (a new format, a new key), z retired")
ph = party()
ph[2]["quests"] = ["Westfall", (65, 17, True), "Druid", (5921, 16, False), "Cooking", (1102, 26, False),
                   "First Aid", (6624, 15, False), "Fishing", (1141, 10, False), "The Deadmines", (214, 22, False),
                   "Seasonal", (7045, 10, False), "Elwynn Forest", (176, 24, False)]
ph[2]["quests_done"] = [12, 135, 9999]
ph[1]["quests"] = [(135, 18, False), (65, 17, False), (12, 16, False), (5921, 16, False), (9999, 30, False)]
wh = World(ph)
for n_ in wh.clients:
    wh.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
wh.run(4)
gh = wh.g(C)
check(gh.PR.OwnRow("questList").value == "r65.17@1436,o5921.16:c11,o1102.26:p185,o6624.15:p129,o1141.10:p356,"
                                        "o214.22@291,o7045.10,o176.24@1429",
      "headers: a zone and a dungeon as their map, a class (Druid) as its ID, a profession (Cooking, First Aid, Fishing) "
      "as its skill line, Seasonal as nothing: %s" % gh.PR.OwnRow("questList").value)
# a German druid: the female class name is a class header too
gh.LOCALIZED_CLASS_NAMES_FEMALE = wh.clients[C].table_from({"DRUID": "Druidin"})
gh.QUESTS = wh.clients[C].table_from([wh.clients[C].table_from({"header": "Druidin"}),
                                      wh.clients[C].table_from({"id": 5921, "level": 16, "ready": False})])
gh.PR.ForgetQuestHeaders()
gh.PR.RefreshOwnRows("questList")
check(gh.PR.OwnRow("questList").value == "o5921.16:c11", "headers: a female class name (Druidin) places a class quest too: %s"
      % gh.PR.OwnRow("questList").value)
# a profession only the player's own skill window names (no C_TradeSkillUI): its skill line, ":p" when the game gives none
gh.C_TradeSkillUI = None
gh.C_SkillInfo = wh.clients[C].eval("""{ GetNumSkillLines = function() return 2 end, GetSkillLineInfo = function(i)
    if i == 1 then return { name = "Professions", isHeader = true, isAbandonable = false, skillID = 11 } end
    return { name = "Kochkunst", isHeader = false, isAbandonable = true, skillID = COOKING } end }""")
gh.QUESTS = wh.clients[C].table_from([wh.clients[C].table_from({"header": "Kochkunst"}),
                                      wh.clients[C].table_from({"id": 1102, "level": 26, "ready": False})])
gh.PR.ForgetQuestHeaders()
gh.PR.RefreshOwnRows("questList")
check(gh.PR.OwnRow("questList").value == "o1102.26:p", "headers: a profession only the skill window names: \":p\": %s"
      % gh.PR.OwnRow("questList").value)
gh.COOKING = 185
gh.PR.ForgetQuestHeaders()
gh.PR.RefreshOwnRows("questList")
check(gh.PR.OwnRow("questList").value == "o1102.26:p185", "headers: the skill window's own skill line: %s"
      % gh.PR.OwnRow("questList").value)

dq = P.DecodeQuestList("o176.18@1436,r5921.16:c11,o1102.26:p185,o12.?:p,o7.3,t65.17.1796428860,o8.4:x9")
o_ = {e.id: e for e in dq.open.values()}
r_ = {e.id: e for e in dq.ready.values()}
check(o_[176].map == 1436 and o_[176]["class"] is None and o_[176].prof is None and r_[5921]["class"] == "DRUID" and o_[1102].prof == 185
      and o_[12].prof == 0 and o_[12].level is None and o_[7].map is None and o_[7].prof is None
      and o_[8].map is None and list(e.at for e in dq.turnedIn.values()) == [1796428860],
      "headers: Q decoded: a map, a class (by its ID), a profession (its skill line, 0 when not known), a quest under no "
      "header, a place a newer AllSet writes (nothing), the turn-ins as before")
check(not P.DecodeQuestList("o1.2:c99").open[1]["class"], "headers: a class ID AllSet doesn't know places nothing")

# The done row (key D): which of the party's quests this player finished at any time (the game's completed flag), only
# for quests in the other players' quest lists this client holds, never one it is on itself
gb_ = wh.g("Borin Stonehand")
check(P.ITEM_BY_NAME["questsDone"].key == "D" and P.ITEM_BY_NAME["questsDone"].onDemand,
      "done: the done row is key D, on demand like the quest list")
check(gh.PR.OwnRow("questsDone").value == "", "done: Cira holds nobody's quest list yet: nothing to say")
wh.check(LEAD)
gl_ = wh.g(LEAD)
gl_.PR.ShowPartyPanel()
wh.run(8)
check(gh.PR.Row(wh.guid("Borin Stonehand"), "questList") is not None,
      "done: Borin's quest list, asked for by the leader's party panel, came to the whole group: Cira holds it too")
check(gh.PR.OwnRow("questsDone").value == "12,135,9999",
      "done: Cira finished 12, 135 and 9999 of Borin's (65 and 5921 she is on herself): %s" % gh.PR.OwnRow("questsDone").value)
dd = P.DecodeQuestsDone("65,176,214")
check(dd.known and sorted(dd.ids.keys()) == [65, 176, 214] and P.DecodeQuestsDone("").known
      and not P.DecodeQuestsDone("unknown").known, "done: decoded as a set of quest IDs, empty known, unknown not")
dr_ = gl_.PR.Row(wh.guid(C), "questsDone")
check(dr_ is not None and sorted(dr_.ids.keys()) == [12, 135, 9999],
      "done: the leader's panel holds Cira's done row: %r" % (sorted(dr_.ids.keys()) if dr_ else None))
