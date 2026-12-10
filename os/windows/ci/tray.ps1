# os/windows/STATUS.md steps 5 and 6 (the parts a machine can check): build the tray app,
# run its command-line paths, start it and see that it stays up with its icon created.
$ErrorActionPreference = 'Stop'
$script:fail = 0
function Ok($m) { Write-Host "ok   $m" }
function Bad($m) { Write-Host "FAIL $m"; $script:fail++ }
$root = Resolve-Path (Join-Path $PSScriptRoot '..\..\..')
Set-Location $root

dotnet --version
$log = dotnet publish os\windows\EmtTray -c Release -r win-x64 --self-contained false 2>&1 | Out-String
$log -split "`n" | Select-Object -Last 8 | Write-Host
$exe = Resolve-Path os\windows\EmtTray\bin\Release\net8.0-windows\win-x64\publish\EmtTray.exe
if ($LASTEXITCODE -eq 0 -and (Test-Path $exe)) { Ok "dotnet publish produced $exe" } else { Bad 'dotnet publish failed' }
if ($log -match 'warning ') { Write-Host '   note: the build printed warnings (see above)' }
"TRAY_EXE=$exe" | Out-File -FilePath $env:GITHUB_ENV -Append -Encoding utf8

function SxsEvents {
    # the loader's own explanation when Windows refuses to start the program
    Get-WinEvent -LogName Application -MaxEvents 30 -ErrorAction SilentlyContinue |
        Where-Object { $_.ProviderName -match 'SideBySide|Application Error|\.NET Runtime' } |
        Select-Object -First 3 | ForEach-Object { Write-Host "   event $($_.ProviderName) $($_.Id): $($_.Message)" }
}
function ExitOf([string[]]$a) {
    try { (Start-Process $exe -ArgumentList $a -Wait -PassThru).ExitCode } catch { Write-Host "   cannot start: $_"; SxsEvents; -1 }
}
$c = ExitOf @('--set', '2026@346.534', '--dry-run', '--quiet'); if ($c -eq 0) { Ok 'dry run: exit 0' } else { Bad "dry run: exit $c" }
$c = ExitOf @('--set', '2025@364', '--quiet');               if ($c -eq 3) { Ok 'a day that does not exist: exit 3' } else { Bad "bad stamp: exit $c" }
$c = ExitOf @('--bogus', '--quiet');                         if ($c -eq 2) { Ok 'unknown option: exit 2' } else { Bad "usage: exit $c" }
$out = Join-Path $env:TEMP 'emt-tray-dry.txt'
Start-Process $exe -ArgumentList '--set', '2026@346.534', '--dry-run', '--quiet' -Wait -RedirectStandardOutput $out
$text = (Get-Content $out -Raw -ErrorAction SilentlyContinue)
Write-Host "   dry-run text: $text"
if ($text -match '2026@346\.53400 = 2026-12-10T12:48:57\.600Z' -and $text -match 'wYear=2026 wMonth=12 wDayOfWeek=4 wDay=10 wHour=12 wMinute=48 wSecond=57 wMilliseconds=600') {
    Ok 'dry-run text names the exact SYSTEMTIME'
} else { Bad 'dry-run text is not as documented (or a GUI program''s output cannot be redirected this way)' }

Write-Host '== start the tray itself'
$diag = Join-Path $env:TEMP 'emt-tray-diag.txt'
Remove-Item $diag -ErrorAction SilentlyContinue
$env:EMT_TRAY_DIAG = $diag
$p = Start-Process $exe -PassThru
Start-Sleep -Seconds 8
$p.Refresh()
if (-not $p.HasExited) { Ok "EmtTray is still running after 8 s (pid $($p.Id), $([int]($p.WorkingSet64 / 1MB)) MB, responding=$($p.Responding))" } else { Bad "EmtTray exited by itself with code $($p.ExitCode)" }
$line = Get-Content $diag -Raw -ErrorAction SilentlyContinue
Write-Host "   diagnostic line: $line"
if ($line -match 'EmtTray up: icon visible=True tooltip="\d{4}@\d{3}\.\d+') { Ok 'the notification icon was created and its tooltip is a stamp' } else { Bad 'no diagnostic line, or not as expected' }
# the middle dot may arrive as one character or, read as ANSI, as two
if ($line -match 'tooltip="\d{4}@\d{3}\.\d+  [A-Z][a-z]+day .{1,2} (week ([1-9]|[1-4][0-9]|5[0-3]) .{1,2} Q[1-4]|leap week)"') { Ok 'the tooltip shows the 1-based labels (Thursday, week 50, Q4)' } else { Bad 'tooltip does not show the 1-based display line' }
if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
$env:EMT_TRAY_DIAG = $null

Write-Host ''
if ($script:fail -eq 0) { Write-Host 'tray app: all passed' } else { Write-Host "tray app: $($script:fail) FAILED" }
exit $script:fail
