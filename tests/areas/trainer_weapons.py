"""The class trainer, weapon skills and slots a player can't use

Run alone: python tests/run_tests.py trainer_weapons   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

# 48. The class trainer (Holger, 4 Dec 2026): when each player last visited their class trainer, and the trainer spells
# they have the level for and haven't learned. Only the game's own data: the trainer window's list, kept at each visit,
# and the spellbook. The visit level travels inline; the spell list (spells) only on hover.
MAGE_BOOK = [("Fireball", "Rank 4"), ("Frostbolt", "Rank 3"), ("Arcane Intellect", "Rank 2"), ("Frost Armor", ""),
             ("Blizzard", "Rank 1", True)]            # Blizzard: a future spell the spellbook shows, not learned
MAGE_TRAINER = dict(services=[
    dict(name="Frost", kind="header", collapsed=True),
    dict(name="Frostbolt", rank="Rank 3", kind="used", level=14, cost=900),
    dict(name="Frostbolt", rank="Rank 4", kind="available", level=18, cost=1800, reqs=[("Frostbolt (Rank 3)", True)],
         icon=135846, id=7322),
    dict(name="Frost Nova", rank="Rank 1", kind="available", level=10, cost=400, icon=135848, id=122),
    dict(name="Ice Barrier", rank="Rank 2", kind="unavailable", level=20, cost=2000, reqs=[("Ice Barrier (Rank 1)", False)],
         id=13031),
    dict(name="Fire", kind="header"),
    dict(name="Fireball", rank="Rank 4", kind="used", level=18, cost=1800),
    dict(name="Fireball", rank="Rank 5", kind="unavailable", level=24, cost=5000, reqs=[("Fireball (Rank 4)", True)],
         icon=135812, id=8400),
    # no icon and no spell ID given (the game didn't say): its name and no icon travel
    dict(name="Blizzard", rank="Rank 1", kind="unavailable", level=20, cost=2000),
    dict(name="Frostbolt", rank="Rank 5", kind="unavailable", level=26, cost=6000, reqs=[("Frostbolt (Rank 4)", False)],
         id=8406),
])


def trainer_party():
    p = party()
    p[2].update(cls="MAGE", level=18, book=MAGE_BOOK, trainer=MAGE_TRAINER)
    p[0]["new_rules"] = True                # new spells are red, so not ready (red means not ready, 7 Dec 2026)
    return p


w48 = World(trainer_party())
for n_ in w48.clients:
    w48.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
w48.run(4)
C48 = "Cira Moonwhisper"
gc48, g48 = w48.g(C48), w48.g(LEAD)
check(gc48.PR.OwnRow("trainer").value == "x" and gc48.PR.OwnRow("spells").value == "x",
      "trainer: before a class trainer visit AllSet saw: not seen (x), and nothing unknown in the cache")
w48.check(LEAD)
check(fps_of([m for s_, m, _ in w48.sent if is_answer(m) and s_ == C48][-1]).get("trainer") == "x",
      "trainer: travels inline in the answer")
C = w48.guid(C48)
g48.PR.ShowDetailsPanel(C)
dp = w48.details(LEAD)
check(dp["groups"][1] == "Talents: Unspent talent points = None; Spells to learn = No trainer visit seen; "
      "Weapon skills = 0/4"
      and dp["bars"].get("Talents/Spells to learn") == (0, 1, (0.353, 0.333, 0.306)),
      "trainer: not seen at a class trainer yet: one row, Spells to learn, says so on an empty grey bar, no grade (Holger's pick A, 6 Dec "
      "2026: no Last class trainer visit row; 7 Dec 2026: the words instead of Unknown): %r" % dp["groups"][1])
# No visit seen is unknown (Holger's pick, 7 Dec 2026: Born ready needs every row to count): with every other check
# green the score stays at 99
cg48 = w48.clients[LEAD].eval("PR.CheckGrade(%r, 'spells')" % C)
w48.clients[LEAD].execute("_G.SAVED_CG = PR.CheckGrade; PR.CheckGrade = function(g, id) "
                          "if id == 'spells' then return _G.SAVED_CG(g, id) end return 'good' end; "
                          "_G.SAVED_LK = PR.Look; PR.Look = function() return 'installed' end")
born48 = w48.clients[LEAD].eval("PR.Readiness(%r)" % C)
w48.clients[LEAD].execute("PR.CheckGrade, PR.Look = _G.SAVED_CG, _G.SAVED_LK")
check(cg48 is None and born48 == 99,
      "trainer: no visit seen: unknown, and with every other check green the score is 99, not Born ready (%r, %r)"
      % (cg48, born48))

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
# Forever's list right after a filter changes (Holger's level 8 Druid, 7 Dec 2026): the new spells are there, their
# requirements not yet (the fake client gives none in that frame), so read at once every higher rank lost its rank and
# Ice Barrier's talent went unnoticed. AllSet turns the filters on, reads PR.TRAINER_READ_DELAY later, then puts them back.
gc48.TRAINER = trainer_table(w48.clients[C48], MAGE_TRAINER)
gc48.TRAINER_FILTER.unavailable = False
_at = saved(gc48, "trainer")[C].at
w48.now += 5
w48.fire(C48, "TRAINER_SHOW"); w48.run(0.2)
waiting48 = (gc48.TRAINER_FILTER.unavailable, saved(gc48, "trainer")[C].at == _at)
w48.run(0.6)
check(waiting48 == (True, True) and gc48.TRAINER_FILTER.unavailable is False and saved(gc48, "trainer")[C].at > _at
      and [s_.rank for s_ in saved(gc48, "trainer")[C].spells.values()] == ["Rank 4", "", "Rank 5", "", "Rank 5"],
      "trainer: a filter turned on: the list read %s s later, each rank from its requirement, the filter shown for that "
      "long and then put back: %r" % (gc48.PR.TRAINER_READ_DELAY, waiting48))
# The window closed before that: no visit, the filters back as the player had them
_at = saved(gc48, "trainer")[C].at
gc48.TRAINER_FILTER.unavailable = False
w48.now += 5
w48.fire(C48, "TRAINER_SHOW"); w48.run(0.2)
gc48.TRAINER = None
w48.run(1)
check(saved(gc48, "trainer")[C].at == _at and gc48.TRAINER_FILTER.unavailable is False,
      "trainer: the window closed before the read: the visit before stays, the filter is put back")
gc48.TRAINER = trainer_table(w48.clients[C48], MAGE_TRAINER)
# The read fails half way (review of item reading, 5 Dec 2026): before, the error left every filter on and every header
# open in the player's trainer window. Now the window goes back as the player left it, no error reaches the player and
# the visit kept before stays.
gc48.TRAINER = trainer_table(w48.clients[C48], MAGE_TRAINER)
gc48.TRAINER_FILTER.unavailable = False
w48.clients[C48].execute("""SAVED_COST = GetTrainerServiceCost
GetTrainerServiceCost = function() error("the game broke mid read") end""")
_at = saved(gc48, "trainer")[C].at
w48.fire(C48, "TRAINER_SHOW"); w48.run(2)
w48.clients[C48].execute("GetTrainerServiceCost = SAVED_COST")
check_all("trainer: a read that fails half way",
          filters_put_back=(gc48.TRAINER_FILTER.unavailable, gc48.TRAINER_FILTER.available) == (False, True),
          header_closed_again=gc48.TRAINER.services[1].collapsed is True,
          visit_before_kept=saved(gc48, "trainer")[C].at == _at)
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
check(gc48.PR.OwnRow("trainer").value == "2_18_-_0",
      "trainer: 2 spells the player has the level for and hasn't learned, none came in after the visit: %s"
      % gc48.PR.OwnRow("trainer").value)
check(gc48.PR.OwnRow("spells").value == "10:400:0:122,18:1800:4:7322",
      "trainer: the spells row, by level, each spell by its ID and rank number, no name: the same in every language "
      "(8 Dec 2026): %s" % gc48.PR.OwnRow("spells").value)
check(any(is_kind(m, "F") and fps_of(m).get("trainer") == "2_18_-_0" for s_, m, _ in w48.sent[start:] if s_ == C48),
      "trainer: the group hears the visit at once (F message)")
dp = w48.details(LEAD)
check(dp["groups"][1] == "Talents: Unspent talent points = None; Spells to learn = 2; Weapon skills = 0/4"
      and dp["bars"].get("Talents/Spells to learn") == (2, 10, (0.353, 0.333, 0.306)),
      "trainer: 2 to learn, none new: a grey bar, no grade (left on purpose), 2 of the 10 that fill it: %r %r"
      % (dp["groups"][1], dp["bars"].get("Talents/Spells to learn")))

# Learns Frost Nova at the trainer: one fewer
gc48.BOOK[len(MAGE_BOOK) + 1] = w48.clients[C48].table_from(["Frost Nova", "Rank 1"])
w48.fire(C48, "SPELLS_CHANGED"); w48.run(2.5)
# a quick item (Holger, 6 Dec 2026): right after the visit's F message, the leader still hears it within 3 s, not 30
check(gc48.PR.OwnRow("trainer").value == "1_18_-_0"
      and w48.g(LEAD).PR.RowFp(w48.guid(C48), "trainer") == "1_18_-_0",
      "trainer: a spell learned counts no more, and the leader knows within 3 s: %s" % gc48.PR.OwnRow("trainer").value)
w48.run(28.5)

# Four levels later without a visit: Blizzard (20) and Fireball 5 (24) came in after it: red
w48.member(C48)["level"] = 24
w48.sync_roster()
w48.fire(C48, "PLAYER_LEVEL_UP", 24); w48.run(31)
check(gc48.PR.OwnRow("trainer").value == "3_18_20_2",
      "trainer: 3 available, the lowest level after the visit 20, 2 came in after it: %s" % gc48.PR.OwnRow("trainer").value)
w48.check(LEAD)
dp = w48.details(LEAD)
check(dp["groups"][1] == "Talents: Unspent talent points = None; Spells to learn = 3, 2 new; Weapon skills = 0/4"
      and dp["bars"].get("Talents/Spells to learn") == (3, 10, (0.6, 0.17, 0.14)),
      "trainer: spells came in after the visit: \"3, 2 new\" on a red bar, 3 of the 10 that fill it (15 Dec 2026), the "
      "words say it, not the colour alone "
      "(Holger's pick A, 6 Dec 2026): %r %r" % (dp["groups"][1], dp["textColors"]))
check(not any(is_kind(m, "K", "spells") for _, m, _ in w48.sent), "trainer: a check never asks for the spell list")
# Red means not ready (test coverage audit, 9 Dec 2026: no test reached the rule's own result): the spells-to-learn
# rule breaks with the count the row says, and she is Not ready
v48 = g48.PR.Violation(C, "spells-to-learn")
check(v48 is not None and v48.new == 2 and w48.look(LEAD, C48) == "notready",
      "trainer: spells new since the visit break the spells-to-learn rule, 2 new, and she is Not ready: %r"
      % (v48 and v48.new))
# An AllSet from before 6 Dec 2026 sends no count of the new spells: the words still say it
g48.PR.PutRow(C, "trainer", "3_18_20", g48.PR.DecodeTrainer("3_18_20"), None, "network")
g48.PR.ShowDetailsPanel(C)
dp = w48.details(LEAD)
check(dp["groups"][1] == "Talents: Unspent talent points = None; Spells to learn = 3, new spells; Weapon skills = 0/4"
      and dp["bars"].get("Talents/Spells to learn") == (3, 10, (0.6, 0.17, 0.14)),
      "trainer: from an older AllSet without the count: \"3, new spells\" on a red bar: %r" % dp["groups"][1])
g48.PR.PutRow(C, "trainer", "3_18_20_2", g48.PR.DecodeTrainer("3_18_20_2"), None, "network")
g48.PR.ShowDetailsPanel(C)

# The tooltip on Spells to learn: the spells new since the visit in red, the ones left at the visit in grey, the cost
start = len(w48.sent)
t = w48.g(LEAD).DEBUG_HOVER("Talents/Spells to learn", 0, "AllSetDetailsPanel", True)
check(list(t.lines.values()) == ["Spells to learn", " ", "Last class trainer visit  Level 18", "Checking..."], "trainer: the tooltip until the list is here: %r"
      % list(t.lines.values()))
w48.run(2)
asked = kinds_sent(w48, start)
check([kind_letter(m) for m in asked] == ["K", "I"] and is_kind(asked[0], "K", "spells"),
      "trainer: the mouse on the row asks for that player's list alone, and it comes: %r" % asked)
lines = tip_now(w48, LEAD)
details = tip_details(g48)
colors = [tuple(round(x, 2) for x in c.values()) for c in g48.SHOWN_TIP().colors.values()]
Q = "|TInterface\\Icons\\INV_Misc_QuestionMark:16:16|t "
SILVER = "|TInterface\\MoneyFrame\\UI-SilverIcon:12:12:2:0|t"
# one hover (13 Dec 2026): the count on the title's badge, gold level headings ("Level 20, new"), the rank a small grey
# detail after the name (drawn in the room kept after it), the total apart
check(lines == ["Spells to learn  3, 2 new", " ", "Last class trainer visit  Level 18", " ", "Level 18",
                "|T135846:16:16|t Frostbolt          18" + SILVER, " ", "Level 20, new", Q + "Blizzard  20" + SILVER, " ",
                "Level 24, new", "|T135812:16:16|t Fireball          50" + SILVER, " ",
                "Total training cost  88" + SILVER] and details == ["Rank 4", "Rank 5"],
      "trainer: the tooltip (Holger's pick A, 5 Dec 2026; the visit's level first, his pick A, 6 Dec 2026): a header per level, a gap above each, "
      "a level that came in after the visit says so, each spell on one line with its icon and its cost in coins, a "
      "spell the trainer gave no icon for a question mark, then a gap and the cost in all: %r %r" % (lines, details))
check(len(colors) == 14 and colors[2][:3] == (1, 1, 1) and colors[4][:3] == (1, 0.82, 0)
      and colors[7][:3] == (1, 0.82, 0) and colors[5][:3] == (1, 1, 1) and colors[8][:3] == (1, 1, 1),
      "trainer: the visit line white, level headings gold (new ones too, the words say it), every spell white: %r"
      % colors)

# Paladin auras keep only their newest rank in the spellbook: a lower rank on the kept list counts as learned
gc48.BOOK[len(MAGE_BOOK) + 2] = w48.clients[C48].table_from(["Fireball", "Rank 6"])
w48.fire(C48, "SPELLS_CHANGED"); w48.run(31)
check(gc48.PR.OwnRow("trainer").value == "2_18_20_1", "trainer: a higher rank learned counts the lower one as learned: %s"
      % gc48.PR.OwnRow("trainer").value)

# The next visit: green again, the list now from this visit
gc48.TRAINER = trainer_table(w48.clients[C48], dict(services=[
    dict(name="Frostbolt", rank="Rank 4", kind="available", level=18, cost=1800, reqs=[("Frostbolt (Rank 3)", True)]),
    dict(name="Frostbolt", rank="Rank 5", kind="unavailable", level=26, cost=6000, reqs=[("Frostbolt (Rank 4)", False)])]))
w48.fire(C48, "TRAINER_SHOW"); w48.run(2)
check(gc48.PR.OwnRow("trainer").value == "1_24_-_0", "trainer: a new visit: Level 24, nothing after it: %s"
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
check(gc48.PR.OwnRow("spells").value == "18:1800:4:::Frostbolt,24:3000:3:::Arcane Intellect,24:3000:0:::Cone of Cold",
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
check(gc48.PR.OwnRow("trainer").value == "6_24_-_0", "trainer: Holger's Paladin trainer: 6 spells to learn, not 4: %s"
      % gc48.PR.OwnRow("trainer").value)
check(gc48.PR.OwnRow("spells").value == "12:1000:2:::Seal of the Crusader,16:1000:0:::Righteous Fury,"
      "20:1800:3:::Devotion Aura,20:1800:0:::Exorcism,22:2000:0:::Seal of Fury,22:2000:0:::Seal of Justice",
      "trainer: Holger's Paladin trainer: each rank from the requirement of the rank below: %s"
      % gc48.PR.OwnRow("spells").value)


# Units: encoding and decoding, ranks, money
dec = g48.PR.ITEM_BY_NAME.trainer.decode
check(dec("5_16_18_2").count == 5 and dec("5_16_18_2").visit == 16 and dec("5_16_18_2").new == 18
      and dec("5_16_18_2").newCount == 2 and dec("2_24_-_0").new is None and dec("2_24_-_0").newCount == 0
      and dec("5_16_18").new == 18 and dec("5_16_18").newCount is None and dec("5_16_18_").known is False
      and dec("x").known is False and dec("x").seen is False and dec("unknown").known is False
      and dec("unknown").seen is None, "trainer: the value decodes")
sp = g48.PR.ITEM_BY_NAME.spells.decode("18:1800:4:7322,24:5000:0:8400")
check(sp.known and [(x.level, x.cost, x.rank, x.id, x.name, x.icon) for x in sp.spells.values()]
      == [(18, 1800, 4, 7322, None, None), (24, 5000, 0, 8400, None, None)]
      and g48.PR.ITEM_BY_NAME.spells.decode("-").known and not g48.PR.ITEM_BY_NAME.spells.decode("x").known,
      "trainer: the spell list decodes: level, cost, rank number and spell ID, no name")
sp = g48.PR.ITEM_BY_NAME.spells.decode("18:1800:4:::Frostbolt,24:5000:0::135812:Fireball,26:6000:1:122")
check([(x.name, x.rank, x.icon, x.id) for x in sp.spells.values()]
      == [("Frostbolt", 4, None, None), ("Fireball", 0, 135812, None), (None, 1, None, 122)],
      "trainer: a spell without an ID (a visit saved before IDs were kept) decodes with its name and icon")
check([g48.PR.ITEM_BY_NAME.spells.decode(v).known for v in
       ("18:1800:Frostbolt:Rank 4:135846", "18:1800:4:7322:Frostbolt", "18:1800:4::135846", "abc")] == [False] * 4,
      "trainer: the old format (key x), an ID with a name, a spell with neither and junk decode as unknown")
check((g48.PR.RankNumber("Rank 12"), g48.PR.RankNumber("Rang 3"), g48.PR.RankNumber(""), g48.PR.RankNumber(None))
      == (12, 3, 0, 0), "trainer: rank numbers in any language")
GOLD, COPPER = "|TInterface\\MoneyFrame\\UI-GoldIcon:12:12:2:0|t", "|TInterface\\MoneyFrame\\UI-CopperIcon:12:12:2:0|t"
check([g48.PR.Money(c) for c in (0, 5, 120, 8800, 11400, 12960, 1000000)]
      == ["0" + COPPER, "5" + COPPER, "1" + SILVER + " 20" + COPPER, "88" + SILVER, "1" + GOLD + " 14" + SILVER,
          "1" + GOLD + " 29" + SILVER + " 60" + COPPER, "100" + GOLD],
      "trainer: money as the game counts it, with its coin icons, a coin left out at 0: %r"
      % [g48.PR.Money(c) for c in (0, 120, 12960)])

# 48b. Spells to learn in the viewer's language (Holger, 8 Dec 2026: his English client showed a German player's spells as
# "Ausweiden (Rang 2)" and "Entrinnen"): the row carries spell IDs and rank numbers, each client names them itself
def german_rogue_party():
    p = party()
    p[2].update(cls="ROGUE", level=8, locale="deDE", book=[("Ausweiden", "Rang 1"), ("Finsterer Stoß", "Rang 2")],
                trainer=dict(services=[
                    dict(name="Ausweiden", kind="available", level=8, cost=200, id=6760,
                         reqs=[("Ausweiden (Rang 1)", True)]),
                    dict(name="Entrinnen", kind="available", level=8, cost=200, id=5277)]))
    return p


wde = World(german_rogue_party())
for n_ in wde.clients:
    wde.fire(n_, "PLAYER_ENTERING_WORLD", True, False)
wde.run(4)
gde, gle = wde.g(C48), wde.g(LEAD)
gde.TRAINER = trainer_table(wde.clients[C48], german_rogue_party()[2]["trainer"])
wde.fire(C48, "TRAINER_SHOW"); wde.run(2)
check(gde.PR.OwnRow("spells").value == "8:200:2:6760,8:200:0:5277",
      "spells, mixed languages: a German client's row holds IDs and rank numbers, no German word: %s"
      % gde.PR.OwnRow("spells").value)
CDE = wde.guid(C48)
gle.SPELL_UNLOADED[5277] = True              # the English client hasn't loaded Evasion yet
loads = gle.SPELL_LOADS or 0
gle.PR.ShowDetailsPanel(CDE)
wde.details(LEAD)
gle.DEBUG_HOVER("Talents/Spells to learn", 0, "AllSetDetailsPanel", True)
wde.run(2)
SILVER = "|TInterface\\MoneyFrame\\UI-SilverIcon:12:12:2:0|t"
lines = tip_now(wde, LEAD)
check(lines[4:7] == ["Level 8", "|T132292:16:16|t Eviscerate          2" + SILVER, "|TInterface\\Icons\\INV_Misc_QuestionMark:16:16|t Loading...  2" + SILVER]
      and tip_details(gle) == ["Rank 2"]
      and (gle.SPELL_LOADS or 0) > loads,
      "spells, mixed languages: the English leader reads Eviscerate (Rank 2) in English, with its icon from his own "
      "game; a spell his game hasn't loaded is Loading..., a question mark, and is asked for: %r" % lines)
gle.SPELL_UNLOADED[5277] = None
wde.fire(LEAD, "SPELL_DATA_LOAD_RESULT", 5277, True); wde.run(1)
lines = tip_now(wde, LEAD)
check(lines[6] == "|T136205:16:16|t Evasion  2" + SILVER and not any("Ausweiden" in l or "Entrinnen" in l for l in lines),
      "spells, mixed languages: once loaded, Evasion by its English name; no German word anywhere: %r" % lines)
gde.PR.ShowDetailsPanel(gde.PR.myGUID)
wde.details(C48)
gde.DEBUG_HOVER("Talents/Spells to learn", 0, "AllSetDetailsPanel", True)
wde.run(1)
lines = tip_now(wde, C48)
check("|T132292:16:16|t Ausweiden          2" + SILVER in lines and "|T136205:16:16|t Entrinnen  2" + SILVER in lines
      and tip_details(gde) == ["Rang 2"],
      "spells, mixed languages: the German player's own panel names them in German, the rank in the game's own word: %r"
      % lines)
# A visit saved before spell IDs were kept: the owner's name until the next visit, the rank in AllSet's words
visit_ = gde.PR.Setting("trainer")[gde.PR.myGUID]
for s_ in visit_.spells.values():
    s_.id = None
gde.PR.RefreshOwnRows("spells")
check(gde.PR.OwnRow("spells").value == "8:200:2:::Ausweiden,8:200:0:::Entrinnen",
      "spells, a visit saved before IDs: the owner's names travel: %s" % gde.PR.OwnRow("spells").value)
dsp = gle.PR.ITEM_BY_NAME.spells.decode(gde.PR.OwnRow("spells").value)
gle.PR.PutRow(CDE, "spells", "fpold1", dsp, None, "network")
lines = tip_now(wde, LEAD)
check(lines[5].endswith("Ausweiden          2" + SILVER) and tip_details(gle) == ["Rank 2"],
      "spells, a visit saved before IDs: the name as sent, the rank from its number: %r" % lines)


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
check(dp49["rows"]["Talents/Weapon skills"] == "5/14" and dp49["bars"]["Talents/Weapon skills"] == (5, 14, (0.38, 0.56, 0.22)),
      "weapons: a Warrior with 5 of 14 weapons: a green bar, never yellow or red: %r %r"
      % (dp49["rows"].get("Talents/Weapon skills"), dp49["bars"].get("Talents/Weapon skills")))
t49 = w49.hover(LEAD, "Talents/Weapon skills", 0)
# one hover (13 Dec 2026): the count on the badge, each master a gold heading, rows not indented, "Already learned",
# the total apart
check(t49 is not None and t49[0] == ["Weapon skills  5/14", " ", "Buliwyf Stonehand, Ironforge", "One-Handed Axes  10" + SILVER,
                                     "Two-Handed Axes  10" + SILVER, "Two-Handed Maces  10" + SILVER, "Fist Weapons  10" + SILVER,
                                     "Guns  10" + SILVER, " ", "Woo Ping, Stormwind", "Polearms  1" + GOLD, "Staves  10" + SILVER,
                                     "Crossbows  10" + SILVER, " ", "Bixi Wobblebonk, Ironforge", "Thrown  10" + SILVER, " ",
                                     "Already learned", "One-Handed Maces", "One-Handed Swords", "Two-Handed Swords",
                                     "Daggers", "Bows", " ", "Total training cost  1" + GOLD + " 80" + SILVER],
      "weapons: the tooltip, the fewest weapon masters of the faction, then the learned ones and the cost: %r" % (t49 and t49[0],))
w49.open(LEAD, LEAD)
dp49 = w49.details(LEAD)
check(dp49["rows"]["Talents/Weapon skills"] == "7/7" and dp49["bars"]["Talents/Weapon skills"] == (7, 7, (0.38, 0.56, 0.22)),
      "weapons: every weapon of the class learned: a full green bar: %r" % dp49["rows"].get("Talents/Weapon skills"))
t49 = w49.hover(LEAD, "Talents/Weapon skills", 0)
check(t49 is not None and t49[0] == ["Weapon skills  7/7", " ", "Already learned", "One-Handed Axes", "Two-Handed Axes",
                                     "One-Handed Maces", "Two-Handed Maces", "One-Handed Swords",
                                     "Two-Handed Swords", "Polearms"],
      "weapons: all learned: the tooltip lists them, no cost: %r" % (t49 and t49[0],))
w49.open(LEAD, "Cira Moonwhisper")
dp49 = w49.details(LEAD)
check(dp49["rows"]["Talents/Weapon skills"] == "2/5",
      "weapons: a skill the class's list doesn't have (Druid Polearms) isn't counted: %r" % dp49["rows"].get("Talents/Weapon skills"))
t49 = w49.hover(LEAD, "Talents/Weapon skills", 0)
check(t49 is not None and not any(l.startswith("Polearms  ") for l in t49[0]), "weapons: and isn't offered either: %r" % (t49 and t49[0],))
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
check(t49 is not None and "Polearms  Level 20" in t49[0],
      "weapons: below level 20, Polearms says the level it needs: %r" % (t49 and t49[0],))
w49c = World([dict(m_, spells=[], no_spellbook=True) if m_["name"] == B49 else m_ for m_ in weapons_party()])
check(w49c.g(B49).PR.OwnRow("weaponSkills").value == "unknown-api", "weapons: without the spellbook API: unknown-api")
w49c.slash(LEAD, ""); w49c.run(10)
w49c.open(LEAD, B49)
check(w49c.details(LEAD)["rows"]["Talents/Weapon skills"] == "Unknown, the game didn't say",
      "weapons: the game didn't say: %r" % w49c.details(LEAD)["rows"].get("Talents/Weapon skills"))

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
check([unusable("WARRIOR", "gun"), unusable("PRIEST", "wnd"), unusable("WARRIOR", "shd", 17),
       unusable("WARRIOR", "", 18, True), unusable("WARRIOR", "", 18, False, True)] == [None] * 5,
      "unusable: not with a ranged skill, not the off hand with Shield, not with a Pawn upgrade, not without the row")
# The off hand (Holger, 7 Dec 2026): a Rogue, Hunter, Warrior, Paladin or Shaman fills it only with a shield or a second
# weapon, so without Shield or Dual Wield it is unusable (a Rogue learns Dual Wield at 10, a Hunter at 20); the other
# classes hold off-hand items without a skill
check([unusable("ROGUE", "dag", 17), unusable("HUNTER", "bow", 17), unusable("WARRIOR", "", 17),
       unusable("PALADIN", "", 17), unusable("SHAMAN", "", 17), unusable("ROGUE", "dw", 17), unusable("HUNTER", "dw", 17),
       unusable("WARRIOR", "dw", 17), unusable("PRIEST", "", 17), unusable("MAGE", "", 17), unusable("DRUID", "", 17)]
      == ["Dual Wield", "Dual Wield", "Shield,Dual Wield", "Shield", "Shield", None, None, None, None, None, None],
      "unusable: the off hand without Shield or Dual Wield for the classes that need one, never for the others")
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
check(t50 is not None and t50[0] == ["Ranged", " ", "No weapon skill for it", "Bows, Crossbows, Guns, Thrown: not learned"]
      and t50[1][2] == (1, 1, 1) and t50[1][3] == (0.5, 0.5, 0.5),
      "unusable: the tooltip names what the Warrior could learn: %r" % (t50,))
check(not w50.g(LEAD).PR.FillableSlot(w50.guid(B49), 18), "unusable: and it doesn't count in Condition")
w50.open(LEAD, LEAD)
w50.details(LEAD)
t50 = w50.hover(LEAD, "Equipment/", -18)
check(t50 is not None and t50[0] == ["Ranged", " ", "No weapon skill for it", "Paladin: none to learn"],
      "unusable: a Paladin has none to learn: %r" % (t50,))
w50.open(LEAD, "Cira Moonwhisper")
check(w50.details(LEAD)["doll"][18]["dashed"], "unusable: a Druid's empty Ranged slot too")
w49.open(LEAD, B49)
check(not w49.details(LEAD)["doll"][18]["dashed"], "unusable: a Warrior with Bows: an ordinary empty slot")

# Higher ranks without a rank (Holger's level 22 Paladin's saved visit, 7 Dec 2026): Forever's trainer gave Exorcism at
# 20, 36 and 44, Seal of Fury at 10, 26, 34, 42 and 50 and Turn Undead at 24, 38 and 52 with no requirement of the rank
# below, so each without a rank. The spellbook names every rank alike: once the first was learned, every later one
# counted as learned and never came in as new.
P51 = "Thorlas Verringtan"
w51 = World([dict(name=P51, cls="PALADIN", addon=True, level=22, book=[("Seal of the Crusader", "Rank 1")])])
w51.run(3)
g51, l51 = w51.g(P51), w51.clients[P51]
TRAINER51 = dict(services=[
    dict(name="Seal of the Crusader", rank="Rank 2", kind="available", level=12, cost=720,
         reqs=[("Seal of the Crusader (Rank 1)", True)]),
    dict(name="Exorcism", kind="available", level=20, cost=2790),
    dict(name="Seal of Justice", kind="available", level=22, cost=3060),
    dict(name="Turn Undead", kind="unavailable", level=24, cost=4320),
    dict(name="Exorcism", kind="unavailable", level=36, cost=9000),
    dict(name="Turn Undead", kind="unavailable", level=38, cost=10000),
    dict(name="Exorcism", kind="unavailable", level=44, cost=12000)])
g51.TRAINER = trainer_table(l51, TRAINER51)
w51.fire(P51, "TRAINER_SHOW"); w51.run(2)
check(g51.PR.OwnRow("trainer").value == "3_22_-_0" and g51.PR.OwnRow("spells").value
      == "12:720:2:::Seal of the Crusader,20:2790:0:::Exorcism,22:3060:0:::Seal of Justice",
      "trainer, ranks without a rank: Holger's visit at 22: Seal of the Crusader 2, Exorcism and Seal of Justice to "
      "learn: %s %s"
      % (g51.PR.OwnRow("trainer").value, g51.PR.OwnRow("spells").value))
# Learns Exorcism at that visit: the first rank counts as learned, by the spellbook's word
g51.BOOK[2] = l51.table_from(["Exorcism", ""])
w51.fire(P51, "SPELLS_CHANGED"); w51.run(31)
check(g51.PR.OwnRow("trainer").value == "2_22_-_0", "trainer, ranks without a rank: Exorcism learned at the visit: %s"
      % g51.PR.OwnRow("trainer").value)
# Level 36 with no visit since: Turn Undead (24) and the second Exorcism (36) came in, Turn Undead's second rank not yet
w51.member(P51)["level"] = 36
w51.sync_roster()
w51.fire(P51, "PLAYER_LEVEL_UP", 36); w51.run(31)
check(g51.PR.OwnRow("trainer").value == "4_22_24_2",
      "trainer, ranks without a rank: Exorcism at 36 comes in as new though the spellbook has Exorcism (before 202-alpha "
      "it counted as learned, \"3_22_24_1\"): %s" % g51.PR.OwnRow("trainer").value)
check(g51.PR.OwnRow("spells").value == "12:720:2:::Seal of the Crusader,22:3060:0:::Seal of Justice,24:4320:0:::Turn Undead,"
      "36:9000:0:::Exorcism",
      "trainer, ranks without a rank: the list: %s" % g51.PR.OwnRow("spells").value)
# Learns Turn Undead: its first rank goes, the second (38) is still to come
g51.BOOK[3] = l51.table_from(["Turn Undead", ""])
w51.fire(P51, "SPELLS_CHANGED"); w51.run(31)
check(g51.PR.OwnRow("trainer").value == "3_22_36_1", "trainer, ranks without a rank: Turn Undead learned: %s"
      % g51.PR.OwnRow("trainer").value)
# The next visit, at 36 with the first ranks in the spellbook: the trainer lists the higher ranks alone, and they are
# kept (Turn Undead at 38 too, listed once)
g51.TRAINER = trainer_table(l51, dict(services=[
    dict(name="Seal of Justice", kind="available", level=22, cost=3060),
    dict(name="Exorcism", kind="available", level=36, cost=9000),
    dict(name="Turn Undead", kind="unavailable", level=38, cost=10000),
    dict(name="Exorcism", kind="unavailable", level=44, cost=12000)]))
w51.fire(P51, "TRAINER_SHOW"); w51.run(2)
kept51 = [(s_.name, s_.level, s_.higher) for s_ in saved(g51, "trainer")[w51.guid(P51)].spells.values()]
check(kept51 == [("Seal of Justice", 22, None), ("Exorcism", 36, True), ("Turn Undead", 38, True), ("Exorcism", 44, True)],
      "trainer, ranks without a rank: at the trainer, a spell without a rank that the spellbook has is a higher rank, "
      "kept and marked: %r" % kept51)
# Level 44: the third Exorcism came in after the visit (it counted as learned before)
w51.member(P51)["level"] = 44
w51.sync_roster()
w51.fire(P51, "PLAYER_LEVEL_UP", 44); w51.run(31)
check(g51.PR.OwnRow("trainer").value == "3_36_38_2",
      "trainer, ranks without a rank: Seal of Justice still to learn, Turn Undead at 38 and Exorcism at 44 new; "
      "Exorcism at 36, at or below the visit's level, judged by the spellbook (it may have been bought at that visit): %s"
      % g51.PR.OwnRow("trainer").value)
