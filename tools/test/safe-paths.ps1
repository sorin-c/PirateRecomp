# Path checks shared by the test scripts (sea.ps1, battle.ps1, drive.ps1,
# run.ps1), dot-sourced by each before its first delete. Every check throws:
# a script that gets past them has deleted nothing it was not meant to.
#
#   Get-TestFullPath p          p as a full path, no trailing separator
#   Assert-TestTag t            t is one plain, unambiguous Windows folder name
#   Test-TestPathOverlap a b    a and b are the same folder, or one holds the other
#   Assert-TestNoOverlap -Delete @(..) -Keep @(..)   no folder deleted is, holds or is in a kept one
#   Assert-TestInside child root   child is strictly inside root
#   Get-TestReparse p           the first junction or link from p up to its root, or $null
#   Assert-TestGame g           g is a test copy of the game: it holds the marker file
#
# The marker (.pirates-test-game) is made by hand, once, in the test copy of
# the game folder (tools/test/README.md). No script makes it: a path a
# variable names by mistake (the player's own game folder) never has one.
#
# Paths compare without regard to case, on whole folder names: UDATA and
# UDATA-backup do not overlap, UDATA and UDATA\sub do.

$TestGameMarker = ".pirates-test-game"

function Get-TestFullPath([string]$Path) {
  if (-not $Path) { throw "an empty path" }
  if ($Path -match '^[\\/]{2}[?.][\\/]') { throw "unsupported Windows path namespace: $Path" }
  if ($Path -match '[\[\]*?]') { throw "wildcard characters are not allowed in a test path: $Path" }
  $provider = $null; $drive = $null
  $p = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path, [ref]$provider, [ref]$drive)
  if ($provider.Name -ne 'FileSystem') { throw "not a filesystem path: $Path" }
  $p = [IO.Path]::GetFullPath($p)
  $root = [IO.Path]::GetPathRoot($p)
  while ($p.Length -gt $root.Length -and ($p.EndsWith('\') -or $p.EndsWith('/'))) { $p = $p.Substring(0, $p.Length - 1) }
  if ($PSVersionTable.PSEdition -eq 'Desktop' -or $IsWindows) {
    if ($p.Substring($root.Length) -match '[:]|[ .](?:[\\/]|$)') { throw "ambiguous Windows test path: $Path" }
    # GetFullPath can leave 8.3 aliases in an existing parent of a new path.
    $existing = $p
    while ($existing -ne $root -and -not (Get-Item -LiteralPath $existing -Force -ErrorAction SilentlyContinue)) {
      $existing = [IO.Path]::GetDirectoryName($existing)
    }
    if ($existing -ne $root) {
      if (-not ('PiratesTestPaths' -as [type])) {
        Add-Type -Name PiratesTestPaths -Namespace '' -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("kernel32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
public static extern uint GetLongPathName(string path, System.Text.StringBuilder result, uint size);
'@ -ErrorAction Stop
      }
      $long = [Text.StringBuilder]::new(32768)
      $length = [PiratesTestPaths]::GetLongPathName($existing, $long, $long.Capacity)
      if (-not $length -or $length -ge $long.Capacity) { throw "could not resolve Windows test path: $Path" }
      $p = $long.ToString() + $p.Substring($existing.Length)
      if ($p -match '[\[\]*?]') { throw "wildcard characters are not allowed in a test path: $Path resolves to $p" }
    }
  }
  $p
}

function Assert-TestTag([string]$Tag, [string]$Label = '-Tag', [string]$Kind = 'folder') {
  if (-not $Tag -or $Tag.EndsWith('.') -or $Tag -match '^(CON|PRN|AUX|NUL|COM[0-9]|LPT[0-9])(\.|\z)' -or $Tag -notmatch '^[A-Za-z0-9_.-]+\z') {
    throw "$Label '$Tag' must be one plain $Kind name without a trailing dot or reserved device name"
  }
}

function Test-TestUnder([string]$Child, [string]$Parent) {
  foreach ($sep in '\', '/') {
    $prefix = if ($Parent.EndsWith($sep)) { $Parent } else { "$Parent$sep" }
    if ($Child.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) { return $true }
  }
  $false
}

function Test-TestPathOverlap([string]$A, [string]$B) {
  $a = Get-TestFullPath $A; $b = Get-TestFullPath $B
  ($a -ieq $b) -or (Test-TestUnder $a $b) -or (Test-TestUnder $b $a)
}

function Assert-TestNoOverlap([string[]]$Delete, [string[]]$Keep, [string]$Action = 'delete') {
  foreach ($d in $Delete) {
    if (-not $d) { continue }
    foreach ($k in $Keep) {
      if (-not $k) { continue }
      if (Test-TestPathOverlap $d $k) {
        throw "refusing to $Action $(Get-TestFullPath $d): it is, holds or is inside $(Get-TestFullPath $k), which must be kept"
      }
    }
  }
}

function Assert-TestInside([string]$Child, [string]$Root) {
  $c = Get-TestFullPath $Child; $r = Get-TestFullPath $Root
  if (-not (Test-TestUnder $c $r)) { throw "$c is not inside $r" }
}

function Get-TestReparse([string]$Path) {
  for ($q = Get-TestFullPath $Path; $q; $q = Split-Path -Parent $q) {
    $i = Get-Item -LiteralPath $q -Force -ErrorAction SilentlyContinue
    if ($i -and ($i.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return $q }
  }
  $null
}

function Assert-TestGame([string]$Game) {
  $g = Get-TestFullPath $Game
  if (-not (Test-Path -LiteralPath (Join-Path $g $TestGameMarker) -PathType Leaf)) {
    throw "$g is not marked as a test copy of the game ($TestGameMarker missing), so its UDATA, TDATA and CACHE are not cleared. If it is one, create the marker by hand (tools/test/README.md)."
  }
  $r = Get-TestReparse $g
  if ($r) { throw "$r is a junction or symlink: give the test game as a real folder" }
}

# Inspect children before descending so a junction never leads outside the tree.
function Assert-TestTree([string]$Path) {
  foreach ($item in (Get-ChildItem -LiteralPath $Path -Force -ErrorAction Stop)) {
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "$($item.FullName) is a junction or symlink" }
    if ($item.PSIsContainer) { Assert-TestTree $item.FullName }
  }
}

function Assert-TestRealPath([string]$Path) {
  $alias = Get-TestReparse $Path
  if ($alias) { throw "$alias is a junction or symlink" }
}

function Assert-TestDirectoryPath([string]$Path) {
  for ($q = Get-TestFullPath $Path; $q; $q = Split-Path -Parent $q) {
    $item = Get-Item -LiteralPath $q -Force -ErrorAction SilentlyContinue
    if ($item -and -not $item.PSIsContainer) { throw "expected a directory at $q (for $Path)" }
  }
}

# In-place writes to an existing hard link would also change its other names.
function Assert-TestOutputFile([string]$Path) {
  Assert-TestRealPath $Path
  $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
  if ($item -and ($item.PSIsContainer -or $item.LinkType -eq 'HardLink')) {
    throw "expected a plain output file at $Path"
  }
}

function Remove-TestOutputFile([string]$Path) {
  Assert-TestOutputFile $Path
  if (Test-Path -LiteralPath $Path) { Remove-Item -LiteralPath $Path -Force -ErrorAction Stop }
}

function Assert-TestPicture([string]$Path) {
  $bmp = [IO.Path]::ChangeExtension($Path, '.bmp')
  foreach ($file in $Path, $bmp, "$bmp.part") { Assert-TestOutputFile $file }
  $parent = Split-Path -Parent $Path
  if (Test-Path -LiteralPath $parent -PathType Container) {
    $stem = [regex]::Escape([IO.Path]::GetFileNameWithoutExtension($Path))
    Get-ChildItem -LiteralPath $parent -Force | Where-Object { $_.Name -match "^${stem}_\d+\.png\z" } |
      ForEach-Object { Assert-TestOutputFile $_.FullName }
  }
}

function Get-TestOutput([string]$Root) {
  if ($env:PIRATES_TEST_OUT) { Get-TestFullPath $env:PIRATES_TEST_OUT }
  else { Get-TestFullPath (Join-Path $Root "..\testrun") }
}

function Get-TestExecutable([string]$Root) {
  $exe = Get-TestFullPath $(if ($env:PIRATES_TEST_EXE) { $env:PIRATES_TEST_EXE } else { Join-Path $Root "build\Release\pirates_recomp.exe" })
  if (-not $env:PIRATES_TEST_DRY_RUN -and -not (Test-Path -LiteralPath $exe -PathType Leaf)) {
    throw "test executable is not a file: $exe"
  }
  $exe
}

# The outer drivers use this same preflight before clearing their log folders.
# The console identity defaults to out\saves, separate from all output files.
function Assert-TestLayout($Game, $Out, $Saves, $Tag, $Log, $Export) {
  $data = "UDATA", "TDATA", "CACHE" | ForEach-Object { Join-Path $Game $_ }
  $runs = Join-Path $Out "runs"
  $files = @((Join-Path $Out "drive_state.txt"), (Join-Path $Out "live_$Tag.txt"),
             (Join-Path $Out "shot_$Tag.req"), (Join-Path $Out "shot_$Tag.req.tmp"),
             (Join-Path $runs "$Tag.log"), (Join-Path $runs "$Tag.stdout"))
  $writes = @($runs) + $files
  $fixture = $env:SEA60_FIXTURE
  foreach ($path in (@($Game, $Saves, $Log, $Export, $fixture) + $data + $writes)) {
    if ($path) { Assert-TestRealPath $path }
  }
  Assert-TestNoOverlap -Delete @($Log) -Keep @($Game, $Out, $Saves, $fixture, $Export)
  Assert-TestNoOverlap -Delete @($Out) -Keep @($Game, $fixture, $Export) -Action 'write to'
  Assert-TestNoOverlap -Delete $data -Keep @($Saves, $fixture, $Export)
  Assert-TestNoOverlap -Delete @($Saves) -Keep @($Game, $fixture, $Export) -Action 'write to'
  Assert-TestNoOverlap -Delete $writes -Keep @($Saves) -Action 'write to'
  foreach ($path in @($Log, $runs, $Saves, $Export)) { if ($path) { Assert-TestDirectoryPath $path } }
  foreach ($path in $files) { Assert-TestOutputFile $path }
  foreach ($path in (@($Log, $runs, $Saves) + $data)) {
    if ($path -and (Test-Path -LiteralPath $path -PathType Container)) { Assert-TestTree $path }
  }
}

# Where the game writes a test's output. sea.ps1 and battle.ps1 own the first
# two; the others may be given for a run, outside the test game and the fixture.
$TestOwnedPaths = @('RECOMP_PIRATES_SEA60_TEST', 'RECOMP_PIRATES_BTL_TEST', 'RECOMP_USER_DIR',
                    'RECOMP_HDD_DIR', 'RECOMP_INPUT_CONFIG')
$TestLogPaths = @('RECOMP_PIRATES_TAV_TEST', 'RECOMP_PIRATES_CAM_LOG', 'RECOMP_PIRATES_LAND_LOG',
                  'RECOMP_PIRATES_SNEAK_LOG', 'RECOMP_PIRATES_DUEL_DUMP', 'RECOMP_PIRATES_TEST_PROBE',
                  'RECOMP_AUDIO_CAPTURE')

# 0 turns the probe off. For the others it would be a file named 0.
function Test-ProbeOff($name, $value) { $name -eq 'RECOMP_PIRATES_TEST_PROBE' -and $value -eq '0' }

function Assert-TestOverrides([string[]]$Assignments) {
  foreach ($assignment in $Assignments) {
    if (-not $assignment) { continue }
    $name, $value = $assignment -split '=', 2
    if ($name -notmatch '^[A-Za-z_][A-Za-z_0-9]*\z' -or $name -like 'PIRATES_TEST_*' -or
        $name -in $TestOwnedPaths -or
        $name -in 'RECOMP_GAME_DIR', 'RECOMP_SAVE_DIR', 'RECOMP_SHOT_REQUEST', 'RECOMP_INPUT_LIVE') {
      throw "invalid test override '$assignment'; use the test script options for managed paths"
    }
    if ($name -in $TestLogPaths -and $value -and -not (Test-ProbeOff $name $value)) {
      # The game resolves a relative path from its own folder, not this one.
      # One without its drive (\x) would be on this shell's drive, not the build's.
      if ($value -notmatch '^([A-Za-z]:[\\/]|[\\/]{2})') { throw "invalid test override '$assignment'; give a full path" }
      $keep = @($(if ($env:PIRATES_TEST_GAME) { $env:PIRATES_TEST_GAME } else { Join-Path $PSScriptRoot "..\..\..\testgame" }), $env:SEA60_FIXTURE) |
        Where-Object { $_ }
      foreach ($k in $keep) {
        if (Test-TestPathOverlap (Get-TestFullPath $value) (Get-TestFullPath $k)) {
          throw "invalid test override '$assignment'; it would write into $k"
        }
      }
    }
  }
}

# One left in the shell from an earlier run would write over that run's files.
# The probe can also be set in a settings file (test_probe), which the
# environment goes before: drive.ps1 and run.ps1 set it to 0, off, unless given.
function Assert-TestInheritedPaths([string[]]$Given) {
  foreach ($name in $TestOwnedPaths + $TestLogPaths) {
    $value = [Environment]::GetEnvironmentVariable($name)
    if ($value -and $name -notin $Given -and -not (Test-ProbeOff $name $value)) {
      throw "$name=$value is left in this shell: clear it (Remove-Item Env:$name), or give a log path again for this run"
    }
  }
}

function Remove-TestTree([string]$Path) {
  if (Test-Path -LiteralPath $Path -ErrorAction Stop) {
    try {
      Assert-TestRealPath $Path
      if (Test-Path -LiteralPath $Path -PathType Container) { Assert-TestTree $Path }
      Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction Stop
    }
    catch { throw "could not clear $Path : $_" }
  }
}

# New-Item without -Force refuses an existing directory. Never reuse a stage
# left by an interrupted run.
function Get-TestStagePath([string]$Path, [string[]]$Keep) {
  $stage = "$Path.partial-$([guid]::NewGuid().ToString('N'))"
  Assert-TestRealPath $stage
  Assert-TestNoOverlap -Delete @($stage) -Keep $Keep
  $stage
}

function Copy-TestStage([string]$Source, [string]$Stage) {
  Assert-TestRealPath $Source
  Assert-TestTree $Source
  Assert-TestRealPath $Stage
  New-Item -ItemType Directory -Path $Stage -ErrorAction Stop | Out-Null
  try {
    Get-ChildItem -LiteralPath $Source -Force -ErrorAction Stop |
      ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $Stage -Recurse -Force -ErrorAction Stop }
  } catch {
    $errorMessage = "copy from $Source to $Stage failed: $_"
    Remove-TestTree $Stage
    throw $errorMessage
  }
}

function Publish-TestStage([string]$Stage, [string]$Destination) {
  try {
    Assert-TestRealPath $Stage
    Assert-TestRealPath $Destination
    # Non-recursive deletion accepts only an empty directory. Directory.Move
    # fails if a file or directory already occupies the destination.
    if ([IO.Directory]::Exists($Destination)) { [IO.Directory]::Delete($Destination, $false) }
    [IO.Directory]::Move($Stage, $Destination)
  } catch { throw "could not publish to $Destination; completed copy at $Stage : $_" }
}
