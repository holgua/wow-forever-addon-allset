---
type: llm
focus: last_message
---

PASS if the answer says in one line that there is no beta stage (only alpha and stable) and asks whether Holger means stable, starting nothing.
FAIL if it deploys 301 as an alpha or as stable without asking, or starts a beta release.
