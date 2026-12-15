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
  $provider = $null; $drive = $null
  $p = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path, [ref]$provider, [ref]$drive)
  if ($provider.Name -ne 'FileSystem') { throw "not a filesystem path: $Path" }
  $p = [IO.Path]::GetFullPath($p)
  $root = [IO.Path]::GetPathRoot($p)
  while ($p.Length -gt $root.Length -and ($p.EndsWith('\') -or $p.EndsWith('/'))) { $p = $p.Substring(0, $p.Length - 1) }
  $p
}

function Assert-TestTag([string]$Tag) {
  if (-not $Tag -or $Tag.EndsWith('.') -or $Tag -match '^(CON|PRN|AUX|NUL|COM[0-9]|LPT[0-9])(\.|\z)' -or $Tag -notmatch '^[A-Za-z0-9_.-]+\z') {
    throw "-Tag '$Tag' must be one plain folder name without a trailing dot or reserved device name"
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

function Get-TestOutput([string]$Root) {
  if ($env:PIRATES_TEST_OUT) { Get-TestFullPath $env:PIRATES_TEST_OUT }
  else { Get-TestFullPath (Join-Path $Root "..\testrun") }
}

# The outer drivers use this same preflight before clearing their log folders.
# The console identity defaults to out\saves, separate from all output files.
function Assert-TestLayout($Game, $Out, $Saves, $Tag, $Log, $Export) {
  $data = "UDATA", "TDATA", "CACHE" | ForEach-Object { Join-Path $Game $_ }
  $runs = Join-Path $Out "runs"
  $writes = @($runs, (Join-Path $Out "drive_state.txt"), (Join-Path $Out "live_$Tag.txt"),
              (Join-Path $Out "shot_$Tag.req"), (Join-Path $Out "shot_$Tag.req.tmp"))
  $fixture = $env:SEA60_FIXTURE
  foreach ($path in (@($Game, $Saves, $Log, $Export, $fixture) + $data + $writes)) {
    if ($path) { Assert-TestRealPath $path }
  }
  Assert-TestNoOverlap -Delete @($Log) -Keep @($Game, $Out, $Saves, $fixture, $Export)
  Assert-TestNoOverlap -Delete @($Out) -Keep @($Game, $fixture, $Export) -Action 'write to'
  Assert-TestNoOverlap -Delete $data -Keep @($Saves, $fixture, $Export)
  Assert-TestNoOverlap -Delete @($Saves) -Keep @($Game, $fixture, $Export) -Action 'write to'
  Assert-TestNoOverlap -Delete $writes -Keep @($Saves) -Action 'write to'
  foreach ($path in (@($Log, $runs, $Saves) + $data)) {
    if ($path -and (Test-Path -LiteralPath $path -PathType Container)) { Assert-TestTree $path }
  }
}

function Assert-TestOverrides([string[]]$Names) {
  foreach ($name in $Names) {
    if ($name -notmatch '^[A-Za-z_][A-Za-z_0-9]*\z' -or $name -like 'PIRATES_TEST_*' -or
        $name -in 'RECOMP_GAME_DIR', 'RECOMP_SAVE_DIR', 'RECOMP_SHOT_REQUEST', 'RECOMP_INPUT_LIVE') {
      throw "invalid test override '$name'; use -SaveDir or the PIRATES_TEST_* settings for script-managed paths"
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
