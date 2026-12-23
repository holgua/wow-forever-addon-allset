"""Every frame of a movement, looked at as the game draws it (Holger, 23 Dec 2026: "come up with good approaches to test
these things yourself"). Until then the tests looked at chosen moments of a movement or followed one number of it; the
faults players saw were in the frames between: tiles sliding over the next level band (until 346-alpha), a header's texts
jumping when its column changed (until 339-alpha), counted words squeezed as they landed (until 314-alpha).

    film(w, viewer, act).faults()   act() starts the movement; from then on 60 frames a second pass until everything has
                                    landed, and the faults come back, as sentences

What every frame must hold, on every text and drawn piece of every window that is open (tests/visual.lua, FRAME):
  1. no text over another text of its window, and nothing solid drawn over a text (the pictures' own rules: visual.py)
  2. nothing outside its window that isn't there before or after the movement too (side tabs sit outside on purpose)
  3. nothing jumps: an edge of a piece moves no further in one frame than the frames around it and what Motion's curve can
     add in one frame (the kinds' durations, Motion.lua). A value drawn at once on purpose may: the line that sets it says
     "-- snap: <why>", or its kind has no duration (offline, snap), or it is drawn for the first time or while its window is
     held (opening, another player). So an exception is written where the add-on makes it, never in a test.
"""
import gc
import json
import re

import harness
import visual

FPS = 60
SLACK = 4               # where a piece is adds up four values at most, each rounded as it moves: the middle of its window and its
                        # column (whole screen pixels, Motion.Pixel), its part of the column and its own width (whole units)
CHANGEOVER = 0.9        # a text and its glyphs, as one takes over from the other: one screen pixel (0.85), what rounding the
                        # glyphs' places moves its edges
SIDES = ("left edge", "lower edge", "right edge", "upper edge")
ROOTS = ("AllSetDetailsPanel", "AllSetPartyPanel", "AllSetDungeonPanel", "AllSetQuestPanel", "AllSetBossPanel")


class Piece:
    """One text or drawn piece in one frame"""
    __slots__ = ("id", "look", "rect", "alpha", "ink", "boxes", "place", "clip")

    def __init__(self, line, looks):
        v = line.split()
        self.id, self.look = int(v[0]), looks[int(v[1])]
        n = [float(x) for x in v[2:]]
        self.rect, self.alpha, clip = n[:4], n[4], n[5:]
        self.clip = clip
        look, t = self.look, self.look["t"]
        if t == "glyph" or t == "window" or t == "clip":
            self.ink, self.boxes = None, []
        elif t == "fill":
            self.ink, self.boxes = None, [self.rect]
        else:
            look["rect"], look["alpha"] = self.rect, self.alpha         # the look is a DUMP's node but for these two
            if "words" not in look:
                look["words"] = t == "text" and visual._plain(look["text"]).strip() != ""
            self.ink = visual._ink(look) if look["words"] else None
            self.boxes = visual._solid(look) if t != "text" and not look.get("over") else []
        self.place = self.ink or self.rect          # where it is, whatever of it shows
        if clip:
            if self.ink:
                self.ink = _cut(self.ink, clip)
            self.boxes = [b for b in (_cut(b, clip) for b in self.boxes) if b]

    def says(self):
        return repr(visual._plain(self.look["text"])) if self.look["t"] == "text" else None


def _cut(a, b):
    r = [max(a[0], b[0]), max(a[1], b[1]), min(a[2], b[2]), min(a[3], b[3])]
    return r if r[2] > r[0] and r[3] > r[1] else None


class Film:
    """The frames of one movement and what is wrong in them"""

    def __init__(self, w, viewer):
        self.w, self.viewer, self.g = w, viewer, w.g(viewer)
        lua = w.clients[viewer]
        self.M = self.g.PR.Motion
        self.roots = [self.g[n] for n in ROOTS if self.g[n]]
        self.g.FRAMES_START(lua.table_from(self.roots), self.M)
        self.looks, self.memo, self.frames, self.sets = {}, {}, [], []
        self.lines, self.moved = None, set()        # the last frame's lines; the pieces any frame drew otherwise

    def take(self):
        text, looks, sets = self.g.FRAME()
        for n, look in json.loads(looks) if looks else ():
            self.looks[int(n)] = look
        memo, pieces = self.memo, []
        lines = text.split("\n") if text else []
        for line in lines:
            p = memo.get(line)
            if p is None:
                p = memo[line] = Piece(line, self.looks)
            pieces.append(p)
        now = set(lines)
        if self.lines is not None:
            self.moved.update((memo[x].id, memo[x].look["t"]) for x in now ^ self.lines)
        self.lines = now
        self.frames.append(pieces)
        self.sets.append(sets)

    def step(self):
        """One frame of the game: its timers and messages, the windows' OnUpdate, Motion's"""
        g = self.g
        self.w.run(1 / FPS)
        for f in self.roots:
            if f.shown and f.sc.OnUpdate:
                f.sc.OnUpdate(f, 1 / FPS)
        if self.M.driver.sc.OnUpdate:
            self.M.driver.sc.OnUpdate(self.M.driver, 1 / FPS)
        if g.FRAME_DRAWN():
            self.take()
        else:                       # nothing was placed, written or faded since the frame before
            self.frames.append(self.frames[-1])
            self.sets.append(None)

    def name(self, p):
        return p.says() or self.g.FRAME_NAME(p.id)

    # -----------------------------------------------------------------------------------------------------------------
    def crossings(self):
        """Rule 1: a text over a text, a solid piece over a text"""
        faults, before = {}, set()
        for n, pieces in enumerate(self.frames):
            now = set(map(id, pieces))
            new = now - before                      # a pair that stood in the frame before too was looked at there
            before = now
            if not new:
                continue
            texts = [(i, p.ink) for i, p in enumerate(pieces) if p.ink and p.alpha >= 0.05]
            fresh = lambda a, b: id(pieces[a]) in new or id(pieces[b]) in new
            same = lambda a, b: pieces[a].look["root"] == pieces[b].look["root"]
            for a, b in visual.crossing(texts, texts, 1, lambda a, b: a < b and same(a, b) and fresh(a, b)
                                        and min(pieces[a].alpha, pieces[b].alpha) >= 0.3):
                self.add(faults, (pieces[a].id, pieces[b].id), n, "%s over %s", pieces[b], pieces[a])
            solids = [(i, box) for i, p in enumerate(pieces) for box in p.boxes]
            for a, b in visual.crossing(texts, solids, 1, lambda a, b: b > a and same(a, b) and fresh(a, b)):
                self.add(faults, (pieces[a].id, pieces[b].id), n, "%s drawn over %s", pieces[b], pieces[a])
        return self.told(faults)

    def outside(self):
        """Rule 2: a text, a bar's fill or an icon past its window's edge"""
        def out(pieces):
            window = {p.look["root"]: p.rect for p in pieces if p.look["t"] == "window"}
            for p in pieces:
                w = window.get(p.look["root"])
                box = p.ink or (p.boxes[0] if p.boxes and not p.look.get("atlas") else None)
                if box and w and p.alpha >= 0.05 and p.look["t"] != "window" and not visual._inside(box, w, 1):
                    yield p
        meant = {p.id for pieces in (self.frames[0], self.frames[-1]) for p in out(pieces)}
        faults = {}
        for n, pieces in enumerate(self.frames):
            for p in out(pieces):
                if p.id not in meant:
                    self.add(faults, p.id, n, "%s outside its window", p)
        return self.told(faults)

    def jumps(self):
        """Rule 3: an edge that moves further in one frame than the frames around it and the curve allow"""
        quickest = min(k.duration for k in self.M.KINDS.values() if k.duration > 0) * FPS       # in frames
        gain = 6 / quickest ** 2            # the curve's speed changes by at most 6 x its way / duration^2 (3u^2 - 2u^3)
        moved = self.moved
        at = [{k: p for p in pieces if (k := (p.id, p.look["t"])) in moved} for pieces in self.frames]
        faults = {}

        def far(d, near, way):
            """Whether a step of d is a jump: near, the steps before and after it; way, what is seen of its whole way (an
            edge may hide the rest: 1.5 x way / duration is its top speed)"""
            near = [x if d > 0 else -x for x in near if x is not None]
            return near and abs(d) - max(near) > SLACK + gain * max(way, abs(d) * quickest / 1.5)

        def fault(n, p, side, d):
            why = list(self.g.FRAME_WHY(p.id, self.sets[n]).values()) if self.sets[n] else []
            if not any(x.endswith(")") for x in why):
                self.add(faults, (n, tuple(sorted(why))), n, "%%s: its %s jumps %.1f (%s)" % (
                    side, d, "; ".join(why[:6]) or "nothing set"), p)

        for key in moved:
            line = [f.get(key) for f in at]
            seen = [p if p is not None and p.alpha >= 0.05 else None for p in line]
            if key[1] == "text":            # its letters as one text and as glyphs that move: the same place as it changes over
                for n, (a, b) in enumerate(zip(seen, seen[1:]), 1):
                    if a and b and ("glyphs" in a.look) != ("glyphs" in b.look) and ("glyphs" in a.look or a.look["lines"] == b.look["lines"]):
                        for edge in (0, 2):
                            d = b.place[edge] - a.place[edge]
                            if abs(d) > CHANGEOVER:
                                fault(n, b, SIDES[edge], d)
                seen = [p if p and "glyphs" not in p.look else None for p in seen]
            for edge in ("middle",) if key[1] == "glyph" else range(4):
                xs = [None if p is None else (p.place[0] + p.place[2]) / 2 if edge == "middle" else p.place[edge] for p in seen]
                there = [x for x in xs if x is not None]
                if not there or max(there) - min(there) <= SLACK:
                    continue
                go = [None if a is None or b is None else b - a for a, b in zip(xs, xs[1:])]
                for i, d in enumerate(go):
                    if d is not None and (d > SLACK or d < -SLACK) and far(d, go[max(0, i - 1):i] + go[i + 1:i + 2], max(there) - min(there)):
                        n = i + 1
                        if key[1] == "clip" and not (self.cuts(n - 1, seen[i], edge) or self.cuts(n, seen[n], edge)):
                            continue
                        fault(n, seen[n], edge if edge == "middle" else SIDES[edge], d)
        return self.told(faults)

    def cuts(self, n, clip, edge):
        """Whether the edge of a frame that clips cuts something in this frame"""
        x = clip.rect[edge]
        far = lambda p: p.place[edge] < x - 1 if edge < 2 else p.place[edge] > x + 1
        return any(p.clip and abs(p.clip[edge] - x) < 0.01 and far(p) for p in self.frames[n])

    # -----------------------------------------------------------------------------------------------------------------
    def add(self, faults, key, n, text, *pieces):
        if key in faults:
            faults[key][1] = n
        else:
            faults[key] = [n, n, text % tuple(self.name(p) for p in pieces)]

    def told(self, faults):
        return ["frame %d to %d of %d: %s" % (a, b, len(self.frames) - 1, text) for a, b, text in faults.values()]

    def faults(self):
        return self.crossings() + self.outside() + self.jumps()


def film(w, viewer, act, seconds=3.0, wait=8.0):
    """act() and the movement it starts, frame by frame (1/60 s) until everything has landed; seconds at most after it
    began, wait at most until it begins (another player's change takes a message). The Film, its frames taken"""
    reel = Film(w, viewer)
    M = reel.M
    reel.take()
    act()
    starts, began, still = M.starts, None, 0
    reel.take()
    while True:
        reel.step()
        idle = reel.g.PR.MotionIdle()
        if began is None and (M.starts != starts or not idle):
            began = len(reel.frames)
        n = len(reel.frames)
        if began is None:
            if n > wait * FPS:
                break
        else:
            still = still + 1 if idle else 0
            if still > 6 or n - began > seconds * FPS:
                break
    return reel


# ---------------------------------------------------------------------------------------------------------------------
# What the movement files share (tests/areas/movements_*.py)
# ---------------------------------------------------------------------------------------------------------------------
class Movements:
    """The movements of one test file, each filmed and checked: moves("party: a player leaves", act). known: the movements
    that still draw one thing over another or past their window, each with why; only that is let through, and one that no
    longer does it fails until it is off the list. sometimes: the ones of known that don't do it in every run (a new
    player's rows arrive in no fixed order), so not doing it once proves nothing"""

    def __init__(self, known=None, sometimes=()):
        self.sometimes = sometimes
        self.known, self.still_faulty, self.asked = known or {}, {}, set()
        self.w = None

    def world(self, p, tall=False, asleep=None):
        """The group, its leader's windows drawn as the pictures draw them; asleep: a player whose AllSet says nothing"""
        p[0].update(record=True, window=True)
        w = self.w = harness.World(p)
        if asleep:
            w.suspend(asleep)
        for n in w.clients:
            if n != asleep:
                w.fire(n, "PLAYER_ENTERING_WORLD", True, False)
        g = w.g(harness.LEAD)
        if asleep:                              # the group never settles: messages wait for the sleeper
            g.SlashCmdList.ALLSET(""); w.run(90)
        else:
            w.check(harness.LEAD); w.settle(); w.run(70)
        g.VISUAL_SETUP()
        if tall:
            g.UIParent.h = 2000
        return w, g, g.PR

    def __call__(self, name, act, still=False):
        """The movement act() starts, filmed and looked at; still: it is drawn in place, nothing may move"""
        gc.disable()                    # the pieces of all frames are kept: walking them again and again takes a third
        reel = film(self.w, harness.LEAD, act, wait=0.2 if still else 8)
        began = any(reel.sets[n] for n in range(2, len(reel.sets)))
        faults = reel.faults()
        gc.enable()
        if name in self.known:
            place = [f for f in faults if " over " in f or f.endswith(" outside its window")]
            self.still_faulty[name] = bool(place)
            faults = [f for f in faults if f not in place]
        harness.check(not faults and began != still, "every frame: %s (%d frames)" % (name, len(reel.frames) - 1),
                      "\n".join(faults[:6]) or ("it moved" if still else "nothing moved"))
        self.asked.update(self.w.g(harness.LEAD).MOTION_ASKED.keys())

    def end(self, files):
        """The last checks of a file: what is on known is still so, and every window file it covers moved something"""
        harness.check_eq([n for n in self.known if not self.still_faulty.get(n) and n not in self.sometimes], [],
                         "every frame: every movement on KNOWN still draws what it is there for (else take it off)")
        moved = {a.split(":")[0] for a in self.asked}
        harness.check_eq([f for f in files if f not in moved], [],
                         "every frame: a value of every window this file covers moved (%s)" % ", ".join(files))


def member(w, i, **what):
    w.members[i].update(what)
    if "online" in what:
        harness.roster_update(w)
    else:
        w.sync_roster(frames=False)


def quests(w, who, log):
    lua = w.clients[who]
    w.g(who).QUESTS = lua.table_from([lua.table_from({"id": q, "level": level, "ready": ready}) for q, level, ready in log])


def bags(w, who, more):
    b = w.g(who).BAGS[0]
    b.free = b.free + more
    w.fire(who, "BAG_UPDATE_DELAYED")


def worn(w, who, left):
    """The chest at left of its 100 durability"""
    w.g(who).DURABILITY[5] = w.clients[who].table_from([left, 100])
    w.fire(who, "UPDATE_INVENTORY_DURABILITY")


def click(b):
    b.sc.OnClick(b, "LeftButton")


def leave_and_join(moves, window):
    w, dax = moves.w, moves.w.members[3]

    def leave():
        w.members.pop(3); harness.roster_update(w)

    def join():
        w.members.insert(3, dax); harness.roster_update(w)
    moves(window + ": a player leaves", leave)
    moves(window + ": a player joins", join)


def quest_party():
    """The party with quests to share, turn in and look at"""
    p = harness.party()
    page = dict(summary="Bring 15 Red Leather Bandanas to Scout Riell.", text="The Defias wear red bandanas.",
                choices=[], rewards=[(2002, 1)], xp=900, money=200)
    p[0]["quests"] = [(135, 18, False), (153, 18, True), (103, 19, False), (9, 14, False)]
    p[0]["quest_objs"] = {135: [("Defias Pillager slain", 3, 10), ("Defias Looter slain", 6, 6)]}
    p[0]["quest_pages"] = {135: dict(summary="Kill 10 Defias Pillagers and 6 Defias Looters.",
                                     text="The Defias Brotherhood has moved into the hills.", choices=[(2000, 1), (2001, 1)],
                                     rewards=[], xp=1450, money=1250)}
    p[1]["quests"] = [(135, 18, False), (103, 19, False), (9, 14, False), (214, 18, False)]
    p[1]["quest_objs"] = {135: [("Defias Pillager slain", 7, 10), ("Defias Looter slain", 2, 6)],
                          214: [("Red Leather Bandana", 4, 15)]}
    p[1]["quest_pages"] = {214: page}
    p[1].update(xp=(16000, 24000, 0))
    p[2]["quests"] = [(65, 17, True), (135, 18, False), (153, 18, True), (103, 19, False), (9, 14, False), (214, 18, False)]
    p[2]["quest_objs"] = {214: [("Red Leather Bandana", 9, 15)]}
    p[2]["quest_pages"] = {214: page}
    return p
