"""Consumables: food, drinks, potions, buff food, hunter pet food

Run alone: python tests/run_tests.py consumables   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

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
w41.check(LEAD)
answer = next(m for s_, m, _ in w41.sent if is_answer(m) and s_ == "Borin Stonehand")
check("food" in fps_of(answer), "food: its fingerprint travels in the answer: " + answer)
check(food_counts(w41, LEAD, "Borin Stonehand") == "3,10,-,0,-" and food_counts(w41, LEAD, "Cira Moonwhisper") == "0,16,14,0,0",
      "food: one row per player, buff food, plain food, drinks; '-' for no mana: %r"
      % [food_row(w41, "Borin Stonehand"), food_row(w41, "Cira Moonwhisper")])
check(w41.look(LEAD, "Borin Stonehand") != "notready", "food and drink make nobody not ready")
o = w41.open(LEAD, "Borin Stonehand")
check(G(o, "Consumables") == "Consumables: Buff food = 3 (level 15); Plain food = 20 (level 1), 10 (level 15); "
      "Health potions = 5 (level 1, restores 80); Healthstones = None",
      "debug panel: the food row's raw numbers, no drinks for a player without mana: %r" % G(o, "Consumables"))
o = w41.open(LEAD, "Cira Moonwhisper")
check(G(o, "Consumables") == "Consumables: Buff food = None; Plain food = 2 (level 1), 16 (level 15); "
      "Drinks = 10 (level 5), 4 (level 15); Health potions = None; Mana potions = None; Healthstones = None",
      "debug panel: Cira, an item that is plain food and a drink in both, each level once: %r" % G(o, "Consumables"))
o = w41.open(LEAD, LEAD)
check(G(o, "Consumables") == "Consumables: Buff food = None; Plain food = None; Drinks = None; Health potions = None; "
      "Mana potions = None; Healthstones = None", "debug panel: yourself, nothing in your bags: %r" % G(o, "Consumables"))
_g = G(w41.open(LEAD, "Dax Ironfoot"), "Consumables")
check(_g == "Consumables: Buff food = None; Plain food = None; Health potions = None; Healthstones = None; Pet food = None", "no AllSet, a hunter: None: %r" % _g)
check(G(w41.open(LEAD, "Eli Dawnshade"), "Consumables") == "Consumables: Buff food = None; Plain food = None; Health potions = None; Healthstones = None",
      "offline, never checked: None")
d = open_debug_panel(w41, LEAD, "Borin Stonehand")
fg = next(x for x in d["groups"] if x.startswith("Consumables"))
check(re.fullmatch(r"Consumables: Buff food = 3 \(level 15\) · network, \d+ s ago; Plain food = 20 \(level 1\), 10 \(level 15\) "
                   r"· network, \d+ s ago; Health potions = 5 \(level 1, restores 80\) · network, \d+ s ago; "
                   r"Healthstones = None · network, \d+ s ago", fg) is not None,
      "debug panel: no Drinks row for a player without mana: " + fg)
d = open_debug_panel(w41, LEAD, "Cira Moonwhisper")
fg = next(x for x in d["groups"] if x.startswith("Consumables"))
check(re.fullmatch(r"Consumables: Buff food = None · network, \d+ s ago; Plain food = 2 \(level 1\), 16 \(level 15\) · network, "
                   r"\d+ s ago; Drinks = 10 \(level 5\), 4 \(level 15\) · network, \d+ s ago; Health potions = None · "
                   r"network, \d+ s ago; Mana potions = None · network, \d+ s ago; Healthstones = None · network, \d+ s ago",
                   fg) is not None, "debug panel: six rows, each with source and age: " + fg)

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
      and wire(sent[-1])[1]["part"] == "1/1" and wire(sent[-1])[1]["value"] == "0_b:15:3,f:1:20,f:15:4,h:1:5:80",
      "eating: one F message, the leader asks, Borin whispers the row: %r" % sent)
open_panel(w41, LEAD, "Borin Stonehand")
check(food_counts(w41, LEAD, "Borin Stonehand") == "3,4,-,0,-", "eating: the leader counts the new row")
check(len(w41.prints(LEAD)) == prints, "eating writes no chat line")

# A level-up: food that was fine is now too low (cornbread, level 15, at level 31). The row carries raw numbers, so it
# doesn't change: the leader's rules count again with the new level (Holger, 5 Dec 2026: "send the raw numbers")
w41.now += 40; w41.run(0)
start = len(w41.sent)
w41.members[1]["level"] = 31
w41.sync_roster(frames=False)
w41.fire("Borin Stonehand", "PLAYER_LEVEL_UP", 31); w41.run(2)
w41.open(LEAD, "Borin Stonehand")                     # the panel reads the game's view of him right before it draws
check(food_counts(w41, LEAD, "Borin Stonehand") == "3,0,-,0,-",
      "level-up: plain food below the window no longer counts, buff food still does: %r"
      % food_counts(w41, LEAD, "Borin Stonehand"))
check(not any(is_kind(m, "I", "food") or (is_kind(m, "F") and "food" in fps_of(m)) for _, m, _ in w41.sent[start:]),
      "level-up: no new food row, the leader applies the limits to the row it holds")

# An item the game hasn't loaded yet: left out and asked for, counted once the game has it
gc41 = w41.g("Cira Moonwhisper")
gc41.ITEM_DB[1205].late = True
gc41.CONTENTS[1][8] = w41.clients["Cira Moonwhisper"].table_from([1205, 6])
w41.now += 40; w41.run(0)
w41.fire("Cira Moonwhisper", "BAG_UPDATE_DELAYED"); w41.run(2)
check(food_counts(w41, LEAD, "Cira Moonwhisper") == "0,16,14,0,0" and 1205 in list(gc41.LOAD_REQUESTS.values()),
      "an item not loaded yet is left out and asked for: %r" % food_row(w41, "Cira Moonwhisper"))
gc41.ITEM_DB[1205].late = None
w41.now += 40; w41.run(0)
w41.fire("Cira Moonwhisper", "ITEM_DATA_LOAD_RESULT", 1205, True); w41.run(2)
check(food_counts(w41, LEAD, "Cira Moonwhisper") == "0,16,20,0,0", "once loaded, it counts: %r" % food_row(w41, "Cira Moonwhisper"))
start = len(w41.sent)
w41.now += 40; w41.run(0)
w41.fire("Cira Moonwhisper", "ITEM_DATA_LOAD_RESULT", 4540, True); w41.run(2)
check(len(news(w41.sent[start:])) == 0, "an item load with nothing waiting reads nothing and sends nothing")

# Forever's own food (Mutton Chop, level 15, for Cira at 19): the game can give the tooltip before its "Use:" line.
# Then the item is asked for and read again, not taken for "not food" for the rest of the session.
gc41.ITEM_DB[3770].noUse = True
gc41.CONTENTS[1][9] = w41.clients["Cira Moonwhisper"].table_from([3770, 5])
gc41.PR.RefreshOwnRows("food")
check(own_food_counts(w41.clients["Cira Moonwhisper"]) == "0,16,20,0,0" and gc41.PR.FoodPending()
      and 3770 in list(gc41.LOAD_REQUESTS.values()),
      "food: no \"Use:\" line yet: left out, asked for again: %r" % own_food_counts(w41.clients["Cira Moonwhisper"]))
gc41.ITEM_DB[3770].noUse = None
gc41.PR.RefreshOwnRows("food")
check(own_food_counts(w41.clients["Cira Moonwhisper"]) == "0,21,20,0,0", "food: Mutton Chop counts once its \"Use:\" line is there: %r"
      % own_food_counts(w41.clients["Cira Moonwhisper"]))
# Boiled Clams (level 1) is buff food: it counts at any level (Holger, 3 Dec 2026), at 19 as at 10
gc41.CONTENTS[1][10] = w41.clients["Cira Moonwhisper"].table_from([5525, 3])
gc41.PR.RefreshOwnRows("food")
check(own_food_counts(w41.clients["Cira Moonwhisper"]) == "3,21,20,0,0", "food: Boiled Clams (level 1) counts as buff food at 19: %r"
      % own_food_counts(w41.clients["Cira Moonwhisper"]))
orig_level = gc41.UnitLevel
gc41.UnitLevel = w41.clients["Cira Moonwhisper"].eval("function(u) if u == 'player' then return 10 end return 1 end")
gc41.PR.RefreshOwnRows("food")
check(own_food_counts(w41.clients["Cira Moonwhisper"]).startswith("3,"), "food: Boiled Clams is buff food: %r" % own_food_counts(w41.clients["Cira Moonwhisper"]))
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
check(own_food_counts(w41.clients["Cira Moonwhisper"]) == "0,16,20,0,0", "food: back as before")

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
check(own_food_counts(w41.clients["Cira Moonwhisper"]) == "0,16,20,9,3",
      "potions: 3 Healing Potions (level 12), 5 Lesser Healing Potions (level 3, 160 of 895 health, 18%%) and a "
      "Rejuvenation Potion are health potions, 2 Minor Mana Potions and the "
      "Rejuvenation Potion mana potions; a Greater one (21) too high; Swiftness, "
      "Troll's Blood (regenerates), a Healthstone, an elixir and a bandage are no potions: %r" % own_food_counts(w41.clients["Cira Moonwhisper"]))
check(not gc41.PR.FoodPending(), "potions: nothing left waiting after 3 reads and 60 s")
for slot_ in _potions:                               # out of the bags and back in: a change to announce
    gc41.CONTENTS[0][slot_] = None
gc41.PR.RefreshOwnRows("food")
for slot_, item_ in _potions.items():
    gc41.CONTENTS[0][slot_] = _cc.table_from(item_)
w41.now += 40; w41.run(0)
w41.fire("Cira Moonwhisper", "BAG_UPDATE_DELAYED"); w41.run(2)
check(food_counts(w41, LEAD, "Cira Moonwhisper") == "0,16,20,9,3", "potions: in the food row: %r" % food_row(w41, "Cira Moonwhisper"))
gl41 = w41.g(LEAD)
gl41.PR.detailsPanel.ShowFor(gl41.PR.detailsPanel, w41.guid("Cira Moonwhisper"))
dc = w41.details(LEAD)
check(dc["rows"]["Consumables/Good health potions"] == "9 left" and dc["rows"]["Consumables/Good mana potions"] == "3 left"
      and dc["bars"]["Consumables/Good health potions"][:2] == (5, 5) and dc["bars"]["Consumables/Good mana potions"][:2] == (3, 5),
      "potions: the leader's details panel, bars up to 5: %r" % dc["groups"])
d = open_debug_panel(w41, LEAD, "Cira Moonwhisper")
fg = next(x for x in d["groups"] if x.startswith("Consumables"))
check(re.search(r"; Health potions = 5 \(level 3, restores 160\), 1 \(level 5, restores 120\), 3 \(level 12, restores 320\), "
                r"2 \(level 21, restores 520\) · network, \d+ s ago; Mana potions = 1 \(level 5, restores 120\), 2 \(level 5, "
                r"restores 160\) · network, \d+ s ago; Healthstones = 1 \(level 1\) · network, \d+ s ago$", fg) is not None,
      "potions: the debug panel's raw numbers with source and age, the Healthstone too: %r" % fg)
for slot_ in _potions:
    gc41.CONTENTS[0][slot_] = None
gc41.PR.RefreshOwnRows("food")
check(own_food_counts(w41.clients["Cira Moonwhisper"]) == "0,16,20,0,0", "potions: back as before")

# The game hides the mana value (secret): the class decides
gb41.MANA_SECRET = True
gb41.PR.RefreshOwnRows("food")
check(own_food_counts(w41.clients["Borin Stonehand"]).endswith(",-"), "secret mana: a warrior still sends no drinks")

# A German client (deDE): the same counts from the game's German text, quoted from the Forever 1.60.1 client's items.
# Cira, druid: at level 10 bread (1), fresh water (5) and a Minor Healing Potion (1) fit. At level 45 Clamlette Surprise (buff food, 40), Conjured Sparkling Water (45) and a Greater Mana
# Potion (31) fit, the bread, water and healing potion are too low.
p_de = party()[:3]
p_de[2]["locale"] = "deDE"
p_de[2]["level"] = 10                # the leader sees her at level 10 too: its rules count with its own view of her
p_de[2]["contents"] = {0: {1: [4540, 6], 2: [2288, 8], 3: [118, 2], 4: [5512, 1], 5: [90003, 3], 6: [8078, 12],
                           7: [6149, 4]}}
w_de = World(p_de)
g_de = w_de.g("Cira Moonwhisper")
_lvl = w_de.clients["Cira Moonwhisper"].eval("function(l) return function(u) if u == 'player' then return l end "
                                              "return 1 end end")
g_de.UnitLevel = _lvl(10)
g_de.PR.RefreshOwnRows("food")
check(own_food_counts(w_de.clients["Cira Moonwhisper"]) == "0,6,8,2,0",
      "German client at level 10: Zähes Brot is plain food, frisches Wasser a drink, Schwacher Heiltrank a health "
      "potion, a Healthstone filed as a potion none (by its item ID, whatever its German name): %r" % own_food_counts(w_de.clients["Cira Moonwhisper"]))
check(sorted(k for k, _ in w_de.g("Cira Moonwhisper").AllSet.HEALTHSTONES.items()) ==
      [5509, 5510, 5511, 5512, 9421, 19004, 19005, 19006, 19007, 19008, 19009, 19010, 19011, 19012, 19013],
      "Healthstones: every rank and both Improved Healthstone versions, by item ID")
g_de.UnitLevel = _lvl(45)
g_de.PR.RefreshOwnRows("food")
check(own_food_counts(w_de.clients["Cira Moonwhisper"]) == "3,0,12,0,4",
      "German client at level 45: Muschelette Surprise (\"werdet Ihr satt\") is buff food, Sprudelwasser a drink, "
      "Großer Manatrank a mana potion (\"Stellt ... Mana wieder her\"): %r" % own_food_counts(w_de.clients["Cira Moonwhisper"]))
g_de.UnitLevel = _lvl(10)
w_de.fire("Cira Moonwhisper", "PLAYER_ENTERING_WORLD", True, False); w_de.run(4)
w_de.check(LEAD)
check(food_counts(w_de, LEAD, "Cira Moonwhisper") == "0,6,8,2,0",
      "German client: the leader counts the same from the row on the wire: %r"
      % food_row(w_de, "Cira Moonwhisper"))
_o = w_de.open(LEAD, "Cira Moonwhisper")
check(G(_o, "Consumables") == "Consumables: Buff food = 3 (level 40); Plain food = 6 (level 1); Drinks = 8 (level 5), "
      "12 (level 45); Health potions = 2 (level 1, restores 100); Mana potions = 4 (level 31, restores 800); "
      "Healthstones = 1 (level 1)", "an English leader sees a German player's raw numbers: %r" % G(_o, "Consumables"))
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
check(own_food_counts(w_mp.clients["Cira Moonwhisper"]) == "0,0,0,0,0" and g_mp.PR.FoodPending(),
      "German Geringer Manatrank without its \"Use:\" text yet: not counted, still waiting: %r" % own_food_counts(w_mp.clients["Cira Moonwhisper"]))
g_mp.ITEM_DB[3385].noUse = None                          # the text arrives, with no event of its own
w_mp.run(40)
check(own_food_counts(w_mp.clients["Cira Moonwhisper"]) == "0,0,0,0,2" and g_mp.PR.OwnRow("foodList").value == "3385:2:m:14:320"
      and not g_mp.PR.FoodPending(),
      "German Geringer Manatrank: counted once its text is there, read again by itself (\"Stellt 280 bis 360 Punkt(e) "
      "Mana wieder her\", 320 of 1000 mana): %r %r" % (own_food_counts(w_mp.clients["Cira Moonwhisper"]), g_mp.PR.OwnRow("foodList").value))
w_mp.check(LEAD)
check(food_counts(w_mp, LEAD, "Cira Moonwhisper") == "0,0,0,0,2", "German mana potions: the leader hears 2: %r"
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

# What an item restores is read from its tooltip without its name and flavour text (review of item reading, 5 Dec 2026):
# before, "Mana Muffin" with a flavour line about mana and "healthy" counted as a drink. And a Rejuvenation Potion's
# share is its health range, not the mana range that comes first ("Restores 90 to 150 mana and 112 to 188 health",
# Forever 1.60.1; before: 120, the mana range). In English and in German, Forever's own text.
for _loc in ("enUS", "deDE"):
    p_t = party()[:3]
    p_t[2]["locale"] = _loc
    p_t[2]["contents"] = {0: {1: [90004, 3], 2: [2456, 1], 3: [2455, 2]}}
    w_t = World(p_t)
    g_t = w_t.g("Cira Moonwhisper")
    g_t.PR.RefreshOwnRows("food"); g_t.PR.RefreshOwnRows("foodList")
    check_eq((g_t.PR.OwnRow("food").value, g_t.PR.OwnRow("foodList").value),
             ("0,3,0,1,3", "90004:3:f,2456:1:hm:17,2455:2:m:16"),
             "tooltips (%s): the muffin is plain food only; Rejuvenation counts by its health range (150 of 895 health, "
             "17%%), Minor Mana Potions by theirs (160 of 1000 mana)" % _loc)
# No tooltip API, a client in a language without tooltip words (French), an AllSet without the item
p42 = party()[:3]
p42[2]["locale"] = "frFR"
w42 = World(p42)
w42.clients["Borin Stonehand"].execute("C_TooltipInfo = nil")
w42.check(LEAD)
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
w43.clients["Borin Stonehand"].execute("for i = #AllSet.ITEMS, 1, -1 do if AllSet.ITEMS[i].name == 'food' then table.remove(AllSet.ITEMS, i) end end; AllSet.IndexItems()")
w43.check(LEAD)
_older = ("Consumables: Buff food = Unknown, older AllSet; Plain food = Unknown, older AllSet; Health potions = Unknown, "
          "older AllSet; Healthstones = Unknown, older AllSet")
check(G(w43.open(LEAD, "Borin Stonehand"), "Consumables") == _older, "an AllSet without food: Unknown, older AllSet")
fg = next(x for x in open_debug_panel(w43, LEAD, "Borin Stonehand")["groups"] if x.startswith("Consumables"))
check(fg == _older, "debug panel: older AllSet: " + fg)
check(w43.details(LEAD)["rows"].get("Consumables/Buff food") == "Unknown, older AllSet",
      "details panel: an AllSet without the food row: Unknown, older AllSet")

# 44. Hunter pet food: what the hunter's pet eats and still likes, in the Consumables branch


w44 = World(pet_party())
for n_ in w44.clients:
    w44.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
w44.run(4)
w44.check(LEAD)
answers = {s_: m for s_, m, _ in w44.sent if is_answer(m)}
check(len(fps_of(answers["Dax Ironfoot"]).get("petFood") or "") == 6
      and all("petFood" not in fps_of(m) for s_, m in answers.items() if s_ != "Dax Ironfoot"),
      "pet food: a fingerprint in a hunter's answer only (raw numbers since 5 Dec 2026, too long to travel inline): %r"
      % sorted(answers.values()))
_pet_rows = [wire(m)[1]["value"] for _, m, _ in w44.sent if is_kind(m, "I", "petFood")]
check(_pet_rows == ["40_7:20,25:5,45:8"],
      "pet food: the row once: the pet's level, then each item level with its count, sorted: %r" % _pet_rows)
_cl44 = w44.clients[LEAD]
_lead_pet = lambda: _cl44.eval("AllSet.PetFoodCount")(_cl44.eval("AllSet.Row")(w44.guid("Dax Ironfoot"), "petFood"))
check(_lead_pet() == 13, "pet food: the leader's rules count 13, item level 7 is more than 20 below the pet's 40 (%r)"
      % _lead_pet())
o = w44.open(LEAD, "Dax Ironfoot")
_dax_food = ("Consumables: Buff food = 5 (level 15); Plain food = 10 (level 15); Drinks = None; Health potions = None; "
             "Mana potions = None; Healthstones = None")
check(G(o, "Consumables") == _dax_food + "; Pet food = Pet level 40: 20 (item level 7), 5 (item level 25), 8 (item level 45)",
      "debug panel: pet food last in Consumables, raw: %r" % G(o, "Consumables"))
check(G(w44.open(LEAD, "Borin Stonehand"), "Consumables") == "Consumables: Buff food = None; Plain food = None; "
      "Health potions = None; Healthstones = None", "debug panel: no pet food for other classes")
d = open_debug_panel(w44, LEAD, "Dax Ironfoot")
fg = next(x for x in d["groups"] if x.startswith("Consumables"))
check(re.search(r"; Pet food = Pet level 40: 20 \(item level 7\), 5 \(item level 25\), 8 \(item level 45\) · network, \d+ s ago$",
                fg) is not None,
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
check([kind_letter(m) for m in sent] == ["F", "K", "I"] and "petFood" in fps_of(sent[0])
      and wire(sent[-1])[1]["value"] == "-", "pet dismissed: one F message, the leader asks, the row says no pet: %r" % sent)
open_panel(w44, LEAD, "Dax Ironfoot")
check(G(w44.panel(LEAD), "Consumables") == _dax_food + "; Pet food = No pet out" and len(w44.prints(LEAD)) == prints
      and _lead_pet() is None,
      "overlay: no pet out, no chat line")
# Another pet that eats bread: the game's answer per item is asked again for the new diet
w44.now += 40; w44.run(0)
gd44.PET = w44.clients["Dax Ironfoot"].table_from({"level": 40, "diet": w44.clients["Dax Ironfoot"].table_from(["Bread"])})
w44.fire("Dax Ironfoot", "UNIT_PET", "player"); w44.run(2)
_own_pet = lambda: w44.clients["Dax Ironfoot"].eval("AllSet.PetFoodCount(AllSet.DecodePetFood(AllSet.OwnRow('petFood').value))")
check(gd44.PR.OwnRow("petFood").value == "40_25:10" and _own_pet() == 10,
      "a new pet with another diet: bread counts now (%s)" % gd44.PR.OwnRow("petFood").value)
# The pet levels up past the cornbread
w44.now += 40; w44.run(0)
gd44.PET.level = 46
w44.fire("Dax Ironfoot", "UNIT_LEVEL", "pet"); w44.run(2)
check(gd44.PR.OwnRow("petFood").value == "46_25:10" and _own_pet() == 0,
      "pet level 46: item level 25 is too far below (%s)" % gd44.PR.OwnRow("petFood").value)
# Other units' pets and levels change nothing
start = len(w44.sent)
w44.now += 40; w44.run(0)
w44.fire("Dax Ironfoot", "UNIT_PET", "party1"); w44.fire("Dax Ironfoot", "UNIT_LEVEL", "party2"); w44.run(2)
check(len(w44.sent) == start and gd44.PR.OwnRow("petFood").value == "46_25:10", "another player's pet changes nothing")

# No pet API, an AllSet without the item
p45 = pet_party()
p45[3]["no_pet_api"] = True
w45 = World(p45)
w45.check(LEAD)
check(G(w45.open(LEAD, "Dax Ironfoot"), "Consumables") == _dax_food + "; Pet food = Unknown, the game didn't say", "no pet API: unknown")
fg = next(x for x in open_debug_panel(w45, LEAD, "Dax Ironfoot")["groups"] if x.startswith("Consumables"))
check(re.search(r"Pet food = Unknown, the game didn't say · network, \d+ s ago$", fg) is not None, "debug panel: " + fg)
w46 = World(pet_party())
w46.clients["Dax Ironfoot"].execute("for i = #AllSet.ITEMS, 1, -1 do if AllSet.ITEMS[i].name == 'petFood' then table.remove(AllSet.ITEMS, i) end end; AllSet.IndexItems()")
w46.check(LEAD)
check(G(w46.open(LEAD, "Dax Ironfoot"), "Consumables") == _dax_food + "; Pet food = Unknown, older AllSet",
      "an AllSet without pet food: unknown, older AllSet")
fg = next(x for x in open_debug_panel(w46, LEAD, "Dax Ironfoot")["groups"] if x.startswith("Consumables"))
check(fg.endswith("; Pet food = Unknown, older AllSet"), "debug panel: older AllSet: " + fg)

# Plain food with buff food (Holger, 5 Dec 2026: "if someone has a lot of buff food with them, plain foods are not
# that important anymore"; his pick A): another player's Plain food bar is coloured by plain and buff food together,
# the buff food a striped tail after the fill, the text still the plain food alone. Without buff food: as before.
wpf = World(details_party())
for n_ in (LEAD, "Borin Stonehand"):
    wpf.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
wpf.run(4)
wpf.check(LEAD)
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

# 41s. A read the game hides (a secret value, in combat or an encounter) keeps this player's last row (review of item
# reading, 5 Dec 2026): before, the food row went out as unknown-secret and every other client showed Unknown instead
# of the counts it had. After combat the row is read again and the new counts go out.
ws = World(food_party())
for n_ in ("Borin Stonehand", "Cira Moonwhisper"):
    ws.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
ws.run(4)
ws.slash(LEAD, ""); ws.run(3.5)
_before = G(ws.open(LEAD, "Borin Stonehand"), "Consumables")
check(_before == "Consumables: Buff food = 3; Plain food = 10; Good health potions = 0", "secret: the counts before the fight", _before)
gbs = ws.g("Borin Stonehand")
ws.clients["Borin Stonehand"].execute("""SAVED_LEVEL = UnitLevel
UnitLevel = function(u) if u == "player" then return SECRET end return SAVED_LEVEL(u) end""")
gbs.CONTENTS[0][2][2] = 4
start = len(ws.sent)
ws.fire("Borin Stonehand", "PLAYER_REGEN_DISABLED")
ws.fire("Borin Stonehand", "BAG_UPDATE_DELAYED"); ws.run(40)
_sent = [m for s_, m, _ in ws.sent[start:] if s_ == "Borin Stonehand" and ("secret" in m or "?s" in m
         or (is_kind(m, "F") and "food" in fps_of(m)))]
check(_sent == [], "secret: no new food fingerprint or unknown-secret goes out while the game hides the player's level", _sent)
check(ws.clients["Borin Stonehand"].eval("AllSet.OwnRowsHeld()"), "secret: the food row is held")
_during = G(ws.open(LEAD, "Borin Stonehand"), "Consumables")
check(_during == _before, "secret: the leader keeps the counts from before the fight", _during)
ws.clients["Borin Stonehand"].execute("UnitLevel = SAVED_LEVEL")
ws.fire("Borin Stonehand", "PLAYER_REGEN_ENABLED"); ws.run(40)
check(not ws.clients["Borin Stonehand"].eval("AllSet.OwnRowsHeld()"), "secret: read again after combat, nothing held")
_after = G(ws.open(LEAD, "Borin Stonehand"), "Consumables")
check(_after == "Consumables: Buff food = 3; Plain food = 4; Good health potions = 0", "secret: after combat the new counts arrive", _after)
