# test_lint.cmake - quick test (no toolchain): configures a throwaway project that includes
# cmake/FPGATargets.cmake with fake tool paths (cmake itself) and checks the <name>_lint wiring:
# target + CTest lint.<name>, NO_LINT, NO_TEST, TB flags (FPGA_LINT_TB_ARGS split on spaces,
# --timing), and that a missing Verilator gives a failing target instead of a configure error.
# Usage: cmake -DWORK=<scratch> -DNINJA=<ninja exe> -P tests/quick/test_lint.cmake
cmake_minimum_required(VERSION 3.25)
if(NOT WORK OR NOT NINJA)
  message(FATAL_ERROR "pass -DWORK=<scratch dir> -DNINJA=<path to ninja>")
endif()
get_filename_component(repo "${CMAKE_CURRENT_LIST_DIR}/../.." ABSOLUTE)
file(REMOVE_RECURSE "${WORK}")
file(WRITE "${WORK}/proj/rtl.sv" "module dut; endmodule\n")
file(WRITE "${WORK}/proj/tb.sv" "module tb; dut u(); endmodule\n")
file(WRITE "${WORK}/proj/CMakeLists.txt" [=[
cmake_minimum_required(VERSION 3.25)
project(t LANGUAGES NONE)
include("@repo@/cmake/FPGATargets.cmake")
add_verilog_simulation(a TOP_MODULE tb TESTBENCH tb.sv SOURCES rtl.sv)
add_verilog_simulation(b TOP_MODULE tb TESTBENCH tb.sv SOURCES rtl.sv NO_LINT)
add_verilog_simulation(c TOP_MODULE tb TESTBENCH tb.sv SOURCES rtl.sv NO_TEST)
set(r "")
foreach(t a_lint b_lint c_lint lint)
  if(TARGET ${t})
    string(APPEND r "${t};")
  endif()
endforeach()
file(WRITE "${CMAKE_BINARY_DIR}/result.txt" "${r}")
]=])
file(READ "${WORK}/proj/CMakeLists.txt" txt)
string(REPLACE "@repo@" "${repo}" txt "${txt}")
file(WRITE "${WORK}/proj/CMakeLists.txt" "${txt}")

# PATH holds only an empty dir so host tools cannot leak in; SYSTEM mode never downloads.
file(MAKE_DIRECTORY "${WORK}/sys")
file(TO_NATIVE_PATH "${WORK}/sys" sysnative)
set(fake "${CMAKE_COMMAND}")
set(fails 0)
macro(fail what)
  message(SEND_ERROR "FAIL ${what}")
  math(EXPR fails "${fails}+1")
endmacro()
function(configure bdir)
  execute_process(COMMAND "${CMAKE_COMMAND}" -E env "PATH=${sysnative}"
      "${CMAKE_COMMAND}" -S "${WORK}/proj" -B "${WORK}/${bdir}" -G Ninja
      "-DCMAKE_MAKE_PROGRAM=${NINJA}" -DFPGA_TOOLCHAIN_MODE=SYSTEM
      "-DFPGA_TOOLCHAIN_DIR=${WORK}/none" -DFPGA_WAVE_VIEWER=NONE
      "-DFPGA_IVERILOG_EXECUTABLE=${fake}" "-DFPGA_VVP_EXECUTABLE=${fake}" ${ARGN}
    RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE out)
  if(NOT rc EQUAL 0)
    message(FATAL_ERROR "FAIL ${bdir}: configure failed:\n${out}")
  endif()
  file(READ "${WORK}/${bdir}/result.txt" res)
  execute_process(COMMAND "${CMAKE_CTEST_COMMAND}" --test-dir "${WORK}/${bdir}" -N
    OUTPUT_VARIABLE tests)
  file(READ "${WORK}/${bdir}/build.ninja" ninja)
  set(RES "${res}" PARENT_SCOPE)
  set(TESTS "${tests}" PARENT_SCOPE)
  set(NINJA_FILE "${ninja}" PARENT_SCOPE)
endfunction()

# 1. Verilator present (fake path): lint targets, tests and flags.
configure(with "-DFPGA_VERILATOR_EXECUTABLE=${fake}" "-DFPGA_LINT_TB_ARGS=-Wall -Wno-FOO")
if(NOT RES STREQUAL "a_lint;c_lint;lint;")
  fail("lint targets: got '${RES}', want 'a_lint;c_lint;lint;' (NO_LINT must drop b_lint)")
endif()
if(NOT TESTS MATCHES "lint\\.a")
  fail("lint.a test missing")
endif()
if(TESTS MATCHES "lint\\.c")
  fail("NO_TEST: lint.c test must not exist")
endif()
if(NOT NINJA_FILE MATCHES "--lint-only --timing")
  fail("TB lint command lacks '--lint-only --timing'")
endif()
if(NOT NINJA_FILE MATCHES " -Wall -Wno-FOO ")
  fail("FPGA_LINT_TB_ARGS was not split on spaces")
endif()

# 2. No Verilator: configure still works, the target explains itself, no CTest entry.
configure(without)
if(NOT RES MATCHES "a_lint;")
  fail("a_lint missing without Verilator")
endif()
if(TESTS MATCHES "lint\\.a")
  fail("lint.a test must not exist without Verilator")
endif()
execute_process(COMMAND "${CMAKE_COMMAND}" --build "${WORK}/without" --target a_lint
  RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE out)
if(rc EQUAL 0)
  fail("a_lint must fail without Verilator")
endif()
if(NOT out MATCHES "Verilator was not found")
  fail("a_lint does not say why it fails:\n${out}")
endif()

if(fails GREATER 0)
  message(FATAL_ERROR "test_lint: ${fails} failure(s)")
endif()
file(REMOVE_RECURSE "${WORK}")
message(STATUS "test_lint: PASS")
