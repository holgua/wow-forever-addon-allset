-- Layer: rules
-- AllSet: the checks, the one place that judges a player (Holger's architecture decision, 7 Dec 2026: "only one single
-- source of truth on how we rate and grade and check, because we can't show different results in different areas of
-- the UI"; diagram: /mnt/project-files/readiness-hover-review/architecture.png). One entry per graded row of the details
-- panel, in the panel's order. Everything that says how good something is reads these and judges nothing itself: the
-- details panel's colours, the readiness score and its tooltip (Readiness.lua), the rules that make the badge Not ready
-- (Rules.lua) and through them the badge.
--
-- Each check: id; key, the panel row's key (the class reagent's is its name, Ammo, Soul Shard ...); weight, its share
-- of the readiness score (Holger, 7 Dec 2026: everything that can go red counts in the score; three tiers: 15 for
-- what stops a run, Required AddOns, Durability and Fit; 10 for what costs the group every pull, talents, drinks, healing
-- potions, the class reagent and buff food; 5 for the rest); rule, the rule a red grade breaks (Not ready on the
-- badge), taken from Rules.lua's list (PR.DEFAULT_RULES' grade), the one map between checks and rules; judge(guid),
-- the grade: "good", "warn", "bad", NONE (graded, but no word: the panel shows it white and the score leaves it out),
-- false (doesn't apply to this player: no row in the panel, or no grade below the level it counts from) or nil (not
-- known yet).
-- Red means not ready (Holger, 7 Dec 2026: "combine red and not ready at the rules layer, so that they don't drift apart
-- again"): a "bad" grade stays red only while a rule that is on belongs to the check; without one (Pawn upgrades), or
-- with the leader's rule switched off, it is "warn". So every red value is a reason the player is not ready.
-- Reads only the cache and the grades (Grades.lua's edges); no game API, nothing sent, nothing stored, no garbage.
local _, ns = ...
local PR = ns.PR

local NONE = "none"
-- A check that doesn't count yet at this player's level (Holger, 7 Dec 2026: a level 6 with nothing graded showed Born
-- ready): no grade (false, the panel draws the row grey), but the score stays below 100 (PR.CheckWaits)
local NOT_YET = {}
-- Potions and buff food are graded from level 10 (Holger, 7 Dec 2026): below it almost no player carries any, and
-- "0 left" in red pulled every new player's phrase down. The details panel draws their bars grey below it.
PR.POTIONS_FROM = 10

-- Whether this player is below the level the first talent point comes at (PR.TALENT_LEVEL): the talent window and
-- the Unspent talent points row say so instead of asking for the trees. False with the level unknown.
function PR.BelowTalentLevel(guid)
    local level = PR.Get(guid, "game.level")
    return type(level) == "number" and level < PR.TALENT_LEVEL
end

-- Whether this player is below the level their class reagent counts from (PR.REAGENTS' from: Soul Shards from 18,
-- Holger, 7 Dec 2026): the rule, readiness and the details panel's row leave it out until then. False with the level
-- unknown. def: the class's entry in PR.REAGENTS (the caller has it; the level is read only for a reagent with a from).
function PR.ReagentBelowLevel(guid, def)
    if not (def and def.from) then return false end
    local level = PR.Get(guid, "game.level")
    return type(level) == "number" and not PR.Secret(level) and level < def.from
end

local function G(kind, ...) return PR.Grade(kind, ...) end
-- What several checks read, read once per player and pass (Grades, below): the level, and the food, drinks and
-- potions as the rules count them (PR.FoodCounts; nil while unknown)
local ctx = {}
local function Level() return ctx.level end
local function Food() return ctx.food end
local function Low() return ctx.level ~= nil and ctx.level < PR.POTIONS_FROM end
local function Read(guid)
    local level = PR.Get(guid, "game.level")
    ctx.level = type(level) == "number" and not PR.Secret(level) and level or nil
    local food = PR.FoodCounts(guid)
    ctx.food = food and food.known and food or nil
end

local status = {}
PR.CHECKS = {
    -- System: the required add-ons (AllSet and the leader's list) all loaded; an AllSet whose rows can't be read fails
    { id = "required", key = "AddOns", weight = 15, judge = function(guid)
        local st = PR.RequiredStatus(guid, status)
        if st.state then return "bad" end
        if not st.row then return nil end
        return G("required", st.have, st.n)
    end },
    { id = "framerate", key = "Framerate", weight = 5, judge = function(guid)
        local r = PR.Row(guid, "framerate")
        if not (r and r.known) or r.none then return nil end
        return G("framerate", r.avg)
    end },
    { id = "network", key = "Network", weight = 5, judge = function(guid)
        local r = PR.Row(guid, "network")
        if not (r and r.known) or r.none then return nil end
        return G("network", r.avg)
    end },
    -- Talents: unspent points from level 10 (the first point comes then)
    { id = "talents", key = "Unspent talent points", weight = 10, judge = function(guid)
        local level = Level()
        if level and level < PR.TALENT_LEVEL then return NOT_YET end
        local n = PR.HasRow(guid, "unspentTalentPoints") and PR.Row(guid, "unspentTalentPoints")
        if type(n) ~= "number" then return nil end
        return G("unspent", n)
    end },
    -- Spells to learn: red when spells came in after the last class trainer visit, green with none to learn; spells
    -- the player left out are their choice: no word. No visit seen yet: unknown, so the score stays below 100 (Holger's
    -- pick, 7 Dec 2026: Born ready needs every row to count)
    { id = "spells", key = "Spells to learn", weight = 5, judge = function(guid)
        local t = PR.Row(guid, "trainer")
        if not (t and t.known) then return nil end
        if t.new then return G("trainer", true) end
        return G("spells", t.count) or NONE
    end },
    -- Bags: the normal bags. Special bags are plain numbers (Holger, 7 Dec 2026): they hold one kind of item, a full
    -- quiver or soul bag is no problem, and what they hold has its own row (Ammo, Soul Shard)
    { id = "bags", key = "Bags", weight = 5, judge = function(guid)
        local space = PR.Row(guid, "space")
        if not (space and space.known) then return nil end
        return G("bags", math.max(0, space.total - space.free), space.total)
    end },
    -- Consumables, as the rules count them
    { id = "buffFood", key = "Buff food", weight = 10, judge = function(guid)
        local food = Food()
        if not food then return nil end
        if Low() then return NOT_YET end
        return G("supply", food.buff)
    end },
    { id = "drinks", key = "Drinks", weight = 10, judge = function(guid)
        local food = Food()
        if not food then return nil end
        if not food.drinks then return false end              -- no mana
        return G("supply", food.drinks)
    end },
    { id = "healthPotions", key = "Healing potions", weight = 10, judge = function(guid)
        local food = Food()
        if not food then return nil end
        if Low() then return NOT_YET end
        return G("potions", food.healthPotions)
    end },
    { id = "manaPotions", key = "Mana potions", weight = 5, judge = function(guid)
        local food = Food()
        if not food then return nil end
        if not food.manaPotions then return false end
        if Low() then return NOT_YET end
        return G("potions", food.manaPotions)
    end },
    -- Pet food, for a hunter with a pet out: the food's edges
    { id = "petFood", key = "Pet food", weight = 5, judge = function(guid)
        if PR.Get(guid, "game.classFile") ~= "HUNTER" then return false end
        local row = PR.Row(guid, "petFood")
        if not (row and row.known) then return nil end
        if not row.pet then return false end
        return G("supply", PR.PetFoodCount(row))
    end },
    -- The class reagent, once the class has learned what needs it and reached the level it counts from
    { id = "reagents", weight = 10, judge = function(guid)
        local def = PR.REAGENTS[PR.Get(guid, "game.classFile") or ""]
        if not def then return false end
        if PR.ReagentBelowLevel(guid, def) then return NOT_YET end
        local r = PR.Row(guid, "reagents")
        if not (type(r) == "table" and r.known) or r.newer then return nil end
        if not r.learned then return NOT_YET end
        return G("reagent", r.count)
    end },
    -- Equipment (Condition split in two, Holger, 9 Dec 2026). Durability: the most worn item's durability left (Wear.lua),
    -- red below the durability rule's minimum (30% unless the leader set another), orange below 50%. Nothing with
    -- durability equipped: no word, it counts nothing.
    { id = "durability", key = "Durability", weight = 15, judge = function(guid)
        local wear = PR.WearTotals and PR.WearTotals(guid)
        if not wear then return nil end
        if wear.durNone then return NONE end
        return wear.lowDur and G("durability", wear.lowDur, 100) or nil
    end },
    -- Fit: how well the gear suits the player now (Wear.lua: age, Pawn, the empty slots to fill), red below 30%, orange
    -- below 50% (fixed edges, Grades.lua)
    { id = "fit", key = "Fit", weight = 15, judge = function(guid)
        local wear = PR.WearTotals and PR.WearTotals(guid)
        return wear and wear.wear and G("wear", wear.wear) or nil
    end },
    -- The paper doll's items (Holger, 7 Dec 2026): an item whose own Fit is red, or an empty slot the player could fill
    -- (a dark red bar), is red even while the whole character's Fit passes; an item whose bar is yellow makes it orange
    -- (Holger, 7 Dec 2026: "look at the equipment! its by far not green"). No row of its own; weight 5, since Fit counts
    -- the same items
    { id = "items", key = "Equipment", weight = 5, judge = function(guid)
        local wear = PR.WearTotals and PR.WearTotals(guid)
        if not wear then return nil end
        return G("problems", wear.reds + wear.empty, wear.warns)
    end },
    -- A Pawn upgrade waiting in the bags (players with Pawn): the arrows on the paper doll; no row of its own
    { id = "pawn", key = "Pawn upgrades", weight = 5, judge = function(guid)
        local up = PR.Row(guid, "pawn")
        if not (up and up.known) then return nil end
        if not up.pawn then return false end
        return next(PR.UpgradeSlots(guid, up)) and "bad" or "good"
    end },
}
local BY_ID = {}
for _, c in ipairs(PR.CHECKS) do BY_ID[c.id] = c end
for _, r in ipairs(PR.DEFAULT_RULES) do
    if r.grade then BY_ID[r.grade].rule = r.name end
end
-- Whether a red grade stays red: a rule that is on belongs to the check (see the top)
local function RuleOn(c)
    if not c.rule then return false end
    local s = PR.RuleSettings(c.rule)
    return s ~= nil and s.enabled ~= false
end

-- Every check's grade for a player, worked out once per change (Holger's diagram: "worked out once per cache change"):
-- kept until the player's cache stamp, the settings (the durability minimum, the required list) or the grades move.
-- [guid] = { stamp, settings, grade, drop, [id] = grade, or UNKNOWN for nil }
local UNKNOWN = {}
local memo = {}
local dropSeen
local function Grades(guid)
    if dropSeen ~= PR.dropStamp then        -- a player left the cache: forget theirs (a raid's churn keeps nothing)
        dropSeen = PR.dropStamp
        for g in pairs(memo) do if not PR.HasPlayer(g) then memo[g] = nil end end
    end
    local m = memo[guid]
    local stamp = PR.PlayerStamp(guid)
    if m and m.stamp == stamp and m.settings == PR.settingsStamp and m.grade == PR.Grade and m.drop == PR.dropStamp
       and m.me == PR.myGUID then
        return m
    end
    if not m then m = {}; memo[guid] = m end
    m.stamp, m.settings, m.grade, m.drop, m.me = stamp, PR.settingsStamp, PR.Grade, PR.dropStamp, PR.myGUID
    Read(guid)
    for _, c in ipairs(PR.CHECKS) do
        local g = c.judge(guid)
        if g == "bad" and not RuleOn(c) then g = "warn" end
        if g == nil then g = UNKNOWN end
        m[c.id] = g
    end
    return m
end

-- A check's grade for this player (see the top), or nil without grades (the layer rule: the UI shows plain state)
function PR.CheckGrade(guid, id)
    if not (PR.Grade and guid and BY_ID[id]) then return nil end
    local g = Grades(guid)[id]
    if g == UNKNOWN then return nil end
    if g == NOT_YET then return false end
    return g
end

-- Whether a check doesn't count yet at this player's level (its grade is false, its row grey): talents and the
-- potions and buff food below level 10, the class reagent before it counts; the readiness score stays below 100
function PR.CheckWaits(guid, id)
    if not (PR.Grade and guid and BY_ID[id]) then return false end
    return Grades(guid)[id] == NOT_YET
end

-- Forget the worked-out grades (tests that change the cache by hand, without a write)
function PR.ForgetCheckGrades() for k in pairs(memo) do memo[k] = nil end end

-- The key a check shows under for this player: its panel row's (the class reagent's name for the reagent)
function PR.CheckKey(guid, c)
    if c.id == "reagents" then
        local def = PR.REAGENTS[PR.Get(guid, "game.classFile") or ""]
        return def and def.label or "Reagent"
    end
    return c.key
end

-- The check by its id
function PR.Check(id) return BY_ID[id] end

-- The party panel's quest filters (Holger, 10 Dec 2026, refine/party-quest-filter/task.md), in the menu's order: each
-- hides a quest the whole party couldn't take together. Class/Race: under a class header, and a player without it is
-- another class; Profession: under a profession header; Red for Someone: red (5 or more levels above) for a player
-- without it; Grey for Everyone: grey for every player whose level is known; Other Continent and Other Zones: its zone
-- (a dungeon's: the zone of its entrance) on another continent, or another zone, than the one the player looking at the
-- panel stands in (a dungeon counts as the zone of its entrance). A filter asks only the players without the quest (one
-- that has it, turned it in or finished it long ago takes it whatever their class or level); a player AllSet can't read
-- (offline, no AllSet) counts with the game's level and class; what isn't known hides nothing. The first four are on by
-- default; the leader's ticks are saved (questFilters, Settings.lua).
PR.QUEST_FILTERS = { "classrace", "profession", "red", "grey", "continent", "zone" }
local FILTER_DEFAULT = { classrace = true, profession = true, red = true, grey = true, continent = false, zone = false }
PR.SettingFrom("questFilters", { known = function(name) return FILTER_DEFAULT[name] ~= nil end })
-- Whether a filter is ticked
function PR.QuestFilterOn(id)
    local saved = PR.Setting("questFilters")
    local v = saved and saved[id]
    if v == nil then return FILTER_DEFAULT[id] or false end
    return v
end
-- Tick or untick a filter (the party panel's menu): saved, nothing saved while every tick is the default
function PR.SetQuestFilter(id, on)
    if FILTER_DEFAULT[id] == nil then return false end
    local all, same = {}, true
    for _, f in ipairs(PR.QUEST_FILTERS) do
        if f == id then all[f] = on and true or false else all[f] = PR.QuestFilterOn(f) end
        if all[f] ~= FILTER_DEFAULT[f] then same = false end
    end
    return PR.SetSetting("questFilters", not same and all or nil)
end

-- The party panel's quests (Holger, 9 Dec 2026): for the players guids (in column order), each quest any of them
-- has, by quest ID: the section it is in for each player whose quest list is known ("turnedIn", the last five turned in;
-- "ready", ready to turn in; "open"), its level, its header's place (map, class or prof, from the first list that names
-- one, owner: whose list), the players who finished it long ago (done, their questsDone row), whether the ticked
-- filters hide it (hidden: the first filter's id, why: its player for red, place: the place's map for continent and
-- zone, from game.questPlaces), whether a column would draw it (listed: ready, open or recently turned in for someone),
-- whether it is fine (the panel dims it with Highlight problems on): every known player has it in the same section, and
-- at least 2 players' lists are known; and whether the party is on it (usual): not hidden, at least 2 known players have
-- it, more than half of them, so a known player without it who didn't finish it is "Not on" it (Holger's pick B,
-- 9 Dec 2026; PR.PartyNotOn). A player is known when they have AllSet, are online and their questList row is held; the
-- others count neither way (Holger, 9 Dec 2026). Returns { known = { [guid] = true }, nKnown, quests = { [id] =
-- { sections = { [guid] = section }, done = { [guid] = true }, count, level, map, class, prof, owner, hidden, why,
-- place, listed, fine, usual } }, hidden = { quest IDs listed and hidden } }; one table, reused: read it before the
-- next call.
local chains = { known = {}, quests = {}, nKnown = 0, hidden = {} }
local chainPool, chainUsed = {}, 0
local CHAIN_LISTS = { { "turnedIn", "turnedIn" }, { "ready", "ready" }, { "open", "open" } }
local NO_QUESTS = {}
local filterOn = {}
local function Has(c, guid) return c.sections[guid] ~= nil or c.done[guid] == true end
-- The first ticked filter that hides quest c from the players guids (nil: none); sets c.why and c.place
local function Hide(c, guids, myZone, myContinent)
    if filterOn.classrace and c.class then
        for _, g in ipairs(guids) do
            local file = not Has(c, g) and PR.Get(g, "game.classFile")
            if file and file ~= c.class then return "classrace" end
        end
    end
    if filterOn.profession and c.prof then return "profession" end
    local level = c.level
    if filterOn.red and level then
        for _, g in ipairs(guids) do
            local l = not Has(c, g) and PR.Get(g, "game.level")
            if l and PR.QuestDifficulty(level, l) == "impossible" then c.why = g; return "red" end
        end
    end
    if filterOn.grey and level then
        local any = false
        for _, g in ipairs(guids) do
            local l = PR.Get(g, "game.level")
            if l then
                if PR.QuestDifficulty(level, l) ~= "trivial" then any = false; break end
                any = true
            end
        end
        if any then return "grey" end
    end
    local places = c.map and c.owner and PR.Get(c.owner, "game.questPlaces")
    local place = places and places[c.map]
    if place then
        if filterOn.continent and place.continent and myContinent and place.continent ~= myContinent then
            c.place = place; return "continent"
        end
        if filterOn.zone and place.zone and myZone and place.zone ~= myZone then c.place = place; return "zone" end
    end
end
function PR.PartyQuests(guids)
    local known, quests, hidden = chains.known, chains.quests, chains.hidden
    for g in pairs(known) do known[g] = nil end
    for id in pairs(quests) do quests[id] = nil end
    for k = #hidden, 1, -1 do hidden[k] = nil end
    chainUsed = 0
    local nKnown = 0
    for _, guid in ipairs(guids) do
        local row = PR.Get(guid, "game.status") ~= "offline" and PR.Get(guid, "allset.state") == "yes"
                    and PR.Row(guid, "questList")
        if type(row) == "table" and row.known then
            known[guid] = true
            nKnown = nKnown + 1
            for _, l in ipairs(CHAIN_LISTS) do
                for _, q in ipairs(row[l[1]] or NO_QUESTS) do
                    local c = quests[q.id]
                    if not c then
                        chainUsed = chainUsed + 1
                        c = chainPool[chainUsed]
                        if not c then c = { sections = {}, done = {} }; chainPool[chainUsed] = c end
                        for g in pairs(c.sections) do c.sections[g] = nil end
                        for g in pairs(c.done) do c.done[g] = nil end
                        c.count, c.fine, c.usual, c.level, c.listed = 0, false, false, nil, false
                        c.map, c.class, c.prof, c.owner, c.hidden, c.why, c.place = nil, nil, nil, nil, nil, nil, nil
                        quests[q.id] = c
                    end
                    c.level = c.level or q.level
                    if not (c.map or c.class or c.prof) and (q.map or q.class or q.prof) then
                        c.map, c.class, c.prof, c.owner = q.map, q.class, q.prof, guid
                    end
                    if l[1] ~= "turnedIn" or PR.QuestRecent(q.at) then c.listed = true end
                    if not c.sections[guid] then
                        c.sections[guid] = l[2]
                        c.count = c.count + 1
                    end
                end
            end
        end
    end
    chains.nKnown = nKnown
    -- the quests a player finished long ago (their questsDone row): theirs, as one they have
    for _, guid in ipairs(guids) do
        local row = PR.Get(guid, "game.status") ~= "offline" and PR.Get(guid, "allset.state") == "yes"
                    and PR.Row(guid, "questsDone")
        if type(row) == "table" and row.known then
            for id in pairs(row.ids) do
                local c = quests[id]
                if c and not c.sections[guid] then c.done[guid] = true end
            end
        end
    end
    for _, f in ipairs(PR.QUEST_FILTERS) do filterOn[f] = PR.QuestFilterOn(f) end
    local me = PR.myGUID
    local myZone, myContinent = me and PR.Get(me, "game.mapID"), me and PR.Get(me, "game.continent")
    for id, c in pairs(quests) do
        c.hidden = Hide(c, guids, myZone, myContinent)
        if c.hidden and c.listed then hidden[#hidden + 1] = id end
        local fine = nKnown >= 2 and c.count == nKnown
        if fine then
            local first
            for _, section in pairs(c.sections) do
                if first and section ~= first then fine = false; break end
                first = section
            end
        end
        c.fine = fine
        c.usual = not c.hidden and c.count >= 2 and c.count * 2 > nKnown
    end
    table.sort(hidden)
    return chains
end
-- Whether a known player is Not on a quest of PR.PartyQuests (c): the party is on it, and they neither have it nor
-- finished it long ago
function PR.PartyNotOn(c, guid) return c.usual and not c.sections[guid] and not c.done[guid] end
-- The folded Quests row's three numbers for a known player of PR.PartyQuests (p) (Holger, 13 Dec 2026, party-collapse):
-- the quests in their log (ready or open) that another known player has in theirs too (common), that no other known
-- player has in theirs (own), and those another known player has in theirs that they neither have nor turned in, lately
-- or long ago (missing; Holger: a turned-in quest never counts as missing). A quest the ticked filters hide counts in
-- none: it goes into hidden under the number it would have been in. Each list holds quest IDs by level, then ID; one
-- reused table; nil for a player who isn't known (offline, no AllSet, their quest list not here)
local counts = { common = {}, own = {}, missing = {}, hidden = { common = {}, own = {}, missing = {} } }
PR.QUEST_COUNTS = { "common", "own", "missing" }
local function InLog(c, guid) local s = c.sections[guid]; return s == "ready" or s == "open" end
local countsOf
local function ByLevelId(a, b)
    local x, y = countsOf[a].level or 0, countsOf[b].level or 0
    if x ~= y then return x < y end
    return a < b
end
function PR.PartyQuestCounts(p, guid)
    if not (p and p.known[guid]) then return nil end
    for _, k in ipairs(PR.QUEST_COUNTS) do
        local l, h = counts[k], counts.hidden[k]
        for i = #l, 1, -1 do l[i] = nil end
        for i = #h, 1, -1 do h[i] = nil end
    end
    for id, c in pairs(p.quests) do
        local others = false
        for g in pairs(p.known) do
            if g ~= guid and InLog(c, g) then others = true; break end
        end
        local kind
        if InLog(c, guid) then kind = others and "common" or "own"
        elseif others and c.sections[guid] ~= "turnedIn" and not c.done[guid] then kind = "missing" end
        if kind then
            local l = c.hidden and counts.hidden[kind] or counts[kind]
            l[#l + 1] = id
        end
    end
    countsOf = p.quests
    for _, k in ipairs(PR.QUEST_COUNTS) do table.sort(counts[k], ByLevelId) end
    return counts
end
-- Whether a known player has quest c of PR.PartyQuests in their log (ready or open)
PR.PartyInLog = InLog
