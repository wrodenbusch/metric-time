# Batch-protocol driver (see PROTOCOL.md) for the PowerShell module in os/windows/EarthMetricTime.
# Calls the exported cmdlets only. plusyears composes two cmdlets the way the module documents
# ("an EMT string is accepted wherever an instant is"): ConvertTo-EmtStamp -Precision 18, which is
# exact for nanosecond instants, piped into Add-EmtWeekYear.
param([string]$ModulePath)
$ErrorActionPreference = 'Stop'
Import-Module $ModulePath
$inv = [System.Globalization.CultureInfo]::InvariantCulture
$forms = @{ stamp = 'Stamp'; date = 'Date'; restricted = 'Restricted'; url = 'Url'; short = 'Short'; time = 'Time'; clock = 'Clock'; mjd = 'Mjd' }
function Big([string]$s) { [System.Numerics.BigInteger]::Parse($s, [System.Globalization.NumberStyles]::AllowLeadingSign, $inv) }
function S($v) { if ($v -is [bool]) { if ($v) { '1' } else { '0' } } else { ([System.Numerics.BigInteger]$v).ToString($inv) } }

$in = [System.IO.StreamReader]::new([Console]::OpenStandardInput(), [System.Text.UTF8Encoding]::new($false))
$out = [System.IO.StreamWriter]::new([Console]::OpenStandardOutput(), [System.Text.UTF8Encoding]::new($false))
$out.NewLine = "`n"
while ($null -ne ($line = $in.ReadLine())) {
    $f = $line.Split("`t")
    try {
        $a = switch -CaseSensitive ($f[0]) {
            'format' {
                $form = $forms[$f[1]]
                if ($null -eq $form) { throw 'bad form' }
                if ($form -eq 'Date') { ConvertTo-EmtStamp -UnixNanoseconds (Big $f[3]) -Form Date }
                else { ConvertTo-EmtStamp -UnixNanoseconds (Big $f[3]) -Form $form -Precision ([int](Big $f[2])) }
            }
            'parse' { S (ConvertFrom-EmtStamp -Stamp $f[1] -AsUnixNanoseconds) }
            'parseurl' { S (ConvertFrom-EmtStamp -Stamp $f[1] -Url -AsUnixNanoseconds) }
            'time' { S (ConvertFrom-EmtTime -Time $f[1] -AsNanoseconds) }
            'fields' {
                $d = Get-EmtDate -UnixNanoseconds (Big $f[1])
                (S $d.WeekYear), (S $d.Day), (S $d.NsOfDay), (S $d.Weekday), (S $d.Week), (S $d.Quarter), (S $d.LeapWeek), (S $d.LongYear), (S $d.MjdDay) -join ' '
            }
            'duration' { Format-EmtDuration -Nanoseconds (Big $f[3]) -Unit $f[1] -Precision ([int](Big $f[2])) }
            'parseduration' {
                $ns = [System.Numerics.BigInteger](ConvertFrom-EmtDuration -Duration $f[1] -AsNanoseconds)
                if ($ns -lt [long]::MinValue -or $ns -gt [long]::MaxValue) { 'ERR' } else { S $ns }
            }
            'spoken' { Get-EmtSpokenTime -Millidays ([int](Big $f[1])) }
            'plusyears' {
                $stamp = ConvertTo-EmtStamp -UnixNanoseconds (Big $f[1]) -Precision 18
                $strict = switch ($f[3]) { 'clamp' { $false } 'error' { $true } default { throw 'bad mode' } }
                S ($stamp | Add-EmtWeekYear -Years (Big $f[2]) -Strict:$strict).UnixNanoseconds
            }
            'yearinfo' { $w = Get-EmtWeekYear -WeekYear (Big $f[1]); (S $w.StartUnixDay) + ' ' + (S $w.Length) }
            'fromfields' { 'UNSUPPORTED' }
            default { throw 'bad request' }
        }
        if ($null -eq $a -or @($a).Count -ne 1) { $a = 'ERR' }
    } catch { $a = 'ERR' }
    $out.WriteLine([string]$a)
}
$out.Flush()
