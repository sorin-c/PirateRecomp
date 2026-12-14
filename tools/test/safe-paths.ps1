# Path checks shared by the test scripts (sea.ps1, battle.ps1, drive.ps1,
# run.ps1), dot-sourced by each before its first delete. Every check throws:
# a script that gets past them has deleted nothing it was not meant to.
#
#   Get-TestFullPath p          p as a full path, no trailing separator
#   Assert-TestTag t            t is one plain folder name (no separator, not . or ..)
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
  $p = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
  $p = [IO.Path]::GetFullPath($p)
  $root = [IO.Path]::GetPathRoot($p)
  while ($p.Length -gt $root.Length -and ($p.EndsWith('\') -or $p.EndsWith('/'))) { $p = $p.Substring(0, $p.Length - 1) }
  $p
}

function Assert-TestTag([string]$Tag) {
  if (-not $Tag -or $Tag -eq "." -or $Tag -eq ".." -or $Tag -notmatch '^[A-Za-z0-9_.-]+$') {
    throw "-Tag '$Tag' must be one plain folder name: letters, digits, '-', '_' or '.', and not '.' or '..'"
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

function Assert-TestNoOverlap([string[]]$Delete, [string[]]$Keep) {
  foreach ($d in $Delete) {
    if (-not $d) { continue }
    foreach ($k in $Keep) {
      if (-not $k) { continue }
      if (Test-TestPathOverlap $d $k) {
        throw "refusing to delete $(Get-TestFullPath $d): it is, holds or is inside $(Get-TestFullPath $k), which must be kept"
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
