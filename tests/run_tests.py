"""End-to-end tests for PullReady: each simulated player runs its own copy of the add-on.

Run:  pip install lupa  &&  python tests/run_tests.py
"""
import os
import sys
from lupa import lua51

HERE = os.path.dirname(os.path.abspath(__file__))
ADDON_DIR = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(HERE)
MOCK = open(os.path.join(HERE, "mock.lua")).read()
results = []


def check(cond, name):
    results.append((bool(cond), name))


class World:
    def __init__(self, members, raid=False, version="1.0.0"):
        # members: list of dicts name, cls, addon(bool), online(bool)
        self.now = 0.0
        self.raid = raid
        self.members = members
        self.outbox = []
        self.chat = []          # (sender, msg, channel)
        self.sent = []          # all addon messages
        self.clients = {}
        for i, m in enumerate(members):
            m.setdefault("online", True)
            m["guid"] = "Player-1-%08d" % (i + 1)
        for i, m in enumerate(members):
            if m["addon"] and m["online"]:
                self.clients[m["name"]] = self._client(i, version)

    def _roster(self, lua):
        return lua.table_from([lua.table_from({"name": m["name"], "guid": m["guid"], "class": m["cls"],
                                               "online": m["online"]}) for m in self.members])

    def _client(self, idx, version):
        lua = lua51.LuaRuntime()
        g = lua.globals()
        g.ADDON_DIR = ADDON_DIR
        g.ROSTER = self._roster(lua)
        g.ME = idx + 1
        g.RAID = self.raid
        g.NOW = self.now
        g.COMBAT = False
        g.VERSION_STR = version
        name = self.members[idx]["name"]
        g.NET_SEND = lambda p, m, ch, sender: self.outbox.append((p, m, ch, sender))
        g.CHAT_SEND = lambda m, ch: self.chat.append((name, m, ch))
        lua.execute(MOCK)
        return lua

    def g(self, name):
        return self.clients[name].globals()

    def sync_roster(self):
        for name, lua in self.clients.items():
            idx = next(i for i, m in enumerate(self.members) if m["name"] == name)
            lua.globals().ROSTER = self._roster(lua)
            lua.globals().ME = idx + 1

    def deliver(self):
        while self.outbox:
            p, m, ch, sender = self.outbox.pop(0)
            self.sent.append((sender, m, ch))
            for name, lua in self.clients.items():
                lua.globals().NOW = self.now
                lua.globals().FIRE("CHAT_MSG_ADDON", p, m, ch, sender)

    def run(self, seconds):
        end = self.now + seconds
        self.deliver()
        while True:
            dues = [(lua.globals().NEXT_DUE(), n) for n, lua in self.clients.items()]
            dues = [(d, n) for d, n in dues if d is not None and d <= end + 1e-9]
            if not dues:
                break
            d, n = min(dues)
            self.now = max(self.now, d)
            for lua in self.clients.values():
                lua.globals().NOW = self.now
            self.clients[n].globals().RUN_DUE()
            self.deliver()
        self.now = end
        for lua in self.clients.values():
            lua.globals().NOW = self.now

    def slash(self, name, msg):
        g = self.g(name)
        g.NOW = self.now
        g.SlashCmdList.PULLREADY(msg)
        self.deliver()

    def last(self, name):
        last = self.g(name).PR.last
        if last is None:
            return None
        rows = {r.name: (r.status, r.version) for r in last.rows.values()}
        return {"installed": last.installed, "total": last.total, "rows": rows}

    def window(self, name):
        return self.g(name).PullReadyFrame


def party():
    return [dict(name="Arin Lightbringer", cls="PALADIN", addon=True),
            dict(name="Borin Stonehand", cls="WARRIOR", addon=True),
            dict(name="Cira Moonwhisper", cls="DRUID", addon=True),
            dict(name="Dax Ironfoot", cls="HUNTER", addon=False),
            dict(name="Eli Dawnshade", cls="PRIEST", addon=True, online=False)]


# 1. Party of 5: 3 installed, 1 missing, 1 offline
w = World(party())
w.slash("Arin Lightbringer", "")
win = w.window("Arin Lightbringer")
check(win is not None and win.shown and win.title.text == "PullReady: checking...", "window opens with 'checking...' straight away")
w.run(3.5)
r = w.last("Arin Lightbringer")
check(r and r["installed"] == 3 and r["total"] == 5, "party: 3 of 5 installed (%s)" % (str(r and (r["installed"], r["total"])),))
check(r["rows"]["Dax Ironfoot"][0] == "missing", "party: player without add-on is 'missing'")
check(r["rows"]["Eli Dawnshade"][0] == "offline", "party: offline player is 'offline'")
check(r["rows"]["Borin Stonehand"] == ("installed", "1.0.0"), "party: version reported")
check(win.title.text == "PullReady: 3 of 5 installed", "window title: %s" % win.title.text)
check(win.post.enabled, "Post button enabled after check")
q = [m for s, m, ch in w.sent if m.startswith("Q;")]
a = [m for s, m, ch in w.sent if m.startswith("A;")]
check(len(q) == 1 and len(a) == 2, "one query, two answers (Borin, Cira): %d/%d" % (len(q), len(a)))
check(all(ch == "PARTY" for _, _, ch in w.sent), "messages go to PARTY")
check(w.window("Borin Stonehand") is None and len(w.g("Borin Stonehand").PRINTS) == 0, "members see nothing")
check(w.g("Arin Lightbringer").REGISTERED == "PullReady", "prefix registered")

# Post to group
w.slash("Arin Lightbringer", "post")
check(len(w.chat) == 1 and w.chat[0][2] == "PARTY", "post goes to party chat")
check(w.chat[0][1] == "PullReady: Dax Ironfoot doesn't have PullReady yet. Get it on CurseForge: search PullReady, game version WoW Forever.",
      "chat line: " + w.chat[0][1])

# 2. Everyone installed
w2 = World([dict(name="A One", cls="MAGE", addon=True), dict(name="B Two", cls="ROGUE", addon=True)])
w2.slash("A One", ""); w2.run(3.5); w2.slash("A One", "post")
check(w2.chat[-1][1] == "PullReady: everyone has PullReady.", "all installed line")
w2b = World([dict(name="A One", cls="MAGE", addon=True), dict(name="B Two", cls="ROGUE", addon=True, online=False)])
w2b.slash("A One", ""); w2b.run(3.5); w2b.slash("A One", "post")
check(w2b.chat[-1][1] == "PullReady: everyone online has PullReady.", "all online installed line")

# 3. Combat refuses the check
w3 = World(party())
w3.g("Arin Lightbringer").COMBAT = True
w3.slash("Arin Lightbringer", "")
check(len(w3.sent) == 0 and "Not during combat" in list(w3.g("Arin Lightbringer").PRINTS.values())[-1], "check refused in combat")

# 4. Raid of 40: 30 with add-on, 10 without
classes = ["WARRIOR", "MAGE", "PRIEST", "ROGUE", "DRUID", "HUNTER", "WARLOCK", "PALADIN", "SHAMAN"]
raid = [dict(name="Raider %02d Lastname" % i, cls=classes[i % 9], addon=(i < 30)) for i in range(40)]
w4 = World(raid, raid=True)
w4.slash("Raider 00 Lastname", ""); w4.run(3.5)
r4 = w4.last("Raider 00 Lastname")
check(r4["installed"] == 30 and r4["total"] == 40, "raid: 30 of 40 installed")
check(all(ch == "RAID" for _, _, ch in w4.sent), "raid messages go to RAID")
check(w4.window("Raider 00 Lastname").w == 16 * 2 + 2 * 250, "raid window uses two columns")
w4.slash("Raider 00 Lastname", "post")
check(len(w4.chat[-1][1]) <= 255, "long chat line stays under 255 (%d)" % len(w4.chat[-1][1]))
check(w4.chat[-1][1].startswith("PullReady: 10 players don't have"), "long list falls back to a count: " + w4.chat[-1][1][:60])

# 5. Someone joins after a check: automatic re-check updates the open window
w5 = World(party()[:3])
w5.slash("Arin Lightbringer", ""); w5.run(3.5)
w5.members.append(dict(name="Fen Swiftarrow", cls="HUNTER", addon=True, online=True, guid="Player-1-00000099"))
w5.clients["Fen Swiftarrow"] = w5._client(3, "1.0.0")
w5.sync_roster()
for n, lua in w5.clients.items():
    lua.globals().FIRE("GROUP_ROSTER_UPDATE")
w5.run(15)
r5 = w5.last("Arin Lightbringer")
check(r5["total"] == 4 and r5["rows"]["Fen Swiftarrow"][0] == "installed", "auto re-check after join sees the new player")
check(w5.window("Arin Lightbringer").title.text == "PullReady: 4 of 4 installed", "open window refreshed")
q5 = [m for s, m, ch in w5.sent if m.startswith("Q;") and s == "Arin Lightbringer"]
check(len(q5) == 2, "exactly one automatic re-check (%d queries)" % len(q5))
check(not any(m.startswith("Q;") for s, m, ch in w5.sent if s != "Arin Lightbringer"), "players who never ran a check don't re-check")

# 6. Window closed + someone without the add-on joins: a local note instead of a popup
w5.slash("Arin Lightbringer", "hide")
w5.members.append(dict(name="Gus Mudfoot", cls="SHAMAN", addon=False, online=True, guid="Player-1-00000098"))
w5.sync_roster()
w5.g("Arin Lightbringer").FIRE("GROUP_ROSTER_UPDATE")
w5.run(15)
check(not w5.window("Arin Lightbringer").shown, "closed window stays closed on auto re-check")
note = list(w5.g("Arin Lightbringer").PRINTS.values())[-1]
check("Gus Mudfoot doesn't have PullReady yet" in note and "/pr post" in note, "local note names the new player: " + note)

# 7. Unknown message types and garbage are ignored
w7 = World(party()[:2])
for msg in ["X;1;2;3", "", "Q", "A;;", "Z"]:
    w7.g("Borin Stonehand").FIRE("CHAT_MSG_ADDON", "PullReady", msg, "PARTY", "Someone")
w7.deliver()
check(len(w7.sent) == 0, "unknown or broken messages are ignored")

# 8. Two players check at the same time; each gets its own result
w8 = World(party()[:4])
w8.slash("Arin Lightbringer", ""); w8.slash("Borin Stonehand", ""); w8.run(3.5)
ra, rb = w8.last("Arin Lightbringer"), w8.last("Borin Stonehand")
check(ra["installed"] == 3 and rb["installed"] == 3, "parallel checks both complete (3/4 each)")

# 9. Solo
w9 = World([dict(name="Solo Person", cls="MAGE", addon=True)])
w9.slash("Solo Person", "")
r9 = w9.last("Solo Person")
check(r9["installed"] == 1 and r9["total"] == 1 and len(w9.sent) == 0, "solo: 1 of 1, nothing sent")
w9.slash("Solo Person", "post")
check(len(w9.chat) == 0, "solo post prints locally instead of chat")

# 10. Unpackaged checkout reports version 'dev'
w10 = World(party()[:2], version="@project-version@")
w10.slash("Arin Lightbringer", ""); w10.run(3.5)
check(w10.last("Arin Lightbringer")["rows"]["Borin Stonehand"][1] == "dev", "unpackaged version shows 'dev'")

# 11. Member in combat when the query arrives: no answer (documented limit)
w11 = World(party()[:2])
w11.g("Borin Stonehand").COMBAT = True
w11.slash("Arin Lightbringer", ""); w11.run(3.5)
check(w11.last("Arin Lightbringer")["rows"]["Borin Stonehand"][0] == "installed", "member in combat still answers when the game allows it")

# 12. Combat-blocked automatic check retries after combat
w12 = World(party()[:2])
w12.slash("Arin Lightbringer", ""); w12.run(3.5)
w12.g("Arin Lightbringer").COMBAT = True
w12.members.append(dict(name="Hal Greaves", cls="WARRIOR", addon=False, online=True, guid="Player-1-00000097"))
w12.sync_roster(); w12.g("Arin Lightbringer").FIRE("GROUP_ROSTER_UPDATE"); w12.run(15)
before = len([1 for s, m, _ in w12.sent if m.startswith("Q;")])
w12.g("Arin Lightbringer").COMBAT = False
w12.g("Arin Lightbringer").FIRE("PLAYER_REGEN_ENABLED"); w12.deliver(); w12.run(4)
after = len([1 for s, m, _ in w12.sent if m.startswith("Q;")])
check(before == 1 and after == 2, "auto check waits for combat to end (%d -> %d)" % (before, after))

# 13. Help
w.slash("Arin Lightbringer", "help")
check("/pr post" in "".join(w.g("Arin Lightbringer").PRINTS.values()), "help lists commands")

fails = [n for ok, n in results if not ok]
for ok, n in results:
    print(("PASS " if ok else "FAIL ") + n)
print("%d passed, %d failed" % (len(results) - len(fails), len(fails)))
sys.exit(1 if fails else 0)
