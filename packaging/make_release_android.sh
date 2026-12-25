#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds the Android binary release into dist/:
#
#   RA2-android-arm64.apk         both games (arm64-v8a, Android 9+), signed with the release key; licenses/ in its assets
#   RA2-alone-android-arm64.apk   with --ra2: Red Alert 2 alone, likewise
#   SHA256SUMS-android.txt        the SHA-256 of the APK (SHA256SUMS-ra2-android.txt with --ra2)
#
#   packaging/make_release_android.sh [--ra2] [--no-build] [--allow-dirty] [--game-exe <game.exe>] [--yr-exe <gamemd.exe>]
#
# Runs on a macOS or Linux host. Needs what build.sh android needs (docs/ANDROID.md) and the release key,
# which is never in the repository:
#
#   RA2_ANDROID_KEYSTORE        the PKCS#12 keystore (alias ra2)
#   RA2_ANDROID_KEYSTORE_PASS   a file holding its password
#
# Android installs an update only over an app signed with the same key, so the script refuses any key but the release's
# (cert_sha256 below; a fork that signs its own builds names its own in RA2_ANDROID_CERT_SHA256). It also refuses a debuggable app,
# another package name, ABI or version, libraries not laid out for 16 KB pages, missing notices and any game data, as
# the other release scripts do.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

build=1 allow_dirty=0 ra2_only=0 game_exe="" yr_exe=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --ra2) ra2_only=1; shift ;;
    --no-build) build=0; shift ;;
    --allow-dirty) allow_dirty=1; shift ;;
    --game-exe) game_exe=$2; shift 2 ;;
    --yr-exe) yr_exe=$2; shift 2 ;;
    *) sed -n '3,16p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 64 ;;
  esac
done
say() { echo "make_release_android: $*"; }
die() { echo "make_release_android: $*" >&2; exit 1; }

cert_sha256="${RA2_ANDROID_CERT_SHA256:-7356eeb6d4f07c86e9d64b80116f0f80bc8e1b651e636a325bb8db1cc2d57293}"
keystore="${RA2_ANDROID_KEYSTORE:-}" keypass="${RA2_ANDROID_KEYSTORE_PASS:-}"
[[ -f "$keystore" ]] || die "no release key: set RA2_ANDROID_KEYSTORE to the keystore"
[[ -f "$keypass" ]] || die "no key password: set RA2_ANDROID_KEYSTORE_PASS to the file that holds it"
if [[ -n "$(git status --porcelain --untracked-files=no)" ]]; then
  [[ $allow_dirty == 1 ]] || die "the working tree has uncommitted changes: commit them first (or --allow-dirty for a trial)"
  say "WARNING: uncommitted changes; SOURCE.txt says so and this is not a release build"
fi
for exe in "$game_exe" "$yr_exe"; do
  [[ -z "$exe" || -f "$exe" ]] || die "no file at $exe"
done

sdk="${ANDROID_HOME:-}"
if [[ -z "$sdk" || ! -d "$sdk" ]]; then
  sdk=""
  for c in "$HOME/Library/Android/sdk" "$HOME/Android/Sdk"; do
    [[ -d "$c" ]] && { sdk="$c"; break; }
  done
fi
[[ -n "$sdk" ]] || die "no Android SDK (set ANDROID_HOME, or install one at ~/Library/Android/sdk or ~/Android/Sdk)"
tools=$(ls -d "$sdk"/build-tools/* 2>/dev/null | sort -V | tail -1 || true)
[[ -x "$tools/apksigner" && -x "$tools/zipalign" && -x "$tools/aapt2" ]] || die "no Android build tools under $sdk (set ANDROID_HOME)"
ndk="${ANDROID_NDK_HOME:-}"
if [[ -z "$ndk" ]]; then ndk=$(ls -d "$sdk"/ndk/* 2>/dev/null | sort -V | tail -1 || true); fi
readelf=$(ls "$ndk"/toolchains/llvm/prebuilt/*/bin/llvm-readelf 2>/dev/null | head -1 || true)
[[ -x "$readelf" ]] || die "no Android NDK (set ANDROID_NDK_HOME)"

if [[ $ra2_only == 1 ]]; then
  b="${RA2_RELEASE_BUILD:-build/release}/android"
  build_args=(android --ra2)
  apk="$b/RA2.apk"
  out_apk="RA2-alone-android-arm64.apk"
  sums_file="SHA256SUMS-ra2-android.txt"
  expect_libs="libc++_shared.so libmain.so "
else
  b="${RA2_RELEASE_BUILD:-build/release}/android-one"
  build_args=(android)
  apk="$b/RA2YR.apk"
  out_apk="RA2-android-arm64.apk"
  sums_file="SHA256SUMS-android.txt"
  expect_libs="libSDL3.so libc++_shared.so libmain.so libra2-engine.so libyr-engine.so "
fi
if [[ $build == 1 ]]; then RA2_BUILD_DIR="$b" ./build.sh "${build_args[@]}"; fi
[[ -f "$apk" ]] || die "$apk is missing: build it (without --no-build)"

stage=$(mktemp -d "${TMPDIR:-/tmp}/ra2-release-android.XXXXXX")
trap 'rm -rf "$stage"' EXIT
mkdir -p dist
out="$stage/$out_apk"

# ---- the release signature, in place of the local build's debug key ---------------------------------------------
"$tools/zipalign" -P 16 -f 4 "$apk" "$stage/aligned.apk"
"$tools/apksigner" sign --ks "$keystore" --ks-type PKCS12 --ks-key-alias ra2 --ks-pass "file:$keypass" \
  --v4-signing-enabled false --out "$out" "$stage/aligned.apk"
certs=$("$tools/apksigner" verify --print-certs "$out") || die "the APK's signature does not verify"
found=$(sed -n 's/.*certificate SHA-256 digest: *\([0-9a-f]*\).*/\1/p' <<<"$certs" | sort -u)
[[ "$found" == "$cert_sha256" ]] || die "signed with $found, not the release key $cert_sha256: players could not update"

# ---- what the app says it is ------------------------------------------------------------------------------------
version=$(sed -n 's/^project(redalert2_modern VERSION \([0-9.]*\).*/\1/p' CMakeLists.txt)
badging=$("$tools/aapt2" dump badging "$out")
grep -q "^package: name='io.github.ra2native.RA2' .*versionName='$version'" <<<"$badging" ||
  die "not io.github.ra2native.RA2 $version: $(head -1 <<<"$badging")"
grep -q "^native-code: 'arm64-v8a'\$" <<<"$badging" || die "not arm64-v8a alone: $(grep '^native-code' <<<"$badging")"
if grep -q '^application-debuggable' <<<"$badging"; then die "the app is debuggable"; fi

# ---- its files ---------------------------------------------------------------------------------------------------
mkdir "$stage/x"
unzip -q "$out" -d "$stage/x"
libs="$stage/x/lib/arm64-v8a"
[[ "$(ls "$libs" | LC_ALL=C sort | tr '\n' ' ')" == "$expect_libs" ]] ||
  die "unexpected libraries: $(ls "$libs")"
for f in "$libs"/*.so; do
  "$readelf" -lW "$f" | awk '$1 == "LOAD" { n++; if ($NF != "0x4000" && $NF != "0x10000") bad = 1 } END { exit !(n && !bad) }' ||
    die "$(basename "$f") is not laid out for 16 KB pages"
done
for f in LICENSE ra2-rebuild-LICENSE.md ra2-decomp-COPYING.md ra2-decomp-LICENSE tibsun-LICENSE.md THIRD_PARTY.md \
         SOURCE.txt README.txt Oxanium-OFL.txt IBMPlex-OFL.txt SDL3-LICENSE.txt libarchive-COPYING.txt android-ndk-NOTICE.txt; do
  [[ -s "$stage/x/assets/licenses/$f" ]] || die "licenses/$f is missing from the APK's assets"
done
grep -q "redalert2-modern  $(git rev-parse HEAD)" "$stage/x/assets/licenses/SOURCE.txt" ||
  die "SOURCE.txt names another commit: rebuild (without --no-build)"

# Game data: tools/check_tree.py's lists, as the other release scripts.
bad=$(python3 -I - tools/check_tree.py "$stage/x" <<'PY'
import ast, os, sys
names = {}
for n in ast.parse(open(sys.argv[1]).read()).body:
    if isinstance(n, ast.Assign) and getattr(n.targets[0], "id", "") in ("GAME_EXTENSIONS", "GAME_NAMES"):
        names[n.targets[0].id] = set(ast.literal_eval(n.value))
if len(names) != 2 or sum(map(len, names.values())) <= 20:
    sys.exit("could not read the game file lists")
every = set().union(*names.values())
for folder, _, files in os.walk(sys.argv[2]):
    for f in files:
        low, path = f.lower(), os.path.join(folder, f)
        if low in every or any(e.startswith(".") and low.endswith(e) for e in every) or os.path.getsize(path) > 32 << 20:
            print(os.path.relpath(path, sys.argv[2]))
PY
) || die "the game data check did not run"
[[ -z "$bad" ]] || die "game data, or a file over 32 MB, in the APK: $bad"
for exe in "$game_exe" "$yr_exe"; do
  [[ -n "$exe" ]] || continue
  python3 -I tools/check_tree.py --game-exe "$exe" --scan "$libs"/*.so >/dev/null ||
    { python3 -I tools/check_tree.py --game-exe "$exe" --scan "$libs"/*.so | grep -v '^ok' >&2; die "the scan against $(basename "$exe") failed"; }
  say "scan: none of $(basename "$exe")'s sampled code/resource pieces in the libraries"
done

/bin/cp -f "$out" "dist/$out_apk"
(cd dist && { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$out_apk"; else shasum -a 256 "$out_apk"; fi; } > "$sums_file")
say "Wrote dist/$out_apk ($(du -h "dist/$out_apk" | cut -f1 | tr -d ' ')), RA2 $version"
