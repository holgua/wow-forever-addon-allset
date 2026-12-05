"""The visual tests: every screen drawn in the test client, checked for what a player would see wrong, and written to
tests/visual/out/screens.json for tests/visual_report.py (the pictures and the golden ones)

Run alone: python tests/run_tests.py screens   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403
import visual  # noqa: E402

visual.run(globals())
