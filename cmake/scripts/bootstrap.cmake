# bootstrap.cmake - provision the managed toolchain into .toolchain/ (run before first configure).
# Usage:
#   cmake [-DFPGA_BUNDLES="ninja;oss-cad-suite;openxc7"] [-DFPGA_TOOLCHAIN_DIR=<dir>]
#         [-DFPGA_FORCE=ON] [-DFPGA_TOOLCHAIN_ARCHIVE_DIR=<dir>] -P cmake/scripts/bootstrap.cmake
# Default bundles: every bundle available for this host; unavailable ones (e.g. openxc7 on
# darwin-x64 / linux-arm64) are skipped with a warning. Idempotent: installed bundles are no-ops.
# Wrappers: scripts/bootstrap.ps1 (Windows), scripts/bootstrap.sh (Linux/macOS/Git Bash).
cmake_minimum_required(VERSION 3.25)
include("${CMAKE_CURRENT_LIST_DIR}/../FPGAToolchainProvision.cmake")

fpga_host_platform(platform)
if(platform STREQUAL "")
  cmake_host_system_information(RESULT os QUERY OS_NAME)
  cmake_host_system_information(RESULT arch QUERY OS_PLATFORM)
  message(FATAL_ERROR "[fpga] Unsupported host: ${os} ${arch}")
endif()
fpga_toolchain_dir(dir)

set(explicit FALSE)
if(DEFINED FPGA_BUNDLES AND NOT FPGA_BUNDLES STREQUAL "")
  set(bundles ${FPGA_BUNDLES})
  set(explicit TRUE)
else()
  set(bundles ${FPGA_BUNDLES_ALL})
endif()
set(force "")
if(FPGA_FORCE)
  set(force FORCE)
endif()

message(STATUS "[fpga] Host platform : ${platform}")
message(STATUS "[fpga] Toolchain dir : ${dir}")
set(installed "")
set(skipped "")
foreach(b IN LISTS bundles)
  fpga_bundle_info(${b} "${platform}" B)
  if(NOT B_SUPPORTED)
    if(explicit)
      message(FATAL_ERROR "[fpga] Bundle '${b}' is not available for ${platform}.")
    endif()
    message(WARNING "[fpga] '${b}' has no package for ${platform}; skipping. "
      "Simulation and synthesis still work; bitstream generation is unavailable on this host.")
    list(APPEND skipped ${b})
    continue()
  endif()
  fpga_provision_bundle(${b} ${force} PLATFORM "${platform}" RESULT_DIR bdir)
  list(APPEND installed "${b} ${B_TAG}")
endforeach()

message(STATUS "[fpga] ---------------------------------------------")
foreach(i IN LISTS installed)
  message(STATUS "[fpga] ready   : ${i}")
endforeach()
foreach(s IN LISTS skipped)
  message(STATUS "[fpga] skipped : ${s}")
endforeach()
if(EXISTS "${CMAKE_CURRENT_LIST_DIR}/doctor.cmake")
  include("${CMAKE_CURRENT_LIST_DIR}/doctor.cmake")
endif()
message(STATUS "[fpga] Next: cmake --preset default")
