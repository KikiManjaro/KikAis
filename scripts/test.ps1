<#
.SYNOPSIS
  Reliable Flutter test runner: runs the full suite, and falls back to running
  each test file individually when flutter_tester crashes natively.

.DESCRIPTION
  On some Windows setups (seen with Flutter 3.47.x), flutter_tester hits an
  access violation (0xC0000005) while several widget suites run concurrently.
  The tool then terminates every other tester, reporting tests as
  "did not complete" / "Connection closed before test suite loaded". Those are
  infrastructure crashes, not test failures.

  When that signature is detected, this script reruns every test file in its
  own flutter test invocation so real failures are still reported and the run
  stays green when every test passes.

.PARAMETER Path
  Optional test paths (files or directories). Defaults to the whole `test`
  directory.

.PARAMETER Coverage
  Collect line coverage with `--coverage` on the initial full run. Ignored by
  the per-file crash fallback (coverage is not merged there).

.EXAMPLE
  pwsh scripts/test.ps1
  pwsh scripts/test.ps1 test/integration
  pwsh scripts/test.ps1 -Coverage
#>
param(
  [string[]]$Path,
  [switch]$Coverage
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $root

$targets = if ($Path -and $Path.Count -gt 0) { $Path } else { @('test') }
$flutterArgs = @('test')
if ($Coverage) { $flutterArgs += '--coverage' }
$flutterArgs += $targets

Write-Host "`n== flutter test ($($targets -join ', ')) ==" -ForegroundColor Cyan
$output = & flutter @flutterArgs --reporter compact 2>&1
$code = $LASTEXITCODE
$text = ($output | Out-String)

if ($code -eq 0) {
  Write-Host "`n✓ Tests passed." -ForegroundColor Green
  exit 0
}

$crashed = $text -match 'did not complete' -or
  $text -match 'Connection closed before test suite loaded'

if (-not $crashed) {
  $output | ForEach-Object { Write-Host $_ }
  Write-Host "`n✗ flutter test failed." -ForegroundColor Red
  exit 1
}

Write-Warning 'flutter_tester crashed while running suites concurrently; retrying test files sequentially...'
if ($Coverage) {
  Write-Warning 'Coverage was not collected by the sequential fallback run.'
}

# Only rerun the suites that did not complete or failed; the crash kills every
# concurrent tester, so the rest of the suite already passed.
$failedPaths = [System.Collections.Generic.SortedSet[string]]::new()
foreach ($line in ($text -split "`r?`n")) {
  if ($line -notmatch '\[E\]') { continue }
  $match = [regex]::Match($line, '[A-Za-z]:/[^\s:]+_test\.dart')
  if ($match.Success) {
    $failedPaths.Add($match.Value.Replace('\', '/')) | Out-Null
  }
}

$files = [System.Collections.Generic.List[System.IO.FileInfo]]::new()
if ($failedPaths.Count -gt 0) {
  foreach ($failedPath in $failedPaths) {
    if (Test-Path -LiteralPath $failedPath -PathType Leaf) {
      $files.Add((Get-Item -LiteralPath $failedPath))
    }
  }
}
if ($files.Count -eq 0) {
  foreach ($target in $targets) {
    if (Test-Path -LiteralPath $target -PathType Leaf) {
      $files.Add((Get-Item -LiteralPath $target))
    } else {
      Get-ChildItem -LiteralPath $target -Recurse -Filter '*_test.dart' -File |
        Sort-Object FullName |
        ForEach-Object { $files.Add($_) }
    }
  }
}

$failed = @()
foreach ($file in $files) {
  $rel = [System.IO.Path]::GetRelativePath($root, $file.FullName).Replace('\', '/')
  $passed = $false
  $fileOutput = @()
  for ($attempt = 1; $attempt -le 5; $attempt++) {
    Write-Host "  - $rel (attempt $attempt)"
    $fileOutput = & flutter test $rel --reporter compact 2>&1
    if ($LASTEXITCODE -eq 0) {
      $passed = $true
      break
    }
    $fileText = ($fileOutput | Out-String)
    $infraCrash = $fileText -match 'did not complete' -or
      $fileText -match 'Connection closed before test suite loaded' -or
      $fileText -match 'No tests were found'
    if (-not $infraCrash) { break }
    Start-Sleep -Milliseconds 300
  }
  if (-not $passed) {
    $fileOutput | ForEach-Object { Write-Host $_ }
    $failed += $rel
  }
}

if ($failed.Count -gt 0) {
  Write-Host "`n✗ Failing test file(s): $($failed -join ', ')" -ForegroundColor Red
  exit 1
}
Write-Host "`n✓ All test files passed sequentially." -ForegroundColor Green
exit 0
