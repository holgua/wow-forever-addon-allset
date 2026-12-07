"""Performance: a raid of 40 goes through a loading screen and a reload (P3, P3b)

Run alone: python tests/run_tests.py budgets_reload   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403


def counts(w, name):
    return dict(w.g(name).COUNT.items())


def reset_counts(w, name):
    g = w.g(name)
    for k in list(g.COUNT.keys()):
        g.COUNT[k] = 0


# P3. Everyone in a raid of 40 goes through a loading screen at once (hellos) with a required list: rows unchanged,
# nothing asked
wp3 = World(big_raid(), raid=True)
wp3.require(RL, LONG[0]); wp3.slash(RL, ""); wp3.run(15)
q_before = len([1 for _, m, _ in wp3.sent if is_query(m)])
n_before = len(wp3.sent)
for name in list(wp3.clients):
    if name != RL:
        wp3.fire(name, "PLAYER_ENTERING_WORLD")
wp3.run(20)
q_after = len([1 for _, m, _ in wp3.sent if is_query(m)])
k_after = len([1 for _, m, _ in wp3.sent[n_before:] if m[0] in "KI"])
check(q_after == q_before and k_after == 0, "reload storm: 39 hellos, same fingerprints: no check, no asks (%d, %d)"
      % (q_after - q_before, k_after))
check(refused(wp3) == 0, "reload storm: no message refused by the game's throttle")
# P3b. Everyone but the leader reloads their UI at once: every reloaded AllSet starts empty and learns the group's state by itself.
# The first query heard is shared by all, the rows each of them lacks come to the whole group once, the leader asks nothing.
n_before = len(wp3.sent)
for name in list(wp3.clients):
    if name != RL:
        add_client(wp3, name)
        wp3.fire(name, "PLAYER_ENTERING_WORLD", False, True)
wp3.run(60)
new3 = wp3.sent[n_before:]
fq3 = [s_ for s_, m, _ in new3 if is_query(m, everyone=True)]
# At most two: two reloaded players whose automatic checks start within the same 0.1 s both send a query before
# hearing the other's (each waits 3 to 6 s at random; the send queue goes out every 0.1 s). Until 5 Dec 2026 every
# fake player drew from one shared random sequence, and this raid happened to draw no two that close; with its own
# numbers per player, as in the game, two collide here. Telling two such checks apart and keeping one is a follow-up.
check(1 <= len(fq3) <= 2, "reload storm: one check for the whole raid, two when two start in the same 0.1 s (%d)"
      % len(fq3))
check(not any(s_ == RL and m[0] == "K" for s_, m, _ in new3), "reload storm: the leader, who holds every row, asks for nothing")
check(len([1 for _, m, _ in new3 if m[0] == "I"]) <= 2 * 240,
      "reload storm: rows go out at most twice over (%d parts)" % len([1 for _, m, _ in new3 if m[0] == "I"]))
r3 = "Raider 17 Longlastname"
g3 = wp3.g(r3)
g3.NOW = wp3.now
held3 = [g3.PR.RowStatus(m["guid"], it) for m in wp3.members for it in ("addons", "space", "equipment", "food")]
check(all(g3.PR.Look(m["guid"]) == "installed" for m in wp3.members) and all(h == "here" for h in held3),
      "reload storm: a reloaded player sees the whole raid with every row (%d of %d here)"
      % (held3.count("here"), len(held3)))
check(refused(wp3) == 0, "reload storm: nothing refused by the game's throttle")
