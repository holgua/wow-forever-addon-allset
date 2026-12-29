"""Bags, equipment, item levels, class reagents and readiness from Condition

Run alone: python tests/run_tests.py bags_equipment   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403


def logged_in(w, *names):
    """The members named (every member when none is) log in, and the world goes on for 4 seconds"""
    for n_ in names or w.clients:
        w.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
    w.run(4)
    return w


def borin_without(w, item):
    """Borin runs an AllSet from before this item"""
    w.clients["Borin Stonehand"].execute("for i = #PR.ITEMS, 1, -1 do if PR.ITEMS[i].name == '%s' then "
                                         "table.remove(PR.ITEMS, i) end end; PR.IndexItems()" % item)


# What the leader holds about a player, read from the decoded rows (the Details tab draws bags as bars and the
# equipment as a paper doll; these read the values under them)
def bags(w, viewer, member):
    """The space row held: "12/36; Soul Bag 10/36" (normal bags free/all, then each special bag type), else its status"""
    row, status = w.row(viewer, member, "space")
    if not row:
        return status
    if not row.known:
        return "unknown"
    return "; ".join(["%d/%d" % (row.free, row.total)] + ["%s %d/%d" % (t.name, t.free, t.total) for t in row.types.values()])


def held_slot(w, viewer, member, slot_):
    """One slot of the gear held (PR.Gear): "Gear 1 · iLvl 24 · about 85%" (another player's durability in its 5% step's
    words), "· 52 of 60" (your own, exact), "· Durability unknown", nothing for an item without durability; "Not equipped";
    the equipment row's status without one"""
    g = w.g(viewer)
    guid = w.guid(member)
    g.NOW = w.now
    g.PR.RefreshMember(guid)            # the game's view of the items (their names) read fresh, as the panel does
    gear = g.PR.Gear(guid)
    if gear is None:
        return g.PR.RowStatus(guid, "equipment")
    if not gear.known:
        return "unknown"
    s = gear.slots[slot_]
    if not s:
        return "Not equipped"
    items = g.PR.Get(guid, "game.items")
    it = items and s.itemID and items[s.itemID]
    text = "%s · %s" % (it.name if it else ("Item ID %s" % s.itemID if s.itemID else "Unknown item"),
                        "iLvl %s" % s.itemLevel if s.itemLevel else "iLvl unknown")
    d = s.durability
    if d is False:
        return text + " · Durability unknown"
    if d is None:
        return text
    return text + " · " + g.PR.DurabilityWords(d)


SLOTS = {"Head": 1, "Neck": 2, "Shoulder": 3, "Shirt": 4, "Chest": 5, "Waist": 6, "Legs": 7, "Feet": 8, "Wrist": 9,
         "Hands": 10, "Finger 1": 11, "Finger 2": 12, "Trinket 1": 13, "Trinket 2": 14, "Back": 15, "Main Hand": 16,
         "Off Hand": 17, "Ranged": 18, "Tabard": 19}


def gear(w, viewer, member):
    """Every slot of the gear held, in slot order: "Head = Gear 1 · iLvl 24 · about 85%; Neck = Not equipped; ..." """
    return "; ".join("%s = %s" % (n, held_slot(w, viewer, member, i)) for n, i in SLOTS.items())


def reagent_count(w, viewer, member):
    """The reagents row held, as a count: "5", "No spell uses it yet", "Unknown, newer AllSet", "Unknown, the game didn't
    say", or the row's status"""
    row, status = w.row(viewer, member, "reagents")
    if not row:
        return status
    if not row.known:
        return "Unknown, the game didn't say"
    if row.newer:
        return "Unknown, newer AllSet"
    if not row.learned:
        return "No spell uses it yet"
    return str(row.count)


def reagent_label(w, viewer, member):
    d = w.g(viewer).PR.REAGENTS[w.g(viewer).PR.Get(w.guid(member), "game.classFile") or ""]
    return d.label if d else None


# 34. Bag space: normal bags together, each special bag type on its own line


w34 = logged_in(World(bag_party()), "Borin Stonehand")
w34.check(LEAD)
borin = w34.guid("Borin Stonehand")
answer = next(m for s_, m, _ in w34.sent if is_answer(m) and s_ == "Borin Stonehand")
check("space" in fps_of(answer), "bag space: its fingerprint travels in the answer: " + answer)
rows = [m for s_, m, _ in w34.sent if is_kind(m, "I", "space") and s_ != LEAD]
check(len(rows) == 2 and all(len(m) <= 255 for m in rows), "bag space: one row in one part per player, asked for: %r" % rows)
o = w34.open(LEAD, "Borin Stonehand")
check(G(o, "Bags") == "Bags: Bags = 24/36 used" and o["bars"]["Bags/Bags"][:2] == (24, 36),
      "details: one Bags bar, the normal bags together, the special ones in its hover: " + G(o, "Bags"))
check(rows[0].endswith(";12/36,1.1:10/36,11.2:18/18,1.11:29/30") or any(m.endswith(";12/36,1.1:10/36,11.2:18/18,1.11:29/30") for m in rows),
      "bag space: added up on the sender, one total per kind of bag: %r" % rows)
o = w34.open(LEAD, "Cira Moonwhisper")
check(G(o, "Bags") == "Bags: Bags = Unknown, the game didn't say", "panel: a client without the container API: %r" % G(o, "Bags"))
o = w34.open(LEAD, "Dax Ironfoot")
check(not o["content"] and o["rows"] == {}, "details: no AllSet: no bags, no value at all: %r" % o["rows"])
o = w34.open(LEAD, LEAD)
check(G(o, "Bags") == "Bags: Bags = 16/30 used", "panel: yourself, no special bags: %r" % G(o, "Bags"))
# An AllSet of 0.29-alpha or older sends per-bag rows under another name: Unknown, older AllSet, nothing asked for
w34b = World(party()[:2])
borin_without(w34b, "space")
w34b.check(LEAD)
check(G(w34b.open(LEAD, "Borin Stonehand"), "Bags") == "Bags: Bags = Unknown, older AllSet"
      and not any(is_kind(m, "K", "space") for _, m, _ in w34b.sent),
      "bag space: an older AllSet shows Unknown, older AllSet")
check(w34b.g(LEAD).PR.ITEM_BY_NAME.space.decode("8/30,?:4/6").types[1].name == "Special bag",
      "bag space: a special bag the game doesn't name")

# The Bags hover (Holger, 20 Dec 2026, special bags A): the normal bags first, then each special bag type under a
# heading of its own, every bag with its places
g34 = w34.g(LEAD)
w34.open(LEAD, "Borin Stonehand")
g34.DEBUG_HOVER("Bags/Bags", 0, True)
w34.run(2)                   # the list of his bags arrives while the pointer is there
g34.HIDE_TIPS()
pl34 = [g34.PR.PlainText(l or "").strip() for l in w34.hover(LEAD, "Bags/Bags")[0]]
heads34 = {h: pl34[pl34.index(h) + 1:pl34.index("", pl34.index(h))] for h in ("Soul Bag", "Quiver", "Reagent Bag") if h in pl34}
check(pl34[:4] == ["Bags  12/36 free", "", "Backpack  2/16 free", "Bag 1  10/20 free"]
      and heads34 == {"Soul Bag": ["Item ID 32000  4/24 free", "Item ID 34000  6/12 free"],
                      "Quiver": ["Item ID 33000  18/18 free"], "Reagent Bag": ["Item ID 35000  29/30 free"]}
      and list(heads34) == [l for l in pl34 if l in heads34],
      "Bags hover: the normal bags first, then each special bag type under its heading, every bag with its places %r" % pl34)
w34.close(LEAD)              # nobody watches Borin in the traffic checks below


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
check([kind_letter(m) for _, m in sent] == ["F", "I"],
      "a loot: one F message and the row right after it, nobody asks (Holger, 6 Dec 2026): %r" % sent)
check(bags(w34, LEAD, "Borin Stonehand").startswith("10/36;"), "held: the new bag space: %r" % bags(w34, LEAD, "Borin Stonehand"))
check(gl34.PR.Get(borin, "check.badgeSince") == since and len(w34.prints(LEAD)) == prints,
      "a bag change writes no chat line")
start = len(w34.sent)
gb34.BAGS[1].free = 9; w34.fire("Borin Stonehand", "BAG_UPDATE_DELAYED"); w34.run(1.5)
# Your own panel doesn't wait for the 30 s: it shows the change 1 s later (Holger, 4 Dec 2026: a gear swap right
# after a loot took up to 30 s to show). The rows held read only the cache.
check(bags(w34, "Borin Stonehand", "Borin Stonehand").startswith("9/36;"),
      "another loot 10 s later: Borin's own client holds it within 2 s: %r" % bags(w34, "Borin Stonehand", "Borin Stonehand"))
w34.run(8.5)
check(not any(is_kind(m, "F") for _, m, _ in w34.sent[start:]), "another loot 10 s later: nothing sent yet")
w34.run(25)
check(len([m for _, m, _ in w34.sent[start:] if is_kind(m, "F")]) == 1, "30 s after the last one: one F message")
check(bags(w34, LEAD, "Borin Stonehand").startswith("9/36;"), "held: the latest bag space")
# A check reads bags fresh, without waiting for the 30 s
gb34.BAGS[1].free = 20
w34.check(LEAD)
check(bags(w34, LEAD, "Borin Stonehand").startswith("20/36;"), "a check reads the bags fresh: %r" % bags(w34, LEAD, "Borin Stonehand"))
# Percentages: never 0% while a slot is free, never 100% while one is taken
pct = w34.g(LEAD).PR.Percent
check((pct(1, 200), pct(199, 200), pct(0, 16), pct(16, 16)) == (1, 99, 0, 100), "percentages are honest at the edges")

# 36. Equipment: every equipped item with its item ID and item level, one row per player, and each slot's durability in
# 5% steps inline (Holger, 6 Dec 2026); Durability and Fit judged on the checker (at least 30% by default)
def durability_party():
    p = party()
    p[1]["durability"] = {1: [52, 60], 5: [18, 100], 10: [35, 35], 16: [80, 105]}
    p[2]["durability"] = {5: [50, 100], 8: [0, 40], 10: [0, 35]}
    return p


w36 = logged_in(World(durability_party()), "Borin Stonehand")
w36.check(LEAD)
borin, cira = w36.guid("Borin Stonehand"), w36.guid("Cira Moonwhisper")
answer = next(m for s_, m, _ in w36.sent if is_answer(m) and s_ == "Borin Stonehand")
check("equipment" in fps_of(answer) and not any(k.startswith("?") for k in fps_of(answer)),
      "equipment: one fingerprint in the answer, none for item levels: " + answer)
# Borin: head 52/60 (87%, step 85: h), chest 18% (20: 4), hands 35/35 (100: k), main hand 80/105 (76%, 75: f); Cira:
# chest 50% (a), feet and hands broken (x), head and main hand without durability (-, the trailing ones left out)
cira_answer = next(m for s_, m, _ in w36.sent if is_answer(m) and s_ == "Cira Moonwhisper")
check(fps_of(answer).get("durability") == "h---4----k-----f" and fps_of(cira_answer).get("durability") == "----a--x-x",
      "durability: inline in the answer, one 5%% step per slot: %r %r" % (fps_of(answer).get("durability"),
                                                                           fps_of(cira_answer).get("durability")))
rows = [m for s_, m, _ in w36.sent if is_kind(m, "I", "equipment") and s_ != LEAD]
check(len(rows) == 2 and all(len(m) <= 255 for m in rows)
      and any(m.endswith(";1:50001:24,5:50005:27,10:50010:20,16:50016:30") for m in rows)
      and any(m.endswith(";1:50001:24,5:50005:27,8:50008:20,10:50010:20,16:50016:30") for m in rows),
      "equipment: one row in one part per player, slot:item ID:item level, no durability: %r" % rows)
check(not any(wire(m)[1].get("item", "").startswith("?") for _, m, _ in w36.sent), "no durability or itemLevels rows")
check(w36.look(LEAD, "Borin Stonehand") == "broken", "Durability 20% (chest at 18%, a 5% step): Borin breaks the durability rule")
check(w36.look(LEAD, "Arin Lightbringer") == "installed", "every item above 30%: green")
o = w36.open(LEAD, "Borin Stonehand")
check(gear(w36, LEAD, "Borin Stonehand") == "Head = Gear 1 · iLvl 24 · about 85%; Neck = Not equipped; "
      "Shoulder = Not equipped; Shirt = Not equipped; Chest = Gear 5 · iLvl 27 · about 20%; Waist = Not equipped; "
      "Legs = Not equipped; Feet = Not equipped; Wrist = Not equipped; Hands = Gear 10 · iLvl 20 · more than 95%; "
      "Finger 1 = Not equipped; Finger 2 = Not equipped; Trinket 1 = Not equipped; Trinket 2 = Not equipped; "
      "Back = Not equipped; Main Hand = Gear 16 · iLvl 30 · about 75%; Off Hand = Not equipped; "
      "Ranged = Not equipped; Tabard = Not equipped",
      "held: every slot, the item's name, item level and another player's durability in 5% steps: "
      + gear(w36, LEAD, "Borin Stonehand"))
own36 = w36.open("Borin Stonehand", "Borin Stonehand")
check(held_slot(w36, "Borin Stonehand", "Borin Stonehand", 1) == "Gear 1 · iLvl 24 · 87%" and held_slot(w36, "Borin Stonehand", "Borin Stonehand", 10) == "Gear 10 · iLvl 20 · 100%",
      "held: your own item's words stay exact, 52 of 60 points: " + gear(w36, "Borin Stonehand", "Borin Stonehand"))
# ... but it is judged by the 5% step the group gets, so both screens say the same (the Tome, "How values are measured")
def judged_as(viewer):
    ev = w36.clients[viewer].eval
    at = "PR.Gear(%r).slots" % w36.guid("Borin Stonehand")
    return [ev("(function() local d = %s[%d].durability return d[1] .. '/' .. d[2] .. (d.about or '') end)()" % (at, s))
            for s in (1, 5, 10, 16)]
check(judged_as("Borin Stonehand") == judged_as(LEAD) == ["85/100about", "20/100about", "100/100more", "75/100about"],
      "held: your own durability is judged by the same 5%% steps as on the leader's screen: %r %r"
      % (judged_as("Borin Stonehand"), judged_as(LEAD)))
w36.close("Borin Stonehand")
o = w36.open(LEAD, "Cira Moonwhisper")
check(held_slot(w36, LEAD, "Cira Moonwhisper", 8) == "Gear 8 · iLvl 20 · 0%" and held_slot(w36, LEAD, "Cira Moonwhisper", 1) == "Gear 1 · iLvl 24",
      "held: a broken item at 0; an item without durability shows no durability: " + gear(w36, LEAD, "Cira Moonwhisper"))
check(V(o, "Equipment/Durability") == "Broken" and w36.details(LEAD)["bars"]["Equipment/Durability"][0] == 0,
      "Durability: a broken item says Broken, the bar empty: %r" % (w36.details(LEAD)["bars"].get("Equipment/Durability"),))
o = w36.open(LEAD, "Dax Ironfoot")
check(gear(w36, LEAD, "Dax Ironfoot").startswith("Head = none;"), "no AllSet: no equipment row")
# Readiness follows Durability (Holger, 9 Dec 2026: Condition split in two), the most worn item's as the Details tab
# shows it: Borin's chest at 18% (the 20% step), Cira's broken feet and hands, both red; their Fit (the empty slots
# they could fill) is orange, no reason
v36 = [w36.g(LEAD).PR.Violation(w36.guid(n), "durability") for n in ("Borin Stonehand", "Cira Moonwhisper")]
check(w36.last(LEAD)["broken"] == ["Borin Stonehand", "Cira Moonwhisper"]
      and [(v.durability, v.min) for v in v36] == [(20, 30), (0, 30)]
      and [w36.g(LEAD).PR.Violation(w36.guid(n), "fit") for n in ("Borin Stonehand", "Cira Moonwhisper")] == [None, None],
      "rules: Borin at Durability 20%, Cira's broken items at 0% (min. 30%); Fit no reason")
items = w36.g(LEAD).PR.Get(borin, "game.items")
names = {k: v.name for k, v in items.items()}
check(names == {50001: "Gear 1", 50005: "Gear 5", 50010: "Gear 10", 50016: "Gear 16"},
      "cache: the item names, as the checker's game knows them, a local value: %r" % names)
check(all(v.quality is not None and v.requiredLevel is not None and v.icon is not None for v in items.values()),
      "cache: each item's name, quality, required level and icon in one entry of game.items")
writes = w36.g(LEAD).PR.cacheWrites["game.items"].n
play(w36, LEAD, 5)
check(w36.g(LEAD).PR.cacheWrites["game.items"].n == writes, "the open panel doesn't write unchanged item names")
w36.close(LEAD)              # nobody watches Borin in the traffic checks below

# The leader's minimum: on, off, a percentage (saved only when it isn't 30)
w36.rule(LEAD, "durability", True, 15)
check(w36.look(LEAD, "Borin Stonehand") in ("installed", None) and saved(w36.g(LEAD), "durabilityMin") == 15,
      "minimum 15%: Durability 20% passes, saved")
w36.rule(LEAD, "durability", False)
check(w36.look(LEAD, "Cira Moonwhisper") != "broken"
      and held_slot(w36, LEAD, "Cira Moonwhisper", 8) == "Gear 8 · iLvl 20 · 0%",
      "rule off: broken items are shown, not judged")
w36.rule(LEAD, "durability", True, 30)
check(saved(w36.g(LEAD), "durabilityMin") is None and w36.g(LEAD).PR.RuleEnabled("durability")
      and w36.look(LEAD, "Borin Stonehand") == "broken", "durability 30: on, the default, nothing saved")

# A death: durability drops. One F message with the new steps, nothing to ask for, at once (a quick item); no chat line
gb36, gl36 = w36.g("Borin Stonehand"), w36.g(LEAD)
w36.now += 200; w36.run(0)
prints = len(w36.prints(LEAD))
start = len(w36.sent)
gb36.DURABILITY[5][1] = 100; gb36.DURABILITY[1][1] = 6
w36.fire("Borin Stonehand", "UPDATE_INVENTORY_DURABILITY"); w36.run(2)
sent = [m for s_, m, _ in news(w36.sent[start:]) if s_ == "Borin Stonehand" or not is_kind(m, "F")]
check([kind_letter(m) for m in sent] == ["F"] and fps_of(sent[0]) == {"durability": "2---k----k-----f"},
      "a death: one F message with the durability steps only, nothing asked or sent after it: %r" % sent)
check(held_slot(w36, LEAD, "Borin Stonehand", 1) == "Gear 1 · iLvl 24 · about 10%"
      and held_slot(w36, LEAD, "Borin Stonehand", 5) == "Gear 5 · iLvl 27 · more than 95%",
      "held: the new durability: " + gear(w36, LEAD, "Borin Stonehand"))
check(len(w36.prints(LEAD)) == prints, "a durability change writes no chat line")
# A point lost within its 5% step (head 6 of 60 to 5 of 60: 10% to 8%, both "about 10%"): nothing to send
start = len(w36.sent)
w36.now += 40; w36.run(0)
gb36.DURABILITY[1][1] = 5
w36.fire("Borin Stonehand", "UPDATE_INVENTORY_DURABILITY"); w36.run(3)
check(not [m for s_, m, _ in news(w36.sent[start:]) if s_ == "Borin Stonehand"],
      "a durability point lost within its 5%% step sends nothing")
# Stale while revalidate (Holger, 4 Dec 2026): another change while the leader looks at Borin's Details tab. Until the
# new row is here, the panel, the cache and the rules keep the row held, never "Checking..."
B36 = w36.guid("Borin Stonehand")
gl36.OPEN_COLUMN(B36)
before36 = w36.details(LEAD)
check(before36["doll"] and "Durability" in str(before36["groups"]), "stale while revalidate: setup, the doll is drawn")
w36.now += 40; w36.run(0)                       # frequent rows are announced at most every 30 s
gb36.EQUIPPED[1] = 26                            # a new helmet: the equipment row changes (durability is inline)
w36.fire("Borin Stonehand", "PLAYER_EQUIPMENT_CHANGED")
for _ in range(40):                              # read again 1 s later, then the F message; stop once it is heard
    w36.run(0.05)
    if gl36.PR.RowStatus(B36, "equipment") == "pending":
        break
e36 = gl36.PR.CacheEntry(B36, "equipment")
check(gl36.PR.RowStatus(B36, "equipment") == "pending" and e36.heard != e36.fp,
      "stale while revalidate: setup, the new fingerprint is heard and the row isn't here yet")
mid36 = w36.details(LEAD)        # (System aside: Borin's framerate and network came in meanwhile, as they should)
check(mid36["groups"][1:] == before36["groups"][1:] and mid36["doll"] == before36["doll"] and mid36["bars"] == before36["bars"]
      and "Checking..." not in str(mid36["rows"]),
      "stale while revalidate: the Details tab keeps the paper doll and bars held while the new row arrives: %r"
      % mid36["groups"])
row36 = gl36.PR.Row(B36, "equipment")
check(row36 is not None and row36.slots[1].itemLevel == 24,
      "stale while revalidate: PR.Row hands out the row held while a newer one is pending")
check(w36.look(LEAD, "Borin Stonehand") == "broken",
      "stale while revalidate: the rules keep their verdict from the row held")
gl36.OPEN_COLUMN(B36)
w36.run(2)
after36 = w36.details(LEAD)
check(gl36.PR.RowStatus(B36, "equipment") == "here" and gl36.PR.Row(B36, "equipment").slots[1].itemLevel == 26
      and held_slot(w36, LEAD, "Borin Stonehand", 1) == "Gear 1 · iLvl 26 · about 10%",
      "stale while revalidate: the new row replaces the one held once it is here")
# The old helmet put on again while the panel shows Borin (Holger, 8 Dec 2026: a tester swapped an item and back, the
# panel kept the item before): the row is back at a fingerprint announced before, and it is taken, not dropped as older
w36.now += 40; w36.run(0)
gb36.EQUIPPED[1] = 24
w36.fire("Borin Stonehand", "PLAYER_EQUIPMENT_CHANGED")
for _ in range(40):
    w36.run(0.5); w36.details(LEAD)
check(gl36.PR.RowStatus(B36, "equipment") == "here" and gl36.PR.Row(B36, "equipment").slots[1].itemLevel == 24
      and held_slot(w36, LEAD, "Borin Stonehand", 1).startswith("Gear 1 · iLvl 24"),
      "the item before put on again: the open panel shows it, not the one taken off: %r"
      % held_slot(w36, LEAD, "Borin Stonehand", 1))
gl36.PR.HidePartyPanel()
import math  # noqa: E402
# One model (Wear.lua): the paper doll's bars and hammers, Durability and its tooltip's items, Fit and its tooltip's
# slots come from the same PR.SlotWear, for every slot of every player in durability_party (the panel open on each)
gl36 = w36.g(LEAD)
for name in ("Arin Lightbringer", "Borin Stonehand", "Cira Moonwhisper", "Dax Ironfoot", "Eli Dawnshade"):
    gid = w36.guid(name)
    gl36.OPEN_COLUMN(gid); w36.run(0.6)
    dd = w36.details(LEAD)
    t = gl36.PR.SlotWear(gid)
    if t is None:
        check(not dd["doll"], "model agrees: %s has no equipment row, no doll" % name)
        continue
    bad = []
    for slot, c in (dd["doll"] or {}).items():
        it = t.slots[slot]
        want = (100 - it.wear) / 100 if it.item and it.wear is not None else 0 if it.fill else None
        got = c["bar"]
        if (want is None) != (got is None) or (want is not None and abs(want - got) > 0.02):
            bad.append((slot, want, got))
        hammer = gl36.PR.Grade("durability", it.dur, 100) if it.item and it.dur is not None else None
        if (hammer in ("warn", "bad")) != bool(c.get("hammer")):
            bad.append((slot, "hammer", it.dur, c.get("hammer")))
    dtip = w36.hover(LEAD, "Equipment/Durability", 0)
    dlines = [l.split("  ", 1) for l in dtip[0][1:] if "  " in l] if dtip else []
    durs = sorted(t.slots[s].dur for s in range(1, 20) if t.slots[s].item and t.slots[s].dur is not None)
    ftip = w36.hover(LEAD, "Equipment/Fit", 0)
    fills = [gl36.PR.SlotName(s) for s in range(1, 20) if not t.slots[s].item and t.slots[s].fill]
    fill_line = " ".join(l.split("  ", 1)[1].strip() for l in ftip[0]
                         if l.startswith("Fill  ") or (l.startswith("   ") and not l.startswith("    "))) if ftip else ""
    check(not bad and dd["rows"].get("Equipment/Fit") == "%d%%" % (100 - math.ceil(t.wear - 1e-9))
          and len(dlines) == len(durs) and dd["rows"].get("Equipment/Durability") in ("Broken", "%d%%" % round(t.lowDur))
          and fill_line.replace(",", "").split() == " ".join(fills).split(),
          "model agrees: %s's doll bars and hammers, Durability and its items, Fit and its slots to fill all from one "
          "model: %r %r %r %r" % (name, bad, dd["rows"].get("Equipment/Fit"), dlines, fill_line))
# Worked out once per change, not per redraw: the panel open on Borin for 5 s (10 redraws) works nothing out again
gl36.OPEN_COLUMN(w36.guid("Borin Stonehand")); w36.run(0.6)
computes36 = gl36.PR.slotWearComputes
play(w36, LEAD, 5)
check(gl36.PR.slotWearComputes == computes36,
      "wear: the open panel redraws twice a second without working wear & tear out again (%r times in 5 s)"
      % (gl36.PR.slotWearComputes - computes36))
gl36.PR.HidePartyPanel()
# Repaired: green again
gb36.DURABILITY[1][1] = 60
w36.fire("Borin Stonehand", "UPDATE_INVENTORY_DURABILITY"); w36.run(31)
check(w36.look(LEAD, "Borin Stonehand") != "broken", "repaired (30 s later at most): Borin is ready again")

# No durability API, no equipment API, nothing equipped, an AllSet without the item
p37 = party()[:4]
p37[1]["no_durability"] = True
p37[2]["no_equipment"] = True
p37[3]["addon"] = True
p37[3]["durability"] = {}
p37[3]["equipped"] = {}
w37 = World(p37)
w37.check(LEAD)
d = w37.open(LEAD, "Borin Stonehand")
check(held_slot(w37, LEAD, "Borin Stonehand", 1) == "Gear 1 · iLvl 24 · Durability unknown" and w37.look(LEAD, "Borin Stonehand") == "installed",
      "no durability API: the items are there, their durability unknown, not judged: " + gear(w37, LEAD, "Borin Stonehand"))
check(held_slot(w37, LEAD, "Cira Moonwhisper", 1) == "unknown",
      "no API for equipped items: Unknown, the game didn't say")
d = w37.open(LEAD, "Dax Ironfoot")
check(all(held_slot(w37, LEAD, "Dax Ironfoot", i) == "Not equipped" for i in SLOTS.values()),
      "nothing equipped: every slot Not equipped: " + gear(w37, LEAD, "Dax Ironfoot"))
cache = w37.sync(LEAD)
check("Borin Stonehand = equipment · durability unknown: Head, Shoulder, Chest, Waist, Legs, Feet, Wrist, Hands, Main Hand" in cache
      and "Cira Moonwhisper = equipment · the game has no API for it" in cache,
      "sync report: unknown durability per slot, and a row the game has no API for: " + cache)
# A secret durability or item ID (restricted content): "?" on the wire, unknown in the panel, not judged
gb37 = w37.g("Arin Lightbringer")
w37.clients["Arin Lightbringer"].execute("""SAVED_DUR, SAVED_ID = GetInventoryItemDurability, GetInventoryItemID
    GetInventoryItemDurability = function() return SECRET, SECRET end
    GetInventoryItemID = function(_, slot) if slot == 5 then return SECRET end return SAVED_ID(_, slot) end""")
gb37.PR.RefreshOwnRows("equipment"); gb37.PR.RefreshOwnRows("durability")
check(gb37.PR.OwnRow("equipment").value == "1:50001:24,3:50003:20,5:?:27,6:50006:20,7:50007:20,8:50008:20,"
      "9:50009:20,10:50010:20,16:50016:30" and gb37.PR.OwnRow("durability").value == "?" * 19,
      "secret durability and item ID: ? on the wire: %s %s" % (gb37.PR.OwnRow("equipment").value,
                                                              gb37.PR.OwnRow("durability").value))
dec = gb37.PR.ITEM_BY_NAME.equipment.decode(gb37.PR.OwnRow("equipment").value)
dur = gb37.PR.ITEM_BY_NAME.durability.decode(gb37.PR.OwnRow("durability").value)
check(dec.known and dec.slots[5].itemID is False and dur.known and dur.slots[1] is False,
      "decoded: unknown item ID and durability are false, nothing to judge")
w37.clients["Arin Lightbringer"].execute("GetInventoryItemDurability, GetInventoryItemID = SAVED_DUR, SAVED_ID")
gb37.PR.RefreshOwnRows("equipment"); gb37.PR.RefreshOwnRows("durability")
dec = gb37.PR.ITEM_BY_NAME.equipment.decode("2:123:5,5:9:20,8:9:?,x,9:1")
check(dec.slots[2].itemID == 123 and dec.slots[8].itemLevel is False and dec.slots[9] is None,
      "decoded: item ID and item level, an unknown one false, a bad entry skipped")
# The durability steps (Holger, 6 Dec 2026): the nearest 5%, 0% only for a broken item, "less than 5%" below 2.5%,
# "more than 95%" from 97.5%
step = gb37.PR.DurabilityStep
check([step(0, 40), step(1, 100), step(2, 100), step(3, 100), step(27, 100), step(28, 100), step(52, 60), step(97, 100),
       step(98, 100), step(35, 35)] == [None, 0, 0, 5, 25, 30, 85, 95, 100, 100],
      "durability step: the nearest 5%%, none for a broken item")
dd = gb37.PR.ITEM_BY_NAME.durability.decode("x0a-k?h")
words = gb37.PR.DurabilityWords
check(words(dd.slots[1]) == "0%" and words(dd.slots[2]) == "less than 5%" and words(dd.slots[3]) == "about 50%"
      and dd.slots[4] is None and words(dd.slots[5]) == "more than 95%" and dd.slots[6] is False
      and words(dd.slots[7]) == "about 85%" and dd.slots[8] is None and dd.known,
      "durability decoded: broken 0%%, the edges in words, - none, ? unknown, slot by slot")
check(not gb37.PR.ITEM_BY_NAME.durability.decode("unknown").known and words(w37.clients["Arin Lightbringer"].eval("{45, 50}")) == "90%",
      "durability: unknown, and your own exact value without about")
check(words(dd.slots[3], True) == "50%" and words(dd.slots[2], True) == "less than 5%",
      "durability: plain (the Durability hover's list of slots): the step without about, the edges still in words")
w38 = World(party()[:3])
borin_without(w38, "equipment")
w38.check(LEAD)
check(w38.look(LEAD, "Borin Stonehand") == "installed", "an AllSet without equipment is not judged on durability")
# Rounding: never 0% while something is left, never 100% while something is missing
pct = w38.g(LEAD).PR.Percent
check((pct(1, 200), pct(199, 200), pct(0, 35), pct(35, 35)) == (1, 99, 0, 100), "percentages are honest at the edges")

# The send queue keeps to the game's allowance and folds new asks into one still waiting
w39 = World(party()[:3])
g39 = w39.g(LEAD)
w39.check(LEAD)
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
w39b = logged_in(World(p39b), "Borin Stonehand")
w39b.check(LEAD)
rows = [m for s_, m, _ in w39b.sent if is_kind(m, "I", "equipment")]
check(any(m.endswith(";1:50001:24,3:50003:22,5:50005:27,16:50016:31,17:50017:19,19:50019:1")
          for m in rows) and all(len(m) <= 255 for m in rows),
      "equipment: one row in one part, every equipped slot only: %r" % rows)
o = w39b.open(LEAD, "Borin Stonehand")
check((held_slot(w39b, LEAD, "Borin Stonehand", 3), held_slot(w39b, LEAD, "Borin Stonehand", 17), held_slot(w39b, LEAD, "Borin Stonehand", 19), held_slot(w39b, LEAD, "Borin Stonehand", 2))
      == ("Gear 3 · iLvl 22", "Gear 17 · iLvl 19", "Gear 19 · iLvl 1", "Not equipped"),
      "held: item and item level, Not equipped for an empty slot: " + gear(w39b, LEAD, "Borin Stonehand"))
o = w39b.open(LEAD, "Cira Moonwhisper")
check(held_slot(w39b, LEAD, "Cira Moonwhisper", 1) == "Gear 1 · iLvl unknown · more than 95%",
      "no item level API: iLvl unknown, the rest as it is: " + gear(w39b, LEAD, "Cira Moonwhisper"))
check(w39b.look(LEAD, "Borin Stonehand") == "installed", "item level is shown, never judged")
own = w39b.open(LEAD, LEAD)
check(held_slot(w39b, LEAD, LEAD, 1) == "Gear 1 · iLvl 24 · 100%" and held_slot(w39b, LEAD, LEAD, 16) == "Gear 16 · iLvl 30 · 76%"
      and w39b.g(LEAD).PR.CacheEntry(w39b.guid(LEAD), "equipment").source == "local",
      "held: your own equipment, exact durability, a local value: %r" % held_slot(w39b, LEAD, LEAD, 1))
# A gear change: one F message and the row right after it; no chat line
gb39 = w39b.g("Borin Stonehand")
w39b.close(LEAD)    # nobody watches Borin
w39b.run(3)         # let the first fingerprints settle
w39b.now += 200; w39b.run(0)
prints = len(w39b.prints(LEAD))
start = len(w39b.sent)
gb39.EQUIPPED[1] = None; gb39.DURABILITY[1] = None; gb39.EQUIPPED[2] = 25; gb39.EQUIPPED[16] = 33
w39b.fire("Borin Stonehand", "PLAYER_EQUIPMENT_CHANGED"); w39b.run(2)
sent = [m for _, m, _ in news(w39b.sent[start:])]
check([kind_letter(m) for m in sent] == ["F", "I"], "new gear: one F message and the row right after it, nobody asks: %r" % sent)
check((held_slot(w39b, LEAD, "Borin Stonehand", 1), held_slot(w39b, LEAD, "Borin Stonehand", 2), held_slot(w39b, LEAD, "Borin Stonehand", 16))
      == ("Not equipped", "Gear 2 · iLvl 25", "Gear 16 · iLvl 33 · about 75%"),
      "held: the new gear: " + gear(w39b, LEAD, "Borin Stonehand"))
check(50001 not in dict(w39b.g(LEAD).PR.Get(w39b.guid("Borin Stonehand"), "game.items").items()),
      "cache: the name of an item taken off is forgotten")
check(len(w39b.prints(LEAD)) == prints, "a gear change writes no chat line")
# An item level the game hasn't loaded yet: iLvl unknown for that slot, the rest as they are. A name the checker's game
# hasn't loaded yet: the item ID until it has
gb39.EQUIPPED[4] = False
w39b.g(LEAD).NAME_LATE = w39b.clients[LEAD].table_from({50004: True})
w39b.fire("Borin Stonehand", "PLAYER_EQUIPMENT_CHANGED"); w39b.run(1.5)
# A second gear swap 2 s after the first: Borin's own panel shows it 1 s later, not after the 30 s between F messages
check(held_slot(w39b, "Borin Stonehand", "Borin Stonehand", 4) == "Gear 4 · iLvl unknown",
      "a second gear swap: your own client holds it within 2 s: " + gear(w39b, "Borin Stonehand", "Borin Stonehand"))
w39b.run(29.5)
check(held_slot(w39b, LEAD, "Borin Stonehand", 4) == "Item ID 50004 · iLvl unknown" and held_slot(w39b, LEAD, "Borin Stonehand", 2) == "Gear 2 · iLvl 25",
      "an item not loaded yet: its ID, iLvl unknown: " + gear(w39b, LEAD, "Borin Stonehand"))
check(50004 in list(w39b.g(LEAD).LOAD_REQUESTS.values()), "the checker's game is asked to load the item")
w39b.g(LEAD).NAME_LATE = w39b.clients[LEAD].table_from({})
check(held_slot(w39b, LEAD, "Borin Stonehand", 4) == "Gear 4 · iLvl unknown", "loaded: the name: " + gear(w39b, LEAD, "Borin Stonehand"))
cache = w39b.sync(LEAD)
check("; Unknown values/Borin Stonehand = equipment · item level unknown: Shirt; " in cache,
      "sync report: an item level not loaded yet is an unknown value: " + cache)

# 40. Class reagents: one count per class (Ammo, Soul Shard, Ankh, Rebirth seeds), inline in the answer, judged on
# the checker. Counted only for the spells a player knows; no row for the other classes.
REINCARNATION, REBIRTH = [20608], [20484, 20739]
SHARD_SPELLS = [6201, 697]          # Create Healthstone, Summon Voidwalker


def full_gear(level):
    """Every slot but shirt and tabard filled with an item of the player's level, armour and weapons in good repair:
    Condition 100%, so a fixture about something else isn't red for its gear (Condition decides, 5 Dec 2026)"""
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


w40 = logged_in(World(reagent_party()))
w40.check(LEAD)
answers = {s_: m for s_, m, _ in w40.sent if is_answer(m)}
check(fps_of(answers["Borin Stonehand"]).get("reagents") == "1_0" and fps_of(answers["Cira Moonwhisper"]).get("reagents") == "1_5"
      and fps_of(answers["Dax Ironfoot"]).get("reagents") == "1_0" and fps_of(answers["Eli Dawnshade"]).get("reagents") == "1_14",
      "reagents: list version and count travel inline in the answer: %r" % sorted(answers.values()))
check(not any(is_kind(m, "K", "reagents") for _, m, _ in w40.sent), "reagents: nobody asks for them")
o = w40.open(LEAD, "Eli Dawnshade")
check((reagent_label(w40, LEAD, "Eli Dawnshade"), reagent_count(w40, LEAD, "Eli Dawnshade")) == ("Soul Shard", "14"), "held: Soul Shard 14: " + reagent_count(w40, LEAD, "Eli Dawnshade"))
o = w40.open(LEAD, "Cira Moonwhisper")
check((reagent_label(w40, LEAD, "Cira Moonwhisper"), reagent_count(w40, LEAD, "Cira Moonwhisper")) == ("Rebirth seeds", "5"),
      "held: only the seeds of the Rebirth ranks learned count (2 Maple, 3 Stranglethorn, not 5 Ashwood): " + reagent_count(w40, LEAD, "Cira Moonwhisper"))
o = w40.open(LEAD, "Borin Stonehand")
check((reagent_label(w40, LEAD, "Borin Stonehand"), reagent_count(w40, LEAD, "Borin Stonehand")) == ("Ankh", "0"), "held: Ankh 0")
check(w40.look(LEAD, "Borin Stonehand") == "broken" and w40.look(LEAD, "Dax Ironfoot") == "broken",
      "rules: no Ankh, no ammo: both break the reagents rule")
# The Details tab says why (6 Dec 2026, Holger: "one person in the group always has the thumbs down, although
# everything seems to be alright"): the reagents rule made the badge thumbs-down while the panel had no reagent row
# (only the debug panel, removed that morning, showed the count). Its own row in Consumables, keyed by the reagent.
RED_B, GREEN_B = (0.6, 0.17, 0.14), (0.38, 0.56, 0.22)
reagent_rows = {}
for who_ in ("Borin Stonehand", "Dax Ironfoot", "Cira Moonwhisper", "Eli Dawnshade", LEAD):
    w40.open(LEAD, who_)
    dp40 = w40.details(LEAD)
    reagent_rows[who_] = {k.split("/", 1)[1]: (v, dp40["bars"].get(k)) for k, v in dp40["rows"].items()
                          if k.split("/", 1)[1] in ("Ankh", "Ammo", "Rebirth seeds", "Soul Shard")}
    if who_ == "Borin Stonehand":
        # the phrase in its score's colour (Holger's pick C, 11 Dec 2026), the reason beside it the red Ankh row
        p40 = w40.g(LEAD).PR
        bg_ = w40.guid(who_)
        hex_ = w40.clients[LEAD].eval("PR.ColorText('', PR.GRADE_TEXT.%s)" % p40.ReadinessGradeFor(p40.Readiness(bg_)))[:10]
        check(dp40["groups"][3].endswith("; Ankh = 0 left") and dp40["phrase"].startswith(hex_),
              "details: a Shaman without an Ankh: the phrase in its score's colour, the reason Ankh 0 left: %r %r"
              % (dp40["groups"][3], dp40["phrase"]))
# a bar like Pet food's (Holger's pick B, 11 Dec 2026, design review finding 4): full and green while any is left,
# empty and red at none; "None" in red text and "5 left" in green text until then
check(reagent_rows == {"Borin Stonehand": {"Ankh": ("0 left", (0, 1, RED_B))},
                       "Dax Ironfoot": {"Ammo": ("0 left", (0, 1, RED_B))},
                       "Cira Moonwhisper": {"Rebirth seeds": ("5 left", (1, 1, GREEN_B))},
                       "Eli Dawnshade": {"Soul Shard": ("14 left", (1, 1, GREEN_B))}, LEAD: {}},
      "details: the class reagent in Consumables, a bar full and green while any is left, empty and red at none, no "
      "row for a Warrior: %r" % reagent_rows)
# The class reagent's hover says which spell it is for, "Reagent for Reincarnation", on the first hover with no other
# hover before it (the spells' names were read only by the Spells to learn hover until 25 Dec 2026), and fills the line
# in when the game has loaded the spell later (PartyPanel.lua, CheckTip)
c40 = w40.clients[LEAD]
c40.execute("SPELL_DB[20608] = { 'Reincarnation', 'Wiedergeburt', nil, 136080 }")
w40.open(LEAD, "Borin Stonehand")
w40.g(LEAD).HIDE_TIPS()
w40.g(LEAD).DEBUG_HOVER("Consumables/Ankh", 0, True)
lines_ = tip_now(w40, LEAD)
check("Reagent for Reincarnation." in lines_,
      "details: the Ankh's first hover names its spell, Reagent for Reincarnation: %r" % lines_)
w40.g(LEAD).HIDE_TIPS()
w40.g(LEAD).PR.Put(w40.guid("Borin Stonehand"), "game.spellNames", None)      # a client that hasn't named it yet
c40.execute("SPELL_UNLOADED[20608] = true")
w40.g(LEAD).DEBUG_HOVER("Consumables/Ankh", 0, True)
lines_ = tip_now(w40, LEAD)
check(not any(l.startswith("Reagent for") for l in lines_),
      "details: the Ankh's hover has no spell line while the game hasn't named the spell: %r" % lines_)
c40.execute("SPELL_UNLOADED[20608] = nil")
w40.fire(LEAD, "SPELL_DATA_LOAD_RESULT", 20608, True); w40.run(1)
lines_ = tip_now(w40, LEAD)
check("Reagent for Reincarnation." in lines_,
      "details: the Ankh's hover still open gets its spell line once the game has loaded the spell: %r" % lines_)
w40.g(LEAD).HIDE_TIPS()
o = w40.open(LEAD, "Dax Ironfoot")
check((reagent_label(w40, LEAD, "Dax Ironfoot"), reagent_count(w40, LEAD, "Dax Ironfoot")) == ("Ammo", "0"), "held: an empty ammo slot is Ammo 0")

o = w40.open(LEAD, LEAD)
check(reagent_label(w40, LEAD, LEAD) is None and w40.row(LEAD, LEAD, "reagents")[0] is None,
      "held: a Warrior has no reagent and no row: %r" % (w40.row(LEAD, LEAD, "reagents"),))
check(",reagents=" not in w40.g(LEAD).PR.OwnFingerprints(), "a Warrior sends no reagent row")
v40 = [w40.g(LEAD).PR.Violation(w40.guid(n), "reagents") for n in ("Borin Stonehand", "Dax Ironfoot")]
check(w40.last(LEAD)["broken"] == ["Borin Stonehand", "Dax Ironfoot"] and [v and v.label for v in v40] == ["Ankh", "Ammo"],
      "rules: Borin carries no Ankh, Dax no Ammo, each named")
check("Players in sync = 5 of 5;" in w40.sync(LEAD), "sync report: a Warrior sends no reagent row and is in sync: "
      + w40.sync(LEAD))

# Buying Ankhs: one F message, no chat line; the leader's overlay follows
gb40 = w40.g("Borin Stonehand")
w40.close(LEAD)     # nobody watches Borin
w40.run(3)          # let the first fingerprints settle
w40.now += 200; w40.run(0)
prints = len(w40.prints(LEAD))
start = len(w40.sent)
gb40.ITEMS[17030] = 5; w40.fire("Borin Stonehand", "BAG_UPDATE_DELAYED"); w40.run(2)
sent = [m for _, m, _ in w40.sent[start:]]
check(len(sent) == 1 and is_kind(sent[0], "F") and fps_of(sent[0]).get("reagents") == "1_5",
      "5 Ankhs bought: one F message, nothing asked: %r" % sent)
check(reagent_count(w40, LEAD, "Borin Stonehand") == "5" and w40.g(LEAD).PR.Look(w40.guid("Borin Stonehand")) == "installed"
      and len(w40.prints(LEAD)) == prints, "held: Ankh 5, ready, and no chat line for a reagent change")

# A new spell brings a reagent into use: a level 28 Shaman learns Reincarnation at 30
p40 = reagent_party()[:2]
p40[1]["spells"] = []
p40[1]["items"] = {17030: 3}
w40b = logged_in(World(p40), "Borin Stonehand")
w40b.check(LEAD)
o = w40b.open(LEAD, "Borin Stonehand")
check(reagent_count(w40b, LEAD, "Borin Stonehand") == "No spell uses it yet" and w40b.g(LEAD).PR.Get(w40b.guid("Borin Stonehand"), "reagents") is not None
      and fps_of([m for s_, m, _ in w40b.sent if is_answer(m) and s_ == "Borin Stonehand"][0]).get("reagents") == "1_-",
      "Reincarnation not learned: \"-\" on the wire, No spell uses it yet")
w40b.details(LEAD)
check(w40b.details(LEAD)["rows"].get("Consumables/Ankh") == "Ankh with Reincarnation"
      and w40b.details(LEAD)["bars"].get("Consumables/Ankh") == (0, 1, (0.353, 0.333, 0.306)),
      "details: before Reincarnation the Ankh row says Ankh with Reincarnation on an empty grey bar (15 Dec 2026, "
      "calm-party-rows; No spell uses it yet until then): %r" % w40b.details(LEAD)["rows"])
w40b.g("Borin Stonehand").SPELLS[20608] = True
w40b.fire("Borin Stonehand", "SPELLS_CHANGED"); w40b.run(2)
check(reagent_count(w40b, LEAD, "Borin Stonehand") == "3", "Reincarnation learned: the Ankh count: " + reagent_count(w40b, LEAD, "Borin Stonehand"))

# The rule switched off, a list this AllSet doesn't know, a game that doesn't say
w40.rule(LEAD, "reagents", False)
check(w40.g(LEAD).PR.Look(w40.guid("Dax Ironfoot")) == "installed" and reagent_count(w40, LEAD, "Dax Ironfoot") == "0",
      "rule off: no ammo breaks nothing, the count stays")
w40.rule(LEAD, "reagents", True)
gl40 = w40.g(LEAD)
dax = w40.guid("Dax Ironfoot")
gl40.PR.OnFingerprints(dax, gl40.PR.DecodeFingerprints("r=2_40"), True)
# (the fingerprints here carry the reagents alone, so his AddOns read as an older AllSet's, red: judged on the reagents)
check((reagent_count(w40, LEAD, "Dax Ironfoot"), gl40.PR.CheckGrade(dax, "reagents"), gl40.PR.Violation(dax, "reagents"))
      == ("Unknown, newer AllSet", None, None),
      "a newer list: Unknown, newer AllSet, not judged: " + reagent_count(w40, LEAD, "Dax Ironfoot"))
p40c = reagent_party()[:5]
p40c[3]["no_ammo_slot"] = True
p40c[4]["no_spellbook"] = True
w40c = World(p40c)
w40c.check(LEAD)
check((reagent_count(w40c, LEAD, "Dax Ironfoot"), reagent_count(w40c, LEAD, "Eli Dawnshade"))
      == ("Unknown, the game didn't say", "Unknown, the game didn't say")
      and w40c.look(LEAD, "Dax Ironfoot") == "installed",
      "no ammo slot or spell book in the game: Unknown, not judged")
w40d = World(reagent_party()[:2])
borin_without(w40d, "reagents")
w40d.check(LEAD)
check(w40d.look(LEAD, "Borin Stonehand") == "installed", "an AllSet without reagents is not judged on them")

# 40b. Readiness follows Durability and Fit (Holger, 9 Dec 2026: Condition split in two): the rules read the same values
# the Details tab shows, nobody's panel open. Borin, level 40, in level 20 gear fully repaired: every item Old, Fit
# red at 15%, the most age takes (Holger's pick A, 8 Dec 2026), red for Fit, Durability green. Cira, level 20 in
# gear of her level, her chest broken: Durability Broken, red; her Fit green.
p40e = party()[:3]
p40e[1].update(full_gear(20)); p40e[1]["level"] = 40
p40e[2].update(full_gear(20)); p40e[2]["durability"][5] = [0, 50]
w40e = World(p40e)
w40e.rule(LEAD, "fit", True)              # off in the scenarios (harness.NEW_RULES), on as AllSet ships it
w40e.check(LEAD)
gl40e = w40e.g(LEAD)
b40e, c40e = w40e.guid("Borin Stonehand"), w40e.guid("Cira Moonwhisper")
v40e = gl40e.PR.Violation(b40e, "fit")
check(w40e.look(LEAD, "Borin Stonehand") == "broken" and v40e is not None and v40e.fit == 15
      and gl40e.PR.Violation(b40e, "durability") is None and gl40e.PR.CheckGrade(b40e, "durability") == "good"
      and gl40e.PR.Get(b40e, "game.items") is not None,
      "fit rule: old gear, fully repaired, is red (15%), Durability green, its item levels looked "
      "up without a panel open")
vc40e = gl40e.PR.Violation(c40e, "durability")
check(w40e.look(LEAD, "Cira Moonwhisper") == "broken" and vc40e is not None and vc40e.durability == 0
      and gl40e.PR.Violation(c40e, "fit") is None and gl40e.PR.CheckGrade(c40e, "fit") == "good",
      "durability rule: one broken item in otherwise good gear: Durability 0, red; Fit green")
check(w40e.last(LEAD)["broken"] == ["Borin Stonehand", "Cira Moonwhisper"], "rules: both named, each for one reason")
# A rule's setting changed after the check: the badges judge again on the rows held, nothing sent (PR.RulesChanged,
# review PR 7, 5 Dec 2026: the setters only save and signal)
sent40e = len(w40e.sent)
gl40e.PR.SetRuleEnabled("fit", False)
check("Borin Stonehand" not in w40e.last(LEAD)["broken"] and len(w40e.sent) == sent40e
      and gl40e.PR.CheckGrade(b40e, "fit") == "bad",
      "fit rule switched off: the last result no longer names Borin, his Fit stays red, nothing sent")
gl40e.PR.SetRuleEnabled("fit", True)
# Fit ignores the durability minimum (its edges are fixed, Holger's pick B, 9 Dec 2026): a minimum of 1% moves
# Durability only, Borin's Fit stays 15% and red, the same work (no new Fit worked out)
w40e.clients[LEAD].execute("_G.W40E = PR.WearTotals(%r)" % b40e)
gl40e.PR.SetDurabilityMin(1)
check("Borin Stonehand" in w40e.last(LEAD)["broken"] and w40e.clients[LEAD].eval("PR.WearTotals(%r) == _G.W40E" % b40e)
      and gl40e.PR.Violation(b40e, "fit").fit == 15 and "Cira Moonwhisper" in w40e.last(LEAD)["broken"]
      and len(w40e.sent) == sent40e,
      "durability minimum 1%: Fit untouched (15%, red, not worked out again), Cira's broken chest still below it")
gl40e.PR.SetDurabilityMin(30)
# The panel and the rules agree: the Details tab's Durability and Fit are the rules'
gl40e.OPEN_COLUMN(c40e); w40e.run(0.6)
check(w40e.details(LEAD)["rows"].get("Equipment/Durability") == "Broken",
      "durability rule: the Details tab says Broken for Cira's chest")
gl40e.OPEN_COLUMN(b40e); w40e.run(0.6)
check(w40e.details(LEAD)["rows"].get("Equipment/Fit") == "15%" and w40e.details(LEAD)["rows"].get("Equipment/Durability")
      == "100%", "fit rule: the Details tab shows the same Fit, 15%, and Durability 100%")
gl40e.PR.HidePartyPanel()

# Anything equipped counts more than nothing (Holger's pick A, 8 Dec 2026: an Old helm and an empty Head slot were both
# 0%): Borin and Cira, both level 40 in gear of their level, Borin's helm from level 20 (Old), Cira's Head slot empty.
# Age alone leaves the helm 15%, the empty slot counts 0%, so Borin's Fit is the higher; both helm and empty slot
# are named as slots to fix. One slot alone leaves Fit green (its value to the player, 22 Dec 2026), and costs a little.
p40f = party()[:3]
for m in p40f[1:]:
    m.update(full_gear(40)); m["level"] = 40
p40f[1]["equipped"][1] = 20
del p40f[2]["equipped"][1]; del p40f[2]["durability"][1]
w40f = World(p40f)
w40f.check(LEAD)
gl40f = w40f.g(LEAD)
b40f, c40f = w40f.guid("Borin Stonehand"), w40f.guid("Cira Moonwhisper")
helm = gl40f.PR.SlotWear(b40f).slots[1]
bt, ct = gl40f.PR.WearTotals(b40f), gl40f.PR.WearTotals(c40f)
todo = lambda guid: [(e.slot, e.verb, e.grade) for e in gl40f.PR.ProblemSlots(guid).values()]
check(helm.wear == 85 and bt.empty == 0 and ct.empty == 1 and 0 < bt.loss and 0 < ct.loss and bt.wear < ct.wear
      and todo(b40f) == [(1, "Replace", "bad")] and todo(c40f) == [(1, "Fill", "bad")]
      and gl40f.PR.CheckGrade(b40f, "fit") == gl40f.PR.CheckGrade(c40f, "fit") == "good",
      "fit: an Old helm keeps 15%%, more than an empty Head slot's 0%%, both slots to fix, Fit green for both: %r"
      % ((helm.wear, bt.empty, ct.empty, bt.wear, ct.wear, bt.loss, ct.loss, todo(b40f), todo(c40f)),))
# A Pawn that finds the bag items named in PAWN_UP (the item each replaces, false when it fills an empty slot) 10% better
PAWN_LUA = """
PawnIsInitialized = true
function PawnGetItemData(link) return { Link = link, ID = tonumber(link:match("item:(%d+)")) } end
function PawnIsItemAnUpgrade(item)
    local u = PAWN_UP[item.ID]
    if u == nil then return nil end
    return { { LocalizedScaleName = "Balance", PercentUpgrade = 0.1, ExistingItemLink = u or nil } }
end
"""
# Relics (Holger, 8 Dec 2026: an Idol of Shifting Tides at 0%% Old made his Druid Not ready): an idol, libram or totem
# ages three times slower, and age alone takes it no further than Worn while no Pawn upgrade for the Ranged slot is in
# the bags; with one there it ages in full. Cira, a level 40 Druid in gear of her level, wears an idol of item level 16
# that requires no level (aged from its item level, 24 levels behind) and has no durability.
RELIC_LUA = PAWN_LUA + """
EQUIP_LOC = { [50018] = "INVTYPE_RELIC" }
PAWN_UP = {}
GEAR_DB = { [60010] = { "INVTYPE_RELIC", 30 } }
"""
p40r = party()[:3]
for m in p40r:
    m.update(full_gear(40)); m["level"] = 40; m["lua"] = RELIC_LUA
p40r[2]["equipped"][18] = 16; del p40r[2]["durability"][18]
p40r[2]["contents"] = {0: {1: [60010, 1]}}         # a better idol, not yet a Pawn upgrade (PAWN_UP has none)
w40r = World(p40r)
w40r.check(LEAD)
gl40r = w40r.g(LEAD)
c40r = w40r.guid("Cira Moonwhisper")
idol = gl40r.PR.SlotWear(c40r).slots[18]
red40r = 100 - gl40r.PR.SPEC.scales.Fit.redBelow
plain = gl40r.PR.AgeLimit(40, idol.quality)
check(idol.relic and idol.held and idol.limit == plain * gl40r.PR.RELIC_LIFE and idol.age == 24
      and gl40r.PR.AgeWear(24, idol.limit) > 35 and idol.wear == idol.a == 35
      and gl40r.PR.Grade("wear", idol.wear) == "warn" and [e for e in gl40r.PR.ProblemSlots(c40r).values()] == [],
      "relic: an idol 24 levels behind at level 40 ages three times slower and stops at half its limit, Worn, Fit 65%%; not red: %r" % ((idol.relic, idol.held, idol.limit, plain, idol.age, idol.wear, idol.a),))
gl40r.OPEN_COLUMN(c40r); w40r.run(0.6)
tip40r = w40r.hover(LEAD, "Equipment/", -18)
check(gl40r.PR.RELIC_TEXT in tip40r[0] and "Fit  65%" in tip40r[0] and "    Age  Worn" in tip40r[0]
      and not any(l.startswith("Durability") for l in tip40r[0]),
      "relic: its tooltip says Fit 65%%, Age Worn, no Durability (an idol has none), and how a relic ages: %r" % (tip40r[0],))
gl40r.PR.HidePartyPanel()
# A better relic in Cira's bags (a Pawn upgrade for the Ranged slot): the floor goes, the idol ages in full and is red
cira = w40r.clients["Cira Moonwhisper"]
cira.execute('PAWN_UP[60010] = "|Hitem:50018|h"; PR.RefreshOwnRows("pawn")')   # Pawn changed its mind
w40r.check(LEAD)                    # the next check's answer carries the inline pawn row
idol = gl40r.PR.SlotWear(c40r).slots[18]
check(not idol.held and idol.wear > red40r and [e.slot for e in gl40r.PR.ProblemSlots(c40r).values()] == [18],
      "relic: with a better one in the bags it ages in full, red: %r" % ((idol.held, idol.wear),))
# PR.WearTotals, the rules', is PR.SlotWear's totals without the slots
gl40e.PR.SlotWear(b40e)              # the slots kept (one player's) are Borin's: Cira's totals are worked out alone
tw40e = gl40e.PR.WearTotals(c40e)
sw40e = gl40e.PR.SlotWear(c40e)
check(tw40e.slots is None and sw40e.slots is not None
      and [tw40e[k] for k in ("wear", "loss", "broken", "kind", "empty", "lowDur", "lowDurSlot")]
      == [sw40e[k] for k in ("wear", "loss", "broken", "kind", "empty", "lowDur", "lowDurSlot")],
      "WearTotals: the same totals as SlotWear, no slot tables (14 KB a player): %r" % ((tw40e.wear, tw40e.loss, tw40e.broken, sw40e.wear, sw40e.loss, sw40e.broken),))
w40e.rule(LEAD, "durability", True, 1)
check(w40e.look(LEAD, "Cira Moonwhisper") == "broken", "durability rule: a minimum of 1%: Cira's 0% is still below it")
w40e.rule(LEAD, "durability", False)
check(w40e.look(LEAD, "Cira Moonwhisper") == "installed" and w40e.look(LEAD, "Borin Stonehand") == "broken",
      "durability rule off: Cira's broken chest is shown, not judged; Borin's Fit still is")
w40e.rule(LEAD, "durability", True, 30)

# 41. Low-level players (Holger, 7 Dec 2026: "any other instances where we have troubles with low level players?").
# Pip, a level 6 Priest in starting gear (chest, feet and a one-handed mace from level 1) with no gloves, belt, bracers
# or cloak yet, was Not ready at Condition (now Fit) 17%: no empty slot counts before level 10 now. Rook, a level 12 Rogue without
# Dual Wield: his empty off hand doesn't count. Wren, a level 12 Warlock with Minor Healthstone and the Voidwalker and
# no Soul Shard, was Not ready: Soul Shards count from level 18, with no row before. Hana, a level 12 Hunter: her pet
# food counted in the readiness phrase with no row to show it. Below level 10: the talents row says why there are none,
# and potions have no grade and leave readiness.
def low_party():
    rook = full_gear(12)
    del rook["durability"][17]
    rook["equipped"].pop(17, None)
    return [dict(name="Arin Lightbringer", cls="PALADIN", addon=True, role="TANK", level=20, spells=[198, 9116],
                 **full_gear(20)),
            dict(name="Pip Ashwick", cls="PRIEST", addon=True, role="HEALER", level=6, spells=[198, 227, 5009],
                 durability={5: [40, 40], 8: [20, 20], 16: [50, 50]}, equipped={5: 1, 8: 1, 16: 1}),
            dict(name="Rook Blackbriar", cls="ROGUE", addon=True, role="DAMAGER", level=12, spells=[1180, 2567], **rook),
            dict(name="Wren Duskmantle", cls="WARLOCK", addon=True, role="DAMAGER", level=12, spells=SHARD_SPELLS,
                 items={6265: 0}, **full_gear(12)),
            dict(name="Hana Swiftwind", cls="HUNTER", addon=True, role="DAMAGER", level=12, pet=(12, ["Meat"]),
                 contents={0: {1: [769, 6], 2: [3220, 4]}}, **full_gear(12))]


w41 = logged_in(World(low_party()))
w41.check(LEAD)
g41 = w41.g(LEAD)
pip41, rook41, wren41, hana41 = (w41.guid(n) for n in ("Pip Ashwick", "Rook Blackbriar", "Wren Duskmantle",
                                                       "Hana Swiftwind"))
looks41 = {n: w41.look(LEAD, n) for n in ("Pip Ashwick", "Rook Blackbriar", "Wren Duskmantle", "Hana Swiftwind")}
check(set(looks41.values()) == {"installed"}, "low level: nobody breaks a rule: %r" % looks41)
pt41, r_empty = g41.PR.WearTotals(pip41), g41.PR.WearTotals(rook41).empty
check(pt41.empty == 0 and pt41.wear < 70,
      "low level: a level 6 player's empty slots don't count, only the 3 items: %r" % ((pt41.wear, pt41.empty),))
check(r_empty == 0 and g41.PR.FillableSlot(rook41, 17) is False
      and list(g41.PR.UnusableSlot(rook41, 17).values()) == ["Dual Wield"],
      "low level: a Rogue without Dual Wield: his empty off hand doesn't count, Dual Wield is what he lacks: %r"
      % (r_empty,))
check(g41.PR.Violation(wren41, "reagents") is None and g41.PR.ReagentBelowLevel(wren41, g41.PR.REAGENTS.WARLOCK),
      "low level: a level 12 Warlock without Soul Shards breaks no rule")


# A Pawn upgrade for an off hand the player can't use yet (Holger, 8 Dec 2026: a level 8 Rogue's empty Off Hand was red and
# had Pawn's arrow, Dual Wield comes at 10): neither counts, at level 8 and at 12 without Dual Wield; with Dual Wield (1180
# is Daggers, 674 Dual Wield) at level 12 both do.
OFFHAND_LUA = PAWN_LUA + """
EQUIP_LOC = { [60020] = "INVTYPE_WEAPONOFFHAND" }
PAWN_UP = { [60020] = false }
GEAR_DB = { [60020] = { "INVTYPE_WEAPONOFFHAND", 5 } }
"""


def rogue41(level, spells):
    r = full_gear(level)
    del r["durability"][17]
    r["equipped"].pop(17, None)
    return dict(name="Rook Blackbriar", cls="ROGUE", addon=True, role="DAMAGER", level=level, spells=spells,
                contents={0: {1: [60020, 1]}}, lua=OFFHAND_LUA, **r)


for lvl41, spells41, counts41 in ((8, [1180], False), (12, [1180], False), (12, [1180, 674], True)):
    wo = World([dict(party()[0])] + [rogue41(lvl41, spells41)])
    wo.check(LEAD)
    go, ro = wo.g(LEAD), wo.guid("Rook Blackbriar")
    up41 = go.PR.Row(ro, "pawn")
    check(up41 and up41.known and up41.slots[17], "off hand upgrade: Pawn offers one for the off hand, level %d" % lvl41)
    check(go.PR.FillableSlot(ro, 17) is counts41 and bool(go.PR.UpgradeSlots(ro)[17]) is counts41
          and go.PR.WearTotals(ro).empty == (1 if counts41 else 0),
          "off hand upgrade: level %d, skills %r: the empty off hand and Pawn's arrow count: %s, got %r"
          % (lvl41, spells41, counts41, (go.PR.FillableSlot(ro, 17), go.PR.UpgradeSlots(ro)[17])))
    check(([e.slot for e in go.PR.ProblemSlots(ro).values()] == [17]) is counts41,
          "off hand upgrade: level %d, skills %r: the off hand is a slot to fix only when it counts: %s"
          % (lvl41, spells41, counts41))


def consumables41(who):
    w41.open(LEAD, who)
    d = w41.details(LEAD)
    return d, {k.split("/", 1)[1]: v for k, v in d["rows"].items() if k.startswith("Consumables/")}


d41, c41 = consumables41("Wren Duskmantle")
check(c41.get("Others") == "Soul Shards from level 18" and "Soul Shard" not in c41
      and "Consumables/Others" not in d41["bars"],
      "details: a Warlock below 18: Soul Shards from level 18, words, no bar (15 Dec 2026, calm-party-rows; no row until "
      "then): %r" % c41)
fails41 = [f.key for f in (g41.PR.ReadinessFails(wren41) or {}).values()]
check("reagents" not in fails41, "readiness: no Soul Shard check below 18: %r" % fails41)
d41, c41 = consumables41("Hana Swiftwind")
check(c41.get("Pet food") == "10 left" and "Consumables/Pet food" in d41["bars"],
      "details: a Hunter's Pet food row, a bar of what the pet still likes (both meats): %r" % c41)
d41, c41 = consumables41("Pip Ashwick")
NEUTRAL41 = (0.353, 0.333, 0.306)  # no grade: warm grey (15 Dec 2026; light gun metal, the Others bar's colour, before)
check(d41["rows"].get("Talents/Unspent talent points") == "None before level 10",
      "details: below level 10 the talents row says there are none yet: %r" % d41["rows"].get("Talents/Unspent talent points"))
check(d41["bars"]["Consumables/Healing potions"][2] == NEUTRAL41 and d41["bars"]["Consumables/Mana potions"][2] == NEUTRAL41,
      "details: below level 10 the potion bars have no grade: %r" % (d41["bars"]["Consumables/Healing potions"][2],))
fails41 = [f.key for f in (g41.PR.ReadinessFails(pip41) or {}).values()]
check("healthPotions" not in fails41 and "manaPotions" not in fails41 and "talents" not in fails41,
      "readiness: below level 10 no potions or talents check: %r" % fails41)
# At their levels everything counts again: Wren at 18 is Not ready with a red None, Pip at 10 has empty slots that
# count and graded potions, Hana without her pet says so
for m in w41.members:
    if m["name"] == "Wren Duskmantle":
        m["level"] = 18
    if m["name"] == "Pip Ashwick":
        m["level"] = 10
w41.sync_roster(frames=False)
w41.run(2)
d41, c41 = consumables41("Wren Duskmantle")
check(w41.look(LEAD, "Wren Duskmantle") == "broken" and c41.get("Soul Shard") == "0 left",
      "low level: a Warlock at 18 without Soul Shards breaks the reagents rule, his row 0 left: %r" % c41.get("Soul Shard"))
check(g41.PR.WearTotals(pip41).empty > 0, "low level: at 10 the empty slots count")
d41, c41 = consumables41("Pip Ashwick")
check(d41["bars"]["Consumables/Healing potions"][2] != NEUTRAL41
      and d41["rows"].get("Talents/Unspent talent points") == "None", "details: at 10 potions and talents as before")
w41.member("Hana Swiftwind")["pet"] = None
w41.clients["Hana Swiftwind"].execute("PET = nil")
w41.fire("Hana Swiftwind", "UNIT_PET", "player")
w41.run(35)
d41, c41 = consumables41("Hana Swiftwind")
check(c41.get("Pet food") == "No pet out", "details: a Hunter without a pet out: %r" % c41.get("Pet food"))

# The game's item tooltip on the slots (Holger's pick A, 11 Dec 2026) is for the item as its wearer has it: the equipment
# row carries each item's enchant and random suffix from its link (":e15:s-1203"), and the leader's tooltip asks the
# game for that link
w36.now += 40; w36.run(0)
gb36.EQUIP_LINK_EXTRA = w36.clients["Borin Stonehand"].eval("{ [1] = ':15:0:0:0:0:-1203' }")
gb36.EQUIPPED[1] = 25
w36.fire("Borin Stonehand", "PLAYER_EQUIPMENT_CHANGED")
for _ in range(40):
    w36.run(0.5); w36.details(LEAD)
own36 = gb36.PR.OwnRow("equipment").value
s36 = gl36.PR.Gear(B36).slots[1]
check(own36.startswith("1:50001:25:e15:s-1203,") and s36.enchant == 15 and s36.suffix == -1203
      and gl36.PR.GearLink(s36) == "item:50001:15:0:0:0:0:-1203",
      "equipment: the row carries an item's enchant and random suffix, the leader's gear has them: %s" % own36)
gl36.OPEN_COLUMN(B36)
w36.run(1)
tip36 = w36.hover(LEAD, "Equipment/", -1)[0]
check(gl36.LAST_ITEM_LINK == "item:50001:15:0:0:0:0:-1203" and tip36[0] == "Gear 1"
      and not any(l.startswith("Durability 50") for l in tip36) and "Durability  more than 95%" in tip36,
      "details: the leader's tooltip on Borin's head is the game's for his enchanted item with its suffix, the game's "
      "own Durability line left out, AllSet's in its block: %r %r" % (gl36.LAST_ITEM_LINK, tip36))

# 27 Dec 2026: on WoW Forever a random suffix ("of Healing") is a bonus ID in the link, the suffix field is empty. The
# links below are real ones (a Curved Dagger of Healing, a Slayer's Cape whose only extra is a modifier, plain boots):
# the row carries the bonus ID, the leader's link has it, and the leader's tooltip asks the game for it
gb36.EQUIP_LINK_EXTRA = w36.clients["Borin Stonehand"].eval(
    "{ [1] = '::::::::13:1484:::1:12920::::::', [2] = '::::::::22:1486::1::1:28:5237:::::', [3] = '::::::::12:1484::11:::::::',"
    " [4] = '::::::::22:1486::1:3:111:222:333:1:28:5237:::::' }")
gb36.EQUIPPED[1] = 26
gb36.EQUIPPED[2] = 20
gb36.EQUIPPED[3] = 20
gb36.EQUIPPED[4] = 20
w36.fire("Borin Stonehand", "PLAYER_EQUIPMENT_CHANGED")
for _ in range(40):
    w36.run(0.5); w36.details(LEAD)
own36b = gb36.PR.OwnRow("equipment").value
g36b = gl36.PR.Gear(B36).slots
check(own36b.startswith("1:50001:26:b12920,2:50002:20,3:50003:20,4:50004:20:b111.222.333,")
      and list(g36b[1].bonus.values()) == [12920] and g36b[2].bonus is None and g36b[3].bonus is None
      and list(g36b[4].bonus.values()) == [111, 222, 333]
      and gl36.PR.GearLink(g36b[1]) == "item:50001:0:0:0:0:0:0::::::1:12920"
      and gl36.PR.GearLink(g36b[4]) == "item:50004:0:0:0:0:0:0::::::3:111:222:333",
      "equipment: the row carries an item's bonus IDs (a suffix is one), a modifier or a context is none, the leader's "
      "link has them: %s" % own36b)
gl36.OPEN_COLUMN(B36)
w36.run(1)
tip36b = w36.hover(LEAD, "Equipment/", -1)[0]
check(gl36.LAST_ITEM_LINK == "item:50001:0:0:0:0:0:0::::::1:12920",
      "details: the leader's tooltip on Borin's head asks the game for the item with its bonus ID: %r" % (gl36.LAST_ITEM_LINK,))
# a bonus ID on all 19 slots: the row goes whole in its parts, every slot has it on the leader's side
gb36.EQUIP_LINK_EXTRA = w36.clients["Borin Stonehand"].eval("(function() local t = {} for i = 1, 19 do t[i] = '::::::::13:1484:::1:12920::::::' end return t end)()")
for slot in range(1, 20):
    gb36.EQUIPPED[slot] = 30 + slot
w36.fire("Borin Stonehand", "PLAYER_EQUIPMENT_CHANGED")
for _ in range(80):
    w36.run(0.5); w36.details(LEAD)
own36c = gb36.PR.OwnRow("equipment").value
g36c = gl36.PR.Gear(B36).slots
check(len(own36c) < 700 and all(list(g36c[i].bonus.values()) == [12920] for i in range(1, 20)),
      "equipment: a bonus ID on every slot, %d bytes, arrives whole in its parts" % len(own36c))
# the decoder: bonus IDs next to an enchant and a suffix, a broken or empty token, too many
check(w36.clients[LEAD].eval(
    "(function() local d = PR.DecodeEquipment('1:2:3:e15:s-4:b5.6,2:2:3:b7,3:2:3:b,4:2:3:b0.9,5:2:3:b1.2.3.4.5.6.7.8') "
    "return d.slots[1].bonus[2] == 6 and d.slots[1].enchant == 15 and d.slots[1].suffix == -4 and d.slots[2].bonus[1] == 7 "
    "and d.slots[3].bonus == nil and #d.slots[4].bonus == 2 and #d.slots[5].bonus == 6 end)()"),
      "equipment: decoding bonus IDs next to enchant and suffix; none when empty; at most 6")
# an AllSet from before reads the new row: its decoder takes ":e" and ":s" and skips the rest of an entry
check(w36.clients[LEAD].eval(
    "(function() local out = {} "
    "for entry in ('1:50001:26:b12920,2:50002:20:e15:b7.8:s-3'):gmatch('[^,]+') do "
    "local a, id, level, rest = entry:match('^(%d+):([%d?]+):([%d?]+)(.*)$') local s = { slot = tonumber(a), itemID = tonumber(id), itemLevel = tonumber(level) } "
    "for kind, n in rest:gmatch(':([es])(%-?%d+)') do if kind == 'e' then s.enchant = tonumber(n) else s.suffix = tonumber(n) end end "
    "out[s.slot] = s end "
    "return out[1].itemID == 50001 and out[1].itemLevel == 26 and out[2].enchant == 15 and out[2].suffix == -3 end)()"),
      "equipment: an AllSet from before the bonus IDs (its decoder, copied) reads a row with them, the rest of an entry skipped")
