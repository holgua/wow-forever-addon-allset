"""Unspent talent points, and the layers: state, rules and display apart

Run alone: python tests/run_tests.py talents   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

# 30. Unspent talent points: sent inline with the fingerprints, judged on the checker


w30 = World(talent_party())
w30.check(LEAD)
answers = [m for s_, m, _ in w30.sent if is_answer(m)]
check(any(fps_of(m).get("unspentTalentPoints") == "2" for m in answers) and any(fps_of(m).get("unspentTalentPoints") == "0" for m in answers),
      "unspent talent points travel in the answer: %r" % answers[:1])
check(not any(is_kind(m, "K", "unspentTalentPoints") for _, m, _ in w30.sent),
      "nobody asks for unspent talent points: the answer carries them")
check(w30.look(LEAD, "Cira Moonwhisper") == "notready", "2 unspent talent points: Cira is not ready")
check(w30.look(LEAD, "Borin Stonehand") == "installed", "0 unspent talent points: Borin is green")
o = w30.open(LEAD, "Cira Moonwhisper")
check(o["rows"]["Talents/Unspent talent points"].startswith("2 · network, ") and o["colors"] == {},
      "panel: Unspent talent points 2, with source and age, no colour: %r" % o["rows"]["Talents/Unspent talent points"])
o = w30.open(LEAD, "Borin Stonehand")
check(V(o, "Talents/Unspent talent points") == "0", "panel: 0")
o = w30.open(LEAD, "Dax Ironfoot")
check(V(o, "Talents/Unspent talent points") == "None", "no AllSet: the key is in the same place, None")
o = w30.open(LEAD, "Eli Dawnshade")
check(V(o, "Talents/Unspent talent points") == "None", "offline, never checked: the key is in the same place")
line = w30.prints(LEAD)[-1]
check("Not ready: Cira Moonwhisper (2 unspent talent points)." in line, "chat line: " + line)
w30.post(LEAD)
posted = [m for _, m, _ in w30.chat]
check("AllSet: Cira Moonwhisper: spend 2 unspent talent points." in posted, "post to group: %r" % posted)

# Spending points one after the other sends one message
gc = w30.g("Cira Moonwhisper")
w30.run(3)          # let the first fingerprints settle
start = len(w30.sent)
gc.UNSPENT = 1; w30.fire("Cira Moonwhisper", "TRAIT_TREE_CURRENCY_INFO_UPDATED"); w30.run(0.3)
gc.UNSPENT = 0; w30.fire("Cira Moonwhisper", "TRAIT_TREE_CURRENCY_INFO_UPDATED"); w30.run(3)
sent = [m for _, m, _ in news(w30.sent[start:])]
check(len(sent) == 1 and is_kind(sent[0], "F") and fps_of(sent[0]).get("unspentTalentPoints") == "0",
      "two points spent in a row: one F message: %r" % sent)
check(w30.look(LEAD, "Cira Moonwhisper") == "installed", "Cira spent her points: green")
check(w30.prints(LEAD)[-1] == "|cffffcc00AllSet|r: Cira Moonwhisper has AllSet.", "one chat line: " + w30.prints(LEAD)[-1])

# A level-up mid-run
gb = w30.g("Borin Stonehand")
start = len(w30.sent)
gb.UNSPENT = 1; w30.fire("Borin Stonehand", "PLAYER_LEVEL_UP", 21); w30.run(3)
sent = [m for _, m, _ in news(w30.sent[start:])]
check(len(sent) == 1 and is_kind(sent[0], "F"), "a level-up sends one message and nobody asks for a row: %r" % sent)
check(w30.look(LEAD, "Borin Stonehand") == "notready", "after a level-up: Borin is not ready")
check("Borin Stonehand has AllSet. 1 unspent talent point. " in w30.prints(LEAD)[-1], "chat: " + w30.prints(LEAD)[-1])

# The leader switches the rule off: the number stays, the judgement goes
w30.rule(LEAD, "unspent-talent-points", False)
check(w30.look(LEAD, "Borin Stonehand") == "installed", "rule off: Borin is green")
o = w30.open(LEAD, "Borin Stonehand")
check(V(o, "Talents/Unspent talent points") == "1", "rule off: the panel still shows 1")
check(dict(saved(w30.g(LEAD), "rulesOff").items()) == {"unspent-talent-points": True, **{n: True for n in NEW_RULES}},
      "the switch is saved")
w30.rule(LEAD, "unspent-talent-points", True)
check(w30.look(LEAD, "Borin Stonehand") == "notready"
      and dict(saved(w30.g(LEAD), "rulesOff").items()) == {n: True for n in NEW_RULES}, "rule on again")

# An AllSet that doesn't know the item, and a client without the talent API
p31 = talent_party()[:3]
p31[2]["no_talents"] = True
w31 = World(p31)
gb = w31.g("Borin Stonehand")
w31.clients["Borin Stonehand"].execute("for i = #AllSet.ITEMS, 1, -1 do if AllSet.ITEMS[i].name == 'unspentTalentPoints' then table.remove(AllSet.ITEMS, i) end end; AllSet.IndexItems()")
w31.check(LEAD)
o = w31.open(LEAD, "Borin Stonehand")
check(V(o, "Talents/Unspent talent points") == "Unknown, older AllSet" and w31.look(LEAD, "Borin Stonehand") == "installed",
      "an AllSet without the item: Unknown, older AllSet, not judged")
o = w31.open(LEAD, "Cira Moonwhisper")
check(V(o, "Talents/Unspent talent points") == "Unknown, the game didn't say"
      and w31.look(LEAD, "Cira Moonwhisper") == "installed", "no talent API on the client: Unknown, not judged")
check(any(fps_of(m).get("unspentTalentPoints") == "unknown-api" and ",t=?a" in m for _, m, _ in w31.sent),
      "it says unknown on the wire, and why")
cache = w31.sync(LEAD)
check("; Unknown values/Cira Moonwhisper = unspentTalentPoints · the game has no API for it; Reads and writes/"
      in cache and "Missing: Borin Stonehand (older AllSet)" in cache,
      "sync report: an unknown value with why; a player whose AllSet lacks an item isn't in sync: " + cache)
# A secret value: the reason travels with it
gc31 = w31.g(LEAD)
w31.clients[LEAD].execute("""SAVED_TREE = C_Traits.GetTreeCurrencyInfo
    C_Traits.GetTreeCurrencyInfo = function() return { { traitCurrencyID = 3820, quantity = SECRET } } end""")
_known31 = gc31.PR.OwnRow("unspentTalentPoints").value
gc31.PR.RefreshOwnRows("unspentTalentPoints")
check(gc31.PR.ITEM_BY_NAME.unspentTalentPoints.read() == "unknown-secret", "a secret talent count: read as unknown, secret")
check_all("a secret talent count after a known one: the known row is kept and held, not announced",
          kept=gc31.PR.OwnRow("unspentTalentPoints").value == _known31, held=gc31.PR.OwnRowsHeld())
w31.clients[LEAD].execute("C_Traits.GetTreeCurrencyInfo = SAVED_TREE")
gc31.PR.RefreshOwnRows("unspentTalentPoints")
# A player whose rows haven't arrived yet: not in sync, and what is still on its way
e31 = w31.g(LEAD).PR.CacheEntry(w31.guid("Cira Moonwhisper"), "equipment")
e31.fp = "xxxxxx"
cache = w31.sync(LEAD)
check("Missing: Borin Stonehand (older AllSet), Cira Moonwhisper (waiting for equipment)" in cache
      or "Missing: Cira Moonwhisper (waiting for equipment), Borin Stonehand (older AllSet)" in cache,
      "sync report: a row not here yet: waiting for it: " + cache)

# ---------------------------------------------------------------------------
# Layers: state, rules and display are separate
# ---------------------------------------------------------------------------
wl = World(addon_party(shipped=True))
gl = wl.g(LEAD)
rules = [r.name for r in gl.PR.DEFAULT_RULES.values()]
# every check that can be red has its rule, in the checks' order (red means not ready, 7 Dec 2026)
check(rules == ["has-allset", "required-addons", "framerate", "network", "unspent-talent-points", "spells-to-learn", "bags",
                "buff-food", "plain-food", "drinks", "healing-potions", "mana-potions", "pet-food", "reagents",
                "durability", "items"], "default rules, in one table: %r" % rules)
_rule = {r.name: r for r in gl.PR.DEFAULT_RULES.values()}
check(_rule["unspent-talent-points"].settings.enabled, "default rules: unspent talent points are on")
check(_rule["durability"].settings.enabled and _rule["durability"].settings.min == 30,
      "default rules: durability is on, lowest item at least 30%")
check(all(_rule[n].settings.enabled for n in NEW_RULES), "default rules: every rule a red value gained is on")
check(gl.PR.DEFAULT_RULES[1].always and list(gl.PR.DEFAULT_RULES[2].settings.required.values()) == ["Pawn", "Questie"],
      "default rules: 'has AllSet' is always on, the required add-ons list starts with Pawn and Questie")
wl.check(LEAD)
cira, dax = wl.guid("Cira Moonwhisper"), wl.guid("Dax Ironfoot")
v = gl.PR.Violation(cira, "required-addons")
check(wl.look(LEAD, "Cira Moonwhisper") == "notready"
      and v and [(x.name, x.letter) for x in v.problems.values()] == [("Pawn", "M"), ("Questie", "M")],
      "fresh install: without Pawn and Questie a player isn't ready")
wl.set_required(LEAD, []); wl.run(3.5)
check(wl.look(LEAD, "Cira Moonwhisper") == "installed" and len(list(gl.PR.Violations(cira).values())) == 0,
      "an empty list: a disabled add-on nobody requires breaks no rule")
dv = [v.rule for v in gl.PR.Violations(dax).values()]
check(dv == ["has-allset"], "an empty list: only 'has AllSet' can make a player not ready (%r)" % dv)
wl.require(LEAD, "BugSack"); wl.run(3.5)
check(gl.PR.State(cira, "party2") == "installed" and gl.PR.Look(cira, "party2") == "notready",
      "state has no judgement: Cira has AllSet; the rule adds 'not ready' on top")
v = gl.PR.Violation(cira, "required-addons")
check(v and [(x.name, x.letter) for x in v.problems.values()] == [("BugSack", "O")], "the rule names what fails")
# One required add-ons check (PR.RequiredStatus) for the rule and the details panel: AllSet first, then the list without
# repeats, the letter of each, how many are loaded
st = gl.PR.RequiredStatus(cira)
sl = [(st[i].name, st[i].letter) for i in range(1, st.n + 1)]
check(st.n == 2 and sl == [("AllSet", "L"), ("BugSack", "O")] and st.have == 1 and st[1].allset and st.row is not None
      and st.state is None, "required status: AllSet first, then the list, with the letters and how many are loaded: %r" % (sl,))
wl.set_required(LEAD, ["BugSack", "bugsack", "allset"]); wl.run(1)
st = gl.PR.RequiredStatus(cira, st)
check(st.n == 2 and st[2].name == "BugSack", "required status: a repeat, AllSet again too, counts once: %r" % st.n)
wl.set_required(LEAD, ["BugSack"])
st = gl.PR.RequiredStatus("Player-0-NOBODY")
check(st.n == 0 and st.row is None and st.have == 0, "required status: no row held, nothing counted")
check(list(gl.PR.DEFAULT_RULES[2].settings.required.values()) == ["Pawn", "Questie"]
      and list(gl.PR.Required().values()) == ["BugSack"],
      "the leader's list is saved as an override; the shipped defaults stay as they are")
ok = wl.clients[LEAD].execute("""
    local saved = {}
    local names = { "C_AddOns", "C_Map", "C_ChatInfo", "UnitExists", "UnitGUID", "UnitIsConnected", "UnitClass",
                    "UnitLevel", "UnitInRange", "UnitIsAFK", "GetNumGroupMembers", "IsInRaid", "GetTime" }
    for _, n in ipairs(names) do saved[n] = _G[n]; _G[n] = nil end
    local ok = pcall(function()
        for _, m in ipairs(ROSTER) do AllSet.Violations(m.guid) end
    end)
    for _, n in ipairs(names) do _G[n] = saved[n] end
    return ok
""")
check(ok, "rules read only the reported state: no game API, no messages, no clock")
gs = gl.PR.GameState(dax)
check((gs.zone, gs.status, gs.level, gs.role) == ("Westfall", "afk", 18, "DAMAGER"),
      "the game's view of a player is raw state: %r" % ((gs.zone, gs.status, gs.level, gs.role),))
gs = gl.PR.GameState(wl.guid("Eli Dawnshade"))
check(gs.status == "offline" and gs.zone is None, "offline: status offline, no zone")
