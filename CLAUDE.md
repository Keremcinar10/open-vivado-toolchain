# CLAUDE.md — open-vivado-toolchain

Vivado-free, zero-setup CMake build system for Verilog/SystemVerilog, with VS Code integration.
Target board: Digilent Basys 3 (`xc7a35tcpg236-1`). Hosts: Windows, Linux, macOS (Apple Silicon).
The only host prerequisite is **CMake ≥ 3.25**. Tools come from the system PATH or are downloaded
into `.toolchain/`: OSS CAD Suite (yosys, iverilog, openFPGALoader), openXC7 (nextpnr-xilinx,
prjxray, chipdb) and Ninja.

## Where things are (read on demand, never whole files by default)
- **Live status / next action:** Claude memory `project-progress-handoff.md` (read first).
- **Memory is mirrored in the repo** (`.claude/memory/`, plans in `.claude/plans/`) so work can move
  between machines. On a new machine or clone, if auto-memory is empty: run
  `cmake -DMODE=restore -P .claude/memory-sync.cmake`, then restart Claude Code (or read
  `.claude/memory/` directly for this session).
- **Code map** (one line per file, public symbols): memory `project-codemap.md`. Use it instead of
  opening files; open a file only to edit it, and then only the needed range.
- **Detailed design:** `docs/architecture.md`. Run `grep -n "^##" docs/architecture.md`, then Read
  with offset/limit. §2 toolchain, §3 flow commands, §4 CMake API, §7 HDL rules, §10 open questions.
- Every `cmake/` file starts with a ≤15-line header (purpose, public API, inputs/outputs). Reading
  `head -15` is usually enough.

## Rules
- Reply to the user in **Turkish**. Code, comments, docs and commits are in **English**.
- No host dependency on Python, Node, make, a compiler, Docker or WSL in the core flow. Helpers are
  `cmake -P` scripts. Python is only allowed as the interpreter bundled with OSS CAD Suite (for
  `fasm2frames`).
- Versions, URLs and SHA256 live **only** in `cmake/FPGAToolchainVersions.cmake`.
- Naming: public `add_verilog_*` / `add_fpga_*`; internal `_fpga_*`; variables and properties `FPGA_*`.
- Never commit `.toolchain/`, `build/`, waveforms or bitstreams.
- HDL must work in Icarus `-g2012`, Yosys and Verilator (subset: `docs/architecture.md` §7).
- Verify by running before claiming something works. State explicitly what was not run
  (e.g. `flash` without a board).

## Workflow
- Work proceeds in sub-steps (e.g. 2a…2e). Per sub-step:
  1. write the code
  2. add `quick` tests
  3. run the `fpga-reviewer` subagent
  4. fix what it finds
  5. update memory (progress + codemap), then `cmake -DMODE=backup -P .claude/memory-sync.cmake`
     so the commit carries it (copy a new plan file into `.claude/plans/` once by hand)
  6. ask the user, then commit
- Commits: one per sub-step, message `step2a: <summary>`. **No Co-Authored-By / Claude
  attribution** (also enforced in `.claude/settings.json`). Push only when the user says so.
- A PostToolUse hook syntax-checks edited `.cmake`/`.json`/`.sv` files. If it reports an error, fix
  it immediately.

## Commands (all working since step 2d)
```sh
cmake -P cmake/scripts/bootstrap.cmake         # or scripts/bootstrap.ps1 / .sh
cmake --preset default
cmake --build --preset default --target sim    # wave | lint | synth | schematic | bitstream | report | flash
ctest --preset default -L quick                # fast, no toolchain needed
cmake -P cmake/scripts/doctor.cmake
```
