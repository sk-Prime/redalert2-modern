<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

# Packaging the Android APK

This repo builds for Android only. Two scripts in this folder package a build:

- `notices.sh <folder> [<SDL3 licence file>]` writes the licence and source notices every release
  artifact carries into one folder: this repository's `LICENSE` (GPL-3.0), the vendored trees'
  licences, the launcher fonts' OFL texts, SDL3's licence (when given), `THIRD_PARTY.md`, `SOURCE.txt`
  (the exact commits) and the release `README.txt` (the disclaimer and the player guide:
  `release/README.txt` + `docs/PLAYING.md`). `./build.sh android` calls it to fill the APK's
  `assets/licenses`; `make_release_android.sh` checks every file is there.
- `make_release_android.sh [--no-build] [--allow-dirty] [--game-exe <game.exe>] [--yr-exe <gamemd.exe>]`
  is the binary release: it builds both games (`./build.sh android`), re-signs the APK with the release
  key and writes `dist/RA2-android-arm64.apk` plus `SHA256SUMS-android.txt`. It needs what
  `build.sh android` needs (`docs/ANDROID.md`) and the release key, which is never in the repository:

  - `RA2_ANDROID_KEYSTORE` — the PKCS#12 keystore (alias `ra2`)
  - `RA2_ANDROID_KEYSTORE_PASS` — a file holding its password
  - `RA2_ANDROID_CERT_SHA256` — optional; the SHA-256 of your key's certificate (the default is the
    upstream release key's, and the script refuses any other key)

  It refuses a debuggable app, another package name, ABI or version, libraries not laid out for 16 KB
  pages, missing notices and any game data in the APK. Android installs an update only over an app
  signed with the same key, so a self-built (debug-signed) app has to be uninstalled before the release
  installs, and the other way round.

The app icon in `icon/` (`ra2.png`, with the pre-generated `mipmap-*/ic_launcher.png` densities that
`build.sh android` copies into the APK) contains no artwork taken from the game or from Electronic Arts.
