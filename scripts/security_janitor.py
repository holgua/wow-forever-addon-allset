"""The security janitor's eyes (Holger, 23 Dec 2026; .claude/skills/security-janitor/SKILL.md): reads every public place
of AllSet and says what is new in it that looks like a secret, personal data or a security problem. It prints where and
what kind, never the match itself. It judges and changes nothing; the skill does.

Run:  python scripts/security_janitor.py tools                      installs the pinned scanners (gitleaks, zizmor)
      python scripts/security_janitor.py selftest                   planted fakes: each found, none printed
      python scripts/security_janitor.py collect <state> <out>      reads the public places into the folder <out>
      python scripts/security_janitor.py scan <state> <out>         new findings, open ones, gone ones, tonight's subject
      python scripts/security_janitor.py mark <state> <out> [--subject NAME] [--accept ID WHY ...] [--fixed ID ...]
                                                                    the run is over: remember what was read and found

<state> is the janitor's private folder in the project files, never this repository: state.json (written by mark),
accepted.json ({finding ID: why}) and private-words.txt (one a line, "#" comments). A finding's ID is a hash of its
kind, its match and the area it is in, so an accepted name in the history is new again on the website.

tests/areas/repo_checks.py runs the same patterns on every pull request (privacy_findings, character_findings).
"""
import argparse
import concurrent.futures
import datetime
import fnmatch
import hashlib
import io
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.request
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "scripts"))
import zip_names  # noqa: E402

GITLEAKS = "v8.30.1"        # compared with betterleaks v1.10.1 on 23 Dec 2026: that one missed a planted AWS key
ZIZMOR = "1.33.1"
REPO = "holgua/wow-forever-addon-allset"
SITE = "https://allset-forever.pages.dev/"
CURSEFORGE = "https://www.curseforge.com/api/v1/mods/1846214/"
FORUM = "https://eu.forums.blizzard.com/en/wow/t/651663"
UA = {"User-Agent": "Mozilla/5.0 (compatible; security-check/1.0)", "Accept": "*/*"}
MAX_RUNS = 400              # workflow logs read a night; more are named, never silently skipped
MAX_BYTES = 80 << 20        # nothing public of AllSet's is bigger, so a bigger answer is not read

# ----------------------------------------------------------------------------------------------------------------------
# What counts as a finding in a text
# ----------------------------------------------------------------------------------------------------------------------
# An email address, a local user folder (C:\Users\<name>, /Users/<name>, /home/<name>), a token or private key.
# Placeholders such as <name>, %USERNAME% and $USER, and GitHub's noreply addresses, are not findings.
PATTERNS = [
    ("email address", re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}")),
    ("local user folder", re.compile(r"(?:[A-Za-z]:\\+Users\\+|/Users/|/home/)([A-Za-z0-9._-]+)")),
    ("token or key", re.compile("|".join([
        "gh" + r"[pousr]_[A-Za-z0-9]{30,}", "github" + r"_pat_[A-Za-z0-9_]{30,}", "AK" + r"IA[0-9A-Z]{16}",
        "xox" + r"[abprs]-[A-Za-z0-9-]{10,}", "sk-" + r"ant-[A-Za-z0-9_-]{20,}", r"\$2a\$10\$[./A-Za-z0-9]{53}",
        "-----BEGIN " + r"[A-Z ]*PRIVATE KEY-----"]))),
]
OK_EMAIL = re.compile(r"@users\.noreply\.github\.com$|^noreply@(anthropic|github)\.com$")
OK_USER = {"user", "runner", "you", "name", "username", "me"}   # placeholders, the CI runner, Claude's sandbox

# Character names in the tests: made up, the game's own words (spells, labels), or a real one its player agreed to. A new
# name goes on this list once you know it is not a real player's character.
MADE_UP_NAMES = {
    "Arin Lightbringer", "Borin Stonehand", "Cira Moonwhisper", "Dax Ironfoot", "Eli Dawnshade", "Fen Ashgrove",
    "Fen Ashwood", "Gus Mudfoot", "Hal Greaves", "Hela Swiftarrow", "Lead Without", "Mana Muffin", "New Joiner",
    "Solo Person", "Solo Wanderer", "Bare Slots", "Lia Brightforge", "Nyra Quickstep",
    "Pip Ashwick", "Rook Blackbriar", "Wren Duskmantle", "Hana Swiftwind",
    "Arcane Intellect", "Devotion Aura", "Entangling Roots", "Frost Nova", "Healing Touch", "Heroic Strike",
    "Ice Barrier", "Righteous Fury", "Turn Undead", "Elan Fernsap", "Mara Lowhill",
}
# Real characters allowed to stay public (Holger, 6 Dec 2026: Thorlas Verringtan is his, from the self test's probes)
MADE_UP_NAMES |= {"Thorlas Verringtan"}
REAL_IDS_OK = {"Player-6937-01F0ADB8"}      # Thorlas Verringtan's
CHARACTER = re.compile(r"^Character/([^/=]+?)(?: = |/)", re.M)
# The game's IDs are "Player-<realm>-<8 hex digits>"; real realms have four digits, the made-up ones are below 100 or 1234
PLAYER_ID = re.compile(r"Player-(\d{3,})-([0-9A-Fa-f]{8})\b")


def privacy_findings(path, text):
    """[(path, line number, kind, match)] for personal data and secrets in one file's text"""
    found = []
    parts = path.replace("\\", "/").split("/")
    if "WTF" in parts or "SavedVariables" in parts:
        found.append((path, 0, "saved variables file", path))
    for n, line in enumerate(text.splitlines(), 1):
        for kind, pattern in PATTERNS:
            for m in pattern.finditer(line):
                if kind == "email address" and OK_EMAIL.search(m.group(0)):
                    continue
                if kind == "local user folder" and m.group(1).lower() in OK_USER:
                    continue
                found.append((path, n, kind, m.group(0)))
    return found


def character_findings(text):
    """Characters (names, player IDs) in one file's text that are neither made up nor allowed"""
    names = {n for n in CHARACTER.findall(text) if n not in MADE_UP_NAMES}
    ids = {m.group(0) for m in PLAYER_ID.finditer(text) if m.group(1) != "1234" and m.group(0) not in REAL_IDS_OK}
    return sorted(names | ids)


def picture_data(data):
    """What a picture says besides its pixels (camera, place, author, comments): the names of the parts that say it"""
    if data[:8] == b"\x89PNG\r\n\x1a\n":
        found, at = [], 8
        while at + 8 <= len(data):
            size, kind = int.from_bytes(data[at:at + 4], "big"), data[at + 4:at + 8]
            if kind in (b"tEXt", b"iTXt", b"zTXt", b"eXIf"):
                found.append(kind.decode())
            at += 12 + size
        return found
    if data[:2] == b"\xff\xd8":
        found, at = [], 2
        while at + 4 <= len(data) and data[at] == 0xFF and data[at + 1] != 0xDA:
            kind, size = data[at + 1], int.from_bytes(data[at + 2:at + 4], "big")
            if kind in (0xE1, 0xED, 0xFE):                  # Exif or XMP, IPTC, a comment
                found.append({0xE1: "Exif", 0xED: "IPTC", 0xFE: "comment"}[kind])
            at += 2 + size
        return found
    return []


def words_pattern(words):
    """One pattern for the private words, whole words only, in any case; None without any"""
    words = sorted({w.strip() for w in words if w.strip() and not w.startswith("#")}, key=len, reverse=True)
    return re.compile(r"(?<!\w)(?:%s)(?!\w)" % "|".join(re.escape(w) for w in words), re.I) if words else None


class Findings:
    """Findings by ID, each with its first places; the match is only ever kept as part of the ID's hash"""

    def __init__(self):
        self.by_id = {}

    def add(self, area, place, kind, match):
        fid = hashlib.sha256("\0".join((area, kind, match.lower())).encode()).hexdigest()[:12]
        f = self.by_id.setdefault(fid, {"area": area, "kind": kind, "places": [], "count": 0})
        f["count"] += 1
        if place not in f["places"] and len(f["places"]) < 3:
            f["places"].append(place)

    def text(self, area, name, text, words, place=None):
        """Every pattern on one text; place(line number) names a line (name:line by default)"""
        place = place or (lambda n: "%s:%d" % (name, n))
        for _, n, kind, match in privacy_findings(name, text):
            self.add(area, place(n), kind, match)
        for match in character_findings(text):
            self.add(area, place(text.count("\n", 0, text.find(match)) + 1), "character", match)
        if words:
            for m in words.finditer(text):
                self.add(area, place(text.count("\n", 0, m.start()) + 1), "private word", m.group(0))


# ----------------------------------------------------------------------------------------------------------------------
# The scanners others write
# ----------------------------------------------------------------------------------------------------------------------
def tool(name):
    """The scanner's path; a missing or other version stops the run: a night without it would look clean"""
    path = shutil.which(name) or os.path.expanduser("~/go/bin/" + name)
    want = {"gitleaks": GITLEAKS, "zizmor": ZIZMOR}[name]
    cmd = ["go", "version", "-m", path] if name == "gitleaks" else [path, "--version"]
    try:
        out = subprocess.run(cmd, capture_output=True, text=True).stdout
    except OSError:
        out = ""
    if want not in out.split():
        sys.exit("%s %s isn't installed: python scripts/security_janitor.py tools" % (name, want))
    return path


def gitleaks(found, area, args, strip=""):
    with tempfile.TemporaryDirectory() as tmp:
        report = os.path.join(tmp, "r.json")
        run = subprocess.run([tool("gitleaks")] + args + ["--no-banner", "-l", "error", "-f", "json", "-r", report],
                             capture_output=True, text=True)
        if run.returncode not in (0, 1) or not os.path.exists(report):
            raise RuntimeError("gitleaks failed on " + area)
        with open(report, encoding="utf-8") as fh:
            for x in json.load(fh) or []:
                name = os.path.relpath(x["File"], strip) if strip else x["File"]
                commit = x.get("Commit", "")[:8]
                found.add(area, "%s%s:%d" % (commit + " " if commit else "", name, x["StartLine"]),
                          "secret (%s)" % x["RuleID"], x["Secret"])


def zizmor(found, folder):
    run = subprocess.run([tool("zizmor"), "--offline", "--no-exit-codes", "--format", "json", folder],
                         capture_output=True, text=True)
    if run.returncode:
        raise RuntimeError("zizmor failed")
    for x in json.loads(run.stdout):
        spot = next((s for s in x["locations"] if s["symbolic"].get("kind") == "Primary"), x["locations"][0])
        name = os.path.basename(spot["symbolic"]["key"]["Local"]["verbatim_path"])
        line = spot["concrete"]["location"]["start_point"]["row"] + 1
        found.add("workflows", "%s:%d" % (name, line), "workflow (%s)" % x["ident"],
                  name + spot["concrete"]["feature"])


# ----------------------------------------------------------------------------------------------------------------------
# The public places
# ----------------------------------------------------------------------------------------------------------------------
def git(*args):
    return subprocess.run(["git", "-C", ROOT] + list(args), capture_output=True, check=True).stdout


def gh(path, raw=False):
    run = subprocess.run(["gh", "api", path], capture_output=True, timeout=120)
    if run.returncode:
        raise RuntimeError(run.stderr.decode("utf-8", "replace").strip()[:200])
    return run.stdout if raw else json.loads(run.stdout)


def pages(path, most=20):
    out, sep = [], "&" if "?" in path else "?"
    for page in range(1, most + 1):
        got = gh("%s%sper_page=100&page=%d" % (path, sep, page))
        out += got
        if len(got) < 100:
            break
    return out


def web(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=30) as r:
        data = r.read(MAX_BYTES + 1)
    if len(data) > MAX_BYTES:
        raise RuntimeError("bigger than %d MB" % (MAX_BYTES >> 20))
    return data


def save(out, name, data):
    """A file under out; its name can't leave out, whatever a stranger called it"""
    parts = [re.sub(r"[^\w.@+-]", "_", p) for p in name.split("/") if p not in ("", ".", "..")]
    path = os.path.join(out, *parts)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as fh:
        fh.write(data if isinstance(data, bytes) else data.encode("utf-8"))


def unzip(out, name, data):
    """A zip's files under out/name, up to MAX_BYTES of them"""
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        if sum(i.file_size for i in z.infolist()) > MAX_BYTES:
            raise RuntimeError("%s unpacks to more than %d MB" % (name, MAX_BYTES >> 20))
        for i in z.infolist():
            if not i.is_dir():
                save(out, name + "/" + i.filename, z.read(i))


def in_parallel(jobs):
    """[(name, function)] run several at once: {name: result}, {name: error}"""
    done, failed = {}, {}
    with concurrent.futures.ThreadPoolExecutor(8) as pool:
        running = {pool.submit(fn): name for name, fn in jobs}
        for f in concurrent.futures.as_completed(running):
            try:
                done[running[f]] = f.result()
            except Exception as e:      # noqa: BLE001 - whatever stopped it, the place wasn't read, and the run says so
                failed[running[f]] = str(e)[:200] or type(e).__name__
    return done, failed


def collect_git(state, out):
    """Every commit of every branch and pull request GitHub still serves; what changed since the last run as text"""
    refs = ["+refs/heads/*:refs/remotes/origin/*", "+refs/pull/*/head:refs/remotes/pull/*"]
    shallow = git("rev-parse", "--is-shallow-repository").strip() == b"true"
    git("fetch", "-q", "--tags", *(["--unshallow"] if shallow else []), "origin", *refs)
    known = set(git("rev-list", "--all").decode().split())
    old = [t for t in state.get("tips", []) if t in known]
    new = ["--all", "--not"] + old if old else ["--all"]
    save(out, "history/changes.txt", git("log", "-p", "-U0", "--no-color", "--no-ext-diff", "--no-textconv", *new))
    save(out, "history/authors.txt", git("log", "--format=%h %an <%ae>%n%h %cn <%ce>", *new))
    return sorted(set(git("for-each-ref", "--format=%(objectname)", "refs/remotes", "refs/tags").decode().split()))


def collect_github(state, out):
    since = state.get("since")
    now = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    q = "&since=" + since if since else ""
    for name, path in (("issues", "issues?state=all"), ("comments", "issues/comments?sort=updated"),
                       ("review-comments", "pulls/comments?sort=updated")):
        for x in pages("repos/%s/%s%s" % (REPO, path, q)):
            save(out, "github/%s/%s.txt" % (name, x.get("number") or x["id"]),
                 "%s\n%s\n%s\n" % (x["user"]["login"], x.get("title") or "", x.get("body") or ""))
    about = gh("repos/" + REPO)
    save(out, "github/about.txt", json.dumps({k: about.get(k) for k in ("description", "homepage", "topics")}))
    return now


def collect_alerts(out):
    alerts = [a["html_url"] for a in gh("repos/%s/dependabot/alerts?state=open&per_page=100" % REPO)]
    private = [a["html_url"] for a in gh("repos/%s/security-advisories?per_page=100" % REPO)
               if a["state"] in ("triage", "draft")]
    save(out, "alerts.json", json.dumps({"Dependabot alert": alerts, "private report": private}))


def collect_releases(state, out):
    """Every release's notes, and the zips not read yet"""
    seen, now = set(state.get("assets", [])), []
    for r in pages("repos/%s/releases" % REPO):
        save(out, "releases/%s.txt" % r["tag_name"], "%s\n%s\n" % (r.get("name") or "", r.get("body") or ""))
        for a in r["assets"]:
            now.append(a["id"])
            if a["id"] not in seen and (seen or len(now) <= 12):        # the first run reads the newest
                data = web(a["browser_download_url"])
                if a["name"].endswith(".zip"):
                    unzip(out, "zips/" + a["name"], data)
                else:
                    save(out, "zips/%s/%s" % (r["tag_name"], a["name"]), data)
    return now


def collect_runs(state, out):
    """The logs of the workflow runs that ended since the last run, and the artifacts' names"""
    seen, runs = state.get("run", 0), []
    for page in range(1, 11):
        got = gh("repos/%s/actions/runs?per_page=100&page=%d" % (REPO, page))["workflow_runs"]
        runs += [r for r in got if r["id"] > seen and r["status"] == "completed"]
        if not got or got[-1]["id"] <= seen or len(runs) >= MAX_RUNS:
            break
    done, failed = in_parallel([(str(r["id"]), lambda i=r["id"]: unzip(
        out, "logs/%d" % i, gh("repos/%s/actions/runs/%d/logs" % (REPO, i), raw=True))) for r in runs[:MAX_RUNS]])
    gone = [r for r, why in failed.items() if "404" in why or "410" in why]       # a run skipped before it began has no log
    if len(failed) > len(gone):
        raise RuntimeError("%d of %d logs not read" % (len(failed) - len(gone), len(runs)))
    names = sorted({a["name"] for a in gh("repos/%s/actions/artifacts?per_page=100" % REPO)["artifacts"]})
    save(out, "artifacts.txt", "\n".join(names))
    if len(runs) > MAX_RUNS or page == 10:
        save(out, "not-read.txt", "Workflow logs: more than %d new ones, the oldest weren't read\n" % MAX_RUNS)
    return max([seen] + [r["id"] for r in runs])


def collect_site(out):
    """The website: its page and every file of its own the pages name, and scripts/site.py's own check of it"""
    todo, seen = [""], set()
    while todo and len(seen) < 100:
        name = todo.pop()
        if name in seen:
            continue
        seen.add(name)
        data = web(SITE + name)
        save(out, "website/" + (name or "index.html"), data)
        if name.endswith((".css", ".js")) or not name:
            for link in re.findall(r"""(?:src|href)=["']([^"'#?]+)|url\(["']?([^"')#?]+)""", data.decode("utf-8", "replace")):
                link = (link[0] or link[1]).strip()
                if link.startswith(SITE):
                    link = link[len(SITE):]
                if not re.match(r"[a-z]+:|//", link):
                    base = "" if link.startswith("/") else os.path.dirname(name)
                    link = os.path.normpath(os.path.join(base, link.lstrip("/")))
                    todo.append("" if link == "." else link)
    for step in ("build", "live"):
        run = subprocess.run([sys.executable, os.path.join(ROOT, "scripts", "site.py"), step], capture_output=True,
                             text=True, cwd=ROOT, timeout=240)
        if run.returncode:
            save(out, "website-check.txt", run.stdout + run.stderr)
            break


def collect_curseforge(out):
    for name in ("files", "comments"):
        save(out, "curseforge/%s.json" % name, web(CURSEFORGE + name + "?pageIndex=0&pageSize=50"))


def collect_forum(out):
    save(out, "forum/topic.json", web(FORUM + ".json"))


def collect(state, out):
    if os.path.exists(out) and os.listdir(out):
        sys.exit("%s isn't empty: name a new folder" % out)
    done, failed = in_parallel([
        ("tips", lambda: collect_git(state, out)), ("since", lambda: collect_github(state, out)),
        ("assets", lambda: collect_releases(state, out)), ("run", lambda: collect_runs(state, out)),
        ("Dependabot alerts and private reports", lambda: collect_alerts(out)), ("website", lambda: collect_site(out)),
        ("CurseForge", lambda: collect_curseforge(out)), ("forum topic", lambda: collect_forum(out))])
    names = {"tips": "history", "since": "issues and pull requests", "assets": "releases", "run": "workflow logs"}
    save(out, "collected.json", json.dumps({
        "cursor": {k: v for k, v in done.items() if k in names},         # what wasn't read is read again the next night
        "failed": {names.get(k, k): why for k, why in failed.items()}}))
    for k, why in sorted(failed.items()):
        print("Not read: %s: %s" % (names.get(k, k), why))
    print("Read into %s: %d files" % (out, sum(len(f) for _, _, f in os.walk(out))))
    return 1 if failed else 0


# ----------------------------------------------------------------------------------------------------------------------
# The scan
# ----------------------------------------------------------------------------------------------------------------------
# One deeper subject a night in turn, the first that changed since its last look (the skill says what to look for)
SUBJECTS = [
    ("messages from other players", ["*.lua"]),
    ("workflows and downloads", [".github/*", ".pkgmeta", "scripts/*"]),
    ("the website", ["docs/site/*", "docs/readiness/*", "docs/climb/*"]),
    ("pictures", ["curseforge/images/*", "docs/*.png", "tests/visual/golden/*"]),
    ("what it shares", ["Items.lua", "Messages.lua", "README.md", "docs/PROTOCOL.md", "curseforge/description.md",
                        "docs/site/*"]),
]


def subject(looked, changed, last=None):
    """(name, the files that changed) of tonight's subject: the first after the last one with a change since its look, or
    None. looked: {name: commit}; changed(commit): the files changed since (None: every file)"""
    names = [n for n, _ in SUBJECTS]
    at = names.index(last) + 1 if last in names else 0
    for name, globs in SUBJECTS[at:] + SUBJECTS[:at]:
        files = [f for f in changed(looked.get(name))
                 if any(fnmatch.fnmatch(f, g) for g in globs) and not (globs == ["*.lua"] and "/" in f)]
        if files:
            return name, files
    return None


def changed_since(commit):
    known = commit and subprocess.run(["git", "-C", ROOT, "cat-file", "-e", commit], capture_output=True).returncode == 0
    args = ["diff", "--name-only", "--no-renames", commit, "HEAD"] if known else ["ls-files"]
    return git(*args).decode("utf-8").split("\n")[:-1]


def scan_history(found, text, words):
    """A git log -p: each hit placed at its commit and file; only added lines and commit messages"""
    commit, name, lines, places = "", "message", [], []
    for line in text.split("\n"):
        if line.startswith("commit "):
            commit, name = line[7:15], "message"
        elif line.startswith("+++ "):
            name = line[6:] if line.startswith("+++ b/") else name
        elif line.startswith("+") or line.startswith("    "):
            lines.append(line[1:] if line[0] == "+" else line[4:])
            places.append(commit + " " + name)
    found.text("history", "history", "\n".join(lines), words, lambda n: places[n - 1])


def scan_folder(found, area, folder, words, names=None):
    """Every file under folder (or only names): texts by the patterns, pictures by what they say besides their pixels"""
    if names is None:
        names = [os.path.relpath(os.path.join(d, f), folder) for d, _, fs in os.walk(folder) for f in fs]
    for name in sorted(names):
        try:
            with open(os.path.join(folder, name), "rb") as fh:
                data = fh.read()
        except OSError:                     # deleted in the working tree
            continue
        for part in picture_data(data):
            found.add(area, name, "picture data (%s)" % part, name)
        if b"\0" not in data:
            found.text(area, name, data.decode("utf-8", "replace"), words)


def scan_repository(found, words):
    scan_folder(found, "repository", ROOT, words, git("ls-files", "-z").decode("utf-8").split("\0")[:-1])
    gitleaks(found, "history", ["git", ROOT, "--log-opts=--all"])
    zizmor(found, os.path.join(ROOT, ".github", "workflows"))


def scan_collected(found, state, out, words):
    for area in sorted(os.listdir(out)):
        folder = os.path.join(out, area)
        if not os.path.isdir(folder):
            continue
        if area == "history":
            for name in os.listdir(folder):
                with open(os.path.join(folder, name), encoding="utf-8", errors="replace") as fh:
                    text = fh.read()
                (scan_history if name == "changes.txt" else lambda f, t, w: f.text("history", name, t, w))(found, text, words)
            continue
        scan_folder(found, area, folder, words)
        gitleaks(found, area, ["dir", folder], strip=folder)
    zips = os.path.join(out, "zips")
    for name in sorted(os.listdir(zips)) if os.path.isdir(zips) else []:
        version = re.search(r"-(\d+)(?:-alpha)?-forever\.zip$", name)
        if version and int(version.group(1)) > state.get("named_until", 0):
            for d, _, fs in os.walk(os.path.join(zips, name)):
                for f in fs:
                    with open(os.path.join(d, f), encoding="utf-8", errors="replace") as fh:
                        for n in zip_names.named(fh.read())[:1]:
                            found.add("zips", "%s %s:%d" % (name, f, n), "the maintainer's name in a download", f)
    if os.path.exists(os.path.join(out, "website-check.txt")):
        found.add("website", "website-check.txt", "the website isn't what the repository builds", "")
    if os.path.exists(os.path.join(out, "alerts.json")):
        with open(os.path.join(out, "alerts.json"), encoding="utf-8") as fh:
            for kind, links in json.load(fh).items():
                for link in links:
                    found.add("github", link, kind, link)


def report(found, state, accepted, today):
    """(lines to print, the findings to remember) for tonight's findings against the last run's"""
    before = state.get("findings", {})
    now, new, still = {}, [], []
    for fid, f in sorted(found.by_id.items(), key=lambda x: (x[1]["area"], x[1]["kind"])):
        if fid in accepted:
            continue
        now[fid] = {"first": before.get(fid, {}).get("first", today), "area": f["area"], "kind": f["kind"],
                    "places": f["places"]}
        line = "  %s  %s: %s, %s%s" % (fid, f["area"], f["kind"], "; ".join(f["places"]),
                                       " (%d times)" % f["count"] if f["count"] > len(f["places"]) else "")
        (still if fid in before else new).append(line + (", since " + now[fid]["first"] if fid in before else ""))
    # History, logs and zips are read once, so a finding there stays open until mark is told
    for fid, f in before.items():
        if fid not in now and fid not in accepted and f["area"] in ("history", "logs", "zips", "github"):
            now[fid] = f
            still.append("  %s  %s: %s, %s, since %s" % (fid, f["area"], f["kind"], "; ".join(f["places"]), f["first"]))
    gone = ["  %s  %s: %s" % (fid, f["area"], f["kind"]) for fid, f in before.items() if fid not in now]
    lines = []
    for title, part in (("New", new), ("Still open", still), ("Gone or accepted", gone)):
        lines += ["%s: %d" % (title, len(part))] + part
    return lines, now


# ----------------------------------------------------------------------------------------------------------------------
# The planted fakes
# ----------------------------------------------------------------------------------------------------------------------
def plant(folder):
    """A scratch copy of public places with one fake of each kind: {kind: (area, the fake)}, the private words. The fakes
    are put together here, so this file holds none."""
    rnd = hashlib.sha256(os.urandom(16)).hexdigest()
    letters = (rnd + rnd.upper() + rnd)[:120]
    fakes = {
        "email address": ("website", "mia.%s" % rnd[:6] + "@fake-mail.net"),
        "local user folder": ("logs", "/Users/" + "mia" + rnd[:6]),
        "token or key": ("github", "$2a" + "$10$" + letters[:53]),
        "secret (github-pat)": ("releases", "gh" + "p_" + letters[:36]),
        "character": ("zips", "Player-" + "6001-" + rnd[:8].upper()),
        "private word": ("curseforge", "Mia" + rnd[:6]),
        "picture data (tEXt)": ("website", "made by " + rnd[:6]),
        "the maintainer's name in a download": ("zips", "Hol" + "ger"),
    }
    for kind, (area, fake) in fakes.items():
        name = "%s/%s.txt" % (area, re.sub(r"\W", "-", kind))
        data = "first line\nand here: %s\n" % fake
        if kind.startswith("picture"):
            name = area + "/picture.png"
            data = (b"\x89PNG\r\n\x1a\n" + len(fake).to_bytes(4, "big") + b"tEXt" + fake.encode() + b"\0\0\0\0")
        elif area == "zips":
            name = "zips/AllSet-9999-alpha-forever.zip/" + name.split("/")[1]
        save(folder, name, data)
    fakes["email address in a commit"] = ("history", "bo.%s" % rnd[6:12] + "@fake-mail.net")
    save(folder, "history/changes.txt", "commit 0123456789abcdef\n\n    A message\n\n+++ b/Core.lua\n+-- %s\n"
         % fakes["email address in a commit"][1])
    return fakes, words_pattern([fakes["private word"][1]])


WORKFLOW = """on: pull_request_target
jobs:
  x:
    runs-on: ubuntu-latest
    steps:
      - run: echo "${{ github.event.pull_request.title }}"
"""


def selftest():
    """What the scan misses or prints although it mustn't, as sentences"""
    with tempfile.TemporaryDirectory() as tmp:
        fakes, words = plant(tmp)
        found = Findings()
        scan_collected(found, {}, tmp, words)
        lines, _ = report(found, {}, {}, "today")
        missed = ["missed: %s in %s" % (kind, area) for kind, (area, _) in fakes.items()
                  if not any(f["area"] == area and kind.startswith(f["kind"]) for f in found.by_id.values())]
        if not any(f["places"] == ["01234567 Core.lua"] for f in found.by_id.values()):
            missed.append("missed: the commit and file of a finding in the history")
        text = "\n".join(lines)
        missed += ["printed: the fake " + kind for kind, (_, fake) in fakes.items() if fake in text]
        save(tmp, ".github/workflows/bad.yml", WORKFLOW)
        flows = Findings()
        zizmor(flows, os.path.join(tmp, ".github", "workflows"))
        if not any("template-injection" in f["kind"] for f in flows.by_id.values()):
            missed.append("missed: a workflow that runs a stranger's text")
    return missed


# ----------------------------------------------------------------------------------------------------------------------
def load(folder, name, default):
    try:
        with open(os.path.join(folder, name), encoding="utf-8") as fh:
            return json.load(fh) if name.endswith(".json") else fh.read().splitlines()
    except FileNotFoundError:
        return default


def store(folder, name, value):
    """Written whole or not at all: a run cut off leaves the last state"""
    path = os.path.join(folder, name)
    with open(path + ".new", "w", encoding="utf-8") as fh:
        json.dump(value, fh, indent=1, sort_keys=True)
    os.replace(path + ".new", path)


def main(argv):
    ap = argparse.ArgumentParser(description="The security janitor's eyes")
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("tools")
    sub.add_parser("selftest")
    for name in ("collect", "scan", "mark"):
        p = sub.add_parser(name)
        p.add_argument("state")
        p.add_argument("out")
    p.add_argument("--subject", choices=[n for n, _ in SUBJECTS])
    p.add_argument("--accept", nargs=2, action="append", default=[], metavar=("ID", "WHY"))
    p.add_argument("--fixed", nargs="+", default=[], metavar="ID")
    a = ap.parse_args(argv)
    if a.cmd == "tools":
        subprocess.run(["go", "install", "github.com/zricethezav/gitleaks/v8@" + GITLEAKS], check=True)
        subprocess.run([sys.executable, "-m", "pip", "install", "-q", "zizmor==" + ZIZMOR], check=True)
        return 0
    if a.cmd == "selftest":
        missed = selftest()
        print("\n".join(missed) or "Every planted fake found, none printed.")
        return 1 if missed else 0
    if not os.path.isdir(a.state) or (os.path.realpath(a.state) + os.sep).startswith(os.path.realpath(ROOT) + os.sep):
        sys.exit("%s isn't a folder outside the repository" % a.state)
    state, accepted = load(a.state, "state.json", {}), load(a.state, "accepted.json", {})
    if a.cmd == "collect":
        return collect(state, a.out)
    collected = load(a.out, "collected.json", None)
    if collected is None:
        sys.exit("%s holds no collect" % a.out)
    if a.cmd == "scan":
        words = words_pattern(load(a.state, "private-words.txt", []))
        if not words:
            sys.exit("%s/private-words.txt is missing or empty: no private word would be found" % a.state)
        found = Findings()
        scan_repository(found, words)
        scan_collected(found, state, a.out, words)
        lines, now = report(found, state, accepted, datetime.date.today().isoformat())
        store(a.out, "findings.json", now)
        for name, why in sorted(collected["failed"].items()):
            print("Not read: %s: %s" % (name, why))
        print("\n".join(load(a.out, "not-read.txt", []) + lines))
        looked = state.get("subjects", {})
        tonight = subject(looked, changed_since, state.get("subject"))
        print("Tonight's subject: " + ("%s (%d files changed since its last look%s)" % (
            tonight[0], len(tonight[1]), ", at " + looked[tonight[0]][:8] if tonight[0] in looked else ", its first")
            if tonight else "none, nothing changed"))
        return 0
    now = load(a.out, "findings.json", None)
    if now is None:
        sys.exit("%s holds no scan" % a.out)
    for fid, why in a.accept + [(fid, None) for fid in a.fixed]:
        if fid not in now:
            sys.exit("%s is no finding of this scan" % fid)
        if why:
            accepted[fid] = why
        del now[fid]                        # a fixed one is new again when it comes back
    state.update(collected["cursor"], findings=now)
    if a.subject:
        state["subject"] = a.subject
        state.setdefault("subjects", {})[a.subject] = git("rev-parse", "HEAD").decode().strip()
    store(a.state, "accepted.json", accepted)
    store(a.state, "state.json", state)
    print("Remembered: %d open, %d accepted." % (len(now), len(accepted)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
