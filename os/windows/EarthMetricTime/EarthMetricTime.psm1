# Earth Metric Time for PowerShell. A port of reference/emt_ref.py (SPEC.md 1.0 draft).
#
# Core rules, all enforced here:
#   * integers only ([bigint]); no [double] anywhere in the conversion path
#   * FLOOR division and FLOOR modulo (PowerShell and .NET truncate toward zero)
#   * fractions are truncated, never rounded
#   * the year number is the ISO week-numbering year and is always called WeekYear
#   * parsing is strict: ASCII digits only, whole string, case-sensitive

Set-StrictMode -Version 2.0

$script:Inv         = [System.Globalization.CultureInfo]::InvariantCulture
$script:NsPerDay    = [bigint]86400000000000
$script:MjdEpoch    = [bigint]40587
$script:EpochTicks  = [bigint]621355968000000000     # DateTime ticks at 1970-01-01T00:00:00Z
$script:MaxTicks    = [bigint]([DateTime]::MaxValue.Ticks)
$script:RxOpt       = [System.Text.RegularExpressions.RegexOptions]::CultureInvariant
# \z, not \Z: in .NET \Z also matches before a final newline. [0-9], not \d: \d matches any Unicode digit.
$script:RxStamp     = [regex]::new('\A(-?)([0-9]{4,})(@|emt)([0-9]{3})(?:\.([0-9]{1,18}))?\z', $script:RxOpt)
$script:RxMjd       = [regex]::new('\A(?:mjd|MJD ?)(-?)([0-9]+)(?:\.([0-9]{1,18}))?\z', $script:RxOpt)
$script:RxDuration  = [regex]::new("\A(-?)([0-9]+)(?:\.([0-9]{1,18}))?(d|dd|cd|md|ud|$([char]0xB5)d)\z", $script:RxOpt)
# Units of duration (SPEC section 3b): name, symbol, nanoseconds, units per day, formal and short names.
$script:Units       = @(
    @('DAY',      'd',  [bigint]86400000000000, 1,       'day',      'days',      'day',   'days'),
    @('DECIDAY',  'dd', [bigint]8640000000000,  10,      'deciday',  'decidays',  'deci',  'deci'),
    @('CENTIDAY', 'cd', [bigint]864000000000,   100,     'centiday', 'centidays', 'centi', 'centi'),
    @('MILLIDAY', 'md', [bigint]86400000000,    1000,    'milliday', 'millidays', 'milli', 'milli'),
    @('MICRODAY', 'ud', [bigint]86400000,       1000000, 'microday', 'microdays', 'micro', 'micro')
)
$script:RxDurWords  = [regex]::new('\A(-?[0-9]+(?:\.[0-9]{1,18})?) ([a-z]+)\z', $script:RxOpt)
$script:Ones        = 'zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen'.Split(' ')
$script:Tens        = '_ _ twenty thirty forty fifty sixty seventy eighty ninety'.Split(' ')
$script:RxTime      = [regex]::new('\A([0-9]{3})(?:\.([0-9]{1,15}))?(?:emt| EMT)\z', $script:RxOpt)
$script:SavedPrompt = $null
$script:WeekdayNames = 'Monday Tuesday Wednesday Thursday Friday Saturday Sunday'.Split(' ')
$script:Seasons     = 'Winter Spring Summer Fall'.Split(' ')
$script:Dot         = [string][char]0xB7     # MIDDLE DOT; the file stays ASCII for Windows PowerShell 5.1
$script:RxWY        = '(-?[0-9]{4,})'
$script:RxWD        = '(Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday)'
$script:RxOrd       = '([1-9][0-9]?)(st|nd|rd|th)'
# Case-sensitive (no IgnoreCase), whole string (\A ... \z), exact single spaces.
$script:RxWords     = @(
    @('day',     [regex]::new("\A$($script:RxWY) day ([0-9]{3})\z", $script:RxOpt)),
    @('quarter', [regex]::new("\Athe $($script:RxOrd) $($script:RxWD) of Q([1-4]) $($script:RxWY)\z", $script:RxOpt)),
    @('season',  [regex]::new("\Athe $($script:RxOrd) $($script:RxWD) of (Winter|Spring|Summer|Fall|Autumn) $($script:RxWY)\z", $script:RxOpt)),
    @('year',    [regex]::new("\Athe $($script:RxOrd) $($script:RxWD) of $($script:RxWY)\z", $script:RxOpt)),
    @('week',    [regex]::new("\A$($script:RxWD) of week ([1-9][0-9]?), $($script:RxWY)\z", $script:RxOpt)),
    @('leap',    [regex]::new("\Aleap $($script:RxWD) $($script:RxWY)\z", $script:RxOpt)),
    @('moon',    [regex]::new("\Amoon ([1-9][0-9]?), day ([1-9][0-9]?), $($script:RxWY)\z", $script:RxOpt))
)

# ---------------------------------------------------------------- integer helpers

function FloorDiv([bigint]$a, [bigint]$b) {
    $q = [bigint]::Divide($a, $b)
    $r = $a - $q * $b
    if ($r.Sign -ne 0 -and $r.Sign -ne $b.Sign) { $q = $q - 1 }
    return $q
}

function FloorMod([bigint]$a, [bigint]$b) {
    $r = [bigint]::Remainder($a, $b)
    if ($r.Sign -ne 0 -and $r.Sign -ne $b.Sign) { $r = $r + $b }
    return $r
}

function Dec([bigint]$n) { return $n.ToString($script:Inv) }

function Pow10([int]$p) { return [bigint]::Pow([bigint]10, $p) }

function ParseDigits([string]$s) {
    return [bigint]::Parse($s, [System.Globalization.NumberStyles]::None, $script:Inv)
}

# ---------------------------------------------------------------- calendar

function DaysFromCivil([bigint]$y, [int]$m, [int]$d) {
    if ($m -le 2) { $y = $y - 1 }
    $era = FloorDiv $y 400
    $yoe = $y - $era * 400
    $mm = if ($m -gt 2) { $m - 3 } else { $m + 9 }
    $doy = (FloorDiv (153 * $mm + 2) 5) + $d - 1
    $doe = $yoe * 365 + (FloorDiv $yoe 4) - (FloorDiv $yoe 100) + $doy
    return $era * 146097 + $doe - 719468
}

function CivilYear([bigint]$unixDay) {
    $z = $unixDay + 719468
    $era = FloorDiv $z 146097
    $doe = $z - $era * 146097
    $yoe = FloorDiv ($doe - (FloorDiv $doe 1460) + (FloorDiv $doe 36524) - (FloorDiv $doe 146096)) 365
    $doy = $doe - ($yoe * 365 + (FloorDiv $yoe 4) - (FloorDiv $yoe 100))
    $mp = FloorDiv ($doy * 5 + 2) 153
    $y = $yoe + $era * 400
    if ($mp -ge 10) { $y = $y + 1 }      # months January and February belong to the next civil year
    return $y
}

function WeekdayOfUnixDay([bigint]$unixDay) { return FloorMod ($unixDay + 3) 7 }

function YearStart([bigint]$weekYear) {
    $jan4 = DaysFromCivil $weekYear 1 4
    return $jan4 - (WeekdayOfUnixDay $jan4)
}

function YearLength([bigint]$weekYear) {
    return (YearStart ($weekYear + 1)) - (YearStart $weekYear)
}

function Narrow([bigint]$n) {
    if ($n -ge [long]::MinValue -and $n -le [long]::MaxValue) { return [long]$n }
    return $n
}

function FieldsFromUnixNs([bigint]$ns) {
    $unixDay = FloorDiv $ns $script:NsPerDay
    $nsOfDay = $ns - $unixDay * $script:NsPerDay
    $wd = WeekdayOfUnixDay $unixDay
    $weekYear = CivilYear ($unixDay - $wd + 3)
    $start = YearStart $weekYear
    $day = [int]($unixDay - $start)
    $len = [int]((YearStart ($weekYear + 1)) - $start)
    return [pscustomobject]@{
        PSTypeName      = 'EarthMetricTime.EmtDate'
        WeekYear        = Narrow $weekYear
        Day             = $day
        NsOfDay         = [long]$nsOfDay
        Weekday         = [int]$wd
        Week            = [int](FloorDiv $day 7)
        Quarter         = [int](FloorDiv $day 91)
        LeapWeek        = ($day -ge 364)
        LongYear        = ($len -eq 371)
        MjdDay          = Narrow ($unixDay + $script:MjdEpoch)
        UnixNanoseconds = $ns
        # 1-based display labels (SPEC section 3a); the leap week has no quarter ($null)
        IsoWeek         = [int](FloorDiv $day 7) + 1
        IsoWeekday      = [int]$wd + 1
        QuarterNumber   = $(if ($day -ge 364) { $null } else { [int](FloorDiv $day 91) + 1 })
        WeekOfQuarter   = $(if ($day -ge 364) { $null } else { [int](FloorDiv ($day % 91) 7) + 1 })
        WeekdayName     = $script:WeekdayNames[[int]$wd]
        # draft 7: optional four-week moons; none in the leap week
        Moon            = $(if ($day -ge 364) { $null } else { [int](FloorDiv $day 28) + 1 })
        DayOfMoon       = $(if ($day -ge 364) { $null } else { $day % 28 + 1 })
    }
}

# ---------------------------------------------------------------- weeks, quarters, words (SPEC 3a)

function Ordinal([int]$n) {
    $t = $n % 100; $u = $n % 10
    $suf = if ($t -ge 10 -and $t -le 20) { 'th' } elseif ($u -eq 1) { 'st' } elseif ($u -eq 2) { 'nd' } elseif ($u -eq 3) { 'rd' } else { 'th' }
    return "$n$suf"
}

function Labels([bigint]$weekYear, [int]$day) {
    if ($day -lt 0 -or $day -ge (YearLength $weekYear)) { throw [System.ArgumentOutOfRangeException]::new('Day', 'day out of range for year') }
    $leap = $day -ge 364
    return [pscustomobject]@{
        PSTypeName    = 'EarthMetricTime.Labels'
        IsoWeek       = [int][math]::Floor($day / 7) + 1
        IsoWeekday    = $day % 7 + 1
        QuarterNumber = $(if ($leap) { $null } else { [int][math]::Floor($day / 91) + 1 })
        WeekOfQuarter = $(if ($leap) { $null } else { [int][math]::Floor(($day % 91) / 7) + 1 })
        WeekdayName   = $script:WeekdayNames[$day % 7]
        LeapWeek      = $leap
        Moon          = $(if ($leap) { $null } else { [int][math]::Floor($day / 28) + 1 })
        DayOfMoon     = $(if ($leap) { $null } else { $day % 28 + 1 })
    }
}

function Words([bigint]$weekYear, [int]$day, [string]$style) {
    $L = Labels $weekYear $day
    $wd = $L.WeekdayName; $y = FmtYear $weekYear; $d = $script:Dot
    switch -CaseSensitive ($style) {
        'Day'     { return "$y day $($day.ToString('000', $script:Inv))" }
        'Display' { if ($L.LeapWeek) { return "$wd $d leap week" } else { return "$wd $d week $($L.IsoWeek) $d Q$($L.QuarterNumber)" } }
    }
    if ($L.LeapWeek -and ($style -eq 'Quarter' -or $style -eq 'Season' -or $style -eq 'Moon')) { return "leap $wd $y" }
    switch -CaseSensitive ($style) {
        'Quarter' { return "the $(Ordinal $L.WeekOfQuarter) $wd of Q$($L.QuarterNumber) $y" }
        'Season'  { return "the $(Ordinal $L.WeekOfQuarter) $wd of $($script:Seasons[$L.QuarterNumber - 1]) $y" }
        'Year'    { return "the $(Ordinal $L.IsoWeek) $wd of $y" }
        'Week'    { return "$wd of week $($L.IsoWeek), $y" }
        'Moon'    { return "moon $($L.Moon), day $($L.DayOfMoon), $y" }
    }
    throw [System.ArgumentException]::new("unknown style '$style'")
}

function WordsYear([string]$t) {
    $digits = $t.TrimStart('-')
    $v = ParseDigits $digits
    if (($t.StartsWith('-') -and $v.IsZero) -or ($digits.Length -gt 4 -and $digits[0] -eq '0')) {
        throw [System.FormatException]::new('non-canonical year')
    }
    if ($t.StartsWith('-')) { return [bigint]::Negate($v) }
    return $v
}

# Strict inverse of Words (not the display line) -> @(weekYear, day).  Throws FormatException.
function ParseWords([string]$s) {
    if ($null -eq $s) { $s = '' }
    foreach ($p in $script:RxWords) {
        $m = $p[1].Match($s)
        if (-not $m.Success) { continue }
        $g = @($m.Groups | Select-Object -Skip 1 | ForEach-Object { $_.Value })
        switch ($p[0]) {
            'day'  { $y = WordsYear $g[0]; $d = [int]$g[1] }
            'leap' { $y = WordsYear $g[1]; $d = 364 + [array]::IndexOf($script:WeekdayNames, $g[0]) }
            'week' { $y = WordsYear $g[2]; $d = ([int]$g[1] - 1) * 7 + [array]::IndexOf($script:WeekdayNames, $g[0]) }
            'moon' {
                $mo = [int]$g[0]; $dm = [int]$g[1]
                if ($mo -lt 1 -or $mo -gt 13 -or $dm -lt 1 -or $dm -gt 28) { throw [System.FormatException]::new('a year has 13 moons of 28 days') }
                $y = WordsYear $g[2]; $d = ($mo - 1) * 28 + $dm - 1
            }
            default {
                $n = [int]$g[0]
                if ((Ordinal $n) -cne ($g[0] + $g[1])) { throw [System.FormatException]::new('wrong ordinal suffix') }
                $w = [array]::IndexOf($script:WeekdayNames, $g[2])
                if ($p[0] -eq 'year') {
                    $y = WordsYear $g[3]; $d = ($n - 1) * 7 + $w
                } else {
                    $q = if ($p[0] -eq 'quarter') { [int]$g[3] - 1 } elseif ($g[3] -ceq 'Autumn') { 3 } else { [array]::IndexOf($script:Seasons, $g[3]) }
                    $y = WordsYear $g[4]
                    if ($n -gt 13) { throw [System.FormatException]::new('a quarter has 13 weeks') }
                    $d = $q * 91 + ($n - 1) * 7 + $w
                }
            }
        }
        if ($d -lt 0 -or $d -ge (YearLength $y)) { throw [System.FormatException]::new('no such day in that year') }
        return , @($y, $d)
    }
    throw [System.FormatException]::new("not an Earth Metric Time date in words: '$s'")
}

function NthWeekdayOfQuarter([int]$quarterNumber, [int]$n, [int]$isoWeekday) {
    if ($quarterNumber -lt 1 -or $quarterNumber -gt 4 -or $isoWeekday -lt 1 -or $isoWeekday -gt 7 -or $n -eq 0 -or $n -lt -13 -or $n -gt 13) {
        throw [System.ArgumentOutOfRangeException]::new('N', 'out of range')
    }
    $week = if ($n -gt 0) { $n - 1 } else { 13 + $n }
    return ($quarterNumber - 1) * 91 + $week * 7 + $isoWeekday - 1
}

function NthWeekdayOfYear([bigint]$weekYear, [int]$n, [int]$isoWeekday) {
    $weeks = [int]((YearLength $weekYear) / 7)
    if ($isoWeekday -lt 1 -or $isoWeekday -gt 7 -or $n -eq 0 -or $n -lt -$weeks -or $n -gt $weeks) {
        throw [System.ArgumentOutOfRangeException]::new('N', 'out of range')
    }
    $week = if ($n -gt 0) { $n - 1 } else { $weeks + $n }
    return $week * 7 + $isoWeekday - 1
}

function NextQuarterly([bigint]$afterNs, [int]$n, [int]$isoWeekday) {
    $y = [bigint](FieldsFromUnixNs $afterNs).WeekYear
    foreach ($yy in @($y, ($y + 1))) {
        foreach ($q in 1..4) {
            $t = ToUnixNs $yy (NthWeekdayOfQuarter $q $n $isoWeekday) 0
            if ($t -gt $afterNs) { return $t }
        }
    }
    throw [System.InvalidOperationException]::new('unreachable')
}

function ToUnixNs([bigint]$weekYear, [bigint]$day, [bigint]$nsOfDay) {
    if ($day -lt 0 -or $day -ge (YearLength $weekYear)) { throw [System.FormatException]::new('day out of range for year') }
    if ($nsOfDay -lt 0 -or $nsOfDay -ge $script:NsPerDay) { throw [System.FormatException]::new('time of day out of range') }
    return ((YearStart $weekYear) + $day) * $script:NsPerDay + $nsOfDay
}

# ---------------------------------------------------------------- formatting

function FracDigits([bigint]$nsOfDay, [int]$precision) {
    if ($precision -le 0) { return '' }
    $v = [bigint]::Divide($nsOfDay * (Pow10 $precision), $script:NsPerDay)   # both non-negative
    return (Dec $v).PadLeft($precision, '0')
}

function FmtYear([bigint]$y) {
    $s = (Dec ([bigint]::Abs($y))).PadLeft(4, '0')
    if ($y.Sign -lt 0) { return '-' + $s }
    return $s
}

function FormatInstant([bigint]$ns, [string]$form, [int]$precision) {
    switch ($form) {
        'Date'       { $form = 'Stamp'; $precision = 0 }
    }
    switch ($form) {
        { $_ -in 'Stamp', 'Restricted', 'Url' } {
            if ($precision -lt 0) { $precision = 5 }
            $sep = switch ($form) { 'Stamp' { '@' } 'Restricted' { 'emt' } 'Url' { '%40' } }
            $f = FieldsFromUnixNs $ns
            $s = (FmtYear $f.WeekYear) + $sep + $f.Day.ToString('000', $script:Inv)
            if ($precision -gt 0) { $s += '.' + (FracDigits $f.NsOfDay $precision) }
            return $s
        }
        'Short' {
            if ($precision -lt 0) { $precision = 3 }
            $f = FieldsFromUnixNs $ns
            $s = '@' + $f.Day.ToString('000', $script:Inv)
            if ($precision -gt 0) { $s += '.' + (FracDigits $f.NsOfDay $precision) }
            return $s
        }
        'Time' {
            if ($precision -lt 0) { $precision = 3 }
            if ($precision -lt 3) { throw [System.ArgumentException]::new('a time alone has at least three digits') }
            $d = FracDigits (FloorMod $ns $script:NsPerDay) $precision
            $s = $d.Substring(0, 3)
            if ($precision -gt 3) { $s += '.' + $d.Substring(3) }
            return $s + 'emt'
        }
        'Clock' {
            if ($precision -lt 0) { $precision = 3 }
            if ($precision -lt 1) { throw [System.ArgumentException]::new('precision must be at least 1') }
            return '.' + (FracDigits (FloorMod $ns $script:NsPerDay) $precision)
        }
        'Mjd' {
            if ($precision -lt 0) { $precision = 5 }
            $scale = Pow10 $precision
            $units = FloorDiv (($ns + $script:MjdEpoch * $script:NsPerDay) * $scale) $script:NsPerDay
            $sign = if ($units.Sign -lt 0) { '-' } else { '' }
            $units = [bigint]::Abs($units)
            $whole = [bigint]::Divide($units, $scale)
            $frac = $units - $whole * $scale
            $s = 'mjd' + $sign + (Dec $whole)
            if ($precision -gt 0) { $s += '.' + (Dec $frac).PadLeft($precision, '0') }
            return $s
        }
    }
    throw [System.ArgumentException]::new("unknown form: $form")
}

# ---------------------------------------------------------------- parsing

# The earliest whole nanosecond inside [units/scale, (units+1)/scale) days; if that interval is
# narrower than a nanosecond and contains none, the floor of its start (reference: _earliest).
# This makes format(parse(s), p) = s, and parse(format(t, p)) = t exactly once p >= 14.
function Earliest([bigint]$units, [bigint]$scale) {
    $c = [bigint]::Negate((FloorDiv ([bigint]::Negate($units) * $script:NsPerDay) $scale))   # ceiling of the start
    if (($c * $scale) -lt (($units + 1) * $script:NsPerDay)) { return $c }
    return FloorDiv ($units * $script:NsPerDay) $scale
}

function FracToNs([string]$digits) {
    if ([string]::IsNullOrEmpty($digits)) { return [bigint]::Zero }
    return Earliest (ParseDigits $digits) (Pow10 $digits.Length)
}

function ParseInstant([string]$s) {
    if ($null -eq $s) { $s = '' }
    $m = $script:RxStamp.Match($s)
    if ($m.Success) {
        $sign = $m.Groups[1].Value; $y = $m.Groups[2].Value; $d = $m.Groups[4].Value; $f = $m.Groups[5].Value
        $yv = ParseDigits $y
        if (($y.Length -gt 4 -and $y[0] -eq '0') -or ($sign -ne '' -and $yv.IsZero)) {
            throw [System.FormatException]::new('non-canonical year')
        }
        if ($sign -ne '') { $yv = [bigint]::Negate($yv) }
        return ToUnixNs $yv (ParseDigits $d) (FracToNs $f)
    }
    $m = $script:RxMjd.Match($s)
    if ($m.Success) {
        $sign = $m.Groups[1].Value; $n = $m.Groups[2].Value; $f = $m.Groups[3].Value
        if ($n.Length -gt 1 -and $n[0] -eq '0') { throw [System.FormatException]::new('non-canonical day count') }
        $units = ParseDigits ($n + $f)
        if ($sign -ne '') {
            if ($units.IsZero) { throw [System.FormatException]::new('negative zero') }
            $units = [bigint]::Negate($units)
        }
        return (Earliest $units (Pow10 $f.Length)) - $script:MjdEpoch * $script:NsPerDay
    }
    throw [System.FormatException]::new("not an Earth Metric Time string: '$s'")
}

function ParseUrl([string]$s) {
    if ($null -eq $s) { $s = '' }
    $i = $s.IndexOf('%40', [System.StringComparison]::Ordinal)
    if ($i -ge 0) { $s = $s.Substring(0, $i) + '@' + $s.Substring($i + 3) }
    return ParseInstant $s
}

function ParseTime([string]$s) {
    if ($null -eq $s) { $s = '' }
    $m = $script:RxTime.Match($s)
    if (-not $m.Success) { throw [System.FormatException]::new("not an Earth Metric Time time of day: '$s'") }
    return FracToNs ($m.Groups[1].Value + $m.Groups[2].Value)
}

# '0.0625d', '62.5md', '10ud', '-1.5d' -> signed nanoseconds: the earliest rule applied to the
# magnitude, then the sign (SPEC section 3, draft 5).
function ParseDuration([string]$s) {
    if ($null -eq $s) { $s = '' }
    $m = $script:RxDuration.Match($s)
    if (-not $m.Success) { throw [System.FormatException]::new("not an Earth Metric Time duration: '$s'") }
    $n = $m.Groups[2].Value; $f = $m.Groups[3].Value
    if ($n.Length -gt 1 -and $n[0] -eq '0') { throw [System.FormatException]::new('non-canonical duration') }
    $mult = switch -CaseSensitive ($m.Groups[4].Value) { 'd' { 1 } 'dd' { 10 } 'cd' { 100 } 'md' { 1000 } default { 1000000 } }
    $ns = Earliest (ParseDigits ($n + $f)) ([bigint]$mult * (Pow10 $f.Length))
    if ($m.Groups[1].Value -ne '') { return [bigint]::Negate($ns) }
    return $ns
}

# Decimal duration in a unit (d, dd, cd, md, ud), truncated toward zero.
function FormatDuration([bigint]$ns, [string]$unit, [int]$precision) {
    $mult = switch -CaseSensitive ($unit) { 'd' { 1 } 'dd' { 10 } 'cd' { 100 } 'md' { 1000 } 'ud' { 1000000 } default { throw [System.ArgumentException]::new("unknown unit '$unit'") } }
    $p10 = Pow10 $precision
    $units = [bigint]::Divide([bigint]::Abs($ns) * $mult * $p10, $script:NsPerDay)
    $whole = [bigint]::Divide($units, $p10)
    $frac = $units - $whole * $p10
    $s = if ($ns.Sign -lt 0 -and -not $units.IsZero) { '-' } else { '' }
    $s += Dec $whole
    if ($precision -gt 0) { $s += '.' + (Dec $frac).PadLeft($precision, '0') }
    return $s + $unit
}

# Durations in words (SPEC section 3b): '2 centi' (Short) or '2 centidays' (Formal).
function DurationWords([bigint]$ns, [string]$unit, [string]$style, [int]$precision) {
    if ($unit -ceq 'auto') {
        $unit = 'ud'
        foreach ($u in $script:Units) { if ([bigint]::Abs($ns) -ge $u[2]) { $unit = $u[1]; break } }
    }
    $u = @($script:Units | Where-Object { $_[1] -ceq $unit })[0]
    $text = FormatDuration $ns $unit $precision
    $num = $text.Substring(0, $text.Length - $unit.Length)
    $one = $num.TrimStart('-') -ceq '1'
    $name = if ($style -eq 'Formal') { if ($one) { $u[4] } else { $u[5] } } else { if ($one) { $u[6] } else { $u[7] } }
    return "$num $name"
}

function ParseDurationWords([string]$s) {
    if ($null -eq $s) { $s = '' }
    $m = $script:RxDurWords.Match($s)
    if ($m.Success) {
        $num = $m.Groups[1].Value; $word = $m.Groups[2].Value
        $one = $num.TrimStart('-') -ceq '1'
        foreach ($u in $script:Units) {
            for ($i = 4; $i -le 7; $i++) {
                if ($u[$i] -cne $word) { continue }
                $anyNumber = ($i -ge 6 -and $u[6] -ceq $u[7])
                if (-not $anyNumber) {
                    $singular = ($i -eq 4 -or $i -eq 6)
                    if ($singular -ne $one) { throw [System.FormatException]::new("'$word' does not go with the number $num") }
                }
                return ParseDuration ($num + $u[1])
            }
        }
    }
    throw [System.FormatException]::new("not an Earth Metric Time duration in words: '$s'")
}

# English spoken form of a three-digit time: 534 -> 'five thirty-four E M T'.
function Spoken([int]$millidays) {
    if ($millidays -lt 0 -or $millidays -gt 999) { throw [System.ArgumentOutOfRangeException]::new('millidays', 'millidays out of range (0-999)') }
    $h = [int][math]::Floor($millidays / 100); $r = $millidays % 100
    $tail = if ($r -eq 0) { 'hundred' }
            elseif ($r -lt 10) { 'oh ' + $script:Ones[$r] }
            elseif ($r -lt 20) { $script:Ones[$r] }
            else {
                $t = $script:Tens[[int][math]::Floor($r / 10)]
                if ($r % 10) { $t + '-' + $script:Ones[$r % 10] } else { $t }
            }
    return $script:Ones[$h] + ' ' + $tail + ' E M T'
}

# ---------------------------------------------------------------- native instants

# DateTime and DateTimeOffset count 100 ns ticks. Going in is exact; coming out, an EMT instant is
# floored to the tick that contains it (SPEC 5.3: tested to the platform's instant resolution).
function InstantToUnixNs($value) {
    if ($value -is [psobject] -and $null -ne $value.PSObject.BaseObject) { $value = $value.PSObject.BaseObject }
    if ($value -is [DateTimeOffset]) { return ([bigint]$value.UtcTicks - $script:EpochTicks) * 100 }
    if ($value -is [DateTime]) { return ([bigint]$value.ToUniversalTime().Ticks - $script:EpochTicks) * 100 }
    if ($value -is [string]) {
        # an EMT string is accepted wherever an instant is, so the cmdlets compose; a date in
        # words ('the 11th Thursday of Q4 2026') names a whole day and gives its start
        if ($value -match '\A(the |leap |[A-Z])' -or $value.Contains(' day ')) {
            $w = ParseWords $value
            return ToUnixNs $w[0] $w[1] 0
        }
        return ParseInstant $value
    }
    throw [System.ArgumentException]::new("expected a DateTime, DateTimeOffset or EMT string, got $($value.GetType().FullName); pass integers with -UnixNanoseconds")
}

function UnixNsToDateTimeOffset([bigint]$ns) {
    $ticks = (FloorDiv $ns 100) + $script:EpochTicks
    if ($ticks -lt 0 -or $ticks -gt $script:MaxTicks) {
        throw [System.ArgumentOutOfRangeException]::new('UnixNanoseconds', 'the instant is outside the range of DateTimeOffset (years 0001-9999); use -AsUnixNanoseconds')
    }
    return [DateTimeOffset]::new([long]$ticks, [TimeSpan]::Zero)
}

function NowUnixNs { return ([bigint][DateTimeOffset]::UtcNow.UtcTicks - $script:EpochTicks) * 100 }

# ---------------------------------------------------------------- public: read and convert

function Get-EmtDate {
    <#
    .SYNOPSIS
    Gets the current Earth Metric Time, or the EMT reading of another instant.
    .DESCRIPTION
    With no -Format, returns an object with WeekYear, Day, NsOfDay, Weekday, Week, Quarter, LeapWeek,
    LongYear, MjdDay, UnixNanoseconds and the display labels IsoWeek, IsoWeekday, QuarterNumber,
    WeekOfQuarter and WeekdayName. Day numbers count from 0. Show people the labels, which count from 1
    (week 50, Q4; QuarterNumber and WeekOfQuarter are $null in the leap week); Weekday (0 = Monday),
    Week and Quarter count from 0 and are for arithmetic.
    WeekYear is the ISO week-numbering year, NOT the Gregorian year: 1 January 2027 is 2026@368.
    .EXAMPLE
    Get-EmtDate -Format Stamp -Precision 3      # 2026@346.534
    .EXAMPLE
    Get-Date '2027-01-01Z' | Get-EmtDate
    #>
    [CmdletBinding(DefaultParameterSetName = 'Instant')]
    param(
        [Parameter(ParameterSetName = 'Instant', Position = 0, ValueFromPipeline = $true)]
        [object]$Date,
        [Parameter(ParameterSetName = 'UnixNs', Mandatory = $true)]
        [bigint]$UnixNanoseconds,
        [ValidateSet('Stamp', 'Date', 'Time', 'Clock', 'Short', 'Mjd', 'Restricted', 'Url')]
        [string]$Format,
        [ValidateRange(0, 18)]
        [int]$Precision
    )
    process {
        $ns = if ($PSCmdlet.ParameterSetName -eq 'UnixNs') { $UnixNanoseconds }
              elseif ($null -ne $Date) { InstantToUnixNs $Date }
              else { NowUnixNs }
        if ($Format) {
            $p = if ($PSBoundParameters.ContainsKey('Precision')) { $Precision } else { -1 }
            FormatInstant $ns $Format $p
        } else {
            FieldsFromUnixNs $ns
        }
    }
}

function ConvertTo-EmtStamp {
    <#
    .SYNOPSIS
    Formats an instant as an EMT stamp (or any other written form of SPEC section 3).
    .DESCRIPTION
    Default: the stamp with 5 fraction digits, '2026@346.53412'. Fractions are truncated, never rounded.
    Default precision is 5 for Stamp, Restricted, Url and Mjd, 3 for Time, Clock and Short, 0 for Date.
    Short ('@346.534') and Clock ('.534') are for display only and cannot be parsed back.
    .EXAMPLE
    Get-Date | ConvertTo-EmtStamp -Precision 3
    .EXAMPLE
    ConvertTo-EmtStamp -UnixNanoseconds 0        # 1970@003.00000
    #>
    [CmdletBinding(DefaultParameterSetName = 'Instant')]
    [OutputType([string])]
    param(
        [Parameter(ParameterSetName = 'Instant', Position = 0, ValueFromPipeline = $true)]
        [object]$Date,
        [Parameter(ParameterSetName = 'UnixNs', Mandatory = $true)]
        [bigint]$UnixNanoseconds,
        [ValidateSet('Stamp', 'Date', 'Time', 'Clock', 'Short', 'Mjd', 'Restricted', 'Url')]
        [string]$Form = 'Stamp',
        [ValidateRange(0, 18)]
        [int]$Precision
    )
    process {
        $ns = if ($PSCmdlet.ParameterSetName -eq 'UnixNs') { $UnixNanoseconds }
              elseif ($null -ne $Date) { InstantToUnixNs $Date }
              else { NowUnixNs }
        $p = if ($PSBoundParameters.ContainsKey('Precision')) { $Precision } else { -1 }
        FormatInstant $ns $Form $p
    }
}

function ConvertFrom-EmtStamp {
    <#
    .SYNOPSIS
    Parses a stamp ('2026@346.534'), restricted form ('2026emt346.534') or day count ('mjd61384.534').
    .DESCRIPTION
    Returns the earliest instant inside the interval the string names (for up to 11 fraction digits
    that is its start), as a UTC DateTimeOffset floored to the 100 ns tick. Use -AsUnixNanoseconds for the exact integer, which also works outside years 0001-9999.
    Parsing is strict; anything else throws a FormatException. -Url also accepts the '%40' spelling.
    .EXAMPLE
    ConvertFrom-EmtStamp '2026@346.534'          # 2026-12-10 12:48:57 +00:00
    #>
    [CmdletBinding(DefaultParameterSetName = 'DateTimeOffset')]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [AllowEmptyString()]
        [string]$Stamp,
        [switch]$Url,
        [Parameter(ParameterSetName = 'UnixNs')][switch]$AsUnixNanoseconds,
        [Parameter(ParameterSetName = 'DateTime')][switch]$AsDateTime,
        [Parameter(ParameterSetName = 'Fields')][switch]$AsFields
    )
    process {
        $ns = if ($Url) { ParseUrl $Stamp } else { ParseInstant $Stamp }
        switch ($PSCmdlet.ParameterSetName) {
            'UnixNs'   { $ns }
            'Fields'   { FieldsFromUnixNs $ns }
            'DateTime' { (UnixNsToDateTimeOffset $ns).UtcDateTime }
            default    { UnixNsToDateTimeOffset $ns }
        }
    }
}

function ConvertFrom-EmtTime {
    <#
    .SYNOPSIS
    Parses a time alone ('534emt', '534.12emt', '534 EMT') into the time elapsed since 00:00 UTC.
    .DESCRIPTION
    Returns a TimeSpan (floored to the 100 ns tick), or the nanoseconds of the day with
    -AsNanoseconds: the earliest nanosecond inside the interval the digits name. A time alone is not an instant: it has no date.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [AllowEmptyString()]
        [string]$Time,
        [switch]$AsNanoseconds
    )
    process {
        $ns = ParseTime $Time
        if ($AsNanoseconds) { [long]$ns } else { [TimeSpan]::new([long][bigint]::Divide($ns, 100)) }
    }
}

function Format-EmtDuration {
    <#
    .SYNOPSIS
    Formats a duration as decimal days ('0.062d'), decidays ('dd'), centidays ('2cd'), millidays
    ('62.5md') or microdays ('62500ud').
    .DESCRIPTION
    Truncated toward zero. Takes a TimeSpan or -Nanoseconds.
    #>
    [CmdletBinding(DefaultParameterSetName = 'TimeSpan')]
    [OutputType([string])]
    param(
        [Parameter(ParameterSetName = 'TimeSpan', Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [TimeSpan]$Duration,
        [Parameter(ParameterSetName = 'Ns', Mandatory = $true)]
        [bigint]$Nanoseconds,
        [ValidateSet('d', 'dd', 'cd', 'md', 'ud')]
        [string]$Unit = 'd',
        [ValidateRange(0, 18)]
        [int]$Precision = 3
    )
    process {
        $ns = if ($PSCmdlet.ParameterSetName -eq 'Ns') { $Nanoseconds } else { [bigint]$Duration.Ticks * 100 }
        FormatDuration $ns $Unit.ToLowerInvariant() $Precision
    }
}

function Get-EmtUnit {
    <#
    .SYNOPSIS
    The five units of duration (SPEC section 3b): DAY d, DECIDAY dd, CENTIDAY cd, MILLIDAY md, MICRODAY ud.
    .DESCRIPTION
    Each has Name, Symbol, Nanoseconds (exact, [long]), TimeSpan (to the 100 ns tick, exact for all
    five), FormalName ('centiday') and ShortName ('centi'). A clock reads digit by digit: .534 is
    5 deci, 3 centi, 4 milli.
    .EXAMPLE
    (Get-EmtUnit CENTIDAY).TimeSpan          # 00:14:24
    #>
    [CmdletBinding()]
    param([Parameter(Position = 0)][ValidateSet('DAY', 'DECIDAY', 'CENTIDAY', 'MILLIDAY', 'MICRODAY')][string]$Name)
    foreach ($u in $script:Units) {
        if ($Name -and $u[0] -ne $Name) { continue }
        [pscustomobject]@{
            PSTypeName  = 'EarthMetricTime.Unit'
            Name        = $u[0]
            Symbol      = $u[1]
            Nanoseconds = [long]$u[2]
            TimeSpan    = [TimeSpan]::new([long]($u[2] / 100))
            FormalName  = $u[4]
            ShortName   = $u[6]
        }
    }
}

function ConvertTo-EmtDurationWords {
    <#
    .SYNOPSIS
    Writes a duration in words: '2 centi' (Short, the everyday form) or '2 centidays' (Formal).
    .DESCRIPTION
    The number is exactly Format-EmtDuration's (truncated toward zero, -Precision decimals, default 0),
    then the unit's name: day/days, and deci, centi, milli, micro with no plural (Short), or
    deciday/decidays ... microday/microdays (Formal). The singular only for exactly 1 or -1.
    -Unit auto (default) picks the largest unit of which the duration holds one whole: 30 minutes is
    '2 centi', 3 hours '1 deci', 36 hours '1 day'.
    .EXAMPLE
    ConvertTo-EmtDurationWords ([TimeSpan]::FromMinutes(30))          # 2 centi
    #>
    [CmdletBinding(DefaultParameterSetName = 'TimeSpan')]
    [OutputType([string])]
    param(
        [Parameter(ParameterSetName = 'TimeSpan', Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [TimeSpan]$Duration,
        [Parameter(ParameterSetName = 'Ns', Mandatory = $true)]
        [bigint]$Nanoseconds,
        [ValidateSet('auto', 'd', 'dd', 'cd', 'md', 'ud')]
        [string]$Unit = 'auto',
        [ValidateSet('Short', 'Formal')]
        [string]$Style = 'Short',
        [ValidateRange(0, 18)]
        [int]$Precision = 0
    )
    process {
        $ns = if ($PSCmdlet.ParameterSetName -eq 'Ns') { $Nanoseconds } else { [bigint]$Duration.Ticks * 100 }
        DurationWords $ns $Unit.ToLowerInvariant() $Style $Precision
    }
}

function ConvertFrom-EmtDurationWords {
    <#
    .SYNOPSIS
    Reads a duration in words ('2 centi', '1 deciday', '0.5 days') into a TimeSpan or exact nanoseconds.
    .DESCRIPTION
    Strict: lower case, one space; a singular name only with the number 1 or -1 and a plural never
    with them; the short names (deci, centi, milli, micro) have one form. The number follows the
    rules of ConvertFrom-EmtDuration and the result its earliest-instant rule. Throws FormatException.
    .EXAMPLE
    ConvertFrom-EmtDurationWords '2 centi'        # 00:28:48
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [AllowEmptyString()]
        [string]$Text,
        [switch]$AsNanoseconds
    )
    process {
        $ns = ParseDurationWords $Text
        if ($AsNanoseconds) { return $ns }
        $ticks = [bigint]::Divide($ns, 100)
        if ($ticks -gt [long]::MaxValue -or $ticks -lt [long]::MinValue) {
            throw [System.ArgumentOutOfRangeException]::new('Text', 'the duration is outside the range of TimeSpan; use -AsNanoseconds')
        }
        [TimeSpan]::new([long]$ticks)
    }
}

function ConvertFrom-EmtDuration {
    <#
    .SYNOPSIS
    Parses a duration ('0.0625d', '62.5md', '10ud', '-1.5d') into a TimeSpan or exact nanoseconds.
    .DESCRIPTION
    Strict: -?DIGITS[.DIGITS] followed by d, dd, cd, md, ud (or the micro sign and d); no whitespace, no
    leading zeros beyond a single 0, at most 18 fraction digits. The result is the smallest
    magnitude inside the interval the digits name (so Format-EmtDuration gives the same digits
    back, and 14 fraction digits of a day carry a nanosecond exactly), with the sign applied.
    Returns a TimeSpan (truncated toward zero to the 100 ns tick), or with -AsNanoseconds the
    exact signed nanoseconds as a bigint, which also works beyond the range of TimeSpan.
    .EXAMPLE
    ConvertFrom-EmtDuration 62.5md            # 01:30:00
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [AllowEmptyString()]
        [string]$Duration,
        [switch]$AsNanoseconds
    )
    process {
        $ns = ParseDuration $Duration
        if ($AsNanoseconds) { return $ns }
        $ticks = [bigint]::Divide($ns, 100)   # BigInteger division truncates toward zero
        if ($ticks -gt [long]::MaxValue -or $ticks -lt [long]::MinValue) {
            throw [System.ArgumentOutOfRangeException]::new('Duration', 'the duration is outside the range of TimeSpan; use -AsNanoseconds')
        }
        [TimeSpan]::new([long]$ticks)
    }
}

function Get-EmtSpokenTime {
    <#
    .SYNOPSIS
    The English spoken form of a time alone: 534emt is 'five thirty-four E M T'.
    .DESCRIPTION
    Takes an instant (default: now), a time alone as text ('534emt'), or -Millidays 0..999.
    The first digit as a word, then the last two digits as a number; '00' is 'hundred', '0n' is
    'oh n', a leading 0 is 'zero'. Decimals of a milliday are not spoken.
    .EXAMPLE
    Get-EmtSpokenTime -Millidays 505          # five oh five E M T
    #>
    [CmdletBinding(DefaultParameterSetName = 'Instant')]
    [OutputType([string])]
    param(
        [Parameter(ParameterSetName = 'Instant', Position = 0, ValueFromPipeline = $true)]
        [object]$Date,
        [Parameter(ParameterSetName = 'Millidays', Mandatory = $true)]
        [int]$Millidays,
        [Parameter(ParameterSetName = 'UnixNs', Mandatory = $true)]
        [bigint]$UnixNanoseconds
    )
    process {
        if ($PSCmdlet.ParameterSetName -eq 'Millidays') { return Spoken $Millidays }
        $nsOfDay = if ($PSCmdlet.ParameterSetName -eq 'UnixNs') { FloorMod $UnixNanoseconds $script:NsPerDay }
                   elseif ($Date -is [string] -and $script:RxTime.IsMatch($Date)) { ParseTime $Date }
                   elseif ($null -ne $Date) { FloorMod (InstantToUnixNs $Date) $script:NsPerDay }
                   else { FloorMod (NowUnixNs) $script:NsPerDay }
        Spoken ([int][bigint]::Divide($nsOfDay * 1000, $script:NsPerDay))
    }
}

function ConvertTo-EmtWords {
    <#
    .SYNOPSIS
    Writes a date out in words, exactly as SPEC section 3a does (English).
    .DESCRIPTION
    Styles, for 2026@346: Quarter (default) 'the 11th Thursday of Q4 2026'; Season 'the 11th Thursday of
    Fall 2026'; Year 'the 50th Thursday of 2026'; Week 'Thursday of week 50, 2026'; Day '2026 day 346';
    Display 'Thursday <middle dot> week 50 <middle dot> Q4'; Moon 'moon 13, day 11, 2026' (draft 7, optional
    four-week moons). In the leap week Quarter, Season and Moon give
    'leap Thursday 2026'. Season names are for casual use; schedules and software use Q1-Q4.
    .EXAMPLE
    Get-Date | ConvertTo-EmtWords
    .EXAMPLE
    ConvertTo-EmtWords -WeekYear 2026 -Day 94 -Style Season      # the 1st Thursday of Spring 2026
    #>
    [CmdletBinding(DefaultParameterSetName = 'Instant')]
    [OutputType([string])]
    param(
        [Parameter(ParameterSetName = 'Instant', Position = 0, ValueFromPipeline = $true)]
        [object]$Date,
        [Parameter(ParameterSetName = 'UnixNs', Mandatory = $true)]
        [bigint]$UnixNanoseconds,
        [Parameter(ParameterSetName = 'Fields', Mandatory = $true)]
        [bigint]$WeekYear,
        [Parameter(ParameterSetName = 'Fields', Mandatory = $true)]
        [int]$Day,
        [ValidateSet('Quarter', 'Season', 'Year', 'Week', 'Day', 'Display', 'Moon')]
        [string]$Style = 'Quarter'
    )
    process {
        if ($PSCmdlet.ParameterSetName -eq 'Fields') {
            Words $WeekYear $Day $Style
            return
        }
        $ns = if ($PSCmdlet.ParameterSetName -eq 'UnixNs') { $UnixNanoseconds }
              elseif ($null -ne $Date) { InstantToUnixNs $Date }
              else { NowUnixNs }
        $f = FieldsFromUnixNs $ns
        Words $f.WeekYear $f.Day $Style
    }
}

function ConvertFrom-EmtWords {
    <#
    .SYNOPSIS
    Reads a date in words ('the 11th Thursday of Q4 2026', '2026 day 346', 'leap Thursday 2026', ...).
    .DESCRIPTION
    Strict: exact casing and spacing, and the right ordinal suffix; 'Autumn' is read as well as 'Fall'.
    The display line is not a date and is not read. Free-form English is out of scope. Returns an object
    with WeekYear, Day and the labels; -AsUnixNanoseconds or -AsDateTimeOffset give the start of that day.
    Anything else throws a FormatException.
    .EXAMPLE
    ConvertFrom-EmtWords 'the 1st Thursday of Spring 2026'      # WeekYear 2026, Day 94
    #>
    [CmdletBinding(DefaultParameterSetName = 'Fields')]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [AllowEmptyString()]
        [string]$Text,
        [Parameter(ParameterSetName = 'UnixNs')][switch]$AsUnixNanoseconds,
        [Parameter(ParameterSetName = 'DateTimeOffset')][switch]$AsDateTimeOffset
    )
    process {
        $w = ParseWords $Text
        switch ($PSCmdlet.ParameterSetName) {
            'UnixNs'         { ToUnixNs $w[0] $w[1] 0 }
            'DateTimeOffset' { UnixNsToDateTimeOffset (ToUnixNs $w[0] $w[1] 0) }
            default {
                $L = Labels $w[0] $w[1]
                [pscustomobject]@{
                    PSTypeName    = 'EarthMetricTime.WordsDate'
                    WeekYear      = Narrow $w[0]
                    Day           = $w[1]
                    IsoWeek       = $L.IsoWeek
                    IsoWeekday    = $L.IsoWeekday
                    QuarterNumber = $L.QuarterNumber
                    WeekOfQuarter = $L.WeekOfQuarter
                    WeekdayName   = $L.WeekdayName
                    LeapWeek      = $L.LeapWeek
                    Moon          = $L.Moon
                    DayOfMoon     = $L.DayOfMoon
                }
            }
        }
    }
}

function Get-EmtNthWeekday {
    <#
    .SYNOPSIS
    The day number of the Nth given weekday of a quarter (-Quarter 1-4, N = 1..13 or -1..-13) or of a
    whole week-year (N = 1..52/53, or negative from the end).
    .EXAMPLE
    Get-EmtNthWeekday -WeekYear 2026 -Quarter 2 -N 3 -IsoWeekday 1      # 105: the third Monday of Q2
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter(Mandatory = $true)][bigint]$WeekYear,
        [ValidateRange(1, 4)][int]$Quarter,
        [Parameter(Mandatory = $true)][int]$N,
        [Parameter(Mandatory = $true)][ValidateRange(1, 7)][int]$IsoWeekday
    )
    if ($PSBoundParameters.ContainsKey('Quarter')) {
        [void](YearLength $WeekYear)
        NthWeekdayOfQuarter $Quarter $N $IsoWeekday
    } else {
        NthWeekdayOfYear $WeekYear $N $IsoWeekday
    }
}

function Get-EmtNextQuarterly {
    <#
    .SYNOPSIS
    The start (00:00 UTC) of the next Nth-weekday-of-the-quarter strictly after an instant (default now).
    .DESCRIPTION
    "Every third Monday of the quarter" is -N 3 -IsoWeekday 1; it falls on days 014, 105, 196 and 287
    of every week-year. -N -1 is the last. -Count gives that many in a row. Returns DateTimeOffset
    values, or integers with -AsUnixNanoseconds, or stamps with -AsStamp.
    .EXAMPLE
    Get-EmtNextQuarterly -N 3 -IsoWeekday 1 -Count 4 -AsStamp
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0, ValueFromPipeline = $true)][object]$After,
        [Parameter(Mandatory = $true)][ValidateScript({ $_ -ne 0 -and $_ -ge -13 -and $_ -le 13 })][int]$N,
        [Parameter(Mandatory = $true)][ValidateRange(1, 7)][int]$IsoWeekday,
        [ValidateRange(1, 1000)][int]$Count = 1,
        [switch]$AsUnixNanoseconds,
        [switch]$AsStamp
    )
    process {
        $t = if ($null -ne $After) { InstantToUnixNs $After } else { NowUnixNs }
        for ($i = 0; $i -lt $Count; $i++) {
            $t = NextQuarterly $t $N $IsoWeekday
            if ($AsUnixNanoseconds) { $t }
            elseif ($AsStamp) { FormatInstant $t 'Date' 0 }
            else { UnixNsToDateTimeOffset $t }
        }
    }
}

function Get-EmtWeekYear {
    <#
    .SYNOPSIS
    Describes a week-year: where it starts, how long it is (364 or 371 days).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [bigint]$WeekYear
    )
    process {
        $start = YearStart $WeekYear
        $len = [int](YearLength $WeekYear)
        [pscustomobject]@{
            PSTypeName   = 'EarthMetricTime.WeekYear'
            WeekYear     = Narrow $WeekYear
            StartUnixDay = Narrow $start
            Length       = $len
            LongYear     = ($len -eq 371)
            Weeks        = [int](FloorDiv $len 7)
        }
    }
}

function Add-EmtWeekYear {
    <#
    .SYNOPSIS
    "N years later": the same day number N week-years on.
    .DESCRIPTION
    A leap-week day (364-370) that lands in a short year clamps to day 363; with -Strict it throws instead.
    Give -WeekYear and -Day, or pipe a stamp / DateTime / DateTimeOffset (the time of day is kept and an
    instant is returned as unix nanoseconds in the result's UnixNanoseconds property).
    #>
    [CmdletBinding(DefaultParameterSetName = 'Fields')]
    param(
        [Parameter(ParameterSetName = 'Fields', Mandatory = $true)][bigint]$WeekYear,
        [Parameter(ParameterSetName = 'Fields', Mandatory = $true)][int]$Day,
        [Parameter(ParameterSetName = 'Instant', Mandatory = $true, ValueFromPipeline = $true)][object]$Date,
        [Parameter(Mandatory = $true, Position = 0)][bigint]$Years,
        [switch]$Strict
    )
    process {
        $nsOfDay = [bigint]::Zero
        if ($PSCmdlet.ParameterSetName -eq 'Instant') {
            $f = FieldsFromUnixNs (InstantToUnixNs $Date)
            $WeekYear = $f.WeekYear; $Day = $f.Day; $nsOfDay = [bigint]$f.NsOfDay
        }
        $len = YearLength $WeekYear
        if ($Day -lt 0 -or $Day -ge $len) { throw [System.ArgumentOutOfRangeException]::new('Day', 'day out of range for year') }
        $y = $WeekYear + $Years
        $d = $Day
        $clamped = $false
        if ($d -ge (YearLength $y)) {
            if ($Strict) { throw [System.ArgumentOutOfRangeException]::new('Years', 'no such day in target year') }
            $d = 363
            $clamped = $true
        }
        [pscustomobject]@{
            WeekYear        = Narrow $y
            Day             = $d
            Clamped         = $clamped
            UnixNanoseconds = ToUnixNs $y $d $nsOfDay
        }
    }
}

# ---------------------------------------------------------------- public: set the clock

function ResolveTarget([string]$text, [bigint]$relativeToNs) {
    # a stamp / restricted form / day count names an instant; a time alone means "today (UTC) at"
    if ($script:RxTime.IsMatch($text)) {
        $day = FloorDiv $relativeToNs $script:NsPerDay
        return $day * $script:NsPerDay + (ParseTime $text)
    }
    return ParseInstant $text
}

function Set-EmtDate {
    <#
    .SYNOPSIS
    Sets the system clock from an EMT stamp ('2026@346.534') or a time alone ('534emt' = today, UTC date).
    .DESCRIPTION
    Wraps Set-Date. Supports -WhatIf (prints exactly what would be set and changes nothing) and -Confirm.
    Always returns a plan object; its Applied property says whether the clock was changed.
    Needs an elevated session on Windows (root elsewhere). The Windows Time service (w32time) or any other
    time synchroniser will pull the clock back at its next sync; see the README.
    .EXAMPLE
    Set-EmtDate 2026@346.534 -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Stamp,
        # the day used with a time alone; defaults to now
        [DateTimeOffset]$RelativeTo = [DateTimeOffset]::UtcNow
    )
    $ns = ResolveTarget $Stamp (InstantToUnixNs $RelativeTo)
    $target = UnixNsToDateTimeOffset $ns
    $plan = [pscustomobject]@{
        PSTypeName      = 'EarthMetricTime.SetPlan'
        Stamp           = FormatInstant $ns 'Stamp' 5
        Utc             = $target.UtcDateTime
        Local           = $target.LocalDateTime
        UnixNanoseconds = $ns
        Applied         = $false
    }
    $what = 'set the system clock to {0} = {1} UTC (local {2})' -f $plan.Stamp,
        $target.UtcDateTime.ToString('yyyy-MM-ddTHH:mm:ss.fffffff', $script:Inv),
        $target.LocalDateTime.ToString('yyyy-MM-ddTHH:mm:ss.fffffff', $script:Inv)
    if ($PSCmdlet.ShouldProcess('system clock', $what)) {
        # Set-Date takes local wall-clock fields. -Confirm/-WhatIf were already handled above.
        Set-Date -Date $target.LocalDateTime -Confirm:$false -WhatIf:$false -ErrorAction Stop | Out-Null
        $plan.Applied = $true
    }
    $plan
}

# ---------------------------------------------------------------- public: prompt

function Get-EmtPromptString {
    <#
    .SYNOPSIS
    Returns a prompt string with the EMT clock, e.g. '[@346.534] PS C:\src> '. Display only.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [ValidateSet('Short', 'Stamp', 'Time', 'Clock')][string]$Form = 'Short',
        [ValidateRange(0, 18)][int]$Precision = 3,
        [object]$Date
    )
    $ns = if ($null -ne $Date) { InstantToUnixNs $Date } else { NowUnixNs }
    $nest = '>' * ($NestedPromptLevel + 1)
    '[{0}] PS {1}{2} ' -f (FormatInstant $ns $Form $Precision), $ExecutionContext.SessionState.Path.CurrentLocation, $nest
}

function Enable-EmtPrompt {
    <#
    .SYNOPSIS
    Replaces the session's prompt with one that shows the EMT clock. Undo with Disable-EmtPrompt.
    .DESCRIPTION
    Affects only the current session. To keep it, add 'Import-Module EarthMetricTime; Enable-EmtPrompt'
    to your $PROFILE; to undo that, delete the line.
    #>
    [CmdletBinding()]
    param(
        [ValidateSet('Short', 'Stamp', 'Time', 'Clock')][string]$Form = 'Short',
        [ValidateRange(0, 18)][int]$Precision = 3
    )
    if ($null -eq $script:SavedPrompt) {
        $existing = Get-Item -Path Function:\prompt -ErrorAction SilentlyContinue
        $script:SavedPrompt = if ($existing) { $existing.ScriptBlock } else { { "PS $($ExecutionContext.SessionState.Path.CurrentLocation)$('>' * ($NestedPromptLevel + 1)) " } }
    }
    $body = "EarthMetricTime\Get-EmtPromptString -Form $Form -Precision $Precision"
    Set-Item -Path Function:\global:prompt -Value ([scriptblock]::Create($body))
}

function Disable-EmtPrompt {
    <#
    .SYNOPSIS
    Restores the prompt that was active before Enable-EmtPrompt.
    #>
    [CmdletBinding()]
    param()
    if ($null -ne $script:SavedPrompt) {
        Set-Item -Path Function:\global:prompt -Value $script:SavedPrompt
        $script:SavedPrompt = $null
    }
}

# ---------------------------------------------------------------- public: Task Scheduler

function ConvertTo-EmtTriggerTime {
    <#
    .SYNOPSIS
    Turns an EMT time of day ('250emt'), optionally on one EMT weekday, into what a scheduler needs.
    .DESCRIPTION
    Pure calculation, works on every platform. EMT has no time zones, so the schedule is fixed in UTC:
    '250emt' is 06:00:00 UTC every day, whatever the local zone or daylight-saving state.
    Task Scheduler works in whole seconds; a milliday is 86.4 s, so most EMT times fall between
    seconds. TriggerUtcTimeOfDay is rounded UP to the next whole second, so a task never fires
    before the instant it is named for (at most 1 s after).
    Weekday: 0 = Monday ... 6 = Sunday (EMT numbering).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [string]$Time,
        [ValidateRange(0, 6)][int]$Weekday,
        [DateTimeOffset]$RelativeTo = [DateTimeOffset]::UtcNow
    )
    process {
        $nsOfDay = ParseTime $Time
        $nowNs = InstantToUnixNs $RelativeTo
        $day = FloorDiv $nowNs $script:NsPerDay
        $second = [bigint]1000000000
        # ceil to the second, in integers
        $trigOfDay = (FloorDiv ($nsOfDay + $second - 1) $second) * $second
        $hasWeekday = $PSBoundParameters.ContainsKey('Weekday')
        $next = $day * $script:NsPerDay + $trigOfDay
        while ($next -le $nowNs -or ($hasWeekday -and (WeekdayOfUnixDay (FloorDiv ($next - $trigOfDay) $script:NsPerDay)) -ne $Weekday)) {
            $next = $next + $script:NsPerDay
        }
        $nextDto = UnixNsToDateTimeOffset $next
        [pscustomobject]@{
            PSTypeName          = 'EarthMetricTime.TriggerTime'
            Time                = $Time
            NsOfDay             = [long]$nsOfDay
            UtcTimeOfDay        = [TimeSpan]::new([long][bigint]::Divide($nsOfDay, 100))
            TriggerUtcTimeOfDay = [TimeSpan]::new([long][bigint]::Divide($trigOfDay, 100))
            Weekday             = if ($hasWeekday) { $Weekday } else { $null }
            NextUtc             = $nextDto
            NextLocal           = $nextDto.LocalDateTime
            # the 'Z' makes Task Scheduler keep the trigger on UTC ("Synchronize across time zones")
            StartBoundary       = $nextDto.UtcDateTime.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", $script:Inv)
        }
    }
}

function New-EmtScheduledTaskTrigger {
    <#
    .SYNOPSIS
    WINDOWS ONLY. Creates a Task Scheduler trigger for "every day at 250emt" or
    "every EMT weekday N at 250emt", pinned to UTC so that daylight saving does not move it.
    .EXAMPLE
    $t = New-EmtScheduledTaskTrigger 250emt
    Register-ScheduledTask -TaskName 'Quarter-day chime' -Trigger $t -Action (New-ScheduledTaskAction -Execute 'msg.exe' -Argument '* 250emt')
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)][string]$Time,
        [ValidateRange(0, 6)][int]$Weekday
    )
    $isWin = ($PSVersionTable.PSVersion.Major -lt 6) -or $IsWindows
    if (-not $isWin -or -not (Get-Command New-ScheduledTaskTrigger -ErrorAction SilentlyContinue)) {
        throw [System.PlatformNotSupportedException]::new('New-EmtScheduledTaskTrigger needs the Windows ScheduledTasks module; ConvertTo-EmtTriggerTime works everywhere')
    }
    $args2 = @{ Time = $Time }
    if ($PSBoundParameters.ContainsKey('Weekday')) { $args2.Weekday = $Weekday }
    $tt = ConvertTo-EmtTriggerTime @args2
    if ($PSBoundParameters.ContainsKey('Weekday')) {
        # Task Scheduler applies DaysOfWeek to the LOCAL date of the trigger instant, even when
        # StartBoundary is written in UTC (observed on Windows Server 2025: EMT weekday 0 at
        # 100emt from the Pacific zone ran on EMT weekday 1 when the UTC weekday was passed).
        # So pass the local weekday of the next run. If daylight saving later moves that
        # instant across local midnight the weekday shifts with it; re-create the trigger then.
        $trigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek $tt.NextLocal.DayOfWeek -At $tt.NextLocal
    } else {
        $trigger = New-ScheduledTaskTrigger -Daily -At $tt.NextLocal
    }
    $trigger.StartBoundary = $tt.StartBoundary
    $trigger
}

Export-ModuleMember -Function @(
    'Get-EmtDate', 'ConvertTo-EmtStamp', 'ConvertFrom-EmtStamp', 'ConvertFrom-EmtTime',
    'Format-EmtDuration', 'ConvertFrom-EmtDuration', 'Get-EmtSpokenTime', 'Get-EmtWeekYear', 'Add-EmtWeekYear', 'Set-EmtDate',
    'ConvertTo-EmtWords', 'ConvertFrom-EmtWords', 'Get-EmtUnit', 'ConvertTo-EmtDurationWords', 'ConvertFrom-EmtDurationWords', 'Get-EmtNthWeekday', 'Get-EmtNextQuarterly',
    'Get-EmtPromptString', 'Enable-EmtPrompt', 'Disable-EmtPrompt',
    'ConvertTo-EmtTriggerTime', 'New-EmtScheduledTaskTrigger'
)
