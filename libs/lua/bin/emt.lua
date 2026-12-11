#!/usr/bin/env lua
-- emt: converts between Unix nanoseconds and Earth Metric Time.
--
--   lua bin/emt.lua now|format|parse|time|batch [-p N] [-form F] [ARG]     (run from libs/lua)
--
-- Forms: stamp, date, restricted, url, short, time, clock, mjd, and in words: words
-- ("the 11th Thursday of Q4 2026"), display ("Thursday · week 50 · Q4"), moon ("moon 13, day 11, 2026"). `batch` answers the
-- tab-separated protocol shared by every language's tool, one request per line.
local dir = arg[0]:match("^(.*)[/\\]bin[/\\][^/\\]*$") or "."
package.path = dir .. "/?.lua;" .. package.path
local emt = require("emt")

local function integer(s)
  if not (s:match("^%-?%d+$")) then error("not an integer") end
  return s
end
local function small(s) return tonumber(integer(s)) end
local function must(value, err)
  if value == nil then error(err or "error") end
  return value
end

local FORMS = { stamp = "stamp", restricted = "restricted", url = "url", short = "short", time = "time",
  clock = "clock", mjd = "mjd" }
local function fmt(t, form, p)
  if form == "date" then return t:date() end
  if form == "words" then return t:words("quarter") end
  if form == "display" then return t:words("display") end
  if form == "moon" then return t:words("moon") end
  local method = must(FORMS[form], "unknown form")
  return t[method](t, p)
end

local INT64_MAX = "9223372036854775807"
local function fits_int64(text)
  local mag = text:gsub("^-", "")
  return #mag < 19 or (#mag == 19 and (mag <= INT64_MAX or text == "-9223372036854775808"))
end

local function request(line)
  local p = {}
  for field in (line .. "\t"):gmatch("(.-)\t") do p[#p + 1] = field end
  local op = p[1]
  if op == "format" and #p == 4 then
    return fmt(must(emt.from_unix_ns(integer(p[4]))), p[2], small(p[3]))
  elseif op == "parse" and #p == 2 then
    return must(emt.parse(p[2])):unix_ns()
  elseif op == "parseurl" and #p == 2 then
    return must(emt.parse_url(p[2])):unix_ns()
  elseif op == "time" and #p == 2 then
    return string.format("%.0f", must(emt.parse_time(p[2])))
  elseif op == "fields" and #p == 2 then
    local f = must(emt.from_unix_ns(integer(p[2]))):fields()
    return string.format("%.0f %.0f %.0f %.0f %.0f %.0f %d %d %.0f", f.week_year, f.day, f.ns_of_day, f.weekday,
      f.week, f.quarter, f.leap_week and 1 or 0, f.long_year and 1 or 0, f.mjd_day)
  elseif op == "duration" and #p == 4 then
    return emt.format_duration(integer(p[4]):gsub("^%-0$", "0"), p[2], small(p[3]))
  elseif op == "parseduration" and #p == 2 then
    local text = must(emt.parse_duration(p[2]))
    if not fits_int64(text) then error("beyond int64") end -- the shared protocol answers in int64 nanoseconds
    return text
  elseif op == "spoken" and #p == 2 then
    return emt.spoken(small(p[2]))
  elseif op == "yearinfo" and #p == 2 then
    local y = small(p[2])
    return string.format("%.0f %.0f", emt.year_start(y), emt.year_length(y))
  elseif op == "fromfields" and #p == 4 then
    return must(emt.from_fields(small(p[2]), small(p[3]), small(p[4]))):unix_ns()
  elseif op == "plusyears" and #p == 4 and (p[4] == "clamp" or p[4] == "error") then
    return must(must(emt.from_unix_ns(integer(p[2]))):plus_years(small(p[3]), p[4])):unix_ns()
  end
  error("bad request")
end

local precision, form, rest = nil, "stamp", {}
local k = 2
while k <= #arg do
  if (arg[k] == "-p" or arg[k] == "--p") and arg[k + 1] then
    precision = tonumber(arg[k + 1])
    k = k + 1
  elseif (arg[k] == "-form" or arg[k] == "--form") and arg[k + 1] then
    form = arg[k + 1]
    k = k + 1
  else
    rest[#rest + 1] = arg[k]
  end
  k = k + 1
end
precision = precision or ((form == "time" or form == "clock" or form == "short") and 3 or 5)

local cmd = arg[1]
local ok, err = pcall(function()
  if cmd == "now" and #rest == 0 then
    print(fmt(emt.now(), form, precision))
  elseif cmd == "format" and #rest == 1 then
    print(fmt(must(emt.from_unix_ns(integer(rest[1])), "out of range"), form, precision))
  elseif cmd == "parse" and #rest == 1 then
    print(must(emt.parse(rest[1])):unix_ns())
  elseif cmd == "time" and #rest == 1 then
    print(string.format("%.0f", must(emt.parse_time(rest[1]))))
  elseif cmd == "batch" and #rest == 0 then
    local out = {}
    for line in io.lines() do
      local good, answer = pcall(request, line)
      out[#out + 1] = (good and type(answer) == "string") and answer or "ERR"
      if #out >= 4096 then
        io.write(table.concat(out, "\n"), "\n")
        out = {}
      end
    end
    if #out > 0 then io.write(table.concat(out, "\n"), "\n") end
  else
    io.stderr:write("usage: emt.lua now|format|parse|time|batch [-p N] [-form F] [ARG]\n")
    os.exit(2)
  end
end)
if not ok then
  io.stderr:write("emt: " .. tostring(err) .. "\n")
  os.exit(1)
end
