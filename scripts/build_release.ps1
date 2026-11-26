# Release build for the Oxen Energies client app.
#
# Why this script exists
# ----------------------
# `flutter build apk --release` builds 3 CPU architectures (arm64-v8a,
# armeabi-v7a, x86_64). Every ABI is AOT-compiled separately, which roughly
# triples build time and APK size for no benefit: Android phones use arm64,
# and x86_64 is only for emulators.
#
# This script builds ARM64 only (~40 MB / ~90 s instead of ~82 MB / ~145 s).
#
# Usage
# -----
#   .\scripts\build_release.ps1              # arm64 release APK
#   .\scripts\build_release.ps1 -Emulator    # x86_64 build for an emulator
#   .\scripts\build_release.ps1 -AllAbis     # old behaviour (all 3 ABIs)
#   .\scripts\build_release.ps1 -AppBundle   # AAB for Google Play
#
# The output APK lands in build\app\outputs\flutter-apk\app-release.apk

[CmdletBinding()]
param(
    [switch]$Emulator,
    [switch]$AllAbis,
    [switch]$AppBundle,
    [switch]$Clean
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
Set-Location -LiteralPath $root

if ($Clean) {
    Write-Host '==> flutter clean' -ForegroundColor Cyan
    flutter clean
}

$args = @()

if ($Emulator) {
    $target = 'android-x64'
    $args += @('--target-platform', $target)
} elseif (-not $AllAbis) {
    # Default: 64-bit ARM only (all modern Android phones).
    $args += @('--target-platform', 'android-arm64')
}

if ($AppBundle) {
    $args = @('appbundle') + $args
} else {
    $args = @('apk') + $args
}

$sw = [Diagnostics.Stopwatch]::StartNew()
Write-Host "==> flutter build $($args -join ' ')" -ForegroundColor Cyan
& flutter build @args
$code = $LASTEXITCODE
$sw.Stop()

if ($code -ne 0) {
    Write-Host "Build FAILED (exit $code)" -ForegroundColor Red
    exit $code
}

$out = if ($AppBundle) {
    'build\app\outputs\bundle\release\app-release.aab'
} else {
    'build\app\outputs\flutter-apk\app-release.apk'
}

if (Test-Path -LiteralPath $out) {
    $f = Get-Item -LiteralPath $out
    Write-Host ("==> OK  {0}  ({1:N1} MB)  in {2:N0}s" -f `
        $f.Name, ($f.Length / 1MB), $sw.Elapsed.TotalSeconds) -ForegroundColor Green
} else {
    Write-Host "==> Build reported success but $out was not found." -ForegroundColor Yellow
}
