"""Does the game have what AllSet's code asks it for? (Holger, 23 Dec 2026: threads look it up instead of asking him)

  python scripts/game_facts.py                 reads AllSet's code, asks the client for every name, writes
                                               tests/game_facts.json and prints what is missing
  python scripts/game_facts.py --client V      another client than the newest WoW Forever one
  python scripts/game_facts.py quick           the newest client by the few files that answered last time, a tenth of the
                                               requests; only when one no longer does, by all of them. Writes nothing
  python scripts/game_facts.py names           every game name in the code with where it stands (no network)
  python scripts/game_facts.py new             the newest client and whether it came out in the last two days: client=,
                                               new= (for GITHUB_OUTPUT; the daily Game client check, client-check.yml)

Run it when AllSet uses a new name of the game (tests/areas/game_facts.py fails until then) or a new client is out. The
first run fetches about 3,000 files from wago.tools, 2 to 3 minutes, and keeps them in ~/.cache/allset-game-files
(ALLSET_GAME_FILES for another place), never in the repository; a second run for the same client takes seconds.

What it asks, and where the client says it:
  functions   the global functions, frames, texts and tables, and the fields of C_... and the game's other tables:
              Blizzard's own API documentation, the game's texts, and the window code WoW Forever loads
  methods     what AllSet calls on frames and textures: the same documentation and window code
  events      the documentation            enums      the documentation
  templates   and font objects: the window code's XML
  atlases     the client's atlas table     textures   its list of files, by name or by number
  files       the numbers of the files that answered, for "quick"
  secret      which of the functions may hand AllSet a secret value, for whom ("own": also about yourself), and whether it is a yes or no

tests/game_facts.json holds AllSet's own names, yes or no, the client's number and the numbers of the files. The repository is public: nothing of
Blizzard's files goes into it.
"""
import argparse
import bisect
import concurrent.futures
import datetime
import glob
import html
import json
import os
import posixpath
import re
import sys
import time
import urllib.parse

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FACTS = os.path.join(REPO, "tests", "game_facts.json")
KINDS = ("functions", "methods", "events", "enums", "templates", "atlases", "textures")

# Names the client's files don't have and AllSet asks for on purpose, each with why. The files can't rule a plain global
# function out: Blizzard documents most of the game's own functions, not all. Every one is asked for in a way that goes on
# without it; one the files have after all, or that AllSet no longer uses, fails the check too.
OLDER = "an older client's; AllSet asks for the C_ one first"
TRAINER = "in no file, yet the game answers it: a level 22 Paladin's saved visit held every spell's level (7 Dec 2026)"
HEADERS = "an older trainer window's headers; WoW Forever's has none, so AllSet never gets to it"
ON_PURPOSE = {
    "GetAddOnEnableState": OLDER, "GetAddOnMetadata": OLDER, "GetItemCooldown": OLDER, "GetItemCount": OLDER,
    "GetTrainerServiceLevelReq": TRAINER, "GetTrainerServiceIcon": TRAINER,
    "ExpandTrainerSkillLine": HEADERS, "CollapseTrainerSkillLine": HEADERS,
    "IsPlayerAtEffectiveMaxLevel": "not documented; without it AllSet compares the level with GetMaxPlayerLevel",
    "MainMenuExpBar": "an older client's experience bar; without it AllSet draws its own with the target frame's bar",
}
# Entries of the game seam that are AllSet's own (Util.lua), and functions other add-ons bring
NOT_THE_GAMES = {"SetModelUnit", "SetModelCreature", "PawnCommon", "PawnIsScaleVisible", "PawnGetItemData",
                 "PawnIsItemAnUpgrade", "PawnIsInitialized", "GetMinimapShape"}
# _G[...] with a name the code works out: the table whose names it takes, or None where the name is read elsewhere (a
# font, the game seam's list) or the game itself hands it over (an item's place)
BY_TABLE = {("Equipment.lua", "n[1]"): "SLOT_NAMES", ("TreePanel.lua", "GAME_SLOT[slot]"): "GAME_SLOT",
            ("AllSet-Tests/SelfTest.lua", "Data.GAME_SLOT[slot]"): None, ("Game.lua", "loc"): None,
            ("QuestPanel.lua", "font"): None, ("QuestPanel.lua", "SMALL_FONT"): None, ("Util.lua", "space"): None,
            ("Util.lua", "entry"): None, ("AllSet-Tests/SimulateGroup.lua", "space"): None}
# A table of the game's handed to a function or back from one: the local's name in that file, and which one it is
HANDED = {("Talents.lua", "tr"): "C_Traits", ("Bags.lua", "c"): "C_Container",
          ("AllSet-Tests/SimulateGroup.lua", "own"): ""}


# ----- Reading AllSet's code -----

TOKEN = re.compile(r"""(?P<skip>\s+|--\[(?P<c>=*)\[.*?\](?P=c)\]|--[^\n]*)|(?P<long>\[(?P<l>=*)\[(?P<body>.*?)\](?P=l)\])
                       |(?P<string>"(?:[^"\\\n]|\\.)*"|'(?:[^'\\\n]|\\.)*')|(?P<name>[A-Za-z_]\w*)
                       |(?P<number>0[xX][0-9a-fA-F]+|\d+\.?\d*(?:[eE][+-]?\d+)?|\.\d+)|(?P<op>\.\.\.|\.\.|[=~<>]=|.)""", re.S | re.X)
KEYWORDS = set("and break do else elseif end false for function if in local nil not or repeat return then true until while".split())


def tokens(text):
    """Lua as [(kind, value, line)]: kind "name", "key" (a keyword), "string" (its value), "number" or "op" """
    starts = [m.start() for m in re.finditer("\n", text)]
    out = []
    for m in TOKEN.finditer(text):
        if m.lastgroup and m.group("skip") is not None:
            continue
        line = bisect.bisect_left(starts, m.start()) + 1
        if m.group("string") is not None:
            out.append(("string", re.sub(r"\\(.)", r"\1", m.group("string")[1:-1]), line))
        elif m.group("long") is not None:
            out.append(("string", m.group("body"), line))
        elif m.group("name") is not None:
            out.append(("key" if m.group("name") in KEYWORDS else "name", m.group("name"), line))
        elif m.group("number") is not None:
            out.append(("number", m.group("number"), line))
        else:
            out.append(("op", m.group("op"), line))
    return out


class Code:
    """One Lua file: its tokens, and for every name whether it is a local, another word for something of the game's
    (local Q = C_QuestLog) or a global"""

    def __init__(self, text, name="?"):
        self.name, self.t = name, tokens(text)
        self.bound = {}                 # [index of a local's name] = (the path it stands for or None, what strings it can be or None)
        self.tables = {}                # [a local or field] = the strings of the table it was given, and its keys
        self.functions = {}             # [a function's name] = its first parameter's name and its body's tokens
        self._scopes()

    def v(self, i):
        return self.t[i][1] if 0 <= i < len(self.t) and self.t[i][0] != "string" else None

    def close(self, i):
        """The index of the bracket that closes the one at i"""
        pairs, depth = {"(": ")", "{": "}", "[": "]"}, 0
        for k in range(i, len(self.t)):
            if self.v(k) in pairs:
                depth += 1
            elif self.v(k) in pairs.values():
                depth -= 1
                if depth == 0:
                    return k
        return len(self.t) - 1

    def path(self, i):
        """The path that starts at the name at i, ("C_Map.GetMapInfo", index after it); a local's own word replaced by
        what it stands for; (None, after) for one of AllSet's own"""
        if self.t[i][0] != "name":
            return None, i + 1
        # rawget(_G, "X") and _G["X"] are X
        if self.v(i) == "rawget" and self.v(i + 1) == "(" and self.v(i + 2) == "_G" and self.t[i + 4][0] == "string" \
                and self.v(i + 5) == ")":
            parts, k = [self.t[i + 4][1]], i + 6
        elif self.v(i) == "_G" and i not in self.bound:
            if self.v(i + 1) == "[" and self.t[i + 2][0] == "string" and self.v(i + 3) == "]":
                parts, k = [self.t[i + 2][1]], i + 4
            elif self.v(i + 1) == ".":
                parts, k = [self.v(i + 2)], i + 3
            else:
                return None, i + 1
        elif i in self.bound:
            if not self.bound[i][0]:
                return None, i + 1
            parts, k = [self.bound[i][0]], i + 1
        else:
            parts, k = [self.v(i)], i + 1
        while self.v(k) == "." and k + 1 < len(self.t) and self.t[k + 1][0] == "name":
            parts.append(self.v(k + 1))
            k += 2
        return ".".join(parts), k

    def _value(self, i):
        """What the expression at i stands for when it is a path of the game's, alone or after its own checks (Enum and
        Enum.X); and the index of what follows it, None when that isn't the end of it"""
        last = None
        while i < len(self.t):
            p, k = self.path(i)
            if not p or last and not p.startswith(last + "."):
                return None, None
            last, i = p, k
            if self.v(i) != "and":
                break
            i += 1
        ends = self.v(i) in (",", ")", ";", None) or self.v(i) not in (
            ".", "(", "[", "{", ":", "or", "..", "==", "~=", "<", ">", "<=", ">=", "+", "-", "*", "/", "%", "^") \
            and (i >= len(self.t) or self.t[i][0] != "string")
        return (last if ends else None), (i if ends else None)

    def _next(self, i):
        """The index of the comma after the value at i, or of where the statement surely ended"""
        while i < len(self.t) and self.v(i) != "," and self.v(i) not in ("local", "if", "for", "return", "while", "repeat", "end"):
            if self.v(i) == "function":
                return len(self.t)
            i = self.close(i) + 1 if self.v(i) in ("(", "{", "[") else i + 1
        return i

    def _scopes(self):
        scopes, pending, i, t = [{}], [], 0, self.t

        def declare(names, meant=(), strings=()):
            for n, name in enumerate(names):
                scopes[-1][name] = (meant[n] if n < len(meant) else None, strings[n] if n < len(strings) else None)

        def lookup(name):
            for s in reversed(scopes):
                if name in s:
                    return True, s[name]
            return False, (None, None)
        later = {}                      # names a `local` statement declares only after its values: [index] = declare
        while i < len(t):
            if i in later:
                declare(*later.pop(i))
            kind, v, _ = t[i]
            if kind == "key":
                if v == "function":
                    k, path = i + 1, []
                    while self.v(k) != "(":
                        path.append(self.v(k))
                        k += 1
                    end = self.close(k)
                    params = [self.v(p) for p in range(k + 1, end) if t[p][0] == "name"]
                    self.bound.update({p: (None, None) for p in range(k + 1, end) if t[p][0] == "name"})
                    if self.v(i - 1) == "local":
                        self.bound[i + 1] = (None, None)
                    if self.v(i - 1) == "local" and path:
                        declare([path[0]])
                    elif len(path) >= 1:
                        found, meant = lookup(path[0])
                        if found:
                            self.bound[i + 1] = meant
                    scopes.append({})
                    declare(params + (["self"] if ":" in path else []))
                    if path:
                        self.functions["".join(path)] = (params, end + 1)
                    elif self.v(i - 1) == "=" and t[i - 2][0] == "name":
                        self.functions[self.v(i - 2)] = (params, end + 1)
                    i = end + 1
                    continue
                if v == "local" and self.v(i + 1) != "function":
                    names, k = [self.v(i + 1)], i + 2
                    while self.v(k) == ",":
                        names.append(self.v(k + 1))
                        k += 2
                    self.bound.update({p: (None, None) for p in range(i + 1, k) if t[p][0] == "name"})
                    if self.v(k) == "=":
                        meant, at = [], k + 1
                        for j in range(k + 1, len(t)):          # the names in the values are the ones from before
                            if t[j][0] == "name" and self.v(j - 1) not in (".", ":"):
                                found, what = lookup(self.v(j))
                                if found:
                                    self.bound[j] = what
                            if j > k + 40:
                                break
                        while at is not None and at < len(t) and len(meant) < len(names):
                            what, after = self._value(at)
                            if after is None:
                                after = self._next(at)
                            meant.append(what)
                            at = after + 1 if self.v(after) == "," else None
                        meant = [m if m and not re.fullmatch(r"\w+", m) or m and self._table(m) else None for m in meant]
                        strings = [self._literal(name, k + 1, n) for n, name in enumerate(names)]
                        if self.v(k + 1) in names:
                            later[k + 2] = (names, meant, strings)
                        else:
                            declare(names, meant, strings)
                    else:
                        declare(names)
                    i = k
                    continue
                if v == "for":
                    names, k = [], i + 1
                    while self.v(k) not in ("in", "="):
                        if t[k][0] == "name":
                            names.append(self.v(k))
                            self.bound[k] = (None, None)
                        k += 1
                    pending.append((names, (), self._loop(names, k)))
                    i = k + 1
                    continue
                if v in ("do", "then", "repeat"):
                    scopes.append({})
                    if v == "do" and pending:
                        declare(*pending.pop())
                elif v in ("end", "until", "elseif", "else"):
                    if len(scopes) > 1:
                        scopes.pop()
                    if v == "else":
                        scopes.append({})
                elif v == "while":
                    pending.append(([],))
            elif kind == "name" and self.v(i - 1) not in (".", ":"):
                found, meant = lookup(v)
                if found:
                    self.bound[i] = meant
                else:
                    self.bound.pop(i, None)
                if self.v(i + 1) == "=":
                    self._literal(v, i + 2, 0)
            elif kind == "name" and self.v(i + 1) == "=":
                self._literal(v, i + 2, 0)
            i += 1

    @staticmethod
    def _table(name):
        return re.fullmatch(r"C_\w+|Enum|\w+Util", name) is not None

    def _literal(self, name, i, n):
        """The n-th value from i on, given to that name: [the string] when it is one, None else; a table's strings and keys
        are kept under the name"""
        while n and i < len(self.t):
            if self.v(i) in ("(", "{", "["):
                i = self.close(i)
            elif self.v(i) == ",":
                n -= 1
            i += 1
        if i < len(self.t) and self.t[i][0] == "string" and self.v(i + 1) != "..":
            return [self.t[i][1:]]
        if self.v(i) == "{":
            self.tables[name] = self.table(i)
        return None

    def table(self, i):
        """The table that opens at i: (its strings, also in tables inside it, the keys of its own)"""
        end, depth, strings, keys = self.close(i), 0, [], []
        for k in range(i, end):
            if self.v(k) in ("{", "(", "["):
                depth += 1
            elif self.v(k) in ("}", ")", "]"):
                depth -= 1
            elif self.t[k][0] == "string":
                strings.append((self.t[k][1], self.t[k][2]))
            elif self.t[k][0] == "name" and depth == 1 and self.v(k + 1) == "=" and self.v(k - 1) in ("{", ",", ";"):
                keys.append((self.v(k), self.t[k][2]))
        return strings, keys

    def _loop(self, names, k):
        """What the names of a loop can be, for each its strings or None: for _, e in ipairs(TABLE or { ... }), for e in
        pairs(TABLE)"""
        walk = self.v(k + 1)
        if self.v(k) != "in" or walk not in ("ipairs", "pairs") or self.v(k + 2) != "(":
            return []
        table = self.table(k + 3) if self.v(k + 3) == "{" else self.tables.get(self.v(k + 3))
        if table and self.v(k + 4 if self.v(k + 3) != "{" else self.close(k + 3) + 1) == ")":
            return [None, table[0]] if walk == "ipairs" else [table[1]]
        return []

    def args(self, i):
        """The arguments of the call whose bracket opens at i: [(first index, index after the last)]"""
        end, out, start, k = self.close(i), [], i + 1, i + 1
        while k < end:
            if self.v(k) in ("(", "{", "["):
                k = self.close(k)
            elif self.v(k) == ",":
                out.append((start, k))
                start = k + 1
            k += 1
        return out + ([(start, end)] if end > start else [])

    def said(self, a, b):
        """The strings the expression from a to b can be: a literal, a local given one, a loop's name; None: unreadable"""
        if b - a == 1:
            if self.t[a][0] == "string":
                return [(self.t[a][1], self.t[a][2])]
            return self.bound.get(a, (None, None))[1]
        return None


def lua_files(repo):
    """The Lua files a player's game runs, by name: AllSet, AllSet-Tests and AllSet_Bosses, without the files a script
    writes (texts and numbers only)"""
    out = {}
    for path in sorted(glob.glob(os.path.join(repo, "*.lua")) + glob.glob(os.path.join(repo, "AllSet[-_]*", "*.lua"))):
        with open(path, encoding="utf-8") as f:
            text = f.read()
        name = os.path.relpath(path, repo).replace(os.sep, "/")
        if name not in ("Changelog.lua", "AllSet-Tests/SimulatedParty.lua", "AllSet_Bosses/BossTexts.lua"):
            out[name] = text
    return out


def globals_of(repo):
    """The game's globals AllSet may read: luacheck's list, which luacheck keeps whole"""
    with open(os.path.join(repo, ".luacheckrc"), encoding="utf-8") as f:
        text = f.read()
    return set(re.findall(r'"(\w+)"', re.search(r"^read_globals = \{(.*?)^\}", text, re.S | re.M)[1]))


ATLAS_CALLS, ATLAS_NAME = ("SetAtlas", "GetAtlasInfo", "Atlas"), re.compile(r"(?i)(ui|common|bags)-[\w-]+")
LUA = {"string", "table", "math", "select", "pairs", "ipairs", "type", "tostring", "tonumber", "error", "pcall", "xpcall",
       "unpack", "next", "rawget", "rawset", "rawequal", "setmetatable", "getmetatable", "assert", "print", "os",
       "coroutine", "collectgarbage", "gcinfo", "loadstring", "setfenv", "getfenv", "_VERSION", "_G"}
LUA_METHODS = set("byte find format gmatch gsub len lower match rep reverse sub upper".split())


def names(sources, known):
    """Every name of the game's in AllSet's code: ({ kind: { name: ["Game.lua:91", ...] } }, [what it couldn't read])"""
    out, unread = {k: {} for k in KINDS}, []
    codes = [Code(text, name) for name, text in sources.items()]
    own = {f.replace(":", ".").rsplit(".", 1)[-1] for c in codes for f in c.functions}
    own |= {c.v(i) for c in codes for i in range(len(c.t)) if c.t[i][0] == "name" and c.v(i + 1) == "=" and c.v(i - 1) in (".", "{", ",")}
    for c in codes:
        def add(kind, name, line):
            if name not in NOT_THE_GAMES and not name.startswith("AllSet"):
                out[kind].setdefault(name, []).append("%s:%d" % (c.name, line))
        # A function that looks its parameter up in _G, or in a table of the game's before that: what it is called with
        # are names of the game's
        asks = {}
        for f, (params, start) in c.functions.items():
            if params and params[0] != "font":                              # a font's name is read where it stands
                for k in range(start, min(start + 60, len(c.t))):
                    if c.v(k) == "function":
                        break
                    if c.v(k) == "_G" and c.v(k + 1) == "[" and c.v(k + 2) == params[0] and c.v(k + 3) == "]":
                        asks.setdefault(f, "")
                    if c._table(str(c.v(k))) and c.v(k + 1) == "[" and c.v(k + 2) == params[0]:
                        asks[f] = c.v(k) + "."
        for i, (kind, v, line) in enumerate(c.t):
            before, after = c.v(i - 1), c.v(i + 1)
            if kind == "string":
                if re.fullmatch(r"C_\w+\.\w+|\w+Util\.\w+", v):                 # the game seam's list
                    add("functions", v, line)
                elif re.match(r"(?i)interface[\\/]", v) and not re.match(r"(?i)interface[\\/]addons[\\/]", v):
                    add("textures", v + ("*" if after == ".." else ""), line)
                elif ATLAS_NAME.fullmatch(v):
                    add("atlases", v, line)
                elif re.fullmatch(r"[A-Z]\w*(Template|Font\w*)", v) and v not in own:
                    add("templates", v, line)
                continue
            if kind != "name":
                continue
            key = after == "=" and before in ("{", ",", ";")
            if before == "." or before == ":" or key:
                if before == ":" and after in ("(", "{") or before == ":" and c.t[i + 1][0] == "string":
                    if v not in own and v not in LUA_METHODS:
                        add("methods", v, line)
                if v == "GAME_API" and after == "=":
                    for s, at in c.table(i + 2)[0]:
                        add("functions", s, at)
            else:
                p, k = c.path(i)
                root = p and p.split(".")[0]
                if p and root == "Enum":
                    if "." in p:
                        add("enums", ".".join(p.split(".")[1:3]), line)
                elif p and root not in LUA and (root in known or v in ("_G", "rawget") or c._table(root)):
                    add("functions", p if "." not in p or c._table(root) or root.startswith("ScrollBox") or root.endswith(
                        ("Processor", "Constants")) else root, line)
                if v == "_G" and i not in c.bound and after == "[" and c.t[i + 2][0] != "string":
                    inside = c.t[i + 2:c.close(i + 1)]
                    expr = "".join(str(x[1]) for x in inside)
                    if (c.name, expr) in BY_TABLE:
                        for s, at in c.tables.get(BY_TABLE[c.name, expr], ([], []))[0]:
                            if re.fullmatch(r"[A-Z]\w+", s) and (s.upper() == s or s.startswith("Character")):
                                add("functions", s, at)
                    elif ".." not in expr and not any(f[0][:1] == [expr] for f in c.functions.values()):
                        unread.append("%s:%d: the name in _G[%s]" % (c.name, line, expr))
            if after == "(" and v in asks and before != "function":
                a = c.args(i + 1)
                said = a and c.said(*a[0])
                for s, at in said or []:
                    add("functions", asks[v] + s, at)
                if a and said is None:
                    unread.append("%s:%d: the name %s() looks up" % (c.name, line, v))
            # A function of a local whose table the reader can't see: tr.GetTreeNodes(...)
            if before == "." and after == "(" and c.t[i - 2][0] == "name" and c.v(i - 3) not in (".", ":") \
                    and c.bound.get(i - 2, (1,))[0] is None and v[0].isupper() and v not in own:
                if (c.name, c.v(i - 2)) in HANDED:
                    add("functions", (HANDED[c.name, c.v(i - 2)] + "." + v).lstrip("."), line)
                else:
                    unread.append("%s:%d: whose function %s.%s is" % (c.name, line, c.v(i - 2), v))
            # Events: f:RegisterEvent(e), pcall(f.RegisterEvent, f, e)
            if v in ("RegisterEvent", "RegisterUnitEvent") and before in (".", ":"):
                a = None
                if before == ":" and after == "(":
                    a = c.args(i + 1)[0]
                elif after == "," and c.v(i - 3) == "(" and c.v(i - 4) == "pcall":
                    a = c.args(i - 3)[2]
                said = a and c.said(*a)
                if said is None:
                    unread.append("%s:%d: the event %s gets" % (c.name, line, v))
                for s, at in said or []:
                    add("events", s, at)
            if v in ATLAS_CALLS and after == "(":
                a = c.args(i + 1)
                for s, at in (a and c.said(*a[0])) or []:
                    add("atlases", s, at)
            if v == "CreateFrame" and after == "(":
                a = c.args(i + 1)
                for n in (3,):
                    for s, at in (len(a) > n and c.said(*a[n])) or []:
                        for one in re.split(r"\s*,\s*", s):
                            add("templates", one, at)
        if "DUNGEON_ART" in c.tables:                           # paintings by the number of their file
            i = next(k for k in range(len(c.t)) if c.v(k) == "DUNGEON_ART" and c.v(k + 1) == "=")
            for k in range(i, c.close(i + 2)):
                if c.t[k][0] == "number":
                    add("textures", c.t[k][1], c.t[k][2])
    return out, unread


# ----- Secret values: is each one looked at before it is used -----

def guards(code):
    """The functions of a file that look whether what they are given is secret before they use it: the first parameter,
    or for one that calls a function it is given (Flag(fn, unit)) what came back"""
    out = {"Secret", "issecretvalue"}
    for f, (params, start) in code.functions.items():
        if not params:
            continue
        what, k, depth = params[0], start, 1
        while k < len(code.t) and depth:
            depth += code.v(k) in ("function", "if", "do", "repeat")
            depth -= code.v(k) in ("end", "until")
            if code.v(k) == "local" and code.v(k + 2) == "=" and code.v(k + 3) == params[0] and code.v(k + 4) == "(":
                what, k = code.v(k + 1), k + 5                       # local v = fn(unit)
                continue
            if code.v(k) == what and code.v(k - 1) not in (".", ":"):
                word = _use(code, k, out)
                if word == "guard":
                    out.add(f.split(".")[-1])
                if word != "fine" and not (what == params[0] and code.v(k - 1) == "not" and code.v(k + 1) == "then"):
                    break
            k += 1
    return out


def _use(code, k, guard):
    """How the name at k is used: "guard" (asked whether it is secret), "fine" (type(v): never an error), "test" (a yes or
    no asked of it: an error only for a secret yes or no), "other" """
    before, after = code.v(k - 1), code.v(k + 1)
    if before == "(" and code.v(k - 2) in guard:
        return "guard"
    if before == "(" and code.v(k - 2) == "type":
        return "fine"
    if after in ("==", "~=") and code.v(k + 2) == "nil":
        return "fine"
    if before == "not" or after in ("and", "or", "then") and before in ("if", "and", "or", "=", "return", "(", "elseif"):
        return "test"
    return "other"


def unguarded(sources, secret):
    """Where AllSet uses what the game may keep secret (the facts' "secret") without looking first: [text]"""
    faults = []
    for name, text in sources.items():
        code = Code(text, name)
        guard = guards(code)
        for i, (kind, v, line) in enumerate(code.t):
            if kind != "name" or code.v(i + 1) not in ("(", ",") or code.v(i - 1) == "function":
                continue
            if code.v(i - 1) == "." and code.v(i - 2) == "GameAPI":
                start = i - 4 if code.v(i - 3) == "." else i - 2
            elif code.v(i - 1) not in (".", ":") and i not in code.bound:
                start = i
            else:
                continue
            rule = secret.get(v) or next((r for f, r in secret.items() if f.endswith("." + v)), None)
            if rule and code.v(i + 1) == ",":                       # Flag(UnitIsAFK, unit): the function handed on
                if code.v(start - 1) == "(" and code.v(start - 2) not in guard and code.t[start - 2][0] == "name":
                    faults.append("%s:%d: %s goes to %s(), which doesn't ask whether what comes back is secret"
                                  % (name, line, v, code.v(start - 2)))
                continue
            args = rule and code.args(i + 1)
            if not rule or not rule["own"] and args and code.said(*args[0]) and code.said(*args[0])[0][0] == "player":
                continue
            where = "%s:%d: %s" % (name, line, v)
            # Handed on: Known(UnitLevel(unit)), select(2, UnitClass(unit)) inside one
            k = start - 1
            while code.v(k) == "and" and code.t[k - 1][0] == "name":              # Known(UnitLevel and UnitLevel(unit))
                k -= 2
                while code.v(k) == ".":
                    k -= 2
            while code.v(k) == "," or code.v(k) == "(" and code.v(k - 1) == "select" or code.t[k][0] == "number":
                k -= 1 if code.v(k) != "(" else 2
            if code.v(k) == "(" and code.v(k - 1) in guard:
                continue
            # Given to locals: each is asked about before anything else is done with it
            k, names_ = start - 1, []
            while k > 0 and code.v(k) != "=" and code.t[k][2] == line and code.v(k) not in ("then", "if", "return"):
                k -= 1
            if code.v(k) == "=":
                k -= 1
                while code.t[k][0] == "name" or code.v(k) == ",":
                    if code.t[k][0] == "name":
                        names_.insert(0, code.v(k))
                    k -= 1
            names_ = names_[:rule["values"]]
            closed = code.close(i + 1)
            if not names_ or code.v(closed + 1) in (".", "[", "==", "~=", "<", ">", "or", "and"):
                faults.append(where + " is used without asking whether it is secret")
                continue
            for n in names_:
                if n == "_":
                    continue
                for j in range(closed + 1, len(code.t)):
                    if code.v(j) == n and code.t[j][0] == "name" and code.v(j - 1) not in (".", ":"):
                        use = _use(code, j, guard)
                        if use == "fine" or use == "test" and not rule["boolean"]:
                            continue
                        if use != "guard":
                            faults.append("%s's %s is used on line %d before AllSet asks whether it is secret"
                                          % (where, n, code.t[j][2]))
                        break
    return faults


def faults(found, unread, facts):
    """What is wrong with the names in the code by the facts: [text]"""
    out = ["%s: the reader can't tell; write it out or add it to HANDED or BY_TABLE (scripts/game_facts.py)" % u for u in unread]
    for kind in KINDS:
        for name, where in sorted(found[kind].items()):
            has = facts[kind].get(name)
            if has is None:
                out.append("%s: %s, not asked for yet: run python scripts/game_facts.py" % (where[0], name))
            elif not has and name not in ON_PURPOSE:
                out.append("%s: %s, WoW Forever %s has no such %s%s" % (where[0], name, facts["client"], ONE[kind],
                           "" if kind != "functions" or "." in name else " in its files (a game run may know better: ON_PURPOSE)"))
    for name in ON_PURPOSE:
        kinds = [k for k in KINDS if name in found[k]]
        if not kinds:
            out.append("ON_PURPOSE: AllSet no longer asks for %s" % name)
        elif facts[kinds[0]].get(name):
            out.append("ON_PURPOSE: WoW Forever %s has %s" % (facts["client"], name))
    return out


# ----- Asking the client -----

LISTED = "%s/files?product=wowf&search=%s&page=%d"
MINE = {"camelot", "mainline"}      # WoW Forever's own name in the window code's lists, and the family it belongs to
# Which secret flags of the documentation never hide what is yours, or your group's by the game's own words
NOT_YOURS = {"SecretWhenUnitIdentityRestricted", "SecretWhenUnitNameIdentityRestricted", "SecretWhenUnitHealthMaxRestricted",
             "SecretWhenUnitPowerMaxRestricted", "SecretWhenUnitSpellCastRestricted", "SecretWhenUnitComparisonRestricted"}


def _at_once(what, over):
    with concurrent.futures.ThreadPoolExecutor(4) as pool:
        return list(pool.map(what, over))


class Client:
    """The game's published files of one client (wago.tools), each fetched once, outside the repository"""

    def __init__(self, version, few=None):
        """few: only these files, by number, as answering_files gave them ({ "docs": [...], "lua": [...], "xml": [...] })"""
        sys.path.insert(0, os.path.join(REPO, "scripts"))
        import true_pictures
        self.fetch, self.wago = true_pictures.fetch, true_pictures.WAGO
        self.files = true_pictures.GameFiles(version)
        self.texts = {r["BaseTag"] for r in self.files.table("GlobalStrings")}
        if few:
            self.ids = {"%s.%s" % (n, "xml" if kind == "xml" else "lua"): n for kind in few for n in few[kind]}
            self._have(list(self.ids))
            self._read(["%s.lua" % n for n in few["docs"]], ["%s.%s" % (n, k) for k in ("lua", "xml") for n in few[k]])
            return
        listing = os.path.join(self.files.folder, "interface-files.json")
        if not os.path.exists(listing):
            print("Listing the window code's files ...", file=sys.stderr, flush=True)
            first = self._page(1)
            pages = [first] + _at_once(self._page, range(2, first["last_page"] + 1))
            with open(listing, "w") as f:
                json.dump({x["filename"]: x["fdid"] for p in pages for x in p["data"]}, f)
        with open(listing) as f:
            self.ids = json.load(f)
        docs = [n for n in self.ids if "/blizzard_apidocumentationgenerated/" in n and n.endswith(".lua")]
        lists = [n for n in self.ids if n.endswith(".toc") and posixpath.basename(n)[:-4] == n.split("/")[-2]]
        self._have(docs + lists)
        code = loaded({n: self.text(n) for n in lists}, self.ids)
        self._have(code)
        print("Reading %d files of the documentation and %d of the window code ..." % (len(docs), len(code)), file=sys.stderr, flush=True)
        self._read(docs, code)

    def _read(self, docs, code):
        self.doc_files, self.code_files = docs, list(code)
        self.docs = documentation([self.text(n) for n in docs])
        self.words, self.members, self.xml = window_code([(n, self.text(n)) for n in code])

    def answering_files(self, asked):
        """The numbers of the fewest files that still give every answer for these names ({ kind: names }): every file that
        documents one of the functions (it says what is secret), then the ones that answer most of what is left"""
        def answers(docs, words, members, xml):
            return ({("functions", n) for n in asked["functions"] if n in docs["functions"] or n in docs["spaces"]
                     or n in xml or n in (members if "." in n else words)}
                    | {("methods", n) for n in asked["methods"] if n in docs["methods"] or "." + n in members}
                    | {("events", n) for n in asked["events"] if n in docs["events"]}
                    | {("enums", n) for n in asked["enums"] if n in docs["enums"]}
                    | {("templates", n) for n in asked["templates"] if n in xml or n in words})
        nothing, none = documentation([]), (set(), set(), set())
        by_file = {("docs", n): answers(documentation([self.text(n)]), *none) for n in self.doc_files}
        by_file.update({("xml" if n.endswith(".xml") else "lua", n): answers(nothing, *window_code([(n, self.text(n))]))
                        for n in self.code_files})
        functions = {n for n in self.docs["functions"] if n in asked["functions"]}
        chosen = [f for f, a in by_file.items() if f[0] == "docs" and any(k == "functions" and n in functions for k, n in a)]
        left = set().union(*by_file.values()) - set().union(*(by_file[f] for f in chosen))
        left -= {("functions", n) for n in self.texts}
        while left:
            best = max(sorted(by_file), key=lambda f: len(by_file[f] & left))
            chosen.append(best)
            left -= by_file[best]
        return {kind: sorted(self.ids[n] for k, n in chosen if k == kind) for kind in ("docs", "lua", "xml")}

    def _page(self, n):
        for _ in range(4):
            page = re.search(r'data-page="([^"]*)"', self.fetch(LISTED % (self.wago, "interface%2Faddons%2F", n)).decode("utf-8"))
            if page:
                return json.loads(html.unescape(page[1]))["props"]["files"]
            time.sleep(3)
        raise SystemExit("wago.tools doesn't list the window code's files")

    def _have(self, names_):
        missing = [n for n in names_ if not os.path.exists(os.path.join(self.files.folder, str(self.ids[n])))]
        if missing:
            print("Fetching %d files ..." % len(missing), file=sys.stderr, flush=True)
            _at_once(lambda n: self.files.file(self.ids[n]), missing)

    def text(self, name):
        with open(self.files.file(self.ids[name]), encoding="utf-8-sig", errors="replace") as f:
            return f.read()

    def has(self, kind, name):
        d, root, last = self.docs, name.split(".")[0], name.split(".")[-1]
        if kind == "functions":
            return (name in d["functions"] or name in d["spaces"] or name in self.texts or name in self.xml
                    or (name in self.members if "." in name else name in self.words))
        if kind == "methods":
            return name in d["methods"] or "." + name in self.members
        if kind == "events":
            return name in d["events"]
        if kind == "enums":
            return name in d["enums"]
        if kind == "templates":
            return name in self.xml or name in self.words
        if kind == "atlases":
            return name.lower() in self.files.elements
        if name.isdigit():
            return os.path.getsize(self.files.file(name)) > 0
        if name.endswith("*"):                                      # the start of a name the code goes on
            path = "%s/files?product=wowf&search=%s" % (self.wago, urllib.parse.quote(name[:-1].lower().replace("\\", "/")))
            return '&quot;filename&quot;' in self.fetch(path).decode("utf-8")
        found = self.files.file_id(name)
        return found is not None and os.path.getsize(self.files.file(found)) > 0


def loaded(lists, ids):
    """The files of the window code WoW Forever loads, from the add-ons' tables of contents: { its path: its text }"""
    def words(s):
        return set(re.split(r"[,\s]+", s.lower().strip()))

    def mine(tags):
        for what, of in ((w.lower(), words(o)) for w, o in tags):
            if (what == "allowloadgametype" and not MINE & of or what == "excludeloadgametype" and MINE & of
                    or what == "allowload" and of == {"glue"}):
                return False
        return True
    out = []
    for toc, text in sorted(lists.items()):
        heads = [(k, v) for k, v in re.findall(r"^##\s*(\w+):\s*(.*?)\s*$", text, re.M) if "[" not in v]
        if not mine(heads) or "/blizzard_apidocumentation" in toc:
            continue
        for line in text.splitlines():
            if not line.strip() or line.strip()[0] == "#" or not mine(re.findall(r"\[(\w+):? ([^\]]*)\]", line)):
                continue
            path = re.sub(r"\[(\w+:? [^\]]*|Bootstrap)\]", "", line, flags=re.I).strip()
            path = path.replace("[Family]", "Mainline").replace("[Game]", "Camelot").replace("[TextLocale]", "enUS")
            path = posixpath.normpath(posixpath.join(posixpath.dirname(toc), path.replace("\\", "/").lower()))
            if path in ids:
                out.append(path)
    return sorted(set(out))


def documentation(texts):
    """The API documentation as sets of names, and the secret functions. Each file is Lua that hands one table over: run
    with nothing in reach but that call"""
    from lupa import lua51
    lua = lua51.LuaRuntime(register_eval=False, register_builtins=False)
    run = lua.execute("""
        local setfenv, loadstring, setmetatable, pcall = setfenv, loadstring, setmetatable, pcall
        local any = {}                                              -- Enum.X.Y and sums of them: only names matter here
        local one = setmetatable({}, any)
        any.__index, any.__add, any.__sub, any.__mul = function() return one end, function() return one end,
            function() return one end, function() return one end
        return function(text)
            local out
            local f = loadstring(text)
            if not f then return nil end
            setfenv(f, setmetatable({ APIDocumentation = { AddDocumentationTable = function(_, t) out = t end } },
                                    { __index = function() return one end }))
            pcall(f)
            return out
        end""")
    out = {"functions": set(), "spaces": set(), "methods": set(), "events": set(), "enums": set(), "secret": {}}

    def rows(t, key):
        return list(t[key].values()) if t[key] else []
    for text in texts:
        t = run(text)
        if not t:
            continue
        space = t["Namespace"]
        if space:
            out["spaces"].add(space)
        for f in rows(t, "Functions"):
            if t["Type"] == "ScriptObject":
                out["methods"].add(f["Name"])
                continue
            name = (space + "." if space else "") + f["Name"]
            out["functions"].add(name)
            flags = {k for k in f.keys() if re.match(r"Secret(When|In|On|Returns)", k)}
            values = rows(f, "Returns")
            if flags and any(not v["NeverSecret"] for v in values):
                out["secret"][name] = {"own": bool(flags - NOT_YOURS), "values": len(values),
                                       "boolean": any(v["Type"] == "bool" and not v["NeverSecret"] for v in values)}
        out["events"] |= {e["LiteralName"] for e in rows(t, "Events")}
        for e in rows(t, "Tables"):
            if e["Type"] == "Enumeration":
                out["enums"] |= {e["Name"]} | {"%s.%s" % (e["Name"], v["Name"]) for v in rows(e, "Fields")}
    return out


def window_code(files):
    """The words of the window code: (its globals, its members as "Table.name" and ".name", the names in its XML)"""
    words, members, xml = set(), set(), set()
    for name, text in files:
        if name.endswith(".xml"):
            xml |= set(re.findall(r'\bname="(\w+)"', text))
            words |= set(re.findall(r"[A-Za-z_]\w*", text))
            continue
        text = re.sub(r'"(?:[^"\\\n]|\\.)*"', '""', re.sub(r"--\[\[.*?\]\]|--[^\n]*", "", text, flags=re.S))
        words |= set(re.findall(r"(?<![\w.:])[A-Za-z_]\w*", text))
        for table, member in re.findall(r"([A-Za-z_]\w*)\s*[.:]\s*([A-Za-z_]\w*)", text):
            members.add(table + "." + member)
        members |= {"." + m for m in re.findall(r"[.:]\s*([A-Za-z_]\w*)", text)}
    return words, members, xml


ONE = {"functions": "function or global", "methods": "method", "events": "event", "enums": "Enum value",
       "templates": "template or font", "atlases": "atlas", "textures": "texture"}


ASK_AGAIN = (30, 60, 120, 240, 0)          # seconds between the tries when wago.tools gives no client to read
NEW_FOR = datetime.timedelta(days=2)       # two daily runs see each client, so one missed run misses nothing


def newest():
    """The newest WoW Forever client wago.tools has, and when it came out (UTC)"""
    sys.path.insert(0, os.path.join(REPO, "scripts"))
    import true_pictures
    for wait in ASK_AGAIN:
        try:
            return latest(true_pictures.fetch(true_pictures.WAGO + "/api/builds/latest"))
        except (ValueError, KeyError) as e:                 # an error page, or nothing
            if not wait:
                raise SystemExit("wago.tools doesn't say which client is the newest: %r" % e)
            print("wago.tools gave no client, asking again in %d s" % wait, file=sys.stderr, flush=True)
            time.sleep(wait)


def latest(answer):
    """The client and its time in wago.tools' answer; an error when it can't be read"""
    build = json.loads(answer)["wowf"]
    if not re.fullmatch(r"\d+(\.\d+){3}", build["version"]):
        raise ValueError("wago.tools names no client: %r" % build["version"])
    return build["version"], datetime.datetime.strptime(build["created_at"], "%Y-%m-%d %H:%M:%S")


def is_new(came, now):
    """Whether a client that came out then is still to be looked at by the daily check"""
    return now - came < NEW_FOR


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("what", nargs="?", choices=["names", "new", "quick"])
    parser.add_argument("--client")
    parser.add_argument("--repo", default=REPO, help="another copy of AllSet's code, an older version's")
    args = parser.parse_args(argv)
    if args.what == "new":
        client, came = newest()
        now = datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None)
        print("client=%s\nnew=%s" % (client, "yes" if is_new(came, now) else "no"))
        return 0
    sources = lua_files(args.repo)
    found, unread = names(sources, globals_of(args.repo))
    if args.what == "names":
        for kind in KINDS:
            for name, where in sorted(found[kind].items()):
                print("%-10s %-55s %s" % (kind, name, ", ".join(where[:4])))
        return 0
    version = args.client or newest()[0]
    if args.what == "quick":
        with open(FACTS, encoding="utf-8") as f:
            few = json.load(f)["files"]
        facts, wrong = look(Client(version, few), sources, found, unread)
        if wrong:
            print("%d to look at by the files that answered last time: asking all of them ..." % len(wrong), file=sys.stderr, flush=True)
            client = Client(version)
            facts, wrong = look(client, sources, found, unread)
            if wrong:
                # The server answers the same for a file it lacks and for a fault of its own: a name counts as gone when
                # it is missing twice and the server still answers after that
                client.files.forget_missing()
                facts, wrong = look(Client(version), sources, found, unread)
                if wrong:
                    newest()
    else:
        client = Client(version)
        facts, wrong = look(client, sources, found, unread)
        facts["files"] = client.answering_files(found)
        if os.path.samefile(args.repo, REPO):
            with open(FACTS, "w", encoding="utf-8", newline="\n") as f:
                f.write(written(facts))
    print("\n".join(wrong + ["", "WoW Forever %s: %d names, %d to look at" % (
        facts["client"], sum(len(found[k]) for k in KINDS), len(wrong))]))
    return 1 if wrong else 0


def look(client, sources, found, unread):
    """What this client answers for the names, and what is wrong by it"""
    facts = {"client": client.files.client}
    for kind in KINDS:
        asked = sorted(found[kind])
        facts[kind] = dict(zip(asked, _at_once(lambda n: bool(client.has(kind, n)), asked) if kind == "textures"
                               else [bool(client.has(kind, n)) for n in asked]))
    facts["secret"] = {n: r for n, r in sorted(client.docs["secret"].items()) if n in found["functions"]}
    return facts, faults(found, unread, facts) + unguarded(sources, facts["secret"])


def written(facts):
    """tests/game_facts.json: one name a line, the files' numbers on one line per kind"""
    text = json.dumps(facts, indent=1)
    return re.sub(r"\[[\d,\s]*\]", lambda m: re.sub(r"\s+", " ", m[0]).replace("[ ", "[").replace(" ]", "]"), text) + "\n"


if __name__ == "__main__":
    sys.exit(main())
