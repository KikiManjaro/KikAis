<#
.SYNOPSIS
Builds all KikAis Windows release artifacts (zip + portable + installer) in one
command.

.DESCRIPTION
Runs `flutter build windows --release` (unless -SkipBuild) and produces, in a
single folder ignored by git (build/release by default):
  - kikais-windows-<version>.zip
  - kikais-windows-<version>-portable.exe
  - kikais-setup-<version>.exe

The portable exe embeds the app icon. 7-Zip is optional (the portable build
falls back to the bundled 7zr.exe); Inno Setup is required for the installer.

.PARAMETER SkipBuild
Reuse an existing Flutter build instead of running flutter build windows
--release.

.PARAMETER Version
Version to use for the artifact names (default: the version in pubspec.yaml).

.PARAMETER OutputDir
Folder where the artifacts are written (default: build/release). Relative
paths are resolved against the repository root.

.PARAMETER ReleaseDir
Flutter Windows release output folder (default:
build/windows/x64/runner/Release).

.EXAMPLE
./scripts/build_release.ps1

.EXAMPLE
./scripts/build_release.ps1 -SkipBuild
#>
param(
  [switch]$SkipBuild,

  [string]$Version,

  [string]$OutputDir = "build/release",

  [string]$ReleaseDir = "build/windows/x64/runner/Release"
)

$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $repoRoot

# --- 1. Resolve the version ---
if (-not $Version) {
  $pub = Get-Content -Raw -LiteralPath "pubspec.yaml"
  if ($pub -match '(?m)^version:\s*([0-9]+\.[0-9]+\.[0-9]+)') {
    $Version = $Matches[1]
  } else {
    throw "Could not read a version from pubspec.yaml. Pass -Version explicitly."
  }
}

# --- 2. Build the Windows release ---
if (-not $SkipBuild) {
  if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    throw "flutter not found on PATH. Install Flutter first."
  }
  Write-Host "Fetching pinned AIS-catcher for offline RTL-SDR..."
  & "$PSScriptRoot\fetch_ais_catcher.ps1"
  Write-Host "Building Windows release..."
  flutter build windows --release
  if ($LASTEXITCODE -ne 0) {
    throw "flutter build windows failed"
  }
}

$ReleaseDirFull = if ([System.IO.Path]::IsPathRooted($ReleaseDir)) {
  $ReleaseDir
} else {
  [System.IO.Path]::GetFullPath((Join-Path $repoRoot $ReleaseDir))
}
if (-not (Test-Path -LiteralPath (Join-Path $ReleaseDirFull "KikAis.exe"))) {
  throw "Release build not found in $ReleaseDirFull. Run without -SkipBuild first."
}

# --- 3. Ensure the RTL-SDR Blog drivers are bundled next to the executable ---
$rtlsdrSource = Join-Path $repoRoot "resources\rtlsdr\windows"
foreach ($dll in @("rtlsdr.dll", "pthreadVC2.dll", "msvcr100.dll")) {
  $src = Join-Path $rtlsdrSource $dll
  if (Test-Path -LiteralPath $src) {
    Copy-Item -LiteralPath $src -Destination (Join-Path $ReleaseDirFull $dll) -Force
  } else {
    Write-Warning "RTL-SDR driver '$dll' not found in $rtlsdrSource. " `
      "Run scripts/fetch_rtlsdr_drivers.ps1 to bundle it (RTL-SDR reception will be unavailable otherwise)."
  }
}

# --- 3b. Ensure bundled AIS-catcher and third-party notices are present ---
$aisCatcherDir = Join-Path $repoRoot "tools\ais-catcher"
if (Test-Path -LiteralPath (Join-Path $aisCatcherDir "ais-catcher.exe")) {
  Copy-Item -LiteralPath (Join-Path $aisCatcherDir "ais-catcher.exe") `
    -Destination (Join-Path $ReleaseDirFull "ais-catcher.exe") -Force
  Get-ChildItem -LiteralPath $aisCatcherDir -Filter "*.dll" -File | ForEach-Object {
    Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $ReleaseDirFull $_.Name) -Force
  }
  $aisLicenses = Join-Path $aisCatcherDir "Licenses"
  if (Test-Path -LiteralPath $aisLicenses) {
    Copy-Item -LiteralPath $aisLicenses `
      -Destination (Join-Path $ReleaseDirFull "Licenses") -Recurse -Force
  }
} else {
  Write-Warning "tools\ais-catcher\ais-catcher.exe not found; bundled RTL-SDR will download AIS-catcher on first use."
}
$notices = Join-Path $repoRoot "THIRD_PARTY_NOTICES.md"
if (Test-Path -LiteralPath $notices) {
  Copy-Item -LiteralPath $notices -Destination (Join-Path $ReleaseDirFull "THIRD_PARTY_NOTICES.md") -Force
}

# --- 4. Output folder ---
$OutputDirFull = if ([System.IO.Path]::IsPathRooted($OutputDir)) {
  $OutputDir
} else {
  [System.IO.Path]::GetFullPath((Join-Path $repoRoot $OutputDir))
}
New-Item -ItemType Directory -Path $OutputDirFull -Force | Out-Null

# --- 5. Zip archive ---
$zip = Join-Path $OutputDirFull "kikais-windows-$Version.zip"
Write-Host "Packaging zip: ${zip}"
Compress-Archive -Path (Join-Path $ReleaseDirFull "*") -DestinationPath $zip -Force

# --- 6. Portable executable ---
Write-Host "Building portable executable..."
& "$PSScriptRoot\make_portable.ps1" `
  -ReleaseDir $ReleaseDirFull `
  -OutputExe (Join-Path $OutputDirFull "kikais-windows-$Version-portable.exe")

# --- 7. Installer ---
Write-Host "Building installer..."
& "$PSScriptRoot\make_setup.ps1" `
  -Version $Version `
  -ReleaseDir $ReleaseDirFull `
  -OutputDir $OutputDirFull

# --- 8. Summary ---
Write-Host ""
Write-Host "Release artifacts in ${OutputDirFull}:"
Get-ChildItem -LiteralPath $OutputDirFull -File | Sort-Object Name | ForEach-Object {
  Write-Host ("  {0,-42} {1,10:N0} bytes" -f $_.Name, $_.Length)
}

