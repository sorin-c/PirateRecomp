# Tests for tools/test/safe-paths.ps1 and the scripts that use it. No game,
# no build: each case makes a throwaway tree of sentinel files, runs a script
# with PIRATES_TEST_DRY_RUN=1 (it stops before starting the game), and checks
# that a refused run deleted nothing and a good run cleared only what it
# should. Exit code 1 if any case fails.
#
#   pwsh -NoProfile -File tools/test/safe-paths.tests.ps1 [-Work <folder>]
#
# The script cases need Windows (the scripts build paths with '\'); the
# helper's own cases run anywhere.
param([string]$Work = "")
$ErrorActionPreference = "Stop"
$here = $PSScriptRoot
$repo = [IO.Path]::GetFullPath((Join-Path $here (Join-Path ".." "..")))
. (Join-Path $here "safe-paths.ps1")
$script:fails = 0; $script:passes = 0
function Pass($m) { $script:passes++; "ok    $m" }
function Fail($m) { $script:fails++; "FAIL  $m" }
function Check($cond, $m) { if ($cond) { Pass $m } else { Fail $m } }
function Throws([scriptblock]$b) { try { & $b | Out-Null; $false } catch { $true } }

# ---- the helper ------------------------------------------------------------
$sep = [IO.Path]::DirectorySeparatorChar
$base = if ($Work) { $Work } else { Join-Path ([IO.Path]::GetTempPath()) "safe-paths-tests-$PID" }
New-Item -ItemType Directory -Force $base | Out-Null
$base = Get-TestFullPath $base
$U = Join-Path $base "UDATA"

foreach ($t in "N30", "sea", "a.b", "run_1-x") { Check (-not (Throws { Assert-TestTag $t })) "tag '$t' allowed" }
foreach ($t in "", ".", "..", "a\b", "a/b", "..\x", "../x", "C:x", "a b") { Check (Throws { Assert-TestTag $t }) "tag '$t' refused" }

Check (Test-TestPathOverlap $U $U) "a folder overlaps itself"
Check (Test-TestPathOverlap $U (Join-Path $U "sub")) "a folder overlaps one inside it"
Check (Test-TestPathOverlap (Join-Path $U "sub") $U) "a folder overlaps the one holding it"
Check (Test-TestPathOverlap $U ($U.ToLowerInvariant())) "case does not matter"
Check (Test-TestPathOverlap "$U$sep" $U) "a trailing separator does not matter"
Check (-not (Test-TestPathOverlap $U "$U-backup")) "UDATA and UDATA-backup do not overlap"
Check (-not (Test-TestPathOverlap $U "$U.new")) "UDATA and UDATA.new do not overlap"
Check (Throws { Assert-TestNoOverlap -Delete @((Join-Path $base "x")) -Keep @((Join-Path $base (Join-Path "x" "fixture"))) }) "deleting a folder that holds a kept one is refused"
Check (-not (Throws { Assert-TestNoOverlap -Delete @($U) -Keep @("$U-backup") })) "deleting a sibling of a kept folder is allowed"
Check (-not (Throws { Assert-TestInside (Join-Path $base "runs$($sep)t") (Join-Path $base "runs") })) "a tag folder is inside its runs folder"
Check (Throws { Assert-TestInside (Join-Path $base "runs") (Join-Path $base "runs") }) "the runs folder is not inside itself"
Check (Throws { Assert-TestInside (Join-Path $base "runs2") (Join-Path $base "runs") }) "runs2 is not inside runs"
$mg = Join-Path $base "marked"; New-Item -ItemType Directory -Force $mg | Out-Null
Check (Throws { Assert-TestGame $mg }) "a game folder without the marker is refused"
New-Item -ItemType File -Force (Join-Path $mg $TestGameMarker) | Out-Null
Check (-not (Throws { Assert-TestGame $mg })) "a marked game folder is allowed"

# ---- the scripts (Windows) -------------------------------------------------
if (-not $IsWindows -and $PSVersionTable.PSEdition -eq "Core") {
  "skip  script cases: they need Windows"
} else {
  $pwsh = (Get-Process -Id $PID).Path

  # A fresh tree: a test game with sentinels in UDATA, TDATA and CACHE, a
  # fixture (a save's UDATA) beside it, a runs folder and a work folder.
  function New-Tree([switch]$Unmarked) {
    $t = Join-Path $base ("t" + [Guid]::NewGuid().ToString("N").Substring(0, 8))
    $g = Join-Path $t "testgame"
    foreach ($x in "UDATA", "TDATA", "CACHE") { New-Item -ItemType Directory -Force (Join-Path $g $x) | Out-Null; Set-Content (Join-Path $g "$x\old-$x.txt") "old $x" }
    Set-Content (Join-Path $g "default.xbe") "xbe"
    if (-not $Unmarked) { New-Item -ItemType File (Join-Path $g $TestGameMarker) | Out-Null }
    New-Item -ItemType Directory -Force "$t\fixture\5454008F" | Out-Null; Set-Content "$t\fixture\5454008F\save.dat" "the fixture"
    New-Item -ItemType Directory -Force "$t\runs", "$t\out" | Out-Null
    $t
  }
  # Every file under t, with its contents.
  function Get-Files($t) {
    $h = @{}
    Get-ChildItem -LiteralPath $t -Recurse -File -Force | ForEach-Object { $h[$_.FullName.Substring($t.Length)] = Get-Content -Raw -LiteralPath $_.FullName }
    $h
  }
  function Same-Files($a, $b) {
    if ($a.Count -ne $b.Count) { return $false }
    foreach ($k in $a.Keys) { if (-not $b.ContainsKey($k) -or $a[$k] -ne $b[$k]) { return $false } }
    $true
  }
  # Run a script in its own PowerShell, dry: its exit code and output.
  function Invoke-Dry($t, $script, [string[]]$scriptArgs, $vars) {
    $old = @{}
    $set = @{ PIRATES_TEST_DRY_RUN = "1"; PIRATES_TEST_GAME = "$t\testgame"; PIRATES_TEST_OUT = "$t\out";
              PIRATES_TEST_EXE = "$t\no-such.exe"; SEA60_RUNS = "$t\runs"; BATTLE60_RUNS = "$t\runs"; SEA60_FIXTURE = "$t\fixture" }
    foreach ($k in $vars.Keys) { $set[$k] = $vars[$k].Replace("<T>", $t) }
    $scriptArgs = @($scriptArgs | ForEach-Object { $_.Replace("<T>", $t) })
    foreach ($k in $set.Keys) { $old[$k] = [Environment]::GetEnvironmentVariable($k); [Environment]::SetEnvironmentVariable($k, $set[$k]) }
    # Windows PowerShell 5.1 turns a child's stderr into error records:
    # with "Stop" the first refusal would end this script.
    $ErrorActionPreference = "Continue"
    try {
      $o = & $pwsh -NoProfile -NonInteractive -File (Join-Path $repo $script) @scriptArgs 2>&1 | Out-String
      @{ code = $LASTEXITCODE; out = $o }
    } finally {
      foreach ($k in $old.Keys) { [Environment]::SetEnvironmentVariable($k, $old[$k]) }
    }
  }
  # A run that must be refused: non-zero exit, no "dry run", no file changed.
  function Refused($name, $script, [string[]]$scriptArgs, $vars = @{}, [switch]$Unmarked, [scriptblock]$Prepare) {
    $t = New-Tree -Unmarked:$Unmarked
    if ($Prepare) { & $Prepare $t }
    $before = Get-Files $t
    $r = Invoke-Dry $t $script $scriptArgs $vars
    $after = Get-Files $t
    Check ($r.code -ne 0 -and $r.out -notmatch "dry run" -and (Same-Files $before $after)) "$name is refused, nothing deleted"
    if ($r.code -eq 0 -or $r.out -match "dry run") { "      output: $($r.out.Trim())" }
  }

  $sea = "tools\sea60\sea.ps1"; $btl = "tools\battle60\battle.ps1"; $drv = "tools\test\drive.ps1"; $run = "tools\test\run.ps1"

  # sea.ps1: the review's case, the fixture an earlier run's export in
  # <runs>\<tag>, run again with that tag.
  Refused "sea: fixture in <runs>\<tag> of the same tag" $sea @("-Tag", "baseline") @{ SEA60_FIXTURE = "<T>\runs\baseline\save" } -Prepare {
    param($t) New-Item -ItemType Directory -Force "$t\runs\baseline\save" | Out-Null; Set-Content "$t\runs\baseline\save\s.dat" "export" }
  foreach ($f in "testgame\TDATA", "testgame\CACHE", "testgame\UDATA.new", "testgame\UDATA", "testgame") {
    Refused "sea: fixture at $f" $sea @("-Tag", "t1") @{ SEA60_FIXTURE = "<T>\$f" } -Prepare ([scriptblock]::Create(
      "param(`$t) New-Item -ItemType Directory -Force `"`$t\$f`" | Out-Null; Set-Content `"`$t\$f\s.dat`" 'fixture copy'"))
  }
  foreach ($s in "testgame\UDATA", "fixture", ".", "testgame\exported", "out", "runs\t1") {
    Refused "sea: -Save at $s" $sea @("-Tag", "t1", "-Save", "<T>\$s") -Prepare { param($t) Set-Content "$t\out\keep.txt" "kept" }
  }
  foreach ($tag in "..", "..\x", "a/b") { Refused "sea: tag '$tag'" $sea @("-Tag", $tag) }
  Refused "sea: unmarked test game" $sea @("-Tag", "t1") -Unmarked

  # sea.ps1, a good run: the fixture replaces UDATA, TDATA and CACHE are
  # cleared, -Save gets the save, nothing else changes.
  $t = New-Tree
  $r = Invoke-Dry $t $sea @("-Tag", "good", "-Save", "$t\exported") @{}
  $ok = $r.code -eq 0 -and $r.out -match "dry run good" -and
        (Get-Content -Raw "$t\testgame\UDATA\5454008F\save.dat").Trim() -eq "the fixture" -and
        -not (Test-Path "$t\testgame\TDATA") -and -not (Test-Path "$t\testgame\CACHE") -and
        -not (Test-Path "$t\testgame\UDATA\old-UDATA.txt") -and
        (Get-Content -Raw "$t\fixture\5454008F\save.dat").Trim() -eq "the fixture" -and
        (Get-Content -Raw "$t\exported\5454008F\save.dat").Trim() -eq "the fixture" -and
        (Test-Path "$t\runs\good" -PathType Container) -and (Test-Path "$t\testgame\default.xbe")
  Check $ok "sea: a good marked run clears only the test game's data and exports the save"
  if (-not $ok) { "      output: $($r.out.Trim())" }

  # sea.ps1: the run's own settings file (R6). The build's pirates.ini
  # (beside PIRATES_TEST_EXE) gives the display settings and is not changed.
  foreach ($e in "RECOMP_PIRATES_SEA_FPS=90", "RECOMP_DISPLAY_CONFIG=<T>\x.ini", "RECOMP_PIRATES_SEA_60=1", "RECOMP_PIRATES_GAME_FPS=60") {
    Refused "sea: extra $e" $sea @("-Tag", "t1", $e)
  }
  $t = New-Tree
  Set-Content "$t\pirates.ini" "resolution = 720`r`nsea_fps = 90`r`n  sea_60 = 1`r`n"
  $h = (Get-FileHash "$t\pirates.ini").Hash
  $r = Invoke-Dry $t $sea @("-Tag", "rate", "-Rate", "60", "-Flip", "30000=120") @{}
  $run = if (Test-Path "$t\runs\rate\pirates.ini") { Get-Content "$t\runs\rate\pirates.ini" } else { @() }
  Check ($r.code -eq 0 -and ($run -contains "resolution = 720") -and ($run -contains "sea_fps = 60") -and
         ($run -contains "sea_60 = 0") -and ($run -contains "game_fps = 30") -and -not ($run -match "sea_fps = 90") -and
         -not ($run -match "sea_60 = 1") -and (Get-FileHash "$t\pirates.ini").Hash -eq $h) "sea: the run gets its own settings file at -Rate, the build's is unchanged"
  $t = New-Tree
  $r = Invoke-Dry $t $sea @("-Tag", "nobuildini") @{}
  $run = if (Test-Path "$t\runs\nobuildini\pirates.ini") { Get-Content "$t\runs\nobuildini\pirates.ini" } else { @() }
  Check ($r.code -eq 0 -and ($run -contains "sea_fps = 30") -and -not (Test-Path "$t\pirates.ini")) "sea: with no build settings file the run's has the baseline rate, and none is made beside the build"

  # battle.ps1
  foreach ($tag in "..", "..\x", "a/b") { Refused "battle: tag '$tag'" $btl @("-Tag", $tag) }
  Refused "battle: unmarked test game" $btl @("-Tag", "b1") -Unmarked
  Refused "battle: runs folder at the test game" $btl @("-Tag", "TDATA") @{ BATTLE60_RUNS = "<T>\testgame" }
  $t = New-Tree; New-Item -ItemType Directory -Force "$t\runs\b1" | Out-Null; Set-Content "$t\runs\b1\old.log" "old"
  $r = Invoke-Dry $t $btl @("-Tag", "b1") @{}
  Check ($r.code -eq 0 -and $r.out -match "dry run b1" -and -not (Test-Path "$t\runs\b1\old.log") -and (Test-Path "$t\fixture\5454008F\save.dat")) "battle: a good marked run clears only its own log folder"

  # drive.ps1 and run.ps1
  Refused "drive: start in an unmarked game folder" $drv @("start", "-Tag", "d1") -Unmarked
  Refused "drive: tag '..\x'" $drv @("start", "-Tag", "..\x")
  Refused "run: unmarked game folder" $run @("-Tag", "r1") -Unmarked
  Refused "run: tag '..'" $run @("-Tag", "..")
  $t = New-Tree
  $r = Invoke-Dry $t $drv @("start", "-Tag", "d1") @{}
  Check ($r.code -eq 0 -and $r.out -match "dry run d1" -and -not (Test-Path "$t\testgame\UDATA") -and (Test-Path "$t\testgame\default.xbe") -and (Test-Path "$t\fixture\5454008F\save.dat")) "drive: a marked start clears only UDATA, TDATA and CACHE"
  $t = New-Tree -Unmarked
  $r = Invoke-Dry $t $drv @("start", "-Tag", "d2", "-KeepData") @{}
  Check ($r.code -eq 0 -and (Test-Path "$t\testgame\UDATA\old-UDATA.txt")) "drive: -KeepData needs no marker and keeps the data"
}

if (-not $Work) { Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue }
"$($script:passes) passed, $($script:fails) failed"
if ($script:fails) { exit 1 }
