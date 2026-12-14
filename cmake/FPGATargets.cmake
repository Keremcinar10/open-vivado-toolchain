# FPGATargets.cmake - public CMake API of open-vivado-toolchain (include once, at the top level).
#   add_verilog_library(<name> SOURCES ... [INCLUDE_DIRS ...] [DEFINES N[=V] ...] [LINK libs...])
#   add_verilog_simulation(<name> TOP_MODULE <tb> TESTBENCH <files...> [SOURCES ...] [LINK ...]
#       [SIMULATOR ICARUS|VERILATOR] [DEFINES ...] [INCLUDE_DIRS ...] [ARGS <plusargs...>]
#       [PASS_REGEX <re>] [TIMEOUT <s>] [WORKING_DIRECTORY <dir>] [NO_TEST] [NO_AGGREGATE] [NO_LINT])
#     -> <name>_image (compile), <name>_sim (always re-runs), <name>_wave, <name>_lint; CTest sim./lint.
#   add_fpga_bitstream(<name> BOARD basys3 TOP_MODULE <top> CONSTRAINTS <xdc...> [SOURCES ...]
#       [LINK ...] [PART] [FREQ_MHZ] [DEFINES] [INCLUDE_DIRS] [YOSYS_ARGS] [NEXTPNR_ARGS]
#       [STRICT_TIMING] [NO_TEST] [NO_AGGREGATE] [NO_LINT])
#     -> <name>_synth _schematic _pnr _bitstream _report _flash _flash_persist _lint; CTest synth./bitstream./lint.
#   add_fpga_ila_wave(<name> [DUMP <f>] [SIGNALS n:w..] [SAMPLE_NS ns]) -> <name>_ila_wave (ILA dump->VCD)
# Aggregates: sim lint synth schematic pnr bitstream report; wave/flash = FPGA_DEFAULT_{WAVE,FLASH}_TARGET.
# Lint = Verilator --lint-only (FPGA_LINT_ARGS / FPGA_LINT_TB_ARGS). Outputs in ${CMAKE_CURRENT_BINARY_DIR}/<name>/.
# XDC: translated at configure time by scripts/xdc_translate.cmake (FPGA_XDC_STRICT=ON: ignored = error).
# _synth also writes <name>_cdc.txt (scripts/cdc_check.tcl); tools run via fpga_env_command(). Ref: docs/architecture.md §3-§4.
include_guard(GLOBAL)
include("${CMAKE_CURRENT_LIST_DIR}/toolchain-fpga.cmake")
include("${CMAKE_CURRENT_LIST_DIR}/scripts/xdc_translate.cmake")
set(_FPGA_CMAKE_DIR "${CMAKE_CURRENT_LIST_DIR}")
enable_testing()

set(FPGA_DEFAULT_SIMULATOR "ICARUS" CACHE STRING "Default simulator: ICARUS or VERILATOR")
set_property(CACHE FPGA_DEFAULT_SIMULATOR PROPERTY STRINGS ICARUS VERILATOR)
set(FPGA_WAVE_FORMAT "FST" CACHE STRING "Waveform format: FST or VCD")
set_property(CACHE FPGA_WAVE_FORMAT PROPERTY STRINGS FST VCD)
set(FPGA_WAVE_VIEWER "AUTO" CACHE STRING "Waveform viewer: AUTO, VSCODE, SURFER, GTKWAVE or NONE")
set_property(CACHE FPGA_WAVE_VIEWER PROPERTY STRINGS AUTO VSCODE SURFER GTKWAVE NONE)
option(FPGA_AGGREGATE_TARGETS "Create aggregate targets (sim, wave, synth, ...)" ON)
option(FPGA_XDC_STRICT "Fail configure on XDC commands that nextpnr-xilinx does not apply" OFF)
set(FPGA_DEFAULT_WAVE_TARGET "" CACHE STRING "Simulation opened by the 'wave' target (default: first)")
set(FPGA_DEFAULT_FLASH_TARGET "" CACHE STRING "Bitstream programmed by 'flash' (default: first)")
set(FPGA_LINT_ARGS "-Wall" CACHE STRING
  "Verilator lint flags for add_fpga_bitstream designs (<name>_lint); warnings are fatal")
set(FPGA_LINT_TB_ARGS "-Wall -Wno-PROCASSINIT -Wno-BLKSEQ -Wno-UNUSEDSIGNAL" CACHE STRING
  "Verilator lint flags for add_verilog_simulation testbenches (<name>_lint); warnings are fatal")

function(_fpga_check_wave_target)
  get_property(name GLOBAL PROPERTY _FPGA_WAVE_TARGET)
  if(NOT TARGET ${name}_wave)
    message(FATAL_ERROR "[fpga] FPGA_DEFAULT_WAVE_TARGET='${name}' is not an add_verilog_simulation() name.")
  endif()
endfunction()

# ---------------------------------------------------------------- internal helpers
function(_fpga_abs out)
  set(r "")
  foreach(f IN LISTS ARGN)
    get_filename_component(a "${f}" ABSOLUTE BASE_DIR "${CMAKE_CURRENT_SOURCE_DIR}")
    list(APPEND r "${a}")
  endforeach()
  set(${out} "${r}" PARENT_SCOPE)
endfunction()

# Depth-first, dependencies first; updates _fpga_order/_fpga_seen in the caller's scope.
function(_fpga_visit lib)
  if(lib IN_LIST _fpga_seen)
    return()
  endif()
  if(NOT TARGET ${lib})
    message(FATAL_ERROR "[fpga] LINK: '${lib}' is not a target (declare it with add_verilog_library first)")
  endif()
  get_target_property(kind ${lib} FPGA_KIND)
  if(NOT kind STREQUAL "LIBRARY")
    message(FATAL_ERROR "[fpga] LINK: '${lib}' is not an add_verilog_library() target")
  endif()
  list(APPEND _fpga_seen ${lib})
  get_target_property(deps ${lib} FPGA_LINK)
  foreach(d IN LISTS deps)
    _fpga_visit(${d})
  endforeach()
  list(APPEND _fpga_order ${lib})
  set(_fpga_seen "${_fpga_seen}" PARENT_SCOPE)
  set(_fpga_order "${_fpga_order}" PARENT_SCOPE)
endfunction()

# Flatten own SOURCES/INCLUDE_DIRS/DEFINES + transitive LINK libs into <prefix>_SOURCES/_INCS/_DEFS.
function(_fpga_collect prefix)
  cmake_parse_arguments(PARSE_ARGV 1 A "" "" "SOURCES;INCLUDE_DIRS;DEFINES;LINK")
  set(_fpga_seen "")
  set(_fpga_order "")
  foreach(l IN LISTS A_LINK)
    _fpga_visit(${l})
  endforeach()
  set(srcs "")
  set(incs "")
  set(defs "")
  foreach(l IN LISTS _fpga_order)
    get_target_property(s ${l} FPGA_SOURCES)
    get_target_property(i ${l} FPGA_INCLUDE_DIRS)
    get_target_property(d ${l} FPGA_DEFINES)
    list(APPEND srcs ${s})
    list(APPEND incs ${i})
    list(APPEND defs ${d})
  endforeach()
  _fpga_abs(own_s ${A_SOURCES})
  _fpga_abs(own_i ${A_INCLUDE_DIRS})
  list(APPEND srcs ${own_s})
  list(APPEND incs ${own_i})
  list(APPEND defs ${A_DEFINES})
  foreach(v srcs incs defs)
    list(FILTER ${v} EXCLUDE REGEX "-NOTFOUND$")
    list(REMOVE_DUPLICATES ${v})
  endforeach()
  set(${prefix}_SOURCES "${srcs}" PARENT_SCOPE)
  set(${prefix}_INCS "${incs}" PARENT_SCOPE)
  set(${prefix}_DEFS "${defs}" PARENT_SCOPE)
endfunction()

# Header files in include dirs, so editing a `include'd file triggers a rebuild.
function(_fpga_header_deps out)
  set(h "")
  foreach(d IN LISTS ARGN)
    file(GLOB found CONFIGURE_DEPENDS "${d}/*.vh" "${d}/*.svh")
    list(APPEND h ${found})
  endforeach()
  set(${out} "${h}" PARENT_SCOPE)
endfunction()

function(_fpga_add_to_aggregate agg target)
  if(NOT FPGA_AGGREGATE_TARGETS)
    return()
  endif()
  if(NOT TARGET ${agg})
    add_custom_target(${agg})
    set_property(TARGET ${agg} PROPERTY FPGA_KIND AGGREGATE)
  else()
    get_target_property(k ${agg} FPGA_KIND)
    if(NOT k STREQUAL "AGGREGATE")
      message(WARNING "[fpga] A target named '${agg}' already exists; not adding ${target} to it. "
        "Set FPGA_AGGREGATE_TARGETS=OFF to silence this.")
      return()
    endif()
  endif()
  add_dependencies(${agg} ${target})
endfunction()

function(_fpga_wave_viewer out_kind out_exe)
  set(k "${FPGA_WAVE_VIEWER}")
  if(k STREQUAL "AUTO")
    if(FPGA_VSCODE_EXECUTABLE)
      set(k VSCODE)
    elseif(FPGA_SURFER_EXECUTABLE)
      set(k SURFER)
    elseif(FPGA_GTKWAVE_EXECUTABLE)
      set(k GTKWAVE)
    else()
      set(k NONE)
    endif()
  endif()
  set(exe "")
  if(NOT k STREQUAL "NONE")
    set(exe "${FPGA_${k}_EXECUTABLE}")
  endif()
  set(${out_kind} "${k}" PARENT_SCOPE)
  set(${out_exe} "${exe}" PARENT_SCOPE)
endfunction()

# <name>_lint: `verilator --lint-only` over the collected sources (needs no C++ compiler).
# Stamp-based, so an unchanged design is not linted again. TB = testbench flags
# (FPGA_LINT_TB_ARGS, --timing, default timescale), else FPGA_LINT_ARGS + -DSYNTHESIS.
# Without Verilator the target only explains why it fails, and no CTest lint.<name> is added.
function(_fpga_add_lint name)
  cmake_parse_arguments(PARSE_ARGV 1 L "TB;NO_TEST;NO_AGGREGATE" "TOP;OUT"
    "SOURCES;INCS;DEFS;DEPENDS")
  if(TARGET ${name}_lint)
    message(WARNING "[fpga] '${name}' names both a simulation and a bitstream; only the first "
      "gets ${name}_lint.")
    return()
  endif()
  if(L_TB)
    set(flags_str "${FPGA_LINT_TB_ARGS}")
    # --timescale only applies to modules without one (RTL next to a TB with `timescale).
    set(flags --timing --timescale 1ns/1ps)
  else()
    set(flags_str "${FPGA_LINT_ARGS}")
    set(flags -DSYNTHESIS)
  endif()
  string(REPLACE ";" " " flags_str "${flags_str}")
  separate_arguments(user_flags UNIX_COMMAND "${flags_str}")
  list(APPEND flags ${user_flags})
  foreach(i IN LISTS L_INCS)
    list(APPEND flags "-I${i}")
  endforeach()
  foreach(d IN LISTS L_DEFS)
    list(APPEND flags "-D${d}")
  endforeach()

  if(NOT FPGA_VERILATOR_EXECUTABLE)
    set(why "Verilator was not found, so ${name}_lint cannot run.")
    string(APPEND why " Run scripts/bootstrap or pass -DFPGA_VERILATOR_EXECUTABLE=<path>.")
    _fpga_failing_target(${name}_lint "${why}")
    set(L_NO_TEST TRUE)
  else()
    fpga_env_command(env)
    set(stamp "${L_OUT}/${name}_lint.stamp")
    add_custom_command(OUTPUT "${stamp}"
      COMMAND ${env} "${FPGA_VERILATOR_EXECUTABLE}" --lint-only ${flags}
              --top-module ${L_TOP} ${L_SOURCES}
      COMMAND "${CMAKE_COMMAND}" -E touch "${stamp}"
      DEPENDS ${L_SOURCES} ${L_DEPENDS}
      COMMENT "[lint] ${name} (Verilator --lint-only)" VERBATIM)
    add_custom_target(${name}_lint DEPENDS "${stamp}")
  endif()
  set_property(TARGET ${name}_lint PROPERTY FPGA_KIND LINT)
  if(NOT L_NO_AGGREGATE)
    _fpga_add_to_aggregate(lint ${name}_lint)
  endif()
  if(NOT L_NO_TEST)
    add_test(NAME lint.${name}
      COMMAND "${CMAKE_COMMAND}" --build "${CMAKE_BINARY_DIR}" --config $<CONFIG>
              --target ${name}_lint)
    set_tests_properties(lint.${name} PROPERTIES LABELS lint RESOURCE_LOCK fpga_build_tree
      TIMEOUT 120)
  endif()
endfunction()

# ---------------------------------------------------------------- public API
function(add_verilog_library name)
  cmake_parse_arguments(PARSE_ARGV 1 A "" "" "SOURCES;INCLUDE_DIRS;DEFINES;LINK")
  if(A_UNPARSED_ARGUMENTS)
    message(FATAL_ERROR "add_verilog_library(${name}): unknown arguments: ${A_UNPARSED_ARGUMENTS}")
  endif()
  if(NOT A_SOURCES)
    message(FATAL_ERROR "add_verilog_library(${name}): SOURCES is required")
  endif()
  _fpga_abs(srcs ${A_SOURCES})
  _fpga_abs(incs ${A_INCLUDE_DIRS})
  add_library(${name} INTERFACE)
  set_target_properties(${name} PROPERTIES FPGA_KIND LIBRARY FPGA_SOURCES "${srcs}"
    FPGA_INCLUDE_DIRS "${incs}" FPGA_DEFINES "${A_DEFINES}" FPGA_LINK "${A_LINK}")
endfunction()

function(add_verilog_simulation name)
  cmake_parse_arguments(PARSE_ARGV 1 A "NO_TEST;NO_AGGREGATE;NO_LINT"
    "TOP_MODULE;SIMULATOR;PASS_REGEX;TIMEOUT;WORKING_DIRECTORY"
    "TESTBENCH;SOURCES;LINK;DEFINES;INCLUDE_DIRS;ARGS")
  if(A_UNPARSED_ARGUMENTS)
    message(FATAL_ERROR "add_verilog_simulation(${name}): unknown arguments: ${A_UNPARSED_ARGUMENTS}")
  endif()
  if(NOT A_TOP_MODULE OR NOT A_TESTBENCH)
    message(FATAL_ERROR "add_verilog_simulation(${name}): TOP_MODULE and TESTBENCH are required")
  endif()
  if(NOT A_SIMULATOR)
    set(A_SIMULATOR "${FPGA_DEFAULT_SIMULATOR}")
  endif()
  if(NOT A_TIMEOUT)
    set(A_TIMEOUT 300)
  endif()
  _fpga_collect(C SOURCES ${A_SOURCES} ${A_TESTBENCH} INCLUDE_DIRS ${A_INCLUDE_DIRS}
                DEFINES ${A_DEFINES} LINK ${A_LINK})
  _fpga_header_deps(hdrs ${C_INCS})

  set(out "${CMAKE_CURRENT_BINARY_DIR}/${name}")
  file(MAKE_DIRECTORY "${out}")
  if(FPGA_WAVE_FORMAT STREQUAL "VCD")
    set(wave "${out}/${name}.vcd")
  else()
    set(wave "${out}/${name}.fst")
  endif()
  set(FPGA_TB_TOP "${A_TOP_MODULE}")
  set(FPGA_WAVE_FILE "${wave}")
  set(wrapper "${out}/fpga_sim_wrapper.sv")
  configure_file("${_FPGA_CMAKE_DIR}/templates/fpga_sim_wrapper.sv.in" "${wrapper}" @ONLY)
  fpga_env_command(env)

  set(flags "")
  if(A_SIMULATOR STREQUAL "ICARUS")
    fpga_require_tools(IVERILOG VVP)
    foreach(i IN LISTS C_INCS)
      list(APPEND flags "-I${i}")
    endforeach()
    foreach(d IN LISTS C_DEFS)
      list(APPEND flags "-D${d}")
    endforeach()
    set(image "${out}/${name}.vvp")
    add_custom_command(OUTPUT "${image}"
      COMMAND ${env} "${FPGA_IVERILOG_EXECUTABLE}" -g2012 -Wall -s fpga_sim_wrapper
              -o "${image}" ${flags} ${C_SOURCES} "${wrapper}"
      DEPENDS ${C_SOURCES} ${hdrs} "${wrapper}"
      COMMENT "[sim] Compiling ${name} (Icarus Verilog)" VERBATIM)
    set(run "${FPGA_VVP_EXECUTABLE}" -n "${image}")
    if(FPGA_WAVE_FORMAT STREQUAL "FST")
      list(APPEND run -fst)
    endif()
  elseif(A_SIMULATOR STREQUAL "VERILATOR")
    fpga_require_tools(VERILATOR)
    find_program(_fpga_cxx NAMES c++ g++ clang++ cl)
    find_program(_fpga_make NAMES make gmake)
    if(NOT _fpga_cxx OR NOT _fpga_make)
      message(FATAL_ERROR "add_verilog_simulation(${name}): SIMULATOR VERILATOR needs a C++ compiler "
        "and make on PATH (not part of the zero-setup toolchain). Use SIMULATOR ICARUS instead.")
    endif()
    foreach(i IN LISTS C_INCS)
      list(APPEND flags "-I${i}")
    endforeach()
    foreach(d IN LISTS C_DEFS)
      list(APPEND flags "-D${d}")
    endforeach()
    set(trace --trace-fst)
    if(FPGA_WAVE_FORMAT STREQUAL "VCD")
      set(trace --trace)
    endif()
    set(image "${out}/obj_dir/V${name}${CMAKE_HOST_EXECUTABLE_SUFFIX}")
    add_custom_command(OUTPUT "${image}"
      COMMAND ${env} "${FPGA_VERILATOR_EXECUTABLE}" --binary --timing ${trace} -Wall -Wno-fatal
              --top-module fpga_sim_wrapper -Mdir "${out}/obj_dir" -o "V${name}"
              ${flags} ${C_SOURCES} "${wrapper}"
      DEPENDS ${C_SOURCES} ${hdrs} "${wrapper}"
      COMMENT "[sim] Building ${name} (Verilator)" VERBATIM)
    set(run "${image}")
  else()
    message(FATAL_ERROR "add_verilog_simulation(${name}): SIMULATOR must be ICARUS or VERILATOR")
  endif()
  list(APPEND run ${A_ARGS})
  string(REPLACE ";" "|" run_str "${run}")

  set(workdir "${out}")
  if(A_WORKING_DIRECTORY)
    _fpga_abs(workdir "${A_WORKING_DIRECTORY}")
  endif()
  set(script_args -DCMD=${run_str} -DLOG=${out}/${name}_sim.log -DNAME=${name}
    -DWORKDIR=${workdir} -DTIMEOUT=${A_TIMEOUT} -DWAVE=${wave})
  if(A_PASS_REGEX)
    # $<SEMICOLON> keeps a ';' in the regex from splitting the argument.
    string(REPLACE ";" "$<SEMICOLON>" pass_re "${A_PASS_REGEX}")
    list(APPEND script_args "-DPASS_REGEX=${pass_re}")
  endif()
  _fpga_wave_viewer(vkind vexe)

  # One target owns the compile step; _sim and _wave depend on it (no duplicate rule with
  # Makefile/VS generators).
  add_custom_target(${name}_image DEPENDS "${image}")
  add_custom_target(${name}_sim
    COMMAND ${env} "${CMAKE_COMMAND}" ${script_args} -P "${_FPGA_CMAKE_DIR}/scripts/run_sim.cmake"
    WORKING_DIRECTORY "${out}" USES_TERMINAL VERBATIM
    COMMENT "[sim] Running ${name}")
  add_custom_target(${name}_wave
    COMMAND ${env} "${CMAKE_COMMAND}" ${script_args} -DOPEN_WAVE=${vkind} -DVIEWER=${vexe}
            -P "${_FPGA_CMAKE_DIR}/scripts/run_sim.cmake"
    WORKING_DIRECTORY "${out}" USES_TERMINAL VERBATIM
    COMMENT "[sim] Running ${name} and opening the waveform (${vkind})")
  add_dependencies(${name}_sim ${name}_image)
  add_dependencies(${name}_wave ${name}_image)
  set_target_properties(${name}_image ${name}_sim ${name}_wave PROPERTIES FPGA_KIND SIMULATION)
  set_target_properties(${name}_sim PROPERTIES FPGA_WAVE_FILE "${wave}")
  if(NOT A_NO_LINT)
    set(lint_opts "")
    foreach(o NO_TEST NO_AGGREGATE)
      if(A_${o})
        list(APPEND lint_opts ${o})
      endif()
    endforeach()
    _fpga_add_lint(${name} TB ${lint_opts} TOP fpga_sim_wrapper OUT "${out}"
      SOURCES ${C_SOURCES} "${wrapper}" INCS ${C_INCS} DEFS ${C_DEFS} DEPENDS ${hdrs})
  endif()

  if(FPGA_AGGREGATE_TARGETS AND NOT A_NO_AGGREGATE)
    _fpga_add_to_aggregate(sim ${name}_sim)
    get_property(first GLOBAL PROPERTY _FPGA_FIRST_SIM)
    if(NOT first)
      set_property(GLOBAL PROPERTY _FPGA_FIRST_SIM ${name})
      set(wave_target "${FPGA_DEFAULT_WAVE_TARGET}")
      if(NOT wave_target)
        set(wave_target ${name})
      endif()
      if(NOT TARGET wave)
        add_custom_target(wave)
        set_property(TARGET wave PROPERTY FPGA_KIND AGGREGATE)
        # Resolved at generate time so FPGA_DEFAULT_WAVE_TARGET may name a later simulation;
        # validated by _fpga_check_wave_target at the end of the top-level directory.
        add_dependencies(wave ${wave_target}_wave)
        # (DEFER evaluates its arguments later, in another scope -> pass the name via a property)
        set_property(GLOBAL PROPERTY _FPGA_WAVE_TARGET "${wave_target}")
        cmake_language(DEFER DIRECTORY "${CMAKE_SOURCE_DIR}" CALL _fpga_check_wave_target)
      endif()
    endif()
  endif()

  if(NOT A_NO_TEST)
    add_test(NAME sim.${name}
      COMMAND "${CMAKE_COMMAND}" --build "${CMAKE_BINARY_DIR}" --config $<CONFIG>
              --target ${name}_sim)
    # Tests that drive the build tree must not run ninja concurrently.
    set_tests_properties(sim.${name} PROPERTIES LABELS sim RESOURCE_LOCK fpga_build_tree
      TIMEOUT ${A_TIMEOUT})
  endif()
endfunction()

# ---------------------------------------------------------------- ILA dump viewer (step 5c)
# add_fpga_ila_wave(<name> [DUMP <file>] [SIGNALS name:width ...] [SAMPLE_NS <ns>])
# -> <name>_ila_wave: converts an ila_core dump (ip/ila) to <out>/<name>_ila.vcd with
# scripts/ila_to_vcd.cmake and opens it like <sim>_wave. DUMP (default <out>/<name>_ila_dump.bin)
# is the serial capture of the reply to 'D'; it is read when the target runs, not at configure.
function(add_fpga_ila_wave name)
  cmake_parse_arguments(PARSE_ARGV 1 A "" "DUMP;SAMPLE_NS" "SIGNALS")
  if(A_UNPARSED_ARGUMENTS)
    message(FATAL_ERROR "add_fpga_ila_wave(${name}): unknown arguments: ${A_UNPARSED_ARGUMENTS}")
  endif()
  set(out "${CMAKE_CURRENT_BINARY_DIR}/${name}")
  if(A_DUMP)
    _fpga_abs(dump "${A_DUMP}")
  else()
    set(dump "${out}/${name}_ila_dump.bin")
  endif()
  set(args -DIN=${dump} -DOUT=${out}/${name}_ila.vcd)
  if(A_SIGNALS)
    string(REPLACE ";" "," sig "${A_SIGNALS}")
    list(APPEND args -DSIGNALS=${sig})
  endif()
  if(A_SAMPLE_NS)
    list(APPEND args -DSAMPLE_NS=${A_SAMPLE_NS})
  endif()
  _fpga_wave_viewer(vkind vexe)
  file(MAKE_DIRECTORY "${out}")
  add_custom_target(${name}_ila_wave
    COMMAND "${CMAKE_COMMAND}" ${args} -DOPEN_WAVE=${vkind} -DVIEWER=${vexe}
            -P "${_FPGA_CMAKE_DIR}/scripts/ila_to_vcd.cmake"
    WORKING_DIRECTORY "${out}" USES_TERMINAL VERBATIM
    COMMENT "[ila] Converting ${dump} and opening the waveform (${vkind})")
  set_target_properties(${name}_ila_wave PROPERTIES FPGA_KIND ILA FPGA_ILA_DUMP "${dump}")
endfunction()

# ---------------------------------------------------------------- bitstream flow (step 2d)
# A target that only prints why it cannot work (unsupported host, missing tool) and fails.
function(_fpga_failing_target target msg)
  add_custom_target(${target}
    COMMAND "${CMAKE_COMMAND}" -E echo "[fpga] ${msg}"
    COMMAND "${CMAKE_COMMAND}" -E false VERBATIM)
endfunction()

# Yosys `read_verilog` line for all sources (quoted paths, -D/-I flags).
function(_fpga_yosys_read out)
  # Yosys treats a quoted token as a FILE name (verified), so -D/-I must stay unquoted and
  # therefore cannot contain spaces or quotes. Source file names are quoted (that works).
  set(line "read_verilog -sv")
  foreach(d IN LISTS C_DEFS)
    if(d MATCHES "[ \t\"]")
      message(FATAL_ERROR "[fpga] DEFINES '${d}': spaces/quotes are not supported for synthesis "
        "(Yosys script tokens). Use a numeric value or put the `define in a header.")
    endif()
    string(APPEND line " -D${d}")
  endforeach()
  foreach(i IN LISTS C_INCS)
    if(i MATCHES "[ \t\"]")
      message(FATAL_ERROR "[fpga] INCLUDE_DIRS '${i}' contains spaces/quotes, which Yosys cannot "
        "take in -I. Move the project to a path without spaces.")
    endif()
    string(APPEND line " -I${i}")
  endforeach()
  foreach(s IN LISTS C_SOURCES)
    string(APPEND line " \"${s}\"")
  endforeach()
  set(${out} "${line}" PARENT_SCOPE)
endfunction()

# The managed nextpnr-xilinx uses the himbaechel CLI (-o xdc=/fasm=). Older standalone builds
# (--xdc/--fasm/--chipdb) are not supported; fail early with a clear message.
function(_fpga_check_nextpnr_cli)
  if("${_FPGA_NEXTPNR_PROBED}" STREQUAL "${FPGA_NEXTPNR_XILINX_EXECUTABLE}")
    return()
  endif()
  fpga_env_command(env)
  execute_process(COMMAND ${env} "${FPGA_NEXTPNR_XILINX_EXECUTABLE}" --help
    OUTPUT_VARIABLE h ERROR_VARIABLE h TIMEOUT 30)
  if(NOT h MATCHES "--vopt" OR NOT h MATCHES "--device")
    message(FATAL_ERROR "[fpga] ${FPGA_NEXTPNR_XILINX_EXECUTABLE} does not support the himbaechel "
      "CLI (--device, -o xdc=/fasm=). Use the managed openXC7 bundle (FPGA_TOOLCHAIN_MODE=MANAGED).")
  endif()
  set(_FPGA_NEXTPNR_PROBED "${FPGA_NEXTPNR_XILINX_EXECUTABLE}" CACHE INTERNAL "")
endfunction()

function(add_fpga_bitstream name)
  cmake_parse_arguments(PARSE_ARGV 1 A "STRICT_TIMING;NO_TEST;NO_AGGREGATE;NO_LINT"
    "BOARD;TOP_MODULE;PART;FREQ_MHZ"
    "SOURCES;LINK;CONSTRAINTS;DEFINES;INCLUDE_DIRS;YOSYS_ARGS;NEXTPNR_ARGS")
  if(A_UNPARSED_ARGUMENTS)
    message(FATAL_ERROR "add_fpga_bitstream(${name}): unknown arguments: ${A_UNPARSED_ARGUMENTS}")
  endif()
  if(NOT A_BOARD OR NOT A_TOP_MODULE OR NOT A_CONSTRAINTS)
    message(FATAL_ERROR "add_fpga_bitstream(${name}): BOARD, TOP_MODULE and CONSTRAINTS are required")
  endif()
  set(board_file "${_FPGA_CMAKE_DIR}/boards/${A_BOARD}.cmake")
  if(NOT EXISTS "${board_file}")
    file(GLOB known RELATIVE "${_FPGA_CMAKE_DIR}/boards" "${_FPGA_CMAKE_DIR}/boards/*.cmake")
    message(FATAL_ERROR "add_fpga_bitstream(${name}): unknown BOARD '${A_BOARD}' (known: ${known})")
  endif()
  include("${board_file}")
  set(part "${FPGA_BOARD_PART}")
  if(A_PART)
    set(part "${A_PART}")
  endif()
  set(freq "${FPGA_BOARD_CLOCK_MHZ}")
  if(A_FREQ_MHZ)
    set(freq "${A_FREQ_MHZ}")
  endif()

  _fpga_collect(C SOURCES ${A_SOURCES} INCLUDE_DIRS ${A_INCLUDE_DIRS} DEFINES ${A_DEFINES}
                LINK ${A_LINK})
  if(NOT C_SOURCES)
    message(FATAL_ERROR "add_fpga_bitstream(${name}): no SOURCES (directly or via LINK)")
  endif()
  _fpga_header_deps(hdrs ${C_INCS})
  _fpga_abs(xdcs ${A_CONSTRAINTS})
  set(out "${CMAKE_CURRENT_BINARY_DIR}/${name}")
  file(MAKE_DIRECTORY "${out}")
  fpga_env_command(env)
  fpga_require_tools(YOSYS)
  _fpga_yosys_read(read_line)

  # --- synthesis -----------------------------------------------------------
  set(json "${out}/${name}.json")
  set(stat "${out}/${name}_utilization_synth.txt")
  string(JOIN " " yargs ${A_YOSYS_ARGS})
  file(CONFIGURE OUTPUT "${out}/synth.ys" @ONLY CONTENT
"# Generated by add_fpga_bitstream(${name}) - do not edit.
${read_line}
# Xilinx primitives (BUFG, PLLE2_BASE, ...) as library cells, so hierarchy -check accepts them.
read_verilog -lib -specify +/xilinx/cells_sim.v
read_verilog -lib +/xilinx/cells_xtra.v
hierarchy -check -top ${A_TOP_MODULE}
synth_xilinx -flatten -abc9 -arch xc7 -top ${A_TOP_MODULE} ${yargs}
tee -q -o \"${stat}\" stat -tech xilinx
write_json \"${json}\"
")
  add_custom_command(OUTPUT "${json}" BYPRODUCTS "${stat}" "${out}/synth.log"
    COMMAND ${env} "${FPGA_YOSYS_EXECUTABLE}" -q -l "${out}/synth.log" -s "${out}/synth.ys"
    DEPENDS ${C_SOURCES} ${hdrs} "${out}/synth.ys"
    COMMENT "[synth] ${name}: Yosys synth_xilinx (log: ${out}/synth.log)" VERBATIM)
  set(cdc "${out}/${name}_cdc.txt")   # clock domains + crossings, built below (needs the XDC)
  add_custom_target(${name}_synth DEPENDS "${json}" "${cdc}")

  # --- RTL schematic (pre-techmap, readable) ---------------------------------
  set(dot "${out}/${name}_schematic.dot")
  file(CONFIGURE OUTPUT "${out}/schematic.ys" @ONLY CONTENT
"# Generated by add_fpga_bitstream(${name}) - do not edit.
${read_line}
# No -check: instantiated primitives stay boxes here (synth.ys does the check).
hierarchy -top ${A_TOP_MODULE}
proc
opt -fast
clean
write_json \"${out}/${name}_rtl.json\"
show -format dot -width -prefix ${name}_schematic ${A_TOP_MODULE}
")
  set(schem_cmds COMMAND ${env} "${FPGA_YOSYS_EXECUTABLE}" -q -s "${out}/schematic.ys")
  set(schem_outs "${dot}")
  if(FPGA_DOT_EXECUTABLE)
    list(APPEND schem_cmds COMMAND "${FPGA_DOT_EXECUTABLE}" -Tsvg "${dot}" -o "${out}/${name}_schematic.svg")
    list(APPEND schem_outs "${out}/${name}_schematic.svg")
  endif()
  if(FPGA_NETLISTSVG_EXECUTABLE)
    list(APPEND schem_cmds COMMAND "${FPGA_NETLISTSVG_EXECUTABLE}" "${out}/${name}_rtl.json"
         -o "${out}/${name}_netlist.svg")
    list(APPEND schem_outs "${out}/${name}_netlist.svg")
  endif()
  add_custom_command(OUTPUT ${schem_outs} BYPRODUCTS "${out}/${name}_rtl.json" ${schem_cmds}
    DEPENDS ${C_SOURCES} ${hdrs} "${out}/schematic.ys"
    WORKING_DIRECTORY "${out}"  # show -prefix takes no quotes -> relative, space-free path
    COMMENT "[schematic] ${name}: ${dot}" VERBATIM)
  add_custom_target(${name}_schematic DEPENDS ${schem_outs})

  # --- constraints: translate + merge the XDC files at configure time -----------
  # nextpnr takes one XDC and silently or loudly drops much of Vivado's XDC; the translator
  # keeps what it applies and lists the rest (warning here, section in the report). Its
  # outputs are rewritten only on change, so an unchanged design is not re-placed.
  set(xdc "${out}/${name}_constraints.xdc")
  set(xdc_log "${out}/${name}_constraints.log")
  set(strict "")
  if(FPGA_XDC_STRICT)
    set(strict STRICT)
  endif()
  fpga_xdc_translate(OUTPUT "${xdc}" LOG "${xdc_log}" INPUTS ${xdcs} ${strict}
                     CONTEXT "add_fpga_bitstream(${name})")
  set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS ${xdcs})

  # --- clock domains, related-clock edge relations, CDC check (Yosys' built-in Tcl) ---------
  # Own step: an XDC period edit re-runs only this (0.5 s) and the report, not synthesis.
  set(cdc_tcl "${_FPGA_CMAKE_DIR}/scripts/cdc_check.tcl")
  add_custom_command(OUTPUT "${cdc}" BYPRODUCTS "${out}/cdc.log"
    COMMAND ${env} "${CMAKE_COMMAND}" -E env "FPGA_CDC_JSON=${json}" "FPGA_CDC_TOP=${A_TOP_MODULE}"
            "FPGA_CDC_XDC=${xdc}" "FPGA_CDC_OUT=${cdc}"
            "${FPGA_YOSYS_EXECUTABLE}" -q -l "${out}/cdc.log" -c "${cdc_tcl}"
    DEPENDS "${json}" "${xdc}" "${cdc_tcl}"
    COMMENT "[cdc] ${name}: clock domains and crossings (${cdc})" VERBATIM)

  # --- place & route, bitstream, report, flash ---------------------------------
  set(fasm "${out}/${name}.fasm")
  set(rpt "${out}/${name}_report.json")
  set(md "${out}/${name}_report.md")
  set(bit "${out}/${name}.bit")
  set(report_cmd "${CMAKE_COMMAND}" -DREPORT=${rpt} -DSTAT=${stat} -DOUT=${md} -DNAME=${name}
      -DPART=${part} -DCONSTRAINTS_LOG=${xdc_log} -DCDC=${cdc}
      -P "${_FPGA_CMAKE_DIR}/scripts/report.cmake")
  if(FPGA_BITSTREAM_SUPPORTED)
    fpga_require_tools(NEXTPNR_XILINX FASM2FRAMES XC7FRAMES2BIT)
    _fpga_check_nextpnr_cli()
  endif()
  set(bit_ok TRUE)
  if(NOT FPGA_BITSTREAM_SUPPORTED)
    fpga_host_platform(host)
    set(why "Bitstream generation is not available on ${host} (no openXC7 package; see the "
            "platform matrix in docs/architecture.md). Simulation and synthesis still work.")
    set(bit_ok FALSE)
  elseif(NOT EXISTS "${FPGA_PRJXRAY_DB_DIR}/${FPGA_BOARD_FAMILY}")
    set(why "prjxray-db for '${FPGA_BOARD_FAMILY}' not found (FPGA_PRJXRAY_DB_DIR="
            "'${FPGA_PRJXRAY_DB_DIR}'). Use the managed openXC7 bundle or set PRJXRAY_DB_DIR.")
    set(bit_ok FALSE)
  endif()
  if(NOT bit_ok)
    string(JOIN "" why ${why})
    foreach(t pnr bitstream report flash flash_persist)
      _fpga_failing_target(${name}_${t} "${why}")
    endforeach()
  else()
    set(timing_flag --timing-allow-fail)
    if(A_STRICT_TIMING)
      set(timing_flag "")
    endif()
    set(db "${FPGA_PRJXRAY_DB_DIR}/${FPGA_BOARD_FAMILY}")
    add_custom_command(OUTPUT "${fasm}" "${rpt}" BYPRODUCTS "${out}/pnr.log"
      COMMAND ${env} "${FPGA_NEXTPNR_XILINX_EXECUTABLE}" --device ${part} --json "${json}"
              -o "xdc=${xdc}" -o "fasm=${fasm}" --report "${rpt}" --freq ${freq}
              ${timing_flag} --quiet -l "${out}/pnr.log" ${A_NEXTPNR_ARGS}
      DEPENDS "${json}" "${xdc}"
      COMMENT "[pnr] ${name}: nextpnr-xilinx ${part} @ ${freq} MHz (log: ${out}/pnr.log)" VERBATIM)
    # The report is its own step: it also refreshes when only the constraint notes change.
    add_custom_command(OUTPUT "${md}" COMMAND ${report_cmd}
      DEPENDS "${rpt}" "${xdc_log}" "${cdc}" "${_FPGA_CMAKE_DIR}/scripts/report.cmake"
      COMMENT "[report] ${name}: ${md}" VERBATIM)
    add_custom_target(${name}_pnr DEPENDS "${fasm}" "${rpt}" "${md}")
    add_dependencies(${name}_pnr ${name}_synth)

    add_custom_command(OUTPUT "${bit}" BYPRODUCTS "${out}/${name}.frames"
      COMMAND ${env} "${FPGA_FASM2FRAMES_EXECUTABLE}" --part ${part} --db-root "${db}"
              "${fasm}" "${out}/${name}.frames"
      COMMAND ${env} "${FPGA_XC7FRAMES2BIT_EXECUTABLE}" --part_file "${db}/${part}/part.yaml"
              --part_name ${part} --frm_file "${out}/${name}.frames" --output_file "${bit}"
      COMMAND "${CMAKE_COMMAND}" -DBIT=${bit} -P "${_FPGA_CMAKE_DIR}/scripts/check_bitstream.cmake"
      DEPENDS "${fasm}"
      COMMENT "[bitstream] ${name}: ${bit}" VERBATIM)
    add_custom_target(${name}_bitstream DEPENDS "${bit}")
    add_dependencies(${name}_bitstream ${name}_pnr)

    add_custom_target(${name}_report COMMAND ${report_cmd} VERBATIM)
    add_dependencies(${name}_report ${name}_pnr)

    if(FPGA_OPENFPGALOADER_EXECUTABLE)
      set(loader ${env} "${FPGA_OPENFPGALOADER_EXECUTABLE}" -b ${FPGA_BOARD_OPENFPGALOADER_BOARD})
      add_custom_target(${name}_flash COMMAND ${loader} "${bit}" USES_TERMINAL VERBATIM
        COMMENT "[flash] ${name}: programming ${FPGA_BOARD_NAME} (SRAM, lost on power-off)")
      add_custom_target(${name}_flash_persist COMMAND ${loader} -f "${bit}" USES_TERMINAL VERBATIM
        COMMENT "[flash] ${name}: writing SPI flash of ${FPGA_BOARD_NAME} (persistent)")
      add_dependencies(${name}_flash ${name}_bitstream)
      add_dependencies(${name}_flash_persist ${name}_bitstream)
    else()
      foreach(t flash flash_persist)
        _fpga_failing_target(${name}_${t} "openFPGALoader not found (run scripts/bootstrap).")
      endforeach()
    endif()
  endif()

  foreach(t synth schematic pnr bitstream report flash flash_persist)
    set_property(TARGET ${name}_${t} PROPERTY FPGA_KIND BITSTREAM)
  endforeach()
  if(NOT A_NO_LINT)
    set(lint_opts "")
    foreach(o NO_TEST NO_AGGREGATE)
      if(A_${o})
        list(APPEND lint_opts ${o})
      endif()
    endforeach()
    _fpga_add_lint(${name} ${lint_opts} TOP ${A_TOP_MODULE} OUT "${out}"
      SOURCES ${C_SOURCES} INCS ${C_INCS} DEFS ${C_DEFS} DEPENDS ${hdrs})
  endif()
  if(FPGA_AGGREGATE_TARGETS AND NOT A_NO_AGGREGATE)
    foreach(t synth schematic pnr bitstream report)
      _fpga_add_to_aggregate(${t} ${name}_${t})
    endforeach()
    if(NOT TARGET flash)
      set(ft "${FPGA_DEFAULT_FLASH_TARGET}")
      if(NOT ft)
        set(ft ${name})
      endif()
      add_custom_target(flash)
      set_property(TARGET flash PROPERTY FPGA_KIND AGGREGATE)
      add_dependencies(flash ${ft}_flash)
      # (DEFER evaluates its arguments later, in another scope -> pass the name via a property)
      set_property(GLOBAL PROPERTY _FPGA_FLASH_TARGET "${ft}")
      cmake_language(DEFER DIRECTORY "${CMAKE_SOURCE_DIR}" CALL _fpga_check_flash_target)
    endif()
  endif()

  if(NOT A_NO_TEST)
    set(tests synth)
    if(bit_ok)   # no bitstream test where the back end is unavailable (it could only fail)
      list(APPEND tests bitstream)
    endif()
    foreach(t IN LISTS tests)
      add_test(NAME ${t}.${name}
        COMMAND "${CMAKE_COMMAND}" --build "${CMAKE_BINARY_DIR}" --config $<CONFIG>
                --target ${name}_${t})
      set_tests_properties(${t}.${name} PROPERTIES LABELS ${t} RESOURCE_LOCK fpga_build_tree
        TIMEOUT 900)
    endforeach()
  endif()
endfunction()

function(_fpga_check_flash_target)
  get_property(name GLOBAL PROPERTY _FPGA_FLASH_TARGET)
  if(NOT TARGET ${name}_flash)
    message(FATAL_ERROR "[fpga] FPGA_DEFAULT_FLASH_TARGET='${name}' is not an add_fpga_bitstream() name.")
  endif()
endfunction()
