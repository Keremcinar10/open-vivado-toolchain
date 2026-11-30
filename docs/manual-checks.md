# Manual checks

CI covers everything that runs headless: simulation, lint, synthesis, bitstream, on Windows,
Linux and macOS. The two areas below need a person: the VS Code UI, and a real Basys 3 board.
Tick the boxes and record the date, host and result.

## 1. VS Code

Before you start: run `cmake -P cmake/scripts/bootstrap.cmake` once, then open the
repository folder in VS Code.

- [ ] **Extensions:** VS Code offers the recommended extensions: CMake Tools,
  Verilog-HDL/SystemVerilog, Surfer, VaporView and Graphviz Interactive Preview.
  Install all five.
- [ ] **No surprise configure:** CMake Tools picks up the `default` preset but does **not**
  configure on open.
- [ ] **Configure:** `Terminal → Run Task… → FPGA: Configure` finishes without errors.
- [ ] **Simulate:** `FPGA: Simulate` (also `Run Test Task`) prints `TEST PASSED` for every testbench.
- [ ] **Waveform:** `FPGA: Simulate + waveform` opens `counter_basys3_counter_top.fst` in
  Surfer inside VS Code. Opening any `.fst` / `.vcd` from the Explorer also uses Surfer.
- [ ] **Lint errors in Problems:**
  1. Add `logic [3:0] x; assign x = 8'hFF;` before `endmodule` in
     `examples/basys3_counter/rtl/up_down_counter.sv`.
  2. Run `FPGA: Lint`.
  3. The Problems panel shows WIDTHTRUNC/UNUSEDSIGNAL at that line, and clicking the entry
     opens the right file.
  4. Revert the change.
- [ ] **Compile errors in Problems:** add a syntax error to the same file and run
  `FPGA: Simulate`. The Icarus error appears in Problems with the right line. Revert.
- [ ] **Bitstream:** `Ctrl+Shift+B` (`FPGA: Bitstream`) builds `basys3_counter.bit` and `smoke_basys3.bit`.
  `FPGA: Report` prints the utilization and Fmax table.
- [ ] **Schematic:** after `FPGA: Schematic`, open
  `build/examples/basys3_counter/basys3_counter/basys3_counter_schematic.dot` and run
  *Graphviz Interactive: Preview Graphviz - Dot (beside)* from the Command Palette. The graph renders.
- [ ] **Build target prompt:** `FPGA: Build target...` asks for a target name. Entering
  `basys3_counter_lint` builds it.
- [ ] **Live linting:** set up the linter PATH as described in the README (VS Code section).
  Open an `.sv` file and type an error. It is underlined without running a task.

## 2. Basys 3 board

Driver setup: see README → *Programming the board* (Zadig on Windows, udev on Linux, nothing
on macOS). The README marks these steps as not yet verified, so record what actually worked.

- [ ] **Driver:** Windows: Zadig shows `0403 6010 00` (interface 0) and WinUSB installs.
  Linux: after the udev rule and a replug, `openFPGALoader --detect` works without sudo.
- [ ] **Detect:** with the managed tools on PATH, `openFPGALoader -b basys3 --detect` reports
  an `xc7a35t`. Running `cmake -P cmake/scripts/doctor.cmake` first shows the tool path.
- [ ] **SRAM:** `cmake --build --preset default --target flash` (or the task `FPGA: Flash (SRAM)`)
  programs `basys3_counter`. The DONE LED turns on.
- [ ] **Counter behaviour** (`examples/basys3_counter`; the clock is 100 MHz):
  - [ ] The 16 LEDs show the count in binary. The 7-segment display shows the same value in
    hex (digit 0 = rightmost = bits 3:0). Decimal points stay off and the display does not
    flicker.
  - [ ] The counter steps up 10 times per second.
  - [ ] `btnC` resets the counter to `0000`.
  - [ ] `btnU` loads the value set on `sw[15:0]`.
  - [ ] Holding `btnD` counts down.
  - [ ] Holding `btnL` pauses.
  - [ ] Holding `btnR` counts 16x faster (160 steps/s).
- [ ] **Power cycle:** the design is gone after power-off (SRAM is volatile).
- [ ] **SPI flash:** `cmake --build --preset default --target basys3_counter_flash_persist`
  finishes. With the JP1 mode jumper on QSPI, the design starts again after a power cycle.
- [ ] **Undo (Windows):** the Device Manager steps in the README bring back the FTDI driver,
  and Vivado/Adept can see the board again.

## Results

| Date | Host | Section | Result / notes |
|---|---|---|---|
| 2026-11-30 | Windows 11 | VS Code | OK: Configure, Simulate, Simulate + waveform (Surfer opens the .fst, signals shown), Lint errors in Problems (click opens the line), Ctrl+Shift+B bitstream, schematic preview (command name corrected). Only CMake Tools was installed at first; the other four were installed from the Extensions view `@recommended`. The prompt most likely appeared: extensions.json is valid, recommendations are not disabled in user settings, and all five IDs resolved. Later the same day: Icarus syntax error in Problems OK; `FPGA: Build target...` with `basys3_counter_lint` OK. Live linting not tried in the UI; its command (`iverilog -g2012 -Wall -i -t null <file>` with bin + lib on PATH) was checked by hand: a clean file gives no output, and a syntax error gives `file:line: syntax error`. |
| | | | |
