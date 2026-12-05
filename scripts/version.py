"""AllSet's version numbers (Holger, 5 Dec 2026: one number that only goes up, the phase as a label).

A version is one number, one higher with every release, with the phase after it: 125-alpha, 140-beta, 150. The
number never starts again: alphas, betas and stable versions take turns on the same count (150, 151-alpha,
154-beta, 156). The label is all CurseForge reads: "alpha" makes an alpha file, "beta" a beta file, none a release
file. Before 5 Dec 2026 versions were 0.N-alpha (0.2-alpha on); their N counts on the same scale, so the first
single number is one higher than the last of them (0.130-alpha, then 131-alpha).

  python scripts/version.py next <alpha|beta|stable>   reads tags on stdin, prints the next version with that label
  python scripts/version.py label <version>            prints alpha, beta or stable; fails on a tag that isn't one
  python scripts/version.py filter                     reads tags on stdin, prints only the versions
"""
import re
import sys

VERSION = re.compile(r"^(?:0\.)?([0-9]+)(?:-(alpha|beta))?$")
LABELS = ("alpha", "beta", "stable")


def parse(tag):
    """(number, label) of a version tag, None for any other tag. 0.124-alpha is number 124, label alpha."""
    m = VERSION.match(tag.strip())
    if not m:
        return None
    return int(m.group(1)), m.group(2) or "stable"


def name(number, label):
    """The version for a number and a label: 125-alpha, 140-beta, 150"""
    if label not in LABELS:
        raise ValueError("label must be one of %s, not %r" % (", ".join(LABELS), label))
    return "%d" % number if label == "stable" else "%d-%s" % (number, label)


def next_version(tags, label):
    """The version after every version among tags, with the given label"""
    numbers = [p[0] for p in map(parse, tags) if p]
    return name(max(numbers, default=0) + 1, label)


def main(argv):
    if argv[:1] == ["next"] and len(argv) == 2 and argv[1] in LABELS:
        print(next_version(sys.stdin.read().split(), argv[1]))
        return 0
    if argv[:1] == ["label"] and len(argv) == 2:
        p = parse(argv[1])
        if not p:
            print("%s is not a version such as 125-alpha, 140-beta or 150." % argv[1], file=sys.stderr)
            return 1
        print(p[1])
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
