//! Earth Metric Time (https://earthmetrictime.com): one decimal clock and one calendar
//! for the whole Earth.
//!
//!     2026@346.534    week-year 2026, day 346, 53.4 % of the UTC day elapsed
//!     534emt          the time of day alone
//!
//!     const emt = @import("emt");
//!     const t = try emt.parse("2026@346.534");
//!     var buf: emt.Buffer = undefined;
//!     _ = try t.stamp(&buf, 3);        // "2026@346.534"
//!     const f = t.fields();            // f.week_year == 2026, f.day == 346, f.weekday == 3
//!
//! The year of an EMT date is the ISO 8601 week-numbering year, NOT the Gregorian year:
//! 1 January 2027 is 2026@368. The field is therefore `week_year` and nothing here is
//! called plain `year`. Days, weeks, weekdays and quarters count from 0.
//!
//! An `Instant` wraps an `i128` count of nanoseconds since the Unix epoch (POSIX time),
//! so it is exact over week-years -999,999,999 to 999,999,999 (`i64` nanoseconds would
//! only reach from 1677 to 2262). The library allocates nothing, does no I/O, uses no
//! floating point and depends only on the language: formatting writes into a caller's
//! `Buffer`. Fractions are truncated, never rounded, and every division of a possibly
//! negative value is `@divFloor` / `@mod`.

/// The length of every EMT day in nanoseconds: exactly 86 400 SI seconds.
pub const ns_per_day: i64 = 86_400_000_000_000;
/// The Modified Julian Date of 1970-01-01.
pub const mjd_unix_epoch: i64 = 40_587;
/// The largest number of fraction digits that can be formatted or parsed.
pub const max_precision: u8 = 18;
/// The supported range of week-years.
pub const min_week_year: i64 = -999_999_999;
pub const max_week_year: i64 = 999_999_999;

/// Every formatted value fits in this buffer.
pub const Buffer = [64]u8;

pub const Error = error{
    /// Not a strictly valid Earth Metric Time string.
    Syntax,
    /// Outside the supported range, or a day that does not exist (2025@364).
    Range,
    /// That number of fraction digits is not allowed for the form.
    Precision,
    /// `plusYears` with `.fail` hit a leap-week day in a short year.
    NoSuchDay,
};

const ns128: i128 = ns_per_day;
const ns_u64: u64 = 86_400_000_000_000; // the same value, for unsigned arithmetic

// ---------- calendar arithmetic (all divisions are FLOOR divisions) ----------

fn daysFromCivil(year: i64, m: i64, d: i64) i64 {
    const y = if (m <= 2) year - 1 else year;
    const era = @divFloor(y, 400);
    const yoe = y - era * 400;
    const mm: i64 = if (m > 2) m - 3 else m + 9;
    const doy = @divFloor(153 * mm + 2, 5) + d - 1;
    const doe = yoe * 365 + @divFloor(yoe, 4) - @divFloor(yoe, 100) + doy;
    return era * 146_097 + doe - 719_468;
}

fn civilYear(unix_day: i64) i64 {
    const z = unix_day + 719_468;
    const era = @divFloor(z, 146_097);
    const doe = z - era * 146_097;
    const yoe = @divFloor(doe - @divFloor(doe, 1_460) + @divFloor(doe, 36_524) - @divFloor(doe, 146_096), 365);
    const doy = doe - (365 * yoe + @divFloor(yoe, 4) - @divFloor(yoe, 100));
    const mp = @divFloor(5 * doy + 2, 153);
    const jan_or_feb: i64 = if (mp >= 10) 1 else 0;
    return yoe + era * 400 + jan_or_feb;
}

fn weekdayOfUnixDay(unix_day: i64) i64 {
    return @mod(unix_day + 3, 7); // 0 = Monday; 1970-01-01 was a Thursday
}

fn yearStartRaw(week_year: i64) i64 {
    const jan4 = daysFromCivil(week_year, 1, 4);
    return jan4 - weekdayOfUnixDay(jan4);
}

fn yearLengthRaw(week_year: i64) i64 {
    return yearStartRaw(week_year + 1) - yearStartRaw(week_year);
}

fn weekYearOk(y: i64) bool {
    return y >= min_week_year and y <= max_week_year;
}

const min_unix_day: i64 = yearStartRaw(min_week_year);
const max_unix_day: i64 = yearStartRaw(max_week_year + 1) - 1;

/// The Unix day (days since 1970-01-01) of day 0 of a week-year: the Monday of the week
/// containing 4 January of that Gregorian year.
pub fn yearStart(week_year: i64) Error!i64 {
    if (!weekYearOk(week_year)) return error.Range;
    return yearStartRaw(week_year);
}

/// The number of days in a week-year: 364, or 371 in a long year.
pub fn yearLength(week_year: i64) Error!u16 {
    if (!weekYearOk(week_year)) return error.Range;
    return @intCast(yearLengthRaw(week_year));
}

/// Whether a week-year has a leap week (371 days). 71 years in every 400 are long.
/// Week-years outside the supported range are reported as not long.
pub fn isLongYear(week_year: i64) bool {
    return weekYearOk(week_year) and yearLengthRaw(week_year) == 371;
}

/// What `plusYears` does when a leap-week day (364-370) lands in a short year.
pub const Overflow = enum {
    /// Move to day 363, the last day of the short year.
    clamp,
    /// Return `error.NoSuchDay`.
    fail,
};

pub const WeekYearDay = struct { week_year: i64, day: u16, clamped: bool };

/// The same day number `n` week-years on.
pub fn plusYears(week_year: i64, day: u16, n: i64, overflow: Overflow) Error!WeekYearDay {
    if (!weekYearOk(week_year) or day >= yearLengthRaw(week_year)) return error.Range;
    if (n > 2 * max_week_year or n < 2 * min_week_year) return error.Range;
    const y = week_year + n;
    if (!weekYearOk(y)) return error.Range;
    if (day >= yearLengthRaw(y)) {
        if (overflow == .fail) return error.NoSuchDay;
        return .{ .week_year = y, .day = 363, .clamped = true };
    }
    return .{ .week_year = y, .day = day, .clamped = false };
}

/// Every EMT field of an instant. All counts start at 0.
pub const Fields = struct {
    /// ISO 8601 week-numbering year. Not the Gregorian year.
    week_year: i64,
    /// Day of the week-year, 0-363 (0-370 in a long year).
    day: u16,
    /// Nanoseconds since 00:00 UTC.
    ns_of_day: u64,
    /// 0 = Monday ... 6 = Sunday.
    weekday: u8,
    /// 0-52; the ISO week number is week + 1.
    week: u8,
    /// 0-3; 4 means the leap week, which belongs to no quarter.
    quarter: u8,
    leap_week: bool,
    long_year: bool,
    /// Whole Modified Julian Date.
    mjd_day: i64,
};

/// The written forms of SPEC section 3.
pub const Form = enum {
    /// 2026@346.53412: the canonical date and time; precision 0-18.
    stamp,
    /// 2026@346: a whole day; precision ignored.
    date,
    /// 2026emt346.53412: the only fallback where '@' is not allowed.
    restricted,
    /// 2026%40346.53412: inside a URL path or query.
    url,
    /// @346.534: display only; never stored, exchanged or parsed.
    short,
    /// 534emt, 534.12emt: the time of day alone; precision 3-18.
    time,
    /// .534: clock faces only; precision 1-18.
    clock,
    /// mjd61384.53412: the Modified Julian Date; precision 0-18.
    mjd,
};

// ---------- a tiny writer over a caller's buffer ----------

const Out = struct {
    buf: *Buffer,
    len: usize = 0,

    fn byte(self: *Out, c: u8) void {
        self.buf[self.len] = c;
        self.len += 1;
    }

    fn text(self: *Out, s: []const u8) void {
        for (s) |c| self.byte(c);
    }

    /// `v` in decimal, zero-padded to at least `width` digits.
    fn uint(self: *Out, value: u128, width: usize) void {
        var tmp: [40]u8 = undefined;
        var n: usize = 0;
        var v = value;
        while (true) {
            tmp[n] = '0' + @as(u8, @intCast(v % 10));
            n += 1;
            v /= 10;
            if (v == 0) break;
        }
        var pad = n;
        while (pad < width) : (pad += 1) self.byte('0');
        while (n > 0) {
            n -= 1;
            self.byte(tmp[n]);
        }
    }

    /// Exactly `precision` digits of ns / per, truncated: long division one digit at a
    /// time. Returns whether any digit is non-zero.
    fn frac(self: *Out, ns_in: u64, per: u64, precision: u8) bool {
        var ns = ns_in;
        var nonzero = false;
        var k: u8 = 0;
        while (k < precision) : (k += 1) {
            ns *= 10;
            const digit: u8 = @intCast(ns / per);
            ns %= per;
            if (digit != 0) nonzero = true;
            self.byte('0' + digit);
        }
        return nonzero;
    }

    fn slice(self: *const Out) []const u8 {
        return self.buf[0..self.len];
    }
};

// ---------- the instant ----------

/// A point on the POSIX time scale with nanosecond resolution, read as Earth Metric Time.
pub const Instant = struct {
    /// Nanoseconds since 1970-01-01T00:00:00Z. Construct with the functions below so
    /// that the value is known to be in range.
    unix_ns: i128,

    /// The earliest and latest representable instants.
    pub const min: Instant = .{ .unix_ns = @as(i128, min_unix_day) * ns128 };
    pub const max: Instant = .{ .unix_ns = (@as(i128, max_unix_day) + 1) * ns128 - 1 };
    /// 1970-01-01T00:00:00Z, which is 1970@003.000.
    pub const unix_epoch: Instant = .{ .unix_ns = 0 };

    /// From nanoseconds since the Unix epoch.
    pub fn fromUnixNs(ns: i128) Error!Instant {
        if (ns < min.unix_ns or ns > max.unix_ns) return error.Range;
        return .{ .unix_ns = ns };
    }

    /// From a Unix day number and the nanoseconds elapsed in that day.
    pub fn fromUnixDay(unix_day_number: i64, ns_of_day: u64) Error!Instant {
        if (unix_day_number < min_unix_day or unix_day_number > max_unix_day or ns_of_day >= ns_u64)
            return error.Range;
        return .{ .unix_ns = @as(i128, unix_day_number) * ns128 + ns_of_day };
    }

    /// From EMT fields. `day` counts from 0 and must exist in the week-year.
    pub fn fromWeekYearDay(week_year: i64, day: u16, ns_of_day: u64) Error!Instant {
        if (!weekYearOk(week_year) or day >= yearLengthRaw(week_year)) return error.Range;
        return fromUnixDay(yearStartRaw(week_year) + day, ns_of_day);
    }

    /// From POSIX seconds and nanoseconds (0..999,999,999), e.g. the two members of a
    /// `timespec` from `clock_gettime(CLOCK_REALTIME)`.
    pub fn fromUnixSeconds(seconds: i64, nanoseconds: u32) Error!Instant {
        if (nanoseconds > 999_999_999) return error.Range;
        return fromUnixNs(@as(i128, seconds) * 1_000_000_000 + nanoseconds);
    }

    /// POSIX seconds (floored) and the remaining nanoseconds.
    pub fn toUnixSeconds(self: Instant) struct { seconds: i64, nanoseconds: u32 } {
        return .{
            .seconds = @intCast(@divFloor(self.unix_ns, 1_000_000_000)),
            .nanoseconds = @intCast(@mod(self.unix_ns, 1_000_000_000)),
        };
    }

    /// The day number counted from 1970-01-01 (negative before it).
    pub fn unixDay(self: Instant) i64 {
        return @intCast(@divFloor(self.unix_ns, ns128));
    }

    /// Nanoseconds since the day began at 00:00 UTC.
    pub fn nsOfDay(self: Instant) u64 {
        return @intCast(@mod(self.unix_ns, ns128));
    }

    /// The thousandths of the day elapsed, 0-999, truncated.
    pub fn millidays(self: Instant) u16 {
        return @intCast(self.nsOfDay() / (ns_u64 / 1000));
    }

    /// Every field at once.
    pub fn fields(self: Instant) Fields {
        const ud = self.unixDay();
        const wd = weekdayOfUnixDay(ud);
        const wy = civilYear(ud - wd + 3); // the year of this week's Thursday
        const day = ud - yearStartRaw(wy);
        return .{
            .week_year = wy,
            .day = @intCast(day),
            .ns_of_day = self.nsOfDay(),
            .weekday = @intCast(wd),
            .week = @intCast(@divFloor(day, 7)),
            .quarter = @intCast(@divFloor(day, 91)),
            .leap_week = day >= 364,
            .long_year = yearLengthRaw(wy) == 371,
            .mjd_day = ud + mjd_unix_epoch,
        };
    }

    // ----- arithmetic -----

    /// The instant `ns` nanoseconds later (earlier if negative); `error.Range` beyond the range.
    pub fn addNs(self: Instant, ns: i128) Error!Instant {
        const sum = @addWithOverflow(self.unix_ns, ns);
        if (sum[1] != 0) return error.Range;
        return fromUnixNs(sum[0]);
    }

    /// The instant `n` days later (earlier if negative), at the same time of day.
    pub fn addDays(self: Instant, n: i64) Error!Instant {
        return self.addNs(@as(i128, n) * ns128);
    }

    /// `self - other` in nanoseconds. Never overflows.
    pub fn diffNs(self: Instant, other: Instant) i128 {
        return self.unix_ns - other.unix_ns;
    }

    /// The same day number and time of day `n` week-years on. There is no year-length
    /// duration unit.
    pub fn plusYears(self: Instant, n: i64, overflow: Overflow) Error!Instant {
        const f = self.fields();
        const r = try emtPlusYears(f.week_year, f.day, n, overflow);
        return fromWeekYearDay(r.week_year, r.day, f.ns_of_day);
    }

    pub fn order(self: Instant, other: Instant) enum { lt, eq, gt } {
        if (self.unix_ns < other.unix_ns) return .lt;
        if (self.unix_ns > other.unix_ns) return .gt;
        return .eq;
    }

    // ----- formatting (fractions are TRUNCATED, never rounded) -----

    fn writeStamp(self: Instant, out: *Out, sep: []const u8, precision: u8, with_year: bool) void {
        const f = self.fields();
        if (with_year) {
            if (f.week_year < 0) out.byte('-');
            out.uint(@abs(f.week_year), 4);
        }
        out.text(sep);
        out.uint(f.day, 3);
        if (precision > 0) {
            out.byte('.');
            _ = out.frac(f.ns_of_day, ns_u64, precision);
        }
    }

    fn writeMjd(self: Instant, out: *Out, precision: u8) void {
        // With M the whole MJD day and F the truncated fraction digits the value is
        // M + 0.F. For negative M that is written -(|M| - 0.F), which needs a borrow
        // when F is not zero.
        const m = self.unixDay() + mjd_unix_epoch;
        var digits: Buffer = undefined;
        var fr = Out{ .buf = &digits };
        const nonzero = fr.frac(self.nsOfDay(), ns_u64, precision);
        out.text("mjd");
        var whole: u64 = @abs(m);
        if (m < 0) {
            out.byte('-');
            if (nonzero) {
                whole -= 1;
                // frac = 10^precision - frac, digit by digit (ten's complement).
                var k: usize = precision - 1;
                while (digits[k] == '0') k -= 1;
                digits[k] = '0' + (10 - (digits[k] - '0'));
                var j: usize = 0;
                while (j < k) : (j += 1) digits[j] = '0' + (9 - (digits[j] - '0'));
            }
        }
        out.uint(whole, 1);
        if (precision > 0) {
            out.byte('.');
            out.text(digits[0..precision]);
        }
    }

    /// Formats the instant in any form into `buf` and returns the text. `precision` is
    /// the number of fraction digits: 0-18 for stamp, restricted, URL, short and MJD;
    /// 3-18 for `.time`; 1-18 for `.clock`; ignored for `.date`.
    pub fn format(self: Instant, buf: *Buffer, form: Form, precision: u8) Error![]const u8 {
        const p: u8 = if (form == .date) 0 else precision;
        const lo: u8 = switch (form) {
            .time => 3,
            .clock => 1,
            else => 0,
        };
        if (p < lo or p > max_precision) return error.Precision;
        var out = Out{ .buf = buf };
        switch (form) {
            .stamp, .date => self.writeStamp(&out, "@", p, true),
            .restricted => self.writeStamp(&out, "emt", p, true),
            .url => self.writeStamp(&out, "%40", p, true),
            .short => self.writeStamp(&out, "@", p, false),
            .time => {
                var digits: Buffer = undefined;
                var all = Out{ .buf = &digits };
                _ = all.frac(self.nsOfDay(), ns_u64, p);
                out.text(digits[0..3]);
                if (p > 3) {
                    out.byte('.');
                    out.text(digits[3..p]);
                }
                out.text("emt");
            },
            .clock => {
                out.byte('.');
                _ = out.frac(self.nsOfDay(), ns_u64, p);
            },
            .mjd => self.writeMjd(&out, p),
        }
        return out.slice();
    }

    /// "2026@346.53412" for precision 5; precision 0 gives the date. With 14 or more
    /// digits a stamp carries the instant exactly.
    pub fn stamp(self: Instant, buf: *Buffer, precision: u8) Error![]const u8 {
        return self.format(buf, .stamp, precision);
    }

    /// "2026@346".
    pub fn date(self: Instant, buf: *Buffer) []const u8 {
        return self.format(buf, .date, 0) catch unreachable;
    }

    /// "2026emt346.53412": the only fallback where '@' is not allowed.
    pub fn restricted(self: Instant, buf: *Buffer, precision: u8) Error![]const u8 {
        return self.format(buf, .restricted, precision);
    }

    /// "2026%40346.53412", for a URL path or query. Never place a stamp directly after
    /// "//": "http://2026@046.534/" is user 2026 at host 38.0.2.22.
    pub fn url(self: Instant, buf: *Buffer, precision: u8) Error![]const u8 {
        return self.format(buf, .url, precision);
    }

    /// "@346.534": DISPLAY ONLY (the year is implied). Never stored or parsed.
    pub fn short(self: Instant, buf: *Buffer, precision: u8) Error![]const u8 {
        return self.format(buf, .short, precision);
    }

    /// The time alone: "534emt" for precision 3, "534.12emt" for precision 5.
    pub fn time(self: Instant, buf: *Buffer, precision: u8) Error![]const u8 {
        return self.format(buf, .time, precision);
    }

    /// ".534": clock faces only.
    pub fn clock(self: Instant, buf: *Buffer, precision: u8) Error![]const u8 {
        return self.format(buf, .clock, precision);
    }

    /// The labelled Modified Julian Date, "mjd61384.53412", truncated toward minus infinity.
    pub fn mjd(self: Instant, buf: *Buffer, precision: u8) Error![]const u8 {
        return self.format(buf, .mjd, precision);
    }

    /// The spoken English form of the time of day, e.g. "five thirty-four E M T".
    pub fn spoken(self: Instant, buf: *Buffer) []const u8 {
        return emtSpoken(buf, self.millidays()) catch unreachable;
    }
};

// Aliases so that methods of Instant can call the free functions of the same name.
const emtPlusYears = plusYears;
const emtSpoken = spoken;

const ones = [_][]const u8{
    "zero",     "one",     "two",     "three",     "four",     "five",     "six",
    "seven",    "eight",   "nine",    "ten",       "eleven",   "twelve",   "thirteen",
    "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen",
};
const tens = [_][]const u8{ "", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety" };

/// The spoken English form of a three-digit time, 0-999 millidays: 534 is
/// "five thirty-four E M T". The first digit is said as a word, then the last two digits
/// as a number; a final 00 is "hundred", 0n is "oh n", and the suffix is always said.
pub fn spoken(buf: *Buffer, md: u16) Error![]const u8 {
    if (md > 999) return error.Range;
    const h = md / 100;
    const r = md % 100;
    var out = Out{ .buf = buf };
    out.text(ones[h]);
    out.byte(' ');
    if (r == 0) {
        out.text("hundred");
    } else if (r < 10) {
        out.text("oh ");
        out.text(ones[r]);
    } else if (r < 20) {
        out.text(ones[r]);
    } else {
        out.text(tens[r / 10]);
        if (r % 10 != 0) {
            out.byte('-');
            out.text(ones[r % 10]);
        }
    }
    out.text(" E M T");
    return out.slice();
}

// ---------- parsing (strict) ----------

fn isDigit(c: u8) bool {
    return c >= '0' and c <= '9';
}

fn digitRun(s: []const u8) usize {
    var n: usize = 0;
    while (n < s.len and isDigit(s[n])) n += 1;
    return n;
}

fn allZero(s: []const u8) bool {
    for (s) |c| if (c != '0') return false;
    return true;
}

fn startsWith(s: []const u8, prefix: []const u8) bool {
    if (s.len < prefix.len) return false;
    for (prefix, 0..) |c, k| if (s[k] != c) return false;
    return true;
}

fn endsWith(s: []const u8, suffix: []const u8) bool {
    if (s.len < suffix.len) return false;
    return startsWith(s[s.len - suffix.len ..], suffix);
}

/// Up to 18 ASCII digits as an integer.
fn smallInt(digits: []const u8) u64 {
    var v: u64 = 0;
    for (digits) |c| v = v * 10 + (c - '0');
    return v;
}

fn pow10(n: usize) u128 {
    var p: u128 = 1;
    var k: usize = 0;
    while (k < n) : (k += 1) p *= 10;
    return p;
}

/// The earliest whole nanosecond inside the interval the fraction digits name,
/// [D, D+1) x 10^-len day; if the interval is narrower than a nanosecond and contains
/// none, the floor of its start (SPEC section 3).
fn fracToNs(digits: []const u8) u64 {
    const scaled: u128 = @as(u128, smallInt(digits)) * @as(u128, ns_u64); // < 8.64e31
    const pow = pow10(digits.len);
    const floor: u64 = @intCast(scaled / pow);
    const rem = scaled % pow;
    // ceil(start) < start + width
    return if (rem != 0 and pow - rem < ns_u64) floor + 1 else floor;
}

/// The same rule for a negative day count -(n + 0.D), whose interval starts at
/// -(n + D x 10^-len) days and runs toward zero: nanoseconds to go back from -n days.
fn fracToNsNegative(digits: []const u8) u64 {
    const scaled: u128 = @as(u128, smallInt(digits)) * @as(u128, ns_u64);
    const pow = pow10(digits.len);
    const floor: u64 = @intCast(scaled / pow);
    return if (scaled % pow >= ns_u64) floor + 1 else floor;
}

/// "" or "." followed by 1..max digits -> the digits.
fn optionalFraction(s: []const u8, max: usize) Error![]const u8 {
    if (s.len == 0) return s;
    if (s[0] != '.') return error.Syntax;
    const digits = s[1..];
    const n = digitRun(digits);
    if (n == 0 or n != digits.len or n > max) return error.Syntax;
    return digits;
}

fn parseStamp(input: []const u8, allow_url: bool) Error!Instant {
    var s = input;
    const neg = s.len > 0 and s[0] == '-';
    if (neg) s = s[1..];
    const n = digitRun(s);
    if (n < 4) return error.Syntax;
    const year = s[0..n];
    s = s[n..];
    if (startsWith(s, "@")) {
        s = s[1..];
    } else if (allow_url and startsWith(s, "%40")) {
        s = s[3..];
    } else if (startsWith(s, "emt")) {
        s = s[3..];
    } else return error.Syntax;
    if (digitRun(s) < 3) return error.Syntax;
    const day = s[0..3];
    const frac = try optionalFraction(s[3..], max_precision);
    if ((n > 4 and year[0] == '0') or (neg and allZero(year))) return error.Syntax; // non-canonical year
    if (n > 9) return error.Range;
    const y: i64 = @intCast(smallInt(year));
    return Instant.fromWeekYearDay(if (neg) -y else y, @intCast(smallInt(day)), fracToNs(frac));
}

fn parseMjd(input: []const u8) Error!Instant {
    var s = if (startsWith(input, "MJD ")) input[4..] else input[3..];
    const neg = s.len > 0 and s[0] == '-';
    if (neg) s = s[1..];
    const n = digitRun(s);
    if (n == 0) return error.Syntax;
    const whole = s[0..n];
    const frac = try optionalFraction(s[n..], max_precision);
    if (n > 1 and whole[0] == '0') return error.Syntax;
    if (neg and allZero(whole) and allZero(frac)) return error.Syntax; // negative zero
    if (n > 15) return error.Range;
    const m: i64 = @intCast(smallInt(whole));
    if (!neg) return Instant.fromUnixDay(m - mjd_unix_epoch, fracToNs(frac));
    const back = fracToNsNegative(frac);
    if (back > 0) return Instant.fromUnixDay(-m - mjd_unix_epoch - 1, ns_u64 - back);
    return Instant.fromUnixDay(-m - mjd_unix_epoch, 0);
}

fn parseAny(s: []const u8, allow_url: bool) Error!Instant {
    if (startsWith(s, "mjd") or startsWith(s, "MJD")) return parseMjd(s);
    return parseStamp(s, allow_url);
}

/// Parses a stamp ("2026@346.534"), a date ("2026@346"), the restricted form
/// ("2026emt346.534") or a labelled day count ("mjd61384.534", "MJD 61384.534").
///
/// The result is the earliest nanosecond inside the interval the string names (for up to
/// 11 fraction digits that is exactly the interval's start), so parsing a stamp of 14 or
/// more digits gives back the instant it was made from, and a parsed string formats
/// back to itself.
///
/// Parsing is strict: the whole string must match, with no surrounding white space, no
/// sign on non-negative years, ASCII digits only, and the day must exist in that
/// week-year. The short form ("@346.534"), the clock form (".534"), a time alone
/// ("534emt") and the URL form (see `parseUrl`) are `error.Syntax`.
pub fn parse(s: []const u8) Error!Instant {
    return parseAny(s, false);
}

/// `parse` that also accepts the URL spelling "2026%40346.534".
pub fn parseUrl(s: []const u8) Error!Instant {
    return parseAny(s, true);
}

/// Parses a time alone ("534emt", "534.12emt", or the prose form "534 EMT") into
/// nanoseconds since the start of the day. A time alone is not an instant.
pub fn parseTime(input: []const u8) Error!u64 {
    var s = input;
    if (endsWith(s, " EMT")) {
        s = s[0 .. s.len - 4];
    } else if (endsWith(s, "emt")) {
        s = s[0 .. s.len - 3];
    } else return error.Syntax;
    if (digitRun(s) < 3) return error.Syntax;
    const decimals = try optionalFraction(s[3..], max_precision - 3);
    var digits: [max_precision]u8 = undefined;
    for (s[0..3], 0..) |c, k| digits[k] = c;
    for (decimals, 0..) |c, k| digits[3 + k] = c;
    return fracToNs(digits[0 .. 3 + decimals.len]);
}

/// Whether `s` is a valid stamp or date in the '@' form ("2026@346.534").
///
/// A stamp has the shape of an e-mail address and of user@host, and e-mail validators
/// accept it. Check this first wherever text is classified as an address, a host or a
/// mention, and never auto-link a stamp (SPEC section 4).
pub fn isStamp(s: []const u8) bool {
    var has_at = false;
    for (s) |c| if (c == '@') {
        has_at = true;
    };
    if (!has_at) return false;
    _ = parseStamp(s, false) catch return false;
    return true;
}

// ---------- durations ----------

/// Units for writing durations. Decidays and centidays are always written as words.
pub const Unit = enum {
    /// Days, "d".
    d,
    /// Millidays (86.4 s), "md".
    md,
    /// Microdays (86.4 ms), "ud". The micro sign is never written.
    ud,

    fn nsPer(self: Unit) u64 {
        return switch (self) {
            .d => 86_400_000_000_000,
            .md => 86_400_000_000,
            .ud => 86_400_000,
        };
    }
};

/// Writes a duration in nanoseconds as decimal days ("0.062d"), millidays ("62.5md") or
/// microdays ("62500ud") with `precision` fraction digits (0-18), truncated toward zero.
pub fn formatDuration(buf: *Buffer, ns: i128, unit: Unit, precision: u8) Error![]const u8 {
    if (precision > max_precision) return error.Precision;
    const per: u128 = unit.nsPer();
    const a: u128 = @abs(ns);
    const whole = a / per;
    var digits: Buffer = undefined;
    var fr = Out{ .buf = &digits };
    const nonzero = fr.frac(@intCast(a % per), @intCast(per), precision) or whole != 0;
    var out = Out{ .buf = buf };
    if (ns < 0 and nonzero) out.byte('-');
    out.uint(whole, 1);
    if (precision > 0) {
        out.byte('.');
        out.text(digits[0..precision]);
    }
    out.text(@tagName(unit));
    return out.slice();
}

/// Parses a duration written in decimal days ("0.0625d"), millidays ("62.5md") or
/// microdays ("10ud", also with the micro sign) into signed nanoseconds. The magnitude
/// is the smallest one inside the interval the digits name (else truncated toward
/// zero), so a formatted duration parses back to a value that formats identically, and
/// 14 fraction digits of a day carry a nanosecond duration exactly. Strict: an optional '-', digits with no leading zeros beyond a single
/// 0, an optional '.' with 1 to 18 digits, then the unit; no white space. A value that
/// does not fit `i128` is `error.Range`.
pub fn parseDuration(input: []const u8) Error!i128 {
    var s = input;
    var per: u128 = undefined;
    if (endsWith(s, "md")) {
        s = s[0 .. s.len - 2];
        per = Unit.md.nsPer();
    } else if (endsWith(s, "ud")) {
        s = s[0 .. s.len - 2];
        per = Unit.ud.nsPer();
    } else if (endsWith(s, "\xC2\xB5d")) { // the micro sign, U+00B5, in UTF-8
        s = s[0 .. s.len - 3];
        per = Unit.ud.nsPer();
    } else if (endsWith(s, "d")) {
        s = s[0 .. s.len - 1];
        per = Unit.d.nsPer();
    } else return error.Syntax;
    const neg = s.len > 0 and s[0] == '-';
    if (neg) s = s[1..];
    const n = digitRun(s);
    if (n == 0 or (n > 1 and s[0] == '0')) return error.Syntax;
    const frac = try optionalFraction(s[n..], max_precision);
    // |ns| = whole * per + floor(frac * per / 10^len): the reference formula, split so
    // that overflow is detected instead of wrapping.
    var whole: u128 = 0;
    for (s[0..n]) |c| {
        const times10 = @mulWithOverflow(whole, @as(u128, 10));
        if (times10[1] != 0) return error.Range;
        const plus = @addWithOverflow(times10[0], @as(u128, c - '0'));
        if (plus[1] != 0) return error.Range;
        whole = plus[0];
    }
    const product = @mulWithOverflow(whole, per);
    if (product[1] != 0) return error.Range;
    // The last term follows the same rule as for instants: the digits name an interval
    // per / 10^len ns wide; take the smallest whole nanosecond inside it, else the floor.
    const pow = pow10(frac.len);
    const scaled = @as(u128, smallInt(frac)) * per;
    const rem = scaled % pow;
    const part = scaled / pow + @as(u128, if (rem != 0 and pow - rem < per) 1 else 0);
    const total = @addWithOverflow(product[0], part);
    if (total[1] != 0 or total[0] > (1 << 127) - 1) return error.Range;
    const magnitude: i128 = @intCast(total[0]);
    return if (neg) -magnitude else magnitude;
}
