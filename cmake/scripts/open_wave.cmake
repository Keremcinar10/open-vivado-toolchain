# open_wave.cmake - open a waveform without blocking the build.
# Usage: cmake -DWAVE=<file.fst|vcd> -DOPEN_WAVE=VSCODE|SURFER|GTKWAVE -DVIEWER=<exe> -P open_wave.cmake
# Also include()d by run_sim.cmake. VSCODE uses `code -r` (returns immediately; Surfer/VaporView
# extensions render the file); SURFER/GTKWAVE are started detached.
cmake_minimum_required(VERSION 3.25)
if(NOT EXISTS "${WAVE}")
  message(WARNING "[wave] ${WAVE} does not exist (did the simulation dump anything?)")
  return()
endif()
if(NOT VIEWER OR NOT EXISTS "${VIEWER}")
  message(STATUS "[wave] No viewer available; open ${WAVE} manually.")
  return()
endif()
file(TO_NATIVE_PATH "${WAVE}" _w_native)
file(TO_NATIVE_PATH "${VIEWER}" _w_viewer)
if(OPEN_WAVE STREQUAL "VSCODE")
  execute_process(COMMAND "${VIEWER}" -r "${_w_native}" RESULT_VARIABLE _w_rc OUTPUT_QUIET ERROR_QUIET)
elseif(CMAKE_HOST_WIN32)
  # Quiet so the detached viewer does not hold the console/ninja pipe open.
  execute_process(COMMAND cmd /c start "" "${_w_viewer}" "${_w_native}" RESULT_VARIABLE _w_rc
    OUTPUT_QUIET ERROR_QUIET)
else()
  execute_process(COMMAND sh -c "nohup \"$0\" \"$1\" >/dev/null 2>&1 &" "${VIEWER}" "${WAVE}"
    RESULT_VARIABLE _w_rc OUTPUT_QUIET ERROR_QUIET)
endif()
if(_w_rc STREQUAL "0")
  message(STATUS "[wave] Opened ${WAVE} with ${OPEN_WAVE}")
else()
  message(WARNING "[wave] Could not start ${OPEN_WAVE} (${_w_rc}); open ${WAVE} manually.")
endif()
