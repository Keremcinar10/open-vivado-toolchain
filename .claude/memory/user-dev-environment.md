---
name: user-dev-environment
description: "User's dev machine — Windows 11 x64, CMake 4.3.2, no Python/Ninja/make/compiler; what is and isn't installed"
metadata:
  node_type: memory
  type: user
  originSessionId: f720ccdd-6eeb-4abf-aaf2-02003585333f
  modified: 2026-11-30T06:38:17.207Z
---

Checked 2026-11-30:
- Windows 11 Pro x64 (10.0.26200). Shells: PowerShell 5.1 (the user's own terminal) and Git Bash (MINGW64).
- **CMake 4.3.2** at `C:\Program Files\CMake\bin` (the user confirmed it from PowerShell). Also present: git, curl, tar, VS Code (`code` CLI), and `wsl.exe`.
- Present in Git Bash: perl, sed, grep. **Missing:** jq, Python (only the Microsoft Store alias, which fails), ninja, make, gcc/clang/cl, docker, iverilog, yosys, verilator, openFPGALoader.
- `C:\Program Files\Microsoft Visual Studio\18` exists (maybe VS 2026). It isn't verified as usable, so don't depend on it.
- Free disk on C:: about 250 GB.
- Repo path: `C:\Users\Stajyer\open-vivado-toolchain` (no spaces, so it's fine for `.toolchain/`).

**Why:** this is the reference "empty machine" for the zero-setup goal. Step 4 verification runs here.
**How to apply:** never assume host Python, Ninja or a compiler. Test commands from both PowerShell and Git Bash where relevant. Whether a Basys 3 board is attached is unknown, so ask before running `flash`.
