"""Reads the last `/allset-tests` run from the game's saved variables and turns it into a report: the results, what
the game answered to each probe next to what the fake client answers, each screen drawn from its saved pieces, and the
screenshots every run takes cut to each screen (Holger, 6 Dec 2026: runs come to the conversation through
his connected computer, not through GitHub).

The game writes the run to WTF/Account/<account>/SavedVariables/AllSet-Tests.lua on the next /reload or logout.

For a design review (Holger, 8 Dec 2026, `.claude/skills/design-review/SKILL.md`) the report also writes, into
<out>/screens/, every screenshot of the run (and the earlier runs it carries) cut at full size to its screen, named by
screen; a hover or click a second copy with its place outlined (the game's screenshots stay clean); and
<out>/measurements.txt: per screen its grid (the edges most of its pieces share) and its rhythm (the steps between its
rows), from the saved boxes, and the screenshots taken at the wrong moment (nothing of AllSet's shown).

Run:  python scripts/selftest_report.py <WoW Forever folder, or AllSet-Tests.lua>  [--out DIR] [--fake FILE] [--zip]
                                                                                    [--tidy [--delete]] [--purge]
      --out     where the report goes (default: selftest-report/ here)
      --fake    the fake client's run, written by `python tests/run_tests.py screens` (default:
                tests/visual/out/selftest.json); left out of the report when it isn't there
      --zip     only pack AllSet-Tests.lua and the run's screenshots into one zip to upload, no report
      --names   NAMES.txt: print which of the screenshot file names listed in it (one per line, as the game's
                Screenshots folder lists them) the run took, to copy only those from Holger's computer
      --tidy    move the run's screenshots into Screenshots/AllSet-Tests/<date of the run>/ and list the older runs' folders
                beyond the last two; with --delete, delete those (only once Holger allowed deletion on his computer)
      --purge   delete every screenshot the self test runs took: Screenshots/AllSet-Tests/ and the loose ones the saved
                run, the earlier runs it carries and the runs `/allset-tests purge` removed (their screenshot times,
                `shotTimes`) match by time; an add-on can't delete files (Holger, 12 Dec 2026: his go for deletion)
Needs pillow for the screenshots (pip install pillow); without it the report has no cut screenshots.
"""
import argparse
import datetime
import glob
import html
import json
import os
import re
import sys
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
SHOT_NAME = re.compile(r"WoWScrnShot_(\d\d)(\d\d)(\d\d)_(\d\d)(\d\d)(\d\d)\.(jpg|jpeg|png|tga)$", re.I)


# ------------------------------------------------------------------------------------------------------------------
# The saved variables file: Lua table literals, as the game writes them
class LuaReader:
    """Reads the game's SavedVariables format: `Name = value` lines, where a value is a string, number, boolean, nil
    or a table of `[key] = value,` and `value, -- [n]` entries"""

    def __init__(self, text):
        self.t, self.i = text, 0

    def ws(self):
        t = self.t
        while self.i < len(t):
            if t[self.i] in " \t\r\n":
                self.i += 1
            elif t.startswith("--", self.i):
                end = t.find("\n", self.i)
                self.i = len(t) if end < 0 else end + 1
            else:
                break

    def name(self):
        m = re.compile(r"[A-Za-z_][A-Za-z0-9_]*").match(self.t, self.i)
        if not m:
            raise ValueError("a name expected at %d" % self.i)
        self.i = m.end()
        return m.group(0)

    def string(self):
        q, out = self.t[self.i], []
        self.i += 1
        esc = {"n": "\n", "t": "\t", "r": "\r", "\\": "\\", '"': '"', "'": "'", "a": "\a", "b": "\b", "f": "\f",
               "v": "\v", "\n": "\n"}
        while True:
            c = self.t[self.i]
            if c == q:
                self.i += 1
                return "".join(out)
            if c == "\\":
                n = self.t[self.i + 1]
                if n.isdigit():
                    m = re.compile(r"\d{1,3}").match(self.t, self.i + 1)
                    out.append(chr(int(m.group(0))))
                    self.i = m.end()
                    continue
                out.append(esc.get(n, n))
                self.i += 2
                continue
            out.append(c)
            self.i += 1

    def value(self):
        self.ws()
        t, i = self.t, self.i
        c = t[i]
        if c in "\"'":
            return self.string()
        if c == "{":
            return self.table()
        m = re.compile(r"-?(?:0x[0-9a-fA-F]+|\d+\.?\d*(?:[eE][-+]?\d+)?|\.\d+(?:[eE][-+]?\d+)?|inf|nan)").match(t, i)
        if m:
            self.i = m.end()
            s = m.group(0)
            if "x" in s:
                return int(s, 16)
            if s.lstrip("-") in ("inf", "nan"):
                return float(s)
            f = float(s)
            return int(f) if f == int(f) and "." not in s and "e" not in s.lower() else f
        word = self.name()
        if word in ("true", "false"):
            return word == "true"
        if word == "nil":
            return None
        raise ValueError("an unknown value %r at %d" % (word, i))

    def table(self):
        self.i += 1
        arr, d = [], {}
        while True:
            self.ws()
            if self.t[self.i] == "}":
                self.i += 1
                break
            if self.t[self.i] == "[":
                self.i += 1
                k = self.value()
                self.ws()
                self.i += 1         # ]
                self.ws()
                self.i += 1         # =
                d[k] = self.value()
            else:
                save = self.i
                m = re.compile(r"[A-Za-z_][A-Za-z0-9_]*\s*=").match(self.t, self.i)
                if m and not self.t.startswith("==", m.end() - 1):
                    k = self.name()
                    self.ws()
                    self.i += 1
                    d[k] = self.value()
                else:
                    self.i = save
                    arr.append(self.value())
            self.ws()
            if self.i < len(self.t) and self.t[self.i] in ",;":
                self.i += 1
        # A table with keys 1..n only is a list, as the game writes them ([1] = ... or plain entries)
        if not d:
            return arr
        n = len(arr)
        if all(isinstance(k, int) for k in d) and sorted(d) == list(range(n + 1, n + 1 + len(d))):
            return arr + [d[k] for k in sorted(d)]
        for j, v in enumerate(arr):
            d[j + 1] = v
        return d

    def file(self):
        out = {}
        while True:
            self.ws()
            if self.i >= len(self.t):
                return out
            k = self.name()
            self.ws()
            self.i += 1             # =
            out[k] = self.value()


def read_saved(path):
    """The saved variables in one file, by name"""
    with open(path, encoding="utf-8", errors="replace") as f:
        return LuaReader(f.read()).file()


def find_saved(where):
    """AllSet-Tests.lua itself, or the newest one under a WoW Forever folder (WTF/Account/*/SavedVariables)"""
    if os.path.isfile(where):
        return where
    found = glob.glob(os.path.join(where, "WTF", "Account", "*", "SavedVariables", "AllSet-Tests.lua"))
    found += glob.glob(os.path.join(where, "_forever_", "WTF", "Account", "*", "SavedVariables", "AllSet-Tests.lua"))
    return max(found, key=os.path.getmtime) if found else None


TIDY = "AllSet-Tests"     # Screenshots/AllSet-Tests/<run>/: each run's screenshots, moved there by --tidy
KEEP = 2                  # runs kept by --tidy --delete (Holger, 8 Dec 2026: "the last two")


def shots_folder(saved_path):
    """The game's Screenshots folder beside WTF"""
    d = os.path.dirname(saved_path)
    for _ in range(4):
        d = os.path.dirname(d)
        if os.path.isdir(os.path.join(d, "Screenshots")):
            return os.path.join(d, "Screenshots")
    return None


# ------------------------------------------------------------------------------------------------------------------
# The run
def parse_piece(p):
    """One saved piece: kind|left,bottom,right,top|layer|strata|level|art|text"""
    parts = p.split("|", 6)
    if len(parts) < 7:
        return None
    try:
        rect = [int(x) for x in parts[1].split(",")]
    except ValueError:
        return None
    return {"kind": parts[0], "rect": rect, "layer": parts[2], "strata": parts[3], "level": parts[4],
            "art": parts[5], "text": parts[6]}


def local_start(header):
    """When the run started, in the player's own clock (the screenshots are named by it), or None"""
    try:
        return datetime.datetime.strptime(header.get("date", ""), "%Y-%m-%d %H:%M:%S")
    except ValueError:
        return None


def shot_time(name):
    m = SHOT_NAME.search(os.path.basename(name))
    if not m:
        return None
    mo, d, y, hh, mm, ss = (int(x) for x in m.groups()[:6])
    return datetime.datetime(2000 + y, mo, d, hh, mm, ss)


def match_shots(run, files, screens=None):
    """Each screen with a screenshot (its `shot`) and the file the game wrote for it: the one closest to the time it
    was taken, within 5 seconds. The screens of one step share a shot and so a file. The game names a file by the
    second, so shots taken in the same second are one file, the last one's: the earlier ones get none (a wrong picture
    is worse than none). With screens (names), only their shots take a file: files staged for those screens alone are
    not taken by another screen's shot a second away (16 Dec 2026: the 315 deploy's cards got the wrong pictures).
    Returns {screen index: path}."""
    start = local_start(run.get("header", {}))
    t0 = run.get("header", {}).get("started")
    if not start or not t0:
        return {}
    timed = [(shot_time(f), f) for f in files]
    timed = [(t, f) for t, f in timed if t]
    shots = {}      # shot number -> (time it was taken, [screen indexes])
    for i, s in enumerate(run.get("screens", [])):
        if not s.get("shot") or not s.get("at"):
            continue
        want = start + datetime.timedelta(seconds=s["at"] - t0)
        shots.setdefault(s["shot"], [want, []])[1].append(i)
    ordered = sorted(shots.items(), key=lambda kv: (kv[1][0], kv[0]))
    out, used = {}, set()
    for n, (want, idx) in ordered:
        if any(w == want and m > n for m, (w, _) in ordered):
            continue    # overwritten by a later shot in the same second
        if screens is not None and not any(run["screens"][i].get("name") in screens for i in idx):
            continue
        best = min(((abs((t - want).total_seconds()), f) for t, f in timed if f not in used), default=None)
        if best and best[0] <= 5:
            used.add(best[1])
            for i in idx:
                out[i] = best[1]
    return out


def ui_to_pixels(header, size):
    """How a rectangle in the game's UI (left, bottom, right, top; origin bottom left) becomes a box on a screenshot
    of `size` pixels: from the UI's size in the header ("1600 x 900"). One scale for both directions, the smaller of
    the two, counted from the screenshot's bottom left: on a Mac with a notch the screenshot is the whole screen
    (3456 x 2234) while the game's UI leaves out the notch's band on top (1856 x 1166 at UI scale 0.64, 2171 px high);
    a height scale of its own stretched every box and cut the 229 gallery cards about 3% too high (8 Dec 2026: the
    talent window's last row seemed to sit on its bottom edge, its bottom 23 UI units cut off)"""
    m = re.match(r"(\d+) x (\d+)", header.get("uiSize", ""))
    uw, uh = (int(m.group(1)), int(m.group(2))) if m else (None, None)
    w, h = size

    def box(r):
        if not uw or not uh:
            return None
        s = min(w / uw, h / uh)
        L, B, R, T = r
        return (max(0, round(L * s)), max(0, round(h - T * s)), min(w, round(R * s)), min(h, round(h - B * s)))
    return box


def runs_of(run):
    """The run and the earlier runs' screens it carries (`earlier`: header and screens, for the screens this run
    lacked, 8 Dec 2026), the earlier ones first so that the run's own win"""
    return [r for r in (run.get("earlier") or []) if isinstance(r, dict)][::-1] + [run]


def match_all(run, files, screens=None):
    """[(sub-run, {screen index: path})] for the run and what it carries from earlier runs; with screens, only theirs"""
    return [(r, match_shots(r, files, screens)) for r in runs_of(run)]


def crop_shots(run, matched, out_dir, prefix="shot"):
    """Each matched screenshot cut to its screen's rectangle, saved as <prefix>-<n>.png. Returns {screen index: file}"""
    try:
        from PIL import Image
    except ImportError:
        return {}
    out = {}
    for i, path in matched.items():
        s = run["screens"][i]
        if not s.get("rect"):
            continue
        with Image.open(path) as im:
            box = ui_to_pixels(run.get("header", {}), im.size)(s["rect"])
            if not box or box[2] <= box[0] or box[3] <= box[1]:
                continue
            name = "%s-%d.png" % (prefix, i + 1)
            im.convert("RGB").crop(box).save(os.path.join(out_dir, name))
            out[i] = name
    return out


# ------------------------------------------------------------------------------------------------------------------
# For a design review: every screenshot at full size, named by screen, a hover's or click's place outlined on a copy
def screen_id(s):
    """A screen's file name: its name, then a hover's or click's kind, state and phase ("details-panel-hover-bags-
    yours-warn")"""
    words = " ".join(str(s.get(k) or "") for k in ("name", "kind", "state", "phase"))
    return re.sub(r"[^a-z0-9]+", "-", words.lower().replace("#", "n")).strip("-") or "screen"


OUTLINE = (0, 229, 255)     # the outline on a review copy: a cyan the game's own frames don't use


def review_shots(pairs, out_dir):
    """Each matched screenshot of [(run, {screen index: path})] cut to its screen at full size into out_dir, as
    <n>-<screen id>.png; a hover or click (a saved place) also as <n>-<screen id>-outline.png, its place outlined. A
    screenshot whose crop shows nothing (one colour) is listed. Returns ([(screen, file, outlined file or None)],
    [(screen, why)])."""
    try:
        from PIL import Image, ImageDraw, ImageStat
    except ImportError:
        return [], []
    os.makedirs(out_dir, exist_ok=True)
    done, empty, n = [], [], 0
    for run, matched in pairs:
        for i, path in sorted(matched.items()):
            s = run["screens"][i]
            if not s.get("rect"):
                continue
            with Image.open(path) as im:
                to_px = ui_to_pixels(run.get("header", {}), im.size)
                box = to_px(s["rect"])
                if not box or box[2] <= box[0] or box[3] <= box[1]:
                    continue
                crop = im.convert("RGB").crop(box)
            n += 1
            name = "%03d-%s.png" % (n, screen_id(s))
            crop.save(os.path.join(out_dir, name))
            if max(ImageStat.Stat(crop).stddev) < 1:
                empty.append((s, "nothing drawn on its screenshot"))
            outlined = None
            p = to_px(s["place"]) if s.get("place") else None
            if p:
                copy = crop.copy()
                d = ImageDraw.Draw(copy)
                x0, y0 = p[0] - box[0], p[1] - box[1]
                x1, y1 = p[2] - box[0] - 1, p[3] - box[1] - 1
                for k in range(2):
                    d.rectangle([x0 - 1 - k, y0 - 1 - k, x1 + 1 + k, y1 + 1 + k], outline=OUTLINE)
                outlined = name[:-4] + "-outline.png"
                copy.save(os.path.join(out_dir, outlined))
            done.append((s, name, outlined))
    return done, empty


def wrong_moment(run):
    """The screens the game took while what they show was gone: their window hidden, a hover's tooltip down or
    another's (`seen`, saved by the self test when the game said the picture was taken)"""
    return [(s, "its window or tooltip was gone when the game took it") for r in runs_of(run)
            for s in r.get("screens", []) if s.get("shot") and s.get("seen") is False]


def _counts(values, at_least):
    """The values that at least `at_least` of them share, most shared first: [(value, how many)]"""
    c = {}
    for v in values:
        c[v] = c.get(v, 0) + 1
    return sorted(((v, k) for v, k in c.items() if k >= at_least), key=lambda x: (-x[1], x[0]))


def measure(s, shared=3, near=3):
    """A screen's grid and rhythm from its saved pieces (UI units, from the screen's top left): `left` and `right`,
    the edges at least `shared` pieces line up on; `near`, pieces whose left or right edge is 1 to `near` units off
    one of those; `rhythm`, for each shared left edge with texts, the steps from each text's top to the next one's;
    `steps`, the steps those rows share. Measurements only: the reviewer's eye says what is wrong."""
    if not s.get("rect"):
        return None
    L, T = s["rect"][0], s["rect"][3]
    pieces = [q for q in (parse_piece(p) for p in s.get("pieces") or []) if q and q["kind"] in ("FontString", "Texture",
                                                                                                "StatusBar", "Frame")]
    pieces = [q for q in pieces if q["rect"][2] - q["rect"][0] > 0 and q["rect"][3] - q["rect"][1] > 0
              and q["rect"] != s["rect"]]
    lefts = [q["rect"][0] - L for q in pieces]
    rights = [q["rect"][2] - L for q in pieces]
    left, right = _counts(lefts, shared), _counts(rights, shared)
    grid_l, grid_r = {v for v, _ in left}, {v for v, _ in right}
    off = []
    for q in pieces:
        for edge, grid, side in ((q["rect"][0] - L, grid_l, "left"), (q["rect"][2] - L, grid_r, "right")):
            if edge in grid:
                continue
            close = [g for g in grid if 0 < abs(edge - g) <= near]
            if close:
                g = min(close, key=lambda x: abs(edge - x))
                off.append({"piece": q["text"] or q["art"] or q["kind"], "side": side, "at": edge, "grid": g,
                            "off": edge - g})
    rhythm = {}
    texts = [q for q in pieces if q["kind"] == "FontString" and q["text"]]
    for x, _ in left:
        col = sorted((T - q["rect"][3] for q in texts if q["rect"][0] - L == x))
        if len(col) >= shared:
            rhythm[x] = [b - a for a, b in zip(col, col[1:]) if b != a]
    steps = _counts([d for v in rhythm.values() for d in v], 2)
    return {"size": [s["rect"][2] - s["rect"][0], s["rect"][3] - s["rect"][1]], "left": left, "right": right,
            "near": off, "rhythm": rhythm, "steps": steps}


def measurements_text(run, done=None, wrong=None):
    """The measurements of every screen with pieces, then the screenshots taken at the wrong moment, as text"""
    files = {id(s): (n, o) for s, n, o in (done or [])}
    lines = []
    for r in runs_of(run):
        for s in r.get("screens", []):
            title = " ".join(str(x) for x in (s.get("name"), s.get("kind"), s.get("state"), s.get("phase")) if x)
            f = files.get(id(s))
            m = measure(s) if s.get("pieces") else None
            if not (m or f):
                continue
            lines.append("== %s%s" % (title, (": " + f[0] + (", " + f[1] if f[1] else "")) if f else ""))
            if s.get("place"):
                lines.append("place (left, bottom, right, top in UI units): %s" % s["place"])
            if not m:
                continue
            lines.append("size %d x %d UI units" % tuple(m["size"]))
            lines.append("left edges shared: " + (", ".join("%d (%d pieces)" % e for e in m["left"]) or "none"))
            lines.append("right edges shared: " + (", ".join("%d (%d pieces)" % e for e in m["right"]) or "none"))
            for x, steps in sorted(m["rhythm"].items()):
                lines.append("rows at left %d, steps: %s" % (x, " ".join(str(d) for d in steps)))
            if m["steps"]:
                lines.append("row steps shared: " + ", ".join("%d (%d times)" % e for e in m["steps"]))
            for o in m["near"]:
                lines.append("near a shared edge: %r, %s edge at %d, %+d from %d" % (o["piece"], o["side"], o["at"],
                                                                                   o["off"], o["grid"]))
    if wrong:
        lines.append("== Taken at the wrong moment")
        for s, why in wrong:
            lines.append("%s: %s" % (" ".join(str(s.get(k)) for k in ("name", "kind", "state", "phase") if s.get(k)),
                                     why))
    return "\n".join(lines) + "\n"


# ------------------------------------------------------------------------------------------------------------------
# Against the fake client
def compare(run, fake):
    """What differs between the game's run and the fake client's: probes answered otherwise, checks that fail only in
    the game, screens only one of them saw, and per screen the kinds of pieces in different numbers"""
    diff = {"probes": [], "only_game": [], "screens": []}
    if not fake:
        return diff
    fp = {p["name"]: p.get("value") for p in fake.get("probes", [])}
    for p in run.get("probes", []):
        if p["name"] in fp and fp[p["name"]] != p.get("value"):
            diff["probes"].append((p["name"], p.get("value"), fp[p["name"]]))
        elif p["name"] not in fp:
            diff["probes"].append((p["name"], p.get("value"), None))
    fake_pass = {r["text"] for r in fake.get("results", []) if r["status"] == "pass"}
    for r in run.get("results", []):
        if r["status"] == "fail" and any(_same_check(r["text"], t) for t in fake_pass):
            diff["only_game"].append(r["text"])
    gs = {s["name"]: s for s in run.get("screens", [])}
    fs = {s["name"]: s for s in fake.get("screens", [])}
    for name in sorted(set(gs) | set(fs)):
        if name not in fs:
            diff["screens"].append((name, "only in the game"))
        elif name not in gs:
            diff["screens"].append((name, "only in the fake client"))
        else:
            def kinds(s):
                c = {}
                for p in s.get("pieces", []):
                    q = parse_piece(p)
                    if q:
                        c[q["kind"]] = c.get(q["kind"], 0) + 1
                return c
            kg, kf = kinds(gs[name]), kinds(fs[name])
            for k in sorted(set(kg) | set(kf)):
                if kg.get(k, 0) != kf.get(k, 0):
                    diff["screens"].append((name, "%s: %d in the game, %d in the fake client" % (k, kg.get(k, 0), kf.get(k, 0))))
    return diff


def _same_check(a, b):
    """Two result lines of the same check: the same text before the first colon"""
    return a.split(":", 1)[0] == b.split(":", 1)[0]


# ------------------------------------------------------------------------------------------------------------------
# The report
def text(run):
    """The run as the results window shows it"""
    c, h = run.get("counts", {}), run.get("header", {})
    lines = ["AllSet self test: %d passed, %d failed, %d skipped" % (c.get("pass", 0), c.get("fail", 0), c.get("skip", 0)),
             "AllSet %s, client %s, %s, %s" % (h.get("allset"), h.get("client"), h.get("locale"), h.get("character")),
             "UI scale %s, UI %s, screen %s, %s, %s" % (h.get("uiScale"), h.get("uiSize"), h.get("screen"),
                                                       h.get("group"), h.get("date"))]
    word = {"pass": "Pass", "fail": "Fail", "skip": "Skipped"}
    lines += ["%s %s" % (word.get(r["status"], r["status"]), r["text"]) for r in run.get("results", [])]
    if run.get("times"):
        lines.append("Times: " + ", ".join("%s %d ms" % (t["step"], t["ms"]) for t in run["times"]))
    if run.get("sync"):
        lines += ["Sync:"] + list(run["sync"])
    if run.get("character"):
        lines += ["Character fingerprint:"] + list(run["character"])
    return "\n".join(lines)


def screen_svg(s, scale=1.0):
    """A screen drawn from its saved pieces: frames as outlines, textures as boxes, texts at their place"""
    if not s.get("rect"):
        return ""
    L, B, R, T = s["rect"]
    w, h = max(1, R - L), max(1, T - B)
    out = ['<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d" '
           'style="background:#1d1b18">' % (w * scale, h * scale, w, h)]
    for p in s.get("pieces", []):
        q = parse_piece(p)
        if not q:
            continue
        l, b, r, t = q["rect"]
        x, y, pw, ph = l - L, T - t, r - l, t - b
        if q["kind"] == "FontString":
            if q["text"]:
                out.append('<text x="%d" y="%d" font-size="10" fill="#f0d070" font-family="sans-serif">%s</text>'
                           % (x, y + ph - 2, html.escape(q["text"].split("\n")[0])))
        elif q["kind"] == "Texture":
            out.append('<rect x="%d" y="%d" width="%d" height="%d" fill="#5a6a80" fill-opacity="0.15" stroke="none"/>'
                       % (x, y, pw, ph))
        else:
            colour = "#60c060" if q["kind"] == "StatusBar" else "#807060"
            out.append('<rect x="%d" y="%d" width="%d" height="%d" fill="none" stroke="%s" stroke-width="0.5"/>'
                       % (x, y, pw, ph, colour))
    out.append("</svg>")
    return "".join(out)


def report_html(run, diff, crops):
    c = run.get("counts", {})
    e = html.escape
    rows = []
    word = {"pass": "Pass", "fail": "Fail", "skip": "Skipped"}
    colour = {"pass": "#2e7d32", "fail": "#c62828", "skip": "#757575"}
    for r in run.get("results", []):
        rows.append('<tr><td style="color:%s;font-weight:600">%s</td><td>%s</td></tr>'
                    % (colour.get(r["status"], "#000"), word.get(r["status"], r["status"]), e(r["text"])))
    probes = "".join("<tr><td>%s</td><td>%s</td><td>%s</td></tr>" % (e(n), e(str(g)), e(str(f)) if f is not None else "not asked")
                     for n, g, f in diff["probes"])
    screens = []
    for i, s in enumerate(run.get("screens", [])):
        shot = '<img src="%s" style="max-width:48%%;vertical-align:top">' % crops[i] if i in crops else ""
        screens.append("<h3>%s</h3><div>%s %s</div>" % (e(s["name"]), screen_svg(s), shot))
    sdiff = "".join("<li>%s: %s</li>" % (e(n), e(w)) for n, w in diff["screens"])
    sync = "\n".join(run.get("sync") or []) or "None saved"
    only = "".join("<li>%s</li>" % e(t) for t in diff["only_game"])
    return """<!DOCTYPE html><html><head><meta charset="utf-8"><title>AllSet self test</title>
<style>body{font:14px system-ui,sans-serif;margin:24px;color:#222}td{padding:2px 8px;vertical-align:top}
h1{font-size:20px}h2{font-size:16px;margin-top:28px}h3{font-size:14px}pre{background:#f4f4f4;padding:8px}</style>
</head><body><h1>AllSet self test: %d passed, %d failed, %d skipped</h1><pre>%s</pre>
<h2>Results</h2><table>%s</table>
<h2>Failing in the game, passing in the fake client</h2><ul>%s</ul>
<h2>Probes the game answered otherwise than the fake client</h2>
<table><tr><th>Probe</th><th>Game</th><th>Fake client</th></tr>%s</table>
<h2>Screens against the fake client</h2><ul>%s</ul>
<h2>Sync and network when the run ended</h2><pre>%s</pre>
<h2>Screens</h2>%s</body></html>""" % (c.get("pass", 0), c.get("fail", 0), c.get("skip", 0),
                                       e("\n".join(text(run).split("\n")[1:3])), "".join(rows), only or "<li>none</li>",
                                       probes, sdiff or "<li>none</li>", e(sync), "".join(screens))


def shot_files(shots_dir):
    """Every screenshot in the game's folder and in the runs' folders --tidy made"""
    if not shots_dir:
        return []
    found = glob.glob(os.path.join(shots_dir, "*")) + glob.glob(os.path.join(shots_dir, TIDY, "*", "*"))
    return sorted(f for f in found if SHOT_NAME.search(f))


def run_files(run, shots_dir):
    """The screenshots the run took, by time"""
    return [f for _, m in match_all(run, shot_files(shots_dir)) for f in m.values()]


def run_names(run, names):
    """Which of the listed screenshot file names the run (and the earlier runs it carries) took, by their base names"""
    listed = [os.path.basename(n.strip()) for n in names if n.strip()]
    return sorted({os.path.basename(f) for _, m in match_all(run, listed) for f in m.values()})


def tidy(run, shots_dir, delete=False, keep=KEEP):
    """Moves the run's screenshots (and those of the earlier runs it carries) into Screenshots/AllSet-Tests/<run's date>/;
    returns (the folder, the runs' folders beyond the last `keep`, deleted when `delete`). An add-on can't delete files,
    so every run's screenshots stay until a review tidies them (Holger, 8 Dec 2026)."""
    import shutil
    stamp = re.sub(r"[^0-9]", "", run.get("header", {}).get("date", "")) or "run"
    home = os.path.join(shots_dir, TIDY, "%s-%s_%s" % (stamp[:4], stamp[4:8], stamp[8:]))
    os.makedirs(home, exist_ok=True)
    for f in run_files(run, shots_dir):
        if os.path.dirname(os.path.abspath(f)) != os.path.abspath(home):
            shutil.move(f, os.path.join(home, os.path.basename(f)))
    runs = sorted(d for d in glob.glob(os.path.join(shots_dir, TIDY, "*")) if os.path.isdir(d))
    old = [d for d in runs[:-keep] if os.path.abspath(d) != os.path.abspath(home)] if keep else runs
    if delete:
        for d in old:
            shutil.rmtree(d)
    return home, old


def purged_runs(run):
    """The runs `/allset-tests purge` removed, as runs match_shots reads: each one's date and start, and a screenshot
    for every time in its `at` list, numbered in order"""
    out = []
    for r in (run or {}).get("shotTimes") or []:
        if isinstance(r, dict):
            out.append({"header": {"date": r.get("date", ""), "started": r.get("started")},
                        "screens": [{"shot": i + 1, "at": at} for i, at in enumerate(r.get("at") or [])]})
    return out


def purge(run, shots_dir):
    """Deletes every screenshot the self test runs took (Holger, 12 Dec 2026): Screenshots/AllSet-Tests/ (--tidy's
    folders) whole, and the loose ones the saved run, the earlier runs it carries and the purged runs' times match.
    `run` may be None or hold only the purged runs' times. Returns the deleted files."""
    import shutil
    if not shots_dir:
        return []
    files = shot_files(shots_dir)
    gone = set()
    for r in ([run] if isinstance(run, dict) and run.get("header") else []) + purged_runs(run):
        for _, m in match_all(r, files):
            gone.update(m.values())
    tidied = os.path.join(shots_dir, TIDY)
    gone.update(f for f in files if os.path.abspath(f).startswith(os.path.abspath(tidied) + os.sep))
    for f in sorted(gone):
        if os.path.exists(f):
            os.remove(f)
    if os.path.isdir(tidied):
        shutil.rmtree(tidied)
    return sorted(gone)


def pack(saved_path, run, shots_dir, out_dir):
    """AllSet-Tests.lua and the run's screenshots in one zip, to upload"""
    os.makedirs(out_dir, exist_ok=True)
    stamp = re.sub(r"[^0-9]", "", run.get("header", {}).get("date", "")) or "run"
    path = os.path.join(out_dir, "AllSet-selftest-%s.zip" % stamp)
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        z.write(saved_path, "AllSet-Tests.lua")
        for f in run_files(run, shots_dir):
            z.write(f, "Screenshots/" + os.path.basename(f))
    return path


def main(argv=None):
    ap = argparse.ArgumentParser(description="Report on the last /allset-tests run")
    ap.add_argument("where", help="the WoW Forever folder (_forever_), or AllSet-Tests.lua")
    ap.add_argument("--out", default="selftest-report")
    ap.add_argument("--fake", default=os.path.join(REPO, "tests", "visual", "out", "selftest.json"))
    ap.add_argument("--zip", action="store_true")
    ap.add_argument("--names")
    ap.add_argument("--tidy", action="store_true")
    ap.add_argument("--delete", action="store_true")
    ap.add_argument("--purge", action="store_true")
    a = ap.parse_args(argv)
    path = find_saved(a.where)
    if not path:
        print("No AllSet-Tests.lua under %s (WTF/Account/<account>/SavedVariables)" % a.where)
        return 1
    run = read_saved(path).get("AllSetTests")
    if a.purge:
        shots_dir = shots_folder(path)
        gone = purge(run if isinstance(run, dict) else None, shots_dir)
        print("Deleted %d screenshots of the self test runs from %s" % (len(gone), shots_dir or "no Screenshots folder"))
        return 0
    if not isinstance(run, dict):
        print("%s holds no self test run: run /allset-tests, then /reload" % path)
        return 1
    shots_dir = shots_folder(path)
    if a.names:
        with open(a.names, encoding="utf-8") as f:
            print("\n".join(run_names(run, f.read().splitlines())))
        return 0
    if a.zip:
        print(pack(path, run, shots_dir, a.out))
        return 0
    os.makedirs(a.out, exist_ok=True)
    fake = None
    if os.path.exists(a.fake):
        with open(a.fake) as f:
            fake = json.load(f)
    diff = compare(run, fake)
    files = shot_files(shots_dir)
    crops = crop_shots(run, match_shots(run, files), a.out)
    done, empty = review_shots(match_all(run, files), os.path.join(a.out, "screens"))
    with open(os.path.join(a.out, "measurements.txt"), "w", encoding="utf-8") as f:
        f.write(measurements_text(run, done, wrong_moment(run) + empty))
    with open(os.path.join(a.out, "report.html"), "w", encoding="utf-8") as f:
        f.write(report_html(run, diff, crops))
    with open(os.path.join(a.out, "report.txt"), "w", encoding="utf-8") as f:
        f.write(text(run) + "\n")
    print(text(run).split("\n")[0])
    print("Report: %s" % os.path.join(a.out, "report.html"))
    print("Screens: %d in %s, measurements in %s" % (len(done), os.path.join(a.out, "screens"),
                                                      os.path.join(a.out, "measurements.txt")))
    if a.tidy and shots_dir:
        home, old = tidy(run, shots_dir, delete=a.delete)
        print("Screenshots moved to %s" % home)
        for d in old:
            print("%s %s" % ("Deleted" if a.delete else "Older run, kept until --delete:", d))
    return 0


if __name__ == "__main__":
    sys.exit(main())
