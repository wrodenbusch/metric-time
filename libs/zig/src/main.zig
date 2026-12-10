//! emt: converts between Unix nanoseconds and Earth Metric Time.
//!
//!     emt now|format|parse|time|batch [-p N] [-form F] [ARG]
//!
//! Forms: stamp, date, restricted, url, short, time, clock, mjd. `batch` answers the
//! tab-separated protocol shared by every language's tool, one request per line.
//!
//! Input and output go through libc (read, write, clock_gettime), so this file does not
//! depend on the standard library's I/O layer.
const std = @import("std");
const emt = @import("emt");

extern "c" fn read(fd: c_int, buf: [*]u8, n: usize) isize;
extern "c" fn write(fd: c_int, buf: [*]const u8, n: usize) isize;
const timespec = extern struct { sec: i64, nsec: i64 };
extern "c" fn clock_gettime(clock: c_int, ts: *timespec) c_int;

const Failure = error{Bad};

fn writeAll(fd: c_int, bytes: []const u8) void {
    var done: usize = 0;
    while (done < bytes.len) {
        const n = write(fd, bytes.ptr + done, bytes.len - done);
        if (n <= 0) return;
        done += @intCast(n);
    }
}

fn integer(comptime T: type, s: []const u8) Failure!T {
    if (s.len == 0 or s[0] == '+') return error.Bad;
    return std.fmt.parseInt(T, s, 10) catch error.Bad;
}

fn formNamed(name: []const u8) Failure!emt.Form {
    const names = [_]struct { n: []const u8, f: emt.Form }{
        .{ .n = "stamp", .f = .stamp }, .{ .n = "date", .f = .date },   .{ .n = "restricted", .f = .restricted },
        .{ .n = "url", .f = .url },     .{ .n = "short", .f = .short }, .{ .n = "time", .f = .time },
        .{ .n = "clock", .f = .clock }, .{ .n = "mjd", .f = .mjd },
    };
    for (names) |entry| if (std.mem.eql(u8, entry.n, name)) return entry.f;
    return error.Bad;
}

/// Decimal text of an integer, written into `buf`.
fn decimal(buf: *[48]u8, value: i128) []const u8 {
    var n: usize = buf.len;
    var v: u128 = @abs(value);
    while (true) {
        n -= 1;
        buf[n] = '0' + @as(u8, @intCast(v % 10));
        v /= 10;
        if (v == 0) break;
    }
    if (value < 0) {
        n -= 1;
        buf[n] = '-';
    }
    return buf[n..];
}

/// Answers one batch request into `out`; any error is reported as "ERR" by the caller.
fn request(line: []const u8, out: *[256]u8) ![]const u8 {
    var parts: [5][]const u8 = undefined;
    var count: usize = 0;
    var it = std.mem.splitScalar(u8, line, '\t');
    while (it.next()) |part| {
        if (count == parts.len) return error.Bad;
        parts[count] = part;
        count += 1;
    }
    const p = parts[0..count];
    const op = p[0];
    var b: emt.Buffer = undefined;
    var num: [48]u8 = undefined;
    var text: []const u8 = undefined;
    if (std.mem.eql(u8, op, "format") and count == 4) {
        const precision = try integer(u8, p[2]);
        const t = try emt.Instant.fromUnixNs(try integer(i128, p[3]));
        text = try t.format(&b, try formNamed(p[1]), precision);
    } else if (std.mem.eql(u8, op, "parse") and count == 2) {
        text = decimal(&num, (try emt.parse(p[1])).unix_ns);
    } else if (std.mem.eql(u8, op, "parseurl") and count == 2) {
        text = decimal(&num, (try emt.parseUrl(p[1])).unix_ns);
    } else if (std.mem.eql(u8, op, "time") and count == 2) {
        text = decimal(&num, try emt.parseTime(p[1]));
    } else if (std.mem.eql(u8, op, "fields") and count == 2) {
        const f = (try emt.Instant.fromUnixNs(try integer(i128, p[1]))).fields();
        var len: usize = 0;
        const values = [_]i128{ f.week_year, f.day, f.ns_of_day, f.weekday, f.week, f.quarter, @intFromBool(f.leap_week), @intFromBool(f.long_year), f.mjd_day };
        for (values, 0..) |value, k| {
            if (k > 0) {
                out[len] = ' ';
                len += 1;
            }
            const d = decimal(&num, value);
            @memcpy(out[len .. len + d.len], d);
            len += d.len;
        }
        return out[0..len];
    } else if (std.mem.eql(u8, op, "duration") and count == 4) {
        const unit: emt.Unit = if (std.mem.eql(u8, p[1], "d")) .d else if (std.mem.eql(u8, p[1], "md")) .md else if (std.mem.eql(u8, p[1], "ud")) .ud else return error.Bad;
        text = try emt.formatDuration(&b, try integer(i64, p[3]), unit, try integer(u8, p[2]));
    } else if (std.mem.eql(u8, op, "parseduration") and count == 2) {
        const ns = try emt.parseDuration(p[1]);
        // the shared protocol answers in int64 nanoseconds
        if (ns < std.math.minInt(i64) or ns > std.math.maxInt(i64)) return error.Bad;
        text = decimal(&num, ns);
    } else if (std.mem.eql(u8, op, "spoken") and count == 2) {
        text = try emt.spoken(&b, try integer(u16, p[1]));
    } else if (std.mem.eql(u8, op, "plusyears") and count == 4) {
        const overflow: emt.Overflow = if (std.mem.eql(u8, p[3], "clamp")) .clamp else if (std.mem.eql(u8, p[3], "error")) .fail else return error.Bad;
        const t = try emt.Instant.fromUnixNs(try integer(i128, p[1]));
        text = decimal(&num, (try t.plusYears(try integer(i64, p[2]), overflow)).unix_ns);
    } else return error.Bad;
    @memcpy(out[0..text.len], text);
    return out[0..text.len];
}

fn batch() void {
    const allocator = std.heap.page_allocator;
    const input = allocator.alloc(u8, 1 << 16) catch return;
    var line = allocator.alloc(u8, 1 << 20) catch return;
    var line_len: usize = 0;
    var output = allocator.alloc(u8, 1 << 16) catch return;
    var out_len: usize = 0;
    var answer: [256]u8 = undefined;
    while (true) {
        const n = read(0, input.ptr, input.len);
        if (n <= 0) break;
        for (input[0..@intCast(n)]) |c| {
            if (c != '\n') {
                if (line_len < line.len) {
                    line[line_len] = c;
                    line_len += 1;
                }
                continue;
            }
            const text = request(line[0..line_len], &answer) catch "ERR";
            line_len = 0;
            if (out_len + text.len + 1 > output.len) {
                writeAll(1, output[0..out_len]);
                out_len = 0;
            }
            @memcpy(output[out_len .. out_len + text.len], text);
            output[out_len + text.len] = '\n';
            out_len += text.len + 1;
        }
    }
    writeAll(1, output[0..out_len]);
}

pub fn main(init: std.process.Init.Minimal) u8 {
    var args_buf: [8][]const u8 = undefined;
    var argc: usize = 0;
    var it = init.args.iterate();
    _ = it.next(); // the program name
    while (it.next()) |arg| {
        if (argc < args_buf.len) {
            args_buf[argc] = arg;
            argc += 1;
        }
    }
    const args = args_buf[0..argc];
    return run(args) catch |err| {
        writeAll(2, if (err == error.Usage) "usage: emt now|format|parse|time|batch [-p N] [-form F] [ARG]\n" else "emt: invalid input\n");
        return if (err == error.Usage) 2 else 1;
    };
}

fn run(args: []const []const u8) !u8 {
    if (args.len == 0) return error.Usage;
    var precision: ?u8 = null;
    var form_name: []const u8 = "stamp";
    var rest: [4][]const u8 = undefined;
    var rest_len: usize = 0;
    var k: usize = 1;
    while (k < args.len) : (k += 1) {
        if ((std.mem.eql(u8, args[k], "-p") or std.mem.eql(u8, args[k], "--p")) and k + 1 < args.len) {
            precision = try integer(u8, args[k + 1]);
            k += 1;
        } else if ((std.mem.eql(u8, args[k], "-form") or std.mem.eql(u8, args[k], "--form")) and k + 1 < args.len) {
            form_name = args[k + 1];
            k += 1;
        } else if (rest_len < rest.len) {
            rest[rest_len] = args[k];
            rest_len += 1;
        }
    }
    const form = try formNamed(form_name);
    const p: u8 = precision orelse switch (form) {
        .time, .clock, .short => 3,
        else => 5,
    };
    var b: emt.Buffer = undefined;
    var num: [48]u8 = undefined;
    const cmd = args[0];
    var text: []const u8 = undefined;
    if (std.mem.eql(u8, cmd, "now") and rest_len == 0) {
        var ts: timespec = undefined;
        if (clock_gettime(0, &ts) != 0) return error.Bad; // CLOCK_REALTIME
        text = try (try emt.Instant.fromUnixSeconds(ts.sec, @intCast(ts.nsec))).format(&b, form, p);
    } else if (std.mem.eql(u8, cmd, "format") and rest_len == 1) {
        text = try (try emt.Instant.fromUnixNs(try integer(i128, rest[0]))).format(&b, form, p);
    } else if (std.mem.eql(u8, cmd, "parse") and rest_len == 1) {
        text = decimal(&num, (try emt.parse(rest[0])).unix_ns);
    } else if (std.mem.eql(u8, cmd, "time") and rest_len == 1) {
        text = decimal(&num, try emt.parseTime(rest[0]));
    } else if (std.mem.eql(u8, cmd, "batch") and rest_len == 0) {
        batch();
        return 0;
    } else return error.Usage;
    writeAll(1, text);
    writeAll(1, "\n");
    return 0;
}
