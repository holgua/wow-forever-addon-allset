-- How wide a text is and where it wraps, by the widths of the game's own letters (tests/game_sizes.json, handed over by
-- tests/harness.py as GAME_SIZES): one measure for every test, the fake client's GetStringWidth and GetStringHeight and
-- the visual tests' layout. Against Holger's 251-alpha run it is right to the run's own rounding, 0.1 units on average
-- over 82 texts; one width per letter, until 23 Dec 2026, was off by 3 (the middle one) and 9. Run before mock.lua.
local FACES, FONTS = GAME_SIZES.faces, GAME_SIZES.fonts
local UNKNOWN = 0.55            -- a letter the game's font hasn't: about a middling one
-- The game draws a font as high as whole screen pixels, rounded up, so on most screens its texts are a little wider than
-- their size says: 3% at size 12 on Holger's (1.862 pixels to a unit), up to 7% at size 10 on a 1080p screen at UI scale
-- 1. PIXELS: a client's pixels to a unit (one to one unless a test says otherwise)
local function Drawn(size)
    return PIXELS and math.ceil(size * PIXELS - 0.001) / PIXELS or size
end

-- The next letter at byte i: its code and the byte after it (UTF-8)
local function Letter(text, i)
    local c = text:byte(i)
    if c < 128 then return c, i + 1 end
    local c2 = (text:byte(i + 1) or 128) - 128
    if c < 224 then return (c - 192) * 64 + c2, i + 2 end
    return (c - 224) * 4096 + c2 * 64 + (text:byte(i + 2) or 128) - 128, i + 3
end

-- The width of bytes i to j: in shares of the font's size, and in game units (an inline picture's own width). Colour
-- codes take no room. No garbage for a text without a picture.
local function Measure(text, i, j, face)
    local widths, pairs_ = face.widths, face.pairs
    local w, px, prev = 0, 0, nil
    while i <= j do
        local c, after = Letter(text, i)
        local code = c == 124 and text:byte(i + 1)
        if code == 99 then i, c = i + 10, nil                                  -- |cffrrggbb
        elseif code == 114 then i, c = i + 2, nil                              -- |r
        elseif code == 84 then                                                 -- |T<file>:<height>:<width>...|t
            local _, last, h, wide = text:find("^|T[^:|]*:?(%d*):?(%d*)[^|]*|t", i)
            if last then
                px = px + (tonumber(wide) or tonumber(h) or 0)
                i, c, prev = last + 1, nil, nil
            end
        end
        if c then
            w = w + (widths[c] or UNKNOWN) + (prev and pairs_[prev * 65536 + c] or 0)
            prev, i = c, after
        end
    end
    return w, px
end

-- A text's face and size by its font: a font object's name (the game's, or one AllSet made with CreateFont) or the
-- object, and what SetFont set over it
local function FaceOfFile(file)
    return file and FACES[tostring(file):upper():match("([%w_]+)%.TTF$") or ""]
end
function FONT_FACE(font, file, size)
    local name = type(font) == "table" and rawget(font, "name") or font
    local own = type(font) == "table" and font or type(font) == "string" and not FONTS[font] and rawget(_G, font) or nil
    if type(own) == "table" then
        file, size = file or rawget(own, "file"), size or rawget(own, "fontSize")
    end
    local game = FONTS[name or ""]
    return FaceOfFile(file) or FACES[game and game[1] or "FRIZQT__"], size or game and game[2] or 12
end
-- How a text's letters stand out by its font: the colour of its shadow ({ r, g, b }) or nil, and "OUTLINE" or nil;
-- what SetShadowColor set on the text or on its font object comes first
function FONT_EDGE(font, text)
    local own = type(font) == "table" and font or type(font) == "string" and not FONTS[font] and rawget(_G, font) or nil
    local set = text and rawget(text, "shadowC") or type(own) == "table" and rawget(own, "shadowC")
    local game = FONTS[type(font) == "table" and rawget(font, "name") or font or ""]
    if not game then return set or nil end
    if game[3] == "OUTLINE" then return set or nil, "OUTLINE" end
    return set or game[3] or nil
end
-- A face's name in tests/game_sizes.json, and the game's file of it (GetFont)
local NAMES = {}
for name, face in pairs(FACES) do NAMES[face] = name end
function FACE_NAME(face) return NAMES[face] end
function FACE_FILE(face) return "Fonts\\" .. NAMES[face] .. ".TTF" end

-- What the visual tests measured already (RECORD: they place every text many times over): by face, size, width, text
local known = {}
local function Known(face, size, width)
    if not RECORD then return nil end
    local t = known
    for i = 1, 3 do
        local k = i == 1 and face or i == 2 and size or width
        t[k] = t[k] or {}
        t = t[k]
    end
    return t
end

-- The widest line of a text set on one line per paragraph
function TEXT_WIDTH(text, size, face)
    local seen = Known(face, size, "wide")
    if seen and seen[text] then return seen[text] end
    local widest, i = 0, 1
    while i <= #text + 1 do
        local stop = text:find("\n", i, true) or #text + 1
        local w, px = Measure(text, i, stop - 1, face)
        widest = math.max(widest, w * Drawn(size) + px)
        i = stop + 1
    end
    if seen then seen[text] = widest end
    return widest
end
-- How many lines a text takes at a width (nil or 0: one a paragraph), broken between words; into `breaks`, when given,
-- how many words each line has
function TEXT_LINES(text, size, width, face, breaks)
    if width == 0 then width = nil end
    local seen = not breaks and Known(face, size, width or "one line")
    if seen and seen[text] then return seen[text] end
    local lines, i, drawn = 0, 1, Drawn(size)
    while i <= #text + 1 do
        local stop = text:find("\n", i, true) or #text + 1
        lines = lines + 1
        if width or breaks then
            local from, words, at = nil, 0, i
            while true do
                local a, b = text:find("%S+", at)
                if not a or a >= stop then break end
                from = from or a
                if width and words > 0 then
                    local w, px = Measure(text, from, b, face)
                    if w * drawn + px > width + 0.01 then
                        if breaks then breaks[lines] = words end
                        lines, from, words = lines + 1, a, 0
                    end
                end
                words, at = words + 1, b + 1
            end
            if breaks then breaks[lines] = words end
        end
        i = stop + 1
    end
    if seen then seen[text] = lines end
    return lines
end
-- The widest line of a text as it wraps at a width
function TEXT_WIDEST(text, size, width, face)
    if not width or width == 0 then return TEXT_WIDTH(text, size, face) end
    local breaks, words, widest = {}, {}, 0
    TEXT_LINES(text, size, width, face, breaks)
    for a, b in text:gmatch("()%S+()") do words[#words + 1] = { a, b - 1 } end
    local at = 0
    for _, n in ipairs(breaks) do
        if n > 0 then widest = math.max(widest, TEXT_WIDTH(text:sub(words[at + 1][1], words[at + n][2]), size, face)) end
        at = at + n
    end
    return widest
end
-- Whether a word is wider than the width its text wraps in: the game cuts it short
function WORD_CUT(text, size, width, face)
    if not width or width == 0 then return false end
    for word in text:gmatch("%S+") do
        if TEXT_WIDTH(word, size, face) > width + 0.5 then return true end
    end
    return false
end
-- A text's height: 11 a line up to size 10 (the game's own, the self test of 12 Dec 2026), a larger font its size with 2
-- between two lines
function TEXT_HEIGHT(lines, size)
    if size <= 10 then return lines * 11 end
    return lines * size + (lines - 1) * 2
end
