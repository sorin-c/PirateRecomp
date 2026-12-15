# Run pirates_recomp.exe from build\Release for a bounded time, stderr to run.log.
# Usage: run.ps1 [-Seconds 60] [-Tag name] [-Sound] [-Env @{K='V'}] [-Visible]
# Headless unless -Visible: see drive.ps1. PIRATES_TEST_EXE picks another build.
param([int]$Seconds = 60, [string]$Tag = "run", [switch]$Sound, [hashtable]$Env = @{}, [int[]]$ShotAt = @(), [switch]$KeepData, [string]$SaveDir = "", [switch]$Visible)
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot "..\.."))
. (Join-Path $PSScriptRoot "safe-paths.ps1")
# Checked before anything: the tag names files in the work folder, and the
# game folder's data is only cleared in a marked test copy (safe-paths.ps1).
Assert-TestTag $Tag
Assert-TestOverrides @($Env.Keys | ForEach-Object { "$_=$($Env[$_])" })
Assert-TestInheritedPaths @($Env.Keys)
$exe = Get-TestExecutable $root
$game = Get-TestFullPath $(if ($env:PIRATES_TEST_GAME) { $env:PIRATES_TEST_GAME } else { Join-Path $PSScriptRoot "..\..\..\testgame" })
if (-not $KeepData) { Assert-TestGame $game }
$sp = Get-TestOutput $root
$runs = Join-Path $sp "runs"
# One save folder for every run: it holds the emulated console's identity
# (console.ini), and the game's settings and saves are signed per console.
$saves = if ($SaveDir) { Get-TestFullPath $SaveDir } else { Join-Path $sp "saves" }
Assert-TestLayout $game $sp $saves $Tag
foreach ($t in $ShotAt) { Assert-TestPicture (Join-Path $runs "$Tag`_t$t.png") }
New-Item -ItemType Directory -Force $runs, $saves -ErrorAction Stop | Out-Null
$req = Join-Path $sp "shot_$Tag.req"
if (-not $env:PIRATES_TEST_DRY_RUN) { Remove-TestOutputFile $req }
$env:RECOMP_SAVE_DIR = $saves
# The game's E:/T:/Z: data (UDATA, TDATA, CACHE) lives in the game folder, so
# runs use a hard-linked copy whose data folders start empty unless -KeepData.
$env:RECOMP_GAME_DIR = $game
if (-not $KeepData) {
    foreach ($d in "UDATA","TDATA","CACHE") { Remove-TestTree (Join-Path $game $d) }
}
# PIRATES_TEST_DRY_RUN: stop here, before the game (safe-paths.tests.ps1).
if ($env:PIRATES_TEST_DRY_RUN) { "dry run $Tag"; return }
if (-not $Sound) { $env:RECOMP_MUTE = "1" } else { Remove-Item Env:RECOMP_MUTE -ErrorAction SilentlyContinue }
# Movies skipped, as the scripts' timings expect (the game's default is to
# play them); -Env @{RECOMP_PIRATES_SKIP_INTRO='0'} plays them.
$env:RECOMP_PIRATES_SKIP_INTRO = "1"
$env:RECOMP_WINDOW_BACKGROUND = "1"
if ($Visible) { Remove-Item Env:RECOMP_HEADLESS -ErrorAction SilentlyContinue } else { $env:RECOMP_HEADLESS = "1" }
$env:RECOMP_SHOT_REQUEST = $req
Remove-Item -LiteralPath Env:RECOMP_INPUT_LIVE -ErrorAction SilentlyContinue
foreach ($k in $Env.Keys) { Set-Item "Env:$k" $Env[$k] }
if (-not $env:RECOMP_PIRATES_TEST_PROBE) { $env:RECOMP_PIRATES_TEST_PROBE = "0" }
$log = Join-Path $runs "$Tag.log"
$p = Start-Process -FilePath $exe -WorkingDirectory (Split-Path $exe) `
    -RedirectStandardError $log -RedirectStandardOutput (Join-Path $runs "$Tag.stdout") -PassThru -ErrorAction Stop
$elapsed = 0; $exited = $false
foreach ($t in ($ShotAt | Sort-Object)) {
    if ($t -ge $Seconds) { break }
    if ($p.WaitForExit(($t - $elapsed) * 1000)) { $exited = $true; break }
    $elapsed = $t
    & (Join-Path $PSScriptRoot "shot.ps1") -ProcessId $p.Id -Out (Join-Path $runs "$Tag`_t$t.png") -Request $req
}
if (-not $exited) { $exited = $p.WaitForExit(($Seconds - $elapsed) * 1000) }
if (-not $exited) { Stop-Process -Id $p.Id -Force; "killed after $Seconds s" } else { "exited code=$($p.ExitCode)" }
$l = Get-Content -LiteralPath $log
"lines=$($l.Count)"
