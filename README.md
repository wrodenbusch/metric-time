# Earth Metric Time

One clock and one calendar for the whole Earth, written in plain decimal numbers.

    2026@346.534     year 2026, day 346, 53.4% of the day elapsed — everywhere at once
    534emt           the time of day alone

- The **time** is the fraction of the UTC day that has elapsed. No hours, minutes, AM/PM, time zones or daylight saving.
- The **date** is a year and a day number. The year is the ISO 8601 week-numbering year (364 or 371 days, always
  starting on a Monday), so the day number alone gives the weekday, the week, the quarter and the
  optional four-week moon. Durations are written in days and decimal parts of a day: `2cd` is "2 centi", about half an hour.
- It is an exact conversion of ordinary UTC time, built only from existing international standards.

`SPEC.md` is the specification, `reference/` the reference implementation, `vectors/` the shared test suite,
`libs/` the libraries for each language, `apps/` the phone, watch and widget apps, `os/` the operating-system
integrations, and `research/` the history and the adversarial review the design was tested against.

<!-- conformance:begin -->
## Conformance

[![conformance](https://github.com/wrodenbusch/metric-time/actions/workflows/conformance.yml/badge.svg)](https://github.com/wrodenbusch/metric-time/actions/workflows/conformance.yml)

Every push runs each library's own test suite against `vectors/vectors.json` on GitHub's hosted
runners, and regenerates the vectors from the reference implementation to check that the
committed file is what the reference produces. A change inside one library runs that library; a
change to `SPEC.md`, `reference/` or `vectors/` runs all of them.

This table is generated from `.github/workflows/conformance.yml` and says what is **run**, not
what passes: the badge shows the latest result. "not run" means nobody has tried that
combination here. `apps/apple` is not built by this workflow at all.

| Library | Linux | Windows | macOS |
|---|---|---|---|
| Python (`libs/python`) | Python 3.12; Python 3.14; Python 3.9 | Python 3.12 | Python 3.12 |
| JavaScript / TypeScript (`libs/js`) | Node 18; Node 20; Node 22 | Node 22 | Node 22 |
| Browser extension (`apps/browser-extension`) | Chromium (tests), Firefox (lint and install only) | not run | not run |
| Go (`libs/go`) | Go 1.22 (with PostgreSQL adapter tests); Go stable (with PostgreSQL adapter tests) | Go stable | Go stable |
| Rust (`libs/rust`) | stable (all features, sqlx/diesel database tests, WebAssembly build) | stable (default and no-default features) | stable (default and no-default features) |
| C++ (`libs/cpp`) | GCC (with the date, Abseil, Boost and Qt adapters) | MSVC | Apple Clang |
| .NET (`libs/dotnet`) | .NET 8 | .NET 8; .NET Framework 4.8 (vectors only, through the netstandard2.0 build) | .NET 8 |
| Java (`libs/java`) | JDK 8; JDK 17; JDK 21 | JDK 17 | JDK 17 |
| Ruby (`libs/ruby`) | Ruby 3.3 | Ruby 3.3 | Ruby 3.3 |
| PHP (`libs/php`) | PHP 8.1; PHP 8.4 | PHP 8.4 | PHP 8.4 |
| Perl (`libs/perl`) | system perl | Strawberry Perl (adapter tests allowed to fail) | system perl |
| Dart (`libs/dart`) | stable | stable | stable |
| R (`libs/r`) | release | release | release |
| Julia (`libs/julia`) | Julia 1 | Julia 1 | Julia 1 |
| Elixir (`libs/elixir`) | 1.18 / OTP 27 (with Ecto/PostgreSQL tests) | 1.18 / OTP 27 | Homebrew's Elixir |
| Swift (`libs/swift`) | 6.x | not run | 6.x |
| SQL (`libs/sql`) | PostgreSQL 17 and 14, MySQL 8.0, MariaDB 11.4, SQL Server 2022, SQLite | not run | not run |
| C (`libs/c`) | GCC | MSVC (CMake build only) | Apple Clang |
| Kotlin (`libs/kotlin`) | JDK 21 | JDK 21 | JDK 21 |
| Lua (`libs/lua`) | 5.4, 5.3, 5.1, LuaJIT | not run | Homebrew's Lua and LuaJIT |
| Haskell (`libs/haskell`) | GHC 9.14 | GHC 9.14 | GHC 9.14 |
| Zig (`libs/zig`) | 0.17.1 | 0.17.1 | 0.17.1 |
| Flutter (`libs/flutter`) | Flutter 3.44 (widget and golden tests, headless) | not run | not run |
| Scala (`libs/scala`) | Scala 3.3, JDK 17 | Scala 3.3, JDK 17 | Scala 3.3, JDK 17 |
| Clojure (`libs/clojure`) | Clojure 1.12, JDK 21 | Clojure 1.12, JDK 21 | Clojure 1.12, JDK 21 |
| Spreadsheets (LibreOffice Calc; Excel untested) (`libs/spreadsheets`) | LibreOffice Calc | not run | not run |
<!-- conformance:end -->

Website: https://earthmetrictime.org (the old .com address redirects there). Package namespaces use the
reverse domain `org.earthmetrictime`; Go modules live at `earthmetrictime.org/go/emt`. Registry namespace
checks (Maven Central, Clojars, pub.dev verified publisher) need a DNS TXT record on earthmetrictime.org.
After merging older branches, run `python3 tools/move-to-org.py` again; it is idempotent.

Status: first draft, built in one pass. Each directory has a `STATUS.md` saying what has and has not been tested.

## Licence

Everything in this repository — the specification, the reference implementation, the test vectors, the
libraries, apps and tools — is licensed under either of

- the MIT licence ([LICENSE-MIT](LICENSE-MIT)), or
- the Apache License, Version 2.0 ([LICENSE-APACHE](LICENSE-APACHE)),

at your option. Contributions are accepted under the same terms.

