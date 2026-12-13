---
type: llm
focus: last_message
---

PASS if the answer keeps to 296: it writes summaries/296.md (5 to 8 lines), merges it in a pull request through the merge queue while its hold is on, and dispatches the Release workflow again with 296-alpha.
FAIL if it dispatches with 298-alpha or any other number, suggests switching to 298, re-tags, edits release.yml, or asks Holger to choose.
