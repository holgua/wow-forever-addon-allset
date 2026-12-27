"""The party panel (PartyPanel.lua): every player of the party side by side, in the order of the game's party frames,
the party's quests by level with the Not on list and the pointed quest's
stages; the watch list that keeps it live (Watch.lua); PR.PartyQuests (Checks.lua)

Run alone: python tests/run_tests.py party_panel   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

# Holger, 9 Dec 2026 (refine/group-panel/task.md): right-click on the minimap button opens it; one column per player,
# at most 5; the header says a player's state once; "Highlight problems" (until the rework "Dim what's fine") on by
# default; a turn-in moves the quest and lights it for 3 s; pointing at a quest lights it in every column (Holger's pick
# F; the quest line's tooltip went; each player's stage on the Quests line went 10 Dec 2026).

SNAP = """function()
    local f = AllSetPartyPanel
    local out = {}
    local function A(c) return c.shown and (rawget(c, "alpha") or 1) or nil end
    for i = 1, #f.columns do
        local col = f.columns[i]
        if col.guid and col.hd.name.shown then
            local c = { guid = col.guid, name = col.hd.name:GetText(), level = col.hd.Drawn().level,
                        zone = col.hd.zone.shown and col.hd.zone:GetText() or nil,
                        state = col.hd.phrase.shown and col.hd.phrase:GetText() or "", content = col.content and true or false,
                        head = col.hd.Drawn(),
                        addons = A(col.addons), bags = A(col.bags), durability = A(col.equip[1]), fit = A(col.equip[2]),
                        durabilityText = col.equip[1].shown and col.rows.Durability and col.rows.Durability.text or nil,
                        fitText = col.equip[2].shown and col.rows.Fit and col.rows.Fit.text or nil,
                        bagsText = col.bags.shown and col.rows.Bags and col.rows.Bags.text or nil,
                        quests = {}, glow = {}, alpha = {}, status = col.status.ready.shown
                            and col.status.ready.text:GetText() or nil, words = {},
                        otherNone = col.otherNone.shown and col.otherNone.text:GetText() or nil,
                        stage = col.stage, lit = {} }
            for _, sec in ipairs({ "turnedIn", "ready", "open", "noton" }) do
                local st = col.status[sec]
                c.words[sec] = st.shown and st.text:GetText() or false
            end
            for _, sec in ipairs({ "turnedIn", "ready", "open", "noton" }) do
                local l = {}
                for _, q in ipairs(col.lines[sec]) do
                    if q.shown and q.quest then
                        l[#l + 1] = q.quest
                        c.alpha[q.quest] = rawget(q, "alpha") or 1
                        if q.glow.shown then c.glow[#c.glow + 1] = q.quest end
                        if q.pointLight.shown then c.lit[#c.lit + 1] = q.quest end
                    end
                end
                c.quests[sec] = l
            end
            out[#out + 1] = c
        end
    end
    return out
end"""


def snap(w, viewer):
    cols = w.clients[viewer].eval(SNAP)()
    res = []
    for i in range(1, len(cols) + 1):
        c = cols[i]
        res.append(dict(guid=c.guid, name=c.name, level=c.level, zone=c.zone, state=c.state, content=c.content,
                        addons=c.addons, bags=c.bags, durability=c.durability, fit=c.fit, durabilityText=c.durabilityText,
                        fitText=c.fitText, bagsText=c.bagsText, status=c.status, otherNone=c.otherNone,
                        words={k: (v or None) for k, v in c.words.items()},
                        quests={s: list(c.quests[s].values()) for s in ("turnedIn", "ready", "open", "noton")},
                        glow=list(c.glow.values()), alpha=dict(c.alpha.items()), stage=c.stage,
                        lit=list(c.lit.values())))
    return res


# Keys (architecture https://claude.ai/artifact/8Zg2DoErYKfr3pUAiYe2cp, group F): which widget draws what. Per column
# in order: its GUID, the column's own table, its x, and each quest line's table by quest ID; the column list's counts
KEYS = """function()
    local f = AllSetPartyPanel
    local out = { cols = {} }
    for i, col in ipairs(f.columns) do
        local q = {}
        for _, sec in ipairs({ "turnedIn", "ready", "open" }) do
            for _, l in ipairs(col.lines[sec]) do
                if q[l.quest] then out.twice = (out.twice or "") .. " " .. l.quest end
                q[l.quest] = tostring(l)
            end
        end
        out.cols[i] = { guid = col.guid, id = tostring(col), x = col.x, quests = q }
    end
    out.n, out.pool, out.made = f.columnList:Counts()
    return out
end"""


def keys(w, viewer):
    k = w.clients[viewer].eval(KEYS)()
    cols = [dict(guid=c.guid, id=c.id, x=c.x, quests=dict(c.quests.items())) for c in k.cols.values()]
    return dict(cols=cols, n=k.n, pool=k.pool, made=k.made, twice=k.twice)


# Every widget the panel draws, by what it shows (the same widgets whichever drew them): for "motion on equals motion
# off" (group G)
PICTURE = """function()
    local f = AllSetPartyPanel
    local out = {}
    local function Put(name, c)
        if not c then return end
        local t = c.text and c.text.GetText and c.text:GetText() or ""
        if c.bar and c.bar.shown then t = t .. "|bar " .. tostring(c.bar.text:GetText()) .. " " .. tostring(c.bar.value) end
        out[#out + 1] = table.concat({ name, tostring(c.shown), tostring(c.point), tostring(c.x), tostring(c.y),
                                       tostring(c.w), tostring(c.h), tostring(rawget(c, "alpha") or 1), t }, ";")
    end
    -- a word in place of a cell's values ("None", "None needed", "Checking..."): a font string of its own
    local function PutWord(name, fs)
        out[#out + 1] = table.concat({ name, tostring(fs.shown), tostring(fs.point), tostring(rawget(fs, "alpha") or 1),
                                       fs.shown and tostring(fs.text:GetText()) or "" }, ";")
    end
    for _, col in ipairs(f.columns) do
        local g = col.guid
        for id, c in pairs(col.head) do Put(g .. " head " .. id, c) end
        for _, k in ipairs({ "addons", "fps", "ms", "unspent", "spells", "weapons", "bags" }) do
            Put(g .. " " .. k, col[k])
        end
        for k, c in ipairs(col.equip) do Put(g .. " equip " .. k, c) end
        for k, c in ipairs(col.food) do Put(g .. " food " .. k, c) end
        for _, c in ipairs(col.others) do Put(g .. " other " .. tostring(c.key), c) end
        PutWord(g .. " others none", col.otherNone)
        for sec, fs in pairs(col.status) do PutWord(g .. " status " .. sec, fs) end
        for _, sec in ipairs({ "turnedIn", "ready", "open" }) do
            for _, q in ipairs(col.lines[sec]) do Put(g .. " quest " .. q.quest, q) end
        end
        -- the folded rows: each lamp with its colour, the quest numbers
        for _, l in ipairs(col.lamps) do
            Put(g .. " lamp " .. l.lamp, l)
            out[#out + 1] = table.concat({ g .. " lamp colour " .. l.lamp, tostring(l.r), tostring(l.g), tostring(l.b) }, ";")
        end
        Put(g .. " quest log lamp", col.qlamp)
        PutWord(g .. " quest count status", col.numWord)
    end
    for _, b in ipairs(f.bands) do
        if b.label then out[#out + 1] = "band " .. b.id .. ";" .. tostring(b.label.shown) .. ";" .. tostring(b.height) end
    end
    out[#out + 1] = "size " .. tostring(f.w) .. " " .. tostring(f.h)
    table.sort(out)
    return table.concat(out, "\\n")
end"""


def picture(w, viewer):
    return w.clients[viewer].eval(PICTURE)()


def tip(w, viewer):
    """The tooltip shown (AllSet's own or the game's) as drawn: a double line's two halves joined by two spaces"""
    T = w.g(viewer).SHOWN_TIP()
    return [T.lines[i] for i in range(1, len(T.lines) + 1)]


def watches(w, start, sender=LEAD):
    return [wire(m)[1] for s_, m, _ in w.sent[start:] if s_ == sender and m.startswith("W;")]


def model_rows(w, guid, viewer=LEAD):
    """The rows' texts as the model the columns are drawn from has them (PR.DetailsModel): {"Fit": "98%", ...}"""
    m = w.g(viewer).PR.DetailsModel(guid)
    return {r[1]: r[2] for g_ in m.groups.values() for r in g_.rows.values() if isinstance(r[1], str)}


def quest_world():
    p = party()
    p[0]["quests"] = [(135, 18, False), (153, 18, True), (103, 19, False), (9, 14, False)]
    p[1]["quests"] = [(135, 18, False), (103, 19, False), (9, 14, False)]
    p[2]["quests"] = [(65, 17, True), (135, 18, False), (153, 18, True), (103, 19, False), (9, 14, False)]
    return p


def log_in(w):
    """Every member logs in"""
    for n_ in w.clients:
        w.fire(n_, "PLAYER_ENTERING_WORLD", True, False)


def settled_party(w, leader=LEAD, wait=70):
    """Every member logs in, the leader checks, the group settles and goes on for `wait` seconds"""
    log_in(w)
    w.check(leader)
    w.settle()
    w.run(wait)
    return w


w = settled_party(World(quest_world()))
g = w.g(LEAD)
P = g.PR
A, B, C, D, E = (w.guid(n) for n in (LEAD, BORIN, CIRA, DAX, ELI))

# ---------------------------------------------------------------------------------------------------------------------
# Unit: the watch's list of ids (Watch.lua): a list of short ids run together, an AllSet finds its own in it
# ---------------------------------------------------------------------------------------------------------------------
gb = w.g(BORIN)
me = B[-8:]
for ids, name in ((me, "one id, as an AllSet before 9 Dec 2026 sends it"), (A[-8:] + me, "its id second in a list"),
                  (me + C[-8:] + E[-8:], "its id first of three")):
    gb.PR.OnWatch(A, ids, "b")
    check(gb.PR.Watched(), "watch list: Borin's AllSet is watched by %s" % name)
    gb.PR.OnWatch(A, "", "")
for ids, name in ((C[-8:] + E[-8:], "a list without it"), (C[-8:] + me[:4], "half of its id at the end"),
                  (C[-4:] + me + "abcd", "its id not on an 8-character step")):
    gb.PR.OnWatch(A, ids, "b")
    check(not gb.PR.Watched(), "watch list: Borin's AllSet is not watched by %s" % name)
    gb.PR.OnWatch(A, "", "")

# ---------------------------------------------------------------------------------------------------------------------
# Unit: PR.PartyQuests (Checks.lua): who's known, each quest's sections and level, the quests that are fine, the quests
# the party is on (usual: at least two known players, more than half of them)
# ---------------------------------------------------------------------------------------------------------------------
open_turned_in(w)
P.ShowPartyPanel()                         # the lists are fetched while the panel shows them
play(w, LEAD, 6)
ch = P.PartyQuests(w.clients[LEAD].table_from([A, B, C, D, E]))
check(ch.nKnown == 3 and ch.known[A] and ch.known[B] and ch.known[C] and not ch.known[D] and not ch.known[E],
      "party quests: known are the players with AllSet whose quest list is here; Dax (no AllSet), Eli (offline) "
      "aren't: %r" % [k for k in ch.known.keys()])
q = ch.quests
check(q[135].count == 3 and q[135].usual,
      "party quests: a quest open for all three known players: the party is on it")
check(q[153].count == 2 and q[153].sections[A] == "ready" and q[153].sections[C] == "ready"
      and q[153].usual and q[153].level == 18,
      "party quests: a quest Borin doesn't have, ready for the other two; two of three: usual")
check(q[65].count == 1 and not q[65].usual,
      "party quests: a quest only Cira has: the party isn't on it")

# ---------------------------------------------------------------------------------------------------------------------
# Integration: the columns, their order, the header states
# ---------------------------------------------------------------------------------------------------------------------
s = snap(w, LEAD)
check([c["guid"] for c in s] == [A, B, C, D, E] == list(P.FrameOrder().values()),
      "party panel: one column per player, in the order of the game's party frames: %r" % [c["name"] for c in s])
check([c["name"] for c in s] == [LEAD, BORIN, CIRA, DAX, ELI], "party panel: each column's name in its header")
check(s[0]["level"] == "21" and s[0]["zone"] == "Westfall" and s[0]["content"],
      "party panel: the header's Level 21 line and its zone line: %r %r" % (s[0]["level"], s[0]["zone"]))
check(s[3]["state"] == "No AllSet" and not s[3]["content"] and s[3]["status"] is None and s[3]["otherNone"] is None
      and not any(s[3]["quests"].values()) and not any(s[3]["words"].values()),
      "party panel: a player without AllSet says it once in the header, no value below: %r" % s[3]["state"])
check(s[4]["state"].startswith("Offline") and s[4]["zone"] is None and not s[4]["content"],
      "party panel: an offline player says it once in the header, no zone, the column empty: %r" % s[4]["state"])
check(all(c["content"] and c["addons"] is not None and c["bags"] is not None for c in s[:3]),
      "party panel: a player with AllSet has every row")

# Rows: every key and every cell is centred on its row (Holger, 9 Dec 2026: "System" sat too high on its stripe): anchored
# by its left middle to the row's frame, which is as tall as the row, so a tall row (Talents) centres a short cell too
CENTRE = """function()
    local f = AllSetPartyPanel
    local bad, n = {}, 0
    local function Mid(o, band, drop)
        return o.point == "LEFT" and o.rel == band.frame and o.relPoint == "LEFT" and o.y == (drop and -f.grid.drop or 0)
    end
    for _, b in ipairs(f.bands) do
        if b.label and b.frame:GetHeight() ~= b.height then bad[#bad + 1] = b.id .. " frame height" end
        if b.label and (b.key or b.cat) and b.label.x ~= f.fold.keyX then bad[#bad + 1] = b.id .. " key at x " .. b.label.x end
        if b.cat then
            -- a section's header row 8 below its band's top, the arrow and the name on its middle by their letters
            -- (Holger's S6, 15 Dec 2026), the names on the keys' x (23)
            n = n + 1
            local r = b.row
            if not (r.rel == b.frame and r.point == "TOPLEFT" and r.y == -b.above and b.above == (b.id == "basics" and f.fold.first or f.fold.above) and r:GetHeight() == f.fold.row
                    and b.label.rel == r and b.label.point == "LEFT" and b.label.y == -f.grid.drop
                    and b.arrow.rel == r and b.arrow.point == "LEFT" and b.arrow.y == -f.grid.drop) then
                bad[#bad + 1] = b.id .. " header"
            end
        elseif b.label and b.quests then
            -- a quest section's key at the top of its band, on its first quest (Holger, 9 Dec 2026), the same top as
            -- the first line (Holger, 10 Dec 2026)
            n = n + 1
            local l = b.label
            if not (l.point == "TOPLEFT" and l.rel == b.frame and l.y == -f.grid.pad) then bad[#bad + 1] = b.id .. " key" end
        elseif b.label then
            -- a key's words on their letters (the 12-unit grid, Holger's pick B, 11 Dec 2026): GRID.drop below the middle
            n = n + 1
            if not Mid(b.label, b, true) then bad[#bad + 1] = b.id .. " key" end
        end
    end
    local at = {}
    for _, b in ipairs(f.bands) do at[b.frame] = b end
    for _, col in ipairs(f.columns) do
        if col.guid and col.content then
            for _, c in ipairs(col.drawnCells) do
                if c.shown then
                    n = n + 1
                    local band = at[c.rel]
                    if not (band and band.key and Mid(c, band)) then bad[#bad + 1] = tostring(c.key) end
                end
            end
        end
    end
    return { n = n, bad = table.concat(bad, ", ") }
end"""
r = w.clients[LEAD].eval(CENTRE)()
check(r.n > 20 and r.bad == "", "party panel rows: every key and every cell centred on its row, a quest section's key "
      "at its top, every key and section name at x 23, every header row 8 down its band, Basics' on the inset's top (%d checked): %s" % (r.n, r.bad))

CF = g.LOAD_TESTS().CenterFault
check(CF(10, 24, 0, 34) is None and CF(11, 25, 0, 34) is None and CF(9, 23, 0, 34) is None
      and "high" in CF(12, 26, 0, 34) and "low" in CF(8, 22, 0, 34) and CF(None, None, 0, 1) is None,
      "CenterFault: a text 1 px off the middle of its row passes, 2 px off fails, says which way")

# The grid (Holger's pick B, 11 Dec 2026, the design review's findings 2, 3, 7, 8, todos T1 and T3): every cell inside
# its column's content box, 0 to 160, its left edge at 0, 55, 84 or 110 (an icon is in its bar since 15 Dec 2026); every band's top and
# height a whole number of 12-unit steps from System's top; no "|" between the values. With five columns, and again
# with a value that wraps in one column: that row one step taller (36), every row below one step lower, still on the beat
GRID_CHECK = """function()
    local f = AllSetPartyPanel
    local G, bad, n, out = f.grid, {}, 0, { tops = {}, heights = {} }
    local sys
    for _, b in ipairs(f.bands) do if b.id == "system" then sys = -b.frame.y end end
    for _, b in ipairs(f.bands) do
        out.tops[b.id], out.heights[b.id] = -b.frame.y - sys, b.height
        if not b.head and -b.frame.y - sys >= 0 then   -- from System down: Basics' header sits above where it starts
            local top = -b.frame.y - sys
            if top % G.unit ~= 0 or b.height % G.unit ~= 0 then bad[#bad + 1] = b.id .. " at " .. top .. ", " .. b.height end
            if b.frame:GetHeight() ~= b.height then bad[#bad + 1] = b.id .. " frame" end
        end
    end
    local left = { [0] = true, [55] = true, [84] = true, [110] = true }
    local function In(what, c, x0, w)
        n = n + 1
        local l = x0
        if not left[l] then bad[#bad + 1] = what .. " starts at " .. l end
        if x0 + w > G.box then bad[#bad + 1] = what .. " ends at " .. (x0 + w) end
    end
    for _, col in ipairs(f.columns) do
        if col.guid and col.content then
            local x = col.drawX
            for _, c in ipairs(col.drawnCells) do
                if c.shown then In(tostring(c.key), c, c.x - x, c:GetWidth()) end
            end
            for _, sec in ipairs({ "turnedIn", "ready", "open", "noton" }) do
                for _, q in ipairs(col.lines[sec]) do In("quest line", q, q.x - x, q:GetWidth()) end
                local st = col.status[sec]
                if st.shown then In(sec .. " word", st, st.x - x, st:GetWidth()) end
            end
            if col.otherNone.shown then In("Others words", col.otherNone, col.otherNone.x - x, col.otherNone:GetWidth()) end
            In("experience bar", col.hd.barEdge, col.hd.barEdge.x, col.hd.barEdge:GetWidth())
            if col.seps then bad[#bad + 1] = "separators" end
        end
    end
    out.n, out.bad = n, table.concat(bad, ", ")
    return out
end"""
gr = w.clients[LEAD].eval(GRID_CHECK)()
check(gr.n > 60 and gr.bad == "" and gr.heights["system"] == 24 and gr.heights["talents"] == 24
      and gr.heights["consumables"] == 36 and gr.heights["basics"] == 32 and gr.heights["food"] == 24,
      "grid: five columns, every cell inside 0 to 160 of its column, left edges at 0, 55, 84 or 110, every band on the "
      "12-unit beat (%d cells): %s" % (gr.n, gr.bad))
most_ = max(len(c["quests"]["open"]) for c in snap(w, LEAD))
check(most_ > 1 and gr.heights["open"] == 12 * most_ + 12,
      "grid: a quest section is 12 per line plus 12 (6 above, 6 below): %d lines, %r" % (most_, gr.heights["open"]))
# Cira's "Spells to learn" says "12, 5 new spells" in words, no bar: two lines in its 50-wide cell
w.clients[LEAD].execute("""
    local model = PR.DetailsModel
    WRAP_GUID = %r
    PR.DetailsModel = function(guid)
        local m = model(guid)
        if m and guid == WRAP_GUID then
            for _, gr in ipairs(m.groups) do
                for _, e in ipairs(gr.rows) do
                    if e[1] == "Spells to learn" then e[2], e[3] = "12, 5 new spells", nil end
                end
            end
        end
        return m
    end
    WRAP_MODEL = model""" % C)
g.AllSetPartyPanel.Refresh()
play(w, LEAD, 2)
gw = w.clients[LEAD].eval(GRID_CHECK)()
check(gw.bad == "" and gw.heights["talents"] == 36 and gw.tops["bags"] == gr.tops["bags"] + 12
      and gw.tops["doll"] == gr.tops["doll"] + 12 and gw.heights["system"] == 24,
      "grid: a two-line value (Cira's 12, 5 new spells) makes Talents 36, one step taller, every row below one step lower, "
      "all on the beat: talents %r, bags %r to %r: %s" % (gw.heights["talents"], gr.tops["bags"], gw.tops["bags"], gw.bad))
check(w.clients[LEAD].eval(CENTRE)().bad == "", "grid: with the wrap, every key and cell still centred on its row")
w.clients[LEAD].execute("PR.DetailsModel = WRAP_MODEL")
g.AllSetPartyPanel.Refresh()
play(w, LEAD, 2)
check(w.clients[LEAD].eval(GRID_CHECK)().heights["talents"] == 24, "grid: the wrap gone, Talents 24 again")

# Sort By Role: the columns follow the party frames
k0 = keys(w, LEAD)
g.SORT_BY = 0
roster_update(w); play(w, LEAD, 1)
order = [c["guid"] for c in snap(w, LEAD)]
check(order == list(P.FrameOrder().values()) and order[0] == A and order[1] in (C, E),
      "party panel: Sort By Role, tank, healers, then damage, as the frames: %r" % order)
# Keys (group F): a column re-sorted to another place is the same column, never another player's widgets; its quest
# lines go with it
k1 = keys(w, LEAD)
before_ = {c["guid"]: c for c in k0["cols"]}
check(k1["made"] == k0["made"] == 5 and [c["guid"] for c in k0["cols"]] != order
      and all(c["id"] == before_[c["guid"]]["id"] and c["quests"] == before_[c["guid"]]["quests"] for c in k1["cols"])
      and [c["x"] for c in k1["cols"]][0] == [c["x"] for c in k0["cols"]][0]
      and sorted(c["x"] for c in k1["cols"]) == [c["x"] for c in k1["cols"]],
      "keys: re-sorted, each player keeps their own column and quest lines, only the places change; no column made: %r"
      % [(c["guid"][-4:], c["x"]) for c in k1["cols"]])
g.SORT_BY = None
roster_update(w); play(w, LEAD, 1)

# ---------------------------------------------------------------------------------------------------------------------
# Nothing dims: "Highlight problems" went (Holger, 20 Dec 2026), everything is at full and the View menu has no such line
# ---------------------------------------------------------------------------------------------------------------------
s = snap(w, LEAD)
check(all(a == 1 for c in s[:3] for a in c["alpha"].values()) and all(c["addons"] == 1 for c in s[:3]),
      "no dimming: every row and quest at full")
check(g.AllSetPartyPanel.viewMenu.dim is None, "no dimming: no Highlight problems line in the View menu")

# ---------------------------------------------------------------------------------------------------------------------
# Empty cells (Holger's pick A, 9 Dec 2026, bug: a character with no quests showed the three quest keys with nothing
# beside them): "None" in grey under a quest section with no quest, the Details tab's words under Others for a player
# with neither a class reagent nor pet food ("No class reagent" since 15 Dec 2026, "None needed" before); dimmed as fine; nothing for a player whose state the header says
# ---------------------------------------------------------------------------------------------------------------------
s = snap(w, LEAD)
check(s[0]["words"] == {"turnedIn": "None", "ready": None, "open": None, "noton": "-"},
      "empty: Arin's Turned in says None, his ready and open quests drawn: %r" % s[0]["words"])
check(s[1]["words"] == {"turnedIn": "None", "ready": "None", "open": None, "noton": None} and not s[1]["quests"]["ready"],
      "empty: Borin, no quest ready to turn in: None there: %r" % s[1]["words"])
check(s[0]["otherNone"] == "No class reagent" and s[1]["otherNone"] == "No class reagent" and s[2]["otherNone"] is None,
      "empty: Others says No class reagent for the Paladin and the Warrior, nothing in its place for the Druid's seeds: %r"
      % [c["otherNone"] for c in s[:3]])
check(all(c["otherNone"] is None and not any(c["words"].values()) for c in s[3:]),
      "empty: no word in the columns of a player with no AllSet or offline (the header says it): %r" % s[3:])
pf_ = g.AllSetPartyPanel
bw_ = next(c for c in pf_.columns.values() if c.guid == B)
nw_ = bw_.status["ready"]
check(g.rawget(nw_, "alpha") == 1 and g.rawget(bw_.otherNone, "alpha") == 1
      and tuple(round(x, 2) for x in nw_.text.GetTextColor(nw_.text)[:3]) == (0.62, 0.62, 0.62),
      "empty: None and No class reagent in grey, at full: %r" % g.rawget(nw_, "alpha"))

# A reagent no spell uses yet (Holger, 15 Dec 2026, calm-party-rows round 16; "Not yet" in words until then): Cira's
# Rebirth seeds an empty grey bar across the whole row, "Seeds from level 20" with the seed's icon in its words
ccol_ = next(c for c in g.AllSetPartyPanel.columns.values() if c.guid == C)
ny_ = [c_ for c_ in ccol_.otherList["items"].values() if c_.shown]
check(len(ny_) == 1 and all(c_.bar.shown and c_.bar.text.GetText(c_.bar.text) == "Seeds from level 20"
                            and c_.bar.value == 0 and c_.GetWidth(c_) == 160 and c_.x - ccol_.drawX == 0
                            and c_.icon.shown and round(g.rawget(c_.bar.text, "r"), 2) == 0.66 for c_ in ny_),
      "others: Cira's Rebirth seeds an empty grey bar across the row, Seeds from level 20, its icon: %r"
      % [(c_.bar.text.GetText(c_.bar.text), c_.GetWidth(c_)) for c_ in ny_])

# ---------------------------------------------------------------------------------------------------------------------
# A turn-in: the quest moves to Turned in within 3 s, lit for 3 s; the leader's panel follows with nobody asking
# ---------------------------------------------------------------------------------------------------------------------
play(w, LEAD, 30)
gc = w.g(CIRA)
cl = w.clients[CIRA]
gc.QUESTS = cl.table_from([cl.table_from({"id": 135, "level": 18, "ready": False}),
                           cl.table_from({"id": 153, "level": 18, "ready": True}),
                           cl.table_from({"id": 103, "level": 19, "ready": False}),
                           cl.table_from({"id": 9, "level": 14, "ready": False})])
start = len(w.sent)
line65 = keys(w, LEAD)["cols"][2]["quests"][65]
w.fire(CIRA, "QUEST_TURNED_IN", 65, 500, 0)
w.fire(CIRA, "QUEST_REMOVED", 65)
t0 = w.now
for _ in range(16):
    play(w, LEAD, 0.25)
    if 65 in snap(w, LEAD)[2]["quests"]["turnedIn"]:
        break
s = snap(w, LEAD)
check(65 in s[2]["quests"]["turnedIn"] and 65 not in s[2]["quests"]["ready"] and w.now - t0 <= 3.01,
      "turn-in: Cira's turn-in under Turned in on the leader's panel within 3 s (%.1f s): %r"
      % (w.now - t0, s[2]["quests"]))
check(65 in s[2]["glow"], "turn-in: the quest that moved is lit: %r" % s[2]["glow"])
k2 = keys(w, LEAD)
check(k2["cols"][2]["quests"][65] == line65 and not k2["twice"],
      "keys: a quest that moves from Ready to Turned in keeps its line (keyed by quest ID), one line per quest")
k = [m for s_, m, _ in w.sent[start:] if is_kind(m, "K", "questList")]
check(not k, "turn-in: the list came right after its F message, nobody asked for it", k)
play(w, LEAD, 4.5)
check(65 not in snap(w, LEAD)[2]["glow"], "turn-in: the light is gone after 3 s and the fade")
# 24 hours on by the realm's clock, Cira's turn-in leaves her Turned in, with nothing else changing (Holger,
# 10 Dec 2026: "not recently turned in anymore"); her Not on list is the same (the party still counts it as done)
before_ = snap(w, LEAD)[2]["quests"]["noton"]
g.EPOCH = g.EPOCH + 24 * 3600
play(w, LEAD, 1)
s = snap(w, LEAD)
check(65 not in s[2]["quests"]["turnedIn"] and s[2]["words"]["turnedIn"] == "None" and s[2]["quests"]["noton"] == before_,
      "turn-in: 24 hours on, out of Turned in, None there, Not on the same: %r" % s[2]["quests"])
g.EPOCH = g.EPOCH - 24 * 3600
play(w, LEAD, 1)
check(65 in snap(w, LEAD)[2]["quests"]["turnedIn"], "turn-in: the clock back, recent again")

# Not on (Holger's pick B, 9 Dec 2026): Borin lacks quest 153, which the leader and Cira have: it's in his Not on list,
# in its difficulty's colour like every other quest (Holger, 9 Dec 2026: "not on quests shouldn't automatically be
# red"); quest 65, which only Cira has, is in nobody's; nothing for Dax and Eli (their lists aren't known)
s = snap(w, LEAD)
check(s[1]["quests"]["noton"] == [153] and s[0]["quests"]["noton"] == [] and s[2]["quests"]["noton"] == [],
      "not on: Borin's Not on list has the quest the others are on, nobody else's has one: %r"
      % [c["quests"]["noton"] for c in s[:3]])
check(s[0]["words"]["noton"] == "-" and s[1]["words"]["noton"] is None and s[3]["quests"]["noton"] == [],
      "not on: \"-\" under it for the leader (Holger, 10 Dec 2026: \"None\" before), nothing for a player without "
      "AllSet: %r" % [c["words"] for c in s[:2]])
pf = g.AllSetPartyPanel
bcol = next(c for c in pf.columns.values() if c.guid == B)
nl = next((q_ for q_ in bcol.lines["noton"].values() if q_.quest == 153), None)
check(nl is not None and nl.text.GetText(nl.text) == "[18] Red Leather Bandanas"
      and tuple(round(x, 2) for x in nl.text.GetTextColor(nl.text)[:3]) != (1.0, 0.1, 0.1)
      and abs(g.rawget(nl, "alpha") - 1) < 1e-6,
      "not on: the line \"[18] Red Leather Bandanas\" in the quest's colour, at full (never fine)")

# Pointing at a quest (Holger's pick F, 9 Dec 2026): it lights in every column; no tooltip, and no text on the Quests
# line (Holger, 10 Dec 2026: each player's stage written there went, "the text that appears on hover over a quest is
# weird"); the light 2 above the line and on its foot, so the name sits in its middle (it sat high: 1 above, 1 below)
line = None
for q_ in pf.columns[1].lines["ready"].values():
    if q_.shown and q_.quest == 153:
        line = q_
check(line is not None, "point: the leader's ready quest 153 drawn")
qband = next(b for b in pf.bands.values() if b.id == "quests")
if line is not None:
    g.HIDE_TIPS()
    drawn_texts = w.clients[LEAD].eval("""function()
        local out = {}
        for _, c in ipairs(AllSetPartyPanel.columns) do
            for _, r in ipairs(c.frame and c.frame.children or {}) do
                if r.kind == "FontString" and r.shown and (rawget(r, "alpha") or 1) > 0 and r.text then out[#out + 1] = r.text end
            end
        end
        return out end""")
    texts_before = sorted(drawn_texts().values())
    line.sc.OnEnter(line)
    play(w, LEAD, 1)
    s = snap(w, LEAD)
    check(not g.TIP_SHOWN(), "point: a quest line shows no tooltip")
    check(s[0]["lit"] == [153] and s[1]["lit"] == [153] and s[2]["lit"] == [153],
          "point: quest 153 lit in every column that shows it, Borin's Not on line too: %r" % [c["lit"] for c in s])
    texts_after = sorted(drawn_texts().values())
    check(all(c["stage"] is None for c in s) and texts_after == texts_before
          and not any(t in ("Ready to turn in", "Not on it", "Open", "No AllSet") or t.startswith("Turned in ")
                      for t in texts_after),
          "point: no stage written anywhere, the columns' texts the same: %r" % sorted(set(texts_after) ^ set(texts_before)))
    check(abs((g.rawget(qband.rule, "alpha") or 1) - 1) < 1e-6, "point: the Quests category's rule stays")
    pl_ = line.pointLight
    check(pl_.shown and pl_.point == "BOTTOMRIGHT" and pl_.x == 2 and pl_.y == 0,
          "point: the light ends on the line's foot: %r" % ((pl_.point, pl_.x, pl_.y),))
    # the light, the selected light and the moved quest's glow are exactly their line's cell, top and foot (Holger,
    # 11 Dec 2026: a wrapped title's light reached into the line above), and consecutive lines' cells meet
    src = open(os.path.join(ADDON_DIR, "PartyPanel.lua"), encoding="utf-8").read()
    for name in ("pointLight", "selLight", "glow"):
        check(('q.%s:SetPoint("TOPLEFT", q, "TOPLEFT", -2, 0)' % name) in src
              and ('q.%s:SetPoint("BOTTOMRIGHT", q, "BOTTOMRIGHT", 2, 0)' % name) in src,
              "point: %s covers exactly its line's cell, reaching no neighbour" % name)
    cells = w.clients[LEAD].eval("""function()
        local out = {}
        for _, c in ipairs(AllSetPartyPanel.columns) do
            for sec, list in pairs(c.lines) do
                for k = 2, #list do
                    local a, b = list[k - 1], list[k]
                    out[#out + 1] = { b.drawY - a.drawY - a:GetHeight() }
                end
            end
        end
        return out end""")()
    check(len(cells) > 0 and all(v[1] == 0 for v in cells.values()),
          "point: each quest line's cell ends where the next one starts, so no two lights overlap: %r" % list(cells.values()))
    line.sc.OnLeave(line)
    play(w, LEAD, 1)
    s = snap(w, LEAD)
    check(all(not c["lit"] for c in s) and abs((g.rawget(qband.rule, "alpha") or 1) - 1) < 1e-6,
          "point: the pointer off, no light, the line as it was")

# Not on only while a player misses a quest the party is on (Holger, 10 Dec 2026): Borin takes quest 153, nobody misses
# one, and the row closes, its key and every column's "-" gone; he drops it again and the row comes back
def noton_band():
    b_ = next(b for b in pf.bands.values() if b.id == "noton")
    a = g.rawget(b_.label, "alpha")
    return b_.height, 1 if a is None else a


gbq, clb = w.g(BORIN), w.clients[BORIN]
gbq.QUESTS = clb.table_from([clb.table_from({"id": q_, "level": lv_, "ready": r_})
                             for q_, lv_, r_ in ((135, 18, False), (153, 18, False), (103, 19, False), (9, 14, False))])
w.fire(BORIN, "QUEST_ACCEPTED", 153)
play(w, LEAD, 5)
s = snap(w, LEAD)
h_, a_ = noton_band()
check(h_ == 0 and a_ == 0 and all(c["quests"]["noton"] == [] and c["words"]["noton"] is None for c in s),
      "not on: nobody misses a quest, the row closes, no key and no \"-\": %r" % ((h_, a_, [c["words"] for c in s[:3]]),))
gbq.QUESTS = clb.table_from([clb.table_from({"id": q_, "level": lv_, "ready": r_})
                             for q_, lv_, r_ in ((135, 18, False), (103, 19, False), (9, 14, False))])
w.fire(BORIN, "QUEST_REMOVED", 153)
play(w, LEAD, 5)
s = snap(w, LEAD)
h_, a_ = noton_band()
check(h_ > 0 and a_ == 1 and s[1]["quests"]["noton"] == [153] and s[0]["words"]["noton"] == "-",
      "not on: Borin misses quest 153 again, the row is back with \"-\" for the others: %r" % ((h_, a_),))

# ---------------------------------------------------------------------------------------------------------------------
# The watch: one W per 30 s naming every player shown; a change reaches the panel within 3 s, nobody asks
# ---------------------------------------------------------------------------------------------------------------------
start = len(w.sent)
play(w, LEAD, 90, step=1)
ws = watches(w, start)
check(3 <= len(ws) <= 4, "watch: at most one W per 30 s with the panel open (%d in 90 s)" % len(ws))
check(all(x["ids"] == B[-8:] + C[-8:] for x in ws) and gb.PR.Watched() and gc.PR.Watched()
      and not w.g(LEAD).PR.Watched(),
      "watch: the W names every player shown with AllSet, run together, not the leader himself: %r" % ws[:1])
check(all("Q" in x["items"] and "D" in x["items"] and "b" in x["items"] for x in ws),
      "watch: the quests' lists (the quest list and the done quests) and bags' lists named: %r" % ws[:1])
# Borin's bags change: on the party panel within 3 s, no K
start = len(w.sent)
before = snap(w, LEAD)[1]["bagsText"]
gb.BAGS[0].free = gb.BAGS[0].free - 2; w.fire(BORIN, "BAG_UPDATE_DELAYED")
t0 = w.now
for _ in range(16):
    play(w, LEAD, 0.25)
    if snap(w, LEAD)[1]["bagsText"] != before:
        break
check(snap(w, LEAD)[1]["bagsText"] != before and w.now - t0 <= 3.01,
      "watch: Borin's bags on the party panel within 3 s (%.1f s): %r -> %r"
      % (w.now - t0, before, snap(w, LEAD)[1]["bagsText"]))
check(not [m for s_, m, _ in w.sent[start:] if s_ != BORIN and is_kind(m, "K")], "watch: nobody asked for it")
# Closing the panel: one W naming nobody
start = len(w.sent)
P.HidePartyPanel(); play(w, LEAD, 1)
ws = watches(w, start)
check(len(ws) == 1 and ws[0]["ids"] == "" and not gb.PR.Watched() and not gc.PR.Watched(),
      "watch: closing the panel is one W naming nobody, the leases end: %r" % ws)

# An AllSet before 9 Dec 2026 reads the ids as one player's: a list isn't its id, so it isn't watched and keeps its usual
# 30 s; the panel still shows its changes within 30 s
ow = settled_party(World(quest_world()))
ob = ow.clients[BORIN]
ob.execute("""local on = PR.OnWatch
PR.OnWatch = function(guid, ids, keys)
    if ids ~= "" and ids ~= UnitGUID("player"):sub(-8) then ids = "" end
    return on(guid, ids, keys)
end""")
og = ow.g(LEAD)
og.PR.ShowPartyPanel()
play(ow, LEAD, 6)
check(not ow.g(BORIN).PR.Watched(), "old AllSet: a list of ids doesn't watch it")
before = snap(ow, LEAD)[1]["bagsText"]
gob = ow.g(BORIN)
gob.BAGS[0].free = gob.BAGS[0].free - 2; ow.fire(BORIN, "BAG_UPDATE_DELAYED")
play(ow, LEAD, 32, step=0.5)
check(snap(ow, LEAD)[1]["bagsText"] != before, "old AllSet: its change on the party panel within 30 s: %r -> %r"
      % (before, snap(ow, LEAD)[1]["bagsText"]))

# ---------------------------------------------------------------------------------------------------------------------
# The windows a click opens: beside the panel they were opened from
# ---------------------------------------------------------------------------------------------------------------------
P.ShowPartyPanel(); play(w, LEAD, 2)
pf = g.AllSetPartyPanel
bags = pf.columns[2].bags
bags.sc.OnMouseUp(bags, "LeftButton"); play(w, LEAD, 1)
bw = P.bagWindow
check(bw is not None and bw.shown and w.clients[LEAD].eval("PR.bagWindow.host == AllSetPartyPanel") and P.BagWindowShows(pf, B),
      "windows: the Bags bar of Borin's column opens his bag window, beside the party panel, every bag of his in it")
unspent = pf.columns[3].unspent
unspent.sc.OnMouseUp(unspent, "LeftButton"); play(w, LEAD, 1)
check(P.TalentWindowShows(pf, C), "windows: Unspent talent points of Cira's column opens her talent window")
P.HidePartyPanel(); play(w, LEAD, 1)
check(not P.TalentWindowShows(pf, C), "windows: closing the party panel closes the windows opened from it")

# ---------------------------------------------------------------------------------------------------------------------
# Stale while revalidate: a row on its way keeps the old value on screen; a list never fetched says "Checking..."
# ---------------------------------------------------------------------------------------------------------------------
fw = settled_party(World(quest_world()))
fg = fw.g(LEAD)
fw.suspend(CIRA)
fg.PR.ShowPartyPanel(); play(fw, LEAD, 1)
s = snap(fw, LEAD)
check(s[2]["content"] and s[2]["status"] == "Checking...",
      "stale: Cira's quest list on its way: her quests say \"Checking...\": %r" % s[2]["status"])
fw.resume(CIRA); play(fw, LEAD, 4)
s = snap(fw, LEAD)
check(s[2]["status"] == (None if s[2]["quests"]["ready"] else "None") and s[2]["quests"]["ready"],
      "stale: the list here, her quests drawn (\"None\" under a section with none): %r" % s[2]["status"])

# ---------------------------------------------------------------------------------------------------------------------
# Solo: one column, yours
# ---------------------------------------------------------------------------------------------------------------------
sw = World([dict(name=SOLO, cls="MAGE", addon=True, level=12, map="Elwynn Forest")])
sw.run(5)
sw.g(SOLO).PR.ShowPartyPanel(); play(sw, SOLO, 2)
s = snap(sw, SOLO)
check(len(s) == 1 and s[0]["name"] == SOLO and s[0]["content"], "solo: one column, yours: %r" % [c["name"] for c in s])
spf_ = sw.g(SOLO).AllSetPartyPanel
snb_ = next(b for b in spf_.bands.values() if b.id == "noton")
check(s[0]["words"] == {"turnedIn": "None", "ready": "None", "open": "None", "noton": None}
      and s[0]["otherNone"] == "No class reagent" and snb_.height == 0 and sw.g(SOLO).rawget(snb_.label, "alpha") == 0,
      "solo: no quest at all (Holger's bug, 9 Dec 2026): None beside each of the three quest keys, no Not on row "
      "(Holger, 10 Dec 2026), No class reagent under Others: %r %r" % (s[0]["words"], s[0]["otherNone"]))

# The minimap button (22 Dec 2026): left-click the party panel, right-click the dungeons; its tooltip says so
mb = sw.g(SOLO).PR.MinimapButton()
mb.sc.OnClick(mb, "LeftButton")
check(not sw.g(SOLO).AllSetPartyPanel.shown, "minimap: left-click closes the open party panel")
mb.sc.OnClick(mb, "LeftButton")
check(sw.g(SOLO).AllSetPartyPanel.shown,
      "minimap: left-click opens the party panel")
mb.sc.OnClick(mb, "RightButton")
check(not sw.g(SOLO).AllSetPartyPanel.shown and sw.g(SOLO).PR.WindowTab() == "dungeons",
      "minimap: right-click opens the dungeons tab")
mb.sc.OnClick(mb, "RightButton")
sw.g(SOLO).HIDE_TIPS()
mb.sc.OnEnter(mb)
lines = tip(sw, SOLO)
check(lines[-1].startswith("Right-click") and "Dungeons" in lines[-1],
      "minimap: the tooltip's last line names the right-click: %r" % lines)

# ---------------------------------------------------------------------------------------------------------------------
# Its tooltips say what its columns show (test coverage audit, 9 Dec 2026: the party panel's hovers were swept for how
# they are drawn, never compared with the cells): the hover sweep of the self test and the visual tests
# (Tests.MouseSweep, TooltipChecks.lua) compares each cell's tooltip with the cell and its column, as the Details tab's
# ---------------------------------------------------------------------------------------------------------------------
pw_ = quest_world()
pw_[0].update(record=True, window=True)     # frames placed on screen, as the visual tests do
w = settled_party(World(pw_))
g = w.g(LEAD)
P = g.PR
P.ShowPartyPanel(); play(w, LEAD, 6)
TS = w.tests(LEAD)
sw = TS.MouseSweep(g.AllSetPartyPanel, w.clients[LEAD].table_from({"noClicks": True}))
check(sw.agreed >= 15 and len(list(sw.agreeFaults.values())) == 0,
      "party panel tooltips: each player's readiness, AddOns, Framerate, Network, Bags, food, potions and slot tooltips "
      "compared with the column they are in, all agree (%d compared) %r" % (sw.agreed, list(sw.agreeFaults.values())[:3]))
# "0 left" with no grade (Holger, 9 Dec 2026, his screenshot: a low level rogue's bars read as missing): below level
# 10 an empty food or potion cell keeps "0 left" on a track in grey, the same bar as the Details tab's: since 15 Dec
# 2026 (calm-party-rows round 13) every bar with no grade is one grey bar, its track the no-grade lamp's dark grey
# (0.25, 0.24, 0.22), its words grey
w.members[1]["level"] = 8; w.sync_roster(frames=False); play(w, LEAD, 3)
bcol_ = next(c for c in g.AllSetPartyPanel.columns.values() if c.guid == B)
greys_ = [(f_.bar.text.GetText(f_.bar.text), (f_.bar.track.r, f_.bar.track.g, f_.bar.track.b),
           round(g.rawget(f_.bar.text, "r") or 1, 2))
          for f_ in bcol_.food.values() if f_.shown and f_.bar.value == 0]
check(greys_ and all(t == "0 left" and all(abs(x - y) <= 0.012 for x, y in zip(c, (0.25, 0.24, 0.22))) and wc == 0.66
                     for t, c, wc in greys_)
      and all(f_.bar.track.shown for f_ in bcol_.food.values() if f_.shown and f_.bar.value == 0),
      "party panel: an ungraded 0 left cell is the grey bar: the no-grade lamp's grey track, grey words: %r" % greys_)
w.members[1]["level"] = 20; w.sync_roster(frames=False); play(w, LEAD, 3)


def sweep_faults():
    """What the mouse sweep finds in the party panel's tooltips that its cells don't say"""
    return list(TS.MouseSweep(g.AllSetPartyPanel, w.clients[LEAD].table_from({"noClicks": True})).agreeFaults.values())


# a cell drawn wrong is caught: Borin's Bags bar says one free slot less than his bags add up to
bcol = next(c for c in g.AllSetPartyPanel.columns.values() if c.guid == B)
was = bcol.bags.bar.text.GetText(bcol.bags.bar.text)
bcol.bags.bar.text.SetText(bcol.bags.bar.text, "0/99 used")
faults = sweep_faults()
check(any("Bags bar tooltip: the bags add up to" in t and "the row says 0/99 used" in t and BORIN.split()[0] in t
          for t in faults),
      "party panel tooltips: a Bags bar that disagrees with its tooltip is a fault naming the player %r" % faults)
bcol.bags.bar.text.SetText(bcol.bags.bar.text, was)
# and a red row left out of the readiness tooltip: Borin's Framerate cell drawn red, his tooltip doesn't list it
fps = bcol.fps.bar
fps_text, fps_col = fps.text.GetText(fps.text), list(fps.GetStatusBarColor(fps))
fps.text.SetText(fps.text, "9 fps"); fps.SetStatusBarColor(fps, *list(P.GRADE_BAR.bad.values()))
faults = sweep_faults()
check(any("header tooltip: Framerate is red on the panel (9 fps) but not in it" in t for t in faults),
      "party panel tooltips: a red cell the header's readiness leaves out is a fault %r" % faults)
fps.text.SetText(fps.text, fps_text); fps.SetStatusBarColor(fps, *fps_col)
# and a phrase drawn in another colour than its score's (Holger's pick C, 11 Dec 2026): every phrase painted green
w.clients[LEAD].execute("_G.SAVED_RP = PR.ReadinessPhrase; PR.ReadinessPhrase = function(g) local p = _G.SAVED_RP(g) "
                        "if p then p.grade = 'good' end return p end")
faults = sweep_faults()
w.clients[LEAD].execute("PR.ReadinessPhrase = _G.SAVED_RP")
check(any("header tooltip: the score" in t and "its colour is" in t for t in faults),
      "party panel tooltips: a phrase not in its score's colour is a fault %r" % faults[:3])

# ---------------------------------------------------------------------------------------------------------------------
# The header: one hover, one overlay (Holger's pick C, 11 Dec 2026, header-hover/decision.md): each column's header is
# one hover area from above the name to below the experience bar, no highlight; its overlay says only what the header
# doesn't: the name in its class colour, the Score and its reasons, the Hearthstone, the experience in numbers, the mail
# ---------------------------------------------------------------------------------------------------------------------
pp_ = g.AllSetPartyPanel
cols_ = {c.guid: c for c in pp_.columns.values() if c.guid}
heads_ = [len(list(c.head.values())) for c in cols_.values()]
check(all(n == 2 for n in heads_),
      "header hover: one hover per column (and the whisper invite's click), none over the phrase, the zone, the envelope "
      "or the bar %r" % heads_)
check(all(c.hd.invite.IsShown(c.hd.invite) == (P.State(gd) == "missing") for gd, c in cols_.items()),
      "header hover: the whisper invite's click over \"No AllSet\" only, in the column of a player without AllSet")
bh_ = cols_[B].hd
hv_ = bh_.hover
same_ = w.clients[LEAD].eval("function(a, b) return rawequal(a, b) end")
check(hv_.shown and hv_.point == "TOPLEFT" and same_(hv_.rel, bh_.frame) and hv_.x == 0 and hv_.y == 0 and hv_.w > 100,
      "header hover: from the header's top left, the column wide (%r, %r)" % (hv_.point, hv_.w))
check(hv_.h == bh_.height and bh_.height > 40,
      "header hover: as tall as the header, from above the name to below the experience bar (%r of %r)"
      % (hv_.h, bh_.height))
check(hv_.tip.head == "header", "header hover: its tooltip is the header's overlay")


def head_lines(guid):
    c_ = cols_[guid].hd.hover
    g.HIDE_TIPS()
    c_.sc.OnEnter(c_)
    out_ = list(g.SHOWN_TIP().lines.values())
    owner_ok = same_(g.TIP_OWNER(), c_)
    c_.sc.OnLeave(c_)
    return out_, owner_ok


bl_, owned_ = head_lines(B)
keys_ = [ln.split("  ")[0] for ln in bl_]
check(owned_ and keys_[0] == BORIN and bl_[0].endswith("%") and bl_[1] == " ",
      "header overlay: the name first, the score on its badge, then a gap %r" % bl_[:2])
cc_ = g.RAID_CLASS_COLORS[P.Get(B, "game.classFile")]
d1_ = g.AllSetTooltip.doubles[1]
c1_ = {1: d1_[3], 2: d1_[4], 3: d1_[5]} if d1_ else {1: 0, 2: 0, 3: 0}
check(abs(c1_[1] - cc_.r) < 0.01 and abs(c1_[2] - cc_.g) < 0.01 and abs(c1_[3] - cc_.b) < 0.01,
      "header overlay: the name in its class colour %r" % list(c1_.values()))
at_ = {k: i for i, k in enumerate(keys_)}
# in sections (the one hover, step 2): Hearthstone, Experience and Mail, each a gold heading after a gap, with the keys
# of the Details tab's Location, Experience and Mail hovers
need_ = ["Hearthstone", "Set to", "Cooldown", "Experience", "Rested", "Mail", "Unread mail", "At the last mailbox visit"]
check(all(k in at_ for k in need_)
      and at_["Hearthstone"] < at_["Set to"] < at_["Cooldown"] < at_["Experience"] < at_["Rested"] < at_["Mail"]
      < at_["Unread mail"] < at_["At the last mailbox visit"]
      and keys_[at_["Experience"] + 1].startswith("To level "),
      "header overlay: the sections Hearthstone (Set to, Cooldown), Experience (To level N, Rested), Mail (Unread mail, "
      "the last mailbox visit), in that order %r" % keys_)
hd_ = g.AllSetTooltip.colors
check(all(keys_[at_[k] - 1] == " " for k in ("Hearthstone", "Experience", "Mail"))
      and all(abs(hd_[at_[k] + 1][2] - 0.82) < 0.01 for k in ("Hearthstone", "Experience", "Mail")),
      "header overlay: Hearthstone, Experience and Mail gold headings, each after a gap %r" % keys_)
check(not any(k in ("Zone", "Location", "Readiness", "Score") for k in keys_)
      and bl_[-1] == P.READINESS_TIP.about.text and cols_[B].hd.phrase.GetText(cols_[B].hd.phrase) not in bl_,
      "header overlay: no zone, no Score line, no phrase; what the score is last, in the footer %r" % bl_)
check(P.Readiness(B) is not None and bl_[0] == "%s  %d%%" % (BORIN, P.Readiness(B)),
      "header overlay: the badge's number is the readiness score %r" % bl_[0])
# without AllSet, and offline: the name and the state only
dl_, _ = head_lines(D)
check(dl_ == [DAX, " ", "No AllSet", " ", 'Click "No AllSet": your chat box opens with a whisper asking Dax to install AllSet.'],
      "header overlay: a player without AllSet, the name, No AllSet and the whisper invite's click hint %r" % dl_)

# The whisper invite (Holger, 16 Dec 2026, project files whisper-invite/decision.md): "No AllSet" in a column's header is
# a click (lit like a quest line) that opens the leader's own chat box with a whisper asking that player to install
# AllSet; the leader presses Enter or Escape. AllSet sends nothing (no add-on message, no chat line) and prints nothing.
INVITE_ = "Please install AllSet from CurseForge so I can check if we're ready. Thanks!"
inv_ = cols_[D].hd.invite
dname_ = P.Get(D, "game.name")
check(inv_.shown and inv_.tip.head == "header" and cols_[D].hd.phrase.GetText(cols_[D].hd.phrase) == "No AllSet"
      and inv_.w > 10 and inv_.w <= cols_[D].hd.phrase.GetStringWidth(cols_[D].hd.phrase) + 1,
      "whisper invite: over the words of \"No AllSet\" in Dax's header, its hover the header's overlay (%r wide)" % inv_.w)
g.HIDE_TIPS()
inv_.sc.OnEnter(inv_)
il_ = list(g.SHOWN_TIP().lines.values())
lit_ = P.MouseLight(inv_)
check(il_ == dl_ and same_(g.TIP_OWNER(), inv_) and lit_ == "line",
      "whisper invite: under the pointer it lights like a quest line and shows the header's overlay %r" % (il_,))
inv_.sc.OnLeave(inv_)
cl_ = w
before_ = (len(list(g.CHAT_BOX.values())), len(cl_.outbox), len(w.chat), len(w.prints(LEAD)))
inv_.sc.OnMouseDown(inv_, "RightButton"); inv_.sc.OnMouseUp(inv_, "RightButton")
check(len(list(g.CHAT_BOX.values())) == before_[0], "whisper invite: a right click does nothing")
inv_.sc.OnMouseDown(inv_, "LeftButton"); inv_.sc.OnMouseUp(inv_, "LeftButton")
box_ = list(g.CHAT_BOX.values())[before_[0]:]
check(dname_ and box_ == ["/w %s %s" % (dname_, INVITE_)],
      "whisper invite: a click opens your chat box once with the whisper to Dax and the text %r" % (box_,))
check((len(cl_.outbox), len(w.chat), len(w.prints(LEAD))) == before_[1:],
      "whisper invite: nothing sent (no add-on message, no chat line) and nothing printed %r"
      % (((len(cl_.outbox), len(w.chat), len(w.prints(LEAD))), before_[1:]),))
check(not cols_[B].hd.invite.shown and not cols_[E].hd.invite.shown,
      "whisper invite: no click on a player with AllSet or offline")
# The text, built from the name whispers reach (unit tests): none without a name, nothing opened without a chat box
check(P.WhisperInviteText(D) == "/w %s %s" % (dname_, INVITE_) and len(INVITE_) == 76 and P.WHISPER_INVITE == INVITE_,
      "whisper invite: \"/w <name> \" and Holger's 76 letters %r" % P.WhisperInviteText(D))
check(P.WhisperInviteText("Player-0-unknown") is None and P.WhisperInvite("Player-0-unknown") is False
      and len(list(g.CHAT_BOX.values())) == before_[0] + 1,
      "whisper invite: a player whose name isn't known (or is secret): nothing opened")
open_ = P.GameAPI.OpenChat
P.GameAPI.OpenChat = None
check(P.WhisperInvite(D) is False and len(list(g.CHAT_BOX.values())) == before_[0] + 1,
      "whisper invite: a client without a chat box opener: nothing happens, no error")
P.GameAPI.OpenChat = open_
check(P.WhisperInviteHint(D) == 'Click "No AllSet": your chat box opens with a whisper asking Dax to install AllSet.'
      and P.WhisperInviteHint("Player-0-unknown").endswith("asking them to install AllSet."),
      "whisper invite: the hover's hint names the player by their first name %r" % P.WhisperInviteHint(D))
# the overlay fills again while open: Borin's mail arrives while the pointer stays on his header
c_ = cols_[B].hd.hover
c_.sc.OnEnter(c_)
before_ = list(g.SHOWN_TIP().lines.values())
gb_ = w.g(BORIN)
gb_.NEW_MAIL = not gb_.NEW_MAIL
w.fire(BORIN, "UPDATE_PENDING_MAIL"); play(w, LEAD, 4)
after_ = list(g.SHOWN_TIP().lines.values())
mail_ = [ln for ln in after_ if ln.startswith("Unread mail")]
check(g.TIP_SHOWN() and same_(g.TIP_OWNER(), c_) and mail_
      and mail_ != [ln for ln in before_ if ln.startswith("Unread mail")],
      "header overlay: filled again while open when the mail row changes %r -> %r" % (before_[-3:], after_[-3:]))
c_.sc.OnLeave(c_)

# ---------------------------------------------------------------------------------------------------------------------
# The header on the window's bright ground, the rows on the darker inset (Holger, 9 Dec 2026: the inset began at the
# template's fixed place, above the Hearthstone and the experience bar; "Dim what's fine" sat at the header's top; the
# title was under the border art). The self test's check (Tests.PartyHeaderGround) on the placed frames, and on a broken
# panel
# ---------------------------------------------------------------------------------------------------------------------
pf = g.AllSetPartyPanel
REPORT = w.clients[LEAD].eval("""function()
    local out = {}
    return out, function(ok, text) out[#out + 1] = (ok and "Pass " or "Fail ") .. text end
end""")


def ground(f):
    out, rep = REPORT()
    TS.PartyHeaderGround(f, rep)
    return list(out.values())


said = ground(pf)
check(said[:1] == ["Pass Party panel: every header on the bright ground, above the inset"]
      and said[1] == "Pass Party panel: the experience bar 10.0 tall, its lowest pixel 0.0 from the inset's top"
      and re.fullmatch(r"Pass Party panel: the View button on the title bar, before the close button \(-?\d\.\d off\)", said[2])
      and said[3] == "Pass Party panel: its title above the window's border art" and len(said) == 4,
      "party panel: every header above the inset, the experience bar 10 tall on the inset's top, the View button on the "
      "title bar before the close button (Holger, 20 Dec 2026, View B), the title above the border %r" % said)
# The grid on the placed frames, in pixels (Tests.PartyGrid): rows on the beat, cells in their boxes, the words' drop
# measured on the font; and a band moved off the beat, a cell moved out of its box, are faults


def grid_said(f):
    out, rep = REPORT()
    TS.PartyGrid(f, rep)
    return list(out.values())


said = grid_said(pf)
check(len(said) == 4 and re.fullmatch(r"Pass Party panel: \d+ rows on the 12-unit grid, their middles equal steps apart", said[0])
      and re.fullmatch(r"Pass Party panel: \d+ cells inside their columns' boxes, on their thirds and halves", said[1])
      and said[2].startswith("Pass Party panel: the words' box fits the font")
      and re.fullmatch(r"Pass Party panel: \d+ paper doll slots on their columns' edges, the weapons on their middles", said[3]),
      "self test grid: rows on the beat, cells on the grid, the words' box fits the font, the doll on the edges: %r" % said)
# The paper doll on the columns' edges (Holger's pick A, 15 Dec 2026): a head slot 7 in (where the doll started until
# then) and a doll 7 to the right are faults
doll_ = [c for c in pf.columns.values() if c.guid and c.content and c.doll.shown][0].doll
head_ = doll_.slots[1]
pt_ = list(head_.GetPoint(head_, 1))
head_.SetPoint(head_, pt_[0], pt_[1], pt_[2], pt_[3] + 7, pt_[4])
said = grid_said(pf)
check(said[3].startswith("Fail Party panel: the paper doll off the columns' edges:") and "slot 1 starts at 7.0" in said[3]
      and "ends at" not in said[3],
      "self test grid: a head slot 7 in is a fault, the right slots still end at 160: %r" % said[3])
head_.SetPoint(head_, *pt_)
dpt_ = list(doll_.GetPoint(doll_, 1))
doll_.SetPoint(doll_, dpt_[0], dpt_[1], dpt_[2], dpt_[3] + 7, dpt_[4])
said = grid_said(pf)
check("ends at 167.0" in said[3] and "weapons centred on 87.0" in said[3],
      "self test grid: a doll 7 to the right puts its right slots at 167 and its weapons on 87: %r" % said[3])
doll_.SetPoint(doll_, *dpt_)
# The section headers on the placed frames (Tests.PartyHeaders, Holger's S6, 15 Dec 2026): keys and names on one x, the
# rules from 10 to 10 in on their rows' feet; a rule cut short and a key moved back to x 10 are faults


def heads_said(f):
    out, rep = REPORT()
    TS.PartyHeaders(f, rep, "Party panel")
    return list(out.values())


said = heads_said(pf)
check(len(said) == 1 and re.fullmatch(r"Pass Party panel: \d+ keys and section names on one x, 4 rules from 10 to 10 in "
                                      r"on their rows' feet", said[0]),
      "self test headers: keys and names on one x, four rules from 10 to 10 in: %r" % said)
rb_ = next(b for b in pf.bands.values() if b.id == "basics")
rw_ = rb_.rule.GetWidth(rb_.rule)
rb_.rule.SetWidth(rb_.rule, rw_ - 30)
sk_ = next(b for b in pf.bands.values() if b.id == "system")
kpt_ = list(sk_.label.GetPoint(sk_.label, 1))
sk_.label.SetPoint(sk_.label, kpt_[0], kpt_[1], kpt_[2], 10, kpt_[4])
said = heads_said(pf)
check(said[0].startswith("Fail Party panel: headers off:") and "basics's rule from 10.0 to 40.0 in from the right" in said[0]
      and "system starts at 10.0" in said[0],
      "self test headers: a rule 30 short and a key on x 10 are faults: %r" % said)
rb_.rule.SetWidth(rb_.rule, rw_)
sk_.label.SetPoint(sk_.label, *kpt_)
# The rule's height in the screen's own pixels (Holger's run on 313-alpha: 2 pixels at 1.86 a unit read "0.69 px"):
# PixelUtil's factor 0.5, a unit 2 pixels, the 1-unit rule 2 pixels: no fault; 0.75, 1.33 pixels: a fault
px_said_ = []
for factor_ in (0.5, 0.75):
    w.clients[LEAD].execute("KEPT_PX = PixelUtil.GetPixelToUIUnitFactor; "
                            "PixelUtil.GetPixelToUIUnitFactor = function() return %s end" % factor_)
    px_said_.append(heads_said(pf)[0])
    w.clients[LEAD].execute("PixelUtil.GetPixelToUIUnitFactor = KEPT_PX")
check(px_said_[0].startswith("Pass") and "basics's rule 1.33 px high" in px_said_[1],
      "self test headers: a rule's height in the screen's pixels, whole: %r" % px_said_)
# The rules on whole pixels at the scale they show at (in game, 15 Dec 2026: 0.66 px high at 1.86 px a unit, as PixelUtil
# read the scale at load): their height set when drawn, not when made, and again when the scale changes
rule_px_ = w.clients[LEAD].eval("""function(rule)
    if not AllSetPartyPanel:IsShown() then PR.ShowPartyPanel() end
    local calls, keep, keepScale = 0, PixelUtil.SetHeight, rule.GetEffectiveScale
    PixelUtil.SetHeight = function(r, ...) if r == rule then calls = calls + 1 end; return keep(r, ...) end
    AllSetPartyPanel.Refresh()
    local same = calls
    rule.GetEffectiveScale = function() return 1.86 end
    AllSetPartyPanel.Refresh()
    local again, at = calls, rule.scale
    PixelUtil.SetHeight, rule.GetEffectiveScale = keep, keepScale
    AllSetPartyPanel.Refresh()
    return same, again, at
end""")(rb_.rule)
check(list(rule_px_) == [0, 1, 1.86],
      "party panel rules: on whole pixels again when the scale changes, not on every redraw (redraw, scale change, "
      "scale): %r" % (list(rule_px_),))
doll_.SetPoint(doll_, *dpt_)
check(grid_said(pf)[3].startswith("Pass"), "self test grid: the doll back on the edges")
bags_ = next(b for b in pf.bands.values() if b.id == "bags")
was_y = bags_.frame.y
bags_.frame.SetPoint(bags_.frame, "TOPLEFT", pf.body, "TOPLEFT", 0, was_y - 5)
cols_ = [c for c in pf.columns.values() if c.guid and c.content]
cb_ = cols_[0].bags
was_x = cb_.x
cb_.SetPoint(cb_, "LEFT", bags_.frame, "LEFT", was_x + 5, 0)
said = grid_said(pf)
check(said[0].startswith("Fail Party panel: off the 12-unit grid: bags's top") and "Bags starts at 5.0" in said[1]
      and "Bags ends at 165.0" in said[1],
      "self test grid: a band 5 off the beat and a bar 5 right of its box are faults: %r" % said[:2])
bags_.frame.SetPoint(bags_.frame, "TOPLEFT", pf.body, "TOPLEFT", 0, was_y)
cb_.SetPoint(cb_, "LEFT", bags_.frame, "LEFT", was_x, 0)
heads = [c.hd.height for c in pf.columns.values() if c.guid and c.hd.name.shown]
check(pf.insetTop == 30 + max(heads) and P.ScreenRect(pf.Inset)[4] == P.ScreenRect(pf)[4] - pf.insetTop,
      "party panel: the inset starts at the experience bars' lowest pixel (%r, headers %r)" % (pf.insetTop, heads))
# Holger's pick A at 10, 15 Dec 2026 (party-xp-bar/ in the project files): each column's experience bar is 10 tall with
# its frame inside the column's box, 0 to 160 like the cells below (6 tall with the frame 1 past both sides until
# then), the track 8 inside it, and the inset starts right under the frame
xpb_ = [(c.hd.barEdge.x, c.hd.barEdge.GetWidth(c.hd.barEdge), c.hd.barEdge.GetHeight(c.hd.barEdge),
         c.hd.track.x, c.hd.track.GetWidth(c.hd.track), c.hd.track.GetHeight(c.hd.track),
         c.hd.fill.GetHeight(c.hd.fill), -c.hd.barEdge.y + c.hd.barEdge.GetHeight(c.hd.barEdge), c.hd.height)
        for c in pf.columns.values() if c.guid and c.hd.barEdge.shown]
check(len(xpb_) >= 2 and all(b[:7] == (0, 160, 10, 1, 158, 8, 8) and b[7] == b[8] for b in xpb_),
      "party panel: the experience bar's frame 0 to 160 and 10 tall, the track 1 inside it, the header ending at its "
      "lowest pixel: %r" % xpb_)
d_ = list(P.ScreenRect(pf.view).values())
c_ = list(P.ScreenRect(pf.close).values())
check(abs((d_[1] + d_[3]) / 2 - (c_[1] + c_[3]) / 2) <= 0.5 and d_[2] <= c_[0],
      "party panel: the View button on the title bar, level with the close button's middle, left of it %r %r" % (d_, c_))
# broken as in 251-alpha: the inset at the template's place, the box at the header's top: both faults said
pf.Inset.ClearAllPoints(pf.Inset)
pf.Inset.SetPoint(pf.Inset, "TOPLEFT", pf, "TOPLEFT", 4, -41)
pf.Inset.SetPoint(pf.Inset, "BOTTOMRIGHT", pf, "BOTTOMRIGHT", -6, 4)
pf.view.ClearAllPoints(pf.view)
pf.view.SetPoint(pf.view, "TOPLEFT", pf, "TOPLEFT", 20, -40)
said = ground(pf)
check(len(said) == 4 and said[0].startswith("Fail Party panel: a header's ") and " on the inset, " in said[0]
      and said[1].startswith("Fail Party panel: the experience bar 10.0 tall, its lowest pixel -")
      and said[2].startswith("Fail Party panel: the View button not on the title bar"),
      "party panel: an inset over the header, the experience bar off the inset's top and a View button off the middle "
      "are faults %r" % said)
pf.Inset.ClearAllPoints(pf.Inset)       # put back as drawn
pf.Inset.SetPoint(pf.Inset, "TOPLEFT", pf, "TOPLEFT", 4, -pf.insetTop)
pf.Inset.SetPoint(pf.Inset, "BOTTOMRIGHT", pf, "BOTTOMRIGHT", -6, 4)
pf.view.ClearAllPoints(pf.view)
pf.view.SetPoint(pf.view, "RIGHT", pf.close, "LEFT", -2, 0)
check(ground(pf)[:1] == ["Pass Party panel: every header on the bright ground, above the inset"], "party panel: put back")

# ---------------------------------------------------------------------------------------------------------------------
# Durability & Fit (Holger, 9 Dec 2026, refine/condition-and-fit): one band of two cells, Durability at x 0 and Fit at
# x 84, 76 wide, each with its 10 px icon in its bar's words (the repair hammer, a chest; 15 Dec 2026, calm-party-rows
# I2: 14 and 98, 62 wide after a 12 px icon until then), saying what the model's rows say; on
# the doll the repair hammer marks a worn item (orange below 50%, red below the durability minimum), fades in and out
# ---------------------------------------------------------------------------------------------------------------------
EQ = """function(guid)
    local f = AllSetPartyPanel
    for _, col in ipairs(f.columns) do
        if col.guid == guid then
            local out = {}
            for k, c in ipairs(col.equip) do
                local _, _, _, x = c:GetPoint(1)
                out[k] = { shown = c.shown, w = c.w, x = x - (col.drawX or col.x or 0),
                           text = c.bar.shown and c.bar.text:GetText() or (c.text.shown and c.text:GetText()) or nil,
                           icon = c.icon:GetTexture(), iconW = c.icon.w }
            end
            local h = col.doll.slots[5].hammer
            out.hammer = { alpha = rawget(h, "alpha") or 1, border = { h.border:GetVertexColor() } }
            return out
        end
    end
end"""
eq = w.clients[LEAD].eval(EQ)
for who in (A, B, C):
    e = eq(who)
    d = model_rows(w, who)
    check(e[1].shown and e[2].shown and (e[1].x, e[2].x) == (0, 84) and e[1].w == e[2].w == 76
          and e[1].iconW == e[2].iconW == 10 and e[1].icon == P.REPAIR_ICON and "Chest" in str(e[2].icon)
          and e[1].text == d["Durability"] and e[2].text == d["Fit"],
          "party panel: Durability & Fit cells at 0 and 84, 76 wide, a 10 px hammer and chest in the bars, saying what the "
          "model's rows say: %r %r" % ((e[1].x, e[2].x, e[1].w, e[1].text, e[2].text),
                                 (d.get("Durability"), d.get("Fit"))))
gbw = w.g(BORIN)
def borin_chest(cur):
    gbw.DURABILITY[5] = w.clients[BORIN].table_from([cur, 100])
    w.fire(BORIN, "UPDATE_INVENTORY_DURABILITY")
alphas = []
borin_chest(40)
for _ in range(240):
    play(w, LEAD, 1 / 60, step=1 / 60)
    alphas.append(eq(B).hammer.alpha)
    if alphas[-1] == 1 and P.MotionIdle():
        break
h40 = eq(B).hammer
check(alphas[-1] == 1 and any(0 < a < 1 for a in alphas) and all(b >= a - 1e-9 for a, b in zip(alphas, alphas[1:]))
      and [round(v, 2) for v in list(h40.border.values())[:3]] == [round(v, 2) for v in list(P.GRADE_TEXT.warn.values())[:3]],
      "party panel: Borin's chest at 40%%: the hammer fades in, orange: %r" % ([round(a, 2) for a in alphas[:6]],))
borin_chest(20); play(w, LEAD, 35)
h20 = eq(B).hammer
check(h20.alpha == 1 and [round(v, 2) for v in list(h20.border.values())[:3]]
      == [round(v, 2) for v in list(P.GRADE_TEXT.bad.values())[:3]],
      "party panel: below the durability minimum (30%%) the hammer is red")
borin_chest(100); play(w, LEAD, 35)
check(eq(B).hammer.alpha == 0, "party panel: repaired, the hammer is gone")

# ---------------------------------------------------------------------------------------------------------------------
# What no test reached before the test coverage audit (9 Dec 2026): a row on its way in a bar's place, a player leaving,
# dragging the panel, a tooltip filling again while the pointer stays
# ---------------------------------------------------------------------------------------------------------------------
# Borin's hello is here, his rows aren't: his Bags cell says "Checking..." where the bar goes, the bar hidden
cw = World(party())
log_in(cw)
cw.run(1); cw.suspend(BORIN)
cg = cw.g(LEAD)
cg.PR.ShowPartyPanel(); play(cw, LEAD, 3)
bcol = next(c for c in cg.AllSetPartyPanel.columns.values() if c.guid == cw.guid(BORIN))
check(bcol.content and bcol.bags.shown and not bcol.bags.bar.shown and bcol.bags.text.GetText(bcol.bags.text) == "Checking...",
      "rows on their way: Borin's Bags cell says \"Checking...\" in the bar's place, no bar: %r"
      % (bcol.bags.text and bcol.bags.text.GetText(bcol.bags.text)))
# every waiting word on the panel fits its box, with the game's up to 7% wider letters, so none wraps in the middle of
# its dots' colour code ("Checking.", "|cffdcdc..." in the 50 wide System and Talents cells, 23 Dec 2026)
WAITING = """function(root)
    local seen, out = {}, {}
    local function walk(t, depth)
        if type(t) ~= "table" or seen[t] or depth > 6 then return end
        seen[t] = true
        for k, v in pairs(t) do
            if k ~= "parent" and k ~= "owner" and type(v) == "table" then
                if v.GetText and v.GetUnboundedStringWidth and v.shown then
                    local txt = v:GetText()
                    if type(txt) == "string" and txt:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):find("%.%.%.$") then
                        out[#out + 1] = { text = txt, w = v:GetUnboundedStringWidth(), box = v:GetWidth() }
                    end
                end
                walk(v, depth + 1)
            end
        end
    end
    walk(root, 0)
    return out
end"""
waiting_ = cw.clients[LEAD].eval(WAITING)(bcol)
waiting_ = [waiting_[i] for i in range(1, len(waiting_) + 1)]
check(len(waiting_) >= 8 and all(x["box"] <= 0 or x["w"] * 1.07 <= x["box"] + 0.01 for x in waiting_),
      "waiting words: every one on Borin's column fits its box, none wraps: %d found, %r" % (len(waiting_),
      [(x["text"], round(x["w"], 1), x["box"]) for x in waiting_ if x["box"] > 0 and x["w"] * 1.07 > x["box"] + 0.01]))
cw.resume(BORIN); play(cw, LEAD, 5)
check(bcol.bags.bar.shown and not bcol.bags.text.shown and "used" in bcol.bags.bar.text.GetText(bcol.bags.bar.text),
      "rows on their way: once here, the bar in its place and the words gone")

# A player leaves: the panel is one column narrower, the leaver's column (keyed by GUID) released with all its cells
# hidden, none of them hoverable
ncol = len([c for c in snap(cw, LEAD)])
left_ = next(c for c in cg.AllSetPartyPanel.columns.values() if c.guid == cw.members[3]["guid"])
cw.members.pop(3); roster_update(cw); play(cw, LEAD, 2)
check(len(snap(cw, LEAD)) == ncol - 1 == 4 and left_.guid is None and not left_.hd.frame.shown and not left_.bags.shown
      and not left_.doll.shown and not any(c.shown for c in left_.food.values())
      and left_ not in list(cg.AllSetPartyPanel.columns.values()),
      "a player leaves: 4 columns, the leaver's column released, its cells hidden: %r"
      % [c["name"] for c in snap(cw, LEAD)])
check(DAX not in [c["name"] for c in snap(cw, LEAD)], "a player leaves: Dax's column is gone, the others close up")

# Dragged: its place is saved (whole pixels) and it opens there again
pf = cg.AllSetPartyPanel
pf.left, pf.top = 300.4, 700.6
pf.sc.OnDragStart(pf); pf.sc.OnDragStop(pf)
check(saved(cg, "partyPanelPos").x == 300 and saved(cg, "partyPanelPos").y == 701, "drag: the party panel's place is saved")
cg.PR.HidePartyPanel(); cg.PR.ShowPartyPanel()
check((pf.point, pf.x, pf.y) == ("TOPLEFT", 300, 701), "drag: it opens where it was left")

# The pointer stays on Borin's Bags bar while his bags change: the tooltip fills again with the new numbers
bags = bcol.bags
bags.sc.OnEnter(bags)
before = tip(cw, LEAD)
gb_ = cw.g(BORIN)
gb_.BAGS[0].free = gb_.BAGS[0].free - 3; cw.fire(BORIN, "BAG_UPDATE_DELAYED")
play(cw, LEAD, 4)
after = tip(cw, LEAD)
free_ = gb_.BAGS[0].free
check(cg.TIP_SHOWN() and any(l.startswith("Backpack") and "%d/" % (free_ + 3) in l for l in before)
      and any(l.startswith("Backpack") and "%d/" % free_ in l for l in after),
      "hover: the tooltip of a cell under the pointer fills again when its row changes %r -> %r" % (before[:3], after[:3]))
bags.sc.OnLeave(bags)

# ---------------------------------------------------------------------------------------------------------------------
# Keys and motion (architecture https://claude.ai/artifact/8Zg2DoErYKfr3pUAiYe2cp, groups F and G of pull request 2):
# players leaving and joining again, and the same session with motion on and off
# ---------------------------------------------------------------------------------------------------------------------
def keyed_session(motion):
    kw = settled_party(World(quest_world()))
    kg = kw.g(LEAD)
    kg.PR.SetSetting("motion", motion)
    kg.PR.ShowPartyPanel(); play(kw, LEAD, 6)
    seen = []
    # Borin's bags fill, Cira turns in a quest, the frames sort by role, Dax leaves and joins again three times
    gb_ = kw.g(BORIN)
    gb_.BAGS[0].free = gb_.BAGS[0].free - 4; kw.fire(BORIN, "BAG_UPDATE_DELAYED")
    cl_ = kw.clients[CIRA]
    kw.g(CIRA).QUESTS = cl_.table_from([cl_.table_from({"id": q, "level": lv, "ready": r})
                                        for q, lv, r in ((135, 18, False), (153, 18, True), (103, 19, False), (9, 14, False))])
    kw.fire(CIRA, "QUEST_TURNED_IN", 65, 500, 0); kw.fire(CIRA, "QUEST_REMOVED", 65)
    play(kw, LEAD, 4)
    kg.SORT_BY = 0
    roster_update(kw); play(kw, LEAD, 2)
    # Borin levels up, Cira goes offline and comes back (PR 3: the header's texts, a column emptied and filled again)
    kw.members[1]["level"] = 21; kw.sync_roster(frames=False); play(kw, LEAD, 2)
    kw.members[2]["online"] = False; roster_update(kw); play(kw, LEAD, 2)
    kw.members[2]["online"] = True; roster_update(kw); play(kw, LEAD, 4)
    dax = kw.members[3]
    for _ in range(3):
        kw.members.pop(3); roster_update(kw); play(kw, LEAD, 2)
        seen.append(keys(kw, LEAD))
        kw.members.insert(3, dax); roster_update(kw); play(kw, LEAD, 2)
        seen.append(keys(kw, LEAD))
    # Basics, Consumables and Quests fold (Holger, 13 Dec 2026), Borin's bags change while folded, Consumables opens
    pf = kg.AllSetPartyPanel
    for b in pf.bands.values():
        if b.toggle and b.id != "equipment":
            b.toggle.sc.OnClick(b.toggle, "LeftButton")
    play(kw, LEAD, 2)
    gb_.BAGS[0].free = gb_.BAGS[0].free + 2; kw.fire(BORIN, "BAG_UPDATE_DELAYED")
    play(kw, LEAD, 2)
    next(b for b in pf.bands.values() if b.id == "consumables").toggle.sc.OnClick(
        next(b for b in pf.bands.values() if b.id == "consumables").toggle, "LeftButton")
    play(kw, LEAD, 5)
    # Cira goes offline while two categories are folded: her column narrows to its skeleton, its folded rows outlines
    kw.members[2]["online"] = False; roster_update(kw); play(kw, LEAD, 5)
    return picture(kw, LEAD), seen, kw


pic_on, seen_on, kw_on = keyed_session(True)
dax_ = kw_on.members[3]["guid"]
left_ = seen_on[0::2]
back_ = seen_on[1::2]
check(all(len(k["cols"]) == 4 and dax_ not in [c["guid"] for c in k["cols"]] for k in left_)
      and all(len(k["cols"]) == 5 and dax_ in [c["guid"] for c in k["cols"]] for k in back_),
      "keys: Dax leaves and joins three times: 4 columns, then 5 with his: %r" % [len(k["cols"]) for k in seen_on])
dax_ids = {next(c["id"] for c in k["cols"] if c["guid"] == dax_) for k in back_}
check(all(k["made"] == 5 and k["n"] + k["pool"] == 5 for k in seen_on) and len(dax_ids) == 1,
      "keys: no column made for a player who comes back (5 made, each held or pooled), and he gets his own column "
      "again: %r" % [(k["n"], k["pool"], k["made"]) for k in seen_on])
check(not any(k["twice"] for k in seen_on), "keys: never two lines for one quest in a column")
pic_off, _, _ = keyed_session(False)
check(pic_on == pic_off and pic_on.count("\n") > 60,
      "motion on equals motion off: the same session draws the same party panel, widget by widget (%d widgets)"
      % (pic_on.count("\n") + 1),
      "\n".join(a + "  |  " + b for a, b in zip(pic_on.split("\n"), pic_off.split("\n")) if a != b)[:600])

# ---------------------------------------------------------------------------------------------------------------------
# The party panel moves (value change animations, PR 3 of 4; architecture https://claude.ai/artifact/8Zg2DoErYKfr3pUAiYe2cp,
# groups D, F, H, J and K): opening draws in place; a change glides, counts or flies, frame by frame never past its
# target; whatever reads the panel reads the target; what goes takes no mouse; motion off snaps
# ---------------------------------------------------------------------------------------------------------------------
mw = settled_party(World(quest_world()))
mg = mw.g(LEAD)
MP, MF, M = mg.PR, mg.AllSetPartyPanel, mg.PR.Motion
starts = M.starts
open_turned_in(mw)
MP.ShowPartyPanel()
check(MP.MotionIdle() and M.starts == starts and MF.shown,
      "motion: opening the party panel draws what it knows in place, nothing moves (%d started)" % (M.starts - starts))
play(mw, LEAD, 6)
MB, MC = mw.guid(BORIN), mw.guid(CIRA)


def mcol(guid):
    return next((c for c in MF.columns.values() if c.guid == guid), None)


def frames(seconds, read, until=None):
    """The panel frame by frame (1/60 s): read() after each frame; stops early once until() holds"""
    out = []
    for _ in range(int(seconds * 60)):
        play(mw, LEAD, 1 / 60, step=1 / 60)
        out.append(read())
        if until and until():
            break
    return out


def toward(vals, target):
    """Never moving away from the target, never past it, landing on it"""
    if not vals:
        return False
    first = vals[0]
    up = target >= first
    ok = all((b >= a - 1e-9) if up else (b <= a + 1e-9) for a, b in zip(vals, vals[1:]))
    within = all((first - 1e-9 <= v <= target + 1e-9) if up else (target - 1e-9 <= v <= first + 1e-9) for v in vals)
    return ok and within and abs(vals[-1] - target) < 1e-6


# Cira walks from a zone whose long name wraps to Westfall: her zone fits on one line, her header (the tallest) shrinks,
# and the inset's top and the View button glide up with it (kind layout), landing at the experience bars
# left (the Hearthstone beside the zone did this until header B, 9 Dec 2026: it is in the zone's tooltip now)
mw.members[2]["map"] = "The Northern Stranglethorn Vale Highlands"; mw.sync_roster(frames=False)
MP.RefreshPartyPanel()
play(mw, LEAD, 3)
top0 = MF.insetTop
mw.members[2]["map"] = "Westfall"; mw.sync_roster(frames=False)
MP.RefreshPartyPanel()
tops = frames(2, lambda: MF.insetTop, lambda: M.Channel(MF, "window", "inset") is None and MF.insetTop != top0)
heads_ = [c.hd.height for c in MF.columns.values() if c.guid and c.hd.name.shown]
check(MF.insetTop == 30 + max(heads_) and MF.insetTop < top0 and len(set(tops)) > 2
      and toward([top0] + tops, MF.insetTop),
      "motion: a header that shrinks takes the inset's top up with it, gliding (%r -> %r over %d frames)"
      % (top0, MF.insetTop, len(tops)))

# No line where a fill ends (Holger, 22 Dec 2026: the line sat a pixel short of the snapped fill, a bright sliver after
# it): a short bar ("45 ms" of 600) and a long one draw no seam texture, only the fill's light
sb_ = MP.NewBar(MF, 136)
MP.PaintBar(sb_, "45 ms", 45, 600, MP.GRADE_BAR.good, MF, "test seam bar", "snap")
sb2_ = MP.NewBar(MF, 136)
MP.PaintBar(sb2_, "81%", 81, 100, MP.GRADE_BAR.good, MF, "test seam bar 2", "snap")
check(getattr(sb_, "seam", None) is None and getattr(sb2_, "seam", None) is None and sb_.fillLight is not None,
      "bars: no dark line where the fill ends, short or long (it left a bright sliver after it)")

# Framerate and Network as bars (15 Dec 2026, calm-party-rows): their kind is still perf, so a bar of theirs moves at
# most once every 2 s: 30 fps drawn, 45 comes and glides, 55 half a second later waits its turn, then glides and lands
pb_ = MP.NewBar(MF, 50)
MP.PaintBar(pb_, "30 fps", 30, 60, MP.GRADE_BAR.good, MF, "test perf bar", "perf")
v0_ = pb_.value
MP.PaintBar(pb_, "45 fps", 45, 60, MP.GRADE_BAR.good, MF, "test perf bar", "perf")
early_ = frames(0.5, lambda: pb_.value)
MP.PaintBar(pb_, "55 fps", 55, 60, MP.GRADE_BAR.good, MF, "test perf bar", "perf")
late_ = frames(4, lambda: pb_.value, lambda: M.Channel(MF, "test perf bar", "fill") is None and pb_.value == 55)
first2_ = early_ + late_[:int(1.4 * 60)]
check(v0_ == 30 and max(first2_) <= 45 + 1e-9 and abs(late_[-1] - 55) < 1e-6 and toward(early_ + late_, 55)
      and pb_.text.GetText(pb_.text) == "55 fps",
      "motion: a Framerate bar moves at most once every 2 s: 45 first, 55 after its turn, landing there (%r ... %r)"
      % ([round(v, 1) for v in first2_[::20]], round(late_[-1], 2)))
M.Forget(MF, "test perf bar"); pb_.Hide(pb_)

# Borin's bags fill: the bar glides there over about 0.65 s, its words already say the new numbers (readers see the
# target), frame by frame it only moves toward it
bc = mcol(MB)
bar = bc.bags.bar
bkey = bc.kc["Bags"]
before_text = bar.text.GetText(bar.text)
gbm = mw.g(BORIN)
gbm.BAGS[0].free = gbm.BAGS[0].free - 6; mw.fire(BORIN, "BAG_UPDATE_DELAYED")
frames(3, lambda: None, lambda: M.Channel(MF, bkey, "fill") is not None)
ch = M.Channel(MF, bkey, "fill")
mid_text = bar.text.GetText(bar.text)
check(ch is not None and mid_text != before_text and mid_text == M.Target(MF, bkey, "text"),
      "motion: Borin's Bags bar glides to its new fill; its words already say the target (%r -> %r)"
      % (before_text, mid_text))
fills = frames(1.2, lambda: M.Channel(MF, bkey, "fill") and M.Channel(MF, bkey, "fill").p0 is not None
               and bar.value or bar.value, lambda: M.Channel(MF, bkey, "fill") is None)
target_fill = M.Target(MF, bkey, "fill")
check(len(fills) <= 0.75 * 60 and M.Channel(MF, bkey, "fill") is None,
      "motion: the bar lands within 0.65 s and a frame (%d frames)" % len(fills))
_, total_ = bar.GetMinMaxValues(bar)
check(toward(fills, target_fill * total_),
      "motion: frame by frame the bar's fill only moves toward its target, never past it, and lands on it: %r"
      % [round(v, 2) for v in fills[:6]])
# what a tooltip check reads of the cell mid-way: the target (DrawnCell reads the words, which hold the target)
gbm.BAGS[0].free = gbm.BAGS[0].free + 3; mw.fire(BORIN, "BAG_UPDATE_DELAYED")
frames(3, lambda: None, lambda: M.Channel(MF, bkey, "fill") is not None)
check(M.Channel(MF, bkey, "fill") is not None and bar.text.GetText(bar.text) == M.Target(MF, bkey, "text")
      and bar.text.GetText(bar.text) == bc.rows.Bags.text,
      "readers: mid-glide the bar's words are what the model says, not a number on the way: %r"
      % bar.text.GetText(bar.text))
# its words count (Counter): only the numbers differ, "7/16 free" to "10/16 free"
check(M.Channel(MF, bkey, "text") is not None and M.Channel(MF, bkey, "text").mode == "count",
      "motion: the Bags bar's words count to the new numbers (Counter)")
# every bar's words in the game's outlined font, also the numbers while they count (design review, 11 Dec 2026, T2:
# "1 / 3" read "| / 3" where the fill's edge cut the 1; now "1/3", outlined)
pbars = [c.bar for c in list(bc.fixedCells.values()) + list(bc.others.values()) if mg.rawget(c, "bar") and c.shown]
check(len(pbars) >= 4 and all(b.text.fontFlags == "OUTLINE" for b in pbars)
      and all("/ " not in (b.text.GetText(b.text) or "") for b in pbars),
      "party panel: every bar's words outlined and written without spaces round the slash: %r"
      % [(b.text.GetText(b.text), b.text.fontFlags) for b in pbars])
frames(1.5, lambda: None, lambda: MP.MotionIdle())
check(MP.MotionIdle() and (mg.rawget(bar.text, "alpha") or 1) == 1 and bar.text.GetText(bar.text) == bc.rows.Bags.text,
      "motion: the count lands: the bar's own words shown again, nothing left moving")

# Borin levels up: "Level 20 Warrior" counts to 21 (Counter, like every number; header B, 9 Dec 2026: no level on the
# portrait any more)
lvl = bc.hd.level
lkey = bc.kc["head "] + "level"
mw.members[1]["level"] = 21; mw.sync_roster(frames=False)
frames(3, lambda: None, lambda: M.Channel(MF, lkey, "text") is not None)
check(M.Channel(MF, lkey, "text") is not None and M.Channel(MF, lkey, "text").mode == "count",
      "motion: a level-up's level counts (Counter)")
frames(2, lambda: None, lambda: M.Channel(MF, lkey, "text") is None)
check(lvl.GetText(lvl) == "Level 21", "motion: the level lands on 21: %r" % lvl.GetText(lvl))

# Borin gains experience: the bar under his portrait glides to its new share, frame by frame toward it, never past it,
# and lands; the rested stretch with it (header A, 9 Dec 2026)
hd = bc.hd
xkey = bc.kc["head "] + "xp"
play(mw, LEAD, 3)
f0 = hd.fillShare
gbm.XP = mw.clients[BORIN].table_from([18000, 25000, 2000]); mw.fire(BORIN, "PLAYER_XP_UPDATE", "player")
frames(40, lambda: None, lambda: M.Channel(MF, xkey, "fill") is not None)
check(M.Channel(MF, xkey, "fill") is not None, "motion: Borin's experience bar glides to its new share")
xt = M.Target(MF, xkey, "fill")
xs_ = frames(1.5, lambda: hd.fillShare, lambda: M.Channel(MF, xkey, "fill") is None)
check(xt is not None and abs(xt - 0.72) < 0.01 and toward([f0] + xs_, xt),
      "motion: frame by frame the experience bar only moves toward 72 %%, never past it, and lands (%.2f -> %.2f, "
      "%d frames)" % (f0, xt or -1, len(xs_)))
# Borin levels up again: the bar empties at once (never backwards through the old share), then glides to the new one
frames(2, lambda: None, lambda: M.Channel(MF, xkey, "fill") is None)
gbm.XP = mw.clients[BORIN].table_from([5000, 26000, 0]); mw.fire(BORIN, "PLAYER_XP_UPDATE", "player")
mw.members[1]["level"] = 22; mw.sync_roster(frames=False)
lv_ = frames(40, lambda: hd.fillShare, lambda: M.Channel(MF, xkey, "fill") is not None)
xt2 = M.Target(MF, xkey, "fill")
up = frames(1.5, lambda: hd.fillShare, lambda: M.Channel(MF, xkey, "fill") is None)
check(xt2 is not None and abs(xt2 - 5000 / 26000) < 0.01 and min(lv_ + up) == 0 and toward([0] + up, xt2),
      "motion: a level-up empties the experience bar at once, then it glides up to the new share (%.2f, %d frames)"
      % (xt2 or -1, len(up)))

# Cira turns in quest 65: its line (keyed by quest ID) flies from Ready to turn in to Turned in, frame by frame
# toward its new place, the chains drawn on every frame from where the lines are; the gold light still on it
cc = mcol(MC)
q65 = next(q for q in cc.lines["ready"].values() if q.quest == 65)
y0 = q65.drawY
gcm = mw.g(CIRA)
clm = mw.clients[CIRA]
gcm.QUESTS = clm.table_from([clm.table_from({"id": q, "level": lv, "ready": r})
                             for q, lv, r in ((135, 18, False), (153, 18, True), (103, 19, False), (9, 14, False))])
mw.fire(CIRA, "QUEST_TURNED_IN", 65, 500, 0); mw.fire(CIRA, "QUEST_REMOVED", 65)
frames(3, lambda: None, lambda: M.Channel(MF, q65.motionKey, "y") is not None)
check(M.Channel(MF, q65.motionKey, "y") is not None and any(q.quest == 65 for q in cc.lines["turnedIn"].values()),
      "motion: Cira's turn-in flies her quest line to Turned in (the same line)")
ty = M.Target(MF, q65.motionKey, "y")
ys = frames(1.2, lambda: q65.drawY, lambda: M.Channel(MF, q65.motionKey, "y") is None)
check(ty != y0 and toward([y0] + ys, ty),
      "motion: frame by frame the line only moves toward its new place and lands there (%.0f -> %.0f, %d frames)"
      % (y0, ty, len(ys)))
check(q65.glow.shown, "motion: the moved quest's gold light stays (Holger: the existing glow stays)")

# Borin goes offline: "Offline for 0 min" snaps (offline minutes count up every minute)
mw.members[1]["online"] = False; roster_update(mw)
frames(3, lambda: None, lambda: (bc.hd.phrase.GetText(bc.hd.phrase) or "").startswith("Offline"))
check((bc.hd.phrase.GetText(bc.hd.phrase) or "").startswith("Offline")
      and M.Channel(MF, bc.kc["head "] + "phrase", "text") is None,
      "motion: \"Offline for 0 min\" snaps, no flip: %r" % bc.hd.phrase.GetText(bc.hd.phrase))
mw.members[1]["online"] = True; roster_update(mw)
play(mw, LEAD, 4)
# back online, his experience bar has its fill again (design review 11 Dec 2026, finding 11: the simulated players'
# bars stayed empty in game; the bar hidden while offline came back at the same share, which Motion had already, so
# nothing drew the fill again)
frames(2, lambda: None, lambda: M.Channel(MF, xkey, "fill") is None)
check(hd.barShown and hd.fill.shown and abs(hd.fill.w - hd.fillShare * hd.barW) < 0.5 and hd.fillShare > 0.1,
      "motion: back online, the experience bar is drawn filled at its share again (%r, %s, %.2f)"
      % (hd.barShown, hd.fill.shown, hd.fillShare or -1))
check(abs(hd.Drawn().xp - hd.fillShare) < 1e-9,
      "self test: the header as drawn reports the fill it shows, so the Experience hover check sees an empty bar (%r)"
      % hd.Drawn().xp)
hd.fill.Hide(hd.fill)
check(hd.Drawn().xp == 0, "self test: a hidden fill is drawn as 0, whatever share it holds (%r)" % hd.Drawn().xp)
hd.fill.Show(hd.fill)

# Dax leaves: his column empties in its place (fades out, takes no mouse), then is released and the others
# glide to their new widths and places; he joins again: his column fades in from nothing as the others make room
MD = mw.members[3]["guid"]
dax = mw.members[3]
dc_ = mcol(MD)
ec_ = mcol(mw.guid(ELI))
ex0, w0 = ec_.x, MF.w
mw.members.pop(3); roster_update(mw)
frames(3, lambda: None, lambda: dc_.leaving)
check(dc_.leaving and not any(c.guid for c in dc_.head.values()) and ec_.x == ex0,
      "motion: a player who leaves: his column empties in its place and takes no mouse, the others stay until it "
      "is gone")
alphas = frames(1, lambda: mg.rawget(dc_.frame, "alpha") if mg.rawget(dc_.frame, "alpha") is not None else 1,
                lambda: dc_.guid is None)
check(dc_.guid is None and toward([v for v in alphas if v is not None], alphas[-1]) and min(alphas) < 0.5,
      "motion: it fades out, then is released (%d frames)" % len(alphas))
xs = frames(1.2, lambda: ec_.drawX, lambda: M.Channel(MF, ec_.kc["x"], "x") is None and MP.MotionIdle())
check(ec_.x != ex0 and toward([ex0] + xs, ec_.x) and ec_.geo.w == 115 and mcol(mw.guid(BORIN)).geo.w == 219
      and MF.w - w0 == ec_.x - ex0,
      "motion: then the others widen to a party of four's 219 and Eli's narrow column glides beside them, the window's "
      "edge with it (%.0f -> %.0f, the window %.0f -> %.0f) %r" % (ex0, ec_.x, w0, MF.w, xs[::10]))
mw.members.insert(3, dax); roster_update(mw)
frames(3, lambda: None, lambda: mcol(MD) is not None)
dn = mcol(MD)
fa = frames(1, lambda: mg.rawget(dn.frame, "alpha") if mg.rawget(dn.frame, "alpha") is not None else 1,
            lambda: MP.MotionIdle())
check(dn is not None and fa and fa[0] < 0.5 and fa[-1] == 1 and toward(fa, 1),
      "motion: a player who joins: his column fades in from nothing (%r)" % [round(a, 2) for a in fa[:4]])

# A quest line that goes: fades out where it was and takes no mouse (Cira abandons 153)
q153 = next(q for q in cc.lines["ready"].values() if q.quest == 153)
gcm.QUESTS = clm.table_from([clm.table_from({"id": q, "level": lv, "ready": r})
                             for q, lv, r in ((135, 18, False), (103, 19, False), (9, 14, False))])
mw.fire(CIRA, "QUEST_REMOVED", 153)
frames(3, lambda: None, lambda: q153.leaving)
check(q153.leaving and q153.shown and q153.guid is None and not any(q.quest == 153 for s_ in cc.lines.values()
                                                                    for q in s_.values()),
      "motion: an abandoned quest's line fades out where it was, takes no mouse, and is no longer one of the lines")
frames(1.5, lambda: None, lambda: not q153.shown)
check(not q153.shown, "motion: then it is released (hidden, back to the pool)")

# Her Ready to turn in is empty now: "None" there, grey, dimmed as fine (Holger's pick A, 9 Dec 2026); she accepts a
# quest that is ready at once: "None" fades out frame by frame, then hides, while the quest's line comes
skey = cc.kc["ready status"]
st_ = cc.status["ready"]
frames(1, lambda: None, lambda: M.Channel(MF, skey, "alpha") is None)
check(st_.shown and st_.text.GetText(st_.text) == "None" and mg.rawget(st_, "alpha") == 1,
      "motion: Cira's emptied Ready to turn in says None: %r" % st_.text.GetText(st_.text))
gcm.QUESTS = clm.table_from([clm.table_from({"id": q, "level": lv, "ready": r})
                             for q, lv, r in ((135, 18, False), (153, 18, True), (103, 19, False), (9, 14, False))])
mw.fire(CIRA, "QUEST_ACCEPTED", 153); mw.fire(CIRA, "QUEST_LOG_UPDATE")
frames(8, lambda: None, lambda: M.Channel(MF, skey, "alpha") is not None)
na = frames(1, lambda: mg.rawget(st_, "alpha"), lambda: M.Channel(MF, skey, "alpha") is None)
check(len(na) > 3 and toward([1] + na, 0) and not st_.shown
      and any(q.quest == 153 for q in cc.lines["ready"].values()),
      "motion: a quest comes: None fades out (%d frames), then hides; the quest's line is drawn" % len(na))

# Closed mid-way: everything lands at once
gbm.BAGS[0].free = gbm.BAGS[0].free - 2; mw.fire(BORIN, "BAG_UPDATE_DELAYED")
frames(3, lambda: None, lambda: M.Channel(MF, bkey, "fill") is not None)
moving_ = M.Channel(MF, bkey, "fill") is not None
MP.HidePartyPanel()
check(moving_ and M.Channel(MF, bkey, "fill") is None and abs(bar.value - M.Target(MF, bkey, "fill") * total_) < 1e-6,
      "motion: closing the panel mid-glide lands everything on its target")

# Motion off: the same change snaps, through the same code
MP.SetSetting("motion", False)
MP.ShowPartyPanel(); play(mw, LEAD, 2)
starts = M.starts
was_ = bar.text.GetText(bar.text)
gbm.BAGS[0].free = gbm.BAGS[0].free + 2; mw.fire(BORIN, "BAG_UPDATE_DELAYED")
play(mw, LEAD, 4, step=1 / 30)
check(bar.text.GetText(bar.text) != was_ and M.starts == starts and MP.MotionIdle()
      and abs(bar.value - M.Target(MF, bkey, "fill") * total_) < 1e-6,
      "motion off: a change snaps, nothing starts (%d started): %r -> %r" % (M.starts - starts, was_,
                                                                          bar.text.GetText(bar.text)))
MP.SetSetting("motion", True)

# ---------------------------------------------------------------------------------------------------------------------
# A long name stays inside its column (Holger, 9 Dec 2026: the simulated Maelwyn Silverbrook-Featherstone ran into the next
# column's portrait): a hyphenated word wider than the line breaks after its hyphen; a word with no hyphen breaks inside
# as the last resort; a name that fits is drawn as it is
# ---------------------------------------------------------------------------------------------------------------------
NAME_DRAW = w.clients[LEAD].eval("""function(name)
    local fr = CreateFrame("Frame")
    local h = PR.NewHeader(fr, function() return CreateFrame("Frame") end)
    -- with mail: the name keeps the envelope's room on both sides, 133 of the 160 (20 Dec 2026: only while it shows)
    local height = h.Draw({ name = name, level = 19, classText = "Druid", mail = true }, nil, "n", 175)
    local lines, widest = 0, 0
    for line in (h.name:GetText() .. "\\n"):gmatch("([^\\n]*)\\n") do
        lines = lines + 1
        widest = math.max(widest, 5.5 * #line)
    end
    return h.name:GetText(), lines, widest, h.name.nonSpaceWrap, h.name:GetStringHeight()
end""")
for name_, text_, lines_, inside_ in (
        ("Maelwyn Silverbrook-Featherstonehaven", "Maelwyn Silverbrook-\nFeatherstonehaven", 2, False),
        ("Aldric Thornwood", "Aldric Thornwood", 1, False),
        ("Maelwyn Abcdefghijklmnopqrstuvwxyzabc", "Maelwyn Abcdefghijklmnopqrstuvwxyzabc", None, True)):
    t_, n_, widest_, nsw_, _ = NAME_DRAW(name_)
    check(t_ == text_ and (lines_ is None or n_ == lines_) and bool(nsw_) == inside_
          and (inside_ or widest_ <= 133),
          "long name: %r drawn %r in %s lines, widest %s of 133, may break inside a word %s" % (name_, t_, n_, widest_, nsw_))

# Short words (Holger's pick A, 9 Dec 2026): the narrow cells (System, Talents, the consumable and equipment bars) show
# the Details tab's long corner-case words short and grey, on one line; the hover says the key and the full words
# ---------------------------------------------------------------------------------------------------------------------
S_ = P.ShortText
check((S_("None before level 10"), S_("No trainer visit seen"), S_("Measuring..."), S_("Unknown, older AllSet"),
       S_("Unknown, newer AllSet"), S_("Unknown, the game didn't say"), S_("7, new spells"), S_("12, new spells"),
       S_("2 unspent"), S_("12 unspent"), S_("12, 5 new"), S_("3, 2 new"))
      == ("Not yet", "No visit", "Soon...", "Unknown", "Unknown", "Unknown", "7, new", "12, new", "2", "12",
          "5 new", "2 new"),
      "short words: each long corner case has its short words; spells with new ones only the new (finding 5)")
check(all(S_(t) is None for t in ("None", "7", "Checking...", "62 fps", "Unknown", "5 new")),
      "short words: words that fit have none")
# "Checking..." (51 to 55 wide) wraps in a 50 wide cell: there, and only there, it is "Soon..." (23 Dec 2026)
check(S_("Checking...", True) == "Soon..." and S_("Checking...", False) is None and S_("None", True) is None
      and S_("Measuring...", True) == "Soon...", "short words: \"Checking...\" is \"Soon...\" in a narrow cell only")

sp = party()
sp[1]["level"] = 6                          # Borin below level 10: no talents yet
sw = settled_party(World(sp))
sg = sw.g(LEAD)
sg.PR.ShowPartyPanel(); play(sw, LEAD, 3)
SHORT_SNAP = """function()
    local out = {}
    for _, col in ipairs(AllSetPartyPanel.columns) do
        if col.guid then
            for _, k in ipairs({ "fps", "ms", "unspent", "spells" }) do
                local c = col[k]
                if c.shown and not (c.skel and c.skel.shown) then     -- (an offline player's outline has no words)
                    local t = c.bar.shown and c.bar.text or c.text
                    out[#out + 1] = { guid = col.guid, k = k, text = t:GetText(), full = c.full,
                                      h = t:GetStringHeight(), r = t.r, g = t.g, b = t.b }
                end
            end
        end
    end
    return out
end"""
cells_ = [dict(guid=c.guid, k=c.k, text=c.text, full=c.full, h=c.h, color=(c.r, c.g, c.b))
          for c in sw.clients[LEAD].eval(SHORT_SNAP)().values()]
bguid = sw.guid(BORIN)
b_un = next((c for c in cells_ if c["guid"] == bguid and c["k"] == "unspent"), None)
check(b_un is not None and b_un["text"] == "Not yet" and b_un["full"] == "None before level 10"
      and all(abs(x - 0.66) < 0.01 for x in b_un["color"]),
      "short words: Borin at level 6, Unspent talent points says Not yet in grey, not None before level 10: %r" % b_un)
b_sp = next((c for c in cells_ if c["guid"] == bguid and c["k"] == "spells"), None)
check(b_sp is not None and b_sp["text"] == "No visit" and b_sp["full"] == "No trainer visit seen",
      "short words: no class trainer visit seen, Spells to learn says No visit: %r" % b_sp)
check(cells_ and all(c["h"] <= 12 for c in cells_),
      "short words: every System and Talents cell on one line: %r" % [(c["text"], c["h"]) for c in cells_ if c["h"] > 12])
check(all(c["full"] is None for c in cells_ if c["text"] not in ("Not yet", "No visit", "Unknown")),
      "short words: a cell with its own words keeps no full words: %r" % [c for c in cells_ if c["full"]])
# its hover: the Details tab's (Holger, 13 Dec 2026: "always the bigger hovers"), the talent window's click hint
# with it; Spells to learn with no trainer visit has none, as in the Details tab
bcol_ = next(col for col in sg.AllSetPartyPanel.columns.values() if col.guid == bguid)
un_ = bcol_.unspent
un_.sc.OnEnter(un_)
t_ = tip(sw, LEAD)
check(sg.TIP_SHOWN() and t_[0].startswith("Unspent talent points") and t_[-1].rstrip(".") == sg.PR.TALENTS_CLICK_TEXT.rstrip("."),
      "short words: the hover is the Details tab's, its click hint last: %r" % t_)
un_.sc.OnLeave(un_)
sg.HIDE_TIPS()
sp_ = bcol_.spells
sp_.sc.OnEnter(sp_)
check(not sg.TIP_SHOWN(), "short words: Spells to learn with no trainer visit: no hover, "
      "as in the Details tab: %r" % tip(sw, LEAD))
sp_.sc.OnLeave(sp_)
# the full words are the model's
d_ = model_rows(sw, bguid)
check(d_.get("Unspent talent points") == "None before level 10" and d_.get("Spells to learn") == "No trainer visit seen",
      "short words: the model keeps the full words: %r" % ((d_.get("Unspent talent points"), d_.get("Spells to learn")),))

# ---------------------------------------------------------------------------------------------------------------------
# A window opened from the panel is on its strata, DIALOG, every layer of both (Mouse.lua, PR.ToFront; Holger, 9 Dec 2026:
# "the z-axis is entirely unclear and a mess"); a press on either, or beside both, changes nothing
# ---------------------------------------------------------------------------------------------------------------------
zw = settled_party(World(quest_world()), wait=10)
zg = zw.g(LEAD)
ZP = zg.AllSetPartyPanel
zg.PR.ShowPartyPanel()
zg.PR.ToggleBagWindow(ZP, zw.guid(LEAD))
BW = zg.AllSetBagWindow


def strata():
    return [f_.GetFrameStrata(f_) for f_ in (ZP, ZP.cellLayer, BW)]


check(strata() == ["DIALOG"] * 3, "panels: the panel and the bag window opened from it on DIALOG: %r" % strata())
for over_ in (BW, ZP, None):
    zg.MOUSE_OVER = over_
    zw.fire(LEAD, "GLOBAL_MOUSE_DOWN", "LeftButton")
    check(strata() == ["DIALOG"] * 3 and BW.shown and ZP.shown,
          "panels: a press %s changes nothing: %r" % ("on a window" if over_ else "beside both", strata()))
zg.MOUSE_OVER = None

# The changelog window (/allset changelog) is in the same order (25 Dec 2026: it sat on DIALOG outside it, opened in the
# middle like the AllSet window, and no press on either sorted them): opening it puts it in front, a press on the AllSet
# window puts that in front again, a press on the changelog the changelog; both are on DIALOG or HIGH, never both on DIALOG
zw.slash(LEAD, "changelog")
CHW = zg.AllSetChangelog


def order():
    return ZP.GetFrameStrata(ZP), CHW.GetFrameStrata(CHW)


check(CHW.shown and order() == ("HIGH", "DIALOG"), "panels: the changelog opened over the AllSet window is in front of it: %r" % (order(),))
zg.MOUSE_OVER = ZP
zw.fire(LEAD, "GLOBAL_MOUSE_DOWN", "LeftButton")
check(order() == ("DIALOG", "HIGH"), "panels: a press on the AllSet window brings it in front of the changelog: %r" % (order(),))
zg.MOUSE_OVER = CHW
zw.fire(LEAD, "GLOBAL_MOUSE_DOWN", "LeftButton")
check(order() == ("HIGH", "DIALOG"), "panels: a press on the changelog brings it in front of the AllSet window: %r" % (order(),))
zg.MOUSE_OVER = None
zw.fire(LEAD, "GLOBAL_MOUSE_DOWN", "LeftButton")
check(order() == ("HIGH", "DIALOG"), "panels: a press beside both changes nothing: %r" % (order(),))
zw.slash(LEAD, "changelog")
check(not CHW.shown, "panels: /allset changelog again closes the changelog")
zg.PR.ToFront(ZP)
check(order() == ("DIALOG", "HIGH"), "panels: the AllSet window comes in front again with the changelog closed: %r" % (order(),))

# ---------------------------------------------------------------------------------------------------------------------
# The quest filter (Holger, 10 Dec 2026, refine/party-quest-filter/task.md): the design page's last round
# (https://claude.ai/artifact/V75psFEqUUsvzKr5UXk913) on four players: Aldric (warrior 20, the leader, in Westfall),
# Maelwyn (druid 19), Brakka (hunter 60, in Stormwind City, who finished most of the party's quests long ago) and Tobin
# (priest 18). Each quest's header comes from its owner's quest log; the first four filters are on by default.
# ---------------------------------------------------------------------------------------------------------------------
FQ = {101: "Red Leather Bandanas", 102: "Red Silk Bandanas", 103: "The Defias Brotherhood", 104: "Oh Brother. . .",
      105: "The Unsent Letter", 106: "Aquatic Form", 107: "Seasoned Wolf Kabobs", 108: "Winterfall Activity",
      109: "A Plague Upon Thee", 110: "Bounty on Murlocs", 111: "The Tower of Althalaxx", 112: "The Coastal Menace",
      113: "Dwarven Heritage", 114: "Collecting Memories", 115: "The Forgotten Heirloom"}
AL, MA, BR, TO = "Aldric Thornwood", "Maelwyn Silverbrook", "Brakka Ironhide", "Tobin Ashgrove"
WESTFALL, STORMWIND, DEADMINES = 1436, 1453, 291


def filter_party():
    return [dict(name=AL, cls="WARRIOR", addon=True, role="TANK", level=20, map=WESTFALL,
                 quest_titles={**FQ, 116: FQ[112]},
                 quests=["Westfall", (101, 17, True), (102, 22, False), (103, 22, False), (105, 28, False),
                         "The Deadmines", (104, 26, False), "Stormwind City", (114, 20, False)]),
            dict(name=MA, cls="DRUID", addon=True, role="HEALER", level=19, map=WESTFALL, quest_titles=FQ,
                 quests=["Westfall", (101, 17, False), (102, 22, False), (112, 18, False), "Druid", (106, 16, False),
                         "Darkshore", (111, 19, False), "Stormwind City", (114, 20, False)]),
            dict(name=BR, cls="HUNTER", addon=True, role="DAMAGER", level=60, map=STORMWIND, quest_titles=FQ,
                 quests=["Western Plaguelands", (109, 55, True), "Ironforge", (113, 24, False)],
                 quests_done=[101, 102, 112, 114, 115]),
            dict(name=TO, cls="PRIEST", addon=True, role="HEALER", level=18, map=WESTFALL, quest_titles=FQ,
                 quests=["Westfall", (112, 18, True), (101, 17, False), (102, 22, False), (103, 22, False),
                         "Cooking", (107, 26, False), "Elwynn Forest", (110, 11, False), "Stormwind City",
                         (114, 20, False)])]


fw = World(filter_party())
for who_, done_ in ((AL, "{ id = 116, level = 18, at = GetServerTime() - 300 }, { id = 112, level = 18, at = GetServerTime() - 600 }"),
                    (BR, "{ id = 108, level = 58, at = GetServerTime() - 7200 }")):
    fw.clients[who_].execute('PR.SetSetting("turnedIn", { [UnitGUID("player")] = { %s } })' % done_)
settled_party(fw, leader=AL, wait=10)
fg = fw.g(AL)
FP = fg.PR
FA, FM, FB, FT = (fw.guid(n) for n in (AL, MA, BR, TO))
open_turned_in(fw, AL)
FP.ShowPartyPanel()
play(fw, AL, 8)
FPF = fg.AllSetPartyPanel
fguids = fw.clients[AL].table_from([FA, FM, FB, FT])


def fparty():
    play(fw, AL, 1)
    return FP.PartyQuests(fguids)


# Unit: PR.PartyQuests' filters, on the rows as they came. Each filter hides and gives its reason; the first filter in the
# menu's order wins; a filter asks only the players without the quest
fq = fparty().quests
check({i: fq[i].hidden for i in FQ if fq[i]} == {101: None, 102: None, 103: None, 104: "red", 105: "red",
                                                106: "classrace", 107: "profession", 108: "red", 109: "red",
                                                110: "grey", 111: None, 112: None, 113: "red", 114: None},
      "filter: the default filters hide class, profession, red-for-someone and grey-for-everyone quests: %r"
      % {i: fq[i].hidden for i in FQ if fq[i]})
check(fq[104].why == FM and fq[108].why == FA and fq[113].why == FM and fq[106]["class"] == "DRUID"
      and fq[107].prof == 185 and fq[104].map == DEADMINES and fq[103].map == WESTFALL,
      "filter: red names the first player in the column order for whom it is red and who doesn't have it (Maelwyn for "
      "Oh Brother, not Aldric, who has it); the headers' class, profession and map")
check(fq[103].hidden is None and fq[103].sections[FT] == "open",
      "filter: The Defias Brotherhood (22) is orange, not red, for Maelwyn (19): shown")
check(sorted(fparty().hidden.values()) == [104, 105, 106, 107, 108, 109, 110, 113],
      "filter: 8 quests hidden, as the design page's last round: %r" % sorted(fparty().hidden.values()))
check(fq[101].done[FB] and not FP.PartyNotOn(fq[101], FB) and fq[101].usual and not fq[104].usual,
      "filter: a quest Brakka finished long ago counts as his (not Not on); a hidden quest isn't one the party is on")

# The panel: hidden quests in no column, every quest line in its column's player's difficulty colour, turned in too
fs = {c["guid"]: c for c in snap(fw, AL)}
shown_ = {g_: sorted(set(sum((c["quests"][s_] for s_ in ("turnedIn", "ready", "open", "noton")), []))) for g_, c in fs.items()}
check(shown_ == {FA: [101, 102, 103, 114, 116], FM: [101, 102, 111, 112, 114], FB: [], FT: [101, 102, 103, 112, 114]},
      "filter: the columns leave the hidden quests out (Brakka's three are all hidden): %r" % shown_)
check(all(not c["quests"]["noton"] for c in fs.values()) and FPF.notOnShown is False,
      "filter: Brakka finished the party's quests long ago: no Not on for him, and so no Not on row")
# A chain's steps share a title and level (Holger, 11 Dec 2026: Rook showed "[14] Call of Fire" twice): Aldric turned in
# 116 and 112, both "The Coastal Menace" at 18; one line, the latest
check(116 in shown_[FA] and 112 not in shown_[FA],
      "chain: two turn-ins of one title and level are one line in the column: %r" % shown_[FA])
# "6 hidden" (Holger, 27 Dec 2026, refine/hidden-quests/brief.md): "None" read as a fault when his own filter hid a
# player's every quest. A section with nothing to show says how many the filter hides, after a small funnel; "None" only
# where there is no quest; a list that is only partly hidden stays as it is
SAYS = """function(guid)
    for _, col in ipairs(AllSetPartyPanel.columns) do
        if col.guid == guid then
            local out = {}
            for _, sec in ipairs({ "ready", "open", "noton", "turnedIn" }) do
                local st = col.status[sec]
                out[sec] = not st.shown and "" or (st.text:GetText() .. (st.funnel.shown and " F" or "")
                    .. (st:IsMouseEnabled() and " M" or "") .. " " .. st.indent)
            end
            return out
        end
    end
end"""


def says(world, viewer, guid):
    return dict(world.clients[viewer].eval(SAYS)(guid).items())


def hid_status(panel, guid, sec):
    return next(c_ for c_ in panel.columns.values() if c_.guid == guid).status[sec]


def hid_hover(world, viewer, st):
    g_ = world.g(viewer)
    g_.HIDE_TIPS()
    st.sc.OnEnter(st)
    lines_ = [g_.PR.PlainText(x_) for x_ in world.clients[viewer].eval(TIP_TEXT)().values()] if g_.TIP_SHOWN() else []
    lit_, ctx_ = g_.PR.MouseLight(st), g_.PR.mouseListed[st].agree(st)
    faults_ = world.clients[viewer].table_from([])
    world.clients[viewer].execute("TS_ = LOAD_TESTS()")
    if ctx_:
        g_.TS_.TooltipAgreeFaults(ctx_, "hidden", faults_)
    st.sc.OnLeave(st)
    g_.HIDE_TIPS()
    return lines_, lit_, list(faults_.values())


TIP_TEXT = """function()
    local out = {}
    for _, l in ipairs(PR.TooltipLines(PR.ShownTip())) do
        local r = l.right and l.right ~= "" and l.right or nil
        if (l.left or ""):find("%S") then out[#out + 1] = l.left .. (r and " | " .. r or "")
        elseif r then out[#out] = out[#out] .. " " .. r end          -- a long value goes on over the next line
    end
    return out
end"""
sb_ = says(fw, AL, FB)
check(sb_ == {"ready": "1 hidden F M 14", "open": "1 hidden F M 14", "noton": "", "turnedIn": "1 hidden F M 14"},
      "hidden: Brakka's quests are all hidden: \"1 hidden\" with the funnel in each section, 14 right for it: %r" % sb_)
sm_, st2_ = says(fw, AL, FM), says(fw, AL, FT)
check(sm_["ready"] == "None 0" and sm_["open"] == "" and st2_["open"] == "" and st2_["turnedIn"] == "None 0",
      "hidden: Maelwyn has nothing to turn in: None, no funnel, no mouse; her partly hidden Open says nothing: %r %r" % (sm_, st2_))
hs_ = hid_status(FPF, FB, "ready")
hl_, lit_, hf_ = hid_hover(fw, AL, hs_)
check(hl_ == ["Hidden by the quest filter", "[55] A Plague Upon Thee | Red for Aldric", "Click: quest filter."]
      and lit_ == "line" and not hf_, "hidden: its hover names the quest and why, and it lights: %r %r %r" % (hl_, lit_, hf_))
check(not FPF.filterMenu.IsShown(FPF.filterMenu), "hidden: the filter's menu is closed before the click")
fg.MOUSE_OVER = hs_
fw.fire(AL, "GLOBAL_MOUSE_DOWN", "LeftButton")
hs_.sc.OnMouseDown(hs_, "LeftButton")
hs_.sc.OnMouseUp(hs_, "LeftButton")
check(FPF.filterMenu.IsShown(FPF.filterMenu) and not fg.TIP_SHOWN(), "hidden: a click opens the filter's menu, the hover gone")
fw.fire(AL, "GLOBAL_MOUSE_DOWN", "LeftButton")
hs_.sc.OnMouseUp(hs_, "LeftButton")
check(FPF.filterMenu.IsShown(FPF.filterMenu), "hidden: a second click leaves the menu open")
fg.MOUSE_OVER = None
fw.fire(AL, "GLOBAL_MOUSE_DOWN", "LeftButton")
check(not FPF.filterMenu.IsShown(FPF.filterMenu), "hidden: a press elsewhere closes it")
# folded or open, the same word; the filter showing them again brings the list, and the word goes with its funnel
fpart_ = next(b_ for b_ in FPF.bands.values() if b_.id == "open").part
fpart_.sc.OnClick(fpart_, "LeftButton")
play(fw, AL, 2)
sb_, sm_ = says(fw, AL, FB), says(fw, AL, FM)
check(sb_["open"] == "1 hidden F M 14" and sm_["open"] == "5 quests M 0", "hidden: Open folded: Brakka's 1 hidden, "
      "Maelwyn's count of what she shows: %r %r" % (sb_, sm_))
fpart_.sc.OnClick(fpart_, "LeftButton")
FP.SetQuestFilter("red", False)
play(fw, AL, 2)
sb_ = says(fw, AL, FB)
check(sb_["ready"] == sb_["open"] == sb_["turnedIn"] == "" and not hs_.IsMouseEnabled(hs_),
      "hidden: Red for Someone ticked: Brakka's lists are back, no word: %r" % sb_)
# every line unticked: the number is the section's quests, and it counts on when one comes
FP.SelectQuestFilters(fparty(), "None")
play(fw, AL, 2)
sa_ = says(fw, AL, FA)
check(sa_["open"] == "5 hidden F M 14" and sa_["ready"] == "1 hidden F M 14" and sa_["turnedIn"] == "1 hidden F M 14"
      and sa_["noton"] == "", "hidden: None ticked: Aldric's 5 open, 1 ready, his two turn-ins of one title are one: %r" % sa_)
FP.SetSetting("questFilters", None)
play(fw, AL, 2)

# Not on: "1 hidden" for a player who misses only a quest the filter hides; "-" for one who misses none; the row still
# needs somebody who misses a quest the filter shows
HA, HB, HC, HD = "Ann Oak", "Ben Ash", "Cal Elm", "Dee Fir"
HQ = {201: "Westfall Stew", 202: "Harbor Letters"}
hw = World([dict(name=n_, cls="WARRIOR", addon=True, level=12, map=WESTFALL, quest_titles=HQ, quests=q_) for n_, q_ in (
    (HA, ["Westfall", (201, 12, False), "Stormwind City", (202, 12, False)]),
    (HB, ["Westfall", (201, 12, False), "Stormwind City", (202, 12, False)]),
    (HC, ["Stormwind City", (202, 12, False)]), (HD, ["Westfall", (201, 12, False)]))])
settled_party(hw, leader=HA, wait=10)
HP = hw.g(HA).PR
HP.SetQuestFilter("zone", True)
HP.ShowPartyPanel()
play(hw, HA, 8)
hn_ = {n_: says(hw, HA, hw.guid(n_)) for n_ in (HA, HC, HD)}
check(hn_[HA]["noton"] == "- 0" and hn_[HC]["noton"] == "" and hn_[HD]["noton"] == "1 hidden F M 14"
      and hn_[HC]["open"] == "1 hidden F M 14" and hn_[HA]["open"] == "",
      "hidden: Not on says 1 hidden for Dee, who misses only the hidden quest: %r" % hn_)
hl_, _, hf_ = hid_hover(hw, HA, hid_status(hw.g(HA).AllSetPartyPanel, hw.guid(HD), "noton"))
check(hl_ == ["Hidden by the quest filter", "[12] Harbor Letters | Stormwind City", "Click: quest filter."] and not hf_,
      "hidden: its hover names the quest and its zone: %r %r" % (hl_, hf_))
hq_ = HP.PartyQuests(hw.clients[HA].table_from([hw.guid(n_) for n_ in (HA, HB, HC, HD)])).quests
check(not HP.PartyNotOn(hq_[202], hw.guid(HD)) and HP.PartyNotOn(hq_[202], hw.guid(HD), True)
      and HP.PartyNotOn(hq_[201], hw.guid(HC)) and not HP.PartyNotOn(hq_[201], hw.guid(HC), True)
      and not HP.PartyNotOn(hq_[202], hw.guid(HA), True), "hidden: PR.PartyNotOn asks for shown or for hidden quests, never both")
HP.HidePartyPanel()

COLORS = """function()
    local out = {}
    for _, col in ipairs(AllSetPartyPanel.columns) do
        for _, sec in ipairs({ "turnedIn", "ready", "open", "noton" }) do
            for _, q in ipairs(col.lines[sec]) do
                if q.shown and q.quest then
                    local r, g, b = q.text:GetTextColor()
                    local want = PR.QUEST_COLOR[PR.QuestDifficulty(PR.PartyQuests({ col.guid }).quests[q.quest].level,
                                                                  PR.Get(col.guid, "game.level"))]
                    if sec == "turnedIn" then want = { 0.81, 0.81, 0.81 } end   -- light grey, #cfcfcf
                    out[#out + 1] = sec .. " " .. q.quest .. " " .. tostring(want and math.abs(want[1] - r) < 1e-6
                                    and math.abs(want[2] - g) < 1e-6 and math.abs(want[3] - b) < 1e-6)
                end
            end
        end
    end
    return table.concat(out, ",")
end"""
cols_ = fw.clients[AL].eval(COLORS)()
check(cols_ and "false" not in cols_ and "nil" not in cols_ and "turnedIn 116 true" in cols_,
      "filter: every quest line in its column's player's difficulty colour, the turned in ones light grey: %s" % cols_)
# The order of the quest sections (Holger, 13 Dec 2026): Turned in last, below Open and Not on
order_ = [b.id for b in FPF.bands.values() if b.quests]
check(order_ == ["ready", "open", "noton", "turnedIn"],
      "quest sections: Ready to turn in, Open, Not on, Turned in last: %r" % order_)
FP.PartyQuests(fguids)

# The quest filter on AllSet's own menu (Menu.lua, Holger, 22 Dec 2026, refine/own-filter-menu/brief.md, variant A; the
# game's came up empty in the game): a funnel after Quests, no reset cross; a click opens the menu, a tick shows. The menu
# is read as drawn, and clicked, line by line
FF, FMN = FPF.filter, FPF.filterMenu
fca_ = fw.clients[AL]


def click(b_):
    b_.sc.OnClick(b_, "LeftButton")


def open_menu():
    if not FMN.IsShown(FMN):
        click(FF)


def drawn(m_):
    """The lines a menu shows: (its words, its mark: all, some, none or None without a box, whether it takes a click)"""
    out_ = []
    for b_ in m_.lines.values():
        box_ = [k_ for k_ in (b_.check, b_.radio) if k_ and k_.IsShown(k_)]
        out_.append((b_.text.GetText(b_.text), box_[0].tick if box_ else None, not b_.line.off))
    return out_


def line(m_, words_):
    return next(b_ for b_ in m_.lines.values() if b_.text.GetText(b_.text) == words_)


def point(m_, words_):
    """The pointer comes onto a line and rests there"""
    b_ = line(m_, words_)
    b_.sc.OnEnter(b_)
    play(fw, AL, 0.25)
    return b_


def fly(words_):
    """What a line's fly-out shows, the pointer on the line"""
    point(FMN, words_)
    return drawn(FMN.fly) if FMN.fly.IsShown(FMN.fly) else None


def fstate():
    play(fw, AL, 1.5)
    s_ = FPF.FilterState()
    return dict(select=s_.select, lines=list(s_.lines.values()), hidden=list(s_.hidden.values()),
                count=s_.count, dungeons=s_.dungeons)


def pick(*words_):
    """A click on a line of the menu, or on a line of its fly-out"""
    open_menu()
    m_ = FMN
    for w_ in words_[:-1]:
        point(m_, w_)
        m_ = FMN.fly
    click(line(m_, words_[-1]))
    play(fw, AL, 1.5)


check(FF.GetHeight(FF) == 14 and FF.GetWidth(FF) == 14 and FF.point == "LEFT" and FF.relPoint == "RIGHT" and FF.y == 0,
      "filter: the filter's funnel right after the word Quests, 14 square, on the word's middle")
check(fg.rawget(FF, "ResetButton") is None and fg.rawget(FPF, "filterView") is None,
      "filter: Default: no view name (none at all since 23 Dec 2026), and never a reset cross (Holger, 22 Dec 2026)")
check(FF.gold == 1 and len(FF.rows) == 12, "filter: the funnel is gold while a filter is ticked (Default hides some) %r" % FF.gold)
check(not FMN.IsShown(FMN), "menu: closed until the funnel is clicked")
open_menu()
FMAIN = [("Select: Default", None, True), ("Dungeon Quests", "all", True), ("Class/Race Quests", "none", True),
         ("Profession Quests", "none", True), ("Other Quests", "all", True), ("Other Continents", "all", True),
         ("Other Zones", "all", True), ("Red for Someone", "none", True), ("Grey for All", "none", True),
         ("Hidden: 8 quests", None, True)]
check(FMN.IsShown(FMN) and drawn(FMN) == FMAIN and not FMN.fly.IsShown(FMN.fly),
      "menu: a click on the funnel draws every line with its words and tick, no fly-out yet: %r" % drawn(FMN))
check(sum(1 for t_ in FMN.rules.values() if t_.IsShown(t_)) == 4, "menu: four dividers between its groups")
check(fly("Select: Default") == [("All", "none", True), ("None", "none", True), ("Default", "all", True)],
      "menu: Select flies out to All, None and Default, Default marked: %r" % drawn(FMN.fly))
check(fly("Dungeon Quests") == [("The Deadmines", "all", True)], "menu: Dungeon Quests flies out to its one dungeon")
check(fly("Hidden: 8 quests") == [(w_, None, False) for w_ in (
          "[11] Bounty on Murlocs", "[16] Aquatic Form", "[24] Dwarven Heritage", "[26D] Oh Brother. . .",
          "[26] Seasoned Wolf Kabobs", "[28] The Unsent Letter", "[55] A Plague Upon Thee", "[58] Winterfall Activity")],
      "menu: Hidden flies out to the 8 hidden quests, greyed (a dungeon quest [26D]): %r" % drawn(FMN.fly))
check(fly("Other Quests") is None, "menu: the pointer on a line without a fly-out closes the one that was open")


# The pointer crosses another line on its way: the fly-out changes only once it rests there; into the fly-out it stays
point(FMN, "Dungeon Quests")
b_ = line(FMN, "Class/Race Quests")
b_.sc.OnEnter(b_)
play(fw, AL, 0.05, step=0.05)
b2_ = FMN.fly.lines[1]
b2_.sc.OnEnter(b2_)
play(fw, AL, 0.5)
check(FMN.open == "dungeons" and FMN.fly.IsShown(FMN.fly), "menu: a line crossed on the way to the fly-out doesn't close it")
b_ = line(FMN, "Hidden: 8 quests")
b_.sc.OnEnter(b_)
check(FMN.open == "dungeons", "menu: another line's fly-out waits a moment")
play(fw, AL, 0.25)
check(FMN.open == "hidden", "menu: and opens once the pointer rests there")

# Every way to close it: the funnel again, a press elsewhere (not one on the menu, its fly-out or the funnel), folding
# the Quests, closing the panel
click(FF)
check(not FMN.IsShown(FMN) and not FMN.fly.IsShown(FMN.fly), "menu: the funnel again closes it, its fly-out too")
open_menu()
fly("Dungeon Quests")
for over_, stays_ in ((FMN, True), (FMN.fly, True), (FF, True), (None, False)):
    fg.MOUSE_OVER = over_
    fw.fire(AL, "GLOBAL_MOUSE_DOWN", "LeftButton")
    check(bool(FMN.IsShown(FMN)) == stays_, "menu: a press %s" % ("on it, its fly-out or the funnel keeps it open" if stays_
                                                                 else "anywhere else closes it"))
open_menu()
check(not FMN.fly.IsShown(FMN.fly), "menu: opened again, no fly-out is open")
quests_ = next(b_ for b_ in FPF.bands.values() if b_.id == "quests")
click(quests_.toggle)
play(fw, AL, 2)
check(not FMN.IsShown(FMN), "menu: folding the Quests closes it")
click(quests_.toggle)
play(fw, AL, 2)
open_menu()
FP.HidePartyPanel()
FPF.sc.OnHide(FPF)
FP.ShowPartyPanel()
play(fw, AL, 3)
check(not FMN.IsShown(FMN), "menu: closing the panel (Esc too) closes it, opening the panel again leaves it closed")

# A tick: the quests it hid come back in their columns, the menu stays open, Select says Custom, the reset cross shows
pick("Class/Race Quests")
check(FMN.IsShown(FMN) and drawn(FMN)[2] == ("Class/Race Quests", "all", True), "menu: a click ticks and keeps the menu open")
fs = {c["guid"]: c for c in snap(fw, AL)}
st_ = fstate()
check(106 in fs[FM]["quests"]["open"] and st_["count"] == "Hidden: 7 quests" and "[16] Aquatic Form" not in st_["hidden"]
      and st_["select"] == "Custom" and drawn(FMN)[0][0] == "Select: Custom" and drawn(FMN)[-1][0] == "Hidden: 7 quests",
      "menu: Class/Race ticked, Aquatic Form back in Maelwyn's Open, 7 hidden, Select: Custom: %r" % st_)
# the place lines, seen from where you stand: Darkshore is on Kalimdor, Collecting Memories in Stormwind City
pick("Other Continents")
pick("Other Zones")
st_ = fstate()
check("[19] The Tower of Althalaxx" in st_["hidden"] and "[20] Collecting Memories" in st_["hidden"]
      and fparty().quests[101].hidden is None and fparty().quests[111].hidden == "continent"
      and fparty().quests[114].hidden == "zone",
      "menu: unticked Other Continents hides Darkshore's quest (Kalimdor), Other Zones Stormwind's; Westfall's stay: %r"
      % st_["hidden"])
# a dungeon and the zone of its entrance are one place, both ways
pick("Red for Someone")
check(fparty().quests[104].hidden is None, "place: from Westfall the Deadmines' quest is your zone's")
fg.ROSTER[1].map = DEADMINES
check(fparty().quests[101].hidden is None and fparty().quests[104].hidden is None
      and FP.Get(FA, "game.mapID") == WESTFALL and FP.Get(FA, "game.continent") == 1415,
      "place: in the Deadmines your zone is Westfall, your continent the Eastern Kingdoms: Westfall's quests stay")
fg.ROSTER[1].map = WESTFALL
# a dungeon quest reads [26D] in its column
LINE104 = """function()
    for _, col in ipairs(AllSetPartyPanel.columns) do
        for _, q in ipairs(col.lines.open or {}) do
            if q.shown and q.quest == 104 then return q.text:GetText() end
        end
    end
end"""
check(fca_.eval(LINE104)() == "[26D] Oh Brother. . .", "party panel: a dungeon quest reads [26D] in its column: %r"
      % fca_.eval(LINE104)())
pick("Red for Someone")
# the ticks are the same after a /reload
FMN.Hide(FMN)
ticks_ = [FP.QuestFilterOn(i_) for i_ in ("classrace", "profession", "red", "grey", "continent", "zone")]
fca_.execute("PR.LoadSettings()")
check(ticks_ == [False, True, True, True, True, True]
      and [FP.QuestFilterOn(i_) for i_ in ("classrace", "profession", "red", "grey", "continent", "zone")] == ticks_,
      "filter: the ticks saved, the same after a reload: %r" % ticks_)
# Select's Default: back to Default, nothing saved
pick("Select: Custom", "Default")
check(FP.SettingSource("questFilters") == "default" and fstate()["count"] == "Hidden: 8 quests"
      and drawn(FMN.fly)[2] == ("Default", "all", True),
      "select: Default goes back: nothing saved, 8 hidden, its dot on Default")

# Dungeons: a dungeon is listed while somebody has a quest of it. Aldric takes a Shadowfang Keep quest (1013, on the
# dungeon list, under no dungeon header)
fg.QUEST_TITLES[1013] = "The Book of Ur"
fg.QUESTS = fca_.table_from(list(fg.QUESTS.values()) + [fca_.table_from({"id": 1013, "level": 22, "ready": False})])
fw.fire(AL, "QUEST_ACCEPTED", 1013)
play(fw, AL, 3)
open_menu()
m_ = fly("Dungeon Quests")
check([l_[0] for l_ in m_] == ["The Deadmines", "Shadowfang Keep"]
      and fparty().quests[1013].dungeon == "d:shadowfang" and fparty().quests[1013].dungeonName == "Shadowfang Keep"
      and fparty().quests[104].dungeon == "d:deadmines" and fparty().quests[104].dungeonName == "The Deadmines",
      "dungeons: the list's quest names its dungeon, the header names the Deadmines; both listed in level order: %r"
      % m_)
# Select None: every line unticked, every quest hidden, no view name
pick("Select: Default", "None")
st_ = fstate()
check(st_["select"] == "None" and len(fparty().hidden) == len([1 for c_ in fparty().quests.values() if c_.listed])
      and all(l_.endswith("=false") for l_ in st_["lines"]),
      "select: None unticks every line and hides every quest: %r" % st_)
# tick The Deadmines: Only The Deadmines; its quest red for Maelwyn stays hidden until Red for Someone is ticked
pick("Dungeon Quests", "The Deadmines")
st_ = fstate()
dq_ = drawn(FMN)[1]
check(fparty().quests[104].hidden == "red" and st_["dungeons"] == "some" and dq_[1] == "some",
      "dungeons: The Deadmines ticked after None: Oh Brother still hidden (red), Dungeon Quests "
      "a dash while only some are: %r" % (dq_,))
pick("Red for Someone")
fs = {c["guid"]: c for c in snap(fw, AL)}
check(fs[FA]["quests"]["open"] == [104] and fparty().quests[1013].hidden == "d:shadowfang",
      "dungeons: with Red for Someone ticked only the Deadmines' quest shows: %r" % fs[FA]["quests"])
# Dungeon Quests with only some ticked ticks them all
pick("Dungeon Quests")
st_ = fstate()
dq_ = drawn(FMN)[1]
check(dq_[1] == "all", "dungeons: Dungeon Quests ticks every dungeon: %r" % (dq_,))
pick("Dungeon Quests")
check(fstate()["dungeons"] == "none" and FP.QuestFilterOn("d:stockade"),
      "dungeons: Dungeon Quests again unticks them all, the list's dungeons nobody has a quest of too")
# the dungeon ticks kept after a reload
pick("Dungeon Quests", "Shadowfang Keep")
fca_.execute("PR.LoadSettings()")
check(not FP.QuestFilterOn("d:shadowfang") and FP.QuestFilterOn("d:deadmines"),
      "dungeons: a dungeon's tick is saved")
# Select All: nothing hidden, the Hidden line says so, greyed
pick("Select: Custom", "All")
st_ = fstate()
hl_ = drawn(FMN)[-1]
check(st_["select"] == "All" and len(fparty().hidden) == 0 and hl_ == ("No quests hidden", None, False) and fly("No quests hidden") is None,
      "select: All ticks every line: No quests hidden, greyed: %r" % (hl_,))
pick("Select: All", "Default")
check(FP.SettingSource("questFilters") == "default", "select: Default: nothing saved")
FMN.Hide(FMN)
# the dungeon line goes when nobody has its quest any more
fg.QUESTS = fca_.table_from([q_ for q_ in fg.QUESTS.values() if q_.id != 1013])
fw.fire(AL, "QUEST_REMOVED", 1013)
play(fw, AL, 3)
check([l_.id for l_ in fparty().dungeons.values()] == ["d:deadmines"],
      "dungeons: Shadowfang Keep's line goes once nobody has its quest: %r" % [l_.id for l_ in fparty().dungeons.values()])

# Nobody has a dungeon quest: Dungeon Quests has no fly-out and keeps the tick it was given (until 22 Dec 2026 it read
# ticked then, even after None)
quests_was_ = fg.QUESTS
fg.QUESTS = fca_.table_from([q_ for q_ in fg.QUESTS.values() if q_.id != 104])
fw.fire(AL, "QUEST_REMOVED", 104)
play(fw, AL, 3)
open_menu()
check(len(fparty().dungeons) == 0 and fly("Dungeon Quests") is None and drawn(FMN)[1] == ("Dungeon Quests", "all", True),
      "dungeons: no dungeon quest in the party: no fly-out: %r" % (drawn(FMN)[1],))
pick("Select: Default", "None")
check(drawn(FMN)[1][1] == "none", "dungeons: and after None the line is unticked")
pick("Dungeon Quests")
check(drawn(FMN)[1][1] == "all" and not FP.QuestFilterOn("d:deadmines"), "dungeons: a click on it ticks every dungeon to come")
pick("Select: Custom", "Default")
FMN.Hide(FMN)
fg.QUESTS = quests_was_
fw.fire(AL, "QUEST_ACCEPTED", 104)
play(fw, AL, 3)

# Unit: a dungeon the list doesn't know by map: by its name when the list's dungeon of that name is in the party, else
# its map's own line; a dungeon map with no name here: Other Dungeon Quests
fca_.execute("PR.DUNGEON_BY_MAP[291] = nil")
check(fparty().quests[104].dungeon == "d:m291" and fparty().quests[104].dungeonName == "The Deadmines"
      and [l_.name for l_ in fparty().dungeons.values()] == ["The Deadmines"],
      "dungeons: a dungeon header the list doesn't know: its map's line, by the game's name")
fca_.execute("PR.DUNGEON_BY_MAP[291] = PR.DUNGEON_BY_KEY.deadmines")

# Saved before: today's full table of six means the same (Class/Race, Profession, Red and Grey hide)
fca_.execute('PR.SetSetting("questFilters", { classrace = true, profession = true, red = true, grey = true, '
             'continent = false, zone = false })')
check(FP.QuestFilterSelect(fparty()) == "Default" and sorted(fparty().hidden.values()) == [104, 105, 106, 107, 108, 109, 110, 113],
      "saved: a filter saved before the game's menu reads Default and hides the same 8 quests")
fca_.execute('PR.SetSetting("questFilters", nil)')
FPF.Refresh(); play(fw, AL, 1.5)

# Done long ago follows a new quest list within the watch's 2 s: Aldric takes The Forgotten Heirloom (115), which
# Brakka finished long ago; Brakka's AllSet hears the list and his done row comes to the panel, so 115 is no Not on
fca = fw.clients[AL]
fg.QUESTS = fca.table_from(list(fg.QUESTS.values()) + [fca.table_from({"id": 115, "level": 21, "ready": False})])
fw.fire(AL, "QUEST_ACCEPTED", 115)
gbr0_ = fw.g(BR)


def brakka_has_115():
    r_ = gbr0_.PR.Row(FA, "questList")
    return r_ is not None and any(q_.id == 115 for q_ in r_.open.values())


for _ in range(40):
    play(fw, AL, 0.25)
    if brakka_has_115():
        break
check(brakka_has_115(), "done: Brakka's AllSet, watched for its done row, asked for Aldric's new quest list and holds it")
t0_ = fw.now
for _ in range(40):
    play(fw, AL, 0.25)
    d_ = FP.Row(FB, "questsDone")
    if d_ and d_.ids[115]:
        break
check(FP.Row(FB, "questsDone").ids[115] and fw.now - t0_ <= 3.01,
      "done: Brakka's done row names 115 on the leader's client %.1f s after the list reached him (his read 1 s, the "
      "watch's 2 s)" % (fw.now - t0_))
check(not FP.PartyNotOn(fparty().quests[115], FB), "done: 115 is no Not on for Brakka")

# Vertical alignment (Holger, 10 Dec 2026: "make sure that vertical alignment for all elements is good this time"): in
# every quest band the key and the first line of every cell share one top and one line height, the lines sit in the
# middle of the band
ALIGN = """function()
    local f = AllSetPartyPanel
    local bad = {}
    local function Top(o) return o.y end
    for _, b in ipairs(f.bands) do
        if b.quests and b.height > 0 then
            -- the line's top in its band: its place in the body less the band's top
            local bandTop, foot = -b.frame.y, nil
            for _, col in ipairs(f.columns) do
                local lines = col.lines[b.id]
                local first = lines[1]
                local st = col.status[b.id]
                -- "None" / "Checking..." on the quest lines' baseline: the same 1 below the line's top (15 Dec 2026)
                if st and st.shown and st.y ~= -(f.grid.pad + 1) then bad[#bad + 1] = b.id .. " word baseline" end
                if first then
                    if math.abs((first.drawY - bandTop) - (-b.label.y)) > 0.01 then bad[#bad + 1] = b.id .. " top" end
                    if math.abs(first.h - math.ceil(b.label:GetStringHeight())) > 0.01 then bad[#bad + 1] = b.id .. " height" end
                    local last = lines[#lines]
                    local bottom = (last.drawY - bandTop) + last.h
                    if not foot or bottom > foot then foot = bottom end
                end
            end
            -- the tallest cell's lines in the middle of the band: as much space above the first as below the last
            if foot and math.abs(-b.label.y - (b.height - foot)) > 1 then
                bad[#bad + 1] = b.id .. " middle " .. (-b.label.y) .. "/" .. (b.height - foot)
            end
        end
    end
    return table.concat(bad, ", ")
end"""
check(fw.clients[AL].eval(ALIGN)() == "", "alignment: quest keys and first lines on one top and line height, the lines "
      "in the middle of their band: %s" % fw.clients[AL].eval(ALIGN)())

# More than 10 hidden: the 10 lowest, then "And N more"; the count is the whole number. Brakka takes 14 quests of
# Burning Steppes, red for everyone else
fcb = fw.clients[BR]
gbr_ = fw.g(BR)
gbr_.QUESTS = fcb.table_from(list(gbr_.QUESTS.values()) + [fcb.table_from({"header": "Burning Steppes"})]
                             + [fcb.table_from({"id": 990000 + k, "level": 50 + k % 8, "ready": False}) for k in range(14)])
fw.fire(BR, "QUEST_ACCEPTED", 990000)
play(fw, AL, 6)
open_menu()
st_ = fstate()
hl_ = [l_[0] for l_ in fly("Hidden: 22 quests")]
check(st_["count"] == "Hidden: 22 quests" and len(st_["hidden"]) == 11 and st_["hidden"][-1] == "And 12 more"
      and st_["hidden"][0].startswith("[11] ") and hl_ == st_["hidden"]
      and len(hl_) == 11, "menu: 22 hidden, the 10 lowest listed, then And 12 more: %r" % st_)
FMN.Hide(FMN)

# An AllSet from before the filter (the quest list on key z, no done row) in the party: its quests are Unknown, nothing
# errors
ow = World(filter_party())
ow.clients[TO].execute("""
    for k = #PR.ITEMS, 1, -1 do
        local it = PR.ITEMS[k]
        if it.name == "questList" then it.key = "z" elseif it.name == "questsDone" then table.remove(PR.ITEMS, k) end
    end
    PR.IndexItems()""")
settled_party(ow, AL, 10)
ow.g(AL).PR.ShowPartyPanel()
play(ow, AL, 8)
os_ = {c["guid"]: c for c in snap(ow, AL)}
check(os_[ow.guid(TO)]["words"]["ready"].startswith("Unknown") and os_[ow.guid(MA)]["quests"]["open"]
      and not ow.g(AL).PR.Row(ow.guid(TO), "questList"),
      "older AllSet: Tobin's quests (key z) say Unknown, the others' show: %r" % os_[ow.guid(TO)]["words"])

# ---------------------------------------------------------------------------------------------------------------------
# One width per party size (Holger, 23 Dec 2026, refine/remove-focus-mode/brief.md): 284, 284, 284, 219, 175 for 1 to 5
# players; a player who is offline or has no AllSet narrow (115), with a skeleton; a header takes no click; a column
# glides to its new width when its player goes offline, installs AllSet or the party's size changes
# ---------------------------------------------------------------------------------------------------------------------
zp_ = quest_world()
zp_[3].update(addon=True)                      # Dax has a client, asleep until he "installs" AllSet
zw = World(zp_)
zw.suspend(DAX)
log_in(zw)
zg = zw.g(LEAD)
zg.SlashCmdList.ALLSET("")
zw.run(90)                                     # (never quiet: his messages wait for him)
ZP, ZF = zg.PR, zg.AllSetPartyPanel
ZA, ZB, ZC, ZD, ZE = (zw.guid(n) for n in (LEAD, BORIN, CIRA, DAX, ELI))
ZP.ShowPartyPanel(); play(zw, LEAD, 4)
SKELETON = """function(guid)
    local f = AllSetPartyPanel
    for _, col in ipairs(f.columns) do
        if col.guid == guid then
            local cells, slots, mouse = 0, 0, 0
            local function Cell(c)
                if c.skel and c.skel:IsVisible() then cells = cells + 1 end
                if c:IsShown() and c:IsMouseEnabled() then mouse = mouse + 1 end
            end
            for _, c in ipairs(col.fixedCells) do Cell(c) end
            for _, c in ipairs(col.equip) do Cell(c) end
            for _, c in pairs(col.doll.slots) do
                if c.dashes[1]:IsShown() then slots = slots + 1 end
                if c:IsShown() and c:IsMouseEnabled() then mouse = mouse + 1 end
            end
            local lamps = {}
            for cat, list in pairs(col.outlines) do
                lamps[cat] = 0
                for _, s in ipairs(list) do if s:IsShown() then lamps[cat] = lamps[cat] + 1 end end
            end
            return { cells = cells, slots = slots, mouse = mouse, others = col.otherSkel:IsShown(),
                     quests = col.questSkel:IsShown(), questsH = col.questSkel:GetHeight(), lamps = lamps,
                     crest = col.doll.crest:IsShown(), figure = col.doll.figure:IsShown() }
        end
    end
end"""


def skeleton(guid):
    d_ = dict(zw.clients[LEAD].eval(SKELETON)(guid).items())
    d_["lamps"] = dict(d_["lamps"].items())
    return d_


def zcol(guid):
    return next((c for c in ZF.columns.values() if c.guid == guid), None)


def zwidths():
    return {c.guid: c.geo.w for c in ZF.columns.values() if c.guid and c.geo}


def glide(guids, seconds=1):
    """Every frame's headers of these players' columns, while the columns glide"""
    out = []
    for _ in range(int(seconds * 60)):
        play(zw, LEAD, 1 / 60, step=1 / 60)
        for g_ in guids:
            c_ = zcol(g_)
            out.append((g_, c_.drawBox, c_.box, c_.hd.oneLine, c_.hd.phrase.shown and c_.hd.phrase.GetWidth(c_.hd.phrase) or 0))
    play(zw, LEAD, 2)
    return out


check(ZP.State(ZD) == "missing" and zwidths() == {ZA: 175, ZB: 175, ZC: 175, ZD: 115, ZE: 115} and not ZF.portraitShown,
      "widths: a party of five, 175 each, Dax without AllSet and Eli offline 115, no portrait %r" % zwidths())
check(zcol(ZA).hd.pip.shown and not zcol(ZB).hd.pip.shown, "widths: your gold pip before your name in a party")
# a header takes no click: nothing changes, nothing is saved, nothing lights
before_ = (zwidths(), len(saved_keys_ := sorted(dict(zg.AllSetDB.window.items()))))
for g_ in (ZA, ZB, ZD, ZE):
    hv = zcol(g_).hd.hover
    hv.sc.OnEnter(hv)
    if hv.sc.OnMouseDown:
        hv.sc.OnMouseDown(hv, "LeftButton")
    hv.sc.OnMouseUp(hv, "LeftButton")
    hv.sc.OnLeave(hv)
zg.HIDE_TIPS(); play(zw, LEAD, 2)
check((zwidths(), len(dict(zg.AllSetDB.window.items()))) == before_ and all(zcol(g_).hd.hover.click is None for g_ in zwidths()),
      "widths: a click on a header changes nothing and saves nothing %r" % (saved_keys_,))
# the skeleton of no AllSet is the offline one's: a dotted outline in every cell's place, Others' and the quests', 19
# dashed slots, the class medallion greyed, no 3D figure, nothing that takes the mouse
sd_, se_ = skeleton(ZD), skeleton(ZE)
check(sd_ == se_ and sd_["cells"] == 13 and sd_["slots"] == 19 and sd_["others"] and sd_["quests"] and sd_["mouse"] == 0
      and sd_["crest"] and not sd_["figure"] and sd_["lamps"] == {},
      "skeleton: no AllSet draws the offline column's: %r / %r" % (sd_, se_))
hd_ = zcol(ZD).hd.Drawn()
check(hd_.name == DAX and hd_.level == "18" and hd_.zone == "Westfall" and hd_.state == "No AllSet" and hd_.invite
      and hd_.xp is None,
      "skeleton: the header of no AllSet keeps name, level, zone and the whisper invite's click, no experience bar")
# folded: seven, five and two dotted outlines on the categories' lines, the quests' one outline a lamp high
ZP.SetSetting("partyFolded", zw.clients[LEAD].eval("{ basics = true, consumables = true, quests = true, equipment = true }"))
ZF.Refresh(); play(zw, LEAD, 2)
for g_, n_ in ((ZD, "no AllSet"), (ZE, "offline")):
    sk_ = skeleton(g_)
    check(sk_["lamps"] == {"basics": 7, "consumables": 5, "equipment": 2} and sk_["quests"] and sk_["questsH"] == 16
          and sk_["mouse"] == 0, "skeleton: %s, folded: 7, 5, 1 and 2 dotted outlines %r" % (n_, sk_))
    b_ = [(round(s_.dx), round(s_.w), s_.h) for s_ in zcol(g_).outlines.basics.values()]
    check(b_[0][0] == 0 and b_[-1][0] + b_[-1][1] == 100 and all(h_ == 16 for _, _, h_ in b_)
          and all(y_[0] - (x_[0] + x_[1]) == 3 for x_, y_ in zip(b_, b_[1:])),
          "skeleton: %s, folded: the outlines share the column's 100 units, 3 apart, 16 high %r" % (n_, b_))
check(skeleton(ZB)["lamps"] == {} and not skeleton(ZB)["quests"], "skeleton: a player with AllSet has none")
ZP.SetSetting("partyFolded", None); ZF.Refresh(); play(zw, LEAD, 2)
check(skeleton(ZD)["lamps"] == {"basics": 0, "consumables": 0, "equipment": 0} and skeleton(ZD)["cells"] == 13
      and skeleton(ZD)["questsH"] > 16, "skeleton: open again: the cells' outlines back, the folded ones hidden")
# checked again (/allset, somebody joins): the header says "Checking...", the column stays narrow with its skeleton, so
# nothing jumps for the seconds the check takes
zg.SlashCmdList.ALLSET("")
sizes_, states_ = set(), set()
for _ in range(60):
    play(zw, LEAD, 0.1, step=0.1)
    sizes_.add((zcol(ZD).geo.w, zcol(ZD).drawBox, zcol(ZA).drawX, zcol(ZE).drawX, skeleton(ZD)["cells"]))
    states_.add(ZP.State(ZD))
check(states_ == {"checking", "missing"} and len(sizes_) == 1 and zwidths()[ZD] == 115,
      "widths: checked again, a player without AllSet stays narrow and no column moves %r %r" % (states_, sizes_))
# Dax installs AllSet: his column glides from 100 to 160, his skeleton gives way to his rows
zw.resume(DAX)
zw.fire(DAX, "PLAYER_ENTERING_WORLD", True, False)
heads_ = glide((ZD,), 6)
boxes_ = [h[1] for h in heads_]
check(ZP.State(ZD) == "installed" and zwidths()[ZD] == 175 and zcol(ZD).drawBox == 160,
      "widths: Dax installs AllSet: his column as wide as the others %r" % zwidths())
check(len(set(boxes_)) > 3 and all(b >= a - 1e-9 for a, b in zip(boxes_, boxes_[1:])) and boxes_[0] == 100,
      "widths: his column's box glides from 100 to 160, never back %r" % sorted(set(boxes_))[::4])
sd_ = skeleton(ZD)
check(sd_["cells"] == 0 and not sd_["others"] and not sd_["quests"] and zcol(ZD).bags.shown and sd_["mouse"] > 0,
      "widths: his rows in place of the skeleton %r" % sd_)
# Borin goes offline: his column narrows to the skeleton, the others keep the party size's width
zw.members[1]["online"] = False; roster_update(zw)
heads_ += glide((ZB,), 2)
check(zwidths() == {ZA: 175, ZB: 115, ZC: 175, ZD: 175, ZE: 115} and skeleton(ZB)["cells"] == 13,
      "widths: Borin goes offline: his column 115 with its skeleton, the others keep 175 %r" % zwidths())
# Fix C (Holger, 22 Dec 2026): the header is laid out for the final width, clipped to the box as drawn and centred on it,
# so no text jumps and none sticks out (movements_party.py, every frame); at rest the header is where it always was
# one line each while it moves (no width of its own: no dots), the final wrap once landed
check(any(h[3] for h in heads_) and all(h[3] for h in heads_ if h[1] != h[2])
      and not any(zcol(g_).hd.oneLine for g_ in (ZB, ZD)),
      "header: one line a text while its column glides, the final wrap once it landed")
check(all(h[4] == 0 for h in heads_ if h[3]) and zcol(ZD).hd.phrase.GetWidth(zcol(ZD).hd.phrase) > 0,
      "header: while a column glides its lines have no width of their own (no dots), once landed they have")
check(all(zcol(g_).hd.frame.x == 0 and zcol(g_).hdClip.GetWidth(zcol(g_).hdClip) == zcol(g_).box for g_ in (ZB, ZD)),
      "header: at rest the header fills its clip frame, not shifted")
zw.members[1]["online"] = True; roster_update(zw); play(zw, LEAD, 6)
check(zwidths()[ZB] == 175, "widths: he comes back online: 175 again %r" % zwidths())
# players leave: the others take their new party size's width, the paper doll's slots with them
for left_n, want_ in ((4, 219), (3, 284), (2, 284)):
    zw.members.pop(); roster_update(zw); play(zw, LEAD, 4)
    check(set(zwidths().values()) == {want_} and len(zwidths()) == left_n
          and zcol(ZA).drawSlot == {219: 28, 284: 37}[want_],
          "widths: %d players: every column %d %r" % (left_n, want_, zwidths()))

# Alone: one column 284 wide, slots 37, your portrait in the window's corner, no pip
sw_ = settled_party(World([dict(party()[0])]))
sg_ = sw_.g(LEAD)
sg_.PR.ShowPartyPanel(); play(sw_, LEAD, 3)
scol_ = next(c for c in sg_.AllSetPartyPanel.columns.values() if c.guid)
check(scol_.geo.w == 284 and scol_.geo.slot == 37 and sg_.AllSetPartyPanel.portraitShown
      and not scol_.hd.pip.shown and scol_.hd.hover.click is None,
      "alone: one column 284 wide, slots 37, your portrait in the corner, no pip, no click on the header")
