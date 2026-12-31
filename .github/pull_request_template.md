## What changes for the player

<!-- One or two sentences, in the player's words. -->

## Tests

<!-- See "Which tests a change needs" in CLAUDE.md. Tick what applies, name the tests, and say "none needed" with why for a kind that doesn't apply. -->

- [ ] **Unit**: added or updated:
- [ ] **Integration** (simulated players in `tests/run_tests.py`): added or updated:
- [ ] **Visual** (layout checks, golden images; before and after pictures for a UI change): added or updated:
- [ ] **Deleted** tests, each with why it is outdated:
- [ ] **Motion** (a panel that moves): every new row or value has its kind in `PR.ROW_MOTION` and goes through `Motion.lua` (`motion_guard.py`), with a check that it moves and lands; or none needed, why:
- [ ] **In game only**: the probe or check in `/allset-tests`, and the line on "Not covered by the tests" in docs/TESTING.md (nobody is asked to test in the game):
- [ ] Pure refactor, no change in behaviour: labelled `no-tests-needed`

The affected tests, `python tests/run_tests.py <files>`: <!-- paste the summary line, "N passed, 0 failed"; every test runs on GitHub once this is ready for review -->

## Release

- [ ] Changelog fragment `changes/<PR number>-<slug>.md` (only for a change for players), ending in `Notes: reread` after rereading `## Notes` in `AllSet.toc`; `CHANGELOG.md` and the version untouched
