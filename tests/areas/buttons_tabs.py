"""The minimap button, the character sheet button and AllSet's side tab

Run alone: python tests/run_tests.py buttons_tabs   (the harness: tests/harness.py)
"""
from harness import *  # noqa: F401,F403

# 42. The minimap button: shows AllSet is loaded, a click opens your own panel, drag moves it, /allset minimap off hides it
p37b = party()[:3]
p37b[0]["character_button"] = True      # the character sheet button is off by default
w37 = World(p37b)
g37 = w37.g(LEAD)
mb = g37.PR.MinimapButton()
check(mb is not None and mb.IsShown(mb) and w37.clients[LEAD].eval("PR.MinimapButton().parent == Minimap"), "minimap: the button is on the minimap after login")
check(saved(g37, "minimapAngle") is None and saved(g37, "minimapHidden") is None, "minimap: nothing saved until the button is moved or hidden")
mb.sc.OnEnter(mb)
# The minimap button's hover is the add-on menu's (Holger, 12 Dec 2026): AllSet and the version, the two clicks
tl = list(g37.SHOWN_TIP().lines.values())
check(len(tl) == 4 and tl[2].startswith("Left-click") and tl[3].startswith("Right-click")
      and not any("Score" in l or "Click" in l.replace("-click", "") or "drag" in l.lower() for l in tl),
      "minimap: tooltip: the one hover, no readiness lines, no drag line: %r" % tl)
mb.sc.OnLeave(mb)
g37.AllSet_OnAddonCompartmentEnter(None, None)
am = [g37.SHOWN_TIP().doubles[i] for i in sorted(g37.SHOWN_TIP().doubles)]
check([(d[1], d[2]) for d in am] == [("AllSet", g37.PR.VERSION), ("Left-click", "Details"),
                                      ("Right-click", "Dungeons")],
      "minimap: the add-on menu's tooltip: AllSet and the version, the two clicks: %r" % (am,))
check((am[1][3], am[1][4], am[1][5]) == (0.25, 0.75, 0.94) and not any("check" in l.lower() for l in g37.SHOWN_TIP().lines.values()),
      "minimap: the add-on menu's click keys in light blue, no check the group line")
# The minimap button's clicks (Holger, 22 Dec 2026): left the Party tab, right the Dungeons tab; it no longer opens
# your details panel and checks nothing
sent37 = len(w37.sent)
mb.sc.OnClick(mb, "LeftButton")
w37.deliver(); w37.run(4)
check(g37.AllSetPartyPanel.IsShown(g37.AllSetPartyPanel) and not g37.PR.detailsPanel.IsShown(g37.PR.detailsPanel)
      and len(w37.sent) == sent37 and w37.last(LEAD) is None, "minimap: left-click opens the party panel and checks nothing")
mb.sc.OnClick(mb, "LeftButton")
check(not g37.AllSetPartyPanel.IsShown(g37.AllSetPartyPanel), "minimap: left-click again closes it")
mb.sc.OnClick(mb, "RightButton")
check(g37.PR.WindowTab() == "dungeons", "minimap: right-click opens the dungeons tab")
mb.sc.OnClick(mb, "RightButton")
check(g37.PR.WindowTab() is None, "minimap: right-click again closes it")
# The add-on menu's clicks are the button's
g37.AllSet_OnAddonCompartmentClick("AllSet", "LeftButton")
w37.run(4)
check(g37.AllSetPartyPanel.IsShown(g37.AllSetPartyPanel), "add-on menu: left-click opens the party panel")
g37.AllSet_OnAddonCompartmentClick("AllSet", "LeftButton")
check(not g37.AllSetPartyPanel.IsShown(g37.AllSetPartyPanel), "add-on menu: left-click again closes it")
check(len(w37.sent) == sent37 and w37.last(LEAD) is None, "add-on menu: a click no longer checks the group")
g37.AllSet_OnAddonCompartmentClick("AllSet", "RightButton")
w37.run(4)
check(g37.PR.WindowTab() == "dungeons", "add-on menu: right-click opens the dungeons tab")
g37.AllSet_OnAddonCompartmentClick("AllSet", "RightButton")
check(g37.PR.WindowTab() is None, "add-on menu: right-click again closes it")
# Drag: the cursor straight above the minimap's centre (1000, 700) puts the button at the top
mb.sc.OnDragStart(mb)
g37.CURSOR_X, g37.CURSOR_Y = 1000, 900
mb.sc.OnUpdate(mb, 0.02)
mb.sc.OnDragStop(mb)
check(saved(g37, "minimapAngle") == 90 and mb.sc.OnUpdate is None, "minimap: dragging saves the angle (%r)" % saved(g37, "minimapAngle"))
off = lambda a, shape=None: tuple(round(v, 1) for v in g37.PR.MinimapButtonOffset(a, 140, 140, shape))
check(off(90) == (0, 80) and off(180) == (-80, 0) and off(45) == (56.6, 56.6),
      "minimap: on the edge of a round minimap: %r %r %r" % (off(90), off(180), off(45)))
check(off(45, "SQUARE") == (75, 75) and off(90, "SQUARE") == (0, 75), "minimap: along the edge of a square minimap")
g37.PR.SetMinimapButton(False)
check(not mb.IsShown(mb) and saved(g37, "minimapHidden"), "minimap hidden (by the config UI to come): hidden and saved")
w37.fire(LEAD, "PLAYER_LOGIN")
check(not mb.IsShown(mb), "minimap hidden: stays hidden after a reload")
g37.PR.SetMinimapButton(True)
check(mb.IsShown(mb) and saved(g37, "minimapHidden") is None and saved(g37, "minimapAngle") == 90,
      "minimap shown: again where it was")

# 42b. The character sheet: an AllSet button at the bottom left of the paper doll (across from Pawn's at the bottom
# right); a click opens your own details panel next to the character window, and checks nothing
wdf = World([dict(name=SOLO, cls="MAGE", addon=True, level=20)])
check(wdf.g(SOLO).PR.CharacterButton() is None and wdf.g(SOLO).AllSetCharacterButton is None
      and True,
      "character sheet: no AllSet button by default (the side tab opens the panel), no error")
wdf.g(SOLO).PR.SetSetting("characterButton", True)
wdf.g(SOLO).PR.UpdateCharacterButton()
check(wdf.g(SOLO).PR.CharacterButton() is not None, "character sheet: the button is made when characterButton is saved as true")
cb = g37.PR.CharacterButton()
check(cb is not None and w37.clients[LEAD].eval("AllSetCharacterButton.parent == PaperDollItemsFrame"),
      "character sheet: the button is on the frame of the item slots, above Forever's character model, after login")
check(cb.point == "TOPLEFT" and w37.clients[LEAD].eval("AllSetCharacterButton.rel == CharacterWristSlot")
      and cb.relPoint == "BOTTOMLEFT" and cb.x == -6 and cb.y == -18 and cb.h == 24,
      "character sheet: bottom left, below the left slot column, where Pawn's goes on the left, as tall as Pawn's")
wpd = World([dict(name=SOLO, cls="MAGE", addon=True, level=20, character_button=True, no_items_frame=True)])
check(wpd.clients[SOLO].eval("AllSetCharacterButton.parent == PaperDollFrame"),
      "character sheet: on the paper doll itself when the game has no frame for the item slots")
check(cb.icon.tex == "Interface\\AddOns\\AllSet\\Media\\AllSet" and cb.label.text == "AllSet" and cb.w >= 48,
      "character sheet: AllSet's icon and its name, wide enough for both")
cb.sc.OnEnter(cb)
check(list(g37.SHOWN_TIP().lines.values()) == ["AllSet", " ", "Click  Your details panel"],
      "character sheet: tooltip: %r" % list(g37.SHOWN_TIP().lines.values()))
g37.PR.HideDetailsPanel()
g37.PR.SetSetting("detailsPos", None)
sent37 = len(w37.sent)
g37.NOW = w37.now
cb.sc.OnClick(cb, "LeftButton")
w37.deliver(); w37.run(4)
dp37 = g37.AllSetDetailsPanel
check(w37.details(LEAD)["name"] == LEAD and len(w37.sent) == sent37,
      "character sheet: a click opens your own details panel only and checks nothing")
check(dp37.point == "TOPLEFT" and w37.clients[LEAD].eval("AllSetDetailsPanel.rel == CharacterFrame.ModeTabs")
      and dp37.relPoint == "TOPRIGHT", "character sheet: the details panel opens right of the character window's side tabs")
w37.clients[LEAD].execute("CB_BEFORE = PR.CharacterButton()")
w37.fire(LEAD, "PLAYER_LOGIN")
check(w37.clients[LEAD].eval("PR.CharacterButton() == CB_BEFORE"), "character sheet: one button, not a new one per login")
wcs = World([dict(name=SOLO, cls="MAGE", addon=True, level=20, character_button=True, no_character_sheet=True)])
check(wcs.g(SOLO).PR.CharacterButton() is None and wcs.g(SOLO).AllSetCharacterButton is None,
      "character sheet: a client without it gets no button and no error")
wnt = World([dict(name=SOLO, cls="MAGE", addon=True, level=20, character_button=True, side_tabs=0)])
bnt = wnt.g(SOLO).PR.CharacterButton()
bnt.sc.OnClick(bnt, "LeftButton")
check(wnt.clients[SOLO].eval("AllSetDetailsPanel.rel == CharacterFrame"),
      "character sheet: without side tabs, the details panel opens right of the character window")

# 42c. AllSet's side tab on the character window, below Forever's side tabs (it showed there in 0.78-alpha; 0.79-alpha
# removed it on a self-test that looked for Buttons and found none of Forever's tabs, which are plain Frames; back on
# Holger's word, 4 Dec 2026: "BRING IT BACK"). A click opens your own details panel and lights the tab
_toc = open(os.path.join(ADDON_DIR, "AllSet.toc")).read().split("\n")
check("CharacterTab.lua" in _toc and _toc.index("CharacterTab.lua") > _toc.index("CharacterButton.lua"),
      "character tab: CharacterTab.lua is loaded, after CharacterButton.lua")
c37 = w37.clients[LEAD]
check(len(list(g37.PR.CharacterSideTabs(g37.CharacterFrame).values())) == 6
      and c37.eval("PR.CharacterSideTabs(CharacterFrame)[1] == CharacterFrame.ModeTabs.Tabs[1]")
      and c37.eval("PR.CharacterSideTabs(CharacterFrame)[6] == CharacterFrame.ModeTabs.Tabs[6]"),
      "character tab: Forever's six side tabs (Frames that take clicks, not Buttons) found, top to bottom")
check(g37.PR.CharacterTab() is None and g37.AllSetCharacterTab is None, "character tab: made only when the window first opens")
c37.execute("CharacterFrame.sc.OnShow(CharacterFrame)")
ct = g37.PR.CharacterTab()
check(ct is not None and c37.eval("AllSetCharacterTab.parent == CharacterFrame") and ct.w == 44 and ct.h == 50
      and ct.level > c37.eval("CharacterFrame:GetFrameLevel()"),
      "character tab: as big as Forever's side tabs (44 x 50, not 32 px; Holger, 4 Dec 2026), on the character window "
      "(not in the tabs' clipping column), above it")
check(ct.point == "TOPLEFT" and c37.eval("AllSetCharacterTab.rel == CharacterFrame.ModeTabs.Tabs[6]")
      and ct.relPoint == "BOTTOMLEFT" and ct.x == 0 and ct.y == -2,
      "character tab: below the last side tab, 2 px apart like them")
check(ct.bg.atlasName == "common-sidetab" and ct.selected.atlasName == "common-sidetab-selected"
      and ct.hover.atlasName == "common-sidetab-hover" and ct.hover.layer == "HIGHLIGHT"
      and ct.mask.atlasName == "common-sidetab-mask" and c37.eval("AllSetCharacterTab.icon.mask == AllSetCharacterTab.mask")
      and c37.eval("rawget(AllSetCharacterTab, 'highlight') == nil and rawget(AllSetCharacterTab, 'checkedTex') == nil"),
      "character tab: Forever's side tab art (background, selected, hover), AllSet's icon cut by its mask")
check(ct.icon.tex == "Interface\\AddOns\\AllSet\\Media\\AllSet" and ct.icon.w == 50 and ct.icon.h == 50
      and ct.icon.point == "CENTER" and ct.icon.x == -3 and ct.icon.y == 0 and abs(ct.icon.tcL - 0.03125) < 1e-9
      and abs(ct.icon.tcB - 0.96875) < 1e-9,
      "character tab: the icon inset like Forever's: 50 px, its edge trimmed, 3 px left of the centre")
ct.sc.OnMouseDown(ct, "LeftButton")
_pressed = (ct.icon.x, ct.icon.y)
ct.sc.OnMouseUp(ct, "LeftButton")
check(_pressed == (-2, -1) and (ct.icon.x, ct.icon.y) == (-3, 0), "character tab: the icon moves 1 px while pressed, like theirs")
check(len(list(g37.PR.CharacterSideTabs(g37.CharacterFrame).values())) == 6, "character tab: its own tab isn't taken for a side tab")
ct.sc.OnEnter(ct)
check(list(g37.SHOWN_TIP().lines.values()) == ["AllSet"], "character tab: tooltip")
_ln = g37.PR.TooltipLines(g37.SHOWN_TIP())[1]
check(_ln and _ln.lc and abs(_ln.lc[1] - 1) < 0.01 and abs(_ln.lc[2] - 0.82) < 0.01, "character tab: the tooltip's name is gold, like the game's side tabs'")
g37.PR.HidePartyPanel()
g37.PR.HideDetailsPanel()
sent37 = len(w37.sent)
ct.sc.OnClick(ct, "LeftButton")
pp37 = g37.AllSetPartyPanel
check(pp37.IsShown(pp37) and ct.checked and ct.selected.shown and len(w37.sent) == sent37,
      "character tab: a click opens the AllSet window on its Details tab (the party's), lights the tab and sends nothing")
check(not g37.PR.detailsPanel.IsShown(g37.PR.detailsPanel),
      "character tab: a click no longer opens your own details panel (Holger, 23 Dec 2026)")
_sc0, _w0, _r0 = c37.eval("UIParent:GetWidth()"), pp37.GetWidth(pp37), g37.PR.WindowTabsReach(pp37)
_x0 = 764 - max(0, 764 + _w0 + _r0 - _sc0)       # the side tabs' top right, as far left as the window's own tabs need
check((pp37.point, pp37.relPoint, pp37.x, pp37.y) == ("TOPLEFT", "BOTTOMLEFT", _x0, 770) and c37.eval("AllSetPartyPanel.rel == UIParent"),
      "character tab: the window opens at the side tabs' top right (764, 770), where the details panel opened before: %r"
      % ((pp37.point, pp37.relPoint, pp37.x, pp37.y, _x0),))
# a place near the screen's right edge: the window moves left as far as its side tabs need, its top stays
ct.sc.OnClick(ct, "LeftButton")
_scr = c37.eval("UIParent:GetWidth()")
_w, _reach = pp37.GetWidth(pp37), g37.PR.WindowTabsReach(pp37)
g37.PR.ShowWindowTab("party", None, c37.eval("{ x = UIParent:GetWidth() - 100, y = 770 }"))
_want = int(_scr - 100 - ((_scr - 100) + _w + _reach - _scr))
check(pp37.IsShown(pp37) and _reach > 0 and (pp37.point, pp37.x, pp37.y) == ("TOPLEFT", _want, 770),
      "character tab: opened near the screen's right edge, the window moves left to keep its side tabs on the screen: %r"
      % ((pp37.point, pp37.x, pp37.y, _want, _w, _reach, _scr),))
ct.sc.OnClick(ct, "LeftButton")
check(not pp37.IsShown(pp37) and not ct.checked and not ct.selected.shown, "character tab: a second click closes it and the tab goes dark")
g37.PR.ShowPartyPanel(None, None)
ct.sc.OnUpdate(ct, 0.6)
check(ct.checked and ct.selected.shown, "character tab: lit while the Details tab shows, however it was opened")
check(ct.selected.layer == "OVERLAY" and ct.selected.atlasName == "common-sidetab-selected" and ct.icon.layer == "ARTWORK"
      and c37.eval("AllSetCharacterTab:GetCheckedTexture() == nil"),
      "character tab: lit, only the game's selected frame shows over the icon (no checked texture: it went black, "
      "Holger, 4 Dec 2026)")
# The fake client doesn't run OnShow/OnHide on Show/Hide (the game does): run them as it would
g37.PR.HidePartyPanel()
pp37.sc.OnHide(pp37)
check(not ct.checked and not ct.selected.shown, "character tab: dark in the same frame the window closes (no poll)")
g37.PR.ShowPartyPanel(None, None)
pp37.sc.OnShow(pp37)
check(ct.checked and ct.selected.shown, "character tab: lit in the same frame the window opens (no poll)")
g37.PR.HidePartyPanel()
ct.sc.OnUpdate(ct, 0.6)
check(not ct.checked, "character tab: dark once it is closed")
# A side tab added while the window is open (a level-up): AllSet's tab moves below it on its next look, no reopening
c37.execute("CharacterFrame.ModeTabs.Tabs[6]:Hide()")
ct.sc.OnUpdate(ct, 0.6)
check(c37.eval("AllSetCharacterTab.rel == CharacterFrame.ModeTabs.Tabs[5]"),
      "character tab: a side tab that went away: the tab moves up under the last one shown, window still open")
c37.execute("CharacterFrame.ModeTabs.Tabs[6]:Show()")
ct.sc.OnUpdate(ct, 0.6)
check(c37.eval("AllSetCharacterTab.rel == CharacterFrame.ModeTabs.Tabs[6]"),
      "character tab: a side tab added: the tab moves below it, window still open")
# A tab hidden (Honor before it's earned) isn't one; placed again each time the window opens and a frame later
c37.execute("CharacterFrame.ModeTabs.Tabs[6]:Hide(); CharacterFrame.sc.OnShow(CharacterFrame)")
check(c37.eval("AllSetCharacterTab.rel == CharacterFrame.ModeTabs.Tabs[5]") and c37.eval("PR.CharacterTab() == AllSetCharacterTab"),
      "character tab: below the last side tab shown, still one tab")
w37.run(1)
c37.execute("CharacterFrame.ModeTabs.Tabs[6]:Show(); CharacterFrame.sc.OnShow(CharacterFrame)")
check(c37.eval("AllSetCharacterTab.rel == CharacterFrame.ModeTabs.Tabs[6]"), "character tab: below the sixth again once it shows")
check(len(list(g37.GAME_WINDOW_CALLS.values())) == 0 and c37.eval("rawget(CharacterFrame, 'hides') or 0") == 0,
      "character tab: never opens or closes the character window")
# No side tabs: it waits a frame for them to be laid out, then sits low on the window's right edge
w0t = World([dict(name=SOLO, cls="MAGE", addon=True, level=20, character_button=True, side_tabs=0)])
c0t = w0t.clients[SOLO]
c0t.execute("CharacterFrame.sc.OnShow(CharacterFrame)")
check(w0t.g(SOLO).PR.CharacterTab() is None, "character tab: no side tabs yet: it waits a frame for them")
w0t.run(1)
t0 = w0t.g(SOLO).PR.CharacterTab()
check(t0 is not None and t0.point == "BOTTOMLEFT" and c0t.eval("AllSetCharacterTab.rel == CharacterFrame")
      and t0.relPoint == "BOTTOMRIGHT" and t0.x == 0 and t0.y == 36,
      "character tab: no side tabs at all: low on the window's right edge")
check(t0.w == 32 and t0.h == 32 and t0.bg.tex == "Interface\\SpellBook\\SpellBook-SkillLineTab" and t0.bg.y == 11
      and t0.highlight is not None and t0.checkedTex is not None and t0.checkedTex.blend == "ADD"
      and t0.checkedTex.layer == "OVERLAY" and t0.checkedTex.tex == "Interface\\Buttons\\CheckButtonHilight" and c0t.eval("rawget(AllSetCharacterTab, 'selected') == nil"),
      "character tab: no side tabs to copy: the classic 32 px side tab with its highlight and lit look, the lit look "
      "added onto the icon (as a plain checked texture it drew a black square over it, Holger, 4 Dec 2026)")

# 42d. The game's windows are the player's to open and close (Holger in game, 4 Dec 2026: the self-test's ToggleCharacter
# ran the character window's OnShow and OnHide tainted by AllSet, and the game's health text failed on a secret value,
# then again on every close until a reload). No AllSet file calls the functions that show or hide them
_lua = [f for f in os.listdir(ADDON_DIR) if f.endswith(".lua")]
_calls = [(f, m.group(0)) for f in _lua for m in re.finditer(
    r"\b(ToggleCharacter|ShowUIPanel|HideUIPanel|ToggleFrame|ToggleGameMenu)\s*\(|\bCharacterFrame\s*:\s*(Show|Hide|SetShown)\b",
    re.sub(r"--[^\n]*", "", open(os.path.join(ADDON_DIR, f)).read()))]
check(_lua and not _calls, "taint: no AllSet file opens or closes the game's windows %r" % _calls)
