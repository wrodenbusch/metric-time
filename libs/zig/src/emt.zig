// SPDX-License-Identifier: MIT OR Apache-2.0
//! Earth Metric Time (https://earthmetrictime.org): one decimal clock and one calendar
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
//! called plain `year`. In `Fields`, days, weeks, weekdays and quarters count from 0 (for
//! arithmetic); `labels()` gives the 1-based display labels (ISO week 1-53, weekday
//! 1 = Monday, Q1-Q4, week of the quarter 1-13) and `words()` writes dates out in English.
//!
//! An `Instant` wraps an `i128` count of nanoseconds since the Unix epoch (POSIX time),
//! so it is exact over week-years -999,999,999 to 999,999,999 (`i64` nanoseconds would
//! only reach from 1677 to 2262). The library allocates nothing, does no I/O, uses no
//! floating point and depends only on the language: formatting writes into a caller's
//! `Buffer`. Fractions are truncated, never rounded, and every division of a possibly
//! negative value is `@divFloor` / `@mod`.

/// The SPEC.md draft this file implements, and the `spec_version` of the vectors it passes.
pub const spec_version = "1.0-draft7";

/// The length of every EMT day in nanoseconds: exactly 86 400 SI seconds.
pub const ns_per_day: i64 = 86_400_000_000_000;
/// The Modified Julian Date of 1970-01-01.
pub const mjd_unix_epoch: i64 = 40_587;
/// The largest number of fraction digits that can be formatted or parsed.
pub const max_precision: u8 = 18;
/// The default number of fraction digits for stamps, restricted, URL and MJD forms (SPEC 3).
pub const default_precision: u8 = 5;
/// The default number of fraction digits for a time alone, the clock and the short form.
pub const default_time_precision: u8 = 3;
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

/// What the parsers can return (a subset of `Error`).
pub const ParseError = error{ Syntax, Range };
/// What the constructors and instant arithmetic can return (a subset of `Error`).
pub const RangeError = error{Range};
/// What formatting can return (a subset of `Error`).
pub const PrecisionError = error{Precision};
/// What `plusYears` can return (a subset of `Error`).
pub const PlusYearsError = error{ Range, NoSuchDay };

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
pub fn yearStart(week_year: i64) RangeError!i64 {
    if (!weekYearOk(week_year)) return error.Range;
    return yearStartRaw(week_year);
}

/// The number of days in a week-year: 364, or 371 in a long year.
pub fn yearLength(week_year: i64) RangeError!u16 {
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
pub fn plusYears(week_year: i64, day: u16, n: i64, overflow: Overflow) PlusYearsError!WeekYearDay {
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

/// The result of `Instant.order`; the same tags as `std.math.Order`.
pub const Order = enum { lt, eq, gt };

/// The result of `Instant.toUnixSeconds`.
pub const UnixSeconds = struct {
    /// Whole POSIX seconds, floored (so negative before 1970 even within a second).
    seconds: i64,
    /// 0-999,999,999.
    nanoseconds: u32,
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
    /// Nanoseconds since 1970-01-01T00:00:00Z. Construct with the functions below
    /// (`fromUnixNs` and friends), which check the range. An `Instant` written directly
    /// as `.{ .unix_ns = x }` with `x` outside `[min.unix_ns, max.unix_ns]` is not
    /// illegal behaviour, but it is read as `min` or `max` by every method (its value is
    /// clamped), so it never traps; `addNs` and `order` still see the raw value.
    unix_ns: i128,

    /// The earliest and latest representable instants.
    pub const min: Instant = .{ .unix_ns = @as(i128, min_unix_day) * ns128 };
    pub const max: Instant = .{ .unix_ns = (@as(i128, max_unix_day) + 1) * ns128 - 1 };
    /// 1970-01-01T00:00:00Z, which is 1970@003.000.
    pub const unix_epoch: Instant = .{ .unix_ns = 0 };

    /// From nanoseconds since the Unix epoch.
    pub fn fromUnixNs(ns: i128) RangeError!Instant {
        if (ns < min.unix_ns or ns > max.unix_ns) return error.Range;
        return .{ .unix_ns = ns };
    }

    /// From a Unix day number and the nanoseconds elapsed in that day.
    pub fn fromUnixDay(unix_day_number: i64, ns_of_day: u64) RangeError!Instant {
        if (unix_day_number < min_unix_day or unix_day_number > max_unix_day or ns_of_day >= ns_u64)
            return error.Range;
        return .{ .unix_ns = @as(i128, unix_day_number) * ns128 + ns_of_day };
    }

    /// From EMT fields. `day` counts from 0 and must exist in the week-year.
    pub fn fromWeekYearDay(week_year: i64, day: u16, ns_of_day: u64) RangeError!Instant {
        if (!weekYearOk(week_year) or day >= yearLengthRaw(week_year)) return error.Range;
        return fromUnixDay(yearStartRaw(week_year) + day, ns_of_day);
    }

    /// From POSIX seconds and nanoseconds (0..999,999,999), e.g. the two members of a
    /// `timespec` from `clock_gettime(CLOCK_REALTIME)`.
    pub fn fromUnixSeconds(seconds: i64, nanoseconds: u32) RangeError!Instant {
        if (nanoseconds > 999_999_999) return error.Range;
        return fromUnixNs(@as(i128, seconds) * 1_000_000_000 + nanoseconds);
    }

    /// `unix_ns` clamped to the supported range (see the field's comment).
    fn clamped(self: Instant) i128 {
        if (self.unix_ns < min.unix_ns) return min.unix_ns;
        if (self.unix_ns > max.unix_ns) return max.unix_ns;
        return self.unix_ns;
    }

    /// POSIX seconds (floored) and the remaining nanoseconds.
    pub fn toUnixSeconds(self: Instant) UnixSeconds {
        return .{
            .seconds = @intCast(@divFloor(self.clamped(), 1_000_000_000)),
            .nanoseconds = @intCast(@mod(self.clamped(), 1_000_000_000)),
        };
    }

    /// The day number counted from 1970-01-01 (negative before it).
    pub fn unixDay(self: Instant) i64 {
        return @intCast(@divFloor(self.clamped(), ns128));
    }

    /// Nanoseconds since the day began at 00:00 UTC.
    pub fn nsOfDay(self: Instant) u64 {
        return @intCast(@mod(self.clamped(), ns128));
    }

    /// The thousandths of the day elapsed, 0-999, truncated.
    pub fn millidays(self: Instant) u16 {
        return @intCast(self.nsOfDay() / (ns_u64 / 1000));
    }

    /// Every field at once. Counts start at 0; see `labels` for the 1-based labels.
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

    /// The 1-based display labels of the instant's day (SPEC 3a).
    pub fn labels(self: Instant) Labels {
        const f = self.fields();
        return labelsOf(f.day);
    }

    /// The instant's day written out in English (SPEC 3a), e.g. "the 11th Thursday of
    /// Q4 2026" for `.quarter`. See `words`.
    pub fn words(self: Instant, buf: *Buffer, style: WordsStyle) []const u8 {
        const f = self.fields();
        return writeWords(buf, f.week_year, f.day, style);
    }

    /// The instant `delta` nanoseconds later (earlier if negative); `error.Range` beyond the range.
    pub fn addNs(self: Instant, delta: i128) RangeError!Instant {
        const sum = @addWithOverflow(self.unix_ns, delta);
        if (sum[1] != 0) return error.Range;
        return fromUnixNs(sum[0]);
    }

    /// The instant `n` days later (earlier if negative), at the same time of day.
    pub fn addDays(self: Instant, n: i64) RangeError!Instant {
        return self.addNs(@as(i128, n) * ns128);
    }

    /// `self - other` in nanoseconds (of the clamped values). Never overflows.
    pub fn diffNs(self: Instant, other: Instant) i128 {
        return self.clamped() - other.clamped();
    }

    /// The same day number and time of day `n` week-years on. There is no year-length
    /// duration unit.
    pub fn plusYears(self: Instant, n: i64, overflow: Overflow) PlusYearsError!Instant {
        const f = self.fields();
        const r = try emtPlusYears(f.week_year, f.day, n, overflow);
        return fromWeekYearDay(r.week_year, r.day, f.ns_of_day);
    }

    /// Which instant is earlier. `Order` has the same tags as `std.math.Order`.
    pub fn order(self: Instant, other: Instant) Order {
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
    pub fn render(self: Instant, buf: *Buffer, form: Form, precision: u8) PrecisionError![]const u8 {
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

    /// The hook for `std.fmt`'s `{f}`: writes the stamp with the default 5 digits, so
    /// `std.debug.print("{f}", .{t})` prints "2026@346.53400". `w` is any writer with
    /// `writeAll` (a `*std.Io.Writer`); taking `anytype` keeps this file free of `std`.
    pub fn format(self: Instant, w: anytype) !void {
        var b: Buffer = undefined;
        try w.writeAll(self.render(&b, .stamp, default_precision) catch unreachable);
    }

    /// "2026@346.53412" for precision 5; precision 0 gives the date. With 14 or more
    /// digits a stamp carries the instant exactly.
    pub fn stamp(self: Instant, buf: *Buffer, precision: u8) PrecisionError![]const u8 {
        return self.render(buf, .stamp, precision);
    }

    /// "2026@346".
    pub fn date(self: Instant, buf: *Buffer) []const u8 {
        return self.render(buf, .date, 0) catch unreachable;
    }

    /// "2026emt346.53412": the only fallback where '@' is not allowed.
    pub fn restricted(self: Instant, buf: *Buffer, precision: u8) PrecisionError![]const u8 {
        return self.render(buf, .restricted, precision);
    }

    /// "2026%40346.53412", for a URL path or query. Never place a stamp directly after
    /// "//": "http://2026@046.534/" is user 2026 at host 38.0.2.22.
    pub fn url(self: Instant, buf: *Buffer, precision: u8) PrecisionError![]const u8 {
        return self.render(buf, .url, precision);
    }

    /// "@346.534": DISPLAY ONLY (the year is implied). Never stored or parsed.
    pub fn short(self: Instant, buf: *Buffer, precision: u8) PrecisionError![]const u8 {
        return self.render(buf, .short, precision);
    }

    /// The time alone: "534emt" for precision 3, "534.12emt" for precision 5.
    pub fn time(self: Instant, buf: *Buffer, precision: u8) PrecisionError![]const u8 {
        return self.render(buf, .time, precision);
    }

    /// ".534": clock faces only.
    pub fn clock(self: Instant, buf: *Buffer, precision: u8) PrecisionError![]const u8 {
        return self.render(buf, .clock, precision);
    }

    /// The labelled Modified Julian Date, "mjd61384.53412", truncated toward minus infinity.
    pub fn mjd(self: Instant, buf: *Buffer, precision: u8) PrecisionError![]const u8 {
        return self.render(buf, .mjd, precision);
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
pub fn spoken(buf: *Buffer, md: u16) RangeError![]const u8 {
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
fn optionalFraction(s: []const u8, max: usize) ParseError![]const u8 {
    if (s.len == 0) return s;
    if (s[0] != '.') return error.Syntax;
    const digits = s[1..];
    const n = digitRun(digits);
    if (n == 0 or n != digits.len or n > max) return error.Syntax;
    return digits;
}

fn parseStamp(input: []const u8, allow_url: bool) ParseError!Instant {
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

fn parseMjd(input: []const u8) ParseError!Instant {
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

fn parseAny(s: []const u8, allow_url: bool) ParseError!Instant {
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
pub fn parse(s: []const u8) ParseError!Instant {
    return parseAny(s, false);
}

/// `parse` that also accepts the URL spelling "2026%40346.534".
pub fn parseUrl(s: []const u8) ParseError!Instant {
    return parseAny(s, true);
}

/// Parses a time alone ("534emt", "534.12emt", or the prose form "534 EMT") into
/// nanoseconds since the start of the day. A time alone is not an instant.
pub fn parseTime(input: []const u8) ParseError!u64 {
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

/// Whether `s` is a valid stamp or date in the '@' form ("2026@346.534"). This is a
/// semantic check: a stamp-shaped string naming a day that does not exist ("2025@364") or
/// a year beyond the supported range returns false.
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

/// The named units of duration (SPEC 3b) in nanoseconds: `emt.units.centiday` is
/// 864,000,000,000 ns (14 min 24 s). Integers, never floating point.
pub const units = struct {
    /// "d", 24 h.
    pub const day: i64 = 86_400_000_000_000;
    /// "dd", everyday name "deci": 2 h 24 min.
    pub const deciday: i64 = 8_640_000_000_000;
    /// "cd", everyday name "centi": 14 min 24 s.
    pub const centiday: i64 = 864_000_000_000;
    /// "md", everyday name "milli": 86.4 s.
    pub const milliday: i64 = 86_400_000_000;
    /// "ud" (also read as "µd"), everyday name "micro": 86.4 ms.
    pub const microday: i64 = 86_400_000;
};

/// Units for writing and reading durations; the tag name is the symbol.
pub const Unit = enum {
    /// Days, "d".
    d,
    /// Decidays (2 h 24 min), "dd".
    dd,
    /// Centidays (14 min 24 s), "cd".
    cd,
    /// Millidays (86.4 s), "md".
    md,
    /// Microdays (86.4 ms), "ud". The micro sign is never written.
    ud,

    /// The unit's length in nanoseconds (the matching `units` constant).
    pub fn ns(self: Unit) i64 {
        return switch (self) {
            .d => units.day,
            .dd => units.deciday,
            .cd => units.centiday,
            .md => units.milliday,
            .ud => units.microday,
        };
    }

    fn nsPer(self: Unit) u64 {
        return @intCast(self.ns());
    }
};

/// Writes a duration in nanoseconds as decimal days ("0.062d"), decidays ("dd"), centidays
/// ("2cd"), millidays ("62.5md") or microdays ("62500ud") with `precision` fraction digits
/// (0-18), truncated toward zero.
pub fn formatDuration(buf: *Buffer, ns: i128, unit: Unit, precision: u8) PrecisionError![]const u8 {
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
pub fn parseDuration(input: []const u8) ParseError!i128 {
    var s = input;
    var per: u128 = undefined;
    if (endsWith(s, "dd")) {
        s = s[0 .. s.len - 2];
        per = Unit.dd.nsPer();
    } else if (endsWith(s, "cd")) {
        s = s[0 .. s.len - 2];
        per = Unit.cd.nsPer();
    } else if (endsWith(s, "md")) {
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
    return durationNumber(s, per);
}

/// "-?digits(.digits)?" (canonical) in units of `per` ns -> signed ns, by the earliest rule.
fn durationNumber(text: []const u8, per: u128) ParseError!i128 {
    var s = text;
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

// ---------- weeks, quarters and dates in words (SPEC section 3a, English) ----------

/// English weekday names, indexed by the 0-based weekday (0 = Monday).
pub const weekday_names = [7][]const u8{ "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday" };
/// Casual names for the quarters (northern hemisphere), indexed by quarter_number - 1.
/// They name quarters, not astronomical seasons; use Q1-Q4 in contracts and software.
pub const season_names = [4][]const u8{ "Winter", "Spring", "Summer", "Fall" };

/// The 1-based display labels of a day (SPEC 3a). Weeks, weekdays and quarters are
/// labels and count from 1; the 0-based fields of `Fields` are for arithmetic.
pub const Labels = struct {
    /// 1-53, equal to the ISO 8601 week number.
    iso_week: u8,
    /// 1 = Monday ... 7 = Sunday.
    iso_weekday: u8,
    /// 1-4; null in the leap week, which belongs to no quarter.
    quarter_number: ?u8,
    /// 1-13; null in the leap week.
    week_of_quarter: ?u8,
    /// "Monday" ... "Sunday".
    weekday_name: []const u8,
    /// Days 364-370.
    leap_week: bool,
    /// 1-13: the optional four-week moon (draft 7); null in the leap week.
    moon: ?u8,
    /// 1-28: the day of the moon; null in the leap week. Every moon begins on a Monday.
    day_of_moon: ?u8,
};

fn labelsOf(day: u16) Labels {
    const leap = day >= 364;
    return .{
        .iso_week = @intCast(day / 7 + 1),
        .iso_weekday = @intCast(day % 7 + 1),
        .quarter_number = if (leap) null else @as(u8, @intCast(day / 91 + 1)),
        .week_of_quarter = if (leap) null else @as(u8, @intCast((day % 91) / 7 + 1)),
        .weekday_name = weekday_names[day % 7],
        .leap_week = leap,
        .moon = if (leap) null else @as(u8, @intCast(day / 28 + 1)),
        .day_of_moon = if (leap) null else @as(u8, @intCast(day % 28 + 1)),
    };
}

/// The 1-based display labels of a day of a week-year. `error.Range` if the day does not
/// exist in that week-year.
pub fn labels(week_year: i64, day: u16) RangeError!Labels {
    if (!weekYearOk(week_year) or day >= yearLengthRaw(week_year)) return error.Range;
    return labelsOf(day);
}

/// The written-out forms of SPEC 3a, shown here for 2026@346.
pub const WordsStyle = enum {
    /// "2026 day 346"
    day,
    /// "the 11th Thursday of Q4 2026"; in the leap week "leap Thursday 2026"
    quarter,
    /// "the 11th Thursday of Fall 2026"; in the leap week "leap Thursday 2026"
    season,
    /// "the 50th Thursday of 2026" (the ordinal is the ISO week)
    year,
    /// "Thursday of week 50, 2026"
    week,
    /// "Thursday · week 50 · Q4"; in the leap week "Thursday · leap week"
    display,
    /// "moon 13, day 11, 2026" (draft 7); in the leap week "leap Thursday 2026"
    moon,
};

/// A day of a week-year, as returned by `parseWords`.
pub const YearDay = struct { week_year: i64, day: u16 };

fn writeOrdinal(out: *Out, n: u16) void {
    out.uint(n, 1);
    const tail = n % 100;
    out.text(if (tail >= 10 and tail <= 20) "th" else switch (n % 10) {
        1 => "st",
        2 => "nd",
        3 => "rd",
        else => "th",
    });
}

fn writeYear(out: *Out, week_year: i64) void {
    if (week_year < 0) out.byte('-');
    out.uint(@abs(week_year), 4);
}

fn writeLeap(out: *Out, l: Labels, week_year: i64) void {
    out.text("leap ");
    out.text(l.weekday_name);
    out.byte(' ');
    writeYear(out, week_year);
}

fn writeWords(buf: *Buffer, week_year: i64, day: u16, style: WordsStyle) []const u8 {
    const l = labelsOf(day);
    var out = Out{ .buf = buf };
    const leap_form = l.leap_week and (style == .quarter or style == .season or style == .moon);
    switch (style) {
        .day => {
            writeYear(&out, week_year);
            out.text(" day ");
            out.uint(day, 3);
        },
        .display => {
            out.text(l.weekday_name);
            if (l.leap_week) {
                out.text(" \xC2\xB7 leap week"); // U+00B7 middle dot
            } else {
                out.text(" \xC2\xB7 week ");
                out.uint(l.iso_week, 1);
                out.text(" \xC2\xB7 Q");
                out.uint(l.quarter_number.?, 1);
            }
        },
        .moon => if (leap_form) writeLeap(&out, l, week_year) else {
            out.text("moon ");
            out.uint(l.moon.?, 1);
            out.text(", day ");
            out.uint(l.day_of_moon.?, 1);
            out.text(", ");
            writeYear(&out, week_year);
        },
        .quarter, .season => if (leap_form) writeLeap(&out, l, week_year) else {
            out.text("the ");
            writeOrdinal(&out, l.week_of_quarter.?);
            out.byte(' ');
            out.text(l.weekday_name);
            out.text(" of ");
            if (style == .quarter) {
                out.byte('Q');
                out.uint(l.quarter_number.?, 1);
            } else out.text(season_names[l.quarter_number.? - 1]);
            out.byte(' ');
            writeYear(&out, week_year);
        },
        .year => {
            out.text("the ");
            writeOrdinal(&out, l.iso_week);
            out.byte(' ');
            out.text(l.weekday_name);
            out.text(" of ");
            writeYear(&out, week_year);
        },
        .week => {
            out.text(l.weekday_name);
            out.text(" of week ");
            out.uint(l.iso_week, 1);
            out.text(", ");
            writeYear(&out, week_year);
        },
    }
    return out.slice();
}

/// Writes a day of a week-year out in English with exactly the reference's wording
/// (SPEC 3a) into `buf`. `error.Range` if the day does not exist in that week-year.
pub fn words(buf: *Buffer, week_year: i64, day: u16, style: WordsStyle) RangeError![]const u8 {
    if (!weekYearOk(week_year) or day >= yearLengthRaw(week_year)) return error.Range;
    return writeWords(buf, week_year, day, style);
}

/// A tiny cursor for the strict word grammar.
const Scan = struct {
    s: []const u8,

    fn lit(self: *Scan, prefix: []const u8) bool {
        if (!startsWith(self.s, prefix)) return false;
        self.s = self.s[prefix.len..];
        return true;
    }

    /// One of `names`, matched exactly; its index.
    fn oneOf(self: *Scan, names: []const []const u8) ?usize {
        for (names, 0..) |name, k| if (self.lit(name)) return k;
        return null;
    }

    /// [1-9][0-9]? -> 1..99
    fn small(self: *Scan) ?u16 {
        const n = digitRun(self.s);
        if (n == 0 or n > 2 or self.s[0] == '0') return null;
        const v: u16 = @intCast(smallInt(self.s[0..n]));
        self.s = self.s[n..];
        return v;
    }

    /// An ordinal "1st", "11th", "22nd" ... with the correct suffix for the number.
    fn ordinal(self: *Scan) ParseError!u16 {
        const n = self.small() orelse return error.Syntax;
        var b: Buffer = undefined;
        var o = Out{ .buf = &b };
        writeOrdinal(&o, n);
        if (!startsWith(self.s, o.slice()[o.len - 2 ..])) return error.Syntax;
        self.s = self.s[2..];
        return n;
    }

    /// -?[0-9]{4,} that ends the string, canonical (no "-0000", no leading zero beyond
    /// four digits); more than nine digits is `error.Range`.
    fn yearAtEnd(self: *Scan) ParseError!i64 {
        var t = self.s;
        const neg = t.len > 0 and t[0] == '-';
        if (neg) t = t[1..];
        const n = digitRun(t);
        if (n < 4 or n != t.len) return error.Syntax;
        if ((n > 4 and t[0] == '0') or (neg and allZero(t))) return error.Syntax;
        if (n > 9) return error.Range;
        const y: i64 = @intCast(smallInt(t));
        self.s = t[n..];
        return if (neg) -y else y;
    }
};

fn checkedDay(week_year: i64, day: u32) ParseError!YearDay {
    if (!weekYearOk(week_year) or day >= yearLengthRaw(week_year)) return error.Range;
    return .{ .week_year = week_year, .day = @intCast(day) };
}

/// Reads exactly the forms `words` writes (including the moon form, and "Autumn" for "Fall") back into a day of a
/// week-year. Strict: exact casing and single spaces, the correct ordinal suffix, no
/// surrounding white space, a canonical year. Free-form language is out of scope.
/// `error.Syntax` if the text is not one of the forms; `error.Range` if it names a day
/// that does not exist ("leap Thursday 2025", "2026 day 371").
pub fn parseWords(input: []const u8) ParseError!YearDay {
    var c = Scan{ .s = input };
    if (c.lit("the ")) {
        // "the Nth Weekday of " then "Q4 2026", "Fall 2026" or "2026"
        const n = try c.ordinal();
        if (!c.lit(" ")) return error.Syntax;
        const wd = c.oneOf(&weekday_names) orelse return error.Syntax;
        if (!c.lit(" of ")) return error.Syntax;
        var quarter: ?u32 = null;
        if (c.lit("Q")) {
            if (c.s.len == 0 or c.s[0] < '1' or c.s[0] > '4') return error.Syntax;
            quarter = c.s[0] - '1';
            c.s = c.s[1..];
            if (!c.lit(" ")) return error.Syntax;
        } else if (c.oneOf(&[_][]const u8{ "Winter ", "Spring ", "Summer ", "Fall ", "Autumn " })) |k| {
            quarter = @intCast(@min(k, 3));
        }
        const y = try c.yearAtEnd();
        if (quarter) |q| {
            if (n > 13) return error.Range; // a quarter has 13 weeks
            return checkedDay(y, q * 91 + (n - 1) * 7 + @as(u32, @intCast(wd)));
        }
        return checkedDay(y, (@as(u32, n) - 1) * 7 + @as(u32, @intCast(wd)));
    }
    if (c.lit("leap ")) {
        const wd = c.oneOf(&weekday_names) orelse return error.Syntax;
        if (!c.lit(" ")) return error.Syntax;
        return checkedDay(try c.yearAtEnd(), 364 + @as(u32, @intCast(wd)));
    }
    if (c.lit("moon ")) {
        // "moon 13, day 11, 2026"
        const mo = c.small() orelse return error.Syntax;
        if (!c.lit(", day ")) return error.Syntax;
        const dm = c.small() orelse return error.Syntax;
        if (!c.lit(", ")) return error.Syntax;
        const y = try c.yearAtEnd();
        if (mo > 13 or dm > 28) return error.Range; // 13 moons of 28 days
        return checkedDay(y, (@as(u32, mo) - 1) * 28 + dm - 1);
    }
    if (c.oneOf(&weekday_names)) |wd| {
        // "Thursday of week 50, 2026"
        if (!c.lit(" of week ")) return error.Syntax;
        const w = c.small() orelse return error.Syntax;
        if (!c.lit(", ")) return error.Syntax;
        return checkedDay(try c.yearAtEnd(), (@as(u32, w) - 1) * 7 + @as(u32, @intCast(wd)));
    }
    // "2026 day 346"
    const sp = indexOfByte(input, ' ') orelse return error.Syntax;
    var head = Scan{ .s = input[0..sp] };
    const y = try head.yearAtEnd();
    c.s = input[sp..];
    if (!c.lit(" day ") or c.s.len != 3 or digitRun(c.s) != 3) return error.Syntax;
    return checkedDay(y, @intCast(smallInt(c.s)));
}

fn indexOfByte(s: []const u8, b: u8) ?usize {
    for (s, 0..) |c, k| if (c == b) return k;
    return null;
}

// ----- recurrences -----

/// The day number of the `n`th given weekday of a quarter: `n` = 1..13, or -1..-13
/// counting from the end (the last Friday of a quarter is its 13th). `quarter_number` is
/// 1-4 and `iso_weekday` 1 = Monday ... 7 = Sunday. The answer is the same every year:
/// "every third Monday of the quarter" is days 014, 105, 196 and 287.
pub fn nthWeekdayOfQuarter(week_year: i64, quarter_number: u8, n: i8, iso_weekday: u8) RangeError!u16 {
    if (!weekYearOk(week_year) or quarter_number < 1 or quarter_number > 4 or
        iso_weekday < 1 or iso_weekday > 7 or n == 0 or n < -13 or n > 13) return error.Range;
    const week: u16 = @intCast(if (n > 0) n - 1 else 13 + n);
    return (@as(u16, quarter_number) - 1) * 91 + week * 7 + iso_weekday - 1;
}

/// The day number of the `n`th given weekday of a week-year: `n` = 1..52 (53 in a long
/// year), or negative counting from the end. The `n`th Thursday is in ISO week `n`.
pub fn nthWeekdayOfYear(week_year: i64, n: i8, iso_weekday: u8) RangeError!u16 {
    if (!weekYearOk(week_year)) return error.Range;
    const weeks: i16 = @intCast(@divFloor(yearLengthRaw(week_year), 7));
    if (iso_weekday < 1 or iso_weekday > 7 or n == 0 or n < -weeks or n > weeks) return error.Range;
    const week: u16 = @intCast(if (n > 0) n - 1 else weeks + n);
    return week * 7 + iso_weekday - 1;
}

/// The start (00:00 UTC) of the next `n`th-`iso_weekday`-of-the-quarter strictly after
/// `after`, e.g. the next "third Monday of the quarter". `error.Range` for bad arguments
/// or if the answer lies beyond the supported range.
pub fn nextQuarterly(after: Instant, n: i8, iso_weekday: u8) RangeError!Instant {
    const wy = after.fields().week_year;
    for ([_]i64{ wy, wy + 1 }) |y| {
        var q: u8 = 1;
        while (q <= 4) : (q += 1) {
            const t = try Instant.fromWeekYearDay(y, try nthWeekdayOfQuarter(y, q, n, iso_weekday), 0);
            if (t.unix_ns > after.clamped()) return t;
        }
    }
    unreachable; // a quarter later always exists within two week-years
}

// ----- durations in words (SPEC 3b) -----

/// The two ways of naming a unit in words.
pub const DurationStyle = enum {
    /// Everyday names, no plural: "2 centi", "1 deci", "3 milli", "5 micro"; days are
    /// "1 day" / "2 days".
    short,
    /// "2 centidays", "1 deciday", "0.5 days", "3 millidays", "5 microdays".
    formal,
};

const unit_words = [5]struct { unit: Unit, one: []const u8, many: []const u8, short: []const u8 }{
    .{ .unit = .d, .one = "day", .many = "days", .short = "" },
    .{ .unit = .dd, .one = "deciday", .many = "decidays", .short = "deci" },
    .{ .unit = .cd, .one = "centiday", .many = "centidays", .short = "centi" },
    .{ .unit = .md, .one = "milliday", .many = "millidays", .short = "milli" },
    .{ .unit = .ud, .one = "microday", .many = "microdays", .short = "micro" },
};

/// The largest unit of which `ns` holds at least one whole; microdays below that.
pub fn autoUnit(ns: i128) Unit {
    const a = @abs(ns);
    for (unit_words) |w| if (a >= @as(u128, w.unit.nsPer())) return w.unit;
    return .ud;
}

/// Writes a duration in words: the number exactly as `formatDuration` writes it
/// (truncated toward zero, `precision` decimals), a space, then the unit's name, singular
/// only when the number is exactly "1" or "-1". `unit` null means automatic: the largest
/// unit holding at least one whole, so 30 minutes is "2 centi" and 36 hours "1 day".
pub fn durationWords(buf: *Buffer, ns: i128, unit: ?Unit, style: DurationStyle, precision: u8) PrecisionError![]const u8 {
    const u = unit orelse autoUnit(ns);
    var tmp: Buffer = undefined;
    const full = try formatDuration(&tmp, ns, u, precision);
    const num = full[0 .. full.len - @tagName(u).len];
    const w = unit_words[@backingInt(u)];
    const one = eqlBytes(num, "1") or eqlBytes(num, "-1");
    const name = if (style == .short and w.short.len > 0) w.short else if (one) w.one else w.many;
    var out = Out{ .buf = buf };
    out.text(num);
    out.byte(' ');
    out.text(name);
    return out.slice();
}

fn eqlBytes(a: []const u8, b: []const u8) bool {
    return a.len == b.len and startsWith(a, b);
}

/// Strictly reads a duration in words, in either style ("2 centi", "1 deciday",
/// "0.5 days"), into signed nanoseconds by the same rule as `parseDuration`. One space,
/// lower case; a singular name only with the number exactly 1 or -1, a plural name never
/// with it; the short names have one form.
pub fn parseDurationWords(input: []const u8) ParseError!i128 {
    const sp = indexOfByte(input, ' ') orelse return error.Syntax;
    const num = input[0..sp];
    const word = input[sp + 1 ..];
    const one = eqlBytes(num, "1") or eqlBytes(num, "-1");
    for (unit_words) |w| {
        if (eqlBytes(word, w.one)) {
            if (!one) return error.Syntax; // "2 day", "1.0 deciday"
        } else if (eqlBytes(word, w.many)) {
            if (one) return error.Syntax; // "1 days"
        } else if (w.short.len == 0 or !eqlBytes(word, w.short)) continue;
        return durationNumber(num, w.unit.nsPer());
    }
    return error.Syntax;
}
