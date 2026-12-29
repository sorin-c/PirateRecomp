# Toolkit patches

`patches/` holds changes to the
[DirectXbox-Recomp](https://github.com/phobos665/DirectXbox-Recomp) toolkit
that this game needs and that are not in the pinned `xboxrecomp` commit yet.
They are applied to the submodule's working tree, never committed inside it,
so the submodule still points at an upstream commit. Apply them in number
order, after the submodule init and before the lift, from the repository
root (PowerShell):

```powershell
Get-ChildItem patches\*.patch | Sort-Object Name | ForEach-Object { git -C xboxrecomp apply $_.FullName }
```

Each one, with the reason it exists:

- **0001-lifter-xadd-flags-snapshot** (`tools/recomp/lifter.py`,
  `translator.py`, and a regression test in `test_lifter_lock_flags.py`).
  The jcc after `xadd` / `lock xadd` was lifted as a re-read of the
  destination (`MEM32(edi) != 0`) at the branch instead of the sum the
  instruction produced. This game releases a reference with
  `lock xadd [edi], eax / pop edi / jne` (0x0020AD80), so the branch tested
  whatever the popped edi pointed at, and every child added to a UI node was
  destroyed on the spot. The game then made virtual calls into freed memory
  and crashed about a second after `CreateDevice`. The re-read was also racy
  across guest threads. The lift now snapshots the sum into `_fa`/`_fas`,
  as it already did for `cmpxchg`. Without it the build boots and crashes;
  with it the game reaches its main menu.

- **0002-kernel-empty-directory-pattern** (`src/kernel/kernel_file.c`).
  On Windows, `NtQueryDirectoryFile` with a zero-length file name built
  the search path `<dir>\` and `FindFirstFileW` failed. XAPI's
  `FindFirstFile` passes exactly that for `*.*`, and the game indexes its
  loose files by scanning `d:\Assets\*.*` recursively, so it found none of
  `assets\Bink\*.bik` or `assets\sounds\*.wav`: no logo movies and no
  music, with no error anywhere. An empty name now means every entry, as the
  POSIX backend already read it. With it the 2K and Firaxis movies play
  with sound and the title and menu music plays.

- **0003-input-live-file** (`src/hle/input_host.c`). Test tooling, not a
  game fix: `RECOMP_INPUT_LIVE=<file>` presses each line appended to the
  file (`a`, `dpad_down:300`, `lstick_left+a:800`), one after another.
  Fixed `RECOMP_INPUT_SEQ` timelines drift by tens of seconds over this
  game's long loading screens; this lets a test look at a screenshot first
  and press second (`tools/test/drive.ps1`). Does nothing unless the
  variable is set.

- **0004-d3d-bump-env-map** (`src/d3d/d3d8_combiners.c`, `.h`). The pixel
  shader translator sampled `BUMPENVMAP` and `BUMPENVMAP_LUM` stages as
  plain 2D textures and ignored the bump matrix, which the HLE layer
  already forwards. The stage's coordinates are now offset by the source
  stage's (du, dv) through `BUMPENVMAT00..11`, reading an unsigned colour's
  bytes as two's complement as the NV2A does. The game's
  `PSDistortReflections_XB` pass uses it to ripple the reflection the sea
  samples. `_LUM`'s luminance scale is still not applied (`BUMPENVLSCALE`
  and `LOFFSET` are not forwarded).

- **0005-hle-walk-draw-simple-states** (`src/hle/hle_d3d8_state.c`,
  `hle_d3d8_vertex.c`). The game pushes its terrain draws into the push
  buffer itself, and the toolkit's push-buffer walk only draws them at the
  next replaced call. By then the game's SetRenderState has already stored
  the states for what comes next in the state array: blending, alpha test
  and depth write put back after the third terrain pass. Drawn with those,
  that pass painted its faded-out deep-water vertices over the sea as opaque
  black tiles, in seven frames out of eight. The walk now keeps the simple
  render states (depth, blend, alpha test, colour mask, stencil) in buffer
  order, and the draws it makes use them. The array itself is unchanged.
  `RECOMP_HLE_D3D8_WALK_RS=0` turns it off. Cull mode is not covered.

- **0006-d3d-spot-falloff-nan** (`src/d3d/d3d8_shaders.c`). The
  fixed-function lighting shader raised a spot light's cone ratio to its
  falloff everywhere, so a light with falloff 0 gave pow(0, 0), NaN on the
  GPU, at every vertex outside the cone, and the NaN made the whole lit
  colour black. The main menu is lit by two such spots, and the sea chart
  behind it came out black. The spot term now follows D3D: 0 outside the
  outer cone, 1 inside the inner one, and the falloff curve only between.

- **0007-d3d-light-indices** (`src/d3d/d3d8_device.c`). The host device
  kept 8 light slots and dropped `SetLight` and `LightEnable` for any index
  above 7. D3D8 allows any index and limits only how many lights are
  enabled at once. The game lights its rooms with lights 39-43, so
  characters in the governor's mansion, the shipwright's and the merchant's
  were lit by nothing and drew as black silhouettes. 256 slots now; the
  shader still packs the first 8 enabled.

- **0008-d3d-vertex-blending** (`src/d3d/d3d8_shaders.c`,
  `src/hle/hle_d3d8_state.c`). `D3DRS_VERTEXBLEND` was not forwarded, and
  the fixed-function vertex shader skipped the blend weights in XYZB1-5
  vertices. Every skinned vertex was drawn with world matrix 0 alone, so
  the game's characters came apart: torsos torn, limbs and coats out of
  place. The Xbox values (n WEIGHTS = 2n-1, n WEIGHTS n MATRICES = 2n)
  are forwarded, and the shader blends position and normal over up to
  four world matrices.

- **0009-d3d-lighting-without-normals** (`src/d3d/d3d8_shaders.c`). With
  lighting on, a vertex without a normal was left unlit, with a white
  diffuse colour. D3D lights it with a zero normal, so only the emissive
  and ambient terms count. The game darkens its stencil shadows with a lit,
  position-only quad whose colour comes from the material (black,
  translucent), and every character's shadow came out white.

- **0010-hle-declaration-blend-weights** (`src/hle/hle_d3d8.c`). A
  fixed-function draw described by a vertex declaration (no program) is
  drawn through an equivalent FVF, and the blend weights (v1) were
  dropped on the way, so 0008's blending never saw them: the dancers'
  dresses in the governor's ball came apart into strips. The weights now
  follow the position as XYZB1-4.

- **0011-d3d-normal-matrix** (`src/d3d/d3d8_shaders.c`). The fixed-function
  vertex shader's normal matrices (WorldInvTranspose, WorldViewInvTranspose)
  were uploaded transposed once too often, so the shader got inverse(world)
  instead of its transpose and turned every lit normal by the inverse of the
  world rotation. Objects whose world matrix rotates were lit from the wrong
  side: in the sword duel, the duellists' skin and shirts were lit only by
  the garden's teal fill lights behind them and came out green.

- **0012-config-title-settings-file** (`src/config/recomp_config.c`). A
  title can keep its settings in one file beside its executables
  (`RECOMP_TITLE_SETTINGS_FILE`), which the game and the launcher both
  read and write, instead of the per-user file under `%APPDATA%`. It can
  also add its own commented lines to that file
  (`RECOMP_TITLE_SETTINGS_HEADER`), which a save from the launcher keeps.
  Pirates! uses both: `pirates.ini`, with `src/settings_title.h`.

- **0013-kernel-contiguous-protect** (`src/kernel/kernel_memory.c`,
  `kernel_bridge.c`). `MmQueryAddressProtect` reports the protection a
  contiguous allocation was made with (write-combine and no-cache
  included), not the host's, which has no such bits. Pirates! builds its two
  contiguous heaps with write-combine and checks for it when one is full:
  without it, the overflow went to malloc, and those low addresses, freed
  through the D3D free hook (which sets bit 31), were freed into the other
  heap and corrupted it. That was the crash on quitting the town sneak.

- **0014-kernel-tick-count-1ms** (`src/kernel/kernel_hal.c`,
  `xbox_memory_layout.c`). `KeTickCount` counts milliseconds from the
  performance counter instead of copying `GetTickCount`, which moves in
  15.6 ms steps. Pirates! ends each frame at sea and in battle by sleeping
  until the tick is 31 ms past the frame's start; with 15.6 ms steps every
  frame took exactly 31.25 ms (32 fps).

- **0015-flip-gate-lend-any-divisor** (`src/kernel/xbox_memory_layout.c`).
  The flip gate lends its wait to frame interpolation at any vblank divisor,
  not only at one Swap a vblank, and tells it which vblank will release the
  frame. A title held to 30 can then show the frames between. Pirates! uses
  it with `frame_interp = 2` in `pirates.ini` (`src/recomp_manual.c`,
  `sub_001A958A`): at sea and in battles the game keeps its 30 and the
  screen shows 60.

- **0016-flip-gate-vblanks-per-swap** (`src/kernel/xbox_memory_layout.c`).
  `xbox_Nv2aFlipGateVblanksPerSwap()` says how many vblanks each Swap waits
  for now. The player's frame cap outranks the title's presentation
  interval, so Pirates! checks it before handing its 30 fps wait to the
  gate: with `frame_cap = 60` the gate ran those scenes at 60 and the game
  at twice its speed. Now the game then keeps its own wait.

- **0017-hle-push-buffer-draws-ff-and-timing** (`src/hle/hle_d3d8_vertex.c`,
  `hle_d3d8.c`). Gamebryo draws each character's head and hands (one skin
  partition of 1,200+ triangles) through `D3DDevice_RunPushBuffer`, a
  prebuilt push buffer, and the rest of the body through
  `DrawIndexedVertices`. Two gaps lost them: the walk drew a push buffer
  only at the next replaced call, with the next object's transforms (the
  head came out huge in front of the camera), and it could not lay out a
  pushed draw under a fixed-function FVF at all (it needs a program
  object), so the head and hands were dropped. `RunPushBuffer` is now
  replaced and brings the walk up to date after its body, and pushed
  fixed-function draws are gathered in the FVF's layout from the registers
  the XDK feeds (v0 position, v1 weights, v2 normal, v3/v4 colours, v9-v12
  texture coordinates). `RECOMP_HLE_D3D8_PB_RUN_SYNC=0` restores the late
  draw. Needs a re-lift (`--from lift`): it adds an `HLE_ORIGINAL`.

- **0018-hle-interp-fixed-function** (`src/hle/hle_d3d8_interp.c`,
  `hle_d3d8_record.c`, `.h`). Frame interpolation blended only draws made
  by vertex programs, through their matrix constants. Pirates! draws its
  characters, the duels, the governor's rooms and the menus with the
  fixed-function pipeline, so those frames were held (no in-betweens) or
  the characters moved at 30 while the scene around them moved at 60. A
  fixed-function draw now keeps its view, projection and world matrices
  (one more world per blend weight), and an in-between frame draws it with
  them blended like a program's: rotation as a quaternion, scale and
  translation linearly, the projection term by term. Screen-space
  (XYZRHW) draws are left as they are.

- **0019-config-title-default-frame-interp** (`src/config/recomp_config.c`,
  `.h`, `src/hle/hle_d3d8_interp.c`). A title can set the frame
  interpolation it starts with (`RECOMP_TITLE_DEFAULT_FRAME_INTERP` on
  `xbox_config`); this game's CMakeLists sets 2. And with `frame_cap = 60`
  (a strict 60: every present waits for a vblank) an in-between frame is
  drawn only between title frames two vblanks or more apart: between two
  a vblank apart it cost the title a vblank, and the menus and sea dialogs
  ran at 40-50 instead of 60.

- **0020-hle-interp-mirror-quaternion** (`src/hle/hle_d3d8_interp.c`).
  The flicker at sea with frame interpolation: every in-between frame lost
  the towns, the ships' sails and the cloud shadows. The sea camera's view
  matrix is a mirror whose proper part turns half a turn, and the
  quaternion taken from it lost the relative sign of its axes at 180
  degrees, so even an unblended rebuild flipped two axes. The quaternion is
  now taken by Shepperd's method. Also: a fixed-function draw's matrices
  are read back from the device at the draw, a world matrix's jump is
  judged in camera space, and only draws of the same bytes are blended.
  `RECOMP_INTERP_FF=0` draws fixed-function draws as the frame has them.

- **0021-d3d-pixel-offset-scaled** (`src/d3d/d3d8_device.c`). At a
  `resolution_scale` above 1, the toolkit's half-pixel screen-space offset
  (half a game pixel, so the console's pixel centres land on integers)
  left the first rows and columns of host pixels outside any full-screen
  quad the game draws from 0: a blue line of the clear colour along the
  top and left of the picture, two pixels wide at 4x. With
  `RECOMP_D3D8_PIXEL_OFFSET=scaled` (this game's CMakeLists sets it through
  `RECOMP_TITLE_PIXEL_OFFSET_SCALED`) the offset is half a host pixel: the
  same at 1x, and the quad covers the edge above it.

- **0022-headless-test-runs** (`src/config/recomp_config.c`,
  `src/hle/hle_d3d8.c`, `src/hle/input_host.c`, `src/input/input_bindings.c`).
  Test scripts ran the game on the same desk as the player: its window came
  up in front, took the focus, and the player's own keyboard and pad (one in
  slot 2 included) reached the game alongside the script. `RECOMP_HEADLESS=1`
  (or `headless = 1` in `pirates.ini`) opens the window off every monitor,
  off the taskbar and Alt+Tab, never active; no real keyboard, pad or mouse
  is read on any port, the game is shown one controller (the script's), and
  nothing rumbles. The window is still shown, not hidden or minimised, so
  frames are drawn, presented and paced exactly as in play (measured: 60 a
  second in the menus, 30 in a VS MODE battle with `frame_interp = 2`, as
  without it). `RECOMP_SHOT_REQUEST=<file>` lets a script ask the game for
  its next frame as a BMP (and a replayable capture, as F11), since nothing
  on the desktop can photograph a window that is off it. Off by default;
  a player's game is unchanged.

- **0023-d3d-clipplane-texture-mode** (`src/d3d/d3d8_combiners.c`, `.h`,
  `d3d8_xbox.h`, `src/hle/hle_d3d8_state.c`). The CLIPPLANE texture mode
  killed nothing, and PSCOMPAREMODE was not forwarded. The world map's
  forests use it: each tree's stage-0 coordinate is its map cell's tree
  density less a half, and the hardware kills the pixels where it is below
  zero, so a forest tile is thinned into natural clumps. Without it every
  tile was drawn whole, as a square block of trees (compared against xemu).
  PSCOMPAREMODE now goes to host render state 255, and a CLIPPLANE stage
  discards a pixel when any of s, t, r, q fails its test, as xemu does.

- **0024-in-game-settings-menu** (`src/hle/hle_settings_menu.c` new,
  `hle_d3d8.c`, `hle_d3d8_interp.c`, `hle_settings.h`, `input_host.c`,
  `src/d3d/d3d8_overlay.c`, `.h`, `src/config/recomp_config.c`, `.h`). F2,
  or Start+Back on a pad, opens a settings panel over the game: frame-rate
  cap, frame interpolation, the frame-rate counter and fullscreen apply at
  once; internal resolution, widescreen, texture filtering, variable
  refresh, movies and sound are written for the next start (marked *).
  Every change is written to `pirates.ini` in place (`recomp_config_set`,
  comments kept). While it is open the game reads no input; Start or Back
  pressed alone is held back up to 150 ms, so the pair never pauses the game
  first, and a short tap still reaches it. The overlay can draw a centred
  panel of several lines. Also: frame interpolation can be changed while
  running (`hle_set_frame_interp`; the title's 30 fps pacing follows it),
  a loose fixed-function match no longer holds a frame back, and
  `RECOMP_SHOT_REQUEST` takes `screen <file>` (the window as presented,
  overlay and menu included; `drive.ps1 screen`).

- **0025-display-crop-and-interval-ceiling** (`src/d3d/d3d8_display.c`,
  `d3d8_xbox.h`, `src/hle/hle_settings_menu.c`,
  `src/kernel/xbox_memory_layout.c`). The display resolve can leave the
  game's last rows off the screen and stretch the rest (`crop_bottom`,
  `RECOMP_CROP_BOTTOM`, guest rows; this game defaults to 8 through
  `RECOMP_TITLE_CROP_BOTTOM` on `xbox_d3d8`): the sea's grey-lavender band
  along the bottom, which the console shows too, is gone (always, since
  0031). And a title that sets
  `RECOMP_TITLE_INTERVAL_CEILING=1` has the player's frame cap read as a
  ceiling over its presentation interval, not an override: with the cap at
  60 or off, sailing presented every vblank or as fast as it could and
  frame interpolation never had a gap to fill (the sea stayed at 30). Now
  the sea presents at 30 and interpolation shows 60, at the same game speed.

- **0026-startup-window-black** (`src/hle/hle_d3d8.c`). The game window is
  black until its first frame (it had no background brush, so a fullscreen
  start showed a white box in the corner while the game loaded), and the
  log says when the window opened and when Swaps 1, 10 and 100 came
  (`[STARTUP] <seconds since the process started>`), to find where a slow
  start goes.

- **0027-pad-start-in-background** (`src/input/recomp_pad.c`). SDL's
  gamepad start-up runs on a thread of its own. It enumerates every input
  device, and on this PC it once took 20.8 s (instant on the next tries, a
  device waking up); the game's first pad poll comes before its first
  frame, so a start waited that long on a black screen. Until SDL is up
  there are no SDL pads, and the pad arrives as an insertion (the keyboard
  works throughout). The log says how long it took: `pads through SDL3
  ..., ready after N s`.

- **0028-crop-left-widescreen** (`src/d3d/d3d8_display.c`, `d3d8_xbox.h`,
  `src/hle/hle_settings_menu.c`). The display resolve can leave the game's
  first columns off too (`crop_left`, `RECOMP_CROP_LEFT`, guest columns).
  In widescreen the main menu's map stops three and a half columns short of
  the left edge, a light blue bar of clear colour; this game defaults to 4
  columns in its 16:9 mode only (`RECOMP_TITLE_CROP_LEFT_WIDE` on
  `xbox_d3d8`); always, since 0031.

- **0029-front-end-4x3-and-pad-hotplug** (`src/d3d/d3d8_display.c`,
  `src/input/recomp_pad.c`). A frame the title calls 4:3
  (`xbox_D3D8SetWideFrames(FALSE)`) from a buffer wider than 4:3 is shown
  as its centre at 4:3, between bars: this game's widescreen front end is
  its 4:3 menu with more background either side, and stretched to 16:9 it
  looked wide (`recomp_manual.c` calls the main menu's frames 4:3 while
  sub_00126BC0 runs). And SDL pads live on a thread of their own, which
  starts SDL, pumps the messages of the hidden windows SDL learns of new
  devices through, and updates and rescans the pads every 2 ms: polled
  from the title's threads, a pad plugged in after start-up was never
  seen.

- **0030-pads-no-directinput-follow-input** (`src/input/recomp_pad.c`).
  SDL's DirectInput back end is off on Windows unless `pad_directinput = 1`
  (`RECOMP_PAD_DIRECTINPUT`): it enumerates every DirectInput device and
  took 12-40 s on this PC every time (0.01 s without it), so a pad came
  long after the game. Xbox pads come through XInput, raw input and WGI,
  PlayStation and Switch pads through HIDAPI. And controller 1 follows the
  pad used last (`pad_follow_input`, `RECOMP_PAD_FOLLOW_INPUT`, on by
  default): a button, a trigger or a stick on any pad makes it controller
  1, the others follow in the order they were found. 0 keeps each pad in
  its own slot, for several players. The title now calls every front-end
  frame 4:3 (legal text, title, menus, the new-career pages) until the game
  world starts (`recomp_manual.c`).

- **0031-bands-always-cropped** (`src/d3d/d3d8_display.c`, `d3d8_xbox.h`,
  `src/hle/hle_settings_menu.c`). A title's crop defaults
  (`RECOMP_TITLE_CROP_BOTTOM`, `RECOMP_TITLE_CROP_LEFT_WIDE`) are fixed: no
  F2 menu item and no settings key turns them off. `crop_bottom` and
  `crop_left` remain for a title without a default.

- **0032-title-display-defaults-and-release-settings**
  (`src/config/recomp_config.c`, `recomp_config.h`, `src/d3d/d3d8_display.c`,
  `d3d8_device.c`, `src/launcher/launcher.c`). For the self-building release,
  where the runtime is built once, before any title, and only `xbox_config`
  is built with the title. The title's display defaults
  (`RECOMP_TITLE_CROP_BOTTOM`, `RECOMP_TITLE_CROP_LEFT_WIDE`,
  `RECOMP_TITLE_PIXEL_OFFSET_SCALED`) move from `xbox_d3d8` to
  `xbox_config`, which the renderer asks (`recomp_title_crop_bottom()` and
  the like); set on `xbox_d3d8`, a prebuilt engine never saw them and the
  title's CMakeLists failed to configure against it. And a release's
  launcher sits in the release folder while the game it starts is built in
  the player's folder: `recomp_settings_set_title_dir` points the title's
  settings file (`pirates.ini`) at the game's folder, so the launcher and
  the game read and write one file.

- **0033-mmio-shared-decoder-fallback** (`src/apu/apu_mmio_hook.c`,
  `src/nv2a/nv2a_mmio_hook.c`). The Windows APU and NV2A fault handlers
  decode the faulting instruction by hand, and knew only the forms MSVC
  emits. A release is built with zig's clang, which reads a volatile
  `if (reg & 0x18)` as `test dword [mem], 0x18` (F7 /0): the release build
  crashed as Miles Sound System started (`[APU] MMIO decode fail ... F7 84`).
  Both now fall back to the shared decoder (`platform/mmio_decode.h`,
  already used on Linux and for AC'97 stores), which covers TEST and group 1
  with an immediate, the ALU forms and the SSE scalar moves.

- **0034-builder-utf8-tool-output** (`tools/builder/src/main.rs`). The
  release's builder read each tool's output with `lines()`, which stops at
  the first line that is not UTF-8. Python writes to a pipe in the system's
  code page on Windows, and the parser prints the disc's title, "Sid Meier's
  Pirates! ™", so the ™ came out as one cp1252 byte: the builder stopped
  reading, the pipe closed, and the parser's next `print` failed with
  `OSError: [Errno 22]`. The first build of the v0.1.0 download failed this
  way on a player's PC. The builder now decodes each line leniently, and
  runs every Python tool with `PYTHONUTF8=1` and `PYTHONIOENCODING=utf-8`.

- **0035-texture-sharpness-off-and-levels** (`src/launcher/launcher.c`,
  `src/config/recomp_config.c`, `src/d3d/d3d8_display.c`, `d3d8_states.c`,
  `src/hle/hle_settings_menu.c`). Texture sharpness (`anisotropy`) offers
  off, 1, 2, 4, 8 and 16 in the launcher and the F2 menu. `0` (the new
  default) leaves the game's own filtering; `1` and up force anisotropic
  filtering at that level where the game filters linearly.

- **0036-texcoord-index-not-above-stage** (`src/d3d/d3d8_shaders.c`). A
  fixed-function stage reads a texture coordinate set no higher than its own
  number; one whose `D3DTSS_TEXCOORDINDEX` names a later set gets its own.
  The game leaves stage 0 at set 1 while it draws the tavern tables (the
  new-career nation choice and town taverns); xemu draws them with set 0
  for both textures, and taken literally the lightmap was read with the
  wrong coordinates and the tables came out as a black-patched mosaic.

- **0038-hud-edge-pinning** (`src/d3d/d3d8_device.c`, `d3d8_xbox.h`). Edge
  pinning (`xbox_D3D8SetEdgeTest`) for a title with its own 16:9 mode whose
  HUD keeps its 4:3 places: in widescreen the title's test (given the draw's
  vertex shader handle, stage 0's texture, the vertices and the matrices)
  moves a draw sideways by the 4:3 layout's margin, to the left or right
  edge. The game's sea HUD uses it (`recomp_manual.c`): the crew count goes
  to the left edge, the food and the compass to the right; the date banner,
  the town labels and the world stay where they are.

- **0039-edge-pinning-offset** (`src/d3d/d3d8_device.c`, `d3d8_xbox.h`). The
  edge test answers how far to move a draw, in the title's pixels, rather
  than which edge: the game moves each HUD group so its gap to the side edge
  equals its gap to the top (the compass: the bottom) on screen.

- **0040-bumpers-as-triggers** (`src/config/recomp_config.c`, `.h`,
  `src/input/input_bindings.c`). A title can set
  `RECOMP_TITLE_BUMPERS_AS_TRIGGERS=1` on `xbox_config`: the default pad
  bindings then give LB the left trigger and RB the right, as LT and RT
  still do, and the Xbox's Black and White keep only their keys (W, Q). This
  game sets it. A bindings file from the launcher overrides the defaults.

- **0041-bumpers-black-white-by-scene** (`src/input/input_bindings.c`,
  `.h`). With the bumpers-as-triggers defaults (0040), LB and RB are bound
  twice, to the triggers and to Black and White, and
  `recomp_bindings_set_bumper_test` lets the title say, at each sample, which
  job they do now. This game makes them Black and White while sailing (the
  map overlay and the sails) and the triggers everywhere else.

- **0042-lifter-guest-hooks** (`tools/recomp/lifter.py`, `__main__.py`,
  `scripts/recompile.py`, `templates/runtime/recomp_types.h`). Guest hooks:
  `config/hooks/<TITLEID>.json` lists guest instruction addresses
  (`{"hooks": [{"address": "0x...", "note": "..."}]}`), the pipeline passes
  it to the lift (`--guest-hooks`), and each listed instruction gets
  `RECOMP_GUEST_HOOK(address)` just before it: a call to the title's
  `recomp_guest_hook()`, which may read and change the guest's registers and
  memory (`ebp` goes through `g_ebp` both ways). A hook that cannot be placed
  (no lifted instruction starts there, or it is the jump of a fused
  `cmp`/`jcc`) stops the lift. This changes what one instruction inside a
  large function sees without replacing the function, and a clean lift
  reproduces it. The game uses it for sailing at 60 (`sea_60`).

- **0043-settings-menu-title-live-row** (`src/hle/hle_settings_menu.c`). A
  title row that applies at once (`LIVE_TITLE`: the title reads the key with
  `recomp_config_lookup` while it runs), and the game's "Sailing at 60 fps
  (experimental)" row (`sea_60`). The label column is as wide as the longest
  label.

- **0044-flip-gate-title-rate** (`src/kernel/xbox_memory_layout.c`, `.h`).
  `xbox_Nv2aFlipGateSetTitleRate(hz)`: a title's own rate for one scene whose
  logic keeps time, over the vblank and over the player's frame cap -- hz > 0
  Swaps a second by the host clock, < 0 no wait (unlocked), 0 back to
  normal. The title renews it every frame; the gate lets it lapse 100 ms
  after the last renewal, so a dialog or another scene is paced as before.
  The game uses it for sailing faster than 60 (`sea_fps`).

- **0045-settings-menu-sailing-rate** (`src/hle/hle_settings_menu.c`). The
  F2 row for the game's sailing rate: "Sailing frame rate (experimental)",
  30 (off), 60, 90, 120, 144, 240, unlocked (`sea_fps`), in place of 0043's
  on/off "Sailing at 60 fps" row.

- **0046-lifter-guest-hook-ebp** (`tools/recomp/translator.py`). A function
  with a guest hook (0042) declares its `ebp` local even when its own code
  never uses ebp: the hook passes ebp through `g_ebp` both ways, and a leaf
  function without it failed to compile ("'ebp': undeclared identifier";
  the first was sub_000C6320, a ship's body written back to the ship).

- **0047-settings-menu-battle-rate** (`src/hle/hle_settings_menu.c`). The F2
  row for the game's battle rate: "Battle frame rate (experimental)", 30
  (off), 60, 90, 120, 144, 240, unlocked (`battle_fps`).

- **0048-settings-menu-town-rate** (`src/hle/hle_settings_menu.c`). The F2
  row "Town frame rate (experimental)": 33 (off), 60, 90, 120, 144, 240,
  unlocked (`town_fps`).

- **0049-texcoord-traded-sets** (`src/d3d/d3d8_shaders.c`). Replaces 0036's
  rule. When a fixed-function stage names a later coordinate set than its
  own, the stages are trading sets, and every stage then reads its own set;
  a stage that names an earlier set still gets it. The game draws its rooms
  (taverns, the governor's, the tables behind the nation choice) with the
  lightmap on stage 0 at set 1 and the stone or wood on stage 1 at set 0,
  and xemu shows each read with its own set. Under 0036 both read set 0: the
  lightmap was read with the stone and wood coordinates, and rooms came out
  darker and blotchier than in xemu (the governor's walls white instead of
  blue panels). Characters keep set 0 shared by stages 1 and 2 behind a
  reflection on stage 0.

- **0050-ack-wake-and-vertex-runs** (`src/kernel/xbox_memory_layout.c`,
  `src/hle/hle_d3d8_vertex.c`, `src/d3d/d3d8_device.c`). Frame time, no
  change in what is drawn or how the game runs. (1) The XDK's GPU waits
  (`CDevice_KickOff`, `D3D_KickOffAndWaitForIdle`, `D3D_BlockOnTime`,
  `D3D_BlockOnResource`, `D3DResource_BlockUntilNotBusy`) spin on something
  the NV2A ack thread answers (the PFB flush bit, DMA_GET, the fence mirror).
  Idle, that thread slept a timer period between passes (about 1 ms, against
  the 100 us asked), and the game thread spun all that time: 4-7% of it at
  sea, in battles and in the tavern. The replaced waits now wake it
  (`xbox_Nv2aAckWake`), and it polls for 200 us; otherwise it behaves as
  before, at the same CPU (`RECOMP_NV2A_ACK_WAKE=0` for the old timing).
  Acknowledging the bit from the game thread itself was tried and stalled
  the game: the ack thread's busy spell after a change is what keeps the
  waits that follow fast. (2) The push-buffer walk converts a draw's vertex
  arrays a whole array at a time for float and D3D-colour attributes
  (`w_convert_run`), instead of a switch per vertex per attribute. (3)
  `RECOMP_FRAME_WORK=1` prints, every five seconds, each frame's own work
  apart from the present (mean, 99th percentile, worst): the measure when the
  display caps the frame rate. Tavern at town_fps unlocked, scale 4,
  widescreen: 8.3 to 7.0 ms a frame (119 to 135 fps); a VS battle 4.9 to
  4.3 ms.

- **0051-ff-vertex-copy-runs** (`src/hle/hle_d3d8.c`). A fixed-function
  draw described by a declaration (`ff_from_declaration`) rebuilds every
  vertex in FVF order (`shadow_expand_vertices`). Inputs already in the form
  they are drawn in (whole floats, a D3DCOLOR drawn as one) are now copied a
  whole input at a time with a fixed size, instead of through
  `ff_read_floats` a vertex at a time; the rest as before. The same bytes.
  The tavern at town_fps unlocked, scale 4: 7.0 to 6.6 ms a frame (about
  137 fps, against the 143 Hz display's ~140).

- **0052-settings-save-whole-or-not** (`src/config/recomp_config.c`,
  `src/config/recomp_config.h`, `src/hle/hle_settings_menu.c`). A change in
  the F2 settings menu rewrote the whole settings file in place (`wb`), and
  ignored what `fwrite` and `fclose` said: a full disk could leave an empty
  or cut file and still report success. The new file is now written to
  `<file>.tmp` beside it, and moved over the old one (`MoveFileExA`,
  `rename` off Windows) only when every byte was written and the file closed
  cleanly; otherwise the old file stays whole. The menu then shows "Could
  not save the settings file: this change lasts until you quit", and the log
  says `NOT SAVED`.

- **0053-texcoord-routed-arrays** (`src/hle/hle_d3d8_state.c`,
  `hle_d3d8_vertex.c`, `src/d3d/d3d8_shaders.c`). Replaces 0049's rule.
  `D3DTSS_TEXCOORDINDEX` is carried out by the XDK, not by the GPU:
  `SetTextureState_TexCoordIndex` points vertex attribute 9 + stage at the
  set the stage names, and the XDK writes the vertex arrays through that
  table. A draw from a vertex buffer is routed once, by the host, as the
  index says; a draw read back from arrays already written into the push
  buffer (a push buffer the title runs, or arrays it pushed itself) has each
  stage's set in its own attribute, so the HLE gives every stage its own
  set there. The game draws its rooms both ways with the lightmap on stage 0
  at set 1: the tavern floor from vertex buffers, the walls, hearth and the
  tables behind the nation choice from prebuilt push buffers. 0049 read the
  floor's lightmap with the tiled stone coordinates (a dark, striped floor,
  the carpet missing); now the tavern, the nation tables and the governor's
  room match xemu.

- **0054-settings-menu-legal-screen** (`src/hle/hle_settings_menu.c`). The
  F2 row "Legal screen": skip, show (`skip_legal`), after "Movies". Applies
  at the next start.

- **0055-game-above-normal-priority** (`src/hle/hle_d3d8.c`, Windows). A played game
  runs at above-normal priority (`RECOMP_PRIORITY`, `priority`, default 1);
  a headless or background test run stays at normal so it never takes the
  PC from the person at it. With a full game build compiling in the
  background, the sea at sea_fps unlocked ran 24-39 fps at normal priority
  and 56-120 fps above normal (140 with nothing else running): the game's
  threads hand work to each other many times a frame, and at normal
  priority each hand-off waited behind the compilers.

- **0056-texcoord-routed-past-fvf-sets** (`src/hle/hle_d3d8_state.c`). Fixes
  a regression from 0053. A draw read back from routed arrays under an FVF is
  laid out with only the FVF's coordinate sets (v9 .. v9 + ntex - 1), so a
  stage past them has no coordinates of its own in the vertex. 0053 sent such
  a stage to its own set anyway, and it read zeros. The game draws its
  characters' heads from prebuilt push buffers under a one-set FVF, with a
  reflection on stage 0 and stages 1 and 2 both naming set 0: hair, beards
  and the governor's wig came out as one smeared texel (the governor's face
  covered by his beard texture). Such a stage now reads the attribute of an
  earlier stage that names the same set; under a declaration nothing changes.

- **0057-third-party-dear-imgui** (`third_party/imgui`, new). Dear ImGui
  1.91.9b (MIT, its `LICENSE.txt` beside it), core files only: no backend,
  no demo. Vendored rather than a submodule because the toolkit's
  submodules are upstream's to choose and the release builds only what a
  patch puts in the tree. Used by 0058 for fonts, text and draw lists.

- **0058-settings-menu-panel** (`src/d3d/d3d8_menu.cpp` new,
  `d3d8_overlay.c/.h`, `src/d3d/CMakeLists.txt`, `src/hle/hle_settings_menu.c`,
  `hle_settings.h`, `hle_d3d8.c`, `src/input/input_bindings.c/.h`,
  `src/config/recomp_config.c/.h`). The F2 menu redrawn as a panel at the
  window's own resolution, through rhi.h (D3D11 and Vulkan alike): tabs
  (Display, Game, Controls, About), each row tagged "Applies now" or "After
  restart" (and "Experimental", "Changed"), dots for where the value sits
  with the default ringed, and the selected row described on the right.
  LB/RB (or the triggers, Black/White; Tab, PageUp/PageDown) switch tabs, Y
  (Delete) puts the default back, Resume and Quit game sit at the bottom,
  and the mouse works while it is open (it is given back from mouse look and
  shown). The game keeps running behind it. New setting `vibration`
  (`RECOMP_VIBRATION`, 0-150 %, default 100; 0-100 % in steps of 10 since
  0066) scales the pad's rumble, live.
  `recomp_config_default(key)` says what a key is when the file does not
  set it. If the panel's renderer cannot start, the old text panel is drawn.

- **0059-builder-log-path-first** (`tools/builder/src/main.rs`). When a step
  of the player's build fails, the launcher shows the builder's message in a
  box of a few lines. The message ended with the whole log's path after 25
  lines of output, so the box cut it off and players could not tell where the
  log was. The path now comes first: `The whole log is in
  %LOCALAPPDATA%\xboxrecomp\builds\<title id>\build.log`, then the last lines.

- **0060-vsync-setting** (`src/d3d/d3d8_device.c`, `d3d8_xbox.h`,
  `src/hle/hle_d3d8.c`, `hle_settings.h`, `hle_settings_menu.c`,
  `src/config/recomp_config.c/.h`, `src/launcher/launcher.c/.h`). New setting
  `vsync` (`RECOMP_VSYNC`, default on), a live row in the F2 Display tab and
  a launcher row; the launcher window is one row taller (862 high) so the
  ninth Video row's help no longer runs into the footer. The game's device always presented with interval 0 (the
  flip gate paces the game, not the present), and in fullscreen the D3D11
  swap chain presents those with ALLOW_TEARING for variable refresh. A scene
  set to 144 or unlocked runs at about the monitor's 144 Hz, so frames that
  came sooner than the monitor's fastest refresh were shown mid-scan: tearing
  even with G-SYNC on. With `vsync` on each present uses interval 1 (D3D11)
  or FIFO (Vulkan, whose swap chain is remade on the switch), so a frame
  waits for the refresh; with variable refresh only the frames faster than
  the display wait. `xbox_D3D8SetVsync` is called only by the HLE device,
  so `d3d8_replay` still never waits.

- **0061-settings-menu-restart-note** (`src/d3d/d3d8_menu.cpp`,
  `d3d8_overlay.h`, `src/hle/hle_settings_menu.c`). The F2 panel no longer
  shows "Applies now" / "After restart" under each row (Sorin's feedback on
  0058): a row with no other tag shows its label centred, and the
  description pane on the right says "Restart the game for this to take
  effect." only for a setting that needs a restart. The "Takes effect" line
  in the pane is gone. Numbered 0061 because the VSync patch (PR #66) takes
  0060; it applies with or without 0060.

- **0062-build-screen-progress** (`src/launcher/` launcher.c, launcher.h,
  launcher_theme*.c/.h, launcher_win32.c, launcher_sdl.c, CMakeLists.txt;
  `tools/builder/src/main.rs`, `tools/recomp/translator.py`,
  `tools/release/make_release.py`). The self-building release's first-run
  screens.
  - **Cancelling.** Neither a pad's B nor Escape cancels a build any more
    (both are the "back" a player presses without thinking, and a cancelled
    build starts over). The CANCEL button (a click) and closing the window
    still do.
  - **Progress.** The bar used to sit at one figure through the whole
    translation. tools.recomp prints its "[n/N] translated" lines when
    `RECOMP_PROGRESS=1` (the builder sets it), the builder reads its stderr
    as well as stdout, CMake's configure moves the bar a line at a time, and
    the stage weights are a measured Pirates build (133 s: files 3.5 s,
    translation 44 s, configure 24 s, compile 62 s).
  - **Steps and time left.** The six steps are shown with each one's time,
    with the time so far and an estimate of the time left (from how fast
    the bar moved since the game's files were ready, eased so it does not
    jump).
  - **The sea look.** A recipe's `"look": "sea"` (release/pirates.json) puts
    the disc, build and done screens in brass on dark sea blue, the F2
    menu's colours: the game's name in a serif (Georgia; the desktop's serif
    on Linux; macOS keeps its system face), a rope trim, a brass bar, the
    steps as ports along a sea route, "Set sail" when it is built, and a
    footer with the version and links (Show log, Open logs folder, and the
    recipe's `"home_url"`). The settings tabs keep the toolkit's look. New
    theme calls: theme_set_look, theme_set_serif, theme_fill(_vgrad),
    theme_disc, theme_diamond, theme_hline, theme_hdash, theme_rope; and
    lhost_open (ShellExecute, SDL_OpenURL).

- **0063-resolution-by-height-native-default** (`src/config/recomp_config.c`,
  `.h`, `src/d3d/d3d8_display.c`, `.h`, `src/launcher/launcher.c`,
  `launcher_sdl.c`, `src/hle/hle_settings_menu.c`, `src/host/host_sdl.c`,
  the config smoke test). The resolution was a whole multiple of the
  console's 640x480, so the launcher offered 1920x1440 and 2560x1920
  where a player looks for 1920x1080 (Sorin, 22 Nov). New setting
  `resolution` (`RECOMP_RESOLUTION`): the picture's height in rows, or
  `native`, the default, the tallest picture of its shape the primary
  display holds (`EnumDisplaySettingsW` on Windows, SDL's desktop mode
  elsewhere). The scene is rendered that tall and as wide as the guest's
  frame is at that height, so the scale need not be whole (1080 is 2.25x);
  every path from guest pixels to scene pixels was already a ratio, and the
  resolve already filtered any ratio. The launcher and the F2 menu offer
  native, 480 (console), 720, 1080, 1440, 2160, 2880 and 4320, named at the
  shape the picture will have (1920x1080 in widescreen, 1440x1080 at 4:3).
  `resolution_scale` is still read from a file without `resolution` (above
  1 it is 480 x it rows; 1, the old default, is native) and from
  `RECOMP_RES_SCALE`. Also `RECOMP_TITLE_DEFAULT_WIDESCREEN`: a title's
  widescreen default, which this game sets to on.

- **0064-settings-menu-no-changed-tag** (`src/hle/hle_settings_menu.c`,
  `src/d3d/d3d8_menu.cpp`, `d3d8_overlay.h`). Sorin's feedback on the F2
  panel: a row no longer gets a "Changed" tag when its value is not the
  default (the ringed pip still marks the default), and the footer no
  longer counts the changes that wait for a restart (nor does the text
  fallback panel); the description pane (0061) already says when a
  setting needs one. The unused `D3D8_MENU_TAG_CHANGED` and the restart
  counter are removed.

- **0065-settings-menu-card-style** (`src/d3d/d3d8_menu.cpp`,
  `d3d8_overlay.h`, `src/hle/hle_settings_menu.c`). Sorin asked for the F2
  panel to look like the menus other recomps use. Filled tabs (the current
  one in brass, no LB/RB pills); a card per setting with the value between
  arrows at the right and a small "default" under it when it is the
  default (no pips); section headings in brass at the label's size; the
  description pane shows only the setting's text, the restart note (0061)
  and any warning; the footer's pad hints are gone and the buttons are
  Continue and Quit game at the bottom right. Same colours, same fonts,
  same input; Resume is renamed Continue in the text fallback too.

- **0066-vibration-ten-percent-steps** (`src/hle/hle_settings_menu.c`,
  `src/input/input_bindings.c`, `input_bindings.h`). Sorin asked for the
  vibration strength to go from 0 to 100 % in steps of 10 (Off, 10%, ...,
  100%) instead of 0-150 % in steps of 25. The value is clamped to 0-100
  and rounded to the nearest 10 wherever it is read or set, so an older
  `pirates.ini` still loads (25 is 30 %, 75 is 80 %, 125 and 150 are
  100 %). A menu item can now hold up to 12 values.

- **0067-settings-menu-hud-layout** (`src/hle/hle_settings_menu.c`). A
  "HUD layout" row in the F2 Display tab, under Widescreen: Anchored to
  edges (`hud_layout = edges`, the default) or Centered 4:3 (`centered`).
  A title row (shown only when the title's settings know the key) that
  applies at once: the game's widescreen HUD test (`pirates_hud_edge` in
  `src/recomp_manual.c`) reads the key itself and, when centered, leaves
  the HUD where the game draws it. Title rows (also sea_fps, battle_fps,
  town_fps) now show the environment-variable tag and warning like every
  other row: the variable wins over the menu for them too, and the menu
  used to hide that. Applies on top of 0066.

- **0068-offscreen-target-scale** (`src/d3d/d3d8_device.c`,
  `d3d8_resources.c`, `d3d8_internal.h`, `d3d8_xbox.h`,
  `src/hle/hle_d3d8.c`, `src/hle/hle_settings_menu.c`). Sorin asked for
  sharper ship reflections at sea. The game draws them into small render
  target textures (256x256 and 512x512) that the sea samples through
  `PSDistortReflections_XB`; only screen-sized targets were drawn at the
  scene's resolution. `xbox_D3D8SetOffscreenScale(w, h, scale)` names a
  target size to draw at 2-8 times its size on the host; the texture keeps
  the title's size everywhere else, and the viewport, scissor and clears
  already scale by the target's host size. A pass into such a target gets
  a stand-in depth of the host size (the host refuses a depth of another
  size), never a title-sized depth texture. `RECOMP_D3D8_RT_SCALE` overrides
  it for tests (`2`, or `4@256x256,512x512`). The F2 Display tab gets a
  "Water reflections" row (Console, Sharp, Sharpest: the game's
  `water_reflection` = 1, 2 or 4, applied at the next start, set in
  `src/main.c`).
  The same patch fixes how a bump source in an unsigned format is
  filtered (`d3d8_combiners.c`): the NV2A makes each texel signed before
  it filters, and the translator filtered first, so neighbours either side
  of 0x7F/0x80 blended into an offset of nearly the whole range. At the
  console's size that hardly showed; drawn larger, the reflection's
  distortion pass broke into blocks (2x) and streaks (4x). The four texels
  are now read at their centres, made signed and blended in the shader.

- **0069-settings-menu-title-rows-by-default** (`src/hle/hle_settings_menu.c`).
  A title's F2 row was shown only when `pirates.ini` already held its key.
  A file last saved before the key existed (an older launcher's save) lacks
  it, so new rows such as Water reflections never appeared and could not be
  set. A row is now shown when the title's settings header gives the key a
  default as well.

- **0070-reflection-clearer-and-mirror** (`src/d3d/d3d8_device.c`,
  `d3d8_combiners.c`, `.h`, `d3d8_internal.h`, `d3d8_xbox.h`,
  `src/hle/hle_settings_menu.c`). Sorin wanted a better reflection, not
  only a sharper one. The game's sea (`PSOceanWaterEMBM`) lerps the
  reflection in at 0.4 under an alpha of 0.6, about 24%, over a target
  cleared to black, so dark parts such as the hull add nothing; the ripple
  pass moves each texel up to 0.06 of the target (BUMPENVMAT -0.06, noise
  tiled 4x). `xbox_D3D8SetOffscreenEffect(w, h, bump_scale, mirror)`: a
  bump-environment stage sampling a render target texture of that size has
  its bump matrix scaled, and, while the draw goes anywhere but such a
  target, the texel any stage samples from it (the sea's is a plain
  projected stage) is laid over the combiners' result with weight
  `mirror` times its green/blue brightness x2 (the black clear adds
  nothing, and neither does the red clear of the ripple target's strip
  that its quad leaves uncovered; x6 drew a dark fringe at the edges;
  `RECOMP_D3D8_MIRROR_GAIN` overrides the 2 for tests), solved for the
  draw's SRCALPHA/INVSRCALPHA blend. The F2 row's values
  become Console, Clearer and Mirror (`water_reflection` 1, `clear`,
  `mirror`; 2 and 4 read as `clear`): both draw the 256x256 targets 4x
  and ripple them a third as much, Mirror at weight 0.6. The 512x512 dialog
  backdrop is no longer scaled.

- **0071-settings-menu-menu-rate** (`src/hle/hle_settings_menu.c`). The F2
  Display tab's "Frame rate by scene" group gets a "Menus" row for the
  game's `menu_fps` (60 (off), 90, 120, 144, 240, Unlocked; applies at
  once): the front end's frame rate, paced in `src/recomp_manual.c`.

- **0072-water-reflection-console-or-improved** (`src/hle/hle_settings_menu.c`).
  Sorin did not like Mirror and asked for two values: the F2 row is now
  Console (`1`) and Improved (`clear`). `mirror`, `2` and `4` from an older
  file show as Improved, which is how the game reads them. The mirror
  composite (0070) stays in the toolkit; the game uses it only when
  `RECOMP_PIRATES_MIRROR_WEIGHT` is set, for tests.

- **0073-settings-menu-duel-rate** (`src/hle/hle_settings_menu.c`). The F2
  Display tab's "Frame rate by scene" group gets a "Sword duels" row for
  the game's `duel_fps` (30 (off), 60, 90, 120, 144, 240, Unlocked; applies
  at once), after "Sea battles": the duel's frame rate, paced in
  `src/recomp_manual.c`.

- **0074-settings-menu-dance-rate** (`src/hle/hle_settings_menu.c`). A
  "Dancing" row after "Sword duels" for the game's `dance_fps` (60 (off),
  90, 120, 144, 240, Unlocked; applies at once): the dancing's frame rate,
  paced in `src/recomp_manual.c`.

- **0075-screenshot-key-png** (`src/d3d/d3d8_screenshot.c` and `.h`, new;
  `src/d3d/d3d8_device.c`, `d3d8_xbox.h`, `CMakeLists.txt`;
  `src/hle/hle_d3d8.c`, `hle_settings_menu.c`; `src/host/host.h`,
  `host_sdl.c`; `third_party/stb/stb_image_write.h`, new, public domain or
  MIT). **F12** saves a screenshot as a PNG beside the executable, named
  `screenshot_YYYY-MM-DD_HH-MM-SS.png` (`_2`, `_3` for more in the same
  second). `xbox_D3D8ScreenshotNext(path)` asks for the next presented
  frame; `present_scene` reads the swap chain back after the display
  resolve and before the corner line, the settings menu and the touch
  controls are drawn, so the file holds the game's picture alone, at the
  size it reaches the screen and without the bars. The PNG is compressed
  and written on a thread of its own (under `.part` until whole), so the
  game does not stop for it. The F2 About tab lists the key. F11's BMP and
  frame capture for bug reports are unchanged.

- **0076-texcoord-routed-past-declaration-sets** (`src/hle/hle_d3d8.c`,
  `src/hle/hle_d3d8_state.c`). 0056's rule for declarations too. A routed
  draw under a fixed-function declaration is gathered with only the
  coordinate registers the declaration lists, so a stage past them read
  zeros. In the dancing minigame the dancers' heads (the player's hair and
  face) come from push buffers under a two-set declaration (v9, v10) with a
  reflection on stage 0 and stages 1-3 at set 0: stages 2 and 3 were sent to
  sets 2 and 3 and the hair was drawn as stripes. `hle_d3d8_shadow_texcoord_sets`
  now says which sets the host vertex carries (an FVF's first ntex, a
  declaration's v9-v12, all four under a vertex program), and a stage with
  no set of its own reads an earlier stage's that names the same set.
  Numbered 0076: 0073 is the duel row, 0074 the dance row and 0075 the
  screenshot key.

- **0077-fps-overlay-key-f8** (`src/hle/hle_d3d8.c`, `hle_settings_menu.c`,
  `hle_settings.h`, `hle_d3d8_record.h`; `src/host/host.h`, `host_sdl.c`;
  `src/config/recomp_config.c`; `src/launcher/launcher.c`;
  `src/kernel/xbox_memory_layout.c`). The frame-rate counter toggles with
  **F8** instead of F9 (Windows shadow window and the SDL shell alike).
  F8 was bound to nothing; F2, F10, F11 and F12 keep their jobs. The F2
  About tab, the setting's help line, the `pirates.ini` comment and the log
  line say F8. F9 no longer toggles the frame-rate counter.

- **0078-headless-window-cloaked** (`src/hle/hle_d3d8.c`). A headless run
  (`RECOMP_HEADLESS=1`, 0022) also cloaks its window (`DwmSetWindowAttribute`
  `DWMWA_CLOAK`, from dwmapi.dll looked up at run time) before showing it.
  Off every monitor was not enough: Windows still drew it, faded, at the top
  left of the desk where Sorin was working. A cloaked window is still a shown
  window to the game and its device, so frames are presented and timed as
  before; DWM leaves it out of the picture. Normal play and plain
  `RECOMP_WINDOW_BACKGROUND=1` runs are unchanged.

- **0079-settings-menu-land-rate** (`src/hle/hle_settings_menu.c`). The F2
  Display tab's "Frame rate by scene" group gets a "Land battles" row for
  the game's `land_fps` (30 (off), 60, 90, 120, 144, 240, Unlocked; applies
  at once), after "Sea battles": the land battle's frame rate, paced in
  `src/recomp_manual.c`. Numbered 0079: 0076 to 0078 are taken (0078 is the
  headless window fix).

- **0080-settings-menu-sneak-rate** (`src/hle/hle_settings_menu.c`). The F2
  Display tab's "Frame rate by scene" group gets a "Town sneak" row for the
  game's `sneak_fps` (30 (off), 60, 90, 120, 144, 240, Unlocked; applies at
  once), after "Land battles": the town sneak's frame rate, paced in
  `src/recomp_manual.c`.
- **0082-hdr-output** (`src/d3d/rhi_d3d11.c`, `rhi.h`, `rhi.c`,
  `rhi_backend.h`, `d3d8_device.c`; `src/config/recomp_config.c`, `.h`;
  `src/hle/hle_d3d8.c`, `hle_settings.h`, `hle_settings_menu.c`). HDR
  output, off by default: settings `hdr`, `hdr_brightness` (paper white,
  nits) and `hdr_peak` (`auto`, `off` or nits), live from three rows in a
  new "HDR" group of the F2 Display tab. While it is on and the window's
  monitor is in HDR mode (`IDXGIOutput6::GetDesc1`, looked at again every
  second while HDR is asked for, through a factory remade when it goes out
  of date; a failed switch is retried after 10 and 20 s), the D3D11
  flip-model swap chain is resized to R16G16B16A16_FLOAT with the scRGB
  colour space, and `rhi_swapchain_view` hands out an 8-bit target of the
  same size instead of the back buffer, so every pass draws as before. At
  the present one full-screen pass decodes it with a 2.2 gamma, puts white
  at paper white and stretches luminance above 0.55 (linear) smoothly up to
  the peak. `rhi_swapchain_mark_scene` (called from `present_scene` before
  the overlays) copies the game's picture, and pixels the overlays changed
  are not stretched. `rhi_swapchain_readback` reads the 8-bit target, so
  screenshots and the headless tests are unchanged. The context state is
  saved and put back around the pass. SDR (off, or Windows HDR off) is the
  old path exactly. Test switches: `RECOMP_HDR_FORCE=1` makes the swap
  chain HDR on any monitor; `RECOMP_HDR_PROBE_PIXEL=x,y` logs that back
  buffer pixel in nits each second. Vulkan has no HDR output. Numbered
  0082: 0080 is the town sneak row; the F2 restyle came after, as 0083.


- **0083-settings-menu-restyle-debug-tab** (`src/d3d/d3d8_menu.cpp`,
  `src/d3d/d3d8_overlay.h`, `src/hle/hle_settings_menu.c`). The F2 menu in
  the launcher's "sea" look, at the panel size it had before: a navy panel
  lit from the top, the title in brass serif capitals, the tabs as small
  capitals on the right with the current one a brass button, a brass rope
  under the header, one card per setting (two values side by side with the
  current one in brass, more between brass arrows; a two-value row whose
  names do not fit uses arrows), section headings in brass small capitals,
  a card describing the selected setting (its default, "Experimental",
  when it applies and any warning as notes behind a bar), and Continue /
  Quit game and the pad's keys in the footer. (The first version of this
  patch, PR #94, covered the whole window in grey; Sorin asked for the
  launcher's look at the old size.) A new Debug
  tab, last, holds "Frame rate by scene" (the scene rows that were on
  Display, each now No override, the console's rate, 60 ... 240 or
  Unlocked); Display's "Frame rate" group gets "Frame rate" for the game's
  `game_fps` (Console (30), 60 ... 240, Unlocked) over Frame rate cap and Frame
  interpolation. `D3D8MenuRow.other` (a two-value row's other name) and
  `D3D8Menu.info_tags` are new. Its "Town sneak" row (0080) moves to the
  Debug tab with the others. Numbered 0083, after the HDR output (0082); the HDR group on
  Display keeps its rows.

- **0084-launcher-home-and-updates** (`src/launcher/launcher.c`, the three
  `launcher_theme_*.c` text backends, `launcher_theme.c/.h`,
  `tools/builder/src/update.rs` (new), `tools/builder/src/main.rs`,
  `Cargo.toml`/`Cargo.lock`, `tools/release/make_release.py`). A
  self-building release opens on a Home tab (Play, the installed version,
  its release notes) and updates itself from GitHub. The recipe's
  `update_repo` goes into release.json with `release_name` and `platform`.
  `xboxrecomp-build update-check` asks GitHub's API for the latest published
  release (through the system's curl, so no TLS in the builder) and writes
  update.json, notes-latest.txt and notes-installed.txt to the player's
  folder; `update-fetch` downloads `<release_name>-<version>-<platform>.zip`
  into the release's own `.update` folder, refuses it unless its SHA-256
  matches the digest GitHub lists, and unpacks it there (paths outside the
  folder refused). The launcher then moves the release's files to
  `.update/old` and the new ones in (undone if any move fails, or if the new
  launcher cannot be started). `.update/swap.txt` journals the swap (phase
  out / in / undo, the staged folder, the release's own entries; flushed to
  disk and put in place with one rename (swap.tmp, then swap.txt) before
  each phase; undo only starts once "undo" is written), so a launcher started after a crash mid-swap
  finishes it or puts the old files back before it reads release.json, and
  keeps the journal until every move has worked. If that recovery fails,
  the launcher says so and neither checks nor fetches that run, and the
  builder never clears `.update` while swap.txt is there (release.json is
  then read from `.update/old` if need be, so the error shows). Only one
  launcher per release folder recovers, checks, fetches or swaps (a named
  mutex on Windows, flock on the folder elsewhere; a second one waits 10 s,
  then leaves updates alone). The builder's update-check and update-fetch
  run only under that lock: the launcher sets XBOXRECOMP_UPDATE_LOCK_HELD=1
  for the builders it starts, and they refuse without it. It leaves an
  `update-rebuild` marker in the player's folder and starts the new
  launcher, which rebuilds the game from the remembered disc (the builder's
  carry_saves keeps the saves; pirates.ini is in the player's folder). The
  next check deletes `.update` (unless a journal is pending). Banner with Update / Skip this version, "A
  new version is out"; the About tab has "Check for a new version when the
  launcher starts" (on) and "Install new versions without asking" (off),
  kept in update.txt in the player's folder. The whole release now uses the
  release's look (sea), settings tabs included; the tab underline is brass
  in it. `theme_text_wrapped` returns the wrapped text's height. Test
  switches: `RECOMP_LAUNCHER_NO_UPDATE_CHECK=1` skips the check on start,
  `RECOMP_LAUNCHER_TAB=home|video|input|link|about` opens on a tab (for
  `RECOMP_LAUNCHER_SHOT`). Disabled on macOS (the release is an app
  bundle); Linux releases are .tar.xz, so there it links to the release
  page instead of installing.

- **0085-launcher-title-look-icon-scale** (`src/launcher/CMakeLists.txt`,
  `launcher.c/.h`, `launcher_sdl.c`, `launcher_win32.c`,
  `launcher_theme.c/.h`, `launcher_theme_gdi.c`,
  `tools/release/make_release.py`). One launcher, one look:
  `recomp_add_launcher(... LOOK sea HOME_URL <url>)` gives a launcher built
  beside the game (a developer's build, "Play latest") the release's sea
  look, so its settings tabs look like the first-run build screens instead
  of the toolkit's green dashboard. Without release.json it has no Home tab
  and no builder log, so its footer reads "Dev build" and shows only the
  GitHub link. `ICON <file.ico> ICON_RGBA <header.h>` give the launcher the
  title's own icon (Windows resource id 1; SDL window icon); the recipe's
  `icon_png` becomes the release's icon.png. The row arrows and the dim
  green follow the look (brass at sea). On Windows the launcher now follows
  the display's scaling, per monitor (per-monitor DPI awareness v2, resized
  on `WM_DPICHANGED`): the window and text are 900x862 units times that
  display's scale (times `LAUNCHER_ZOOM`, 1.0), shrunk only to fit its work
  area (and kept inside it, also after a drag to another display); before,
  it was drawn at 100% whatever Windows said, so it was small on a 4K
  screen at 150%. Mouse positions map to the unit the pixel lies in.
  The sea background is drawn once a size and copied each frame. The
  launcher's .rc depends on the .ico (`OBJECT_DEPENDS`), make_release checks
  `icon_png` (decoded through: a whole, square, 8-bit RGB or RGBA PNG) before replacing anything and builds the Mac .icns from it. The About panel is a little taller so its note fits.
  The settings are two tabs now: Video (resolution, widescreen,
  fullscreen, variable refresh, VSync, HDR, HDR brightness, HDR
  highlights, the counter) and Graphics (texture sharpness, the title's
  own rows, the frame rate cap, interpolation). `ROWS <header.h>` names a
  title's `launcher_title_rows[]` (`LauncherTitleRow`, launcher.h): lines
  of its settings file, read and written through the new
  `recomp_settings_title_value`/`_set` (recomp_config.h); a value set by
  hand that is none of a row's is kept unless the row is moved.
  This project passes LOOK sea, its GitHub page, `src/launcher_rows.h`
  (Frame rate, HUD layout, Water reflections, as F2's Display tab has
  them) and the Jolly Roger in
  `src/icon` (made from Sorin's flag image by `tools/icon/make_icon.py`).

- **0086-settings-menu-darker-blue** (`src/d3d/d3d8_menu.cpp`). The F2
  menu's navy a shade darker (panel, cards, buttons, lines, and the dim
  over the game 0.45 -> 0.55), as Sorin asked; brass and text unchanged.

- **0087-launcher-no-syslink-tab** (`src/launcher/CMakeLists.txt`,
  `launcher.c`, `src/config/recomp_config.c`). `recomp_add_launcher(... NO_SYSLINK)` leaves the System
  Link tab out: tabs are laid out, cycled (LB/RB, Tab/Shift+Tab) and
  clicked over the shown ones only, and `RECOMP_LAUNCHER_TAB=link` falls
  back to the first tab. A save copies the `syslink*` values from the file
  as it is at that moment (what F2 or a hand edit put there while the
  launcher was open), rather than from when the launcher started; the
  defaults if the file has been deleted (ENOENT), and no save at all (the
  launcher's save error) on any other failure. `recomp_settings_read` now
  returns 0, with the defaults, when a read fails part-way (`ferror`)
  instead of handing back half the file, and `syslink_remote` (the peer of
  a hand-made `syslink = udp` pair) is read and written back instead of
  dropped by every save. It and `syslink_host` hold 255 characters, as
  the runtime's endpoint does.
  Pirates uses it (Sorin asked, 2026-12-01).

- **0088-anisotropic-filtering-label** (`src/launcher/launcher.c`,
  `src/hle/hle_settings_menu.c`). The `anisotropy` row is called
  "Anisotropic filtering" in the launcher and F2 (was "Texture sharpness"),
  as Sorin asked: it is exactly that, the renderer switches linear-filtered
  samplers to anisotropic at the chosen level (`d3d8_states.c`).

- **0089-bumpers-as-triggers-from-file** (`src/input/input_bindings.c`).
  The bumpers-as-triggers defaults (0040, 0041) lived only in the built-in
  bindings, and a bindings file replaces every control it names. The
  launcher's Input tab saves its own defaults as the Xbox's layout (LB on
  Black, RB on White, LT and RT only on the triggers), so after a save LB and
  RB were Black and White everywhere and the pause menu's tabs, which turn
  with the triggers, did not turn with them. Now, where a file names Black
  (White) and binds the left (right) bumper to it, every such source gets the
  same two jobs as in the defaults: the trigger unless the title's bumper
  test says Black and White now (sailing); the trigger keeps its other
  sources. Left as the file says when the file binds that bumper to either
  trigger itself, when it unbinds the trigger (`"none"` or `[]`), and when
  the trigger has no room for another source. A file that puts a bumper on
  the other trigger (with or without Black and White in it) also takes it
  off this side's trigger when that one is the defaults', so the automatic
  bindings never add a second trigger to a press; a file that binds one
  bumper to both triggers itself keeps that. An `[INPUT] controller N: LB
  ...` line says which happened. Sorin asked for LB and RB in the start menu
  (2026-12-01).

- **0090-vertex-edit-hook** (`src/d3d/d3d8_device.c`, `src/d3d/d3d8_xbox.h`,
  `src/d3d/d3d8_internal.h`, `src/hle/hle_d3d8_record.c`).
  `xbox_D3D8SetVertexEdit`: in widescreen, before a `DrawPrimitiveUP` or
  `DrawIndexedPrimitiveUP` to the screen is uploaded, the title is shown its
  vertices (as it gave them, before a quad list or fan becomes triangles)
  with the edge test's information (vertex shader handle, stage 0 texture
  size and format, world, view and projection) and room for a copy; to
  change the draw it copies them there, edits the copy and answers nonzero,
  and the copy is drawn. A draw it leaves alone costs no copy. Frame capture
  (F11) records the edited copy, so a replay shows what was on the screen.
  Pirates' 16:9 is anamorphic and keeps its 4:3 shapes, so every icon is
  18.5% wide on the screen, as on a console; a viewport cannot narrow the
  button icons, which are letters inside a line of text, so the title
  narrows each icon quad about its own middle (`pirates_round_icons` in
  `src/recomp_manual.c`, off with `RECOMP_PIRATES_ROUND_ICONS=0`). Sorin
  asked for round A and B prompts and icons (2026-12-03).

- **0091-stereo-voice-centre-off-stereo-devices** (`src/hle/audio_speakers.c`,
  `src/hle/audio_output_xaudio2.cpp`, `src/hle/audio_output_sdl.c`). A
  stereo voice's mix bins take its channels in turn, so Pirates' tavern
  music (a stereo voice on all six speaker bins) puts its left channel alone
  on the centre. On a device with no centre speaker, the fold put that
  centre into both fronts, which crossed the left channel into the right
  speaker and squeezed the music close to mono. Measured against Sorin's
  xemu recording of the tavern: left/right correlation 0.81-0.92 here
  against 0.40-0.71 in xemu, and in xemu the music's left reaches only the
  left speaker. Now, on a device with both fronts and no centre speaker,
  a stereo voice heard directly has its centre folded by
  `recomp_audio_scale_stereo_centre` itself, each side at its own level.
  The speaker on the channel's own side loses the centre as far as the
  channel reaches its own side (fully at the centre's level, not at all
  at a quarter of it, and slowly enough that turning the front up never
  makes the speaker quieter) and the other channel feeds the centre
  nothing; a shared centre (the other channel at half this one's or more)
  folds whole on both sides. The other channel's fronts never change it.
  The crossfeed into the other speaker is also kept as far as the other
  channel does not reach its own front, so both speakers keep a feed.
  A channel reaches a speaker through its front send and, on a device
  with no back or side speaker on that side, its back send at -3 dB, as the fold
  itself counts it. Every condition is faded in, so no fade of any send
  steps the level. Mono voices, mix-in buffers, other layouts and 5.1 devices fold as
  before.
  `RECOMP_AUDIO_CENTRE_FOLD=1` brings back the old fold; it is read once
  when the output starts. Sorin asked for the
  stereo mix fix (2026-12-03).

- **0092-settings-menu-hold-to-repeat** (`src/hle/hle_settings_menu.c`).
  Holding up or down in the F2 menu (D-pad, left stick, or the arrow keys
  through the keyboard's default bindings) repeats, as menus do: one step
  on the press, then after 400 ms (`REPEAT_DELAY_MS`) a step every 80 ms
  (`REPEAT_EVERY_MS`) until it is let go. Each repeat counts from the
  sample that took it, so a late sample never brings two steps closer than
  80 ms; letting go of the repeating direction while the other is held
  hands the repeat to the other after a fresh delay; and a hold never
  carries over from one opening of the menu to the next. The menu's own clock (`now_ms`, also the Start/Back
  hold-back) is now a monotonic wall clock (`GetTickCount64`,
  `CLOCK_MONOTONIC`) instead of `clock()`, which off Windows counts
  processor time; if that clock cannot be read, nothing repeats and
  Start/Back pass straight to the game. Left and right still step once per press, since most
  rows wrap. Sorin asked for held up/down to repeat (2026-12-04).

- **0093-title-icon-of-its-own** (`cmake/title_icon.cmake`,
  `src/hle/hle_d3d8.c`, `src/host/host_sdl.c`, `src/config/recomp_window_icon.c`). The game's own executable,
  window and taskbar button showed the toolkit's icon (the black X), while
  the launcher already had the Jolly Roger (0085). A title can now set
  `XBOXRECOMP_TITLE_ICON <file.ico>` and `XBOXRECOMP_TITLE_ICON_RGBA
  <header.h>` in its top-level CMakeLists: the .ico becomes its executable's
  icon resource (id 1, with an `OBJECT_DEPENDS` on the .ico as the
  launcher's has) in place of the toolkit's, and off Windows the header is
  the SDL game window's icon, served by `recomp_window_icon_rgba` from
  `xbox_config` (built per title, so a prebuilt engine gets it too). The Win32 game window's class now loads both
  icon sizes from that resource (`RegisterClassExA`, `LoadImageA` at the
  system's large and small icon metrics) instead of only the large one
  through `LoadIconA`. This game sets both to `src/icon/pirates.ico` and
  `pirates_icon.h`, the launcher's icon from Sorin's flag. Sorin asked for
  the game window's icon to be his Jolly Roger (2026-12-04).

- **0094-launcher-update-move-retry** (`src/launcher/launcher.c`).
  The in-launcher update (0084) moves the release's folders aside and the
  new version's in with single renames, straight after unpacking a few
  thousand files. On Windows a folder cannot be renamed while any file in
  it is open, whatever the sharing (`ERROR_ACCESS_DENIED`), and an
  antivirus or the search indexer opens new files to look at them. So
  v0.4.1 to v0.4.2 failed on Sorin's machine with "The new version's
  toolchain could not be put in place" (the swap undid itself, as it
  should) and went through when tried again. A move that fails with an
  access-denied, sharing or lock error is now tried again, waiting 20 ms
  doubling to 500 ms, until 15 s have passed (`UPD_MOVE_WAIT_MS`); the
  undo, the start-up recovery and the journal's own replace go through the
  same retry (the waits are on the window's thread, which dispatches
  nothing meanwhile, so a long one can show "Not responding" until it
  ends). Both swap messages now end with the
  error number ("Windows error 5"). Two holes on the same path are closed:
  a journal that exists but cannot be read is no longer taken as no
  journal (nor is any path recovery cannot look at taken as missing), and
  a folder listing that stops on an error other than the end
  of the folder counts as unread. The journal's deletion is retried and
  checked (left behind, it stops the next update), forward recovery
  fails rather than skips when something already sits where a staged
  entry goes, and the launcher executable now goes out last and the new
  one in first (and, undoing, the old one back first, as a pair), so a
  launcher is in place for the player to restart while the other moves
  run or wait: the new launcher goes in straight after the old one goes
  out, still under the "out" journal, and the launcher's own moves get one
  try, never a wait, except putting a launcher back where there is none,
  which is retried (undoing, the new one goes back in place if the old
  one cannot take it). The "in" journal, written once the new launcher is
  in, gets one try too, and a failed one is undone under the "out" one.
  If neither launcher can be put in place, nothing else is moved, the
  journal stays, and the message says to move the launcher back from
  `.update/old` by hand. After a swap the outgoing launcher tries the
  journal's deletion once and leaves; the new one's start-up recovery
  clears it. Tested with a harness that includes launcher.c and drives
  the swap and recovery on a fake release (held files, crashes mid-swap,
  injected move failures). Sorin reported the failed update (2026-12-04).

- **0095-edge-test-whole-offscreen-targets** (`src/d3d/d3d8_device.c`,
  `src/d3d/d3d8_xbox.h`). The edge test (`xbox_D3D8SetEdgeTest`) and the
  vertex edit (0090) now also see draws to an offscreen target of the size
  the title names with `xbox_D3D8SetEdgeTestTarget(w, h)` (none by default;
  Pirates names 512x512), when it is drawn whole (the viewport all of it);
  the title's move, given in
  the screen's pixels, is scaled by the target's width over the screen's
  (`g_edge_dx` is a float, in the bound target's pixels). Entering a town,
  Pirates! draws the sea once more, its HUD included, into a 512x512
  texture that the town menu fades in over. That pass skipped the edge
  test, so the crew and food rings and the compass sat at their 4:3 places
  in it and jumped in from the screen's edges as the fade began (and the
  icons lost their round shape). Other targets (a reflection, a shadow, one
  drawn in part) are still left alone. Frame replay never re-ran the edge
  test (on the screen either), so a replayed capture still shows the HUD
  at its 4:3 places. Sorin reported the icons moving
  when entering a town (2026-12-04).

- **0096-input-only-with-window-in-front** (`src/input/input_bindings.c`,
  `src/input/input_bindings.h`, `src/input/recomp_pad.c`, `src/hle/hle_d3d8.c`,
  `src/hle/input_host.c`, `src/hle/hle_settings.h`,
  `src/hle/hle_settings_menu.c`, `src/host/host.h`, `src/host/host_sdl.c`,
  `tests/input_focus`).
  Keys, pads and the mouse reach the game only while its window is in
  front. The keyboard was read with `GetAsyncKeyState` and the pads through
  XInput and SDL with background events on, so a game behind another
  window was still played by the keys and the pad being used elsewhere.
  The window now gives the bindings a focus test
  (`recomp_bindings_set_focus_test`). On Windows it needs both the flag the
  window's thread sets from `WM_ACTIVATE` and `GetForegroundWindow` naming
  the window (asked at most every 5 ms, timed on the performance counter), so another program taking the
  front counts at once even when the window's thread is busy; elsewhere it
  is `host_window_has_focus`. While it says no, `recomp_bindings_sample`
  returns 2 and a neutral pad on a port that has a device (still
  connected), as it does for a read the window lost the focus in the
  middle of, and mouse look's motion and smoothing are dropped. Each focus
  loss (`WM_ACTIVATE` inactive, or the host's new `on_focus` callback off
  Windows) goes to `recomp_bindings_focus_lost`, which lets go of the mouse
  with nothing left of its turn and moves on a count
  (`recomp_bindings_focus_losses`), so a sampler that took no sample while
  the window was behind still knows. The F2 menu's pointer ignores the
  mouse passing over the window, its wheel and a press while another window
  is in front, and a press there does not take the pointer for mouse look
  (`recomp_bindings_input_in_front`); a click on a window that can take the
  focus brings it to the front first, so it still counts, and a release
  always arrives; on Windows a press asks the window manager afresh rather
  than the 5 ms answer. On SDL hosts a press or mouse motion without the keyboard focus (X11
  can send them) is dropped the same way. After a focus loss `input_host.c`
  drops a lone Start or Back of the person's that the F2 menu was holding
  back (`hle_settings_menu_cancel_tap`), keeps one still held away from the
  game until a sample in front sees it let go, all under one lock with the
  menu; a tap a script began, or a button it is pressing, is kept. With
  `background_input` a loss is not counted, so nothing is dropped. With `pad_follow_input` a pad used for another
  program does not become controller 1. The title lists `background_input`
  among its settings (Pirates: `src/settings_title.h`) so a launcher save
  keeps it. The overlay and menu keys (F2, F8, F11, F12) were already read
  only in front. A script's input (`RECOMP_INPUT_LIVE`, `RECOMP_INPUT_SEQ`,
  `RECOMP_FAKE_INPUT`) is added after the sample and still arrives, and a
  headless run never read the devices. `background_input = 1`
  (`RECOMP_BACKGROUND_INPUT=1`) reads them whatever is in front, as before.
  `[INPUT] window in front` / `in the background` lines log each change.
  Sorin asked for it (2026-12-04).
- **0097-update-keeps-player-files** (`src/launcher/launcher.c`,
  `tools/builder/src/main.rs`).
  An in-launcher update leaves the player's own files in the release folder
  alone. The swap used to move every entry of the folder to `.update/old`,
  which is deleted afterwards, so a disc image kept beside the launcher went
  with it, and the rebuild every update starts then failed on the remembered
  path (Sorin, v0.4.3 to v0.4.4). Now only the entries the new release also
  has go aside: the very same name, or another
  spelling only when the volume itself resolves the new name to it (a
  case-insensitive volume; on an NTFS folder made case-sensitive or a
  case-sensitive Linux volume, readme.txt beside a new README.txt stays),
  and a swap stops before
  moving anything if something else already sits where a new entry goes.
  Anything else stays where it is, including an entry an older release
  shipped and the new one dropped. A new release with an entry named `end`
  (the journal's list terminator) or with a line break in a name or in the
  release folder's path is refused. The journal lists the new
  release's entries after the first `end`, so undoing a swap (or recovering
  one a crash cut short) moves back to staged only those and never the
  player's files; a journal written by an older launcher, without that
  list, is read as before. Recovery looks only at the entries the journal
  names, so any number of the player's files can sit beside the release,
  and a list of exactly 128 entries reads back whole. The builder also builds from the game folder it
  extracted when the image recorded in source.json is gone (same path, an
  image rather than a folder, `game/default.xbe` there): an image is
  extracted whole into place once, and the disc check still reads its
  default.xbe, so a moved or deleted image no longer needs choosing again.
  Only a missing image falls back (any other error is reported). A new
  game folder's record goes to source.next.json before game.partial is
  renamed into place and to source.json after; with a next record left by a
  stopped run, game.partial still there means the folder is the old one
  (source.json), gone means it is the next one, so neither is taken for
  the other's extraction and neither is lost. A build settles such a record
  first (settle_source), before anything touches game.partial, and puts a
  whole game.partial in place when the old game folder was already gone.
  A new game folder replaces the old one by renaming the old one to
  game.old first (put back, or removed, by the next settle), so the game
  folder is never half deleted. The launcher passes `--source` only for a
  disc the player typed, pasted or picked (or a relink); a build from the remembered disc, as after an update, leaves the
  choice to the builder's settled record. Left open:
  on POSIX a file another program creates in the release folder between
  the swap's check and its move is replaced (no atomic no-replace rename
  yet); on a case-insensitive Linux/macOS volume, a crash mid-swap where
  the new release renames an entry by case alone may need the player to
  finish by hand.
  The fix takes effect for updates made by a launcher that has it: the
  update to the release that brings it still runs the old swap.
- **0098-game-window-to-front** (`src/launcher/launcher_win32.c`,
  `src/launcher/launcher.c`, `launcher.h`, `launcher_sdl.c`, `src/hle/hle_d3d8.c`).
  The game opens in front when Play is pressed in the launcher. The
  launcher closed straight after starting the game, seconds before the
  game's window opened, so nothing in front had the right to give it the
  front: Windows often opened it behind whatever came up when the launcher
  went, and with input read only in front (0096) the pad did nothing until
  the window was clicked. Now, after Play, the Windows launcher stays open
  but disabled (no clicks, keys or pad, `launcher_tick` not run) until the
  game shows the window it is drawn in (by class: the renderer's, not a
  `RECOMP_FB_WINDOW` preview or a `RECOMP_FMV_HOST` movie window), and if the launcher is still the
  foreground process then (the person has not clicked elsewhere) it puts
  that window in front itself, unless the window is `WS_EX_NOACTIVATE` (a
  background run), then closes; it gives up after 30 s or when the game
  exits, destroying its own window from that timer. It also passes the game `AllowSetForegroundWindow`, and the game
  asks for the front after showing its window (best effort; not in a
  background or headless run). `lhost_launch` takes a `game` flag: a new
  launcher started by an update is not waited for (it waits for this one
  to go). Notes go to `OutputDebugString` and stderr. Sorin asked for it
  (2026-12-05).
- **0099-launcher-names-build-version** (`src/launcher/launcher.c`).
  The launcher's rebuild screen names the version that built the game and
  the version that is running, instead of saying "This release is newer
  than the game it built for you". Every release on a PC builds into the
  same folder (`%LOCALAPPDATA%\xboxrecomp\builds\<title id>`), so a release
  downloaded fresh into a new folder finds the game an earlier release (or
  a test build) left there, and the old text read as if this download had
  built it. Rebuilding is still needed (that game is the older version's
  code); saves, settings and the remembered disc carry over as before. The
  screen's title is "Build the game for this version"; when build.json
  names this same version but the game's program is gone, it says that
  instead, under "Build the game again" (and when the program is there
  but cannot be opened, the error, suggesting closing whatever holds it
  first). A version longer than 24 characters shows the 24 around where
  the two versions first differ, with "..." for the rest, so the text
  stays inside its panel and two versions never read the same. Sorin hit it with v0.5.0
  (2026-12-05).
- **0100-launcher-build-folder-and-f2-hint** (`src/launcher/launcher.c`,
  `launcher.h`, `launcher_win32.c`). Two launcher additions Sorin asked for
  (2026-12-05). The About tab gets a BUILD FOLDER row: where every release
  on this computer builds the game (default `%LOCALAPPDATA%\xboxrecomp\builds`),
  with CHANGE... (a folder dialog) and, once one is chosen, DEFAULT. The
  choice is kept in `build-folder.txt` in the toolkit's data folder and
  reaches the builder as `XBOXRECOMP_BUILD_DIR`, which the launcher sets
  for itself and so for what it starts, marked with
  `XBOXRECOMP_BUILD_DIR_FROM_LAUNCHER=1`; an unmarked one was set from
  outside, wins, and the row says so. Changing it: refused while a build
  or an update runs (no update starts while the dialog is open), while
  `game.partial` (a cut-short build's saves) exists, while the remembered
  disc is gone (the new folder is built from it), and for a folder inside
  the current build folder or any release's folder (an ancestor with a
  `release.json`, or an `.update` workspace), compared after resolving
  links and junctions (the resolved path is what is remembered). The
  launcher's settings are saved first, and the builder's own
  `build.lock` is taken in the old folder until the move is done (written
  whole under another name, then moved into place without replacing; one
  already there is never taken over); on Windows a running game (a process
  whose image path is the old folder's game program) also refuses it, and so does a disc
  folder inside the old build folder; the saves (`game\UDATA`, `game\TDATA`, the
  game's E: drive, links left out) and the build's small files (settings
  file, `source.json`, update choices and notes) are copied into
  `<folder>\<title id>.moving-<pid>`, renamed to `<folder>\<title id>` (which
  must be new or empty), and only then is the pointer written (a unique
  temporary file, then a rename). Any failure removes the staging folder
  and switches nothing. Then the setup screen says "Build the game in its
  new folder". The old folder is left as it was. A chosen folder that is
  gone at start (a drive unplugged) shows "The build folder can't be
  found" with USE DEFAULT as its only action (no build into it), and no
  update check runs meanwhile. Also
  `upd_each` on POSIX now tells a `readdir` error from the end of the
  folder. `console.ini` (the console identity saves are
  signed with) stays in the toolkit's data folder.
  `RECOMP_LAUNCHER_BUILD_FOLDER=<folder>` makes the change at start, for
  tests. The Home tab also says, under Play, that F2 or Start + Back
  (Select) opens the in-game settings menu.
- **0101-launcher-f2-hint-wording** (`src/launcher/launcher.c`). The Home
  tab's hint from 0100 reads "In the game, press F2 or Select + Start on a
  gamepad to open the settings menu." (Sorin's wording, 2026-12-05), with
  4 more units of height so it never clips at small scales.
- **0102-hide-compass-and-vertex-edit-at-4x3** (`src/hle/hle_settings_menu.c`,
  `src/d3d/d3d8_device.c`, `src/d3d/d3d8_xbox.h`). The F2 Game tab gets a
  "HUD" group with "Hide compass" (`hide_compass`, Off by default, applies
  at once: the title reads it). The title's vertex edit
  (`xbox_D3D8SetVertexEdit`, 0090) is now asked at 4:3 too, not only in
  widescreen, so the title can hide the compass at either shape; the title
  checks `d3d8_display_wide_now` itself for the round icons.
- **0103-guest-lock-wake-host-waiter** (`src/kernel/xbox_memory_layout.c`).
  The guest lock wakes a host thread that waits for it. A guest thread
  stands aside for a waiting host thread (the vblank's interrupt and DPC),
  and that thread slept 1 ms, or up to a timer tick, between two looks, so
  the lock was often free while nobody ran. Now letting go of the lock
  sets an event that the host thread waits on; it still retries after a
  requested 1 ms, for a wake it missed. At sea on a 9800X3D, 1080p: a frame's work p99
  10-14 ms -> 3.5 ms, mean 3.5-4.2 -> 2.8 ms. The priority rules are
  unchanged. Windows only: elsewhere, and with
  `RECOMP_GUEST_LOCK_HOST_WAKE=0`, it polls as before.
- **0104-uncontended-critical-sections-keep-guest-lock**
  (`src/kernel/kernel_bridge.c`, `src/kernel/kernel_rtl.c`,
  `src/kernel/kernel.h`, `src/kernel/xbox_memory_layout.c/.h`).
  RtlEnterCriticalSection on a free section and RtlLeaveCriticalSection are
  done without dropping and retaking the guest lock, when nobody waits for
  it (letting go would let nobody in). Other hosts
  than x86-64, and anything else, take the old path. At
  sea that is about 1,000 pairs a frame: 0.1 ms of about 2.8 ms on a
  9800X3D. `RECOMP_GUEST_CS_FAST=0` switches it off.
- **0105-draw-scratch-memory-reused** (`src/hle/hle_d3d8.c`,
  `src/hle/hle_d3d8_vertex.c`). The vertices and indices a draw is put
  together in come from a few blocks that are kept, rather than a malloc
  and a free a draw (a large one went to the system for fresh pages every
  time). About 0.18 ms of a frame at sea, same machine.
- **0106-pushed-draws-gather-what-they-use** (`src/hle/hle_d3d8.c`,
  `src/d3d/d3d8_vsh.c/.h`,
  `src/hle/hle_d3d8_vertex.c`). A draw whose arrays the title pushed had all
  sixteen registers of every vertex put together, 256 bytes a vertex, before
  it was known whether a vertex program would read them. Now a fixed-function
  draw (most of them, in a ship battle) skips that, and a program's draw
  gathers only the registers the program reads. A ship battle moved about 70
  MB a frame this way; its frame's work is about 7% less on a 9800X3D, whose
  large cache hides most of that traffic.
- **0107-draw-state-and-constants-cheaper** (`src/d3d/d3d8_shaders.c`,
  `d3d8_combiners.c`, `d3d8_states.c`, `d3d8_internal.h`,
  `src/hle/hle_d3d8.c`, `hle_d3d8_vertex.c`). A draw's constants are put
  together in ordinary memory and sent only when they differ from the last
  ones; normal matrices are inverted only for vertices with normals; blend,
  depth and raster states made once are kept; a pushed run of indices is
  copied in one go; SetViewport's trace switch is looked up once. Within
  measuring noise on the same machine.
- **0108-lifted-registers-in-locals** (`tools/recomp/localregs.py`, its
  test, `translator.py`; `tools/conformance` lifts the same way). The game's
  own code keeps the guest's registers in C locals, which the compiler keeps
  in the CPU's registers. Every use of one was a load or a store of a
  thread-local global. A function copies in the ones it uses, puts them back
  before a call, a hook or a return, and copies them in again after a call;
  a function that uses anything `localregs.py` does not know to be safe is
  left on the globals (about 1 in 100). Work per frame on a 9800X3D, MSVC:
  at sea 2.8 -> 1.6 ms, a ship battle 3.3 -> 2.4 ms, the governor's house
  5.0 -> 3.5 ms. Built with clang the cut is similar or larger.
  A crash report's or watchpoint's (`RECOMP_WATCH_WRITE`) registers and
  guest stack are now those of the last call rather than of the
  instruction; lifting with `RECOMP_LOCAL_REGS=0` in the environment gets
  them exact.
- **0109-start-up-settings-notice** (`src/d3d/d3d8_menu.cpp`,
  `d3d8_overlay.c/.h`, `d3d8_device.c`, `d3d8_states.c`, `d3d8_internal.h`,
  `src/hle/hle_d3d8.c`). As the game starts, "Press F2
  or Select + Start to open the Settings" fades in at the bottom of the
  picture, stays three seconds and fades out, drawn by the settings panel's
  renderer (`d3d8_notice_set`). Once per run; opening the menu ends it. Its
  clock runs only while frames are presented, so loading does not use it up.
  `xbox_D3D8SetNoticeFont` gives it a title's lettering: `src/notice_font.c`
  reads the menus' font from the player's `assets/Bootup.FPK`. Without it the
  notice is in one of the host's fonts.
  The first scissored draw after a present sends the title's rectangle again
  (`d3d8_device.c`, `d3d8_states.c`); the settings panel left its own.
- **0110-debug-pause** (`src/platform/host_timer.c/.h`, `host_main.h`,
  `src/kernel/kernel_hal.c`, `kernel_bridge.c`, `xbox_memory_layout.c/.h`,
  `src/hle/hle_d3d8.c`, `hle_settings_menu.c`, `hle_settings.h`, `input_host.c`,
  `hle_dsound.c`, `hle_dsound_stream.c`, `hle_dsound_3d.c`,
  `audio_output*.{h,c,cpp}`, `src/d3d/d3d8_menu.cpp`, `d3d8_overlay.h`;
  test in `tests/host_timer`). With `debug_pause = 1` (F2 Debug tab, off by
  default), L3 + R3 together holds the game at its next Swap through the
  flip gate's existing hold (`host_set_suspended`, a new
  `HOST_SUSPEND_DEBUG` reason) until pressed again. While held, the guest's
  clocks stand still (`host_guest_clock_hold`: KeTickCount, the performance
  counter, the TSC, the interrupt time, KeSetTimer's timers, a scene's
  frame-rate override and DirectSound's models all read
  `host_guest_time_ns`/`host_guest_tick_ms`; only this pause holds them,
  not the other reasons), XAudio2 or SDL audio is stopped
  (`recomp_audio_output_pause`, safe against the output being released or
  still opening), and the held frame is shown again about 30
  times a second with "PAUSED - L3 + R3 TO GO ON" in the notice's place; the
  pad, F2, F12 (a screenshot of the held frame) and the settings menu keep
  working (`xbox_Nv2aFlipGateSetHeldHook`).
  Turning the setting off while paused carries on. L3 and R3 are kept from
  the game while both are held, and sticks still held as the window comes
  back to the front are not a new press. One thread holds at a time; the
  frame's deferred draws are finished before the guest lock is dropped. `src/recomp_manual.c` measures the scenes'
  frame times on `host_guest_time_ns` too, so the first frame after a pause
  is an ordinary one.
- **0112-settings-menu-sea-label-scale** (`src/hle/hle_settings_menu.c`).
  The F2 Game tab's "HUD" group gets "Sailing label scale"
  (`sea_label_scale`, 0% to 100% in steps of 10, 100% by default, applies
  at once: the title reads it and shrinks the names over towns and ships
  while sailing; 0% hides them). A hand-edited value is shown as the game
  takes it: clamped to 0..100 and rounded to the nearest 10 (45 is 50%,
  200 is 100%; not a number is 100%).

- **0115-light-indices-grow** (`src/d3d/d3d8_device.c`, `d3d8_internal.h`,
  `d3d8_shaders.c`, `src/hle/hle_d3d8_record.c`, three test stubs). After a while of play
  every character was drawn as a black silhouette (a player's review of
  v1.2.0; at any frame rate). The host device kept lights in a fixed table
  of 256 indices and dropped every `SetLight` and `LightEnable` past it, but
  the game's light indices only climb: Gamebryo gives a light a new index
  each time it is added to the scene, and a cannon's muzzle flash
  (`fx_cannon_light.nif`, a point light) is added for every shot. A
  two-minute ship battle used about 35 indices at 30 and at 120 frames a
  second, so after some 15 minutes of battles the rooms' lights (the
  governor's, the tavern's) came past 256 and their people were lit by
  nothing. The XDK grows its own light array to the highest index, so the
  console never runs out. Lights are now kept in pages of 256, made as an
  index in them is first used, up to 65536 indices (`[D3D8] lights now
  reach index N` as they climb). The enabled ones are also kept in a sorted
  list, which the fixed-function shader packs from as before (lowest index
  first, at most 8), so a draw never walks the unused indices; a capture's
  and frame interpolation's start-of-frame snapshots list only the lights
  the title has used (`d3d8_ForEachLight`), and the latter first forgets every
  light (`d3d8_ResetLights`), so one the frame defines or enables only later
  is not left on when the frame is drawn again. `SetLight`/`LightEnable`
  past the limit or out of memory return an error and say so once, and the
  recorded host calls keep only what the device took. Guest threads set
  lights while the render thread draws, so the lights sit behind a lock and
  readers copy them out (`d3d8_CopyEnabledLights`, `d3d8_ForEachLight`). The
  smoke tests' device stubs gain the first.
  `RECOMP_D3D8_LIGHT_INDICES=256` brings the old limit back (8 to 65536).
- **0116-builder-saves-fail-safe** (`tools/builder/src/main.rs`). A rebuild
  could delete saves when it could not read the old game folder or a folder
  left by an interrupted build. The builder now checks each set of save
  folders and plans their destination names before moving the first one.
  If an inspection fails, it reports the path. A retry
  recovers saves from `game.partial` and `game.old`, keeping a second copy
  beside the first as `.rescued` and checking for name collisions even on
  case-insensitive volumes. If the disc ships its own save folder,
  it is kept as `.disc` or the next numbered name free in both folders.
  A direct link to an external save directory moves as a link, including
  a relative link that resolves the same way from all three game folders.
  Windows links can use 8.3 short names or different letter case.
  Recovery stops if it cannot list the contents at any depth, finds a link
  inside a save directory, or encounters a save link to a file or through
  an indirect path. It also refuses targets that overlap `game`, `game.old`,
  `game.partial` or the disposable `build`, `tmp` and `zig-lib` folders.
  The three game folders must be separate directories. If the builder cannot
  read the pending source record, it leaves the interrupted publish in place.
  A linked save folder must not point into a bind mount of the game folder.
- **0117-settings-save-never-shrinks** (`src/config/recomp_config.c`,
  `src/config/recomp_config.h`). A save of the settings file could leave
  less of it than was there. The F2 menu's
  save (`recomp_config_set`) read the file before rewriting it, and took a
  read that failed (an open refused while another program held the file, a
  failed seek or size, no memory, a short read) as an empty or shorter file,
  so the careful replace that followed wrote back only the edited line, or
  the part read. The launcher's save (`recomp_settings_write`) reads the
  file a second time for the game's own rows (`game_fps`, `sea_fps`...) and
  wrote them back at their defaults when that read failed; and at start-up
  a file that existed but could not be opened was taken for a missing one
  and replaced by the first-run defaults. Now only a file that is not there
  at all is treated as empty (and made); any other failure to read it whole
  is no save, the file is left byte for byte, and F2 says the setting could
  not be saved (it still holds for the run). A save based on a missing file
  checks that the path is still free. On POSIX it tries a hard link first
  and falls back to rename after checking the destination when hard links
  are unavailable. Both writers and the launcher's title row lookup reject
  embedded NUL bytes, including in UTF-16 settings files, and detect files
  that grow between sizing and reading. F2 refuses a line whose contents
  would span parser chunks, but accepts a trailing LF or CRLF that the
  parser reads as a separate blank chunk. F2 uses the parser's whitespace
  rules around the key and rewrites the last line that sets a key, so an
  edit to a key written twice by hand holds after a restart. A title row
  the launcher cannot read returns 0. A missing settings file still gives
  the default.
  `tests/config_write` checks every failure leaves the file as it was
  (CI: "Settings file tests").
- **0118-launcher-unread-settings** (`src/config/recomp_config.c`,
  `src/config/recomp_config.h`, `src/launcher/launcher.c`). If the settings
  file could not be read when the launcher opened (another program had it
  locked), the launcher showed the defaults, and Play wrote them over the
  player's own settings once the file was free again. `recomp_settings_read`
  now marks such settings as unread and `recomp_settings_write` refuses to
  save them. Play (and moving the build folder) reads the file again first,
  shows what it holds and asks for another press; while it still cannot be
  read, the launcher names the file and nothing is saved or started. With no
  file at all the launcher makes one, as before. `tests/config_write` covers
  the read and the refusal.
- **0119-texture-binds-skip-rescans** (`src/hle/hle_d3d8_texture.c`,
  `src/hle/hle_d3d8_vertex.c`). Every texture bind looked through the whole
  texture cache (250 to 440 entries here) up to three times more than it had
  to: for a surface the title rendered into over the same memory, and twice
  to find the cache entry of the host texture the lookup had just taken from
  that entry. The lookup now hands over the entry itself, and the rendered
  surfaces are found through a short list of them, in the same order. The
  push-buffer walk also passes over the indices of a draw the toolkit has
  replaced in one step; it read them one by one to do nothing with them.
  The work of a frame on a 9800X3D, old and new taking turns in one run:
  beside an island 4.2 -> 3.9 ms, a ship battle 2.9 -> 2.7, the governor's
  house 3.9 -> 3.8, with the same entry found at every bind.
- **0120-pushed-models-kept** (`src/hle/hle_d3d8_vertex.c`,
  `src/hle/hle_d3d8.c`). The game draws the models in its prebuilt push
  buffers again every frame, more than 99% of them unchanged, and each was
  put together from the guest's arrays and laid out for the host anew: 50,000
  to 70,000 vertices a frame beside an island. Both results are now kept, up
  to 64 MB of them, the longest unused going first. Every draw still reads
  the whole of the model's arrays for a 64-bit hash, so a model the game
  changes in place is put together again at its next draw. The work of a frame
  on a 9800X3D, old and new taking turns in one run: beside an island 3.9 ->
  3.35 ms, a ship battle 2.6 -> 2.4, the governor's house 3.8 -> 3.5.
  `RECOMP_HLE_D3D8_PB_KEEP=0` turns it off.
- **0121-stage-texels-for-ui-edges** (`src/d3d/d3d8_device.c`,
  `src/d3d/d3d8_resources.c`, `src/d3d/d3d8_internal.h`, `src/d3d/d3d8_xbox.h`).
  `xbox_D3D8StageTexels(stage, &texels)` hands a title the system-memory copy
  of the texture bound to a stage (level 0: bits, pitch, size, format) and a
  serial number new at each texture made and each upload, for a cache of what
  it read from it. FALSE for render targets, frame copies, anything locked and
  a texture a level of which was handed out as a surface (whose writes skip the
  copy).
  Pirates reads the 2D UI sheets with it to see what lies past the edge of
  each piece it draws (`pirates_auto_edges`, recomp_manual.c).
- **0122-title-texel-edit** (`src/d3d/d3d8_resources.c`, `src/d3d/d3d8_xbox.h`).
  `xbox_D3D8SetTexelEdit(edit)`: at each UnlockRect of a 2D texture's level,
  before the level is uploaded, the title's edit is given its texels in the
  layout the title wrote them (swizzled, or DXT blocks), its pitch, size,
  format and level, and may change them in place; what it leaves is drawn,
  and read by frame captures and `xbox_D3D8StageTexels`. Not for render
  targets or frame copies. NULL (the default) turns it off.
  Pirates clears the soft dark rim of the compass glass on the career battle
  HUD sheet with it, which showed as a faint ring around the battle compass
  (`pirates_texel_edit`, recomp_manual.c; `compass_halo = 1` keeps it).
- **0123-builder-mark-linked-folder** (`tools/builder/src/main.rs`). A folder
  the player picks is linked into the game folder, not copied, so deleting it
  breaks the game. `recomplauncher.json` sets `keeps_copy`, and RecompLauncher
  then offers to delete the player's copy. The builder now makes an empty
  `linked` folder beside `game` when it lays out a picked folder, and removes
  it when it unpacks an image. `recomplauncher.json` lists it first in
  `folders.game`: while it is there the launcher finds nothing kept and makes
  no offer. An image is unpacked as before and can still be deleted.
