// The example from the README, compiled and run as a downstream project.
#include <emt/emt.hpp>
#include <iostream>

int main() {
    const emt::instant t = emt::parse("2026@346.534");  // strict; throws emt::error
    std::cout << t.stamp(3) << "  " << t.time() << "  " << t.words(emt::words_style::display) << '\n';
    std::cout << t.words() << "  week-year " << t.week_year() << " day " << t.day() << '\n';
    std::cout << (t + emt::days(200000)).stamp(3) << "  " << emt::instant::now() << '\n';
    const bool ok = t.stamp(3) == "2026@346.534" && t.time() == "534emt" &&
                    t.words(emt::words_style::display) == "Thursday \xC2\xB7 week 50 \xC2\xB7 Q4" &&
                    t.words() == "the 11th Thursday of Q4 2026" && t.week_year() == 2026 && t.day() == 346 &&
                    (t + emt::days(200000)).stamp(3) == "2574@188.534" &&
                    // Draft 7 examples from the README.
                    t.words(emt::words_style::moon) == "moon 13, day 11, 2026" && *t.moon() == 13 &&
                    emt::parse_duration("2cd") == 2 * emt::CENTIDAY &&
                    emt::format_duration(std::chrono::minutes(30), emt::unit::cd, 2) == "2.08cd" &&
                    emt::duration_words(std::chrono::minutes(30)) == "2 centi" &&
                    emt::duration_words(std::chrono::minutes(30), emt::unit::cd, emt::duration_style::formal) ==
                        "2 centidays" &&
                    emt::parse_duration_words("1 deci") == emt::DECIDAY;
    return ok ? 0 : 1;
}
