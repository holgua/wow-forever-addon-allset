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
