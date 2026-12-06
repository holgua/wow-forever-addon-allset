"""The debug panel: alone, the tree, the cache, its columns, the Network and Changelog tabs

Run alone: python tests/run_tests.py debug_panel   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

# 31. Alone: /allset debug opens your own debug panel, the minimap button your own details panel; nothing is sent
w31 = World([dict(name=SOLO, cls="MAGE", addon=True, role="DAMAGER", level=20, map="Elwynn Forest",
                  addons={"BugSack": "disabled"}, unspent=2)])
g31 = w31.g(SOLO)
me31 = w31.guid(SOLO)




def slash_debug(w, who):
    w.slash(who, "debug")
    return w.panel(who)


o = click_minimap(w31, SOLO)
check(o is not None and o["name"] == SOLO and w31.panel(SOLO) is None,
      "alone: the minimap button opens your own details panel and not the debug panel")
w31.g(SOLO).PR.HideDetailsPanel()
o = slash_debug(w31, SOLO)
check(o is not None and o["name"] == SOLO and V(o, "Player/Name") == SOLO and V(o, "Player/Location") == "Elwynn Forest"
      and w31.details(SOLO) is None,
      "alone: /allset debug opens your own debug panel and not the details panel: %r" % (o and o["rows"],))
check(V(o, "AllSet/Version") == "1" and o["rows"]["Talents/Unspent talent points"] == "2 · local, 0 s ago"
      and G(o, "AddOns") == "AddOns: Loaded add-ons = 1 of 2; AllSet = Loaded (L); BugSack = Disabled (O)",
      "alone: your own rows, read locally: %r" % o["groups"])
w31.run(5)
check(len(w31.sent) == 0 and len(w31.chat) == 0, "alone: nothing was sent, no add-on message, no chat")
check(not any(l.endswith(": commands") for l in w31.prints(SOLO)), "/allset debug: no help printed")
w31.slash(SOLO, "help")
check(not any("/allset debug" in l for l in w31.prints(SOLO)),
      "help does not list /allset debug: %r" % w31.prints(SOLO))
w31b = World(party()[:3])
w31b.slash(LEAD, ""); w31b.run(3.5)
o = click_minimap(w31b, LEAD)
check(o is not None and o["name"] == LEAD and w31b.panel(LEAD) is None,
      "in a group: the minimap button opens your own details panel")
o = slash_debug(w31b, LEAD)
check(o is not None and o["name"] == LEAD and V(o, "Player/Name") == LEAD,
      "in a group: /allset debug with no target opens your own debug panel")
# /allset debug with someone in your group targeted: their debug panel; a target outside the group: yours
g31b = w31b.g(LEAD)
g31b.TARGET = w31b.guid("Borin Stonehand")
o = slash_debug(w31b, LEAD)
check(o is not None and o["name"] == "Borin Stonehand", "/allset debug: your target's debug panel: %r" % (o and o["name"],))
g31b.TARGET = "Creature-0-1-2-3-4-5"
o = slash_debug(w31b, LEAD)
check(o is not None and o["name"] == LEAD, "/allset debug: a target outside the group: your own debug panel")
g31b.TARGET = None

# Names: the game's own unit frames show "First Last"; UnitName may hand back the last name as a second value
w31c = World([dict(name="Thorlas Verringtan", cls="PALADIN", addon=True, splitName=True),
              dict(name="Borin Stonehand", cls="WARRIOR", addon=True)])
w31c.slash("Thorlas Verringtan", ""); w31c.run(3.5)
o = slash_debug(w31c, "Thorlas Verringtan")
check(o["name"] == "Thorlas Verringtan" and V(o, "Player/Name") == "Thorlas Verringtan"
      and w31c.g("Thorlas Verringtan").PR.Get(w31c.guid("Thorlas Verringtan"), "game.name") == "Thorlas-Verringtan",
      "the panel's name is the unit frame's (GetUnitName); the whisper name stays in the cache: %r" % o["rows"])

# 32. The panel: everything AllSet holds about the player, as a tree, plain state only
def debug_panel(w, viewer):
    return w.panel(viewer)




CATEGORIES = ["Player", "AllSet", "Talents", "Equipment", "Consumables", "Reagents", "Bags", "AddOns"]

w32 = World(talent_party())
w32.require(LEAD, "BugSack"); w32.require(LEAD, "Details")
w32.slash(LEAD, ""); w32.run(3.5)
w32.now += 130                             # the others' heartbeats (which confirm every value) don't come in between
w32.run_only(LEAD)
cira = w32.guid("Cira Moonwhisper")
g32 = w32.g(LEAD)
check(w32.open(LEAD, "Cira Moonwhisper") is not None, "Cira's panel opens")
d = open_panel(w32, LEAD, "Cira Moonwhisper")
check(len(d["groups"]) == 8 and not g32.DEBUG_TOGGLE("Cache"),
      "the Player tab has no Cache or Network category: they are tabs of their own: %r" % d["groups"][7:])
check([b.name for b in g32.AllSetDebugPanel.topTabs.values()] == ["Player", "Cache", "Network", "Settings", "Changelog"],
      "the debug panel's tabs on top: Player, Cache, Network, Settings, Changelog")
d = debug_panel(w32, LEAD)
check(d["title"] == "Cira Moonwhisper (AllSet Debug Panel)" and d["name"] == "Cira Moonwhisper",
      "panel: one headline, the player and the window: %r" % d["title"])
check([x.split(":")[0] for x in d["groups"]] == CATEGORIES, "panel: eight categories in order: %r" % [x.split(":")[0] for x in d["groups"]])
L0, N = " · local, 2 min 13 s ago", " · network, 2 min 13 s ago"
check(d["groups"][0] == ("Player: Name = Cira Moonwhisper{L}; Class = Druid{L}; Level = 19{L}; Role = Healer{L}; "
      "Location = Stormwind City{L}").replace("{L}", L0),
      "panel: Player, read from the game just now, unchanged since it entered the cache, so no write: " + d["groups"][0])
check(d["groups"][1] == ("AllSet: Version = 1{N}; Protocol Version = 3{N}").replace("{N}", N),
      "panel: AllSet, plain state, no verdict: " + d["groups"][1])
check(d["groups"][2] == ("Talents: Unspent talent points = 2{N}; Last class trainer visit = Unknown, not seen at a class "
      "trainer{N}; Spells to learn = Unknown, not seen at a class trainer{N}; Weapon skills = None{N}").replace("{N}", N),
      "panel: talents, and the class trainer not seen yet: " + d["groups"][2])
N12 = " · network, 2 min 12 s ago"     # the last rows arrive a second after the others: the send queue keeps to 1 a second
check(d["groups"][3].split("; Pawn upgrades = ")[0] == ("Equipment: Head = Gear 1 · iLvl 24 · 60 of 60 (100%){N}; Neck = Not equipped; "
      "Shoulder = Gear 3 · iLvl 20 · 50 of 50 (100%); Shirt = Not equipped; Chest = Gear 5 · iLvl 27 · 90 of 100 (90%); "
      "Waist = Gear 6 · iLvl 20 · 30 of 30 (100%); Legs = Gear 7 · iLvl 20 · 65 of 65 (100%); "
      "Feet = Gear 8 · iLvl 20 · 40 of 40 (100%); Wrist = Gear 9 · iLvl 20 · 30 of 30 (100%); "
      "Hands = Gear 10 · iLvl 20 · 30 of 30 (100%); Finger 1 = Not equipped; "
      "Finger 2 = Not equipped; Trinket 1 = Not equipped; Trinket 2 = Not equipped; Back = Not equipped; "
      "Main Hand = Gear 16 · iLvl 30 · 80 of 105 (76%); Off Hand = Not equipped; Ranged = Not equipped; "
      "Tabard = Not equipped").replace("{N}", N)
      and d["groups"][3].split("; Pawn upgrades = ")[1].startswith("No Pawn · network, "),
      "panel: equipment, every slot in order: item, item level, durability, Not equipped for an empty one: "
      + d["groups"][3])
check(d["groups"][4] == ("Consumables: Buff food = None{N}; Plain food = None{N}; Drinks = None{N}; Health potions = None{N}; "
                         "Mana potions = None{N}; Healthstones = None{N}").replace("{N}", N),
      "panel: food and drink, each kind's raw numbers (none here) with the row's source and age: " + d["groups"][4])
check(d["groups"][5] == "Reagents: Reagent = Rebirth seeds; Item IDs = 17034, 17035, 17036, 17037, 17038; "
      "Count = No spell uses it yet" + N + "; List version = 1",
      "panel: the class reagent, before Rebirth is learned: " + d["groups"][5])
check(d["groups"][6] == "Bags: Normal bags = 14 of 30 free (47%)" + N,
      "panel: one row per kind of bag, no special bags: " + d["groups"][6])
check(d["groups"][7] == "AddOns: Loaded add-ons = 2 of 3" + N12 + "; AllSet = Loaded (L); BugSack = Disabled (O); BugGrabber = Loaded (L)",
      "panel: every add-on in the game's order, with its state and letter, nothing about what's required: " + d["groups"][7])
cache = w32.cache(LEAD)
count = w32.clients[LEAD].eval("""function()
    local all, loc, net = 0, 0, 0
    for _, p in pairs(AllSet.players) do for _, e in pairs(p) do
        if e.source and e.value ~= nil then all = all + 1; if e.source == "network" then net = net + 1 else loc = loc + 1 end end
    end end
    return all, loc, net end""")()
check(cache.startswith("Cache: Values = %d · %d local, %d network; Size = " % tuple(count)),
      "panel: Cache: every value held, local and network: " + cache)
EVERY = r"(once|all at once|more than 10 a second|every [\d.]+ (s|min|h))"
COUNTED = r"[\w.]+ = (0 {n}s|1 {n} · once|\d+ {n}s · " + EVERY + ")"
SUB = lambda n: "; ".join([COUNTED.format(n=n)] * 3)
# The last write: the group's items (names, qualities, required levels, icons), looked up for Condition when the
# check's summary was made (5 Dec 2026: readiness follows Condition, which needs their levels; until then only when
# Cira's panel opened), Arin's last
check(re.search(r"; Size = \d+\.\d KB; Last update = 2 min 10 s ago · game\.items, Arin Lightbringer; "
                r"Oldest value = 2 min 13 s ago · addons, Arin Lightbringer; "
                r"Players in sync = 3 of 5 · Missing: Dax Ironfoot \(No AllSet\), Eli Dawnshade \(Offline\); "
                r"\[Unknown values\]; None = ; "
                r"\[Most read keys\]; " + SUB("read") + r"; \[Least read keys\]; " + SUB("read") +
                r"; \[Most written keys\]; " + SUB("write") + r"; \[Least written keys\]; " + SUB("write") + "$",
                cache) is not None,
      "panel: Cache: size, last and oldest write, who is in sync, unknown values, the "
      "keys read and written most and least: " + cache)
tab = w32.tab(LEAD, "Cache")
per = [int(tab["rows"]["Group table/%s/Values" % n]) for n in (LEAD, "Borin Stonehand", "Cira Moonwhisper", "Dax Ironfoot", "Eli Dawnshade")]
check(sum(per) == count[0], "panel: the Group table's values per player add up to the Summary's: %r" % per)
g32.DEBUG_TAB("Player")
def counted(c, sub):
    part = c.split("[%s]; " % sub)[1].split("; [")[0]
    return [(k, int(v.split(" ")[0])) for k, v in (x.split(" = ") for x in part.split("; "))]
for kind in ("read", "written"):
    most, least = counted(cache, "Most %s keys" % kind), counted(cache, "Least %s keys" % kind)
    check([n for _, n in most] == sorted([n for _, n in most], reverse=True)
          and [n for _, n in least] == sorted(n for _, n in least) and least[-1][1] <= most[-1][1]
          and not set(k for k, _ in most) & set(k for k, _ in least),
          "panel: the three keys %s most, most first, and least, least first, none in both: %r %r" % (kind, most, least))
check(d["colors"] == {}, "panel: no colours for pass or fail: %r" % d["colors"])
check(w32.look(LEAD, "Cira Moonwhisper") == "notready", "the rules still apply: Cira is not ready")
d = open_panel(w32, LEAD, "Dax Ironfoot")
check(d["groups"][1] == "AllSet: Version = Not installed · local, 2 min 10 s ago; Protocol Version = Unknown",
      "panel: a player without AllSet: not installed, a local conclusion: " + d["groups"][1])
head = lambda c: re.sub(r"Last update = [^;]*; ", "", c.split("; [Most read keys]")[0])
check(head(w32.cache(LEAD)) == head(cache), "panel: the Cache tab is the same in every player's panel: " + w32.cache(LEAD))
check(d["groups"][2:8] == ["Talents: Unspent talent points = None; Last class trainer visit = None; Spells to learn = None; Weapon skills = None", "Equipment: Equipped items = None",
      "Consumables: Buff food = None; Plain food = None; Health potions = None; Healthstones = None; Pet food = None",
      "Reagents: Reagent = Ammo; Item IDs = The ammo slot's item; Count = None; List version = None",
      "Bags: Normal bags = None", "AddOns: Loaded add-ons = None"],
      "panel: no talents, equipment, food, reagent, bags or add-on row: %r" % d["groups"][2:8])
d = open_panel(w32, LEAD, "Eli Dawnshade")
check(d["groups"][1] == "AllSet: Version = Unknown; Protocol Version = Unknown", "panel: offline player: " + d["groups"][1])
d = open_panel(w32, LEAD, LEAD)
check(d["groups"][1].startswith("AllSet: Version = 1 · local"), "panel: yourself, your own rows are local: " + d["groups"][1])
check(g32.PR.Get(w32.guid("Borin Stonehand"), "game.near") is None and g32.PR.Get(cira, "game.guid") is None,
      "cache: no distance and no GUID copy any more")
open_panel(w32, LEAD, "Borin Stonehand")
w32.members[1]["afk"] = True
w32.sync_roster(frames=False)
debug_panel(w32, LEAD)
check(g32.PR.Get(w32.guid("Borin Stonehand"), "game.status") == "afk", "cache: status still read, live")
open_panel(w32, LEAD, "Cira Moonwhisper")
check(debug_panel(w32, LEAD)["name"] == "Cira Moonwhisper", "panel: opening another player's panel replaces it")
# The open panel reads the game twice a second, but only a value that changed is a write
GAME_KEYS = ("game.unit", "game.name", "game.displayName", "game.class", "game.classFile", "game.level", "game.role",
             "game.zone", "game.status")
def game_writes():
    W = g32.PR.cacheWrites
    return {k: (W[k].n if W[k] else 0) for k in GAME_KEYS}
before, upd = game_writes(), g32.PR.CacheEntry(cira, "game.status").updatedAt
reads = g32.PR.cacheReads["game.status"].n
def tick(seconds):
    for _ in range(int(seconds * 2)):
        w32.now += 0.5
        w32.run_only(LEAD)
        w32.panel(LEAD)                          # the panel's twice-a-second redraw
tick(30)
check(g32.PR.cacheReads["game.status"].n > reads + 50, "cache: the open panel reads Cira's status twice a second")
check(game_writes() == before and g32.PR.CacheEntry(cira, "game.status").updatedAt == upd,
      "cache: 30 s with the panel open and nothing changing in the game write no game value: %r" % game_writes())
w32.members[2]["afk"] = True                     # no event: only the panel's next read sees it
w32.sync_roster(frames=False)
tick(1)
after = game_writes()
check(g32.PR.Get(cira, "game.status") == "afk" and after["game.status"] == before["game.status"] + 1
      and all(after[k] == before[k] for k in GAME_KEYS if k != "game.status"),
      "cache: Cira goes AFK while her panel is open: one write, of game.status only: %r" % after)
tick(30)
check(game_writes() == after, "cache: and no more while she stays AFK")
w32.members[2]["afk"] = False
w32.sync_roster(frames=False)
tick(1)
# The tree: categories and subcategories open and close like the game's Statistics tab, and stay closed
check(g32.DEBUG_TOGGLE("AddOns") and debug_panel(w32, LEAD)["groups"][7] == "AddOns (closed)",
      "panel: clicking a category bar closes it: only the bar is left")
g32.DEBUG_TAB("Cache")
check(g32.DEBUG_TOGGLE("Reads and writes/Most read keys"), "panel: Reads and writes has subcategories")
d = debug_panel(w32, LEAD)
rw = next(x for x in d["groups"] if x.startswith("Reads and writes"))
check(rw.startswith("Reads and writes: [Most read keys (closed)]; [Least read keys]; "),
      "panel: clicking a subcategory closes only that one: " + rw)
g32.DEBUG_TAB("Player")
d = debug_panel(w32, LEAD)
check([x.split(":")[0] for x in d["groups"]] == CATEGORIES[:7] + ["AddOns (closed)"],
      "panel: the other categories stay where they are")
check(dict(saved(g32, "debugCollapsed").items()) == {"AddOns": True, "Reads and writes/Most read keys": True},
      "panel: what is closed is saved: %r" % dict(saved(g32, "debugCollapsed").items()))
d = open_panel(w32, LEAD, "Borin Stonehand")
check(d["groups"][7] == "AddOns (closed)" and "[Most read keys (closed)]" in w32.cache(LEAD),
      "panel: closed stays closed for the next player")
g32.DEBUG_TOGGLE("AddOns"); g32.DEBUG_TAB("Cache"); g32.DEBUG_TOGGLE("Reads and writes/Most read keys"); g32.DEBUG_TAB("Player")
d = debug_panel(w32, LEAD)
check(d["groups"][7].startswith("AddOns: Loaded add-ons = ") and re.search(r"\[Most read keys\]; [a-z]", w32.cache(LEAD))
      and saved(g32, "debugCollapsed") is None,
      "panel: clicking again opens them")
g32.DEBUG_TAB("Cache"); g32.DEBUG_TOGGLE("Reads and writes")
check(next(x for x in debug_panel(w32, LEAD)["groups"] if x.startswith("Reads and writes")) == "Reads and writes (closed)",
      "panel: a closed category hides its subcategories")
g32.DEBUG_TOGGLE("Reads and writes")
check(saved(g32, "debugCollapsed") is None, "panel: back to how it starts, nothing saved")
g32.DEBUG_TAB("Player")
g32.PR.HideDebugPanel()
check(debug_panel(w32, LEAD) is None, "panel: closes")


# 33. The cache: every value the UI shows is read from it, with where it came from and when
w33 = World(talent_party())
w33.members[2]["addons"] = {n: "loaded" for n in ["Some-Really-Long-AddOn-Folder-Name-Number-%02d" % i for i in range(10)]}
w33.clients["Cira Moonwhisper"] = w33._client(2, "1")
w33.slash(LEAD, ""); w33.run(3.5)
g33, gc33 = w33.g(LEAD), w33.g("Cira Moonwhisper")
cira, me = w33.guid("Cira Moonwhisper"), w33.guid(LEAD)
E = g33.PR.CacheEntry
check(E(cira, "addons").source == "network" and E(cira, "unspentTalentPoints").source == "network"
      and E(cira, "allset.version").source == "network" and E(cira, "allset.state").source == "network",
      "cache: another player's rows and answer came over the network")
check(E(me, "addons").source == "local" and E(me, "allset.state").source == "local"
      and all(E(cira, k).source == "local" for k in ("game.zone", "game.status", "game.class", "game.level", "check.at")),
      "cache: your own rows, the game's view and the check are local writes")
entered = E(cira, "unspentTalentPoints").enteredAt
w33.now += 20
gc33.UNSPENT = 0; w33.fire("Cira Moonwhisper", "TRAIT_TREE_CURRENCY_INFO_UPDATED"); w33.run(3)
e = E(cira, "unspentTalentPoints")
check(e.enteredAt == entered and e.updatedAt > entered + 19 and e.value == 0 and e.source == "network",
      "cache: an F message updates the entry: entered stays, updated moves, the new value is held")
check(g33.PR.Get(cira, "unspentTalentPoints") == 0 and g33.PR.Row(cira, "unspentTalentPoints") == 0,
      "cache: PR.Get and PR.Row read the same entry")
# A row in parts: the entry says how many parts are here while it arrives
msgs = list(w33.clients["Cira Moonwhisper"].eval(
    'function() return PR.RowMessages("addons", PR.OwnRow("addons")) end')().values())
check(len(msgs) > 1, "cache: Cira's add-on row needs %d parts" % len(msgs))
g33.NOW = w33.now
g33.PR.players[cira].addons.fp = None          # as if it hadn't arrived yet: parts of a row held are ignored
g33.FIRE("CHAT_MSG_ADDON", "AllSet", msgs[0], "WHISPER", "Cira Moonwhisper")
check((g33.PR.PartsArriving(cira, "addons", E(cira, "addons").heard) or (None, None))[:2] == (1, len(msgs)),
      "cache: 1 part of %d here" % len(msgs))
check(g33.PR.RowsArriving() == 1, "cache: one row arriving")
for m_ in msgs[1:]:
    g33.FIRE("CHAT_MSG_ADDON", "AllSet", m_, "WHISPER", "Cira Moonwhisper")
check(g33.PR.PartsArriving(cira, "addons", E(cira, "addons").heard) is None and g33.PR.RowsArriving() == 0,
      "cache: the whole row arrived, no parts left")
open_debug_panel(w33, LEAD, "Cira Moonwhisper")
d = w33.panel(LEAD)
# Reads and writes are counted per key, all players together; working out the Cache category doesn't count
R, W = g33.PR.cacheReads, g33.PR.cacheWrites
g33.NOW = w33.now
g33.PR.Put(cira, "test.key", 1, "local")
first = W["test.key"].first
g33.NOW = w33.now + 30; g33.PR.Put(cira, "test.key", 2, "local")
g33.NOW = w33.now + 60; g33.PR.Put(me, "test.key", 3, "local")
g33.PR.Get(cira, "test.key"); g33.PR.Get(me, "test.key")
check(W["test.key"].n == 3 and W["test.key"].first == first == w33.now and R["test.key"].n == 2,
      "cache: 3 writes and 2 reads of one key, both players together")
reads = {k: R[k].n for k in R}
g33.NOW = w33.now + 90
cache = w33.cache(LEAD)
d = w33.panel(LEAD)
check(R["test.key"].n == 2 and g33.PR.countReads, "panel: working out the Cache tab reads nothing that counts")
check("test.key = 3 writes · every 30 s" in cache or "test.key" not in cache.split("[Most written keys]")[1],
      "panel: how often a key is written, on average since the first write: " + cache)
g33.PR.players[cira]["test.key"] = None; g33.PR.players[me]["test.key"] = None
g33.NOW = w33.now
check(re.fullmatch(r"AllSet: Version = 1 · network, \d+ s ago; Protocol Version = 3 · network, \d+ s ago", d["groups"][1]) is not None,
      "debug panel: every AllSet value carries its source and age: " + d["groups"][1])
# The rule: the panel and the rules read nothing but the cache
w33.g(LEAD).PR.HideDebugPanel()
ok, err = w33.clients[LEAD].execute("""
    local names = { "C_Map", "C_AddOns", "C_ChatInfo", "C_ClassTalents", "C_Traits", "UnitExists", "UnitGUID",
                    "UnitIsConnected", "UnitClass", "UnitLevel", "UnitName", "UnitGroupRolesAssigned",
                    "UnitDistanceSquared", "UnitIsAFK", "UnitIsDND", "UnitIsDead", "UnitIsGhost", "UnitIsUnit",
                    "UnitInRange", "GetNumGroupMembers", "GetNumSubgroupMembers", "IsInRaid", "IsInGroup",
                    "C_Container", "C_Item", "GetInventoryItemID", "GetInventoryItemDurability" }
    local saved = {}
    for _, n in ipairs(names) do saved[n] = _G[n]; _G[n] = nil end
    local ok, err = pcall(function()
        for _, m in ipairs(ROSTER) do
            assert(AllSet.DebugPanelModel(m.guid), "debug panel model")
            AllSet.Violations(m.guid); AllSet.Look(m.guid); AllSet.GameState(m.guid)
        end
        AllSet.Summary(AllSet.check.roster)
    end)
    for _, n in ipairs(names) do _G[n] = saved[n] end
    return ok, err
""")
check(ok, "the rule: the panel, the rules and the summary read only the cache, no game API (%s)" % err)

# ---------------------------------------------------------------------------
# 45. The panel in columns: as few as fit the screen's height, as many as fit its width; it can be moved
# ---------------------------------------------------------------------------
w45 = World(party())
w45.slash(LEAD, ""); w45.run(3.5)
g45 = w45.g(LEAD)
p45 = g45.AllSetDebugPanel


def layout(w, viewer):
    """Each drawn category, row and subcategory: (kind, column x, top y, height), plus the panel's column count"""
    g = w.g(viewer)
    g.NOW = w.now
    g.PR.RefreshDebugPanel()
    f = g.AllSetDebugPanel
    out = []
    for i in range(1, f.drawnCount + 1):
        d = f.drawn[i]
        if d.kind == "row":
            h = max(d.obj.key.GetStringHeight(d.obj.key), d.obj.value.GetStringHeight(d.obj.value))
            gr = d.obj["graph"]
            if gr and gr.shown:
                h = gr.h + 4 + gr.caption.GetStringHeight(gr.caption)
            out.append((d.kind, d.col, -d.obj.key.y, h, d.obj.key.x, d.obj.value.x))
        else:
            out.append((d.kind, d.col, -d.obj.y, d.obj.h, d.obj.x, None))
    return out, f.columns


def no_overlap(items):
    by_col = {}
    for kind, col, top, h, _, _ in items:
        by_col.setdefault(col, []).append((top, top + h))
    for spans in by_col.values():
        spans.sort()
        for a, b in zip(spans, spans[1:]):
            if b[0] < a[1]:
                return False
    return True


g45.PR.ShowDebugPanel(w45.guid("Cira Moonwhisper"))
items, cols = layout(w45, LEAD)
cols_open = cols
check(cols >= 2, "panel: with every category open on a 1600x900 screen, more than one column (%d)" % cols)
check(no_overlap(items), "panel: nothing in a column overlaps")
tallest = max(top + h for _, _, top, h, _, _ in items)
check(p45.h <= 900 - 40 and tallest <= p45.h, "panel: no taller than the screen, %d of %d" % (p45.h, 900 - 40))
check(p45.w == cols * 482 + (cols - 1) * 16 + 24, "panel: as wide as its columns (%d)" % p45.w)
# The Network tab: its categories in columns too
g45.DEBUG_TAB("Network")
items, cols = layout(w45, LEAD)
check(no_overlap(items) and p45.w == cols * 482 + (cols - 1) * 16 + 24, "panel: the Network tab in %d columns" % cols)
# The Cache tab: the Group table across the window, as wide as its columns, the other categories in columns below it
g45.DEBUG_TAB("Cache")
items, cols = layout(w45, LEAD)
grid = next(x for x in items if x[0] == "grid")
gf = g45.AllSetDebugPanel.grids[1]
cats = [x for x in items if x[0] == "cat"]
check(grid[1] == 0 and p45.w == max(gf.w, cols * 482 + (cols - 1) * 16) + 24 and gf.w > 482,
      "panel: the Group table takes the window's width (%d of %d)" % (gf.w, p45.w))
check(cats[0][2] < grid[2] and all(c[2] >= grid[2] + grid[3] for c in cats[2:])
      and cols == max(1, int(gf.w / 498 + 0.5))
      and len({x[1] for x in items if x[2] >= grid[2] + grid[3]}) == min(cols, 2),
      "panel: the Summary above the table, Unknown values and Reads and writes below it, in about as many columns as "
      "fit under it (%d): %r" % (cols, cats))
check(no_overlap([x for x in items if x[0] != "grid"]), "panel: nothing below the table overlaps")
g45.UIParent.h, g45.UIParent.w = 500, 3200          # a short, wide screen: Reads and writes is taller than the room left
short = [x for x in layout(w45, LEAD)[0] if x[2] > grid[2]]
check(any(kind == "sub" and top == short[0][2] for kind, _, top, *_ in short),
      "panel: a long category (Reads and writes) goes on in the next column at a subcategory, instead of scrolling")
first_sub = [k for k, *_ in short].index("sub")
bar = max(i for i in range(first_sub) if short[i][0] == "cat")
check(short[first_sub][1] == short[bar][1] and all(short[i][1] == short[bar][1] for i in range(bar, first_sub)),
      "panel: the category's bar, its rows and the first subcategory stay together")
g45.DEBUG_TAB("Player")
g45.UIParent.h, g45.UIParent.w = 900, 1600
items, cols = layout(w45, LEAD)
order = [col for kind, col, *_ in items if kind == "cat"]
check(order == sorted(order), "panel: categories keep their order, column by column: %r" % order)
keys = {x for kind, col, _, _, x, _ in items if kind == "row"}
check(keys == {c + 30 for k, c, *_ in items}, 
      "panel: one key column per column: %r" % sorted(keys))
check(all(v == col + 482 - 8 for kind, col, _, _, _, v in items if kind == "row"), "panel: values end at the column's right edge")
d = w45.panel(LEAD)
check(V(d, "Bags/Normal bags") is not None and all(
    g45.AllSetDebugPanel.drawn[i].obj.value.GetStringHeight(g45.AllSetDebugPanel.drawn[i].obj.value) == 12
    for i in range(1, g45.AllSetDebugPanel.drawnCount + 1)
    if g45.AllSetDebugPanel.drawn[i].kind == "row" and g45.AllSetDebugPanel.drawn[i].path in ("Player", "Bags")),
      "panel: Player and Bags values with source and age each stay on one line: %r"
      % [(V and d["rows"].get(k)) for k in d["rows"] if k.split("/")[0] in ("Player", "Bags")])
# A tall screen: one column; a small one: as many as the width allows, then it scrolls
g45.UIParent.h = 4000
check(layout(w45, LEAD)[1] == 1, "panel: a screen tall enough: one column")
g45.UIParent.h = 400
g45.UIParent.w = 1100
items, cols = layout(w45, LEAD)
check(cols == 2 and no_overlap(items) and p45.h == 400 - 40, "panel: a small screen: two columns fit its width, it scrolls")
g45.UIParent.h, g45.UIParent.w = 900, 1600
# Closing categories makes it narrower again
g45.DEBUG_TOGGLE("AddOns"); g45.DEBUG_TOGGLE("Equipment")
closed_cols = layout(w45, LEAD)[1]
check(closed_cols < cols_open, "panel: fewer columns with categories closed (%d, open %d)" % (closed_cols, cols_open))
g45.DEBUG_TOGGLE("AddOns"); g45.DEBUG_TOGGLE("Equipment")

# Moving it: dragged by its title, it stays where it was left, for every player and after a reload
check(p45.sc.OnDragStart is not None and p45.sc.OnDragStop is not None, "panel: can be dragged")
p45.left, p45.top = 300.4, 700.6
p45.sc.OnDragStop(p45)
check(saved(g45, "debugPos").x == 300 and saved(g45, "debugPos").y == 701, "panel: where it was dropped is saved")
g45.PR.HideDebugPanel()
w45.open(LEAD, "Borin Stonehand")
check(p45.point == "TOPLEFT" and p45.relPoint == "BOTTOMLEFT" and (p45.x, p45.y) == (300, 701),
      "panel: opens where it was left, not next to what was clicked")

# 46. The Network category: this client's add-on messages, the same for every player's panel, closed at first
# ---------------------------------------------------------------------------
w46 = World(party())
g46 = w46.g(LEAD)
w46.slash(LEAD, ""); w46.run(10)
open_panel(w46, LEAD, "Borin Stonehand")
check(all("Network" not in x for x in debug_panel(w46, LEAD)["groups"]), "network: not on the Player tab")
d46 = w46.tab(LEAD, "Network")
check(saved(g46, "debugTab") == "Network", "network: the tab shown is kept")
# After a reload the debug panel opens on that tab again (the saved tab is read only while the panel has none: the
# fake client handed back a no-op function for the unset field until 5 Dec 2026, so this was never run)
_m46 = party()
_m46[0]["saved_window"] = {"debugTab": "Network"}
w46r = World(_m46)
w46r.slash(LEAD, ""); w46r.run(10)
open_panel(w46r, LEAD, "Borin Stonehand")
_d46r = debug_panel(w46r, LEAD)
check(w46r.g(LEAD).AllSetDebugPanel.topTab == "Network" and _d46r["groups"][0].startswith("Now:"),
      "network: after a reload the debug panel opens on the tab kept (%r)" % (_d46r["groups"][:1],))
# The fake client is as strict as the game: a widget has only its type's methods, and a field nobody set is nil
_gf = w46r.g(LEAD)
_f46, _b46 = _gf.CreateFrame("Frame"), _gf.CreateFrame("Button")
_t46, _s46 = _f46.CreateTexture(_f46), _f46.CreateFontString(_f46)
check(_f46.NoSuchMethod is None and _f46.topTab is None and _t46.tex is None,
      "fake client: an unknown method or a field nobody set is nil, not a no-op function")
check(_b46.RegisterForClicks is not None and _f46.RegisterForClicks is None and _f46.SetFrameStrata is not None
      and _t46.SetFrameStrata is None and _s46.SetWordWrap is not None and _t46.SetWordWrap is None,
      "fake client: each game method only on the widget types that have it")
check(_t46.GetVertexColor(_t46) == (1, 1, 1) and _f46.GetEffectiveScale(_f46) == 1,
      "fake client: GetVertexColor and GetEffectiveScale answer as the game does")
_heard46 = w46r.clients[LEAD].execute("""local b, n = CreateFrame("Button", "FakeClientCheckButton"), 0
    b:RegisterEvent("FAKE_CLIENT_EVENT"); b:SetScript("OnEvent", function() n = n + 1 end)
    FIRE("FAKE_CLIENT_EVENT"); return n""")
check(_heard46 == 1, "fake client: a named Button hears the events it registered, as in the game")
net = "; ".join(d46["groups"])
check(re.match(r"Now: Combat = .*; Last lockdown = .*; Allowance = .*; Waiting to send = .*; Channel = .*; "
               r"Last check: Check = .*; Started by = .*; Players = .*; Answers = .*; Status = .*; "
               r"Traffic: \[Load, last minute\];  = graph · .*; Messages = .*; Rows = .*; Traffic = .*; Average row = .*; "
               r"Busiest second = .*; "
               r"Messages: \[Response time\]; Answer = .*; Row = .*; \[Problems\]; Throttled = .*; Dropped = .*; "
               r"Open asks = .*; Rows arriving = .*; Rows given up = .*; \[Largest messages\]; .*$", net) is not None,
      "network: Now, Last check, Traffic and Messages with their rows, in order: " + net)
NET46 = {"Load, last minute": "Traffic/", "Response time": "Messages/", "Problems": "Messages/"}
def R46(key):
    if key == "Problems/Waiting to send":
        return d46["rows"]["Now/Waiting to send"]
    return d46["rows"][NET46.get(key.split("/")[0], "") + key]
check([R46("Now/" + k) for k in ("Combat", "Last lockdown", "Channel")] == ["Not in combat", "None", "PARTY"]
      and re.match(r"^\d+ of 10 messages \(expected, not measured on Forever\)$", R46("Now/Allowance")),
      "network: now: not in combat, never refused for lockdown, the allowance AllSet expects, the channel: " + net)
check(re.match(r"^\d+ · 1\d s ago$", R46("Last check/Check")) and R46("Last check/Started by") == "This client, /allset"
      and R46("Last check/Players") == "5 · 1 offline" and R46("Last check/Status") == "Done"
      and R46("Last check/Answers") == "3 of 4 · no answer: Dax Ironfoot",
      "network: the last check: its id and age, who started it, players, answers, done: %r"
      % [R46("Last check/" + k) for k in ("Check", "Started by", "Players", "Answers", "Status")])
graph = d46["bars"]["Traffic/Load, last minute/graph"]
check(len(graph["up"]) == 60 and len(graph["down"]) == 60 and sum(graph["up"].values()) > 0
      and sum(graph["down"].values()) > 0 and max(list(graph["up"].values()) + list(graph["down"].values())) == 30,
      "network: the last minute second by second, sent above the line, received below, the busiest second full height")
sent_now = w46.clients[LEAD].eval("function() local u, d = {}, {} AllSet.NetSeconds(u, d) local a, b = 0, 0 "
                                 "for i = 1, 60 do a, b = math.max(a, u[i]), math.max(b, d[i]) end return a, b end")()
check(R46("Load, last minute/Busiest second") == "%d sent · %d received" % tuple(sent_now),
      "network: the busiest second: " + R46("Load, last minute/Busiest second"))
# Load: counted on this client, the echo of its own group messages not counted as received
mine = [x for x in w46.sent if x[0] == LEAD]
load = w46.clients[LEAD].eval("function() local t = AllSet.NetLoad({}) return t.seconds, t.sent, t.received, t.rowsSent, t.rowsReceived end")()
check(load[1] == len(mine) and load[1] > 0, "network: every message this client sent is counted (%d of %d)" % (load[1], len(mine)))
lasts = [m for snd, m, ch in w46.sent if snd != LEAD and is_kind(m, "I") and re.search(r";(\d+)/\1;", m)]
own_lasts = [m for snd, m, ch in w46.sent if snd == LEAD and is_kind(m, "I") and re.search(r";(\d+)/\1;", m)]
check(load[4] == len(lasts) and load[4] > 0 and load[3] == len(own_lasts),
      "network: whole rows received and sent are counted once each (%d received, %d last parts, %d sent)"
      % (load[4], len(lasts), load[3]))
others = [m for snd, m, ch in w46.sent if snd != LEAD and not is_kind(m, "I")]
check(load[2] == len(others) + len([m for snd, m, ch in w46.sent if snd != LEAD and is_kind(m, "I")]),
      "network: every message from the others is counted as received, the echo of our own isn't (%d)" % load[2])
check(R46("Load, last minute/Messages").endswith("/s received") and re.match(r"^[\d.]+/s sent · [\d.]+/s received$",
      R46("Load, last minute/Messages")), "network: messages per second: " + R46("Load, last minute/Messages"))
check(re.match(r"^[\d.]+/s sent · [\d.]+/s received$", R46("Load, last minute/Rows")), "network: rows: " + R46("Load, last minute/Rows"))
check(re.match(r"^[\d.]+ KB/s sent · [\d.]+ KB/s received$", R46("Load, last minute/Traffic")),
      "network: traffic: " + R46("Load, last minute/Traffic"))
check(re.match(r"^\d+ bytes$", R46("Load, last minute/Average row")), "network: average row: " + R46("Load, last minute/Average row"))
# Response time: query to answer, first ask to the row's last part, on this client's clock
ans = R46("Response time/Answer")
check(re.match(r"^\d+\.\d s average · \d+\.\d s worst, (Borin Stonehand|Cira Moonwhisper)$", ans), "network: answer time: " + ans)
row = R46("Response time/Row")
check(re.match(r"^\d+\.\d s average · \d+\.\d s worst, \w+, (Borin Stonehand|Cira Moonwhisper)$", row), "network: row time: " + row)
av, worst = [float(x) for x in re.findall(r"(\d+\.\d) s", row)]
check(0 < av <= worst < 10, "network: rows come within seconds in a healthy party (%r)" % row)
# Problems: all None in a healthy party
check([R46("Problems/" + k) for k in ("Throttled", "Dropped", "Waiting to send", "Open asks", "Rows arriving", "Rows given up")]
      == ["None"] * 6,
      "network: no problems in a healthy party: %r" % net)
# Largest messages: three types, longest first, with whose they were
big = re.findall(r"\[Largest messages\]; (.*)$", net)[0].split("; ")
sizes = [int(re.search(r"= (\d+) bytes", x).group(1)) for x in big]
rowbig = [x for x in big if x.startswith("Row (I) = ")]
check(len(big) == 3 and sizes == sorted(sizes, reverse=True) and len(rowbig) == 1
      and re.match(r"^Row \(I\) = \d+ bytes · \w+, (Borin Stonehand|Cira Moonwhisper)$", rowbig[0]),
      "network: the three message types with the longest message, longest first, with whose (and which row): %r" % big)
longest_row = max(len(m) for snd, m, ch in w46.sent if is_kind(m, "I"))
longest_any = max(len(m) for snd, m, ch in w46.sent)
check(int(re.search(r"= (\d+) bytes", rowbig[0]).group(1)) == longest_row and sizes[0] == longest_any,
      "network: the sizes are the longest messages sent and heard (%r, %d, %d)" % (big, longest_row, longest_any))
# Older than a minute: the load goes back to 0
w46.run(70)
d46 = debug_panel(w46, LEAD)
secs = w46.clients[LEAD].eval("function() local u, d = {}, {} AllSet.NetSeconds(u, d) local s = {} "
                              "for i = 1, 60 do s[i] = u[i] > 0 end return s end")()
check([h > 0 for h in d46["bars"]["Traffic/Load, last minute/graph"]["up"].values()] == list(secs.values()),
      "network: the graph shows the seconds this client sent something, and only those")
check(R46("Load, last minute/Rows") == "0/s sent · 0/s received" and R46("Load, last minute/Average row") == "None",
      "network: a minute later no row is in the load: " + R46("Load, last minute/Rows"))
check(R46("Response time/Answer") == ans, "network: response times are kept for the session")

# Throttled: each refusal, with when the last one was
before46 = dict(g46.REFUSED.items()).get("throttle", 0)
g46.THROTTLE_BURST, g46.THROTTLE_REGEN = 1, 0.5
for item in ("addons", "space", "food", "equipment"):        # four asks at once: the game takes one
    g46.PR.players[w46.guid("Borin Stonehand")][item].fp = None   # rows the leader lacks: an ask for a row held is dropped
    g46.PR.SendAsk(item, w46.clients[LEAD].table_from([w46.guid("Borin Stonehand")]), "PARTY")
w46.run(10)
g46.THROTTLE_BURST, g46.THROTTLE_REGEN = 10, 1
n46 = dict(g46.REFUSED.items()).get("throttle", 0) - before46
d46 = debug_panel(w46, LEAD)
check(n46 > 0 and re.match(r"^%d times? · last \d+ s ago$" % n46, R46("Problems/Throttled")),
      "network: every refusal for the throttle is counted (%d): %s" % (n46, R46("Problems/Throttled")))

# Waiting to send, Dropped: blocked for over a minute, an ask waits and is given up
g46.LOCKDOWN = True
g46.PR.players[w46.guid("Borin Stonehand")].addons.fp = None
if g46.PR.SyncRecord(w46.guid("Borin Stonehand"), "addons") is not None:   # asked often enough: not asked again meanwhile
    g46.PR.SyncRecord(w46.guid("Borin Stonehand"), "addons").tries = 6
g46.PR.SendAsk("addons", w46.clients[LEAD].table_from([w46.guid("Borin Stonehand")]), "PARTY")
w46.run(5)
d46 = debug_panel(w46, LEAD)
check(re.match(r"^\d+ messages? · oldest queued [45] s ago · Ask \(K\)", R46("Problems/Waiting to send")),
      "network: a message waiting to be sent, with its type: " + R46("Problems/Waiting to send"))
check(re.match(r"^Refused \d s ago$", R46("Now/Last lockdown")) and R46("Now/Allowance").startswith("0 of 10"),
      "network: the game refused it for lockdown, no allowance left: %s, %s" % (R46("Now/Last lockdown"), R46("Now/Allowance")))
w46.run(65)
g46.PR.players[w46.guid("Borin Stonehand")].addons.fp = g46.PR.players[w46.guid("Borin Stonehand")].addons.heard
g46.LOCKDOWN = False
w46.run(4)                                     # what queued up meanwhile goes out at the allowance, 1 a second
d46 = debug_panel(w46, LEAD)
check(re.match(r"^\d+ times? · last \d+ s ago$", R46("Problems/Dropped")) and R46("Problems/Waiting to send") == "None",
      "network: a message given up after a minute: " + R46("Problems/Dropped"))

# Open asks and rows arriving: a row that doesn't come, and one half here
borin46, cira46 = w46.guid("Borin Stonehand"), w46.guid("Cira Moonwhisper")
g46.PR.OnAddonMessage(g46.PR.Encode("F", w46.clients[LEAD].table_from({"id": cira46[-8:], "fingerprints": "a=zzzzzz"})), "PARTY",
                      "Cira Moonwhisper")
sp46 = g46.PR.players[borin46].space
sp46.fp, sp46.heard = None, None               # a row we hold no version of: its parts are kept as they arrive
g46.PR.OnAddonMessage(g46.PR.Encode("I", w46.clients[LEAD].table_from(
    {"id": borin46[-8:], "item": "s", "fp": "yyyyyy", "part": "1/2", "value": "x"})), "PARTY", "Borin Stonehand")
w46.run(2)
d46 = debug_panel(w46, LEAD)
check(R46("Problems/Open asks") == "Cira Moonwhisper (addons)", "network: a row asked for that doesn't come: " + R46("Problems/Open asks"))
check(R46("Problems/Rows arriving") == "Borin Stonehand (space, 1 of 2 parts)",
      "network: a row half received: " + R46("Problems/Rows arriving"))
# A row asked for every time allowed: given up, no longer an open ask
ca46 = g46.PR.SyncRecord(cira46, "addons")
tries46 = ca46.tries
ca46.tries = g46.PR.ASK_TRIES
sp46.heard = "yyyyyy"                          # the half row is the one announced
d46 = debug_panel(w46, LEAD)
check(R46("Problems/Open asks") == "None"
      and re.match(r"^Cira Moonwhisper \(addons, asked 6 times, last \d s ago\)$", R46("Problems/Rows given up")),
      "network: a row asked for 6 times that didn't come is given up: " + R46("Problems/Rows given up"))
ct46 = w46.tab(LEAD, "Cache")["rows"]
check(ct46["Group table/Cira Moonwhisper/AddOns"] == "newer, gave up" and ct46["Group table/Borin Stonehand/Bags"] == "1/2",
      "cache: the Group table shows it given up, and the row arriving in parts: %r, %r"
      % (ct46["Group table/Cira Moonwhisper/AddOns"], ct46["Group table/Borin Stonehand/Bags"]))
ca46.tries = tries46
g46.DEBUG_TAB("Network")
w46.run(40)
d46 = debug_panel(w46, LEAD)
check(R46("Problems/Rows arriving") == "None", "network: a half row is forgotten after 30 s")
# No table per message: counting a message makes no garbage. An unknown type, so only reading it (PR.Decode, measured
# on its own) and the counting run.
def garbage46(fn):
    g46.collectgarbage("collect"); g46.collectgarbage("stop")
    k = g46.collectgarbage("count")
    for _ in range(500):
        fn("Z;2;nothing", "PARTY")
    kb = g46.collectgarbage("count") - k
    g46.collectgarbage("restart")
    return kb
kb46 = garbage46(g46.PR.OnAddonMessage) - garbage46(g46.PR.Decode)
check(kb46 < 1, "network: counting 500 messages makes no garbage (%.2f KB)" % kb46)
g46.DEBUG_TAB("Player"); g46.PR.HideDebugPanel()

# ---------------------------------------------------------------------------
# 46c. The Changelog tab (Holger's pick A, 4 Dec 2026): what changed in each version, from Changelog.lua, which the
# release writes from CHANGELOG.md. The newest ten versions a category each, the newest open, then Older versions.
# ---------------------------------------------------------------------------
_rn_spec = importlib.util.spec_from_file_location("release_notes46c", os.path.join(REPO, "scripts", "release_notes.py"))
rn46 = importlib.util.module_from_spec(_rn_spec); _rn_spec.loader.exec_module(rn46)
_log46 = open(os.path.join(REPO, "CHANGELOG.md"), encoding="utf-8").read()
check(open(os.path.join(ADDON_DIR, "Changelog.lua"), encoding="utf-8").read() == rn46.lua(_log46),
      "changelog tab: Changelog.lua is written from CHANGELOG.md as it is (python scripts/release_notes.py lua)")
_vers46 = rn46.entries(_log46)
check(len(g46.PR.CHANGELOG) == len(_vers46) and g46.PR.CHANGELOG[1][1] == _vers46[0][0]
      and g46.PR.CHANGELOG[len(_vers46)][1] == _vers46[-1][0],
      "changelog tab: the game holds every version of CHANGELOG.md, newest first (%d)" % len(_vers46))
g46.PR.ShowDebugPanel(w46.guid(LEAD))
d46c = w46.tab(LEAD, "Changelog")
names46c = [x.split(":")[0].replace(" (closed)", "") for x in d46c["groups"]]
newest46, newest_items46 = _vers46[0]
check(names46c == [v for v, _ in _vers46[:10]] + ["Older versions"],
      "changelog tab: the newest ten versions a category each, newest first, then Older versions: %r" % names46c)
check(d46c["groups"][0].startswith(names46c[0] + ": ")
      and all(x == n + " (closed)" for x, n in zip(d46c["groups"][1:], names46c[1:])),
      "changelog tab: the newest version open, the others and Older versions closed: %r" % d46c["groups"][:3])
_head, _text = newest_items46[0]
check(("|cffffffff%s|r |cffc8c8c8%s|r" % (_head, _text)) in d46c["groups"][0] if _head else _text in d46c["groups"][0],
      "changelog tab: each change a paragraph, its headline in white, the rest in grey: %r" % d46c["groups"][0])
check(all("**" not in x and "`" not in x for x in d46c["groups"]), "changelog tab: no Markdown marks left")
check(g46.DEBUG_TOGGLE("Older versions"), "changelog tab: Older versions opens with a click")
d46c = w46.panel(LEAD)
older46 = d46c["groups"][-1]
check(older46.startswith("Older versions: [%s (closed)]" % _vers46[10][0]) and ("[%s (closed)]" % _vers46[-1][0]) in older46,
      "changelog tab: Older versions holds every older version as a closed subcategory: %r" % older46[:200])
check(g46.DEBUG_TOGGLE("Older versions/" + _vers46[10][0]), "changelog tab: an older version opens with a click")
older46 = w46.panel(LEAD)["groups"][-1]
check(rn46.plain(_vers46[10][1][0][1]) in older46, "changelog tab: an older version opened shows its changes")
check(saved(g46, "debugCollapsed")["Older versions"] is False and g46.DEBUG_TOGGLE("Older versions")
      and (saved(g46, "debugCollapsed") is None or saved(g46, "debugCollapsed")["Older versions"] is None)
      and g46.DEBUG_TOGGLE(names46c[1]),
      "changelog tab: what is opened is kept, like the other tabs")
d46c = w46.panel(LEAD)
check(d46c["groups"][1].startswith(names46c[1] + ": ") and d46c["groups"][-1] == "Older versions (closed)",
      "changelog tab: a version opened, Older versions closed again: %r" % d46c["groups"][1][:80])
# The version installed says so (the zip's PR.VERSION is the newest version in its Changelog.lua)
_c46 = World(party()); _gc = _c46.g(LEAD)
_gc.PR.VERSION = _vers46[1][0]
_gc.PR.ShowDebugPanel(_c46.guid(LEAD))
_names = [x.split(":")[0].replace(" (closed)", "") for x in _c46.tab(LEAD, "Changelog")["groups"]]
check(_names[1] == _vers46[1][0] + " · installed" and _names[0] == _vers46[0][0],
      "changelog tab: the installed version's category says so: %r" % _names[:2])
_gc.PR.CHANGELOG = _c46.clients[LEAD].table()
check(_c46.tab(LEAD, "Changelog")["groups"] == ["Changelog: Changelog = None"],
      "changelog tab: without a changelog, Changelog None: %r" % _c46.panel(LEAD)["groups"])
g46.DEBUG_TAB("Player"); g46.PR.HideDebugPanel()
