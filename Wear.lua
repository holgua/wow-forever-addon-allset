-- Layer: rules
-- AllSet: Durability and Fit, one model for every item and the whole character (review PR 2, 5 Dec 2026; Condition
-- split into the two, Holger, 9 Dec 2026: "the leader sees at once whether a player needs one click at a repair
-- vendor or new gear, and for which slots"). Durability: the most worn item's durability, fixed by Repair All Items.
-- Fit: how well the gear suits the player now, from each item's age and Pawn's upgrades, and the empty slots to fill.
-- Derived state: reads only the cache (PR.Row, PR.Get), no game API, and decides no colour. The Details tab's
-- doll, its Durability and Fit bars and tooltips, the item tooltips, the hammers and the party
-- panel all read PR.SlotWear or PR.WearTotals, so they agree by construction.
local _, ns = ...
local PR = ns.PR

-- The level from which an empty slot counts (Holger, 4 Dec 2026; trinkets 40 since 8 Dec 2026):
-- Head and Neck 25, Trinkets 40, Shoulders 15, from
-- when leveling guides and the auction houses show items for them (Azure Silk Hood at 24, about 140 on the auction
-- house; trinkets only from rare drops before level 50; Rough Bronze Shoulders at 17); Rings 15 and Cloaks 3, the
-- lowest level any item for them requires on WoW Forever (wowforever.wiki.fextralife.com, 3 Dec 2026). An empty slot
-- below that level says when it can first be filled. The other slots have items from level 1.
-- The levels are the Tome of Formulae's (ReadinessSpec.lua; Holger, 23 Dec 2026).
local SPEC = PR.SPEC
local FROM = SPEC.gear.slotFromLevel
PR.SLOT_FIRST_LEVEL = { [1] = FROM.head, [2] = FROM.neck, [3] = FROM.shoulders, [11] = FROM.ring, [12] = FROM.ring,
                        [13] = FROM.trinket, [14] = FROM.trinket, [15] = FROM.back }
local FIRST_LEVEL = PR.SLOT_FIRST_LEVEL
-- No empty slot counts before level 10 (Holger, 7 Dec 2026): a level 6 character in its starting gear, with no gloves,
-- belt, bracers or cloak yet, was at 17%; gear from quests comes in from about level 10.
PR.EMPTY_SLOTS_FROM = SPEC.gear.emptyFromLevel
-- How much of its weight an empty slot counts with (Holger, 28 Dec 2026): a part more with each level from its first one
-- on, all of it with a Pawn upgrade for it in the bags, but never the off hand. A level 10 character lost 17 points of
-- readiness at once until then.
local GROWS = SPEC.gear.emptyGrows
local function EmptyGrown(slot, level, upgrade)
    if not level or upgrade and slot ~= 17 then return 1 end
    return math.min(1, (level - math.max(PR.EMPTY_SLOTS_FROM, FIRST_LEVEL[slot] or 0) + 1) / GROWS)
end
-- The off hand of a class that fills it only with a shield or a second weapon (Holger, 7 Dec 2026): the skills that make
-- it usable (a Rogue learns Dual Wield at 10, a Hunter at 20). The other classes hold off-hand items without a skill.
local OFF_HAND_SKILLS = { ROGUE = { "dw" }, HUNTER = { "dw" }, WARRIOR = { "shd", "dw" }, PALADIN = { "shd" }, SHAMAN = { "shd" } }
local offHandNames = {}         -- [classFile] = the names of those skills: made once per class

-- An item's wear (Holger, 3 Dec 2026; durability taken out, 9 Dec 2026): one share, 0 to 100%, for how much an item
-- wants replacing, the higher of its age's and Pawn's; its Fit is 100% minus it. The curve is the spec's: a quarter of
-- the item's age limit is 50% (Fit 50%), half of it 70%, the limit itself 85%, as far as age goes (Holger's pick A,
-- 8 Dec 2026: anything equipped counts more than an empty slot; only an empty slot reaches 100%).
local AGE = SPEC.itemAge
local WEAR_YELLOW, WEAR_RED, WEAR_MAX = AGE.wear[2][2], AGE.wear[3][2], AGE.wear[#AGE.wear][2]

-- The age limit, levels behind at 100% (Holger, 3 Dec 2026): higher up gear wants replacing sooner, better gear lasts
-- longer. 20 levels up to wearer level 10, down to 8 at level 60 in a straight line, times the item's rarity: Poor
-- 0.75, Common 0.9, Uncommon 1, Rare 1.25, Epic 1.5, Legendary and Artifact 1.75 (Holger, 4 Dec 2026; an Heirloom is
-- always new, see ItemAge).
local LIFE = AGE.rarityLife
PR.RARITY_LIFE = { [0] = LIFE.poor, LIFE.common, LIFE.uncommon, LIFE.rare, LIFE.epic, LIFE.legendary }
local LIMIT = { { 10, AGE.limitAt10 }, { 60, AGE.limitAt60 } }
function PR.AgeLimit(level, quality)
    local n = level and PR.Curve(LIMIT, level) or AGE.limitAt10
    local f = quality and (PR.RARITY_LIFE[quality] or (quality > 5 and PR.RARITY_LIFE[5])) or 1
    return n * f
end
-- Age's share of the wear, for an item so many levels behind with this age limit
function PR.AgeWear(age, limit) return PR.Curve(AGE.wear, age / limit) end
-- Pawn's share (Holger, 8 Dec 2026: "Pawn says to equip it, then Condition rates it worse"; Fit's since 9 Dec 2026):
-- an item for which every scale the player has turned on in Pawn finds an upgrade in the bags wears by how much better that upgrade is (the
-- smallest of the scales' shares, in whole percent). The same heights as age's curve, on Pawn's percent: PR.PAWN_WARN
-- (5%) better is a quarter of the age limit, PR.PAWN_RED (10%) half of it, PR.PAWN_MAX (20%) and beyond the limit
-- itself. An item that is Pawn's best never gets a share; without Pawn none does.
-- At 6 levels behind (level 31, Uncommon) age's share equals Pawn's at about 8% better: a bigger upgrade makes the
-- item worn now rate lower than the older, better one would.
PR.PAWN_WARN, PR.PAWN_RED, PR.PAWN_MAX = AGE.pawnBetter[1], AGE.pawnBetter[2], AGE.pawnBetter[3]
local PAWN = { { 0, 0 }, { PR.PAWN_WARN, WEAR_YELLOW }, { PR.PAWN_RED, WEAR_RED }, { PR.PAWN_MAX, WEAR_MAX } }
function PR.PawnWear(pct) return PR.Curve(PAWN, pct or 0) end
-- An item's durability left in percent (its 5% step, this player's own too), nil for an item with no
-- durability points or none known
function PR.DurabilityLeft(d) return d and d[2] > 0 and d[1] * 100 / d[2] or nil end

-- An item's age (Holger, 3 Dec 2026): how many levels the player is past the level the item requires, so the higher,
-- the sooner it wants replacing; false for an item that has no age, nil while the game hasn't loaded it. Also the
-- level it is aged from. An item that requires no level (the game says 0, as for the Ring of Iron Will on Forever,
-- Holger in game, 3 Dec 2026) is aged from its item level instead; a shirt or tabard has no age. An Heirloom
-- (quality 7) scales with its wearer, so it is always new (Holger, 4 Dec 2026): age 0.
-- s: the item's entry in the equipment row; level: the wearer's; items: game.items.
local function ItemAge(s, level, items)
    local it = s.itemID and items and items[s.itemID]
    local req = it and it.requiredLevel
    if it and it.quality == 7 then return 0, level end
    if req == 0 then
        if s.slot == 4 or s.slot == 19 then return false end
        req = s.itemLevel
    end
    if not (req and level) then return nil end
    return math.max(0, level - req), req
end

-- Relics (idols, librams, totems; Holger, 8 Dec 2026, an Idol of Shifting Tides at 0% Old made a Druid Not ready):
-- few, none at low level, kept for their effect for dozens of levels, so their item level says little about whether a
-- better one exists. A relic (equipLoc INVTYPE_RELIC) ages PR.RELIC_LIFE times slower, and age alone takes it no
-- further than Worn (half its age limit) while no Pawn upgrade for its slot is in the bags; with one there it ages in full.
PR.RELIC_LIFE = AGE.relicLife
local function IsRelic(it) return it ~= nil and it.equipLoc == "INVTYPE_RELIC" end
-- A relic's age share: held at half its age limit's while no upgrade is in the bags; and whether the floor held it
local function RelicAge(a, upgrade)
    if not (a and a > WEAR_RED) or upgrade then return a, nil end
    return WEAR_RED, true
end

-- What kind of fighter a player is, for what gear is worth to them (the spec's gear block): "weapon" (their weapon does
-- most of the work), "tank", "caster" (casters and healers) or "hunter" (a weapon user whose weapon is the ranged one).
-- By the role the game says; a Druid, Shaman or Paladin with none, or as damage, by the talent tree with the most points
-- (the fight row, Consumables.lua: 2 is Feral or Enhancement, 3 Retribution), an AllSet that doesn't send it by class.
local CASTER = { MAGE = true, PRIEST = true, WARLOCK = true, DRUID = true }
local CASTER_TREE = { DRUID = { true, false, true }, SHAMAN = { true, false, true }, PALADIN = { true, false, false } }
local function GearKind(class, role, tree)
    if role == "TANK" then return "tank" end
    if role == "HEALER" then return "caster" end
    if class == "HUNTER" then return "hunter" end
    local caster = CASTER_TREE[class] and CASTER_TREE[class][tree]
    if caster == nil then caster = CASTER[class] end
    return caster and "caster" or "weapon"
end

-- What each slot counts for in the whole character's Fit (Holger, 3 Dec 2026, his pick C, and 21 Dec 2026): the weapon
-- is a fixed share of all gear, half for weapon users (two weapons split it 2 to 1; a Hunter's is the ranged slot), a
-- quarter for tanks (ARMS, by kind: the slot's part of that share); the other slots, and every slot of a caster, as much
-- as the game makes them worth (their share of an item's power, the spec's slot weights); shirt and tabard nothing.
local TWO = SPEC.gear.mainToOff
local ARMS = { weapon = { [16] = TWO, [17] = 1 }, tank = { [16] = TWO }, hunter = { [18] = TWO }, caster = {} }
local ARMS_SHARE = { weapon = SPEC.gear.weaponShare.weaponUser, hunter = SPEC.gear.weaponShare.weaponUser,
                     tank = SPEC.gear.weaponShare.tank, caster = 0 }
local SLOT_WEIGHT
do
    local w = SPEC.gear.slotWeights
    SLOT_WEIGHT = { w.head, w.neck, w.shoulders, 0, w.chest, w.waist, w.legs, w.feet, w.wrists, w.hands, w.ring, w.ring,
                    w.trinket, w.trinket, w.back, w.mainHand, w.offHand, w.ranged, 0 }
end
function PR.SlotWeight(slot, kind)
    if kind == "hunter" and slot == 16 then return SPEC.gear.slotWeights.hunterMainHand end
    return SLOT_WEIGHT[slot] or 0
end
local SlotWeight = PR.SlotWeight

-- The slots Pawn has an upgrade for in the player's bags, minus the off hand while the class can't use it yet (Holger,
-- 8 Dec 2026: no Dual Wield or Shield, the arrow, the Pawn upgrades row and Fit all ignore it). false while the
-- row isn't known. Everything that shows or counts Pawn upgrades reads this, never the row's slots.
local cleaned = setmetatable({}, { __mode = "k" })       -- [row.slots] = { skills, class, slots }: one per pawn row
local Unusable
local function Upgrades(guid, up)
    up = up or PR.Row(guid, "pawn")
    if not (up and up.known) then return false end
    if not up.slots[17] then return up.slots end
    local skills, class = PR.Row(guid, "weaponSkills"), PR.Get(guid, "game.classFile")
    local c = cleaned[up.slots]
    if c and c.skills == skills and c.class == class then return c.slots end
    local slots = {}
    for k, v in pairs(up.slots) do slots[k] = v end
    if Unusable(17, skills, nil, class) then slots[17] = nil end
    cleaned[up.slots] = { skills = skills, class = class, slots = slots }
    return slots
end
PR.UpgradeSlots = Upgrades

-- An empty Ranged slot the player can't use (Holger's pick B, 4 Dec 2026): their weaponSkills row is here and holds
-- none of Bows, Crossbows, Guns, Thrown and Wands, and no Pawn upgrade for the slot is in the bags. Returns the names of
-- those their class can learn (PR.WEAPON_CLASSES, in PR.WEAPON_SKILLS' order; empty for a Paladin, Druid or Shaman, or
-- a class AllSet has no list for), else nil. Only the Ranged slot: any class can hold an off-hand item.
local RANGED_SKILLS = { "bow", "cbw", "gun", "thr", "wnd" }
local rangedOfClass = {}        -- [classFile] = the names of the ranged weapons it can learn: made once per class
-- The names of the weapon skills codes that are also in classList, in codes' order
local function SkillNames(codes, classList)
    local names = {}
    for _, code in ipairs(codes) do
        local learns = false
        for _, c in ipairs(classList) do if c == code then learns = true end end
        if learns then names[#names + 1] = PR.WEAPON_SKILL_BY_CODE[code].name end
    end
    return names
end
function Unusable(slot, skills, upgrades, class)
    if slot == 17 then
        local need = OFF_HAND_SKILLS[class or ""]
        if not (need and skills and skills.known and skills.skills) then return nil end
        -- no Pawn exemption here (Holger, 8 Dec 2026): a weapon in the bags is no use in an off hand the class can't use yet
        for _, code in ipairs(need) do
            if skills.skills[code] then return nil end
        end
        offHandNames[class] = offHandNames[class] or SkillNames(need, need)
        return offHandNames[class]
    end
    if slot ~= 18 then return nil end
    if not (skills and skills.known and skills.skills) then return nil end
    for _, code in ipairs(RANGED_SKILLS) do
        if skills.skills[code] then return nil end
    end
    if upgrades and upgrades[slot] then return nil end
    class = class or ""
    rangedOfClass[class] = rangedOfClass[class] or SkillNames(RANGED_SKILLS, PR.WEAPON_CLASSES[class] or {})
    return rangedOfClass[class]
end
function PR.UnusableSlot(guid, slot, upgrades)
    if slot ~= 18 and slot ~= 17 then return nil end
    if upgrades == nil then upgrades = Upgrades(guid) end
    return Unusable(slot, PR.Row(guid, "weaponSkills"), upgrades, PR.Get(guid, "game.classFile"))
end

-- An empty slot the player could fill (Holger's pick B, 4 Dec 2026: it counts in Fit as an item at 0%): the slot
-- counts for something (never Shirt or Tabard), it is open at the player's level (PR.SLOT_FIRST_LEVEL, the others from
-- level 1), the off hand only next to a main hand that isn't two-handed (game.items' equipLoc; not while that isn't
-- known), the ranged slot not for Paladins, Druids and Shamans (relics: few, none at low level) nor for a player who
-- can't use it (PR.UnusableSlot). A Pawn upgrade in the bags for the slot makes any other empty slot one: the item is
-- already there.
local RELIC_CLASS = { PALADIN = true, DRUID = true, SHAMAN = true }
local function Fillable(slot, row, upgrades, class, level, items, skills)
    if not (row and row.known) or row.slots[slot] then return false end
    if SlotWeight(slot) == 0 then return false end
    -- The off hand before level 10, or without Dual Wield or Shield, never counts, a Pawn upgrade in the bags or not
    -- (Holger, 8 Dec 2026: a level 8 Rogue's empty off hand was red because Pawn offered a weapon for it)
    if slot == 17 and ((level and level < PR.EMPTY_SLOTS_FROM) or Unusable(slot, skills, upgrades, class)) then
        return false
    end
    if upgrades and upgrades[slot] then return true end
    local first = FIRST_LEVEL[slot]
    if first and not (level and level >= first) then return false end
    if level and level < PR.EMPTY_SLOTS_FROM then return false end
    if slot == 17 then
        local main = row.slots[16]
        if main then
            local it = main.itemID and items and items[main.itemID]
            local loc = it and it.equipLoc
            if not loc or loc == "INVTYPE_2HWEAPON" then return false end
        end
    elseif slot == 18 then
        if not class or RELIC_CLASS[class] or Unusable(slot, skills, upgrades, class) then return false end
    end
    return true
end
function PR.FillableSlot(guid, slot, row, upgrades)
    row = row or PR.Gear(guid)
    if upgrades == nil then upgrades = Upgrades(guid) end
    return Fillable(slot, row, upgrades, PR.Get(guid, "game.classFile"), PR.Get(guid, "game.level"),
                    PR.Get(guid, "game.items"), (slot == 18 or slot == 17) and PR.Row(guid, "weaponSkills") or nil)
end

-- Every slot's Fit and durability and the whole character's, worked out once from these inputs. Returns nil for a row
-- that isn't here or isn't known, else
--   slots[slot] for an equipped item: { item = the row's entry, weight, quality, age (ItemAge), req, limit (its age
--     limit), wear (Fit's wear: 100 minus the item's Fit), a (age's share), p (Pawn's share, PR.PawnWear, or nil), pct
--     (Pawn's percent), relic (true for a relic), held (age stopped at Worn), dur (durability left in percent, nil
--     without durability or while unknown) };
--     for an empty slot: { weight, fill (counts as an item at 0%), unusable (PR.UnusableSlot's list, or nil) }
--   wear: Fit's wear, the whole character's average over the counted items and the empty slots to fill (at 100), by
--     what each slot counts for (ARMS and the slot weights, above; an empty slot's in its first levels a part of
--     it, EmptyGrown), nil when none counts; empty: how many empty slots
--     count; kind: the kind of fighter (GearKind).
--   loss: how much of all gear's worth is lost, in percent: the same average over what each item's wear loses (the
--     spec's item curve: nothing down to Fit 70%, all of it for an empty slot); broken: the same with every broken item
--     as an empty slot (nothing in a fight until it is repaired).
--   lowDur, lowDurSlot: the lowest durability left of the equipped items that have durability, in percent, and its
--     slot (the first in the slots' order on a tie); nil while none is known. durNone: the durability is known and no
--     item equipped has any (rings only, or nothing equipped).
-- detail: with slots (a column's one player); without, only the totals (the rule, for every player: the
-- slots' tables are about 14 KB a player). durKnown: the durability row (or this player's own) is here and known.
local ITEM_LOSS = SPEC.gear.itemCurve
-- One average over the slots: the arms' sum a over their parts aw, the rest's b over their weights bw
local function Average(share, a, aw, b, bw)
    if aw == 0 then return bw > 0 and b / bw or nil end
    if bw == 0 then return a / aw end
    return share * a / aw + (1 - share) * b / bw
end
local function Compute(row, class, level, items, upgrades, skills, detail, percent, durKnown, role, tree)
    if not (row and row.known) then return nil end
    local kind = GearKind(class, role, tree)
    local out = { slots = detail and {} or nil, empty = 0, kind = kind }
    local arms, share = ARMS[kind], ARMS_SHARE[kind]
    -- the sums of wear, loss and loss with the broken items, for the arms (a) and the other slots (b), and their weights
    local wa, la, ba, aw, wb, lb, bb, bw, durAny = 0, 0, 0, 0, 0, 0, 0, 0, false
    for _, slot in ipairs(PR.EQUIPMENT_SLOTS) do
        local s = row.slots[slot]
        local k = SlotWeight(slot, kind)
        local grown = 1                     -- how much of the slot's weight counts
        local wear, isBroken
        if s then
            local age, req = ItemAge(s, level, items)
            local it = s.itemID and items and items[s.itemID]
            local q = it and it.quality
            local relic = IsRelic(it)
            local limit = PR.AgeLimit(level, q)
            if relic then limit = limit * PR.RELIC_LIFE end
            local a = age and PR.AgeWear(age, limit) or nil
            local held
            if relic then a, held = RelicAge(a, upgrades and upgrades[slot]) end
            wear = a
            local pct = percent and percent[slot]
            local p = pct and PR.PawnWear(pct) or nil
            if p and (not wear or p > wear) then wear = p end
            local d = s.durability
            local dur = durKnown and PR.DurabilityLeft(d) or nil
            isBroken = dur == 0
            if d ~= nil then durAny = true end
            if dur and (not out.lowDur or dur < out.lowDur) then out.lowDur, out.lowDurSlot = dur, slot end
            if detail then
                out.slots[slot] = { item = s, weight = k, quality = q, age = age, req = req, limit = limit,
                                    wear = wear, a = a, p = p, pct = pct, dur = dur,
                                    relic = relic or nil, held = held }
            end
        else
            local fill = Fillable(slot, row, upgrades, class, level, items, skills)
            if detail then out.slots[slot] = { weight = k, fill = fill, unusable = Unusable(slot, skills, upgrades, class) } end
            if fill then
                wear, out.empty = 100, out.empty + 1
                grown = EmptyGrown(slot, level, upgrades and upgrades[slot])
            end
        end
        if wear and k > 0 then
            local loss = PR.Curve(ITEM_LOSS, wear)
            local broken = isBroken and 100 or loss
            local part = arms[slot]
            if part then
                part = part * grown
                wa, la, ba, aw = wa + part * wear, la + part * loss, ba + part * broken, aw + part
            else
                k = k * grown
                wb, lb, bb, bw = wb + k * wear, lb + k * loss, bb + k * broken, bw + k
            end
        end
    end
    out.wear, out.loss = Average(share, wa, aw, wb, bw), Average(share, la, aw, lb, bw)
    out.broken = Average(share, ba, aw, bb, bw)
    out.durNone = durKnown and not durAny or nil
    return out
end

-- PR.SlotWear(guid): the table above for a player's equipment row as the cache holds it, and PR.WearTotals(guid): the
-- same without slots. Each is worked out again only when one of its inputs changed: the equipment row with its
-- durability (PR.Gear), the pawn and weaponSkills rows, the class, the level, the role, the talent tree (the
-- fight row), the item data the game gave (qualities,
-- required levels, equip locations); whether durability is known comes with PR.Gear's row. Not the durability minimum (9 Dec 2026): Fit no
-- longer reads it, and Durability's grade reads it when it judges. The cache puts a new table in whenever a row or item data changes
-- (a row is decoded anew per fingerprint, the item data is made anew when an item is added or gone), so comparing them
-- by identity is comparing their fingerprints and updatedAt. The panel redraws twice a second and the rule runs for
-- every player on every look; this keeps that from being work each time.
-- SlotWear keeps one player's (the model of one is built at a time); WearTotals one small table per equipment row,
-- weakly: when a player leaves and the cache lets go of their row, it goes with it.
-- (WearTotals' tables are found by the row, and never hold it: in the game's Lua 5.1 a weak key that its own value holds
-- is never let go)
local KEYS = { "class", "level", "items", "upgrades", "percent", "skills", "role", "tree" }
local function Inputs(guid, into, row)
    into.row, into.class, into.level = row or PR.Gear(guid), PR.Get(guid, "game.classFile"), PR.Get(guid, "game.level")
    local up = PR.Row(guid, "pawn")
    into.items, into.upgrades = PR.Get(guid, "game.items"), Upgrades(guid, up)
    into.percent = up and up.known and up.percent or false
    into.skills = PR.Row(guid, "weaponSkills")
    local fight = PR.Row(guid, "fight")
    into.role, into.tree = PR.Get(guid, "game.role"), fight and fight.tree
    return type(into.row) == "table" and into.row.known
end
local function Same(m, inputs)
    for _, k in ipairs(KEYS) do
        if m[k] ~= inputs[k] then return false end
    end
    return true
end
local function Keep(m, inputs, detail)
    for _, k in ipairs(KEYS) do m[k] = inputs[k] end
    m.out = Compute(inputs.row, inputs.class, inputs.level, inputs.items, inputs.upgrades,
                    inputs.skills, detail, inputs.percent, inputs.row.durKnown, inputs.role, inputs.tree)
    return m.out
end
local inputs = {}               -- reused
local full = {}                 -- the one player's with slots
function PR.SlotWear(guid)
    if not (guid and Inputs(guid, inputs)) then return nil end
    if full.guid == guid and full.row == inputs.row and Same(full, inputs) then return full.out end
    full.guid, full.row = guid, inputs.row
    PR.slotWearComputes = (PR.slotWearComputes or 0) + 1
    return Keep(full, inputs, true)
end
local totals = setmetatable({}, { __mode = "k" })      -- [equipment row] = { inputs..., out }
function PR.WearTotals(guid)
    if not (guid and Inputs(guid, inputs)) then return nil end
    if full.guid == guid and full.row == inputs.row and Same(full, inputs) then return full.out end
    local m = totals[inputs.row]
    if m and Same(m, inputs) then return m.out end
    if not m then m = {}; totals[inputs.row] = m end
    return Keep(m, inputs, false)
end
