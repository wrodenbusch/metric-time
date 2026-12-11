# Pester 5 tests for the EarthMetricTime module. Reads the FULL vectors/vectors.json from the repo root.
# Run with tests/run-tests.sh (docker) or tests/Invoke-Tests.ps1 (any PowerShell 7).

BeforeAll {
    $script:Root = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
    Import-Module (Join-Path $PSScriptRoot '../EarthMetricTime/EarthMetricTime.psd1') -Force
    $vectorText = [System.IO.File]::ReadAllText((Join-Path $script:Root 'vectors/vectors.json'), [System.Text.Encoding]::UTF8)
    if ($PSVersionTable.PSVersion.Major -ge 6) {
        $script:V = $vectorText | ConvertFrom-Json
    } else {
        # Windows PowerShell 5.1: ConvertFrom-Json refuses input over 2 MB (the file is about 4 MB).
        # Use the serializer underneath it with the limit lifted. It yields dictionaries and arrays,
        # whose keys PowerShell reads with the same dot syntax. Ran under 5.1.26100 on Windows Server 2025.
        Add-Type -AssemblyName System.Web.Extensions
        $js = New-Object System.Web.Script.Serialization.JavaScriptSerializer
        $js.MaxJsonLength = [int]::MaxValue
        $script:V = $js.DeserializeObject($vectorText)
    }
    $script:NsPerDay = [bigint]86400000000000
    function Big([string]$s) { [bigint]::Parse($s, [cultureinfo]::InvariantCulture) }
    function Report([string]$name, [int]$n) { Write-Host ("    vectors: {0,-28} {1,6} checked" -f $name, $n) }
}

Describe 'vectors.json' {
    It 'has the expected shape' {
        $V.instants.Count | Should -Be 6576
        $V.parse_ok.Count | Should -BeGreaterThan 0
        $V.parse_bad.Count | Should -BeGreaterThan 0
        $V.spec_version | Should -Be '1.0-draft7'
        foreach ($k in 'roundtrip', 'duration_ok', 'duration_bad', 'duration_roundtrip', 'spoken', 'words', 'words_bad', 'recur_quarter', 'recur_year', 'next_quarterly', 'units', 'duration_units', 'duration_words', 'duration_words_ok', 'duration_words_bad', 'moons', 'moons_bad') { $V.$k.Count | Should -BeGreaterThan 0 }
    }

    It 'instants: every field of every row (bigint path)' {
        $bad = [System.Collections.Generic.List[string]]::new()
        $n = 0
        foreach ($r in $V.instants) {
            $ns = Big $r.unix_ns
            $f = Get-EmtDate -UnixNanoseconds $ns
            $n++
            if ($f.WeekYear -ne $r.week_year -or $f.Day -ne $r.day -or $f.NsOfDay -ne (Big $r.ns_of_day) -or
                $f.Weekday -ne $r.weekday -or $f.Week -ne $r.week -or $f.Quarter -ne $r.quarter -or
                $f.LeapWeek -ne $r.leap_week -or $f.LongYear -ne $r.long_year -or $f.MjdDay -ne $r.mjd_day -or
                $f.UnixNanoseconds -ne $ns) {
                $bad.Add($r.unix_ns)
            }
        }
        Report 'instants (fields)' $n
        $n | Should -Be $V.instants.Count
        $bad | Should -BeNullOrEmpty
    }

    It 'instants: every written form of every row' {
        $forms = @(
            @('date', 'Date', 0), @('stamp3', 'Stamp', 3), @('stamp5', 'Stamp', 5), @('stamp9', 'Stamp', 9),
            @('restricted3', 'Restricted', 3), @('url3', 'Url', 3), @('short3', 'Short', 3),
            @('time3', 'Time', 3), @('time5', 'Time', 5), @('clock3', 'Clock', 3), @('clock5', 'Clock', 5),
            @('mjd0', 'Mjd', 0), @('mjd3', 'Mjd', 3), @('mjd5', 'Mjd', 5)
        )
        $bad = [System.Collections.Generic.List[string]]::new()
        $n = 0
        foreach ($r in $V.instants) {
            $ns = Big $r.unix_ns
            foreach ($fm in $forms) {
                $got = ConvertTo-EmtStamp -UnixNanoseconds $ns -Form $fm[1] -Precision $fm[2]
                $n++
                if ($got -cne $r.($fm[0])) { $bad.Add("$($r.unix_ns) $($fm[0]): $got") }
            }
        }
        Report 'instants (14 forms each)' $n
        $n | Should -Be ($V.instants.Count * 14)
        $bad | Should -BeNullOrEmpty
    }

    It 'instants: default precisions are 5 (stamp, restricted, url, mjd), 3 (time, clock, short), 0 (date)' {
        $r = $V.instants[100]; $ns = Big $r.unix_ns
        ConvertTo-EmtStamp -UnixNanoseconds $ns | Should -BeExactly $r.stamp5
        ConvertTo-EmtStamp -UnixNanoseconds $ns -Form Mjd | Should -BeExactly $r.mjd5
        ConvertTo-EmtStamp -UnixNanoseconds $ns -Form Time | Should -BeExactly $r.time3
        ConvertTo-EmtStamp -UnixNanoseconds $ns -Form Clock | Should -BeExactly $r.clock3
        ConvertTo-EmtStamp -UnixNanoseconds $ns -Form Short | Should -BeExactly $r.short3
        ConvertTo-EmtStamp -UnixNanoseconds $ns -Form Date | Should -BeExactly $r.date
        Get-EmtDate -UnixNanoseconds $ns -Format Stamp | Should -BeExactly $r.stamp5
    }

    It 'instants: parse(format(t, p)) <= t < parse(format(t, p)) + 10^-p day, for stamp9, restricted3, url3, mjd5' {
        $bad = [System.Collections.Generic.List[string]]::new()
        $n = 0
        foreach ($r in $V.instants) {
            $ns = Big $r.unix_ns
            foreach ($c in @(@('stamp9', 9, $false), @('restricted3', 3, $false), @('url3', 3, $true), @('mjd5', 5, $false))) {
                $p = ConvertFrom-EmtStamp $r.($c[0]) -Url:$c[2] -AsUnixNanoseconds
                $w = [bigint]::Divide($NsPerDay, [bigint]::Pow(10, $c[1]))
                $n++
                if (-not ($p -le $ns -and $ns -lt $p + $w)) { $bad.Add("$($r.unix_ns) $($c[0])") }
            }
        }
        Report 'instants (round trips)' $n
        $bad | Should -BeNullOrEmpty
    }

    It 'instants: DateTimeOffset and DateTime adapters on every row inside years 0001-9999 (100 ns ticks)' {
        $epoch = [bigint]621355968000000000
        $max = [bigint][DateTime]::MaxValue.Ticks
        $bad = [System.Collections.Generic.List[string]]::new()
        $n = 0; $skipped = 0
        foreach ($r in $V.instants) {
            $ns = Big $r.unix_ns
            $q = [bigint]::Divide($ns, 100); if ($ns.Sign -lt 0 -and -not ($ns % 100).IsZero) { $q -= 1 }
            $ticks = $q + $epoch
            if ($ticks -lt 0 -or $ticks -gt $max) { $skipped++; continue }
            $n++
            $dto = [DateTimeOffset]::new([long]$ticks, [TimeSpan]::Zero)
            $f = Get-EmtDate $dto
            $f2 = Get-EmtDate $dto.UtcDateTime
            $tickNs = (Big $r.ns_of_day) - ((Big $r.ns_of_day) % 100)
            if ($f.WeekYear -ne $r.week_year -or $f.Day -ne $r.day -or $f.NsOfDay -ne $tickNs -or
                $f.Weekday -ne $r.weekday -or $f.MjdDay -ne $r.mjd_day -or $f2.UnixNanoseconds -ne $f.UnixNanoseconds -or
                ($dto | ConvertTo-EmtStamp -Precision 9) -cne $r.stamp9 -or
                ($dto.UtcDateTime | ConvertTo-EmtStamp -Precision 3) -cne $r.stamp3) { $bad.Add($r.unix_ns); continue }
            # and back: the stamp parses to a DateTimeOffset at or before the instant, within 10^-9 day
            $back = ConvertFrom-EmtStamp $r.stamp9
            $d = $dto.UtcTicks - $back.UtcTicks
            if ($d -lt 0 -or $d -ge 864) { $bad.Add("back $($r.unix_ns)") }
        }
        Report 'instants (DateTime range)' $n
        Report 'instants (outside, skipped)' $skipped
        ($n + $skipped) | Should -Be $V.instants.Count
        $n | Should -BeGreaterThan 1000
        $bad | Should -BeNullOrEmpty
    }

    It 'parse_ok' {
        $n = 0
        foreach ($c in $V.parse_ok) {
            ConvertFrom-EmtStamp $c.input -AsUnixNanoseconds | Should -Be (Big $c.unix_ns) -Because $c.input
            $n++
        }
        Report 'parse_ok' $n
        $n | Should -Be $V.parse_ok.Count
    }

    It 'parse_bad: every string is rejected' {
        $n = 0
        foreach ($s in $V.parse_bad) {
            { ConvertFrom-EmtStamp $s -AsUnixNanoseconds } | Should -Throw -Because "'$s' must be rejected"
            $n++
        }
        Report 'parse_bad' $n
        $n | Should -Be $V.parse_bad.Count
    }

    It 'parse_url_ok' {
        $n = 0
        foreach ($c in $V.parse_url_ok) {
            ConvertFrom-EmtStamp $c.input -Url -AsUnixNanoseconds | Should -Be (Big $c.unix_ns) -Because $c.input
            $n++
        }
        Report 'parse_url_ok' $n
        $n | Should -Be $V.parse_url_ok.Count
    }

    It 'time_ok' {
        $n = 0
        foreach ($c in $V.time_ok) {
            ConvertFrom-EmtTime $c.input -AsNanoseconds | Should -Be (Big $c.ns_of_day) -Because $c.input
            $n++
        }
        Report 'time_ok' $n
        $n | Should -Be $V.time_ok.Count
    }

    It 'time_bad: every string is rejected' {
        $n = 0
        foreach ($s in $V.time_bad) {
            { ConvertFrom-EmtTime $s -AsNanoseconds } | Should -Throw -Because "'$s' must be rejected"
            $n++
        }
        Report 'time_bad' $n
        $n | Should -Be $V.time_bad.Count
    }

    It 'years: start and length of every week-year' {
        $bad = [System.Collections.Generic.List[string]]::new()
        $n = 0
        foreach ($c in $V.years) {
            $y = Get-EmtWeekYear $c.week_year
            $n++
            if ($y.StartUnixDay -ne $c.start_unix_day -or $y.Length -ne $c.length -or $y.LongYear -ne ($c.length -eq 371)) { $bad.Add("$($c.week_year)") }
        }
        Report 'years' $n
        $n | Should -Be $V.years.Count
        $bad | Should -BeNullOrEmpty
    }

    It 'plus_years: clamp mode and strict mode' {
        $n = 0
        foreach ($c in $V.plus_years) {
            $r = Add-EmtWeekYear -WeekYear $c.week_year -Day $c.day -Years $c.years
            $r.WeekYear | Should -Be $c.result_week_year
            $r.Day | Should -Be $c.result_day
            $r.Clamped | Should -Be $c.clamped
            if ($c.clamped) {
                { Add-EmtWeekYear -WeekYear $c.week_year -Day $c.day -Years $c.years -Strict } | Should -Throw
            } else {
                (Add-EmtWeekYear -WeekYear $c.week_year -Day $c.day -Years $c.years -Strict).Day | Should -Be $c.result_day
            }
            $n++
        }
        Report 'plus_years' $n
        $n | Should -Be $V.plus_years.Count
    }

    It 'durations' {
        $n = 0
        foreach ($c in $V.durations) {
            $ns = Big $c.ns
            Format-EmtDuration -Nanoseconds $ns -Unit d -Precision 3 | Should -BeExactly $c.d3
            Format-EmtDuration -Nanoseconds $ns -Unit d -Precision 6 | Should -BeExactly $c.d6
            Format-EmtDuration -Nanoseconds $ns -Unit md -Precision 1 | Should -BeExactly $c.md1
            Format-EmtDuration -Nanoseconds $ns -Unit md -Precision 0 | Should -BeExactly $c.md0
            Format-EmtDuration -Nanoseconds $ns -Unit ud -Precision 0 | Should -BeExactly $c.ud0
            $n++
        }
        Report 'durations' $n
        $n | Should -Be $V.durations.Count
    }

    It 'roundtrip: 12, 14 and 18 digits parse to the earliest instant in the interval; 14+ are exact' {
        $n = 0
        $bad = [System.Collections.Generic.List[string]]::new()
        foreach ($r in $V.roundtrip) {
            $ns = Big $r.unix_ns
            foreach ($p in 12, 14, 18) {
                $want = Big $r."parsed$p"
                $st = $r."stamp$p"; $mj = $r."mjd$p"
                if ((ConvertFrom-EmtStamp $st -AsUnixNanoseconds) -ne $want) { $bad.Add("parse $st") }
                if ((ConvertFrom-EmtStamp $mj -AsUnixNanoseconds) -ne $want) { $bad.Add("parse $mj") }
                if ((ConvertTo-EmtStamp -UnixNanoseconds $ns -Precision $p) -cne $st) { $bad.Add("format $st") }
                if ((ConvertTo-EmtStamp -UnixNanoseconds $ns -Form Mjd -Precision $p) -cne $mj) { $bad.Add("format $mj") }
                # format(parse(s), p) = s
                if ((ConvertTo-EmtStamp -UnixNanoseconds $want -Precision $p) -cne $st) { $bad.Add("format(parse) $st") }
                if ((ConvertTo-EmtStamp -UnixNanoseconds $want -Form Mjd -Precision $p) -cne $mj) { $bad.Add("format(parse) $mj") }
                if ($want -gt $ns) { $bad.Add("parsed$p > t for $($r.unix_ns)") }
            }
            if ((Big $r.parsed14) -ne $ns -or (Big $r.parsed18) -ne $ns) { $bad.Add("14+ digits not exact: $($r.unix_ns)") }
            $nsOfDay = (($ns % $NsPerDay) + $NsPerDay) % $NsPerDay
            if ((ConvertFrom-EmtTime $r.time18 -AsNanoseconds) -ne $nsOfDay) { $bad.Add("parse $($r.time18)") }
            if ((ConvertTo-EmtStamp -UnixNanoseconds $ns -Form Time -Precision 18) -cne $r.time18) { $bad.Add("format $($r.time18)") }
            $n++
        }
        Report 'roundtrip' $n
        $n | Should -Be 407
        $bad | Should -BeNullOrEmpty
    }

    It 'duration_ok' {
        $n = 0
        foreach ($c in $V.duration_ok) {
            ConvertFrom-EmtDuration $c.input -AsNanoseconds | Should -Be (Big $c.ns) -Because $c.input
            $n++
        }
        Report 'duration_ok' $n
        $n | Should -Be $V.duration_ok.Count
    }

    It 'duration_bad: every string is rejected' {
        $n = 0
        foreach ($s in $V.duration_bad) {
            { ConvertFrom-EmtDuration $s -AsNanoseconds } | Should -Throw -Because "'$s' must be rejected"
            $n++
        }
        Report 'duration_bad' $n
        $n | Should -Be $V.duration_bad.Count
    }

    It 'duration_roundtrip: d18, d14, md15, ud12 are exact; d6 parses to parsed_d6' {
        $n = 0
        $bad = [System.Collections.Generic.List[string]]::new()
        foreach ($r in $V.duration_roundtrip) {
            $ns = Big $r.ns
            foreach ($k in @(@('d18', 'd', 18), @('d14', 'd', 14), @('md15', 'md', 15), @('ud12', 'ud', 12), @('d6', 'd', 6))) {
                $key = $k[0]; $text = $r.$key; $want = Big $r."parsed_$key"
                if ((Format-EmtDuration -Nanoseconds $ns -Unit $k[1] -Precision $k[2]) -cne $text) { $bad.Add("format $key of $($r.ns)") }
                if ((ConvertFrom-EmtDuration $text -AsNanoseconds) -ne $want) { $bad.Add("parse $text") }
                if ((Format-EmtDuration -Nanoseconds $want -Unit $k[1] -Precision $k[2]) -cne $text) { $bad.Add("format(parse) $text") }
                if ($key -ne 'd6' -and $want -ne $ns) { $bad.Add("$key not exact for $($r.ns)") }
            }
            $n++
        }
        Report 'duration_roundtrip' $n
        $n | Should -Be 200
        $bad | Should -BeNullOrEmpty
    }

    It 'spoken: all 1000 times' {
        $n = 0
        $bad = [System.Collections.Generic.List[string]]::new()
        foreach ($c in $V.spoken) {
            if ((Get-EmtSpokenTime -Millidays $c.millidays) -cne $c.text) { $bad.Add("$($c.millidays)") }
            $n++
        }
        Report 'spoken' $n
        $n | Should -Be 1000
        $bad | Should -BeNullOrEmpty
    }

    It 'instants: the 1-based labels agree with the 0-based fields on every row' {
        $bad = [System.Collections.Generic.List[string]]::new()
        foreach ($r in $V.instants) {
            $f = Get-EmtDate -UnixNanoseconds (Big $r.unix_ns)
            $q = if ($r.leap_week) { $null } else { $r.quarter + 1 }
            $wq = if ($r.leap_week) { $null } else { [int][math]::Floor(($r.day % 91) / 7) + 1 }
            if ($f.IsoWeek -ne $r.week + 1 -or $f.IsoWeekday -ne $r.weekday + 1 -or $f.QuarterNumber -ne $q -or
                $f.WeekOfQuarter -ne $wq) { $bad.Add($r.unix_ns) }
        }
        $bad | Should -BeNullOrEmpty
    }

    It 'words: labels, all six styles, and reading back (draft 6)' {
        $styles = @(@('day', 'Day'), @('quarter', 'Quarter'), @('season', 'Season'), @('year', 'Year'), @('week', 'Week'), @('display', 'Display'))
        $bad = [System.Collections.Generic.List[string]]::new()
        $n = 0
        foreach ($r in $V.words) {
            $day = [int]($r.day.Split(' ')[-1])
            foreach ($st in $styles) {
                $got = ConvertTo-EmtWords -WeekYear $r.week_year -Day $day -Style $st[1]
                if ($got -cne $r.($st[0])) { $bad.Add("$($r.day) $($st[1]): $got") }
                if ($st[0] -eq 'display') { continue }
                $back = ConvertFrom-EmtWords $r.($st[0])
                if ($back.WeekYear -ne $r.week_year -or $back.Day -ne $day) { $bad.Add("read $($r.($st[0]))") }
            }
            $back = ConvertFrom-EmtWords $r.quarter
            if ($back.IsoWeek -ne $r.iso_week -or $back.IsoWeekday -ne $r.iso_weekday -or $back.QuarterNumber -ne $r.quarter_number -or
                $back.WeekOfQuarter -ne $r.week_of_quarter -or $back.WeekdayName -cne $r.weekday_name -or $back.LeapWeek -ne $r.leap_week) {
                $bad.Add("labels $($r.day)")
            }
            if ($r.season.Contains(' of Fall ')) {
                $back = ConvertFrom-EmtWords $r.season.Replace(' of Fall ', ' of Autumn ')
                if ($back.Day -ne $day) { $bad.Add("Autumn $($r.season)") }
            }
            $n++
        }
        Report 'words' $n
        $n | Should -Be $V.words.Count
        $bad | Should -BeNullOrEmpty
    }

    It 'words_bad: every string is rejected' {
        $n = 0
        foreach ($s in $V.words_bad) {
            { ConvertFrom-EmtWords $s } | Should -Throw -ExceptionType ([System.FormatException])
            $n++
        }
        Report 'words_bad' $n
    }

    It 'recur_quarter and recur_year' {
        $bad = [System.Collections.Generic.List[string]]::new()
        foreach ($r in $V.recur_quarter) {
            $d = Get-EmtNthWeekday -WeekYear $r.week_year -Quarter $r.quarter_number -N $r.n -IsoWeekday $r.iso_weekday
            if ($d -ne $r.day) { $bad.Add("q $($r.week_year) $($r.quarter_number) $($r.n) $($r.iso_weekday): $d") }
        }
        foreach ($r in $V.recur_year) {
            $d = Get-EmtNthWeekday -WeekYear $r.week_year -N $r.n -IsoWeekday $r.iso_weekday
            if ($d -ne $r.day) { $bad.Add("y $($r.week_year) $($r.n) $($r.iso_weekday): $d") }
        }
        Report 'recur_quarter + recur_year' ($V.recur_quarter.Count + $V.recur_year.Count)
        $bad | Should -BeNullOrEmpty
    }

    It 'next_quarterly' {
        $bad = [System.Collections.Generic.List[string]]::new()
        foreach ($r in $V.next_quarterly) {
            $after = Big $r.after_unix_ns
            $got = Get-EmtNextQuarterly -After (ConvertTo-EmtStamp -UnixNanoseconds $after -Precision 18) -N $r.n -IsoWeekday $r.iso_weekday -AsUnixNanoseconds
            # the 18-digit stamp reads back to exactly the vector's nanosecond (14+ digits are exact)
            if ($got -ne (Big $r.next_unix_ns)) { $bad.Add($r.after_unix_ns) }
        }
        Report 'next_quarterly' $V.next_quarterly.Count
        $bad | Should -BeNullOrEmpty
    }
}

Describe 'vectors.json, draft 7' {
    It 'units: the five constants' {
        $n = 0
        foreach ($r in $V.units) {
            $u = Get-EmtUnit $r.name
            $u.Symbol | Should -BeExactly $r.symbol
            $u.Nanoseconds | Should -Be (Big $r.ns)
            ConvertFrom-EmtDuration ('1' + $r.symbol) -AsNanoseconds | Should -Be (Big $r.ns)
            $n++
        }
        Report 'units' $n
        $n | Should -Be 5
    }

    It 'duration_units: dd and cd, formatted and parsed' {
        $bad = [System.Collections.Generic.List[string]]::new()
        $n = 0
        foreach ($r in $V.duration_units) {
            $ns = Big $r.ns
            foreach ($k in @(@('dd', 0), @('dd', 3), @('dd', 13), @('cd', 0), @('cd', 2), @('cd', 12))) {
                $key = "$($k[0])$($k[1])"
                $text = $r.$key
                if ((Format-EmtDuration -Nanoseconds $ns -Unit $k[0] -Precision $k[1]) -cne $text) { $bad.Add("format $key of $($r.ns)") }
                if ((ConvertFrom-EmtDuration $text -AsNanoseconds) -ne (Big $r."parsed_$key")) { $bad.Add("parse $text") }
            }
            $n++
        }
        Report 'duration_units' $n
        $n | Should -Be $V.duration_units.Count
        $bad | Should -BeNullOrEmpty
    }

    It 'duration_words: 14 forms per row, each read back' {
        $forms = @(@('auto', 0, 'auto'), @('cd', 0, 'cd0'), @('cd', 2, 'cd2'), @('dd', 1, 'dd1'), @('d', 3, 'd3'), @('md', 0, 'md0'), @('ud', 0, 'ud0'))
        $bad = [System.Collections.Generic.List[string]]::new()
        $n = 0
        foreach ($r in $V.duration_words) {
            $ns = Big $r.ns
            foreach ($f in $forms) {
                foreach ($st in 'Short', 'Formal') {
                    $key = if ($f[0] -eq 'auto') { "auto_$($st.ToLowerInvariant())" } else { "$($st.ToLowerInvariant())_$($f[2])" }
                    $want = $r.$key
                    $got = ConvertTo-EmtDurationWords -Nanoseconds $ns -Unit $f[0] -Style $st -Precision $f[1]
                    if ($got -cne $want) { $bad.Add("$key of $($r.ns): $got") }
                    $null = ConvertFrom-EmtDurationWords $want -AsNanoseconds
                }
            }
            $n++
        }
        Report 'duration_words' $n
        $n | Should -Be $V.duration_words.Count
        $bad | Should -BeNullOrEmpty
    }

    It 'duration_words_ok' {
        $n = 0
        foreach ($c in $V.duration_words_ok) {
            ConvertFrom-EmtDurationWords $c.input -AsNanoseconds | Should -Be (Big $c.ns) -Because $c.input
            $n++
        }
        Report 'duration_words_ok' $n
        $n | Should -Be $V.duration_words_ok.Count
    }

    It 'duration_words_bad: every string is rejected' {
        $n = 0
        foreach ($s in $V.duration_words_bad) {
            { ConvertFrom-EmtDurationWords $s -AsNanoseconds } | Should -Throw -Because "'$s' must be rejected"
            $n++
        }
        Report 'duration_words_bad' $n
        $n | Should -Be $V.duration_words_bad.Count
    }

    It 'moons: labels, the moon style, and reading back' {
        $bad = [System.Collections.Generic.List[string]]::new()
        $n = 0
        foreach ($r in $V.moons) {
            $got = ConvertTo-EmtWords -WeekYear $r.week_year -Day $r.day -Style Moon
            if ($got -cne $r.words) { $bad.Add("words $($r.week_year) $($r.day): $got") }
            $back = ConvertFrom-EmtWords $r.words
            if ($back.WeekYear -ne $r.week_year -or $back.Day -ne $r.day -or $back.Moon -ne $r.moon -or $back.DayOfMoon -ne $r.day_of_moon) {
                $bad.Add("read $($r.words)")
            }
            $n++
        }
        Report 'moons' $n
        $n | Should -Be $V.moons.Count
        $bad | Should -BeNullOrEmpty
    }

    It 'moons_bad: every string is rejected' {
        $n = 0
        foreach ($s in $V.moons_bad) {
            { ConvertFrom-EmtWords $s } | Should -Throw -ExceptionType ([System.FormatException])
            $n++
        }
        Report 'moons_bad' $n
        $n | Should -Be $V.moons_bad.Count
    }

    It 'Get-EmtDate carries the moon; none in the leap week' {
        $f = Get-EmtDate '2026@346'
        $f.Moon | Should -Be 13
        $f.DayOfMoon | Should -Be 11
        (Get-EmtDate '2026@366').Moon | Should -BeNullOrEmpty
        (Get-EmtUnit CENTIDAY).TimeSpan | Should -Be ([TimeSpan]::new(0, 14, 24))
        ConvertTo-EmtDurationWords ([TimeSpan]::FromMinutes(30)) | Should -BeExactly '2 centi'
        ConvertFrom-EmtDurationWords '2 centi' | Should -Be ([TimeSpan]::FromSeconds(1728))
    }
}

Describe 'Weeks, quarters and dates in words (API)' {
    It 'Get-EmtDate carries the 1-based labels' {
        $f = Get-EmtDate '2026@346.534'
        $f.IsoWeek | Should -Be 50; $f.IsoWeekday | Should -Be 4; $f.QuarterNumber | Should -Be 4
        $f.WeekOfQuarter | Should -Be 11; $f.WeekdayName | Should -BeExactly 'Thursday'
        $l = Get-EmtDate '2026@366'
        $l.QuarterNumber | Should -BeNullOrEmpty; $l.WeekOfQuarter | Should -BeNullOrEmpty; $l.IsoWeek | Should -Be 53
    }
    It 'ConvertTo-EmtWords takes an instant, a stamp or now' {
        ConvertTo-EmtWords '2026@346.534' | Should -BeExactly 'the 11th Thursday of Q4 2026'
        ConvertTo-EmtWords '2026@346' -Style Display | Should -BeExactly ('Thursday ' + [char]0xB7 + ' week 50 ' + [char]0xB7 + ' Q4')
        [DateTimeOffset]::new(2027, 1, 1, 0, 0, 0, [TimeSpan]::Zero) | ConvertTo-EmtWords | Should -BeExactly 'leap Friday 2026'
        ConvertTo-EmtWords | Should -Match ' of Q[1-4] |^leap '
        { ConvertTo-EmtWords -WeekYear 2025 -Day 364 } | Should -Throw
    }
    It 'a date in words is accepted wherever an instant is' {
        ConvertTo-EmtStamp 'the 1st Thursday of Spring 2026' -Form Date | Should -BeExactly '2026@094'
        ConvertFrom-EmtWords '2026 day 346' -AsUnixNanoseconds | Should -Be (Big '1796860800000000000')
        (ConvertFrom-EmtWords 'leap Thursday 2026' -AsDateTimeOffset).ToString('yyyy-MM-dd') | Should -BeExactly '2026-12-31'
    }
    It 'Get-EmtNextQuarterly: every third Monday of the quarter is days 014, 105, 196, 287' {
        Get-EmtNextQuarterly '2026@346' -N 3 -IsoWeekday 1 -Count 4 -AsStamp | Should -Be @('2027@014', '2027@105', '2027@196', '2027@287')
        Get-EmtNextQuarterly '2027@014' -N 3 -IsoWeekday 1 -AsStamp | Should -BeExactly '2027@105'
        Get-EmtNextQuarterly '2026@346' -N -1 -IsoWeekday 5 -AsStamp | Should -BeExactly '2026@361'
        { Get-EmtNextQuarterly -N 0 -IsoWeekday 1 } | Should -Throw
        { Get-EmtNthWeekday -WeekYear 2025 -N 53 -IsoWeekday 7 } | Should -Throw
    }
}

Describe 'Durations and speech (API)' {
    It 'ConvertFrom-EmtDuration returns a TimeSpan, truncated toward zero' {
        ConvertFrom-EmtDuration '62.5md' | Should -Be ([TimeSpan]::FromMinutes(90))
        ConvertFrom-EmtDuration '-62.5md' | Should -Be ([TimeSpan]::FromMinutes(-90))
        (ConvertFrom-EmtDuration ('10' + [char]0xB5 + 'd')).Ticks | Should -Be 8640000
        (ConvertFrom-EmtDuration '-0.000000000000011574d').Ticks | Should -Be 0     # -1 ns
        { ConvertFrom-EmtDuration '123456789.123456789d' } | Should -Throw             # beyond TimeSpan
        ConvertFrom-EmtDuration '123456789.123456789d' -AsNanoseconds | Should -Be (Big '10666666580266666569600')
    }
    It 'Format-EmtDuration never writes the micro sign' {
        Format-EmtDuration -Nanoseconds 864000000 -Unit ud -Precision 0 | Should -BeExactly '10ud'
    }
    It 'Get-EmtSpokenTime speaks an instant, a time alone, or now' {
        Get-EmtSpokenTime '2026@346.534' | Should -BeExactly 'five thirty-four E M T'
        Get-EmtSpokenTime '505.99emt' | Should -BeExactly 'five oh five E M T'
        Get-EmtSpokenTime -UnixNanoseconds 0 | Should -BeExactly 'zero hundred E M T'
        Get-EmtSpokenTime ([DateTimeOffset]::new(2026, 12, 10, 6, 0, 0, [TimeSpan]::Zero)) | Should -BeExactly 'two fifty E M T'
        Get-EmtSpokenTime | Should -Match ' E M T$'
        { Get-EmtSpokenTime -Millidays 1000 } | Should -Throw
    }
}

Describe 'API rules' {
    It 'exposes no property or parameter called plain Year' {
        (Get-EmtDate).PSObject.Properties.Name | Should -Not -Contain 'Year'
        (Get-EmtDate).PSObject.Properties.Name | Should -Contain 'WeekYear'
        foreach ($cmd in Get-Command -Module EarthMetricTime) {
            $cmd.Parameters.Keys | Should -Not -Contain 'Year'
        }
    }
    It '1 January 2027 is 2026@368' {
        [DateTimeOffset]::new(2027, 1, 1, 0, 0, 0, [TimeSpan]::Zero) | ConvertTo-EmtStamp -Form Date | Should -BeExactly '2026@368'
    }
    It 'a local DateTime is converted through the instant' {
        $utc = [DateTime]::new(2026, 12, 10, 12, 48, 57, [DateTimeKind]::Utc)
        ($utc.ToLocalTime() | ConvertTo-EmtStamp -Precision 3) | Should -BeExactly ($utc | ConvertTo-EmtStamp -Precision 3)
    }
    It 'a time alone needs at least three digits' {
        { ConvertTo-EmtStamp -UnixNanoseconds 0 -Form Time -Precision 2 } | Should -Throw
        { ConvertTo-EmtStamp -UnixNanoseconds 0 -Form Clock -Precision 0 } | Should -Throw
    }
    It 'Get-EmtDate with no arguments is now' {
        $a = [DateTimeOffset]::UtcNow
        $f = Get-EmtDate
        $b = [DateTimeOffset]::UtcNow
        $t = (ConvertFrom-EmtStamp (ConvertTo-EmtStamp -UnixNanoseconds $f.UnixNanoseconds -Precision 18) )
        $t | Should -BeGreaterOrEqual $a.AddTicks(-1)
        $t | Should -BeLessOrEqual $b
    }
    It 'ConvertFrom-EmtStamp refuses instants DateTimeOffset cannot hold, but -AsUnixNanoseconds works' {
        { ConvertFrom-EmtStamp '10000@000.1' } | Should -Throw
        ConvertFrom-EmtStamp '10000@000.1' -AsUnixNanoseconds | Should -BeOfType [bigint]
    }
    It 'the SPEC 4.1 example stamps are accepted as stamps (the module contains no e-mail/URL/host validator to misfire)' {
        foreach ($s in '2026@346.534', '2026@046.534', '2026@100.5') {
            (ConvertFrom-EmtStamp $s -AsUnixNanoseconds) | Should -BeOfType [bigint]
        }
    }
}

Describe 'Set-EmtDate (dry run only; the real path is never executed here)' {
    BeforeAll {
        # Belt and braces: if the module ever reached Set-Date during these tests, it would hit this mock, not the clock.
        Mock -ModuleName EarthMetricTime Set-Date { throw 'Set-Date must not be called in tests' }
    }
    It '-WhatIf reports exactly what would be set and does not call Set-Date' {
        $plan = Set-EmtDate '2026@346.534' -WhatIf
        $plan.Applied | Should -BeFalse
        $plan.Stamp | Should -BeExactly '2026@346.53400'
        $plan.Utc | Should -Be ([DateTime]::new(2026, 12, 10, 12, 48, 57, 600, [DateTimeKind]::Utc))
        $plan.Utc.Kind | Should -Be 'Utc'
        $plan.UnixNanoseconds | Should -Be ([bigint]1796906937600000000)
        Should -Invoke -ModuleName EarthMetricTime Set-Date -Times 0 -Exactly
    }
    It 'a time alone means that time on the current UTC day' {
        $rel = [DateTimeOffset]::new(2026, 12, 10, 23, 59, 0, [TimeSpan]::Zero)
        $plan = Set-EmtDate '250emt' -RelativeTo $rel -WhatIf
        $plan.Utc | Should -Be ([DateTime]::new(2026, 12, 10, 6, 0, 0, [DateTimeKind]::Utc))
        $plan.Stamp | Should -BeExactly '2026@346.25000'
        # the UTC day, not the local day, even when the caller's offset puts them on another date
        $rel2 = [DateTimeOffset]::new(2026, 12, 11, 5, 0, 0, [TimeSpan]::FromHours(9))    # = 10 Dec 20:00 UTC
        (Set-EmtDate '250emt' -RelativeTo $rel2 -WhatIf).Stamp | Should -BeExactly '2026@346.25000'
        Should -Invoke -ModuleName EarthMetricTime Set-Date -Times 0 -Exactly
    }
    It 'rejects a bad stamp before doing anything' {
        { Set-EmtDate '2025@364' -WhatIf } | Should -Throw
        { Set-EmtDate '534' -WhatIf } | Should -Throw
        { Set-EmtDate '10000@000' -WhatIf } | Should -Throw
        Should -Invoke -ModuleName EarthMetricTime Set-Date -Times 0 -Exactly
    }
    It 'declares SupportsShouldProcess with high impact' {
        $cmd = Get-Command Set-EmtDate
        $cmd.Parameters.Keys | Should -Contain 'WhatIf'
        $cmd.Parameters.Keys | Should -Contain 'Confirm'
        $attr = $cmd.ScriptBlock.Attributes | Where-Object { $_ -is [System.Management.Automation.CmdletBindingAttribute] }
        $attr.ConfirmImpact | Should -Be 'High'
    }
}

Describe 'Prompt' {
    It 'Get-EmtPromptString shows the clock and the location' {
        $d = [DateTimeOffset]::new(2026, 12, 10, 12, 48, 57, 600, [TimeSpan]::Zero)
        Get-EmtPromptString -Date $d | Should -BeLike '`[@346.534`] PS *> '
        Get-EmtPromptString -Date $d -Form Stamp -Precision 5 | Should -BeLike '`[2026@346.53400`] PS *> '
        Get-EmtPromptString -Date $d -Form Time | Should -BeLike '`[534emt`] PS *> '
    }
    It 'Enable-EmtPrompt replaces the prompt and Disable-EmtPrompt restores it' {
        $before = (Get-Item Function:\prompt).ScriptBlock.ToString()
        Enable-EmtPrompt
        try {
            (& (Get-Item Function:\prompt).ScriptBlock) | Should -Match '^\[@[0-9]{3}\.[0-9]{3}\] PS .*> $'
            Enable-EmtPrompt -Form Time     # enabling twice must not lose the original
        } finally {
            Disable-EmtPrompt
        }
        (Get-Item Function:\prompt).ScriptBlock.ToString() | Should -BeExactly $before
    }
}

Describe 'Scheduling (pure part)' {
    BeforeAll { $script:Rel = [DateTimeOffset]::new(2026, 12, 13, 12, 0, 0, [TimeSpan]::Zero) }   # 2026@349.500, a Sunday (weekday 6)
    It '250emt is 06:00:00 UTC every day' {
        $t = ConvertTo-EmtTriggerTime '250emt' -RelativeTo $Rel
        $t.UtcTimeOfDay | Should -Be ([TimeSpan]::FromHours(6))
        $t.TriggerUtcTimeOfDay | Should -Be ([TimeSpan]::FromHours(6))
        $t.NextUtc | Should -Be ([DateTimeOffset]::new(2026, 12, 14, 6, 0, 0, [TimeSpan]::Zero))   # 06:00 today has passed
        $t.StartBoundary | Should -BeExactly '2026-12-14T06:00:00Z'
        $t.Weekday | Should -BeNullOrEmpty
    }
    It 'a time between seconds is rounded up, never early' {
        $t = ConvertTo-EmtTriggerTime '534emt' -RelativeTo $Rel
        $t.NsOfDay | Should -Be 46137600000000
        $t.UtcTimeOfDay | Should -Be ([TimeSpan]::new(0, 12, 48, 57, 600))
        $t.TriggerUtcTimeOfDay | Should -Be ([TimeSpan]::new(12, 48, 58))
        $t.StartBoundary | Should -BeExactly '2026-12-13T12:48:58Z'
    }
    It 'an EMT weekday picks the next such day (0 = Monday)' {
        (ConvertTo-EmtTriggerTime '000emt' -Weekday 0 -RelativeTo $Rel).StartBoundary | Should -BeExactly '2026-12-14T00:00:00Z'
        (ConvertTo-EmtTriggerTime '900emt' -Weekday 6 -RelativeTo $Rel).StartBoundary | Should -BeExactly '2026-12-13T21:36:00Z'
        (ConvertTo-EmtTriggerTime '100emt' -Weekday 6 -RelativeTo $Rel).StartBoundary | Should -BeExactly '2026-12-20T02:24:00Z'
        $n = ConvertTo-EmtTriggerTime '250emt' -Weekday 3 -RelativeTo $Rel
        (Get-EmtDate $n.NextUtc).Weekday | Should -Be 3
    }
    It 'rejects anything that is not a time alone' {
        { ConvertTo-EmtTriggerTime '250' } | Should -Throw
        { ConvertTo-EmtTriggerTime '2026@346.250' } | Should -Throw
    }
    It 'New-EmtScheduledTaskTrigger refuses cleanly where Task Scheduler does not exist' -Skip:($IsWindows -or $PSVersionTable.PSVersion.Major -lt 6) {
        { New-EmtScheduledTaskTrigger '250emt' } | Should -Throw -ExceptionType ([System.PlatformNotSupportedException])
    }
}
