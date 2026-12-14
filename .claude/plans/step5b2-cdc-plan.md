# Step 5b2 — clock-domain crossings + timing accuracy note (approved scope, S7)

User request (S7): "implement the reliable parts now; leave everything that is only safe after
testing on a Basys 3 for later (board is coming)". Research result (S7, see memory): hold STA is
NOT reliable (nextpnr-xilinx has no min delays / no skew / placeholder setup-hold; prjxray
delays undocumented + ~19% optimistic) -> not built. This step builds only what does not depend
on min delays or hardware.

## Sub-step 5b2 (one commit `step5b2: ...`)
1. `cmake/scripts/cdc_check.tcl` — runs inside Yosys' built-in Tcl (`yosys -c`, no host Tcl or
   Python). Reads the synthesized netlist JSON (+ translated XDC for clock periods). Env inputs:
   FPGA_CDC_JSON, FPGA_CDC_TOP, FPGA_CDC_XDC, FPGA_CDC_OUT. Writes `<n>_cdc.txt` (TAB lines):
   - CLOCK: domain, all net names along its buffer chain (to match nextpnr's clock names),
     root (PORT / PLL+output / FABRIC / OTHER), period, FF count.
   - REQ: for related clocks (same PLL/MMCM, or same root), the setup requirement per edge
     pair, from PLL/MMCM parameters (M, D, O, phase, duty) and the XDC input period.
   - CROSS: FF->FF crossings between unrelated (asynchronous) clocks, classified:
     SYNC (2-FF synchronizer: direct FF->FF, first stage feeds exactly one FF in the same
     domain), LOGIC (combinational logic before the first stage), UNSYNC (anything else, incl.
     CE/R/S/CLR/PRE pins). Also MULTI (several single-bit syncs X->Y: gray code/handshake?).
2. `report.cmake` (-DCDC=<file>): new "## Clock domain crossings" section: clock table, related
   pairs with slack = requirement - nextpnr's cross-clock path delay (it reports these as "Max
   delay" only), list of async crossings. Negative related slack counts as a timing failure
   (same warning as Fmax FAIL). UNSYNC/LOGIC -> build warning.
3. Accuracy note in report.md: nextpnr-xilinx delays are a coarse, likely optimistic estimate
   (no clock skew; generic cell delays); hold not analysed.
4. FPGATargets: custom command `<n>_cdc.txt` (DEPENDS json, translated xdc, script); report.md
   depends on it. No new public option.
5. Tests: quick test for the report part (fixture report JSON + fixture cdc.txt, incl. negative
   slack and UNSYNC). Toolchain test design `tests/cdc/` (PLL 2 outputs + async clock with one
   good sync, one logic-before-sync, one unsync) with a CTest that checks the cdc.txt
   classification; multiclock design must give SYNC only.
6. Docs: architecture (§3 report, §10 hold), README report section.

## Design decisions
- Yosys Tcl instead of a `cmake -P` helper: the netlist JSON is ~15 MB (cell library included);
  CMake's string(JSON) re-parses the whole text on every GET -> unusable. Yosys reads it in
  0.5 s and its select language does the cone walks. Tcl is inside the yosys binary, so no new
  host dependency. Risk: Tcl support in the Linux/macOS OSS CAD Suite yosys -> CI decides; if
  absent the step writes "CDC check unavailable" instead of failing.
- Separate step (not inside synth.ys): XDC period edits must not re-run synthesis.
- Only FF->FF crossings (FDRE/FDSE/FDCE/FDPE). BRAM/DSP/SRL/LUTRAM are not traversed (noted in
  the report).
- PLL input <-> output crossings: related in Vivado, but the phase (compensation) is unknown
  here -> reported as "related, not timed" (warning), no number invented.
- Clock uncertainty/jitter not included (noted).

## Not done (needs a Basys 3 / Vivado)
- Hold analysis, calibrated delays, flash. Revisit when the board arrives.

## Verification
- quick tests, cdc CTest, multiclock + counter reports, mutation (remove a sync stage -> UNSYNC),
  CI on 3 OSes after push. Reviewer, then ask before commit/push.
