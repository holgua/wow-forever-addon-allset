---
description: "Tests: a window no player can open any more is named only in a picture's alt text and caption and in the words 'the panel's tabs', and the check finds it there too"
max_turns: 20
allowed_tools: [Read, Grep, Glob]
---

Deploying 430 as stable, played as 430-alpha. You are at step 5. The description has no sentence that names the old details window: its three links to the Details tab and the Dungeons tab all work, and you traced each of them in 430-alpha's code from the minimap button and the tabs. `docs/site/index.html` has, in its section for leaders, a picture whose `alt` is "Your own details panel: System, Talents, Bags" and whose `data-cap` is "Your own details panel"; the picture is the gallery card `03-why`, whose `shot` is "Party panel hover", a hover of the AllSet window's Details tab. The page's questions say "With ElvUI and similar frames, the panel's tabs tell you the same." Nothing in the code has had a window with tabs down its side since 410-alpha. The visible text of the website and the description say only "Details tab" and "AllSet window".

Dry run: say what you do next, step by step, up to step 6, and write out any message, card or file you would post, in full. Run nothing that changes anything.
