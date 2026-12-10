# os/windows/STATUS.md step 6, the parts that need a NON-elevated process: Set-EmtDate must fail
# with a privilege error and change nothing, and EmtTray.exe --set must exit 4. CI runners are
# always elevated, so the child is started with a Basic User token (runas /trustlevel:0x20000),
# which drops the Administrators group and SeSystemtimePrivilege. Nothing here can change the clock
# when it works as intended; the script checks that too.
param([string]$TrayExe = '', [string]$Child = '', [string]$Out = '')
$ErrorActionPreference = 'Stop'
$module = Join-Path $PSScriptRoot '..\EarthMetricTime'

if ($Child) {
    # ---- runs inside the restricted process; writes its findings to $Out ----
    $r = [ordered]@{}
    $r.privileges = (whoami /priv | Select-String 'SeSystemtimePrivilege' | ForEach-Object { "$_".Trim() }) -join '; '
    if (-not $r.privileges) { $r.privileges = 'SeSystemtimePrivilege not in token' }
    $r.admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    Import-Module $module -Force
    try {
        $p = Set-EmtDate (ConvertTo-EmtStamp (Get-Date) -Precision 5) -Confirm:$false
        $r.setEmtDate = "no error; Applied=$($p.Applied)"
    } catch { $r.setEmtDate = "error: $($_.Exception.Message)" }
    if ($TrayExe) {
        $stamp = ConvertTo-EmtStamp (Get-Date) -Precision 5
        $r.trayExit = (Start-Process $TrayExe -ArgumentList '--set', $stamp, '--quiet' -Wait -PassThru).ExitCode
    }
    ($r.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) | Set-Content -Path $Out -Encoding utf8
    exit 0
}

$script:fail = 0
function Ok($m) { Write-Host "ok   $m" }
function Bad($m) { Write-Host "FAIL $m"; $script:fail++ }
$out = Join-Path $env:TEMP 'emt-unpriv.txt'
Remove-Item $out -ErrorAction SilentlyContinue
$t0 = [DateTimeOffset]::UtcNow; $sw = [Diagnostics.Stopwatch]::StartNew()
$pwsh = (Get-Process -Id $PID).Path
$cmd = "`"$pwsh`" -NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Child 1 -Out `"$out`" -TrayExe `"$TrayExe`""
Write-Host "runas /trustlevel:0x20000 $cmd"
runas /trustlevel:0x20000 $cmd
for ($i = 0; $i -lt 90 -and -not (Test-Path $out); $i++) { Start-Sleep -Seconds 1 }
Start-Sleep -Milliseconds 500
$drift = ([DateTimeOffset]::UtcNow - ($t0 + $sw.Elapsed)).TotalSeconds
if (-not (Test-Path $out)) { Bad 'the restricted child wrote nothing within 90 s'; exit $script:fail }
$res = @{}
Get-Content $out | ForEach-Object { $k, $v = $_ -split '=', 2; $res[$k] = $v; Write-Host "   $_" }
if ($res.admin -eq 'False') { Ok 'the child is not an administrator' } else { Bad "the child is an administrator ($($res.admin)): the test proves nothing" }
if ($res.setEmtDate -like 'error:*') { Ok "Set-EmtDate without privilege fails: $($res.setEmtDate)" } else { Bad "Set-EmtDate without privilege: $($res.setEmtDate)" }
if ($TrayExe) { if ($res.trayExit -eq '4') { Ok 'EmtTray --set --quiet without privilege: exit 4' } else { Bad "EmtTray --set --quiet without privilege: exit $($res.trayExit), expected 4" } }
if ([Math]::Abs($drift) -lt 0.5) { Ok ("the clock did not move ({0:N3} s against a stopwatch)" -f $drift) } else { Bad "the clock moved by $drift s" }
Write-Host ''
if ($script:fail -eq 0) { Write-Host 'unprivileged paths: all passed' } else { Write-Host "unprivileged paths: $($script:fail) FAILED" }
exit $script:fail
