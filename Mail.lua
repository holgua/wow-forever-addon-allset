-- Layer: game
-- AllSet: the player's mail, read on this client and decoded on every other: the mail row (Holger, 9 Dec 2026,
-- refine/more-player-state: the leader tells a player with mail to fetch it first, it may hold what the run needs).
-- Unread mail the game says anywhere; how many mails the inbox holds only while the mailbox is open, so the count at
-- the last visit is kept in the saved file by character (Settings.lua, mailbox), like the trainer visits. Schema:
-- Items.lua.
local _, ns = ...
local PR = ns.PR

local Two = PR.ToBase36Two

-- MAIL_INBOX_UPDATE (the mailbox is open): keep how many mails it shows and holds. Returns true when that changed.
function PR.MailboxSeen()
    if not (GetInboxNumItems and PR.myGUID) then return false end
    local shown, total = GetInboxNumItems()
    shown, total = PR.Number(shown), PR.Number(total)
    if not shown then return false end
    total = math.max(shown, total or shown)
    local before = PR.OwnSetting("mailbox")
    if before and before.shown == shown and before.total == total then return false end
    return PR.SetOwnSetting("mailbox", { at = time and time() or 0, shown = shown, total = total })
end

-- The mail row (inline): unread "1" or "0", then in base 36, two characters each, the mails the inbox showed at the
-- last mailbox visit and the mails waiting beyond them ("??" each before any visit): "11100" unread, 37 shown, none
-- waiting; "02s0c" 100 shown, 12 waiting
function PR.ReadMail()
    if not HasNewMail then return "unknown-api" end
    local new = HasNewMail()
    if PR.Secret(new) then return "unknown-secret" end
    local visit = PR.OwnSetting("mailbox")
    local counts = visit and (Two(visit.shown) .. Two(visit.total - visit.shown)) or "????"
    return (new and "1" or "0") .. counts
end

-- { known = false }; else { known = true, unread, visited (false before any visit), shown, waiting, full }
function PR.DecodeMail(value)
    local text = type(value) == "string" and value or ""
    local unread, shown, waiting = text:match("^([01])(%w%w)(%w%w)$")
    if unread then
        shown, waiting = tonumber(shown, 36), tonumber(waiting, 36)
        return { known = true, unread = unread == "1", visited = true, shown = shown, waiting = waiting, full = waiting > 0 }
    end
    unread = text:match("^([01])%?%?%?%?$")
    if not unread then return { known = false } end
    return { known = true, unread = unread == "1", visited = false }
end
