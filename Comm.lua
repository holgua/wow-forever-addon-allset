-- Layer: network
-- AllSet: hidden add-on messages between group members: the send queue, and what AllSet does with each
-- message it hears. The message formats are defined in one place, Messages.lua (PR.MESSAGES); every
-- message here is built with PR.Encode and read with PR.Decode. Unknown types are ignored.
local _, ns = ...
local PR = ns.PR

PR.PREFIX = "AllSet"

-- Which channel reaches the whole group
PR.GROUP = "GROUP"          -- for PR.Send: the group channel at the moment the message leaves (a party may become a raid)
function PR.GroupChannel()
    local game = PR.GameAPI
    if game.IsInGroup and LE_PARTY_CATEGORY_INSTANCE and game.IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if game.IsInRaid and game.IsInRaid() then return "RAID" end
    if game.IsInGroup and game.IsInGroup() then return "PARTY" end
    return nil
end

---------------------------------------------------------------------------
-- Network statistics, for the panel's Network category. Counted as messages leave and arrive, with no table made
-- per message: the last minute is 60 one-second buckets, reused; everything else is a number per kind.
--   Load: messages, rows (whole rows, all their parts) and bytes, sent and received; a message this client sent
--   that the game echoes back to it isn't counted as received.
--   Response time, measured on this client's clock only (clocks aren't synced): Answer, from this client's query
--   (Q) leaving until a player's answer (A) arrives; Row, from this client first asking for a row (K) with that
--   fingerprint until its last part (I) has arrived and the row is whole. Average and worst since the add-on loaded.
--   Problems: messages the game refused for the throttle (each refusal; it is sent again a second later) and
--   messages given up (still waiting after a minute, or refused for good).
--   Largest messages: the longest message of each type, sent or received, since the add-on loaded.
---------------------------------------------------------------------------
local BUCKETS = 60
local bucketAt, sentN, recvN, sentB, recvB, rowsSent, rowsRecv, rowBytes = {}, {}, {}, {}, {}, {}, {}, {}
-- Bucket i emptied for second s (-1: none yet)
local function Reset(i, s)
    bucketAt[i], sentN[i], recvN[i], sentB[i], recvB[i], rowsSent[i], rowsRecv[i], rowBytes[i] = s, 0, 0, 0, 0, 0, 0, 0
end
for i = 1, BUCKETS do Reset(i, -1) end
local netStart = GetTime()

local function Bucket()
    local s = math.floor(GetTime())
    local i = s % BUCKETS + 1
    if bucketAt[i] ~= s then Reset(i, s) end
    return i
end

PR.net = {
    throttled = 0, throttledAt = nil, dropped = 0, droppedAt = nil,
    answer = { n = 0, sum = 0 },          -- worst, worstGUID, worstName
    row = { n = 0, sum = 0 },             -- worst, worstGUID, worstName, worstItem
    largest = {},                         -- [the type letter's byte] = { kind (the letter), bytes, guid, name, item }
}

local function NameOf(guid)
    local e = guid and (PR.Peek(guid, "game.displayName") or PR.Peek(guid, "game.name"))
    return e and e.value
end

local function Largest(kind, bytes, guid, item)
    local l = PR.net.largest[kind]
    if l and l.bytes >= bytes then return end
    if not l then l = {}; PR.net.largest[kind] = l end
    l.kind, l.bytes, l.guid, l.name, l.item = string.char(kind), bytes, guid, NameOf(guid), item
end

local function Note(stat, seconds, guid, item)
    stat.n, stat.sum = stat.n + 1, stat.sum + seconds
    if not stat.worst or seconds > stat.worst then
        stat.worst, stat.worstGUID, stat.worstName, stat.worstItem = seconds, guid, NameOf(guid), item
    end
end

-- A row this client asked for is whole: seconds since it was first asked for (RowSync.lua)
function PR.NoteRowTime(guid, item, seconds) Note(PR.net.row, seconds, guid, item) end

-- The last minute (or the time since the add-on loaded, if shorter): { seconds, sent, received, sentBytes,
-- receivedBytes, rowsSent, rowsReceived, rowBytes }, written into t
function PR.NetLoad(t)
    local now = GetTime()
    local from = math.floor(now) - BUCKETS + 1
    t.seconds = math.max(1, math.min(BUCKETS, now - netStart))
    t.sent, t.received, t.sentBytes, t.receivedBytes, t.rowsSent, t.rowsReceived, t.rowBytes = 0, 0, 0, 0, 0, 0, 0
    for i = 1, BUCKETS do
        if bucketAt[i] >= from then
            t.sent, t.received = t.sent + sentN[i], t.received + recvN[i]
            t.sentBytes, t.receivedBytes = t.sentBytes + sentB[i], t.receivedBytes + recvB[i]
            t.rowsSent, t.rowsReceived, t.rowBytes = t.rowsSent + rowsSent[i], t.rowsReceived + rowsRecv[i],
                                                     t.rowBytes + rowBytes[i]
        end
    end
    return t
end

-- The last minute second by second, oldest first, now last: messages sent into up and received into down (lists
-- of BUCKETS numbers, 0 for a second with none or before the add-on loaded), for the sync report
function PR.NetSeconds(up, down)
    local now = math.floor(GetTime())
    for k = 1, BUCKETS do
        local s = now - BUCKETS + k
        local i = s % BUCKETS + 1
        local here = bucketAt[i] == s
        up[k], down[k] = here and sentN[i] or 0, here and recvN[i] or 0
    end
end

-- The queries this client sent: [checkId] = when the last query of that check left
local querySentAt = {}

-- Outgoing queue: one message every 0.1 s. The game may refuse a message: over the per-prefix allowance
-- (throttle) or in restricted content (lockdown). Those are sent again every second; a message still
-- waiting after a minute is dropped, since its check is long over. A hello or F message is never dropped (a boss fight
-- can block messages for minutes, and the fingerprints are still news after it), and only the newest one waits: a new
-- one takes the place of one still waiting.
-- The queue keeps to the allowance it expects (ALLOWANCE messages at once, one more every REGEN seconds: the retail
-- numbers, not yet measured on Forever), so it waits instead of being refused, and an ask still waiting takes in
-- new asks for the same row (PR.SendAsk) instead of adding a message.
local queue, sending = {}, false
local SEND_GAP = 0.1
local RETRY = 1
local MAX_AGE = 60
local ALLOWANCE, REGEN = 10, 1
local allowance, allowanceAt = ALLOWANCE, nil

local function MyGUID() return PR.GameAPI.UnitGUID("player") or "" end
local function MyId() return PR.ShortId(MyGUID()) end
local function KeyOf(name) local item = PR.ITEM_BY_NAME[name]; return item and item.key or name end
local function NameOfKey(key) local item = key and PR.ITEM_BY_KEY[key]; return item and item.name or key end

-- Fingerprints (protocol 3): queries and hellos carry every item, F messages only those changed since they were last
-- sent; what doesn't fit in one message follows in F messages, so no message is over 255 bytes.
local announced = {}       -- [item name] = the fingerprint or inline value last sent in a Q, H or F message
-- changedOnly (an F message): the items whose fingerprint changed since they were last sent; a heartbeat item's
-- (framerate, network) only while a group member's details panel shows this player, else it waits for the next hello
local function OwnList(changedOnly)
    local list = {}
    local watched
    for _, item in ipairs(PR.ITEMS) do
        local fp = PR.OwnRow(item.name).fp
        if fp and (not changedOnly or announced[item.name] ~= fp) then
            if changedOnly and item.beat and watched == nil then watched = PR.Watched() or false end
            if not (changedOnly and item.beat and not watched) then list[#list + 1] = { item.name, fp } end
        end
    end
    return list
end

-- The messages that carry these fingerprints: the first of this type with these fields, the rest in F messages
local function WithFingerprints(kind, fields, list)
    for _, x in ipairs(list) do announced[x[1]] = x[2] end
    local msgs, i = {}, 1
    repeat
        fields.fingerprints = ""
        local room, field = PR.MSG_MAX - #PR.Encode(kind, fields), ""
        while list[i] do
            local one = PR.EncodeFingerprints({ list[i] })
            if field ~= "" and #field + 1 + #one > room then break end
            field = field == "" and one or (field .. "," .. one)
            i = i + 1
        end
        fields.fingerprints = field
        msgs[#msgs + 1] = PR.Encode(kind, fields)
        kind, fields = "F", { id = MyId() }
    until not list[i]
    return msgs
end

local resultNames
local function Outcome(result)
    -- Older clients return true/false (or nothing), newer ones an Enum.SendAddonMessageResult
    if result == nil or result == true or result == 0 then return "sent" end
    if result == false then return "throttle" end
    if not resultNames then
        resultNames = {}
        for name, value in pairs(Enum and Enum.SendAddonMessageResult or {}) do resultNames[value] = name end
    end
    local name = resultNames[result] or ""
    if name == "Success" then return "sent" end
    if name:find("Lockdown") then PR.lockdownAt = GetTime() end    -- restricted content: nobody hears anybody
    if name:find("Throttle") then return "throttle" end
    if name:find("Lockdown") then return "retry" end
    return "drop"
end

-- Rows sent without an ask (Holger, 6 Dec 2026): every AllSet in a group keeps every other player's rows (it checks
-- the group by itself), so an ask only made the row wait. A hello or F message is followed by the rows whose
-- fingerprint changed since this client last sent it: not the inline ones (their value is in it), not an onDemand row
-- unless a group member's window shows it (the watch, Watch.lua). Only while another AllSet is in the group. A client
-- that hears a fingerprint change from one it heard before asks for none of them (RowSync.lua), only for one that
-- doesn't come within ASK_AGAIN seconds.
local SendRow
-- Whether another AllSet is in the group (moved from Core.lua, review F2)
local function OtherAllSet()
    for guid in PR.EachPlayer() do
        if guid ~= PR.myGUID and PR.Get(guid, "allset.state") == "yes" then return true end
    end
    return false
end
local function PushList(list)
    if not OtherAllSet() then return nil end
    local out
    for _, x in ipairs(list) do
        local def = PR.ITEM_BY_NAME[x[1]]
        if def and not def.inline and (not def.onDemand or PR.WatchedItems()[x[1]]) then
            out = out or {}
            out[#out + 1] = x[1]
        end
    end
    return out
end

-- Take the first message off the queue, and look at the next one in wait seconds
local Pump
local function Skip(wait)
    table.remove(queue, 1)
    C_Timer.After(wait, Pump)
end

Pump = function()
    while queue[1] and not queue[1].announce and GetTime() - queue[1].at > MAX_AGE do
        table.remove(queue, 1)
        PR.net.dropped, PR.net.droppedAt = PR.net.dropped + 1, GetTime()
    end
    local item = queue[1]
    if not item then sending = false; return end
    local now = GetTime()
    allowance = math.min(ALLOWANCE, allowance + (allowanceAt and (now - allowanceAt) / REGEN or 0))
    allowanceAt = now
    if allowance < 1 then                        -- wait for the allowance instead of being refused
        C_Timer.After((1 - allowance) * REGEN + 0.01, Pump)
        return
    end
    if item.announce and item.dirty then         -- a hello or F message is built as it leaves: the newest fingerprints
        item.dirty = nil
        local list = OwnList(item.announce == "F")
        if #list == 0 then return Skip(0) end    -- nothing changed since the last one went out
        -- The rows that changed since their fingerprint was last sent follow the message (an F message holds only
        -- those; a hello may carry some): read before WithFingerprints marks them sent. A message built before but
        -- not sent (refused, then rebuilt as a hello) keeps its rows.
        local push = PushList(item.announce == "F" and list or OwnList(true))
        for _, name in ipairs(item.push or {}) do
            push = push or {}
            local have = false
            for _, n in ipairs(push) do have = have or n == name end
            if not have then push[#push + 1] = name end
        end
        item.push = push
        local msgs = WithFingerprints(item.announce, { id = MyId(), checkId = "", version = PR.VERSION }, list)
        item.msg = table.remove(msgs, 1)
        item.rest = msgs
    end
    if item.ask then
        -- Someone else asked for these rows meanwhile, or they started arriving: they come to the whole group
        local head = PR.Encode("K", { id = MyId(), item = KeyOf(item.ask), ids = "" })
        local ids = PR.StillToAsk(item.ask, item.msg:sub(#head + 1), item.at)
        if not ids then return Skip(0) end
        item.msg = head .. ids
    end
    local channel = item.channel
    if channel == PR.GROUP then channel = PR.GroupChannel() end
    if not channel then return Skip(SEND_GAP) end   -- no longer in a group: nobody to send it to
    local outcome = Outcome(PR.GameAPI.SendAddonMessage(PR.PREFIX, item.msg, channel, item.target))
    if outcome == "throttle" then PR.net.throttled, PR.net.throttledAt = PR.net.throttled + 1, now end
    if outcome == "retry" or outcome == "throttle" then
        allowance = 0                            -- the game's allowance is smaller than expected, or lockdown
        C_Timer.After(RETRY, Pump)
        return
    end
    allowance = allowance - 1
    table.remove(queue, 1)
    if outcome == "drop" then
        PR.net.dropped, PR.net.droppedAt = PR.net.dropped + 1, now
    else
        local b, bytes = Bucket(), #item.msg
        sentN[b], sentB[b] = sentN[b] + 1, sentB[b] + bytes
        if item.rowBytes then rowsSent[b], rowBytes[b] = rowsSent[b] + 1, rowBytes[b] + item.rowBytes end
        if item.query then querySentAt[item.query] = now end
        for i = #(item.rest or {}), 1, -1 do     -- fingerprints that didn't fit: right after it
            table.insert(queue, 1, { msg = item.rest[i], channel = PR.GROUP, at = item.at })
        end
        for _, name in ipairs(item.push or {}) do SendRow(nil, name) end   -- the rows that changed: after the fingerprints
        local kind = item.msg:byte(1)
        local l = PR.net.largest[kind]
        if not l or bytes > l.bytes then
            local _, m = PR.Decode(item.msg)
            Largest(kind, bytes, MyGUID(), m and NameOfKey(m.item))
        end
    end
    C_Timer.After(SEND_GAP, Pump)
end

-- A message at the end of the queue; sending starts if it had stopped
local function Queue(entry)
    queue[#queue + 1] = entry
    if not sending then sending = true; Pump() end
end

-- rowSize: on the last part of a row, the bytes of all its parts; query: on a query, its check's id
local function Enqueue(msg, channel, target, ask, rowSize, query)
    if not channel then return end
    Queue({ msg = msg, channel = channel, target = target, at = GetTime(), ask = ask, rowBytes = rowSize, query = query })
end

function PR.Send(msg, channel, target, ask) Enqueue(msg, channel, target, ask) end

-- A hello or F message: the newest fingerprints. One still waiting in the queue takes them instead (a hello stays a
-- hello, so that its version is heard too).
local function Announce(kind)
    if not PR.GroupChannel() then return end
    for _, q in ipairs(queue) do
        if q.announce then
            if kind == "H" then q.announce, q.msg = "H", "H" end
            q.dirty = true
            return
        end
    end
    Queue({ msg = kind, channel = PR.GROUP, at = GetTime(), announce = kind, dirty = true })
end

function PR.Allowance()
    local now = GetTime()
    local have = math.min(ALLOWANCE, allowance + (allowanceAt and (now - allowanceAt) / REGEN or ALLOWANCE))
    return math.max(0, math.floor(have)), ALLOWANCE
end

-- The types of the messages waiting to be sent, each once, in queue order ("K", "H"), written into t
function PR.QueuedKinds(t)
    for i = #t, 1, -1 do t[i] = nil end
    for _, q in ipairs(queue) do
        local kind = q.msg:sub(1, 1)
        local seen = false
        for _, k in ipairs(t) do if k == kind then seen = true end end
        if not seen then t[#t + 1] = kind end
    end
end

-- Messages waiting to be sent (all = false: not counting a hello or F message, which is never dropped)
function PR.QueueSize(all)
    local n = 0
    for _, q in ipairs(queue) do if all ~= false or not q.announce then n = n + 1 end end
    return n
end

-- A query to the whole group, with this client's fingerprints (everyone takes part in the check, the checker sends
-- no answer), or again to the players with these GUIDs only (their answer didn't arrive): as few messages as fit 255 bytes
function PR.SendQuery(checkId, guids)
    local id = tostring(checkId)
    for k, at in pairs(querySentAt) do                     -- answers to a check over 2 min ago aren't timed any more
        if GetTime() - at > 120 then querySentAt[k] = nil end
    end
    local function Query(ids)
        return PR.Encode("Q", { id = MyId(), checkId = checkId, ids = ids, fingerprints = "" })
    end
    if not guids or #guids == 0 then
        local msgs = WithFingerprints("Q", { id = MyId(), checkId = checkId, ids = "" }, OwnList())
        Enqueue(msgs[1], PR.GROUP, nil, nil, nil, id)
        for i = 2, #msgs do Enqueue(msgs[i], PR.GROUP) end
        return
    end
    local cur = ""
    for _, guid in ipairs(guids) do
        local short = PR.ShortId(guid)
        if cur ~= "" and #Query(cur .. "," .. short) > PR.MSG_MAX then Enqueue(Query(cur), PR.GROUP, nil, nil, nil, id); cur = "" end
        cur = cur == "" and short or (cur .. "," .. short)
    end
    if cur ~= "" then Enqueue(Query(cur), PR.GROUP, nil, nil, nil, id) end
end

-- The answer to a query: a hello that carries the query's id
local function SendAnswer(checkId)
    for _, msg in ipairs(WithFingerprints("H", { id = MyId(), checkId = checkId, version = PR.VERSION }, OwnList())) do
        PR.Send(msg, PR.GROUP)
    end
end

function PR.SendHello() Announce("H") end

function PR.SendFingerprints() Announce("F") end

-- Whether a row changed since its fingerprint was last sent (an F message would carry something)
function PR.ChangedSinceAnnounced() return #OwnList(true) > 0 end

-- A W message (Watch.lua): ids the player this client's details panel shows, or ""; keys its windows' onDemand rows.
-- One still waiting in the queue (messages blocked, or the allowance spent) is replaced: only the newest says anything.
function PR.SendWatch(ids, keys, page)
    for i = #queue, 1, -1 do
        if queue[i].watch then table.remove(queue, i) end
    end
    if not PR.GroupChannel() then return end
    -- the page field only when it names a quest (optional): a W without one is the W of before, byte for byte
    local msg = PR.Encode("W", { id = MyId(), ids = ids, items = keys, page = page })
    Queue({ msg = msg, channel = PR.GROUP, at = GetTime(), watch = true })
end

-- A row a watcher asks for anew (Watch.lua: the quest panel's rows) goes into the next F message even when its
-- fingerprint is the one sent last, and the row follows it
function PR.Unannounce(name) announced[name] = nil end

-- Ask the players with these GUIDs for a row: as few messages as fit 255 bytes each. An ask for the same row
-- that is still waiting in the queue takes in as many of them as fit.
function PR.SendAsk(item, guids, channel)
    local head = PR.Encode("K", { id = MyId(), item = KeyOf(item), ids = "" })        -- ends with ";"
    local waiting = {}
    for _, q in ipairs(queue) do
        if q.ask == item and q.channel == channel then waiting[#waiting + 1] = q end
    end
    local cur = ""
    for _, guid in ipairs(guids) do
        local id = PR.ShortId(guid)
        local merged = false
        for _, q in ipairs(waiting) do
            if ("," .. q.msg:sub(#head + 1) .. ","):find("," .. id .. ",", 1, true) then merged = true; break end
            if #q.msg + 1 + #id <= PR.MSG_MAX then q.msg = q.msg .. "," .. id; merged = true; break end
        end
        -- Two players whose GUIDs end the same (from different realms) share an id: it is asked for once, both answer
        if not merged and ("," .. cur .. ","):find("," .. id .. ",", 1, true) then merged = true end
        if not merged then
            if cur ~= "" and #head + #cur + 1 + #id > PR.MSG_MAX then PR.Send(head .. cur, channel, nil, item); cur = "" end
            cur = cur == "" and id or (cur .. "," .. id)
        end
    end
    if cur ~= "" then PR.Send(head .. cur, channel, nil, item) end
end

-- One of this client's rows, split so that no message is longer than the game allows
function PR.RowMessages(item, row)
    local head = function(part, parts)
        return PR.Encode("I", { id = MyId(), item = KeyOf(item), fp = row.fp, part = part .. "/" .. parts, value = "" })
    end
    local room = PR.MSG_MAX - #head(99, 99)
    -- the parts' ends: never inside a letter of more than one byte (a German quest's page: a message cut there is no
    -- text the game takes), else room bytes each
    local value, cuts, at = row.value, {}, 1
    repeat
        local stop = math.min(#value, at + room - 1)
        while stop > at and stop < #value do
            local b = value:byte(stop + 1)
            if not (b >= 128 and b < 192) then break end      -- the next byte starts a letter: cut here
            stop = stop - 1
        end
        cuts[#cuts + 1] = { at, stop }
        at = stop + 1
    until at > #value
    local msgs = {}
    for i, c in ipairs(cuts) do msgs[i] = head(i, #cuts) .. value:sub(c[1], c[2]) end
    return msgs
end

local lastRowSent = {}     -- ["<item>|<fp>"] = time: a row goes to the group at most once every 5 s
-- An onDemand row goes out at most every ON_DEMAND_EVERY seconds, asked for or not (bag contents are 3 to 5 parts, and
-- the bag window, watched, would ask for every loot): one asked for sooner goes out when the time is over, as it is then
local ON_DEMAND_EVERY = 6
local onDemandAt = {}
SendRow = function(askerGUID, item)
    local def = PR.ITEM_BY_NAME[item]
    if (askerGUID and not PR.UnitForGUID(askerGUID)) or not def then return end
    -- (0.01 s short of it: a timer that runs at the very moment may find a hair less, and would wait for 0 s again)
    if def.onDemand and onDemandAt[item] and GetTime() - onDemandAt[item] < ON_DEMAND_EVERY - 0.01 then
        PR.Later("row." .. item, onDemandAt[item] + ON_DEMAND_EVERY - GetTime(), function() SendRow(nil, item) end)
        return
    end
    local row = PR.OwnRow(item)
    if not row.fp then return end                            -- no such row (reagents for a Warrior)
    -- To the whole group, not whispered to the asker: everyone who lacks it takes it from the same messages
    local key = item .. "|" .. row.fp
    if lastRowSent[key] and GetTime() - lastRowSent[key] < 5 then return end
    lastRowSent[key] = GetTime()
    if def.onDemand then onDemandAt[item] = GetTime() end
    local msgs, bytes = PR.RowMessages(item, row), 0
    for _, msg in ipairs(msgs) do bytes = bytes + #msg end
    for i, msg in ipairs(msgs) do
        Enqueue(msg, PR.GROUP, nil, nil, i == #msgs and bytes or nil)   -- the row counts as sent when its last part leaves
    end
end

-- ["<guid>|<item>|<fp>"] = { parts = { [i] = text }, total, at, firstAt }: one per fingerprint, so that parts of an older and a
-- newer value arriving mixed up (the row changed while it was on its way) both complete instead of undoing each other.
-- A row that stops arriving (a part lost) is forgotten after INCOMING_MAX seconds; an ask sent again brings it whole.
local incoming = {}
local INCOMING_MAX = 30
local function Expire(key, r)
    C_Timer.After(INCOMING_MAX, function()
        if incoming[key] ~= r then return end
        if GetTime() - r.at >= INCOMING_MAX - 0.01 then incoming[key] = nil else Expire(key, r) end
    end)
end

-- How many of a row's parts are here
local function PartsHere(r)
    local got = 0
    for i = 1, r.total do if r.parts[i] then got = got + 1 end end
    return got
end

-- Rows half received right now, for the tests
function PR.RowsArriving()
    local n = 0
    for _ in pairs(incoming) do n = n + 1 end
    return n
end

-- Each row half received right now: fn(guid, item, parts here, parts in all), for the sync report
function PR.EachRowArriving(fn)
    for key, r in pairs(incoming) do
        local guid, item = key:match("^(.-)|(.-)|")
        fn(guid, item, PartsHere(r), r.total)
    end
end

-- The parts of one version of a row arriving right now: parts here, parts in all and when the first came; nil when
-- none are (the sync report, for the fingerprint announced)
function PR.PartsArriving(guid, item, fp)
    local r = fp and incoming[guid .. "|" .. item .. "|" .. fp]
    if not r then return nil end
    return PartsHere(r), r.total, r.firstAt
end

-- When the oldest message waiting to be sent was queued (nil when none is waiting)
function PR.QueueOldest()
    local oldest
    for _, q in ipairs(queue) do if not oldest or q.at < oldest then oldest = q.at end end
    return oldest
end

-- Forget half-received rows from players who left the group
function PR.ForgetIncoming(inGroup)
    for key in pairs(incoming) do
        if not inGroup[key:match("^(.-)|")] then incoming[key] = nil end
    end
end

-- Whether a query or an ask is for this player: a query to everyone, or one naming this player (asked again, the
-- answer didn't arrive); an ask naming this player
local function ForMe(ids)
    if not ids or ids == "" then return true end
    return ("," .. ids .. ","):find("," .. MyId() .. ",", 1, true) ~= nil
end

-- Incoming. sender: the name the game gives with the message (CHAT_MSG_ADDON), to tell apart two members whose GUIDs
-- end the same, and to take a message only from the player it is about (PR.SenderGUID).
local CHECK_ID_MAX = 20
function PR.OnAddonMessage(text, _, sender)
    local kind, m = PR.Decode(text)
    local protocol = kind and tonumber(m.protocol)
    -- Every message starts with its type, the protocol and the sender's id (protocol 3 on): anything else is ignored on
    -- purpose (a type this AllSet doesn't know, a broken message, one of an AllSet before protocol 3)
    if not protocol or not m.id or #m.id ~= 8 then return end
    -- a check's id goes back in the answer, so one longer than any AllSet makes is a broken message
    if m.checkId and #m.checkId > CHECK_ID_MAX then return end
    local guid = PR.SenderGUID(m.id, sender)
    if guid == MyGUID() then return end                        -- our own, echoed back
    local b, bytes = Bucket(), #text
    recvN[b], recvB[b] = recvN[b] + 1, recvB[b] + bytes
    local item = m.item and PR.ITEM_BY_KEY[m.item]
    local l = PR.net.largest[text:byte(1)]
    if not l or bytes > l.bytes then Largest(text:byte(1), bytes, guid, item and item.name or nil) end
    if not guid then return end                                -- not in the group (any more)
    -- Any message from another player's AllSet: it is still there (Core.lua watches for one that goes silent)
    if PR.HasPlayer(guid) then PR.Put(guid, "allset.heardAt", GetTime(), "network") end
    -- ... also one a check took for No AllSet (its answers lost): asked again (Core.lua)
    if kind ~= "H" and kind ~= "Q" and PR.Get(guid, "allset.state") == "no" then
        PR.Call("HeardFromNoAllSet", guid)
    end
    if protocol ~= PR.PROTOCOL then
        -- Another protocol: that player has AllSet, an older or a newer one; nothing is asked of them. Their query is
        -- answered: every AllSet from protocol 3 on reads the answer up to its fingerprints.
        if kind == "Q" and m.checkId and m.checkId ~= "" and ForMe(m.ids) then SendAnswer(m.checkId) end
        if kind == "Q" or kind == "H" then
            PR.Call("OnSeen", guid, nil)
            PR.OnFingerprints(guid, protocol > PR.PROTOCOL and "newer" or "older")
        end
        return
    end
    if kind == "Q" then
        if not m.checkId or m.checkId == "" then return end      -- broken
        -- Answer even in combat: Forever blocks some add-on messages in combat, but where it doesn't,
        -- the leader still sees this player correctly.
        if ForMe(m.ids) then
            if PR.RefreshFrequentRows() then PR.StoreOwnRows() end       -- space, food, equipment: as they are now
            SendAnswer(m.checkId)
        end
        PR.Call("OnSeen", guid, nil)                                     -- whoever asks has AllSet too
        if not m.ids or m.ids == "" then
            PR.Call("OnQueryHeard", m.checkId, guid)
            PR.OnFingerprints(guid, PR.DecodeFingerprints(m.fingerprints))
        end
    elseif kind == "H" and m.checkId and m.checkId ~= "" then  -- the answer to a query
        local asked = querySentAt[m.checkId]
        if asked then Note(PR.net.answer, GetTime() - asked, guid) end
        PR.Call("OnSeen", guid, m.version, m.checkId)
        PR.OnFingerprints(guid, PR.DecodeFingerprints(m.fingerprints))
    elseif kind == "H" then
        PR.Call("OnSeen", guid, m.version)
        PR.OnFingerprints(guid, PR.DecodeFingerprints(m.fingerprints), true, true)
        PR.OnWatchedHello(guid)       -- it may have forgotten who watches it
    elseif kind == "W" then
        PR.OnWatch(guid, m.ids or "", m.items, m.page)
    elseif kind == "F" then                                    -- only the items that changed
        PR.OnFingerprints(guid, PR.DecodeFingerprints(m.fingerprints), true, false, true)
    elseif kind == "K" then
        if not item or not m.ids then return end
        if m.ids ~= "" and ForMe(m.ids) then SendRow(guid, item.name) end
        PR.OnAskHeard(item.name, m.ids)   -- the rows come to the group: no need to ask too
    elseif kind == "I" then
        local fp, value = m.fp, m.value
        local part, total = (m.part or ""):match("^(%d+)/(%d+)$")
        part, total = tonumber(part), tonumber(total)
        if not item or not fp or fp == "" or not part or not total or part < 1 or part > total or total > 40
           or not value then return end
        local name = item.name
        if not PR.WantsRow(guid, name, fp) then return end    -- held already, or not in the group
        local key = guid .. "|" .. name .. "|" .. fp
        local r = incoming[key]
        if not r or r.total ~= total then
            r = { parts = {}, sizes = {}, total = total, firstAt = GetTime() }
            incoming[key] = r
            Expire(key, r)
        end
        r.parts[part], r.sizes[part], r.at = value, #text, GetTime()
        local got = PartsHere(r)
        PR.OnRowPart(guid, name, fp)
        if got < r.total then return end
        incoming[key] = nil
        local whole = table.concat(r.parts)
        if PR.Fingerprint(whole) ~= fp then return end          -- a part from another version of the row: dropped
        local size = 0
        for i = 1, r.total do size = size + r.sizes[i] end
        local bk = Bucket()
        rowsRecv[bk], rowBytes[bk] = rowsRecv[bk] + 1, rowBytes[bk] + size
        PR.OnRow(guid, name, fp, whole)
    end
end
