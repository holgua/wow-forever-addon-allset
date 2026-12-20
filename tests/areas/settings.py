"""The saved file (Settings.lua)

Run alone: python tests/run_tests.py settings   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

# 51. The saved file (Settings.lua, Holger, 5 Dec 2026): checked against PR.SETTINGS on load, never an error, the
# latest defaults for anything out of the ordinary
# ---------------------------------------------------------------------------
w51 = World([dict(party()[0], required=None)])
c51 = w51.clients[LEAD]
g51 = c51.globals()
P51 = g51.PR


def load51(lua_value):
    """Hand AllSet a saved file (Lua source) and load it as the game would at login"""
    c51.execute("AllSetDB = " + lua_value + "\nPR.LoadSettings()")


def setting51(key):
    return P51.Setting(key)


DEFS51 = {d.key: d for d in P51.SETTINGS.values()}
check(DEFS51 and all(d.part in ("settings", "window", "memory") for d in DEFS51.values()),
      "settings: every saved key is in one of the three parts")

# unit: each kind's check, through PR.SetSetting (false and nothing changed when it fails)
load51("nil")
check(P51.SetSetting("durabilityMin", 50) and setting51("durabilityMin") == 50
      and not P51.SetSetting("durabilityMin", 0) and not P51.SetSetting("durabilityMin", 101)
      and not P51.SetSetting("durabilityMin", 12.5) and not P51.SetSetting("durabilityMin", "50")
      and setting51("durabilityMin") == 50, "settings: a whole number 1 to 100, nothing else")
check(P51.SetSetting("minimapAngle", 90.5) and setting51("minimapAngle") == 90.5
      and not P51.SetSetting("minimapAngle", 361) and not P51.SetSetting("minimapAngle", c51.eval("0/0"))
      and not P51.SetSetting("minimapAngle", c51.eval("math.huge")), "settings: an angle 0 to 360, no NaN or infinity")
check(P51.SetSetting("characterButton", True) and setting51("characterButton") is True
      and not P51.SetSetting("characterButton", 1) and not P51.SetSetting("characterButton", "yes")
      and P51.SetSetting("characterButton", None) and setting51("characterButton") is None, "settings: a switch is true or nothing")
check(P51.SetSetting("rulesOff", c51.eval('{ durability = true, ["no-such-rule"] = true, ["has-allset"] = true }'))
      and dict(setting51("rulesOff").items()) == {"durability": True},
      "settings: only rules that can be switched off are kept")
check(not P51.SetSetting("rulesOff", c51.eval('{ ["no-such-rule"] = true }')) and dict(setting51("rulesOff").items()) == {"durability": True}
      and P51.SetSetting("rulesOff", c51.eval("{}")) and setting51("rulesOff") is None,
      "settings: a set of unknown names changes nothing; an empty one removes it")
check(P51.SetSetting("detailsPos", c51.eval("{ x = 10, y = 20, z = 'extra' }"))
      and sorted(dict(setting51("detailsPos").items()).items()) == [("x", 10), ("y", 20)]
      and not P51.SetSetting("detailsPos", c51.eval("{ x = 'a', y = 1 }")) and not P51.SetSetting("detailsPos", c51.eval("{ x = 1e9, y = 1 }")),
      "settings: a window place is x and y on the screen, nothing more")
check(P51.SetSetting("requiredAdded", c51.eval('{ "BugSack", "BugSack", 5, "", "Details" }'))
      and lua_list(setting51("requiredAdded")) == ["BugSack", "Details"], "settings: a list of folder names, no repeats")
# the party panel's focus (20 Dec 2026): "me" (the default, never saved), "none" or a player's GUID
check(setting51("partyFocus") == "me" and P51.SetSetting("partyFocus", "none") and setting51("partyFocus") == "none"
      and P51.SetSetting("partyFocus", "Player-1234-0ABCDEF1") and setting51("partyFocus") == "Player-1234-0ABCDEF1"
      and not P51.SetSetting("partyFocus", "Creature-0-1") and not P51.SetSetting("partyFocus", "Player-" + "x" * 100)
      and not P51.SetSetting("partyFocus", 5) and not P51.SetSetting("partyFocus", "")
      and setting51("partyFocus") == "Player-1234-0ABCDEF1"
      and P51.SetSetting("partyFocus", "me") and saved(g51, "partyFocus") is None,
      "settings: the party focus is me, none or a player's GUID; me, the default, is never saved")
check(P51.SetSetting("durabilityMin", 30) and saved(g51, "durabilityMin") is None and setting51("durabilityMin") == 30,
      "settings: the default value is never saved")
for k, v in [("detailsPos", "x" * 101), ("trainer", "x")]:
    check(not P51.SetSetting(k, v), "settings: %s refuses %r" % (k, v if len(str(v)) < 20 else str(v)[:20]))
err = c51.eval('select(2, pcall(PR.Setting, "noSuchKey"))')
check("no setting noSuchKey" in str(err), "settings: an undefined key is a mistake in AllSet's code, caught by the tests")

# unit: a wrong value of every type for every key: loading never raises an error and every key gets its default
BAD51 = ['"x"', "5", "-1", "1e300", "true", "false", "{}", "{ {} }", '{ x = "a" }', "{ { name = 5 } }", "0/0"]
VALID51 = {"int": ["5"], "number": ["5"], "flag": ["true"], "bool": ["true", "false"]}     # not wrong for that kind
_wrong51 = []
for key, d in DEFS51.items():
    for bad in BAD51:
        if bad in VALID51.get(d.kind, []):
            continue
        load51('{ format = 1, %s = { %s = %s } }' % (d.part, key, bad))
        if not (P51.settingsMode == "normal" and P51.SettingSource(key) == "default"):
            _wrong51.append("%s = %s (%s, %s)" % (key, bad, P51.settingsMode, P51.SettingSource(key)))
check(not _wrong51, "settings: a wrong value of every type for every key loads as the default: %r" % _wrong51)
load51('{ format = 1, settings = { durabilityMin = "50", rulesOff = 7, requiredAdded = { 5 } }, window = 3, memory = { trainer = { x = 1 } } }')
check(P51.settingsMode == "normal" and setting51("durabilityMin") == 30 and setting51("rulesOff") is None
      and sorted(dict(P51.settingsDropped.items())) == ["durabilityMin", "requiredAdded", "rulesOff", "trainer"]
      and lua_list(P51.Required()) == ["Pawn", "Questie"],
      "settings: every bad key dropped and named, the rest of AllSet works on the defaults: %r"
      % dict(P51.settingsDropped.items()))

# unit: the whole file
for raw, how in [("nil", "started empty"), ('"x"', "not a table, started empty"), ("5", "not a table, started empty"),
                 ("{}", "older format, started on the defaults"),
                 ('{ format = "x", settings = { durabilityMin = 50 } }', "older format, started on the defaults"),
                 ('{ durabilityMin = 50, requiredAddOns = { "BugSack" }, settingsReset = 1 }', "older format, started on the defaults")]:
    load51(raw)
    check(P51.settingsMode == "normal" and P51.settingsLoad == how and setting51("durabilityMin") == 30
          and lua_list(P51.Required()) == ["Pawn", "Questie"] and g51.AllSetDB.format == 1,
          "settings: %s: %s, the defaults, written as format 1 (%s)" % (raw, how, P51.settingsLoad))
load51('{ format = 1, settings = { durabilityMin = 50 }, window = { detailsPos = { x = 5, y = 6 }, debugTab = "Network", detailsCollapsed = { Bags = true } } }')
check(P51.settingsLoad == "as saved" and setting51("durabilityMin") == 50 and setting51("detailsPos").x == 5
      and "debugTab" not in dict(g51.AllSetDB.window.items()) and "detailsCollapsed" not in dict(g51.AllSetDB.window.items())
      and dict(P51.settingsDropped.items()) == {},
      "settings: the current format loads as saved; keys AllSet no longer has (the debug panel's, the closed categories) are left out quietly")

# unit: a file from a newer AllSet is read, never written
c51.execute('NEWER51 = { format = 99, settings = { durabilityMin = 50, futureKey = { 1, 2 } }, future = true }')
c51.execute("AllSetDB = NEWER51\nPR.LoadSettings()")
check(P51.settingsMode == "read-only" and P51.settingsLoad == "made by a newer AllSet (format 99)"
      and setting51("durabilityMin") == 50, "settings: a newer file: read-only, its keys AllSet knows are used")
P51.SetSetting("durabilityMin", 60)
check(setting51("durabilityMin") == 60 and c51.eval("AllSetDB == NEWER51") and g51.NEWER51.settings.durabilityMin == 50
      and g51.NEWER51.format == 99 and g51.NEWER51.future is True and g51.NEWER51.settings.futureKey[2] == 2,
      "settings: a change lasts the session, the newer file stays exactly as loaded")

# unit: steps from 1.0 on: a step that works converts, one that fails leaves the file alone and runs on the defaults
c51.execute('''PR.SETTINGS_STEPS[1] = function(f) f.settings = { durabilityMin = f.durabilityMin } end''')
load51('{ format = 0, durabilityMin = 45 }')
check(P51.settingsLoad == "converted from format 0" and setting51("durabilityMin") == 45 and P51.settingsMode == "normal",
      "settings: a step converts an older file: %s" % P51.settingsLoad)
c51.execute('''PR.SETTINGS_STEPS[1] = function(f) error("broken step") end
               OLD51 = { format = 0, durabilityMin = 45 }
               AllSetDB = OLD51
               PR.LoadSettings()
               PR.SETTINGS_STEPS[1] = nil''')
check(P51.settingsMode == "read-only" and "broken step" in P51.settingsLoad and setting51("durabilityMin") == 30
      and c51.eval("AllSetDB == OLD51 and OLD51.durabilityMin == 45 and OLD51.format == 0"),
      "settings: a step that fails: the defaults, the file untouched for a fixed AllSet: %s" % P51.settingsLoad)

# unit: only changes are saved, so a new default reaches everyone who didn't change it
load51('{ format = 1, settings = { durabilityMin = 30, requiredRemoved = { "Pawn" } } }')
check(saved(g51, "durabilityMin") is None, "settings: a saved value equal to its default isn't kept")
c51.execute('''local r = PR.DEFAULT_RULES
               for _, x in ipairs(r) do
                   if x.name == "durability" then x.settings.min = 40 end
                   if x.name == "required-addons" then x.settings.required[3] = "DBM" end
               end
               PR.SetSetting("requiredAdded", { "BugSack" })''')
check(setting51("durabilityMin") == 40 and lua_list(P51.Required()) == ["Questie", "DBM", "BugSack"],
      "settings: a new default reaches a leader who didn't change it; the add-on they took out stays out: %r"
      % lua_list(P51.Required()))
c51.execute('''for _, x in ipairs(PR.DEFAULT_RULES) do
                   if x.name == "durability" then x.settings.min = 30 end
                   if x.name == "required-addons" then x.settings.required[3] = nil end
               end''')
P51.SetRequired(c51.table_from(["Questie", "Details"]))
check(lua_list(saved(g51, "requiredRemoved")) == ["Pawn"] and lua_list(saved(g51, "requiredAdded")) == ["Details"]
      and lua_list(P51.Required()) == ["Questie", "Details"], "settings: a list the leader sets is saved as its changes")

# unit: class trainer visits older than 90 days are dropped on load
c51.execute('''local now = time()
               AllSetDB = { format = 1, memory = { trainer = {
                   ["Player-1-A"] = { at = now - 91 * 86400, level = 10, spells = {} },
                   ["Player-1-B"] = { at = now - 89 * 86400, level = 12, spells = { { name = "Fireball", level = 12, cost = 100, id = 145 },
                                                                                 { name = "Frostbolt", id = "116" }, 5 } },
                   ["Player-1-C"] = { level = 12, spells = {} } } } }
               PR.LoadSettings()''')
t51 = setting51("trainer")
sp51 = lua_list(t51["Player-1-B"].spells)
check(sorted(dict(t51.items())) == ["Player-1-B"] and len(sp51) == 2 and sp51[0].id == 145 and sp51[1].id is None,
      "settings: a visit after 90 days and one without a time are dropped, a spell that isn't one too; a spell's ID "
      "is kept, one that isn't a number dropped")

# the party panel's quest filters (Holger, 10 Dec 2026): each on or off by name, the first four on by default; an unknown
# name or a value that isn't true or false dropped; every filter off is a value of its own, kept
load51("nil")
FILTERS51 = ("classrace", "profession", "red", "grey", "continent", "zone")
check([P51.QuestFilterOn(i) for i in FILTERS51] == [True] * 4 + [False] * 2 and setting51("questFilters") is None,
      "settings: the quest filters default to the first four ticked")
check(P51.SetSetting("questFilters", c51.eval('{ red = false, zone = true, ["no-such"] = true, grey = 1 }'))
      and dict(setting51("questFilters").items()) == {"red": False, "zone": True}
      and [P51.QuestFilterOn(i) for i in FILTERS51] == [True, True, False, True, False, True],
      "settings: a quest filter is true or false by its name; an unknown name or another value is dropped")
check(not P51.SetSetting("questFilters", c51.eval('{ ["no-such"] = true }')) and setting51("questFilters").zone,
      "settings: quest filters with no name AllSet knows change nothing")
check(P51.SetSetting("questFilters", c51.eval('{ ["d:deadmines"] = true, ["d:m291"] = true, ["d:no such"] = true, other = true }'))
      and dict(setting51("questFilters").items()) == {"d:deadmines": True, "d:m291": True, "other": True}
      and P51.QuestFilterOn("d:deadmines") and not P51.QuestFilterOn("d:stockade"),
      "settings: a dungeon's line is saved by its name (d: and a key); a name with a space is dropped; an unsaved "
      "dungeon shows")
P51.SetSetting("questFilters", None)
for i in FILTERS51:
    P51.SetQuestFilter(i, False)
c51.execute("PR.LoadSettings()")
check(not any(P51.QuestFilterOn(i) for i in FILTERS51) and P51.SettingSource("questFilters") == "saved",
      "settings: every quest filter unticked is kept, after a reload too")
load51('{ format = 1, settings = { questFilters = "all" } }')
check(P51.settingsDropped["questFilters"] and P51.QuestFilterOn("red"), "settings: quest filters that aren't a table are "
      "dropped, the defaults apply")

# integration: change settings, reload: they come back the same
load51("nil")
P51.SetDurabilityMin(15)
P51.SetRuleEnabled("reagents", False)
P51.SetSetting("detailsPos", c51.eval("{ x = 300, y = 701 }"))
c51.execute("PR.LoadSettings()")
check(P51.settingsLoad == "as saved" and setting51("durabilityMin") == 15 and not P51.RuleEnabled("reagents")
      and setting51("detailsPos").x == 300, "settings: what was saved comes back after a reload")

# code check: every key the code names is defined (only Settings.lua names AllSetDB: tests/areas/layers.py)
for name in sorted(os.listdir(ADDON_DIR)):
    if name.endswith(".lua") and name != "Settings.lua":
        src = open(os.path.join(ADDON_DIR, name), encoding="utf-8").read()
        for key in re.findall(r'PR\.(?:Setting|SetSetting|SettingSource|OwnSetting|SetOwnSetting)\("(\w+)"', src) + \
                re.findall(r'(?:posKey|collapsedKey|tabKey) = "(\w+)"', src):
            check(key in DEFS51, "settings: %s names %s, which PR.SETTINGS defines" % (name, key))
