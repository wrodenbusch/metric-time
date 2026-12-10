# earthmetrictime-wasm — the Rust core as WebAssembly, for JavaScript

Earth Metric Time writes any instant as plain decimal numbers that read the same everywhere on
Earth: `2026@346.534` is week-year 2026, day 346, 53.4 % of the UTC day elapsed. This is the Rust
library `earthmetrictime` compiled to a 14 kB WebAssembly module with a thin JavaScript wrapper: a
second implementation for the web that shares no code with the hand-written JavaScript library, so
the two can check each other.

## Use

Copy `pkg/emt.mjs` and `pkg/emt.wasm` next to each other (Node 18+, Deno, Bun, or any browser with
BigInt and WebAssembly).

```js
import { load } from "./emt.mjs";

const emt = await load();
const ns = emt.parse("2026@346.534");                 // 1796906937600000000n — Unix nanoseconds, a BigInt
emt.format(ns);                                       // "2026@346.53400"
emt.format(ns, { form: "time" });                     // "534emt"
const { weekYear, day, weekday } = emt.fields(ns);    // 2026, 346, 3
emt.format(emt.fromDate(new Date()), { precision: 3 });   // now
```

Instants are **BigInt** nanoseconds since the Unix epoch, because a JavaScript number cannot hold
them (2^53 ns is 104 days); passing a number is a `TypeError`. Errors are thrown as `EmtError` with
`code` `"syntax"`, `"range"`, `"precision"`, `"no_such_day"` or `"argument"`.

| Function | |
|---|---|
| `parse(s)`, `parseUrl(s)`, `parseTime(s)`, `isStamp(s)` | strict parsing; `parseTime` gives nanoseconds of the day |
| `format(ns, { form, precision })` | forms `stamp`, `date`, `restricted`, `url`, `short`, `time`, `clock`, `mjd`; fractions truncated, 0–18 digits |
| `fields(ns)` | `weekYear`, `day`, `nsOfDay`, `weekday`, `week`, `quarter`, `leapWeek`, `longYear`, `mjdDay` |
| `plusYears(ns, years, { strict })` | same day number some week-years on |
| `formatDuration(ns, { unit, precision })`, `parseDuration(s)` | `d`, `md`, `ud` |
| `spoken(millidays)` | "five thirty-four E M T" |
| `fromDate(date)`, `toDate(ns)`, `now()` | the `Date` adapter: exact in, floored to the millisecond out |
| `MIN`, `MAX` | the representable range |

**`weekYear` is not the Gregorian year.** It is the ISO week-numbering year: 1 January 2027 is
`2026@368`. Convert through the instant (`fromDate`, `toDate`), never by copying `getFullYear()`.

**A stamp is not an e-mail address.** Check `isStamp(s)` before treating text as an address or host;
`new URL("http://2026@046.534/")` is user `2026` at host `38.0.2.22`. In URLs use
`format(ns, { form: "url" })`.

## Build

```sh
cargo build --release --target wasm32-unknown-unknown
cp target/wasm32-unknown-unknown/release/earthmetrictime_wasm.wasm pkg/emt.wasm
node --test test/vectors.test.mjs
```

No wasm-bindgen or bundler is involved: the module exports a few C-style functions over one scratch
buffer (`src/lib.rs`) and `pkg/emt.mjs` wraps them. `pkg/emt.wasm` is committed so that the package
can be used without a Rust toolchain; rebuild it whenever the Rust sources change.

See [STATUS.md](STATUS.md) for exactly what has been tested.
