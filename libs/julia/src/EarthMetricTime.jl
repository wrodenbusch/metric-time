"""
    EarthMetricTime

Earth Metric Time (https://earthmetrictime.com): one decimal clock and one calendar for
the whole Earth.

    2026@346.534    week-year 2026, day 346, 53.4 % of the UTC day elapsed
    534emt          the time of day alone

```julia
using EarthMetricTime, Dates
t = parse(EMTInstant, "2026@346.534")
string(t)                 # "2026@346.53400"
stamp(t, 3)               # "2026@346.534"
timeofday(t)              # "534emt"
t.week_year, t.day, t.weekday   # (2026, 346, 3)
DateTime(t)               # 2026-12-10T12:48:57.600
```

The year of an EMT date is the ISO 8601 week-numbering year, **not** the Gregorian year:
1 January 2027 is `2026@368`. The field is therefore `week_year` and nothing here is
called plain `year`. Days, weeks, weekdays and quarters count from 0.

An [`EMTInstant`](@ref) wraps an `Int128` count of nanoseconds since the Unix epoch
(POSIX time), so it is an `isbits` value with exact nanosecond resolution over
week-years -999,999,999 to 999,999,999. There is no floating point in the package;
fractions are truncated, never rounded, and every division is a floor division.
"""
module EarthMetricTime

using Dates

export EMTInstant, EMTFormatError, fields, stamp, datestamp, restricted, urlstamp, shortstamp,
       timeofday, clockface, mjd, spoken, parseurl, parsetime, isstamp, plusyears, plusdays,
       nsbetween, formatduration, parseduration, yearstart, yearlength, islongyear, unixnanoseconds,
       emtnow, NANOS_PER_DAY, MJD_UNIX_EPOCH, MAX_PRECISION, MIN_WEEK_YEAR, MAX_WEEK_YEAR

"The length of every EMT day in nanoseconds: exactly 86 400 SI seconds."
const NANOS_PER_DAY = Int64(86_400_000_000_000)
"The Modified Julian Date of 1970-01-01."
const MJD_UNIX_EPOCH = Int64(40_587)
"The largest number of fraction digits that can be formatted or parsed."
const MAX_PRECISION = 18
"The earliest supported week-year."
const MIN_WEEK_YEAR = Int64(-999_999_999)
"The latest supported week-year."
const MAX_WEEK_YEAR = Int64(999_999_999)

const NS128 = Int128(NANOS_PER_DAY)

"""
    EMTFormatError(msg, input; outofrange=false)

Thrown when a string is not strictly valid Earth Metric Time. `outofrange` is true when
the string is well formed but names a day that does not exist (`2025@364`) or a value
outside the supported range.
"""
struct EMTFormatError <: Exception
    msg::String
    input::String
    outofrange::Bool
end
EMTFormatError(msg, input; outofrange=false) = EMTFormatError(msg, input, outofrange)
Base.showerror(io::IO, e::EMTFormatError) = print(io, "EMTFormatError: ", e.msg, ": ", repr(e.input))

# ---------- calendar arithmetic (all divisions are FLOOR divisions: fld and mod) ----------

function days_from_civil(y::Int64, m::Int64, d::Int64)
    y -= m <= 2
    era = fld(y, 400)
    yoe = y - era * 400
    doy = fld(153 * (m + (m > 2 ? -3 : 9)) + 2, 5) + d - 1
    doe = yoe * 365 + fld(yoe, 4) - fld(yoe, 100) + doy
    return era * 146097 + doe - 719468
end

function civil_year(unix_day::Int64)
    z = unix_day + 719468
    era = fld(z, 146097)
    doe = z - era * 146097
    yoe = fld(doe - fld(doe, 1460) + fld(doe, 36524) - fld(doe, 146096), 365)
    doy = doe - (365 * yoe + fld(yoe, 4) - fld(yoe, 100))
    mp = fld(5 * doy + 2, 153)
    return yoe + era * 400 + (mp >= 10)   # mp >= 10 is January or February
end

weekday_of_unix_day(unix_day::Int64) = mod(unix_day + 3, 7)   # 0 = Monday

function year_start(week_year::Int64)
    jan4 = days_from_civil(week_year, Int64(1), Int64(4))
    return jan4 - weekday_of_unix_day(jan4)
end

year_length(week_year::Int64) = year_start(week_year + 1) - year_start(week_year)

const MIN_UNIX_DAY = year_start(MIN_WEEK_YEAR)
const MAX_UNIX_DAY = year_start(MAX_WEEK_YEAR + 1) - 1

function check_week_year(week_year::Integer)
    MIN_WEEK_YEAR <= week_year <= MAX_WEEK_YEAR ||
        throw(DomainError(week_year, "week_year must be within -999999999..999999999"))
    return Int64(week_year)
end

"""
    yearstart(week_year) -> Int64

The Unix day (days since 1970-01-01) of day 0 of a week-year: the Monday of the week
containing 4 January of that Gregorian year.
"""
yearstart(week_year::Integer) = year_start(check_week_year(week_year))

"""
    yearlength(week_year) -> Int64

The number of days in a week-year: 364, or 371 in a long year.
"""
yearlength(week_year::Integer) = year_length(check_week_year(week_year))

"""
    islongyear(week_year) -> Bool

Whether a week-year has a leap week (371 days). 71 years in every 400 are long.
"""
islongyear(week_year::Integer) = yearlength(week_year) == 371

"""
    plusyears(week_year, day, n; overflow=:clamp) -> (week_year, day, clamped)

The same day number `n` week-years on. A leap-week day (364-370) that lands in a short
year becomes day 363 with `overflow=:clamp` and throws a `DomainError` with
`overflow=:error`.
"""
function plusyears(week_year::Integer, day::Integer, n::Integer; overflow::Symbol=:clamp)
    overflow in (:clamp, :error) || throw(ArgumentError("overflow must be :clamp or :error"))
    wy = check_week_year(week_year)
    0 <= day < year_length(wy) || throw(DomainError(day, "no such day in week-year $wy"))
    abs(n) <= 2 * MAX_WEEK_YEAR || throw(DomainError(n, "too many years"))
    y = check_week_year(wy + n)
    if day >= year_length(y)
        overflow === :clamp || throw(DomainError(day, "no such day in target week-year $y"))
        return (week_year=y, day=Int64(363), clamped=true)
    end
    return (week_year=y, day=Int64(day), clamped=false)
end

# ---------- the instant ----------

"""
    EMTInstant

A point on the POSIX time scale with nanosecond resolution, read as Earth Metric Time.

Construct with `EMTInstant(week_year, day, ns_of_day=0)`, `EMTInstant(unix_ns=...)`,
`EMTInstant(::DateTime)`, `EMTInstant(::Date)`, `parse(EMTInstant, "2026@346.534")` or
[`emtnow`](@ref). Fields are read as properties, all counting from 0:

| property | meaning |
|---|---|
| `week_year` | ISO 8601 week-numbering year (**not** the Gregorian year) |
| `day` | day of the week-year, 0-363 (0-370 in a long year) |
| `ns_of_day` | nanoseconds since 00:00 UTC |
| `weekday` | 0 = Monday ... 6 = Sunday |
| `week` | 0-52; the ISO week number is `week + 1` |
| `quarter` | 0-3; 4 means the leap week, which belongs to no quarter |
| `leap_week`, `long_year` | `Bool` |
| `mjd_day`, `unix_day` | whole Modified Julian Date; days since 1970-01-01 |
| `millidays` | thousandths of the day elapsed, 0-999 |
| `unix_ns` | `Int128` nanoseconds since the Unix epoch |

Instants compare with `<`, `==`, sort, hash, and support `t + period`, `t - period` for
any fixed `Dates.Period`, and `t - u` (a `Dates.Nanosecond`).
"""
struct EMTInstant
    unix_ns::Int128
    function EMTInstant(; unix_ns::Integer)
        MIN_UNIX_DAY * NS128 <= unix_ns < (MAX_UNIX_DAY + 1) * NS128 ||
            throw(DomainError(unix_ns, "outside the Earth Metric Time range"))
        return new(Int128(unix_ns))
    end
end

function EMTInstant(week_year::Integer, day::Integer, ns_of_day::Integer=0)
    wy = check_week_year(week_year)
    0 <= day < year_length(wy) || throw(DomainError(day, "no such day in week-year $wy"))
    0 <= ns_of_day < NANOS_PER_DAY || throw(DomainError(ns_of_day, "ns_of_day must be in [0, 86400000000000)"))
    return EMTInstant(unix_ns=Int128(year_start(wy) + day) * NS128 + ns_of_day)
end

const PROPERTIES = (:week_year, :day, :ns_of_day, :weekday, :week, :quarter, :leap_week, :long_year,
                    :mjd_day, :unix_day, :millidays, :unix_ns)

Base.propertynames(::EMTInstant) = PROPERTIES

unix_day_of(t::EMTInstant) = Int64(fld(getfield(t, :unix_ns), NS128))
ns_of_day_of(t::EMTInstant) = Int64(mod(getfield(t, :unix_ns), NS128))

function week_year_of(unix_day::Int64)
    return civil_year(unix_day - weekday_of_unix_day(unix_day) + 3)   # the year of this week's Thursday
end

function Base.getproperty(t::EMTInstant, name::Symbol)
    name === :unix_ns && return getfield(t, :unix_ns)
    ud = unix_day_of(t)
    name === :unix_day && return ud
    name === :ns_of_day && return ns_of_day_of(t)
    name === :millidays && return ns_of_day_of(t) ÷ (NANOS_PER_DAY ÷ 1000)
    name === :weekday && return weekday_of_unix_day(ud)
    name === :mjd_day && return ud + MJD_UNIX_EPOCH
    wy = week_year_of(ud)
    name === :week_year && return wy
    name === :long_year && return year_length(wy) == 371
    day = ud - year_start(wy)
    name === :day && return day
    name === :week && return day ÷ 7
    name === :quarter && return day ÷ 91
    name === :leap_week && return day >= 364
    throw(ArgumentError("EMTInstant has no property $name (there is deliberately no `year`: use `week_year`)"))
end

"""
    fields(t::EMTInstant) -> NamedTuple

Every field of SPEC section 5 at once: `week_year, day, ns_of_day, weekday, week,
quarter, leap_week, long_year, mjd_day`.
"""
function fields(t::EMTInstant)
    ud = unix_day_of(t)
    wy = week_year_of(ud)
    day = ud - year_start(wy)
    return (week_year=wy, day=day, ns_of_day=ns_of_day_of(t), weekday=weekday_of_unix_day(ud), week=day ÷ 7,
            quarter=day ÷ 91, leap_week=day >= 364, long_year=year_length(wy) == 371, mjd_day=ud + MJD_UNIX_EPOCH)
end

"""
    unixnanoseconds(t) -> Int128

Nanoseconds since 1970-01-01T00:00:00Z. Same as `t.unix_ns`.
"""
unixnanoseconds(t::EMTInstant) = getfield(t, :unix_ns)

Base.typemin(::Type{EMTInstant}) = EMTInstant(unix_ns=MIN_UNIX_DAY * NS128)
Base.typemax(::Type{EMTInstant}) = EMTInstant(unix_ns=(MAX_UNIX_DAY + 1) * NS128 - 1)
Base.isless(a::EMTInstant, b::EMTInstant) = isless(getfield(a, :unix_ns), getfield(b, :unix_ns))
Base.:(==)(a::EMTInstant, b::EMTInstant) = getfield(a, :unix_ns) == getfield(b, :unix_ns)
Base.hash(t::EMTInstant, h::UInt) = hash(getfield(t, :unix_ns), hash(:EMTInstant, h))
Base.broadcastable(t::EMTInstant) = Ref(t)

# ----- adapters: everything goes through the instant -----

const UNIX_EPOCH_MS = Dates.value(DateTime(1970))   # DateTime counts milliseconds from its own epoch
const UNIX_EPOCH_DAYS = Dates.value(Date(1970))

"""
    EMTInstant(dt::DateTime)
    EMTInstant(d::Date)

From a `Dates.DateTime` (taken as UTC, as Dates does; exact, millisecond resolution) or
from a `Date` (the start of that UTC day).
"""
EMTInstant(dt::DateTime) = EMTInstant(unix_ns=Int128(Dates.value(dt) - UNIX_EPOCH_MS) * 1_000_000)
EMTInstant(d::Date) = EMTInstant(unix_ns=Int128(Dates.value(d) - UNIX_EPOCH_DAYS) * NS128)

"""
    DateTime(t::EMTInstant)
    Date(t::EMTInstant)

As a UTC `DateTime`, truncated (floored) to its millisecond resolution, or the UTC
calendar `Date`. Conversions to the Gregorian calendar always go through the instant:
`Dates.year(Date(t))` can differ from `t.week_year`.
"""
Dates.DateTime(t::EMTInstant) =
    DateTime(Dates.UTM(Int64(fld(getfield(t, :unix_ns), Int128(1_000_000))) + UNIX_EPOCH_MS))
Dates.Date(t::EMTInstant) = Date(Dates.UTD(unix_day_of(t) + UNIX_EPOCH_DAYS))

"""
    emtnow() -> EMTInstant

The current instant from the system clock (microsecond resolution).
"""
function emtnow()
    tv = Libc.TimeVal()
    return EMTInstant(unix_ns=Int128(tv.sec) * 1_000_000_000 + Int128(tv.usec) * 1_000)
end

# ----- arithmetic -----

"""
    t + p, t - p            for a fixed Dates.Period (Day, Hour, Millisecond, Nanosecond, ...)
    t - u                   a Dates.Nanosecond (throws InexactError beyond about 292 years)
    nsbetween(t, u)         the same difference as an Int128, never overflowing
    plusdays(t, n)          n days later at the same time of day
    plusyears(t, n)         same day number n week-years on

There is no year-length duration unit: "n years later" is `plusyears`.
"""
Base.:+(t::EMTInstant, p::Dates.FixedPeriod) = EMTInstant(unix_ns=getfield(t, :unix_ns) + Int128(Dates.tons(p)))
Base.:+(p::Dates.FixedPeriod, t::EMTInstant) = t + p
Base.:-(t::EMTInstant, p::Dates.FixedPeriod) = EMTInstant(unix_ns=getfield(t, :unix_ns) - Int128(Dates.tons(p)))
Base.:-(a::EMTInstant, b::EMTInstant) = Dates.Nanosecond(Int64(nsbetween(a, b)))

"    nsbetween(a, b) -> Int128\n\n`a - b` in nanoseconds; never overflows."
nsbetween(a::EMTInstant, b::EMTInstant) = getfield(a, :unix_ns) - getfield(b, :unix_ns)

"    plusdays(t, n)\n\nThe instant `n` days later (earlier if negative), at the same time of day."
plusdays(t::EMTInstant, n::Integer) = EMTInstant(unix_ns=getfield(t, :unix_ns) + Int128(n) * NS128)

function plusyears(t::EMTInstant, n::Integer; overflow::Symbol=:clamp)
    f = fields(t)
    r = plusyears(f.week_year, f.day, n; overflow=overflow)
    return EMTInstant(r.week_year, r.day, f.ns_of_day)
end

# ---------- formatting (fractions are TRUNCATED, never rounded) ----------

function check_precision(precision::Integer, min::Integer)
    min <= precision <= MAX_PRECISION ||
        throw(DomainError(precision, "precision must be within $min..$MAX_PRECISION"))
    return Int(precision)
end

# Exactly `precision` digits of ns / per, truncated: long division one digit at a time.
function fracdigits(ns::Int64, per::Int64, precision::Int)
    buf = Vector{UInt8}(undef, precision)
    for k in 1:precision
        ns *= 10
        buf[k] = UInt8('0') + UInt8(ns ÷ per)
        ns %= per
    end
    return String(buf)
end

function stampwith(t::EMTInstant, sep::String, precision::Integer; withyear::Bool=true)
    p = check_precision(precision, 0)
    f = fields(t)
    io = IOBuffer()
    if withyear
        f.week_year < 0 && print(io, '-')
        print(io, lpad(abs(f.week_year), 4, '0'))
    end
    print(io, sep, lpad(f.day, 3, '0'))
    p > 0 && print(io, '.', fracdigits(f.ns_of_day, NANOS_PER_DAY, p))
    return String(take!(io))
end

"""
    stamp(t, precision=5)

The canonical stamp, `"2026@346.53412"`. Precision 0 gives the date alone; the maximum
is 18. With 14 or more digits a stamp carries the instant exactly:
`parse(EMTInstant, stamp(t, 18)) == t`.
"""
stamp(t::EMTInstant, precision::Integer=5) = stampwith(t, "@", precision)

"    datestamp(t)\n\nThe whole-day form, `\"2026@346\"`."
datestamp(t::EMTInstant) = stampwith(t, "@", 0)

"    restricted(t, precision=5)\n\n`\"2026emt346.53412\"`: the only fallback where `@` is not allowed."
restricted(t::EMTInstant, precision::Integer=5) = stampwith(t, "emt", precision)

"""
    urlstamp(t, precision=5)

`"2026%40346.53412"`, for a URL path or query. Never place a stamp directly after `//`:
`http://2026@046.534/` is user 2026 at host 38.0.2.22.
"""
urlstamp(t::EMTInstant, precision::Integer=5) = stampwith(t, "%40", precision)

"    shortstamp(t, precision=3)\n\n`\"@346.534\"`: **display only** (the year is implied). Never stored or parsed."
shortstamp(t::EMTInstant, precision::Integer=3) = stampwith(t, "@", precision; withyear=false)

"    timeofday(t, precision=3)\n\nThe time alone: `\"534emt\"` for precision 3, `\"534.12emt\"` for precision 5."
function timeofday(t::EMTInstant, precision::Integer=3)
    p = check_precision(precision, 3)
    d = fracdigits(ns_of_day_of(t), NANOS_PER_DAY, p)
    return p > 3 ? string(d[1:3], '.', d[4:end], "emt") : string(d, "emt")
end

"    clockface(t, precision=3)\n\n`\".534\"`: clock faces only."
clockface(t::EMTInstant, precision::Integer=3) =
    string('.', fracdigits(ns_of_day_of(t), NANOS_PER_DAY, check_precision(precision, 1)))

"""
    mjd(t, precision=5)

The labelled Modified Julian Date, `"mjd61384.53412"`: a real number truncated toward
minus infinity.
"""
function mjd(t::EMTInstant, precision::Integer=5)
    p = check_precision(precision, 0)
    pow = Int128(10)^p
    # floor((ns + epoch) * 10^p / day), computed as M * 10^p + floor(r * 10^p / day) so
    # that nothing overflows.
    units = Int128(unix_day_of(t) + MJD_UNIX_EPOCH) * pow + fld(Int128(ns_of_day_of(t)) * pow, NS128)
    whole, frac = divrem(abs(units), pow)
    return string("mjd", units < 0 ? "-" : "", whole, p > 0 ? string('.', lpad(frac, p, '0')) : "")
end

const ONES = ("zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven",
              "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen")
const TENS = ("", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety")

"""
    spoken(millidays::Integer)
    spoken(t::EMTInstant)

The spoken English form of a three-digit time: `spoken(534) == "five thirty-four E M T"`.
The first digit is said as a word, then the last two digits as a number; a final `00`
is "hundred", `0n` is "oh n", and the suffix is always said.
"""
function spoken(millidays::Integer)
    0 <= millidays <= 999 || throw(DomainError(millidays, "millidays must be within 0..999"))
    h, r = divrem(Int(millidays), 100)
    tail = r == 0 ? "hundred" :
           r < 10 ? "oh " * ONES[r+1] :
           r < 20 ? ONES[r+1] :
           TENS[r÷10+1] * (r % 10 != 0 ? "-" * ONES[r%10+1] : "")
    return string(ONES[h+1], ' ', tail, " E M T")
end
spoken(t::EMTInstant) = spoken(t.millidays)

Base.print(io::IO, t::EMTInstant) = print(io, stamp(t, 5))
Base.show(io::IO, t::EMTInstant) = print(io, "EMTInstant(\"", stamp(t, 9), "\")")

# ---------- parsing (strict) ----------

const STAMP_RE = r"\A(-?)([0-9]{4,})(@|emt)([0-9]{3})(?:\.([0-9]{1,18}))?\z"
const MJD_RE = r"\A(?:mjd|MJD ?)(-?)([0-9]+)(?:\.([0-9]{1,18}))?\z"
const TIME_RE = r"\A([0-9]{3})(?:\.([0-9]{1,15}))?(?:emt| EMT)\z"
const DURATION_RE = r"\A(-?)([0-9]+)(?:\.([0-9]{1,18}))?(d|md|ud|µd)\z"

# The earliest whole nanosecond inside [units/scale, (units+1)/scale) days; if the
# interval is narrower than a nanosecond and contains none, the floor of its start.
function earliest(units::T, scale::T) where {T<:Integer}
    start = units * T(NANOS_PER_DAY)
    c = cld(start, scale)
    return c * scale < start + T(NANOS_PER_DAY) ? c : fld(start, scale)
end

fractons(digits::AbstractString) =
    isempty(digits) ? Int64(0) : Int64(earliest(parse(Int128, digits), Int128(10)^length(digits)))

function parseinstant(s::AbstractString)
    valid = isvalid(s)
    m = valid ? match(STAMP_RE, s) : nothing
    if m !== nothing
        sign, y, d, f = m.captures[1], m.captures[2], m.captures[4], something(m.captures[5], "")
        ((length(y) > 4 && y[1] == '0') || (!isempty(sign) && all(==('0'), y))) &&
            throw(EMTFormatError("non-canonical year", s))
        length(y) > 9 && throw(EMTFormatError("week-year out of range", s; outofrange=true))
        wy = parse(Int64, y) * (isempty(sign) ? 1 : -1)
        day = parse(Int64, d)
        day < year_length(wy) || throw(EMTFormatError("no day $day in week-year $wy", s; outofrange=true))
        return EMTInstant(wy, day, fractons(f))
    end
    m = valid ? match(MJD_RE, s) : nothing
    if m !== nothing
        sign, n, f = m.captures[1], m.captures[2], something(m.captures[3], "")
        length(n) > 1 && n[1] == '0' && throw(EMTFormatError("non-canonical day count", s))
        units = parse(BigInt, n * f)
        if !isempty(sign)
            iszero(units) && throw(EMTFormatError("negative zero", s))
            units = -units
        end
        length(n) > 15 && throw(EMTFormatError("day count out of range", s; outofrange=true))
        ns = earliest(units, big(10)^length(f)) - MJD_UNIX_EPOCH * NS128
        MIN_UNIX_DAY * NS128 <= ns < (MAX_UNIX_DAY + 1) * NS128 ||
            throw(EMTFormatError("day count out of range", s; outofrange=true))
        return EMTInstant(unix_ns=Int128(ns))
    end
    throw(EMTFormatError("not an Earth Metric Time string", s))
end

"""
    parse(EMTInstant, s)
    tryparse(EMTInstant, s)

Parse a stamp (`"2026@346.534"`), a date (`"2026@346"`), the restricted form
(`"2026emt346.534"`) or a labelled day count (`"mjd61384.534"`, `"MJD 61384.534"`). The
result is the earliest nanosecond inside the interval the string names (for up to 11
fraction digits that is exactly the interval's start), so `parse(EMTInstant, stamp(t, p)) == t`
for `p >= 14` and a parsed string formats back to itself.

Parsing is strict: the whole string must match, with no surrounding white space, no sign
on non-negative years, ASCII digits only, and the day must exist in that week-year. The
short form (`"@346.534"`), the clock form (`".534"`), a time alone (`"534emt"`) and the
URL form (see [`parseurl`](@ref)) are rejected with an [`EMTFormatError`](@ref);
`tryparse` returns `nothing` instead.
"""
Base.parse(::Type{EMTInstant}, s::AbstractString) = parseinstant(s)

function Base.tryparse(::Type{EMTInstant}, s::AbstractString)
    try
        return parseinstant(s)
    catch e
        e isa EMTFormatError || rethrow()
        return nothing
    end
end

"    parseurl(s)\n\n`parse(EMTInstant, s)` that also accepts the URL spelling `\"2026%40346.534\"`."
parseurl(s::AbstractString) = parseinstant(replace(s, "%40" => "@"; count=1))

"""
    parsetime(s) -> Int64

Parse a time alone (`"534emt"`, `"534.12emt"`, or the prose form `"534 EMT"`) into
nanoseconds since the start of the day (the earliest nanosecond inside the named
interval). A time alone is not an instant: it has no date.
"""
function parsetime(s::AbstractString)
    m = isvalid(s) ? match(TIME_RE, s) : nothing
    m === nothing && throw(EMTFormatError("not an Earth Metric Time time of day", s))
    return fractons(m.captures[1] * something(m.captures[2], ""))
end

"""
    isstamp(s) -> Bool

Whether `s` is a valid stamp or date in the `@` form (`"2026@346.534"`).

A stamp has the shape of an e-mail address and of `user@host`, and e-mail validators
accept it. Check this first wherever text is classified as an address, a host or a
mention, and never auto-link a stamp (SPEC section 4).
"""
isstamp(s::AbstractString) = occursin('@', s) && tryparse(EMTInstant, s) !== nothing

# ---------- durations ----------

const UNITS = Dict(:d => (1, "d"), :md => (1_000, "md"), :ud => (1_000_000, "ud"))

"""
    formatduration(ns::Integer; unit=:d, precision=3)
    formatduration(p::Dates.Period; unit=:d, precision=3)

Write a duration as decimal days (`"0.062d"`), millidays (`unit=:md`, `"62.5md"`) or
microdays (`unit=:ud`, `"62500ud"`), truncated toward zero.
"""
function formatduration(ns::Integer; unit::Symbol=:d, precision::Integer=3)
    haskey(UNITS, unit) || throw(ArgumentError("unit must be :d, :md or :ud"))
    p = check_precision(precision, 0)
    scale, suffix = UNITS[unit]
    pow = big(10)^p
    units = abs(big(ns)) * scale * pow ÷ NANOS_PER_DAY
    whole, frac = divrem(units, pow)
    return string(ns < 0 && !iszero(units) ? "-" : "", whole, p > 0 ? string('.', lpad(frac, p, '0')) : "", suffix)
end
formatduration(p::Dates.FixedPeriod; kwargs...) = formatduration(Dates.tons(p); kwargs...)

"""
    parseduration(s) -> Int128

Parse a duration written in decimal days (`"0.0625d"`), millidays (`"62.5md"`) or
microdays (`"10ud"`, also `"10µd"`) into signed nanoseconds. The magnitude is the
smallest one inside the interval the digits name (else truncated toward zero), so a
formatted duration parses back to a value that formats identically, and 14 fraction
digits of a day carry a nanosecond duration exactly.
Strict: an optional `-`, digits with no leading zeros beyond a single `0`, an optional
`.` with 1 to 18 digits, then the unit; no white space.
"""
function parseduration(s::AbstractString)
    m = isvalid(s) ? match(DURATION_RE, s) : nothing
    m === nothing && throw(EMTFormatError("not an Earth Metric Time duration", s))
    sign, n, f, unit = m.captures[1], m.captures[2], something(m.captures[3], ""), m.captures[4]
    length(n) > 1 && n[1] == '0' && throw(EMTFormatError("non-canonical duration", s))
    scale = unit == "d" ? 1 : unit == "md" ? 1_000 : 1_000_000
    # The same rule as for instants, applied to the magnitude.
    ns = earliest(parse(BigInt, n * f), scale * big(10)^length(f))
    ns <= typemax(Int128) || throw(EMTFormatError("duration out of range", s; outofrange=true))
    return isempty(sign) ? Int128(ns) : -Int128(ns)
end

end # module
