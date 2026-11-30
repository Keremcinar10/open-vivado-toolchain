# test_provision.cmake - quick test (no network): install a fake bundle via file:// URL and via
# FPGA_TOOLCHAIN_ARCHIVE_DIR; checks flattening, stamp, manifest, idempotency, SHA256 rejection.
# Usage: cmake -DWORK=<empty scratch dir> -P tests/quick/test_provision.cmake   (exit 0 = pass)
cmake_minimum_required(VERSION 3.25)
if(NOT WORK)
  message(FATAL_ERROR "pass -DWORK=<scratch dir>")
endif()
# Settings are also read from the environment (e.g. CI exports FPGA_KEEP_DOWNLOADS=ON); keep the
# test hermetic.
foreach(v FPGA_KEEP_DOWNLOADS FPGA_DOWNLOAD_MIRROR FPGA_TOOLCHAIN_ARCHIVE_DIR FPGA_TOOLCHAIN_DIR)
  unset(ENV{${v}})
endforeach()
set(prov "${CMAKE_CURRENT_LIST_DIR}/../../cmake/FPGAToolchainProvision.cmake")
# libcurl wants file:///C:/... for Windows drive paths, file:///abs on POSIX.
if(WORK MATCHES "^[A-Za-z]:")
  set(F "file:///")
else()
  set(F "file://")
endif()

if(MODE STREQUAL "bad_sha")  # child process: must fail
  include("${prov}")
  set(FPGA_TOOLCHAIN_DIR "${WORK}/tc_bad")
  set(FPGA_QUIET_DOWNLOAD ON)
  fpga_provision_bundle(ninja URL "${F}${WORK}/src/fake.tgz" FILE fake.tgz TAG t
    SHA256 0000000000000000000000000000000000000000000000000000000000000000)
  return()
endif()

file(REMOVE_RECURSE "${WORK}")
file(MAKE_DIRECTORY "${WORK}/src/pkg/bin")
file(WRITE "${WORK}/src/pkg/bin/hello.txt" "hi\n")
execute_process(COMMAND "${CMAKE_COMMAND}" -E tar czf fake.tgz pkg
  WORKING_DIRECTORY "${WORK}/src" RESULT_VARIABLE rc)
file(SHA256 "${WORK}/src/fake.tgz" sha)

include("${prov}")
set(FPGA_QUIET_DOWNLOAD ON)

# 1) download path (file:// URL), single top dir must be flattened
set(FPGA_TOOLCHAIN_DIR "${WORK}/tc")
fpga_provision_bundle(ninja URL "${F}${WORK}/src/fake.tgz" FILE fake.tgz SHA256 ${sha} TAG t1
  RESULT_DIR d)
foreach(f "${d}/bin/hello.txt" "${d}/.fpga-bundle-stamp" "${WORK}/tc/toolchain-manifest.cmake")
  if(NOT EXISTS "${f}")
    message(FATAL_ERROR "FAIL missing ${f}")
  endif()
endforeach()
if(EXISTS "${WORK}/tc/downloads/fake.tgz" OR EXISTS "${WORK}/tc/.tmp-ninja")
  message(FATAL_ERROR "FAIL archive/tmp not cleaned up")
endif()
include("${WORK}/tc/toolchain-manifest.cmake")
if(NOT FPGA_MANAGED_NINJA_TAG STREQUAL "t1")
  message(FATAL_ERROR "FAIL manifest tag '${FPGA_MANAGED_NINJA_TAG}'")
endif()

# 2) idempotent: same tag/file with an unreachable URL must be a no-op
fpga_provision_bundle(ninja URL "${F}${WORK}/does-not-exist.tgz" FILE fake.tgz SHA256 ${sha}
  TAG t1)

# 2b) FORCE reinstall over stale leftovers (.tmp/.old from a crashed run), uppercase SHA256 pin
file(WRITE "${WORK}/tc/.tmp-ninja/junk.txt" "stale")
file(WRITE "${WORK}/tc/.old-ninja/junk.txt" "stale")
string(TOUPPER "${sha}" SHA_UP)
fpga_provision_bundle(ninja FORCE URL "${F}${WORK}/src/fake.tgz" FILE fake.tgz SHA256 ${SHA_UP}
  TAG t1)
if(NOT EXISTS "${d}/bin/hello.txt" OR EXISTS "${WORK}/tc/.tmp-ninja" OR EXISTS "${WORK}/tc/.old-ninja")
  message(FATAL_ERROR "FAIL FORCE reinstall / stale cleanup")
endif()

# 3) offline archive dir is used instead of downloading
set(FPGA_TOOLCHAIN_DIR "${WORK}/tc2")
set(FPGA_TOOLCHAIN_ARCHIVE_DIR "${WORK}/src")
fpga_provision_bundle(ninja URL "${F}${WORK}/does-not-exist.tgz" FILE fake.tgz SHA256 ${sha}
  TAG t2 RESULT_DIR d2)
if(NOT EXISTS "${d2}/bin/hello.txt" OR NOT EXISTS "${WORK}/src/fake.tgz")
  message(FATAL_ERROR "FAIL offline archive install (or archive was deleted)")
endif()

# 4) wrong SHA256 must fail and leave no installed bundle
execute_process(COMMAND "${CMAKE_COMMAND}" -DWORK=${WORK} -DMODE=bad_sha
  -P "${CMAKE_CURRENT_LIST_FILE}" RESULT_VARIABLE rc OUTPUT_QUIET ERROR_VARIABLE err)
if(rc EQUAL 0 OR NOT err MATCHES "SHA256 mismatch" OR EXISTS "${WORK}/tc_bad/ninja")
  message(FATAL_ERROR "FAIL bad SHA256 was not rejected (rc=${rc})")
endif()

# 5) one top dir + a top-level dotfile must NOT be unwrapped
file(MAKE_DIRECTORY "${WORK}/src2/pkg")
file(WRITE "${WORK}/src2/pkg/a.txt" "a")
file(WRITE "${WORK}/src2/.hidden" "h")
execute_process(COMMAND "${CMAKE_COMMAND}" -E tar czf ../dot.tgz pkg .hidden
  WORKING_DIRECTORY "${WORK}/src2")
file(SHA256 "${WORK}/dot.tgz" sha2)
set(FPGA_TOOLCHAIN_DIR "${WORK}/tc3")
fpga_provision_bundle(ninja URL "${F}${WORK}/dot.tgz" FILE dot.tgz SHA256 ${sha2} TAG t3
  RESULT_DIR d3)
if(NOT EXISTS "${d3}/pkg/a.txt" OR NOT EXISTS "${d3}/.hidden")
  message(FATAL_ERROR "FAIL dotfile archive was wrongly unwrapped")
endif()

file(REMOVE_RECURSE "${WORK}")
message(STATUS "test_provision: PASS")
