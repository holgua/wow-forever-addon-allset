-- Layer: tools
-- `/allset-tests simulate` (Holger, 9 Dec 2026, refine/simulate-group/task.md; `simulate-group` until 12 Dec 2026):
-- alone, your party fills with four simulated players (SimulatedParty.lua) until no AllSet window has shown for 10 s,
-- you join a group or you /reload; AllSet draws them exactly as real ones. It is for testers looking at five players in
-- the real game, and for the self test's party steps when you are alone (SelfTest.lua holds the party while it runs).
--
-- How (way B): AllSet reaches the game's group and unit functions, the add-on send, portraits and a model's unit only
-- through its game seam (AllSet.Game, Util.lua's PR.GameAPI). AllSet-Tests puts a stand-in in for every function on the
-- seam's one list (E1) and takes them out again; AllSet holds them and knows nothing of who gives them. Every stand-in is
-- the same wrapper (E2, the guard): while the game itself says you are in a group, it answers with the game's own
-- function and a send goes to the game, so a real group is seen the moment it forms, with no gap and nothing lost; else
-- it answers for party1 to party4 from the party file. AllSet-Tests then takes the stand-ins out and the party is gone.
-- The four talk protocol 3 (docs/PROTOCOL.md) with AllSet's own encoder, decoder and fingerprint (AllSet.Network,
-- AllSet.Players): a hello every 60 s, an answer to every query that names them or nobody, rows in parts when asked,
-- changes announced faster while watched (W). Every answer arrives later on a timer, 0.1 to 0.5 s, never inside
-- AllSet's own send (B4); the send also echoes your message back as the game does. The party lives: the recording the
-- Python tests made is replayed in a loop, once a second, while the party is there; a self test run pauses it and moves
-- it one change forward at its motion step. AllSet-Tests learns no row format: a row is text, its realm times
-- ({t:...}, {t36:...}) filled in when it goes in (B2).
local _, ns = ...
local Tests = ns.Tests
local Data, Game, Network, Players, Windows = AllSet.Data, AllSet.Game, AllSet.Network, AllSet.Players, AllSet.Windows

local IDLE_END = 10           -- seconds with no AllSet window shown before the party leaves
local HEARTBEAT = 60          -- a hello from each of the four every this many seconds
local QUICK, FREQUENT = 2, 30 -- a change is announced within QUICK s (a quick item, or watched), else FREQUENT
local LEASE = 75              -- a W message counts this long (Watch.lua)
local MSG_MAX = 255           -- the most a message may be (Messages.lua)
local UNITS = { party1 = 1, party2 = 2, party3 = 3, party4 = 4 }

local sim                     -- the party while it is there, nil otherwise
local own = {}                -- [seam key] = the game's own function, for the guard
local seamKeys = {}           -- the seam's keys, from its one list

-- The game's own answer to "am I in a group?": the global, which the seam never replaces (an NPC party, a follower
-- dungeon, is a group to the game too)
local function RealGroup()
    if not IsInGroup then return false end
    if IsInGroup() then return true end
    return LE_PARTY_CATEGORY_INSTANCE ~= nil and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) and true or false
end

local function Now() return GetTime and GetTime() or 0 end
local function RealmNow()
    if GetServerTime then return GetServerTime() end
    return time and time() or 0
end
local function Base36(n)
    local digits, out = "0123456789abcdefghijklmnopqrstuvwxyz", ""
    repeat
        local r = n % 36
        out = digits:sub(r + 1, r + 1) .. out
        n = math.floor(n / 36)
    until n == 0
    return out
end
-- A row's realm times filled in (B2): {t:-75} seconds from now, {t36:+2700} the same in base 36 tens, rounded up
function Tests.FillRealmTimes(value, now)
    value = value:gsub("{t:([%+%-]%d+)}", function(off) return tostring(now + tonumber(off)) end)
    return (value:gsub("{t36:([%+%-]%d+)}", function(off) return Base36(math.ceil((now + tonumber(off)) / 10)) end))
end

local ITEM_BY_NAME, ITEM_BY_KEY = {}, {}
local function IndexItems()
    if next(ITEM_BY_NAME) then return end
    for _, item in ipairs(Data.ITEMS) do ITEM_BY_NAME[item.name], ITEM_BY_KEY[item.key] = item, item end
end

-- A row into a player's set: its value with the realm times filled in, and its fingerprint (inline: the value itself)
local function PutRow(p, name, value)
    local item = ITEM_BY_NAME[name]
    if not item then return false end
    value = Tests.FillRealmTimes(value, RealmNow())
    local fp = item.inline and value or Players.Fingerprint(value)
    local old = p.rows[name]
    if old and old.fp == fp then return false end
    p.rows[name] = { value = value, fp = fp }
    return true
end

---------------------------------------------------------------------------
-- The four on the wire
---------------------------------------------------------------------------
-- A message from one of the four reaches AllSet later, in order, 0.1 to 0.5 s after it is said (B4)
local function Deliver(p, msg)
    local s = sim
    local at = math.max(Now() + 0.1 + math.random() * 0.4, (p.lastOut or 0) + 0.02)
    p.lastOut = at
    C_Timer.After(at - Now(), function()
        if sim ~= s or RealGroup() then return end
        local kind = msg:match("^([^;]+)")
        s.said[kind] = (s.said[kind] or 0) + 1
        Game.GameEvent("CHAT_MSG_ADDON", Network.PREFIX, msg, "PARTY", p.sender)
    end)
end

-- Fingerprints into messages of this type, the ones that don't fit in F messages after it (as Comm.lua does)
local function WithFingerprints(p, kind, fields, list)
    for _, x in ipairs(list) do p.announced[x[1]] = x[2] end
    local msgs, i = {}, 1
    repeat
        fields.fingerprints = ""
        local room, field = MSG_MAX - #Network.Encode(kind, fields), ""
        while list[i] do
            local one = Network.EncodeFingerprints({ list[i] })
            if field ~= "" and #field + 1 + #one > room then break end
            field = field == "" and one or (field .. "," .. one)
            i = i + 1
        end
        fields.fingerprints = field
        msgs[#msgs + 1] = Network.Encode(kind, fields)
        kind, fields = "F", { id = p.id }
    until not list[i]
    return msgs
end

-- Every fingerprint (changedOnly: those changed since last announced; a heartbeat item only while watched)
-- The rows AllSet reads only while a watcher asks for them (the quest panel's counts and page): announced only then
local ASKED = { questCounts = true, questPage = true }
local function List(p, changedOnly)
    local list = {}
    local watched = (p.watchedUntil or 0) > Now()
    for _, item in ipairs(Data.ITEMS) do
        local row = p.rows[item.name]
        if ASKED[item.name] and not (watched and p.watchedItems[item.key]) then row = nil end
        if row and (not changedOnly or p.announced[item.name] ~= row.fp)
           and not (changedOnly and item.beat and not watched) then
            list[#list + 1] = { item.name, row.fp }
        end
    end
    return list
end

local function SendRow(p, name)
    local item, row = ITEM_BY_NAME[name], p.rows[name]
    if not (item and row) then return end
    local key = name .. "|" .. row.fp
    if p.rowSentAt[key] and Now() - p.rowSentAt[key] < 5 then return end
    p.rowSentAt[key] = Now()
    local function Head(part, parts)
        return Network.Encode("I", { id = p.id, item = item.key, fp = row.fp, part = part .. "/" .. parts, value = "" })
    end
    local room, chunks, value = MSG_MAX - #Head(99, 99), {}, row.value
    repeat
        chunks[#chunks + 1] = value:sub(1, room)
        value = value:sub(room + 1)
    until value == ""
    for i, c in ipairs(chunks) do Deliver(p, Head(i, #chunks) .. c) end
end

-- A hello (checkId: the answer to that query), or an F message with what changed and the rows after it
local function Hello(p, checkId)
    for _, msg in ipairs(WithFingerprints(p, "H", { id = p.id, checkId = checkId or "", version = AllSet.Version },
                                          List(p))) do
        Deliver(p, msg)
    end
end
local function Announce(p)
    p.announceAt = nil
    local list = List(p, true)
    if #list == 0 then return end
    local watched = (p.watchedUntil or 0) > Now()
    for _, msg in ipairs(WithFingerprints(p, "F", { id = p.id }, list)) do Deliver(p, msg) end
    for _, x in ipairs(list) do
        local item = ITEM_BY_NAME[x[1]]
        if not item.inline and (not item.onDemand or (watched and p.watchedItems[item.key])) then SendRow(p, x[1]) end
    end
end
-- A change to announce: within QUICK s when quick or watched, else FREQUENT s
local function AnnounceSoon(p, quick)
    local at = Now() + (quick and QUICK or FREQUENT)
    if not p.announceAt or at < p.announceAt then p.announceAt = at end
end

-- What one of the four does with a message AllSet sent
local function Hear(p, msg)
    local kind, m = Network.Decode(msg)
    if not kind or tonumber(m.protocol) ~= 3 then return end
    if kind == "Q" and m.checkId and m.checkId ~= "" then
        local ids = m.ids or ""
        if ids == "" or ("," .. ids .. ","):find("," .. p.id .. ",", 1, true) then Hello(p, m.checkId) end
    elseif kind == "K" and m.ids then
        local item = ITEM_BY_KEY[m.item or ""]
        if item and ("," .. m.ids .. ","):find("," .. p.id .. ",", 1, true) then SendRow(p, item.name) end
    elseif kind == "W" then
        local ids, named = m.ids or "", false
        for i = 1, #ids - 7, 8 do if ids:sub(i, i + 7) == p.id then named = true end end
        if named then
            p.watchedUntil, p.watchedItems = Now() + LEASE, {}
            for k in (m.items or ""):gmatch(".") do p.watchedItems[k] = true end
            -- the quest panel names this one to send a quest's page: that page becomes its questPage row
            local quest, sender = (m.page or ""):match("^(%d+):(%w+)$")
            local page = sender == p.id and p.pages and p.pages[tonumber(quest)]
            if page then PutRow(p, "questPage", page) end
            if #List(p, true) > 0 then AnnounceSoon(p, true) end
        elseif p.watchedUntil then
            p.watchedUntil = nil
        end
    end
end

---------------------------------------------------------------------------
-- The stand-ins (E2): the game's own answer in a real group, the party's otherwise
---------------------------------------------------------------------------
local function Player(unit) local i = sim and UNITS[unit]; return i and sim.players[i] end
local ANSWER = {
    IsInGroup = function(category)
        if LE_PARTY_CATEGORY_INSTANCE and category == LE_PARTY_CATEGORY_INSTANCE then return false end
        return true
    end,
    IsInRaid = function() return false end,
    GetNumGroupMembers = function() return 5 end,
    GetNumSubgroupMembers = function() return 4 end,
    UnitExists = function(p) return true end,
    UnitGUID = function(p) return p.guid end,
    UnitName = function(p) return p.first, p.last ~= "" and p.last or nil end,
    GetUnitName = function(p) return p.display end,
    UnitClass = function(p) return p.class, p.classFile end,
    UnitLevel = function(p) return p.level end,
    UnitFactionGroup = function(p) return p.faction, p.faction end,
    UnitGroupRolesAssigned = function(p) return p.role end,
    UnitHealthMax = function(p) return p.healthMax end,
    UnitPowerMax = function(p) return p.manaMax end,
    UnitIsConnected = function(p) return p.connected end,
    UnitIsGroupLeader = function(p) return false end,
    UnitIsGhost = function(p) return p.ghost end,
    UnitIsDead = function(p) return p.dead end,
    UnitIsAFK = function(p) return p.afk end,
    UnitIsDND = function(p) return p.dnd end,
    UnitIsVisible = function(p) return p.visible end,
    GetBestMapForUnit = function(p)
        if p.map == "same" then return own.GetBestMapForUnit and own.GetBestMapForUnit("player") end
        return p.map
    end,
}
-- The ones that take a unit: party1 to party4 answered from the party, every other unit by the game
local UNIT_FIRST = { UnitExists = true, UnitGUID = true, UnitName = true, GetUnitName = true, UnitClass = true,
                     UnitLevel = true, UnitFactionGroup = true, UnitGroupRolesAssigned = true, UnitHealthMax = true,
                     UnitPowerMax = true, UnitIsConnected = true, UnitIsGroupLeader = true, UnitIsGhost = true,
                     UnitIsDead = true, UnitIsAFK = true, UnitIsDND = true, UnitIsVisible = true, GetBestMapForUnit = true }

-- What a stand-in answers while the party is there and the game says you are alone
local function Simulated(key, ...)
    if UNIT_FIRST[key] then
        local unit = ...
        local p = Player(unit)
        if p then return ANSWER[key](p, select(2, ...)) end
        -- you lead the party you invited (C4)
        if key == "UnitIsGroupLeader" and unit == "player" then return true end
        return own[key](...)
    end
    if key == "SetPortraitTexture" then
        local tex, unit = ...
        local p = Player(unit)
        if not p then return own.SetPortraitTexture(...) end
        -- no face for a player the game doesn't have: the class icon, as AllSet draws one without a unit (B1)
        local tc = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[p.classFile]
        tex:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
        if tc then tex:SetTexCoord(tc[1], tc[2], tc[3], tc[4]) end
        return
    end
    if key == "SetModelUnit" then
        local model, unit = ...
        if not Player(unit) then return own.SetModelUnit(...) end
        if model.ClearModel then model:ClearModel() end
        return
    end
    if key == "SetModelCreature" then return own.SetModelCreature(...) end      -- a boss, the game's own
    if key == "SendAddonMessage" then
        local prefix, msg = ...
        local s = sim
        -- as the game does: your own message back to you, and to everyone in the party, a moment later
        C_Timer.After(0.05, function()
            if sim ~= s or RealGroup() then return end
            Game.GameEvent("CHAT_MSG_ADDON", prefix, msg, "PARTY", s.me)
        end)
        if prefix == Network.PREFIX then
            local kind = tostring(msg):match("^([^;]+)") or "?"
            s.heard[kind] = (s.heard[kind] or 0) + 1
            for _, p in ipairs(s.players) do
                if p.allset then
                    C_Timer.After(0.1 + math.random() * 0.4, function() if sim == s then Hear(p, msg) end end)
                end
            end
        end
        s.sent = s.sent + 1
        local R = Enum and Enum.SendAddonMessageResult
        if R and R.Success ~= nil then return R.Success end
        return true
    end
    return ANSWER[key](...)
end

local function SeamKey(entry) return (entry:match("([^.]+)$")) end
local function GameOwn(entry)
    if entry == "SetModelUnit" then return function(model, unit) model:SetUnit(unit) end end
    if entry == "SetModelCreature" then return function(model, npc) model:SetCreature(npc) end end
    local space = entry:match("^(.+)%.")
    local from = space and _G[space] or _G
    return from and from[SeamKey(entry)]
end
local function Install()
    for _, entry in ipairs(Game.GAME_API) do
        local key = SeamKey(entry)
        seamKeys[#seamKeys + 1] = key
        own[key] = GameOwn(entry)
        local game = own[key]
        Game.SetGameAPI(key, function(...)
            if RealGroup() or not sim then
                if game then return game(...) end
                return nil
            end
            return Simulated(key, ...)
        end)
    end
end
local function Uninstall()
    for _, key in ipairs(seamKeys) do Game.SetGameAPI(key, nil) end
    for i = #seamKeys, 1, -1 do seamKeys[i] = nil end
end

---------------------------------------------------------------------------
-- The party's life: the replay, the heartbeat, the endings
---------------------------------------------------------------------------
local events = CreateFrame("Frame")

local function AnyWindow()
    for _, name in ipairs({ "partyPanel", "bagWindow", "talentWindow" }) do
        local f = Windows[name]
        if f and f.IsShown and f:IsShown() then return true end
    end
    return false
end

-- Rows whose change the party panel may not show: durability is judged by the most worn item (Wear.lua), so a change
-- to another slot moves nothing (the self test's moving step skips such changes, 22 Dec 2026)
local HIDDEN_ROWS = { durability = true }
-- One recorded change put in: a row (announced as its owner's AllSet would) or a game fact (AFK: the game's event)
local function Apply(c)
    local p = sim.players[c.who]
    if not p then return end
    if c.row then
        if p.allset and PutRow(p, c.row, c.value) then
            local item = ITEM_BY_NAME[c.row]
            AnnounceSoon(p, item.quick or (p.watchedUntil or 0) > Now())
            return not HIDDEN_ROWS[c.row]
        end
    elseif c.fact then
        p[c.fact] = c.value
        Game.GameEvent("PLAYER_FLAGS_CHANGED", p.unit)
        return true
    end
end

-- The recording's next moment: every change at the next time. Returns the index of the first change put in.
local function Advance()
    local changes = sim.data.changes
    local first, at = sim.next, changes[sim.next].at
    local shows = false
    while changes[sim.next] and changes[sim.next].at == at do
        if Apply(changes[sim.next]) then shows = true end
        sim.next = sim.next + 1
    end
    return first, shows
end

local End
local function Tick()
    if not sim then return end
    if RealGroup() then return End() end
    local now = Now()
    -- the 10 s rule: no AllSet window shown, and no self test holding the party
    if AnyWindow() or sim.held then sim.idleSince = nil
    elseif not sim.idleSince then sim.idleSince = now
    elseif now - sim.idleSince >= IDLE_END then return End() end
    -- the replay, once a second, unless paused; at the cycle's end it starts again, where it ended (B6)
    if not sim.paused then
        sim.clock = sim.clock + (now - (sim.tickAt or now))
        local changes = sim.data.changes
        while changes[sim.next] and sim.clock >= changes[sim.next].at do Advance() end
        if sim.clock >= sim.data.cycle then
            sim.clock, sim.next, sim.loop = sim.clock - sim.data.cycle, 1, sim.loop + 1
        end
    end
    sim.tickAt = now
    for _, p in ipairs(sim.players) do
        if p.allset then
            if p.announceAt and now >= p.announceAt then Announce(p) end
            if now >= p.helloAt then
                p.helloAt = now + HEARTBEAT
                Hello(p)
            end
        end
    end
end
-- One timer, once a second, only while the party is there
local function Loop(s)
    if sim ~= s then return end
    Tick()
    C_Timer.After(1, function() Loop(s) end)
end

End = function()
    if not sim then return end
    sim = nil
    for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "GROUP_JOINED" }) do events:UnregisterEvent(e) end
    Uninstall()
    -- the four leave as real players leave: AllSet's roster scan forgets them (C2); in a real group AllSet already
    -- saw the game's own roster change
    Game.GameEvent("GROUP_ROSTER_UPDATE")
end

events:SetScript("OnEvent", function() if sim and RealGroup() then End() end end)

-- The four, ready to answer: each one's game facts, its rows with their fingerprints, its timers
local function Party(data)
    IndexItems()
    local players = {}
    for i, d in ipairs(data.players) do
        local p = { unit = "party" .. i, id = d.guid:sub(-8), sender = d.first .. (d.last ~= "" and ("-" .. d.last) or ""),
                    rows = {}, announced = {}, rowSentAt = {}, watchedItems = {},
                    -- the heartbeats spread over the minute, as real players' are
                    helloAt = Now() + 10 + (i - 1) * 13 }
        for k, v in pairs(d) do if k ~= "rows" then p[k] = v end end
        for _, r in ipairs(d.rows or {}) do PutRow(p, r[1], r[2]) end
        players[i] = p
    end
    return players
end

-- The four in your party, writing nothing (the self test starts them too); refused in a group (false); called again
-- while the party is there, the party panel opens again; starting opens the party panel
function Tests.SimulateGroup(data)
    if RealGroup() then return false end
    if sim then
        if Windows.ShowPartyPanel then Windows.ShowPartyPanel() end
        return true
    end
    data = data or Tests.SIMULATED_PARTY
    local name, realm = UnitName("player")
    sim = { data = data, players = Party(data), clock = 0, next = 1, loop = 0, sent = 0, tickAt = Now(),
            said = {}, heard = {},
            me = name and (realm and realm ~= "" and (name .. "-" .. realm) or name) or "" }
    Install()
    for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "GROUP_JOINED" }) do events:RegisterEvent(e) end
    local s = sim
    C_Timer.After(1, function() Loop(s) end)
    -- the roster change a real join raises (C3): AllSet checks the group by itself, as on a real join
    Game.GameEvent("GROUP_JOINED")
    Game.GameEvent("GROUP_ROSTER_UPDATE")
    if Windows.ShowPartyPanel then Windows.ShowPartyPanel() end
    return true
end

-- `/allset-tests simulate` (Holger, 12 Dec 2026: every answer formatted, Tests.Reply): the four with class and level,
-- when they leave; refused in a group in the same shape
function Tests.SimulateCommand()
    if RealGroup() then
        local n = GetNumGroupMembers and GetNumGroupMembers() or 0
        return Tests.Reply("simulate works only alone", { { "party", { { "yours", ("%d players, a real group"):format(n) } } } })
    end
    local again = sim ~= nil
    Tests.SimulateGroup()
    local party = {}
    for _, p in ipairs(sim and sim.players or {}) do
        party[#party + 1] = { p.display, ("%s %d%s"):format(p.class, p.level, p.allset and "" or ", no AllSet") }
    end
    Tests.Reply(again and "simulated party already here" or "simulated party joined",
        { { "party", party }, { "leaves", { { "after", ("%d s with no AllSet window"):format(IDLE_END) } } } })
end

-- Whether the party is there
function Tests.Simulating() return sim ~= nil end
-- The self test holds the party while it runs (the 10 s rule waits) and pauses the replay (a party standing still)
function Tests.SimulationHold(on)
    if not sim then return end
    sim.held, sim.paused = on and true or nil, on and true or nil
    sim.tickAt = Now()
end
-- The party's levels held at or under `level` (the self test's Dungeons steps, 28 Dec 2026: Brakka, a Hunter at the
-- maximum level, beside three players of about 20 leaves no dungeon an enemy that gives anybody experience, so the
-- screenshot said "ready for 0 of 36 dungeons" with every tile dim); with no level, each one back at its own. AllSet
-- sees it as a roster change. Returns whether the party is there.
function Tests.SimulationLevelCap(level)
    if not sim then return false end
    for _, p in ipairs(sim.players) do
        if level and p.level > level then
            p.fullLevel, p.level = p.fullLevel or p.level, level
        elseif not level and p.fullLevel then
            p.level, p.fullLevel = p.fullLevel, nil
        end
    end
    Game.GameEvent("GROUP_ROSTER_UPDATE")
    return true
end
-- The recording one change forward (the self test's motion step), announced at once as a watched player's would be.
-- Returns the names of the players it changed, or nil without the party.
function Tests.SimulationStep()
    if not sim or #sim.data.changes == 0 then return nil end
    if not sim.data.changes[sim.next] then sim.next, sim.loop = 1, sim.loop + 1 end
    -- the next moment that changes something the panel shows; the moments before it are put in as they come
    local first, shows = Advance()
    while not shows and sim.data.changes[sim.next] do first, shows = Advance() end
    sim.clock = sim.data.changes[first].at
    local who, seen = {}, {}
    for i = first, sim.next - 1 do
        local p = sim.players[sim.data.changes[i].who]
        if p and not seen[p] then
            seen[p] = true
            who[#who + 1] = p.display
            if p.allset and p.announceAt then Announce(p) end
        end
    end
    return who
end
-- The party's state for the tests and the sync report: the replay's place, messages AllSet sent to it
function Tests.SimulationState()
    if not sim then return nil end
    local said, heard = {}, {}
    for k, n in pairs(sim.said) do said[k] = n end
    for k, n in pairs(sim.heard) do heard[k] = n end
    -- said: the messages the four sent AllSet, by type; heard: AllSet's messages to the party, by type
    return { clock = sim.clock, next = sim.next, loop = sim.loop, sent = sim.sent, held = sim.held or false,
             paused = sim.paused or false, players = #sim.players, said = said, heard = heard }
end
-- Ends the party now (the tests; a /reload ends it too)
function Tests.SimulationEnd() End() end
