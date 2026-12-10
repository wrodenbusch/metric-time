# Runs the Pester suite. Installs Pester 5 into a temporary module path if it is missing
# (the mcr.microsoft.com/powershell image ships without it). Exit code = number of failed tests.
$ErrorActionPreference = 'Stop'
if (-not (Get-Module -ListAvailable Pester | Where-Object { $_.Version.Major -ge 5 })) {
    $tmp = Join-Path ([System.IO.Path]::GetTempPath()) 'emt-psmodules'
    New-Item -ItemType Directory -Force -Path $tmp | Out-Null
    Save-Module -Name Pester -MinimumVersion 5.5.0 -Path $tmp -Repository PSGallery -Force
    $env:PSModulePath = $tmp + [System.IO.Path]::PathSeparator + $env:PSModulePath
}
Import-Module Pester -MinimumVersion 5.0
$cfg = New-PesterConfiguration
$cfg.Run.Path = Join-Path $PSScriptRoot 'EarthMetricTime.Tests.ps1'
$cfg.Run.PassThru = $true
$cfg.Output.Verbosity = 'Detailed'
$r = Invoke-Pester -Configuration $cfg
"Pester {0}: passed {1}, failed {2}, skipped {3}, total {4}" -f (Get-Module Pester).Version, $r.PassedCount, $r.FailedCount, $r.SkippedCount, $r.TotalCount
exit $r.FailedCount
