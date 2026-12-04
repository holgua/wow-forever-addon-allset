"""Changelog fragments (Holger, 4 Dec 2026): pull requests no longer write CHANGELOG.md or a version.

Each pull request that changes something for players adds one file changes/<PR number>-<slug>.md with its
changelog lines and, last, the line "Notes: reread" (it reread ## Notes in AllSet.toc, the description in the
game's AddOns list). The Release workflow picks the next version, moves every fragment into CHANGELOG.md under it
and deletes the fragments, so two pull requests never touch the same line.

  python scripts/release_notes.py check               fails on a fragment that doesn't follow the format
  python scripts/release_notes.py release <version>   writes the fragments into CHANGELOG.md and deletes them
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CHANGES = os.path.join(ROOT, "changes")
MARKER = "Notes: reread"
NAME = re.compile(r"^(\d+)-[a-z0-9]+(?:-[a-z0-9]+)*\.md$|^[a-z][a-z0-9]*(?:-[a-z0-9]+)*\.md$")
NOTHING = "- No change for players."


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


def release(changelog, fragments, version):
    """CHANGELOG.md with the fragments ([(name, text)]) under a new heading for version, on top of the older ones.
    A heading for this version already on top (written by hand) takes the fragments below its own lines."""
    texts = dict(fragments)
    body = "\n".join(entry(texts[n]) for n in order(texts)) or NOTHING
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


def main(argv):
    names = order(os.listdir(CHANGES)) if os.path.isdir(CHANGES) else []
    texts = [(n, open(os.path.join(CHANGES, n), encoding="utf-8").read()) for n in names]
    if argv[:1] == ["check"]:
        found = [p for n, t in texts for p in problems(n, t)]
        print("\n".join(found) if found else "%d changelog fragments, all fine." % len(texts))
        return 1 if found else 0
    if argv[:1] == ["release"] and len(argv) == 2:
        path = os.path.join(ROOT, "CHANGELOG.md")
        changelog = open(path, encoding="utf-8").read()
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write(release(changelog, texts, argv[1]))
        for n in names:
            os.remove(os.path.join(CHANGES, n))
        print("%s: %d changelog fragments moved into CHANGELOG.md." % (argv[1], len(names)))
        return 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
