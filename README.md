# Sid Meier's Pirates! Recomp

An experimental Windows port of the original Xbox **Sid Meier's Pirates!
(2005)**, made by static recompilation with
[DirectXbox-Recomp](https://github.com/phobos665/DirectXbox-Recomp). It adds
widescreen, resolutions up to 8K, higher frame rates at the game's normal
speed, HDR, controller and keyboard support, an in-game settings menu, and a
launcher that keeps itself up to date.

No game code or data is included. You need your own copy of the game, and
the PC version is built from it on your computer.

> **Status: partly playable.** A new career runs from crew sign-up through
> towns, sailing, ship battles, boarding duels and saving. Land battles,
> sword duels, dancing and sneaking into towns have been tested on their own.
> Treasure hunts, full careers and long sessions are not tested yet.

## Features

- **Widescreen by default.** The game's own 16:9 mode, with the HUD moved
  out to the screen edges (or kept in the console's centred 4:3) and button
  prompts, HUD rings and menu icons drawn round instead of stretched. The
  front end menus stay 4:3 between bars, as drawn.
- **Higher resolutions.** By default the largest picture of the game's shape
  that fits your display, or a set height from 480 (the console's) up to
  4320 rows; taller than the window is supersampled.
- **Higher frame rates.** One *Frame rate* setting: Console (30), the
  default, keeps each scene at its console rate; 60, 90, 120, 144, 240 or
  Unlocked set the target for sailing, ship and land battles, duels,
  dancing, town sneaking, towns and menus, at the game's normal speed. The
  F2 Debug tab can set a different rate per scene, and the frame cap and
  VSync can hold the rate you see lower. These are experimental.
- **Frame interpolation** (off by default): 2x shows 60 frames a second
  where the game runs at 30; 3x and 4x are offered too.
- **Display:** fullscreen, VSync (on by default), variable refresh rate
  (G-SYNC, FreeSync), HDR (needs Windows HDR on, with brightness and
  highlight settings), anisotropic filtering (off, 1x to 16x) and sharper
  water reflections (Console or Improved).
- **Quality of life:** the boot legal screen and movies are skipped by
  default, the main menu has an **Exit** entry, **F12** saves a PNG
  screenshot and **F8** shows the frame rate.
- **Controllers:** Xbox, PlayStation and Switch pads, with vibration
  strength from Off to 100%. Keys and buttons can be rebound.
- **Sound fixes:** no more loud noise and then silence at some starts (the
  unused reverb is off), and the tavern's music is no longer narrow and
  pulled to one side on stereo speakers and headphones.

## Install

You need 64-bit Windows 10 or 11, about 3 GB of free space, and an image of
your **original Xbox** disc (see [The disc](#the-disc)).

### Option A: download (recommended)

1. Download `PirateRecomp-<version>-windows-x86_64.zip` from
   [Releases](https://github.com/sorin-c/PirateRecomp/releases) and unpack it.
2. Start `PirateRecomp.exe`. If Windows warns about an unsigned app, choose
   *More info*, then *Run anyway*.
3. Pick your disc image (`.iso`) or a folder with the disc's files.
4. Wait a few minutes while it builds the game from your disc. This
   happens once for each version.
5. Press **Set Sail**, then **Play**.

Nothing else needs installing: the zip carries its own compiler and tools.
The game, your saves and `pirates.ini` go in
`%LOCALAPPDATA%\xboxrecomp\builds\5454008F`. If a build fails, attach
`build.log` from that folder to an
[issue](https://github.com/sorin-c/PirateRecomp/issues).

**Updates:** from v0.4.0 on, the launcher checks GitHub when it starts and
tells you when a new version is out. **Update** downloads it, checks it and
rebuilds the game from the disc image or folder you picked the first time,
keeping your saves and settings, so keep that image where it was. Installing
without asking is an option in the About tab, off by default. Older versions
need the new zip downloaded by hand once.

### Option B: build it yourself

With Visual Studio, Git and Python. See [docs/building.md](docs/building.md).

## Playing

- **Launcher** (`PirateRecomp.exe` in the download): in the sea look, with
  the Jolly Roger icon, and sized to Windows' display scaling. Its tabs:
  - **Home** (download only; a build of your own opens on Video): Play,
    your version, and the release notes of that version or of an update
    on offer.
  - **Video:** resolution, widescreen, fullscreen, variable refresh, VSync,
    HDR and the frame-rate counter.
  - **Graphics:** anisotropic filtering, frame rate, HUD layout, water
    reflections, frame rate cap and frame interpolation.
  - **Input:** keyboard, mouse and controller bindings.
  - **About:** version and update options.
- **In game:** **F2**, or **Start + Back** on a controller, opens the
  settings menu over the running game, with tabs Display, Game, Controls,
  About and Debug. Use the mouse, the pad or the keyboard; hold up or down
  to move through the rows. Most settings apply at once.
- The launcher and the game keep their game settings in one file,
  `pirates.ini`. The launcher reads it when it opens and saves it when you
  press Play; the F2 menu saves each change as you make it, and the few
  rows marked as needing a restart apply at the next start. Key and button
  bindings are kept separately, in `%APPDATA%\xboxrecomp\input_bindings.json`.
- **Controllers:** by default controller 1 is whichever pad you used last.

### Controls

| Original Xbox pad | Modern pad | Keyboard | In the game |
| --- | --- | --- | --- |
| A | A | Z | Select, confirm |
| B | B | X | Back, cancel |
| X | X | A | |
| Y | Y | S | |
| Left / right trigger | LT / RT, or LB / RB (not while sailing) | E / R | Menu tabs |
| Black / White | LB / RB while sailing | W / Q | Map overlay / sails |
| Start | Start / Menu | Enter | Pause menu (saving is at sea) |
| Back | Back / View | Backspace | |
| D-pad | D-pad | Arrow keys | Move through menus |
| Left stick | Left stick | (none) | Steer the ship, walk |
| Right stick | Right stick | (none) | |
| Start + Back | Start + Back | F2 | Settings menu |

Keyboard only: **F8** shows the frame rate, **F10** changes the frame cap,
**F12** saves a screenshot (`screenshot_<date>_<time>.png`, the game's
picture at its displayed size, cropped to the picture, without the F2 menu
or the frame-rate counter, and SDR even with HDR on) beside `pirates_recomp.exe`, **F11** saves a frame for bug
reports (`frameNNN.bmp` with a `frameNNN.d3dcap` frame capture), and
**Alt+Enter** switches fullscreen.

Keys and buttons can be rebound in the launcher's Input tab. The pad
columns are by position, so a PlayStation pad's Cross is A.

See [docs/settings.md](docs/settings.md) for the display, controller and
save options.

## The disc

Supported: **Sid Meier's Pirates! (USA, Europe) (En,Fr,De,Es,It)**, title ID
`0x5454008F`, `default.xbe` SHA-1 `19191d2b0364c6ca7ee2a6fc063f3c8e3c843244`.
Other revisions and the Xbox 360 and PC versions are not supported.

## Credits and licensing

Built on [DirectXbox-Recomp](https://github.com/phobos665/DirectXbox-Recomp)
by phobos665, based on [xboxrecomp](https://github.com/sp00nznet/xboxrecomp)
by sp00nz, with xemu-derived hardware components. Checked against
[xemu](https://xemu.app/) and [XboxDevWiki](https://xboxdevwiki.net/).
Development included assistance from Claude Code. The game's changes to the
toolkit are kept in `patches/` and described in
[docs/toolkit-patches.md](docs/toolkit-patches.md).

The code here is under [`LICENSE`](LICENSE); the toolkit is GPL-3.0.
*Sid Meier's Pirates!* belongs to Firaxis Games and 2K Games. This project is
not affiliated with them and includes nothing from the game. Use only a copy
you own.
