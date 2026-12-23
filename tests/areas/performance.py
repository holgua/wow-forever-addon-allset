"""Framerate and network: each player's AllSet samples its own framerate and world latency, Min, Avg and Max over the
last 15 minutes travel inline with the hellos (and within 2 s while watched), and the details panel's System category
shows them (Holger, 7 Dec 2026)

Run alone: python tests/run_tests.py performance   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

B = "Borin Stonehand"
GREEN_T, ORANGE_T, RED_T = (0.25, 0.9, 0.25), (1, 0.6, 0.2), (1, 0.3, 0.3)
GREEN_B, YELLOW_B, RED_B = (0.38, 0.56, 0.22), (0.68, 0.54, 0.15), (0.6, 0.17, 0.14)    # the bars' colours

# ---------------------------------------------------------------------------
# Unit: the percentiles, the value on the wire, the grades
# ---------------------------------------------------------------------------
w = World(party()[:2])
P = w.g(LEAD).PR
T = w.clients[LEAD].table_from
lo, mid, hi, minutes = P.PerfStats(T([T([i, i]) for i in range(1, 101)]), 100)
check((lo, mid, hi, minutes) == (5, 50, 95, 2),
      "perf: Min, Avg and Max are the 5th, 50th and 95th percentile (nearest rank), the minutes the samples span: %r"
      % ((lo, mid, hi, minutes),))
old = P.PerfStats(T([T([0, 5]), T([950, 40])]), 1000)
check(old[0] == 40 and old[1] == 40 and old[3] == 1, "perf: a sample older than 15 minutes doesn't count: %r" % (old,))
check(P.PerfStats(T([]), 10) is None, "perf: no samples, no stats")
check(P.EncodePerf(9, 41, 60, 15) == "9_15_1o_f" and P.EncodePerf(None) == "-",
      "perf: the value is Min, Avg, Max and the minutes in base 36, '-' without samples")
d = P.DecodeFramerate("9_15_1o_f")
check((d.known, d.min, d.avg, d.max, d.minutes) == (True, 9, 41, 60, 15), "perf: the value reads back the same")
check(P.DecodeNetwork("-").none and P.DecodeNetwork("-").known and not P.DecodeNetwork("unknown").known
      and not P.DecodeNetwork("1_2").known, "perf: none yet, unknown and a broken value")
check(len(P.EncodePerf(1295, 1295, 1295, 15)) <= 12 and P.WireValue("z_z_z_f") == "z_z_z_f",
      "perf: short enough to travel inline")
check([P.Grade("framerate", n) for n in (14, 15, 35, 36)] == ["bad", "warn", "warn", "good"],
      "perf: framerate under 15 red, under 36 orange, from 36 green (an alpha tester, Holger, 22 Dec 2026)")
check([P.Grade("network", n, n) for n in (179, 180, 259, 260)] == ["good", "warn", "warn", "bad"],
      "perf: network under 180 ms green, orange from there, red from 260")
check([P.Grade("network", a, m) for a, m in ((60, 239), (60, 240), (60, 360))] == ["good", "warn", "bad"],
      "perf: network's color comes from Avg and Max together, Max counted twice (Holger, 22 Dec 2026)")

# The game gives a world latency of 0 until it has measured one (about every 30 s): asked again the next second, not
# 30 s later (210-alpha self test, 8 Dec 2026: right after a login the Network row said "Not measured yet" for half a
# minute and the self test "none yet")
p = party()[:2]
p[1]["latency"] = [0, 0, 0, 90]
w = World(p)
w.run(10)
gb = w.g(B)
check(gb.PR.PerfReport().ms == 90, "perf: a world latency of 0 is asked again the next second: %r" % gb.PR.PerfReport().ms)
w.run(10)
check(gb.PR.OwnRow("network").value != "-", "perf: the Network row has its value within 20 s of the login: %s"
      % gb.PR.OwnRow("network").value)

# ---------------------------------------------------------------------------
# The owner: what counts. A background cap of 30 (the game's default): a framerate at or under it while the player
# does nothing for 10 s is the game throttled in the background (Holger, 7 Dec 2026), not counted; a fight at 20 fps is
# ---------------------------------------------------------------------------
p = party()[:2]
p[1]["fps"] = 20
w = World(p)
w.run(40)
gb = w.g(B)
rep = gb.PR.PerfReport()
check(gb.PR.OwnRow("framerate").value == "-" and rep.skipped.background >= 25,
      "perf: 20 fps under a 30 cap with nobody at the keys is the background: not counted (%s, %d skipped)"
      % (gb.PR.OwnRow("framerate").value, rep.skipped.background))
gb.MOVING = True
w.run(30)
check(gb.PR.OwnRow("framerate").value.startswith("k_k_k_"),
      "perf: the same 20 fps while the character moves counts: %s" % gb.PR.OwnRow("framerate").value)
gb.MOVING = False
gb.CURSOR_X = 5
w.run(1)
n0 = gb.PR.PerfReport().kept
w.run(5)
check(gb.PR.PerfReport().kept == n0 + 5, "perf: the cursor moved: the next 10 s count")
w.run(20)
n1 = gb.PR.PerfReport().kept
w.run(5)
check(gb.PR.PerfReport().kept == n1, "perf: 10 s after the last input, a capped framerate stops counting")
gb.CVARS.useMaxFPSBk = "0"
w.run(5)
check(gb.PR.PerfReport().kept == n1 + 5, "perf: no background cap: every sample counts")
w.members[1]["afk"] = True; w.sync_roster(frames=False)
n2 = gb.PR.PerfReport().kept
w.run(5)
check(gb.PR.PerfReport().kept == n2 and gb.PR.PerfReport().skipped.afk >= 4, "perf: AFK time doesn't count")
w.members[1]["afk"] = False; w.sync_roster(frames=False)
# Inside a dungeon the game keeps away a secret, about yourself too, and testing a secret yes or no is an error (the
# fake client can't raise it: tests/areas/game_facts.py reads the code for it). Every second threw one until 364-alpha
w.clients[B].execute("AFK_BEFORE = PR.GameAPI.UnitIsAFK; PR.GameAPI.UnitIsAFK = function() return SECRET_BOOL end")
n2 = gb.PR.PerfReport().kept
w.run(5)
check(gb.PR.PerfReport().kept == n2 + 5, "perf: away kept secret, inside a dungeon: the samples count")
w.clients[B].execute("PR.GameAPI.UnitIsAFK = AFK_BEFORE")
w.run(1)
n1 = gb.PR.PerfReport().kept - 5
w.fire(B, "LOADING_SCREEN_ENABLED"); w.run(5)
w.fire(B, "LOADING_SCREEN_DISABLED"); w.run(3)
check(gb.PR.PerfReport().kept == n1 + 5 and gb.PR.PerfReport().skipped.loading >= 8,
      "perf: a loading screen and the seconds after it don't count")
w.run(5)
check(gb.PR.PerfReport().kept > n1 + 5, "perf: after the loading screen, samples count again")
# Nothing counted for over 15 minutes (AFK, the game in the background): the row keeps its last numbers, not "Not measured
# yet" (Holger, 13 Dec 2026: the party panel's Framerate said "Not yet" with data there before)
p = party()[:2]
p[1]["fps"] = 60
w = World(p)
w.run(60)
gb = w.g(B)
before = gb.PR.OwnRow("framerate").value
w.members[1]["afk"] = True; w.sync_roster(frames=False)
w.run(1000)
check(before != "-" and gb.PR.OwnRow("framerate").value == before and gb.PR.OwnRow("network").value != "-",
      "perf: 15 minutes with no counted sample keep the last Framerate, not 'Not measured yet' (%s, then %s)"
      % (before, gb.PR.OwnRow("framerate").value))
# A framerate the game makes secret (as in an encounter): skipped; never one read: unknown-secret
p = party()[:2]
p[1]["fps"] = "secret"
p[1]["latency"] = "secret"
w = World(p)
w.run(40)
check(w.g(B).PR.OwnRow("framerate").value == "unknown-secret" and w.g(B).PR.OwnRow("network").value == "unknown-secret",
      "perf: only secret values: unknown-secret")
# Without the game's functions: unknown-api, and the panel says so where the value would be
p = party()[:2]
p[1]["no_fps"] = p[1]["no_net"] = True
w = World(p)
w.check(LEAD); w.run(40)
check(w.g(B).PR.OwnRow("framerate").value == "unknown-api", "perf: no GetFramerate: unknown-api")
rb = w.g(B).PR.PerfReport()
check(not rb.hasFps and not rb.hasMs and rb.kept == 0,
      "perf: the self test's report says the game has neither function (its step fails on it)")
w.open(LEAD, B)
dd = w.details(LEAD)
check(dd["rows"]["System/Framerate"] == "Unknown, the game didn't say" and dd["rows"]["System/Network"] == "Unknown, the game didn't say"
      and w.hover(LEAD, "System/Framerate", 0) is None,
      "perf: the game didn't say: both keys in their place, no tooltip: %r" % dd["groups"][0])
# The latency: one reading every 30 s, a 0 (not measured yet) left out
p = party()[:2]
p[1]["latency"] = [0, 120, 80, 300]
w = World(p)
w.run(130)
v = w.g(B).PR.DecodeNetwork(w.g(B).PR.OwnRow("network").value)
check((v.min, v.avg, v.max) == (80, 120, 300), "perf: latency read every 30 s, the game's 0 left out: %r"
      % w.g(B).PR.OwnRow("network").value)

# ---------------------------------------------------------------------------
# On the wire: with the hellos, not in F messages; within 2 s of an update while watched; no chat line
# ---------------------------------------------------------------------------
p = party()[:3]
p[1]["fps"] = [60, 50]
w = World(p)
w.slash(LEAD, ""); w.run(70)                        # a check and a heartbeat: every value at the leader
gl = w.g(LEAD)
bo = w.guid(B)
check(gl.PR.Row(bo, "framerate").known and not gl.PR.Row(bo, "framerate").none,
      "perf: the leader holds Borin's framerate after a heartbeat: %r" % gl.PR.CacheEntry(bo, "framerate").fp)
prints0 = len(w.prints(LEAD))
start = len(w.sent)
w.g(B).FPS = 20; w.g(B).MOVING = True               # Borin's framerate drops: his value changes every 15 s
w.run(50)
fs = [m for s_, m, _ in w.sent[start:] if s_ == B and is_kind(m, "F")]
check(not [m for m in fs if "framerate" in fps_of(m) or "network" in fps_of(m)],
      "perf: nobody watches: a new framerate goes out in no F message %r" % fs)
w.run(15)
hellos = [m for s_, m, _ in w.sent[start:] if s_ == B and is_hello(m)]
check(hellos and "framerate" in fps_of(hellos[-1]) and gl.PR.Row(bo, "framerate").min == 20,
      "perf: it comes with the next hello: %r" % gl.PR.CacheEntry(bo, "framerate").fp)
check(len(w.prints(LEAD)) == prints0, "perf: a new framerate writes no chat line %r" % w.prints(LEAD)[prints0:])
# The leader opens Borin's panel: the watch. Each 15-s update goes out within 2 s in an F message
w.open(LEAD, B); play(w, LEAD, 3)
check(w.g(B).PR.Watched(), "perf: the leader's panel watches Borin")
start = len(w.sent)
w.g(B).FPS = 70
w.run(18)
fs = [m for s_, m, _ in w.sent[start:] if s_ == B and is_kind(m, "F")]
check(fs and "framerate" in fps_of(fs[0]) and set(fps_of(fs[0])) <= {"framerate", "network"},
      "perf: watched: the update in an F message: %r" % fs)
check(len(fs) <= 2, "perf: watched: at most one F message per 15-s update (%d in 18 s)" % len(fs))
d = w.details(LEAD)
check(d["rows"]["System/Framerate"] == "%d fps" % gl.PR.Row(bo, "framerate").avg
      and gl.PR.Row(bo, "framerate").max == 70, "perf: the panel shows it within 17 s: %r" % d["rows"]["System/Framerate"])

# ---------------------------------------------------------------------------
# The details panel: the rows, their colours and tooltips
# ---------------------------------------------------------------------------
p = party()
p[1]["fps"] = [60, 58, 61, 57, 41, 12, 9, 22, 48, 60, 59, 44]
p[1]["cvars"] = {"useMaxFPSBk": "0"}
p[1]["latency"] = [62, 85, 90, 85, 310]
p[2]["fps"] = 24
p[2]["cvars"] = {"useMaxFPSBk": "0"}
p[2]["latency"] = 500
p[0]["new_rules"] = True                    # AllSet's own rules
w = World(p)
w.slash(LEAD, ""); w.run(3)
w.open(LEAD, B)
d = w.details(LEAD)
check(d["groups"][0] == "System: AddOns = 1/1; Framerate = Measuring...; Network = Measuring...",
      "perf: before the first 15 s: Measuring... (the waiting rule), where the value goes: %r" % d["groups"][0])
w.run(160)
d = w.details(LEAD)
# a bar since 15 Dec 2026 (calm-party-rows round 12): Framerate fills up over 0 to 60 fps, Network with the ms over 0
# to 600, in the grade's colour. Borin's spikes (310 ms) make his Network orange at an average of 85 ms
check(d["groups"][0] == "System: AddOns = 1/1; Framerate = 57 fps; Network = 85 ms"
      and d["bars"]["System/Framerate"] == (57, 60, GREEN_B) and d["bars"]["System/Network"] == (85, 600, YELLOW_B),
      "perf: the Avg on a bar in its grade's colour, filled over 60 fps and 600 ms: %r %r"
      % (d["groups"][0], d["bars"].get("System/Framerate")))
t = w.hover(LEAD, "System/Framerate", 0)
# one hover (13 Dec 2026): Avg on the title's badge, the set of three, the minutes in the footer
check(t is not None and t[0] == ["Framerate  57 fps", " ", "Min  9 fps", "Avg  57 fps", "Max  61 fps", " ", "Min, Avg and Max over the last 3 min."]
      and t[1][2:5] == [RED_T, GREEN_T, GREEN_T],
      "perf: the Framerate tooltip: the minutes sampled, Min, Avg and Max, each in its colour: %r" % (t,))
t = w.hover(LEAD, "System/Network", 0)
check(t is not None and t[0] == ["Network  85 ms", " ", "Min  62 ms", "Avg  85 ms", "Max  310 ms", " ", "Min, Avg and Max over the last 3 min. " + w.g(LEAD).PR.NETWORK_TEXT]
      and t[1][0] == ORANGE_T and t[1][2:5] == [(1, 1, 1)] * 3,
      "perf: the Network tooltip: the badge in the row's colour, Min, Avg and Max white, where the colour comes from: %r" % (t,))
w.open(LEAD, "Cira Moonwhisper")
d = w.details(LEAD)
check(d["rows"]["System/Framerate"] == "24 fps" and d["bars"]["System/Framerate"] == (24, 60, YELLOW_B)
      and d["rows"]["System/Network"] == "500 ms" and d["bars"]["System/Network"] == (500, 600, RED_B),
      "perf: 24 fps yellow, 500 ms red: %r %r" % (d["groups"][0], d["bars"]))
w.open(LEAD, "Dax Ironfoot")
d = w.details(LEAD)
check(d["rows"]["System/Framerate"] == "Unknown" and d["rows"]["System/Network"] == "Unknown",
      "perf: no AllSet: Unknown in their place")
# Your own panel: your own values, from your own client
w.open(LEAD, LEAD)
d = w.details(LEAD)
check(d["rows"]["System/Framerate"] == "60 fps" and d["rows"]["System/Network"] == "80 ms",
      "perf: your own panel shows your own framerate and network: %r" % d["groups"][0])
# The panel redraws when the shown player's framerate arrives changed
w.open(LEAD, "Cira Moonwhisper"); play(w, LEAD, 3)
w.g("Cira Moonwhisper").FPS = 45
w.run(18)
t = w.hover(LEAD, "System/Framerate", 0)
check(t is not None and t[0][4] == "Max  45 fps", "perf: the shown player's new framerate reaches the open panel: %r" % (t,))

# ---------------------------------------------------------------------------
# Live while a window shows you (Holger, 9 Dec 2026: fps and latency moved every 30 s on his own open panel)
# ---------------------------------------------------------------------------
p = party()[:2]
p[0]["cvars"] = {"useMaxFPSBk": "0"}
w = World(p)
w.slash(LEAD, ""); w.run(40)
gl = w.g(LEAD)
check(not gl.PR.PerfLive(), "perf live: no window shows you, nobody watches: the 15-s pace")
gl.FPS = 20
w.run(3)
check(gl.PR.Row(w.guid(LEAD), "framerate").min != 20 or gl.PR.Row(w.guid(LEAD), "framerate").avg == 60,
      "perf live: panel closed: no update within 3 s")
w.open(LEAD, LEAD); play(w, LEAD, 1)
check(gl.PR.PerfLive(), "perf live: your own panel is open: live")
gl.FPS = 5
w.run(4)
r = gl.PR.Row(w.guid(LEAD), "framerate")
check(r.min == 5, "perf live: own panel open: a new framerate is in the row within 4 s: %r" % (r.min,))
gl.LATENCY = 300
w.run(7)
check(gl.PR.Row(w.guid(LEAD), "network").max == 300,
      "perf live: own panel open: a new latency is in the row within 7 s: %r" % (gl.PR.Row(w.guid(LEAD), "network").max,))
w.open(LEAD, B); play(w, LEAD, 3)
check(not gl.PR.PerfLive(), "perf live: the panel shows somebody else and nobody watches you: the 15-s pace")
