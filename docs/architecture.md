# Architecture & design reference

Detailed design for open-vivado-toolchain. Not auto-loaded: read only the section you need
(`grep -n "^## " docs/architecture.md`, then Read with offset/limit). Keep in sync with code.

## 1. Mission

A **zero-setup**, Vivado-free Verilog/SystemVerilog build system built on CMake, with VS Code
integration. It targets the university digital-design workflow on the **Digilent Basys 3**
(Artix-7 `xc7a35tcpg236-1`) and runs natively on **Windows, Linux and macOS (Apple Silicon)**.

A student should only need **CMake ≥ 3.25** (and VS Code if they want the IDE). Everything else
(Yosys, Icarus Verilog, Verilator, nextpnr-xilinx, prjxray, openFPGALoader, Ninja) is detected
on the system or downloaded as portable binaries into `.toolchain/`.

What we replace from Vivado:

| Vivado feature            | Our equivalent                                                      |
|---------------------------|---------------------------------------------------------------------|
| Behavioral simulation     | Icarus Verilog (default) / Verilator (opt-in) → `.fst` waveform      |
| Waveform window           | Surfer or VaporView VS Code extension                                |
| Synthesis                 | Yosys `synth_xilinx`                                                 |
| RTL schematic             | Yosys `show` → `.dot` (Graphviz preview ext.), optional netlistsvg  |
| Utilization report        | Yosys `stat -tech xilinx` + nextpnr `--report` JSON → `cmake -P` table |
| Implementation            | nextpnr-xilinx (openXC7, himbaechel engine)                          |
| Generate bitstream        | `fasm2frames` + `xc7frames2bit` (prjxray)                            |
| Hardware manager          | openFPGALoader `-b basys3`                                           |
## 2. Architecture (layers)

```
 ┌─────────────────────────────────────────────────────────────────────┐
 │  VS Code  (.vscode/: tasks, settings, extensions, launch of viewers)│
 ├─────────────────────────────────────────────────────────────────────┤
 │  User project CMakeLists.txt                                        │
 │    add_verilog_library / add_verilog_simulation / add_fpga_bitstream│
 ├─────────────────────────────────────────────────────────────────────┤
 │  cmake/FPGATargets.cmake      – public API, target generation        │
 │  cmake/boards/<board>.cmake   – part, pinout defaults, prog. cable   │
 │  cmake/scripts/*.cmake        – cmake -P helpers (report, wave, …)   │
 ├─────────────────────────────────────────────────────────────────────┤
 │  cmake/toolchain-fpga.cmake   – detect tools, set FPGA_* variables   │
 │  cmake/FPGAToolchainProvision.cmake – download/verify/extract bundles│
 │  cmake/FPGAToolchainVersions.cmake  – pinned versions + SHA256       │
 ├─────────────────────────────────────────────────────────────────────┤
 │  .toolchain/  oss-cad-suite/  openxc7/  ninja/  downloads/           │
 └─────────────────────────────────────────────────────────────────────┘
```

### 2.1 Toolchain bundles (verified 2026-11-30)

Provisioning works on **bundles**, not single tools:

| Bundle          | Provides                                                                  | Source |
|-----------------|---------------------------------------------------------------------------|--------|
| `oss-cad-suite` | yosys, iverilog/vvp, verilator, openFPGALoader, gtkwave, surfer, python3  | `github.com/YosysHQ/oss-cad-suite-build` releases |
| `openxc7`       | nextpnr-xilinx, fasm2frames, xc7frames2bit, bitread, xc7patch, chipdb, prjxray-db | `github.com/openXC7/distribution` releases |
| `ninja`         | ninja (CMake generator; needed because hosts may have no make/VS)        | `github.com/ninja-build/ninja` releases |

Important facts:
- **OSS CAD Suite does NOT contain nextpnr-xilinx or prjxray.** The Artix-7 back end comes only
  from openXC7.
- openXC7 release **`2026-11-27`** is validated against OSS CAD Suite **`2026-11-22`**
  (`BUILD-INFO.json` → `yosys-release-tag`). Always bump the two together.
- All assets are `.tgz` (also on Windows) → `file(ARCHIVE_EXTRACT)` handles them.
- Asset names:
  - `oss-cad-suite-{linux-x64,linux-arm64,darwin-x64,darwin-arm64,windows-x64}-YYYYMMDD.tgz`
    (~510–750 MB each; **no upstream checksums** → we pin our own SHA256).
  - `openxc7-toolchain-{linux-x86-64,darwin-arm64,windows-amd64}-YYYYMMDD.tgz` (~150–170 MB,
    upstream `SHA256SUMS` file exists).
- openXC7 package layout: `bin/` → PATH; chipdb in `share/nextpnr/himbaechel/xilinx/`
  (found from `--device` alone, no `--chipdb`); prjxray DB in
  `share/nextpnr/external/prjxray-db/<family>/` (Basys 3 → `artix7/xc7a35tcpg236-1/part.yaml`).
- `XILINX-PARTS-INVENTORY.json` lists `xc7a35tcpg236-1` as `"generated": true` (chipdb shipped;
  the 35T uses the 50T die).
- On Windows, `fasm2frames` needs Python → OSS CAD Suite `bin/` (and `lib/`) must be on PATH.

### 2.2 Platform support matrix

| Host               | Sim | Synth/Schematic/Report | P&R + bitstream | Flash |
|--------------------|-----|------------------------|-----------------|-------|
| Windows x64        | ✅  | ✅                     | ✅ (openXC7 windows-amd64) | ✅ (needs WinUSB driver, §8) |
| Linux x64          | ✅  | ✅                     | ✅              | ✅ (udev rule) |
| macOS arm64        | ✅  | ✅                     | ✅              | ✅ |
| macOS x64 (Intel)  | ✅  | ✅                     | ❌ no openXC7 package → clear configure warning, targets disabled | ✅ |
| Linux arm64        | ✅  | ✅                     | ❌ same as above | ✅ |

Unsupported back ends must degrade gracefully: configure succeeds, sim/synth targets exist,
bitstream targets print a clear message instead of failing obscurely.

### 2.3 Tool resolution order

`cmake/toolchain-fpga.cmake` resolves each tool in this order:

1. Explicit cache variable `FPGA_<TOOL>_EXECUTABLE` (e.g. `-DFPGA_YOSYS_EXECUTABLE=...`).
2. Managed install in `FPGA_TOOLCHAIN_DIR` (default `<repo>/.toolchain`) if already present.
3. System `PATH` (`find_program`), unless `FPGA_TOOLCHAIN_MODE=MANAGED`.
4. If still missing and `FPGA_AUTO_DOWNLOAD=ON` (default), provision the bundle that provides it.

Bundles are fetched **lazily**: the openXC7 bundle is only downloaded when an
`add_fpga_bitstream()` call actually needs it. `FPGA_TOOLCHAIN_MODE` ∈ `AUTO` (default) |
`SYSTEM` (never download) | `MANAGED` (ignore system tools; reproducible, used by CI).
A version check warns when a system Yosys is used together with the managed openXC7 bundle.

`toolchain-fpga.cmake` must work both as `-DCMAKE_TOOLCHAIN_FILE=cmake/toolchain-fpga.cmake`
and when simply `include()`d by `FPGATargets.cmake` (include guard, idempotent, no try_compile;
projects use `project(<name> LANGUAGES NONE)`).

### 2.4 Bootstrap

`cmake -P cmake/scripts/bootstrap.cmake` is the **single** provisioning implementation
(downloads Ninja + OSS CAD Suite + openXC7, verifies SHA256, extracts, writes
`.toolchain/toolchain-manifest.cmake`). `scripts/bootstrap.sh` and `scripts/bootstrap.ps1` are
thin wrappers that only check for CMake and call it. Ninja must exist *before* the first
configure, which is why bootstrap exists at all; everything else can also be provisioned during
configure. Downloads go to `.toolchain/downloads/` (an archive with a matching SHA256 is reused, otherwise re-downloaded with 3 retries; CMake cannot resume partial downloads; safe to delete), extraction to a temp
dir and then an atomic rename, so an interrupted download never leaves a half-installed bundle.

Managed layout:
```
.toolchain/
  downloads/                 archives being fetched; deleted after install unless FPGA_KEEP_DOWNLOADS=ON
  oss-cad-suite/             extracted bundle
  openxc7/                   extracted bundle
  ninja/                     ninja[.exe]
  toolchain-manifest.cmake   installed versions + paths (read by toolchain-fpga.cmake)
  <bundle>/.fpga-bundle-stamp  two lines: tag, asset file; a matching stamp = installed (no-op)
  .lock                      file(LOCK) guard; .tmp-<bundle>/ = in-progress extraction
```
Offline labs: FPGA_TOOLCHAIN_ARCHIVE_DIR. Mirror: FPGA_DOWNLOAD_MIRROR (base URL + asset name).
Quiet: FPGA_QUIET_DOWNLOAD. All settings are read from a CMake variable or the environment.

## 3. Build flow (per design)

Commands as generated by `cmake/FPGATargets.cmake`. They were verified on Windows on 2026-11-30.
For blinky: synth 5 s, P&R 3.4 s, bitstream 2.5 s. `<o>` = `build/.../<name>/`.

```
# Simulation (Icarus, default)
iverilog -g2012 -Wall -s fpga_sim_wrapper -o <o>/<n>.vvp -I... -D... <srcs> <tb> <o>/fpga_sim_wrapper.sv
vvp -n <o>/<n>.vvp -fst                  # via cmake -P run_sim.cmake; writes <o>/<n>.fst

# Simulation (Verilator, opt-in, needs host C++ compiler + make → not zero-setup on Windows)
verilator --binary --timing --trace-fst -Wall -Wno-fatal --top-module fpga_sim_wrapper ...

# Lint (<n>_lint; stamp file <o>/<n>_lint.stamp, so an unchanged design is not re-linted).
# No C++ compiler needed; warnings are fatal. Needs VERILATOR_ROOT (set by fpga_compute_env).
verilator --lint-only -DSYNTHESIS <FPGA_LINT_ARGS> -I.. -D.. --top-module <top> <srcs>        # bitstream
verilator --lint-only --timing --timescale 1ns/1ps <FPGA_LINT_TB_ARGS> -I.. -D..           --top-module fpga_sim_wrapper <srcs> <tb> <o>/fpga_sim_wrapper.sv                   # simulation

# Synthesis: yosys -q -l <o>/synth.log -s <o>/synth.ys   (script generated with file(CONFIGURE))
read_verilog -sv -D.. -I.. "<srcs>"
read_verilog -lib [-specify] +/xilinx/cells_sim.v +/xilinx/cells_xtra.v   # primitives (BUFG, PLLE2_*)
hierarchy -check -top <top>              # -D/-I unquoted: yosys reads a
#   quoted token as a FILE name, so defines/include dirs must not contain spaces or quotes (FATAL)
synth_xilinx -flatten -abc9 -arch xc7 -top <top>; tee -q -o <o>/<n>_utilization_synth.txt stat -tech xilinx
write_json <o>/<n>.json
# Schematic: proc; opt -fast; clean; write_json <n>_rtl.json; show -format dot -width -prefix <n>_schematic <top>
#   (runs in <o>: `show -prefix` accepts no quoted paths) [+ dot -Tsvg / netlistsvg if found]
#   (hierarchy without -check there: instantiated primitives stay boxes)

# Clock domains + CDC (part of <n>_synth; own step, so an XDC edit does not re-synthesize):
cmake -E env FPGA_CDC_JSON=<o>/<n>.json FPGA_CDC_TOP=<top> FPGA_CDC_XDC=<xdc> FPGA_CDC_OUT=<o>/<n>_cdc.txt \
      yosys -q -l <o>/cdc.log -c cmake/scripts/cdc_check.tcl   # Yosys built-in Tcl, ~0.5 s

# Place & route (himbaechel CLI). --timing-allow-fail unless STRICT_TIMING (Vivado-like: still
# writes a bitstream; the report prints FAIL + a warning). Then cmake -P report.cmake (-DCDC=<n>_cdc.txt:
# related-clock slack, asynchronous crossings, timing-accuracy note).
nextpnr-xilinx --device <part> --json <o>/<n>.json -o xdc=<xdc> -o fasm=<o>/<n>.fasm \
               --report <o>/<n>_report.json --freq <MHz> --timing-allow-fail --quiet -l <o>/pnr.log

# Bitstream (+ cmake -P check_bitstream.cmake: size and sync word AA995566)
fasm2frames --part <part> --db-root <prjxray-db>/artix7 <o>/<n>.fasm <o>/<n>.frames
xc7frames2bit --part_file <prjxray-db>/artix7/<part>/part.yaml \
              --part_name <part> --frm_file <o>/<n>.frames --output_file <o>/<n>.bit

# Program
openFPGALoader -b basys3 <top>.bit          # SRAM (volatile)
openFPGALoader -b basys3 -f <top>.bit       # SPI flash (persistent)
```

All tool invocations run through `cmake -E env --modify PATH=path_list_prepend:...` so the
managed bundle's `bin/` (and on Windows `lib/`) is on PATH without touching the user's shell.
This is why the minimum CMake version is **3.25**.

### 3.1 Simulation conventions

- The framework **generates a wrapper top** `fpga_sim_wrapper` that instantiates the testbench
  and does `$dumpfile`/`$dumpvars`. Testbenches therefore **should not** call `$dumpfile`
  themselves. Same mechanism works for Icarus and Verilator.
- Testbenches should be **self-checking**: print `TEST PASSED` and `$finish` on success, and
  `TEST FAILED ...` / `$error` / `$fatal` on failure.
- PASS/FAIL is decided by `cmake/scripts/run_sim.cmake`, because exit codes differ across
  simulators. A run FAILS on any of:
  - a non-zero exit code or a timeout;
  - output matching `FAIL_REGEX` (default: lines starting with `FATAL`/`ERROR`/`%Error`/`%Fatal`,
    or containing `TEST FAILED`);
  - `PASS_REGEX` given but not matched.

  `PASS_REGEX` is **optional**, so student testbenches without a pass message still work.
- `<n>_sim` always re-runs; compilation (`.vvp`) is incremental (sources + `.vh/.svh` in include
  dirs). The simulation runs in `build/.../<n>/` unless `WORKING_DIRECTORY` is given (relevant for
  `$readmemh`). The log is `<n>_sim.log`; the waveform is kept on failure.
- `<n>_wave` runs the simulation and then opens the wave, even if it failed (for debugging).
  Viewer: `FPGA_WAVE_VIEWER` AUTO → VSCODE (`code -r`) > SURFER > GTKWAVE (started detached).
- Targets per sim: `<n>_image` (compile), `<n>_sim`, `<n>_wave`. `NO_AGGREGATE` keeps a sim out of
  `sim`/`wave` (used for expected-failure sims). `FPGA_DEFAULT_WAVE_TARGET` (cache) is validated at the end
  of configure via `cmake_language(DEFER)`. ARGS elements must not contain `|`.
- CTest `sim.<n>` = `cmake --build build --target <n>_sim`. It uses `RESOURCE_LOCK fpga_build_tree`
  so that parallel ctest never runs two ninja processes on the same build tree.
- Waveform format: **FST** by default (`FPGA_WAVE_FORMAT=FST|VCD`).

## 4. Public CMake API (`cmake/FPGATargets.cmake`)

```cmake
add_verilog_library(<name>
    SOURCES <files...>
    [INCLUDE_DIRS <dirs...>] [DEFINES <NAME[=VAL]>...] [LINK <other_libs...>])

add_verilog_simulation(<name>
    TOP_MODULE <tb_module>            # testbench top
    TESTBENCH <tb files...>
    [SOURCES <rtl files...>] [LINK <libs...>]
    [SIMULATOR ICARUS|VERILATOR]      # default: ${FPGA_DEFAULT_SIMULATOR} (ICARUS)
    [DEFINES ...] [INCLUDE_DIRS ...] [ARGS <plusargs...>]
    [PASS_REGEX <re>] [TIMEOUT <s>]   # default 300 s
    [WORKING_DIRECTORY <dir>]         # default build/.../<name>/ ($readmemh paths!)
    [NO_TEST] [NO_AGGREGATE] [NO_LINT])

add_fpga_bitstream(<name>
    BOARD basys3                      # loads cmake/boards/basys3.cmake (part, cable, clock)
    TOP_MODULE <top>
    CONSTRAINTS <xdc...>              # several files are merged
    [SOURCES <rtl...>] [LINK <libs...>] [DEFINES ...] [INCLUDE_DIRS ...]
    [PART <override>] [FREQ_MHZ <n>]  # default: board clock (100 MHz)
    [YOSYS_ARGS ...] [NEXTPNR_ARGS ...]
    [STRICT_TIMING]                   # fail P&R on timing violations (default: warn, like Vivado)
    [NO_TEST] [NO_AGGREGATE] [NO_LINT])
```

Cache options: `FPGA_DEFAULT_SIMULATOR`, `FPGA_WAVE_FORMAT` (FST|VCD), `FPGA_WAVE_VIEWER`
(AUTO|VSCODE|SURFER|GTKWAVE|NONE), `FPGA_AGGREGATE_TARGETS`, `FPGA_DEFAULT_WAVE_TARGET`,
`FPGA_DEFAULT_FLASH_TARGET`, `FPGA_LINT_ARGS` (default `-Wall`), `FPGA_LINT_TB_ARGS` (default
`-Wall -Wno-PROCASSINIT -Wno-BLKSEQ -Wno-UNUSEDSIGNAL`: testbench idioms such as `logic clk = 0;`
plus `always #5 clk = ~clk;`), plus the toolchain options in §2.3. Both lint options may be
space- or `;`-separated; a flag that itself contains spaces must be quoted.

Libraries are `INTERFACE` targets carrying properties `FPGA_SOURCES`, `FPGA_INCLUDE_DIRS`,
`FPGA_DEFINES`, `FPGA_LINK`; consumers flatten them transitively (dedupe, keep order).

Generated targets (per `<name>`) and aggregate targets:

| Per design             | What it does                                             | Aggregate |
|------------------------|----------------------------------------------------------|-----------|
| `<name>_image`         | compile only (`.vvp` / Verilator binary), incremental    | –           |
| `<name>_sim`           | compile + run simulation → `<b>/<name>/<name>.fst`        | `sim`       |
| `<name>_wave`          | run sim, then open the waveform (even on failure)         | `wave`      |
| `<name>_lint`          | Verilator `--lint-only` (sims: TB + RTL; bitstreams: RTL) | `lint`      |
| `<name>_synth`         | Yosys → netlist JSON + `stat` utilization                 | `synth`     |
| `<name>_schematic`     | RTL `.dot` (+ `.svg` if netlistsvg/graphviz available)    | `schematic` |
| `<name>_pnr`           | nextpnr-xilinx → `.fasm` + `report.json`                  | `pnr`       |
| `<name>_bitstream`     | `.bit`                                                    | `bitstream` |
| `<name>_report`        | pretty utilization/timing table via `cmake -P`            | `report`    |
| `<name>_flash`         | program SRAM via openFPGALoader                           | `flash`     |
| `<name>_flash_persist` | write SPI flash                                           | –           |

Simulations are also registered as CTest tests (label `sim`); synth/bitstream builds get CTest
tests with labels `synth` / `bitstream`; lint targets get `lint.<name>` (label `lint`). Without
Verilator, `<name>_lint` is a target that prints why it fails and no lint test is registered, so
SYSTEM installs without Verilator still configure. If a simulation and a bitstream share a name,
only the first gets `<name>_lint` (with a warning). Aggregate `flash` programs `FPGA_DEFAULT_FLASH_TARGET`
(default: the first `add_fpga_bitstream` declared). Every output stays inside the build tree.

Naming conventions in CMake code: public functions `add_verilog_*` / `add_fpga_*`; internal
functions/macros `_fpga_*`; cache/global variables `FPGA_*`; target properties `FPGA_*`.
Use `cmake_parse_arguments(PARSE_ARGV ...)`, `message(FATAL_ERROR)` with actionable text, and
never leak variables into the caller's scope.

## 5. VS Code integration (`.vscode/`)

- `extensions.json`: Surfer (`surfer-project.surfer`), VaporView (`lramseyer.vaporview`),
  CMake Tools (`ms-vscode.cmake-tools`), Verilog-HDL (`mshr-h.veriloghdl`), Graphviz preview
  (`tintinweb.graphviz-interactive-preview`). IDs verified on Open VSX (2026-11-30).
- `settings.json`:
  - `cmake.useCMakePresets: always`, `cmake.configureOnOpen: false` (a configure may download
    the toolchain, so it should not start just because the folder was opened).
  - `workbench.editorAssociations`: `*.fst` / `*.vcd` / `*.ghw` → `surfer.waveformViewer`
    (VaporView's viewType is `vaporview.waveformViewer`; mshr-h also claims `*.vcd` with
    `verilog.fliplotEditor`, hence the explicit association).
  - Linter `iverilog` with `-g2012 -Wall -i`: the extension lints only the open file, and `-i`
    ignores modules defined in other files.
  - `verilog.linting.path` is **not** set: it is a directory joined with `iverilog`, it gets no
    `${workspaceFolder}` expansion, and on Windows the suite's executables also need `lib/` on
    PATH. The README tells users to set PATH (or the user setting) themselves.
  - `.toolchain/` and `build*/` are excluded from search and file watching.
- `tasks.json`: 13 `FPGA: …` process tasks that only call `cmake` / `ctest` (Bootstrap, Doctor,
  Configure, Simulate, Simulate + waveform, Lint, Synthesize, Schematic, Bitstream, Report, Flash,
  Build target… with a prompt, Run tests). Build tasks depend on `FPGA: Configure`. Inline problem
  matchers: HDL errors (`file:line: error:` / `ERROR:` / `syntax error` from Icarus and Yosys),
  HDL warnings (`warning:` / `Warning:` / `sorry:`), Verilator `%Error|%Warning[-CODE]: file:line:col:`.
  nextpnr errors carry no file location and are not matched.
- `tests/quick/test_vscode.cmake` checks tasks/settings/extensions against the repo.
- `CMakePresets.json` (repo root): `default` (Ninja, `build/`), `ci` (`FPGA_TOOLCHAIN_MODE=MANAGED`).

## 6. Repository layout

```
CLAUDE.md                     slim, auto-loaded rules + pointers
docs/architecture.md          this file (detailed design, read on demand)
docs/manual-checks.md         checklists that need a person (VS Code UI, real board)
.claude/                      settings.json (hook, no attribution), hooks/, agents/fpga-reviewer.md
README.md                     user-facing quick start
CMakeLists.txt                top-level: includes cmake/, adds examples/ and tests/
CMakePresets.json
cmake/
  toolchain-fpga.cmake        tool detection (usable as CMAKE_TOOLCHAIN_FILE)
  FPGAToolchainVersions.cmake pinned versions/URLs/SHA256 (single source of truth)
  FPGAToolchainProvision.cmake download/verify/extract helpers (shared with bootstrap)
  FPGATargets.cmake           public API
  boards/basys3.cmake         board definition
  scripts/                    cmake -P helpers: bootstrap, doctor, report, open_wave, ...;
                              cdc_check.tcl runs inside Yosys (its built-in Tcl)
  templates/                  sim wrapper, yosys/nextpnr script templates (configure_file)
scripts/
  bootstrap.sh / bootstrap.ps1  thin wrappers around cmake/scripts/bootstrap.cmake
examples/basys3_counter/
  CMakeLists.txt
  rtl/  tb/  constraints/basys3.xdc
tests/                        CTest: quick (no toolchain) unit tests, smoke e2e, fixtures/,
                              multiclock/ (XDC + 2 clocks), cdc/ (every CDC class, cdc.cdc_cases)
.vscode/                      tasks.json, settings.json, extensions.json
.github/workflows/ci.yml      matrix: ubuntu-24.04, macos-latest (arm64), windows-latest
```

## 7. HDL & constraint conventions

- Files: `.sv` for SystemVerilog, `.v` for plain Verilog, one module per file, file name =
  module name. Testbenches `tb_<module>.sv` in `tb/`.
- Start every file with `` `default_nettype none `` and end with `` `default_nettype wire ``.
- Subset that works in Icarus `-g2012`, Yosys `read_verilog -sv` **and** Verilator:
  `logic`, `always_ff`, `always_comb`, `localparam`, `typedef enum logic [..]`, parameters,
  `$clog2`. **Avoid**: interfaces, classes, packages with complex content, `unique case` in
  RTL meant for Icarus, assertions/SVA in synthesizable files, `string` in RTL.
  (Optional future: yosys-slang plugin for fuller SV.)
- Synchronous active-high reset, single 100 MHz clock domain `clk` on Basys 3 (pin W5) unless a
  design needs more. Simulation-friendly parameters (e.g. `CLK_DIV`) so testbenches can run fast.
- XDC: only the subset nextpnr-xilinx understands — `set_property PACKAGE_PIN`,
  `set_property IOSTANDARD`, simple `get_ports` with `{name[i]}` indices; `create_clock` may be
  ignored (clock target passed via `--freq`). Don't rely on Vivado-only commands.
- Verified with nextpnr-xilinx 7077312a: `set_property PACKAGE_PIN`, `set_property IOSTANDARD`, and
  `create_clock -period <ns> [get_ports clk]` (`-name` is ignored with a warning). Without
  create_clock you get a "no timing constraint" warning; --freq is then used.

## 8. Platform notes

- **Windows:** use paths without spaces for `.toolchain/` (OSS CAD Suite recommendation).
  Native Windows binaries are used; WSL is **not** required. openFPGALoader needs the Basys 3
  FTDI (0403:6010, interface 0) bound to **WinUSB via Zadig** — this conflicts with Digilent
  Adept/Vivado drivers; document how to revert. Watch out for MAX_PATH during extraction.
- **macOS:** files downloaded by CMake/libcurl get no quarantine xattr, so Gatekeeper is not an
  issue; if a user downloads manually, `xattr -dr com.apple.quarantine .toolchain`.
- **Linux:** udev rule for FTDI 0403:6010 so flashing works without root.
- Disk: OSS CAD Suite ≈ 0.6–0.75 GB download, several GB extracted. `FPGA_TOOLCHAIN_DIR` can
  point to a shared location (e.g. `~/.cache/open-vivado-toolchain`) to reuse across projects.

## 9. Testing & CI

- `ctest --preset default -L sim` must pass on every platform; `-L bitstream` on the platforms
  in §2.2 that support it. Bitstream test = build succeeds and the `.bit` file is non-empty with
  a valid Xilinx sync word (`0xAA995566`) — checked by a `cmake -P` script.
- CI (`.github/workflows/ci.yml`) runs on `ubuntu-24.04`, `macos-latest` (Apple Silicon; the
  `macos-14` image was retired) and `windows-latest` (the `lint` label runs on all three): bootstrap → `cmake --preset ci` →
  `ctest --preset ci` → uploads `.bit` + `*_report.md` (and logs on failure).
  - It caches `.toolchain/downloads` (archives, ~0.8 GB per OS), keyed on OS + arch + the hash of
    `cmake/FPGAToolchainVersions.cmake`. The extracted trees (~3.7 GB per OS) would exceed
    GitHub's 10 GB cache limit for three OSes. The cache is saved right after bootstrap, so a
    test failure does not lose it. `FPGA_KEEP_DOWNLOADS=ON` is set only on the bootstrap step
    (as a job-level variable it leaked into `quick.provision`).
  - Linux also configures with `-DFPGA_TEST_VERILATOR=ON` (adds `sim.smoke_verilator` and
    `sim.counter_top_verilator`; the runner has g++ and make).
  - A whole run takes about 1.5 minutes per OS with a warm cache.
  - `tests/quick/test_ci.cmake` checks the workflow text (matrix, cache key, presets, pinned
    actions, no extra host tools).
- `flash` is never run in CI (no hardware). Manual checks (VS Code UI, board) are listed in
  `docs/manual-checks.md`.
- Fresh-clone end-to-end run (step 4b, 2026-11-30, Windows 11, GitHub clone of `ce588e0`, no
  `FPGA_*` environment): `scripts/bootstrap.ps1` with a full download took ~14 min and 3.7 GB.
  Then doctor, configure (no new download), `sim`, `lint`, `synth`, `schematic`, `bitstream`,
  `report` and `ctest --preset default` (28/28) all passed, following the README as written.
  A second bootstrap from Git Bash (`scripts/bootstrap.sh`) was a 1 s no-op.
- Label `quick`: script-mode unit tests that need NO toolchain download (platform detection,
  report parsing and bitstream check against fixtures in `tests/fixtures/`). Each sub-step adds
  some. The `fpga-reviewer` subagent (`.claude/agents/`) runs them plus a diff review.
- A PostToolUse hook (`.claude/hooks/check-edit.sh`) syntax-checks every edited
  `.cmake`/`CMakeLists.txt`/`.json`/`.sv` file (parse only, never executes; CMake line numbers are
  +1 because of the injected `return()`).

## 10. Open questions / risks

Resolved in step 2a by inspecting the installed Windows bundles (2026-11-30):
- nextpnr-xilinx 7077312a uses the **himbaechel CLI**: `--device`, `-o xdc=`, `-o fasm=`, `--report`,
  `--freq`, `-l`. `--chipdb` is optional. A `--help` probe is kept only for older system installs.
- **No `fpga-as`** in the package → bitstream = `fasm2frames.cmd` + `xc7frames2bit.exe`.
- openXC7 `.cmd` launchers need Python → set **`OPENXC7_PYTHON`** to OSS CAD Suite `lib/python3.exe`.
- OSS CAD Suite Windows env (from `environment.bat`) to mirror in `FPGA_TOOLCHAIN_ENV`:
  - `PATH` gets `bin` and `lib`.
  - `SSL_CERT_FILE`, `PYTHON_EXECUTABLE`, `QT_PLUGIN_PATH`, `GTK_EXE_PREFIX`/`GTK_DATA_PREFIX`, `GDK_PIXBUF_*`.
  - `OPENFPGALOADER_SOJ_DIR=share/openFPGALoader`.
- OSS CAD Suite Windows ships **no surfer, no Graphviz dot, no ninja**:
  - Ninja comes from its own bundle.
  - Windows wave fallback = gtkwave.
  - Schematic = `.dot` + VS Code Graphviz preview.
- Extraction had no MAX_PATH problems (repo path without spaces). Sizes: OSS CAD Suite 2.1 GB,
  openXC7 1.6 GB.

Resolved in step 3:
- VS Code viewTypes: `surfer.waveformViewer`, `vaporview.waveformViewer` (see §5).
- The suite's `verilator_bin` has its build-time root baked in (`/yosyshq/share/verilator` on
  Windows). `fpga_compute_env()` sets `VERILATOR_ROOT` to the bundled `share/verilator` when the
  managed Verilator is used. With it, `verilator --lint-only` works on Windows without a C++
  compiler; step 4a builds the `<n>_lint` targets on this.
- Icarus cannot index a constant array with two variables (`LIT[s][d]` asserts at run time);
  use a flat vector (`LIT[s*16 + d]`). A `case` of constant part-selects inside `always_comb`
  gives "sorry: constant selects" notes; an indexed part-select (`v[{i, 2'b00} +: 4]`) does not.
- The Linux and macOS bundles work: CI passes on all three hosts (first run 2026-11-30).

Resolved in 2d: `cmake -E env ... -- fasm2frames.cmd args` works (verified).
Resolved in 2b: CMake loads CMAKE_TOOLCHAIN_FILE before the Ninja generator looks for its make
program, so the toolchain file can provision Ninja (verified with .toolchain/ninja deleted).
Also found: on Windows the suite exes (yosys, vvp, ...) need OSS CAD Suite `lib/` on PATH (DLLs), so
EVERY tool invocation must go through `fpga_env_command()`; `bin/verilator` is a perl script there,
so the Windows lookup uses `verilator_bin`.

Resolved in 5b2 (2026-12-14, timing research):
- nextpnr-xilinx's own delay model is coarse. Its `--sdf` output has min = typ = max on every
  net, the same clock arrival on every FF (no skew), generic LUT/FF delays and placeholder
  setup/hold (100/200 ps). prjxray-db has per-pip fast/slow min/max delays and cell HOLD values,
  but they are per tile type, the meaning of the 4 values is undocumented, and openXC7 measured
  stock delays ~19% optimistic against Vivado (openXC7/nextpnr PR #252, calibration only for
  XC7VX485T). So **no hold analysis is built**: without Vivado or a board it cannot be validated.
  The report says "hold not analysed" and that Fmax/slack are an optimistic estimate.
- What was built instead (no delay data needed): `cdc_check.tcl` finds clock domains, derives
  related-clock edge relations from PLL/MMCM parameters + the XDC period, and checks FF->FF
  crossings between unrelated clocks structurally (SYNC/LOGIC/UNSYNC, MULTI). nextpnr times
  cross-clock paths only as "max delay"; report.cmake compares those with the requirement.
- It runs in Yosys' built-in Tcl, not `cmake -P`: the netlist JSON is ~15 MB (cell library
  included) and CMake's `string(JSON)` re-parses the whole text on every GET. Selections work on
  whole wires, so the script runs `splitnets -ports` first (ASYNC_REG names are read before,
  because splitnets drops wire attributes). Integer params come back as raw bytes from
  `rtlil::get_param -string` → read with `-int`.
- `hierarchy -check` before `synth_xilinx` rejected every instantiated primitive (BUFG, PLLE2_*):
  synth.ys now reads `cells_sim.v`/`cells_xtra.v` as `-lib` first.

Still open:
- Flashing a real Basys 3 (no board yet): the Zadig / udev steps in the README are unverified.
- Hold analysis / calibrated delays: revisit with a Basys 3 (and ideally Vivado for comparison).
- CDC: BRAM/DSP/SRL/LUTRAM endpoints, PLL input-vs-output phase (reported as not timed),
  clock muxes (BUFGCTRL: I0 only), fabric-generated clocks (treated as asynchronous).
