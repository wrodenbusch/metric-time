# Drivers for the cross-language check

`../crosscheck.py` sends the same random requests to each tool's `batch` mode and compares every
answer with `reference/emt_ref.py`. A tool is given as `NAME=COMMAND`; `batch` is appended to the
command unless its name ends in `-batch.sh`.

Tools that run natively on the build machine are passed directly, for example
`go=libs/go/build/emt rust=libs/rust/target/release/emt cpp=libs/cpp/build/emt dart=libs/dart/build/emt
zig=libs/zig/zig-out/bin/emt "wasm=node libs/rust/wasm/pkg/emt-batch.mjs"`. The scripts here wrap the languages that need a container:

| Script | Runs | Image |
|---|---|---|
| `r-batch.sh` | `libs/r/inst/bin/emt-batch.R` | local `emt-r-dev:local` (r-base + r-cran-jsonlite, r-cran-bit64, r-cran-roxygen2) |
| `julia-batch.sh` | `libs/julia/bin/emt.jl` | official `julia:1` |
| `elixir-batch.sh` | `EarthMetricTime.CLI` | official `elixir` |
| `lua-batch.sh` | `libs/lua/bin/emt.lua`; interpreter from `$EMT_LUA` | local `emt-lua-dev:local` (debian:stable-slim + lua5.1 lua5.2 lua5.3 lua5.4 luajit) |
| `haskell-batch.sh` | `libs/haskell/build/emt` (build it first, see the script) | official `haskell:9-slim` |
| `python-batch.sh` | `libs/python/src` | none (host python3) |
| `js-batch.sh`, `js-ms-batch.sh` | `libs/js/src` bigint core; the `ms.*` millisecond path (format, fields only) | none (host bun) |
| `website-batch.sh` | the site's `assets/emt.js`, read-only (`$EMT_SITE_JS` overrides the path) | none (host node) |
| `cli-batch.sh` | `os/cli/build/emt` (`make -C os/cli` first; `$EMT_CLI`, `$EMT_JOBS`); a process per request | none |
| `java-batch.sh` | `libs/java/emt` sources plus `java/JavaBatch.java` | official `maven:3-eclipse-temurin-21` |
| `kotlin-batch.sh` | `libs/kotlin` `:emt:jvmJar` plus `kotlin/KotlinBatch.java` | official `gradle:9.9.3-jdk21` |
| `dotnet-batch.sh` | `dotnet-batch/` built against `libs/dotnet` | official `mcr.microsoft.com/dotnet/sdk:8.0` |
| `powershell-batch.sh` | `powershell-batch.ps1` importing `os/windows/EarthMetricTime`; fromfields UNSUPPORTED | official `mcr.microsoft.com/powershell:latest` |
| `ruby-batch.sh` | `ruby-batch.rb` loading `libs/ruby/lib` | official `ruby:3.3` |
| `php-batch.sh` | `php-batch.php` autoloading `libs/php/src` | official `php:8.3-cli` |
| `perl-batch.sh` | `perl-batch.pl` loading `libs/perl/lib` | none (host perl, core modules) |
| `postgres-batch.sh` | `libs/sql/postgres/emt.sql` plus `postgres-batch.sql`, throwaway container | official `postgres:17` (`$EMT_PG_IMAGE`) |
| `mysql-batch.sh` | `libs/sql/mysql/emt.sql` plus `mysql-batch.sql`, throwaway container | official `mysql:8.0`, or `mariadb:11.4` via `$EMT_MYSQL_IMAGE` |
| `c-batch.sh` | `libs/c` compiled with host cc into /tmp; `EMT_C_API=int64` selects the int64 API | none |
| `swift-batch.sh` | `libs/swift` through a throwaway SwiftPM package in /tmp | official `swift:6.1` |

Results: `research/crosscheck-report.md`. Full protocol: `PROTOCOL.md`. In short, one tab-separated request per line, one answer per line, `ERR` for any error:

```
format <form> <precision> <unix_ns>     parse <string>          parseurl <string>
time <string>                           fields <unix_ns>        duration <d|md|ud> <precision> <ns>
parseduration <string>                  spoken <millidays>      plusyears <unix_ns> <years> <clamp|error>
```
