-- Layer: presentation
-- The game's tooltip as AllSet's windows use it: its lines as drawn (PR.TooltipLines), the colour of a text
-- (PR.TextColor), a font string that wraps (PR.WrapText), where a line's text is drawn (PR.TooltipTextRect), and
-- PR.FitTooltip, which makes the tooltip as wide as its text. Moved here from TooltipChecks.lua (8 Dec 2026): the
-- windows use these while a player plays.
local _, ns = ...
local PR = ns.PR

local function Plain(t) return t and PR.PlainText(t) or "" end
local function Shown(o) return o and (not o.IsShown or o:IsShown()) end

-- The colour a text is drawn in: its first colour code ("|cffff4d4d"), else the font string's own (r, g, b)
function PR.TextColor(text, r, g, b)
    local hex = text and not PR.Secret(text) and text:match("^|c%x%x(%x%x%x%x%x%x)")
    if hex then
        return { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255 }
    end
    if r == nil or PR.Secret(r) then return nil end
    return { r, g, b }
end

-- A font string whose text wraps, top-aligned: as wide as width (nil leaves it to its anchors), justify LEFT unless given
function PR.WrapText(parent, font, width, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", font)
    if width then fs:SetWidth(width) end
    fs:SetJustifyH(justify or "LEFT")
    fs:SetJustifyV("TOP")
    fs:SetWordWrap(true)
    if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(false) end   -- wrap between words only, never inside one
    return fs
end

-- The tooltip's lines as drawn: { left, right (nil on a single line), lc, rc (colours), lfs, rfs (the font strings) }
function PR.TooltipLines()
    local out = {}
    local n = GameTooltip and GameTooltip.NumLines and GameTooltip:NumLines() or 0
    for i = 1, n do
        local L, R = _G["GameTooltipTextLeft" .. i], _G["GameTooltipTextRight" .. i]
        local lt = L and L.GetText and L:GetText()
        local rt = R and Shown(R) and R.GetText and R:GetText()
        if PR.Secret(lt) then lt = nil end
        if PR.Secret(rt) or rt == "" then rt = nil end
        local lc = L and L.GetTextColor and PR.TextColor(lt, L:GetTextColor())
        local rc = rt and R.GetTextColor and PR.TextColor(rt, R:GetTextColor()) or nil
        out[i] = { left = Plain(lt), right = rt and Plain(rt) or nil, lfs = L, rfs = rt and R or nil, lc = lc, rc = rc }
    end
    return out
end

-- Where a line's text is drawn: its font string's rect cut to the text's own width. The game gives a wrapped line's font
-- string the widest room it may have, and sizes the tooltip to the text, so the font string can stand wider than the
-- tooltip with every letter inside it (Holger's run on 189-alpha, 7 Dec 2026: the long description lines of spell and
-- item tooltips "stuck out" by the frame, the text didn't). The text is what a player sees, so it is what is checked.
function PR.TooltipTextRect(fs, r)
    local w = fs.GetStringWidth and fs:GetStringWidth()
    if not w or PR.Secret(w) or w <= 0 or w >= r[3] - r[1] then return r end
    if fs.GetJustifyH and fs:GetJustifyH() == "RIGHT" then return { r[3] - w, r[2], r[3], r[4] } end
    return { r[1], r[2], r[1] + w, r[4] }
end

-- Makes the game's tooltip as wide as its text (Holger's run on 194-alpha, 7 Dec 2026: on a spell or item tooltip the
-- game's own box came out 3 to 8 px narrower than its wrapped lines, text 774 to 921 in a box 767 to 918, the same size
-- again on every try). Measures the lines once the tooltip is shown; a line past the right edge widens the box by that
-- and the room the line keeps on the left, and the tooltip is shown again. A tooltip that already holds its text is left.
function PR.FitTooltip()
    local T = GameTooltip and PR.ScreenRect(GameTooltip)
    if not (T and GameTooltip.SetMinimumWidth) then return end
    local over, pad = 0, 0
    for _, ln in ipairs(PR.TooltipLines()) do
        local fs = ln.lfs
        local r = fs and Shown(fs) and ln.left ~= "" and PR.ScreenRect(fs)
        if r then
            r = PR.TooltipTextRect(fs, r)
            if r[3] - T[3] > over then over, pad = r[3] - T[3], math.max(0, r[1] - T[1]) end
        end
    end
    if over <= 0 then return end
    local scale = GameTooltip.GetEffectiveScale and GameTooltip:GetEffectiveScale() or 1
    if scale <= 0 then return end
    GameTooltip:SetMinimumWidth(GameTooltip:GetWidth() + (over + pad) / scale)
    GameTooltip:Show()
end

-- Whether the game's tooltip, as wide as it is now, goes right of its owner (gap: UI units between them): it does where
-- the screen has the room, or where it has more room on the right than on the left; in screen pixels (the tooltip has a
-- scale of its own)
function PR.TooltipFitsRight(owner, gap)
    local o, s = PR.ScreenRect(owner), PR.ScreenRect(UIParent)
    local w = GameTooltip.GetWidth and GameTooltip:GetWidth()        -- its size, also while it has no place yet
    if not (o and s and w) or PR.Secret(w) then return true end
    local tipScale = GameTooltip.GetEffectiveScale and GameTooltip:GetEffectiveScale() or 1
    local scale = UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    return o[3] + (gap or 0) * scale + w * tipScale <= s[3] + 1 or s[3] - o[3] >= o[1] - s[1]
end

-- Shows the game's tooltip beside its owner: right of it, or left of it when the screen has no room on the right (the
-- side with more room when neither has enough). The game keeps a tooltip on the screen by pushing it back over its owner
-- (Holger's run on 265-alpha: the bag window's last slot at the screen's right, and the party panel's last column, had
-- tooltips over what they describe). fill(owner) fills it, again after the second SetOwner, which clears it.
function PR.TooltipBeside(owner, fill)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    fill(owner)
    GameTooltip:Show()
    PR.FitTooltip()
    if PR.TooltipFitsRight(owner) then return end
    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    fill(owner)
    GameTooltip:Show()
    PR.FitTooltip()
end
