-- Test code only: loaded by tests/harness.py after the add-on, never shipped.
local PR = AllSet

-- LOAD_CHARACTER(guid, key, literal, source): one line of a character fingerprint (CharacterFingerprint.lua, saved by
-- /allset selftest) put into this client's cache, as the network or the game would have: a shared row with its
-- fingerprint and the one announced, any other key as a value. source, when given, replaces a row's saved one (your
-- own rows were local on your client; on this one they are another player's, from the network).
function LOAD_CHARACTER(guid, key, literal, source)
    local chunk = assert(loadstring("return " .. literal))
    setfenv(chunk, {})
    local e = chunk()
    if PR.ITEM_BY_NAME[key] then
        if e.fp then PR.PutRow(guid, key, e.fp, e.value, e.unknown, source or e.source or "network") end
        if e.heard or e.fp then PR.SetHeard(guid, key, e.heard or e.fp) end
    elseif e.source then
        PR.Put(guid, key, e.value, e.source)          -- what a client finds out itself: local on every client
    end
end
