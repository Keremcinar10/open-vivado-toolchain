# FPGATargets.cmake - public CMake API of open-vivado-toolchain (include once, at the top level).
#   add_verilog_library(<name> SOURCES ... [INCLUDE_DIRS ...] [DEFINES N[=V] ...] [LINK libs...])
#   add_verilog_simulation(<name> TOP_MODULE <tb> TESTBENCH <files...> [SOURCES ...] [LINK ...]
#       [SIMULATOR ICARUS|VERILATOR] [DEFINES ...] [INCLUDE_DIRS ...] [ARGS <plusargs...>]
#       [PASS_REGEX <re>] [TIMEOUT <s>] [WORKING_DIRECTORY <dir>] [NO_TEST] [NO_AGGREGATE])
#     -> targets <name>_image (compile), <name>_sim (always re-runs), <name>_wave (sim + viewer),
#        CTest sim.<name>. ARGS/CMD elements must not contain "|" (run_sim separator).
#   add_fpga_bitstream(...)  - step 2d
# Aggregate targets (FPGA_AGGREGATE_TARGETS=ON): sim (all), wave (FPGA_DEFAULT_WAVE_TARGET/first).
# Options: FPGA_DEFAULT_SIMULATOR (ICARUS), FPGA_WAVE_FORMAT (FST|VCD),
#   FPGA_WAVE_VIEWER (AUTO|VSCODE|SURFER|GTKWAVE|NONE).
# Outputs: ${CMAKE_CURRENT_BINARY_DIR}/<name>/ (<name>.vvp|obj_dir, <name>.fst, <name>_sim.log).
# Every tool runs through fpga_env_command() (managed PATH/DLLs, see toolchain-fpga.cmake).
include_guard(GLOBAL)
include("${CMAKE_CURRENT_LIST_DIR}/toolchain-fpga.cmake")
set(_FPGA_CMAKE_DIR "${CMAKE_CURRENT_LIST_DIR}")
enable_testing()

set(FPGA_DEFAULT_SIMULATOR "ICARUS" CACHE STRING "Default simulator: ICARUS or VERILATOR")
set_property(CACHE FPGA_DEFAULT_SIMULATOR PROPERTY STRINGS ICARUS VERILATOR)
set(FPGA_WAVE_FORMAT "FST" CACHE STRING "Waveform format: FST or VCD")
set_property(CACHE FPGA_WAVE_FORMAT PROPERTY STRINGS FST VCD)
set(FPGA_WAVE_VIEWER "AUTO" CACHE STRING "Waveform viewer: AUTO, VSCODE, SURFER, GTKWAVE or NONE")
set_property(CACHE FPGA_WAVE_VIEWER PROPERTY STRINGS AUTO VSCODE SURFER GTKWAVE NONE)
option(FPGA_AGGREGATE_TARGETS "Create aggregate targets (sim, wave, synth, ...)" ON)
set(FPGA_DEFAULT_WAVE_TARGET "" CACHE STRING "Simulation opened by the 'wave' target (default: first)")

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
  cmake_parse_arguments(PARSE_ARGV 1 A "NO_TEST;NO_AGGREGATE"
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
