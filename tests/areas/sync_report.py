"""The sync report /allset selftest saves (SyncReport.lua), the cache's sources and counts, the fake client's strictness

The debug panel went on 6 Dec 2026 (Holger: "i dont need the UI for cache and network"); what its Cache and Network
tabs showed is now the sync report, text lines saved with the self test's run.

Run alone: python tests/run_tests.py sync_report   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

# /allset debug is gone: alone and in a group it is an unknown command, nothing opens, nothing is sent
w31 = World([dict(name=SOLO, cls="MAGE", addon=True, role="DAMAGER", level=20, map="Elwynn Forest",
                  addons={"BugSack": "disabled"}, unspent=2)])
g31 = w31.g(SOLO)
w31.slash(SOLO, "debug")
check(len(w31.prints(SOLO)) == 1 and w31.prints(SOLO)[0].endswith('AllSet|r: No command "debug". The commands: /allset help')
      and w31.details(SOLO) is None
      and g31.AllSetDebugPanel is None and g31.PR.ShowDebugPanel is None,
      "/allset debug: no such command any more, no debug panel: %r" % w31.prints(SOLO)[-1:])
w31.run(5)
check(len(w31.sent) == 0 and len(w31.chat) == 0, "alone: nothing was sent, no add-on message, no chat")
o = click_minimap(w31, SOLO)
check(o is not None and o["name"] == SOLO, "alone: the minimap button opens your own details panel")
w31.slash(SOLO, "help")
check(not any("debug" in l for l in w31.prints(SOLO)[1:]), "help lists no debug command: %r" % w31.prints(SOLO))

# Names: the game's own unit frames show "First Last"; UnitName may hand back the last name as a second value
w31c = World([dict(name="Thorlas Verringtan", cls="PALADIN", addon=True, splitName=True),
              dict(name="Borin Stonehand", cls="WARRIOR", addon=True)])
w31c.slash("Thorlas Verringtan", ""); w31c.run(3.5)
check("Group table/Thorlas Verringtan/Check = you" in w31c.sync("Thorlas Verringtan")
      and w31c.g("Thorlas Verringtan").PR.Get(w31c.guid("Thorlas Verringtan"), "game.name") == "Thorlas-Verringtan",
      "the sync report names a player as the unit frame does (GetUnitName); the whisper name stays in the cache")

# The report's Summary and Group table: every value held, who is in sync and why not, each row as held
w32 = World(talent_party())
w32.require(LEAD, "BugSack"); w32.require(LEAD, "Details")
w32.slash(LEAD, ""); w32.run(3.5)
w32.now += 130
w32.run_only(LEAD)
cira = w32.guid("Cira Moonwhisper")
g32 = w32.g(LEAD)
r32 = w32.sync_rows(LEAD)
count = w32.clients[LEAD].eval("""function()
    local all, loc, net = 0, 0, 0
    for _, p in pairs(AllSet.players) do for _, e in pairs(p) do
        if e.source and e.value ~= nil then all = all + 1; if e.source == "network" then net = net + 1 else loc = loc + 1 end end
    end end
    return all, loc, net end""")()
check(r32["Summary/Values"] == "%d · %d local, %d network" % tuple(count) and re.match(r"^\d+\.\d KB$", r32["Summary/Size"]),
      "sync report: Values, every value held, local and network, and Size: %r" % r32["Summary/Values"])
check(r32["Summary/Players in sync"] == "3 of 5 · Missing: Dax Ironfoot (No AllSet), Eli Dawnshade (Offline)",
      "sync report: who is in sync, and why the others aren't: " + r32["Summary/Players in sync"])
check([r32["Group table/%s/Check" % n] for n in (LEAD, "Borin Stonehand", "Cira Moonwhisper", "Dax Ironfoot", "Eli Dawnshade")]
      == ["you", "answered", "answered", "no answer", "offline"],
      "sync report: each player's answer to the last check, in group order")
check(r32["Group table/Cira Moonwhisper/addons"] == "held" and r32["Group table/Cira Moonwhisper/petFood"] == "no row"
      and r32["Group table/Cira Moonwhisper/bagContents"] == "on click" and r32["Group table/Cira Moonwhisper/talents"] == "on open"
      and r32["Group table/Dax Ironfoot/addons"] == "none" and re.match(r"^2 min 1\d s ago$", r32["Group table/Cira Moonwhisper/Last heard"]),
      "sync report: each shared row as this client holds it: %r" % {k: v for k, v in r32.items() if "Cira" in k})
check(r32.get("Unknown values") == "None", "sync report: no unknown values in a healthy party")
check(g32.PR.countReads and all(c is not None for c in [g32.PR.cacheReads]), "sync report: reading counting stays on")
reads = {k: g32.PR.cacheReads[k].n for k in g32.PR.cacheReads}
w32.sync(LEAD)
check({k: g32.PR.cacheReads[k].n for k in g32.PR.cacheReads} == reads and g32.PR.countReads,
      "sync report: working it out reads nothing that counts")
check(w32.look(LEAD, "Cira Moonwhisper") == "notready", "the rules still apply: Cira is not ready")
check(g32.PR.Get(w32.guid("Borin Stonehand"), "game.near") is None and g32.PR.Get(cira, "game.guid") is None,
      "cache: no distance and no GUID copy any more")

# The open details panel reads the game twice a second, but only a value that changed is a write
w32.open(LEAD, "Cira Moonwhisper")
GAME_KEYS = ("game.unit", "game.name", "game.displayName", "game.class", "game.classFile", "game.level", "game.role",
             "game.zone", "game.status")
def game_writes():
    W = g32.PR.cacheWrites
    return {k: (W[k].n if W[k] else 0) for k in GAME_KEYS}
before, upd = game_writes(), g32.PR.CacheEntry(cira, "game.status").updatedAt
def tick(seconds):
    for _ in range(int(seconds * 2)):
        w32.now += 0.5
        w32.run_only(LEAD)
        w32.details(LEAD)                         # the panel's twice-a-second redraw
tick(30)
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
g32.PR.HideDetailsPanel()


# The cache: every value the UI shows is read from it, with where it came from and when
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
# A row in parts: the entry says how many parts are here while it arrives, and so does the report
msgs = list(w33.clients["Cira Moonwhisper"].eval(
    'function() return PR.RowMessages("addons", PR.OwnRow("addons")) end')().values())
check(len(msgs) > 1, "cache: Cira's add-on row needs %d parts" % len(msgs))
g33.NOW = w33.now
g33.PR.players[cira].addons.fp = None          # as if it hadn't arrived yet: parts of a row held are ignored
g33.FIRE("CHAT_MSG_ADDON", "AllSet", msgs[0], "WHISPER", "Cira Moonwhisper")
check((g33.PR.PartsArriving(cira, "addons", E(cira, "addons").heard) or (None, None))[:2] == (1, len(msgs)),
      "cache: 1 part of %d here" % len(msgs))
check(g33.PR.RowsArriving() == 1, "cache: one row arriving")
r33 = w33.sync_rows(LEAD)
check(r33["Group table/Cira Moonwhisper/addons"].startswith("1/%d · held none · announced " % len(msgs))
      and r33["Problems/Rows arriving"] == "Cira Moonwhisper (addons, 1 of %d parts)" % len(msgs),
      "sync report: a row arriving in parts, with its entry: %r" % r33["Group table/Cira Moonwhisper/addons"])
for m_ in msgs[1:]:
    g33.FIRE("CHAT_MSG_ADDON", "AllSet", m_, "WHISPER", "Cira Moonwhisper")
check(g33.PR.PartsArriving(cira, "addons", E(cira, "addons").heard) is None and g33.PR.RowsArriving() == 0,
      "cache: the whole row arrived, no parts left")
# Reads and writes are counted per key, all players together
R, W = g33.PR.cacheReads, g33.PR.cacheWrites
g33.NOW = w33.now
g33.PR.Put(cira, "test.key", 1, "local")
first = W["test.key"].first
g33.NOW = w33.now + 30; g33.PR.Put(cira, "test.key", 2, "local")
g33.NOW = w33.now + 60; g33.PR.Put(me, "test.key", 3, "local")
g33.PR.Get(cira, "test.key"); g33.PR.Get(me, "test.key")
check(W["test.key"].n == 3 and W["test.key"].first == first == w33.now and R["test.key"].n == 2,
      "cache: 3 writes and 2 reads of one key, both players together")
g33.PR.players[cira]["test.key"] = None; g33.PR.players[me]["test.key"] = None
g33.NOW = w33.now
# The rule: the panel, the rules and the summary read nothing but the cache
w33.open(LEAD, "Cira Moonwhisper")
g33.PR.HideDetailsPanel()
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
            assert(AllSet.DetailsPanelModel(m.guid), "details panel model")
            AllSet.Violations(m.guid); AllSet.Look(m.guid); AllSet.GameState(m.guid)
        end
        AllSet.Summary(AllSet.check.roster)
    end)
    for _, n in ipairs(names) do _G[n] = saved[n] end
    return ok, err
""")
check(ok, "the rule: the details panel, the rules and the summary read only the cache, no game API (%s)" % err)


# The network part of the report: this client's add-on messages
w46 = World(party())
g46 = w46.g(LEAD)
w46.slash(LEAD, ""); w46.run(10)
# The fake client is as strict as the game: a widget has only its type's methods, and a field nobody set is nil
_gf = w46.g(LEAD)
_f46, _b46 = _gf.CreateFrame("Frame"), _gf.CreateFrame("Button")
_t46, _s46 = _f46.CreateTexture(_f46), _f46.CreateFontString(_f46)
check(_f46.NoSuchMethod is None and _f46.topTab is None and _t46.tex is None,
      "fake client: an unknown method or a field nobody set is nil, not a no-op function")
check(_b46.RegisterForClicks is not None and _f46.RegisterForClicks is None and _f46.SetFrameStrata is not None
      and _t46.SetFrameStrata is None and _s46.SetWordWrap is not None and _t46.SetWordWrap is None,
      "fake client: each game method only on the widget types that have it")
check(_t46.GetVertexColor(_t46) == (1, 1, 1) and _f46.GetEffectiveScale(_f46) == 1,
      "fake client: GetVertexColor and GetEffectiveScale answer as the game does")
_heard46 = w46.clients[LEAD].execute("""local b, n = CreateFrame("Button", "FakeClientCheckButton"), 0
    b:RegisterEvent("FAKE_CLIENT_EVENT"); b:SetScript("OnEvent", function() n = n + 1 end)
    FIRE("FAKE_CLIENT_EVENT"); return n""")
check(_heard46 == 1, "fake client: a named Button hears the events it registered, as in the game")

net = w46.sync(LEAD)
check(re.search(r"Now/Combat = .*; Now/Last lockdown = .*; Now/Allowance = .*; Now/Waiting to send = .*; Now/Channel = .*; Now/Watched by = .*; "
                r"Last check/Check = .*; Last check/Started by = .*; Last check/Players = .*; Last check/Answers = .*; "
                r"Last check/Status = .*; Load, last minute/Messages = .*; Load, last minute/Rows = .*; "
                r"Load, last minute/Traffic = .*; Load, last minute/Average row = .*; Load, last minute/Busiest second = .*; "
                r"Response time/Answer = .*; Response time/Row = .*; Problems/Throttled = .*; Problems/Dropped = .*; "
                r"Problems/Open asks = .*; Problems/Rows arriving = .*; Problems/Rows given up = .*; Largest messages/.*$",
                net) is not None,
      "sync report: Now, Last check, the load, response times, problems and the largest messages, in order: " + net)
def R46(key):
    return w46.sync_rows(LEAD)[key]
check([R46("Now/" + k) for k in ("Combat", "Last lockdown", "Channel", "Watched by")]
      == ["Not in combat", "None", "PARTY", "Nobody"]
      and re.match(r"^\d+ of 10 messages \(expected, not measured on Forever\)$", R46("Now/Allowance")),
      "network: now: not in combat, never refused for lockdown, the allowance AllSet expects, the channel, no watch lease")
check(re.match(r"^\d+ · 1\d s ago$", R46("Last check/Check")) and R46("Last check/Started by") == "This client, /allset"
      and R46("Last check/Players") == "5 · 1 offline" and R46("Last check/Status") == "Done"
      and R46("Last check/Answers") == "3 of 4 · no answer: Dax Ironfoot",
      "network: the last check: its id and age, who started it, players, answers, done: %r"
      % [R46("Last check/" + k) for k in ("Check", "Started by", "Players", "Answers", "Status")])
sent_now = w46.clients[LEAD].eval("function() local u, d = {}, {} AllSet.NetSeconds(u, d) local a, b = 0, 0 "
                                 "for i = 1, 60 do a, b = math.max(a, u[i]), math.max(b, d[i]) end return a, b end")()
check(R46("Load, last minute/Busiest second") == "%d sent · %d received" % tuple(sent_now) and sent_now[0] > 0,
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
check(re.match(r"^[\d.]+/s sent · [\d.]+/s received$", R46("Load, last minute/Messages")),
      "network: messages per second: " + R46("Load, last minute/Messages"))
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
check([R46("Problems/" + k) for k in ("Throttled", "Dropped", "Open asks", "Rows arriving", "Rows given up")] == ["None"] * 5
      and R46("Now/Waiting to send") == "None",
      "network: no problems in a healthy party: %r" % net)
# Largest messages: three types, longest first, with whose they were
big = [x for x in net.split("; ") if x.startswith("Largest messages/")]
sizes = [int(re.search(r"= (\d+) bytes", x).group(1)) for x in big]
rowbig = [x for x in big if x.startswith("Largest messages/Row (I) = ")]
check(len(big) == 3 and sizes == sorted(sizes, reverse=True) and len(rowbig) == 1
      and re.match(r"^Largest messages/Row \(I\) = \d+ bytes · \w+, (Borin Stonehand|Cira Moonwhisper)$", rowbig[0]),
      "network: the three message types with the longest message, longest first, with whose (and which row): %r" % big)
longest_row = max(len(m) for snd, m, ch in w46.sent if is_kind(m, "I"))
longest_any = max(len(m) for snd, m, ch in w46.sent)
check(int(re.search(r"= (\d+) bytes", rowbig[0]).group(1)) == longest_row and sizes[0] == longest_any,
      "network: the sizes are the longest messages sent and heard (%r, %d, %d)" % (big, longest_row, longest_any))
# Older than a minute: the load goes back to 0
w46.run(70)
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
check(n46 > 0 and re.match(r"^%d times? · last \d+ s ago$" % n46, R46("Problems/Throttled")),
      "network: every refusal for the throttle is counted (%d): %s" % (n46, R46("Problems/Throttled")))

# Waiting to send, Dropped: blocked for over a minute, an ask waits and is given up
g46.LOCKDOWN = True
g46.PR.players[w46.guid("Borin Stonehand")].addons.fp = None
if g46.PR.SyncRecord(w46.guid("Borin Stonehand"), "addons") is not None:   # asked often enough: not asked again meanwhile
    g46.PR.SyncRecord(w46.guid("Borin Stonehand"), "addons").tries = 6
g46.PR.SendAsk("addons", w46.clients[LEAD].table_from([w46.guid("Borin Stonehand")]), "PARTY")
w46.run(5)
check(re.match(r"^\d+ messages? · oldest queued [45] s ago · Ask \(K\)", R46("Now/Waiting to send")),
      "network: a message waiting to be sent, with its type: " + R46("Now/Waiting to send"))
check(re.match(r"^Refused \d s ago$", R46("Now/Last lockdown")) and R46("Now/Allowance").startswith("0 of 10"),
      "network: the game refused it for lockdown, no allowance left: %s, %s" % (R46("Now/Last lockdown"), R46("Now/Allowance")))
w46.run(65)
g46.PR.players[w46.guid("Borin Stonehand")].addons.fp = g46.PR.players[w46.guid("Borin Stonehand")].addons.heard
g46.LOCKDOWN = False
w46.run(4)                                     # what queued up meanwhile goes out at the allowance, 1 a second
check(re.match(r"^\d+ times? · last \d+ s ago$", R46("Problems/Dropped")) and R46("Now/Waiting to send") == "None",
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
check(R46("Problems/Open asks") == "Cira Moonwhisper (addons)", "network: a row asked for that doesn't come: " + R46("Problems/Open asks"))
check(R46("Problems/Rows arriving") == "Borin Stonehand (space, 1 of 2 parts)",
      "network: a row half received: " + R46("Problems/Rows arriving"))
check(re.match(r"^newer, asked \d · held \w+ · announced zzzzzz · asked for zzzzzz \d s ago, \d for it, \d+ in all"
               r"( · counted as asked .* ago)?$",
               R46("Group table/Cira Moonwhisper/addons")),
      "sync report: a row asked for, with its fingerprints and asks: " + R46("Group table/Cira Moonwhisper/addons"))
# A row asked for every time allowed: given up, no longer an open ask
ca46 = g46.PR.SyncRecord(cira46, "addons")
tries46 = ca46.tries
ca46.tries = g46.PR.ASK_TRIES
sp46.heard = "yyyyyy"                          # the half row is the one announced
check(R46("Problems/Open asks") == "None"
      and re.match(r"^Cira Moonwhisper \(addons, asked 6 times, last \d s ago\)$", R46("Problems/Rows given up")),
      "network: a row asked for 6 times that didn't come is given up: " + R46("Problems/Rows given up"))
check(R46("Group table/Cira Moonwhisper/addons").startswith("newer, gave up · ")
      and R46("Group table/Borin Stonehand/space").startswith("1/2 · held none · announced yyyyyy"),
      "sync report: the Group table shows it given up, and the row arriving in parts: %r, %r"
      % (R46("Group table/Cira Moonwhisper/addons"), R46("Group table/Borin Stonehand/space")))
ca46.tries = tries46
w46.run(40)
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

# The character fingerprint (CharacterFingerprint.lua; Holger, 7 Dec 2026: "add all kinds of character fingerprint data
# to the selftest output"): every value the cache holds about each player, whole, so a run pasted from a real group
# rebuilds those players here (character_member, load_character in tests/harness.py)
# PR.Literal: any value as one line of Lua that reads back to the same value
w60 = World([dict(name=SOLO, cls="MAGE", addon=True)])
P60, lua60 = w60.g(SOLO).PR, w60.clients[SOLO]
back60 = lua60.eval("""function(v)
    local s = AllSet.Literal(v)
    local chunk = loadstring("return " .. s); setfenv(chunk, {})
    return s, chunk()
end""")
deep60 = lua60.eval("""function(a, b)
    local function same(x, y)
        if type(x) ~= type(y) then return false end
        if type(x) ~= "table" then return x == y or (x ~= x and y ~= y) end
        for k, v in pairs(x) do if not same(v, y[k]) then return false end end
        for k in pairs(y) do if x[k] == nil then return false end end
        return true
    end
    return same(a, b)
end""")
v60 = lua60.eval("""{ 19, "a \\"quoted\\"\\nline\\0with\\1control\\\\", 0.1, 1/3, -2.5e-300, 2^60, 1/0, -1/0, true, false,
    nil, 7, slots = { [3] = { 100, 100, about = "more" }, [16] = { 75, 100 } }, ["game.level"] = 21, [0.5] = "half",
    [true] = 1, empty = {} }""")
s60, r60 = back60(v60)
check("\n" not in s60 and "\r" not in s60 and deep60(v60, r60),
      "character fingerprint: PR.Literal writes a value on one line that reads back the same (quotes, line breaks, "
      "control characters, exact numbers, endless ones, holes, odd keys): " + s60[:120])
check(back60(lua60.eval('{ b = 1, a = 2, [2] = "x", [10] = "y" }'))[0] == '{[2]="x",[10]="y",a=2,b=1}',
      "character fingerprint: keys sorted, numbers before names, so the same value is always the same line")
cyc60 = lua60.eval("(function() local t = { n = 1 }; t.self = t; t.fn = print; return t end)()")
check(back60(cyc60)[0] == "{fn=nil,n=1,self=nil}" and back60(0 / 1)[0] == "0" and back60(lua60.eval("0/0"))[0] == "0/0",
      "character fingerprint: a function or a cycle is nil, never an error; NaN reads back: %r" % back60(cyc60)[0])

# The lines: one per player (GUID, whether it is you), then one per key the cache holds, sorted; read without counting
w61 = World(details_party())
w61.slash(LEAD, ""); w61.run(3.5)
V61 = "Borin Stonehand"
w61.open(V61, LEAD); w61.run(3)
g61 = w61.g(V61)
reads61 = {k: g61.PR.cacheReads[k].n for k in g61.PR.cacheReads}
lines61 = list(g61.PR.CharacterFingerprint().values())
check({k: g61.PR.cacheReads[k].n for k in g61.PR.cacheReads} == reads61,
      "character fingerprint: working it out reads nothing that counts")
check(all(CHARACTER_LINE.match(l) for l in lines61) and lines61[0] == 'Character/%s = {guid="%s",you=true}' % (V61, w61.guid(V61)),
      "character fingerprint: every line is Character/<name>[/<key>] = {...}, yourself first: %r" % lines61[:1])
text61 = "AllSet self test: 40 passed, 0 failed, 0 skipped\nSync:\nSummary/Values = 1\nCharacter fingerprint:\n" + "\n".join(lines61)
p61 = parse_character(text61)
check(list(p61) == [V61, LEAD, "Cira Moonwhisper", "Dax Ironfoot", "Eli Dawnshade"]
      and p61[LEAD]["guid"] == w61.guid(LEAD) and not p61[LEAD]["you"] and p61[V61]["you"],
      "character fingerprint: every player the cache holds, in the sync report's order, read back from the whole pasted run")
keys61 = list(p61[LEAD]["entries"])
check(keys61 == sorted(keys61) and {"game.level", "game.classFile", "game.items", "allset.state", "equipment",
                                    "durability", "space", "food", "addons"} <= set(keys61),
      "character fingerprint: the game's facts and every row held, keys sorted: %r" % keys61)
a61 = character_values(text61, LEAD)
check(a61["game.level"] == 21 and a61["game.classFile"] == "PALADIN" and a61["equipment"]["slots"][5]["itemID"] == 50005
      and a61["durability"]["slots"][5][1] == 20 and a61["food"]["all"]["buff"] == 51 and a61["space"]["total"] == 36,
      "character fingerprint: the values whole, as decoded: level, class, equipment, durability, food, bags")
check(re.search(r'^Character/Arin Lightbringer/talents = \{heard="[^"]+"\}$', text61, re.M)
      and re.search(r'^Character/Arin Lightbringer/equipment = \{fp="([^"]+)",heard="\1",source="network",value=\{', text61, re.M),
      "character fingerprint: a row not fetched has only the fingerprint announced; a row held its own, source and value")

# Rebuilt: Arin as Borin's client held him, loaded into a new group's client with no Arin client at all, draws the same
# details panel and the same badge
w61b = World([character_member(text61, LEAD, new_rules=True), dict(name=V61, cls="WARRIOR", addon=True, role="DAMAGER",
                                                                   level=20, map="Westfall", near=True)])
w61b.run(5)
load_character(w61b, V61, text61, LEAD)
w61b.open(V61, LEAD)
d61, e61 = w61.details(V61), w61b.details(V61)
check_eq({k: e61[k] for k in d61}, d61, "character fingerprint: another player rebuilt draws the same details panel")
check(w61b.g(V61).PR.Look(w61.guid(LEAD)) == g61.PR.Look(w61.guid(LEAD)) == "notready",
      "character fingerprint: and has the same badge (not ready)")
# Yourself: Borin's own fingerprint, loaded into Arin's client in a new group, draws what Borin's own panel drew
w61.open(V61, V61)
own61 = w61.details(V61)
text61 = "\n".join(g61.PR.CharacterFingerprint().values())
w61c = World([dict(name=LEAD, cls="PALADIN", addon=True, role="TANK", level=21, map="Westfall"),
              character_member(text61, V61)])
w61c.run(5)
load_character(w61c, LEAD, text61, V61)
w61c.open(LEAD, V61)
re61 = w61c.details(LEAD)
check_eq({k: re61[k] for k in own61}, own61, "character fingerprint: yourself rebuilt draws your own details panel")
