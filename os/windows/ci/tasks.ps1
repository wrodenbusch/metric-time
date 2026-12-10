# os/windows/STATUS.md step 9, automated: Task Scheduler triggers from Earth Metric Time,
# including a weekly trigger from a zone where the UTC and local dates differ, and a
# task that really fires.  Registers and removes tasks named 'EMT test ...' and, on a CI
# machine only, changes the time ZONE (not the clock) for the weekly question and restores it.
$ErrorActionPreference = 'Stop'
$script:fail = 0
function Ok($m) { Write-Host "ok   $m" }
function Bad($m) { Write-Host "FAIL $m"; $script:fail++ }
Import-Module (Join-Path $PSScriptRoot '..\EarthMetricTime') -Force
$out = Join-Path $env:TEMP 'emt-task.txt'
Remove-Item $out -ErrorAction SilentlyContinue
$a = New-ScheduledTaskAction -Execute 'cmd.exe' -Argument "/c echo fired >> `"$out`""

Write-Host '== daily at 250emt'
$t = New-EmtScheduledTaskTrigger 250emt
$t | Format-List * | Out-String | Write-Host
if ("$($t.StartBoundary)" -match 'T06:00:00(\.0+)?Z$') { Ok "StartBoundary is $($t.StartBoundary)" } else { Bad "StartBoundary is '$($t.StartBoundary)', expected ...T06:00:00Z" }
Register-ScheduledTask -TaskName 'EMT test daily' -Trigger $t -Action $a | Out-Null
$next = (Get-ScheduledTaskInfo -TaskName 'EMT test daily').NextRunTime
$s = ConvertTo-EmtStamp $next -Precision 3
Write-Host "   NextRunTime $next = $s; registered StartBoundary $((Get-ScheduledTask 'EMT test daily').Triggers[0].StartBoundary)"
if ($s -match '\.250$') { Ok 'Task Scheduler will run it at 250emt' } else { Bad "next run is $s" }
Unregister-ScheduledTask -TaskName 'EMT test daily' -Confirm:$false

# Task Scheduler takes DaysOfWeek on the LOCAL date, so the helper must name the local weekday.
# Two zones where the UTC date and the local date differ at the chosen EMT time:
#   Pacific, 100emt = 02:24 UTC Monday = Sunday evening locally;
#   Tokyo,   900emt = 21:36 UTC Monday = Tuesday morning locally.
$tz = (Get-TimeZone).Id
foreach ($case in @(@{ Zone = 'Pacific Standard Time'; Time = '100emt' }, @{ Zone = 'Tokyo Standard Time'; Time = '900emt' })) {
    Write-Host "== weekly trigger, EMT weekday 0 (Monday in UTC) at $($case.Time), from $($case.Zone)"
    if ($env:GITHUB_ACTIONS -ne 'true') { Write-Host '   skipped: changes the time zone, CI machines only'; continue }
    Set-TimeZone -Id $case.Zone; [TimeZoneInfo]::ClearCachedData()
    try {
        $t = New-EmtScheduledTaskTrigger $case.Time -Weekday 0
        Write-Host "   DaysOfWeek $($t.DaysOfWeek); StartBoundary $($t.StartBoundary)"
        Register-ScheduledTask -TaskName 'EMT test weekly' -Trigger $t -Action $a | Out-Null
        $next = (Get-ScheduledTaskInfo -TaskName 'EMT test weekly').NextRunTime
        $wd = (Get-EmtDate $next).Weekday
        $tm = ConvertTo-EmtStamp $next -Form Time
        Write-Host "   NextRunTime local $next ($($next.DayOfWeek)), UTC $($next.ToUniversalTime().ToString('o')); EMT weekday $wd, time $tm"
        if ($tm -eq $case.Time) { Ok "the weekly task runs at $($case.Time)" } else { Bad "weekly task time is $tm" }
        if ($wd -eq 0) { Ok 'the weekly task runs on EMT weekday 0' } else { Bad "the weekly task would run on EMT weekday $wd, not 0" }
        Unregister-ScheduledTask -TaskName 'EMT test weekly' -Confirm:$false
    } finally {
        Set-TimeZone -Id $tz; [TimeZoneInfo]::ClearCachedData()
        Write-Host "   time zone restored to $((Get-TimeZone).Id)"
    }
}

Write-Host '== a task that really fires, 1.5 millidays (130 s) from now'
$fireNs = (Get-EmtDate).UnixNanoseconds + 129600000000
$when = ConvertTo-EmtStamp -UnixNanoseconds $fireNs -Form Time -Precision 5
$t = New-EmtScheduledTaskTrigger $when
Register-ScheduledTask -TaskName 'EMT test fire' -Trigger $t -Action $a | Out-Null
$info = Get-ScheduledTaskInfo -TaskName 'EMT test fire'
Write-Host "   scheduled for $when; NextRunTime $($info.NextRunTime) = $(ConvertTo-EmtStamp $info.NextRunTime -Precision 5)"
Start-Sleep -Seconds 150
$info = Get-ScheduledTaskInfo -TaskName 'EMT test fire'
Write-Host "   LastRunTime $($info.LastRunTime) = $(ConvertTo-EmtStamp $info.LastRunTime -Precision 5); LastTaskResult $($info.LastTaskResult)"
if (Test-Path $out) { Ok 'the task fired and wrote its file' } else { Bad 'the task did not fire within 150 s' }
$lateS = ([DateTimeOffset]$info.LastRunTime).ToUnixTimeMilliseconds() / 1000.0 - [double]$fireNs / 1e9
if ($lateS -ge -1.0 -and $lateS -lt 5.0) { Ok ("it ran {0:N1} s from the requested instant (Task Scheduler works in whole seconds)" -f $lateS) } else { Bad "it ran $lateS s from the requested instant" }
Unregister-ScheduledTask -TaskName 'EMT test fire' -Confirm:$false

Write-Host ''
if ($script:fail -eq 0) { Write-Host 'Task Scheduler: all passed' } else { Write-Host "Task Scheduler: $($script:fail) FAILED" }
exit $script:fail
