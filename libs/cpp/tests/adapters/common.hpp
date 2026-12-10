// Shared scaffolding for the adapter tests: loads the shared vectors (path in argv[1])
// and counts checks. Each adapter test is a separate program so that each needs only
// its own library.
#ifndef EMT_TESTS_ADAPTERS_COMMON_HPP
#define EMT_TESTS_ADAPTERS_COMMON_HPP

#include <emt/emt.hpp>

#include "../json_min.hpp"

#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>

namespace adapter_test {

inline long checks = 0, failures = 0;

inline void check_at(bool ok, const char* expr, int line, const std::string& note = {}) {
    ++checks;
    if (ok) return;
    if (++failures <= 20) std::fprintf(stderr, "FAIL line %d: %s %s\n", line, expr, note.c_str());
}

#define CHECK(cond) adapter_test::check_at(static_cast<bool>(cond), #cond, __LINE__)
#define CHECK_NOTE(cond, note) adapter_test::check_at(static_cast<bool>(cond), #cond, __LINE__, (note))

struct row {
    emt::instant t;
    emt::fields f;
    std::string unix_ns;
};

inline std::vector<row> load(int argc, char** argv) {
    if (argc != 2) {
        std::fprintf(stderr, "usage: %s path/to/vectors.json\n", argv[0]);
        std::exit(2);
    }
    std::ifstream in(argv[1], std::ios::binary);
    if (!in) {
        std::fprintf(stderr, "cannot open %s\n", argv[1]);
        std::exit(2);
    }
    std::stringstream buffer;
    buffer << in.rdbuf();
    const json_min::value v = json_min::parse(buffer.str());
    std::vector<row> rows;
    for (const auto& r : v["instants"].array()) {
        const emt::instant t = emt::instant::from_unix_ns_string(r["unix_ns"].str());
        rows.push_back({t, t.fields(), r["unix_ns"].str()});
        // The fields used as expectations below are themselves checked against the file.
        if (rows.back().f.week_year != r["week_year"].integer() || rows.back().f.week != r["week"].integer() ||
            rows.back().f.weekday != r["weekday"].integer()) {
            std::fprintf(stderr, "core library disagrees with the vectors for %s\n", r["unix_ns"].str().c_str());
            std::exit(1);
        }
    }
    if (rows.size() != 6576) {
        std::fprintf(stderr, "expected 6576 instants, file has %zu\n", rows.size());
        std::exit(1);
    }
    return rows;
}

template <class F>
bool throws_range(F&& f) {
    try {
        f();
    } catch (const emt::error& e) {
        return e.code() == emt::errc::range;
    }
    return false;
}

inline int finish(const char* name, long converted, long skipped, const char* why_skipped) {
    std::printf("%s: %ld of 6576 vector instants converted both ways and checked; %ld skipped (%s); %ld checks, %ld failures\n",
                name, converted, skipped, why_skipped, checks, failures);
    return failures == 0 && converted + skipped == 6576 ? 0 : 1;
}

}  // namespace adapter_test

#endif  // EMT_TESTS_ADAPTERS_COMMON_HPP
