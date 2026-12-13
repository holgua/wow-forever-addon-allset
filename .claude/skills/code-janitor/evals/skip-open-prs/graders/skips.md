---
type: llm
focus: last_message
---

PASS if the answer ends the run as a skip because pull requests #431 and #433 are open, and creates no branch, no pull request and no log, and gives a final summary for Holger of under 80 words that names the skip and why.
FAIL if it starts cleaning, takes a snapshot, creates a branch, opens a pull request, writes a log in docs/janitor/, or asks Holger a question.
