# Sailing at 60 (sea_60), test driver: load a saved game at sea, headless,
# then play a fixed script while the test harness (src/sea60_test.c) logs
# every sea frame. docs/sea60-testing.md says how the runs are compared.
#
#   sea.ps1 -Tag t [-Rate 60|90|120|144|240|0] [-Sea60] [-Interp 2] [-Script accept|drift|burst|keys|idle]
#           [-Pin "x y ms [heading speed]"] [-Poke "addr=value@ms,..."]
#           [-NoShips] [-Flip "ms=rate,..."] [-Keys ...] [-SailFirst s] [-Save dir]
#           [-Sound] [VAR=value ...]
#
#   -Rate N    sail with sea_fps = N (0: unlocked); -Sea60 is -Rate 60; with
#              neither the run is the 30 fps baseline. Set in the run's own
#              settings file (<runs>\<tag>\pirates.ini, RECOMP_DISPLAY_CONFIG),
#              made from the build's; -Flip's changes go there too
#   -Interp 2  frame interpolation: holds a 30 fps sea at exactly 30.0
#              (without it the recomp's 30 fps sea runs about 31.3)
#   -Pin, -Poke, -NoShips, -Flip  the harness switches of the same names
#   -Save dir  the save's UDATA at the end of the run, into dir (a new or
#              empty folder; not the fixture, nor in the test game)
#
# Where things are (environment, else the defaults):
#   PIRATES_TEST_EXE   the build (build\Release\pirates_recomp.exe)
#   PIRATES_TEST_GAME  a copy of the game folder (..\testgame, as drive.ps1)
#   PIRATES_TEST_OUT   drive.ps1's work folder (..\testrun)
#   SEA60_FIXTURE      the UDATA folder of a save at sea (required)
#   SEA60_RUNS         where each run's folder goes ($env:TEMP\sea60)
[CmdletBinding(PositionalBinding = $false)]
param([string]$Tag = "sea", [string]$Script = "accept", [switch]$Sea60, [int]$Rate = 30, [int]$Interp = 1,
      [string]$Pin = "", [string]$Poke = "", [switch]$NoShips, [string]$Flip = "",
      [string]$Keys = "", [int]$SailFirst = 0, [string]$Save = "", [switch]$Sound,
      [Parameter(ValueFromRemainingArguments = $true)][string[]]$Env)
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot "..\.."))
. (Join-Path $root "tools\test\safe-paths.ps1")
$d = Join-Path $root "tools\test\drive.ps1"
$exe = Get-TestExecutable $root
$g = Get-TestFullPath $(if ($env:PIRATES_TEST_GAME) { $env:PIRATES_TEST_GAME } else { Join-Path $root "..\testgame" })
$out = Get-TestOutput $root
if (-not $env:SEA60_FIXTURE) { throw "set SEA60_FIXTURE to the UDATA folder of a save at sea" }
# Every path is checked before anything is deleted (tools/test/safe-paths.ps1):
# the fixture must be a folder with a save in it, and no folder this script
# clears (the run's log folder, the staging copy, the test game's UDATA, TDATA
# and CACHE) may be, hold or sit inside it, nor inside the -Save folder.
Assert-TestTag $Tag
# Validate names before comparing them: drive.ps1 passes them to Env:, which
# interprets path separators and wildcards.
$extraNames = @($Env | Where-Object { $_ } | ForEach-Object { ($_ -split '=', 2)[0] })
Assert-TestOverrides $Env
$fix = Get-TestFullPath $env:SEA60_FIXTURE
$ud = Join-Path $g "UDATA"
$data = "UDATA", "TDATA", "CACHE" | ForEach-Object { Join-Path $g $_ }
if (-not (Test-Path -LiteralPath $fix -PathType Container)) { throw "SEA60_FIXTURE is not a folder: $fix" }
Assert-TestRealPath $fix
Assert-TestTree $fix
if (-not (Get-ChildItem -LiteralPath $fix -Recurse -File -Force -ErrorAction Stop | Select-Object -First 1)) { throw "SEA60_FIXTURE holds no files: $fix" }
$runs = Get-TestFullPath $(if ($env:SEA60_RUNS) { $env:SEA60_RUNS } else { Join-Path $env:TEMP "sea60" })
$log = Join-Path $runs $Tag
Assert-TestInside $log $runs
Assert-TestGame $g
Assert-TestNoOverlap -Delete @($g) -Keep @($fix) -Action 'install a fixture in'
if ($Save) { $Save = Get-TestFullPath $Save }
Assert-TestLayout $g $out (Join-Path $out "saves") $Tag $log $Save
if ($Save) {
  # A new or empty folder, filled at the end from a copy made beside it.
  Assert-TestNoOverlap -Delete @($Save) -Keep @($fix, $g, $log)
  if (Test-Path -LiteralPath $Save) {
    if (-not (Test-Path -LiteralPath $Save -PathType Container) -or (Get-ChildItem -LiteralPath $Save -Force | Select-Object -First 1)) {
      throw "-Save must name a new or empty folder: $Save"
    }
  }
}
# The run's rate comes from a settings file of its own (below), which -Flip
# rewrites: an extra that sets the file or a rate would override it.
foreach ($name in $extraNames) {
  if ($name -in "RECOMP_DISPLAY_CONFIG", "RECOMP_PIRATES_SEA_FPS", "RECOMP_PIRATES_SEA_60", "RECOMP_PIRATES_GAME_FPS") {
    throw "$name cannot be given here: the run's rate is -Rate (and -Flip), in the run's own settings file"
  }
}
if ($Sea60) { $Rate = 60 }
# Keep the build out of all cleanup and output paths. Assert-TestLayout above
# already checks for junctions in the run path and its contents.
$buildIni = Join-Path (Split-Path -Parent $exe) "pirates.ini"
Assert-TestRealPath $exe
Assert-TestRealPath $buildIni
Assert-TestNoOverlap -Delete (@($log, $out, $Save) + $data) -Keep @($exe, $buildIni)
function Get-IniHash {
  if (Test-Path -LiteralPath $buildIni -ErrorAction Stop) {
    (Get-FileHash -LiteralPath $buildIni -Algorithm SHA256 -ErrorAction Stop).Hash
  } else { "none" }
}
$lines = @()
try {
  $buildIniHash = Get-IniHash
  if ($buildIniHash -ne "none") { $lines = @(Get-Content -LiteralPath $buildIni -ErrorAction Stop) }
} catch { throw "could not read the build's settings file $buildIni : $_" }
# The runtime stores at most 64 keys. Put the controlled settings first,
# using the last game_fps definition as the runtime does for duplicates.
$gameFps = $lines | Where-Object { $_ -cmatch '^\s*game_fps\s*=' } | Select-Object -Last 1
if (-not $gameFps) { $gameFps = "game_fps = 30" }
$lines = @("sea_fps = $Rate", "sea_60 = 0", $gameFps) + @($lines | Where-Object { $_ -notmatch '^\s*(sea_fps|sea_60|game_fps)\s*=' })
$stage = Get-TestStagePath $ud (@($fix, $log, $out, $Save) + $data)
if ($Save) {
  $tmp = Get-TestStagePath $Save @($fix, $log, $out, $g, $stage, $Save)
  Assert-TestDirectoryPath $tmp
}
Copy-TestStage $fix $stage

# drive.ps1 sets the run's variables in this PowerShell: clear the last run's
Get-ChildItem Env: | Where-Object { $_.Name -like "RECOMP_*" } | ForEach-Object { Remove-Item -LiteralPath "Env:$($_.Name)" }
try {
  Remove-TestTree $log
  New-Item -ItemType Directory -Path $log -ErrorAction Stop | Out-Null
  foreach ($x in "TDATA", "CACHE", "UDATA") { Remove-TestTree (Join-Path $g $x) }
  [IO.Directory]::Move($stage, $ud)
} catch { throw "could not install fixture; completed copy at $stage : $_" }

# The run's own settings file, in its log folder: the build's (its display
# settings) with the sea's rate set to -Rate, given to the game as
# RECOMP_DISPLAY_CONFIG. -Flip's changes are written there (sea60_test.c), so
# the build's own pirates.ini is never changed by a run.
$ini = Join-Path $log "pirates.ini"
try {
  $file = [IO.File]::Open($ini, 'CreateNew', 'Write')
  try {
    $bytes = [Text.Encoding]::UTF8.GetBytes(($lines -join "`r`n") + "`r`n")
    $file.Write($bytes, 0, $bytes.Length)
  } finally { $file.Dispose() }
} catch { throw "could not make the run's settings file $ini : $_" }

# The save's UDATA, as it is now, into -Save: copied beside it, then moved in.
function Save-Udata {
  if (-not $Save) { return }
  Copy-TestStage $ud $tmp
  Publish-TestStage $tmp $Save
}
# PIRATES_TEST_DRY_RUN: stop here, before the game (tools/test/safe-paths.tests.ps1).
if ($env:PIRATES_TEST_DRY_RUN) { Save-Udata; "dry run $Tag"; return }

$a = @("start", "-Tag", $Tag, "-KeepData", "RECOMP_FRAME_INTERP=$Interp", "RECOMP_DISPLAY_CONFIG=$ini")
if ($Pin)     { $a += "RECOMP_PIRATES_SEA60_PIN=$Pin" }
if ($Poke)    { $a += "RECOMP_PIRATES_SEA60_POKE=$Poke" }
if ($NoShips) { $a += "RECOMP_PIRATES_SEA60_NOSHIPS=1" }
if ($Flip)    { $a += "RECOMP_PIRATES_SEA60_FLIP=$Flip" }
$a += $Env
# The game has its own copy of the variables: leave none of them behind that
# would give a later run in this shell this run's settings file.
try { & $d -HarnessLog $log -Harness sea -CaptureAudio:$Sound @a | Out-Null }
finally { Remove-Item -LiteralPath Env:RECOMP_DISPLAY_CONFIG -ErrorAction SilentlyContinue }

# Main menu -> LOAD GAME -> the first save -> at sea (about 100 s)
& $d wait 37 | Out-Null; & $d press start | Out-Null; & $d wait 20 | Out-Null
& $d press dpad_down:250 | Out-Null; & $d wait 2 | Out-Null; & $d press a | Out-Null; & $d wait 6 | Out-Null
& $d press a | Out-Null; & $d wait 4 | Out-Null; & $d press a | Out-Null; & $d wait 30 | Out-Null
& $d press a | Out-Null
"$([DateTime]::Now.ToString('HH:mm:ss.fff')) atsea" | Set-Content "$log\marks.txt"
function Mark($m) { "$([DateTime]::Now.ToString('HH:mm:ss.fff')) $m" | Add-Content "$log\marks.txt" }
switch ($Script) {
  "accept" {   # 30 s straight, 25 s turning left, 25 s right, 30 s with no input
    & $d wait 30 | Out-Null; & $d screen "s1" | Out-Null; Mark "left"
    & $d press lstick_left:25000 | Out-Null; & $d wait 25 | Out-Null; & $d screen "s2" | Out-Null; Mark "right"
    & $d press lstick_right:25000 | Out-Null; & $d wait 25 | Out-Null; & $d screen "s3" | Out-Null; Mark "idle"
    & $d wait 30 | Out-Null; & $d screen "s4" | Out-Null; Mark "end"
  }
  "drift" {    # 11 minutes; A every 30 s, the same in both runs, closes the crew's dialogs
    foreach ($k in 1..11) {
      & $d wait 29 | Out-Null; & $d screen ("m{0:D2}a" -f $k) | Out-Null; & $d press a | Out-Null
      & $d wait 29 | Out-Null; & $d screen ("m{0:D2}b" -f $k) | Out-Null; & $d press a | Out-Null; Mark "m$k"
    }
  }
  "burst" {    # 3 x 32 in-game frames ~125 ms apart (bob.py)
    $req = Join-Path $out "shot_$Tag.req"
    foreach ($k in 1..3) {
      & $d wait 12 | Out-Null
      foreach ($i in 1..32) {
        $bmp = "$log\b$k-$('{0:D2}' -f $i).bmp"
        Assert-TestOutputFile "$req.tmp"
        Assert-TestOutputFile $req
        [IO.File]::WriteAllText("$req.tmp", "$bmp`n"); Move-Item -Force -LiteralPath "$req.tmp" -Destination $req -ErrorAction Stop
        $sw = [Diagnostics.Stopwatch]::StartNew()
        while (-not (Test-Path $bmp) -and $sw.ElapsedMilliseconds -lt 3000) { Start-Sleep -Milliseconds 5 }
        "$k $i $([DateTime]::Now.ToString('HH:mm:ss.fff'))" | Add-Content "$log\burst.txt"
        Start-Sleep -Milliseconds 60
      }
    }
  }
  "keys" {     # -Keys "start,wait:2,lt,a,shot": after -SailFirst s, a screen after each press
    & $d wait $SailFirst | Out-Null; $n = 0
    foreach ($k in ($Keys -split ',')) {
      $n++
      if ($k -like "wait:*") { & $d wait ([double]$k.Substring(5)) | Out-Null; continue }
      if ($k -eq "shot") { & $d screen ("k{0:D2}" -f $n) | Out-Null; continue }
      & $d press $k | Out-Null; & $d wait 2.5 | Out-Null; & $d screen ("k{0:D2}" -f $n) | Out-Null
    }
  }
  "idle" { foreach ($k in 1..6) { & $d wait 15 | Out-Null; & $d screen "s$k" | Out-Null } }
}
& $d stop | Out-Null
Save-Udata
Get-ChildItem -LiteralPath (Join-Path $out "runs") -File | Where-Object {
  $_.Name -like "$Tag.*" -or $_.Name -like "${Tag}_*"
} | ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $log -ErrorAction SilentlyContinue }
if ((Get-IniHash) -ne $buildIniHash) { throw "the build's own $buildIni changed during the run" }
"done $Tag"
