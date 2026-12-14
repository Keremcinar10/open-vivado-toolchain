# test_xdc_translate.cmake - quick test (no toolchain) for cmake/scripts/xdc_translate.cmake.
# Usage: cmake -DWORK=<scratch dir> -P tests/quick/test_xdc_translate.cmake      (exit 0 = pass)
# Runs the translator in script mode on an input with every supported form (-dict, -name, -add,
# 50% -waveform, ';' and '\' lines, {...} over lines, "quoted" values, PULLUP true, clock groups,
# CFGBVS) and every rejected kind; checks the exact output XDC, the IGNORED/NOTE log lines, an
# unterminated {, that FPGA_XDC_STRICT fails only on IGNORED, that an empty log file is still
# written, and that unchanged outputs are not rewritten.
cmake_minimum_required(VERSION 3.25)
set(fails 0)
if(NOT WORK)
  set(WORK "${CMAKE_CURRENT_BINARY_DIR}/test_xdc_translate_work")
endif()
file(REMOVE_RECURSE "${WORK}")
file(MAKE_DIRECTORY "${WORK}")
set(tool "${CMAKE_CURRENT_LIST_DIR}/../../cmake/scripts/xdc_translate.cmake")

# _check(<message> <condition tokens...>). A function, not a macro: macros re-parse backslashes.
function(_check msg)
  if(NOT (${ARGN}))
    message(SEND_ERROR "FAIL: ${msg}")
    math(EXPR f "${fails}+1")
    set(fails ${f} PARENT_SCOPE)
  endif()
endfunction()

# Runs the translator; sets rc, err (stderr), xdc (output without comment lines) and log.
function(_run in)
  execute_process(COMMAND "${CMAKE_COMMAND}" "-DIN=${in}" "-DOUT=${WORK}/out.xdc"
                          "-DLOG=${WORK}/out.log" ${ARGN} -P "${tool}"
                  WORKING_DIRECTORY "${WORK}" RESULT_VARIABLE r ERROR_VARIABLE e OUTPUT_QUIET)
  set(x "")
  set(l "")
  if(EXISTS "${WORK}/out.xdc")
    file(READ "${WORK}/out.xdc" x)
    string(REGEX REPLACE "#[^\n]*\n" "" x "${x}")
  endif()
  if(EXISTS "${WORK}/out.log")
    file(READ "${WORK}/out.log" l)
  endif()
  set(rc "${r}" PARENT_SCOPE)
  set(err "${e}" PARENT_SCOPE)
  set(xdc "${x}" PARENT_SCOPE)
  set(log "${l}" PARENT_SCOPE)
endfunction()

file(WRITE "${WORK}/all.xdc" [=[
## Clock signal
set_property -dict { PACKAGE_PIN W5   IOSTANDARD LVCMOS33 } [get_ports clk]
create_clock -add -name sys_clk_pin -period 10.00 -waveform {0 5} [get_ports clk]
set_property PACKAGE_PIN A14 [get_ports clk_b]; set_property IOSTANDARD LVCMOS33 [get_ports clk_b] ;# two
create_clock -period 8 [get_ports clk_b]
set_property -dict { PACKAGE_PIN U16 IOSTANDARD LVCMOS33 \
                     DRIVE 8 slew FAST IOB TRUE } [get_ports {led[0]}]
set_property PULLUP true [get_ports {sw[0]}]
  # indented comment ; with [ unbalanced
set_clock_groups -asynchronous -group [get_clocks sys_clk_pin] -group [get_clocks clk_b]
set_false_path -from [get_clocks clk] -to [get_clocks clk_b]
set_false_path -from [get_ports btnC]
set_input_delay -clock [get_clocks clk] 2.0 [get_ports {sw[0]}]
create_clock -period 10 -waveform {0 3} [get_ports clk_c]
set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
set_property BITSTREAM.CONFIG.SPI_BUSWIDTH 4 [current_design]
set_clock_groups -asynchronous -group [get_clocks nope]
set_property LOC SLICE_X0Y0 [get_cells foo]
foo bar
set_property -dict {PACKAGE_PIN U17
  IOSTANDARD "LVCMOS33"} [get_ports {btnD}]
set_property PACKAGE_PIN "V17" [get_ports {sw[1]}]
# comment with an open { brace
]=])

# 1) Everything translated, in order, one property per line.
_run("${WORK}/all.xdc")
_check("non-strict run failed (rc=${rc}): ${err}" rc EQUAL 0)
set(want [=[
set_property PACKAGE_PIN W5 [get_ports clk]
set_property IOSTANDARD LVCMOS33 [get_ports clk]
create_clock -period 10.00 [get_ports clk]
set_property PACKAGE_PIN A14 [get_ports clk_b]
set_property IOSTANDARD LVCMOS33 [get_ports clk_b]
create_clock -period 8 [get_ports clk_b]
set_property PACKAGE_PIN U16 [get_ports {led[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[0]}]
set_property DRIVE 8 [get_ports {led[0]}]
set_property SLEW FAST [get_ports {led[0]}]
set_property PULLTYPE PULLUP [get_ports {sw[0]}]
set_property PACKAGE_PIN U17 [get_ports {btnD}]
set_property IOSTANDARD LVCMOS33 [get_ports {btnD}]
set_property PACKAGE_PIN V17 [get_ports {sw[1]}]
]=])
_check("translated XDC differs:\n${xdc}\n--- want:\n${want}" xdc STREQUAL want)

# 2) Log: kind, file:line (continuations count from their first line) and reason, per command.
set(expect
  "IGNORED all.xdc:6: .*port property IOB is not applied.*the other properties of this line are kept"
  "NOTE all.xdc:10: set_clock_groups .*already the default"
  "NOTE all.xdc:11: set_false_path -from \\[get_clocks clk\\] .*already the default"
  "IGNORED all.xdc:12: set_false_path -from \\[get_ports btnC\\] -- timing exception"
  "IGNORED all.xdc:13: set_input_delay .*timing constraint not applied"
  "IGNORED all.xdc:14: create_clock .*-waveform {0 3} is not supported"
  "NOTE all.xdc:15: set_property CFGBVS .*Vivado DRC setting only"
  "NOTE all.xdc:16: set_property CONFIG_VOLTAGE .*Vivado DRC setting only"
  "IGNORED all.xdc:17: .*device configuration property BITSTREAM.CONFIG.SPI_BUSWIDTH"
  "IGNORED all.xdc:18: .*unknown clock\\(s\\) in -group: nope"
  "IGNORED all.xdc:19: .*only properties on \\[get_ports <name>\\] are applied"
  "IGNORED all.xdc:20: foo bar -- unknown or unsupported XDC command")
string(REGEX MATCHALL "\n" nl "${log}")
list(LENGTH nl nlines)
list(LENGTH expect nexp)
_check("log has ${nlines} line(s), want ${nexp}:\n${log}" nlines EQUAL nexp)
foreach(re IN LISTS expect)
  _check("log line missing: ${re}\n${log}" log MATCHES "(^|\n)${re}[^\n]*\n")
endforeach()
_check("no warning with the count: ${err}" err MATCHES "8 XDC command\\(s\\) are NOT applied")

# 2b) A file that ends inside {...} is reported, not dropped silently.
file(WRITE "${WORK}/open.xdc" "set_property -dict { PACKAGE_PIN W5\n")
_run("${WORK}/open.xdc")
_check("unterminated brace not reported: ${log}" log MATCHES "^IGNORED open.xdc:1: .*unterminated")
_run("${WORK}/all.xdc")

# 3) Unchanged outputs are not rewritten (no needless re-place in the build).
file(TIMESTAMP "${WORK}/out.xdc" before UTC)
execute_process(COMMAND "${CMAKE_COMMAND}" -E sleep 1.1)
_run("${WORK}/all.xdc")
file(TIMESTAMP "${WORK}/out.xdc" after UTC)
_check("out.xdc was rewritten although nothing changed" before STREQUAL after)

# 4) STRICT fails on IGNORED and names the option; nothing to ignore -> STRICT passes and the
#    (empty) log is still written; notes alone never fail.
_run("${WORK}/all.xdc" -DSTRICT=ON)
_check("STRICT run should fail" NOT rc EQUAL 0)
_check("STRICT error does not name the option: ${err}" err MATCHES "FPGA_XDC_STRICT is ON")
file(WRITE "${WORK}/clean.xdc" "set_property -dict { PACKAGE_PIN W5 IOSTANDARD LVCMOS33 } [get_ports clk]\ncreate_clock -period 10 [get_ports clk]\n")
file(REMOVE "${WORK}/out.log")
_run("${WORK}/clean.xdc" -DSTRICT=ON)
_check("STRICT run on a clean file failed: ${err}" rc EQUAL 0)
_check("empty log file not written (the report step depends on it)" EXISTS "${WORK}/out.log")
_check("clean file gave log lines: ${log}" "x${log}" STREQUAL "x")
file(WRITE "${WORK}/notes.xdc" "set_property CFGBVS VCCO [current_design]\n")
_run("${WORK}/notes.xdc" -DSTRICT=ON)
_check("STRICT run with notes only failed: ${err}" rc EQUAL 0)

# 5) Several inputs are merged in order (include API; also covers using it as a module).
include("${tool}")
set(CMAKE_SOURCE_DIR "${WORK}")   # log paths relative to WORK, as in script mode above
fpga_xdc_translate(OUTPUT "${WORK}/m.xdc" LOG "${WORK}/m.log"
                   INPUTS "${WORK}/clean.xdc" "${WORK}/notes.xdc" IGNORED_VAR n_ign NOTES_VAR n_note)
file(READ "${WORK}/m.xdc" xdc)
string(REGEX REPLACE "#[^\n]*\n" "" xdc "${xdc}")
file(READ "${WORK}/m.log" log)
_check("merge: counts ${n_ign}/${n_note}, want 0/1" n_ign EQUAL 0 AND n_note EQUAL 1)
_check("merge lost the first file: ${xdc}" xdc MATCHES "^set_property PACKAGE_PIN W5")
_check("merge lost the second file: ${log}" log MATCHES "^NOTE notes.xdc:1:")

if(fails GREATER 0)
  message(FATAL_ERROR "test_xdc_translate: ${fails} failure(s)")
endif()
message(STATUS "test_xdc_translate: all checks passed")
