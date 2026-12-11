// emt: converts between Unix nanoseconds and Earth Metric Time.
//
//   emt now [-p N] [-form F]             the current stamp
//   emt format [-p N] [-form F] UNIX_NS  format an instant (any size of integer)
//   emt parse STRING                     stamp, restricted or MJD form -> Unix nanoseconds
//   emt time STRING                      a time alone ("534emt") -> nanoseconds of the day
//   emt fields UNIX_NS                   every field, one per line (0-based fields, then
//                                        the 1-based display labels)
//   emt words [-style S] UNIX_NS         the day in words; S: day, quarter (default), season,
//                                        year, week, display, moon
//   emt readwords STRING                 a date in words -> "WEEK_YEAR DAY" (day from 0)
//   emt batch                            one tab-separated request per line on stdin
//
// Forms: stamp, date, restricted, url, short, time, clock, mjd.
#include <emt/emt.hpp>

#include <charconv>
#include <cstdio>
#include <iostream>
#include <string>
#include <string_view>
#include <vector>

namespace {

struct usage_error {};

emt::form form_named(std::string_view name) {
    if (name == "stamp") return emt::form::stamp;
    if (name == "date") return emt::form::date;
    if (name == "restricted") return emt::form::restricted;
    if (name == "url") return emt::form::url;
    if (name == "short") return emt::form::short_stamp;
    if (name == "time") return emt::form::time;
    if (name == "clock") return emt::form::clock;
    if (name == "mjd") return emt::form::mjd;
    throw usage_error{};
}

emt::unit unit_named(std::string_view symbol) {
    for (const emt::unit_info& i : emt::units)
        if (i.symbol == symbol) return i.unit;
    throw usage_error{};
}

emt::words_style style_named(std::string_view name) {
    if (name == "day") return emt::words_style::day;
    if (name == "quarter") return emt::words_style::quarter;
    if (name == "season") return emt::words_style::season;
    if (name == "year") return emt::words_style::year;
    if (name == "week") return emt::words_style::week;
    if (name == "display") return emt::words_style::display;
    if (name == "moon") return emt::words_style::moon;
    throw usage_error{};
}

template <class Int>
Int integer(std::string_view s) {
    Int v{};
    const auto r = std::from_chars(s.data(), s.data() + s.size(), v);
    if (s.empty() || r.ec != std::errc{} || r.ptr != s.data() + s.size()) throw usage_error{};
    return v;
}

std::vector<std::string_view> split_tabs(std::string_view line) {
    std::vector<std::string_view> parts;
    for (;;) {
        const std::size_t tab = line.find('\t');
        parts.push_back(line.substr(0, tab));
        if (tab == std::string_view::npos) return parts;
        line.remove_prefix(tab + 1);
    }
}

// One line of the batch protocol, which the Go, Rust and C++ tools share so that they
// can be tested against each other.
std::string request(std::string_view line) {
    const std::vector<std::string_view> p = split_tabs(line);
    if (p[0] == "format" && p.size() == 4)
        return emt::instant::from_unix_ns_string(p[3]).format(form_named(p[1]), integer<int>(p[2]));
    if (p[0] == "parse" && p.size() == 2) return emt::parse(p[1]).unix_ns_string();
    if (p[0] == "parseurl" && p.size() == 2) return emt::parse_url(p[1]).unix_ns_string();
    if (p[0] == "time" && p.size() == 2) return std::to_string(emt::parse_time(p[1]));
    if (p[0] == "fields" && p.size() == 2) {
        const emt::fields f = emt::instant::from_unix_ns_string(p[1]).fields();
        return std::to_string(f.week_year) + ' ' + std::to_string(f.day) + ' ' + std::to_string(f.ns_of_day) +
               ' ' + std::to_string(f.weekday) + ' ' + std::to_string(f.week) + ' ' + std::to_string(f.quarter) +
               ' ' + (f.leap_week ? '1' : '0') + ' ' + (f.long_year ? '1' : '0') + ' ' + std::to_string(f.mjd_day);
    }
    if (p[0] == "duration" && p.size() == 4) {
        const emt::unit u = unit_named(p[1]);
        return emt::format_duration(std::chrono::nanoseconds(integer<std::int64_t>(p[3])), u, integer<int>(p[2]));
    }
    if (p[0] == "parseduration" && p.size() == 2) return std::to_string(emt::parse_duration(p[1]).count());
    if (p[0] == "spoken" && p.size() == 2) return emt::spoken(integer<int>(p[1]));
    if (p[0] == "plusyears" && p.size() == 4) {
        const emt::overflow mode = p[3] == "clamp" ? emt::overflow::clamp
                                   : p[3] == "error" ? emt::overflow::error : throw usage_error{};
        return emt::instant::from_unix_ns_string(p[1]).plus_years(integer<std::int32_t>(p[2]), mode).unix_ns_string();
    }
    if (p[0] == "yearinfo" && p.size() == 2) {
        const std::int64_t y = integer<std::int64_t>(p[1]);
        return std::to_string(emt::year_start(y)) + ' ' + std::to_string(emt::year_length(y));
    }
    if (p[0] == "fromfields" && p.size() == 4)
        return emt::instant::from_week_year_day(integer<std::int64_t>(p[1]), integer<int>(p[2]),
                                                integer<std::int64_t>(p[3]))
            .unix_ns_string();
    if (p[0] == "native" && p.size() == 2) {
        // Round trip through the main platform adapter, std::chrono::system_clock::time_point.
        const auto tp = emt::instant::from_unix_ns_string(p[1]).to_time_point();
        return emt::instant::from_time_point(tp).stamp(18);
    }
    throw usage_error{};
}

int run(const std::vector<std::string>& args) {
    if (args.empty()) throw usage_error{};
    int precision = -1;
    std::string form_name = "stamp";
    std::string style_name = "quarter";
    std::vector<std::string> rest;
    for (std::size_t k = 1; k < args.size(); ++k) {
        if ((args[k] == "-p" || args[k] == "--p") && k + 1 < args.size()) {
            precision = integer<int>(args[++k]);
            if (precision < 0) throw usage_error{};
        } else if ((args[k] == "-form" || args[k] == "--form") && k + 1 < args.size()) {
            form_name = args[++k];
        } else if ((args[k] == "-style" || args[k] == "--style") && k + 1 < args.size()) {
            style_name = args[++k];
        } else {
            rest.push_back(args[k]);
        }
    }
    if (precision < 0) precision = (form_name == "time" || form_name == "clock" || form_name == "short") ? 3 : 5;
    const std::string& cmd = args[0];
    if (cmd == "now" && rest.empty()) {
        std::cout << emt::instant::now().format(form_named(form_name), precision) << '\n';
    } else if (cmd == "format" && rest.size() == 1) {
        std::cout << emt::instant::from_unix_ns_string(rest[0]).format(form_named(form_name), precision) << '\n';
    } else if (cmd == "parse" && rest.size() == 1) {
        std::cout << emt::parse(rest[0]).unix_ns_string() << '\n';
    } else if (cmd == "time" && rest.size() == 1) {
        std::cout << emt::parse_time(rest[0]) << '\n';
    } else if (cmd == "fields" && rest.size() == 1) {
        const emt::instant i = emt::instant::from_unix_ns_string(rest[0]);
        const emt::fields f = i.fields();
        const emt::labels l = i.labels();
        const auto opt = [](const std::optional<int>& v) { return v ? std::to_string(*v) : std::string("none"); };
        std::cout << "week_year=" << f.week_year << "\nday=" << f.day << "\nns_of_day=" << f.ns_of_day
                  << "\nweekday=" << f.weekday << "\nweek=" << f.week << "\nquarter=" << f.quarter
                  << "\nleap_week=" << (f.leap_week ? "true" : "false")
                  << "\nlong_year=" << (f.long_year ? "true" : "false") << "\nmjd_day=" << f.mjd_day
                  << "\niso_week=" << l.iso_week << "\niso_weekday=" << l.iso_weekday
                  << "\nquarter_number=" << opt(l.quarter_number) << "\nweek_of_quarter=" << opt(l.week_of_quarter)
                  << "\nweekday_name=" << l.weekday_name << "\nmoon=" << opt(l.moon)
                  << "\nday_of_moon=" << opt(l.day_of_moon) << "\ndisplay=" << i.words(emt::words_style::display) << '\n';
    } else if (cmd == "words" && rest.size() == 1) {
        std::cout << emt::instant::from_unix_ns_string(rest[0]).words(style_named(style_name)) << '\n';
    } else if (cmd == "readwords" && rest.size() == 1) {
        const emt::calendar_day d = emt::parse_words(rest[0]);
        std::cout << d.week_year << ' ' << d.day << '\n';
    } else if (cmd == "batch" && rest.empty()) {
        std::ios::sync_with_stdio(false);
        std::string line;
        while (std::getline(std::cin, line)) {
            try {
                std::cout << request(line) << '\n';
            } catch (const emt::error&) {
                std::cout << "ERR\n";
            } catch (const usage_error&) {
                std::cout << "ERR\n";
            }
        }
    } else {
        throw usage_error{};
    }
    return 0;
}

}  // namespace

int main(int argc, char** argv) {
    try {
        return run(std::vector<std::string>(argv + 1, argv + argc));
    } catch (const usage_error&) {
        std::fputs("usage: emt now|format|parse|time|fields|words|readwords|batch [-p N] [-form F] [-style S] [ARG]\n", stderr);
        return 2;
    } catch (const emt::error& e) {
        std::fprintf(stderr, "%s\n", e.what());
        return 1;
    }
}
