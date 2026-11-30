# open-vivado-toolchain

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

> Status: Phase 1 in progress. The simulation and bitstream flows work end-to-end on Windows.
> VS Code integration, the Basys 3 example and CI are next.

## Quick start

```sh
# 1. Optional: download the toolchain up front (~0.8 GB download, ~3.7 GB on disk)
cmake -P cmake/scripts/bootstrap.cmake          # or: scripts/bootstrap.ps1 / scripts/bootstrap.sh

# 2. Configure (downloads whatever is still missing)
cmake --preset default

# 3. Build
cmake --build --preset default --target sim        # run all simulations (self-checking testbenches)
cmake --build --preset default --target wave       # run a simulation and open its waveform
cmake --build --preset default --target bitstream  # synth -> place & route -> .bit (+ report)
cmake --build --preset default --target flash      # program the Basys 3 (SRAM)

ctest --preset default                              # all tests; `--preset quick` = no toolchain needed
cmake -P cmake/scripts/doctor.cmake                 # which tools were found, and which flows work
```

## Using it in your design

```cmake
cmake_minimum_required(VERSION 3.25)
project(my_design LANGUAGES NONE)
list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/cmake")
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

### Targets per design

| Target | What it does |
|---|---|
| `<n>_sim` / `<n>_wave` | Run the simulation (Icarus by default) and write `<n>.fst`. `_wave` also opens it. |
| `<n>_synth` / `<n>_schematic` | Yosys synthesis / RTL schematic (`.dot`). |
| `<n>_pnr` / `<n>_report` | nextpnr-xilinx place & route / utilization and Fmax table. |
| `<n>_bitstream` | Writes `<n>.bit` and checks it. |
| `<n>_flash` / `<n>_flash_persist` | Program the board via openFPGALoader: SRAM / SPI flash. |

The aggregate targets `sim`, `synth`, `schematic`, `pnr`, `bitstream` and `report` run every
design. `wave` and `flash` run the first one declared. Outputs go to `build/<dir>/<name>/`.

Testbenches don't need `$dumpfile`; the framework wraps them. A run fails on a non-zero exit, on
lines starting with `ERROR`/`FATAL`, on `TEST FAILED`, or when `PASS_REGEX` is not matched.

## Platform support

| Host | Simulation & synthesis | Bitstream | Flash |
|---|---|---|---|
| Windows x64 | yes | yes | yes¹ |
| Linux x64 | yes | yes | yes² |
| macOS Apple Silicon | yes | yes | yes |
| macOS Intel, Linux arm64 | yes | no (no openXC7 package) | yes |

¹ openFPGALoader needs the Basys 3 USB interface bound to **WinUSB** (with [Zadig](https://zadig.akeo.ie/)).
This replaces the Digilent driver that Vivado uses.
² Needs a udev rule for FTDI `0403:6010` to flash without root.

## Options

- `-DFPGA_TOOLCHAIN_MODE=AUTO|SYSTEM|MANAGED`: where tools come from. AUTO uses `.toolchain/`,
  then PATH, then downloads.
- `-DFPGA_<TOOL>_EXECUTABLE=<path>`: use a specific tool, e.g. `FPGA_YOSYS_EXECUTABLE`.
- `FPGA_TOOLCHAIN_DIR` (CMake variable or environment variable): share one toolchain between projects.
- `FPGA_TOOLCHAIN_ARCHIVE_DIR`: install from pre-downloaded archives (offline labs).
- `FPGA_WAVE_VIEWER=AUTO|VSCODE|SURFER|GTKWAVE|NONE`, `FPGA_WAVE_FORMAT=FST|VCD`.

Design details: [`docs/architecture.md`](docs/architecture.md).

## License

MIT, see [LICENSE](LICENSE). The downloaded tools keep their own licenses.
