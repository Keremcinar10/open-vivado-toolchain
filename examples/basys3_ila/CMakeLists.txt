# Basys 3 example: the basys3_counter counter observed by the UART logic analyzer (ip/ila).
# Targets: ila_top simulation, basys3_ila bitstream flow, and two dump viewers:
#   basys3_ila_ila_wave      - dump captured from the board (save it as the DUMP file below)
#   basys3_ila_sim_ila_wave  - the dump the ila_top simulation writes (no board needed)
add_verilog_library(basys3_ila_rtl
  SOURCES rtl/basys3_ila_top.sv
  LINK    basys3_counter_rtl fpga_ila)

add_verilog_simulation(ila_top
  TOP_MODULE tb_basys3_ila_top
  TESTBENCH  tb/tb_basys3_ila_top.sv
  LINK       basys3_ila_rtl
  PASS_REGEX "TEST PASSED")

add_fpga_bitstream(basys3_ila
  BOARD       basys3
  TOP_MODULE  basys3_ila_top
  LINK        basys3_ila_rtl
  CONSTRAINTS constraints/basys3_ila.xdc)

# Probe fields, bit 0 upward (see rtl/basys3_ila_top.sv).
set(_ila_signals count:16 sw:3 btnD:1 btnR:1 btnL:1 btnU:1 btnC:1)
add_fpga_ila_wave(basys3_ila SIGNALS ${_ila_signals} SAMPLE_NS 1000)
add_fpga_ila_wave(basys3_ila_sim
  DUMP      "${CMAKE_CURRENT_BINARY_DIR}/ila_top/ila_dump.bin"
  SIGNALS   ${_ila_signals}
  SAMPLE_NS 40)

# The simulated dump through the host-side converter (binary and text forms).
if(BUILD_TESTING OR NOT DEFINED BUILD_TESTING)
  set_tests_properties(sim.ila_top PROPERTIES FIXTURES_SETUP ila_dump)
  foreach(_form bin hex)
    add_test(NAME ila.dump_to_vcd_${_form}
      COMMAND "${CMAKE_COMMAND}" -DIN=${CMAKE_CURRENT_BINARY_DIR}/ila_top/ila_dump.${_form}
              -DOUT=${CMAKE_CURRENT_BINARY_DIR}/ila_top/ila_dump_${_form}.vcd
              "-DSIGNALS=count:16,sw:3,btnD:1,btnR:1"
              -P "${PROJECT_SOURCE_DIR}/cmake/scripts/ila_to_vcd.cmake")
    set_tests_properties(ila.dump_to_vcd_${_form} PROPERTIES LABELS sim
      FIXTURES_REQUIRED ila_dump
      PASS_REGULAR_EXPRESSION "width 24, depth 16, trigger at sample 4.*wrote")
  endforeach()
endif()
