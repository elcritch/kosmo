# Run a test program built by build-windows-tests.sh on a Windows machine.
param(
  [Parameter(Mandatory)] [string] $Name,
  [int] $SuiteTimeoutSeconds = 120
)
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

$env:NIMTEST_COLOR = 'never'
$env:NIMTEST_OUTPUT_LVL = 'PRINT_ALL'
$suites = @(& $program '::__kosmo_discover_suites__' |
  Select-String '^\[Suite\] (.+)$' |
  ForEach-Object { $_.Matches[0].Groups[1].Value.TrimEnd() } |
  Select-Object -Unique)
if ($suites.Count -eq 0) { throw "No unittest suites found in $program" }
Remove-Item Env:NIMTEST_OUTPUT_LVL

# Run each suite in its own process. A failed `require` ends the process, and a
# hung test must not use up the whole job, so neither can hide other suites.
$output = Join-Path $env:RUNNER_TEMP 'suite.out'
$errors = Join-Path $env:RUNNER_TEMP 'suite.err'
$failed = @()
foreach ($suite in $suites) {
  $process = Start-Process -FilePath $program -ArgumentList "`"${suite}::*`"" `
    -NoNewWindow -PassThru -RedirectStandardOutput $output -RedirectStandardError $errors
  # Keep the handle open. Without it, ExitCode is empty after the process exits.
  $null = $process.Handle
  $result = 'passed'
  if (-not $process.WaitForExit($SuiteTimeoutSeconds * 1000)) {
    taskkill /T /F /PID $process.Id | Out-Null
    $process.WaitForExit()
    $result = "did not finish within $SuiteTimeoutSeconds seconds"
  }
  elseif ($process.ExitCode -ne 0) {
    $result = "exited with code $($process.ExitCode)"
  }
  Write-Host "::group::$suite $result"
  # Every process also lists the suites it skips.
  Get-Content $output, $errors | Where-Object { $_ -and $_ -notmatch '^\[Suite\] ' }
  Write-Host '::endgroup::'
  if ($result -ne 'passed') {
    Write-Host "::error::$suite $result"
    $failed += $suite
  }
}
if ($failed) { throw "$($failed.Count) of $($suites.Count) suites failed: $($failed -join ', ')" }
