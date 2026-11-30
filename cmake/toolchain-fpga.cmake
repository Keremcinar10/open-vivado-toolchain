# toolchain-fpga.cmake - resolve FPGA tools into cache variables; usable as CMAKE_TOOLCHAIN_FILE
# (CMakePresets.json does this) or via include(). Idempotent (include_guard), no try_compile.
# Cache options: FPGA_TOOLCHAIN_DIR, FPGA_TOOLCHAIN_MODE (AUTO|SYSTEM|MANAGED), FPGA_AUTO_DOWNLOAD.
# Resolution per tool: explicit -DFPGA_<ID>_EXECUTABLE > managed .toolchain > PATH (mode-dependent).
# Results: FPGA_<ID>_EXECUTABLE (cache, "" if missing), global property FPGA_TOOLCHAIN_ENV
#   (cmake -E env --modify ops), FPGA_PRJXRAY_DB_DIR, FPGA_BITSTREAM_SUPPORTED.
# Public: fpga_require_tools(<ID>...)  - downloads the owning bundle if allowed, else FATAL_ERROR.
#         fpga_env_command(<out_list>) - "cmake -E env --modify ... --" prefix for tool commands.
# Ninja: if the generator is Ninja and CMAKE_MAKE_PROGRAM is unset, managed/system ninja is used
#   or the ninja bundle is provisioned (so `cmake --preset default` works without bootstrap).
include_guard(GLOBAL)
if(CMAKE_IN_TRY_COMPILE)
  return()   # nested try_compile projects (if a language is ever enabled) need none of this
endif()
include("${CMAKE_CURRENT_LIST_DIR}/FPGAToolchainFind.cmake")

fpga_toolchain_dir(_fpga_default_dir)
set(FPGA_TOOLCHAIN_DIR "${_fpga_default_dir}" CACHE PATH "Managed FPGA toolchain directory")
set(FPGA_TOOLCHAIN_MODE "AUTO" CACHE STRING "Tool lookup: AUTO, SYSTEM (never download) or MANAGED")
set_property(CACHE FPGA_TOOLCHAIN_MODE PROPERTY STRINGS AUTO SYSTEM MANAGED)
option(FPGA_AUTO_DOWNLOAD "Download missing toolchain bundles automatically" ON)
if(NOT FPGA_TOOLCHAIN_MODE MATCHES "^(AUTO|SYSTEM|MANAGED)$")
  message(FATAL_ERROR "FPGA_TOOLCHAIN_MODE must be AUTO, SYSTEM or MANAGED (got '${FPGA_TOOLCHAIN_MODE}')")
endif()

function(_fpga_download_allowed bundle out)
  fpga_host_platform(p)
  fpga_bundle_info(${bundle} "${p}" B)
  if(FPGA_AUTO_DOWNLOAD AND NOT FPGA_TOOLCHAIN_MODE STREQUAL "SYSTEM" AND B_SUPPORTED)
    set(${out} TRUE PARENT_SCOPE)
  else()
    set(${out} FALSE PARENT_SCOPE)
  endif()
endfunction()

# Resolve one tool into the cache. A non-empty value that differs from what we stored last time
# was set by the user and is kept as EXPLICIT (until the user clears it: -DFPGA_<ID>_EXECUTABLE=).
function(_fpga_resolve_tool id)
  set(var FPGA_${id}_EXECUTABLE)
  if(DEFINED CACHE{${var}} AND NOT "${${var}}" STREQUAL ""
     AND (NOT "${${var}}" STREQUAL "${_FPGA_${id}_RESOLVED}"
          OR "${_FPGA_${id}_SOURCE}" STREQUAL "EXPLICIT"))
    set(value "${${var}}")
    if(NOT EXISTS "${value}")   # allow a bare program name, e.g. -DFPGA_YOSYS_EXECUTABLE=yosys
      unset(found)
      find_program(found NAMES "${value}" NO_CACHE)
      if(NOT found)
        message(FATAL_ERROR "[fpga] ${var}=${value} does not exist and is not on PATH.")
      endif()
      set(value "${found}")
      set(${var} "${value}" CACHE FILEPATH "Path to ${id} (empty = not found)" FORCE)
    endif()
    set(_FPGA_${id}_SOURCE EXPLICIT CACHE INTERNAL "")
    set(_FPGA_${id}_RESOLVED "${value}" CACHE INTERNAL "")
    return()
  endif()
  fpga_locate_tool(${id} path source MODE ${FPGA_TOOLCHAIN_MODE})
  set(${var} "${path}" CACHE FILEPATH "Path to ${id} (empty = not found)" FORCE)
  set(_FPGA_${id}_SOURCE "${source}" CACHE INTERNAL "")
  set(_FPGA_${id}_RESOLVED "${path}" CACHE INTERNAL "")
endfunction()

function(_fpga_resolve_all)
  foreach(id IN LISTS FPGA_TOOLS_ALL)
    _fpga_resolve_tool(${id})
  endforeach()
  fpga_compute_env(ops)
  set_property(GLOBAL PROPERTY FPGA_TOOLCHAIN_ENV "${ops}")
  fpga_prjxray_db_dir(db)
  set(FPGA_PRJXRAY_DB_DIR "${db}" CACHE INTERNAL "prjxray-db root")
  # Bitstream back end is usable if its tools exist or the openxc7 bundle can be fetched.
  _fpga_download_allowed(openxc7 can_fetch)
  if((FPGA_NEXTPNR_XILINX_EXECUTABLE AND (FPGA_FPGA_AS_EXECUTABLE OR
      (FPGA_FASM2FRAMES_EXECUTABLE AND FPGA_XC7FRAMES2BIT_EXECUTABLE))) OR can_fetch)
    set(FPGA_BITSTREAM_SUPPORTED TRUE CACHE INTERNAL "")
  else()
    set(FPGA_BITSTREAM_SUPPORTED FALSE CACHE INTERNAL "")
  endif()
  if(_FPGA_YOSYS_SOURCE STREQUAL "SYSTEM" AND _FPGA_NEXTPNR_XILINX_SOURCE STREQUAL "MANAGED")
    message(WARNING "[fpga] Using system Yosys (${FPGA_YOSYS_EXECUTABLE}) with the managed openXC7 "
      "bundle, which was validated with OSS CAD Suite ${FPGA_OSS_CAD_SUITE_TAG}. "
      "Use -DFPGA_TOOLCHAIN_MODE=MANAGED if you hit synthesis/P&R mismatches.")
  endif()
endfunction()

function(fpga_require_tools)
  foreach(id IN LISTS ARGN)
    if(FPGA_${id}_EXECUTABLE)
      continue()
    endif()
    fpga_tool_spec(${id} T)
    set(allowed FALSE)
    if(T_BUNDLE)
      _fpga_download_allowed(${T_BUNDLE} allowed)
    endif()
    if(allowed)
      message(STATUS "[fpga] ${id} not found -> installing bundle '${T_BUNDLE}' into ${FPGA_TOOLCHAIN_DIR}")
      fpga_provision_bundle(${T_BUNDLE})
      _fpga_resolve_all()
    endif()
    if(NOT FPGA_${id}_EXECUTABLE)
      fpga_host_platform(p)
      message(FATAL_ERROR "[fpga] Required tool ${id} (${T_NAMES}) was not found "
        "(mode=${FPGA_TOOLCHAIN_MODE}, auto-download=${FPGA_AUTO_DOWNLOAD}, host=${p}).\n"
        "Fix: run scripts/bootstrap, pass -DFPGA_${id}_EXECUTABLE=<path>, or use FPGA_TOOLCHAIN_MODE=AUTO.")
    endif()
  endforeach()
endfunction()

function(fpga_env_command out)
  get_property(ops GLOBAL PROPERTY FPGA_TOOLCHAIN_ENV)
  set(cmd "${CMAKE_COMMAND}" -E env)
  foreach(op IN LISTS ops)
    list(APPEND cmd "--modify" "${op}")
  endforeach()
  list(APPEND cmd --)
  set(${out} "${cmd}" PARENT_SCOPE)
endfunction()

# --- Ninja for the Ninja generators (needed before project() finds the make program) ---
if(CMAKE_GENERATOR MATCHES "Ninja" AND NOT CMAKE_MAKE_PROGRAM)
  unset(_fpga_ninja)
  fpga_managed_dir(ninja _fpga_ninja_dir)
  if(_fpga_ninja_dir AND NOT FPGA_TOOLCHAIN_MODE STREQUAL "SYSTEM")
    find_program(_fpga_ninja NAMES ninja PATHS "${_fpga_ninja_dir}" NO_DEFAULT_PATH NO_CACHE)
  endif()
  if(NOT _fpga_ninja AND NOT FPGA_TOOLCHAIN_MODE STREQUAL "MANAGED")
    find_program(_fpga_ninja NAMES ninja ninja-build NO_CACHE NO_CMAKE_PATH
                 NO_CMAKE_ENVIRONMENT_PATH NO_CMAKE_SYSTEM_PATH NO_CMAKE_INSTALL_PREFIX)
  endif()
  if(NOT _fpga_ninja)
    _fpga_download_allowed(ninja _fpga_can)
    if(_fpga_can)
      fpga_provision_bundle(ninja RESULT_DIR _fpga_ninja_dir)
      find_program(_fpga_ninja NAMES ninja PATHS "${_fpga_ninja_dir}" NO_DEFAULT_PATH NO_CACHE)
    endif()
  endif()
  if(_fpga_ninja)
    set(CMAKE_MAKE_PROGRAM "${_fpga_ninja}" CACHE FILEPATH "Ninja executable" FORCE)
  else()
    message(FATAL_ERROR "[fpga] Ninja was not found (mode=${FPGA_TOOLCHAIN_MODE}, "
      "auto-download=${FPGA_AUTO_DOWNLOAD}). Run scripts/bootstrap, install ninja, or pass "
      "-DCMAKE_MAKE_PROGRAM=<path to ninja>.")
  endif()
endif()

# Non-explicit tools are re-located on every configure, so a mode change takes effect at once.
_fpga_resolve_all()
