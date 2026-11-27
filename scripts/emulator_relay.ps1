<#
.SYNOPSIS
  Runs the app on the Android emulator fed by live GT7 telemetry, recording
  every session on the PC.

.DESCRIPTION
  1. Starts the emulator (if none is running) and waits for boot.
  2. Maps host UDP 33750 onto the emulator's 33740 (adb emu redir).
  3. Optionally builds and installs the debug APK, then launches the app.
  4. Runs packages/gt7_telemetry/tool/relay.dart in the foreground: it sends
     the heartbeat to the PlayStation, writes recordings/*.gt7log and forwards
     every datagram to the emulator. The app needs no change: it connects to
     the console as usual and simply receives the packets.

.EXAMPLE
  .\scripts\emulator_relay.ps1 -PlaystationIp 192.168.1.17 -Install
#>
param(
  [string]$PlaystationIp,
  [string]$Avd = 'Pixel_6a',
  [switch]$Install,
  [int]$ForwardPort = 33750
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } elseif ($env:ANDROID_SDK_ROOT) { $env:ANDROID_SDK_ROOT } else { "$env:LOCALAPPDATA\Android\Sdk" }
$adb = Join-Path $sdk 'platform-tools\adb.exe'
$emulator = Join-Path $sdk 'emulator\emulator.exe'
$package = 'it.pasqc.gt7racetactician_app'

$running = & $adb devices | Select-String -Pattern '^emulator-\d+\s+device'
if (-not $running) {
  Write-Host "Starting emulator $Avd..."
  Start-Process -FilePath $emulator -ArgumentList @('-avd', $Avd, '-no-snapshot-save', '-no-boot-anim') -WindowStyle Minimized
}
& $adb wait-for-device shell 'while [ "$(getprop sys.boot_completed)" != "1" ]; do sleep 1; done'
Write-Host 'Emulator booted.'

& $adb emu redir del "udp:$ForwardPort" 2>$null | Out-Null
& $adb emu redir add "udp:${ForwardPort}:33740" | Out-Null
Write-Host "UDP host:$ForwardPort -> emulator:33740"

if ($Install) {
  Push-Location $root
  try {
    flutter build apk --debug
    & $adb install -r build\app\outputs\flutter-apk\app-debug.apk
  } finally { Pop-Location }
}
& $adb shell monkey -p $package -c android.intent.category.LAUNCHER 1 | Out-Null
Write-Host 'App launched.'

$relayArgs = @('run', 'tool/relay.dart', '--forward', "127.0.0.1:$ForwardPort")
if ($PlaystationIp) { $relayArgs += @('--ps', $PlaystationIp) }
Push-Location (Join-Path $root 'packages\gt7_telemetry')
try { dart @relayArgs } finally { Pop-Location }
