# AllSet-Tests' zip (scripts/tests_zip.py, 8 Dec 2026): built next to AllSet's by the Release workflow, the same
# version; each zip holds only its own add-on (guard 4). Run by run_tests.py, which defines check() and REPO.
import contextlib as _cl
import importlib.util as _ilu
import io as _io
import tempfile as _tf
import zipfile as _zf

_spec = _ilu.spec_from_file_location("tests_zip", os.path.join(REPO, "scripts", "tests_zip.py"))
tz = _ilu.module_from_spec(_spec)
_spec.loader.exec_module(tz)

_toc_lua = [l.strip() for l in open(os.path.join(REPO, "AllSet-Tests", "AllSet-Tests.toc"), encoding="utf-8")
            if l.strip().endswith(".lua")]
check(tz.files() == ["AllSet-Tests.toc"] + _toc_lua, "tests zip: the toc and the Lua files it names, in its order")


def _allset_zip(path, version, extra=(), bosses="240-alpha"):
    """bosses: the version of AllSet_Bosses, the zip's second folder; None: without it"""
    with _zf.ZipFile(path, "w") as z:
        z.writestr("AllSet/AllSet.toc", "## Title: AllSet\n## Version: %s\n\nCore.lua\n" % version)
        z.writestr("AllSet/Core.lua", "-- Layer: wiring\n")
        for f in ("AllSet_Bosses.toc", "BossTexts.lua") if bosses else ():
            with open(os.path.join(REPO, "AllSet_Bosses", f), encoding="utf-8") as fh:
                z.writestr("AllSet_Bosses/" + f, tz.zip_names.clean(fh.read(), f).replace("@project-version@", bosses))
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
    # AllSet_Bosses, the bosses' texts the game loads on demand (23 Dec 2026): AllSet's zip holds the whole folder, no more
    _second = os.path.join(_d, "second.zip")
    for _what, _kw, _want in (("without the bosses' texts", dict(bosses=None), "holds [] of AllSet_Bosses"),
                              ("with them of another version", dict(bosses="239-alpha"), "AllSet_Bosses.toc doesn't say ## Version: 240-alpha"),
                              ("with another file beside them", dict(extra=[("AllSet_Bosses/More.lua", "x")]), "More.lua")):
        _allset_zip(_second, "240-alpha", **_kw)
        found = tz.problems(_second, path, "240-alpha")
        check(len(found) == 1 and _want in found[0], "tests zip: AllSet's zip %s fails the check" % _what, found)
    _bad = os.path.join(_d, "bad.zip")
    _allset_zip(_bad, "240-alpha", [("AllSet/SelfTest.lua", "x"), ("AllSet-Tests/SelfTest.lua", "x"),
                                    ("AllSet/Badges.lua", "-- see /allset-tests")])
    found = tz.problems(_bad, path, "240-alpha")
    check(any("a file of AllSet-Tests'" in p for p in found) and any("outside AllSet/" in p for p in found)
          and any("names AllSet-Tests in AllSet/Badges.lua" in p for p in found),
          "tests zip: AllSet's zip with a self-test file, another folder or a file naming AllSet-Tests fails", found)
    check(any("outside AllSet/" in p for p in tz.problems(path, path, "240-alpha")),
          "tests zip: AllSet-Tests' zip in AllSet's place fails (outside AllSet/)")
    # The maintainer's name is out of what players download (Holger, 23 Dec 2026): out of the comments, never a text
    _name = tz.zip_names.NAME
    _named = os.path.join(_d, "named.zip")
    _allset_zip(_named, "240-alpha", [("AllSet/Badges.lua", "local a = 1\n-- green (%s, 8 Dec 2026)\n" % _name)])
    found = tz.problems(_named, path, "240-alpha")
    check(len(found) == 1 and "Badges.lua" in found[0] and "line 2" in found[0],
          "zip names: a zip whose comment names the maintainer fails the check, with file and line", found)
    with _zf.ZipFile(path) as z:
        check(not any(tz.zip_names.named(z.read(n).decode()) for n in z.namelist()),
              "zip names: AllSet-Tests' zip is built without the name")
    _lua = ("-- Two states (%s, 8 Dec 2026: \"only two\"), %s's pick\n--[[ %s\n said ]]\nlocal a = \"-- %s's\" -- %s\n"
            "local b = [[ -- %s ]]" % ((_name,) * 6))
    check(tz.zip_names.clean(_lua, "a.lua") ==
          "-- Two states (8 Dec 2026: \"only two\"), the maintainer's pick\n--[[ the maintainer\n said ]]\n"
          "local a = \"-- %s's\" -- the maintainer\nlocal b = [[ -- %s ]]" % (_name, _name),
          "zip names: comments lose the name and keep their lines; a string is left as it is",
          tz.zip_names.clean(_lua, "a.lua"))
    _src = os.path.join(_d, "src")
    os.makedirs(_src)
    with open(os.path.join(_src, "a.lua"), "w", newline="") as fh:
        fh.write("local a = 1 -- %s\r\n" % _name)
    check(tz.zip_names.clean_folder(_src) == [] and open(os.path.join(_src, "a.lua"), newline="").read()
          == "local a = 1 -- the maintainer\r\n", "zip names: a folder's files are rewritten, their line ends kept")
    os.makedirs(os.path.join(_src, "AllSet_Bosses"))
    _boss = os.path.join(_src, "AllSet_Bosses", "c.lua")
    with open(_boss, "w") as fh:
        fh.write("-- %s\nlocal t = '%s'\n" % (_name, _name))
    check(tz.zip_names.clean_folder(_src) == ["AllSet_Bosses/c.lua:2"] and open(_boss).read().startswith("-- the maintainer\n"),
          "zip names: the folder of the bosses' texts in it too, a name in one of their texts found")
    os.remove(_boss)
    with open(os.path.join(_src, "b.lua"), "w") as fh:
        fh.write("print('%s')\n" % _name)
    with _cl.redirect_stdout(_io.StringIO()) as _said:
        _code = tz.zip_names.main([_src])
    check(tz.zip_names.clean_folder(_src) == ["b.lua:1"] and _code == 1 and "b.lua:1" in _said.getvalue(),
          "zip names: the name in a text players would read stops the build")
# Every file AllSet ships: the name goes, the code and the number of lines stay
_code_of = lambda t: tz.zip_names.LUA.sub(lambda m: "" if m.group(1) else m.group(0), t)
_bad = []
for _f in sorted([f for f in os.listdir(REPO) if f.endswith((".lua", ".toc"))] + ["AllSet_Bosses/AllSet_Bosses.toc", "AllSet_Bosses/BossTexts.lua"]):
    _old = open(os.path.join(REPO, _f), encoding="utf-8").read()
    _new = tz.zip_names.clean(_old, _f)
    if tz.zip_names.named(_new) or _old.count("\n") != _new.count("\n") or (_f.endswith(".lua") and _code_of(_old) != _code_of(_new)):
        _bad.append(_f)
check(not _bad, "zip names: every file AllSet ships loses the name and nothing else", _bad)

with _tf.TemporaryDirectory() as _d:
    path = tz.build("240-alpha", _d)
    _good = os.path.join(_d, "AllSet-240-alpha-forever.zip")
    _allset_zip(_good, "240-alpha")
    _extra = os.path.join(_d, "extra.zip")
    with _zf.ZipFile(path) as src, _zf.ZipFile(_extra, "w") as z:
        for n in src.namelist():
            z.writestr(n, src.read(n))
        z.writestr("AllSet/Core.lua", "x")
    check(any("outside AllSet-Tests/" in p for p in tz.problems(_good, _extra, "240-alpha")),
          "tests zip: AllSet-Tests' zip holding AllSet's files fails")
