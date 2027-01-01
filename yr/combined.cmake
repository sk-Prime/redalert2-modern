# SPDX-License-Identifier: GPL-3.0-or-later
# One game (from redalert2-decomp's native/yr/combined.cmake, lanes Y5 to Y16; user design 2026-11-15): Red Alert 2
# and Yuri's Revenge in one app, one engine at a time, a toggle in each main menu's sidebar (control 0x7F5E). With
# -DRA2_NATIVE_COMBINED=ON (and -DRA2_NATIVE_YR=ON). Each engine is the same objects as its game's executable, with
# the SDL host compiled again with RA2_NATIVE_ENGINE (main.cpp's main becomes ra2_engine_main) and only that symbol
# exported, so the two games' identical names stay apart; ra2yr-native is the thin host (combined/one_game.cpp).
# Red Alert 2's engine is the rebuild-based game (ra2/ra2.cmake: rb_units_objs, rb_data_objs, rb_glue_objs and its
# link closure; its units' initialisers deferred to __DATA,__rb_init_func by ra2-native's PRE_LINK and run by
# ra2/glue/rb_host_glue.cpp after the game.exe load); Yuri's Revenge's is yr-native's (yr/yr.cmake).
if(NOT RA2_NATIVE_COMBINED)
  return()
endif()
if(RA2_NATIVE_ONE_EXECUTABLE)
  # ra2yr-one (both engines in one executable) was the iOS/macOS form; the Android app is the thin host plus the
  # two engine libraries (libmain.so, libra2-engine.so, libyr-engine.so).
  message(FATAL_ERROR "RA2_NATIVE_ONE_EXECUTABLE (ra2yr-one) is not built for Android: use the engines (ra2yr-native)")
endif()

# The Red Alert 2 game's pieces (ra2/ra2.cmake).
set(ra2_engine_ra2_objects $<TARGET_OBJECTS:rb_units_objs> $<TARGET_OBJECTS:rb_data_objs> $<TARGET_OBJECTS:rb_glue_objs>)
set(ra2_engine_ra2_closure "${RB_GEN}/link_closure.c")
set(ra2_engine_ra2_alias_list "${RB_GEN}/alias_list.txt")

set(ra2_engine_link_options "LINKER:-exported_symbol,_ra2_engine_main")
if(ra2_yr_linux)
  # x86_64 Linux (lane L8): the engines are shared objects exporting only ra2_engine_main (a version script: every
  # other name is local to its engine, so neither engine's names bind to the other's or to the host's); --no-undefined
  # puts a name the link closure missed at the link, not at the dlopen. Their objects are position independent (the
  # same objects link ra2-native and yr-native, where that costs nothing).
  file(WRITE "${CMAKE_CURRENT_BINARY_DIR}/engine_exports.map" "{\n  global: ra2_engine_main;\n  local: *;\n};\n")
  set(ra2_engine_link_options "LINKER:--version-script=${CMAKE_CURRENT_BINARY_DIR}/engine_exports.map" "LINKER:--no-undefined")
  set_property(TARGET ra2_port rb_units_objs rb_data_objs rb_glue_objs yr_units_objs yr_data_obj
               PROPERTY POSITION_INDEPENDENT_CODE ON)
  # The engines and the thin host find libSDL3.so through RUNPATH $ORIGIN (beside them in the APK's lib folder;
  # SKIP_BUILD_RPATH keeps CMake from adding a build folder's path).
  function(ra2_linux_origin_runpath target)
    set_target_properties(${target} PROPERTIES SKIP_BUILD_RPATH TRUE)
    target_link_options(${target} PRIVATE "LINKER:--enable-new-dtags" "LINKER:-rpath,$ORIGIN")
  endfunction()
endif()

# The thin host's launcher (lane P106, issue #9): the screen before either game, in each thin host
# (ra2yr-native, RA2.exe, ra2yr-one); it reads the game folder with the setup's checks (game_files.hpp,
# ra2port/game_builds.hpp).
# Round 2 (the themed launcher): its fonts and stb_truetype.h are vendored in vendor/launcher-assets (round 3, the
# user's decision: in Git, so a fresh clone builds), each file's upstream URL and SHA-256 in its PIN, checked here and by
# tools/check_tree.py; tools/fetch_launcher_assets.sh re-pins or verifies them. RA2_LAUNCHER_ASSETS may name another
# folder with the same files. The fonts are built into the thin host (launcher_fonts.c, #embed).
set(RA2_LAUNCHER_ASSETS "" CACHE PATH "Folder with the launcher's fonts and stb_truetype.h (default vendor/launcher-assets)")
set(ra2_launcher_assets "${RA2_LAUNCHER_ASSETS}")
if(NOT ra2_launcher_assets)
  set(ra2_launcher_assets "${CMAKE_CURRENT_SOURCE_DIR}/vendor/launcher-assets")
endif()
file(STRINGS "${CMAKE_CURRENT_SOURCE_DIR}/vendor/launcher-assets/PIN" ra2_launcher_asset_lines REGEX "^sha256 ")
foreach(line IN LISTS ra2_launcher_asset_lines)
  string(REGEX MATCHALL "[^ ]+" fields "${line}")
  list(GET fields 1 asset_sha)
  list(GET fields 2 asset_name)
  set(asset "${ra2_launcher_assets}/${asset_name}")
  if(NOT EXISTS "${asset}")
    message(FATAL_ERROR "The launcher's ${asset_name} is not in ${ra2_launcher_assets} (vendor/launcher-assets/PIN)")
  endif()
  file(SHA256 "${asset}" got)
  if(NOT got STREQUAL asset_sha)
    message(FATAL_ERROR "${asset} is not the pinned file (SHA-256 ${got}, expected ${asset_sha}; vendor/launcher-assets/PIN)")
  endif()
endforeach()
set(ra2_launcher_sources "${CMAKE_CURRENT_SOURCE_DIR}/platform/sdl/launcher.cpp"
    "${CMAKE_CURRENT_SOURCE_DIR}/platform/sdl/launcher_text.cpp" "${CMAKE_CURRENT_SOURCE_DIR}/platform/sdl/launcher_art.cpp"
    "${CMAKE_CURRENT_SOURCE_DIR}/platform/sdl/launcher_fonts.c")
set_source_files_properties("${CMAKE_CURRENT_SOURCE_DIR}/platform/sdl/launcher_fonts.c" PROPERTIES
  COMPILE_OPTIONS "--embed-dir=${ra2_launcher_assets}"
  OBJECT_DEPENDS "${ra2_launcher_assets}/Oxanium-Bold.ttf;${ra2_launcher_assets}/Oxanium-SemiBold.ttf;${ra2_launcher_assets}/IBMPlexSans-Regular.ttf;${ra2_launcher_assets}/IBMPlexMono-Regular.ttf")
function(ra2_thin_host_launcher target)
  target_sources(${target} PRIVATE ${ra2_launcher_sources})
  target_include_directories(${target} PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/port/include" "${CMAKE_CURRENT_SOURCE_DIR}/platform/sdl")
  # The generated version.hpp (top-level CMakeLists.txt: RA2_PORT_VERSION, overridable by CI with
  # -DRA2_PORT_VERSION=<git-tag> so a build-tag bump drives the launcher's Version line).
  target_include_directories(${target} PRIVATE "${CMAKE_CURRENT_BINARY_DIR}")
  # stb_truetype.h for launcher_text.cpp alone (a -isystem folder holding nothing else of ours).
  target_include_directories(${target} SYSTEM PRIVATE "${ra2_launcher_assets}")
endfunction()

# Each game's SDL host compiled as an engine (main.cpp's main becomes ra2_engine_main).
set(ra2_engine_host_sources ${ra2_host_sources})
set(ra2_engine_hostos "")
add_library(ra2_engine_host_objs OBJECT ${ra2_engine_host_sources})
target_link_libraries(ra2_engine_host_objs PRIVATE SDL3::SDL3 ra2_port)
target_compile_definitions(ra2_engine_host_objs PRIVATE RA2_NATIVE_GAME=1 RA2_NATIVE_ENGINE=1)
add_library(yr_engine_host_objs OBJECT ${ra2_engine_host_sources})
target_link_libraries(yr_engine_host_objs PRIVATE SDL3::SDL3 ra2_port)
target_compile_definitions(yr_engine_host_objs PRIVATE RA2_NATIVE_GAME=1 RA2_NATIVE_YR=1 RA2_NATIVE_ENGINE=1)
if(ra2_yr_linux)
  set_property(TARGET ra2_engine_host_objs yr_engine_host_objs PROPERTY POSITION_INDEPENDENT_CODE ON)   # lane L8: above
endif()

# Red Alert 2: ra2-native's objects (weakened and their initialisers deferred by its PRE_LINK: built after it).
add_library(ra2-engine MODULE $<TARGET_OBJECTS:ra2_engine_host_objs> ${ra2_engine_hostos} ${ra2_engine_ra2_objects}
            "${ra2_engine_ra2_closure}")
set_source_files_properties("${ra2_engine_ra2_closure}" PROPERTIES COMPILE_OPTIONS "-O1")
target_link_libraries(ra2-engine PRIVATE SDL3::SDL3 ra2_port ${ra2_host_frameworks})
target_compile_definitions(ra2-engine PRIVATE RA2_NATIVE_GAME=1)
if(ra2_yr_linux)
  target_link_options(ra2-engine PRIVATE ${ra2_engine_link_options})
  ra2_yr_linux_link(ra2-engine "${ra2_engine_ra2_alias_list}")   # yr/yr.cmake: lld, select-any, the --defsym aliases
  ra2_linux_origin_runpath(ra2-engine)
endif()
set_target_properties(ra2-engine PROPERTIES PREFIX "" SUFFIX ".so")
if(RA2_ANDROID)
  # Android (lane A1): the app's libraries, which Android packages only by the lib*.so name.
  set_target_properties(ra2-engine PROPERTIES PREFIX "lib")
endif()
add_dependencies(ra2-engine ra2-native)

# Yuri's Revenge: yr-native's objects (weakened and their initialisers deferred by its PRE_LINK).
add_library(yr-engine MODULE $<TARGET_OBJECTS:yr_engine_host_objs> ${ra2_engine_hostos} $<TARGET_OBJECTS:yr_units_objs>
            $<TARGET_OBJECTS:yr_data_obj> "${RA2_NATIVE_YR_GEN}/link_closure.c")
target_link_libraries(yr-engine PRIVATE SDL3::SDL3 ra2_port ${ra2_host_frameworks})
target_compile_definitions(yr-engine PRIVATE RA2_NATIVE_GAME=1 RA2_NATIVE_YR=1)
if(ra2_yr_linux)
  target_link_options(yr-engine PRIVATE ${ra2_engine_link_options})
  ra2_yr_linux_link(yr-engine "${RA2_NATIVE_YR_GEN}/alias_list.txt")
  ra2_linux_origin_runpath(yr-engine)
endif()
set_target_properties(yr-engine PROPERTIES PREFIX "" SUFFIX ".so")
if(RA2_ANDROID)
  set_target_properties(yr-engine PROPERTIES PREFIX "lib")
endif()
add_dependencies(yr-engine yr-native)

# The thin host: the process, SDL, the window and the swap; the engines beside it.
if(RA2_ANDROID)
  # Android (lane A1): the thin host is the app's libmain.so, which SDL's activity loads and calls SDL_main in.
  # The launcher imports the game files there, as on iOS (host_android.cpp: the folder picker, the app's folders).
  add_library(ra2yr-native SHARED "${CMAKE_CURRENT_SOURCE_DIR}/yr/combined/one_game.cpp"
              "${CMAKE_CURRENT_SOURCE_DIR}/platform/android/host_android.cpp")
  set_target_properties(ra2yr-native PROPERTIES OUTPUT_NAME main)
  target_link_libraries(ra2yr-native PRIVATE log android)
endif()
target_link_libraries(ra2yr-native PRIVATE SDL3::SDL3)
ra2_thin_host_launcher(ra2yr-native)
if(ra2_yr_linux)
  target_link_libraries(ra2yr-native PRIVATE ${CMAKE_DL_LIBS})   # dlopen, dlinfo (libc itself since glibc 2.34)
  ra2_linux_origin_runpath(ra2yr-native)
endif()
add_dependencies(ra2yr-native ra2-engine yr-engine)

# ctest one-game-launcher (lane P106, issue #9): the launcher before either game (yr/tests/launcher.py): shown as the
# app, Yuri's Revenge greyed without its files, "start directly next time" skipping it, --game and test runs skipping
# it, the folder chosen and refused; with the installed game, Red Alert 2 started from it on its window. Needs no game
# for the other cases.
add_test(NAME one-game-launcher COMMAND "${Python3_EXECUTABLE}" -B "${CMAKE_CURRENT_SOURCE_DIR}/yr/tests/launcher.py"
         --binary $<TARGET_FILE:ra2yr-native> --data-dir "${RA2_NATIVE_YR_DATA_DIR}"
         --game-exe "${RA2_NATIVE_CENSUS_GAME_EXE}" --work "${CMAKE_CURRENT_BINARY_DIR}/one-game-launcher")
set_tests_properties(one-game-launcher PROPERTIES SKIP_RETURN_CODE 77 TIMEOUT 300)
# ctest one-game-toggle (lane Y5): start -> the RA2 main menu -> toggle -> the YR main menu (no
# start-up movie) -> toggle -> the RA2 main menu, then a skirmish started in each game after a
# swap; the selection kept in the settings; no game process left (yr/tests/one_game_toggle.py).
# Needs RA2_NATIVE_YR_DATA_DIR (RA2 + YR folder) and RA2_NATIVE_CENSUS_GAME_EXE (game.exe).
add_test(NAME one-game-toggle COMMAND "${Python3_EXECUTABLE}" -B "${CMAKE_CURRENT_SOURCE_DIR}/yr/tests/one_game_toggle.py"
         --binary $<TARGET_FILE:ra2yr-native> --data-dir "${RA2_NATIVE_YR_DATA_DIR}"
         --game-exe "${RA2_NATIVE_CENSUS_GAME_EXE}" --work "${CMAKE_CURRENT_BINARY_DIR}/one-game-toggle")
set_tests_properties(one-game-toggle PROPERTIES SKIP_RETURN_CODE 77 TIMEOUT 600)
# ctest one-game-saves (lane Y10): each game saves in its original's format after the toggle (RA2 -> YR,
# YR -> RA2) and each save loads back in its game (yr/tests/one_game_saves.py); the same conditions.
add_test(NAME one-game-saves COMMAND "${Python3_EXECUTABLE}" -B "${CMAKE_CURRENT_SOURCE_DIR}/yr/tests/one_game_saves.py"
         --binary $<TARGET_FILE:ra2yr-native> --data-dir "${RA2_NATIVE_YR_DATA_DIR}"
         --game-exe "${RA2_NATIVE_CENSUS_GAME_EXE}" --work "${CMAKE_CURRENT_BINARY_DIR}/one-game-saves")
set_tests_properties(one-game-saves PROPERTIES SKIP_RETURN_CODE 77 TIMEOUT 700)
# ctest one-game-menu-backdrop (lane Y11): main menu -> Options -> Enhancements -> Options -> main menu
# in each game, the backdrop region drawn (not black, not noise) on Options and Enhancements
# (yr/tests/menu_backdrop.py); the same conditions.
add_test(NAME one-game-menu-backdrop COMMAND "${Python3_EXECUTABLE}" -B "${CMAKE_CURRENT_SOURCE_DIR}/yr/tests/menu_backdrop.py"
         --binary $<TARGET_FILE:ra2yr-native> --data-dir "${RA2_NATIVE_YR_DATA_DIR}"
         --game-exe "${RA2_NATIVE_CENSUS_GAME_EXE}" --work "${CMAKE_CURRENT_BINARY_DIR}/one-game-menu-backdrop")
set_tests_properties(one-game-menu-backdrop PROPERTIES SKIP_RETURN_CODE 77 TIMEOUT 400)
# ctest one-game-toggle-slide (lane P17): main menu -> Options -> Main Menu -> Single Player -> Main Menu in each game,
# a window dump at every present: the toggle is never drawn over the emptied sidebar column (the user's "flashes
# between menu changes"; yr/tests/one_game_toggle_slide.py); the same conditions.
add_test(NAME one-game-toggle-slide COMMAND "${Python3_EXECUTABLE}" -B "${CMAKE_CURRENT_SOURCE_DIR}/yr/tests/one_game_toggle_slide.py"
         --binary $<TARGET_FILE:ra2yr-native> --data-dir "${RA2_NATIVE_YR_DATA_DIR}"
         --work "${CMAKE_CURRENT_BINARY_DIR}/one-game-toggle-slide")
set_tests_properties(one-game-toggle-slide PROPERTIES SKIP_RETURN_CODE 77 TIMEOUT 700)
# ctest one-game-mod-restart (lane C16): the Mod settings page's in-process restart (iOS's; RA2_NATIVE_TEST_ENGINE_RESTART=1
# here): a synthetic mod and a map pack (a .zip inside) added and chosen through the page's test hooks, Yuri's Revenge
# ended at its main menu and started again in the same process with them (yr/tests/yr_mod_restart.py).
add_test(NAME one-game-mod-restart COMMAND "${Python3_EXECUTABLE}" -B "${CMAKE_CURRENT_SOURCE_DIR}/yr/tests/yr_mod_restart.py"
         --binary $<TARGET_FILE:ra2yr-native> --data-dir "${RA2_NATIVE_YR_DATA_DIR}"
         --work "${CMAKE_CURRENT_BINARY_DIR}/one-game-mod-restart")
set_tests_properties(one-game-mod-restart PROPERTIES SKIP_RETURN_CODE 77 TIMEOUT 400)


