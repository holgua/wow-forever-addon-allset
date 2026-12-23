# The daily game client check (scripts/client_check.py, run by .github/workflows/client-check.yml).
# Run by run_tests.py, which defines check() and REPO.
import importlib.util as _ilu

_spec = _ilu.spec_from_file_location("client_check", os.path.join(REPO, "scripts", "client_check.py"))
cc = _ilu.module_from_spec(_spec)
_spec.loader.exec_module(cc)

# The version service's answer, as Blizzard sends it (product wowf, 3 Dec 2026)
VERSIONS = (
    "Region!STRING:0|BuildConfig!HEX:16|CDNConfig!HEX:16|KeyRing!HEX:16|BuildId!DEC:4|VersionsName!String:0|ProductConfig!HEX:16\n"
    "## seqn = 4173202\n"
    "us|7a16decda3672d84db0d34d0784fda98|d7c85042ebbd42c5df3f9017ac0c1272||71139|1.60.1.71139|53020d32e1a25648c8e1eafd5771935f\n"
    "eu|7a16decda3672d84db0d34d0784fda98|d7c85042ebbd42c5df3f9017ac0c1272||71139|1.60.1.71139|53020d32e1a25648c8e1eafd5771935f\n"
)
check(cc.live_version(VERSIONS) == "1.60.1.71139", "client check: reads the US client version from the version service")
check(cc.live_version(VERSIONS.replace("us|", "kr|")) is None, "client check: no US row, no version")
moved = "Region!STRING:0|VersionsName!String:0|BuildId!DEC:4\nus|1.61.0.72000|72000\n"
check(cc.live_version(moved) == "1.61.0.72000", "client check: finds VersionsName by its header, wherever the column is")
check(cc.live_version("<html>Service unavailable</html>") is None and cc.live_version("") is None,
      "client check: an answer that isn't the version table gives no version")

check(cc.interface_for("1.60.1.71139") == 16001, "client check: 1.60.1 is interface 16001, as AllSet.toc says today")
check(cc.interface_for("1.61.0.72000") == 16100 and cc.interface_for("2.0.0.1") == 20000,
      "client check: 1.61.0 is 16100, 2.0.0 is 20000")
check(cc.interface_for("1.60.1") is None and cc.interface_for(None) is None and cc.interface_for("1.100.0.5") is None,
      "client check: a version it can't turn into an interface number gives none")

_toc = open(os.path.join(REPO, "AllSet.toc"), encoding="utf-8").read()
check(re.fullmatch(r"\d{5,6}", str(cc.toc_interface(_toc))),
      "client check: reads AllSet.toc's interface number (%s)" % cc.toc_interface(_toc))
check(cc.toc_interface("## Interface: 16001, 16100\n") == 16100, "client check: the highest number on a list counts")

_t, _name, _frag = cc.bump(_toc, 16100, "1.61.0")
check(cc.toc_interface(_t) == 16100, "client check: the bump writes the interface into AllSet.toc")
check(_t.replace("## Interface: 16100", "") == re.sub(r"^## Interface:.*$", "", _toc, flags=re.M),
      "client check: the bump changes nothing else in AllSet.toc")
check(_name == "interface-16100.md" and _frag == "- Works with WoW Forever 1.61.0.\n\nNotes: reread\n",
      "client check: the bump writes a changelog fragment, not CHANGELOG.md (%s: %r)" % (_name, _frag))

# "bump" on a copy of the repository's three tocs: AllSet's, AllSet-Tests' and AllSet_Bosses' get the number (23 Dec 2026)
import shutil as _sh
import tempfile as _tf

with _tf.TemporaryDirectory() as _d:
    _tocs = ["AllSet.toc", "AllSet-Tests/AllSet-Tests.toc", "AllSet_Bosses/AllSet_Bosses.toc"]
    for _p in _tocs:
        os.makedirs(os.path.dirname(os.path.join(_d, _p)), exist_ok=True)
        _sh.copy(os.path.join(REPO, _p), os.path.join(_d, _p))
    _root, cc.ROOT = cc.ROOT, _d
    _code = cc.main(["bump", "16100", "1.61.0"])
    cc.ROOT = _root
    check(_code == 0 and [cc.toc_interface(open(os.path.join(_d, _p), encoding="utf-8").read()) for _p in _tocs] == [16100] * 3
          and os.listdir(os.path.join(_d, "changes")) == ["interface-16100.md"],
          "client check: the bump writes the number into all three tocs, and the fragment")
