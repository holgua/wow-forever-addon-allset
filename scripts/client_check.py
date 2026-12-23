"""The daily game client check (.github/workflows/client-check.yml).

Reads which WoW Forever client is live from Blizzard's version service, and when its interface number is above
the one in AllSet.toc, writes the new number into AllSet.toc with a changelog fragment, changes/interface-<number>.md
(the Release workflow puts it under the next version).

  python scripts/client_check.py check < versions.txt   prints client=, interface=, ours=, newer= (for GITHUB_OUTPUT)
  python scripts/client_check.py bump <interface> <client>   edits the three tocs, writes the changelog fragment

The version service (https://us.version.battle.net/v2/products/wowf/versions, no login) answers with a
pipe-separated table: a header such as "Region!STRING:0|BuildConfig!HEX:16|...|VersionsName!String:0|...",
"## seqn = ..." lines, then one row per region. VersionsName is the client version, such as 1.60.1.71139.
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def live_version(text, region="us"):
    """The client version in the version service's answer, for one region; None if it can't be read"""
    column = None
    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith("##"):
            continue
        cells = line.split("|")
        if column is None:
            names = [c.split("!")[0] for c in cells]
            if "Region" not in names or "VersionsName" not in names:
                return None
            column, region_col = names.index("VersionsName"), names.index("Region")
            continue
        if len(cells) > max(column, region_col) and cells[region_col] == region:
            return cells[column]
    return None


def interface_for(version):
    """The interface number of a client version: 1.60.1.71139 is 1 60 01 = 16001 (the build number doesn't count)"""
    m = re.fullmatch(r"(\d+)\.(\d+)\.(\d+)\.\d+", version or "")
    if not m or int(m.group(2)) > 99 or int(m.group(3)) > 99:
        return None
    return int(m.group(1)) * 10000 + int(m.group(2)) * 100 + int(m.group(3))


def toc_interface(toc):
    """The highest interface number on the toc's ## Interface line"""
    m = re.search(r"^## Interface:\s*(.+)$", toc, re.M)
    return max(int(n) for n in re.findall(r"\d+", m.group(1))) if m else None


def bump(toc, interface, client):
    """AllSet.toc for a new interface number, and the changelog fragment for it: (toc, fragment name, fragment)"""
    toc = re.sub(r"^## Interface:.*$", "## Interface: %d" % interface, toc, count=1, flags=re.M)
    # The Notes describe what AllSet does, which a new interface number doesn't change: reread for it too.
    fragment = "- Works with WoW Forever %s.\n\nNotes: reread\n" % client
    return toc, "interface-%d.md" % interface, fragment


def main(argv):
    if argv[:1] == ["check"]:
        client = live_version(sys.stdin.read())
        interface = interface_for(client)
        if interface is None:
            print("::error::Can't read the client version from the version service's answer (got %r)." % client)
            return 1
        ours = toc_interface(open(os.path.join(ROOT, "AllSet.toc"), encoding="utf-8").read())
        print("client=" + client.rsplit(".", 1)[0])
        print("build=" + client)
        print("interface=%d" % interface)
        print("ours=%d" % ours)
        print("newer=" + ("yes" if interface > ours else "no"))
        return 0
    if argv[:1] == ["bump"] and len(argv) == 3:
        path = os.path.join(ROOT, "AllSet.toc")
        toc, name, fragment = bump(open(path, encoding="utf-8").read(), int(argv[1]), argv[2])
        write = [(path, toc), (os.path.join(ROOT, "changes", name), fragment)]
        # AllSet-Tests' toc (the self test's add-on, 8 Dec 2026) and AllSet_Bosses' (the bosses' texts, 23 Dec 2026)
        # follow AllSet's interface number
        for other in ("AllSet-Tests", "AllSet_Bosses"):
            p = os.path.join(ROOT, other, other + ".toc")
            write.append((p, bump(open(p, encoding="utf-8").read(), int(argv[1]), argv[2])[0]))
        os.makedirs(os.path.join(ROOT, "changes"), exist_ok=True)
        for p, t in write:
            with open(p, "w", encoding="utf-8", newline="\n") as f:
                f.write(t)
        return 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
