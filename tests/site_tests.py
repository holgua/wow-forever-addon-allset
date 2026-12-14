# AllSet's website (Holger, 14 Dec 2026): scripts/site.py builds docs/site/ into a site, cuts its screenshots out of
# the CurseForge gallery cards, writes the readiness phrases from Readiness.lua and checks the page; browse() looks at
# it in a browser. Run by run_tests.py, which defines check() and REPO.
import importlib.util as _ilu
import json
import re
import shutil
import tempfile

# site.py needs Pillow. The Tests and Website workflows install it; the Release workflow's test runs, which test the
# add-on again before they upload it, install only lupa, and stopped at "No module named 'PIL'" (the release of PR 436,
# 14 Dec 2026). There these checks are left out, as repo_checks and badges leave theirs: they test a tool, not the add-on.
try:
    from PIL import Image, ImageDraw
except ImportError:
    Image = None
if Image is None:
    check(True, "site: Pillow is not installed here, so the website's checks are left out (the Tests and Website "
                "workflows run them)")
else:

    _spec = _ilu.spec_from_file_location("site", os.path.join(REPO, "scripts", "site.py"))
    site = _ilu.module_from_spec(_spec)
    _spec.loader.exec_module(site)

    _tmp = tempfile.mkdtemp(prefix="allset-site-")
    OUT = os.path.join(_tmp, "site")

    # --- The screenshots: inside each card's gold frame ---------------------------------------------------------------
    _card = Image.new("RGB", (1600, 900), (20, 15, 10))
    _d = ImageDraw.Draw(_card)
    _d.rectangle((300, 100, 900, 700), outline=site.FRAME, width=3)
    _d.rectangle((303, 103, 897, 697), fill=(200, 50, 50))
    check(site.shot_box(_card) == (303, 103, 898, 698),
          "site: the screenshot is the picture inside the card's 3 px gold frame", site.shot_box(_card))
    _d.rectangle((300, 100, 900, 700), outline=(255, 209, 0), width=3)
    check(site.shot_box(_card) is None, "site: a card with no gold frame has no screenshot to cut, it isn't guessed")
    _plain = Image.new("RGB", (1600, 900), site.FRAME)
    check(site.shot_box(_plain) is not None and site.shot_box(Image.new("RGB", (1600, 900), (0, 0, 0))) is None,
          "site: a card all of the frame's colour isn't mistaken for no frame, a black one has none")

    _pics, _missing = site.shots()
    check(_missing == [] and sorted(_pics) == sorted(site.SHOTS + ["readiness-hover"]),
          "site: every gallery card the page shows has its gold frame, and the readiness hover is cut", _missing)
    with Image.open(os.path.join(site.CARDS, site.HOVER[0] + ".png")) as _c:
        _box = site.shot_box(_c)
    _x, _y, _w, _h = site.HOVER[1]
    check(_box is not None and _box[0] <= _x and _box[1] <= _y and _x + _w <= _box[2] and _y + _h <= _box[3],
          "site: the readiness hover lies inside 06-readiness's screenshot (a new card moves it: update HOVER)", (_box, site.HOVER))
    _hover = _pics["readiness-hover"].convert("L")
    _dark = sum(1 for v in _hover.resize((39, 34)).getdata() if v < 60) / (39 * 34)
    check(_hover.size == (_w * site.HOVER[2], _h * site.HOVER[2]) and _dark > 0.6,
          "site: the readiness hover is the tooltip, mostly dark behind its text, shown twice its size", (_hover.size, _dark))

    # --- The deploy skill's website step: spots measured on the current cards, every card on the site ---------------
    check(site.spots() == [] and site.unshown() == [],
          "site: the hero's hover areas and the readiness hover's cut were measured on the gallery's current cards, and "
          "every gallery card is on the site or named as left out", (site.spots(), site.unshown()))
    _gal = os.path.join(_tmp, "gallery.json")
    with open(site.GALLERY, encoding="utf-8") as _f:
        _cards = json.load(_f)
    for _c in _cards:
        if _c["file"].endswith("09-party.png"):
            _c["madeFrom"] = "999-alpha"
    _cards.append({"file": "images/11-new.png", "madeFrom": "999-alpha", "title": "A new highlight"})
    with open(_gal, "w", encoding="utf-8") as _f:
        json.dump(_cards, _f)
    _sp = site.spots(_gal)
    check(len(_sp) == 1 and "09-party" in _sp[0] and "hero's four hover areas" in _sp[0] and "999-alpha" in _sp[0],
          "site: a party card made again names the hero's hover areas to measure on it (the deploy run's card pull "
          "request fails until they are)", _sp)
    check(site.spots(_gal, {"09-party": "999-alpha", "06-readiness": "291-alpha"}) == [],
          "site: once measured on the new card and its version set in MEASURED_ON, the spots pass")
    _un = site.unshown(_gal)
    check(len(_un) == 1 and "11-new" in _un[0], "site: a gallery card the deploy skill adds for a new highlight can't "
          "stay off the site unnoticed", _un)
    check(site.unshown(_gal, left_out=dict(site.LEFT_OUT, **{"11-new": "why"})) == []
          and site.unshown(_gal, shown=site.SHOTS + ["11-new"]) == [],
          "site: a new card passes once it is on the site or named as left out, with why")

    # --- Readiness.lua's phrases --------------------------------------------------------------------------------------
    _ph = site.readiness()
    check([n for n, _, _ in _ph] == [100, 90, 80, 70, 60, 50, 40, 30, 20, 10, 0] and _ph[0][1] == "Born ready"
          and _ph[-1][1] == "Technically present",
          "site: the eleven phrases and their lowest scores are read from Readiness.lua's PR.READINESS_PHRASES", _ph)
    check([g for _, _, g in _ph] == ["good"] * 3 + ["warn"] * 3 + ["bad"] * 5,
          "site: each phrase's colour is its grade from PR.READINESS_GRADES (green from 80, orange from 50, red below)")
    _lua = os.path.join(_tmp, "Readiness.lua")
    with open(_lua, "w", encoding="utf-8") as _f:
        _f.write('PR.READINESS_PHRASES = {\n    { min = 100, text = "All there" },\n    { min = 0, text = "Not there" },\n}\n'
                 'PR.READINESS_GRADES = {\n    { min = 50, grade = "good" },\n    { min = 0, grade = "bad" },\n}\n')
    check(site.readiness(_lua) == [(100, "All there", "good"), (0, "Not there", "bad")],
          "site: a changed phrase in Readiness.lua changes the page's phrase: it is read, not copied")

    # --- The build ----------------------------------------------------------------------------------------------------
    _found = site.build(OUT)
    check(_found == [], "site: the site builds and its page passes every check", _found)
    with open(os.path.join(OUT, "index.html"), encoding="utf-8") as _f:
        PAGE = _f.read()
    _text, _links, _pictures, _codes = site.read_page(PAGE)
    check(all(os.path.exists(os.path.join(OUT, p)) for p in _pictures) and len(set(_pictures)) >= len(site.SHOTS) + 2,
          "site: every picture the page names is in the site (the screenshots, the hover, the logo)", sorted(set(_pictures)))
    check(not os.path.exists(os.path.join(OUT, "README.md")) and os.path.exists(os.path.join(OUT, "fonts", "OFL.txt")),
          "site: the folder's README stays out of the site, the fonts' licence goes with them")
    _order = [t for _, t, _ in _ph]
    _at = [_text.find(t) for t in _order]
    check(all(a >= 0 for a in _at) and _at == sorted(_at) and site.SCALE_MARK not in PAGE,
          "site: the page lists the eleven phrases in order, best first", _at)
    check(all(('<b class="%s">%s</b>' % (site.GRADE_CLASS[g], t)) in PAGE for _, t, g in _ph),
          "site: each phrase is drawn in its grade's colour")
    _imgs = re.findall(r'<img [^>]*src="img/([^"]+)"[^>]*>', PAGE)
    _sized = re.findall(r'<img [^>]*src="img/([^"]+)" width="(\d+)" height="(\d+)"', PAGE)
    _true = {n: Image.open(os.path.join(OUT, "img", n)).size for n, _, _ in _sized}
    check(len(_sized) == len(_imgs) and all(_true[n] == (int(w), int(h)) for n, w, h in _sized),
          "site: every picture carries its own width and height, so the page doesn't jump while they load", _sized)
    check(sorted(set(c for c in _codes if c.startswith("/"))) == ["/allset", "/allset help"]
          and {"/allset", "/allset help"} <= site._cp().commands(),
          "site: the page names the commands /allset and /allset help, as Core.lua has them", _codes)
    check(_links.count(site.CURSEFORGE) == 1 and _links.count(site.LATEST) == 1,
          "site: Get it on CurseForge and the latest release on GitHub are linked once each, in the hero")
    check(site.versions(_text) == [] and "AllSet-Tests" in _text,
          "site: no version number on the page; the hand install names the AllSet zip, not AllSet-Tests")

    # --- The page check catches each fault ----------------------------------------------------------------------------
    check(site.versions("291-alpha 0.54-alpha version 3 v12 shows 432") == ["291-alpha", "0.54-alpha", "version 3", "v12", "432"],
          "site: a version is found as a label, after 'version', as v12 or as a bare number above 100",
          site.versions("291-alpha 0.54-alpha version 3 v12 shows 432"))
    check(site.versions("latency above 400 ms, 100 Born ready, 15 fps, 80% full, 120 fps") == [],
          "site: a number with its unit, and the top score 100, aren't versions")
    BROKEN = os.path.join(_tmp, "broken")
    FAULTS = [
        ("<p>New in 291-alpha.</p>", "a version number on the page: 291-alpha"),
        ("<p>Install it with WowUp.</p>", "'WowUp' is on the page"),
        ("<p>Shows the next step...</p>", "text cut short: step..."),
        ("<p><code>/allset debug</code> shows more.</p>", "/allset debug is not a command AllSet has"),
        ('<a href="%s">again</a>' % site.CURSEFORGE, "Get it on CurseForge is there 2 times, not once"),
        ('<a href="#nowhere">there</a>', "the link #nowhere leads to no section"),
        ('<img src="img/gone.jpg" alt="">', "the picture img/gone.jpg isn't in the site"),
    ]
    for _add, _says in FAULTS:
        shutil.rmtree(BROKEN, ignore_errors=True)
        shutil.copytree(OUT, BROKEN)
        with open(os.path.join(BROKEN, "index.html"), "w", encoding="utf-8") as _f:
            _f.write(PAGE.replace("</footer>", _add + "</footer>"))
        _p = site.problems(BROKEN)
        check(any(_says in x for x in _p), "site: the page check finds %r" % _says, _p)
    shutil.rmtree(BROKEN, ignore_errors=True)
    shutil.copytree(OUT, BROKEN)
    with open(os.path.join(BROKEN, "index.html"), "w", encoding="utf-8") as _f:
        _f.write(PAGE.replace("<code>/allset help</code>", "<code>/allset changelog</code>"))
    _p = site.problems(BROKEN)
    check(any("/allset help isn't on the page" in x for x in _p) and not any("not a command" in x for x in _p),
          "site: the page must name /allset help; /allset changelog is a command AllSet has", _p)

    # --- What runs it, and what it never touches ----------------------------------------------------------------------
    _rt = _ilu.spec_from_file_location("run_tests", os.path.join(REPO, "tests", "run_tests.py"))
    run_tests = _ilu.module_from_spec(_rt)
    _rt.loader.exec_module(run_tests)
    check(all("site_tests" in (run_tests.fitting_files([f]) or []) for f in
              ["docs/site/index.html", "scripts/site.py", "curseforge/images/09-party.png", "curseforge/page.json"]),
          "site: a change to the page, its script or the gallery cards runs the site tests")
    _site_files = [os.path.join(r, f)[len(REPO) + 1:] for r, _, fs in os.walk(site.SRC) for f in fs]
    check(_site_files and not any(f.endswith((".lua", ".toc")) for f in _site_files),
          "site: no file of the site is an add-on file, so a change to it makes no version (scripts/version.py)")
    with open(os.path.join(REPO, ".github", "workflows", "pages.yml"), encoding="utf-8") as _f:
        _wf = _f.read()
    check("python scripts/site.py build" in _wf and "python scripts/site.py browse" in _wf
          and _wf.index("site.py browse") < _wf.index("upload-pages-artifact") < _wf.index("deploy-pages")
          and "refs/heads/main" in _wf and "docs/site/**" in _wf,
          "site: the Website workflow builds, checks and looks at the page before it publishes, and publishes only from main")
    _steps = "\n".join(l.split("#")[0] for l in _wf.splitlines())     # what runs, without the comments
    check(not re.search(r"github\.io|repository:|git push|contents: write|secrets\.", _steps),
          "site: the Website workflow publishes only this repository's own Pages site: no other repository, no push "
          "(Holger, 14 Dec 2026: nothing else on holgua.github.io changes)")
    check(all(re.search(r"@[0-9a-f]{40} # v", l) for l in _wf.splitlines() if "uses:" in l),
          "site: every action of the Website workflow is pinned to a commit (docs/RELEASING.md)")

    # --- In a browser -------------------------------------------------------------------------------------------------
    try:
        import playwright.sync_api  # noqa: F401
        _browser = True
    except ImportError:
        _browser = False
    if not _browser:
        check(True, "site: the browser check is skipped: Playwright for Python isn't installed here (the Website workflow "
                    "runs it before it publishes)")
    else:
        _b = site.browse(OUT)
        check(_b == [], "site: in a browser, no script error, every section link and hover area lands on its section, "
                        "the lightbox opens and closes, nothing wider than 390 px", _b)
        shutil.rmtree(BROKEN, ignore_errors=True)
        shutil.copytree(OUT, BROKEN)
        with open(os.path.join(BROKEN, "index.html"), "w", encoding="utf-8") as _f:
            _f.write(PAGE.replace("</footer>", '<div style="width:900px">wide</div><script>nope()</script></footer>')
                     .replace('href="#quests"', 'href="#install"', 1))
        _b = site.browse(BROKEN)
        check(any("390 px: the page is" in x for x in _b) and any("script error" in x for x in _b),
              "site: the browser check finds a page wider than a phone and a script error", _b)

    shutil.rmtree(_tmp, ignore_errors=True)
