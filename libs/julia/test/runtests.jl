using EarthMetricTime, Dates, Test
import JSON
import TimesDates

# The shared test suite, read from the repository (never copied).
const VECTORS = JSON.parsefile(joinpath(@__DIR__, "..", "..", "..", "vectors", "vectors.json"))
big128(s) = parse(Int128, s)
const DAYNS = Int128(NANOS_PER_DAY)

@testset "EarthMetricTime" begin

@testset "instants" begin
    rows = VECTORS["instants"]
    @test length(rows) == 6576
    bad = 0
    viadatetime = 0
    isoweeks = 0
    for r in rows
        ns = big128(r["unix_ns"])
        t = EMTInstant(unix_ns=ns)
        f = fields(t)
        want = (week_year=r["week_year"], day=r["day"], ns_of_day=parse(Int64, r["ns_of_day"]), weekday=r["weekday"],
                week=r["week"], quarter=r["quarter"], leap_week=r["leap_week"], long_year=r["long_year"],
                mjd_day=r["mjd_day"])
        single = (week_year=t.week_year, day=t.day, ns_of_day=t.ns_of_day, weekday=t.weekday, week=t.week,
                  quarter=t.quarter, leap_week=t.leap_week, long_year=t.long_year, mjd_day=t.mjd_day)
        texts = [datestamp(t) => "date", stamp(t, 0) => "date", stamp(t, 3) => "stamp3", stamp(t) => "stamp5",
                 string(t) => "stamp5", stamp(t, 9) => "stamp9", restricted(t, 3) => "restricted3",
                 urlstamp(t, 3) => "url3", shortstamp(t) => "short3", timeofday(t) => "time3",
                 timeofday(t, 5) => "time5", clockface(t) => "clock3", clockface(t, 5) => "clock5",
                 mjd(t, 0) => "mjd0", mjd(t, 3) => "mjd3", mjd(t) => "mjd5"]
        ok = f == want && single == want && t.unix_ns == ns && t.unix_day == r["mjd_day"] - 40587 &&
             all(got == r[key] for (got, key) in texts)
        # Every parseable form names an interval that contains the instant.
        for (key, p) in ("date" => 0, "stamp3" => 3, "stamp5" => 5, "stamp9" => 9, "restricted3" => 3,
                         "mjd0" => 0, "mjd3" => 3, "mjd5" => 5)
            diff = nsbetween(t, parse(EMTInstant, r[key]))
            ok &= 0 <= diff && diff * Int128(10)^p < DAYNS
        end
        ok &= tryparse(EMTInstant, r["url3"]) === nothing && parseurl(r["url3"]) == parse(EMTInstant, r["stamp3"])
        ok &= parsetime(r["time5"]) <= t.ns_of_day
        # Dates: exact to the millisecond, and Julia's own ISO week agrees.
        dt = DateTime(t)
        back = EMTInstant(dt)
        ok &= 0 <= nsbetween(t, back) < 1_000_000 && DateTime(back) == dt
        ok &= Dates.dayofweek(dt) - 1 == t.weekday
        # Dates.week is only compared for years >= 1: for earlier years it returns values
        # that disagree with the ISO 8601 rule and with every other implementation here.
        if t.week_year >= 1
            ok &= Dates.week(dt) == t.week + 1
            isoweeks += 1
        end
        ok &= Dates.year(Date(dt) + Day(3 - t.weekday)) == t.week_year   # the Thursday of the week
        ok &= EMTInstant(Date(t)) == EMTInstant(unix_ns=Int128(t.unix_day) * DAYNS) && Date(t) == Date(dt)
        td = TimesDates.TimeDate(t)
        ok &= EMTInstant(td) == t
        viadatetime += 1
        ok || (bad += 1; bad <= 5 && @error "row failed" unix_ns = r["unix_ns"])
    end
    @test bad == 0
    @info "instants: $(length(rows) - bad) of $(length(rows)) rows pass field-for-field, 0 skipped; $viadatetime checked against Dates (weekday, week-year) and round-tripped through DateTime and TimeDate; $isoweeks also against Dates.week (years >= 1)"
end

@testset "parse_ok, parse_bad, parse_url_ok, time_ok, time_bad" begin
    @test length(VECTORS["parse_ok"]) == 29
    for c in VECTORS["parse_ok"]
        @test parse(EMTInstant, c["input"]).unix_ns == big128(c["unix_ns"])
    end
    @test length(VECTORS["parse_bad"]) == 41
    for s in VECTORS["parse_bad"]
        @test_throws EMTFormatError parse(EMTInstant, s)
        @test tryparse(EMTInstant, s) === nothing
    end
    @test length(VECTORS["parse_url_ok"]) == 3
    for c in VECTORS["parse_url_ok"]
        @test parseurl(c["input"]).unix_ns == big128(c["unix_ns"])
    end
    @test length(VECTORS["time_ok"]) == 9
    for c in VECTORS["time_ok"]
        @test parsetime(c["input"]) == parse(Int64, c["ns_of_day"])
    end
    @test length(VECTORS["time_bad"]) == 17
    for s in VECTORS["time_bad"]
        @test_throws EMTFormatError parsetime(s)
    end
end

@testset "years and plus_years" begin
    @test length(VECTORS["years"]) == 863
    ok = true
    for c in VECTORS["years"]
        y, len = c["week_year"], c["length"]
        ok &= yearstart(y) == c["start_unix_day"] && yearlength(y) == len && islongyear(y) == (len == 371)
        first, last = EMTInstant(y, 0), EMTInstant(y, len - 1, NANOS_PER_DAY - 1)
        ok &= first.unix_day == c["start_unix_day"] && first.weekday == 0
        ok &= (last.week_year, last.day, last.weekday) == (y, len - 1, 6)
        ok &= try EMTInstant(y, len); false catch e; e isa DomainError end
    end
    @test ok
    @test length(VECTORS["plus_years"]) == 9
    for c in VECTORS["plus_years"]
        y, d, n = c["week_year"], c["day"], c["years"]
        r = plusyears(y, d, n)
        @test (r.week_year, r.day, r.clamped) == (c["result_week_year"], c["result_day"], c["clamped"])
        if c["clamped"]
            @test_throws DomainError plusyears(y, d, n; overflow=:error)
        else
            @test plusyears(y, d, n; overflow=:error).day == c["result_day"]
        end
        to = plusyears(EMTInstant(y, d, 46137600000000), n)
        @test (to.week_year, to.day, to.ns_of_day) == (c["result_week_year"], c["result_day"], 46137600000000)
    end
end

@testset "durations, duration_ok, duration_bad" begin
    @test length(VECTORS["durations"]) == 9
    for c in VECTORS["durations"]
        ns = big128(c["ns"])
        @test formatduration(ns) == c["d3"]
        @test formatduration(ns; precision=6) == c["d6"]
        @test formatduration(ns; unit=:md, precision=1) == c["md1"]
        @test formatduration(ns; unit=:md, precision=0) == c["md0"]
        @test formatduration(ns; unit=:ud, precision=0) == c["ud0"]
    end
    @test formatduration(Minute(90); precision=4) == "0.0625d"
    @test length(VECTORS["duration_ok"]) == 27
    for c in VECTORS["duration_ok"]
        @test parseduration(c["input"]) == big128(c["ns"])
    end
    @test length(VECTORS["duration_bad"]) == 26
    for s in VECTORS["duration_bad"]
        @test_throws EMTFormatError parseduration(s)
    end
end

@testset "duration_roundtrip" begin
    @test length(VECTORS["duration_roundtrip"]) == 200
    ok = true
    for c in VECTORS["duration_roundtrip"]
        ns = big128(c["ns"])
        for (key, unit, p) in (("d18", :d, 18), ("d14", :d, 14), ("md15", :md, 15), ("ud12", :ud, 12), ("d6", :d, 6))
            text, want = c[key], big128(c["parsed_"*key])
            again = formatduration(want; unit=unit, precision=p)
            ok &= formatduration(ns; unit=unit, precision=p) == text && parseduration(text) == want
            ok &= (again == text || "-" * again == text) && (key == "d6" || want == ns)
        end
    end
    @test ok
end

@testset "roundtrip" begin
    @test length(VECTORS["roundtrip"]) == 407
    ok = true
    for c in VECTORS["roundtrip"]
        t = EMTInstant(unix_ns=big128(c["unix_ns"]))
        for p in (12, 14, 18)
            want = EMTInstant(unix_ns=big128(c["parsed$p"]))
            s, m = c["stamp$p"], c["mjd$p"]
            ok &= stamp(t, p) == s && mjd(t, p) == m && parse(EMTInstant, s) == want && parse(EMTInstant, m) == want
            ok &= stamp(want, p) == s && mjd(want, p) == m && (p < 14 || want == t)
        end
        ok &= timeofday(t, 18) == c["time18"] && parsetime(c["time18"]) == t.ns_of_day
    end
    @test ok
end

@testset "spoken" begin
    @test length(VECTORS["spoken"]) == 1000
    @test all(spoken(c["millidays"]) == c["text"] for c in VECTORS["spoken"])
    @test all(spoken(EMTInstant(unix_ns=Int128(20000) * DAYNS + Int128(c["millidays"]) * 86400000000 + 86399999999)) == c["text"]
              for c in VECTORS["spoken"])
    @test_throws DomainError spoken(-1)
    @test_throws DomainError spoken(1000)
end

@testset "properties" begin
    # A small deterministic generator, so that runs are repeatable on every Julia version.
    state = Ref(UInt64(20261210))
    function below(n)
        state[] = state[] * 6364136223846793005 + 1442695040888963407
        hi = state[] >> 11
        state[] = state[] * 6364136223846793005 + 1442695040888963407
        return Int128((UInt128(hi) << 53 | (state[] >> 11)) % UInt128(n))
    end
    lo, hi = typemin(EMTInstant).unix_ns, typemax(EMTInstant).unix_ns
    bad = 0
    for k in 1:100_000
        kind = below(4)
        ns = kind == 0 ? Int128(1_700_000_000_000_000_000) + below(200_000_000_000_000_000) :
             kind == 1 ? Int128(-219) * 10^18 * 1000 + below(Int128(780) * 10^18 * 1000) :
             kind == 2 ? (below(2) == 0 ? Int128(0) : -40587 * DAYNS) + below(6 * DAYNS) - 3 * DAYNS :
             lo + below(hi - lo + 1)
        snap = below(5)
        ns = snap == 0 ? fld(ns, DAYNS) * DAYNS : snap == 1 ? fld(ns, DAYNS) * DAYNS + DAYNS - 1 :
             snap == 2 ? fld(ns, Int128(10)^9) * Int128(10)^9 : ns
        t = EMTInstant(unix_ns=clamp(ns, lo, hi))
        p = Int(below(19))
        pow = big(10)^p
        # The reference formulas, in BigInt.
        frac = p == 0 ? "" : lpad(big(t.ns_of_day) * pow ÷ NANOS_PER_DAY, p, '0')
        ok = endswith(stamp(t, p), p == 0 ? datestamp(t) : "." * frac)
        units = fld((big(t.unix_ns) + MJD_UNIX_EPOCH * big(NANOS_PER_DAY)) * pow, NANOS_PER_DAY)
        ok &= mjd(t, p) == string("mjd", units < 0 ? "-" : "", abs(units) ÷ pow, p > 0 ? "." * lpad(abs(units) % pow, p, '0') : "")
        for (fmt, text) in ((stamp, stamp(t, p)), (restricted, restricted(t, p)), (mjd, mjd(t, p)))
            back = parse(EMTInstant, text)
            diff = nsbetween(t, back)
            ok &= 0 <= diff && big(diff) * pow < NANOS_PER_DAY && (p < 14 || diff == 0) && fmt(back, p) == text
        end
        ok &= isstamp(stamp(t, p)) && !isstamp(restricted(t, p)) && !isstamp(shortstamp(t, p)) && !isstamp(mjd(t, p))
        if p >= 3
            back = parsetime(timeofday(t, p))
            ok &= back <= t.ns_of_day && (p < 14 || back == t.ns_of_day)
        end
        p >= 1 && (ok &= clockface(t, p) == "." * frac)
        ok &= EMTInstant(t.week_year, t.day, t.ns_of_day) == t
        # Durations: format is the reference formula; parse is its inverse up to truncation.
        d = below(Int128(1) << 100) - (Int128(1) << 99)
        for (unit, scale) in ((:d, 1), (:md, 1_000), (:ud, 1_000_000))
            u = abs(big(d)) * scale * pow ÷ NANOS_PER_DAY
            want = string(d < 0 && u != 0 ? "-" : "", u ÷ pow, p > 0 ? "." * lpad(u % pow, p, '0') : "", unit)
            ok &= formatduration(d; unit=unit, precision=p) == want
            back = parseduration(want)
            again = formatduration(back; unit=unit, precision=p)
            ok &= abs(back) <= abs(d) && (again == want || "-" * again == want)
            ok &= (p < (unit === :d ? 14 : unit === :md ? 11 : 8)) || back == d
        end
        ok || (bad += 1; bad <= 5 && @error "property failed" t p)
    end
    @test bad == 0
end

@testset "arithmetic, ordering, ranges" begin
    t = parse(EMTInstant, "2026@346.534")
    @test t.unix_ns == 1796906937600000000
    @test string(t + Millisecond(86400 * 466)) == "2026@347.00000"
    @test stamp(t - Millisecond(86400 * 535), 3) == "2026@345.999"
    @test stamp(t + Day(25), 3) == "2027@000.534"
    @test stamp(Week(-1) + t, 3) == "2026@339.534"
    @test stamp(plusdays(t, 25), 3) == "2027@000.534"
    @test (t + Day(1)) - t == Nanosecond(86400000000000)
    @test nsbetween(typemax(EMTInstant), typemin(EMTInstant)) == big128("63113903968550399999999999")
    @test_throws InexactError typemax(EMTInstant) - typemin(EMTInstant)
    @test_throws DomainError typemax(EMTInstant) + Nanosecond(1)
    @test_throws DomainError plusdays(typemin(EMTInstant), -1)
    @test t < t + Nanosecond(1) && t == parse(EMTInstant, "mjd61384.534") && hash(t) == hash(parse(EMTInstant, "2026emt346.534"))
    @test sort([t + Day(1), t]) == [t, t + Day(1)] && length(Set([t, t])) == 1
    @test stamp.([t, t + Day(1)], 0) == ["2026@346", "2026@347"]
    @test (typemin(EMTInstant).week_year, typemin(EMTInstant).day, typemax(EMTInstant).week_year) == (MIN_WEEK_YEAR, 0, MAX_WEEK_YEAR)
    @test stamp(typemax(EMTInstant), 18) == "999999999@363.999999999999988425"
    @test parse(EMTInstant, "999999999@363.999999999999999999") == typemax(EMTInstant)
    @test repr(EMTInstant(unix_ns=0)) == "EMTInstant(\"1970@003.000000000\")"
    for bad in ("1000000000@000", "-1000000000@000", "mjd9999999999999999999", "mjd400000000000", "mjd-400000000000")
        err = try parse(EMTInstant, bad); nothing catch e; e end
        @test err isa EMTFormatError && err.outofrange
    end
    @test_throws DomainError stamp(t, 19)
    @test_throws DomainError timeofday(t, 2)
    @test_throws DomainError clockface(t, 0)
    @test_throws ArgumentError t.year          # there is deliberately no `year`
    @test :week_year in propertynames(t) && !(:year in propertynames(t))
    # 1 January 2027 is in week-year 2026.
    ny = EMTInstant(DateTime(2027, 1, 1))
    @test (datestamp(ny), ny.week_year, ny.leap_week, ny.quarter, ny.week) == ("2026@368", 2026, true, 4, 52)
    @test datestamp(EMTInstant(Date(2027, 1, 1))) == "2026@368"
    @test datestamp(plusyears(ny, 1)) == "2027@363"
    @test_throws DomainError plusyears(ny, 1; overflow=:error)
    @test count(islongyear, 2000:2399) == 71
    @test DateTime(t) == DateTime(2026, 12, 10, 12, 48, 57, 600) && Date(t) == Date(2026, 12, 10)
    @test DateTime(EMTInstant(unix_ns=-1)) == DateTime(1969, 12, 31, 23, 59, 59, 999)   # floor, not truncation
    @test TimesDates.TimeDate(EMTInstant(unix_ns=-1)) == TimesDates.TimeDate(Date(1969, 12, 31), Time(23, 59, 59, 999, 999, 999))
    @test emtnow() > t - Day(400)
end

# SPEC section 3a (draft 6): display labels, dates in words, strict reading, recurrences.
@testset "words, words_bad" begin
    rows = VECTORS["words"]
    @test length(rows) == 377
    bad = 0
    for r in rows
        y = r["week_year"]
        d = parse(Int, split(r["day"], ' ')[end])
        want = (iso_week=r["iso_week"], iso_weekday=r["iso_weekday"], quarter_number=r["quarter_number"],
                week_of_quarter=r["week_of_quarter"], weekday_name=r["weekday_name"], leap_week=r["leap_week"])
        t = EMTInstant(y, d, 12345)
        ok = NamedTuple{keys(want)}(labels(y, d)) == want && NamedTuple{keys(want)}(labels(t)) == want
        ok &= (t.iso_week, t.iso_weekday, t.quarter_number, t.week_of_quarter, t.weekday_name, t.leap_week) == Tuple(want)
        ok &= t.iso_week == t.week + 1 && t.iso_weekday == t.weekday + 1
        for style in (:day, :quarter, :season, :year, :week, :display)
            ok &= words(y, d; style=style) == r[string(style)] && words(t; style=style) == r[string(style)]
            style === :display && continue
            ok &= parsewords(r[string(style)]) == (week_year=y, day=d) && tryparsewords(r[string(style)]) == (week_year=y, day=d)
        end
        ok &= words(y, d) == r["quarter"]
        if occursin(" of Fall ", r["season"])
            ok &= parsewords(replace(r["season"], "Fall" => "Autumn")) == (week_year=y, day=d)
        end
        ok || (bad += 1; bad <= 5 && @error "words row failed" r)
    end
    @test bad == 0
    @test parsewords("the 11th Thursday of Autumn 2026") == (week_year=2026, day=346)
    @test length(VECTORS["words_bad"]) == 17
    for s in VECTORS["words_bad"]
        @test_throws EMTFormatError parsewords(s)
        @test tryparsewords(s) === nothing
    end
    # Beyond the vectors: range, canonical years, invalid UTF-8, unknown style.
    for s in ("1000000000 day 000", "the 1st Monday of 01000", "-0000 day 000", "leap Thursday 2026\xff", "the 13th Monday of 2026 ")
        @test tryparsewords(s) === nothing
    end
    err = try parsewords("leap Thursday 2025"); nothing catch e; e end
    @test err isa EMTFormatError && err.outofrange
    @test parsewords("-0001 day 000") == (week_year=-1, day=0)
    @test_throws ArgumentError words(2026, 346; style=:month)
    @test_throws DomainError words(2025, 364)
    @test (ordinal(1), ordinal(2), ordinal(3), ordinal(4), ordinal(11), ordinal(12), ordinal(13), ordinal(21), ordinal(52), ordinal(113)) ==
          ("1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st", "52nd", "113th")
    t = parse(EMTInstant, "2026@346.534")
    @test words(t; style=:display) == "Thursday · week 50 · Q4" && words(t) == "the 11th Thursday of Q4 2026"
    @test t.quarter_number == 4 && t.week_of_quarter == 11
    ny = EMTInstant(DateTime(2027, 1, 1))
    @test ny.quarter_number === nothing && ny.week_of_quarter === nothing && words(ny) == "leap Friday 2026"
    @test all(p in propertynames(t) for p in (:iso_week, :iso_weekday, :quarter_number, :week_of_quarter, :weekday_name))
end

@testset "moons, moons_bad" begin
    @test length(VECTORS["moons"]) == 377
    bad = 0
    for r in VECTORS["moons"]
        y, d = r["week_year"], r["day"]
        t = EMTInstant(y, d, NANOS_PER_DAY - 1)
        L = labels(y, d)
        ok = L.moon == r["moon"] && L.day_of_moon == r["day_of_moon"] && (t.moon, t.day_of_moon) == (r["moon"], r["day_of_moon"])
        ok &= words(y, d; style=:moon) == r["words"] && words(t; style=:moon) == r["words"]
        ok &= parsewords(r["words"]) == (week_year=y, day=d)
        ok || (bad += 1; bad <= 5 && @error "moons row failed" r)
    end
    @test bad == 0
    @test length(VECTORS["moons_bad"]) == 14
    for s in VECTORS["moons_bad"]
        @test_throws EMTFormatError parsewords(s)
        @test tryparsewords(s) === nothing
    end
    @test words(2026, 94; style=:moon) == "moon 4, day 11, 2026"
    @test labels(2026, 364).moon === nothing && words(2026, 364; style=:moon) == "leap Monday 2026"
    # Every moon begins on a Monday, so the 13th of every moon is a Saturday.
    @test all(labels(2026, (m - 1) * 28 + 12).weekday_name == "Saturday" for m in 1:13)
    @test tryparsewords("moon 13, day 28, 1000000000") === nothing
end

@testset "units, duration_units" begin
    @test VECTORS["spec_version"] == SPEC_VERSION == "1.0-draft7"
    @test length(VECTORS["units"]) == 5
    consts = Dict("DAY" => DAY, "DECIDAY" => DECIDAY, "CENTIDAY" => CENTIDAY, "MILLIDAY" => MILLIDAY, "MICRODAY" => MICRODAY)
    for (c, u) in zip(VECTORS["units"], UNITS)
        @test consts[c["name"]] == Nanosecond(big128(c["ns"])) && u.name == c["name"] && String(u.symbol) == c["symbol"]
        @test u.size == consts[c["name"]] && parseduration("1" * c["symbol"]) == big128(c["ns"])
    end
    t = parse(EMTInstant, "2026@346.534")
    @test stamp(t + 2CENTIDAY, 3) == "2026@346.554" && formatduration(CENTIDAY; unit=:cd, precision=0) == "1cd"
    @test length(VECTORS["duration_units"]) == 52
    ok = true
    for c in VECTORS["duration_units"]
        ns = big128(c["ns"])
        for (key, unit, p) in (("dd0", :dd, 0), ("dd3", :dd, 3), ("dd13", :dd, 13), ("cd0", :cd, 0), ("cd2", :cd, 2), ("cd12", :cd, 12))
            haskey(c, key) || continue
            ok &= formatduration(ns; unit=unit, precision=p) == c[key] && parseduration(c[key]) == big128(c["parsed_"*key])
        end
    end
    @test ok
    @test formatduration(MICRODAY; unit=:µd, precision=0) == "1ud"
    @test_throws ArgumentError formatduration(1; unit=:h)
end

@testset "duration_words, duration_words_ok, duration_words_bad" begin
    @test length(VECTORS["duration_words"]) == 50
    ok = true
    for c in VECTORS["duration_words"]
        ns = big128(c["ns"])
        ok &= durationwords(ns) == c["auto_short"] && durationwords(ns; style=:formal) == c["auto_formal"]
        for (key, unit, p) in (("cd0", :cd, 0), ("cd2", :cd, 2), ("dd1", :dd, 1), ("d3", :d, 3), ("md0", :md, 0), ("ud0", :ud, 0))
            for style in (:short, :formal)
                text = c["$(style)_$key"]
                ok &= durationwords(ns; unit=unit, style=style, precision=p) == text
                # Reading back gives the earliest instant of the interval, as parseduration does.
                ok &= parsedurationwords(text) == parseduration(formatduration(ns; unit=unit, precision=p))
            end
        end
        ok || (@error "duration_words row failed" c; break)
    end
    @test ok
    @test length(VECTORS["duration_words_ok"]) == 19
    for c in VECTORS["duration_words_ok"]
        @test parsedurationwords(c["input"]) == big128(c["ns"])
        @test tryparsedurationwords(c["input"]) == big128(c["ns"])
    end
    @test length(VECTORS["duration_words_bad"]) == 24
    for s in VECTORS["duration_words_bad"]
        @test_throws EMTFormatError parsedurationwords(s)
        @test tryparsedurationwords(s) === nothing
    end
    # SPEC section 3b examples.
    @test durationwords(Minute(30)) == "2 centi" && durationwords(Hour(3)) == "1 deci" && durationwords(Hour(36)) == "1 day"
    @test durationwords(Minute(30); style=:formal) == "2 centidays" && durationwords(Day(1); precision=1) == "1.0 days"
    @test durationwords(-DAY) == "-1 day" && durationwords(Hour(12); unit=:d, precision=1) == "0.5 days"
    @test durationwords(MICRODAY; unit=:µd, style=:formal) == "1 microday"
    @test_throws ArgumentError durationwords(1; style=:casual)
    @test_throws ArgumentError durationwords(1; unit=:h)
    @test tryparsedurationwords("2 centi\xff") === nothing
end

@testset "recur_quarter, recur_year, next_quarterly" begin
    @test length(VECTORS["recur_quarter"]) == 60
    for c in VECTORS["recur_quarter"]
        @test nthweekdayofquarter(c["week_year"], c["quarter_number"], c["n"], c["iso_weekday"]) == c["day"]
    end
    @test length(VECTORS["recur_year"]) == 25
    for c in VECTORS["recur_year"]
        @test nthweekdayofyear(c["week_year"], c["n"], c["iso_weekday"]) == c["day"]
    end
    @test length(VECTORS["next_quarterly"]) == 60
    for c in VECTORS["next_quarterly"]
        got = nextquarterly(EMTInstant(unix_ns=big128(c["after_unix_ns"])), c["n"], c["iso_weekday"])
        @test got.unix_ns == big128(c["next_unix_ns"])
    end
    # "Every third Monday of the quarter" is days 014, 105, 196, 287 every year.
    @test [nthweekdayofquarter(2030, q, 3, 1) for q in 1:4] == [14, 105, 196, 287]
    @test nthweekdayofquarter(2026, 4, -1, 5) == nthweekdayofquarter(2026, 4, 13, 5)
    for args in ((2026, 0, 1, 1), (2026, 5, 1, 1), (2026, 1, 0, 1), (2026, 1, 14, 1), (2026, 1, -14, 1), (2026, 1, 1, 0), (2026, 1, 1, 8))
        @test_throws DomainError nthweekdayofquarter(args...)
    end
    @test nthweekdayofyear(2026, -1, 7) == 370 && nthweekdayofyear(2025, -1, 7) == 363
    @test_throws DomainError nthweekdayofyear(2025, 53, 1)
    @test_throws DomainError nthweekdayofyear(2026, 54, 1)
    @test_throws DomainError nthweekdayofyear(2026, 1, 8)
    # From inside the leap week, the next occurrence is in the next week-year.
    @test datestamp(nextquarterly(EMTInstant(DateTime(2027, 1, 1)), 1, 1)) == "2027@000"
    # Strictly after: from the occurrence itself, the next one is a quarter later.
    t = EMTInstant(2026, 14)
    @test nextquarterly(t, 3, 1) == EMTInstant(2026, 105) && nextquarterly(t - Nanosecond(1), 3, 1) == t
end

# SPEC section 4: a stamp must not be classified as an e-mail address, URL, host or mention.
@testset "interoperability guards" begin
    @test all(isstamp, ("2026@346.534", "2026@046.534", "2026@100.5"))
    @test !any(isstamp, ("user@example.com", "2026@example.com", "a@b", "@346.534", "2026emt346.534", "2025@364", "", "2026@346.534 "))
    t = parse(EMTInstant, "2026@046.534")
    @test urlstamp(t, 3) == "2026%40046.534" && parseurl(urlstamp(t, 3)) == t
    @test !occursin('@', urlstamp(t, 18)) && !occursin('@', restricted(t, 18))
    @test tryparse(EMTInstant, "2026@346.5\xff") === nothing   # invalid UTF-8 is rejected, not an exception
end

end
