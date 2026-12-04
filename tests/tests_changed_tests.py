# The pull request check that code changes come with test changes (scripts/tests_changed.py).
# Run by run_tests.py, which defines check() and ADDON_DIR.
import importlib.util as _ilu

_spec = _ilu.spec_from_file_location("tests_changed", os.path.join(ADDON_DIR, "scripts", "tests_changed.py"))
tc = _ilu.module_from_spec(_spec)
_spec.loader.exec_module(tc)

ok, msg = tc.verdict(["DetailsPanel.lua"])
check(not ok and "DetailsPanel.lua" in msg and "no-tests-needed" in msg,
      "tests changed: Lua code without a test change fails and names the file and the label")
check(tc.verdict(["DetailsPanel.lua", "tests/run_tests.py"])[0], "tests changed: Lua code with a test change passes")
check(tc.verdict(["Items.lua", "tests/cache_tests.py"])[0], "tests changed: any file under tests/ counts")
check(tc.verdict(["DetailsPanel.lua"], ["no-tests-needed"])[0], "tests changed: the no-tests-needed label lets a refactor through")
check(not tc.verdict(["DetailsPanel.lua"], ["documentation"])[0], "tests changed: another label doesn't")
check(tc.verdict(["CLAUDE.md", "README.md", "CHANGELOG.md", "docs/PROTOCOL.md", "changes/115-bag-window.md"])[0],
      "tests changed: documentation and changelog fragments alone need no test change")
check(tc.verdict([".github/workflows/test.yml"])[0], "tests changed: a workflow alone needs no test change")
for p in ["AllSet.toc", "Media/NotReady.tga", "scripts/client_check.py", "scripts/install/install-allset-linux.sh"]:
    check(not tc.verdict([p])[0], "tests changed: %s counts as code" % p)
check(tc.verdict(["scripts/install/install-allset-linux.sh", "scripts/install/tests/run.sh"])[0],
      "tests changed: the install scripts' own tests count")
check(tc.verdict(["tests/mock.lua"])[0] and not tc.is_code("tests/mock.lua"),
      "tests changed: the fake client is a test file, not code")
