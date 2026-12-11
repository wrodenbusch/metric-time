# STATUS: os/windows

**Draft 7 (2026-12-11), Linux containers only so far:** the module and the tray app's C# core accept
`dd`/`cd` durations, expose the five units (`Get-EmtUnit`; `EmtCore.Centiday` etc.), write and read
durations in words (`ConvertTo-EmtDurationWords` / `ConvertFrom-EmtDurationWords`: "2 centi",
"2 centidays") and carry moons (`Moon`, `DayOfMoon`, `-Style Moon`: "moon 13, day 11, 2026").
Pester passed 57 of 57 under PowerShell 7 in the `mcr.microsoft.com/powershell` container and the
C# core 229 922 checks with 0 failures in the .NET 8 SDK container, both on every draft-7 vector
section (units, duration_units, duration_words, duration_words_ok, duration_words_bad, moons,
moons_bad) and the changed duration_ok/duration_bad; the tray app compiles. None of the draft-7
code has run on Windows or under Windows PowerShell 5.1 yet.

**Draft 6 (2026-12-10):** the module gained the 1-based labels on `Get-EmtDate`,
`ConvertTo-EmtWords`, `ConvertFrom-EmtWords`, `Get-EmtNthWeekday` and `Get-EmtNextQuarterly`, and
the tray app's tooltip and menu show "Thursday · week 50 · Q4" and "the 11th Thursday of Q4 2026".
On Linux the Pester suite passed 49 of 49 (PowerShell 7.4 in a container) and the C# core 226 682
checks, both including the words, words_bad, recur_quarter, recur_year and next_quarterly vectors;
the tray app compiles. On Windows (GitHub's `windows-2025-vs2026` runner, image 20261207.335, run
48656227409) Pester passed 48 with 1 skipped under PowerShell 7.6 and again under Windows
PowerShell 5.1, the C# core 226 682 checks with 0 failures, and the running tray app's tooltip read
`2026@346.917  Thursday · week 50 · Q4`; the real clock set and the scheduled-task steps passed.
The details in the next paragraph are from the draft-5 runs (then the tooltip read
`2026@346.672  (week 49, weekday 3)`, with the 0-based week).

**Ran on Windows** (GitHub's hosted `windows-2025-vs2026` runner, Windows Server 2025 build
26100, images 20261129.326 and 20261207.335, on 2026-12-10). The PowerShell module passed its Pester suite under
PowerShell 7.6 and under Windows PowerShell 5.1 (39 passed, 1 skipped by design, each), the tray
app's C# core passed 212 686 checks, the tray app started and created its notification icon,
**`Set-EmtDate` really set the system clock** from a stamp, as did the tray app's own
elevated `--set` path, and both were read back with `Get-EmtDate` and `Get-Date` and restored;
from a non-administrator token both refuse cleanly and change nothing.
Weekly Task Scheduler triggers were wrong (Task Scheduler takes the day of week in local time)
and are fixed. Never done: the tray app's menu, dialog, icon rendering and UAC prompt by a person
at a screen, and anything on Windows 10/11 desktop editions or on ARM64.

Licence: MIT OR Apache-2.0 (`LICENSE-MIT`, `LICENSE-APACHE` in this directory). The module
manifest's `Copyright` names it and `PrivateData.PSData.LicenseUri` points at the MIT text in the
public repository; the tray app's `.csproj` has `PackageLicenseExpression` `MIT OR Apache-2.0`.

## Ran on Windows (GitHub-hosted runner, workflow `.github/workflows/os.yml`, job "Windows")

Machine: `windows-2025-vs2026` image 20261129.326: Windows Server 2025 Datacenter 10.0.26100,
PowerShell 7.6.10, Windows PowerShell 5.1.26100, .NET SDK 11.0.100 (Desktop Runtime 8.0.34
present), Pester 5.9.0 and 3.4.0 preinstalled, time zone UTC, elevated. The steps of "To build
and test on Windows" below, as automated by the workflow and `ci/*.ps1`:

| Step | Result |
|---|---|
| 2. Pester, PowerShell 7.6 | **passed 39, failed 0, skipped 1** (the off-Windows refusal test), all `vectors:` counts as listed, 78 s |
| 3. Pester, Windows PowerShell 5.1 | **passed 39, failed 0, skipped 1**; the `JavaScriptSerializer` loading branch works; 583 s (5.1 is about 7 times slower) |
| 4. C# core | **212 686 checks, 0 failures** |
| 5. tray app build | `dotnet publish` (SDK 11, `net8.0-windows`) succeeded with warnings as errors |
| 6. tray command line | `--dry-run` exit 0 and the documented SYSTEMTIME text (readable through `-RedirectStandardOutput`); bad stamp exit 3; unknown option exit 2. exit 4 without privilege: see the next row |
| 6. without privilege (`ci/unprivileged.ps1`) | a child started with a Basic User token (`runas /trustlevel:0x20000`: not an administrator, no `SeSystemtimePrivilege`): `Set-EmtDate` fails with "A required privilege is not held by the client.", `EmtTray.exe --set <stamp> --quiet` exits 4, and the clock did not move (0.002 s against a stopwatch) |
| 6. tray started | still running after 8 s, 46 MB, responding; its diagnostic line (`EMT_TRAY_DIAG`): notification icon visible, tooltip `2026@346.672  (week 49, weekday 3)`, 11 menu items |
| 6. module by hand | `Get-EmtDate`, `ConvertTo-EmtStamp`, `ConvertFrom-EmtDuration 62.5md` = `01:30:00`, `Get-EmtSpokenTime`, `Set-EmtDate -WhatIf` (Applied False) |
| 7-8. **real clock set** (`ci/clock-set.ps1`) | `w32time` stopped; `-WhatIf` moved nothing; `Set-EmtDate <stamp one milliday ahead>` returned Applied True, `Get-EmtDate` read the target back 5 ms after it, the step measured against a monotonic stopwatch was 86.03 s; it held for 5 s; a time alone stepped another 85.66 s; `EmtTray.exe --set <stamp> --quiet` (`SetSystemTime`) exit 0, stepped 86.25 s; restored with `Set-Date` from the stopwatch to within 2 ms; `w32time` restarted |
| 9. Task Scheduler | daily trigger: `StartBoundary` `...T06:00:00Z`, `NextRunTime` = 250emt; weekly EMT weekday 0 from the Pacific zone (100emt) and from Tokyo (900emt): both run on EMT weekday 0 at the right time **after the fix below**; a real task fired 0.7 s from its requested instant (Task Scheduler works in whole seconds). The same trigger built under 5.1 |
| 10. prompt | `Enable-EmtPrompt` gives `[@346.nnn] PS ...>`, `Disable-EmtPrompt` restores the previous prompt exactly |
| libemt | MSVC 19.52 and MinGW gcc 15.2 via CMake, `ctest` 3/3 each (see `libs/c/STATUS.md`) |
| `emt` (the POSIX tool) | built and its suite ran under MSYS2 (139 passed, 0 failed, 3 skipped); it is not built with MSVC: it uses `getopt_long`, `fork`/`exec`, `poll` and `clock_settime`, and on Windows the module and tray app are the native tools |

Found by running, and fixed:

- **The tray app did not start at all**: "the application has failed to start because its
  side-by-side configuration is incorrect". `app.manifest` had `--` inside an XML comment, which
  is not well-formed XML; the compiler embedded it without complaint and Windows refused it.
- **Weekly triggers ran on the wrong day** away from UTC: Task Scheduler applies `DaysOfWeek` to
  the LOCAL date of the trigger instant even when `StartBoundary` is in UTC. EMT weekday 0 at
  100emt from the Pacific zone ran on EMT weekday 1. `New-EmtScheduledTaskTrigger -Weekday` now
  passes the local weekday of the next run. If daylight saving later moves that instant across
  local midnight, re-create the trigger.

Observed on both runs: right after the restore, restarting Windows Time let its Hyper-V
provider ("VM IC Time Synchronization Provider") move the clock back by exactly the size of the
test's first step (about 86 s), apparently from a stale sample, while `w32tm /resync /force`
answered "no time data was available". Thirty seconds later the provider had put the clock back
to within 1 ms of true time. A physical machine syncing from the internet does not use this
provider.

## Verified on Linux before any Windows machine was available

### PowerShell module logic (PowerShell 7.4.2 on Linux, Pester 6.3.0)

Command (from the repository root; the repository is mounted read-only; Pester is not in the image,
so `Invoke-Tests.ps1` downloads it from the PowerShell Gallery into a temporary directory inside
the container):

    docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD":/w:ro -w /w \
        mcr.microsoft.com/powershell:latest \
        pwsh -NoLogo -NoProfile -File os/windows/tests/Invoke-Tests.ps1
    # or: os/windows/tests/run-tests.sh

Result: **49 tests, 49 passed, 0 failed, 0 skipped** (about 3 minutes, draft 6). The suite reads the full
`vectors/vectors.json`:

| Vector set | Rows | What is checked |
|---|---|---|
| `instants` | 6 576 of 6 576 | all 9 fields through the `[bigint]` nanosecond path; all 14 written forms (92 064 strings); 26 304 parse-back round trips |
| `instants`, `DateTimeOffset`/`DateTime` adapters | 6 209 | rows inside years 0001-9999, at 100 ns resolution. **367 rows are outside the range of .NET's instant types and are skipped for the adapters only** (they pass through the bigint path above) |
| `parse_ok` | 29 | |
| `parse_bad` | 41 | all rejected |
| `parse_url_ok` | 3 | |
| `time_ok` | 9 | |
| `time_bad` | 17 | all rejected |
| `years` | 863 | start day and length |
| `plus_years` | 9 | clamp mode and `-Strict` |
| `durations` | 9 | 5 forms each |
| `roundtrip` | 407 | `stamp12/14/18` and `mjd12/14/18` parse to `parsed12/14/18` (the earliest instant in the interval; 14 and 18 digits give `unix_ns` back exactly); `time18` parses to the nanoseconds of the day; formatting `unix_ns` gives each string; `format(parse(s), p) = s` |
| `duration_ok` | 17 | `ConvertFrom-EmtDuration -AsNanoseconds`, including the micro sign and a value beyond `TimeSpan` |
| `duration_bad` | 20 | all rejected |
| `duration_roundtrip` | 200 | `d18`, `d14`, `md15`, `ud12` format from `ns` and parse back to `ns` exactly; `d6` parses to `parsed_d6`; `format(parse(s)) = s` |
| `spoken` | 1 000 | `Get-EmtSpokenTime -Millidays` |
| `instants`, labels | 6 576 | `IsoWeek`, `IsoWeekday`, `QuarterNumber`, `WeekOfQuarter` agree with the 0-based fields (`$null` in the leap week) |
| `words` | 377 | all six `ConvertTo-EmtWords` styles; every form but the display line read back by `ConvertFrom-EmtWords` to the same day (and Autumn for Fall); the labels |
| `words_bad` | 17 | all rejected with `FormatException` |
| `recur_quarter`, `recur_year` | 60 + 25 | `Get-EmtNthWeekday` |
| `next_quarterly` | 60 | `Get-EmtNextQuarterly`, after an 18-digit stamp of the vector instant (exact) |

Also verified on Linux: `ConvertFrom-EmtDuration` as a `TimeSpan` (truncated toward zero, range
error beyond `TimeSpan`); `Get-EmtSpokenTime` on an instant, a time alone and now;
`Set-EmtDate -WhatIf` (prints the target, returns the plan, and never
reaches `Set-Date`, which is mocked to throw in the tests); a time alone resolving to the current
UTC day; the prompt functions (enable, double-enable, restore); `ConvertTo-EmtTriggerTime`
(UTC time of day, round-up to the second, next occurrence, EMT weekday); the no-bare-`Year` rule
on every exported command; `New-EmtScheduledTaskTrigger` failing cleanly off Windows.

### C# core of the tray app (.NET SDK 8.0.428 on Linux)

    os/windows/dotnet-in-docker.sh test

which runs, in `mcr.microsoft.com/dotnet/sdk:8.0` as the calling user with the repository mounted
read-only, `dotnet build os/windows/EmtCoreTest` then the test program on `vectors/vectors.json`.
Result: **226 682 checks, 0 failures** (draft 6): instants 6 576 (every field, 14 forms, 3 round trips each;
`DateTimeOffset` adapter on 6 209, 367 out of range skipped for that adapter only), parse_ok 29,
parse_bad 41, parse_url_ok 3, time_ok 9, time_bad 17, years 863, plus_years 9, durations 9,
roundtrip 407, duration_ok 17, duration_bad 20, duration_roundtrip 200, spoken 1 000, the 1-based
labels on all 6 576 instants, words 377 (six styles, through the instant too, read back), words_bad 17,
recur_quarter 60, recur_year 25, next_quarterly 60, and 12 checks of `ClockPlan` (the text `--dry-run` prints, the SYSTEMTIME fields, rejection of bad input).

### Tray app compiles (cross-targeted, not run)

    os/windows/dotnet-in-docker.sh tray
    # = dotnet publish os/windows/EmtTray -c Release -r win-x64 --self-contained false

**Succeeded** (re-run after the draft-5 changes to `EmtCore.cs`): `net8.0-windows`, WinForms, `EnableWindowsTargeting=true`, 0 warnings with
warnings-as-errors, producing `EmtTray.exe` + `EmtTray.dll`. This proves the code type-checks
against the real WinForms and Win32 interop surface. It proves nothing about behaviour.

Docker note: run as an arbitrary uid, the SDK dies on a named mutex (`NuGet-Migrations`);
`dotnet-in-docker.sh` works around that by creating the first-run sentinel files itself.

## Never executed

- The tray app driven by a person: icon legibility and DPI scaling, the right-click menu, the
  clipboard items, the "Set clock..." dialog, the UAC prompt and its "No" path (exit 4 itself was seen from a Basic User token), the balloons,
  the "Start with Windows" registry toggle.
- `Enable-EmtPrompt` together with oh-my-posh or posh-git.
- Windows 10/11 desktop editions, ARM64, and a machine that syncs time from the internet rather
  than from a Hyper-V host.

## To build and test on Windows

Followed, automated, on GitHub's Windows Server 2025 runner (results above); the steps that need a
person at a screen (the tray menu and dialog, UAC) have still never been followed.
Run everything from the repository root unless a step says otherwise. Steps 1-6 change nothing on
the machine. Steps 7-9 change the system clock or register a scheduled task and say how to undo it.

### Prerequisites

| Need | Version | Get it / check it |
|---|---|---|
| Windows | 10 or 11, x64 | |
| PowerShell 7 | 7.4 or later | `winget install Microsoft.PowerShell`; check `pwsh -v` |
| Windows PowerShell | 5.1 (built in) | check `powershell -c $PSVersionTable.PSVersion` |
| Pester | 5.5.0 or later (5.9.0 on the Windows runner, 6.3.0 on Linux) | `Invoke-Tests.ps1` downloads it to `%TEMP%\emt-psmodules` by itself if no Pester 5+ is installed. Windows ships Pester 3.4, which does not count. To install it properly instead: `Install-Module Pester -MinimumVersion 5.5.0 -Force -SkipPublisherCheck -Scope CurrentUser` (once in `pwsh`, once in `powershell`) |
| .NET SDK | 8.0 or later (the CI runner built with 11.0.100) | `winget install Microsoft.DotNet.SDK.8`; check `dotnet --version`. Running the tray needs the .NET 8 Desktop Runtime |
| git | any | `winget install Git.Git` |

If scripts are blocked: `Set-ExecutionPolicy -Scope Process Bypass` in that window.

### 1. Clone

    git clone <repository url> emt
    cd emt
    git checkout os-hooks        # until the branch is merged

### 2. Module tests, PowerShell 7

    pwsh -NoProfile -File os\windows\tests\Invoke-Tests.ps1; $LASTEXITCODE

Expected last line: `Pester <version>: passed 48, failed 0, skipped 1, total 49`, exit code 0, in a
few minutes. The one skip is "New-EmtScheduledTaskTrigger refuses cleanly where Task Scheduler does
not exist", which only applies off Windows. Lines beginning `vectors:` must show 6576, 92064, 26304,
6209, 367, 29, 41, 3, 9, 17, 863, 9, 9, 407, 17, 20, 200, 1000, 377, 17, 85, 60.

### 3. Module tests, Windows PowerShell 5.1

    powershell -NoProfile -ExecutionPolicy Bypass -File os\windows\tests\Invoke-Tests.ps1; $LASTEXITCODE

Same expected line (seen on Windows Server 2025; it takes about ten minutes under 5.1). Background: 5.1's `ConvertFrom-Json` refuses input over 2 MB and the vector file is about
4 MB, so under 5.1 the tests load it with `JavaScriptSerializer` instead (a branch in `BeforeAll`
that ran fine on the runner). If the failures are all in loading or reading the vectors, that branch is
the suspect, not the module: check the module by hand with
`Import-Module .\os\windows\EarthMetricTime; ConvertFrom-EmtStamp 2026@346.534 -AsUnixNanoseconds`
(expected `1796906937600000000`). Other possible trouble: `[bigint]` comparisons and the tests' use
of `$IsWindows` (undefined in 5.1). Report the first failing test name and message verbatim.

### 4. C# core tests

    dotnet run --project os\windows\EmtCoreTest -- vectors\vectors.json; $LASTEXITCODE

Expected: a list ending `next_quarterly 60`, `clock plan checks 12`, then `226682 checks, 0 failures`,
exit code 0.

### 5. Build the tray app

    dotnet publish os\windows\EmtTray -c Release -r win-x64 --self-contained false
    $exe = Resolve-Path os\windows\EmtTray\bin\Release\net8.0-windows\win-x64\publish\EmtTray.exe

Expected: `0 Warning(s)`, `0 Error(s)`. It needs the .NET 8 Desktop Runtime to run, which the SDK
includes.

### 6. Dry runs and the permission path (safe: nothing changes)

In a normal, NON-elevated PowerShell 7 window:

    Import-Module .\os\windows\EarthMetricTime -Force
    Get-EmtDate                                   # fields of now; WeekYear, Day, ...
    ConvertTo-EmtStamp (Get-Date) -Precision 3    # e.g. 2026@346.534
    ConvertFrom-EmtDuration 62.5md                # 01:30:00
    Get-EmtSpokenTime -Millidays 534              # five thirty-four E M T
    Set-EmtDate 2026@346.534 -WhatIf

Expected from the last one: a line `What if: Performing the operation "set the system clock to
2026@346.53400 = 2026-12-10T12:48:57.6000000 UTC (local ...)" on target "system clock".` and an
object whose `Applied` is `False`. Compare `Get-Date` before and after: unchanged.

    Set-EmtDate (ConvertTo-EmtStamp (Get-Date) -Precision 5) -Confirm:$false

Not elevated, this must fail with an error from `Set-Date` about a privilege not held, and change
nothing. (The target is the present time, so even if it unexpectedly succeeds the step is under a
second.) Record the exact error text.

The tray executable is a GUI program, so start it with `Start-Process` to get its exit code:

    (Start-Process $exe -ArgumentList '--set','2026@346.534','--dry-run' -Wait -PassThru).ExitCode   # 0
    & $exe --set 2026@346.534 --dry-run | Out-Host      # may print the plan to this console
    (Start-Process $exe -ArgumentList '--set','2026@346.534','--quiet' -Wait -PassThru).ExitCode     # 4
    (Start-Process $exe -ArgumentList '--set','2025@364','--quiet' -Wait -PassThru).ExitCode         # 3
    (Start-Process $exe -ArgumentList '--bogus','--quiet' -Wait -PassThru).ExitCode                  # 2

Exit codes: 0 ok, 2 usage, 3 bad stamp, 4 permission (not elevated), 5 the system call failed.
The dry-run text should read `system clock <- 2026@346.53400 = 2026-12-10T12:48:57.600Z
(SetSystemTime wYear=2026 wMonth=12 wDayOfWeek=4 wDay=10 wHour=12 wMinute=48 wSecond=57
wMilliseconds=600)`. Without `--quiet` the same text appears in a message box.

Then the tray itself: `Start-Process $exe`. Observe and report:

- an icon appears in the notification area (possibly under the `^` overflow) showing the
  milliday digits; its tooltip is the stamp; does it stay legible at 100 % and 150 % scaling;
- the reading changes every 86.4 s at 3 digits;
- right-click: a disabled header line, "Copy stamp", "Copy time alone", "Copy ISO 8601 and stamp",
  "Precision" (3 or 5 digits), "Set clock...", "Start with Windows", "Exit";
- each Copy item puts the expected text on the clipboard (`Get-Clipboard`);
- "Start with Windows" toggles a value under
  `HKCU:\Software\Microsoft\Windows\CurrentVersion\Run` (check with `Get-ItemProperty`); untick it again;
- "Set clock...": type `garbage`: the OK button must stay disabled and the preview line must say
  why, with no UAC prompt; then type the present stamp, press OK, and **answer No to the UAC prompt**. Expected: a balloon
  saying it was cancelled at the administrator prompt and the clock was not changed. Do not answer Yes until step 8.

### 7. Before changing the clock for real

Only on a machine whose clock you are allowed to change, not joined to a domain, with nothing
running that minds (builds, sync clients, authenticator apps, open TLS sessions). In an ELEVATED
PowerShell 7 ("Run as administrator"):

    w32tm /query /status                 # note Source and Last Successful Sync Time
    $before = Get-Service w32time | Select-Object Status, StartType
    Stop-Service w32time                 # or Settings > Time & language > Date & time > "Set time automatically" Off

### 8. Set the clock for real, then put it back

Still elevated. Step forward by one milliday (86.4 s), which is easy to see and harmless:

    Import-Module .\os\windows\EarthMetricTime -Force
    $t0 = [DateTimeOffset]::UtcNow
    $target = ConvertTo-EmtStamp -UnixNanoseconds ((Get-EmtDate).UnixNanoseconds + 86400000000) -Precision 5
    $plan = Set-EmtDate $target -Confirm:$false
    $plan.Applied                        # True
    ([DateTimeOffset]::UtcNow - $t0).TotalSeconds      # about 86
    ConvertTo-EmtStamp (Get-Date) -Precision 5         # about $target

Then the tray path: start `$exe` (not elevated), "Set clock...", enter a time alone one milliday
ahead of the icon's reading (for example `535emt` when it shows 534), accept, and this time answer
**Yes** to UAC. Expected: the reading jumps; a balloon confirms. Also
`(Start-Process $exe -ArgumentList '--set','<stamp>','--quiet' -Verb RunAs -Wait -PassThru).ExitCode` should be 0.

Restore, elevated:

    Start-Service w32time
    w32tm /resync /force                 # "The command completed successfully."
    w32tm /query /status                 # Last Successful Sync Time is now
    if ($before.Status -ne 'Running') { Stop-Service w32time }   # leave the service as it was found

If `w32tm /resync` reports that no time data was available, turn "Set time automatically" off and on
in Settings, or press "Sync now" there. Confirm with a phone or `https://time.is` that the clock is
right before finishing.

### 9. Task Scheduler

Any PowerShell on Windows; registering a task for the current user needs no elevation.

    Import-Module .\os\windows\EarthMetricTime -Force
    $t = New-EmtScheduledTaskTrigger 250emt
    $t | Format-List *                   # StartBoundary must end in Z and read ...T06:00:00Z
    $a = New-ScheduledTaskAction -Execute 'cmd.exe' -Argument '/c echo %DATE% %TIME% >> %TEMP%\emt-task.txt'
    Register-ScheduledTask -TaskName 'EMT test daily' -Trigger $t -Action $a | Out-Null
    $next = (Get-ScheduledTaskInfo -TaskName 'EMT test daily').NextRunTime
    ConvertTo-EmtStamp $next -Precision 3          # must end in .250
    (Get-ScheduledTask 'EMT test daily').Triggers[0].StartBoundary     # still ends in Z?
    Unregister-ScheduledTask -TaskName 'EMT test daily' -Confirm:$false

**Weekly triggers.** Task Scheduler evaluates `DaysOfWeek` on the LOCAL date (answered on the
runner; the helper now passes the local weekday). To see it, pick an EMT time whose
UTC date differs from the local date: west of Greenwich (the Americas) use `100emt` (02:24 UTC, the
previous evening locally); east of Greenwich use `900emt` (21:36 UTC, the next morning locally for
UTC+3 and beyond). If the machine is on UTC, change its time zone for this test or the test shows
nothing. Then:

    $t = New-EmtScheduledTaskTrigger 100emt -Weekday 0          # EMT weekday 0 = Monday, in UTC
    $t | Format-List *                                          # note DaysOfWeek and StartBoundary
    Register-ScheduledTask -TaskName 'EMT test weekly' -Trigger $t -Action $a | Out-Null
    $next = (Get-ScheduledTaskInfo -TaskName 'EMT test weekly').NextRunTime
    $next; $next.ToUniversalTime()
    (Get-EmtDate $next).Weekday                                  # 0
    ConvertTo-EmtStamp $next -Form Time                          # 100emt
    Unregister-ScheduledTask -TaskName 'EMT test weekly' -Confirm:$false

`$t.DaysOfWeek` names the local weekday (Sunday for this example in the Americas). If `Weekday`
is not 0, report it with the time zone. To see a task actually fire, register a daily one for two millidays ahead
(`New-EmtScheduledTaskTrigger (ConvertTo-EmtStamp -UnixNanoseconds ((Get-EmtDate).UnixNanoseconds + 172800000000) -Form Time)`),
wait three minutes, and look at `%TEMP%\emt-task.txt`.

### 10. Prompt

    Enable-EmtPrompt; ''        # the prompt becomes  [@346.534] PS C:\...>
    Disable-EmtPrompt           # and goes back

Try it once more with oh-my-posh or posh-git loaded, if either is installed.

### What to report back

1. Windows edition and build (`winver`), `pwsh -v`, `$PSVersionTable.PSVersion` of 5.1, `dotnet --version`, Pester version, time zone.
2. The final `Pester ...: passed N, failed N, skipped N` line for step 2 and for step 3, and every failing test name with its message.
3. The last line of step 4.
4. Warnings and errors of step 5, if any.
5. For step 6: the `-WhatIf` line, the non-elevated `Set-Date` error text, the five exit codes, and each tray observation as yes/no with a note.
6. For step 8: `$plan.Applied`, the measured step in seconds, whether the UAC route worked, and that the clock was restored and verified.
7. For step 9: both `StartBoundary` values, `NextRunTime`, and the weekly `Weekday` result with the machine's time zone.
8. Anything that did not behave as this section says.

## Known limits

- `ConvertFrom-EmtDuration` returns a `TimeSpan` (100 ns ticks, truncated toward zero) and throws
  beyond its range (about 29 000 years) unless `-AsNanoseconds` is used.
- Speech is text only (`Get-EmtSpokenTime`, `EmtCore.Spoken`); nothing calls a speech synthesiser,
  and the tray app has no menu item for it.

- `ConvertFrom-EmtStamp` returns a `DateTimeOffset`, so it throws outside years 0001-9999 unless
  `-AsUnixNanoseconds` or `-AsFields` is used.
- .NET instants have 100 ns resolution; EMT nanoseconds below that are floored on the way out.
- `SetSystemTime` has millisecond resolution; the tray app floors to the millisecond.
  `Set-Date` is given the full `DateTime`.
- The module is not signed and not published to the PowerShell Gallery.
- SPEC 4.1 asks for tests that the project's own validators do not classify a stamp as an e-mail
  address. This directory contains no e-mail, URL or host validator, so there is nothing to assert
  beyond the stamps parsing as stamps.
