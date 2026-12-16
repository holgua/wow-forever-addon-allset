"""AllSet's website (Holger, 14 Dec 2026, refine/website/brief.md in the project files): one page on Cloudflare Pages,
https://allset-forever.pages.dev/ (since 16 Dec 2026; GitHub Pages before), published by .github/workflows/pages.yml.
The old address, holgua.github.io/wow-forever-addon-allset/, only forwards here (forward()): installed AllSets name it.

The page is hand-written in docs/site/ (index.html, site.css, site.js, fonts/). This script builds it into _site/:
- the screenshots, cut out of the CurseForge gallery cards (curseforge/images/*.png) inside each card's gold frame,
  so no picture is kept twice; the readiness section uses only the hover's part of 06-readiness;
- the eleven readiness phrases, their scores and colours, read from Readiness.lua (PR.READINESS_PHRASES and
  PR.READINESS_GRADES), so the page can't drift from the game;
- each picture's width and height, so the page doesn't jump while they load.
It fails when a gallery card made again since the hero's hover areas or the readiness hover's cut were measured on it
(spots()), and when a gallery card is neither on the page nor named as left out (unshown()): the deploy skill's website
step keeps both in step. Then it checks the built page (problems()): no version number, none of curseforge/page.json's notOnPage words, no text
cut short, only commands Core.lua has, the CurseForge and latest-release links once each, every picture there.

And browse() opens the built page in a headless browser (Playwright for Python, the Pages workflow installs it): no
script error, every section link and every hover area of the hero screenshot scrolls to its section, a screenshot
opens in the lightbox, nothing wider than a 390 px phone screen.

It ships its own HTTP headers (docs/site/_headers, Cloudflare Pages' format): a content security policy that lets the
page load only its own files, and the usual hardening; browse() serves them, so the page is looked at under them, and
live() checks the published site sends them.

Run:  python scripts/site.py build [--out _site]    build the site, then check it; fails on a problem
      python scripts/site.py check [--out _site]    check a site already built
      python scripts/site.py browse [--out _site]   the browser check of a site already built (SITE_BROWSER: a
                                                    browser's path; else Playwright's own, else the installed Chrome)
      python scripts/site.py forward [--out _forward]  the old github.io address's pages, which forward to SITE
      python scripts/site.py live                   the published site: answers, sends its headers, is this build
"""
import argparse
import html
import html.parser
import importlib.util
import json
import os
import re
import shutil
import sys

from PIL import Image, ImageChops

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(REPO, "docs", "site")
CARDS = os.path.join(REPO, "curseforge", "images")
OUT = os.path.join(REPO, "_site")

# Where the site lives (Holger, 16 Dec 2026: Cloudflare Pages, project allset-forever; "allset" was taken), and where it
# lived: AllSet.toc's X-Website, the CurseForge description and the README name SITE; OLD only forwards to it
SITE = "https://allset-forever.pages.dev/"
OLD = "https://holgua.github.io/wow-forever-addon-allset/"
PROJECT = "allset-forever"
FORWARD = os.path.join(REPO, "_forward")
# The headers every response of the site must carry (docs/site/_headers): CSP lets the page load only its own files
# (its hero's measured hover areas are style attributes, so styles allow inline; scripts don't), and Cloudflare Web
# Analytics' beacon (Holger, 16 Dec 2026: real visitors' load time and Core Web Vitals, no cookies, nothing stored on
# the visitor's device): Pages puts its script tag into every page it serves, and the beacon reports to Cloudflare
HEADERS = {
    "Content-Security-Policy": "default-src 'none'; script-src 'self' https://static.cloudflareinsights.com; "
                               "connect-src 'self' https://cloudflareinsights.com; style-src 'self' 'unsafe-inline'; "
                               "img-src 'self'; font-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
    "X-Content-Type-Options": "nosniff",
    "Referrer-Policy": "strict-origin-when-cross-origin",
    "Permissions-Policy": "camera=(), microphone=(), geolocation=(), payment=(), usb=(), interest-cohort=()",
    "Cross-Origin-Opener-Policy": "same-origin",
}

# The beacon Pages puts into a served page, with the comments around it: the live check takes it out before it
# compares the page with this build's (any other change still differs)
BEACON = re.compile(r"(<!-- Cloudflare Pages Analytics -->)?<script[^>]*static\.cloudflareinsights\.com/beacon\.min\.js"
                    r"[^>]*>\s*</script>(<!-- Cloudflare Pages Analytics -->)?")

CURSEFORGE = "https://www.curseforge.com/wow/addons/allset"
LATEST = "https://github.com/holgua/wow-forever-addon-allset/releases/latest"

# The screenshots the page shows, each cut out of its gallery card inside the card's gold frame (.shot in
# scripts/curseforge_cards.py: 3 px of #7a6235), found inside SEARCH so the card's own edges never count
SHOTS = ["03-why", "04-talents", "05-bags", "07-badges", "08-quests", "09-party", "10-party-quests"]
FRAME = (0x7a, 0x62, 0x35)
FRAME_WIDTH = 3
SEARCH = (40, 40, 1560, 860)        # x0, y0, x1, y1 on the 1600 x 900 card
# The readiness hover in 06-readiness (x, y, width, height on the card), shown twice its size: the only part of that
# card the page uses. A new card from the deploy skill moves it: site_tests checks it still holds the hover's frame.
HOVER = ("06-readiness", (1330, 70, 175, 114), 2)
# The fixed spots on the cards, and the card version each was measured on (gallery.json's madeFrom): the hero's four
# hover areas in index.html (left/top/width/height in % of 09-party's screenshot) and HOVER above. A card made again
# by the deploy skill can move them: until they are measured again on the new card and its version is set here,
# spots() names them, the build fails, and so does the deploy run's card pull request.
MEASURED_ON = {"09-party": "315-alpha", "06-readiness": "315-alpha"}
# Gallery cards the site doesn't show, each with why: every other card is in SHOTS or is HOVER's card, so a card the
# deploy skill adds for a new highlight can't stay off the site unnoticed (unshown()).
LEFT_OUT = {"01-hero": "drawn for CurseForge, not a screenshot: the site's hero is the party panel"}
GALLERY = os.path.join(REPO, "curseforge", "gallery.json")
JPEG_QUALITY = 86
LOGO = os.path.join(REPO, "curseforge", "logo.png")
LOGO_SIZE = 76                      # shown at 38 px, sharp on a double-density screen

GRADE_CLASS = {"good": "g1", "warn": "g2", "bad": "g3"}
SCALE_MARK = "<!-- build: readiness phrases from Readiness.lua -->"


def _cp():
    """scripts/curseforge_page.py, for the commands Core.lua has and the text-cut-short rule"""
    spec = importlib.util.spec_from_file_location("curseforge_page", os.path.join(REPO, "scripts", "curseforge_page.py"))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


# --- Screenshots --------------------------------------------------------------------------------------------------
def shot_box(img, search=SEARCH, frame=FRAME, tolerance=12):
    """The picture inside a card's gold frame, as (x0, y0, x1, y1) for Image.crop, or None without a frame: the
    outermost rows and columns inside search with more than 200 pixels of the frame's colour, less the frame's width"""
    x0, y0, x1, y1 = search
    w, h = x1 - x0, y1 - y0
    bands = img.convert("RGB").crop(search).split()
    masks = [b.point(lambda v, f=f: 255 if abs(v - f) < tolerance else 0) for b, f in zip(bands, frame)]
    mask = ImageChops.multiply(ImageChops.multiply(masks[0], masks[1]), masks[2])     # 255 where all three match
    col, row = mask.resize((1, h), Image.BOX), mask.resize((w, 1), Image.BOX)
    per_row = [col.getpixel((0, y)) for y in range(h)]              # each row's share of frame pixels, 0 to 255
    per_col = [row.getpixel((x, 0)) for x in range(w)]
    rows = [y for y, v in enumerate(per_row) if v * w > 200 * 255]
    cols = [x for x, v in enumerate(per_col) if v * h > 200 * 255]
    if len(rows) < 2 or len(cols) < 2 or rows[-1] - rows[0] < 50 or cols[-1] - cols[0] < 50:
        return None
    return (x0 + cols[0] + FRAME_WIDTH, y0 + rows[0] + FRAME_WIDTH, x0 + cols[-1] - FRAME_WIDTH + 1,
            y0 + rows[-1] - FRAME_WIDTH + 1)


def shots(cards=CARDS):
    """Every picture the page shows, {name: Image}, and the cards that had no frame to cut"""
    out, missing = {}, []
    for name in SHOTS:
        with Image.open(os.path.join(cards, name + ".png")) as card:
            box = shot_box(card)
            if box is None:
                missing.append(name)
            else:
                out[name] = card.convert("RGB").crop(box)
    card_name, (x, y, w, h), scale = HOVER
    with Image.open(os.path.join(cards, card_name + ".png")) as card:
        out["readiness-hover"] = card.convert("RGB").crop((x, y, x + w, y + h)).resize((w * scale, h * scale),
                                                                                         Image.LANCZOS)
    return out, missing


def _gallery(path=GALLERY):
    """{card name: madeFrom} for every card of curseforge/gallery.json, in its order"""
    with open(path, encoding="utf-8") as f:
        return {os.path.splitext(os.path.basename(c["file"]))[0]: c.get("madeFrom") for c in json.load(f)}


def spots(gallery=GALLERY, measured=None):
    """The fixed spots measured on a card older than gallery.json's copy, as sentences; [] when they all fit"""
    cards = _gallery(gallery)
    found = []
    for name, version in sorted((measured or MEASURED_ON).items()):
        what = "the readiness hover's cut (HOVER)" if name == HOVER[0] else "the hero's four hover areas in index.html"
        if cards.get(name, version) != version:
            found.append("%s: made again on %s, but %s was measured on %s: measure it on the new card, then set "
                         "MEASURED_ON in scripts/site.py" % (name, cards[name], what, version))
    return found


def unshown(gallery=GALLERY, shown=None, left_out=None):
    """Gallery cards the site neither shows nor names in LEFT_OUT, as sentences"""
    shown = set(SHOTS if shown is None else shown) | {HOVER[0]}
    out = LEFT_OUT if left_out is None else left_out
    return ["%s: a gallery card the site doesn't show: give it a section in docs/site/index.html and a place in SHOTS, "
            "or say why in LEFT_OUT (scripts/site.py)" % n for n in _gallery(gallery) if n not in shown and n not in out]


# --- Readiness.lua ------------------------------------------------------------------------------------------------
def _lua_table(text, name):
    m = re.search(r"^" + re.escape(name) + r"\s*=\s*\{(.*?)^\}", text, re.S | re.M)
    return m.group(1) if m else ""


def readiness(path=os.path.join(REPO, "Readiness.lua")):
    """The phrases best first, [(min, text, grade)], from PR.READINESS_PHRASES and PR.READINESS_GRADES"""
    with open(path, encoding="utf-8") as f:
        text = f.read()
    phrases = [(int(n), t) for n, t in re.findall(r'min\s*=\s*(\d+),\s*text\s*=\s*"([^"]+)"',
                                                   _lua_table(text, "PR.READINESS_PHRASES"))]
    grades = [(int(n), g) for n, g in re.findall(r'min\s*=\s*(\d+),\s*grade\s*=\s*"([a-z]+)"',
                                                 _lua_table(text, "PR.READINESS_GRADES"))]
    out = []
    for n, t in phrases:
        grade = next((g for m, g in grades if n >= m), grades[-1][1] if grades else "bad")
        out.append((n, t, grade))
    return out


def scale_html(phrases):
    """The readiness section's scale: each phrase with its lowest score, coloured by its grade"""
    rows = []
    for i, (n, t, grade) in enumerate(phrases):
        score = str(n) if i == 0 else "%d+" % n
        rows.append('      <div><span>%s</span><b class="%s">%s</b></div>' % (score, GRADE_CLASS[grade], html.escape(t)))
    return "\n".join(rows)


# --- Build --------------------------------------------------------------------------------------------------------
def _sizes(page, out):
    """Each <img src="img/..."> with its picture's width and height"""
    def add(m):
        tag, src = m.group(0), m.group(1)
        path = os.path.join(out, src)
        if " width=" in tag or not os.path.exists(path):
            return tag
        with Image.open(path) as im:
            return tag.replace('src="%s"' % src, 'src="%s" width="%d" height="%d"' % (src, im.width, im.height), 1)
    return re.sub(r'<img [^>]*src="(img/[^"]+)"[^>]*>', add, page)


def build(out=OUT, src=SRC, cards=CARDS, readiness_lua=os.path.join(REPO, "Readiness.lua")):
    """Write the site into out (emptied first); returns the problems problems() finds in it"""
    if os.path.isdir(out):
        shutil.rmtree(out)
    shutil.copytree(src, out, ignore=shutil.ignore_patterns("README.md", "index.html"))
    os.makedirs(os.path.join(out, "img"), exist_ok=True)
    pictures, missing = shots(cards)
    for name, im in pictures.items():
        im.save(os.path.join(out, "img", name + ".jpg"), quality=JPEG_QUALITY, optimize=True, progressive=True)
    with Image.open(LOGO) as logo:
        logo.convert("RGBA").resize((LOGO_SIZE, LOGO_SIZE), Image.LANCZOS).save(os.path.join(out, "img", "logo.png"))
    with open(os.path.join(src, "index.html"), encoding="utf-8") as f:
        page = f.read()
    page = page.replace(SCALE_MARK, scale_html(readiness(readiness_lua)))
    page = _sizes(page, out)
    with open(os.path.join(out, "index.html"), "w", encoding="utf-8") as f:
        f.write(page)
    return (["%s: no gold frame to cut the screenshot from" % n for n in missing] + spots() + unshown()
            + problems(out))


# --- Checks -------------------------------------------------------------------------------------------------------
class _Page(html.parser.HTMLParser):
    """What a visitor reads (text, alt and aria-label, not script or style), the links, the pictures and each <code>"""
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.text, self.links, self.pictures, self.code, self._skip, self._in_code = [], [], [], [], 0, False

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if tag in ("script", "style"):
            self._skip += 1
        if tag == "code":
            self._in_code = True
            self.code.append("")
        for k in ("alt", "aria-label", "data-cap"):
            if a.get(k):
                self.text.append(a[k])
        if tag == "a" and a.get("href"):
            self.links.append(a["href"])
        if tag == "img" and a.get("src"):
            self.pictures.append(a["src"])
        if a.get("data-big"):
            self.pictures.append(a["data-big"])
        if tag == "link" and a.get("rel") == "icon":
            self.pictures.append(a["href"])

    def handle_endtag(self, tag):
        if tag in ("script", "style"):
            self._skip -= 1
        if tag == "code":
            self._in_code = False

    def handle_data(self, data):
        if not self._skip and data.strip():
            self.text.append(data)
        if self._in_code:
            self.code[-1] += data


def read_page(page):
    p = _Page()
    p.feed(page)
    return " ".join(" ".join(p.text).split()), p.links, p.pictures, [c.strip() for c in p.code]


# No version anywhere (the page is never out of date): no "291-alpha", no "version 3", and no number of three or more
# digits above 100 unless a unit follows it ("400 ms"); 100 is the top score.
VERSION_WORDS = [re.compile(r"\b(?:0\.)?\d+-(?:alpha|beta)\b", re.I), re.compile(r"\bversion\s+\d", re.I),
                 re.compile(r"\bv\d+\b")]
BIG_NUMBER = re.compile(r"\b(\d{3,})\b(?!\s?(?:ms|fps|%|yd)|-)")


def versions(text):
    found = [m.group(0) for r in VERSION_WORDS for m in r.finditer(text)]
    return found + [m.group(0) for m in BIG_NUMBER.finditer(text) if int(m.group(1)) > 100]


def problems(out=OUT):
    """What's wrong with the site built in out, as sentences; [] when it is fine"""
    path = os.path.join(out, "index.html")
    if not os.path.exists(path):
        return ["index.html: not built"]
    with open(path, encoding="utf-8") as f:
        page = f.read()
    text, links, pictures, commands = read_page(page)
    cp = _cp()
    found = []
    if SCALE_MARK in page:
        found.append("index.html: the readiness phrases weren't written in")
    for v in versions(text):
        found.append("index.html: a version number on the page: %s" % v)
    with open(os.path.join(REPO, "curseforge", "page.json"), encoding="utf-8") as f:
        not_on_page = json.load(f).get("notOnPage", [])
    for word in not_on_page:
        if word.lower() in text.lower():
            found.append("index.html: %r is on the page (curseforge/page.json's notOnPage)" % word)
    for cut in cp.ellipsis(text):
        found.append("index.html: text cut short: %s" % cut)
    known = cp.commands()
    for c in commands:
        if c.startswith("/") and c not in known:
            found.append("index.html: %s is not a command AllSet has (Core.lua: %s)" % (c, ", ".join(sorted(known))))
    for c in ("/allset", "/allset help"):
        if c not in commands:
            found.append("index.html: the command %s isn't on the page" % c)
    for url, what in ((CURSEFORGE, "Get it on CurseForge"), (LATEST, "the latest release on GitHub")):
        n = links.count(url)
        if n != 1:
            found.append("index.html: the link to %s is there %d times, not once" % (what, n))
    for href in links:
        if href.startswith("#") and len(href) > 1 and ('id="%s"' % href[1:]) not in page:
            found.append("index.html: the link %s leads to no section" % href)
    for src in sorted(set(pictures)):
        if not re.match(r"https?:", src) and not os.path.exists(os.path.join(out, src)):
            found.append("index.html: the picture %s isn't in the site" % src)
    if '<link rel="canonical" href="%s">' % SITE not in page:
        found.append("index.html: no canonical link to %s" % SITE)
    if '<meta property="og:image" content="%simg/09-party.jpg">' % SITE not in page:
        found.append("index.html: the link preview's picture isn't %simg/09-party.jpg" % SITE)
    if OLD in page:
        found.append("index.html: the old address %s is on the page" % OLD)
    if not os.path.exists(os.path.join(out, "404.html")):
        found.append("404.html: missing (without it Pages answers every wrong address with the home page)")
    sent = headers(out)
    for name, value in HEADERS.items():
        if sent.get(name) != value:
            found.append("_headers: %s is %r, not %r" % (name, sent.get(name), value))
    return found


def headers(out=OUT):
    """The headers _headers gives every path (its /* block), as a dict; {} without the file"""
    path = os.path.join(out, "_headers")
    if not os.path.exists(path):
        return {}
    found, on = {}, False
    with open(path, encoding="utf-8") as f:
        for line in f:
            if not line.strip() or line.lstrip().startswith("#"):
                continue
            if not line[0].isspace():
                on = line.strip() == "/*"
            elif on and ":" in line:
                name, value = line.strip().split(":", 1)
                found[name.strip()] = value.strip()
    return found


# --- The old address --------------------------------------------------------------------------------------------
FORWARD_PAGE = """<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8">
<title>AllSet's website has moved</title>
<meta http-equiv="refresh" content="0; url={site}">
<link rel="canonical" href="{site}">
<meta name="robots" content="noindex">
<script>location.replace({site_js} + location.hash)</script>
</head><body><p>AllSet's website is now at <a href="{site}">{site}</a>.</p></body></html>
"""


def forward(out=FORWARD):
    """The pages the old github.io address keeps serving: each sends the visitor to SITE at once (GitHub Pages can't
    send a redirect), keeping a #section; 404.html catches every other old path. Returns [] (nothing to check)"""
    if os.path.isdir(out):
        shutil.rmtree(out)
    os.makedirs(out)
    page = FORWARD_PAGE.format(site=SITE, site_js=json.dumps(SITE))
    for name in ("index.html", "404.html"):
        with open(os.path.join(out, name), "w", encoding="utf-8") as f:
            f.write(page)
    return []


def live(out=OUT, url=SITE, tries=6, wait=10, fetch=None):
    """What's wrong with the published site, as sentences: it answers, sends HEADERS and serves this build's page
    (with the Web Analytics beacon Pages puts in taken out, BEACON). Pages can take a moment after a deploy, so it asks
    again a few times."""
    import time
    import urllib.request
    def get(u):
        with urllib.request.urlopen(urllib.request.Request(u, headers={"User-Agent": "allset-site-check"}), timeout=20) as r:
            return r.status, dict(r.headers), r.read().decode("utf-8", "replace")
    fetch = fetch or get
    with open(os.path.join(out, "index.html"), encoding="utf-8") as f:
        built = f.read()
    found = []
    for i in range(tries):
        try:
            status, sent, body = fetch(url)
        except Exception as e:      # noqa: BLE001 - any failure to reach it is the finding
            found = ["%s: no answer: %s" % (url, e)]
        else:
            sent = {k.lower(): v for k, v in sent.items()}
            found = ["%s: answers %s" % (url, status)] if status != 200 else []
            found += ["%s: sends %s %r, not %r" % (url, n, sent.get(n.lower()), v) for n, v in HEADERS.items()
                      if sent.get(n.lower()) != v]
            if BEACON.sub("", body).strip() != built.strip():
                found.append("%s: serves another page than this build's index.html" % url)
        if not found:
            return []
        if i < tries - 1:
            time.sleep(wait)
    return found


# --- In a browser -------------------------------------------------------------------------------------------------
PHONE = 390


def _serve(out):
    """A web server for out on a free port, in a thread; returns (server, its address)"""
    import functools
    import http.server
    import threading
    sent = headers(out)
    class Quiet(http.server.SimpleHTTPRequestHandler):
        def log_message(self, *a):
            pass

        def end_headers(self):          # as Cloudflare Pages sends them, so the page is looked at under its CSP
            for name, value in sent.items():
                self.send_header(name, value)
            super().end_headers()
    handler = functools.partial(Quiet, directory=out)
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server, "http://127.0.0.1:%d/" % server.server_address[1]


def _launch(p):
    if os.environ.get("SITE_BROWSER"):
        return p.chromium.launch(executable_path=os.environ["SITE_BROWSER"])
    try:
        return p.chromium.launch()
    except Exception:
        return p.chromium.launch(channel="chrome")      # GitHub's runners have Chrome installed


# Where a link's section must land after a click: its top inside this band of the window (the sticky section links
# are about 50 px high, html's scroll-padding-top 70 px), or in sight with the page scrolled to its end
LANDED = (-2, 120)


def browse(out=OUT):
    """What's wrong with the built page in a browser, as sentences; [] when it is fine"""
    from playwright.sync_api import sync_playwright
    server, url = _serve(out)
    found = []
    try:
        with sync_playwright() as p:
            browser = _launch(p)
            for width in (1280, PHONE):
                page = browser.new_page(viewport={"width": width, "height": 900}, reduced_motion="reduce")
                errors = []
                page.on("pageerror", lambda e: errors.append(str(e)))
                page.on("console", lambda m: errors.append(m.text) if m.type == "error" else None)
                page.goto(url)
                page.wait_for_load_state("networkidle")
                where = "%d px" % width
                wide = page.evaluate("document.documentElement.scrollWidth")
                if wide > width:
                    found.append("%s: the page is %d px wide, it scrolls sideways" % (where, wide))
                for selector, what in (("#secnav a", "section link"), ("#hero a.area", "hover area")):
                    for i in range(page.locator(selector).count()):
                        page.evaluate("window.scrollTo(0, 0)")
                        link = page.locator(selector).nth(i)
                        href = link.get_attribute("href")
                        link.click()
                        page.wait_for_timeout(50)
                        top, bottom = page.evaluate("[document.querySelector(%s).getBoundingClientRect().top, "
                                                    "scrollY + innerHeight >= document.documentElement.scrollHeight - 2]"
                                                    % json.dumps(href))
                        if not (LANDED[0] <= top <= LANDED[1] or (bottom and top < 900)):   # the last ones end the page
                            found.append("%s: the %s to %s left its section %d px from the top" % (where, what, href, top))
                shot = page.locator("[data-big]").first
                shot.scroll_into_view_if_needed()
                shot.click()
                page.wait_for_timeout(100)
                shown = page.evaluate("[document.querySelector('#lb').open, document.querySelector('#lbimg').naturalWidth]")
                if not (shown[0] and shown[1] > 0):
                    found.append("%s: a click on a screenshot doesn't show it in the lightbox: %s" % (where, shown))
                box = page.evaluate("(() => { const r = document.querySelector('#lbimg').getBoundingClientRect();"
                                    " return [r.width / innerWidth, r.height / innerHeight]; })()")
                if max(box) < 0.8:   # the picture fills most of the window on its limiting side (95% wide, 86% high)
                    found.append("%s: the lightbox picture fills only %d%% of the window's width and %d%% of its height"
                                 % (where, box[0] * 100, box[1] * 100))
                page.locator("#lbx").click()
                if page.evaluate("document.querySelector('#lb').open"):
                    found.append("%s: the lightbox's close button doesn't close it" % where)
                broken = page.evaluate("[...document.images].filter(i => i.complete && !i.naturalWidth).map(i => i.src)")
                found += ["%s: the picture %s doesn't load" % (where, b) for b in broken]
                found += ["%s: script error: %s" % (where, e) for e in errors]
                page.close()
            browser.close()
    finally:
        server.shutdown()
    return found


def main(argv=None):
    ap = argparse.ArgumentParser(description="Build and check AllSet's website")
    ap.add_argument("what", choices=["build", "check", "browse", "forward", "live"])
    ap.add_argument("--out", default=None)
    a = ap.parse_args(argv)
    out = a.out or (FORWARD if a.what == "forward" else OUT)
    found = {"build": build, "check": problems, "browse": browse, "forward": forward, "live": live}[a.what](out)
    for p in found:
        print(p)
    if not found:
        print("%s: %s, and fine." % (SITE if a.what == "live" else out,
                                     {"build": "built", "check": "checked", "browse": "looked at in a browser",
                                      "forward": "written, forwarding to " + SITE, "live": "published"}[a.what]))
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
