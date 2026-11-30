# Smoke design for end-to-end framework tests (simulation now, bitstream in step 2d).
add_verilog_library(smoke_rtl SOURCES rtl/blinky.sv)

add_verilog_simulation(smoke
  TOP_MODULE tb_blinky
  TESTBENCH  tb/tb_blinky.sv
  LINK       smoke_rtl
  PASS_REGEX "TEST PASSED")

# Same testbench forced to fail: proves that failures are detected. The test passes only if
# run_sim reports the testbench failure (not if e.g. the compile breaks). Not part of `sim`.
add_verilog_simulation(smoke_fail
  TOP_MODULE tb_blinky
  TESTBENCH  tb/tb_blinky.sv
  LINK       smoke_rtl
  DEFINES    FORCE_FAIL
  PASS_REGEX "TEST PASSED"
  NO_AGGREGATE)
set_tests_properties(sim.smoke_fail PROPERTIES
  PASS_REGULAR_EXPRESSION "smoke_fail: FAIL - output matched failure pattern 'TEST FAILED'")

# Full Basys 3 flow: synth -> schematic -> P&R -> bitstream (+ report, flash).
add_fpga_bitstream(smoke_basys3
  BOARD       basys3
  TOP_MODULE  blinky
  LINK        smoke_rtl
  CONSTRAINTS constraints/blinky_basys3.xdc)
