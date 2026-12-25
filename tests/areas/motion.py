"""Motion (Motion.lua): the curve, channels, the clock and driver, the gates, Counter and Flip-through, random
sessions, budgets and the switch (architecture https://claude.ai/artifact/8Zg2DoErYKfr3pUAiYe2cp, test groups A to E,
I, L and M of pull request 1; O, the proof that these checks bite, is tests/areas/motion_mutations.py), and the keyed
lists (group F of pull request 2: Motion.List here; the panels' keys in party_panel.py and details_panel.py)

Run alone: python tests/run_tests.py motion   (the harness: tests/harness.py)
Nothing in AllSet moves with Motion.lua yet (the panels use only its keyed lists): every check drives it by hand, on one client, with the fake clock (NOW) and the
driver's OnUpdate called as the game would call it each frame.
"""
import random

from harness import *  # noqa: F401,F403

w = World([dict(party()[0])])
lua = w.clients[LEAD]
g = lua.globals()
P = g.PR
M = P.Motion

# Helpers in the client: an owner frame, an apply that records, a frame of the driver at a time
lua.execute(r"""
OWNER = CreateFrame("Frame", nil, UIParent)
OTHER = CreateFrame("Frame", nil, UIParent)
VALS, CALLS = {}, {}
function APPLY(ctx, v) VALS[ctx] = v; CALLS[ctx] = (CALLS[ctx] or 0) + 1 end
function DRIVING() return PR.Motion.driver:GetScript("OnUpdate") ~= nil end
function TICK(t)
    NOW = t
    local f = PR.Motion.driver
    local fn = f:GetScript("OnUpdate")
    if fn then fn(f, 1 / 60) end
end
-- every frame from t0 to t1 at dt; returns the values of ctx, one per frame
function FRAMES(t0, t1, dt, ctx)
    local out, t = {}, t0
    while t < t1 - 1e-9 do
        t = t + dt
        TICK(t)
        out[#out + 1] = VALS[ctx]
    end
    return out
end
-- a font string of the owner, made once per name
FS = {}
function TEXTFS(name, width)
    local fs = FS[name]
    if not fs then fs = OWNER:CreateFontString(nil, "OVERLAY"); FS[name] = fs end
    if width then fs:SetWidth(width) end
    return fs
end
-- what a text channel draws: per cell its two glyphs' text, alpha and place
function GLYPHS(key)
    local c = PR.Motion.Channel(OWNER, key, "text")
    local out = {}
    if not c then return out end
    for i = 1, c.n do
        local cell = c.cells[i]
        out[i] = { out = cell.a.motionText, inn = cell.b.motionText, aAlpha = cell.a:GetAlpha(), bAlpha = cell.b:GetAlpha(),
                   ay = cell.a.y, by = cell.b.y, x = cell.a.x, f = cell.f, w = cell.w, line = cell.line,
                   steps = cell.steps, num = cell.num, ca = cell.ca, cb = cell.cb, shown = cell.a:IsShown(),
                   val = cell.num and PR.Motion.Sample(c.nums[cell.num], NOW) or false }
    end
    return out
end
-- every font string of the owner that is shown, but the texts at rest
function LOOSE()
    local n = 0
    for _, ch in ipairs(OWNER.children) do
        if ch.kind == "FontString" and ch.shown and ch.motionText ~= nil then n = n + 1 end
    end
    return n
end
""")
now = [0.0]


def at(t):
    """The clock moves to t (no frame runs)"""
    now[0] = t
    g.NOW = t


def tick(t):
    now[0] = t
    g.TICK(t)


def frames(t1, dt=1 / 60, ctx="a"):
    out = list(g.FRAMES(now[0], t1, dt, ctx).values())
    now[0] = t1
    return out


def to(key, target, kind="bar", owner=None, prop="v"):
    M.To(owner or g.OWNER, key, prop, target, kind, g.APPLY, key)


def settle_all():
    M.Settle(None)


def curve(p0, v0, p1, t0, dur):
    return lua.table_from({"p0": p0, "v0": v0, "p1": p1, "t0": t0, "dur": dur})


def monotone(vals, up):
    return all((b >= a - 1e-9) if up else (b <= a + 1e-9) for a, b in zip(vals, vals[1:]))


def glyphs(key):
    return [dict(c.items()) for c in g.GLYPHS(key).values()]


# ---------------------------------------------------------------------------
# A. The curve (unit)
# ---------------------------------------------------------------------------
c = curve(0, 0, 1, 0, 1)
check(all(abs(M.Sample(c, i / 100)[0] - (3 * (i / 100) ** 2 - 2 * (i / 100) ** 3)) < 1e-12 for i in range(101)),
      "motion A: from rest the curve is the ease-in-out 3u^2 - 2u^3, at 101 points")
c = curve(0.1, 0.4, 0.3, 0, 0.65)
v_end, s_end = M.Sample(c, 0.65)
v_after, _ = M.Sample(c, 9)
check(v_end == 0.3 and s_end == 0 and v_after == 0.3, "motion A: it ends exactly on its target at speed 0, and stays",
      (v_end, s_end, v_after))
# 10,000 random starts, speeds and targets: never past the target, never the wrong way
bad = lua.execute(r"""
local M, bad = PR.Motion, {}
math.randomseed(7)
for n = 1, 10000 do
    local from, to = (math.random() - 0.5) * 2000, (math.random() - 0.5) * 2000
    local speed = (math.random() - 0.5) * 20000
    local dur = 0.05 + math.random() * 2
    local c = {}
    M.Aim(c, 0, from, speed, to, dur)
    local last = from
    for i = 1, 60 do
        local v = M.Sample(c, dur * i / 60)
        if v ~= v or (to >= from and (v < last - 1e-9 or v > to)) or (to < from and (v > last + 1e-9 or v < to)) then
            bad[#bad + 1] = ("%g -> %g at %g, speed %g: %g after %g"):format(from, to, i / 60, speed, v, last)
            break
        end
        last = v
    end
    if M.Sample(c, dur) ~= to then bad[#bad + 1] = "doesn't land on " .. to end
    if #bad > 3 then break end
end
return bad
""")
check_eq(list(bad.values()), [], "motion A: 10,000 random starts, speeds and targets: never past the target, never the wrong way")
c = lua.table_from({})
M.Aim(c, 0, 0, 2, 10, 1)
kept = c.v0
M.Aim(c, 0, 0, 100, 10, 1)
capped = c.v0
M.Aim(c, 0, 0, -5, 10, 1)
away = c.v0
check_all("motion A: speed toward the new target is kept, capped at 3 x |distance| / duration; speed away is dropped",
          kept=kept == 2, capped=capped == 30, away=away == 0)
at(1)
to("snap0", 0, "offline")
to("snap0", 7, "offline")
check(g.VALS["snap0"] == 7 and M.Channel(g.OWNER, "snap0", "v") is None and not g.DRIVING(),
      "motion A: duration 0 lands in the same call")

# ---------------------------------------------------------------------------
# B. Channels (unit)
# ---------------------------------------------------------------------------
at(10)
s0 = M.starts
for _ in range(20):
    to("same", 3)
check(M.starts == s0 and not g.DRIVING() and g.CALLS["same"] == 1,
      "motion B: the same target 20 times starts nothing and wakes nothing (the first is drawn at once)")
to("same", 5)
for _ in range(5):
    to("same", 5)
check(M.starts == s0 + 1 and g.DRIVING(), "motion B: a new target starts one channel; the same target again starts no second")
settle_all()

# potions 0 to 5, then 4 at 0.25 s, then 3 at 0.65 s: continuous at each switch, never past its target, never the
# wrong way, lands on 3
at(20)
to("pot", 0)
to("pot", 5)
seg1 = frames(20.25, 1 / 240, "pot")
ch = M.Channel(g.OWNER, "pot", "v")
vb, sb = M.Sample(ch, 20.25)
to("pot", 4)
va, sa = M.Sample(ch, 20.25)
seg2 = frames(20.65, 1 / 240, "pot")
vb2, sb2 = M.Sample(ch, 20.65)
to("pot", 3)
va2, sa2 = M.Sample(ch, 20.65)
seg3 = frames(22, 1 / 240, "pot")
check_all("motion B: a new target mid-way: value and speed continuous at the join, measured on both sides",
          value1=abs(va - vb) < 1e-12, speed1=abs(sa - min(sb, 3 * (4 - vb) / 0.65)) < 1e-6,
          value2=abs(va2 - vb2) < 1e-12, speed2=abs(sa2) < 1e-9 and sb2 > 0)
check_all("motion B: potions 5, 4, 3 within 0.4 s: never past a target, never the wrong way, lands on 3",
          up=monotone(seg1 + seg2, True) and max(seg1 + seg2) <= 4 + 1e-9,
          down=monotone(seg3, False) and min(seg3) >= 3 - 1e-9, lands=g.VALS["pot"] == 3)
# A then B then back to A turns round from what is drawn
at(30)
to("ab", 0)
to("ab", 10)
frames(30.3, 1 / 60, "ab")
drawn = g.VALS["ab"]
to("ab", 0)
back = frames(31.5, 1 / 60, "ab")
check_all("motion B: A then B then back to A turns round from what is drawn",
          turned=0 < drawn < 10 and abs(back[0] - drawn) < 10 * 0.05, down=monotone([drawn] + back, False),
          lands=g.VALS["ab"] == 0)
# Settle lands one window's channels and leaves the others moving
at(40)
to("s1", 0)
to("s1", 10)
to("s2", 0, owner=g.OTHER)
to("s2", 10, owner=g.OTHER)
tick(40.1)
M.Settle(g.OWNER)
check_all("motion B: Settle lands every channel of one window and leaves the others moving",
          landed=g.VALS["s1"] == 10 and M.Channel(g.OWNER, "s1", "v") is None,
          other=M.Channel(g.OTHER, "s2", "v") is not None and g.VALS["s2"] < 10)
settle_all()
# a landed channel goes back to its pool; durations come from Motion.KINDS
_, pool0, _, _ = M.Counts()
at(50)
to("pool", 0)
to("pool", 1)
_, pool1, _, _ = M.Counts()
frames(51)
_, pool2, _, _ = M.Counts()
check(pool1 == max(0, pool0 - 1) and pool2 == pool1 + 1, "motion B: a landed channel goes back to its pool",
      (pool0, pool1, pool2))
g.PR.Motion.KINDS.bar.duration = 0.3
at(60)
to("kind", 0)
to("kind", 1)
tick(60.29)
mid = g.VALS["kind"]
tick(60.31)
check(mid < 1 and g.VALS["kind"] == 1 and not g.DRIVING(), "motion B: each kind's duration comes from Motion.KINDS", mid)
g.PR.Motion.KINDS.bar.duration = 0.65
check(all(k.duration >= 0 for k in M.KINDS.values()) and M.KINDS.offline.duration == 0,
      "motion B: every kind has a duration; offline minutes snap")
try:
    to("nokind", 1, "wobble")
    to("nokind", 2, "wobble")
    raised = False
except Exception:
    raised = True
check(raised, "motion B: a kind Motion.KINDS doesn't define is an error, not a guess")
# positions on whole screen pixels while they move; the target exactly
at(70)
to("px", 0, "layout")
to("px", 37.3, "layout")
per = 900 / 768
pix = frames(70.64, 1 / 60, "px")
tick(71)
check_all("motion B: a pixel kind moves on whole screen pixels and lands exactly on its target",
          pixels=all(abs(v * per - round(v * per)) < 1e-6 for v in pix), target=g.VALS["px"] == 37.3)
# rounded to a whole pixel, never past either end: the pixel short of it (the details panel's window shrinking from 539
# to 532 rounded to 539.3 in its first frame and to 531.6 in its last, 9 Dec 2026)
at(72)
to("px2", 539, "layout")
to("px2", 532, "layout")
pix2 = frames(72.64, 1 / 60, "px2")
tick(73)
check_all("motion B: a pixel kind rounds to the whole pixel short of an end, never one past it",
          within=all(532 <= v <= 539 for v in pix2), pixels=all(abs(v * per - round(v * per)) < 1e-6 for v in pix2),
          monotone=all(b <= a for a, b in zip(pix2, pix2[1:])), target=g.VALS["px2"] == 532)

# ---------------------------------------------------------------------------
# C. Clock and driver (unit)
# ---------------------------------------------------------------------------
settle_all()
check(not g.DRIVING() and P.MotionIdle(), "motion C: idle, the driver has no OnUpdate")
at(80)
for i in range(30):
    M.To(g.OWNER if i % 2 else g.OTHER, "c%d" % i, "v", 0, "bar", g.APPLY, "c%d" % i)
    M.To(g.OWNER if i % 2 else g.OTHER, "c%d" % i, "v", i + 1, "bar", g.APPLY, "c%d" % i)
reads = lua.execute(r"""
local real, n = GetTime, 0
GetTime = function() n = n + 1; return real() end
TICK(80.1)
GetTime = real
return n
""")
check(g.DRIVING() and reads == 1, "motion C: one driver for every window; GetTime read once per frame for 30 channels", reads)
frames(81)
check(not g.DRIVING() and P.MotionIdle(), "motion C: the driver's OnUpdate is cleared once the last channel lands")
# steps of 0, 1/240, 0.3 s and 5 s: everything is where its time says
okC = []
for name, t0, dts in (("tiny", 90, [1 / 240] * 72 + [0.3, 5]), ("hitch", 96, [0.3, 0.3, 5]), ("zero", 102, [0.3, 0, 0, 0.3, 5])):
    at(t0)
    to("step_" + name, 0)
    to("step_" + name, 10)
    ref = curve(0, 0, 10, t0, 0.65)
    t = t0
    for dt in dts:
        t += dt
        tick(t)
        okC.append(abs(g.VALS["step_" + name] - M.Sample(ref, t)[0]) < 1e-9)
check(all(okC) and not g.DRIVING(), "motion C: steps of 0, 1/240, 0.3 s and 5 s: everything is where its time says, landed or not")
at(100)
to("back", 0)
to("back", 10)
tick(100.3)
before = g.VALS["back"]
tick(99)                    # a loading screen: time stands still or goes back
tick(100.3)
check(g.VALS["back"] >= before, "motion C: time that stands still or goes back moves nothing backwards", (before, g.VALS["back"]))
settle_all()

# ---------------------------------------------------------------------------
# D. Gates (unit)
# ---------------------------------------------------------------------------
at(110)
s0 = M.starts
to("first", 42)
check(g.VALS["first"] == 42 and M.starts == s0, "motion D: a key's first target is drawn in place, nothing moves")
M.Hold(g.OWNER, True)
to("first", 50)
held_snap = g.VALS["first"] == 50 and M.starts == s0
M.Hold(g.OWNER, False)
to("first", 60)
check(held_snap and M.starts == s0 + 1, "motion D: a held window (opening, another player) snaps; released, it moves")
g.OWNER.shown = False
tick(110.1)
landed_hidden = g.VALS["first"] == 60 and not g.DRIVING()
to("first", 70)
check(landed_hidden and g.VALS["first"] == 70 and M.starts == s0 + 1,
      "motion D: a hidden window lands what moves and snaps what comes")
g.OWNER.shown = True
# bursts: a whole party's rows at once, all move
at(120)
s0 = M.starts
for i in range(150):
    to("burst%d" % i, 0)
for i in range(150):
    to("burst%d" % i, i + 1)
moving_now, _, _, _ = M.Counts()
check(M.starts - s0 == 150 and moving_now == 150, "motion D: 150 changes at once all move, none snaps for being one too many",
      (M.starts - s0, moving_now))
settle_all()
# Framerate and Network flip at most once per 2 s, to the newest value; offline minutes snap
at(130)
fs_perf = g.TEXTFS("perf")
M.Text(g.OWNER, "perf", fs_perf, "57 fps", "perf")
s0 = M.starts
t = 130.0
for i in range(16):
    t += 0.25
    tick(t)
    M.Text(g.OWNER, "perf", fs_perf, "%d fps" % (50 + i), "perf")
for _ in range(240):
    t += 1 / 60
    tick(t)
check(M.starts - s0 <= 3 and fs_perf.text == "65 fps", "motion D: Framerate flips at most once every 2 s and lands on the newest",
      (M.starts - s0, fs_perf.text))
fs_off = g.TEXTFS("offline")
M.Text(g.OWNER, "off", fs_off, "Offline for 28 min", "offline")
s0 = M.starts
M.Text(g.OWNER, "off", fs_off, "Offline for 29 min", "offline")
check(M.starts == s0 and fs_off.text == "Offline for 29 min" and M.Channel(g.OWNER, "off", "text") is None,
      "motion D: offline minutes snap")
# motion off mid-way lands everything and moves nothing again; on again moves the next change
at(140)
to("sw", 0)
to("sw", 10)
M.Text(g.OWNER, "swt", g.TEXTFS("swt"), "None")
M.Text(g.OWNER, "swt", g.TEXTFS("swt"), "2 unspent")
tick(140.1)
P.SetSetting("motion", False)
tick(140.12)
off_landed = g.VALS["sw"] == 10 and g.TEXTFS("swt").text == "2 unspent" and g.TEXTFS("swt").alpha == 1 and not g.DRIVING()
s0 = M.starts
to("sw", 20)
M.Text(g.OWNER, "swt", g.TEXTFS("swt"), "None")
check(off_landed and g.VALS["sw"] == 20 and M.starts == s0 and g.TEXTFS("swt").text == "None",
      "motion D: motion off mid-way lands everything and moves nothing again")
P.SetSetting("motion", True)
to("sw", 30)
check(M.starts == s0 + 1, "motion D: motion on again moves the next change")
check(g.AllSet.Windows.MotionIdle() is False, "motion D: AllSet.Windows.MotionIdle says something moves (the self test's screenshots wait)")
frames(142)
check(g.AllSet.Windows.MotionIdle() is True, "motion D: AllSet.Windows.MotionIdle says nothing moves once all landed")

# ---------------------------------------------------------------------------
# E. Counter and Flip-through (unit)
# ---------------------------------------------------------------------------
def run_text(key, start, end, t0, kind="text", width=None, color=None, until=None, dt=1 / 60, each=None):
    fs = g.TEXTFS(key, width)
    M.Text(g.OWNER, key, fs, start, kind)
    at(t0)
    if color:
        M.Text(g.OWNER, key, fs, end, kind, *color)
    else:
        M.Text(g.OWNER, key, fs, end, kind)
    seen = [glyphs(key)]
    t = t0
    while t < (until or t0 + 1.2):
        t += dt
        tick(t)
        seen.append(glyphs(key))
        if each:
            each(t)
    return fs, seen


def shown_text(gl):
    return "".join((c["inn"] if c["f"] > 0.5 else c["out"]) for c in gl if c["aAlpha"] + c["bAlpha"] > 0.5).rstrip()


fs, seen = run_text("cnt", "5 left", "12 left", 200)
digits_only = all(c["out"].isdigit() and c["inn"].isdigit() for gl in seen for c in gl if c["num"])
unit_still = all(c["f"] == 0 and c["out"] == c["cb"] for gl in seen for c in gl if not c["num"])
values = [next(c["val"] for c in gl if c["num"]) for gl in seen if gl]
unit_x = [next(c["x"] for c in gl if c["cb"] == "l") for gl in seen if gl]
check_all("motion E: Counter: every frame shows digits only, counts one way, keeps the unit still, 9 to 10 grows a "
          "column without a jump", digits=digits_only, unit=unit_still, oneway=monotone([v for v in values if v], True),
          nojump=all(abs(b - a) <= 1.5 for a, b in zip(unit_x, unit_x[1:])), lands=fs.text == "12 left" and fs.alpha == 1)
check(g.LOOSE() == 0, "motion E: a landed text hands its glyphs back to their pool (none left shown)", g.LOOSE())
# A number that changes again while it counts goes on from its columns as they are drawn: the new column of 9 to 10 is
# half as wide when the next number comes, and the unit behind it stays where it is
fs = g.TEXTFS("again")
M.Text(g.OWNER, "again", fs, "9 left", "text")
at(205)
M.Text(g.OWNER, "again", fs, "12 left", "text")
unit_x = lambda: next(c["x"] for c in glyphs("again") if c["cb"] == "l")
rest_x, t = unit_x(), 205
while unit_x() < rest_x + 2 and t < 206:
    t += 1 / 60
    tick(t)
mid_x = unit_x()
M.Text(g.OWNER, "again", fs, "15 left", "text")
again = [unit_x()]
while glyphs("again") and t < 207:
    t += 1 / 60
    tick(t)
    if glyphs("again"):
        again.append(unit_x())
check(rest_x + 2 <= mid_x < again[-1] - 0.5 and abs(again[0] - mid_x) < 0.01
      and all(abs(b - a) <= 1.5 for a, b in zip(again, again[1:])) and fs.text == "15 left",
      "motion E: Counter: a number that changes again mid-count keeps its columns as wide as drawn, the unit doesn't jump",
      (rest_x, mid_x, again[0], again[-1]))
# Flip-through: the letter order
fs, seen = run_text("abc", "Cat", "Cbd", 210)
third = []
for gl in seen:
    o = gl[2]["out"] if gl else None
    if o and (not third or third[-1] != o):
        third.append(o)
alph = M.ALPHABET
hops = [(alph.index(b) - alph.index(a)) % len(alph) for a, b in zip(third, third[1:])]
check(all(1 <= h <= 4 for h in hops) and third[0] == "t" and sum(hops) + 1 == (alph.index("d") - alph.index("t")) % len(alph)
      and fs.text == "Cbd", "motion E: Flip-through: each character steps forward through the alphabet in its order", third)
fs, seen = run_text("odd", 'Forêt d\'Elwynn', 'Marché "Zoë"', 220)
odd = {c["ca"] + ">" + c["cb"]: c["steps"] for c in seen[0] if c["ca"] not in alph or c["cb"] not in alph}
check(len(odd) >= 4 and all(v == 1 for v in odd.values()) and fs.text == 'Marché "Zoë"',
      "motion E: characters outside the alphabet (é, ê, ö, quotes) turn over in one step", odd)
s0 = M.starts
M.Text(g.OWNER, "odd", fs, 'Marché "Zoë"')
check(M.starts == s0 and not g.DRIVING(), "motion E: the same text starts nothing")
# wrapping text breaks where the finished text breaks (the fake client wraps 12 characters to 60 px)
fs, seen = run_text("wrap", "Kind of ready", "Ready enough, I suppose", 230, width=60)
lines = {}
for c in seen[0]:
    lines.setdefault(c["line"], []).append(c["cb"])
got = [("".join(v)).strip() for _, v in sorted(lines.items())]
want, cur = [], ""
for word in "Ready enough, I suppose".split(" "):
    if cur and len(cur) + 1 + len(word) > 12:
        want.append(cur); cur = word
    else:
        cur = (cur + " " + word) if cur else word
want.append(cur)
check(got == want and len(got) == (fs.GetStringHeight(fs) + 2) // 14,
      "motion E: wrapping text breaks where the finished text breaks (checked against the final layout)", (got, want))
# a new text mid-way goes on from the characters on screen
fs = g.TEXTFS("mid")
M.Text(g.OWNER, "mid", fs, "Checking...")
at(240)
M.Text(g.OWNER, "mid", fs, "Not measured yet", "text", 1, 1, 1)
reads_target = fs.text == "Not measured yet" and fs.GetAlpha(fs) == 0
for i in range(24):
    tick(240 + (i + 1) / 60)
before = shown_text(glyphs("mid"))
M.Text(g.OWNER, "mid", fs, "57 fps", "text", 0.3, 0.76, 0.3)
after = "".join(c["ca"] for c in glyphs("mid")).rstrip()
check(before == after and before not in ("Checking...", "Not measured yet"),
      "motion E: a new text mid-way goes on from the characters on screen", (before, after))
check(reads_target and fs.text == "57 fps" and fs.alpha == 0, "motion E: the font string holds the new text from the start (readers see the target)")
cols = []
for i in range(80):
    tick(240.4 + (i + 1) / 60)
    ch = M.Channel(g.OWNER, "mid", "text")
    if ch:
        cols.append((ch.r, ch.g, ch.b))
r, gg, b = lua.eval("function(fs) return fs:GetTextColor() end")(fs)
check_all("motion E: Checking... to a word to a number, the colour gliding with the text and landing on its own",
          text=fs.text == "57 fps", color=(r, gg, b) == (0.3, 0.76, 0.3), glide=monotone([x[0] for x in cols], False),
          shown=fs.alpha == 1 and g.LOOSE() == 0)
# a number to a word, and back
fs, seen = run_text("word", "3 left", "None", 250)
_, seen2 = run_text("word", "None", "2 left", 252)
check(fs.text == "2 left" and all(not c["num"] for c in seen[0]) and all(not c["num"] for c in seen2[0]),
      "motion E: a number to a word and back flips (a counter only when the rest of the text stays)")
same_color = M.starts
M.Text(g.OWNER, "word", fs, "2 left", "text", 1, 0, 0)
started_color = M.starts - same_color
for _ in range(20):
    M.Text(g.OWNER, "word", fs, "2 left", "text", 1, 0, 0)
settle_all()
for _ in range(20):
    M.Text(g.OWNER, "word", fs, "2 left", "text", 1, 0, 0)
check(started_color == 1 and M.starts - same_color == 1,
      "motion E: a colour change alone moves once; the same text and colour again start nothing")


# The baseline (Holger, 9 Dec 2026: "some texts baselines moves up and down, when animated ... must not happen"):
# every glyph at rest sits on its line's baseline on every frame; a moving one only by its own travel, and lands on it
def baseline_faults(seen, lh=12):
    faults = []
    for n, gl in enumerate(seen):
        for c in gl:
            base = M.Pixel(-(c["line"] + 1) * lh)
            if c["f"] == 0 and c["aAlpha"] > 0 and c["ay"] != base:
                faults.append("frame %d %r at rest %.2f off its baseline" % (n, c["out"], c["ay"] - base))
            if c["f"] > 0 and not (0 <= c["ay"] - base <= lh / 3 + 1 and -lh / 3 - 1 <= c["by"] - base <= 0):
                faults.append("frame %d %r moving past its travel" % (n, c["out"]))
    return faults[:5]


_, s1 = run_text("base1", "Kind of ready", "Ready enough, I suppose", 260, width=60)
_, s2 = run_text("base2", "1/3", "3/3", 262)
_, s3 = run_text("base3", "Checking...", "12/36 free", 264)
check_eq(baseline_faults(s1) + baseline_faults(s2) + baseline_faults(s3), [],
         "motion E: every glyph at rest keeps its baseline on every frame, a flipping one moves only by its own travel")
check(all(c["ay"] == M.Pixel(-(c["line"] + 1) * 12) and c["f"] == 0 for c in s3[-2]) and g.LOOSE() == 0,
      "motion E: every glyph lands on its baseline, and the text at rest takes over")
fs = g.TEXTFS("color")
M.Text(g.OWNER, "color", fs, "Ready |cffff0000now|r")
M.Text(g.OWNER, "color", fs, "Ready |cff00ff00soon|r")
check(M.Channel(g.OWNER, "color", "text") is None and fs.text == "Ready |cff00ff00soon|r",
      "motion E: a text with colour codes snaps")

# ---------------------------------------------------------------------------
# F. Keyed items (unit): Motion.List, every state against every event
# ---------------------------------------------------------------------------
settle_all()
M.Hold(g.OWNER, False)
P.SetSetting("motion", True)
lua.execute(r"""
MADE, RELEASED = 0, {}
function KLIST(enter, leave)
    RELEASED = {}
    return PR.Motion.List(OWNER, "k:", function(key) MADE = MADE + 1; return { id = MADE, shown = true } end,
                          function(it, key) it.shown = false; RELEASED[#RELEASED + 1] = key end, enter, leave)
end
-- one pass: the keys used, in order; the items and states after it
function KPASS(list, keys)
    list:Begin()
    for _, k in ipairs(keys) do list:Use(k) end
    list:End()
end
""")
at(400)


def kpass(lst, keys):
    g.KPASS(lst, lua.table_from(keys))


def kstate(lst, key):
    return lst.State(lst, key)


def kitem(lst, key):
    it = lst.Get(lst, key)
    return it.id if it is not None else None


def kcounts(lst):
    return tuple(lst.Counts(lst))


# Timed (enter and leave 0.4 s): every state against every event
L1 = g.KLIST("enter", "leave")
faultsF = []


def expect(what, got, want):
    if got != want:
        faultsF.append("%s: %r, expected %r" % (what, got, want))


kpass(L1, ["a"])
expect("absent + use: entering", kstate(L1, "a"), "entering")
ida = kitem(L1, "a")
at(400.2); kpass(L1, ["a"])
expect("entering + use before its time: still entering", kstate(L1, "a"), "entering")
at(400.41); kpass(L1, ["a"])
expect("entering + its time up: shown", kstate(L1, "a"), "shown")
kpass(L1, ["a"])
expect("shown + use: shown", kstate(L1, "a"), "shown")
kpass(L1, [])
expect("shown + not used: leaving", kstate(L1, "a"), "leaving")
expect("leaving keeps its item", kitem(L1, "a"), ida)
at(400.6); kpass(L1, ["a"])
expect("leaving + use: turns round, entering", kstate(L1, "a"), "entering")
expect("leaving + use: the same item", kitem(L1, "a"), ida)
expect("turned round once", kcounts(L1)[3], 1)
kpass(L1, [])
expect("entering + not used: leaving", kstate(L1, "a"), "leaving")
at(400.9); kpass(L1, [])
expect("leaving + before its time: still leaving", kstate(L1, "a"), "leaving")
at(401.01); kpass(L1, [])
expect("leaving + its time up: released", (kstate(L1, "a"), kitem(L1, "a"), list(g.RELEASED.values())), (None, None, ["a"]))
expect("released: hidden and back in the pool", kcounts(L1)[:2], (0, 1))
kpass(L1, ["b"])
expect("the pool hands its item to a new key", kitem(L1, "b"), ida)
kpass(L1, ["b", "a"])
expect("a key with no free item gets a new one", kcounts(L1)[2], 2)
check_eq(faultsF, [], "motion F: keyed items, timed: absent, entering, shown, leaving, released against use, no use and "
         "time; a key used while leaving turns round with its own item")

# A pool never hands out an item still leaving
L2 = g.KLIST("enter", "leave")
at(410)
kpass(L2, ["x"]); at(410.5); kpass(L2, ["x"])
idx = kitem(L2, "x")
kpass(L2, ["y"])
check(kstate(L2, "x") == "leaving" and kitem(L2, "y") != idx and kitem(L2, "x") == idx,
      "motion F: an item that is still leaving is never handed to another key: %r" % ((kitem(L2, "y"), idx),))

# No time (as both panels use it until they move): a new key is shown in the pass that brings it, a gone key released
# in the pass that drops it
L3 = g.KLIST(None, None)
at(420)
kpass(L3, ["a", "b"])
r1 = (kstate(L3, "a"), kstate(L3, "b"))
kpass(L3, ["b"])
check(r1 == ("shown", "shown") and kstate(L3, "a") is None and list(g.RELEASED.values()) == ["a"] and kcounts(L3)[:2] == (1, 1),
      "motion F: with no time a key passes entering and leaving in one pass: %r" % (r1,))

# Gates: motion off, a held owner, a hidden owner: timed lists pass at once too
for name, on, off in (("motion off", lambda: P.SetSetting("motion", False), lambda: P.SetSetting("motion", True)),
                      ("held", lambda: M.Hold(g.OWNER, True), lambda: M.Hold(g.OWNER, False)),
                      ("hidden", lambda: g.OWNER.Hide(g.OWNER), lambda: g.OWNER.Show(g.OWNER))):
    L4 = g.KLIST("enter", "leave")
    on()
    kpass(L4, ["a"]); s1 = kstate(L4, "a")
    kpass(L4, []); s2 = kstate(L4, "a")
    off()
    check(s1 == "shown" and s2 is None, "motion F: %s: a timed list enters and leaves at once: %r" % (name, (s1, s2)))

# A key that comes back after its release gets its own item again while it waits in the pool (the paper doll keeps
# its 3D model)
L5 = g.KLIST(None, None)
kpass(L5, ["a", "b", "c"])
ids5 = {k: kitem(L5, k) for k in "abc"}
kpass(L5, [])
kpass(L5, ["b"])
kpass(L5, ["b", "c", "a"])
check({k: kitem(L5, k) for k in "abc"} == ids5 and kcounts(L5)[2] == 3,
      "motion F: keys back after their release get their own items again: %r" % ({k: kitem(L5, k) for k in "abc"},))

# Release forgets the key's channels: a key back later starts at its first target, nothing moves from before
L6 = g.KLIST(None, None)
kpass(L6, ["q"])
mk = L6.Get(L6, "q").motionKey
M.To(g.OWNER, mk, "v", 5, "bar", g.APPLY, "kq")
M.To(g.OWNER, mk, "v", 9, "bar", g.APPLY, "kq")
moving = M.Channel(g.OWNER, mk, "v") is not None
kpass(L6, [])
check(mk == "k:q" and moving and M.Channel(g.OWNER, mk, "v") is None and M.Target(g.OWNER, mk, "v") is None,
      "motion F: a released key's channels land and are forgotten (motion key %r)" % mk)

# Never two items for one key, 1,000 joins and leaves: no item leaked, the pool bounded by the most keys at once
rng = random.Random(7)
L7 = g.KLIST("enter", "leave")
faults7, most = [], 0
t = 430.0
keys = list(range(1, 13))
for step in range(1000):
    t += rng.choice((0.05, 0.2, 0.5))
    at(t)
    used = [k for k in keys if rng.random() < 0.4]
    kpass(L7, used)
    seen = {}
    for k in keys:
        it = kitem(L7, k)
        if it is not None:
            if it in seen:
                faults7.append("step %d: keys %r and %r share item %r" % (step, seen[it], k, it))
            seen[it] = k
        if k in used and kstate(L7, k) not in ("entering", "shown"):
            faults7.append("step %d: key %r used but %r" % (step, k, kstate(L7, k)))
    n, pool, made, _ = kcounts(L7)
    most = max(most, n)
    if n + pool != made:
        faults7.append("step %d: %d held + %d pooled != %d made" % (step, n, pool, made))
check_eq(faults7[:5], [], "motion F: 1,000 random passes: never two keys on one item, every item held or pooled")
check(kcounts(L7)[2] <= most, "motion F: no more items made than keys held at once (%d made, at most %d held)"
      % (kcounts(L7)[2], most))
at(t + 10); kpass(L7, []); at(t + 11); kpass(L7, [])
check(kcounts(L7)[0] == 0 and kcounts(L7)[1] == kcounts(L7)[2], "motion F: every key gone, every item back in the pool")

# ---------------------------------------------------------------------------
# I. Random sessions (property)
# ---------------------------------------------------------------------------
TEXTS = ["Checking...", "57 fps", "61 fps", "None", "2 unspent", "12/36 free", "9/36 free", "Ready enough, I suppose",
         "Kind of ready", "Forêt d'Elwynn", "Marché de l'Ouest", "1/3", "3/3", "Offline for 28 min", ""]
KINDS = ["bar", "layout", "fade", "color", "enter", "leave"]


def session(seed, events=500):
    rng = random.Random(seed)
    settle_all()
    P.SetSetting("motion", True)
    M.Hold(g.OWNER, False)
    g.OWNER.shown = True
    t = 1000.0 * seed
    at(t)
    last, lastText, faults = {}, {}, []
    nkeys = ["r%d" % i for i in range(12)]
    tkeys = ["rt%d" % i for i in range(6)]
    for k in nkeys:
        M.To(g.OWNER, k, "v", 0, "bar", g.APPLY, k)
        last[k] = 0
    for k in tkeys:
        M.Text(g.OWNER, k, g.TEXTFS(k, 60 if k == "rt0" else None), "Checking...", "text")
        lastText[k] = "Checking..."
    for ev in range(events):
        roll = rng.random()
        if roll < 0.45:
            k = rng.choice(nkeys)
            v = rng.choice([0, 1, 5, 36, 100, 0.5, rng.uniform(-50, 200)])
            M.To(g.OWNER, k, "v", v, rng.choice(KINDS), g.APPLY, k)
            last[k] = v
        elif roll < 0.75:
            k = rng.choice(tkeys)
            s = rng.choice(TEXTS)
            col = rng.choice([None, (1, 0, 0), (0.3, 0.76, 0.3)])
            kind = rng.choice(["text", "text", "perf", "offline"])
            if col:
                M.Text(g.OWNER, k, g.TEXTFS(k), s, kind, *col)
            else:
                M.Text(g.OWNER, k, g.TEXTFS(k), s, kind)
            lastText[k] = s
        elif roll < 0.8:
            M.Settle(rng.choice([g.OWNER, None]))
        elif roll < 0.84:
            M.Hold(g.OWNER, rng.random() < 0.5)
        elif roll < 0.87:
            g.OWNER.shown = not g.OWNER.shown
        elif roll < 0.9:
            P.SetSetting("motion", rng.random() < 0.6)
        elif roll < 0.93:
            t += rng.choice([0.3, 5])                    # a hitch
        elif roll < 0.95:
            t -= 0.5                                     # a loading screen's clock
        steps = rng.randint(0, 8)
        for _ in range(steps):
            t += 1 / 60
            tick(t)
            for k in nkeys:
                v = g.VALS[k]
                if v != v:
                    faults.append("seed %d event %d: %s is NaN" % (seed, ev, k))
                ch = M.Channel(g.OWNER, k, "v")
                if ch and not ch.waiting:
                    lo, hi = min(ch.p0, ch.p1), max(ch.p0, ch.p1)
                    if not (lo - 1 <= v <= hi + 1):
                        faults.append("seed %d event %d: %s %.3f outside %.3f to %.3f" % (seed, ev, k, v, lo, hi))
            if P.MotionIdle() and g.DRIVING():
                faults.append("seed %d event %d: idle with the driver running" % (seed, ev))
            n, _, _, _ = M.Counts()
            texts_moving = [M.Channel(g.OWNER, k, "text") for k in tkeys]
            cells = sum(c.n for c in texts_moving if c)
            if g.LOOSE() != 2 * cells:
                faults.append("seed %d event %d: %d glyphs shown for %d cells" % (seed, ev, g.LOOSE(), cells))
        if len(faults) > 5:
            break
    # the end: motion settled equals motion off
    M.Hold(g.OWNER, False)
    g.OWNER.shown = True
    P.SetSetting("motion", True)
    for _ in range(300):
        t += 1 / 60
        tick(t)
    settle_all()
    for k in nkeys:
        if g.VALS[k] != last[k]:
            faults.append("seed %d: %s settled on %r, its last target %r" % (seed, k, g.VALS[k], last[k]))
    for k in tkeys:
        fs = g.TEXTFS(k)
        if fs.text != lastText[k] or fs.GetAlpha(fs) != 1:
            faults.append("seed %d: %s shows %r (alpha %r), its last text %r" % (seed, k, fs.text, fs.GetAlpha(fs), lastText[k]))
    if g.LOOSE() or g.DRIVING():
        faults.append("seed %d: glyphs left (%d) or the driver running" % (seed, g.LOOSE()))
    return faults


faultsI = []
for seed in (1, 2, 3):
    faultsI += session(seed)
check_eq(faultsI[:8], [], "motion I: 3 random sessions of 500 events: every frame no NaN, nothing past its target, the "
         "driver off when idle, two glyphs per moving cell; settled, every value and text is its last target (seed in "
         "each fault to replay)")

# ---------------------------------------------------------------------------
# L. Budgets and memory
# ---------------------------------------------------------------------------
settle_all()
P.SetSetting("motion", True)
lua.execute("PR.Motion.KINDS.bar.duration = 20; PR.Motion.KINDS.text.duration = 20; PR.Motion.KINDS.text.count = 20")
at(5000)
for i in range(30):
    to("L%d" % i, 0)
    to("L%d" % i, 100)
for i in range(6):
    fs = g.TEXTFS("L%d" % i)
    M.Text(g.OWNER, "Lt%d" % i, fs, "Checking...")
    M.Text(g.OWNER, "Lt%d" % i, fs, "%d/36 free" % (i + 3))
tick(5000.01)
work = lua.execute(r"""
local before = WIDGET_CALLS
TICK(5000.02)
return WIDGET_CALLS - before
""")
check(work <= 300, "motion L: one frame with 30 numbers and 6 texts moving: at most 300 widget calls", work)
garbage = lua.execute(r"""
local t = 5000.02
collectgarbage("collect")
collectgarbage("stop")
-- a collection shrinks Lua's stack, and the first frames after it grow it back (about 1.5 KB, once; since 9 Dec 2026,
-- the party panel's motion loaded, in the second frame): counted from there
for _ = 1, 3 do t = t + 1 / 60; TICK(t) end
local before = collectgarbage("count")
for i = 1, 600 do t = t + 1 / 60; TICK(t) end
local kb = collectgarbage("count") - before
collectgarbage("restart")
return kb
""")
check(garbage < 0.5, "motion L: no garbage per frame: 600 moving frames make less than 0.5 KB", "%.2f KB" % garbage)
# a whole party's rows arriving at once: 150 channels in a frame
settle_all()
for i in range(150):
    to("LL%d" % i, 0)
for i in range(150):
    to("LL%d" % i, 50)
burst = lua.execute(r"""
local t, t0 = NOW, os.clock()
for i = 1, 60 do TICK(t + i / 60) end
assert(DRIVING(), "still moving after a second")
return (os.clock() - t0) / 60 * 1000
""")
check(burst < 2.0, "motion L: 150 channels moving: under 2 ms a frame (the fake client)", "%.3f ms" % burst)
lua.execute("PR.Motion.KINDS.bar.duration = 0.65; PR.Motion.KINDS.text.duration = 1.0; PR.Motion.KINDS.text.count = 0.9")
settle_all()
idle = lua.execute("local b = WIDGET_CALLS; for i = 1, 60 do TICK(5200 + i / 60) end; return WIDGET_CALLS - b")
check(idle == 0 and not g.DRIVING(), "motion L: idle, no work per frame and no OnUpdate", idle)

# ---------------------------------------------------------------------------
# M. Layers and the switch
# ---------------------------------------------------------------------------
src = open(os.path.join(REPO, "Motion.lua"), encoding="utf-8").read()
check(src.startswith("-- Layer: presentation\n"), "motion M: Motion.lua is on the presentation layer")
defs = {d.key: d for d in P.SETTINGS.values()}
check(defs.get("motion") is not None and defs["motion"].kind == "bool" and defs["motion"].default is True
      and P.Setting("motion") is True, "motion M: the setting motion in PR.SETTINGS, on by default")
check("MotionIdle" in list(lua.eval("getmetatable")(g.AllSet.Windows).values()),
      "motion M: AllSet.Windows.MotionIdle on the interface")

# Waiting words (the one hover, step 2, 13 Dec 2026: the waiting rule in the panels): a text that ends in "..." is a
# value on its way; its three dots light up one after another (one timer for every window and hover) while its owner is
# shown and may move; the font string keeps the word (readers see it plain at every step but the lit one, which is the
# same word in colour codes); the timer stops when the word goes, the owner hides or motion is off, the word put back
settle_all()
M.Unwait(g.OWNER); M.Unwait(g.OTHER)       # the waiting words the checks above left
fs = g.TEXTFS("wait")
t0 = M.Now() + 1          # the clock never goes back: on from where it is
at(t0)
M.Text(g.OWNER, "wait", fs, "Measuring...", "text", 0.5, 0.5, 0.5)
check(M.WaitRuns(), "motion W: a waiting word starts the dots' timer")
wf = M.waitFrame
seen = set()
for i in range(30):
    at(t0 + (i + 1) * 0.05)
    wf.GetScript(wf, "OnUpdate")(wf, 0.05)
    seen.add(fs.text)
check(len(seen) == 3 and all(P.PlainText(t) == "Measuring..." and "|cff" in t for t in seen),
      "motion W: the dots light up one after another, the word stays the word", sorted(seen))
M.Text(g.OWNER, "wait", fs, "44 fps", "text", 0.25, 0.9, 0.25)
wf.GetScript(wf, "OnUpdate")(wf, 0.05)
settle_all()
check(not M.WaitRuns() and fs.text == "44 fps", "motion W: the value arrives, the dots stop and leave it alone %r" % fs.text)
M.Text(g.OWNER, "wait", fs, "Checking...", "text")
settle_all()
M.Text(g.OWNER, "wait", fs, "Checking...", "text")
check(M.WaitRuns(), "motion W: the same waiting word again (a redraw) keeps the dots going")
g.OWNER.Hide(g.OWNER)
wf.GetScript(wf, "OnUpdate")(wf, 0.05)
check(not M.WaitRuns() and fs.text == "Checking...", "motion W: its window hidden, the timer stops, the word put back")
g.OWNER.Show(g.OWNER)
P.SetSetting("motion", False)
M.Text(g.OWNER, "wait2", g.TEXTFS("wait2"), "Loading...", "text")
check(not M.WaitRuns(), "motion W: with motion off the word stands still (no timer)")
P.SetSetting("motion", True)
# a word wider than its box wraps, and a wrap inside a dot's colour code draws the code as letters (23 Dec 2026): it
# keeps its dots still, while a box wide enough for it, or no width of its own, lights them
narrow = g.TEXTFS("wait3")
narrow.SetWidth(narrow, 30)
M.Text(g.OWNER, "wait3", narrow, "Checking...", "text")
settle_all()
check(not M.WaitRuns() and narrow.text == "Checking...", "motion W: a word wider than its box keeps its dots still %r" % narrow.text)
wide = g.TEXTFS("wait4")
wide.SetWidth(wide, 120)
M.Text(g.OWNER, "wait4", wide, "Checking...", "text")
settle_all()
check(M.WaitRuns(), "motion W: a word in a box that holds it lights its dots")
M.Unwait(g.OWNER)
check(M.IsWaiting("Checking...") and M.IsWaiting("Loading...") and not M.IsWaiting("...") and not M.IsWaiting("41 fps"),
      "motion W: a waiting word ends in three dots")


# ---------------------------------------------------------------------------
# A moving glyph is drawn as the text that lands (15 Dec 2026: a bar's words jumped when they landed)
# ---------------------------------------------------------------------------
look = lua.execute(r"""
local fs = OWNER:CreateFontString(nil, "OVERLAY")
fs:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
fs:SetShadowOffset(0, 0)
fs:SetShadowColor(0, 0, 0, 0)
PR.Motion.Text(OWNER, "glyphlook", fs, "44 ms", "text")
PR.Motion.Text(OWNER, "glyphlook", fs, "61 ms", "text")
local c = PR.Motion.Channel(OWNER, "glyphlook", "text")
local a = c.cells[1].a
local x, y = a:GetShadowOffset()
local ca = select(4, a:GetShadowColor())
return x .. "," .. y .. "," .. tostring(ca)
""")
check(look == "0,0,0", "motion E: a moving glyph takes its font string's shadow, not its font object's", look)

# the glyphs' widths add up to the whole text's at the end, so the text that lands isn't squeezed on the last frame, and
# at the start to the text at rest's, so it isn't squeezed on the first frame either (until 367-alpha it was)
GLYPH_FIT = r"""function(key, before, after)
    local fs = OWNER:CreateFontString(nil, "OVERLAY")
    fs:SetWidth(200)
    PR.Motion.Text(OWNER, key, fs, before, "text")
    local rest = fs:GetStringWidth()
    PR.Motion.Text(OWNER, key, fs, after, "text")
    local c = PR.Motion.Channel(OWNER, key, "text")
    local first, last = 0, 0
    for i = 1, c.n do first, last = first + c.cells[i].w, last + c.cells[i].wb end
    fs:SetText(after)
    return math.abs(first - rest) < 0.01, math.abs(last - fs:GetStringWidth()) < 0.01
end"""
glyph_fit = lua.eval(GLYPH_FIT)
check(glyph_fit("fitw", "44 ms", "61 ms")[1],
      "motion E: the glyphs' end widths add up to the whole text's width (no squeeze on the last frame)")
check(glyph_fit("fits", "Westfall", "Tanaris")[0],
      "motion E: the glyphs' first widths add up to the width of the text that was there (no squeeze on the first frame)")
