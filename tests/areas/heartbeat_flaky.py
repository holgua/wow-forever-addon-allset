"""The heartbeat, and a flaky and slow network: lost, late and overtaking messages, a party and a raid of 40

Run alone: python tests/run_tests.py heartbeat_flaky   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

# ---------------------------------------------------------------------------
# The heartbeat: every AllSet in a group sends a hello every 60 s, changed or not
# ---------------------------------------------------------------------------
# H1. A lost hello: Borin reloads with a new AllSet and his hello is lost. The next heartbeat brings the new version.
h1 = World(addon_party()[:3])
h1.check(LEAD)
add_client(h1, BORIN, version="2")
h1.loading.add(LEAD); h1.fire(BORIN, "PLAYER_ENTERING_WORLD"); h1.run(4); h1.loading.discard(LEAD)
check(h1.g(LEAD).PR.Get(h1.guid(BORIN), "allset.version") == "1", "lost hello: the leader missed it")
h1.run(60)
check(h1.g(LEAD).PR.Get(h1.guid(BORIN), "allset.version") == "2", "lost hello: within a minute the heartbeat brings it")
beats = [m for s_, m, _ in h1.sent if s_ == CIRA and is_hello(m)]
check(1 <= len(beats) <= 2, "heartbeat: one hello a minute (%d in 64 s)" % len(beats))

# H2. A message dropped for good: Cira's F message is lost. Her next heartbeat brings the fingerprint, the leader asks.
h2 = World(addon_party()[:3])
h2.require(LEAD, "BugSack"); h2.check(LEAD)
h2.loading.add(LEAD); turn_on(h2, CIRA, "BugSack"); h2.run(3); h2.loading.discard(LEAD)
check(h2.look(LEAD, CIRA) == "notready", "dropped F: the leader didn't hear it")
h2.run(65)
check(h2.look(LEAD, CIRA) == "installed" and mismatches(h2, LEAD) == [], "dropped F: the heartbeat makes it good")

# H3. An AllSet that goes silent while its player stays online (an error stopped it): after 2.5 min without a hello, the
# leader asks again; no answer turns the state to No AllSet with one chat line. Nobody else is asked.
h3 = World(addon_party()[:4])
h3.check(LEAD)
del h3.clients[BORIN]
p_before = len(h3.prints(LEAD))
h3.run(140)
check(looks(h3, LEAD)[BORIN] == "installed", "silent: still Has AllSet before 2.5 min")
n_before = len(h3.sent)
h3.run(60)
check(h3.look(LEAD, BORIN) == "missing", "silent: then asked again, no answer: No AllSet")
check(h3.prints(LEAD)[p_before:] == ["|cffffcc00AllSet|r: Borin Stonehand doesn't have AllSet. " + LINK],
      "silent: one chat line %r" % h3.prints(LEAD)[p_before:])
qs = [m for _, m, _ in h3.sent[n_before:] if is_query(m)]
check(qs and all(wire(m)[1]["ids"] == "00000002" for m in qs), "silent: only Borin is asked %r" % qs)
check(not any(s_ != LEAD and is_query(m) for s_, m, _ in h3.sent[n_before:]),
      "silent: only the leader watches for silent AllSets, not Cira or Dax, who never typed /allset")
check(looks(h3, LEAD) == {LEAD: "installed", BORIN: "missing", CIRA: "installed", DAX: "missing"},
      "silent: the others stay as they were %r" % looks(h3, LEAD))
add_client(h3, BORIN); h3.fire(BORIN, "PLAYER_ENTERING_WORLD"); h3.run(5)
check(looks(h3, LEAD)[BORIN] == "installed" and h3.prints(LEAD)[-1].endswith("Borin Stonehand now has AllSet."),
      "silent: back after a reload, green again")
# Restricted content blocks every message, the leader's too: nobody is taken for silent
h3b = World(addon_party()[:3])
h3b.check(LEAD)
for n in h3b.clients:
    h3b.g(n).LOCKDOWN = True
h3b.run(400)
check(looks(h3b, LEAD)[BORIN] == "installed", "silent: not while the game blocks every message")
for n in h3b.clients:
    h3b.g(n).LOCKDOWN = False
h3b.run(200)
check(looks(h3b, LEAD) == {LEAD: "installed", BORIN: "installed", CIRA: "installed"}, "silent: and after it nothing changed")

# ---------------------------------------------------------------------------
# A flaky and slow network: messages lost (20% per message and player), late (0.5 to 3 s) and overtaking each other.
# A group still ends up right: every state, every row, nothing left in asks, parts or queues.
# ---------------------------------------------------------------------------
FLAKY = dict(loss=0.2, latency=(0.5, 3.0))
for seed in range(1, 26):    # 25 seeds: the parties are cheap (about 0.1 s each), the raid of 40 below is the cost
    n1 = World(addon_party(), net=dict(FLAKY, seed=seed))
    n1.require(LEAD, "BugSack"); n1.slash(LEAD, ""); n1.run(90)
    check(looks(n1, LEAD) == TRUTH and mismatches(n1, LEAD) == [] and stuck(n1, LEAD) == (0, 0, 0),
          "flaky network (seed %d): the party is right within 90 s %r %r %r"
          % (seed, looks(n1, LEAD), mismatches(n1, LEAD), stuck(n1, LEAD)))
    check(n1.last(LEAD)["installed"] == 3 and n1.last(LEAD)["notready"] == [CIRA],
          "flaky network (seed %d): the summary too" % seed)
n2 = World(big_raid(), raid=True, net=dict(FLAKY, seed=7))
for n in LONG[:2]:
    n2.require(RL, n)
n2.slash(RL, ""); n2.run(120)
wrong = {k: v for k, v in looks(n2, RL).items() if v != "installed"}
check(not wrong and mismatches(n2, RL) == [] and stuck(n2, RL) == (0, 0, 0),
      "flaky network: a raid of 40 is right within 2 min (%d messages lost) %r %r %r"
      % (n2.lost, wrong, mismatches(n2, RL)[:5], stuck(n2, RL)))
check(refused(n2) == 0, "flaky network: nothing refused by the throttle")
# Slow, nothing lost: answers come after the 3 s wait. The chat line said "Not installed"; each late answer adds a line.
# Scenarios don't change each other: the same flaky world, made again after another world has run, sends the same
# messages at the same times (every client draws from its own math.random since 5 Dec 2026; before, one sequence for
# the whole file, so a world made earlier changed how a later raid lost its messages)
def flaky_log():
    w_ = World(addon_party(), net=dict(FLAKY, seed=11))
    w_.slash(LEAD, ""); w_.run(30)
    return [(s_, m_) for s_, m_, _ in w_.sent]


_fl1 = flaky_log()
_other = World(addon_party(), net=dict(FLAKY, seed=3)); _other.slash(LEAD, ""); _other.run(20)   # a party proves it as well as a raid
check(flaky_log() == _fl1, "order: a scenario sends the same messages whatever ran before it (%d messages)" % len(_fl1))

n3 = World(addon_party()[:3], net=dict(latency=(2.5, 3.0), seed=3))
n3.slash(LEAD, ""); n3.run(3.2)
check(n3.last(LEAD)["missing"] == [BORIN, CIRA], "slow network: after 3 s nobody has answered yet")
n3.run(10)
check(n3.last(LEAD)["missing"] == [] and n3.last(LEAD)["installed"] == 3, "slow network: the late answers correct it")
check(sorted(n3.prints(LEAD)[-2:]) == ["|cffffcc00AllSet|r: " + BORIN + " has AllSet.", "|cffffcc00AllSet|r: " + CIRA + " has AllSet."],
      "slow network: one line for each late answer %r" % n3.prints(LEAD)[-2:])
# The harness itself: the wire hands each client its messages in the order they arrive (a heap since 5 Dec 2026),
# and every message on the wire is handed over or still waiting, none skipped
nh = World(addon_party()[:3], net=dict(latency=(0.1, 3.0), seed=5))
heard_at = []
_fire = nh.g(LEAD).FIRE


def _record(event, *args):
    if event == "CHAT_MSG_ADDON":
        heard_at.append(nh.now)
    return _fire(event, *args)


nh.g(LEAD).FIRE = _record
nh.require(LEAD, "BugSack"); nh.slash(LEAD, ""); nh.run(1)
turn_on(nh, CIRA, "BugSack"); nh.run(80)
check(len(heard_at) > 10 and heard_at == sorted(heard_at) and nh.wire == [],
      "harness: a client hears its messages in the order they arrive, and the wire ends empty (%d heard)" % len(heard_at))

# Mixed up order: an F message overtaken by an older answer still ends with the newest row
n4 = World(addon_party()[:3], net=dict(latency=(0.1, 3.0), seed=11))
n4.require(LEAD, "BugSack"); n4.slash(LEAD, ""); n4.run(1)
turn_on(n4, CIRA, "BugSack"); n4.run(80)
check(n4.look(LEAD, CIRA) == "installed" and mismatches(n4, LEAD) == [], "messages overtaking each other: the newest row wins")
