---
name: feedback-keep-memory-updated
description: "User wants Claude to always know where it left off across conversations, so keep the progress memory current after every step"
metadata:
  node_type: memory
  type: feedback
  originSessionId: f720ccdd-6eeb-4abf-aaf2-02003585333f
  modified: 2026-11-30T13:53:38.352Z
---

Keep [[project-progress-handoff]] current. After each completed step, and before ending a turn mid-step, update:
- "Current position" and "NEXT ACTION"
- the checklist
- the session log (dated)

Also update [[project-codemap]] for every file added or changed (one line each). The roadmap lives in the progress file (CLAUDE.md no longer has one). New durable facts go into their own memory files, such as newly pinned SHA256s into [[reference-toolchain-sources]] and environment changes into [[user-dev-environment]].

**Mirror to the repo:** the user wants to continue on other computers, so memory is mirrored in the repo (they chose a verbatim copy in the public repo, 2026-11-30). After updating memory, run `cmake -DMODE=backup -P .claude/memory-sync.cmake` and commit `.claude/memory/` (and `.claude/plans/`) together with the sub-step. Copy a new plan file into `.claude/plans/` once by hand; backup refreshes it after that. On a new machine: `cmake -DMODE=restore -P .claude/memory-sync.cmake`.

**Why:** the user said (2026-11-30) they will switch conversations and want Claude to always remember where it left off, what was done before, and what to do next.

**How to apply:** at the start of a conversation about this repo, read the progress file first and continue from its NEXT ACTION without re-researching. Treat updating it as part of the definition of done for every step.

**Push memory too (2026-12-14, S8):** the user said progress updates must be on GitHub so another computer can pick up where we left off. Memory-only mirror commits (no code) may be committed AND pushed without asking; code commits/pushes still need approval ([[feedback-git-workflow]]).
