-- Layer: network
-- AllSet: the one place that defines the hidden add-on messages (prefix "AllSet", protocol 3).
--
-- Every message AllSet sends is built by PR.Encode and every message it hears is read by PR.Decode,
-- both from PR.MESSAGES below. If a message type or field isn't in this table, AllSet doesn't send it.
-- A message is its type letter and its fields, separated by ";", at most 255 bytes. Every type starts with the
-- protocol and the sender, so any message can be told apart by protocol before the rest is read.
--   type    the letter that starts the message
--   name    what the message is called
--   fields  in order: { name, what it holds }. "protocol" is filled in by PR.Encode
--   from    who sends it
--   to      "group" (PARTY, RAID or INSTANCE_CHAT)
--   when    when it is sent
-- Protocol 3 (Holger, 4 Dec 2026, before 1.0): items by their one-letter key (Items.lua), the sender by the last 8
-- characters of its GUID, the answer a hello that carries the query's id, F messages with only what changed, unknown
-- values short (PR.WireValue). Rules for changing them (docs/PROTOCOL.md): add new types and item keys instead of
-- changing old ones, since old clients ignore what they don't know; raise PR.PROTOCOL only for a change they can't.
-- From 1.0 on, every change to this table needs the user's OK.
local _, ns = ...
local PR = ns.PR

PR.PROTOCOL = 3            -- moved here from Comm.lua with the formats it numbers (review F9)

PR.MSG_MAX = 255

local SENDER = { "id", "the sender: the last 8 characters of its GUID (PR.ShortId)" }
local FINGERPRINTS = "one key=fp per item in Items.lua, comma-separated, by the item's key; an inline item sends its " ..
                     "value instead of a fingerprint, an unknown value short (PR.WireValue): a=k7Qx2m,t=2,r=?s"

PR.MESSAGES = {
    { type = "Q", name = "Query", from = "the checker", to = "group",
      when = "every check (/allset, automatic on a join, login or reload, or a player whose AllSet went silent; every "
          .. "AllSet that hears a query to everyone takes part in that check and sends none of its own); again to the players "
          .. "whose answer didn't arrive, 3 times 5 s apart",
      fields = { { "protocol", "3" }, SENDER,
                 { "checkId", "this check's id, digits" },
                 { "ids", "empty: everyone answers; or the players asked again because their answer didn't arrive: the last 8 "
                   .. "characters of each GUID, comma-separated" },
                 { "fingerprints", "the checker's own, as in the hello (everyone takes part in the check, and the checker "
                   .. "sends no answer); the ones that don't fit follow in an F message" } } },
    { type = "H", name = "Hello", from = "every AllSet", to = "group",
      when = "on load, on joining a group, every 60 s while in a group (the heartbeat), and as the answer to every query it "
          .. "hears that names it or nobody",
      fields = { { "protocol", "3" }, SENDER,
                 { "checkId", "empty for a hello; the query's id when it answers one" },
                 { "version", "the sender's AllSet version, like 0.7-alpha" },
                 { "fingerprints", FINGERPRINTS .. "; every item, the ones that don't fit in an F message right after" } } },
    { type = "F", name = "Fingerprints", from = "every AllSet", to = "group",
      when = "some of its rows changed without a reload (an add-on loaded on demand, a loot, a death): at most every 30 s "
          .. "for frequent items, every 2 s for quick ones and while a W message names this player",
      fields = { { "protocol", "3" }, SENDER,
                 { "fingerprints", "only the items that changed since the last hello or F message, as in the hello" } } },
    { type = "K", name = "Ask", from = "a client that shows something", to = "group",
      when = "it lacks a row with the announced fingerprint and hasn't heard an ask for it or its parts; asks are gathered "
          .. "for 0.3 s by the checker, 1.5 to 2.5 s by everyone else",
      fields = { { "protocol", "3" }, SENDER,
                 { "item", "the row's key in Items.lua" },
                 { "ids", "the players who should send it: the last 8 characters of each GUID, comma-separated" } } },
    { type = "W", name = "Watch", from = "a client whose AllSet window shows other players", to = "group",
      when = "a panel opens, switches player or closes, the players or windows it shows change, every 30 s while one "
          .. "stays open, and when a player shown says hello (their AllSet restarted); not while this player is AFK or "
          .. "10 minutes after the mouse was last on a panel. A player shown sends changes quickly while watched: for "
          .. "75 s after the last W naming them (Watch.lua)",
      fields = { { "protocol", "3" }, SENDER,
                 { "ids", "every player the panels show: the last 8 characters of each GUID, run together without a "
                   .. "separator (an AllSet before 9 Dec 2026 names one); empty when they show nobody else any more" },
                 { "items", "the keys of the onDemand rows its windows show (1: the talent window, b: the Bags rows, "
                   .. "c: the bag window, Q and D: the party panel's quests, C: the quest panel's counts, P: its page), "
                   .. "run together, like b1c; may be empty" },
                 { "page", "the quest the quest panel shows and the player named to send its page (questPage row): "
                   .. "<quest ID>:<the last 8 characters of their GUID>; left out when it asks for no page (an AllSet "
                   .. "before 11 Dec 2026 ignores it)", optional = true } } },
    { type = "I", name = "Row", from = "the row's owner", to = "group",
      when = "its id is in an ask, or right after its F message without one (the rows that changed); at most once every "
          .. "5 s per item and fingerprint",
      fields = { { "protocol", "3" }, SENDER,
                 { "item", "the row's key in Items.lua" },
                 { "fp", "the fingerprint of the whole value" },
                 { "part", "<part>/<parts>, like 2/3: a long value is split so that no message is over 255 bytes" },
                 { "value", "this part of the value (Items.lua says what the value is)" } } },
}

PR.MESSAGE_BY_TYPE = {}
for _, m in ipairs(PR.MESSAGES) do PR.MESSAGE_BY_TYPE[m.type] = m end

-- The message of this type, with fields from t (keyed by field name; protocol may be left out)
function PR.Encode(kind, t)
    local def = PR.MESSAGE_BY_TYPE[kind]
    local out = { kind }
    for i, field in ipairs(def.fields) do
        local v = t[field[1]]
        if v == nil and field[1] == "protocol" then v = PR.PROTOCOL end
        out[i + 1] = tostring(v == nil and "" or v)
    end
    -- a last field marked optional is left out, with its ";", when it is empty: the message of before it was added
    local last = def.fields[#def.fields]
    if last.optional and out[#out] == "" then out[#out] = nil end
    return table.concat(out, ";")
end

-- A message's type and its fields keyed by field name, or nil for a type this AllSet doesn't know.
-- Fields the message doesn't have are nil.
function PR.Decode(text)
    local parts = PR.Split(text or "", ";")
    local def = PR.MESSAGE_BY_TYPE[parts[1]]
    if not def then return nil end
    local t = {}
    for i, field in ipairs(def.fields) do t[field[1]] = parts[i + 1] end
    return def.type, t
end

-- Unknown values travel short, so an inline value stays at most 8 characters: "unknown-secret" <-> "?s"
local TO_WIRE = { unknown = "?", ["unknown-api"] = "?a", ["unknown-secret"] = "?s", ["unknown-locale"] = "?l" }
local FROM_WIRE = {}
for k, v in pairs(TO_WIRE) do FROM_WIRE[v] = k end
function PR.WireValue(value) return TO_WIRE[value] or value end
-- A reason this AllSet doesn't know ("?q", from a newer one) reads as plain unknown
function PR.FromWire(value)
    if FROM_WIRE[value] then return FROM_WIRE[value] end
    if value:sub(1, 1) == "?" then return "unknown" end
    return value
end

-- The fingerprints field: { { item name, fp or inline value }, ... } -> "a=k7Qx2m,t=2"
function PR.EncodeFingerprints(list)
    local parts = {}
    for i, x in ipairs(list) do
        local item = PR.ITEM_BY_NAME[x[1]]
        parts[i] = (item and item.key or x[1]) .. "=" .. PR.WireValue(x[2])
    end
    return table.concat(parts, ",")
end

-- "a=k7Qx2m,t=?s" -> { addons = "k7Qx2m", unspentTalentPoints = "unknown-secret" }; a key this AllSet doesn't know is
-- left out
function PR.DecodeFingerprints(text)
    local t = {}
    for key, fp in (text or ""):gmatch("([%w_]+)=([%w_%-%?]+)") do
        local item = PR.ITEM_BY_KEY[key]
        if item then t[item.name] = PR.FromWire(fp) end
    end
    return t
end

-- A player's id in an ask: the last 8 characters of their GUID
function PR.ShortId(guid) return (guid or ""):sub(-8) end

-- Whether an id is in a comma-separated list of them
function PR.HasId(ids, id) return ("," .. ids .. ","):find("," .. id .. ",", 1, true) ~= nil end
