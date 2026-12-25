-- Layer: tools
-- The screen list (Holger, 8 Dec 2026: "selftest only makes the screenshots - all of them. then you do the visual
-- design review on the screenshots"): every screen AllSet draws, each with the self test's step that takes its
-- screenshot and what it needs, or why the self test leaves it out. One list for the self test (SelfTest.lua walks it
-- and names in its last lines every screen it didn't take and why), the visual tests (tests/visual.py: every screen
-- they draw is on it, and the fake run takes each) and the CurseForge gallery (every card's screen is on it).
-- A screen's name is the name its screenshots carry in the saved run. A "hover" or "click" screen is every place of
-- that window that takes the mouse, one screenshot per kind of place and state (SelfTest.lua, MouseShots).
local _, ns = ...
local Tests = ns.Tests

-- needs: nil (alone is enough), "party" (a party member with AllSet: alone, the simulated party is one), "groupFrames"
-- (a real group: the game's group frames, which the simulated party doesn't have), "character" (you open the character window
-- when the self test asks). mouse: "hover" or "click", a window's places as met (Holger, 8 Dec 2026: states are met,
-- not staged): none met this run (empty bags, no clickable row) is said, not a Fail. visual: the screens of
-- tests/visual.py (tests/visual/golden) this one shows in the game.
Tests.SCREENS = {
    { name = "Group frames", step = "Badges", needs = "groupFrames", visual = { "party-group-frames" } },
    { name = "Minimap button", step = "Minimap button", visual = { "minimap-button" } },
    { name = "Add-on menu hover", step = "Add-on menu hover", visual = { "tooltip-addon-menu" } },
    { name = "Minimap button hover", mouse = "hover", step = "Minimap button", visual = { "tooltip-minimap-button" } },
    { name = "Character window", step = "Character window", needs = "character", visual = { "character-window" } },
    { name = "Character window hover", mouse = "hover", step = "Character window", needs = "character", visual = {} },
    { name = "Character window click", mouse = "click", step = "Character window", needs = "character",
      visual = { "character-window-open" } },
    { name = "Bag window", step = "Bag window", visual = {} },
    { name = "Bag window hover", mouse = "hover", step = "Bag window", visual = {} },
    { name = "Talent window", step = "Talent window",
      visual = { "party-talent-window", "party-talent-window-low-level" } },
    { name = "Talent window hover", mouse = "hover", step = "Talent window", visual = {} },
    { name = "Repair hammer", step = "Repair hammer", needs = "worn", visual = { "party-panel-repair-hammers" } },
    { name = "Readiness repair line", step = "Readiness repair line", needs = "worn", visual = {} },
    { name = "Party panel, your header's hover", step = "Party panel header hover",
      visual = { "tooltip-party-header-max" } },
    { name = "Party panel", step = "Party panel", visual = { "party-panel", "party-panel-three", "party-panel-pawn",
                                                                "solo-party-panel", "simulated-party-panel" } },
    { name = "Party panel hover", mouse = "hover", step = "Party panel",
      visual = { "tooltip-party-others", "tooltip-weapon-poison", "tooltip-party-header", "party-panel-pointer-bags",
                 "tooltip-party-no-allset", "party-panel-pointer-no-allset", "tooltip-addons", "tooltip-framerate",
                 "tooltip-network", "tooltip-bags", "tooltip-bags-on-its-way", "tooltip-weapon-skills",
                 "tooltip-spells-to-learn", "tooltip-buff-food", "tooltip-health-potions", "tooltip-durability",
                 "tooltip-fit", "tooltip-slot-chest", "tooltip-slot-legs", "tooltip-slot-head-new",
                 "tooltip-slot-ranged-cant-use", "tooltip-slot-finger-no-durability", "tooltip-slot-finger-pawn",
                 "tooltip-slot-off-hand-upgrade", "tooltip-slot-ranged-relic" } },
    -- the whisper invite (16 Dec 2026): "No AllSet" lit in a column of a player without AllSet, its hover, the click
    { name = "Whisper invite", step = "Whisper invite", needs = "party", visual = {} },
    { name = "Party panel, a quest pointed", step = "Party panel quest pointed", needs = "partyQuest", visual = { "party-panel-pointed" } },
    -- the categories folded (13 Dec 2026): lamps and the Quests' lamp (20 Dec 2026), a lamp's hover, the Quests lamp's
    { name = "Party panel, folded", step = "Party panel folded", visual = { "party-panel-folded" } },
    { name = "Party panel, a lamp's hover", step = "Party panel folded", visual = { "tooltip-party-lamp" } },
    { name = "Party panel, the folded Quests' hover", step = "Party panel folded",
      visual = { "tooltip-party-quest-log" } },
    -- the quest sections folded into their counts, a count's hover (23 Dec 2026)
    { name = "Party panel, quest sections folded", step = "Party panel quest sections",
      visual = { "party-panel-sections" } },
    { name = "Party panel, a folded section's hover", step = "Party panel quest sections", needs = "partyQuest",
      visual = { "tooltip-party-section" } },
    -- an offline player's column (20 Dec 2026), one without AllSet (23 Dec 2026), special bags (20 Dec 2026)
    { name = "Party panel, an offline player", step = "Party panel offline", needs = "offline",
      visual = { "party-panel-offline" } },
    { name = "Party panel, a player without AllSet", step = "Party panel without AllSet", needs = "missing", visual = {} },
    { name = "Bag window, special bags", step = "Party panel special bags", needs = "specialBag",
      visual = { "party-bag-window-special" } },
    { name = "Party panel, the Bags hover with special bags", step = "Party panel special bags", needs = "specialBag",
      visual = { "tooltip-party-bags-special" } },
    -- the quest panel (11 Dec 2026): a quest line clicked, your own quest and a party member's
    { name = "Quest panel, your quest", step = "Quest panel", needs = "quest",
      visual = { "quest-panel-own", "party-panel-quest-lit" } },
    { name = "Quest panel, another's quest", step = "Quest panel", needs = "questOther",
      visual = { "quest-panel-other", "quest-panel-checking" } },
    { name = "Quest panel click", mouse = "click", step = "Quest panel", visual = {} },
    { name = "Party panel, quest filter", step = "Party panel quest filter",
      visual = { "party-panel-filter", "party-panel-filter-hidden" } },
    -- the View menu (13 Dec 2026): Expand all, Collapse all
    { name = "Party panel, View menu", step = "Party panel View menu", visual = { "party-panel-view-menu" } },
    { name = "Party panel click", mouse = "click", step = "Party panel", visual = {} },
    { name = "Party panel moving", step = "Party panel motion", visual = {} },
    { name = "Party panel settled", step = "Party panel motion", visual = {} },
    -- the AllSet window's Dungeons tab (20 Dec 2026): the header, the bands, the tiles, the side panel with the dungeon
    -- selected (23 Dec 2026), a boss open, a drop's hover, a quest in the quest panel; a band folded; the side tabs
    -- (the Details tab is the party panel's screens)
    { name = "Dungeons tab", step = "Dungeons tab",
      visual = { "dungeon-panel", "dungeon-panel-three", "solo-dungeon-panel" } },
    { name = "Dungeons tab click", mouse = "click", step = "Dungeons tab", visual = {} },
    { name = "Dungeons tab, a boss open", step = "Dungeons tab boss", visual = { "dungeon-boss" } },
    { name = "Boss window hover", mouse = "hover", step = "Dungeons tab boss", visual = {} },
    { name = "Boss window, a large boss", step = "Boss window models", visual = { "dungeon-boss-scrolls" } },
    { name = "Boss window, a small boss", step = "Boss window models", visual = {} },
    { name = "Boss window, a pair", step = "Boss window models", visual = {} },
    { name = "Dungeons tab, a quest open", step = "Dungeons tab quest", visual = { "dungeon-quest" } },
    { name = "Dungeons tab folded", step = "Dungeons tab folded", visual = { "dungeon-panel-folded" } },
    { name = "Dungeons tab, View menu", step = "Dungeons tab View menu", visual = { "dungeon-panel-view-menu" } },
    { name = "Changelog window", step = "Changelog window", visual = { "changelog" } },
    { name = "Changelog window, scrolled", step = "Changelog scrolled", visual = { "changelog-scrolls" } },
    { name = "Changelog window, summary", step = "Changelog summary", visual = { "changelog-summary" } },
    { name = "Changelog window, every change", step = "Changelog every change", visual = { "changelog-every-change" } },
}

-- The old details panel's own pictures (it goes, its pictures and this list with it, 25 Dec 2026)
local OLD_PANEL = "the old details panel, which no player can open any more"
-- The screens of tests/visual.py the self test leaves out, and why
Tests.SCREENS_LEFT_OUT = {
    ["raid-group-frames"] = "raids are not supported",
    ["selftest-results"] = "the self test's own window, opened once the run is over",
    ["party-details-own"] = OLD_PANEL,
    ["party-details-borin"] = OLD_PANEL,
    ["party-details-cira"] = OLD_PANEL,
    ["party-details-dax"] = OLD_PANEL,
    ["party-details-eli"] = OLD_PANEL,
    ["solo-details-plain"] = OLD_PANEL,
    ["pawn-details-own"] = OLD_PANEL,
    ["details-weapon-poison"] = OLD_PANEL,
    ["details-repair-hammers"] = OLD_PANEL,
    ["simulated-details-maelwyn"] = OLD_PANEL,
    ["raid-details-own"] = OLD_PANEL,
    ["details-pointer-row"] = OLD_PANEL,
    ["details-pointer-tab"] = OLD_PANEL,
    ["panels-overlap"] = OLD_PANEL,
    ["panels-overlap-party-front"] = OLD_PANEL,
    ["party-bag-window-reagent-bag"] = OLD_PANEL,
    ["tooltip-reagent-bag"] = OLD_PANEL,
    ["tooltip-readiness"] = OLD_PANEL,
    ["tooltip-experience"] = OLD_PANEL,
    ["tooltip-experience-max"] = OLD_PANEL,
    ["tooltip-location-ready"] = OLD_PANEL,
    ["tooltip-location-cooldown"] = OLD_PANEL,
    ["tooltip-mail-unread"] = OLD_PANEL,
    ["tooltip-mail-full"] = OLD_PANEL,
    ["tooltip-quest-log"] = OLD_PANEL,
    ["tooltip-side-tab"] = OLD_PANEL,
    ["tooltip-details-no-allset"] = OLD_PANEL,
}

-- What a screen that wasn't taken needed, in the run's last lines
Tests.SCREEN_NEEDS = {
    party = "needs a party member with AllSet",
    groupFrames = "needs a real group",
    character = "needs the character window open (C) when the self test asks",
    worn = "needs an item of yours or your party's below 50% durability",
    quest = "needs a quest in your log",
    questOther = "needs a quest in a party member's log and not in yours",
    partyQuest = "needs a quest on the party panel",
    offline = "needs a party member who is offline",
    missing = "needs a party member without AllSet",
    specialBag = "needs a player with a special bag (a Reagent Bag, a quiver ...)",
    hover = "nothing on it with a tooltip this run",
    click = "nothing on it to click this run",
}

-- The states a run can meet, in the words of its last lines: whose panel (the badge's look, Rules.lua's PR.Look) and
-- each grade a row or slot is drawn in (Grades.lua)
Tests.OWNER_STATES = { own = "yours", installed = "has AllSet", missing = "no AllSet",
                       offline = "offline", checking = "not known yet", party = "the party's" }
Tests.OWNER_ORDER = { "own", "installed", "missing", "offline", "checking" }
Tests.GRADE_STATES = { "good", "warn", "bad", "plain" }
