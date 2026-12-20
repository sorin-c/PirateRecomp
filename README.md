<div align="center">

<img src="src/icon/png/128.png" alt="PirateRecomp's Jolly Roger icon" width="96">

# Sid Meier's Pirates! Recomp

**An unofficial Windows port of Sid Meier's Pirates! (Xbox, 2005), made by static recompilation.**<br>
High frame rates at the game's normal speed, widescreen, resolutions up to 4K, HDR and modern
controllers, built on your PC from your own disc.

[![Latest release](https://img.shields.io/github/v/release/sorin-c/PirateRecomp?label=release)](https://github.com/sorin-c/PirateRecomp/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/sorin-c/PirateRecomp/total)](https://github.com/sorin-c/PirateRecomp/releases)
[![Platform](https://img.shields.io/badge/platform-Windows%2010%20%7C%2011-blue)](#requirements)
[![Licence](https://img.shields.io/github/license/sorin-c/PirateRecomp)](LICENSE)

<a href="https://recomplauncher.com"><picture><source media="(prefers-color-scheme: dark)" srcset="https://recomplauncher.com/assets/press/launcher/badge-light.svg"><img alt="Get it on RecompLauncher" src="https://recomplauncher.com/assets/press/launcher/badge-dark.svg" height="48"></picture></a>

[Download](https://github.com/sorin-c/PirateRecomp/releases/latest) ·
[Screenshots](#screenshots) ·
[Features](#features) ·
[Requirements](#requirements) ·
[Install](#install-and-play) ·
[Controls](#controls) ·
[Settings](#settings) ·
[Troubleshooting](#troubleshooting) ·
[Reporting issues](#reporting-issues) ·
[Building](#building-from-source)

</div>

> [!IMPORTANT]
> This is a fan project. It is not affiliated with or endorsed by Firaxis Games, 2K Games
> or Microsoft, and it **includes no game code or data**. You need your own copy of the
> original Xbox game: the launcher builds the PC version from your disc on your computer.
> Please don't ask for disc images or share them.

## Screenshots

<p align="center">
  <img src="docs/images/port-royale.jpg" width="49%" alt="Two ships off Port Royale, with the town's name and English flag above the harbour">
  <img src="docs/images/hero-galleon.jpg" width="49%" alt="The player's ship sailing beside a large galleon, with the HUD at the screen edges">
</p>
<p align="center">
  <img src="docs/images/ship-battle.jpg" width="49%" alt="A ship battle: cannonballs in flight between two ships, with each ship's status in the upper corners">
  <img src="docs/images/governor.jpg" width="49%" alt="Meeting a governor in his mansion">
</p>

## Features

- **High frame rate support.** One *Frame rate* setting: Console (30), the default, keeps each
  scene at its console rate; 60, 90, 120, 144, 240 or Unlocked set the target for sailing,
  ship and land battles, duels, dancing, town sneaking, towns and menus, at the game's
  normal speed. The F2 Debug tab can set a different rate per scene. VSync can hold the
  rate you see lower, and so can the frame cap in scenes that use the game's normal frame
  limiter (sailing above 60 does not). These are experimental.
- **Widescreen support.** The game's own 16:9 mode, with the HUD moved out to the
  screen edges (or kept in the console's centred 4:3) and button prompts, HUD rings and
  menu icons drawn round instead of stretched. The front end menus stay 4:3 between bars,
  as drawn.
- **Higher resolutions, up to 4K.** By default the largest picture of the game's shape that
  fits your display, or a set height from 480 (the console's) up to 4K; taller than the
  window is supersampled.
- **Frame interpolation** (off by default): 2x shows 60 frames a second where the game
  runs at 30; 3x and 4x are offered too.
- **Display:** fullscreen, VSync (on by default), variable refresh rate (G-SYNC,
  FreeSync), HDR (needs Windows HDR on, with brightness and highlight settings),
  anisotropic filtering (off, 1x to 16x) and sharper water reflections (Console or
  Improved).
- **In-game settings menu.** **F2** (or **Start + Back** on a pad) opens it over the
  running game; most settings apply at once.
- **Launcher with auto update.** It builds the game from your disc and checks for a new
  version when it starts. **Update** downloads it and rebuilds the game, keeping your saves
  and settings; installing updates without asking is an option in the About tab.
- **Quality of life:** the boot legal screen is skipped by default and the movies can be skipped too (F2 menu), the compass can be hidden, **F12** saves a PNG screenshot
  and **F8** shows the frame rate.
- **Controllers:** Xbox, PlayStation and Switch pads, with vibration strength from Off to
  100%. Keys and buttons can be rebound.
- **Sound fixes:** no more loud noise and then silence at some starts (the unused reverb
  is off), and the tavern's music is no longer narrow and pulled to one side on stereo
  speakers and headphones.

## Requirements

- 64-bit **Windows 10 (version 1803 or later) or 11**.
- About **3 GB** of free space.
- An image of your **original Xbox** disc (`.iso`), or a folder with the disc's files.
  Nothing else needs installing: the download carries its own compiler and tools.

### The disc

Supported: **Sid Meier's Pirates! (USA, Europe)**, title ID
`0x5454008F`, `default.xbe` SHA-1 `19191d2b0364c6ca7ee2a6fc063f3c8e3c843244`.
Other revisions and the Xbox 360 and PC versions are not supported.

## Install and play

1. Download `PirateRecomp-<version>-windows-x86_64.zip` from
   [Releases](https://github.com/sorin-c/PirateRecomp/releases/latest) and unpack it.
2. Start `PirateRecomp.exe`. If Windows warns about an unsigned app, choose
   *More info*, then *Run anyway*.
3. Pick your disc image (`.iso`) or a folder with the disc's files.
4. Wait a few minutes while it builds the game from your disc. This happens once for
   each version.
5. Press **Set Sail**, then **Play**.

### With RecompLauncher

[RecompLauncher](https://recomplauncher.com) can install and update PirateRecomp for you.
Install it from its catalog, drop in your disc image (`.iso`) or the disc's folder, and it
builds the game (the same build as above, run without a window), then **Play** starts the
game directly. The settings from the launcher's Video and Graphics tabs are on the game's
page there. Everything the game writes (the build, `pirates.ini`, your saves and key
bindings) stays in the game's own `recompdata` folder, which RecompLauncher moves and
removes with the game. Its backups hold your saves, `pirates.ini` and key bindings, not the
built game: after a reinstall it builds the game again, from the copy it kept or from your
disc. Under RecompLauncher the launcher never updates itself:
RecompLauncher brings each new release. PirateRecomp is built for Windows only.

### Where your files are

The game, `pirates.ini` and your saves (in `game\UDATA`) go in
`%LOCALAPPDATA%\xboxrecomp\builds\5454008F`. **About → Build folder** in the launcher
changes where the download builds the game: it copies your saves and settings to the new
place, then asks to rebuild the game there. The disc image or folder you first picked
must still be where it was for this. Key and button bindings are kept in
`%APPDATA%\xboxrecomp\input_bindings.json`.

## Controls

| Original Xbox pad | Modern pad | Keyboard | In the game |
| --- | --- | --- | --- |
| A | A | Z | Select, confirm |
| B | B | X | Back, cancel |
| X | X | A | |
| Y | Y | S | |
| Left / right trigger | LT / RT, or LB / RB (not while sailing) | E / R | Menu tabs |
| Black / White | LB / RB while sailing | W / Q | Map overlay / sails |
| Start | Start / Menu | Enter | Pause menu (saving is at sea) |
| Back | Back / View | Backspace | Camera behind the ship / from above (sailing) |
| D-pad | D-pad | Arrow keys | Move through menus |
| Left stick | Left stick | (none) | Steer the ship, walk; click (L3) for the controller diagram while sailing |
| Right stick | Right stick | (none) | Zoom while sailing; click (R3) to reset the zoom, or from the view behind the ship to go back to the view from above (with `sea_zoom_steps = 1`, R3 switches the camera both ways) |
| Start + Back | Start + Back | F2 | Settings menu |

Keyboard only: **F8** shows the frame rate, **F10** changes the frame cap, **F12** saves a
screenshot (`screenshot_<date>_<time>.png`, the game's picture at its displayed size,
cropped to the picture, without the F2 menu or the frame-rate counter, and SDR even with
HDR on) beside `pirates_recomp.exe`, **F11** saves a frame for bug reports (`frameNNN.bmp`
with a `frameNNN.d3dcap` frame capture), and **Alt+Enter** switches fullscreen.

Keys and buttons can be rebound in the launcher's Input tab. The pad columns are by
position, so a PlayStation pad's Cross is A. By default controller 1 is whichever pad you
used last, and the game reads keys, pads and the mouse only while its window is in front.

## Settings

**Launcher** (`PirateRecomp.exe` in the download, `build\Release\pirates_launcher.exe`
in a build of your own): in the sea look, with the Jolly Roger icon, and sized
to Windows' display scaling. Its tabs:

- **Home** (download only; a build of your own opens on Video): Play, your version, and
  the release notes of that version or of an update on offer.
- **Video:** resolution, widescreen, fullscreen, variable refresh, VSync, HDR and the
  frame-rate counter.
- **Graphics:** anisotropic filtering, frame rate, HUD layout, water reflections, frame
  rate cap and frame interpolation.
- **Input:** keyboard, mouse and controller bindings.
- **About:** version, and in the download the update options and the build folder.

**In game:** **F2**, or **Start + Back** on a controller, opens the settings menu over the
running game, with tabs Display, Game, Controls, About and Debug. Use the mouse, the pad or
the keyboard; hold up or down to move through the rows.

The launcher and the game keep their game settings in one file, `pirates.ini`. The launcher
reads it when it opens and saves it when you press Play; the F2 menu saves each change as
you make it, and the few rows marked as needing a restart apply at the next start.

See [docs/settings.md](docs/settings.md) for the settings and their `pirates.ini` keys.

## Troubleshooting

- **Windows says the app is unsigned.** Choose *More info*, then *Run anyway*.
- **Keys or the pad do nothing.** Click the game window to bring it to the front: the game
  only reads input while its window is in front. To keep playing with the pad while
  another window is in front, set `background_input` to `1` in `pirates.ini` (the F2, F8,
  F11 and F12 keys still need the game in front).

## Reporting issues

Found a bug? Open an [issue](https://github.com/sorin-c/PirateRecomp/issues) and say which
version you run (launcher Home or About tab, or the zip's file name) and what you were
doing in the game.

- **The build fails (download):** attach `build.log` from the build folder (see
  [Where your files are](#where-your-files-are)). For a build of your own, include the
  command that failed and its output, your Windows version, and the end of the game's log
  if the game started.
- **Something draws wrong:** press **F11** at that moment, then zip the `frameNNN.bmp`
  and `frameNNN.d3dcap` it saves beside `pirates_recomp.exe` and attach the zip.

## Building from source

For development, or to play the latest code: you need Visual Studio 2022 with *Desktop
development with C++*, Git, Python 3.10+ with `capstone`, and your own disc. See [docs/building.md](docs/building.md).

## How it works

The game's x86 code is translated ahead of time into C by
[DirectXbox-Recomp](https://github.com/phobos665/DirectXbox-Recomp), then compiled into a
native Windows program. The toolkit stands in for the Xbox's kernel, Direct3D and sound,
so the game runs on PC graphics and audio without an emulator. This project adds the
Pirates!-specific fixes and features in `src/`, and its changes to the toolkit as
`patches/` (described in [docs/toolkit-patches.md](docs/toolkit-patches.md)). Since the
download holds none of the game, the launcher does the translation and the build on
your PC, from your disc.

## How AI was used

Most of this project's code, its reverse engineering and its debugging were done with
[Claude Code](https://claude.com/claude-code). A person directed the work, played the
builds and decided what went in. Expect bugs, and please report them.

## Credits

Built on [DirectXbox-Recomp](https://github.com/phobos665/DirectXbox-Recomp) by phobos665,
based on [xboxrecomp](https://github.com/sp00nznet/xboxrecomp) by sp00nz, with
xemu-derived hardware components. Checked against [xemu](https://xemu.app/) and
[XboxDevWiki](https://xboxdevwiki.net/).

## Licence

The code here is under the [MIT licence](LICENSE); the toolkit is GPL-3.0.
*Sid Meier's Pirates!* belongs to Firaxis Games and 2K Games. This project is not
affiliated with them and includes nothing from the game. Use only a copy you own.
