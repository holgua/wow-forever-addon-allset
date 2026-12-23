# What the bosses drop, compared with its sources (scripts/drops.py; Holger, 23 Dec 2026): what it reads out of saved
# answers of wago.tools, Wowhead and Questie, and every kind of difference it tells by name. No network here.
# Run by run_tests.py, which defines check(), check_eq() and REPO.
import contextlib as _cl
import io as _io
import json as _json
import sys as _sys
import tempfile as _tf

_sys.path.insert(0, os.path.join(REPO, "scripts"))
import drops as _dr  # noqa: E402

# Wowhead's tooltips as they came on 23 Dec 2026, shortened
BARB = {"name": "Cruel Barb", "quality": 3, "tooltip": '<b class="q3">Cruel Barb</b><!--bo--><br>Binds when picked up<!--ue-->'
        '<div class="whtt-sellprice">Sell Price: <span class="moneysilver">28</span></div><div class="whtt-extra whtt-droppedby">'
        'Dropped by: Edwin VanCleef</div><div class="whtt-extra whtt-dropchance">Drop Chance: 20.53%</div>'}
RING = {"name": "Runed Ring", "quality": 3, "tooltip": '<b class="q3">Runed Ring</b><br>Binds when equipped<br>Unique-Equipped'}
check_eq(_dr.tooltip(BARB), {"name": "Cruel Barb", "quality": 3, "bound": True, "boss": "Edwin VanCleef", "chance": 20.53},
         "drops: a tooltip's quality, boss and chance")
check_eq(_dr.tooltip(RING), {"name": "Runed Ring", "quality": 3, "bound": False, "boss": None, "chance": None},
         "drops: a tooltip that names no boss")
check(_dr.tooltip({}) is None and _dr.tooltip({"error": "Entity not found"}) is None, "drops: no such item, no tooltip")

ITEMS = "ID,ClassID,InventoryType\n" + "\n".join(("1,2,21", "2,4,4", "3,4,19", "4,4,0", "5,0,1", "6,4,12", "7,4,5", "8,4,5"))
SPARSE = "ID,OverallQualityID\n6,4\n7,2\n8,3\n"
check_eq(_dr.wearable(ITEMS, SPARSE), [1, 6, 8],
         "drops: asks for weapons and armor, no shirt, tabard or green item; a quality the table doesn't have is asked for")

QUESTIE_ITEMS = """[25] = {'Worn Shortsword',nil,nil,nil,nil,nil,nil,nil,2,1,0,2,7},
[5191] = {'Cruel Barb',{639},nil,nil,nil,nil,nil,nil,24,19,0,2,7},
[7230] = {'Smite\\'s Mighty Hammer',{646,647},nil,nil,nil,nil,nil,nil,23,18,0,2,5},
[10399] = {'Blackened Defias Armor',{639},nil,nil,nil,nil,nil,nil,24,19,0,4,2},
"""
QUESTIE_FIXES = """    return {
        [7230] = { -- Smite's Mighty Hammer
            [itemKeys.npcDrops_add] = {1, 2},
            [itemKeys.npcDrops_remove] = {647},
        },
        [10399] = { -- Blackened Defias Armor
            [itemKeys.npcDrops] = {},
        },
        [273289] = { -- Ogre Loincloth
            [itemKeys.name] = "Ogre Loincloth",
            [itemKeys.npcDrops] = {644},
        },
"""
check_eq(_dr.questie(QUESTIE_ITEMS, QUESTIE_FIXES), {5191: {639}, 7230: {1, 2, 646}, 10399: set(), 273289: {644}},
         "drops: Questie's droppers by NPC ID, with its corrections put over them")
check_eq(_dr.questie(QUESTIE_ITEMS, QUESTIE_FIXES, "        [5191] = {\n            [itemKeys.npcDrops_add] = {7},\n        },\n")[5191],
         {639, 7}, "drops: one set of Questie's corrections after the other")


def _boss(npc, *drops, **more):
    return dict(npc=npc, level=20, adds=0, drops=[list(d) for d in drops], **more)


def _tip(name, boss=None, chance=None, quality=3, bound=True):
    return {"name": name, "quality": quality, "bound": bound, "boss": boss, "chance": chance}


FACTS = {"dungeons": [{"id": "mines", "bosses": [_boss(639, (1, 20.7), (2, 20.2), (3, None)), _boss([5, 6]),
                                                 _boss(10813, (9, None))]},
                      {"id": "keep", "bosses": [_boss(7), _boss(8)]}]}
NAMES = {"dungeon": {"mines": "The Mines", "keep": "The Keep"}, "item": {"1": "Barb", "2": "Cape", "3": "Old Boots", "9": "Shear"},
         "npc": {"639": "VanCleef", "5": "Weaver", "6": "Dreamscythe", "10813": "Balnazzar", "7": "Captain", "8": "Captain"}}
AS_IS = {1: _tip("Barb", "VanCleef", 20.53), 2: _tip("Cape", "VanCleef", 20.4), 3: _tip("Old Boots", "Somebody Else", 50),
         9: _tip("Shear")}


def _lines(tips, droppers=None, facts=FACTS):
    return _dr.compare(facts, NAMES, {**AS_IS, **tips}, droppers or {})[0]


check_eq(_lines({}), [], "drops: chances that moved by less than a point are no difference")
check_eq(_dr.compare(FACTS, NAMES, AS_IS, {})[1], ["The Mines: VanCleef drops Old Boots (3): Wowhead names Somebody Else",
                                                  "The Mines: Balnazzar drops Shear (9): nobody is named"],
         "drops: a drop no source confirms stays and is listed, with who the tooltip names")
check_eq(_lines({1: _tip("Barb", "VanCleef", 25.1)}), ["The Mines: VanCleef drops Barb (1): 21% \u2192 25%"],
         "drops: a chance that moved, by name")
check_eq(_lines({4: _tip("Shirt", "VanCleef", 0.15, quality=4)}), ["The Mines: VanCleef drops Shirt (4): new, 0.1%"],
         "drops: a new drop with its chance")
check_eq(_lines({4: _tip("Vest", "VanCleef", 19, quality=2), 5: _tip("Troll Blade", "VanCleef", 0.02, bound=False)}), [],
         "drops: no green item, and no world drop he had once")
check_eq(_lines({4: _tip("Belt", "VanCleef", 15.1, bound=False)}), ["The Mines: VanCleef drops Belt (4): new, 15%"],
         "drops: an item that isn't bound counts when he drops it often")
check_eq(_lines({4: _tip("Helm"), 5: _tip("World Blade", bound=False)}, {4: {639, 6}, 5: {639}}),
         ["The Mines: VanCleef drops Helm (4): new, chance not known",
          "The Mines: Weaver and Dreamscythe drops Helm (4): new, chance not known"],
         "drops: an item several bosses share comes from Questie, for either of a pair, without world drops")
check_eq(_lines({4: _tip("Ring", "Captain", 30)}, {4: {8, 99}}), ["The Keep: Captain drops Ring (4): new, 30%"],
         "drops: of two bosses with one name, the one Questie lists")
check_eq(_lines({9: _tip("Shear", "Grand Crusader Dathrohan", 17.7)}),
         ["The Mines: Balnazzar drops Shear (9): chance not known \u2192 18%"],
         "drops: a boss who fights under another name first")
check_eq({n for n in _dr.ONE_FIGHT.values()} - {i for _, _, ids in _dr.bosses(_dr.dungeons.load()[0]) for i in ids}, set(),
         "drops: every partner in a fight belongs to a boss of the central file")
check_eq(_lines({2: _tip("Cloak", "VanCleef", 20.4)}), ["item 2 is called Cloak, not Cape"], "drops: another name for an item")
check_eq(_lines({3: _tip("Old Boots", quality=4)}), ["The Mines: VanCleef: the drops aren't in order (purple before blue, then by chance)"],
         "drops: a list out of order")
check_eq(_dr.in_order([[1, 5], [2, None], [3, 40.0], [4, 0.2]], {1: _tip("a"), 2: _tip("b"), 3: _tip("c"), 4: _tip("d", quality=4)}),
         [[4, 0.2], [3, 40.0], [1, 5], [2, None]], "drops: purple before blue, then by chance, not known last")

_out = _io.StringIO()
with _cl.redirect_stdout(_out):
    _codes = [_dr.main([os.path.join(REPO, "answers")]), _dr.main(["a", "b"])]
check(_codes == [2, 2] and "never go into the repository" in _out.getvalue() and not os.path.exists(os.path.join(REPO, "answers")),
      "drops: no answers kept inside the repository", _out.getvalue()[:200])


# Asking, with a stand-in for the network
def _ask(items, answer, folder):
    asked, was = [], (_dr.fetch, _dr.PAUSE, _dr.AT_ONCE)

    def fetch(url):
        asked.append(int(url.rsplit("/", 1)[1]))
        return answer(asked[-1])
    _dr.fetch, _dr.PAUSE, _dr.AT_ONCE = fetch, 0, 1
    try:
        return _dr.ask(items, folder) + (asked,)
    finally:
        _dr.fetch, _dr.PAUSE, _dr.AT_ONCE = was


def _down(item):
    raise OSError("no route")


with _tf.TemporaryDirectory() as _tmp:
    _tips, _failed, _asked = _ask([5191, 7], lambda i: _json.dumps(BARB) if i == 5191 else None, _tmp)
    check(list(_tips) == [5191] and _failed == [] and _asked == [5191, 7], "drops: asks for every item, one that isn't there is left out",
          (_tips, _failed, _asked))
    _tips, _failed, _asked = _ask([5191, 7, 8], lambda i: _json.dumps(RING), _tmp)
    check(_asked == [8] and _tips[5191]["name"] == "Cruel Barb", "drops: an answer of today isn't asked for again", _asked)
    _tips, _failed, _asked = _ask(range(100, 200), _down, _tmp)
    check(len(_failed) == len(_asked) == _dr.GIVE_UP and _tips == {}, "drops: a source that is down is left alone soon", len(_asked))
