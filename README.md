# open-vivado-toolchain

[![CI](https://github.com/Keremcinar10/open-vivado-toolchain/actions/workflows/ci.yml/badge.svg)](https://github.com/Keremcinar10/open-vivado-toolchain/actions/workflows/ci.yml)

Cross-platform, zero-setup CMake toolchain for Verilog/SystemVerilog: simulation, waveforms,
synthesis, place & route, bitstream generation and board programming. It needs **no Vivado**.
The target board is the **Digilent Basys 3** (Artix-7 `xc7a35tcpg236-1`). It runs natively on
Windows, Linux and macOS (Apple Silicon).

The only prerequisite is **CMake ≥ 3.25**. Every other tool is downloaded on first use into
`.toolchain/`, or taken from your PATH:
- [OSS CAD Suite](https://github.com/YosysHQ/oss-cad-suite-build): Yosys, Icarus Verilog,
  Verilator, openFPGALoader.
- [openXC7](https://github.com/openXC7/distribution): nextpnr-xilinx, prjxray and the chip database.
- [Ninja](https://github.com/ninja-build/ninja).

> Status: simulation, synthesis and bitstream generation pass in CI on Windows, Linux and macOS.
> Programming a real board (`flash`) is implemented but not yet tested on hardware.

## Quick start

```sh
# 1. Optional: download the toolchain up front (~0.8 GB download, ~3.7 GB on disk)
cmake -P cmake/scripts/bootstrap.cmake          # or: scripts/bootstrap.ps1 / scripts/bootstrap.sh

# 2. Configure (downloads whatever is still missing)
cmake --preset default

# 3. Build
cmake --build --preset default --target sim        # run all simulations (self-checking testbenches)
cmake --build --preset default --target wave       # run a simulation and open its waveform
cmake --build --preset default --target lint       # Verilator lint of every design and testbench
cmake --build --preset default --target bitstream  # synth -> place & route -> .bit (+ report)
cmake --build --preset default --target flash      # program the Basys 3 (SRAM)

ctest --preset default                              # all tests; `--preset quick` = no toolchain needed
cmake -P cmake/scripts/doctor.cmake                 # which tools were found, and which flows work
```

On Windows, keep the repository (and `.toolchain/`) in a path without spaces, e.g. `C:\src\fpga`.

## Example: `examples/basys3_counter`

A 16-bit counter shown on the LEDs and, in hex, on the 4-digit 7-segment display. It uses every
switch, button, LED and display pin of the board (see `constraints/basys3.xdc`).

| Input | Action |
|---|---|
| `btnC` | reset |
| `btnU` | load the counter from `sw[15:0]` |
| `btnD` (hold) | count down |
| `btnL` (hold) | pause |
| `btnR` (hold) | count 16x faster |

```sh
cmake --build --preset default --target counter_basys3_counter_top_wave  # top-level testbench + waveform
cmake --build --preset default --target basys3_counter_bitstream         # .bit + utilization/timing report
cmake --build --preset default --target basys3_counter_flash             # program the board
```

Each module has its own self-checking testbench in `tb/`, registered as CTest `sim.counter_*`.

## Using it in your design

```cmake
cmake_minimum_required(VERSION 3.25)
project(my_design LANGUAGES NONE)
list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/cmake")   # a copy of this repo's cmake/
include(FPGATargets)

add_verilog_library(counter_rtl SOURCES rtl/counter.sv rtl/seven_seg.sv)

add_verilog_simulation(counter_tb
  TOP_MODULE tb_counter
  TESTBENCH  tb/tb_counter.sv
  LINK       counter_rtl
  PASS_REGEX "TEST PASSED")              # optional

add_fpga_bitstream(counter
  BOARD       basys3
  TOP_MODULE  top
  LINK        counter_rtl
  CONSTRAINTS constraints/basys3.xdc)
```

### Without copying: FetchContent

```cmake
include(FetchContent)
FetchContent_Declare(open_vivado_toolchain
  GIT_REPOSITORY https://github.com/Keremcinar10/open-vivado-toolchain.git
  GIT_TAG        main          # better: pin a commit hash
  SOURCE_SUBDIR  cmake)        # fetch only; the framework is used via include()
FetchContent_MakeAvailable(open_vivado_toolchain)
list(APPEND CMAKE_MODULE_PATH "${open_vivado_toolchain_SOURCE_DIR}/cmake")
include(FPGATargets)
```

Two things differ from a clone:
- Set `FPGA_TOOLCHAIN_DIR` (environment variable, e.g. `~/.cache/open-vivado-toolchain`), or the
  toolchain is downloaded into the build tree and deleted with it.
- Ninja must exist before the first configure. Here the framework is loaded after `project()`,
  so it cannot download Ninja itself. Pass `-G Ninja -DCMAKE_MAKE_PROGRAM=<FPGA_TOOLCHAIN_DIR>/ninja/ninja` (`ninja.exe` on Windows)
  after one bootstrap run, or have `ninja` on PATH.

### Targets per design

| Target | What it does |
|---|---|
| `<n>_sim` / `<n>_wave` | Run the simulation (Icarus by default) and write `<n>.fst`. `_wave` also opens it. |
| `<n>_lint` | `verilator --lint-only` (no C++ compiler needed). Warnings fail the build. |
| `<n>_synth` / `<n>_schematic` | Yosys synthesis + clock-domain crossing check (`<n>_cdc.txt`) / RTL schematic (`.dot`). |
| `<n>_pnr` / `<n>_report` | nextpnr-xilinx place & route / `<n>_report.md`: utilization, Fmax, critical paths, cross-clock slack, clock-domain crossings. Timing is an estimate (coarse delay model, no hold analysis). |
| `<n>_bitstream` | Writes `<n>.bit` and checks it. |
| `<n>_flash` / `<n>_flash_persist` | Program the board via openFPGALoader: SRAM / SPI flash. |

The aggregate targets `sim`, `lint`, `synth`, `schematic`, `pnr`, `bitstream` and `report` run every
design. `wave` and `flash` run the first one declared (override with `-DFPGA_DEFAULT_WAVE_TARGET=<n>` /
`-DFPGA_DEFAULT_FLASH_TARGET=<n>`). Outputs go to `build/<dir>/<name>/`.

Testbenches don't need `$dumpfile`; the framework wraps them. A run fails on a non-zero exit, on
lines starting with `ERROR`/`FATAL`, on `TEST FAILED`, or when `PASS_REGEX` is not matched.

## VS Code

Open the repository folder and install the recommended extensions when asked
(`.vscode/extensions.json`): CMake Tools, Verilog-HDL/SystemVerilog, Surfer, VaporView and
Graphviz Interactive Preview.

- **Tasks** (`Terminal → Run Task…`, all prefixed `FPGA:`): Bootstrap toolchain, Doctor, Configure,
  Simulate, Simulate + waveform, Lint, Synthesize, Schematic, Bitstream, Report, Flash, Build target...,
  Run tests. `Ctrl+Shift+B` runs Bitstream; `Run Test Task` runs Simulate.
- Compile errors from Icarus, Yosys and Verilator show up in the **Problems** panel.
- `.fst` / `.vcd` files open in **Surfer** (`workbench.editorAssociations`). The `wave` targets
  open the waveform in VS Code when `code` is on PATH.
- Schematics: open the generated `.dot` file and run *Graphviz Interactive: Preview Graphviz - Dot (beside)*
  from the Command Palette.
- CMake Tools uses the presets but does not configure on open, because the first configure may
  download the toolchain. Run *FPGA: Bootstrap toolchain* or *FPGA: Configure* once.

**Live linting** uses Icarus (`-g2012 -Wall -i`) on the file you edit. The extension looks for
`iverilog` on PATH and cannot use a path relative to the workspace, so:
- Linux / macOS: in your *user* settings set
  `"verilog.linting.path": "<repo>/.toolchain/oss-cad-suite/bin"`, or add that directory to PATH.
- Windows: add both `<repo>\.toolchain\oss-cad-suite\bin` and `<repo>\.toolchain\oss-cad-suite\lib`
  to your user PATH (the executables need the DLLs in `lib`), then restart VS Code.

## Programming the board

`flash` / `<n>_flash` load the bitstream into SRAM (lost at power-off).
`<n>_flash_persist` writes the SPI flash. Both use `openFPGALoader -b basys3`.

> Not yet verified with a real board: the steps below follow the openFPGALoader documentation
> and the usual WinUSB setup. The checklist is in [`docs/manual-checks.md`](docs/manual-checks.md).

**Linux:** allow access to the FTDI chip (`0403:6010`) without root. This is the rule from
openFPGALoader's `99-openfpgaloader.rules`:

```sh
echo 'ATTRS{idVendor}=="0403", ATTRS{idProduct}=="6010", MODE="664", GROUP="plugdev", TAG+="uaccess"' \
  | sudo tee /etc/udev/rules.d/99-openfpgaloader.rules
sudo udevadm control --reload-rules && sudo udevadm trigger
sudo usermod -a -G plugdev $USER     # create the group first if needed: sudo groupadd --system plugdev
```

Then unplug and replug the board, and log out and in again.

**Windows:** openFPGALoader talks to the board through WinUSB, not the Digilent/FTDI driver.
1. Connect the Basys 3 and switch it on. Start [Zadig](https://zadig.akeo.ie/).
2. `Options → List All Devices`. Select the Basys 3 entry for **interface 0** (USB ID `0403 6010 00`).
3. Choose **WinUSB** and click *Replace Driver*.

Interface 1 (the USB-UART) keeps its FTDI driver, so the serial port still works. Vivado and
Digilent Adept cannot see the board while interface 0 uses WinUSB. To undo: Device Manager →
the interface 0 device → *Uninstall device*, tick *Attempt to remove the driver*, then replug
the board. Windows then installs the FTDI driver again.

**macOS:** no driver setup is needed.

## Platform support

| Host | Simulation & synthesis | Bitstream | Flash |
|---|---|---|---|
| Windows x64 | yes | yes | yes (WinUSB, see above) |
| Linux x64 | yes | yes | yes (udev rule, see above) |
| macOS Apple Silicon | yes | yes | yes |
| macOS Intel, Linux arm64 | yes | no (no openXC7 package) | yes |

CI runs every test on `windows-latest`, `ubuntu-24.04` and `macos-latest` (Apple Silicon). On
Linux it also runs the testbenches with Verilator.

## Options

- `-DFPGA_TOOLCHAIN_MODE=AUTO|SYSTEM|MANAGED`: where tools come from. AUTO uses `.toolchain/`,
  then PATH, then downloads.
- `-DFPGA_<TOOL>_EXECUTABLE=<path>`: use a specific tool, e.g. `FPGA_YOSYS_EXECUTABLE`.
- `FPGA_TOOLCHAIN_DIR` (CMake variable or environment variable): share one toolchain between projects.
- `FPGA_TOOLCHAIN_ARCHIVE_DIR`: install from pre-downloaded archives (offline labs).
  `FPGA_KEEP_DOWNLOADS=ON` keeps the archives in `.toolchain/downloads/` (CI caches them).
- `FPGA_WAVE_VIEWER=AUTO|VSCODE|SURFER|GTKWAVE|NONE`, `FPGA_WAVE_FORMAT=FST|VCD`.
- `FPGA_LINT_ARGS` (designs, default `-Wall`) / `FPGA_LINT_TB_ARGS` (testbenches, default `-Wall`
  without the testbench-style warnings PROCASSINIT, BLKSEQ, UNUSEDSIGNAL): Verilator lint flags.
  `NO_LINT` on a design or simulation skips its `<n>_lint`.
- `-DFPGA_TEST_VERILATOR=ON`: also run the testbenches with Verilator. Only this optional test
  needs a C++ compiler and make on PATH; the normal flow does not.

Design details: [`docs/architecture.md`](docs/architecture.md). Checks that need a person (VS Code
UI, a real board): [`docs/manual-checks.md`](docs/manual-checks.md).

## License

MIT, see [LICENSE](LICENSE). The downloaded tools keep their own licenses.
