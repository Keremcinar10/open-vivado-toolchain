---
name: project-progress-handoff
description: "START HERE — current step of open-vivado-toolchain, exact next action, sub-step checklist, session log"
metadata:
  node_type: memory
  type: project
  originSessionId: f720ccdd-6eeb-4abf-aaf2-02003585333f
  modified: 2026-12-14T12:05:56.434Z
---

Read this first. Then use [[project-codemap]] instead of opening files. The approved Step 2 plan is summarized below; design details are in repo `docs/architecture.md` (grep `^##`).

## NOW (2026-11-30)
- Step 1 + tooling committed as `bdcaaa7` and pushed to origin/main. Repo-local git identity set (Kerem).
- 2a: committed as `1365139` and pushed.
- 2b: committed as `8a11a1e` and pushed. 4 quick tests pass, `cmake --workflow --preset default` passes, Ninja auto-provisioning from the toolchain file was verified, and the reviewer findings are fixed (system lookup = PATH only; on Windows `code.cmd` and `netlistsvg.cmd`; try_compile guard).
- The hook was not active in session 1 because `.claude/` was created mid-session. It is active after `/hooks` or a restart.
- 2c: committed as `59302e1` and pushed. 7 ctest pass (5 quick + sim.smoke + sim.smoke_fail). The first real Icarus sim writes FST, an unchanged design is not recompiled, and the aggregate `sim` is OK. Reviewer FIX NEEDED → fixed: NO_AGGREGATE, `_image` target, smoke_fail regex test, quiet detached viewer, $<SEMICOLON>, wave-target check, `--config`. The reviewer's PROJECT_BINARY_DIR suggestion was rejected (ninja lives in CMAKE_BINARY_DIR).
- 2d: committed as `26b6e37` and pushed. The user has no Basys 3 board, so flash is untested (retry in Step 4 or when a board is available).
- 2e: committed and pushed. **STEP 2 IS COMPLETE.**
- Step 3 (S2): plan mode was off, so the Step 3 checklist below is the plan. Sub-steps: **3a** examples, **3b** .vscode, **3c** CI, **3d** README + docs + .gitkeep cleanup.
- 3a: code done and verified (4 sims, mutation check, bitstream 216 LUT / 50 IO / 274 MHz, quick.xdc). Reviewer OK; fixed: test_xdc masks ;/[/] before list split, self-test file is bad_xdc.txt (not globbed), top TB checks digit-0 segments (wiring mutation caught), 1'($urandom). Skipped: DIV<1 elaboration $error (not portable). 13/13 quick+sim pass. Committed as `f2395d4` and pushed.
- 3b: .vscode files + quick.vscode done; seg7_mux uses `value[{digit,2'b00} +: 4]` (no Icarus "sorry"). Found: Verilator --lint-only works on Windows without a compiler if VERILATOR_ROOT=oss share/verilator (example RTL is -Wall clean) → idea for a `<n>_lint` target / CI. 14/14 quick+sim. Not testable here: VS Code UI. Reviewer FIX NEEDED → fixed: linter args `-g2012 -Wall -i` (all repo HDL lints clean), error matcher only on `error:`/`ERROR:`/`syntax error` (Icarus `$finish called at` lines were false errors), test uses parsed --target list + checks *.ghw. Committed as `8a9492a` and pushed.
- The user asked whether Step 3 had a plan (it had none). Plan written: `~/.claude/plans/step3-plan.md` (3a/3b record + 3c CI + 3d docs). The user said: do 3c directly per the plan. Commit and push still need approval.
- 3c: ci.yml + FPGA_TEST_VERILATOR + VERILATOR_ROOT + quick.ci done. Verified: local replay of `cmake --preset ci` + `ctest --preset ci` on Windows (18/19; quick.provision failed due to leaked FPGA_KEEP_DOWNLOADS env → fixed), cache reuse with a bogus mirror. Reviewer OK; applied: cancel-in-progress only off main, test_ci ignores YAML comments. Committed as `f626521` and pushed (CI run 1 = 46408103450). Run 1: macos-14 cancelled ("configuration macos-14-arm64 is not supported" = image retired) → switched to `macos-latest` locally (uncommitted), Run 1 result: ubuntu-24.04 SUCCESS (incl. FPGA_TEST_VERILATOR=ON, inferred from job success; logs need a token), windows-latest SUCCESS, artifacts bitstreams-<os> uploaded. macos fix committed `1134383`, pushed; run 2 (46409024627): macos-latest, ubuntu-24.04, windows-latest ALL SUCCESS. 3c DONE. Status helper: scratchpad ci_status.cmake (-DRUN=<id>; may be gone), API is public, no token.
- 3d: README rewritten (badge, status, example, FetchContent [tested locally with SOURCE_DIR; needs FPGA_TOOLCHAIN_DIR + pre-existing Ninja], VS Code + linter PATH, board programming: udev verbatim from openFPGALoader, Zadig steps marked unverified, options); architecture §5/§6/§9/§10 updated; no .gitkeep left. All README --target names exist. Reviewer OK; applied: ninja.exe note, no-spaces path note, DEFAULT_WAVE/FLASH_TARGET override, Verilator test wording, §10 "Still open" moved last. Committed as `29b55f5` and pushed (CI run 46410934529: macOS, Linux, Windows all green). **STEP 3 IS COMPLETE.**
- Step 4 plan APPROVED (S3): `~/.claude/plans/evet-bu-kapsamla-plan-quiet-acorn-of-d06f9a8b-bc9e-4451-baef-4e64d050fca8.md`. **4a** `<n>_lint` (Verilator --lint-only, `_fpga_add_lint`, `FPGA_LINT_ARGS`=-Wall, `NO_LINT`, aggregate `lint`, CTest `lint.<n>`, quick.lint, VS Code task), **4b** fresh-clone e2e on Windows into `C:\Users\Stajyer\ovt-e2e` with a FULL re-download (user chose it), delete after, **4c** `docs/manual-checks.md` (VS Code checklist run by user + flash checklist for when a board arrives).
- 4a: code done and verified (S3). The user chose a SEPARATE TB waiver list: TBs raise PROCASSINIT/BLKSEQ/UNUSEDSIGNAL (13 style warnings), RTL is -Wall clean; TIMESCALEMOD is solved with `--timescale 1ns/1ps` (TB only). Verified: lint aggregate clean for 7 designs, 2nd run is a no-op, an RTL width-mutation fails, ctest 28/28, quick.lint negative copy fails. Reviewer OK (low notes applied: readable failing-target message, doc note on quoting). Not run: Linux/macOS (CI after push), Makefile/VS generators. Committed as `ce588e0` and pushed; CI run 46413310697 green on macos-latest, ubuntu-24.04, windows-latest.
- 4b DONE (S3), no code changes → no commit. Fresh GitHub clone of `ce588e0` in C:\Users\Stajyer\ovt-e2e, no FPGA_* env: bootstrap.ps1 full download 849 s (~14 min), .toolchain 3.7 GB, no warnings; doctor OK (missing on Windows: SURFER FPGA_AS DOT NETLISTSVG, as documented); configure no re-download; sim/lint/synth/schematic/bitstream/report all exit 0 (counter 216 LUT 276.85 MHz, smoke 56 LUT 372.57 MHz); ctest 28/28; bootstrap.sh from Git Bash idempotent (1 s, no download). README matched; nothing to fix. Not run: `wave` (opens a GUI → 4c checklist), flash. Clone + logs deleted. Add a short §9 note about this e2e run in the 4c commit.
- 4c (S3): `docs/manual-checks.md` written (VS Code checklist + board/flash checklist + results table), README links, architecture §6 layout + §9 e2e note. Reviewer FIX NEEDED (docs) → fixed: TEST PASSED, both .bit names (reviewer wrongly thought one; smoke_basys3 also exists), ASCII "Build target..." (README too), FPGA: Flash (SRAM) task. Committed as `b3ec19e` and pushed (docs only). Waiting for the user to run the VS Code checklist (explained step by step in Turkish in S3).
- VS Code checklist results (user, S3): only CMake Tools was installed at first (other 4 recommended exts missing; asked whether the recommendation prompt appeared, no answer yet), user installed them via @recommended. "FPGA: Simulate + waveform" OK: opens counter_basys3_counter_top.fst in Surfer, signals visible. Lint to Problems, Ctrl+Shift+B, schematic preview also OK. Real command: "Graphviz Interactive: Preview Graphviz - Dot (beside)" Committed as `b3f7ee7` and pushed. Recommendation prompt: checked (extensions.json valid, no ignoreRecommendations in user settings, all 5 IDs resolved) → most likely shown. Not run: compile errors in Problems, Build target prompt, live linting.
- **STEP 4 IS COMPLETE except flash** (needs a board; checklist in docs/manual-checks.md §2). VS Code later: Icarus syntax error in Problems OK, Build target prompt OK; live linting not tried in the UI (its iverilog command checked by hand: OK). tasks.json prompt description now lists `_lint`; results row updated, committed as `226a1f9` and pushed.
- Memory + plans mirrored into the repo (S3, user chose a verbatim copy in the public repo): `.claude/memory-sync.cmake` backup/restore (restore tested in a fake home: fresh, repeat, conflict, FORCE). CLAUDE.md tells a new machine to restore.
- Step 5 plan APPROVED (S5): `~/.claude/plans/haf-za-dosyalar-n-oku-sonra-prancy-lollipop-of-cffbac31-c035-4c13-b77c-1a5d7ce498c5.md` (copy in .claude/plans). User chose timing+XDC and a sim-only UART ILA; floorplan/IP/slang/QoR/flash out. **5a** report.cmake timing, **5b** xdc_translate.cmake + FPGA_XDC_STRICT + multiclock design, **5c** UART ILA (ip/ila, ila_to_vcd.cmake, examples/basys3_ila), **5d** docs.
- 5a done (S5): report.md gets per-clock setup slack (int ps), critical path per clock pair (logic/routing split, segments, source file), "Hold timing: not analysed". --detailed-timing-report NOT used (critical_paths exist without it; flag only adds big detailed_net_timings). ctest 28/28, pipe-escape mutation caught. Reviewer OK; applied: warn on unparsable delay, guard malformed path entries. Committed as `398082f` and pushed (user allowed push this once).
- CI run 49275082728 for 398082f: macOS, Linux, Windows all green (repo made public again by the user, S5).
- 5b done (S6), committed as `328839a` and pushed (user allowed push this once): `cmake/scripts/xdc_translate.cmake` + `FPGA_XDC_STRICT` + report "Constraints (XDC)" section + `tests/multiclock/` + quick test `xdc_translate`; test_xdc lints translated text. Probed facts (managed nextpnr-xilinx): XDC parser takes -dict/{}/-name(warn); DRIVE/SLEW/PULLTYPE reach FASM, `PULLUP true` does NOT (mapped to PULLTYPE); `;`-joined lines = parse error; --sdc only takes create_clock, its set_false_path is a no-op, get_clocks/set_max_delay/multicycle/-waveform = errors → **no SDC generated (plan deviation)**; cross-clock paths never timed (only "Max delay" reported) → async clock groups = NOTE. Verified: ctest 34/34, multiclock sim/lint/bitstream/report (clk 420 MHz, clk_b 725 MHz, cross path), STRICT configure fails / default warns, comment-only XDC edit reruns only [report], mutations caught. Reviewer OK; fixed: spaced paths in report regex, {...} over lines, "quoted" words, `_fpga_xdc_*` naming, unterminated { reported. Not run: Linux/macOS (CI after push), hardware.
- CI run 49279432838 for 328839a: macOS, Linux, Windows all green.
- S7 research (no repo change): can we do hold STA ourselves? Findings: managed nextpnr-xilinx (himbaechel chipdb) `--sdf` gives min=typ=max for all 339 interconnects, ALL clock sinks the same 896 ps (no skew model), FF setup/hold are placeholders (100/200 ps), LUT/FF delays are generic constants. prjxray-db artix7 has per-pip 4-value delays (meaning of the 4 values undocumented; ns) + RC (Vivado speed-model units), per-cell SDF min::max + HOLD; values are per tile TYPE. openXC7/nextpnr PR #252 (open): stock prjxray delays ~19% optimistic vs Vivado on XC7A50T (48.5 vs 57.9 MHz); calibration only for XC7VX485T. No Vivado here to validate. → Verdict told to the user: hold STA NOT reliable enough; 5a setup numbers are also a coarse, optimistic estimate (report should say so). Proposed instead 5b2: related-clock cross-domain slack + structural CDC (2-FF sync) check + an accuracy note in report.md. Waiting for the user's choice.
- 5b2 (S7): user said "build the reliable parts now; board-dependent parts (hold) later when the Basys 3 arrives". Plan `~/.claude/plans/step5b2-cdc-plan.md` (copied to .claude/plans). Built: cdc_check.tcl (Yosys Tcl) + report CDC section + accuracy note + tests/cdc + quick report cases. Found + fixed a real bug: synth.ys `hierarchy -check` rejected instantiated primitives (BUFG/PLLE2) -> read cells_sim/cells_xtra -lib first; schematic.ys hierarchy without -check. Verified: ctest 37/37, counter unchanged (216 LUT, 276.85 MHz), cdc_cases report (clk_50->clk_150 req 6.667, slack 5.358 PASS), checker fails on wrong file. Reviewer FIX NEEDED -> fixed: negedge FD*_1 + FDCPE were invisible (added, n_bad test case), OTHER roots made unique (were SAME), XDC create_clock not understood -> NOTE, pipes escaped in clock columns; its "mask nextpnr name" finding was a false positive (cp_list is already masked; bracket bus-bit test added and passes). ctest 37/37 again. Not run: Linux/macOS (does their yosys have Tcl? CI decides), hardware.
- 5b2 committed as `9359e43` and pushed (user allowed push this once). CI run 49294763214: macOS, Linux, Windows all green -> Yosys Tcl works on all 3 OSes.
- 5c done (S8): ip/ila (uart_rx, uart_tx, ila_core; sims ila_uart/ila_core), examples/basys3_ila (sim ila_top writes ila_dump.bin/.hex, bitstream basys3_ila: 599 LUT, 1 BRAM36, 229 MHz), cmake/scripts/ila_to_vcd.cmake (no Python), public add_fpga_ila_wave(), quick test ila_to_vcd, CTests ila.dump_to_vcd_bin/_hex, UART pins in test_xdc, hook -y covers ip/*/rtl + examples/*/rtl. Found: Yosys rejects `return` in functions; CMake file(WRITE) turns LF into CRLF on Windows (raw dumps must be saved in binary mode, note for 5d docs); TB must wait for the ILA POR (15 clks) and ~2*CPB after 'A'. Verified: ctest 49/49, lint clean, mutations caught (mask ignored, queued 'A' lost, payload timeout off), 1024x24 dump -> VCD in 0.5 s. Reviewer OK; fixed: parser idle timeout (16 bit times), queued A/S/D during a reply ('A' first), PRE_LAST guard, explicit sim calls, single SUBSTRING. Not run: hardware (no board), Linux/macOS (CI after push), the _ila_wave targets (they open a viewer; command line checked).
- 5c committed as `12fdc8f` and pushed (user allowed push this once). CI run 49302339758 was in progress at session end: check it first (API: repos/<owner>/<repo>/actions/runs/49302339758/jobs, public, no token); if red, fix before 5d.
- **NEXT ACTION:** check CI of 12fdc8f, then 5d docs (architecture §3/§4/§6/§7/§10, README ILA section incl. serial capture per OS in binary mode, manual-checks §2 ILA-on-board). Hold analysis: revisit when the user has the Basys 3.

## Step 2 sub-steps (one commit each, message `step2X: ...`)
- [x] **2a** — `cmake/FPGAToolchainVersions.cmake`, `cmake/FPGAToolchainProvision.cmake`, `cmake/scripts/bootstrap.cmake`, `scripts/bootstrap.{ps1,sh}`.
  - Download the Windows bundles for real (OSS CAD Suite about 610 MB, openXC7 about 153 MB, Ninja).
  - Stream-hash the other platforms with `curl | sha256sum` and pin all SHA256 values. A helper script draft exists at scratchpad `meta/hash_all.sh` (it may be gone).
  - Inspect the bundles: `environment.bat` vars, python location, `fasm2frames` form, whether `fpga-as` / ninja / dot exist, `nextpnr-xilinx --help`.
  - quick tests: `fpga_host_platform` mapping, stamp/idempotency.
- [x] **2b** — `cmake/toolchain-fpga.cmake` (resolution order; AUTO/SYSTEM/MANAGED; auto-provisions Ninja when `CMAKE_MAKE_PROGRAM` is empty — verify CMake's ordering), `cmake/scripts/doctor.cmake`, `CMakePresets.json` v6 (default, ci, workflow), top-level `CMakeLists.txt` (blocks in-source builds).
- [x] **2c** — `FPGATargets.cmake` part 1: `add_verilog_library`, `add_verilog_simulation`, `templates/fpga_sim_wrapper.sv.in`, `scripts/run_sim.cmake` (exit code + regex), `scripts/open_wave.cmake` (`FPGA_WAVE_VIEWER` VSCODE|SURFER|GTKWAVE|NONE), CTest `sim.<n>`, aggregates `sim` / `wave`.
- [x] **2d** — `boards/basys3.cmake`, `add_fpga_bitstream`:
  - Yosys `.ys` templates; targets synth / schematic / pnr (probe CLI style) / bitstream (fpga-as or fasm2frames+xc7frames2bit) / report / flash / flash_persist.
  - Helper scripts `check_bitstream.cmake` (sync word `AA995566`) and `report.cmake` (`string(JSON)`).
- [x] **2e** — `tests/smoke/` (blinky + TB + XDC), a failing TB with `WILL_FAIL`, delete `.gitkeep` files, update docs and memory.
- Verify on this machine: bootstrap from PowerShell and Git Bash, doctor, configure without bootstrap, sim, bitstream, ctest, workflow. Do not run: flash (ask about the board first), Verilator (no compiler), macOS/Linux (left for CI in Step 3).

## Step 3 checklist (3a = examples, 3b = .vscode, 3c = CI, 3d = README/docs)
- [x] 3d README + docs
- [x] 3c CI (see codemap)
- [x] 3b .vscode (see codemap)
- [x] 3a `examples/CMakeLists.txt` + `examples/basys3_counter/`:
  - clock divider, counter, 4-digit multiplexed 7-seg driver, top using sw/btn/led
  - self-checking TBs with small sim parameters
  - full Basys 3 XDC: fetch the Digilent Basys-3-Master.xdc pinout and verify it; the top-level CMakeLists already adds examples/ if present
- `.vscode/extensions.json`, `tasks.json`, `settings.json`:
  - verify extension IDs (surfer-project.surfer, lramseyer.vaporview, ms-vscode.cmake-tools, mshr-h.veriloghdl, tintinweb.graphviz-interactive-preview) and the custom-editor viewTypes for `workbench.editorAssociations` (*.fst, *.vcd)
  - tasks call `cmake --build --preset default --target …`, with problem matchers for iverilog/yosys/nextpnr
- `.github/workflows/ci.yml`:
  - matrix ubuntu-24.04, macos-14, windows-latest
  - cache `.toolchain/` keyed on `hashFiles('cmake/FPGAToolchainVersions.cmake')`
  - steps: bootstrap → workflow preset `ci`; upload .bit and report.md
  - Linux: add a Verilator sim test (the runner has g++/make)
- README: VS Code section, Zadig (Windows) and udev rule (Linux) how-to; maybe FetchContent usage for external projects
- Delete the remaining `.gitkeep` files (examples/*, .vscode, .github/workflows)

## Later
- Step 4 done (S3): 4a lint `ce588e0`, 4b e2e (no commit), 4c `b3ec19e` + `b3f7ee7`. Flash still open.

## Session log
- S8 2026-12-14: pushed the pending memory mirror; 5c UART ILA built + reviewed (49/49 ctest), committed `12fdc8f` + pushed. Stopped before 5d.
- S7 2026-12-14: hold/STA research (not reliable -> not built), 5b2 CDC + related-clock slack.
- S6 2026-12-14: 5b XDC translation + multiclock design, committed `328839a` + pushed.
- S5 2026-12-14: Step 5 planned (Vivado gap table); 5a timing report done.
- S4 2026-12-14: no repo changes. Built a personal Turkish CMake learning guide (121-page PDF + HTML on the Desktop: CMake-Rehberi-open-vivado-toolchain.pdf/.html; NOT committed, per the user). Built in scratchpad with Edge headless + Mermaid/Paged.js/hljs (no Node/Python). Gave the user a step-by-step VS Code demo script for their instructor; the `demo_bug` lint edit in basys3_counter_top.sv was not run in-repo.
- S3 2026-11-30: Step 4 planned (plan file in ~/.claude/plans/) and done: 4a lint (separate TB waivers chosen by the user), 4b fresh-clone e2e with a full download (OK), 4c manual checklists + the user's VS Code run (all tried items OK). CI green for ce588e0 and for the final Step 4 commit 42cd16e (run 46431749876, all 3 OSes).
- S2 2026-11-30: started Step 3 without plan mode; 3a examples/basys3_counter + quick.xdc done. 3b .vscode done (`8a9492a`). The user paused before 3c. Then the plan (~/.claude/plans/step3-plan.md) was written; 3c CI (`f626521`, `1134383`: all 3 OSes green) and 3d docs (`29b55f5`) done. The user stopped after the 3d push. CI for `29b55f5` checked: green on all 3 OSes. The user will plan Step 4 in a new conversation.
- S1 2026-11-30:
  - Researched the toolchain: OSS CAD Suite lacks the Xilinx back end; openXC7/distribution covers it.
  - Step 1 done; memory set up.
  - Step 2 planned and approved.
  - The user asked for sub-step commits, no Claude attribution, a token-lean memory, and a reviewer. Built the hook, the `fpga-reviewer` agent and the docs split.
  - Step 1 committed as `bdcaaa7`.
  - 2a done: bootstrap verified, reviewer findings fixed, committed as `1365139` and pushed.
  - The user stopped before 2b. `.gitattributes` keeps .sh files LF (verified: no CRLF warning for bootstrap.sh).
  - 2b–2e done in the same session (commits `8a11a1e`, `59302e1`, `26b6e37`, `367f8f0`). The user has no Basys 3. They paused after Step 2 and want to plan Step 3 in a new conversation.

**How to apply:** update NOW and the checkboxes after every sub-step; append to the log. See [[feedback-keep-memory-updated]].
