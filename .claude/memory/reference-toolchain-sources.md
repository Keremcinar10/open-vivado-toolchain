---
name: reference-toolchain-sources
description: "Pinned release tags, asset names, URLs and known SHA256 for OSS CAD Suite, openXC7 and Ninja (verified 2026-11-30)"
metadata:
  node_type: memory
  type: reference
  originSessionId: f720ccdd-6eeb-4abf-aaf2-02003585333f
  modified: 2026-11-30T06:38:11.704Z
---

Verified via the GitHub API on 2026-11-30. These go into `cmake/FPGAToolchainVersions.cmake` (the single source of truth); this note exists so a new session doesn't have to re-research them.

**OSS CAD Suite** — tag `2026-11-22`
- URL: `https://github.com/YosysHQ/oss-cad-suite-build/releases/download/2026-11-22/oss-cad-suite-<plat>-20261122.tgz`
- Platforms: `linux-x64` (754 MB), `linux-arm64`, `darwin-x64`, `darwin-arm64` (546 MB), `windows-x64` (610 MB). All are `.tgz`, including Windows.
- Upstream publishes **no checksums**, so compute the SHA256 on first download and pin it.
- Does NOT include nextpnr-xilinx or prjxray.

**openXC7 distribution** — tag `2026-11-27` (validated against yosys-release-tag `2026-11-22`, so bump both together)
- URL: `https://github.com/openXC7/distribution/releases/download/2026-11-27/openxc7-toolchain-<plat>-20261127.tgz`
- SHA256:
  - darwin-arm64: `9e3918d952e7f7eb9a3322f61365639ca8c373fc3317e4e09f1714a3f165a440`
  - linux-x86-64: `8640e1de69f4c0194d4cfa5546ecbf1cd691896e2374ea5d04a5b1902bdb3918`
  - windows-amd64: `8968b0f2271c1d1e71e1baf7d9cf59260903ec3204f5129d1905ff3e7c0de5a3`
- Layout:
  - `bin/` goes on the PATH.
  - chipdb: `share/nextpnr/himbaechel/xilinx/` (no `--chipdb` needed).
  - prjxray-db: `share/nextpnr/external/prjxray-db/artix7/`.
- `xc7a35tcpg236-1` (Basys 3) is listed with `generated: true`.
- CLI hint from the inventory: `nextpnr-xilinx --device <part> -o xdc= -o fasm= --report`.
- On Windows, `fasm2frames` uses OSS CAD Suite's Python.
- No packages for Intel macOS or Linux arm64.

**Ninja** — `github.com/ninja-build/ninja` releases (`ninja-win.zip`, `ninja-mac.zip`, `ninja-linux.zip`, `ninja-linux-aarch64.zip`). Latest is v1.13.2 (2025-11-20), also `ninja-winarm64.zip`; no upstream checksums, so compute them ourselves in 2a.

## Verified by inspecting the installed Windows bundles (2026-11-30, step 2a)
- **All SHA256 values are pinned** in `cmake/FPGAToolchainVersions.cmake`, every platform including ninja-winarm64.
- **Sizes and timing:** OSS CAD Suite extracts to 2.1 GB, openXC7 to 1.6 GB. A fresh bootstrap took 203 s; a re-run takes 0.3 s.
- **Tool versions:** Yosys 0.71+77, Icarus 14.0 (devel), openFPGALoader v1.2.0, OSS CAD Suite Python 3.11.6, nextpnr-xilinx 7077312a.
- **OSS CAD Suite (Windows):**
  - Top level: `bin/`, `lib/`, `environment.bat`, `environment.ps1`, `VERSION` (=20261122).
  - Python is `lib/python3.exe`. There is no surfer, no dot and no ninja, so Ninja must be its own bundle; the wave-viewer fallback on Windows is gtkwave.
  - `verilator` is present (`verilator_bin.exe`), but it needs a C++ compiler.
- **What `environment.bat` sets (mirror these in `FPGA_TOOLCHAIN_ENV`):**
  - `PATH` gets `bin` and `lib`.
  - `SSL_CERT_FILE=etc\cacert.pem`, `PYTHON_EXECUTABLE=lib\python3.exe`.
  - `QT_PLUGIN_PATH=lib\qt6\plugins`, `QT_LOGGING_RULES=*=false`.
  - `GTK_EXE_PREFIX` / `GTK_DATA_PREFIX` = root, plus the `GDK_PIXBUF_*` variables.
  - `OPENFPGALOADER_SOJ_DIR=share\openFPGALoader`.
- **openXC7 (Windows) `bin/`:** `nextpnr-xilinx.exe`, `xc7frames2bit.exe`, `bitread.exe`, `xc7patch.exe`, plus `fasm2frames.cmd`, `bit2fasm.cmd` and `xc7pll.cmd`.
  - **There is no `fpga-as`.**
  - The `.cmd` launchers go through `libexec/openxc7-python.cmd`, which looks for Python in this order: `OPENXC7_PYTHON`, then python3, then python, then `py -3`. **Set `OPENXC7_PYTHON` to the OSS CAD Suite `lib/python3.exe`** (verified working).
  - The pure-Python packages are in `lib/python3.12/site-packages`; the directory name doesn't matter.
- **nextpnr-xilinx CLI is himbaechel style:** `--device <part>`, `-o xdc=<f>`, `-o fasm=<f>`, `--report <json>`, `--freq`, `--json`, `-l/--log`, `--threads`, `--timing-allow-fail`; `--chipdb` is optional.
- **Chipdb:** `share/nextpnr/himbaechel/xilinx/chipdb-xc7a50t.bin` (used for the 35t).
- **prjxray-db:** `share/nextpnr/external/prjxray-db/artix7/xc7a35tcpg236-1/` contains `part.yaml`, `part.json`, `package_pins.csv`.
- **`fasm2frames` usage:** `--db-root DB --part PART [--sparse] [--emit_pudc_b_pullup] fn_in [fn_out]`.
