"""AllSet's interface (Interface.lua, Holger, 8 Dec 2026): `_G.AllSet` is the only global AllSet makes for other code;
PR is private. Each group lists names and forwards a lookup to PR at that moment (nothing copied, nothing stale); a
name not on a list gives nil; writing into the interface is refused. The static half (the tools reach AllSet only
through it; only it may hold names AllSet doesn't use) is in layers.py.

Run alone: python tests/run_tests.py interface   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

# A full run in the fake client: a check, every window opened once, then each interface entry looked up
w = World(details_party())
w.slash(LEAD, "")
w.run(4)
g = w.g(LEAD)
c = w.clients[LEAD]
g.PR.ShowDetailsPanel(w.guid("Cira Moonwhisper"))
g.PR.ShowOwnDetailsPanel()
g.PR.ToggleBagWindow(w.guid(LEAD), 0)
g.PR.ToggleTalentWindow(w.guid(LEAD))
g.PR.ShowChangelog()
g.CharacterFrame.Show(g.CharacterFrame)
w.run(3)

entries = c.eval("""function()
    local out = {}
    for _, group in ipairs(getmetatable(AllSet)) do
        if group ~= "Version" then
            for _, name in ipairs(getmetatable(AllSet[group])) do
                local v = AllSet[group][name]
                out[#out + 1] = { group = group, name = name, isNil = v == nil, same = rawequal(v, PR[name]) }
            end
        end
    end
    return out
end""")()
entries = [dict(e.items()) for e in entries.values()]
check(len(entries) >= 80, "interface: its groups list the names AllSet offers (about 80)", len(entries))
# Nil after a full run only where AllSet's own value is nil then: the last time the game refused a message in
# restricted content (none in this run)
MAY_BE_NIL = {"lockdownAt"}
check_eq(sorted("%s.%s" % (e["group"], e["name"]) for e in entries if e["isNil"] and e["name"] not in MAY_BE_NIL), [],
         "interface: every entry answers after a full run in the fake client (none nil)")
check_eq(sorted("%s.%s" % (e["group"], e["name"]) for e in entries if not e["same"]), [],
         "interface: every entry is AllSet's own value of that moment, not a copy")

# Live: a value AllSet replaces while playing is the new one at the next lookup (a check, a window made later)
live = c.eval("""function()
    local before = AllSet.Session.check
    PR.check = { id = "x" }
    local now = AllSet.Session.check
    PR.check = before
    PR.lockdownAt = 12
    local lock = AllSet.Session.lockdownAt
    PR.lockdownAt = nil
    return now and now.id, lock, rawequal(AllSet.Session.check, before)
end""")()
check_eq(list(live), ["x", 12, True], "interface: a value AllSet replaces is forwarded new, never stale")

# Read only: writing a listed name, another name or a new group errors; a name not on a list gives nil
refused_ = c.eval("""function()
    local a = pcall(function() AllSet.Session.check = {} end)
    local b = pcall(function() AllSet.Players.Anything = 1 end)
    local d = pcall(function() AllSet.NewGroup = {} end)
    local e = pcall(function() AllSet.Version = "x" end)
    return a, b, d, e, PR.check ~= nil
end""")()
check_eq(list(refused_), [False, False, False, False, True], "interface: writing into it is refused, AllSet's values stay")
unlisted = c.eval("""function()
    return AllSet.Players.players == nil, AllSet.Session.typed == nil, AllSet.Get == nil, AllSet.Nothing == nil,
           AllSet.Version == PR.VERSION
end""")()
check_eq(list(unlisted), [True, True, True, True, True],
         "interface: a name not on a group's list gives nil (the cache's table itself, PR's other names); Version is AllSet's")

# The globals: AllSet is the interface, not PR; PR is no global in the game (the tests' handle PR comes from the mock)
glob = c.eval("""function()
    local shared = {}
    for k, v in pairs(_G) do
        if rawequal(v, PR) and k ~= "PR" then shared[#shared + 1] = k end
    end
    return rawequal(_G.AllSet, PR), #shared
end""")()
check_eq(list(glob), [False, 0], "interface: _G.AllSet is the interface, and no global holds PR")
