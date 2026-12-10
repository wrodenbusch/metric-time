# Pre-release review: Rust crate `earthmetrictime` 0.1.0 (`libs/rust`)

**Verdict: READY AFTER FIXES.** There are no correctness blockers. The library agrees with
`reference/emt_ref.py` on everything I could throw at it. Fix three things before publishing:
the stale licence text that ships inside the package, README links that break once the crate
is on crates.io, and the test suite failing when run from the published `.crate`. Each is
small. None of them affects users of the library, but all three are visible on crates.io.

Reviewed 2026-12-10, independently, against SPEC draft 5 and the working tree at `22954d9`.
Everything was built in a temporary copy (`/tmp/emt-rust-review`) using the official `rust:1`
image (rustc 1.100.1), plus `rust:1.63-slim` and `rust:1.70-slim` for the MSRV check. Nothing
in the repository was modified.

## What I ran

| Check | Result |
|---|---|
| `cargo test --all-features` and `--no-default-features` | All pass: 34 integration tests and 12 doc-tests. `tests/vectors.rs` loads the full `vectors.json` and checks the row count of every one of its 15 sections (6576 instants, 29/41 parse ok/bad, 3 url, 9/17 time ok/bad, 863 years, 9 plus_years, 9 durations, 407 roundtrip, 17/20 duration ok/bad, 200 duration_roundtrip, 1000 spoken), so a truncated file cannot pass silently. |
| My own differential fuzz: the `emt batch` binary against `emt_ref.py` (3 seeds plus 1, about 238,000 requests) | **0 mismatches.** The requests covered: formatting every form at precision 0–18 for instants out to `Emt::MIN`/`MAX` ±3 ns; `fields`; strict parsing of stamps, restricted, `%40`, signed MJD with 0–19 fraction digits (including negative-MJD borrow cases), and 9–10 digit years; and duration parsing in d/md/ud/µd. About 10 % of the parse requests were valid strings and the rest were near-misses. |
| `cargo publish --dry-run` | Passes. 19 files, 49.8 KiB compressed. `wasm/` and `dbtests/` are correctly left out because they are separate packages. |
| Tests run from the packaged crate, extracted where `../../vectors` does not exist | **`tests/vectors.rs`: 8 of 8 fail and `tests/adapters.rs` fails.** Unit, property and doc tests pass. See S1. |
| `RUSTDOCFLAGS="-D warnings" cargo doc --all-features --no-deps` | Clean. |
| Rust 1.63 / 1.70: a downstream crate depending on the packaged crate with default features | Builds and runs. |
| Rust 1.63 / 1.70: building the repository checkout itself | **Fails.** See S4. |
| crates.io name check (read-only API) | `earthmetrictime` returns 404, so the name is free. (`emt` is taken.) |
| Clippy | Not re-run: the image has no clippy component. STATUS.md says it is clean. |
| Not run: the wasm build, `thumbv7em` no_std build and PostgreSQL `dbtests` | These need a target, a toolchain or a database I did not install. |

## Correctness against SPEC and the reference

I found no defects.

- **Floor division.** Every division whose dividend can be negative uses `div_euclid`/`rem_euclid` (`src/lib.rs:117-149`, `Emt::split` at `src/lib.rs:384`). The remaining plain `/` and `%` all operate on values proven non-negative (yoe, doe, doy, ns_of_day).
- **Truncation.** `push_frac` does exact long division (`src/format.rs:77`). MJD truncates toward −∞ using a ten's-complement borrow (`src/format.rs:166`). Durations truncate toward zero, and `-0` is suppressed (`src/duration.rs:209`). The fuzz confirms all of this.
- **Earliest-instant parse rule.** `frac_to_ns` and `frac_to_ns_negative` (`src/parse.rs:30-44`) reproduce `_earliest` exactly, including the sub-nanosecond-interval fallback and negative MJD (vectors plus fuzz). Durations use the same rule on the magnitude (`src/duration.rs:185`).
- **Range limits.** Week-years are limited to ±999,999,999. Longer years return `Error::Range`, which is checked only *after* the canonical-form checks, so `00001@…` is still a syntax error as the reference requires. This limit is documented (lib docs, STATUS) and is allowed by SPEC §5.
- **Naming.** No `year` accessor or field exists anywhere. The API uses `week_year()` and `Fields::week_year`. `.year()` appears only in tests, where it calls chrono/time APIs for cross-checking.
- **No floating point** anywhere in `src/`, which satisfies §4.5 and §5.4. The wasm JS wrapper uses BigInt for instants.
- **Year arithmetic.** `plus_years` clamps to day 363 by default, has an `Overflow::Error` mode, and keeps the time of day.
- **§4 guards.** These are present: `is_stamp`, `Emt::url` (`%40`), `restricted`, and documentation warnings about `//` and logs (`src/lib.rs:55-61`, `src/parse.rs:205-221`).

## Findings

### Blockers

None.

### Should-fix before publishing 0.1

**S1. The packaged crate's tests cannot find the vectors.** `tests/vectors.rs:11` and `tests/adapters.rs:10` read `concat!(env!("CARGO_MANIFEST_DIR"), "/../../vectors/vectors.json")`, a path outside the package. On crates.io those tests panic with `NotFound`; I confirmed this by extracting the `.crate`. That breaks the tests for anyone running them from the published crate (distro packagers, crater). The repository build still passes, because the file happens to sit two levels up.
*Fix (either one):*
- (a) Add a symlink `libs/rust/tests/data/vectors.json -> ../../../../vectors/vectors.json`. `cargo package` stores the file's contents, not the link: 3.9 MB raw, roughly 0.5 MB compressed, well under the 10 MB limit. Then read `concat!(env!("CARGO_MANIFEST_DIR"), "/tests/data/vectors.json")`.
- (b) Add `exclude = ["tests/vectors.rs", "tests/adapters.rs"]` to `[package]`.

(a) keeps the conformance claim checkable from the published artefact, so I recommend it.

**S2. STATUS.md ships in the package and contradicts the manifest.** `STATUS.md:52-55` says *"The owner has not chosen a licence. The manifest therefore has no `license` field and sets `publish = false`; there is no LICENSE file."* All three statements are now false: `Cargo.toml:15` has `license = "MIT OR Apache-2.0"`, there is no `publish = false`, and `LICENSE-MIT` and `LICENSE-APACHE` exist. `STATUS.md:15` also still says "SPEC draft 2".
*Fix:* rewrite the Licence section (dual MIT/Apache-2.0, both files included). Also update the draft references, or add `STATUS.md` to `exclude`.

**S3. README links and wording break on crates.io.**
- `README.md:5` links `../../SPEC.md`, which points outside the crate and is dead on crates.io. Use an absolute URL, for example `https://earthmetrictime.com/spec`, or the public repository blob URL.
- `README.md:15` says *"Not yet published to crates.io; until it is, use `path = "…/libs/rust"`."* Delete it at release time.
- `README.md:16` says `cargo install --path libs/rust --features cli`. Change it to `cargo install earthmetrictime --features cli`.
- `README.md:62` links `wasm/` and the last line links `STATUS.md`. crates.io resolves relative links against `repository`, and there is none (see S5). Make them absolute.
- The ```` ```rust ```` example at `README.md:23-31` contains the doctest line `# Ok::<(), earthmetrictime::Error>(())`. GitHub and crates.io display that line verbatim. Accept that, or restructure the example as a `fn main() -> Result<…>` block.

**S4. The `rust-version = "1.63"` claim and STATUS's MSRV section no longer hold for the repository.** `Cargo.toml:4-7` and `STATUS.md:39-43` say the library builds with 1.63. That is still true for **downstream users** with default features: I verified it on 1.63 and 1.70. It is not true for a checkout of this repository:
- Cargo 1.63 and 1.70 reject the manifest itself with `Package earthmetrictime does not have feature diesel … uses the "dep:" syntax`. The cause is `"diesel/postgres"` / `"sqlx/…"` sitting next to `dep:` (`Cargo.toml:31-34`).
- After changing those entries to the weak form `"diesel?/postgres"` / `"sqlx?/postgres"`, the manifest parses, but resolution still fails on 1.63 and 1.70. The reason is that sqlx 0.9's own dependency graph (`sqlx-postgres` needs a `rand` feature defined with `dep:`) needs a newer cargo, and a root package resolves all of its optional dependencies.

The MSRV verification recorded in STATUS evidently predates the database features.
*Fix:*
- (a) Change the `sqlx/` and `diesel/` entries to `sqlx?/` and `diesel?/` (equivalent here, and harmless). Rewrite the STATUS/README note as: "rust-version applies to the library with default and no-default features as a dependency; developing the crate itself, and the db/serde/chrono/time/jiff features, need a current toolchain."
- Or (b) move the database integrations out of 0.1 (see S6), which restores a true 1.63 claim for the whole repository.

I could not determine the exact minimum version for building the repository: installing extra toolchains was not permitted in this session.

**S5. No `repository` field.** `Cargo.toml` has only `homepage`. crates.io links the source and resolves README links from `repository`. The only remote today is the tailnet-only Forgejo, which is not reachable by the public. *Fix:* decide where the public source lives and add `repository = "…"` before publishing. Also consider `documentation = "https://docs.rs/earthmetrictime"`.

**S6. Public pre-1.0 dependency (sqlx 0.9) in the 0.1 API.** The `sqlx-postgres`/`sqlx-sqlite` features implement sqlx 0.9 traits on `Emt` (`src/db.rs`). When sqlx 0.10 ships, supporting it is a breaking change for this crate, and sqlx 0.9 already broke `Encode` relative to 0.8 (per `Cargo.toml:41`). That feature also brings in 116–132 crates and is the cause of S4. *Fix:*
- Ship 0.1 with the core, serde, chrono, time and jiff only, and publish database support later as `earthmetrictime-sqlx`/`earthmetrictime-diesel`, or as version-suffixed features (`sqlx09-postgres`).
- If they stay, at least document that a sqlx runtime feature must be enabled by the user. (`default-features = false` with no runtime compiles here, but dbtests adds `runtime-tokio` itself.)

**S7. Public enums that will grow are not `#[non_exhaustive]`.** `Form` (`src/format.rs:8`) and `Unit` (`src/duration.rs:9`) are exhaustive. Adding a form (for example a spoken or ISO-week form) or a unit later would be a semver break. `Error` already does this correctly. *Fix:* add `#[non_exhaustive]` to `Form` and `Unit` now, which is free at 0.1. `Fields` (`src/lib.rs:219`) has all-public fields and is built by users. Either accept that adding a field is a breaking change, or mark it `#[non_exhaustive]` and give it a constructor.

### Nits

- **N1.** `impl Display for Emt` (`src/format.rs:369`) returns `fmt::Error` for a precision above 18, so `format!("{t:.19}")` or `t.to_string()` with such a precision **panics** inside `alloc::fmt` ("a Display implementation returned an error unexpectedly"). The docs say "a formatting error", which reads as recoverable. Clamp to 18 or document the panic. The same applies to `Display for Duration`.
- **N2.** `Emt::now()` (`src/lib.rs:354`) calls `expect`. That is unreachable in practice, but a `try_now() -> Result` would be more idiomatic for a no-panic crate.
- **N3.** Each single-field accessor recomputes `fields()` in full (`src/lib.rs:417-445`). That is fine at 52 ns; just noting it.
- **N4.** `Formatted` (`src/format.rs:31`) implements `PartialEq<str>` and `PartialEq<&str>` but not the reverse (`"x" == formatted`), and it lacks `Hash`, `Ord` and `Borrow<str>`.
- **N5.** `Duration` shares its name with `core::time::Duration`, so users will need `use earthmetrictime::Duration as EmtDuration`. Consider whether 0.1 is the moment to name it `Span` or `EmtDuration`. `Duration` implements `Mul<i64>` but not `Div` or `i64 * Duration`.
- **N6.** serde: `Emt` serializes as an 18-digit stamp string, while `Duration` serializes as a nanosecond count in a string, not the SPEC duration text (`0.0625d`). Both choices are exact and defensible, but they become de-facto stable formats at 0.1, so decide deliberately.
- **N7.** No `#[cfg_attr(docsrs, doc(cfg(feature = "…")))]` annotations, so docs.rs shows feature-gated impls (chrono, time, jiff, db, serde) without feature badges. Add `rustdoc-args = ["--cfg", "docsrs"]` under `[package.metadata.docs.rs]`.
- **N8.** `categories` could add `no-std::no-alloc`, since the core does not allocate.
- **N9.** `core::error::Error` is not implemented without `std`. It is stable since 1.81, so it would conflict with the 1.63 MSRV. Fine to leave, but mention it in the docs.
- **N10.** `wasm/STATUS.md` ("Licence: None chosen") and `wasm/pkg/package.json` (`UNLICENSED`) are stale relative to the dual licence. They are not shipped to crates.io, but they live in the same tree.
- **N11.** `tests/vectors.rs` asserts exact row counts for every section. That is good for completeness, but any addition to `vectors.json` (it is at `spec_version` 10) will fail the published crate's tests until the crate is re-released. This is acceptable if intended; otherwise assert `>=` and record the count.

## Security and supply chain

- `#![forbid(unsafe_code)]`. The default build has **zero dependencies**, and serde, chrono and jiff each add 2 crates, time 5.
- `diesel-postgres` adds 27 crates and links the system `libpq` (`pq-sys`). `sqlx-sqlite` adds 115 and builds the C `libsqlite3-sys`. `sqlx-postgres` adds 131. No TLS stack is pulled in (sqlx default features are off).
- `cargo audit` was not available. The `Cargo.lock` I resolved contains no crate I recognise as yanked or vulnerable. Run `cargo audit` and `cargo deny` once before publishing if the database features stay (see S6).
- The parser is byte-oriented, bounded (at most 18 fraction digits, at most 15 MJD integer digits, at most 9 year digits) and allocation-free. The fuzz produced no panics on mutated input, including non-ASCII digits.
