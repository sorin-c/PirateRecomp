# Test scripts

Windows PowerShell helpers used to bring the game up. They run the built
`build\Release\pirates_recomp.exe` muted against a test copy of the game
folder, so a run never touches `game\UDATA` or your real saves.

- **Work folder:** `..\testrun` beside the repository (override with
  `PIRATES_TEST_OUT`). Logs, screenshots and per-run save folders go there.
- **Game folder:** `..\testgame` beside the repository (override with
  `PIRATES_TEST_GAME`): a copy of `game\` (hard links are fine) without
  `UDATA`, `TDATA` or `CACHE`. Those three are cleared before each run
  unless `-KeepData` is given, because the runtime maps the Xbox's E:, T:
  and Z: drives into the game folder. The scripts only clear them in a folder
  marked as a test copy: make an empty `.pirates-test-game` file in it once,
  by hand (`New-Item ..\testgame\.pirates-test-game`). No script makes the
  marker, so a variable pointing at your real game folder by mistake stops
  the run instead of deleting your saves.
- **Path checks.** `safe-paths.ps1` is dot-sourced by `drive.ps1`, `run.ps1`,
  `sea60\sea.ps1` and `battle60\battle.ps1`. Before deleting anything they
  reject tags with trailing dots or reserved Windows names, wildcard and
  device-namespace paths, junctions and symlinks on checked paths, and
  overlap between cleanup targets and the fixture, console identity folder
  (`-SaveDir`) or sea export (`-Save`).
  Keep the driver output folder separate from the game, fixture and export.
  Use the script options and `PIRATES_TEST_*` settings for game, save, input
  and request paths. Sea and battle set their own runtime log folders.
  A log or probe path for one run (`RECOMP_PIRATES_LAND_LOG`,
  `RECOMP_PIRATES_TEST_PROBE`, `RECOMP_AUDIO_CAPTURE` and the like) is given
  on the command line, as a full path outside the test game and the fixture.
  One left in the shell by an earlier run is refused, and `test_probe` in a
  settings file is switched off, so neither can write over that run's files.
- **Sea saves.** Give `-Save` a new or empty directory. Sea copies the fixture
  and the export into fresh sibling folders before moving them into place.
  If installation or publication fails after a copy completes, the error
  names the staged copy. Keep or recover it as needed. A retry uses a fresh
  stage and leaves earlier copies in place.
- **Script tests.** `safe-paths.tests.ps1` exercises preflight and cleanup in
  dry runs, plus launch setup with a harmless Windows executable. When you
  supply `-Work`, the suite creates and removes its own child folder there.
- **Headless.** Runs never appear on the desk or take input from it:
  `drive.ps1` and `run.ps1` set `RECOMP_HEADLESS=1` (window off every
  monitor, off the taskbar, never active; no real keyboard, pad or mouse read
  on any port, one controller shown to the game) and
  `RECOMP_WINDOW_BACKGROUND=1`. Presses come only from `RECOMP_INPUT_LIVE` /
  `RECOMP_INPUT_SEQ`. `-Visible` puts the window back on the desktop, behind
  everything and still never active, and lets real devices in again on the
  ports the script does not own.
- **Pictures** come from the game (`RECOMP_SHOT_REQUEST`): `shot.ps1 -Request
  <file>` asks for the next frame and converts it to PNG, and falls back to
  PrintWindow when the game does not answer (an older build, a suspended
  process). `drive.ps1 capture` also writes a replayable `.d3dcap`, as F11.
  Screenshot names passed to `drive.ps1` are single filename components
  using letters, digits, underscores, hyphens and dots. Presses and picture
  requests require a matching live process.
- **Another build:** `PIRATES_TEST_EXE` (both scripts), so a test never
  rebuilds or runs the player's own `build\Release`.

| Script | What it does |
| --- | --- |
| `drive.ps1` | A live session: `start [-Tag t] [-KeepData] [-Visible] [VAR=value ...]`, then `press a dpad_down:300 ...`, `shot [name]`, `capture [name]`, `wait <s>`, `log [pattern] [n]`, `alive`, `stop`. Presses go through `RECOMP_INPUT_LIVE` (toolkit patch 0003). |
| `run.ps1` | A bounded run (headless unless `-Visible`) with a fixed `RECOMP_INPUT_SEQ` script and timed screenshots; log to `runs\<tag>.log`. |
| `shot.ps1` | The game's next frame to PNG: from the game with `-Request` (headless runs), else the window through PrintWindow. |
| `montage.ps1`, `tile.ps1` | Contact sheets of a run's screenshots. |
| `pcmstat.py` | Loudness per 5 s of `RECOMP_AUDIO_CAPTURE` output, to check sound in a muted run. |
| `capdraw.py`, `capstate.py` | One draw of a `.d3dcap` frame capture: its vertices decoded by the declaration and the vertex-program constants, or every render and stage state in force. |
| `capbetween.py` | Every chunk a `.d3dcap` capture recorded between two draws, states named: what changed state between them. |
| `xpu.py` | Decode the game's compiled pixel shaders (`.xpu`): texture modes, combiner count. |
| `governor.ps1` | Drives a new career (English, default name) into the start town's governor's welcome, for the governor-scene freeze. |
| `indoor-lighting.ps1`, `indoor_compare.py` | Regression test for room lighting: a new career's nation-choice tables and the St. Kitts tavern, headless and 4:3, compared region by region (brightness, and a coarse brightness pattern) with xemu's pictures of the same screens. Exit code 1 when they differ. The xemu references are pictures of the game, so they live beside the repository (`..\fixtures\xemu-indoor\tavern.png` and `nation.png`, or `-Reference` / `PIRATES_INDOOR_REF`). See "Before merging a renderer change". |
| `duel.ps1`, `dance.ps1`, `townsneak.ps1` | Start the garden sword duel, the dancing (Easy, Spanish ballroom) or the town sneak from the debug MINIGAMES menu (`RECOMP_PIRATES_MINIGAMES=1`). |
| `vs-battle.ps1` | Drives a fresh start into a VS MODE ship battle. |
| `xdis.py`, `findimm.py`, `secxrefs.py` | Disassemble a guest address, find code using a constant, count code references into a section (capstone). |

A typical session:

```
.\drive.ps1 start -Tag ng
.\drive.ps1 wait 36; .\drive.ps1 press start; .\drive.ps1 wait 4; .\drive.ps1 press a
.\drive.ps1 shot signup
.\drive.ps1 stop
```

## Before merging a renderer change

A change to `src/d3d`, `src/hle/hle_d3d8*` or a toolkit patch touching them
runs `indoor-lighting.ps1` against the PR's build first. Room lighting broke
three times in a week (patches 0036 and 0049, then a stale play build), and
the test fails on each of them (`indoor_compare.py` has the numbers).

```
$env:PIRATES_TEST_EXE = "<the PR's build>\pirates_recomp.exe"
.\indoor-lighting.ps1
```
