"""Fails a pull request that changes AllSet's code without touching a test, or its UI without touching a picture.

Run by the Tests changed workflow on every finished pull request (git diff of the PR against its base); also by hand:
    python scripts/tests_changed.py origin/main
A pure refactor (no change in behaviour) opts out with the pull request label "no-tests-needed"
(the workflow passes the PR's labels in LABELS). See "Which tests a change needs" in CLAUDE.md.

UI code (an add-on file of the presentation layer that draws, CreateFrame or GameTooltip, or that makes the rows a
panel draws, PR.ModelPool) comes with a picture: a
golden picture under tests/visual/golden/ or the self test's steps and screen list in AllSet-Tests/ (Holger, 9 Dec
2026, the test coverage audit: "every change to UI comes with its self test steps and screenshots"). A UI change no
picture shows opts out with the label "no-screenshot-needed"; a pure refactor's "no-tests-needed" covers it too.
"""
import os
import subprocess
import sys

OPT_OUT = "no-tests-needed"
UI_OPT_OUT = "no-screenshot-needed"
# The bosses' texts, written from docs/dungeons/bosses.json: prose, no code (dungeon_data and boss_panel read every one)
TEXTS = "AllSet_Bosses/BossTexts.lua"
REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def is_test(path):
    return path.startswith("tests/") or path.startswith("scripts/install/tests/")


def is_code(path):
    """What players get or what runs AllSet's automation: changes here need a test change."""
    if is_test(path) or path == TEXTS:
        return False
    if path.endswith(".lua") or path.endswith(".toc") or path.startswith("Media/"):
        return True
    return path.startswith("scripts/") and path.endswith((".py", ".sh", ".cmd"))


def is_ui(path, text_of=None):
    """An add-on file that draws: AllSet's own Lua (not AllSet-Tests, not the tests) whose layer is presentation and
    that makes frames, fills the game's tooltip or makes the rows a panel draws (PR.ModelPool: DetailsRows.lua). A file
    the change deletes is none."""
    if "/" in path or not path.endswith(".lua"):
        return False
    if text_of is None:
        def text_of(p):
            try:
                with open(os.path.join(REPO, p), encoding="utf-8") as f:
                    return f.read()
            except OSError:
                return ""
    text = text_of(path)
    return text.startswith("-- Layer: presentation") and any(
        name in text for name in ("CreateFrame", "GameTooltip", "PR.ModelPool"))


def shows_ui(path):
    """A change that shows the UI: a golden picture, or the self test's steps and screen list (AllSet-Tests)"""
    return path.startswith("tests/visual/golden/") or path.startswith("AllSet-Tests/")


def verdict(changed, labels=(), text_of=None):
    """(ok, message) for a pull request's changed files and its labels."""
    code = sorted(p for p in changed if is_code(p))
    tests = sorted(p for p in changed if is_test(p))
    if not code:
        return True, "No code changed: no test change needed."
    if not tests and OPT_OUT not in labels:
        return False, ("Code changed without a test change:\n  %s\n"
                       "Add or update the tests for this change (unit, integration, visual: see "
                       "\"Which tests a change needs\" in CLAUDE.md), or, for a pure refactor, "
                       "label the pull request %s." % ("\n  ".join(code), OPT_OUT))
    ui = sorted(p for p in code if is_ui(p, text_of))
    pictures = sorted(p for p in changed if shows_ui(p))
    if ui and not pictures and OPT_OUT not in labels and UI_OPT_OUT not in labels:
        return False, ("UI code changed without a new or changed picture:\n  %s\n"
                       "Take the screens it changes (python tests/visual_report.py --update <screen>) and commit "
                       "tests/visual/golden/, or add the self test's step or screen in AllSet-Tests/ (SelfTest.lua, "
                       "Screens.lua); for a UI change no picture shows, label the pull request %s."
                       % ("\n  ".join(ui), UI_OPT_OUT))
    if not tests:
        return True, "Code changed without a test change; labelled %s (a refactor)." % OPT_OUT
    return True, "Code and tests changed: %s" % ", ".join(tests + [p for p in pictures if p not in tests])


def changed_files(base):
    out = subprocess.run(["git", "diff", "--name-only", base + "...HEAD"],
                         capture_output=True, text=True, check=True).stdout
    return [p for p in out.splitlines() if p]


if __name__ == "__main__":
    base = sys.argv[1] if len(sys.argv) > 1 else "origin/main"
    labels = [l.strip() for l in os.environ.get("LABELS", "").split(",") if l.strip()]
    ok, message = verdict(changed_files(base), labels)
    print(message)
    sys.exit(0 if ok else 1)
