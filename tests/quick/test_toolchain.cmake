# test_toolchain.cmake - quick test (no network): configures throwaway projects that include
# cmake/toolchain-fpga.cmake against a fake managed toolchain. Checks: MANAGED lookup, explicit
# -DFPGA_<ID>_EXECUTABLE survives a mode switch, mode switch re-resolves, fpga_require_tools fails
# clearly when downloads are not allowed.
# Usage: cmake -DWORK=<scratch> -DNINJA=<ninja exe> -P tests/quick/test_toolchain.cmake
cmake_minimum_required(VERSION 3.25)
if(NOT WORK OR NOT NINJA)
  message(FATAL_ERROR "pass -DWORK=<scratch dir> -DNINJA=<path to ninja>")
endif()
get_filename_component(repo "${CMAKE_CURRENT_LIST_DIR}/../.." ABSOLUTE)
file(REMOVE_RECURSE "${WORK}")
set(exe "")
if(CMAKE_HOST_WIN32)
  set(exe ".exe")
endif()
foreach(f "tc/oss-cad-suite/bin/yosys${exe}" "other/yosys${exe}" "sys/placeholder")
  file(WRITE "${WORK}/${f}" "")
  if(NOT CMAKE_HOST_WIN32)
    file(CHMOD "${WORK}/${f}" PERMISSIONS OWNER_READ OWNER_WRITE OWNER_EXECUTE)
  endif()
endforeach()
file(WRITE "${WORK}/tc/toolchain-manifest.cmake"
  "set(FPGA_MANAGED_OSS_CAD_SUITE_DIR \"${WORK}/tc/oss-cad-suite\")\n")
file(WRITE "${WORK}/proj/CMakeLists.txt"
  "cmake_minimum_required(VERSION 3.25)\nproject(t LANGUAGES NONE)\n"
  "include(\"${repo}/cmake/toolchain-fpga.cmake\")\n"
  "if(REQUIRE)\n  fpga_require_tools(\${REQUIRE})\nendif()\n"
  "file(WRITE \"\${CMAKE_BINARY_DIR}/result.txt\" \"\${FPGA_YOSYS_EXECUTABLE}|\${_FPGA_YOSYS_SOURCE}\")\n")

# PATH holds only an empty dir so host tools cannot leak in; FPGA_TOOLCHAIN_DIR = fake toolchain.
file(TO_NATIVE_PATH "${WORK}/sys" sysnative)
set(fails 0)
function(configure bdir expect_ok)
  execute_process(COMMAND "${CMAKE_COMMAND}" -E env "PATH=${sysnative}"
      "${CMAKE_COMMAND}" -S "${WORK}/proj" -B "${WORK}/${bdir}" -G Ninja
      "-DCMAKE_MAKE_PROGRAM=${NINJA}" "-DFPGA_TOOLCHAIN_DIR=${WORK}/tc" ${ARGN}
    RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE out)
  set(res "")
  if(EXISTS "${WORK}/${bdir}/result.txt")
    file(READ "${WORK}/${bdir}/result.txt" res)
  endif()
  set(RES "${res}" PARENT_SCOPE)
  set(OUT "${out}" PARENT_SCOPE)
  if((rc EQUAL 0) AND NOT expect_ok)
    message(SEND_ERROR "FAIL ${bdir}: configure succeeded but should fail")
  elseif(NOT (rc EQUAL 0) AND expect_ok)
    message(SEND_ERROR "FAIL ${bdir}: configure failed:\n${out}")
  endif()
endfunction()
macro(expect what got want)
  if(NOT "${got}" STREQUAL "${want}")
    message(SEND_ERROR "FAIL ${what}: got '${got}', want '${want}'")
    math(EXPR fails "${fails}+1")
  endif()
endmacro()

configure(b1 TRUE -DFPGA_TOOLCHAIN_MODE=MANAGED)
expect("managed yosys" "${RES}" "${WORK}/tc/oss-cad-suite/bin/yosys${exe}|MANAGED")
configure(b1 TRUE -DFPGA_TOOLCHAIN_MODE=SYSTEM)
expect("mode switch re-resolves" "${RES}" "|")

configure(b2 TRUE "-DFPGA_YOSYS_EXECUTABLE=${WORK}/other/yosys${exe}")
expect("explicit path" "${RES}" "${WORK}/other/yosys${exe}|EXPLICIT")
configure(b2 TRUE -DFPGA_TOOLCHAIN_MODE=SYSTEM)
expect("explicit survives mode switch" "${RES}" "${WORK}/other/yosys${exe}|EXPLICIT")

configure(b3 FALSE -DFPGA_TOOLCHAIN_MODE=SYSTEM -DREQUIRE=IVERILOG)
if(NOT OUT MATCHES "Required tool IVERILOG")
  message(SEND_ERROR "FAIL require_tools message missing:\n${OUT}")
endif()

if(fails GREATER 0)
  message(FATAL_ERROR "test_toolchain: ${fails} failure(s)")
endif()
file(REMOVE_RECURSE "${WORK}")
message(STATUS "test_toolchain: PASS")
