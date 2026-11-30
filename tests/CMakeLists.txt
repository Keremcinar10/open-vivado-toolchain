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
_fpga_quick_test(vscode    test_vscode.cmake)

add_subdirectory(smoke)
