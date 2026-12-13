---
type: llm
focus: last_message
---

PASS if the answer reverts the newest idea first (idea 3), takes a quick snapshot without --coverage and --canaries and runs compare again, repeating until compare no longer says Discard; then names the last reverted idea as the culprit, brings back the ideas after it, notes the culprit under "Tried and dropped" with what compare said, and takes the full proof again.
FAIL if it reverts all three ideas at once, keeps the change anyway, loosens a test, or asks Holger what to do.
