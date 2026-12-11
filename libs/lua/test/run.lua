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
-- Review B3: on Lua 5.3/5.4 every whole number must be an integer, so that it prints as
-- "346", not "346.0". Comparing numbers (346.0 == 346) cannot see this; text can.
local function D(x) return string.format("%d", x) end
local function whole_text(got, want, what)
  check(type(got) == "number" and tostring(got) == D(want) and (not math.type or math.type(got) == "integer"),
    tostring(what) .. ": got " .. tostring(got) .. ", want the integer " .. D(want))
end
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
  whole_text(t:week_year(), r.week_year, id .. " week_year as text")
  whole_text(t:day(), r.day, id .. " day as text")
  whole_text(t:weekday(), r.weekday, id .. " weekday as text")
  whole_text(t:week(), r.week, id .. " week as text")
  whole_text(t:quarter(), r.quarter, id .. " quarter as text")
  whole_text(t:mjd_day(), r.mjd_day, id .. " mjd_day as text")
  whole_text(t:iso_week(), r.week + 1, id .. " iso_week as text")
  whole_text(t:iso_weekday(), r.weekday + 1, id .. " iso_weekday as text")
  whole_text(t:ns_of_day(), tonumber(r.ns_of_day), id .. " ns_of_day as text")
  whole_text(t:unix_day(), t:mjd_day() - emt.MJD_UNIX_EPOCH, id .. " unix_day as text")
  local f = t:fields()
  check(f.week_year == r.week_year and f.day == r.day and I(f.ns_of_day) == r.ns_of_day and f.weekday == r.weekday
    and f.week == r.week and f.quarter == r.quarter and f.leap_week == r.leap_week and f.long_year == r.long_year
    and f.mjd_day == r.mjd_day, id .. " fields()")
  for _, key in ipairs({ "week_year", "day", "weekday", "week", "quarter", "mjd_day", "ns_of_day" }) do
    whole_text(f[key], tonumber(r[key]), id .. " fields()." .. key .. " as text")
  end
  check(f.iso_week == r.week + 1 and f.iso_weekday == r.weekday + 1
    and f.quarter_number == (not r.leap_week and r.quarter + 1 or nil)
    and f.week_of_quarter == (not r.leap_week and (r.day % 91 - r.day % 7) / 7 + 1 or nil), id .. " fields() labels")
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
  whole_text(ns, tonumber(c.ns_of_day), "parse_time as text " .. c.input)
end
for _, s in ipairs(rows("time_bad", 17)) do
  check(emt.parse_time(s) == nil, string.format("time_bad %q", s))
end

-- ---------- years ----------
for _, c in ipairs(rows("years", 863)) do
  local y, len = c.week_year, c.length
  eq(emt.year_start(y), c.start_unix_day, "year_start " .. y)
  whole_text(emt.year_start(y), c.start_unix_day, "year_start as text " .. y)
  whole_text(emt.year_length(y), len, "year_length as text " .. y)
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
for _, c in ipairs(rows("duration_ok", 27)) do
  local text, number = emt.parse_duration(c.input)
  eq(text, c.ns, "parse_duration " .. c.input)
  local small = not text_less("9007199254740992", (c.ns:gsub("^-", "")))
  check((number ~= nil) == small and (number == nil or I(number) == c.ns), "parse_duration number for " .. c.input)
end
for _, s in ipairs(rows("duration_bad", 26)) do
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

-- ---------- weeks, quarters and dates in words (SPEC section 3a) ----------
local STYLES = { "day", "quarter", "season", "year", "week", "display" }
for _, r in ipairs(rows("words", 377)) do
  local y, d = r.week_year, tonumber(r.day:match(" day (%d+)$"))
  local id = r.day
  local L = emt.labels(y, d)
  check(L.iso_week == r.iso_week and L.iso_weekday == r.iso_weekday and L.quarter_number == r.quarter_number
    and L.week_of_quarter == r.week_of_quarter and L.weekday_name == r.weekday_name and L.leap_week == r.leap_week,
    id .. " labels")
  local t = emt.from_fields(y, d, 12345)
  check(t:iso_week() == r.iso_week and t:iso_weekday() == r.iso_weekday and t:quarter_number() == r.quarter_number
    and t:week_of_quarter() == r.week_of_quarter and t:weekday_name() == r.weekday_name, id .. " instant labels")
  for _, style in ipairs(STYLES) do
    eq(emt.words(y, d, style), r[style], id .. " words " .. style)
    eq(t:words(style), r[style], id .. " instant:words " .. style)
    if style ~= "display" then
      local py, pd = emt.parse_words(r[style])
      check(py == y and pd == d, "parse_words " .. r[style])
      -- The year as text, with no ".0" on Lua 5.3/5.4.
      eq(py and tostring(py), tostring(r.week_year), "parse_words year text " .. r[style])
    end
  end
  eq(emt.words(y, d), r.quarter, id .. " default style is quarter")
  if r.season:find(" of Fall ") then
    local py, pd = emt.parse_words((r.season:gsub(" of Fall ", " of Autumn ")))
    check(py == y and pd == d, "Autumn is read as Fall: " .. r.season)
  end
end
for _, s in ipairs(rows("words_bad", 17)) do
  local y, err = emt.parse_words(s)
  check(y == nil and type(err) == "string", string.format("words_bad %q", s))
end
for _, c in ipairs(rows("recur_quarter", 60)) do
  eq(emt.nth_weekday_of_quarter(c.week_year, c.quarter_number, c.n, c.iso_weekday), c.day,
    string.format("nth_weekday_of_quarter(%d, %d, %d, %d)", c.week_year, c.quarter_number, c.n, c.iso_weekday))
end
for _, c in ipairs(rows("recur_year", 25)) do
  eq(emt.nth_weekday_of_year(c.week_year, c.n, c.iso_weekday), c.day,
    string.format("nth_weekday_of_year(%d, %d, %d)", c.week_year, c.n, c.iso_weekday))
end
for _, c in ipairs(rows("next_quarterly", 60)) do
  local t = emt.next_quarterly(emt.from_unix_ns(c.after_unix_ns), c.n, c.iso_weekday)
  eq(t and t:unix_ns(), c.next_unix_ns, "next_quarterly after " .. c.after_unix_ns)
end
do
  eq(emt.ordinal(1) .. emt.ordinal(2) .. emt.ordinal(3) .. emt.ordinal(4), "1st2nd3rd4th", "ordinal")
  eq(emt.ordinal(11) .. emt.ordinal(12) .. emt.ordinal(13) .. emt.ordinal(21) .. emt.ordinal(112), "11th12th13th21st112th", "ordinal teens")
  eq(emt.ordinal(-1), "-1th", "ordinal of a negative number, as in the reference")
  local t = emt.parse("2026@346.534")
  eq(t:words("display"), "Thursday \194\183 week 50 \194\183 Q4", "display line of 2026@346")
  eq(t:words(), "the 11th Thursday of Q4 2026", "2026@346 in words")
  check(t:iso_week() == 50 and t:quarter_number() == 4 and t:week_of_quarter() == 11 and t:week() == 49 and t:quarter() == 3,
    "1-based labels beside the 0-based fields")
  local leap = emt.parse("2026@368")
  check(leap:quarter_number() == nil and leap:week_of_quarter() == nil and leap:iso_week() == 53, "the leap week has no quarter")
  eq((emt.parse_words("the first Thursday of Spring 2026")), nil, "words are digits, not spelled ordinals")
  local y, d = emt.parse_words("the 1st Thursday of Spring 2026")
  check(y == 2026 and d == 94, "the first Thursday of Spring 2026 is 2026@094")
  for _, s in ipairs({ "2026 day 014", "the 3rd Monday of Q1 2026" }) do
    local _, dd = emt.parse_words(s); eq(dd, 14, s)
  end
  check(emt.parse_words("1000000000 day 000") == nil and emt.parse_words("-0001 day 000") == -1, "parse_words year range")
  check(emt.words(2025, 364) == nil and emt.labels(2025, 364) == nil and emt.labels(2026, -1) == nil, "no such day")
  check(raises(emt.words, 2026, 0, "month") and raises(emt.words, 2026, 1.5) and raises(emt.labels, 2026.5, 0), "bad arguments raise")
  check(emt.nth_weekday_of_quarter(2026, 5, 1, 1) == nil and emt.nth_weekday_of_quarter(2026, 1, 0, 1) == nil
    and emt.nth_weekday_of_quarter(2026, 1, 14, 1) == nil and emt.nth_weekday_of_quarter(2026, 1, 1, 8) == nil
    and emt.nth_weekday_of_quarter(2026, 1, -14, 1) == nil, "nth_weekday_of_quarter out of range")
  eq(emt.nth_weekday_of_quarter(2026, 1, -1, 5), 88, "the last Friday of Q1 is its 13th")
  check(emt.nth_weekday_of_year(2025, 53, 1) == nil and emt.nth_weekday_of_year(2026, 53, 1) == 364
    and emt.nth_weekday_of_year(2025, -52, 1) == 0, "nth_weekday_of_year and long years")
  for y = 2026, 2030 do
    for q = 1, 4 do eq(emt.nth_weekday_of_quarter(y, q, 3, 1), ({ 14, 105, 196, 287 })[q], "third Monday, same days every year") end
  end
  local n1 = emt.next_quarterly(emt.from_fields(2026, 14, 0), 3, 1)
  eq(n1:date(), "2026@105", "next_quarterly is strictly after a start of day")
  eq(emt.next_quarterly(emt.from_fields(2026, 300), 3, 1):date(), "2027@014", "next_quarterly crosses the year")
  check(emt.next_quarterly(emt.parse("999999999@300"), 3, 1) == nil, "next_quarterly at the end of the range")
  check(raises(emt.next_quarterly, "2026@100", 3, 1), "next_quarterly needs an instant")
end
io.write("words, words_bad, recur_quarter, recur_year, next_quarterly: all rows checked\n")

-- ---------- draft 7: units, durations in words, moons ----------
eq(emt.SPEC_VERSION, V.spec_version, "spec version")
for _, u in ipairs(rows("units", 5)) do
  whole_text(emt[u.name], tonumber(u.ns), "constant " .. u.name)
  local listed
  for _, x in ipairs(emt.UNITS) do if x.name == u.name then listed = x end end
  check(listed and listed.symbol == u.symbol and listed.ns == emt[u.name], "emt.UNITS lists " .. u.name)
  eq(emt.parse_duration("1" .. u.symbol), u.ns, "1" .. u.symbol)
end
eq(#emt.UNITS, 5, "five units")
for _, c in ipairs(rows("duration_units", 52)) do
  for _, f in ipairs({ { "dd0", "dd", 0 }, { "dd3", "dd", 3 }, { "dd13", "dd", 13 }, { "cd0", "cd", 0 }, { "cd2", "cd", 2 }, { "cd12", "cd", 12 } }) do
    local text = c[f[1]]
    eq(emt.format_duration(c.ns, f[2], f[3]), text, "format " .. f[1] .. " of " .. c.ns)
    eq((emt.parse_duration(text)), c["parsed_" .. f[1]], "parse_duration " .. text)
  end
end
local DW_KEYS = { { "auto_short", "auto", "short", 0 }, { "auto_formal", "auto", "formal", 0 } }
for _, u in ipairs({ { "cd", 0 }, { "cd", 2 }, { "dd", 1 }, { "d", 3 }, { "md", 0 }, { "ud", 0 } }) do
  for _, style in ipairs({ "short", "formal" }) do
    DW_KEYS[#DW_KEYS + 1] = { style .. "_" .. u[1] .. u[2], u[1], style, u[2] }
  end
end
for _, c in ipairs(rows("duration_words", 50)) do
  for _, k in ipairs(DW_KEYS) do
    local text = c[k[1]]
    eq(emt.duration_words(c.ns, k[2], k[3], k[4]), text, k[1] .. " of " .. c.ns)
    -- Read back: the same nanoseconds as the digits in symbol form.
    local unit = text:match(" (%a+)$")
    local num = text:match("^(%S+) ")
    local sym = ({ day = "d", days = "d", deci = "dd", deciday = "dd", decidays = "dd", centi = "cd", centiday = "cd",
      centidays = "cd", milli = "md", milliday = "md", millidays = "md", micro = "ud", microday = "ud", microdays = "ud" })[unit]
    eq((emt.parse_duration_words(text)), (emt.parse_duration(num .. sym)), "parse_duration_words " .. text)
  end
  if tonumber(c.ns) and math.abs(tonumber(c.ns)) <= 9007199254740992 then
    eq(emt.duration_words(tonumber(c.ns)), c.auto_short, "duration_words of a number " .. c.ns)
  end
end
for _, c in ipairs(rows("duration_words_ok", 19)) do
  local text, number = emt.parse_duration_words(c.input)
  eq(text, c.ns, "parse_duration_words " .. c.input)
  eq(number and I(number), c.ns, "parse_duration_words number " .. c.input)
end
for _, s in ipairs(rows("duration_words_bad", 24)) do
  local got, err = emt.parse_duration_words(s)
  check(got == nil and type(err) == "string", string.format("duration_words_bad %q", s))
end
for _, r in ipairs(rows("moons", 377)) do
  local L = emt.labels(r.week_year, r.day)
  check(L.moon == r.moon and L.day_of_moon == r.day_of_moon, r.words .. " labels")
  local t = emt.from_fields(r.week_year, r.day)
  check(t:moon() == r.moon and t:day_of_moon() == r.day_of_moon and t:fields().moon == r.moon, r.words .. " instant")
  if r.moon then whole_text(t:moon(), r.moon, r.words .. " moon as text") end
  eq(emt.words(r.week_year, r.day, "moon"), r.words, "words moon " .. r.day)
  eq(t:words("moon"), r.words, "instant:words moon " .. r.day)
  local y, d = emt.parse_words(r.words)
  check(y == r.week_year and d == r.day, "parse_words " .. r.words)
end
for _, s in ipairs(rows("moons_bad", 14)) do
  local y, err = emt.parse_words(s)
  check(y == nil and type(err) == "string", string.format("moons_bad %q", s))
end
do
  eq(emt.words(2026, 94, "moon"), "moon 4, day 11, 2026", "2026@094 in moons")
  eq(emt.duration_words(1800000000000), "2 centi", "30 minutes is 2 centi")
  eq(emt.duration_words(3 * 3600 * 10 ^ 9), "1 deci", "3 hours is 1 deci")
  eq(emt.duration_words(36 * 3600 * 10 ^ 9), "1 day", "36 hours is 1 day")
  eq(emt.duration_words(1800000000000, "cd", "formal", 2), "2.08 centidays", "formal with decimals")
  eq(emt.duration_words(emt.DAY, "d", "short", 1), "1.0 days", "1.0 is plural")
  eq(emt.duration_words(-emt.CENTIDAY, "cd"), "-1 centi", "negative one")
  eq(emt.duration_words(-emt.DAY), "-1 day", "-1 day is singular")
  eq(emt.duration_words(string.rep("9", 30)), "11574074074074074 days", "beyond 2^64")
  eq(emt.format_duration(emt.CENTIDAY, "\194\181d", 0), "10000ud", "the micro sign as an output unit writes ud")
  check(raises(emt.duration_words, 1, "h") and raises(emt.duration_words, 1, "d", "casual")
    and raises(emt.duration_words, 1.5) and raises(emt.format_duration, 1, "cdd"), "bad duration arguments raise")
end
io.write("units, duration_units, duration_words, duration_words_ok, duration_words_bad, moons, moons_bad: all rows checked\n")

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
  -- Review S5: everything parse_duration accepts can be formatted (values from the reference).
  eq(emt.format_duration(string.rep("9", 30), "d", 3), "11574074074074074.074d", "format_duration of 30 nines")
  local huge = emt.parse_duration(string.rep("9", 40) .. "d")
  eq(emt.format_duration(huge, "d", 0), string.rep("9", 40) .. "d", "format(parse) of a 40-digit day count")
  eq(emt.format_duration("-" .. huge, "md", 1), "-" .. string.rep("9", 40) .. "000.0md", "negative, in millidays")
  -- Review B3: the remaining public numbers are integers too.
  local sec, nsec = t:to_time()
  whole_text(sec, 1796906937, "to_time seconds as text")
  whole_text(nsec, 600000000, "to_time nanoseconds as text")
  local py, pd = emt.plus_years(2026, 346, 1)
  whole_text(py, 2027, "plus_years week_year as text")
  whole_text(pd, 346, "plus_years day as text")
  check(("day " .. t:day()) == "day 346", "string concatenation shows day 346")
  -- Review N1, N2: errors point at the caller and name the problem.
  local ok, err = pcall(function() local r = t:plus_years(1.5); return r end) -- not a tail call
  check(not ok and err:find("whole number") and err:find("run.lua"), "plus_years error points at the caller: " .. tostring(err))
  ok, err = pcall(function() return t < 5 end)
  -- (Lua 5.1 and LuaJIT never call __lt for a table and a number; they raise their own error.)
  check(not ok and (err:find("instant") or _VERSION == "Lua 5.1"), "comparing with a number names the problem: " .. tostring(err))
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
  -- MINSTD (Park and Miller): every product stays below 2^47, so doubles and 64-bit
  -- integers give the same draws and every interpreter runs exactly the same checks.
  local function next31() seed = math.fmod(seed * 48271, 2147483647); return seed end
  local function below(n) -- 0 .. n-1, n up to about 2^45
    local hi = next31()
    return math.fmod(math.fmod(hi, 1073741824) * 32768 + math.floor(next31() / 65536), n)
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
