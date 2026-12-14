# test_xdc.cmake - quick test (no toolchain): lint every Basys 3 XDC in examples/ and tests/.
# Usage: cmake -DWORK=<scratch dir> -P tests/quick/test_xdc.cmake      (exit 0 = pass)
# Each file goes through cmake/scripts/xdc_translate.cmake first: any command nextpnr-xilinx
# would not apply is a problem (notes are fine). On the translated text: no pin or port assigned
# twice; every pinned port has an IOSTANDARD and vice versa; ports with Digilent master-XDC names
# (clk, sw[i], led[i], seg[i], dp, an[i], btnC/U/L/R/D, RsRx/RsTx) sit on the master-XDC pin. Also
# self-tests the checker on a bad file.
cmake_minimum_required(VERSION 3.25)
include("${CMAKE_CURRENT_LIST_DIR}/../../cmake/scripts/xdc_translate.cmake")
set(fails 0)

# Basys 3 rev B pinout, from Digilent's Basys-3-Master.xdc (github.com/Digilent/digilent-xdc).
set(_basys3_pins
  clk=W5
  sw[0]=V17 sw[1]=V16 sw[2]=W16 sw[3]=W17 sw[4]=W15 sw[5]=V15 sw[6]=W14 sw[7]=W13
  sw[8]=V2 sw[9]=T3 sw[10]=T2 sw[11]=R3 sw[12]=W2 sw[13]=U1 sw[14]=T1 sw[15]=R2
  led[0]=U16 led[1]=E19 led[2]=U19 led[3]=V19 led[4]=W18 led[5]=U15 led[6]=U14 led[7]=V14
  led[8]=V13 led[9]=V3 led[10]=W3 led[11]=U3 led[12]=P3 led[13]=N3 led[14]=P1 led[15]=L1
  seg[0]=W7 seg[1]=W6 seg[2]=U8 seg[3]=V8 seg[4]=U5 seg[5]=V5 seg[6]=U7 dp=V7
  an[0]=U2 an[1]=U4 an[2]=V4 an[3]=W4
  btnC=U18 btnU=T18 btnL=W19 btnR=T17 btnD=U17
  RsRx=B18 RsTx=A18)
foreach(_entry IN LISTS _basys3_pins)
  string(REGEX MATCH "^(.+)=(.+)$" _m "${_entry}")
  string(MAKE_C_IDENTIFIER "${CMAKE_MATCH_1}" _id)
  set(_master_${_id} "${CMAKE_MATCH_2}")
endforeach()

# _xdc_lint(<file> <out_count>): prints one message per problem, returns the problem count.
function(_xdc_lint file out)
  set(errs 0)
  set(pinned "")
  set(stdports "")
  set(pins "")
  set(port_re "{?([A-Za-z_][A-Za-z0-9_]*(\\[[0-9]+\\])?)}?")
  # Translate first; every command nextpnr-xilinx would not apply counts as a problem.
  fpga_xdc_translate(OUTPUT "${WORK}/lint.xdc" LOG "${WORK}/lint.log" INPUTS "${file}"
                     CONTEXT "test_xdc" IGNORED_VAR n_ign)
  if(n_ign GREATER 0)
    message(STATUS "  ${file}: ${n_ign} command(s) not applied by nextpnr-xilinx (see warning)")
    math(EXPR errs "${errs}+${n_ign}")
  endif()
  # Split into lines without CMake list pitfalls: ';' and '[' / ']' are masked with control
  # characters while the text is a list, and restored line by line.
  string(ASCII 1 lb)
  string(ASCII 2 rb)
  string(ASCII 3 sc)
  file(READ "${WORK}/lint.xdc" text)
  string(REPLACE "[" "${lb}" text "${text}")
  string(REPLACE "]" "${rb}" text "${text}")
  string(REPLACE ";" "${sc}" text "${text}")
  string(REPLACE "\r" "" text "${text}")
  string(REPLACE "\n" ";" lines "${text}")
  foreach(line IN LISTS lines)
    string(REPLACE "${lb}" "[" line "${line}")
    string(REPLACE "${rb}" "]" line "${line}")
    string(REPLACE "${sc}" ";" line "${line}")
    string(STRIP "${line}" line)
    if(line STREQUAL "" OR line MATCHES "^#")
      continue()
    endif()
    if(line MATCHES "^set_property[ \t]+(DRIVE|SLEW|PULLTYPE)[ \t]")
      # applied as-is, nothing to cross-check
    elseif(line MATCHES "^set_property[ \t]+(PACKAGE_PIN|IOSTANDARD)[ \t]+([A-Za-z0-9_]+)[ \t]+\\[get_ports[ \t]+${port_re}\\]$")
      set(prop "${CMAKE_MATCH_1}")
      set(value "${CMAKE_MATCH_2}")
      set(port "${CMAKE_MATCH_3}")
      string(MAKE_C_IDENTIFIER "${port}" id)
      if(prop STREQUAL "PACKAGE_PIN")
        if(port IN_LIST pinned)
          message(STATUS "  ${file}: port '${port}' pinned twice")
          math(EXPR errs "${errs}+1")
        endif()
        if(value IN_LIST pins)
          message(STATUS "  ${file}: pin ${value} used twice (again for '${port}')")
          math(EXPR errs "${errs}+1")
        endif()
        list(APPEND pinned "${port}")
        list(APPEND pins "${value}")
        if(DEFINED _master_${id} AND NOT value STREQUAL _master_${id})
          message(STATUS "  ${file}: '${port}' on ${value}, master XDC says ${_master_${id}}")
          math(EXPR errs "${errs}+1")
        endif()
      else()
        list(APPEND stdports "${port}")
      endif()
    elseif(line MATCHES "^create_clock[ \t]")
    else()
      message(STATUS "  ${file}: unsupported command: ${line}")
      math(EXPR errs "${errs}+1")
    endif()
  endforeach()
  foreach(port IN LISTS pinned)
    if(NOT port IN_LIST stdports)
      message(STATUS "  ${file}: '${port}' has no IOSTANDARD")
      math(EXPR errs "${errs}+1")
    endif()
  endforeach()
  foreach(port IN LISTS stdports)
    if(NOT port IN_LIST pinned)
      message(STATUS "  ${file}: '${port}' has an IOSTANDARD but no PACKAGE_PIN")
      math(EXPR errs "${errs}+1")
    endif()
  endforeach()
  set(${out} ${errs} PARENT_SCOPE)
endfunction()

# Self-test: a file with one problem of each kind must report exactly 6 problems. It is not
# named *.xdc so that the glob below never picks it up, wherever WORK is.
if(NOT WORK)
  set(WORK "${CMAKE_CURRENT_BINARY_DIR}/test_xdc_work")
endif()
file(MAKE_DIRECTORY "${WORK}")
file(WRITE "${WORK}/bad_xdc.txt" [=[
set_property PACKAGE_PIN W5 [get_ports clk]
set_property IOSTANDARD LVCMOS33 [get_ports clk]
create_clock -add -name sys_clk_pin -period 10.00 [get_ports clk]
# A comment; with a semicolon and an unbalanced [ bracket
set_property -dict { PACKAGE_PIN V16 IOSTANDARD LVCMOS33 } [get_ports {sw[0]}]
set_property PACKAGE_PIN V16 [get_ports {sw[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[0]}]
set_property CFGBVS VCCO [current_design]
set_input_delay -clock [get_clocks sys_clk_pin] 2.0 [get_ports {sw[0]}]
set_property BITSTREAM.GENERAL.COMPRESS TRUE [current_design]
]=])
_xdc_lint("${WORK}/bad_xdc.txt" bad_errs)
# master pin (sw[0]), duplicate pin, sw[1] no IOSTANDARD, led[0] no pin, set_input_delay and
# BITSTREAM.* not applied. -name, the -dict form and CFGBVS (a note) are fine.
if(NOT bad_errs EQUAL 6)
  message(SEND_ERROR "FAIL self-test: bad_xdc.txt gave ${bad_errs} problem(s), want 6")
  math(EXPR fails "${fails}+1")
endif()

# The real constraint files.
get_filename_component(_root "${CMAKE_CURRENT_LIST_DIR}/../.." ABSOLUTE)
file(GLOB_RECURSE _xdcs "${_root}/examples/*.xdc" "${_root}/tests/*.xdc")
if(NOT _xdcs)
  message(SEND_ERROR "FAIL: no .xdc files found under examples/ or tests/")
  math(EXPR fails "${fails}+1")
endif()
foreach(_f IN LISTS _xdcs)
  _xdc_lint("${_f}" _errs)
  if(_errs GREATER 0)
    message(SEND_ERROR "FAIL ${_f}: ${_errs} problem(s)")
    math(EXPR fails "${fails}+1")
  else()
    message(STATUS "ok ${_f}")
  endif()
endforeach()

if(fails GREATER 0)
  message(FATAL_ERROR "test_xdc: ${fails} failure(s)")
endif()
message(STATUS "test_xdc: all checks passed")
