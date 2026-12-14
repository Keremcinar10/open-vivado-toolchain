# Step 5 — Close Vivado gaps: timing + XDC, sim-verified ILA

## Context
The Vivado comparison table (instructor demo) shows red rows for timing analysis, XDC support and
on-chip debug (ILA/VIO). The user chose: **timing + XDC** and a **UART ILA verified in simulation
only** (no Basys 3 board → marked "hardware not verified"). Floorplan, IP, slang/QoR and flash are
out of scope for Step 5.

Probed facts (managed `.toolchain/openxc7/bin/nextpnr-xilinx.exe --help`): `--report <json>`,
`--detailed-timing-report`, `--sdc`, `--sdf`, `--placed-svg/--routed-svg` exist. Today we pass
`--freq` + XDC `create_clock`, and `report.cmake` only gives Fmax PASS/FAIL.

## 5a — Detailed timing report
- `add_fpga_bitstream` (`cmake/FPGATargets.cmake`, `_pnr` command): always add
  `--detailed-timing-report` to the existing `--report`.
- `cmake/scripts/report.cmake`: parse with `string(JSON)` the critical paths per clock domain
  (from → to, total delay, logic vs routing share, top N segments with source lines) and the
  clock-to-clock relations; add a "Critical paths" section and a per-clock slack table to
  `<n>_report.md`. Keep existing output and PASS/FAIL rule.
- First step: dump the real JSON keys from the counter design (check what fields really exist)
  before writing the parser; add a trimmed fixture `tests/fixtures/report_detailed.json`.
- Hold: nextpnr has no hold analysis → write "hold: not analysed" explicitly in the report and docs.
- quick test: extend `tests/quick/test_report_bit.cmake` with the new fixture.

## 5b — Wider XDC acceptance (`cmake/scripts/xdc_translate.cmake`, new)
- At configure time (where XDCs are merged now) translate the user XDC into:
  - a nextpnr-xilinx-safe XDC: `set_property` PACKAGE_PIN / IOSTANDARD (incl. `-dict { ... }`
    form from the Digilent master XDC), `create_clock` (`-name` stripped), comments/blank lines;
  - an SDC (`--sdc`) for what nextpnr understands there — verify by test runs which of
    `create_clock`, `set_false_path`, `set_max_delay`, `set_clock_groups` the SDC parser takes;
  - a warning list for ignored commands (e.g. DRIVE/SLEW, `set_input_delay`, CFGBVS, bitstream
    props), printed once and written into the report ("ignored constraints").
- Option `FPGA_XDC_STRICT` (OFF): ON turns ignored commands into errors.
- Update `tests/quick/test_xdc.cmake` rules (the lint still guards examples) + new quick test
  `test_xdc_translate.cmake` with an input that has every form (`-dict`, `-name`, false_path,
  unknown command) → expected XDC/SDC/warnings.
- Example: a second clock domain in a small test design (e.g. `tests/smoke` or new
  `tests/multiclock/`) with `set_false_path`/clock groups between them, to prove multi-clock
  reporting end to end (bitstream + report).

## 5c — UART ILA (simulation-verified only)
- `ip/ila/rtl/`: `uart_rx`, `uart_tx`, `ila_core` (params WIDTH, DEPTH; trigger = value/mask
  match + rising edge; pre-trigger window; BRAM-inferred sample buffer; simple byte protocol:
  arm / status / read-out). §7 HDL subset; lint -Wall clean.
- `add_verilog_library(fpga_ila ...)`; self-checking TB drives UART commands and checks the dump.
- Host side without Python: `cmake/scripts/ila_to_vcd.cmake` turns a captured dump file (hex
  bytes) into a VCD, opened with the existing `open_wave.cmake`. Serial port read itself is not
  possible from `cmake -P` → documented: capture with any terminal / `mode`+`copy` on Windows,
  `stty`+`cat` on Linux (unverified without board).
- Wire an optional ILA instance into `examples/basys3_counter` behind a define? → No: keep the
  example unchanged; add `examples/basys3_ila/` (counter + ILA on USB-UART pins B18/A18) with
  sim + bitstream (bitstream builds = synthesizable proof; not run on hardware).
- quick test: `ila_to_vcd` on a fixture dump.

## 5d — Docs + table
- `docs/architecture.md` §3/§4/§7/§10, README (timing report, XDC translation + option, ILA),
  `docs/manual-checks.md` §2 add ILA-on-board check (pending board).
- Each sub-step: reviewer → fixes → memory (progress + codemap) → `memory-sync backup` → ask →
  commit `step5X: ...`. Copy this plan into `.claude/plans/`.

## Verification
- `ctest --preset default -L quick` (new tests), full `ctest --preset default`.
- `cmake --build --preset default --target bitstream report` → `build/.../*_report.md` shows
  critical paths, per-clock table, ignored constraints; multiclock design PASS.
- Mutations: unknown XDC command with `FPGA_XDC_STRICT=ON` fails configure; ILA TB fails when the
  trigger is broken.
- `lint` aggregate clean incl. ILA RTL; CI green on 3 OSes after push.
- Not run: ILA and flash on real hardware (no board); hold timing (tool has none).
