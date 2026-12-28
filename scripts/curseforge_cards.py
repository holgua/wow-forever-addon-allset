"""The gallery images of AllSet's CurseForge page (curseforge/gallery.json), made from in-game screenshots
(Holger, 6 Dec 2026: the deployment skill, .claude/skills/deploy/SKILL.md; new ones only for the cards whose screen changed).

Each gallery entry with a "card" is a 1600 x 900 picture: a kicker, a headline and a line on the left, the
screenshot on the right, in the page's style (curseforge/cards/common.css). Its screenshot is the self test's
(`/allset-tests`, cut to its screen by scripts/selftest_report.py; "Group frames" with party members only when the
run was in a group); a card's "part" shows only that part of it. --shot NAME=PATH:LEFT,TOP,RIGHT,BOTTOM (pixels) gives a hand-taken one instead.

Run:  python scripts/curseforge_cards.py --played AllSet-Tests.lua VERSION
          whether the last self test ran on VERSION's code (193-alpha's run counts for 193): exit 0 or 1
      python scripts/curseforge_cards.py --needed AllSet-Tests.lua NAMES.txt
          which of the screenshots named in NAMES.txt (one file name per line, as device_list_dir lists the game's
          Screenshots folder) the last run took: stage only those
      python scripts/curseforge_cards.py [--run <_forever_ folder or AllSet-Tests.lua>] [--shot NAME=PATH[:L,T,R,B]]
          [--only FILE ...] [--out DIR]
          makes the cards into DIR (default curseforge/, as gallery.json says) and names each one it couldn't make
Player names (Holger, 8 Dec 2026, refine/deploy-unattended): no player's name may be readable on a card. The self
test saves where every group member's name is drawn on each screen (AllSet-Tests/PlayerNames.lua); each card covers
them with a yellow marker stripe holding an invented fun name in the card's own font (Inter Bold, one size per card,
never stretched), picked by its measured width to fill the original's place, the same invented name for a player on
every card of the run, shortened with "..." where the game shortened the real one. A screen with a name the self test
couldn't place is no card. --hide X,Y,W,H,WHO adds a stripe by hand (pixels on the finished card, with --only one card).
Needs pillow, node and Playwright (`require('playwright')` must resolve: in the cloud container it does; elsewhere
`npm install playwright` in the working folder).
"""
import argparse
import html
import json
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
CF = os.path.join(REPO, "curseforge")
sys.path.insert(0, HERE)

RENDER = r"""
const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 1600, height: 900 }, deviceScaleFactor: 1 });
  for (const [page, out] of JSON.parse(process.argv[1])) {
    await p.goto('file://' + page);
    await p.waitForLoadState('networkidle');
    await p.screenshot({ path: out });
  }
  await b.close();
})();
"""


MEASURE = r"""
const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch();
  const p = await b.newPage();
  await p.setContent('<span style="font:700 40px Inter">Inter</span>');
  await p.evaluate(() => document.fonts.ready);
  const out = await p.evaluate((chars) => {
    const c = document.createElement('canvas').getContext('2d');
    c.font = '700 100px Inter';
    const r = {};
    for (const ch of chars) r[ch] = c.measureText(ch).width;
    return r;
  }, JSON.parse(process.argv[1]));
  console.log(JSON.stringify(out));
  await b.close();
})();
"""

SHOT_BOX = (720, 760)       # the largest the screenshot is shown on a card, its 3 px border left out
BORDER = 3
STRIPE = "#ffec3c"          # the marker stripe and its ink (Holger, 8 Dec 2026, marker-names.png)
INK = "#19140a"
FONT = "Inter"              # the card's own font, bold; one size per card, never stretched or squeezed

# Invented fun names (Holger, 8 Dec 2026: "fun names"): first names that fit the role where one fits, then any
FIRST_NAMES = {
    "TANK": ["Shieldy", "Tanky", "Taunty", "Stompy", "Grumbles", "Bulwarky", "Bo"],
    "HEALER": ["Healy", "Bubbles", "Mendy", "Patchy", "Soothy", "Bandaid", "Rezzy"],
    "DAMAGER": ["Stabby", "Sneaky", "Bonk", "Zappy", "Pewpew", "Smashy", "Sparkle", "Wobbles", "Fizzy", "Boomer"],
    None: ["Loot", "Pally", "Snacky", "Dozy", "Goober", "Waffles", "Noodle", "Pip", "Ziggy", "Biscuit", "Mo"],
}
LAST_NAMES = ["Goldfinger", "Plzportal", "Pullsmore", "Afkington", "Smashface", "Hammerstein", "Wipeson", "Oom",
              "Fizz", "Zzz", "Lootwhistle", "Mcpull", "Rezzalot", "Overpull", "Biscuitbeard", "Puddingfoot",
              "Snackpack", "Wobblebottom", "Crumbs", "Bop", "Toastbeard", "Pancakes", "Doodle", "Afkerson",
              "Grindstone", "Sparklepants", "Ow"]
FIT = 1.03                  # the measured width times this must fit: Inter's kerning, left out of the measuring


def text_width(adv, text, size):
    """The width of text in Inter Bold at size px, from the advances measured at 100 px"""
    fallback = adv.get("n", 60.0)
    return sum(adv.get(c, fallback) for c in text) * size / 100.0


def shorten(adv, full, width, size, fit=FIT):
    """full when it fits width, else the longest start of it with "..." that does, as the game shortens names"""
    if text_width(adv, full, size) * fit <= width:
        return full
    for n in range(len(full) - 1, 0, -1):
        t = full[:n].rstrip() + "..."
        if text_width(adv, t, size) * fit <= width:
            return t
    return full[0] + "..."


def _part(kind, first, last):
    return {"whole": first + " " + last, "first": first, "last": last}.get(kind)


def pick_names(players, adv, firsts=FIRST_NAMES, lasts=LAST_NAMES, fit=FIT):
    """{player: (first, last)}: one invented name per player for every card, no first or last name twice. players:
    {player: {"role": TANK/HEALER/DAMAGER or None, "places": [{"kind": whole/first/last/short, "width", "size"}]}}.
    Among the names whose words fit every place (a shortened place always fits), a first name of the player's role
    first, then the one that fills its tightest place most; the narrowest one when none fits."""
    used_f, used_l, out = set(), set(), {}

    def tightest(key):
        ws = [pl["width"] / max(pl["size"], 1) for pl in players[key]["places"] if pl["kind"] != "short"]
        return min(ws) if ws else 1e9
    for key in sorted(players, key=lambda k: (tightest(k), str(k))):
        p = players[key]
        role = p.get("role") if p.get("role") in firsts else None
        pool = [(f, True) for f in firsts.get(role, []) if role] + \
               [(f, False) for r, fs in firsts.items() if r != role for f in fs]
        best, fallback = None, None
        for f, role_fits in pool:
            if f in used_f:
                continue
            for l in lasts:
                if l in used_l:
                    continue
                fills, over = [], 0.0
                for pl in p["places"]:
                    t = _part(pl["kind"], f, l)
                    if t is None:
                        continue
                    w = text_width(adv, t, pl["size"]) * fit
                    fills.append(w / pl["width"])
                    over = max(over, w - pl["width"])
                if over <= 0:
                    score = (role_fits, min(fills) if fills else 0, len(f) + len(l))
                    if best is None or score > best[0]:
                        best = (score, f, l)
                if fallback is None or over < fallback[0]:
                    fallback = (over, f, l)
        _, f, l = best or fallback
        used_f.add(f)
        used_l.add(l)
        out[key] = (f, l)
    return out


def stripe_text(adv, name, place):
    """What a stripe says: the invented name's part for the place, shortened like the game where it shortened"""
    first, last = name
    if place["kind"] == "short":
        return shorten(adv, first + " " + last, place["width"], place["size"])
    return _part(place["kind"], first, last)


def _ragged(seed):
    """A marker stroke's slightly ragged edges, the same for the same seed"""
    import random
    r = random.Random(seed)
    j = lambda: "%.1fpx" % r.uniform(0, 2.2)
    return ("polygon(0 %s, 18%% 0, 52%% %s, 81%% 0, 100%% %s, calc(100%% - %s) 50%%, 100%% calc(100%% - %s), "
            "64%% 100%%, 30%% calc(100%% - %s), 0 100%%, %s 50%%)" % (j(), j(), j(), j(), j(), j(), j()))


def stripes_html(stripes, size):
    """The stripes as spans over the screenshot: each covers its place whole, its words in the card's font at the
    card's one size (no transform, letter-spacing or font-stretch, ever)"""
    e = html.escape
    out = []
    for n, s in enumerate(stripes):
        x1, y1, x2, y2 = s["box"]
        h = max(y2 - y1, size * 1.2) + 2
        top = (y1 + y2) / 2 - h / 2
        out.append('<span class="stripe" style="left:%.1fpx;top:%.1fpx;min-width:%.1fpx;height:%.1fpx;'
                   'line-height:%.1fpx;clip-path:%s">%s</span>'
                   % (x1 - 3, top, x2 - x1 + 6, h, h, _ragged("%s:%d" % (s["text"], n)), e(s["text"])))
    return "".join(out)


def card_html(card, shot_path, css_path, shot_size=None, stripes=(), size=12):
    """The card's page: the words on the left, the screenshot on the right with its marker stripes, at 1600 x 900.
    shot_size: the screenshot's shown size (shown_size), the stripes' boxes in its pixels."""
    e = html.escape
    w, h = shot_size or SHOT_BOX
    top = (900 - h - 2 * BORDER) / 2
    return """<!doctype html><html><head><meta charset="utf-8"><link rel="stylesheet" href="%s"><style>
.left{position:absolute;left:90px;top:170px;width:640px}
h1{font-size:66px;line-height:1.08;margin-top:16px}
p.lead{margin-top:30px}
.shotbox{position:absolute;right:90px;top:%.1fpx;width:%dpx;height:%dpx;box-sizing:content-box;overflow:hidden}
.shotbox img{display:block;width:%dpx;height:%dpx}
.stripe{position:absolute;box-sizing:border-box;padding:0 3px;white-space:nowrap;background:%s;color:%s;
 font-family:%s,sans-serif;font-weight:700;font-size:%dpx}
</style></head><body><div class="frame"></div>
<div class="left"><div class="kicker">%s</div><h1>%s</h1><p class="lead">%s</p></div>
<div class="shotbox shot"><img src="%s">%s</div>
</body></html>
""" % (e(css_path), top, w, h, w, h, STRIPE, INK, FONT, size, e(card["kicker"]), e(card["headline"]), e(card["lead"]),
       e(shot_path), stripes_html(stripes, size))


def shown_size(size, box=SHOT_BOX):
    """The size a screenshot of `size` pixels is shown at on a card: as it is, or smaller to fit the box"""
    k = min(1.0, box[0] / size[0], box[1] / size[1])
    return k, (round(size[0] * k), round(size[1] * k))


def _values(t):
    if isinstance(t, dict):
        return [t[k] for k in sorted(t, key=lambda x: (not isinstance(x, int), x))]
    return list(t or [])


def name_places(header, screen, size):
    """The names the self test saved on a screen, each as a box in the cut screenshot's pixels (top left origin) and
    its font size in those pixels: [{"guid", "role", "who", "kind", "box", "size"}]"""
    import selftest_report as sr
    m = __import__("re").match(r"(\d+) x (\d+)", header.get("uiSize", ""))
    to_px = sr.ui_to_pixels(header, size)
    crop = to_px(screen["rect"])
    k = min(size[0] / int(m.group(1)), size[1] / int(m.group(2))) if m else 1
    out = []
    for n in _values(screen.get("names")):
        b = to_px(_values(n.get("rect")))
        if not b or not crop:
            continue
        out.append({"guid": n.get("guid"), "role": n.get("role"), "who": n.get("who"), "kind": n.get("kind", "whole"),
                    "box": (b[0] - crop[0], b[1] - crop[1], b[2] - crop[0], b[3] - crop[1]),
                    "size": float(n.get("size") or 12) * k})
    return out


def shot_key(card):
    """Which screenshot a card shows: its screen, and for a hover's or click's screen, which has one screenshot per kind
    of place and state, that place ("of": "Durability") and state ("in": "bad"); without them the last one taken"""
    return card["shot"] + "".join(" | " + card[k] for k in ("of", "in") if card.get(k))


SIMULATED = "Player-1-0A1D51C"      # the simulated party's GUIDs (AllSet-Tests/SimulatedParty.lua): invented names


def behind(card, name):
    """Whether a name stays without a stripe: a simulated player's, invented already, that the card says lies behind
    the hover it shows ("behind": [who]), where a stripe would cover the hover's own lines"""
    return name.get("who") in card.get("behind", ()) and str(name.get("guid")).startswith(SIMULATED)


def place_key(screen):
    """A saved screen's shot_key with its place and the grade it was in ("the party's, bad" is "bad"), None when it
    is no hover or click"""
    kind = str(screen.get("kind") or "").strip()
    grade = str(screen.get("state") or "").split(", ", 1)[-1]
    return "%s | %s | %s" % (screen.get("name"), kind, grade) if kind else None


def screen_crops(where, out_dir, screens=None):
    """{screen name: cut screenshot} from the last /allset-tests run in a WoW Forever folder, and {screen name: its
    names}: {"names": name_places, "unplaced": [who], "saved": whether the run saved names at all}; with screens, only
    those screens are cut. A hover's or click's screenshots are there by place_key too, the first of each."""
    import selftest_report as sr
    path = sr.find_saved(where)
    if not path:
        raise SystemExit("No AllSet-Tests.lua under %s: run /allset-tests, then /reload" % where)
    run = sr.read_saved(path).get("AllSetTests")
    if not isinstance(run, dict):
        raise SystemExit("%s holds no self test run: run /allset-tests, then /reload" % path)
    files = sr.shot_files(sr.shots_folder(path))
    names, marks = {}, {}
    # the run and the screens it carries from earlier runs (a run alone keeps the group run's badges);
    # only the cards' screens are cut (a run takes 80 to 120 screenshots since 8 Dec 2026)
    for n, (sub, matched) in enumerate(sr.match_all(run, files, screens)):
        matched = {i: f for i, f in matched.items() if screens is None or sub["screens"][i].get("name") in screens}
        crops = sr.crop_shots(sub, matched, out_dir, "shot%d" % n)
        for i, name in crops.items():
            screen = sub["screens"][i].get("name")
            if screen:
                cut = os.path.join(out_dir, name)
                sc = sub["screens"][i]
                from PIL import Image
                with Image.open(matched[i]) as im:
                    places = name_places(sub.get("header", {}), sc, im.size)
                mark = {"names": places, "saved": "names" in sc,
                        "unplaced": [u.get("who", "?") for u in _values(sc.get("unplaced"))]}
                names[screen], marks[screen] = cut, mark    # the last one of a screen wins
                place = place_key(sc)
                if place and place not in names:
                    names[place], marks[place] = cut, mark
    return names, marks


def cut_parts(gallery, crops, marks, out_dir):
    """crops and marks with each card's "part" cut out of its screenshot: [left, top, right, bottom] as shares of it (a
    screen wider than a card can show readably). A name wholly outside the part goes, one inside or across its edge
    keeps its stripe. A shot is one card's: two cards of one screenshot would need two screens."""
    crops, marks = dict(crops), dict(marks)
    for g in gallery:
        card = g.get("card") or {}
        shot = shot_key(card) if card.get("shot") else None
        if not card.get("part") or shot not in crops:
            continue
        from PIL import Image
        with Image.open(crops[shot]) as im:
            w, h = im.size
            l, t, r, b = (round(v * s) for v, s in zip(card["part"], (w, h, w, h)))
            path = os.path.join(out_dir, "part-%s-%s" % (os.path.basename(g["file"]), os.path.basename(crops[shot])))
            im.crop((l, t, r, b)).save(path)
        crops[shot] = path
        if shot in marks:
            names = [dict(n, box=(n["box"][0] - l, n["box"][1] - t, n["box"][2] - l, n["box"][3] - t))
                     for n in marks[shot]["names"]
                     if n["box"][2] > l and n["box"][0] < r and n["box"][3] > t and n["box"][1] < b]
            marks[shot] = dict(marks[shot], names=names)
    return crops, marks


def plan(gallery, crops, manual, only=None, marks=None):
    """[(entry, screenshot path)] for each card that can be made, and [(file, why)] for those that can't: no
    screenshot, or a run that saved no name places or couldn't place one (no card shows a readable name)"""
    todo, missing = [], []
    marks = marks or {}
    for g in gallery:
        card = g.get("card")
        if not card or (only and g["file"] not in only):
            continue
        shot = manual.get(card["shot"]) or crops.get(shot_key(card))
        mark = None if card["shot"] in manual else marks.get(shot_key(card))
        if shot and os.path.exists(shot) and mark and not mark["saved"]:
            missing.append((g["file"], "the run saved no name places (an older AllSet-Tests): run /allset-tests "
                                       "again, then /reload"))
        elif shot and os.path.exists(shot) and mark and mark["unplaced"]:
            missing.append((g["file"], "names the self test couldn't place: %s" % ", ".join(mark["unplaced"])))
        elif shot and os.path.exists(shot):
            todo.append((g, shot))
        elif card["shot"] in manual:
            missing.append((g["file"], "the --shot %s file is missing" % card["shot"]))
        else:
            missing.append((g["file"], "no %s screenshot in the run (--run): run /allset-tests in a group, "
                                       "then /reload" % shot_key(card)))
    return todo, missing


def needed(saved_path, names, screens=None):
    """The screenshot file names the run in saved_path took, out of names (only the base names count); with screens,
    only those of the screens so named (the cards' own, out of the 80 to 120 a run takes since 8 Dec 2026)"""
    import selftest_report as sr
    run = sr.read_saved(saved_path).get("AllSetTests")
    if not isinstance(run, dict):
        return []
    listed = [n.strip() for n in names if n.strip()]
    return sorted({os.path.basename(f) for sub, m in sr.match_all(run, listed, screens) for i, f in m.items()
                   if screens is None or sub["screens"][i].get("name") in screens})


def played(saved_path, version):
    """(ok, message): was the last /allset-tests run in saved_path run on version's code? The number decides:
    a run on 193-alpha counts for 193, the same code promoted (Holger, 7 Dec 2026)."""
    import re
    import selftest_report as sr
    run = sr.read_saved(saved_path).get("AllSetTests")
    if not isinstance(run, dict):
        return False, "%s holds no self test run: run /allset-tests, then /reload" % saved_path
    h = run.get("header", {})
    ran = str(h.get("allset", "?"))
    number = lambda v: (re.match(r"^((?:0\.)?\d+)(?:-(?:alpha|beta))?$", v) or [None, None])[1]
    when = h.get("date", "an unknown time")
    if number(ran) is None or number(ran) != number(version):
        return False, "The last self test ran on %s (%s), not on %s's code: install %s, /allset-tests, then /reload" % (
            ran, when, version, version)
    return True, "The last self test ran on %s (%s): %s's code" % (ran, when, version)


def parse_hide(arg):
    """"X,Y,W,H,WHO": a stripe by hand over WHO's name, in pixels of the finished card; ValueError for anything else"""
    parts = arg.split(",", 4)
    try:
        x, y, w, h = (float(v) for v in parts[:4])
        who = parts[4].strip()
    except (ValueError, IndexError):
        raise ValueError("--hide %r: write X,Y,W,H,WHO, such as 1100,420,160,22,Borin Stonehand" % arg)
    if w <= 0 or h <= 0 or not who:
        raise ValueError("--hide %r: W and H above 0, and the name it covers" % arg)
    return x, y, w, h, who


def shot_origin(shown):
    """Where the screenshot's top left sits on the card (card_html's layout)"""
    w, h = shown
    return 1600 - 90 - BORDER - w, (900 - h - 2 * BORDER) / 2 + BORDER


def card_jobs(todo, marks, adv, hides=(), sizes=None):
    """Each card's stripes and font size: [(entry, shot, shown size, stripes, size)]. One invented name per player for
    the whole run (pick_names over every card's places). sizes: {shot path: pixel size} (read from the files when
    None). hides: parse_hide's, for the one card made."""
    from statistics import median
    cards, players = [], {}
    for g, shot in todo:
        if sizes and shot in sizes:
            px = sizes[shot]
        else:
            from PIL import Image
            with Image.open(shot) as im:
                px = im.size
        k, shown = shown_size(px)
        mark = marks.get(shot_key(g["card"])) or {"names": []}
        places = []
        for n in mark["names"]:
            if behind(g["card"], n):
                continue
            b = n["box"]
            places.append({"key": n["guid"] or n["who"], "role": n.get("role"), "who": n.get("who"),
                           "kind": n["kind"], "box": tuple(v * k for v in b), "size": n["size"] * k})
        ox, oy = shot_origin(shown)
        for x, y, w, h, who in hides:
            key = next((p["key"] for p in places if p.get("who") == who), None) or "hide:" + who
            places.append({"key": key, "role": None, "who": who, "kind": "whole",
                           "box": (x - ox, y - oy, x - ox + w, y - oy + h), "size": h / 1.25})
        size = round(median(p["size"] for p in places)) if places else 14
        for p in places:
            p["width"] = p["box"][2] - p["box"][0]
            p["size"] = size
            q = players.setdefault(p["key"], {"role": p["role"], "places": []})
            q["role"] = q["role"] or p["role"]
            q["places"].append(p)
        cards.append((g, shot, shown, places, size))
    names = pick_names(players, adv)
    out = []
    for g, shot, shown, places, size in cards:
        stripes = [{"box": p["box"], "text": stripe_text(adv, names[p["key"]], p), "key": p["key"]} for p in places]
        out.append((g, shot, shown, stripes, size))
    return out


def measure(chars):
    """Inter Bold's advance of each character at 100 px, as the browser measures it"""
    r = subprocess.run(["node", "-e", MEASURE, json.dumps(sorted(set(chars)))], check=True, capture_output=True,
                       text=True)
    return json.loads(r.stdout)


def parse_shot(arg):
    """"chat=PATH" or "chat=PATH:L,T,R,B" as (name, path, box or None); ValueError for anything else"""
    if "=" not in arg:
        raise ValueError("--shot %r: write NAME=PATH, such as chat=/tmp/chat.png" % arg)
    name, rest = arg.split("=", 1)
    m = __import__("re").match(r"^(.*?)(?::(\d+),(\d+),(\d+),(\d+))?$", rest)
    box = tuple(int(x) for x in m.groups()[1:]) if m.group(2) else None
    if box and (box[2] <= box[0] or box[3] <= box[1]):
        raise ValueError("--shot %r: the box is LEFT,TOP,RIGHT,BOTTOM with RIGHT > LEFT and BOTTOM > TOP" % arg)
    return name, m.group(1), box


def main(argv=None):
    ap = argparse.ArgumentParser(description="Make the CurseForge gallery cards from in-game screenshots")
    ap.add_argument("--needed", nargs=2, metavar=("ALLSET_LUA", "NAMES_TXT"))
    ap.add_argument("--played", nargs=2, metavar=("ALLSET_LUA", "VERSION"),
                    help="exit 0 when the last self test ran on VERSION's code (its number), else 1")
    ap.add_argument("--run", help="the WoW Forever folder (_forever_), or AllSet-Tests.lua, of a /allset-tests run")
    ap.add_argument("--shot", action="append", default=[], help="NAME=PATH[:L,T,R,B], a screenshot taken by hand")
    ap.add_argument("--only", nargs="*", help="only these gallery files (images/03-why.png)")
    ap.add_argument("--out", default=None, help="where the pictures go (default: curseforge/, as gallery.json says)")
    ap.add_argument("--hide", action="append", default=[],
                    help="X,Y,W,H,WHO: a marker stripe by hand over a name on the finished card (with --only one card)")
    a = ap.parse_args(argv)
    if a.played:
        ok, message = played(*a.played)
        print(message)
        return 0 if ok else 1
    with open(os.path.join(CF, "gallery.json"), encoding="utf-8") as f:
        gallery = json.load(f)
    shots = {g["card"]["shot"] for g in gallery if g.get("card")}
    if a.needed:
        with open(a.needed[1], encoding="utf-8") as f:
            print("\n".join(needed(a.needed[0], f.read().splitlines(), shots)))
        return 0
    work = tempfile.mkdtemp(prefix="allset-cards-")
    crops, marks = screen_crops(a.run, work, shots) if a.run else ({}, {})
    crops, marks = cut_parts(gallery, crops, marks, work)
    try:
        hides = [parse_hide(h) for h in a.hide]
    except ValueError as e:
        print(e)
        return 2
    if hides and len(a.only or []) != 1:
        print("--hide places its stripes on one card: name it with --only")
        return 2
    manual = {}
    for arg in a.shot:
        try:
            name, path, box = parse_shot(arg)
        except ValueError as e:
            print(e)
            return 2
        if box:
            from PIL import Image
            with Image.open(path) as im:
                cut = os.path.join(work, "manual-%s.png" % name)
                im.convert("RGB").crop(box).save(cut)
            path = cut
        manual[name] = path
    todo, missing = plan(gallery, crops, manual, a.only, marks)
    css = os.path.join(CF, "cards", "common.css")
    jobs = []
    chars = set("n. ")
    for names in (LAST_NAMES, *FIRST_NAMES.values()):
        chars.update("".join(names))
    adv = measure(chars) if todo else {}
    for g, shot, shown, stripes, size in card_jobs(todo, marks, adv, hides):
        page = os.path.join(work, os.path.basename(g["file"]) + ".html")
        with open(page, "w", encoding="utf-8") as f:
            f.write(card_html(g["card"], os.path.abspath(shot), css, shown, stripes, size))
        out = os.path.join(a.out, os.path.basename(g["file"])) if a.out else os.path.join(CF, g["file"])
        os.makedirs(os.path.dirname(out), exist_ok=True)
        jobs.append((page, out))
    if jobs:
        subprocess.run(["node", "-e", RENDER, json.dumps(jobs)], check=True)
    for _, out in jobs:
        print("Made %s" % out)
    for name, why in missing:
        print("Not made: %s: %s" % (name, why))
    return 1 if missing else 0


if __name__ == "__main__":
    sys.exit(main())
