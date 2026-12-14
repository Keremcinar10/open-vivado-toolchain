# Two-clock design: proves XDC translation (Vivado-style XDC with -dict, -name, clock groups)
# and multi-clock timing reporting (per-clock Fmax + cross-domain path) end to end.
add_verilog_library(multiclock_rtl SOURCES rtl/cdc_blink.sv)

add_verilog_simulation(multiclock
  TOP_MODULE tb_cdc_blink
  TESTBENCH  tb/tb_cdc_blink.sv
  LINK       multiclock_rtl
  PASS_REGEX "TEST PASSED")

add_fpga_bitstream(multiclock_basys3
  BOARD       basys3
  TOP_MODULE  cdc_blink
  LINK        multiclock_rtl
  CONSTRAINTS constraints/multiclock_basys3.xdc)
