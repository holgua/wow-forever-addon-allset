"""The gallery images of AllSet's CurseForge page (curseforge/gallery.json), made from in-game screenshots
(Holger, 6 Dec 2026: the deployment skill, .claude/skills/deploy/SKILL.md; new ones only for the cards whose screen changed).

Each gallery entry with a "card" is a 1600 x 900 picture: a kicker, a headline and a line on the left, the
screenshot on the right, in the page's style (curseforge/cards/common.css). Its screenshot is the self test's
(`/allset-tests`, cut to its screen by scripts/selftest_report.py; "Chat", the /allset line, only when the run was in a
group). --shot NAME=PATH:LEFT,TOP,RIGHT,BOTTOM (pixels) gives a hand-taken one instead.

Run:  python scripts/curseforge_cards.py --played AllSet-Tests.lua VERSION
          whether the last self test ran on VERSION's code (193-alpha's run counts for 193): exit 0 or 1
      python scripts/curseforge_cards.py --needed AllSet-Tests.lua NAMES.txt
          which of the screenshots named in NAMES.txt (one file name per line, as device_list_dir lists the game's
          Screenshots folder) the last run took: stage only those
      python scripts/curseforge_cards.py [--run <_forever_ folder or AllSet-Tests.lua>] [--shot NAME=PATH[:L,T,R,B]]
          [--only FILE ...] [--out DIR]
          makes the cards into DIR (default curseforge/, as gallery.json says) and names each one it couldn't make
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


def card_html(card, shot_path, css_path):
    """The card's page: the words on the left, the screenshot on the right, at 1600 x 900"""
    e = html.escape
    return """<!doctype html><html><head><meta charset="utf-8"><link rel="stylesheet" href="%s"><style>
.left{position:absolute;left:90px;top:170px;width:640px}
h1{font-size:66px;line-height:1.08;margin-top:16px}
p.lead{margin-top:30px}
.shot{position:absolute;right:90px;top:50%%;transform:translateY(-50%%);max-width:720px;max-height:760px}
</style></head><body><div class="frame"></div>
<div class="left"><div class="kicker">%s</div><h1>%s</h1><p class="lead">%s</p></div>
<img class="shot" src="%s">
</body></html>
""" % (e(css_path), e(card["kicker"]), e(card["headline"]), e(card["lead"]), e(shot_path))


def screen_crops(where, out_dir, screens=None):
    """{screen name: cut screenshot} from the last /allset-tests run in a WoW Forever folder"""
    import selftest_report as sr
    path = sr.find_saved(where)
    if not path:
        raise SystemExit("No AllSet-Tests.lua under %s: run /allset-tests, then /reload" % where)
    run = sr.read_saved(path).get("AllSetTests")
    if not isinstance(run, dict):
        raise SystemExit("%s holds no self test run: run /allset-tests, then /reload" % path)
    files = sr.shot_files(sr.shots_folder(path))
    names = {}
    # the run and the screens it carries from earlier runs (a run alone keeps the group run's badges and chat line);
    # only the cards' screens are cut (a run takes 80 to 120 screenshots since 8 Dec 2026)
    for n, (sub, matched) in enumerate(sr.match_all(run, files)):
        matched = {i: f for i, f in matched.items() if screens is None or sub["screens"][i].get("name") in screens}
        crops = sr.crop_shots(sub, matched, out_dir, "shot%d" % n)
        for i, name in crops.items():
            screen = sub["screens"][i].get("name")
            if screen:
                names[screen] = os.path.join(out_dir, name)   # the last one of a screen wins
    return names


def plan(gallery, crops, manual, only=None):
    """[(entry, screenshot path)] for each card that can be made, and [(file, why)] for those that can't"""
    todo, missing = [], []
    for g in gallery:
        card = g.get("card")
        if not card or (only and g["file"] not in only):
            continue
        shot = manual.get(card["shot"]) or crops.get(card["shot"])
        if shot and os.path.exists(shot):
            todo.append((g, shot))
        elif card["shot"] in manual:
            missing.append((g["file"], "the --shot %s file is missing" % card["shot"]))
        else:
            missing.append((g["file"], "no %s screenshot in the run (--run): run /allset-tests in a group, "
                                       "then /reload" % card["shot"]))
    return todo, missing


def needed(saved_path, names, screens=None):
    """The screenshot file names the run in saved_path took, out of names (only the base names count); with screens,
    only those of the screens so named (the cards' own, out of the 80 to 120 a run takes since 8 Dec 2026)"""
    import selftest_report as sr
    run = sr.read_saved(saved_path).get("AllSetTests")
    if not isinstance(run, dict):
        return []
    listed = [n.strip() for n in names if n.strip()]
    return sorted({os.path.basename(f) for sub, m in sr.match_all(run, listed) for i, f in m.items()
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
    crops = screen_crops(a.run, work, shots) if a.run else {}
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
    todo, missing = plan(gallery, crops, manual, a.only)
    css = os.path.join(CF, "cards", "common.css")
    jobs = []
    for g, shot in todo:
        page = os.path.join(work, os.path.basename(g["file"]) + ".html")
        with open(page, "w", encoding="utf-8") as f:
            f.write(card_html(g["card"], os.path.abspath(shot), css))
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
