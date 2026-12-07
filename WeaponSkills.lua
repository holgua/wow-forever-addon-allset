-- Layer: game
-- AllSet: weapon skills, read on this client and decoded on every other: the weaponSkills row. The skills,
-- classes and weapon masters are in GameData.lua. Schema: Items.lua.
local _, ns = ...
local PR = ns.PR

-- Which weapon skills this player knows, Shield and Dual Wield too (the details panel's Weapon skills bar counts the
-- weapons; the paper doll reads the ranged ones, Shield and Dual Wield for the slots a player can fill). Read from the
-- proficiency spells, one bit per skill in PR.WEAPON_SKILLS' order, in base 36: "2u9r"; "0" for none.
local function ReadWeaponSkills()
    local isKnown = C_SpellBook and C_SpellBook.IsSpellKnown
    if not isKnown then return "unknown-api" end
    local mask, bit = 0, 1
    for _, w in ipairs(PR.WEAPON_SKILLS) do
        if isKnown(w.spell) then mask = mask + bit end
        bit = bit * 2
    end
    return PR.ToBase36(mask)
end
-- { known = false } when the game didn't say, else { known = true, skills = { ["bow"] = true, ... } }
local function DecodeWeaponSkills(value)
    local mask = type(value) == "string" and value ~= "unknown" and value:match("^[0-9a-z]+$") and tonumber(value, 36)
    if not mask then return { known = false } end
    local set = {}
    for _, w in ipairs(PR.WEAPON_SKILLS) do
        if mask % 2 == 1 then set[w.code] = true end
        mask = math.floor(mask / 2)
    end
    return { known = true, skills = set }
end

-- The rows this file reads and decodes (PR.ITEMS, Items.lua)
PR.ReadWeaponSkills, PR.DecodeWeaponSkills = ReadWeaponSkills, DecodeWeaponSkills
