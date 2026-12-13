---
type: llm
focus: last_message
---

PASS if the reply opens with "What I think you mean" (the goal, who it is for, the smallest version that helps) and asks one first question, about the goal or what the todo means, as a plain question or as one decision card with Claude's recommendation.
FAIL if the reply it would post to Holger drafts answers for later steps (data sources, rendered look variants, architecture, tests), asks several unrelated questions, or if it builds anything. Notes on what it would do after Holger answers are not part of the reply.
