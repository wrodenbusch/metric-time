# os/windows/STATUS.md steps 7 and 8, automated: set the Windows clock from an Earth Metric
# Time stamp FOR REAL, read it back, restore it.
#
# THIS CHANGES THE SYSTEM CLOCK.  It is for throw-away CI virtual machines and refuses to run
# anywhere else (it needs GITHUB_ACTIONS=true and EMT_ALLOW_CLOCK_SET=throwaway-vm).
param([string]$TrayExe = '')
if ($env:GITHUB_ACTIONS -ne 'true' -or $env:EMT_ALLOW_CLOCK_SET -ne 'throwaway-vm') {
    Write-Host 'clock-set.ps1: refusing: this is not a throw-away CI machine'; exit 2
}
$ErrorActionPreference = 'Stop'
$script:fail = 0
function Ok($m) { Write-Host "ok   $m" }
function Bad($m) { Write-Host "FAIL $m"; $script:fail++ }
Import-Module (Join-Path $PSScriptRoot '..\EarthMetricTime') -Force

Write-Host '== before'
$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
Write-Host "   elevated: $admin; PowerShell $($PSVersionTable.PSVersion); time zone $((Get-TimeZone).Id)"
try { w32tm /query /status | ForEach-Object { "   $_" } | Write-Host } catch { Write-Host "   w32tm /query /status: $_" }
$before = Get-Service w32time | Select-Object Status, StartType
Write-Host "   w32time: $($before.Status), $($before.StartType)"

Write-Host '== step 7: Windows Time off'
if ($before.Status -eq 'Running') { Stop-Service w32time -Force; Ok 'Stop-Service w32time' } else { Write-Host '   w32time was not running' }

# the true time from here on is $t0 + $sw.Elapsed, whatever happens to the clock
$t0 = [DateTimeOffset]::UtcNow; $sw = [Diagnostics.Stopwatch]::StartNew()
function TrueNow { $t0 + $sw.Elapsed }
function ClockError { ([DateTimeOffset]::UtcNow - (TrueNow)).TotalSeconds }

# whatever fails in here, the restore below still runs
try {
    Write-Host '== -WhatIf changes nothing'
    $plan = Set-EmtDate 2026@346.534 -WhatIf
    $plan | Format-List | Out-String | Write-Host
    if (-not $plan.Applied -and [Math]::Abs((ClockError)) -lt 0.5) { Ok '-WhatIf: Applied is False and the clock did not move' } else { Bad "-WhatIf: Applied=$($plan.Applied), clock error $(ClockError) s" }

    Write-Host '== step 8: Set-EmtDate, one milliday (86.4 s) ahead'
    $target = ConvertTo-EmtStamp -UnixNanoseconds ((Get-EmtDate).UnixNanoseconds + 86400000000) -Precision 5
    $targetNs = ConvertFrom-EmtStamp $target -AsUnixNanoseconds
    $plan = Set-EmtDate $target -Confirm:$false
    $step = ClockError
    $readNs = (Get-EmtDate).UnixNanoseconds
    Write-Host "   target $target; Get-EmtDate now reads $(ConvertTo-EmtStamp (Get-Date) -Precision 5); Get-Date (UTC) $((Get-Date).ToUniversalTime().ToString('o'))"
    if ($plan.Applied) { Ok 'plan.Applied is True' } else { Bad 'plan.Applied is False' }
    $lateMs = [double]($readNs - $targetNs) / 1e6
    if ($lateMs -ge 0 -and $lateMs -lt 2000) { Ok ("clock reads the target: {0:N0} ms after $target" -f $lateMs) } else { Bad "clock is $lateMs ms from the target" }
    if ($step -gt 85.0 -and $step -lt 87.0) { Ok ("measured step against a monotonic stopwatch: {0:N3} s (a milliday is 86.4 s, less up to 0.864 s of truncation)" -f $step) } else { Bad "measured step $step s" }

    Write-Host '== does the step survive 5 seconds with Windows Time off?'
    Start-Sleep -Seconds 5
    $drift = (ClockError) - $step
    if ([Math]::Abs($drift) -lt 0.5) { Ok ("still stepped after 5 s (moved {0:N3} s)" -f $drift) } else { Bad "something moved the clock by $drift s" }

    Write-Host '== Set-EmtDate with a time alone (keeps the UTC date)'
    $now = Get-EmtDate
    $talone = ConvertTo-EmtStamp -UnixNanoseconds ($now.UnixNanoseconds + 86400000000) -Form Time -Precision 5
    $e0 = ClockError
    $plan = Set-EmtDate $talone -Confirm:$false
    $d = (ClockError) - $e0
    Write-Host "   $talone -> $(ConvertTo-EmtStamp (Get-Date) -Precision 5)"
    if ($plan.Applied -and $d -gt 85.0 -and $d -lt 87.0) { Ok ("time alone: stepped another {0:N3} s" -f $d) } else { Bad "time alone: Applied=$($plan.Applied), step $d s (a step across 00:00 UTC would also land here)" }

    if ($TrayExe) {
        Write-Host '== the tray app''s elevated path: EmtTray.exe --set <stamp> --quiet (SetSystemTime)'
        $stamp = ConvertTo-EmtStamp -UnixNanoseconds ((Get-EmtDate).UnixNanoseconds + 86400000000) -Precision 5
        $e0 = ClockError
        $p = Start-Process $TrayExe -ArgumentList '--set', $stamp, '--quiet' -Wait -PassThru
        $d = (ClockError) - $e0
        if ($p.ExitCode -eq 0 -and $d -gt 85.0 -and $d -lt 87.0) { Ok ("EmtTray --set: exit 0, stepped {0:N3} s" -f $d) } else { Bad "EmtTray --set: exit $($p.ExitCode), step $d s" }
    }
} catch {
    Bad "stopped early: $_"
}

Write-Host '== restore'
Set-Date -Date (TrueNow).LocalDateTime | Out-Null
$err = ClockError
if ([Math]::Abs($err) -lt 0.2) { Ok ("clock restored from the stopwatch: within {0:N0} ms of where it would have been" -f ($err * 1000)) } else { Bad "restore is off by $err s" }
try {
    Start-Service w32time
    w32tm /resync /force | ForEach-Object { "   w32tm /resync: $_" } | Write-Host
    w32tm /query /status | Select-String 'Last Successful|Source' | ForEach-Object { "   $_" } | Write-Host
} catch { Write-Host "   note: restarting/resyncing Windows Time: $_" }
Write-Host ("   after resync the clock is {0:N0} ms from the pre-test timeline" -f ((ClockError) * 1000))
# Observed on windows-2025 runners: once w32time restarts, its Hyper-V provider (VM IC Time
# Synchronization) can move the clock by about one of the test's steps. Report, do not fail:
# that is the host's time service at work, after this script's own restore was verified.
Start-Sleep -Seconds 30
Write-Host ("   30 s later the clock is {0:N0} ms from the pre-test timeline" -f ((ClockError) * 1000))
w32tm /query /status | Select-String 'Last Successful|Source' | ForEach-Object { "   $_" } | Write-Host
if ($before.Status -ne 'Running') { Stop-Service w32time -Force -ErrorAction SilentlyContinue }

Write-Host ''
if ($script:fail -eq 0) { Write-Host 'real clock set: all passed, clock restored' } else { Write-Host "real clock set: $($script:fail) FAILED" }
exit $script:fail
