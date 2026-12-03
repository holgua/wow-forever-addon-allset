-- AllSet: the one place that defines the hidden add-on messages (prefix "AllSet", protocol 2).
--
-- Every message AllSet sends is built by PR.Encode and every message it hears is read by PR.Decode,
-- both from PR.MESSAGES below. If a message type or field isn't in this table, AllSet doesn't send it.
-- A message is its type letter and its fields, separated by ";", at most 255 bytes.
--   type    the letter that starts the message
--   name    what the message is called
--   fields  in order: { name, what it holds }. "protocol" is filled in by PR.Encode
--   from    who sends it
--   to      "group" (PARTY, RAID or INSTANCE_CHAT) or "whisper" (to one player, the group channel if the
--           game refuses the whisper)
--   when    when it is sent
-- Rules for changing them (docs/PROTOCOL.md): add new types instead of changing old ones, since old
-- clients ignore types they don't know. Every change to this table needs the user's OK.
local _, ns = ...
local PR = ns.PR

PR.MSG_MAX = 255

PR.MESSAGES = {
    { type = "Q", name = "Query", from = "the checker", to = "group",
      when = "every check (/allset, automatic on a join, login or reload, or a player whose AllSet went silent; every "
          .. "AllSet that hears a query to everyone takes part in that check and sends none of its own); again to the players "
          .. "whose answer didn't arrive, 3 times 5 s apart",
      fields = { { "checkId", "this check's id, digits" },
                 { "protocol", "2" },
                 { "guid", "the checker's GUID" },
                 { "ids", "empty: everyone answers; or the players asked again because their answer didn't arrive: the last 8 "
                   .. "characters of each GUID, comma-separated" },
                 { "fingerprints", "the checker's own, as in the answer (everyone takes part in the check, and the checker "
                   .. "sends no answer)" } } },
    { type = "A", name = "Answer", from = "every AllSet that hears a query", to = "group",
      when = "right away",
      fields = { { "checkId", "the id of the query it answers" },
                 { "protocol", "2" },
                 { "version", "the sender's AllSet version, like 0.7-alpha" },
                 { "guid", "the sender's GUID" },
                 { "fingerprints", "one name=fp per item in Items.lua, comma-separated; an inline item sends its value "
                   .. "instead of a fingerprint: addons=k7Qx2m,unspentTalentPoints=2" } } },
    { type = "H", name = "Hello", from = "every AllSet", to = "group",
      when = "on load, on joining a group, and every 60 s while in a group (the heartbeat)",
      fields = { { "protocol", "2" },
                 { "version", "the sender's AllSet version" },
                 { "guid", "the sender's GUID" },
                 { "fingerprints", "as in the answer" } } },
    { type = "F", name = "Fingerprints", from = "every AllSet", to = "group",
      when = "one of its rows changed without a reload (an add-on loaded on demand)",
      fields = { { "protocol", "2" },
                 { "guid", "the sender's GUID" },
                 { "fingerprints", "as in the answer" } } },
    { type = "K", name = "Ask", from = "a client that shows something", to = "group",
      when = "it lacks a row with the announced fingerprint and hasn't heard an ask for it or its parts; asks are gathered "
          .. "for 0.3 s by the checker, 1.5 to 2.5 s by everyone else",
      fields = { { "protocol", "2" },
                 { "guid", "the asker's GUID" },
                 { "item", "the row's name in Items.lua" },
                 { "ids", "the players who should send it: the last 8 characters of each GUID, comma-separated" } } },
    { type = "I", name = "Row", from = "the row's owner", to = "group",
      when = "its id is in an ask; at most once every 5 s per item and fingerprint",
      fields = { { "protocol", "2" },
                 { "guid", "the owner's GUID" },
                 { "item", "the row's name in Items.lua" },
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

-- The fingerprints field: { { name, fp }, ... } <-> "addons=k7Qx2m,unspentTalentPoints=2"
function PR.EncodeFingerprints(list)
    local parts = {}
    for i, x in ipairs(list) do parts[i] = x[1] .. "=" .. x[2] end
    return table.concat(parts, ",")
end

-- "addons=k7Qx2m,bags=Zm81cQ" -> { addons = "k7Qx2m", bags = "Zm81cQ" }
function PR.DecodeFingerprints(text)
    local t = {}
    for name, fp in (text or ""):gmatch("([%w_]+)=([%w_%-]+)") do t[name] = fp end
    return t
end

-- A player's id in an ask: the last 8 characters of their GUID
function PR.ShortId(guid) return (guid or ""):sub(-8) end
