"""End-to-end tests for AllSet: each simulated player runs its own copy of the add-on.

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
    def __init__(self, members, raid=False, version="1"):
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
        keys = ("level", "role", "map", "near", "afk", "dnd", "dead", "ghost")
        rows = []
        for m in self.members:
            d = {"name": m["name"], "guid": m["guid"], "class": m["cls"], "online": m["online"]}
            for k in keys:
                if k in m:
                    d[k] = m[k]
            rows.append(lua.table_from(d))
        return lua.table_from(rows)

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
        installed = [dict(folder="AllSet", title="AllSet", state="loaded")]
        for folder, state in self.members[idx].get("addons", {}).items():
            installed.append(dict(folder=folder, title=folder, state=state))
        g.ADDONS = lua.table_from([lua.table_from(a) for a in installed])
        name = self.members[idx]["name"]
        g.NET_SEND = lambda p, m, ch, sender: self.outbox.append((p, m, ch, sender))
        g.CHAT_SEND = lambda m, ch: self.chat.append((name, m, ch))
        lua.execute(MOCK)
        return lua

    def g(self, name):
        return self.clients[name].globals()

    def sync_roster(self, frames=True):
        for name, lua in self.clients.items():
            idx = next(i for i, m in enumerate(self.members) if m["name"] == name)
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
        return next(m["guid"] for m in self.members if m["name"] == member)

    def badge(self, viewer, member):
        g = self.g(viewer)
        g.NOW = self.now
        g.TICK()
        state, outline = g.BADGE_OF(self.guid(member))
        return state, outline

    def open(self, viewer, member, button="LeftButton"):
        g = self.g(viewer)
        g.NOW = self.now
        g.TICK()
        ok = g.CLICK_BADGE(self.guid(member), button)
        return self.overlay(viewer) if ok else None

    def overlay(self, viewer):
        g = self.g(viewer)
        g.NOW = self.now
        g.PR.RefreshOverlay()
        o = g.OVERLAY()
        return None if o is None else dict(o.items())

    def prints(self, name):
        return list(self.g(name).PRINTS.values())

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
        g.SlashCmdList.ALLSET(msg)
        self.deliver()

    def last(self, name):
        last = self.g(name).PR.last
        if last is None:
            return None
        return {"installed": last.installed, "total": last.total,
                "missing": list(last.missing.values()), "offline": list(last.offline.values()),
                "notready": [x.name for x in last.notready.values()]}



LINK = "|Haddon:AllSet:post|h|cff71d5ff[Post to group]|r|h"


def add_client(w, name, version="1"):
    idx = next(i for i, m in enumerate(w.members) if m["name"] == name)
    w.clients[name] = w._client(idx, version)
    w.sync_roster()


def party():
    return [dict(name="Arin Lightbringer", cls="PALADIN", addon=True, role="TANK", level=21, map="Westfall"),
            dict(name="Borin Stonehand", cls="WARRIOR", addon=True, role="DAMAGER", level=20, map="Westfall", near=True),
            dict(name="Cira Moonwhisper", cls="DRUID", addon=True, role="HEALER", level=19, map="Stormwind City"),
            dict(name="Dax Ironfoot", cls="HUNTER", addon=False, role="DAMAGER", level=18, map="Westfall", near=True, afk=True),
            dict(name="Eli Dawnshade", cls="PRIEST", addon=True, online=False, role="HEALER", level=20)]


LEAD = "Arin Lightbringer"

# 1. Party of 5: 3 with AllSet, 1 without, 1 offline
w = World(party())
check(w.badge(LEAD, "Borin Stonehand")[0] is None, "no badges before the first check")
w.g(LEAD).SlashCmdList.ALLSET("")          # query sent, answers not delivered yet
check(w.badge(LEAD, "Borin Stonehand")[0] == "checking", "badge shows 'checking' while waiting")
check(w.badge(LEAD, "Arin Lightbringer")[0] == "installed", "your own badge is green straight away")
check(w.badge(LEAD, "Eli Dawnshade")[0] == "offline", "offline player's badge is grey straight away")
w.deliver()
w.run(3.5)
check(w.badge(LEAD, "Borin Stonehand") == ("installed", False), "Borin: green, no outline")
check(w.badge(LEAD, "Cira Moonwhisper")[0] == "installed", "Cira: green")
check(w.badge(LEAD, "Dax Ironfoot") == ("missing", True), "Dax: orange with frame outline")
check(w.badge(LEAD, "Eli Dawnshade")[0] == "offline", "Eli: grey")
r = w.last(LEAD)
check(r["installed"] == 3 and r["total"] == 5, "summary counts 3 of 5")
line = w.prints(LEAD)[-1]
check(line == "|cffffcc00AllSet|r: 3 of 5 have AllSet. Not installed: Dax Ironfoot. Offline: Eli Dawnshade. " + LINK,
      "private summary line: " + line)
q = [m for s, m, ch in w.sent if m.startswith("Q;")]
a = [m for s, m, ch in w.sent if m.startswith("A;")]
check(len(q) == 1 and len(a) == 2, "one query, two answers (%d/%d)" % (len(q), len(a)))
check(all(ch == "PARTY" for _, _, ch in w.sent), "messages go to PARTY")
check(len(w.prints("Borin Stonehand")) == 0 and w.badge("Borin Stonehand", "Dax Ironfoot")[0] is None,
      "members who didn't check see nothing")
check(w.g(LEAD).REGISTERED == "AllSet", "prefix registered")

# 2. Overlays
o = w.open(LEAD, "Borin Stonehand")
check(o and o["name"] == "Borin Stonehand" and o["sub"] == "Damage  ·  Level 20 Warrior", "header: name, role, level, class")
check(o["verdict"] == "Has AllSet", "Borin verdict: Has AllSet")
check((o["k1"], o["v1"], o["k2"], o["v2"]) == ("Location", "Westfall (within 40 yd)", "Status", "Online"),
      "Borin rows: %s" % [o["k1"], o["v1"], o["k2"], o["v2"]])
o = w.open(LEAD, "Cira Moonwhisper")
check(o["v1"] == "Stormwind City" and o["v2"] == "Online", "Cira: Stormwind City, no range note")
o = w.open(LEAD, "Dax Ironfoot")
check(o["verdict"] == "No AllSet" and o["v1"] == "Westfall (within 40 yd)" and o["v2"] == "AFK", "Dax: No AllSet, AFK")
o = w.open(LEAD, "Eli Dawnshade")
check(o["verdict"] == "Not checked before going offline" and o["v1"] == "Unknown" and o["v2"] == "Offline",
      "Eli: offline before any check, duration unknown: %s / %s" % (o["verdict"], o["v2"]))
o = w.open(LEAD, "Arin Lightbringer")
check(o["sub"] == "Tank  ·  Level 21 Paladin" and o["v1"] == "Westfall", "your own overlay")
check(all(k in ("Location", "Status") for k in (o["k1"], o["k2"])), "same two rows on every overlay")

# 3. Live overlay: Dax comes back from AFK while it's open
w.open(LEAD, "Dax Ironfoot")
w.members[3]["afk"] = False
w.sync_roster(frames=False)
check(w.overlay(LEAD)["v2"] == "Online", "overlay updates without a new check")

# 4. Post to group
w.slash(LEAD, "post")
check(len(w.chat) == 1 and w.chat[0][2] == "PARTY", "post goes to party chat")
check(w.chat[0][1] == "AllSet: Dax Ironfoot doesn't have AllSet yet. Get it on CurseForge: search AllSet, game version WoW Forever.",
      "post line: " + w.chat[0][1])
w.g(LEAD).CLICK_LINK("addon:AllSet:post"); w.deliver()
check(len(w.chat) == 2, "clicking [Post to group] in your chat posts too")

# 5. Fading: green and grey go after 2 minutes, orange stays
w.run(121)
check(w.badge(LEAD, "Borin Stonehand")[0] is None and w.badge(LEAD, "Eli Dawnshade")[0] is None, "green and grey fade after 2 min")
check(w.badge(LEAD, "Dax Ironfoot")[0] == "missing", "orange stays")

# 6. Dax installs AllSet and logs back in: his hello turns him green, no check needed
w.members[3]["addon"] = True
add_client(w, "Dax Ironfoot")
w.fire("Dax Ironfoot", "PLAYER_ENTERING_WORLD", True, False)
w.run(4)
check(w.badge(LEAD, "Dax Ironfoot")[0] == "installed", "hello turns Dax green")
check(w.prints(LEAD)[-1].endswith("Dax Ironfoot now has AllSet."), "chat: Dax now has AllSet")

# 7. Eli comes online: automatic re-check, one line in chat
w.members[4]["online"] = True
w.members[4]["map"] = "Westfall"
add_client(w, "Eli Dawnshade")
w.fire(LEAD, "UNIT_CONNECTION", "party4", True)
w.run(15)
check(w.badge(LEAD, "Eli Dawnshade")[0] == "installed", "Eli online: green after the automatic check")
check(w.prints(LEAD)[-1].endswith("Eli Dawnshade has AllSet."), "chat: one line about Eli: " + w.prints(LEAD)[-1])

# 8. Borin goes offline: status shows for how long, verdict says what we knew
w.members[1]["online"] = False
del w.clients["Borin Stonehand"]
w.sync_roster(frames=False)
w.fire(LEAD, "UNIT_CONNECTION", "party1", False)
w.run(5 * 60)
o = w.open(LEAD, "Borin Stonehand")
check(o is None, "Borin's grey badge has faded after 2 min (nothing to click)")
w.slash(LEAD, ""); w.run(3.5)
o = w.open(LEAD, "Borin Stonehand")
check(o["verdict"] == "Had AllSet before going offline" and o["v2"] == "Offline for 5 min" and o["v1"] == "Unknown",
      "offline overlay: %s / %s / %s" % (o["verdict"], o["v2"], o["v1"]))

# 9. Someone without AllSet joins: automatic check, orange badge, one line with the post link
w9 = World(party()[:3])
w9.slash(LEAD, ""); w9.run(3.5)
w9.members.append(dict(name="Gus Mudfoot", cls="SHAMAN", addon=False, online=True, guid="Player-1-00000098", map="Westfall"))
w9.sync_roster()
w9.fire(LEAD, "GROUP_ROSTER_UPDATE")
w9.run(15)
check(w9.badge(LEAD, "Gus Mudfoot")[0] == "missing", "joiner without AllSet: orange")
check(w9.prints(LEAD)[-1].endswith("Gus Mudfoot doesn't have AllSet. " + LINK), "chat line for the joiner")
q9 = [m for s, m, ch in w9.sent if m.startswith("Q;") and s == LEAD]
check(len(q9) == 2, "exactly one automatic re-check (%d queries)" % len(q9))
check(not any(m.startswith("Q;") for s, m, ch in w9.sent if s != LEAD), "players who never ran a check don't re-check")

# 10. Right-click hides every badge; /allset hide does the same
w.open(LEAD, "Dax Ironfoot", "RightButton")
check(w.badge(LEAD, "Dax Ironfoot")[0] is None and w.g(LEAD).PR.BadgeCount() == 0, "right-click hides all badges")
w.slash(LEAD, ""); w.run(3.5)
check(w.g(LEAD).PR.BadgeCount() > 0, "a new check shows them again")
w.slash(LEAD, "hide")
check(w.g(LEAD).PR.BadgeCount() == 0, "/allset hide hides them")

# 11. Combat: badges go away during the fight and come back after
w11 = World(party()[:4])
w11.slash(LEAD, ""); w11.run(3.5)
w11.fire(LEAD, "PLAYER_REGEN_DISABLED")
check(w11.badge(LEAD, "Dax Ironfoot")[0] is None, "no badges in combat")
w11.fire(LEAD, "PLAYER_REGEN_ENABLED")
check(w11.badge(LEAD, "Dax Ironfoot")[0] == "missing", "badges back after combat")

# 12. Manual check refused in combat; automatic one waits for the end of combat
w12 = World(party()[:2])
w12.g(LEAD).COMBAT = True
w12.slash(LEAD, "")
check(len(w12.sent) == 0 and "Not during combat" in w12.prints(LEAD)[-1], "check refused in combat")
w12.g(LEAD).COMBAT = False
w12.slash(LEAD, ""); w12.run(3.5)
w12.g(LEAD).COMBAT = True
w12.members.append(dict(name="Hal Greaves", cls="WARRIOR", addon=False, online=True, guid="Player-1-00000097"))
w12.sync_roster(); w12.fire(LEAD, "GROUP_ROSTER_UPDATE"); w12.run(15)
before = len([1 for s, m, _ in w12.sent if m.startswith("Q;")])
w12.g(LEAD).COMBAT = False
w12.fire(LEAD, "PLAYER_REGEN_ENABLED"); w12.run(4)
after = len([1 for s, m, _ in w12.sent if m.startswith("Q;")])
check(before == 1 and after == 2, "auto check waits for combat to end (%d -> %d)" % (before, after))

# 13. Raid of 40 with 10 long-named players missing: names over several lines, nothing cut
classes = ["WARRIOR", "MAGE", "PRIEST", "ROGUE", "DRUID", "HUNTER", "WARLOCK", "PALADIN", "SHAMAN"]
raid = [dict(name="Raider %02d Longlastname" % i, cls=classes[i % 9], addon=(i < 30)) for i in range(40)]
w13 = World(raid, raid=True)
w13.slash("Raider 00 Longlastname", ""); w13.run(3.5)
r13 = w13.last("Raider 00 Longlastname")
check(r13["installed"] == 30 and r13["total"] == 40, "raid: 30 of 40")
check(all(ch == "RAID" for _, _, ch in w13.sent), "raid messages go to RAID")
check(w13.g("Raider 00 Longlastname").PR.BadgeCount() == 40, "a badge on every raid frame")
w13.slash("Raider 00 Longlastname", "post")
posted = [m for _, m, _ in w13.chat]
check(len(posted) >= 2 and all(len(m) <= 255 for m in posted), "long post split into lines of at most 255 (%d lines)" % len(posted))
check(all(("Raider %02d Longlastname" % i) in " ".join(posted) for i in range(30, 40)), "every missing name is posted")
check(posted[-1] == "AllSet: Get it on CurseForge: search AllSet, game version WoW Forever.", "last line says where to get it")

# 14. Everyone has it
w14 = World([dict(name="A One", cls="MAGE", addon=True), dict(name="B Two", cls="ROGUE", addon=True)])
w14.slash("A One", ""); w14.run(3.5)
check(w14.prints("A One")[-1].endswith("all 2 have AllSet."), "summary when everyone has it")
w14.slash("A One", "post")
check(w14.chat[-1][1] == "AllSet: everyone has AllSet.", "post when everyone has it")

# 15. Unknown message types and garbage are ignored
w15 = World(party()[:2])
for msg in ["X;1;2;3", "", "Q", "A;;", "H;;", "Z"]:
    w15.g("Borin Stonehand").FIRE("CHAT_MSG_ADDON", "AllSet", msg, "PARTY", "Someone")
w15.deliver()
check(len(w15.sent) == 0, "unknown or broken messages are ignored")

# 16. Two players check at the same time
w16 = World(party()[:4])
w16.slash(LEAD, ""); w16.slash("Borin Stonehand", ""); w16.run(3.5)
check(w16.last(LEAD)["installed"] == 3 and w16.last("Borin Stonehand")["installed"] == 3, "parallel checks both complete")

# 17. Solo
w17 = World([dict(name="Solo Person", cls="MAGE", addon=True)])
w17.slash("Solo Person", "")
check(w17.prints("Solo Person")[-1].endswith("You're not in a group.") and len(w17.sent) == 0, "solo: nothing to check")

# 18. Names are never cut short
w18 = World([dict(name="Arin Lightbringer", cls="PALADIN", addon=True),
             dict(name="Bartholomew Thunderstrike-Argent Dawn", cls="WARRIOR", addon=True)])
w18.slash(LEAD, ""); w18.run(3.5)
o = w18.open(LEAD, "Bartholomew Thunderstrike-Argent Dawn")
check(o["name"] == "Bartholomew Thunderstrike-Argent Dawn", "long name shown in full")

# 19. Help
w.slash(LEAD, "help")
check("/allset post" in "".join(w.prints(LEAD)), "help lists commands")

# 20. Required add-ons: the leader picks them from their own add-ons
check(not any(m[:2] in ("R;", "S;") for _, m, _ in w.sent), "no add-on messages while the list is empty")


def addon_party():
    p = party()
    p[0]["addons"] = {"BugSack": "loaded", "BugGrabber": "loaded", "Details": "loaded"}
    p[1]["addons"] = {"BugSack": "loaded", "BugGrabber": "loaded", "Details": "loaded"}
    p[2]["addons"] = {"BugSack": "disabled", "BugGrabber": "loaded"}
    return p


w20 = World(addon_party())
w20.slash(LEAD, "addons")
check(w20.prints(LEAD)[-1].endswith("No required add-ons. Add one: /allset require <name>"), "empty list: " + w20.prints(LEAD)[-1])
w20.slash(LEAD, "require bug")
check(w20.prints(LEAD)[-1].endswith('Several add-ons match "bug": BugSack, BugGrabber. Type more of the name.'),
      "ambiguous name: " + w20.prints(LEAD)[-1])
w20.slash(LEAD, "require nothing like it")
check(w20.prints(LEAD)[-1].endswith('No installed add-on matches "nothing like it".'), "no match")
w20.slash(LEAD, "require allset")
check(w20.prints(LEAD)[-1].endswith("AllSet itself is always checked."), "AllSet itself can't be added")
w20.slash(LEAD, "require bugsack")
w20.slash(LEAD, "require DETAILS")
check(w20.prints(LEAD)[-1].endswith("Required add-ons (2 of 10): BugSack, Details."), "list: " + w20.prints(LEAD)[-1])
w20.slash(LEAD, "require Details")
check(w20.prints(LEAD)[-1].endswith("Details is already required."), "no duplicates")
check(len(w20.sent) == 0, "changing the list before any check sends nothing")
check(list(w20.g(LEAD).AllSetDB.required.values()) == ["BugSack", "Details"], "list is saved")

w20.slash(LEAD, ""); w20.run(3.5)
check(w20.badge(LEAD, "Borin Stonehand") == ("installed", False), "all required add-ons loaded: green")
check(w20.badge(LEAD, "Cira Moonwhisper") == ("notready", True), "a required add-on fails: orange with outline")
check(w20.badge(LEAD, "Dax Ironfoot") == ("missing", True), "no AllSet: still orange")
r = w20.last(LEAD)
check(r["notready"] == ["Cira Moonwhisper"] and r["installed"] == 3, "summary: Cira not ready")
line = w20.prints(LEAD)[-1]
check(line == "|cffffcc00AllSet|r: 3 of 5 have AllSet. Not installed: Dax Ironfoot. "
              "Not ready: Cira Moonwhisper (BugSack: Disabled, Details: Missing). Offline: Eli Dawnshade. " + LINK,
      "summary line with add-ons: " + line)
rs = [m for s, m, ch in w20.sent if m.startswith("R;")]
ss = [m for s, m, ch in w20.sent if m.startswith("S;")]
check(len(rs) == 1 and rs[0].endswith(";BugSack,Details") and ";1/1;" in rs[0], "one list message: %s" % rs)
check(len(ss) == 2 and sorted(m[-2:] for m in ss) == ["LL", "OM"], "two state answers: %s" % ss)
o = w20.open(LEAD, "Cira Moonwhisper")
check(o["verdict"] == "Not ready", "Cira verdict: Not ready")
check((o["k1"], o["k2"]) == ("Location", "Status"), "Location and Status stay in place")
check(o["group"] == "AddOns: BugSack = Disabled; Details = Missing", "AddOns group lists the failing add-ons: " + o["group"])
o = w20.open(LEAD, "Borin Stonehand")
check(o["verdict"] == "Has AllSet" and o["group"] == "", "passing add-ons aren't listed")
o = w20.open(LEAD, "Arin Lightbringer")
check(o["verdict"] == "Has AllSet" and o["group"] == "", "the leader's own add-ons are checked locally")
w20.slash(LEAD, "post")
posted = [m for _, m, _ in w20.chat]
check(posted == ["AllSet: Dax Ironfoot doesn't have AllSet yet. Get it on CurseForge: search AllSet, game version WoW Forever.",
                 "AllSet: Cira Moonwhisper: turn on BugSack in the AddOns menu, install Details."],
      "post tells each player what to do: %s" % posted)
w20.run(121)
check(w20.badge(LEAD, "Cira Moonwhisper")[0] == "notready", "not-ready badge stays like orange does")

# 21. Cira turns BugSack on, installs Details and reloads: her hello brings an automatic re-check
w20.members[2]["addons"] = {"BugSack": "loaded", "BugGrabber": "loaded", "Details": "loaded"}
add_client(w20, "Cira Moonwhisper")
w20.fire("Cira Moonwhisper", "PLAYER_ENTERING_WORLD", False, True)
w20.run(15)
check(w20.badge(LEAD, "Cira Moonwhisper")[0] == "installed", "after her reload Cira is green")
check(w20.prints(LEAD)[-1].endswith("Cira Moonwhisper has AllSet and the required add-ons."), "chat: " + w20.prints(LEAD)[-1])
w20.slash(LEAD, ""); w20.run(3.5)
check(w20.prints(LEAD)[-1] == "|cffffcc00AllSet|r: 3 of 5 have AllSet and the required add-ons. Not installed: Dax Ironfoot. "
      "Offline: Eli Dawnshade. " + LINK, "summary when everyone with AllSet is set up: " + w20.prints(LEAD)[-1])

# 22. A player on an older AllSet doesn't answer the list: unknown, not ready
w22 = World(addon_party()[:3])
borin = w22.clients["Borin Stonehand"]
borin.execute("ORIG = PR.OnAddonMessage; PR.OnAddonMessage = function(t, c) if t:sub(1, 2) == 'R;' then return end; return ORIG(t, c) end")
w22.slash(LEAD, "require BugSack"); w22.slash(LEAD, ""); w22.run(3.5)
check(w22.badge(LEAD, "Borin Stonehand")[0] == "notready", "older AllSet: not ready")
o = w22.open(LEAD, "Borin Stonehand")
check(o["group"] == "AddOns: Required add-ons = Unknown, older AllSet", "older AllSet overlay: " + o["group"])
w22.slash(LEAD, "post")
check(w22.chat[-2][1] == "AllSet: Borin Stonehand: update AllSet.", "older AllSet post: " + w22.chat[-2][1])
check(w22.chat[-1][1] == "AllSet: Cira Moonwhisper: turn on BugSack in the AddOns menu.", "Cira post: " + w22.chat[-1][1])

# 23. Every state the AddOns menu knows
w23 = World([dict(name="Arin Lightbringer", cls="PALADIN", addon=True,
                  addons={"Aa": "loaded", "Bb": "loaded", "Cc": "loaded", "Dd": "loaded", "Ee": "loaded", "Ff": "loaded"}),
             dict(name="Borin Stonehand", cls="WARRIOR", addon=True,
                  addons={"Aa": "ondemand", "Bb": "outdated", "Cc": "dep_missing", "Dd": "dep_disabled", "Ee": "corrupt"})])
for n in ("Aa", "Bb", "Cc", "Dd", "Ee", "Ff"):
    w23.slash(LEAD, "require " + n)
w23.slash(LEAD, ""); w23.run(3.5)
o = w23.open(LEAD, "Borin Stonehand")
check(o["group"] == "AddOns: Bb = Out of date; Cc = Dependency missing; Dd = Dependency disabled; Ee = Can't load; Ff = Missing",
      "labels in the game's words; load-on-demand passes: " + o["group"])
w23.slash(LEAD, "post")
check(w23.chat[-1][1] == "AllSet: Borin Stonehand: update Bb, install the add-ons Cc needs, "
      "turn on the add-ons Dd needs in the AddOns menu, reinstall Ee, install Ff.", "post: " + w23.chat[-1][1])

# 24. Ten long folder names in a raid of 40: the list goes in several messages, nothing cut short
names = ["Some-Really-Long-AddOn-Folder-Name-Number-%02d" % i for i in range(10)]
raid24 = [dict(name="Raider %02d Longlastname" % i, cls=classes[i % 9], addon=True,
               addons={n: ("loaded" if (i % 3 or j % 2) else "disabled") for j, n in enumerate(names)}) for i in range(40)]
for n in names:
    raid24[0]["addons"][n] = "loaded"
w24 = World(raid24, raid=True)
L24 = "Raider 00 Longlastname"
for n in names:
    w24.slash(L24, "require " + n[-8:])
w24.slash(L24, "require something")
check(w24.prints(L24)[-1].endswith("The list already has 10 add-ons. Remove one first: /allset unrequire <name>"), "at most 10: " + w24.prints(L24)[-1])
w24.slash(L24, ""); w24.run(3.5)
rs = [m for s, m, ch in w24.sent if m.startswith("R;")]
check(len(rs) >= 2 and all(len(m) <= 255 for m in rs), "list split over %d messages" % len(rs))
check(len([1 for s, m, ch in w24.sent if m.startswith("S;")]) == 39, "39 state answers")
nr = w24.last(L24)["notready"]
check(nr == ["Raider %02d Longlastname" % i for i in range(3, 40, 3)], "raid: every third player not ready (%d)" % len(nr))
o = w24.open(L24, "Raider 03 Longlastname")
check(o["group"].count("= Disabled") == 5 and names[0] in o["group"], "every failing add-on listed in full")
w24.slash(L24, "post")
check(all(len(m) <= 255 for _, m, _ in w24.chat), "post lines at most 255")
check(all(n in " ".join(m for _, m, _ in w24.chat) for n in names[0::2]), "every failing add-on posted")

# 25. Removing add-ons; an empty list behaves like version 1
w20.slash(LEAD, "unrequire xyz")
check(w20.prints(LEAD)[-1].endswith('No required add-on matches "xyz".'), "unrequire: no match")
before = len([1 for _, m, _ in w20.sent if m.startswith("Q;")])
w20.slash(LEAD, "unrequire bugsack")
check(any(l.endswith("Required add-ons (1 of 10): Details.") for l in w20.prints(LEAD)[-3:]), "unrequire removes it")
w20.run(3.5)
check(len([1 for _, m, _ in w20.sent if m.startswith("Q;")]) == before + 1, "changing the list after a check checks again")
check(w20.sent[-1][1].startswith("S;") and w20.sent[-1][1].endswith(";L"), "the new check asks only for Details")
w20.slash(LEAD, "unrequire details"); w20.run(3.5)
sent_before = len(w20.sent)
w20.slash(LEAD, ""); w20.run(3.5)
check(not any(m[:2] in ("R;", "S;") for _, m, _ in w20.sent[sent_before:]), "empty list: no add-on messages")
check(w20.prints(LEAD)[-1].startswith("|cffffcc00AllSet|r: 3 of 5 have AllSet. Not installed"), "empty list: version 1 line")

# 26. Not ready, then offline
w26 = World(addon_party()[:3])
w26.slash(LEAD, "require BugSack"); w26.slash(LEAD, ""); w26.run(3.5)
w26.members[2]["online"] = False
del w26.clients["Cira Moonwhisper"]
w26.sync_roster(frames=False)
w26.fire(LEAD, "UNIT_CONNECTION", "party2", False)
w26.run(60)
o = w26.open(LEAD, "Cira Moonwhisper")
check(o["verdict"] == "Not ready before going offline" and o["v2"] == "Offline for 1 min"
      and o["group"] == "AddOns: BugSack = Disabled", "offline overlay keeps the last add-on result")

# 27. Broken list messages are ignored
w27 = World(addon_party()[:2])
for msg in ["R;1;1;0/1;Player-1-00000001;X", "R;1;1;2/1;Player-1-00000001;X", "R;1;1;x;Player-1-00000001;X",
            "R;1;1;1/1;;X", "R;1;1;1/1;Player-1-00000001", "S;;;", "S;1;1;Player-1-00000001;LL"]:
    w27.g("Borin Stonehand").FIRE("CHAT_MSG_ADDON", "AllSet", msg, "PARTY", "Someone")
w27.deliver()
check(len(w27.sent) == 0, "broken add-on messages are ignored")

fails = [n for ok, n in results if not ok and n]
for ok, n in results:
    if n:
        print(("PASS " if ok else "FAIL ") + n)
print("%d passed, %d failed" % (len([1 for ok, n in results if ok and n]), len(fails)))
sys.exit(1 if fails else 0)
