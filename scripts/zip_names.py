"""Takes the maintainer's name out of the comments of the Lua files and tocs players download (Holger, 23 Dec 2026: "Out
of the download only"; the repository and its commits keep it). The Release, Upload to CurseForge and Tests workflows
run it on their checkout right before the packager copies the files; scripts/tests_zip.py does the same for
AllSet-Tests' zip and fails a release whose zips still name him.

Run:  python scripts/zip_names.py [FOLDER]   rewrites the folder's add-on files (the repository's by default), and those of
                                             AllSet_Bosses in it, where a version has one (since 23 Dec 2026)

Only comments change and no line is added or removed, so an error's line number in the game is the repository's. A name
outside a comment is a text players would read: that is an error, never rewritten.
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NAME = "Holger"
BOSSES = "AllSet_Bosses"        # the bosses' texts, the second folder of AllSet's zip
# "(Holger, 8 Dec 2026)" is "(8 Dec 2026)"; elsewhere the role stands for the name
SWAPS = [(re.compile(NAME + r", (?=\d)"), ""), (re.compile(NAME), "the maintainer")]
# Lua's strings and comments, whichever starts first; a comment is the only group
LUA = re.compile(r"""(--\[(?P<c>=*)\[.*?\](?P=c)\]|--[^\n]*)|\[(?P<s>=*)\[.*?\](?P=s)\]|"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'""",
                 re.S)
TOC = re.compile(r"^(#(?!#)[^\n]*)", re.M)       # "# ..." is a toc's comment, "## Title: ..." its data


def clean(text, name):
    """The file's text without the maintainer's name in its comments"""
    def swap(m):
        out = m.group(1)
        if out is None:
            return m.group(0)
        for pattern, by in SWAPS:
            out = pattern.sub(by, out)
        return out
    return (TOC if name.endswith(".toc") else LUA).sub(swap, text)


def named(text):
    """The line numbers that hold the name"""
    return [n for n, line in enumerate(text.split("\n"), 1) if NAME.lower() in line.lower()]


def clean_folder(folder):
    """Rewrites the add-on files right in the folder and in its AllSet_Bosses; returns the lines that still hold the name"""
    left = []
    if os.path.isdir(os.path.join(folder, BOSSES)):
        left = [BOSSES + "/" + line for line in clean_folder(os.path.join(folder, BOSSES))]
    for f in sorted(os.listdir(folder)):
        if f.endswith((".lua", ".toc")):
            path = os.path.join(folder, f)
            with open(path, encoding="utf-8", newline="") as fh:
                old = fh.read()
            new = clean(old, f)
            if new != old:
                with open(path, "w", encoding="utf-8", newline="") as fh:
                    fh.write(new)
            left += ["%s:%d" % (f, n) for n in named(new)]
    return left


def main(argv):
    left = clean_folder(argv[0] if argv else ROOT)
    if left:
        print("The name stands outside a comment, where players would read it: " + ", ".join(left))
    return 1 if left else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
