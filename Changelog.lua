-- Layer: presentation
-- AllSet: the changelog, newest version first, for the changelog window. Written by
-- scripts/release_notes.py from CHANGELOG.md with every release; don't edit it by hand.
-- PR.CHANGELOG = { { version, { { headline ("" without one), text }, ... },
--                    summary = { { headline, text }, ... } (a stable version's, when it has one) }, ... }
local _, ns = ...
local PR = ns.PR

PR.CHANGELOG = {
    { "406-alpha", {
        { "Fit falls evenly as gear gets older.", "An item now stays at 100% Fit for its first few levels and then loses the same amount with every level you gain, instead of losing half of it early on. The same goes for a better item Pawn finds in the bags. Fit turns orange below 80% and red below 55%, so old gear still stands out. Readiness goes up a little, by 2 points at most." },
    } },
    { "405-alpha", {
        { "", "No change for players." },
    } },
    { "404-alpha", {
        { "", "No change for players." },
    } },
    { "403-alpha", {
        { "", "No change for players." },
    } },
    { "402", {
        { "", "The same as 402-alpha, now as a stable version." },
    }, summary = {
        { "Better start levels for 20 dungeons.", "Each is worked out from its bosses' health, damage and helpers, and one level per boss shows everywhere." },
        { "A dungeon dims only when it's too low.", "Its tile goes dim when nobody in your party gets experience from at least half of the kills." },
        { "Hidden quests say so.", "Where your quest filter hides all of a player's quests, the list reads \"6 hidden\". Point at it to see which and why." },
        { "Empty slots count step by step.", "A new equipment slot starts with a fifth of its weight, so leveling up no longer costs many points at once." },
        { "The same Durability for everyone.", "You and your group see your gear's Durability and your readiness in the same color." },
        { "Full item names.", "Hovers show an item with its random suffix and stats, such as \"Curved Dagger of Healing\"." },
        { "One window for every player.", "The old details panel for one player is gone. The Details tab shows the whole party side by side." },
    } },
    { "402-alpha", {
        { "Random suffixes in the bag window.", "An item's hover in the bag window shows it with its full name and stats, such as \"Curved Dagger of Healing\", not only the base item." },
    } },
    { "401-alpha", {
        { "Empty slots count step by step.", "An empty equipment slot starts to count at its level with a fifth of its weight and a fifth more with each level after, not all at once. A character who turns 10 no longer drops many points of readiness overnight." },
    } },
    { "400-alpha", {
        { "", "No change for players." },
    } },
    { "399-alpha", {
        { "", "No change for players." },
    } },
    { "398-alpha", {
        { "", "No change for players." },
    } },
    { "397-alpha", {
        { "Random suffixes on equipment.", "A slot's hover on the Details tab shows an item with its full name and stats, such as \"Barbaric Battle Axe of Healing\", not only the base item." },
    } },
    { "396-alpha", {
        { "Quests your filter hides say so.", "Where the quest filter hides all of a player's quests, the list now reads \"6 hidden\" with a small funnel instead of \"None\". Point at it to see which quests and why, click it to open the filter." },
    } },
    { "395-alpha", {
        { "", "No change for players." },
    } },
    { "394-alpha", {
        { "", "No change for players." },
    } },
    { "393-alpha", {
        { "", "No change for players." },
    } },
    { "392-alpha", {
        { "", "No change for players." },
    } },
    { "391-alpha", {
        { "You and your group see the same Durability.", "Your own gear's Durability is now judged in the 5% steps the others get, so its color and your readiness are the same on your screen and on theirs. Before, one player could be red on their own screen and orange on the leader's. An item's own hover still shows your exact percent." },
    } },
    { "390-alpha", {
        { "", "No change for players." },
    } },
    { "389-alpha", {
        { "Dungeon levels that follow the enemies.", "A dungeon's suggested range now ends at the last level where at least 90% of its enemies still give your party experience. Seven moved: Hall of Thanes up to 20, The Deadmines 23, Shadowfang Keep 24 (front) and 26 (back), The Drowned City and Scarlet Monastery (Cathedral) 46, Sunken Temple 57." },
    } },
    { "388-alpha", {
        { "", "No change for players." },
    } },
    { "387-alpha", {
        { "", "No change for players." },
    } },
    { "386-alpha", {
        { "The changelog window no longer lies through the AllSet window.", "/allset changelog opens it in front, and the one you click last stays in front, like AllSet's other windows." },
    } },
    { "385-alpha", {
        { "A dungeon dims only when it is really too low for your party.", "Its tile on the Dungeons tab goes dim when nobody gets experience from at least half of the kills. That also counts the game's rule that one player more than 12 levels above an enemy stops its experience for the whole group. Until now a dungeon could go dim while most of its enemies still gave experience." },
        { "Two dungeons have corrected levels.", "Alcaz Island Prison starts at 51 instead of 52, and the Scarlet Monastery (Library) goes up to 41 instead of 38." },
    } },
    { "384-alpha", {
        { "New start levels for 20 dungeons.", "AllSet now works out every boss below level 50 from his health, his damage, who fights beside him and what his stuns and fears take from your party. 16 dungeons start at a higher level than before, such as Wailing Caverns at 19 (17 before), Razorfen Kraul at 30 (28) and City of Dalaran at 32 (28), 4 at a lower one, such as The Stockade at 25 (26). A healer's level and gear count more for a dungeon than before, a tank's still the most." },
        { "One level per boss.", "A boss needs the same level in the Dungeons tab's chart, in the order of the bosses and in his own window, and the hardest pull is now the boss who really is the hardest: Mr. Smite in The Deadmines, not Edwin VanCleef." },
    } },
    { "383-alpha", {
        { "Hovers show their words the first time.", "The \"Spells to learn\" hover no longer stays on \"Loading\" until you point at it again, and the class reagent's hover (Ankh, Soul Shard, Rebirth seeds) shows \"Reagent for\" its spell at once." },
    } },
    { "382-alpha", {
        { "", "The old details panel, which showed one player at a time and could no longer be opened, is gone. What it showed is on the Details tab, for the whole party side by side." },
    } },
    { "381-alpha", {
        { "", "No change for players." },
    } },
    { "380", {
        { "", "The same as 380-alpha, now as a stable version." },
    }, summary = {
        { "Which dungeon fits your party.", "The new Dungeons tab shows every dungeon of your faction with a bar for how ready your party is for it." },
        { "Each dungeon in detail.", "Click one for a chart of your party against its hardest pull and highest boss, its bosses and its quests." },
        { "A window for every boss.", "The boss in 3D, its story, how it fights, where to find it, and who in your party each drop is for." },
        { "Readiness, worked out anew.", "How strong a player is in a fight, and how rarely the group waits for them. Red now only means \"fix this\"." },
        { "AllSet works alone.", "Your own Details open as one wide column with your portrait and a bigger paper doll, no group needed." },
        { "A better quest filter.", "Filter the party's quests by dungeon, class, profession, continent or zone, and fold each quest section into a count." },
        { "Invite in one click.", "Click \"No AllSet\" and your chat box holds a whisper asking that player to install it; you press Enter." },
    } },
    { "380-alpha", {
        { "", "No change for players." },
    } },
    { "379-alpha", {
        { "The Dungeons tab's scroll bar shows when there is more to scroll.", "The list's bar (and the side panel's) no longer stays hidden beside dungeons that don't fit." },
    } },
    { "378-alpha", {
        { "", "No change for players." },
    } },
    { "377-alpha", {
        { "", "No change for players." },
    } },
    { "376-alpha", {
        { "", "The boss window's scroll bar is a little wider, so it is easier to grab." },
    } },
    { "375-alpha", {
        { "The Bags bar says what it shows.", "The bar fills with the slots in use, but its text counted free ones (\"18/44 free\" under a bar 59% full). It now reads \"26/44 used\"; the hover and the bag window still count free slots, and the colours stay." },
    } },
    { "374-alpha", {
        { "Fold the quest sections.", "In the AllSet window's Details tab, click Ready to turn in, Open, Not on or Turned in to fold it into a count per player (\"2 quests\"); point at a count for its quests. Each section stays as you left it." },
        { "\"Recently turned in\" is now \"Turned in\".", "It starts folded, so the quests still to do stand out." },
    } },
    { "373-alpha", {
        { "\"Checking...\" no longer breaks in the party panel's narrow cells.", "In the System and Talents cells it wrapped onto a second line that showed a raw colour code; those cells now say \"Soon\" instead, and a waiting word that doesn't fit its space keeps its dots still." },
    } },
    { "372-alpha", {
        { "The hardest boss is on top.", "The Dungeons tab's Bosses list goes by how hard each boss is to kill, not by level alone: a boss with more adds comes before one of his level with fewer, and a pull and boss that rates highest leads." },
    } },
    { "371-alpha", {
        { "Smoother movements.", "The paper dolls no longer reach below the window while Equipment folds or opens, their slots no longer stutter while a column changes width, and changing words no longer twitch as they start." },
    } },
    { "370-alpha", {
        { "Every boss tells a story now.", "Click a boss of Scholomance, Stratholme or Shaper's Terrace in the Dungeons tab: the window tells who the boss is, how the fight goes and where to find it. These were the last three dungeons without texts." },
        { "Malor the Zealous and King Op are on the list.", "The Scarlet paladin of Stratholme with his three drops and the rare gorilla of Shaper's Terrace were missing. Ras Frostwhisper is level 62, not 60, The Unforgiven brings four phantoms, and Ras, Kirtonos, Marduk and Vectus are marked optional." },
    } },
    { "369-alpha", {
        { "48 more bosses tell their story.", "Click a boss of the lower Blackrock Spire, Dire Maul or Blackmaw Hold in the Dungeons tab: the window now tells who the boss is, how the fight goes and where to find it." },
        { "Sabella No-Eyes is on the list.", "The rare furbolg of Blackmaw Hold and her two drops were missing. Impaan the Imprisoner now shows the three imps he calls, and Shadow Hunter Vosh'gajin is level 58, not 59." },
    } },
    { "368-alpha", {
        { "65 more bosses tell their story.", "Click a boss of Krol'Dok Stronghold, the back of Uldaman, Zul'Farrak, Maraudon, Alcaz Island Prison, the Sunken Temple or Blackrock Depths in the Dungeons tab: the window now tells who the boss is, how the fight goes and where to find it." },
        { "Kroog is on the list.", "The rare ogre of Krol'Dok Stronghold and his two drops were missing. In the Sunken Temple, Atal'alarion and the Avatar of Hakkar are now marked as optional: they only come when you call them." },
    } },
    { "367-alpha", {
        { "Framerate and Network keep measuring inside dungeons.", "The game can keep your AFK state hidden there, which could stop AllSet's measuring and the quick updates of another player's open details panel." },
        { "Profession quests are found more surely.", "The party panel's quest filter also knows a profession's heading by your own skill list." },
    } },
    { "366-alpha", {
        { "54 more bosses tell their story.", "Click a boss of the Excavation Site, Gnomeregan, the City of Dalaran, the Scarlet Monastery, Razorfen Kraul, the front of Uldaman, Razorfen Downs or The Drowned City in the Dungeons tab: the window now tells who the boss is, how the fight goes and where to find it." },
        { "Two more bosses are marked as optional.", "Plaguemaw the Rotting in Razorfen Downs and the Primeval Elemental in The Drowned City only come when you call them." },
    } },
    { "365-alpha", {
        { "More bosses tell their story.", "Click a boss of the Hall of Thanes, Ragefire Chasm, the Ruins of Lordaeron, Wailing Caverns, Shadowfang Keep, Blackfathom Deeps or The Stockade in the Dungeons tab: the window now tells who the boss is, how the fight goes and where to find it." },
        { "Two bosses are now marked as optional.", "Mad Magglish in Wailing Caverns is no rare spawn, and Baron Aquanis in Blackfathom Deeps only comes when the Horde calls him." },
    } },
    { "364-alpha", {
        { "Side tabs stay put.", "The AllSet window's side tabs no longer jump to the right once you have opened the character window, and the bag and talent windows open beside them, not on top." },
        { "The changelog's minus button.", "\"Every change\" under a stable version shows a clear minus button while it is open, not a yellow block." },
    } },
    { "363-alpha", {
        { "The bosses tell their story.", "Click a boss of The Deadmines in the Dungeons tab: under its level the window now tells who the boss is, how the fight goes and where in the mine to find it. More dungeons follow." },
        { "A second folder, AllSet_Bosses, comes with AllSet.", "It holds the bosses' texts, and the game loads it only when you click a boss, so it costs no memory before." },
    } },
    { "362-alpha", {
        { "A window for every boss.", "Click a boss in the Dungeons tab: a window beside it, like a quest's, shows the boss in 3D (drag to turn it), the level it needs next to your party's, and everything blue or better it drops, with the chance and who in your party each piece is for." },
    } },
    { "361-alpha", {
        { "Every drop of every boss.", "Click a boss in the Dungeons tab: it lists every blue or better weapon and armor piece the boss drops, not only the best three, purple first, then by chance." },
    } },
    { "360-alpha", {
        { "", "No change for players." },
    } },
    { "359-alpha", {
        { "Click a dungeon to see everything about it.", "The Dungeons tab has a panel beside its list, always open: the dungeon's level range and zone, the chart of your party against its hardest pull and highest boss, each player's readiness, its bosses with their adds, and your faction's quests with their experience. Click a boss for its drops and their chances, a quest to read who gives it, where, and what you can choose from. The hover over a dungeon is gone." },
        { "Quest rewards load.", "A piece of gear among a quest's rewards could keep loading until you typed /reload; now its name shows as soon as the game has it." },
    } },
    { "358-alpha", {
        { "\"Details\", not \"party panel\".", "The minimap button's hover and the AllSet window's first side tab now read \"Details\"." },
        { "The character window's AllSet tab opens the Details tab", "(the party's), where it opened your own details panel before. The quest window sits 2 px further from the window's side tabs, and the Quests line shows no filter name after its funnel." },
    } },
    { "357-alpha", {
        { "Each player speaks for themselves.", "What the panels show about a player comes only from that player's own AllSet, and a number the game doesn't have is no longer passed on to it." },
    } },
    { "356-alpha", {
        { "Plain words.", "Everything another player's AllSet sends is shown as plain words, and a bag shows only sizes the game has." },
        { "What AllSet shares.", "The README now lists every value AllSet shares with your group." },
    } },
    { "355-alpha", {
        { "Two more dungeons in the quest filter.", "Quests of Ruins of Lordaeron and Shaper's Terrace now count as dungeon quests in the party panel, each under its dungeon's name." },
        { "Dire Maul (East) for the Horde.", "Its hover on the Dungeons tab now counts 4 quests, no longer one that only the Alliance can take." },
    } },
    { "354-alpha", {
        { "", "No change for players." },
    } },
    { "353-alpha", {
        { "One width for every column.", "A click on a header in the party panel no longer widens that player's column. The party's size alone sets the width: alone and in a party of two or three the widest columns with the big paper doll, a little narrower with four, narrower with five." },
        { "No AllSet looks like offline.", "The column of a player without AllSet is narrow now, its rows drawn as grey dotted outlines, and folded categories show the outlines too. A click on \"No AllSet\" still starts the whisper that invites them." },
    } },
    { "352-alpha", {
        { "", "No change for players." },
    } },
    { "351-alpha", {
        { "", "No change for players." },
    } },
    { "350-alpha", {
        { "The AllSet window's side tabs are spaced like the game's.", "Party and Dungeons no longer overlap; they sit as far apart as the character sheet's side tabs." },
    } },
    { "349-alpha", {
        { "A tidier dungeon hover.", "The dungeon tile's hover no longer squeezes \"no experience\" into your readiness line (the dimmed tile already says it), the chart's top number no longer touches the dungeon's name, and the gap under the chart is as small as between the other sections." },
    } },
    { "348-alpha", {
        { "A View menu on the Dungeons tab.", "The three-bar View button now sits at the top right of the Dungeons tab too: Expand all opens every level band, Collapse all folds them into lamps." },
    } },
    { "347-alpha", {
        { "Dungeons tab: a level band opens and folds cleanly.", "Its tiles are revealed from the top, or covered from the bottom, as the bands below glide with them, instead of showing over the next band while it moves." },
    } },
    { "346-alpha", {
        { "Dungeons tab: the classic dungeons' pictures are bright.", "They were nearly black; now they are the loading screens' paintings, sharper too, and the shade behind every dungeon's name is lighter." },
    } },
    { "345-alpha", {
        { "AllSet's tabs look like the game's.", "The hovers of the character sheet tab and of the AllSet window's Party and Dungeons tabs show the name in gold in a box only as wide as the word, as on the game's own side tabs." },
    } },
    { "344-alpha", {
        { "The minimap button's clicks.", "Left-click opens the AllSet window on its Party tab, right-click on its Dungeons tab; the same in the add-on menu. Your own details panel opens from the character window's AllSet tab." },
    } },
    { "343-alpha", {
        { "", "No change for players." },
    } },
    { "342-alpha", {
        { "", "No change for players." },
    } },
    { "341-alpha", {
        { "Cleaner bars.", "The thin dark line where a bar's fill ends is gone, so a short bar such as \"45 ms\" no longer shows a stray line inside its green." },
    } },
    { "340-alpha", {
        { "Smoother focus on the party panel.", "When you focus a player or clear the focus, each header's texts now move with their column as single lines, cut at its edge, and wrap once it has landed, instead of jumping first." },
    } },
    { "339-alpha", {
        { "The quest window opens beside the Party and Dungeons tabs", ", no longer underneath them." },
    } },
    { "338-alpha", {
        { "The View menu closes after a click.", "Expand all and Collapse all now close the menu once they have done their work." },
    } },
    { "337-alpha", {
        { "", "The quest filter's menu in the party panel opens again: AllSet now draws it itself, with the same lines and fly-outs, because the game's menu came up empty. Dungeon Quests shows a dash while only some dungeons are ticked." },
        { "", "The red reset cross beside the funnel is gone; Select, Default does the same." },
    } },
    { "336-alpha", {
        { "Dungeons tab: red dungeons stay lit.", "Only dungeons too low to give anybody experience are dimmed, with a grey bar; a red dungeon has a full red bar. The headline counts green and orange dungeons, and the names are bigger." },
        { "A dungeon's chart shows where each fight is red, orange and green,", "with your party's level across it. Its bars no longer vanish when your party stands exactly on a whole level." },
    } },
    { "335-alpha", {
        { "", "Dungeons tab: the dungeon names and levels are two sizes bigger, the tab shows every open level band up to the screen's height, the selected dungeon's gold border is whole, and only the side tab you are on is lit, clear of the window's border." },
        { "", "A dungeon's chart shows a typical party beside yours, each in the colour the dungeon is for it, the level of every bar and a scale of whole levels; when the hardest pull is the highest boss, they share one bar." },
    } },
    { "334-alpha", {
        { "Framerate is green from 36 fps.", "It was green from 30; from 15 to 35 it is orange now. What it costs in Readiness stays the same." },
    } },
    { "333-alpha", {
        { "Readiness, worked out anew.", "How strong a player is in a fight, times how rarely the group has to stop for them. Every value counts for what it costs a run, now with a Rogue's poison on each weapon and a Warlock's stones. Red only means \"fix this\": a player can be ready with a red row. A dungeon reads how strong the whole party is, and one unready player no longer caps it." },
        { "Colors by the same rules.", "Network counts its worst moments too, Bags and Ammo what a run needs at the player's level, missing AddOns are orange at most, and Spells to learn no longer count. Readiness stays at 99% while a value is not known yet, such as from an older AllSet." },
    } },
    { "332-alpha", {
        { "One AllSet window, two tabs.", "Forever's side tabs on the AllSet window: Party (the party panel) and Dungeons. The minimap button's right-click opens it on Party, /allset dungeons on Dungeons." },
        { "The Dungeons tab.", "It says how many dungeons you or your party are ready for, folds its level bands into lamps, rates a party under five with stand-ins at its level, and each dungeon's hover charts your party against its hardest pull and highest boss." },
    } },
    { "331-alpha", {
        { "The quest filter menu opens again.", "The game refuses add-ons drawing on its menu lines, so the Dungeon Quests line no longer shows a dash while only some dungeons are ticked; it is ticked when all are, and the view's name beside the word Quests names what is ticked." },
    } },
    { "330-alpha", {
        { "The dungeon panel, clearer.", "Each dungeon's painting fills its tile, the names are larger, a dungeon the party would wipe in is dimmed with a touch of red, and a long player name no longer runs over the bars. \"No tank, no healer\" is gone." },
        { "Every dungeon for both factions.", "The panel lists every dungeon a group can reach and enter, for the Alliance and the Horde alike (the bosses still drop good items), with each faction's own runs and quests; only Hall of Thanes, The Stockade and Ragefire Chasm, inside capitals, stay with one." },
    } },
    { "329-alpha", {
        { "The quest filter is a funnel again.", "The small funnel after \"Quests\" (grey with nothing ticked, gold with a filter ticked) opens the filter's menu; a line the game can't draw no longer blanks the whole menu but says what failed." },
    } },
    { "328-alpha", {
        { "The Horde's dungeons, researched.", "The dungeon panel's Ragefire Chasm, Ruins of Lordaeron, Wailing Caverns, Razorfen Kraul and Razorfen Downs rate your party on their real hardest pull and highest boss, and a Horde player's dungeon hover shows the Horde's own runs and quests." },
    } },
    { "327-alpha", {
        { "Party panel fixes.", "The quest filter button keeps its small size with a small reset cross beside it, the View button sits level with the close button, long names go one size down instead of breaking inside a word, and the envelope is gone from the portrait and the headers." },
        { "\"Highlight problems\" is gone", "from the View menu; every row stays at full brightness." },
    } },
    { "326-alpha", {
        { "", "No change for players." },
    } },
    { "325-alpha", {
        { "Which dungeon fits your party.", "/allset dungeons opens the dungeon panel: your faction's dungeons in level columns, each with a bar for how ready your party is for it (its hardest pull and highest boss against your players' levels and roles, and the least ready player), dimmed when it would wipe you or gives nobody experience. Your players stand along the top with what holds each back most; click one for their details panel." },
    } },
    { "324-alpha", {
        { "", "The party panel works alone: one wide column with your portrait and a bigger paper doll. In a party, click a player's header to focus their column; the others narrow, their quests as short lines. Special bags show in the Bags hover and the bag window, folded Quests are one lamp, and an offline player's column stays narrow." },
    } },
    { "323-alpha", {
        { "Quest filter on the game's menu, by dungeon.", "The party panel's Filter button opens the game's own menu: Select All, None or Default, Dungeon Quests with one tick per dungeon your party has a quest of, Class/Race, Profession, Other Quests, Other Continents, Other Zones, Red for Someone, Grey for All, and the hidden quests. \"Only The Deadmines\" shows what is left; a dungeon quest reads [18D]." },
    } },
    { "322-alpha", {
        { "", "No change for players." },
    } },
    { "321-alpha", {
        { "", "No change for players." },
    } },
    { "320-alpha", {
        { "", "No change for players." },
    } },
    { "319-alpha", {
        { "", "No change for players." },
    } },
    { "318-alpha", {
        { "Ask a player to install AllSet in one click.", "\"No AllSet\" in a player's header, on the party panel and the details panel (its third line), is now a click: your chat box opens with a whisper asking them to install AllSet. Press Enter to send it, or Escape; AllSet never sends it." },
    } },
    { "317-alpha", {
        { "AllSet's website has moved.", "It's now at allset-forever.pages.dev; the old address forwards there." },
    } },
    { "316-alpha", {
        { "", "No change for players." },
    } },
    { "315", {
        { "", "The same as 315-alpha, now as a stable version." },
    }, summary = {
        { "Fold the party panel.", "Click Basics, Consumables, Quests or Equipment to fold it into a lamp per value for each player; the View menu folds or opens them all." },
        { "Bars that light up where to look.", "A yellow or red bar lights up, a green one stays dim; Highlight problems fades only the words of what's fine." },
        { "Every cell has its hover.", "Point at any cell of the party panel for the details panel's full hover, or at a folded lamp or quest number." },
        { "One shape for every hover.", "A title with its number on a coloured badge, gold headings, dotted rows; long values wrap, and hovers open beside what they describe." },
        { "Waiting values move.", "\"Checking\", \"Measuring\" and \"Loading\" light their three dots one after another until the value arrives." },
        { "What a click opens lights up.", "Bags and talent rows, side tabs, quest lines and the quest filter light while the pointer is on them." },
        { "Calmer numbers.", "Counting words and bar labels land without a jump, and Framerate keeps its last numbers while you are away." },
    } },
    { "315-alpha", {
        { "Counting words no longer squeeze on the last frame.", "The characters of a counting label add up to exactly the width of the label that lands." },
    } },
    { "314-alpha", {
        { "", "No change for players." },
    } },
    { "313-alpha", {
        { "Hovers in their colours again.", "The readiness hover's Consumables and Equipment rows show red and orange again (they were white), quest panel lines keep their colour when they change, and the party panel's section lines are sharp at any UI scale." },
        { "Hovers beside what they describe.", "A side tab's or a row's hover near the screen's right edge opens to its left instead of over it." },
    } },
    { "312-alpha", {
        { "Room above Basics in the party panel.", "The Basics line no longer sits against the header." },
        { "Even gaps between the lamps.", "The folded rows' lamps have the same gap on screen between each pair, at any UI scale." },
    } },
    { "311-alpha", {
        { "Bars' words no longer jump when they stop moving.", "While a bar's words count (Framerate, Network, Bags), every character is drawn exactly as the words that land." },
    } },
    { "310-alpha", {
        { "Quests line up better in the party panel.", "\"None\" sits on the same baseline as its label, and on a folded Quests row the three number boxes are as big as the lamps above them, their digits in the middle." },
    } },
    { "309-alpha", {
        { "Calmer bars that light up where to look.", "Every bar in the party panel and the details panel looks like a folded lamp: a yellow or red bar lights up, a green one stays dim, a value with no grade is one grey bar. Framerate, Network, Unspent talent points and Spells to learn are bars too, and the party panel's icons sit in the bars beside their numbers." },
        { "Clearer Others.", "Folded lamps light only for yellow and red, Highlight problems fades only words, and Others says \"No class reagent\", \"Soul Shards from level 18\", \"Ankh with Reincarnation\" or \"Seeds from level 20\"." },
    } },
    { "308-alpha", {
        { "Clearer section headers in the party panel.", "A thin gold rule fading in and out runs under each section's header row, with even space above every header, and the keys line up under the section names." },
    } },
    { "307-alpha", {
        { "A taller experience bar in the party panel.", "Each player's experience bar is taller and lines up with the rows below it." },
    } },
    { "306-alpha", {
        { "What a click opens lights up.", "As in the game's lists, the Bags and Unspent talent points rows, other players' side tabs, the party panel's quest lines (in the quest's colour), its Bags and Unspent talent points cells and the quest filter light while the pointer is on them, and drop a little while held; what only has a tooltip stays dark." },
    } },
    { "305-alpha", {
        { "Party panel: the paper doll lines up with the row above.", "The left slots start under the Durability icon, the right slots end where the Fit bar ends, and the figure, crest and weapons sit in the middle of each column." },
        { "", "No change for players." },
    } },
    { "304-alpha", {
        { "AllSet's website in add-on managers.", "An add-on manager that shows AllSet's website now opens its one-page website, made for players a leader sends AllSet to." },
    } },
    { "303-alpha", {
        { "", "No change for players." },
    } },
    { "302-alpha", {
        { "Recently turned in goes last.", "In the party panel's Quests, Ready to turn in, Open and Not on come first, and the quests turned in lately sit at the bottom in light grey." },
    } },
    { "301-alpha", {
        { "Every hover in one shape.", "The header's Experience, Location and Mail hovers, a party column's header (now in sections: Fix these, Hearthstone, Experience, Mail), the quest numbers and the quest filter, the badge's line, the minimap button, the character button and tab, and a talent's rank all share the details panel's hover look. Long values wrap instead of making a hover wider than 250." },
        { "Waiting values move.", "Every waiting word in the panels lights its three dots one after another. Framerate and Network say \"Measuring\" before their first sample (\"Soon\" in the party panel), and an item or spell the game hasn't named yet says \"Loading\"." },
    } },
    { "300-alpha", {
        { "One shape for every hover.", "The details panel's hovers have a title with its number on a coloured badge, gold headings, dotted rows, the scale last and a small grey footer with the rules and click hints; values on their way read \"Checking...\", a potion's heal hidden in combat \"Unknown in combat\", and an offline player's hover says how long ago its values came." },
    } },
    { "299-alpha", {
        { "A View menu in the party panel.", "The top-left corner holds a View button: its menu has Highlight problems, and Expand all and Collapse all for the four categories." },
    } },
    { "298-alpha", {
        { "", "The party panel's categories fold: click Basics (new: System, Talents, Bags), Consumables, Quests or Equipment to fold it into one row, a lamp per value in its colour for each player, and for the quests three numbers (in common, only theirs, missing); point at a lamp or number for the details. Folded categories stay folded." },
        { "", "Every cell of the party panel shows the details panel's full hover." },
    } },
    { "297-alpha", {
        { "Durability and Fit hover the same way.", "Both hovers start with the key and its value in its colour (\"Durability  18%\", \"Fit  55%\"), then the list, the strip marked at the value and what it means." },
    } },
    { "296-alpha", {
        { "Framerate keeps its numbers.", "After 15 minutes with no counted sample (away, or the game in the background) the Framerate row shows its last Min, Avg and Max instead of going back to \"Not measured yet\"." },
    } },
    { "295-alpha", {
        { "", "No change for players." },
    } },
    { "294-alpha", {
        { "", "No change for players." },
    } },
    { "293-alpha", {
        { "", "No change for players." },
    } },
    { "292-alpha", {
        { "", "No change for players." },
    } },
    { "291", {
        { "", "The same as 291-alpha, now as a stable version." },
    }, summary = {
        { "The whole party at once.", "Right-click the minimap button for the party panel: every player side by side, the same rows for each, problems highlighted on request." },
        { "The party's quests lined up.", "Who lacks a quest or still has one to hand in; click a quest for every player's progress, with Abandon, Share and Track for yours." },
        { "Durability and Fit.", "Worn gear and outleveled gear apart, a repair hammer on each worn item, and the readiness hover says what to repair, replace, fill or equip." },
        { "Experience, Hearthstone and mail.", "Each player's experience bar, where their Hearthstone is set and its cooldown, and an envelope for unread mail or a full inbox." },
        { "Panels that move.", "Bars glide, numbers count and quests fly to their new section while a panel is open; the readiness phrase is coloured by its score." },
        { "No more chat lines.", "The badges and panels show every result; AllSet writes to chat only when a command answers." },
        { "The game's item tooltips.", "Point at a slot for the item as the game describes it, then its Durability, Fit, Age and Pawn." },
    } },
    { "291-alpha", {
        { "", "No change for players." },
    } },
    { "290-alpha", {
        { "", "No change for players." },
    } },
    { "289-alpha", {
        { "One hover for the minimap button and the add-on menu.", "It shows \"AllSet\" with its version, then Left-click: Your details and Right-click: Party panel. In the add-on menu, a left-click opens or closes your details panel and a right-click the party panel; the click that checked the group is gone (/allset stays)." },
        { "\"Highlight problems\" starts off", "in the party panel; it keeps the state you left it in." },
    } },
    { "288-alpha", {
        { "", "No change for players." },
    } },
    { "287-alpha", {
        { "Quest lines in the party panel.", "The light on a quest line, wrapped titles too, covers exactly its own line and no longer reaches into the one above." },
    } },
    { "286-alpha", {
        { "Quest panel: player names stay on one line.", "The progress bars sit further right, so a first and last name no longer wrap." },
    } },
    { "285-alpha", {
        { "Quest panel: no old lines after clicking another quest.", "The lines of the quest you looked at before no longer stay drawn over the new quest." },
    } },
    { "284-alpha", {
        { "A quest chain's steps are one line.", "The party panel no longer lists the same quest twice when a chain's steps share a name, such as \"Call of Fire\"." },
    } },
    { "283-alpha", {
        { "Quest panel text no longer overlaps.", "After a player turned in a quest, the lines below the objectives showed old names, bars and counts over the Turned in list and the Description; lines that go now fade out and leave nothing behind." },
    } },
    { "282-alpha", {
        { "", "Click a quest in the party panel to read it beside the panel: its objectives with every player's progress, the description and the rewards; Abandon, Share and Track for your own quests." },
    } },
    { "281-alpha", {
        { "The game's item tooltip on the equipment slots.", "Hover a slot in the details panel or the party panel: the item as the game describes it, with the wearer's enchant and random suffix, then AllSet's Durability, Fit, Age and Pawn below it." },
    } },
    { "280-alpha", {
        { "One hover over each player's header in the party panel.", "Point anywhere on a header: one overlay beside the column gives the player's score and what to fix or improve, where their Hearthstone is set and its cooldown, the experience to the next level and rested, and their mail." },
    } },
    { "279-alpha", {
        { "Party panel values read cleaner.", "Bar numbers have no spaces (\"3/3\", \"29/60 free\", in the details panel too); Spells to learn says only the new ones, \"5 new\" in red, its hover the whole count; a count with no grade is grey; the class reagent (Ammo, Soul Shard, Ankh, Rebirth seeds) is a bar like Pet food in both panels, full and green while any is left, empty and red at \"0 left\"." },
        { "Experience bars fill again.", "A party member's experience bar stayed empty after they came back online or AllSet first heard from them." },
    } },
    { "278-alpha", {
        { "The readiness phrase's colour follows its score.", "Green from \"As ready as it gets\" up, orange from \"Kind of ready\" to \"Acceptably ready\", red from \"Ready-adjacent\" down, in the header, its hover, the minimap button's tooltip and the badge's line. \"Fix these\" still names what makes a player not ready, in red." },
    } },
    { "277-alpha", {
        { "The party panel lines up.", "Every column's values sit in one box, Bags from the column's edge and no bar past it, without the separator lines between values; every row is the same height (one step taller when a value wraps), and words sit level with the bars beside them." },
    } },
    { "276-alpha", {
        { "", "No change for players." },
    } },
    { "275-alpha", {
        { "AllSet keeps going after an error.", "A panel, the framerate sampler or a moving bar that hits an error no longer stops the others, and /allset errors shows what AllSet caught, for a bug report." },
    } },
    { "274-alpha", {
        { "The details panel stays open in a fight.", "When the game hid the group's identities in an encounter, an open details panel closed itself; it now stays and shows what changed once the fight is over." },
    } },
    { "273-alpha", {
        { "A quest you turn in is no longer also listed as ready to turn in.", "The party panel's Quests section showed it under Recently turned in and Ready to turn in at once." },
    } },
    { "272-alpha", {
        { "", "The party panel shows only quests your whole party could take: the filter on the Quests line hides class and race, profession, red and grey quests, and on request other continents and zones, and lists what it hides." },
        { "", "Every quest in the party panel is in the game's difficulty colour, turned in too." },
    } },
    { "271-alpha", {
        { "Every bar one shape.", "\"0 left\" and \"Broken\" bars are as tall as every other bar, edge to edge, with no black frame." },
        { "Details and party panels.", "The name sits in the middle of the title bar and the experience bar lines up with the panel below it; Recently turned in shows the last 24 hours; the Fit tooltip says \"All good\"; pointing at a quest in the party panel lights it without extra text, and Not on shows only while someone lacks a quest." },
    } },
    { "270-alpha", {
        { "", "No change for players." },
    } },
    { "269-alpha", {
        { "A clearer party panel.", "No portraits: each player's name, level, zone and readiness sit centred and on one line across the columns. \"Dim what's fine\" is now \"Highlight problems\". One background, Talents says \"2\", Others are bars like Food & Drinks, and the paper dolls look like the details panel's." },
        { "Who isn't on a quest.", "Quests are listed by level, and a new Not on list shows the quests most of the party has that a player doesn't. Point at a quest to light it in every column and see where each player stands with it. The lines between players and the quest tooltip are gone." },
    } },
    { "268-alpha", {
        { "Tooltips beside what they describe at the screen's edge.", "A bag slot's tooltip and the party panel's tooltips go left of the slot or cell when the screen has no room on the right, instead of covering it." },
    } },
    { "267-alpha", {
        { "A clearer header in the details panel.", "Under the name: \"Level 22 Paladin\", the zone and how ready the player is, centred, with more room around them. The level no longer sits on the portrait, in either panel. Point at the zone for where the player's Hearthstone is set and its cooldown. The experience bar now marks where the header ends." },
    } },
    { "266-alpha", {
        { "The paper doll lines up with the panel in the game too.", "Its slot frames now run from the left edge of the Condition key to the right edge of its bar, whatever size Forever draws the frames at." },
    } },
    { "265-alpha", {
        { "Long names stay in their party panel column.", "A name like Silverbrook-Featherstone breaks after its hyphen instead of running into the next player's portrait." },
    } },
    { "264-alpha", {
        { "", "No change for players." },
    } },
    { "263-alpha", {
        { "Empty food and potion bars are visible below level 10.", "A \"0 left\" bar that doesn't count yet (no grade below level 10) shows its track in grey instead of a black that looked like a missing bar, in the party panel and the details panel; a red \"0 left\" stays as it was." },
    } },
    { "262-alpha", {
        { "Short words in the party panel.", "Long words such as \"None before level 10\", \"No trainer visit seen\" and \"Unknown, older AllSet\" no longer wrap onto two or three lines in the party panel's narrow cells: they say Not yet, No visit or Unknown in grey on one line, and hovering the cell shows the full words." },
    } },
    { "261-alpha", {
        { "", "The party panel's header sits on the window's bright ground down to below the experience bar, the rows on the darker ground under it; \"Dim what's fine\" is centred on the bright part, and the \"Party\" title shows again." },
    } },
    { "260-alpha", {
        { "Party panel rows are centred.", "Keys such as \"System\", and every value and bar, sit in the middle of their row's stripe, the tall Talents row too." },
    } },
    { "259-alpha", {
        { "Both panels open over each other.", "The details panel and the party panel no longer cut through each other: the one you opened or clicked last is whole in front, and a click anywhere on the other brings it forward." },
    } },
    { "258-alpha", {
        { "Nothing left blank in the party panel.", "A quest section with no quest says \"None\", and Others says \"None needed\" for a player with no class reagent or pet food, in grey, dimmed with what's fine." },
    } },
    { "257-alpha", {
        { "The details panel header shows the name again.", "The name sits centred in the window's title bar, and the level on the portrait and the mail envelope show again (the window's frame hid them). The experience bar has a mark every 10% and keeps clear of the box below." },
    } },
    { "256-alpha", {
        { "Framerate and Network move live on your own panel.", "With your details panel open, the two rows update every 2 seconds, not every 15 to 30." },
    } },
    { "255-alpha", {
        { "No more Shift on the Fit tooltip.", "The Fit row's tooltip no longer has the \"Shift: how it is worked out\" line and its two charts; its slots to Fill, Replace and Equip and what Fit is stay." },
    } },
    { "254-alpha", {
        { "", "No change for players." },
    } },
    { "253-alpha", {
        { "The strip in tooltips lines up.", "The colour strip under an item's tooltip and the scales under the bars' tooltips now run from the text's left edge to its right edge." },
    } },
    { "252-alpha", {
        { "", "No change for players." },
    } },
    { "251-alpha", {
        { "Durability and Fit in place of Condition.", "The details panel and the party panel show Durability (the most worn item, fixed by Repair All Items) and Fit (gear outleveled, or a better item from Pawn in the bags) apart, a repair hammer marks each worn item, and the readiness tooltip says what to do: Repair All Items, or Replace, Fill and Equip with the slots." },
    } },
    { "250-alpha", {
        { "Experience, Hearthstone and mail.", "The details panel and the party panel show each player's level on their portrait, their experience on a bar like the game's (blue while rested), where their Hearthstone is set and whether it is ready, and an envelope for unread mail or a full inbox; point at them for the numbers." },
    } },
    { "249-alpha", {
        { "The details panel moves.", "While it is open, bars glide to their new values, numbers count, words such as the zone flip, and rows, categories and side tabs fade in and out as the panel grows or shrinks. Opening it or switching player draws in place." },
    } },
    { "248-alpha", {
        { "The party panel moves.", "While it is open, what changes moves into place: bars glide, numbers count, words flip, a turned-in quest flies to its new section, a player who joins or leaves fades in or out." },
    } },
    { "247-alpha", {
        { "", "No change for players." },
    } },
    { "246-alpha", {
        { "", "No change for players." },
    } },
    { "245-alpha", {
        { "", "No change for players." },
    } },
    { "244-alpha", {
        { "The whole party at once.", "Right-click the minimap button for the party panel: every player of your party side by side, with what's fine dimmed and the party's quests lined up." },
    } },
    { "243-alpha", {
        { "No more chat lines.", "/allset still checks the group, and the badges and details panels show the result; AllSet no longer writes a result line, a line per player or \"now has AllSet\" to your chat, and [Post to group] is gone. Only the commands answer in chat (/allset help, an unknown command, refused in combat or alone)." },
    } },
    { "242-alpha", {
        { "A summary first.", "In the changelog window (/allset changelog), each stable version opens with a few lines on what it brought; every change is one click away under Every change." },
    } },
    { "241-alpha", {
        { "", "The details panel's side tabs are in the same order as the game's party frames." },
    } },
    { "240-alpha", {
        { "", "No change for players." },
    } },
    { "239-alpha", {
        { "", "No change for players." },
    } },
    { "238-alpha", {
        { "", "No change for players." },
    } },
    { "237-alpha", {
        { "", "AllSet loads less code at login." },
    } },
    { "236-alpha", {
        { "Made for parties.", "AllSet is built and tested for parties of up to five players. Raids aren't supported for now." },
    } },
    { "235-alpha", {
        { "", "No change for players." },
    } },
    { "234-alpha", {
        { "Empty bag slots.", "In the bag window, empty slots now show as dark squares, as in the game's own bags, instead of blank space." },
    } },
    { "233-alpha", {
        { "The paper doll lines up with the panel.", "Its slot frames now start at the left edge of the Condition key and end at the right edge of its bar." },
    } },
    { "232-alpha", {
        { "Shorter ring and relic tooltips.", "A ring's, a relic's and a Pawn finger's slot tooltip no longer ends with a tall empty band under the Age strip." },
    } },
    { "231-alpha", {
        { "The open row's outline lines up.", "The gold outline around the Bags row (or Unspent talent points) whose window is open now spans the row's full width, to the edges of its stripe." },
    } },
    { "230-alpha", {
        { "Click and Shift hints are grey.", "The \"Click: what is in them\", \"Click: close the bag window\" and \"Shift: how it is worked out\" lines in the details panel's tooltips were green, the colour that means good everywhere else." },
    } },
    { "229", {
        { "", "The same as 229-alpha, now as a stable version." },
    }, summary = {
        { "How ready, in one phrase.", "Every player gets a readiness score and one of eleven phrases, from \"Born ready\" down; anything red on their panel means Not ready." },
        { "A details panel for every player.", "The minimap button or the AllSet tab on your character window opens yours; its side tabs switch to each player in your group." },
        { "What counts toward ready.", "Condition, unspent talent points, new spells, Pawn and Questie, reagents, food, drinks, potions, bags, framerate and latency." },
        { "Condition for every item.", "Durability, age and Pawn upgrades in one value per slot and for the whole character, on a paper doll around your character in 3D." },
        { "Windows behind the rows.", "Click Bags for what is in them, Unspent talent points for the talent trees; Spells to learn and Quests have rows of their own." },
        { "Badges that take no clicks.", "A round badge below each role icon shows who has AllSet; point at it for their readiness. Clicks go to the group frame as before." },
        { "Up to date by itself.", "AllSet checks the group on a join, a login or a reload; another player's panel follows their changes within seconds while it is open." },
    } },
    { "229-alpha", {
        { "Bags tooltips agree with the Bags row.", "Another player's bag list comes when you open their panel and follows their bags while it is open; while a newer one is on its way, each bag shows its size instead of free slots that would not add up." },
    } },
    { "228-alpha", {
        { "Food and potion tooltips agree with their bar.", "While a newer list is on its way, the tooltip keeps the last list but leaves out the totals, so \"Counts\" never disagrees with the bar's number." },
        { "A long line in a details panel tooltip stays inside it.", "The Ranged slot's \"not learned\" line no longer sticks out of its box." },
    } },
    { "227-alpha", {
        { "Badges show who has AllSet.", "The badge on each group frame is green for a player with AllSet and a grey disc for one without, or before their answer arrives. It no longer turns red for Not ready: point at it for how ready they are, and their panel and /allset say why." },
    } },
    { "226-alpha", {
        { "Spells to learn in your own language.", "The Spells to learn tooltip names each spell, its rank and its icon in your game's language, whatever language the other player plays in (an English client showed a German player's spells in German). The talent window names the tabs in your language too." },
    } },
    { "225-alpha", {
        { "Fixed: an empty off hand before Dual Wield.", "A level 8 Rogue's empty Off Hand is no longer red and gets no Pawn arrow until the class can use it (Dual Wield or Shield); before, a weapon in the bags that Pawn offered for it made it count." },
    } },
    { "224-alpha", {
        { "Condition follows Pawn.", "When every Pawn scale a player uses scores an item in their bags higher, the item it would replace loses Condition by how much better it is: above 5% Worn, above 10% red, from 20% as low as an Old item. Its tooltip shows \"Pawn: 13% better in the bags\"." },
        { "", "Fixed: Pawn's item level upgrades put an upgrade arrow on an item Pawn scores higher than the one in the bags; only Pawn's score counts now." },
    } },
    { "223-alpha", {
        { "Condition exactly at the minimum is ready.", "A player whose Condition was exactly 30% could show as Not ready while the chat line said \"Condition 30% (min. 30%)\"." },
    } },
    { "222-alpha", {
        { "A group member's bags stay on screen while they change.", "The bag window keeps showing the last bags it had until the new ones arrive, instead of \"Checking...\". It says \"Checking...\" only before any bags arrived." },
        { "Gear and bags no longer get stuck after a swap.", "When a player's bags, gear or any other shared value went back to how it was before (an item put on and taken off again), other players' AllSet kept the old copy for good, so the same item could show both equipped and in the bags. The new one now arrives." },
    } },
    { "221-alpha", {
        { "Trinkets count from level 40.", "An empty trinket slot now counts in Condition only from level 40 (30 before), and the details panel shows the level it opens at until then." },
    } },
    { "220-alpha", {
        { "An Old item counts more than an empty slot.", "Age alone now takes an item's Condition down to 15% at most (half of the durability minimum), so wearing something beats wearing nothing; only a broken item counts 0%, like an empty slot. An Old item is still red." },
        { "Relics no longer turn red on age alone.", "An idol, libram or totem ages three times slower, and without a better one in the bags it stays at Worn or better, so it never makes a player Not ready by itself." },
    } },
    { "219-alpha", {
        { "Readiness on the side tabs.", "Hover a player's side tab on the details panel: under their name, their readiness, what to fix and what to improve, as the minimap button shows yours." },
    } },
    { "218-alpha", {
        { "Potions count for every player again.", "The game keeps another player's maximum health and mana secret, so a leader counted their potions by level alone (a level 31 Druid's 9 Healing Potions counted as none). Each player's AllSet now shares its own, and potions count by what share of it they restore." },
    } },
    { "217-alpha", {
        { "An Old item counts more than an empty slot.", "Age alone now takes an item's Condition down to 15% at most (half of the durability minimum), so wearing something beats wearing nothing; only a broken item counts 0%, like an empty slot. An Old item is still red." },
    } },
    { "216-alpha", {
        { "Minimap button hover.", "Point at the AllSet button on the minimap and you get the same readiness hover as on your panel: how ready you are, the score and the rows to improve." },
    } },
    { "215-alpha", {
        { "Calmer bar colours.", "The details panel's bars are a shade darker, and their grey has a hint of blue; the words in item and Condition tooltips stay bright." },
    } },
    { "214-alpha", {
        { "Flat bars.", "Every bar in the details panel is one flat colour, with no embossed edge or gradient: the greys match, and short fills such as the Quest log's open quests read clearly." },
    } },
    { "213-alpha", {
        { "", "No change for players." },
    } },
    { "212-alpha", {
        { "An empty Quest log is grey.", "With no quest ready to turn in, the Quest log bar in the details panel is no longer drawn green." },
        { "Quest log reads \"12 / 35\".", "The bar's text is the quests in your log out of the most it holds, without \"ready\"; the green part still shows the ones ready to turn in." },
        { "Labels sit level with their bars.", "The name of a bar row, such as Quest log, is now centred on its bar instead of 1 pixel above it." },
    } },
    { "211-alpha", {
        { "Network right after logging in.", "The details panel's Network row shows your latency within seconds of logging in, not after half a minute of \"Not measured yet\"." },
    } },
    { "210-alpha", {
        { "", "No change for players." },
    } },
    { "209-alpha", {
        { "Two stages: alpha and stable.", "There are no betas any more: an alpha that played well becomes the stable version under its number (210-alpha, then 210). /allset changelog puts every alpha in the stable version it led to. Testers on CurseForge keep Release Type Alpha." },
    } },
    { "208-alpha", {
        { "", "No change for players." },
    } },
    { "207-alpha", {
        { "", "No change for players." },
    } },
    { "206-alpha", {
        { "The changelog window counts right.", "No stage is named after 204-beta, which never came out." },
    } },
    { "205-alpha", {
        { "", "The words for a row that isn't here yet (\"Checking...\", \"Unknown, older AllSet\") now come from one place for the details panel, bag window and talent window, so they can't drift apart." },
    } },
    { "204-alpha", {
        { "Spells to learn keeps every rank.", "With Unavailable off in the class trainer window, AllSet missed ranks or saved them without a rank. It now shows the hidden spells for half a second while it reads them." },
    } },
    { "203-alpha", {
        { "Spells to learn sees every new rank.", "A higher rank the class trainer lists without a rank (Exorcism, Seal of Fury, Turn Undead) now shows as new once you reach its level, also when you already know the spell." },
    } },
    { "202-alpha", {
        { "", "No change for players." },
    } },
    { "201-alpha", {
        { "", "No change for players." },
    } },
    { "200-alpha", {
        { "Less work in raids.", "After a message, AllSet redraws only the badge of the player whose state changed, not all 40." },
    } },
    { "199-alpha", {
        { "Born ready means every row counts.", "A row that doesn't count yet at the player's level, or isn't known yet (no trainer visit seen), keeps the score at 99 at most." },
    } },
    { "198-alpha", {
        { "", "No change for players." },
    } },
    { "197-alpha", {
        { "Betas and stable versions keep their number.", "A beta or stable version is an alpha that was played and found good, under the same number: 198-alpha, then 198-beta, then 198, the same add-on. The install scripts know one number is one add-on and install nothing new for it." },
    } },
    { "196-alpha", {
        { "Yellow item bars count.", "Worn items with a yellow bar now lower the readiness score, and its tooltip names them under \"Improve these\"." },
    } },
    { "195-alpha", {
        { "Spell and item tooltips hold their text.", "The tooltips of talents and bag slots are widened when the game's box came out narrower than its lines, so no letter sticks out." },
    } },
    { "194-alpha", {
        { "Born ready without a trainer visit seen.", "A player AllSet hasn't seen at their class trainer yet can now reach Born ready." },
    } },
    { "193-alpha", {
        { "Only buff food counts.", "The Plain food row is gone: readiness is about being able to get buffed by food." },
        { "A fairer readiness score.", "Every red or orange row lowers it, the important ones more, so players spread over the whole scale; the phrase is red while anything is red, orange while anything is orange, and \"Born ready\" when every row is green. The tooltip's red rows are under \"Fix these\"." },
    } },
    { "192-alpha", {
        { "The readiness hover names every reason.", "Point at a player's readiness phrase: \"Not ready because of\" lists every red row, Framerate, Network and the paper doll's empty or worn-out slots too, then \"Improve these\" the orange ones." },
        { "An empty bar shows its colour.", "A bar at 0, such as Plain food \"0 left\", is now filled with a dark shade of red when it makes a player not ready, instead of staying black." },
    } },
    { "191-alpha", {
        { "Talent tooltips stay on the screen.", "A talent near the screen's right edge shows its tooltip to the left of it, and the tooltip is laid out again once the spell's text has loaded." },
    } },
    { "190-alpha", {
        { "The readiness hover names every reason.", "Point at a player's readiness phrase: \"Not ready because of\" lists every red row, Framerate, Network and the paper doll's empty or worn-out slots too, then \"Improve these\" the orange ones." },
    } },
    { "189-alpha", {
        { "Red means not ready.", "Anything red in a player's details panel now makes them not ready, and only red does: low food, drinks or potions, full bags, new spells to learn, a worn item or an empty slot, a low framerate or high latency, as well as the four reasons before. The Not ready badge is red, and /allset and [Post to group] name each red value with its limit: \"Buff food 0 (min. 5)\"." },
    } },
    { "188-alpha", {
        { "The readiness hover reads better.", "It shows the phrase on top, the score, the rows to improve under \"Improve these\", and at the bottom a line on what Readiness means." },
    } },
    { "187-alpha", {
        { "Grey bars you can see.", "The details panel's grey bars (special bags, quests not yet ready to turn in) are a lighter gun metal, and the Quest log bar now shows the open quests after the ready ones." },
    } },
    { "186-alpha", {
        { "Talent tooltips stay on the screen.", "A talent near the screen's right edge shows its tooltip to the left of it, and the tooltip is laid out again once the spell's text has loaded." },
    } },
    { "185-alpha", {
        { "", "No change for players." },
    } },
    { "184-alpha", {
        { "", "No change for players." },
    } },
    { "183-alpha", {
        { "", "No change for players." },
    } },
    { "182-alpha", {
        { "The readiness hover shows the panel's own rows.", "Every row that isn't green, with its value in its colour (\"Buff food 0 left\"), above the window instead of over its header. Buff food counts from level 10. The panel's colours, the readiness score, the badge and the chat now come from one set of checks, so they always agree." },
        { "Special bags show plain numbers.", "A full Quiver, Soul Bag or profession bag is no longer red. Spells to learn says \"No trainer visit seen\" instead of \"Unknown\"." },
    } },
    { "181-alpha", {
        { "System, Framerate and Network.", "The details panel's AddOns category is now System: the AddOns bar lists the other add-ons in its tooltip, and new Framerate and Network rows show each player's typical framerate and latency, with Min, Avg and Max over the last 15 minutes on hover." },
    } },
    { "180-alpha", {
        { "Low-level players aren't Not ready for what their level can't have yet.", "Empty slots count in Condition from level 10, the off hand only once a Rogue, Hunter, Warrior, Paladin or Shaman has Dual Wield or Shield, and a Warlock's Soul Shards from level 18 (no row before). Below level 10 potions have no colour and the talents row says \"None before level 10\"." },
        { "Hunters get a Pet food row", "in Consumables: what the pet still eats, or \"No pet out\"." },
    } },
    { "179-alpha", {
        { "The yellow \"Not ready\" badge is now a level fist pointing right on a yellow swirl", ", the in-between of the green thumbs-up and the red thumbs-down." },
        { "Quests in the details panel.", "A Quest log bar shows how many quests a player has, out of the most the log holds, with the ones ready to turn in in green: \"3 ready, 12 / 35\". Point at it for the quests they recently turned in, the ones ready to turn in and the open ones, each with its level in its difficulty colour and its title in your own language." },
        { "Others and bars without a target are gun metal", ", a darker grey." },
    } },
    { "178-alpha", {
        { "How ready, in numbers.", "Point at the readiness phrase in the details panel's header: a tooltip above it shows the score (\"Score 87%\") and each check that fails with its points, \"Bags 6 / 12\"." },
    } },
    { "177-alpha", {
        { "Offline players at a glance.", "The details panel of an offline player shows their class medallion in grey and how long they have been offline (\"Offline for 28 min\"), instead of every row saying Unknown. Their portrait and side tab turn grey too." },
    } },
    { "176-alpha", {
        { "Talent window of a player below level 10.", "It says \"No talents before level 10\" instead of \"Checking...\" for ever; a player whose AllSet doesn't answer shows \"Unknown, no answer\"." },
    } },
    { "175-alpha", {
        { "Why a badge shows Not ready for a missing reagent.", "The details panel's Consumables end with the class reagent: Ammo, Soul Shard, Ankh or Rebirth seeds, \"None\" in red when the player carries none." },
    } },
    { "174-alpha", {
        { "", "The badge on each group frame now sits centred under the role icon, its ring overlapping the icon's by about a pixel." },
    } },
    { "173-alpha", {
        { "The readiness phrase has its own line.", "The details panel's header shows where the player is, then how ready below it (\"Westfall\", \"As ready as it gets\")." },
    } },
    { "172-alpha", {
        { "How ready is each player?", "One of ten phrases, from \"Properly ready\" down to \"Technically present\": it leads the location in the details panel's header (\"Kind of ready in Stormwind City\") and is AllSet's one line when you point at a badge. Point at the minimap button for your own: \"You are properly ready\"." },
    } },
    { "171-alpha", {
        { "/allset says Checking instead of guessing.", "A player whose add-ons, gear or reagents haven't arrived yet is named under \"Checking\" in the line, gets one line of their own once they're known, and is never counted as having the required add-ons on data not seen. A follow-up line that starts with a reagent starts with a capital: \"No Ankh.\"" },
        { "/allset where add-on messages are blocked.", "In restricted content the line says \"add-on messages are blocked here\" and shows the last known state; nobody with AllSet is called Not installed any more." },
    } },
    { "170-alpha", {
        { "", "No change for players." },
    } },
    { "169-alpha", {
        { "Room in the grouped tooltips.", "Healing and Mana potions, Plain food, Buff food and Drinks keep an empty line after the rule, before \"Doesn't count\" and above the bar, as the approved picture had." },
    } },
    { "168-alpha", {
        { "", "No change for players." },
    } },
    { "167-alpha", {
        { "", "No change for players." },
    } },
    { "166-alpha", {
        { "Another player's details panel updates within seconds.", "While your panel shows a player, their talent points, spells, food, bags and gear show within about 3 seconds instead of up to 30. Group traffic while playing is about half of what it was." },
        { "Durability in 5% steps.", "Another player's items show \"about 85%\", \"less than 5%\" or \"more than 95%\"; your own stay exact." },
    } },
    { "165-alpha", {
        { "Changelog by stage.", "/allset changelog puts every alpha in the beta it led to and every beta in the stable version; only the newest stage is open, click a stage to open or close it, and each change has its headline on its own line." },
    } },
    { "164-alpha", {
        { "", "No change for players." },
    } },
    { "163-alpha", {
        { "", "No change for players." },
    } },
    { "162-alpha", {
        { "Food and drink tooltips grouped.", "Plain food, Buff food and Drinks now show the rule, then \"Counts\" and \"Doesn't count\", highest level first, with \"not yet usable\" for a level that's too high." },
    } },
    { "161-alpha", {
        { "Potion tooltips grouped.", "Healing potions and Mana potions now list \"Counts\" and \"Doesn't count\", strongest first, with \"heals 34%\" per potion and \"not yet usable\" for a level that's too high." },
    } },
    { "160-alpha", {
        { "Changelog window.", "Its scroll bar sits inside the window instead of over its right edge." },
    } },
    { "159-alpha", {
        { "", "No change for players." },
    } },
    { "158-alpha", {
        { "Potion rows use the game's words.", "In the details panel they are now Healing potions and Mana potions; the tooltip still says which potions count (strong enough for the player's level)." },
    } },
    { "157-alpha", {
        { "", "No change for players." },
    } },
    { "156-alpha", {
        { "What changed, in the game.", "/allset changelog opens a window with every version that changed something for players, newest first. The debug panel and /allset debug are gone." },
    } },
    { "155-alpha", {
        { "", "No change for players." },
    } },
    { "154-alpha", {
        { "", "No change for players." },
    } },
    { "153-alpha", {
        { "One row for the class trainer.", "In the details panel, Last class trainer visit and Spells to learn are now one row, Spells to learn: 7, or 7, 2 new in red when trainer spells came in after the last visit. Hover it for the level of that visit, then the spells." },
    } },
    { "152-alpha", {
        { "Only Unspent talent points opens the talent trees.", "Clicking Last class trainer visit in the details panel does nothing now, and the row no longer gets the gold outline." },
    } },
    { "151-alpha", {
        { "", "/allset debug is no longer listed in /allset help; it still works." },
    } },
    { "150-alpha", {
        { "Your AllSet decides what counts.", "Each player now sends what food, drinks, potions and pet food they carry, with each one's required level and what a potion restores, and your own AllSet decides what fits their level, with your view of their level and health. A group member's level-up changes their counts at once, without waiting for a new message. The debug panel's Consumables shows those numbers as they arrive: each required level with its count, and what a potion restores." },
    } },
    { "149-alpha", {
        { "Food and potions are judged by what they do.", "An item's name and flavour text no longer decide whether it counts as food or a drink, and a Rejuvenation Potion's share of your health uses its health range." },
    } },
    { "148-alpha", {
        { "", "No change for players." },
    } },
    { "147-alpha", {
        { "Your counts stay put in a fight.", "When the game hides a value in combat, the group keeps seeing your last food, bag and gear counts instead of Unknown; AllSet reads them again after the fight." },
        { "The trainer window is left as you had it.", "Its filters and closed headers go back even if AllSet's read of the list fails." },
        { "The badges are back on the group frames", ", round, right below each player's role icon: has AllSet, not ready, no AllSet, checking, offline. Hover one: the game's own tooltip for that player says what it means, and why a player isn't ready." },
        { "", "The badge takes no clicks and no hover of its own: click-casting, mouseover heals and the player's menu work on it as on the rest of the frame, in combat too." },
        { "Less work after every loot.", "AllSet reads your bags once per update instead of seven times." },
    } },
    { "146-alpha", {
        { "The gold outline covers the whole row.", "Unspent talent points and Last class trainer visit now show it from the label to the value, not around the label alone." },
    } },
    { "145-alpha", {
        { "The details panel works only when something changes.", "Open, it used to redraw every row twice a second; now it redraws when something it shows changed, which saves work in a raid of 40." },
    } },
    { "144-alpha", {
        { "Ready means Condition.", "A player is not ready when their Condition, the same one the details panel shows (durability, how far their items are behind their level, and empty slots they could fill), is below 30%: chat says Condition 25% (min. 30%). One worn item no longer does it alone; old gear fully repaired now does." },
        { "Last class trainer visit", "says Level 16, new spells when a trainer spell came in after the visit, not the colour alone. Without equipment, Equipment says Condition: Unknown." },
    } },
    { "143-alpha", {
        { "", "No change for players." },
    } },
    { "142-alpha", {
        { "Age in the same words everywhere.", "The wear strips in an item's tooltip and in Condition's name their age bands Old, Worn and New, the words the Age line uses, in each band's colour." },
    } },
    { "141-alpha", {
        { "", "No change for players." },
    } },
    { "140-alpha", {
        { "", "No change for players." },
    } },
    { "139-alpha", {
        { "", "No change for players." },
    } },
    { "138-alpha", {
        { "Your group's state sooner after a login.", "When the game reports your group only after the loading screen, AllSet now checks the group 3 to 6 seconds after your login instead of 12 to 15." },
    } },
    { "137-alpha", {
        { "", "No change for players." },
    } },
    { "136-alpha", {
        { "AllSet's tab on the character window", "moves below a new side tab at once (a level-up adds one) and lights or goes dark in the same moment your panel opens or closes." },
        { "The bag window", "opens left of the details panel when there is no room on its right, instead of over its tabs." },
    } },
    { "135-alpha", {
        { "Fewer checks, no false orange.", "A player joining or coming back online is checked once for the whole group, also after a fight and when the leader has no AllSet. During a boss encounter, where the game blocks add-on messages, badges keep what AllSet knew instead of turning orange." },
    } },
    { "134-alpha", {
        { "", "No change for players." },
    } },
    { "133-alpha", {
        { "", "Nothing changes on screen: the details panel's Required bar and the not-ready rule now use one check of the required add-ons." },
    } },
    { "132-alpha", {
        { "", "No change for players." },
    } },
    { "131-alpha", {
        { "The badges on the group frames are gone for now.", "The group frames are the game's own again; /allset says in chat who is ready, and the minimap button's details panel reaches every group member through its side tabs." },
    } },
    { "130-alpha", {
        { "Settings that never break AllSet.", "AllSet checks its saved settings when it loads: anything missing or wrong uses the latest default, and only what a leader changed is saved, so new defaults reach everyone. Settings start on the defaults once with this version. The debug panel has a Settings tab." },
    } },
    { "129-alpha", {
        { "An AllSet older than 0.108-alpha shows as No AllSet.", "It is no longer read: every player needs a current AllSet." },
    } },
    { "128-alpha", {
        { "New version numbers.", "From this version on, a version is one number with the phase after it, one higher than the last 0.N-alpha: an alpha such as 130-alpha, later betas such as 140-beta and stable versions such as 150. The number only goes up. Install scripts saved before this version say they are out of date: download them again." },
    } },
    { "0.127-alpha", {
        { "Plain food counts your buff food.", "Buff food heals too, so a player with plenty of it no longer shows red or yellow for little plain food: the Plain food bar takes its colour from plain and buff food together, with the buff food as a striped stretch after the plain food, and its tooltip shows the two together." },
    } },
    { "0.126-alpha", {
        { "A tidier Spells to learn tooltip.", "The spells sit under a header per level, one line each with a small icon and the cost on the right, and the Training cost below them; costs show the game's gold, silver and copper coins, in the Weapon skills tooltip too." },
    } },
    { "0.125-alpha", {
        { "The AllSet tab's tooltip is just \"AllSet\".", "The line \"Click: your details panel\" is gone." },
    } },
    { "0.124-alpha", {
        { "Condition at a glance.", "Hover Condition: every item on one strip from red to green, its icon above at its age and below at its durability, the worst framed in white, in place of the map." },
    } },
    { "0.123-alpha", {
        { "Talent trees from the talent rows.", "Click Unspent talent points or Last class trainer visit in the details panel to open the talent trees. The Talent trees row is gone." },
    } },
    { "0.122-alpha", {
        { "Weapon skills bar always green.", "The bar under Talents no longer turns yellow when a player is missing weapons." },
    } },
    { "0.121-alpha", {
        { "The Condition map, softer.", "Hovering Condition shows a map shaded from red to green with lines where the condition is 75%, 50% and 30%; every item is round in a ring of its quality colour on a glow of its condition's colour, the worst ringed in white." },
    } },
    { "0.120-alpha", {
        { "Spells to learn counts every spell the trainer lists.", "A higher rank of a spell you already have (Seal of the Crusader 2, Devotion Aura 3) counted as learned. Open your class trainer once after updating: until then the row says Unknown." },
        { "Tooltips on the whole row.", "In the details panel, a row's tooltip shows wherever the mouse is on the row: its name, the space between and its value." },
    } },
    { "0.119-alpha", {
        { "A player's talent trees.", "The details panel's Talents group shows the trees each player put points in, Arms 8, Fury 3. Click it for their three talent trees as the game's talent window draws them, every talent with its rank; hover a talent for its tooltip." },
    } },
    { "0.118-alpha", {
        { "An empty Ranged slot you can't use says so.", "In the details panel it is dimmed, and its tooltip lists the ranged weapons the class could learn (\"Bows, Crossbows, Guns, Thrown: not learned\", or \"Paladin: none to learn\"); it no longer counts in Condition." },
    } },
    { "0.117-alpha", {
        { "Empty slot bars as wide as the others.", "The dark red bar next to an empty slot on the paper doll now has the same black border and width as the green bars." },
    } },
    { "0.116-alpha", {
        { "Where every item sits.", "Hovering Condition above the paper doll shows a map of every equipped item by its age and durability, in the colours of its condition: bigger icons count more, the worst item is framed in white, and empty slots sit in the red corner." },
    } },
    { "0.115-alpha", {
        { "Spells to learn.", "The details panel's Available spells row is now called Spells to learn, and it counts a higher rank of a spell the player already has (Seal of the Crusader 2, Devotion Aura 3), which it left out before." },
        { "Spells to learn tooltip.", "Each spell with its icon, as on the trainer, and under its name the level it needs and what it costs. Icons show after the player's next class trainer visit." },
    } },
    { "0.114-alpha", {
        { "Weapon skills in the details panel.", "A bar under Talents shows how many weapons a player knows out of all their class can use, 5 / 14, green with all of them, yellow otherwise. Hover it for the weapon masters of their faction that teach the missing ones, with what each costs." },
    } },
    { "0.113-alpha", {
        { "Empty slots count from realistic levels.", "In Condition, an empty Head or Neck slot counts as 0% only from level 25, Trinkets from 30 and Shoulders from 15; before that the slot shows the level it opens at." },
    } },
    { "0.112-alpha", {
        { "Empty gear slots count in Condition.", "In the details panel, an empty slot the player could fill shows an empty red bar and counts as 0% in Condition, its tooltip says Not equipped in orange with Condition 0%, and the Condition tooltip says how many slots are empty. A slot counts once it opens at the player's level (Neck 13, Finger 15, Trinket 18, Back 3); the off hand next to a two-handed weapon and a Paladin's, Druid's or Shaman's relic slot only when Pawn has an upgrade for it in the bags; Shirt and Tabard never." },
    } },
    { "0.111-alpha", {
        { "No AllSet button on the character sheet.", "The AllSet tab below the character window's side tabs opens your details panel, so the button at the bottom left of the paper doll is no longer shown." },
    } },
    { "0.110-alpha", {
        { "Legendary items last longer, heirlooms never age.", "A Legendary item now lasts 1.75 times the age limit, one step above Epic's 1.5, and an heirloom, which grows with its wearer, is always new. Hold Shift over Condition: the age limit chart has an orange Legendary line, and its labels stay inside the tooltip." },
    } },
    { "0.109-alpha", {
        { "Your own changes show at once.", "A gear swap, a loot or a repair shows in your own panel, badge and figure about a second later, even right after another change (it could take up to 30 seconds)." },
    } },
    { "0.108-alpha", {
        { "Shorter messages between AllSets.", "A check and the heartbeat send about half as much, and no message is too long for the game any more: a hunter's answer no longer goes missing in an encounter. Everyone in the group needs this version: a player on an older AllSet shows as \"Unknown, older AllSet\" until they update." },
    } },
    { "0.107-alpha", {
        { "Items without durability, judged by age only.", "A ring or idol's tooltip drops the \"Durability None\" row and the durability line of the scale, and says Condition is what age leaves." },
    } },
    { "0.106-alpha", {
        { "Class trainer.", "Opening the list of spells you can learn no longer shows an error." },
    } },
    { "0.105-alpha", {
        { "Others looks like Required.", "In the details panel's AddOns, the Others count now sits on a full grey bar, as Required's number sits on its bar." },
    } },
    { "0.104-alpha", {
        { "Item tooltips read as one block.", "Hover an equipment slot: Condition, with Durability (just the percentage) and Age (New, Worn or Old) under it, then the explanation in grey, then the chart. The \"Worn out at\" line is gone." },
    } },
    { "0.103-alpha", {
        { "AddOns in two rows.", "The details panel shows a Required bar, 2 / 3 of the required add-ons loaded, and how many Others; hover either for the names and versions." },
    } },
    { "0.102-alpha", {
        { "", "An unknown word after /allset now gets one line pointing to /allset help instead of the whole list." },
    } },
    { "0.101-alpha", {
        { "Debug panel: a Changelog tab.", "/allset debug now has a fourth tab with what changed in each version, newest first: the ten newest versions a bar each, the newest open and the one you have installed marked, the older ones under Older versions." },
    } },
    { "0.100-alpha", {
        { "AllSet's tab on the character window", "is as big as the game's side tabs above it, in the same frame." },
        { "The tab no longer turns black", "while your details panel is open: it lights up like the game's own tabs." },
    } },
    { "0.99-alpha", {
        { "Condition instead of Wear & tear.", "The equipment bar and the item tooltips now say Condition 76%, not Wear & tear 76% left: one number everywhere, 100% is new, 0% worn out." },
    } },
    { "0.98-alpha", {
        { "A cleaner AddOns list.", "Each add-on appears once by a short name (Questie, not QuestieDB or QuestieTrace; PRR, DBM, Details), with no version numbers. Hover the list for each one's full name and version." },
        { "Pawn and Questie are required by default.", "In the details panel's AddOns list, AllSet and the add-ons your group requires are green, and a required one that is off or missing shows in orange. Change the list with /allset require and /allset unrequire." },
    } },
    { "0.97-alpha", {
        { "Weapon wear & tear bars as wide as the others.", "On the details panel's paper doll, the bar beside Main Hand, Off Hand and Ranged is now 7 px, like the side slots' bars." },
    } },
    { "0.96-alpha", {
        { "A cleaner AddOns list.", "Each add-on appears once by a short name (Questie, not QuestieDB or QuestieTrace; PRR, DBM, Details), with no version numbers. Hover the list for each one's full name and version." },
    } },
    { "0.95-alpha", {
        { "Debug panel: Cache and Network tabs.", "/allset debug now has three tabs on top. Player is the panel as before. Cache shows the group table: a line per player, their answer to the last check, when AllSet last heard from them and, per shared item, whether their row is held, a newer one on its way, asked for, given up or fetched only on hover; hover a cell for its fingerprints, asks and parts. Network shows combat and lockdown, the send queue, the last check, a graph of the last minute's messages, response times and problems." },
    } },
    { "0.94-alpha", {
        { "", "No change for players." },
    } },
    { "0.93-alpha", {
        { "Fixed: Pawn's upgrade arrow missing on an empty slot.", "With the off hand empty, Pawn counts a one-handed weapon in the bags as an upgrade for it, but the details panel drew the arrow only on slots with an item, so it showed nowhere. An empty slot now gets the arrow too, and its tooltip says Pawn: an upgrade for this slot is in the bags under Not equipped." },
    } },
    { "0.92-alpha", {
        { "A new description in the game's AddOns list.", "It now says what AllSet is for, seeing who is ready for the dungeon without asking, what makes a player not ready, and what a click on a badge shows." },
    } },
    { "0.91-alpha", {
        { "", "No change for players." },
    } },
    { "0.90-alpha", {
        { "Wider weapon wear & tear bars.", "The bars beside Main Hand, Off Hand and Ranged in the details panel are 1 px wider too, 6 instead of 5; the three weapon slots sit 1 px further apart to make room." },
    } },
    { "0.89-alpha", {
        { "What is in a player's bags.", "Click the Bags row in the details panel, or a special bag's row such as Reagent Bag: a bag window opens beside the panel with that player's bags of that type, each bag with its name, its free slots and every slot in order, the item's icon framed in its quality colour and the stack count. Hover an item for the game's own tooltip, random suffix included (\"of the Monkey\"). Click the same row again, the window's close button or Esc to close it; the other row switches; a side tab shows another player's bags of the same type. The row you clicked has a gold outline, and the bar's tooltip says what a click does." },
        { "", "What is in the bags is fetched from the player's AllSet only while the window shows it: \"Checking...\" for a second or two, then the bags; your own show at once. Every check now carries one more fingerprint, about 0.7 KB more per check in a raid of 40." },
    } },
    { "0.88-alpha", {
        { "Potion rows that say what they count.", "In the details panel they are now Good health potions and Good mana potions: only potions strong enough to matter count, and the bar still says how many are left (7 left). In user tests, players saw a smaller number than the potions in their bags and thought AllSet had miscounted." },
        { "Their tooltips in plain words.", "The rule comes first, under the title: Each heals at least 10% of full health (94), with the number for that player. Each potion that counts says what one of them heals (heals 34%), and each one that doesn't says why (heals only 9%, needs level 21). Healthstones aren't listed any more, since they aren't potions. The scale ends in 5 or more left, the bar's own words." },
    } },
    { "0.87-alpha", {
        { "Fixed: potions, food or drinks sometimes never counted for a whole session.", "Right after login the game can name an item before it has loaded the item's \"Use:\" text. AllSet read the bags three times within a second as other items loaded, then gave up on the item until the next reload, so a German druid's two Geringer Manatrank (Lesser Mana Potion) showed 0 left and the tooltip None. AllSet now reads such an item again every 5 seconds by itself and gives up only after a minute." },
    } },
    { "0.86-alpha", {
        { "No more \"Checking...\" while a player's gear, bags or food update.", "When a party member's equipment, bags or consumables change, their details panel keeps showing what AllSet already has (the paper doll, the bars, the bar tooltips' lists) until the new data arrives, then switches to it. Before, the paper doll and the bars gave way to \"Checking...\" for a moment every time. Badges keep their verdict meanwhile too, and the debug panel marks such a value \"newer on its way\"." },
    } },
    { "0.85-alpha", {
        { "AddOns on the details panel.", "A new AddOns section at the top lists the player's add-ons, each one once, by the name the game's AddOns list shows: Questie, not its libraries, and Deadly Boss Mods, not each of its modules. Loaded add-ons come first, A to Z, then the ones that aren't loaded, in grey with why: \"Auctionator (disabled)\". The list breaks only between add-ons, never inside a name. Hover it for each add-on's version." },
        { "", "The details panel is a little taller. On a screen too short for it, it flows into two columns, as it already did on small screens." },
        { "", "Each player's AllSet works out which add-ons belong together from their own add-ons' files (what each one requires, folder names such as Bagnon_Config, and libraries such as Ace3 or LibStub), and sends that with its add-on list, with each add-on's version. Everyone in the group needs this version to see the grouping." },
    } },
    { "0.84-alpha", {
        { "", "No change for players." },
    } },
    { "0.83-alpha", {
        { "Class trainer, in the details panel.", "Under Unspent talent points, two new rows. Last class trainer visit is the level at which the player last opened their class trainer, red when trainer spells came in after it (a trainer visit missed or due), green otherwise. Available spells is how many trainer spells the player has the level for and hasn't learned: None in green, else the number in white, since leaving a spell out can be a choice. Hover it for the spells, the ones new since the last visit in red, the ones left at a visit in grey, each with its level, then what they cost in all." },
        { "", "It all comes from the game itself: at each visit AllSet keeps the trainer's list of spells, so nothing has to be updated when WoW Forever changes its trainers. Both rows say Unknown until AllSet has seen the player at their class trainer once." },
        { "", "The details panel's rows sit 1 px closer together, so the panel still fits a 900 px high screen in one column." },
    } },
    { "0.82-alpha", {
        { "Fixed: health and mana potions dropped for their level.", "A potion more than 15 levels below you didn't count, so at level 22 five Lesser Healing Potions showed as none. A potion now counts when it restores at least 10% of your maximum health (a mana potion: mana), and its bar's tooltip says how much: Lesser Healing Potion ×5, 16% of health, or 8% of health, too little under Not counted. Food and drinks still count by level." },
    } },
    { "0.81-alpha", {
        { "Wider wear & tear bars.", "The bar beside each equipment slot in the details panel is 1 px wider, 7 instead of 6, grown toward the character, so it is easier to read. The weapons' bar stays 5 px: it already fills the gap between them." },
    } },
    { "0.80-alpha", {
        { "Worn out at a level.", "An item's tooltip now says at which character level the item is worn out by age, \"Worn out at level 32\", instead of how many levels behind its wearer that happens (\"17.1 levels\" read like level 17.1). An item already worn out shows the level it happened at; one that lasts beyond level 60 says \"Not before level 60\"; a shirt or tabard \"Never\"." },
    } },
    { "0.79-alpha", {
        { "Removed: the AllSet tab on the character window.", "It never showed on WoW Forever. The AllSet button at the bottom left of the character sheet stays, and opens your details panel right of the window's side tabs." },
    } },
    { "0.78-alpha", {
        { "", "Behind the scenes, every screen is now drawn and checked automatically with each change, so fewer layout bugs reach the game." },
    } },
    { "0.77-alpha", {
        { "Wear & tear, explained in the game.", "Hold Shift over the Wear & tear bar above the paper doll: its tooltip shows two charts. One is what age leaves of an item, from new to worn out, with a dot for each of the player's items in its quality colour, next to durability's straight line. The other is how many levels an item lasts at each level, for each rarity, marked at the player's level. Without Shift, the tooltip's last line says so." },
        { "", "Every wear & tear bar and scale now reads the same way: more is less worn and green, less is more worn and red. An item tooltip's scale runs from worn out on the left to new on the right, like the bars." },
    } },
    { "0.76-alpha", {
        { "A wear & tear bar you can see.", "On the details panel's paper doll, each item's wear & tear bar now runs up the side of its slot, between the item and the character, as tall as the slot, instead of a thin strip along the bottom of the icon. It fills from the bottom with what is left: green, yellow or red. The icon stays uncovered. The weapons' bars are on their left." },
    } },
    { "0.75-alpha", {
        { "Fixed: the paper doll's slot frames.", "They were grey stone with studs only under each slot, from another version of the game. Each slot now takes its frame from WoW Forever's own character window, bronze with gold studs on every corner, so the details panel's slots look like your character sheet." },
    } },
    { "0.74-alpha", {
        { "", "The details panel's Wear & tear bar for the whole character now shows the number it fills to: what is left of your gear, \"76% left\", like the bars on each slot. It used to show the wear & tear, so \"24%\" sat on a bar three quarters full." },
    } },
    { "0.73-alpha", {
        { "No more \"-0%\".", "An item with no wear & tear, and a character with none, now show 0% in the details panel and its tooltips." },
    } },
    { "0.72-alpha", {
        { "Fixed:", "the AllSet tab on the character window was missing on WoW Forever. It now sits below the window's last side tab (Character, Reputation, Skills, Honor, Currency and so on), drawn like them around AllSet's icon, and opens your details panel." },
    } },
    { "0.71-alpha", {
        { "Fixed:", "the 3D character in the details panel flickered, with a black frame every second or so. The panel no longer hides the paper doll for a moment each time it updates, so the character stays on screen." },
    } },
    { "0.70-alpha", {
        { "", "Healthstones never count as health potions, in every game language: AllSet now knows them by item ID (every rank, and the Improved Healthstone versions), not by their English name." },
    } },
    { "0.69-alpha", {
        { "Pawn's upgrade arrows.", "When a player has the Pawn add-on, AllSet asks Pawn about the gear in their bags. A slot with an upgrade waiting in the bags gets a green arrow in its top left corner on the paper doll, and its tooltip says so. Everyone in the group sees the arrows, also without Pawn. The debug panel lists the slots under Equipment." },
    } },
    { "0.68-alpha", {
        { "Tooltips on every bar.", "Hover a bar in the details panel to see what it counts. Bags lists each bag with its free and total slots; a special bag's bar lists only bags of that type. Buff food, Plain food, Drinks, Health potions and Mana potions list each item with its count and the level it requires, then, under Not counted, what the player carries that doesn't count and why: Level 1, too low (more than 15 levels below the player), Level 25, too high, or a Healthstone (Never counted). Item names show in their quality colour. At the bottom, the bar's colour scale with a white mark for the player." },
        { "", "These lists travel only when someone hovers a bar, and only from the player hovered. A check doesn't send them, so a raid's traffic stays as it was. The tooltip shows Checking... for a moment, then fills in by itself." },
    } },
    { "0.67-alpha", {
        { "Slots like the character window.", "The details panel's equipment slots now use the game's own slot frames from the character window, at the same size, and each item is framed in its quality colour (white, green, blue, purple) as the character window frames it. Poor items have no colour frame. Empty slots show the game's empty slot picture as the character window does." },
        { "Fixed:", "an item that requires no level, such as the Ring of Iron Will, had no wear & tear. Its age now counts from its item level. Shirts and tabards still have no age." },
        { "Wear & tear for the whole character.", "A new Wear & tear row above the paper doll shows one number for all equipped items, with a bar of what is left. It is a weighted average: head, chest, legs and the main hand count the most, rings and neck the least; shirt and tabard don't count. Hover it for the worst item and how many items are red." },
    } },
    { "0.66-alpha", {
        { "German game clients.", "Food, drinks and potions are now counted on a game running in German too (they showed \"Unknown, game not in English\" before). AllSet reads the German item text (\"Gesundheit\", \"Mana\", \"satt\", \"Stellt … wieder her\"); German and English players in one group send the same numbers. A game in another language still shows \"Unknown, game not in English or German\"." },
    } },
    { "0.65-alpha", {
        { "Your character in 3D.", "The middle of the details panel's paper doll now shows the player's character in 3D, like the game's character window: the whole body, wearing what they wear now, between the slot columns. When the game doesn't show that player (too far away, in another zone or offline), the class crest stays in its place, and the character comes back by itself when they are near again." },
    } },
    { "0.64-alpha", {
        { "A wider details panel.", "The details panel is 300 px wide instead of 270: longer bars, more room for the labels, and the paper doll's slots further apart around a larger class crest." },
    } },
    { "0.63-alpha", {
        { "Badges clear of the name.", "The badge on the group frames is smaller and sits inside the frame's right edge, centred on the health bar, so it no longer covers the player's name or sticks out of the frame." },
    } },
    { "0.62-alpha", {
        { "An AllSet tab on the character window.", "Below the side tabs on the right of the character window (Character, Reputation, Skills and the rest) sits one more, in the same style, with AllSet's icon. Click it to open your own details panel next to the window, and again to close it; the tab is lit while the panel is open." },
        { "Fixed:", "the AllSet button at the bottom left of the character sheet didn't show: the character model covered it. It now sits above the model, as tall as Pawn's button and level with it, and opens the details panel next to the side tabs instead of over them." },
    } },
    { "0.61-alpha", {
        { "Wear & tear by level and rarity.", "An item now wears out by age faster at higher levels: it is worn out 20 levels behind its wearer up to level 10, and that limit shrinks to 8 levels at level 60. Better items last longer: Poor items wear out at 0.75 of the limit, Common at 0.9, Uncommon at 1, Rare at 1.25, Epic and above at 1.5." },
        { "Worn out at.", "An item's tooltip shows the age at which it is worn out (\"Worn out at 17.4 levels\"), and the scale's age ticks move with it." },
    } },
    { "0.60-alpha", {
        { "Health and mana potions.", "The details panel has a new Consumables group with Buff food, Plain food, Drinks, Health potions and Mana potions, each a bar with \"2 left\". A potion bar is full at 5, red with none, yellow with 1 or 2, green from 3. Players without mana (warriors, rogues) have no Mana potions row, as they have no Drinks row. The Bags group now shows only bag space." },
        { "", "A potion counts when the game files it as a potion and its \"Use:\" line restores health or mana, and it fits your level: required level at most yours and at most 15 below it. A Rejuvenation Potion counts as both. Healthstones, elixirs, bandages and potions that do something else (Swiftness, Troll's Blood) don't count." },
        { "", "The debug panel's Food and drink category is now Consumables, with Health potions and Mana potions rows." },
        { "", "Potions travel in the same row as food and drink, so checks send no extra messages. A player whose AllSet is older shows \"Unknown, older AllSet\" for potions." },
    } },
    { "0.59-alpha", {
        { "A sharp class crest.", "The class picture in the middle of the details panel's paper doll is now the game's round class crest with its gold ring, drawn at full sharpness instead of a small class icon stretched up." },
    } },
    { "0.58-alpha", {
        { "Switch between players in the details panel.", "Tabs down the right edge of the details panel, one per group member in group order, show each player's class crest; the open player's tab is lit and the name shows on hover. Click a tab to see that player in the same place. In a raid, the tabs fill as many columns as the panel's height needs." },
        { "Fixed:", "the player's name was hidden behind the window's title bar." },
        { "Easier to read bars.", "The text on the bag and food bars is outlined, so it stays readable where the bar's fill ends." },
    } },
    { "0.57-alpha", {
        { "A narrower details panel.", "The details panel is 270 px wide instead of 506: the bars are shorter and the paper doll sits closer around a smaller class crest. Nothing in it is left out." },
        { "No Durability row.", "The details panel no longer has the row of durability blocks: each item's wear & tear bar in the paper doll covers it. Hover an item for its exact durability." },
        { "No scroll bar.", "The details panel is always as tall as its groups." },
        { "No AllSet tag.", "The small AllSet in the details panel's bottom right corner is gone." },
    } },
    { "0.56-alpha", {
        { "AllSet on the character sheet.", "A small AllSet button sits at the bottom left of the character window's paper doll, across from where Pawn puts its button. Click it to open your own details panel next to the character window." },
    } },
    { "0.55-alpha", {
        { "Round badges.", "The badges on the group frames now look like AllSet's minimap button: the icon in a circle with the game's gold ring around it. The states, colours and icons stay the same." },
        { "Badges stay.", "A badge no longer fades: green and grey ones used to go 2 minutes after a check. Every player keeps their badge as long as they are in the group, so you can always click it for their details. Right-click still hides them all." },
    } },
    { "0.54-alpha", {
        { "Badges by themselves.", "Every player in a group now gets the badges without typing /allset: when the group forms, when someone joins or comes back online, and after your own login or reload. The leader's AllSet checks the group and everyone else's takes part in that same check, so one check serves the whole group. When the leader doesn't have AllSet, one of the others checks a few seconds later." },
        { "Chat stays quiet.", "The chat lines about the group go only to whoever typed /allset." },
        { "Shared once.", "A player's bag space, equipment, food and add-on list now go to the whole group once, for everyone who needs them, instead of to each player who asks." },
    } },
    { "0.53-alpha", {
        { "The details panel in the game's own window.", "It uses the same frame as the Character and Reputation windows: dark brown background, the name in the title bar, the portrait in the corner and the game's close button." },
        { "Groups like the character window's stats.", "Talents, Bags and Equipment each have a header plate and are always open; nothing to collapse. Labels are gold and every other row sits on a faint stripe." },
        { "A fuller bag bar is a fuller bag.", "The bag bars now fill with the slots in use, so a nearly full bar means a nearly full bag. The text on them still says how many slots are free, \"8 / 54 free\", and the colours stay: green up to 60% full, yellow below 80%, red from 80%." },
    } },
    { "0.52-alpha", {
        { "Fixed:", "hovering an item in the details panel no longer raises a Lua error (\"attempt to perform arithmetic on a secret number value\"). The wear & tear scale is now placed in the tooltip by AllSet itself." },
    } },
    { "0.51-alpha", {
        { "The minimap button opens only your details panel.", "The debug panel no longer opens next to it." },
        { "A badge opens that player's details panel.", "Click any badge to see what that player needs to know, in the same panel you get for yourself." },
        { "The debug panel with /allset debug.", "It opens for the group member you have targeted, or for you with no one targeted." },
    } },
    { "0.50-alpha", {
        { "The class crest in the middle.", "The paper doll's slots now sit around the player's round class crest from the game, in place of the dark figure." },
    } },
    { "0.49-alpha", {
        { "Wear & tear on every item.", "Each item on the paper doll has a bar along its bottom instead of a number, in a plain grey frame. The bar shows what is left of the item: it shrinks as the item wears out or falls behind, green up to 50% wear & tear, yellow up to 70%, red above. Wear & tear is the worse of two things: the durability the item has lost, and its age, how many levels it is behind its wearer (age 5 counts as 50%, age 10 as 70%, age 20 as 100%). So an item that is new but broken is as urgent as an old item that was just repaired." },
        { "The tooltip explains it.", "Hover an item for its wear & tear, durability and age, one line on what wear & tear is, and a small scale that shows where the item sits on age and on durability." },
    } },
    { "0.48-alpha", {
        { "Equipment as a paper doll.", "The details panel shows the equipment slots the way the game's character window does, around a dark figure, below the Durability row. Each item shows its icon and its age in the corner: how many levels the player is past the level the item requires. Green up to 5, yellow up to 10, red from 11, so the red ones are the first to replace. Hover a slot for the item in its quality colour, its item level, durability and age. A slot the player is too low for has a dashed frame with the level it opens at." },
    } },
    { "0.47-alpha", {
        { "A header like the game's character window.", "The details panel now opens with the player's round portrait, their name in gold, \"Level 22 Paladin\" with the class in its colour, and their location. The Player category is gone, so the panel starts with Talents. A small AllSet sits in the bottom corner." },
        { "Durability in one place.", "The equipment rows show the item and its level, for example \"Sterling Silver Shoulders (Level 27)\". Durability is only in the Durability row." },
    } },
    { "0.46-alpha", {
        { "Durability at a glance.", "The details panel's Equipment category starts with a Durability row: one block per item that has durability, in slot order, red below the durability minimum (30% unless the leader set another), yellow below 50%, green otherwise. Hover a block for the item in its quality colour, \"Durability 18 / 100 (18%)\" and its item level; hover the label for the worn items, weakest first, and the rest in one line." },
        { "No status icons.", "The check marks, crosses and waiting icons are gone from the details panel: the colours say it." },
    } },
    { "0.45-alpha", {
        { "Plain food as a bar.", "In the details panel Plain food is now a bar like Buff food and Drinks: \"12 left\", full at 20 or more, red below 5, yellow below 10, green from 10, with the same check or cross." },
    } },
    { "0.44-alpha", {
        { "Bars that look like the game's.", "The details panel's bars now use the fill of the game's own modern health bars, darker on the left and lighter on the right, in the game's muted green, yellow and red, instead of the older texture with a bright stripe along the top. On a client without that texture they keep the older one." },
    } },
    { "0.43-alpha", {
        { "Bars fill with what you have left.", "In the details panel every bar now works like a health bar: full and green is good, short and red is running out. Bags read \"8 / 54 free\" and fill by free slots; Buff food and Drinks fill by what is left (full at 20 or more). The colours change at the same points as before." },
        { "Fewer icons.", "A yellow row has no icon now; the check and the cross stay, and so does the waiting icon for a value that is unknown or not here yet." },
    } },
    { "0.42-alpha", {
        { "Status icons in the details panel.", "A narrow column between label and value shows the game's ready check icons on every row that says whether something needs attention: a green check (all good), a yellow alert (getting low, fix it soon), a red cross (fix it before the run) or the waiting icon (unknown, or not here yet). Rows that don't say that, such as Plain food or Equipment, leave it empty." },
        { "Unspent talent points in colour.", "\"None\" in green, or \"2 unspent\" in red: one unspent point is already too many." },
        { "", "A row the details panel has no value for says \"Unknown\" instead of \"None\", so it can't be mistaken for \"no unspent talent points\"." },
    } },
    { "0.41-alpha", {
        { "Food and drink bars.", "In the details panel every bar now fills as something needs attention. Bags read \"46 / 54 full\". Buff food and Drinks are bars too, with \"3 left\" on them: the bar fills as they run out (empty at 20 or more), red below 5, yellow below 10, green from 10. Plain food is a number. No Drinks row for a player without mana." },
    } },
    { "0.40-alpha", {
        { "Empty slots say when they can be filled.", "In the details panel, an empty Neck, Finger, Trinket or Back slot shows \"Available from level 15\" instead of \"Not equipped\" while the player is below the lowest level any item for that slot requires on WoW Forever: Neck 13, Finger 15, Trinket 18, Back 3. Other empty slots still say \"Not equipped\"." },
        { "Bag fullness bars.", "In the details panel, Bags and each type of special bag are now a bar as low as a line of text, filled by how many slots are taken, with \"22 / 54\" (taken slots / all slots) on it: green up to 60% full, yellow below 80%, red from 80%. Food and Drinks stay text." },
    } },
    { "0.39-alpha", {
        { "A details panel.", "The minimap button now opens two panels for you: the new details panel on the left and the panel with everything AllSet knows on the right. The details panel shows only what you need to know, without sources, ages or versions: Player (name, class, level, location), Talents (unspent talent points), Bags (\"Bags: 32 of 54 free\", one row per type of special bag such as \"Reagent Bag: 4 of 6 free\", \"Food: 51x Buff, 10x Plain\", \"Drinks: 0x Mana\", no Drinks for a player without mana) and Equipment (every slot, for example \"Shoulder: Sterling Silver Shoulders (Level 27, Durability 100%)\", or \"Not equipped\"). It is a first version; it will become the panel players see by default. Like the other panel, its categories open and close, and it can be dragged anywhere; each panel keeps its own place and opens there from then on. A badge still opens the full panel." },
    } },
    { "0.38-alpha", {
        { "A Network category in the panel.", "Closed at first, like Cache, and the same in every player's panel. It shows AllSet's own messages: how many it sent and received per second in the last minute, how many whole rows and how many KB, and the average size of a row; how long answers take to arrive after a check and how long a row takes from the ask until it is complete, on average and at worst, with whose; problems (messages the game throttled, messages given up, messages waiting to be sent, rows asked for that haven't come, rows half received), each \"None\" when there is none; and the three largest messages by type." },
        { "The panel's headline says what it is:", "\"Thorlas Verringtan (AllSet Debug Panel)\", on one line, instead of the name with \"AllSet\" below it." },
    } },
    { "0.37-alpha", {
        { "One Equipment category.", "Durability and Item level are now one category in the panel, with one row per equipment slot: the item's name, its item level and its durability, for example \"Chest: Robe of the Moccasin · iLvl 27 · 55 of 55 (100%)\", or \"Not equipped\". Rings, trinkets and other items without durability show only the name and item level. While your game hasn't loaded an item yet, the row shows its item ID until it has. The durability check works as before." },
        { "Fewer messages.", "Equipment travels as one row instead of two, so the first check of a session asks for one row fewer per player. A player on AllSet 0.36 or older shows Equipment as Unknown, older AllSet, and isn't judged on durability until they update." },
    } },
    { "0.36-alpha", {
        { "Cache counts real changes.", "A value is written to the cache only when it changes. Before, the open panel wrote every value of the player it shows twice a second, so Most written keys showed game.status, game.class and game.classFile \"every 0.6 s\" while nothing had changed. Now Most written keys, Last update and Oldest value say how often and when a value really changed, and a value's age in the panel (\"· local, 4 min ago\") is the time since it last changed. Your own rows read again before every answer, and fingerprints heard again in a hello, are no write either unless they changed." },
    } },
    { "0.35-alpha", {
        { "AllSet keeps up on a bad connection.", "A query, an ask or a part of a row that gets lost or arrives late is made good: players whose answer didn't arrive are asked again three times, 5 seconds apart, and a row that hasn't arrived 8 seconds after it was asked for is asked for again, up to six times. A late answer still corrects the badge, and if your check said \"Not installed\" for that player, you get one line in chat saying they have AllSet." },
        { "A heartbeat.", "Every AllSet in a group sends its hello once a minute, whether or not anything changed. A lost hello, a lost update or a player who zoned during a check is made good within a minute." },
        { "An AllSet that goes silent is noticed.", "When nothing has been heard from a player's AllSet for about 2.5 minutes while they are online, your AllSet asks them again; no answer turns their badge to No AllSet, with one line in chat. Not while the game blocks every add-on message (restricted content), and not right after your computer wakes from sleep." },
        { "Boss fights don't lose updates.", "An update blocked by the game for longer than a minute still goes out when the game allows it again." },
        { "Raids, realms and encounters.", "Messages waiting to be sent when a party becomes a raid now go to the raid, not to your old subgroup. Players from other realms with the same name are told apart, and their rows are asked for once. In an encounter, when the game hides names and GUIDs, AllSet keeps what it knew instead of forgetting the group or showing \"raid4\" as a name." },
        { "A player whose AllSet is newer than yours", "is shown as \"Unknown, newer AllSet\" instead of \"older\", and is never told to update." },
    } },
    { "0.34-alpha", {
        { "A changed row can't be replaced by an older copy.", "When a player changed something (turned an add-on on, looted) while their previous row was still on its way, the older copy could arrive last and replace the new one. Their panel then showed the old values and waited for a row that wasn't asked for again until the next check. Now only the row the player announced last is kept." },
        { "Players who left stay gone.", "A message a player sent just before leaving the group no longer brings them back into the Cache category." },
        { "Cache counts only what holds a value.", "Values, Values per player and Oldest value no longer count keys that were cleared (such as a player's rows after they stopped answering)." },
    } },
    { "0.33-alpha", {
        { "A Cache category you can read.", "The panel's two cache categories are now one, Cache, the same in every player's panel. It answers: how many values AllSet holds (local and network) and how much space they take, when the last value was written and which value is oldest, which players are in sync and why the others aren't (\"Missing: Brannock (No AllSet)\"), which values the game didn't give and why (\"food · game not in English\", \"unspentTalentPoints · secret value\", \"itemLevels · item not loaded: Shoulder\"), how many values each player has, and the three keys read and written most and least, with how often (\"durability: 38 writes · every 30 s\"). The per-row fingerprints, asks and parts are gone; a Network category will follow." },
        { "", "When the game doesn't give a value, each player's AllSet now also sends why." },
    } },
    { "0.32-alpha", {
        { "Buff food counts at any level.", "Forever's cooked buff food (Boiled Clams, Westfall Stew, Redridge Goulash and so on) mostly requires level 1 or 5, so a level 22 player's buff food showed as 0. Any food that makes you well fed now counts as buff food, whatever its level. Plain food and drinks still count only when they require at most 15 levels below yours." },
    } },
    { "0.31-alpha", {
        { "Item level in every player's panel.", "A new Item level category, below Durability, lists every equipment slot in order, Head to Tabard, with the item level of what is worn there, for example \"Main Hand = 31\", or \"Not equipped\" for an empty slot. The levels come from each player's own AllSet, like durability, and stay current while the panel is open: a gear change goes out at most once every 30 seconds. Item level is shown, never judged. Players whose AllSet is older show \"Equipped items: Unknown, older AllSet\"." },
    } },
    { "0.30-alpha", {
        { "The panel fills your screen in columns.", "The categories flow into as many columns as it takes to fit your screen's height, so you don't have to scroll. Values are wider, so \"· local, 0 s ago\" no longer wraps onto a second line." },
        { "Move the panel", "by dragging it. It opens where you left it from then on, for every player and after a reload." },
        { "One row per kind of bag.", "Bags shows \"Normal bags\", then one row per type of special bag (\"Soul Bags\", \"Quivers\", \"Reagent Bags\"), each added up. Every player's AllSet now adds up its bags before sending, so a player on 0.29-alpha or older shows \"Unknown, older AllSet\" under Bags until they update." },
        { "A shorter Player category:", "Name, Class (the game's word only, \"Paladin\"), Level, Role and Location. Name for whispers, GUID, Unit, Within 40 yd and Status are gone, and AllSet no longer measures the distance." },
        { "A shorter AllSet category:", "Version (the version number, or \"Not installed\") and Protocol Version. State, Last check, Answer, Badge shown since, Offline since and Waiting for a changed row are gone." },
    } },
    { "0.29-alpha", {
        { "Food counts again.", "Food in your level range, such as Mutton Chop, showed as 0. The game can show an item's tooltip before its \"Use:\" line has loaded, and AllSet then took the item for \"not food\" for the rest of the session. Now it asks the game for the item and reads it again. AllSet also recognises food and drink by the game's own Food & Drink item type instead of the words \"remain seated\"." },
    } },
    { "0.28-alpha", {
        { "Badges are AllSet's own painted icons.", "Ready: the thumbs-up on green. Not ready: a thumbs-down on yellow. No AllSet: a thumbs-down on red. Checking: an hourglass on blue. Offline: plain grey. Not ready and no AllSet keep the orange frame outline." },
        { "", "Badges are a little larger (20 instead of 16 pixels), so the icons stay readable." },
    } },
    { "0.27-alpha", {
        { "One panel for every player.", "A click on a badge opens that player's panel, the collapsible tree like the Statistics tab, with everything AllSet knows about them. The old details window is gone; everything it showed is in the tree. The minimap button opens your own panel." },
        { "", "The panel shows facts, not verdicts: no Rules category, no \"Shown as\" line and no orange values. Whether a player is ready stays on the badge and in the chat line." },
        { "", "New Talents category with the unspent talent points. Categories run Player, AllSet, Talents, Durability, Food and drink, Reagents, Bags, AddOns, then Cache and Cache, whole group, which start closed." },
        { "", "Names appear as the group frames show them (\"Thorlas Verringtan\", not \"Thorlas-Verringtan\"), in the panel, on badge tooltips and in chat lines. The panel adds \"Name for whispers\" with the name AllSet whispers to." },
        { "", "Every key sits in one column and long keys and values wrap between words." },
        { "", "Durability lists only the equipped items, without an \"Items with durability\" row." },
        { "", "/allset debug is gone. To see your own panel, click the minimap button." },
    } },
    { "0.26-alpha", {
        { "Hunter pet food is back.", "0.25-alpha was built from an older change and left out the pet food count that came with 0.24-alpha. This version has everything 0.24-alpha had." },
        { "", "A late change can no longer be released after a newer one." },
    } },
    { "0.25-alpha", {
        { "", "Released by mistake from an older change: the same as 0.24-alpha without hunter pet food. Update to 0.26-alpha." },
    } },
    { "0.24-alpha", {
        { "The debug panel is a tree, like the Statistics tab.", "Each group is a category bar you click to close or open: Player, AllSet, Cache, Rules, Bags, Durability, Reagents, Food and drink, AddOns and Cache, whole group. In Cache, every shared row (addons, unspentTalentPoints, bags, durability, reagents, food) is a subcategory of its own with the small plus/minus button. What you close stays closed, for every player and after a reload." },
        { "", "Everything the debug panel showed is still there, and every value still ends with where it came from and how old it is. What used to sit in a group's heading is now its first row: \"Normal bags\", \"Items with durability\", \"Loaded add-ons\", and the reagent's source and age on \"Count\"." },
        { "Hunter pet food.", "A hunter's \"Food and drink\" line now ends with how much food their pet eats and still likes, for example \"10 buff food, 30 plain food, 40 drinks, 25 pet food\". The game says what the pet eats, so it follows the pet's own diet (meat, fish, bread, fruit, cheese, fungus). Food more than 20 item levels below the pet's level doesn't count, because the pet gets little happiness from it. While no pet is out the line says \"no pet out\"." },
        { "", "The debug panel's Food and drink group has a Pet food row for hunters, with its source and age." },
        { "", "Pet food goes out with every answer and at most every 30 seconds when it changes: after loot, eating, summoning or dismissing a pet, or the pet levelling up. It never makes a player not ready. Other classes send nothing." },
    } },
    { "0.23-alpha", {
        { "AllSet has a button on the minimap.", "The round thumbs-up button on the edge of the minimap shows that AllSet is loaded. Click it to check the group, the same as /allset. Drag it to move it around the minimap; it stays where you leave it. Hide it with /allset minimap off and bring it back with /allset minimap on." },
    } },
    { "0.22-alpha", {
        { "Food and drink in every player's details.", "A new line under \"Durability\" shows how much a player carries that fits their level, for example \"Food and drink: 5 buff food, 20 plain food, 40 drinks\". Buff food is food that makes you well fed; plain food and drinks only restore health or mana. Conjured food and water count as plain food and drinks, and food that restores both health and mana counts as plain food and as a drink. Warriors and rogues have no mana, so their line has no drinks: \"10 buff food, 30 plain food\". The class reagent line (Ammo, Soul Shard, Ankh, Rebirth seeds) moves below it, so every other line stays in its place for every class." },
        { "", "Only food and drink that fits the player counts: its required level is at most their level and no more than 15 levels below it, so a stack of level 1 bread doesn't count for a level 40 player, but the best water a vendor sells still counts at level 60." },
        { "", "The debug panel has a new Food and drink group with Buff food, Plain food and Drinks (no Drinks for players without mana), each with its source and age." },
        { "", "Food and drink is shared like bag space: a change goes out at most once every 30 seconds, and every check reads it fresh. It never makes a player not ready. Players whose AllSet is older show \"Food and drink: Unknown, older AllSet\", and players whose game isn't in English show \"Unknown\" for now." },
    } },
    { "0.21-alpha", {
        { "Class reagents in every player's details.", "Hunters, Warlocks, Shamans and Druids get one more line under \"Unspent talent points\" with the one reagent a dungeon run can't do without: \"Ammo: 1400\" (what's in the ammo slot), \"Soul Shard: 14\", \"Ankh: 3\" or \"Rebirth seeds: 12\". Rebirth seeds count only the seeds for the Rebirth ranks the druid knows. The line shows up once the player knows a spell that uses the reagent, so a Shaman below level 30 gets no Ankh line. Other classes have no such line." },
        { "", "A player who carries none of their reagent is not ready: orange badge, the count in orange, and \"no Ankh\" in your chat line. Post to group tells them \"restock Ankh\". Turn this off with /allset reagents off." },
        { "", "The debug panel has a new Reagents group: the reagent, its item IDs, the count and the list version." },
        { "", "The count goes out with every answer and at most every 30 seconds when it changes. A change never brings a badge back or writes a chat line. Players whose AllSet is older show \"Unknown, older AllSet\"." },
    } },
    { "0.20-alpha", {
        { "Durability in every player's details.", "A new line under \"Unspent talent points\" shows the equipped item with the lowest durability, for example \"Durability: Lowest 18% (Chest)\", or the broken items by name: \"Broken: Feet, Hands\". Players with nothing that has durability equipped show \"No items with durability\"." },
        { "Worn-out gear makes a player not ready.", "An equipped item below 30% durability, or a broken one, turns the badge orange, and the line shows the minimum: \"Lowest 18% (Chest), min. 30%\". The chat line names the item (\"Chest at 18% durability\", \"Feet, Hands broken\"), and Post to group asks the player to repair. Set your own minimum with /allset durability 50, or turn it off with /allset durability off." },
        { "", "The debug panel has a new Durability group: every equipped item that has durability, in slot order, with its current and maximum durability, for example \"Chest = 18 of 100 (18%) · network, 12 s ago\". Items below the minimum are orange." },
        { "", "Durability is shared like bag space: a change (a death, a repair, new gear) goes out at most once every 30 seconds, and every check reads it fresh. Players whose AllSet is older show \"Durability: Unknown, older AllSet\" and aren't judged on it." },
        { "", "AllSet now keeps to the game's limit on hidden add-on messages by itself and folds new requests into ones still waiting, so a raid filling up quickly sends fewer messages and none are refused." },
    } },
    { "0.19-alpha", {
        { "Bag space in every player's details.", "A new group under \"Unspent talent points\" shows how much room a player has: \"Bag space: 12 of 80 free (15%)\" for the backpack and every normal bag, then one line per special bag type, such as \"Soul Bag: 4 of 24 free (17%)\", \"Quiver\" or \"Herb Bag\". Bags of the same type are added up, and the names are the game's own words. A player with no special bags gets only the first line." },
        { "", "The debug panel has a new Bags group: every bag slot (Backpack, Bag 1 to 4, Reagent bag) with its free and total slots and its type, or \"No bag\"." },
        { "", "Bag space is shared like the add-on list. A change goes out at most once every 30 seconds, and every check reads it fresh. A bag change never brings a badge back or writes a chat line. Players whose AllSet is older show \"Bag space: Unknown, older AllSet\"." },
    } },
    { "0.18-alpha", {
        { "The debug panel shows where every value came from and how old it is.", "Each value ends with its source and age, for example \"Westfall · local, 3 s ago\" or \"Version 0.17-alpha · network, 2 min 9 s ago\". Local means your own game told AllSet; network means the player's AllSet sent it. Rule results have no age: they are worked out fresh every time." },
        { "\"Group table\" is now \"Cache\".", "For each shared row it shows when it entered, the fingerprint heard, held and asked for (with how many asks this session), and how many parts of a row are on their way. A new last group, \"Cache, whole group\", shows how many players and values AllSet holds, the last write, and the asks, rows and messages still on their way." },
        { "", "Under the hood, every value the badges, details, chat lines and debug panel show is now read from one place, for you and for everyone else. Nothing changes in what AllSet sends." },
    } },
    { "0.17-alpha", {
        { "The details panel is now the debug panel.", "Clicking a player's name in their details opens the same panel as before, now titled \"Debug panel\". The name's tooltip reads \"Click: debug panel\"." },
    } },
    { "0.16-alpha", {
        { "\"Within 40 yd\" works.", "The game never told AllSet whether a player is in range, so details never said \"(within 40 yd)\". AllSet now measures the distance itself. Where the game won't say, the details panel shows \"Within 40 yd: Unknown\" instead of \"No\"." },
    } },
    { "0.15-alpha", {
        { "All details about a player, one more click away.", "Click the player's name in their details to see everything AllSet knows about them, grouped: Player (GUID, unit, class, level, role, location, within 40 yd, status), AllSet (state, what their badge shows, version, protocol, your last check and their answer, times), Group table (each shared row with its fingerprints), Rules (each rule: Pass, Fail, Off or not judged, and why) and AddOns (every add-on with its state). It stays current while it's open and scrolls when it's taller than the screen. Closing the details closes it too." },
        { "", "With /allset debug you can open it for yourself." },
    } },
    { "0.14-alpha", {
        { "Every add-on in a player's details.", "Under \"AddOns: N of M loaded\" you now see all of the player's add-ons: first the ones that aren't loaded (with their state, orange when required), then every loaded one (\"Loaded\")." },
    } },
    { "0.13-alpha", {
        { "/allset debug lets you try AllSet alone.", "While you're not in a group, your own badge shows on your player frame, with the same colours as in a group. Click it for your own details: location, status, unspent talent points and add-ons. /allset require and /allset talentpoints change your badge right away, and [Post to group] prints only in your own chat." },
        { "", "Debug sends nothing. It ends when you type /allset debug again, join a group or reload." },
        { "", "/allset alone now points to /allset debug." },
    } },
    { "0.12-alpha", {
        { "Unspent talent points make a player not ready.", "Their badge turns orange, their details show \"Unspent talent points: 2\" in orange, and your chat line and [Post to group] name them (\"spend 2 unspent talent points\"). Every player's details show the number, 0 included." },
        { "", "A player who levels up or spends points is updated right away, with one short message and no new check." },
        { "", "/allset talentpoints off turns this off (and on turns it back on); the number still shows." },
        { "", "Players whose AllSet is older than this version show \"Unspent talent points: Unknown, older AllSet\" and aren't judged on it." },
    } },
    { "0.11-alpha", {
        { "", "AllSet's icon is sharper: the gauntlet fills more of the icon, with stronger contrast and darker corners." },
    } },
    { "0.10-alpha", {
        { "", "AllSet has its own icon in the AddOns list and in the add-on menu next to the minimap: an armoured gauntlet giving a thumbs-up." },
    } },
    { "0.9-alpha", {
        { "", "No changes for players. Inside, every hidden message AllSet sends is defined in one place (Messages.lua), and the tests check every message against it. The messages on the wire are the same as in 0.8-alpha." },
    } },
    { "0.8-alpha", {
        { "", "The description in the game's AddOns list says what AllSet does now: badges for has AllSet, no AllSet, not ready and offline, each player's details, and required add-ons." },
    } },
    { "0.7-alpha", {
        { "Every player's details show their add-ons.", "\"AddOns: 12 of 14 loaded\", then each add-on that isn't loaded with its state (Disabled, Out of date and so on). Required add-ons that fail are orange and say \"required\"; one that isn't installed shows as \"Missing, required\"." },
        { "", "/allset require also finds add-ons your group members have, not only your own." },
        { "", "Changing your required list sends nothing to the group: badges and details update right away from what AllSet already knows." },
        { "", "Checks are lighter: after the first check of a session, each player answers with one short message, and add-on lists are sent again only when someone's add-ons change." },
        { "", "When a player turns on an add-on or reloads with different add-ons, their details and your chat line update by themselves." },
        { "", "Players whose AllSet is older than this version show \"AddOns: Unknown, older AllSet\". Everyone needs this version for add-on checks; the old messages are gone." },
    } },
    { "0.6-alpha", {
        { "", "No changes in the game. The download no longer contains the install scripts by mistake (0.4-alpha and 0.5-alpha did), so the install scripts accept it again. From this version on, new versions are on GitHub only, not on CurseForge." },
    } },
    { "0.5-alpha", {
        { "", "No changes for players. Inside, AllSet now keeps three things apart: what players reported, the rules that judge it (Rules.lua, with the rules AllSet ships in one table) and what badges, the overlay and chat lines show. This prepares sharing more about each player later." },
    } },
    { "0.4-alpha", {
        { "No false \"No AllSet\" when messages are held back.", "The game can refuse add-on messages when too many are sent at once or in restricted content. AllSet now sends them again instead of losing them, and an answer that arrives after the 3-second wait still turns that player's orange badge green (or \"Not ready\", with their add-ons). [Post to group] uses the corrected result." },
        { "", "Lighter in raids: a burst of group changes or answers is handled once per frame instead of once per event, and players who leave the group are forgotten." },
    } },
    { "0.3-alpha", {
        { "Required add-ons.", "Keep a list of up to 10 add-ons everyone in your group must have: /allset require <name> adds one of your own add-ons (part of its name is enough), /allset unrequire <name> removes one, /allset addons shows the list. The list is saved for your account." },
        { "", "With a list, every check also asks each player's AllSet about those add-ons. A player who has AllSet but is missing one, or has it disabled, out of date or unable to load, gets the orange badge. Their overlay says \"Not ready\" and lists only the add-ons that fail, in the AddOns menu's words." },
        { "", "Your chat line names them, for example \"Not ready: Cira Moonwhisper (BugSack: Disabled)\". [Post to group] tells each of them what to do: \"turn on BugSack in the AddOns menu\", \"install Details\"." },
        { "", "When a not-ready player reloads, AllSet checks again by itself, so they turn green once their add-ons are fixed." },
        { "", "Players whose AllSet is older than this version can't report add-ons; they show \"Required add-ons: Unknown, older AllSet\"." },
        { "", "With an empty list (the default) nothing changes." },
    } },
    { "0.2-alpha", {
        { "", "No changes for players. First version on the CurseForge alpha channel, for testers." },
    } },
    { "0.1", {
        { "", "First release, for WoW Forever." },
        { "", "/allset puts a badge on every player in your group frames: has AllSet, doesn't have it, offline, or checking." },
        { "", "Click a badge for that player's details: role, level, class, AllSet, location and status (online, AFK, dead, ghost, or offline and for how long). The details stay current while open." },
        { "", "One private chat line after each check, with [Post to group] to tell the missing players where to get it. Long lists go over several lines; nothing is cut short." },
        { "", "Checks again by itself when someone joins or comes online, if you've run a check this session. A player who installs AllSet turns green as soon as they log in." },
        { "", "Green and grey badges go away after 2 minutes; orange ones stay. Right-click a badge or type /allset hide to hide them all. Badges are hidden during combat." },
        { "", "Works in parties, raids and instance groups. Also in the add-on menu next to the minimap." },
    } },
}
