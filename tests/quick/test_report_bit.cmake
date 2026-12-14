# test_report_bit.cmake - quick test (no toolchain): report.cmake against a fixture nextpnr report
# (percentages, IO pad counting, timing PASS/FAIL, Markdown output, CDC section from a fixture
# cdc_check.tcl file: related-clock slack, crossings, list-unsafe names) and check_bitstream.cmake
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

# --- CDC section (cdc_check.tcl output). nextpnr names the clocks "clk"/"clk_fast"; the CDC
# file knows them as sysclk / fast (via their net names). The fixture path clk -> clk_fast is
# 2.500 ns: requirement 2.000 -> slack -0.500 FAIL, 4.000 -> 1.500 PASS. Names with [ ] ; |.
string(ASCII 9 T)
set(cdc_common "CLOCK${T}sysclk${T}clk sysclk${T}PORT:clk${T}10.0000${T}5
CLOCK${T}fast${T}c1 clk_fast${T}PLL:pll:CLKOUT1${T}4.0000${T}3
CLOCK${T}ext${T}ext${T}PORT:ext${T}8.0000${T}2
CROSS${T}RELATED${T}sysclk${T}fast${T}1 FF(s)${T}1 FF(s)${T}
CROSS${T}SYNC${T}sysclk${T}ext${T}s[0] (a.sv:3)${T}cnt[1] (a.sv:2)${T}
CROSS${T}UNSYNC${T}sysclk${T}ext${T}b;x|y (a.sv:4)${T}cnt[2] (a.sv:2)${T}single flop
CROSS${T}PLLIO${T}sysclk${T}fast${T}1 FF(s)${T}1 FF(s)${T}
MULTI${T}sysclk${T}ext${T}2
NOTE${T}a note
")
foreach(case "2.0000;FAIL;-0[.]500;2[.]000" "4.0000;PASS;1[.]500;4[.]000")
  list(GET case 0 req)
  list(GET case 1 want)
  list(GET case 2 slack)
  list(GET case 3 req_s)
  file(WRITE "${WORK}/cdc.txt" "${cdc_common}REQ${T}sysclk${T}fast${T}pos${T}pos${T}${req}\n")
  execute_process(COMMAND "${CMAKE_COMMAND}" -DREPORT=${root}/tests/fixtures/report_two_clocks.json
      -DOUT=${WORK}/cdc.md -DCDC=${WORK}/cdc.txt -P "${root}/cmake/scripts/report.cmake"
    RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE out)
  file(READ "${WORK}/cdc.md" md)
  expect_match("cdc rc" "${rc}" "^0$")
  expect_match("cdc related ${want}" "${md}"
    "[|] posedge clk [|] posedge clk_fast [|] ${req_s} [|] 2[.]500 [|] ${slack} [|] ${want} [|]")
  expect_match("cdc console ${want}" "${out}" "cross posedge clk -> posedge clk_fast: requirement")
  expect_match("cdc clock table" "${md}" "[|] fast [|] PLL:pll:CLKOUT1 [|] 4[.]0000 [|] 3 [|]")
  expect_match("cdc counts" "${md}" "1 synchronized, 2 need attention")
  expect_match("cdc brackets kept" "${md}" "[|] SYNC [|] sysclk [|] ext [|] `s[[]0[]] [(]a[.]sv:3[)]`")
  expect_match("cdc multi" "${md}" "sysclk -> ext: 2 separate 1-bit synchronizers")
  expect_match("cdc note" "${md}" "- a note")
  expect_match("cdc warning" "${out}" "2 clock-domain crossing[(]s[)] need attention")
  if(want STREQUAL "FAIL")
    expect_match("cdc fail -> timing warning" "${out}" "NOT met")
  endif()
endforeach()
string(FIND "${md}" "`b;x\\|y (a.sv:4)`" pos)   # ';' survives, '|' escaped
if(pos EQUAL -1)
  message(SEND_ERROR "FAIL CDC names with ';' and '|' must survive (pipe escaped):\n${md}")
  math(EXPR fails "${fails}+1")
endif()
# Async pair without a REQ: listed as not timed, no slack.
file(WRITE "${WORK}/cdc.txt" "CLOCK${T}sysclk${T}clk${T}PORT:clk${T}10.0000${T}5
CLOCK${T}ext${T}clk_fast${T}PORT:ext${T}8.0000${T}2
CROSS${T}UNSYNC${T}sysclk${T}ext${T}r (a.sv:4)${T}cnt[2] (a.sv:2)${T}single flop
")
execute_process(COMMAND "${CMAKE_COMMAND}" -DREPORT=${root}/tests/fixtures/report_two_clocks.json
    -DOUT=${WORK}/cdc.md -DCDC=${WORK}/cdc.txt -P "${root}/cmake/scripts/report.cmake"
  RESULT_VARIABLE rc OUTPUT_QUIET ERROR_QUIET)
file(READ "${WORK}/cdc.md" md)
expect_match("cdc async not timed" "${md}" "[|] posedge clk [|] posedge clk_fast [|] - [|] 2[.]500 [|] - [|] asynchronous")
# A nextpnr clock net with brackets (bus bit) must still match its CDC clock.
file(READ "${root}/tests/fixtures/report_two_clocks.json" fx)
string(REPLACE "posedge clk_fast" "posedge clks[1]" fx "${fx}")
file(WRITE "${WORK}/bus.json" "${fx}")
file(WRITE "${WORK}/cdc.txt" "CLOCK${T}sysclk${T}clk${T}PLL:p:CLKOUT0${T}10.0000${T}5
CLOCK${T}fast${T}clks[1]${T}PLL:p:CLKOUT1${T}4.0000${T}3
REQ${T}sysclk${T}fast${T}pos${T}pos${T}4.0000
")
execute_process(COMMAND "${CMAKE_COMMAND}" -DREPORT=${WORK}/bus.json
    -DOUT=${WORK}/cdc.md -DCDC=${WORK}/cdc.txt -P "${root}/cmake/scripts/report.cmake"
  RESULT_VARIABLE rc OUTPUT_QUIET ERROR_QUIET)
file(READ "${WORK}/cdc.md" md)
expect_match("cdc bus-bit clock name" "${md}" "[|] posedge clks[[]1[]] [|] 4[.]000 [|] 2[.]500 [|] 1[.]500 [|] PASS [|]")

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
