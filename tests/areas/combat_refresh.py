"""A panel open during a fight goes on after it (Holger, 10 Dec 2026: "panels don't refresh after a fight")

In an encounter the game hides other members' GUIDs, names and levels. An open details panel used to close itself when
its player's unit couldn't be found by a GUID; both panels must stay and show what changed once the fight is over.

Run alone: python tests/run_tests.py combat_refresh
"""
from harness import *  # noqa: F401,F403


def scenario(secret, panel):
    w = World(details_party())
    for m_ in w.members:
        m_["no_fps"] = m_["no_net"] = True
    w.slash(LEAD, ""); w.run(20)
    g = w.g(LEAD)
    borin = w.guid("Borin Stonehand")
    if panel == "details":
        g.PR.ShowDetailsPanel(borin); w.run(1)
        frame = g.AllSetDetailsPanel
        text = lambda: frame.head.level.text
    else:
        g.PR.ShowPartyPanel(); w.run(1)
        frame = g.AllSetPartyPanel
        text = lambda: next((c.hd.Drawn().level for c in frame.columns.values() if c.guid == borin), None)
    play(w, LEAD, 2)
    g.COMBAT = True
    g.SECRET_UNITS = secret
    w.fire(LEAD, "PLAYER_REGEN_DISABLED")
    w.members[1]["level"] = 21; w.sync_roster(frames=False)
    play(w, LEAD, 120)
    check(frame.shown, "%s panel, %r hidden: still open in the fight" % (panel, secret))
    g.COMBAT = False
    g.SECRET_UNITS = None
    w.fire(LEAD, "PLAYER_REGEN_ENABLED")
    play(w, LEAD, 3)
    check(frame.shown and str(text()).endswith("21"),
          "%s panel, %r hidden: after the fight it shows the new level: %r" % (panel, secret, text()))
    w.members[1]["level"] = 22; w.sync_roster(frames=False)
    play(w, LEAD, 2)
    check(str(text()).endswith("22"), "%s panel, %r hidden: and goes on refreshing: %r" % (panel, secret, text()))


for secret_ in (True, "names"):
    for panel_ in ("details", "party"):
        scenario(secret_, panel_)
