"""Consumables: food, drinks, potions, buff food, hunter pet food

Run alone: python tests/run_tests.py consumables   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403


def logged_in(w, *names):
    """The members named (every member when none is) log in, and the world goes on for 4 seconds"""
    for n_ in names or w.clients:
        w.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
    w.run(4)
    return w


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


w41 = logged_in(World(food_party()), "Borin Stonehand", "Cira Moonwhisper")
w41.check(LEAD)
answer = next(m for s_, m, _ in w41.sent if is_answer(m) and s_ == "Borin Stonehand")
check("food" in fps_of(answer), "food: its fingerprint travels in the answer: " + answer)
check(food_counts(w41, LEAD, "Borin Stonehand") == "3,-,0,-" and food_counts(w41, LEAD, "Cira Moonwhisper") == "0,14,0,0",
      "food: one row per player, buff food, plain food, drinks; '-' for no mana: %r"
      % [food_row(w41, "Borin Stonehand"), food_row(w41, "Cira Moonwhisper")])
check(w41.look(LEAD, "Borin Stonehand") != "broken", "food and drink break no rule")
o = w41.open(LEAD, "Borin Stonehand")
check(food_row(w41, "Borin Stonehand").endswith(";0_b:15:3,f:1:20,f:15:10,h:1:5:80")
      and G(o, "Consumables") == "Consumables: Buff food = 3 left; Healing potions = 0 left; Others = No class reagent",
      "food: the row's raw numbers by kind and level; no Drinks or Mana potions for a player without mana: %r %r"
      % (food_row(w41, "Borin Stonehand"), G(o, "Consumables")))
o = w41.open(LEAD, "Cira Moonwhisper")
check(food_row(w41, "Cira Moonwhisper").endswith(";1_d:5:10,f:1:2,f:15:12,fd:15:4") and V(o, "Consumables/Drinks") == "14 left",
      "food: an item that is food and a drink counts once per level, as a drink too: %r %r"
      % (food_row(w41, "Cira Moonwhisper"), V(o, "Consumables/Drinks")))
o = w41.open(LEAD, LEAD)
check(w41.g(LEAD).PR.OwnRow("food").value == "1_" and G(o, "Consumables") == "Consumables: Buff food = 0 left; Drinks = 0 "
      "left; Healing potions = 0 left; Mana potions = 0 left; Others = No class reagent", "food: yourself, nothing in your bags: %r" % G(o, "Consumables"))
_g = G(w41.open(LEAD, "Dax Ironfoot"), "Consumables")
check(_g == "Consumables", "no AllSet, a hunter: no value, his ammo and pet food neither: %r" % _g)
w41.close(LEAD)     # nobody watches Borin while he eats

# Eating: one F message and the row right after it, nobody asks (Holger, 6 Dec 2026); no chat line
gb41 = w41.g("Borin Stonehand")
w41.run(3)          # let the first fingerprints settle
w41.now += 200; w41.run(0)
prints = len(w41.prints(LEAD))
start = len(w41.sent)
gb41.CONTENTS[0][2][2] = 4
w41.fire("Borin Stonehand", "BAG_UPDATE_DELAYED"); w41.run(2)
sent = [m for _, m, _ in news(w41.sent[start:])]
check([kind_letter(m) for m in sent] == ["F", "I"] and is_kind(sent[-1], "I", "food")
      and wire(sent[-1])[1]["part"] == "1/1" and wire(sent[-1])[1]["value"] == "0_b:15:3,f:1:20,f:15:4,h:1:5:80",
      "eating: one F message and the row right after it, nobody asks: %r" % sent)
check(len(w41.prints(LEAD)) == prints, "eating writes no chat line")

# A level-up: the row carries raw numbers, so it doesn't change and nothing is sent (Holger, 5 Dec 2026: "send the
# raw numbers"); the leader's rules count again with the new level
w41.now += 40; w41.run(0)
start = len(w41.sent)
w41.members[1]["level"] = 31
w41.sync_roster(frames=False)
w41.fire("Borin Stonehand", "PLAYER_LEVEL_UP", 31); w41.run(2)
w41.open(LEAD, "Borin Stonehand")                     # the panel reads the game's view of him right before it draws
check(not any(is_kind(m, "I", "food") or (is_kind(m, "F") and "food" in fps_of(m)) for _, m, _ in w41.sent[start:]),
      "level-up: no new food row, the leader applies the limits to the row it holds")

# An item the game hasn't loaded yet: left out and asked for, counted once the game has it
gc41 = w41.g("Cira Moonwhisper")
gc41.ITEM_DB[1205].late = True
gc41.CONTENTS[1][8] = w41.clients["Cira Moonwhisper"].table_from([1205, 6])
w41.now += 40; w41.run(0)
w41.fire("Cira Moonwhisper", "BAG_UPDATE_DELAYED"); w41.run(31)     # (her framerate may have gone out just before)
check(food_counts(w41, LEAD, "Cira Moonwhisper") == "0,14,0,0" and 1205 in list(gc41.LOAD_REQUESTS.values()),
      "an item not loaded yet is left out and asked for: %r" % food_row(w41, "Cira Moonwhisper"))
gc41.ITEM_DB[1205].late = None
w41.now += 40; w41.run(0)
w41.fire("Cira Moonwhisper", "ITEM_DATA_LOAD_RESULT", 1205, True); w41.run(2)
check(food_counts(w41, LEAD, "Cira Moonwhisper") == "0,20,0,0", "once loaded, it counts: %r" % food_row(w41, "Cira Moonwhisper"))
start = len(w41.sent)
w41.now += 40; w41.run(0)
w41.fire("Cira Moonwhisper", "ITEM_DATA_LOAD_RESULT", 4540, True); w41.run(2)
check(len(news(w41.sent[start:])) == 0, "an item load with nothing waiting reads nothing and sends nothing")

# Forever's own food (Mutton Chop, level 15, for Cira at 19): the game can give the tooltip before its "Use:" line.
# Then the item is asked for and read again, not taken for "not food" for the rest of the session.
gc41.ITEM_DB[3770].noUse = True
gc41.CONTENTS[1][9] = w41.clients["Cira Moonwhisper"].table_from([3770, 5])
gc41.PR.RefreshOwnRows("food")
check(own_food_counts(w41.clients["Cira Moonwhisper"]) == "0,20,0,0" and gc41.PR.FoodPending()
      and 3770 in list(gc41.LOAD_REQUESTS.values()),
      "food: no \"Use:\" line yet: left out, asked for again: %r" % own_food_counts(w41.clients["Cira Moonwhisper"]))
gc41.ITEM_DB[3770].noUse = None
gc41.PR.RefreshOwnRows("food")
check(own_food_counts(w41.clients["Cira Moonwhisper"]) == "0,20,0,0", "food: Mutton Chop counts once its \"Use:\" line is there: %r"
      % own_food_counts(w41.clients["Cira Moonwhisper"]))
# Boiled Clams (level 1) is buff food: it counts at any level (Holger, 3 Dec 2026), at 19 as at 10
gc41.CONTENTS[1][10] = w41.clients["Cira Moonwhisper"].table_from([5525, 3])
gc41.PR.RefreshOwnRows("food")
check(own_food_counts(w41.clients["Cira Moonwhisper"]) == "3,20,0,0", "food: Boiled Clams (level 1) counts as buff food at 19: %r"
      % own_food_counts(w41.clients["Cira Moonwhisper"]))
orig_level = gc41.PR.GameAPI.UnitLevel
gc41.PR.GameAPI.UnitLevel = w41.clients["Cira Moonwhisper"].eval("function(u) if u == 'player' then return 10 end return 1 end")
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
gc41.PR.GameAPI.UnitLevel = orig_level
gc41.PR.RefreshOwnRows("food")
check(own_food_counts(w41.clients["Cira Moonwhisper"]) == "0,20,0,0", "food: back as before")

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
check(own_food_counts(w41.clients["Cira Moonwhisper"]) == "0,20,9,3",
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
check(food_counts(w41, LEAD, "Cira Moonwhisper") == "0,20,9,3", "potions: in the food row: %r" % food_row(w41, "Cira Moonwhisper"))
gl41 = w41.g(LEAD)
gl41.OPEN_COLUMN(w41.guid("Cira Moonwhisper"))
dc = w41.details(LEAD)
check(dc["rows"]["Consumables/Healing potions"] == "9 left" and dc["rows"]["Consumables/Mana potions"] == "3 left"
      and dc["bars"]["Consumables/Healing potions"][:2] == (5, 5) and dc["bars"]["Consumables/Mana potions"][:2] == (3, 5),
      "potions: the leader's details panel, bars up to 5: %r" % dc["groups"])
_pot = sorted((("h" if e.health else "") + ("m" if e.mana else "") + ("s" if e.stone else ""), e.level, e.count, e.amount)
              for e in w41.row(LEAD, "Cira Moonwhisper", "food")[0].entries.values() if e.potion or e.stone)
check(_pot == [("h", 3, 5, 160), ("h", 12, 3, 320), ("h", 21, 2, 520), ("hm", 5, 1, 150), ("m", 5, 2, 160), ("s", 1, 1, None)],
      "potions: the raw numbers held, what each restores, the Healthstone too: %r" % _pot)
for slot_ in _potions:
    gc41.CONTENTS[0][slot_] = None
gc41.PR.RefreshOwnRows("food")
check(own_food_counts(w41.clients["Cira Moonwhisper"]) == "0,20,0,0", "potions: back as before")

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
# the level through the game seam, and the fake game's own (its maximum health and mana follow the level)
g_de.UnitLevel = g_de.PR.GameAPI.UnitLevel = _lvl(10)
g_de.PR.RefreshOwnRows("food")
check(own_food_counts(w_de.clients["Cira Moonwhisper"]) == "0,8,2,0",
      "German client at level 10: Zähes Brot is plain food, frisches Wasser a drink, Schwacher Heiltrank a health "
      "potion, a Healthstone filed as a potion none (by its item ID, whatever its German name): %r" % own_food_counts(w_de.clients["Cira Moonwhisper"]))
check(sorted(k for k, _ in w_de.g("Cira Moonwhisper").PR.HEALTHSTONES.items()) ==
      [5509, 5510, 5511, 5512, 9421, 19004, 19005, 19006, 19007, 19008, 19009, 19010, 19011, 19012, 19013],
      "Healthstones: every rank and both Improved Healthstone versions, by item ID")
g_de.UnitLevel = g_de.PR.GameAPI.UnitLevel = _lvl(45)
g_de.PR.RefreshOwnRows("food")
check(own_food_counts(w_de.clients["Cira Moonwhisper"]) == "3,12,0,4",
      "German client at level 45: Muschelette Surprise (\"werdet Ihr satt\") is buff food, Sprudelwasser a drink, "
      "Großer Manatrank a mana potion (\"Stellt ... Mana wieder her\"): %r" % own_food_counts(w_de.clients["Cira Moonwhisper"]))
g_de.UnitLevel = g_de.PR.GameAPI.UnitLevel = _lvl(10)
logged_in(w_de, "Cira Moonwhisper")
w_de.check(LEAD)
check(food_counts(w_de, LEAD, "Cira Moonwhisper") == "0,8,2,0",
      "German client: the leader counts the same from the row on the wire: %r"
      % food_row(w_de, "Cira Moonwhisper"))
_o = w_de.open(LEAD, "Cira Moonwhisper")
check(V(_o, "Consumables/Drinks") == "8 left" and V(_o, "Consumables/Healing potions") == "2 left",
      "an English leader's panel counts a German player's drinks and potions: %r" % G(_o, "Consumables"))
# Holger, 4 Dec 2026: a level 30 druid on a German client had 2 Geringer Manatrank (Lesser Mana Potion), Mana potions
# said 0 and its tooltip None. At login every item that loads reads the bags again, three times within a second, before
# the potion's "Use:" text was there, and the potion was taken for no potion for the rest of the session. Now it is
# read again every 5 s, also with no event, and given up on only after 60 s.
p_mp = party()[:3]
p_mp[2]["locale"] = "deDE"
p_mp[2]["contents"] = {0: {1: [3385, 2]}}
w_mp = World(p_mp)
g_mp = w_mp.g("Cira Moonwhisper")
g_mp.PR.GameAPI.UnitLevel = w_mp.clients["Cira Moonwhisper"].eval("function(u) if u == 'player' then return 30 end return 1 end")
g_mp.ITEM_DB[3385].noUse = True
w_mp.fire("Cira Moonwhisper", "BAG_UPDATE_DELAYED"); w_mp.run(1.5)   # login: the bags are read
for id_ in (4540, 2288, 118):                            # other items loading: each one reads the bags again
    w_mp.fire("Cira Moonwhisper", "ITEM_DATA_LOAD_RESULT", id_, True); w_mp.run(1.5)
check(own_food_counts(w_mp.clients["Cira Moonwhisper"]) == "0,0,0,0" and g_mp.PR.FoodPending(),
      "German Geringer Manatrank without its \"Use:\" text yet: not counted, still waiting: %r" % own_food_counts(w_mp.clients["Cira Moonwhisper"]))
g_mp.ITEM_DB[3385].noUse = None                          # the text arrives, with no event of its own
w_mp.run(40)
check(own_food_counts(w_mp.clients["Cira Moonwhisper"]) == "0,0,0,2" and g_mp.PR.OwnRow("foodList").value == "3385:2:m:14:320"
      and not g_mp.PR.FoodPending(),
      "German Geringer Manatrank: counted once its text is there, read again by itself (\"Stellt 280 bis 360 Punkt(e) "
      "Mana wieder her\", 320 of 1000 mana): %r %r" % (own_food_counts(w_mp.clients["Cira Moonwhisper"]), g_mp.PR.OwnRow("foodList").value))
w_mp.check(LEAD)
check(food_counts(w_mp, LEAD, "Cira Moonwhisper") == "0,0,0,2", "German mana potions: the leader hears 2: %r"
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
_de_words = w_de.clients["Cira Moonwhisper"].eval("PR.TOOLTIP_WORDS.deDE.wellFed")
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
    check_eq((own_food_counts(w_t.clients["Cira Moonwhisper"]), g_t.PR.OwnRow("foodList").value),
             ("0,0,1,3", "90004:3:f:5,2456:1:hm:5:150,2455:2:m:5:160"),
             "tooltips (%s): the muffin is plain food only; Rejuvenation counts by its health range (150 of 895 health, "
             "17%%), Minor Mana Potions by theirs (160 of 1000 mana)" % _loc)
# No tooltip API, a client in a language without tooltip words (French), an AllSet without the item
p42 = party()[:3]
p42[2]["locale"] = "frFR"
w42 = World(p42)
w42.clients["Borin Stonehand"].execute("C_TooltipInfo = nil")
w42.check(LEAD)
cache = w42.sync(LEAD)
check(re.search(r"; Unknown values/Borin Stonehand = food · the game has no API for it; "
                r"Unknown values/Cira Moonwhisper = food · game not in English or German; Reads and writes/", cache) is not None,
      "sync report: one line per unknown value: the player, the key and why: " + cache)
check(V(w42.open(LEAD, "Borin Stonehand"), "Consumables/Buff food") == "Unknown, the game didn't say"
      and V(w42.open(LEAD, "Cira Moonwhisper"), "Consumables/Buff food") == "Unknown, the game didn't say",
      "no tooltip API, or a client not in English or German: Unknown")
w43 = World(party()[:3])
w43.clients["Borin Stonehand"].execute("for i = #PR.ITEMS, 1, -1 do if PR.ITEMS[i].name == 'food' then table.remove(PR.ITEMS, i) end end; PR.IndexItems()")
w43.check(LEAD)
w43.open(LEAD, "Borin Stonehand")
check(w43.details(LEAD)["rows"].get("Consumables/Buff food") == "Unknown, older AllSet",
      "details panel: an AllSet without the food row: Unknown, older AllSet")

# 44. Hunter pet food: what the hunter's pet eats and still likes, in the Consumables branch


w44 = logged_in(World(pet_party()))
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
_lead_pet = lambda: _cl44.eval("PR.PetFoodCount")(_cl44.eval("PR.Row")(w44.guid("Dax Ironfoot"), "petFood"))
check(_lead_pet() == 13, "pet food: the leader's rules count 13, item level 7 is more than 20 below the pet's 40 (%r)"
      % _lead_pet())
o = w44.open(LEAD, "Dax Ironfoot")
check(V(o, "Consumables/Pet food") == "13 left", "pet food: a row of what the pet still likes: %r" % G(o, "Consumables"))
check("Consumables/Pet food" not in w44.open(LEAD, "Borin Stonehand")["rows"] and "Players in sync = 4 of 4;" in w44.sync(LEAD),
      "pet food: not a hunter: no Pet food row, none sent, and in sync: %r" % w44.sync(LEAD))

# The pet goes away: no pet out. One F message and the row right after it, no chat line
gd44 = w44.g("Dax Ironfoot")
w44.close(LEAD)     # nobody watches Dax
w44.run(3)          # let the first fingerprints settle
w44.now += 200; w44.run(0)
prints = len(w44.prints(LEAD))
start = len(w44.sent)
gd44.PET = None
w44.fire("Dax Ironfoot", "UNIT_PET", "player"); w44.run(2)
sent = [m for s_, m, _ in news(w44.sent[start:]) if s_ == "Dax Ironfoot"]     # Borin, watched, may send his framerate
check([kind_letter(m) for m in sent] == ["F", "I"] and "petFood" in fps_of(sent[0])
      and wire(sent[-1])[1]["value"] == "-", "pet dismissed: one F message and the row, the row says no pet: %r" % sent)
check(V(w44.open(LEAD, "Dax Ironfoot"), "Consumables/Pet food") == "No pet out" and len(w44.prints(LEAD)) == prints
      and _lead_pet() is None,
      "overlay: no pet out, no chat line")
# Another pet that eats bread: the game's answer per item is asked again for the new diet
w44.now += 40; w44.run(0)
gd44.PET = w44.clients["Dax Ironfoot"].table_from({"level": 40, "diet": w44.clients["Dax Ironfoot"].table_from(["Bread"])})
w44.fire("Dax Ironfoot", "UNIT_PET", "player"); w44.run(2)
_own_pet = lambda: w44.clients["Dax Ironfoot"].eval("PR.PetFoodCount(PR.DecodePetFood(PR.OwnRow('petFood').value))")
check(gd44.PR.OwnRow("petFood").value == "40_25:10" and _own_pet() == 10,
      "a new pet with another diet: bread counts now (%s)" % gd44.PR.OwnRow("petFood").value)
# The pet levels up past the cornbread
w44.now += 40; w44.run(0)
gd44.PET.level = 46
w44.fire("Dax Ironfoot", "UNIT_LEVEL", "pet"); w44.run(2)
check(gd44.PR.OwnRow("petFood").value == "46_25:10" and _own_pet() == 0,
      "pet level 46: item level 25 is too far below (%s)" % gd44.PR.OwnRow("petFood").value)
# The pet-food rule's own result (test coverage audit, 9 Dec 2026): none his pet still likes, with the rule on, breaks it
# with the count and the edge; off, nothing
w44.run(3)
_dax = w44.guid("Dax Ironfoot")
w44.rule(LEAD, "pet-food", True)
_v = w44.g(LEAD).PR.Violation(_dax, "pet-food")
check(_v is not None and _v.count == 0 and _v.min == 5 and _v.label == "Pet food"
      and w44.look(LEAD, "Dax Ironfoot") == "broken",
      "pet food: none the pet still likes breaks the pet-food rule (Pet food 0, min. 5): %r"
      % ((_v and (_v.count, _v.min), w44.look(LEAD, "Dax Ironfoot")),))
w44.rule(LEAD, "pet-food", False)
check(w44.g(LEAD).PR.Violation(_dax, "pet-food") is None, "pet food: the rule off, no violation")
# Other units' pets and levels change nothing
w44.close(LEAD)
start = len(w44.sent)
w44.now += 40; w44.run(0)
w44.fire("Dax Ironfoot", "UNIT_PET", "party1"); w44.fire("Dax Ironfoot", "UNIT_LEVEL", "party2"); w44.run(2)
check(not news(w44.sent[start:]) and gd44.PR.OwnRow("petFood").value == "46_25:10", "another player's pet changes nothing")

# No pet API, an AllSet without the item
p45 = pet_party()
p45[3]["no_pet_api"] = True
w45 = World(p45)
w45.check(LEAD)
check(V(w45.open(LEAD, "Dax Ironfoot"), "Consumables/Pet food") == "Unknown, the game didn't say", "no pet API: unknown")
# (an AllSet without an item, pet food too: one path for every item, cache_tests.py "row status" and the food row above)

# Only buff food counts (Holger, 7 Dec 2026: "we will, from now on, only count buff foods. nothing else. readiness is
# about being able to get buffed by food"): plain food has no row, no check and no rule; 20 plain food and no buff food
# leave the Buff food bar empty, and the plain food lifts nothing
wpf = logged_in(World(details_party()), LEAD, "Borin Stonehand")
wpf.check(LEAD)
gpf, cpf = wpf.g(LEAD), wpf.clients["Borin Stonehand"]


def food_bars(buff, plain):
    wpf.now += 40; wpf.run(0)
    bag = {2: cpf.table_from([4542, plain])}
    if buff:
        bag[1] = cpf.table_from([3220, buff])
    wpf.g("Borin Stonehand").CONTENTS[0] = cpf.table_from(bag)
    # 5 s: the watched Borin's framerate and network may have gone out 2 s before, and the next F waits those 2 s
    wpf.fire("Borin Stonehand", "BAG_UPDATE_DELAYED"); wpf.run(5)
    gpf.TICK()
    gpf.OPEN_COLUMN(wpf.guid("Borin Stonehand"))
    d = wpf.details(LEAD)
    return d["rows"].get("Consumables/Plain food"), d["bars"].get("Consumables/Buff food")


_pf = food_bars(0, 20)
check(_pf[0] is None and _pf[1][0] == 0,
      "only buff food: 20 plain food and no buff food: no Plain food row, the Buff food bar empty: %r" % (_pf,))
_pf = food_bars(18, 2)
check(_pf[0] is None and _pf[1][:2] == (10, 10), "only buff food: 18 buff food fill the Buff food bar (full at 10): %r" % (_pf,))
check(gpf.PR.Check("food") is None and not any(r.name == "plain-food" for r in gpf.PR.DEFAULT_RULES.values()),
      "only buff food: no plain food check and no plain food rule")

# 41s. The food row is raw numbers and no longer reads the player's level (Holger, 5 Dec 2026: "send the raw
# numbers"). Before, a level the game hid (a secret value, in combat or an encounter) held the row until after combat.
# Now a secret level changes nothing: the new row goes out as usual, never as unknown-secret, nothing is held, and
# the leader counts it with its own view of the player.
ws = logged_in(World(food_party()), "Borin Stonehand", "Cira Moonwhisper")
ws.slash(LEAD, ""); ws.run(3.5)
check(food_counts(ws, LEAD, "Borin Stonehand") == "3,-,0,-", "secret: the counts before the fight",
      food_counts(ws, LEAD, "Borin Stonehand"))
gbs = ws.g("Borin Stonehand")
ws.clients["Borin Stonehand"].execute("""SAVED_LEVEL = PR.GameAPI.UnitLevel
PR.GameAPI.UnitLevel = function(u) if u == "player" then return SECRET end return SAVED_LEVEL(u) end
SAVED_HEALTH_MAX = PR.GameAPI.UnitHealthMax
PR.GameAPI.UnitHealthMax = function(u) if u == "player" then return SECRET end return SAVED_HEALTH_MAX(u) end""")
gbs.CONTENTS[0][2][2] = 4
start = len(ws.sent)
ws.fire("Borin Stonehand", "PLAYER_REGEN_DISABLED")
ws.fire("Borin Stonehand", "BAG_UPDATE_DELAYED"); ws.run(40)
_sent = [m for s_, m, _ in ws.sent[start:] if s_ == "Borin Stonehand" and ("secret" in m or "?s" in m)]
check(_sent == [] and not ws.clients["Borin Stonehand"].eval("PR.OwnRowsHeld()"),
      "secret: a hidden level neither sends the food row as unknown nor holds it", _sent)
check(food_counts(ws, LEAD, "Borin Stonehand") == "3,-,0,-", "secret: the leader gets the new row during the fight",
      food_counts(ws, LEAD, "Borin Stonehand"))
ws.clients["Borin Stonehand"].execute("PR.GameAPI.UnitLevel = SAVED_LEVEL; PR.GameAPI.UnitHealthMax = SAVED_HEALTH_MAX")

# 41m. Maximum health and mana (8 Dec 2026, the 216-alpha self test: in a party in Stormwind, out of combat, the
# game kept the party member's UnitHealthMax and UnitPowerMax secret, so the leader judged every potion by the level
# window alone: a level 31 Druid's 9 Healing Potions counted as none). Each player's AllSet now sends its own, inline
# (the maxima row), and the leader's rules count a potion by the share it restores of that.
_mx = World(party()[:2]).clients[LEAD]
_mxd = _mx.eval("""function(v) local r = PR.DecodeMaxima(v) return (r.known and "y" or "n") .. "," ..
    tostring(r.health) .. "," .. tostring(r.mana) end""")
check([_mxd(v) for v in ("cs_0", "q4_rs", "unknown", "_0", "0_0", None)]
      == ["y,460,nil", "y,940,1000", "n,nil,nil", "n,nil,nil", "n,nil,nil", "n,nil,nil"],
      "maxima: decoded: health and mana in base 36, no mana is nil, anything else unknown")
p_mx = party()[:2]
p_mx[1]["contents"] = {0: {1: [929, 1], 2: [858, 5], 3: [118, 3]}}
w_mx = World(p_mx)
w_mx.clients[LEAD].execute("""SAVED_HEALTH_MAX, SAVED_POWER_MAX = PR.GameAPI.UnitHealthMax, PR.GameAPI.UnitPowerMax
PR.GameAPI.UnitHealthMax = function(u) if u == "player" then return SAVED_HEALTH_MAX(u) end return SECRET end
PR.GameAPI.UnitPowerMax = function(u, p) if u == "player" then return SAVED_POWER_MAX(u, p) end return SECRET end""")
_b = w_mx.guid("Borin Stonehand")
gl_mx = w_mx.g(LEAD)
gl_mx.PR.Put(_b, "game.healthMax", None, "local")     # read before the game turned secret: forgotten
logged_in(w_mx, "Borin Stonehand")
w_mx.check(LEAD)
check(w_mx.g("Borin Stonehand").PR.OwnRow("maxima").value == "q4_0" and gl_mx.PR.Get(_b, "game.healthMax") is None,
      "maxima: Borin sends his own, 940 health and no mana; the leader's game keeps his secret: %r" %
      w_mx.g("Borin Stonehand").PR.OwnRow("maxima").value)
check(food_counts(w_mx, LEAD, "Borin Stonehand") == "0,-,6,-",
      "maxima: the leader counts the Healing Potion (34%%) and 5 Lesser Healing Potions (17%%, 17 levels below him) "
      "by Borin's own maximum, not the Minor ones (9%%): %r" % food_counts(w_mx, LEAD, "Borin Stonehand"))
gl_mx.PR.ClearRow(_b, "maxima")
check(food_counts(w_mx, LEAD, "Borin Stonehand") == "0,-,1,-",
      "maxima: without the row (an older AllSet) the level window decides, as before: %r"
      % food_counts(w_mx, LEAD, "Borin Stonehand"))
# In combat the game may hide the player's own maximum: the last one read goes out, never unknown
gbm = w_mx.g("Borin Stonehand")
gbm.HEALTH_SECRET = True
gbm.PR.RefreshOwnRows("maxima")
check(gbm.PR.OwnRow("maxima").value == "q4_0", "maxima: a secret maximum keeps the last one read: %r"
      % gbm.PR.OwnRow("maxima").value)
gbm.HEALTH_SECRET = None

# The fight row (Holger, 22 Dec 2026): a Rogue's weapon poison, hand by hand, and the stones a Warlock has already made,
# as the leader's client holds and shows them; nobody asks for it, it travels in every answer
_fp = party()
_fp[0].update(cls="PRIEST", new_rules=True)
_fp[1].update(cls="ROGUE", level=30, poison=(True, False))
_fp[2].update(addon=True, cls="WARLOCK", level=30)
wf = logged_in(World(_fp), LEAD, "Borin Stonehand", "Cira Moonwhisper")
gbf, gcf = wf.g("Borin Stonehand"), wf.g("Cira Moonwhisper")
for s_ in (16, 17):
    gbf.EQUIPPED[s_] = 25
gcf.ITEMS[5512], gcf.ITEMS[6265] = 1, 3                # a Healthstone and 3 Soul Shards
wf.check(LEAD)
POISON_KEY = "Consumables/Weapon poison"


def fight_row(world, name):
    return world.row(LEAD, name, "fight")[0]


def poison(main, off):
    """Borin's weapons with that poison on; what the leader's open panel then shows of it: the words and the colour"""
    gbf.POISON[0], gbf.POISON[1] = main, off
    wf.fire("Borin Stonehand", "UNIT_INVENTORY_CHANGED", "player"); wf.run(5)
    d = wf.open(LEAD, "Borin Stonehand")
    return d["rows"].get(POISON_KEY), wf.g(LEAD).PR.CheckGrade(wf.guid("Borin Stonehand"), "reagents")


r_ = fight_row(wf, "Borin Stonehand")
check(r_.known and r_.main is True and r_.off is False, "fight row: poison on the main hand alone, as the leader holds it: %r"
      % dict(r_.items()))
r_ = fight_row(wf, "Cira Moonwhisper")
check(r_.known and r_.healthstone is True and r_.soulstone is False,
      "fight row: the Warlock's Healthstone made, no Soulstone: %r" % dict(r_.items()))
check(not wf.g(LEAD).PR.HasRow(wf.guid(LEAD), "fight") and "B" not in fps_of(next(
          m for s_, m, _ in wf.sent if s_ == LEAD)),
      "fight row: a class readiness needs none of it for sends none")
check([poison(True, True), poison(True, False), poison(False, True), poison(False, False)]
      == [("Both weapons", "good"), ("Main hand only", "warn"), ("Off hand only", "warn"), ("None", "bad")],
      "weapon poison: the leader's open panel follows it, green on both weapons, orange on one, red on none")
check(any(v.rule == "weapon-poison" for v in wf.g(LEAD).PR.Violations(wf.guid("Borin Stonehand")).values()),
      "weapon poison: none on any weapon breaks its rule")
gbf.EQUIPPED[17] = None
check(poison(True, False) == ("Main hand", "good"), "weapon poison: one weapon with poison and an empty off hand is all there is")
gbf.EQUIPPED[17] = 25
gbf.POISON_SECRET = True
wf.fire("Borin Stonehand", "UNIT_INVENTORY_CHANGED", "player"); wf.run(5)
r_ = fight_row(wf, "Borin Stonehand")
check(r_.main is None and wf.g(LEAD).PR.CheckGrade(wf.guid("Borin Stonehand"), "reagents") is None,
      "weapon poison: an enchant the game hides is unknown, never none")
# The game's older function, and an AllSet that knows no fight row
_fo = party()
_fo[1].update(cls="ROGUE", level=30, poison=(False, True), old_enchant_api=True)
wo = World(_fo)
for s_ in (16, 17):
    wo.g("Borin Stonehand").EQUIPPED[s_] = 25
wo.check(LEAD)
r_ = fight_row(wo, "Borin Stonehand")
check(r_.main is False and r_.off is True, "weapon poison: read through the older GetWeaponEnchantInfo too: %r" % dict(r_.items()))
w_old = World([dict(_fo[0]), dict(_fo[1])])
w_old.clients["Borin Stonehand"].execute("for i = #PR.ITEMS, 1, -1 do if PR.ITEMS[i].name == 'fight' then "
                                         "table.remove(PR.ITEMS, i) end end; PR.IndexItems()")
w_old.check(LEAD)
_d = w_old.open(LEAD, "Borin Stonehand")
check(_d["rows"].get(POISON_KEY) == "Unknown, older AllSet" and w_old.g(LEAD).PR.Readiness(w_old.guid("Borin Stonehand")),
      "weapon poison: an older AllSet that sends no fight row: unknown, and still a readiness: %r" % _d["rows"].get(POISON_KEY))
