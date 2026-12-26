# The pull request check that code changes come with test changes (scripts/tests_changed.py).
# Run by run_tests.py, which defines check() and REPO.
import importlib.util as _ilu

_spec = _ilu.spec_from_file_location("tests_changed", os.path.join(REPO, "scripts", "tests_changed.py"))
tc = _ilu.module_from_spec(_spec)
_spec.loader.exec_module(tc)

ok, msg = tc.verdict(["DetailsHovers.lua"])
check(not ok and "DetailsHovers.lua" in msg and "no-tests-needed" in msg,
      "tests changed: Lua code without a test change fails and names the file and the label")
check(tc.verdict(["Rules.lua", "tests/run_tests.py"])[0], "tests changed: Lua code with a test change passes")
check(tc.verdict(["Items.lua", "tests/cache_tests.py"])[0], "tests changed: any file under tests/ counts")
check(tc.verdict(["DetailsHovers.lua"], ["no-tests-needed"])[0], "tests changed: the no-tests-needed label lets a refactor through")
check(not tc.verdict(["DetailsHovers.lua"], ["documentation"])[0], "tests changed: another label doesn't")
check(tc.verdict(["CLAUDE.md", "README.md", "CHANGELOG.md", "docs/PROTOCOL.md", "changes/115-bag-window.md"])[0],
      "tests changed: documentation and changelog fragments alone need no test change")
check(tc.verdict(["docs/dungeons/bosses.json", "AllSet_Bosses/BossTexts.lua"])[0] and not tc.verdict(["AllSet_Bosses/AllSet_Bosses.toc"])[0],
      "tests changed: the bosses' texts are prose, their add-on's toc counts as code")
check(tc.verdict([".github/workflows/test.yml"])[0], "tests changed: a workflow alone needs no test change")
for p in ["AllSet.toc", "Media/AllSet.tga", "scripts/client_check.py", "scripts/install/install-allset-linux.sh"]:
    check(not tc.verdict([p])[0], "tests changed: %s counts as code" % p)
check(tc.verdict(["scripts/install/install-allset-linux.sh", "scripts/install/tests/run.sh"])[0],
      "tests changed: the install scripts' own tests count")
check(tc.verdict(["tests/mock.lua"])[0] and not tc.is_code("tests/mock.lua"),
      "tests changed: the fake client is a test file, not code")

# UI code comes with a picture (Holger, 9 Dec 2026, the test coverage audit): a presentation file that draws, changed
# with tests but no golden picture and no self test change, fails and names the file and the label
ok, msg = tc.verdict(["DetailsHovers.lua", "tests/areas/details_tab.py"])
check(not ok and "DetailsHovers.lua" in msg and "no-screenshot-needed" in msg and "visual_report.py --update" in msg,
      "tests changed: UI code with tests but no picture fails and names the file, how to take the pictures and the label")
check(tc.verdict(["DetailsHovers.lua", "tests/areas/details_tab.py", "tests/visual/golden/party-details-own.json"])[0],
      "tests changed: UI code with a golden picture changed passes")
check(tc.verdict(["PartyPanel.lua", "tests/areas/party_panel.py", "AllSet-Tests/SelfTest.lua"])[0],
      "tests changed: UI code with the self test's steps changed passes")
check(tc.verdict(["DetailsHovers.lua", "tests/areas/details_tab.py"], ["no-screenshot-needed"])[0]
      and tc.verdict(["DetailsHovers.lua"], ["no-tests-needed"])[0],
      "tests changed: no-screenshot-needed lets a UI change through that no picture shows, no-tests-needed a refactor")
check(tc.verdict(["Rules.lua", "Chat.lua", "tests/areas/readiness.py"])[0],
      "tests changed: rules and chat words draw nothing: no picture needed")
check(tc.is_ui("Mouse.lua"), "tests changed: the mouse list draws the pointer's light (15 Dec 2026): UI, a picture needed")
check(tc.is_ui("Badges.lua") and tc.is_ui("Bar.lua") and not tc.is_ui("Changelog.lua")
      and not tc.is_ui("AllSet-Tests/SelfTest.lua") and not tc.is_ui("Gone.lua"),
      "tests changed: UI files are the presentation files that draw, by their layer line; AllSet-Tests and a deleted "
      "file are not")
check(tc.is_ui("DetailsRows.lua") and tc.is_ui("DetailsHovers.lua"),
      "tests changed: the Details tab's rows are UI too, a file that takes its rows from PR.ModelPool and draws no frame "
      "itself (26 Dec 2026), and so are its hovers")
check(not tc.verdict(["New.lua", "tests/areas/x.py"], text_of=lambda p: "-- Layer: presentation\nCreateFrame('Frame')")[0],
      "tests changed: a new UI file without a picture fails too")
