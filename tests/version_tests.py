# Version numbers (scripts/version.py, run by .github/workflows/release.yml and client-check.yml, Holger, 5 Dec
# 2026): one number that only goes up, the phase as a label (125-alpha, 140-beta, 150), going on from 0.N-alpha.
# Run by run_tests.py, which defines check() and REPO.
import importlib.util as _ilu
import subprocess as _sp

_spec = _ilu.spec_from_file_location("version", os.path.join(REPO, "scripts", "version.py"))
ver = _ilu.module_from_spec(_spec)
_spec.loader.exec_module(ver)

check(ver.parse("125-alpha") == (125, "alpha") and ver.parse("140-beta") == (140, "beta") and ver.parse("150") == (150, "stable"),
      "version: 125-alpha, 140-beta and 150 are alpha, beta and stable")
check(ver.parse("0.124-alpha") == (124, "alpha") and ver.parse("0.1") == (1, "stable"),
      "version: the old 0.N-alpha versions count on the same scale (0.124-alpha is 124)")
check([ver.parse(t) for t in ("v125", "1.10", "125-rc", "125-alpha1", "nightly", "auto/interface-16100", "")] == [None] * 7,
      "version: other tags aren't versions (v125, 1.10, 125-rc, 125-alpha1, nightly)")
OLD = ["0.1", "0.2-alpha", "0.99-alpha", "0.123-alpha", "0.124-alpha", "nightly"]
check(ver.next_version(OLD, "alpha") == "125-alpha", "version: after 0.124-alpha comes 125-alpha")
check(ver.next_version(OLD + ["125-alpha", "126-alpha"], "beta") == "127-beta"
      and ver.next_version(OLD + ["125-alpha", "127-beta"], "stable") == "128"
      and ver.next_version(OLD + ["128", "129-alpha"], "alpha") == "130-alpha",
      "version: alphas, betas and stable versions take turns on one count (127-beta, 128, 130-alpha)")
check(ver.next_version([], "alpha") == "1-alpha", "version: no version yet: 1-alpha")
try:
    ver.name(5, "release")
    check(False, "version: an unknown label is refused")
except ValueError:
    check(True, "version: an unknown label is refused")


def _cli(*args, stdin=""):
    r = _sp.run([sys.executable, os.path.join(REPO, "scripts", "version.py")] + list(args), input=stdin,
                capture_output=True, text=True)
    return r.returncode, r.stdout.strip()


check(_cli("next", "beta", stdin="0.124-alpha\n125-alpha\nnightly\n") == (0, "126-beta"),
      "version: python scripts/version.py next beta reads the tags on stdin")
check(_cli("label", "150") == (0, "stable") and _cli("label", "0.124-alpha") == (0, "alpha") and _cli("label", "v2")[0] == 1,
      "version: python scripts/version.py label says the phase, and fails on a tag that isn't a version")
check(_cli("filter", stdin="0.124-alpha\nnightly\n125-alpha\nv2\n150\n") == (0, "0.124-alpha\n125-alpha\n150"),
      "version: python scripts/version.py filter keeps only the versions")

check(ver.first(["0.124-alpha", "127-beta", "125-alpha", "nightly"]) == "0.124-alpha"
      and ver.first(["130-alpha", "128", "131-beta", "129"], "stable") == "128" and ver.first(["130-alpha"], "beta") is None,
      "version: the first version among tags, or the first with a label (the version that holds a commit)")
check(ver.reach(OLD + ["125-alpha"]) == "alpha" and ver.reach(OLD + ["127-beta", "128-alpha"]) == "beta"
      and ver.reach(OLD + ["127-beta", "128", "130-alpha"]) == "stable" and ver.reach([]) == "alpha",
      "version: a release reaches every player as stable once there is a stable version, else beta, else alpha")
check(_cli("first", "stable", stdin="130-alpha\n129\n128\n") == (0, "128") and _cli("first", stdin="v2\n") == (0, "")
      and _cli("reach", stdin="0.124-alpha\n140-beta\n141-alpha\n") == (0, "beta"),
      "version: python scripts/version.py first and reach read the tags on stdin")

# Promoting (Holger, 7 Dec 2026): the version Holger played becomes a beta or stable version under the same number
check(ver.newest(["198-alpha", "197-beta", "nightly"]) == "198-alpha" and ver.newest(["198-alpha", "198-beta"]) == "198-beta"
      and ver.newest(["198-beta", "198", "198-alpha"]) == "198" and ver.newest(["v2"]) is None,
      "version: within one number, a beta is newer than its alpha and a stable version newer than both")
check(sorted(["198", "198-alpha", "199-alpha", "198-beta", "0.130-alpha"], key=ver.key)
      == ["0.130-alpha", "198-alpha", "198-beta", "198", "199-alpha"],
      "version: versions sort by number, then alpha, beta, stable")
TAGS = ["196-alpha", "197-alpha", "198-alpha", "nightly"]
check(ver.promote(TAGS, "198-alpha", "beta") == "198-beta" and ver.promote(TAGS, "198-alpha", "stable") == "198"
      and ver.promote(TAGS + ["198-beta"], "198-beta", "stable") == "198",
      "version: promoting keeps the number and changes the label (198-alpha, 198-beta, 198)")
check(ver.next_version(TAGS + ["198-beta", "198"], "alpha") == "199-alpha",
      "version: the alpha after a promoted 198 is 199-alpha")


def _refused(tags, played, label):
    try:
        ver.promote(tags, played, label)
        return None
    except ValueError as e:
        return str(e)


check(_refused(TAGS, "197-alpha", "beta") == "198-alpha is newer than 197-alpha: play 198-alpha and promote that one.",
      "version: only the newest version can be promoted, so nobody gets older code")
check(_refused(TAGS + ["199-alpha"], "198-beta", "stable") is not None and _refused(TAGS + ["198-beta", "199-alpha"], "198-beta", "stable")
      == "199-alpha is newer than 198-beta: play 199-alpha and promote that one.",
      "version: a beta can't become stable once a newer alpha is out")
check(_refused(TAGS + ["198-beta"], "198-alpha", "beta") == "198-beta is already out, so 198-alpha can't become 198-beta."
      and _refused(TAGS + ["198"], "198-alpha", "beta") is not None and _refused(TAGS + ["198"], "198-alpha", "stable") is not None,
      "version: a version already out with that label or a later one isn't made again")
check(_refused(TAGS, "200-alpha", "beta") == "There is no version 200-alpha." and _refused(TAGS, "v198", "beta") is not None
      and _refused(TAGS, "198-alpha", "alpha") is not None,
      "version: an unknown version or label is refused")
check(_cli("promote", "198-alpha", "beta", stdin="197-alpha\n198-alpha\n") == (0, "198-beta")
      and _cli("promote", "197-alpha", "beta", stdin="197-alpha\n198-alpha\n") == (1, "")
      and _cli("newest", stdin="198-alpha\n198-beta\nv2\n") == (0, "198-beta"),
      "version: python scripts/version.py promote and newest read the tags on stdin; a refused promotion fails")
check(ver.first(["198", "198-beta", "198-alpha"]) == "198-alpha",
      "version: the first version that holds a commit is the alpha when its beta and stable version share its number")

# The Release workflow promotes a version only while main's add-on files are exactly that version's
import tempfile as _tf
with _tf.TemporaryDirectory() as _d:
    def _git(*a):
        _sp.run(["git", "-c", "user.name=t", "-c", "user.email=t@t", "-c", "commit.gpgsign=false"] + list(a), cwd=_d,
                check=True, capture_output=True)

    def _write(path, text):
        os.makedirs(os.path.dirname(os.path.join(_d, path)), exist_ok=True)
        with open(os.path.join(_d, path), "w") as f:
            f.write(text)

    _git("init", "-q")
    for _f in ("Core.lua", "AllSet.toc", "Changelog.lua", "CHANGELOG.md", "docs/RELEASING.md", "tests/x.py", "Media/a.tga"):
        _write(_f, "1")
    _git("add", "-A")
    _git("commit", "-q", "-m", "one")
    _git("tag", "198-alpha")
    for _f in ("Changelog.lua", "CHANGELOG.md", "docs/RELEASING.md", "tests/x.py", "tests/y.lua"):
        _write(_f, "2")
    _git("add", "-A")
    _git("commit", "-q", "-m", "docs, tests and the changelog")
    check(ver.changed("198-alpha", cwd=_d) == [],
          "version: docs, tests, CHANGELOG.md and Changelog.lua since 198-alpha don't stop its promotion")
    _write("Core.lua", "2")
    _write("Media/a.tga", "2")
    _write("AllSet.toc", "2")
    _git("add", "-A")
    _git("commit", "-q", "-m", "an add-on change")
    check(ver.changed("198-alpha", cwd=_d) == ["AllSet.toc", "Core.lua", "Media/a.tga"],
          "version: Lua, the .toc and Media/ changed since 198-alpha stop its promotion (their alpha is on its way)")
    # The merge queue's go (Holger, 8 Dec 2026): the next pull request may merge once the last one's version is tagged
    check(ver.tagged("198-alpha^{commit}", cwd=_d) == "198-alpha", "version: tagged names the version a commit is")
    check(ver.tagged("HEAD~1", cwd=_d) == "no version needed",
          "version: tagged says a merge of docs, tests and the changelog needs no version (no release comes for it)")
    check(ver.tagged("HEAD", cwd=_d) is None, "version: tagged has no version for an add-on change still being released")
    _write("CHANGELOG.md", "3")
    _git("add", "-A")
    _git("commit", "-q", "-m", "Release 199-alpha")
    _git("tag", "199-alpha")
    _write("Core.lua", "3")
    _git("add", "-A")
    _git("commit", "-q", "-m", "a later add-on change")
    _git("tag", "200-alpha")
    check(ver.tagged("HEAD~1", cwd=_d) == "199-alpha" and ver.tagged("HEAD~2", cwd=_d) == "199-alpha",
          "version: tagged names the first version on top of a commit (its Release commit's), not a later one")
    _write("Core.lua", "4")
    _git("add", "-A")
    _git("commit", "-q", "-m", "an add-on change on its way")
    _r = [_sp.run([sys.executable, os.path.join(REPO, "scripts", "version.py"), "tagged", c], cwd=_d,
                  capture_output=True, text=True) for c in ("HEAD~1", "HEAD")]
    check((_r[0].returncode, _r[0].stdout.strip(), _r[1].returncode, _r[1].stdout) == (0, "200-alpha", 1, ""),
          "version: python scripts/version.py tagged prints the version, and fails while it is on its way")
    _write("docs/RELEASING.md", "4")
    _git("add", "-A")
    _git("commit", "-q", "-m", "docs on top of it")
    check(ver.tagged("HEAD", cwd=_d) is None,
          "version: tagged waits for a docs merge too while an add-on change before it has no version yet")
