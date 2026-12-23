-- Layer: presentation
-- AllSet: the party panel's geometry (Holger, 20 Dec 2026, refine/single-player-panel/task.md in the project files; no
-- focus, one width per party size since 23 Dec 2026, refine/remove-focus-mode/brief.md): from the seats (each player of
-- the party: you, online, offline, no AllSet) to each column's width and its paper doll's slot size. No frames: the
-- party panel (PartyPanel.lua) draws what this says, tests/areas/party_layout.py checks every case.
--   The party's size alone gives the width: the paper doll's slots are 37, 37, 37, 28, 22 for 1 to 5 players, the
--   column's content box 160 x slot / 22 and the column 15 wider (5 in, 10 to the next one): 284, 284, 284, 219, 175.
--   A player who is offline or has no AllSet has no values to show: a narrow column (slots 14, box 100, column 115)
--   with its skeleton. They are still a seat: the others keep their party size's width.
local _, ns = ...
local PR = ns.PR

local L = {}
PR.PartyLayoutSizes = L
L.SEAT_SLOTS = { 37, 37, 37, 28, 22 }  -- the paper doll's slots by the party's size (seats)
L.NARROW = { slot = 14, box = 100 }    -- a narrow column: the skeleton, the crest
L.BASE_SLOT, L.BASE_BOX = 22, 160      -- the content box is 160 at slots of 22
L.EDGE = 15                            -- a column is its content box and 15 (5 before it, 10 after)
L.THIRD_GAP, L.HALF_GAP = 5, 8         -- between two thirds (System, Talents), two halves (Food & Drinks ...)
L.MAX_SEATS = 5

-- A content box's parts: its thirds (System, Talents) and halves (Food & Drinks, Potions, Durability & Fit), each
-- { x, w } from the box's left edge; also for a box on its way to another width (the party panel glides it)
function L.Parts(box)
    local third = math.floor((box - 2 * L.THIRD_GAP) / 3)
    local half = math.floor((box - L.HALF_GAP) / 2)
    return third, half, { 0, third + L.THIRD_GAP, 2 * (third + L.THIRD_GAP) }, { 0, half + L.HALF_GAP }
end
-- A column of slot-sized doll, box wide: its width, its thirds and halves; skeleton: grey dotted outlines, no values
local function Size(slot, box, skeleton)
    local third, half, thirds, halves = L.Parts(box)
    return { slot = slot, box = box, w = box + L.EDGE, third = third, half = half, thirds = thirds, halves = halves,
             skeleton = skeleton }
end
-- The players with no values to show (PR.State)
local BARE = { offline = true, missing = true }

-- states: the party's in column order, each player's PR.State ("installed", "checking", "offline", "missing"; "leaving"
-- for a column on its way out). Returns each column's size, in the same order
function PR.PartyLayout(states)
    local n = math.min(#states, L.MAX_SEATS)
    local slot = L.SEAT_SLOTS[n]
    local cols = {}
    for i = 1, n do
        if BARE[states[i]] then cols[i] = Size(L.NARROW.slot, L.NARROW.box, true)
        else cols[i] = Size(slot, math.floor(L.BASE_BOX * slot / L.BASE_SLOT + 0.5), false) end
    end
    return cols
end
