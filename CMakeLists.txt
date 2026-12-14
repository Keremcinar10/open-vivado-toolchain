# Top-level project: the framework itself, its examples and its tests.
# Configure with `cmake --preset default` (see CMakePresets.json).
cmake_minimum_required(VERSION 3.25)
if(CMAKE_SOURCE_DIR STREQUAL CMAKE_BINARY_DIR)
  message(FATAL_ERROR "In-source builds are not allowed. Use: cmake --preset default "
    "(and delete the CMakeCache.txt / CMakeFiles that were just created here).")
endif()

project(open_vivado_toolchain VERSION 0.1.0 LANGUAGES NONE)
list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/cmake")
include(FPGATargets)     # also loads toolchain-fpga (no-op if it was the CMAKE_TOOLCHAIN_FILE)
enable_testing()

add_subdirectory(ip)
if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/examples/CMakeLists.txt")
  add_subdirectory(examples)
endif()
add_subdirectory(tests)
