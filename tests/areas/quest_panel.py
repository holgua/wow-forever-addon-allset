"""The quest panel (QuestPanel.lua): a quest of the party panel read beside it, your own from your own game, another
player's page from the one player the leader's AllSet names (W's page field: the leader's game language first, then the
party frames' order); every player's counts (the questCounts row), the states; the rows behind it (L language, C
questCounts, P questPage: Quests.lua, Items.lua) and the page memory (Cache.lua)

Run alone: python tests/run_tests.py quest_panel   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

# Holger, 11 Dec 2026 (refine/quest-panel/task.md): a click on a quest line opens it right of the party panel; your
# own quest at once from your game; another's "Checking..." and then that player's page; under each objective a line
# per player with the quest; the block Turned in / Not on quest / Offline / No AllSet; the last 20 pages kept.

BORIN, CIRA = "Borin Stonehand", "Cira Moonwhisper"
DEFIAS = dict(summary="Kill 10 Defias Pillagers and 6 Defias Looters, then return to Gryan Stoutmantle.",
              text="The Defias Brotherhood has moved into the hills.", choices=[(2000, 1), (2001, 1)],
              rewards=[], xp=1450, money=1250)
BANDANAS = dict(summary="Bring 15 Red Leather Bandanas to Scout Riell.", text="The Defias wear red bandanas.",
                choices=[], rewards=[(2002, 1)], xp=900, money=200)
BANDANAS_DE = dict(summary="Bringt 15 rote Lederkopftücher zu Späher Riell.", text="Die Defias tragen rote Kopftücher.",
                   choices=[], rewards=[(2002, 1)], xp=900, money=200)


def quest_party(lead_locale=None, borin_quests=True):
    p = party()
    p[0]["quests"] = [(135, 18, False), (103, 19, False)]
    p[0]["quest_objs"] = {135: [("Defias Pillager slain", 3, 10), ("Defias Looter slain", 6, 6)]}
    p[0]["quest_pages"] = {135: DEFIAS}
    if lead_locale:
        p[0]["locale"] = lead_locale
    p[1]["quests"] = [(135, 18, False), (214, 18, False)] if borin_quests else [(135, 18, False)]
    p[1]["quest_objs"] = {135: [("Defias Pillager slain", 7, 10), ("Defias Looter slain", 2, 6)],
                          214: [("Red Leather Bandana", 4, 15)]}
    p[1]["quest_pages"] = {214: BANDANAS}
    p[2]["quests"] = [(135, 18, False), (214, 18, False)]
    p[2]["quest_objs"] = {135: [("Getöteter Defiasplünderer", 10, 10), ("Getöteter Defiasräuber", 6, 6)],
                          214: [("Rotes Lederkopftuch", 9, 15)]}
    p[2]["quest_pages"] = {214: BANDANAS_DE}
    p[2]["locale"] = "deDE"
    return p


def world(**kw):
    return settled_in(World(quest_party(**kw)))


def settled_in(w):
    """Every member logs in, the leader checks the group and its rows settle"""
    for n in w.clients:
        w.fire(n, "PLAYER_ENTERING_WORLD", True, False)
    w.check(LEAD); w.settle(); w.run(70)
    return w


def model(w, qid):
    g = w.g(LEAD)
    return g.PR.QuestPanelModel(qid, g.PR.PartyPanelPlayers())


def counts(w, qid, name, obj=1):
    m = model(w, qid)
    o = m.objectives[obj]
    for p in o.players.values():
        if p.name == name:
            return (p.have, p.need, bool(p.done))
    return None


def states(w, qid):
    return {s.key: s.text for s in model(w, qid).states.values()}


def sent_by(w, start, name=None, kind=None, item=None):
    out = []
    for sender, m, _ in w.sent[start:]:
        k, t = wire(m)
        if (name is None or sender == name) and (kind is None or k == kind) and (item is None or t.get("item") == item):
            out.append((sender, k, t))
    return out


def pages_named(w, start):
    """The page each of the leader's W messages names, the ones that name none left out"""
    return [t.get("page") for _, _, t in sent_by(w, start, LEAD, "W") if t.get("page")]


def set_page(w, name, qid, page):
    """This quest's page in this player's game from now on"""
    lua = w.clients[name]
    w.g(name).QUEST_PAGES[qid] = lua.table_from(
        {k: lua.table_from([lua.table_from(list(x)) for x in v]) if isinstance(v, list) else v for k, v in page.items()})


def kill(w, name, qid, have, obj=1):
    w.g(name).QUEST_OBJS[qid][obj][2] = have
    w.fire(name, "QUEST_LOG_UPDATE")


# ---------------------------------------------------------------------------------------------------------------------
# Unit: the language, counts and page rows, read and decoded
# ---------------------------------------------------------------------------------------------------------------------
w = world()
g, gb, gc = w.g(LEAD), w.g(BORIN), w.g(CIRA)
check_eq(g.PR.ReadLanguage(), "enUS", "language row: the game's locale")
check_eq(gc.PR.ReadLanguage(), "deDE", "language row: a German game's locale")
dl = g.PR.DecodeLanguage("deDE")
check(dl.known and dl.lang == "deDE", "language row: decoded")
check(not g.PR.DecodeLanguage("unknown-api").known, "language row: unknown when the game didn't say")
check_eq(gb.PR.ReadQuestCounts(), "135:7/10.2/6,214:4/15", "questCounts row: every quest in the log, each objective's counts")
dq = g.PR.DecodeQuestCounts("135:7/10.2/6,214:4/15")
check(dq.known and dq.quests[135][2].have == 2 and dq.quests[135][2].need == 6 and dq.quests[214][1].need == 15,
      "questCounts row: decoded per quest and objective")
check(not g.PR.DecodeQuestCounts("unknown").known, "questCounts row: unknown when the game didn't say")
raw = gc.PR.ReadQuestPage(214)
dp = g.PR.DecodeQuestPage(raw)
check(dp.known and dp.id == 214 and dp.summary == BANDANAS_DE["summary"] and dp.text == BANDANAS_DE["text"]
      and dp.objectives[1].need == 15 and dp.objectives[1].name == "Rotes Lederkopftuch" and dp.rewards[1].id == 2002
      and dp.xp == 900 and dp.money == 200, "questPage row: the page read and decoded, the objective without its count")
check(gc.PR.ReadQuestPage(176) is None, "questPage row: nothing for a quest not in the log")
sel = gc.QUEST_SELECTED
gc.PR.ReadQuestPage(214)
check(gc.QUEST_SELECTED == sel, "questPage row: the quest log's selection put back")
tricky = dict(BANDANAS, summary="Bring 3; say |cffff0000hi|r ^ * ~ now", text="Line one\nLine two")
set_page(w, BORIN, 214, tricky)
dt = g.PR.DecodeQuestPage(gb.PR.ReadQuestPage(214))
check(dt.summary == "Bring 3; say hi ^ * ~ now" and dt.text == tricky["text"] and ";" not in gb.PR.ReadQuestPage(214)
      and "|" not in gb.PR.ReadQuestPage(214),
      "questPage row: ; ^ * ~ and line breaks travel escaped and come back, another player's colour codes don't", dt.summary)
check_eq(g.PR.DecodeQuestPage(gb.PR.ReadQuestPage(214), True).summary, tricky["summary"],
         "questPage row: your own page keeps the text as your game gave it")
set_page(w, BORIN, 214, BANDANAS)

# The page memory: the last 20 pages, by quest ID
for i in range(1, 23):
    g.PR.KeepQuestPage({"known": True, "id": 1000 + i}, "g" + str(i), "P" + str(i))
check(g.PR.KeptQuestPage(1001) is None and g.PR.KeptQuestPage(1002) is None and g.PR.KeptQuestPage(1003) is not None
      and g.PR.KeptQuestPage(1022).name == "P22", "page memory: the last 20 pages kept, the oldest dropped")
g.PR.KeepQuestPage({"known": True, "id": 1003}, "g3", "P3")
g.PR.KeepQuestPage({"known": True, "id": 1023}, "g23", "P23")
check(g.PR.KeptQuestPage(1003) is not None and g.PR.KeptQuestPage(1004) is None,
      "page memory: a page kept again counts as the newest")

# ---------------------------------------------------------------------------------------------------------------------
# Integration
# ---------------------------------------------------------------------------------------------------------------------
# Nothing of C and P while the panel is closed: no row, no fingerprint
start = len(w.sent)
play(w, LEAD, 60)
fp_cp = [t for _, k, t in sent_by(w, 0) if k in ("H", "F") and any(x in t.get("fingerprints", {})
                                                                   for x in ("questCounts", "questPage"))]
check(not sent_by(w, 0, item="questCounts") and not sent_by(w, 0, item="questPage") and not fp_cp,
      "quest panel closed: no questCounts or questPage row and no fingerprint of them sent")

# Your own quest: drawn at once from your game, nothing asked of anybody for its page
g.PR.ShowPartyPanel(); play(w, LEAD, 2)
# The sender (once the party panel has the quest lists): the leader's language first, then the party frames' order; online, with AllSet and the quest in the log
guids = w.clients[LEAD].table_from([w.g(n["name"]).PR.myGUID for n in w.members if n.get("addon") and n["name"] in w.clients])
check_eq(g.PR.QuestPageSender(214, guids), gb.PR.myGUID, "sender: English leader, Borin (English) sends")
check(g.PR.QuestPageSender(176, guids) is None, "sender: nobody for a quest nobody has")

start = len(w.sent)
g.PR.ToggleQuestPanel(135)
m = model(w, 135)
check(m.page is not None and m["from"] is None and m.status is None and m.buttons.on,
      "your quest: its page at once from your own game, the buttons on")
check_eq(counts(w, 135, "Arin Lightbringer"), (3, 10, False), "your quest: your own counts at once")
# Share and Abandon on your own quest: Share to the group with the quest log's selection put back, Abandon behind the
# game's own confirmation
sel, qpf = g.QUEST_SELECTED, g.AllSetQuestPanel
qpf.share.sc.OnClick(qpf.share, "LeftButton")
check(g.QUEST_SELECTED == sel, "your quest: Share puts the quest log's selection back")
qpf.abandon.sc.OnClick(qpf.abandon, "LeftButton")
check_eq(lua_list(g.QUEST_ACTIONS), ["share 135", "abandon 135", "popup ABANDON_QUEST The Defias Brotherhood"],
         "your quest: Share shares it, Abandon asks the game's confirmation")
play(w, LEAD, 4)
pages_asked = pages_named(w, start)
check(not pages_asked and not sent_by(w, start, item="questPage"), "your quest: no page asked, none sent %r" % pages_asked)
check_eq((counts(w, 135, BORIN), counts(w, 135, CIRA)), ((7, 10, False), (10, 10, True)),
         "your quest: every player's counts come (Cira done)")
check(g.AllSetQuestPanel.IsShown(g.AllSetQuestPanel) and g.PR.QuestPanelShows() == 135, "your quest: the panel shows it")
# Holger, 22 Dec 2026: it opened under the window's side tabs; it docks beyond them
_reach = g.PR.WindowTabsReach(g.PR.partyPanel)
check(_reach > 0, "your quest: the party panel's side tabs have a reach %r" % _reach)
_pt = g.AllSetQuestPanel.GetPoint(g.AllSetQuestPanel)
check(_pt is not None, "your quest: the panel is placed")

# Another player's quest: Checking..., then the page from the one player named
start = len(w.sent)
g.PR.ToggleQuestPanel(214)
check_eq(model(w, 214).status, "Checking...", "another's quest: Checking... until the page is here")
check(not model(w, 214).buttons.on, "another's quest: the buttons greyed out")
# Abandon, Share and Track show no tooltip: the list says so, so the self test's hover sweep doesn't expect one
check(all(g.PR.mouseListed[b].tip(b) is False for b in (qpf.abandon, qpf.share, qpf.track)),
      "quest panel: Abandon, Share and Track are listed with no tooltip")
play(w, LEAD, 4)
ws = pages_named(w, start)
bshort = gb.PR.ShortId(gb.PR.myGUID)
check(ws and all(p == "214:" + bshort for p in ws), "another's quest: the W names one sender, Borin %r" % ws)
pages = sent_by(w, start, item="questPage")
check(pages and all(s == BORIN for s, _, _ in pages), "another's quest: only Borin sends the page %r"
      % sorted({s for s, _, _ in pages}))
m = model(w, 214)
check(m.page is not None and m["from"] == BORIN and m.page.summary == BANDANAS["summary"],
      "another's quest: Borin's page, Text from Borin's game")

# A kill moves the bar within 2 s
kill(w, BORIN, 214, 5)
play(w, LEAD, 2.5)
check_eq(counts(w, 214, BORIN), (5, 15, False), "a kill: Borin's count on the quest panel within 2 s")

# Motion: the bar glides to its new length and lands there (Motion.lua)
f = g.AllSetQuestPanel
line = f.lines["items"]["obj:1:" + gb.PR.myGUID]
widths = []
kill(w, BORIN, 214, 11)
for _ in range(36):                      # a row asked for goes out at most every 6 s (Comm.lua): the kill before was 3 s ago
    play(w, LEAD, 0.25)
    widths.append(round(line.fill.w, 2))
end_w = round(line.barW * 11 / 15, 2)
check(widths[-1] == end_w and any(round(line.barW * 5 / 15, 2) < x < end_w for x in widths)
      and widths == sorted(widths), "motion: Borin's bar glides from 5/15 to 11/15 and lands %r" % widths)

# Holger, 11 Dec 2026: the bars sit right so a first and last name stay on one line, the count column holds 999/999
check(line.text.w >= 130 and line.count.w >= 48 and line.barW >= 80,
      "a player's line: name %r, count %r wide, bar %r long" % (line.text.w, line.count.w, line.barW))

# Messages: about 24 a minute or fewer while it is open, a kill every 10 s
start, t0 = len(w.sent), w.now
for i in range(6):
    kill(w, CIRA, 214, 10 + i)
    play(w, LEAD, 10)
n = len(w.sent) - start
check(n <= 24 * (w.now - t0) / 60 + 2, "quest panel open, a kill every 10 s: %d messages in %d s" % (n, w.now - t0))

# The sender goes offline: the next one sends
start = len(w.sent)
w.members[1]["online"] = False; w.sync_roster(); w.fire(LEAD, "UNIT_CONNECTION", "party1", False)
play(w, LEAD, 4)
ws = pages_named(w, start)
cshort = gc.PR.ShortId(gc.PR.myGUID)
check(ws and ws[-1] == "214:" + cshort, "sender offline: the next one, Cira, is named %r" % ws)
check_eq(states(w, 214).get("offline"), "Offline: Borin Stonehand, Eli Dawnshade", "sender offline: in the Offline line")
w.members[1]["online"] = True; w.sync_roster(); w.fire(LEAD, "UNIT_CONNECTION", "party1", True)
play(w, LEAD, 4)

# A turn-in moves the player to "Turned in"
cl = w.clients[CIRA]
gc.QUESTS = cl.table_from([cl.table_from({"id": 135, "level": 18, "ready": False})])
w.fire(CIRA, "QUEST_TURNED_IN", 214, 900, 200); w.fire(CIRA, "QUEST_REMOVED", 214)
play(w, LEAD, 4)
check(CIRA in (states(w, 214).get("turnedIn") or "") and counts(w, 214, CIRA) is None,
      "a turn-in: Cira in Turned in, no longer under the objective %r" % states(w, 214))

# Bug (Holger's game, 11 Dec 2026, 282-alpha): lines freed after a turn-in kept their name's and count's channels, so the
# line reused for "Turned in: ..." drew a player's name, a bar and "1/1" over it, wrapped at the name column's width
pool_names = g.PR.Motion.Target
leaked = [k for k in ("q:obj:1:" + gc.PR.myGUID + ":name", "q:obj:1:" + gc.PR.myGUID + ":count")
          if pool_names(g.AllSetQuestPanel, k, "text") is not None]
check(not leaked, "a turn-in: the leaving player's name and count channels are forgotten %r" % leaked)
for key, r in g.AllSetQuestPanel.lines["items"].items():
    if str(key).startswith("state:") and r.shown:
        check(not r.track.shown and not r.fill.shown and not r.count.shown and (r.text.w or 0) > 200,
              "a state line (%s) is a text line: no bar, no count, the sheet's width (%r)" % (key, r.text.w))

# Clicking the same quest again closes it; the watch stops naming a page
g.PR.ToggleQuestPanel(214)
start = len(w.sent)
play(w, LEAD, 35)
check(not g.PR.QuestPanelShows() and not pages_named(w, start),
      "closed: no page named any more")
g.PR.HidePartyPanel()

# Switching quests (Holger's game, 11 Dec 2026): a line of the quest before never stays drawn: every line in the pool is
# hidden and holds no text
w3 = world(); g3 = w3.g(LEAD)
g3.PR.ShowPartyPanel(); play(w3, LEAD, 2)
g3.PR.ToggleQuestPanel(214); play(w3, LEAD, 0.4)
g3.PR.ToggleQuestPanel(135); play(w3, LEAD, 0.5)
g3.PR.ToggleQuestPanel(214)
stale = [str(r.lastKey) for r in g3.AllSetQuestPanel.lines["pool"].values() if r.shown or (r.text.GetText(r.text) or "") != ""]
check(not stale and g3.AllSetQuestPanel.lines["pool"], "switching quests: no line of the quest before stays drawn %r" % stale)

# A German leader: Cira (German) sends, though Borin comes first in the frames
w2 = world(lead_locale="deDE")
g2 = w2.g(LEAD)
g2.PR.ShowPartyPanel(); play(w2, LEAD, 2)
start = len(w2.sent)
g2.PR.ToggleQuestPanel(214)
play(w2, LEAD, 4)
ws = pages_named(w2, start)
c2 = w2.g(CIRA).PR.ShortId(w2.g(CIRA).PR.myGUID)
check(ws and all(p == "214:" + c2 for p in ws), "German leader: Cira, in the leader's language, is named %r" % ws)
check(model(w2, 214)["from"] == CIRA and model(w2, 214).page.summary == BANDANAS_DE["summary"],
      "German leader: Cira's German page")

# The page kept: opened again later, it shows at once, nobody asked
g2.PR.ToggleQuestPanel(214); play(w2, LEAD, 2)
start = len(w2.sent)
g2.PR.ToggleQuestPanel(214)
check(model(w2, 214).page is not None and model(w2, 214).status is None, "page kept: shows at once when opened again")

# An older AllSet: no W page field and no language item; it ignores both and still answers
w3 = World(quest_party())
cb = w3.clients[BORIN]
cb.execute("""
for i, it in ipairs(PR.ITEMS) do if it.name == "language" then table.remove(PR.ITEMS, i); break end end
PR.IndexItems()
local w = PR.MESSAGE_BY_TYPE.W.fields
if w[#w][1] == "page" then table.remove(w) end
""")
settled_in(w3)
g3 = w3.g(LEAD)
g3.PR.ShowPartyPanel(); play(w3, LEAD, 2)
g3.PR.ToggleQuestPanel(214)
play(w3, LEAD, 6)
check(g3.PR.Get(w3.g(BORIN).PR.myGUID, "allset.state") == "yes" and g3.PR.Row(w3.g(BORIN).PR.myGUID, "language") is None,
      "older AllSet: answers with no language row")
m3 = model(w3, 214)
check(m3["from"] == CIRA, "older AllSet: never named, the page comes from Cira (%r)" % (m3["from"],))

# A page split into parts never cuts a letter of more than one byte (a German page)
cut = w.clients[BORIN].eval("""function()
    local value = string.rep("Kopftücher für Späher, ", 30)
    local msgs = PR.RowMessages("questPage", { fp = "abcdef", value = value })
    local joined, bad = "", 0
    for _, m in ipairs(msgs) do
        local part = m:match("^I;[^;]*;[^;]*;[^;]*;[^;]*;[^;]*;(.*)$") or ""
        if part:byte(1) and part:byte(1) >= 128 and part:byte(1) < 192 then bad = bad + 1 end
        joined = joined .. part
    end
    return #msgs, bad, joined == value
end""")()
check(cut[0] > 1 and cut[1] == 0 and cut[2], "rows in parts: a German page cut between letters, whole again %r" % (cut,))


# Motion on and motion off end the same: the quest panel's lines, texts, places and bars
SNAP = """function()
    local f, out = AllSetQuestPanel, {}
    for key, r in pairs(f.lines.items) do
        if r.shown then
            out[#out + 1] = table.concat({ key, tostring(r.text:GetText()), tostring(r.drawnY),
                tostring(math.floor((r.fill.w or 0) * 100 + 0.5)), tostring(r.count.shown and r.count:GetText() or "") }, "|")
        end
    end
    table.sort(out)
    return table.concat(out, "#")
end"""


def session(motion):
    sw = world()
    sg = sw.g(LEAD)
    sg.PR.SetSetting("motion", motion)
    sg.PR.ShowPartyPanel(); play(sw, LEAD, 2)
    sg.PR.ToggleQuestPanel(214); play(sw, LEAD, 4)
    kill(sw, BORIN, 214, 9); play(sw, LEAD, 1)
    kill(sw, CIRA, 214, 12); play(sw, LEAD, 4)
    sg.PR.ToggleQuestPanel(135); play(sw, LEAD, 4)
    return sw.clients[LEAD].eval(SNAP)()


on, off = session(True), session(False)
check(on == off and on.count("#") > 5, "motion on and motion off end the same %r"
      % ([x for x in on.split("#") if x not in off.split("#")][:3],))

# ---------------------------------------------------------------------------------------------------------------------
# A dungeon's quest shows its quest giver, whichever window opened it (23 Dec 2026); a reward the game hasn't loaded reads
# "Loading..." until it has its name (until 356-alpha an equippable one, whose slot is known at once, stayed "Loading..."
# for the session)
# ---------------------------------------------------------------------------------------------------------------------
w = world()
g = w.g(LEAD)
g.NAMED_ITEMS[2000] = w.clients[LEAD].table_from(["Defias Boots", 2, "INVTYPE_FEET", 4, 2, "Leather"])
g.NAMED_LATE[2000] = True
g.PR.ShowPartyPanel()
w.run(1)
g.PR.ToggleQuestPanel(135)
w.run(1)
check_eq(model(w, 135).choices[1].name, "Loading...", "rewards: an item the game hasn't loaded reads Loading...")
g.NAMED_LATE[2000] = None
g.PR.RefreshQuestPanel()
check_eq(model(w, 135).choices[1].name, "Defias Boots", "rewards: named once the game has loaded it")
check(model(w, 135).giver is None, "quest giver: none for a quest that isn't a dungeon's")
check_eq(list(model(w, 214).giver.values())[0], "Scout Riell", "quest giver: a dungeon's quest from the party panel says who gives it")
check(g.PR.QuestPanelShows() == 135 and g.PR.QuestPanelShows(g.AllSetPartyPanel) == 135 and g.PR.QuestPanelShows(g.AllSetDungeonPanel) is None,
      "quest panel: opened from the party panel, not the Dungeons tab")
g.PR.CloseQuestPanel(g.AllSetDungeonPanel)
check_eq(g.PR.QuestPanelShows(), 135, "quest panel: the Dungeons tab closes only its own")

# ---------------------------------------------------------------------------------------------------------------------
# A W message that asks for the page of a quest ID the game doesn't have: its functions raise an error on a number above
# 2147483647, as the mock's does here, and this player's own rows are read all the same
# ---------------------------------------------------------------------------------------------------------------------
w = world()
borin = w.clients[BORIN]
borin.execute("""local get = C_QuestLog.GetLogIndexForQuestID
C_QuestLog.GetLogIndexForQuestID = function(id)
    if id > 2147483647 then error("integer overflow attempting to store " .. id) end
    return get(id)
end""")
_a, _b = w.guid(LEAD)[-8:], w.guid(BORIN)[-8:]
for _id in ("2147483648", "9" * 200):
    ok = borin.eval("function(t) return (pcall(PR.OnAddonMessage, t, 'PARTY')) and (pcall(PR.RefreshOwnRows)) end")(
        "W;3;%s;%s;CP;%s:%s" % (_a, _b, _id, _b))
    check(ok, "watch: a quest ID of %d digits that the game doesn't have raises no error" % len(_id))
