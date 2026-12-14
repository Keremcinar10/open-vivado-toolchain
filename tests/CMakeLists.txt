# Framework tests. Labels: quick (no toolchain, seconds), sim / synth / bitstream (added later).
# Run: ctest --preset quick
function(_fpga_quick_test name script)
  add_test(NAME quick.${name}
    COMMAND "${CMAKE_COMMAND}" -DWORK=${CMAKE_CURRENT_BINARY_DIR}/work/${name} ${ARGN}
            -P "${CMAKE_CURRENT_SOURCE_DIR}/quick/${script}")
  set_tests_properties(quick.${name} PROPERTIES LABELS quick TIMEOUT 120)
endfunction()

_fpga_quick_test(versions  test_versions.cmake)
_fpga_quick_test(provision test_provision.cmake)
_fpga_quick_test(find      test_find.cmake)
_fpga_quick_test(toolchain test_toolchain.cmake "-DNINJA=${CMAKE_MAKE_PROGRAM}")
_fpga_quick_test(run_sim   test_run_sim.cmake)
_fpga_quick_test(report    test_report_bit.cmake)
_fpga_quick_test(xdc       test_xdc.cmake)
_fpga_quick_test(xdc_translate test_xdc_translate.cmake)
_fpga_quick_test(ila_to_vcd test_ila_to_vcd.cmake)
_fpga_quick_test(vscode    test_vscode.cmake)
_fpga_quick_test(ci        test_ci.cmake)
_fpga_quick_test(lint      test_lint.cmake "-DNINJA=${CMAKE_MAKE_PROGRAM}")

add_subdirectory(smoke)
add_subdirectory(multiclock)
add_subdirectory(cdc)

# Optional: run testbenches with Verilator too (needs a C++ compiler and make on PATH, which are
# not part of the zero-setup toolchain; CI turns this on for Linux). Not part of `sim`.
option(FPGA_TEST_VERILATOR "Also run smoke/example testbenches with Verilator" OFF)
if(FPGA_TEST_VERILATOR)
  add_verilog_simulation(smoke_verilator
    SIMULATOR  VERILATOR
    TOP_MODULE tb_blinky
    TESTBENCH  smoke/tb/tb_blinky.sv
    LINK       smoke_rtl
    PASS_REGEX "TEST PASSED"
    NO_AGGREGATE)
  if(TARGET basys3_counter_rtl)
    add_verilog_simulation(counter_top_verilator
      SIMULATOR  VERILATOR
      TOP_MODULE tb_basys3_counter_top
      TESTBENCH  "${PROJECT_SOURCE_DIR}/examples/basys3_counter/tb/tb_basys3_counter_top.sv"
      LINK       basys3_counter_rtl
      PASS_REGEX "TEST PASSED"
      NO_AGGREGATE)
  endif()
endif()
