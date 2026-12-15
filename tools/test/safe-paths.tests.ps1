# Tests for tools/test/safe-paths.ps1 and the scripts that use it. No game,
# no build: each case makes a throwaway tree of sentinel files, runs a script
# with PIRATES_TEST_DRY_RUN=1 (it stops before starting the game), and checks
# that a refused run deleted nothing and a good run cleared only what it
# should. The sea launch case substitutes a fixture child. With -ConfigProbe
# it uses the standalone runtime reader/writer (see sea-config-probe.c).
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
    if ((Split-Path $entry -Leaf) -eq 'drive.ps1') { & $entry @argv; return }
    # Array splatting supplies positional arguments to PowerShell scripts.
    $named = @{}
    for ($i = 0; $i -lt $argv.Count; $i++) {
      if ($argv[$i].StartsWith('-')) {
        $key = $argv[$i].Substring(1)
        $named[$key] = $argv[++$i]
      }
      else { $named['Env'] = @($named['Env'] | Where-Object { $_ }) + $argv[$i] }
    }
    & $entry @named
  }
  # Call the entry point in a child scope, so errors keep their full paths and
  # the export tests can model a persistent session and hook the copy cmdlet.
  function Invoke-Dry($t, $script, [string[]]$scriptArgs, $vars = @{}, [scriptblock]$InProcess) {
    $old = @{}
    $set = @{ PIRATES_TEST_DRY_RUN = "1"; PIRATES_TEST_GAME = "$t\testgame"; PIRATES_TEST_OUT = "$t\out";
              PIRATES_TEST_EXE = "$t\no-such.exe"; SEA60_RUNS = "$t\runs"; BATTLE60_RUNS = "$t\runs"; SEA60_FIXTURE = "$t\fixture";
              TEMP = $t; TMP = $t }
    foreach ($k in $vars.Keys) { $set[$k] = $vars[$k].Replace("<T>", $t) }
    $scriptArgs = @($scriptArgs | ForEach-Object { $_.Replace("<T>", $t) })
    foreach ($k in $set.Keys) { $old[$k] = [Environment]::GetEnvironmentVariable($k); [Environment]::SetEnvironmentVariable($k, $set[$k]) }
    foreach ($v in (Get-ChildItem Env: | Where-Object { $_.Name -like 'RECOMP_*' })) { $old[$v.Name] = $v.Value }
    $ErrorActionPreference = 'Continue'
    try {
      $entry = Join-Path $repo $script
      $o = if ($InProcess) { & $InProcess $entry $scriptArgs 2>&1 } else { Invoke-Entry $entry $scriptArgs 2>&1 }
      @{ code = 0; out = ($o | Out-String -Width 4096) }
    } catch {
      @{ code = 1; out = $_.ToString() }
    } finally {
      foreach ($v in (Get-ChildItem Env: | Where-Object { $_.Name -like 'RECOMP_*' })) { [Environment]::SetEnvironmentVariable($v.Name, $null) }
      foreach ($k in $old.Keys) { [Environment]::SetEnvironmentVariable($k, $old[$k]) }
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
      param($FilePath, $WorkingDirectory, $RedirectStandardError, $RedirectStandardOutput, [switch]$PassThru)
      if ($FilePath -ne "$t\no-such.exe") { throw "unexpected launch path $FilePath" }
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
  $buildHash = (Get-FileHash -LiteralPath "$t\pirates.ini").Hash
  $ini = "$t\runs\probe\pirates.ini"
  foreach ($denyReplace in $true, $false) {
    $r = Invoke-Dry $t $sea @('-Tag', 'probe', '-Rate', '60', '-Flip', '0=120', '-Script', 'keys', '-Keys', 'wait:0') `
      @{ PIRATES_TEST_DRY_RUN = ''; SEA60_TEST_INI = '<T>\runs\probe\pirates.ini' } -InProcess $launchProbe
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
