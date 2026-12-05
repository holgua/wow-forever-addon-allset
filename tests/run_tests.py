"""End-to-end tests for AllSet: each simulated player runs its own copy of the add-on.

Run:  pip install lupa  &&  python tests/run_tests.py
Prints only the failed checks and the summary line; -v (--verbose) prints every check.
"""
import heapq
import importlib.util
import os
import random
import re
import sys
from lupa import lua51

HERE = os.path.dirname(os.path.abspath(__file__))
VERBOSE = any(a in ("-v", "--verbose") for a in sys.argv[1:])
ARGS = [a for a in sys.argv[1:] if a not in ("-v", "--verbose")]
REPO = os.path.dirname(HERE)
# The add-on the simulated players load: the repository, or a folder given on the command line, such as the packaged
# .release/AllSet the Release workflow tests before it uploads (docs, scripts and the changelog are read from REPO)
ADDON_DIR = ARGS[0] if ARGS else REPO
MOCK = open(os.path.join(HERE, "mock.lua")).read()
results = []
ALL_SENT = []   # every add-on message sent in every scenario: checked against Messages.lua at the end


def check(cond, name, detail=None):
    """One check. name says what must hold and stays the same from run to run; detail (printed under a failed check
    only) says what was found, so values go there, not into the name."""
    if detail is not None and not isinstance(detail, str):
        detail = repr(lua_plain(detail))
    results.append((bool(cond), name, detail))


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
# <sender> and the ids are the last 8 characters of a GUID. Fingerprints are key=fp, comma-separated; an inline value
# travels in place of its fingerprint, unknown values as ? (unknown), ?a (api), ?s (secret), ?l (locale).
# ---------------------------------------------------------------------------
PROTOCOL = "3"
KEYS = {"a": "addons", "t": "unspentTalentPoints", "s": "space", "e": "equipment", "r": "reagents", "f": "food",
        "p": "petFood", "b": "bagList", "c": "bagContents", "l": "foodList", "w": "pawn", "n": "trainer", "x": "spells",
        "k": "weaponSkills", "g": "talents"}
KEY_OF = {v: k for k, v in KEYS.items()}
WIRE_FIELDS = {"Q": ("protocol", "id", "checkId", "ids", "fingerprints"),
               "H": ("protocol", "id", "checkId", "version", "fingerprints"),
               "F": ("protocol", "id", "fingerprints"),
               "K": ("protocol", "id", "item", "ids"),
               "I": ("protocol", "id", "item", "fp", "part", "value")}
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
        lua = lua51.LuaRuntime()
        g = lua.globals()
        g.ADDON_DIR = ADDON_DIR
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
        installed = [dict(folder="AllSet", title="AllSet", state="loaded")]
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
        g.SPELLBOOK_MISSING = m.get("no_spellbook", False)
        if "book" in m:                     # the spellbook by name: [(name, rank)] or [(name, rank, future)]
            g.BOOK = lua.table_from([lua.table_from(list(b)) for b in m["book"]])
        if "trainer" in m:                  # the trainer window this player opens (TRAINER_SHOW)
            g.TRAINER = trainer_table(lua, m["trainer"])
        g.AMMO_SLOT_MISSING = m.get("no_ammo_slot", False)
        if "talent_tabs" in m:              # the talent trees: [(groupID, name, icon)]
            g.TALENT_TABS = lua.table_from([lua.table_from({"id": t[0], "name": t[1], "icon": t[2]}) for t in m["talent_tabs"]])
        if "talent_nodes" in m:             # [(tab, tier, col, max, rank, spell, [index the arrow points to])]
            g.TALENT_NODES = lua.table_from([lua.table_from({"tab": n[0], "tier": n[1], "col": n[2], "max": n[3],
                                                             "rank": n[4], "spell": n[5],
                                                             "to": lua.table_from(list(n[6]) if len(n) > 6 else [])})
                                             for n in m["talent_nodes"]])
        g.TALENT_TREES_MISSING = m.get("no_talent_trees", False)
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
        if m.get("character_button"):       # the character sheet button is off by default
            settings["characterButton"] = True
        db = {"format": 1, "settings": lua.table_from(settings)}
        if m.get("saved_window"):           # the window state an earlier session left (a reload): debugTab, debugPos
            db["window"] = lua.table_from(m["saved_window"])
        g.AllSetDB = lua.table_from(db)
        if m.get("record"):                 # the visual tests: every anchor kept, frames placed on screen
            lua.execute(open(os.path.join(HERE, "visual.lua")).read())
        lua.execute(MOCK)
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
        """What the viewer's AllSet holds about the member's state, with the rules on top (PR.Look): None before the
        first check"""
        g = self.g(viewer)
        g.NOW = self.now
        g.TICK()
        return g.LOOK_OF(self.guid(member))

    def open(self, viewer, member):
        """Open the member's details panel, then their debug panel: the debug panel as drawn"""
        g = self.g(viewer)
        g.NOW = self.now
        g.TICK()
        g.PR.ShowDetailsPanel(self.guid(member))
        g.PR.ShowDebugPanel(self.guid(member))
        return self.panel(viewer)

    def panel(self, viewer):
        """The open panel as drawn: {name, groups (one string per category), rows ("Category/Key" -> value), colors}"""
        g = self.g(viewer)
        g.NOW = self.now
        g.PR.RefreshDebugPanel()
        d = g.DEBUG_PANEL()
        if d is None:
            return None
        return {"title": d.title, "name": d.name, "groups": list(d.groups.values()), "rows": dict(d.rows.items()),
                "colors": dict(d.colors.items()), "bars": dict(d.bars.items()), "textColors": dict(d.textColors.items())}

    def cache(self, viewer):
        """The debug panel's Cache tab as one line, like the Cache category it replaced: "Cache: " and the Summary's
        rows, then [Unknown values] and its rows, then the Reads and writes subcategories. Shows the tab and then
        the Player tab again."""
        g = self.g(viewer)
        assert g.DEBUG_TAB("Cache"), "the debug panel has a Cache tab"
        d = self.panel(viewer)
        g.DEBUG_TAB("Player")
        by = {x.split(":")[0]: x.split(": ", 1)[1] if ": " in x else x for x in d["groups"]}
        return "Cache: %s; [Unknown values]; %s; %s" % (by["Summary"], by["Unknown values"], by["Reads and writes"])

    def tab(self, viewer, name):
        """The debug panel's tab named, as drawn (like panel()); the tab stays shown"""
        assert self.g(viewer).DEBUG_TAB(name), "the debug panel has a %s tab" % name
        return self.panel(viewer)

    def details(self, viewer):
        """The open details panel as drawn, like panel()"""
        g = self.g(viewer)
        g.NOW = self.now
        g.PR.RefreshDetailsPanel()
        d = g.DEBUG_PANEL("AllSetDetailsPanel")
        if d is None:
            return None
        bars = {k: (v.value, v.max, (v.r, v.g, v.b)) for k, v in d.bars.items()}
        tails = {k: v.tail for k, v in d.bars.items() if v.tail is not None}     # p.Bar's striped tail
        icons = {k: v.split("\\")[-1] for k, v in d.icons.items()}
        tcolors = {k: tuple(v.values()) for k, v in d.textColors.items()}
        segs = {k: [(s.r, s.g, s.b) for s in v.values()] for k, v in d.segs.items()}
        f = g.AllSetDetailsPanel
        doll = {}
        if d.doll:
            for c in d.doll.values():
                doll[c.slot] = {"x": c.x, "y": c.y, "icon": c.icon, "text": c.text, "dimmed": bool(c.dimmed),
                              "border": tuple(round(x, 2) for x in c.border.values()) if c.border else None,
                              "frame": [tuple(x.values()) for x in c.frame.values()],
                              "textColor": tuple(round(x, 2) for x in c.textColor.values()) if c.textColor else None,
                              "dashed": bool(c.dashed),
                              "bar": round(c.bar, 2) if c.bar is not False else None,
                              "barColor": tuple(round(x, 2) for x in c.barColor.values()) if c.barColor else None,
                              "barAt": list(c.barAt.values()) if c.barAt else None,
                              "dark": [list(x.values()) if hasattr(x, "values") else x for x in c.dark.values()] if c.dark else None,
                              "fillW": c.fillW}
        return {"title": d.title, "name": d.name, "groups": list(d.groups.values()), "rows": dict(d.rows.items()),
                "bars": bars, "tails": tails, "icons": icons, "textColors": tcolors, "segs": segs,
                "doll": doll, "sub1": f.sub1.text, "sub2": f.sub2.text, "titleColor": (f.title.r, f.title.g, f.title.b)}

    def hover(self, viewer, row, index):
        """GameTooltip's lines and colours with the mouse on the details panel's row block (1, 2, ...) or key (0)"""
        t = self.g(viewer).DEBUG_HOVER(row, index, "AllSetDetailsPanel")
        if t is None:
            return None
        return list(t.lines.values()), [tuple(round(x, 2) for x in c.values()) for c in t.colors.values()]

    def prints(self, name):
        return list(self.g(name).PRINTS.values())

    def member(self, key):
        return next(m for m in self.members if key_of(m) == key)

    def _member_index(self):
        """{member key: index in members}, built once per message instead of once per receiver"""
        return {key_of(m): i for i, m in enumerate(self.members)}

    def _reaches(self, sender, receiver, ch, target, idx=None):
        """Whether a message on this channel reaches this receiver, as the game routes it"""
        if receiver == sender:
            return ch != "WHISPER"                # the game echoes group messages to their sender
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

    def slash(self, name, msg):
        g = self.g(name)
        g.NOW = self.now
        g.SlashCmdList.ALLSET(msg)
        self.deliver()

    def post(self, name):
        """A click on [Post to group] in the chat line (there is no /allset post since 4 Dec 2026)"""
        g = self.g(name)
        g.NOW = self.now
        g.PR.Post()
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
        last = self.g(name).PR.last
        if last is None:
            return None
        return {"installed": last.installed, "total": last.total,
                "missing": list(last.missing.values()), "offline": list(last.offline.values()),
                "notready": [x.name for x in last.notready.values()]}



LINK = "|Haddon:AllSet:post|h|cff71d5ff[Post to group]|r|h"


def routine(m):
    """The heartbeat (a hello every 60 s) and a query asked again of players whose answer didn't arrive"""
    return is_hello(m) or is_query(m, everyone=False)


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


def party():
    return [dict(name="Arin Lightbringer", cls="PALADIN", addon=True, role="TANK", level=21, map="Westfall"),
            dict(name="Borin Stonehand", cls="WARRIOR", addon=True, role="DAMAGER", level=20, map="Westfall", near=True),
            dict(name="Cira Moonwhisper", cls="DRUID", addon=True, role="HEALER", level=19, map="Stormwind City"),
            dict(name="Dax Ironfoot", cls="HUNTER", addon=False, role="DAMAGER", level=18, map="Westfall", near=True, afk=True),
            dict(name="Eli Dawnshade", cls="PRIEST", addon=True, online=False, role="HEALER", level=20)]


LEAD = "Arin Lightbringer"

# 1. Party of 5: 3 with AllSet, 1 without, 1 offline
w = World(party())
check(w.look(LEAD, "Borin Stonehand") is None, "no state before the first check")
w.g(LEAD).SlashCmdList.ALLSET("")          # query sent, answers not delivered yet
check(w.look(LEAD, "Borin Stonehand") == "checking", "checking while waiting")
check(w.look(LEAD, "Arin Lightbringer") == "installed", "you have AllSet straight away")
check(w.look(LEAD, "Eli Dawnshade") == "offline", "offline player is offline straight away")
w.deliver()
w.run(3.5)
check(w.look(LEAD, "Borin Stonehand") == "installed", "Borin: has AllSet")
check(w.look(LEAD, "Cira Moonwhisper") == "installed", "Cira: has AllSet")
check(w.look(LEAD, "Dax Ironfoot") == "missing", "Dax: no AllSet")
check(w.look(LEAD, "Eli Dawnshade") == "offline", "Eli: offline")
r = w.last(LEAD)
check(r["installed"] == 3 and r["total"] == 5, "summary counts 3 of 5")
line = w.prints(LEAD)[-1]
check(line == "|cffffcc00AllSet|r: 3 of 5 have AllSet. Not installed: Dax Ironfoot. Offline: Eli Dawnshade. " + LINK,
      "private summary line: " + line)
q = [m for s, m, ch in w.sent if is_query(m)]
a = [m for s, m, ch in w.sent if is_answer(m)]
check(len(q) == 1 and len(a) == 2, "one query, two answers (%d/%d)" % (len(q), len(a)))
check(all(ch == "PARTY" for _, m, ch in w.sent if not is_kind(m, "I")), "messages go to PARTY")
check(all(ch == "PARTY" for _, m, ch in w.sent if is_kind(m, "I")), "rows go to the whole group")
check(len(w.prints("Borin Stonehand")) == 0 and w.look("Borin Stonehand", "Dax Ironfoot") == "missing",
      "members who didn't type /allset take part in the check: their state, no chat lines")
check(not any(is_query(m) for s_, m, _ in w.sent if s_ != LEAD), "they send no query of their own")
check(w.g(LEAD).REGISTERED == "AllSet", "prefix registered")

# 1b. Checks come by themselves: a player joins, every AllSet in the group knows their state, with one query for all
def full_queries(w):
    return [s_ for s_, m, _ in w.sent if is_query(m, everyone=True)]


wa = World(party()[:3])
check(wa.look("Borin Stonehand", "Cira Moonwhisper") is None, "auto: no state before anything happens in the group")
wa.members.append(dict(name="Hal Greaves", cls="WARRIOR", addon=False, online=True, guid="Player-1-00000097"))
wa.sync_roster()
for n_ in list(wa.clients):
    wa.fire(n_, "GROUP_ROSTER_UPDATE")
wa.run(5)
check(all(wa.look(n_, "Hal Greaves") == "missing" for n_ in wa.clients)
      and wa.look("Borin Stonehand", "Cira Moonwhisper") == "installed"
      and wa.look("Cira Moonwhisper", LEAD) == "installed",
      "auto: a join gives every player in the group the state, nobody typed /allset")
check(full_queries(wa) == [LEAD], "auto: the leader's query, shared by everyone: %r" % full_queries(wa))
check(all(len(wa.prints(n_)) == 0 for n_ in wa.clients), "auto: no chat lines for players who didn't type /allset")
check(all(wa.g(n_).PR.RowStatus(wa.guid("Borin Stonehand"), "addons") == "here" for n_ in wa.clients if n_ != "Borin Stonehand"),
      "auto: everyone holds the rows")
# A leader without AllSet: one of the others checks, a little later
pb = party()[:3]
pb[0]["addon"] = False
wb = World(pb)
wb.members.append(dict(name="Hal Greaves", cls="WARRIOR", addon=False, online=True, guid="Player-1-00000097"))
wb.sync_roster()
for n_ in list(wb.clients):
    wb.fire(n_, "GROUP_ROSTER_UPDATE")
wb.run(5)
check(wb.look("Borin Stonehand", "Hal Greaves") is None, "auto: without the leader's AllSet, the others wait for it")
wb.run(15)
check(wb.look("Borin Stonehand", "Hal Greaves") == "missing" and wb.look("Cira Moonwhisper", LEAD) == "missing"
      and wb.look("Cira Moonwhisper", "Borin Stonehand") == "installed",
      "auto: then one of them checks and both know the state")
check(len(full_queries(wb)) == 1, "auto: one query for both: %r" % full_queries(wb))
# Your own reload or login in a group: your check comes by itself; a loading screen between zones isn't one
wc = World(party()[:3])
wc.fire("Borin Stonehand", "PLAYER_ENTERING_WORLD", False, False); wc.run(10)
check(wc.look("Borin Stonehand", "Cira Moonwhisper") is None and full_queries(wc) == [],
      "auto: a loading screen between zones checks nothing")
wc.fire("Borin Stonehand", "PLAYER_ENTERING_WORLD", False, True); wc.run(8)
check(wc.look("Borin Stonehand", "Cira Moonwhisper") == "installed" and wc.look("Borin Stonehand", LEAD) == "installed"
      and wc.look(LEAD, "Borin Stonehand") == "installed",
      "auto: after a reload, that player knows the group's state within a few seconds, and everyone else theirs too")
check(full_queries(wc) == ["Borin Stonehand"], "auto: one query, from the player who reloaded: %r" % full_queries(wc))
# /allset takes over from a check this client only takes part in: its own query, and the chat lines are its own
wt = World(party()[:3])
wt.slash(LEAD, ""); wt.run(0.5)
check(wt.clients["Borin Stonehand"].eval("PR.check ~= nil and PR.check.shared and not PR.check.done")
      and full_queries(wt) == [LEAD], "takeover: setup, Borin takes part in the leader's check")
wt.slash("Borin Stonehand", ""); wt.run(4)
check(full_queries(wt) == [LEAD, "Borin Stonehand"] and wt.clients["Borin Stonehand"].eval("not PR.check.shared"),
      "takeover: /allset during a check taken part in sends a query of its own: %r" % full_queries(wt))
check(len(wt.prints("Borin Stonehand")) > 0 and wt.prints("Borin Stonehand")[-1].startswith("|cffffcc00AllSet|r: ")
      and wt.look("Borin Stonehand", "Cira Moonwhisper") == "installed",
      "takeover: ... and Borin gets the chat line: %r" % wt.prints("Borin Stonehand"))

# 2. A player's panel
def V(o, path):
    """A row's value without its source and age: "Online · local, 0 s ago" -> "Online" """
    v = o["rows"].get(path)
    return None if v is None else re.sub(r" · (local|network), [^;]*$", "", v)


def G(o, name):
    """A category as drawn, without sources and ages: "AddOns: Loaded add-ons = 2 of 3; AllSet = Loaded (L); ..." """
    for x in o["groups"]:
        if x == name or x.startswith(name + ":") or x.startswith(name + " (closed)"):
            return re.sub(r" · (local|network), [^;]*", "", x)
    return None


o = w.open(LEAD, "Borin Stonehand")
check(o and o["name"] == "Borin Stonehand" and (V(o, "Player/Role"), V(o, "Player/Level"), V(o, "Player/Class"))
      == ("Damage", "20", "Warrior"), "panel: name, role, level, class (only the game's own word)")
check(V(o, "AllSet/Version") == "1", "Borin: has AllSet, its version")
check(V(o, "Player/Location") == "Westfall", "Borin: location")
check(not any(k in o["rows"] for k in ("AllSet/State", "AllSet/Last check", "AllSet/Answer", "AllSet/Badge shown since",
                                       "AllSet/Offline since", "AllSet/Waiting for a changed row", "AllSet/Protocol",
                                       "Player/Name for whispers", "Player/GUID", "Player/Unit", "Player/Within 40 yd",
                                       "Player/Status")),
      "panel: none of the rows Holger dropped on 3 Dec 2026")
o = w.open(LEAD, "Cira Moonwhisper")
check(V(o, "Player/Location") == "Stormwind City", "Cira: Stormwind City")
o = w.open(LEAD, "Dax Ironfoot")
check(V(o, "AllSet/Version") == "Not installed", "Dax: AllSet not installed")
o = w.open(LEAD, "Eli Dawnshade")
check(V(o, "AllSet/Version") == "Unknown" and V(o, "Player/Location") == "Unknown",
      "Eli: offline before any check, duration unknown: %r" % o["rows"])
o = w.open(LEAD, "Arin Lightbringer")
check(V(o, "Player/Role") == "Tank" and V(o, "Player/Location") == "Westfall", "your own panel")
check(not any(k.startswith("Rules") for k in o["rows"]) and "AllSet/Shown as" not in o["rows"],
      "the panel shows plain state: no rules, no verdict")

# 3. Live panel: Dax comes back from AFK while it's open
w.open(LEAD, "Dax Ironfoot")
w.members[3]["afk"] = False
w.sync_roster(frames=False)
w.panel(LEAD)
check(w.g(LEAD).PR.Get(w.guid("Dax Ironfoot"), "game.status") == "online", "the cache updates without a new check, while the panel is open")

# 4. Post to group
w.post(LEAD)
check(len(w.chat) == 1 and w.chat[0][2] == "PARTY", "post goes to party chat")
check(w.chat[0][1] == "AllSet: Dax Ironfoot doesn't have AllSet yet. Get it on CurseForge: search AllSet, game version WoW Forever.",
      "post line: " + w.chat[0][1])
w.g(LEAD).CLICK_LINK("addon:AllSet:post"); w.deliver()
check(len(w.chat) == 2, "clicking [Post to group] in your chat posts too")

# 5. Nothing fades: every state stays
w.run(121)
check(w.look(LEAD, "Borin Stonehand") == "installed" and w.look(LEAD, "Eli Dawnshade") == "offline",
      "has AllSet and offline stay after 2 min")
check(w.look(LEAD, "Dax Ironfoot") == "missing", "no AllSet stays")
w.run(3600)
check(w.look(LEAD, "Borin Stonehand") == "installed", "and an hour later")

# 6. Dax installs AllSet and logs back in: his hello turns him green, no check needed
w.members[3]["addon"] = True
add_client(w, "Dax Ironfoot")
w.fire("Dax Ironfoot", "PLAYER_ENTERING_WORLD", True, False)
w.run(4)
check(w.look(LEAD, "Dax Ironfoot") == "installed", "hello: Dax has AllSet")
check(w.prints(LEAD)[-1].endswith("Dax Ironfoot now has AllSet."), "chat: Dax now has AllSet")

# 7. Eli comes online: automatic re-check, one line in chat
w.members[4]["online"] = True
w.members[4]["map"] = "Westfall"
add_client(w, "Eli Dawnshade")
w.fire(LEAD, "UNIT_CONNECTION", "party4", True)
w.run(15)
check(w.look(LEAD, "Eli Dawnshade") == "installed", "Eli online: has AllSet after the automatic check")
check(w.prints(LEAD)[-1].endswith("Eli Dawnshade has AllSet."), "chat: one line about Eli: " + w.prints(LEAD)[-1])

# 8. Borin goes offline: status shows for how long, verdict says what we knew
w.members[1]["online"] = False
del w.clients["Borin Stonehand"]
w.sync_roster(frames=False)
w.fire(LEAD, "UNIT_CONNECTION", "party1", False)
w.run(5 * 60)
w.slash(LEAD, ""); w.run(3.5)
o = w.open(LEAD, "Borin Stonehand")
check(V(o, "Player/Location") == "Unknown" and V(o, "AllSet/Version") == "1", "offline panel: what we knew stays: %r" % o["rows"])

# 9. Someone without AllSet joins: automatic check, no AllSet, one line with the post link
w9 = World(party()[:3])
w9.slash(LEAD, ""); w9.run(3.5)
w9.members.append(dict(name="Gus Mudfoot", cls="SHAMAN", addon=False, online=True, guid="Player-1-00000098", map="Westfall"))
w9.sync_roster()
w9.fire(LEAD, "GROUP_ROSTER_UPDATE")
w9.run(15)
check(w9.look(LEAD, "Gus Mudfoot") == "missing", "joiner without AllSet: no AllSet")
check(w9.prints(LEAD)[-1].endswith("Gus Mudfoot doesn't have AllSet. " + LINK), "chat line for the joiner")
q9 = [m for s, m, ch in w9.sent if is_query(m) and s == LEAD]
check(len(q9) == 2, "exactly one automatic re-check (%d queries)" % len(q9))
check(not any(is_query(m) for s, m, ch in w9.sent if s != LEAD), "players who never ran a check don't re-check")

# 10. /allset hide is no command
w.slash(LEAD, "hide")
check(w.prints(LEAD)[-1].endswith('No command "hide". The commands: /allset help'), "/allset hide: no command, one line about it")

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
before = len([1 for s, m, _ in w12.sent if is_query(m)])
w12.g(LEAD).COMBAT = False
w12.fire(LEAD, "PLAYER_REGEN_ENABLED"); w12.run(4)
after = len([1 for s, m, _ in w12.sent if is_query(m)])
check(before == 1 and after == 2, "auto check waits for combat to end (%d -> %d)" % (before, after))

# 12b. A join during a fight that everyone is in: after it, one query to the whole group, not one per AllSet
w12b = World(party()[:4])
w12b.slash(LEAD, ""); w12b.run(30)
for n in w12b.clients:
    w12b.g(n).COMBAT = True; w12b.fire(n, "PLAYER_REGEN_DISABLED")
w12b.members.append(dict(name="Hal Greaves", cls="WARRIOR", addon=False, online=True, guid="Player-1-00000097"))
w12b.sync_roster()
for n in list(w12b.clients):
    w12b.fire(n, "GROUP_ROSTER_UPDATE")
w12b.run(30)
before = len([1 for s, m, _ in w12b.sent if is_query(m, True)])
for n in list(w12b.clients):                     # they leave combat one after the other, 1 s apart
    w12b.g(n).COMBAT = False; w12b.fire(n, "PLAYER_REGEN_ENABLED"); w12b.run(1)
w12b.run(40)
full = [s for s, m, _ in w12b.sent if is_query(m, True)][before:]
check(full == [LEAD], "after a fight: one query to the whole group, the leader's (%r)" % full)
check(all(w12b.look(n, "Hal Greaves") == "missing" for n in w12b.clients),
      "after a fight: every AllSet shows the joiner without AllSet: %r"
      % {n: w12b.look(n, "Hal Greaves") for n in w12b.clients})

# 12c. A check of silent players refused in a fight stays theirs: no query to the whole group after it
w12c = World(party()[:4])
w12c.slash(LEAD, ""); w12c.run(30)
before = len([1 for s, m, _ in w12c.sent if is_query(m, True)])
w12c.g(LEAD).COMBAT = True
w12c.g(LEAD).PR.StartCheck(True, w12c.clients[LEAD].eval('{ ["%s"] = true }' % w12c.members[1]["guid"]))
w12c.g(LEAD).COMBAT = False; w12c.fire(LEAD, "PLAYER_REGEN_ENABLED"); w12c.run(30)
after = len([1 for s, m, _ in w12c.sent if is_query(m, True)])
check(after == before, "a silence check refused in a fight doesn't come back as a check of the whole group (%d -> %d)"
      % (before, after))

# 12d. Restricted content: while the game refuses add-on messages, no automatic check turns AllSets orange; the
# check comes once messages go through again for 150 s
w12d = World(party()[:4])
w12d.slash(LEAD, ""); w12d.run(30)
for n in w12d.clients:
    w12d.g(n).LOCKDOWN = True; w12d.fire(n, "GROUP_JOINED")
w12d.run(5)
check(all(w12d.g(n).PR.lockdownAt for n in w12d.clients), "lockdown: every client saw a refusal")
before = len([1 for s, m, _ in w12d.sent if is_query(m, True)])
w12d.members.append(dict(name="Hal Greaves", cls="WARRIOR", addon=False, online=True, guid="Player-1-00000097"))
w12d.sync_roster()
for n in list(w12d.clients):
    w12d.fire(n, "GROUP_ROSTER_UPDATE")
w12d.run(60)
check(len([1 for s, m, _ in w12d.sent if is_query(m, True)]) == before and
      w12d.look(LEAD, "Borin Stonehand") == "installed" and w12d.look(LEAD, "Hal Greaves") == "checking",
      "lockdown: no automatic check, Borin stays green, the joiner checking: %s, %s"
      % (w12d.look(LEAD, "Borin Stonehand"), w12d.look(LEAD, "Hal Greaves")))
for n in w12d.clients:
    w12d.g(n).LOCKDOWN = False
w12d.run(200)
full = [s for s, m, _ in w12d.sent if is_query(m, True)][before:]
check(full == [LEAD] and w12d.look(LEAD, "Hal Greaves") == "missing" and
      w12d.look(LEAD, "Borin Stonehand") == "installed",
      "lockdown over: one automatic check, the joiner orange, Borin green (%r)" % full)

# 12e. Unit: PR.Later runs work once per key however often it is asked for, and the session's phases come in order
wl = World(party()[:2])
gl = wl.g(LEAD)
wl.clients[LEAD].execute("LATER_RUNS = 0")
inc = wl.clients[LEAD].eval("function() LATER_RUNS = LATER_RUNS + 1 end")
first, second = gl.PR.Later("test", 2, inc), gl.PR.Later("test", 2, inc)
check(first is True and second is False and gl.PR.timers["test"] == wl.now + 2,
      "Later: the first call schedules, the second finds it waiting, the timers table says when it runs")
gl.PR.Later("other", 1, inc)
wl.run(1.5)
check(gl.LATER_RUNS == 1 and gl.PR.timers["other"] is None and gl.PR.timers["test"] is not None,
      "Later: each key on its own")
wl.run(1)
check(gl.LATER_RUNS == 2 and gl.PR.timers["test"] is None and gl.PR.Later("test", 0, inc) is True,
      "Later: after it ran, the key can be scheduled again")
check(gl.PR.phase == "loggedIn" and gl.PR.Reached("loaded") and not gl.PR.Reached("announced"),
      "phase: after the login, before the first hello: %s" % gl.PR.phase)
wl.fire(LEAD, "PLAYER_ENTERING_WORLD", True, False); wl.run(4)
check(gl.PR.phase == "announced" and gl.PR.Reached("loggedIn"), "phase: announced after the first hello: %s" % gl.PR.phase)

# 13. Raid of 40 with 10 long-named players missing: names over several lines, nothing cut
classes = ["WARRIOR", "MAGE", "PRIEST", "ROGUE", "DRUID", "HUNTER", "WARLOCK", "PALADIN", "SHAMAN"]
raid = [dict(name="Raider %02d Longlastname" % i, cls=classes[i % 9], addon=(i < 30)) for i in range(40)]
w13 = World(raid, raid=True)
w13.slash("Raider 00 Longlastname", ""); w13.run(3.5)
r13 = w13.last("Raider 00 Longlastname")
check(r13["installed"] == 30 and r13["total"] == 40, "raid: 30 of 40")
check(all(ch == "RAID" for _, m, ch in w13.sent if not is_kind(m, "I")), "raid messages go to RAID")
w13.post("Raider 00 Longlastname")
posted = [m for _, m, _ in w13.chat]
check(len(posted) >= 2 and all(len(m) <= 255 for m in posted), "long post split into lines of at most 255 (%d lines)" % len(posted))
check(all(("Raider %02d Longlastname" % i) in " ".join(posted) for i in range(30, 40)), "every missing name is posted")
check(posted[-1] == "AllSet: Get it on CurseForge: search AllSet, game version WoW Forever.", "last line says where to get it")

# 14. Everyone has it
w14 = World([dict(name="A One", cls="MAGE", addon=True), dict(name="B Two", cls="ROGUE", addon=True)])
w14.slash("A One", ""); w14.run(3.5)
check(w14.prints("A One")[-1].endswith("all 2 have AllSet."), "summary when everyone has it")
w14.post("A One")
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
check(w17.prints("Solo Person")[-1].endswith("You're not in a group. To see your own details: click the AllSet minimap button.")
      and len(w17.sent) == 0, "solo: nothing to check, the minimap button named")

# 18. Names are never cut short
w18 = World([dict(name="Arin Lightbringer", cls="PALADIN", addon=True),
             dict(name="Bartholomew Thunderstrike-Argent Dawn", cls="WARRIOR", addon=True)])
w18.slash(LEAD, ""); w18.run(3.5)
o = w18.open(LEAD, "Bartholomew Thunderstrike-Argent Dawn")
check(o["name"] == "Bartholomew Thunderstrike-Argent Dawn", "long name shown in full")

# 19. Help: the commands left after the settings went (Holger, 4 Dec 2026; a config UI comes later)
n19 = len(w.prints(LEAD))
w.slash(LEAD, "help")
check(w.prints(LEAD)[n19:] == ["|cffffcc00AllSet|r: commands",
                               "/allset  |cffc8c8c8check the group now and get the result in chat|r",
                               "/allset debug  |cffc8c8c8the debug panel for your target in the group, or for you|r",
                               "/allset selftest  |cffc8c8c8AllSet checks its own screens (/allset selftest shots: "
                               "with screenshots)|r"],
      "help lists the commands, AllSet: on the first line only: %r" % w.prints(LEAD)[n19:])
sent19 = len(w.sent)
for gone in ("post", "check", "addons", "require Pawn", "unrequire Pawn", "talentpoints off", "durability 50",
             "reagents off", "minimap off", "Foo"):
    n19 = len(w.prints(LEAD))
    w.slash(LEAD, gone)
    word = gone.split()[0]
    check(w.prints(LEAD)[n19:] == ['|cffffcc00AllSet|r: No command "%s". The commands: /allset help' % word],
          "/allset %s: one line, no help dump: %r" % (gone, w.prints(LEAD)[n19:]))
check(len(w.sent) == sent19 and list(w.g(LEAD).PR.Required().values()) == []
      and w.g(LEAD).PR.RuleEnabled("unspent-talent-points") and w.g(LEAD).PR.RuleEnabled("reagents")
      and w.g(LEAD).PR.RuleSettings("durability").min == 30 and w.g(LEAD).PR.MinimapButton().IsShown(w.g(LEAD).PR.MinimapButton()),
      "the old settings commands change nothing and send nothing")

# 20. Required add-ons: the leader picks them; every player's row says what they have
def addon_party(shipped=False):
    p = party()
    if shipped:                             # the leader's list as AllSet ships it, nothing saved yet
        p[0]["required"] = None
    p[0]["addons"] = {"BugSack": "loaded", "BugGrabber": "loaded", "Details": "loaded"}
    p[1]["addons"] = {"BugSack": "loaded", "BugGrabber": "loaded", "Details": "loaded"}
    p[2]["addons"] = {"BugSack": "disabled", "BugGrabber": "loaded"}
    return p


def kinds_of(msgs):
    k = {}
    for _, m, _ in msgs:
        k[kind_letter(m)] = k.get(kind_letter(m), 0) + 1
    return k


w20 = World(addon_party(shipped=True))
check(list(w20.g(LEAD).PR.Required().values()) == ["Pawn", "Questie"], "the list AllSet ships with (Holger's pick, 4 Dec 2026)")
w20.set_required(LEAD, ["BugSack", "Details"])
check(len(w20.sent) == 0, "changing the list before any check sends nothing")
check(list(w20.g(LEAD).PR.Required().values()) == ["BugSack", "Details"]
      and lua_list(saved(w20.g(LEAD), "requiredAdded")) == ["BugSack", "Details"]
      and lua_list(saved(w20.g(LEAD), "requiredRemoved")) == ["Pawn", "Questie"],
      "list is saved, as changes to the defaults")

w20.slash(LEAD, ""); w20.run(3.5)
check(w20.look(LEAD, "Borin Stonehand") == "installed", "all required add-ons loaded: green")
check(w20.look(LEAD, "Cira Moonwhisper") == "notready", "a required add-on fails: orange with outline")
check(w20.look(LEAD, "Dax Ironfoot") == "missing", "no AllSet: still orange")
r = w20.last(LEAD)
check(r["notready"] == ["Cira Moonwhisper"] and r["installed"] == 3, "summary: Cira not ready")
line = w20.prints(LEAD)[-1]
check(line == "|cffffcc00AllSet|r: 3 of 5 have AllSet. Not installed: Dax Ironfoot. "
              "Not ready: Cira Moonwhisper (BugSack: Disabled, Details: Missing). Offline: Eli Dawnshade. " + LINK,
      "summary line with add-ons: " + line)
k20 = kinds_of(w20.sent)
check(k20 == {"Q": 1, "A": 2, "K": 8, "I": 12},
      "a first check: query, answers, one ask per item for the others' rows and one for the leader's, one row each: %r" % k20)
check(all(ch == "PARTY" for _, m, ch in w20.sent if m[0] == "I"), "rows go to the whole group")
check(not any(";BugSack" in m or "Details" in m for _, m, _ in w20.sent if m[0] in "QHK"),
      "the required list never leaves the leader's client")
o = w20.open(LEAD, "Cira Moonwhisper")
check(G(o, "AddOns") == "AddOns: Loaded add-ons = 2 of 3; AllSet = Loaded (L); BugSack = Disabled (O); BugGrabber = Loaded (L)",
      "AddOns: the count, then every add-on in the game's order, plain state, no required ones added: " + G(o, "AddOns"))
check(o["rows"]["AddOns/Loaded add-ons"].startswith("2 of 3 · network, "), "the row's source and age on the first row")
o = w20.open(LEAD, "Borin Stonehand")
check(G(o, "AddOns") == "AddOns: Loaded add-ons = 4 of 4; AllSet = Loaded (L); BugSack = Loaded (L); BugGrabber = Loaded (L); "
      "Details = Loaded (L)", "all loaded: the count and every add-on: " + G(o, "AddOns"))
o = w20.open(LEAD, "Arin Lightbringer")
check(o["rows"]["AddOns/Loaded add-ons"].startswith("4 of 4 · local, "), "the leader's own row is read locally")
o = w20.open(LEAD, "Dax Ironfoot")
check(G(o, "AddOns") == "AddOns: Loaded add-ons = None", "no AllSet: AddOns, the key in the same place")
e20 = w20.g("Borin Stonehand").PR.CacheEntry(w20.guid("Cira Moonwhisper"), "addons")
check(e20 is not None and e20.heard is not None and e20.fp == e20.heard and e20.value is not None,
      "players who didn't type /allset hold the rows too (they come to the whole group)")
w20.post(LEAD)
posted = [m for _, m, _ in w20.chat]
check(posted == ["AllSet: Dax Ironfoot doesn't have AllSet yet. Get it on CurseForge: search AllSet, game version WoW Forever.",
                 "AllSet: Cira Moonwhisper: turn on BugSack in the AddOns menu, install Details."],
      "post tells each player what to do: %s" % posted)
w20.run(121)
check(w20.look(LEAD, "Cira Moonwhisper") == "notready", "not ready stays like no AllSet does")

# 21. Cira turns BugSack on, installs Details and reloads: her hello brings the new row, no re-check
q_before = len([1 for s_, m, _ in w20.sent if is_query(m) and s_ == LEAD])
w20.members[2]["addons"] = {"BugSack": "loaded", "BugGrabber": "loaded", "Details": "loaded"}
add_client(w20, "Cira Moonwhisper")
w20.fire("Cira Moonwhisper", "PLAYER_ENTERING_WORLD", False, True)
w20.run(15)
check(w20.look(LEAD, "Cira Moonwhisper") == "installed", "after her reload Cira is green")
check(w20.prints(LEAD)[-1].endswith("Cira Moonwhisper has AllSet and the required add-ons."), "chat: " + w20.prints(LEAD)[-1])
check(len([1 for s_, m, _ in w20.sent if is_query(m) and s_ == LEAD]) == q_before,
      "a changed row needs no new check from the leader")
w20.slash(LEAD, ""); w20.run(3.5)
check(w20.prints(LEAD)[-1] == "|cffffcc00AllSet|r: 3 of 5 have AllSet and the required add-ons. Not installed: Dax Ironfoot. "
      "Offline: Eli Dawnshade. " + LINK, "summary when everyone with AllSet is set up: " + w20.prints(LEAD)[-1])
n_before = len(w20.sent)
w20.slash(LEAD, ""); w20.run(3.5)
check(kinds_of(w20.sent[n_before:]) == {"Q": 1, "A": 2}, "rows the leader holds aren't sent again: %r" % kinds_of(w20.sent[n_before:]))

# 22. A player on an older AllSet can't send rows: unknown, and not ready when add-ons are required
w22 = World(addon_party()[:3])
w22.clients["Borin Stonehand"].execute("PR.PROTOCOL = 1")
w22.slash(LEAD, ""); w22.run(3.5)
check(w22.look(LEAD, "Borin Stonehand") == "installed", "older AllSet, no rules: has AllSet")
o = w22.open(LEAD, "Borin Stonehand")
check(G(o, "AddOns") == "AddOns: Loaded add-ons = Unknown, older AllSet", "older AllSet: " + G(o, "AddOns"))
w22.require(LEAD, "BugSack")
check(w22.look(LEAD, "Borin Stonehand") == "notready", "older AllSet with a required add-on: not ready")
w22.post(LEAD)
check(w22.chat[-2][1] == "AllSet: Borin Stonehand: update AllSet.", "older AllSet post: " + w22.chat[-2][1])
check(w22.chat[-1][1] == "AllSet: Cira Moonwhisper: turn on BugSack in the AddOns menu.", "Cira post: " + w22.chat[-1][1])

# 23. Every state the AddOns menu knows
w23 = World([dict(name="Arin Lightbringer", cls="PALADIN", addon=True,
                  addons={"Aa": "loaded", "Bb": "loaded", "Cc": "loaded", "Dd": "loaded", "Ee": "loaded", "Ff": "loaded"}),
             dict(name="Borin Stonehand", cls="WARRIOR", addon=True,
                  addons={"Aa": "ondemand", "Bb": "outdated", "Cc": "dep_missing", "Dd": "dep_disabled", "Ee": "corrupt"})])
for n in ("Aa", "Bb", "Cc", "Dd", "Ee", "Ff"):
    w23.require(LEAD, n)
w23.slash(LEAD, ""); w23.run(3.5)
o = w23.open(LEAD, "Borin Stonehand")
check(G(o, "AddOns") == "AddOns: Loaded add-ons = 2 of 6; AllSet = Loaded (L); Aa = Loaded (L); Bb = Out of date (V); "
      "Cc = Dependency missing (D); Dd = Dependency disabled (B); Ee = Can't load (E)",
      "labels in the game's words; load-on-demand counts as loaded: " + G(o, "AddOns"))
w23.post(LEAD)
check(w23.chat[-1][1] == "AllSet: Borin Stonehand: update Bb, install the add-ons Cc needs, "
      "turn on the add-ons Dd needs in the AddOns menu, reinstall Ee, install Ff.", "post: " + w23.chat[-1][1])

# 24. Ten long folder names in a raid of 40: rows in several parts, nothing cut short
names = ["Some-Really-Long-AddOn-Folder-Name-Number-%02d" % i for i in range(10)]
raid24 = [dict(name="Raider %02d Longlastname" % i, cls=classes[i % 9], addon=True,
               addons={n: ("loaded" if (i % 3 or j % 2) else "disabled") for j, n in enumerate(names)}) for i in range(40)]
for n in names:
    raid24[0]["addons"][n] = "loaded"
w24 = World(raid24, raid=True)
L24 = "Raider 00 Longlastname"
for n in names:
    w24.require(L24, n)
w24.slash(L24, ""); w24.run(3.5)
rows24 = [m for s, m, ch in w24.sent if is_kind(m, "I")]
check(len(rows24) >= 78 and all(len(m) <= 255 for m in rows24), "rows split into parts of at most 255 bytes (%d)" % len(rows24))
check(len([1 for s, m, ch in w24.sent if is_kind(m, "K", "addons") and s == L24]) <= 2,
      "39 rows asked for in at most 2 messages")
nr = w24.last(L24)["notready"]
check(nr == ["Raider %02d Longlastname" % i for i in range(3, 40, 3)], "raid: every third player not ready (%d)" % len(nr))
o = w24.open(L24, "Raider 03 Longlastname")
check(G(o, "AddOns").count("= Disabled (O)") == 5 and names[0] + " = Disabled (O)" in G(o, "AddOns"),
      "every add-on listed with its name in full")
w24.post(L24)
check(all(len(m) <= 255 for _, m, _ in w24.chat), "post lines at most 255")
check(all(n in " ".join(m for _, m, _ in w24.chat) for n in names[0::2]), "every failing add-on posted")

# 25. Changing the list sends nothing: the rule judges the rows the leader holds again
w20.require(LEAD, "BugSack")
w20.members[2]["addons"] = {"BugSack": "disabled", "BugGrabber": "loaded", "Details": "loaded"}
add_client(w20, "Cira Moonwhisper")
w20.fire("Cira Moonwhisper", "PLAYER_ENTERING_WORLD", False, True)
w20.run(15)
check(w20.look(LEAD, "Cira Moonwhisper") == "notready", "Cira reloaded with BugSack off: not ready again")
sent_before = len(w20.sent)
w20.set_required(LEAD, ["Details"])
w20.run(3.5)
check(not any(s_ == LEAD for s_, _, _ in w20.sent[sent_before:]), "changing the list sends nothing %r" % w20.sent[sent_before:])
check(w20.look(LEAD, "Cira Moonwhisper") == "installed", "the state follows the list at once")
o = w20.open(LEAD, "Cira Moonwhisper")
check(G(o, "AddOns") == "AddOns: Loaded add-ons = 3 of 4; AllSet = Loaded (L); BugSack = Disabled (O); BugGrabber = Loaded (L); "
      "Details = Loaded (L)" and o["colors"] == {}, "plain state, no colours: " + G(o, "AddOns"))
w20.set_required(LEAD, [])
w20.slash(LEAD, ""); w20.run(3.5)
check(w20.prints(LEAD)[-1].startswith("|cffffcc00AllSet|r: 3 of 5 have AllSet. Not installed"), "empty list: version 1 line")

# 26. Not ready, then offline
w26 = World(addon_party()[:3])
w26.require(LEAD, "BugSack"); w26.slash(LEAD, ""); w26.run(3.5)
w26.members[2]["online"] = False
del w26.clients["Cira Moonwhisper"]
w26.sync_roster(frames=False)
w26.fire(LEAD, "UNIT_CONNECTION", "party2", False)
w26.run(60)
o = w26.open(LEAD, "Cira Moonwhisper")
check(G(o, "AddOns") == "AddOns: Loaded add-ons = 2 of 3; AllSet = Loaded (L); BugSack = Disabled (O); BugGrabber = Loaded (L)",
      "offline: the panel keeps the last row")

# 27. Broken messages are ignored
w27 = World(addon_party()[:2])
for msg in ["K;3;00000001;a", "K;3;;a;00000002", "K;2;00000001;a;00000002", "K;3;00000001;addons;00000002",
            "I;3;00000001;a;abc;0/1;X:L", "I;3;00000001;a;abc;2/1;X:L", "I;3;00000001;q;abc;1/1;X:L",
            "I;3;;a;abc;1/1;X:L", "I;3;99999999;a;abc;1/1;X:L", "F;3;00000001", "H;;;", "H;3", "Q;3;;",
            "Q;3;99999999;1;;", "A;1;2;1;Player-1-00000001;addons=abc"]:
    w27.g("Borin Stonehand").FIRE("CHAT_MSG_ADDON", "AllSet", msg, "PARTY", "Someone")
w27.deliver()
check(len(w27.sent) == 0, "broken messages are ignored")
w27.slash(LEAD, ""); w27.run(3.5)
bad = "I;3;%s;a;zzzzzz;1/1;Fake:L" % w27.guid("Borin Stonehand")[-8:]
w27.g(LEAD).FIRE("CHAT_MSG_ADDON", "AllSet", bad, "WHISPER", "Someone")
o = w27.open(LEAD, "Borin Stonehand")
check(G(o, "AddOns") == "AddOns: Loaded add-ons = 4 of 4; AllSet = Loaded (L); BugSack = Loaded (L); BugGrabber = Loaded (L); "
      "Details = Loaded (L)", "a row whose fingerprint doesn't match is ignored: " + G(o, "AddOns"))

# 29. An add-on loads after login (load on demand): the row changes without a reload
w29 = World(addon_party()[:3])
w29.require(LEAD, "BugSack"); w29.slash(LEAD, ""); w29.run(3.5)
check(w29.look(LEAD, "Cira Moonwhisper") == "notready", "before: BugSack off")
gc = w29.g("Cira Moonwhisper")
for a in gc.ADDONS.values():
    if a.folder == "BugSack":
        a.state = "loaded"
w29.fire("Cira Moonwhisper", "ADDON_LOADED", "BugSack")
w29.run(5)
check(any(is_kind(m, "F") for _, m, _ in w29.sent), "the player announces the new fingerprint")
check(w29.look(LEAD, "Cira Moonwhisper") == "installed", "the leader asks for the new row and turns Cira green")
check(w29.prints(LEAD)[-1].endswith("Cira Moonwhisper has AllSet and the required add-ons."), "one chat line: " + w29.prints(LEAD)[-1])

# 30. Unspent talent points: sent inline with the fingerprints, judged on the checker
def talent_party():
    p = addon_party()
    p[2]["unspent"] = 2
    return p


w30 = World(talent_party())
w30.slash(LEAD, ""); w30.run(3.5)
answers = [m for s_, m, _ in w30.sent if is_answer(m)]
check(any(fps_of(m).get("unspentTalentPoints") == "2" for m in answers) and any(fps_of(m).get("unspentTalentPoints") == "0" for m in answers),
      "unspent talent points travel in the answer: %r" % answers[:1])
check(not any(is_kind(m, "K", "unspentTalentPoints") for _, m, _ in w30.sent),
      "nobody asks for unspent talent points: the answer carries them")
check(w30.look(LEAD, "Cira Moonwhisper") == "notready", "2 unspent talent points: Cira is not ready")
check(w30.look(LEAD, "Borin Stonehand") == "installed", "0 unspent talent points: Borin is green")
o = w30.open(LEAD, "Cira Moonwhisper")
check(o["rows"]["Talents/Unspent talent points"].startswith("2 · network, ") and o["colors"] == {},
      "panel: Unspent talent points 2, with source and age, no colour: %r" % o["rows"]["Talents/Unspent talent points"])
o = w30.open(LEAD, "Borin Stonehand")
check(V(o, "Talents/Unspent talent points") == "0", "panel: 0")
o = w30.open(LEAD, "Dax Ironfoot")
check(V(o, "Talents/Unspent talent points") == "None", "no AllSet: the key is in the same place, None")
o = w30.open(LEAD, "Eli Dawnshade")
check(V(o, "Talents/Unspent talent points") == "None", "offline, never checked: the key is in the same place")
line = w30.prints(LEAD)[-1]
check("Not ready: Cira Moonwhisper (2 unspent talent points)." in line, "chat line: " + line)
w30.post(LEAD)
posted = [m for _, m, _ in w30.chat]
check("AllSet: Cira Moonwhisper: spend 2 unspent talent points." in posted, "post to group: %r" % posted)

# Spending points one after the other sends one message
gc = w30.g("Cira Moonwhisper")
w30.run(3)          # let the first fingerprints settle
start = len(w30.sent)
gc.UNSPENT = 1; w30.fire("Cira Moonwhisper", "TRAIT_TREE_CURRENCY_INFO_UPDATED"); w30.run(0.3)
gc.UNSPENT = 0; w30.fire("Cira Moonwhisper", "TRAIT_TREE_CURRENCY_INFO_UPDATED"); w30.run(3)
sent = [m for _, m, _ in news(w30.sent[start:])]
check(len(sent) == 1 and is_kind(sent[0], "F") and fps_of(sent[0]).get("unspentTalentPoints") == "0",
      "two points spent in a row: one F message: %r" % sent)
check(w30.look(LEAD, "Cira Moonwhisper") == "installed", "Cira spent her points: green")
check(w30.prints(LEAD)[-1] == "|cffffcc00AllSet|r: Cira Moonwhisper has AllSet.", "one chat line: " + w30.prints(LEAD)[-1])

# A level-up mid-run
gb = w30.g("Borin Stonehand")
start = len(w30.sent)
gb.UNSPENT = 1; w30.fire("Borin Stonehand", "PLAYER_LEVEL_UP", 21); w30.run(3)
sent = [m for _, m, _ in news(w30.sent[start:])]
check(len(sent) == 1 and is_kind(sent[0], "F"), "a level-up sends one message and nobody asks for a row: %r" % sent)
check(w30.look(LEAD, "Borin Stonehand") == "notready", "after a level-up: Borin is not ready")
check("Borin Stonehand has AllSet. 1 unspent talent point. " in w30.prints(LEAD)[-1], "chat: " + w30.prints(LEAD)[-1])

# The leader switches the rule off: the number stays, the judgement goes
w30.rule(LEAD, "unspent-talent-points", False)
check(w30.look(LEAD, "Borin Stonehand") == "installed", "rule off: Borin is green")
o = w30.open(LEAD, "Borin Stonehand")
check(V(o, "Talents/Unspent talent points") == "1", "rule off: the panel still shows 1")
check(dict(saved(w30.g(LEAD), "rulesOff").items()) == {"unspent-talent-points": True}, "the switch is saved")
w30.rule(LEAD, "unspent-talent-points", True)
check(w30.look(LEAD, "Borin Stonehand") == "notready" and saved(w30.g(LEAD), "rulesOff") is None, "rule on again")

# An AllSet that doesn't know the item, and a client without the talent API
p31 = talent_party()[:3]
p31[2]["no_talents"] = True
w31 = World(p31)
gb = w31.g("Borin Stonehand")
w31.clients["Borin Stonehand"].execute("AllSet.ITEMS[2] = nil; AllSet.ITEM_BY_NAME.unspentTalentPoints = nil")
w31.slash(LEAD, ""); w31.run(3.5)
o = w31.open(LEAD, "Borin Stonehand")
check(V(o, "Talents/Unspent talent points") == "Unknown, older AllSet" and w31.look(LEAD, "Borin Stonehand") == "installed",
      "an AllSet without the item: Unknown, older AllSet, not judged")
o = w31.open(LEAD, "Cira Moonwhisper")
check(V(o, "Talents/Unspent talent points") == "Unknown, the game didn't say"
      and w31.look(LEAD, "Cira Moonwhisper") == "installed", "no talent API on the client: Unknown, not judged")
check(any(fps_of(m).get("unspentTalentPoints") == "unknown-api" and ",t=?a" in m for _, m, _ in w31.sent),
      "it says unknown on the wire, and why")
w31.g(LEAD).PR.ShowDebugPanel(w31.guid(LEAD))
cache = w31.cache(LEAD)
check("; [Unknown values]; Cira Moonwhisper = unspentTalentPoints · the game has no API for it; [Most read keys]; "
      in cache and "Missing: Borin Stonehand (older AllSet)" in cache,
      "panel: Cache: an unknown value with why; a player whose AllSet lacks an item isn't in sync: " + cache)
# A secret value: the reason travels with it
gc31 = w31.g(LEAD)
w31.clients[LEAD].execute("""SAVED_TREE = C_Traits.GetTreeCurrencyInfo
    C_Traits.GetTreeCurrencyInfo = function() return { { traitCurrencyID = 3820, quantity = SECRET } } end""")
gc31.PR.RefreshOwnRows("unspentTalentPoints")
check(gc31.PR.OwnRow("unspentTalentPoints").value == "unknown-secret", "a secret talent count: unknown, secret")
w31.clients[LEAD].execute("C_Traits.GetTreeCurrencyInfo = SAVED_TREE")
gc31.PR.RefreshOwnRows("unspentTalentPoints")
# A player whose rows haven't arrived yet: not in sync, and what is still on its way
e31 = w31.g(LEAD).PR.CacheEntry(w31.guid("Cira Moonwhisper"), "equipment")
e31.fp = "xxxxxx"
cache = w31.cache(LEAD)
check("Missing: Borin Stonehand (older AllSet), Cira Moonwhisper (waiting for equipment)" in cache
      or "Missing: Cira Moonwhisper (waiting for equipment), Borin Stonehand (older AllSet)" in cache,
      "panel: Cache: a row not here yet: waiting for it: " + cache)
w31.g(LEAD).PR.HideDebugPanel()

# ---------------------------------------------------------------------------
# Layers: state, rules and display are separate
# ---------------------------------------------------------------------------
wl = World(addon_party(shipped=True))
gl = wl.g(LEAD)
rules = [r.name for r in gl.PR.DEFAULT_RULES.values()]
check(rules == ["has-allset", "required-addons", "unspent-talent-points", "durability", "reagents"], "default rules, in one table: %r" % rules)
check(gl.PR.DEFAULT_RULES[3].settings.enabled, "default rules: unspent talent points are on")
check(gl.PR.DEFAULT_RULES[4].settings.enabled and gl.PR.DEFAULT_RULES[4].settings.min == 30,
      "default rules: durability is on, lowest item at least 30%")
check(gl.PR.DEFAULT_RULES[1].always and list(gl.PR.DEFAULT_RULES[2].settings.required.values()) == ["Pawn", "Questie"],
      "default rules: 'has AllSet' is always on, the required add-ons list starts with Pawn and Questie")
wl.slash(LEAD, ""); wl.run(3.5)
cira, dax = wl.guid("Cira Moonwhisper"), wl.guid("Dax Ironfoot")
v = gl.PR.Violation(cira, "required-addons")
check(wl.look(LEAD, "Cira Moonwhisper") == "notready"
      and v and [(x.name, x.letter) for x in v.problems.values()] == [("Pawn", "M"), ("Questie", "M")],
      "fresh install: without Pawn and Questie a player isn't ready")
wl.set_required(LEAD, []); wl.run(3.5)
check(wl.look(LEAD, "Cira Moonwhisper") == "installed" and len(list(gl.PR.Violations(cira).values())) == 0,
      "an empty list: a disabled add-on nobody requires breaks no rule")
dv = [v.rule for v in gl.PR.Violations(dax).values()]
check(dv == ["has-allset"], "an empty list: only 'has AllSet' can make a player not ready (%r)" % dv)
wl.require(LEAD, "BugSack"); wl.run(3.5)
check(gl.PR.State(cira, "party2") == "installed" and gl.PR.Look(cira, "party2") == "notready",
      "state has no judgement: Cira has AllSet; the rule adds 'not ready' on top")
v = gl.PR.Violation(cira, "required-addons")
check(v and [(x.name, x.letter) for x in v.problems.values()] == [("BugSack", "O")], "the rule names what fails")
# One required add-ons check (PR.RequiredStatus) for the rule and the details panel: AllSet first, then the list without
# repeats, the letter of each, how many are loaded
st = gl.PR.RequiredStatus(cira)
sl = [(st[i].name, st[i].letter) for i in range(1, st.n + 1)]
check(st.n == 2 and sl == [("AllSet", "L"), ("BugSack", "O")] and st.have == 1 and st[1].allset and st.row is not None
      and st.state is None, "required status: AllSet first, then the list, with the letters and how many are loaded: %r" % (sl,))
wl.set_required(LEAD, ["BugSack", "bugsack", "allset"]); wl.run(1)
st = gl.PR.RequiredStatus(cira, st)
check(st.n == 2 and st[2].name == "BugSack", "required status: a repeat, AllSet again too, counts once: %r" % st.n)
wl.set_required(LEAD, ["BugSack"])
st = gl.PR.RequiredStatus("Player-0-NOBODY")
check(st.n == 0 and st.row is None and st.have == 0, "required status: no row held, nothing counted")
check(list(gl.PR.DEFAULT_RULES[2].settings.required.values()) == ["Pawn", "Questie"]
      and list(gl.PR.Required().values()) == ["BugSack"],
      "the leader's list is saved as an override; the shipped defaults stay as they are")
ok = wl.clients[LEAD].execute("""
    local saved = {}
    local names = { "C_AddOns", "C_Map", "C_ChatInfo", "UnitExists", "UnitGUID", "UnitIsConnected", "UnitClass",
                    "UnitLevel", "UnitInRange", "UnitIsAFK", "GetNumGroupMembers", "IsInRaid", "GetTime" }
    for _, n in ipairs(names) do saved[n] = _G[n]; _G[n] = nil end
    local ok = pcall(function()
        for _, m in ipairs(ROSTER) do AllSet.Violations(m.guid) end
    end)
    for _, n in ipairs(names) do _G[n] = saved[n] end
    return ok
""")
check(ok, "rules read only the reported state: no game API, no messages, no clock")
gs = gl.PR.GameState(dax)
check((gs.zone, gs.status, gs.level, gs.role) == ("Westfall", "afk", 18, "DAMAGER"),
      "the game's view of a player is raw state: %r" % ((gs.zone, gs.status, gs.level, gs.role),))
gs = gl.PR.GameState(wl.guid("Eli Dawnshade"))
check(gs.status == "offline" and gs.zone is None, "offline: status offline, no zone")


# 31. Alone: /allset debug opens your own debug panel, the minimap button your own details panel; nothing is sent
SOLO = "Solo Person"
w31 = World([dict(name=SOLO, cls="MAGE", addon=True, role="DAMAGER", level=20, map="Elwynn Forest",
                  addons={"BugSack": "disabled"}, unspent=2)])
g31 = w31.g(SOLO)
me31 = w31.guid(SOLO)


def click_minimap(w, who):
    g = w.g(who)
    g.NOW = w.now
    mb = g.PR.MinimapButton()
    mb.sc.OnClick(mb, "LeftButton")
    return w.details(who)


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
check(any(l.startswith("/allset debug  ") for l in w31.prints(SOLO)),
      "help names /allset debug: %r" % w31.prints(SOLO))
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


def open_panel(w, viewer, member):       # open the panel directly
    g = w.g(viewer)
    g.NOW = w.now
    g.PR.ShowDebugPanel(w.guid(member))
    return w.panel(viewer)


open_debug_panel = open_panel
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
check(d["groups"][4] == "Consumables: Buff food = 0{N}; Plain food = 0{N}; Drinks = 0{N}; Good health potions = 0{N}; Good mana potions = 0{N}".replace("{N}", N),
      "panel: food and drink, each count with its source and age: " + d["groups"][4])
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
# The last write: the names, qualities, required levels and icons of the group's items, looked up for Condition when the
# check's summary was made (5 Dec 2026: readiness follows Condition, which needs their levels; until then only when
# Cira's panel opened), Arin's last
check(re.search(r"; Size = \d+\.\d KB; Last update = 2 min 10 s ago · game\.itemIcons, Arin Lightbringer; "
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
      "Consumables: Buff food = None; Plain food = None; Good health potions = None; Pet food = None",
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

# 34. Bag space: normal bags together, each special bag type on its own line
def bag_party():
    p = party()
    p[1]["bags"] = {0: dict(total=16, free=2), 1: dict(total=20, free=10),
                    2: dict(total=24, free=4, family=4, **{"class": 1, "sub": 1}),
                    3: dict(total=18, free=18, family=1, **{"class": 11, "sub": 2}),
                    4: dict(total=12, free=6, family=4, **{"class": 1, "sub": 1}),
                    5: dict(total=30, free=29, **{"class": 1, "sub": 11})}
    p[2]["no_bags"] = True
    return p


w34 = World(bag_party())
w34.fire("Borin Stonehand", "PLAYER_ENTERING_WORLD", True, False); w34.run(4)
w34.slash(LEAD, ""); w34.run(3.5)
borin = w34.guid("Borin Stonehand")
answer = next(m for s_, m, _ in w34.sent if is_answer(m) and s_ == "Borin Stonehand")
check("space" in fps_of(answer), "bag space: its fingerprint travels in the answer: " + answer)
rows = [m for s_, m, _ in w34.sent if is_kind(m, "I", "space") and s_ != LEAD]
check(len(rows) == 2 and all(len(m) <= 255 for m in rows), "bag space: one row in one part per player, asked for: %r" % rows)
o = w34.open(LEAD, "Borin Stonehand")
check(G(o, "Bags") == "Bags: Normal bags = 12 of 36 free (33%); Soul Bags = 10 of 36 free (28%); "
      "Quivers = 18 of 18 free (100%); Reagent Bags = 29 of 30 free (97%)",
      "panel: one row per kind of bag, two soul bags added up, no row per bag: " + G(o, "Bags"))
check(rows[0].endswith(";12/36,1.1:10/36,11.2:18/18,1.11:29/30") or any(m.endswith(";12/36,1.1:10/36,11.2:18/18,1.11:29/30") for m in rows),
      "bag space: added up on the sender, one total per kind of bag: %r" % rows)
check(o["rows"]["Bags/Normal bags"].startswith("12 of 36 free (33%) · network, "), "the row's source and age on the first row")
o = w34.open(LEAD, "Cira Moonwhisper")
check(G(o, "Bags") == "Bags: Normal bags = Unknown, the game didn't say", "panel: a client without the container API: " + G(o, "Bags"))
o = w34.open(LEAD, "Dax Ironfoot")
check(G(o, "Bags") == "Bags: Normal bags = None", "panel: no AllSet: the key is in the same place: " + G(o, "Bags"))
o = w34.open(LEAD, "Eli Dawnshade")
check(G(o, "Bags").startswith("Bags: Normal bags = "), "panel: offline: the key is in the same place: " + G(o, "Bags"))
o = w34.open(LEAD, LEAD)
check(G(o, "Bags") == "Bags: Normal bags = 14 of 30 free (47%)", "panel: yourself, no special bags: " + G(o, "Bags"))
# An AllSet of 0.29-alpha or older sends per-bag rows under another name: Unknown, older AllSet, nothing asked for
w34b = World(party()[:2])
w34b.clients["Borin Stonehand"].execute("table.remove(AllSet.ITEMS, 3); AllSet.ITEM_BY_NAME.space = nil")
w34b.slash(LEAD, ""); w34b.run(3.5)
check(G(w34b.open(LEAD, "Borin Stonehand"), "Bags") == "Bags: Normal bags = Unknown, older AllSet"
      and not any(is_kind(m, "K", "space") for _, m, _ in w34b.sent),
      "bag space: an older AllSet shows Unknown, older AllSet")
check(w34b.g(LEAD).PR.ITEM_BY_NAME.space.decode("8/30,?:4/6").types[1].name == "Special bag",
      "bag space: a special bag the game doesn't name")

# Looting: bags change all the time. One F message at most every 30 s, no chat line, no check-time change
gb34, gl34 = w34.g("Borin Stonehand"), w34.g(LEAD)
w34.run(3)          # let the first fingerprints settle
w34.now += 200; w34.run(0)
since = gl34.PR.Get(borin, "check.badgeSince")
prints = len(w34.prints(LEAD))
start = len(w34.sent)
gb34.BAGS[0].free = 1; w34.fire("Borin Stonehand", "BAG_UPDATE_DELAYED"); w34.run(0.5)
gb34.BAGS[0].free = 0; w34.fire("Borin Stonehand", "BAG_UPDATE_DELAYED"); w34.run(2)
sent = [(s_, m) for s_, m, _ in news(w34.sent[start:])]
check([kind_letter(m) for _, m in sent] == ["F", "K", "I"], "a loot: one F message, the leader asks, Borin whispers the row: %r" % sent)
o = open_panel(w34, LEAD, "Borin Stonehand")
check(V(o, "Bags/Normal bags") == "10 of 36 free (28%)", "panel: the new bag space: " + G(o, "Bags"))
check(gl34.PR.Get(borin, "check.badgeSince") == since and len(w34.prints(LEAD)) == prints,
      "a bag change writes no chat line")
start = len(w34.sent)
gb34.BAGS[1].free = 9; w34.fire("Borin Stonehand", "BAG_UPDATE_DELAYED"); w34.run(1.5)
# Your own panel doesn't wait for the 30 s: it shows the change 1 s later (Holger, 4 Dec 2026: a gear swap right
# after a loot took up to 30 s to show). The debug panel opened straight away reads only the cache.
gb34.PR.ShowDebugPanel(borin)
check(V(w34.panel("Borin Stonehand"), "Bags/Normal bags") == "9 of 36 free (25%)",
      "another loot 10 s later: Borin's own panel shows it within 2 s: " + G(w34.panel("Borin Stonehand"), "Bags"))
gb34.PR.HideDebugPanel()
w34.run(8.5)
check(not any(is_kind(m, "F") for _, m, _ in w34.sent[start:]), "another loot 10 s later: nothing sent yet")
w34.run(25)
check(len([m for _, m, _ in w34.sent[start:] if is_kind(m, "F")]) == 1, "30 s after the last one: one F message")
check(V(w34.panel(LEAD), "Bags/Normal bags") == "9 of 36 free (25%)", "panel: the latest bag space")
# A check reads bags fresh, without waiting for the 30 s
gb34.BAGS[1].free = 20
w34.slash(LEAD, ""); w34.run(3.5)
check(V(w34.panel(LEAD), "Bags/Normal bags") == "20 of 36 free (56%)", "a check reads the bags fresh")
# Percentages: never 0% while a slot is free, never 100% while one is taken
fmt = w34.g(LEAD).PR.FreeText
check((fmt(1, 200), fmt(199, 200), fmt(0, 16), fmt(16, 16)) == ("1 of 200 free (1%)", "199 of 200 free (99%)",
      "0 of 16 free (0%)", "16 of 16 free (100%)"), "percentages are honest at the edges")
# An AllSet without the bags item
w35 = World(party()[:3])
w35.clients["Borin Stonehand"].execute("AllSet.ITEMS[3] = nil; AllSet.ITEM_BY_NAME.bags = nil")
w35.slash(LEAD, ""); w35.run(3.5)
check(V(w35.open(LEAD, "Borin Stonehand"), "Bags/Normal bags") == "Unknown, older AllSet", "an AllSet without bags: Unknown, older AllSet")

# 36. Equipment: every equipped item with its item ID, item level and durability, one row per player; durability
# judged on the checker (lowest item at least 30% by default)
def durability_party():
    p = party()
    p[1]["durability"] = {1: [52, 60], 5: [18, 100], 10: [35, 35], 16: [80, 105]}
    p[2]["durability"] = {5: [50, 100], 8: [0, 40], 10: [0, 35]}
    return p


w36 = World(durability_party())
w36.fire("Borin Stonehand", "PLAYER_ENTERING_WORLD", True, False); w36.run(4)
w36.slash(LEAD, ""); w36.run(3.5)
borin, cira = w36.guid("Borin Stonehand"), w36.guid("Cira Moonwhisper")
answer = next(m for s_, m, _ in w36.sent if is_answer(m) and s_ == "Borin Stonehand")
check("equipment" in fps_of(answer) and not any(k.startswith("?") for k in fps_of(answer)),
      "equipment: one fingerprint in the answer, none for durability or item levels: " + answer)
rows = [m for s_, m, _ in w36.sent if is_kind(m, "I", "equipment") and s_ != LEAD]
check(len(rows) == 2 and all(len(m) <= 255 for m in rows)
      and any(m.endswith(";1:50001:24:52/60,5:50005:27:18/100,10:50010:20:35/35,16:50016:30:80/105") for m in rows)
      and any(m.endswith(";1:50001:24:-,5:50005:27:50/100,8:50008:20:0/40,10:50010:20:0/35,16:50016:30:-") for m in rows),
      "equipment: one row in one part per player, slot:item ID:item level:durability, - without durability: %r" % rows)
check(not any(wire(m)[1].get("item", "").startswith("?") for _, m, _ in w36.sent), "no durability or itemLevels rows")
check(w36.look(LEAD, "Borin Stonehand") == "notready", "Condition 26% (chest at 18%, empty slots): Borin is not ready")
check(w36.look(LEAD, "Arin Lightbringer") == "installed", "every item above 30%: green")
o = w36.open(LEAD, "Borin Stonehand")
check(G(o, "Equipment").split("; Pawn upgrades = ")[0] == "Equipment: Head = Gear 1 · iLvl 24 · 52 of 60 (87%); Neck = Not equipped; "
      "Shoulder = Not equipped; Shirt = Not equipped; Chest = Gear 5 · iLvl 27 · 18 of 100 (18%); Waist = Not equipped; "
      "Legs = Not equipped; Feet = Not equipped; Wrist = Not equipped; Hands = Gear 10 · iLvl 20 · 35 of 35 (100%); "
      "Finger 1 = Not equipped; Finger 2 = Not equipped; Trinket 1 = Not equipped; Trinket 2 = Not equipped; "
      "Back = Not equipped; Main Hand = Gear 16 · iLvl 30 · 80 of 105 (76%); Off Hand = Not equipped; "
      "Ranged = Not equipped; Tabard = Not equipped" and o["colors"] == {},
      "panel: every slot, the item's name, item level and durability, plain numbers, no colour: " + G(o, "Equipment"))
o = w36.open(LEAD, "Cira Moonwhisper")
check(V(o, "Equipment/Feet") == "Gear 8 · iLvl 20 · 0 of 40 (0%)" and V(o, "Equipment/Head") == "Gear 1 · iLvl 24",
      "panel: a broken item at 0; an item without durability shows no durability: " + G(o, "Equipment"))
o = w36.open(LEAD, "Dax Ironfoot")
check(G(o, "Equipment") == "Equipment: Equipped items = None", "no AllSet: one row says why there is nothing to list")
o = w36.open(LEAD, "Eli Dawnshade")
check(G(o, "Equipment").startswith("Equipment: "), "offline: the category is in the same place")
line = w36.prints(LEAD)[-1]
# Readiness follows Condition (Holger, 5 Dec 2026), the whole character's as the details panel shows it: Borin's chest
# at 18% and five empty slots he could fill, Cira's broken feet and hands, both red
check("Not ready: Borin Stonehand (Condition 26% (min. 30%)), Cira Moonwhisper (Condition 25% (min. 30%))." in line,
      "chat line: " + line)
w36.post(LEAD)
posted = [m for _, m, _ in w36.chat]
check("AllSet: Borin Stonehand: repair or replace gear (Condition 26% (min. 30%))." in posted
      and "AllSet: Cira Moonwhisper: repair or replace gear (Condition 25% (min. 30%))." in posted,
      "post to group: %r" % posted)
d = open_panel(w36, LEAD, "Borin Stonehand")
check(re.match(r"Equipment: Head = Gear 1 · iLvl 24 · 52 of 60 \(87%\) · network, \d+ s ago; Neck = Not equipped; "
               r"Shoulder = Not equipped; Shirt = Not equipped; Chest = Gear 5 · iLvl 27 · 18 of 100 \(18%\); ",
               d["groups"][3]) is not None,
      "panel: the first slot carries the row's source and age, once: " + d["groups"][3])
names = w36.g(LEAD).PR.Get(borin, "game.itemNames")
check(dict(names.items()) == {50001: "Gear 1", 50005: "Gear 5", 50010: "Gear 10", 50016: "Gear 16"},
      "cache: the item names, as the checker's game knows them, a local value: %r" % dict(names.items()))
writes = w36.g(LEAD).PR.cacheWrites["game.itemNames"].n
w36.run(5)
check(w36.g(LEAD).PR.cacheWrites["game.itemNames"].n == writes, "the open panel doesn't write unchanged item names")

# The leader's minimum: on, off, a percentage (saved only when it isn't 30)
w36.rule(LEAD, "durability", True, 15)
check(w36.look(LEAD, "Borin Stonehand") in ("installed", None) and saved(w36.g(LEAD), "durabilityMin") == 15,
      "minimum 15%: Condition 26% passes, saved")
w36.rule(LEAD, "durability", False)
check(w36.look(LEAD, "Cira Moonwhisper") != "notready"
      and V(open_panel(w36, LEAD, "Cira Moonwhisper"), "Equipment/Feet") == "Gear 8 · iLvl 20 · 0 of 40 (0%)",
      "rule off: broken items are shown, not judged")
w36.rule(LEAD, "durability", True, 30)
check(saved(w36.g(LEAD), "durabilityMin") is None and w36.g(LEAD).PR.RuleEnabled("durability")
      and w36.look(LEAD, "Borin Stonehand") == "notready", "durability 30: on, the default, nothing saved")

# A death: durability drops. One F message, the leader asks, the row arrives; no chat line
gb36, gl36 = w36.g("Borin Stonehand"), w36.g(LEAD)
w36.now += 200; w36.run(0)
prints = len(w36.prints(LEAD))
start = len(w36.sent)
gb36.DURABILITY[5][1] = 100; gb36.DURABILITY[1][1] = 6
w36.fire("Borin Stonehand", "UPDATE_INVENTORY_DURABILITY"); w36.run(2)
sent = [m for _, m, _ in news(w36.sent[start:])]
check([kind_letter(m) for m in sent] == ["F", "K", "I"], "a death: one F message, the leader asks, Borin whispers the row: %r" % sent)
o = open_panel(w36, LEAD, "Borin Stonehand")
check(V(o, "Equipment/Head") == "Gear 1 · iLvl 24 · 6 of 60 (10%)"
      and V(o, "Equipment/Chest") == "Gear 5 · iLvl 27 · 100 of 100 (100%)",
      "panel: the new durability: " + G(o, "Equipment"))
check(len(w36.prints(LEAD)) == prints, "a durability change writes no chat line")
# Stale while revalidate (Holger, 4 Dec 2026): another change while the leader looks at Borin's details panel. Until the
# new row is here, the panel, the debug panel and the rules keep the row held, never "Checking..."
B36 = w36.guid("Borin Stonehand")
gl36.PR.HideDebugPanel()
gl36.PR.ShowDetailsPanel(B36)
before36 = w36.details(LEAD)
check(before36["doll"] and "Condition" in str(before36["groups"]), "stale while revalidate: setup, the doll is drawn")
w36.now += 40; w36.run(0)                       # frequent rows are announced at most every 30 s
gb36.DURABILITY[1][1] = 30
w36.fire("Borin Stonehand", "UPDATE_INVENTORY_DURABILITY")
for _ in range(40):                              # read again 1 s later, then the F message; stop once it is heard
    w36.run(0.05)
    if gl36.PR.RowStatus(B36, "equipment") == "pending":
        break
e36 = gl36.PR.CacheEntry(B36, "equipment")
check(gl36.PR.RowStatus(B36, "equipment") == "pending" and e36.heard != e36.fp,
      "stale while revalidate: setup, the new fingerprint is heard and the row isn't here yet")
mid36 = w36.details(LEAD)
check(mid36["groups"] == before36["groups"] and mid36["doll"] == before36["doll"] and mid36["bars"] == before36["bars"]
      and "Checking..." not in str(mid36["rows"]),
      "stale while revalidate: the details panel keeps the paper doll and bars held while the new row arrives: %r"
      % mid36["groups"])
row36 = gl36.PR.Row(B36, "equipment")
check(row36 is not None and row36.slots[1].durability[1] == 6,
      "stale while revalidate: PR.Row hands out the row held while a newer one is pending")
check(w36.look(LEAD, "Borin Stonehand") == "notready",
      "stale while revalidate: the rules keep their verdict from the row held")
dbg36 = w36.open(LEAD, "Borin Stonehand")
head36 = dbg36["rows"].get("Equipment/Head") or ""
check(head36.startswith("Gear 1 · iLvl 24 · 6 of 60 (10%) · network, ") and head36.endswith(" · newer on its way"),
      "stale while revalidate: the debug panel shows the row held and that a newer one is on its way: %r" % head36)
gl36.PR.HideDebugPanel()
gl36.PR.ShowDetailsPanel(B36)
w36.run(2)
after36 = w36.details(LEAD)
check(gl36.PR.RowStatus(B36, "equipment") == "here" and gl36.PR.Row(B36, "equipment").slots[1].durability[1] == 30
      and after36["doll"] != before36["doll"],
      "stale while revalidate: the new row replaces the one held once it is here")
check(not w36.open(LEAD, "Borin Stonehand")["rows"]["Equipment/Head"].endswith("newer on its way"),
      "stale while revalidate: the debug panel's note goes once the newest row is here")
gl36.PR.HideDebugPanel()
gl36.PR.HideDetailsPanel()
import math  # noqa: E402
# One wear & tear model (Wear.lua): the paper doll's bars, Condition and its tooltip's "Items in red" and "Empty slots"
# come from the same PR.SlotWear, for every slot of every player in durability_party (the panel open on each)
gl36 = w36.g(LEAD)
for name in ("Arin Lightbringer", "Borin Stonehand", "Cira Moonwhisper", "Dax Ironfoot", "Eli Dawnshade"):
    gid = w36.guid(name)
    gl36.PR.HideDebugPanel(); gl36.PR.ShowDetailsPanel(gid); w36.run(0.6)
    dd = w36.details(LEAD)
    t = gl36.PR.SlotWear(gid)
    if t is None:
        check(not dd["doll"], "wear agrees: %s has no equipment row, no doll" % name)
        continue
    bad = []
    for slot, c in (dd["doll"] or {}).items():
        it = t.slots[slot]
        want = (100 - it.wear) / 100 if it.item and it.wear is not None else 0 if it.fill else None
        got = c["bar"] / (c["barAt"][4] - 2) if c["bar"] is not None else None
        if (want is None) != (got is None) or (want is not None and abs(want - got) > 0.02):
            bad.append((slot, want, got))
    tip = w36.hover(LEAD, "Equipment/Condition", 0)
    lines = dict(l.split("  ", 1) for l in tip[0] if "  " in l) if tip else {}
    reds = sum(1 for s in range(1, 20) if t.slots[s].item and t.slots[s].weight > 0 and t.slots[s].wear is not None
               and gl36.PR.Grade("wear", t.slots[s].wear) == "bad")
    want_red = "None" if reds == 0 else "%d of %d" % (reds, t.n)
    check(not bad and dd["rows"].get("Equipment/Condition") == "%d%%" % (100 - math.ceil(t.total - 1e-9))
          and lines.get("Items in red") == want_red and t.reds == reds
          and lines.get("Empty slots") == ("None" if t.empty == 0 else str(t.empty)),
          "wear agrees: %s's doll bars, Condition, Items in red and Empty slots all from one model: %r %r %r"
          % (name, bad, dd["rows"].get("Equipment/Condition"), lines))
# Worked out once per change, not per redraw: the panel open on Borin for 5 s (10 redraws) works nothing out again
gl36.PR.ShowDetailsPanel(w36.guid("Borin Stonehand")); w36.run(0.6)
computes36 = gl36.PR.slotWearComputes
w36.run(5)
check(gl36.PR.slotWearComputes == computes36,
      "wear: the open panel redraws twice a second without working wear & tear out again (%r times in 5 s)"
      % (gl36.PR.slotWearComputes - computes36))
gl36.PR.HideDetailsPanel()
# Repaired: green again
gb36.DURABILITY[1][1] = 60
w36.fire("Borin Stonehand", "UPDATE_INVENTORY_DURABILITY"); w36.run(31)
check(w36.look(LEAD, "Borin Stonehand") != "notready", "repaired (30 s later at most): Borin is ready again")

# No durability API, no equipment API, nothing equipped, an AllSet without the item
p37 = party()[:4]
p37[1]["no_durability"] = True
p37[2]["no_equipment"] = True
p37[3]["addon"] = True
p37[3]["durability"] = {}
p37[3]["equipped"] = {}
w37 = World(p37)
w37.slash(LEAD, ""); w37.run(3.5)
d = w37.open(LEAD, "Borin Stonehand")
check(V(d, "Equipment/Head") == "Gear 1 · iLvl 24 · Durability unknown" and w37.look(LEAD, "Borin Stonehand") == "installed",
      "no durability API: the items are there, their durability unknown, not judged: " + d["groups"][3])
check(w37.open(LEAD, "Cira Moonwhisper")["rows"]["Equipment/Equipped items"].startswith("Unknown, the game didn't say · network, "),
      "no API for equipped items: Unknown, the game didn't say")
d = w37.open(LEAD, "Dax Ironfoot")
check(re.match(r"Not equipped · network, ", d["rows"]["Equipment/Head"])
      and all(v == "Not equipped" for k, v in d["rows"].items() if k.startswith("Equipment/") and k not in ("Equipment/Head", "Equipment/Pawn upgrades")),
      "nothing equipped: every slot Not equipped: " + d["groups"][3])
w37.g(LEAD).PR.ShowDebugPanel(w37.guid(LEAD))
cache = w37.cache(LEAD)
check("Borin Stonehand = equipment · durability unknown: Head, Shoulder, Chest, Waist, Legs, Feet, Wrist, Hands, Main Hand" in cache
      and "Cira Moonwhisper = equipment · the game has no API for it" in cache,
      "panel: Cache: unknown durability per slot, and a row the game has no API for: " + cache)
# A secret durability or item ID (restricted content): "?" on the wire, unknown in the panel, not judged
gb37 = w37.g("Arin Lightbringer")
w37.clients["Arin Lightbringer"].execute("""SAVED_DUR, SAVED_ID = GetInventoryItemDurability, GetInventoryItemID
    GetInventoryItemDurability = function() return SECRET, SECRET end
    GetInventoryItemID = function(_, slot) if slot == 5 then return SECRET end return SAVED_ID(_, slot) end""")
gb37.PR.RefreshOwnRows("equipment")
check(gb37.PR.OwnRow("equipment").value == "1:50001:24:?,3:50003:20:?,5:?:27:?,6:50006:20:?,7:50007:20:?,8:50008:20:?,"
      "9:50009:20:?,10:50010:20:?,16:50016:30:?",
      "secret durability and item ID: ? on the wire: " + gb37.PR.OwnRow("equipment").value)
dec = gb37.PR.ITEM_BY_NAME.equipment.decode(gb37.PR.OwnRow("equipment").value)
check(dec.known and dec.slots[5].itemID is False and dec.slots[1].durability is False and dec.lowest is None
      and len(dec.broken) == 0, "decoded: unknown item ID and durability are false, nothing to judge")
w37.clients["Arin Lightbringer"].execute("GetInventoryItemDurability, GetInventoryItemID = SAVED_DUR, SAVED_ID")
gb37.PR.RefreshOwnRows("equipment")
dec = gb37.PR.ITEM_BY_NAME.equipment.decode("2:123:5:-,5:9:20:10/40,6:9:20:0/40,7:9:20:4/40,8:9:?:0/30,x,9:1:2")
check(dec.slots[2].durability is None and dec.lowest.slot == 6 and list(dec.broken.values()) == ["Waist", "Feet"]
      and dec.slots[8].itemLevel is False and dec.slots[9] is None,
      "decoded: no durability, the lowest item first on a tie, broken items in slot order, a bad entry skipped")
w38 = World(party()[:3])
w38.clients["Borin Stonehand"].execute("table.remove(AllSet.ITEMS, 4); AllSet.ITEM_BY_NAME.equipment = nil")
w38.slash(LEAD, ""); w38.run(3.5)
check(V(w38.open(LEAD, "Borin Stonehand"), "Equipment/Equipped items") == "Unknown, older AllSet",
      "an AllSet without equipment (0.36 and older): Unknown, older AllSet")
check(w38.look(LEAD, "Borin Stonehand") == "installed", "an AllSet without equipment is not judged on durability")
# Rounding: never 0% while something is left, never 100% while something is missing
pct = w38.g(LEAD).PR.Percent
check((pct(1, 200), pct(199, 200), pct(0, 35), pct(35, 35)) == (1, 99, 0, 100), "percentages are honest at the edges")

# The send queue keeps to the game's allowance and folds new asks into one still waiting
w39 = World(party()[:3])
g39 = w39.g(LEAD)
w39.slash(LEAD, ""); w39.run(3.5)
g39.LOCKDOWN = True
start = len(w39.sent)
T39 = w39.clients[LEAD].table_from
for n_ in ("Borin Stonehand", "Cira Moonwhisper"):      # rows the leader lacks (an ask for a row held is dropped)
    g39.PR.players[w39.guid(n_)].space.fp = None
g39.PR.SendAsk("space", T39([w39.guid("Borin Stonehand")]), "PARTY")
g39.PR.SendAsk("space", T39([w39.guid("Cira Moonwhisper"), w39.guid("Borin Stonehand")]), "PARTY")
check(g39.PR.QueueSize() == 1, "a second ask for the same row joins the one still waiting (%d)" % g39.PR.QueueSize())
g39.LOCKDOWN = False
w39.run(2)
ks = [m for _, m, _ in w39.sent[start:] if is_kind(m, "K")]
check(len(ks) == 1 and ks[0].endswith(";" + w39.guid("Borin Stonehand")[-8:] + "," + w39.guid("Cira Moonwhisper")[-8:]),
      "one ask for both players, each once: %r" % ks)
before = dict(g39.REFUSED.items()).get("throttle", 0)
for _ in range(25):          # protocol 3: an F message with nothing changed isn't sent, so plain messages here
    g39.PR.Send("F;3;%s;" % w39.guid(LEAD)[-8:], "PARTY")
w39.run(1)
check(dict(g39.REFUSED.items()).get("throttle", 0) == before and g39.PR.QueueSize() > 0,
      "25 messages at once: the queue waits for the allowance instead of being refused")
w39.run(30)
check(g39.PR.QueueSize() == 0 and dict(g39.REFUSED.items()).get("throttle", 0) == before, "all 25 went out, none refused")

# 39b. Equipment and item levels: every equipment slot of each player, read on their own client, Not equipped for an
# empty slot
p39b = party()[:4]
p39b[1]["equipped"] = {1: 24, 3: 22, 5: 27, 16: 31, 17: 19, 19: 1}
p39b[1]["durability"] = {1: [60, 60], 5: [90, 100], 16: [80, 105]}      # shoulders, off hand and tabard without
p39b[2]["no_item_level"] = True
w39b = World(p39b)
w39b.fire("Borin Stonehand", "PLAYER_ENTERING_WORLD", True, False); w39b.run(4)
w39b.slash(LEAD, ""); w39b.run(3.5)
rows = [m for s_, m, _ in w39b.sent if is_kind(m, "I", "equipment")]
check(any(m.endswith(";1:50001:24:60/60,3:50003:22:-,5:50005:27:90/100,16:50016:31:80/105,17:50017:19:-,19:50019:1:-")
          for m in rows) and all(len(m) <= 255 for m in rows),
      "equipment: one row in one part, every equipped slot only: %r" % rows)
o = w39b.open(LEAD, "Borin Stonehand")
check((V(o, "Equipment/Shoulder"), V(o, "Equipment/Off Hand"), V(o, "Equipment/Tabard"), V(o, "Equipment/Neck"))
      == ("Gear 3 · iLvl 22", "Gear 17 · iLvl 19", "Gear 19 · iLvl 1", "Not equipped"),
      "panel: item and item level, Not equipped for an empty slot: " + G(o, "Equipment"))
o = w39b.open(LEAD, "Cira Moonwhisper")
check(V(o, "Equipment/Head") == "Gear 1 · iLvl unknown · 60 of 60 (100%)",
      "no item level API: iLvl unknown, the rest as it is: " + G(o, "Equipment"))
check(w39b.look(LEAD, "Borin Stonehand") == "installed", "item level is shown, never judged")
own = w39b.open(LEAD, LEAD)
check(re.match(r"Gear 1 · iLvl 24 · 60 of 60 \(100%\) · local, ", own["rows"]["Equipment/Head"])
      and V(own, "Equipment/Main Hand") == "Gear 16 · iLvl 30 · 80 of 105 (76%)",
      "panel: your own equipment is local: %r" % own["rows"]["Equipment/Head"])
# A gear change: one F message, the leader asks, the row arrives; no chat line
gb39 = w39b.g("Borin Stonehand")
w39b.run(3)         # let the first fingerprints settle
w39b.now += 200; w39b.run(0)
prints = len(w39b.prints(LEAD))
start = len(w39b.sent)
gb39.EQUIPPED[1] = None; gb39.DURABILITY[1] = None; gb39.EQUIPPED[2] = 25; gb39.EQUIPPED[16] = 33
w39b.fire("Borin Stonehand", "PLAYER_EQUIPMENT_CHANGED"); w39b.run(2)
sent = [m for _, m, _ in news(w39b.sent[start:])]
check([kind_letter(m) for m in sent] == ["F", "K", "I"], "new gear: one F message, the leader asks, Borin whispers the row: %r" % sent)
o = open_panel(w39b, LEAD, "Borin Stonehand")
check((V(o, "Equipment/Head"), V(o, "Equipment/Neck"), V(o, "Equipment/Main Hand"))
      == ("Not equipped", "Gear 2 · iLvl 25", "Gear 16 · iLvl 33 · 80 of 105 (76%)"),
      "panel: the new gear: " + G(o, "Equipment"))
check(50001 not in dict(w39b.g(LEAD).PR.Get(w39b.guid("Borin Stonehand"), "game.itemNames").items()),
      "cache: the name of an item taken off is forgotten")
check(len(w39b.prints(LEAD)) == prints, "a gear change writes no chat line")
# An item level the game hasn't loaded yet: iLvl unknown for that slot, the rest as they are. A name the checker's game
# hasn't loaded yet: the item ID until it has
gb39.EQUIPPED[4] = False
w39b.g(LEAD).NAME_LATE = w39b.clients[LEAD].table_from({50004: True})
w39b.fire("Borin Stonehand", "PLAYER_EQUIPMENT_CHANGED"); w39b.run(1.5)
# A second gear swap 2 s after the first: Borin's own panel shows it 1 s later, not after the 30 s between F messages
gb39.PR.ShowDebugPanel(w39b.guid("Borin Stonehand"))
check(V(w39b.panel("Borin Stonehand"), "Equipment/Shirt") == "Gear 4 · iLvl unknown",
      "a second gear swap: your own panel shows it within 2 s: " + G(w39b.panel("Borin Stonehand"), "Equipment"))
gb39.PR.HideDebugPanel()
w39b.run(29.5)
o = open_panel(w39b, LEAD, "Borin Stonehand")
check(V(o, "Equipment/Shirt") == "Item ID 50004 · iLvl unknown" and V(o, "Equipment/Neck") == "Gear 2 · iLvl 25",
      "an item not loaded yet: its ID, iLvl unknown: " + G(o, "Equipment"))
check(50004 in list(w39b.g(LEAD).LOAD_REQUESTS.values()), "the checker's game is asked to load the item")
w39b.g(LEAD).NAME_LATE = w39b.clients[LEAD].table_from({})
o = open_panel(w39b, LEAD, "Borin Stonehand")
check(V(o, "Equipment/Shirt") == "Gear 4 · iLvl unknown", "loaded: the name: " + G(o, "Equipment"))
cache = w39b.cache(LEAD)
check("; Borin Stonehand = equipment · item level unknown: Shirt; " in cache,
      "panel: Cache: an item level not loaded yet is an unknown value: " + cache)

# 40. Class reagents: one count per class (Ammo, Soul Shard, Ankh, Rebirth seeds), inline in the answer, judged on
# the checker. Counted only for the spells a player knows; no row for the other classes.
REINCARNATION, REBIRTH = [20608], [20484, 20739]
SHARD_SPELLS = [6201, 697]          # Create Healthstone, Summon Voidwalker


def full_gear(level):
    """Every slot but shirt and tabard filled with an item of the player's level, armour and weapons in good repair:
    Condition 100%, so a fixture about something else isn't not ready for its gear (Condition decides, 5 Dec 2026)"""
    dur = {s: [50, 50] for s in (1, 3, 5, 6, 7, 8, 9, 10, 16, 17, 18)}
    return dict(durability=dur, equipped={s: level for s in list(dur) + [2, 11, 12, 13, 14, 15]})


def geared(members):
    for m in members:
        m.update(full_gear(m.get("level", 20)))
    return members


def reagent_party():
    return geared([dict(name="Arin Lightbringer", cls="WARRIOR", addon=True, role="TANK", level=40),
            dict(name="Borin Stonehand", cls="SHAMAN", addon=True, role="HEALER", level=40, spells=REINCARNATION,
                 items={17030: 0}),
            dict(name="Cira Moonwhisper", cls="DRUID", addon=True, role="HEALER", level=30, spells=REBIRTH,
                 items={17034: 2, 17035: 3, 17036: 5}),
            dict(name="Dax Ironfoot", cls="HUNTER", addon=True, role="DAMAGER", level=40, ammo=False),
            dict(name="Eli Dawnshade", cls="WARLOCK", addon=True, role="DAMAGER", level=40, spells=SHARD_SPELLS,
                 items={6265: 14})])


w40 = World(reagent_party())
for n in w40.clients:
    w40.fire(n, "PLAYER_ENTERING_WORLD", True, False)
w40.run(4)
w40.slash(LEAD, ""); w40.run(3.5)
answers = {s_: m for s_, m, _ in w40.sent if is_answer(m)}
check(fps_of(answers["Borin Stonehand"]).get("reagents") == "1_0" and fps_of(answers["Cira Moonwhisper"]).get("reagents") == "1_5"
      and fps_of(answers["Dax Ironfoot"]).get("reagents") == "1_0" and fps_of(answers["Eli Dawnshade"]).get("reagents") == "1_14",
      "reagents: list version and count travel inline in the answer: %r" % sorted(answers.values()))
check(not any(is_kind(m, "K", "reagents") for _, m, _ in w40.sent), "reagents: nobody asks for them")
o = w40.open(LEAD, "Eli Dawnshade")
check((V(o, "Reagents/Reagent"), V(o, "Reagents/Count")) == ("Soul Shard", "14"), "panel: Soul Shard 14: " + G(o, "Reagents"))
o = w40.open(LEAD, "Cira Moonwhisper")
check((V(o, "Reagents/Reagent"), V(o, "Reagents/Count")) == ("Rebirth seeds", "5"),
      "panel: only the seeds of the Rebirth ranks learned count (2 Maple, 3 Stranglethorn, not 5 Ashwood): " + G(o, "Reagents"))
o = w40.open(LEAD, "Borin Stonehand")
check((V(o, "Reagents/Reagent"), V(o, "Reagents/Count")) == ("Ankh", "0") and o["colors"] == {}, "panel: Ankh 0, no colour")
check(w40.look(LEAD, "Borin Stonehand") == "notready" and w40.look(LEAD, "Dax Ironfoot") == "notready",
      "rules: no Ankh, no ammo: not ready")
o = w40.open(LEAD, "Dax Ironfoot")
check((V(o, "Reagents/Reagent"), V(o, "Reagents/Count")) == ("Ammo", "0"), "panel: an empty ammo slot is Ammo 0")
o = w40.open(LEAD, LEAD)
check(G(o, "Reagents") == "Reagents: Reagent = None; Item IDs = None; Count = None; List version = None",
      "panel: a Warrior: the same keys, no reagent: " + G(o, "Reagents"))
check(",reagents=" not in w40.g(LEAD).PR.OwnFingerprints(), "a Warrior sends no reagent row")
line = w40.prints(LEAD)[-1]
check("Not ready: Borin Stonehand (no Ankh), Dax Ironfoot (no Ammo)." in line, "chat line: " + line)
w40.post(LEAD)
posted = [m for _, m, _ in w40.chat]
check("AllSet: Borin Stonehand: restock Ankh." in posted and "AllSet: Dax Ironfoot: restock Ammo." in posted,
      "post to group: %r" % posted)
d = open_panel(w40, LEAD, "Cira Moonwhisper")
check(re.fullmatch(r"Reagents: Reagent = Rebirth seeds; Item IDs = 17034, 17035, 17036, 17037, 17038; "
                   r"Count = 5 · network, \d+ s ago; List version = 1", d["groups"][5]) is not None,
      "panel: the reagent row: " + d["groups"][5])
g40 = w40.g(LEAD)
d = open_panel(w40, LEAD, LEAD)
check("Players in sync = 5 of 5;" in w40.cache(LEAD), "panel: Cache: a Warrior sends no reagent row and is in sync: "
      + w40.cache(LEAD))

# Buying Ankhs: one F message, no chat line; the leader's overlay follows
gb40 = w40.g("Borin Stonehand")
w40.run(3)          # let the first fingerprints settle
w40.now += 200; w40.run(0)
prints = len(w40.prints(LEAD))
start = len(w40.sent)
gb40.ITEMS[17030] = 5; w40.fire("Borin Stonehand", "BAG_UPDATE_DELAYED"); w40.run(2)
sent = [m for _, m, _ in w40.sent[start:]]
check(len(sent) == 1 and is_kind(sent[0], "F") and fps_of(sent[0]).get("reagents") == "1_5",
      "5 Ankhs bought: one F message, nothing asked: %r" % sent)
o = open_panel(w40, LEAD, "Borin Stonehand")
check(V(o, "Reagents/Count") == "5" and w40.g(LEAD).PR.Look(w40.guid("Borin Stonehand")) == "installed"
      and len(w40.prints(LEAD)) == prints, "panel: Ankh 5, ready, and no chat line for a reagent change")

# A new spell brings a reagent into use: a level 28 Shaman learns Reincarnation at 30
p40 = reagent_party()[:2]
p40[1]["spells"] = []
p40[1]["items"] = {17030: 3}
w40b = World(p40)
w40b.fire("Borin Stonehand", "PLAYER_ENTERING_WORLD", True, False); w40b.run(4)
w40b.slash(LEAD, ""); w40b.run(3.5)
o = w40b.open(LEAD, "Borin Stonehand")
check(V(o, "Reagents/Count") == "No spell uses it yet" and w40b.g(LEAD).PR.Get(w40b.guid("Borin Stonehand"), "reagents") is not None
      and fps_of([m for s_, m, _ in w40b.sent if is_answer(m) and s_ == "Borin Stonehand"][0]).get("reagents") == "1_-",
      "Reincarnation not learned: \"-\" on the wire, No spell uses it yet")
w40b.g("Borin Stonehand").SPELLS[20608] = True
w40b.fire("Borin Stonehand", "SPELLS_CHANGED"); w40b.run(2)
o = w40b.panel(LEAD)
check(V(o, "Reagents/Count") == "3", "Reincarnation learned: the Ankh count: " + G(o, "Reagents"))

# The rule switched off, a list this AllSet doesn't know, a game that doesn't say
w40.rule(LEAD, "reagents", False)
o = open_panel(w40, LEAD, "Dax Ironfoot")
check(w40.g(LEAD).PR.Look(w40.guid("Dax Ironfoot")) == "installed" and V(o, "Reagents/Count") == "0",
      "rule off: no ammo makes nobody not ready, the count stays")
w40.rule(LEAD, "reagents", True)
gl40 = w40.g(LEAD)
dax = w40.guid("Dax Ironfoot")
gl40.PR.OnFingerprints(dax, gl40.PR.DecodeFingerprints("r=2_40"), True)
o = open_panel(w40, LEAD, "Dax Ironfoot")
check((V(o, "Reagents/Count"), gl40.PR.Look(dax)) == ("Unknown, newer AllSet", "installed"),
      "a newer list: Unknown, newer AllSet, not judged: " + G(o, "Reagents"))
p40c = reagent_party()[:5]
p40c[3]["no_ammo_slot"] = True
p40c[4]["no_spellbook"] = True
w40c = World(p40c)
w40c.slash(LEAD, ""); w40c.run(3.5)
check((V(w40c.open(LEAD, "Dax Ironfoot"), "Reagents/Count"), V(w40c.open(LEAD, "Eli Dawnshade"), "Reagents/Count"))
      == ("Unknown, the game didn't say", "Unknown, the game didn't say")
      and w40c.look(LEAD, "Dax Ironfoot") == "installed",
      "no ammo slot or spell book in the game: Unknown, not judged")
w40d = World(reagent_party()[:2])
w40d.clients["Borin Stonehand"].execute("AllSet.ITEMS[5] = nil; AllSet.ITEM_BY_NAME.reagents = nil")
w40d.slash(LEAD, ""); w40d.run(3.5)
check(V(w40d.open(LEAD, "Borin Stonehand"), "Reagents/Count") == "Unknown, older AllSet" and w40d.look(LEAD, "Borin Stonehand") == "installed",
      "an AllSet without reagents: Unknown, older AllSet, not judged")

# 40b. Readiness follows Condition (Holger, 5 Dec 2026, "Condition over Durability"): the rule reads the same Condition
# the details panel shows, nobody's panel open. Borin, level 40, in level 20 gear fully repaired: every item Old, red,
# not ready. Cira, level 20 in gear of her level, her chest broken: one item at 0%, Condition still green, ready.
p40e = party()[:3]
p40e[1].update(full_gear(20)); p40e[1]["level"] = 40
p40e[2].update(full_gear(20)); p40e[2]["durability"][5] = [0, 50]
w40e = World(p40e)
w40e.slash(LEAD, ""); w40e.run(4)
gl40e = w40e.g(LEAD)
b40e, c40e = w40e.guid("Borin Stonehand"), w40e.guid("Cira Moonwhisper")
v40e = gl40e.PR.Violation(b40e, "durability")
check(w40e.look(LEAD, "Borin Stonehand") == "notready" and v40e.condition == 0 and v40e.min == 30
      and gl40e.PR.Get(b40e, "game.itemRequiredLevels") is not None,
      "condition rule: old gear, fully repaired, is red and not ready, its item levels looked up without a panel open")
check(w40e.look(LEAD, "Cira Moonwhisper") == "installed" and gl40e.PR.Violation(c40e, "durability") is None,
      "condition rule: one broken item in otherwise good gear leaves Condition green: ready (durability alone made "
      "her not ready until 5 Dec 2026)")
line = w40e.prints(LEAD)[-1]
check("Not ready: Borin Stonehand (Condition 0% (min. 30%))." in line and "Cira" not in line.split("Not ready:")[1],
      "condition rule: the chat line says Condition and its minimum: " + line)
w40e.post(LEAD)
check("AllSet: Borin Stonehand: repair or replace gear (Condition 0% (min. 30%))." in [m for _, m, _ in w40e.chat],
      "condition rule: the post tells him what to do")
# The panel and the rule agree: the details panel's Condition is the rule's
gl40e.PR.ShowDetailsPanel(b40e); w40e.run(0.6)
check(w40e.details(LEAD)["rows"].get("Equipment/Condition") == "0%",
      "condition rule: the details panel shows the same Condition, 0%")
gl40e.PR.HideDetailsPanel()
# PR.WearTotals, the rule's, is PR.SlotWear's totals without the slots; a leader's minimum moves the red line for both
tw40e = gl40e.PR.WearTotals(c40e)
sw40e = gl40e.PR.SlotWear(c40e)
check(tw40e.slots is None and sw40e.slots is not None
      and (tw40e.total, tw40e.n, tw40e.empty, tw40e.reds) == (sw40e.total, sw40e.n, sw40e.empty, sw40e.reds),
      "WearTotals: the same totals as SlotWear, no slot tables (14 KB a player)")
w40e.rule(LEAD, "durability", True, 1)
check(w40e.look(LEAD, "Borin Stonehand") == "notready", "condition rule: a minimum of 1%: Borin's 0% is still below it")
w40e.rule(LEAD, "durability", False)
check(w40e.look(LEAD, "Borin Stonehand") == "installed", "condition rule off: Borin's old gear is shown, not judged")
w40e.rule(LEAD, "durability", True, 30)

# 41. Consumables: buff food, plain food and drinks that fit each player's level, counted on their own client
def food_party():
    p = party()
    # Borin, warrior, level 20: no mana, so no drinks. Bread (level 1) is too low for him, Crystal Water too high
    p[1]["contents"] = {0: {1: [3220, 3], 2: [4542, 10], 3: [1205, 5], 4: [4540, 20], 5: [118, 5], 6: [1251, 10]},
                        1: {1: [2589, 20], 2: [8079, 20]}}
    # Cira, druid, level 19: conjured water (level 5) fits, bread (level 1) doesn't; cornbread in two stacks in two bags;
    # 90001 restores health and mana, so it counts as plain food and as a drink
    p[2]["contents"] = {0: {1: [2288, 10], 2: [4540, 2], 3: [4542, 8], 4: [90001, 4]}, 1: {7: [4542, 4]}}
    return p


def food_row(w, member):
    return next((m for s_, m, _ in reversed(w.sent) if is_kind(m, "I", "food") and s_ == member), None)


w41 = World(food_party())
for n_ in ("Borin Stonehand", "Cira Moonwhisper"):
    w41.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
w41.run(4)
w41.slash(LEAD, ""); w41.run(3.5)
answer = next(m for s_, m, _ in w41.sent if is_answer(m) and s_ == "Borin Stonehand")
check("food" in fps_of(answer), "food: its fingerprint travels in the answer: " + answer)
check(food_row(w41, "Borin Stonehand").endswith(";1/1;3,10,-,0,-") and food_row(w41, "Cira Moonwhisper").endswith(";1/1;0,16,14,0,0"),
      "food: one row per player, buff food, plain food, drinks; '-' for no mana: %r"
      % [food_row(w41, "Borin Stonehand"), food_row(w41, "Cira Moonwhisper")])
check(w41.look(LEAD, "Borin Stonehand") != "notready", "food and drink make nobody not ready")
o = w41.open(LEAD, "Borin Stonehand")
check(G(o, "Consumables") == "Consumables: Buff food = 3; Plain food = 10; Good health potions = 0", "overlay: no drinks for a player without mana: %r" % G(o, "Consumables"))
o = w41.open(LEAD, "Cira Moonwhisper")
check(G(o, "Consumables") == "Consumables: Buff food = 0; Plain food = 16; Drinks = 14; Good health potions = 0; Good mana potions = 0", "overlay: Cira: %r" % G(o, "Consumables"))
o = w41.open(LEAD, LEAD)
check(G(o, "Consumables") == "Consumables: Buff food = 0; Plain food = 0; Drinks = 0; Good health potions = 0; Good mana potions = 0", "overlay: yourself, nothing in your bags: %r" % G(o, "Consumables"))
_g = G(w41.open(LEAD, "Dax Ironfoot"), "Consumables")
check(_g == "Consumables: Buff food = None; Plain food = None; Good health potions = None; Pet food = None", "no AllSet, a hunter: None: %r" % _g)
check(G(w41.open(LEAD, "Eli Dawnshade"), "Consumables") == "Consumables: Buff food = None; Plain food = None; Good health potions = None", "offline, never checked: None")
d = open_debug_panel(w41, LEAD, "Borin Stonehand")
fg = next(x for x in d["groups"] if x.startswith("Consumables"))
check(re.fullmatch(r"Consumables: Buff food = 3 · network, \d+ s ago; Plain food = 10 · network, \d+ s ago; Good health potions = 0 · network, \d+ s ago", fg) is not None,
      "debug panel: no Drinks row for a player without mana: " + fg)
d = open_debug_panel(w41, LEAD, "Cira Moonwhisper")
fg = next(x for x in d["groups"] if x.startswith("Consumables"))
check(re.fullmatch(r"Consumables: Buff food = 0 · network, \d+ s ago; Plain food = 16 · network, \d+ s ago; "
                   r"Drinks = 14 · network, \d+ s ago; Good health potions = 0 · network, \d+ s ago; "
                   r"Good mana potions = 0 · network, \d+ s ago", fg) is not None, "debug panel: five counts, each with source and age: " + fg)

# Eating: one F message, the leader asks, the row arrives; no chat line
gb41 = w41.g("Borin Stonehand")
w41.run(3)          # let the first fingerprints settle
w41.now += 200; w41.run(0)
prints = len(w41.prints(LEAD))
start = len(w41.sent)
gb41.CONTENTS[0][2][2] = 4
w41.fire("Borin Stonehand", "BAG_UPDATE_DELAYED"); w41.run(2)
sent = [m for _, m, _ in news(w41.sent[start:])]
check([kind_letter(m) for m in sent] == ["F", "K", "I"] and is_kind(sent[-1], "I", "food")
      and wire(sent[-1])[1]["part"] == "1/1" and wire(sent[-1])[1]["value"] == "3,4,-,0,-",
      "eating: one F message, the leader asks, Borin whispers the row: %r" % sent)
open_panel(w41, LEAD, "Borin Stonehand")
check(G(w41.panel(LEAD), "Consumables") == "Consumables: Buff food = 3; Plain food = 4; Good health potions = 0", "overlay: after eating")
check(len(w41.prints(LEAD)) == prints, "eating writes no chat line")

# A level-up: food that was fine is now too low (cornbread, level 15, at level 31)
w41.now += 40; w41.run(0)
w41.members[1]["level"] = 31
w41.sync_roster(frames=False)
w41.fire("Borin Stonehand", "PLAYER_LEVEL_UP", 31); w41.run(2)
check(food_row(w41, "Borin Stonehand").endswith(";1/1;3,0,-,0,-"), "level-up: plain food below the window no longer counts, buff food still does: %r"
      % food_row(w41, "Borin Stonehand"))

# An item the game hasn't loaded yet: left out and asked for, counted once the game has it
gc41 = w41.g("Cira Moonwhisper")
gc41.ITEM_DB[1205].late = True
gc41.CONTENTS[1][8] = w41.clients["Cira Moonwhisper"].table_from([1205, 6])
w41.now += 40; w41.run(0)
w41.fire("Cira Moonwhisper", "BAG_UPDATE_DELAYED"); w41.run(2)
check(food_row(w41, "Cira Moonwhisper").endswith(";1/1;0,16,14,0,0") and 1205 in list(gc41.LOAD_REQUESTS.values()),
      "an item not loaded yet is left out and asked for: %r" % food_row(w41, "Cira Moonwhisper"))
gc41.ITEM_DB[1205].late = None
w41.now += 40; w41.run(0)
w41.fire("Cira Moonwhisper", "ITEM_DATA_LOAD_RESULT", 1205, True); w41.run(2)
check(food_row(w41, "Cira Moonwhisper").endswith(";1/1;0,16,20,0,0"), "once loaded, it counts: %r" % food_row(w41, "Cira Moonwhisper"))
start = len(w41.sent)
w41.now += 40; w41.run(0)
w41.fire("Cira Moonwhisper", "ITEM_DATA_LOAD_RESULT", 4540, True); w41.run(2)
check(len(news(w41.sent[start:])) == 0, "an item load with nothing waiting reads nothing and sends nothing")

# Forever's own food (Mutton Chop, level 15, for Cira at 19): the game can give the tooltip before its "Use:" line.
# Then the item is asked for and read again, not taken for "not food" for the rest of the session.
gc41.ITEM_DB[3770].noUse = True
gc41.CONTENTS[1][9] = w41.clients["Cira Moonwhisper"].table_from([3770, 5])
gc41.PR.RefreshOwnRows("food")
check(gc41.PR.OwnRow("food").value == "0,16,20,0,0" and gc41.PR.FoodPending()
      and 3770 in list(gc41.LOAD_REQUESTS.values()),
      "food: no \"Use:\" line yet: left out, asked for again: %r" % gc41.PR.OwnRow("food").value)
gc41.ITEM_DB[3770].noUse = None
gc41.PR.RefreshOwnRows("food")
check(gc41.PR.OwnRow("food").value == "0,21,20,0,0", "food: Mutton Chop counts once its \"Use:\" line is there: %r"
      % gc41.PR.OwnRow("food").value)
# Boiled Clams (level 1) is buff food: it counts at any level (Holger, 3 Dec 2026), at 19 as at 10
gc41.CONTENTS[1][10] = w41.clients["Cira Moonwhisper"].table_from([5525, 3])
gc41.PR.RefreshOwnRows("food")
check(gc41.PR.OwnRow("food").value == "3,21,20,0,0", "food: Boiled Clams (level 1) counts as buff food at 19: %r"
      % gc41.PR.OwnRow("food").value)
orig_level = gc41.UnitLevel
gc41.UnitLevel = w41.clients["Cira Moonwhisper"].eval("function(u) if u == 'player' then return 10 end return 1 end")
gc41.PR.RefreshOwnRows("food")
check(gc41.PR.OwnRow("food").value.startswith("3,"), "food: Boiled Clams is buff food: %r" % gc41.PR.OwnRow("food").value)
# A Food & Drink item whose text never says what it restores: read 3 times over 60 s, then neither, and nothing waits
gc41.CONTENTS[1][11] = w41.clients["Cira Moonwhisper"].table_from([90002, 1])
for _ in range(3):
    gc41.PR.RefreshOwnRows("food")
check(gc41.PR.FoodPending(), "food: 3 reads within a second are not enough to give up on an item (its text may still come)")
gc41.NOW = gc41.NOW + 60
gc41.PR.RefreshOwnRows("food")
check(not gc41.PR.FoodPending(), "food: an item that restores nothing stops being asked for after 3 reads and 60 s")
gc41.CONTENTS[1][9] = None; gc41.CONTENTS[1][10] = None; gc41.CONTENTS[1][11] = None
gc41.UnitLevel = orig_level
gc41.PR.RefreshOwnRows("food")
check(gc41.PR.OwnRow("food").value == "0,16,20,0,0", "food: back as before")

# Health and mana potions (Holger, 3 Dec 2026): Consumable > Potion items whose "Use:" line restores health or mana, at
# least 10% of the player's maximum health or mana (4 Dec 2026), counted in the food row. Cira is a level 19 druid,
# 895 health and 1000 mana in the fake client.
_cc = w41.clients["Cira Moonwhisper"]
_potions = {5: [929, 3], 6: [858, 5], 7: [1710, 2], 8: [2455, 2], 9: [2456, 1], 10: [2459, 4], 11: [3382, 6],
            12: [5512, 1], 13: [2454, 3], 14: [1251, 10]}
for slot_, item_ in _potions.items():
    gc41.CONTENTS[0][slot_] = _cc.table_from(item_)
for _ in range(3):                                   # the potions that restore nothing are read 3 times, then left
    gc41.PR.RefreshOwnRows("food")
gc41.NOW = gc41.NOW + 60                             # ... once 60 s have passed
gc41.PR.RefreshOwnRows("food")
check(gc41.PR.OwnRow("food").value == "0,16,20,9,3",
      "potions: 3 Healing Potions (level 12), 5 Lesser Healing Potions (level 3, 160 of 895 health, 18%%) and a "
      "Rejuvenation Potion are health potions, 2 Minor Mana Potions and the "
      "Rejuvenation Potion mana potions; a Greater one (21) too high; Swiftness, "
      "Troll's Blood (regenerates), a Healthstone, an elixir and a bandage are no potions: %r" % gc41.PR.OwnRow("food").value)
check(not gc41.PR.FoodPending(), "potions: nothing left waiting after 3 reads and 60 s")
for slot_ in _potions:                               # out of the bags and back in: a change to announce
    gc41.CONTENTS[0][slot_] = None
gc41.PR.RefreshOwnRows("food")
for slot_, item_ in _potions.items():
    gc41.CONTENTS[0][slot_] = _cc.table_from(item_)
w41.now += 40; w41.run(0)
w41.fire("Cira Moonwhisper", "BAG_UPDATE_DELAYED"); w41.run(2)
check(food_row(w41, "Cira Moonwhisper").endswith(";1/1;0,16,20,9,3"), "potions: in the food row: %r" % food_row(w41, "Cira Moonwhisper"))
gl41 = w41.g(LEAD)
gl41.PR.detailsPanel.ShowFor(gl41.PR.detailsPanel, w41.guid("Cira Moonwhisper"))
dc = w41.details(LEAD)
check(dc["rows"]["Consumables/Good health potions"] == "9 left" and dc["rows"]["Consumables/Good mana potions"] == "3 left"
      and dc["bars"]["Consumables/Good health potions"][:2] == (5, 5) and dc["bars"]["Consumables/Good mana potions"][:2] == (3, 5),
      "potions: the leader's details panel, bars up to 5: %r" % dc["groups"])
d = open_debug_panel(w41, LEAD, "Cira Moonwhisper")
fg = next(x for x in d["groups"] if x.startswith("Consumables"))
check(re.search(r"; Good health potions = 9 · network, \d+ s ago; Good mana potions = 3 · network, \d+ s ago$", fg) is not None,
      "potions: the debug panel's counts with source and age: %r" % fg)
for slot_ in _potions:
    gc41.CONTENTS[0][slot_] = None
gc41.PR.RefreshOwnRows("food")
check(gc41.PR.OwnRow("food").value == "0,16,20,0,0", "potions: back as before")

# The game hides the mana value (secret): the class decides
gb41.MANA_SECRET = True
gb41.PR.RefreshOwnRows("food")
check(gb41.PR.OwnRow("food").value.endswith(",-"), "secret mana: a warrior still sends no drinks")

# A German client (deDE): the same counts from the game's German text, quoted from the Forever 1.60.1 client's items.
# Cira, druid: at level 10 bread (1), fresh water (5) and a Minor Healing Potion (1) fit. At level 45 Clamlette Surprise (buff food, 40), Conjured Sparkling Water (45) and a Greater Mana
# Potion (31) fit, the bread, water and healing potion are too low.
p_de = party()[:3]
p_de[2]["locale"] = "deDE"
p_de[2]["contents"] = {0: {1: [4540, 6], 2: [2288, 8], 3: [118, 2], 4: [5512, 1], 5: [90003, 3], 6: [8078, 12],
                           7: [6149, 4]}}
w_de = World(p_de)
g_de = w_de.g("Cira Moonwhisper")
_lvl = w_de.clients["Cira Moonwhisper"].eval("function(l) return function(u) if u == 'player' then return l end "
                                              "return 1 end end")
g_de.UnitLevel = _lvl(10)
g_de.PR.RefreshOwnRows("food")
check(g_de.PR.OwnRow("food").value == "0,6,8,2,0",
      "German client at level 10: Zähes Brot is plain food, frisches Wasser a drink, Schwacher Heiltrank a health "
      "potion, a Healthstone filed as a potion none (by its item ID, whatever its German name): %r" % g_de.PR.OwnRow("food").value)
check(sorted(k for k, _ in w_de.g("Cira Moonwhisper").AllSet.HEALTHSTONES.items()) ==
      [5509, 5510, 5511, 5512, 9421, 19004, 19005, 19006, 19007, 19008, 19009, 19010, 19011, 19012, 19013],
      "Healthstones: every rank and both Improved Healthstone versions, by item ID")
g_de.UnitLevel = _lvl(45)
g_de.PR.RefreshOwnRows("food")
check(g_de.PR.OwnRow("food").value == "3,0,12,0,4",
      "German client at level 45: Muschelette Surprise (\"werdet Ihr satt\") is buff food, Sprudelwasser a drink, "
      "Großer Manatrank a mana potion (\"Stellt ... Mana wieder her\"): %r" % g_de.PR.OwnRow("food").value)
g_de.UnitLevel = _lvl(10)
w_de.fire("Cira Moonwhisper", "PLAYER_ENTERING_WORLD", True, False); w_de.run(4)
w_de.slash(LEAD, ""); w_de.run(3.5)
check(food_row(w_de, "Cira Moonwhisper").endswith(";0,6,8,2,0"),
      "German client: the row on the wire is the same numbers an English client sends: %r"
      % food_row(w_de, "Cira Moonwhisper"))
_o = w_de.open(LEAD, "Cira Moonwhisper")
check((V(_o, "Consumables/Plain food"), V(_o, "Consumables/Drinks"), V(_o, "Consumables/Good health potions"))
      == ("6", "8", "2"), "an English leader sees a German player's counts: %r" % G(_o, "Consumables"))
# Holger, 4 Dec 2026: a level 30 druid on a German client had 2 Geringer Manatrank (Lesser Mana Potion), Mana potions
# said 0 and its tooltip None. At login every item that loads reads the bags again, three times within a second, before
# the potion's "Use:" text was there, and the potion was taken for no potion for the rest of the session. Now it is
# read again every 5 s, also with no event, and given up on only after 60 s.
p_mp = party()[:3]
p_mp[2]["locale"] = "deDE"
p_mp[2]["contents"] = {0: {1: [3385, 2]}}
w_mp = World(p_mp)
g_mp = w_mp.g("Cira Moonwhisper")
g_mp.UnitLevel = w_mp.clients["Cira Moonwhisper"].eval("function(u) if u == 'player' then return 30 end return 1 end")
g_mp.ITEM_DB[3385].noUse = True
w_mp.fire("Cira Moonwhisper", "BAG_UPDATE_DELAYED"); w_mp.run(1.5)   # login: the bags are read
for id_ in (4540, 2288, 118):                            # other items loading: each one reads the bags again
    w_mp.fire("Cira Moonwhisper", "ITEM_DATA_LOAD_RESULT", id_, True); w_mp.run(1.5)
check(g_mp.PR.OwnRow("food").value == "0,0,0,0,0" and g_mp.PR.FoodPending(),
      "German Geringer Manatrank without its \"Use:\" text yet: not counted, still waiting: %r" % g_mp.PR.OwnRow("food").value)
g_mp.ITEM_DB[3385].noUse = None                          # the text arrives, with no event of its own
w_mp.run(40)
check(g_mp.PR.OwnRow("food").value == "0,0,0,0,2" and g_mp.PR.OwnRow("foodList").value == "3385:2:m:32"
      and not g_mp.PR.FoodPending(),
      "German Geringer Manatrank: counted once its text is there, read again by itself (\"Stellt 280 bis 360 Punkt(e) "
      "Mana wieder her\", 320 of 1000 mana): %r %r" % (g_mp.PR.OwnRow("food").value, g_mp.PR.OwnRow("foodList").value))
w_mp.slash(LEAD, ""); w_mp.run(3.5)
check(food_row(w_mp, "Cira Moonwhisper").endswith(";0,0,0,0,2"), "German mana potions: the leader hears 2: %r"
      % food_row(w_mp, "Cira Moonwhisper"))
# An item whose text never comes: read again every 5 s, given up after 60 s, then no more reads
g_mp.ITEM_DB[3385].noUse = True
g_mp.CONTENTS[0][2] = w_mp.clients["Cira Moonwhisper"].table_from([3770, 4])
g_mp.ITEM_DB[3770].noUse = True
w_mp.fire("Cira Moonwhisper", "BAG_UPDATE_DELAYED"); w_mp.run(90)
check(not g_mp.PR.FoodPending(), "an item whose text never comes is given up after 60 s")
w_mp.run(120)
check(not g_mp.PR.FoodPending(), "and nothing is read again for it afterwards")
g_mp.ITEM_DB[3770].noUse = None
_de_words = w_de.clients["Cira Moonwhisper"].eval("AllSet.TOOLTIP_WORDS.deDE.wellFed")
check(not g_de.string.find("ein sattel aus leder", _de_words) and g_de.string.find("werdet ihr satt und", _de_words),
      "German buff food: \"satt\" as a whole word, not inside \"Sattel\"")

# No tooltip API, a client in a language without tooltip words (French), an AllSet without the item
p42 = party()[:3]
p42[2]["locale"] = "frFR"
w42 = World(p42)
w42.clients["Borin Stonehand"].execute("C_TooltipInfo = nil")
w42.slash(LEAD, ""); w42.run(3.5)
w42.g(LEAD).PR.ShowDebugPanel(w42.guid(LEAD))
cache = w42.cache(LEAD)
check(re.search(r"\[Unknown values\]; (Borin Stonehand = food · the game has no API for it; "
                r"Cira Moonwhisper = food · game not in English or German|Cira Moonwhisper = food · game not in English or German; "
                r"Borin Stonehand = food · the game has no API for it); \[Most read keys\]", cache) is not None,
      "panel: Cache: one row per unknown value: the player, the key and why: " + cache)
w42.g(LEAD).PR.HideDebugPanel()
check(V(w42.open(LEAD, "Borin Stonehand"), "Consumables/Buff food") == "Unknown, the game didn't say"
      and V(w42.open(LEAD, "Cira Moonwhisper"), "Consumables/Buff food") == "Unknown, the game didn't say",
      "no tooltip API, or a client not in English or German: Unknown")
fg = next(x for x in open_debug_panel(w42, LEAD, "Cira Moonwhisper")["groups"] if x.startswith("Consumables"))
check(fg.startswith("Consumables: Buff food = Unknown, the game didn't say · network, "), "debug panel: unknown: " + fg)
w43 = World(party()[:3])
w43.clients["Borin Stonehand"].execute("AllSet.ITEMS[6] = nil; AllSet.ITEM_BY_NAME.food = nil")
w43.slash(LEAD, ""); w43.run(3.5)
check(G(w43.open(LEAD, "Borin Stonehand"), "Consumables") == "Consumables: Buff food = Unknown, older AllSet; Plain food = Unknown, older AllSet; Good health potions = Unknown, older AllSet", "an AllSet without food: Unknown, older AllSet")
fg = next(x for x in open_debug_panel(w43, LEAD, "Borin Stonehand")["groups"] if x.startswith("Consumables"))
check(fg == "Consumables: Buff food = Unknown, older AllSet; Plain food = Unknown, older AllSet; Good health potions = Unknown, older AllSet", "debug panel: older AllSet: " + fg)

# 42. The minimap button: shows AllSet is loaded, a click opens your own panel, drag moves it, /allset minimap off hides it
p37b = party()[:3]
p37b[0]["character_button"] = True      # the character sheet button is off by default
w37 = World(p37b)
g37 = w37.g(LEAD)
mb = g37.PR.MinimapButton()
check(mb is not None and mb.IsShown(mb) and w37.clients[LEAD].eval("PR.MinimapButton().parent == Minimap"), "minimap: the button is on the minimap after login")
check(saved(g37, "minimapAngle") is None and saved(g37, "minimapHidden") is None, "minimap: nothing saved until the button is moved or hidden")
mb.sc.OnEnter(mb)
check(list(g37.GameTooltip.lines.values()) == ["AllSet", "Click: your details panel", "Drag: move around the minimap"],
      "minimap: tooltip: %r" % list(g37.GameTooltip.lines.values()))
g37.AllSet_OnAddonCompartmentEnter(None, None)
check(list(g37.GameTooltip.lines.values()) == ["AllSet", "Click: check who in the group has AllSet"],
      "minimap: the add-on menu's tooltip has no drag line: %r" % list(g37.GameTooltip.lines.values()))
sent37 = len(w37.sent)
mb.sc.OnClick(mb, "LeftButton")
w37.deliver(); w37.run(4)
check(w37.details(LEAD)["name"] == LEAD and w37.panel(LEAD) is None and len(w37.sent) == sent37
      and w37.last(LEAD) is None, "minimap: a click opens your own details panel only and checks nothing")
g37.AllSet_OnAddonCompartmentClick()
w37.deliver(); w37.run(4)
lst = w37.last(LEAD)
check(lst is not None and lst["installed"] == 3, "the add-on menu still checks the group like /allset: %r" % (lst,))
# Drag: the cursor straight above the minimap's centre (1000, 700) puts the button at the top
mb.sc.OnDragStart(mb)
g37.CURSOR_X, g37.CURSOR_Y = 1000, 900
mb.sc.OnUpdate(mb, 0.02)
mb.sc.OnDragStop(mb)
check(saved(g37, "minimapAngle") == 90 and mb.sc.OnUpdate is None, "minimap: dragging saves the angle (%r)" % saved(g37, "minimapAngle"))
off = lambda a, shape=None: tuple(round(v, 1) for v in g37.PR.MinimapButtonOffset(a, 140, 140, shape))
check(off(90) == (0, 80) and off(180) == (-80, 0) and off(45) == (56.6, 56.6),
      "minimap: on the edge of a round minimap: %r %r %r" % (off(90), off(180), off(45)))
check(off(45, "SQUARE") == (75, 75) and off(90, "SQUARE") == (0, 75), "minimap: along the edge of a square minimap")
g37.PR.SetMinimapButton(False)
check(not mb.IsShown(mb) and saved(g37, "minimapHidden"), "minimap hidden (by the config UI to come): hidden and saved")
w37.fire(LEAD, "PLAYER_LOGIN")
check(not mb.IsShown(mb), "minimap hidden: stays hidden after a reload")
g37.PR.SetMinimapButton(True)
check(mb.IsShown(mb) and saved(g37, "minimapHidden") is None and saved(g37, "minimapAngle") == 90,
      "minimap shown: again where it was")

# 42b. The character sheet: an AllSet button at the bottom left of the paper doll (across from Pawn's at the bottom
# right); a click opens your own details panel next to the character window, and checks nothing
wdf = World([dict(name=SOLO, cls="MAGE", addon=True, level=20)])
check(wdf.g(SOLO).PR.CharacterButton() is None and wdf.g(SOLO).AllSetCharacterButton is None
      and True,
      "character sheet: no AllSet button by default (the side tab opens the panel), no error")
wdf.g(SOLO).PR.SetSetting("characterButton", True)
wdf.g(SOLO).PR.UpdateCharacterButton()
check(wdf.g(SOLO).PR.CharacterButton() is not None, "character sheet: the button is made when characterButton is saved as true")
cb = g37.PR.CharacterButton()
check(cb is not None and w37.clients[LEAD].eval("AllSetCharacterButton.parent == PaperDollItemsFrame"),
      "character sheet: the button is on the frame of the item slots, above Forever's character model, after login")
check(cb.point == "TOPLEFT" and w37.clients[LEAD].eval("AllSetCharacterButton.rel == CharacterWristSlot")
      and cb.relPoint == "BOTTOMLEFT" and cb.x == -6 and cb.y == -18 and cb.h == 24,
      "character sheet: bottom left, below the left slot column, where Pawn's goes on the left, as tall as Pawn's")
wpd = World([dict(name=SOLO, cls="MAGE", addon=True, level=20, character_button=True, no_items_frame=True)])
check(wpd.clients[SOLO].eval("AllSetCharacterButton.parent == PaperDollFrame"),
      "character sheet: on the paper doll itself when the game has no frame for the item slots")
check(cb.icon.tex == "Interface\\AddOns\\AllSet\\Media\\AllSet" and cb.label.text == "AllSet" and cb.w >= 48,
      "character sheet: AllSet's icon and its name, wide enough for both")
cb.sc.OnEnter(cb)
check(list(g37.GameTooltip.lines.values()) == ["AllSet", "Click: your details panel"],
      "character sheet: tooltip: %r" % list(g37.GameTooltip.lines.values()))
g37.PR.HideDetailsPanel()
g37.PR.SetSetting("detailsPos", None)
sent37 = len(w37.sent)
g37.NOW = w37.now
cb.sc.OnClick(cb, "LeftButton")
w37.deliver(); w37.run(4)
dp37 = g37.AllSetDetailsPanel
check(w37.details(LEAD)["name"] == LEAD and len(w37.sent) == sent37 and w37.panel(LEAD) is None,
      "character sheet: a click opens your own details panel only and checks nothing")
check(dp37.point == "TOPLEFT" and w37.clients[LEAD].eval("AllSetDetailsPanel.rel == CharacterFrame.ModeTabs")
      and dp37.relPoint == "TOPRIGHT", "character sheet: the details panel opens right of the character window's side tabs")
w37.clients[LEAD].execute("CB_BEFORE = PR.CharacterButton()")
w37.fire(LEAD, "PLAYER_LOGIN")
check(w37.clients[LEAD].eval("PR.CharacterButton() == CB_BEFORE"), "character sheet: one button, not a new one per login")
wcs = World([dict(name=SOLO, cls="MAGE", addon=True, level=20, character_button=True, no_character_sheet=True)])
check(wcs.g(SOLO).PR.CharacterButton() is None and wcs.g(SOLO).AllSetCharacterButton is None,
      "character sheet: a client without it gets no button and no error")
wnt = World([dict(name=SOLO, cls="MAGE", addon=True, level=20, character_button=True, side_tabs=0)])
bnt = wnt.g(SOLO).PR.CharacterButton()
bnt.sc.OnClick(bnt, "LeftButton")
check(wnt.clients[SOLO].eval("AllSetDetailsPanel.rel == CharacterFrame"),
      "character sheet: without side tabs, the details panel opens right of the character window")

# 42c. AllSet's side tab on the character window, below Forever's side tabs (it showed there in 0.78-alpha; 0.79-alpha
# removed it on a self-test that looked for Buttons and found none of Forever's tabs, which are plain Frames; back on
# Holger's word, 4 Dec 2026: "BRING IT BACK"). A click opens your own details panel and lights the tab
_toc = open(os.path.join(ADDON_DIR, "AllSet.toc")).read().split("\n")
check("CharacterTab.lua" in _toc and _toc.index("CharacterTab.lua") > _toc.index("CharacterButton.lua"),
      "character tab: CharacterTab.lua is loaded, after CharacterButton.lua")
c37 = w37.clients[LEAD]
check(len(list(g37.PR.CharacterSideTabs(g37.CharacterFrame).values())) == 6
      and c37.eval("PR.CharacterSideTabs(CharacterFrame)[1] == CharacterFrame.ModeTabs.Tabs[1]")
      and c37.eval("PR.CharacterSideTabs(CharacterFrame)[6] == CharacterFrame.ModeTabs.Tabs[6]"),
      "character tab: Forever's six side tabs (Frames that take clicks, not Buttons) found, top to bottom")
check(g37.PR.CharacterTab() is None and g37.AllSetCharacterTab is None, "character tab: made only when the window first opens")
c37.execute("CharacterFrame.sc.OnShow(CharacterFrame)")
ct = g37.PR.CharacterTab()
check(ct is not None and c37.eval("AllSetCharacterTab.parent == CharacterFrame") and ct.w == 44 and ct.h == 50
      and ct.level > c37.eval("CharacterFrame:GetFrameLevel()"),
      "character tab: as big as Forever's side tabs (44 x 50, not 32 px; Holger, 4 Dec 2026), on the character window "
      "(not in the tabs' clipping column), above it")
check(ct.point == "TOPLEFT" and c37.eval("AllSetCharacterTab.rel == CharacterFrame.ModeTabs.Tabs[6]")
      and ct.relPoint == "BOTTOMLEFT" and ct.x == 0 and ct.y == -2,
      "character tab: below the last side tab, 2 px apart like them")
check(ct.bg.atlasName == "common-sidetab" and ct.selected.atlasName == "common-sidetab-selected"
      and ct.hover.atlasName == "common-sidetab-hover" and ct.hover.layer == "HIGHLIGHT"
      and ct.mask.atlasName == "common-sidetab-mask" and c37.eval("AllSetCharacterTab.icon.mask == AllSetCharacterTab.mask")
      and c37.eval("rawget(AllSetCharacterTab, 'highlight') == nil and rawget(AllSetCharacterTab, 'checkedTex') == nil"),
      "character tab: Forever's side tab art (background, selected, hover), AllSet's icon cut by its mask")
check(ct.icon.tex == "Interface\\AddOns\\AllSet\\Media\\AllSet" and ct.icon.w == 50 and ct.icon.h == 50
      and ct.icon.point == "CENTER" and ct.icon.x == -3 and ct.icon.y == 0 and abs(ct.icon.tcL - 0.03125) < 1e-9
      and abs(ct.icon.tcB - 0.96875) < 1e-9,
      "character tab: the icon inset like Forever's: 50 px, its edge trimmed, 3 px left of the centre")
ct.sc.OnMouseDown(ct, "LeftButton")
_pressed = (ct.icon.x, ct.icon.y)
ct.sc.OnMouseUp(ct, "LeftButton")
check(_pressed == (-2, -1) and (ct.icon.x, ct.icon.y) == (-3, 0), "character tab: the icon moves 1 px while pressed, like theirs")
check(len(list(g37.PR.CharacterSideTabs(g37.CharacterFrame).values())) == 6, "character tab: its own tab isn't taken for a side tab")
ct.sc.OnEnter(ct)
check(list(g37.GameTooltip.lines.values()) == ["AllSet"], "character tab: tooltip")
g37.PR.HideDetailsPanel()
sent37 = len(w37.sent)
ct.sc.OnClick(ct, "LeftButton")
dp37 = g37.AllSetDetailsPanel
check(dp37.IsShown(dp37) and w37.details(LEAD)["name"] == LEAD and ct.checked and ct.selected.shown and len(w37.sent) == sent37,
      "character tab: a click opens your own details panel, lights the tab and sends nothing")
check(dp37.point == "TOPLEFT" and c37.eval("AllSetDetailsPanel.rel == CharacterFrame.ModeTabs") and dp37.relPoint == "TOPRIGHT",
      "character tab: the panel opens right of the side tabs, where the character sheet button opens it")
ct.sc.OnClick(ct, "LeftButton")
check(not dp37.IsShown(dp37) and not ct.checked and not ct.selected.shown, "character tab: a second click closes it and the tab goes dark")
g37.PR.ShowOwnDetailsPanel(None, False)
ct.sc.OnUpdate(ct, 0.6)
check(ct.checked and ct.selected.shown, "character tab: lit while your panel is open, however it was opened")
check(ct.selected.layer == "OVERLAY" and ct.selected.atlasName == "common-sidetab-selected" and ct.icon.layer == "ARTWORK"
      and c37.eval("AllSetCharacterTab:GetCheckedTexture() == nil"),
      "character tab: lit, only the game's selected frame shows over the icon (no checked texture: it went black, "
      "Holger, 4 Dec 2026)")
# The fake client doesn't run OnShow/OnHide on Show/Hide (the game does): run them as it would
g37.PR.HideDetailsPanel()
dp37.sc.OnHide(dp37)
check(not ct.checked and not ct.selected.shown, "character tab: dark in the same frame the panel closes (no poll)")
g37.PR.ShowOwnDetailsPanel(None, False)
dp37.sc.OnShow(dp37)
check(ct.checked and ct.selected.shown, "character tab: lit in the same frame the panel opens (no poll)")
g37.PR.HideDetailsPanel()
ct.sc.OnUpdate(ct, 0.6)
check(not ct.checked, "character tab: dark once it is closed")
# A side tab added while the window is open (a level-up): AllSet's tab moves below it on its next look, no reopening
c37.execute("CharacterFrame.ModeTabs.Tabs[6]:Hide()")
ct.sc.OnUpdate(ct, 0.6)
check(c37.eval("AllSetCharacterTab.rel == CharacterFrame.ModeTabs.Tabs[5]"),
      "character tab: a side tab that went away: the tab moves up under the last one shown, window still open")
c37.execute("CharacterFrame.ModeTabs.Tabs[6]:Show()")
ct.sc.OnUpdate(ct, 0.6)
check(c37.eval("AllSetCharacterTab.rel == CharacterFrame.ModeTabs.Tabs[6]"),
      "character tab: a side tab added: the tab moves below it, window still open")
# A tab hidden (Honor before it's earned) isn't one; placed again each time the window opens and a frame later
c37.execute("CharacterFrame.ModeTabs.Tabs[6]:Hide(); CharacterFrame.sc.OnShow(CharacterFrame)")
check(c37.eval("AllSetCharacterTab.rel == CharacterFrame.ModeTabs.Tabs[5]") and c37.eval("PR.CharacterTab() == AllSetCharacterTab"),
      "character tab: below the last side tab shown, still one tab")
w37.run(1)
c37.execute("CharacterFrame.ModeTabs.Tabs[6]:Show(); CharacterFrame.sc.OnShow(CharacterFrame)")
check(c37.eval("AllSetCharacterTab.rel == CharacterFrame.ModeTabs.Tabs[6]"), "character tab: below the sixth again once it shows")
check(len(list(g37.GAME_WINDOW_CALLS.values())) == 0 and c37.eval("rawget(CharacterFrame, 'hides') or 0") == 0,
      "character tab: never opens or closes the character window")
# No side tabs: it waits a frame for them to be laid out, then sits low on the window's right edge
w0t = World([dict(name=SOLO, cls="MAGE", addon=True, level=20, character_button=True, side_tabs=0)])
c0t = w0t.clients[SOLO]
c0t.execute("CharacterFrame.sc.OnShow(CharacterFrame)")
check(w0t.g(SOLO).PR.CharacterTab() is None, "character tab: no side tabs yet: it waits a frame for them")
w0t.run(1)
t0 = w0t.g(SOLO).PR.CharacterTab()
check(t0 is not None and t0.point == "BOTTOMLEFT" and c0t.eval("AllSetCharacterTab.rel == CharacterFrame")
      and t0.relPoint == "BOTTOMRIGHT" and t0.x == 0 and t0.y == 36,
      "character tab: no side tabs at all: low on the window's right edge")
check(t0.w == 32 and t0.h == 32 and t0.bg.tex == "Interface\\SpellBook\\SpellBook-SkillLineTab" and t0.bg.y == 11
      and t0.highlight is not None and t0.checkedTex is not None and t0.checkedTex.blend == "ADD"
      and t0.checkedTex.layer == "OVERLAY" and t0.checkedTex.tex == "Interface\\Buttons\\CheckButtonHilight" and c0t.eval("rawget(AllSetCharacterTab, 'selected') == nil"),
      "character tab: no side tabs to copy: the classic 32 px side tab with its highlight and lit look, the lit look "
      "added onto the icon (as a plain checked texture it drew a black square over it, Holger, 4 Dec 2026)")

# 42d. The game's windows are the player's to open and close (Holger in game, 4 Dec 2026: the self-test's ToggleCharacter
# ran the character window's OnShow and OnHide tainted by AllSet, and the game's health text failed on a secret value,
# then again on every close until a reload). No AllSet file calls the functions that show or hide them
_lua = [f for f in os.listdir(ADDON_DIR) if f.endswith(".lua")]
_calls = [(f, m.group(0)) for f in _lua for m in re.finditer(
    r"\b(ToggleCharacter|ShowUIPanel|HideUIPanel|ToggleFrame|ToggleGameMenu)\s*\(|\bCharacterFrame\s*:\s*(Show|Hide|SetShown)\b",
    re.sub(r"--[^\n]*", "", open(os.path.join(ADDON_DIR, f)).read()))]
check(_lua and not _calls, "taint: no AllSet file opens or closes the game's windows %r" % _calls)


# 44. Hunter pet food: what the hunter's pet eats and still likes, in the Consumables branch
def pet_party():
    p = party()[:4]
    p[3].update(addon=True, level=40, pet=(40, ["Meat", "Fish"]))
    # Boar meat (item level 7) is too far below a level 40 pet; sausage (25, Meat) and trout (45, Fish) count, bread
    # isn't in the diet
    p[3]["contents"] = {0: {1: [769, 20], 2: [3220, 5], 3: [4542, 10]}, 1: {4: [8365, 8]}}
    return p


w44 = World(pet_party())
for n_ in w44.clients:
    w44.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
w44.run(4)
w44.slash(LEAD, ""); w44.run(3.5)
answers = {s_: m for s_, m, _ in w44.sent if is_answer(m)}
check(fps_of(answers["Dax Ironfoot"]).get("petFood") == "13" and all("petFood" not in fps_of(m) for s_, m in answers.items() if s_ != "Dax Ironfoot"),
      "pet food: inline in a hunter's answer only: %r" % sorted(answers.values()))
check(not any(is_kind(m, "K", "petFood") for _, m, _ in w44.sent), "pet food: inline, nobody asks for it")
o = w44.open(LEAD, "Dax Ironfoot")
check(G(o, "Consumables") == "Consumables: Buff food = 5; Plain food = 0; Drinks = 0; Good health potions = 0; Good mana potions = 0; Pet food = 13", "overlay: pet food last on the food line: %r" % G(o, "Consumables"))
check(G(w44.open(LEAD, "Borin Stonehand"), "Consumables") == "Consumables: Buff food = 0; Plain food = 0; Good health potions = 0", "overlay: no pet food for other classes")
d = open_debug_panel(w44, LEAD, "Dax Ironfoot")
fg = next(x for x in d["groups"] if x.startswith("Consumables"))
check(re.fullmatch(r"Consumables: Buff food = 5 · network, \d+ s ago; Plain food = 0 · network, \d+ s ago; "
                   r"Drinks = 0 · network, \d+ s ago; Good health potions = 0 · network, \d+ s ago; "
                   r"Good mana potions = 0 · network, \d+ s ago; Pet food = 13 · network, \d+ s ago", fg) is not None,
      "debug panel: Pet food in the Consumables branch: " + fg)
open_debug_panel(w44, LEAD, "Borin Stonehand")
d = w44.panel(LEAD)
check("Players in sync = 4 of 4;" in w44.cache(LEAD)
      and "Pet food" not in next(x for x in d["groups"] if x.startswith("Consumables")),
      "debug panel: not a hunter: no Pet food row, not sent: %r" % w44.cache(LEAD))

# The pet goes away: no pet out. One F message, nothing asked, no chat line
gd44 = w44.g("Dax Ironfoot")
w44.run(3)          # let the first fingerprints settle
w44.now += 200; w44.run(0)
prints = len(w44.prints(LEAD))
start = len(w44.sent)
gd44.PET = None
w44.fire("Dax Ironfoot", "UNIT_PET", "player"); w44.run(2)
sent = [m for _, m, _ in w44.sent[start:]]
check(len(sent) == 1 and is_kind(sent[0], "F") and fps_of(sent[0]).get("petFood") == "-", "pet dismissed: one F message: %r" % sent)
open_panel(w44, LEAD, "Dax Ironfoot")
check(G(w44.panel(LEAD), "Consumables") == "Consumables: Buff food = 5; Plain food = 0; Drinks = 0; Good health potions = 0; Good mana potions = 0; Pet food = No pet out" and len(w44.prints(LEAD)) == prints,
      "overlay: no pet out, no chat line")
# Another pet that eats bread: the game's answer per item is asked again for the new diet
w44.now += 40; w44.run(0)
gd44.PET = w44.clients["Dax Ironfoot"].table_from({"level": 40, "diet": w44.clients["Dax Ironfoot"].table_from(["Bread"])})
w44.fire("Dax Ironfoot", "UNIT_PET", "player"); w44.run(2)
check(gd44.PR.OwnRow("petFood").value == "10", "a new pet with another diet: bread counts now (%s)" % gd44.PR.OwnRow("petFood").value)
# The pet levels up past the cornbread
w44.now += 40; w44.run(0)
gd44.PET.level = 46
w44.fire("Dax Ironfoot", "UNIT_LEVEL", "pet"); w44.run(2)
check(gd44.PR.OwnRow("petFood").value == "0", "pet level 46: item level 25 is too far below (%s)" % gd44.PR.OwnRow("petFood").value)
# Other units' pets and levels change nothing
start = len(w44.sent)
w44.now += 40; w44.run(0)
w44.fire("Dax Ironfoot", "UNIT_PET", "party1"); w44.fire("Dax Ironfoot", "UNIT_LEVEL", "party2"); w44.run(2)
check(len(w44.sent) == start and gd44.PR.OwnRow("petFood").value == "0", "another player's pet changes nothing")

# No pet API, an AllSet without the item
p45 = pet_party()
p45[3]["no_pet_api"] = True
w45 = World(p45)
w45.slash(LEAD, ""); w45.run(3.5)
check(G(w45.open(LEAD, "Dax Ironfoot"), "Consumables") == "Consumables: Buff food = 5; Plain food = 0; Drinks = 0; Good health potions = 0; Good mana potions = 0; Pet food = Unknown, the game didn't say", "no pet API: unknown")
fg = next(x for x in open_debug_panel(w45, LEAD, "Dax Ironfoot")["groups"] if x.startswith("Consumables"))
check(re.search(r"Pet food = Unknown, the game didn't say · network, \d+ s ago$", fg) is not None, "debug panel: " + fg)
w46 = World(pet_party())
w46.clients["Dax Ironfoot"].execute("AllSet.ITEMS[7] = nil; AllSet.ITEM_BY_NAME.petFood = nil")
w46.slash(LEAD, ""); w46.run(3.5)
check(G(w46.open(LEAD, "Dax Ironfoot"), "Consumables") == "Consumables: Buff food = 5; Plain food = 0; Drinks = 0; Good health potions = 0; Good mana potions = 0; Pet food = Unknown, older AllSet",
      "an AllSet without pet food: unknown, older AllSet")
fg = next(x for x in open_debug_panel(w46, LEAD, "Dax Ironfoot")["groups"] if x.startswith("Consumables"))
check(fg.endswith("; Pet food = Unknown, older AllSet"), "debug panel: older AllSet: " + fg)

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

# ---------------------------------------------------------------------------
# 47. The details panel: what a player needs to know, from the cache, without sources, ages or versions. The minimap
# button opens it left of the debug panel; each is dragged on its own.
# ---------------------------------------------------------------------------
def details_party():
    p = party()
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


w47 = World(details_party())
for n_ in (LEAD, "Borin Stonehand"):
    w47.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
w47.run(4)
w47.slash(LEAD, ""); w47.run(3.5)
g47 = w47.g(LEAD)
o = click_minimap(w47, LEAD)
dp = w47.details(LEAD)
check(o is not None and dp is not None, "details: the minimap button opens your details panel")
# The header of the game's character windows (Holger, 3 Dec 2026): the name in gold, "Level 21 Paladin" with the class
# in its class colour, the location below; no Player category
check(dp["title"] == LEAD and dp["name"] == LEAD and dp["titleColor"] == (1, 0.82, 0),
      "details: the name alone in gold: %r" % dp["title"])
check(dp["sub1"] == "Level 21 |c%s%s|r" % (g47.RAID_CLASS_COLORS["PALADIN"].colorStr, "Paladin")
      and dp["sub2"] == "Westfall", "details: level and class, then the location: %r %r" % (dp["sub1"], dp["sub2"]))
check(not g47.AllSetDetailsPanel.stripe.shown and w47.clients[LEAD].eval("rawget(AllSetDetailsPanel, 'brand') == nil"),
      "details: no class stripe, no AllSet tag in the corner (Holger, 3 Dec 2026)")
check(g47.AllSetDetailsPanel.portrait.portraitUnit == "player", "details: the portrait: the player's face")
DETAILS = ["AddOns", "Talents", "Bags", "Consumables", "Equipment"]
check([x.split(":")[0] for x in dp["groups"]] == DETAILS, "details: five categories in order, AddOns on top (Holger, "
      "4 Dec 2026): %r" % dp["groups"])
check(dp["groups"][0] == "AddOns: Required = 1 / 1; Others = None",
      "details: AllSet alone, nothing else required: Required 1 / 1, no others: %r" % dp["groups"][0])
check(dp["groups"][1] == "Talents: Unspent talent points = None; Last class trainer visit = Unknown; "
      "Spells to learn = Unknown; Weapon skills = 0 / 7" and dp["textColors"].get("Talents/Unspent talent points") == (0.25, 0.9, 0.25),
      "details: no unspent talent points: None, in green: %r" % dp["groups"][1])
check(dp["icons"] == {}, "details: no status icons, the colours say it (Holger, 3 Dec 2026): %r" % dp["icons"])
check(dp["groups"][2] == "Bags: Bags = 12 / 36 free; Reagent Bag = 4 / 6 free",
      "details: Bags: free / all slots, bag space only: " + dp["groups"][2])
# Consumables (Holger, 3 Dec 2026): food, drinks and potions together, the game's own word for them
check(dp["groups"][3] == "Consumables: Buff food = 51 left; Plain food = 10 left; Drinks = 0 left; "
      "Good health potions = 2 left; Good mana potions = 13 left",
      "details: Consumables: buff food, plain food, drinks, health and mana potions left: " + dp["groups"][3])
GREEN, YELLOW, RED = (0.50, 0.74, 0.29), (0.90, 0.72, 0.20), (0.80, 0.22, 0.18)
check({k: v for k, v in dp["bars"].items() if not k.startswith("Equipment/")} == {"Bags/Bags": (24, 36, YELLOW), "Bags/Reagent Bag": (2, 6, GREEN),
                     "Consumables/Buff food": (20, 20, GREEN), "Consumables/Plain food": (10, 20, GREEN),
                     "Consumables/Drinks": (0, 20, RED), "Consumables/Good health potions": (2, 5, YELLOW),
                     "Consumables/Good mana potions": (5, 5, GREEN), "AddOns/Required": (1, 1, GREEN),
                     "AddOns/Others": (1, 1, (0.45, 0.45, 0.45)),
                     "Talents/Weapon skills": (0, 7, GREEN)},     # Others: a full grey bar, no target (4 Dec 2026)
      "details: a fuller bar is a fuller bag (Holger's user test, 3 Dec 2026): bags filled by used slots, the text "
      "still the free ones; buff food, plain food and drinks by what is left up to 20, potions up to 5: %r" % dp["bars"])
# The colours come from grades (Grades.lua, the rules layer); the panel only turns good, warn, bad into green, yellow, red
GRADE_RGB = {"good": GREEN, "warn": YELLOW, "bad": RED}
pc = lambda n: g47.PR.Grade("potions", n)
check([pc(n) for n in (0, 1, 2, 3, 5, 9)] == ["bad", "warn", "warn", "good", "good", "good"],
      "grades: potions: bad at none, warn at 1 or 2, good from 3")
# Plain food counts the buff food toward its colour (Holger's pick A, 5 Dec 2026: every buff food heals too, and a
# player with plenty of it may live on it alone): a striped tail after the fill, the text still the plain food
check(dp["tails"] == {"Consumables/Plain food": 51}, "details: Plain food's bar has the buff food as its tail, no other "
      "bar has one: %r" % dp["tails"])
sc = lambda n: g47.PR.Grade("supply", n)
check([sc(n) for n in (0, 4, 5, 9, 10, 51)] == ["bad", "bad", "warn", "warn", "good", "good"],
      "grades: buff food, plain food and drinks: bad below 5, warn below 10, good from 10")
fc = lambda u, t: g47.PR.Grade("bags", u, t)
check([fc(u, 100) for u in (0, 60, 61, 79, 80, 100)] == ["good", "good", "warn", "warn", "bad", "bad"]
      and fc(0, 0) == "good" and fc(3, 5) == "good" and fc(4, 5) == "bad",
      "grades: bags good up to 60% full, warn below 80%, bad from 80%")
# The UI works with no rules (the layer rule): without grades every bar is neutral grey, every value white, no scale
_c47 = w47.clients[LEAD]
# (taking the file out while the panel is open changes no state, so the panel is redrawn by hand, as opening it does)
_c47.execute("_G.SAVED_GRADE, _G.SAVED_SCALE = PR.Grade, PR.GradeScale; PR.Grade, PR.GradeScale = nil, nil; "
             "PR.detailsPanel.Refresh()")
_dn = w47.details(LEAD)
_nobars = {k: v[2] for k, v in _dn["bars"].items() if k != "Talents/Weapon skills"}
check(_nobars and all(c == (0.45, 0.45, 0.45) for c in _nobars.values()) and not _dn["textColors"],
      "grades: without Grades.lua the panel still draws, every graded bar grey and no text coloured: %r %r"
      % (_nobars, _dn["textColors"]))
_tn = _c47.eval('DEBUG_HOVER("Consumables/Drinks", "bar", "AllSetDetailsPanel", true)')
check(_tn is not None and not _c47.eval("PR.barScale ~= nil and PR.barScale.shown"),
      "grades: without Grades.lua a bar's tooltip has no colour scale")
_c47.execute("GameTooltip:Hide()")
_c47.eval('DEBUG_HOVER("Equipment/", -5, "AllSetDetailsPanel", true)')
_ws = [(k.text, k.r) for k in w47.g(LEAD).PR.wearScale.children.values()
       if k.shown and k.kind == "FontString" and k.text in ("Old", "Worn", "New")]
_wb = sorted(set((k.r, k.g, k.b) for k in w47.g(LEAD).PR.wearScale.children.values()
                 if k.shown and k.kind == "Texture" and k.h == 6))
check(_ws == [("New", None), ("Worn", None), ("Old", None)] and _wb == [(0.45, 0.45, 0.45)],
      "grades: without Grades.lua an item's wear strip is grey and its age words keep the font's colour: %r %r" % (_ws, _wb))
_c47.execute("GameTooltip:Hide(); PR.Grade, PR.GradeScale = _G.SAVED_GRADE, _G.SAVED_SCALE; PR.detailsPanel.Refresh()")
_tg = _c47.eval('DEBUG_HOVER("Consumables/Drinks", "bar", "AllSetDetailsPanel", true)')
check(_tg is not None and _c47.eval("PR.barScale ~= nil and PR.barScale.shown"),
      "grades: with Grades.lua the same tooltip has its colour scale")
_c47.execute("GameTooltip:Hide()")
check(w47.details(LEAD)["bars"] == dp["bars"], "grades: with Grades.lua back, the same colours as before")
check(g47.PR.Grade("required", 3, 3) == "good" and g47.PR.Grade("required", 2, 3) == "bad"
      and g47.PR.Grade("unspent", 0) == "good" and g47.PR.Grade("unspent", 2) == "bad"
      and g47.PR.Grade("trainer", True) == "bad" and g47.PR.Grade("trainer", False) == "good"
      and g47.PR.Grade("spells", 0) == "good" and g47.PR.Grade("spells", 3) is None
      and g47.PR.Grade("problems", 0) == "good" and g47.PR.Grade("problems", 1) == "bad"
      and g47.PR.Grade("later") == "warn" and g47.PR.Grade("no such kind", 1) is None,
      "grades: required add-ons, unspent points, the trainer visit, spells to learn, problem counts, later, unknown kind")
# The tooltip scales are drawn from the grades' own edges, so a bar and its scale can't disagree
_gs = lambda k: (g47.PR.GradeScale(k).max, list(g47.PR.GradeScale(k).at.values()), list(g47.PR.GradeScale(k).grades.values()))
check(_gs("bags") == (100, [0, 60, 80, 100], ["good", "warn", "bad"])
      and _gs("supply") == (20, [0, 5, 10, 20], ["bad", "warn", "good"])
      and _gs("potions") == (5, [0, 1, 3, 5], ["bad", "warn", "good"])
      and _gs("wear") == (100, [0, 50, 70, 100], ["good", "warn", "bad"]),
      "grades: each scale's edges are the grade's edges: %r" % [_gs(k) for k in ("bags", "supply", "potions", "wear")])
for _k, _vals in (("bags", [(u, 100) for u in range(0, 101, 5)]), ("supply", [(n,) for n in range(0, 25)]),
                  ("potions", [(n,) for n in range(0, 8)])):
    _sc = g47.PR.GradeScale(_k)
    _at, _gr = list(_sc.at.values()), list(_sc.grades.values())
    _band = lambda v: _gr[0] if v <= _at[1] - (0 if _k == "bags" else 1) else (_gr[1] if v < _at[2] else _gr[2])
    _bad = [v for v in _vals if g47.PR.Grade(_k, *v) != _band(v[0])]
    check(not _bad, "grades: %s: the grade of every value falls in its scale band: %r" % (_k, _bad))
eq = dp["rows"]
check(dp["groups"][4] == "Equipment: Condition = 10%;  = doll" and "Equipment/Durability" not in eq,
      "details: Equipment: the whole character's wear & tear (three items, 9 empty slots he could fill) and the paper "
      "doll, no Durability row (Holger, 3 Dec 2026), no text row per slot: %r" % dp["groups"][4])

# The paper doll (Holger, 3 Dec 2026): every slot where the game's character window has it; an item's icon in a plain
# grey frame, no number, a bar along the bottom that fills with what is left (100% minus wear & tear), coloured by wear
# & tear: green up to 50%, yellow up to 70% (100% minus the durability rule's minimum), red above; an empty slot dimmed
doll = dp["doll"]
check(sorted(doll) == list(range(1, 20)), "details: a slot for every equipment slot: %r" % sorted(doll))
check([doll[s]["x"] for s in (1, 2, 3, 15, 5, 4, 19, 9)] == [0] * 8
      and [doll[s]["x"] for s in (10, 6, 7, 8, 11, 12, 13, 14)] == [197] * 8
      and [-doll[s]["y"] for s in (1, 2, 3, 15, 5, 4, 19, 9)] == [41 * i for i in range(8)]
      and [(doll[s]["x"], -doll[s]["y"]) for s in (16, 17, 18)] == [(54, 336), (98, 336), (142, 336)],
      "details: left Head to Wrist, right Hands to Trinket 2, the weapons centred below, 37 px 4 apart as in the game: %r"
      % {s: (doll[s]["x"], doll[s]["y"]) for s in doll})
# The game's own slot frames (Holger, 3 Dec 2026), as the character window draws them (CharacterFrame.xml)
PARTS = "Interface\\CharacterFrame\\Char-Paperdoll-Parts"
check(all(doll[s]["frame"] == [(PARTS, 49, 44, "TOPLEFT", -4, 0, 0.20703125, 0, 1)] for s in (1, 2, 3, 15, 5, 4, 19, 9))
      and all(doll[s]["frame"] == [(PARTS, 50, 44, "TOPRIGHT", 4, 0, 0.00390625, 0, 1)] for s in (10, 6, 7, 8, 11, 12, 13, 14))
      and doll[16]["frame"] == [(PARTS, 42, 53, "TOPLEFT", -4, 8, 0.671875, 0, 1), (PARTS, 6, 54, "TOPRIGHT", 0, 0, 0.70703125, 1, 2)]
      and doll[17]["frame"] == [(PARTS, 42, 53, "TOPLEFT", -4, 8, 0.671875, 0, 1)]
      and doll[18]["frame"] == [(PARTS, 42, 53, "TOPLEFT", -4, 8, 0.671875, 0, 1), (PARTS, 7, 54, "TOPLEFT", 0, 0, 0.671875, 1, 2)]
      and w47.clients[LEAD].eval("(function() for _, l in ipairs(AllSetDetailsPanel.lines) do if rawget(l, 'doll') then "
                                 "local c = l.dollCells[1] return c.ring.tex == 'Interface\\\\Buttons\\\\UI-Quickslot2' and c.ring.w == 64 "
                                 "and c.quality.tex == 'Interface\\\\Common\\\\WhiteIconFrame' end end end)()"),
      "details: each slot in the game's slot frame for its side, the weapons with their end pieces, the item button ring")
# Forever draws its own slot frames (bronze, gold studs; Holger's screenshot, 3 Dec 2026): each slot gets the frame the
# game's own slot button has behind it, texture or atlas, part, size and place, the main hand's cap on its frame
for frames_ in (True, "outside"):
    wsf = World([dict(name=SOLO, cls="MAGE", addon=True, level=20, slot_frames=frames_)])
    click_minimap(wsf, SOLO)
    dsf = wsf.details(SOLO)["doll"]
    FF = "Interface\\FakeForever\\SlotFrame"
    own = (FF, 45, 45, "CENTER", 0, 0, 0.25, 0, 1)
    if frames_ is True:
        check(all(dsf[s]["frame"] == [own] for s in range(1, 20) if s != 16)
              and dsf[16]["frame"] == [own, ("FakeForever-WeaponCap", 45, 6, "TOP", 0, 1, 0, 1, 2)],
              "details: every slot in the frame the game's character window draws around it, the main hand's cap on "
              "its frame: %r" % {s: dsf[s]["frame"] for s in (1, 10, 16)})
    else:
        check(dsf[1]["frame"] == [(PARTS, 49, 44, "TOPLEFT", -4, 0, 0.20703125, 0, 1)] and dsf[2]["frame"] == [own],
              "details: a game frame placed on something else (the window): that slot keeps the character window's "
              "frame from CharacterFrame.xml, the others take the game's: %r" % [dsf[1]["frame"], dsf[2]["frame"]])
# Forever's own slot buttons (Blizzard_UIPanels_Game/Camelot/PaperDollFrame.xml, read 4 Dec 2026) draw nothing behind
# the button itself: the frame is the atlas UI-Character-Info-GearSlot on the button's child BorderFrame, 1 x 1 and
# centred on it. 0.75 to 0.90-alpha looked only on the button and drew the grey retail frames in game (Holger's
# screenshot, 4 Dec 2026)
GEAR = ("UI-Character-Info-GearSlot", 47, 47, "CENTER", 0, 0, 0, 0, 1)
wfv = World([dict(name=SOLO, cls="MAGE", addon=True, level=20, slot_frames="forever")])
click_minimap(wfv, SOLO)
dfv = wfv.details(SOLO)["doll"]
check(all(dfv[s]["frame"] == [GEAR] for s in range(1, 20))
      and all(wfv.g(SOLO).PR.DollFrameSource(s) == "game" for s in range(1, 20)),
      "details: on Forever every slot takes the frame on its slot button's BorderFrame (UI-Character-Info-GearSlot), "
      "centred on the slot: %r" % {s: dfv[s]["frame"] for s in (1, 10, 16)})
# The same buttons with nothing found behind them (the in-game failure): Forever's atlas itself when the game knows
# it, centred at the atlas's size; the retail frames only when it doesn't
for knows in (True, False):
    wbr = World([dict(name=SOLO, cls="MAGE", addon=True, level=20, slot_frames="bare")])
    if knows:
        wbr.clients[SOLO].execute("C_Texture = { GetAtlasInfo = function(name) return name == "
                                  "'UI-Character-Info-GearSlot' and { width = 50, height = 51 } or nil end }")
    click_minimap(wbr, SOLO)
    dbr = wbr.details(SOLO)["doll"]
    src = {wbr.g(SOLO).PR.DollFrameSource(s) for s in range(1, 20)}
    if knows:
        check(all(dbr[s]["frame"] == [("UI-Character-Info-GearSlot", 50, 51, "CENTER", 0, 0, 0, 0, 1)] for s in range(1, 20))
              and src == {"atlas"},
              "details: no frame read from the slot buttons: Forever's slot atlas drawn itself, at its size: %r %r"
              % (dbr[1]["frame"], src))
    else:
        check(dbr[1]["frame"] == [(PARTS, 49, 44, "TOPLEFT", -4, 0, 0.20703125, 0, 1)] and src == {"retail"},
              "details: neither the game's frame nor its atlas: the retail frames: %r %r" % (dbr[1]["frame"], src))
# Between the slots the player's class crest and nothing else (Holger, 3 Dec 2026), centred in the two columns, while
# the game doesn't draw the character (out of sight: the 3D character's tests are below)
w47.clients[LEAD].execute("SEEN_UnitIsVisible = UnitIsVisible; UnitIsVisible = function() return false end")
g47.NOW = w47.now; g47.PR.RefreshDetailsPanel()
fig = w47.clients[LEAD].eval("(function() for _, l in ipairs(AllSetDetailsPanel.lines) do if rawget(l, 'doll') "
                             "then return l.doll.figure end end end)()")
check(fig.tex == "Interface\\TargetingFrame\\UI-Classes-Circles" and fig.shown
      and (fig.tcL, fig.tcR, fig.tcT, fig.tcB) == (0, 0.25, 0.5, 0.75) and (fig.w, fig.h) == (120, 120)
      and (fig.point, fig.relPoint, fig.x, fig.y) == ("CENTER", "TOP", 0, -162),
      "details: the paladin's class crest, 120 px, centred between the slots")
w47.clients[LEAD].execute("UnitIsVisible = SEEN_UnitIsVisible")
g47.PR.RefreshDetailsPanel()
# With the game's Class Trial ring atlas (188 px, sharp at 120; Holger picked it 3 Dec 2026) the crest is that ring;
# the 64 px circle above stays the fallback when C_Texture doesn't know the atlas
def doll_figure(cls, atlases):
    wr = World([dict(name=SOLO, cls=cls, addon=True, role="DAMAGER", level=20, map="Elwynn Forest")])
    wr.clients[SOLO].execute("UnitIsVisible = nil")      # a game without it: the crest
    wr.clients[SOLO].execute("C_Texture = { GetAtlasInfo = function(name) return (%s)[name] and {} or nil end }"
                             % ("{" + ", ".join("['%s'] = true" % a for a in atlases) + "}"))
    click_minimap(wr, SOLO)
    wr.details(SOLO)
    return wr.clients[SOLO].eval("(function() for _, l in ipairs(AllSetDetailsPanel.lines) do if rawget(l, 'doll') "
                                 "then return l.doll.figure end end end)()")
fig = doll_figure("WARLOCK", ["ClassTrial-Warlock-Ring"])
check(fig.atlasName == "ClassTrial-Warlock-Ring" and fig.tex is None and fig.shown
      and (fig.tcL, fig.tcR, fig.tcT, fig.tcB) == (0, 1, 0, 1) and (fig.w, fig.h) == (120, 120),
      "details: the warlock's Class Trial ring between the slots when the game has the atlas: %r"
      % ((fig.atlasName, fig.tex, fig.shown, fig.tcL, fig.tcR, fig.w) if fig else None,))
fig = doll_figure("PALADIN", [])
check(fig.atlasName is None and fig.tex == "Interface\\TargetingFrame\\UI-Classes-Circles" and fig.shown,
      "details: the class circle when the game has no Class Trial ring: %r"
      % ((fig.atlasName, fig.tex, fig.shown) if fig else None,))
UNCOMMON = (0.12, 1.0, 0.0)
check(all(doll[s]["border"] == UNCOMMON and doll[s]["text"] == "" and doll[s]["icon"] == 130000 + s
          and not doll[s]["dimmed"] for s in (3, 5, 11)),
      "details: items framed in their quality colour as in the character window, no number: %r"
      % {s: doll[s] for s in (3, 5, 11)})
# at level 21 the age limit of an Uncommon item is 20 - 12 * 11 / 50 = 17.36 levels (a quarter 4.34):
# shoulders (requires 20, 70 / 70): age 1 = 11.5%, durability lost 0%: the bar 88.5% full, green;
# chest (requires 12, 20 / 100): age 9 = 71.1%, durability lost 80%: 80%, red; ring (requires 5, no durability): age 16 = 95.3%
AW21 = lambda a: a * 50 / 4.34 if a <= 4.34 else 50 + (a - 4.34) * 20 / 4.34 if a <= 8.68 else min(100, 70 + (a - 8.68) * 30 / 8.68)
check((doll[3]["bar"], doll[3]["barColor"]) == (round(35 * (1 - AW21(1) / 100), 2), GREEN)
      and (doll[5]["bar"], doll[5]["barColor"]) == (round(35 * 0.2, 2), RED)
      and (doll[11]["bar"], doll[11]["barColor"]) == (round(35 * (1 - AW21(16) / 100), 2), RED),
      "details: the bar fills with what is left: shoulders 88.5%% green, chest 20%% red, ring 4.7%% red: %r"
      % {s: (doll[s]["bar"], doll[s]["barColor"]) for s in (3, 5, 11)})
# Holger, 3 Dec 2026 (option B): the bar runs up the slot's inner side, outside the icon, as tall as the slot:
# right of the left column, left of the right column and of the weapons
# 7 px wide (Holger, 4 Dec 2026: 1 px wider than the 6 before, grown toward the character, so the edge by the icon stays)
check(doll[3]["barAt"] == ["TOPLEFT", "TOPRIGHT", 1, 7, 37] and doll[5]["barAt"] == ["TOPLEFT", "TOPRIGHT", 1, 7, 37]
      and doll[11]["barAt"] == ["TOPRIGHT", "TOPLEFT", -1, 7, 37],
      "details: the wear & tear bar up the inner side of the slot, outside the icon: %r"
      % {s: doll[s]["barAt"] for s in (3, 5, 11)})
# ... and on the slot's frame (the retail one AllSet draws without the game's), clear of the icon and of the next slot:
# the left frame runs from -4 to 45, the right one from -9 to 41 (x from the icon's left edge, 37 px wide), the weapons are 7 px apart
# (5 in the game; 7 since 4 Dec 2026, Holger: their bar 7 px, as wide as the side slots' bars)
DB, SF = g47.PR.DOLL_BAR, g47.PR.SLOT_FRAME
lw, lg = DB["left"][1], DB["left"][2]
rw, rg = DB["right"][1], DB["right"][2]
bw, bg = DB["bottom"][1], DB["bottom"][2]
LF, RF = SF["left"][1], SF["right"][1]
check(37 + lg >= 37 and 37 + lg + lw <= LF["points"][1][4] + LF["w"]
      and -rg - rw >= 37 + RF["points"][1][4] - RF["w"] and -rg <= 0
      and -bg - bw >= -(doll[17]["x"] - doll[16]["x"] - 37) and -bg <= 0 and lw == 7 and rw == 7 and bw == 7
      and doll[17]["x"] - doll[16]["x"] - 37 == 7 and doll[18]["x"] - doll[17]["x"] - 37 == 7,
      "details: the side bar sits on the slot frame, outside the icon, inside the gap between the weapons: %r"
      % (((lw, lg), (rw, rg), (bw, bg)),))
check(doll[7]["icon"] == "Interface\\PaperDoll\\UI-PaperDoll-Slot-Legs" and doll[7]["text"] == ""
      and doll[7]["border"] is None and not doll[7]["dashed"] and not doll[7]["dimmed"] and doll[7]["bar"] == 0,
      "details: an empty slot he could fill: the game's empty slot picture as the character window shows it, an empty "
      "bar (an item at 0%%, Holger's pick B, 4 Dec 2026): %r" % doll[7])
# Head, Neck and the trinkets empty at level 21 (Holger's level 22 Paladin, 4 Dec 2026): not open yet, dashed with
# the level they open at (25, 30), no bar, not counted
check({s: (doll[s]["text"], doll[s]["dashed"], doll[s]["bar"]) for s in (1, 2, 13, 14)}
      == {1: ("25", True, None), 2: ("25", True, None), 13: ("30", True, None), 14: ("30", True, None)},
      "details: an empty head or neck before 25, trinket before 30: dashed with that level, no bar: %r"
      % {s: (doll[s]["text"], doll[s]["dashed"], doll[s]["bar"]) for s in (1, 2, 13, 14)})
# the empty bar is as wide as a filled one (Holger, 4 Dec 2026: the dark red filled the whole track, 7 px against 5):
# a 7 px black track with the dark shade inside its 1 px border, the same 5 px as a filled bar's fill
filled = next(c for c in doll.values() if c["bar"] and c["bar"] > 0 and c["barAt"])
check(doll[7]["dark"] and doll[7]["barAt"][3] == filled["barAt"][3] == 7
      and doll[7]["dark"][1] == filled["fillW"] == 5 and doll[7]["dark"][2] == doll[7]["barAt"][4] - 2
      and doll[7]["dark"][3:] == ["BOTTOMLEFT", 1, 1] and not filled["dark"],
      "details: an empty bar is as wide as a filled one: dark shade 5 px inside the 1 px border of the 7 px track: %r %r"
      % (doll[7]["dark"], filled["fillW"]))
aw = lambda a, red=None: g47.PR.AgeWear(a, red)
check([aw(a) for a in (0, 1, 5, 6, 9, 10, 11, 16, 20, 40)] == [0, 10, 50, 54, 66, 70, 73, 88, 100, 100]
      and [aw(a, 60) for a in (5, 10, 15)] == [50, 60, 80],
      "details: age as wear & tear: 10%% a level up to 5, then to the red limit at 10, then to 100%% at 20: %r"
      % [aw(a) for a in (0, 1, 5, 6, 9, 10, 11, 16, 20, 40)])
wc = lambda w: g47.PR.Grade("wear", w)
check([wc(w) for w in (0, 50, 50.5, 70, 70.5, 100)] == ["good", "good", "warn", "warn", "bad", "bad"],
      "grades: wear & tear good up to 50%, warn up to 70%, bad above")
check([wc(aw(a)) for a in (0, 5, 6, 10, 11, 30)] == ["good", "good", "warn", "warn", "bad", "bad"],
      "grades: by age alone: 0 to 5 good, 6 to 10 warn, from 11 bad, as before")
wt = lambda age, d: [round(x, 2) if x is not None else None for x in g47.PR.WearAndTear(age, d)]
check(wt(9, w47.clients[LEAD].eval("{20, 100}")) == [80, 66, 80] and wt(16, None) == [88, 88, None]
      and wt(None, w47.clients[LEAD].eval("{29, 100}")) == [71, None, 71] and wt(False, None) == [None, None, None],
      "details: wear & tear: the worse of age and durability lost; one alone; neither")
# The age limit tightens with level and stretches with rarity (Holger, 3 Dec 2026)
al = lambda lv, q=None: round(g47.PR.AgeLimit(lv, q), 2)
check([al(lv) for lv in (None, 1, 10, 21, 35, 60, 70)] == [20, 20, 20, 17.36, 14, 8, 8],
      "details: age limit 20 levels up to level 10, then down in a straight line to 8 at level 60: %r"
      % [al(lv) for lv in (None, 1, 10, 21, 35, 60, 70)])
check([al(35, q) for q in (0, 1, 2, 3, 4, 5, 6, None)] == [10.5, 12.6, 14, 17.5, 21, 24.5, 24.5, 14],
      "details: rarity: Poor 0.75, Common 0.9, Uncommon 1, Rare 1.25, Epic 1.5, Legendary and Artifact 1.75, unknown 1: %r"
      % [al(35, q) for q in (0, 1, 2, 3, 4, 5, 6, None)])
awl = lambda a, lim: round(g47.PR.AgeWear(a, None, lim), 2)
check([awl(a, 8) for a in (0, 2, 4, 6, 8, 20)] == [0, 50, 70, 85, 100, 100]
      and [awl(a, 30) for a in (7.5, 15, 30)] == [50, 70, 100],
      "details: the curve scales with the limit: half at a quarter, the red limit at half, 100%% at the limit")
# Age in words (Holger's pick A, 4 Dec 2026): New up to a quarter of the age limit, Worn up to half, Old beyond, the
# same bands as the scale's colours
aw = lambda a, lim: g47.PR.AgeWord(g47.PR.AgeWear(a, None, lim))
check([aw(a, 20) for a in (0, 5, 5.1, 10, 10.1, 20, 30)] == ["New", "New", "Worn", "Worn", "Old", "Old", "Old"]
      and [aw(a, 17.4) for a in (4.3, 4.4, 8.7, 8.8)] == ["New", "Worn", "Worn", "Old"],
      "details: age words: New to a quarter of the limit, Worn to half, Old beyond: %r"
      % [aw(a, 20) for a in (0, 5, 5.1, 10, 10.1, 20, 30)])
WEAR_TEXT = ("Condition is the lower of two things: durability left, and what age leaves (levels the item is behind its wearer). "
             "Age wears faster at higher levels; better items last longer.")
AGE_ONLY_TEXT = ("Condition is what age leaves: the levels the item is behind its wearer. "
                 "Age wears faster at higher levels; better items last longer.")
GREY, WHITE, GOLD = (0.6, 0.6, 0.6), (1, 1, 1), (1, 0.82, 0)
SCALE_ROOM = [" "] * 4          # the empty lines the scale covers
tip = w47.hover(LEAD, "Equipment/", -11)
EXPLAIN = (0.66, 0.66, 0.66)
check(tip == (["Finger 1", "|cff1eff00Gear 11|r", "Item level 22", " ", "Condition  4%",
               "    Age  Old", " ", AGE_ONLY_TEXT] + SCALE_ROOM,
              [GREY, WHITE, WHITE, GOLD, RED, RED, GOLD, EXPLAIN] + [GOLD] * 4),
      "details: a slot's tooltip (Holger, 4 Dec 2026): slot, item, item level, then one block set apart by empty lines, "
      "condition with durability (none for a ring) and age in words indented under it, then what condition is in "
      "grey: %r" % (tip,))
sf = g47.PR.wearScale
x = lambda w: 62 + (100 - w) * 230 / 100     # what is left: worn out on the left, new on the right (Holger, 3 Dec 2026)
def overlay(f):
    """What a tooltip overlay (PR.TooltipOverlay) shows: its textures and its font strings"""
    kids = [k for k in f.children.values() if k.shown]
    return ([k for k in kids if k.kind == "Texture"],
            [(k.text, k.point, round(k.x, 2), k.y, (k.r, k.g, k.b) if k.r is not None else None)
             for k in kids if k.kind == "FontString"])
stex, stext = overlay(sf)
marks = [(round(k.x + 1, 2), k.y) for k in stex if k.layer == "OVERLAY"]
sbands = sorted((round(k.x, 2), round(k.w, 2)) for k in stex if k.h == 6)
# Age's bands named with the Age line's words, Old, Worn, New, each in its band's colour, centred over it (Holger's
# pick C, 5 Dec 2026; levels "17.4 / 8.7 / 4.3 / 0 levels" until then)
words = [(t_, p_, x_, y_, c_) for t_, p_, x_, y_, c_ in stext if t_ in ("Old", "Worn", "New")]
check(sf.shown and marks == [(round(x(AW21(16)), 2), -15)]
      and sbands == [(x(100), 69), (x(70), 46), (x(50), 115)]
      and words == [("New", "BOTTOM", round((x(0) + x(50)) / 2, 2), -18, (0.25, 0.9, 0.25)),
                    ("Worn", "BOTTOM", round((x(50) + x(70)) / 2, 2), -18, (1, 0.6, 0.2)),
                    ("Old", "BOTTOM", round((x(70) + x(100)) / 2, 2), -18, (1, 0.3, 0.3))]
      and [t_ for t_, *_ in stext] == ["New", "Worn", "Old", "Age"],
      "details: the scale below the tooltip: green on the right, red on the left, like every wear & tear bar; age's "
      "bands Old, Worn, New in their colours on top; a ring has no durability, so only an age mark and no ticks: %r %r %r"
      % (marks, sbands, stext))
check((sf.point, sf.relPoint, sf.x, sf.y) == ("BOTTOMLEFT", "BOTTOMLEFT", 10, 8) and sf.shown
      and w47.clients[LEAD].eval("PR.wearScale.parent == GameTooltip"),
      "details: the scale over empty lines at the tooltip's bottom, never through GameTooltip_InsertFrame")
tip = w47.hover(LEAD, "Equipment/", -7)
check(tip == (["Legs", "Not equipped", "Condition  0%"], [(0.6, 0.6, 0.6), (1, 0.6, 0.2), RED]),
      "details: an empty slot he could fill: Not equipped in orange, Condition 0%% in red: %r" % (tip,))
tip = w47.hover(LEAD, "Equipment/", -1)
check(tip == (["Head", "Available from level 25"], [(0.6, 0.6, 0.6), WHITE]),
      "details: an empty head slot at level 21: Available from level 25, no Condition: %r" % (tip,))

# An item's durability in its tooltip: red below the durability rule's minimum, yellow below 50%, green
dc = lambda c, m, mn=None: g47.PR.Grade("durability", c, m, mn)
check([dc(c, 100) for c in (0, 29, 30, 49, 50, 100)] == ["bad", "bad", "warn", "warn", "good", "good"]
      and dc(39, 100, 40) == "bad" and dc(40, 100, 40) == "warn",
      "grades: durability: bad below the rule's minimum (30%, or the leader's), warn below 50%, good from 50%")
tip = w47.hover(LEAD, "Equipment/", -5)
check(tip == (["Chest", "|cff1eff00Gear 5|r", "Item level 25", " ", "Condition  20%", "    Durability  20%",
               "    Age  Old", " ", WEAR_TEXT] + SCALE_ROOM,
              [GREY, WHITE, WHITE, GOLD, RED, RED, RED, GOLD, EXPLAIN] + [GOLD] * 4),
      "details: a worn item's tooltip: durability in red: %r" % (tip,))
stex, stext = overlay(g47.PR.wearScale)
marks = sorted((round(k.x + 1, 2), k.y) for k in stex if k.layer == "OVERLAY")
check(marks == sorted([(round(x(AW21(9)), 2), -15), (round(x(80), 2), -22)])
      and [(t_, p_, x_, y_) for t_, p_, x_, y_, _ in stext if t_.endswith("%")]
      == [("100%", "TOPRIGHT", x(0), -28), ("50%", "TOP", x(50), -28), ("30%", "TOP", x(70), -28), ("0%", "TOPLEFT", x(100), -28)]
      and "Durability" in [t_ for t_, *_ in stext],
      "details: the scale marks the chest's age above the strip and its durability below, durability's ticks under it: "
      "%r %r" % (marks, stext))
tip = w47.hover(LEAD, "Equipment/", -3)
check(tip[0][4:7] == ["Condition  88%", "    Durability  100%", "    Age  New"] and tip[1][4:7] == [GREEN, GREEN, GREEN],
      "details: a sound item's durability in green (Holger, 4 Dec 2026: always coloured, white until then): %r" % (tip,))
check(w47.hover(LEAD, "Player/Location", 0) is None, "details: no tooltip on rows without a bar")
# The whole character's wear & tear (Holger, 3 Dec 2026): the weighted average of the items, a row above the paper doll
# shoulders 0.75, chest 1, ring 0.55: (11.5 * 0.75 + 80 + 95.3 * 0.55) / 2.3 = 61.3%, yellow
tot = (AW21(1) * 0.75 + 80 * 1 + AW21(16) * 0.55) / 2.3
eqb = dp["bars"].get("Equipment/Condition")
# and 9 empty slots he could fill at level 21, each an item at 0% (Holger's pick B, 4 Dec 2026): legs, main hand 1;
# hands, waist, feet 0.75; back, wrist, finger 2, off hand 0.55 (not shirt, tabard, ranged: a paladin's relic; not
# head, neck and trinkets: open from 25 and 30): (62% * 2.3 + 100% * 6.45) / 8.75 = 90% wear & tear, 10% left, red
check(eqb is not None and eqb[0] == 10 and eqb[1] == 100 and eqb[2] == RED
      and dp["rows"]["Equipment/Condition"] == "10%"
      and list(dp["rows"]).index("Equipment/Condition") < list(dp["rows"]).index("Equipment/"),
      "details: Condition for the whole character, a bar of what is left with that number, above the paper doll: %r %r"
      % (eqb, dp["rows"].get("Equipment/Condition")))
locs = w47.clients[LEAD].eval("PR.Get(UnitGUID('player'), 'game.itemEquipLocs')")
check(locs is not None and {k: locs[k] for k in (50003, 50005, 50011)}
      == {50003: "INVTYPE_SLOT3", 50005: "INVTYPE_SLOT5", 50011: "INVTYPE_SLOT11"},
      "details: where each item of the row is worn, from C_Item.GetItemInfoInstant (an off hand next to a two-hander "
      "can't be filled): %r" % (locs and dict(locs.items()),))
tip = w47.hover(LEAD, "Equipment/Condition", 0)
SUMMARY = ["Equipment", "Condition  10%", "Worst item  |cff1eff00Gear 11|r |cffcc382d4%|r", "Items in red  2 of 3",
           "Empty slots  9"]
check(tip[0][:6] == SUMMARY + ["Shift: how it is worked out"] and all(l == " " for l in tip[0][6:])
      and tip[1][:6] == [GREY, RED, WHITE, (1, 0.3, 0.3), (1, 0.3, 0.3), (0.25, 0.9, 0.25)]
      and not g47.PR.wearCharts,
      "details: its tooltip: Condition, the worst item, how many are red, empty slots, Shift for more, then the condition bar: %r"
      % (tip,))
# Where every item sits (Holger's pick A, 5 Dec 2026, in place of the map): one strip like an item tooltip's scale over
# empty lines at the tooltip's bottom, what is left from red on the left to green on the right; each counted item's
# icon in a frame of its quality colour above it at its age and below it at its durability: shoulders (age 1, 70 / 70),
# chest (age 9, 20 / 100) above and below, the ring (age 16, no durability) only above, in a white frame as the worst
# item; the 9 empty slots are only the "Empty slots" line
bf = g47.PR.wearBar
bkids = [k for k in bf.children.values() if k.shown]
btexs = [k for k in bkids if k.kind == "Texture"]
btexts = [k.text for k in bkids if k.kind == "FontString"]
CX = lambda w: 62 + (100 - min(100, w)) * 230 / 100
def bcentre(k): return (round(k.x + k.w / 2, 2), round(k.y - k.h / 2, 2))
bicons = [k for k in btexs if k.layer == "OVERLAY"]
bframes = [k for k in btexs if k.layer == "ARTWORK" and k.w == 16]
check(bf.shown and w47.clients[LEAD].eval("PR.wearBar.parent == GameTooltip") and bf.w == 300
      and (bf.point, bf.relPoint, bf.x, bf.y) == ("BOTTOMLEFT", "BOTTOMLEFT", 10, 8)
      and len(tip[0]) - 6 == -(-bf.h // 12) and bf.h == 78,
      "details: the condition bar over empty lines at the tooltip's bottom, 300 px wide: %r" % ((bf.shown, bf.w, bf.h),))
check(sorted(bcentre(k) for k in bicons) == sorted([(round(CX(AW21(1)), 2), -24), (round(CX(AW21(9)), 2), -24),
                                                    (round(CX(AW21(16)), 2), -24), (round(CX(0), 2), -52),
                                                    (round(CX(80), 2), -52)]),
      "details: the condition bar: each item's icon above the strip at its age, below it at its durability, the ring "
      "only above: %r" % sorted(bcentre(k) for k in bicons))
check(len(bframes) == 5 and all((k.r, k.g, k.b) == tuple(g47.PR.QUALITY_RGB[2][i] for i in (1, 2, 3)) for k in bframes)
      and all("PaperDoll" not in str(k.tex) for k in bicons),
      "details: the condition bar: icons in a frame of their quality colour, no empty slots: %r"
      % [(k.r, k.g, k.b) for k in bframes])
bands = sorted((round(k.x, 2), round(k.w, 2), (k.r, k.g, k.b)) for k in btexs if k.h == 6 and k.y == -34)
check(bands == [(62, round(CX(70) - 62, 2), RED), (round(CX(70), 2), round(CX(50) - CX(70), 2), YELLOW),
                (round(CX(50), 2), round(CX(0) - CX(50), 2), GREEN)],
      "details: the condition bar: red to the durability minimum, yellow to 50%%, green, like an item's scale: %r" % bands)
white = [k for k in btexs if k.layer == "BORDER" and k.w == 20 and (k.r, k.g, k.b) == (1, 1, 1)]
check(len(white) == 1 and bcentre(white[0]) == (round(CX(AW21(16)), 2), -24),
      "details: the condition bar: the worst item, the ring, in a white frame: %r" % [bcentre(k) for k in white])
check(btexts[:3] == ["New", "Worn", "Old"] and [t_ for t_ in btexts if t_.endswith("%")] == ["100%", "50%", "30%", "0%"]
      and "Age" in btexts and "Durability" in btexts and len(btexts) == 9
      and [w_ for w_ in overlay(bf)[1] if w_[0] in ("New", "Worn", "Old")] == [(w_[0], "TOP", w_[2], 0, w_[4]) for w_ in words]
      and not any(t_ in btexts for t_ in ("0 levels", "1/4 limit", "1/2 limit", "limit")),
      "details: the condition bar: Old, Worn, New on top like an item's scale (Holger's pick C, 5 Dec 2026: fractions "
      "of the limit until then), durability's ticks below, its two labels: %r" % btexts)
# PR.TooltipOverlay (review PR 4): one helper for every picture laid over a tooltip's empty lines. It makes the tooltip
# at least as wide as the picture, and gives that back when the tooltip hides or is cleared, so the next tooltip isn't
# kept that wide; a hidden overlay gives back nothing
ov = w47.clients[LEAD].eval("""(function()
    GameTooltip.sc.OnHide(GameTooltip)          -- every other overlay gone first
    local seen, orig = {}, GameTooltip.SetMinimumWidth
    GameTooltip.SetMinimumWidth = function(self, w) seen[#seen + 1] = w end
    local f = PR.TooltipOverlay(123)
    f.Text("GameFontDisableSmall", 0, 0, "x", "TOPLEFT", nil, { 1, 0, 0 })
    f.Place(30)
    local lines, shown = #GameTooltip.lines, f:IsShown()
    GameTooltip.sc.OnHide(GameTooltip)
    GameTooltip.sc.OnHide(GameTooltip)
    f.Reset(); f.Place(30); GameTooltip.sc.OnTooltipCleared(GameTooltip)
    f.Reset()
    local t = f.Text("GameFontDisableSmall", 0, 0, "y")
    GameTooltip.SetMinimumWidth = orig
    return table.concat(seen, " ") .. "|" .. tostring(shown) .. "|" .. tostring(f:IsShown()) .. "|" .. t.r .. "," .. t.g
end)()""")
check(ov == "123 0 123 0|true|false|0.5,0.5",
      "PR.TooltipOverlay: the minimum width set on Place, back to 0 once on hide and on clear; a font string reused "
      "without a colour gets its font's own again: %r" % ov)
# PR.ConditionStack: icons that would touch go a row further from the strip, the others stay next to it
st = w47.clients[LEAD].eval("(function() local l = { { x = 100, slot = 1 }, { x = 110, slot = 2 }, { x = 105, slot = 3 }, "
                            "{ x = 140, slot = 4 } }; local n = PR.ConditionStack(l); local o = {}; "
                            "for _, it in ipairs(l) do o[#o + 1] = it.slot .. ':' .. it.row end; "
                            "return n .. ' ' .. table.concat(o, ' ') end)()")
check(st == "3 1:0 3:1 2:2 4:0", "PR.ConditionStack: touching icons stack, the rest stay in the first row: %r" % st)
# With Shift held (Holger, 3 Dec 2026): the summary, then two charts laid over empty lines, no gold text
c47 = w47.clients[LEAD]
c47.execute("SHIFT_DOWN = true")
t = g47.DEBUG_HOVER("Equipment/Condition", 0, "AllSetDetailsPanel", True)
lines = list(t.lines.values())
cf = g47.PR.wearCharts
kids = list(cf.children.values())
shown = lambda kind: [k for k in kids if k.kind == kind and k.shown]
texts = [k.text for k in shown("FontString")]
dots = [k for k in shown("Texture") if k.layer == "OVERLAY" and k.w == 6]
check(lines[:5] == SUMMARY and all(l == " " for l in lines[5:]) and len(lines) - 5 == -(-cf.h // 12)
      and cf.shown and c47.eval("PR.wearCharts.parent == GameTooltip") and cf.w == 480
      and (cf.point, cf.relPoint, cf.x, cf.y) == ("BOTTOMLEFT", "BOTTOMLEFT", 10, 8),
      "details: Shift: the summary, then the charts over empty lines at the tooltip's bottom: %r" % (lines,))
check("Age share" in texts and "Age limit at level 21" in texts
      and "What age leaves of an item: 50% at a quarter of its age limit, 30% (the durability minimum) at half, none at "
          "the limit. Durability lost counts straight." in texts
      and ["Poor x0.75", "Common x0.9", "Uncommon x1", "Rare x1.25", "Epic x1.5", "Legendary x1.75"] == [t_ for t_ in texts if " x" in t_][::-1]
      and ["100%", "50%", "30%", "0%"] == [t_ for t_ in texts if t_.endswith("%")]
      and ["0", "1/4 limit", "1/2 limit", "limit"] == [t_ for t_ in texts if t_ in ("0", "1/4 limit", "1/2 limit", "limit")][:4],
      "details: Shift: the charts' headings, text, rarity labels and ticks: %r" % texts)
# a dot per aged item the total counts (shoulders, chest, ring), in its quality colour, and one per rarity at level 21
check(len(dots) == 3 + 6, "details: Shift: three item dots and six at the player's level: %d" % len(dots))
check(any(texts[i:i + 6] == ["0", "10", "20", "30", "40", "1"] for i in range(len(texts))),
      "details: Shift: the age limit axis goes to 40, room for Legendary's 35: %r" % texts)
lns = shown("Line")
gold_curve = [l for l in lns if (l.r, l.g, l.b) == (1, 0.82, 0)]
ys = [-l["from"][4] for l in gold_curve] + [-gold_curve[-1]["to"][4]]
check(len(gold_curve) == 3 and ys == sorted(ys),
      "details: Shift: the age curve falls from 100%% left at the top to none at the bottom, like the bars: %r" % ys)
g47.GameTooltip.sc.OnHide(g47.GameTooltip)
check(not cf.shown and not g47.PR.wearBar.shown, "details: Shift: the charts go with the tooltip, the condition bar isn't shown")
# Shift let go and pressed while the tooltip shows: filled again at once
c47.execute("SHIFT_DOWN = false")
t = g47.DEBUG_HOVER("Equipment/Condition", 0, "AllSetDetailsPanel", True)
g47.GameTooltip.shown = True
c47.execute("SHIFT_DOWN = true")
w47.fire(LEAD, "MODIFIER_STATE_CHANGED", "LSHIFT", 1)
lines = list(g47.GameTooltip.lines.values())
check(lines[:5] == SUMMARY and lines[5] == " " and g47.PR.wearCharts.shown,
      "details: pressing Shift over the tooltip shows the charts at once: %r" % (lines,))
c47.execute("SHIFT_DOWN = false")
w47.fire(LEAD, "MODIFIER_STATE_CHANGED", "LSHIFT", 0)
lines = list(g47.GameTooltip.lines.values())
check(lines[5] == "Shift: how it is worked out" and not g47.PR.wearCharts.shown and g47.PR.wearBar.shown,
      "details: letting go of Shift brings the short tooltip and the condition bar back: %r" % (lines,))
g47.GameTooltip.sc.OnHide(g47.GameTooltip)
check([g47.PR.SLOT_WEIGHT[i] for i in range(1, 20)] == [1, 0.55, 0.75, 0, 1, 0.75, 1, 0.75, 0.55, 0.75, 0.55, 0.55, 0.7,
                                                         0.7, 0.55, 1, 0.55, 0.55, 0],
      "details: slot weights: head, chest, legs, main hand 1; shoulders, waist, feet, hands 0.75; trinkets 0.7; the rest "
      "0.55; shirt and tabard 0")
# 300 px wide (Holger, 3 Dec 2026): keys 110, values 136, the paper doll 234 wide, the name clear of the portrait. Each
# column: with AddOns on top (4 Dec 2026) this panel is taller than a 900 px screen has room for, and flows into two
dpw = w47.clients[LEAD].eval("AllSetDetailsPanel")
check(dpw.columns == 2 and dpw.w == 2 * 276 + 16 + 24 and dpw.title.w == dpw.w - 2 * 56,
      "details: 300 px a column, the name centred between the portrait and the close button: %r"
      % ((dpw.columns, dpw.w, dpw.title.w),))
check(dpw.scroll.template is False and dpw.h > dpw.content.h
      and w47.clients[LEAD].eval("AllSetDebugPanel == nil or AllSetDebugPanel.scroll.template == 'UIPanelScrollFrameTemplate'"),
      "details: no scroll bar (Holger, 3 Dec 2026), the window as tall as its groups: %r" % ((dpw.h, dpw.content.h),))
# Side tabs (Holger, 3 Dec 2026): one per member down the right edge, group order, the class crest, the open one lit
tabs_ = lambda w, n: [t for t in list(w.clients[n].eval("AllSetDetailsPanel.tabs").values()) if t.shown]
tb = tabs_(w47, LEAD)
check([t.name for t in tb] == [m["name"] for m in details_party()]
      and [t["class"] for t in tb] == [m["cls"] for m in details_party()]
      and [t.open for t in tb] == [True, False, False, False, False],
      "details: a tab per member in group order, yours open: %r" % [(t.name, t.open) for t in tb])
tc = g47.CLASS_ICON_TCOORDS["DRUID"]
check((tb[2].crest.tcL, tb[2].crest.tcR, tb[2].crest.tcT, tb[2].crest.tcB) == tuple(tc.values())
      and (tb[0].edges[1].r, tb[0].edges[1].g, tb[0].edges[1].b) == (1, 0.82, 0) and (tb[1].edges[1].r, tb[1].edges[1].g, tb[1].edges[1].b) == (0.43, 0.34, 0.2),
      "details: a tab shows the class crest; the open one has a gold edge, the others bronze")
check((tb[0].point, tb[0].relPoint, tb[0].x, tb[0].y) == ("TOPLEFT", "TOPRIGHT", -2, -40)
      and (tb[1].x, tb[1].y) == (-2, -75), "details: the tabs down the right edge: %r" % [(t.x, t.y) for t in tb[:2]])
x0, y0 = dpw.x, dpw.y
tb[2].sc.OnClick(tb[2], "LeftButton")
dc_ = w47.details(LEAD)
check(dc_["name"] == "Cira Moonwhisper" and [t.open for t in tabs_(w47, LEAD)] == [False, False, True, False, False]
      and (dpw.x, dpw.y) == (x0, y0), "details: clicking a tab shows that player in the same place: %r" % dc_["name"])
tb[2].sc.OnEnter(tb[2])
check(g47.GameTooltip.lines[1] == "Cira Moonwhisper", "details: a tab's tooltip names the player")
tb[2].sc.OnLeave(tb[2])
tb[0].sc.OnClick(tb[0], "LeftButton")
check(w47.details(LEAD)["name"] == LEAD, "details: and back")
ws_ = World([dict(name=SOLO, cls="MAGE", addon=True, role="DAMAGER", level=20, map="Elwynn Forest")])
click_minimap(ws_, SOLO)
check(tabs_(ws_, SOLO) == [], "details: no tabs for a player alone")
wr_ = World([dict(name="Raider %02d Longlastname" % i, cls=classes[i % 9], addon=True) for i in range(40)], raid=True)
wr_.run(4)
click_minimap(wr_, "Raider 00 Longlastname")
tr_ = tabs_(wr_, "Raider 00 Longlastname")
hr_ = wr_.clients["Raider 00 Longlastname"].eval("AllSetDetailsPanel.height")
cols_ = sorted({t.x for t in tr_})
check(len(tr_) == 40 and [t.name for t in tr_] == ["Raider %02d Longlastname" % i for i in range(40)]
      and len(cols_) == -(-40 // ((int(hr_) - 40 + 3) // 35)) and cols_ == [-2 + 35 * i for i in range(len(cols_))],
      "details: a raid of 40 in as many columns of tabs as the window's height needs, group order: %d tabs, "
      "columns %r, height %r" % (len(tr_), cols_, hr_))
check(not doll[12]["dashed"] and doll[12]["text"] == "" and doll[13]["dashed"] and doll[13]["text"] == "30",
      "details: at level 21 an empty ring slot is just not equipped, a trinket slot opens at 30")

# The bars use the modern unit frames' tintable health bar fill when the game has it, the old texture when it doesn't
def bar_texture(atlas):
    wb = World([dict(name=SOLO, cls="MAGE", addon=True, role="DAMAGER", level=20, map="Elwynn Forest")])
    if atlas:
        wb.clients[SOLO].execute("C_Texture = { GetAtlasInfo = function(name) return name == "
                                 "'UI-HUD-UnitFrame-Player-PortraitOff-Bar-Health-Status' and {} or nil end }")
    click_minimap(wb, SOLO)
    wb.details(SOLO)
    return wb.clients[SOLO].eval("(function() for _, l in ipairs(AllSetDetailsPanel.lines) do "
                                 "if l.bar then return l.bar.barTexture end end end)()")
check(bar_texture(True) == "UI-HUD-UnitFrame-Player-PortraitOff-Bar-Health-Status",
      "details: bars use the modern health bar atlas when the game has it")
check(bar_texture(False) == "Interface\\TargetingFrame\\UI-StatusBar", "details: the old bar texture without it")

# A slot no item fits yet at the player's level: a dashed grey frame with the level it opens at (Head and Neck 25,
# Trinkets 30, Shoulder 15, Holger, 4 Dec 2026; Finger 15, Back 3), "Available from level 15" in its tooltip; a slot with items from
# level 1 is just empty
for lvl, dashed, plain in ((10, {1: 25, 2: 25, 3: 15, 11: 15, 12: 15, 13: 30, 14: 30}, (15, 7, 19)),
                           (2, {1: 25, 2: 25, 3: 15, 11: 15, 12: 15, 13: 30, 14: 30, 15: 3}, (4,)),
                           (22, {1: 25, 2: 25, 13: 30, 14: 30}, (11, 15)), (25, {13: 30, 14: 30}, (1, 2, 11)),
                           (30, {}, (1, 2, 3, 11, 13, 14))):
    wl = World([dict(name=SOLO, cls="MAGE", addon=True, role="DAMAGER", level=lvl, map="Elwynn Forest",
                     equipped={5: 27, 16: 30}, durability={5: [90, 100], 16: [80, 105]}, spells=[5009])])
    click_minimap(wl, SOLO)
    dl = wl.details(SOLO)["doll"]
    got = {s: int(c["text"]) for s, c in dl.items() if c["dashed"]}
    check(got == dashed and all(dl[s]["textColor"] == (0.45, 0.45, 0.45) and dl[s]["dimmed"] for s in got)
          and all(not dl[s]["dashed"] and dl[s]["text"] == "" for s in plain),
          "details: slots not usable yet at level %d: %r" % (lvl, got))
    if lvl == 10:
        check(wl.hover(SOLO, "Equipment/", -11)[0] == ["Finger 1", "Available from level 15"],
              "details: a slot not usable yet says from which level in its tooltip")
        check(dl[16]["icon"] == 130016 and dl[16]["text"] == "" and dl[16]["border"] is not None,
              "details: an item that requires no level: framed like any other: %r" % dl[16])
        tip = wl.hover(SOLO, "Equipment/", -16)
        check(tip[0][6] == "    Age  New",
              "details: no required level: aged from its item level, 30 at level 10: none: %r" % (tip,))
        # No wear & tear prints "0%", never "-0%" (Holger in game, 3 Dec 2026: the game's Lua rounds a tiny negative
        # number up to -0)
        wl.g(SOLO).DURABILITY[16][1] = 105
        wl.fire(SOLO, "UPDATE_INVENTORY_DURABILITY"); wl.run(2)
        tip = wl.hover(SOLO, "Equipment/", -16)
        check(tip[0][4:7] == ["Condition  100%", "    Durability  100%", "    Age  New"],
              "details: an item with no wear & tear shows 0%%, not -0%%: %r" % (tip,))

# Each item framed in its quality colour from Common up, as the character window does; a Poor item has no frame; a
# better item lasts longer (Holger, 3 Dec 2026)
wq = World([dict(name=SOLO, cls="MAGE", addon=True, role="DAMAGER", level=30, map="Elwynn Forest",
                equipped={1: 24, 4: 1, 5: 27, 16: 30})])
wq.clients[SOLO].execute("QUALITY_OF[50016] = 0; QUALITY_OF[50005] = 3; QUALITY_OF[50001] = 4")
click_minimap(wq, SOLO)
dq = wq.details(SOLO)["doll"]
check(dq[16]["border"] is None and dq[5]["border"] == (0.0, 0.44, 0.87) and dq[1]["border"] == (0.64, 0.21, 0.93),
      "details: a Poor item unframed, a Rare one in blue, an Epic one in purple: %r"
      % {s: dq[s]["border"] for s in (1, 5, 16)})
# An item that requires no level (the Ring of Iron Will on Forever, Holger in game, 3 Dec 2026) is aged from its item
# level: the helm, item level 24, is 6 levels old at 30; a shirt has no age
th = wq.hover(SOLO, "Equipment/", -1)[0]
ts = wq.hover(SOLO, "Equipment/", -4)[0]
check(th[6] == "    Age  Worn" and th[4].startswith("Condition  ") and th[4] != "Condition  Unknown"
      and ts[4:6] == ["Condition  Unknown", "    Age  None"],
      "details: no required level: age from the item level; a shirt none: %r %r" % (th, ts))
# An Heirloom scales with its wearer, so it is always new (Holger, 4 Dec 2026); a Legendary lasts 1.75 times the limit
wh = World([dict(name=SOLO, cls="MAGE", addon=True, role="DAMAGER", level=30, map="Elwynn Forest",
                equipped={1: 24})])
wh.clients[SOLO].execute("QUALITY_OF[50001] = 7")
click_minimap(wh, SOLO)
th = wh.hover(SOLO, "Equipment/", -1)[0]
check(th[1].startswith("|cff00ccff") and th[4] == "Condition  100%" and th[6] == "    Age  New",
      "details: an Heirloom is always new: %r" % (th,))
check(round(wq.g(SOLO).PR.AgeLimit(30, 5), 2) == round(wq.g(SOLO).PR.AgeLimit(30, 4) * 1.75 / 1.5, 2),
      "details: Legendary's age limit is 1.75 times Uncommon's")
check(not any(" · " in v or "ago" in v for v in eq.values()), "details: no source or age on any value")

# Pawn's upgrade arrows (Holger, 3 Dec 2026): with Pawn installed, AllSet asks it about the gear in the bags and marks the
# slot each upgrade would replace; the slots travel as one inline value, so the leader sees them without Pawn
PAWN = """
PawnIsInitialized = true
PAWN_UP = { [60001] = "|Hitem:50011|h", [60002] = false, [60004] = "|Hitem:50008|h", [60005] = false }
function PawnGetItemData(link) return { Link = link, ID = tonumber(link:match("item:(%d+)")) } end
function PawnIsItemAnUpgrade(item)
    local u = PAWN_UP[item.ID]
    if u == nil then return nil end
    return { { LocalizedScaleName = "Retribution", PercentUpgrade = 0.1, ExistingItemLink = u or nil } }
end
GEAR_DB = { [60001] = { "INVTYPE_FINGER", 15 }, [60002] = { "INVTYPE_HEAD", 18 }, [60003] = { "INVTYPE_TRINKET", 10 },
            [60004] = { "INVTYPE_FEET", 40 }, [60005] = { "INVTYPE_FINGER", 20 }, [60006] = { "INVTYPE_WEAPON", 18 } }
PAWN_UP[60006] = false
"""
pawn_party = [dict(name="Borin Stonehand", cls="WARRIOR", addon=True, role="DAMAGER", level=20, map="Westfall"),
              dict(name="Arin Lightbringer", cls="PALADIN", addon=True, role="TANK", level=21, map="Westfall",
                   equipped={3: 27, 5: 25, 11: 30, 12: 22},
                   contents={0: {1: [60001, 1], 2: [60002, 1], 3: [60003, 1], 4: [60004, 1]}}, lua=PAWN)]
wp = World(pawn_party)
wp.slash("Borin Stonehand", "")
wp.run(30)
up = wp.clients[LEAD].eval("PR.OwnRow('pawn').value")
check(up == g47.PR.ToBase36(1 + 1024) and up == "sh",
      "pawn: the ring replaces Finger 1, the helm fills the empty head; the trinket is no upgrade, the boots too high: %r" % up)
wp.clients[LEAD].execute("CONTENTS[0][5] = { 60005, 1 }")
check(wp.clients[LEAD].eval("PR.RefreshOwnRows('pawn') and PR.OwnRow('pawn').value") == g47.PR.ToBase36(1 + 1024 + 2048),
      "pawn: a second ring that replaces nothing named goes to the ring slot with the lower item level, Finger 2 here")
wp.clients[LEAD].execute("CONTENTS[0][5] = nil; PR.RefreshOwnRows('pawn')")
dpp = click_minimap(wp, LEAD)
arrows = wp.clients[LEAD].eval("(function() local t = {} for _, l in ipairs(AllSetDetailsPanel.lines) do "
                               "if rawget(l, 'doll') then for _, c in ipairs(l.dollCells) do "
                               "if c.shown and c.arrow.shown then t[#t + 1] = c.slot end end end end return t end)()")
check(sorted(arrows.values()) == [1, 11], "pawn: the arrow on Head and Finger 1 only: %r" % list(arrows.values()))
tip = wp.hover(LEAD, "Equipment/", -11)
check(tip[0][3] == g47.PR.UPGRADE_TEXT and tip[1][3] == (0.25, 0.9, 0.25)
      and g47.PR.UPGRADE_TEXT not in wp.hover(LEAD, "Equipment/", -3)[0],
      "pawn: the slot's tooltip says an upgrade is in the bags, in green, under the item level: %r" % (tip,))
# A one-handed weapon with the off hand empty: Pawn names no item it replaces (it fills the empty off hand), so the
# arrow goes on the empty Off Hand slot, which drew no arrow until 0.82-alpha (Holger, 4 Dec 2026: no arrow anywhere)
wp.clients[LEAD].execute("CONTENTS[0][5] = { 60006, 1 }")
wp.fire(LEAD, "BAG_UPDATE_DELAYED")
wp.run(2)
check(wp.clients[LEAD].eval("PR.OwnRow('pawn').value") == g47.PR.ToBase36(1 + 1024 + 65536),
      "pawn: a one-handed weapon that replaces nothing named goes to the empty off hand: %r"
      % wp.clients[LEAD].eval("PR.OwnRow('pawn').value"))
arrows = wp.clients[LEAD].eval("(function() local t = {} for _, l in ipairs(AllSetDetailsPanel.lines) do "
                               "if rawget(l, 'doll') then for _, c in ipairs(l.dollCells) do "
                               "if c.shown and c.arrow.shown then t[#t + 1] = c.slot end end end end return t end)()")
check(sorted(arrows.values()) == [1, 11, 17], "pawn: the arrow on the empty Off Hand slot too: %r" % list(arrows.values()))
tip = wp.hover(LEAD, "Equipment/", -17)
check(tip[0] == ["Off Hand", "Not equipped", "Condition  0%", g47.PR.UPGRADE_TEXT] and tip[1][3] == (0.25, 0.9, 0.25),
      "pawn: the empty slot's tooltip says an upgrade is in the bags, under Not equipped: %r" % (tip,))
check(g47.PR.UPGRADE_TEXT not in wp.hover(LEAD, "Equipment/", -18)[0],
      "pawn: an empty slot without an upgrade has no Pawn line")
wp.clients[LEAD].execute("CONTENTS[0][5] = nil")
wp.fire(LEAD, "BAG_UPDATE_DELAYED")
wp.run(2)

# Empty slots the player could fill (Holger's pick B, 4 Dec 2026): each counts in Condition as an item at 0%. Unit
# checks of PR.FillableSlot on hand-built cache values: the slot counts for something (not Shirt or Tabard), is open at
# the player's level (Head and Neck 25, Trinket 30, Shoulder 15, Finger 15, Back 3), the off hand only next to a one-handed main hand,
# the ranged slot not for Paladins, Druids and Shamans; a Pawn upgrade in the bags makes any empty slot one
cp = wp.clients[LEAD]
fill = cp.eval("""function(class, level, slot, mainLoc, upgrade)
    local g = "Player-0-FILL"
    PR.Put(g, "game.classFile", class, "local"); PR.Put(g, "game.level", level, "local")
    PR.Put(g, "game.itemEquipLocs", mainLoc and { [50016] = mainLoc } or nil, "local")
    local row = { known = true, slots = { [16] = mainLoc and { itemID = 50016 } or nil } }
    return PR.FillableSlot(g, slot, row, upgrade and { [slot] = true } or false) end""")
check([fill("WARRIOR", 14, 11), fill("WARRIOR", 15, 11), fill("WARRIOR", 2, 15), fill("WARRIOR", 3, 15),
       fill("WARRIOR", 1, 5), fill("WARRIOR", 1, 10)] == [False, True, False, True, True, True],
      "fill: a slot counts from the level it opens at: Finger 15, Back 3, chest and hands from 1")
# Holger's level 22 Paladin (4 Dec 2026): red bars on Head, Neck and both trinkets he had nothing to put in. Head and
# Neck count from 25, trinkets from 30; a Pawn upgrade for one in the bags makes it count before that
check([fill("PALADIN", 22, s) for s in (1, 2, 13, 14)] == [False] * 4
      and [fill("PALADIN", 24, s) for s in (1, 2)] == [False] * 2 and [fill("PALADIN", 25, s) for s in (1, 2)] == [True] * 2
      and [fill("PALADIN", 29, s) for s in (13, 14)] == [False] * 2 and [fill("PALADIN", 30, s) for s in (13, 14)] == [True] * 2
      and [fill("PALADIN", 22, s, None, True) for s in (1, 2, 13, 14)] == [True] * 4,
      "fill: Head and Neck count from level 25, trinkets from 30, earlier with a Pawn upgrade for them")
check([fill("WARRIOR", 14, 3), fill("WARRIOR", 15, 3), fill("WARRIOR", 14, 3, None, True)] == [False, True, True],
      "fill: Shoulder counts from level 15 (Holger, 4 Dec 2026; from 1 until then)")
check(not fill("WARRIOR", 60, 4) and not fill("WARRIOR", 60, 19) and not fill("WARRIOR", 60, 4, None, True),
      "fill: never Shirt or Tabard, not even with a Pawn upgrade (they count for nothing)")
check(fill("WARRIOR", 20, 17, "INVTYPE_WEAPON") and not fill("WARRIOR", 20, 17, "INVTYPE_2HWEAPON")
      and fill("WARRIOR", 20, 17) and fill("WARRIOR", 20, 17, "INVTYPE_2HWEAPON", True),
      "fill: the off hand next to a one-handed or no main hand, not next to a two-hander unless Pawn has one for it")
check([fill(c, 30, 18) for c in ("HUNTER", "WARRIOR", "ROGUE", "MAGE", "PRIEST", "WARLOCK")] == [True] * 6
      and [fill(c, 30, 18) for c in ("PALADIN", "DRUID", "SHAMAN")] == [False] * 3
      and fill("PALADIN", 30, 18, None, True),
      "fill: ranged for bows, guns, thrown and wands, not a relic, unless Pawn has one in the bags")
check(not cp.eval("PR.FillableSlot('Player-0-FILL', 1, { known = true, slots = { [1] = { itemID = 1 } } }, false)")
      and not cp.eval("PR.FillableSlot('Player-0-FILL', 1, { known = false, slots = {} }, false)"),
      "fill: an equipped slot or an unknown row is never one to fill")
# Condition with empty slots: Arin (paladin 21) with every slot filled but the off hand, next to a two-hander: the off
# hand doesn't count; with a one-hander it counts as an item at 0%, with the off hand's weight
tw = cp.eval("""function(mainLoc)
    local g = "Player-0-FILL"
    PR.Put(g, "game.classFile", "PALADIN", "local"); PR.Put(g, "game.level", 21, "local")
    PR.Put(g, "game.itemEquipLocs", { [50016] = mainLoc }, "local")
    local row = { known = true, slots = {} }
    for _, slot in ipairs(PR.EQUIPMENT_SLOTS) do
        if slot ~= 17 then row.slots[slot] = { itemID = 50000 + slot, durability = { 50, 100 } } end
    end
    local total, _, _, _, n, empty = PR.TotalWear(g, row)
    return total, n, empty end""")
t2, n2, e2 = tw("INVTYPE_2HWEAPON")
t1, n1, e1 = tw("INVTYPE_WEAPON")
SW = [1, .55, .75, 0, 1, .75, 1, .75, .55, .75, .55, .55, .7, .7, .55, 1, .55, .55, 0]   # PR.SLOT_WEIGHT
W = sum(SW) - SW[16]                                                                  # every slot but the off hand
check((round(t2, 3), e2) == (50, 0) and (round(t1, 3), e1) == (round((50 * W + 100 * .55) / (W + .55), 3), 1)
      and n1 == n2,
      "fill: Condition counts an empty off hand at 0%% only next to a one-hander: %r %r" % ((t2, e2), (t1, e1)))
# One wear & tear model (Wear.lua, review PR 2, 5 Dec 2026): PR.SlotWear(guid) works every slot out once from the
# cache, and the doll, Condition and its tooltip read it. Unit checks on hand-built cache values.
sw_set = cp.eval("""function(class, level, slots, quals, reqs, locs, pawn, skills)
    local g = "Player-0-WEAR"
    PR.Put(g, "game.classFile", class, "local"); PR.Put(g, "game.level", level, "local")
    PR.Put(g, "game.itemQualities", quals, "local"); PR.Put(g, "game.itemRequiredLevels", reqs, "local")
    PR.Put(g, "game.itemEquipLocs", locs, "local")
    local function Held(item, value)
        local e = PR.Entry(g, item)
        e.value, e.fp = value, value and tostring(value) or nil
    end
    local row = { known = true, slots = {} }
    for slot, s in pairs(slots or {}) do s.slot = slot; row.slots[slot] = s end
    Held("equipment", row)
    Held("pawn", pawn and { known = true, slots = pawn } or nil)
    Held("weaponSkills", skills and { known = true, skills = skills } or nil)
    return row end""")
SWG = "Player-0-WEAR"
sw = lambda: cp.eval("PR.SlotWear('%s')" % SWG)
same = cp.eval("function(a, b) return rawequal(a, b) end")
# Heirloom (quality 7): always new; a ring (no durability): judged by age alone; a shirt that requires no level: no
# age, counts for nothing
sw_set("WARRIOR", 30, cp.eval("""{ [5] = { itemID = 5, durability = { 40, 100 } }, [11] = { itemID = 11 },
                                   [4] = { itemID = 4 } }"""),
       cp.eval("{ [5] = 7, [11] = 2, [4] = 1 }"), cp.eval("{ [5] = 20, [11] = 25, [4] = 0 }"))
r = sw()
chest, ring, shirt = r.slots[5], r.slots[11], r.slots[4]
lim30 = cp.eval("PR.AgeLimit(30, 2)")
check(chest.age == 0 and chest.a == 0 and round(chest.w, 3) == 60 and round(chest.wear, 3) == 60 and chest.weight == 1,
      "wear: an Heirloom is always new; its wear & tear is what its durability lost", lua_plain(chest))
check(ring.age == 5 and ring.w is None and round(ring.wear, 3) == round(cp.eval("PR.AgeWear(5, nil, %r)" % lim30), 3)
      and ring.limit == lim30 and ring.weight == 0.55,
      "wear: a ring has no durability: its wear & tear is its age's share", lua_plain(ring))
check(shirt.age is False and shirt.wear is None and shirt.weight == 0,
      "wear: a shirt that requires no level has no age and counts for nothing", lua_plain(shirt))
fills = sum(r.slots[s].weight for s in range(1, 20) if r.slots[s].fill)
check(r.n == 2 and r.empty == 15 and round(r.total, 3) == round((60 + ring.wear * 0.55 + 100 * fills) / (1.55 + fills), 3)
      and r.worstSlot == 5
      and round(r.worst, 3) == 60 and r.reds == 0,
      "wear: the total is the weighted average of the counted items, the worst one named", lua_plain(r))
# Two-hander and an empty off hand: not one to fill; a one-hander: one to fill at 0%
sw_set("WARRIOR", 30, cp.eval("{ [16] = { itemID = 16, durability = { 100, 100 } } }"), cp.eval("{ [16] = 2 }"),
       cp.eval("{ [16] = 30 }"), cp.eval("{ [16] = 'INVTYPE_2HWEAPON' }"))
two = sw()
sw_set("WARRIOR", 30, cp.eval("{ [16] = { itemID = 16, durability = { 100, 100 } } }"), cp.eval("{ [16] = 2 }"),
       cp.eval("{ [16] = 30 }"), cp.eval("{ [16] = 'INVTYPE_WEAPON' }"))
one = sw()
check(not two.slots[17].fill and one.slots[17].fill and one.empty == two.empty + 1,
      "wear: an empty off hand next to a two-hander isn't one to fill, next to a one-hander it is")
# Hunter weights: the ranged slot 1, the main hand 0.55
sw_set("HUNTER", 30, cp.eval("""{ [16] = { itemID = 16, durability = { 50, 100 } },
                                  [18] = { itemID = 18, durability = { 100, 100 } } }"""),
       cp.eval("{ [16] = 2, [18] = 2 }"), cp.eval("{ [16] = 30, [18] = 30 }"))
h = sw()
check(h.slots[18].weight == 1 and h.slots[16].weight == 0.55 and cp.eval("PR.SlotWeight(18, 'WARRIOR')") == 0.55,
      "wear: for hunters the ranged slot counts 1 and the main hand 0.55")
# Relic classes: an empty ranged slot isn't one to fill for a Paladin, Druid or Shaman; one without any ranged skill
# can't use it
for cls, fill_ in (("PALADIN", False), ("DRUID", False), ("SHAMAN", False), ("WARRIOR", True)):
    sw_set(cls, 30, None)
    check(sw().slots[18].fill is fill_, "wear: an empty ranged slot to fill for a %s: %r" % (cls, fill_))
sw_set("MAGE", 30, None, None, None, None, None, cp.eval("{ swd = true }"))
check_all("wear: a Mage without Wands can't use the ranged slot, names what to learn",
          not_to_fill=not sw().slots[18].fill, names_wands=lua_plain(sw().slots[18].unusable) == ["Wands"])
# Worked out once: the same inputs hand out the same table and work nothing out; each input changed once is followed
sw_set("WARRIOR", 30, cp.eval("{ [5] = { itemID = 5, durability = { 40, 100 } }, [16] = { itemID = 16 } }"),
       cp.eval("{ [5] = 2, [16] = 2 }"), cp.eval("{ [5] = 20, [16] = 20 }"), cp.eval("{ [16] = 'INVTYPE_WEAPON' }"))
base = sw()
n0 = cp.eval("PR.slotWearComputes")
check(same(sw(), base) and cp.eval("PR.slotWearComputes") == n0, "wear: the same inputs: the same table, nothing worked out")
def follows(what, change, test):
    before = sw()
    n = cp.eval("PR.slotWearComputes")
    cp.execute(change.replace("G", "'%s'" % SWG))
    after = sw()
    check(not same(after, before) and cp.eval("PR.slotWearComputes") == n + 1 and test(before, after),
          "wear: worked out again when %s changes, and the value follows" % what)
follows("the equipment row", "local e = PR.Entry(G, 'equipment'); e.value = { known = true, slots = { [5] = "
        "{ slot = 5, itemID = 5, durability = { 10, 100 } }, [16] = { slot = 16, itemID = 16 } } }; e.fp = 'x2'",
        lambda b, a: round(a.slots[5].w, 3) == 90)
follows("the level", "PR.Put(G, 'game.level', 40, 'local')", lambda b, a: a.slots[16].age == 20 and b.slots[16].age == 10)
follows("the class", "PR.Put(G, 'game.classFile', 'HUNTER', 'local')", lambda b, a: a.slots[16].weight == 0.55)
follows("the item qualities", "PR.Put(G, 'game.itemQualities', { [5] = 2, [16] = 4 }, 'local')",
        lambda b, a: a.slots[16].limit > b.slots[16].limit)
follows("the required levels", "PR.Put(G, 'game.itemRequiredLevels', { [5] = 20, [16] = 38 }, 'local')",
        lambda b, a: a.slots[16].age == 2)
follows("the equip locations", "PR.Put(G, 'game.itemEquipLocs', { [16] = 'INVTYPE_2HWEAPON' }, 'local')",
        lambda b, a: b.slots[17].fill and not a.slots[17].fill)
follows("the Pawn row", "local e = PR.Entry(G, 'pawn'); e.value = { known = true, slots = { [17] = true } }; e.fp = 'p2'",
        lambda b, a: a.slots[17].fill)
follows("the weapon skills", "local e = PR.Entry(G, 'weaponSkills'); e.value = { known = true, skills = { bow = true } }; "
        "e.fp = 's2'", lambda b, a: a.slots[18].unusable is None)
follows("the durability minimum", "PR.SetDurabilityMin(40)", lambda b, a: a.red == 60 and b.red == 70)
cp.execute("PR.SetDurabilityMin(30)")
cp.execute("PR.players['%s'] = nil" % SWG)
bg = wp.guid(LEAD)
check(wp.clients["Borin Stonehand"].eval("(function() local r = PR.Row('%s', 'pawn') "
                                          "return r and r.pawn and r.slots[1] and r.slots[11] and not r.slots[3] end)()" % bg),
      "pawn: a leader without Pawn knows the slots from the inline value: %r"
      % (wp.clients["Borin Stonehand"].eval("(function() local r = PR.Row('%s', 'pawn') local t = {} "
                                            "if r then for k in pairs(r.slots or {}) do t[#t+1] = k end end "
                                            "return tostring(PR.RowStatus('%s', 'pawn')) .. ' ' .. table.concat(t, ',') end)()"
                                            % (bg, bg)),))
check(wp.clients["Borin Stonehand"].eval("PR.OwnRow('pawn').value") == "-", "pawn: without Pawn: -")
dec = lambda v: g47.PR.ITEM_BY_NAME["pawn"].decode(v)
check(not dec("-").pawn and dec("-").known and dec("0").pawn and not list(dec("0").slots.keys())
      and not dec("unknown").known and sorted(dec("sh").slots.keys()) == [1, 11],
      "pawn: decode no Pawn, none, unknown, slots: %r" % ([(dec(v).known, dec(v).pawn, sorted(dec(v).slots.keys()))
                                                          for v in ("-", "0", "unknown", "sh")],))
check(all(len(g47.PR.ToBase36(m)) <= 8 for m in (0, 2 ** 19 - 1)), "pawn: every slot set fits an inline value")
wp.clients[LEAD].execute("PR.ShowDebugCommand()")
dbp = wp.panel(LEAD)
check(re.match(r"Head, Finger 1 · local, ", dbp["rows"].get("Equipment/Pawn upgrades", "")),
      "pawn: the debug panel lists the slots: %r" % dbp["rows"].get("Equipment/Pawn upgrades"))
wp.clients["Borin Stonehand"].execute("PR.ShowDebugCommand()")
check(re.match(r"No Pawn · local, ", wp.panel("Borin Stonehand")["rows"].get("Equipment/Pawn upgrades", "")),
      "pawn: the debug panel says No Pawn without it")


# Another player's details: their rows over the network, no Drinks without mana, a row not here yet says why
w47.slash(LEAD, ""); w47.run(3.5)
borin47 = w47.guid("Borin Stonehand")
g47.PR.detailsPanel.ShowFor(g47.PR.detailsPanel, borin47)
db = w47.details(LEAD)
check(db["rows"]["Consumables/Buff food"] == "0 left" and db["bars"]["Consumables/Buff food"] == (0, 20, RED)
      and db["rows"]["Consumables/Plain food"] == "4 left" and db["bars"]["Consumables/Plain food"] == (4, 20, RED)
      and db["rows"]["Consumables/Good health potions"] == "0 left" and db["bars"]["Consumables/Good health potions"] == (0, 5, RED)
      and "Consumables/Drinks" not in db["rows"] and "Consumables/Good mana potions" not in db["rows"],
      "details: no Drinks and no Good mana potions row for a player without mana: %r" % db["groups"][2])
check(db["doll"][16]["icon"] == 130016 and db["doll"][1]["icon"] == 130001, "details: network equipment row")
dax47 = w47.guid("Dax Ironfoot")
g47.PR.detailsPanel.ShowFor(g47.PR.detailsPanel, dax47)
dd = w47.details(LEAD)
check(dd["groups"] == ["AddOns: Required = Unknown; Others = Unknown",
                       "Talents: Unspent talent points = Unknown; Last class trainer visit = Unknown; Spells to learn = Unknown; "
                       "Weapon skills = Unknown",
                           "Bags: Bags = Unknown",
                           "Consumables: Buff food = Unknown; Plain food = Unknown; Drinks = Unknown; "
                           "Good health potions = Unknown; Good mana potions = Unknown",
                           "Equipment: Condition = Unknown"],      # Condition's key, where its value goes (5 Dec 2026)
      "details: a player without AllSet: every key says Unknown: %r" % dd["groups"])
check(not dd["icons"] and not dd["textColors"], "details: unknown rows: no icon, no colour: %r" % dd["icons"])
# Unspent talent points: one is already too many
wt = World([dict(name=SOLO, cls="MAGE", addon=True, role="DAMAGER", level=20, map="Elwynn Forest", unspent=2)])
click_minimap(wt, SOLO)
t = wt.details(SOLO)
check(t["rows"]["Talents/Unspent talent points"] == "2 unspent"
      and t["textColors"]["Talents/Unspent talent points"] == (1, 0.3, 0.3) and not t["icons"],
      "details: unspent talent points: \"2 unspent\" in red")

# Where it opens: below and left of the minimap button, alone; /allset debug opens the debug panel in the middle
g47.PR.HideDebugPanel()
o = click_minimap(w47, LEAD)
dpf, dbf = g47.AllSetDetailsPanel, g47.AllSetDebugPanel
check(dpf.point == "TOPRIGHT" and w47.clients[LEAD].eval("AllSetDetailsPanel.rel == AllSetMinimapButton")
      and dpf.relPoint == "BOTTOMLEFT" and w47.panel(LEAD) is None,
      "details: opens below and left of the minimap button, without the debug panel")
w47.slash(LEAD, "debug")
check(dbf.IsShown(dbf) and dbf.point == "CENTER", "details: /allset debug opens the debug panel in the middle")
# Each is dragged on its own and keeps its own place
dbf.left, dbf.top = 900, 700
dpf.left, dpf.top = 400, 650
dbf.sc.OnDragStart(dbf)
check(dpf.point == "TOPRIGHT" and (dpf.left, dpf.top) == (400, 650),
      "details: dragging the debug panel leaves the details panel where it is")
dbf.sc.OnDragStop(dbf)
check(saved(g47, "debugPos").x == 900 and saved(g47, "detailsPos") is None, "details: only the debug panel's place is saved")
dpf.left, dpf.top = 120.4, 640.6
dpf.sc.OnDragStart(dpf); dpf.sc.OnDragStop(dpf)
check(saved(g47, "detailsPos").x == 120 and saved(g47, "detailsPos").y == 641 and saved(g47, "debugPos").x == 900,
      "details: its own place is saved apart from the debug panel's")
g47.PR.HideDetailsPanel(); g47.PR.HideDebugPanel()
click_minimap(w47, LEAD)
w47.slash(LEAD, "debug")
check((dpf.point, dpf.x, dpf.y) == ("TOPLEFT", 120, 641) and (dbf.point, dbf.x, dbf.y) == ("TOPLEFT", 900, 700),
      "details: both open where they were left")
# A saved place keeps only the corner, never a width: dragged and opened again, still 300 px (Holger in game, 3 Dec 2026,
# thought it looked 270; his screenshot measures 300)
check(dpf.w == 2 * 276 + 16 + 24 and sorted(saved(g47, "detailsPos").keys()) == ["x", "y"],
      "details: still as wide after a drag and reopening: %r" % ((dpf.w, list(saved(g47, "detailsPos").keys())),))
# The game's own window (Holger, 3 Dec 2026, like the Reputation window): ButtonFrameTemplate when the game has it, its
# portrait, close button and inset; the name in the title bar; the panel's own dark frame without it
ww = World([dict(name=SOLO, cls="PALADIN", addon=True, role="TANK", level=20, map="Elwynn Forest", window=True)])
click_minimap(ww, SOLO)
wd_ = ww.details(SOLO)
wf = ww.g(SOLO).AllSetDetailsPanel
check(wf.template == "ButtonFrameTemplate" and wf.window and wf.buttonBarHidden
      and ww.clients[SOLO].eval("AllSetDetailsPanel.close == AllSetDetailsPanel.CloseButton and AllSetDetailsPanel.portrait "
                                "== AllSetDetailsPanel.PortraitContainer.portrait")
      and wf.portrait.portraitUnit == "player"
      and (wf.title.point, wf.title.y) == ("TOP", -5) and wd_["title"] == SOLO
      and wf.Inset.point == "BOTTOMRIGHT" and not ww.g(SOLO).AllSetDebugPanel.window,
      "details: in the game's own window, the face in its portrait, the name in its title bar; the debug panel not")
check(ww.clients[SOLO].eval("AllSetDetailsPanel.title.parent == AllSetDetailsPanel.titleLayer")
      and wf.titleLayer.level > wf.GetFrameLevel(wf),
      "details: the name on a layer above the template's title bar art, which covered it in game")
dpf0_ = g47.AllSetDetailsPanel
bt_ = [d.obj.bar.text for d in list(dpf0_.drawn.values())[:dpf0_.drawnCount] if d.kind == "row" and d.obj.bar and d.obj.bar.shown]
check(bt_ and all(t.fontFlags == "OUTLINE" for t in bt_), "details: the text on the bars outlined, readable over the fill")
check(not g47.AllSetDetailsPanel.window and g47.AllSetDetailsPanel.template == "BackdropTemplate",
      "details: the panel's own dark frame when the game has no ButtonFrameTemplate")
# The groups are the character window's header plates (Holger, 3 Dec 2026): always open, nothing to click; gold keys
# (GameFontNormalSmall), every other row on a faint stripe, none behind the paper doll
dpf_ = g47.AllSetDetailsPanel
plates = [d.obj for d in list(dpf_.drawn.values())[:dpf_.drawnCount] if d.kind == "cat"]
check([p.label.text for p in plates] == DETAILS and all(not p.sc.OnClick and not p.minus.shown and not p.plus.shown
                                                        and p.kind == "Frame" for p in plates),
      "details: header plates with the names, no minus or plus, nothing to click")
check(saved(g47, "detailsCollapsed") is None, "details: nothing closed, nothing saved")
rows_ = [d for d in list(dpf_.drawn.values())[:dpf_.drawnCount] if d.kind == "row"]
stripes = [(d.path, d.obj.key.text, d.obj.stripe.shown) for d in rows_]
check([x[2] for x in stripes if x[0] == "Bags"] == [False, True]
      and [x[2] for x in stripes if x[0] == "Consumables"] == [False, True, False, True, False]
      and [x[2] for x in stripes if x[0] == "Equipment"] == [False, False],
      "details: every other row of a group on a stripe, the paper doll on none: %r" % stripes)
check(all(d.x == 10 for d in rows_), "details: keys start just inside the plate")
# No zone from the game: "Location unknown"; no SetPortraitTexture: the class icon as the portrait; no
# CLASS_ICON_TCOORDS: no class crest between the slots
wu = World([dict(name=SOLO, cls="PALADIN", addon=True, role="TANK", level=20, map=None)])
wu.clients[SOLO].execute("SetPortraitTexture = nil")
click_minimap(wu, SOLO)
check(wu.details(SOLO)["sub2"] == "Location unknown", "details: no zone: Location unknown: %r" % wu.details(SOLO)["sub2"])
pu = wu.g(SOLO).AllSetDetailsPanel.portrait
check(pu.tex == "Interface\\TargetingFrame\\UI-Classes-Circles"
      and (pu.tcL, pu.tcR, pu.tcT, pu.tcB) == (0, 0.25, 0.5, 0.75),
      "details: without SetPortraitTexture the portrait is the paladin's class icon: %r" % ((pu.tex, pu.tcL, pu.tcR, pu.tcT, pu.tcB),))
wv = World([dict(name=SOLO, cls="PALADIN", addon=True, role="TANK", level=20, map="Elwynn Forest")])
wv.clients[SOLO].execute("CLASS_ICON_TCOORDS = nil")
click_minimap(wv, SOLO)
figv = wv.clients[SOLO].eval("(function() for _, l in ipairs(AllSetDetailsPanel.lines) do if rawget(l, 'doll') "
                             "then return l.doll.figure end end end)()")
check(figv is not None and not figv.shown, "details: no class crest without CLASS_ICON_TCOORDS")

# The character in 3D between the slots (Holger, 3 Dec 2026), like the game's Character window: the whole body,
# 170 px wide and as tall as the doll, below the slots, while the game draws the player; the crest otherwise
DOLL_LUA = "(function() for _, l in ipairs(AllSetDetailsPanel.lines) do if rawget(l, 'doll') then return l.doll end end end)()"
wm = World([dict(name=SOLO, cls="PALADIN", addon=True, role="TANK", level=20, map="Elwynn Forest")])
gm = wm.g(SOLO)
click_minimap(wm, SOLO)
for _ in range(6):
    gm.PR.RefreshDetailsPanel()
dm = wm.clients[SOLO].eval(DOLL_LUA)
ch = dm.character
check(ch.kind == "PlayerModel" and ch.shown and ch.modelUnit == "player" and not dm.figure.shown
      and (ch.w, ch.h) == (170, 381) and (ch.point, ch.relPoint, ch.x, ch.y) == ("TOP", "TOP", 0, 0),
      "details: your own character in 3D between the slots, 170 x 381 (as tall as the paper doll), no crest: %r"
      % ((ch.kind, ch.shown, ch.modelUnit, dm.figure.shown, ch.w, ch.h),))
check(ch.setUnits == 1, "details: the game is given the character once, not on every redraw: %r" % ch.setUnits)
# Redraws never hide the character or its paper doll, not even for a moment: the game would reload the model, a black
# frame on every redraw (Holger in game, 3 Dec 2026)
def hides_of(*objs): return tuple(gm.rawget(o, "hides") or 0 for o in objs)
hides0 = hides_of(dm, ch)
for _ in range(10):
    gm.PR.RefreshDetailsPanel()
check(hides_of(dm, ch) == hides0 and dm.shown and ch.shown and ch.setUnits == 1,
      "details: redraws never hide the character or the paper doll: %r -> %r"
      % (hides0, hides_of(dm, ch)))
# A new equipment row (a gear swap) draws the character again, with what they wear now
wm.clients[SOLO].execute("EQUIPPED[10] = 25")
wm.fire(SOLO, "PLAYER_EQUIPMENT_CHANGED", 10, False)
wm.run(2)
gm.NOW = wm.now; gm.PR.RefreshDetailsPanel()
check(ch.setUnits == 2, "details: an equipment change draws the character again: %r" % ch.setUnits)
# Closed, nothing is drawn or loaded
gm.PR.HideDetailsPanel()
wm.run(5)
check(ch.setUnits == 2 and not gm.AllSetDetailsPanel.shown, "details: no character loaded while the panel is closed")

# A party member: in 3D while near, the crest while out of sight (too far, another zone) or offline, and back
wp = World(details_party())
gp = wp.g(LEAD)
borin = wp.guid("Borin Stonehand")
wp.slash(LEAD, ""); wp.run(3.5)
gp.NOW = wp.now
gp.PR.detailsPanel.ShowFor(gp.PR.detailsPanel, borin)
wp.details(LEAD)
dp = wp.clients[LEAD].eval(DOLL_LUA)
unit = gp.PR.Get(borin, "game.unit")
check(dp.character.shown and dp.character.modelUnit == unit and unit.startswith("party") and not dp.figure.shown,
      "details: a party member nearby in 3D: %r" % ((dp.character.shown, dp.character.modelUnit, unit),))
def set_member(field, value):
    wp.clients[LEAD].execute("for _, m in ipairs(ROSTER) do if m.guid == '%s' then m.%s = %s end end"
                             % (borin, field, value))
    gp.PR.RefreshDetailsPanel()
set_member("unseen", "true")
check(not dp.character.shown and dp.figure.shown and gp.PR.Get(borin, "game.visible") is False,
      "details: out of sight, the crest instead of the character")
set_member("unseen", "false")
check(dp.character.shown and not dp.figure.shown and dp.character.setUnits == 2,
      "details: back in sight, the character is drawn again: %r" % dp.character.setUnits)
set_member("online", "false")
check(not dp.character.shown and dp.figure.shown, "details: offline, the crest")
# Garbage: a redraw makes almost none (it redraws twice a second)
click_minimap(w47, LEAD)
g47.collectgarbage("collect"); g47.collectgarbage("stop")
k0 = g47.collectgarbage("count")
for _ in range(120):
    g47.PR.RefreshDetailsPanel()
kb = g47.collectgarbage("count") - k0
g47.collectgarbage("restart")
check(kb / 120 < 1, "details: a redraw makes less than 1 KB of garbage (%.2f KB)" % (kb / 120))
g47.PR.HideDetailsPanel(); g47.PR.HideDebugPanel()

# 47b. The bars' tooltips (Holger, 3 Dec 2026): each bar lists what it counts, item by item, and what doesn't count,
# then its colour scale. The lists are rows of their own (bagList, foodList), fetched only while the mouse is on a bar:
# a check never asks for them
def tips_party():
    p = party()
    # Borin, warrior level 20 (no mana, 940 health): backpack, a 20-slot bag and a reagent bag; buff food (Blood
    # Sausage, level 15), Cornbread (15) in two bags, Bread (level 1, too low), Melon Juice (a drink: no mana, left
    # out), Minor Healing Potion (80 health, 9%, too little), Healing Potion (320, 34%), a Healthstone (never counted),
    # Greater Healing Potion (21, too high),
    # a bandage (not food at all)
    p[1]["bags"] = {0: dict(total=16, free=2), 1: dict(total=20, free=10),
                    5: dict(total=6, free=4, **{"class": 1, "sub": 11})}
    p[1]["contents"] = {0: {1: [3220, 3], 2: [4542, 10], 3: [1205, 5], 4: [4540, 20], 5: [118, 5], 6: [1251, 10],
                            7: [929, 2], 8: [5512, 1], 9: [1710, 1]}, 1: {1: [4542, 4]}}
    return p


def tip_lines(w, viewer, row):
    """The tooltip of a bar in the open details panel, with the mouse staying on it"""
    t = w.g(viewer).DEBUG_HOVER(row, "bar", "AllSetDetailsPanel", True)
    return None if t is None else list(t.lines.values())


def tip_now(w, viewer):
    """The tooltip as it is now, after the panel's next redraw"""
    w.details(viewer)
    return list(w.g(viewer).GameTooltip.lines.values())


def kinds_sent(w, start, item=None):
    return [m for _, m, _ in w.sent[start:] if item is None or wire(m)[1].get("item") == item]


w47b = World(tips_party())
for n_ in (LEAD, "Borin Stonehand"):
    w47b.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
w47b.run(4)
gb47b = w47b.g("Borin Stonehand")
check(gb47b.PR.OwnRow("foodList").value == "3220:3:b,4542:14:f,4540:20:f:l,118:5:h:w9,929:2:h:34,5512:1:h:s,1710:1:h:h",
      "tooltips: the food list: every food, drink and potion with its count, kinds and why it doesn't count, stacks "
      "added up, no drinks without mana, Healthstones never counted, no bandage: %s" % gb47b.PR.OwnRow("foodList").value)
check(gb47b.PR.OwnRow("food").value == "3,14,-,2,-", "tooltips: the food row counts what the list says counts: %s"
      % gb47b.PR.OwnRow("food").value)
check(gb47b.PR.OwnRow("bagList").value == "0:0:2/16,1:?:10/20,5:35000:4/6:1.11",
      "tooltips: the bag list: each bag, its item ID (0 the backpack, ? unknown), free and total slots, a special "
      "bag's type: %s" % gb47b.PR.OwnRow("bagList").value)
start = len(w47b.sent)
w47b.slash(LEAD, ""); w47b.run(30)
check(not kinds_sent(w47b, start, "bagList") and not kinds_sent(w47b, start, "foodList"),
      "tooltips: a check never asks for the lists")
g47b = w47b.g(LEAD)
B = w47b.guid("Borin Stonehand")
check(g47b.PR.RowStatus(B, "foodList") == "pending" and g47b.PR.RowStatus(B, "food") == "here",
      "tooltips: the list's fingerprint is heard, its row isn't fetched")
g47b.TICK()
g47b.PR.ShowDetailsPanel(B)
w47b.details(LEAD)
w47b.run(3)         # let the first fingerprints settle
# Cache: a player is in sync without the lists
start = len(w47b.sent)
t = tip_lines(w47b, LEAD, "Consumables/Plain food")
check(t == ["Plain food", "Checking...", " ", " "], "tooltips: until the list is here: Checking... and the scale: %r" % t)
w47b.run(2)
asked = kinds_sent(w47b, start)
check([kind_letter(m) for m in asked] == ["K", "I"] and is_kind(asked[0], "K", "foodList"),
      "tooltips: the mouse on the bar asks for that player's list alone, and it comes: %r" % asked)
t = tip_now(w47b, LEAD)
check(t == ["Plain food", "|cffffffffItem 4542|r |cffffffff×14|r  Level 15", "With buff food  17", "Not counted",
            "Item 4540 ×20  Level 1, too low", " ", " "],
      "tooltips: once here, the tooltip fills again by itself: what counts, its count and level, plain food with the "
      "buff food (its colour, Holger's pick A, 5 Dec 2026), then what doesn't and why: %r" % t)
check(g47b.PR.barScale.value == 17 and g47b.PR.barScale.shown, "tooltips: the Plain food scale marks plain food and "
      "buff food together, what its colour says (%r)" % g47b.PR.barScale.value)
check(g47b.PR.barScale.ticks[1].text == "0" and g47b.PR.barScale.ticks[4].text == "20 or more",
      "tooltips: food's scale runs from 0 to 20 or more")
g47b.GameTooltip.Hide(g47b.GameTooltip)
t = tip_lines(w47b, LEAD, "Consumables/Good health potions")
# In plain words (Holger, 4 Dec 2026, after user tests): the rule once under the title with the number for this player
# (940 health: 94), what one potion heals, then why each other one doesn't count; Healthstones left out: not potions
check(t == ["Good health potions", "Each heals at least 10% of full health (94)",
            "|cffffffffItem 929|r |cffffffff×2|r  heals 34%", "Not counted",
            "Item 118 ×5  heals only 9%", "Item 1710 ×1  needs level 21", " ", " "],
      "tooltips: good health potions, from the same list without asking again: the rule with this player's number, "
      "what one potion heals; one under 10%% heals only that much, one above the player's level needs that level, "
      "a Healthstone isn't listed: %r" % t)
check(g47b.PR.barScale.value == 2 and g47b.PR.barScale.ticks[4].text == "5 or more left",
      "tooltips: potions' scale runs from 0 to 5 or more left, the bar's words")
g47b.GameTooltip.Hide(g47b.GameTooltip)
# A potion counts by the share of health or mana it restores (Holger, 4 Dec 2026: at level 22, 1 Healing Potion and 5
# Lesser Healing Potions showed "1 left", the Lesser ones "Level 3, too low")
_g = w47b.g(LEAD)
check([_g.PR.PotionAmount(x) for x in ("restores 140 to 180 health", "stellt 140 bis 180 punkt(e) gesundheit",
                                       "instantly restores 100 health", "restores 1,050 to 1,750 health",
                                       "stellt 1.050 bis 1.750 punkt(e) gesundheit", "restores health")]
      == [160, 160, 100, 1400, 1400, None],
      "potions: the amount: the average of a range, a single number, thousands separators in English and German, none")
_fit = lambda *a: list(_g.PR.PotionFit(*a))
check(_fit(160, 1030, 22, 3) == [None, 16] and _fit(80, 1030, 22, 1) == ["w", 8] and _fit(100, 1000, 22, 1) == [None, 10]
      and _fit(None, 1030, 22, 3) == ["l", None] and _fit(160, None, 22, 3) == ["l", None]
      and _fit(160, None, 22, 7) == [None, None] and _fit(None, None, 22, 6) == ["l", None],
      "potions: count from 10% of the maximum, the share rounded; with no amount or maximum, 15 levels decide")
p_pot = party()[:2]
p_pot[1]["contents"] = {0: {1: [929, 1], 2: [858, 5], 3: [118, 3], 4: [2455, 2]}}
w_pot = World(p_pot)
g_pot = w_pot.g("Borin Stonehand")
g_pot.UnitLevel = w_pot.clients["Borin Stonehand"].eval("function(u) if u == 'player' then return 22 end return 1 end")
g_pot.PR.RefreshOwnRows("food")
check(g_pot.PR.OwnRow("food").value == "0,0,-,6,-" and g_pot.PR.OwnRow("foodList").value == "929:1:h:31,858:5:h:16,118:3:h:w8",
      "potions: Holger's bags at level 22 (1030 health): the Healing Potion (31%%) and 5 Lesser Healing Potions (16%%) "
      "count, Minor Healing Potions (8%%) don't: %r %r" % (g_pot.PR.OwnRow("food").value, g_pot.PR.OwnRow("foodList").value))
g_pot.HEALTH_SECRET = True
g_pot.PR.RefreshOwnRows("food")
check(g_pot.PR.OwnRow("food").value == "0,0,-,6,-", "potions: maximum health secret (combat): the last one known still decides")
w_pot2 = World(p_pot)
g_pot2 = w_pot2.g("Borin Stonehand")
g_pot2.UnitLevel = w_pot2.clients["Borin Stonehand"].eval("function(u) if u == 'player' then return 22 end return 1 end")
g_pot2.UnitHealthMax = None
g_pot2.PR.RefreshOwnRows("food")
check(g_pot2.PR.OwnRow("food").value == "0,0,-,1,-" and g_pot2.PR.OwnRow("foodList").value == "929:1:h,858:5:h:l,118:3:h:l",
      "potions: a game that never said the maximum: 15 levels decide, as for food: %r" % g_pot2.PR.OwnRow("foodList").value)
w_pot.slash(LEAD, ""); w_pot.run(3.5)
gl_pot = w_pot.g(LEAD)
gl_pot.PR.ShowDetailsPanel(w_pot.guid("Borin Stonehand")); w_pot.run(1)
t = tip_lines(w_pot, LEAD, "Consumables/Good health potions")
w_pot.run(2)
t = tip_lines(w_pot, LEAD, "Consumables/Good health potions")
check(t[2:6] == ["|cffffffffItem 929|r |cffffffff×1|r  heals 31%",
                "|cffffffffItem 858|r |cffffffff×5|r  heals 16%", "Not counted", "Item 118 ×3  heals only 8%"],
      "potions: the leader's tooltip says what one of each potion heals: %r" % t)
gl_pot.GameTooltip.Hide(gl_pot.GameTooltip)
# The number in the rule is the leader's view of Borin's maximum health; unknown (secret, or never said): no number
_B = w_pot.guid("Borin Stonehand")
gl_pot.PR.Put(_B, "game.healthMax", 1030, "local")
gl_pot.UnitHealthMax = None
t = tip_lines(w_pot, LEAD, "Consumables/Good health potions")
check(t[1] == "Each heals at least 10% of full health (103)", "potions: the rule's number is 10%% of full health, "
      "kept while the game doesn't say it again: %r" % t[1])
gl_pot.GameTooltip.Hide(gl_pot.GameTooltip)
gl_pot.PR.Put(_B, "game.healthMax", None, "local")
t = tip_lines(w_pot, LEAD, "Consumables/Good health potions")
check(t[1] == "Each heals at least 10% of full health", "potions: no maximum known, no number: %r" % t[1])
gl_pot.GameTooltip.Hide(gl_pot.GameTooltip)
check(gl_pot.PR.Get(_B, "game.manaMax") is None, "potions: a warrior has no maximum mana")
# Mana potions: restores, of full mana; only Healthstones not counted: no Not counted heading
p_mana = party()[:3]
p_mana[2]["contents"] = {0: {1: [3385, 2], 2: [2455, 4], 3: [5512, 1]}}
w_mana = World(p_mana)
_cira = p_mana[2]["name"]
w_mana.g(_cira).UnitLevel = w_mana.clients[_cira].eval("function(u) if u == 'player' then return 20 end return 1 end")
w_mana.g(_cira).PR.RefreshOwnRows("food")
w_mana.slash(LEAD, ""); w_mana.run(3.5)
gm = w_mana.g(LEAD)
gm.PR.ShowDetailsPanel(w_mana.guid(_cira)); w_mana.run(1)
tip_lines(w_mana, LEAD, "Consumables/Good mana potions"); w_mana.run(2)
t = tip_lines(w_mana, LEAD, "Consumables/Good mana potions")
check(t[0] == "Good mana potions" and t[1] == "Each restores at least 10% of full mana (100)"
      and all(" restores " in x for x in t[2:-2]) and "Not counted" not in t,
      "potions: mana potions say restores, of full mana, with the number: %r %r" % (t, gm.PR.Get(w_mana.guid(_cira), "game.manaMax")))
gm.GameTooltip.Hide(gm.GameTooltip)
t = tip_lines(w_mana, LEAD, "Consumables/Good health potions")
check(t[1].startswith("Each heals at least 10% of full health") and "Not counted" not in t and "Item 5512" not in " ".join(t),
      "potions: a Healthstone alone isn't listed, so no Not counted heading: %r" % t)
gm.GameTooltip.Hide(gm.GameTooltip)

t = tip_lines(w47b, LEAD, "Consumables/Buff food")
check(t == ["Buff food", "|cffffffffItem 3220|r |cffffffff×3|r  Level 15", " ", " "], "tooltips: buff food: %r" % t)
g47b.GameTooltip.Hide(g47b.GameTooltip)
start = len(w47b.sent)
t = tip_lines(w47b, LEAD, "Bags/Bags")
w47b.run(2)
t = tip_now(w47b, LEAD)
check(t == ["Bags", "Backpack  2 / 16 free", "Bag 1  10 / 20 free", "Click: what is in them", " ", " "],
      "tooltips: Bags lists each normal bag, by name or its slot when the game doesn't say which bag: %r" % t)
check(abs(g47b.PR.barScale.value - 24 * 100 / 36) < 0.01 and g47b.PR.barScale.ticks[1].text == "0% used",
      "tooltips: the bag scale marks the share used")
check([kind_letter(m) for m in kinds_sent(w47b, start)] == ["K", "I"], "tooltips: the bag list asked for once")
g47b.GameTooltip.Hide(g47b.GameTooltip)
t = tip_lines(w47b, LEAD, "Bags/Reagent Bag")
check(t == ["Reagent Bag", "Item ID 35000  4 / 6 free", "Click: what is in them", " ", " "], "tooltips: a special bag lists its bags only: %r" % t)
g47b.GameTooltip.Hide(g47b.GameTooltip)

# A change while nobody looks costs one F message, no row; the next look asks for the new one
gb47b.CONTENTS[0][2][2] = 9
w47b.fire("Borin Stonehand", "BAG_UPDATE_DELAYED")
start = len(w47b.sent)
w47b.run(40)
check(not kinds_sent(w47b, start, "foodList") and g47b.PR.RowStatus(B, "foodList") == "pending",
      "tooltips: a changed list isn't fetched while nobody looks: %r" % kinds_sent(w47b, start))
t = tip_lines(w47b, LEAD, "Consumables/Plain food")
check(t[1] == "|cffffffffItem 4542|r |cffffffff×14|r  Level 15",
      "tooltips: while the new list is on its way, the last one held is shown, not Checking...: %r" % t)
start = len(w47b.sent)
w47b.run(2)
check([kind_letter(m) for m in kinds_sent(w47b, start)] == ["K", "I"],
      "tooltips: the list held is shown and the new one is still asked for: %r" % kinds_sent(w47b, start))
t = tip_now(w47b, LEAD)
check(t[1] == "|cffffffffItem 4542|r |cffffffff×13|r  Level 15", "tooltips: the new list replaces it by itself: %r" % t)
g47b.GameTooltip.Hide(g47b.GameTooltip)
# Your own panel: your own lists, nothing sent
start = len(w47b.sent)
g47b.PR.ShowDetailsPanel(g47b.PR.myGUID)
w47b.details(LEAD)
t = tip_lines(w47b, LEAD, "Consumables/Good health potions")
w47b.run(2)
check(t[0] == "Good health potions" and t[1] != "Checking..." and not kinds_sent(w47b, start, "foodList"),
      "tooltips: your own list is at hand, nothing asked: %r" % t)
g47b.GameTooltip.Hide(g47b.GameTooltip)
# The Cache category: lists never fetched don't make a player out of sync
g47b.PR.HideDetailsPanel()
open_panel(w47b, LEAD, LEAD)
cache = w47b.cache(LEAD)
check("Players in sync = 3 of 5" in cache, "tooltips: lists not fetched don't count against sync: " + cache[:200])
g47b.PR.HideDebugPanel()
# An AllSet without the lists: Unknown, older AllSet
w47c = World(tips_party())
w47c.clients["Borin Stonehand"].execute(
    "for i = #AllSet.ITEMS, 1, -1 do if AllSet.ITEMS[i].onDemand then AllSet.ITEM_BY_NAME[AllSet.ITEMS[i].name] = nil; "
    "table.remove(AllSet.ITEMS, i) end end")
w47c.slash(LEAD, ""); w47c.run(3.5)
g47c = w47c.g(LEAD)
g47c.TICK()
g47c.PR.ShowDetailsPanel(w47c.guid("Borin Stonehand"))
w47c.details(LEAD)
t = tip_lines(w47c, LEAD, "Consumables/Plain food")
check(t == ["Plain food", "Unknown, older AllSet", " ", " "], "tooltips: an AllSet without the lists: %r" % t)
g47c.GameTooltip.Hide(g47c.GameTooltip)

# 47d. The bag window (Holger, 4 Dec 2026): a click on a Bags row shows that player's bags of that type, with what is
# in them. The contents are a row of their own (bagContents), fetched only while the window shows them
BC = "0:0:16=3220x3,4542x10,1205x5,4540x20,118x5,1251x10,929x2,5512,1710/1:?:20=4542x4/5:35000:6:1.11="
w47d = World(tips_party())
for n_ in (LEAD, "Borin Stonehand"):
    w47d.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
w47d.run(4)
gb47d = w47d.g("Borin Stonehand")
check(gb47d.PR.OwnRow("bagContents").value == BC,
      "bag window: the row: each bag, its item ID, slots and type, then every slot in order, a stack's count, "
      "empty slots at the end left out: %s" % gb47d.PR.OwnRow("bagContents").value)
start = len(w47d.sent)
w47d.slash(LEAD, ""); w47d.run(30)
check(not kinds_sent(w47d, start, "bagContents"), "bag window: a check never asks for what is in the bags")
g47d = w47d.g(LEAD)
B = w47d.guid("Borin Stonehand")
check(g47d.PR.RowStatus(B, "bagContents") == "pending", "bag window: its fingerprint is heard, its row isn't fetched")
g47d.TICK()
g47d.PR.ShowDetailsPanel(B)
w47d.details(LEAD)
check(not g47d.DEBUG_BAGS().shown, "bag window: closed until a row is clicked")
t = tip_lines(w47d, LEAD, "Bags/Bags")
check(t[-3] == "Click: what is in them", "bag window: the Bags bar's tooltip says a click shows what is in them: %r" % t)
start = len(w47d.sent)
check(g47d.DEBUG_CLICK("Bags/Bags", "bar"), "bag window: the Bags bar takes a click")
d = g47d.DEBUG_BAGS()
check(d.shown and d.title == "Borin Stonehand: Bags" and d.status == "Checking..." and not list(d.bags.values()),
      "bag window: opens at once, Checking... until the bags are here: %r" % [d.shown, d.title, d.status])
check(g47d.DEBUG_ROW_SELECTED("Bags/Bags") and not g47d.DEBUG_ROW_SELECTED("Bags/Reagent Bag"),
      "bag window: the row clicked shows a gold outline, the other doesn't")
check(list(g47d.GameTooltip.lines.values())[-3] == "Click: close the bag window",
      "bag window: the tooltip under the mouse says what a click does now: %r" % list(g47d.GameTooltip.lines.values()))
g47d.GameTooltip.Hide(g47d.GameTooltip)
w47d.run(3)
w47d.details(LEAD)
sent = kinds_sent(w47d, start, "bagContents")
check([kind_letter(m) for m in sent] == ["K", "I"] and B[-8:] in sent[0],
      "bag window: the click asks for that player's bags alone, and they come: %r" % sent)
d = g47d.DEBUG_BAGS()
check(d.status is False and list(d.bags.values()) == ["Backpack  7 / 16 free", "Bag 1  19 / 20 free"],
      "bag window: Bags shows the normal bags only, each with its name and free slots: %r" % list(d.bags.values()))
slots = list(d.slots.values())
check(len(slots) == 36 and slots[:10] == ["3220 x3", "4542 x10", "1205 x5", "4540 x20", "118 x5", "1251 x10",
                                          "929 x2", "5512", "1710", ""] and slots[16] == "4542 x4" and slots[17] == "",
      "bag window: every slot in order, a stack's count, empty slots empty: %r" % slots[:18])
item = list(d.cells.values())[7]
item.sc.OnEnter(item)
check(g47d.GameTooltip.item == "id:5512", "bag window: hovering a slot shows the game's tooltip of its item: %r"
      % g47d.GameTooltip.item)
g47d.GameTooltip.Hide(g47d.GameTooltip)
# The other row switches, the same row closes
check(g47d.DEBUG_CLICK("Bags/Reagent Bag", 0), "bag window: the Reagent Bag key takes a click")
w47d.details(LEAD)
d = g47d.DEBUG_BAGS()
check(d.shown and d.title == "Borin Stonehand: Reagent Bag" and len(list(d.bags.values())) == 1
      and list(d.bags.values())[0].endswith("6 / 6 free") and list(d.slots.values()) == [""] * 6,
      "bag window: a special bag's row shows its bags only: %r" % [d.title, list(d.bags.values())])
check(g47d.DEBUG_ROW_SELECTED("Bags/Reagent Bag") and not g47d.DEBUG_ROW_SELECTED("Bags/Bags"),
      "bag window: the outline moves to the row clicked")
g47d.DEBUG_CLICK("Bags/Reagent Bag", "bar")
w47d.details(LEAD)
check(not g47d.DEBUG_BAGS().shown and not g47d.DEBUG_ROW_SELECTED("Bags/Reagent Bag"),
      "bag window: clicking the same row again closes it, and its outline goes")
# A change while the window shows it is fetched again; while it is closed, it isn't
g47d.DEBUG_CLICK("Bags/Bags", "bar")
gb47d.CONTENTS[1][2] = gb47d.CONTENTS[1][1]
gb47d.CONTENTS[1][1] = None
w47d.fire("Borin Stonehand", "BAG_UPDATE_DELAYED")
start = len(w47d.sent)
for _ in range(80):
    w47d.run(0.5); w47d.details(LEAD)
d = g47d.DEBUG_BAGS()
slots = list(d.slots.values())
check(slots[16] == "" and slots[17] == "4542 x4" and kinds_sent(w47d, start, "bagContents"),
      "bag window: a change while it shows is fetched and drawn: %r" % slots[16:18])
# No room right of the panel (and its side tabs): the bag window goes left of it, not over its tabs; with room, right
c47d = w47d.clients[LEAD]
c47d.execute("AllSetDetailsPanel.GetRect = function() return 1200, 100, 300, 500 end; AllSetDetailsPanel.tabsW = 40")
g47d.PR.RefreshBagWindow()
check(c47d.eval("AllSetBagWindow.point == 'TOPRIGHT' and AllSetBagWindow.rel == AllSetDetailsPanel")
      and c47d.eval("AllSetBagWindow.relPoint == 'TOPLEFT'") and c47d.eval("AllSetBagWindow.x == -4"),
      "bag window: no room right of the panel and its side tabs: opens left of the panel")
c47d.execute("AllSetDetailsPanel.GetRect = function() return 100, 100, 300, 500 end")
g47d.PR.RefreshBagWindow()
check(c47d.eval("AllSetBagWindow.point == 'TOPLEFT' and AllSetBagWindow.relPoint == 'TOPRIGHT' and AllSetBagWindow.x == 44"),
      "bag window: with room, right of the panel's side tabs")
c47d.execute("AllSetDetailsPanel.GetRect = nil")
g47d.PR.bagWindow.Hide(g47d.PR.bagWindow)
gb47d.CONTENTS[1][1] = gb47d.CONTENTS[1][2]
gb47d.CONTENTS[1][2] = None
w47d.fire("Borin Stonehand", "BAG_UPDATE_DELAYED")
start = len(w47d.sent)
for _ in range(80):
    w47d.run(0.5); w47d.details(LEAD)
check(not [m for m in kinds_sent(w47d, start, "bagContents") if m.startswith("K") or m.startswith("I")],
      "bag window: a change while it is closed isn't fetched: %r" % kinds_sent(w47d, start, "bagContents"))
# Another player's side tab: their bags of the same type; your own come at once, nothing asked
g47d.DEBUG_CLICK("Bags/Bags", "bar")
start = len(w47d.sent)
g47d.PR.ShowDetailsPanel(g47d.PR.myGUID)
w47d.details(LEAD)
d = g47d.DEBUG_BAGS()
check(d.shown and d.title == LEAD + ": Bags" and d.status is False and list(d.bags.values())
      and not kinds_sent(w47d, start, "bagContents"),
      "bag window: it follows the panel to another player, your own bags at once with nothing sent: %r"
      % [d.title, d.status, list(d.bags.values())])
# Closing the panel closes it
g47d.PR.HideDetailsPanel()
check(not g47d.DEBUG_BAGS().shown, "bag window: closing the details panel closes it")
# An AllSet without the row: Unknown, older AllSet
w47e = World(tips_party())
w47e.clients["Borin Stonehand"].execute(
    "for i = #AllSet.ITEMS, 1, -1 do if AllSet.ITEMS[i].name == 'bagContents' then "
    "AllSet.ITEM_BY_NAME.bagContents = nil; table.remove(AllSet.ITEMS, i) end end")
w47e.slash(LEAD, ""); w47e.run(3.5)
g47e = w47e.g(LEAD)
g47e.TICK()
g47e.PR.ShowDetailsPanel(w47e.guid("Borin Stonehand"))
w47e.details(LEAD)
g47e.DEBUG_CLICK("Bags/Bags", "bar")
w47e.details(LEAD)
d = g47e.DEBUG_BAGS()
check(d.status == "Unknown, older AllSet", "bag window: an AllSet without the row: %r" % d.status)

# The row read and decoded on its own: a random suffix from the item's link, a slot the game didn't give, a bag
# without contents, and rows that don't parse
w47f = World([dict(name=LEAD, cls="PALADIN", addon=True, bags={0: dict(total=4, free=1), 1: dict(total=2, free=2)},
                   contents={0: {1: [15210, 1, 1203], 2: [4542, 1], 4: [2589, 20]}})])
g47f = w47f.g(LEAD)
check(g47f.PR.OwnRow("bagContents").value == "0:0:4=15210s1203,4542,,2589x20/1:?:2=",
      "bag window: a random suffix travels with its item, a single item has no count: %s"
      % g47f.PR.OwnRow("bagContents").value)
dec = g47f.PR.ITEM_BY_NAME.bagContents.decode
v = dec("0:0:4=15210s1203,?,,2589x20/5:35000:6:1.11=765x4")
b0, b5 = v.bags[1], v.bags[2]
check(v.known and b0.total == 4 and b0.free == 1 and b0.slots[1].itemID == 15210 and b0.slots[1].suffix == 1203
      and b0.slots[1].count == 1 and b0.slots[2].unknown and b0.slots[3] is None and b0.slots[4].count == 20
      and b5.kind == "1.11" and b5.itemID == 35000 and b5.free == 5 and b5.slots[1].itemID == 765,
      "bag window: decoded: every slot, its count and suffix, a slot not given unknown, free slots counted")
v = dec("0:0:2=1,2,3,4")
check(v.known and v.bags[1].free == 0 and v.bags[1].slots[3] is None, "bag window: no more slots than the bag has")
check(not dec("unknown-api").known and not dec(None).known and len(list(dec("garbage").bags.values())) == 0,
      "bag window: an unknown row and one that doesn't parse")

# 47g. The talent window (Holger, 4 Dec 2026, his pick A): a click on the Unspent talent points row or the Last class trainer visit row in the Talents group
# opens the player's three trees as the game's talent window draws them. Each player's AllSet reads its own
# trees (layout, ranks, spells, arrows) and shares them as the talents row, fetched only while the details panel shows
# that player
WARRIOR_TABS = [(11650, "Arms", 132355), (11657, "Fury", 132347), (11670, "Protection", 134952)]
WARRIOR_NODES = [(1, 0, 0, 5, 5, 12282), (1, 0, 1, 5, 0, 16462, [4]), (1, 1, 0, 2, 0, 12285),
                 (1, 2, 1, 1, 0, 12292), (1, 2, 2, 3, 0, 12700), (2, 0, 1, 5, 3, 12321), (2, 1, 3, 5, 0, 12320, [8]),
                 (2, 1, 2, 2, 0, 12323), (3, 0, 0, 5, 0, 12298)]
TV = "5:132355:Arms=00559h6,0105cpa>21,10029h9,21019hg,22039ss/3:132347:Fury=01359i9,12029ib,13059i8>12" \
     "/0:134952:Protection=00059hm"


def talents_party():
    p = tips_party()
    p[1]["talent_tabs"], p[1]["talent_nodes"] = WARRIOR_TABS, WARRIOR_NODES
    return p


w47g = World(talents_party())
for n_ in (LEAD, "Borin Stonehand"):
    w47g.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
w47g.run(4)
gb47g = w47g.g("Borin Stonehand")
check(gb47g.PR.OwnRow("talents").value == TV,
      "talent window: the row: each tab's points, icon and name, then every talent by tier and column: tier, column, "
      "rank, max ranks, spell (base 36), arrows; a node outside every tab left out: %s" % gb47g.PR.OwnRow("talents").value)
start = len(w47g.sent)
w47g.slash(LEAD, ""); w47g.run(30)
check(not kinds_sent(w47g, start, "talents"), "talent window: a check never asks for the talent trees")
g47g = w47g.g(LEAD)
B = w47g.guid("Borin Stonehand")
check(g47g.PR.RowStatus(B, "talents") == "pending", "talent window: its fingerprint is heard, its row isn't fetched")
g47g.TICK()
start = len(w47g.sent)
g47g.PR.ShowDetailsPanel(B)
d = w47g.details(LEAD)
check("Talents/Talent trees" not in d["rows"] and list(d["groups"])[1].startswith(
      "Talents: Unspent talent points = None; Last class trainer visit = "),
      "talent window: no Talent trees row: %r" % d["groups"][1])
check(not kinds_sent(w47g, start, "talents"), "talent window: showing the details panel asks for nothing")
t = g47g.DEBUG_HOVER("Talents/Unspent talent points", 0, "AllSetDetailsPanel", True)
check(t is not None and list(t.lines.values()) == ["Talent trees", "Click: show the talent trees"],
      "talent window: the Unspent talent points row's tooltip says a click shows the trees: %r" % (t and list(t.lines.values())))
g47g.GameTooltip.Hide(g47g.GameTooltip)
check(not g47g.DEBUG_TALENTS().shown, "talent window: closed until a row is clicked")
check(g47g.DEBUG_CLICK("Talents/Unspent talent points", 0), "talent window: the Unspent talent points row takes a click")
w47g.details(LEAD)
check(g47g.DEBUG_TALENTS().shown, "talent window: the click opens it")
w47g.run(3)
w47g.details(LEAD)
sent = kinds_sent(w47g, start, "talents")
check([kind_letter(m) for m in sent] == ["K", "I"] and B[-8:] in sent[0],
      "talent window: opening it asks for the player's trees alone, and they come: %r" % sent)
g47g.DEBUG_CLICK("Talents/Last class trainer visit", 0)
w47g.details(LEAD)
check(not g47g.DEBUG_TALENTS().shown, "talent window: the Last class trainer visit row closes it too")
t = g47g.DEBUG_HOVER("Talents/Last class trainer visit", 0, "AllSetDetailsPanel", True)
check(t is not None and list(t.lines.values()) == ["Talent trees", "Click: show the talent trees"],
      "talent window: the Last class trainer visit row's tooltip says the same: %r" % (t and list(t.lines.values())))
g47g.GameTooltip.Hide(g47g.GameTooltip)
start = len(w47g.sent)
check(g47g.DEBUG_CLICK("Talents/Last class trainer visit", 0), "talent window: the Last class trainer visit row takes a click")
w47g.details(LEAD)
d = g47g.DEBUG_TALENTS()
check(d.shown and d.title == "Borin Stonehand: Talents" and d.status is False
      and list(d.trees.values()) == ["Arms 5", "Fury 3", "Protection 0"],
      "talent window: the three trees side by side, each with its name and points: %r" % [d.title, list(d.trees.values())])
check(g47g.DEBUG_ROW_SELECTED("Talents/Unspent talent points"), "talent window: the row clicked shows a gold outline")
g47g.DEBUG_HOVER("Talents/Unspent talent points", 0, "AllSetDetailsPanel", True)
check(list(g47g.GameTooltip.lines.values())[-1] == "Click: close the talent trees",
      "talent window: the tooltip under the mouse says what a click does now: %r" % list(g47g.GameTooltip.lines.values()))
g47g.GameTooltip.Hide(g47g.GameTooltip)
check(not kinds_sent(w47g, start, "talents"), "talent window: the trees are already here: the click asks for nothing")
tal = list(d.talents.values())
# 37 px talents 12 px apart, trees 204 px wide 8 px apart, from 14 px in; tiers from 74 px down
check(tal == ["24,-74 12282 5/5 taken 5", "73,-74 16462 0/5 dark", "24,-123 12285 0/2 dark",
              "73,-172 12292 0/1 dark", "122,-172 12700 0/3 dark",
              "285,-74 12321 3/5 taken 3", "334,-123 12323 0/2 dark", "383,-123 12320 0/5 dark",
              "448,-74 12298 0/5 dark"],
      "talent window: every talent in its tier and column (Fury's first column empty, its talents still in their "
      "columns), a taken one in colour with its rank, the rest dark: %r" % tal)
arrows = list(d.arrows.values())
check(arrows == ["91,-111>91,-172 grey", "383,-141>371,-141 grey"],
      "talent window: an arrow down and one across, grey from an untaken talent: %r" % arrows)
cell = list(d.cells.values())[0]
cell.sc.OnEnter(cell)
check(g47g.GameTooltip.spell == "id:12282" and list(g47g.GameTooltip.lines.values())[-1] == "Rank 5/5",
      "talent window: hovering a talent shows the game's spell tooltip and the player's rank: %r"
      % [g47g.GameTooltip.spell, list(g47g.GameTooltip.lines.values())])
g47g.GameTooltip.Hide(g47g.GameTooltip)
check(cell.icon.tex == 900000 + 12282 and list(d.cells.values())[1].icon.tex == 900000 + 16462,
      "talent window: each talent's own icon, from this client's game")
# A point spent while the window shows: fetched and drawn, the row and the window
gb47g.TALENT_NODES[2].rank = 1
w47g.fire("Borin Stonehand", "TRAIT_CONFIG_UPDATED")
start = len(w47g.sent)
for _ in range(10):
    w47g.run(0.5); w47g.details(LEAD)
d = g47g.DEBUG_TALENTS()
check(list(d.talents.values())[1] == "73,-74 16462 1/5 taken 1" and list(d.trees.values())[0] == "Arms 6"
      
      and any(is_kind(m, "F") and "talents" in fps_of(m) for _, m, _ in w47g.sent[start:])
      and [kind_letter(m) for m in kinds_sent(w47g, start, "talents")] == ["K", "I"],
      "talent window: a point spent is announced, fetched and drawn: %r" % [list(d.trees.values()),
                                                                          kinds_sent(w47g, start, "talents")])
check(list(d.arrows.values())[0].endswith("gold"), "talent window: the arrow from a taken talent is gold")
# The bag window and the talent window take turns beside the panel
g47g.DEBUG_CLICK("Bags/Bags", "bar")
w47g.details(LEAD)
check(g47g.DEBUG_BAGS().shown and not g47g.DEBUG_TALENTS().shown, "talent window: the bag window takes its place")
g47g.DEBUG_CLICK("Talents/Unspent talent points", 0)
w47g.details(LEAD)
check(g47g.DEBUG_TALENTS().shown and not g47g.DEBUG_BAGS().shown, "talent window: and gives it back")
# Your own trees at once, nothing asked
start = len(w47g.sent)
g47g.PR.ShowDetailsPanel(g47g.PR.myGUID)
d = w47g.details(LEAD)
t = g47g.DEBUG_TALENTS()
check(t.shown and t.title == LEAD + ": Talents"
      and list(t.trees.values()) == ["Holy 0", "Protection 0", "Retribution 13"] and not kinds_sent(w47g, start, "talents"),
      "talent window: it follows the panel to another player, your own trees at once with nothing sent: %r"
      % [list(t.trees.values())])
g47g.DEBUG_CLICK("Talents/Unspent talent points", 0)
w47g.details(LEAD)
check(not g47g.DEBUG_TALENTS().shown and not g47g.DEBUG_ROW_SELECTED("Talents/Unspent talent points"),
      "talent window: clicking the row again closes it, and its outline goes")
g47g.DEBUG_CLICK("Talents/Unspent talent points", 0)
g47g.PR.HideDetailsPanel()
check(not g47g.DEBUG_TALENTS().shown, "talent window: closing the details panel closes it")

# No points spent: None; a game without the API: Unknown, the game didn't say; an AllSet without the row: Unknown,
# older AllSet; an icon the game hasn't loaded: a question mark, asked to load, then drawn
p = talents_party()
p[1]["talent_nodes"] = [n[:4] + (0,) + n[5:] for n in WARRIOR_NODES]
p[2]["no_talent_trees"] = True
w47h = World(p)
w47h.slash(LEAD, ""); w47h.run(3.5)
g47h = w47h.g(LEAD)
g47h.TICK()
g47h.PR.ShowDetailsPanel(w47h.guid("Cira Moonwhisper"))
g47h.DEBUG_CLICK("Talents/Unspent talent points", 0)
w47h.details(LEAD); w47h.run(3)
check(w47h.g("Cira Moonwhisper").PR.OwnRow("talents").value == "unknown-api", "talent window: without the API: unknown-api")
w47h.details(LEAD)
d = g47h.DEBUG_TALENTS()
check(d.shown and d.status == "Unknown, the game didn't say" and not list(d.trees.values()),
      "talent window: without the trees, the window says so: %r" % [d.status])
g47h.PR.ShowDetailsPanel(w47h.guid("Borin Stonehand"))
w47h.details(LEAD); w47h.run(3)
w47h.details(LEAD)
check(list(g47h.DEBUG_TALENTS().trees.values()) == ["Arms 0", "Fury 0", "Protection 0"],
      "talent window: it follows the panel: %r" % list(g47h.DEBUG_TALENTS().trees.values()))
# An icon the game hasn't loaded: a question mark, the game asked to load it, then drawn
w47j = World(talents_party())
w47j.clients["Arin Lightbringer"].globals().SPELL_ICONS[12282] = False
w47j.slash(LEAD, ""); w47j.run(3.5)
g47j = w47j.g(LEAD)
g47j.TICK()
g47j.PR.ShowDetailsPanel(w47j.guid("Borin Stonehand"))
w47j.details(LEAD); w47j.run(3)
g47j.DEBUG_CLICK("Talents/Unspent talent points", 0)
w47j.details(LEAD); w47j.run(3)
w47j.details(LEAD)
d = g47j.DEBUG_TALENTS()
check(list(d.cells.values())[0].icon.tex == "Interface\\Icons\\INV_Misc_QuestionMark" and (g47j.SPELL_LOADS or 0) > 0,
      "talent window: an icon the game hasn't loaded: a question mark, and the game asked to load it: %r"
      % list(d.cells.values())[0].icon.tex)
g47j.SPELL_ICONS[12282] = None
w47j.run(0.5); w47j.details(LEAD)
d = g47j.DEBUG_TALENTS()
check(list(d.cells.values())[0].icon.tex == 900000 + 12282, "talent window: drawn once the game has it")
# An AllSet without the row
w47k = World(talents_party())
w47k.clients["Borin Stonehand"].execute(
    "for i = #AllSet.ITEMS, 1, -1 do if AllSet.ITEMS[i].name == 'talents' then "
    "AllSet.ITEM_BY_NAME.talents = nil; table.remove(AllSet.ITEMS, i) end end")
w47k.slash(LEAD, ""); w47k.run(3.5)
g47k = w47k.g(LEAD)
g47k.TICK()
g47k.PR.ShowDetailsPanel(w47k.guid("Borin Stonehand"))
g47k.DEBUG_CLICK("Talents/Unspent talent points", 0)
w47k.details(LEAD); w47k.run(3)
w47k.details(LEAD)
check(g47k.DEBUG_TALENTS().status == "Unknown, older AllSet", "talent window: an AllSet without the row: %r"
      % g47k.DEBUG_TALENTS().status)
# The row decoded on its own
dec = g47k.PR.ITEM_BY_NAME.talents.decode
v = dec("2:7:A b=00299h6>11>01,0z119hg/0::C=")
check(v.known and len(list(v.trees.values())) == 2 and v.trees[1].name == "A b" and v.trees[1].points == 2
      and v.trees[1].icon == 7 and v.trees[2].icon is None and len(list(v.trees[2].talents.values())) == 0
      and v.trees[1].talents[1].max == 9 and v.trees[1].talents[1].spellID == 12282
      and [(a.tier, a.col) for a in v.trees[1].talents[1].arrows.values()] == [(1, 1), (0, 1)]
      and v.trees[1].talents[2].col == 35 and v.trees[1].talents[2].rank == 1,
      "talent window: decoded: points, icon, name, every talent's place, ranks, spell and arrows")
check(not dec(None).known and not dec("unknown-api").known and len(list(dec("garbage").trees.values())) == 0,
      "talent window: a row missing, unknown, or one that doesn't parse")

# 48. The class trainer (Holger, 4 Dec 2026): when each player last visited their class trainer, and the trainer spells
# they have the level for and haven't learned. Only the game's own data: the trainer window's list, kept at each visit,
# and the spellbook. The visit level travels inline; the spell list (spells) only on hover.
MAGE_BOOK = [("Fireball", "Rank 4"), ("Frostbolt", "Rank 3"), ("Arcane Intellect", "Rank 2"), ("Frost Armor", ""),
             ("Blizzard", "Rank 1", True)]            # Blizzard: a future spell the spellbook shows, not learned
MAGE_TRAINER = dict(services=[
    dict(name="Frost", kind="header", collapsed=True),
    dict(name="Frostbolt", rank="Rank 3", kind="used", level=14, cost=900),
    dict(name="Frostbolt", rank="Rank 4", kind="available", level=18, cost=1800, reqs=[("Frostbolt (Rank 3)", True)],
         icon=135846),
    dict(name="Frost Nova", rank="Rank 1", kind="available", level=10, cost=400, icon=135848),
    dict(name="Ice Barrier", rank="Rank 2", kind="unavailable", level=20, cost=2000, reqs=[("Ice Barrier (Rank 1)", False)]),
    dict(name="Fire", kind="header"),
    dict(name="Fireball", rank="Rank 4", kind="used", level=18, cost=1800),
    dict(name="Fireball", rank="Rank 5", kind="unavailable", level=24, cost=5000, reqs=[("Fireball (Rank 4)", True)],
         icon=135812),
    dict(name="Blizzard", rank="Rank 1", kind="unavailable", level=20, cost=2000),     # no icon given
    dict(name="Frostbolt", rank="Rank 5", kind="unavailable", level=26, cost=6000, reqs=[("Frostbolt (Rank 4)", False)]),
])


def trainer_party():
    p = party()
    p[2].update(cls="MAGE", level=18, book=MAGE_BOOK, trainer=MAGE_TRAINER)
    return p


w48 = World(trainer_party())
for n_ in w48.clients:
    w48.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
w48.run(4)
C48 = "Cira Moonwhisper"
gc48, g48 = w48.g(C48), w48.g(LEAD)
check(gc48.PR.OwnRow("trainer").value == "x" and gc48.PR.OwnRow("spells").value == "x",
      "trainer: before a class trainer visit AllSet saw: not seen (x), and nothing unknown in the cache")
w48.slash(LEAD, ""); w48.run(4)
check(fps_of([m for s_, m, _ in w48.sent if is_answer(m) and s_ == C48][-1]).get("trainer") == "x",
      "trainer: travels inline in the answer")
C = w48.guid(C48)
g48.PR.ShowDetailsPanel(C)
dp = w48.details(LEAD)
check(dp["groups"][1] == "Talents: Unspent talent points = None; Last class trainer visit = Unknown; "
      "Spells to learn = Unknown; Weapon skills = 0 / 4" and "Talents/Last class trainer visit" not in dp["textColors"],
      "trainer: not seen at a class trainer yet: both rows Unknown, no colour: %r" % dp["groups"][1])

# A profession trainer, then a pet trainer: not the class trainer, nothing kept
gc48.TRAINER = trainer_table(w48.clients[C48], dict(tradeskill=True, services=MAGE_TRAINER["services"]))
w48.fire(C48, "TRAINER_SHOW"); w48.run(1)
gc48.TRAINER = trainer_table(w48.clients[C48], dict(services=[dict(name="Growl", rank="Rank 2", kind="available", level=10, cost=100)]))
w48.fire(C48, "TRAINER_SHOW"); w48.run(1)
check(saved(gc48, "trainer") is None, "trainer: a profession trainer and a pet trainer are not the class trainer")

# The class trainer, its Frost header closed and the unavailable spells hidden, as the player left them
gc48.TRAINER = trainer_table(w48.clients[C48], MAGE_TRAINER)
gc48.TRAINER_FILTER.unavailable = False
start = len(w48.sent)
w48.fire(C48, "TRAINER_SHOW"); w48.run(2)
visit48 = saved(gc48, "trainer")[C]
kept = [(s_.name, s_.rank, s_.level, s_.cost) for s_ in visit48.spells.values()]
check(visit48.level == 18 and gc48.EPOCH <= visit48.at <= gc48.time() and kept == [("Frostbolt", "Rank 4", 18, 1800), ("Frost Nova", "", 10, 400),
                                      ("Fireball", "Rank 5", 24, 5000), ("Blizzard", "", 20, 2000),
                                      ("Frostbolt", "Rank 5", 26, 6000)],
      "trainer: the visit keeps the level and every spell not learned, the later ones too (closed header and hidden "
      "ones included); not Ice Barrier, whose first rank is a talent the trainer doesn't teach; the rank from the "
      "requirement of the rank below, none for a first rank: %r" % kept)
check(gc48.TRAINER_FILTER.unavailable is False and gc48.TRAINER_FILTER.available is True
      and gc48.TRAINER.services[1].collapsed is True and not gc48.TRAINER.services[6].collapsed,
      "trainer: its filters and headers are put back as the player left them")
# A client whose filter call takes true/false only (Holger's error, 0.104-alpha), the player's own filter state false
gc48.TRAINER_FILTER_BOOLEAN_ONLY = True
gc48.TRAINER = trainer_table(w48.clients[C48], MAGE_TRAINER)
gc48.TRAINER_FILTER.unavailable = False
gc48.TRAINER_FILTER.used = False
w48.fire(C48, "TRAINER_SHOW"); w48.run(2)
check(saved(gc48, "trainer")[C].level == 18 and gc48.TRAINER_FILTER.unavailable is False
      and gc48.TRAINER_FILTER.used is False and gc48.TRAINER_FILTER.available is True,
      "trainer: a client taking only true/false for a filter: no error, the visit is kept, the player's filters put back")
gc48.TRAINER_FILTER_BOOLEAN_ONLY = None
gc48.TRAINER_FILTER.used = True
gc48.TRAINER_FILTER.unavailable = False
gc48.TRAINER = trainer_table(w48.clients[C48], MAGE_TRAINER)
w48.fire(C48, "TRAINER_SHOW"); w48.run(2)
check(gc48.PR.OwnRow("trainer").value == "2_18_-",
      "trainer: 2 spells the player has the level for and hasn't learned, none came in after the visit: %s"
      % gc48.PR.OwnRow("trainer").value)
check(gc48.PR.OwnRow("spells").value == "10:400:Frost Nova::135848,18:1800:Frostbolt:Rank 4:135846",
      "trainer: the spells row, by level, with each icon: %s" % gc48.PR.OwnRow("spells").value)
check(any(is_kind(m, "F") and fps_of(m).get("trainer") == "2_18_-" for s_, m, _ in w48.sent[start:] if s_ == C48),
      "trainer: the group hears the visit at once (F message)")
dp = w48.details(LEAD)
check(dp["groups"][1] == "Talents: Unspent talent points = None; Last class trainer visit = Level 18; Spells to learn = 2; "
      "Weapon skills = 0 / 4"
      and dp["textColors"].get("Talents/Last class trainer visit") == (0.25, 0.9, 0.25)
      and "Talents/Spells to learn" not in dp["textColors"],
      "trainer: Level 18 in green, 2 available in white (left on purpose): %r %r" % (dp["groups"][1], dp["textColors"]))

# Learns Frost Nova at the trainer: one fewer
gc48.BOOK[len(MAGE_BOOK) + 1] = w48.clients[C48].table_from(["Frost Nova", "Rank 1"])
w48.fire(C48, "SPELLS_CHANGED"); w48.run(31)
check(gc48.PR.OwnRow("trainer").value == "1_18_-", "trainer: a spell learned counts no more: %s" % gc48.PR.OwnRow("trainer").value)

# Four levels later without a visit: Blizzard (20) and Fireball 5 (24) came in after it: red
w48.member(C48)["level"] = 24
w48.sync_roster()
w48.fire(C48, "PLAYER_LEVEL_UP", 24); w48.run(31)
check(gc48.PR.OwnRow("trainer").value == "3_18_20",
      "trainer: 3 available, the lowest level after the visit 20: %s" % gc48.PR.OwnRow("trainer").value)
w48.slash(LEAD, ""); w48.run(4)
dp = w48.details(LEAD)
check(dp["groups"][1] == "Talents: Unspent talent points = None; Last class trainer visit = Level 18, new spells; "
      "Spells to learn = 3; Weapon skills = 0 / 4"
      and dp["textColors"].get("Talents/Last class trainer visit") == (1, 0.3, 0.3),
      "trainer: a spell came in after the visit: \"Level 18, new spells\" in red, the words say it, not the colour alone "
      "(Holger's pick A, 5 Dec 2026): %r %r" % (dp["groups"][1], dp["textColors"]))
check(not any(is_kind(m, "K", "spells") for _, m, _ in w48.sent), "trainer: a check never asks for the spell list")

# The tooltip on Spells to learn: the spells new since the visit in red, the ones left at the visit in grey, the cost
start = len(w48.sent)
t = w48.g(LEAD).DEBUG_HOVER("Talents/Spells to learn", 0, "AllSetDetailsPanel", True)
check(list(t.lines.values()) == ["Spells to learn", "Checking..."], "trainer: the tooltip until the list is here: %r"
      % list(t.lines.values()))
w48.run(2)
asked = kinds_sent(w48, start)
check([kind_letter(m) for m in asked] == ["K", "I"] and is_kind(asked[0], "K", "spells"),
      "trainer: the mouse on the row asks for that player's list alone, and it comes: %r" % asked)
lines = tip_now(w48, LEAD)
colors = [tuple(round(x, 2) for x in c.values()) for c in g48.GameTooltip.colors.values()]
Q = "|TInterface\\Icons\\INV_Misc_QuestionMark:16:16|t "
SILVER = "|TInterface\\MoneyFrame\\UI-SilverIcon:12:12:2:0|t"
check(lines == ["Spells to learn", "Level 18", "|T135846:16:16|t Frostbolt (Rank 4)  18" + SILVER, " ",
                "Level 20, new since the last visit", Q + "Blizzard  20" + SILVER, " ",
                "Level 24, new since the last visit", "|T135812:16:16|t Fireball (Rank 5)  50" + SILVER, " ",
                "Training cost  88" + SILVER],
      "trainer: the tooltip (Holger's pick A, 5 Dec 2026): a header per level, an empty line above each but the first, "
      "a level that came in after the visit says so, each spell on one line with its icon and its cost in coins, a "
      "spell the trainer gave no icon for a question mark, then an empty line and the cost in all: %r" % lines)
check(len(colors) == 11 and colors[1][:3] == (1, 0.82, 0) and colors[4][:3] == (1, 0.3, 0.3)
      and colors[2][:3] == (1, 1, 1) and colors[5][:3] == (1, 1, 1),
      "trainer: a level header gold, a level new since the visit red, every spell white: %r" % colors)
# The debug panel: the facts, with source and age
d = open_panel(w48, LEAD, C48)
check(re.fullmatch(r"Talents: Unspent talent points = 0 · network, [^;]+ ago; Last class trainer visit = Level 18 · "
                   r"network, [^;]+ ago; Spells to learn = 3 · after the visit from level 20 · network, [^;]+ ago; "
                   r"Weapon skills = None · network, [^;]+ ago",
                   d["groups"][2]) is not None, "trainer: debug panel: " + d["groups"][2])

# Paladin auras keep only their newest rank in the spellbook: a lower rank on the kept list counts as learned
gc48.BOOK[len(MAGE_BOOK) + 2] = w48.clients[C48].table_from(["Fireball", "Rank 6"])
w48.fire(C48, "SPELLS_CHANGED"); w48.run(31)
check(gc48.PR.OwnRow("trainer").value == "2_18_20", "trainer: a higher rank learned counts the lower one as learned: %s"
      % gc48.PR.OwnRow("trainer").value)

# The next visit: green again, the list now from this visit
gc48.TRAINER = trainer_table(w48.clients[C48], dict(services=[
    dict(name="Frostbolt", rank="Rank 4", kind="available", level=18, cost=1800, reqs=[("Frostbolt (Rank 3)", True)]),
    dict(name="Frostbolt", rank="Rank 5", kind="unavailable", level=26, cost=6000, reqs=[("Frostbolt (Rank 4)", False)])]))
w48.fire(C48, "TRAINER_SHOW"); w48.run(2)
check(gc48.PR.OwnRow("trainer").value == "1_24_-", "trainer: a new visit: Level 24, nothing after it: %s"
      % gc48.PR.OwnRow("trainer").value)

# Forever's trainer (Holger's level 22 Paladin, 4 Dec 2026): learned spells aren't listed, and a requirement the player
# has can come back as not met. Six spells to learn, not four: a rank whose lower rank is in the spellbook counts.
gc48.TRAINER = trainer_table(w48.clients[C48], dict(services=[
    dict(name="Frostbolt", rank="Rank 4", kind="available", level=18, cost=1800, reqs=[("Frostbolt (Rank 3)", False)]),
    dict(name="Arcane Intellect", rank="Rank 3", kind="available", level=24, cost=3000,
         reqs=[("Arcane Intellect (Rank 2)", None)]),
    dict(name="Ice Barrier", rank="Rank 2", kind="unavailable", level=20, cost=2000, reqs=[("Ice Barrier (Rank 1)", False)]),
    dict(name="Cone of Cold", rank="Rank 1", kind="available", level=24, cost=3000, reqs=[("", False)])]))
w48.fire(C48, "TRAINER_SHOW"); w48.run(2)
check(gc48.PR.OwnRow("spells").value == "18:1800:Frostbolt:Rank 4:,24:3000:Arcane Intellect:Rank 3:,24:3000:Cone of Cold::",
      "trainer: a requirement said not met but in the spellbook counts as met, a talent's missing first rank still "
      "doesn't, a requirement without a name doesn't block: %s" % gc48.PR.OwnRow("spells").value)

# Holger's level 22 Paladin's trainer, as Forever gave it (4 Dec 2026): name and type, no rank; Seal of the Crusader 2
# and Devotion Aura 3 need the rank below, which the spellbook has ("Rank 1", "Rank 2"). Six spells to learn: read in
# Classic's order every rank was "available", rank 0, and those two counted as learned.
n_book = len(MAGE_BOOK) + 2            # the mage book and the two spells learned above
for i_, sp_ in enumerate([("Seal of the Crusader", "Rank 1"), ("Devotion Aura", "Rank 2"), ("Concentration Aura", ""),
                          ("Seal of Righteousness", "Rank 1"), ("Seal of Righteousness", "Rank 2"),
                          ("Seal of Righteousness", "Rank 3")]):
    gc48.BOOK[n_book + 1 + i_] = w48.clients[C48].table_from(list(sp_))
gc48.TRAINER = trainer_table(w48.clients[C48], dict(services=[
    dict(name="Righteous Fury", kind="available", level=16, cost=1000),
    dict(name="Seal of Fury", kind="available", level=22, cost=2000),
    dict(name="Seal of the Crusader", rank="Rank 2", kind="available", level=12, cost=1000,
         reqs=[("Seal of the Crusader (Rank 1)", True)]),
    dict(name="Devotion Aura", rank="Rank 3", kind="available", level=20, cost=1800, reqs=[("Devotion Aura (Rank 2)", True)]),
    dict(name="Exorcism", kind="available", level=20, cost=1800),
    dict(name="Seal of Justice", kind="available", level=22, cost=2000)]))
w48.fire(C48, "TRAINER_SHOW"); w48.run(2)
check(gc48.PR.OwnRow("trainer").value == "6_24_-", "trainer: Holger's Paladin trainer: 6 spells to learn, not 4: %s"
      % gc48.PR.OwnRow("trainer").value)
check(gc48.PR.OwnRow("spells").value == "12:1000:Seal of the Crusader:Rank 2:,16:1000:Righteous Fury::,"
      "20:1800:Devotion Aura:Rank 3:,20:1800:Exorcism::,22:2000:Seal of Fury::,22:2000:Seal of Justice::",
      "trainer: Holger's Paladin trainer: each rank from the requirement of the rank below: %s"
      % gc48.PR.OwnRow("spells").value)


# Units: encoding and decoding, ranks, money
dec = g48.PR.ITEM_BY_NAME.trainer.decode
check(dec("5_16_18").count == 5 and dec("5_16_18").visit == 16 and dec("5_16_18").new == 18 and dec("2_24_-").new is None
      and dec("x").known is False and dec("x").seen is False and dec("unknown").known is False
      and dec("unknown").seen is None, "trainer: the value decodes")
sp = g48.PR.ITEM_BY_NAME.spells.decode("18:1800:Frostbolt:Rank 4,24:5000:Fireball:")
check(sp.known and sp.spells[1].name == "Frostbolt" and sp.spells[1].rank == "Rank 4" and sp.spells[2].rank == ""
      and sp.spells[2].cost == 5000 and g48.PR.ITEM_BY_NAME.spells.decode("-").known
      and not g48.PR.ITEM_BY_NAME.spells.decode("x").known and sp.spells[1].icon is None,
      "trainer: the spell list decodes, a spell without a rank too, a list from before icons too")
sp = g48.PR.ITEM_BY_NAME.spells.decode("18:1800:Frostbolt:Rank 4:135846,24:5000:Fireball::,26:6000:Frost Nova::135848")
check([(x.name, x.rank, x.icon) for x in sp.spells.values()] == [("Frostbolt", "Rank 4", 135846), ("Fireball", "", None),
                                                                 ("Frost Nova", "", 135848)],
      "trainer: the spell list decodes each icon, a spell without an icon or a rank too")
check((g48.PR.RankNumber("Rank 12"), g48.PR.RankNumber("Rang 3"), g48.PR.RankNumber(""), g48.PR.RankNumber(None))
      == (12, 3, 0, 0), "trainer: rank numbers in any language")
GOLD, COPPER = "|TInterface\\MoneyFrame\\UI-GoldIcon:12:12:2:0|t", "|TInterface\\MoneyFrame\\UI-CopperIcon:12:12:2:0|t"
check([g48.PR.Money(c) for c in (0, 5, 120, 8800, 11400, 12960, 1000000)]
      == ["0" + COPPER, "5" + COPPER, "1" + SILVER + " 20" + COPPER, "88" + SILVER, "1" + GOLD + " 14" + SILVER,
          "1" + GOLD + " 29" + SILVER + " 60" + COPPER, "100" + GOLD],
      "trainer: money as the game counts it, with its coin icons, a coin left out at 0: %r"
      % [g48.PR.Money(c) for c in (0, 120, 12960)])

# The cache on its own: unit tests for Cache.lua
CACHE_TESTS = os.path.join(HERE, "cache_tests.py")
exec(compile(open(CACHE_TESTS).read(), CACHE_TESTS, "exec"))

# The daily game client check: unit tests for scripts/client_check.py
CLIENT_CHECK_TESTS = os.path.join(HERE, "client_check_tests.py")
exec(compile(open(CLIENT_CHECK_TESTS).read(), CLIENT_CHECK_TESTS, "exec"))

# Changelog fragments, moved into CHANGELOG.md by the release: unit tests for scripts/release_notes.py
RELEASE_NOTES_TESTS = os.path.join(HERE, "release_notes_tests.py")
exec(compile(open(RELEASE_NOTES_TESTS).read(), RELEASE_NOTES_TESTS, "exec"))

# Version numbers, picked by the release: unit tests for scripts/version.py
VERSION_TESTS = os.path.join(HERE, "version_tests.py")
exec(compile(open(VERSION_TESTS).read(), VERSION_TESTS, "exec"))

# The pull request check that code changes come with test changes: unit tests for scripts/tests_changed.py
TESTS_CHANGED_TESTS = os.path.join(HERE, "tests_changed_tests.py")
exec(compile(open(TESTS_CHANGED_TESTS).read(), TESTS_CHANGED_TESTS, "exec"))

# ---------------------------------------------------------------------------
# The AddOns list (Holger, 4 Dec 2026): each add-on once, its modules and libraries left out, grouped on the player's
# own client from the TOC files; the version of each in the same row, shown on hover
pa = party()
pa[1]["addons"] = {
    "DBM-Core": dict(state="loaded", title="|cffffe00a<|r|cffff7d0aDBM|r|cffffe00a>|r Deadly Boss Mods", version="10.2.21"),
    "DBM-StatusBarTimers": dict(state="loaded", deps=["DBM-Core"], version="10.2.21"),
    "DBM-Party": dict(state="ondemand", deps=["DBM-Core", "DBM-StatusBarTimers"]),
    "Ace3": "loaded",
    "!LibUIDropDownMenu": "loaded",
    "MyHelpers": dict(state="loaded", category="Libraries"),
    "Questie": dict(state="loaded", version="9.5.1", deps=["Ace3"]),
    "Bagnon": dict(state="loaded", version="|cff00ff0010.2.4|r"),
    "Bagnon_Config": dict(state="ondemand", version="10.2.4"),
    "Auctionator": dict(state="disabled", version="10.2.5"),
    "Leatrix_Plus": dict(state="outdated", title="Leatrix Plus", version="1.15.30"),
    "WeakAuras": "loaded",
    "WeakAurasOptions": dict(state="ondemand", deps=["WeakAuras"]),
    "CircleA": dict(state="loaded", deps=["CircleB"]),
    "CircleB": dict(state="loaded", deps=["CircleA"]),
}
wa_ = World(pa)
wa_.slash(LEAD, ""); wa_.run(10)
ga_ = wa_.g(LEAD)
BO_ = wa_.guid("Borin Stonehand")
own_ = wa_.g("Borin Stonehand").PR.OwnRow("addons").value
check(own_ == "AllSet:L,DBM-Core:L=10.2.21:<DBM> Deadly Boss Mods,DBM-StatusBarTimers:L>2,DBM-Party:L>2,Ace3:L!,"
              "!LibUIDropDownMenu:L!,MyHelpers:L!,Questie:L=9.5.1,Bagnon:L=10.2.4,Bagnon_Config:L>9,"
              "Auctionator:O=10.2.5,Leatrix_Plus:V=1.15.30:Leatrix Plus,WeakAuras:L,WeakAurasOptions:L>13,CircleA:L,"
              "CircleB:L>15",
      "addons: the row says each add-on's group: modules point to their main add-on (by what they require, or by name: "
      "Bagnon_Config), libraries marked, a main add-on's version and title (colour codes out), AllSet's version not "
      "repeated (every answer has it), a circle of add-ons requiring each other ends: %s" % own_)
row_ = ga_.PR.Row(BO_, "addons")
check(row_.byName["dbm-statusbartimers"] == "L" and row_.byName["ace3"] == "L" and row_.loaded == 14,
      "addons: every folder still in the row for the required add-ons rule, modules and libraries too")
o_ = wa_.open(LEAD, "Borin Stonehand")
wa_.run(3)          # let the first fingerprints settle
da_ = wa_.details(LEAD)
# AddOns as two rows (Holger's pick C, 4 Dec 2026): Required, a bar of the required add-ons loaded out of all of them
# (AllSet and the leader's list), and Others, a count of the other main add-ons, loaded or not
check(da_["rows"]["AddOns/Others"] == "7",
      "addons: Others counts each other main add-on once (modules and libraries not, not loaded ones too): %r"
      % da_["rows"]["AddOns/Others"])
t_ = wa_.hover(LEAD, "AddOns/Others", 0)
check(t_ is not None and t_[0] == ["Others", "Bagnon  10.2.4", "CircleA  Unknown", "<DBM> Deadly Boss Mods  10.2.21",
                                   "Questie  9.5.1", "WeakAuras  Unknown", "Auctionator  Disabled", "Leatrix Plus  Out of date"],
      "addons: hovering Others: each other add-on by its full title with its version, loaded ones first, the others "
      "with their state, Unknown without a version: %r" % (t_ and t_[0],))
check(t_[1][1] == (1, 1, 1) and t_[1][2] == (0.5, 0.5, 0.5) and t_[1][6] == (0.5, 0.5, 0.5),
      "addons: the Others tooltip's versions white, Unknown and the add-ons not loaded grey: %r" % (t_[1],))
start = len(wa_.sent)
wa_.hover(LEAD, "AddOns/Required", 0); wa_.hover(LEAD, "AddOns/Others", 0); wa_.run(3)
check(not [m for m in kinds_sent(wa_, start) if is_kind(m, "K")],
      "addons: hovering the rows asks for nothing: the versions are already here %r" % kinds_sent(wa_, start))
# a player without AllSet
wa_.open(LEAD, "Dax Ironfoot")
d_ = wa_.details(LEAD)
check(d_["rows"]["AddOns/Required"] == "Unknown" and d_["rows"]["AddOns/Others"] == "Unknown"
      and "AddOns/Required" not in d_["bars"] and wa_.hover(LEAD, "AddOns/Required", 0) is None
      and wa_.hover(LEAD, "AddOns/Others", 0) is None,
      "addons: a player without AllSet: both keys in their place, Unknown, no bar, no tooltip")
# Required add-ons (Holger's pick C, 4 Dec 2026): AllSet ships with Pawn and Questie required. The bar is green when
# every one is loaded, red otherwise; its tooltip lists them, AllSet first, versions in green, the state in orange
pr = party()
pr[0]["required"] = None
pr[1]["addons"] = {"Pawn": dict(state="loaded", version="2.9.6"), "Questie": dict(state="disabled", version="9.5.1"),
                   "Bagnon": "loaded"}
pr[2]["addons"] = {"Pawn": "loaded", "Questie": "loaded"}
wr_ = World(pr)
wr_.slash(LEAD, ""); wr_.run(10)
gr_ = wr_.g(LEAD)
check(wr_.look(LEAD, "Borin Stonehand") == "notready" and wr_.look(LEAD, "Cira Moonwhisper") == "installed"
      and wr_.look(LEAD, "Arin Lightbringer") == "notready",
      "required by default: Questie disabled or both missing is not ready, both loaded is ready")
GREEN_BAR, RED_BAR = (0.5, 0.74, 0.29), (0.8, 0.22, 0.18)
wr_.open(LEAD, "Borin Stonehand")
d_ = wr_.details(LEAD)
check(d_["rows"]["AddOns/Required"] == "2 / 3" and d_["bars"]["AddOns/Required"] == (2, 3, RED_BAR)
      and d_["rows"]["AddOns/Others"] == "1",
      "required: 2 of 3 loaded, a red bar two thirds full; Bagnon the one other: %r %r"
      % (d_["rows"].get("AddOns/Required"), d_["bars"].get("AddOns/Required")))
t_ = wr_.hover(LEAD, "AddOns/Required", 0)
check(t_ is not None and t_[0] == ["Required", "AllSet  %s" % gr_.PR.Get(wr_.guid("Borin Stonehand"), "allset.version"),
                                   "Pawn  2.9.6", "Questie  Disabled"]
      and t_[1][1] == (0.25, 0.9, 0.25) and t_[1][2] == (0.25, 0.9, 0.25) and t_[1][3] == (1, 0.6, 0.2),
      "required in the tooltip: AllSet first, versions green, the state orange: %r" % (t_ and (t_[0], t_[1]),))
t_ = wr_.hover(LEAD, "AddOns/Others", 0)
check(t_ is not None and t_[0] == ["Others", "Bagnon  Unknown"], "Others: only the add-ons not required: %r" % (t_ and t_[0],))
wr_.open(LEAD, "Arin Lightbringer")
d_ = wr_.details(LEAD)
check(d_["rows"]["AddOns/Required"] == "1 / 3" and d_["bars"]["AddOns/Required"] == (1, 3, RED_BAR)
      and d_["rows"]["AddOns/Others"] == "None",
      "required and missing: 1 / 3, no others: %r" % (d_["rows"],))
t_ = wr_.hover(LEAD, "AddOns/Required", 0)
check(t_ is not None and t_[0][2:] == ["Pawn  Missing", "Questie  Missing"] and t_[1][-1] == (1, 0.6, 0.2),
      "required and missing in the tooltip, orange: %r" % (t_ and (t_[0], t_[1]),))
t_ = wr_.hover(LEAD, "AddOns/Others", 0)
check(t_ is not None and t_[0] == ["Others", "None"], "Others with none: None: %r" % (t_ and t_[0],))
wr_.set_required(LEAD, ["Questie"]); wr_.run(1)
d_ = wr_.details(LEAD)
check(d_["rows"]["AddOns/Required"] == "1 / 2" and d_["rows"]["AddOns/Others"] == "None",
      "the bar follows the leader's list at once: %r" % (d_["rows"],))
wr_.open(LEAD, "Cira Moonwhisper")
d_ = wr_.details(LEAD)
check(d_["rows"]["AddOns/Required"] == "2 / 2" and d_["bars"]["AddOns/Required"] == (2, 2, GREEN_BAR)
      and d_["rows"]["AddOns/Others"] == "1",
      "all required loaded: a full green bar; an add-on no longer required counts as another: %r" % (d_["rows"],))
check(lua_list(saved(gr_, "requiredRemoved")) == ["Pawn"] and saved(gr_, "requiredAdded") is None,
      "the leader's change is saved as a change to the defaults: Pawn taken out")
w_fresh = World([dict(party()[0], required=None)])
check(list(w_fresh.g(LEAD).PR.Required().values()) == ["Pawn", "Questie"]
      and saved(w_fresh.g(LEAD), "requiredAdded") is None and saved(w_fresh.g(LEAD), "requiredRemoved") is None,
      "a fresh install: the defaults, nothing saved")

# unit: plain titles and versions, libraries
check(ga_.PR.PlainAddOnText("|cff33ff99Bag|r|TInterface\\Icons\\x:16|tnon,  Plus;") == "Bagnon Plus"
      and ga_.PR.PlainAddOnText("v1:2", True) == "v1 2" and ga_.PR.PlainAddOnText("|cffff0000|r") is None,
      "addons: titles and versions as plain text, no codes, commas or semicolons, no colon in a version")
check(ga_.PR.IsLibraryAddOn("LibStub") and ga_.PR.IsLibraryAddOn("!LibX") and ga_.PR.IsLibraryAddOn("Ace3")
      and ga_.PR.IsLibraryAddOn("Helpers", "Library") and not ga_.PR.IsLibraryAddOn("Liberty")
      and not ga_.PR.IsLibraryAddOn("Questie", "Quests"), "addons: libraries by name or X-Category, Liberty isn't one")

# The AddOns list cleaned up (Holger's screenshot, 4 Dec 2026, his pick C: short names): parts named after their main
# add-on with a capital letter after it (QuestieDB, MacroManagerData) belong to it, versions in titles go to the
# tooltip, and each add-on is listed by its short name
pc = party()
pc[1]["addons"] = {
    "Auctionator": dict(state="loaded", version="11.0.4"),
    "Details": dict(state="loaded", title="Details! Damage Meter"),
    "ForeverBuffed": dict(state="loaded", title="Forever Buffed"),
    "ForeverMail": "loaded",
    "MacroManager": dict(state="loaded", version="1.3.2"),
    "MacroManagerData": "loaded",
    "Pawn": "loaded",
    "Pawnshop": "loaded",
    "PRR": dict(state="loaded", title="PRR: Professions Recipes Reagents"),
    "Questie": dict(state="loaded", title="|cFFFFFFFFQuestie|r |cFF40C7EBv12.17.1|r"),
    "QuestieDB": dict(state="loaded", title="QuestieDB v1.1.9"),
    "QuestieTrace": dict(state="loaded", title="QuestieTrace v1.15.0"),
}
pc[0]["required"] = None           # AllSet's defaults: Pawn and Questie
wc_ = World(pc)
wc_.slash(LEAD, ""); wc_.run(10)
gc_ = wc_.g(LEAD)
own_ = wc_.g("Borin Stonehand").PR.OwnRow("addons").value
check(own_ == "AllSet:L,Auctionator:L=11.0.4,Details:L:Details! Damage Meter,ForeverBuffed:L:Forever Buffed,"
              "ForeverMail:L,MacroManager:L=1.3.2,MacroManagerData:L>6,Pawn:L,Pawnshop:L,"
              "PRR:L:PRR: Professions Recipes Reagents,Questie:L=v12.17.1,QuestieDB:L>11,QuestieTrace:L>11",
      "addons: a folder named after another add-on and then a capital letter is part of it (QuestieDB, "
      "MacroManagerData; not Pawnshop), a version in the title goes to the version, not the title: %s" % own_)
wc_.open(LEAD, "Borin Stonehand")
check(wc_.details(LEAD)["rows"]["AddOns/Others"] == "7",
      "addons: the screenshot's add-ons, each once, Pawn and Questie required, not among the others: %r"
      % wc_.details(LEAD)["rows"]["AddOns/Others"])
t_ = wc_.hover(LEAD, "AddOns/Others", 0)
check(t_ is not None and t_[0][1:] == ["Auctionator  11.0.4", "Details! Damage Meter  Unknown", "Forever Buffed  Unknown",
                                       "ForeverMail  Unknown", "MacroManager  1.3.2", "Pawnshop  Unknown",
                                       "PRR: Professions Recipes Reagents  Unknown"],
      "addons: the Others tooltip has each one's full title and its version: %r" % (t_ and t_[0],))
t_ = wc_.hover(LEAD, "AddOns/Required", 0)
check(t_ is not None and t_[0][1:] == ["AllSet  %s" % gc_.PR.Get(wc_.guid("Borin Stonehand"), "allset.version"),
                                       "Pawn  Unknown", "Questie  v12.17.1"],
      "addons: the Required tooltip, the version from Questie's title too: %r" % (t_ and t_[0],))
# The owner's AllSet groups its add-ons and takes versions out of titles: the client that shows the row takes it as
# sent (QuestieDB without ">N" is a main add-on of its own, a title stays whole)
old_ = wc_.clients[LEAD].eval(
    """(function() local r = PR.DecodeRow(PR.ITEM_BY_NAME.addons,
    "AllSet:L,MacroManager:L,MacroManagerData:L>2,Questie:L=v12.17.1,QuestieDB:L:QuestieDB v1.1.9,QuestieTrace:L>4")
    local t = {} for _, g in ipairs(r.groups) do t[#t + 1] = g.name .. "|" .. g.title .. "|" .. (g.version or "-") end
    return table.concat(t, ";") end)()""")
check(old_ == "AllSet|AllSet|-;MacroManager|MacroManager|-;Questie|Questie|v12.17.1;QuestieDB|QuestieDB v1.1.9|-",
      "addons: the row is grouped as its owner sent it, nothing regrouped or cut here: %s" % old_)
# unit: versions in titles, short names
P_ = gc_.PR
splits_ = {"Questie v12.17.1": ("Questie", "v12.17.1"), "QuestieDB v1.1.9": ("QuestieDB", "v1.1.9"),
           "Bagnon 10.2.4": ("Bagnon", "10.2.4"), "Foo - v2": ("Foo", "v2"), "Foo (1.2)": ("Foo", "1.2"),
           "Foo [v3-beta]": ("Foo", "v3-beta"), "Leatrix Plus": ("Leatrix Plus", None), "Plus 2": ("Plus 2", None),
           "Foo (2)": ("Foo (2)", None), "1.2.3": ("1.2.3", None), "WoW 2.0 Tools": ("WoW 2.0 Tools", None)}
got_ = {k: tuple(P_.SplitTitleVersion(k)) for k in splits_}
check(got_ == splits_, "addons: a version at the end of a title is split off, other numbers stay: %r" % got_)
shorts_ = {("<DBM> Deadly Boss Mods", "DBM-Core"): "DBM", ("PRR: Professions Recipes Reagents", "PRR"): "PRR",
           ("Details! Damage Meter", "Details"): "Details", ("Forever Buffed", "ForeverBuffed"): "Forever Buffed",
           ("Leatrix Plus", "Leatrix_Plus"): "Leatrix Plus", ("Questie", "Questie"): "Questie",
           ("[WA] WeakAuras", "WeakAuras"): "WA", (": odd", "Odd"): ": odd", ("Bagnon Plus", "Bagnon_Plus"): "Bagnon Plus"}
got_ = {k: P_.AddOnShortName(*k) for k in shorts_}
check(got_ == shorts_, "addons: short names: a leading tag, the part before a colon, the folder name when the title only "
      "adds words to it, else the title: %r" % got_)

# 49. Weapon skills (Holger, 4 Dec 2026, his pick B, never red): which weapon skills each player knows, Shield and Dual
# Wield too, inline in base 36; the details panel's Talents bar counts the weapons of the class, its tooltip lists the
# missing ones by weapon master of the player's faction.
WARRIOR_WEAPONS = [201, 198, 202, 1180, 264, 9116]     # 1H Swords, 1H Maces, 2H Swords, Daggers, Bows, Shield


def weapons_party():
    p = party()
    p[1].update(level=22, spells=WARRIOR_WEAPONS)
    p[0].update(spells=[196, 197, 198, 199, 201, 202, 200, 9116])   # every Paladin weapon
    p[2].update(level=18, spells=[198, 227, 200])                    # Polearms: not on a Druid's list
    return p


w49 = World(weapons_party())
w49.slash(LEAD, ""); w49.run(10)
B49 = "Borin Stonehand"
gb49, g49 = w49.g(B49), w49.g(LEAD)
P49 = g49.PR
own49 = gb49.PR.OwnRow("weaponSkills").value
# bits in PR.WEAPON_SKILLS' order: 1hm 3, 1hs 5, 2hs 6, dag 9, bow 11, shd 16
check(own49 == gb49.PR.ToBase36(4 + 16 + 32 + 256 + 1024 + 32768),
      "weapons: one bit per known skill in base 36: %s" % own49)
check(len(own49) <= 8 and fps_of([m for s_, m, _ in w49.sent if is_answer(m) and s_ == B49][-1]).get("weaponSkills") == own49,
      "weapons: short enough to travel inline in the answer: %s" % own49)
dec49 = w49.clients[LEAD].eval("""(function() local r = PR.DecodeRow(PR.ITEM_BY_NAME.weaponSkills, "%s")
    local t = {} for _, w in ipairs(PR.WEAPON_SKILLS) do if r.skills[w.code] then t[#t + 1] = w.code end end
    return table.concat(t, ",") end)()""" % own49)
check(dec49 == "1hm,1hs,2hs,dag,bow,shd", "weapons: decoded on the leader's client as a set of codes: %s" % dec49)
check(w49.clients[LEAD].eval("""(function() local a = PR.DecodeRow(PR.ITEM_BY_NAME.weaponSkills, "unknown-api")
    local b = PR.ITEM_BY_NAME.weaponSkills.decode("0") local c = PR.ITEM_BY_NAME.weaponSkills.decode("x!")
    return not a.known and b.known and next(b.skills) == nil and not c.known end)()"""),
      "weapons: unknown, none known, and a value that doesn't parse")
w49.open(LEAD, B49)
dp49 = w49.details(LEAD)
check(dp49["rows"]["Talents/Weapon skills"] == "5 / 14" and dp49["bars"]["Talents/Weapon skills"] == (5, 14, (0.50, 0.74, 0.29)),
      "weapons: a Warrior with 5 of 14 weapons: a green bar, never yellow or red: %r %r"
      % (dp49["rows"].get("Talents/Weapon skills"), dp49["bars"].get("Talents/Weapon skills")))
t49 = w49.hover(LEAD, "Talents/Weapon skills", 0)
check(t49 is not None and t49[0] == ["Weapon skills", "Buliwyf Stonehand, Ironforge", "    One-Handed Axes  10" + SILVER,
                                     "    Two-Handed Axes  10" + SILVER, "    Two-Handed Maces  10" + SILVER, "    Fist Weapons  10" + SILVER,
                                     "    Guns  10" + SILVER, "Woo Ping, Stormwind", "    Polearms  1" + GOLD, "    Staves  10" + SILVER,
                                     "    Crossbows  10" + SILVER, "Bixi Wobblebonk, Ironforge", "    Thrown  10" + SILVER, "Learned",
                                     "    One-Handed Maces", "    One-Handed Swords", "    Two-Handed Swords",
                                     "    Daggers", "    Bows", "Training cost  1" + GOLD + " 80" + SILVER],
      "weapons: the tooltip, the fewest weapon masters of the faction, then the learned ones and the cost: %r" % (t49 and t49[0],))
w49.open(LEAD, LEAD)
dp49 = w49.details(LEAD)
check(dp49["rows"]["Talents/Weapon skills"] == "7 / 7" and dp49["bars"]["Talents/Weapon skills"] == (7, 7, (0.50, 0.74, 0.29)),
      "weapons: every weapon of the class learned: a full green bar: %r" % dp49["rows"].get("Talents/Weapon skills"))
t49 = w49.hover(LEAD, "Talents/Weapon skills", 0)
check(t49 is not None and t49[0] == ["Weapon skills", "Learned", "    One-Handed Axes", "    Two-Handed Axes",
                                     "    One-Handed Maces", "    Two-Handed Maces", "    One-Handed Swords",
                                     "    Two-Handed Swords", "    Polearms"],
      "weapons: all learned: the tooltip lists them, no cost: %r" % (t49 and t49[0],))
w49.open(LEAD, "Cira Moonwhisper")
dp49 = w49.details(LEAD)
check(dp49["rows"]["Talents/Weapon skills"] == "2 / 5",
      "weapons: a skill the class's list doesn't have (Druid Polearms) isn't counted: %r" % dp49["rows"].get("Talents/Weapon skills"))
t49 = w49.hover(LEAD, "Talents/Weapon skills", 0)
check(t49 is not None and "    Polearms  1g" not in t49[0], "weapons: and isn't offered either: %r" % (t49 and t49[0],))
# unit: the route for the Horde, and a weapon level the player hasn't reached
route49 = w49.clients[LEAD].eval("""(function() local _, _, missing = PR.WeaponSkillCounts("HUNTER", { known = true,
    skills = { bow = true, ["1ha"] = true } })
    local t = {} for _, stop in ipairs(PR.WeaponRoute(missing, "Horde")) do
        local c = {} for _, w in ipairs(stop.skills) do c[#c + 1] = w.code end
        t[#t + 1] = (stop.master and stop.master.name or "-") .. ":" .. table.concat(c, ",") end
    return table.concat(t, ";") end)()""")
check(route49 == "Sayoc:2ha,sta,dag,fis,thr;Archibald:1hs,2hs,pol,cbw;Ansekhwa:gun",
      "weapons: a Horde Hunter's route, the master who teaches the most first: %s" % route49)
route49 = w49.clients[LEAD].eval("""(function() local _, _, missing = PR.WeaponSkillCounts("MAGE", { known = true,
    skills = {} })
    local t = {} for _, stop in ipairs(PR.WeaponRoute(missing, nil)) do
        local c = {} for _, w in ipairs(stop.skills) do c[#c + 1] = w.code end
        t[#t + 1] = (stop.master and stop.master.name or "-") .. ":" .. table.concat(c, ",") end
    return table.concat(t, ";") end)()""")
check(route49 == "-:1hs,sta,dag,wnd", "weapons: without a known faction, one list with no master: %s" % route49)
check(w49.clients[LEAD].eval('PR.WeaponSkillCounts("DEATHKNIGHT", { known = true, skills = {} })') is None,
      "weapons: a class AllSet has no list for counts nothing")
w49b = World([dict(m_, level=18) if m_["name"] == B49 else m_ for m_ in weapons_party()])
w49b.slash(LEAD, ""); w49b.run(10)
w49b.open(LEAD, B49)
w49b.details(LEAD)
t49 = w49b.hover(LEAD, "Talents/Weapon skills", 0)
check(t49 is not None and "    Polearms  Level 20" in t49[0],
      "weapons: below level 20, Polearms says the level it needs: %r" % (t49 and t49[0],))
w49c = World([dict(m_, spells=[], no_spellbook=True) if m_["name"] == B49 else m_ for m_ in weapons_party()])
check(w49c.g(B49).PR.OwnRow("weaponSkills").value == "unknown-api", "weapons: without the spellbook API: unknown-api")
w49c.slash(LEAD, ""); w49c.run(10)
w49c.open(LEAD, B49)
check(w49c.details(LEAD)["rows"]["Talents/Weapon skills"] == "Unknown, the game didn't say",
      "weapons: the game didn't say: %r" % w49c.details(LEAD)["rows"].get("Talents/Weapon skills"))
# The debug panel: the facts, every known skill by name
d49 = open_panel(w49, LEAD, B49)
check(re.search(r"Weapon skills = One-Handed Maces, One-Handed Swords, Two-Handed Swords, Daggers, Bows, Shield · ",
                d49["groups"][2]) is not None, "weapons: debug panel: " + d49["groups"][2])

# 50. Slots the player can't use (Holger's pick B, 4 Dec 2026): an empty Ranged slot with none of Bows, Crossbows,
# Guns, Thrown and Wands learned is dimmed in a dashed frame with no level, its tooltip says so and lists what the class
# could learn ("<Class>: none to learn" without any), and it never counts in Condition. Not without the weaponSkills
# row, and not with a Pawn upgrade for the slot in the bags.
cu = w49.clients[LEAD]
unusable = cu.eval("""function(class, codes, slot, upgrade, noRow)
    local g = "Player-0-UNUSE"
    PR.Put(g, "game.classFile", class, "local")
    local skills = {} for c in (codes or ""):gmatch("[^,]+") do skills[c] = true end
    PR.__RowOrig = PR.__RowOrig or PR.Row
    local orig = PR.__RowOrig
    PR.Row = function(guid, name)
        if guid == g and name == "weaponSkills" then return not noRow and { known = true, skills = skills } or nil end
        if guid == g and name == "pawn" then return { known = true, slots = upgrade and { [18] = true } or {} } end
        return orig(guid, name) end
    local r = PR.UnusableSlot(g, slot or 18)
    return r and table.concat(r, ",") end""")
check([unusable("WARRIOR", "1hs,shd"), unusable("MAGE", "sta"), unusable("PALADIN", "shd"), unusable("HUNTER", "")]
      == ["Bows,Crossbows,Guns,Thrown", "Wands", "", "Bows,Crossbows,Guns,Thrown"],
      "unusable: no ranged skill: the ranged weapons the class could learn, none for a Paladin")
check([unusable("WARRIOR", "gun"), unusable("PRIEST", "wnd"), unusable("WARRIOR", "", 17),
       unusable("WARRIOR", "", 18, True), unusable("WARRIOR", "", 18, False, True)] == [None] * 5,
      "unusable: not with a ranged skill, not the off hand, not with a Pawn upgrade, not without the row")
cu.execute("PR.Row = PR.__RowOrig")
# In the panel: Borin, a Warrior with no ranged skill; Arin, a Paladin
w50 = World([dict(m_, spells=[201, 198, 9116]) if m_["name"] == B49 else m_ for m_ in weapons_party()])
w50.slash(LEAD, ""); w50.run(10)
w50.open(LEAD, B49)
dp50 = w50.details(LEAD)
c50 = dp50["doll"][18]
check(c50["dashed"] and c50["dimmed"] and c50["text"] == "" and c50["bar"] is None,
      "unusable: dimmed in a dashed frame, no level, no bar: %r" % c50)
t50 = w50.hover(LEAD, "Equipment/", -18)
check(t50 == (["Ranged", "No weapon skill for it", "Bows, Crossbows, Guns, Thrown: not learned"],
              [(0.6, 0.6, 0.6), (1, 1, 1), (0.6, 0.6, 0.6)]),
      "unusable: the tooltip names what the Warrior could learn: %r" % (t50,))
check(not w50.g(LEAD).PR.FillableSlot(w50.guid(B49), 18), "unusable: and it doesn't count in Condition")
w50.open(LEAD, LEAD)
w50.details(LEAD)
t50 = w50.hover(LEAD, "Equipment/", -18)
check(t50 is not None and t50[0] == ["Ranged", "No weapon skill for it", "Paladin: none to learn"],
      "unusable: a Paladin has none to learn: %r" % (t50,))
w50.open(LEAD, "Cira Moonwhisper")
check(w50.details(LEAD)["doll"][18]["dashed"], "unusable: a Druid's empty Ranged slot too")
w49.open(LEAD, B49)
check(not w49.details(LEAD)["doll"][18]["dashed"], "unusable: a Warrior with Bows: an ordinary empty slot")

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
check(sorted(DEFS51) == sorted(["rulesOff", "durabilityMin", "requiredAdded", "requiredRemoved", "characterButton",
                                "minimapHidden", "minimapAngle", "debugPos", "detailsPos", "debugCollapsed",
                                "detailsCollapsed", "debugTab", "trainer"])
      and all(d.part in ("settings", "window", "memory") for d in DEFS51.values()),
      "settings: every saved key is defined once, in one of the three parts")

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
check(P51.SetSetting("debugPos", c51.eval("{ x = 10, y = 20, z = 'extra' }"))
      and sorted(dict(setting51("debugPos").items()).items()) == [("x", 10), ("y", 20)]
      and not P51.SetSetting("debugPos", c51.eval("{ x = 'a', y = 1 }")) and not P51.SetSetting("debugPos", c51.eval("{ x = 1e9, y = 1 }")),
      "settings: a window place is x and y on the screen, nothing more")
check(P51.SetSetting("requiredAdded", c51.eval('{ "BugSack", "BugSack", 5, "", "Details" }'))
      and lua_list(setting51("requiredAdded")) == ["BugSack", "Details"], "settings: a list of folder names, no repeats")
check(P51.SetSetting("detailsCollapsed", c51.eval('{ AddOns = true, Bags = false, [5] = true, Talents = "x" }'))
      and dict(setting51("detailsCollapsed").items()) == {"AddOns": True, "Bags": False},
      "settings: open and closed categories by path, true or false")
check(P51.SetSetting("durabilityMin", 30) and saved(g51, "durabilityMin") is None and setting51("durabilityMin") == 30,
      "settings: the default value is never saved")
for k, v in [("debugTab", "x" * 101), ("debugTab", 5), ("trainer", "x")]:
    check(not P51.SetSetting(k, v), "settings: %s refuses %r" % (k, v if len(str(v)) < 20 else str(v)[:20]))
err = c51.eval('select(2, pcall(PR.Setting, "noSuchKey"))')
check("no setting noSuchKey" in str(err), "settings: an undefined key is a mistake in AllSet's code, caught by the tests")

# unit: a wrong value of every type for every key: loading never raises an error and every key gets its default
BAD51 = ['"x"', "5", "-1", "1e300", "true", "false", "{}", "{ {} }", '{ x = "a" }', "{ { name = 5 } }", "0/0"]
VALID51 = {"int": ["5"], "number": ["5"], "flag": ["true"], "text": ['"x"']}     # not wrong for that kind
for key, d in DEFS51.items():
    for bad in BAD51:
        if bad in VALID51.get(d.kind, []):
            continue
        load51('{ format = 1, %s = { %s = %s } }' % (d.part, key, bad))
        ok51 = P51.settingsMode == "normal" and P51.SettingSource(key) == "default"
        check(ok51, "settings: %s = %s loads as the default (%s, %s)" % (key, bad, P51.settingsMode, P51.SettingSource(key)))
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
load51('{ format = 1, settings = { durabilityMin = 50 }, window = { debugTab = "Network" } }')
check(P51.settingsLoad == "as saved" and setting51("durabilityMin") == 50 and setting51("debugTab") == "Network",
      "settings: the current format loads as saved")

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
                   ["Player-1-B"] = { at = now - 89 * 86400, level = 12, spells = { { name = "Fireball", level = 12, cost = 100 }, 5 } },
                   ["Player-1-C"] = { level = 12, spells = {} } } } }
               PR.LoadSettings()''')
t51 = setting51("trainer")
check(sorted(dict(t51.items())) == ["Player-1-B"] and len(lua_list(t51["Player-1-B"].spells)) == 1,
      "settings: a visit after 90 days and one without a time are dropped, a spell that isn't one too")

# integration: change settings, reload: they come back the same
load51("nil")
P51.SetDurabilityMin(15)
P51.SetRuleEnabled("reagents", False)
P51.SetSetting("debugPos", c51.eval("{ x = 300, y = 701 }"))
c51.execute("PR.LoadSettings()")
check(P51.settingsLoad == "as saved" and setting51("durabilityMin") == 15 and not P51.RuleEnabled("reagents")
      and setting51("debugPos").x == 300, "settings: what was saved comes back after a reload")

# visual: the debug panel's Settings tab
P51.SetSetting("debugTab", None)
c51.execute('AllSetDB.settings.durabilityMin = "x"\nPR.LoadSettings()')
open_panel(w51, LEAD, LEAD)
d51 = w51.tab(LEAD, "Settings")
r51 = d51["rows"]
check(r51.get("Saved file/Format") == "1" and r51.get("Saved file/Mode") == "Normal" and r51.get("Saved file/Loaded") == "As saved"
      and r51.get("Saved file/Dropped on load") == "durabilityMin: wrong type or out of range"
      and r51.get("Settings/durabilityMin") == "30 · default" and r51.get("Settings/rulesOff") == "reagents · saved"
      and r51.get("Window/debugPos") == "x 300, y 701 · saved" and r51.get("Window/debugTab") == "Settings · saved"
      and r51.get("Memory/trainer") == "None · default",
      "settings tab: the file's format, mode and load, then every key with its value and where it comes from: %r" % r51)

# code check: nothing gets around the checks: only Settings.lua names AllSetDB, every key the code names is defined
for name in sorted(os.listdir(ADDON_DIR)):
    if name.endswith(".lua") and name != "Settings.lua":
        src = open(os.path.join(ADDON_DIR, name), encoding="utf-8").read()
        check("AllSetDB" not in src, "settings: %s doesn't name AllSetDB" % name)
        for key in re.findall(r'PR\.(?:Setting|SetSetting|SettingSource)\("(\w+)"', src) + \
                re.findall(r'(?:posKey|collapsedKey|tabKey) = "(\w+)"', src):
            check(key in DEFS51, "settings: %s names %s, which PR.SETTINGS defines" % (name, key))

# ---------------------------------------------------------------------------
# The details panel redraws when what it shows changed, within one tick, and not otherwise (review PR 5, 5 Dec 2026:
# it rebuilt and drew everything twice a second). Every input of its stamp is walked once.
# ---------------------------------------------------------------------------
wr5 = World(details_party())
wr5.slash(LEAD, ""); wr5.run(20)
gr5, cr5 = wr5.g(LEAD), wr5.clients[LEAD]
fr5 = gr5.AllSetDetailsPanel
borin5, cira5 = wr5.guid("Borin Stonehand"), wr5.guid("Cira Moonwhisper")
gr5.PR.ShowDetailsPanel(borin5); wr5.run(1)


def play(w, viewer, seconds, step=0.25):
    """Time passes as in the game: timers, messages, and the open details panel's OnUpdate every frame (step s)"""
    g, t = w.g(viewer), 0.0
    while t < seconds - 1e-9:
        w.run(step)
        t += step
        f = g.AllSetDetailsPanel
        if f.shown and f.sc.OnUpdate:
            f.sc.OnUpdate(f, step)


def redraws5():
    return fr5.redraws or 0


def tabs5():
    return sorted(b.name for b in fr5.tabs.values() if b.shown)


n5, wc5 = redraws5(), gr5.WIDGET_CALLS; play(wr5, LEAD, 5)
check(redraws5() == n5 and gr5.WIDGET_CALLS == wc5,
      "redraw on change: nothing changed for 5 s (10 ticks), nothing redrawn (%d, %d widget calls)"
      % (redraws5() - n5, gr5.WIDGET_CALLS - wc5))
# Another player's state that no tab shows: no redraw
wr5.members[2]["map"] = "Elwynn Forest"; wr5.sync_roster(frames=False)
n5 = redraws5(); wr5.fire(LEAD, "GROUP_ROSTER_UPDATE"); play(wr5, LEAD, 3)
check(gr5.PR.Get(cira5, "game.zone") == "Elwynn Forest" and redraws5() == n5,
      "redraw on change: Cira moving to another zone doesn't redraw Borin's panel (%d, %r)"
      % (redraws5() - n5, gr5.PR.Get(cira5, "game.zone")))
# A level-up: read from the game on the next tick, shown
wr5.members[1]["level"] = 21; wr5.sync_roster(frames=False)
n5 = redraws5(); play(wr5, LEAD, 0.6)
check(redraws5() > n5 and fr5.sub1.text.startswith("Level 21"),
      "redraw on change: Borin's level-up shows within one tick: %r" % fr5.sub1.text)
# A row arriving: Borin's gear breaks, his AllSet sends the new equipment row
before5 = wr5.details(LEAD)["rows"].get("Equipment/Condition")
wr5.g("Borin Stonehand").DURABILITY[1] = wr5.clients["Borin Stonehand"].table_from([0, 100])
wr5.fire("Borin Stonehand", "UPDATE_INVENTORY_DURABILITY")
n5 = redraws5(); play(wr5, LEAD, 31)
after5 = wr5.details(LEAD)["rows"].get("Equipment/Condition")
check(redraws5() > n5 and after5 != before5 and after5 == "%d%%" % (100 - math.ceil(gr5.PR.SlotWear(borin5).total - 1e-9)),
      "redraw on change: a new equipment row shows its Condition: %r then %r" % (before5, after5))
n5, wc5 = redraws5(), gr5.WIDGET_CALLS; play(wr5, LEAD, 5)
check(redraws5() == n5 and gr5.WIDGET_CALLS == wc5, "redraw on change: and then rests (%d)" % (redraws5() - n5))
# The required list: the Required bar counts one more
req5 = wr5.details(LEAD)["bars"]["AddOns/Required"][1]
wr5.require(LEAD, "DBM-Core")
n5 = redraws5(); play(wr5, LEAD, 0.6)
check(redraws5() > n5 and wr5.details(LEAD)["bars"]["AddOns/Required"][1] == req5 + 1,
      "redraw on change: a required add-on added shows on the Required bar at once")
# A setting: the durability minimum moves the red limit the doll's bars are coloured by
n5 = redraws5()
wr5.rule(LEAD, "durability", True, min_=20); play(wr5, LEAD, 0.6)
check(redraws5() > n5 and gr5.PR.SlotWear(borin5).red == 80, "redraw on change: the durability minimum redraws the panel")
# Shift over the Condition tooltip, without the key event: the tick fills the tooltip again
gr5.DEBUG_HOVER("Equipment/Condition", 0, "AllSetDetailsPanel", True)
gr5.GameTooltip.shown = True
cr5.execute("SHIFT_DOWN = true")
n5 = redraws5(); play(wr5, LEAD, 0.6)
check(gr5.PR.wearCharts.shown and redraws5() == n5,
      "redraw on change: Shift shows the charts within one tick, without redrawing the panel")
cr5.execute("SHIFT_DOWN = false"); gr5.GameTooltip.sc.OnHide(gr5.GameTooltip)
# The side tabs: a player leaving takes their tab away
tabs_before5 = tabs5()
gone5 = wr5.members.pop(3)
wr5.known[key_of(gone5)] = gone5
wr5.sync_roster(); wr5.fire(LEAD, "GROUP_ROSTER_UPDATE"); play(wr5, LEAD, 1)
check("Dax Ironfoot" in tabs_before5 and tabs5() == [t for t in tabs_before5 if t != "Dax Ironfoot"],
      "redraw on change: Dax leaving takes his side tab away: %r %r" % (tabs_before5, tabs5()))
# A click (the bag window's outline) and a switch to another player always redraw
n5 = redraws5()
gr5.DEBUG_CLICK("Bags/Bags", 0)
check(redraws5() > n5 and gr5.DEBUG_ROW_SELECTED("Bags/Bags"), "redraw on change: a click redraws at once (its outline)")
gr5.DEBUG_CLICK("Bags/Bags", 0)
gr5.PR.ShowDetailsPanel(cira5)
check(fr5.title.text == "Cira Moonwhisper", "redraw on change: another player's panel draws at once: %r" % fr5.title.text)
# Borin's own state while Cira's panel shows: no redraw (once the rows her panel asked for are here)
play(wr5, LEAD, 5)
wr5.members[1]["level"] = 22; wr5.sync_roster(frames=False)
n5 = redraws5(); play(wr5, LEAD, 3)
check(redraws5() == n5, "redraw on change: Borin's level-up doesn't redraw Cira's panel (%d)" % (redraws5() - n5))
gr5.PR.HideDetailsPanel()
n5 = redraws5(); play(wr5, LEAD, 3)
check(redraws5() == n5, "redraw on change: a closed panel draws nothing")

# Performance: message budget, lost messages, event storms, memory
# ---------------------------------------------------------------------------
def refused(w):
    total = 0
    for lua in w.clients.values():
        for v in lua.globals().REFUSED.values():
            total += v
    return total


def counts(w, name):
    return dict(w.g(name).COUNT.items())


def reset_counts(w, name):
    g = w.g(name)
    for k in list(g.COUNT.keys()):
        g.COUNT[k] = 0


LONG = ["Some-Really-Long-AddOn-Folder-Name-Number-%02d" % i for i in range(10)]


def big_raid(addons=True):
    return [dict(name="Raider %02d Longlastname" % i, cls=classes[i % 9], addon=True,
                 addons={n: "loaded" for n in LONG} if addons else {}) for i in range(40)]


RL = "Raider 00 Longlastname"

# P1. Message budget in a raid of 40 with ten long add-ons each (11 with AllSet)
wp1 = World(big_raid(), raid=True)
for n in LONG:
    wp1.require(RL, n)
wp1.run(15)
start = len(wp1.sent)
wp1.slash(RL, ""); wp1.run(10)
msgs = wp1.sent[start:]
kinds = {}
per_sender = {}
for sender, m, _ in msgs:
    kinds[kind_letter(m)] = kinds.get(kind_letter(m), 0) + 1
    per_sender[sender] = per_sender.get(sender, 0) + 1
check(kinds == {"Q": 1, "A": 39, "K": 12, "I": 240},
      "budget: the first check of a session is 40 messages plus 12 asks (2 per item for the others' rows, 1 per item for "
      "the checker's) and 40 add-on rows in 3 parts, 40 space rows, 40 equipment rows and 40 food rows in 1 part %r" % kinds)
check(per_sender[RL] <= 15 and max(v for k, v in per_sender.items() if k != RL) <= 9,
      "budget: first check: the checker sends at most 15 messages, everyone else at most 9 (%d, %d)"
      % (per_sender[RL], max(v for k, v in per_sender.items() if k != RL)))
check(sum(len(m) for _, m, _ in msgs) <= 38600, "budget: first check in a raid of 40 is at most 38.6 KB (raised from 34.5 KB on 5 Dec 2026, no change to the protocol: the fake client's players now wear six more armour items, about 100 bytes more per equipment row, 4.1 KB for 40, because readiness follows Condition and a player in three items was always not ready; raised from 34.4 KB on 4 Dec 2026 for the talents fingerprint in every answer, its row only while a details panel shows the player; raised from 34.0 KB the same day for the inline weaponSkills value, k=0 in every answer and hello, 0.1 KB, and up to 3 bytes more each for players who know weapon skills, 0.3 KB in all; protocol 3, 4 Dec 2026: down from 41.2 KB, short keys and sender ids in every answer and row part; the bagList and foodList fingerprints, 3 Dec 2026; their rows only on hover; the inline pawn value; the inline trainer value and the spells fingerprint, 4 Dec 2026: 0.9 KB, and 0.3 KB for a trainer value of players who visited one, longer than the test's x; the bagContents fingerprint, 4 Dec 2026, its row only on a click), rows to the group (%d bytes)"
      % sum(len(m) for _, m, _ in msgs))
start = len(wp1.sent)
wp1.slash(RL, ""); wp1.run(4)
msgs = wp1.sent[start:]
kinds = {}
per_sender = {}
for sender, m, _ in msgs:
    kinds[kind_letter(m)] = kinds.get(kind_letter(m), 0) + 1
    per_sender[sender] = per_sender.get(sender, 0) + 1
check(kinds == {"Q": 1, "A": 39}, "budget: every later check in a raid of 40 is 40 messages %r" % kinds)
check(max(per_sender.values()) == 1, "budget: every player sends one message per check")
check(sum(len(m) for _, m, _ in msgs) <= 4800, "budget: a later check is at most 4.8 KB (4.6 KB until the inline weaponSkills value and the talents fingerprint, 4 Dec 2026, in every answer, the talents row only while a details panel shows the player; protocol 3, 4 Dec 2026: down from 8.0 KB, short keys and sender ids; the bagList and foodList fingerprints, 3 Dec 2026; the inline pawn value; the inline trainer value and the spells fingerprint, 4 Dec 2026: 0.9 KB, and 0.3 KB for a trainer value of players who visited one, longer than the test's x; the bagContents fingerprint) (%d bytes)"
      % sum(len(m) for _, m, _ in msgs))
check(refused(wp1) == 0, "budget: no message refused by the game's throttle")
start = len(wp1.sent)
wp1.run(60)
beats = [m for _, m, _ in wp1.sent[start:] if is_hello(m)]
check(len(beats) == 40 and sum(len(m) for m in beats) <= 4600,
      "budget: the heartbeat in a raid of 40 is 40 hellos a minute, at most 4.6 KB (protocol 3, 4 Dec 2026) (%d, %d bytes)"
      % (len(beats), sum(len(m) for m in beats)))

# P2. A raid forms: 38 players join, one every 2 seconds, after the leader has checked
pr = big_raid(addons=False)
wp2 = World(pr[:2], raid=True)
wp2.slash(RL, ""); wp2.run(4)
for i in range(2, 40):
    m = dict(pr[i], online=True, guid="Player-1-%08d" % (i + 1))
    wp2.members.append(m)
    add_client(wp2, m["name"])
    for name in wp2.clients:
        wp2.fire(name, "GROUP_ROSTER_UPDATE")
    wp2.fire(m["name"], "GROUP_JOINED")
    wp2.run(2)
wp2.run(30)
queries = len([1 for _, m, _ in wp2.sent if is_query(m)])
check(queries <= 1 + (38 * 2) // 10 + 2, "raid forming: at most one automatic check every 10 s (%d checks)" % queries)
check(refused(wp2) == 0, "raid forming: no message refused by the game's throttle")
check(wp2.last(RL)["installed"] == 40, "raid forming: all 40 have AllSet at the end")

# P3. Everyone in a raid of 40 goes through a loading screen at once (hellos) with a required list: rows unchanged,
# nothing asked
wp3 = World(big_raid(), raid=True)
wp3.require(RL, LONG[0]); wp3.slash(RL, ""); wp3.run(15)
q_before = len([1 for _, m, _ in wp3.sent if is_query(m)])
n_before = len(wp3.sent)
for name in list(wp3.clients):
    if name != RL:
        wp3.fire(name, "PLAYER_ENTERING_WORLD")
wp3.run(20)
q_after = len([1 for _, m, _ in wp3.sent if is_query(m)])
k_after = len([1 for _, m, _ in wp3.sent[n_before:] if m[0] in "KI"])
check(q_after == q_before and k_after == 0, "reload storm: 39 hellos, same fingerprints: no check, no asks (%d, %d)"
      % (q_after - q_before, k_after))
check(refused(wp3) == 0, "reload storm: no message refused by the game's throttle")
# P3b. Everyone but the leader reloads their UI at once: every reloaded AllSet starts empty and learns the group's state by itself.
# The first query heard is shared by all, the rows each of them lacks come to the whole group once, the leader asks nothing.
n_before = len(wp3.sent)
for name in list(wp3.clients):
    if name != RL:
        add_client(wp3, name)
        wp3.fire(name, "PLAYER_ENTERING_WORLD", False, True)
wp3.run(60)
new3 = wp3.sent[n_before:]
fq3 = [s_ for s_, m, _ in new3 if is_query(m, everyone=True)]
# At most two: two reloaded players whose automatic checks start within the same 0.1 s both send a query before
# hearing the other's (each waits 3 to 6 s at random; the send queue goes out every 0.1 s). Until 5 Dec 2026 every
# fake player drew from one shared random sequence, and this raid happened to draw no two that close; with its own
# numbers per player, as in the game, two collide here. Telling two such checks apart and keeping one is a follow-up.
check(1 <= len(fq3) <= 2, "reload storm: one check for the whole raid, two when two start in the same 0.1 s (%d)"
      % len(fq3))
check(not any(s_ == RL and m[0] == "K" for s_, m, _ in new3), "reload storm: the leader, who holds every row, asks for nothing")
check(len([1 for _, m, _ in new3 if m[0] == "I"]) <= 2 * 240,
      "reload storm: rows go out at most twice over (%d parts)" % len([1 for _, m, _ in new3 if m[0] == "I"]))
r3 = "Raider 17 Longlastname"
g3 = wp3.g(r3)
g3.NOW = wp3.now
held3 = [g3.PR.RowStatus(m["guid"], it) for m in wp3.members for it in ("addons", "space", "equipment", "food")]
check(all(g3.PR.Look(m["guid"]) == "installed" for m in wp3.members) and all(h == "here" for h in held3),
      "reload storm: a reloaded player sees the whole raid with every row (%d of %d here)"
      % (held3.count("here"), len(held3)))
check(refused(wp3) == 0, "reload storm: nothing refused by the game's throttle")

# P4. Throttled messages are sent again, not lost
wp4 = World(big_raid(), raid=True)
for n in LONG:
    wp4.require(RL, n)
wp4.run(15)
wp4.g(RL).THROTTLE_BURST = 1          # the leader may send only one message at once
wp4.g(RL).THROTTLE_REGEN = 0.5
wp4.slash(RL, "") ; wp4.run(10)     # 1 query and 6 asks, one a second once the game refuses
check(wp4.g(RL).REFUSED.throttle and wp4.g(RL).REFUSED.throttle > 0, "throttle: the game refused some of the leader's messages")
g4 = wp4.g(RL)
here = len([1 for m in wp4.members if g4.PR.RowStatus(m["guid"], "addons") == "here"])
check(here == 40 and wp4.last(RL)["installed"] == 40 and wp4.last(RL)["notready"] == [],
      "throttle: the refused messages went out later, every row arrived (%d)" % here)

# P5. A player whose messages are blocked (restricted content) is not shown as "No AllSet" for good
wp5 = World(addon_party()[:3])
wp5.require(LEAD, "BugSack"); wp5.run(15)
wp5.g("Cira Moonwhisper").LOCKDOWN = True
wp5.slash(LEAD, ""); wp5.run(4)
check(wp5.look(LEAD, "Cira Moonwhisper") == "missing", "lockdown: no answer within 3 s shows orange")
wp5.run(10)
wp5.g("Cira Moonwhisper").LOCKDOWN = False
wp5.run(10)
check(wp5.look(LEAD, "Cira Moonwhisper") == "notready", "lockdown: the late answer and add-on states correct the state")
o = wp5.open(LEAD, "Cira Moonwhisper")
check(o and G(o, "AddOns") == "AddOns: Loaded add-ons = 2 of 3; AllSet = Loaded (L); BugSack = Disabled (O); BugGrabber = Loaded (L)",
      "lockdown: the late row reaches the panel")
check(wp5.last(LEAD)["missing"] == [] and wp5.last(LEAD)["notready"] == ["Cira Moonwhisper"],
      "lockdown: [Post to group] uses the late answer")
wp5b = World(addon_party()[:3])
wp5b.g("Borin Stonehand").LOCKDOWN = True
wp5b.slash(LEAD, ""); wp5b.run(200)
sent_b = len([1 for s, _, _ in wp5b.sent if s == "Borin Stonehand"])
check(sent_b == 0, "lockdown: blocked messages are not sent while blocked")
check(wp5b.g("Borin Stonehand").PR.QueueSize(False) == 0,
      "lockdown: messages blocked for over a minute are dropped, all but the newest hello")

# P6. Event storm: 100 roster updates and 39 answers in one frame cost one roster scan and one redraw
wp6 = World(big_raid(addons=False), raid=True)
wp6.slash(RL, ""); wp6.run(4)
wp6.open(RL, "Raider 05 Longlastname")
reset_counts(wp6, RL)
for _ in range(100):
    wp6.g(RL).FIRE("GROUP_ROSTER_UPDATE")
wp6.run(0)
c = counts(wp6, RL)
check(c.get("Roster", 0) <= 3 and c.get("RefreshDebugPanel", 0) <= 1,
      "storm: 100 roster updates in one frame: %r" % c)
reset_counts(wp6, RL)
wp6.g(RL).SlashCmdList.ALLSET("")
wp6.deliver(); wp6.run(0)
c = counts(wp6, RL)
check(c.get("Roster", 0) <= 4 and c.get("RefreshDebugPanel", 0) <= 2,
      "storm: 39 answers in one frame: %r" % c)
other = "Raider 07 Longlastname"
reset_counts(wp6, other)
wp6.run(4)
check(counts(wp6, other).get("Roster", 0) <= 2, "storm: a player who didn't check does almost no work (%r)" % counts(wp6, other))

# P6b. Status flags (AFK, dead) fire for every unit many times a second in a fight: 100 in one frame, one redraw
wp6.open(RL, "Raider 05 Longlastname")
for m in wp6.members[1:11]:
    m["afk"] = True
wp6.sync_roster(frames=False)
reset_counts(wp6, RL)
for i in range(100):
    wp6.g(RL).FIRE("UNIT_FLAGS", "raid%d" % (i % 40 + 1))
    wp6.g(RL).FIRE("UNIT_FLAGS", "target")
wp6.run(0)
c = counts(wp6, RL)
afk = [wp6.g(RL).PR.Get(m["guid"], "game.status") for m in wp6.members[1:11]]
check(c.get("RefreshDebugPanel", 0) == 1 and c.get("RefreshDetailsPanel", 0) == 1 and afk == ["afk"] * 10,
      "storm: 200 status flag events in one frame, 10 players AFK: one redraw: %r, %r" % (c, afk))

# P6c. A join when the leader has no AllSet, on a network that takes 0.2 to 0.8 s: one query to the whole group, from
# the AllSet with the lowest GUID (before: every AllSet's timer that fired before it heard another's query sent one)
for size in (10, 25):
    ms = [dict(name="Lead Without", cls="WARRIOR", addon=False)]
    ms += [dict(name="Raider %02d Longlastname" % i, cls=classes[i % 9], addon=True) for i in range(size - 1)]
    wj = World(ms, raid=True, net=dict(latency=(0.2, 0.8), seed=3))
    wj.slash("Raider 05 Longlastname", ""); wj.run(60)
    n0 = len(wj.sent)
    wj.members.append(dict(name="New Joiner", cls="ROGUE", addon=False, online=True, guid="Player-1-00000099"))
    wj.sync_roster()
    for n in list(wj.clients):
        wj.fire(n, "GROUP_ROSTER_UPDATE")
    wj.run(40)
    full = [s for s, m, _ in wj.sent[n0:] if is_query(m, True)]
    check(full == ["Raider 00 Longlastname"], "join, leader without AllSet, %d players: one query from the first AllSet (%r)"
          % (size, full))
    check(all(wj.look(n, "New Joiner") == "missing" for n in wj.clients),
          "join, leader without AllSet, %d players: every AllSet shows the joiner orange" % size)

# P7. Memory: 200 players come and go over a long evening; memory and saved variables stay small
# (a raid of 10: every joiner's AllSet now checks the group and takes every row, which a raid of 40 makes slow to simulate
# 200 times; the leader's memory per join is what is measured)
wp7 = World(big_raid()[:10], raid=True)
wp7.require(RL, LONG[0]); wp7.slash(RL, ""); wp7.run(15)
g7 = wp7.g(RL)


def churn(w, rounds, base):
    for r in range(rounds):
        gone = w.members.pop(1)
        w.clients.pop(gone["name"], None)
        m = dict(name="Joiner %03d Lastname" % (base + r), cls="MAGE", addon=True, addons={LONG[0]: "loaded"}, online=True,
                 guid="Player-2-%08d" % (base + r))
        w.members.append(m)
        add_client(w, m["name"])
        w.fire(RL, "GROUP_ROSTER_UPDATE")
        w.fire(m["name"], "GROUP_JOINED")
        w.run(12)


# Collected every 20 joins, as the game's garbage collector runs all the time: 160 joins without a collection pile up
# enough short-lived strings to double Lua's string table (8192 slots, 32 KB more, which a collection never gives
# back), a one-off of the test's heap, not memory AllSet keeps per join (found when SelfTest.lua added its strings)
# The fake chat frame (PRINTS in the mock) kept every chat line, one "has AllSet" line per join, 100 bytes each; the
# game's chat frame keeps a few hundred lines and drops the oldest. Those lines, not AllSet, pushed the string table
# over 8192 slots on the last joins (4 Dec 2026, when the "Worn out at level" strings were added), so the log is
# emptied before each collection: what is measured is AllSet's memory.
CLEAR_CHAT = "for i = #PRINTS, 1, -1 do PRINTS[i] = nil end"
for r in range(0, 40, 20):
    churn(wp7, 20, r); wp7.clients[RL].execute(CLEAR_CHAT); g7.collectgarbage("collect")
# Lua's string table doubles once its strings outnumber its slots and shrinks again only below a quarter: a one-off
# 32 KB step whenever AllSet's own strings sit near a power of two (4 Dec 2026: removing the character tab moved them
# there). Grown before the first count, as a long session grows it, so the budget measures what joins keep
wp7.clients[RL].execute("local t = {} for i = 1, 20000 do t[i] = 'warm-' .. i end t = nil")
for _ in range(6):
    g7.collectgarbage("collect")        # each collection halves a table less than a quarter full, until it isn't
kb1 = g7.collectgarbage("count")
for r in range(40, 200, 20):
    churn(wp7, 20, r); wp7.clients[RL].execute(CLEAR_CHAT); g7.collectgarbage("collect")
kb2 = g7.collectgarbage("count")
players = len(list(g7.PR.players.keys()))
check(players <= 10, "memory: only players in the group are kept (%d)" % players)
check(kb2 - kb1 < 32, "memory: 160 more joins add less than 32 KB (%.1f KB)" % (kb2 - kb1))
db = dict(g7.AllSetDB.items())
check(sorted(db.keys()) == ["format", "memory", "settings", "window"]
      and set(dict(db["settings"].items()).keys()) <= {"requiredAdded", "requiredRemoved"}
      and len(lua_list(db["settings"].requiredAdded)) <= 10
      and not list(db["window"].keys()) and not list(db["memory"].keys()),
      "saved variables: the format and the leader's change to the required list, nothing else", lua_plain(db))

# P8. Garbage while an overlay is open in a raid of 40 (it redraws twice a second)
g6 = wp6.g(RL)
g6.collectgarbage("collect"); g6.collectgarbage("stop")
k0 = g6.collectgarbage("count")
for _ in range(120):
    g6.PR.RefreshDebugPanel()
kb = g6.collectgarbage("count") - k0
g6.collectgarbage("restart")
check(kb / 120 < 3, "garbage: an overlay redraw in a raid of 40 makes less than 3 KB (%.2f KB)" % (kb / 120))
g6.DEBUG_TAB("Network")
g6.collectgarbage("collect"); g6.collectgarbage("stop")
k0 = g6.collectgarbage("count")
for _ in range(120):
    g6.PR.RefreshDebugPanel()
kb = g6.collectgarbage("count") - k0
g6.collectgarbage("restart")
g6.DEBUG_TAB("Player")
check(kb / 120 < 3, "garbage: with the Network tab shown, a redraw in a raid of 40 makes less than 3 KB (%.2f KB)" % (kb / 120))

# P9. The details panel in a raid of 40 (review PR 5): a tick with nothing changed builds and draws nothing; a change to
# the player shown redraws that panel once. Measured on 5 Dec 2026: before, every tick read the cache 344 times and made
# 339 widget calls (SetText, SetPoint, Show, SetTextColor) in a raid of 40.
g6.PR.ShowDetailsPanel(wp6.guid("Raider 05 Longlastname")); play(wp6, RL, 1)
fd6 = g6.AllSetDetailsPanel


def reads6():
    return sum(c.n for c in g6.PR.cacheReads.values())


n6, r6, wc6 = fd6.redraws, reads6(), g6.WIDGET_CALLS
play(wp6, RL, 5)
idle_reads, idle_calls = (reads6() - r6) / 10, (g6.WIDGET_CALLS - wc6) / 10
check(fd6.redraws == n6 and idle_calls == 0 and idle_reads <= 10,
      "performance: an idle details panel in a raid of 40: no redraw, %.0f widget calls and %.0f cache reads a tick "
      "(budget 0 and 10; before: 339 and 344)" % (idle_calls, idle_reads))
n6, r6, wc6 = fd6.redraws, reads6(), g6.WIDGET_CALLS
wp6.members[5]["level"] = 30; wp6.sync_roster(frames=False); play(wp6, RL, 0.5)
ch_reads, ch_calls = reads6() - r6, g6.WIDGET_CALLS - wc6
check(fd6.redraws == n6 + 1 and ch_calls <= 300 and ch_reads <= 60,
      "performance: a level-up of the player shown in a raid of 40: one redraw, %d widget calls and %d cache reads "
      "(budget 300 and 60; the side tabs aren't read or placed again)" % (ch_calls, ch_reads))
g6.PR.HideDetailsPanel()

# ---------------------------------------------------------------------------
# Network and cache corner cases: what happens in real groups
# ---------------------------------------------------------------------------
def turn_on(w, who, folder):
    """The player turns an add-on on and it loads (load on demand): their addons row changes without a reload"""
    for a in w.g(who).ADDONS.values():
        if a.folder == folder:
            a.state = "loaded"
    w.fire(who, "ADDON_LOADED", folder)


def looks(w, viewer):
    """What the viewer's state and chat say about every member"""
    g = w.g(viewer)
    g.NOW = w.now
    return {key_of(m): g.PR.Look(m["guid"]) for m in w.members}


def mismatches(w, viewer):
    """Rows the viewer should hold and doesn't: (member, item) for every item the owner announced that this viewer knows,
    held with the owner's own fingerprint right now"""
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
            if g.PR.RowStatus(m["guid"], item.name) != "here" or e.fp != own:
                bad.append((k, item.name))
    return bad


def stuck(w, viewer):
    """Work left over on the viewer's client: asks waiting, rows half arrived, messages in the queue"""
    g = w.g(viewer)
    return g.PR.asksWaiting, g.PR.RowsArriving(), g.PR.QueueSize(False)


def roster_update(w):
    w.sync_roster()
    for n in list(w.clients):
        w.fire(n, "GROUP_ROSTER_UPDATE")


CIRA, BORIN, DAX, ELI = "Cira Moonwhisper", "Borin Stonehand", "Dax Ironfoot", "Eli Dawnshade"
TRUTH = {LEAD: "installed", BORIN: "installed", CIRA: "notready", DAX: "missing", ELI: "offline"}

# C1. The leader changes mid-run: a player who never checked becomes the checker. Their cache held fingerprints only;
# the first check asks for every row, and they see what the old leader sees.
c1 = World(addon_party())
c1.require(LEAD, "BugSack"); c1.slash(LEAD, ""); c1.run(4)
turn_on(c1, CIRA, "BugGrabber"); c1.run(5)          # an F message: the leader asks, the row comes to everyone
check(c1.g(BORIN).PR.RowStatus(c1.guid(CIRA), "addons") == "here", "leader change: before, Borin holds the new row too")
c1.require(BORIN, "BugSack"); c1.slash(BORIN, ""); c1.run(4)
check(looks(c1, BORIN) == looks(c1, LEAD) == TRUTH, "leader change: the new leader sees what the old one sees %r"
      % looks(c1, BORIN))
check(mismatches(c1, BORIN) == [] and mismatches(c1, LEAD) == [], "leader change: both hold every row as it is now %r"
      % mismatches(c1, BORIN))
# A leader who joined last checks at once, before any hello reached them
c1.members[4] = dict(name="Fen Ashgrove", cls="MAGE", addon=True, online=True, guid="Player-1-00000099", map="Westfall",
                     addons={"BugSack": "loaded"})       # Fen takes the offline Eli's place
add_client(c1, "Fen Ashgrove"); roster_update(c1)
c1.require("Fen Ashgrove", "BugSack"); c1.slash("Fen Ashgrove", ""); c1.run(4)
fen_truth = {LEAD: "installed", BORIN: "installed", CIRA: "notready", DAX: "missing", "Fen Ashgrove": "installed"}
check(looks(c1, "Fen Ashgrove") == fen_truth and mismatches(c1, "Fen Ashgrove") == [],
      "leader change: a leader who joined last sees everyone %r" % looks(c1, "Fen Ashgrove"))

# C2. The party becomes a raid and a player moves to another subgroup: unit ids change (party2 becomes raid4), the group
# channel changes (PARTY reaches only your own subgroup in a raid). An F message waiting in the queue goes to the raid.
c2 = World(addon_party()[:3] + [dict(name="Fen Ashgrove", cls="MAGE", addon=True, map="Westfall", addons={"BugSack": "loaded"})])
c2.require(LEAD, "BugSack"); c2.slash(LEAD, ""); c2.run(4)
c2.g(CIRA).LOCKDOWN = True
turn_on(c2, CIRA, "BugSack"); c2.run(3)               # her F waits in her queue, still meant for the party
c2.raid = True
cira2 = c2.members.pop(2)
cira2["subgroup"] = 2
c2.members.append(cira2)                              # raid order: Cira is raid4 now, alone in group 2
for m in c2.members[:3]:
    m["subgroup"] = 1
roster_update(c2); c2.run(1)
c2.g(CIRA).LOCKDOWN = False; c2.run(5)
check(c2.look(LEAD, CIRA) == "installed", "raid: the F message queued in the party reaches the leader in the raid")
check(all(ch == "RAID" for s_, m, ch in c2.sent if s_ == CIRA and m[0] == "F"), "raid: it went out on RAID")
o = c2.open(LEAD, CIRA)
check(o and o["name"] == CIRA and V(o, "Player/Class") == "Druid", "raid: her panel opens")
c2.slash(LEAD, ""); c2.run(4)
check(looks(c2, LEAD) == {LEAD: "installed", BORIN: "installed", CIRA: "installed", "Fen Ashgrove": "installed"}
      and mismatches(c2, LEAD) == [], "raid: a check reaches every subgroup %r" % looks(c2, LEAD))
check(c2.g(LEAD).PR.Get(c2.guid(CIRA), "game.unit") == "raid4", "raid: the cache follows her to raid4")

# C3. A player leaves and rejoins within seconds: the cache forgets her and builds her again with one automatic check
c3 = World(addon_party()[:4])
c3.require(LEAD, "BugSack"); c3.slash(LEAD, ""); c3.run(15)
p_before = len(c3.prints(LEAD))
q_before = len([1 for _, m, _ in news(c3.sent) if is_query(m)])
gone = c3.members.pop(2); roster_update(c3); c3.run(2)
check(c3.g(LEAD).PR.players[c3.guid(CIRA)] is None, "leave: the cache forgets her")
c3.members.insert(2, gone); roster_update(c3); c3.fire(CIRA, "GROUP_JOINED"); c3.run(20)
check(looks(c3, LEAD) == {LEAD: "installed", BORIN: "installed", CIRA: "notready", DAX: "missing"}
      and mismatches(c3, LEAD) == [], "rejoin: she is judged again, every row back %r" % looks(c3, LEAD))
check(len([1 for _, m, _ in news(c3.sent) if is_query(m)]) == q_before + 1, "rejoin: one automatic check")
check(len(c3.prints(LEAD)) == p_before + 1 and CIRA in c3.prints(LEAD)[-1], "rejoin: one chat line about her %r"
      % c3.prints(LEAD)[p_before:])

# C4. Players from other realms, and two players with the same name: told apart by GUID, whispered as Name-Realm.
# Their GUIDs end the same, so an ask for one is an ask for both: each row still lands with its owner.
c4 = World([dict(name="Arin Lightbringer", cls="PALADIN", addon=True, addons={"BugSack": "loaded"}),
            dict(name="Borin Stonehand", cls="WARRIOR", addon=True, realm="ArgentDawn", guid="Player-11-0000BEEF",
                 addons={"BugSack": "loaded"}),
            dict(name="Borin Stonehand", cls="WARRIOR", addon=True, realm="Silvermoon", guid="Player-22-0000BEEF",
                 addons={"BugSack": "disabled"})])
c4.require(LEAD, "BugSack"); c4.slash(LEAD, ""); c4.run(4)
AD, SM = "Borin Stonehand-ArgentDawn", "Borin Stonehand-Silvermoon"
check(looks(c4, LEAD) == {LEAD: "installed", AD: "installed", SM: "notready"} and mismatches(c4, LEAD) == [],
      "realms: same name, each judged on their own row %r" % looks(c4, LEAD))
check(c4.last(LEAD)["notready"] == [SM], "realms: chat names the player with the realm %r" % c4.last(LEAD)["notready"])
check({ch for _, m, ch in c4.sent if m[0] == "I"} == {"PARTY"}
      and not any(m.endswith("0000BEEF,0000BEEF") for _, m, _ in c4.sent)
      and c4.g(AD).PR.Get(c4.guid(LEAD), "game.name") == "Arin Lightbringer", "realms: rows go to the group, the shared id asked for once")
o = c4.open(LEAD, SM)
check(o and o["name"] == SM and V(o, "AddOns/BugSack") == "Disabled (O)", "realms: the panel shows the right one")

# C5. Loading screens: a player behind one misses every message. A check, an ask or a row sent meanwhile is made good:
# the query is asked again, the hello after the loading screen brings the asks back, even right after joining.
c5 = World(addon_party()[:3])
c5.require(LEAD, "BugSack")
c5.fire(BORIN, "GROUP_JOINED"); c5.run(3.1)          # Borin's hello: just sent
c5.loading.add(BORIN)
c5.slash(LEAD, ""); c5.run(3.5)
check(c5.look(LEAD, BORIN) == "missing", "loading screen: no answer within 3 s")
c5.loading.discard(BORIN); c5.fire(BORIN, "PLAYER_ENTERING_WORLD"); c5.run(15)
check(looks(c5, LEAD) == {LEAD: "installed", BORIN: "installed", CIRA: "notready"} and mismatches(c5, LEAD) == [],
      "loading screen: after it, Borin answers and every row arrives %r" % looks(c5, LEAD))
# An ask sent while the owner is loading
c5b = World(addon_party()[:3])
c5b.require(LEAD, "BugSack"); c5b.slash(LEAD, ""); c5b.run(0.2)
c5b.loading.add(CIRA); c5b.run(2)
check(c5b.g(LEAD).PR.RowStatus(c5b.guid(CIRA), "addons") == "pending", "loading screen: the ask went unheard")
c5b.loading.discard(CIRA); c5b.fire(CIRA, "PLAYER_ENTERING_WORLD"); c5b.run(5)
check(mismatches(c5b, LEAD) == [] and c5b.look(LEAD, CIRA) == "notready" and stuck(c5b, LEAD) == (0, 0, 0),
      "loading screen: her hello brings the ask back, every row arrives %r" % mismatches(c5b, LEAD))

# C6. Combat and encounters. The game hides names and GUIDs: a roster update forgets nobody and names stay. A row asked
# for in an encounter is whispered to the name from the cache. Messages blocked for a whole boss fight (90 s) still go out.
c6 = World(addon_party()[:3])
c6.require(LEAD, "BugSack"); c6.slash(LEAD, ""); c6.run(4)
for n in c6.clients:
    c6.g(n).SECRET_UNITS = True
c6.fire(LEAD, "GROUP_ROSTER_UPDATE"); c6.run(1)
check(len(list(c6.g(LEAD).PR.players.keys())) == 3 and looks(c6, LEAD) == {LEAD: "installed", BORIN: "installed", CIRA: "notready"},
      "encounter: secret GUIDs forget nobody %r" % looks(c6, LEAD))
for n in c6.clients:
    c6.g(n).SECRET_UNITS = "names"
c6.fire(LEAD, "GROUP_ROSTER_UPDATE"); c6.fire(CIRA, "GROUP_ROSTER_UPDATE"); c6.run(1)
o = c6.open(LEAD, CIRA)
check(o and o["name"] == CIRA and V(o, "Player/Level") == "19" and V(o, "Player/Location") == "Stormwind City",
      "encounter: secret names, levels and maps leave the known ones %r" % (o and o["rows"]))
turn_on(c6, CIRA, "BugSack"); c6.run(5)
check(c6.look(LEAD, CIRA) == "installed", "encounter: Cira's row is whispered to the leader's name from her cache")
for n in c6.clients:
    c6.g(n).SECRET_UNITS = False
c6.g(BORIN).LOCKDOWN = True
for _slot in (1, 3, 5, 7, 16):      # head, shoulders, chest, legs and main hand broken: Condition red
    c6.g(BORIN).DURABILITY[_slot][1] = 0
c6.fire(BORIN, "UPDATE_INVENTORY_DURABILITY"); c6.run(90)
check(c6.look(LEAD, BORIN) == "installed", "boss fight: Borin's F message is blocked")
c6.g(BORIN).LOCKDOWN = False; c6.run(5)
check(c6.look(LEAD, BORIN) == "notready", "boss fight: after 90 s blocked, the F message still goes out")

# C6b. Everything secret at once. The fake client's secrets are as strict as the game's (5 Dec 2026): type() gives the
# real type, and arithmetic, ordering, indexing or calling one is an error. Every panel, tab and badge still draws.
c6b = World(addon_party()[:3])
c6b.require(LEAD, "BugSack"); c6b.slash(LEAD, ""); c6b.run(4)
g6b = c6b.g(LEAD)
_sec = c6b.clients[LEAD].execute("""
    local function errs(f) return not pcall(f) end
    return type(SECRET) == "number", type(SECRET_STRING) == "string", type(SECRET_BOOL) == "boolean",
        errs(function() return SECRET + 1 end), errs(function() return SECRET < 1 end),
        errs(function() return SECRET_STRING.x end), issecretvalue("a" .. SECRET_STRING) and issecretvalue(SECRET)""")
check(tuple(_sec) == (True,) * 7,
      "fake client: a secret has its real type, arithmetic, ordering and indexing are errors, concatenating gives a "
      "secret string %r" % (tuple(_sec),))
g6b.SECRET_UNITS = True; g6b.HEALTH_SECRET = True; g6b.MANA_SECRET = True
_err6b = []
try:
    c6b.fire(LEAD, "GROUP_ROSTER_UPDATE"); c6b.run(2)
    for _m in (LEAD, BORIN, CIRA):
        g6b.PR.ShowDetailsPanel(c6b.guid(_m)); g6b.TICK()
        open_panel(c6b, LEAD, _m)
        for _t in ("Player", "Cache", "Network", "Changelog"):
            c6b.tab(LEAD, _t)
        g6b.TICK()
    c6b.run(5)
except Exception as e:  # a Lua error in AllSet
    _err6b.append(str(e)[:400])
check(_err6b == [] and len(list(g6b.PR.players.keys())) == 3,
      "encounter: names, GUIDs, levels, maps, health and mana all secret: every panel and tab draws %r" % (_err6b,))

# C7. A disconnect and reconnect within seconds: the game never shows them offline, their AllSet restarts. Rows
# that were asked for meanwhile come with the hello; no chat line, the state stays.
c7 = World(addon_party()[:3])
c7.require(LEAD, "BugSack"); c7.slash(LEAD, ""); c7.run(0.2)
p_before = len(c7.prints(LEAD))
del c7.clients[BORIN]; c7.run(2)
add_client(c7, BORIN); c7.fire(BORIN, "PLAYER_ENTERING_WORLD"); c7.run(15)
check(mismatches(c7, LEAD) == [] and stuck(c7, LEAD) == (0, 0, 0), "reconnect: every row arrives %r" % mismatches(c7, LEAD))
check(c7.look(LEAD, BORIN) == "installed", "reconnect: Borin has AllSet")

# C7b. A login in the game's real order: the group arrives after PLAYER_ENTERING_WORLD. It is this client's arrival,
# not five players joining: nobody in focus, the client's own check at 3 to 6 s (it waited 12 to 15 s before)
c7b = World(addon_party()[:4])
c7b.slash(LEAD, ""); c7b.run(30)
del c7b.clients[BORIN]; c7b.run(2)
add_client(c7b, BORIN, late_roster=True)
c7b.fire(BORIN, "PLAYER_ENTERING_WORLD", True, False); c7b.run(1)
c7b.sync_roster(); c7b.fire(BORIN, "GROUP_ROSTER_UPDATE")
n0 = len(c7b.sent)
c7b.run(7)
gb = c7b.g(BORIN)
check([s for s, m, _ in c7b.sent[n0:] if is_query(m, True)] == [BORIN] and gb.PR.check
      and next(iter(gb.PR.check.focus.keys()), None) is None,
      "login, group reported late: Borin's own check within 7 s, nobody in focus")
c7b.run(10)
check(all(c7b.look(BORIN, key_of(m)) in ("installed", "missing", "notready") for m in c7b.members),
      "login, group reported late: Borin sees everyone: %r" % {key_of(m): c7b.look(BORIN, key_of(m)) for m in c7b.members})

# C8. Two checks at the same time, and one starting while the other's rows are still arriving
c8 = World(addon_party())
c8.require(LEAD, "BugSack"); c8.require(BORIN, "Details")
c8.slash(LEAD, ""); c8.slash(BORIN, ""); c8.run(1); c8.slash(CIRA, ""); c8.run(15)
check(looks(c8, LEAD) == TRUTH and looks(c8, BORIN)[CIRA] == "notready" and looks(c8, CIRA)[BORIN] == "installed",
      "overlapping checks: each leader judges with their own list %r %r" % (looks(c8, LEAD), looks(c8, BORIN)))
check(all(mismatches(c8, n) == [] for n in (LEAD, BORIN, CIRA)), "overlapping checks: everyone holds every row")
check(refused(c8) == 0, "overlapping checks: nothing refused by the throttle")

# C9. A row changes while it is on its way in parts: an older and a newer version arrive mixed up. Both complete; the
# older one never replaces the newer one, and nothing is left half arrived.
c9 = World([dict(name="Arin Lightbringer", cls="PALADIN", addon=True),
            dict(name="Borin Stonehand", cls="WARRIOR", addon=True, addons={n: "loaded" for n in LONG})])
c9.slash(LEAD, ""); c9.run(4)
gb9, ga9 = c9.g(BORIN), c9.g(LEAD)
old = list(gb9.PR.RowMessages("addons", gb9.PR.OwnRow("addons")).values())
for a in gb9.ADDONS.values():
    if a.folder == LONG[3]:
        a.state = "disabled"
gb9.PR.RefreshOwnRows("addons"); gb9.PR.StoreOwnRows()
new = list(gb9.PR.RowMessages("addons", gb9.PR.OwnRow("addons")).values())
check(len(old) == 3 and len(new) == 3, "parts: the row comes in 3 parts")
ga9.PR.OnFingerprints(c9.guid(BORIN), ga9.PR.DecodeFingerprints(gb9.PR.OwnFingerprints()), True)   # the F message
for msg in [old[0], new[0], old[1], new[1], new[2], old[2]]:
    ga9.FIRE("CHAT_MSG_ADDON", "AllSet", msg, "WHISPER", BORIN)
check(mismatches(c9, LEAD) == [] and ga9.PR.RowsArriving() == 0,
      "parts: mixed up, the newer value is held, nothing half arrived %r" % mismatches(c9, LEAD))
row9 = ga9.PR.Row(c9.guid(BORIN), "addons")
check(row9 and row9.byName[LONG[3].lower()] == "O", "parts: the value is the newer one, whole")
broken = new[1].replace(LONG[5], LONG[6])
ga9.FIRE("CHAT_MSG_ADDON", "AllSet", new[0], "WHISPER", BORIN)
ga9.FIRE("CHAT_MSG_ADDON", "AllSet", broken, "WHISPER", BORIN)
ga9.FIRE("CHAT_MSG_ADDON", "AllSet", new[2], "WHISPER", BORIN)
row9 = ga9.PR.Row(c9.guid(BORIN), "addons")
check(row9 and row9.byName[LONG[5].lower()] == "L", "parts: a part that doesn't fit the fingerprint is "
      "thrown away")
ga9.FIRE("CHAT_MSG_ADDON", "AllSet", old[0], "WHISPER", BORIN)          # a stray part of the old version, late
c9.run(31)
check(ga9.PR.RowsArriving() == 0, "parts: a row that stops arriving is forgotten after 30 s")

# C10. Fingerprint collisions. Two values with the same fingerprint would hide a change for good, so the fingerprint has
# 36 bits and every small change to a row (a count or durability point up or down, one add-on's state) gives a new one.
gf = c9.g(LEAD)
FP = gf.PR.Fingerprint
seen, coll = {}, 0
for a in range(0, 41):
    for b in range(0, 41):
        for c in range(0, 41):
            v = "%d,%d,%d" % (a, b, c)
            f = FP(v)
            if f in seen and seen[f] != v:
                coll += 1
            seen[f] = v
check(coll == 0, "fingerprints: every food row from 0,0,0 to 40,40,40 has its own (%d collisions in %d)" % (coll, len(seen)))
base = [(1, 52, 60), (3, 40, 50), (5, 18, 100), (7, 60, 75), (8, 33, 40), (10, 0, 35), (16, 80, 105), (17, 70, 85)]
near = 0
for i in range(len(base)):
    for j in range(len(base)):
        for di in range(-5, 6):
            for dj in range(-5, 6):
                if (di, dj) == (0, 0) or (i == j and di + dj == 0):
                    continue
                vals = [list(x) for x in base]
                vals[i][1] = max(0, vals[i][1] + di)
                vals[j][1] = max(0, vals[j][1] + dj)
                orig = ",".join("%d:%d:24:%d/%d" % (x[0], 50000 + x[0], x[1], x[2]) for x in base)
                changed = ",".join("%d:%d:24:%d/%d" % (x[0], 50000 + x[0], x[1], x[2]) for x in vals)
                if changed != orig and FP(changed) == FP(orig):
                    near += 1
check(near == 0, "fingerprints: no change of one or two durability values collides (%d)" % near)
row = ",".join("%s:L" % n for n in LONG)
check(all(FP(row) != FP(row.replace(n + ":L", n + ":" + x)) for n in LONG for x in "OVDBE"),
      "fingerprints: one add-on's state changed always gives a new fingerprint")

# C11. Different protocols in one group, as during a release: an AllSet with a newer protocol is shown as such (not
# "older", nothing for its player to do); a newer AllSet on protocol 3 with an item this one doesn't know works as usual
c11 = World(addon_party()[:3])
c11.clients[BORIN].execute("PR.PROTOCOL = 4")
c11.clients[CIRA].execute('''
    local item = { name = "townCheck", key = "z", what = "made up", read = function() return "Goldshire" end, decode = function(v) return v end }
    table.insert(PR.ITEMS, item); PR.ITEM_BY_NAME.townCheck = item
    PR.RefreshOwnRows()''')
c11.slash(LEAD, ""); c11.run(4)
o = c11.open(LEAD, BORIN)
check(V(o, "AddOns/Loaded add-ons") == "Unknown, newer AllSet" and V(o, "AllSet/Protocol Version") == "Newer than 3",
      "protocols: a newer protocol is Unknown, newer AllSet %r" % o["rows"])
check(c11.look(LEAD, BORIN) == "installed", "protocols: without rules, a newer AllSet has AllSet")
c11.require(LEAD, "BugSack")
check(c11.look(LEAD, BORIN) == "notready" and c11.last(LEAD) is not None, "protocols: required add-ons can't be judged")
c11.slash(LEAD, ""); c11.run(4); c11.post(LEAD)
check(not any(BORIN in m for _, m, _ in c11.chat), "protocols: nothing is posted for the player with the newer AllSet %r"
      % [m for _, m, _ in c11.chat])
check(not any(is_kind(m, "K") and wire(m)[1]["item"] == "?z" for _, m, _ in c11.sent) and [x for x in mismatches(c11, LEAD) if x[0] == CIRA] == []
      and c11.look(LEAD, CIRA) == "notready", "protocols: an item this AllSet doesn't know is ignored, the rest works")

# C12. Clock jumps: the leader's computer sleeps for 2 minutes right after /allset. Every timer runs at once when it wakes,
# before the answers that waited for it: they arrive late and correct the result. Nobody is taken for silent.
c12 = World(addon_party()[:3])
c12.require(LEAD, "BugSack"); c12.suspend(LEAD); c12.g(LEAD).SlashCmdList.ALLSET(""); c12.run(120)
c12.resume(LEAD); c12.run(15)
check(looks(c12, LEAD) == {LEAD: "installed", BORIN: "installed", CIRA: "notready"} and mismatches(c12, LEAD) == [],
      "clock jump: the late answers correct the result %r" % looks(c12, LEAD))
check(c12.last(LEAD)["installed"] == 3, "clock jump: the summary too")
q12 = len([1 for _, m, _ in c12.sent if is_query(m)])
c12.suspend(LEAD); c12.run(400); c12.resume(LEAD); c12.run(5)
check(len([1 for _, m, _ in c12.sent if is_query(m)]) == q12 and looks(c12, LEAD)[BORIN] == "installed",
      "clock jump: after 6 min asleep nobody is taken for silent")
# A member's computer sleeps with an F message waiting: it goes out when it wakes, even after more than a minute
c12.g(CIRA).LOCKDOWN = True
turn_on(c12, CIRA, "BugSack"); c12.run(3); c12.suspend(CIRA); c12.run(120)
c12.g(CIRA).LOCKDOWN = False; c12.resume(CIRA); c12.run(5)
check(c12.look(LEAD, CIRA) == "installed", "clock jump: the F message waiting on a sleeping computer still goes out")

# ---------------------------------------------------------------------------
# The heartbeat: every AllSet in a group sends a hello every 60 s, changed or not
# ---------------------------------------------------------------------------
# H1. A lost hello: Borin reloads with a new AllSet and his hello is lost. The next heartbeat brings the new version.
h1 = World(addon_party()[:3])
h1.slash(LEAD, ""); h1.run(4)
add_client(h1, BORIN, version="2")
h1.loading.add(LEAD); h1.fire(BORIN, "PLAYER_ENTERING_WORLD"); h1.run(4); h1.loading.discard(LEAD)
check(h1.g(LEAD).PR.Get(h1.guid(BORIN), "allset.version") == "1", "lost hello: the leader missed it")
h1.run(60)
check(h1.g(LEAD).PR.Get(h1.guid(BORIN), "allset.version") == "2", "lost hello: within a minute the heartbeat brings it")
beats = [m for s_, m, _ in h1.sent if s_ == CIRA and is_hello(m)]
check(1 <= len(beats) <= 2, "heartbeat: one hello a minute (%d in 64 s)" % len(beats))

# H2. A message dropped for good: Cira's F message is lost. Her next heartbeat brings the fingerprint, the leader asks.
h2 = World(addon_party()[:3])
h2.require(LEAD, "BugSack"); h2.slash(LEAD, ""); h2.run(4)
h2.loading.add(LEAD); turn_on(h2, CIRA, "BugSack"); h2.run(3); h2.loading.discard(LEAD)
check(h2.look(LEAD, CIRA) == "notready", "dropped F: the leader didn't hear it")
h2.run(65)
check(h2.look(LEAD, CIRA) == "installed" and mismatches(h2, LEAD) == [], "dropped F: the heartbeat makes it good")

# H3. An AllSet that goes silent while its player stays online (an error stopped it): after 2.5 min without a hello, the
# leader asks again; no answer turns the state to No AllSet with one chat line. Nobody else is asked.
h3 = World(addon_party()[:4])
h3.slash(LEAD, ""); h3.run(4)
del h3.clients[BORIN]
p_before = len(h3.prints(LEAD))
h3.run(140)
check(looks(h3, LEAD)[BORIN] == "installed", "silent: still Has AllSet before 2.5 min")
n_before = len(h3.sent)
h3.run(60)
check(h3.look(LEAD, BORIN) == "missing", "silent: then asked again, no answer: No AllSet")
check(h3.prints(LEAD)[p_before:] == ["|cffffcc00AllSet|r: Borin Stonehand doesn't have AllSet. " + LINK],
      "silent: one chat line %r" % h3.prints(LEAD)[p_before:])
qs = [m for _, m, _ in h3.sent[n_before:] if is_query(m)]
check(qs and all(wire(m)[1]["ids"] == "00000002" for m in qs), "silent: only Borin is asked %r" % qs)
check(not any(s_ != LEAD and is_query(m) for s_, m, _ in h3.sent[n_before:]),
      "silent: only the leader watches for silent AllSets, not Cira or Dax, who never typed /allset")
check(looks(h3, LEAD) == {LEAD: "installed", BORIN: "missing", CIRA: "installed", DAX: "missing"},
      "silent: the others stay as they were %r" % looks(h3, LEAD))
add_client(h3, BORIN); h3.fire(BORIN, "PLAYER_ENTERING_WORLD"); h3.run(5)
check(looks(h3, LEAD)[BORIN] == "installed" and h3.prints(LEAD)[-1].endswith("Borin Stonehand now has AllSet."),
      "silent: back after a reload, green again")
# Restricted content blocks every message, the leader's too: nobody is taken for silent
h3b = World(addon_party()[:3])
h3b.slash(LEAD, ""); h3b.run(4)
for n in h3b.clients:
    h3b.g(n).LOCKDOWN = True
h3b.run(400)
check(looks(h3b, LEAD)[BORIN] == "installed", "silent: not while the game blocks every message")
for n in h3b.clients:
    h3b.g(n).LOCKDOWN = False
h3b.run(200)
check(looks(h3b, LEAD) == {LEAD: "installed", BORIN: "installed", CIRA: "installed"}, "silent: and after it nothing changed")

# ---------------------------------------------------------------------------
# A flaky and slow network: messages lost (20% per message and player), late (0.5 to 3 s) and overtaking each other.
# A group still ends up right: every state, every row, nothing left in asks, parts or queues.
# ---------------------------------------------------------------------------
FLAKY = dict(loss=0.2, latency=(0.5, 3.0))
for seed in range(1, 6):
    n1 = World(addon_party(), net=dict(FLAKY, seed=seed))
    n1.require(LEAD, "BugSack"); n1.slash(LEAD, ""); n1.run(90)
    check(looks(n1, LEAD) == TRUTH and mismatches(n1, LEAD) == [] and stuck(n1, LEAD) == (0, 0, 0),
          "flaky network (seed %d): the party is right within 90 s %r %r %r"
          % (seed, looks(n1, LEAD), mismatches(n1, LEAD), stuck(n1, LEAD)))
    check(n1.last(LEAD)["installed"] == 3 and n1.last(LEAD)["notready"] == [CIRA],
          "flaky network (seed %d): the summary too" % seed)
n2 = World(big_raid(), raid=True, net=dict(FLAKY, seed=7))
for n in LONG[:2]:
    n2.require(RL, n)
n2.slash(RL, ""); n2.run(120)
wrong = {k: v for k, v in looks(n2, RL).items() if v != "installed"}
check(not wrong and mismatches(n2, RL) == [] and stuck(n2, RL) == (0, 0, 0),
      "flaky network: a raid of 40 is right within 2 min (%d messages lost) %r %r %r"
      % (n2.lost, wrong, mismatches(n2, RL)[:5], stuck(n2, RL)))
check(refused(n2) == 0, "flaky network: nothing refused by the throttle")
# Slow, nothing lost: answers come after the 3 s wait. The chat line said "Not installed"; each late answer adds a line.
# Scenarios don't change each other: the same flaky world, made again after another world has run, sends the same
# messages at the same times (every client draws from its own math.random since 5 Dec 2026; before, one sequence for
# the whole file, so a world made earlier changed how a later raid lost its messages)
def flaky_log():
    w_ = World(addon_party(), net=dict(FLAKY, seed=11))
    w_.slash(LEAD, ""); w_.run(30)
    return [(s_, m_) for s_, m_, _ in w_.sent]


_fl1 = flaky_log()
_other = World(big_raid(), raid=True); _other.slash(RL, ""); _other.run(20)
check(flaky_log() == _fl1, "order: a scenario sends the same messages whatever ran before it (%d messages)" % len(_fl1))

n3 = World(addon_party()[:3], net=dict(latency=(2.5, 3.0), seed=3))
n3.slash(LEAD, ""); n3.run(3.2)
check(n3.last(LEAD)["missing"] == [BORIN, CIRA], "slow network: after 3 s nobody has answered yet")
n3.run(10)
check(n3.last(LEAD)["missing"] == [] and n3.last(LEAD)["installed"] == 3, "slow network: the late answers correct it")
check(sorted(n3.prints(LEAD)[-2:]) == ["|cffffcc00AllSet|r: " + BORIN + " has AllSet.", "|cffffcc00AllSet|r: " + CIRA + " has AllSet."],
      "slow network: one line for each late answer %r" % n3.prints(LEAD)[-2:])
# The harness itself: the wire hands each client its messages in the order they arrive (a heap since 5 Dec 2026),
# and every message on the wire is handed over or still waiting, none skipped
nh = World(addon_party()[:3], net=dict(latency=(0.1, 3.0), seed=5))
heard_at = []
_fire = nh.g(LEAD).FIRE


def _record(event, *args):
    if event == "CHAT_MSG_ADDON":
        heard_at.append(nh.now)
    return _fire(event, *args)


nh.g(LEAD).FIRE = _record
nh.require(LEAD, "BugSack"); nh.slash(LEAD, ""); nh.run(1)
turn_on(nh, CIRA, "BugSack"); nh.run(80)
check(len(heard_at) > 10 and heard_at == sorted(heard_at) and nh.wire == [],
      "harness: a client hears its messages in the order they arrive, and the wire ends empty (%d heard)" % len(heard_at))

# Mixed up order: an F message overtaken by an older answer still ends with the newest row
n4 = World(addon_party()[:3], net=dict(latency=(0.1, 3.0), seed=11))
n4.require(LEAD, "BugSack"); n4.slash(LEAD, ""); n4.run(1)
turn_on(n4, CIRA, "BugSack"); n4.run(80)
check(n4.look(LEAD, CIRA) == "installed" and mismatches(n4, LEAD) == [], "messages overtaking each other: the newest row wins")

# ---------------------------------------------------------------------------
# Protocol 3 (Holger, 4 Dec 2026, before 1.0): short item keys, the sender's short id, the answer is a hello with the
# query's id, F messages carry only what changed, unknown values short, and no message over 255 bytes
# ---------------------------------------------------------------------------
# W1. Every item has a one-letter key, the tests' list of keys is the add-on's, and a value reads back the same
gw = World(party()[:2]).g(LEAD)
item_keys = {gw.PR.ITEMS[i].key: gw.PR.ITEMS[i].name for i in range(1, len(gw.PR.ITEMS) + 1)}
check(item_keys == KEYS, "protocol 3: every item in Items.lua has the key the protocol gives it %r" % item_keys)
check(gw.PR.PROTOCOL == 3, "protocol 3: PR.PROTOCOL is 3")
for value, wire_value in (("unknown", "?"), ("unknown-api", "?a"), ("unknown-secret", "?s"), ("unknown-locale", "?l"),
                          ("2", "2"), ("1_14", "1_14"), ("12_58_60", "12_58_60"), ("-", "-")):
    check(gw.PR.WireValue(value) == wire_value and gw.PR.FromWire(wire_value) == value,
          "protocol 3: an inline value %r travels as %r and reads back the same" % (value, wire_value))
check(gw.PR.FromWire("?q") == "unknown", "protocol 3: an unknown reason this AllSet doesn't know reads as plain unknown")
decoded = gw.PR.DecodeFingerprints("a=k7Qx2m,t=?s,z=abcdef,r=1_14")
check(dict(decoded.items()) == {"addons": "k7Qx2m", "unspentTalentPoints": "unknown-secret", "reagents": "1_14"},
      "protocol 3: fingerprints read by key into item names; a key this AllSet doesn't know is left out %r"
      % dict(decoded.items()))

# W2. A check: one query, the answers are hellos that carry its id, from the sender's short id
w3a = World(addon_party()[:3])
w3a.slash(LEAD, ""); w3a.run(3.5)
q3 = [m for _, m, _ in w3a.sent if is_query(m)]
ans3 = {s_: m for s_, m, _ in w3a.sent if is_answer(m)}
check(len(q3) == 1 and set(ans3) == {"Borin Stonehand", "Cira Moonwhisper"}
      and all(wire(m)[1]["checkId"] == wire(q3[0])[1]["checkId"] for m in ans3.values()),
      "protocol 3: each answer is a hello carrying the query's id %r" % list(ans3.values()))
check(not any(m.startswith("A;") for _, m, _ in w3a.sent), "protocol 3: no A messages any more")
check(wire(ans3["Borin Stonehand"])[1]["id"] == w3a.guid("Borin Stonehand")[-8:]
      and w3a.guid("Borin Stonehand") not in ans3["Borin Stonehand"],
      "protocol 3: the sender is the last 8 characters of its GUID, not the whole GUID: " + ans3["Borin Stonehand"])
check(set(fps_of(ans3["Borin Stonehand"])) == {"addons", "unspentTalentPoints", "space", "equipment", "food", "bagList",
                                            "bagContents", "foodList", "pawn", "trainer", "spells", "weaponSkills",
                                            "talents"},
      "protocol 3: a warrior's answer has every item but the hunter's and the reagent classes' %r" % fps_of(ans3["Borin Stonehand"]))
check(w3a.look(LEAD, "Borin Stonehand") == "installed" and mismatches(w3a, LEAD) == [],
      "protocol 3: the leader holds every row after the check")
lat = w3a.g(LEAD).PR.net.answer
check(lat.n == 2, "protocol 3: the answers are timed as answers, not taken for hellos (%d)" % lat.n)
w3a.fire("Borin Stonehand", "GROUP_JOINED"); w3a.run(3)
hellos = [m for s_, m, _ in w3a.sent if is_hello(m) and s_ == "Borin Stonehand"]
check(hellos and wire(hellos[-1])[1]["version"] == "1" and fps_of(hellos[-1]) == fps_of(ans3["Borin Stonehand"]),
      "protocol 3: a hello has no check id, the version and every fingerprint: %r" % hellos[-1:])

# W3. A loot: the F message names only the items that changed; the leader keeps everything else it holds
w3b = World(bag_party())
w3b.fire("Borin Stonehand", "PLAYER_ENTERING_WORLD", True, False); w3b.run(4)
w3b.slash(LEAD, ""); w3b.run(3.5)
w3b.now += 200; w3b.run(0)
start = len(w3b.sent)
w3b.g("Borin Stonehand").BAGS[0].free = 1; w3b.fire("Borin Stonehand", "BAG_UPDATE_DELAYED"); w3b.run(3)
f3 = [m for s_, m, _ in w3b.sent[start:] if is_kind(m, "F")]
check(len(f3) == 1 and "space" in fps_of(f3[0]) and "addons" not in fps_of(f3[0]) and "equipment" not in fps_of(f3[0])
      and "unspentTalentPoints" not in fps_of(f3[0]),
      "protocol 3: after a loot the F message names only what changed %r" % f3)
check(f3 and len(f3[0]) <= 100, "protocol 3: that F message is short (%d bytes)" % (len(f3[0]) if f3 else 0))
borin3 = w3b.guid("Borin Stonehand")
check(all(w3b.g(LEAD).PR.RowStatus(borin3, it) == "here" for it in ("addons", "equipment", "space", "food")),
      "protocol 3: items an F message doesn't name stay as they were, the changed one arrives")
check(V(open_panel(w3b, LEAD, "Borin Stonehand"), "Bags/Normal bags") == "11 of 36 free (31%)",
      "protocol 3: the panel shows the new bag space")
# The F message lost: the next hello carries every fingerprint and makes it good
w3b.now += 200; w3b.run(0)
start = len(w3b.sent)
w3b.net["loss"] = 1.0
w3b.g("Borin Stonehand").BAGS[0].free = 0; w3b.fire("Borin Stonehand", "BAG_UPDATE_DELAYED"); w3b.run(3)
w3b.net["loss"] = 0
w3b.run(70)
check(V(open_panel(w3b, LEAD, "Borin Stonehand"), "Bags/Normal bags") == "10 of 36 free (28%)" and mismatches(w3b, LEAD) == [],
      "protocol 3: an F message lost: the heartbeat's hello makes it good within a minute")

# W4. The overflow of protocol 2 (a hunter's answer over 255 bytes once short values are secret in an encounter): every
# inline value secret, on a real version string, and the answer still leaves in one message the leader understands
p3c = pet_party()
w3c = World(p3c, version="0.104-alpha")
DAXW = "Dax Ironfoot"
w3c.clients[DAXW].execute("""
    for _, it in ipairs(PR.ITEMS) do if it.inline then it.read = function() return "unknown-secret" end end end
    PR.RefreshOwnRows()""")
try:
    w3c.slash(LEAD, ""); w3c.run(4)
    ok3c = True
except Exception as e:  # the fake client raises on a message over 255 bytes, as the game refuses one
    ok3c = str(e)
ans3c = [m for s_, m, _ in w3c.sent if is_answer(m) and s_ == DAXW]
check(ok3c is True and len(ans3c) == 1 and len(ans3c[0]) <= 255,
      "protocol 3: a hunter with every short value secret answers in one message of at most 255 bytes (%r, %r)"
      % (ok3c, [len(m) for m in ans3c]))
check(ans3c and fps_of(ans3c[0]).get("reagents") == "unknown-secret" and ",r=?s" in ans3c[0],
      "protocol 3: secret travels as ?s: %r" % ans3c[:1])
o = w3c.open(LEAD, DAXW)
check(V(o, "Talents/Unspent talent points").startswith("Unknown"), "protocol 3: the leader shows the secret value as unknown")
check(re.search(r"Dax Ironfoot = [^;]*· secret value", w3c.cache(LEAD)) is not None,
      "protocol 3: and why, in the Cache tab: " + w3c.cache(LEAD))

# W5. Room to grow: with 8 more items (the town and door checks to come), a hunter's longest answer still fits in one
# message; with 30 more, nothing goes over 255 bytes and the leader still hears every fingerprint
def extra_items(w, names, n, inline):
    letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
    for name in names:
        w.clients[name].execute("""
            for i = 1, %d do
                local key = (%r):sub(i, i)
                local item = { name = "extra" .. key, key = key, inline = %s, what = "made up",
                               read = function() return %s end, decode = function(v) return v end }
                table.insert(PR.ITEMS, item); PR.ITEM_BY_NAME[item.name] = item
            end
            PR.RefreshOwnRows()""" % (n, letters, "true" if inline else "false",
                                       '"unknown-secret"' if inline else '"value of " .. key'))


w3d = World(pet_party(), version="0.104-alpha")
w3d.clients[DAXW].execute("""
    for _, it in ipairs(PR.ITEMS) do if it.inline then it.read = function() return "unknown-secret" end end end""")
extra_items(w3d, list(w3d.clients), 8, False)
w3d.slash(LEAD, ""); w3d.run(4)
mine = [m for s_, m, _ in w3d.sent if s_ == DAXW and (is_answer(m) or is_kind(m, "F"))]
check(len(mine) == 1 and is_answer(mine[0]) and len(mine[0]) <= 255,
      "protocol 3: room for 8 more items: the longest answer is still one message (%r)" % [len(m) for m in mine])
w3e = World(pet_party(), version="0.104-alpha")
extra_items(w3e, list(w3e.clients), 30, False)
try:
    w3e.slash(LEAD, ""); w3e.run(5)
    w3e.fire(DAXW, "GROUP_JOINED"); w3e.run(5)
    ok3e = True
except Exception as e:
    ok3e = str(e)
dax3 = w3e.guid(DAXW)
heard = [n for n in ("extra" + c for c in "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123")
         if w3e.g(LEAD).PR.CacheEntry(dax3, n) and w3e.g(LEAD).PR.CacheEntry(dax3, n).heard]
check(ok3e is True and all(len(m) <= 255 for _, m, _ in w3e.sent),
      "protocol 3: with 30 more items no message is over 255 bytes (%r)" % ok3e)
check(len(heard) == 30 and w3e.look(LEAD, DAXW) == "installed",
      "protocol 3: fingerprints that don't fit in one message follow in the next; the leader hears all 30 (%d)" % len(heard))

# W6. An AllSet before protocol 3 (0.104-alpha, protocol 2) in the group, its messages exactly as it sent them: its
# layout has no sender id, so they are ignored without harm (Holger, 5 Dec 2026: no AllSet runs it any more). Its
# player is No AllSet; nothing is asked of them.
w3f = World(addon_party()[:3])
w3f.clients.pop("Cira Moonwhisper")
cira3 = w3f.guid("Cira Moonwhisper")
old_hello = ("H;2;0.104-alpha;%s;addons=k7Qx2m,unspentTalentPoints=0,space=Zm81cQ,equipment=p0Lr4T,food=Hq3vXa,"
             "bagList=bT9wQe,bagContents=Uc2nRk,foodList=y8MdPs,pawn=0,trainer=x,spells=Wv5kJh" % cira3)
w3f.g(LEAD).FIRE("CHAT_MSG_ADDON", "AllSet", old_hello, "PARTY", "Cira Moonwhisper")
w3f.slash(LEAD, ""); w3f.run(1)
qid = wire([m for _, m, _ in w3f.sent if is_query(m)][-1])[1]["checkId"]
w3f.g(LEAD).FIRE("CHAT_MSG_ADDON", "AllSet", "A;%s;2;0.104-alpha;%s;%s" % (qid, cira3, old_hello.split(";", 4)[4]), "PARTY",
                 "Cira Moonwhisper")
w3f.run(3.5)
check(w3f.look(LEAD, "Cira Moonwhisper") == "missing" and w3f.g(LEAD).PR.Get(cira3, "allset.protocol") is None,
      "before protocol 3: its messages are ignored, its player No AllSet")
check(not any(is_kind(m, "K") and cira3[-8:] in m for _, m, _ in w3f.sent), "before protocol 3: nothing is asked of it")
check(w3f.look(LEAD, "Borin Stonehand") == "installed", "before protocol 3: the others are checked as usual")

# ---------------------------------------------------------------------------
# The description in the game's AddOns list (## Notes in AllSet.toc)
# ---------------------------------------------------------------------------
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
toc = dict(re.findall(r"^## ([\w-]+): (.*)$", open(os.path.join(ROOT, "AllSet.toc"), encoding="utf-8").read(), re.M))
notes = toc.get("Notes", "")
check(notes and len(notes) <= 300 and "..." not in notes and "\u2026" not in notes,
      "toc: Notes is there, at most 300 characters, nothing cut short (%d)" % len(notes))
# Rereading the Notes is the "Notes: reread" line of each changelog fragment (release_notes_tests.py) since the
# release writes the version (Holger, 4 Dec 2026); X-Notes-Checked, a version in every pull request, is gone
check("X-Notes-Checked" not in toc,
      "toc: no X-Notes-Checked (a branch from before changelog fragments): end your changes/ file with "
      "\"Notes: reread\" instead")
# The Notes name the Condition rule's minimum (the durability rule in code): it must be the one AllSet ships with
_rules_src = open(os.path.join(ROOT, "Rules.lua"), encoding="utf-8").read()
_min = re.search(r"settings = \{ enabled = true, min = (\d+) \}", _rules_src).group(1)
check(("Condition below %s%%" % _min) in notes,
      "toc: Notes say the durability minimum AllSet ships with (%s%%): %r" % (_min, notes))

# ---------------------------------------------------------------------------
# Messages.lua is the one definition of every message
# ---------------------------------------------------------------------------
gm = wp6.g(RL)
defs = {m["type"]: m for m in (dict(x.items()) for x in gm.PR.MESSAGES.values())}
bad, types = [], set()
for m, ch, sender_guid in ALL_SENT:
    kind = m.split(";", 1)[0]
    d = defs.get(kind)
    nfields = len(list(d["fields"].values())) if d else 0
    ok = d is not None and len(m.encode()) <= 255 and m.count(";") == nfields
    if ok:
        _, fields = gm.PR.Decode(m)
        ok = (gm.PR.Encode(kind, fields) == m                    # decoding and encoding again gives the same bytes
              and ch != "WHISPER"                                 # nothing is whispered (since 0.54-alpha)
              and wire(m)[0] == kind and wire(m)[1]["id"] == sender_guid[-8:]        # sender: its GUID's last 8
              # the tests' own protocol 3, every item by a key the protocol gives it; protocols 1 and 4 and made-up
              # items only from clients a test changed on purpose
              and (wire(m)[1]["protocol"] == PROTOCOL or wire(m)[1]["protocol"] in ("1", "4"))
              and all(k in KEYS.values() or (k[0] == "?" and len(k) == 2) for k in fps_of(m))
              and (wire(m)[1].get("item", "addons") in KEYS.values() or len(wire(m)[1]["item"]) == 2))
    types.add(kind)
    if not ok:
        bad.append(m)
check(len(ALL_SENT) > 1000 and not bad,
      "messages: every one of %d messages sent in these tests matches its definition in Messages.lua %s"
      % (len(ALL_SENT), bad[:3]))
check(types == set(defs.keys()) == set(WIRE_FIELDS), "messages: the tests send every type Messages.lua defines, and those are "
      "protocol 3's Q, H, F, K and I (no A: an answer is a hello with a check id) %s" % sorted(types))
check(all(tuple(f.values())[0] == n for t_, d in defs.items()
          for n, f in zip(WIRE_FIELDS[t_], [dict(x.items()) for x in d["fields"].values()]))
      and all(len(list(d["fields"].values())) == len(WIRE_FIELDS[t_]) for t_, d in defs.items()),
      "messages: Messages.lua's fields are protocol 3's, in its order")
check(gm.PR.Decode("Z;3;whatever") is None, "messages: a type Messages.lua doesn't define is ignored")
proto = open(os.path.join(REPO, "docs", "PROTOCOL.md")).read()
check("Messages.lua" in proto and "Q;<checkId>" not in proto,
      "messages: docs/PROTOCOL.md points to Messages.lua instead of repeating the formats")

# The add-on's own icon (AddOns list and add-on menu) ships in the add-on folder
check(toc.get("IconTexture") == "Interface\\AddOns\\AllSet\\Media\\AllSet", "toc: icon is AllSet's own texture")
tga = open(os.path.join(ROOT, "Media", "AllSet.tga"), "rb").read()
tw, th = tga[12] | tga[13] << 8, tga[14] | tga[15] << 8
check(tga[2] == 2 and tga[16] == 32 and (tw, th) == (64, 64),
      "icon is an uncompressed 32-bit 64x64 TGA (%dx%d, %d-bit, type %d)" % (tw, th, tga[16], tga[2]))
check(len(tga) >= 18 + tga[0] + 64 * 64 * 4, "icon TGA holds all its pixels")

# ---------------------------------------------------------------------------
# The visual tests: every screen drawn in the test client, checked for what a player would see wrong, and written to
# tests/visual/out/screens.json for tests/visual_report.py (the pictures and the golden ones)
# ---------------------------------------------------------------------------
sys.path.insert(0, HERE)
import visual  # noqa: E402
visual.run(globals())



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


sample = [(True, "a"), (False, "b"), (True, "c"), (True, "")]
check(report_lines(sample, False) == ["FAIL b", "2 passed, 1 failed"],
      "output: a quiet run prints only the failed checks and the summary line")
check(report_lines(sample, True) == ["PASS a", "FAIL b", "PASS c", "2 passed, 1 failed"],
      "output: -v prints every check in order, then the summary line")
check(report_lines([(True, "a")], False) == ["1 passed, 0 failed"], "output: a quiet run with no failures prints one line")
check(report_lines([(False, "b", "expected 1, got 2"), (True, "c", None)], True)
      == ["FAIL b", "     expected 1, got 2", "PASS c", "1 passed, 1 failed"],
      "output: a failed check's detail is printed under it, indented; a passed one's never")

# The helpers that say what failed: check_eq prints expected and got (Lua tables as lists and dicts, never an
# address), check_all names the parts that were false. Each one is run here on its own list, so these trial
# failures don't count in the run.
_kept = results[:]
del results[:]
_lt = lua51.LuaRuntime().eval("{ 10, 20, { x = 1 } }")
check_eq(_lt, [10, 20, {"x": 1}], "t1")
check_eq({"a": 1, "b": 2}, {"a": 1, "b": 3, "c": 4}, "t2")
check_eq(5, 6, "t3")
check_all("t4", one=True, two=False, three=1 > 2)
check_all("t5", one=True)
_trial = results[:]
results[:] = _kept
check(_trial[0] == (True, "t1", None), "check_eq: a Lua table equals the list and dict it holds", _trial[0])
check(_trial[1] == (False, "t2", "'b': expected 3, got 2; 'c' missing (expected 4)"),
      "check_eq: two dicts that differ name each key that differs", _trial[1])
check(_trial[2] == (False, "t3", "expected 6, got 5"), "check_eq: two values that differ print both", _trial[2])
check(_trial[3] == (False, "t4", "false: two, three") and _trial[4] == (True, "t5", None),
      "check_all: a failure names the parts that were false, in order", _trial[3:5])
check("Lua table at" not in repr(lua_plain(lua51.LuaRuntime().eval("{ { { 1 } } }"))),
      "lua_plain: nested Lua tables print as lists, never as an address")

# Plain food with buff food (Holger, 5 Dec 2026: "if someone has a lot of buff food with them, plain foods are not
# that important anymore"; his pick A): another player's Plain food bar is coloured by plain and buff food together,
# the buff food a striped tail after the fill, the text still the plain food alone. Without buff food: as before.
wpf = World(details_party())
for n_ in (LEAD, "Borin Stonehand"):
    wpf.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
wpf.run(4)
wpf.slash(LEAD, ""); wpf.run(3.5)
gpf, cpf = wpf.g(LEAD), wpf.clients["Borin Stonehand"]


def plain_food_bar(buff, plain):
    wpf.now += 40; wpf.run(0)
    bag = {2: cpf.table_from([4542, plain])}
    if buff:
        bag[1] = cpf.table_from([3220, buff])
    wpf.g("Borin Stonehand").CONTENTS[0] = cpf.table_from(bag)
    wpf.fire("Borin Stonehand", "BAG_UPDATE_DELAYED"); wpf.run(3)
    gpf.TICK()
    gpf.PR.ShowDetailsPanel(wpf.guid("Borin Stonehand"))
    d = wpf.details(LEAD)
    return d["bars"].get("Consumables/Plain food"), d["tails"].get("Consumables/Plain food"), \
        d["rows"].get("Consumables/Plain food")


GREEN_, YELLOW_, RED_ = (0.50, 0.74, 0.29), (0.90, 0.72, 0.20), (0.80, 0.22, 0.18)
_pf = plain_food_bar(18, 2)
check(_pf == ((2, 20, GREEN_), 18, "2 left"),
      "plain food with buff food: 2 plain food and 18 buff food is green, the buff food its tail, \"2 left\": %r" % (_pf,))
_pf = plain_food_bar(6, 2)
check(_pf == ((2, 20, YELLOW_), 6, "2 left"), "plain food with buff food: 2 and 6 is yellow: %r" % (_pf,))
_pf = plain_food_bar(0, 2)
check(_pf == ((2, 20, RED_), None, "2 left"), "plain food without buff food: 2 is red, no tail, as before: %r" % (_pf,))


# luacheck (settings in .luacheckrc): the same check as the Tests workflow's lint job, run here when luacheck is on the
# PATH, so a change is linted before it is pushed. Without it the lint is skipped with a line saying so (CI still runs it).
def lint_outcome(found, returncode, output):
    """(passed, line) for the lint check: None when luacheck is not installed, a pass or a fail otherwise."""
    if not found:
        return None, "lint: luacheck is not installed here, so the lint check is skipped (the Tests workflow runs it)"
    if returncode == 0:
        return True, "lint: luacheck passed"
    return False, "lint: luacheck found problems:\n" + output.strip()


check(lint_outcome(False, 0, "")[0] is None, "lint: without luacheck the check is skipped, not failed")
check(lint_outcome(True, 0, "")[0] is True, "lint: luacheck exit 0 passes")
check(lint_outcome(True, 1, "x.lua:1:1: (W111)")[0] is False, "lint: luacheck exit 1 fails")
check("W111" in lint_outcome(True, 1, "x.lua:1:1: (W111)")[1], "lint: a failure prints luacheck's own lines")

import shutil  # noqa: E402
import subprocess  # noqa: E402
_luacheck = shutil.which("luacheck")
if _luacheck:
    _lint = subprocess.run([_luacheck, ".", "--codes"], cwd=REPO, capture_output=True, text=True)
    _lint_ok, _lint_line = lint_outcome(True, _lint.returncode, _lint.stdout + _lint.stderr)
    check(_lint_ok, _lint_line)
else:
    print(lint_outcome(False, 0, "")[1])

fails = [r[1] for r in results if not r[0] and r[1]]
print("\n".join(report_lines(results, VERBOSE)))
sys.exit(1 if fails else 0)
