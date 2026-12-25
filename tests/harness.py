"""The harness every test file runs on: the protocol as the tests know it, the simulated group (World: one copy of the
add-on per player on tests/mock.lua, a shared fake network and clock), the check functions and the helpers the test
files share. tests/run_tests.py runs each file in tests/areas/ (and the unit test files) with these names in scope.
"""
import heapq
import importlib.util
import json
import math
import os
import random
import re
import sys
from lupa import lua51

LUA = lua51               # what every client runs on: the game's Lua, 5.1 (use_luajit for the movements)

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
# The add-on the simulated players load: the repository, or a folder given on the command line, such as the packaged
# .release/AllSet the Release workflow tests before it uploads (docs, scripts and the changelog are read from REPO);
# run_tests.py hands it over in ALLSET_ADDON_DIR
ADDON_DIR = os.environ.get("ALLSET_ADDON_DIR") or REPO
# AllSet-Tests, the self test's add-on (8 Dec 2026): beside the add-on tested (.release/AllSet-Tests next to
# .release/AllSet), else the repository's; ALLSET_TESTS_DIR names it. Loaded only into the clients that need it
# (World.tests).
TESTS_DIR = (os.environ.get("ALLSET_TESTS_DIR")
             or next((d for d in [os.path.join(os.path.dirname(os.path.abspath(ADDON_DIR)), "AllSet-Tests")]
                      if ADDON_DIR != REPO and os.path.isfile(os.path.join(d, "AllSet-Tests.toc"))), None)
             or os.path.join(REPO, "AllSet-Tests"))
# AllSet_Bosses, the bosses' texts the game loads on demand (23 Dec 2026): beside the packaged add-on tested, as its zip has
# it, else the repository's; a member's "bosses" names another folder. On every player's AddOns list unless a member's
# "bosses_state" is another state ("missing": not installed); its files run only when AllSet asks for them (LoadAddOn)
BOSSES_DIR = next((d for d in [os.path.join(os.path.dirname(os.path.abspath(ADDON_DIR)), "AllSet_Bosses")]
                   if ADDON_DIR != REPO and os.path.isdir(d)), os.path.join(REPO, "AllSet_Bosses"))
MOCK = open(os.path.join(HERE, "mock.lua")).read()


def _game_sizes():
    """tests/game_sizes.json (the game's letter widths, fonts and art sizes) as Lua, with text_measure.lua, which
    measures by them: what every client runs before mock.lua"""
    with open(os.path.join(HERE, "game_sizes.json"), encoding="utf-8") as f:
        sizes = json.load(f)

    def lua(v):
        if isinstance(v, dict):
            return "{%s}" % ",".join("[%s]=%s" % (k if isinstance(k, int) else json.dumps(k), lua(x)) for k, x in v.items())
        if isinstance(v, list):
            return "{%s}" % ",".join(map(lua, v))
        return "nil" if v is None else json.dumps(v)
    for face in sizes["faces"].values():
        face["widths"] = {int(c): w for c, w in face["widths"].items()}
        face["pairs"] = {int(p.split(",")[0]) * 65536 + int(p.split(",")[1]): k for p, k in face["pairs"].items()}
    with open(os.path.join(HERE, "text_measure.lua"), encoding="utf-8") as f:
        return "GAME_SIZES = %s\n%s" % (lua(sizes), f.read())


GAME_SIZES = _game_sizes()
_BYTECODE = {}
def bytecode():
    """Every add-on file compiled once per process (string.dump): each client loads the bytecode instead of parsing;
    with --coverage its functions marked (marked)"""
    if not _BYTECODE:
        dumper = LUA.LuaRuntime(encoding=None)
        dump = dumper.eval('function(text, name) return string.dump(assert(loadstring(text, name))) end')
        for line in open(os.path.join(ADDON_DIR, "AllSet.toc"), encoding="utf-8"):
            f = line.strip()
            if f.endswith(".lua") and not f.startswith("#"):
                path = os.path.join(ADDON_DIR, f)
                with open(path, encoding="utf-8", newline="") as src:
                    text = src.read()
                _BYTECODE[f] = dump((marked(text, f) if COVERAGE == "1" else text).encode(), ("@" + path).encode())
    return _BYTECODE


def use_luajit():
    """The clients made from here on run on LuaJIT, the same Lua 5.1 compiled as it runs: a frame of a window is read in
    half the time (tests/frames.py reads thousands). Without it in lupa they stay on Lua 5.1"""
    global LUA
    try:
        from lupa import luajit21
    except ImportError:
        return
    LUA = luajit21
    _BYTECODE.clear()


LOAD_CHARACTER = open(os.path.join(HERE, "load_character.lua")).read()   # a pasted character into the cache
results = []
ALL_SENT = []   # every add-on message sent in every scenario: checked against Messages.lua at the end
# python tests/run_tests.py --coverage: every client records each add-on function it calls ("@<file>:<line where the
# function is defined>"), for the report of functions no test calls: each function of the add-on starts with a look
# into COVERED, whose first look at a key records it (a hook on every call made the self test 10 times slower);
# --lines (ALLSET_COVERAGE "lines") every line it runs ("@<path>:<line>"), for the report of lines no test runs, with
# a hook, which slows the run. Both make garbage, so the checks of that run aren't judged.
COVERAGE = os.environ.get("ALLSET_COVERAGE") if os.environ.get("ALLSET_COVERAGE") in ("1", "lines") else None
CALLED = set()
COVERED = """
    local add = COV_ADD
    COVERED = setmetatable({}, { __index = function(t, k) t[k] = true; add(k); return true end })"""
# A Lua comment or string, passed over, or a function's start up to the end of its parameters
FUNCTION_START = re.compile(r"""--\[(=*)\[.*?\]\1\]|--[^\n]*|\[(=*)\[.*?\]\2\]|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'"""
                            r"""|(?P<start>\bfunction\b[^()]*\([^()]*\))""", re.S)


def marked(text, name):
    """A Lua file's code with every function recording its first call in COVERED, on the same lines as before"""
    def mark(m):
        if not m.group("start"):
            return m.group()
        return '%s if COVERED["@%s:%d"] then end ' % (m.group(), name, text.count("\n", 0, m.start()) + 1)
    return FUNCTION_START.sub(mark, text)


LINE_HOOK = """
    local seen, add, getinfo = {}, COV_ADD, debug.getinfo
    debug.sethook(function(_, line)
        local k = getinfo(2, "S").source .. ":" .. line
        if not seen[k] then seen[k] = true; add(k) end
    end, "l")"""


def check(cond, name, detail=None):
    """One check. name says what must hold and stays the same from run to run; detail (printed under a failed check
    only) says what was found, so values go there, not into the name."""
    if detail is not None and not isinstance(detail, str):
        detail = repr(lua_plain(detail))
    results.append((bool(cond), name, detail))


def saved_variables_text(values):
    """Saved variables as the game writes them to WTF/Account/<account>/SavedVariables/<add-on>.lua: `Name = value`,
    tables with `["key"] = value,` and list entries as `value, -- [n]` (scripts/selftest_report.py reads it)"""
    def lit(v, ind):
        if isinstance(v, bool):
            return "true" if v else "false"
        if v is None:
            return "nil"
        if isinstance(v, (int, float)):
            return repr(v)
        if isinstance(v, str):
            return '"' + v.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'
        pad = "\t" * (ind + 1)
        if isinstance(v, (list, tuple)):
            body = "".join("%s%s, -- [%d]\n" % (pad, lit(x, ind + 1), i + 1) for i, x in enumerate(v))
        else:
            body = "".join("%s[%s] = %s,\n" % (pad, lit(k, ind + 1) if isinstance(k, str) else k, lit(x, ind + 1))
                           for k, x in v.items())
        return "{\n" + body + "\t" * ind + "}"
    return "".join("%s = %s\n" % (k, lit(v, 0)) for k, v in values.items())


def lua_plain(v, depth=6):
    """A value as a failure line shows it: a Lua table as a list (keys 1..n) or a dict, nested tables too, so a
    detail never prints a table's address"""
    if lua51.lua_type(v) == "table":
        if depth <= 0:
            return "{...}"
        d = {k: lua_plain(x, depth - 1) for k, x in v.items()}
        if d and all(isinstance(k, int) for k in d) and sorted(d) == list(range(1, len(d) + 1)):
            return [d[i] for i in range(1, len(d) + 1)]
        return d
    if lua51.lua_type(v) is not None:
        return "<Lua %s>" % lua51.lua_type(v)
    if isinstance(v, dict):
        return {k: lua_plain(x, depth - 1) for k, x in v.items()}
    if isinstance(v, (list, tuple)):
        return type(v)(lua_plain(x, depth - 1) for x in v)
    return v


def differences(got, expected):
    """What differs between two values, in words: the keys of two dicts that differ, or both values"""
    if isinstance(got, dict) and isinstance(expected, dict):
        out = []
        for k in sorted(set(got) | set(expected), key=repr):
            if k not in got:
                out.append("%r missing (expected %r)" % (k, expected[k]))
            elif k not in expected:
                out.append("%r not expected (got %r)" % (k, got[k]))
            elif got[k] != expected[k]:
                out.append("%r: expected %r, got %r" % (k, expected[k], got[k]))
        return "; ".join(out)
    return "expected %r, got %r" % (expected, got)


def check_eq(got, expected, name):
    """got must equal expected; Lua tables are compared as the lists and dicts they hold. A failure prints what was
    expected and what came."""
    got, expected = lua_plain(got), lua_plain(expected)
    check(got == expected, name, None if got == expected else differences(got, expected))


def chat_plain(lines):
    """Chat lines without their colour codes: AllSet-Tests' answers (Tests.Reply) as a player reads them"""
    return [re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", l) for l in lines]


def check_all(name, **parts):
    """Every part must hold; a failure names the parts that didn't: check_all("bags: ...", free=f == 3, total=t == 16)"""
    false = [k for k, v in parts.items() if not v]
    check(not false, name, "false: " + ", ".join(false) if false else None)


# ---------------------------------------------------------------------------
# Protocol 3 as the tests know it (docs/PROTOCOL.md, Messages.lua): written here on its own, not taken from the add-on,
# so a change to the wire format fails these tests until both agree.
#   Q;3;<sender>;<checkId>;<ids>;<fingerprints>
#   H;3;<sender>;<checkId>;<version>;<fingerprints>     a hello (checkId empty) or the answer to that query
#   F;3;<sender>;<fingerprints of the items that changed>
#   K;3;<sender>;<key>;<ids>
#   I;3;<sender>;<key>;<fp>;<part>/<parts>;<value>
#   W;3;<sender>;<the watched player's id or empty>;<keys of the onDemand rows its windows show>
# <sender> and the ids are the last 8 characters of a GUID. Fingerprints are key=fp, comma-separated; an inline value
# travels in place of its fingerprint, unknown values as ? (unknown), ?a (api), ?s (secret), ?l (locale).
# ---------------------------------------------------------------------------
# Quest titles as an English client's game knows them (the quest log tests)
def dungeon_names(lua):
    """Gives a player's fake game the names of the dungeons' quests, drops and rewards (docs/dungeons/names.json), the items
    in turn legs, a two-handed sword, a ring, a shield and a robe, Uncommon, Rare and Epic"""
    g = lua.globals()
    with open(os.path.join(REPO, "docs", "dungeons", "names.json"), encoding="utf-8") as fh:
        names = json.load(fh)
    for i, n in names["quest"].items():
        if g.QUEST_TITLES[int(i)] is None:
            g.QUEST_TITLES[int(i)] = n
    kinds = [("INVTYPE_LEGS", 4, 2, "Leather"), ("INVTYPE_2HWEAPON", 2, 8, "Two-Handed Swords"),
             ("INVTYPE_FINGER", 4, 0, "Miscellaneous"), ("INVTYPE_SHIELD", 4, 6, "Shields"), ("INVTYPE_CHEST", 4, 1, "Cloth")]
    g.INVTYPE_LEGS, g.INVTYPE_FINGER, g.INVTYPE_CHEST = "Legs", "Finger", "Chest"
    for k, (i, n) in enumerate(names["item"].items()):
        loc, cls, sub, word = kinds[k % 5]
        g.NAMED_ITEMS[int(i)] = lua.table_from([n, 2 + k % 3, loc, cls, sub, word])


QUEST_DB = {176: "Wanted: \"Hogger\"", 65: "The Defias Brotherhood", 153: "Red Leather Bandanas", 12: "The People's Militia",
            102: "Patrolling Westfall", 151: "Poor Old Blanchy", 103: "Keeper of the Flame", 22: "Goretusk Liver Pie",
            38: "Westfall Stew", 9: "The Killing Fields", 135: "The Defias Brotherhood", 147: "The Collector",
            36: "Westfall Stew", 116: "Dry Times", 214: "Red Leather Bandanas"}

PROTOCOL = "3"
KEYS = {"a": "addons", "t": "unspentTalentPoints", "s": "space", "G": "equipment", "u": "durability", "r": "reagents", "o": "food",
        "h": "petFood", "b": "bagList", "c": "bagContents", "i": "foodList", "p": "pawn", "n": "trainer", "d": "spells",
        "k": "weaponSkills", "1": "talents", "B": "fight", "j": "quests", "Q": "questList", "D": "questsDone", "v": "framerate", "m": "maxima",
        "y": "network", "E": "experience", "H": "hearthstone", "M": "mail", "L": "language", "C": "questCounts",
        "P": "questPage"}
KEY_OF = {v: k for k, v in KEYS.items()}
WIRE_FIELDS = {"Q": ("protocol", "id", "checkId", "ids", "fingerprints"),
               "H": ("protocol", "id", "checkId", "version", "fingerprints"),
               "F": ("protocol", "id", "fingerprints"),
               "K": ("protocol", "id", "item", "ids"),
               "I": ("protocol", "id", "item", "fp", "part", "value"),
               "W": ("protocol", "id", "ids", "items", "page")}
UNKNOWN_WIRE = {"?": "unknown", "?a": "unknown-api", "?s": "unknown-secret", "?l": "unknown-locale"}


def wire(m):
    """A message as protocol 3 defines it: (type, {field: value}), item keys turned into item names, the fingerprints
    field into {item name: fp or inline value}; (None, {}) for anything else"""
    kind = m[:1]
    names = WIRE_FIELDS.get(kind)
    if not names or m[1:2] != ";":
        return None, {}
    parts = m[2:].split(";", len(names) - 1)
    t = dict(zip(names, parts))
    if "item" in t:
        t["item"] = KEYS.get(t["item"], "?" + t["item"])
    if "fingerprints" in t:
        fps = {}
        for x in t["fingerprints"].split(","):
            if "=" in x:
                k, v = x.split("=", 1)
                fps[KEYS.get(k, "?" + k)] = UNKNOWN_WIRE.get(v, v)
        t["fingerprints"] = fps
    return kind, t


def is_query(m, everyone=None):
    """A query; everyone=True: to everyone, False: to the players named (asked again)"""
    k, t = wire(m)
    return k == "Q" and (everyone is None or (t.get("ids", "") == "") == everyone)


def is_answer(m):
    """An answer: a hello that carries the id of the query it answers"""
    k, t = wire(m)
    return k == "H" and t.get("checkId", "") != ""


def is_hello(m):
    """A hello of the heartbeat, a join or a load: no check id"""
    k, t = wire(m)
    return k == "H" and t.get("checkId", "") == ""


def is_kind(m, kind, item=None):
    """A message of this type (F, K, I), about this item (its name in Items.lua) for K and I"""
    k, t = wire(m)
    return k == kind and (item is None or t.get("item") == item)


def fps_of(m):
    """The fingerprints a Q, H or F message carries: {item name: fingerprint or inline value}"""
    return wire(m)[1].get("fingerprints", {})


def kind_letter(m):
    """Q, A (an answer), H (a hello), F, K, I"""
    return "A" if is_answer(m) else m[:1]


def trainer_table(lua, t):
    """A trainer window for the fake client: dict(tradeskill, services=[dict(name, rank, kind, level, cost, reqs)]).
    rank is what the trainer window shows; Forever's API doesn't give it (AllSet reads it from the requirement)."""
    services = []
    for x in t["services"]:
        x = dict(x)
        if "reqs" in x:
            x["reqs"] = lua.table_from([lua.table_from(list(r)) for r in x["reqs"]])
        services.append(lua.table_from(x))
    return lua.table_from({"tradeskill": t.get("tradeskill", False), "services": lua.table_from(services)})


def key_of(m):
    """A member's name for whispers and the World's key: "Name", or "Name-Realm" for a player from another realm"""
    return m["name"] + ("-" + m["realm"] if m.get("realm") else "")


DEFAULT_REQUIRED = ["Pawn", "Questie"]      # the required add-ons AllSet ships with (Rules.lua)


def saved(g, key):
    """What the saved file holds for a setting, None when nothing: AllSetDB[part][key] (Settings.lua)"""
    part = next(d.part for d in g.PR.SETTINGS.values() if d.key == key)
    t = g.AllSetDB[part]
    return None if t is None else t[key]


def lua_list(t):
    return [] if t is None else list(t.values())


TIMERS = {}


def timer(name, file="Core.lua"):
    """A timer's seconds as the add-on sets them (`local WAIT = 3` at the top of Core.lua), so a test waits as long
    as the add-on does, not a number copied from it"""
    if file not in TIMERS:
        TIMERS[file] = {m.group(1): float(m.group(2)) for m in re.finditer(
            r"^local ([A-Z_]+) *= *([0-9.]+)", open(os.path.join(ADDON_DIR, file), encoding="utf-8").read(), re.M)}
    return TIMERS[file][name]


class World:
    def __init__(self, members, raid=False, version="1", net=None):
        # members: list of dicts name, cls, addon(bool), online(bool), realm, subgroup
        # net: a flaky or slow network: dict(loss=0.2 (each message to each receiver), latency=(0.5, 3.0) seconds,
        # seed=1). Messages with different latencies overtake each other. None: instant, in order, never lost.
        self.now = 0.0
        self.raid = raid
        self.members = members
        self.outbox = []        # sent this frame, not yet on the wire
        self.wire = []          # heap of (due, seq, receiver, p, m, ch, sender): on their way to one receiver
        self._heard = set()     # clients that heard a message in this deliver (run() asks their next timer again)
        self.seq = 0
        self.net = net or {}
        self.rng = random.Random(self.net.get("seed", 1))
        self.lost = 0
        self.loading = set()    # clients behind a loading screen: they miss every message
        self.suspended = {}     # clients whose computer sleeps: their timers stop, messages wait for them
        self.known = {}         # every client's member, also while they are out of the group
        self.chat = []          # (sender, msg, channel)
        self.sent = []          # all addon messages
        self.clients = {}
        for i, m in enumerate(members):
            m.setdefault("online", True)
            m.setdefault("guid", "Player-1-%08d" % (i + 1))
        for i, m in enumerate(members):
            if m["addon"] and m["online"]:
                self.clients[key_of(m)] = self._client(i, version)

    def _roster(self, lua, members=None):
        keys = ("level", "role", "map", "near", "unseen", "afk", "dnd", "dead", "ghost", "splitName", "realm", "faction")
        rows = []
        for i, m in enumerate(members or self.members):
            d = {"name": m["name"], "guid": m["guid"], "class": m["cls"], "online": m["online"],
                 "subgroup": m.get("subgroup", i // 5 + 1)}
            for k in keys:
                if k in m:
                    d[k] = m[k]
            rows.append(lua.table_from(d))
        return lua.table_from(rows)

    def _client(self, idx, version, alone=False):
        lua = LUA.LuaRuntime()
        g = lua.globals()
        g.ADDON_DIR = ADDON_DIR
        g.TESTS_DIR = TESTS_DIR
        g.ROSTER = self._roster(lua)
        g.ME = idx + 1
        g.RANDOM_SEED = self.net.get("seed", 1) * 1000 + idx + 1     # each client's own math.random (mock.lua)
        g.RAID = self.raid
        if alone:                                   # the game hasn't reported the group yet
            g.ROSTER = lua.table_from([self._roster(lua)[idx + 1]])
            g.ME, g.RAID = 1, False
        g.NOW = self.now
        g.COMBAT = False
        g.VERSION_STR = version
        g.BOSSES_DIR = self.members[idx].get("bosses", BOSSES_DIR)
        installed = [dict(folder="AllSet", title="AllSet", state="loaded")]
        if self.members[idx].get("bosses_state") != "missing":
            installed.append(dict(folder="AllSet_Bosses", title="AllSet Bosses", state=self.members[idx].get("bosses_state", "ondemand"),
                                  version=self.members[idx].get("bosses_version", version), deps=lua.table_from(["AllSet"])))
        for folder, state in self.members[idx].get("addons", {}).items():
            # a state, or { state, title, version, category, deps }: what the add-on's TOC says
            a = dict(folder=folder, title=folder, state=state) if isinstance(state, str) else {"folder": folder, "title": folder, **state}
            if "deps" in a:
                a["deps"] = lua.table_from(a["deps"])
            installed.append(a)
        g.ADDONS = lua.table_from([lua.table_from(a) for a in installed])
        g.UNSPENT = self.members[idx].get("unspent", 0)
        g.TALENTS_MISSING = self.members[idx].get("no_talents", False)
        if "bags" in self.members[idx]:
            g.BAGS = lua.table_from({k: lua.table_from(v) for k, v in self.members[idx]["bags"].items()})
        g.BAGS_MISSING = self.members[idx].get("no_bags", False)
        if "durability" in self.members[idx]:
            g.DURABILITY = lua.table_from({k: lua.table_from(v) for k, v in self.members[idx]["durability"].items()})
        g.DURABILITY_MISSING = self.members[idx].get("no_durability", False)
        if "equipped" in self.members[idx]:
            g.EQUIPPED = lua.table_from(self.members[idx]["equipped"])
        g.ITEM_LEVEL_MISSING = self.members[idx].get("no_item_level", False)
        g.EQUIPMENT_MISSING = self.members[idx].get("no_equipment", False)
        if "req" in self.members[idx]:      # the level each item ID requires, as this client's game knows it
            g.REQ_LEVEL = lua.table_from(self.members[idx]["req"])
        if "contents" in self.members[idx]:
            g.CONTENTS = lua.table_from({bag: lua.table_from({slot: lua.table_from(v) for slot, v in slots.items()})
                                         for bag, slots in self.members[idx]["contents"].items()})
        g.LOCALE = self.members[idx].get("locale")
        g.WINDOW_TEMPLATE = self.members[idx].get("window", False)     # the game has ButtonFrameTemplate
        g.STATISTICS_TEMPLATE = not self.members[idx].get("no_statistics_template", False)  # StatisticsHeaderTemplate
        g.CHARACTER_SHEET = not self.members[idx].get("no_character_sheet", False)    # the game has PaperDollFrame
        g.SIDE_TABS = self.members[idx].get("side_tabs", 6)     # the character window's side tabs, as Forever's: how many
        g.PAPERDOLL_ITEMS_FRAME = not self.members[idx].get("no_items_frame", False)
        g.GAME_SLOT_FRAMES = self.members[idx].get("slot_frames", False)    # the character window's slot frames
        if self.members[idx].get("pet"):
            g.PET = lua.table_from({"level": self.members[idx]["pet"][0],
                                    "diet": lua.table_from(self.members[idx]["pet"][1])})
        g.PET_API_MISSING = self.members[idx].get("no_pet_api", False)
        m = self.members[idx]
        g.SPELLS = lua.table_from({s: True for s in m.get("spells", [])})
        g.ITEMS = lua.table_from(m.get("items", {}))
        if "ammo" in m:
            g.AMMO = lua.table_from(m["ammo"]) if m["ammo"] else False
        if "poison" in m:                   # weapon poison on the main hand and the off hand
            g.POISON = lua.table_from({0: m["poison"][0], 1: m["poison"][1]})
        g.OLD_ENCHANT_API = m.get("old_enchant_api", False)
        g.SPELLBOOK_MISSING = m.get("no_spellbook", False)
        if "book" in m:                     # the spellbook by name: [(name, rank)] or [(name, rank, future)]
            g.BOOK = lua.table_from([lua.table_from(list(b)) for b in m["book"]])
        if "trainer" in m:                  # the trainer window this player opens (TRAINER_SHOW)
            g.TRAINER = trainer_table(lua, m["trainer"])
        g.AMMO_SLOT_MISSING = m.get("no_ammo_slot", False)
        if "talent_tree" in m:              # the class's tree ID (790 by default, a Paladin's in the fake client)
            g.TALENT_TREE_ID = m["talent_tree"]
        if "talent_tabs" in m:              # the talent trees: [(groupID, name, icon)]
            g.TALENT_TABS = lua.table_from([lua.table_from({"id": t[0], "name": t[1], "icon": t[2]}) for t in m["talent_tabs"]])
        if "talent_nodes" in m:             # [(tab, tier, col, max, rank, spell, [index the arrow points to])]
            g.TALENT_NODES = lua.table_from([lua.table_from({"tab": n[0], "tier": n[1], "col": n[2], "max": n[3],
                                                             "rank": n[4], "spell": n[5],
                                                             "to": lua.table_from(list(n[6]) if len(n) > 6 else [])})
                                             for n in m["talent_nodes"]])
        g.TALENT_TREES_MISSING = m.get("no_talent_trees", False)
        # The quest log: [(id, level, ready)], a header as a string; the titles this client's game knows (QUEST_DB by
        # default: English), the ones it can load, the most the log holds
        g.QUESTS = lua.table_from([lua.table_from({"header": q}) if isinstance(q, str)
                                   else lua.table_from({"id": q[0], "level": q[1], "ready": bool(q[2])})
                                   for q in m.get("quests", [])])
        g.QUEST_TITLES = lua.table_from(m.get("quest_titles", QUEST_DB))
        g.QUEST_LOADABLE = lua.table_from(m.get("quest_loadable", {}))
        g.QUEST_MAX = m.get("quest_max", 35)
        g.QUESTLOG_MISSING = m.get("no_questlog", False)
        # the quests this character finished at any time (the game's completed flag)
        g.QUESTS_DONE = lua.table_from({q: True for q in m.get("quests_done", [])})
        # The quest panel (11 Dec 2026): each quest's objectives in this client's language, {id: [(name, have, need)]}
        # (need 0: an objective the game doesn't count, have 1 when finished); its page, {id: dict(summary, text,
        # choices=[(item, n)], rewards=[(item, n)], xp, money)}; quests that can't be shared; tracked quests
        g.QUEST_OBJS = lua.table_from({q: lua.table_from([lua.table_from(list(o)) for o in objs])
                                       for q, objs in m.get("quest_objs", {}).items()})
        g.QUEST_PAGES = lua.table_from({q: lua.table_from({k: (lua.table_from([lua.table_from(list(x)) for x in v])
                                                               if isinstance(v, list) else v) for k, v in page.items()})
                                        for q, page in m.get("quest_pages", {}).items()})
        g.QUEST_NO_SHARE = lua.table_from({q: True for q in m.get("quest_no_share", [])})
        g.QUEST_WATCHED = lua.table_from({q: True for q in m.get("quest_tracked", [])})
        # Framerate and world latency (Performance.lua): a number, or a list taken in turn, one value per read
        for key, glob in (("fps", "FPS"), ("latency", "LATENCY")):
            if key in m:
                g[glob] = lua.table_from(m[key]) if isinstance(m[key], list) else m[key]
        # Experience, the Hearthstone and mail: xp (xp, max, rested) or "max"; bind (the town); hearth_cd (start,
        # duration on the game's clock) or "secret"; no_hearthstone; new_mail; inbox (shown, total)
        if "xp" in m:
            g.XP = lua.table_from(list(m["xp"])) if not isinstance(m["xp"], str) else m["xp"]
        g.XP_MISSING = m.get("no_xp", False)
        if "bind" in m:
            g.BIND = m["bind"]
        if "hearth_cd" in m:
            g.HEARTH_CD = lua.table_from(list(m["hearth_cd"])) if not isinstance(m["hearth_cd"], str) else m["hearth_cd"]
        g.NO_HEARTHSTONE = m.get("no_hearthstone", False)
        g.NEW_MAIL = m.get("new_mail", False)
        if "inbox" in m:
            g.INBOX = lua.table_from(list(m["inbox"]))
        if "cvars" in m:                    # the game's options as this client has them (the background cap)
            g.CVARS = lua.table_from(m["cvars"])
        g.FPS_MISSING = m.get("no_fps", False)
        g.NET_MISSING = m.get("no_net", False)
        if "spell_icons" in m:              # { spellID: False } for an icon the game hasn't loaded yet
            g.SPELL_ICONS = lua.table_from(m["spell_icons"])
        name = key_of(self.members[idx])
        self.known[name] = self.members[idx]
        g.NET_SEND = lambda p, m, ch, sender, target=None: self.outbox.append((p, m, ch, name, target))
        g.CHAT_SEND = lambda m, ch: self.chat.append((name, m, ch))
        # The leader's required add-ons: an empty list, as a leader who cleared it, so the scenarios about other rules
        # aren't about Pawn and Questie; required=None for the list AllSet ships with (nothing saved yet)
        req = m.get("required", [])
        settings = {}
        if req is not None:                 # saved as changes to the defaults (Settings.lua)
            settings["requiredRemoved"] = lua.table_from([n for n in DEFAULT_REQUIRED if n not in req])
            settings["requiredAdded"] = lua.table_from([n for n in req if n not in DEFAULT_REQUIRED])
        # The rules red values gained on 7 Dec 2026 (Rules.lua): switched off, as a leader who turned them off, so the
        # scenarios about syncing, checks and the first four rules aren't about food, bags and gear of players the
        # fixtures give none; new_rules=True (and every visual test, record) for AllSet's defaults. Switched off, a rule
        # names nothing; the value keeps its colour and its cost
        if not m.get("new_rules", m.get("record", False)):
            settings["rulesOff"] = lua.table_from({n: True for n in NEW_RULES})
        if m.get("character_button"):       # the character sheet button is off by default
            settings["characterButton"] = True
        db = {"format": 1, "settings": lua.table_from(settings)}
        if m.get("saved_window"):           # the window state an earlier session left (a reload): detailsPos
            db["window"] = lua.table_from(m["saved_window"])
        g.AllSetDB = lua.table_from(db)
        lua.execute(GAME_SIZES)
        # how many screen pixels a unit is (1.862 on Holger's screen, 1.406 on a 1080p one at UI scale 1): the game
        # rounds a font's height up to whole ones (text_measure.lua). ALLSET_PIXELS sets it for a whole run
        g.PIXELS = m.get("pixels") or float(os.environ.get("ALLSET_PIXELS") or 0) or None
        if m.get("record"):                 # the visual tests: every anchor kept, frames placed on screen
            lua.execute(open(os.path.join(HERE, "visual.lua")).read())
        if COVERAGE:
            g.COV_ADD = CALLED.add
            lua.execute(LINE_HOOK if COVERAGE == "lines" else COVERED)
        if COVERAGE != "lines":             # --lines parses the source, so its line numbers stay exact
            g.BYTECODE = lua.table_from(bytecode())
        lua.execute(MOCK)
        lua.execute(LOAD_CHARACTER)
        if m.get("record"):
            dungeon_names(lua)
        if "lua" in m:                      # more of the game or other add-ons, for this client only (Pawn)
            lua.execute(m["lua"])
        return lua

    def g(self, name):
        return self.clients[name].globals()

    def sync_roster(self, frames=True):
        for name, lua in self.clients.items():
            idx = next((i for i, m in enumerate(self.members) if key_of(m) == name), None)
            if idx is None:                       # out of the group: alone
                lua.globals().RAID = False
                lua.globals().ROSTER = lua.table_from([self._roster(lua, [self.known[name]])[1]])
                lua.globals().ME = 1
                if frames:
                    lua.globals().SETUP_FRAMES()
                continue
            lua.globals().RAID = self.raid
            lua.globals().ROSTER = self._roster(lua)
            lua.globals().ME = idx + 1
            if frames:
                lua.globals().SETUP_FRAMES()

    def fire(self, name, event, *args):
        g = self.g(name)
        g.NOW = self.now
        g.FIRE(event, *args)
        self.deliver()

    def guid(self, member):
        return next(m["guid"] for m in self.members + list(self.known.values()) if key_of(m) == member)

    def look(self, viewer, member):
        """What the viewer's AllSet holds about the member's state (PR.Look), "broken" for a member with AllSet who
        breaks a rule that is on: None before the first check"""
        g = self.g(viewer)
        g.NOW = self.now
        g.TICK()
        return judged(g, self.guid(member), g.LOOK_OF(self.guid(member)))

    def open(self, viewer, member):
        """Open the AllSet window on its Details tab (once; it stays open) and return the member's column as drawn
        (details())"""
        g = self.g(viewer)
        g.NOW = self.now
        g.TICK()
        g.OPEN_COLUMN(self.guid(member))
        return self.details(viewer)

    def close(self, viewer):
        """Close the AllSet window; its last watch message (Watch.lua) reaches the others, so their changes go out at
        the normal pace again"""
        g = self.g(viewer)
        g.NOW = self.now
        g.PR.HidePartyPanel()
        self.run(1)

    def row(self, viewer, member, item):
        """The member's row of that item as the viewer holds it, decoded (PR.Row), and its status (PR.RowStatus)"""
        g = self.g(viewer)
        return g.PR.Row(self.guid(member), item), g.PR.RowStatus(self.guid(member), item)

    def get(self, viewer, member, key):
        """What the viewer's cache holds about the member (PR.Get), the game's view read fresh first, as a panel does"""
        g = self.g(viewer)
        g.NOW = self.now
        g.PR.RefreshMember(self.guid(member))
        return g.PR.Get(self.guid(member), key)

    def tests(self, name):
        """AllSet-Tests loaded into this player's client (once; a tester's game loads it at login): its own names"""
        return self.g(name).LOAD_TESTS()

    def knows_simulated_party(self, name):
        """This player's fake game names the simulated party's items, spells, quests and maps, as the real game does
        (scripts/simulated_party.py), its own facts kept"""
        spec = importlib.util.spec_from_file_location("simulated_party", os.path.join(REPO, "scripts", "simulated_party.py"))
        sp = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(sp)
        self.clients[name].execute(sp.items_lua(keep=True))

    def selftest(self, name):
        """`/allset-tests` on this player's client, AllSet-Tests loaded first. Alone, the run starts the simulated party
        (refine/simulate-group): the client gets the names of its items, spells, quests and maps first, as the real
        game has them, its own facts kept"""
        self.tests(name)
        g = self.g(name)
        if not g.IsInGroup():
            self.knows_simulated_party(name)
        g.NOW = self.now
        g.SlashCmdList.ALLSETTESTS("screenshot")
        self.deliver()

    def sync(self, viewer):
        """The viewer's sync report (AllSet-Tests' SyncReport.lua, saved with /allset-tests) as one line:
        "Summary/Values = ...; Group table/Borin Stonehand/addons = held; ..." """
        g = self.g(viewer)
        g.NOW = self.now
        return "; ".join(self.tests(viewer).SyncReport().values())

    def sync_rows(self, viewer):
        """The sync report as {"Category/Key": value}; a key that comes more than once (Unknown values) keeps its last"""
        return dict(l.split(" = ", 1) for l in self.sync(viewer).split("; ") if " = " in l)

    def details(self, viewer):
        """The column of the player opened last (open(), click_minimap) as drawn on the Details tab: {name, groups (one
        string per group of values), rows ("Group/Key" -> its words in full), short (the words a narrow cell shows for
        them), textColors, bars, doll, level, zone, phrase, state, ...}, as it lands: what moves (Motion.lua) is put at
        its target first, which motion_guard.py and party_panel.py prove is what motion off draws. None while the tab is
        closed or has no column for the player"""
        g = self.g(viewer)
        g.NOW = self.now
        g.PR.RefreshPartyPanel()
        g.PR.Motion.Settle(g.AllSetPartyPanel)
        d = g.DEBUG_COLUMN()
        if d is None:
            return None
        rgb = lambda c, n=None: tuple(x if n is None else round(x, n) for x in c.values()) if c else None
        bars = {k: (v.value, v.max, (v.r, v.g, v.b)) for k, v in d.bars.items()}
        tails = {k: v.tail for k, v in d.bars.items() if v.tail is not None}     # p.Bar's striped tail
        # an empty bar's track (0 left), its colour; every bar's track (15 Dec 2026: the grade's colour dimmed or lit)
        empties = {k: rgb(v.empty) for k, v in d.bars.items() if v.empty}
        tracks = {k: rgb(v.track) for k, v in d.bars.items() if v.track}
        doll = {slot: {"icon": c.icon, "text": c.text, "dimmed": bool(c.dimmed), "border": rgb(c.border, 2),
                       "textColor": rgb(c.textColor, 2), "dashed": bool(c.dashed),
                       "bar": round(c.bar, 4) if c.bar is not False else None, "barColor": rgb(c.barColor, 2),
                       "hammer": rgb(c.hammer, 2), "arrow": bool(c.arrow)} for slot, c in d.doll.items()} if d.doll else {}
        hd = next(c for c in g.AllSetPartyPanel.columns.values() if c.guid == d.guid).hd
        head = hd.Drawn()
        return {"guid": d.guid, "name": d.name, "content": d.content, "groups": list(d.groups.values()),
                "rows": dict(d.rows.items()), "short": dict(d.short.items()), "bars": bars, "tails": tails,
                "empties": empties, "tracks": tracks, "textColors": {k: rgb(v) for k, v in d.textColors.items()},
                "doll": doll, "level": head.level, "classLine": "%s %s" % (hd.level.text, hd["class"].text),
                "zone": head.zone or "", "phrase": hd.phrase.text if hd.phrase.shown else "", "state": head.state,
                "head": head_drawn(hd), "log": rgb(d.log, 4), "logWord": d.logWord}

    def hover(self, viewer, row, index=0):
        """The hover's lines and colours with the mouse on a value of the column opened last: "Bags/Bags", a paper doll
        slot ("Equipment/", -slot), "Quests/Quest log" (the folded Quests' lamp) or "Header"; None without one"""
        t = self.g(viewer).DEBUG_HOVER(row, index)
        if t is None:
            return None
        return list(t.lines.values()), [tuple(round(x, 2) for x in c.values()) for c in t.colors.values()]

    def click(self, viewer, row):
        """A left click on a value of the column opened last; whether it takes one (Bags, Unspent talent points)"""
        return self.g(viewer).DEBUG_CLICK(row, 0)

    def fold(self, viewer, *categories):
        """The Details tab's folded categories ("quests" shows the Quest log lamp), every other one open"""
        lua = self.clients[viewer]
        g = lua.globals()
        g.NOW = self.now
        g.PR.SetSetting("partyFolded", lua.table_from({c: True for c in categories}) if categories else None)
        if g.AllSetPartyPanel.shown:
            g.AllSetPartyPanel.Refresh()
            g.PR.Motion.Settle(g.AllSetPartyPanel)

    def prints(self, name):
        return list(self.g(name).PRINTS.values())

    def member(self, key):
        return next(m for m in self.members if key_of(m) == key)

    def _member_index(self):
        """{member key: index in members}, built once per message instead of once per receiver"""
        return {key_of(m): i for i, m in enumerate(self.members)}

    def _reaches(self, sender, receiver, ch, target, idx=None):
        """Whether a message on this channel reaches this receiver, as the game routes it"""
        if receiver == sender:                    # the game echoes group messages to their sender; a whisper only
            return ch != "WHISPER" or target == receiver      # when it is to yourself (the self test's probe)
        if ch == "WHISPER":
            return receiver == target             # a whisper reaches only its target ("Name" or "Name-Realm")
        idx = idx if idx is not None else self._member_index()
        if sender not in idx or receiver not in idx:
            return False                          # not in the group (any more)
        if ch == "PARTY" and self.raid:           # in a raid, PARTY reaches only your own subgroup
            sub = lambda k: self.members[idx[k]].get("subgroup", idx[k] // 5 + 1)
            return sub(sender) == sub(receiver)
        return True

    def deliver(self):
        """Put this frame's messages on the wire and hand over every message that has arrived by now.
        The wire is a heap ordered by (arrival, sequence): the earliest message goes first, as before, without
        searching every message in flight each time."""
        waiting = []                              # due, but its receiver sleeps: back on the wire afterwards
        while True:
            while self.outbox:
                p, m, ch, sender, target = self.outbox.pop(0)
                if p == "AllSet":                 # AllSet's own messages; not the self test's probe (AllSetProbe)
                    self.sent.append((sender, m, ch))
                    ALL_SENT.append((m, ch, self.guid(sender)))
                idx = self._member_index()
                for name in list(self.clients):
                    if not self._reaches(sender, name, ch, target, idx):
                        continue
                    if name != sender and self.rng.random() < self.net.get("loss", 0):
                        self.lost += 1
                        continue
                    lat = self.net.get("latency")
                    due = self.now + (self.rng.uniform(*lat) if lat and name != sender else 0)
                    self.seq += 1
                    heapq.heappush(self.wire, (due, self.seq, name, p, m, ch, sender))
            x = None
            while self.wire and self.wire[0][0] <= self.now + 1e-9:
                y = heapq.heappop(self.wire)
                if y[2] in self.suspended:
                    waiting.append(y)
                else:
                    x = y
                    break
            if x is None:
                break
            _, _, name, p, m, ch, sender = x
            lua = self.clients.get(name)
            if lua is None or name in self.loading:
                continue                          # left the game, or behind a loading screen: missed
            lua.globals().NOW = self.now
            lua.globals().FIRE("CHAT_MSG_ADDON", p, m, ch, sender)
            self._heard.add(name)
        for y in waiting:
            heapq.heappush(self.wire, y)

    def _next_wire(self, end):
        """When the next message reaches a client that isn't asleep, if before end; None otherwise"""
        if not self.suspended:
            t = self.wire[0][0] if self.wire else None
        else:
            t = min((x[0] for x in self.wire if x[2] not in self.suspended), default=None)
        return t if t is not None and t <= end + 1e-9 and t > self.now else None

    def run(self, seconds):
        """Run every client's timers and the wire for this many seconds. Each client's next timer is kept and asked
        again only after that client ran a timer or heard a message (nothing else changes its timers meanwhile)."""
        end = self.now + seconds
        self._heard = set()
        self.deliver()
        nexts = {n: lua.globals().NEXT_DUE() for n, lua in self.clients.items()}
        while True:
            dues = [(nexts[n], n) for n in self.clients if n not in self.suspended]
            dues = [(d, n) for d, n in dues if d is not None and d <= end + 1e-9]
            wire = self._next_wire(end)
            if not dues and wire is None:
                break
            t = min([d for d, _ in dues] + ([wire] if wire is not None else []))
            self.now = max(self.now, t)
            self._heard = set()
            for d, n in dues:
                if d <= self.now + 1e-9:
                    g = self.clients[n].globals()
                    g.NOW = self.now
                    g.RUN_DUE()
                    self._heard.add(n)
                    break
            self.deliver()
            for n in self._heard:
                if n in self.clients:
                    nexts[n] = self.clients[n].globals().NEXT_DUE()
        self.now = end
        for lua in self.clients.values():
            lua.globals().NOW = self.now

    def run_only(self, name):
        """Run this client's timers that are due by now, and nobody else's"""
        g = self.g(name)
        g.NOW = self.now
        g.RUN_DUE()
        self.deliver()

    def suspend(self, name):
        """The player's computer sleeps: its timers stop and messages wait for it"""
        self.suspended[name] = self.now

    def resume(self, name):
        """It wakes up: every timer that came due while it slept runs at once, then the waiting messages arrive"""
        self.suspended.pop(name)
        g = self.g(name)
        g.NOW = self.now
        g.RUN_DUE()
        self.deliver()

    def settled(self):
        """Nothing left on the wire and no client with a message in its send queue"""
        return not self.wire and not self.outbox and all(
            lua.globals().PR.QueueSize() == 0 for lua in self.clients.values())

    def busy(self):
        """Something still under way: a message on the wire or in a send queue, or a check waiting for answers"""
        return not self.settled() or any(
            lua.globals().PR.check and not lua.globals().PR.check.done for lua in self.clients.values())

    def settle(self, quiet=None, limit=120):
        """Run until the group is quiet: nothing busy and no message sent for `quiet` seconds (default: the longest
        wait before an answer or an ask goes out, read from the add-on). Returns the seconds it ran; raises when the
        group is still busy after `limit` seconds (a loop that never ends is a bug, not a slow test)."""
        quiet = timer("WAIT") if quiet is None else quiet
        start, last_sent, step = self.now, len(self.sent), 0.25
        calm = 0.0
        while calm < quiet - 1e-9:
            if self.now - start > limit:
                raise AssertionError("the group is still busy after %g s" % limit)
            self.run(step)
            if self.busy() or len(self.sent) != last_sent:
                calm, last_sent = 0.0, len(self.sent)
            else:
                calm += step
        return self.now - start

    def check(self, name, msg=""):
        """`/allset` (or `/allset <msg>`) on this player's client, then run until the group is quiet"""
        self.slash(name, msg)
        return self.settle()

    def slash(self, name, msg):
        g = self.g(name)
        g.NOW = self.now
        g.SlashCmdList.ALLSET(msg)
        self.deliver()

    def set_required(self, name, folders):
        """The leader's required add-ons, as the config UI to come will set them (no /allset require since 4 Dec 2026)"""
        lua = self.clients[name]
        g = lua.globals()
        g.NOW = self.now
        g.PR.SetRequired(lua.table_from(list(folders)))
        self.deliver()

    def rule(self, name, rule, on, min_=None):
        """A rule switched on or off, or the durability minimum set, as the config UI to come will (no commands since
        4 Dec 2026)"""
        g = self.g(name)
        g.NOW = self.now
        if min_ is not None:
            g.PR.SetDurabilityMin(min_)
        g.PR.SetRuleEnabled(rule, on)
        self.deliver()

    def require(self, name, *folders):
        self.set_required(name, list(self.g(name).PR.Required().values()) + list(folders))

    def last(self, name):
        """The last check's result as this player's badges and panels show it (AllSet keeps no summary since 9 Dec
        2026, when its chat lines went): None before the first check is done; counts and names by look; broken: who has
        AllSet and breaks a rule that is on (a red value, or a required add-on missing; "Not ready" until 22 Dec 2026)"""
        g = self.g(name)
        check_ = g.PR.check
        if check_ is None or not check_.done:
            return None
        out = {"installed": 0, "total": 0, "missing": [], "offline": [], "broken": [], "checking": []}
        for m in check_.roster.values():
            guid = m.guid
            look = g.PR.Look(guid)
            who = g.PR.Get(guid, "game.displayName") or m.name
            out["total"] += 1
            if look == "installed" or (look == "checking" and g.PR.Get(guid, "allset.state") == "yes"):
                out["installed"] += 1
            if look in ("missing", "offline", "checking"):
                out[look].append(who)
            if look == "installed" and len(g.PR.Violations(guid)):
                out["broken"].append(who)
        return out

    def allset_lines(self, name):
        """What AllSet itself wrote to this player's chat (its commands' answers only since 9 Dec 2026)"""
        return [m for m in self.prints(name) if m.startswith("|cffffcc00AllSet|r: ")]




def routine(m):
    """The heartbeat (a hello every 60 s), a query asked again of players whose answer didn't arrive, and a watch (W:
    an open details panel says whom it shows, every 30 s)"""
    return is_hello(m) or is_query(m, everyone=False) or m.startswith("W;")


def news(sent):
    """Messages sent, without the routine ones: (sender, message, channel)"""
    return [x for x in sent if not routine(x[1])]


def add_client(w, name, version="1", late_roster=False):
    """late_roster: the game reports the group only after the login (the test fires PLAYER_ENTERING_WORLD, then
    w.sync_roster() and GROUP_ROSTER_UPDATE)"""
    idx = next(i for i, m in enumerate(w.members) if key_of(m) == name)
    w.clients[name] = w._client(idx, version, alone=late_roster)
    if not late_roster:
        w.sync_roster()


# What the rules count of a food row (Rules.lua, PR.FoodCounts and PR.FoodFit): "buff,drinks,health,mana",
# "-" for drinks and mana potions without mana, as the food row itself said before the rules applied the limits
# (5 Dec 2026). The rows carry raw numbers; these show what a leader's AllSet makes of them.
_COUNTS_LUA = """function(c)
    if not c then return nil end
    if not c.known then return "unknown" end
    return ("%d,%s,%d,%s"):format(c.buff, c.drinks and tostring(c.drinks) or "-", c.healthPotions,
                                     c.manaPotions and tostring(c.manaPotions) or "-")
end"""


def food_counts(w, viewer, member):
    """The member's food row as the viewer's rules count it, with the viewer's view of their level and maxima"""
    c = w.clients[viewer]
    return c.eval(_COUNTS_LUA)(c.eval("PR.FoodCounts")(w.guid(member)))


def own_food_counts(client):
    """A client's own food row (PR.OwnRow, as it would send it) counted by the rules with its own level and maxima,
    "unknown-..." for an unknown row"""
    return client.eval("""function(fmt)
        local value = PR.OwnRow("food").value
        local row = PR.DecodeFood(value)
        if not row.known then return value end
        local function K(v) if type(v) == "number" and not PR.Secret(v) and v > 0 then return v end end
        local level, hm, mm = K(UnitLevel("player")), K(UnitHealthMax("player")), K(UnitPowerMax("player", 0))
        local c = { known = true, buff = 0, drinks = row.mana and 0 or nil, healthPotions = 0,
                    manaPotions = row.mana and 0 or nil }
        for _, e in ipairs(row.entries) do
            if not PR.FoodFit(e, level, hm, mm) then
                if e.buff then c.buff = c.buff + e.count end
                if e.drink and c.drinks then c.drinks = c.drinks + e.count end
                if e.health then c.healthPotions = c.healthPotions + e.count end
                if e.mana and c.manaPotions then c.manaPotions = c.manaPotions + e.count end
            end
        end
        return fmt(c)
    end""")(client.eval(_COUNTS_LUA))


# The rules that came on 7 Dec 2026 or later (Rules.lua): off in the scenarios unless asked for
NEW_RULES = ["framerate", "network", "bags", "buff-food", "drinks", "healing-potions", "mana-potions", "pet-food",
             "weapon-poison", "fit"]


def party():
    return [dict(name="Arin Lightbringer", cls="PALADIN", addon=True, role="TANK", level=21, map="Westfall"),
            dict(name="Borin Stonehand", cls="WARRIOR", addon=True, role="DAMAGER", level=20, map="Westfall", near=True),
            dict(name="Cira Moonwhisper", cls="DRUID", addon=True, role="HEALER", level=19, map="Stormwind City"),
            dict(name="Dax Ironfoot", cls="HUNTER", addon=False, role="DAMAGER", level=18, map="Westfall", near=True, afk=True),
            dict(name="Eli Dawnshade", cls="PRIEST", addon=True, online=False, role="HEALER", level=20)]


LEAD = "Arin Lightbringer"


def head_drawn(h):
    """Header A as drawn (Header.lua, h.Drawn): the envelope, the experience bar's fill, rested stretch and colour, the
    zone, the level ("Level 22 Paladin"'s number)"""
    d = h.Drawn()
    return {"mail": bool(d.mail), "xp": None if d.xp is None else round(d.xp, 3),
            "stretch": None if d.stretch is None else round(d.stretch, 3),
            "xpColor": tuple(round(x, 2) for x in d.xpColor.values()) if d.xpColor else None,
            "zone": d.zone, "level": d.level}


def V(o, path):
    """A row's value in the player's column (w.open, w.details): V(o, "Bags/Bags") -> "24/36 used" """
    return o["rows"].get(path)


def G(o, name):
    """A group of the column's values as drawn: "System: AddOns = 1/1; Framerate = 60 fps; Network = 40 ms" """
    for x in o["groups"]:
        if x == name or x.startswith(name + ":"):
            return x
    return None


def addon_party(shipped=False):
    p = party()
    if shipped:                             # the leader's list as AllSet ships it, nothing saved yet
        p[0]["required"] = None
    p[0]["addons"] = {"BugSack": "loaded", "BugGrabber": "loaded", "Details": "loaded"}
    p[1]["addons"] = {"BugSack": "loaded", "BugGrabber": "loaded", "Details": "loaded"}
    p[2]["addons"] = {"BugSack": "disabled", "BugGrabber": "loaded"}
    return p


def talent_party():
    p = addon_party()
    p[2]["unspent"] = 2
    return p


SOLO = "Solo Person"


def click_minimap(w, who):
    """A left click on the minimap button (the AllSet window on its Details tab, when it isn't open yet): your own
    column as drawn"""
    g = w.g(who)
    g.NOW = w.now
    g.COLUMN = g.UnitGUID("player")
    if not g.AllSetPartyPanel.shown:
        mb = g.PR.MinimapButton()
        mb.sc.OnClick(mb, "LeftButton")
    return w.details(who)


# ------------------------------------------------------------------------------------------------------------------
# Character fingerprints (CharacterFingerprint.lua): the lines /allset-tests saves, pasted from a real group, rebuild a player
CHARACTER_LINE = re.compile(r"^Character/(.+?)(?:/([A-Za-z][\w.]*))? = (\{.*\})$")


def parse_character(text):
    """The players in a pasted self test's (or TESTS.CharacterFingerprint's) lines: {name: {"guid", "you", "entries": {key: literal}}},
    in their order. Every other line of the run is skipped, so the whole results window's text can be pasted."""
    players, ev = {}, LUA.LuaRuntime().eval
    for line in text.splitlines():
        m = CHARACTER_LINE.match(line.strip())
        if not m:
            continue
        name, key, literal = m.groups()
        if key is None:
            head = ev(literal)
            players[name] = {"guid": head.guid, "you": bool(head.you), "entries": {}}
        elif name in players:
            players[name]["entries"][key] = literal
    return players


def character_values(text, name):
    """One player's values as Python ({"game.level": 19, "bags": {...}}): rows and tables as plain dicts and lists"""
    lua = LUA.LuaRuntime()
    return {k: lua_plain(lua.eval(lit)["value"], 12) for k, lit in parse_character(text)[name]["entries"].items()}


STATUS_FLAG = {"afk": "afk", "dnd": "dnd", "dead": "dead", "ghost": "ghost"}


def character_member(text, name, **more):
    """A World member as the game showed the player in the fingerprint (name, GUID, class, level, role, zone, status),
    with no AllSet client of their own: load_character gives the viewer what their AllSet sent. more: other fields."""
    p = parse_character(text)[name]
    v = character_values(text, name)
    m = dict(name=name, guid=p["guid"], cls=v.get("game.classFile") or "WARRIOR", addon=False,
             online=v.get("game.status") != "offline")
    for key, field in (("game.level", "level"), ("game.role", "role"), ("game.zone", "map"), ("game.faction", "faction")):
        if v.get(key) is not None:
            m[field] = v[key]
    if v.get("game.status") in STATUS_FLAG:
        m[STATUS_FLAG[v["game.status"]]] = True
    m.update(more)
    return m


def load_character(w, viewer, text, name):
    """Put one player's fingerprint into the viewer's cache (tests/load_character.lua): their AllSet's rows as
    heard from the network, what the game showed of them, their AllSet's state. The player must be in w's group, with
    the fingerprint's GUID (character_member)."""
    p = parse_character(text)[name]
    g = w.g(viewer)
    g.NOW = w.now
    for key, literal in p["entries"].items():
        if key.startswith("check."):            # the viewer's own check of them, not the player's state
            continue
        g.LOAD_CHARACTER(p["guid"], key, literal, "network")


def bag_party():
    p = party()
    p[1]["bags"] = {0: dict(total=16, free=2), 1: dict(total=20, free=10),
                    2: dict(total=24, free=4, family=4, **{"class": 1, "sub": 1}),
                    3: dict(total=18, free=18, family=1, **{"class": 11, "sub": 2}),
                    4: dict(total=12, free=6, family=4, **{"class": 1, "sub": 1}),
                    5: dict(total=30, free=29, **{"class": 1, "sub": 11})}
    p[2]["no_bags"] = True
    return p


def pet_party():
    p = party()[:4]
    p[3].update(addon=True, level=40, pet=(40, ["Meat", "Fish"]))
    # Boar meat (item level 7) is too far below a level 40 pet; sausage (25, Meat) and trout (45, Fish) count, bread
    # isn't in the diet
    p[3]["contents"] = {0: {1: [769, 20], 2: [3220, 5], 3: [4542, 10]}, 1: {4: [8365, 8]}}
    return p


def details_party():
    p = party()
    p[0]["new_rules"] = True                # the panel's colours as AllSet's own rules make them
    # Arin, paladin level 21 (mana): two normal bags and a reagent bag, buff and plain food, no drinks; shoulders
    # with durability, a ring without
    p[0]["bags"] = {0: dict(total=16, free=2), 1: dict(total=20, free=10),
                    5: dict(total=6, free=4, **{"class": 1, "sub": 11})}
    # Healing Potion (level 12, 32% of 985 health), Lesser Mana Potion (14, 32% of 1000 mana) and Minor Mana Potion (5,
    # 16%) fit level 21
    p[0]["contents"] = {0: {1: [3220, 51], 2: [4542, 10], 3: [929, 2], 4: [2455, 7], 5: [3385, 6]}}
    p[0]["durability"] = {3: [70, 70], 5: [20, 100]}
    p[0]["equipped"] = {3: 27, 5: 25, 11: 22}
    # the levels Arin's game says the items require: shoulders 20, chest 12, ring 5 (the others: none)
    p[0]["req"] = {50003: 20, 50005: 12, 50011: 5}
    # Borin, warrior level 20 (no mana): no drinks row
    p[1]["contents"] = {0: {1: [4542, 4]}}
    return p


def tip_now(w, viewer):
    """The hover as it is now, after the Details tab's next looks (twice a second in the game): one fills it with what
    came, the next with the names that first look asked the game for"""
    for _ in range(3):
        w.details(viewer)
    return list(w.g(viewer).SHOWN_TIP().lines.values())


def tip_scale(g):
    """The scale the hover shown now draws (Hover.lua): (kind, value, its words) or None"""
    f = g.PR.HoverOverlay(g.SHOWN_TIP())
    if not (f and f.shown and f.scaleKind):
        return None
    return f.scaleKind, f.scaleValue, list(f.scaleTicks.values()) if f.scaleTicks else []


def tip_details(g):
    """The small grey details the hover shown now draws after names (Hover.lua's overlay: "Rank 4")"""
    f = g.PR.HoverOverlay(g.SHOWN_TIP())
    if not (f and f.shown):
        return []
    sec = tuple(g.PR.HOVER.SECONDARY.values())
    return [f.texts[i].text for i in range(1, f.tused + 1)
            if f.texts[i].shown and (f.texts[i].r, f.texts[i].g, f.texts[i].b) == sec]


def tip_badge(g):
    """The header's badge on the hover shown now: (text, (r, g, b)) or None"""
    f = g.PR.HoverOverlay(g.SHOWN_TIP())
    if not (f and f.shown and f.badge):
        return None
    return f.badgeText.text, (round(f.badge.r, 2), round(f.badge.g, 2), round(f.badge.b, 2))


def kinds_sent(w, start, item=None):
    return [m for _, m, _ in w.sent[start:] if item is None or wire(m)[1].get("item") == item]


def open_turned_in(w, name=None):
    """The party panel's Turned in open, for the tests of its lines (folded at first since 23 Dec 2026; party_fold.py)"""
    name = name or LEAD
    w.g(name).PR.SetSetting("questSections", w.clients[name].table_from({"turnedIn": False}))


def play(w, viewer, seconds, step=0.25):
    """Time passes as in the game: timers, messages, the open details, party and dungeon panels' OnUpdate and the motion
    driver's (Motion.lua, while something moves) every frame (step s)"""
    g, t = w.g(viewer), 0.0
    while t < seconds - 1e-9:
        w.run(step)
        t += step
        for f in (g.AllSetDetailsPanel, g.AllSetPartyPanel, g.AllSetDungeonPanel):
            if f.shown and f.sc.OnUpdate:
                f.sc.OnUpdate(f, step)
        d = g.PR.Motion.driver
        if d.sc.OnUpdate:
            d.sc.OnUpdate(d, step)


def refused(w):
    total = 0
    for lua in w.clients.values():
        for v in lua.globals().REFUSED.values():
            total += v
    return total


LONG = ["Some-Really-Long-AddOn-Folder-Name-Number-%02d" % i for i in range(10)]


def big_raid(addons=True):
    return [dict(name="Raider %02d Longlastname" % i, cls=classes[i % 9], addon=True,
                 addons={n: "loaded" for n in LONG} if addons else {}) for i in range(40)]


RL = "Raider 00 Longlastname"


def mismatches(w, viewer):
    """Rows the viewer should hold and doesn't: (member, item) for every item the owner announced that this viewer knows,
    held with the owner's own fingerprint right now (a heartbeat item, framerate and network: held, its value may be up to a
    hello behind the owner's, Items.lua)"""
    g = w.g(viewer)
    bad = []
    for m in w.members:
        k = key_of(m)
        if k == viewer or k not in w.clients or not m["online"]:
            continue
        owner = w.g(k)
        for item in g.PR.ITEMS.values():
            if not owner.PR.ITEM_BY_NAME[item.name] or item.onDemand:     # fetched only on hover (test 47b)
                continue
            own = owner.PR.OwnRow(item.name).fp
            if own is None:
                continue
            e = g.PR.CacheEntry(m["guid"], item.name)
            if g.PR.RowStatus(m["guid"], item.name) != "here" or (e.fp != own and not item.beat):
                bad.append((k, item.name))
    return bad


# Every class, in the order the raids of the tests fill them
classes = ["WARRIOR", "MAGE", "PRIEST", "ROGUE", "DRUID", "HUNTER", "WARLOCK", "PALADIN", "SHAMAN"]


def report_lines(res, verbose):
    """The lines a run prints: every check with -v, otherwise only the failed ones, each failed one followed by its
    detail, indented; then the summary line. An entry is (ok, name) or (ok, name, detail)."""
    lines, passed, failed = [], 0, 0
    for r in res:
        ok, n, detail = (tuple(r) + (None,))[:3]
        if not n:
            continue
        passed, failed = passed + bool(ok), failed + (not ok)
        if verbose or not ok:
            lines.append(("PASS " if ok else "FAIL ") + n)
            if not ok and detail:
                lines.append("     " + str(detail))
    return lines + ["%d passed, %d failed" % (passed, failed)]




# What the network and memory tests share
def turn_on(w, who, folder):
    """The player turns an add-on on and it loads (load on demand): their addons row changes without a reload"""
    for a in w.g(who).ADDONS.values():
        if a.folder == folder:
            a.state = "loaded"
    w.fire(who, "ADDON_LOADED", folder)


def judged(g, guid, look):
    """The look, "broken" for a player with AllSet who breaks a rule that is on (a red value, or a required add-on
    missing)"""
    return "broken" if look == "installed" and len(g.PR.Violations(guid)) else look


def looks(w, viewer):
    """What the viewer's state says about every member, with the rules on top (judged)"""
    g = w.g(viewer)
    g.NOW = w.now
    return {key_of(m): judged(g, m["guid"], g.PR.Look(m["guid"])) for m in w.members}




def stuck(w, viewer):
    """Work left over on the viewer's client: asks waiting, rows half arrived, messages in the queue"""
    g = w.g(viewer)
    return g.PR.asksWaiting, g.PR.RowsArriving(), g.PR.QueueSize(False)


def roster_update(w):
    w.sync_roster()
    for n in list(w.clients):
        w.fire(n, "GROUP_ROSTER_UPDATE")


CIRA, BORIN, DAX, ELI = "Cira Moonwhisper", "Borin Stonehand", "Dax Ironfoot", "Eli Dawnshade"
TRUTH = {LEAD: "installed", BORIN: "installed", CIRA: "broken", DAX: "missing", ELI: "offline"}
