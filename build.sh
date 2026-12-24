#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# One command, for Android (the target this repo builds; see docs/ANDROID.md):
#
#   ./build.sh android                both games for Android (arm64):            build/android-one/RA2YR.apk
#   ./build.sh android --ra2          Red Alert 2 for Android (arm64):           build/android/RA2.apk
#
# It configures its own build folder (Release), builds the game, packages it and prints the result's path.
# Rerunning only rebuilds what changed. Extra arguments after the platform go to CMake's configure step;
# RA2_BUILD_DIR picks another build folder. Nothing is downloaded or installed, and no game file is read or
# bundled: the apps ask for the player's installed game at run time.
#
# Prerequisites (the build host may be macOS or Linux; the target is Android arm64 only):
# CMake 3.24+, Ninja and Python 3 on PATH; the Android SDK (ANDROID_HOME, else ~/Library/Android/sdk or
# ~/Android/Sdk) with an NDK (ANDROID_NDK_HOME, default the newest under the SDK's ndk/); a JDK 17 or later
# (JAVA_HOME, default Android Studio's on the Mac, else the home of the java on PATH) and Gradle 9
# (RA2_GRADLE, default gradle on PATH or toolchains/gradle-*/); Gradle fetches the Android Gradle Plugin
# from Google's Maven repository on its first run. For every build the llvm-mingw 20261020 release extracted
# (its Win32 headers are read at build time, never copied): RA2_LLVM_MINGW=<folder>, or extracted under
# toolchains/ (the macOS release on a Mac host, the Ubuntu release on a Linux host); and the SDL 3.4.2 source:
# RA2_SDL_SOURCE=<folder>, or toolchains/SDL3-3.4.2.tar.gz (SHA-256 checked) or an extracted
# toolchains/SDL3-3.4.2/.
set -euo pipefail
root=$(cd "$(dirname "$0")" && pwd)
cd "$root"
LLVM_MINGW_RELEASE=llvm-mingw-20261020-ucrt-macos-universal
SDL_VERSION=3.4.2
SDL_SHA256=ef39a2e3f9a8a78296c40da701967dd1b0d0d6e267e483863ce70f8a03b4050c

die() { echo "build.sh: $*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "$1 not found: $2"; }

# A folder as the native tools read it.
native_dir() { (cd "$1" && pwd); }

common_checks() {
  need cmake "install CMake 3.24 or later and put it on PATH"
  need ninja "install Ninja and put it on PATH"
  need python3 "put Python 3 on PATH"
}

llvm_mingw() {
  local d="${RA2_LLVM_MINGW:-}" release="$LLVM_MINGW_RELEASE"
  case "$(uname -s)" in
    Darwin) release="$LLVM_MINGW_RELEASE" ;;
    Linux) release=llvm-mingw-20261020-ucrt-ubuntu-22.04-x86_64 ;;
    *) die "the Android build host must be macOS or Linux" ;;
  esac
  if [[ -z "$d" ]]; then
    d=$(ls -d toolchains/llvm-mingw-*/"$release" toolchains/"$release" 2>/dev/null | head -1 || true)
  fi
  [[ -n "$d" && -d "$d/generic-w64-mingw32/include" ]] || die "llvm-mingw not found: extract $release (github.com/mstorsjo/llvm-mingw, release 20261020) and set RA2_LLVM_MINGW to its folder"
  native_dir "$d"
}

sdl_source() {
  local d="${RA2_SDL_SOURCE:-toolchains/SDL3-$SDL_VERSION}"
  if [[ ! -f "$d/CMakeLists.txt" ]]; then
    local tarball="toolchains/SDL3-$SDL_VERSION.tar.gz"
    [[ -f "$tarball" ]] || die "no SDL $SDL_VERSION source: put SDL3-$SDL_VERSION.tar.gz (SHA-256 $SDL_SHA256, from libsdl.org) in toolchains/ or set RA2_SDL_SOURCE"
    [[ "$( { if command -v shasum >/dev/null 2>&1; then shasum -a 256 "$tarball"; else sha256sum "$tarball"; fi; } | awk '{print $1}')" == "$SDL_SHA256" ]] || die "$tarball is not SDL $SDL_VERSION (SHA-256 differs)"
    tar -xzf "$tarball" -C toolchains
  fi
  native_dir "$d"
}

# The combined app's launcher assets (lane P106: fonts and stb_truetype.h) are vendored (vendor/launcher-assets);
# RA2_LAUNCHER_ASSETS may name another folder with the same pinned files (yr/combined.cmake checks them).
launcher_opts=()
if [[ -n "${RA2_LAUNCHER_ASSETS:-}" ]]; then launcher_opts=(-DRA2_LAUNCHER_ASSETS="$(native_dir "$RA2_LAUNCHER_ASSETS")"); fi

# Android (lane A1): the game built with CMake and the NDK as libmain.so (the Linux build's sources on bionic, arm64),
# then the app around it with Gradle (android/: SDL's Java activity, read from the SDL source).
build_android() {
  common_checks
  local one=1
  if [[ "${1:-}" == --ra2 ]]; then one=0; shift; fi
  local sdk="${ANDROID_HOME:-}"
  if [[ -z "$sdk" || ! -d "$sdk" ]]; then
    sdk=""
    for c in "$HOME/Library/Android/sdk" "$HOME/Android/Sdk"; do
      [[ -d "$c" ]] && { sdk="$c"; break; }
    done
  fi
  [[ -n "$sdk" ]] || die "no Android SDK (set ANDROID_HOME, or install one at ~/Library/Android/sdk or ~/Android/Sdk)"
  local ndk="${ANDROID_NDK_HOME:-}"
  if [[ -z "$ndk" ]]; then ndk=$(ls -d "$sdk"/ndk/* 2>/dev/null | sort -V | tail -1 || true); fi
  [[ -f "$ndk/build/cmake/android.toolchain.cmake" ]] || die "no Android NDK (install one with Android Studio's SDK Manager, or set ANDROID_NDK_HOME)"
  local java="${JAVA_HOME:-}"
  for j in "$HOME/Applications/Android Studio.app/Contents/jbr/Contents/Home" "/Applications/Android Studio.app/Contents/jbr/Contents/Home"; do
    [[ -n "$java" || ! -x "$j/bin/java" ]] || java="$j"
  done
  if [[ -z "$java" ]] && command -v java >/dev/null 2>&1; then
    local javabin; javabin=$(readlink -f "$(command -v java)" 2>/dev/null || command -v java)
    java=$(dirname "$(dirname "$javabin")")
    [[ -x "$java/bin/java" ]] || java=""
  fi
  [[ -n "$java" ]] || die "no JDK: set JAVA_HOME (Android Studio's own, Contents/jbr/Contents/Home, will do)"
  local gradle="${RA2_GRADLE:-}"
  if [[ -z "$gradle" ]]; then
    if command -v gradle >/dev/null 2>&1; then gradle=gradle
    else gradle=$(ls -d toolchains/gradle-9*/bin/gradle 2>/dev/null | sort -V | tail -1 || true); fi
  fi
  [[ -n "$gradle" ]] || die "no Gradle 9: put it on PATH, set RA2_GRADLE, or extract gradle-9.x-bin.zip (services.gradle.org) under toolchains/"
  local mingw; mingw=$(llvm_mingw)
  local sdl; sdl=$(sdl_source)
  local b api="${RA2_ANDROID_API:-28}" name target
  local -a game_args=()
  if [[ $one == 1 ]]; then
    # Both games (lane A1, as linux-one): the thin host libmain.so with the launcher, the engines libra2-engine.so and
    # libyr-engine.so it loads, and the one libSDL3.so the three share.
    b="${RA2_BUILD_DIR:-build/android-one}" name=RA2YR target=ra2yr-native
    game_args=(-DRA2_NATIVE_YR=ON -DRA2_NATIVE_COMBINED=ON)
  else
    b="${RA2_BUILD_DIR:-build/android}" name=RA2 target=ra2-native
  fi
  RA2_LLVM_MINGW="$mingw" cmake -S . -B "$b" -G Ninja -DCMAKE_TOOLCHAIN_FILE="$ndk/build/cmake/android.toolchain.cmake" \
        -DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM="android-$api" -DANDROID_STL=c++_shared -DCMAKE_BUILD_TYPE=Release \
        -DRA2_SDL_SOURCE="$sdl" -DRA2_LLVM_MINGW="$mingw" ${game_args[@]+"${game_args[@]}"} "$@"
  RA2_LLVM_MINGW="$mingw" cmake --build "$b" --target "$target"
  # The app's libraries: the game (its debug information left out; its symbols kept, for crash reports) and the
  # NDK's libc++. The launcher icon: the pre-generated densities in packaging/icon/mipmap-*/ (from
  # packaging/icon/ra2.png; no image in android/).
  local tc; tc=$(ls -d "$ndk"/toolchains/llvm/prebuilt/* | head -1)
  local libs="$b/apk-libs/arm64-v8a" res="$b/apk-res"
  rm -rf "$libs"
  mkdir -p "$libs"
  "$tc/bin/llvm-strip" --strip-debug -o "$libs/libmain.so" "$b/libmain.so"
  if [[ $one == 1 ]]; then
    "$tc/bin/llvm-strip" --strip-debug -o "$libs/libra2-engine.so" "$b/libra2-engine.so"
    "$tc/bin/llvm-strip" --strip-debug -o "$libs/libyr-engine.so" "$b/libyr-engine.so"
    "$tc/bin/llvm-strip" --strip-unneeded -o "$libs/libSDL3.so" "$b/sdl3/libSDL3.so"
  fi
  "$tc/bin/llvm-strip" --strip-unneeded -o "$libs/libc++_shared.so" "$tc/sysroot/usr/lib/aarch64-linux-android/libc++_shared.so"
  rm -rf "$res"
  mkdir -p "$res"
  cp -R packaging/icon/mipmap-mdpi packaging/icon/mipmap-hdpi packaging/icon/mipmap-xhdpi \
        packaging/icon/mipmap-xxhdpi packaging/icon/mipmap-xxxhdpi "$res/"
  # The licence and source notices, in the app's assets, with the NDK's own (its libc++ ships in the app).
  rm -rf "$b/apk-assets"
  sh packaging/notices.sh "$b/apk-assets/licenses" "$sdl/LICENSE.txt"
  cat "$ndk/NOTICE.toolchain" "$ndk/NOTICE" > "$b/apk-assets/licenses/android-ndk-NOTICE.txt"
  local version; version=$(sed -n 's/^project(redalert2_modern VERSION \([0-9.]*\).*/\1/p' CMakeLists.txt)
  (cd android && JAVA_HOME="$java" ANDROID_HOME="$sdk" "$gradle" --quiet assembleRelease \
      "-Pra2.nativeLibs=$root/$b/apk-libs" "-Pra2.res=$root/$b/apk-res" "-Pra2.assets=$root/$b/apk-assets" "-Pra2.sdlSource=$sdl" "-Pra2.versionName=$version")
  cp android/app/build/outputs/apk/release/app-release.apk "$b/$name.apk"
  echo "Built: $b/$name.apk"
}

what="${1:-}"
if [[ $# -gt 0 ]]; then shift; fi
case "$what" in
  android) build_android "$@" ;;
  *) echo "usage: $0 android [--ra2]" >&2; exit 64 ;;
esac
