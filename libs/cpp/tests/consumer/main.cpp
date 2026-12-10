// The five-line example from the README, compiled and run as a downstream project.
#include <emt/emt.hpp>
#include <iostream>

int main() {
    const emt::instant t = emt::parse("2026@346.534");
    std::cout << t << "  " << t.stamp(3) << "  " << t.time() << "  week-year " << t.week_year() << " day "
              << t.day() << '\n';
    std::cout << (t + emt::millidays(250)).stamp(3) << "  " << emt::instant::now() << '\n';
    return t.week_year() == 2026 && t.day() == 346 && t.stamp(3) == "2026@346.534" ? 0 : 1;
}
