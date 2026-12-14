# test_ila_to_vcd.cmake - quick test (no toolchain): cmake/scripts/ila_to_vcd.cmake.
# Usage: cmake -DWORK=<scratch dir> -P tests/quick/test_ila_to_vcd.cmake      (exit 0 = pass)
# Text dump with a leading junk byte, 0x prefixes, 1-digit bytes, commas -> exact VCD (fields, trigger
# marker, changes only); a raw binary dump (512 samples, PRETRIG 257); and the failures:
# truncated dump, no header, PRETRIG outside the depth, SIGNALS too wide / malformed / reserved.
cmake_minimum_required(VERSION 3.25)
if(NOT WORK)
  message(FATAL_ERROR "usage: cmake -DWORK=<dir> -P test_ila_to_vcd.cmake")
endif()
set(script "${CMAKE_CURRENT_LIST_DIR}/../../cmake/scripts/ila_to_vcd.cmake")
file(REMOVE_RECURSE "${WORK}")
file(MAKE_DIRECTORY "${WORK}")
set(fails 0)

function(_check msg)
  if(NOT (${ARGN}))
    message(SEND_ERROR "FAIL: ${msg}")
    math(EXPR n "${fails} + 1")
    set(fails ${n} PARENT_SCOPE)
  endif()
endfunction()

# _run(<rc_var> <out_var> <dump> [extra -D args...])
function(_run rc_var out_var dump)
  execute_process(COMMAND "${CMAKE_COMMAND}" -DIN=${dump} -DOUT=${WORK}/out.vcd ${ARGN}
                          -P "${script}"
                  RESULT_VARIABLE rc OUTPUT_VARIABLE o ERROR_VARIABLE o)
  set(${rc_var} ${rc} PARENT_SCOPE)
  set(${out_var} "${o}" PARENT_SCOPE)
endfunction()

# 1) text form: WIDTH 12, DEPTH 4, PRETRIG 1; samples 0x105 0x106 0x106 0x907
file(WRITE "${WORK}/a.hex" "05 49 4c 41 31\n0c 02 01 00\n0x5,1 06 01 06 0x01 7 9\n")
_run(rc out "${WORK}/a.hex" "-DSIGNALS=low:8, hi:4")
_check("text dump converts (${out})" rc EQUAL 0)
_check("leading byte reported" out MATCHES "skipped 1 byte")
file(READ "${WORK}/out.vcd" vcd)
set(exp [=[$version ila_to_vcd.cmake $end
$timescale 1ns $end
$scope module ila $end
$var wire 1 ! trigger $end
$var wire 8 " low [7:0] $end
$var wire 4 # hi [3:0] $end
$upscope $end
$enddefinitions $end
#0
$dumpvars
0!
b00000101 "
b0001 #
$end
#10
1!
b00000110 "
#20
0!
#30
b00000111 "
b1001 #
#40
]=])
_check("exact VCD for the text dump" vcd STREQUAL exp)

# 2) raw form without NUL or LF bytes (CMake strings cannot hold NUL; file(WRITE) turns LF into
#    CRLF on Windows): WIDTH 7, DEPTH 512,
#    PRETRIG 257 (0x0101); sample i = (i % 100) + 11, one byte each.
string(ASCII 73 76 65 49 7 9 1 1 bin)
foreach(i RANGE 0 511)
  math(EXPR v "${i} % 100 + 11")
  string(ASCII ${v} c)
  string(APPEND bin "${c}")
endforeach()
file(WRITE "${WORK}/b.bin" "${bin}")
_run(rc out "${WORK}/b.bin" -DSAMPLE_NS=5)
_check("binary dump converts (${out})" rc EQUAL 0)
_check("binary header decoded" out MATCHES "width 7, depth 512, trigger at sample 257")
file(READ "${WORK}/out.vcd" vcd)
_check("trigger at 257*5 ns" vcd MATCHES "\n#1285\n1!\n")
_check("sample 257 value 68 (257 % 100 + 11)" vcd MATCHES "\n#1285\n1!\nb1000100 \"\n")
_check("end time 512*5 ns" vcd MATCHES "\n#2560\n$")
string(REGEX MATCHALL "\nb[01]+ \"" vals "${vcd}")
list(LENGTH vals nvals)
_check("one value per sample (got ${nvals})" nvals EQUAL 512)

# 3) failures
file(WRITE "${WORK}/short.hex" "49 4c 41 31 0c 02 01 00 05 01 06 01")
_run(rc out "${WORK}/short.hex")
_check("truncated dump fails" NOT rc EQUAL 0 AND out MATCHES "truncated: 2 of 4 samples")
file(WRITE "${WORK}/none.hex" "21 00 01")
_run(rc out "${WORK}/none.hex")
_check("missing header fails" NOT rc EQUAL 0 AND out MATCHES "no \"ILA1\" header")
file(WRITE "${WORK}/pre.hex" "49 4c 41 31 08 02 04 00 01 02 03 04")
_run(rc out "${WORK}/pre.hex")
_check("PRETRIG >= depth fails" NOT rc EQUAL 0 AND out MATCHES "outside depth 4")
_run(rc out "${WORK}/a.hex" "-DSIGNALS=a:8,b:8")
_check("SIGNALS too wide fails" NOT rc EQUAL 0 AND out MATCHES "cover 16 bits")
_run(rc out "${WORK}/a.hex" "-DSIGNALS=a-b:4")
_check("bad SIGNALS entry fails" NOT rc EQUAL 0 AND out MATCHES "bad SIGNALS entry")
_run(rc out "${WORK}/a.hex" "-DSIGNALS=trigger:1")
_check("reserved name fails" NOT rc EQUAL 0 AND out MATCHES "reserved")
_run(rc out "${WORK}/a.hex" -DSAMPLE_NS=0)
_check("SAMPLE_NS 0 fails" NOT rc EQUAL 0 AND out MATCHES "positive integer")

if(fails GREATER 0)
  message(FATAL_ERROR "test_ila_to_vcd: ${fails} check(s) failed")
endif()
message(STATUS "test_ila_to_vcd: all checks passed")
