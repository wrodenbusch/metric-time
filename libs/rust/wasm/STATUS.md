# Status — WebAssembly build (`libs/rust/wasm`)

Built with rustc 1.100.1 for `wasm32-unknown-unknown` (official `rust:1` image plus that target) and
run under **Node 22.21.1** on Linux x86-64. `pkg/emt.wasm` (24,335 bytes) in the repository is the
output of that build, made on 2026-12-11 against SPEC draft 7.

## Verified

| What | How | Result |
|---|---|---|
| Lints | `cargo clippy --release --target wasm32-unknown-unknown -- -D warnings`, `cargo fmt` | clean |
| Shared vectors (spec_version `1.0-draft7`), read from `../../../vectors/vectors.json` | `node --test test/vectors.test.mjs` | **6576 of 6576 instants pass field-for-field, 0 skipped**; all 29 `parse_ok`, 41 `parse_bad`, 3 `parse_url_ok`, 9 `time_ok`, 17 `time_bad`, 863 `years`, 9 `plus_years`, 9 `durations`, 407 `roundtrip`, 27 `duration_ok`, 26 `duration_bad`, 200 `duration_roundtrip`, 1000 `spoken` pass. Draft 6: all 377 `words` rows (labels in `fields()`, all six styles, and `parseWords` of every style but display), all 17 `words_bad` rejected, 60 `recur_quarter`, 25 `recur_year` and 60 `next_quarterly` pass. Draft 7: 5 `units`, 52 `duration_units` (formatting and parsing `dd`/`cd`), all 50 `duration_words` rows in all 14 styles, 19 `duration_words_ok`, 24 `duration_words_bad` rejected, 377 `moons` (labels, `moon` style and reading back), 14 `moons_bad` rejected. 13 tests, all passing. |
| `Date` adapter | same run | all 6576 instants convert to a `Date` and back within a millisecond (floored), and `Date`'s own weekday agrees. |
| The JavaScript boundary | same run | numbers instead of BigInt are a `TypeError`; out-of-range and over-long inputs, non-ASCII digits, NUL bytes and bad options give the right `EmtError` code; the URL parser reads `http://2026@046.534/` as user and host. |
| Draft 6 differential check | the `words`, `parsewords`, `nthquarter`, `nthyear` and `nextquarterly` batch requests of `pkg/emt-batch.mjs` against `reference/emt_ref.py` (341,554 requests: random week-years out to ±999,999,999, every style, valid and mutated strings in words, in- and out-of-range recurrence arguments) | 0 mismatches |
| Draft 7 differential check | `durationwords`, `parsedurationwords`, `duration`/`parseduration` in all five units and moon `words`/`parsewords` batch requests against the reference (416,279 requests, seed 1) | 0 mismatches |
| Cross-language (draft 5 functions) | `python3 libs/cpp/tests/crosscheck.py "wasm=node libs/rust/wasm/pkg/emt-batch.mjs" …` (seeds 1 and 2, 300,000 cases each) | 493,199 + 493,487 answers identical to `reference/emt_ref.py`; stamps formatted by the WebAssembly build parse identically in native Rust, and Go's in it. |

## Not verified

- **No browser, Deno or Bun run**: only Node. The `load()` branch that uses `fetch` is untested.
- It has not been compared directly with the hand-written JavaScript library in `libs/js` (owned by
  another agent); both are held to the same vectors and reference.
- No TypeScript declarations are provided. Not published to npm (`"private": true`).
- The committed `emt.wasm` is not rebuilt automatically; it matches the sources at the commit that
  added it.

## Licence

MIT OR Apache-2.0, like the crate it compiles (`../LICENSE-MIT`, `../LICENSE-APACHE`);
`pkg/package.json` says so.
