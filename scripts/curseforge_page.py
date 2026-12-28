"""AllSet's CurseForge page, kept in the repo (curseforge/), against the live page (Holger, 6 Dec 2026: the
deployment skill, .claude/skills/deploy/SKILL.md).

CurseForge has an API for file uploads only. Everything else on the page (summary, description, gallery,
categories, links, relations, license) is set in the authors console by hand, or by Claude in the Claude app's
browser with Holger's OK. This script decides nothing on the live page: it checks the repo copy and lists what
differs from the live page, so one approval card can show every change.

Run:  python scripts/curseforge_page.py check              the repo copy follows the rules (the tests run it too)
      python scripts/curseforge_page.py diff LIVE.json     what to change on the live page, as a Markdown list
      python scripts/curseforge_page.py ready VERSION [--live LIVE.json] [--download]
                                                           can VERSION be deployed: tag, changelog, zip, screenshots

LIVE.json is what curseforge/read_live.js returns in the authors console.
"""
import argparse
import difflib
import html
import html.parser
import io
import json
import os
import re
import struct
import subprocess
import sys
import urllib.request
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
CF = os.path.join(REPO, "curseforge")
RELEASES = "https://github.com/holgua/wow-forever-addon-allset/releases/download/%s/AllSet-%s-forever.zip"

SUMMARY_MAX = 256           # the authors console's limit (6 Dec 2026)
CARD = (1600, 900)          # gallery images
LOGO = (400, 400)           # CurseForge's avatar size
RELATION_TYPES = {"optionalDependency", "requiredDependency", "embeddedLibrary", "tool", "incompatible"}
# Each self test screen a card can show, and the files that draw it: golden pictures of that screen. A change to one since a card's madeFrom makes that card out of date; so does Media.
SHOTS = {
    "Character window": ["tests/visual/golden/character-window"],
    "Bag window": ["tests/visual/golden/party-bag-window-"],
    "Bag window, special bags": ["tests/visual/golden/party-bag-window-special"],
    "Talent window": ["tests/visual/golden/party-talent-window"],
    "Changelog window": ["tests/visual/golden/changelog"],
    "Group frames": ["tests/visual/golden/party-group-frames", "tests/visual/golden/raid-group-frames"],
    "Party panel": ["tests/visual/golden/party-panel", "tests/visual/golden/solo-party-panel"],
    "Party panel hover": ["tests/visual/golden/tooltip-durability", "tests/visual/golden/tooltip-party-header",
                          "tests/visual/golden/party-panel"],
    "Party panel, your header's hover": ["tests/visual/golden/tooltip-party-header", "tests/visual/golden/party-panel"],
    "Party panel, the folded Quests' hover": ["tests/visual/golden/tooltip-party-quest-log",
                                              "tests/visual/golden/party-panel"],
    "Party panel, a quest pointed": ["tests/visual/golden/party-panel-pointed"],
    "Dungeons tab, a boss open": ["tests/visual/golden/dungeon-panel"],
    "Boss window, a small boss": ["tests/visual/golden/dungeon-boss"],
}
# Every golden picture, and so every screen and tooltip AllSet has, is either shown by a gallery card or left off the
# page with a reason (Holger, 8 Dec 2026: a new feature gets a card or a decision not to, in its own pull request)
GOLDEN = os.path.join(REPO, "tests", "visual", "golden")
# Changes on the live page that only the console can make, and where (authors.curseforge.com, Projects, AllSet)
WHERE = {
    "name": "General: Project name", "summary": "General: Summary", "mainCategory": "General: Main category",
    "additionalCategories": "General: Additional categories", "allowComments": "General: Allow Comments",
    "unlisted": "General: Unlisted", "projectPages": "General: Enable Project Pages",
    "license": "License: License", "allowDistribution": "License: Distribution",
    "sourceUrl": "Source: Source code", "defaultRelations": "Default Relations", "description": "Description",
    "gallery": "Media",
}
BRITISH = ["colour", "levelling", "licence", "recognise", "organise", "favourite", "centre", "armour"]
# CurseForge file states that are not on the page: 5 rejected, 6 malware, 7 deleted, 8 archived (every file of
# 2 Dec 2026 is 8, and the Files tab showed none of them)
NOT_LIVE = {5, 6, 7, 8}
# What the console shows but the deployment leaves alone unless Holger says so in the thread: going public, comments
# and the name. The diff lists a difference here apart from the changes to approve.
LEAVE_ALONE = ("name", "unlisted", "allowComments")
VERSION_IN_FILE = re.compile(r"(?:^|AllSet-)((?:0\.)?\d+(?:-(?:alpha|beta))?)(?:-forever)?(?:\.zip)?$")
# The files the gallery images are made from: a change here since the last deployment means new screenshots
UI_PATHS = ["tests/visual/golden", "Media"]
VERSION = re.compile(r"^(0\.)?\d+(-(alpha|beta))?$")


# ------------------------------------------------------------------------------------------------------------------
# The repo copy
def load(cf=CF):
    """page.json, gallery.json and description.md from curseforge/"""
    with open(os.path.join(cf, "page.json"), encoding="utf-8") as f:
        page = json.load(f)
    with open(os.path.join(cf, "gallery.json"), encoding="utf-8") as f:
        gallery = json.load(f)
    with open(os.path.join(cf, "description.md"), encoding="utf-8") as f:
        description = f.read()
    return page, gallery, description


def load_coverage(cf=CF):
    """coverage.json: {golden picture's name: {"card": gallery file} or {"skip": why it isn't on the page}}"""
    with open(os.path.join(cf, "coverage.json"), encoding="utf-8") as f:
        return json.load(f)


def coverage_problems(coverage, gallery, golden=GOLDEN):
    """Golden pictures that coverage.json doesn't sort, entries for pictures that are gone, cards it names that the
    gallery doesn't have; [] when none"""
    out = []
    names = {f[:-4] for f in os.listdir(golden) if f.endswith(".png")}
    files = {g.get("file") for g in gallery if g.get("card")}
    for n in sorted(names - set(coverage)):
        out.append("coverage.json: %s.png is new: name the gallery card that shows it (\"card\") or why the page "
                   "leaves it out (\"skip\")" % n)
    for n in sorted(set(coverage) - names):
        out.append("coverage.json: %s.png is no longer a golden picture" % n)
    for n, c in sorted(coverage.items()):
        if not isinstance(c, dict) or len(c) != 1 or not (c.get("card") or c.get("skip")):
            out.append("coverage.json: %s needs one of \"card\" or \"skip\" with a value" % n)
        elif c.get("card") and c["card"] not in files:
            out.append("coverage.json: %s names %s, which is no card in gallery.json" % (n, c["card"]))
    return out


def png_size(path):
    """(width, height) of a PNG, or None for anything else"""
    with open(path, "rb") as f:
        head = f.read(24)
    if head[:8] != b"\x89PNG\r\n\x1a\n" or head[12:16] != b"IHDR":
        return None
    return struct.unpack(">II", head[16:24])


def pkgmeta_relations(text):
    """{slug: relation type} from .pkgmeta's optional-dependencies and required-dependencies lists"""
    kinds = {"optional-dependencies": "optionalDependency", "required-dependencies": "requiredDependency",
             "tools-used": "tool", "embedded-libraries": "embeddedLibrary"}
    out, kind = {}, None
    for line in text.splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        if not line.startswith((" ", "\t", "-")):
            kind = kinds.get(line.split(":")[0].strip())
            continue
        m = re.match(r"\s*-\s*(\S+)", line)
        if kind and m:
            out[m.group(1).lower()] = kind
    return out


def ellipsis(text):
    """The places that cut text short ("..." or "…"), leaving the progress marker "Checking..." alone"""
    return re.findall(r"\S*(?:\.\.\.|…)", text.replace("Checking...", ""))


def commands(core=os.path.join(REPO, "Core.lua")):
    """The slash commands AllSet has: /allset and each one in Core.lua's PR.Slash ("/allset changelog")"""
    try:
        with open(core, encoding="utf-8") as f:
            text = f.read()
    except OSError:
        return set()
    return {"/allset"} | {"/allset " + c for c in re.findall(r'cmd == "([a-z]+)"', text)}


def problems(page, gallery, description, cf=CF, pkgmeta=None):
    """Everything in the repo copy that breaks the page's rules; [] when none"""
    out = []
    s = page.get("summary", "")
    if not s.strip():
        out.append("page.json: the summary is empty")
    if len(s) > SUMMARY_MAX:
        out.append("page.json: the summary has %d characters, CurseForge takes %d" % (len(s), SUMMARY_MAX))
    for key in ("name", "slug", "mainCategory", "license"):
        if not page.get(key):
            out.append("page.json: %s is missing" % key)
    if len(page.get("additionalCategories", [])) > 4:
        out.append("page.json: more than 4 additional categories")
    for r in page.get("defaultRelations", []):
        if r.get("type") not in RELATION_TYPES:
            out.append("page.json: relation %s has type %r, not one of %s" % (r.get("slug"), r.get("type"),
                                                                            ", ".join(sorted(RELATION_TYPES))))
    for what, text in (("summary", s), ("description.md", description)):
        for e in ellipsis(text):
            out.append("%s: no ellipsis (%r)" % (what, e))
        low = text.lower()
        for word in page.get("notOnPage", []):
            if word.lower() in low:
                out.append("%s: names %r, which AllSet no longer has or the page leaves out" % (what, word))
        for word in BRITISH:
            if re.search(r"\b%s" % word, low):
                out.append("%s: %r is British spelling; the page is American English, like the game" % (what, word))
    known = commands()
    if known:
        for c in sorted(set(re.findall(r"/allset(?: [a-z]+)?", description))):
            if c not in known:
                out.append("description.md: %s is not a command AllSet has (Core.lua: %s)" % (c, ", ".join(sorted(known))))
    if not re.search(r"^## ", description, re.M):
        out.append("description.md: no section headings")
    if pkgmeta is not None:
        rel = {r.get("slug", "").lower(): r.get("type") for r in page.get("defaultRelations", [])}
        if rel != pkgmeta:
            out.append("page.json's defaultRelations %s differ from .pkgmeta's %s: every file gets .pkgmeta's, "
                       "files uploaded by hand the console's" % (sorted(rel.items()), sorted(pkgmeta.items())))
    logo = os.path.join(cf, "logo.png")
    if not os.path.exists(logo):
        out.append("logo.png is missing")
    elif png_size(logo) != LOGO:
        out.append("logo.png is %s, CurseForge wants a %d x %d PNG" % (png_size(logo), *LOGO))
    seen = set()
    for i, g in enumerate(gallery):
        name = g.get("file") or "entry %d" % (i + 1)
        if name in seen:
            out.append("gallery.json: %s is listed twice" % name)
        seen.add(name)
        if not g.get("title") or not g.get("description"):
            out.append("gallery.json: %s needs a title and a description" % name)
        for e in ellipsis(g.get("title", "") + " " + g.get("description", "")):
            out.append("gallery.json: %s: no ellipsis (%r)" % (name, e))
        card = g.get("card")
        if card:
            for key in ("kicker", "headline", "lead", "shot"):
                if not card.get(key):
                    out.append("gallery.json: %s: the card needs %s" % (name, key))
            if card.get("shot") and card["shot"] not in SHOTS:
                out.append("gallery.json: %s: shot %r is not a self test screen (%s)" % (
                    name, card["shot"], ", ".join(sorted(SHOTS))))
        path = os.path.join(cf, g.get("file", ""))
        if g.get("file") and os.path.exists(path):
            if png_size(path) != CARD:
                out.append("gallery.json: %s is %s, gallery images are %d x %d PNGs" % (name, png_size(path), *CARD))
            if card and not VERSION.match(str(g.get("madeFrom", ""))):
                out.append("gallery.json: %s: madeFrom must name the version its screenshot was taken on" % name)
        elif not card:
            out.append("gallery.json: %s doesn't exist and has no card to make it from" % name)
        for key in ("madeFrom", "liveFrom"):
            if key in g and not VERSION.match(str(g[key])):
                out.append("gallery.json: %s: %s %r is not a version" % (name, key, g[key]))
    if sum(1 for g in gallery if g.get("featured")) > 1:
        out.append("gallery.json: only one image can be featured")
    return out


# ------------------------------------------------------------------------------------------------------------------
# Description: the repo's Markdown against the live HTML, as the words a reader sees
def _md_inline(t):
    """One block's Markdown as the words a reader sees"""
    t = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", t)
    t = re.sub(r"<(https?://[^>]+)>", r"\1", t)
    parts = t.split("`")
    for i in range(0, len(parts), 2):     # outside code spans only
        x = parts[i].replace("**", "").replace("__", "")
        x = re.sub(r"(?<![\w*])[*_]([^*_\s][^*_]*)[*_](?![\w*])", r"\1", x)
        parts[i] = re.sub(r"\\(.)", r"\1", x)
    return " ".join("".join(parts).split())


def md_blocks(md):
    """Markdown as the blocks of text a reader sees: one per paragraph (its lines joined), heading, list item, quote
    and table row"""
    out, para = [], []

    def end():
        if para:
            out.append(_md_inline(" ".join(para)))
            para.clear()
    for line in md.splitlines():
        t = line.strip()
        if not t or t.startswith("!["):
            end()
            continue
        if re.match(r"^\|?\s*:?-{3,}", t):
            end()
            continue
        if t.startswith("|"):
            end()
            out.append(_md_inline(" ".join(c.strip() for c in t.strip("|").split("|"))))
            continue
        block = re.match(r"^(#{1,6}\s+|(?:[-*+]|\d+\.)\s+|>\s?)", t)
        if block:
            end()
            para.append(t[block.end():])
            if block.group(1).startswith("#"):
                end()
            continue
        para.append(t)
    end()
    return [b for b in out if b]


class _Text(html.parser.HTMLParser):
    BLOCK = {"p", "h1", "h2", "h3", "h4", "h5", "h6", "li", "tr", "br", "div", "blockquote"}

    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.parts, self.cur = [], []

    def flush(self):
        t = " ".join("".join(self.cur).split())
        if t:
            self.parts.append(t)
        self.cur = []

    def handle_starttag(self, tag, attrs):
        if tag in self.BLOCK:
            self.flush()
        elif tag in ("td", "th"):
            self.cur.append(" ")

    def handle_endtag(self, tag):
        if tag in self.BLOCK:
            self.flush()

    def handle_data(self, data):
        self.cur.append(data)


def html_blocks(text):
    p = _Text()
    p.feed(text or "")
    p.close()
    p.flush()
    return p.parts


def md_links(md):
    return sorted(set(re.findall(r"\]\((https?://[^)\s]+)\)", md)))


def html_links(text):
    return sorted(set(html.unescape(u) for u in re.findall(r'href="(https?://[^"]+)"', text or "")))


# ------------------------------------------------------------------------------------------------------------------
# The repo copy against the live page
def _norm_rel(rels):
    return sorted((str(r.get("slug") or r.get("name") or "").lower(), r.get("type") or "") for r in rels or [])


def diff(page, gallery, description, live, cf=CF):
    """Every difference between the repo copy and the live page: [{field, where, live, repo, note?}]"""
    out = []

    def add(field, live_v, repo_v, note=None):
        d = {"field": field, "where": WHERE.get(field, field), "live": live_v, "repo": repo_v}
        if note:
            d["note"] = note
        out.append(d)

    for key in ("name", "summary", "mainCategory", "license", "allowDistribution", "allowComments", "unlisted",
                "projectPages", "sourceUrl"):
        if key in page and page[key] != live.get(key):
            add(key, live.get(key), page[key], "left alone" if key in LEAVE_ALONE else None)
    if sorted(page.get("additionalCategories", [])) != sorted(live.get("additionalCategories", [])):
        add("additionalCategories", sorted(live.get("additionalCategories", [])),
            sorted(page.get("additionalCategories", [])))
    unknown = [r for r in live.get("defaultRelations") or [] if not r.get("slug") or not r.get("type")]
    if unknown:
        add("defaultRelations", unknown, None, "the console answered relations read_live.js can't read: stop and "
            "update read_live.js")
    elif _norm_rel(page.get("defaultRelations")) != _norm_rel(live.get("defaultRelations")):
        add("defaultRelations", _norm_rel(live.get("defaultRelations")), _norm_rel(page.get("defaultRelations")))
    want, have = md_blocks(description), html_blocks(live.get("descriptionHtml"))
    if want != have or md_links(description) != html_links(live.get("descriptionHtml")):
        lines = [l for l in difflib.unified_diff(have, want, "live", "repo", lineterm="", n=0)
                 if not l.startswith(("---", "+++", "@@"))]
        lines += ["- link %s" % u for u in html_links(live.get("descriptionHtml")) if u not in md_links(description)]
        lines += ["+ link %s" % u for u in md_links(description) if u not in html_links(live.get("descriptionHtml"))]
        add("description", None, None, "\n".join(lines))
    live_gallery = live.get("gallery", [])
    by_id = {g.get("id"): g for g in live_gallery}
    matched, order = set(), []
    for g in gallery:
        lg = by_id.get(g.get("liveId")) or next((x for x in live_gallery if x.get("title") == g.get("title")), None)
        if not lg:
            made = os.path.exists(os.path.join(cf, g["file"]))
            add("gallery", None, g["file"], "upload %s: %r, %r%s" % (
                g["file"], g.get("title"), g.get("description"),
                "" if made else " (not made yet: needs the %s screenshot)" % (g.get("card") or {}).get("shot")))
            continue
        matched.add(lg.get("id"))
        order.append((lg.get("id"), g["file"]))
        if g.get("card") and g.get("madeFrom") and g.get("liveFrom") != g.get("madeFrom") \
                and os.path.exists(os.path.join(cf, g["file"])):
            add("gallery", g.get("liveFrom"), g.get("madeFrom"), "replace %s: the page shows the one made on %s, the "
                "repo's is made on %s (upload the new one, then delete id %s)" % (
                    g["file"], g.get("liveFrom") or "an unknown version", g["madeFrom"], lg.get("id")))
        for k in ("title", "description"):
            if lg.get(k) != g.get(k):
                add("gallery", lg.get(k), g.get(k), "%s of %s" % (k, g["file"]))
        if bool(lg.get("featured")) != bool(g.get("featured")):
            add("gallery", lg.get("featured"), bool(g.get("featured")), "featured: %s" % g["file"])
    for lg in live_gallery:
        if lg.get("id") not in matched:
            add("gallery", lg.get("title"), None, "on the page but not in gallery.json: %s (%s)" % (
                lg.get("title"), lg.get("url")))
    # read_live.js lists the gallery in the page's order (displayIndex); a new upload goes last
    live_order = [lg.get("id") for lg in live_gallery if lg.get("id") in matched]
    if live_order != [i for i, _ in order]:
        files = dict(order)
        add("gallery", [files[i] for i in live_order], [f for _, f in order], "order: on the page %s; in gallery.json "
            "%s (Media, Reorder gallery; the page takes a minute to show it)" % (
                ", ".join(files[i] for i in live_order), ", ".join(f for _, f in order)))
    return out


def diff_markdown(changes):
    """The changes to approve as a Markdown list, one line each (the description's lines under it), then apart from
    them the differences left alone (LEAVE_ALONE), which are never part of an approval"""
    todo = [c for c in changes if c.get("note") != "left alone"]
    alone = [c for c in changes if c.get("note") == "left alone"]
    lines = [] if todo else ["The live page matches the repo."]
    for c in todo:
        if c["field"] == "description":
            lines.append("- **%s**: the text differs:" % c["where"])
            lines += ["    %s" % l for l in c["note"].splitlines()]
        elif c["field"] == "gallery":
            lines.append("- **%s**: %s%s" % (c["where"], c["note"],
                         "" if c["live"] is None or c["repo"] is None else ": %r to %r" % (c["live"], c["repo"])))
        else:
            lines.append("- **%s**: %s to %s%s" % (c["where"], json.dumps(c["live"]), json.dumps(c["repo"]),
                                                  " (%s)" % c["note"] if c.get("note") else ""))
    if alone:
        lines.append("")
        lines += ["Left alone (only when Holger says): %s is %s here, %s in page.json" % (
            c["where"], json.dumps(c["live"]), json.dumps(c["repo"])) for c in alone]
    return "\n".join(lines)


# ------------------------------------------------------------------------------------------------------------------
# Can a version be deployed
def file_version(f):
    """The version of a file in the console's list ("0.5-alpha-forever", "AllSet-157-beta-forever.zip"), or None"""
    for name in (f.get("displayName"), f.get("fileName")):
        m = VERSION_IN_FILE.search(name or "")
        if m:
            return m.group(1)
    return None


def live_versions(live):
    """Every version on CurseForge that is on the page (not rejected, deleted or archived), newest first"""
    return [v for v in (file_version(f) for f in live.get("files", []) if f.get("status") not in NOT_LIVE) if v]


def deployed_version(live):
    """The newest version on CurseForge, or None"""
    v = live_versions(live)
    return v[0] if v else None


def live_check(text):
    """live.json as read_live.js wrote it ({"payload", "sha256"}): the payload, or raises ValueError when the file
    isn't what the browser returned (a character lost or changed on the way)"""
    import hashlib
    d = json.loads(text)
    if not isinstance(d, dict) or "payload" not in d or "sha256" not in d:
        raise ValueError("not what read_live.js returns: no payload and sha256")
    body = json.dumps(d["payload"], ensure_ascii=False, separators=(",", ":"))
    if hashlib.sha256(body.encode("utf-8")).hexdigest() != d["sha256"]:
        raise ValueError("the payload's sha256 doesn't match: read the live page again and save it unchanged")
    return d["payload"]


def game_version(toc_text):
    """The WoW Forever client an interface number stands for (## Interface: 16001 is 1.60.1), or None"""
    m = re.search(r"^## Interface:\s*(\d+)", toc_text, re.M)
    if not m:
        return None
    n = int(m.group(1))
    return "%d.%d.%d" % (n // 10000, n // 100 % 100, n % 100)


def git(*args):
    r = subprocess.run(["git", "-C", REPO] + list(args), capture_output=True, text=True)
    return r.stdout if r.returncode == 0 else None


def changed_ui(since, until, shot=None):
    """The files under UI_PATHS that changed from one version to the other, only those that draw shot (SHOTS) and Media
    when it is given, or None when either version is unknown"""
    if not since or git("rev-parse", "--verify", "-q", since + "^{commit}") is None:
        return None
    out = git("diff", "--name-only", since, until, "--", *UI_PATHS)
    if out is None:
        return None
    keep = ["Media/"] + SHOTS.get(shot, []) if shot else UI_PATHS
    return [l for l in out.splitlines() if l and any(l.startswith(k) for k in keep)]


def stale_media(gallery, version, changed=None, cf=CF):
    """[(file, why)] for each gallery card that doesn't show version's UI: not made yet, made on an unknown version, or
    made on a version whose screen (SHOTS) or Media changed since. The hero, which has no card, is drawn and never
    stale. changed(since, until, shot) stands for changed_ui in the tests."""
    changed = changed or changed_ui
    out = []
    for g in gallery:
        if not g.get("card"):
            continue
        if not os.path.exists(os.path.join(cf, g["file"])):
            out.append((g["file"], "not made yet"))
            continue
        made = g.get("madeFrom")
        ui = changed(made, version, g["card"].get("shot")) if made else None
        if ui is None:
            out.append((g["file"], "made on %s: can't tell whether its screen changed since" % (
                made or "an unknown version")))
        elif ui:
            out.append((g["file"], "made on %s, and its screen changed since (%d files, such as %s)" % (
                made, len(ui), ui[0])))
    return out


def zip_problems(data, version):
    """What is wrong with a release zip's bytes: it must hold AllSet/AllSet.toc saying ## Version: <version>"""
    try:
        z = zipfile.ZipFile(io.BytesIO(data))
    except zipfile.BadZipFile:
        return ["the download is not a zip"]
    if "AllSet/AllSet.toc" not in z.namelist():
        return ["the zip has no AllSet/AllSet.toc"]
    toc = z.read("AllSet/AllSet.toc").decode("utf-8", "replace").replace("\r", "")
    if "## Version: %s\n" % version not in toc + "\n":
        return ["the zip's AllSet.toc doesn't say ## Version: %s" % version]
    return []


def ready(version, live=None, download=False, fetch=None, gallery=None, changed=None):
    """(problems, notes) for deploying version: problems stop the deployment, notes go on the approval card"""
    problems_, notes = [], []
    if not re.match(r"^(0\.)?\d+(-alpha)?$", version):   # no betas since 8 Dec 2026 (Holger)
        return ["%s is not a version such as 125-alpha or 150" % version], notes
    if git("rev-parse", "--verify", "-q", "refs/tags/%s^{commit}" % version) is None:
        problems_.append("there is no tag %s (git fetch --tags)" % version)
    try:
        with open(os.path.join(REPO, "CHANGELOG.md"), encoding="utf-8") as f:
            if not re.search(r"^## %s$" % re.escape(version), f.read(), re.M):
                problems_.append("CHANGELOG.md has no heading ## %s" % version)
    except OSError:
        problems_.append("CHANGELOG.md is missing")
    label = "alpha" if version.endswith("-alpha") else "release"
    notes.append("CurseForge file type: %s" % label)
    if download:
        url = RELEASES % (version, version)
        try:
            data = (fetch or (lambda u: urllib.request.urlopen(u, timeout=60).read()))(url)
            problems_ += ["%s: %s" % (url, p) for p in zip_problems(data, version)]
        except Exception as e:  # noqa: BLE001 - any failure to download stops the deployment
            problems_.append("%s doesn't download yet (%s): the release run may still be uploading it" % (url, e))
    rel = git("show", "refs/tags/%s:.pkgmeta" % version)
    if rel is not None:
        missing = sorted(set(pkgmeta_relations(open(os.path.join(REPO, ".pkgmeta"), encoding="utf-8").read()))
                         - set(pkgmeta_relations(rel)))
        if missing:
            notes.append("Relations: %s's .pkgmeta doesn't send %s; set them on the file's page after the upload" % (
                version, ", ".join(missing)))
    toc = git("show", "refs/tags/%s:AllSet.toc" % version)
    if toc:
        notes.append("Game version expected on the file: WoW Forever %s" % game_version(toc))
    if live is not None:
        last = deployed_version(live)
        notes.append("On CurseForge now: %s" % (last or "no file"))
        if version in live_versions(live):
            notes.append("Already uploaded: %s is on CurseForge, so only the page changes are left (never upload it "
                         "again)" % version)
    stale = stale_media(gallery if gallery is not None else load()[1], version, changed)
    for f, why in stale:
        notes.append("Media: %s is out of date: %s; make it again from the self test on %s" % (f, why, version))
    if not stale:
        notes.append("Media: every gallery card shows %s's UI" % version)
    return problems_, notes


# ------------------------------------------------------------------------------------------------------------------
# The deploy skill's start (Holger, 8 Dec 2026: everything only he can do is checked right after his message and asked
# for in one message, then the run is unattended). The version, the merge rule and the upload key are checked here.
MERGE_RULE = "Bash(gh api -X PUT repos/holgua/wow-forever-addon-allset/pulls/*/merge*)"
KEY_STEP = "Check the version and the token"            # curseforge.yml's first step
KEY_MISSING = "The CF_API_KEY repository secret is missing"
RUNS_API = "repos/holgua/wow-forever-addon-allset/actions"


def _version_module():
    import importlib.util
    spec = importlib.util.spec_from_file_location("version", os.path.join(HERE, "version.py"))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def start_version(tags, number, stage):
    """(played, target, problem) for Holger's "deploy <number> as <stage>": played is the alpha he played, target what
    the run releases (the alpha itself, or <number> promoted from it). problem is a line for Holger, None when the run
    can go on. A target that is tagged already (an earlier run promoted it) is no problem: the run skips the promotion.
    A newer version out is no problem either (Holger, 12 Dec 2026: any alpha can go to stable)."""
    v = _version_module()
    tags = [t for t in tags if v.parse(t)]
    p = v.parse(str(number))
    if not p or stage not in v.STAGES:
        return None, None, "Which version and stage? Such as \"deploy 229 as stable\"."
    played = v.name(p[0], "alpha")
    target = played if stage == "alpha" else v.name(p[0], "stable")
    if played not in tags:
        return played, target, "There is no version %s." % played
    return played, target, None


def merge_rule_problem(settings_text):
    """None when .claude/settings.json (its text on main, None if missing) allows the merge call without a prompt"""
    if settings_text is None:
        return ".claude/settings.json isn't on main, so auto mode may stop each merge"
    try:
        allow = ((json.loads(settings_text).get("permissions") or {}).get("allow")) or []
    except (ValueError, AttributeError):
        return ".claude/settings.json on main isn't JSON"
    return None if MERGE_RULE in allow else ".claude/settings.json on main doesn't allow %s" % MERGE_RULE


def upload_key(runs):
    """(ok, line) from the Upload to CurseForge runs, newest first: each {"id", "step": the conclusion of its first
    step (KEY_STEP) or None, "log": that job's log when the step failed}. The proxy can't list secrets, so the runs
    say it: a run past that step had the key; one that failed there on KEY_MISSING didn't (a failure on the version
    says nothing about the key); no run that tells means no run ever failed on it."""
    for r in runs:
        if r.get("step") == "success":
            return True, "Upload key: run %s got past the CF_API_KEY step." % r.get("id")
        if r.get("step") == "failure" and KEY_MISSING in (r.get("log") or ""):
            return False, ("Upload key: run %s says the CF_API_KEY repository secret is missing (repository Settings, "
                           "Secrets and variables, Actions, CF_API_KEY, a token from your CurseForge author account)."
                           % r.get("id"))
    return True, "Upload key: no upload run ever failed on it."


def _gh(path, raw=False):
    r = subprocess.run(["gh", "api", path], capture_output=True, text=True)
    if r.returncode != 0:
        raise RuntimeError("gh api %s: %s" % (path, (r.stderr or r.stdout).strip()))
    return r.stdout if raw else json.loads(r.stdout)


def upload_runs(api=_gh, limit=10):
    """The last finished Upload to CurseForge runs, newest first, in the shape upload_key reads"""
    runs = api(RUNS_API + "/workflows/curseforge.yml/runs?status=completed&per_page=%d" % limit)["workflow_runs"]
    out = []
    for run in runs:
        entry = {"id": run["id"], "step": None, "log": None}
        for job in api(RUNS_API + "/runs/%d/jobs" % run["id"])["jobs"]:
            step = next((s for s in job.get("steps") or [] if s.get("name") == KEY_STEP), None)
            if step:
                entry["step"] = step.get("conclusion")
                if entry["step"] == "failure":
                    entry["log"] = api(RUNS_API + "/jobs/%d/logs" % job["id"], raw=True)
        out.append(entry)
    return out


def preflight(number, stage, tags, settings_text, runs):
    """The start's lines, and whether anything is missing: the version, the merge rule, the upload key"""
    lines, missing = [], False
    played, target, problem = start_version(tags, number, stage)
    if problem:
        lines.append("Version: " + problem)
        missing = True
    else:
        lines.append("Version: %s played, %s to release%s." % (
            played, target, " (tagged already: no promotion)" if target != played and target in tags else ""))
    rule = merge_rule_problem(settings_text)
    lines.append("Merging: " + (rule or "the repo's merge rule is on main."))
    missing = missing or bool(rule)
    ok, line = upload_key(runs)
    lines.append(line)
    return lines, missing or not ok


# ------------------------------------------------------------------------------------------------------------------
def main(argv=None):
    ap = argparse.ArgumentParser(description="AllSet's CurseForge page: the repo copy against the live page")
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("check")
    d = sub.add_parser("diff")
    d.add_argument("live")
    d.add_argument("--json", action="store_true")
    r = sub.add_parser("ready")
    r.add_argument("version")
    r.add_argument("--live")
    r.add_argument("--download", action="store_true")
    f = sub.add_parser("preflight", help="the deploy skill's start: version, merge rule, upload key")
    f.add_argument("number")
    f.add_argument("stage")
    a = ap.parse_args(argv)
    if a.cmd == "preflight":
        tags = (git("tag", "-l") or "").split()
        try:
            runs = upload_runs()
        except (RuntimeError, ValueError, KeyError) as e:
            print("Upload key: can't read the upload runs (%s)." % e)
            return 2
        lines, missing = preflight(a.number, a.stage, tags, git("show", "origin/main:.claude/settings.json"), runs)
        print("\n".join(lines))
        return 1 if missing else 0
    if a.cmd == "check":
        page, gallery, description = load()
        with open(os.path.join(REPO, ".pkgmeta"), encoding="utf-8") as f:
            p = problems(page, gallery, description, pkgmeta=pkgmeta_relations(f.read()))
        p += coverage_problems(load_coverage(), gallery)
        print("\n".join(p) if p else "curseforge/ is fine.")
        return 1 if p else 0
    live = None
    if getattr(a, "live", None):
        with open(a.live, encoding="utf-8") as f:
            try:
                live = live_check(f.read())
            except ValueError as e:
                print("%s: %s" % (a.live, e))
                return 2
    if a.cmd == "diff":
        changes = diff(*load(), live)
        print(json.dumps(changes, indent=2) if a.json else diff_markdown(changes))
        return 0
    p, notes = ready(a.version, live, a.download)
    for n in notes:
        print(n)
    for x in p:
        print("Not ready: " + x)
    if not p:
        print("%s can be deployed." % a.version)
    return 1 if p else 0


if __name__ == "__main__":
    sys.exit(main())
