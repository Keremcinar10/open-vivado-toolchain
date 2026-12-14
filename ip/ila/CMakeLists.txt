# fpga_ila: UART-controlled integrated logic analyzer (ila_core + uart_rx/uart_tx).
# Link it from a design: add_fpga_bitstream(... LINK fpga_ila); protocol in rtl/ila_core.sv.
# Host side: cmake/scripts/ila_to_vcd.cmake turns a captured dump into a VCD.
# Targets: ila_uart / ila_core simulations (CTest sim.ila_uart, sim.ila_core).
add_verilog_library(fpga_ila
  SOURCES
    rtl/uart_rx.sv
    rtl/uart_tx.sv
    rtl/ila_core.sv)

add_verilog_simulation(ila_uart
  TOP_MODULE tb_uart
  TESTBENCH  tb/tb_uart.sv
  LINK       fpga_ila
  PASS_REGEX "TEST PASSED")

add_verilog_simulation(ila_core
  TOP_MODULE tb_ila_core
  TESTBENCH  tb/tb_ila_core.sv
  LINK       fpga_ila
  PASS_REGEX "TEST PASSED")
