# AllSet-Tests' zip (scripts/tests_zip.py, 8 Dec 2026): built next to AllSet's by the Release workflow, the same
# version; each zip holds only its own add-on (guard 4). Run by run_tests.py, which defines check() and REPO.
import importlib.util as _ilu
import tempfile as _tf
import zipfile as _zf

_spec = _ilu.spec_from_file_location("tests_zip", os.path.join(REPO, "scripts", "tests_zip.py"))
tz = _ilu.module_from_spec(_spec)
_spec.loader.exec_module(tz)

_toc_lua = [l.strip() for l in open(os.path.join(REPO, "AllSet-Tests", "AllSet-Tests.toc"), encoding="utf-8")
            if l.strip().endswith(".lua")]
check(tz.files() == ["AllSet-Tests.toc"] + _toc_lua, "tests zip: the toc and the Lua files it names, in its order")


def _allset_zip(path, version, extra=()):
    with _zf.ZipFile(path, "w") as z:
        z.writestr("AllSet/AllSet.toc", "## Title: AllSet\n## Version: %s\n\nCore.lua\n" % version)
        z.writestr("AllSet/Core.lua", "-- Layer: wiring\n")
        for name, text in extra:
            z.writestr(name, text)


with _tf.TemporaryDirectory() as _d:
    path = tz.build("240-alpha", _d)
    check(os.path.basename(path) == "AllSet-Tests-240-alpha-forever.zip",
          "tests zip: named AllSet-Tests-<version>-forever.zip, as the install scripts look for it")
    with _zf.ZipFile(path) as z:
        names = sorted(z.namelist())
        toc = z.read("AllSet-Tests/AllSet-Tests.toc").decode()
    check(names == sorted("AllSet-Tests/" + f for f in tz.files()),
          "tests zip: one folder, AllSet-Tests/, with its toc and Lua files and nothing else", names)
    check("## Version: 240-alpha" in toc and "@project-version@" not in toc,
          "tests zip: its toc says the version, as the packager writes AllSet's")
    _good = os.path.join(_d, "AllSet-240-alpha-forever.zip")
    _allset_zip(_good, "240-alpha")
    check(tz.problems(_good, path, "240-alpha") == [], "tests zip: two good zips of one version pass the check")
    check(tz.main(["check", _good, path, "240-alpha"]) == 0, "tests zip: check exits 0 on good zips")
    check(any("doesn't say ## Version: 241-alpha" in p for p in tz.problems(_good, path, "241-alpha")),
          "tests zip: a zip of another version fails the check")
    _bad = os.path.join(_d, "bad.zip")
    _allset_zip(_bad, "240-alpha", [("AllSet/SelfTest.lua", "x"), ("AllSet-Tests/SelfTest.lua", "x"),
                                    ("AllSet/Badges.lua", "-- see /allset-tests")])
    found = tz.problems(_bad, path, "240-alpha")
    check(any("a file of AllSet-Tests'" in p for p in found) and any("outside AllSet/" in p for p in found)
          and any("names AllSet-Tests in AllSet/Badges.lua" in p for p in found),
          "tests zip: AllSet's zip with a self-test file, another folder or a file naming AllSet-Tests fails", found)
    check(any("outside AllSet/" in p for p in tz.problems(path, path, "240-alpha")),
          "tests zip: AllSet-Tests' zip in AllSet's place fails (outside AllSet/)")
    _extra = os.path.join(_d, "extra.zip")
    with _zf.ZipFile(path) as src, _zf.ZipFile(_extra, "w") as z:
        for n in src.namelist():
            z.writestr(n, src.read(n))
        z.writestr("AllSet/Core.lua", "x")
    check(any("outside AllSet-Tests/" in p for p in tz.problems(_good, _extra, "240-alpha")),
          "tests zip: AllSet-Tests' zip holding AllSet's files fails")
