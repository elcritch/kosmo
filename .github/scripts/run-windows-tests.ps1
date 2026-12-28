# Run a test program built by build-windows-tests.sh on a Windows machine.
param([Parameter(Mandatory)] [string] $Name)
$ErrorActionPreference = 'Stop'

# The programs embed source paths from their build under Wine, Z:\tmp\k. Map the
# same path to this checkout so tests find their fixtures.
if (-not (Test-Path 'Z:\tmp\k')) {
  $root = Join-Path $env:RUNNER_TEMP 'wine-root'
  New-Item -ItemType Directory -Force -Path "$root\tmp" | Out-Null
  New-Item -ItemType Junction -Path "$root\tmp\k" -Target $env:GITHUB_WORKSPACE | Out-Null
  subst Z: $root
  if ($LASTEXITCODE -ne 0) { throw 'Could not map drive Z:' }
}

# Keep Git for the tests that need it, but leave MinGW off PATH so a missing
# static runtime fails here.
$git = Join-Path $env:ProgramFiles 'Git'
$env:PATH = "$env:SystemRoot\System32;$env:SystemRoot;$env:SystemRoot\System32\WindowsPowerShell\v1.0;$git\cmd"
$program = "Z:\tmp\k\build\windows-tests\$Name.exe"
Set-Location 'Z:\tmp\k'

# Match run-test-suites.sh: a fresh process for each group of suites bounds the
# GUI resources that one process retains.
$env:NIMTEST_COLOR = 'never'
$env:NIMTEST_OUTPUT_LVL = 'PRINT_ALL'
$suites = @(& $program '::__kosmo_discover_suites__' |
  Select-String '^\[Suite\] (.+)$' |
  ForEach-Object { $_.Matches[0].Groups[1].Value.TrimEnd() } |
  Select-Object -Unique)
if ($suites.Count -eq 0) { throw "No unittest suites found in $program" }
Remove-Item Env:NIMTEST_OUTPUT_LVL

$failed = 0
for ($offset = 0; $offset -lt $suites.Count; $offset += 8) {
  $last = [Math]::Min($offset + 7, $suites.Count - 1)
  $filters = @($suites[$offset..$last] | ForEach-Object { "${_}::*" })
  & $program @filters
  if ($LASTEXITCODE -ne 0) {
    Write-Host "::error::$Name exited with code $LASTEXITCODE in: $($suites[$offset..$last] -join ', ')"
    $failed++
  }
}
if ($failed -gt 0) { throw "$failed of $Name's suite groups failed." }
