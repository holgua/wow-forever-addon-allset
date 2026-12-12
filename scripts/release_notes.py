"""Changelog fragments (Holger, 4 Dec 2026): pull requests no longer write CHANGELOG.md or a version.

Each pull request that changes something for players adds one file changes/<PR number>-<slug>.md with its
changelog lines and, last, the line "Notes: reread" (it reread ## Notes in AllSet.toc, the description in the
game's AddOns list). The Release workflow picks the next version, moves every fragment into CHANGELOG.md under it
and deletes the fragments, so two pull requests never touch the same line.

  python scripts/release_notes.py check               fails on a fragment or a summary (summaries/<version>.md) that
                                                      doesn't follow the format
  python scripts/release_notes.py release <version> [<same as>]
                                                      writes the fragments into CHANGELOG.md and deletes them, then
                                                      Changelog.lua from it. <same as> is the alpha a stable version
                                                      was promoted from: with no fragment, the new version says
                                                      it is the same as that one. A stable version whose stage has
                                                      more than 8 changes and no summaries/<version>.md is refused,
                                                      and nothing is written
  python scripts/release_notes.py place <version> <CHANGELOG.md>
                                                      copies the heading of <version> and its lines from another
                                                      CHANGELOG.md into this one, placed by version number, then
                                                      writes Changelog.lua: main's copy of a stable version tagged on
                                                      an older alpha's code (291 below 292-alpha, Holger, 12 Dec 2026)
  python scripts/release_notes.py --root <dir> ...    any command on the repository checked out in <dir> (the played
                                                      alpha's code, for the Release workflow) instead of this one
  python scripts/release_notes.py lua                 writes Changelog.lua from CHANGELOG.md
  python scripts/release_notes.py unship <version>    takes a promoted stable version that never shipped (its
                                                      release run failed, so it has no zip) out of CHANGELOG.md, then
                                                      writes Changelog.lua: the changelog window shows no stage named
                                                      after it (204-beta, 7 Dec 2026). Its tag stays: never re-tag

Changelog.lua is the changelog for the changelog window in the game (PR.CHANGELOG, /allset changelog). The release writes it
with CHANGELOG.md, so the zip of every version carries the notes up to that version.

Summaries (Holger, 9 Dec 2026): each stable version with more than 8 changes has summaries/<version>.md, 5 to 8 lines
"- **Headline.** Text.", written by Claude in the deploy run before the promotion. Changelog.lua carries it on the stable
version's entry (summary = { { headline, text }, ... }); the changelog window opens that stage with it.

CURSEFORGE_NOTES.md (the CurseForge file page's notes, .pkgmeta's manual-changelog, kept out of the zip): written with
Changelog.lua. The newest version's summary, when it has one, then every change since the stable version before it;
the code janitor's lines, "No change for players.", "The same as ..." and the self test's lines left out.
"""
import importlib.util
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CHANGES = os.path.join(ROOT, "changes")
MARKER = "Notes: reread"
NAME = re.compile(r"^(\d+)-[a-z0-9]+(?:-[a-z0-9]+)*\.md$|^[a-z][a-z0-9]*(?:-[a-z0-9]+)*\.md$")
NOTHING = "- No change for players."
# The code janitor's lines (.claude/skills/code-janitor/SKILL.md): in CHANGELOG.md for the developer, but in the game's
# changelog window only as "No change for players.", which the window leaves out (Holger, 7 Dec 2026)
JANITOR = "Code janitor"


def is_fragment(name):
    return name.endswith(".md") and name != "README.md"


def order(names):
    """Fragments by pull request number, then the ones without a number (such as interface-16100.md) by name"""
    def key(name):
        m = re.match(r"^(\d+)-", name)
        return (0, int(m.group(1)), name) if m else (1, 0, name)
    return sorted((n for n in names if is_fragment(n)), key=key)


def problems(name, text):
    """What is wrong with one fragment, as sentences; [] when it is fine"""
    found = []
    if not NAME.match(name):
        found.append("%s: name it <PR number>-<slug>.md, lower case, such as 115-bag-window.md" % name)
    lines = [l.rstrip() for l in text.strip().splitlines()]
    if not lines or lines[-1] != MARKER:
        found.append("%s: end it with the line \"%s\", once you have reread ## Notes in AllSet.toc" % (name, MARKER))
    body = [l for l in lines if l != MARKER]
    if not any(l.startswith("- ") for l in body):
        found.append("%s: write at least one changelog line starting with \"- \"" % name)
    if any(l.startswith("#") for l in body):
        found.append("%s: no headings: the release writes the version heading" % name)
    if "..." in text.replace("Checking...", "") or "…" in text:
        found.append("%s: no ellipsis" % name)
    return found


def entry(text):
    """A fragment's changelog lines, without the marker and the blank lines around them"""
    return "\n".join(l.rstrip() for l in text.strip().splitlines() if l.rstrip() != MARKER).strip()


def same_as(version, earlier):
    """The changelog line of a version promoted from an earlier one with no change: 154 from 154-alpha"""
    phase = "an alpha" if version.endswith("-alpha") else "a stable version"
    return "- The same as %s, now as %s." % (earlier, phase)


def _version_key():
    spec = importlib.util.spec_from_file_location("version", os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                                                          "version.py"))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m.key


def place(changelog, version, body):
    """CHANGELOG.md with a new heading for version and its lines (body) placed by version number, newest first: above
    the first version heading older than it (Holger, 12 Dec 2026: 291 promoted while 292-alpha is out goes below
    292-alpha, above 291-alpha). Headings that aren't versions are passed over."""
    key = _version_key()
    mine = key(version)
    section = "## %s\n\n%s\n\n" % (version, body.strip("\n"))
    for m in re.finditer(r"^## (\S+)[ \t]*$", changelog, re.M):
        k = key(m.group(1))
        if k is not None and mine is not None and k < mine:
            return changelog[:m.start()] + section + changelog[m.start():]
    return changelog.rstrip("\n") + "\n\n" + section.rstrip("\n") + "\n"


def section(changelog, version):
    """The lines under version's heading in CHANGELOG.md, None without one"""
    m = re.search(r"^## %s[ \t]*\n(.*?)(?=^## |\Z)" % re.escape(version), changelog, re.S | re.M)
    return m.group(1).strip("\n") if m else None


def release(changelog, fragments, version, promoted_from=None):
    """CHANGELOG.md with the fragments ([(name, text)]) under a new heading for version, placed by version number
    (on top for a new version; a stable version promoted from an older alpha goes below the newer ones). A heading
    for this version already on top (written by hand) takes the fragments below its own lines.
    promoted_from: the version this one was promoted from (a stable version made by hand from main)."""
    texts = dict(fragments)
    body = "\n".join(entry(texts[n]) for n in order(texts)) or (same_as(version, promoted_from) if promoted_from
                                                                 else NOTHING)
    at = changelog.find("\n## ")
    if at < 0:
        return changelog.rstrip("\n") + "\n\n## %s\n\n%s\n" % (version, body)
    head, rest = changelog[:at + 1], changelog[at + 1:]
    top = rest.split("\n", 1)[0]
    if top == "## " + version:
        nxt = rest.find("\n## ")
        mine, older = (rest, "") if nxt < 0 else (rest[:nxt + 1], rest[nxt + 1:])
        if texts:
            mine = mine.rstrip("\n") + "\n" + body + "\n"
        return head + mine.rstrip("\n") + "\n\n" + older if older else head + mine
    return place(changelog, version, body)


def unship(changelog, version):
    """CHANGELOG.md without the heading of a promoted version that never shipped (204-beta, 7 Dec 2026: its Release
    commit and tag were pushed, then its release run's tests failed, so it has no zip and never reached a player).
    Only a stable version whose one line is "The same as <version>, now as ...": a version with changes of its own
    can't be taken out without them. Raises ValueError with the reason otherwise."""
    if not re.match(r"^(?:0\.)?\d+$", version):
        raise ValueError("%s is not a stable version: only a promotion can be taken out" % version)
    m = re.search(r"^## %s[ \t]*\n(.*?)(?=^## |\Z)" % re.escape(version), changelog, re.S | re.M)
    if not m:
        raise ValueError("%s is not in CHANGELOG.md" % version)
    lines = [l.strip() for l in m.group(1).splitlines() if l.strip()]
    if len(lines) != 1 or not re.match(r"^- The same as \S+, now as an? [a-z ]+\.$", lines[0]):
        raise ValueError("%s has changes of its own, not only \"The same as ...\": not taken out" % version)
    return changelog[:m.start()] + changelog[m.end():]


LUA = "Changelog.lua"
NOTES = "CURSEFORGE_NOTES.md"
SUMMARIES = os.path.join(ROOT, "summaries")
SUMMARY_NAME = re.compile(r"^(?:0\.)?\d+\.md$")
SUMMARY_LINE = re.compile(r"^- \*\*([^*]+?)\*\* (\S.*)$")
SUMMARY_MIN, SUMMARY_MAX, SUMMARY_TEXT = 5, 8, 150
SAME_AS = re.compile(r"^The same as \S+, now as an? [a-z ]+\.$")


def stable(version):
    """A stable version's name: 229, 0.1; not 229-alpha"""
    return re.match(r"^(?:0\.)?\d+$", version) is not None


def summary_problems(name, text, versions=()):
    """What is wrong with one summary file, as sentences; [] when it is fine. versions: the names in CHANGELOG.md, so a
    number that is one of them ("229", "0.93", "229-alpha") is a version named"""
    found = []
    if not SUMMARY_NAME.match(name):
        found.append("%s: name it <stable version>.md, such as 229.md" % name)
    lines = [l.rstrip() for l in text.strip().splitlines() if l.strip()]
    if not SUMMARY_MIN <= len(lines) <= SUMMARY_MAX:
        found.append("%s: %d lines, write %d to %d" % (name, len(lines), SUMMARY_MIN, SUMMARY_MAX))
    names = set(versions) | {v.split("-")[0] for v in versions}
    for i, line in enumerate(lines, 1):
        m = SUMMARY_LINE.match(line)
        if not m:
            found.append("%s, line %d: write it as - **Headline.** Text." % (name, i))
            continue
        if len(m.group(2)) > SUMMARY_TEXT:
            found.append("%s, line %d: %d characters of text, at most %d" % (name, i, len(m.group(2)), SUMMARY_TEXT))
        words = re.findall(r"(?<![\w.])\d+(?:\.\d+)?(?:-[a-z]+)?(?![\w])", line)
        if re.search(r"\d-(?:alpha|beta)\b", line) or any(w in names and ("." in w or "-" in w or len(w) >= 3)
                                                           for w in words):
            found.append("%s, line %d: no version number: the window says which version it is" % (name, i))
        if SELF_TEST.search(line):
            found.append("%s, line %d: no self test: players without AllSet-Tests never see it" % (name, i))
    if "..." in text or "\u2026" in text:
        found.append("%s: no ellipsis" % name)
    return found


def summary_items(text):
    """A summary file's lines: [(headline, text)], Markdown taken out"""
    out = []
    for line in text.strip().splitlines():
        m = SUMMARY_LINE.match(line.rstrip())
        if m:
            out.append((plain(m.group(1).strip()), plain(m.group(2).strip())))
    return out


def read_summaries():
    """{version: text} of every summaries/<version>.md"""
    if not os.path.isdir(SUMMARIES):
        return {}
    return {n[:-3]: open(os.path.join(SUMMARIES, n), encoding="utf-8").read()
            for n in sorted(os.listdir(SUMMARIES)) if n.endswith(".md") and n != "README.md"}


def stage_of(versions, version):
    """The versions (names, newest first) of version's stage: itself and the alphas before it, back to the stable
    version before (left out). For a stable version its stage in the changelog window; for an alpha the alphas since
    the newest stable version up to it"""
    names = [v for v, _ in versions]
    if version not in names:
        return []
    out = [version]
    for v in names[names.index(version) + 1:]:
        if stable(v):
            break
        out.append(v)
    return out


def stage_changes(changelog, version):
    """The changes of version's stage as the changelog window counts them (ChangelogWindow.lua's PR.ChangelogStages):
    no self test, no "No change for players.", no "The same as ...", a line without a headline joined to the change above
    it when that one has one"""
    versions = entries(changelog)
    mine = dict(versions)
    changes = []
    for v in stage_of(versions, version):
        prev = None
        for head, text in mine[v]:
            if SELF_TEST.search(head + " " + text) or (head == "" and (text == NOTHING[2:] or SAME_AS.match(text))):
                continue
            if head == "" and prev and prev[0] != "":
                prev[1].append(text)
            else:
                prev = (head, [text])
                changes.append(prev)
    return changes


def refused(changelog, version, summaries):
    """Why version can't be released from this changelog (one it is already in), or None: a stable version whose stage
    has more than 8 changes needs its summary"""
    if not stable(version) or version in summaries:
        return None
    n = len(stage_changes(changelog, version))
    if n <= SUMMARY_MAX:
        return None
    return ("%s has %d changes since the stable version before it and no summary: write summaries/%s.md first "
            "(.claude/skills/deploy/SKILL.md, step 7). Nothing was released." % (version, n, version))


def curseforge_notes(changelog, summaries):
    """CURSEFORGE_NOTES.md for the newest version in the changelog: its summary when it has one, then every change since
    the stable version before it, as CHANGELOG.md words them"""
    versions = entries(changelog)
    if not versions:
        return "# AllSet\n\n- No change for players.\n"
    top = versions[0][0]
    raw = {m.group(1): m.group(2) for m in re.finditer(r"^## (\S+)[ \t]*\n(.*?)(?=^## |\Z)", changelog, re.S | re.M)}
    names = stage_of(versions, top)
    rest = [v for v, _ in versions[len(names):]]
    since = rest[0] if rest else None
    lines = []
    for v in names:
        for line in raw[v].splitlines():
            line = line.strip()
            if not line:
                continue
            if not line.startswith("- "):
                line = "- " + line
            body = line[2:].strip()
            if (body.startswith("**" + JANITOR) or plain(body) == NOTHING[2:] or SAME_AS.match(plain(body))
                    or SELF_TEST.search(body)):
                continue
            lines.append(line)
    out = ["# AllSet %s" % top, ""]
    if stable(top) and top in summaries:
        out += [l.rstrip() for l in summaries[top].strip().splitlines() if l.strip()] + [""]
    out += ["## Every change since %s" % since if since else "## Every change", ""]
    out += lines or [NOTHING]
    return "\n".join(out) + "\n"


def entries(changelog):
    """The versions in CHANGELOG.md, newest first: [(version, [(headline, text)])]. Every line under a version is one
    entry; a "**Headline.**" at its start is its headline ("" without one). Markdown marks are taken out. The code
    janitor's lines ("**Code janitor...**") are one "No change for players." per version."""
    out = []
    for m in re.finditer(r"^## (\S+)[ \t]*\n(.*?)(?=^## |\Z)", changelog, re.S | re.M):
        items = []
        for line in m.group(2).splitlines():
            line = line.strip()
            if not line:
                continue
            if line.startswith("- "):
                line = line[2:].strip()
            head = ""
            h = re.match(r"\*\*(.+?)\*\*\s*(.*)$", line)
            if h:
                head, line = h.group(1).strip(), h.group(2).strip()
            if head.startswith(JANITOR):
                if ("", NOTHING[2:]) not in items:
                    items.append(("", NOTHING[2:]))
                continue
            items.append((plain(head), plain(line)))
        out.append((m.group(1), items))
    return out


def plain(s):
    """Markdown taken out: **bold**, *italic* and `code` keep their words"""
    s = re.sub(r"\*\*(.+?)\*\*", r"\1", s)
    s = re.sub(r"(?<![\w*])\*(?!\s)(.+?)(?<!\s)\*(?![\w*])", r"\1", s)
    return re.sub(r"`([^`]*)`", r"\1", s)


def quote(s):
    """A Lua string; "|" doubled, since the game's font strings read it as the start of a code"""
    s = s.replace("\\", "\\\\").replace('"', '\\"').replace("|", "||")
    return '"%s"' % s


# The self test is AllSet-Tests', for testers (Holger, 8 Dec 2026: "players without AllSet-Tests never see anything
# about the test suite"): a change that names it stays in CHANGELOG.md but not in the game's changelog window
SELF_TEST = re.compile(r"self[- ]?test|selftest|AllSet-Tests|allset-tests", re.I)
NO_CHANGE = ("", NOTHING[2:])


def lua(changelog, summaries=None):
    """Changelog.lua for the changelog window, without the changes that name the self test (a version left with none
    says "No change for players."); a stable version with a summary (summaries: {version: text}) carries it"""
    lines = ["-- Layer: presentation",
             "-- AllSet: the changelog, newest version first, for the changelog window. Written by",
             "-- scripts/release_notes.py from CHANGELOG.md with every release; don't edit it by hand.",
             "-- PR.CHANGELOG = { { version, { { headline (\"\" without one), text }, ... },",
             "--                    summary = { { headline, text }, ... } (a stable version's, when it has one) }, ... }",
             "local _, ns = ...", "local PR = ns.PR", "", "PR.CHANGELOG = {"]
    for version, items in entries(changelog):
        items = [(h, t) for h, t in items if not SELF_TEST.search(h + " " + t)] or [NO_CHANGE]
        lines.append("    { %s, {" % quote(version))
        for head, text in items:
            lines.append("        { %s, %s }," % (quote(head), quote(text)))
        if stable(version) and version in (summaries or {}):
            lines.append("    }, summary = {")
            for head, text in summary_items(summaries[version]):
                lines.append("        { %s, %s }," % (quote(head), quote(text)))
        lines.append("    } },")
    lines.append("}")
    return "\n".join(lines) + "\n"


def write_lua():
    """Changelog.lua and CURSEFORGE_NOTES.md from CHANGELOG.md and the summaries"""
    changelog = open(os.path.join(ROOT, "CHANGELOG.md"), encoding="utf-8").read()
    summaries = read_summaries()
    with open(os.path.join(ROOT, LUA), "w", encoding="utf-8", newline="\n") as f:
        f.write(lua(changelog, summaries))
    with open(os.path.join(ROOT, NOTES), "w", encoding="utf-8", newline="\n") as f:
        f.write(curseforge_notes(changelog, summaries))


def main(argv):
    global ROOT, CHANGES, SUMMARIES
    if argv[:1] == ["--root"] and len(argv) >= 3:
        ROOT = os.path.abspath(argv[1])
        CHANGES, SUMMARIES = os.path.join(ROOT, "changes"), os.path.join(ROOT, "summaries")
        argv = argv[2:]
    names = order(os.listdir(CHANGES)) if os.path.isdir(CHANGES) else []
    texts = [(n, open(os.path.join(CHANGES, n), encoding="utf-8").read()) for n in names]
    if argv[:1] == ["check"]:
        found = [p for n, t in texts for p in problems(n, t)]
        summaries = read_summaries()
        versions = [v for v, _ in entries(open(os.path.join(ROOT, "CHANGELOG.md"), encoding="utf-8").read())]
        found += [p for v, t in summaries.items() for p in summary_problems(v + ".md", t, versions)]
        print("\n".join(found) if found else "%d changelog fragments and %d summaries, all fine."
              % (len(texts), len(summaries)))
        return 1 if found else 0
    if argv[:1] == ["release"] and len(argv) in (2, 3):
        path = os.path.join(ROOT, "CHANGELOG.md")
        changelog = release(open(path, encoding="utf-8").read(), texts, argv[1], argv[2] if len(argv) == 3 else None)
        why = refused(changelog, argv[1], read_summaries())
        if why:
            print(why)
            return 1
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write(changelog)
        for n in names:
            os.remove(os.path.join(CHANGES, n))
        write_lua()
        print("%s: %d changelog fragments moved into CHANGELOG.md, %s and %s written." % (argv[1], len(names), LUA, NOTES))
        return 0
    if argv[:1] == ["unship"] and len(argv) == 2:
        path = os.path.join(ROOT, "CHANGELOG.md")
        try:
            changelog = unship(open(path, encoding="utf-8").read(), argv[1])
        except ValueError as e:
            print(e)
            return 1
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write(changelog)
        write_lua()
        print("%s taken out of CHANGELOG.md, %s written." % (argv[1], LUA))
        return 0
    if argv[:1] == ["place"] and len(argv) == 3:
        body = section(open(argv[2], encoding="utf-8").read(), argv[1])
        path = os.path.join(ROOT, "CHANGELOG.md")
        changelog = open(path, encoding="utf-8").read()
        if body is None:
            print("%s has no heading %s." % (argv[2], argv[1]))
            return 1
        if section(changelog, argv[1]) is not None:
            print("CHANGELOG.md already has %s." % argv[1])
            return 1
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write(place(changelog, argv[1], body))
        write_lua()
        print("%s placed in CHANGELOG.md by its number, %s and %s written." % (argv[1], LUA, NOTES))
        return 0
    if argv[:1] == ["lua"]:
        write_lua()
        print("%s and %s written from CHANGELOG.md." % (LUA, NOTES))
        return 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
