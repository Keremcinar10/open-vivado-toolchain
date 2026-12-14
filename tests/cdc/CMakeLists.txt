# CDC test design: every crossing class of scripts/cdc_check.tcl once (see rtl/cdc_cases.sv).
# Instantiates PLLE2_BASE/BUFG, which Icarus and Verilator do not model -> no sim, NO_LINT.
# The CTest cdc.cdc_cases checks the classification in <name>_cdc.txt after synth.cdc_cases.
add_fpga_bitstream(cdc_cases
  BOARD       basys3
  TOP_MODULE  cdc_cases
  SOURCES     rtl/cdc_cases.sv
  CONSTRAINTS constraints/cdc_cases_basys3.xdc
  NO_LINT)

if(TEST synth.cdc_cases)
  set_tests_properties(synth.cdc_cases PROPERTIES FIXTURES_SETUP cdc_cases_netlist)
  add_test(NAME cdc.cdc_cases
    COMMAND "${CMAKE_COMMAND}" -DCDC=${CMAKE_CURRENT_BINARY_DIR}/cdc_cases/cdc_cases_cdc.txt
            -P "${CMAKE_CURRENT_SOURCE_DIR}/check_cdc.cmake")
  set_tests_properties(cdc.cdc_cases PROPERTIES LABELS synth FIXTURES_REQUIRED cdc_cases_netlist
    TIMEOUT 60)
endif()
