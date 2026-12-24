<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

# redalert2-modern — Android

Red Alert 2 and Yuri's Revenge as a native Android app (arm64, Android 9 and later), built from the
**rebuild tree** of redalert2-decomp: C++ reconstructed from the base Red Alert 2 executable (1.006) and
checked there against it function by function, here compiled by the NDK's clang for arm64-v8a on an SDL3
platform layer. No emulation, Wine or original code runs. This repo builds for Android only;
there are no Mac, iPhone/iPad, Windows or desktop-Linux builds in it.

**You need your own copy of the game.** Nothing of the game is in this repository or in the APK it builds:
no executables, mix files, movies, maps, tables or saves. The app opens with a launcher (Red Alert 2 or
Yuri's Revenge, import the game folder, an option to skip it next time) that asks for your installed Red
Alert 2 folder the first time (Android's folder picker; the files are copied once into the app's storage)
and reads the game's files and the data the original executables store from your own `game.exe` (and
`gamemd.exe` for Yuri's Revenge) at run time. Supported `game.exe` builds are listed in
`port/include/ra2port/game_builds.hpp` (the base 1.006 executable of 4,485,392 bytes, and copies whose
data is unchanged, such as the signed 4,489,184-byte no-CD build). The CD check is skipped.

**Playing it:** see [docs/PLAYING.md](docs/PLAYING.md). **Building the APK:** see
[docs/ANDROID.md](docs/ANDROID.md).

## What is here

| Path | What |
| --- | --- |
| `vendor/ra2-rebuild/` | the rebuild's `src/` and `include/` at a pinned commit of redalert2-decomp, unchanged, with its `LICENSE.md`, `adopted.csv` (per-file origin), `symbols.tsv` (names and addresses) and `PIN` (commit and SHA-256 of every file) |
| `ra2/` | the Red Alert 2 build on that tree: the generator (`tools/ra2_units.py`), the clang fixups (`fixups.json`, each with its VC6 meaning), native glue for what the rebuild carries neither exact nor as a draft (`glue/`), data binding, the checks (`tests/`) and `ra2.cmake` |
| `port/` | the platform seams: Win32, DirectDraw, DirectSound, Winsock, OLE and the VC6 C runtime the game imports, on POSIX and SDL3 |
| `platform/` | the SDL host (window, input, touch, the first-run setup, the combined app's launcher `platform/sdl/launcher.cpp`, the Enhancements page) and the Android host (`platform/android/`: app folders, the folder picker, the device report). `platform/linux/dialect_linux.hpp` is the VC6-dialect header the Android build force-includes (Android is the ELF/Linux lane on bionic) |
| `vendor/launcher-assets/` | the combined app's launcher fonts (Oxanium, IBM Plex; SIL OFL 1.1, their licences beside them) and `stb_truetype.h`, unchanged, with a `PIN` (upstream URLs at pinned commits, the SHA-256 of every file; `tools/fetch_launcher_assets.sh`) |
| `vendor/ra2-decomp/`, `vendor/tibsun/` | the Yuri's Revenge tree (gibbo101/ra2-decomp) and the TibSun headers it falls back on, at pinned commits, unchanged, each with its `PIN` (`tools/update_yr_vendor.sh`) |
| `yr/` | the Yuri's Revenge port on that tree (`yr.cmake`: generated units, `fixups.json`, `glue/`, data binding, `tests/`), which uses none of Red Alert 2's game code, and the combined app (`combined.cmake`, `combined/`: both games behind one thin host, a toggle in each main menu) |
| `android/` | the Gradle project that only packages the libraries CMake built (`libmain.so`, `libra2-engine.so`, `libyr-engine.so`, `libSDL3.so`): SDL's Java activity and `RA2Activity` (the folder picker) |
| `cmake/` | `linux.cmake`: the ELF lane Android uses (link shape, the COFF-spelling copies of assembler-label sources, system zlib) |
| `tools/` | link closure, data binding and layout tools, `update_rebuild.sh` (re-vendor), `check_tree.py` (hygiene) |
| `tests/` | the feature tests (scripted input through the real menus) |
| `packaging/` | the Android release signing (`make_release_android.sh`), the notices (`notices.sh`), the app icon (`icon/`) |
| `docs/ANDROID.md` | how the Android build fits together, and its files on the device |

Where everything came from, and the licences: `THIRD_PARTY.md`.

Internal names in the Red Alert 2 build keep an `rb`/`RB_` prefix (CMake variables and options such as
`RB_DATA_DIR`): it means "built from the rebuild tree". Targets use `ra2-` (`ra2-native`), as Yuri's Revenge uses `yr-`.

Note on names: `RA2_LINUX` in the CMake files does **not** mean a desktop Linux build. Android (arm64-v8a,
bionic) is the same ELF lane (`port/src/os_linux.cpp`, `platform/linux/dialect_linux.hpp`,
`cmake/linux.cmake`, `tools/link_closure.py --target linux --android`), and those files are load-bearing
for the APK. There is no x86_64 Linux, macOS, iOS or Windows target in this repo: CMake refuses to
configure without the Android NDK toolchain.

## Building the APK

On a macOS or Linux host with the Android SDK (with an NDK), a JDK 17 or later, Gradle 9, CMake 3.24 or
later, Ninja and Python 3 (details: `docs/ANDROID.md`; the script downloads and installs nothing):

| Command | Result |
| --- | --- |
| `./build.sh android` | `build/android-one/RA2YR.apk`: both games (Red Alert 2 + Yuri's Revenge) in one app, for arm64 Android 9 and later |
| `./build.sh android --ra2` | `build/android/RA2.apk`: Red Alert 2 alone |
| `packaging/make_release_android.sh` | `dist/RA2-android-arm64.apk` and its SHA-256 sum, signed with the release key (kept outside the repository; the script refuses any other) |

Prerequisites in detail:

- The Android SDK and an NDK: `ANDROID_HOME` (else `~/Library/Android/sdk` or `~/Android/Sdk`) and
  `ANDROID_NDK_HOME` (else the newest NDK under the SDK). A local `./build.sh android` build is signed
  with the debug key.
- A JDK 17 or later (`JAVA_HOME`, else Android Studio's on the Mac, else the `java` on PATH) and Gradle 9
  (`RA2_GRADLE`, else `gradle` on PATH or `toolchains/gradle-9*/`). Gradle downloads the Android Gradle
  Plugin from Google's Maven repository the first time.
- The llvm-mingw 20261020 release extracted (macOS universal on a Mac host, Ubuntu on a Linux host), at
  `RA2_LLVM_MINGW` or under `toolchains/`. The game's Win32 and DirectX headers come from it at build
  time; nothing of it is copied into the APK or linked.
- The SDL 3.4.2 source, at `RA2_SDL_SOURCE` or `toolchains/SDL3-3.4.2.tar.gz` (SHA-256 checked by
  `build.sh`). SDL is built from that source unchanged: statically into the RA2-only app's `libmain.so`,
  and as the one shared `libSDL3.so` beside `libmain.so`, `libra2-engine.so` and `libyr-engine.so` in the
  combined app.

Install and try it with `adb install build/android-one/RA2YR.apk`. The app asks for the game folder the
first time it starts and copies the needed files into its own storage (`docs/PLAYING.md` section 3,
`docs/ANDROID.md` "Files on the device").

### Release APK (signed)

`packaging/make_release_android.sh` builds both games, re-signs the APK with the release key and writes
`dist/RA2-android-arm64.apk` plus `SHA256SUMS-android.txt`. The key is never in the repository:

- `RA2_ANDROID_KEYSTORE` — the PKCS#12 keystore (alias `ra2`)
- `RA2_ANDROID_KEYSTORE_PASS` — a file holding its password
- `RA2_ANDROID_CERT_SHA256` — optional; the SHA-256 of your key's certificate. The default is the
  upstream release key's certificate, and the script refuses any other key. A fork that signs its own
  builds sets its own certificate's digest here.

Android installs an update only over an app signed with the same key: an app you built yourself has to be
uninstalled before the release installs, and the other way round. Uninstalling deletes the imported
files and the saves.

## Mods

A mod is a folder of game files read ahead of the installation. On Android, mods come in through the
launcher: **Import Mods…** opens the system's file picker for one or more `.zip` or `.rar` files and
copies them into the app's Mods folder. At its next start the game unpacks each into a folder of its name.
Choose one in Options → Enhancements → Mod. Each game has its own choice; its **Settings...** entry
opens the Mod settings page (the mod, its game mode and options for Yuri's Revenge, the map packs
`MapPacks/<name>`, each on or off). A new mod or map pack list restarts the app. A mod made for Ares
(Yuri's Revenge's engine extension, which this app doesn't include) breaks without it, so it isn't
offered. Each game lists only its own mods.

An optional `mod.ini` in the mod's folder:

```
[Mod]
Name=Shown on the Mod row
Description=Shown under the page
SkipStartup=yes            ; no logo, intro or "Loading" screen, as the mod's own launcher
Game=YR                    ; or RA2: the game it is for, when its files don't show it
[Renames]
RULESMD.INI=RULESXX.INI    ; a file the game asks for read by another name ('#' a digit: EXPANDMD##.MIX=EXPANDXX##.MIX)
[Sources]
RA2TS_L.BIK=expandxx01.mix ; a file inside a MIX taken from that archive first
[Game Modes]
Default=<mode>             ; a CnCNet client's modes and options are read from its own files; see port/src/mod_game_mode.cpp
```

## Checks

```
python3 tools/check_tree.py --game-exe <your game.exe>   # hygiene + no piece of the executable's code in the tree
```

`packaging/make_release_android.sh` additionally checks the APK it signs: package name and version,
arm64-v8a only, not debuggable, the exact library set laid out for 16 KB pages, every licence present,
and no game data (or any file over 32 MB) inside. The scripted played checks under `tests/`, `ra2/tests/`
and `yr/tests/` drive a host build of the game through its real menus; this Android-only repo builds no
host binary, so those checks are not runnable from an Android configure — they remain in the tree as the
record of the port's behaviour.

## History

The port began on 2026-11-23 as a trial on redalert2-decomp's `ports-on-rebuild` branch (lanes P1 to P11):
the native ports moved from the decompilation's `src/` tree onto its rebuild tree, checked frame for
frame against the src-based port that had been played until then. It moved to this repository at lane P11
and is now the port. This fork keeps only the Android lane (A1) of it: the Mac, iOS, Windows and desktop
Linux builds, their packaging and their release scripts were removed, and the SDL host layer was left
unchanged.

## Updating the rebuild

`tools/update_rebuild.sh <redalert2-decomp checkout> <commit>` re-vendors `vendor/ra2-rebuild` and rewrites
its `PIN`. Fixups that no longer match stop the configure; fix them, build the APK, and run
`tools/check_tree.py` before committing the new pin.

## Licence

GPL-3.0-or-later (`LICENSE`). The vendored rebuild keeps its own notices and `LICENSE.md` (the GPL plus
Electronic Arts' section 7 terms, which grant no right to EA's trademarks). Red Alert 2 is Electronic
Arts' game; this project is not affiliated with or endorsed by Electronic Arts.
