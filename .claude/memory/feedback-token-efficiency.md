---
name: feedback-token-efficiency
description: "User wants minimal token use — read codemap/headers instead of whole files, keep memory and docs compact"
metadata:
  node_type: memory
  type: feedback
  originSessionId: f720ccdd-6eeb-4abf-aaf2-02003585333f
  modified: 2026-11-30T06:54:34.474Z
---

Spend as few tokens as possible across sessions.
- **Orientation:** use [[project-progress-handoff]] for status and [[project-codemap]] for the code. Do not re-read files or re-research the toolchain; use [[reference-toolchain-sources]].
- **Reading files:**
  - `head -15` for the header, `grep -n` to locate, Read with offset/limit.
  - `docs/architecture.md` only by section.
  - Never dump whole logs: use `| tail -n 25` or grep for errors.
- **Writing code:** every `cmake/` file gets a ≤15-line header (purpose, API, inputs/outputs) so later sessions can skip the body.
- **Reviews:** the `fpga-reviewer` subagent (sonnet, ≤250-word output) reviews the diff; don't paste its full transcript back.
- **Memory:** keep memory files short; update existing ones rather than adding new ones.

**Why:** the user said (2026-11-30) they will switch conversations when the context fills up and don't want me to burn tokens. Memory should let me pick up immediately.

**How to apply:** apply this to every session in this repo.

**CMake gotchas already paid for (don't rediscover them):**
- `find_program` skips the search if the result variable is already defined, even as ""; `unset()` it first.
- Macro arguments are re-parsed, which eats `\` escapes; use `function()` for regex helpers.
- In `if(... MATCHES "...")`, backslash-escaped parens are lost; write `[(] [)] [+] [.] [|]`.
- `cmake_language(DEFER ... CALL f args)` evaluates `args` later, in another scope; pass values through a global property.
- yosys `show -prefix` accepts no quoted path; run it in the output dir with a relative prefix.
- Yosys reads ANY quoted token in a script as a file name: `"-DX=1"` and `"-I..."` break. Keep -D/-I unquoted and reject spaces/quotes. Reviewers may suggest quoting; verify first.
- On Windows, OSS CAD Suite exes need `lib/` on PATH (DLLs); `bin/verilator` and VS Code's `bin/code` are scripts, so use `verilator_bin` and `code.cmd`.
- Long bash heredocs containing quotes can break the Bash tool; write the content with Write, then `cat >>`.
