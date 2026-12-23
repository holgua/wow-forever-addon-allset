"""AllSet's code against the game's own files (scripts/game_facts.py, tests/game_facts.json; Holger, 23 Dec 2026): every
function, event, Enum value, template, atlas and texture AllSet asks for is one WoW Forever has, and what the game may keep
secret is asked about before it is used. No network here: a name the facts don't have yet fails until the script has run.

Run alone: python tests/run_tests.py game_facts   (the harness: tests/harness.py)
"""
import contextlib
import datetime
import io
import json
import tempfile

from harness import *  # noqa: F401,F403

sys.path.insert(0, os.path.join(REPO, "scripts"))
import game_facts as gf  # noqa: E402

FACTS = json.load(open(gf.FACTS, encoding="utf-8"))
KNOWN = {"C_Map", "C_QuestLog", "Enum", "UnitName", "CreateFrame", "ChatFrame_OpenChat", "ChatFrameUtil", "GameTooltip", "date"}


def read(text, name="X.lua"):
    """What the reader finds in one piece of code: { kind: names }, and what it couldn't read"""
    found, unread = gf.names({name: text}, KNOWN)
    return {k: sorted(v) for k, v in found.items() if v}, unread


def facts(**has):
    return dict({k: {} for k in gf.KINDS}, client="1.60.1.1", secret={}, **has)


# ---------------------------------------------------------------------------
# The reader: every way AllSet writes a name
# ---------------------------------------------------------------------------
for what, code, expected in (
        ("a guarded call", "local i = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(1)", {"functions": ["C_Map", "C_Map.GetMapInfo"]}),
        ("another word for a table", "local a, Q = 1, C_QuestLog\nif Q and Q.GetInfo then Q.GetInfo(1) end",
         {"functions": ["C_QuestLog", "C_QuestLog.GetInfo"]}),
        ("a function handed to pcall", "local get = C_Map.GetMapInfo\npcall(C_QuestLog.IsComplete, 5)",
         {"functions": ["C_Map.GetMapInfo", "C_QuestLog.IsComplete"]}),
        ("rawget and a name for it", 'local u = rawget(_G, "ChatFrameUtil")\nlocal o = u and u.OpenChat or rawget(_G, "ChatFrame_OpenChat")',
         {"functions": ["ChatFrameUtil", "ChatFrameUtil.OpenChat", "ChatFrame_OpenChat"]}),
        ("the game seam's list", 'PR.GAME_API = { "UnitName", "C_Map.GetBestMapForUnit", "SetModelUnit" }',
         {"functions": ["C_Map.GetBestMapForUnit", "UnitName"]}),
        ("a function that looks its word up", 'local function Word(k, e) return _G[k] or e end\nlocal w = { Word("REWARDS", "Rewards") }',
         {"functions": ["REWARDS"]}),
        ("a local of the same name", "local date = 5\nlocal function F(UnitName) return UnitName(date) end", {}),
        ("a comment and a text", '-- C_Map.Gone()\nlocal s = "UnitName(x) C_Map"', {}),
        ("an Enum value behind its checks", "local E = Enum\nlocal p = E and E.PowerType and E.PowerType.Mana",
         {"enums": ["PowerType", "PowerType.Mana"]}),
        ("an event, alone and in pcall", 'f:RegisterEvent("PLAYER_LOGIN")\npcall(f.RegisterEvent, f, "TRAINER_SHOW")',
         {"events": ["PLAYER_LOGIN", "TRAINER_SHOW"], "methods": ["RegisterEvent"]}),
        ("events from tables", 'local T = { UNIT_PET = "player", UNIT_LEVEL = "pet" }\nfor e in pairs(T) do f:RegisterEvent(e) end\n'
         'for _, e in ipairs({ "GROUP_JOINED", "UNIT_FLAGS" }) do f:RegisterEvent(e) end',
         {"events": ["GROUP_JOINED", "UNIT_FLAGS", "UNIT_LEVEL", "UNIT_PET"], "methods": ["RegisterEvent"]}),
        ("a frame, its template and its art", 'local P = "UI-Some-Plate"\nlocal f = CreateFrame("Frame", nil, x, "InsetFrameTemplate")\n'
         'f:SetAtlas(P)\nf:SetTexture("Interface\\\\Icons\\\\INV_Misc_Bag_08")\nf:SetTexture("Interface\\\\AddOns\\\\AllSet\\\\x")',
         {"functions": ["CreateFrame"], "templates": ["InsetFrameTemplate"], "atlases": ["UI-Some-Plate"],
          "textures": ["Interface\\Icons\\INV_Misc_Bag_08"], "methods": ["SetAtlas", "SetTexture"]}),
        ("AllSet's own methods", "function f:Refresh() end\nf:Refresh()\nf:Show()\n(\"x\"):rep(2)", {"methods": ["Show"]})):
    got, unread = read(code)
    check_eq((got, unread), (expected, []), "reader: " + what)
check_eq(read('C_Map.GetMapInfo(1)\n\nUnitName("x")')[0] and gf.names({"A.lua": "\n\nUnitName(1)"}, KNOWN)[0]["functions"],
         {"UnitName": ["A.lua:3"]}, "reader: says where")
for what, code in (("an event the code works out", "f:RegisterEvent(Next())"), ("a global the code works out", "local x = _G[names.a]"),
                   ("a function of a table it can't see", "local function F(t) return t.GetNumThings() end")):
    check(len(read(code)[1]) == 1, "reader: %s is reported, not passed over" % what, read(code)[1])

# ---------------------------------------------------------------------------
# A name the game doesn't have, or that nobody looked up yet, fails; a known exception doesn't
# ---------------------------------------------------------------------------
_on_purpose, gf.ON_PURPOSE = gf.ON_PURPOSE, {}
MADE_UP = {"functions": ("C_Map.GetMadeUp()", "C_Map.GetMadeUp"), "methods": ("f:SetMadeUp(1)", "SetMadeUp"),
           "events": ('f:RegisterEvent("MADE_UP")', "MADE_UP"), "enums": ("local x = Enum.PowerType.MadeUp", "PowerType.MadeUp"),
           "templates": ('CreateFrame("Frame", nil, x, "MadeUpTemplate")', "MadeUpTemplate"),
           "atlases": ('t:SetAtlas("ui-made-up")', "ui-made-up"), "textures": ('local t = "Interface\\\\Icons\\\\MadeUp"', "Interface\\Icons\\MadeUp")}
for kind, (code, name) in MADE_UP.items():
    found, unread = gf.names({"X.lua": code}, KNOWN)
    known = {k: {n: True for n in v} for k, v in found.items()}
    check(name in found[kind] and gf.faults(found, unread, facts(**known)) == [], "facts: %s the game has passes" % name)
    known[kind][name] = False
    said = gf.faults(found, unread, facts(**known))
    check(len(said) == 1 and name in said[0] and said[0].startswith("X.lua:1: "), "facts: made-up %s fails" % name, said)
    del known[kind][name]
    said = gf.faults(found, unread, facts(**known))
    check(len(said) == 1 and "run python scripts/game_facts.py" in said[0], "facts: %s, new, asks for the script" % name, said)
gf.ON_PURPOSE = {"ChatFrame_OpenChat": "an older client's"}
_old = gf.names({"X.lua": "ChatFrame_OpenChat()"}, KNOWN)
check(gf.faults(*_old, facts(functions={"ChatFrame_OpenChat": False})) == [], "facts: an exception with its reason passes")
check(len(gf.faults(*_old, facts(functions={"ChatFrame_OpenChat": True}))) == 1, "facts: an exception the game has after all fails")
check(len(gf.faults(*gf.names({"X.lua": "local x"}, KNOWN), facts())) == 1, "facts: an exception nobody asks for any more fails")
gf.ON_PURPOSE = _on_purpose

# ---------------------------------------------------------------------------
# Secret values: asked about before they are used
# ---------------------------------------------------------------------------
SECRET = {"UnitIsAFK": {"own": True, "values": 1, "boolean": True}, "UnitName": {"own": False, "values": 2, "boolean": False}}
GUARD = "local function Yes(v) return not PR.Secret(v) and v end\nlocal function Flag(fn, u) if not fn then return end\nlocal v = fn(u)\n" \
        "if Secret(v) then return false end return v end\nlocal function Bad(v) return v and not PR.Secret(v) end\n"
for what, code, wrong in (
        ("tested in place", 'if PR.GameAPI.UnitIsAFK("player") then x() end', 1),
        ("tested in place, behind its check", 'local idle = a or (PR.GameAPI.UnitIsAFK and PR.GameAPI.UnitIsAFK("player"))\nif idle then x() end', 1),
        ("handed to a guard", 'if PR.GameAPI.UnitIsAFK and Yes(PR.GameAPI.UnitIsAFK("player")) then x() end', 0),
        ("handed to one that tests it first (Performance.lua until 366-alpha)", 'if Bad(PR.GameAPI.UnitIsAFK("player")) then x() end', 1),
        ("the function handed to a guard", "local a = Flag(PR.GameAPI.UnitIsAFK, unit)", 0),
        ("the function handed to anything else", "local a = Ask(PR.GameAPI.UnitIsAFK, unit)", 1),
        ("a local, asked about first", 'local a = PR.GameAPI.UnitIsAFK("player")\nif PR.Secret(a) then return end\nif a then x() end', 0),
        ("a local, tested first", 'local a = PR.GameAPI.UnitIsAFK("player")\nif a and not PR.Secret(a) then x() end', 1),
        ("a name may be tested for being there", "local n = PR.GameAPI.UnitName(unit)\nif not n or PR.Secret(n) then return end", 0),
        ("a name compared first", 'local n = PR.GameAPI.UnitName(unit)\nif n == "Ann" and not PR.Secret(n) then x() end', 1),
        ("a second value compared first", 'local n, r = UnitName(unit)\nif Secret(n) then return end\nif r ~= "" then x() end', 1),
        ("your own name is never secret", 'local n = PR.GameAPI.UnitName("player")\nif n == "Ann" then x() end', 0)):
    said = gf.unguarded({"X.lua": GUARD + code}, SECRET)
    check(len(said) == wrong, "secret: " + what, said)

# ---------------------------------------------------------------------------
# What the script reads out of the client's files (made up here, in their shape)
# ---------------------------------------------------------------------------
_docs = gf.documentation(['''local Map = { Name = "Map", Type = "System", Namespace = "C_Things", Functions = {
    { Name = "GetThing", Type = "Function", Returns = { { Name = "a", Type = "number" } } },
    { Name = "GetAway", Type = "Function", SecretInSomePlace = true, SecretArguments = "AllowedWhenUntainted",
      Returns = { { Name = "a", Type = "bool" } } },
    { Name = "GetOther", Type = "Function", SecretWhenUnitIdentityRestricted = true, Returns = { { Name = "a", Type = "cstring" },
      { Name = "b", Type = "bool", NeverSecret = true } } },
    { Name = "GetOpen", Type = "Function", SecretInSomePlace = true, Returns = { { Name = "a", Type = "bool", NeverSecret = true } } } },
  Events = { { Name = "ThingCame", Type = "Event", LiteralName = "THING_CAME" } },
  Tables = { { Name = "Kind", Type = "Enumeration", Fields = { { Name = "Big", EnumValue = 0 } } },
             { Name = "Most", Type = "Constants", Values = { { Name = "MAX", Value = Enum.Kind.Big + 1 } } } } };
APIDocumentation:AddDocumentationTable(Map);''', '''local F = { Name = "F", Type = "ScriptObject", Functions = { { Name = "SetThing" } } };
APIDocumentation:AddDocumentationTable(F);''', "", "not Lua {"])
check_eq(_docs, {"functions": {"C_Things." + n for n in ("GetThing", "GetAway", "GetOther", "GetOpen")}, "spaces": {"C_Things"},
                 "methods": {"SetThing"}, "events": {"THING_CAME"}, "enums": {"Kind", "Kind.Big"},
                 "secret": {"C_Things.GetAway": {"own": True, "values": 1, "boolean": True},
                            "C_Things.GetOther": {"own": False, "values": 2, "boolean": False}}}, "client: the documentation")
_toc = "a/blizzard_x/blizzard_x.toc"
_ids = {"a/blizzard_x/" + f: 1 for f in ("both.lua", "mainline/fam.lua", "camelot/own.lua", "vanilla/old.lua", "no.lua", "boot.lua", "main.xml")}
check_eq(gf.loaded({_toc: "## Title: X\n# note\nBoth.lua\n[Family]\\Fam.lua\n[Game]\\Own.lua [AllowLoadGameType camelot]\n"
                          "Vanilla\\Old.lua [AllowLoadGameType vanilla, tbc]\nno.lua [AllowLoadGameType mainline] [ExcludeLoadGameType camelot]\n"
                          "boot.lua [Bootstrap]\nmain.xml\ngone.lua\n",
                    "a/blizzard_y/blizzard_y.toc": "## AllowLoadGameType: classic\nboth.lua\n",
                    "a/blizzard_z/blizzard_z.toc": "## AllowLoad: Glue\nboth.lua\n"}, _ids),
         sorted("a/blizzard_x/" + f for f in ("both.lua", "mainline/fam.lua", "camelot/own.lua", "boot.lua", "main.xml")),
         "client: the files WoW Forever loads, not another version's or the login screen's")
_words, _members, _xml = gf.window_code([("a.lua", 'function Bar_Do(x) x.y:SetThing("Quoted") Tab.Field = 1 end -- Noted'),
                                         ("a.xml", '<Frame name="PlateTemplate" mixin="PlateMixin"/>')])
check({"Bar_Do", "PlateMixin"} <= _words and not {"Quoted", "Noted", "SetThing"} & _words
      and {"Tab.Field", ".SetThing"} <= _members and _xml == {"PlateTemplate"}, "client: the window code's words")

# ---------------------------------------------------------------------------
# AllSet's code itself
# ---------------------------------------------------------------------------
SOURCES = gf.lua_files(REPO)
_found, _unread = gf.names(SOURCES, gf.globals_of(REPO))
_wrong = gf.faults(_found, _unread, FACTS)
check(not _wrong, "AllSet asks WoW Forever %s only for what it has (python scripts/game_facts.py)" % FACTS["client"], "\n".join(_wrong))
check(sum(len(_found[k]) for k in gf.KINDS) > 550 and all(_found[k] for k in gf.KINDS), "the reader finds AllSet's names of every kind")
_wrong = gf.unguarded(SOURCES, FACTS["secret"])
check(not _wrong, "AllSet asks whether a value the game may keep secret is, before it uses it", "\n".join(_wrong))
check(set(FACTS) == {"client", "secret", "files"} | set(gf.KINDS)
      and all(type(v) is bool for k in gf.KINDS for v in FACTS[k].values())
      and all(set(r) == {"own", "values", "boolean"} for r in FACTS["secret"].values()),
      "tests/game_facts.json holds names, yes or no and numbers, nothing of the game's files")

# ---------------------------------------------------------------------------
# Played through: the leader's game keeps secret all it may about the others. The panels still show each of them, nothing
# errors, and what only the game knew before (their most health and mana, fault 218) comes from their own AllSet
# ---------------------------------------------------------------------------
BO = "Borin Stonehand"


# ---------------------------------------------------------------------------
# The daily check (.github/workflows/client-check.yml): the newest client, looked up in the two days after it came out
# ---------------------------------------------------------------------------
_answer = '{"wow": {"version": "12.0.1.1"}, "wowf": {"version": "1.60.1.71619", "created_at": "2026-12-22 22:01:07"}}'
_client, _came = gf.latest(_answer)
_day = datetime.timedelta(days=1)
check((_client, str(_came)) == ("1.60.1.71619", "2026-12-22 22:01:07"), "daily check: the newest client and its time", _client)
check([gf.is_new(_came, _came + n * _day) for n in (0, 1, 1.9, 2, 30)] == [True, True, True, False, False],
      "daily check: a client is new for two days, so two daily runs see it")
for _bad in ('{"wowf": {"version": "1.60.1.71619\\nnew=yes", "created_at": "2026-12-22 22:01:07"}}', "{}", ""):
    try:
        gf.latest(_bad)
        check(False, "daily check: an answer it can't read is an error: %r" % _bad)
    except (ValueError, KeyError):
        check(True, "daily check: an answer it can't read is an error: %r" % _bad)
_flow = open(os.path.join(REPO, ".github", "workflows", "client-check.yml"), encoding="utf-8").read()
_names, _report = _flow[_flow.index("\n  names:\n"):].split("\n  report-names:\n")
check("contents: read" in _names and "write" not in _names and "GITHUB_TOKEN" not in _names,
      "daily check: the job that reads the game's files may write nothing and holds no token")
check("upload-artifact" not in _flow and "actions/cache" not in _flow, "daily check: the game's files are kept nowhere")
check("issues: write" in _report and "scripts/" not in _report.split("run: |")[0], "daily check: the job that opens the issue runs no script")

# The daily check asks only the files that answered last time: the fewest that still give every answer
_client = object.__new__(gf.Client)
_client.ids, _client.texts = {"a.lua": 1, "b.lua": 2, "c.lua": 3, "d.xml": 4, "e.lua": 5}, {"REWARDS"}
_text = {"a.lua": 'APIDocumentation:AddDocumentationTable({ Namespace = "C_Map", Functions = { { Name = "GetMapInfo", '
                  'SecretWhenInCombat = true, Returns = { { Name = "x", Type = "bool" } } } } })',
         "b.lua": "C_Map.GetMapInfo() Shared() f:SetAll()", "c.lua": "Shared()", "d.xml": '<Font name="SomeFont"/>', "e.lua": "Unasked()"}
_client.text = _text.get
_client._read(["a.lua"], ["b.lua", "c.lua", "d.xml", "e.lua"])
_asked = dict({k: {} for k in gf.KINDS}, functions={"C_Map.GetMapInfo": 1, "Shared": 1, "REWARDS": 1, "Gone": 1}, methods={"SetAll": 1},
              templates={"SomeFont": 1})
check_eq(_client.answering_files(_asked), {"docs": [1], "lua": [2], "xml": [4]},
         "quick: the documentation of every function asked for, then the fewest files; none for a name nobody has")
_few = FACTS["files"]
check(sorted(_few) == ["docs", "lua", "xml"] and all(type(n) is int for v in _few.values() for n in v) and 50 < sum(map(len, _few.values())) < 300,
      "quick: the facts hold those files' numbers, no names", {k: len(v) for k, v in _few.items()})


def looked_up(quick_has, all_have):
    """The exit code of "quick" and which clients it asked, with a stand-in for each"""
    asked, was = [], (gf.Client, gf.look, gf.newest)
    left = [all_have] if isinstance(all_have, bool) else list(all_have)

    def client(version, few=None):
        asked.append("few" if few else "all")
        has = quick_has if few else left.pop(0) if len(left) > 1 else left[0]
        return type("Stand", (), {"has": has, "files": type("Files", (), {"forget_missing": lambda _: asked.append("forget")})()})()
    gf.Client, gf.newest = client, lambda: asked.append("newest") or ("1.60.1.1", None)
    gf.look = lambda client, *_: ({"client": "1.60.1.1"}, [] if client.has else ["X.lua:1: Gone"])
    try:
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            return gf.main(["quick", "--client", "1.60.1.1"]), asked
    finally:
        gf.Client, gf.look, gf.newest = was


check_eq([looked_up(True, True), looked_up(False, True), looked_up(False, (False, True)), looked_up(False, False)],
         [(0, ["few"]), (0, ["few", "all"]), (0, ["few", "all", "forget", "all"]), (1, ["few", "all", "forget", "all", "newest"])],
         "quick: a name counts as gone when all the files lack it twice and the server still answers after that")

# A server that says "too many requests" is waited for (wago.tools did on the first run on GitHub), any other fault
# six times, longer each time
import urllib.error  # noqa: E402

try:
    import true_pictures as tp  # noqa: E402
except ImportError:                 # it needs Pillow, which the Release workflow doesn't install: it fetches nothing
    tp = None


def fetched(*answers):
    """What fetch gives for these answers in turn (a code with its Retry-After, or a text), and the seconds it waited"""
    left, waited, clock = list(answers), [], [0.0]

    def urlopen(request, timeout):
        answer = left.pop(0)
        if isinstance(answer, str):
            return io.BytesIO(answer.encode())
        raise urllib.error.HTTPError("x", answer[0], "x", {"Retry-After": answer[1]} if answer[1] else {}, None)

    def sleep(seconds):
        waited.append(seconds)
        clock[0] += seconds
    was = tp.urllib.request.urlopen, tp.time, tp._hold
    tp.urllib.request.urlopen, tp._hold = urlopen, 0.0
    tp.time = type("Clock", (), {"monotonic": staticmethod(lambda: clock[0]), "sleep": staticmethod(sleep)})
    try:
        return tp.fetch("https://example.org/x"), round(sum(waited))
    except urllib.error.HTTPError as e:
        return e.code, round(sum(waited))
    finally:
        tp.urllib.request.urlopen, tp.time, tp._hold = was


def newest_from(*answers):
    """What newest gives for these answers in turn, and the seconds it waited between them"""
    left, waited, was = list(answers), [], (tp.fetch, gf.time)
    tp.fetch, gf.time = lambda url: left.pop(0), type("Clock", (), {"sleep": staticmethod(waited.append)})
    try:
        with contextlib.redirect_stderr(io.StringIO()):
            return gf.newest()[0], waited
    except SystemExit as e:
        return str(e).split(":")[0], waited
    finally:
        tp.fetch, gf.time = was


def forgotten():
    """What is left of a folder with a missing file and a missing name, and what a table the server doesn't give does"""
    files, was = object.__new__(tp.GameFiles), tp.fetch
    with tempfile.TemporaryDirectory() as folder:
        files.folder, files.client, files._ids = folder, "1.60.1.1", {"a.blp": 7, "b.blp": None}
        for name, text in (("1", "x"), ("2", "")):
            with open(os.path.join(folder, name), "w") as f:
                f.write(text)
        files.forget_missing()
        tp.fetch = lambda url: b""
        try:
            files.table("Map")
            table = "read"
        except SystemExit as e:
            table = str(e)
        finally:
            tp.fetch = was
        return sorted(os.listdir(folder)), files._ids, table


if tp:
    check_eq([newest_from(_answer.encode()), newest_from(b"", b"<html>", _answer.encode()), newest_from(*[b""] * 5)],
             [("1.60.1.71619", []), ("1.60.1.71619", [30, 60]), ("wago.tools doesn't say which client is the newest", [30, 60, 120, 240])],
             "daily check: a server that gives no client to read is asked again, then the run breaks off")
    check_eq(forgotten(), (["1", "names.json"], {"a.blp": 7}, "wago.tools gave no table Map"),
             "the files: what the server lacked is asked for again; an empty table is its fault, and never kept")
    check_eq([fetched("a"), fetched((429, "7"), (429, None), "a"), fetched((429, "9999"), "a"), fetched(*[(429, "2")] * 20),
              fetched((502, None), "a"), fetched(*[(502, None)] * 6), fetched((404, None))],
             [(b"a", 0), (b"a", 67), (b"a", 300), (429, 38), (b"a", 5), (502, 135), (b"", 0)],
             "fetch: waits as long as the server asks, gives up after 20 such answers or six faults, no file is nothing")

# The fake client pretends nothing the game's files deny, but for the names on the list with their reasons
_has = World(details_party()).clients[LEAD].eval("""function(name)
    local t = _G
    for k in name:gmatch("[^.]+") do t = type(t) == "table" and rawget(t, k) or nil end
    return t ~= nil
end""")
_pretends = [n for n, yes in FACTS["functions"].items() if not yes and _has(n) and n not in gf.ON_PURPOSE]
check(_has("C_Map.GetMapInfo") and not _has("C_Map.GetMadeUp") and not _pretends, "the fake client has nothing the game lacks", _pretends)


def leader_sees(hide):
    """What the leader's panels say about Borin, and the errors kept, with these functions secret about the others"""
    p = details_party()
    p[1].update(cls="PALADIN", level=31, contents={0: {1: [929, 9], 2: [118, 3], 3: [3385, 5], 4: [2455, 3]}})
    w = World(p)
    g = w.g(LEAD)
    for name in hide:
        rule = FACTS["secret"][name]
        g.HIDE = g.HIDE or w.clients[LEAD].eval("""function(name, own, yes)
            local game, kept = PR.GameAPI and PR.GameAPI[name] or _G[name], 0
            local secret = yes and SECRET_BOOL or name:find("Max$") and SECRET or SECRET_STRING
            local function fn(unit, ...)
                if unit == "player" and not own then return game(unit, ...) end
                HIDDEN = (HIDDEN or 0) + 1
                return secret, secret, secret
            end
            if PR.GameAPI and PR.GameAPI[name] then PR.SetGameAPI(name, fn) end
            _G[name] = fn
        end""")
        g.HIDE(name, rule["own"], rule["boolean"])
    # What the leader's game said before the hiding goes, as after a login in the dungeon
    for key in ("healthMax", "manaMax", "status", "zone", "role", "visible"):
        g.PR.Put(w.guid(BO), "game." + key, None)
    for n in w.clients:
        w.fire(n, "PLAYER_ENTERING_WORLD", True, False)
    w.check(LEAD)
    w.settle()
    w.open(LEAD, BO)
    play(w, LEAD, 2)
    g.PR.ShowPartyPanel()
    play(w, LEAD, 70)
    g.LEADER_INDEX = 2                                     # Borin leads: whose AllSet checks first
    g.PR.FirstChecker()
    errors = [e.name + ": " + e.text for e in g.PR.errors.values()] if g.PR.errors else []
    return food_counts(w, LEAD, BO), errors, g.HIDDEN or 0


_food, _errors, _ = leader_sees([])
check(not _errors and _food == "0,0,9,8", "played through: nothing hidden: %s" % _food, _errors)
HIDES = [n for n in sorted(FACTS["secret"]) if n not in ("UnitGUID", "UnitName", "UnitClass", "UnitCastingInfo", "UnitChannelInfo")]
for _hide in [[n] for n in HIDES] + [HIDES]:                # one at a time, then all together, as in a dungeon
    _name = " and ".join(_hide)
    _counts, _errors, _asked = leader_sees(_hide)
    check(_asked > 0, "played through: %s is asked while AllSet runs" % _name)
    check(not _errors, "played through: %s secret, no error" % _name, _errors)
    check(_counts == _food, "played through: %s secret, Borin's food and potions count as before: %s, %s" % (_name, _counts, _food))
