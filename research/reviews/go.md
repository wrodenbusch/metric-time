# Pre-release review — Go library (`libs/go`: `earthmetrictime.com/go/emt`, `emtpgx`, `emtgorm`)

**Verdict: READY AFTER FIXES.** The core arithmetic is correct and well tested. Publishing is blocked
by packaging: the vanity import path is not served, the module layout does not line up with any tag
scheme older Go toolchains understand, the two adapter modules depend on a version of the core that
does not exist, and the adapter modules ship with no licence.

Reviewed at commit `753f99b`, 2026-12-10, by an independent reviewer with no prior involvement.
Nothing in the repository was modified.

## What I ran

All runs used the official `golang:1.23` image (go1.23.12), with the repository mounted read-only.

| Check | Result |
|---|---|
| `gofmt -l .`, `go vet ./...` (all three modules) | clean |
| `staticcheck 2024.1.1 ./...` (core) | clean |
| `go test -count=1 ./...` (core) | PASS. Reads `../../vectors/vectors.json` (the real file, not a copy). Asserts the exact count of every section and runs all of them: 6576/6576 instants field-for-field with 0 skipped (1279 through `big.Int`); 29 `parse_ok`, 41 `parse_bad`, 3 `parse_url_ok`, 9 `time_ok`, 17 `time_bad`, 863 `years`, 9 `plus_years`, 9 `durations`, 407 `roundtrip`, 17 `duration_ok`, 20 `duration_bad`, 200 `duration_roundtrip`, 1000 `spoken`. |
| Same tests under `GOTOOLCHAIN=go1.22.12` | PASS, so the `go 1.22` line in `go.mod` holds |
| `GOARCH=386 go test .` | **test build fails** (see S5). `GOARCH=386 go build ./...` succeeds, as do `GOOS=windows` and `GOOS=darwin GOARCH=arm64` builds. |
| `emtpgx` and `emtgorm` tests | PASS, but without `EMT_TEST_DATABASE_URL` they only exercise the non-database parts |
| `govulncheck v1.1.3` | core and emtpgx: no reachable third-party vulnerabilities. emtgorm: reachable `golang.org/x/text@v0.14.0` (GO-2026-5970). All three: reachable stdlib issues, which come from the go1.23.12 toolchain, not from this code. |
| README example, compiled against the library | compiles and runs. Also checked by hand: `Date(2026,368,0)` gives 2027-01-01, `Parse("2025@364")` gives `ErrRange`, `ParseURL`, `MJD -0.5` = 1858-11-16 12:00. |
| `curl https://earthmetrictime.com/go/emt?go-get=1` | **HTTP 404 from GitHub Pages, with no `go-import` meta tag.** Same for `/go/emt/emtpgx`. |

## Correctness against SPEC.md and `reference/emt_ref.py`

I found no correctness defects. Each item below was checked by reading the code against the
reference:

- **Floor division.** `floorDiv` and `floorMod` (`emt.go:60-75`) are used wherever an input can be
  negative. The places that use plain `/` (`daysFromCivil`, `civilYear`) only see non-negative
  operands after the era split. `FromBigUnixNano` uses Euclidean `DivMod`, which matches floor
  because the divisor is positive.
- **Truncation.** `appendFrac` does long division one digit at a time and never rounds. Negative
  MJDs use a ten's-complement borrow (`format.go:62-98`), which matches the reference's
  floor-then-`divmod` result, including the `mjd-0.xxx` case.
- **Earliest-instant parse rule.** `fracToNs` and `fracToNsNegative` (`parse.go:42-59`) implement
  `_earliest` exactly. With p = 10^(len-11), the test `p-rem < 864` is the condition ceil(start) <
  start + width. The negative-MJD case is handled separately and is correct. Durations go through
  `big.Int` and apply the rule to the magnitude, as the spec requires.
- **Range.** Week-years run from −999,999,999 to 999,999,999 and every intermediate value fits in
  int64. Beyond that range `Parse` returns `ErrRange`, and STATUS.md records this as a deliberate
  limit. Both the 9-digit year check and the 15-digit MJD check come after the canonical-form check,
  so `-0000` and leading zeros give `ErrSyntax`, not `ErrRange`.
- **Naming.** The API has `WeekYear()` and `Fields.WeekYear`, and no exported `Year`.
  `YearStart`, `YearLength` and `IsLongYear` take an argument named `weekYear`, which is
  acceptable.
- **Durations.** The grammar, the `µd` input, `ud` output and truncation toward zero all match.
  `-0d` parses to 0, as in the reference.
- **Strictness.** Digits must be ASCII. There is no whitespace tolerance, and `@346` and `.534` are
  rejected. `ParseTimeOfDay` caps the digits after the point at 15, so the total stays at 18.
- **No floating point** anywhere in the package (§4.5).

## Findings

### Blockers

**B1. The vanity import path is not served, and the module's location in the repository needs a
specific `go-import` form.**
Where: hosting for `earthmetrictime.com` (outside this repository); `libs/go/go.mod:1`.

Problem: `go get earthmetrictime.com/go/emt` fetches `https://earthmetrictime.com/go/emt?go-get=1`
and needs a `<meta name="go-import">` tag. Today that URL returns GitHub Pages' 404 page with no tag.
A second problem remains even once a tag is served. The module lives in `libs/go/` of
`github.com/wrodenbusch/metric-time`, and a classic three-field tag
(`earthmetrictime.com/go/emt git https://github.com/wrodenbusch/metric-time`) makes Go look for
`go.mod` at the repository root. That root is the wrong directory.

Fix, option A (recommended if requiring Go 1.25 for direct fetches is acceptable): use the
four-field form with a subdirectory. I confirmed in the go1.25.0 source that it is supported
(`cmd/go/internal/vcs`: `content="prefix vcs reporoot subdir"`). Serve the following on
`/go/emt/`, `/go/emt/emtpgx/`, `/go/emt/emtgorm/` and `/go/emt/cmd/emt/`:
```html
<meta name="go-import" content="earthmetrictime.com/go/emt git https://github.com/wrodenbusch/metric-time libs/go">
<meta name="go-source" content="earthmetrictime.com/go/emt https://github.com/wrodenbusch/metric-time https://github.com/wrodenbusch/metric-time/tree/main/libs/go{/dir} https://github.com/wrodenbusch/metric-time/blob/main/libs/go{/dir}/{file}#L{line}">
```
On GitHub Pages this can be a static `go/emt/index.html` (plus one per sub-path) holding the meta
tags and a link to pkg.go.dev. Pages redirects `/go/emt` to `/go/emt/` and Go follows the redirect.
The tags are then `libs/go/v0.1.0`, `libs/go/emtpgx/v0.1.0` and `libs/go/emtgorm/v0.1.0`
(see B2). Most users fetch through proxy.golang.org, which runs a current Go, so older client
toolchains will mostly work. Users on Go older than 1.25 with `GOPROXY=direct` or `GOPRIVATE` will
fail, and the README should say so.

Fix, option B (works with every Go version): publish the Go code from its own repository with
`go.mod` at the root. Serve a three-field tag pointing at that repository and use the plain tags
`v0.1.0`, `emtpgx/v0.1.0` and `emtgorm/v0.1.0`.

Either way, check the result afterwards with
`GOPROXY=direct GOFLAGS=-mod=mod go list -m earthmetrictime.com/go/emt@libs/go/v0.1.0` (option A)
from a clean module, then
`curl https://proxy.golang.org/earthmetrictime.com/go/emt/@v/list`.

**B2. The adapter modules require a core version that does not exist and rely on `replace`.**
Where: `emtpgx/go.mod:5,16`, `emtgorm/go.mod:5,19`.

Problem: both files contain `require earthmetrictime.com/go/emt v0.0.0` and
`replace earthmetrictime.com/go/emt => ../`. Go ignores `replace` in dependencies, so every
consumer of `emtpgx` or `emtgorm` will try to download `emt@v0.0.0` and fail.

Fix: tag the core first. Then set `require earthmetrictime.com/go/emt v0.1.0` in both files, delete
the `replace` lines, run `go mod tidy` so that `go.sum` gains the core's hashes, and tag the
adapters. For local development, use an uncommitted `go.work` (`go work init . ./emtpgx ./emtgorm`)
instead of `replace`. The tags must carry the subdirectory prefix: `libs/go/v0.1.0` for the core,
then `libs/go/emtpgx/v0.1.0` and `libs/go/emtgorm/v0.1.0`. Under option B of B1 they lose the
`libs/go/` prefix.

**B3. `emtpgx` and `emtgorm` ship without a licence.**
Where: `emtpgx/`, `emtgorm/`; `emtpgx/STATUS.md` ("Licence: None chosen"), `emtgorm/STATUS.md`
likewise.

Problem: each nested module's zip contains only its own directory. `LICENSE-MIT` and
`LICENSE-APACHE` in `libs/go/` are not included, so pkg.go.dev will show these modules as "not
redistributable" and hide their documentation. Legally they are unlicensed.

Fix: copy `LICENSE-MIT` and `LICENSE-APACHE` into both `emtpgx/` and `emtgorm/`. Replace each
STATUS.md "Licence" section with "MIT OR Apache-2.0, at your option".

### Should-fix

**S1. Root STATUS.md is out of date.**
Where: `STATUS.md:40-42` and `STATUS.md` "Not verified".

Problems:
- The "Licence" section still says "no LICENSE file … all rights reserved", but `LICENSE-MIT` and
  `LICENSE-APACHE` are present.
- "`Value()`/`Scan` were tested against the interfaces, not against a real database driver"
  contradicts `emtpgx/STATUS.md`, which reports plain `emt.Instant` working through
  `database/sql` and the pgx driver against PostgreSQL 17.
- It does not mention the 386 test-build failure (S5).

Fix: rewrite the Licence section as "MIT OR Apache-2.0", point the database line at
`emtpgx/STATUS.md`, and add a line on 32-bit.

**S2. The README has no licence statement and links that break once published.**
Where: `README.md:5` (`../../SPEC.md`) and `README.md:15`.

Problems: pkg.go.dev renders the README from the module zip, where `../../SPEC.md` does not exist.
The line "(Not yet published; until it is, use a `replace` directive…)" will be stale at release.

Fix: link to the spec with an absolute URL (`https://earthmetrictime.com/spec` or the GitHub blob
URL). Add a "Licence" section ("MIT OR Apache-2.0"). Delete the "not yet published" line. If B1
option A is chosen, state the Go 1.25 requirement for direct fetches.

**S3. emtgorm's minimum dependency versions carry a reachable vulnerability, and emtpgx's carry
known ones.**
Where: `emtgorm/go.mod:7-8,12-20`, `emtpgx/go.mod:7`.

Problem: govulncheck reports `golang.org/x/text@v0.14.0` (GO-2026-5970, infinite loop) as reachable
from emtgorm. emtpgx pins `pgx/v5 v5.7.2`, which has several advisories fixed in v5.9.0 and v5.9.2.
Govulncheck found none of them reachable from this code, but the minimum version is the version
your `go.mod` advertises. emtgorm also resolves `pgx v5.5.5` through `gorm.io/driver/postgres
v1.5.11`.

Fix: `go get github.com/jackc/pgx/v5@latest gorm.io/gorm@latest gorm.io/driver/postgres@latest
golang.org/x/text@latest && go mod tidy` in each adapter module. Re-run `govulncheck ./...` and the
database tests.

**S4. `Scan` accepts only EMT text, not the timestamp text that real drivers return.**
Where: `adapt.go:41-54` (`(*Instant).Scan`). This is inherited by `emtgorm.Instant`.

Problem: MySQL without `parseTime=true`, and SQLite `TEXT` or `DATETIME` columns with some drivers,
return `[]byte`/`string` such as `2026-12-10 20:41:48.123456`. `Scan` passes that to `Parse`, which
fails with `ErrSyntax`. emtgorm advertises `mysql` and `sqlite` column types
(`emtgorm.go:36-45`), but only PostgreSQL was tested.

Fix: in `Scan`, when `Parse` fails, try `time.Parse` with `time.RFC3339Nano` and with
`"2006-01-02 15:04:05.999999999"` (as UTC) before returning the error. Alternatively, document that
text timestamps are not accepted and drop the untested dialect branches.

**S5. The test suite does not compile on 32-bit platforms.**
Where: `vectors_test.go:404`.

Problem: `[]int{-1, 1000, 1 << 40}` overflows `int` under `GOARCH=386` or `arm`, so
`go test` fails to build there. The library itself builds on 386, and its logic is 32-bit safe
because week-years stay below 2^31.

Fix: use `[]int{-1, 1000, math.MaxInt}`. Add `GOARCH=386 go test ./...` to CI.

**S6. `Parse` errors do not include the input.**
Where: `parse.go` (every `return Instant{}, ErrSyntax`), and `adapt.go:16` via `UnmarshalText`.

Problem: a failing `json.Unmarshal` or `Scan` reports only "emt: not an Earth Metric Time string",
with no indication of which value failed. Idiomatic Go, as with `time.ParseError` and
`strconv.NumError`, carries the input.

Fix: return `&ParseError{Input: s, Err: ErrSyntax}` with an `Unwrap() error` method, so that
`errors.Is(err, ErrSyntax)` still works. Changing this after v0.1.0 is source-compatible only
if callers already use `errors.Is`, so it is cheapest to do now.

### Nits

- **N1** `vectors_test.go:15,89`: the module zip does not contain `vectors.json`, so
  `go test earthmetrictime.com/go/emt` from the module cache fails with a file error. Skip with a
  clear message when the file is absent and an env var such as `EMT_REQUIRE_VECTORS` is unset. In
  the repository's own CI, set that variable so the tests still fail loudly.
- **N2** `vectors_test.go:120,246,253,293,314,359,392,415`: the exact case counts are hard-coded,
  so the suite breaks whenever vectors are added. That catches truncation, but every vector change
  then needs a Go edit. Asserting a minimum count would keep most of the protection.
- **N3** `emt.go:185-187`: `Min` and `Max` share one doc comment, so `Max` shows as undocumented in
  `go doc`. Give each its own comment.
- **N4** `emt.go`: no `IsZero()`. The zero value is a valid instant (the epoch), and with no
  `IsZero` method Go 1.24's `json:",omitzero"` cannot tell it apart from a real value. Consider
  adding the method and documenting that it means "the epoch".
- **N5** `format.go:140` and `format.go:221`: an unknown `Form` or `Unit` returns `ErrSyntax`,
  which is meant for malformed input strings. A distinct error, or a panic for a programmer error,
  would be clearer.
- **N6** `format.go:207`: there is `ParseBigDuration` but no matching `FormatBigDuration`, so a
  duration longer than 292 years can be read but not written. This is an API asymmetry, not a spec
  violation, since spec §5.2 only asks for formatting at the platform's resolution.
- **N7** `emtgorm/go.mod`: `gorm.io/driver/postgres` is used only by tests, but it is a direct
  requirement. Module graph pruning hides most of the cost, but a test-only module would keep
  consumers' `go.sum` smaller.
- **N8** `cmd/emt`: there are no tests in the package. It is exercised only by the cross-check
  script.
- **N9** `go.mod` versions: core `go 1.22`, adapters `go 1.23`. This is fine, but document it in
  the adapters' READMEs. Tests ran only on go1.23.12, which is past end of support. CI should also
  run a supported release (1.25 or 1.26).
- **N10** The README claims "Tested against a real PostgreSQL" for both adapters. That is true
  only when `EMT_TEST_DATABASE_URL` is set, and nothing in CI sets it, so the claim cannot be
  re-checked automatically.

## SPEC §4 guards

- §4.1: `IsStamp` exists, and its doc comment warns that `net/mail.ParseAddress` accepts stamps.
  The tests check the three examples from the spec. Every stamp in the README sits in code
  formatting or a fenced block. This package has no e-mail, URL or mention validator of its own.
  Compliant.
- §4.2: `URL()` uses `%40`, and its doc comment carries the `//` warning. A test shows that
  `net/url` treats `http://2026@046.534/` as userinfo plus host.
- §4.3: `LogValue` emits an `{iso, emt}` group, and `Value()` stores a native timestamp.
- §4.4: the restricted form is available as `Restricted()`.
- §4.5: there is no floating point anywhere.

## Security and supply chain

- The core has no dependencies outside the standard library. That is a good property for a
  release.
- Parsers do bounded work on attacker-controlled input. The one exception is `ParseBigDuration`,
  whose `big.Int` handles an integer part of unbounded length. That is linear-ish and harmless at
  realistic sizes, but consider capping the integer part at a few hundred digits.
- Fuzz targets exist for `Parse`, `ParseTimeOfDay` and `ParseDuration`.
- The adapters' dependency floors are covered in S3.
- The core has no `init` side effects, no `unsafe`, no cgo and no network access.
