--- Earth Metric Time (https://earthmetrictime.org): one decimal clock and one calendar
-- for the whole Earth.
--
-- SPDX-License-Identifier: MIT OR Apache-2.0
-- Copyright (c) Earth Metric Time contributors. https://github.com/wrodenbusch/metric-time
--
--     2026@346.534    week-year 2026, day 346, 53.4 % of the UTC day elapsed
--     534emt          the time of day alone
--
--     local emt = require("emt")
--     local t = emt.parse("2026@346.534")
--     print(t, t:stamp(3), t:time())            --> 2026@346.53400  2026@346.534  534emt
--     print(t:week_year(), t:day(), t:weekday())   --> 2026  346  3
--     print(t:words("display"), t:words())      --> Thursday · week 50 · Q4  the 11th Thursday of Q4 2026
--
-- The year of an EMT date is the ISO 8601 week-numbering year, NOT the Gregorian year:
-- 1 January 2027 is 2026@368. The accessor is therefore week_year(); nothing here is
-- called plain "year". Days count from 0 (a day number measures days elapsed). The
-- week(), weekday() and quarter() fields also count from 0, for arithmetic; displays use
-- the 1-based labels iso_week() (1-53), iso_weekday() (1 = Monday), quarter_number()
-- (1-4) and week_of_quarter() (1-13), as in "Thursday · week 50 · Q4".
--
-- Numbers. This one file runs unchanged on Lua 5.1, 5.2, 5.3, 5.4 and LuaJIT. Lua 5.1
-- and LuaJIT have only double-precision numbers, exact up to 2^53, and nanoseconds since
-- 1970 pass 2^53 after 104 days. So an instant is stored as a Unix day number and the
-- nanoseconds within that day (both far below 2^53), every intermediate value is kept
-- below 2^53, and nanosecond counts larger than that are exchanged as decimal strings.
-- The result is exact nanosecond resolution on every Lua, with no dependence on 64-bit
-- integers. Fractions are truncated, never rounded, and every division is a floor
-- division.

local emt = {}
emt._VERSION = "0.1.0"
emt.SPEC_VERSION = "1.0-draft7" -- the SPEC.md draft and vectors this file implements

local NS_PER_DAY = 86400000000000
local MJD_UNIX_EPOCH = 40587
local MAX_PRECISION = 18
local MIN_WEEK_YEAR, MAX_WEEK_YEAR = -999999999, 999999999
emt.NS_PER_DAY = NS_PER_DAY
emt.MJD_UNIX_EPOCH = MJD_UNIX_EPOCH
emt.MAX_PRECISION = MAX_PRECISION
emt.MIN_WEEK_YEAR, emt.MAX_WEEK_YEAR = MIN_WEEK_YEAR, MAX_WEEK_YEAR

local floor, fmod, format = math.floor, math.fmod, string.format

-- On Lua 5.3 and 5.4 the / operator always gives a float, so a day number computed as
-- (a - r) / b would print as "346.0". Every whole number this module hands out goes
-- through toint, which makes it an integer subtype there and is the identity on Lua 5.1,
-- 5.2 and LuaJIT, where there is only one number type.
local toint = math.tointeger or function(x) return x end

-- ---------- exact floor division for whole numbers below 2^53 ----------
-- The % operator of Lua 5.1 and LuaJIT is computed as a - floor(a/b)*b, which can be
-- off for large operands, and the // operator does not exist before 5.3. math.fmod is
-- exact, so floor modulo and floor division are built from it.

local function mod(a, b) -- b > 0; result in [0, b)
  local r = fmod(a, b)
  if r < 0 then r = r + b end
  return toint(r + 0) -- fmod gives -0 for negative multiples of b; adding 0 makes it +0
end

local function div(a, b) -- floor(a / b), exact
  return toint((a - mod(a, b)) / b + 0)
end

local function int(x) -- a whole number as decimal text, on every Lua version
  return format("%.0f", x)
end

local function is_whole(x)
  return type(x) == "number" and x == floor(x) and x >= -9007199254740992 and x <= 9007199254740992
end

-- ---------- calendar arithmetic ----------

local function days_from_civil(y, m, d)
  if m <= 2 then y = y - 1 end
  local era = div(y, 400)
  local yoe = y - era * 400
  local doy = div(153 * (m + (m > 2 and -3 or 9)) + 2, 5) + d - 1
  local doe = yoe * 365 + div(yoe, 4) - div(yoe, 100) + doy
  return era * 146097 + doe - 719468
end

local function civil_year(unix_day)
  local z = unix_day + 719468
  local era = div(z, 146097)
  local doe = z - era * 146097
  local yoe = div(doe - div(doe, 1460) + div(doe, 36524) - div(doe, 146096), 365)
  local doy = doe - (365 * yoe + div(yoe, 4) - div(yoe, 100))
  local mp = div(5 * doy + 2, 153)
  return yoe + era * 400 + (mp >= 10 and 1 or 0) -- mp >= 10 is January or February
end

local function weekday_of_unix_day(unix_day)
  return mod(unix_day + 3, 7) -- 0 = Monday; 1970-01-01 was a Thursday
end

local function year_start(week_year)
  local jan4 = days_from_civil(week_year, 1, 4)
  return jan4 - weekday_of_unix_day(jan4)
end

local function year_length(week_year)
  return year_start(week_year + 1) - year_start(week_year)
end

local MIN_UNIX_DAY = year_start(MIN_WEEK_YEAR)
local MAX_UNIX_DAY = year_start(MAX_WEEK_YEAR + 1) - 1

local function check_week_year(week_year)
  if not is_whole(week_year) or week_year < MIN_WEEK_YEAR or week_year > MAX_WEEK_YEAR then
    error("week_year must be a whole number within -999999999..999999999", 3)
  end
end

--- The Unix day (days since 1970-01-01) of day 0 of a week-year: the Monday of the week
-- containing 4 January of that Gregorian year.
function emt.year_start(week_year)
  check_week_year(week_year)
  return toint(year_start(week_year))
end

--- The number of days in a week-year: 364, or 371 in a long year.
function emt.year_length(week_year)
  check_week_year(week_year)
  return toint(year_length(week_year))
end

--- Whether a week-year has a leap week (371 days). 71 years in every 400 are long.
function emt.is_long_year(week_year)
  check_week_year(week_year)
  return year_length(week_year) == 371
end

--- The same day number n week-years on: returns week_year, day, clamped.
-- A leap-week day (364-370) that lands in a short year becomes day 363 with overflow
-- "clamp" (the default); with overflow "error" the function returns nil, "no such day".
function emt.plus_years(week_year, day, n, overflow)
  overflow = overflow or "clamp"
  if overflow ~= "clamp" and overflow ~= "error" then error('overflow must be "clamp" or "error"', 2) end
  check_week_year(week_year)
  if not is_whole(day) or day < 0 or day >= year_length(week_year) then return nil, "no such day in week_year" end
  if not is_whole(n) then error("years must be a whole number", 2) end
  local y = week_year + n
  if y < MIN_WEEK_YEAR or y > MAX_WEEK_YEAR then return nil, "week_year out of range" end
  if day >= year_length(y) then
    if overflow == "error" then return nil, "no such day in target week-year" end
    return toint(y), 363, true
  end
  return toint(y), toint(day), false
end

-- ---------- exact decimal strings <-> (day, ns) ----------

-- Long division of a string of digits by NS_PER_DAY, two digits at a time so that the
-- running remainder times 100 stays below 2^53. Returns the quotient as a string of
-- digits (any size) and the remainder as a number.
local function divmod_day_text(digits)
  if #digits % 2 == 1 then digits = "0" .. digits end
  local q, r = {}, 0
  for k = 1, #digits, 2 do
    r = r * 100 + tonumber(digits:sub(k, k + 1))
    q[#q + 1] = format("%02.0f", div(r, NS_PER_DAY)) -- r < 100 * NS_PER_DAY, so 0..99
    r = mod(r, NS_PER_DAY)
  end
  local text = table.concat(q):gsub("^0+", "")
  return text == "" and "0" or text, r
end

-- The same with the quotient as a number, or nil if it exceeds 4e12 days (far beyond
-- the range of instants, and still exact as a double).
local function divmod_day(digits)
  local q, r = divmod_day_text(digits)
  if #q > 13 or tonumber(q) > 4e12 then return nil end
  return toint(tonumber(q)), r
end

local function is_integer_text(s)
  return type(s) == "string" and (s:match("^%-?[1-9]%d*$") or s == "0") and true or false
end

-- Signed nanoseconds (decimal string, or a whole number up to 2^53) -> floor-split day, ns.
local function ns_to_pair(x, what)
  if type(x) == "number" then
    if not is_whole(x) then error(what .. " must be a whole number no larger than 2^53, or a decimal string", 3) end
    return div(x, NS_PER_DAY), mod(x, NS_PER_DAY)
  end
  if not is_integer_text(x) then error(what .. " must be a decimal integer string or a whole number", 3) end
  local neg = x:sub(1, 1) == "-"
  local q, r = divmod_day(neg and x:sub(2) or x)
  if not q then return nil end
  if not neg then return q, r end
  if r == 0 then return -q, 0 end
  return -q - 1, NS_PER_DAY - r
end

-- day * NS_PER_DAY + ns as exact decimal text (ns may be negative only via day).
local function pair_to_text(day, ns)
  local e11 = 100000000000 -- NS_PER_DAY == 864 * e11
  local neg = day < 0
  local hi, lo
  if neg then
    hi, lo = -day * 864 - div(ns, e11), mod(ns, e11)
    if lo > 0 then hi, lo = hi - 1, e11 - lo end
  else
    hi, lo = day * 864 + div(ns, e11), mod(ns, e11)
  end
  local text = hi == 0 and int(lo) or (int(hi) .. format("%011.0f", lo))
  return (neg and "-" or "") .. text
end

-- ---------- the instant ----------

local Instant = {}
Instant.__index = Instant

local function new(day, ns)
  return setmetatable({ _day = toint(day), _ns = toint(ns) }, Instant)
end

local function checked(day, ns)
  if not day or day < MIN_UNIX_DAY or day > MAX_UNIX_DAY then return nil, "out of range" end
  return new(day, ns)
end

--- Whether a value is an instant created by this module.
function emt.is_instant(x)
  return getmetatable(x) == Instant
end

--- From a Unix day number (days since 1970-01-01) and the nanoseconds elapsed in that
-- day. Returns nil, message if out of range.
function emt.from_unix_day(unix_day, ns_of_day)
  ns_of_day = ns_of_day or 0
  if not is_whole(unix_day) or not is_whole(ns_of_day) then error("unix_day and ns_of_day must be whole numbers", 2) end
  if ns_of_day < 0 or ns_of_day >= NS_PER_DAY then return nil, "ns_of_day out of range" end
  return checked(unix_day, ns_of_day)
end

--- From EMT fields. day counts from 0 and must exist in the week-year.
function emt.from_fields(week_year, day, ns_of_day)
  ns_of_day = ns_of_day or 0
  check_week_year(week_year)
  if not is_whole(day) or not is_whole(ns_of_day) then error("day and ns_of_day must be whole numbers", 2) end
  if day < 0 or day >= year_length(week_year) then return nil, "no such day in week_year" end
  if ns_of_day < 0 or ns_of_day >= NS_PER_DAY then return nil, "ns_of_day out of range" end
  return new(year_start(week_year) + day, ns_of_day)
end

--- From nanoseconds since the Unix epoch: a decimal string of any size
-- ("1796906937600000000"), or a whole number no larger than 2^53.
function emt.from_unix_ns(unix_ns)
  return checked(ns_to_pair(unix_ns, "unix_ns"))
end

--- From POSIX seconds, as returned by os.time(), plus optional nanoseconds (0..999999999).
function emt.from_time(seconds, nanoseconds)
  nanoseconds = nanoseconds or 0
  if not is_whole(seconds) or not is_whole(nanoseconds) or nanoseconds < 0 or nanoseconds > 999999999 then
    error("seconds must be a whole number and nanoseconds within 0..999999999", 2)
  end
  return checked(div(seconds, 86400), mod(seconds, 86400) * 1000000000 + nanoseconds)
end

--- The current instant. Standard Lua's clock, os.time(), has a resolution of one second.
function emt.now()
  return emt.from_time(os.time())
end

-- ----- fields -----

function Instant:unix_day() return self._day end
function Instant:ns_of_day() return self._ns end
function Instant:mjd_day() return self._day + MJD_UNIX_EPOCH end
--- 0 = Monday ... 6 = Sunday. (os.date("*t").wday is 1 = Sunday.)
function Instant:weekday() return weekday_of_unix_day(self._day) end
--- The ISO 8601 week-numbering year. NOT the Gregorian year.
function Instant:week_year() return civil_year(self._day - weekday_of_unix_day(self._day) + 3) end
--- Day of the week-year, counting from 0 (0-363, or 0-370 in a long year).
function Instant:day() return self._day - year_start(self:week_year()) end
function Instant:week() return div(self:day(), 7) end
--- The 91-day quarter, 0-3; 4 means the leap week, which belongs to no quarter.
function Instant:quarter() return div(self:day(), 91) end
function Instant:leap_week() return self:day() >= 364 end
function Instant:long_year() return year_length(self:week_year()) == 371 end
--- The thousandths of the day elapsed, 0-999, truncated.
function Instant:millidays() return div(self._ns, NS_PER_DAY / 1000) end

--- Every field at once, as a table: the 0-based fields above and the 1-based display
-- labels iso_week, iso_weekday, quarter_number and week_of_quarter (both nil in the
-- leap week) and weekday_name.
function Instant:fields()
  local wy = self:week_year()
  local f = self:labels()
  local day = self._day - year_start(wy)
  f.week_year, f.day, f.ns_of_day, f.weekday = wy, day, self._ns, weekday_of_unix_day(self._day)
  f.week, f.quarter, f.long_year, f.mjd_day = div(day, 7), div(day, 91), year_length(wy) == 371, self._day + MJD_UNIX_EPOCH
  return f
end

--- Nanoseconds since the Unix epoch as an exact decimal string.
function Instant:unix_ns() return pair_to_text(self._day, self._ns) end

--- POSIX seconds (floored) and the remaining nanoseconds, for os.date("!...", seconds).
function Instant:to_time()
  return self._day * 86400 + div(self._ns, 1000000000), mod(self._ns, 1000000000)
end

-- ----- formatting (fractions are TRUNCATED, never rounded) -----

local function check_precision(precision, min, default)
  if precision == nil then precision = default end
  if not is_whole(precision) or precision < min or precision > MAX_PRECISION then
    error("precision must be a whole number within " .. min .. ".." .. MAX_PRECISION, 3)
  end
  return precision
end

-- Exactly `precision` digits of ns / per, truncated: long division one digit at a time,
-- so that nothing exceeds 2^53.
local function frac_digits(ns, per, precision)
  local out = {}
  for k = 1, precision do
    ns = ns * 10
    out[k] = int(div(ns, per))
    ns = mod(ns, per)
  end
  return table.concat(out)
end

local function stamp_with(self, sep, precision, with_year)
  local wy = self:week_year()
  local year = ""
  if with_year then year = (wy < 0 and "-" or "") .. format("%04.0f", math.abs(wy)) end
  local text = year .. sep .. format("%03.0f", self._day - year_start(wy))
  if precision > 0 then text = text .. "." .. frac_digits(self._ns, NS_PER_DAY, precision) end
  return text
end

--- "2026@346.53412". Precision 0 gives the date alone; the default is 5, the maximum 18.
-- With 14 or more digits a stamp carries the instant exactly.
function Instant:stamp(precision) return stamp_with(self, "@", check_precision(precision, 0, 5), true) end
--- "2026@346".
function Instant:date() return stamp_with(self, "@", 0, true) end
--- "2026emt346.53412": the only fallback where "@" is not allowed.
function Instant:restricted(precision) return stamp_with(self, "emt", check_precision(precision, 0, 5), true) end
--- "2026%40346.53412", for a URL path or query. Never place a stamp directly after "//":
-- "http://2026@046.534/" is user 2026 at host 38.0.2.22.
function Instant:url(precision) return stamp_with(self, "%40", check_precision(precision, 0, 5), true) end
--- "@346.534": DISPLAY ONLY (the year is implied). Never stored or parsed.
function Instant:short(precision) return stamp_with(self, "@", check_precision(precision, 0, 3), false) end

--- The time alone: "534emt" for precision 3 (the default), "534.12emt" for precision 5.
function Instant:time(precision)
  precision = check_precision(precision, 3, 3)
  local d = frac_digits(self._ns, NS_PER_DAY, precision)
  return d:sub(1, 3) .. (precision > 3 and ("." .. d:sub(4)) or "") .. "emt"
end

--- ".534": clock faces only.
function Instant:clock(precision)
  return "." .. frac_digits(self._ns, NS_PER_DAY, check_precision(precision, 1, 3))
end

--- The labelled Modified Julian Date, "mjd61384.53412": a real number truncated toward
-- minus infinity.
function Instant:mjd(precision)
  precision = check_precision(precision, 0, 5)
  -- With M the whole MJD day and F the truncated fraction digits the value is M + 0.F.
  -- For negative M that is written -(|M| - 0.F), which needs a borrow when F is not zero.
  local m = self._day + MJD_UNIX_EPOCH
  local frac = frac_digits(self._ns, NS_PER_DAY, precision)
  local sign = ""
  if m < 0 then
    sign, m = "-", -m
    local head, last, zeros = frac:match("^(.-)([1-9])(0*)$")
    if last then
      m = m - 1
      -- frac = 10^precision - frac: nine's complement before the last non-zero digit,
      -- ten's complement of that digit, zeros after it.
      head = head:gsub("%d", function(c) return string.char(105 - c:byte()) end)
      frac = head .. int(10 - tonumber(last)) .. zeros
    end
  end
  return "mjd" .. sign .. int(m) .. (precision > 0 and ("." .. frac) or "")
end

local ONES = { [0] = "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven",
  "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen" }
local TENS = { [2] = "twenty", [3] = "thirty", [4] = "forty", [5] = "fifty", [6] = "sixty", [7] = "seventy",
  [8] = "eighty", [9] = "ninety" }

--- The spoken English form of a three-digit time, 0-999 millidays: emt.spoken(534) is
-- "five thirty-four E M T". The first digit is said as a word, then the last two digits
-- as a number; a final 00 is "hundred", 0n is "oh n", and the suffix is always said.
function emt.spoken(millidays)
  if not is_whole(millidays) or millidays < 0 or millidays > 999 then
    error("millidays must be a whole number within 0..999", 2)
  end
  local h, r = div(millidays, 100), mod(millidays, 100)
  local tail
  if r == 0 then
    tail = "hundred"
  elseif r < 10 then
    tail = "oh " .. ONES[r]
  elseif r < 20 then
    tail = ONES[r]
  else
    tail = TENS[div(r, 10)] .. (mod(r, 10) ~= 0 and ("-" .. ONES[mod(r, 10)]) or "")
  end
  return ONES[h] .. " " .. tail .. " E M T"
end

function Instant:spoken() return emt.spoken(self:millidays()) end

--- tostring(t) is the stamp with the default 5 fraction digits.
function Instant:__tostring() return self:stamp(5) end

-- ----- comparison and arithmetic -----

local function check_pair(a, b)
  if getmetatable(a) ~= Instant or getmetatable(b) ~= Instant then error("can only compare two instants", 3) end
end
function Instant.__eq(a, b) return a._day == b._day and a._ns == b._ns end
function Instant.__lt(a, b)
  check_pair(a, b)
  return a._day < b._day or (a._day == b._day and a._ns < b._ns)
end
function Instant.__le(a, b)
  check_pair(a, b)
  return not (b._day < a._day or (b._day == a._day and b._ns < a._ns))
end

--- The instant n days later (earlier if negative), at the same time of day.
-- Returns nil, message if the result is out of range.
function Instant:add_days(n)
  if not is_whole(n) then error("days must be a whole number", 2) end
  return checked(self._day + n, self._ns)
end

--- The instant ns nanoseconds later: a whole number up to 2^53 or a decimal string.
function Instant:add_ns(ns)
  local d, r = ns_to_pair(ns, "ns")
  if not d then return nil, "out of range" end
  local total = self._ns + r
  if total >= NS_PER_DAY then d, total = d + 1, total - NS_PER_DAY end
  return checked(self._day + d, total)
end

--- The same day number and time of day n week-years on; see emt.plus_years.
function Instant:plus_years(n, overflow)
  if not is_whole(n) then error("years must be a whole number", 2) end
  if overflow ~= nil and overflow ~= "clamp" and overflow ~= "error" then error('overflow must be "clamp" or "error"', 2) end
  local wy = self:week_year()
  local y, d = emt.plus_years(wy, self._day - year_start(wy), n, overflow)
  if not y then return nil, d end
  return new(year_start(y) + d, self._ns)
end

--- self - other in nanoseconds, as an exact decimal string.
function Instant:diff_ns(other)
  local dd, dn = self._day - other._day, self._ns - other._ns
  if dn < 0 then dd, dn = dd - 1, dn + NS_PER_DAY end
  return pair_to_text(dd, dn)
end

--- The number of day boundaries from other to self (self's Unix day minus other's).
function Instant:diff_days(other) return self._day - other._day end

--- The instant at which this day began (fraction .000).
function Instant:start_of_day() return new(self._day, 0) end

-- ---------- weeks, quarters and dates in words (SPEC section 3a) ----------
-- Days count from 0 (a day number measures days elapsed). Weeks, weekdays and quarters
-- are labels and, for display, count from 1: iso_week 1-53 (the ISO 8601 week number),
-- iso_weekday 1 = Monday ... 7 = Sunday, quarter_number 1-4 and week_of_quarter 1-13.
-- The leap week (days 364-370) has no quarter number and no week of the quarter. The
-- 0-based week(), weekday() and quarter() above remain, for arithmetic.

local WEEKDAYS = { "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday" }
local WEEKDAY_INDEX = {}
for k, name in ipairs(WEEKDAYS) do WEEKDAY_INDEX[name] = k - 1 end
local SEASONS = { "Winter", "Spring", "Summer", "Fall" }
local SEASON_INDEX = { Winter = 0, Spring = 1, Summer = 2, Fall = 3, Autumn = 3 }
local MIDDLE_DOT = "\194\183" -- U+00B7, in UTF-8
emt.WEEKDAYS, emt.SEASONS = {}, {}
for k, v in ipairs(WEEKDAYS) do emt.WEEKDAYS[k] = v end
for k, v in ipairs(SEASONS) do emt.SEASONS[k] = v end

local function check_whole(x, what)
  if not is_whole(x) then error(what .. " must be a whole number", 3) end
end

--- An English ordinal: emt.ordinal(1) is "1st", 11 "11th", 22 "22nd", 113 "113th".
function emt.ordinal(n)
  check_whole(n, "n")
  local suffix = "th" -- floor modulo, as in the reference, so negative numbers end in "th" too
  local last2, last = mod(n, 100), mod(n, 10)
  if last2 < 10 or last2 > 20 then
    if last == 1 then suffix = "st" elseif last == 2 then suffix = "nd" elseif last == 3 then suffix = "rd" end
  end
  return int(n) .. suffix
end

local function fmt_week_year(wy)
  return (wy < 0 and "-" or "") .. format("%04.0f", math.abs(wy))
end

local function labels(week_year, day)
  local leap = day >= 364
  return {
    iso_week = toint(div(day, 7) + 1), iso_weekday = toint(mod(day, 7) + 1),
    quarter_number = (not leap) and toint(div(day, 91) + 1) or nil,
    week_of_quarter = (not leap) and toint(div(mod(day, 91), 7) + 1) or nil,
    weekday_name = WEEKDAYS[mod(day, 7) + 1], leap_week = leap,
    -- draft 7: optional four-week moons, 1-13, and the day of the moon, 1-28
    moon = (not leap) and toint(div(day, 28) + 1) or nil,
    day_of_moon = (not leap) and toint(mod(day, 28) + 1) or nil,
  }
end

local function check_day(week_year, day)
  check_week_year(week_year)
  check_whole(day, "day")
  return day >= 0 and day < year_length(week_year)
end

--- The 1-based display labels of a day of a week-year, as a table: iso_week (1-53),
-- iso_weekday (1 = Monday), quarter_number (1-4), week_of_quarter (1-13), moon (1-13) and
-- day_of_moon (1-28), the last four nil in the leap week, weekday_name ("Thursday") and
-- leap_week. Returns nil, message if the
-- day does not exist in that week-year.
function emt.labels(week_year, day)
  if not check_day(week_year, day) then return nil, "no such day in week_year" end
  return labels(week_year, day)
end

local STYLES = { day = true, quarter = true, season = true, year = true, week = true, display = true, moon = true }

local function words(week_year, day, style)
  local L, y = labels(week_year, day), fmt_week_year(week_year)
  local wd = L.weekday_name
  if style == "day" then return y .. " day " .. format("%03.0f", day) end
  if style == "display" then
    if L.leap_week then return wd .. " " .. MIDDLE_DOT .. " leap week" end
    return wd .. " " .. MIDDLE_DOT .. " week " .. int(L.iso_week) .. " " .. MIDDLE_DOT .. " Q" .. int(L.quarter_number)
  end
  if L.leap_week and (style == "quarter" or style == "season" or style == "moon") then return "leap " .. wd .. " " .. y end
  if style == "moon" then return "moon " .. int(L.moon) .. ", day " .. int(L.day_of_moon) .. ", " .. y end
  if style == "quarter" then
    return "the " .. emt.ordinal(L.week_of_quarter) .. " " .. wd .. " of Q" .. int(L.quarter_number) .. " " .. y
  elseif style == "season" then
    return "the " .. emt.ordinal(L.week_of_quarter) .. " " .. wd .. " of " .. SEASONS[L.quarter_number] .. " " .. y
  elseif style == "year" then
    return "the " .. emt.ordinal(L.iso_week) .. " " .. wd .. " of " .. y
  end
  return wd .. " of week " .. int(L.iso_week) .. ", " .. y -- "week"
end

local function check_style(style)
  style = style or "quarter"
  if not STYLES[style] then error('style must be "day", "quarter", "season", "year", "week", "moon" or "display"', 3) end
  return style
end

--- A day of a week-year written out in English (SPEC section 3a), for 2026 day 346:
--   "day"      2026 day 346
--   "quarter"  the 11th Thursday of Q4 2026        (the default)
--   "season"   the 11th Thursday of Fall 2026      (casual; Q1-Q4 are Winter, Spring, Summer, Fall)
--   "year"     the 50th Thursday of 2026
--   "week"     Thursday of week 50, 2026
--   "moon"     moon 13, day 11, 2026                (optional four-week moons)
--   "display"  Thursday · week 50 · Q4
-- In the leap week "quarter", "season" and "moon" give "leap Thursday 2026" and "display" gives
-- "Thursday · leap week". Returns nil, message if the day does not exist in that week-year.
function emt.words(week_year, day, style)
  style = check_style(style)
  if not check_day(week_year, day) then return nil, "no such day in week_year" end
  return words(week_year, day, style)
end

local WORDS_BAD = "not an Earth Metric Time date in words"

-- A week-year as written in words: 4 or more digits, optional "-", canonical.
local function words_year(text)
  local sign, digits = text:match("^(%-?)([0-9]+)$")
  if not digits or #digits < 4 then return nil, WORDS_BAD end
  if (#digits > 4 and digits:sub(1, 1) == "0") or (sign == "-" and digits:match("^0+$")) then
    return nil, "non-canonical year"
  end
  if #digits > 9 then return nil, "Earth Metric Time value out of range" end
  local y = tonumber(digits)
  return toint(sign == "-" and -y or y)
end

-- "11", "th" -> 11 if the suffix is the right one for the number, else nil.
local function words_ordinal(digits, suffix)
  local n = tonumber(digits)
  if emt.ordinal(n) ~= digits .. suffix then return nil end
  return n
end

--- The strict inverse of emt.words: returns week_year, day, or nil and a message. Only the
-- exact forms emt.words writes are read (casing, single spaces and the correct ordinal
-- suffix are required), plus "Autumn" as well as "Fall"; free-form text is not.
function emt.parse_words(s)
  if type(s) ~= "string" then return nil, WORDS_BAD end
  local y, d, err
  local ytext, dtext = s:match("^(%-?[0-9]+) day ([0-9][0-9][0-9])$")
  local mtext, mdtext, mytext = s:match("^moon ([1-9][0-9]?), day ([1-9][0-9]?), (%-?[0-9]+)$")
  if ytext then
    y, err = words_year(ytext)
    d = tonumber(dtext)
  elseif mtext then
    local mo, dm = tonumber(mtext), tonumber(mdtext)
    if mo > 13 or dm > 28 then return nil, "a year has 13 moons of 28 days" end
    y, err = words_year(mytext)
    d = (mo - 1) * 28 + dm - 1
  else
    local num, suffix, wd, rest = s:match("^the ([1-9][0-9]?)([a-z][a-z]) ([A-Za-z]+) of (.*)$")
    if num then
      local n = words_ordinal(num, suffix)
      local w = WEEKDAY_INDEX[wd]
      if not n or not w then return nil, WORDS_BAD end
      local q, qyear = rest:match("^Q([1-4]) (%-?[0-9]+)$")
      local season, syear = rest:match("^([A-Za-z]+) (%-?[0-9]+)$")
      if q or season then
        q = q and tonumber(q) - 1 or SEASON_INDEX[season]
        if not q then return nil, WORDS_BAD end
        if n > 13 then return nil, "a quarter has 13 weeks" end
        y, err = words_year(qyear or syear)
        d = q * 91 + (n - 1) * 7 + w
      elseif rest:match("^%-?[0-9]+$") then
        y, err = words_year(rest)
        d = (n - 1) * 7 + w
      else
        return nil, WORDS_BAD
      end
    else
      local wd2, week, wyear = s:match("^([A-Za-z]+) of week ([1-9][0-9]?), (%-?[0-9]+)$")
      local wd3, lyear = s:match("^leap ([A-Za-z]+) (%-?[0-9]+)$")
      local w = WEEKDAY_INDEX[wd2 or wd3 or ""]
      if not w then return nil, WORDS_BAD end
      if wd2 then
        y, err = words_year(wyear)
        d = (tonumber(week) - 1) * 7 + w
      else
        y, err = words_year(lyear)
        d = 364 + w
      end
    end
  end
  if not y then return nil, err end
  if d >= year_length(y) then return nil, "no such day in that year" end
  return y, toint(d)
end

-- ----- recurrences -----

local function check_weekday(iso_weekday)
  check_whole(iso_weekday, "iso_weekday")
  return iso_weekday >= 1 and iso_weekday <= 7
end

--- The day number (0-based) of the nth given weekday of a quarter: quarter_number 1-4,
-- n 1-13 or -1..-13 counting from the end (the last is the 13th), iso_weekday 1 = Monday.
-- "Every third Monday of the quarter" is days 14, 105, 196 and 287 in every week-year.
-- Returns nil, message for values out of range.
function emt.nth_weekday_of_quarter(week_year, quarter_number, n, iso_weekday)
  check_week_year(week_year)
  check_whole(quarter_number, "quarter_number")
  check_whole(n, "n")
  if not check_weekday(iso_weekday) or quarter_number < 1 or quarter_number > 4 or n == 0 or n < -13 or n > 13 then
    return nil, "out of range"
  end
  local week = n > 0 and n - 1 or 13 + n
  return toint((quarter_number - 1) * 91 + week * 7 + iso_weekday - 1)
end

--- The day number of the nth given weekday of a week-year: n 1-52 (53 in a long year) or
-- negative counting from the end; iso_weekday 1 = Monday. The 50th Thursday is in ISO
-- week 50. Returns nil, message for values out of range.
function emt.nth_weekday_of_year(week_year, n, iso_weekday)
  check_week_year(week_year)
  check_whole(n, "n")
  local weeks = div(year_length(week_year), 7)
  if not check_weekday(iso_weekday) or n == 0 or n < -weeks or n > weeks then return nil, "out of range" end
  local week = n > 0 and n - 1 or weeks + n
  return toint(week * 7 + iso_weekday - 1)
end

--- The start (fraction .000) of the next nth-weekday-of-the-quarter strictly after an
-- instant, as an instant: emt.next_quarterly(t, 3, 1) is the next "third Monday of the
-- quarter". n is 1-13 or -1..-13; returns nil, message if out of range.
function emt.next_quarterly(after, n, iso_weekday)
  if not emt.is_instant(after) then error("after must be an instant", 2) end
  check_whole(n, "n")
  if not check_weekday(iso_weekday) or n == 0 or n < -13 or n > 13 then return nil, "out of range" end
  local y = after:week_year()
  for yy = y, y + 1 do
    if yy > MAX_WEEK_YEAR then break end
    for q = 1, 4 do
      local t = new(year_start(yy) + emt.nth_weekday_of_quarter(yy, q, n, iso_weekday), 0)
      if t > after then return t end
    end
  end
  return nil, "out of range"
end

--- The 1-based display labels of this instant's day; see emt.labels.
function Instant:labels()
  local wy = self:week_year()
  return labels(wy, self._day - year_start(wy))
end
--- The ISO 8601 week number, 1-53 (week() + 1).
function Instant:iso_week() return toint(self:week() + 1) end
--- 1 = Monday ... 7 = Sunday (weekday() + 1).
function Instant:iso_weekday() return toint(self:weekday() + 1) end
--- The quarter, 1-4; nil in the leap week.
function Instant:quarter_number() return self:labels().quarter_number end
--- The week of the quarter, 1-13; nil in the leap week.
function Instant:week_of_quarter() return self:labels().week_of_quarter end
--- The moon (four weeks), 1-13; nil in the leap week.
function Instant:moon() return self:labels().moon end
--- The day of the moon, 1-28; nil in the leap week.
function Instant:day_of_moon() return self:labels().day_of_moon end
--- "Monday" ... "Sunday".
function Instant:weekday_name() return WEEKDAYS[self:weekday() + 1] end
--- This instant's day written out in English; see emt.words. The default style is "quarter".
function Instant:words(style)
  style = check_style(style)
  local wy = self:week_year()
  return words(wy, self._day - year_start(wy), style)
end

-- ---------- parsing (strict) ----------

local function all_digits(s) return s:match("^%d+$") ~= nil end

-- Fraction digits of a day -> floor(ns), remainder numerator, denominator: the interval
-- the digits name starts at floor + rem / p nanoseconds and is 864 / p ns wide.
-- NS_PER_DAY is 864e11, which keeps everything below 2^53.
local function frac_parts(digits)
  local n = #digits
  if n == 0 then return 0, 0, 1 end
  if n <= 11 then return tonumber(digits) * 10 ^ (11 - n) * 864, 0, 1 end
  local p = 10 ^ (n - 11)
  local lo = tonumber(digits:sub(12)) * 864
  return tonumber(digits:sub(1, 11)) * 864 + div(lo, p), mod(lo, p), p
end

-- The earliest whole nanosecond inside the named interval; if the interval is narrower
-- than a nanosecond and holds none, the floor of its start (SPEC section 3).
local function frac_to_ns(digits)
  local fl, rem, p = frac_parts(digits)
  if rem ~= 0 and p - rem < 864 then return fl + 1 end
  return fl
end

-- The same rule for a negative day count: nanoseconds to go back from -n days.
local function frac_to_ns_negative(digits)
  local fl, rem = frac_parts(digits)
  if rem >= 864 then return fl + 1 end
  return fl
end

-- "" or "." followed by 1..max digits -> the digits; otherwise nil.
local function optional_fraction(s, max)
  if s == "" then return "" end
  local digits = s:match("^%.(%d+)$")
  if digits and #digits <= max then return digits end
  return nil
end

local SYNTAX, RANGE = "not an Earth Metric Time string", "Earth Metric Time value out of range"

local function parse_stamp(s, url)
  local sign, year, rest = s:match("^(%-?)(%d+)(.*)$")
  if not year or #year < 4 then return nil, SYNTAX end
  if rest:sub(1, 1) == "@" then
    rest = rest:sub(2)
  elseif url and rest:sub(1, 3) == "%40" then
    rest = rest:sub(4)
  elseif rest:sub(1, 3) == "emt" then
    rest = rest:sub(4)
  else
    return nil, SYNTAX
  end
  local day = rest:match("^%d%d%d")
  if not day then return nil, SYNTAX end
  local frac = optional_fraction(rest:sub(4), MAX_PRECISION)
  if not frac then return nil, SYNTAX end
  if (#year > 4 and year:sub(1, 1) == "0") or (sign == "-" and year:match("^0+$")) then return nil, SYNTAX end
  if #year > 9 then return nil, RANGE end
  local wy = tonumber(year)
  if sign == "-" then wy = -wy end
  local d = tonumber(day)
  if d >= year_length(wy) then return nil, RANGE end
  return new(year_start(wy) + d, frac_to_ns(frac))
end

local function parse_mjd(s)
  local rest = s:sub(1, 4) == "MJD " and s:sub(5) or s:sub(4)
  local sign, whole, tail = rest:match("^(%-?)(%d+)(.*)$")
  if not whole then return nil, SYNTAX end
  local frac = optional_fraction(tail, MAX_PRECISION)
  if not frac or (#whole > 1 and whole:sub(1, 1) == "0") then return nil, SYNTAX end
  if sign == "-" and whole:match("^0+$") and (frac == "" or frac:match("^0+$")) then return nil, SYNTAX end
  if #whole > 15 then return nil, RANGE end
  local m = tonumber(whole)
  local inst
  if sign == "" then
    inst = checked(m - MJD_UNIX_EPOCH, frac_to_ns(frac))
  else
    local back = frac_to_ns_negative(frac)
    if back > 0 then
      inst = checked(-m - MJD_UNIX_EPOCH - 1, NS_PER_DAY - back)
    else
      inst = checked(-m - MJD_UNIX_EPOCH, 0)
    end
  end
  if not inst then return nil, RANGE end
  return inst
end

local function parse_any(s, url)
  if type(s) ~= "string" then return nil, SYNTAX end
  local prefix = s:sub(1, 3)
  if prefix == "mjd" or prefix == "MJD" then return parse_mjd(s) end
  return parse_stamp(s, url)
end

--- Parses a stamp ("2026@346.534"), a date ("2026@346"), the restricted form
-- ("2026emt346.534") or a labelled day count ("mjd61384.534", "MJD 61384.534").
-- Returns the instant, or nil and a message.
--
-- The result is the earliest nanosecond inside the interval the string names (for up to
-- 11 fraction digits that is exactly the interval's start), so emt.parse(t:stamp(p)) == t
-- for p >= 14, and a parsed string formats back to itself.
--
-- Parsing is strict: the whole string must match, with no surrounding white space, no
-- sign on non-negative years, ASCII digits only, and the day must exist in that
-- week-year. The short form ("@346.534"), the clock form (".534"), a time alone
-- ("534emt") and the URL form (see emt.parse_url) are rejected.
function emt.parse(s) return parse_any(s, false) end

--- emt.parse that also accepts the URL spelling "2026%40346.534".
function emt.parse_url(s) return parse_any(s, true) end

--- Parses a time alone ("534emt", "534.12emt", or the prose form "534 EMT") into
-- nanoseconds since the start of the day; nil and a message if it is not one.
-- A time alone is not an instant: it has no date.
function emt.parse_time(s)
  if type(s) ~= "string" then return nil, "not an Earth Metric Time time of day" end
  local body
  if s:sub(-4) == " EMT" then
    body = s:sub(1, -5)
  elseif s:sub(-3) == "emt" then
    body = s:sub(1, -4)
  end
  local millidays = body and body:match("^%d%d%d")
  local decimals = millidays and optional_fraction(body:sub(4), MAX_PRECISION - 3)
  if not decimals then return nil, "not an Earth Metric Time time of day" end
  return toint(frac_to_ns(millidays .. decimals))
end

--- Whether s is a valid stamp or date in the "@" form ("2026@346.534").
--
-- A stamp has the shape of an e-mail address and of user@host, and e-mail patterns
-- match it. Check this first wherever text is classified as an address, a host or a
-- mention, and never auto-link a stamp (SPEC section 4).
function emt.is_stamp(s)
  return type(s) == "string" and s:find("@", 1, true) ~= nil and parse_stamp(s, false) ~= nil
end

-- ---------- durations ----------

-- Minimal exact arithmetic on strings of digits, for values beyond 2^53.
local function big_mul_small(s, m)
  local out, carry = {}, 0
  for k = #s, 1, -1 do
    local v = tonumber(s:sub(k, k)) * m + carry
    out[#out + 1] = int(mod(v, 10))
    carry = div(v, 10)
  end
  while carry > 0 do
    out[#out + 1] = int(mod(carry, 10))
    carry = div(carry, 10)
  end
  local text = table.concat(out):reverse():gsub("^0+", "")
  return text == "" and "0" or text
end

local function big_add(a, b)
  local n = math.max(#a, #b) + 1
  a, b = string.rep("0", n - #a) .. a, string.rep("0", n - #b) .. b
  local out, carry = {}, 0
  for k = n, 1, -1 do
    local v = tonumber(a:sub(k, k)) + tonumber(b:sub(k, k)) + carry
    out[#out + 1] = int(mod(v, 10))
    carry = div(v, 10)
  end
  local text = table.concat(out):reverse():gsub("^0+", "")
  return text == "" and "0" or text
end

-- Nanoseconds per unit are 864 * 10^e. "µd" (the micro sign) is accepted for "ud".
local UNIT_E = { d = 11, dd = 10, cd = 9, md = 8, ud = 5, ["\194\181d"] = 5 }

--- The units of duration (SPEC section 3b), in nanoseconds (exact whole numbers):
-- emt.DAY (d), emt.DECIDAY (dd, 2 h 24 min), emt.CENTIDAY (cd, 14 min 24 s),
-- emt.MILLIDAY (md, 86.4 s) and emt.MICRODAY (ud, 0.0864 s).
emt.DAY = toint(NS_PER_DAY)
emt.DECIDAY = toint(NS_PER_DAY / 10)
emt.CENTIDAY = toint(NS_PER_DAY / 100)
emt.MILLIDAY = toint(NS_PER_DAY / 1000)
emt.MICRODAY = toint(NS_PER_DAY / 1000000)
--- The same, largest first, as { name = "CENTIDAY", symbol = "cd", ns = 864000000000 }.
emt.UNITS = {
  { name = "DAY", symbol = "d", ns = emt.DAY }, { name = "DECIDAY", symbol = "dd", ns = emt.DECIDAY },
  { name = "CENTIDAY", symbol = "cd", ns = emt.CENTIDAY }, { name = "MILLIDAY", symbol = "md", ns = emt.MILLIDAY },
  { name = "MICRODAY", symbol = "ud", ns = emt.MICRODAY },
}

--- Writes a duration in nanoseconds (a whole number up to 2^53, or a decimal string of
-- any size) as decimal days ("0.062d"), decidays (unit "dd", "0.6dd"), centidays ("cd",
-- "6.25cd"), millidays ("md", "62.5md") or microdays ("ud", "62500ud"), truncated toward
-- zero. Defaults: unit "d", precision 3.
function emt.format_duration(ns, unit, precision)
  unit = unit or "d"
  local e = UNIT_E[unit]
  if not e then error('unit must be "d", "dd", "cd", "md" or "ud"', 2) end
  if e == 5 then unit = "ud" end
  precision = check_precision(precision, 0, 3)
  if type(ns) == "number" then
    if not is_whole(ns) then error("ns must be a whole number no larger than 2^53, or a decimal string", 2) end
    ns = int(ns)
  elseif not is_integer_text(ns) then
    error("ns must be a whole number or a decimal integer string", 2)
  end
  local neg = ns:sub(1, 1) == "-"
  local days, rem = divmod_day_text(neg and ns:sub(2) or ns)
  local per = 864 * 10 ^ e
  local whole = big_add(days .. string.rep("0", 11 - e), int(div(rem, per)))
  local frac = frac_digits(mod(rem, per), per, precision)
  local nonzero = whole ~= "0" or frac:match("[1-9]") ~= nil
  return (neg and nonzero and "-" or "") .. whole .. (precision > 0 and ("." .. frac) or "") .. unit
end

--- Parses a duration written in decimal days ("0.0625d"), decidays ("1dd"), centidays
-- ("2cd"), millidays ("62.5md") or microdays ("10ud", also with the micro sign) into signed nanoseconds. The magnitude
-- is the smallest one inside the interval the digits name (else truncated toward zero),
-- so a formatted duration parses back to a value that formats identically, and 14
-- fraction digits of a day carry a nanosecond duration exactly. Returns the nanoseconds as an exact decimal string and, second, as a
-- number when a double can hold them exactly (up to 2^53; otherwise nil). On error
-- returns nil and a message. Strict: an optional "-", digits with no leading zeros
-- beyond a single 0, an optional "." with 1 to 18 digits, then the unit; no white space.
function emt.parse_duration(s)
  local bad = "not an Earth Metric Time duration"
  if type(s) ~= "string" then return nil, bad end
  local body, e
  if s:sub(-2) == "dd" then
    body, e = s:sub(1, -3), 10
  elseif s:sub(-2) == "cd" then
    body, e = s:sub(1, -3), 9
  elseif s:sub(-2) == "md" then
    body, e = s:sub(1, -3), 8
  elseif s:sub(-2) == "ud" then
    body, e = s:sub(1, -3), 5
  elseif s:sub(-3) == "\194\181d" then -- the micro sign, U+00B5, in UTF-8
    body, e = s:sub(1, -4), 5
  elseif s:sub(-1) == "d" then
    body, e = s:sub(1, -2), 11
  else
    return nil, bad
  end
  local sign, whole, tail = body:match("^(%-?)(%d+)(.*)$")
  if not whole or (#whole > 1 and whole:sub(1, 1) == "0") then return nil, bad end
  local frac = optional_fraction(tail, MAX_PRECISION)
  if not frac then return nil, bad end
  -- |ns| = whole * 864 * 10^e + (frac * 864 * 10^e / 10^len), each part below 2^53.
  local len, part = #frac, 0
  if len > 0 and len <= e then
    part = tonumber(frac) * 864 * 10 ^ (e - len)
  elseif len > e then
    local hi = e > 0 and tonumber(frac:sub(1, e)) or 0
    -- The same rule as for instants: the digits name an interval 864 / p ns wide that
    -- starts at ... + rem / p; take the smallest whole nanosecond inside it, else the floor.
    local p = 10 ^ (len - e)
    local lo = tonumber(frac:sub(e + 1)) * 864
    local rem = mod(lo, p)
    part = hi * 864 + div(lo, p) + ((rem ~= 0 and p - rem < 864) and 1 or 0)
  end
  local mag = big_add(big_mul_small(whole, 864) .. string.rep("0", e), int(part))
  local text = (sign == "-" and mag ~= "0") and ("-" .. mag) or mag
  local number = nil
  if #mag <= 16 then
    local n = tonumber(mag)
    if n <= 9007199254740992 and int(n) == mag then number = (sign == "-" and n ~= 0) and -n or n end
  end
  return text, number
end

-- ----- durations in words (SPEC section 3b) -----

local DW_NAMES = {
  short = { d = { "day", "days" }, dd = { "deci", "deci" }, cd = { "centi", "centi" }, md = { "milli", "milli" },
    ud = { "micro", "micro" } },
  formal = { d = { "day", "days" }, dd = { "deciday", "decidays" }, cd = { "centiday", "centidays" },
    md = { "milliday", "millidays" }, ud = { "microday", "microdays" } },
}
-- Every unit name -> symbol and which numbers it may follow: "one" (only 1 or -1), "many"
-- (anything else) or "any" (a short name, which has one form).
local DW_WORDS = {}
for _, style in ipairs({ "short", "formal" }) do
  for sym, pair in pairs(DW_NAMES[style]) do
    if pair[1] == pair[2] then
      DW_WORDS[pair[1]] = { sym, "any" }
    else
      DW_WORDS[pair[1]] = { sym, "one" }
      DW_WORDS[pair[2]] = { sym, "many" }
    end
  end
end

local function text_at_least(a, b) -- two non-negative decimal strings: a >= b
  return #a > #b or (#a == #b and a >= b)
end

--- A duration in words: emt.duration_words(1800000000000) is "2 centi" (30 minutes).
-- unit is "auto" (the default: the largest unit of which the duration holds at least one
-- whole, else microdays) or a symbol ("d", "dd", "cd", "md", "ud"); style is "short"
-- (the default: "2 centi", "1 deci", "3 days"; deci, centi, milli and micro have no
-- plural) or "formal" ("2 centidays"); precision is the number of decimals (default 0).
-- The number is exactly emt.format_duration's, truncated toward zero, and the name is
-- singular only when that number is exactly 1 or -1 ("1.0 days").
function emt.duration_words(ns, unit, style, precision)
  unit, style = unit or "auto", style or "short"
  local names = DW_NAMES[style]
  if not names then error('style must be "short" or "formal"', 2) end
  if precision == nil then precision = 0 end
  if type(ns) == "number" then
    if not is_whole(ns) then error("ns must be a whole number no larger than 2^53, or a decimal string", 2) end
    ns = int(ns)
  elseif not is_integer_text(ns) then
    error("ns must be a whole number or a decimal integer string", 2)
  end
  if unit == "auto" then
    local mag = ns:gsub("^%-", "")
    unit = "ud"
    for _, u in ipairs(emt.UNITS) do
      if text_at_least(mag, int(u.ns)) then unit = u.symbol break end
    end
  end
  if unit == "\194\181d" then unit = "ud" end
  if not names[unit] then error('unit must be "auto", "d", "dd", "cd", "md" or "ud"', 2) end
  precision = check_precision(precision, 0, 0)
  local text = emt.format_duration(ns, unit, precision)
  local num = text:sub(1, -#unit - 1)
  local pair = names[unit]
  return num .. " " .. ((num == "1" or num == "-1") and pair[1] or pair[2])
end

--- The strict inverse of emt.duration_words, for both styles: "2 centi", "1 deciday",
-- "0.5 days" -> the nanoseconds as emt.parse_duration returns them (an exact decimal
-- string, then a number or nil). A singular name needs the number 1 or -1 and a plural
-- name must not have it; exact lower case and a single space. nil, message otherwise.
function emt.parse_duration_words(s)
  local bad = "not an Earth Metric Time duration in words"
  if type(s) ~= "string" then return nil, bad end
  local num, word = s:match("^(%-?[0-9]+%.?[0-9]*) ([a-z]+)$")
  local entry = word and DW_WORDS[word]
  if not entry then return nil, bad end
  local one = num == "1" or num == "-1"
  if entry[2] == "one" and not one then return nil, "singular unit name needs the number 1" end
  if entry[2] == "many" and one then return nil, "plural unit name with the number 1" end
  return emt.parse_duration(num .. entry[1])
end

return emt
