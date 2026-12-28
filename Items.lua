-- Layer: network
-- AllSet: the one place that defines what players send (the schema), and this client's own rows.
--
-- Each item is one row about a player in the group table: its value and a fingerprint of that value.
-- A player's AllSet reads its own rows from its own client and is the only one that writes them.
-- Every other client keeps the fingerprints it hears and asks for a row only when it shows something
-- (Cache.lua). If something isn't in this table, AllSet doesn't send it. Each item's reader and decoder live in the
-- file of its area, side by side, since they share one format: AddOns.lua, Talents.lua, Bags.lua, Equipment.lua,
-- Consumables.lua, Pawn.lua, Trainer.lua, WeaponSkills.lua, Quests.lua, Performance.lua, Experience.lua, Hearthstone.lua,
-- Mail.lua; all load before this file.
--   name    the row's name in the cache, the rules and the panels
--   key     the row's name on the wire, one letter (protocol 3): never reused for another item, a new format of an item
--           gets a new key
--   read    function() -> the encoded value, read on this client only
--   decode  function(value) -> what the rules and the panel use
--   inline  true: the value is so short that it travels in place of a fingerprint (queries, hellos and
--           F messages carry "key=value"), so it is never asked for. Only letters, digits, "_", "-" and "?",
--           at most 8 characters (durability: 19, one per slot); an unknown value travels short ("?s", PR.WireValue)
--   frequent true: the value changes all the time (bags with every loot, equipment with every gear change).
--           Read again right before every answer and check, announced in an F message at most every 30 s, every
--           2 s while a group member's Details tab shows this player (the watch, Watch.lua; Core.lua)
--   quick   true (with frequent): read like a frequent item, but a change is announced at once, at most every 2 s: it
--           changes rarely and means something when it does (durability in 5% steps, a spell learned, a weapon skill)
--   beat    true (with inline): the value is worked out on a timer of its own (framerate and network every 15 s,
--           Performance.lua) and changes at almost every update. It travels in every hello and answer; a change is
--           announced in an F message only while a group member's Details tab shows this player (the watch), never
--           otherwise: it waits for the next hello (Holger, 7 Dec 2026).
--   onDemand true: only the Details tab's tooltips, the bag window and the talent window use it. Its
--           fingerprint travels like any other, but a client asks for the row only while the mouse is on a bar that
--           shows it, or while the bag window shows it (PR.AskOnDemand), never in a check: a raid of 40 would otherwise
--           send twice as much while playing
--   needs   the name of another onDemand item whose rows of every other player this item's reader reads: while a
--           watcher shows this item, this client asks for them (PR.AskNeeded, Watch.lua)
local _, ns = ...
local PR = ns.PR

-- Above each item, what its row holds
PR.ITEMS = {
    -- Every installed add-on: folder name, state, and its group (module, library, or version and title)
    { name = "addons", key = "a", read = PR.ReadAddOns, decode = PR.DecodeAddOns },
    -- How many talent points are unspent, or unknown
    { name = "unspentTalentPoints", key = "t",
      inline = true, read = PR.ReadUnspentTalentPoints, decode = function(value) return tonumber(value) end },
    -- Free and total slots of the normal bags, and of each type of special bag
    { name = "space", key = "s", frequent = true, read = PR.ReadBags, decode = PR.DecodeBags },
    -- Every equipped item: slot, item ID, item level, enchant, random suffix and bonus IDs (key e, with durability too,
    -- until 6 Dec 2026; key q, without enchant and suffix, until 11 Dec 2026; the bonus IDs from 27 Dec 2026, a token
    -- the earlier readers skip)
    { name = "equipment", key = "G", frequent = true, read = PR.ReadEquipment, decode = PR.DecodeEquipment },
    -- Each slot's durability in 5% steps (Holger, 6 Dec 2026): changes at most 20 times between two repairs
    { name = "durability", key = "u",
      inline = true, frequent = true, quick = true, read = PR.ReadDurability, decode = PR.DecodeDurability },
    -- How many of the class's one reagent this player carries (no row for other classes)
    { name = "reagents", key = "r",
      inline = true, frequent = true, read = PR.ReadReagents, decode = PR.DecodeReagents },
    -- Buff food, plain food, drinks, health and mana potions and Healthstones: each required level with its count, and
    -- what a potion restores (raw: the checker's rules decide what counts, Rules.lua; key f until 5 Dec 2026)
    { name = "food", key = "o", frequent = true, read = PR.ReadFood, decode = PR.DecodeFood },
    -- Maximum health and mana, for what share of them a potion restores (8 Dec 2026: the game keeps another player's
    -- secret)
    { name = "maxima", key = "m", inline = true, frequent = true, read = PR.ReadMaxima, decode = PR.DecodeMaxima },
    -- The level of a hunter's pet and each item level of what it eats, with its count (no row for other classes; raw:
    -- the checker's rules decide what the pet still likes; key p, the count it liked, until 5 Dec 2026)
    { name = "petFood", key = "h", frequent = true, read = PR.ReadPetFood, decode = PR.DecodePetFood },
    -- Each bag: its item ID, free and total slots, and a special bag's type
    { name = "bagList", key = "b", frequent = true, onDemand = true, read = PR.ReadBagList, decode = PR.DecodeBagList },
    -- What is in each bag: every slot's item ID, stack count and random suffix, then the bonus IDs of the items that
    -- have some (from 28 Dec 2026, a last part the earlier readers skip)
    { name = "bagContents", key = "c",
      frequent = true, onDemand = true, read = PR.ReadBagContents, decode = PR.DecodeBagContents },
    -- Each food, drink, potion and Healthstone in the bags: count, kind, required level and what a potion restores
    -- (key l, with why it didn't count, until 5 Dec 2026)
    { name = "foodList", key = "i",
      frequent = true, onDemand = true, read = PR.ReadFoodList, decode = PR.DecodeFoodList },
    -- The equipment slots an item in the bags is a Pawn upgrade for, by how many of the player's Pawn scales and how
    -- much, or no Pawn (key w, inline, the slots alone, until 8 Dec 2026)
    { name = "pawn", key = "p", inline = true, frequent = true, read = PR.ReadUpgrades, decode = PR.DecodeUpgrades },
    -- The level of the last class trainer visit, how many trainer spells this player has the level for and hasn't
    -- learned, and the lowest level of one that came in after the visit
    { name = "trainer", key = "n", inline = true, frequent = true, quick = true, read = PR.ReadTrainer, decode = PR.DecodeTrainer },
    -- Each trainer spell this player has the level for and hasn't learned: level, cost, rank number, spell ID (every
    -- client names it in its own language; key x carried the owner's names until 8 Dec 2026)
    { name = "spells", key = "d",
      frequent = true, onDemand = true, read = PR.ReadTrainerList, decode = PR.DecodeTrainerList },
    -- Which weapon skills this player knows, Shield and Dual Wield too
    { name = "weaponSkills", key = "k",
      inline = true, frequent = true, quick = true, read = PR.ReadWeaponSkills, decode = PR.DecodeWeaponSkills },
    -- The talent trees: each tab's IDs (every client names it in its own language), name, icon and points, every
    -- talent's place, rank, spell and arrows (key g carried no tab IDs until 8 Dec 2026)
    { name = "talents", key = "1", onDemand = true, read = PR.ReadTalents, decode = PR.DecodeTalents },
    -- What readiness needs that no other row says (22 Dec 2026): the talent tree with the most points (from the read right
    -- above), a Rogue's weapon poison on each hand, a Warlock's Healthstone and Soulstone made
    { name = "fight", key = "B", inline = true, frequent = true, quick = true, read = PR.ReadFight, decode = PR.DecodeFight },
    -- The quest log: how many quests are ready to turn in, how many it holds, and the most it can hold
    { name = "quests", key = "j", inline = true, frequent = true, quick = true, read = PR.ReadQuests, decode = PR.DecodeQuests },
    -- Each quest in the log (ID, level, ready to turn in or not, its log header's place: a map, a class or a
    -- profession) and the last quests turned in (ID, level, when) (key z, without the headers, until 10 Dec 2026)
    { name = "questList", key = "Q",
      frequent = true, quick = true, onDemand = true, read = PR.ReadQuestList, decode = PR.DecodeQuestList },
    -- Which of the party's quests (the other players' quest lists this client holds) this player finished at any time
    { name = "questsDone", key = "D", needs = "questList",
      frequent = true, quick = true, onDemand = true, read = PR.ReadQuestsDone, decode = PR.DecodeQuestsDone },
    -- The quest panel (Holger, 11 Dec 2026): this client's game language (GetLocale, "deDE"), in every hello, so the
    -- leader's AllSet asks a player of its own language for a quest's page first (Watch.lua)
    { name = "language", key = "L", inline = true, read = PR.ReadLanguage, decode = PR.DecodeLanguage },
    -- Every quest in the log with its objectives' counts: read only while a group member's quest panel is open (their
    -- W names this row), no row otherwise, so nothing about it travels while no quest panel shows this player
    { name = "questCounts", key = "C", frequent = true, quick = true, onDemand = true,
      read = function() return PR.WatchedItems().questCounts and PR.ReadQuestCounts() or nil end,
      decode = PR.DecodeQuestCounts },
    -- One quest's page (summary, description, objectives' names, rewards, experience, money) in this client's language:
    -- the quest a group member's quest panel shows, when their W names this player to send it (PR.PageAsked); no row
    -- otherwise
    { name = "questPage", key = "P", onDemand = true,
      read = function() local id = PR.PageAsked(); return id and PR.ReadQuestPage(id) or nil end,
      decode = PR.DecodeQuestPage },
    -- Framerate over the last 15 minutes: Min, Avg and Max (the 5th, 50th and 95th percentile) and the minutes sampled
    { name = "framerate", key = "v", inline = true, beat = true, read = PR.ReadFramerate, decode = PR.DecodeFramerate },
    -- World latency over the last 15 minutes, the same way
    { name = "network", key = "y", inline = true, beat = true, read = PR.ReadNetwork, decode = PR.DecodeNetwork },
    -- Experience: the level's total, what is left to the next level and rested, each rounded to a step of about 1% of
    -- the level (Experience.lua), or the maximum level. Every lower-case letter is taken or retired: capitals from here
    { name = "experience", key = "E", inline = true, frequent = true, read = PR.ReadExperience, decode = PR.DecodeExperience },
    -- Where the Hearthstone is set, and when its cooldown ends in the realm's time, or ready, or not in the bags
    { name = "hearthstone", key = "H",
      frequent = true, quick = true, read = PR.ReadHearthstone, decode = PR.DecodeHearthstone },
    -- Unread mail, and the mails the inbox showed and held beyond them at the last mailbox visit
    { name = "mail", key = "M", inline = true, frequent = true, quick = true, read = PR.ReadMail, decode = PR.DecodeMail },
}

-- The items by name and by key (as messages name them). A test that adds or removes an item in PR.ITEMS calls
-- PR.IndexItems again.
function PR.IndexItems()
    PR.ITEM_BY_NAME, PR.ITEM_BY_KEY = {}, {}
    for _, item in ipairs(PR.ITEMS) do PR.ITEM_BY_NAME[item.name], PR.ITEM_BY_KEY[item.key] = item, item end
end
PR.IndexItems()

-- Every item's value can be "unknown" when the game doesn't give it, with why after a hyphen when this client knows:
-- "unknown-api" (the game has no API for it), "unknown-secret" (a secret value, Midnight's restricted content),
-- "unknown-locale" (read from item text, and PR.TOOLTIP_WORDS has no words for the client's language). The reason
-- travels with the value and its fingerprint; decoders see plain "unknown". PR.UNKNOWN_WHY has the panel's words; a
-- reason not in it (a newer AllSet's) reads like plain "unknown".
PR.UNKNOWN_WHY = { [""] = "the game didn't say", api = "the game has no API for it", secret = "secret value",
                   locale = "game not in English or German" }
-- A number the game has none of (an ID or a count above 2147483647) makes the game's functions raise an error, so every
-- number of a decoded row, and the quest a W message asks for (Watch.lua), is held at that; an entry under such a
-- number is left out.
local MOST = 2147483647
function PR.Held(v)
    if type(v) == "number" then return v > MOST and MOST or v < -MOST and -MOST or v end
    if type(v) == "table" then
        for k, x in pairs(v) do
            if type(k) == "number" and k > MOST then v[k] = nil
            elseif type(x) == "table" then PR.Held(x)
            elseif type(x) == "number" and (x > MOST or x < -MOST) then v[k] = PR.Held(x) end
        end
    end
    return v
end
-- The decoded value, and why it is unknown ("" when the reason isn't given) or nil when it isn't. No row has a "|" or
-- a control character of its own, so whatever comes with one is read as plain words (PR.SafeText).
function PR.DecodeRow(item, raw)
    if type(raw) == "string" then raw = PR.SafeText(raw) end
    local why = type(raw) == "string" and raw:match("^unknown%-?([%w]*)$")
    if why then return item.decode("unknown"), why end
    return PR.Held(item.decode(raw)), nil
end

-- A 6-character fingerprint of a value: the same value always gives the same fingerprint, on every
-- client and across reloads. Two 32-bit string hashes, 18 bits of each, in 64 safe characters.
local DIGITS = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_"
function PR.Fingerprint(s)
    local h1, h2 = 5381, 0
    for i = 1, #s do
        local c = s:byte(i)
        h1 = (h1 * 33 + c) % 4294967296
        h2 = (c + h2 * 65599) % 4294967296
    end
    local out = {}
    for _, h in ipairs({ h1 % 262144, h2 % 262144 }) do
        for _ = 1, 3 do
            local d = h % 64
            out[#out + 1] = DIGITS:sub(d + 1, d + 1)
            h = (h - d) / 64
        end
    end
    return table.concat(out)
end

-- This client's own rows: { [name] = { value, fp } }, read again when Refresh is called
local own = {}
function PR.OwnRow(name)
    if not own[name] then
        local item = PR.ITEM_BY_NAME[name]
        local value = item.read()        -- nil: this player has no such row (reagents for a Warrior)
        local fp = value
        if value ~= nil and not item.inline then fp = PR.Fingerprint(value) end
        own[name] = { value = value, fp = fp }
    end
    return own[name]
end

-- Read one row again; returns true if its fingerprint changed. A read that comes back
-- "unknown-secret" (the game hides a value in combat or an encounter) keeps the last row known: hidden for now isn't a
-- new value, and announcing it would replace a good row on every other client with Unknown. Such a row is held
-- (PR.OwnRowsHeld) and read again after combat and with the items still loading.
local held = {}          -- [name] = true: the last read was secret, the row before it is kept
local function RefreshRow(name)
    local before = own[name]
    own[name] = nil
    local now = PR.OwnRow(name)
    held[name] = nil
    if type(now.value) == "string" and now.value:match("^unknown%-secret") and before
       and type(before.value) == "string" and not before.value:match("^unknown") then
        own[name], held[name] = before, true
        return false
    end
    return now.fp ~= (before and before.fp)
end

-- Read these items' rows again, or only the frequent ones among them; returns what PR.RefreshFrequentRows does. All in
-- one bag snapshot (PR.WithBagSnapshot): the bags are read once however many rows need them.
local function RefreshRows(items, frequentOnly)
    return PR.WithBagSnapshot(function()
        local changed, quick = false, false
        for _, item in ipairs(items) do
            if (item.frequent or not frequentOnly) and RefreshRow(item.name) then
                changed = true
                if item.quick then quick = true end
            end
        end
        return changed, quick
    end)
end

-- Read every row again, or only this one; returns true if a fingerprint changed
function PR.RefreshOwnRows(only) return (RefreshRows(only and { PR.ITEM_BY_NAME[only] } or PR.ITEMS)) end

-- True while a row is held because the game hid its values at the last read
function PR.OwnRowsHeld() return next(held) ~= nil end

-- Read the frequent rows again (bags, equipment, durability, reagents, food and potions, pet food ...); returns true if
-- a fingerprint changed, and true again if one of them is a quick item's (announced at once, Core.lua)
function PR.RefreshFrequentRows() return RefreshRows(PR.ITEMS, true) end

-- The fingerprints field of an answer, hello or F message (Messages.lua): "addons=k7Qx2m", one entry per item
function PR.OwnFingerprints()
    local list = {}
    PR.WithBagSnapshot(function()
        for _, item in ipairs(PR.ITEMS) do
            local fp = PR.OwnRow(item.name).fp
            if fp then list[#list + 1] = { item.name, fp } end
        end
    end)
    return PR.EncodeFingerprints(list)
end
