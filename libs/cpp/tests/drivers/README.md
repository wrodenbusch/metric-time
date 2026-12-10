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

The protocol, one tab-separated request per line, one answer per line, `ERR` for any error:

```
format <form> <precision> <unix_ns>     parse <string>          parseurl <string>
time <string>                           fields <unix_ns>        duration <d|md|ud> <precision> <ns>
parseduration <string>                  spoken <millidays>      plusyears <unix_ns> <years> <clamp|error>
```
