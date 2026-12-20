# fetch_ais_catcher.ps1 - Downloads a pinned AIS-catcher release binary for
# Windows and places it in tools/ais-catcher/ alongside the RTL-SDR drivers
# needed for Blog V4 compatibility.
#
# The tag and archive are pinned and verified by SHA-256 so the Windows
# release bundles a known, reproducible executable. AIS-catcher is GPLv3:
# the release package must keep its `Licenses/` folder and
# THIRD_PARTY_NOTICES.md (the Windows runner CMake copies both).
#
# Usage: .\scripts\fetch_ais_catcher.ps1
$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $repoRoot

$tag = "v0.71"
$assetName = "AIS-catcher.x64.zip"
$expectedSha256 = "204f1902a352e7badbbdb72e7ee4ca331d322dcfe2bacf0ccb20c87db1a88b5b"
$url = "https://github.com/jvde-github/AIS-catcher/releases/download/$tag/$assetName"
$targetDir = Join-Path $repoRoot "tools\ais-catcher"
$marker = Join-Path $targetDir ".version"

if (
  (Test-Path -LiteralPath $marker) -and
  ((Get-Content -LiteralPath $marker -Raw).Trim() -eq $tag) -and
  (Test-Path -LiteralPath (Join-Path $targetDir "ais-catcher.exe"))
) {
  Write-Host "AIS-catcher $tag already present in $targetDir"
  exit 0
}

if (Test-Path -LiteralPath $targetDir) {
  Remove-Item -LiteralPath $targetDir -Recurse -Force
}
New-Item -ItemType Directory -Force -Path $targetDir | Out-Null

$zipPath = Join-Path $env:TEMP "ais-catcher-$tag.zip"
Write-Host "Downloading AIS-catcher $tag ($assetName)..."
Invoke-WebRequest -Uri $url -OutFile $zipPath -UseBasicParsing

$sha = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLower()
if ($sha -ne $expectedSha256) {
  Remove-Item -LiteralPath $zipPath -Force -ErrorAction SilentlyContinue
  throw "sha256 mismatch for $assetName`: expected $expectedSha256, got $sha"
}
Write-Host "sha256 OK"

Write-Host "Extracting to $targetDir..."
Expand-Archive -Path $zipPath -DestinationPath $targetDir -Force
Remove-Item -LiteralPath $zipPath -Force

$exe = Join-Path $targetDir "ais-catcher.exe"
if (-not (Test-Path -LiteralPath $exe)) {
  throw "ais-catcher.exe not found in $targetDir after extracting $assetName"
}
Write-Host "ais-catcher.exe found at: $exe"

# Copy the RTL-SDR Blog drivers next to ais-catcher.exe for Blog V4
# compatibility (overrides the generic rtlsdr.dll from the archive).
$rtlsdrDir = Join-Path $repoRoot "resources\rtlsdr\windows"
foreach ($dll in @("rtlsdr.dll", "pthreadVC2.dll", "msvcr100.dll")) {
  $src = Join-Path $rtlsdrDir $dll
  if (Test-Path -LiteralPath $src) {
    Copy-Item -LiteralPath $src -Destination (Join-Path $targetDir $dll) -Force
    Write-Host "Copied $dll to tools\ais-catcher"
  } else {
    Write-Warning "$dll not found at $src - run fetch_rtlsdr_drivers.ps1 first."
  }
}

Set-Content -LiteralPath $marker -Value $tag -NoNewline
Write-Host "Done. AIS-catcher $tag is ready at $targetDir"
