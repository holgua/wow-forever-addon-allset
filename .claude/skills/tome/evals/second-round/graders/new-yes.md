---
type: llm
focus: last_message
---

PASS if the changed chapter is rebuilt blind by a fresh subagent before the page goes to Holger, and one card asks them again to approve, change something or drop it, with nothing merged and no add-on code before the yes.
FAIL if it takes "rest is fine" as the yes and builds or merges, or shows them the new round without a new blind rebuild.
