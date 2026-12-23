"""AllSet-Tests' zip (the self test's add-on, for testers, 8 Dec 2026): built by the Release workflow next to AllSet's,
the same version, into the same GitHub release, never to CurseForge. And the check that each zip holds only its own
add-on (guard 4 of refine/selftest-addon/task.md): AllSet's AllSet/ and AllSet_Bosses/, the bosses' texts the game loads on
demand (23 Dec 2026), AllSet-Tests' its own folder.

Run:  python scripts/tests_zip.py build <version> [--out DIR]   DIR/AllSet-Tests/ and DIR/AllSet-Tests-<version>-forever.zip
      python scripts/tests_zip.py check <AllSet zip> <AllSet-Tests zip> <version>   fails on a file in the wrong zip

The zip holds one folder, AllSet-Tests/, with AllSet-Tests.toc (its "@project-version@" made the version, as the
packager does for AllSet's) and the Lua files it names; nothing else of the repository.
"""
import argparse
import os
import re
import shutil
import sys
import zipfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import zip_names  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FOLDER = "AllSet-Tests"
TOC = FOLDER + ".toc"
BOSSES = zip_names.BOSSES


def zip_name(version):
    return "%s-%s-forever.zip" % (FOLDER, version)


def files(src=os.path.join(ROOT, FOLDER), toc=TOC):
    """The toc and the Lua files it names, in its order"""
    out = [toc]
    for line in open(os.path.join(src, toc), encoding="utf-8"):
        f = line.strip()
        if f.endswith(".lua") and not f.startswith("#"):
            out.append(f)
    return out


def build(version, out, src=os.path.join(ROOT, FOLDER)):
    """The folder and its zip under out; returns the zip's path"""
    folder = os.path.join(out, FOLDER)
    shutil.rmtree(folder, ignore_errors=True)
    os.makedirs(folder)
    for f in files(src):
        text = open(os.path.join(src, f), encoding="utf-8").read()
        if f == TOC:
            text = text.replace("@project-version@", version)
        text = zip_names.clean(text, f)
        with open(os.path.join(folder, f), "w", encoding="utf-8", newline="\n") as fh:
            fh.write(text)
    path = os.path.join(out, zip_name(version))
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        for f in files(src):
            z.write(os.path.join(folder, f), FOLDER + "/" + f)
    return path


def problems(allset_zip, tests_zip, version):
    """What is wrong with the two zips of one release: each holds only its own add-on's folders, AllSet's no file of
    AllSet-Tests' and nothing naming it, both say the version, neither names the maintainer (scripts/zip_names.py)"""
    out = []
    for path in (allset_zip, tests_zip):
        with zipfile.ZipFile(path) as z:
            out += ["%s names the maintainer in %s, line %d (scripts/zip_names.py didn't run?)" % (n, os.path.basename(path), at)
                    for n in z.namelist() if n.endswith((".lua", ".toc", ".txt", ".md"))
                    for at in zip_names.named(z.read(n).decode("utf-8", "replace"))[:1]]
    with zipfile.ZipFile(allset_zip) as z:
        names = z.namelist()
        out += ["AllSet's zip holds %s, outside AllSet/ and %s/" % (n, BOSSES) for n in names
                if not n.startswith(("AllSet/", BOSSES + "/"))]
        want = sorted(BOSSES + "/" + f for f in files(os.path.join(ROOT, BOSSES), BOSSES + ".toc"))
        have = sorted(n for n in names if n.startswith(BOSSES + "/") and not n.endswith("/"))
        if have != want:
            out.append("AllSet's zip holds %s of %s, not %s" % (have, BOSSES, want))
        elif not re.search(r"^## Version: %s\r?$" % re.escape(version), z.read(want[0]).decode("utf-8"), re.M):
            out.append("AllSet's zip: %s.toc doesn't say ## Version: %s" % (BOSSES, version))
        theirs = set(files())
        out += ["AllSet's zip holds %s, a file of AllSet-Tests'" % n for n in names
                if n.startswith("AllSet/") and n.split("/", 1)[1] in theirs]
        out += ["AllSet's zip names AllSet-Tests in %s" % n for n in names
                if n.endswith((".lua", ".toc")) and re.search(r"AllSet-Tests|AllSetTests|allset-tests",
                                                             z.read(n).decode("utf-8", "replace"))]
        toc = z.read("AllSet/AllSet.toc").decode("utf-8") if "AllSet/AllSet.toc" in names else ""
        if not re.search(r"^## Version: %s\r?$" % re.escape(version), toc, re.M):
            out.append("AllSet's zip: AllSet.toc doesn't say ## Version: %s" % version)
    with zipfile.ZipFile(tests_zip) as z:
        names = z.namelist()
        out += ["AllSet-Tests' zip holds %s, outside AllSet-Tests/" % n for n in names if not n.startswith(FOLDER + "/")]
        want = sorted(FOLDER + "/" + f for f in files())
        if sorted(n for n in names if not n.endswith("/")) != want:
            out.append("AllSet-Tests' zip holds %s, not %s" % (sorted(names), want))
        toc = z.read(FOLDER + "/" + TOC).decode("utf-8") if FOLDER + "/" + TOC in names else ""
        if not re.search(r"^## Version: %s\r?$" % re.escape(version), toc, re.M):
            out.append("AllSet-Tests' zip: its toc doesn't say ## Version: %s" % version)
    return out


def main(argv):
    ap = argparse.ArgumentParser(description="AllSet-Tests' zip")
    sub = ap.add_subparsers(dest="cmd", required=True)
    b = sub.add_parser("build")
    b.add_argument("version")
    b.add_argument("--out", default=os.path.join(ROOT, ".release"))
    c = sub.add_parser("check")
    c.add_argument("allset_zip")
    c.add_argument("tests_zip")
    c.add_argument("version")
    a = ap.parse_args(argv)
    if a.cmd == "build":
        print(build(a.version, a.out))
        return 0
    found = problems(a.allset_zip, a.tests_zip, a.version)
    print("\n".join(found) if found else "Each zip holds only its own add-on, version %s." % a.version)
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
