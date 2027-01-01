# SPDX-License-Identifier: GPL-3.0-or-later
# redalert2-modern: Red Alert 2 for Android, built from the rebuild tree of redalert2-decomp
# (vendored at vendor/ra2-rebuild, commit in its PIN) on an SDL3 platform layer. See README.md.
#
#   ./build.sh android       (the usual way: configures with the NDK toolchain, builds and packages the APK)
#   ./build.sh android --ra2 (Red Alert 2 alone)
cmake_minimum_required(VERSION 3.24)
project(redalert2_modern VERSION 0.1.20 LANGUAGES C CXX ASM)
# This repo builds for Android only (arm64-v8a through the NDK toolchain; build.sh android). The ELF/Linux
# lane below (RA2_LINUX, cmake/linux.cmake, platform/linux/dialect_linux.hpp, port/src/os_linux.cpp) is not a
# desktop Linux build: Android is the same ELF build on bionic, and it is what the Android target uses.
if(NOT ANDROID)
  message(FATAL_ERROR "redalert2-modern (this repo) builds for Android only: configure with the NDK toolchain file, as ./build.sh android does")
endif()

# Port version shown in the launcher. Defaults to PROJECT_VERSION (set by project() above); a CI build
# can override with -DRA2_PORT_VERSION=<git-tag> so a build-tag bump drives the launcher's Version line.
set(RA2_PORT_VERSION "${PROJECT_VERSION}" CACHE STRING "The port's version shown in the launcher")
configure_file("${CMAKE_CURRENT_SOURCE_DIR}/platform/sdl/version.hpp.in"
               "${CMAKE_CURRENT_BINARY_DIR}/version.hpp")

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)
find_package(Python3 REQUIRED COMPONENTS Interpreter)
# Lane L1/A1: Android (the NDK's toolchain file, arm64-v8a) is the same ELF build on bionic as the Linux lane:
# RA2_LINUX and RA2_ANDROID are both on. The NDK links libc++ already (ANDROID_STL=c++_shared): no -stdlib options.
set(RA2_LINUX ON)
set(RA2_ANDROID ON)

# SDL3: built statically from a source folder (RA2_SDL_SOURCE, required; unchanged). The combined app shares one
# libSDL3.so between its thin host libmain.so and the two engines (lane A1), so with RA2_NATIVE_COMBINED SDL is
# built shared; the RA2-only app links SDL statically into libmain.so.
set(RA2_SDL_SOURCE "" CACHE PATH "SDL 3.4.2 source folder to build (required)")
if(NOT RA2_SDL_SOURCE)
  message(FATAL_ERROR "the Android build needs RA2_SDL_SOURCE (the SDL 3.4.2 source; build.sh android provides it)")
endif()
if(RA2_NATIVE_COMBINED)
  set(SDL_SHARED ON CACHE BOOL "" FORCE)
else()
  set(SDL_SHARED OFF CACHE BOOL "" FORCE)
endif()
set(SDL_STATIC ON CACHE BOOL "" FORCE)
set(SDL_TEST_LIBRARY OFF CACHE BOOL "" FORCE)
set(SDL_TESTS OFF CACHE BOOL "" FORCE)
set(SDL_EXAMPLES OFF CACHE BOOL "" FORCE)
add_subdirectory("${RA2_SDL_SOURCE}" "${CMAKE_CURRENT_BINARY_DIR}/sdl3" EXCLUDE_FROM_ALL)

# Lane P35: an AddressSanitizer build of everything (configure a separate folder, e.g. build/asan, with
# -DRA2_NATIVE_ASAN=ON): reports are recoverable (halt_on_error=0 in the ra2-asan tests' ASAN_OPTIONS), and
# use-after-scope is off (MixFileClass's Straw chain trips it by the original's destructor order). Adds the ctest label
# ra2-asan (ra2/ra2.cmake): campaign replays that must win at their recorded ticks with no report; with RA2_NATIVE_YR=ON
# also yr-asan (yr/yr.cmake, lane P44): the YR mission soaks with no report, and every yr- test logs its reports.
option(RA2_NATIVE_ASAN "Build with AddressSanitizer (a test build; adds the ra2-asan checks)" OFF)
if(RA2_NATIVE_ASAN)
  add_compile_options(-g -fsanitize=address -fsanitize-recover=address -fno-sanitize-address-use-after-scope
                      -fno-omit-frame-pointer)
  add_link_options(-fsanitize=address)
endif()
# Lane P54: a float-cast-overflow build (UBSan's -fsanitize=float-cast-overflow, recoverable; configure a separate
# folder, e.g. build/ubsan-fc, with -DRA2_NATIVE_UBSAN_FLOAT=ON): every floating-to-integer conversion out of the
# target's range is reported (VC6's x87 _ftol and fistp give such a value a defined result; clang does not). Adds the
# ctest label ra2-ubsan (ra2/ra2.cmake): campaign replays that must win at their recorded ticks with no report.
option(RA2_NATIVE_UBSAN_FLOAT "Build with UBSan's float-cast-overflow check (a test build; adds the ra2-ubsan checks)" OFF)
if(RA2_NATIVE_UBSAN_FLOAT)
  add_compile_options(-g -fsanitize=float-cast-overflow -fsanitize-recover=float-cast-overflow -fno-omit-frame-pointer)
  add_link_options(-fsanitize=float-cast-overflow)
endif()

# The platform seams: Win32 / DirectDraw / DirectSound / Winsock / OLE and the VC6 C runtime surface the game
# imports, implemented on POSIX and SDL3 under the same C names (port/). Built without the VC6 dialect.
file(GLOB RA2_PORT_SOURCES CONFIGURE_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/port/src/*.cpp")
add_library(ra2_port STATIC ${RA2_PORT_SOURCES})
# Android (lane A3): host_android.cpp sends stderr to the system log (liblog) in every library that links the port.
target_link_libraries(ra2_port INTERFACE log)
target_include_directories(ra2_port PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/port/include")
target_compile_options(ra2_port PRIVATE -Wall -Wno-unused-parameter -Wno-unused-function)
# The ELF/Linux lane (cmake/linux.cmake): the port's own os_linux.cpp (port/src, with the other sources) is its
# operating-system layer on Android/bionic.
include(cmake/linux.cmake)

# The SDL host (platform/sdl): window, input, touch, the app's setup and the Enhancements page, in its game mode
# (RA2_NATIVE_GAME: the players' app mode, which asks for the user's game folder on first start).
set(ra2_host_sources platform/sdl/main.cpp platform/sdl/host.cpp platform/sdl/touch.cpp platform/sdl/enhancements.cpp
    platform/sdl/mod_import.cpp platform/sdl/ribbon_icons.c)
list(APPEND ra2_host_sources platform/android/host_android.cpp)   # lane A1: the host's Android services
# The ribbon's icons (artworks/ribbon-icons/*.png) built into the host (ribbon_icons.c, C23 #embed,
# as the launcher's fonts): found through --embed-dir.
set_source_files_properties(platform/sdl/ribbon_icons.c PROPERTIES
  COMPILE_OPTIONS "--embed-dir=${CMAKE_CURRENT_SOURCE_DIR}/artworks/ribbon-icons"
  OBJECT_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/artworks/ribbon-icons/fire.png;${CMAKE_CURRENT_SOURCE_DIR}/artworks/ribbon-icons/move.png;${CMAKE_CURRENT_SOURCE_DIR}/artworks/ribbon-icons/add.png;${CMAKE_CURRENT_SOURCE_DIR}/artworks/ribbon-icons/amove.png;${CMAKE_CURRENT_SOURCE_DIR}/artworks/ribbon-icons/guard.png;${CMAKE_CURRENT_SOURCE_DIR}/artworks/ribbon-icons/keys.png;${CMAKE_CURRENT_SOURCE_DIR}/artworks/ribbon-icons/esc.png;${CMAKE_CURRENT_SOURCE_DIR}/artworks/ribbon-icons/stop.png;${CMAKE_CURRENT_SOURCE_DIR}/artworks/ribbon-icons/scatter.png;${CMAKE_CURRENT_SOURCE_DIR}/artworks/ribbon-icons/grid.png;${CMAKE_CURRENT_SOURCE_DIR}/artworks/ribbon-icons/base.png;${CMAKE_CURRENT_SOURCE_DIR}/artworks/ribbon-icons/pc.png")

# libarchive (vendor/libarchive, BSD-2-Clause, unchanged) on Android: mod import reads .rar (RAR4 and RAR5)
# with it, and a .zip its own reader cannot (platform/sdl/mod_import.cpp). Only what reading those needs is built:
# the read core (archive, entry, string, open by file name), the RAR, RAR5 and zip readers and what they call (PPMd
# for RAR4 and zip, BLAKE2 for RAR5's checksums, CRC-32, zip's decryption hooks; deflate is the system's zlib,
# linked there by cmake/linux.cmake). No writer, disk reader or writer, other format, stream filter or
# external-program filter. Compiled into the host's own sources, so each engine that carries the host carries it;
# its config.h is platform/sdl/libarchive/android/config.h (configured for Android/bionic).
if(RA2_LINUX)
  set(ra2_libarchive_config "${CMAKE_CURRENT_SOURCE_DIR}/platform/sdl/libarchive/android")
  set(ra2_zlib_include "")
  set(ra2_libarchive_sources
    archive_acl.c archive_check_magic.c archive_entry.c archive_entry_sparse.c archive_entry_xattr.c archive_rb.c
    archive_read.c archive_read_add_passphrase.c archive_read_open_filename.c archive_string.c
    archive_string_sprintf.c archive_time.c archive_util.c archive_virtual.c
    archive_read_support_format_rar.c archive_read_support_format_rar5.c archive_read_support_format_zip.c
    archive_ppmd7.c archive_ppmd8.c archive_blake2s_ref.c archive_blake2sp_ref.c archive_crc32.c archive_cryptor.c
    archive_hmac.c)
  list(TRANSFORM ra2_libarchive_sources PREPEND "${CMAKE_CURRENT_SOURCE_DIR}/vendor/libarchive/libarchive/")
  set_source_files_properties(${ra2_libarchive_sources} PROPERTIES
    COMPILE_DEFINITIONS "HAVE_CONFIG_H;LIBARCHIVE_STATIC"
    INCLUDE_DIRECTORIES "${ra2_libarchive_config};${CMAKE_CURRENT_SOURCE_DIR}/vendor/libarchive/libarchive;${ra2_zlib_include}"
    COMPILE_OPTIONS "-w")
  list(APPEND ra2_host_sources ${ra2_libarchive_sources})
  set_property(SOURCE platform/sdl/mod_import.cpp APPEND PROPERTY COMPILE_DEFINITIONS RA2_HAVE_LIBARCHIVE=1 LIBARCHIVE_STATIC)
  set_property(SOURCE platform/sdl/mod_import.cpp APPEND PROPERTY INCLUDE_DIRECTORIES
    "${CMAKE_CURRENT_SOURCE_DIR}/vendor/libarchive/libarchive" ${ra2_zlib_include})
endif()
add_library(ra2_host_objs OBJECT ${ra2_host_sources})
target_link_libraries(ra2_host_objs PRIVATE SDL3::SDL3 ra2_port)
target_compile_definitions(ra2_host_objs PRIVATE RA2_NATIVE_GAME=1)

enable_testing()
include(ra2/ra2.cmake)

# Yuri's Revenge (yr/yr.cmake: yr-native, from the pinned ra2-decomp tree in vendor/ra2-decomp) and the combined app
# (yr/combined.cmake: Red Alert 2 from the rebuild and Yuri's Revenge behind one thin host). From redalert2-decomp's
# native/CMakeLists.txt, which defined the names below for them.
option(RA2_NATIVE_YR "Also build yr-native, Yuri's Revenge from the pinned ra2-decomp tree (vendor/ra2-decomp)" OFF)
option(RA2_NATIVE_COMBINED "Also build the combined app: Red Alert 2 and Yuri's Revenge in one (needs RA2_NATIVE_YR)" OFF)
if(RA2_NATIVE_COMBINED AND NOT RA2_NATIVE_YR)
  message(FATAL_ERROR "RA2_NATIVE_COMBINED needs RA2_NATIVE_YR=ON")
endif()
if(RA2_NATIVE_YR)
  # The VC6 dialect on clang/arm64 for the YR units (port/include/ra2port/prelude.hpp explains each choice; the Red
  # Alert 2 units take theirs from ra2/tools/ra2_probe.py).
  add_library(ra2_dialect INTERFACE)
  target_compile_options(ra2_dialect INTERFACE
    "$<$<COMPILE_LANGUAGE:CXX>:-fms-extensions;-fms-compatibility;-fdelayed-template-parsing>"
    "$<$<COMPILE_LANGUAGE:CXX>:SHELL:-Xclang -fno-wchar>" "$<$<COMPILE_LANGUAGE:CXX>:-fshort-wchar>"
    "$<$<COMPILE_LANGUAGE:CXX>:-fwrapv;-fno-strict-aliasing>"
    "$<$<COMPILE_LANGUAGE:CXX>:-fno-delete-null-pointer-checks>"
    "$<$<COMPILE_LANGUAGE:CXX>:-mms-bitfields;-Wno-incompatible-ms-struct>"
    "$<$<COMPILE_LANGUAGE:CXX>:-fwritable-strings>"
    "$<$<COMPILE_LANGUAGE:CXX>:-frounding-math>"
    "$<$<COMPILE_LANGUAGE:CXX>:-Wno-error=address-of-temporary;-Wno-register;-Wno-c++11-narrowing;-w>"
    "$<$<COMPILE_LANGUAGE:CXX>:SHELL:-include ${CMAKE_CURRENT_SOURCE_DIR}/port/include/ra2port/prelude.hpp>")
  # The original calls a destructor by hand and keeps using the object (UnitClass::~UnitClass and Save call
  # ElectricBolt->~EBolt(), and the bolt stays in EBoltArray). clang 23 drops a destructor's stores to its own object
  # (-flifetime-dse, on by default; mingw's clang 23.1.4 too), so ~EBolt no longer cleared Owner and the next frame
  # called Fire_Coord through the freed unit (yr-native-campaign-won-sov07 on the Linux build, SIGSEGV at 0 in
  # EBolt::FUN_004C2830). Keep those stores where the compiler has the flag (the YR units; the RA2 units take
  # theirs from ra2/tools/ra2_probe.py).
  include(CheckCXXCompilerFlag)
  check_cxx_compiler_flag(-fno-lifetime-dse RA2_HAS_NO_LIFETIME_DSE)
  if(RA2_HAS_NO_LIFETIME_DSE)
    target_compile_options(ra2_dialect INTERFACE "$<$<COMPILE_LANGUAGE:CXX>:-fno-lifetime-dse>")
  endif()
  if(RA2_LINUX)
    # The ELF/Linux lane's flags (ra2/tools/ra2_probe.py --target android): the VC6 dialect on mingw-w64 headers and
    # glibc (platform/linux/dialect_linux.hpp, also read on Android/bionic), before the prelude, and a function that
    # falls off its end returns without a trap.
    target_compile_options(ra2_dialect BEFORE INTERFACE
      "$<$<COMPILE_LANGUAGE:CXX>:SHELL:-include ${CMAKE_CURRENT_SOURCE_DIR}/platform/linux/dialect_linux.hpp>")
    target_compile_options(ra2_dialect INTERFACE "$<$<COMPILE_LANGUAGE:CXX>:-fno-strict-return>")
    # Android (lane A1): char signed as the game expects (unsigned on Linux arm64),
    # char16_t and char32_t keywords for the NDK's libc++.
    target_compile_options(ra2_dialect INTERFACE "$<$<COMPILE_LANGUAGE:CXX>:-fsigned-char;-fms-compatibility-version=19>")
  endif()
  # What link_closure.py counts as system on Android (cmake/linux.cmake: no frameworks; the SDL3 the build links).
  set(ra2_closure_frameworks "")
  set(RA2_NATIVE_CLOSURE_SYSTEM_LIBS ${RA2_LINUX_SYSTEM_LIBS})
  set(ra2_host_frameworks "")
  if(RA2_LINUX)
    set(ra2_host_frameworks -lz)
  endif()
  set(ra2_original_layouts_target --target android "--cxx=${CMAKE_CXX_COMPILER}"
      "--driver-arg=--target=${CMAKE_CXX_COMPILER_TARGET}" "--driver-arg=--sysroot=${CMAKE_SYSROOT}")
  # The YR checks read the same installation as the Red Alert 2 checks (Red Alert 2 with Yuri's Revenge installed).
  set(RA2_NATIVE_YR_DATA_DIR "${RB_DATA_DIR}" CACHE PATH "Installed RA2 + Yuri's Revenge folder for the YR checks (read only)")
  set(RA2_NATIVE_CENSUS_GAME_EXE "${RB_GAME_EXE}")
  include(yr/yr.cmake)
endif()

# Hygiene (no device, no game): the vendored files equal their PIN list, no game data or oversized file is
# tracked, every own source keeps its SPDX line, THIRD_PARTY.md names each vendor folder.
add_test(NAME repo-hygiene COMMAND "${Python3_EXECUTABLE}" -B "${CMAKE_CURRENT_SOURCE_DIR}/tools/check_tree.py")
set_tests_properties(repo-hygiene PROPERTIES LABELS "ra2-quick;static")
# Lane P42: the generated CMake lists and #line paths with a Windows host's spellings, under this cmake -P.
add_test(NAME host-paths COMMAND "${Python3_EXECUTABLE}" -B "${CMAKE_CURRENT_SOURCE_DIR}/tests/host_paths.py"
         --cmake "${CMAKE_COMMAND}")
set_tests_properties(host-paths PROPERTIES LABELS "ra2-quick;static")
# Lane P73: ra2/tools/ra2_mapinfo.py's trigger event/action numbers, as the two executables' jump tables give them.
add_test(NAME mapinfo-tables COMMAND "${Python3_EXECUTABLE}" -B "${CMAKE_CURRENT_SOURCE_DIR}/tests/mapinfo_tables.py")
set_tests_properties(mapinfo-tables PROPERTIES LABELS "ra2-quick;static")
# Lane P75: ra2/tools/ra2_commander.py's select() aims at where units are now and checks the selection (YR Soviet 7's
# 35-unit team of one).
add_test(NAME commander-select COMMAND "${Python3_EXECUTABLE}" -B "${CMAKE_CURRENT_SOURCE_DIR}/tests/commander_select.py")
set_tests_properties(commander-select PROPERTIES LABELS "ra2-quick;static")
# Lane P75: place_legal aims by the footprint YR's step server reports (Allied 4's 2x2 robot control centre never placed).
add_test(NAME commander-place COMMAND "${Python3_EXECUTABLE}" -B "${CMAKE_CURRENT_SOURCE_DIR}/tests/commander_place.py")
set_tests_properties(commander-place PROPERTIES LABELS "ra2-quick;static")
# Mod import (platform/sdl/mod_import.cpp): a .zip and a RAR4 and RAR5 .rar put in a Mods folder
# come out as folders, names kept inside it, links skipped (tests/mod_import.py; mod-import-check is built by the first
# test).
if(RA2_LINUX)
  add_executable(mod-import-check EXCLUDE_FROM_ALL tests/mod_import_check.cpp platform/sdl/mod_import.cpp
                 ${ra2_libarchive_sources})
  target_link_libraries(mod-import-check PRIVATE z)
  add_test(NAME mod-import-build COMMAND "${CMAKE_COMMAND}" --build "${CMAKE_BINARY_DIR}" --target mod-import-check)
  set_tests_properties(mod-import-build PROPERTIES FIXTURES_SETUP mod_import LABELS "ra2-quick;static")
  add_test(NAME mod-import COMMAND "${Python3_EXECUTABLE}" -B "${CMAKE_CURRENT_SOURCE_DIR}/tests/mod_import.py"
           "$<TARGET_FILE:mod-import-check>")
  set_tests_properties(mod-import PROPERTIES FIXTURES_REQUIRED mod_import SKIP_RETURN_CODE 77 LABELS "ra2-quick;static")
endif()
