# Tests for tools/test/safe-paths.ps1 and the scripts that use it. No game,
# no build: each case makes a throwaway tree of sentinel files, runs a script
# in dry-run mode or with a harmless executable, and checks that a refused
# run deleted nothing and a good run cleared only what it should. With
# -ConfigProbe the sea launch case uses the standalone runtime reader/writer
# (see sea-config-probe.c).
# Exit code 1 if any case fails.
#
#   pwsh -NoProfile -File tools/test/safe-paths.tests.ps1 [-Work <folder>]
#
# The script cases need Windows (the scripts build paths with '\'); the
# helper's own cases run anywhere.
param([string]$Work = "", [string]$ConfigProbe = "")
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
$parent = Get-TestFullPath $(if ($Work) { $Work } else { [IO.Path]::GetTempPath() })
Assert-TestRealPath $parent
$base = Get-TestStagePath (Join-Path $parent "safe-paths-tests") @()
New-Item -ItemType Directory -Path $base | Out-Null
$junctions = [Collections.Generic.List[string]]::new()
try {
$U = Join-Path $base "UDATA"

foreach ($t in "N30", "sea", "a.b", "run_1-x") { Check (-not (Throws { Assert-TestTag $t })) "tag '$t' allowed" }
foreach ($t in "", ".", "..", "a\b", "a/b", "..\x", "../x", "C:x", "a b", "old.", "NUL.txt", "lPt9", "COM1.log", "a`n") {
  Check (Throws { Assert-TestTag $t }) "unsafe tag '$($t.Trim())' refused"
}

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
  # Include empty directories and record junctions without following them.
  function Get-Tree($t) {
    $h = @{}
    foreach ($item in Get-ChildItem -LiteralPath $t -Force) {
      $key = "\$($item.Name)"
      if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { $h[$key] = 'link' }
      elseif ($item.PSIsContainer) {
        $h[$key] = 'directory'
        $children = Get-Tree $item.FullName
        foreach ($child in $children.Keys) { $h["$key$child"] = $children[$child] }
      } else { $h[$key] = 'file:' + [Convert]::ToBase64String([IO.File]::ReadAllBytes($item.FullName)) }
    }
    $h
  }
  function Same-Tree($a, $b) {
    if ($a.Count -ne $b.Count) { return $false }
    foreach ($k in $a.Keys) { if (-not $b.ContainsKey($k) -or $a[$k] -ne $b[$k]) { return $false } }
    $true
  }
  function Drop-Tree($tree, $path) {
    foreach ($key in @($tree.Keys)) {
      if ($key -eq $path -or $key.StartsWith("$path\", [StringComparison]::OrdinalIgnoreCase)) { $tree.Remove($key) }
    }
  }
  function Add-FixtureTree($tree, $path) {
    foreach ($key in @($tree.Keys)) {
      if ($key -eq '\fixture' -or $key.StartsWith('\fixture\')) { $tree[$path + $key.Substring(8)] = $tree[$key] }
    }
  }
  # The run's own settings file, as sea.ps1 writes it with no build pirates.ini.
  function Add-RunIni($tree, $tag) {
    $tree["\runs\$tag\pirates.ini"] = 'file:' + [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("sea_fps = 30`r`nsea_60 = 0`r`ngame_fps = 30`r`n"))
  }
  function Invoke-Entry($entry, [string[]]$argv) {
    $leaf = Split-Path $entry -Leaf
    if ($leaf -eq 'drive.ps1') { & $entry @argv; return }
    # Array splatting supplies positional arguments to PowerShell scripts.
    $named = @{}
    for ($i = 0; $i -lt $argv.Count; $i++) {
      if ($argv[$i].StartsWith('-')) {
        $key = $argv[$i].Substring(1)
        if ($key -eq 'Sound') { $named[$key] = $true } else { $named[$key] = $argv[++$i] }
      }
      elseif ($leaf -eq 'run.ps1') {
        if (-not $named.ContainsKey('Env')) { $named['Env'] = @{} }
        $k, $v = $argv[$i] -split '=', 2
        $named['Env'][$k] = $v
      }
      else { $named['Env'] = @($named['Env'] | Where-Object { $_ }) + $argv[$i] }
    }
    & $entry @named
  }
  # $null removes the variable. Passed straight to .NET it becomes an empty
  # string, which PowerShell 7.5 and later keep as a set but empty variable.
  function Set-EnvValue([string]$Name, $Value) {
    if ($null -eq $Value) { $Value = [NullString]::Value }
    [Environment]::SetEnvironmentVariable($Name, $Value)
  }
  # Call the entry point in a child scope, so errors keep their full paths and
  # the export tests can model a persistent session and hook the copy cmdlet.
  function Invoke-Dry($t, $script, [string[]]$scriptArgs, $vars = @{}, [scriptblock]$InProcess, [switch]$LaunchStub) {
    $old = @{}
    $set = @{ PIRATES_TEST_DRY_RUN = "1"; PIRATES_TEST_GAME = "$t\testgame"; PIRATES_TEST_OUT = "$t\out";
              PIRATES_TEST_EXE = "$t\no-such.exe"; SEA60_RUNS = "$t\runs"; BATTLE60_RUNS = "$t\runs"; SEA60_FIXTURE = "$t\fixture";
              TEMP = $t; TMP = $t }
    foreach ($k in $vars.Keys) { $set[$k] = $vars[$k].Replace("<T>", $t) }
    if ($LaunchStub) {
      $set.PIRATES_TEST_DRY_RUN = $null
      $set.PIRATES_TEST_EXE = "$t\stub.exe"
    }
    $scriptArgs = @($scriptArgs | ForEach-Object { $_.Replace("<T>", $t) })
    foreach ($k in $set.Keys) { $old[$k] = [Environment]::GetEnvironmentVariable($k); Set-EnvValue $k $set[$k] }
    foreach ($v in (Get-ChildItem Env: | Where-Object { $_.Name -like 'RECOMP_*' })) {
      if (-not $old.ContainsKey($v.Name)) { $old[$v.Name] = $v.Value }
      if (-not $set.ContainsKey($v.Name)) { Set-EnvValue $v.Name $null }
    }
    $ErrorActionPreference = 'Continue'
    try {
      $entry = Join-Path $repo $script
      $o = if ($InProcess) { & $InProcess $entry $scriptArgs 2>&1 } else { Invoke-Entry $entry $scriptArgs 2>&1 }
      @{ code = 0; out = ($o | Out-String -Width 4096) }
    } catch {
      @{ code = 1; out = $_.ToString() }
    } finally {
      foreach ($v in (Get-ChildItem Env: | Where-Object { $_.Name -like 'RECOMP_*' })) { Set-EnvValue $v.Name $null }
      foreach ($k in $old.Keys) { Set-EnvValue $k $old[$k] }
    }
  }
  function Check-Result($ok, $name, $r) {
    Check $ok $name
    if (-not $ok) { "      exit $($r.code), output: $($r.out.Trim())" }
  }
  function Expected-Error($r, $reason, $path) {
    $r.code -ne 0 -and $r.out -notmatch 'dry run' -and
      $r.out.Contains($reason) -and $r.out.Contains($path)
  }
  function Refused($name, $script, [string[]]$scriptArgs, $reason, $path, $vars = @{}, [switch]$Unmarked, [scriptblock]$Prepare) {
    $t = New-Tree -Unmarked:$Unmarked
    if ($Prepare) { & $Prepare $t }
    $before = Get-Tree $t
    $r = Invoke-Dry $t $script $scriptArgs $vars
    Check-Result ((Expected-Error $r $reason $path.Replace('<T>', $t)) -and (Same-Tree $before (Get-Tree $t))) "$name is refused with its tree intact" $r
  }


  $sea = "tools\sea60\sea.ps1"; $btl = "tools\battle60\battle.ps1"; $drv = "tools\test\drive.ps1"; $run = "tools\test\run.ps1"

  foreach ($prefix in '\\?\', '\\.\') {
    Refused "sea: fixture via $prefix" $sea @('-Tag', 'baseline') 'unsupported Windows path namespace' "$prefix<T>\runs\baseline" @{
      SEA60_FIXTURE = "$prefix<T>\runs\baseline"
    } -Prepare {
      param($t) New-Item -ItemType Directory "$t\runs\baseline" | Out-Null
      Set-Content "$t\runs\baseline\save.dat" 'keep fixture and log tree'
    }
  }
  # Exercise ancestor expansion on volumes with short names enabled, including
  # runners whose TEMP already has a short component.
  $t = New-Tree
  $longParent = Join-Path $t 'Long Alias Fixture'
  New-Item -ItemType Directory "$longParent\baseline" | Out-Null
  Set-Content "$longParent\baseline\save.dat" 'short path fixture'
  $tempBefore = $env:TEMP; $tmpBefore = $env:TMP
  try {
    $env:TEMP = $base; $env:TMP = $base
    Add-Type -Name ShortTestPath -Namespace Test -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("kernel32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
public static extern uint GetShortPathName(string path, System.Text.StringBuilder result, uint size);
'@
    $short = New-Object Text.StringBuilder 32768
    $length = [Test.ShortTestPath]::GetShortPathName($longParent, $short, $short.Capacity)
    $shortParent = $short.ToString()
    if ($length -and $shortParent -ine $longParent) {
      Check ((Get-TestFullPath "$shortParent\missing\child") -ieq "$longParent\missing\child") 'short name expands above nonexistent output ancestors'
      $before = Get-Tree $t
      $r = Invoke-Dry $t $sea @('-Tag', 'baseline') @{
        SEA60_FIXTURE = "$shortParent\baseline"; SEA60_RUNS = $longParent
      }
      Check-Result ((Expected-Error $r 'refusing to delete' "$longParent\baseline") -and
        (Same-Tree $before (Get-Tree $t))) 'sea: short-name fixture and log overlap is refused' $r
    } else { 'skip  short alias: volume supplied no distinct 8.3 spelling' }
    $tilde = Join-Path $base 'literal~name'
    New-Item -ItemType Directory $tilde | Out-Null
    Check ((Get-TestFullPath "$tilde\new") -ieq "$tilde\new") 'existing tilde component resolves above a new path'
  } finally { $env:TEMP = $tempBefore; $env:TMP = $tmpBefore }

  Refused "sea: fixture in its log folder" $sea @("-Tag", "baseline") 'refusing to delete' '<T>\runs\baseline\save' @{ SEA60_FIXTURE = "<T>\runs\baseline\save" } -Prepare {
    param($t) New-Item -ItemType Directory -Force "$t\runs\baseline\save" | Out-Null; Set-Content "$t\runs\baseline\save\s.dat" "export"
  }
  foreach ($f in "testgame\TDATA", "testgame\CACHE", "testgame\UDATA.new", "testgame\UDATA", "testgame") {
    Refused "sea: fixture at $f" $sea @("-Tag", "t1") 'refusing to install a fixture in' "<T>\$f" @{ SEA60_FIXTURE = "<T>\$f" } -Prepare {
      param($t) New-Item -ItemType Directory -Force "$t\$f" | Out-Null; Set-Content "$t\$f\s.dat" 'fixture copy'
    }
  }
  foreach ($s in "testgame\UDATA", "fixture", ".", "testgame\exported", "out", "runs\t1") {
    $path = if ($s -eq '.') { '<T>' } else { "<T>\$s" }
    Refused "sea: -Save at $s" $sea @("-Tag", "t1", "-Save", "<T>\$s") 'refusing to' $path
  }
  Refused "sea: nonempty export" $sea @("-Tag", "t1", "-Save", "<T>\exported") '-Save must name a new or empty folder' '<T>\exported' -Prepare {
    param($t) New-Item -ItemType Directory "$t\exported" | Out-Null; Set-Content "$t\exported\keep.dat" "keep"
  }

  foreach ($entry in @(@($sea, 'SEA60_RUNS'), @($btl, 'BATTLE60_RUNS'))) {
    $driver, $runsVar = $entry
    $name = Split-Path $driver -Leaf
    foreach ($tag in "..", "..\x", "a/b", "old.", "NUL.txt") {
      Refused "$name tag '$tag'" $driver @("-Tag", $tag) 'must be one plain folder name' "'$tag'" -Prepare {
        param($t) New-Item -ItemType Directory "$t\runs\old" | Out-Null; Set-Content "$t\runs\old\keep.log" "keep"
      }
    }
    Refused "$name unmarked game" $driver @("-Tag", "good") 'is not marked as a test copy' '<T>\testgame' -Unmarked
    Refused "$name log is an ordinary file" $driver @('-Tag', 'baseline.txt') 'expected a directory' '<T>\runs\baseline.txt' -Prepare {
      param($t) Set-Content "$t\runs\baseline.txt" 'keep my notes'
    }
    Refused "$name junction in the log folder parent" $driver @("-Tag", "save") 'is a junction or symlink' '<T>\alias' @{
      $runsVar = '<T>\alias'; SEA60_FIXTURE = '<T>\runs\save'
    } -Prepare {
      param($t)
      New-Item -ItemType Directory "$t\runs\save" | Out-Null; Set-Content "$t\runs\save\keep.dat" "fixture"
      New-Item -ItemType Junction -Path "$t\alias" -Target "$t\runs" | Out-Null
      $junctions.Add("$t\alias")
    }
  }
  Refused "battle: log in the game" $btl @("-Tag", "TDATA") 'refusing to delete' '<T>\testgame\TDATA' @{ BATTLE60_RUNS = "<T>\testgame" }
  Refused "battle: log is the configured fixture" $btl @("-Tag", "fixture") 'refusing to delete' '<T>\fixture' @{ BATTLE60_RUNS = "<T>" }
  $t = New-Tree
  New-Item -ItemType Directory "$t\runs\b1" | Out-Null; Set-Content "$t\runs\b1\old.log" "old"
  $expected = Get-Tree $t; $expected.Remove('\runs\b1\old.log')
  $r = Invoke-Dry $t $btl @("-Tag", "b1")
  Check-Result ($r.code -eq 0 -and $r.out -match "dry run b1" -and (Same-Tree $expected (Get-Tree $t))) "battle: marked run clears only its log folder" $r

  foreach ($driver in $sea, $btl, $drv, $run) {
    $name = Split-Path $driver -Leaf
    $argsForRun = @("-Tag", "good")
    if ($driver -eq $drv) { $argsForRun = @("start") + $argsForRun }
    Refused "$name wildcard output" $driver $argsForRun 'wildcard characters' '<T>\out[1]' @{
      PIRATES_TEST_OUT = '<T>\out[1]'; SEA60_FIXTURE = '<T>\out1'
    } -Prepare {
      param($t)
      New-Item -ItemType Directory "$t\out[1]", "$t\out1" | Out-Null
      Set-Content "$t\out1\shot_good.req" 'keep this fixture file'
    }
    Refused "$name output in the fixture" $driver $argsForRun 'refusing to write to' '<T>\fixture' @{ PIRATES_TEST_OUT = '<T>\fixture' } -Prepare {
      param($t) Set-Content "$t\fixture\drive_state.txt" "keep state"; Set-Content "$t\fixture\shot_good.req" "keep request"
      Set-Content "$t\fixture\live_good.txt" "keep input"
    }
    Refused "$name output in game data" $driver $argsForRun 'refusing to write to' '<T>\testgame\TDATA' @{ PIRATES_TEST_OUT = '<T>\testgame\TDATA' }
  }
  Refused "sea: output is the empty export folder" $sea @("-Tag", "good", "-Save", "<T>\out") 'refusing to write to' '<T>\out'
  Refused "sea: driver argument cannot redirect the console identity" $sea @("-Tag", "good", "RECOMP_SAVE_DIR=<T>\fixture") 'invalid test override' 'RECOMP_SAVE_DIR'
  Refused "sea: driver argument cannot redirect later commands to the fixture" $sea @("-Tag", "good", "PIRATES_TEST_OUT=<T>\fixture") 'invalid test override' 'PIRATES_TEST_OUT'

  # sea.ps1: the run's own settings file (R6). The build's pirates.ini
  # (beside PIRATES_TEST_EXE) gives the display settings and is not changed.
  foreach ($e in "RECOMP_PIRATES_SEA_FPS=90", "RECOMP_DISPLAY_CONFIG=<T>\x.ini", "RECOMP_PIRATES_SEA_60=1", "RECOMP_PIRATES_GAME_FPS=60") {
    Refused "sea: extra $e" $sea @("-Tag", "t1", $e) 'cannot be given here' ($e -split '=')[0]
  }
  foreach ($name in '\RECOMP_DISPLAY_CONFIG', 'RECOMP_DISPLAY_CONFI?', 'RECOMP_DISPLAY_CONFI[G]') {
    Refused "sea: extra $name" $sea @("-Tag", "t1", "$name=<T>\pirates.ini") 'invalid test override' $name -Prepare {
      param($t) Set-Content "$t\pirates.ini" 'game_fps = 48'
    }
  }

  foreach ($build in 'build\Release', 'testgame\TDATA', 'out\runs') {
    $t = New-Tree
    New-Item -ItemType Directory -Force "$t\$build" | Out-Null
    Set-Content "$t\$build\game.exe" 'build executable sentinel'
    Set-Content "$t\$build\pirates.ini" 'game_fps = 48'
    $argsForRun = @('-Tag', 'Release', '-Rate', '60')
    $vars = @{ PIRATES_TEST_EXE = "$t\$build\game.exe" }
    if ($build -eq 'build\Release') { $vars.SEA60_RUNS = "$t\build" }
    $before = Get-Tree $t
    $r = Invoke-Dry $t $sea $argsForRun $vars
    Check-Result ((Expected-Error $r 'refusing to delete' "$t\$build\game.exe") -and
      (Same-Tree $before (Get-Tree $t))) "sea: refuses cleanup over the build in $build" $r
    if ($build -eq 'build\Release') {
      $vars.SEA60_RUNS = "$t\runs"
      $r = Invoke-Dry $t $sea $argsForRun $vars
      $after = Get-Tree $t
      Check-Result ($r.code -eq 0 -and $r.out -match 'dry run Release' -and
        $after['\runs\Release\pirates.ini'] -and $after["\$build\game.exe"] -eq $before["\$build\game.exe"] -and
        $after["\$build\pirates.ini"] -eq $before["\$build\pirates.ini"]) 'sea: separate run directory preserves the build on retry' $r
    }
  }

  $t = New-Tree
  New-Item -ItemType Directory "$t\runs\locked" | Out-Null
  Set-Content "$t\runs\locked\pirates.ini" 'previous run'
  Set-Content "$t\pirates.ini" 'game_fps = 48'
  $before = Get-Tree $t
  $lock = [IO.File]::Open("$t\pirates.ini", 'Open', 'Read', 'None')
  try { $r = Invoke-Dry $t $sea @('-Tag', 'locked') } finally { $lock.Dispose() }
  Check-Result ((Expected-Error $r 'could not read' "$t\pirates.ini") -and
    (Same-Tree $before (Get-Tree $t))) 'sea: locked build settings leave the old run and game data intact' $r
  $lock = [IO.File]::Open("$t\runs\locked\pirates.ini", 'Open', 'Read', 'Read')
  try { $r = Invoke-Dry $t $sea @('-Tag', 'locked') } finally { $lock.Dispose() }
  $after = Get-Tree $t
  foreach ($stage in Get-ChildItem -LiteralPath "$t\testgame" -Directory -Filter 'UDATA.partial-*') {
    Drop-Tree $after "\testgame\$($stage.Name)"
  }
  Check-Result ((Expected-Error $r 'could not clear' "$t\runs\locked") -and
    (Same-Tree $before $after)) 'sea: a locked old run stops cleanup before game data is touched' $r
  $r = Invoke-Dry $t $sea @('-Tag', 'locked')
  Check-Result ($r.code -eq 0 -and $r.out -match 'dry run locked' -and
    ((Get-Content -LiteralPath "$t\runs\locked\pirates.ini") -contains 'game_fps = 48') -and
    (Get-Tree $t)['\pirates.ini'] -eq $before['\pirates.ini']) 'sea: unlocked retry installs settings and preserves the build INI' $r
  $t = New-Tree
  Set-Content "$t\pirates.ini" "resolution = 720`r`nsea_fps = 90`r`n  sea_60 = 1`r`n"
  $h = (Get-FileHash "$t\pirates.ini").Hash
  $r = Invoke-Dry $t $sea @("-Tag", "rate", "-Rate", "60", "-Flip", "30000=120") @{}
  $runIni = if (Test-Path "$t\runs\rate\pirates.ini") { Get-Content "$t\runs\rate\pirates.ini" } else { @() }
  Check ($r.code -eq 0 -and ($runIni -contains "resolution = 720") -and ($runIni -contains "sea_fps = 60") -and
         ($runIni -contains "sea_60 = 0") -and ($runIni -contains "game_fps = 30") -and -not ($runIni -match "sea_fps = 90") -and
         -not ($runIni -match "sea_60 = 1") -and (Get-FileHash "$t\pirates.ini").Hash -eq $h) "sea: the run gets its own settings file at -Rate, the build's is unchanged"
  # No PIRATES_TEST_EXE: the default build, whether or not it is built here.
  $t = New-Tree
  $r = Invoke-Dry $t $sea @('-Tag', 'default') @{ PIRATES_TEST_EXE = '' }
  Check-Result ($r.code -eq 0 -and $r.out -match 'dry run default' -and
    (Test-Path -LiteralPath "$t\runs\default\pirates.ini")) 'sea: runs with the default build when PIRATES_TEST_EXE is not set' $r
  $t = New-Tree
  $r = Invoke-Dry $t $sea @("-Tag", "nobuildini") @{}
  $runIni = if (Test-Path "$t\runs\nobuildini\pirates.ini") { Get-Content "$t\runs\nobuildini\pirates.ini" } else { @() }
  Check ($r.code -eq 0 -and ($runIni -contains "sea_fps = 30") -and -not (Test-Path "$t\pirates.ini")) "sea: with no build settings file the run's has the baseline rate, and none is made beside the build"

  # Let the real drive.ps1 apply the environment, then substitute a child
  # that can only touch the expected fixture INI. Skip the in-game waits.
  $childCode = @'
$ErrorActionPreference = 'Stop'
$ini = $env:RECOMP_DISPLAY_CONFIG
if (-not $ini -or $ini -cne $env:SEA60_TEST_INI) { exit 2 }
$schedule = $env:RECOMP_PIRATES_SEA60_FLIP
if ($schedule -notmatch '^0=(\d+)$') { exit 2 }
$requested = $Matches[1]
$lines = [IO.File]::ReadAllLines($ini)
# The fixture has one entry per line after duplicate removal. Like the
# toolkit, retain only the first 64 entries when looking up settings.
$settings = @{}
foreach ($line in ($lines | Select-Object -First 64)) {
  $key, $value = $line -split '=', 2
  $settings[$key.Trim()] = $value.Trim()
}
"path=$ini"
"before=$($settings['sea_fps'])"
"game_fps=$($settings['game_fps'])"
$replacement = "$ini.probe"
$backup = "$replacement.bak"
[IO.File]::WriteAllLines($replacement, @($lines -replace '^sea_fps\s*=.*$', "sea_fps = $requested"))
try { [IO.File]::Replace($replacement, $ini, $backup); 'saved=1' }
catch [IO.IOException] { 'saved=0' }
finally { [IO.File]::Delete($replacement); [IO.File]::Delete($backup) }
'@
  $encodedChild = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($childCode))
  $probeHost = (Get-Process -Id $PID).Path
  $launchProbe = {
    param($entry, $argv)
    $ErrorActionPreference = 'Stop'
    function Start-Sleep { param($Milliseconds) }
    function Start-Process {
      param($FilePath, $WorkingDirectory, $RedirectStandardError, $RedirectStandardOutput, [switch]$PassThru, $ErrorAction)
      if ($FilePath -ne "$t\stub.exe") { throw "unexpected launch path $FilePath" }
      $lock = if ($denyReplace) { [IO.File]::Open($env:SEA60_TEST_INI, 'Open', 'Read', 'Read') }
      try {
        $launch = @{ FilePath = $probeHost; ArgumentList = "-NoProfile -EncodedCommand $encodedChild" }
        if ($ConfigProbe) { $launch = @{ FilePath = $ConfigProbe } }
        $p = Microsoft.PowerShell.Management\Start-Process @launch -WorkingDirectory $WorkingDirectory -Wait -PassThru `
          -RedirectStandardError $RedirectStandardError -RedirectStandardOutput $RedirectStandardOutput
        if ($p.ExitCode -ne 0) {
          throw "fixture child exited $($p.ExitCode): $(Get-Content -LiteralPath $RedirectStandardError -Raw)"
        }
        $p
      } finally { if ($lock) { $lock.Dispose() } }
    }
    Invoke-Entry $entry $argv
  }
  $t = New-Tree
  $buildLines = @(1..64 | ForEach-Object { "key$_ = $_" }) + @('game_fps = 45', ' game_fps = 48', 'sea_fps = 90', 'sea_60 = 1')
  Set-Content -LiteralPath "$t\pirates.ini" $buildLines
  Set-Content -LiteralPath "$t\stub.exe" 'never started: the child above takes its place'
  $buildHash = (Get-FileHash -LiteralPath "$t\pirates.ini").Hash
  $ini = "$t\runs\probe\pirates.ini"
  foreach ($denyReplace in $true, $false) {
    $r = Invoke-Dry $t $sea @('-Tag', 'probe', '-Rate', '60', '-Flip', '0=120', '-Script', 'keys', '-Keys', 'wait:0') `
      @{ SEA60_TEST_INI = '<T>\runs\probe\pirates.ini' } -LaunchStub -InProcess $launchProbe
    $stdout = "$t\runs\probe\probe.stdout"
    $report = if (Test-Path -LiteralPath $stdout) { Get-Content -LiteralPath $stdout }
    $lines = if (Test-Path -LiteralPath $ini) { Get-Content -LiteralPath $ini }
    $saved = if ($denyReplace) { 0 } else { 1 }
    $diskRate = if ($denyReplace) { 60 } else { 120 }
    Check-Result ($r.code -eq 0 -and $r.out -match 'done probe' -and ($report -ccontains "path=$ini") -and
      ($report -contains 'before=60') -and ($report -contains 'game_fps=48') -and
      ($report -contains "saved=$saved") -and (-not $ConfigProbe -or $report -contains 'after=120') -and
      (@($lines -match '^\s*sea_fps\s*=') -join '' -eq "sea_fps = $diskRate") -and
      @($lines -match '^\s*game_fps\s*=').Count -eq 1 -and ($lines -contains 'key64 = 64') -and
      (Get-FileHash -LiteralPath "$t\pirates.ini").Hash -eq $buildHash) "sea: child gets the run INI and effective rates (replacement denied: $denyReplace)" $r
  }
  # The game harness cannot be built by this suite. Guard its diagnostic
  # separately from the child test of the settings writer's behavior.
  $harness = Get-Content -LiteralPath (Join-Path $repo 'src\sea60_test.c') -Raw
  Check ($harness -match '(?s)if \(!recomp_config_set\("sea_fps", v\)\).*?path = recomp_config_path\(\);.*?could not be saved to %s\. See the rate column in frames\.txt.*?v, path \? path :' -and
    $harness -match 'active, tick, dt, acc3, dt_us, rate\);') 'sea: failed-flip diagnostic gives the settings path and points to the frame rate'

  foreach ($entry in @(@($sea, 'RECOMP_PIRATES_SEA60_TEST'), @($btl, 'RECOMP_PIRATES_BTL_TEST'),
                       @($drv, 'RECOMP_AUDIO_CAPTURE'), @($run, 'RECOMP_PIRATES_LAND_LOG'))) {
    $driver, $setting = $entry
    $argv = @('-Tag', 'good', "$setting=<T>\fixture")
    if ($driver -eq $drv) { $argv = @('start') + $argv }
    Refused "$driver output override" $driver $argv 'invalid test override' "$setting=<T>\fixture"
  }
  Refused 'drive inherited battle output' $drv @('start', '-Tag', 'good') 'is left in this shell' 'RECOMP_PIRATES_BTL_TEST=<T>\fixture' @{
    RECOMP_PIRATES_BTL_TEST = '<T>\fixture'
  }
  Refused 'run inherited camera log' $run @('-Tag', 'good') 'is left in this shell' 'RECOMP_PIRATES_CAM_LOG=<T>\fixture\camera.log' @{
    RECOMP_PIRATES_CAM_LOG = '<T>\fixture\camera.log'
  }
  foreach ($driver in $drv, $run) {
    $argv = @('-Tag', 'good')
    if ($driver -eq $drv) { $argv = @('start') + $argv }
    Refused "$driver inherited test probe" $driver $argv 'is left in this shell' 'RECOMP_PIRATES_TEST_PROBE=<T>\baseline' @{
      RECOMP_PIRATES_TEST_PROBE = '<T>\baseline'
    } -Prepare { param($t) New-Item -ItemType Directory "$t\baseline" | Out-Null; Set-Content "$t\baseline\pos.txt" 'baseline' }
    Refused "$driver test probe in the test game" $driver ($argv + 'RECOMP_PIRATES_TEST_PROBE=<T>\testgame\UDATA') 'it would write into' '<T>\testgame'
    foreach ($path in 'land.txt', '\testgame\land.txt', 'C:land.txt', '0') {
      Refused "$driver log path $path" $driver ($argv + "RECOMP_PIRATES_LAND_LOG=$path") 'give a full path' $path
    }
    Refused "$driver inherited log path 0" $driver $argv 'is left in this shell' 'RECOMP_PIRATES_LAND_LOG=0' @{ RECOMP_PIRATES_LAND_LOG = '0' }
    # A probe or log folder of the run's own is given on the command line.
    $t = New-Tree
    $expected = Get-Tree $t
    foreach ($x in 'UDATA', 'TDATA', 'CACHE') { Drop-Tree $expected "\testgame\$x" }
    $expected['\out\runs'] = 'directory'; $expected['\out\saves'] = 'directory'
    $r = Invoke-Dry $t $driver ($argv + 'RECOMP_PIRATES_TEST_PROBE=<T>\probe') @{ RECOMP_PIRATES_TEST_PROBE = '<T>\baseline' }
    Check-Result ($r.code -eq 0 -and $r.out -match 'dry run good' -and
      (Same-Tree $expected (Get-Tree $t))) "$driver accepts a probe folder given for the run" $r
  }

  $t = New-Tree
  New-Item -ItemType Directory "$t\runs\good" | Out-Null
  Set-Content "$t\runs\good\old.log" 'old log'
  Set-Content "$t\notes.txt" 'keep my notes'
  $before = Get-Tree $t
  $r = Invoke-Dry $t $sea @('-Tag', 'good', '-Save', '<T>\notes.txt\export')
  Check-Result ((Expected-Error $r 'expected a directory' "$t\notes.txt") -and
    (Same-Tree $before (Get-Tree $t))) 'sea: export beneath a file preserves old log, game data and fixture' $r
  $expected = $before.Clone()
  Drop-Tree $expected '\runs\good\old.log'
  foreach ($x in 'UDATA', 'TDATA', 'CACHE') { Drop-Tree $expected "\testgame\$x" }
  Add-FixtureTree $expected '\testgame\UDATA'
  Add-RunIni $expected 'good'
  Add-FixtureTree $expected '\exported'
  $r = Invoke-Dry $t $sea @('-Tag', 'good', '-Save', '<T>\exported')
  Check-Result ($r.code -eq 0 -and $r.out -match 'dry run good' -and
    (Same-Tree $expected (Get-Tree $t))) 'sea: same-tree retry exports to a valid folder' $r

  # An old PID-based export stage could already be a fixture or unrelated data.
  $t = New-Tree
  $legacy = "$t\exported.partial-$PID"
  New-Item -ItemType Directory "$legacy\career" | Out-Null; Set-Content "$legacy\career\keep.dat" "old staging data"
  New-Item -ItemType Directory "$t\testgame\UDATA.new" | Out-Null; Set-Content "$t\testgame\UDATA.new\keep.dat" "old fixture stage"
  $expected = Get-Tree $t
  $expected['\runs\good'] = 'directory'
  Add-RunIni $expected 'good'
  foreach ($x in "UDATA", "TDATA", "CACHE") { Drop-Tree $expected "\testgame\$x" }
  foreach ($dest in '\exported', '\testgame\UDATA') {
    $expected[$dest] = 'directory'
    $expected["$dest\keep.dat"] = $expected["\exported.partial-$PID\career\keep.dat"]
  }
  $r = Invoke-Dry $t $sea @("-Tag", "good", "-Save", "$t\exported") @{ SEA60_FIXTURE = "$legacy\career" }
  Check-Result ($r.code -eq 0 -and $r.out -match "dry run good" -and (Same-Tree $expected (Get-Tree $t))) "sea: new export preserves the legacy PID path and earlier fixture stage" $r

  foreach ($driver in $drv, $run) {
    $name = Split-Path $driver -Leaf
    $argsForRun = @("-Tag", "good")
    if ($driver -eq $drv) { $argsForRun = @("start") + $argsForRun }
    Refused "$name unmarked game" $driver $argsForRun 'is not marked as a test copy' '<T>\testgame' -Unmarked
    Refused "$name invalid tag" $driver ($argsForRun[0..($argsForRun.Count - 2)] + @('..\x')) 'must be one plain folder name' "'..\x'"
    Refused "$name console identity in TDATA" $driver ($argsForRun + @('-SaveDir', '<T>\testgame\TDATA\identity')) 'refusing to delete' '<T>\testgame\TDATA\identity' -Prepare {
      param($t) New-Item -ItemType Directory "$t\testgame\TDATA\identity" | Out-Null
      Set-Content "$t\testgame\TDATA\identity\identity.dat" "keep identity"
    }
    $t = New-Tree
    $expected = Get-Tree $t
    $expected['\out\runs'] = 'directory'; $expected['\out\saves'] = 'directory'
    $lockedFile = $expected['\testgame\CACHE\old-CACHE.txt']
    foreach ($x in "UDATA", "TDATA", "CACHE") { Drop-Tree $expected "\testgame\$x" }
    $lock = [IO.File]::Open("$t\testgame\CACHE\old-CACHE.txt", 'Open', 'Read', 'Read')
    try { $r = Invoke-Dry $t $driver $argsForRun } finally { $lock.Dispose() }
    $afterFailure = Get-Tree $t
    $expectedFailure = $expected.Clone()
    $expectedFailure['\testgame\CACHE'] = 'directory'
    $expectedFailure['\testgame\CACHE\old-CACHE.txt'] = $lockedFile
    Check-Result ((Expected-Error $r 'could not clear' "$t\testgame\CACHE") -and
      (Same-Tree $expectedFailure $afterFailure)) "$name reports locked CACHE and leaves the expected tree" $r
    $r = Invoke-Dry $t $driver $argsForRun
    Check-Result ($r.code -eq 0 -and $r.out -match "dry run good" -and (Same-Tree $expected (Get-Tree $t))) "$name marked retry clears UDATA, TDATA and CACHE only" $r
  }
  $t = New-Tree -Unmarked
  $expected = Get-Tree $t
  $expected['\out\runs'] = 'directory'; $expected['\out\saves'] = 'directory'
  $r = Invoke-Dry $t $drv @("start", "-Tag", "good", "-KeepData")
  Check-Result ($r.code -eq 0 -and $r.out -match "dry run good" -and (Same-Tree $expected (Get-Tree $t))) "drive: -KeepData preserves all three data folders without a marker" $r

  foreach ($cmd in 'press', 'shot', 'screen', 'capture', 'stop') {
    $t = New-Tree
    Set-Content "$t\fixture\live.txt" 'keep input'; Set-Content "$t\fixture\shot.req" 'keep request'
    Set-Content "$t\out\drive_state.txt" @('pid=2147483647', 'started=1', 'tag=good', 't0=1',
      "live=$t\fixture\live.txt", "req=$t\fixture\shot.req")
    $before = Get-Tree $t
    $argv = @($cmd)
    if ($cmd -eq 'press') { $argv += 'a' }
    $r = Invoke-Dry $t $drv $argv
    Check-Result ($r.code -eq 0 -and $r.out -match 'no live session|not running' -and
      (Same-Tree $before (Get-Tree $t))) "drive: stale $cmd preserves protected files and state" $r
  }
  foreach ($cmd in 'shot', 'screen', 'capture') {
    Refused "drive: $cmd with a path as a screenshot name" $drv @($cmd, 'name\..\..\..\fixture\keep') 'must be one plain file name' 'name\..\..\..\fixture\keep' -Prepare {
      param($t) Set-Content "$t\out\drive_state.txt" 'tag=good'
    }
  }
  Refused 'drive: unsafe tag in its state' $drv @('press', 'a') 'must be one plain folder name' '<T>\out\drive_state.txt' -Prepare {
    param($t) Set-Content "$t\out\drive_state.txt" 'tag=..\fixture'
  }
  Refused 'drive: hard-linked input file' $drv @('start', '-Tag', 'good') 'expected a plain output file' '<T>\out\live_good.txt' -Prepare {
    param($t)
    New-Item -ItemType HardLink -Path "$t\out\live_good.txt" -Target "$t\fixture\5454008F\save.dat" | Out-Null
  }

  foreach ($driver in $drv, $run) {
    $lockedTree = New-Tree
    New-Item -ItemType Directory "$lockedTree\out\runs", "$lockedTree\out\saves" | Out-Null
    Copy-Item -LiteralPath (Join-Path ([Environment]::SystemDirectory) 'where.exe') -Destination "$lockedTree\stub.exe"
    $req = "$lockedTree\out\shot_good.req"
    Set-Content -LiteralPath $req "$lockedTree\fixture\keep.bmp"
    $before = Get-Tree $lockedTree
    $argv = @('-Tag', 'good')
    if ($driver -eq $drv) { $argv = @('start') + $argv }
    $lock = [IO.File]::Open($req, 'Open', 'Read', 'Read')
    try {
      $r = Invoke-Dry $lockedTree $driver $argv -LaunchStub -InProcess {
        param($entry, $argv)
        function Start-Process { throw 'unexpected launch with a stale request' }
        Invoke-Entry $entry $argv
      }
    } finally { $lock.Dispose() }
    Check-Result ($r.code -ne 0 -and $r.out.Contains($req) -and
      (Same-Tree $before (Get-Tree $lockedTree))) "$driver refuses launch with a locked stale request before game cleanup" $r
  }

  # Use our own process identity only to exercise the live-session path. The
  # request hook stops before publication, so no process handles the request.
  $current = Get-Process -Id $PID
  Set-Content "$t\out\drive_state.txt" @("pid=$PID", "started=$($current.StartTime.ToUniversalTime().Ticks)",
    "exe=$($current.Path)", 'tag=good', "t0=$([DateTime]::Now.Ticks)",
    "live=$t\fixture\live.txt", "req=$t\fixture\shot.req")
  $expected = Get-Tree $t
  $expected['\out\live_good.txt'] = 'file:' + [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("a`n"))
  $r = Invoke-Dry $t $drv @('press', 'a')
  Check-Result ($r.code -eq 0 -and $r.out -match 'pressed: a' -and
    (Same-Tree $expected (Get-Tree $t))) 'drive: live press derives input from the output root and tag' $r
  foreach ($cmd in 'shot', 'screen', 'capture') {
    $r = Invoke-Dry $t $drv @($cmd, 'picture') -InProcess {
      param($entry, $argv)
      function Move-Item {
        param([string]$LiteralPath, [string]$Destination, [switch]$Force, $ErrorAction)
        if ($LiteralPath -ceq "$t\out\shot_good.req.tmp" -and $Destination -ceq "$t\out\shot_good.req" -and
            [IO.File]::ReadAllText($LiteralPath).EndsWith("$t\out\runs\good_picture.bmp`n")) {
          throw "checked request at $Destination"
        }
        throw "unexpected request at $Destination"
      }
      Invoke-Entry $entry $argv
    }
    $after = Get-Tree $t
    $after.Remove('\out\shot_good.req.tmp')
    Check-Result ((Expected-Error $r 'checked request' "$t\out\shot_good.req") -and
      (Same-Tree $expected $after)) "drive: live $cmd derives request and picture paths" $r
    Remove-Item -LiteralPath "$t\out\shot_good.req.tmp" -ErrorAction SilentlyContinue
  }

  # Run through the real process boundary with a private copy of where.exe.
  # Skip the scripted gameplay delays, and reap the stub before returning so
  # the outer scripts deterministically see that the session has ended.
  foreach ($driver in $sea, $btl, $drv, $run) {
    $t = New-Tree
    New-Item -ItemType Directory "$t\runs\good", "$t\out\runs" | Out-Null
    foreach ($file in 'runs\good\old.log', 'out\runs\good.log', 'out\runs\good.stdout',
                      'out\shot_good.req', 'out\live_good.txt') {
      Set-Content "$t\$file" "old $file"
    }
    Set-Content "$t\out\drive_state.txt" @('tag=old', 'pid=2147483647', 'started=1')
    Copy-Item -LiteralPath (Join-Path ([Environment]::SystemDirectory) 'where.exe') -Destination "$t\stub.exe"
    $expected = Get-Tree $t
    foreach ($x in 'UDATA', 'TDATA', 'CACHE') { Drop-Tree $expected "\testgame\$x" }
    $expected.Remove('\out\shot_good.req')
    $expected['\out\saves'] = 'directory'
    if ($driver -in $sea, $btl) { $expected.Remove('\runs\good\old.log') }
    $argv = @('-Tag', 'good')
    $vars = @{}
    if ($driver -eq $sea) {
      $argv += @('-Script', 'smoke', '-Sound', '-Save', '<T>\exported')
      $vars.RECOMP_PIRATES_SEA60_TEST = '<T>\fixture'
      Add-FixtureTree $expected '\testgame\UDATA'
      Add-FixtureTree $expected '\exported'
      $expected['\runs\good\audio'] = 'directory'
      Add-RunIni $expected 'good'
    }
    if ($driver -eq $btl) { $argv += @('-Secs', '0'); $vars.RECOMP_PIRATES_BTL_TEST = '<T>\fixture' }
    if ($driver -eq $drv) { $argv = @('start') + $argv }
    if ($driver -eq $run) { $argv += @('-Seconds', '1'); $vars.RECOMP_INPUT_LIVE = '<T>\fixture\keep.txt' }
    if ($driver -in $drv, $run) { $argv += 'RECOMP_PIRATES_TEST_PROBE=' }   # given empty, it stays off
    $launch = @{ count = 0; settings = $false }
    $r = Invoke-Dry $t $driver $argv $vars -LaunchStub -InProcess {
      param($entry, $argv)
      function Start-Sleep {}
      function Start-Process {
        param($FilePath, $WorkingDirectory, $RedirectStandardError, $RedirectStandardOutput, [switch]$PassThru, $ErrorAction)
        if ($FilePath -ine "$t\stub.exe") { throw "unexpected executable: $FilePath" }
        $launch.count++
        $seaLog = if ($driver -eq $sea) { "$t\runs\good" }
        $audio = if ($driver -eq $sea) { "$t\runs\good\audio" }
        $battleLog = if ($driver -eq $btl) { "$t\runs\good" }
        $inputFile = if ($driver -ne $run) { "$t\out\live_good.txt" }
        $launch.settings = $env:RECOMP_PIRATES_SEA60_TEST -eq $seaLog -and
          $env:RECOMP_PIRATES_BTL_TEST -eq $battleLog -and $env:RECOMP_AUDIO_CAPTURE -eq $audio -and
          $env:RECOMP_INPUT_LIVE -eq $inputFile -and $env:RECOMP_SHOT_REQUEST -eq "$t\out\shot_good.req" -and
          $env:RECOMP_PIRATES_TEST_PROBE -eq '0' -and
          $env:RECOMP_GAME_DIR -eq "$t\testgame" -and $env:RECOMP_SAVE_DIR -eq "$t\out\saves"
        $p = Microsoft.PowerShell.Management\Start-Process -WindowStyle Hidden @PSBoundParameters
        if (-not $p.WaitForExit(5000)) { $p.Kill(); throw "stub did not exit: $FilePath" }
        $p
      }
      Invoke-Entry $entry $argv
      $launch.leftConfig = $env:RECOMP_DISPLAY_CONFIG
    }
    $after = Get-Tree $t
    $replaced = @('\out\runs\good.log', '\out\runs\good.stdout')
    if ($driver -ne $run) { $replaced += @('\out\live_good.txt', '\out\drive_state.txt') }
    $allReplaced = $true
    foreach ($f in $replaced) {
      $allReplaced = $allReplaced -and $after[$f] -like 'file:*' -and $after[$f] -ne $expected[$f]
      $expected[$f] = $after[$f]
    }
    if ($driver -eq $sea) {
      $allReplaced = $allReplaced -and $after['\runs\good\marks.txt'] -like 'file:*'
      $expected['\runs\good\marks.txt'] = $after['\runs\good\marks.txt']
      foreach ($name in 'good.log', 'good.stdout') { $expected["\runs\good\$name"] = $after["\out\runs\$name"] }
    }
    Check-Result ($r.code -eq 0 -and $r.out -match '^(done good|started pid |exited code=)' -and
      $launch.count -eq 1 -and $launch.settings -and -not $launch.leftConfig -and $allReplaced -and
      (Same-Tree $expected $after)) "$driver launch stub uses checked paths and changes only its expected files" $r
  }

  # A locked TDATA file stops installation. The completed stage survives the retry.
  $t = New-Tree
  $expected = Get-Tree $t
  $expected['\runs\good'] = 'directory'
  $lock = [IO.File]::Open("$t\testgame\TDATA\old-TDATA.txt", 'Open', 'Read', 'Read')
  try { $r = Invoke-Dry $t $sea @("-Tag", "good") } finally { $lock.Dispose() }
  $stages = @(Get-ChildItem -LiteralPath "$t\testgame" -Filter 'UDATA.partial-*' -Directory)
  if ($stages.Count -eq 1) { Add-FixtureTree $expected "\testgame\$($stages[0].Name)" }
  Check-Result ((Expected-Error $r 'could not clear' "$t\testgame\TDATA") -and $stages.Count -eq 1 -and
    $r.out.Contains($stages[0].FullName) -and (Same-Tree $expected (Get-Tree $t))) "sea: locked TDATA leaves the old UDATA and a complete fixture stage" $r
  foreach ($x in "UDATA", "TDATA", "CACHE") { Drop-Tree $expected "\testgame\$x" }
  Add-FixtureTree $expected '\testgame\UDATA'
  Add-RunIni $expected 'good'
  $r = Invoke-Dry $t $sea @("-Tag", "good")
  Check-Result ($r.code -eq 0 -and $r.out -match "dry run good" -and (Same-Tree $expected (Get-Tree $t))) "sea: retry installs a fresh copy and preserves the completed stage" $r

  # Inject a file as export copying begins, after the sea entry point's preflight.
  $t = New-Tree
  $expected = Get-Tree $t
  $expected['\runs\good'] = 'directory'
  Add-RunIni $expected 'good'
  foreach ($x in "UDATA", "TDATA", "CACHE") { Drop-Tree $expected "\testgame\$x" }
  Add-FixtureTree $expected '\testgame\UDATA'
  $r = Invoke-Dry $t $sea @("-Tag", "good", "-Save", "$t\exported") -InProcess {
    param($entry, $argv)
    function Copy-Item {
      param([string]$LiteralPath, [string]$Destination, [switch]$Recurse, [switch]$Force, $ErrorAction)
      if ($Destination -like "$t\exported.partial-*") { [IO.File]::WriteAllText("$t\exported", "preserve this file") }
      Microsoft.PowerShell.Management\Copy-Item @PSBoundParameters
    }
    Invoke-Entry $entry $argv
  }
  $expected['\exported'] = 'file:' + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('preserve this file'))
  $stages = @(Get-ChildItem -LiteralPath $t -Filter 'exported.partial-*' -Directory)
  if ($stages.Count -eq 1) { Add-FixtureTree $expected "\$($stages[0].Name)" }
  Check-Result ((Expected-Error $r 'could not publish' "$t\exported") -and $stages.Count -eq 1 -and
    $r.out.Contains($stages[0].FullName) -and (Same-Tree $expected (Get-Tree $t))) "sea: failed publication preserves the arriving file and the complete export stage" $r
  if ([IO.File]::Exists("$t\exported")) { [IO.File]::Delete("$t\exported") }
  if (-not (Test-Path -LiteralPath "$t\exported")) { New-Item -ItemType Directory "$t\exported" | Out-Null }
  Add-FixtureTree $expected '\exported'
  $r = Invoke-Dry $t $sea @("-Tag", "good", "-Save", "$t\exported")
  Check-Result ($r.code -eq 0 -and $r.out -match "dry run good" -and (Same-Tree $expected (Get-Tree $t))) "sea: retry publishes into an existing empty folder and keeps the earlier export stage" $r
}

} finally {
  # Windows PowerShell 5.1 recursive removal must never follow a test junction.
  foreach ($alias in $junctions) {
    if ((Get-TestReparse $alias) -eq $alias) { [IO.Directory]::Delete($alias, $false) }
  }
  Remove-TestTree $base
}
"$($script:passes) passed, $($script:fails) failed"
if ($script:fails) { exit 1 }
