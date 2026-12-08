"""Required add-ons and the AddOns list: rows, states, long names, changes without a re-check

Run alone: python tests/run_tests.py addons   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403


def held(w, viewer, member):
    """The member's add-ons row as the viewer holds it: "2 of 3; AllSet L; BugSack O" (loaded of all, then each add-on
    in the player's game's order with its letter), or the row's status when none is held ("none", "older")"""
    row, status = w.row(viewer, member, "addons")
    if not row:
        return status
    return "; ".join(["%d of %d" % (row.loaded, len(row.list))] + ["%s %s" % (a.folder, a.letter) for a in row.list.values()])


# 20. Required add-ons: the leader picks them; every player's row says what they have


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

w20.check(LEAD)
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
check(held(w20, LEAD, "Cira Moonwhisper") == "2 of 3; AllSet L; BugSack O; BugGrabber L",
      "AddOns: the count, then every add-on in the game's order, plain state, no required ones added: " + held(w20, LEAD, "Cira Moonwhisper"))
o = w20.open(LEAD, "Borin Stonehand")
check(held(w20, LEAD, "Borin Stonehand") == "4 of 4; AllSet L; BugSack L; BugGrabber L; "
      "Details L", "all loaded: the count and every add-on: " + held(w20, LEAD, "Borin Stonehand"))
o = w20.open(LEAD, "Arin Lightbringer")
check(w20.g(LEAD).PR.CacheEntry(w20.guid(LEAD), "addons").source == "local", "the leader's own row is read locally")
o = w20.open(LEAD, "Dax Ironfoot")
check(held(w20, LEAD, "Dax Ironfoot") == "none", "no AllSet: no add-ons row")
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
w20.check(LEAD)
check(w20.prints(LEAD)[-1] == "|cffffcc00AllSet|r: 3 of 5 have AllSet and the required add-ons. Not installed: Dax Ironfoot. "
      "Offline: Eli Dawnshade. " + LINK, "summary when everyone with AllSet is set up: " + w20.prints(LEAD)[-1])
n_before = len(w20.sent)
w20.check(LEAD)
check(kinds_of(w20.sent[n_before:]) == {"Q": 1, "A": 2}, "rows the leader holds aren't sent again: %r" % kinds_of(w20.sent[n_before:]))

# 22. A player on an older AllSet can't send rows: unknown, and not ready when add-ons are required
w22 = World(addon_party()[:3])
w22.clients["Borin Stonehand"].execute("PR.PROTOCOL = 1")
w22.check(LEAD)
# red means not ready (7 Dec 2026): his AddOns are red ("Unknown, older AllSet"), so he is not ready, list or not
check(w22.look(LEAD, "Borin Stonehand") == "notready", "older AllSet, no required list: AddOns red, so not ready")
o = w22.open(LEAD, "Borin Stonehand")
check(held(w22, LEAD, "Borin Stonehand") == "older", "older AllSet: " + held(w22, LEAD, "Borin Stonehand"))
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
w23.check(LEAD)
o = w23.open(LEAD, "Borin Stonehand")
check(held(w23, LEAD, "Borin Stonehand") == "2 of 6; AllSet L; Aa L; Bb V; "
      "Cc D; Dd B; Ee E",
      "labels in the game's words; load-on-demand counts as loaded: " + held(w23, LEAD, "Borin Stonehand"))
w23.post(LEAD)
check(w23.chat[-1][1] == "AllSet: Borin Stonehand: update Bb, install the add-ons Cc needs, "
      "turn on the add-ons Dd needs in the AddOns menu, reinstall Ee, install Ff.", "post: " + w23.chat[-1][1])

# An older client: no C_AddOns.GetAddOnEnableState, the global one takes the character first (review finding 16,
# 5 Dec 2026: it was given the add-on first); the state is read by the game's index, not looked up again by name
cb23 = w23.clients["Borin Stonehand"]
old23 = cb23.eval("""(function()
    local calls = {}
    local keep = C_AddOns.GetAddOnEnableState
    C_AddOns.GetAddOnEnableState = nil
    GetAddOnEnableState = function(character, addon)
        calls[#calls + 1] = tostring(character) .. "|" .. tostring(addon)
        return keep(addon)
    end
    local states = {}
    for i = 1, C_AddOns.GetNumAddOns() do states[#states + 1] = C_AddOns.GetAddOnInfo(i) .. ":" .. PR.AddOnState(i) end
    C_AddOns.GetAddOnEnableState, GetAddOnEnableState = keep, nil
    return table.concat(states, ","), calls[1] end)()""")
check(re.fullmatch(r"Borin Stonehand\|\d+", old23[1] or "") is not None,
      "older client: the global GetAddOnEnableState gets the character, then the add-on's index: %r" % (old23,))
check(old23[0].split(",")[1:] == ["Aa:L", "Bb:V", "Cc:D", "Dd:B", "Ee:E"],
      "older client: the same states as with C_AddOns: %r" % old23[0])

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
w24.check(L24)
rows24 = [m for s, m, ch in w24.sent if is_kind(m, "I")]
check(len(rows24) >= 78 and all(len(m) <= 255 for m in rows24), "rows split into parts of at most 255 bytes (%d)" % len(rows24))
check(len([1 for s, m, ch in w24.sent if is_kind(m, "K", "addons") and s == L24]) <= 2,
      "39 rows asked for in at most 2 messages")
nr = w24.last(L24)["notready"]
check(nr == ["Raider %02d Longlastname" % i for i in range(3, 40, 3)], "raid: every third player not ready (%d)" % len(nr))
o = w24.open(L24, "Raider 03 Longlastname")
check(held(w24, L24, "Raider 03 Longlastname").count(" O") == 5 and names[0] + " O" in held(w24, L24, "Raider 03 Longlastname"),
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
check(held(w20, LEAD, "Cira Moonwhisper") == "3 of 4; AllSet L; BugSack O; BugGrabber L; "
      "Details L", "plain state: " + held(w20, LEAD, "Cira Moonwhisper"))
w20.set_required(LEAD, [])
w20.check(LEAD)
check(w20.prints(LEAD)[-1].startswith("|cffffcc00AllSet|r: 3 of 5 have AllSet. Not installed"), "empty list: version 1 line")

# 26. Not ready, then offline
w26 = World(addon_party()[:3])
w26.require(LEAD, "BugSack"); w26.check(LEAD)
w26.members[2]["online"] = False
del w26.clients["Cira Moonwhisper"]
w26.sync_roster(frames=False)
w26.fire(LEAD, "UNIT_CONNECTION", "party2", False)
w26.run(60)
o = w26.open(LEAD, "Cira Moonwhisper")
check(held(w26, LEAD, "Cira Moonwhisper") == "2 of 3; AllSet L; BugSack O; BugGrabber L",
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
w27.check(LEAD)
bad = "I;3;%s;a;zzzzzz;1/1;Fake:L" % w27.guid("Borin Stonehand")[-8:]
w27.g(LEAD).FIRE("CHAT_MSG_ADDON", "AllSet", bad, "WHISPER", "Someone")
o = w27.open(LEAD, "Borin Stonehand")
check(held(w27, LEAD, "Borin Stonehand") == "4 of 4; AllSet L; BugSack L; BugGrabber L; "
      "Details L", "a row whose fingerprint doesn't match is ignored: " + held(w27, LEAD, "Borin Stonehand"))

# 29. An add-on loads after login (load on demand): the row changes without a reload
w29 = World(addon_party()[:3])
w29.require(LEAD, "BugSack"); w29.check(LEAD)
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
# The System category's AddOns row (Holger, 7 Dec 2026; Required and Others, two rows, from 4 Dec 2026): a bar of the
# required add-ons loaded out of all of them (AllSet and the leader's list); its tooltip lists them, then every other
# main add-on under "Other AddOns"
OTHERS_AT = 3       # the tooltip's lines: the title, AllSet, an empty line, "Other AddOns" (none required here)
check(da_["rows"]["System/AddOns"] == "1 / 1" and "AddOns/Others" not in da_["rows"] and "System/Others" not in da_["rows"],
      "addons: one AddOns row, no Others row: %r" % da_["rows"].get("System/AddOns"))
t_ = wa_.hover(LEAD, "System/AddOns", 0)
check(t_ is not None and t_[0][:OTHERS_AT + 1] == ["Required AddOns", "AllSet  1", " ", "Other AddOns"]
      and t_[0][OTHERS_AT + 1:] == ["Bagnon  10.2.4", "CircleA  Unknown", "<DBM> Deadly Boss Mods  10.2.21",
                                    "Questie  9.5.1", "WeakAuras  Unknown", "Auctionator  Disabled", "Leatrix Plus  Out of date"],
      "addons: hovering AddOns: the required ones, then under Other AddOns each other main add-on once (modules and "
      "libraries not) by its full title with its version, loaded ones first, the others with their state, Unknown "
      "without a version: %r" % (t_ and t_[0],))
check(t_[1][OTHERS_AT] == (1, 0.82, 0) and t_[1][OTHERS_AT + 1] == (1, 1, 1) and t_[1][OTHERS_AT + 2] == (0.5, 0.5, 0.5)
      and t_[1][-1] == (0.5, 0.5, 0.5),
      "addons: Other AddOns in gold, the versions white, Unknown and the add-ons not loaded grey: %r" % (t_[1],))
start = len(wa_.sent)
wa_.hover(LEAD, "System/AddOns", 0); wa_.run(3)
check(not [m for m in kinds_sent(wa_, start) if is_kind(m, "K")],
      "addons: hovering the row asks for nothing: the versions are already here %r" % kinds_sent(wa_, start))
# a player without AllSet
wa_.open(LEAD, "Dax Ironfoot")
d_ = wa_.details(LEAD)
check(d_["rows"]["System/AddOns"] == "Unknown" and "System/AddOns" not in d_["bars"]
      and wa_.hover(LEAD, "System/AddOns", 0) is None,
      "addons: a player without AllSet: the key in its place, Unknown, no bar, no tooltip")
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
GREEN_BAR, RED_BAR = (0.38, 0.56, 0.22), (0.6, 0.17, 0.14)
wr_.open(LEAD, "Borin Stonehand")
d_ = wr_.details(LEAD)
check(d_["rows"]["System/AddOns"] == "2 / 3" and d_["bars"]["System/AddOns"] == (2, 3, RED_BAR),
      "required: 2 of 3 loaded, a red bar two thirds full: %r %r"
      % (d_["rows"].get("System/AddOns"), d_["bars"].get("System/AddOns")))
t_ = wr_.hover(LEAD, "System/AddOns", 0)
check(t_ is not None and t_[0] == ["Required AddOns", "AllSet  %s" % gr_.PR.Get(wr_.guid("Borin Stonehand"), "allset.version"),
                                   "Pawn  2.9.6", "Questie  Disabled", " ", "Other AddOns", "Bagnon  Unknown"]
      and t_[1][1] == (0.25, 0.9, 0.25) and t_[1][2] == (0.25, 0.9, 0.25) and t_[1][3] == (1, 0.6, 0.2),
      "required in the tooltip: AllSet first, versions green, the state orange; then Bagnon, the one other, alone: %r"
      % (t_ and (t_[0], t_[1]),))
wr_.open(LEAD, "Arin Lightbringer")
d_ = wr_.details(LEAD)
check(d_["rows"]["System/AddOns"] == "1 / 3" and d_["bars"]["System/AddOns"] == (1, 3, RED_BAR),
      "required and missing: 1 / 3: %r" % (d_["rows"],))
t_ = wr_.hover(LEAD, "System/AddOns", 0)
check(t_ is not None and t_[0][2:4] == ["Pawn  Missing", "Questie  Missing"] and t_[1][3] == (1, 0.6, 0.2)
      and t_[0][-2:] == ["Other AddOns", "None"],
      "required and missing in the tooltip, orange; no others: None: %r" % (t_ and (t_[0], t_[1]),))
wr_.set_required(LEAD, ["Questie"]); wr_.run(1)
d_ = wr_.details(LEAD)
check(d_["rows"]["System/AddOns"] == "1 / 2", "the bar follows the leader's list at once: %r" % (d_["rows"],))
wr_.open(LEAD, "Cira Moonwhisper")
d_ = wr_.details(LEAD)
t_ = wr_.hover(LEAD, "System/AddOns", 0)
check(d_["rows"]["System/AddOns"] == "2 / 2" and d_["bars"]["System/AddOns"] == (2, 2, GREEN_BAR)
      and t_ is not None and t_[0][-1] == "Pawn  Unknown",
      "all required loaded: a full green bar; an add-on no longer required is listed with the others: %r" % (t_ and t_[0],))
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
t_ = wc_.hover(LEAD, "System/AddOns", 0)
check(t_ is not None and t_[0][1:4] == ["AllSet  %s" % gc_.PR.Get(wc_.guid("Borin Stonehand"), "allset.version"),
                                        "Pawn  Unknown", "Questie  v12.17.1"],
      "addons: the AddOns tooltip's required ones, the version from Questie's title too: %r" % (t_ and t_[0],))
check(t_ is not None and t_[0][4:] == [" ", "Other AddOns", "Auctionator  11.0.4", "Details! Damage Meter  Unknown",
                                       "Forever Buffed  Unknown", "ForeverMail  Unknown", "MacroManager  1.3.2",
                                       "Pawnshop  Unknown", "PRR: Professions Recipes Reagents  Unknown"],
      "addons: the screenshot's add-ons under Other AddOns, each once by its full title with its version, Pawn and "
      "Questie required, not among the others: %r" % (t_ and t_[0],))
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
