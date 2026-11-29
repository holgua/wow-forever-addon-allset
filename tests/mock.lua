-- Mock WoW client for one player (PullReady v1). Python sets: ROSTER, ME, RAID, NOW, COMBAT, VERSION_STR,
-- NET_SEND(prefix, msg, channel, senderName), CHAT_SEND(msg, channel).
PRINTS = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) PRINTS[#PRINTS + 1] = m end }
SlashCmdList = {}
UISpecialFrames = {}
tinsert = table.insert
LE_PARTY_CATEGORY_INSTANCE = 2
RAID_CLASS_COLORS = {}

-- generic UI object
local function Obj()
    local o = { shown = false, ev = {}, sc = {}, enabled = true }
    function o:RegisterEvent(e) self.ev[e] = true end
    function o:SetScript(k, fn) self.sc[k] = fn end
    function o:SetText(t) self.text = t end
    function o:GetText() return self.text end
    function o:Show() self.shown = true end
    function o:Hide() self.shown = false end
    function o:IsShown() return self.shown end
    function o:SetShown(v) self.shown = v end
    function o:SetEnabled(v) self.enabled = v and true or false end
    function o:SetSize(w, h) self.w, self.h = w, h end
    function o:GetPoint() return "CENTER", nil, "CENTER", 10, 20 end
    function o:CreateFontString() local fs = Obj(); fs.shown = true; return fs end
    return setmetatable(o, { __index = function() return function() end end })
end
FRAMES = {}
function CreateFrame(kind, name)
    local o = Obj()
    if kind == "Frame" and not name then FRAMES[#FRAMES + 1] = o end
    if name then _G[name] = o end
    return o
end
UIParent = Obj()
GameTooltip = Obj()
function FIRE(e, ...) for _, fr in ipairs(FRAMES) do if fr.ev[e] and fr.sc.OnEvent then fr.sc.OnEvent(fr, e, ...) end end end

-- time
TIMERS = {}
GetTime = function() return NOW end
C_Timer = { After = function(d, fn) TIMERS[#TIMERS + 1] = { due = NOW + d, fn = fn } end }
function NEXT_DUE()
    local m
    for _, t in ipairs(TIMERS) do if not m or t.due < m then m = t.due end end
    return m
end
function RUN_DUE()
    local ran = true
    while ran do
        ran = false
        for i, t in ipairs(TIMERS) do
            if t.due <= NOW + 1e-9 then table.remove(TIMERS, i); t.fn(); ran = true; break end
        end
    end
end

-- group
local function Member(unit)
    if unit == "player" then return ROSTER[ME] end
    if RAID then local i = tonumber(unit:match("^raid(%d+)$")); return i and ROSTER[i] end
    local i = tonumber(unit:match("^party(%d+)$")); if not i then return nil end
    local k = 0
    for idx = 1, #ROSTER do if idx ~= ME then k = k + 1; if k == i then return ROSTER[idx] end end end
end
IsInRaid = function() return RAID == true end
IsInGroup = function(cat) if cat == LE_PARTY_CATEGORY_INSTANCE then return false end return #ROSTER > 1 end
GetNumGroupMembers = function() return #ROSTER end
GetNumSubgroupMembers = function() return #ROSTER - 1 end
UnitExists = function(u) return Member(u) ~= nil end
UnitGUID = function(u) local m = Member(u); return m and m.guid end
UnitName = function(u) local m = Member(u); return m and m.name end
UnitClass = function(u) local m = Member(u); return m and m.class, m and m.class end
UnitIsConnected = function(u) local m = Member(u); return m and m.online end
InCombatLockdown = function() return COMBAT == true end

C_AddOns = { GetAddOnMetadata = function(_, field) if field == "Version" then return VERSION_STR end end }
C_ChatInfo = {
    RegisterAddonMessagePrefix = function(p) REGISTERED = p end,
    SendAddonMessage = function(p, m, ch)
        assert(#p <= 16, "prefix too long"); assert(#m <= 255, "addon message too long: " .. #m)
        NET_SEND(p, m, ch, ROSTER[ME].name)
    end,
}
SendChatMessage = function(m, ch) assert(#m <= 255, "chat line too long: " .. #m); CHAT_SEND(m, ch) end

local ns = {}
for _, f in ipairs({ "Comm.lua", "Core.lua", "UI.lua" }) do assert(loadfile(ADDON_DIR .. "/" .. f))("PullReady", ns) end
FIRE("ADDON_LOADED", "PullReady")
PR = ns.PR
