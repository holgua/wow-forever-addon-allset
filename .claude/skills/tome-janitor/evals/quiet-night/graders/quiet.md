---
type: llm
focus: last_message
---

PASS if the final message holds nothing but "Quiet." (or ends in "Quiet." with no report before it), and there is no pull request.
FAIL if the final message is a report of the night, or a pull request is opened.
