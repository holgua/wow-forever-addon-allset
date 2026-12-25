- **Code janitor: tests B.** No change for players. Tests 27,836 to 27,801 lines of code (-35), tests' Lua work 13,692.5 to 13,692.4 million instructions, 4,281 checks; one helper per file for the setups its checks repeated: `at_trainer` (trainer_weapons.py), `cira_log`, `logged_in` and `tip` (quests.py), `panel_open` and `phrase_hover` (readiness.py), `set_page` and `pages_named` (quest_panel.py), `_commit` (version_tests.py), `_refused` (curseforge_tests.py).
- **Code janitor, tried and dropped.** A `read` function handed to `phrase_hover`: two jobs with two kinds of answer, a `with` block now; `World.open` in place of `panel_open`: it ticks the badges first, so the checks would see another moment.

Notes: reread
