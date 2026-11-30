# Syntax check for one file. Usage: cmake -DFILE=<path> -P check_edit.cmake
#  *.cmake / CMakeLists.txt : parsed by CMake, never executed (leading return()).
#  *.json                   : parsed with string(JSON).
#  *.sv / *.v               : iverilog -t null (only if the managed iverilog exists).
# Fails with message(FATAL_ERROR) -> non-zero exit; prints nothing on success.
cmake_minimum_required(VERSION 3.25)
get_filename_component(name "${FILE}" NAME)
get_filename_component(ext "${FILE}" LAST_EXT)
string(TOLOWER "${ext}" ext)
set(tmp "${CMAKE_CURRENT_LIST_DIR}/.check_tmp")

if(ext STREQUAL ".cmake" OR name STREQUAL "CMakeLists.txt" OR name MATCHES "\\.cmake\\.in$")
  file(READ "${FILE}" c)
  file(MAKE_DIRECTORY "${tmp}")
  file(WRITE "${tmp}/parse.cmake" "return()\n${c}\n")
  include("${tmp}/parse.cmake")
  file(REMOVE_RECURSE "${tmp}")
elseif(ext STREQUAL ".json")
  file(READ "${FILE}" c)
  string(JSON t ERROR_VARIABLE err TYPE "${c}")
  if(err)
    message(FATAL_ERROR "invalid JSON: ${err}")
  endif()
elseif(ext STREQUAL ".sv" OR ext STREQUAL ".v")
  get_filename_component(root "${CMAKE_CURRENT_LIST_DIR}/../.." ABSOLUTE)
  find_program(IVL iverilog NO_DEFAULT_PATH PATHS "${root}/.toolchain/oss-cad-suite/bin")
  if(NOT IVL)
    return()
  endif()
  get_filename_component(dir "${FILE}" DIRECTORY)
  execute_process(
    COMMAND "${IVL}" -g2012 -t null -Y .sv -Y .v -y "${dir}" -y "${dir}/../rtl" "${FILE}"
    RESULT_VARIABLE rc OUTPUT_VARIABLE o ERROR_VARIABLE o)
  if(NOT rc EQUAL 0)
    message(FATAL_ERROR "${o}")
  endif()
endif()
