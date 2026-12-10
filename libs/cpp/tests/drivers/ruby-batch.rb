# Batch-protocol driver (see PROTOCOL.md) for libs/ruby. Calls only the public API.
$LOAD_PATH.unshift File.expand_path("../../../ruby/lib", __dir__)
require "earthmetrictime"
E = EarthMetricTime
I = E::Instant

def int(s)
  raise ArgumentError unless s =~ /\A-?[0-9]+\z/
  Integer(s, 10)
end

def answer(f)
  case f[0]
  when "format"
    _, form, p, ns = f
    t = I.from_unix_ns(int(ns)); p = int(p)
    case form
    when "stamp" then t.stamp(p)
    when "date" then t.date
    when "restricted" then t.restricted(p)
    when "url" then t.url(p)
    when "short" then t.short(p)
    when "time" then t.time(p)
    when "clock" then t.clock(p)
    when "mjd" then t.mjd(p)
    else "ERR"
    end
  when "parse" then E.parse(f[1]).unix_ns.to_s
  when "parseurl" then E.parse_url(f[1]).unix_ns.to_s
  when "time" then E.parse_time(f[1]).to_s
  when "fields"
    t = I.from_unix_ns(int(f[1]))
    [t.week_year, t.day, t.ns_of_day, t.weekday, t.week, t.quarter,
     t.leap_week? ? 1 : 0, t.long_year? ? 1 : 0, t.mjd_day].join(" ")
  when "duration" then E::Duration.ns(int(f[3])).format(f[1].to_sym, int(f[2]))
  when "parseduration"
    ns = E::Duration.parse_ns(f[1].dup.force_encoding("UTF-8"))
    ns >= -(2**63) && ns < 2**63 ? ns.to_s : "ERR"
  when "spoken" then E.spoken(int(f[1]))
  when "plusyears"
    mode = { "clamp" => :clamp, "error" => :raise }.fetch(f[3])
    I.from_unix_ns(int(f[1])).plus_years(int(f[2]), overflow: mode).unix_ns.to_s
  when "yearinfo"
    y = int(f[1]); "#{E.year_start(y)} #{E.year_length(y)}"
  when "fromfields" then I.from_fields(int(f[1]), int(f[2]), int(f[3])).unix_ns.to_s
  when "native" then E.at(I.from_unix_ns(int(f[1])).to_time).stamp(18)  # through Ruby's Time
  else "ERR"
  end
end

$stdout.binmode
$stdin.binmode
out = []
$stdin.each_line do |line|
  f = line.chomp("\n").force_encoding("UTF-8").split("\t", -1)
  out << begin
    answer(f).to_s
  rescue StandardError
    "ERR"
  end
end
$stdout.write(out.join("\n") + (out.empty? ? "" : "\n"))
