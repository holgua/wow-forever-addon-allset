-- Layer: game
-- AllSet: the player's experience, read on this client and decoded on every other: the experience row (Holger, 9 Dec
-- 2026, refine/more-player-state: the leader sees who is about to level). Rounded before it is shared, so it changes
-- about once per percent of the level, not with every kill. Schema: Items.lua.
local _, ns = ...
local PR = ns.PR

local function Number(v) return type(v) == "number" and not PR.Secret(v) and v or nil end

-- The rounding steps (the Tome of Formulae's, chapter "How values are measured") and their one-character codes on the
-- wire: the step is the largest of them not above 1% of the level's total, never below 100 (level 21, 25,000 XP: 200;
-- level 59, about 210,000: 2,000). Every AllSet reads a code as its step: another step needs a new code
local SPEC = PR.SPEC.measured.experience
local STEPS = {}
for i, code in ipairs({ "1", "2", "5", "a", "b", "c", "d" }) do STEPS[i] = { SPEC.steps[i], code } end
local STEP_BY_CODE = {}
for _, s in ipairs(STEPS) do STEP_BY_CODE[s[2]] = s[1] end
-- The step for a level's total: its size and its code
function PR.ExperienceStep(total)
    local size, code = STEPS[1][1], STEPS[1][2]
    for _, s in ipairs(STEPS) do
        if s[1] * 100 <= SPEC.most * total then size, code = s[1], s[2] end
    end
    return size, code
end

-- A count in two base-36 characters, at most 1295
local Two = PR.ToBase36Two

-- Whether this player is at the game's maximum level (no more experience to gain)
local function AtMaxLevel()
    if IsPlayerAtEffectiveMaxLevel then
        local at = IsPlayerAtEffectiveMaxLevel()
        if not PR.Secret(at) then return at == true end
    end
    local level = Number(PR.GameAPI.UnitLevel and PR.GameAPI.UnitLevel("player"))
    local max = GetMaxPlayerLevel and Number(GetMaxPlayerLevel())
    return level and max and level >= max or false
end

-- The experience row (inline): the step's code, then in base 36, two characters each, the level's total in steps
-- (nearest), the experience to the next level in steps (rounded up: never 0 while some is left) and rested in steps
-- (nearest): "23h0g08" is step 200, 25,000 in all, 3,200 to go, 1,600 rested. "M" at the maximum level.
local function ReadExperience()
    if not (UnitXP and UnitXPMax) then return "unknown-api" end
    if AtMaxLevel() then return "M" end
    local xp, max = UnitXP("player"), UnitXPMax("player")
    local rested = GetXPExhaustion and GetXPExhaustion() or 0
    if PR.Secret(xp) or PR.Secret(max) or PR.Secret(rested) then return "unknown-secret" end
    xp, max, rested = Number(xp), Number(max), Number(rested) or 0
    if not (xp and max and max > 0) then return "unknown" end
    local step, code = PR.ExperienceStep(max)
    local toGo = math.max(0, max - xp)
    return code .. Two(math.floor(max / step + 0.5)) .. Two(math.ceil(toGo / step))
        .. Two(math.floor(rested / step + 0.5))
end

-- { known = false }; { known = true, max = true } at the maximum level; else { known = true, step, total, toGo, rested }
-- in experience points (rounded to the step), and share, the whole percent of the level done (rounded down, never 100)
local function DecodeExperience(value)
    if value == "M" then return { known = true, max = true } end
    local code, t, g, r = (type(value) == "string" and value or ""):match("^(%w)(%w%w)(%w%w)(%w%w)$")
    local step = code and STEP_BY_CODE[code]
    if not step then return { known = false } end
    local total, toGo, rested = tonumber(t, 36) * step, tonumber(g, 36) * step, tonumber(r, 36) * step
    if total <= 0 then return { known = false } end
    toGo = math.min(toGo, total)
    local done = total - toGo
    return { known = true, step = step, total = total, toGo = toGo, rested = rested,
             share = done / total, percent = math.floor(done * 100 / total) }
end

-- The rows this file reads and decodes (PR.ITEMS, Items.lua)
PR.ReadExperience, PR.DecodeExperience = ReadExperience, DecodeExperience
