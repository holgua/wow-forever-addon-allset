"""AllSet's version numbers (Holger, 5 Dec 2026: one number that only goes up, the phase as a label).

A version is one number, one higher with every release, with the phase after it: 125-alpha, 150. The number never
starts again: alphas and stable versions take turns on the same count (150, 151-alpha, 152-alpha, 152). The label
is all CurseForge reads: "alpha" makes an alpha file, none a release file. There are two stages, alpha and stable
(Holger, 8 Dec 2026: the beta stage was dropped); the one beta tag, 204-beta, never shipped and stays a version
only so that the tags still sort. Before 5 Dec 2026 versions were 0.N-alpha (0.2-alpha on); their N counts on the
same scale, so the first single number is one higher than the last of them (0.130-alpha, then 131-alpha).

  python scripts/version.py next <alpha|stable>        reads tags on stdin, prints the next version with that label
  python scripts/version.py label <version>            prints alpha, beta or stable; fails on a tag that isn't one
  python scripts/version.py filter                     reads tags on stdin, prints only the versions
  python scripts/version.py first [<label>]            reads tags on stdin, prints the lowest version (with that label)
  python scripts/version.py reach                      reads tags on stdin, prints the phase that reaches every player
                                                       who has a version: stable once there is one, else alpha
  python scripts/version.py newest                     reads tags on stdin, prints the newest version
  python scripts/version.py changed <version>          prints the add-on files the checked-out commit changes since
                                                       <version> (Changelog.lua aside), one per line
  python scripts/version.py tagged <commit>            prints the version that holds the commit, the first one tagged
                                                       on top of it; "no version needed" when no add-on file changed
                                                       since the version before it; fails while a version is still on its way (the
                                                       merge queue's go, Holger, 8 Dec 2026). Fetch the tags first.
  python scripts/version.py promote <version> stable
                                                       reads tags on stdin, prints the version <version> becomes as a
                                                       stable version, or says why it can't be promoted

Promoting (Holger, 7 Dec 2026; alpha straight to stable since 8 Dec 2026): the alpha Holger played becomes a stable
version under the same number, with only the label changed: 198-alpha, then 198, the same code twice. A new number
always means new code. Any alpha can be promoted, whatever came after it, as long as its stable version isn't out yet
(Holger, 12 Dec 2026: "i want to be able to select any version to go to stable"; until then only the newest): 291
from 291-alpha while 292-alpha is out. The stable version is always the played alpha's code, never main's (the
Release workflow tags it on that alpha's code when main has moved on). Two versions with one number are ordered
alpha, beta, stable: 198 is newer than 198-alpha, older than 199-alpha.
"""
import re
import subprocess
import sys

VERSION = re.compile(r"^(?:0\.)?([0-9]+)(?:-(alpha|beta))?$")
LABELS = ("alpha", "beta", "stable")   # also their order within one number; "beta" only for the old 204-beta tag
STAGES = ("alpha", "stable")           # what a release can be (Holger, 8 Dec 2026: no more betas)


def parse(tag):
    """(number, label) of a version tag, None for any other tag. 0.124-alpha is number 124, label alpha."""
    m = VERSION.match(tag.strip())
    if not m:
        return None
    return int(m.group(1)), m.group(2) or "stable"


def key(tag):
    """What versions sort by: the number, then the label (alpha, beta, stable); None for a tag that isn't a version"""
    p = parse(tag)
    return (p[0], LABELS.index(p[1])) if p else None


def newest(tags):
    """The newest version among tags, None without one"""
    found = [t for t in tags if parse(t)]
    return max(found, key=key) if found else None


def name(number, label):
    """The version for a number and a label: 125-alpha, 150"""
    if label not in LABELS:
        raise ValueError("label must be one of %s, not %r" % (", ".join(LABELS), label))
    return "%d" % number if label == "stable" else "%d-%s" % (number, label)


def next_version(tags, label):
    """The version after every version among tags, with the given label"""
    numbers = [p[0] for p in map(parse, tags) if p]
    return name(max(numbers, default=0) + 1, label)


def first(tags, label=None):
    """The lowest version among tags (with that label), None without one: the first version that holds a commit"""
    found = sorted((key(t), t) for t, p in ((t, parse(t)) for t in tags) if p and (label is None or p[1] == label))
    return found[0][1] if found else None


# The files players get, as the Release workflow's push trigger names them: Lua outside tests/, the .toc, .pkgmeta and
# Media/; AllSet-Tests/ (its Lua and .toc, testers' second zip of the same version, 8 Dec 2026) among them. Changelog.lua is left out: the release writes it, so a promoted version's differs by its own heading.
ADDON_FILES = ["*.lua", "*.toc", ".pkgmeta", "Media", ":(exclude)tests", ":(exclude)Changelog.lua"]


def changed(version, head="HEAD", cwd=None):
    """The add-on files head changes since the version (a tag), sorted: empty when head is that version for players"""
    out = subprocess.run(["git", "diff", "--name-only", "refs/tags/" + version, head, "--"] + ADDON_FILES, cwd=cwd,
                         capture_output=True, text=True, check=True).stdout
    return sorted(l for l in out.splitlines() if l)


def tagged(commit, cwd=None):
    """The version that holds the commit: the lowest version tag that contains it. "no version needed" when no add-on
    file changed between the newest version before it and the commit (docs, tests, the changelog), so no release comes
    for it. None while a version is still on its way (the Release run is testing it, or failed)."""
    def tags(how):
        out = subprocess.run(["git", "tag", how, commit], cwd=cwd, capture_output=True, text=True, check=True).stdout
        return [t for t in out.split() if parse(t)]
    holding = tags("--contains")
    if holding:
        return min(holding, key=key)
    before = tags("--merged")
    if before and not changed(newest(before), commit, cwd=cwd):
        return "no version needed"
    return None


def promote(tags, played, label):
    """The alpha played becomes a stable version: the same number, no label (198-alpha becomes 198). Raises
    ValueError, with the reason in Holger's words, when it can't: not an alpha, no such version, or already out as a
    stable version. A newer version doesn't stop it (Holger, 12 Dec 2026), and neither does a newer stable version."""
    p = parse(played)
    if not p or p[1] != "alpha":
        raise ValueError("%s is not an alpha such as 198-alpha." % played)
    if label != "stable":
        raise ValueError("An alpha is promoted to stable, not %s: there are no betas (Holger, 8 Dec 2026)." % label)
    tags = [t for t in tags if parse(t)]
    if played not in tags:
        raise ValueError("There is no version %s." % played)
    target = name(p[0], label)
    if target in tags:
        raise ValueError("%s is already out, so %s can't become %s." % (target, played, target))
    return target


def reach(tags):
    """The phase a release needs so that every player who has AllSet gets it (the daily client check, Holger, 5 Dec
    2026): CurseForge players on Release get only stable versions. Stable once there is a stable version, else alpha.
    The 0.N versions don't count: 0.1, the only one without a label, came before the alpha channel and never reached
    CurseForge. The 204-beta tag never shipped and doesn't count either."""
    labels = {p[1] for p in map(parse, (t for t in tags if not t.startswith("0."))) if p}
    return "stable" if "stable" in labels else "alpha"


def main(argv):
    if argv[:1] == ["next"] and len(argv) == 2 and argv[1] in STAGES:
        print(next_version(sys.stdin.read().split(), argv[1]))
        return 0
    if argv[:1] == ["label"] and len(argv) == 2:
        p = parse(argv[1])
        if not p:
            print("%s is not a version such as 125-alpha or 150." % argv[1], file=sys.stderr)
            return 1
        print(p[1])
        return 0
    if argv[:1] == ["first"] and len(argv) <= 2 and (len(argv) == 1 or argv[1] in LABELS):
        v = first(sys.stdin.read().split(), argv[1] if len(argv) == 2 else None)
        if v:
            print(v)
        return 0
    if argv == ["reach"]:
        print(reach(sys.stdin.read().split()))
        return 0
    if argv == ["newest"]:
        v = newest(sys.stdin.read().split())
        if v:
            print(v)
        return 0
    if argv[:1] == ["promote"] and len(argv) == 3:
        try:
            print(promote(sys.stdin.read().split(), argv[1], argv[2]))
        except ValueError as e:
            print(e, file=sys.stderr)
            return 1
        return 0
    if argv[:1] == ["changed"] and len(argv) == 2:
        for f in changed(argv[1]):
            print(f)
        return 0
    if argv[:1] == ["tagged"] and len(argv) == 2:
        v = tagged(argv[1])
        if not v:
            print("No version holds %s yet." % argv[1], file=sys.stderr)
            return 1
        print(v)
        return 0
    if argv == ["filter"]:
        for t in sys.stdin.read().split():
            if parse(t):
                print(t)
        return 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
