-- Layer: game
-- AllSet: the player's mail, read on this client and decoded on every other: the mail row (Holger, 9 Dec 2026,
-- refine/more-player-state: the leader tells a player with mail to fetch it first, it may hold what the run needs).
-- Unread mail the game says anywhere; how many mails the inbox holds only while the mailbox is open, so the count at
-- the last visit is kept in the saved file by character (Settings.lua, mailbox), like the trainer visits. Schema:
-- Items.lua.
local _, ns = ...
local PR = ns.PR

local function Number(v) return type(v) == "number" and not PR.Secret(v) and v or nil end

local MOST = 36 * 36 - 1
local function Two(n)
    local s = PR.ToBase36(math.max(0, math.min(MOST, n)))
    return #s < 2 and "0" .. s or s
end

-- The mailbox at this character's last visit: { at, shown, total } or nil
local function LastVisit()
    local all = PR.Setting("mailbox")
    return all and PR.myGUID and all[PR.myGUID] or nil
end

-- MAIL_INBOX_UPDATE (the mailbox is open): keep how many mails it shows and holds. Returns true when that changed.
function PR.MailboxSeen()
    if not (GetInboxNumItems and PR.myGUID) then return false end
    local shown, total = GetInboxNumItems()
    shown, total = Number(shown), Number(total)
    if not shown then return false end
    total = math.max(shown, total or shown)
    local before = LastVisit()
    if before and before.shown == shown and before.total == total then return false end
    local all = {}
    for guid, v in pairs(PR.Setting("mailbox") or {}) do all[guid] = v end
    all[PR.myGUID] = { at = time and time() or 0, shown = shown, total = total }
    return PR.SetSetting("mailbox", all)
end

-- The mail row (inline): unread "1" or "0", then in base 36, two characters each, the mails the inbox showed at the
-- last mailbox visit and the mails waiting beyond them ("??" each before any visit): "11100" unread, 37 shown, none
-- waiting; "02s0c" 100 shown, 12 waiting
local function ReadMail()
    if not HasNewMail then return "unknown-api" end
    local new = HasNewMail()
    if PR.Secret(new) then return "unknown-secret" end
    local visit = LastVisit()
    local counts = visit and (Two(visit.shown) .. Two(visit.total - visit.shown)) or "????"
    return (new and "1" or "0") .. counts
end

-- { known = false }; else { known = true, unread, visited (false before any visit), shown, waiting, full }
local function DecodeMail(value)
    local u, s, w = (type(value) == "string" and value or ""):match("^([01])(%w%w)(%w%w)$")
    local out = { known = u ~= nil, unread = u == "1" }
    if not u then
        local u2 = (type(value) == "string" and value or ""):match("^([01])%?%?%?%?$")
        if not u2 then return { known = false } end
        return { known = true, unread = u2 == "1", visited = false }
    end
    out.visited = true
    out.shown, out.waiting = tonumber(s, 36), tonumber(w, 36)
    out.full = out.waiting > 0
    return out
end

-- The rows this file reads and decodes (PR.ITEMS, Items.lua)
PR.ReadMail, PR.DecodeMail = ReadMail, DecodeMail
