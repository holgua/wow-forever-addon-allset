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

-- The tooltip shown now: AllSet's own (Hover.lua) while it shows, else the game's
function PR.ShownTip()
    local own = PR.HoverTip and _G.AllSetTooltip
    if own and own:IsShown() then return own end
    return GameTooltip
end
-- Hides both tooltips (a hover left, a window closing)
function PR.HideTips()
    if GameTooltip then GameTooltip:Hide() end
    local own = _G.AllSetTooltip
    if own then own:Hide() end
end
-- Whether a tooltip of either kind shows for this owner
function PR.TipOwnedBy(owner)
    local T = PR.ShownTip()
    return T and T:IsShown() and T:GetOwner() == owner or false
end

-- The tooltip's lines as drawn: { left, right (nil on a single line), lc, rc (colours), lfs, rfs (the font strings) };
-- T: the tooltip (the one shown now when not given)
function PR.TooltipLines(T)
    local out = {}
    T = T or PR.ShownTip()
    local n = T and T.NumLines and T:NumLines() or 0
    local name = T and T.GetName and T:GetName() or "GameTooltip"
    for i = 1, n do
        local L, R = _G[name .. "TextLeft" .. i], _G[name .. "TextRight" .. i]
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
function PR.FitTooltip(tip)
    tip = tip or GameTooltip
    local T = tip and PR.ScreenRect(tip)
    if not (T and tip.SetMinimumWidth) then return end
    local over, pad = 0, 0
    for _, ln in ipairs(PR.TooltipLines(tip)) do
        local fs = ln.lfs
        local r = fs and Shown(fs) and ln.left ~= "" and PR.ScreenRect(fs)
        if r then
            r = PR.TooltipTextRect(fs, r)
            if r[3] - T[3] > over then over, pad = r[3] - T[3], math.max(0, r[1] - T[1]) end
        end
    end
    if over <= 0 then return end
    local scale = tip.GetEffectiveScale and tip:GetEffectiveScale() or 1
    if scale <= 0 then return end
    tip:SetMinimumWidth(tip:GetWidth() + (over + pad) / scale)
    tip:Show()
end

-- Whether the game's tooltip, as wide as it is now, goes right of its owner (gap: UI units between them): it does where
-- the screen has the room, or where it has more room on the right than on the left; in screen pixels (the tooltip has a
-- scale of its own)
function PR.TooltipFitsRight(owner, gap, T)
    T = T or GameTooltip
    local o, s = PR.ScreenRect(owner), PR.ScreenRect(UIParent)
    local w = T.GetWidth and T:GetWidth()        -- its size, also while it has no place yet
    if not (o and s and w) or PR.Secret(w) then return true end
    local tipScale = T.GetEffectiveScale and T:GetEffectiveScale() or 1
    local scale = UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    return o[3] + (gap or 0) * scale + w * tipScale <= s[3] + 1 or s[3] - o[3] >= o[1] - s[1]
end

-- Shows the game's tooltip beside its owner: right of it, or left of it when the screen has no room on the right (the
-- side with more room when neither has enough). The game keeps a tooltip on the screen by pushing it back over its owner
-- (Holger's run on 265-alpha: the bag window's last slot at the screen's right, and the party panel's last column, had
-- tooltips over what they describe). fill(owner, T) fills it, again after the second SetOwner, which clears it. T: the
-- tooltip (AllSet's own for its hovers, Hover.lua; the game's when not given); the other one hides.
function PR.TooltipBeside(owner, fill, T)
    T = T or GameTooltip
    local other = T == GameTooltip and _G.AllSetTooltip or GameTooltip
    if other then other:Hide() end
    T:SetOwner(owner, "ANCHOR_RIGHT")
    fill(owner, T)
    PR.HoverShow(T)
    if PR.TooltipFitsRight(owner, nil, T) then return end
    T:SetOwner(owner, "ANCHOR_LEFT")
    fill(owner, T)
    PR.HoverShow(T)
end
