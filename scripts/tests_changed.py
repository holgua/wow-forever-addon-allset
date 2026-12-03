"""Fails a pull request that changes AllSet's code without touching a test.

Run by the Tests workflow on every pull request (git diff of the PR against its base); also by hand:
    python scripts/tests_changed.py origin/main
A pure refactor (no change in behaviour) opts out with the pull request label "no-tests-needed"
(the workflow passes the PR's labels in LABELS). See "Which tests a change needs" in CLAUDE.md.
"""
import os
import subprocess
import sys

OPT_OUT = "no-tests-needed"


def is_test(path):
    return path.startswith("tests/") or path.startswith("scripts/install/tests/")


def is_code(path):
    """What players get or what runs AllSet's automation: changes here need a test change."""
    if is_test(path):
        return False
    if path.endswith(".lua") or path.endswith(".toc") or path.startswith("Media/"):
        return True
    return path.startswith("scripts/") and path.endswith((".py", ".sh", ".cmd"))


def verdict(changed, labels=()):
    """(ok, message) for a pull request's changed files and its labels."""
    code = sorted(p for p in changed if is_code(p))
    tests = sorted(p for p in changed if is_test(p))
    if not code:
        return True, "No code changed: no test change needed."
    if tests:
        return True, "Code and tests changed: %s" % ", ".join(tests)
    if OPT_OUT in labels:
        return True, "Code changed without a test change; labelled %s (a refactor)." % OPT_OUT
    return False, ("Code changed without a test change:\n  %s\n"
                   "Add or update the tests for this change (unit, integration, visual: see "
                   "\"Which tests a change needs\" in CLAUDE.md), or, for a pure refactor, "
                   "label the pull request %s." % ("\n  ".join(code), OPT_OUT))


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
