"""Changelog fragments (Holger, 4 Dec 2026): pull requests no longer write CHANGELOG.md or a version.

Each pull request that changes something for players adds one file changes/<PR number>-<slug>.md with its
changelog lines and, last, the line "Notes: reread" (it reread ## Notes in AllSet.toc, the description in the
game's AddOns list). The Release workflow picks the next version, moves every fragment into CHANGELOG.md under it
and deletes the fragments, so two pull requests never touch the same line.

  python scripts/release_notes.py check               fails on a fragment that doesn't follow the format
  python scripts/release_notes.py release <version> [<same as>]
                                                      writes the fragments into CHANGELOG.md and deletes them, then
                                                      Changelog.lua from it. <same as> is the alpha a stable version
                                                      was promoted from: with no fragment, the new version says
                                                      it is the same as that one
  python scripts/release_notes.py lua                 writes Changelog.lua from CHANGELOG.md
  python scripts/release_notes.py unship <version>    takes a promoted stable version that never shipped (its
                                                      release run failed, so it has no zip) out of CHANGELOG.md, then
                                                      writes Changelog.lua: the changelog window shows no stage named
                                                      after it (204-beta, 7 Dec 2026). Its tag stays: never re-tag

Changelog.lua is the changelog for the changelog window in the game (PR.CHANGELOG, /allset changelog). The release writes it
with CHANGELOG.md, so the zip of every version carries the notes up to that version.
"""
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


def release(changelog, fragments, version, promoted_from=None):
    """CHANGELOG.md with the fragments ([(name, text)]) under a new heading for version, on top of the older ones.
    A heading for this version already on top (written by hand) takes the fragments below its own lines.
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
    return head + "## %s\n\n%s\n\n" % (version, body) + rest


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


def lua(changelog):
    """Changelog.lua for the changelog window, without the changes that name the self test (a version left with none
    says "No change for players.")"""
    lines = ["-- Layer: presentation",
             "-- AllSet: the changelog, newest version first, for the changelog window. Written by",
             "-- scripts/release_notes.py from CHANGELOG.md with every release; don't edit it by hand.",
             "-- PR.CHANGELOG = { { version, { { headline (\"\" without one), text }, ... } }, ... }",
             "local _, ns = ...", "local PR = ns.PR", "", "PR.CHANGELOG = {"]
    for version, items in entries(changelog):
        items = [(h, t) for h, t in items if not SELF_TEST.search(h + " " + t)] or [NO_CHANGE]
        lines.append("    { %s, {" % quote(version))
        for head, text in items:
            lines.append("        { %s, %s }," % (quote(head), quote(text)))
        lines.append("    } },")
    lines.append("}")
    return "\n".join(lines) + "\n"


def write_lua():
    changelog = open(os.path.join(ROOT, "CHANGELOG.md"), encoding="utf-8").read()
    with open(os.path.join(ROOT, LUA), "w", encoding="utf-8", newline="\n") as f:
        f.write(lua(changelog))


def main(argv):
    names = order(os.listdir(CHANGES)) if os.path.isdir(CHANGES) else []
    texts = [(n, open(os.path.join(CHANGES, n), encoding="utf-8").read()) for n in names]
    if argv[:1] == ["check"]:
        found = [p for n, t in texts for p in problems(n, t)]
        print("\n".join(found) if found else "%d changelog fragments, all fine." % len(texts))
        return 1 if found else 0
    if argv[:1] == ["release"] and len(argv) in (2, 3):
        path = os.path.join(ROOT, "CHANGELOG.md")
        changelog = open(path, encoding="utf-8").read()
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write(release(changelog, texts, argv[1], argv[2] if len(argv) == 3 else None))
        for n in names:
            os.remove(os.path.join(CHANGES, n))
        write_lua()
        print("%s: %d changelog fragments moved into CHANGELOG.md, %s written." % (argv[1], len(names), LUA))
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
    if argv[:1] == ["lua"]:
        write_lua()
        print("%s written from CHANGELOG.md." % LUA)
        return 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
