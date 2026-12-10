# Status — WebAssembly build (`libs/rust/wasm`)

Built with rustc 1.100.1 for `wasm32-unknown-unknown` (official `rust:1` image plus that target) and
run under **Node 22.21.1** on Linux x86-64. `pkg/emt.wasm` (14,005 bytes) in the repository is the
output of that build.

## Verified

| What | How | Result |
|---|---|---|
| Lints | `cargo clippy --release --target wasm32-unknown-unknown -- -D warnings`, `cargo fmt` | clean |
| Shared vectors, read from `../../../vectors/vectors.json` | `node --test test/vectors.test.mjs` | **6576 of 6576 instants pass field-for-field, 0 skipped**; all 29 `parse_ok`, 41 `parse_bad`, 3 `parse_url_ok`, 9 `time_ok`, 17 `time_bad`, 863 `years`, 9 `plus_years`, 9 `durations`, 407 `roundtrip`, 17 `duration_ok`, 20 `duration_bad`, 200 `duration_roundtrip`, 1000 `spoken` pass. 7 tests, all passing. |
| `Date` adapter | same run | all 6576 instants convert to a `Date` and back within a millisecond (floored), and `Date`'s own weekday agrees. |
| The JavaScript boundary | same run | numbers instead of BigInt are a `TypeError`; out-of-range and over-long inputs, non-ASCII digits, NUL bytes and bad options give the right `EmtError` code; the URL parser reads `http://2026@046.534/` as user and host. |
| Cross-language | `python3 libs/cpp/tests/crosscheck.py "wasm=node libs/rust/wasm/pkg/emt-batch.mjs" …` (seeds 1 and 2, 300,000 cases each) | 493,199 + 493,487 answers identical to `reference/emt_ref.py`; stamps formatted by the WebAssembly build parse identically in native Rust, and Go's in it. |

## Not verified

- **No browser, Deno or Bun run**: only Node. The `load()` branch that uses `fetch` is untested.
- It has not been compared directly with the hand-written JavaScript library in `libs/js` (owned by
  another agent); both are held to the same vectors and reference.
- No TypeScript declarations are provided. No npm publication (`"private": true`, `UNLICENSED`).
- The committed `emt.wasm` is not rebuilt automatically; it matches the sources at the commit that
  added it.

## Licence

None chosen by the owner yet; no LICENSE file.
