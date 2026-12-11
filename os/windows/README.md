# Earth Metric Time on Windows

Earth Metric Time (EMT) writes any instant as plain decimal numbers that are the same everywhere on
Earth: a week-year, a day number and the fraction of the UTC day elapsed, as in `2026@346.534`.
This directory holds a PowerShell module, `EarthMetricTime`, and a small notification-area clock,
`EmtTray`, that let you read, convert, schedule by and set the Windows clock in EMT.

Both ran on Windows Server 2025 (GitHub's hosted runner): the module passes the full vector suite
under PowerShell 7 and Windows PowerShell 5.1, `Set-EmtDate` really set the clock, and the tray app
starts. What has not been tried is in `STATUS.md`.

## The PowerShell module

Works in PowerShell 7 and in Windows PowerShell 5.1 (both tested on Windows Server 2025).

### Install

    # from a checkout, for the current user
    $dest = Join-Path ($env:PSModulePath -split [IO.Path]::PathSeparator)[0] 'EarthMetricTime'
    Copy-Item -Recurse .\os\windows\EarthMetricTime $dest
    Import-Module EarthMetricTime

Undo: `Remove-Module EarthMetricTime; Remove-Item -Recurse $dest`. The module is not published to
the PowerShell Gallery.

### Five lines

    Get-EmtDate -Format Stamp -Precision 3            # 2026@346.534
    Get-Date | ConvertTo-EmtStamp                     # 2026@346.53412
    ConvertFrom-EmtStamp '2026@346.534'               # 2026-12-10 12:48:57 +00:00  (a DateTimeOffset)
    (Get-EmtDate).WeekYear                            # 2026  - the WEEK-year, see the warning below
    Set-EmtDate 2026@346.534 -WhatIf                  # says what would be set; changes nothing

### `WeekYear` is not the Gregorian year

The number before the `@` is the ISO 8601 week-numbering year. It differs from the calendar year on
a few days around most New Years: **1 January 2027 is `2026@368`**. That is why no cmdlet has a
`Year` property or parameter; it is always `WeekYear`. Never build a `DateTime` by copying the
week-year into its year: convert through the instant (`ConvertFrom-EmtStamp`). Day numbers count
from 0. Weeks, weekdays and quarters are shown counted from 1 (`IsoWeek` 50, `QuarterNumber` 4,
"Thursday · week 50 · Q4"); `QuarterNumber` and `WeekOfQuarter` are `$null` in the leap week (days
364-370). The 0-based `Weekday` (0 = Monday), `Week` and `Quarter` (4 = leap week) are for arithmetic.

    ConvertTo-EmtWords '2026@346'                         # the 11th Thursday of Q4 2026
    ConvertTo-EmtWords -Style Display                     # Thursday · week 50 · Q4   (now)
    ConvertFrom-EmtWords 'the 1st Thursday of Spring 2026' # WeekYear 2026, Day 94
    Get-EmtNextQuarterly -N 3 -IsoWeekday 1 -Count 4 -AsStamp   # every third Monday of the quarter

### Cmdlets

| Cmdlet | What it does |
|---|---|
| `Get-EmtDate` | Now (or any instant) as an object: `WeekYear`, `Day`, `NsOfDay`, `Weekday`, `Week`, `Quarter`, `LeapWeek`, `LongYear`, `MjdDay`, `UnixNanoseconds`, and the 1-based labels `IsoWeek`, `IsoWeekday`, `QuarterNumber`, `WeekOfQuarter`, `WeekdayName`. With `-Format` and `-Precision`, a string. |
| `ConvertTo-EmtWords` | A date in words (SPEC 3a): `-Style Quarter` (default, "the 11th Thursday of Q4 2026"), `Season`, `Year`, `Week`, `Day`, `Display`, `Moon` ("moon 13, day 11, 2026"). Takes an instant, a stamp, or `-WeekYear`/`-Day`. |
| `Get-EmtUnit` | The five units of duration (SPEC 3b): `DAY` d, `DECIDAY` dd, `CENTIDAY` cd, `MILLIDAY` md, `MICRODAY` ud, with exact nanoseconds and a `TimeSpan`. `Format-EmtDuration -Unit cd` writes `2.083cd`; `ConvertFrom-EmtDuration '2cd'` reads it. |
| `ConvertTo-EmtDurationWords` / `ConvertFrom-EmtDurationWords` | A duration in words: `-Style Short` ("2 centi", the default) or `Formal` ("2 centidays"); `-Unit auto` picks the largest unit holding one whole (30 minutes is "2 centi"). Read back strictly. |
| `ConvertFrom-EmtWords` | Strict reading of those forms (Autumn as well as Fall) to `WeekYear`, `Day` and the labels, or the start of that day with `-AsUnixNanoseconds` / `-AsDateTimeOffset`. Dates in words are also accepted wherever a cmdlet takes an instant as a string. |
| `Get-EmtNthWeekday` | Day number of the Nth weekday of a quarter (`-Quarter 1..4`, N = 1..13 or -1..-13) or of a week-year. |
| `Get-EmtNextQuarterly` | The next Nth-weekday-of-the-quarter after an instant (default now): `-N 3 -IsoWeekday 1` is every third Monday of the quarter (days 014, 105, 196, 287). |
| `ConvertTo-EmtStamp` | Instant to text. `-Form Stamp` (default), `Date`, `Time`, `Clock`, `Short`, `Mjd`, `Restricted`, `Url`; `-Precision 0..18`. Fractions are truncated, never rounded. |
| `ConvertFrom-EmtStamp` | Strict parse of a stamp, restricted form or day count (`-Url` also takes `%40`). Returns the earliest instant inside the interval the text names: its start for up to 11 fraction digits, and with 14 or more digits a nanosecond instant comes back exactly. |
| `ConvertFrom-EmtTime` | Strict parse of a time alone (`534emt`, `534 EMT`) to a `TimeSpan` since 00:00 UTC. |
| `Format-EmtDuration` | `TimeSpan` or `-Nanoseconds` to `0.062d`, `62.5md`, `62500ud` (never the micro sign). |
| `ConvertFrom-EmtDuration` | Strict parse of `0.0625d`, `62.5md`, `10ud`, `-1.5d` to a `TimeSpan`, or exact nanoseconds with `-AsNanoseconds`. |
| `Get-EmtSpokenTime` | The English spoken form: `534emt` is `five thirty-four E M T`. Takes an instant, a time alone, or `-Millidays`. |
| `Get-EmtWeekYear` | Start day and length (364 or 371) of a week-year. |
| `Add-EmtWeekYear` | "N years later": same day number; a leap-week day clamps to 363 in a short year, or throws with `-Strict`. |
| `Set-EmtDate` | Sets the system clock from a stamp or a time alone. `-WhatIf`, `-Confirm`. |
| `Get-EmtPromptString`, `Enable-EmtPrompt`, `Disable-EmtPrompt` | An EMT clock in the prompt: `[@346.534] PS C:\src> `. |
| `ConvertTo-EmtTriggerTime` | An EMT time of day (optionally an EMT weekday) as UTC/local times for any scheduler. |
| `New-EmtScheduledTaskTrigger` | The same as a Task Scheduler trigger pinned to UTC (Windows only). With `-Weekday` it names the local day of week, which is how Task Scheduler reads it. |

### Adapters

Every conversion goes through the instant. .NET instants count 100 ns ticks, EMT counts nanoseconds.

| You have | To EMT | From EMT | Notes |
|---|---|---|---|
| `[DateTimeOffset]` | pipe to `Get-EmtDate` / `ConvertTo-EmtStamp` | `ConvertFrom-EmtStamp` (default) | Exact going in. Coming out, floored to the 100 ns tick. Years 0001-9999 only. |
| `[DateTime]` | pipe to `Get-EmtDate` / `ConvertTo-EmtStamp` | `ConvertFrom-EmtStamp -AsDateTime` (Kind = Utc) | `Local` and `Unspecified` kinds are treated as local time, as `Get-Date` does. |
| Unix nanoseconds `[bigint]` | `-UnixNanoseconds` | `ConvertFrom-EmtStamp -AsUnixNanoseconds` | Exact, unlimited range. The only path for instants outside years 0001-9999. |
| `[TimeSpan]` (duration) | `Format-EmtDuration` | n/a | |
| `[TimeSpan]` (time of day) | n/a | `ConvertFrom-EmtTime` | A time alone is not an instant. |
| Fields | `Get-EmtDate ... \| Select WeekYear, Day, NsOfDay` | `ConvertFrom-EmtStamp -AsFields` | |

There is no `[double]` anywhere in the conversion path and none in the API.

### Setting the clock

    Set-EmtDate 2026@346.534 -WhatIf     # dry run
    Set-EmtDate 2026@346.534             # asks for confirmation, then calls Set-Date
    Set-EmtDate 250emt                   # today (the current UTC date) at 250emt = 06:00:00 UTC

It needs an elevated PowerShell. While "Set time automatically" is on, the Windows Time service
will put the clock back at its next synchronisation; to keep a hand-set time, turn that switch off
in Settings > Time & language > Date & time (and back on to undo). EMT has no time zones: the
zone setting does not change what `Set-EmtDate` sets, only how Windows displays it.

### Scheduling

    $t = New-EmtScheduledTaskTrigger 250emt              # every day at 250emt (06:00:00 UTC)
    $a = New-ScheduledTaskAction -Execute 'msg.exe' -Argument '* quarter day'
    Register-ScheduledTask -TaskName 'EMT 250' -Trigger $t -Action $a
    Unregister-ScheduledTask -TaskName 'EMT 250'         # undo

The trigger's start boundary is written in UTC (`...Z`), which is how Task Scheduler is told to
ignore the local zone and daylight saving. Task Scheduler works in whole seconds and a milliday
is 86.4 s, so a time such as `534emt` (12:48:57.6 UTC) is rounded **up** to the next second:
a task never fires before the instant it is named for. `ConvertTo-EmtTriggerTime 534emt` shows
the numbers on any platform.

### Prompt

    Enable-EmtPrompt                 # this session only;  Disable-EmtPrompt restores the old prompt

To keep it, add `Import-Module EarthMetricTime; Enable-EmtPrompt` to `$PROFILE`; delete the line to undo.

### Hazards (SPEC section 4)

A stamp looks like an e-mail address and like `user@host`. Do not pass a bare stamp to `ssh`,
`scp`, `Send-MailMessage` or anything else that takes `user@host`; inside a URL use
`ConvertTo-EmtStamp -Form Url` (`2026%40346.534`); where `@` is forbidden use `-Form Restricted`
(`2026emt346.534`). Keep machine logs on ISO 8601 and add the stamp as an extra field.

## The tray clock (`EmtTray`)

A WinForms notification-area icon that shows the current millidays (three digits) beside the
Windows clock. Hover for the full stamp; left-click copies the stamp; right-click for copy
options, precision (3 or 5 digits), "Set clock...", and "Start with Windows".

"Set clock..." validates what you type, shows the UTC and local equivalent, then starts
`EmtTray.exe --set <stamp> --quiet` with the `runas` verb, which is what raises the UAC prompt.
The tray process itself never runs elevated. From a terminal:

    EmtTray.exe --set 2026@346.534 --dry-run     # says exactly what SetSystemTime would be given
    EmtTray.exe --set 2026@346.534               # exit 0 set, 3 bad stamp, 4 not elevated, 5 other failure

Build (needs the .NET 8 SDK; on Windows no extra workload):

    dotnet publish os\windows\EmtTray -c Release -r win-x64 --self-contained false

Requires the .NET 8 Desktop Runtime to run. Undo: untick "Start with Windows" (it is one value,
`EarthMetricTime`, under `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`), exit, delete the folder.

`EmtCore.cs` is the app's whole EMT implementation in one self-contained file, intended to be
replaced by the project's .NET library. `ClockPlan.cs` is the pure "what would be set" logic.

## Tests

    os/windows/tests/run-tests.sh           # Pester, in the mcr.microsoft.com/powershell image
    os/windows/dotnet-in-docker.sh test     # EmtCore.cs + ClockPlan.cs against the vectors
    os/windows/dotnet-in-docker.sh tray     # compile EmtTray.exe for win-x64
