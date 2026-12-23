"""Performance: memory over a long evening (200 joins in a raid of 10)

Run alone: python tests/run_tests.py memory   (the harness: tests/harness.py)
The raid of 40's garbage and details panel work are in memory_raid.py (split on 8 Dec 2026 so the parallel runner and
GitHub's two test jobs balance: 27 s alone before, the longest file of the suite, 21 s now)
"""
from harness import *  # noqa: F401,F403

# P7. Memory: 200 players come and go over a long evening; memory and saved variables stay small
# (a raid of 10: every joiner's AllSet now checks the group and takes every row, which a raid of 40 makes slow to simulate
# 200 times; the leader's memory per join is what is measured)
_p7 = big_raid()[:10]
_p7[0]["new_rules"] = True              # AllSet's own rules: joiners with nothing in their bags have red rows
wp7 = World(_p7, raid=True)
wp7.require(RL, LONG[0]); wp7.slash(RL, ""); wp7.run(15)
g7 = wp7.g(RL)


def churn(w, rounds, base):
    for r in range(rounds):
        gone = w.members.pop(1)
        w.clients.pop(gone["name"], None)
        m = dict(name="Joiner %03d Lastname" % (base + r), cls="MAGE", addon=True, addons={LONG[0]: "loaded"}, online=True,
                 guid="Player-2-%08d" % (base + r))
        w.members.append(m)
        add_client(w, m["name"])
        w.fire(RL, "GROUP_ROSTER_UPDATE")
        w.fire(m["name"], "GROUP_JOINED")
        w.run(12)


# Collected every 20 joins, as the game's garbage collector runs all the time: 160 joins without a collection pile up
# enough short-lived strings to double Lua's string table (8192 slots, 32 KB more, which a collection never gives
# back), a one-off of the test's heap, not memory AllSet keeps per join (found when SelfTest.lua added its strings)
# The fake chat frame (PRINTS in the mock) kept every chat line, one "has AllSet" line per join, 100 bytes each; the
# game's chat frame keeps a few hundred lines and drops the oldest. Those lines, not AllSet, pushed the string table
# over 8192 slots on the last joins (4 Dec 2026, when the "Worn out at level" strings were added), so the log is
# emptied before each collection: what is measured is AllSet's memory.
CLEAR_CHAT = "for i = #PRINTS, 1, -1 do PRINTS[i] = nil end"
for r in range(0, 40, 20):
    churn(wp7, 20, r); wp7.clients[RL].execute(CLEAR_CHAT); g7.collectgarbage("collect")
# Lua's string table doubles once its strings outnumber its slots and shrinks again only below a quarter: a one-off
# 32 KB step whenever AllSet's own strings sit near a power of two (4 Dec 2026: removing the character tab moved them
# there). Grown before the first count, as a long session grows it, so the budget measures what joins keep
wp7.clients[RL].execute("local t = {} for i = 1, 20000 do t[i] = 'warm-' .. i end t = nil")
for _ in range(6):
    g7.collectgarbage("collect")        # each collection halves a table less than a quarter full, until it isn't
# The collections can halve it below what a session keeps: 20 more joins grow it back before the first count (5 Dec 2026:
# with the badges back, a badge on every group frame, the string table sat a step below after them and grew 64 KB in the
# first 20 joins counted; without the warm-up joins add 0.5 KB, and the 140 joins after that step added 0.3 KB)
churn(wp7, 20, 40); wp7.clients[RL].execute(CLEAR_CHAT); g7.collectgarbage("collect")
kb1 = g7.collectgarbage("count")
for r in range(60, 220, 20):
    churn(wp7, 20, r); wp7.clients[RL].execute(CLEAR_CHAT); g7.collectgarbage("collect")
# Counted the same way as kb1 (5 Dec 2026, one game.items map in place of five): how many strings live at once between
# two collections depends on when the collector runs, so the joins can double the string table twice (96 KB) and a
# collection halves it only once. Collected until it stops shrinking, kb2 is what the joins keep, as kb1 is.
for _ in range(6):
    g7.collectgarbage("collect")
kb2 = g7.collectgarbage("count")
players = len(list(g7.PR.players.keys()))
check(players <= 10, "memory: only players in the group are kept (%d)" % players)
check(kb2 - kb1 < 32, "memory: 160 more joins add less than 32 KB (%.1f KB)" % (kb2 - kb1))
db = dict(g7.AllSetDB.items())
check(sorted(db.keys()) == ["format", "memory", "settings", "window"]
      and set(dict(db["settings"].items()).keys()) <= {"requiredAdded", "requiredRemoved"}
      and len(lua_list(db["settings"].requiredAdded)) <= 10
      and not list(db["window"].keys()) and not list(db["memory"].keys()),
      "saved variables: the format and the leader's change to the required list, nothing else", lua_plain(db))

# The party panel (PartyPanel.lua, 9 Dec 2026): its tick, with every player of a party of 5 read from the game into the
# cache, makes less than 3 KB of garbage, as the details panel's; a player's change redraws that column for about what
# the details panel's redraw of the same change costs (the model is the same, DetailsPanelModel), plus 3 KB
wpm = World(details_party())
for n in wpm.clients:
    wpm.fire(n, "PLAYER_ENTERING_WORLD", True, False)
wpm.check(LEAD); wpm.settle(); wpm.run(70)
gpm = wpm.g(LEAD)
fpm = gpm.AllSetPartyPanel
gpm.PR.ShowPartyPanel(); play(wpm, LEAD, 10); wpm.run(40)
fpm.Tick(); fpm.Tick()


def garbage(fn, n):
    gpm.collectgarbage("collect"); gpm.collectgarbage("stop")
    k = gpm.collectgarbage("count")
    for i in range(n):
        fn(i)
    kb = (gpm.collectgarbage("count") - k) / n
    gpm.collectgarbage("restart")
    return kb


kb = garbage(lambda i: fpm.Tick(), 60)
check(kb < 3, "garbage: a party panel tick makes less than 3 KB (%.2f KB)" % kb)


def level_up(i):
    wpm.members[1]["level"] = 22 + i
    wpm.sync_roster(frames=False)


base = garbage(level_up, 10)                 # the roster scan alone
# The party panel moves (value change animations, 9 Dec 2026): a change starts the texts it changes moving (the level,
# the quests' colours), which take their glyphs and channels from pools that grow on the first changes and are reused
# after. Warmed up first; each level-up's motion lands before the next (in the game they are minutes apart).
for i in range(3):
    level_up(50 + i); fpm.Tick(); gpm.PR.Motion.Settle()
party_kb = garbage(lambda i: (level_up(10 + i), fpm.Tick(), gpm.PR.Motion.Settle()), 10) - base
gpm.PR.HidePartyPanel()
gpm.PR.ShowDetailsPanel(wpm.guid(BORIN)); play(wpm, LEAD, 2)
details_kb = garbage(lambda i: (level_up(20 + i), gpm.PR.RefreshDetailsPanel()), 10) - base
check(party_kb < details_kb + 3, "garbage: a level-up on the party panel (%.1f KB) at most 3 KB above the details "
      "panel's redraw of it (%.1f KB)" % (party_kb, details_kb))

# The bosses' texts (23 Dec 2026, Holger: "we can't keep all of the in memory all the time"): an add-on of their own that the
# first boss clicked loads. 125 KB of stand-in texts, what about 265 bosses need, against a folder with none: the same
# memory at login, on the Dungeons tab, with a dungeon selected and a quest open; the texts' own size once with the first
# boss, nothing more with the bosses after it.
import tempfile  # noqa: E402

TEXT_KB = 125


def bosses_folder(at, kb):
    """An AllSet_Bosses with kb of texts for the 265 bosses, each text its own, and none for kb 0"""
    npcs = sorted({b.npc for d in gpm.PR.DUNGEON_RANGES.values() for b in gpm.PR.DungeonDetails(d.name).bosses.values()})
    each = kb * 1024 // (3 * len(npcs))
    text = lambda n, part: ("%s of %d. " % (part, n) + "They wait in the dark for whoever dares to come this way. " * 9)[:each - 1] + "."
    os.makedirs(at)
    with open(os.path.join(at, "AllSet_Bosses.toc"), "w") as fh:
        fh.write("## LoadOnDemand: 1\n\nBossTexts.lua\n")
    with open(os.path.join(at, "BossTexts.lua"), "w") as fh:
        fh.write("AllSet.Data.SetBossTexts({\n" + "".join(
            '[%d] = { title = "Lord %d", story = "%s", fight = "%s", place = "%s" },\n' % (n, n, *(text(n, p) for p in ("Story", "Fight", "Place")))
            for n in npcs if kb) + "})\n")
    return at


def boss_memory(folder):
    """KB in use, collected: at login; a dungeon selected and a quest seen; its first boss open; its bosses all seen"""
    w = World([dict(party()[0], bosses=folder)])
    g, out = w.g(LEAD), []
    w.fire(LEAD, "PLAYER_ENTERING_WORLD", True, False)
    w.run(10)
    dungeon_names(w.clients[LEAD])

    def click(frame):
        frame.sc.OnClick(frame, "LeftButton")
        play(w, LEAD, 1)

    def count():
        for _ in range(4):
            g.collectgarbage("collect")
        out.append(g.collectgarbage("count"))
    count()
    g.PR.Slash("dungeons")
    click(g.PR.DungeonPanelTiles()["Blackrock Depths (front)"])
    drawn = g.PR.DungeonDetailsDrawn()
    click(drawn.quests[1].click); click(drawn.quests[1].click)
    count()
    asked = len(g.LOADED_ON_DEMAND)
    click(drawn.bosses[1].click)
    told = sum(1 for t in g.AllSetBossPanel.sheet.texts.values() if t.head.shown)
    count()
    for n in range(2, len(list(drawn.model.bosses.values())) + 1):
        click(drawn.bosses[n].click)
    click(drawn.bosses[1].click)
    count()
    return out, (asked, len(g.LOADED_ON_DEMAND), told)


with tempfile.TemporaryDirectory() as _d:
    none, seen0 = boss_memory(bosses_folder(os.path.join(_d, "none"), 0))
    full, seen = boss_memory(bosses_folder(os.path.join(_d, "full"), TEXT_KB))
check_eq((seen0, seen), ((0, 1, 0), (0, 1, 3)), "memory: the bosses' texts load with the first boss clicked and show")
login, tab, first, all_ = (f - n for f, n in zip(full, none))
check(abs(login) < 2 and abs(tab) < 2, "memory: 125 KB of boss texts cost nothing at login, on the Dungeons tab or on a quest "
      "(under 2 KB)", (login, tab))
# 125 KB of letters, 100 KB of Lua's own around them: a table of four texts for each of 265 bosses, each text's header
check(TEXT_KB * 0.9 < first < TEXT_KB * 2, "memory: the first boss clicked costs the texts once (125 KB of them at most 250 KB)", first)
check(abs(all_ - first) < 4, "memory: every boss after it nothing more (under 4 KB)", (first, all_))
