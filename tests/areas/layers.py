"""The layers (architecture review, 7 Dec 2026): every file's layer line, the links between layers, the game API by
layer, one owner each. Static: it reads the files, it runs nothing, so it sees every code path.

Run alone: python tests/run_tests.py layers   (the harness: tests/harness.py)

The layer table lives in the code: every Lua file in AllSet.toc starts with one line, `-- Layer: <layer>`. A file may
use a `PR.` name another file defines only along ALLOWED below (or a name in DATA or DOORS). A link against the layers
fails, unless it is on KNOWN with its finding number from the review; a KNOWN entry that no longer occurs fails too
(fixed: take it off), so the list only shrinks. A new KNOWN entry needs Holger's OK in the pull request.
"""
import os
import re

from harness import *  # noqa: F401,F403

# Bottom to top. shared: helpers and data everyone may use (Util, Settings, GameData); cache: the values; game: what
# this client reads from the game (each area's reader, and its decoder beside it); network: the group table on the
# wire; rules: what a value means; presentation: windows, badges, chat lines; wiring: Core.lua, the events that set
# everything going; interface: Interface.lua, _G.AllSet, the one door into AllSet for code outside it (Holger, 8 Dec
# 2026), which may forward to every layer below; tools: the self test and its report, which reach AllSet only through
# the interface.
# texts: AllSet_Bosses, the texts the game loads on demand (Holger, 23 Dec 2026), which hand themselves over through the
# interface.
LAYERS = ("shared", "cache", "game", "network", "rules", "presentation", "wiring", "interface", "tools", "texts")
ALLOWED = {
    "shared": {"shared"},
    "cache": {"cache", "shared"},
    "game": {"game", "cache", "shared"},
    "network": {"network", "cache", "shared"},
    "rules": {"rules", "cache", "shared"},
    "presentation": {"presentation", "rules", "cache", "shared"},
    "wiring": set(LAYERS) - {"interface", "tools", "texts"},
    "interface": set(LAYERS) - {"tools", "texts"},
    "texts": {"interface"},
    "tools": {"tools", "interface"},
}
# The names of a game file that read only the cache or static data (decoded rows, their views, slot and state
# tables): usable from the layers that show or judge values, and from the network layer
DATA = {
    "Equipment.lua": {"Gear", "EQUIPMENT_SLOTS", "SlotName"},
    "AddOns.lua": {"ADDON_STATES", "AddOnStateInfo"},
    "Talents.lua": {"TALENT_LEVEL"},
    "Quests.lua": {"QuestServerTime", "QuestRecent", "RecentTurnIns"},     # the realm's clock, and a turn-in's age by it
    "Bags.lua": {"BagTypeName"},          # the game's own name for a bag type, static
    # the minutes left on a decoded Hearthstone, by the realm's clock (like QuestServerTime), and its item ID
    "Hearthstone.lua": {"HearthstoneMinutesLeft", "HEARTHSTONE_ID"},
}
DATA_FROM = {"network", "rules", "presentation"}
# Items.lua, the group table's schema, binds each item to its reader and decoder in the file of its area
SCHEMA = ("Items.lua", re.compile(r"^(Read|Decode)\w+$|^WithBagSnapshot$"))
# Doors: a name of one layer that a higher or lower layer calls on purpose (file, name): from layers. The windows say
# what they show (the watch, and an onDemand row to fetch) and have the game's view of a player read into the cache
# right before they look; they never look at the network's or the game's state themselves.
DOORS = {
    ("Watch.lua", "Showing"): {"presentation"},
    ("RowSync.lua", "AskOnDemand"): {"presentation"},
    ("Game.lua", "RefreshMember"): {"presentation"},
    ("Game.lua", "RefreshQuestTitles"): {"presentation"},
    ("Game.lua", "RefreshSpellIcons"): {"presentation"},
    ("Game.lua", "RefreshSpellNames"): {"presentation"},
    ("Game.lua", "RefreshTalentNames"): {"presentation"},
    # the quest panel (11 Dec 2026): your own quest's page, counts and reward items read into the cache; and its three
    # buttons, which act on your own quest log
    ("Game.lua", "RefreshQuestPage"): {"presentation"},
    # the Dungeons tab's side panel (23 Dec 2026): the titles of its quests and the names of the open boss's drops
    ("Game.lua", "RefreshDungeonNames"): {"presentation"},
    ("Game.lua", "RefreshDropNames"): {"presentation"},
    # the boss window has the game load the add-on with the bosses' texts, right before it looks for one
    ("AddOns.lua", "LoadBossTexts"): {"presentation"},
    ("Quests.lua", "AbandonQuest"): {"presentation"},
    ("Quests.lua", "ShareQuest"): {"presentation"},
    ("Quests.lua", "TrackQuest"): {"presentation"},
    # a reader with a timer of its own (Performance.lua) says its rows may have changed; the network layer reads,
    # stores and announces them
    ("RowSync.lua", "OwnRowsChanged"): {"game"},
    # who sent a message, and the unit of a player: the network layer asks the roster (review F2, 7 Dec 2026)
    ("Roster.lua", "SenderGUID"): {"network"},
    ("Roster.lua", "UnitForGUID"): {"network"},
    ("Roster.lua", "IsLeader"): {"network"},
}
# Calls up the layers go through the wiring (review F2): a lower layer says what happened with PR.Call("Name", ...),
# and only Core.lua registers what it does about it, with PR.Handle("Name", fn). Every name called is handled once.
HANDLERS = "wiring"
# Links against the layers still in the code: (file, name) -> finding number in the review
# https://claude.ai/artifact/TLaD16rDnpt1gWxUvkY2BU
KNOWN = {
}

# The game names cache, rules and the saved file may use: the clock only
NO_GAME = {"cache", "rules"}
NO_GAME_FILES = {"Messages.lua", "Settings.lua", "GameData.lua"}
CLOCK = {"GetTime", "time", "date"}


def code_of(text):
    """The file's Lua without comments and string contents (a `PR.` in a comment or a text is no link)"""
    text = re.sub(r"--\[(=*)\[.*?\]\1\]", "", text, flags=re.S)
    out = []
    for line in text.split("\n"):
        line = re.sub(r'"(?:[^"\\]|\\.)*"', '""', line)
        line = re.sub(r"'(?:[^'\\]|\\.)*'", "''", line)
        out.append(line.split("--")[0])
    return out


def toc_files(toc, folder=""):
    return [folder + l.strip() for l in open(os.path.join(REPO, toc), encoding="utf-8")
            if l.strip().endswith(".lua") and not l.startswith("#")]


# AllSet's files, then AllSet-Tests' (the self test's add-on, its own folder since 8 Dec 2026), each in its toc's order
ALLSET_TOC = toc_files("AllSet.toc")
TESTS_TOC = toc_files(os.path.join("AllSet-Tests", "AllSet-Tests.toc"), "AllSet-Tests/")
# and AllSet_Bosses', in AllSet's zip, loaded on demand (23 Dec 2026)
TEXTS_TOC = toc_files(os.path.join("AllSet_Bosses", "AllSet_Bosses.toc"), "AllSet_Bosses/")
TOC = ALLSET_TOC + TESTS_TOC + TEXTS_TOC
SRC = {f: open(os.path.join(REPO, f), encoding="utf-8").read() for f in TOC}
CODE = {f: code_of(s) for f, s in SRC.items()}

# 1. Every file names its layer, on its first line
layer = {}
for f in TOC:
    m = re.match(r"-- Layer: (\w+)\n", SRC[f])
    layer[f] = m and m.group(1)
check_eq(sorted(f for f in TOC if layer[f] not in LAYERS), [],
         "layers: every file in AllSet.toc starts with \"-- Layer: <layer>\" naming one of %s" % ", ".join(LAYERS))

# The allowed links run one way only: no two layers may use each other
two_way = sorted((a, b) for a in LAYERS for b in ALLOWED[a] if a < b and a in ALLOWED[b]
                 and "wiring" not in (a, b) and "interface" not in (a, b))
check_eq(two_way, [], "layers: the allowed links run one way, bottom to top (no two layers use each other)")

# Who defines each PR. name: `function PR.X(`, `PR.X = ` and `PR.X, PR.Y = `, in load order (the first one owns it)
DEF_LINE = re.compile(r"^\s*(?:local\s+)?function\s+PR\.(\w+)\s*\(|^\s*((?:PR\.\w+\s*,\s*)*PR\.\w+)\s*=(?!=)")
owner, assigned = {}, {}
for f in TOC:
    for i, line in enumerate(CODE[f], 1):
        m = DEF_LINE.match(line)
        if not m:
            continue
        for n in ([m.group(1)] if m.group(1) else re.findall(r"PR\.(\w+)", m.group(2))):
            owner.setdefault(n, f)
            assigned.setdefault(n, set()).add(f)

# 2. Every name used from another file follows the allowed links
found, against = set(), []
for f in TOC:
    if layer[f] not in LAYERS:
        continue
    for i, line in enumerate(CODE[f], 1):
        for n in re.findall(r"\bPR\.(\w+)", line):
            o = owner.get(n)
            if not o or o == f or layer.get(o) not in LAYERS:
                continue
            frm, to = layer[f], layer[o]
            if to in ALLOWED[frm]:
                continue
            if frm in DATA_FROM and n in DATA.get(o, ()):
                continue
            if f == SCHEMA[0] and to == "game" and SCHEMA[1].match(n):
                continue
            if frm in DOORS.get((o, n), ()):
                continue
            if (f, n) in KNOWN:
                found.add((f, n))
                continue
            against.append("%s:%d PR.%s: %s may not use %s (%s)" % (f, i, n, frm, to, o))
check_eq(sorted(set(against)), [], "layers: every PR. name a file uses from another file follows the allowed links")
check_eq(sorted("%s PR.%s (%s)" % (f, n, KNOWN[(f, n)]) for f, n in KNOWN if (f, n) not in found), [],
         "layers: every known exception still occurs (fixed: take it off KNOWN)")
check_eq(sorted("%s %s" % (f, sorted(names)) for f, names in DATA.items()
                if layer.get(f) != "game" or any(owner.get(n) != f for n in names)), [],
         "layers: every DATA name is defined in its game file")

# 3. Cache, rules, Messages, Settings and GameData use no game API but the clock
luacheckrc = open(os.path.join(REPO, ".luacheckrc"), encoding="utf-8").read()
game_part = luacheckrc[luacheckrc.index("-- The game's API that AllSet reads"):]
game_part = game_part[:game_part.index("\n}\n")]
GAME = set(re.findall(r'"([A-Za-z_]\w*)"', game_part)) | set(re.findall(r"\b([A-Za-z_]\w*)\s*=\s*\{", game_part))
GAME -= {"read_globals"} | CLOCK
check(len(GAME) > 50, "layers: the game names are read from .luacheckrc", len(GAME))
api = []
for f in TOC:
    if layer[f] in NO_GAME or f in NO_GAME_FILES:
        for i, line in enumerate(CODE[f], 1):
            for n in re.findall(r"(?<![\w.:])([A-Za-z_]\w*)", line):
                if n in GAME:
                    api.append("%s:%d %s" % (f, i, n))
check_eq(api, [], "layers: cache, rules, Messages, Settings and GameData use no game API but the clock")
check_eq(sorted("%s:%d" % (f, i) for f in TOC if layer[f] in NO_GAME or f in NO_GAME_FILES
                for i, line in enumerate(CODE[f], 1) if re.search(r"\bPR\.GameAPI\b", line)), [],
         "layers: cache, rules, Messages, Settings and GameData use no function of the game seam (PR.GameAPI)")

# 3b. The game seam (Holger, 9 Dec 2026, way B; risk 2 of the task: a direct call makes a simulation half real): AllSet
# reaches every function on the seam's one list (PR.GAME_API, Util.lua) through PR.GameAPI only. Util.lua fills it;
# no other file of AllSet names one of them as the game's (`UnitGUID(`, `C_Map.GetBestMapForUnit`, a model's `:SetUnit(`).
_seam_src = re.search(r"PR\.GAME_API = \{(.*?)\}", SRC["Util.lua"], re.S)
SEAM = re.findall(r'"([\w.]+)"', _seam_src.group(1)) if _seam_src else []
check(len(SEAM) >= 25 and "UnitGUID" in SEAM and "C_ChatInfo.SendAddonMessage" in SEAM and "SetModelUnit" in SEAM,
      "layers: the game seam's list is read from Util.lua", SEAM)
_seam_patterns = []
for entry in SEAM:
    if entry == "SetModelUnit":
        _seam_patterns.append((entry, re.compile(r":SetUnit\s*\(")))
    elif entry == "SetModelCreature":
        _seam_patterns.append((entry, re.compile(r":SetCreature\s*\(")))
    else:
        _seam_patterns.append((entry, re.compile(r"(?<![\w.:])%s\b" % re.escape(entry))))
_direct = sorted("%s:%d %s" % (f, i, entry) for f in ALLSET_TOC if f != "Util.lua"
                 for i, line in enumerate(CODE[f], 1) for entry, pat in _seam_patterns if pat.search(line))
check_eq(_direct, [], "layers: no file of AllSet but Util.lua calls a function of the game seam directly (PR.GameAPI.X, not X)")
# The guard sees what it guards: a direct call in a line of code is found
check(any(p.search("local g = UnitGUID(unit)") for _, p in _seam_patterns)
      and any(p.search("C_ChatInfo.SendAddonMessage(a, b)") for _, p in _seam_patterns)
      and any(p.search("ch:SetUnit(unit)") for _, p in _seam_patterns)
      and any(p.search("m:SetCreature(npc)") for _, p in _seam_patterns)
      and not any(p.search("PR.GameAPI.UnitGUID(unit)") or p.search("PR.UnitForGUID(g)") for _, p in _seam_patterns),
      "layers: the seam guard finds a direct call and passes a call through PR.GameAPI")


# The interface (Holger, 8 Dec 2026: "AllSet exposes information generically through a defined interface"): its
# groups list PR names, forwarded when looked up. Guard 2: the tools reach AllSet through it only, by its groups'
# listed names; they name no PR and no ns.PR.
IFACE = SRC["Interface.lua"]
GROUPS = {g: set(re.findall(r'"(\w+)"', body)) for g, body in re.findall(r"(\w+) = Group\(\{(.*?)\}\)", IFACE, re.S)}
check(len(GROUPS) >= 8, "layers: the interface's groups are read from Interface.lua", sorted(GROUPS))
check_eq([f for f in TOC if layer[f] == "interface"], ["Interface.lua"], "layers: Interface.lua is the interface layer, alone")
check_eq(ALLSET_TOC[-1:], ["Interface.lua"], "layers: the interface loads after every other file of AllSet")
# Guard 1, the folder (Holger, 8 Dec 2026): what a player's game runs while they play is AllSet's; what only the self
# test or the tests need is AllSet-Tests'
check_eq(sorted(f for f in ALLSET_TOC if layer[f] == "tools"), [], "layers: AllSet.toc names no tools file (they are AllSet-Tests')")
check_eq(sorted(f for f in TESTS_TOC if layer[f] != "tools"), [], "layers: every file of AllSet-Tests is a tools file")
_lua_on_disk = sorted(f for f in os.listdir(REPO) if f.endswith(".lua"))
check_eq(sorted(set(_lua_on_disk) - set(ALLSET_TOC)), [], "layers: every Lua file in AllSet's folder is in AllSet.toc")
_tests_on_disk = sorted("AllSet-Tests/" + f for f in os.listdir(os.path.join(REPO, "AllSet-Tests")) if f.endswith(".lua"))
check_eq(sorted(set(_tests_on_disk) - set(TESTS_TOC)), [], "layers: every Lua file in AllSet-Tests' folder is in its toc")
_texts_on_disk = sorted("AllSet_Bosses/" + f for f in os.listdir(os.path.join(REPO, "AllSet_Bosses")) if f.endswith(".lua"))
check_eq((TEXTS_TOC, _texts_on_disk), (["AllSet_Bosses/BossTexts.lua"],) * 2, "layers: AllSet_Bosses is one file, the bosses' texts")
check_eq([[l.split("(")[0] for l in CODE[f] if l and l[0] not in " })"] for f in TEXTS_TOC], [["AllSet.Data.SetBossTexts"]],
         "layers: the bosses' texts are one call of the interface, no global of their own")
_assigned_anywhere = set(re.findall(r"\bPR\.(\w+)\s*=(?!=)", "\n".join("\n".join(CODE[f]) for f in TOC if layer[f] != "tools")))
check_eq(sorted("%s.%s" % (g, n) for g, names in GROUPS.items() for n in names
                if n not in _assigned_anywhere and n not in owner), [],
         "layers: every name the interface lists is one AllSet defines")
TOOL_FILES = [f for f in TOC if layer[f] == "tools"]
_bad = []
for f in TOOL_FILES + TEXTS_TOC:
    for i, line in enumerate(CODE[f], 1):
        if re.search(r"\bPR\b", line):
            _bad.append("%s:%d names PR" % (f, i))
        for g in re.findall(r"\bAllSet\.(\w+)", line):
            if g not in GROUPS and g != "Version":
                _bad.append("%s:%d AllSet.%s is no group of the interface" % (f, i, g))
        for g, n in re.findall(r"(?<![\w.])(%s)\.(\w+)" % "|".join(GROUPS), line):
            if n not in GROUPS[g]:
                _bad.append("%s:%d %s.%s is not on the interface's %s list" % (f, i, g, n, g))
        for g, n in re.findall(r"\bAllSet\.(\w+)\.(\w+)", line):
            if g in GROUPS and n not in GROUPS[g]:
                _bad.append("%s:%d AllSet.%s.%s is not on the interface's list" % (f, i, g, n))
check_eq(_bad, [], "layers: the tools reach AllSet only through its interface (AllSet.<group>.<listed name>), never PR")
check_eq(sorted(f for f in TOC if layer[f] not in ("tools", "texts") and f != "Interface.lua" and any("AllSet." in l for l in CODE[f])), [],
         "layers: AllSet's own files use PR, not its interface")
check_eq(sorted(f for f in TOC if layer[f] != "interface" and any(re.search(r"_G\.AllSet\b", l) for l in CODE[f])), [],
         "layers: only Interface.lua makes the global AllSet")

# 4. One owner each
def users(pattern, files=TOC):
    return sorted({f for f in files if any(re.search(pattern, line) for line in CODE[f])})


shipped = [f for f in TOC if layer[f] != "tools"]
check_eq(users(r"\bPR\.players\b"), ["Cache.lua"], "layers: only Cache.lua touches PR.players")
check_eq(users(r"\bAllSetDB\b"), ["Settings.lua"], "layers: only Settings.lua reads or writes AllSetDB")
check_eq(users(r"SendAddonMessage", shipped), ["Comm.lua"], "layers: only Comm.lua sends add-on messages")
check_eq([f for f in users(r"\bPR\.(Encode|Decode|EncodeFingerprints|DecodeFingerprints)\(", shipped)
          if layer[f] != "network"], [], "layers: only network files encode and decode messages")
# The cache's whole entries (source, times, fingerprints) only for the row sync and the sync report; everyone else
# reads values, statuses and times through PR.Get, PR.Row, PR.RowStatus, PR.RowFp and PR.UpdatedAt (review F8)
check_eq([f for f in users(r"\bPR\.(CacheEntry|Peek)\(") if layer[f] not in ("cache", "network", "tools")], [],
         "layers: only the network layer and the tools read the cache's whole entries (PR.CacheEntry, PR.Peek)")
check_eq(sorted("PR.%s: %s" % (n, sorted(fs)) for n, fs in assigned.items() if len(fs) > 1), [],
         "layers: every PR. name is assigned in one file")

# 6. What says whether something counts or how good it is lives in the rules layer (review F3: the talent and reagent
# levels a check counts from, the quests' colour bands, and the badge's look)
RULE_NAMES = ("BelowTalentLevel", "ReagentBelowLevel", "QuestDifficulty", "State", "Look")
check_eq(sorted("PR.%s in %s" % (n, owner.get(n)) for n in RULE_NAMES if layer.get(owner.get(n)) != "rules"), [],
         "layers: every rule is defined in the rules layer")

# 5. Guard 2, the direction (Holger, 8 Dec 2026: "the AllSet codebase must not know about AllSet-Test"): no AllSet file
# names AllSet-Tests, the self test or anything AllSet-Tests defines, in its code or its comments
_tests_names = set()
for f in TESTS_TOC:
    for a, b in re.findall(r"^\s*(?:local\s+)?function\s+Tests\.(\w+)|^\s*Tests\.(\w+)\s*=(?!=)", SRC[f], re.M):
        _tests_names.add(a or b)
check(len(_tests_names) >= 10, "layers: AllSet-Tests' own names are read from its files", sorted(_tests_names))
_names_tests = re.compile(r"AllSet-Tests|AllSetTests|ALLSETTESTS|allset-tests|ns\.Tests\b|\bTests\.\w|self[- ]?test|selftest", re.I)
check_eq(sorted({"%s:%d" % (f, i) for f in ALLSET_TOC + ["AllSet.toc"] for i, line in
                 enumerate(open(os.path.join(REPO, f), encoding="utf-8").read().split("\n"), 1)
                 if _names_tests.search(line)
                 or any(re.search(r"\b%s\b" % n, line) for n in _tests_names if n not in owner)}), [],
         "layers: no AllSet file names AllSet-Tests, the self test or a name of AllSet-Tests'")

# 7. Calls up the layers: every PR.Call name is handled once, by the wiring; every handler is called
def string_calls(fn):
    out = {}
    for f in TOC:
        for line in SRC[f].split("\n"):
            for n in re.findall(r"\bPR\.%s\(\s*\"(\w+)\"" % fn, line.split("--")[0]):
                out.setdefault(n, set()).add(f)
    return out


calls, handles = string_calls("Call"), string_calls("Handle")
check(len(calls) >= 9, "layers: the calls up the layers are found", sorted(calls))
check_eq(sorted(n for n in calls if n not in handles), [], "layers: every PR.Call name has a handler (PR.Handle)")
check_eq(sorted(n for n in handles if n not in calls), [], "layers: every handler is called (PR.Call)")
check_eq(sorted("%s in %s" % (n, sorted(fs)) for n, fs in handles.items() if {layer[f] for f in fs} != {HANDLERS}), [],
         "layers: only the wiring (Core.lua) registers handlers")
check_eq(sorted(n for n, fs in handles.items()
                if sum(len(re.findall(r'\bPR\.Handle\(\s*"%s"' % n, SRC[f])) for f in fs) != 1), [],
         "layers: every handler is registered once")

# 8. No threshold copied as a fallback (review F10): a number after `PR.X or` or `PR.X and PR.X() or` for a name some
# file defines is a second copy of a value that has one home, and it would drift
fallback = re.compile(r"\bPR\.(\w+)(?:\s+and\s+PR\.\1\([^()]*\))?\s+or\s+-?\d")
check_eq(sorted("%s:%d PR.%s" % (f, i, m.group(1)) for f in shipped for i, line in enumerate(CODE[f], 1)
                for m in fallback.finditer(line)
                if m.group(1) in owner and not re.search(r"\bPR\.%s\s*=(?!=)" % m.group(1), line)), [],
         "layers: no number copied as a fallback for a name AllSet defines")

# 9. Placement (review F9): the protocol number with the message formats, the game's view of a player read from the
# cache in the cache, the plain text of a colour-coded line among the helpers
check_eq([(n, owner.get(n)) for n, f in (("PROTOCOL", "Messages.lua"), ("Split", "Util.lua"), ("GameState", "Cache.lua"),
                                         ("PlainText", "Util.lua"), ("DurabilityWords", "DetailsHovers.lua"))
          if owner.get(n) != f], [],
         "layers: PR.PROTOCOL in Messages.lua, PR.Split and PR.PlainText in Util.lua, PR.GameState in Cache.lua, PR.DurabilityWords (display words, F10) in DetailsHovers.lua")
check_eq(sorted(KNOWN), [], "layers: no link against the layers is left (KNOWN is empty)")

# 10. No dead names (Holger, 7 Dec 2026: "at the end, look for dead code"): every PR. name a file defines is used, by
# another line of AllSet or by a test (a test's hook counts: it is how the tests see inside). The self test's uses
# don't count (guard 3, Holger, 8 Dec 2026): only the interface may hold names AllSet itself doesn't use, so a name
# only the self test reads is listed in Interface.lua. The self test's own names (Tests.X) are used by it or a test.
TESTS = os.path.join(REPO, "tests")
test_text = "\n".join(open(os.path.join(d, n), encoding="utf-8", errors="replace").read()
                      for d, _, ns_ in os.walk(TESTS) for n in ns_ if n.endswith((".py", ".lua")) and "visual/out" not in d)
all_code = "\n".join("\n".join(CODE[f]) for f in shipped)
raw_code = "\n".join(SRC[f] for f in shipped)
dead = []
import collections
_uses = collections.Counter(re.findall(r"\bPR\.(\w+)\b", all_code))
_defs = collections.Counter()
for m in re.finditer(r"^\s*(?:local\s+)?function\s+PR\.(\w+)\b", all_code, flags=re.M):
    _defs[m.group(1)] += 1
for m in re.finditer(r"((?:\bPR\.\w+\s*,\s*)*\bPR\.\w+)\s*=(?!=)", all_code):
    for n in re.findall(r"PR\.(\w+)", m.group(1)):
        _defs[n] += 1
_test_words = set(re.findall(r"\w+", test_text))
_listed = {n for names in GROUPS.values() for n in names}
for n, f in sorted(owner.items()):
    uses = _uses[n] - _defs[n]
    if uses <= 0 and n not in _test_words and n not in _listed and '"%s"' % n not in raw_code:
        dead.append("%s PR.%s" % (f, n))
check_eq(dead, [], "layers: every PR. name is used by AllSet, a test or the interface (no dead names)")
tools_code = "\n".join("\n".join(CODE[f]) for f in TOOL_FILES)
_tdefs = set(re.findall(r"^\s*(?:local\s+)?function\s+Tests\.(\w+)\b|^\s*Tests\.(\w+)\s*=(?!=)", tools_code, flags=re.M))
_tdefs = {a or b for a, b in _tdefs}
_tuses = collections.Counter(re.findall(r"\bTests\.(\w+)\b", tools_code))
check_eq(sorted(n for n in _tdefs if _tuses[n] <= 1 and n not in _test_words), [],
         "layers: every name of the self test's own (Tests.X) is used by it or a test")

# 11. No guard on a name that is always there (dead code, 7 Dec 2026): every file loads before the first event, so
# `PR.X and PR.X()` or `if PR.X then` on a function or table a file defines at its top level (a capital first letter;
# a frame made later or a flag starts small) never takes its other branch. The rules
# are the exception: the UI works without them (CLAUDE.md, Layers), and the tests take them out. The self test too: in
# the game a file that failed to load is reported, not a reason to stop.
top = {}
for f in TOC:
    for line in CODE[f]:
        m = re.match(r"(?:local\s+)?function\s+PR\.(\w+)\s*\(|((?:PR\.\w+\s*,\s*)*PR\.\w+)\s*=(?!=)", line)
        if m:
            for n in ([m.group(1)] if m.group(1) else re.findall(r"PR\.(\w+)", m.group(2))):
                top.setdefault(n, f)
guards = sorted("%s:%d PR.%s" % (f, i, n) for f in shipped if layer[f] != "tools" for i, line in enumerate(CODE[f], 1)
                for m in re.finditer(r"\bPR\.(\w+) and PR\.\1\b|\bif PR\.(\w+) then\b", line)
                for n in [m.group(1) or m.group(2)] if n in top and n[0].isupper() and layer[top[n]] != "rules")
check_eq(guards, [], "layers: no guard on a name that is always there (only the rules may be missing)")
