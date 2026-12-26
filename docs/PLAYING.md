# Playing RA2 on Android

<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

RA2 runs Red Alert 2 and Yuri's Revenge natively on Android (arm64, Android 9 or later). RA2 includes no
game data: it reads the files of a copy of the game you own, imported on first start. The release is a
**preview**: read the known issues at the end.

RA2 is an unofficial, fan-made port. It is not affiliated with, endorsed by, or sponsored by Electronic Arts Inc.
"Command & Conquer" and "Red Alert" are trademarks of Electronic Arts Inc.

## 1. Get a supported copy of the game

RA2 needs the files of the **Windows** version of Red Alert 2. Yuri's Revenge, the expansion, is optional. RA2 checks
the game's `game.exe`, and `gamemd.exe` for Yuri's Revenge, and accepts only the builds below. It reads their tables
and dialogs at fixed places, and any other build would give wrong data.

| Your copy | Status |
| --- | --- |
| **Steam**: *Command & Conquer: The Ultimate Collection* (Red Alert 2 and Yuri's Revenge) | supported |
| **EA app** (formerly Origin): *The Ultimate Collection* | works: checked on a real install (Red Alert 2 1.006 signed game.exe and Yuri's Revenge 1.001 gamemd.exe, both read like the retail builds) |
| **Retail CD**, English, patched to **1.006** (Yuri's Revenge: patched to **1.001**) | supported |
| Retail CD, English, **not patched** (1.000 or 1.001) | refused until you install the official 1.006 patch (next section) |
| *The First Decade* collection | not checked; probably refused |
| Retail CDs in other languages (German, French, Korean, Chinese, ...) | refused: their translated dialogs make a different build |
| The 2001 Mac version of Red Alert 2 | not usable: RA2 reads the Windows game's files |

Steam and the EA app install the game only on Windows. Copy the installed folder from a Windows PC to
your phone or tablet (by USB, cloud download, or however you move files to it; see section 3). The usual
install folders on that PC are:

- Steam: `C:\Program Files (x86)\Steam\steamapps\common\Command & Conquer Red Alert II`
- EA app: `C:\Program Files\EA Games\Command and Conquer Red Alert II` (older Origin installs: `C:\Program Files (x86)\Origin Games\Command and Conquer Red Alert II`)
- Retail CD: `C:\Westwood\RA2`, or the folder you chose at install

The folder you import is the one that holds `ra2.mix` and `game.exe`. If you have Yuri's Revenge, it also
holds `ra2md.mix` and `gamemd.exe`. Copy the **whole folder**: RA2 picks out the files it needs, including
`BINKW32.DLL` for the movies.

## 2. Disc copies: apply the 1.006 patch

A Red Alert 2 CD installs version 1.000 or 1.001. RA2 refuses those builds, and its message asks you to install the
official 1.006 patch. To do that:

1. Install the game from the CD on a Windows PC as usual.
2. Run Westwood's official **Red Alert 2 1.006 patch** (English) on that installation. If you have Yuri's Revenge,
   also run its official **1.001 patch**. These patches were published by Westwood and EA and are still widely
   mirrored. RA2 does not include or download them.
3. Copy the patched folder to your device, as in section 3.

Patches or "no-CD" executables made by third parties may change the data RA2 reads. RA2 then refuses the file, and
the message gives the reason. Use the official patch.

## 3. Android: install and import the game

**The Android version is maintained by contributors and has had little testing: tried in an emulator
(both games: importing, starting a skirmish, saving and loading) and in a few skirmishes on a phone.
Reports from other devices help: https://github.com/sk-Prime/redalert2-modern/issues.**

It needs a phone or tablet with a 64-bit ARM processor (arm64) and **Android 9 or later**.

1. Download `RA2-android-arm64.apk` on the device and open it (for a self-built APK, install
   `build/android-one/RA2YR.apk` with `adb install` or open it the same way).
2. Android asks you to allow installs from the app you opened it with (your browser or file manager). Allow it, then
   install. Play Protect may also ask, because RA2 does not come from the Play Store.
3. Copy your whole game folder (section 1) to the device, for example into **Download**, or put it on a USB drive.
4. Start RA2, tap **Import Game Files...** and choose that folder (Android does not let an app use
   **Download** itself, only a folder inside it). RA2 copies the files it needs into its own storage and
   checks them: about 1 GB for each game. Leave about 3 GB free. You can delete your copy afterwards.

The app then opens with its **launcher**: choose **Red Alert 2** or **Yuri's Revenge** (a game whose files
are missing is greyed out, with the missing files named), **Change** the imported folder, or tick
**Start directly next time** to open the game you played last straight away. To switch games later, use
the **Play Yuri's Revenge** / **Play Red Alert 2** button at the bottom left of each game's main menu.

Install a new version over the old one. Do not uninstall RA2 first: uninstalling deletes the imported
files and your saved games. (A self-built, debug-signed APK likewise has to be uninstalled before the
release-signed one installs, and the other way round.) Mods come in through **Import Mods...** in the
launcher (`.zip` or `.rar`) and are chosen under Options › Enhancements › Mod.

Where RA2 keeps its files on the device (`docs/ANDROID.md`, "Files on the device"): settings and the
imported game files in the app's internal storage (`RA2Native/settings`, `RA2Native/GameData`); RA2.INI,
saved games and mods in `Android/data/io.github.ra2native.RA2/files/` (`Game`, `Mods`); the log in
`.../files/Logs/ra2-native.log` — tap **View Log** in the launcher to read it in the app (the previous
session's log too, under **Previous Log**).

In play, the ribbon's bottom cell folds the touch buttons away to a handle; tapping it again brings them
back. The grid button (next to Scatter) arranges the selected units into a rectangular tile about where
they stand — 9 selected make a 3×3 tile. With Options › Enhancements › Crate drop button on (Safe or
Trap), a crate button joins the Money cheat's $ button in the bottom bar: each press drops a crate by the
selected units, or by your base when nothing movable is selected. A mouse works too: moving it shows the game's cursor, and touching
the screen hides it again.

## 4. Known issues in this preview

- **Android is little tested** (section 3).
- **LAN play between separate devices has not been checked yet.**
- **No internet play.** Westwood Online is gone, and its button is disabled. The packet router and NAT are not
  supported either.
- **Some parts of the game still run reconstructed code** that is not yet the original's exact logic, so behaviour
  can differ in small ways. Areas include reinforcements, the drop-ship screen, the score screen, AI base placement,
  some weapon and explosion damage, and infantry steps. Yuri's Revenge has more of these than Red Alert 2.
- **Campaigns:** all 24 Red Alert 2 missions have been won in automated replays. For Yuri's Revenge, 9 of 14 have:
  Allied 1, 3, 4 and 5, and Soviet 1, 2, 3, 6 and 7. The other five have not been proven yet. They are not known to
  be broken.
- **Yuri's Revenge is more of a preview than Red Alert 2,** for the reasons above.
- **Movies** need `BINKW32.DLL` in the game folder. Without it they play black.
- Bugs found by players that no test reaches yet are listed in the source repository (`docs/regressions.md`).

If the game stops with an error, a message names the part that failed and offers to show the log (path in
section 3). Please include the log when you report a problem at
https://github.com/sk-Prime/redalert2-modern/issues.
