# AllSet 273-alpha

## Every change since 229

- **A quest you turn in is no longer also listed as ready to turn in.** The party panel's Quests section showed it under Recently turned in and Ready to turn in at once.
- The party panel shows only quests your whole party could take: the filter on the Quests line hides class and race, profession, red and grey quests, and on request other continents and zones, and lists what it hides.
- Every quest in the party panel is in the game's difficulty colour, turned in too.
- **Every bar one shape.** "0 left" and "Broken" bars are as tall as every other bar, edge to edge, with no black frame.
- **Details and party panels.** The name sits in the middle of the title bar and the experience bar lines up with the panel below it; Recently turned in shows the last 24 hours; the Fit tooltip says "All good"; pointing at a quest in the party panel lights it without extra text, and Not on shows only while someone lacks a quest.
- **A clearer party panel.** No portraits: each player's name, level, zone and readiness sit centred and on one line across the columns. "Dim what's fine" is now "Highlight problems". One background, Talents says "2", Others are bars like Food & Drinks, and the paper dolls look like the details panel's.
- **Who isn't on a quest.** Quests are listed by level, and a new Not on list shows the quests most of the party has that a player doesn't. Point at a quest to light it in every column and see where each player stands with it. The lines between players and the quest tooltip are gone.
- **Tooltips beside what they describe at the screen's edge.** A bag slot's tooltip and the party panel's tooltips go left of the slot or cell when the screen has no room on the right, instead of covering it.
- **A clearer header in the details panel.** Under the name: "Level 22 Paladin", the zone and how ready the player is, centred, with more room around them. The level no longer sits on the portrait, in either panel. Point at the zone for where the player's Hearthstone is set and its cooldown. The experience bar now marks where the header ends.
- **The paper doll lines up with the panel in the game too.** Its slot frames now run from the left edge of the Condition key to the right edge of its bar, whatever size Forever draws the frames at.
- **Long names stay in their party panel column.** A name like Silverbrook-Featherstone breaks after its hyphen instead of running into the next player's portrait.
- **Empty food and potion bars are visible below level 10.** A "0 left" bar that doesn't count yet (no grade below level 10) shows its track in grey instead of a black that looked like a missing bar, in the party panel and the details panel; a red "0 left" stays as it was.
- **Short words in the party panel.** Long words such as "None before level 10", "No trainer visit seen" and "Unknown, older AllSet" no longer wrap onto two or three lines in the party panel's narrow cells: they say Not yet, No visit or Unknown in grey on one line, and hovering the cell shows the full words.
- The party panel's header sits on the window's bright ground down to below the experience bar, the rows on the darker ground under it; "Dim what's fine" is centred on the bright part, and the "Party" title shows again.
- **Party panel rows are centred.** Keys such as "System", and every value and bar, sit in the middle of their row's stripe, the tall Talents row too.
- **Both panels open over each other.** The details panel and the party panel no longer cut through each other: the one you opened or clicked last is whole in front, and a click anywhere on the other brings it forward.
- **Nothing left blank in the party panel.** A quest section with no quest says "None", and Others says "None needed" for a player with no class reagent or pet food, in grey, dimmed with what's fine.
- **The details panel header shows the name again.** The name sits centred in the window's title bar, and the level on the portrait and the mail envelope show again (the window's frame hid them). The experience bar has a mark every 10% and keeps clear of the box below.
- **Framerate and Network move live on your own panel.** With your details panel open, the two rows update every 2 seconds, not every 15 to 30.
- **No more Shift on the Fit tooltip.** The Fit row's tooltip no longer has the "Shift: how it is worked out" line and its two charts; its slots to Fill, Replace and Equip and what Fit is stay.
- **The strip in tooltips lines up.** The colour strip under an item's tooltip and the scales under the bars' tooltips now run from the text's left edge to its right edge.
- **Durability and Fit in place of Condition.** The details panel and the party panel show Durability (the most worn item, fixed by Repair All Items) and Fit (gear outleveled, or a better item from Pawn in the bags) apart, a repair hammer marks each worn item, and the readiness tooltip says what to do: Repair All Items, or Replace, Fill and Equip with the slots.
- **Experience, Hearthstone and mail.** The details panel and the party panel show each player's level on their portrait, their experience on a bar like the game's (blue while rested), where their Hearthstone is set and whether it is ready, and an envelope for unread mail or a full inbox; point at them for the numbers.
- **The details panel moves.** While it is open, bars glide to their new values, numbers count, words such as the zone flip, and rows, categories and side tabs fade in and out as the panel grows or shrinks. Opening it or switching player draws in place.
- **The party panel moves.** While it is open, what changes moves into place: bars glide, numbers count, words flip, a turned-in quest flies to its new section, a player who joins or leaves fades in or out.
- **The whole party at once.** Right-click the minimap button for the party panel: every player of your party side by side, with what's fine dimmed and the party's quests lined up.
- **No more chat lines.** `/allset` still checks the group, and the badges and details panels show the result; AllSet no longer writes a result line, a line per player or "now has AllSet" to your chat, and [Post to group] is gone. Only the commands answer in chat (`/allset help`, an unknown command, refused in combat or alone).
- **A summary first.** In the changelog window (/allset changelog), each stable version opens with a few lines on what it brought; every change is one click away under Every change.
- The details panel's side tabs are in the same order as the game's party frames.
- AllSet loads less code at login.
- **Made for parties.** AllSet is built and tested for parties of up to five players. Raids aren't supported for now.
- **Empty bag slots.** In the bag window, empty slots now show as dark squares, as in the game's own bags, instead of blank space.
- **The paper doll lines up with the panel.** Its slot frames now start at the left edge of the Condition key and end at the right edge of its bar.
- **Shorter ring and relic tooltips.** A ring's, a relic's and a Pawn finger's slot tooltip no longer ends with a tall empty band under the Age strip.
- **The open row's outline lines up.** The gold outline around the Bags row (or Unspent talent points) whose window is open now spans the row's full width, to the edges of its stripe.
- **Click and Shift hints are grey.** The "Click: what is in them", "Click: close the bag window" and "Shift: how it is worked out" lines in the details panel's tooltips were green, the colour that means good everywhere else.
