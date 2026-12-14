# test_report_bit.cmake - quick test (no toolchain): report.cmake against a fixture nextpnr report
# (percentages, IO pad counting, timing PASS/FAIL, Markdown output) and check_bitstream.cmake
# against generated fake .bit files (valid, too small, missing sync word).
# Usage: cmake -DWORK=<scratch dir> -P tests/quick/test_report_bit.cmake   (exit 0 = pass)
cmake_minimum_required(VERSION 3.25)
if(NOT WORK)
  message(FATAL_ERROR "pass -DWORK=<scratch dir>")
endif()
file(REMOVE_RECURSE "${WORK}")
file(MAKE_DIRECTORY "${WORK}")
set(root "${CMAKE_CURRENT_LIST_DIR}/../..")
set(fails 0)
macro(expect_match what text re)
  if(NOT "${text}" MATCHES "${re}")
    message(SEND_ERROR "FAIL ${what}: '${re}' not found in:\n${text}")
    math(EXPR fails "${fails}+1")
  endif()
endmacro()

# --- report.cmake
file(WRITE "${WORK}/stat.txt" "   27   FDRE\n    7   CARRY4\n")
# Constraint log as xdc_translate.cmake writes it; the path holds a space (out-of-tree XDC).
file(WRITE "${WORK}/c.log" "IGNORED C:/my xdc/c.xdc:3: set_input_delay 2 [get_ports a] -- timing constraint not applied\nNOTE c.xdc:5: set_property CFGBVS VCCO [current_design] -- Vivado DRC setting only\n")
execute_process(COMMAND "${CMAKE_COMMAND}" -DREPORT=${root}/tests/fixtures/report_two_clocks.json
    -DSTAT=${WORK}/stat.txt -DOUT=${WORK}/r.md -DNAME=fx -DPART=xc7a35tcpg236-1
    -DCONSTRAINTS_LOG=${WORK}/c.log
    -P "${root}/cmake/scripts/report.cmake"
  RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE out)
expect_match("report rc" "${rc}" "^0$")
# Regex note: inside if(MATCHES) write [(] [)] [+] [.] [|] - backslash escapes get lost.
expect_match("LUT 10.0%" "${out}" "LUT +2080 +/ 20800 +10[.]0%")
expect_match("IO pads counted once" "${out}" "IO [(]in[+]out buffers[)] +3 +/ 106 ")
if(out MATCHES "DSP48")  # resources absent from the report are skipped
  message(SEND_ERROR "FAIL absent resource DSP48 should be skipped")
  math(EXPR fails "${fails}+1")
endif()
expect_match("clk PASS" "${out}" "clock clk: 372[.]57 MHz [(]target 100 MHz[)] PASS")
expect_match("clk_fast FAIL" "${out}" "clock clk_fast: 180[.]25 MHz [(]target 250 MHz[)] FAIL")
expect_match("unconstrained clock n/a" "${out}" "clock clk_free: 55[.]5 MHz [(]target n/a MHz[)] n/a")
expect_match("timing warning" "${out}" "NOT met")
file(READ "${WORK}/r.md" md)
expect_match("md table" "${md}" "[|] LUT [|] 2080 [|] 20800 [|] 10[.]0 [|]")
expect_match("md yosys cells" "${md}" "27   FDRE")
expect_match("md constraints ignored" "${md}" "1 command[(]s[)] NOT applied[^\n]*\n\n- `C:/my xdc/c[.]xdc:3` `set_input_delay")
expect_match("md constraints note" "${md}" "- `c[.]xdc:5` `set_property CFGBVS VCCO [[]current_design[]]`: Vivado DRC")
expect_match("constraints console" "${out}" "constraints: 1 XDC command[(]s[)] not applied, 1 note[(]s[)]")
# Slack, critical paths (exponent delay = 0 ps, pipes escaped, source file name only), hold note.
expect_match("slack PASS" "${md}" "[|] clk [|] 10[.]000 [|] 2[.]684 [|] 7[.]316 [|]")
expect_match("slack FAIL" "${md}" "[|] clk_fast [|] 4[.]000 [|] 5[.]547 [|] -1[.]547 [|]")
if(md MATCHES "[|] clk_free [|][^\n]*[|] [0-9-]+[.][0-9]+ [|]\n")
  message(SEND_ERROR "FAIL unconstrained clock must not get a slack row")
  math(EXPR fails "${fails}+1")
endif()
expect_match("hold note" "${md}" "Hold timing: not analysed")
expect_match("path split" "${md}" "Total 2[.]677 ns = logic 2[.]375 ns [+] routing 0[.]302 ns [(]11% routing[)], 5 segments")
expect_match("cross-clock path" "${md}" "### posedge clk -> posedge clk_fast")
expect_match("segment source" "${md}" "[|] routing [|] 0[.]302 [|] `lut_7[.]A3` [|] cnt.0. [|] blinky[.]sv:14")
expect_match("exp delay" "${md}" "[|] routing [|] 0[.]000 [|] `cnt_reg.1.[.]D` [|] n_42 [|]")
string(FIND "${md}" "| x\\|y |" pos)   # not via the macro: macro args lose backslashes
if(pos EQUAL -1)
  message(SEND_ERROR "FAIL pipe in net name must be escaped as \\|")
  math(EXPR fails "${fails}+1")
endif()
expect_match("console path" "${out}" "path posedge clk -> posedge clk_fast: 2[.]500 ns")
execute_process(COMMAND "${CMAKE_COMMAND}" -DREPORT=${WORK}/missing.json
  -P "${root}/cmake/scripts/report.cmake" RESULT_VARIABLE rc OUTPUT_QUIET ERROR_QUIET)
if(rc EQUAL 0)
  message(SEND_ERROR "FAIL report with missing JSON should fail")
  math(EXPR fails "${fails}+1")
endif()

# --- check_bitstream.cmake (sync word AA 99 55 66 written as raw bytes)
string(ASCII 170 153 85 102 sync)
string(REPEAT "x" 2000 pad)
file(WRITE "${WORK}/good.bit" "header${sync}${pad}")
file(WRITE "${WORK}/nosync.bit" "header${pad}")
file(WRITE "${WORK}/small.bit" "h${sync}")
foreach(case "good.bit;0" "nosync.bit;1" "small.bit;1" "absent.bit;1")
  list(GET case 0 f)
  list(GET case 1 want_fail)
  execute_process(COMMAND "${CMAKE_COMMAND}" -DBIT=${WORK}/${f} -DMIN_SIZE=1000
    -P "${root}/cmake/scripts/check_bitstream.cmake" RESULT_VARIABLE rc OUTPUT_QUIET ERROR_QUIET)
  if((want_fail AND rc EQUAL 0) OR (NOT want_fail AND NOT rc EQUAL 0))
    message(SEND_ERROR "FAIL check_bitstream ${f}: rc=${rc}")
    math(EXPR fails "${fails}+1")
  endif()
endforeach()

if(fails GREATER 0)
  message(FATAL_ERROR "test_report_bit: ${fails} failure(s)")
endif()
file(REMOVE_RECURSE "${WORK}")
message(STATUS "test_report_bit: PASS")
