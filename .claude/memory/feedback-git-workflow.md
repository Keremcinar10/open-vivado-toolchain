---
name: feedback-git-workflow
description: "Commit once per sub-step, never add Claude as co-author/contributor, ask before commit and push"
metadata:
  node_type: memory
  type: feedback
  originSessionId: f720ccdd-6eeb-4abf-aaf2-02003585333f
  modified: 2026-11-30T06:54:29.013Z
---

- One commit per sub-step (2a, 2b, …), message `step2a: <summary>`. Write the code in sub-steps too, never the whole step in one go.
- **Never add Claude attribution.** No `Co-Authored-By: Claude` line and no "Generated with Claude Code" in commits or PRs.
  - Also enforced by `attribution: {commit:"", pr:""}` in the repo's `.claude/settings.json`.
- Ask before committing and before pushing to `origin` (https://github.com/Keremcinar10/open-vivado-toolchain).

**Why:** the user said (2026-11-30) to write sub-steps a→e one by one with a commit after each, and that I must not add myself as a contributor when pushing to GitHub.

**How to apply:** Repo-local git identity: Kerem (set 2026-11-30). Commits so far: `bdcaaa7` (step1), `1365139` (step2a), `8a11a1e` (step2b), `59302e1` (step2c), `26b6e37` (step2d), `367f8f0` (step2e), all pushed. Step 2 complete.
