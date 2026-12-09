# The simulated party's script (scripts/simulated_party.py, refine/simulate-group, Holger, 9 Dec 2026): the four as
# the task names them, realm times turned into offsets and back, the party's facts for a fake client that keep its own,
# the file it writes read as Lua. The party living in the game: tests/areas/simulate_group.py.
# Run by run_tests.py, which defines check() and REPO.
import importlib.util as _ilu

from lupa import lua51 as _lua51

_spec = _ilu.spec_from_file_location("simulated_party", os.path.join(REPO, "scripts", "simulated_party.py"))
sp = _ilu.module_from_spec(_spec)
_spec.loader.exec_module(sp)

# The four (the task's party): Aldric a level 20 warrior tank, Maelwyn a level 19 druid healer, Brakka a hunter at the
# maximum level, Tobin a level 18 priest without AllSet, dead; first and last names, Maelwyn's long and hyphenated
_m = {m["name"]: m for m in sp.members()}
check(list(_m) == [sp.YOU] + sp.FOUR, "simulated party: you and the four, in party order %r" % list(_m))
check((_m[sp.ALDRIC]["cls"], _m[sp.ALDRIC]["level"], _m[sp.ALDRIC]["role"]) == ("WARRIOR", 20, "TANK")
      and (_m[sp.MAELWYN]["cls"], _m[sp.MAELWYN]["level"], _m[sp.MAELWYN]["role"]) == ("DRUID", 19, "HEALER")
      and (_m[sp.BRAKKA]["cls"], _m[sp.BRAKKA]["level"]) == ("HUNTER", 60)
      and (_m[sp.TOBIN]["cls"], _m[sp.TOBIN]["level"], _m[sp.TOBIN]["addon"], _m[sp.TOBIN].get("dead")) == ("PRIEST", 18, False, True),
      "simulated party: Aldric warrior 20 tank, Maelwyn druid 19 healer, Brakka hunter 60, Tobin priest 18 without AllSet, dead")
check(all(len(n.split(" ")) == 2 for n in sp.FOUR) and "-" in sp.MAELWYN.split(" ")[1],
      "simulated party: every name a first and a last name, Maelwyn's last name hyphenated")
check(len(set(sp.GUIDS.values())) == 4 and all(g.startswith("Player-") for g in sp.GUIDS.values()),
      "simulated party: four GUIDs of their own")

# Realm times: a quest's turn-in time and the Hearthstone's cooldown end become offsets from the moment, and back
_now = 1796428000
_q = "1.17.1796427415/2.17.1796427755"
_tq = sp.tokens(_q, _now, "questList")
check(_tq == "1.17.{t:-585}/2.17.{t:-245}" and sp.fill(_tq, _now) == _q and sp.fill(_tq, _now + 60) != _q,
      "simulated party: a quest's turn-in time is an offset from now, filled in again at the moment it goes in %r" % _tq)


def _b36(n):
    d, o = "0123456789abcdefghijklmnopqrstuvwxyz", ""
    while True:
        n, r = divmod(n, 36)
        o = d[r] + o
        if n == 0:
            return o


_hs = _b36((_now + 2700) // 10) + ":Stormwind City"
_th = sp.tokens(_hs, _now, "hearthstone")
check(_th == "{t36:+2700}:Stormwind City" and sp.fill(_th, _now) == _hs,
      "simulated party: the Hearthstone's cooldown end (base 36 tens) is an offset too %r" % _th)
check(sp.tokens("x.1.1796427415", _now, "quests") == "x.1.1796427415" and sp.tokens("1.2.12", _now, "questList") == "1.2.12",
      "simulated party: other rows and numbers that aren't times are left as they are")

# The party's facts for another client (an alone self test's): only what it lacks, its own kept
_L = _lua51.LuaRuntime()
_L.execute("ITEM_DB = { [4540] = { 0, 5, 1, 'its own' } }; SPELL_DB = {}; GEAR_DB = { [10399] = { 'INVTYPE_HEAD', 1 } };"
           "QUEST_TITLES = { [9] = 'its own' }; MAP_NAMES = { [1453] = 'its own' }")
_L.execute(sp.items_lua(keep=True))
_g = _L.globals()
check(_g.ITEM_DB[4540][4] == "its own" and _g.GEAR_DB[10399][1] == "INVTYPE_HEAD" and _g.QUEST_TITLES[9] == "its own"
      and _g.MAP_NAMES[1453] == "its own",
      "simulated party: kept, a client's own items, gear, quest titles and map names stay as they were")
_ids = sp.ids()
check(all(_g.ITEM_DB[i] is not None or _g.GEAR_DB[i] is not None for i in _ids["items"])
      and all(_g.SPELL_DB[i] is not None for i in _ids["spells"])
      and all(_g.QUEST_TITLES[i] is not None for i in _ids["quests"]) and all(_g.MAP_NAMES[i] for i in _ids["maps"]),
      "simulated party: kept or not, the fake client then names every item, spell, quest and map the self test asks for")

# Only spells and quests WoW Forever names (Holger's run on 265-alpha: the game named none of the talents 12300, 12303,
# 19386, 19559 and 19575); the arrows of the talent trees point at talents of the same list
check(not set(_ids["spells"]) & {12300, 12303, 19386, 19559, 19575} and 386 in _ids["quests"]
      and all(0 < t <= len(nodes) for nodes in (sp.WARRIOR_NODES, sp.DRUID_NODES, sp.HUNTER_NODES)
              for n in nodes for t in (n[6] if len(n) > 6 else [])),
      "simulated party: no talent the game doesn't know, Aldric's What Comes Around... (a title with its own ellipsis), "
      "every arrow on a talent of its tree")

# The file: Lua that sets Tests.SIMULATED_PARTY, the four with their facts, rows for the three with AllSet, changes in
# time order within one cycle
with open(sp.OUT, encoding="utf-8") as _f:
    _text = _f.read()
_L2 = _lua51.LuaRuntime()
_T = _L2.eval("{}")
_L2.eval("function(t, T) assert(loadstring(t))('AllSet-Tests', { Tests = T }) end")(_text, _T)
_P = _T.SIMULATED_PARTY
_players = list(_P.players.values())
check(_text.startswith("-- Layer: tools\n") and len(_players) == 4
      and [p.allset for p in _players] == [True, True, True, False]
      and [p.first + " " + p.last for p in _players] == sp.FOUR,
      "simulated party file: tools layer, the four, the three with AllSet")
check(all(p.rows is not None and len(p.rows) > 20 for p in _players[:3]) and _players[3].rows is None,
      "simulated party file: every row of the three with AllSet, none for Tobin")
_at = [c.at for c in _P.changes.values()]
check(len(_at) > 20 and _at == sorted(_at) and 0 < _at[0] and _at[-1] < _P.cycle,
      "simulated party file: %d changes in time order within the %d s cycle" % (len(_at), _P.cycle))
check(all((c.row is None) != (c.fact is None) and 1 <= c.who <= 4 for c in _P.changes.values()),
      "simulated party file: each change is a row or a fact of one of the four")
