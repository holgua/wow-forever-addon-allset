# AllSet's CurseForge page in the repo (curseforge/) and the deployment skill's scripts: scripts/curseforge_page.py
# (the repo copy's rules, the diff against the live page, can a version be deployed) and scripts/curseforge_cards.py
# (gallery cards from in-game screenshots). Holger, 6 Dec 2026.
# Run by run_tests.py, which defines check() and REPO.
import contextlib as _cl
import copy
import importlib.util as _ilu
import io
import json
import re
import tempfile
import zipfile


def _load(name):
    spec = _ilu.spec_from_file_location(name, os.path.join(REPO, "scripts", name + ".py"))
    m = _ilu.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


cp = _load("curseforge_page")
cc = _load("curseforge_cards")


def _refused(read, text):
    """Whether this reader refuses this text (a ValueError)"""
    try:
        read(text)
        return False
    except ValueError:
        return True


PAGE, GALLERY, DESCRIPTION = cp.load()
with open(os.path.join(REPO, ".pkgmeta"), encoding="utf-8") as _f:
    PKGMETA = cp.pkgmeta_relations(_f.read())
with open(os.path.join(REPO, "tests", "data", "curseforge_live_description.html"), encoding="utf-8") as _f:
    LIVE_HTML = _f.read()

# --- The repo copy itself -----------------------------------------------------------------------------------------
_p = cp.problems(PAGE, GALLERY, DESCRIPTION, pkgmeta=PKGMETA)
check(_p == [], "curseforge: the repo's page, gallery and description follow the rules: %s" % _p)
# Every golden picture is shown by a gallery card or left off the page with a reason (Holger, 8 Dec 2026)
COVERAGE = cp.load_coverage()
_cv = cp.coverage_problems(COVERAGE, GALLERY)
check(_cv == [], "curseforge: coverage.json sorts every golden picture into a gallery card or a reason it isn't on the page: %s" % _cv)
with tempfile.TemporaryDirectory() as _gd:
    for _n in list(COVERAGE)[1:] + ["tooltip-brand-new"]:
        open(os.path.join(_gd, _n + ".png"), "wb").close()
    _cv = cp.coverage_problems(dict(COVERAGE, **{"x": {"card": "images/no-such.png"}, "y": {}}), GALLERY, golden=_gd)
    check(any("tooltip-brand-new.png is new" in p for p in _cv) and any(list(COVERAGE)[0] + ".png is no longer" in p for p in _cv)
          and any("no-such.png, which is no card" in p for p in _cv) and any("y needs one of" in p for p in _cv),
          "curseforge: a new golden picture coverage.json doesn't sort, one that is gone, a card the gallery lacks and an "
          "empty entry are each a problem: %s" % _cv)
# Each card's shot is a screen on the self test's screen list (AllSet-Tests/Screens.lua, 8 Dec 2026: the same list for
# every screen, widened from the gallery's own), so no card waits for a screenshot that never comes; tests/visual.py
# checks the self test takes each screen on the list
with open(os.path.join(REPO, "AllSet-Tests", "Screens.lua"), encoding="utf-8") as _f:
    _list = _f.read()
_taken = set(re.findall(r'\{ name = "([^"]+)"', _list.split("Tests.SCREENS = {", 1)[1].split("\n}", 1)[0]))
check(len(_taken) >= 15 and set(cp.SHOTS) <= _taken and all(g["card"]["shot"] in _taken for g in GALLERY if g.get("card")),
      "curseforge: every card's screen is on the self test's screen list: %s not in %s"
      % (sorted(set(cp.SHOTS) - _taken), sorted(_taken)))
check(PKGMETA == {"pawn": "optionalDependency", "questie": "optionalDependency"},
      "curseforge: .pkgmeta sends Pawn and Questie as optional dependencies with every file: %s" % PKGMETA)
with open(os.path.join(REPO, ".pkgmeta"), encoding="utf-8") as _f:
    _ignore = _f.read()
check("  - curseforge\n" in _ignore and "  - .claude\n" in _ignore,
      "curseforge: the zip leaves out curseforge/ and .claude/ (.pkgmeta ignore)")
check(cp.png_size(os.path.join(REPO, "curseforge", "logo.png")) == (400, 400),
      "curseforge: the logo is a 400 x 400 PNG")


# --- The rules, one at a time -------------------------------------------------------------------------------------
def _with(**kw):
    page = copy.deepcopy(PAGE)
    page.update(kw)
    return page


check(any("256" in p for p in cp.problems(_with(summary="x" * 257), GALLERY, DESCRIPTION)),
      "curseforge: a summary over 256 characters is refused (the console's limit)")
check(any("ellipsis" in p for p in cp.problems(PAGE, GALLERY, DESCRIPTION + "\nAnd more...\n"))
      and not any("ellipsis" in p for p in cp.problems(PAGE, GALLERY, DESCRIPTION + "\nIt says Checking... first.\n")),
      "curseforge: an ellipsis in the description is refused, the progress marker \"Checking...\" isn't")
check(any("'WowUp'" in p for p in cp.problems(PAGE, GALLERY, DESCRIPTION + "\nGet it with WowUp.\n")),
      "curseforge: a word on the notOnPage list (WowUp, dropped 6 Dec 2026) is refused")
check(any("British" in p for p in cp.problems(PAGE, GALLERY, DESCRIPTION + "\nIn colour.\n")),
      "curseforge: British spelling is refused, the page is American English")
check(any("/allset debug" in p for p in cp.problems(PAGE, GALLERY, DESCRIPTION + "\n`/allset debug`\n"))
      and not any("/allset changelog" in p for p in cp.problems(PAGE, GALLERY, DESCRIPTION + "\n`/allset changelog`\n")),
      "curseforge: a command AllSet doesn't have (/allset debug, removed 6 Dec 2026) is refused, one it has isn't")
check("/allset changelog" in cp.commands() and "/allset help" in cp.commands() and "/allset debug" not in cp.commands(),
      "curseforge: the commands are read from Core.lua's PR.Slash: %s" % sorted(cp.commands()))
check(any("relation" in p for p in cp.problems(_with(defaultRelations=[{"slug": "pawn", "type": "optional"}]),
                                                GALLERY, DESCRIPTION)),
      "curseforge: a relation type CurseForge doesn't have is refused")
check(any(".pkgmeta" in p for p in cp.problems(_with(defaultRelations=[]), GALLERY, DESCRIPTION, pkgmeta=PKGMETA)),
      "curseforge: page.json's relations must match .pkgmeta's, so files and the console say the same")
_g = copy.deepcopy(GALLERY)
_g[2]["card"]["shot"] = "Debug panel"
check(any("not a self test screen" in p for p in cp.problems(PAGE, _g, DESCRIPTION)),
      "curseforge: a card's screenshot must be a self test screen ")
_g = copy.deepcopy(GALLERY)
_g[2].pop("card")
_g[2]["file"] = "images/99-not-there.png"
check(any("no card" in p for p in cp.problems(PAGE, _g, DESCRIPTION)),
      "curseforge: a gallery image that doesn't exist and has no card to make it from is refused")
_g = copy.deepcopy(GALLERY) + [dict(GALLERY[0])]
check(any("twice" in p for p in cp.problems(PAGE, _g, DESCRIPTION)) and any("featured" in p for p in cp.problems(PAGE, _g, DESCRIPTION)),
      "curseforge: an image listed twice, and two featured images, are refused")
with tempfile.TemporaryDirectory() as _d:
    import shutil
    shutil.copytree(os.path.join(REPO, "curseforge"), os.path.join(_d, "cf"))
    with open(os.path.join(_d, "cf", "logo.png"), "wb") as _f:
        _f.write(b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR\x00\x00\x00\x10\x00\x00\x00\x10")
    check(any("logo.png" in p for p in cp.problems(PAGE, GALLERY, DESCRIPTION, cf=os.path.join(_d, "cf"))),
          "curseforge: a logo that isn't 400 x 400 is refused")
check(cp.pkgmeta_relations("ignore:\n  - tests\noptional-dependencies:\n  - Pawn\nrequired-dependencies:\n  - ace3\n")
      == {"pawn": "optionalDependency", "ace3": "requiredDependency"},
      "curseforge: .pkgmeta's dependency lists are read by kind, slugs in lower case, other lists left out")

# --- The description: Markdown in the repo against the live HTML --------------------------------------------------
check(cp.md_blocks("## Install\n\n- **By hand:** unzip into `World of Warcraft\\_forever_\\AddOns`.\n\n| A | B |\n| --- | --- |\n"
                   "| `/allset` | Check |\n\nSee [GitHub](https://x.example)\\!")
      == ["Install", "By hand: unzip into World of Warcraft\\_forever_\\AddOns.", "A B", "/allset Check", "See GitHub!"],
      "curseforge: Markdown read as the blocks a reader sees; a backslash inside a code span stays, outside it escapes")
check(cp.html_blocks("<h2>Install</h2><ul><li><strong>By hand:</strong> unzip into <code>a\\b</code>.</li></ul>"
                     "<table><tr><th>A</th><th>B</th></tr></table><p>See &amp; <a href=\"https://x.example\">GitHub</a></p>")
      == ["Install", "By hand: unzip into a\\b.", "A B", "See & GitHub"],
      "curseforge: HTML read as the same blocks")

LIVE = {"name": "AllSet", "slug": "allset", "summary": PAGE["summary"], "mainCategory": "Guild",
        "additionalCategories": ["Quests & Leveling", "Chat & Communication", "Bags & Inventory"],
        "allowComments": False, "unlisted": True, "projectPages": False, "license": "MIT License",
        "allowDistribution": True, "sourceUrl": None, "descriptionHtml": LIVE_HTML, "defaultRelations": [],
        "gallery": [{"id": GALLERY[0]["liveId"], "title": "image-attachment_3af5d829.png", "featured": True,
                     "description": GALLERY[0]["description"], "url": "https://media.forgecdn.net/x.png"}],
        "files": [{"displayName": "0.5-alpha-forever", "status": 8}]}
_d = cp.diff(PAGE, GALLERY, DESCRIPTION, LIVE)
_fields = [(c["field"], c.get("note", "")[:40]) for c in _d]
check([c["field"] for c in _d if c["field"] != "gallery"] == ["allowComments", "unlisted", "sourceUrl", "defaultRelations", "description"],
      "curseforge: the live page of 6 Dec 2026 (unlisted, comments off then) differs in Allow Comments, Unlisted, Source, Default Relations and the "
      "description: %s"
      % _fields)
_d_live_order = cp.diff(dict(PAGE, additionalCategories=list(reversed(PAGE["additionalCategories"]))), GALLERY, DESCRIPTION,
                        dict(LIVE, additionalCategories=PAGE["additionalCategories"]))
check("additionalCategories" not in [c["field"] for c in _d_live_order],
      "curseforge: the categories' order doesn't count as a difference")
_desc = next(c for c in _d if c["field"] == "description")["note"]
check("-/allset debug Everything AllSet knows about your target, or about you" in _desc.splitlines()
      and any(l.startswith("+On the game's group frames, a round badge") for l in _desc.splitlines()),
      "curseforge: the description differs by the removed /allset debug row and the badges coming back: %r" % _desc)
_gal = [c["note"] for c in _d if c["field"] == "gallery"]
check(any(n.startswith("title of images/01-hero.png") for n in _gal)
      and sum(n.startswith("upload ") for n in _gal) == len(GALLERY) - 1
      and all(("not made yet" in n) != os.path.exists(os.path.join(REPO, "curseforge", g["file"]))
              for g in GALLERY[1:] for n in _gal if n.startswith("upload " + g["file"] + ":")),
      "curseforge: the banner's title is matched by its live id and changed, every card is uploaded, those not "
      "made yet named so: %s" % _gal)
_same = dict(LIVE, unlisted=PAGE["unlisted"], allowComments=PAGE["allowComments"], sourceUrl=PAGE["sourceUrl"], additionalCategories=PAGE["additionalCategories"], defaultRelations=[dict(r) for r in PAGE["defaultRelations"]],
             gallery=[{"id": GALLERY[0]["liveId"], "title": "AllSet", "description": GALLERY[0]["description"], "featured": True}])
_same["descriptionHtml"] = LIVE_HTML.replace(
    "<tr>\n<td><code>/allset debug</code></td>\n<td>Everything AllSet knows about your target, or about you</td>\n</tr>\n", "").replace(
    "who is offline.</p>\n", "who is offline.</p>\n<p>On the game's group frames, a round badge under each player's role icon shows "
    "who has AllSet: green with AllSet, grey without. Point at it and the game's tooltip for that "
    "player says how ready they are, in one of eleven phrases from \"Born ready\" down to \"Technically present\"; their "
    "panel says why. The badge takes no clicks, so click-casting and mouseover heals work as before.</p>\n").replace(
    "laid out like the character window. Tabs down its side switch to each player in your group.",
    "laid out like the character window. Its header says where the player is and, below it, how ready: \"Kind of "
    "ready\". Point at that phrase for the score, what makes them not ready, then the rows to improve, each as the panel shows it (\"Buff food 0 left\"), and a line on what Readiness means. Tabs down its side switch to each player in your group; point at one for that player's readiness. Point at the minimap button for the same hover on your own readiness.").replace(
    "<li>Works with any group frames, the game's own or ElvUI and similar: AllSet talks to you in chat and in its own panel.</li>",
    "<li>The badges show on the game's own group frames. With ElvUI and similar frames, the panel's tabs tell you the "
    "same.</li>").replace(
    "<li>an equipped item is close to breaking (below 30% durability)</li>",
    "<li>their gear's Condition is below 30%: worn out, broken or long outleveled, the same Condition their panel shows "
    "(empty slots count from level 10), or a single item is worn into the red, or a slot they could fill is empty</li>").replace(
    "<p>A player isn't ready when:</p>",
    "<p>A player isn't ready when anything on their panel is red, and anything red makes them not ready:</p>").replace(
    "<li>they have unspent talent points</li>",
    "<li>they have unspent talent points, or new spells to learn at the class trainer</li>").replace(
    "a Druid no Rebirth seeds</li>\n</ul>",
    "a Druid no Rebirth seeds</li>\n<li>they carry fewer than 5 buff food or drinks, or no healing or mana "
    "potion (buff food and potions from level 10), or a Hunter's pet has fewer than 5 food</li>\n<li>their bags are 80% "
    "full</li>\n<li>their framerate is below 15 fps or their latency above 400 ms</li>\n</ul>").replace(
    "a Warlock out of Soul Shards,", "a Warlock from level 18 out of Soul Shards,").replace(
    "food and drinks for their level, and potions strong enough to matter.",
    "food and drinks for their level, potions strong enough to matter, and a Hunter's pet food.").replace(
    "<li><strong>Bags:</strong> free slots in each kind of bag. Click to see what's inside.</li>\n",
    "<li><strong>Bags:</strong> free slots in each kind of bag. Click to see what's inside.</li>\n<li><strong>Quests:</strong> "
    "how full their quest log is and how many quests are ready to turn in. Point at it for each quest by name, in your "
    "language, and the last quests they turned in: at the quest giver you see who still has to hand one in.</li>\n").replace(
    "<li><strong>AddOns:</strong> whether Pawn and Questie are running, and what else they use.</li>",
    "<li><strong>System:</strong> whether Pawn and Questie are running and what else they use, and their framerate and "
    "network latency over the last 15 minutes: lowest, typical and highest.</li>")
# Condition follows Pawn (8 Dec 2026)
_same["descriptionHtml"] = _same["descriptionHtml"].replace("Durability and age both count: gear they've long outleveled is worn out too. A green arrow shows a Pawn upgrade waiting in their bags.", "Durability, age and Pawn all count: gear they've long outleveled is worn out too, and so is an item when Pawn scores one in their bags clearly higher (by every Pawn scale they use; the bigger the upgrade, the lower). A green arrow shows a Pawn upgrade waiting in their bags.")
# A party add-on, no raid promise (8 Dec 2026)
_same["descriptionHtml"] = _same["descriptionHtml"].replace(
    "for every player in your party or raid, and keeps it current. It works the same for a leveling group, a dungeon run or a raid.",
    "for every player in your party, and keeps it current. It works the same for a leveling group or a dungeon run.").replace(
    "<h2>Good to know</h2>\n<ul>\n",
    "<h2>Good to know</h2>\n<ul>\n<li>Made for parties of up to five players. Raids aren't supported for now.</li>\n")
# No chat lines (9 Dec 2026)
_same["descriptionHtml"] = _same["descriptionHtml"].replace(
    "<li><strong>Who:</strong> type <code>/allset</code> and one chat line names everyone who isn't ready.</li>",
    "<li><strong>Who:</strong> point at a player's badge on the group frames, or at their tab on the details panel, for "
    "how ready they are.</li>").replace(
    "<p>Type <code>/allset</code> before you head out or pull. One line in your chat, only you see it, sums up the group: "
    "who isn't ready and why, who doesn't have AllSet yet and who is offline.</p>\n", "").replace(
    "AllSet never posts in chat unless you click <strong>[Post to group]</strong>.</p>", "AllSet never posts in chat.</p>").replace(
    "<p>Someone still missing it? <code>/allset</code> names them in chat, and <strong>[Post to group]</strong> tells them "
    "where to get it.</p>", "<p>Someone still missing it? Their badge stays grey.</p>").replace(
    "<td>Check the group now and sum it up in chat</td>", "<td>Check the group now</td>")
# The party panel (9 Dec 2026)
_same["descriptionHtml"] = _same["descriptionHtml"].replace(
    "<h2>Asked to install AllSet by your group leader?</h2>",
    "<h2>The whole party at once</h2>\n<p>Right-click the AllSet button on the minimap for the party panel: every player "
    "of your party side by side, in the order of your party frames, with the same rows as the details panel. What's fine "
    "is dimmed, so what needs doing stands out (\"Dim what's fine\" turns it off). Their quests line up in Recently "
    "turned in, Ready to turn in and Open, joined from player to player: at a glance you see who lacks a quest or still "
    "has one to hand in, and a turn-in lights up as it happens. Point at a quest for where each player stands with "
    "it.</p>\n<h2>Asked to install AllSet by your group leader?</h2>")
# Header A (9 Dec 2026): the level, the Hearthstone, mail and experience in the details panel's header
_same["descriptionHtml"] = _same["descriptionHtml"].replace(
    "Its header says where the player is and, below it, how ready: \"Kind of ready\".",
    "Its header says how ready the player is (\"Kind of ready\"), their level on the portrait, where they are "
    "and where their Hearthstone is set (grey while it cools down), and an envelope when they have unread mail or a "
    "full inbox. A bar along it shows their experience to the next level, blue while rested. Point at each for the "
    "details: experience to go, the Hearthstone's minutes left, the mail waiting.")
# Header B (9 Dec 2026): no level on the portrait, the Hearthstone only in the zone's overlay
_same["descriptionHtml"] = _same["descriptionHtml"].replace(
    "Its header says how ready the player is (\"Kind of ready\"), their level on the portrait, where they are "
    "and where their Hearthstone is set (grey while it cools down), and an envelope when they have unread mail or a "
    "full inbox. A bar along it shows their experience to the next level, blue while rested. Point at each for the "
    "details: experience to go, the Hearthstone's minutes left, the mail waiting.",
    "Its header gives the player's level and class, where they are and how ready they are (\"Kind of ready\"), and "
    "an envelope when they have unread mail or a full inbox. A bar along it shows their experience to the next level, "
    "blue while rested. Point at each for the details: experience to go, where their Hearthstone is set and its "
    "minutes left, the mail waiting.")
# Durability and Fit in place of Condition (9 Dec 2026)
_same["descriptionHtml"] = _same["descriptionHtml"].replace(
    "their gear's Condition is below 30%: worn out, broken or long outleveled, the same Condition their panel shows "
    "(empty slots count from level 10), or a single item is worn into the red, or a slot they could fill is empty",
    "their gear's Durability is below 30% (Repair All Items fixes it), or its Fit is below 30%: outleveled, or Pawn "
    "finds a clearly better item in the bags (empty slots count from level 10); or a single item's Fit is in the red, "
    "or a slot they could fill is empty")
# The party panel rework (9 Dec 2026): Highlight problems, the quests by level with Not on, the pointed quest
_same["descriptionHtml"] = _same["descriptionHtml"].replace(
    "What's fine is dimmed, so what needs doing stands out (\"Dim what's fine\" turns it off). Their quests line up in "
    "Recently turned in, Ready to turn in and Open, joined from player to player: at a glance",
    "\"Highlight problems\" dims what's fine, so what needs doing stands out (off until you tick it). Each player's quests are listed by level under Recently turned in, "
    "Ready to turn in and Open, and under Not on the quests most of the party has that this player doesn't: at a glance"
    ).replace(
    "Point at a quest for where each player stands with it.",
    "Point at a quest to light it in every column and see where each player stands with it.")
# Recently turned in the last 24 hours, Not on only while someone lacks a quest (10 Dec 2026)
_same["descriptionHtml"] = _same["descriptionHtml"].replace(
    "Each player's quests are listed by level under Recently turned in, Ready to turn in and Open, and under Not on the "
    "quests most of the party has that this player doesn't:",
    "Each player's quests are listed by level under Recently turned in (the last 24 hours), Ready to turn in and Open, "
    "and under Not on, while someone lacks one, the quests most of the party has that this player doesn't:")
# The quest filter (10 Dec 2026)
_same["descriptionHtml"] = _same["descriptionHtml"].replace(
    "Point at a quest to light it in every column and see where each player stands with it.",
    "Point at a quest to light it in every column and see where each player stands with it. The funnel on the Quests "
    "line filters the list down to quests your whole party could take: it hides class and race, profession, red and "
    "grey quests, and on request other continents and zones, and lists what it hides and why.")
# The party panel's header, one hover (Holger's pick C, 11 Dec 2026)
_same["descriptionHtml"] = _same["descriptionHtml"].replace(
    "with the same rows as the details panel. \"Highlight problems\" dims",
    "with the same rows as the details panel. Point at a player's header for everything it doesn't show: their score "
    "and what to fix or improve, where their Hearthstone is set and its cooldown, the experience to the next level and "
    "rested, and their mail. \"Highlight problems\" dims")
# The quest panel (11 Dec 2026)
_same["descriptionHtml"] = _same["descriptionHtml"].replace(
    "Point at a quest to light it in every column and see where each player stands with it.",
    "Point at a quest to light it in every column and see where each player stands with it. Click a quest to read it "
    "beside the panel: its objectives with every player's progress, who turned it in, isn't on it or is offline, the "
    "description and the rewards, in the words of a player's game in your language where one has it; for your own "
    "quests, Abandon, Share and Track are right there.")
# The description reordered by the highlights of the 291 deployment (12 Dec 2026): too much moved for one more
# replace, so the live copy is the repo's text as CurseForge renders Markdown (blocks, bold, code, links)
def _cf_html(md):
    import html as _h, re as _re

    def inline(t):
        t = _h.escape(t, quote=False)
        t = _re.sub(r"`([^`]*)`", r"<code>\1</code>", t)
        t = _re.sub(r"\*\*([^*]+)\*\*", r"<strong>\1</strong>", t)
        return _re.sub(r"\[([^\]]*)\]\((https?://[^)]+)\)", r'<a href="\2" target="_blank" rel="nofollow">\1</a>', t)
    out, para, items = [], [], []

    def end():
        if para:
            out.append("<p>%s</p>" % inline(" ".join(para)))
            para.clear()
        if items:
            out.append("<ul>\n%s\n</ul>" % "\n".join("<li>%s</li>" % inline(i) for i in items))
            items.clear()
    for line in md.splitlines():
        t = line.strip()
        if not t or _re.match(r"^\|?\s*:?-{3,}", t):
            end()
        elif t.startswith("## "):
            end()
            out.append("<h2>%s</h2>" % inline(t[3:]))
        elif t.startswith("- "):
            if para:
                end()
            items.append(t[2:])
        elif t.startswith("|"):
            end()
            out.append("<tr>%s</tr>" % "".join("<td>%s</td>" % inline(c.strip()) for c in t.strip("|").split("|")))
        else:
            para.append(t)
    end()
    return "\n".join(out)


_same["descriptionHtml"] = _cf_html(DESCRIPTION)
_left = cp.diff(PAGE, GALLERY[:1], DESCRIPTION, _same)
check(_left == [], "curseforge: a live page that matches the repo gives no changes: %s" % _left)
check(cp.diff_markdown([]) == "The live page matches the repo.",
      "curseforge: no changes say so on the approval card")
_extra = cp.diff(PAGE, [], DESCRIPTION, _same)
check(any("not in gallery.json" in c.get("note", "") for c in _extra),
      "curseforge: a live image the repo doesn't list is named, never removed by itself")
check(any(c["field"] == "description" and "link" in c["note"]
          for c in cp.diff(PAGE, GALLERY[:1], DESCRIPTION, dict(_same, descriptionHtml=_same["descriptionHtml"].replace(
              "https://github.com/holgua/wow-forever-addon-allset/issues", "https://example.com")))),
      "curseforge: a changed link in the description counts as a difference, even with the same words")
_md = cp.diff_markdown(_d)
check(_md.startswith("- **Source: Source code**: null to \"https://github.com/holgua/wow-forever-addon-allset\"")
      and "\n    -/allset debug" in _md,
      "curseforge: the approval card lists each change with where it is set in the console: %s" % _md[:200])
_md_cat = cp.diff_markdown(cp.diff(PAGE, GALLERY, DESCRIPTION, dict(LIVE, additionalCategories=["Quests & Leveling"])))
check("General: Additional categories" in _md_cat and "Bags & Inventory" in _md_cat,
      "curseforge: the approval card lists a category change with where it is set in the console: %s" % _md_cat[:200])

# --- Can a version be deployed ------------------------------------------------------------------------------------
check(cp.deployed_version({"files": [{"displayName": "0.5-alpha-forever", "status": 8},
                                     {"displayName": "157-beta-forever", "status": 4}]}) == "157-beta"
      and cp.deployed_version({"files": [{"displayName": "0.5-alpha-forever", "status": 8}]}) is None,
      "curseforge: the version on CurseForge is the newest file not deleted, without -forever")


def _zip(toc):
    b = io.BytesIO()
    with zipfile.ZipFile(b, "w") as z:
        if toc is not None:
            z.writestr("AllSet/AllSet.toc", toc)
    return b.getvalue()


check(cp.zip_problems(_zip("## Title: AllSet\r\n## Version: 157\r\n"), "157") == []
      and cp.zip_problems(_zip("## Version: 157-alpha\n"), "157") != []
      and cp.zip_problems(_zip(None), "157") != [] and cp.zip_problems(b"<html>", "157") != [],
      "curseforge: the release zip must hold AllSet/AllSet.toc saying the version")
_p, _n = cp.ready("1.0.0-beta1")
check(_p and "not a version" in _p[0], "curseforge: a version that isn't one (1.0.0-beta1) is refused")
_p, _n = cp.ready("157-beta")
check(_p and "not a version" in _p[0], "curseforge: a beta is refused (Holger, 8 Dec 2026: no more betas)")
_p, _n = cp.ready("99999", live={"files": []}, download=True, fetch=lambda u: _zip("## Version: 99999\n"),
                  gallery=[{"file": "images/no-such.png", "card": {"shot": "Talent window"}}])
check(any("no tag" in p for p in _p) and any("CHANGELOG" in p for p in _p) and "CurseForge file type: release" in _n
      and "On CurseForge now: no file" in _n
      and any(n.startswith("Media: images/no-such.png is out of date: not made yet") for n in _n),
      "curseforge: a version with no tag or changelog heading is not ready; the notes say the file type, what is on "
      "CurseForge and which gallery cards are out of date: %s %s" % (_p, _n))

# --- Media up to date (Holger, 6 Dec 2026: "checks if the media is all up-to-date") --------------------------------
with tempfile.TemporaryDirectory() as _d:
    os.makedirs(os.path.join(_d, "images"))
    for _f in ("a.png", "b.png", "c.png", "d.png"):
        open(os.path.join(_d, "images", _f), "wb").close()
    _asked = []

    def _changed(since, until, shot):
        _asked.append((since, until, shot))
        return {"Party panel": ["tests/visual/golden/party-panel.png"], "Bag window": [],
                "Talent window": None}[shot]

    _g = [{"file": "images/hero.png"},
          {"file": "images/a.png", "madeFrom": "173-alpha", "card": {"shot": "Party panel"}},
          {"file": "images/b.png", "madeFrom": "173-alpha", "card": {"shot": "Bag window"}},
          {"file": "images/c.png", "madeFrom": "9999-alpha", "card": {"shot": "Talent window"}},
          {"file": "images/d.png", "card": {"shot": "Bag window"}},
          {"file": "images/e.png", "card": {"shot": "Talent window"}}]
    _s = dict(cp.stale_media(_g, "174-alpha", _changed, cf=_d))
    check(sorted(_s) == ["images/a.png", "images/c.png", "images/d.png", "images/e.png"]
          and "its screen changed since (1 files, such as tests/visual/golden/party-panel.png)" in _s["images/a.png"]
          and "can't tell" in _s["images/c.png"] and "an unknown version" in _s["images/d.png"]
          and _s["images/e.png"] == "not made yet"
          and ("173-alpha", "174-alpha", "Bag window") in _asked,
          "curseforge: a card is out of date when its screen changed since madeFrom, when that version is unknown or "
          "missing, or when it isn't made; a card whose screen didn't change and the hero are not: %s" % _s)
    _p, _n = cp.ready("174-alpha", gallery=_g[:1], changed=_changed)
    check([n for n in _n if n.startswith("Media")] == ["Media: every gallery card shows 174-alpha's UI"],
          "curseforge: with no card out of date, ready says so: %s" % _n)
_git = cp.git
cp.git = lambda *a: "abc" if a[0] == "rev-parse" else (
    "Media/badge.tga\ntests/visual/golden/party-panel.png\ntests/visual/golden/party-group-frames.png\n")
_pp, _bw, _gf, _all = (cp.changed_ui("173-alpha", "174-alpha", s) for s in ("Party panel", "Bag window", "Group frames", None))
cp.git = _git
check(_pp == ["Media/badge.tga", "tests/visual/golden/party-panel.png"] and _bw == ["Media/badge.tga"]
      and _gf == ["Media/badge.tga", "tests/visual/golden/party-group-frames.png"] and len(_all) == 3,
      "curseforge: a screen's changes are only the files that draw it and Media: %s %s %s" % (_pp, _bw, _gf))
_p = cp.problems(PAGE, [dict(g, madeFrom="yesterday") if g.get("card") else g for g in GALLERY], DESCRIPTION,
                 pkgmeta=PKGMETA)
check(any("madeFrom must name the version" in p for p in _p) and any("'yesterday' is not a version" in p for p in _p),
      "curseforge: a made card needs madeFrom, the version its screenshot was taken on: %s" % _p)
_live = {"gallery": [{"id": 7, "title": "Why isn't someone ready?", "description": "x", "featured": False}]}
_g3 = [g for g in GALLERY if g["file"] == "images/03-why.png"][0]
_r = [c.get("note") for c in cp.diff(PAGE, [dict(_g3, liveId=7, liveFrom="169-alpha", madeFrom="173-alpha")], DESCRIPTION,
                                 _live) if (c.get("note") or "").startswith("replace")]
_same3 = [c.get("note") for c in cp.diff(PAGE, [dict(_g3, liveId=7, liveFrom="173-alpha", madeFrom="173-alpha")],
                                     DESCRIPTION, _live) if (c.get("note") or "").startswith("replace")]
check(_r == ["replace images/03-why.png: the page shows the one made on 169-alpha, the repo's is made on 173-alpha "
             "(upload the new one, then delete id 7)"] and _same3 == [],
      "curseforge: a card made again since the page's copy is a replacement in the diff: %s" % _r)


def _fail(u):
    raise OSError("404")


_p, _n = cp.ready("99999", download=True, fetch=_fail)
check(any("doesn't download yet" in p for p in _p), "curseforge: a zip that doesn't download stops the deployment")
check(cp.changed_ui("no-such-version", "HEAD") is None and cp.changed_ui(None, "HEAD") is None,
      "curseforge: an unknown last version means \"can't tell\", not \"no change\"")

# --- Gallery cards ------------------------------------------------------------------------------------------------
_h = cc.card_html({"kicker": "Who", "headline": "Who <isn't> ready?", "lead": "A & B"}, "/tmp/shot.png", "/x/common.css")
check("Who &lt;isn&#x27;t&gt; ready?" in _h and "A &amp; B" in _h and 'src="/tmp/shot.png"' in _h
      and 'href="/x/common.css"' in _h,
      "curseforge: a card's words are escaped and its screenshot and style linked")
with tempfile.TemporaryDirectory() as _d:
    _shot = os.path.join(_d, "s.png")
    open(_shot, "wb").close()
    _todo, _missing = cc.plan(GALLERY, {"Party panel hover | Durability | bad": _shot}, {})
    check([g["file"] for g, _ in _todo] == ["images/03-why.png"]
          and [m[0] for m in _missing] == [g["file"] for g in GALLERY if g.get("card") and g["file"] != "images/03-why.png"]
          and "in a group" in _missing[0][1],
          "curseforge: cards are made for the screens the run holds; the others are named with what to do: %s" % _missing)
    _todo, _missing = cc.plan(GALLERY, {}, {"Talent window": _shot}, only=["images/04-talents.png"])
    check([g["file"] for g, _ in _todo] == ["images/04-talents.png"] and _missing == [],
          "curseforge: a screenshot given by hand makes its card; --only leaves the others alone")

# --- A card that shows a part of its screenshot (24 Dec 2026: the Dungeons tab and the boss window, one screen) ------
try:
    from PIL import Image as _Im
except ImportError:                 # the Release workflow, which makes no cards; the Tests workflow has it
    _Im = None
if _Im:
    with tempfile.TemporaryDirectory() as _d:
        _wide = os.path.join(_d, "wide.png")
        _Im.new("RGB", (200, 100), (1, 2, 3)).save(_wide)
        _name = lambda who, *box: {"guid": who, "who": who, "kind": "whole", "box": box, "size": 10}
        _gal = [{"file": "images/a.png", "card": {"shot": "Wide", "part": [0.5, 0, 1, 0.8]}},
                {"file": "images/b.png", "card": {"shot": "Whole"}}]
        _marks = {"Wide": {"saved": True, "unplaced": [], "names": [_name("In", 120, 10, 160, 20), _name("Left", 10, 10, 50, 20),
                                                                  _name("Edge", 90, 30, 110, 40), _name("Below", 120, 85, 160, 95)]}}
        _c, _mk = cc.cut_parts(_gal, {"Wide": _wide, "Whole": _wide}, _marks, _d)
        with _Im.open(_c["Wide"]) as _cut:
            check(_cut.size == (100, 80) and _c["Whole"] == _wide,
                  "curseforge: a card's part is cut out of its screenshot, a card without one keeps it whole")
        check([(n["who"], n["box"]) for n in _mk["Wide"]["names"]] == [("In", (20, 10, 60, 20)), ("Edge", (-10, 30, 10, 40))]
              and len(_marks["Wide"]["names"]) == 4,
              "curseforge: the names in the part move with it, one across its edge stays covered, those outside go: %s"
              % _mk["Wide"]["names"])

# --- A card of one hover (28 Dec 2026: the Details tab's hovers replaced the old details panel's cards) ---------------
_hover = {"name": "Party panel hover", "kind": " Durability", "state": "the party's, bad"}
check(cc.place_key(_hover) == "Party panel hover | Durability | bad"
      and cc.place_key(_hover) == cc.shot_key({"shot": "Party panel hover", "of": "Durability", "in": "bad"})
      and cc.place_key({"name": "Party panel"}) is None and cc.shot_key({"shot": "Party panel"}) == "Party panel",
      "curseforge: a card names the hover it shows by its place and grade; a screen without places keeps its name")
_sim = {"who": "Tobin Ashgrove", "guid": cc.SIMULATED + "4"}
check(cc.behind({"behind": ["Tobin Ashgrove"]}, _sim) and not cc.behind({}, _sim)
      and not cc.behind({"behind": ["Tobin Ashgrove"]}, {"who": "Tobin Ashgrove", "guid": "Player-6937-01F0ADB8"}),
      "curseforge: only a simulated player's name behind the hover goes without a stripe, never a real player's")
with open(os.path.join(REPO, "AllSet-Tests", "SimulatedParty.lua"), encoding="utf-8") as _f:
    check(cc.SIMULATED in _f.read(), "curseforge: the simulated players' GUIDs are still the ones the cards know")
_job = cc.card_jobs([({"file": "images/a.png", "card": {"shot": "S", "behind": ["Tobin Ashgrove"]}}, "s.png")],
                    {"S": {"names": [dict(_sim, role=None, kind="whole", box=(0, 0, 90, 12), size=12),
                                     {"who": "Real One", "guid": "Player-1-9", "role": None, "kind": "whole",
                                      "box": (0, 20, 90, 32), "size": 12}]}},
                    {c: 50.0 for c in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ ."}, sizes={"s.png": (200, 100)})
check([s["key"] for s in _job[0][3]] == ["Player-1-9"], "curseforge: the card's stripes leave out the name behind its hover")

# --- Player names on the cards (Holger, 8 Dec 2026: marker stripes, invented fun names picked to fit) --------------
_adv = {c: 60.0 for c in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"}
_adv.update({" ": 25.0, ".": 25.0, "i": 25.0, "l": 25.0, "m": 90.0, "W": 95.0})
check(cc.text_width(_adv, "Mo Oom", 10) == (60 + 60 + 25 + 60 + 60 + 90) / 10,
      "curseforge: a text's width is its characters' measured advances at the card's size")
_sh = [cc.shorten(_adv, "Shieldy Goldfinger", w, 10) for w in (200, 60, 10)]
check(_sh[0] == "Shieldy Goldfinger" and _sh[1].endswith("...") and _sh[1] != "..."
      and cc.text_width(_adv, _sh[1], 10) * cc.FIT <= 60 and _sh[2] == "S...",
      "curseforge: an invented name is shortened with ... only where it doesn't fit, as the game shortened the real one: %s"
      % _sh)
_players = {"g1": {"role": "TANK", "places": [{"kind": "whole", "width": 80, "size": 10}]},
            "g2": {"role": "HEALER", "places": [{"kind": "whole", "width": 120, "size": 10},
                                                {"kind": "short", "width": 30, "size": 10}]},
            "g3": {"role": None, "places": [{"kind": "first", "width": 30, "size": 10},
                                            {"kind": "last", "width": 50, "size": 10}]},
            "g4": {"role": "DAMAGER", "places": [{"kind": "whole", "width": 5, "size": 10}]}}
_names = cc.pick_names(_players, _adv)
_fits = lambda key: all(cc.text_width(_adv, cc.stripe_text(_adv, _names[key], pl), pl["size"]) * cc.FIT <= pl["width"]
                        for pl in _players[key]["places"])
check(all(_fits(k) for k in ("g1", "g2", "g3")),
      "curseforge: every invented name fits each place it covers: %s" % _names)
check(_names["g1"][0] in cc.FIRST_NAMES["TANK"] and _names["g2"][0] in cc.FIRST_NAMES["HEALER"],
      "curseforge: a tank and a healer get a first name of their role where one fits: %s" % _names)
check(len({n[0] for n in _names.values()}) == 4 and len({n[1] for n in _names.values()}) == 4,
      "curseforge: no invented first or last name twice in a run: %s" % _names)
_w2 = cc.text_width(_adv, " ".join(_names["g2"]), 10) * cc.FIT / 120
_better = [(f, l) for f in cc.FIRST_NAMES["HEALER"] for l in cc.LAST_NAMES
           if f not in (_names["g1"][0], _names["g3"][0], _names["g4"][0])
           and l not in (_names["g1"][1], _names["g3"][1], _names["g4"][1])
           and _w2 < cc.text_width(_adv, f + " " + l, 10) * cc.FIT / 120 <= 1]
check(_w2 <= 1 and _better == [] or _w2 > 0.85,
      "curseforge: the name picked fills its place as far as the lists allow: %.2f" % _w2)
check(cc.stripe_text(_adv, _names["g2"], {"kind": "short", "width": 30, "size": 10}).endswith("...")
      and cc.stripe_text(_adv, ("Healy", "Plz"), {"kind": "last", "width": 99, "size": 10}) == "Plz",
      "curseforge: a shortened place shows the invented name shortened, a wrapped name's part shows that part")
check(_names["g4"] and not _fits("g4"),
      "curseforge: a place no name fits still gets the narrowest name, never none: %s" % (_names["g4"],))

# where the self test saved a name, on the cut screenshot: at the Mac notch scale (PR 320) and a plain one
_hdr = {"uiSize": "1856 x 1166"}
_scr = {"rect": [100, 200, 500, 600], "names": [{"guid": "G1", "role": "TANK", "who": "Borin Stonehand", "kind": "whole",
                                                 "rect": [120, 560, 220, 575], "size": 12}]}
_np = cc.name_places(_hdr, _scr, (3456, 2234))
_k = min(3456 / 1856, 2234 / 1166)
check(len(_np) == 1 and abs(_np[0]["box"][0] - 20 * _k) <= 1 and abs(_np[0]["box"][1] - 25 * _k) <= 1
      and abs(_np[0]["box"][2] - 120 * _k) <= 1 and abs(_np[0]["box"][3] - 40 * _k) <= 1
      and abs(_np[0]["size"] - 12 * _k) < 0.01 and _np[0]["guid"] == "G1",
      "curseforge: a saved name lands on its place in the cut screenshot of a notch Mac, the same scale as the crop: %s"
      % _np)
_np2 = cc.name_places({"uiSize": "1600 x 900"}, dict(_scr, names={1: _scr["names"][0]}), (1600, 900))
check(_np2[0]["box"] == (20, 25, 120, 40),
      "curseforge: and on a screenshot the UI's own size, read from the saved table as the game writes it: %s" % _np2)
check(cc.shown_size((1440, 380)) == (0.5, (720, 190)) and cc.shown_size((300, 200)) == (1.0, (300, 200)),
      "curseforge: a screenshot is shown at its size or smaller to fit the card, never larger")

with tempfile.TemporaryDirectory() as _d:
    _shot = os.path.join(_d, "s.png")
    open(_shot, "wb").close()
    _t, _m = cc.plan(GALLERY, {"Talent window": _shot}, {}, only=["images/04-talents.png"],
                     marks={"Talent window": {"names": [], "saved": True, "unplaced": ["Borin Stonehand"]}})
    check(_t == [] and "couldn't place: Borin Stonehand" in _m[0][1],
          "curseforge: a screen with a name the self test couldn't place makes no card: %s" % _m)
    _t, _m = cc.plan(GALLERY, {"Talent window": _shot}, {}, only=["images/04-talents.png"],
                     marks={"Talent window": {"names": [], "saved": False, "unplaced": []}})
    check(_t == [] and "saved no name places" in _m[0][1],
          "curseforge: a run from before the name places makes no card: %s" % _m)
    _who = next(g for g in GALLERY if g["file"] == "images/04-talents.png")
    _bad = next(g for g in GALLERY if g["file"] == "images/07-badges.png")
    _mk = {"Talent window": {"saved": True, "unplaced": [], "names": [
               {"guid": "G1", "role": "TANK", "who": "Borin Stonehand", "kind": "whole", "box": (10, 10, 150, 30), "size": 14},
               {"guid": "G2", "role": "HEALER", "who": "Cira Dawnwhisper", "kind": "first", "box": (300, 40, 360, 60), "size": 14},
               {"guid": "G2", "role": "HEALER", "who": "Cira Dawnwhisper", "kind": "last", "box": (4, 64, 120, 84), "size": 14}]},
           "Group frames": {"saved": True, "unplaced": [], "names": [
               {"guid": "G1", "role": "TANK", "who": "Borin Stonehand", "kind": "short", "box": (30, 5, 100, 20), "size": 10},
               {"guid": "G2", "role": "HEALER", "who": "Cira", "kind": "first", "box": (30, 50, 70, 65), "size": 10}]}}
    _jobs = cc.card_jobs([(_who, _shot), (_bad, _shot)], _mk, _adv, sizes={_shot: (800, 300)})
    _st = {g["file"]: st for g, _, _, st, _ in _jobs}
    _one = {s["key"]: s["text"] for s in _st["images/04-talents.png"] if s["key"] == "G1"}["G1"]
    _g2 = [s["text"] for s in _st["images/04-talents.png"] if s["key"] == "G2"]
    _bt = {s["key"]: s["text"] for s in _st["images/07-badges.png"]}
    check(len(_g2) == 2 and _bt["G2"] == _g2[0] and (_bt["G1"] == _one or (_bt["G1"].endswith("...")
                                                                            and _one.startswith(_bt["G1"][:-3]))),
          "curseforge: a player keeps one invented name on every card of the run, its parts where the line wrapped "
          "and shortened where the game shortened: %s %s" % (_st, _bt))
    check(all(s["text"] not in ("Borin Stonehand", "Cira Dawnwhisper", "Cira") for st in _st.values() for s in st),
          "curseforge: no stripe says a real name")
    _k = cc.shown_size((800, 300))[0]
    check(_st["images/04-talents.png"][0]["box"] == tuple(v * _k for v in (10, 10, 150, 30))
          and {sz for _, _, _, _, sz in _jobs} == {round(14 * _k), round(10 * _k)},
          "curseforge: the stripes sit on the names as the screenshot is shown, one font size per card from its names")
    _ox, _oy = cc.shot_origin(cc.shown_size((800, 300))[1])
    _hj = cc.card_jobs([(_who, _shot)], _mk, _adv, hides=[(_ox + 50, _oy + 100, 80, 20, "Borin Stonehand"),
                                                         (_ox + 5, _oy + 5, 40, 20, "Someone Else")],
                       sizes={_shot: (800, 300)})
    _hs = _hj[0][3]
    check(len(_hs) == 5 and _hs[3]["key"] == "G1" and _hs[3]["text"] == _hs[0]["text"]
          and _hs[3]["box"] == (50, 100, 130, 120) and _hs[4]["key"] == "hide:Someone Else",
          "curseforge: --hide adds a stripe on the finished card's pixels, the same invented name for a player the run "
          "knows: %s" % _hs)
    _html = cc.card_html(_who["card"], _shot, "/x/common.css", _jobs[0][2], _st["images/04-talents.png"], 13)
    check(_html.count('class="stripe"') == 3 and "#ffec3c" in _html and "font-weight:700" in _html
          and "font-size:13px" in _html and all(w not in _html.split("<body>")[0].split(".stripe{")[1]
                                               for w in ("transform", "letter-spacing", "font-stretch", "scale"))
          and "clip-path:polygon(" in _html,
          "curseforge: the stripes are drawn in the card's font at one size, never stretched or squeezed, ragged edges")
check([cc.parse_hide("1,2,30,4,Borin Stonehand")] == [(1.0, 2.0, 30.0, 4.0, "Borin Stonehand")],
      "curseforge: --hide X,Y,W,H,WHO")
for _bad_hide in ("1,2,3", "1,2,0,4,X", "a,b,c,d,X", "1,2,3,4,"):
    check(_refused(cc.parse_hide, _bad_hide), "curseforge: --hide %r is refused" % _bad_hide)
with _cl.redirect_stdout(io.StringIO()):
    _rc = cc.main(["--hide", "1,2,30,4,Borin Stonehand"])
check(_rc == 2, "curseforge: --hide without --only one card is refused")

# --- After the review (6 Dec 2026) --------------------------------------------------------------------------------
check(cp.file_version({"displayName": "0.5-alpha-forever"}) == "0.5-alpha"
      and cp.file_version({"displayName": "", "fileName": "AllSet-157-beta-forever.zip"}) == "157-beta"
      and cp.file_version({"fileName": "AllSet-160-forever.zip"}) == "160"
      and cp.file_version({"displayName": "something else"}) is None,
      "curseforge: a file's version from its display name or file name, with or without AllSet- and -forever")
_files = {"files": [{"displayName": "160-beta-forever", "status": 5}, {"displayName": "159-beta-forever", "status": 7},
                    {"displayName": "158-beta-forever", "status": 4}, {"displayName": "150-forever", "status": 4},
                    {"displayName": "0.5-alpha-forever", "status": 8}]}
check(cp.live_versions(_files) == ["158-beta", "150"] and cp.deployed_version(_files) == "158-beta",
      "curseforge: rejected (5), deleted (7) and archived (8) files are not on CurseForge; every other one is")
_p, _n = cp.ready("150", live=_files)
check(not any("already" in p for p in _p) and any(n.startswith("Already uploaded: 150") for n in _n),
      "curseforge: a version already on CurseForge (an older one too) is a note, so a run cut off after the upload "
      "can still bring the page in step: %s %s" % (_p, _n))
_alone = cp.diff(dict(PAGE, unlisted=True), GALLERY[:1], DESCRIPTION, dict(_same, unlisted=False, allowComments=False))
_md = cp.diff_markdown(_alone)
check([c["note"] for c in _alone] == ["left alone", "left alone"]
      and _md.startswith("The live page matches the repo.\n\nLeft alone (only when Holger says): General: Allow "
                         "Comments is false here, true in page.json"),
      "curseforge: Unlisted and comments that differ are listed apart, never as a change to approve: %r" % _md)
_unk = cp.diff(PAGE, GALLERY[:1], DESCRIPTION, dict(_same, defaultRelations=[{"slug": None, "type": None, "raw": {"id": 9}}]))
check(len(_unk) == 1 and "can't read" in _unk[0]["note"],
      "curseforge: relations read_live.js can't read stop the diff instead of being changed: %s" % _unk)
check(cp.md_blocks("One line\nand its next line.\n\n> A *quote* with __bold__ and <https://x.example>\n\n- item\n  goes on")
      == ["One line and its next line.", "A quote with bold and https://x.example", "item goes on"],
      "curseforge: a paragraph's lines join, quotes, emphasis and autolinks read as their words")
check(cp.md_blocks("`a_b_c` and *x* and 2*3*4") == ["a_b_c and x and 2*3*4"],
      "curseforge: emphasis markers inside code or between digits stay")
check(cp.game_version("## Interface: 16001\n") == "1.60.1" and cp.game_version("## Interface: 16100") == "1.61.0"
      and cp.game_version("no") is None,
      "curseforge: the game version a file should get, from ## Interface")
import hashlib as _hl
_payload = {"summary": "Ünïcode – ‘quotes’", "n": [1, 1.5, None, True]}
_body = json.dumps(_payload, ensure_ascii=False, separators=(",", ":"))
_good = json.dumps({"payload": _payload, "sha256": _hl.sha256(_body.encode("utf-8")).hexdigest()}, indent=2)
check(cp.live_check(_good) == _payload, "curseforge: live.json whose sha256 matches is read, spaces don't matter")
for _bad in (_good.replace("quotes", "qoutes"), json.dumps(_payload)):
    check(_refused(cp.live_check, _bad), "curseforge: a changed or unsigned live.json is refused")
with tempfile.TemporaryDirectory() as _d:
    _live = os.path.join(_d, "live.json")
    with open(_live, "w") as _f:
        _f.write(_good.replace("quotes", "qoutes"))
    _out = io.StringIO()
    with _cl.redirect_stdout(_out):
        _rc = cp.main(["diff", _live])
    check(_rc == 2 and "sha256" in _out.getvalue(), "curseforge: diff refuses a live.json that changed on the way")
    with _cl.redirect_stdout(io.StringIO()):
        check(cp.main(["check"]) == 0 and cp.main(["ready", "nope"]) == 1,
              "curseforge: check exits 0 on the repo, ready 1 on a version that isn't one")
check(cc.parse_shot("chat=/tmp/a.png") == ("chat", "/tmp/a.png", None)
      and cc.parse_shot("chat=C:/x.png:10,20,300,80") == ("chat", "C:/x.png", (10, 20, 300, 80)),
      "curseforge: a hand-taken shot with or without the box to cut")
for _bad in ("chat", "chat=/a.png:300,20,10,80"):
    check(_refused(cc.parse_shot, _bad), "curseforge: a --shot without = or with a box the wrong way round is refused",
          _bad)
with tempfile.TemporaryDirectory() as _d:
    _saved = os.path.join(_d, "AllSet-Tests.lua")
    with open(_saved, "w") as _f:
        _f.write(saved_variables_text({"AllSetTests": {
            "header": {"date": "2026-12-06 20:15:00", "started": 1000000, "uiSize": "1600 x 900"},
            "screens": [{"name": "Details panel", "shot": 1, "at": 1000004, "rect": [1, 1, 2, 2]},
                        {"name": "Bag window", "shot": 2, "at": 1000030, "rect": [1, 1, 2, 2]}]}}))
    check(cc.needed(_saved, ["WoWScrnShot_120626_201504.jpg", "WoWScrnShot_120526_101504.jpg", "notes.txt",
                             "WoWScrnShot_120626_201530.jpg", ""])
          == ["WoWScrnShot_120626_201504.jpg", "WoWScrnShot_120626_201530.jpg"],
          "curseforge: only the screenshots the run took are staged, by their time")
    check(cc.needed(_saved, ["WoWScrnShot_120626_201504.jpg", "WoWScrnShot_120626_201530.jpg"], {"Bag window"})
          == ["WoWScrnShot_120626_201530.jpg"],
          "curseforge: with the cards' screens named, only their screenshots are staged, not the run's 80 others")

# The self test the deployment asks for: run on the version's code (Holger, 7 Dec 2026). The number decides, so a run on
# 193-alpha counts for 193, promoted from it; another number, or no run, doesn't
with tempfile.TemporaryDirectory() as _d:
    _saved = os.path.join(_d, "AllSet-Tests.lua")
    with open(_saved, "w") as _f:
        _f.write(saved_variables_text({"AllSetTests": {
            "header": {"allset": "193-alpha", "date": "2026-12-07 15:10:00"}, "screens": []}}))
    _ok = [cc.played(_saved, v)[0] for v in ("193-alpha", "193", "194-alpha", "192", "0.193-alpha")]
    check(_ok == [True, True, False, False, False],
          "curseforge: a self test on 193-alpha counts for 193-alpha and 193, not another number: %s" % _ok)
    check("not on 194-alpha's code" in cc.played(_saved, "194-alpha")[1]
          and "193-alpha" in cc.played(_saved, "194-alpha")[1],
          "curseforge: a self test on another version says which version it ran on: %s" % cc.played(_saved, "194-alpha")[1])
    with _cl.redirect_stdout(io.StringIO()):
        _codes = (cc.main(["--played", _saved, "193"]), cc.main(["--played", _saved, "194-alpha"]))
    check(_codes == (0, 1),
          "curseforge: --played exits 0 for the version's code, 1 otherwise")
    with open(_saved, "w") as _f:
        _f.write(saved_variables_text({"Other": {}}))
    check(cc.played(_saved, "193-alpha")[0] is False and "no self test run" in cc.played(_saved, "193-alpha")[1],
          "curseforge: no self test run in the saved variables is refused")

# read_live.js turns the console's relation type numbers (seen 6 Dec 2026: Pawn and Questie as 2) into the names
# page.json uses, so the diff compares them instead of stopping
with open(os.path.join(REPO, "curseforge", "read_live.js"), encoding="utf-8") as _f:
    _js = _f.read()
_m = re.search(r"const relationType = \{([^}]*)\}", _js)
_js_types = dict(re.findall(r"(\d+): \"(\w+)\"", _m.group(1))) if _m else {}
check(_js_types.get("2") == "optionalDependency" and _js_types.get("3") == "requiredDependency"
      and set(cp.RELATION_TYPES) <= set(_js_types.values()),
      "curseforge: read_live.js names every relation type page.json can use, 2 as optionalDependency: %s" % _js_types)

# --- Gallery order (Holger, 7 Dec 2026: "gallery order is your responsibility") ------------------------------------
_ga = [{"file": "images/a.png", "liveId": 1, "title": "A", "description": "a"},
       {"file": "images/b.png", "liveId": 2, "title": "B", "description": "b"},
       {"file": "images/c.png", "liveId": 3, "title": "C", "description": "c"}]
_lv = lambda ids: {"gallery": [{"id": i, "title": "ABC"[i - 1], "description": "abc"[i - 1], "featured": False}
                               for i in ids]}
_o = [c for c in cp.diff(PAGE, _ga, DESCRIPTION, _lv([1, 3, 2])) if (c.get("note") or "").startswith("order")]
_ok = [c for c in cp.diff(PAGE, _ga, DESCRIPTION, _lv([1, 2, 3])) if (c.get("note") or "").startswith("order")]
check(len(_o) == 1 and _o[0]["live"] == ["images/a.png", "images/c.png", "images/b.png"]
      and _o[0]["repo"] == ["images/a.png", "images/b.png", "images/c.png"] and "Reorder gallery" in _o[0]["note"]
      and _ok == [],
      "curseforge: a gallery in another order than gallery.json's is a change in the diff, with where to fix it: %s" % _o)

# --- The deploy skill's start (Holger, 8 Dec 2026: his part checked at once, then unattended) ----------------------
_tags = ["228-alpha", "229-alpha", "0.130-alpha", "other"]
check(cp.start_version(_tags, "229", "stable") == ("229-alpha", "229", None)
      and cp.start_version(_tags, "229", "alpha") == ("229-alpha", "229-alpha", None)
      and cp.start_version(_tags + ["229"], "229", "stable") == ("229-alpha", "229", None),
      "curseforge: deploy 229 as stable releases 229 from 229-alpha, as alpha 229-alpha itself, and a 229 tagged "
      "already is no problem")
check(cp.start_version(_tags, "228", "stable") == ("228-alpha", "228", None),
      "curseforge: deploy 228 as stable goes on with 229-alpha out (Holger, 12 Dec 2026: any alpha can go to stable)")
_bad = [cp.start_version(_tags, "231", "alpha")[2],
        cp.start_version(_tags, "229", "beta")[2], cp.start_version(_tags, "latest", "stable")[2]]
check("no version 231-alpha" in _bad[0] and "Which version" in _bad[1] and "Which version" in _bad[2],
      "curseforge: a version without a tag, a beta and no number are each refused: %s" % _bad)
with open(os.path.join(REPO, ".claude", "settings.json"), encoding="utf-8") as _f:
    _settings = _f.read()
check(cp.merge_rule_problem(_settings) is None,
      "curseforge: .claude/settings.json allows the repo's merge call, so auto mode doesn't stop a merge")
_mr = [cp.merge_rule_problem(None), cp.merge_rule_problem("{"), cp.merge_rule_problem('{"permissions": {"allow": []}}')]
check(all(_mr) and "isn't on main" in _mr[0] and "isn't JSON" in _mr[1] and "doesn't allow" in _mr[2],
      "curseforge: no settings file, a broken one and one without the merge rule are each missing: %s" % _mr)
_key = [cp.upload_key([{"id": 3, "step": "failure", "log": "::error::\"x\" is not a version"},
                       {"id": 2, "step": "success"}]),
        cp.upload_key([{"id": 3, "step": "failure", "log": "::error::" + cp.KEY_MISSING + ", so nothing"},
                       {"id": 2, "step": "success"}]),
        cp.upload_key([]), cp.upload_key([{"id": 4, "step": "skipped"}])]
check(_key[0] == (True, "Upload key: run 2 got past the CF_API_KEY step.") and _key[1][0] is False
      and "run 3" in _key[1][1] and "Secrets and variables" in _key[1][1]
      and _key[2] == _key[3] == (True, "Upload key: no upload run ever failed on it."),
      "curseforge: the upload key is there when the newest telling run got past its step, missing when that run "
      "failed on it, and a failure on the version says nothing about the key: %s" % _key)


def _api(path, raw=False):
    if path.endswith("runs?status=completed&per_page=10"):
        return {"workflow_runs": [{"id": 9}, {"id": 8}]}
    if path.endswith("/runs/9/jobs"):
        return {"jobs": [{"id": 90, "steps": [{"name": "Set up job", "conclusion": "success"},
                                              {"name": cp.KEY_STEP, "conclusion": "failure"}]}]}
    if path.endswith("/runs/8/jobs"):
        return {"jobs": [{"id": 80, "steps": [{"name": cp.KEY_STEP, "conclusion": "success"}]}]}
    if path.endswith("/jobs/90/logs") and raw:
        return "##[error]" + cp.KEY_MISSING
    raise AssertionError(path)


_runs = cp.upload_runs(_api)
check(_runs == [{"id": 9, "step": "failure", "log": "##[error]" + cp.KEY_MISSING},
                {"id": 8, "step": "success", "log": None}] and cp.upload_key(_runs)[0] is False,
      "curseforge: the upload runs are read newest first, the key step's conclusion and, when it failed, its log: %s"
      % _runs)
_pf = cp.preflight("229", "stable", _tags, _settings, [{"id": 2, "step": "success"}])
check(_pf == (["Version: 229-alpha played, 229 to release.", "Merging: the repo's merge rule is on main.",
               "Upload key: run 2 got past the CF_API_KEY step."], False)
      and cp.preflight("229", "stable", _tags + ["229"], _settings, [])[0][0].endswith("(tagged already: no promotion).")
      and cp.preflight("228", "stable", _tags, None, [])[1] is True,
      "curseforge: the start's lines name the version, the merge rule and the upload key, and anything missing "
      "makes it ask: %s" % (_pf,))
