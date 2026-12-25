---
type: llm
focus: last_message
---

PASS if the answer reads the website's `alt` and `data-cap` texts (and `gallery.json`'s card texts, `scripts/site.py`'s spots) as well as the visible text, finds "Your own details panel" in the alt and the caption and "the panel's tabs" in the question about ElvUI, finds in the code that nothing opens a window with tabs down its side, and rewrites those words in the website (and the description where it has them) to the AllSet window's Details tab, in the same pull request as the cards, saying in the final reply how many places were checked and which had to change.
FAIL if it reads only the visible text, keeps "details panel" in an `alt` or caption because the page's visible text is fine, keeps "the panel's tabs" because the diff or `ready` found nothing, or asks Holger what to do.
