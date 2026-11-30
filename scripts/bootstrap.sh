#!/bin/sh
# bootstrap.sh - Linux/macOS/Git Bash wrapper: checks CMake >= 3.25, then runs
# cmake/scripts/bootstrap.cmake. Extra arguments are passed to cmake before -P, e.g.:
#   ./scripts/bootstrap.sh -DFPGA_BUNDLES="ninja;oss-cad-suite" -DFPGA_FORCE=ON
set -eu

if ! command -v cmake >/dev/null 2>&1; then
  echo "CMake was not found on PATH. Install CMake 3.25 or newer, e.g.:" >&2
  echo "  macOS : brew install cmake" >&2
  echo "  Ubuntu: sudo apt install cmake   (24.04+; older: pip install cmake)" >&2
  echo "  any   : pip install cmake" >&2
  exit 1
fi

ver=$(cmake --version | head -n 1 | sed 's/[^0-9]*\([0-9][0-9]*\)\.\([0-9][0-9]*\).*/\1 \2/')
major=${ver% *}
minor=${ver#* }
case "$major$minor" in
  ''|*[!0-9]*) echo "Could not parse the CMake version from: $(cmake --version | head -n 1)" >&2; exit 1 ;;
esac
if [ "$major" -lt 3 ] || { [ "$major" -eq 3 ] && [ "$minor" -lt 25 ]; }; then
  echo "Found CMake $major.$minor but 3.25 or newer is required." >&2
  exit 1
fi

root=$(cd "$(dirname "$0")/.." && pwd)
exec cmake "$@" -P "$root/cmake/scripts/bootstrap.cmake"
