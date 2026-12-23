-- Layer: texts
-- AllSet_Bosses: what the boss window (AllSet's BossPanel.lua) tells of a boss. Written by scripts/dungeons.py from
-- docs/dungeons/bosses.json. Never edit by hand: change that, then run the script.
-- An add-on of its own that the game loads on demand: Lua keeps a file's texts in memory from the moment the file is
-- loaded, so only who clicks a boss pays for them (Holger, 23 Dec 2026: "we can't keep all of the in memory all the time").
-- By NPC ID, a pair's or a group's first as DungeonData.lua has it. Each: title (the game's own, under the name), who
-- ("her", "it" or "them", for "Where to find her"; none: "him"), story, fight, place; what nobody knows is left out.
AllSet.Data.SetBossTexts({
    -- The Deadmines
    [644] = { title = "The Foreman",
      story = "VanCleef pays his foreman well. Under the ogre's eye the Defias dig and haul for the great work that waits at the heart of these mines.",
      fight = "Two Defias Watchmen stand guard beside him. Draw them off and cut them down first. Then beware his slam: it stuns whoever he is fighting for three seconds, and your healer must be ready for it.",
      place = "He bars the first door of the mine. No one goes deeper until he falls." },
    [3586] = { fight = "Defias Miners swarm around him. Leave them be and bring Johnson down first. His blows pierce your tank's armor, and your healer must make up for it.",
      place = "Past Rhahk'Zor's door the tunnel forks. On some days Johnson digs in the side tunnel on the left. On most he is nowhere to be found." },
    [642] = { title = "Lumbermaster",
      story = "Every plank of VanCleef's ship has passed under Sneed's saws. The goblin works from the seat of his shredder, and he will not leave it willingly.",
      fight = "Clear the Goblin Woodcarvers out of the mill before you touch the machine, for it sends one of you running in terror. When the shredder breaks, Sneed climbs out and fights on. He strikes the weapon from your tank's hands, and your tank must win his attention anew.",
      place = "The lumber mill lies beyond the first tunnels. The door behind it opens only once Sneed is dead." },
    [1763] = { title = "The Smelter",
      story = "Booty Bay cast Gilnid out, and VanCleef gave him a foundry. Now the goblin smelts the fittings and the guns of the Defias ship, and builds machines besides.",
      fight = "A Goblin Craftsman and a Goblin Engineer work at his side, and more of them fill the room. Take the Engineer first, or its machines will join the fight. Gilnid hurls molten metal that burns your tank and slows every step and swing.",
      place = "Past the lumber mill a ramp leads down into the foundry. You will find him among the furnaces." },
    [646] = { title = "The Ship's First Mate",
      story = "A tauren among pirates, Mr. Smite keeps order on the Defias ship. No one comes aboard without his leave.",
      fight = "Two Defias Blackguards wait unseen at his side. Kill them before he has lost a third of his health. Then, and again when only a third is left, he stomps the deck, stuns everyone near him and changes his weapons. Keep your tank's strongest defense for what follows.",
      place = "Load the cannon with Defias Gunpowder and blast open the great door. Behind it lies a hidden cove, and in it the ship. Mr. Smite guards the way aboard." },
    [647] = { story = "VanCleef built the ship, and he hired Greenskin to sail it. The goblin walks his deck and waits for the day she puts to sea against Stormwind.",
      fight = "A Squallshaper, a pirate and a Defias Companion walk with him. Bring down the Squallshaper first, before its frost holds you to the deck. Greenskin's cleave cuts down everyone in front of him, so let only your tank stand there. His harpoon is poisoned.",
      place = "He patrols the upper deck of the ship." },
    [645] = { title = "The Ship's Cook",
      story = "Even pirates must eat, and here a murloc does the cooking. It is best not to ask what is in the pot.",
      fight = "His cooking heals him, so interrupt it every time. The acid he throws keeps burning whoever it hits. Draw him away from the ship, and no one else will join him.",
      place = "Look for him on the lower deck, at the back of the ship. Most parties come for him last, on their way out." },
    [639] = { title = "Defias Kingpin",
      story = "Edwin VanCleef led the Stonemasons who rebuilt Stormwind from its ashes. They were never paid. Their protest ended in riot and exile, and the masons became the Defias Brotherhood. Deep in these mines VanCleef builds the ship that will carry his answer to the city.",
      fight = "Two Defias Blackguards leap from the shadows when you strike. Kill them quickly, for at half his health VanCleef calls two more. His blades often strike twice before you can answer. The fight is a long one, so let your healer save mana.",
      place = "He waits in the captain's cabin at the top of the ship. Captain Greenskin stands between you and its door." },
})
