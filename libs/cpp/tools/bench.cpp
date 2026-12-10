// A small timing loop (no benchmarking framework). Build with -O2 and run.
#include <emt/emt.hpp>

#include <chrono>
#include <cstdio>

namespace {

template <class F>
void time_it(const char* name, int iterations, F&& f) {
    const auto start = std::chrono::steady_clock::now();
    std::int64_t sink = 0;
    for (int k = 0; k < iterations; ++k) sink += f(k);
    const auto elapsed = std::chrono::duration_cast<std::chrono::nanoseconds>(std::chrono::steady_clock::now() - start);
    std::printf("%-28s %8.1f ns/op   (checksum %lld)\n", name,
                static_cast<double>(elapsed.count()) / iterations, static_cast<long long>(sink));
}

}  // namespace

int main() {
    const emt::instant t = emt::parse("2026@346.534");
    const int n = 5'000'000;
    time_it("fields", n, [&](int k) { return t.plus_days(k % 100'000).fields().day; });
    time_it("stamp(5)", n, [&](int k) {
        return static_cast<std::int64_t>((t + std::chrono::nanoseconds(k)).stamp().size());
    });
    time_it("try_parse", n, [&](int k) {
        const char* text = (k & 1) ? "2026@346.53412" : "2026@346.53413";
        return emt::try_parse(text)->ns_of_day() & 1;
    });
    return 0;
}
