-- Test suite for emt.lua. Run from libs/lua:   lua test/run.lua [path/to/vectors.json]
-- The shared vectors are read from the repository at run time, never copied.
package.path = "./?.lua;./test/?.lua;" .. package.path
local emt = require("emt")
local json = require("json_min")

local path = arg[1] or "../../vectors/vectors.json"
local file = assert(io.open(path, "rb"), "cannot open " .. path)
local V = json.decode(file:read("*a"))
file:close()

local checks, failures = 0, 0
local function check(ok, what)
  checks = checks + 1
  if not ok then
    failures = failures + 1
    if failures <= 25 then io.stderr:write("FAIL: " .. tostring(what) .. "\n") end
  end
end
local function eq(got, want, what)
  check(got == want, tostring(what) .. ": got " .. tostring(got) .. ", want " .. tostring(want))
end
local function rows(key, n)
  local list = V[key]
  eq(#list, n, "number of " .. key .. " cases")
  return list
end
local function raises(f, ...) return not pcall(f, ...) end
local NS = emt.NS_PER_DAY
local I = function(x) return string.format("%.0f", x) end

-- Compares two non-negative decimal strings numerically.
local function text_less(a, b) return #a < #b or (#a == #b and a < b) end

-- ---------- instants ----------
local posix = 0
for _, r in ipairs(rows("instants", 6576)) do
  local id = r.unix_ns
  local t = emt.from_unix_ns(id)
  eq(t:unix_ns(), id, "unix_ns round trip")
  eq(t:week_year(), r.week_year, id .. " week_year")
  eq(t:day(), r.day, id .. " day")
  eq(I(t:ns_of_day()), r.ns_of_day, id .. " ns_of_day")
  eq(t:weekday(), r.weekday, id .. " weekday")
  eq(I(t:weekday()), I(r.weekday), id .. " weekday as text (no negative zero)")
  eq(t:week(), r.week, id .. " week")
  eq(t:quarter(), r.quarter, id .. " quarter")
  eq(t:leap_week(), r.leap_week, id .. " leap_week")
  eq(t:long_year(), r.long_year, id .. " long_year")
  eq(t:mjd_day(), r.mjd_day, id .. " mjd_day")
  local f = t:fields()
  check(f.week_year == r.week_year and f.day == r.day and I(f.ns_of_day) == r.ns_of_day and f.weekday == r.weekday
    and f.week == r.week and f.quarter == r.quarter and f.leap_week == r.leap_week and f.long_year == r.long_year
    and f.mjd_day == r.mjd_day, id .. " fields()")
  eq(t:date(), r.date, id)
  eq(t:stamp(0), r.date, id)
  eq(t:stamp(3), r.stamp3, id)
  eq(t:stamp(), r.stamp5, id)
  eq(tostring(t), r.stamp5, id)
  eq(t:stamp(9), r.stamp9, id)
  eq(t:restricted(3), r.restricted3, id)
  eq(t:url(3), r.url3, id)
  eq(t:short(), r.short3, id)
  eq(t:time(), r.time3, id)
  eq(t:time(5), r.time5, id)
  eq(t:clock(), r.clock3, id)
  eq(t:clock(5), r.clock5, id)
  eq(t:mjd(0), r.mjd0, id)
  eq(t:mjd(3), r.mjd3, id)
  eq(t:mjd(), r.mjd5, id)

  -- Every parseable form names an interval that contains the instant.
  for key, width in pairs({ date = NS, stamp3 = NS / 1e3, stamp5 = NS / 1e5, stamp9 = NS / 1e9,
    restricted3 = NS / 1e3, mjd0 = NS, mjd3 = NS / 1e3, mjd5 = NS / 1e5 }) do
    local p = emt.parse(r[key])
    local diff = p and tonumber(t:diff_ns(p)) -- small, so exact as a number
    check(p and diff >= 0 and diff < width and p <= t, r[key] .. " names an interval containing " .. id)
  end
  check(emt.parse(r.url3) == nil, "the URL form is rejected by emt.parse")
  check(emt.parse_url(r.url3) == emt.parse(r.stamp3), "parse_url " .. r.url3)
  check(emt.parse_time(r.time5) <= t:ns_of_day(), "parse_time " .. r.time5)

  -- POSIX seconds, and the platform's own calendar where it can format the year:
  -- %G is the ISO week-year, %V the ISO week, %u the ISO weekday.
  local sec, nsec = t:to_time()
  check(emt.from_time(sec, nsec) == t, id .. " to_time/from_time")
  if r.week_year >= 1970 and r.week_year <= 9000 then
    local ok, iso = pcall(os.date, "!%G %V %u", sec)
    if ok and iso and iso:match("^%d+ %d+ %d$") then
      local g, v, u = iso:match("^(%d+) (%d+) (%d)$")
      check(tonumber(g) == r.week_year and tonumber(v) == r.week + 1 and tonumber(u) == r.weekday + 1,
        id .. " os.date gives " .. iso)
      posix = posix + 1
    end
  end
end
io.write(string.format("instants: 6576 rows checked field-for-field, 0 skipped; %d also agree with os.date %%G %%V %%u (years 1970-9000)\n", posix))

-- ---------- parsing ----------
for _, c in ipairs(rows("parse_ok", 29)) do
  local t = emt.parse(c.input)
  eq(t and t:unix_ns(), c.unix_ns, "parse " .. c.input)
end
for _, s in ipairs(rows("parse_bad", 41)) do
  local t, err = emt.parse(s)
  check(t == nil and type(err) == "string", string.format("parse_bad %q", s))
end
for _, c in ipairs(rows("parse_url_ok", 3)) do
  local t = emt.parse_url(c.input)
  eq(t and t:unix_ns(), c.unix_ns, "parse_url " .. c.input)
end
for _, c in ipairs(rows("time_ok", 9)) do
  local ns = emt.parse_time(c.input)
  eq(ns and I(ns), c.ns_of_day, "parse_time " .. c.input)
end
for _, s in ipairs(rows("time_bad", 17)) do
  check(emt.parse_time(s) == nil, string.format("time_bad %q", s))
end

-- ---------- years ----------
for _, c in ipairs(rows("years", 863)) do
  local y, len = c.week_year, c.length
  eq(emt.year_start(y), c.start_unix_day, "year_start " .. y)
  eq(emt.year_length(y), len, "year_length " .. y)
  eq(emt.is_long_year(y), len == 371, "is_long_year " .. y)
  local first = emt.from_fields(y, 0)
  check(first:unix_day() == c.start_unix_day and first:weekday() == 0, "day 0 of " .. y)
  local last = emt.from_fields(y, len - 1, NS - 1)
  check(last:week_year() == y and last:day() == len - 1 and last:weekday() == 6, "last day of " .. y)
  check(emt.from_fields(y, len) == nil, "day " .. len .. " of " .. y .. " rejected")
end
for _, c in ipairs(rows("plus_years", 9)) do
  local y, d, clamped = emt.plus_years(c.week_year, c.day, c.years)
  check(y == c.result_week_year and d == c.result_day and clamped == c.clamped, "plus_years")
  local strict = emt.plus_years(c.week_year, c.day, c.years, "error")
  eq(strict == nil, c.clamped, "plus_years overflow=error")
  local to = emt.from_fields(c.week_year, c.day, 46137600000000):plus_years(c.years)
  check(to:week_year() == c.result_week_year and to:day() == c.result_day and to:ns_of_day() == 46137600000000,
    "instant:plus_years")
end

-- ---------- durations ----------
for _, c in ipairs(rows("durations", 9)) do
  eq(emt.format_duration(c.ns), c.d3, "d3 of " .. c.ns)
  eq(emt.format_duration(c.ns, "d", 6), c.d6, "d6")
  eq(emt.format_duration(c.ns, "md", 1), c.md1, "md1")
  eq(emt.format_duration(c.ns, "md", 0), c.md0, "md0")
  eq(emt.format_duration(c.ns, "ud", 0), c.ud0, "ud0")
  eq(emt.format_duration(tonumber(c.ns), "md", 1), c.md1, "md1 from a number")
end
for _, c in ipairs(rows("duration_ok", 17)) do
  local text, number = emt.parse_duration(c.input)
  eq(text, c.ns, "parse_duration " .. c.input)
  local small = not text_less("9007199254740992", (c.ns:gsub("^-", "")))
  check((number ~= nil) == small and (number == nil or I(number) == c.ns), "parse_duration number for " .. c.input)
end
for _, s in ipairs(rows("duration_bad", 20)) do
  check(emt.parse_duration(s) == nil, string.format("duration_bad %q", s))
end

-- ---------- duration_roundtrip ----------
for _, c in ipairs(rows("duration_roundtrip", 200)) do
  for _, f in ipairs({ { "d18", "d", 18 }, { "d14", "d", 14 }, { "md15", "md", 15 }, { "ud12", "ud", 12 }, { "d6", "d", 6 } }) do
    local text, want = c[f[1]], c["parsed_" .. f[1]]
    eq(emt.format_duration(c.ns, f[2], f[3]), text, "format " .. f[1] .. " of " .. c.ns)
    eq((emt.parse_duration(text)), want, "parse_duration " .. text)
    local again = emt.format_duration(want, f[2], f[3])
    check(again == text or "-" .. again == text, "format(parse(s)) == s for " .. text)
    if f[1] ~= "d6" then eq(want, c.ns, text .. " carries the duration exactly") end
  end
end

-- ---------- roundtrip ----------
for _, c in ipairs(rows("roundtrip", 407)) do
  local t = emt.from_unix_ns(c.unix_ns)
  for _, p in ipairs({ 12, 14, 18 }) do
    local stamp, mjd, want = c["stamp" .. p], c["mjd" .. p], c["parsed" .. p]
    eq(t:stamp(p), stamp, "stamp" .. p)
    eq(t:mjd(p), mjd, "mjd" .. p)
    eq(emt.parse(stamp):unix_ns(), want, "parse " .. stamp)
    eq(emt.parse(mjd):unix_ns(), want, "parse " .. mjd)
    eq(emt.parse(stamp):stamp(p), stamp, "format(parse(s)) == s")
    eq(emt.parse(mjd):mjd(p), mjd, "format(parse(s)) == s for MJD")
    if p >= 14 then eq(want, c.unix_ns, p .. " digits carry the instant exactly") end
  end
  eq(t:time(18), c.time18, "time18")
  eq(emt.parse_time(c.time18), t:ns_of_day(), "parse_time " .. c.time18)
end

-- ---------- spoken ----------
for _, c in ipairs(rows("spoken", 1000)) do
  eq(emt.spoken(c.millidays), c.text, "spoken " .. c.millidays)
  local t = emt.from_unix_day(20000, c.millidays * 86400000000 + 86399999999)
  check(t:millidays() == c.millidays and t:spoken() == c.text, "instant:spoken " .. c.millidays)
end
check(raises(emt.spoken, 1000) and raises(emt.spoken, -1) and raises(emt.spoken, 1.5), "spoken out of range")

-- ---------- behaviour the vectors do not cover ----------
do
  local t = emt.parse("2026@346.534")
  eq(t:unix_ns(), "1796906937600000000", "unix_ns")
  eq(tostring(t:add_ns(466 * 86400000000)), "2026@347.00000", "add_ns")
  eq(t:add_ns(-535 * 86400000000):stamp(3), "2026@345.999", "add_ns negative")
  eq(t:add_ns("-9223372036854775809"):stamp(0), "1734@239", "add_ns with a string beyond int64")
  eq(t:add_days(25):stamp(3), "2027@000.534", "add_days")
  eq(t:add_days(1):diff_ns(t), "86400000000000", "diff_ns")
  eq(t:diff_ns(t:add_days(1)), "-86400000000000", "diff_ns negative")
  eq(t:add_ns(-1):diff_ns(t), "-1", "diff_ns of one nanosecond")
  eq(t:add_days(-400):diff_days(t), -400, "diff_days")
  eq(t:start_of_day():stamp(9), "2026@346.000000000", "start_of_day")
  check(t < t:add_ns(1) and t:add_ns(1) > t and t <= t and t >= t and t == emt.parse("mjd61384.534")
    and t ~= t:add_ns(1), "comparison operators")
  local max, min = emt.parse("999999999@363.999999999999999999"), emt.parse("-999999999@000")
  eq(max:stamp(18), "999999999@363.999999999999988425", "the last instant")
  eq(max:diff_ns(min), "63113903968550399999999999", "the whole range in nanoseconds")
  check(max:add_ns(1) == nil and min:add_days(-1) == nil, "arithmetic never leaves the range")
  check(min:week_year() == emt.MIN_WEEK_YEAR and min:day() == 0 and max:week_year() == emt.MAX_WEEK_YEAR, "range ends")
  for _, bad in ipairs({ "1000000000@000", "-1000000000@000", "mjd9999999999999999999", "mjd400000000000", "mjd-400000000000" }) do
    local got, err = emt.parse(bad)
    check(got == nil and err:find("range"), bad .. " is a range error")
  end
  eq(emt.from_unix_ns(-1):ns_of_day(), NS - 1, "floor, not truncation, before 1970")
  eq(emt.from_unix_ns(-1):unix_ns(), "-1", "-1 ns")
  eq(emt.from_unix_ns(9007199254740992):unix_ns(), "9007199254740992", "2^53 as a number")
  check(raises(emt.from_unix_ns, 1e17) and raises(emt.from_unix_ns, "1.5") and raises(emt.from_unix_ns, "+5")
    and raises(emt.from_unix_ns, "-0") and raises(emt.from_unix_ns, "05"), "from_unix_ns rejects inexact or non-canonical input")
  check(raises(t.stamp, t, 19) and raises(t.time, t, 2) and raises(t.clock, t, 0) and raises(t.stamp, t, 1.5), "precision limits")
  -- 1 January 2027 is in week-year 2026.
  local ny = emt.from_time(1798761600)
  check(ny:date() == "2026@368" and ny:week_year() == 2026 and ny:leap_week() and ny:quarter() == 4 and ny:week() == 52,
    "1 January 2027 is 2026@368")
  eq(ny:plus_years(1):date(), "2027@363", "plus_years clamps")
  check(ny:plus_years(1, "error") == nil, "plus_years overflow=error")
  local long = 0
  for y = 2000, 2399 do if emt.is_long_year(y) then long = long + 1 end end
  eq(long, 71, "long years in 400")
  check(emt.now() > t:add_days(-400), "now() is plausible")
  check(emt.is_instant(t) and not emt.is_instant("2026@346") and not emt.is_instant({}), "is_instant")
  eq(emt.format_duration("-9223372036854775808", "ud", 3), "-106751991167.300ud", "format_duration of -2^63")
  eq(emt.format_duration("123456789123456789123456789", "d", 2), "1428898022262.23d", "format_duration beyond 2^64")
end

-- SPEC section 4: a stamp must not be classified as an e-mail address, URL, host or mention.
do
  for _, s in ipairs({ "2026@346.534", "2026@046.534", "2026@100.5" }) do
    check(emt.is_stamp(s), s .. " is a stamp")
    -- A typical e-mail pattern does match a stamp, which is why the guard is needed.
    check(s:match("^[%w._%%+-]+@[%w.-]+%.%w+$") ~= nil, "an e-mail pattern matches " .. s)
  end
  for _, s in ipairs({ "user@example.com", "2026@example.com", "a@b", "@346.534", "2026emt346.534", "2025@364", "", "2026@346.534 " }) do
    check(not emt.is_stamp(s), s .. " is not a stamp")
  end
  check(not emt.is_stamp(nil) and not emt.is_stamp(5), "is_stamp of non-strings")
  local t = emt.parse("2026@046.534")
  eq(t:url(3), "2026%40046.534", "URL form")
  check(not t:url(18):find("@", 1, true) and not t:restricted(18):find("@", 1, true), "no @ in URL or restricted forms")
  check(emt.parse_url(t:url(3)) == t, "URL form round trip")
end

-- Properties on random instants: parse(format) lands in the interval, exactly from 14
-- digits, and format(parse(s)) == s. (A small generator that behaves identically on
-- every Lua version.)
do
  local seed = 20261210
  local function below(n) -- 0 .. n-1, n up to about 2^45
    seed = math.fmod(seed * 1103515245 + 12345, 2147483648)
    local hi = seed
    seed = math.fmod(seed * 1103515245 + 12345, 2147483648)
    return math.fmod(hi * 32768 + math.floor(seed / 65536), n)
  end
  local lo, hi = emt.parse("-999999999@000"):unix_day(), emt.parse("999999999@363"):unix_day()
  local n = 20000
  for k = 1, n do
    local kind, day = below(4), nil
    if kind == 0 then day = 20000 + below(2000)
    elseif kind == 1 then day = -2600000 + below(9200000)
    elseif kind == 2 then day = (below(2) == 0 and 0 or -40587) + below(7) - 3
    else day = lo + below(hi - lo + 1) end
    local snap, ns = below(5), nil
    if snap == 0 then ns = 0
    elseif snap == 1 then ns = NS - 1 - below(3)
    elseif snap == 2 then ns = below(86400) * 1000000000
    else ns = below(86400000) * 1000000 + below(1000000) end
    local t = emt.from_unix_day(day, ns)
    local p = below(19)
    for _, form in ipairs({ "stamp", "restricted", "mjd" }) do
      local text = t[form](t, p)
      local back = emt.parse(text)
      local diff = back and tonumber(t:diff_ns(back))
      check(back and diff >= 0 and diff * 10 ^ p < NS and (p < 14 or diff == 0) and back[form](back, p) == text,
        "round trip of " .. text .. " for " .. t:unix_ns())
    end
    if p >= 3 then
      local back = emt.parse_time(t:time(p))
      check(back and back <= ns and (p < 14 or back == ns), "time round trip " .. t:time(p))
    end
    check(emt.from_unix_ns(t:unix_ns()) == t and emt.from_fields(t:week_year(), t:day(), t:ns_of_day()) == t,
      "constructors round trip " .. t:unix_ns())
    check(emt.is_stamp(t:stamp(p)) and not emt.is_stamp(t:restricted(p)) and not emt.is_stamp(t:short(p)), "is_stamp")
  end
  io.write(string.format("properties: %d random instants checked\n", n))
end

io.write(string.format("%s: %d checks, %d failures\n", _VERSION .. (jit and (" (" .. jit.version .. ")") or ""), checks, failures))
os.exit(failures == 0 and 0 or 1)
