"""Decoders: every item's decoder on rows from other players' AllSets, broken ones too

Run alone: python tests/run_tests.py decoders   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

# 90. Every row a decoder reads came over the network from another player's AllSet: an older or newer one, one cut
# short, one mixed up. No row may make a decoder error, and each decoder hands back the shape its comment promises
# (a table; a number or nil for unspentTalentPoints). The rows mutated are real ones, read by the simulated clients
# below, and the examples in Items.lua's comments.
wd = World(bag_party() + [dict(name="Fen Ashwood", cls="WARLOCK", addon=True, level=30)])
wd.fire(LEAD, "PLAYER_ENTERING_WORLD", True, False)
wd.run(4)
wd.slash(LEAD, ""); wd.run(4)

FUZZ = r"""
local seeds = SEEDS_ARG
local ALPHABET = "0123456789abcdefxz?-_,:;/=.>!|LOVMDBE "
local rng = 12345
local function R(n) rng = (rng * 1103515245 + 12345) % 2147483648; return rng % n + 1 end
local function Random(len)
    local t = {}
    for i = 1, len do local k = R(#ALPHABET); t[i] = ALPHABET:sub(k, k) end
    return table.concat(t)
end
local function Mutations(s)
    local out = { s, "", "unknown", "unknown-api", "unknown-secret", "unknown-newer", "-", "x", "?", "0" }
    for i = 0, #s do out[#out + 1] = s:sub(1, i) end                                          -- cut short anywhere
    for i = 1, #s do out[#out + 1] = s:sub(1, i - 1) .. s:sub(i + 1) end                      -- one character lost
    for _ = 1, 60 do
        local i = R(#s + 1) - 1
        out[#out + 1] = s:sub(1, i) .. Random(R(4)) .. s:sub(i + 1)                           -- characters added
    end
    out[#out + 1] = s .. "," .. s; out[#out + 1] = s .. "/" .. s                              -- twice over
    out[#out + 1] = s:gsub("%d+", "99999999999999999999")                                     -- huge numbers
    out[#out + 1] = s:gsub("%d", "-")
    return out
end
local failures, tried = {}, 0
for _, item in ipairs(PR.ITEMS) do
    local list = { PR.OwnRow(item.name).value or "" }
    for _, s in ipairs(seeds[item.name] or {}) do list[#list + 1] = s end
    for _ = 1, 200 do list[#list + 1] = Random(R(40)) end
    for _, seed in ipairs(list) do
        for _, s in ipairs(Mutations(seed)) do
            tried = tried + 1
            local ok, value = pcall(PR.DecodeRow, item, s)
            local shape = item.name == "unspentTalentPoints" and (value == nil or type(value) == "number")
                or type(value) == "table"
            if not (ok and shape) and #failures < 10 then
                failures[#failures + 1] = item.name .. " " .. string.format("%q", s) .. ": " .. tostring(value)
            end
        end
    end
end
return tried, table.concat(failures, "\n")
"""
SEEDS = {
    "addons": ["DBM-Core:L=10.2.21:Deadly Boss Mods,DBM-StatusBarTimers:L>1,Ace3:L!,Questie:L=9.5.1"],
    "space": ["8/30,1.1:4/24,1.11:18/18", "8/30,?:4/24"],
    "language": ["deDE", "enUS"],
    "questCounts": ["176:6/10.2/8,214:0/1,9:"],
    "questPage": ["153^Bring 10~s bandanas.^The Defias~nwear them.^10.Red Leather Bandana*8.Defias slain^2000.1*2001.1^3000.2^1450^120",
                  "153^^^^^^0^0"],
    "equipment": ["1:16846:24:45/50,11:9533:22:-,16:12345:31:80/80", "1:?:?:?"],
    "reagents": ["1_14", "1_-", "2_5"],
    "food": ["5,20,40,3,2", "10,30,-,2,-"],
    "petFood": ["40", "-"],
    "bagList": ["0:0:2/16,1:4245:2/14,5:22250:4/12:1.11", "1:?:2/14:?"],
    "bagContents": ["0:0:16=4542x8,,2589x20,15210s1203/5:22250:6:1.11=765x4", "0:0:4=?,,?",
                    "0:0:16=2632,4542x8,,15210s1203/1:4245:14=2632/+0.1:12920,0.4:5.6,1.1:12729"],
    "foodList": ["4542:8:f,3220:4:bf,1205:6:d,4540:20:f:l,929:2:h:32,118:5:h:w8,5512:1:h:s"],
    "pawn": ["0", "-", "2u9r"],
    "trainer": ["5_16_18", "2_24_-", "x"],
    "spells": ["18:1800:4:7322,24:5000:5:8400", "24:5000:0::135812:Fireball", "-", "x"],
    "weaponSkills": ["2u9r", "0"],
    "talents": ["5:135920:790.11650:Holy=015013cj,1035o6>21,2110abc/0:1:790.11657:Prot=", "unknown-api"],
    "questList": ["o176.18@1436,r5921.16:c11,o1102.26:p185,o12.?:p,t65.17.1796428860", "o1.2:c99,o3.4:x"],
    "questsDone": ["65,176,214", ""],
}
# Run once, on the leader's client: the other clients' own rows (a warlock's, a bag party's) join the seeds. The
# decoders are the same code on every client, so running the same random rows on three clients tried nothing new.
for who in ("Borin Stonehand", "Fen Ashwood"):
    pr_ = wd.g(who).PR
    for i in range(1, len(pr_.ITEMS) + 1):
        name = pr_.ITEMS[i].name
        own = pr_.OwnRow(name)
        if own and isinstance(own.value, str):
            SEEDS.setdefault(name, []).append(own.value)
lua_ = wd.clients[LEAD]
lua_.globals().SEEDS_ARG = lua_.table_from({k: lua_.table_from(v) for k, v in SEEDS.items()})
tried, failures = lua_.execute(FUZZ)
check(tried > 10000, "decoders: thousands of rows tried", "%d tried" % tried)
check(failures == "", "decoders: no row from the network makes a decoder error, each hands back its shape", failures)

# Every text in a decoded row is plain words: the game draws "|" codes (a colour, a texture of any size, a link) wherever
# AllSet shows a text, so none a changed AllSet sends may come through, nor a control character but a page's line break
CODES = r"""
local codes = { "|cffff0000red|r", "|TInterface\\Icons\\x:99|t", "|Hplayer:x|hlink|h", "|Kq1|k", "|cnRED_FONT_COLOR:x|r",
                "|A:atlas:9:9|a", "|", "||", "|c|cffffffffffffffff", "\1", "\n", "~pcffff0000x~pr", "~pTx~pt", "~p" }
local bad, tried = {}, 0
local function Walk(v, item, s)
    if type(v) == "table" then for k, x in pairs(v) do Walk(k, item, s); Walk(x, item, s) end
    elseif type(v) == "string" and (item ~= "questPage" and v:find("[|%c]") or v:gsub("\n", ""):find("[|%c]")) then
        if #bad < 10 then bad[#bad + 1] = item .. " " .. string.format("%q", s) .. ": " .. string.format("%q", v) end
    end
end
for _, item in ipairs(PR.ITEMS) do
    for _, seed in ipairs(SEEDS_ARG[item.name] or {}) do
        for at = 0, math.min(#seed, 200) do
            for _, code in ipairs(codes) do
                local s = seed:sub(1, at) .. code .. seed:sub(at + 1)
                tried = tried + 1
                Walk((PR.DecodeRow(item, s)), item.name, s)
            end
        end
    end
end
return tried, table.concat(bad, "\n")
"""
tried, coded = lua_.execute(CODES)
check(tried > 5000, "decoders: thousands of rows with game codes tried", "%d tried" % tried)
check(coded == "", "decoders: no game code and no control character comes out of another player's row", coded)
_bags = wd.g(LEAD).PR.DecodeBagContents("0:0:16=4542x8/1:4245:999999999=2589/2:4245:14=/2:4245:14=/77:4245:14=/5:22250:100=")
check_eq([(b.bag, b.total) for b in _bags.bags.values()], [(0, 16), (2, 14), (5, 100)],
         "decoders: a bag number or size the game doesn't have, or a bag twice, makes no slots in the bag window")
_safe = wd.g(LEAD).PR.SafeText
check_eq([_safe(t) for t in ("Plain, words: 1.2", "|cffff0000Red|r |Hitem:1|h[Link]|h", "a|TInterface\\x:99|tb||c", "one\ntwo|nthree")],
         ["Plain, words: 1.2", "Red [Link]", "abc", "one two three"], "SafeText: the words stay, the codes go")

# Every number in a decoded row is one the game's functions take: they raise an error on an ID above 2147483647
NUMBERS = r"""
local bad, tried = {}, 0
local function Walk(v, item, s)
    if type(v) == "table" then for k, x in pairs(v) do Walk(k, item, s); Walk(x, item, s) end
    elseif type(v) == "number" and not (v >= -2147483647 and v <= 2147483647) then
        if #bad < 10 then bad[#bad + 1] = item .. " " .. s .. ": " .. v end
    end
end
for _, item in ipairs(PR.ITEMS) do
    for _, seed in ipairs(SEEDS_ARG[item.name] or {}) do
        for at in seed:gmatch("()%w+") do
            for _, n in ipairs({ "2147483648", "99999999999999999999", ("9"):rep(400), "zzzzzzzzzzzz" }) do
                local s = seed:sub(1, at - 1) .. n .. seed:sub(at):gsub("^%w+", "")
                tried = tried + 1
                Walk((PR.DecodeRow(item, s)), item.name, s)
            end
        end
    end
end
return tried, table.concat(bad, "\n")
"""
tried, wrong = lua_.execute(NUMBERS)
check(tried > 1000, "decoders: rows with numbers the game doesn't have tried", "%d tried" % tried)
check(wrong == "", "decoders: no number the game doesn't have comes out of another player's row", wrong)

# As many entries as a row can carry: the windows make a line or a frame for each, so a list ends where the game's does
_pr = wd.g(LEAD).PR
_list = _pr.DecodeQuestList(",".join("o%d.10" % i for i in range(1, 1001)))
check_eq((len(_list.open), _list.open[1].id, _list.open[100].id), (100, 1, 100), "decoders: a quest list ends at 100 quests")
_trees = _pr.DecodeTalents("/".join("1::1.1:Arms=" + ",".join(["00115k"] * 300) for _ in range(9))).trees
check_eq((len(_trees), len(_trees[1].talents)), (4, 100), "decoders: at most 4 talent trees of 100 talents")
_page = _pr.DecodeQuestPage("^".join(["7", "", "", "*".join(["1.x"] * 300), "*".join(["5.1"] * 300), "*".join(["6.1"] * 300), "0", "0"]))
check_eq((len(_page.objectives), len(_page.choices), len(_page.rewards)), (40, 40, 40),
         "decoders: a quest page ends at 40 objectives and 40 rewards")
_objs = _pr.DecodeQuestCounts("7:2000000000/1.3/10").quests[7]
check_eq([(o.have, o.need) for o in _objs.values()], [(1, 1), (3, 10)], "decoders: a quest's count is never above what it needs")
