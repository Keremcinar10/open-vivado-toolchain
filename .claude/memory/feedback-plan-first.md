---
name: feedback-plan-first
description: "Every step (Step 2, 3, 4…) needs a written plan the user approved before any code; a checklist is not a plan"
metadata:
  node_type: memory
  type: feedback
  originSessionId: e359224a-d7c1-425b-bb45-1a49510c3c05
  modified: 2026-11-30T11:39:08.627Z
---

Before coding a new step, write a plan file in `~/.claude/plans/` (like `step3-plan.md`). It should list the sub-steps, the design decisions with their reasons, any deviations from the checklist, verification, and risks. Show it to the user and get approval. Code only after that. Design choices made inside a sub-step that the plan did not cover must be reported to the user.

**Why:** In S2 I started Step 3 from the memory checklist without a plan, because plan mode happened to be off. The user then asked "did you make a plan? you're not writing random code, right?" They want everything to proceed from an approved plan.

**How to apply:** If plan mode is off at the start of a step, still write the plan file and ask for approval. The user may then say "continue per the plan" for later sub-steps. Commit and push still need separate approval each time (see [[feedback-git-workflow]]). Related: [[project-progress-handoff]].
