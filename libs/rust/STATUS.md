# Status — Rust crate (`libs/rust`)

Everything below was run on Linux x86-64 in a container built from the official `rust:1` Docker image
(rustc 1.100.1) with `clippy`, `rustfmt` and the `thumbv7em-none-eabihf` target added. Dependency
versions resolved in `Cargo.lock`: serde 1.0.230, chrono 0.4.45, time 0.3.55, jiff 1.1.1.

## Verified

| What | How | Result |
|---|---|---|
| Formatting | `cargo fmt --check` | clean |
| Lints | `cargo clippy --all-targets -- -D warnings` with `--all-features`, `--no-default-features` and default features | clean |
| Shared vectors, read from `../../vectors/vectors.json` | `cargo test` with `--all-features`, `--no-default-features` and default features | **6576 of 6576 instants pass field-for-field, 0 skipped**, in all three configurations. All 29 `parse_ok`, 41 `parse_bad`, 3 `parse_url_ok`, 9 `time_ok`, 17 `time_bad`, 863 `years`, 9 `plus_years`, 9 `durations` and 407 `roundtrip` rows (SPEC draft 2: parsing returns the earliest nanosecond in the named interval) pass. Draft 3 duration parsing: 17 of 17 `duration_ok` pass and all 20 `duration_bad` are rejected. Draft 4 spoken form (`spoken(534)` / `t.spoken()`): all 1000 `spoken` rows pass. Draft 5 duration rule (parsing returns the smallest magnitude inside the named interval, so format(parse(s)) == s and 14 digits of a day are exact): all 200 `duration_roundtrip` rows pass; a final combined cross-check of all ten implementations gave 164,048 answers each identical to the reference. |
| Properties | same runs | 200,000 random instants × random precision 0–18 against the reference's formulas in `u128`; 300,000 duration formats against the reference formula; 400,000 mutated strings checked against an independent recogniser of the grammar (no panics, same accept/reject). |
| `no_std` | `cargo build --no-default-features --target thumbv7em-none-eabihf`, also with `--features serde,chrono,time,jiff` | builds for a target with no `std` |
| `SystemTime` | `--all-features` and default | all 6576 vector instants round-trip (Linux). |
| `chrono` | `--all-features` | 6576 of 6576 round-trip; week-year, ISO week and weekday agree with chrono's own `iso_week()`. |
| `time` | `--all-features` | 6384 round-trip and agree with `to_iso_week_date()`; **192 skipped** (outside the crate's ±9999 years). |
| `jiff` | `--all-features` | 6381 round-trip and agree with `iso_week_date()`; **195 skipped** (outside jiff's range). |
| `sqlx` 0.9.1 and `diesel` 2.4.1 against a real database | `cargo test` in `dbtests/` with `EMT_TEST_DATABASE_URL` pointing at **PostgreSQL 17** in a throwaway container (private network, no published port, removed afterwards) | sqlx/PostgreSQL and diesel/PostgreSQL: **6572 of 6576 vector instants** stored in `TIMESTAMPTZ` and `TIMESTAMP` and read back to the microsecond (floored); the other 4 are before 4713 BC and are checked to be rejected by the server; 5297 exact through `BIGINT`; with sqlx, PostgreSQL's own `IYYY IW ID` agrees on the 6401 rows with week-year ≥ 1, and NULL and arrays work. sqlx/SQLite (in-memory): all 6576 exact to the nanosecond as text timestamps. |
| `serde` | `--all-features` | JSON round trip; all 6576 instants round-trip exactly as 18-digit stamp strings and through `serde::unix_nanos`. |
| Doc examples | same runs | 10 doc-tests (9 without `serde`), including the README example, which is compiled and run. |
| Docs | `RUSTDOCFLAGS="-D warnings" cargo doc --all-features --no-deps` | clean |
| `emt` binary | `cargo build --release --features cli`, run by hand and by the cross-check | works |
| Cross-language | `python3 libs/cpp/tests/crosscheck.py` (seeds 1 and 2, 300,000 cases each) | 493,199 + 493,487 answers identical to `reference/emt_ref.py`; stamps formatted by the Go tool parse identically in Rust, and Rust's in C++. |

Timing (`cargo run --release --example bench`, shared machine, indicative only): `fields` 52 ns,
`stamp(5)` 110 ns without allocation, `to_string` 158 ns, `parse` 41 ns.

## Not verified

- Database features: sqlx 0.8 and earlier are **not** supported (0.9 changed the `Encode` trait); MySQL is not implemented; diesel with SQLite is not implemented; without `EMT_TEST_DATABASE_URL` the PostgreSQL tests in `dbtests/` print a notice and do nothing. With sqlx, binding an `Emt` into a `TIMESTAMP` (no time zone) column relies on the session time zone being UTC; reading is always UTC.

- Minimum Rust version: the manifest declares `rust-version = "1.63"`. That was established by building
  only (`cargo build --lib`, `--no-default-features` and `--features cli` in the official
  `rust:1.63-slim` and `rust:1.70-slim` images, without the lockfile). The tests were not run there,
  the optional chrono/time/jiff/serde integrations need newer compilers, and the committed
  `Cargo.lock` (format 4) cannot be read by a cargo that old.
- The `no_std` build was compiled for `thumbv7em-none-eabihf` but never run on a device.
- Coverage-guided fuzzing (`cargo fuzz`) was not run: it needs a nightly toolchain. The mutation test
  above is the substitute.
- Not run on Windows or macOS; `SystemTime`'s range differs there (the conversions return
  `Error::Range` rather than panic, but that path was only exercised on Linux).
- `time` with its `large-dates` feature and `jiff`/`chrono` with their `std` features were not tested
  separately.

## Deliberate limits (differences from the unbounded reference)

- Week-years are limited to −999,999,999…999,999,999; beyond that parsing returns `Error::Range`.
- Formatting precision is limited to 0–18 fraction digits (the reference accepts any number).

## Licence

The owner has not chosen a licence. The manifest therefore has no `license` field and sets
`publish = false`; there is no LICENSE file.
