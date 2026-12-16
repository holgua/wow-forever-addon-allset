# scripts/selftest_report.py: reads the last /allset-tests run from the game's saved variables, matches and cuts its
# screenshots, compares it with the fake client's run and packs it to upload (Holger, 6 Dec 2026).
# Run by run_tests.py, which defines check(), REPO and the harness's helpers (saved_variables_text).
import contextlib
import importlib.util as _ilu
import io
import tempfile
import zipfile

_spec = _ilu.spec_from_file_location("selftest_report", os.path.join(REPO, "scripts", "selftest_report.py"))
sr = _ilu.module_from_spec(_spec)
_spec.loader.exec_module(sr)

RUN = {
    "format": 1,
    "header": {"allset": "152-alpha", "client": "1.60.1 (71139), interface 16001", "locale": "enUS",
               "character": "Level 21 Paladin", "uiScale": "0.80", "uiSize": "1600 x 900", "screen": "3200 x 1800",
               "group": "party of 3", "date": "2026-12-06 20:15:00", "started": 1000000},
    "results": [{"status": "pass", "text": "Details panel: 214 texts, none cut short"},
                {"status": "fail", "text": "Bag window: Bag slot 3: no tooltip on hover"},
                {"status": "skip", "text": "Character window: not opened in 60 s"},
                {"status": "pass", "text": "Probe, locale: enUS"}],
    "counts": {"pass": 2, "fail": 1, "skip": 1},
    "times": [{"step": "Details panel", "ms": 12}],
    "probes": [{"name": "locale", "value": "enUS"}, {"name": "client", "value": "1.60.1 (71139), interface 16001"}],
    "screens": [{"name": "Details panel", "shot": 1, "at": 1000004, "rect": [100, 200, 500, 800],
                 "pieces": ["Frame|100,200,500,800||MEDIUM|5||", "FontString|110,770,300,790|OVERLAY|MEDIUM|6||Arin Vale",
                            "StatusBar|110,700,490,712||MEDIUM|6||", "Texture|120,300,160,340|ARTWORK|MEDIUM|6|atlas:x|"]},
                {"name": "Bag window", "at": 1000006, "rect": [520, 200, 800, 600], "pieces": []}],
    "shots": 1,
    "sync": ["Summary/Players in sync = 2 of 3 · Missing: Borin Stonehand (waiting for addons)",
             "Group table/Borin Stonehand/addons = asked 2 · held none · announced k3f9aa"],
}

# The game's file format, read back: strings with quotes, backslashes and new lines, nested lists, an empty table
text = saved_variables_text({"AllSetDB": {"format": 3, "x": "a\"b\\c\nd"}, "AllSetTests": RUN})
back = sr.LuaReader(text).file()
check(back["AllSetTests"] == RUN and back["AllSetDB"]["x"] == "a\"b\\c\nd",
      "selftest report: reads the saved variables as the game writes them, every value as it was")
check(sr.LuaReader('A = { "one", "two", [3] = "three", x = 1 }\nB = -1.5e2\nC = nil\n').file()
      == {"A": {1: "one", 2: "two", 3: "three", "x": 1}, "B": -150.0, "C": None},
      "selftest report: plain list entries, a key without brackets, a number with an exponent, nil")
check(sr.LuaReader('A = { [1] = "a", [2] = "b" }').file() == {"A": ["a", "b"]},
      "selftest report: a table keyed 1..n is a list")

check(sr.text(RUN).split("\n")[0] == "AllSet self test: 2 passed, 1 failed, 1 skipped"
      and "Fail Bag window: Bag slot 3: no tooltip on hover" in sr.text(RUN).split("\n")
      and "Times: Details panel 12 ms" in sr.text(RUN).split("\n")
      and sr.text(RUN).endswith("Times: Details panel 12 ms\nSync:\n" + "\n".join(RUN["sync"])),
      "selftest report: the run as text, as the results window shows it, the sync report last")
check(sr.parse_piece("FontString|110,770,300,790|OVERLAY|MEDIUM|6||Arin | Vale")["text"] == "Arin | Vale"
      and sr.parse_piece("broken") is None,
      "selftest report: a piece's text may hold a bar; a broken piece is left out")

# Screenshots: the one taken for each screen, by its time on the player's clock (4 s after the run's start here)
with tempfile.TemporaryDirectory() as tmp:
    names = ["WoWScrnShot_120626_201503.jpg", "WoWScrnShot_120626_201504.jpg", "WoWScrnShot_120626_201600.jpg",
             "notes.txt"]
    files = [os.path.join(tmp, n) for n in names]
    m = sr.match_shots(RUN, [f for f in files if sr.SHOT_NAME.search(f)])
    check(m == {0: files[1]}, "selftest report: a screen's screenshot is the one taken at its time, a screen without "
                              "one gets none %r" % m)
    check(sr.match_shots(dict(RUN, header=dict(RUN["header"], date="")), files) == {},
          "selftest report: without the run's date no screenshot is matched")

# Shots taken in the same second are one file, the last one's: the earlier get none; the screens of one step share a file
RUN2 = dict(RUN, screens=[
    {"name": "Character window", "shot": 1, "at": 1000004, "rect": [1, 2, 3, 4]},
    {"name": "Details panel", "shot": 1, "at": 1000004, "rect": [1, 2, 3, 4]},
    {"name": "Details panel 2", "shot": 2, "at": 1000004, "rect": [1, 2, 3, 4]},
    {"name": "Bag window", "shot": 3, "at": 1000008, "rect": [1, 2, 3, 4]},
    {"name": "Talent window", "shot": 4, "at": 1000009, "rect": [1, 2, 3, 4]}])
f2 = ["/x/WoWScrnShot_120626_201504.jpg", "/x/WoWScrnShot_120626_201508.jpg", "/x/WoWScrnShot_120626_201509.jpg"]
m2 = sr.match_shots(RUN2, f2)
check(m2 == {2: f2[0], 3: f2[1], 4: f2[2]},
      "selftest report: a shot overwritten in its second gets no file, the later one keeps it %r" % m2)
m3 = sr.match_shots(dict(RUN2, screens=RUN2["screens"][:2] + RUN2["screens"][3:]), f2)
check(m3 == {0: f2[0], 1: f2[0], 2: f2[1], 3: f2[2]},
      "selftest report: the screens of one step share its file %r" % m3)
# Only the cards' files staged (16 Dec 2026, the 315 deploy): a screen's shot a second before a card's would take the
# card's file, the only one near; matched for the card's screens alone, each card gets its own
only = [f2[1]]
check(sr.match_shots(dict(RUN2, screens=[dict(s, at=1000007) if s["name"] == "Details panel 2" else s
                                         for s in RUN2["screens"]]), only, {"Bag window"}) == {3: f2[1]},
      "selftest report: with only some screens' files, matched for those screens, each gets its own file")
check(sr.match_shots(dict(RUN2, screens=[dict(s, at=1000007) if s["name"] == "Details panel 2" else s
                                         for s in RUN2["screens"]]), only).get(3) != f2[1],
      "selftest report: matched for every screen, an earlier shot takes the file of a later one (why screens exist)")
check(sr.match_all(RUN2, f2, {"Bag window", "Talent window"})[0][1] == {3: f2[1], 4: f2[2]},
      "selftest report: match_all passes the screens on")
# A run alone carries the earlier group run's screens (`earlier`, 8 Dec 2026): their files still match, by the earlier header
EARLY = {"header": dict(RUN["header"], date="2026-12-06 19:00:00", started=900000),
         "screens": [{"name": "Group frames", "shot": 1, "at": 900010, "rect": [1, 2, 3, 4]}]}
SOLO = dict(RUN, earlier=[EARLY])
fe = ["/x/WoWScrnShot_120626_190010.jpg", "/x/WoWScrnShot_120626_201504.jpg"]
pairs = sr.match_all(SOLO, fe)
check(len(pairs) == 2 and pairs[0][1] == {0: fe[0]} and pairs[1][1] == {0: fe[1]},
      "selftest report: the run's carried screens match their own files, by their own header %r" % (pairs,))
check(sr.match_all(RUN, fe)[0][1] == {0: fe[1]} and len(sr.match_all(RUN, fe)) == 1,
      "selftest report: a run that carries nothing is matched as before")

# At UI scale 0.64 the saved rectangle is in UI units (the panel at 1498, not 959): 1856 x 1166 on 3456 x 2234, a Mac
# with a notch, whose screenshot holds the notch's band (63 px on top) that the game's UI leaves out: one scale, from
# the bottom (8 Dec 2026: y scaled by 2234 / 1166 cut the 229 talent window card 23 UI units short at the bottom)
H = {"uiSize": "1856 x 1166"}
k = 3456 / 1856
b = sr.ui_to_pixels(H, (3456, 2234))([1498, 100, 1800, 1000])
check(b == (round(1498 * k), round(2234 - 1000 * k), round(1800 * k), round(2234 - 100 * k)),
      "selftest report: a screen in UI units lands in place on a Retina screenshot with a notch %r" % (b,))
# The talent window of the 229 card (656 x 429 UI units, top at 1100): its whole height on the picture, none cut off
t = sr.ui_to_pixels(H, (3456, 2234))([600, 671, 1256, 1100])
check(abs((t[3] - t[1]) - 429 * k) <= 1 and abs((t[3] - t[1]) / (t[2] - t[0]) - 429 / 656) < 0.005 and t[1] >= 2234 - 1166 * k - 1,
      "selftest report: a window keeps its shape on a notch screenshot, nothing cut off below or added above %r" % (t,))

# A rectangle in the game's UI (1600 x 900, origin bottom left) on a 3200 x 1800 screenshot: twice the size, top down
box = sr.ui_to_pixels(RUN["header"], (3200, 1800))
check(box([100, 200, 500, 800]) == (200, 200, 1000, 1400) and box([-10, -10, 2000, 1000]) == (0, 0, 3200, 1800),
      "selftest report: a screen's place on a screenshot follows the UI's size, flipped to top down, kept on the picture")

try:
    from PIL import Image
    with tempfile.TemporaryDirectory() as tmp:
        shot = os.path.join(tmp, "WoWScrnShot_120626_201504.jpg")
        Image.new("RGB", (3200, 1800), (10, 20, 30)).save(shot)
        crops = sr.crop_shots(RUN, {0: shot}, tmp)
        with Image.open(os.path.join(tmp, crops[0])) as im:
            size = im.size
        check(crops == {0: "shot-1.png"} and size == (800, 1200),
              "selftest report: each screenshot is cut to its screen %r %r" % (crops, size))
except ImportError:
    # the Release workflow tests the packaged zip without pillow: the report then has no cut screenshots, no error
    with tempfile.TemporaryDirectory() as tmp:
        check(sr.crop_shots(RUN, {0: os.path.join(tmp, "WoWScrnShot_120626_201504.jpg")}, tmp) == {},
              "selftest report: without pillow, no screenshots are cut and nothing fails")

# Against the fake client: a probe answered otherwise, a check failing only in the game, a screen with other pieces
fake = dict(RUN, probes=[{"name": "locale", "value": "deDE"}],
            results=[{"status": "pass", "text": "Bag window: 30 hovers, 0 clicks"}],
            screens=[dict(RUN["screens"][0], pieces=RUN["screens"][0]["pieces"][:2])])
d = sr.compare(RUN, fake)
check(("locale", "enUS", "deDE") in d["probes"] and ("client", RUN["probes"][1]["value"], None) in d["probes"],
      "selftest report: probes answered otherwise, or not asked in the fake client %r" % d["probes"])
check(d["only_game"] == ["Bag window: Bag slot 3: no tooltip on hover"],
      "selftest report: a check that fails in the game and passes in the fake client %r" % d["only_game"])
check(("Bag window", "only in the game") in d["screens"]
      and ("Details panel", "StatusBar: 1 in the game, 0 in the fake client") in d["screens"],
      "selftest report: screens one side lacks, and kinds of pieces in other numbers %r" % d["screens"])
check(sr.compare(RUN, None) == {"probes": [], "only_game": [], "screens": []},
      "selftest report: no fake run, no comparison")

page = sr.report_html(RUN, d, {0: "shot-1.png"})
check("<h1>AllSet self test: 2 passed, 1 failed, 1 skipped</h1>" in page and page.count("<svg") == 2
      and '<img src="shot-1.png"' in page and "Arin Vale" in page and "deDE" in page
      and "Borin Stonehand (waiting for addons)" in page,
      "selftest report: the page has the counts, each screen drawn, its screenshot, the differences and the sync report")

# The whole script on a WoW Forever folder, and its zip to upload
with tempfile.TemporaryDirectory() as tmp:
    sv = os.path.join(tmp, "WTF", "Account", "ACC", "SavedVariables")
    os.makedirs(sv)
    os.makedirs(os.path.join(tmp, "Screenshots"))
    with open(os.path.join(sv, "AllSet-Tests.lua"), "w") as f:
        f.write(text)
    with open(os.path.join(tmp, "Screenshots", "WoWScrnShot_120626_201504.jpg"), "wb") as f:
        f.write(b"jpg")
    with open(os.path.join(tmp, "Screenshots", "WoWScrnShot_010126_101010.jpg"), "wb") as f:
        f.write(b"old")
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        rc = sr.main([tmp, "--zip", "--out", os.path.join(tmp, "out")])
    zpath = out.getvalue().strip()
    names = sorted(zipfile.ZipFile(zpath).namelist()) if rc == 0 and os.path.exists(zpath) else []
    check(names == ["AllSet-Tests.lua", "Screenshots/WoWScrnShot_120626_201504.jpg"]
          and zpath.endswith("AllSet-selftest-20261206201500.zip"),
          "selftest report: --zip packs AllSet-Tests.lua and the run's own screenshots, not older ones %r" % names)
    with open(os.path.join(sv, "AllSet-Tests.lua"), "w") as f:
        f.write(saved_variables_text({"AllSetDB": {"format": 3}}))
    with contextlib.redirect_stdout(io.StringIO()):
        check(sr.main([tmp, "--out", os.path.join(tmp, "out")]) == 1 and sr.main([os.path.join(tmp, "none")]) == 1,
              "selftest report: no run saved, or no AllSet-Tests.lua, is said and stops")

# For a design review (Holger, 8 Dec 2026): every screenshot cut at full size and named by its screen, a hover's place
# outlined on a copy (the game's screenshot stays clean), the grid and rhythm measured from the saved boxes, the
# screenshots taken at the wrong moment named, old runs tidied away
check(sr.screen_id({"name": "Details panel hover", "kind": "Bag slot #", "state": "yours, warn"})
      == "details-panel-hover-bag-slot-n-yours-warn"
      and sr.screen_id({"name": "Details panel click", "kind": "Bags", "state": "yours, warn", "phase": "after"})
      == "details-panel-click-bags-yours-warn-after",
      "selftest report: a screenshot's file is named by its screen, kind, state and phase")
HOVER = {"name": "Details panel hover", "kind": "Bags", "state": "yours, warn", "shot": 1, "at": 1000004,
         "rect": [100, 200, 500, 800], "place": [120, 700, 300, 712], "seen": True,
         "pieces": ["Frame|300,600,480,712||TOOLTIP|1||", "FontString|310,690,470,705|ARTWORK|TOOLTIP|1||Bags"]}
try:
    from PIL import Image
    with tempfile.TemporaryDirectory() as tmp:
        shot = os.path.join(tmp, "WoWScrnShot_120626_201504.jpg")
        im = Image.new("RGB", (3200, 1800), (10, 20, 30))
        im.paste((200, 180, 40), (300, 300, 900, 500))
        im.save(shot, quality=100)
        blank = os.path.join(tmp, "WoWScrnShot_120626_201505.png")
        Image.new("RGB", (3200, 1800), (0, 0, 0)).save(blank)
        run = dict(RUN, screens=[HOVER, dict(RUN["screens"][0], shot=2, at=1000005)])
        done, empty = sr.review_shots([(run, {0: shot, 1: blank})], os.path.join(tmp, "screens"))
        names = sorted(os.listdir(os.path.join(tmp, "screens")))
        with Image.open(os.path.join(tmp, "screens", done[0][1])) as a, \
                Image.open(os.path.join(tmp, "screens", done[0][2])) as b:
            size, clean, lined = a.size, a.getpixel((40, 174)), b.getpixel((38, 174))
        # the place 120..300 x 700..712 on the 400 x 600 screen, twice the size: x 40..400, y 176..200 in the crop
        check(names == ["001-details-panel-hover-bags-yours-warn-outline.png", "001-details-panel-hover-bags-yours-warn.png",
                        "002-details-panel.png"] and size == (800, 1200) and lined == sr.OUTLINE and clean != sr.OUTLINE
              and done[1][2] is None,
              "selftest report: each screenshot cut at full size, named by its screen; a hover's place outlined on a "
              "copy only %r %r %r" % (names, lined, clean))
        check([s["name"] for s, _ in empty] == ["Details panel"],
              "selftest report: a screenshot with nothing on it (one colour) is named %r" % [s["name"] for s, _ in empty])
        txt = sr.measurements_text(run, done, sr.wrong_moment(dict(run, screens=[dict(HOVER, seen=False)])) + empty)
        check("== Details panel hover Bags yours, warn: 001-details-panel-hover-bags-yours-warn.png, "
              "001-details-panel-hover-bags-yours-warn-outline.png" in txt
              and "== Taken at the wrong moment" in txt
              and "Details panel hover Bags yours, warn: its window or tooltip was gone when the game took it" in txt
              and "Details panel: nothing drawn on its screenshot" in txt,
              "selftest report: the measurements name each screen's files, and the screenshots taken at the wrong "
              "moment or with nothing on them:\n%s" % txt)
except ImportError:
    check(sr.review_shots([(RUN, {0: "x.jpg"})], "/nonexistent") == ([], []),
          "selftest report: without pillow, no review copies and nothing fails")
check(sr.wrong_moment(dict(RUN, screens=[HOVER, dict(HOVER, seen=False), dict(HOVER, seen=None)])) ==
      [(dict(HOVER, seen=False), "its window or tooltip was gone when the game took it")],
      "selftest report: a screenshot whose window or tooltip was gone when the game took it is named; one the self "
      "test didn't watch isn't")

# The grid and rhythm a reviewer reads: a panel 300 wide, keys at left 10, values at left 150, one key 2 units off, rows
# every 20 units but one at 22
PANEL = {"name": "Details panel", "rect": [100, 100, 400, 400], "pieces": ["Frame|100,100,400,400||MEDIUM|1||"]}
for k, top in enumerate((380, 360, 340, 318, 298)):
    x = 112 if k == 2 else 110
    PANEL["pieces"] += ["FontString|%d,%d,200,%d|OVERLAY|MEDIUM|2||Key %d" % (x, top - 12, top, k),
                        "FontString|250,%d,390,%d|OVERLAY|MEDIUM|2||Value %d" % (top - 12, top, k)]
m = sr.measure(PANEL)
check(m["size"] == [300, 300] and m["left"] == [(150, 5), (10, 4)] and m["right"] == [(100, 5), (290, 5)]
      and m["rhythm"] == {150: [20, 20, 22, 20], 10: [20, 42, 20]} and m["steps"] == [(20, 5)]
      and [(o["piece"], o["side"], o["off"]) for o in m["near"]] == [("Key 2", "left", 2)],
      "selftest report: a screen's shared edges, its rows' steps and a piece 2 units off a shared edge, measured %r" % m)
check(sr.measure({"name": "x"}) is None and sr.measure({"name": "x", "rect": [0, 0, 10, 10], "pieces": []})["left"] == [],
      "selftest report: a screen without a place or pieces measures nothing")
_t = sr.measurements_text({"screens": [PANEL]})
check("left edges shared: 150 (5 pieces), 10 (4 pieces)" in _t and "rows at left 150, steps: 20 20 22 20" in _t
      and "row steps shared: 20 (5 times)" in _t
      and "near a shared edge: 'Key 2', left edge at 12, +2 from 10" in _t,
      "selftest report: the measurements as text:\n%s" % _t)

# Tidy: the run's screenshots into Screenshots/AllSet-Tests/<date>/, the last two runs kept, older ones deleted only
# with --delete; the player's own screenshots left alone
with tempfile.TemporaryDirectory() as tmp:
    shots_dir = os.path.join(tmp, "Screenshots")
    for d in ("2026-1201_100000", "2026-1202_100000", "2026-1203_100000"):
        os.makedirs(os.path.join(shots_dir, sr.TIDY, d))
    for n in ("WoWScrnShot_120626_201504.jpg", "WoWScrnShot_010126_101010.jpg"):
        open(os.path.join(shots_dir, n), "w").close()
    home, old = sr.tidy(RUN, shots_dir)
    check(os.path.basename(home) == "2026-1206_201500"
          and os.listdir(home) == ["WoWScrnShot_120626_201504.jpg"]
          and sorted(os.listdir(shots_dir)) == [sr.TIDY, "WoWScrnShot_010126_101010.jpg"]
          and [os.path.basename(d) for d in old] == ["2026-1201_100000", "2026-1202_100000"]
          and len(os.listdir(os.path.join(shots_dir, sr.TIDY))) == 4,
          "selftest report: --tidy moves the run's screenshots into its dated folder, names the runs beyond the last "
          "two and deletes nothing %r" % [home, old])
    check(sr.run_files(RUN, shots_dir) == [os.path.join(home, "WoWScrnShot_120626_201504.jpg")],
          "selftest report: a tidied run's screenshots are still found")
    home, old = sr.tidy(RUN, shots_dir, delete=True)
    check(sorted(os.listdir(os.path.join(shots_dir, sr.TIDY))) == ["2026-1203_100000", "2026-1206_201500"]
          and os.path.exists(os.path.join(home, "WoWScrnShot_120626_201504.jpg")),
          "selftest report: --tidy --delete keeps the last two runs %r" % os.listdir(os.path.join(shots_dir, sr.TIDY)))

# --names: which of the game's screenshots (as a folder listing names them) the run took, to copy only those
check(sr.run_names(RUN, ["WoWScrnShot_120626_201504.jpg", "WoWScrnShot_010126_101010.jpg", "notes.txt", ""])
      == ["WoWScrnShot_120626_201504.jpg"],
      "selftest report: --names picks the run's own screenshots out of a folder listing")
with tempfile.TemporaryDirectory() as tmp:
    _sv = os.path.join(tmp, "AllSet-Tests.lua")
    with open(_sv, "w") as f:
        f.write(text)
    with open(os.path.join(tmp, "names.txt"), "w") as f:
        f.write("WoWScrnShot_120626_201504.jpg\nWoWScrnShot_010126_101010.jpg\n")
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        rc = sr.main([_sv, "--names", os.path.join(tmp, "names.txt")])
    check(rc == 0 and out.getvalue() == "WoWScrnShot_120626_201504.jpg\n",
          "selftest report: --names prints the run's screenshots, one per line %r" % out.getvalue())

# --purge (Holger, 12 Dec 2026, `/allset-tests purge`): every screenshot the self test runs took is deleted: the tidied
# folders whole, the loose ones of the saved run and of the runs purged in game (their times, shotTimes); the player's
# own screenshots stay. It works with no run saved, after the purge's /reload.
with tempfile.TemporaryDirectory() as tmp:
    sv = os.path.join(tmp, "WTF", "Account", "ACC", "SavedVariables")
    shots_dir = os.path.join(tmp, "Screenshots")
    os.makedirs(sv)
    os.makedirs(os.path.join(shots_dir, sr.TIDY, "2026-1201_100000"))
    tidied = os.path.join(shots_dir, sr.TIDY, "2026-1201_100000", "WoWScrnShot_120126_100005.jpg")
    names = ["WoWScrnShot_120626_201504.jpg", "WoWScrnShot_120726_090012.jpg", "WoWScrnShot_010126_101010.jpg"]
    for p in [tidied] + [os.path.join(shots_dir, n) for n in names]:
        open(p, "w").close()
    purged = {"shotTimes": [{"date": "2026-12-07 09:00:00", "started": 2000000, "at": [2000012]}]}
    with open(os.path.join(sv, "AllSet-Tests.lua"), "w") as f:
        f.write(saved_variables_text({"AllSetTests": purged}))
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        rc = sr.main([tmp, "--purge"])
    check(rc == 0 and sorted(os.listdir(shots_dir)) == ["WoWScrnShot_010126_101010.jpg", "WoWScrnShot_120626_201504.jpg"]
          and out.getvalue().startswith("Deleted 2 screenshots"),
          "selftest report: --purge with only the purged runs' times deletes theirs and the tidied folders %r"
          % [os.listdir(shots_dir), out.getvalue()])
    with open(os.path.join(sv, "AllSet-Tests.lua"), "w") as f:
        f.write(saved_variables_text({"AllSetTests": dict(RUN)}))
    with contextlib.redirect_stdout(io.StringIO()):
        rc = sr.main([tmp, "--purge"])
    check(rc == 0 and os.listdir(shots_dir) == ["WoWScrnShot_010126_101010.jpg"],
          "selftest report: --purge deletes the saved run's screenshots, not the player's own %r" % os.listdir(shots_dir))
    with open(os.path.join(sv, "AllSet-Tests.lua"), "w") as f:
        f.write(saved_variables_text({"AllSetDB": {"format": 3}}))
    with contextlib.redirect_stdout(io.StringIO()):
        check(sr.main([tmp, "--purge"]) == 0 and os.listdir(shots_dir) == ["WoWScrnShot_010126_101010.jpg"],
              "selftest report: --purge with nothing saved deletes nothing of the player's")
check(sr.purged_runs({"shotTimes": [{"date": "d", "started": 5, "at": [7, 9]}]})
      == [{"header": {"date": "d", "started": 5}, "screens": [{"shot": 1, "at": 7}, {"shot": 2, "at": 9}]}],
      "selftest report: the purged runs' times read as runs")
