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
# everything going; tools: the self test and its report, which may look at everything.
LAYERS = ("shared", "cache", "game", "network", "rules", "presentation", "wiring", "tools")
ALLOWED = {
    "shared": {"shared"},
    "cache": {"cache", "shared"},
    "game": {"game", "cache", "shared"},
    "network": {"network", "cache", "shared"},
    "rules": {"rules", "cache", "shared"},
    "presentation": {"presentation", "rules", "cache", "shared"},
    "wiring": set(LAYERS),
    "tools": set(LAYERS),
}
# The names of a game file that read only the cache or static data (decoded rows, their views, slot and state
# tables): usable from the layers that show or judge values, and from the network layer
DATA = {
    "Equipment.lua": {"Gear", "EQUIPMENT_SLOTS", "SlotName", "DurabilityWords"},
    "AddOns.lua": {"ADDON_STATES", "AddOnStateInfo"},
    "Talents.lua": {"TALENT_LEVEL"},
    "Quests.lua": {"QuestServerTime"},
    "Bags.lua": {"BagTypeName"},          # the game's own name for a bag type, static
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
}
# Links against the layers still in the code: (file, name) -> finding number in the review
# https://claude.ai/artifact/TLaD16rDnpt1gWxUvkY2BU
KNOWN = {
    ("AddOns.lua", "RulesChanged"): "F2",
    ("AddOns.lua", "SaveRequired"): "F2",
    ("Badges.lua", "Look"): "F3",
    ("Badges.lua", "OfflineText"): "F2",
    ("Badges.lua", "Secret"): "F2",
    ("BagWindow.lua", "RefreshSelf"): "F2",
    ("BagWindow.lua", "myGUID"): "F2",
    ("Bags.lua", "Secret"): "F2",
    ("ChangelogWindow.lua", "PlainText"): "F9",
    ("Checks.lua", "Secret"): "F2",
    ("Checks.lua", "myGUID"): "F2",
    ("Comm.lua", "HeardFromNoAllSet"): "F2",
    ("Comm.lua", "Later"): "F2",
    ("Comm.lua", "OnLateAnswer"): "F2",
    ("Comm.lua", "OnQueryHeard"): "F2",
    ("Comm.lua", "OnSeen"): "F2",
    ("Comm.lua", "OtherAllSet"): "F2",
    ("Comm.lua", "SenderGUID"): "F2",
    ("Comm.lua", "UnitForGUID"): "F2",
    ("Consumables.lua", "OwnRowsHeld"): "F6",
    ("Consumables.lua", "Secret"): "F2",
    ("DetailsPanel.lua", "GameState"): "F9",
    ("DetailsPanel.lua", "OfflineText"): "F2",
    ("DetailsPanel.lua", "RefreshSelf"): "F2",
    ("DetailsPanel.lua", "State"): "F2",
    ("DetailsPanel.lua", "requiredStamp"): "F6",
    ("Equipment.lua", "Percent"): "F6",
    ("Equipment.lua", "Secret"): "F2",
    ("Game.lua", "DisplayName"): "F2",
    ("Game.lua", "FullName"): "F2",
    ("Game.lua", "IsOnline"): "F2",
    ("Game.lua", "Secret"): "F2",
    ("Game.lua", "UnitForGUID"): "F2",
    ("Minimap.lua", "myGUID"): "F2",
    ("Mouse.lua", "PlainText"): "F9",
    ("Mouse.lua", "Secret"): "F2",
    ("Mouse.lua", "TextFault"): "F9",
    ("Pawn.lua", "ToBase36"): "F2",
    ("Performance.lua", "Changed"): "F6",
    ("Performance.lua", "RefreshOwnRows"): "F6",
    ("Performance.lua", "Secret"): "F2",
    ("Performance.lua", "SendChangesSoon"): "F6",
    ("Performance.lua", "StoreOwnRows"): "F6",
    ("Performance.lua", "ToBase36"): "F2",
    ("Performance.lua", "Watched"): "F6",
    ("Quests.lua", "Secret"): "F2",
    ("Quests.lua", "myGUID"): "F2",
    ("Readiness.lua", "Look"): "F3",
    ("Readiness.lua", "myGUID"): "F2",
    ("RowSync.lua", "Changed"): "F2",
    ("RowSync.lua", "IsLeader"): "F2",
    ("RowSync.lua", "OnRowArrived"): "F2",
    ("RowSync.lua", "QueueRosterScan"): "F2",
    ("RowSync.lua", "WatchForChange"): "F2",
    ("RowSync.lua", "hasChecked"): "F2",
    ("RowSync.lua", "myGUID"): "F2",
    ("RowSync.lua", "typed"): "F2",
    ("Rules.lua", "RulesChanged"): "F2",
    ("Rules.lua", "Secret"): "F2",
    ("Settings.lua", "DEFAULT_RULES"): "F5",
    ("Settings.lua", "RECENT_TURN_INS"): "F5",
    ("Settings.lua", "RuleDefault"): "F5",
    ("Talents.lua", "Secret"): "F2",
    ("Talents.lua", "ToBase36"): "F2",
    ("Trainer.lua", "Secret"): "F2",
    ("Trainer.lua", "myGUID"): "F2",
    ("TreePanel.lua", "PlainText"): "F9",
    ("Watch.lua", "Later"): "F2",
    ("Watch.lua", "SendChangesSoon"): "F2",
    ("Watch.lua", "myGUID"): "F2",
    ("WeaponSkills.lua", "ToBase36"): "F2",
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


TOC = [l.strip() for l in open(os.path.join(REPO, "AllSet.toc"), encoding="utf-8")
       if l.strip().endswith(".lua") and not l.startswith("#")]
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
                 and "wiring" not in (a, b) and "tools" not in (a, b))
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
# levels a check counts from, the quests' colour bands, and the look that makes a badge Not ready)
RULE_NAMES = ("BelowTalentLevel", "ReagentBelowLevel", "QuestDifficulty")
check_eq(sorted("PR.%s in %s" % (n, owner.get(n)) for n in RULE_NAMES if layer.get(owner.get(n)) != "rules"), [],
         "layers: every rule is defined in the rules layer")

# 5. No shipped file uses a name of the tools layer (Core.lua's /allset selftest starts the self test)
check_eq(sorted({"%s PR.%s" % (f, n) for f in shipped if layer[f] != "wiring" for line in CODE[f] for n in re.findall(r"\bPR\.(\w+)", line)
                 if layer.get(owner.get(n)) == "tools" and (f, n) not in KNOWN}), [],
         "layers: no shipped file uses a name of the self test or its report")
