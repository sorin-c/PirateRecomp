# Settings, display and controllers

## The launcher

`PirateRecomp.exe` in the download (`pirates_launcher.exe` in a build of
your own) is the toolkit's launcher, set up for this game.

- **Video**: resolution, widescreen, fullscreen, variable refresh rate,
  VSync, HDR (with its brightness and highlights) and the frame-rate counter.
- **Graphics**: anisotropic filtering, frame rate, HUD layout, water
  reflections, frame rate cap and frame interpolation.
- **Input**: keyboard and mouse bindings and the controllers.
- **Play** starts the game. `pirates_recomp.exe` can also be started directly.

The launcher and the game share one settings file, `pirates.ini`, so a change
in either shows up in the other.

## In-game settings menu

Press **F2**, or **Start + Back** together on a controller, to open a settings
panel over the game. While it is open, the game receives no input. Start or
Back pressed alone still reaches the game as usual. A notice at the bottom
of the screen says so for a few seconds as the game starts.

| Setting | Applies |
| --- | --- |
| Frame rate cap (adaptive, 60, 30, off) | at once |
| Frame interpolation (off, 2x, 3x, 4x) | at once |
| Frame-rate counter | at once |
| Fullscreen | at once |
| Resolution (native, console, 720p to 8K) | next start |
| Widescreen (16:9) | next start |
| HUD layout (anchored to edges, centered 4:3) | at once |
| Anisotropic filtering (off, 1x, 2x, 4x, 8x, 16x) | next start |
| Variable refresh | next start |
| VSync | at once |
| HDR, HDR brightness (80 to 600 nits), HDR highlights (display's peak, off, 400 to 4000 nits) | at once |
| Movies (skip all, skip intro, play all) | next start |
| Legal screen (skip, show) | next start |
| Sound | next start |
| Sailing frame rate (experimental: 30, 60, 90, 120, 144, 240, unlocked) | at once |
| Battle frame rate (experimental: 30, 60, 90, 120, 144, 240, unlocked) | at once |
| Land battle frame rate (experimental: 30, 60, 90, 120, 144, 240, unlocked) | at once |
| Sword duels frame rate (experimental: 30, 60, 90, 120, 144, 240, unlocked) | at once |
| Dancing frame rate (experimental: 60, 90, 120, 144, 240, unlocked) | at once |
| Town frame rate (experimental: 33, 60, 90, 120, 144, 240, unlocked) | at once |

Every change is written to `pirates.ini` straight away, keeping its comments.

## Display and frame rate

- **VSync.** `vsync` (F2 Display tab "VSync", applies at once, on by
  default): each frame waits for the monitor's next refresh before it is
  shown, so no frame is drawn torn across the one before. With variable
  refresh (`vrr`, G-SYNC or FreeSync) on, only a frame that comes faster
  than the monitor's top refresh rate waits, which is the usual way to run
  G-SYNC; that is where the tearing came from, in scenes set to 144 or
  unlocked running at about the 144 Hz refresh. VSync caps the frame rate at
  the refresh rate and never changes the game's speed. `vsync = 0` shows
  frames the moment they are ready, as before.
- **HDR.** `hdr` (F2 Display tab "HDR", applies at once, off by default):
  with HDR switched on for the monitor in Windows (Settings > Display, or
  Win+Alt+B), the picture goes out as HDR (an scRGB swap chain). The game
  itself still draws its 8-bit picture; it is mapped at each present.
  `hdr_brightness` (default 200 nits) is where the game's white sits, so
  set it to about what Windows shows other programs at. `hdr_peak`
  (default `auto`, the peak the monitor reports) lets the brightest parts
  of the game's picture (the sun, white sails, sparkles on the sea) go
  above that, smoothly, up to the peak; `off` keeps everything at
  `hdr_brightness`. The F2 menu, the frame-rate counter and other text
  drawn over the game are never stretched. With Windows HDR off the row
  reads "On (Windows HDR is off)" and the picture is the SDR one as before;
  the game follows Windows' switch and the window moving to another
  monitor within a second. Screenshots (F12) stay SDR PNGs.
- **Frame interpolation.** The game runs its world at 30 fps at sea, in
  battles, duels and the town sneak. Frame interpolation (`frame_interp = 2`,
  off by default) draws the frame in between, so you see 60 while the game
  keeps its original speed; menus, towns and the governor's rooms already
  run at 60. Characters, ships and the camera are all interpolated.
- **Frame rate (experimental).** `game_fps` (F2 Display tab "Frame rate",
  applies at once) is the game's frame rate in every scene, at its normal
  speed: `30` or `console`, the default, runs each scene at the console's
  own rate (30 at sea, in battles, duels and the town sneak, 33 in towns, 60 in
  the menus and the dancing); 60, 90, 120, 144 or 240 run them all that many times a
  second; 0 is unlocked. Each scene's own setting below (the F2 Debug tab,
  "Frame rate by scene") is `default` (No override) unless set, and then
  follows `game_fps`; any other value sets that scene apart. A settings
  file from before `game_fps` had every scene written at its console rate:
  at its next start the game turns those into `default`, and keeps any rate
  chosen by hand as an override.
- **Sailing frame rate (experimental).** `sea_fps` (F2 Debug tab "Sailing",
  applies at once; `default`, No override, follows `game_fps`): 30 sails as the console does; 60,
  90, 120, 144 or 240 run the sea itself that many times a second, and 0 is
  unlocked (as fast as the PC draws it; `unlocked` may be written too). A
  value that is not a number, such as a typo, is read as 30. Ships, the wind's effect, turning,
  the calendar, the crew's timers and the hull's motion keep the speed they
  have at 30 (paired test runs agree within a few per cent). At 60 the sea
  is paced by the vblank as the rest of the game is; above 60 by the PC's
  clock, so it needs a monitor that refreshes at least that fast, or
  variable refresh (`vrr`), to show every frame: the picture is presented in
  step with the monitor, so on a 144 Hz monitor 240 and unlocked show about
  140 frames a second. The pause menu opened while sailing (Start: fleet,
  ship, log, the world map) runs at the same rate when it is above 60, and at
  60 otherwise; the world map's stick scrolls it as fast as it does at 60
  whatever the rate. Duels, towns, the town sneak, and the menus elsewhere
  keep their own pacing, and the frame cap (`frame_cap`) still applies to
  them. While sailing faster than 30,
  frame interpolation is not used at sea (battles and duels still use it
  when `frame_interp` is on). `sea_60 = 1`, the setting before this one,
  still sails at 60 while `sea_fps` is 30. Experimental: measured against
  30 fps in scripted test runs ([sea60-testing.md](sea60-testing.md)), not
  yet played through many battles and towns.
- **Battle frame rate (experimental).** `battle_fps` (F2 Debug tab "Sea
  battles", applies at once): the same for ship battles. 30 is
  the console's; 60, 90, 120, 144 or 240 (0 unlocked) run the battle that
  many times a second with the speed it has at 30: the ships' sailing,
  turning and drifting, the cannonballs' flight, the wind, the AI's
  decisions, reloads, fires and other countdowns, and the slow motion
  (10 a second on the console, still 10 a second of game time). The camera
  takes the console's step once every 30th of a second and is drawn a
  share of the way into it each frame, so it glides rather than jolting
  (it trails the console's by at most that 30th of a second). Paced as
  sailing is. Measured against 30 fps in scripted battles (ships within 2%,
  every cannonball's flight time the console's); not yet played through
  many battles. Frame interpolation is not used in a battle faster than 30.
- **Land battle frame rate (experimental).** `land_fps` (F2 Debug tab
  "Land battles", applies at once): the same for land battles. 30 is the
  console's; 60, 90, 120, 144 or 240 (0 unlocked) draw the
  battle that many times a second at the speed they have at 30: the men's
  march step, their fighting clock (aim, shot, blow, reload), the camera's
  pan and zoom and a message's time, which the console moves once a frame,
  go by each frame's length (kept to the microsecond); the flags' wave, the
  target highlight's blink, the men's idle fidgets and the pause after a
  battle is won or lost keep the console's 30 a second.
  Paced as sailing is. Measured against 30 fps in scripted battles; not yet
  played through many battles. Frame interpolation is not used in a land
  battle faster than 30.
- **Town sneak frame rate (experimental).** `sneak_fps` (F2 Debug tab
  "Town sneak", applies at once): the same for sneaking into a town past
  its guards. 30 is the console's; 60, 90, 120, 144 or 240 (0
  unlocked) draw it that many times a second at the speed it has at 30: your
  steps and the guards', your animations and theirs, the guards' turning
  and the camera's pan and zoom go by each frame's length (each step the
  console takes, cut as it cuts it, then shared out over the frames, the
  remainder carried); the turn and camera speeds, the alert and its fall,
  the countdowns, the hold meter's fall when a guard has you and every
  other per-frame count keep the console's 30 a second. The pause menu
  opened in the sneak follows the same rate (as sailing's does). Paced as
  sailing is. Measured against 30 fps in scripted runs (walks, a guard's
  hold and the catch, the escape by pressing A); not yet played through
  many sneaks. Frame interpolation is not used in a sneak faster than 30.
- **Sword duel frame rate (experimental).** `duel_fps` (F2 Debug tab "Sword
  duels", applies at once): the same for sword duels. 30 is the
  console's; 60, 90, 120, 144 or 240 (0 unlocked) run the duel that many
  times a second with the pace it has at 30: the duel times its moves by the
  game clock, which faster frames now share out instead of rounding each
  frame up, and what it decides once a frame -- the opponent's next move,
  the crew fight behind the duellists, the effects around them -- it
  decides once every 30th of a second. The camera eases its speed once a
  30th and moves a share of it each frame. Paced as sailing is. Measured
  against 30 fps in scripted duels (the fighters' animation within 1%, the
  duel ending at the same moment); not yet played through many duels.
- **Dancing frame rate (experimental).** `dance_fps` (F2 Debug tab "Dancing", applies
  at once): the dancing, which the console draws 60 times a second. Its
  steps, prompts and camera follow the music and the game's clock, so 90,
  120, 144, 240 or 0 (unlocked) only let the frames come faster, paced as
  sailing is; 60 is the console's.
- **Town frame rate (experimental).** `town_fps` (F2 Debug tab "Towns and rooms"):
  the tavern, the governor's room and the town's other rooms, which the
  console draws 33 times a second (a 30 ms wait, frame cap or not). Their
  characters and camera already run on the game's real-time clock, so 60,
  90, 120, 144, 240 or 0 (unlocked) only lets the frames come faster, paced
  as sailing and battles are; 30 keeps the console's 33.
  The governor's room also skips the 10 ms pause its dialog loop takes
  every frame, which otherwise held it to about 60 (90 on and off), as do
  the town's dialogs without a room (dividing the plunder). Above 60 the
  town menu and the screens it opens (merchant, shipwright, plunder,
  status) follow it too, instead of the 60 of the vblank, and so does the
  world map tab, its stick scrolling as fast as it does at 60 (as at sea).
- **Menu frame rate (experimental).** `menu_fps` (F2 Debug tab "Menus",
  applies at once): the front end -- the title, the main menu, the new
  career pages, loading and saving -- which the console draws 60 times a
  second (a 16 ms pause a frame, then the vblank). 60 keeps
  that; 90, 120, 144, 240 or 0 (unlocked) let the frames come faster, paced
  by the PC's clock as sailing is. Its page changes and animations run on
  the game's real-time clock, so they keep their speed. With `sea_fps`
  above 60 the dialogs that come up at sea (the crew's reports, a town's
  approach, the landing party) follow `sea_fps` too, as the pause menu
  does, instead of 60; their timeouts are the same real time.
- **Widescreen.** `widescreen = 1`, the default, turns on the game's own
  16:9 mode (`0` plays at 4:3). The front end (legal text, title, menus and the new-career pages) stays at 4:3
  between bars, as it was drawn, and the game world fills the screen.
- **HUD layout.** `hud_layout` (F2 Display tab "HUD layout", applies at
  once): `edges`, the default, moves the HUD out to the corners in
  widescreen (at sea the crew and food rings and the compass; in a ship
  battle the two bars with their flags, the ammo ring and the compass).
  `centered` keeps every piece where the console draws it, inside the
  middle 4:3 of the picture, as the console looks in widescreen. Menus,
  dialogs, the date banner and town names are the same either way, and
  at 4:3 the setting does nothing.
- **Hide compass.** `hide_compass` (F2 Game tab "Hide compass", applies at
  once): `1` hides the compass and its needle, at sea and in ship
  battles, in both HUD layouts, at 4:3 and in widescreen, and in the
  sailing view behind the ship. `0`, the default, shows it.
- **Sailing label scale.** `sea_label_scale` (F2 Game tab "Sailing label
  scale", applies at once): the size of the names drawn over towns and
  ships while sailing, in percent, from `0` to `100` in steps of 10; `100`,
  the default, is the console's size and `0` hides them. Another number is
  taken to the nearest step in range; anything else is 100. Each label
  shrinks about the tip of its pointer and is always drawn at the set
  size, never in between. At the edge of the screen it is cut like
  everything else (with `sea_label_edge_snap = 1` it is not drawn near the
  edge, nor in the first frame it appears). The sea map, menus, battles,
  the HUD and the plain names of far-off towns are unchanged.
- **Resolution.** `resolution` is how tall the picture is rendered:
  `native`, the default, is your display's own (the tallest 16:9 picture
  it holds, so 1440 on a 2560x1440 screen), or `480` (the console's),
  `720`, `1080`, `1440`, `2160` (4K), `2880` or `4320`. The launcher and
  the F2 menu show the sizes at the picture's shape: 1920x1080 in
  widescreen, 1440x1080 at 4:3. A resolution taller than the window is
  supersampled (smoother edges, more work for the graphics card). The
  older `resolution_scale` (2 to 8 times 480 rows) is still read from a
  file without a `resolution` line; its old default, 1, reads as native.
- **Bottom and left bands.** The console leaves a grey-lavender band along
  the bottom of the sea view, and in widescreen the main menu's map stops
  short of the left edge. Both are always cropped off.

## Controllers

- Xbox controllers work through XInput; PlayStation and Switch pads through
  SDL's HIDAPI support. A pad plugged in after the game starts is picked up.
- **Controller 1 follows the pad you used last** (`pad_follow_input = 1`, the
  default): press anything on any pad and it becomes controller 1. Set it to
  `0` to keep each pad in its own slot, for several players.
- **DirectInput is off** (`pad_directinput = 0`). Scanning DirectInput devices
  delayed the first pad by 12 to 40 seconds on some PCs. Set it to `1` only
  for an older pad that only speaks DirectInput.
- The keyboard works throughout; bindings are in the launcher's Input tab.

## `pirates.ini`

`pirates.ini` lives beside the game: in `%LOCALAPPDATA%\xboxrecomp\builds\5454008F` for the download, `build\Release` for a build of your own.
Either program writes it with the defaults and a comment on every line the
first time it runs. Edit it in any text editor, or delete it to go back to the
defaults. Every line names the environment variable that overrides it, so a
`.bat` file or a command line still wins.

| Key | Default | What it does |
| --- | --- | --- |
| `widescreen` | `1` | The game's own 16:9 mode. |
| `resolution` | `native` | Picture height: `native` (the display's), `480`, `720`, `1080`, `1440`, `2160`, `2880` or `4320`. |
| `hud_layout` | `edges` | Widescreen HUD: `edges` (corners) or `centered` (the console's middle 4:3). |
| `hide_compass` | `0` | `1` hides the compass at sea and in ship battles. |
| `sea_label_scale` | `100` | Size of the town and ship names while sailing, in percent (`0` to `100`, steps of 10; `0` hides them). |
| `frame_cap` | `adaptive` | `adaptive` (as the console), `60`, `30` or `0` (off). |
| `frame_interp` | `1` | `1` off, `2` shows 60 where the game runs at 30. |
| `game_fps` | `30` | Experimental: frames a second in every scene (`30`/`console` each scene at the console rate, `0` unlocked). |
| `sea_fps` | `default` | Experimental (F2 Debug tab; `default` follows `game_fps`): frames a second while sailing (`0` unlocked). |
| `battle_fps` | `default` | Experimental (F2 Debug tab; `default` follows `game_fps`): frames a second in ship battles (`0` unlocked). |
| `land_fps` | `default` | Experimental (F2 Debug tab; `default` follows `game_fps`): frames a second in land battles (`0` unlocked). |
| `sneak_fps` | `default` | Experimental (F2 Debug tab; `default` follows `game_fps`): frames a second when sneaking into a town (`0` unlocked). |
| `duel_fps` | `default` | Experimental (F2 Debug tab; `default` follows `game_fps`): frames a second in sword duels (`0` unlocked). |
| `dance_fps` | `default` | Experimental (F2 Debug tab; `default` follows `game_fps`): frames a second while dancing (`0` unlocked). |
| `town_fps` | `default` | Experimental (F2 Debug tab; `default` follows `game_fps`): frames a second in a town: the menu, its rooms (the tavern, the governor's) and its other screens (`0` unlocked). |
| `menu_fps` | `default` | Experimental (F2 Debug tab; `default` follows `game_fps`): frames a second in the front end: title, main menu, new career, load and save (`0` unlocked). |
| `fps_overlay` | `0` | Frame-rate counter. |
| `fullscreen` | `0` | Fullscreen window. |
| `anisotropy` | `0` | Anisotropic filtering: `0` off (the game's own filtering), `1`, `2`, `4`, `8` or `16`. |
| `water_reflection` | `1` | The ship's reflection in the sea: `1` as the console (a faint rippled smear), `clear` (F2: Improved) four times larger with gentler ripples. `mirror`, `2` and `4` from older files read as `clear`. Applies at the next start. |
| `vrr` | `0` | Variable refresh rate. |
| `vsync` | `1` | Wait for the monitor's refresh: no tearing, frame rate at most the refresh rate. `0` off. |
| `hdr` | `0` | HDR output, when Windows has HDR on for the monitor. |
| `hdr_brightness` | `200` | HDR: the game's white in nits, 80 to 1000. |
| `hdr_peak` | `auto` | HDR: highlights go up to this many nits (`auto` the monitor's peak, `off` none). |
| `pad_follow_input` | `1` | Controller 1 is the pad used last. |
| `pad_directinput` | `0` | SDL's DirectInput back end. |
| `background_input` | `0` | `1` lets the keyboard, the pads and the mouse reach the game with another window in front. By default the game reads them only while its window has the focus (the F2 menu and the F-keys included). |
| `skip_intro` | `0` | `0` plays every movie, as the disc does (A or START skips each one; Z or Enter on the keyboard); `intro` skips only the logos and title movie, `1` every movie. A file that already has a value keeps it. |
| `skip_legal` | `1` | `1` skips the legal screen at boot (the copyright lines, the ESRB notice, the Bink and Miles logos), `0` shows it as the disc does. |
| `sea_map_snap` | `0` | `1` keeps the console's sea map (BLACK at sea): it moves in whole map cells, a jump about twice a second when sailing fast. `0` scrolls it smoothly with the ship, by part of a pixel each frame if needed. |
| `sea_label_snap` | `0` | `1` keeps the console's places for the town and ship names while sailing: whole pixels of its 720x480 screen, so they move in small jumps. `0` moves them smoothly with the ship or town. |
| `sea_label_edge_snap` | `0` | `1` keeps the console's labels at the edges of the screen while sailing: one whose middle passes an edge jumps to a wrong place or vanishes while half of it is still in sight. With `sea_label_scale` under 100 labels are then hidden near the edges. `0` lets it follow its town or ship off the screen, cut by the edge. |
| `sea_zoom_steps` | `0` | `1` keeps the console's zoom while sailing: the right stick moves it a whole step at a time (one when pushed, then one every 200 ms it is held) between the closest view and the one a career starts at, and clicking the stick (R3) switches the camera to a close view without the look-ahead. `0` zooms smoothly, as fast as the stick is pushed and the same at every frame rate, out past the console's farthest view (`sea_zoom_max`), and R3 puts the zoom back to the console's farthest, the view a career starts at; in the low view behind the ship R3 resets that view's own zoom instead (`sea_chase_zoom_max`; with it at `0`, or `sea_select_camera = 0`, R3 there still goes back to the view from above). |
| `sea_zoom_max` | `24` | How far the right stick zooms out while sailing (with `sea_zoom_steps = 0`), in the console's zoom steps: `8` is the console's farthest, `35` the most. |
| `sea_select_camera` | `1` | While sailing, Select (Back) switches the camera between the view from above and the low view behind the ship, and clicking the left stick (L3) shows the controller diagram. The diagram's label on Select then reads "Camera Control". R3 keeps its zoom reset (`sea_zoom_steps`); in the view behind the ship it puts that view's zoom back to the nearest (`sea_chase_zoom_max`), or with `sea_chase_zoom_max = 0` goes back to the view from above; with `sea_zoom_steps = 1` R3 switches the camera both ways, as on the console. `0` keeps the console's buttons and labels: Select shows the controller diagram and L3 does nothing. Read at start. |
| `sea_chase_labels` | `1` | In the low view behind the ship (`sea_select_camera`, or R3 with `sea_zoom_steps = 1`), puts each ship's name label over its own masts, at the size it has from above at the zoom a career starts at, with what a sighting says over it; a label whose place is behind the camera is hidden. The plain names of towns off the screen, which point to them in the view from above, are left out there (they would lie on the sea or a hill), and a town's label and flag go with the town once it is off the bottom or a side of the screen. The labels are placed with this frame's camera, so they stay on their towns and ships as the ship turns. `0` keeps the console's labels there: made for the view from above, they hang near the top of the screen, large, away from their ships, a town's can land in a corner, and all of them shake as the ship turns (placed with the last frame's camera). Read at start. |
| `sea_chase_zoom_max` | `300` | How far the right stick zooms out in the low view behind the ship (Select), in % of its nearest view, the one the game has there: `300` takes the camera three times as far back along its line (back and up, looking down at the same angle), `400` the most. It zooms as smoothly as the view from above, as fast as the stick is pushed. The nearest view is the default, whatever zoom the view from above has; each view keeps its own zoom when Select switches, and in the low view R3 puts its zoom back to the nearest (with `sea_select_camera = 1`; with `0` R3 there switches back to the view from above). With `sea_chase_labels = 1` ship labels there shrink as the camera goes back, slower than the ships, so they can still be read. `0` (or `100`) keeps the console's low view, which does not zoom (and R3 there switches back to the view from above). Needs `sea_zoom_steps = 0`. Read at start. |
| `sea_label_bleed` | `0` | `1` keeps the faint line under the bottom left corner of the town and ship name boxes while sailing (the pointer's texels, next to that corner on the label sheet, read by the filter above the console's resolution). `0` trims half a texel off that one edge (clear on the sheet), keeping the box's outline as it was. |
| `ui_edge_bleed` | `0` | `1` keeps faint lines along a few HUD and pause-menu pieces at sea (under the compass, over the crew and food rings, beside two Status-tab icons): the filter above the console's resolution reads the next picture on the sheet past their edges. `0` trims each such edge to its clear texels, keeping the piece's size and place. |
| `compass_halo` | `0` | `1` keeps the faint ring around the compass in a career's ship battles: the rim of the compass's glass, which the game draws larger than the glass picture so that its soft dark edge falls on the sea just outside the gold ring (about a pixel on the console's screen, a thin circle at 4K). `0` clears the glass's texels past the gold ring as the game loads the battle HUD, so the ring, its shine and the needle look as they did. Read at start. |
| `scene_pop_in` | `0` | `1` shows the first frame of the shipwright's and the plunder's scenes as the game draws it, without the player (shipwright) or one of the crew (plunder), who appear a frame later. `0` keeps that one frame off the screen, so the scene appears with everyone in it; the game runs the same. |
| `shipwright_back_up` | `1` | `1` draws the shipwright's B BACK prompt (top right) a little higher, clear of the ship panel's frame. `0` keeps the game's own spot, where the text touches the frame. |
| `mute` | `0` | No sound. |
| `minigames` | `0` | Shows the developers' MINIGAMES (*DEBUG!*) menu entry. |
| `debug_pause` | `0` | `1` lets L3 + R3 (both sticks pressed in together) pause the whole game, sound included, until pressed again; the game then carries on from the same moment, with no catch-up. F2 Debug tab "Pause with L3 + R3", applies at once. |
| `priority` | `1` | Windows: runs the game above normal priority, so other work on the PC (a build, a download) does not slow it; test runs stay at normal (only `RECOMP_PRIORITY=1` raises one). `0` for normal. |
| `headless` | `0` | Test runs only (see [building.md](building.md#testing)). |

<details>
<summary>Debugging and test switches</summary>

| Key, variable | Default | Effect |
| --- | --- | --- |
| `guest_lock`, `RECOMP_GUEST_LOCK` | `1` | One game thread runs at a time, as on the console's single CPU. Without it about half the runs through a new career's first governor visit froze or crashed. |
| `log_buffer`, `RECOMP_PIRATES_LOG_BUFFER` | `1` | Buffers the log. Unbuffered, a new game's first town took 47 s or more to load instead of 10 to 16 s; `0` keeps every line before a crash. |
| `cache_pause`, `RECOMP_PIRATES_CACHE_PAUSE` | `0` | The game copies its `.FPK` archives to the cache only while a movie or loading screen is up. With movies skipped the copy stopped part-way and a first load froze; `1` restores the console's behaviour. |
| `treasure_map`, `RECOMP_PIRATES_TREASURE_MAP` | `0` | Gives `n` pieces of a buried-treasure map when a town menu opens (`2` is a whole map), for testing treasure hunts. |
| `test_probe`, `RECOMP_PIRATES_TEST_PROBE` | (empty) | A folder where the game writes ship positions (`pos.txt`, `ships.txt`, `battle.txt`) and reads `teleport.txt`, for scripted test runs. |
| `RECOMP_PIRATES_SRAND` | (unset) | A number the game's random seed is set to instead of the clock (at start-up and when a land battle begins), so a scripted run repeats: the same start location and the same draws. |
| `RECOMP_PIRATES_LAND_LOG` | (unset) | A file a land battle writes a line a frame to (time, tick, frame length, counters, the first man of each side's first four units), for comparing frame rates. |
| `RECOMP_PIRATES_ROUND_ICONS` | `1` | In widescreen, draws icons round (the A and B prompts, the HUD's rings and compass, the menus' icons) where a console's 16:9 shows them 18.5% wide, as the game keeps its 4:3 shapes in an anamorphic picture. Text and panels stay as the game lays them out. `0` for the console's look. |

The toolkit's own variables are listed in `xboxrecomp/CLAUDE.md`.

</details>

## Saves

The game keeps its saves on the Xbox's E: drive, which maps to the game
folder: in your build they are written to `game\UDATA`. The save folder
(`RECOMP_SAVE_DIR`) holds the emulated console's identity, `console.ini`: its
network address, made once at random. The game signs its own settings
(`game\TDATA\5454008f\CONFIG.INI`) per console, and that address is part of
what it signs with. With a new `console.ini` (the file deleted, a new save
folder, or a backup restored without it) the game says once, at start, that
its settings appear to be damaged: pressing A goes on with its default
settings, which it saves again under the new identity. Careers are not
affected: tested on 14 Dec 2026, a career saved under one identity loaded,
saved and loaded again under a new one. RecompLauncher backups include
`console.ini`. Keep one save folder per player.
