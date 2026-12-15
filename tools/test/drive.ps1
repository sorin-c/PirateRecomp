# Drive a live game session.
#   drive.ps1 start [-Tag t] [-KeepData] [-SaveDir d] [-Sound] [-Visible]
#                                                                 start the game, headless
#   drive.ps1 press a dpad_down:300 ...                           append presses (one per arg)
#   drive.ps1 shot [name]                                         screenshot -> runs\<tag>_<name>.png
#   drive.ps1 screen [name]                                       the same, as presented (overlay, menu)
#   drive.ps1 capture [name]                                      the same, plus a replayable .d3dcap (as F11)
#   drive.ps1 wait <seconds>                                      sleep
#   drive.ps1 log [pattern] [n]                                   tail / grep the run log
#   drive.ps1 stop                                                kill the game, keep the log
#
# Runs are headless (RECOMP_HEADLESS=1): the window opens off the desktop, off
# the taskbar and is never active, and no real keyboard or pad is read on any
# port -- the presses above are the game's only input. Pictures come from the
# game itself (RECOMP_SHOT_REQUEST), so shot works with the window out of sight.
# -Visible is the old background mode, for watching a run: the window is on
# the desktop behind the others and never active, but real devices are read
# again on the ports the script does not own (a pad in slot 2 reaches the game).
[CmdletBinding(PositionalBinding = $false)]
param([Parameter(Position = 0)][string]$Cmd,
      [Parameter(Position = 1, ValueFromRemainingArguments = $true)][string[]]$Rest,
      [string]$HarnessLog, [ValidateSet('sea', 'battle')][string]$Harness, [switch]$CaptureAudio)
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot "..\.."))
. (Join-Path $PSScriptRoot "safe-paths.ps1")
$sp = Get-TestOutput $root
$state = Join-Path $sp "drive_state.txt"
$runs = Join-Path $sp "runs"
$game = Get-TestFullPath $(if ($env:PIRATES_TEST_GAME) { $env:PIRATES_TEST_GAME } else { Join-Path $PSScriptRoot "..\..\..\testgame" })

function Get-State([switch]$ForStart) {
  Assert-TestNoOverlap -Delete @($sp) -Keep @($game, $env:SEA60_FIXTURE) -Action 'use output at'
  Assert-TestOutputFile $state
  $s = @{}
  if (Test-Path -LiteralPath $state -PathType Leaf) {
    foreach ($line in (Get-Content -LiteralPath $state -ErrorAction Stop)) {
      $k, $v = $line -split '=', 2
      if (-not $k -or $null -eq $v -or $s.ContainsKey($k)) {
        if ($ForStart) { return @{} }
        throw "invalid session state at $state"
      }
      $s[$k] = $v
    }
    if (-not $ForStart) { Assert-TestTag $s.tag "session tag in $state" }
  }
  $s
}
# The game this session started, or $null: the state's pid only counts while
# that process is still the one started (its start time and executable), so
# a pid Windows has since given to another program is never stopped.
function Get-Game($s) {
  $processId = 0; $started = 0L
  if (-not [int]::TryParse($s.pid, [ref]$processId) -or -not [long]::TryParse($s.started, [ref]$started)) { return $null }
  $p = Get-Process -Id $processId -ErrorAction SilentlyContinue
  if (-not $p) { return $null }
  try { $st = $p.StartTime.ToUniversalTime().Ticks; $path = $p.Path } catch { return $null }
  if ($started -ne $st) { return $null }
  if (-not $s.exe -or -not $path -or $path -ine $s.exe) { return $null }
  $p
}

switch ($Cmd) {
  "start" {
    $tag = "live"; $keep = $false; $saveDir = ""; $sound = $false; $visible = $false; $extra = @{}
    for ($i = 0; $i -lt $Rest.Count; $i++) {
      switch ($Rest[$i]) {
        "-Tag" { $tag = $Rest[++$i] } "-KeepData" { $keep = $true } "-SaveDir" { $saveDir = $Rest[++$i] }
        "-Sound" { $sound = $true } "-Visible" { $visible = $true }
        default { if ($Rest[$i]) { $k, $v = $Rest[$i] -split '=', 2; $extra[$k] = $v } }   # an empty @Env splat passes $null
      }
    }
    # The tag names files in the work folder; the game folder's data is only
    # cleared in a marked test copy (safe-paths.ps1). Checked before anything.
    Assert-TestTag $tag
    Assert-TestOverrides @($extra.Keys | ForEach-Object { "$_=$($extra[$_])" })
    Assert-TestInheritedPaths @($extra.Keys)
    $exe = Get-TestExecutable $root
    if (-not $keep) { Assert-TestGame $game }
    $saves = if ($saveDir) { Get-TestFullPath $saveDir } else { Join-Path $sp "saves" }
    if ($HarnessLog) { $HarnessLog = Get-TestFullPath $HarnessLog }
    if ([bool]$Harness -ne [bool]$HarnessLog -or ($CaptureAudio -and $Harness -ne 'sea')) {
      throw "invalid test harness or log folder: $Harness $HarnessLog"
    }
    Assert-TestLayout $game $sp $saves $tag $HarnessLog
    # Sea and battle supply their own checked log folders outside the overrides.
    # Sea has already put the run's own settings file there.
    if ($HarnessLog -and (Get-ChildItem -LiteralPath $HarnessLog -Force -ErrorAction Stop |
        Where-Object { $_.Name -ne 'pirates.ini' } | Select-Object -First 1)) {
      throw "test harness log folder must hold no earlier output: $HarnessLog"
    }
    New-Item -ItemType Directory -Force $runs, $saves -ErrorAction Stop | Out-Null
    $req = Join-Path $sp "shot_$tag.req"
    if (-not $env:PIRATES_TEST_DRY_RUN) {
      $s = Get-State -ForStart; $old = Get-Game $s
      if ($old) {
        $old | Stop-Process -Force -ErrorAction Stop
        if (-not $old.WaitForExit(5000)) { throw "could not stop pid $($s.pid) for $state" }
      }
      Remove-TestOutputFile $req
    }
    # One save folder for every run: the runtime keeps the emulated console's
    # identity (console.ini, its MAC address) there, and XAPI signs the game's
    # settings and saves per console. A folder per run is a new console per
    # run, and the game then calls the last run's settings "damaged".
    $env:RECOMP_SAVE_DIR = $saves
    $env:RECOMP_GAME_DIR = $game
    if (-not $keep) { foreach ($d in "UDATA", "TDATA", "CACHE") { Remove-TestTree (Join-Path $game $d) } }
    # PIRATES_TEST_DRY_RUN: stop here, before the game (safe-paths.tests.ps1).
    if ($env:PIRATES_TEST_DRY_RUN) { "dry run $tag"; return }
    if ($sound) { Remove-Item Env:RECOMP_MUTE -ErrorAction SilentlyContinue } else { $env:RECOMP_MUTE = "1" }
    # Never in front, never the focus; headless also off the desktop and deaf
    # to the real keyboard and pads (a player's pad in another slot included).
    # Movies skipped, as the scripts' timings expect (the game's default is
    # to play them); RECOMP_PIRATES_SKIP_INTRO=0 among the extras plays them.
    $env:RECOMP_PIRATES_SKIP_INTRO = "1"
    $env:RECOMP_WINDOW_BACKGROUND = "1"
    if ($visible) { Remove-Item Env:RECOMP_HEADLESS -ErrorAction SilentlyContinue } else { $env:RECOMP_HEADLESS = "1" }
    $env:RECOMP_SHOT_REQUEST = $req
    foreach ($k in $extra.Keys) { Set-Item "Env:$k" $extra[$k] }
    if (-not $env:RECOMP_PIRATES_TEST_PROBE) { $env:RECOMP_PIRATES_TEST_PROBE = "0" }
    $audio = $null
    if ($CaptureAudio) {
      $audio = Join-Path $HarnessLog 'audio'
      New-Item -ItemType Directory -Force $audio -ErrorAction Stop | Out-Null
    }
    $live = Join-Path $sp "live_$tag.txt"; Set-Content -LiteralPath $live -Value $null -Encoding ascii -ErrorAction Stop
    $env:RECOMP_INPUT_LIVE = $live
    $log = Join-Path $runs "$tag.log"
    # PIRATES_TEST_EXE: another build to run (a second build tree, so the
    # player's own build\Release is never rebuilt under them).
    try {
      if ($Harness -eq 'sea') { $env:RECOMP_PIRATES_SEA60_TEST = $HarnessLog }
      if ($Harness -eq 'battle') { $env:RECOMP_PIRATES_BTL_TEST = $HarnessLog }
      if ($CaptureAudio) { $env:RECOMP_AUDIO_CAPTURE = $audio }
      $p = Start-Process -FilePath $exe -WorkingDirectory (Split-Path $exe) `
           -RedirectStandardError $log -RedirectStandardOutput (Join-Path $runs "$tag.stdout") -PassThru -ErrorAction Stop
    } finally {
      if ($Harness -eq 'sea') { Remove-Item -LiteralPath Env:RECOMP_PIRATES_SEA60_TEST -ErrorAction SilentlyContinue }
      if ($Harness -eq 'battle') { Remove-Item -LiteralPath Env:RECOMP_PIRATES_BTL_TEST -ErrorAction SilentlyContinue }
      if ($CaptureAudio) { Remove-Item -LiteralPath Env:RECOMP_AUDIO_CAPTURE -ErrorAction SilentlyContinue }
    }
    $started = try { $p.StartTime.ToUniversalTime().Ticks } catch { "" }
    $exePath = try { $p.Path } catch { "" }
    "pid=$($p.Id)`nstarted=$started`nexe=$exePath`ntag=$tag`nlive=$live`nlog=$log`nreq=$req`nt0=$([DateTime]::Now.Ticks)" | Set-Content -LiteralPath $state -ErrorAction Stop
    "started pid $($p.Id) tag $tag$(if ($visible) { ' (visible)' } else { ' (headless)' })"
  }
  "press" {
    $s = Get-State
    if (-not (Get-Game $s)) { "no live session at $state"; return }
    $live = Join-Path $sp "live_$($s.tag).txt"
    Assert-TestOutputFile $live
    foreach ($r in $Rest) { [IO.File]::AppendAllText($live, "$r`n") }
    "pressed: $($Rest -join ' ')"
  }
  "wait" { Start-Sleep -Milliseconds ([int]([double]$Rest[0] * 1000)) }
  { $_ -in "shot", "capture", "screen" } {
    $s = Get-State
    if ($Rest) { Assert-TestTag $Rest[0] 'screenshot name' 'file' }
    if (-not (Get-Game $s)) { "no live session at $state"; return }
    $t0 = 0L
    if (-not [long]::TryParse($s.t0, [ref]$t0) -or $t0 -lt 1 -or $t0 -gt [DateTime]::Now.Ticks) {
      throw "invalid session time at $state"
    }
    $el = [long](([DateTime]::Now.Ticks - $t0) / 1e7)
    $name = if ($Rest) { $Rest[0] } else { "t$el" }
    & (Join-Path $PSScriptRoot "shot.ps1") -ProcessId $s.pid -Out (Join-Path $runs "$($s.tag)_$name.png") `
      -Request (Join-Path $sp "shot_$($s.tag).req") -Capture:($Cmd -eq "capture") -Screen:($Cmd -eq "screen")
    "elapsed $el s"
  }
  "log" {
    $s = Get-State
    $pat = if ($Rest.Count -ge 1) { $Rest[0] } else { "" }; $n = if ($Rest.Count -ge 2) { [int]$Rest[1] } else { 20 }
    if (-not $s.tag) { throw "no session at $state" }
    $log = Join-Path $runs "$($s.tag).log"
    Assert-TestRealPath $log
    $l = Get-Content -LiteralPath $log
    if ($pat) { $l | Select-String $pat | Select-Object -Last $n | % { "$_" } } else { $l | Select-Object -Last $n }
  }
  "stop" {
    $s = Get-State; $p = Get-Game $s
    if ($p) {
      $p | Stop-Process -Force -ErrorAction Stop
      if (-not $p.WaitForExit(5000)) { throw "could not stop pid $($s.pid) for $state" }
      Assert-TestOutputFile $state
      (Get-Content -LiteralPath $state | Where-Object { $_ -notlike "pid=*" -and $_ -notlike "started=*" }) |
        Set-Content -LiteralPath $state -ErrorAction Stop
      "stopped $($s.pid)"
    }
    elseif ($s.pid) { "not running (pid $($s.pid) is gone or another program now)" }
    else { "not running (nothing started, or already stopped)" }
  }
  "alive" { $s = Get-State; if (Get-Game $s) { "alive" } else { "exited" } }
}
