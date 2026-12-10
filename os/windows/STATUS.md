# STATUS: os/windows

**UNTESTED ON WINDOWS.** No Windows machine was available. Everything below marked "verified" was
run on Linux in official Docker images on 2026-12-10; everything marked UNTESTED has never executed.

Licence: none chosen by the project owner. No LICENSE file; the module manifest has no `LicenseUri`
and its `Copyright` says so; the `.csproj` has no licence expression.

## Verified here

### PowerShell module logic (PowerShell 7.4.2 on Linux, Pester 6.3.0)

Command (from the repository root; the repository is mounted read-only; Pester is not in the image,
so `Invoke-Tests.ps1` downloads it from the PowerShell Gallery into a temporary directory inside
the container):

    docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD":/w:ro -w /w \
        mcr.microsoft.com/powershell:latest \
        pwsh -NoLogo -NoProfile -File os/windows/tests/Invoke-Tests.ps1
    # or: os/windows/tests/run-tests.sh

Result: **32 tests, 32 passed, 0 failed, 0 skipped** (about 2 minutes). The suite reads the full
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

Also verified on Linux: `Set-EmtDate -WhatIf` (prints the target, returns the plan, and never
reaches `Set-Date`, which is mocked to throw in the tests); a time alone resolving to the current
UTC day; the prompt functions (enable, double-enable, restore); `ConvertTo-EmtTriggerTime`
(UTC time of day, round-up to the second, next occurrence, EMT weekday); the no-bare-`Year` rule
on every exported command; `New-EmtScheduledTaskTrigger` failing cleanly off Windows.

### C# core of the tray app (.NET SDK 8.0.428 on Linux)

    os/windows/dotnet-in-docker.sh test

which runs, in `mcr.microsoft.com/dotnet/sdk:8.0` as the calling user with the repository mounted
read-only, `dotnet build os/windows/EmtCoreTest` then the test program on `vectors/vectors.json`.
Result: **198 079 checks, 0 failures**: instants 6 576 (every field, 14 forms, 3 round trips each;
`DateTimeOffset` adapter on 6 209, 367 out of range skipped for that adapter only), parse_ok 29,
parse_bad 41, parse_url_ok 3, time_ok 9, time_bad 17, years 863, plus_years 9, durations 9, and
12 checks of `ClockPlan` (the text `--dry-run` prints, the SYSTEMTIME fields, rejection of bad input).

### Tray app compiles (cross-targeted, not run)

    os/windows/dotnet-in-docker.sh tray
    # = dotnet publish os/windows/EmtTray -c Release -r win-x64 --self-contained false

**Succeeded**: `net8.0-windows`, WinForms, `EnableWindowsTargeting=true`, 0 warnings with
warnings-as-errors, producing `EmtTray.exe` + `EmtTray.dll`. This proves the code type-checks
against the real WinForms and Win32 interop surface. It proves nothing about behaviour.

Docker note: run as an arbitrary uid, the SDK dies on a named mutex (`NuGet-Migrations`);
`dotnet-in-docker.sh` works around that by creating the first-run sentinel files itself.

## UNTESTED (never executed anywhere)

- The module under **Windows PowerShell 5.1** and under PowerShell 7 **on Windows**.
- `Set-EmtDate` without `-WhatIf`: the call to `Set-Date`, the elevation requirement, the
  interaction with the Windows Time service.
- `New-EmtScheduledTaskTrigger`: the `New-ScheduledTaskTrigger` call and the assignment of a UTC
  (`Z`) `StartBoundary` to the returned CIM object. In particular, for `-Weekday` it is **not
  confirmed** that Task Scheduler evaluates `DaysOfWeek` in UTC when the boundary is UTC; near
  midnight UTC a weekly task could land on the neighbouring day. Daily triggers have no such doubt.
- `Enable-EmtPrompt` together with other prompt customisers (oh-my-posh, posh-git).
- `EmtTray.exe` at run time, all of it: icon rendering and DPI, tooltip, menu, clipboard, the
  "Set clock..." dialog, the `runas`/UAC relaunch, `SetSystemTime`, the exit codes, console
  output via `AttachConsole`, the HKCU autostart toggle.

## For someone on Windows

    # 1. module tests (PowerShell 7; downloads Pester into %TEMP% if Pester 5+ is missing)
    pwsh -NoProfile -File os\windows\tests\Invoke-Tests.ps1
    # 2. the same under Windows PowerShell 5.1 (needs Pester 5: Install-Module Pester -Force -SkipPublisherCheck)
    powershell -NoProfile -File os\windows\tests\Invoke-Tests.ps1
    # 3. core tests and the tray build
    dotnet run --project os\windows\EmtCoreTest -- vectors\vectors.json
    dotnet publish os\windows\EmtTray -c Release -r win-x64 --self-contained false
    # 4. dry runs (safe)
    Import-Module .\os\windows\EarthMetricTime; Set-EmtDate 2026@346.534 -WhatIf
    .\EmtTray.exe --set 2026@346.534 --dry-run
    # 5. the permission path (safe): from a NON-elevated prompt, expect exit code 4 and no change
    .\EmtTray.exe --set 2026@346.534 --quiet; $LASTEXITCODE
    # 6. only on a machine whose clock you may change: Set-EmtDate / "Set clock..." for real,
    #    and New-EmtScheduledTaskTrigger 250emt | Format-List *  (check StartBoundary ends in Z)

## Known limits

- `ConvertFrom-EmtStamp` returns a `DateTimeOffset`, so it throws outside years 0001-9999 unless
  `-AsUnixNanoseconds` or `-AsFields` is used.
- .NET instants have 100 ns resolution; EMT nanoseconds below that are floored on the way out.
- `SetSystemTime` has millisecond resolution; the tray app floors to the millisecond.
  `Set-Date` is given the full `DateTime`.
- The module is not signed and not published to the PowerShell Gallery.
- SPEC 4.1 asks for tests that the project's own validators do not classify a stamp as an e-mail
  address. This directory contains no e-mail, URL or host validator, so there is nothing to assert
  beyond the stamps parsing as stamps.
