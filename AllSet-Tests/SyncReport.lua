-- Layer: tools
-- AllSet: the sync report, what `/allset-tests` saves next to its results (Holger, 6 Dec 2026: the debug panel
-- went; "i don't need the UI for cache and network"). Facts only, as text lines "Category/Key = value", so a run from
-- a real group shows why a row didn't arrive, read by scripts/selftest_report.py, not on any screen.
--   Summary      Values (entries that hold a value, local and network), Size (an estimate), Last update, Oldest
--                value, Players in sync (the others with why)
--   Group table  per player in group order: Check (their answer to the last check), Last heard, then each shared
--                item's row as this client holds it (held; newer, a row held and a newer one announced; 2/3 parts
--                here; asked 2; gave up; announced; on hover / on click / on open for the rows fetched only then;
--                no row, a class that doesn't send it; none; older AllSet), and for an item not in its usual state
--                the entry: held and announced fingerprints, asks, parts arriving; then their Values and size
--   Unknown values  per player, each row whose value the game didn't give, with why
--   Reads and writes  the three keys read and written most and least, with how often on average
--   Now          combat, the last lockdown refusal, the allowance AllSet expects, the send queue, the group channel
--   Last check   the check running or the last one: when, who started it, players, answers, done or waiting
--   Load, last minute  messages, rows and traffic a second, the average row, the busiest second
--   Response time, Problems, Largest messages  from Comm.lua's counts since the add-on loaded
-- Reads the cache without counting (Players.Uncounted) and Comm.lua's counts; times are this client's clock.
local _, ns = ...
local Tests = ns.Tests
local Checks, Data, Network = AllSet.Checks, AllSet.Data, AllSet.Network
local Players, Session = AllSet.Players, AllSet.Session

-- "8 s ago", "2 min 10 s ago", "1 h 5 min ago"
function Tests.Ago(seconds)
    seconds = math.max(0, math.floor(seconds))
    if seconds < 60 then return seconds .. " s ago" end
    local m = math.floor(seconds / 60)
    if m < 60 then return ("%d min %d s ago"):format(m, seconds % 60) end
    return ("%d h %d min ago"):format(math.floor(m / 60), m % 60)
end

-- A player as the reports name them: as the windows draw the name, or the GUID
function Tests.PlayerName(guid)
    local e = Players.Peek(guid, "game.displayName") or Players.Peek(guid, "game.name")
    return e and e.value or guid
end
local Name = Tests.PlayerName

local function Bytes(v, seen)
    local t = type(v)
    if t == "string" then return #v end
    if t == "number" then return 8 end
    if t == "boolean" then return 1 end
    if t ~= "table" or seen[v] then return 0 end
    seen[v] = true
    local n = 0
    for k, x in pairs(v) do n = n + Bytes(k, seen) + Bytes(x, seen) end
    return n
end
local function Size(bytes)
    if bytes < 1024 then return bytes .. (bytes == 1 and " byte" or " bytes") end
    return ("%.1f KB"):format(bytes / 1024)
end

-- Joins "Name (a, b)" parts with ", "
local function Append(text, part) return text and (text .. ", " .. part) or part end

-- Whether this player sends the item at all: the reagent only for a class that carries one (a Rogue's weapon poison is in
-- the fight row), the fight row only for a class readiness needs it of, pet food only for a Hunter
local function Sends(guid, name)
    local e = Players.Peek(guid, "game.classFile")
    local class = e and e.value or ""
    local reagent = Data.REAGENTS[class]
    if name == "reagents" then return reagent ~= nil and not reagent.poison end
    if name == "fight" then return Data.FIGHT_CLASSES[class] ~= nil end
    if name == "petFood" then return class == "HUNTER" end
    return true
end

-- Why a player isn't in sync, or nil when every row they send is held as they announced it
local function OutOfSync(guid)
    if guid == Session.myGUID then return nil end
    local state = Checks.State(guid)
    if state == "offline" then return "Offline" end
    if state == "missing" then return "No AllSet" end
    if state == "checking" then return "Checking" end
    if Players.Get(guid, "allset.protocol") == "older" then return "older AllSet" end
    local waiting, older
    for _, item in ipairs(Data.ITEMS) do
        if not item.onDemand and Sends(guid, item.name) then      -- an onDemand row is fetched only when shown
            local status = Players.RowStatus(guid, item.name)
            if status == "older" then older = true
            elseif status ~= "here" then waiting = Append(waiting, item.name) end
        end
    end
    if waiting then return Session.hasChecked and ("waiting for " .. waiting) or "no check this session" end
    if older then return "older AllSet" end
end

-- The players in group order (yourself alone when not in a group); anyone the cache holds who isn't in the roster
-- (an encounter keeps a GUID secret) after them; the character fingerprint (CharacterFingerprint.lua) takes the same order
function Tests.ReportPlayers()
    local list, seen = {}, {}
    for _, m in ipairs(Session.Roster()) do
        if Players.HasPlayer(m.guid) and not seen[m.guid] then list[#list + 1] = m.guid; seen[m.guid] = true end
    end
    local rest = {}
    for guid in Players.EachPlayer() do if not seen[guid] then rest[#rest + 1] = guid end end
    table.sort(rest, function(a, b) return Name(a) < Name(b) end)
    for _, guid in ipairs(rest) do list[#list + 1] = guid end
    return list
end

-- The rows fetched only while the bag window shows them (a click on a Bags row); the other onDemand rows on hover
-- but talents, fetched while the details panel shows the player ("on open")
local ON_CLICK = { bagContents = true }
local ON_OPEN = { talents = true }
local CHECK_ANSWER = { you = "you", answered = "answered", noanswer = "no answer", waiting = "waiting",
                       offline = "offline" }
local EQUIPMENT_UNKNOWN = { { "itemID", "item ID unknown" }, { "itemLevel", "item level unknown" },
                            { "durability", "durability unknown" } }

-- One item's row for one player as this client holds it, and whether that is its usual state
local function CellText(guid, item)
    if not Sends(guid, item.name) then return "no row", true end
    local status = Players.RowStatus(guid, item.name)
    if status == "here" then return "held", true end
    if status == "none" then return "none", false end
    if status == "older" then return "older AllSet", false end
    if status == "newer" then return "newer AllSet", false end
    local e = Players.Peek(guid, item.name)
    local detail, usual
    local got, total = Network.PartsArriving(guid, item.name, e.heard)
    local asked, tries = Network.AskState(guid, item.name)
    if got then detail = ("%d/%d"):format(got, total)
    elseif asked == "gave up" then detail = "gave up"
    elseif asked then detail = "asked " .. tries
    elseif item.onDemand then detail, usual = ON_CLICK[item.name] and "on click" or ON_OPEN[item.name] and "on open" or "on hover", true
    else detail = "announced" end
    if e.fp then return "newer, " .. detail, false end
    return detail, usual
end

-- The entry behind a row not in its usual state: fingerprints held and announced, asks, parts arriving
local function Entry(guid, name, now)
    local e = Players.Peek(guid, name) or {}
    local r = Network.SyncRecord(guid, name) or {}
    local got, total = Network.PartsArriving(guid, name, e.heard)
    local text = ("held %s · announced %s"):format(tostring(e.fp or "none"), tostring(e.heard or "none"))
    if r.askedFp then
        text = text .. (" · asked for %s %s, %d for it, %d in all"):format(r.askedFp, Tests.Ago(now - (r.askedAt or now)),
            r.tries or 0, r.asks or 0)
    end
    if r.coveredAt then text = text .. " · counted as asked " .. Tests.Ago(now - r.coveredAt) end
    if got then text = text .. (" · %d of %d parts"):format(got, total) end
    return text
end

local function Summary(lines, players, now)
    local all, byLocal, byNet, bytes, seen = 0, 0, 0, 0, {}
    local oldest, oldestGUID, oldestKey
    for _, guid in ipairs(players) do
        for key, e in Players.EachEntry(guid) do
            if e.source and e.value ~= nil then             -- a key written nil holds no value
                all = all + 1
                if e.source == "network" then byNet = byNet + 1 else byLocal = byLocal + 1 end
                bytes = bytes + Bytes(e.value, seen)
                if not oldest or e.updatedAt < oldest or (e.updatedAt == oldest and key < oldestKey) then
                    oldest, oldestGUID, oldestKey = e.updatedAt, guid, key
                end
            end
        end
    end
    local function Add(k, v) lines[#lines + 1] = "Summary/" .. k .. " = " .. v end
    Add("Values", ("%d · %d local, %d network"):format(all, byLocal, byNet))
    Add("Size", Size(bytes))
    Add("Last update", Players.lastWriteAt and Players.HasPlayer(Players.lastWriteGUID)
        and ("%s · %s, %s"):format(Tests.Ago(now - Players.lastWriteAt), Players.lastWriteKey, Name(Players.lastWriteGUID)) or "None")
    Add("Oldest value", oldest and ("%s · %s, %s"):format(Tests.Ago(now - oldest), oldestKey, Name(oldestGUID)) or "None")
    local inSync, missing = 0, nil
    for _, guid in ipairs(players) do
        local why = OutOfSync(guid)
        if why then missing = Append(missing, ("%s (%s)"):format(Name(guid), why)) else inSync = inSync + 1 end
    end
    Add("Players in sync", ("%d of %d"):format(inSync, #players) .. (missing and (" · Missing: " .. missing) or ""))
end

local function GroupTable(lines, players, now)
    for _, guid in ipairs(players) do
        local p = "Group table/" .. Name(guid) .. "/"
        local answer = Players.Get(guid, "check.answer")
        lines[#lines + 1] = p .. "Check = " .. (CHECK_ANSWER[answer] or "none")
        local heard = Players.Get(guid, "allset.heardAt")
        lines[#lines + 1] = p .. "Last heard = " .. (heard and Tests.Ago(now - heard) or "none")
        for _, item in ipairs(Data.ITEMS) do
            local text, usual = CellText(guid, item)
            if not usual and Players.Peek(guid, item.name) then text = text .. " · " .. Entry(guid, item.name, now) end
            lines[#lines + 1] = p .. item.name .. " = " .. text
        end
        local n, bytes, seen = 0, 0, {}
        for _, e in Players.EachEntry(guid) do
            if e.source and e.value ~= nil then n = n + 1; bytes = bytes + Bytes(e.value, seen) end
        end
        lines[#lines + 1] = p .. ("Values = %d · %s"):format(n, Size(bytes))
    end
end

local function Unknown(lines, players)
    local n = #lines
    for _, guid in ipairs(players) do
        for _, item in ipairs(Data.ITEMS) do
            local e = Players.Peek(guid, item.name)
            if e and e.fp and e.unknown then
                lines[#lines + 1] = ("Unknown values/%s = %s · %s"):format(Name(guid), item.name,
                    Data.UNKNOWN_WHY[e.unknown] or Data.UNKNOWN_WHY[""])
            elseif item.name == "equipment" and e and e.fp and type(e.value) == "table" and e.value.slots then
                local gear = Players.Gear(guid) or e.value
                for _, what in ipairs(EQUIPMENT_UNKNOWN) do
                    local slots
                    for _, slot in ipairs(Data.EQUIPMENT_SLOTS) do
                        local s = gear.slots[slot]
                        if s and s[what[1]] == false then slots = Append(slots, Players.SlotName(slot)) end
                    end
                    if slots then
                        lines[#lines + 1] = ("Unknown values/%s = equipment · %s: %s"):format(Name(guid), what[2], slots)
                    end
                end
            end
        end
    end
    if #lines == n then lines[#lines + 1] = "Unknown values = None" end
end

-- How often on average since the first one: "every 30 s", "every 4 min", "once"
local function Every(c, now)
    if c.n == 1 then return "once" end
    local gap = (now - c.first) / c.n
    if gap <= 0 then return "all at once" end
    if gap < 0.1 then return "more than 10 a second" end
    if gap < 10 then return "every " .. ("%.1f"):format(gap):gsub("%.0$", "") .. " s" end
    if gap < 120 then return ("every %d s"):format(math.floor(gap + 0.5)) end
    if gap < 7200 then return ("every %d min"):format(math.floor(gap / 60 + 0.5)) end
    return ("every %d h"):format(math.floor(gap / 3600 + 0.5))
end

-- The three keys read (or written) most and least: "412 reads · every 1 s". Every key the cache holds now counts,
-- with 0 when it was never read; a key in Most isn't repeated in Least.
local TOP = 3
local function Counted(lines, counts, present, name, noun, nouns, now)
    local keys = {}
    for key in pairs(present) do keys[#keys + 1] = key end
    for key in pairs(counts) do if not present[key] then keys[#keys + 1] = key end end
    local function n(key) return counts[key] and counts[key].n or 0 end
    local function Line(sub, key)
        local c = counts[key]
        lines[#lines + 1] = ("Reads and writes/%s %s keys/%s = %s"):format(sub, name, key,
            c and ("%d %s · %s"):format(c.n, c.n == 1 and noun or nouns, Every(c, now)) or ("0 " .. nouns))
    end
    table.sort(keys, function(x, y) if n(x) ~= n(y) then return n(x) > n(y) end return x < y end)
    local shown = {}
    for i = 1, math.min(TOP, #keys) do Line("Most", keys[i]); shown[keys[i]] = true end
    table.sort(keys, function(x, y) if n(x) ~= n(y) then return n(x) < n(y) end return x < y end)
    local m = 0
    for _, key in ipairs(keys) do
        if m == TOP then break end
        if not shown[key] then Line("Least", key); m = m + 1 end
    end
end
local function ReadsAndWrites(lines, now)
    local present = {}
    for guid in Players.EachPlayer() do for key in Players.EachEntry(guid) do present[key] = true end end
    Counted(lines, Players.cacheReads, present, "read", "read", "reads", now)
    Counted(lines, Players.cacheWrites, present, "written", "write", "writes", now)
end

-- "0.8", "12", "0.02", "less than 0.01": a rate per second, never shown as 0 when something was counted
local function Rate(x)
    if x == 0 then return "0" end
    if x < 0.01 then return "less than 0.01" end
    local text = x < 0.1 and ("%.2f"):format(x) or ("%.1f"):format(x)
    return (text:gsub("%.0+$", ""))
end
local function Sec(x) return ("%.1f s"):format(x) end
-- The player a statistic is about: their name now, or the name they had then (they may have left)
local function Who(guid, name)
    if Players.HasPlayer(guid) then return Name(guid) end
    return name or guid or "Unknown"
end
local function Times(n, at, now)
    if n == 0 then return "None" end
    return ("%d %s · last %s"):format(n, n == 1 and "time" or "times", Tests.Ago(now - at))
end
local function ResponseTime(stat, withItem)
    if stat.n == 0 then return "None" end
    local who = Who(stat.worstGUID, stat.worstName)
    if withItem then who = stat.worstItem .. ", " .. who end
    return ("%s average · %s worst, %s"):format(Sec(stat.sum / stat.n), Sec(stat.worst), who)
end
local function TypeName(kind)
    local def = Network.MESSAGE_BY_TYPE[kind]
    return ("%s (%s)"):format(def and def.name or kind, kind)
end

local function Now(lines, now)
    local function Add(k, v) lines[#lines + 1] = "Now/" .. k .. " = " .. v end
    Add("Combat", Session.inCombat and "In combat" or "Not in combat")
    Add("Last lockdown", Session.lockdownAt and ("Refused " .. Tests.Ago(now - Session.lockdownAt)) or "None")
    local have, most = Network.Allowance()
    Add("Allowance", ("%d of %d messages (expected, not measured on Forever)"):format(have, most))
    local waiting, oldest = Network.QueueSize(), Network.QueueOldest()
    local kinds, queued = nil, {}
    Network.QueuedKinds(queued)
    for _, kind in ipairs(queued) do kinds = Append(kinds, TypeName(kind)) end
    Add("Waiting to send", waiting == 0 and "None" or ("%d %s · oldest queued %s · %s"):format(waiting,
        waiting == 1 and "message" or "messages", Tests.Ago(now - oldest), kinds or ""))
    Add("Channel", Session.GroupChannel() or "Not in a group")
    local leases, left = Network.WatchLeases()
    Add("Watched by", leases == 0 and "Nobody" or ("%d %s · lease ends in %d s"):format(leases,
        leases == 1 and "player" or "players", math.ceil(left)))
end

local function LastCheck(lines, now)
    local function Add(k, v) lines[#lines + 1] = "Last check/" .. k .. " = " .. v end
    local c = Session.check
    if not c then
        for _, k in ipairs({ "Check", "Started by", "Players", "Answers", "Status" }) do Add(k, "None") end
        return
    end
    Add("Check", ("%s · %s"):format(c.id, Tests.Ago(now - c.at)))
    Add("Started by", c.shared and "Another player's query"
        or (c.auto and "This client, automatically" or "This client, /allset"))
    local players, offline, asked, answered, noAnswer, waiting = 0, 0, 0, 0, nil, nil
    for _, m in ipairs(c.roster) do
        if Players.HasPlayer(m.guid) and Players.Get(m.guid, "check.at") == c.at then
            players = players + 1
            local a = Players.Get(m.guid, "check.answer")
            if a == "offline" then offline = offline + 1
            else
                asked = asked + 1
                if a == "answered" or a == "you" then answered = answered + 1
                elseif a == "noanswer" then noAnswer = Append(noAnswer, Name(m.guid))
                else waiting = Append(waiting, Name(m.guid)) end
            end
        end
    end
    Add("Players", ("%d · %s offline"):format(players, offline == 0 and "none" or tostring(offline)))
    Add("Answers", ("%d of %d"):format(answered, asked) .. (noAnswer and (" · no answer: " .. noAnswer) or "")
        .. (waiting and (" · waiting: " .. waiting) or ""))
    Add("Status", c.done and "Done" or "Waiting for answers")
end

local function Load(lines)
    local function Add(k, v) lines[#lines + 1] = "Load, last minute/" .. k .. " = " .. v end
    local t = Network.NetLoad({})
    local sec = t.seconds
    Add("Messages", ("%s/s sent · %s/s received"):format(Rate(t.sent / sec), Rate(t.received / sec)))
    Add("Rows", ("%s/s sent · %s/s received"):format(Rate(t.rowsSent / sec), Rate(t.rowsReceived / sec)))
    Add("Traffic", ("%s KB/s sent · %s KB/s received"):format(Rate(t.sentBytes / 1024 / sec),
                                                             Rate(t.receivedBytes / 1024 / sec)))
    local nRows = t.rowsSent + t.rowsReceived
    Add("Average row", nRows > 0 and Size(math.floor(t.rowBytes / nRows + 0.5)) or "None")
    local up, down, mostUp, mostDown = {}, {}, 0, 0
    Network.NetSeconds(up, down)
    for i = 1, #up do mostUp = math.max(mostUp, up[i]) end
    for i = 1, #down do mostDown = math.max(mostDown, down[i]) end
    Add("Busiest second", ("%d sent · %d received"):format(mostUp, mostDown))
end

local function Messages(lines, now)
    local net = Network.net
    local function Add(k, v) lines[#lines + 1] = k .. " = " .. v end
    Add("Response time/Answer", ResponseTime(net.answer))
    Add("Response time/Row", ResponseTime(net.row, true))
    Add("Problems/Throttled", Times(net.throttled, net.throttledAt, now))
    Add("Problems/Dropped", Times(net.dropped, net.droppedAt, now))
    -- Rows asked for that aren't here yet, per player; those asked for every time allowed are given up
    local open, gaveUp
    for guid in Players.EachPlayer() do
        local items
        for _, item in ipairs(Data.ITEMS) do
            local asked, tries = Network.AskState(guid, item.name)
            if asked == "gave up" then
                gaveUp = Append(gaveUp, ("%s (%s, asked %d times, last %s)"):format(Name(guid), item.name,
                    tries, Tests.Ago(now - (Network.SyncRecord(guid, item.name).askedAt or now))))
            elseif asked then
                items = Append(items, item.name)
            end
        end
        if items then open = Append(open, ("%s (%s)"):format(Name(guid), items)) end
    end
    Add("Problems/Open asks", open or "None")
    local arriving
    Network.EachRowArriving(function(guid, item, got, total)
        arriving = Append(arriving, ("%s (%s, %d of %d parts)"):format(Who(guid), item, got, total))
    end)
    Add("Problems/Rows arriving", arriving or "None")
    Add("Problems/Rows given up", gaveUp or "None")
    local largest = {}
    for _, l in pairs(net.largest) do largest[#largest + 1] = l end
    table.sort(largest, function(a, b)
        if a.bytes ~= b.bytes then return a.bytes > b.bytes end
        return a.kind < b.kind
    end)
    for i = 1, math.min(3, #largest) do
        local l = largest[i]
        local who = Who(l.guid, l.name)
        Add("Largest messages/" .. TypeName(l.kind), ("%s · %s"):format(Size(l.bytes), l.item and (l.item .. ", " .. who) or who))
    end
    if #largest == 0 then Add("Largest messages", "None") end
end

-- The report: a new list of "Category/Key = value" lines, in order
function Tests.SyncReport()
    local lines = {}
    Players.Uncounted(function()
        local now = GetTime()
        local players = Tests.ReportPlayers()
        Summary(lines, players, now)
        GroupTable(lines, players, now)
        Unknown(lines, players)
        ReadsAndWrites(lines, now)
        Now(lines, now)
        LastCheck(lines, now)
        Load(lines)
        Messages(lines, now)
    end)
    return lines
end
