-- Layer: presentation
-- AllSet: the party panel's geometry (Holger, 20 Dec 2026, refine/single-player-panel/task.md in the project files):
-- from the seats (each player of the party: you, online, offline, no AllSet), the focus and the party size to each
-- column's width, its paper doll's slot size and whether it shows the 3D figure or the class crest. No frames: the
-- party panel (PartyPanel.lua) draws what this says, tests/areas/party_layout.py checks every case.
--   Every free seat counts: the paper doll's slots are 37, 31, 27, 24, 22 for 1 to 5 players (an offline player is
--   still a seat), the column's content box 160 x slot / 22 and the column 15 wider (5 in, 10 to the next one).
--   An offline player's column is the squeezed one at once: slots 14, box 100, column 115, lamps only.
--   Focus (a group only): the focused column 284 (its doll the party size's slots), every other column squeezed; no focus, every column its
--   party-size width. The setting partyFocus says who: "me", "none" or a player's GUID; a player offline or without
--   AllSet can't be focused, and a focused player who left, went offline or lost AllSet has vanished (gone): the
--   panel sets the focus to "none" then (Holger, 20 Dec 2026: "the focus vanishes with them").
local _, ns = ...
local PR = ns.PR

local L = {}
PR.PartyLayoutSizes = L
L.SEAT_SLOTS = { 37, 31, 27, 24, 22 }  -- the paper doll's slots by the party's size (seats)
L.FOCUS_SLOT = 37                      -- the focused column's width is a column of 37 slots (284)
-- its paper doll: the party size's slots, so a full party's window keeps to a 900 high screen (37 slots made it 1044;
-- Holger's pick pending, 20 Dec 2026); alone the one column has 37 slots either way
L.FOCUS_DOLL_PARTY = true
L.SQUEEZED = { slot = 14, box = 100 }  -- a squeezed column: lamps, stubs, the crest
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
-- A column of slot-sized doll, box wide: its width, its thirds and halves, lamps only (squeezed) or not
local function Size(slot, box, squeezed)
    local third, half, thirds, halves = L.Parts(box)
    return { slot = slot, box = box, w = box + L.EDGE, third = third, half = half, thirds = thirds, halves = halves,
             lamp = squeezed or false, figure = not squeezed }
end
-- A full column whose doll has slots of slot
function L.Full(slot) return Size(slot, math.floor(L.BASE_BOX * slot / L.BASE_SLOT + 0.5), false) end
function L.Squeezed() return Size(L.SQUEEZED.slot, L.SQUEEZED.box, true) end

-- Whether a seat's player can be in focus, and whether a focused one has vanished
local function Focusable(seat) return seat.state ~= "offline" and seat.state ~= "missing" end

-- seats: the party in column order, each { guid, me (true for you), state (PR.State: "offline", "missing", ...) };
-- focus: the setting partyFocus. Returns { cols = { [i] = size }, focus = the focused column or nil, gone = true when
-- focus names a player who vanished, w = every column's width added up }
function PR.PartyLayout(seats, focus)
    local n = math.min(#seats, L.MAX_SEATS)
    local out = { cols = {}, w = 0 }
    if n == 0 then return out end
    local at
    if n > 1 and focus and focus ~= "none" then
        for i = 1, n do
            local s = seats[i]
            if (focus == "me" and s.me) or (focus ~= "me" and s.guid == focus) then at = i end
        end
        if at and not Focusable(seats[at]) then at = nil end
        -- a player named who isn't in the party, or is offline or without AllSet: gone (you never are)
        if not at and focus ~= "me" then out.gone = true end
    elseif n == 1 and focus and focus ~= "none" and focus ~= "me" and seats[1].guid ~= focus then
        out.gone = true                -- alone: the focused player left the group
    end
    out.focus = at
    local slot = L.SEAT_SLOTS[n]
    for i = 1, n do
        local s = seats[i]
        local c
        if s.state == "offline" then c = L.Squeezed()
        elseif at and i == at then
            c = L.Full(L.FOCUS_SLOT)
            if L.FOCUS_DOLL_PARTY then c.slot = slot end
        elseif at then c = L.Squeezed()
        else c = L.Full(slot) end
        c.offline = s.state == "offline"
        if c.offline then c.figure = false end
        out.cols[i] = c
        out.w = out.w + c.w
    end
    return out
end
