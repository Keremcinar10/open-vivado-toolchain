# run_sim.cmake - run one simulation, stream its output, decide PASS/FAIL, optionally open the wave.
# Usage: cmake -DCMD="<exe>|<arg>|..." -DLOG=<file> [-DNAME=<n>] [-DWORKDIR=<dir>] [-DTIMEOUT=<s>]
#              [-DPASS_REGEX=<re>] [-DFAIL_REGEX=<re>] [-DWAVE=<file>]
#              [-DOPEN_WAVE=VSCODE|SURFER|GTKWAVE|NONE -DVIEWER=<exe>] -P run_sim.cmake
# CMD uses '|' as separator (a ';' list would be split by add_custom_command).
# FAIL if: exit code != 0, timeout, output matches FAIL_REGEX (default: Icarus/Verilator
#   "FATAL:"/"ERROR:"/"%Error"/"%Fatal" lines or "TEST FAILED"), or PASS_REGEX given and not matched.
# The waveform is kept on failure (and still opened when OPEN_WAVE is set) for debugging.
cmake_minimum_required(VERSION 3.25)
foreach(v CMD LOG)
  if(NOT ${v})
    message(FATAL_ERROR "run_sim.cmake: -D${v}=... is required")
  endif()
endforeach()
string(REPLACE "|" ";" cmd "${CMD}")
if(NOT NAME)
  set(NAME simulation)
endif()
if(NOT TIMEOUT)
  set(TIMEOUT 300)
endif()
if(NOT DEFINED FAIL_REGEX OR FAIL_REGEX STREQUAL "")
  set(FAIL_REGEX "(^|\n)[ \t]*(FATAL|ERROR|%Error|%Fatal)[: ]|TEST FAILED")
endif()
if(NOT WORKDIR)
  get_filename_component(WORKDIR "${LOG}" DIRECTORY)
endif()
file(MAKE_DIRECTORY "${WORKDIR}")

execute_process(COMMAND ${cmd} WORKING_DIRECTORY "${WORKDIR}" TIMEOUT ${TIMEOUT}
  RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE out
  ECHO_OUTPUT_VARIABLE ECHO_ERROR_VARIABLE)
file(WRITE "${LOG}" "${out}")

set(why "")
if(NOT rc STREQUAL "0")
  set(why "simulator exited with '${rc}'")
elseif(out MATCHES "${FAIL_REGEX}")
  string(STRIP "${CMAKE_MATCH_0}" m)
  set(why "output matched failure pattern '${m}'")
elseif(PASS_REGEX AND NOT out MATCHES "${PASS_REGEX}")
  set(why "output does not contain '${PASS_REGEX}'")
endif()

if(OPEN_WAVE AND NOT OPEN_WAVE STREQUAL "NONE" AND WAVE)
  include("${CMAKE_CURRENT_LIST_DIR}/open_wave.cmake")
endif()

if(why)
  message(FATAL_ERROR "[sim] ${NAME}: FAIL - ${why} (log: ${LOG})")
endif()
if(WAVE AND EXISTS "${WAVE}")
  message(STATUS "[sim] ${NAME}: PASS (wave: ${WAVE})")
else()
  message(STATUS "[sim] ${NAME}: PASS")
endif()
