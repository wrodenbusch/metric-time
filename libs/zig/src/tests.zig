// SPDX-License-Identifier: MIT OR Apache-2.0
//! Test suite: `zig build test`, or `zig test src/tests.zig -lc` from libs/zig.
//! The shared vectors are read from the repository at run time (never copied): the path
//! is the EMT_VECTORS environment variable, or ../../vectors/vectors.json.
const std = @import("std");
const emt = @import("emt.zig");

const Instant = emt.Instant;
const expect = std.testing.expect;
const eql = std.mem.eql;

// File access goes through libc so that the tests do not depend on std's I/O layer.
extern "c" fn fopen(path: [*:0]const u8, mode: [*:0]const u8) ?*anyopaque;
extern "c" fn fread(ptr: [*]u8, size: usize, n: usize, f: *anyopaque) usize;
extern "c" fn fclose(f: *anyopaque) c_int;
extern "c" fn getenv(name: [*:0]const u8) ?[*:0]const u8;

const allocator = std.heap.page_allocator;

var loaded: ?std.json.Value = null;

fn vectors() !std.json.Value {
    if (loaded) |v| return v;
    const path: [*:0]const u8 = getenv("EMT_VECTORS") orelse "../../vectors/vectors.json";
    const file = fopen(path, "rb") orelse {
        std.debug.print("cannot open the vectors file {s}; set EMT_VECTORS\n", .{path});
        return error.VectorsNotFound;
    };
    defer _ = fclose(file);
    const buf = try allocator.alloc(u8, 16 << 20);
    var len: usize = 0;
    while (true) {
        const n = fread(buf.ptr + len, 1, buf.len - len, file);
        if (n == 0) break;
        len += n;
    }
    const parsed = try std.json.parseFromSlice(std.json.Value, allocator, buf[0..len], .{});
    loaded = parsed.value;
    return parsed.value;
}

fn rows(v: std.json.Value, key: []const u8, expected: usize) ![]std.json.Value {
    const list = v.object.get(key).?.array.items;
    if (list.len != expected) {
        std.debug.print("{s}: expected {d} cases, file has {d}\n", .{ key, expected, list.len });
        return error.WrongCaseCount;
    }
    return list;
}

fn str(v: std.json.Value, key: []const u8) []const u8 {
    return v.object.get(key).?.string;
}

fn int(v: std.json.Value, key: []const u8) i64 {
    return v.object.get(key).?.integer;
}

fn big(v: std.json.Value, key: []const u8) !i128 {
    return std.fmt.parseInt(i128, str(v, key), 10);
}

var failures: usize = 0;

fn same(got: []const u8, want: []const u8, what: []const u8) void {
    if (eql(u8, got, want)) return;
    failures += 1;
    if (failures <= 20) std.debug.print("FAIL {s}: got \"{s}\", want \"{s}\"\n", .{ what, got, want });
}

fn check(ok: bool, what: []const u8, detail: []const u8) void {
    if (ok) return;
    failures += 1;
    if (failures <= 20) std.debug.print("FAIL {s} {s}\n", .{ what, detail });
}

fn done() !void {
    const n = failures;
    failures = 0;
    try expect(n == 0);
}

const day128: i128 = emt.ns_per_day;

test "instants: every row, field for field" {
    const v = try vectors();
    var b: emt.Buffer = undefined;
    for (try rows(v, "instants", 6576)) |r| {
        const id = str(r, "unix_ns");
        const ns = try big(r, "unix_ns");
        const t = try Instant.fromUnixNs(ns);
        const f = t.fields();
        check(f.week_year == int(r, "week_year") and f.day == int(r, "day") and
            f.ns_of_day == try std.fmt.parseInt(u64, str(r, "ns_of_day"), 10) and f.weekday == int(r, "weekday") and
            f.week == int(r, "week") and f.quarter == int(r, "quarter") and
            f.leap_week == r.object.get("leap_week").?.bool and f.long_year == r.object.get("long_year").?.bool and
            f.mjd_day == int(r, "mjd_day") and t.unixDay() == int(r, "mjd_day") - 40_587, "fields of", id);
        same(t.date(&b), str(r, "date"), id);
        same(try t.stamp(&b, 0), str(r, "date"), id);
        same(try t.stamp(&b, 3), str(r, "stamp3"), id);
        same(try t.stamp(&b, 5), str(r, "stamp5"), id);
        same(try t.stamp(&b, 9), str(r, "stamp9"), id);
        same(try t.restricted(&b, 3), str(r, "restricted3"), id);
        same(try t.url(&b, 3), str(r, "url3"), id);
        same(try t.short(&b, 3), str(r, "short3"), id);
        same(try t.time(&b, 3), str(r, "time3"), id);
        same(try t.time(&b, 5), str(r, "time5"), id);
        same(try t.clock(&b, 3), str(r, "clock3"), id);
        same(try t.clock(&b, 5), str(r, "clock5"), id);
        same(try t.mjd(&b, 0), str(r, "mjd0"), id);
        same(try t.mjd(&b, 3), str(r, "mjd3"), id);
        same(try t.mjd(&b, 5), str(r, "mjd5"), id);

        // Every parseable form names an interval that contains the instant.
        const forms = [_]struct { key: []const u8, width: i128 }{
            .{ .key = "date", .width = day128 },                .{ .key = "stamp3", .width = day128 / 1_000 },
            .{ .key = "stamp5", .width = day128 / 100_000 },    .{ .key = "stamp9", .width = 86_400 },
            .{ .key = "restricted3", .width = day128 / 1_000 }, .{ .key = "mjd0", .width = day128 },
            .{ .key = "mjd3", .width = day128 / 1_000 },        .{ .key = "mjd5", .width = day128 / 100_000 },
        };
        for (forms) |form| {
            const text = str(r, form.key);
            const back = emt.parse(text) catch {
                check(false, "parse failed for", text);
                continue;
            };
            const diff = t.diffNs(back);
            check(diff >= 0 and diff < form.width, "interval of", text);
        }
        check(emt.parse(str(r, "url3")) == error.Syntax, "the URL form must be rejected by parse:", id);
        check((try emt.parseUrl(str(r, "url3"))).unix_ns == (try emt.parse(str(r, "stamp3"))).unix_ns, "parseUrl", id);
        check((try emt.parseTime(str(r, "time5"))) <= f.ns_of_day, "parseTime", id);

        // POSIX seconds round trip.
        const posix = t.toUnixSeconds();
        check((try Instant.fromUnixSeconds(posix.seconds, posix.nanoseconds)).unix_ns == ns, "POSIX seconds round trip", id);
    }
    try done();
}

test "parse_ok, parse_bad, parse_url_ok, time_ok, time_bad" {
    const v = try vectors();
    for (try rows(v, "parse_ok", 29)) |c| {
        const got = emt.parse(str(c, "input")) catch {
            check(false, "parse_ok rejected", str(c, "input"));
            continue;
        };
        check(got.unix_ns == try big(c, "unix_ns"), "parse_ok", str(c, "input"));
    }
    for (try rows(v, "parse_bad", 41)) |c| {
        if (emt.parse(c.string)) |_| check(false, "parse_bad accepted", c.string) else |_| {}
    }
    for (try rows(v, "parse_url_ok", 3)) |c| {
        check((try emt.parseUrl(str(c, "input"))).unix_ns == try big(c, "unix_ns"), "parse_url_ok", str(c, "input"));
    }
    for (try rows(v, "time_ok", 9)) |c| {
        check((try emt.parseTime(str(c, "input"))) == try big(c, "ns_of_day"), "time_ok", str(c, "input"));
    }
    for (try rows(v, "time_bad", 17)) |c| {
        check(emt.parseTime(c.string) == error.Syntax, "time_bad accepted", c.string);
    }
    try done();
}

test "years and plus_years" {
    const v = try vectors();
    for (try rows(v, "years", 863)) |c| {
        const y = int(c, "week_year");
        const len: u16 = @intCast(int(c, "length"));
        check((try emt.yearStart(y)) == int(c, "start_unix_day") and (try emt.yearLength(y)) == len and
            emt.isLongYear(y) == (len == 371), "year", "start/length");
        const first = try Instant.fromWeekYearDay(y, 0, 0);
        check(first.unixDay() == int(c, "start_unix_day") and first.fields().weekday == 0, "day 0", "");
        const last = (try Instant.fromWeekYearDay(y, len - 1, emt.ns_per_day - 1)).fields();
        check(last.week_year == y and last.day == len - 1 and last.weekday == 6, "last day", "");
        check(Instant.fromWeekYearDay(y, len, 0) == error.Range, "a day past the end was accepted", "");
    }
    for (try rows(v, "plus_years", 9)) |c| {
        const y = int(c, "week_year");
        const d: u16 = @intCast(int(c, "day"));
        const n = int(c, "years");
        const clamped = c.object.get("clamped").?.bool;
        const r = try emt.plusYears(y, d, n, .clamp);
        check(r.week_year == int(c, "result_week_year") and r.day == int(c, "result_day") and r.clamped == clamped, "plus_years", "");
        if (clamped) {
            check(emt.plusYears(y, d, n, .fail) == error.NoSuchDay, "plus_years .fail", "");
        } else {
            check((try emt.plusYears(y, d, n, .fail)).day == int(c, "result_day"), "plus_years .fail", "");
        }
        const to = (try (try Instant.fromWeekYearDay(y, d, 46_137_600_000_000)).plusYears(n, .clamp)).fields();
        check(to.week_year == int(c, "result_week_year") and to.day == int(c, "result_day") and
            to.ns_of_day == 46_137_600_000_000, "Instant.plusYears", "");
    }
    try done();
}

test "durations, duration_ok, duration_bad" {
    const v = try vectors();
    var b: emt.Buffer = undefined;
    for (try rows(v, "durations", 9)) |c| {
        const ns = try big(c, "ns");
        same(try emt.formatDuration(&b, ns, .d, 3), str(c, "d3"), "d3");
        same(try emt.formatDuration(&b, ns, .d, 6), str(c, "d6"), "d6");
        same(try emt.formatDuration(&b, ns, .md, 1), str(c, "md1"), "md1");
        same(try emt.formatDuration(&b, ns, .md, 0), str(c, "md0"), "md0");
        same(try emt.formatDuration(&b, ns, .ud, 0), str(c, "ud0"), "ud0");
    }
    for (try rows(v, "duration_ok", 27)) |c| {
        const got = emt.parseDuration(str(c, "input")) catch {
            check(false, "duration_ok rejected", str(c, "input"));
            continue;
        };
        check(got == try big(c, "ns"), "duration_ok", str(c, "input"));
    }
    for (try rows(v, "duration_bad", 26)) |c| {
        check(emt.parseDuration(c.string) == error.Syntax, "duration_bad accepted", c.string);
    }
    try done();
}

test "duration_roundtrip: the smallest magnitude in the named interval" {
    const v = try vectors();
    var b: emt.Buffer = undefined;
    const forms = [_]struct { key: []const u8, parsed: []const u8, unit: emt.Unit, p: u8 }{
        .{ .key = "d18", .parsed = "parsed_d18", .unit = .d, .p = 18 },
        .{ .key = "d14", .parsed = "parsed_d14", .unit = .d, .p = 14 },
        .{ .key = "md15", .parsed = "parsed_md15", .unit = .md, .p = 15 },
        .{ .key = "ud12", .parsed = "parsed_ud12", .unit = .ud, .p = 12 },
        .{ .key = "d6", .parsed = "parsed_d6", .unit = .d, .p = 6 },
    };
    for (try rows(v, "duration_roundtrip", 200)) |c| {
        const ns = try big(c, "ns");
        for (forms) |f| {
            const text = str(c, f.key);
            const want = try big(c, f.parsed);
            same(try emt.formatDuration(&b, ns, f.unit, f.p), text, f.key);
            check((try emt.parseDuration(text)) == want, "parseDuration", text);
            const again = try emt.formatDuration(&b, want, f.unit, f.p);
            check(eql(u8, again, text) or (text[0] == '-' and eql(u8, again, text[1..])), "format(parse(s)) == s for", text);
            if (!eql(u8, f.key, "d6")) check(want == ns, "does not carry the duration exactly:", text);
        }
    }
    try done();
}

test "roundtrip: the earliest nanosecond in the named interval" {
    const v = try vectors();
    var b: emt.Buffer = undefined;
    for (try rows(v, "roundtrip", 407)) |c| {
        const t = try Instant.fromUnixNs(try big(c, "unix_ns"));
        const sets = [_]struct { p: u8, stamp: []const u8, mjd: []const u8, parsed: []const u8 }{
            .{ .p = 12, .stamp = "stamp12", .mjd = "mjd12", .parsed = "parsed12" },
            .{ .p = 14, .stamp = "stamp14", .mjd = "mjd14", .parsed = "parsed14" },
            .{ .p = 18, .stamp = "stamp18", .mjd = "mjd18", .parsed = "parsed18" },
        };
        for (sets) |s| {
            const want = try big(c, s.parsed);
            same(try t.stamp(&b, s.p), str(c, s.stamp), s.stamp);
            same(try t.mjd(&b, s.p), str(c, s.mjd), s.mjd);
            const from_stamp = try emt.parse(str(c, s.stamp));
            const from_mjd = try emt.parse(str(c, s.mjd));
            check(from_stamp.unix_ns == want and from_mjd.unix_ns == want, "parse", str(c, s.stamp));
            same(try from_stamp.stamp(&b, s.p), str(c, s.stamp), "format(parse(s)) == s");
            same(try from_mjd.mjd(&b, s.p), str(c, s.mjd), "format(parse(s)) == s for MJD");
            if (s.p >= 14) check(want == t.unix_ns, "14 or more digits carry the instant exactly", str(c, s.stamp));
        }
        same(try t.time(&b, 18), str(c, "time18"), "time18");
        check((try emt.parseTime(str(c, "time18"))) == t.nsOfDay(), "parse(time18)", str(c, "time18"));
    }
    try done();
}

test "spoken" {
    const v = try vectors();
    var b: emt.Buffer = undefined;
    for (try rows(v, "spoken", 1000)) |c| {
        const md: u16 = @intCast(int(c, "millidays"));
        same(try emt.spoken(&b, md), str(c, "text"), "spoken");
        const t = try Instant.fromUnixDay(20_000, @as(u64, md) * 86_400_000_000 + 86_399_999_999);
        check(t.millidays() == md, "millidays", "");
        same(t.spoken(&b), str(c, "text"), "Instant.spoken");
    }
    check(emt.spoken(&b, 1000) == error.Range, "spoken(1000) accepted", "");
    try done();
}

/// A small deterministic generator.
const Rng = struct {
    state: u64,
    fn next(self: *Rng) u64 {
        self.state = self.state *% 6364136223846793005 +% 1442695040888963407;
        return self.state >> 11;
    }
    fn below(self: *Rng, n: u128) u128 {
        return ((@as(u128, self.next()) << 53) | self.next()) % n;
    }
};

test "properties: format, parse, round trip at every precision" {
    var rng = Rng{ .state = 20261210 };
    var b: emt.Buffer = undefined;
    var b2: emt.Buffer = undefined;
    const lo = Instant.min.unix_ns;
    const span: u128 = @intCast(Instant.max.unix_ns - lo + 1);
    var k: usize = 0;
    while (k < 200_000) : (k += 1) {
        var ns: i128 = switch (rng.next() % 4) {
            0 => 1_700_000_000_000_000_000 + @as(i128, @intCast(rng.below(200_000_000_000_000_000))),
            1 => -219_000_000_000_000_000_000 + @as(i128, @intCast(rng.below(780_000_000_000_000_000_000))),
            2 => (if (rng.next() % 2 == 0) @as(i128, 0) else -40_587 * day128) + @as(i128, @intCast(rng.below(6 * 86_400_000_000_000))) - 3 * day128,
            else => lo + @as(i128, @intCast(rng.below(span))),
        };
        ns = switch (rng.next() % 5) {
            0 => @divFloor(ns, day128) * day128,
            1 => @divFloor(ns, day128) * day128 + day128 - 1,
            2 => @divFloor(ns, 1_000_000_000) * 1_000_000_000,
            else => ns,
        };
        const t = try Instant.fromUnixNs(@max(lo, @min(Instant.max.unix_ns, ns)));
        const p: u8 = @intCast(rng.next() % 19);
        var pow: i128 = 1;
        var e: u8 = 0;
        while (e < p) : (e += 1) pow *= 10;
        const f = t.fields();

        for ([_]emt.Form{ .stamp, .restricted, .mjd }) |form| {
            const text = try t.render(&b, form, p);
            const back = emt.parse(text) catch {
                check(false, "parse failed for", text);
                continue;
            };
            const diff = t.diffNs(back);
            // parse(format(t, p)) <= t < parse(format(t, p)) + 10^-p day, with equality from 14 digits
            check(diff >= 0 and diff * pow < day128 and (p < 14 or diff == 0), "interval of", text);
            check(eql(u8, try back.render(&b2, form, p), text), "format(parse(s)) == s for", text);
        }
        // The stamp's fraction digits are the reference formula floor(ns_of_day * 10^p / day).
        const stamp = try t.stamp(&b, p);
        if (p > 0) {
            const want_frac = @as(u128, f.ns_of_day) * @as(u128, @intCast(pow)) / @as(u128, @intCast(day128));
            const got_frac = try std.fmt.parseInt(u128, stamp[stamp.len - p ..], 10);
            check(got_frac == want_frac, "fraction digits of", stamp);
        }
        check(emt.isStamp(stamp), "isStamp", stamp);
        check(!emt.isStamp(try t.restricted(&b2, p)) and !emt.isStamp(try t.short(&b2, p)) and !emt.isStamp(try t.mjd(&b2, p)), "isStamp of other forms", stamp);
        check((try emt.parseUrl(try t.url(&b2, p))).unix_ns == (try emt.parse(stamp)).unix_ns, "URL form", stamp);
        if (p >= 3) {
            const back = try emt.parseTime(try t.time(&b2, p));
            check(back <= f.ns_of_day and (p < 14 or back == f.ns_of_day), "time round trip", stamp);
        }
        check((try Instant.fromWeekYearDay(f.week_year, f.day, f.ns_of_day)).unix_ns == t.unix_ns, "fields round trip", stamp);

        // Durations against the reference formula |ns| * scale * 10^q / day (q kept small
        // enough for u128), and parse as its inverse up to truncation.
        const dur: i128 = @as(i128, @intCast(rng.below(1 << 70))) - (1 << 69);
        const q: u8 = @intCast(rng.next() % 12);
        var qpow: u128 = 1;
        e = 0;
        while (e < q) : (e += 1) qpow *= 10;
        const units = [_]struct { u: emt.Unit, scale: u128 }{ .{ .u = .d, .scale = 1 }, .{ .u = .dd, .scale = 10 }, .{ .u = .cd, .scale = 100 }, .{ .u = .md, .scale = 1_000 }, .{ .u = .ud, .scale = 1_000_000 } };
        for (units) |u| {
            const value = @abs(dur) * u.scale * qpow / @as(u128, @intCast(day128));
            const text = try emt.formatDuration(&b, dur, u.u, q);
            const parsed = try emt.parseDuration(text);
            // The reference's rule: the smallest whole nanosecond inside
            // [value, value + 1) * day / (scale * 10^q), else the floor of its start.
            const dayu: u128 = @intCast(day128);
            const scale = u.scale * qpow;
            var want_back = value * dayu / scale;
            if (value * dayu % scale != 0 and (want_back + 1) * scale < value * dayu + dayu) want_back += 1;
            check(@abs(parsed) == want_back and @abs(parsed) <= @abs(dur) and (parsed == 0 or (parsed < 0) == (dur < 0)), "duration round trip", text);
            const again = try emt.formatDuration(&b2, parsed, u.u, q);
            check(eql(u8, again, text) or (text[0] == '-' and eql(u8, again, text[1..])), "format(parse(s)) == s for", text);
            // The digits themselves: strip sign, point and suffix and compare with the formula.
            var digits: u128 = 0;
            for (text) |c| {
                if (c >= '0' and c <= '9') digits = digits * 10 + (c - '0');
            }
            check(digits == value and (text[0] == '-') == (dur < 0 and value != 0), "duration digits", text);
        }
    }
    try done();
}

test "arithmetic, ranges and precision limits" {
    var b: emt.Buffer = undefined;
    const t = try emt.parse("2026@346.534");
    try expect(t.unix_ns == 1_796_906_937_600_000_000);
    try expect(eql(u8, try (try t.addNs(466 * 86_400_000_000)).stamp(&b, 5), "2026@347.00000"));
    try expect(eql(u8, try (try t.addNs(-535 * 86_400_000_000)).stamp(&b, 3), "2026@345.999"));
    try expect(eql(u8, try (try t.addDays(25)).stamp(&b, 3), "2027@000.534"));
    try expect((try t.addDays(1)).diffNs(t) == day128);
    try expect(t.order(try t.addNs(1)) == .lt and t.order(t) == .eq and (try t.addNs(1)).order(t) == .gt);
    try expect(Instant.max.addNs(1) == error.Range and Instant.min.addDays(-1) == error.Range);
    try expect(Instant.max.addNs(std.math.maxInt(i128)) == error.Range);
    try expect(Instant.min.fields().week_year == emt.min_week_year and Instant.min.fields().day == 0);
    try expect(Instant.max.fields().week_year == emt.max_week_year);
    try expect(eql(u8, try Instant.max.stamp(&b, 18), "999999999@363.999999999999988425"));
    try expect((try emt.parse("999999999@363.999999999999999999")).unix_ns == Instant.max.unix_ns);
    try expect((try emt.parse("-999999999@000")).unix_ns == Instant.min.unix_ns);
    try expect(Instant.max.diffNs(Instant.min) == 63_113_903_968_550_399_999_999_999);
    for ([_][]const u8{ "1000000000@000", "-1000000000@000", "mjd9999999999999999999", "mjd400000000000", "mjd-400000000000" }) |bad| {
        try expect(emt.parse(bad) == error.Range);
    }
    try expect(Instant.fromUnixNs(Instant.max.unix_ns + 1) == error.Range);
    try expect((try Instant.fromUnixNs(-1)).nsOfDay() == emt.ns_per_day - 1); // floor, not truncation
    try expect((try Instant.fromUnixNs(-1)).toUnixSeconds().seconds == -1);

    const forms = [_]struct { form: emt.Form, lo: u8 }{
        .{ .form = .stamp, .lo = 0 }, .{ .form = .restricted, .lo = 0 }, .{ .form = .url, .lo = 0 },
        .{ .form = .short, .lo = 0 }, .{ .form = .time, .lo = 3 },       .{ .form = .clock, .lo = 1 },
        .{ .form = .mjd, .lo = 0 },
    };
    for (forms) |f| {
        var p: u8 = 0;
        while (p <= 20) : (p += 1) {
            const ok = if (t.render(&b, f.form, p)) |_| true else |_| false;
            try expect(ok == (p >= f.lo and p <= 18));
        }
    }
    try expect(eql(u8, try t.render(&b, .date, 200), "2026@346"));
    try expect(emt.formatDuration(&b, 1, .d, 19) == error.Precision);
    try expect(eql(u8, try emt.formatDuration(&b, std.math.minInt(i128), .ud, 18), "-1969226660422097589487121570785.695668148148148148ud"));
    try expect(emt.parseDuration("99999999999999999999999999999999999999999d") == error.Range);
    try expect((try emt.parseDuration("1969226660422097589487121570785ud")) == 170141183460469231731687303715824000000);
    try expect(emt.parseDuration("1969226660422097589487121570786ud") == error.Range);

    // 1 January 2027 is in week-year 2026.
    const ny = try Instant.fromUnixSeconds(1_798_761_600, 0);
    try expect(eql(u8, ny.date(&b), "2026@368"));
    try expect(ny.fields().leap_week and ny.fields().quarter == 4 and ny.fields().week == 52);
    try expect(eql(u8, (try ny.plusYears(1, .clamp)).date(&b), "2027@363"));
    try expect(ny.plusYears(1, .fail) == error.NoSuchDay);
    try expect(ny.plusYears(std.math.maxInt(i64), .clamp) == error.Range);
    var long: usize = 0;
    var y: i64 = 2000;
    while (y < 2400) : (y += 1) {
        if (emt.isLongYear(y)) long += 1;
    }
    try expect(long == 71);
}

// SPEC section 4: a stamp must not be classified as an e-mail address, URL, host or mention.
test "interoperability guards" {
    var b: emt.Buffer = undefined;
    for ([_][]const u8{ "2026@346.534", "2026@046.534", "2026@100.5" }) |s| try expect(emt.isStamp(s));
    for ([_][]const u8{ "user@example.com", "2026@example.com", "a@b", "@346.534", "2026emt346.534", "2025@364", "", "2026@346.534 " }) |s| {
        try expect(!emt.isStamp(s));
    }
    const t = try emt.parse("2026@046.534");
    try expect(eql(u8, try t.url(&b, 3), "2026%40046.534"));
    try expect(std.mem.indexOfScalar(u8, try t.url(&b, 18), '@') == null);
    try expect(std.mem.indexOfScalar(u8, try t.restricted(&b, 18), '@') == null);
    try expect((try emt.parseUrl("2026%40046.534")).unix_ns == t.unix_ns);
    // std.Uri reads a stamp placed after "//" as a user and a host.
    const uri = try std.Uri.parse("http://2026@046.534/");
    try expect(uri.user != null and uri.host != null);
}

fn optInt(v: std.json.Value, key: []const u8) ?i64 {
    const x = v.object.get(key).?;
    return if (x == .null) null else x.integer;
}

test "words: labels and every written style (SPEC 3a)" {
    const v = try vectors();
    var b: emt.Buffer = undefined;
    const styles = [_]struct { key: []const u8, style: emt.WordsStyle }{
        .{ .key = "day", .style = .day },   .{ .key = "quarter", .style = .quarter }, .{ .key = "season", .style = .season },
        .{ .key = "year", .style = .year }, .{ .key = "week", .style = .week },       .{ .key = "display", .style = .display },
    };
    try expect(eql(u8, v.object.get("spec_version").?.string, emt.spec_version));
    for (try rows(v, "words", 377)) |r| {
        const y = int(r, "week_year");
        const what = str(r, "day");
        const yd = try emt.parseWords(what);
        const d = yd.day;
        check(yd.week_year == y, "week_year of", what);
        const l = try emt.labels(y, d);
        const qn: ?i64 = if (l.quarter_number) |q| q else null;
        const wq: ?i64 = if (l.week_of_quarter) |w| w else null;
        check(l.iso_week == int(r, "iso_week") and l.iso_weekday == int(r, "iso_weekday") and
            qn == optInt(r, "quarter_number") and wq == optInt(r, "week_of_quarter") and
            eql(u8, l.weekday_name, str(r, "weekday_name")) and l.leap_week == r.object.get("leap_week").?.bool, "labels of", what);
        const t = try Instant.fromWeekYearDay(y, d, 12_345);
        const il = t.labels();
        check(il.iso_week == l.iso_week and il.quarter_number == l.quarter_number, "Instant.labels", what);
        // The 0-based fields and the 1-based labels agree.
        const f = t.fields();
        check(il.iso_week == f.week + 1 and il.iso_weekday == f.weekday + 1 and
            (f.leap_week or il.quarter_number.? == f.quarter + 1), "labels vs fields", what);
        for (styles) |st| {
            const want = str(r, st.key);
            same(try emt.words(&b, y, d, st.style), want, st.key);
            same(t.words(&b, st.style), want, st.key);
            if (st.style == .display) continue;
            const back = emt.parseWords(want) catch {
                check(false, "parseWords rejected", want);
                continue;
            };
            check(back.week_year == y and back.day == d, "parseWords", want);
        }
        // "Autumn" is read as well as "Fall".
        const season = str(r, "season");
        if (std.mem.indexOf(u8, season, " Fall ")) |at| {
            var tmp: [80]u8 = undefined;
            const autumn = try std.fmt.bufPrint(&tmp, "{s} Autumn {s}", .{ season[0..at], season[at + 6 ..] });
            const back = try emt.parseWords(autumn);
            check(back.week_year == y and back.day == d, "Autumn", autumn);
        }
    }
    try done();
}

test "words_bad: strict reading rejects every case" {
    const v = try vectors();
    for (try rows(v, "words_bad", 17)) |c| {
        if (emt.parseWords(c.string)) |_| check(false, "words_bad accepted", c.string) else |_| {}
    }
    for ([_][]const u8{ "", "the", "the 11th Thursday of Q4", "the 11th Thursday of Q4 2026x", "leap Thursday", "Thursday of week 50 2026", "Thursday of week 050, 2026", "2026 day 0461", " 2026 day 046", "2026  day 046", "the 1th Monday of Q1 2026", "the 14th Monday of Q1 2026", "the 012th Monday of Q1 2026", "the 100th Monday of 2026", "the 11th Thursday of Fall  2026", "leap Thursday 1000000000", "the 1st Monday of Q1 -1000000000" }) |bad| {
        check(if (emt.parseWords(bad)) |_| false else |_| true, "accepted", bad);
    }
    try expect((try emt.parseWords("the 12th Monday of Q1 2026")).day == 77);
    try expect(emt.parseWords("leap Thursday 2025") == error.Range);
    try expect(emt.parseWords("the 11st Thursday of Q4 2026") == error.Syntax);
    try expect((try emt.parseWords("-0001 day 000")).week_year == -1);
    try done();
}

test "recur_quarter, recur_year, next_quarterly" {
    const v = try vectors();
    for (try rows(v, "recur_quarter", 60)) |c| {
        const got = try emt.nthWeekdayOfQuarter(int(c, "week_year"), @intCast(int(c, "quarter_number")), @intCast(int(c, "n")), @intCast(int(c, "iso_weekday")));
        check(got == int(c, "day"), "recur_quarter", "");
    }
    for (try rows(v, "recur_year", 25)) |c| {
        const got = try emt.nthWeekdayOfYear(int(c, "week_year"), @intCast(int(c, "n")), @intCast(int(c, "iso_weekday")));
        check(got == int(c, "day"), "recur_year", "");
    }
    for (try rows(v, "next_quarterly", 60)) |c| {
        const after = try Instant.fromUnixNs(try big(c, "after_unix_ns"));
        const got = try emt.nextQuarterly(after, @intCast(int(c, "n")), @intCast(int(c, "iso_weekday")));
        check(got.unix_ns == try big(c, "next_unix_ns"), "next_quarterly", str(c, "after_unix_ns"));
    }
    // Argument checks.
    try expect(emt.nthWeekdayOfQuarter(2026, 0, 1, 1) == error.Range and emt.nthWeekdayOfQuarter(2026, 5, 1, 1) == error.Range);
    try expect(emt.nthWeekdayOfQuarter(2026, 1, 0, 1) == error.Range and emt.nthWeekdayOfQuarter(2026, 1, 14, 1) == error.Range and emt.nthWeekdayOfQuarter(2026, 1, -14, 1) == error.Range);
    try expect(emt.nthWeekdayOfQuarter(2026, 1, 1, 0) == error.Range and emt.nthWeekdayOfQuarter(2026, 1, 1, 8) == error.Range);
    try expect((try emt.nthWeekdayOfQuarter(2026, 4, -1, 5)) == 361); // the last Friday of Q4 is its 13th
    try expect((try emt.nthWeekdayOfYear(2026, 53, 4)) == 367 and emt.nthWeekdayOfYear(2025, 53, 4) == error.Range);
    try expect((try emt.nthWeekdayOfYear(2026, -53, 1)) == 0 and emt.nthWeekdayOfYear(2025, -53, 1) == error.Range);
    // Every third Monday of the quarter falls on days 014, 105, 196, 287 (SPEC 3a).
    var y: i64 = 1990;
    while (y < 2030) : (y += 1) {
        for ([_]u16{ 14, 105, 196, 287 }, 1..) |want, q| try expect((try emt.nthWeekdayOfQuarter(y, @intCast(q), 3, 1)) == want);
    }
    // The answer is strictly after, even exactly at a match, and stays in range at the top.
    const at = try Instant.fromWeekYearDay(2026, 14, 0);
    var b: emt.Buffer = undefined;
    try expect(eql(u8, (try emt.nextQuarterly(at, 3, 1)).date(&b), "2026@105"));
    try expect(eql(u8, (try emt.nextQuarterly(try at.addNs(-1), 3, 1)).date(&b), "2026@014"));
    try expect(eql(u8, (try emt.nextQuarterly(try Instant.fromWeekYearDay(2026, 300, 0), 3, 1)).date(&b), "2027@014"));
    try expect(emt.nextQuarterly(Instant.max, 3, 1) == error.Range);
    try expect(emt.nextQuarterly(at, 0, 1) == error.Range);
}

// Regression tests for the pre-release review (research/reviews/zig.md).

test "review S1: {f} prints the stamp with the default precision" {
    const t = try emt.parse("2026@346.534");
    var out: [64]u8 = undefined;
    var w = std.Io.Writer.fixed(&out);
    try w.print("{f}", .{t});
    try expect(eql(u8, w.buffered(), "2026@346.53400"));
    var b: emt.Buffer = undefined;
    try expect(eql(u8, try t.render(&b, .stamp, emt.default_precision), "2026@346.53400"));
    try expect(eql(u8, try t.render(&b, .time, emt.default_time_precision), "534emt"));
}

test "review S2: an Instant built directly out of range is clamped, never traps" {
    var b: emt.Buffer = undefined;
    const huge = Instant{ .unix_ns = std.math.maxInt(i128) };
    const tiny = Instant{ .unix_ns = std.math.minInt(i128) };
    try expect(huge.fields().week_year == emt.max_week_year and huge.unixDay() == Instant.max.unixDay());
    try expect(tiny.fields().week_year == emt.min_week_year and tiny.nsOfDay() == 0);
    try expect(eql(u8, try huge.stamp(&b, 18), "999999999@363.999999999999988425"));
    try expect(huge.diffNs(tiny) == Instant.max.diffNs(Instant.min));
    try expect(huge.toUnixSeconds().seconds == Instant.max.toUnixSeconds().seconds);
    _ = huge.labels();
    _ = tiny.words(&b, .quarter);
    try expect(huge.addNs(1) == error.Range and tiny.addNs(-1) == error.Range);
}

test "review S3: order and toUnixSeconds return named types" {
    const t = try emt.parse("2026@346.534");
    const o: emt.Order = t.order(t);
    const s: emt.UnixSeconds = t.toUnixSeconds();
    try expect(o == .eq and s.seconds == 1_796_906_937 and s.nanoseconds == 600_000_000);
    // The tags match std.math.Order, so converting is a tag lookup.
    try expect(std.meta.stringToEnum(std.math.Order, @tagName(t.order(try t.addNs(1)))).? == .lt);
}

// ---------- draft 7: units of duration, durations in words, moons ----------

test "units: the five constants" {
    const v = try vectors();
    const want = [_]struct { name: []const u8, sym: []const u8, ns: i64, unit: emt.Unit }{
        .{ .name = "DAY", .sym = "d", .ns = emt.units.day, .unit = .d },
        .{ .name = "DECIDAY", .sym = "dd", .ns = emt.units.deciday, .unit = .dd },
        .{ .name = "CENTIDAY", .sym = "cd", .ns = emt.units.centiday, .unit = .cd },
        .{ .name = "MILLIDAY", .sym = "md", .ns = emt.units.milliday, .unit = .md },
        .{ .name = "MICRODAY", .sym = "ud", .ns = emt.units.microday, .unit = .ud },
    };
    for (try rows(v, "units", 5), want) |r, w| {
        check(eql(u8, str(r, "name"), w.name) and eql(u8, str(r, "symbol"), w.sym) and
            (try big(r, "ns")) == w.ns and w.unit.ns() == w.ns and eql(u8, @tagName(w.unit), w.sym), "unit", w.name);
    }
    try expect(emt.units.day == emt.ns_per_day);
    try done();
}

test "duration_units: formatting and reading dd and cd" {
    const v = try vectors();
    var b: emt.Buffer = undefined;
    const forms = [_]struct { key: []const u8, parsed: []const u8, unit: emt.Unit, p: u8 }{
        .{ .key = "dd0", .parsed = "parsed_dd0", .unit = .dd, .p = 0 },    .{ .key = "dd3", .parsed = "parsed_dd3", .unit = .dd, .p = 3 },
        .{ .key = "dd13", .parsed = "parsed_dd13", .unit = .dd, .p = 13 }, .{ .key = "cd0", .parsed = "parsed_cd0", .unit = .cd, .p = 0 },
        .{ .key = "cd2", .parsed = "parsed_cd2", .unit = .cd, .p = 2 },    .{ .key = "cd12", .parsed = "parsed_cd12", .unit = .cd, .p = 12 },
    };
    for (try rows(v, "duration_units", 52)) |c| {
        const ns = try big(c, "ns");
        for (forms) |f| {
            const text = str(c, f.key);
            same(try emt.formatDuration(&b, ns, f.unit, f.p), text, f.key);
            const want = try big(c, f.parsed);
            check((try emt.parseDuration(text)) == want, "parseDuration", text);
            const again = try emt.formatDuration(&b, want, f.unit, f.p);
            check(eql(u8, again, text) or (text[0] == '-' and eql(u8, again, text[1..])), "format(parse(s)) == s for", text);
        }
    }
    try done();
}

test "duration_words, duration_words_ok, duration_words_bad" {
    const v = try vectors();
    var b: emt.Buffer = undefined;
    var b2: emt.Buffer = undefined;
    const forms = [_]struct { key: []const u8, unit: ?emt.Unit, style: emt.DurationStyle, p: u8 }{
        .{ .key = "auto_short", .unit = null, .style = .short, .p = 0 }, .{ .key = "auto_formal", .unit = null, .style = .formal, .p = 0 },
        .{ .key = "short_cd0", .unit = .cd, .style = .short, .p = 0 },   .{ .key = "formal_cd0", .unit = .cd, .style = .formal, .p = 0 },
        .{ .key = "short_cd2", .unit = .cd, .style = .short, .p = 2 },   .{ .key = "formal_cd2", .unit = .cd, .style = .formal, .p = 2 },
        .{ .key = "short_dd1", .unit = .dd, .style = .short, .p = 1 },   .{ .key = "formal_dd1", .unit = .dd, .style = .formal, .p = 1 },
        .{ .key = "short_d3", .unit = .d, .style = .short, .p = 3 },     .{ .key = "formal_d3", .unit = .d, .style = .formal, .p = 3 },
        .{ .key = "short_md0", .unit = .md, .style = .short, .p = 0 },   .{ .key = "formal_md0", .unit = .md, .style = .formal, .p = 0 },
        .{ .key = "short_ud0", .unit = .ud, .style = .short, .p = 0 },   .{ .key = "formal_ud0", .unit = .ud, .style = .formal, .p = 0 },
    };
    for (try rows(v, "duration_words", 50)) |c| {
        const ns = try big(c, "ns");
        for (forms) |f| {
            const text = str(c, f.key);
            same(try emt.durationWords(&b, ns, f.unit, f.style, f.p), text, f.key);
            // Reading it back gives what parseDuration gives for the same digits and unit.
            const u = f.unit orelse emt.autoUnit(ns);
            const want = try emt.parseDuration(try emt.formatDuration(&b2, ns, u, f.p));
            const got = emt.parseDurationWords(text) catch {
                check(false, "parseDurationWords rejected", text);
                continue;
            };
            check(got == want, "parseDurationWords", text);
        }
    }
    for (try rows(v, "duration_words_ok", 19)) |c| {
        const got = emt.parseDurationWords(str(c, "input")) catch {
            check(false, "duration_words_ok rejected", str(c, "input"));
            continue;
        };
        check(got == try big(c, "ns"), "duration_words_ok", str(c, "input"));
    }
    for (try rows(v, "duration_words_bad", 24)) |c| {
        if (emt.parseDurationWords(c.string)) |_| check(false, "duration_words_bad accepted", c.string) else |_| {}
    }
    // SPEC 3b examples: 30 minutes is "2 centi", 3 hours "1 deci", 36 hours "1 day".
    const minute: i128 = 60_000_000_000;
    try expect(eql(u8, try emt.durationWords(&b, 30 * minute, null, .short, 0), "2 centi"));
    try expect(eql(u8, try emt.durationWords(&b, 180 * minute, null, .short, 0), "1 deci"));
    try expect(eql(u8, try emt.durationWords(&b, 180 * minute, null, .formal, 0), "1 deciday"));
    try expect(eql(u8, try emt.durationWords(&b, 36 * 60 * minute, null, .short, 0), "1 day"));
    try expect(eql(u8, try emt.durationWords(&b, emt.units.day, .d, .formal, 1), "1.0 days"));
    try expect(eql(u8, try emt.durationWords(&b, -emt.units.centiday, null, .formal, 0), "-1 centiday"));
    try expect(emt.durationWords(&b, 1, null, .short, 19) == error.Precision);
    // The longest possible text fits a Buffer.
    _ = try emt.durationWords(&b, std.math.minInt(i128), .ud, .formal, 18);
    try expect((try emt.parseDuration("2cd")) == 2 * emt.units.centiday and (try emt.parseDuration("1dd")) == emt.units.deciday);
    try done();
}

test "moons, moons_bad" {
    const v = try vectors();
    var b: emt.Buffer = undefined;
    for (try rows(v, "moons", 377)) |r| {
        const y = int(r, "week_year");
        const d: u16 = @intCast(int(r, "day"));
        const l = try emt.labels(y, d);
        const mo: ?i64 = if (l.moon) |m| m else null;
        const dm: ?i64 = if (l.day_of_moon) |x| x else null;
        const text = str(r, "words");
        check(mo == optInt(r, "moon") and dm == optInt(r, "day_of_moon"), "moon labels of", text);
        same(try emt.words(&b, y, d, .moon), text, "moon words");
        const back = emt.parseWords(text) catch {
            check(false, "parseWords rejected", text);
            continue;
        };
        check(back.week_year == y and back.day == d, "parseWords", text);
    }
    for (try rows(v, "moons_bad", 14)) |c| {
        if (emt.parseWords(c.string)) |_| check(false, "moons_bad accepted", c.string) else |_| {}
    }
    // SPEC 3a: 2026@094 is "moon 4, day 11, 2026"; the 13th of every moon is a Saturday.
    const t = try emt.parse("2026@094");
    try expect(eql(u8, t.words(&b, .moon), "moon 4, day 11, 2026"));
    var m: u16 = 0;
    while (m < 13) : (m += 1) try expect((try emt.labels(2026, m * 28 + 12)).iso_weekday == 6);
    try expect((try emt.parseWords("moon 13, day 28, 2025")).day == 363);
    try done();
}
