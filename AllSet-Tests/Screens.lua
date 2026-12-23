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
-- when the self test asks), "mail" (unread mail or a full inbox, so your envelope shows). mouse: "hover" or "click",
-- a window's places as met (Holger, 8 Dec 2026: states are met, not staged): none met this run (empty bags, no
-- clickable row) is said, not a Fail. visual: the screens of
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
    { name = "Details panel", step = "Details panel",
      visual = { "party-details-own", "solo-details-plain", "pawn-details-own", "details-weapon-poison" } },
    { name = "Details panel hover", mouse = "hover", step = "Details panel",
      visual = { "tooltip-slot-head-new", "tooltip-slot-ranged-cant-use", "tooltip-slot-finger-no-durability",
                 "tooltip-slot-finger-pawn", "tooltip-slot-off-hand-upgrade", "tooltip-slot-ranged-relic" } },
    { name = "Details panel click", mouse = "click", step = "Details panel", visual = {} },
    { name = "Repair hammer", step = "Repair hammer", needs = "worn", visual = { "details-repair-hammers" } },
    { name = "Readiness repair line", step = "Readiness repair line", needs = "worn", visual = {} },
    { name = "Bag window", step = "Bag window", visual = { "party-bag-window-bags", "party-bag-window-reagent-bag" } },
    { name = "Bag window hover", mouse = "hover", step = "Bag window", visual = {} },
    { name = "Talent window", step = "Talent window",
      visual = { "party-talent-window", "party-talent-window-low-level" } },
    { name = "Talent window hover", mouse = "hover", step = "Talent window", visual = {} },
    { name = "Other player's panel", step = "Other players' panels", needs = "party",
      visual = { "party-details-borin", "party-details-cira", "party-details-dax", "party-details-eli",
                 "simulated-details-maelwyn" } },
    { name = "Other player's panel hover", mouse = "hover", step = "Other players' panels", needs = "party",
      visual = { "tooltip-addons", "tooltip-bags", "tooltip-bags-on-its-way", "tooltip-buff-food", "tooltip-framerate",
                 "tooltip-health-potions", "tooltip-network", "tooltip-reagent-bag", "tooltip-side-tab",
                 "tooltip-slot-chest", "tooltip-slot-legs", "tooltip-spells-to-learn", "tooltip-weapon-skills",
                 "tooltip-durability", "tooltip-fit", "details-pointer-row", "details-pointer-tab",
                 "tooltip-details-no-allset" } },
    { name = "Readiness hover", step = "Readiness hover", visual = { "tooltip-readiness" } },
    { name = "Experience hover", step = "Experience hover", visual = { "tooltip-experience", "tooltip-experience-max" } },
    { name = "Location hover", step = "Location hover",
      visual = { "tooltip-location-ready", "tooltip-location-cooldown" } },
    { name = "Mail hover", step = "Mail hover", needs = "mail", visual = { "tooltip-mail-unread", "tooltip-mail-full" } },
    { name = "Quest log hover", step = "Quest log hover", visual = { "tooltip-quest-log" } },
    { name = "Party panel", step = "Party panel", visual = { "party-panel", "party-panel-three",
                                                                "solo-party-panel", "simulated-party-panel" } },
    { name = "Party panel hover", mouse = "hover", step = "Party panel", visual = { "tooltip-party-others",
                                                                                       "tooltip-weapon-poison",
                                                                                       "tooltip-party-header",
                                                                                       "party-panel-pointer-bags",
                                                                                       "tooltip-party-no-allset",
                                                                                       "party-panel-pointer-no-allset" } },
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
    { name = "Panels overlapping", step = "Panels overlapping", visual = { "panels-overlap" } },
    { name = "Panels overlapping, party panel in front", step = "Panels overlapping",
      visual = { "panels-overlap-party-front" } },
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

-- The screens of tests/visual.py the self test leaves out, and why
Tests.SCREENS_LEFT_OUT = {
    ["raid-group-frames"] = "raids are not supported",
    ["raid-details-own"] = "raids are not supported",
    ["selftest-results"] = "the self test's own window, opened once the run is over",
}

-- What a screen that wasn't taken needed, in the run's last lines
Tests.SCREEN_NEEDS = {
    party = "needs a party member with AllSet",
    groupFrames = "needs a real group",
    character = "needs the character window open (C) when the self test asks",
    mail = "needs unread mail or a full inbox",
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
