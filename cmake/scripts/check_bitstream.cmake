# check_bitstream.cmake - sanity-check a Xilinx 7-series .bit file.
# Usage: cmake -DBIT=<file.bit> [-DMIN_SIZE=<bytes>] -P check_bitstream.cmake
# Fails unless the file exists, is at least MIN_SIZE bytes (default 100000) and contains the
# configuration sync word AA995566 within its first 4 KiB (after the .bit header).
cmake_minimum_required(VERSION 3.25)
if(NOT BIT OR NOT EXISTS "${BIT}")
  message(FATAL_ERROR "[bit] Bitstream not found: '${BIT}'")
endif()
if(NOT MIN_SIZE)
  set(MIN_SIZE 100000)
endif()
file(SIZE "${BIT}" size)
if(size LESS MIN_SIZE)
  message(FATAL_ERROR "[bit] ${BIT} is only ${size} bytes (expected >= ${MIN_SIZE}).")
endif()
file(READ "${BIT}" head LIMIT 4096 HEX)
string(FIND "${head}" "aa995566" pos)
if(pos LESS 0)
  message(FATAL_ERROR "[bit] ${BIT} has no Xilinx sync word (AA995566) - not a valid bitstream.")
endif()
math(EXPR kib "${size} / 1024")
message(STATUS "[bit] OK: ${BIT} (${kib} KiB)")
