# test_run_sim.cmake - quick test (no simulator): PASS/FAIL decisions of cmake/scripts/run_sim.cmake,
# using `cmake -E echo/false` as a fake simulator.
# Usage: cmake -DWORK=<scratch dir> -P tests/quick/test_run_sim.cmake   (exit 0 = pass)
cmake_minimum_required(VERSION 3.25)
if(NOT WORK)
  message(FATAL_ERROR "pass -DWORK=<scratch dir>")
endif()
file(REMOVE_RECURSE "${WORK}")
file(MAKE_DIRECTORY "${WORK}")
set(script "${CMAKE_CURRENT_LIST_DIR}/../../cmake/scripts/run_sim.cmake")
set(fails 0)

# case: <expect PASS|FAIL> <CMD with '|' separators> [extra -D args...]
function(check expect cmd)
  execute_process(COMMAND "${CMAKE_COMMAND}" "-DCMD=${cmd}" "-DLOG=${WORK}/sim.log" ${ARGN}
    -P "${script}" RESULT_VARIABLE rc OUTPUT_QUIET ERROR_VARIABLE err)
  if((expect STREQUAL "PASS" AND NOT rc EQUAL 0) OR (expect STREQUAL "FAIL" AND rc EQUAL 0))
    message(SEND_ERROR "FAIL: expected ${expect} for '${cmd}' ${ARGN} (rc=${rc})\n${err}")
    math(EXPR fails "${fails}+1")
    set(fails ${fails} PARENT_SCOPE)
  endif()
endfunction()

set(E "${CMAKE_COMMAND}|-E")
check(PASS "${E}|echo|TEST PASSED")
check(PASS "${E}|echo|done")                                      # no PASS_REGEX required
check(FAIL "${E}|echo|done" "-DPASS_REGEX=TEST PASSED")           # required but missing
check(FAIL "${E}|echo|TEST FAILED: 1 error(s)")
check(FAIL "${E}|echo|FATAL: tb.sv:12: boom")                     # Icarus $fatal
check(FAIL "${E}|echo|ERROR: tb.sv:12: mismatch")                 # Icarus $error
check(FAIL "${E}|echo|%Error: tb.sv:12: mismatch")                # Verilator
check(PASS "${E}|echo|Errors: 0  TEST PASSED")                    # not a failure line
check(FAIL "${E}|false")                                          # non-zero exit
check(FAIL "${E}|echo|all good" "-DFAIL_REGEX=good")              # custom failure regex
if(NOT EXISTS "${WORK}/sim.log")
  message(SEND_ERROR "FAIL: log file not written")
  math(EXPR fails "${fails}+1")
endif()

if(fails GREATER 0)
  message(FATAL_ERROR "test_run_sim: ${fails} failure(s)")
endif()
file(REMOVE_RECURSE "${WORK}")
message(STATUS "test_run_sim: PASS")
