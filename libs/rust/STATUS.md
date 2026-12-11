# Status — Rust crate `earthmetrictime` (`libs/rust`)

The crate implements SPEC draft 7 and passes every one of the 26 sections of the shared vectors
(spec_version `1.0-draft7`) in full, including the new deciday and centiday units (`dd`, `cd`),
durations in words ("2 centi", "2 centidays"), and four-week moons ("moon 13, day 11, 2026"), as well
as draft 6's 1-based labels, dates in words and recurrences. It agrees with `reference/emt_ref.py` on
1,248,737 random requests for the draft-7 functions and 1,025,252 for the draft-6 ones.
`cargo publish --dry-run` passes and the test suite also passes when run from the packaged `.crate`.
It is not yet published to crates.io.

Everything below was run on 2026-12-11 (draft 7; draft 6 rows on 2026-12-10) on Linux x86-64 in containers from the official `rust:1`
image (rustc 1.100.1) with `clippy`, `rustfmt`, `wasm32-unknown-unknown` and
`thumbv7em-none-eabihf` added, plus `rust:1.63-slim` and `rust:1.70-slim` for the minimum version.

## Verified

| What | How | Result |
|---|---|---|
| Formatting, lints | `cargo fmt --check`; `cargo clippy --all-targets -- -D warnings` with `--all-features`, `--no-default-features` and default features | clean |
| Shared vectors | `cargo test` with `--all-features`, `--no-default-features` and default features; `tests/vectors.rs` reads `tests/data/vectors.json`, a symlink to the repository's `vectors/vectors.json`, and checks the row count of every section so a truncated file cannot pass | All pass in all three configurations: **6576 of 6576 instants field-for-field, 0 skipped** (now also checking the 1-based labels against the 0-based fields), 29 `parse_ok`, 41 `parse_bad`, 3 `parse_url_ok`, 9 `time_ok`, 17 `time_bad`, 863 `years`, 9 `plus_years`, 9 `durations`, 407 `roundtrip`, 27 `duration_ok`, 26 `duration_bad`, 200 `duration_roundtrip`, 1000 `spoken`. **Draft 6:** all 377 `words` rows (labels, all six styles, and `parse_words` of every style but `Display`, plus "Autumn" for every "Fall" row), all 17 `words_bad` rejected, 60 `recur_quarter`, 25 `recur_year`, 60 `next_quarterly`. **Draft 7:** 5 `units` (the `DAY`…`MICRODAY` constants, `Duration` constants and `Unit` symbols), 52 `duration_units` (formatting at 0/3/13 `dd` and 0/2/12 `cd` digits and parsing back), 50 `duration_words` rows in all 14 unit/style/precision columns (each also read back), 19 `duration_words_ok`, all 24 `duration_words_bad` rejected, 377 `moons` (labels, `Moon` style, reading back), all 14 `moons_bad` rejected; `SPEC_VERSION` equals the file's `spec_version`. |
| Draft-7 differential fuzz | `emt batch` requests `durationwords` (every unit including auto, both styles, precision 0–19), `parsedurationwords` (valid and mutated), `duration`/`parseduration` in all five units, and moon `words`/`parsewords`, against `reference/emt_ref.py`, seeds 1–3 | **1,248,737 requests, 0 mismatches**, counting as agreement the inputs whose value lies beyond `i128` nanoseconds, which the reference accepts and this crate rejects with `Error::Range` (a deliberate limit, below) |
| Draft-6 differential fuzz | the `emt batch` requests `words`, `parsewords`, `nthquarter`, `nthyear`, `nextquarterly` against `reference/emt_ref.py`, seeds 1–3: random week-years out to ±999,999,999 and just beyond, every style, valid and mutated strings in words, in- and out-of-range recurrence arguments, instants out to ±10^20 ns | **1,025,252 requests, 0 mismatches** |
| Packaged crate | `cargo publish --dry-run` (22 files, 4.1 MiB, 494 KiB compressed); then the `.crate` extracted to a directory with no repository around it and `cargo test --all-features` and `--no-default-features` run there | dry run passes; every test passes from the package (31 integration tests, 26 doc-tests) |
| Properties | same runs | 200,000 random instants × random precision 0–18 against the reference's formulas in `u128`; 300,000 duration formats; 400,000 mutated strings against an independent recogniser of the grammar (no panics, same accept/reject). |
| Doc examples | same runs | 26 doc-tests with all features (25 without `serde`), including the three README examples and two `compile_fail` tests proving `Form` and `Unit` are `#[non_exhaustive]`. |
| Docs | `RUSTDOCFLAGS="-D warnings" cargo doc --all-features --no-deps` | clean |
| `no_std` | `cargo build --no-default-features --target thumbv7em-none-eabihf`, also with `--features serde,chrono,time,jiff` | builds for a target with no `std` |
| Minimum Rust version | a separate crate depending on the packaged crate, with default features and with `default-features = false`, built and run (calling the draft-6 functions) in `rust:1.63-slim` and `rust:1.70-slim` | builds and runs on both |
| `SystemTime`, `chrono`, `time`, `jiff`, `serde` | `--all-features` | all 6576 instants round-trip through `SystemTime`, `chrono` and serde; `time` 6384 (192 outside its ±9999 years skipped) and `jiff` 6381 (195 skipped); week-year, ISO week and weekday agree with each crate's own ISO-week functions. |
| `sqlx` 0.9 and `diesel` 2 against a real database (2026-12-10; the database code is unchanged in draft 7) | `cargo test` in `dbtests/` with `EMT_TEST_DATABASE_URL` pointing at **PostgreSQL 17** in a throwaway container on an internal network, removed afterwards | sqlx/PostgreSQL and diesel/PostgreSQL: 6572 of 6576 vector instants stored and read back to the microsecond (the other 4 are before 4713 BC and are checked to be rejected); 5297 exact through `BIGINT`; PostgreSQL's own ISO week agrees on the 6401 rows with week-year ≥ 1. sqlx/SQLite: all 6576 exact as text timestamps. |
| `emt` binary | `cargo build --release --features cli`; `emt fields`, `emt words` (now with the moon line), `emt parsewords` run by hand; the batch mode by the fuzz above | works |
| WebAssembly build | see `wasm/STATUS.md` in the repository | passes the same vectors under Node |

Timing (`cargo run --release --example bench`, measured before draft 6, shared machine, indicative
only): `fields` 52 ns, `stamp(5)` 110 ns without allocation, `to_string` 158 ns, `parse` 41 ns.

## Not verified

- **Minimum Rust version for this repository itself.** `rust-version = "1.63"` holds for the crate
  used as a dependency with default features or none. Building a checkout of this repository on 1.63
  or 1.70 fails, because cargo resolves every optional dependency of a root package and sqlx 0.9's
  dependency graph needs a newer cargo. The serde, chrono, time, jiff and database features need
  whatever those crates need. The exact minimum for developing the crate was not determined.
- Database features: sqlx 0.8 and earlier are not supported (0.9 changed `Encode`); the features are
  named `sqlx09-postgres` / `sqlx09-sqlite` so that a later sqlx can be added without breaking them.
  The user must enable a sqlx runtime feature. MySQL and diesel with SQLite are not implemented.
  With sqlx, binding an `Emt` into a `TIMESTAMP` (no time zone) column relies on the session time zone
  being UTC; reading is always UTC.
- The `no_std` build was compiled for `thumbv7em-none-eabihf` but never run on a device.
- Coverage-guided fuzzing (`cargo fuzz`) was not run: it needs a nightly toolchain.
- Not run on Windows or macOS.
- `cargo audit` / `cargo deny` were not run.
- Dates in words are English only, as the spec requires for this version.

## Deliberate limits (differences from the unbounded reference)

- Week-years are limited to −999,999,999…999,999,999; beyond that parsing (including `parse_words`)
  returns `Error::Range`.
- Durations are `i128` nanoseconds (about ±5.4 × 10^24 years); `Duration::parse` and
  `Duration::parse_words` return `Error::Range` beyond that.
- Formatting precision is limited to 0–18 fraction digits. `Display` with a larger precision
  (`format!("{t:.19}")`) panics, as documented; `Emt::format` returns `Error::Precision`.

## Licence

MIT OR Apache-2.0, at the user's option. `LICENSE-MIT` and `LICENSE-APACHE` are in this directory and
ship inside the published package; the manifest says `license = "MIT OR Apache-2.0"`.

## Before publishing (owner)

- `cargo login` with a crates.io token, then `cargo publish` from `libs/rust` (the dry run passes).
- Confirm that `https://github.com/wrodenbusch/metric-time` is public and that its default branch is
  `main`: the README's absolute links and the `repository` field point there.
