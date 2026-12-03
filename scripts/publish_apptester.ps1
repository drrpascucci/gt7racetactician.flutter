<#
.SYNOPSIS
  Builds the release APK and uploads it to Firebase App Distribution (App Tester).

.DESCRIPTION
  Needs Node.js and the Firebase CLI (npm install -g firebase-tools), signed in
  once with `firebase login`. The Firebase app id is read from
  android/app/google-services.json.

.EXAMPLE
  .\scripts\publish_apptester.ps1 -ReleaseNotes "Compact race settings"
  .\scripts\publish_apptester.ps1 -ReleaseNotes "..." -Groups testers -SkipBuild
#>
param(
  [string]$ReleaseNotes = '',
  [string]$Groups = '',
  [string]$Testers = '',
  [switch]$SkipBuild
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

# A shell opened before Node.js was installed does not see it yet.
$env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' +
  [Environment]::GetEnvironmentVariable('Path', 'User')

$package = 'it.pasqc.gt7racetactician_app'
$services = Get-Content 'android/app/google-services.json' -Raw | ConvertFrom-Json
$client = $services.client |
  Where-Object { $_.client_info.android_client_info.package_name -eq $package } |
  Select-Object -First 1
if (-not $client) { throw "No Firebase app for $package in google-services.json" }
$appId = $client.client_info.mobilesdk_app_id

if (-not $SkipBuild) {
  flutter build apk --release
  if ($LASTEXITCODE -ne 0) { throw 'flutter build apk failed' }
}

$apk = 'build/app/outputs/flutter-apk/app-release.apk'
if (-not (Test-Path $apk)) { throw "APK not found: $apk" }

$version = (Select-String -Path 'pubspec.yaml' -Pattern '^version:\s*(\S+)').Matches[0].Groups[1].Value
Write-Host "Uploading $apk (version $version) to Firebase app $appId"

$arguments = @('appdistribution:distribute', $apk, '--app', $appId)
if ($ReleaseNotes) { $arguments += @('--release-notes', $ReleaseNotes) }
if ($Groups) { $arguments += @('--groups', $Groups) }
if ($Testers) { $arguments += @('--testers', $Testers) }

firebase @arguments
if ($LASTEXITCODE -ne 0) { throw 'firebase appdistribution:distribute failed' }
