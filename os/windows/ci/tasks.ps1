# os/windows/STATUS.md step 9, automated: Task Scheduler triggers from Earth Metric Time,
# including the open question (is a weekly trigger's day of week evaluated in UTC?) and a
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

Write-Host '== the open question: weekly trigger, EMT weekday 0 (Monday in UTC), from a zone west of Greenwich'
$tz = (Get-TimeZone).Id
$changed = $false
if ($env:GITHUB_ACTIONS -eq 'true') { Set-TimeZone -Id 'Pacific Standard Time'; $changed = $true }
Write-Host "   time zone for this test: $((Get-TimeZone).Id) (was $tz)"
try {
    $t = New-EmtScheduledTaskTrigger 100emt -Weekday 0          # 02:24 UTC Monday = Sunday evening in the Pacific zone
    $t | Format-List * | Out-String | Write-Host
    Register-ScheduledTask -TaskName 'EMT test weekly' -Trigger $t -Action $a | Out-Null
    $next = (Get-ScheduledTaskInfo -TaskName 'EMT test weekly').NextRunTime
    $wd = (Get-EmtDate $next).Weekday
    $tm = ConvertTo-EmtStamp $next -Form Time
    Write-Host "   NextRunTime local $next, UTC $($next.ToUniversalTime().ToString('o')); EMT weekday $wd, time $tm"
    if ($tm -eq '100emt') { Ok 'the weekly task runs at 100emt' } else { Bad "weekly task time is $tm" }
    if ($wd -eq 0) { Ok 'ANSWER: the weekly task runs on EMT weekday 0: the helper is right as written' }
    else { Bad "ANSWER: the weekly task would run on EMT weekday $wd, not 0: Task Scheduler applies DaysOfWeek to the LOCAL date" }
    Unregister-ScheduledTask -TaskName 'EMT test weekly' -Confirm:$false
} finally {
    if ($changed) { Set-TimeZone -Id $tz; Write-Host "   time zone restored to $((Get-TimeZone).Id)" }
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
