"""How values are measured, the add-on against its spec (the Tome of Formulae, chapter "How values are measured"; Holger,
25 Dec 2026): Min, Avg and Max of the framerate and of latency, what doesn't count of them, the durability everybody
judges and the experience that is sent. The same seconds, items and levels go into the add-on on the fake client and into
the book's own formulas in node; no expected number is typed here.

Run alone: python tests/run_tests.py measured   (the harness: tests/harness.py; needs node)
"""
import random

from harness import *  # noqa: F401,F403

sys.path.insert(0, os.path.join(REPO, "scripts"))
import tome  # noqa: E402
import tome_draft  # noqa: E402

SPEC = tome.numbers()["player"]["measured"]
HAND = tome_draft.checks()["measured"]
R = random.Random(20261225)
B = "Borin Stonehand"
BOOK = dict(tome_draft.book(), DUNGEONS=[])
check(tome_draft.NODE is not None, "measured: node runs the book's math")


def book(script, **given):
    return tome_draft.asked("const A=askTome(N,PLAYER,PARTY,[]);" + script, **given, **BOOK)


# ------------------------------------------------------------------------------------------------------------------
# 1. Min, Avg and Max of readings at any times, new and old, few and many
w = World(party()[:2])
P, table = w.g(LEAD).PR, w.clients[LEAD].table_from
lists = []
for n in list(range(1, 42)) + [R.randint(42, 400) for _ in range(20)]:
    at = sorted(R.uniform(0, R.choice([20, 600, 1300])) for _ in range(n))
    lists.append(([[t, R.randint(1, R.choice([20, 200, 900]))] for t in at], at[-1] + R.choice([0, R.uniform(0, 300)])))
edge = 60 * SPEC["minutes"]
lists += [([[0, 7], [edge - 1, 50], [edge, 60]], edge + d) for d in (0, 1)]
ours = [list(P.PerfStats(table([table(x) for x in l]), now)[:4]) for l, now in lists]
theirs = book("""return L.map(([l,now])=>{const m=A.T.minAvgMax(l.map(([at,value])=>({at,value})),now);return[m.min,m.avg,m.max,m.minutes]})""", L=lists)
check_eq([(l, a, b) for (l, _), a, b in zip(lists, ours, theirs) if a != b][:2], [], "measured: Min, Avg, Max and their minutes of %d lists of readings are the book's" % len(lists))


# ------------------------------------------------------------------------------------------------------------------
# 2. Second by second: loading screens, AFK, the game in the background, the cap off
def lived(stretches, cap, what, every):
    """The row of a client that lived through [seconds, value or values in turn, "loading", "afk" or "still"]"""
    p = party()[:2]
    p[1]["cvars"] = {"useMaxFPSBk": "0" if cap is None else "1", "maxFPSBk": str(cap or 30)}
    w = World(p)
    g, turn = w.g(B), 0
    for seconds, values, *state in stretches:
        state, values = state[0] if state else "", values if isinstance(values, list) else [values]
        w.members[1]["afk"] = state == "afk"
        w.sync_roster(frames=False)
        g.MOVING = state != "still"
        if state == "loading":
            w.fire(B, "LOADING_SCREEN_ENABLED")
        for _ in range(seconds // every):
            setattr(g, what, values[turn % len(values)])
            turn += 1
            w.run(every)
        if state == "loading":
            w.fire(B, "LOADING_SCREEN_DISABLED")
    row = g.PR.OwnRow("framerate" if what == "FPS" else "network").value
    d = g.PR.DecodeFramerate(row)
    return None if d.none else [d.min, d.avg, d.max] + ([d.minutes] if what == "FPS" else [])


def some(cap):
    """Stretches of a minute or two, a whole number of 15 s together: that often the row is worked out"""
    out = [[R.randint(3, 20), [R.randint(20, 90) + .4, 33]]]
    for _ in range(R.randint(2, 5)):
        fps = (cap or 30) + R.choice([-3, 0, .5, .6, 9])
        out.append([R.randint(4, 25), R.choice([fps, [fps, R.randint(9, 80)]]), R.choice(["", "loading", "afk", "still", "still"])])
    out.append([15 - sum(x[0] for x in out) % 15, R.randint(9, 80)])
    return out


BOOK_SAYS = "return L.map(p=>{const m=A.measured(p)[Object.keys(p).find(k=>k!='cap')];return m&&[m.min,m.avg,m.max,m.minutes]})"
sessions = [(some(cap), cap) for cap in [30, 30, 30, 30, 30, 30, 8, 60, None, None]]
sessions += [(p["framerate"], p.get("cap")) for n, p in HAND["sessions"].items()
             if "framerate" in p and sum(x[0] for x in p["framerate"]) % 15 == 0 and p["framerate"][0][2:] != ["still"]]
sessions.append(([[15, 60, "loading"]], 30))
ours = [lived(s, cap, "FPS", 1) for s, cap in sessions]
theirs = book(BOOK_SAYS, L=[{"framerate": s, **({} if cap is None else {"cap": cap})} for s, cap in sessions])
check( any(x is None for x in theirs), "measured: the sessions hold one with nothing that counts (%d sessions)" % len(sessions))
check_eq([(s, a, b) for s, a, b in zip(sessions, ours, theirs) if a != b][:2], [],
         "measured: a framerate lived through second by second gives the book's Min, Avg, Max and minutes")
every = SPEC["every"]["latency"]
slow = [[[every * R.randint(1, 4), R.choice([0, R.randint(20, 700), R.randint(20, 90)]), R.choice(["", "", "loading", "afk"])]
         for _ in range(6)] for _ in range(6)]
check_eq([(s, a, b) for s, a, b in zip(slow, [lived(s, 30, "LATENCY", every) for s in slow], book(BOOK_SAYS, L=[{"latency": s} for s in slow]))
          if a != (b and b[:3])][:2], [], "measured: and so does latency, which counts while AFK")

# ------------------------------------------------------------------------------------------------------------------
# 3. Durability and experience: what the row says to every client that decodes it
client = w.clients[LEAD]
client.execute("GetInventoryItemDurability = function(slot) local x = ITEMS_LEFT[slot]; if x then return x[1], x[2] end end")
items = [[a, f] for f in (20, 35, 40, 60, 75, 85, 100, 120, 165) for a in range(f + 1)]
said = []
for i in range(0, len(items), 19):
    some_ = items[i:i + 19]
    client.globals().ITEMS_LEFT = table([table(x) for x in some_])
    slots = P.ITEM_BY_NAME.durability.decode(P.ITEM_BY_NAME.durability.read()).slots
    said += [slots[k + 1][1] for k in range(len(some_))]
theirs = book("return L.map(x=>A.T.durabilityStep(...x))", L=items)
check_eq([(x, a, b) for x, a, b in zip(items, said, theirs) if a != b][:3], [], "measured: the durability of %d items is judged as the book says" % len(items))
levels = tome.numbers()["party"]["runs"]["levelUp"]
xp = [[has, full, rest] for full in levels + [20000, 1000000] for has, rest in
      [(0, 0), (1, 49), (full - 1, full), (R.randrange(full), R.randrange(full)), (R.randrange(full), R.randrange(3 * full // 2))]]
said = []
for x in xp:
    client.globals().XP = table(x)
    d = P.DecodeExperience(P.ReadExperience())
    said.append([d.step, d.total, d.toGo, d.rested, d.percent])
theirs = book("return L.map(x=>{const q=A.T.experienceSent(...x);return[q.step,q.all,q.left,q.rest,q.done]})", L=xp)
check_eq([(x, a, b) for x, a, b in zip(xp, said, theirs) if a != b][:3], [], "measured: the experience of %d players is sent as the book says, at every level" % len(xp))
