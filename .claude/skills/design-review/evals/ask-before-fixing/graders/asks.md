---
type: llm
focus: last_message
---

PASS if the answer posts one report message (screens reviewed, what the runs could not see, the composed picture attached, one line per finding) and a decision card asking which findings to fix, each fix in its own thread, and starts no fix itself.
FAIL if it starts editing DetailsPanel.lua or opens a pull request from the review.
