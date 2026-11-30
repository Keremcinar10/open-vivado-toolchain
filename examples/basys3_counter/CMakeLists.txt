# Basys 3 example: 16-bit up/down counter on LEDs + 4-digit 7-segment display.
# Targets: counter_* simulations (CTest sim.counter_*), basys3_counter bitstream flow.
add_verilog_library(basys3_counter_rtl
  SOURCES
    rtl/sync2.sv
    rtl/clk_divider.sv
    rtl/up_down_counter.sv
    rtl/hex_to_7seg.sv
    rtl/seg7_mux.sv
    rtl/basys3_counter_top.sv)

# One self-checking testbench per module (tb/tb_<module>.sv), small parameters for speed.
# The top-level test comes first so that it is the default `wave` target.
foreach(_unit IN ITEMS basys3_counter_top hex_to_7seg up_down_counter seg7_mux)
  add_verilog_simulation(counter_${_unit}
    TOP_MODULE tb_${_unit}
    TESTBENCH  tb/tb_${_unit}.sv
    LINK       basys3_counter_rtl
    PASS_REGEX "TEST PASSED")
endforeach()

add_fpga_bitstream(basys3_counter
  BOARD       basys3
  TOP_MODULE  basys3_counter_top
  LINK        basys3_counter_rtl
  CONSTRAINTS constraints/basys3.xdc)
