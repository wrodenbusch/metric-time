# Pre-release review: `libs/swift` (EarthMetricTime 0.1)

**Verdict: NOT READY.** The core arithmetic is right, but four things block a 0.1 release: the package cannot be fetched by URL or indexed at all from where it sits; untrusted input can crash it; the `Date` parse strategy breaks the spec's round-trip guarantee; and the README still says no licence is granted.

Reviewer: independent, read-only, 2026-12-10. Built and tested in a temp copy (`/tmp/swiftrev`) with the official `swift:6.1` image (Swift 6.1.3, x86_64 Linux).

## What was verified

- `swift test`: **77 tests, 0 failures**, no compiler warnings. That matches STATUS.md.
- The full `vectors/vectors.json` loads from the repository root (`Tests/EarthMetricTimeTests/Vectors.swift:77-86`, `fatalError` if missing). Every section count is asserted to match the file (`VectorTests.swift:11-23`). That covers instants 6576 (0 skipped, 1279 through the wide path), parse_ok 29, parse_bad 41, parse_url_ok 3, time_ok 9, time_bad 17, years 863, plus_years 9, durations 9, roundtrip 407, duration_ok 17, duration_bad 20, duration_roundtrip 200, and spoken 1000 (in EMTKit). These counts are identical to the vectors file at spec 1.0-draft5.
- Checked by reading against `reference/emt_ref.py`:
  - Floor division: `EMT.swift:36-44` is correct. Every `/` and `%` on a possibly negative value goes through `floorDiv`/`floorMod`.
  - Civil and week-year algorithms: an exact port.
  - Truncation: `Wide.fractionDigits` uses the floor `mulDiv`, and the day count truncates toward minus infinity (`EMTInstant+Formatting.swift:72-90`).
  - Earliest-instant rule: `Wide.earliest` (`WideMath.swift:42-50`). The condition `scale - r < perDay` is correct algebra. The negative day count path (`WideMath.swift:69-74`, `EMTInstant+Parsing.swift:150-157`) is also correct.
  - Duration parse rule: the unit nanoseconds are whole numbers, so splitting off the integer part is exact.
- Naming: no public `year` anywhere, in either target. `weekYear` is used throughout, and EMTKit uses `gregorianYear` for the civil year.
- No floating point in the core apart from the `Date` adapter, which takes the `Double` apart exactly. No `unsafe` code, no `@unchecked Sendable`, and no dependencies.

## Blockers

### B1. The package cannot be consumed or indexed from where it lives
`Package.swift` is at `libs/swift/Package.swift`. The repository root (`github.com/wrodenbusch/metric-time`) has no `Package.swift`.

- SwiftPM can only depend on a package by URL when the manifest is at the repository root.
- The Swift Package Index only indexes root manifests.
- So `.package(url: "https://github.com/wrodenbusch/metric-time", from: "0.1.0")` does not work, and neither does an SPI listing.
- SwiftPM also needs bare semver tags (`0.1.0`) at the root. In a 22-language monorepo those tags would be shared with every other library.
- The README itself only documents a path dependency (`README.md:14-19`).

**Fix (pick one):**
1. **(Recommended)** Publish from a dedicated repository, for example `metric-time-swift`, made with `git subtree split --prefix libs/swift`. Tag `0.1.0` there. Have CI copy `vectors/vectors.json` into it, and change `Vectors.url` (`Vectors.swift:77-81`), which walks up five directories, to use a bundled resource or an environment variable.
2. Add a root `Package.swift` whose targets use `path: "libs/swift/Sources/..."`. This is not recommended: every consumer then clones a 2 GB working tree (apps, film, …), and the semver tags clash with other ecosystems.

Then add `.spi.yml` and update the README Install section to show the URL dependency.

### B2. Untrusted input crashes the process (precondition trap) instead of throwing
Confirmed by running:

- `try? EMTDuration(parsing: "-4000000000000.5d")`: **crashes** with `EMTDuration.swift:21: Precondition failed: EMTDuration overflow`.
- `JSONDecoder().decode([EMTDuration].self, from: #"["-4000000000000.5d"]"#)`: **crashes** the same way. Any app that decodes an `EMTDuration` from the network can be killed remotely.

Cause: `EMTInstant+Parsing.swift:203` only checks `days <= dayLimit`. The magnitude `(dayLimit, nanos > 0)` is then negated at `:211`. Prefix `-` (`EMTDuration.swift:191-195`) produces `wholeDays = -dayLimit - 1`, and `checkedWholeDays` traps on that.

Unary minus also traps on any parsed positive value with `wholeDays == dayLimit && nanos > 0` (`-(try EMTDuration(parsing: "4000000000000.5d"))`). So does `.magnitude`.

**Fix:**
- In `init(parsing:)`, throw `outOfSupportedRange` when `days == dayLimit && nanos > 0`. Equivalently, require the magnitude to be at most `dayLimit` days exactly. The range is then symmetric and negation can never trap.
- Add tests for `±4000000000000.5d`, also through `JSONDecoder`.
- Audit all `init(parsing:)` and `Decodable` paths for any `precondition` that input can reach. The instant paths look clean: probes of `mjd-4000000000000.5`, `1000000001@000` and very long digit runs all throw.

### B3. `Date(_, strategy: .emt)` breaks `format(parse(s)) == s` 40% of the time
`EMTParseStrategy.parse` (`Foundation+EMT.swift:212-214`) returns `instant.date()`, which uses `.nearest` rounding. The nearest `Date` is often a fraction of a microsecond *before* the boundary.

Measured across the 1000 milliday stamps of `2026@346`:
- `try Date(s, strategy: .emt).formatted(.emt.precision(3)) != s` in **400 of 1000** cases.
- Example: `2026@346.001` comes back as `2026@346.000`.

The doc comment at `Foundation+EMT.swift:123` and the README ("the start of that milliday") promise the opposite. This is the headline Foundation path.

**Fix:**
- Return `try EMTInstant(parsingURLForm: value).date(rounding: .up)`. The `.up` mode already exists for exactly this reason, and `testSchedulingAtMillidayBoundariesShowsTheNewReading` proves it works.
- Add a test: `Date(s, strategy: .emt).formatted(.emt.precision(p)) == s` for p = 3 and 5 over that sweep.
- Consider whether `Date(_ instant:)` (`:108-110`) should also default to `.up`. If it stays `.nearest`, document that `EMTInstant(Date(t))` may be one reading earlier than `t`.

### B4. The README still says no licence is granted, which contradicts the licence files
- `README.md:121` says: "Licence: not yet chosen by the project owner; no licence is granted by this file."
- `STATUS.md:83-84` says: "none chosen by the owner. No `LICENSE` file".

Both are wrong now. `LICENSE-MIT` and `LICENSE-APACHE` are present, and they are identical to the root copies from commit da6d34c. A README that explicitly says no licence is granted will scare off or legally block adopters.

**Fix:** replace both with "Licensed under either of MIT (`LICENSE-MIT`) or Apache-2.0 (`LICENSE-APACHE`) at your option", plus the usual contribution clause. Optionally add `// SPDX-License-Identifier: MIT OR Apache-2.0` headers to the source files.

## Should-fix

1. **`EMT.plusYears` / `adding(weekYears:)` trap instead of throwing** on large `years` (`EMT.swift:127`, `Int64(weekYear) + Int64(years)`). Confirmed: `try? EMTInstant.unixEpoch.adding(weekYears: Int.max)` crashes. The documentation promises `outOfSupportedRange`. **Fix:** use `addingReportingOverflow` and throw on overflow.
2. **EMTKit ships as a public product but is "app plumbing rather than a stable public API"** (`Package.swift:12`, `README.md:104-107`). It includes `ClockSetRunner.run`, which launches `/usr/bin/osascript … with administrator privileges` (`ClockSetting.swift:102-132`). The command string is safe: it is built only from digits and a full stop, so there is no injection. But a published library that can escalate privilege to set the system clock is a poor default surface for a 0.1, and it freezes app-specific types into SemVer. **Fix:** remove the `EMTKit` product from the published manifest (keep the target, or move it under `apps/`). At minimum, name it `EMTKitExperimental` and say "no stability guarantee" in its doc comment.
3. **The platform minimums are higher than the core needs** (`Package.swift:7`: iOS 17 / macOS 14 / watchOS 10 / tvOS 17). `EarthMetricTime` uses only `Duration`/`Clock` (iOS 16 / macOS 13) and `FormatStyle` (iOS 15 / macOS 12), and `Int128` is already gated with `@available`. Every adopter targeting iOS 16 is locked out. **Fix:** lower to `.iOS(.v16), .macOS(.v13), .watchOS(.v9), .tvOS(.v16)` and confirm on an Apple compiler. If EMTKit genuinely needs 17, that is another reason to split it out (item 2).
4. **Never built on an Apple platform or with Swift 6.0** (`STATUS.md:61-67`). That is honest, but it is a pre-tag gate for an Apple-ecosystem package. The `@available` gating of `Int128`, the `FormatStyle`/`ParseableFormatStyle` conformances and the platform minimums have only met the Linux compiler. **Fix:** run `swift build` with Xcode 16.0 (Swift 6.0, the manifest minimum) and `xcodebuild -scheme EarthMetricTime -destination 'generic/platform=iOS'` and `…watchOS` (arm64_32, 32-bit `Int`) before tagging. Record the results in STATUS.md.
5. **The naming and no-float source scan covers only one target** (`ArithmeticTests.swift:165`, `Sources/EarthMetricTime` only). EMTKit exposes public `Double` day fractions (`Reading.swift:70`, `MyDay.swift:149-150`). These are labelled "for drawing only" and are not instants, so they are acceptable under SPEC §4.5. But nothing guards EMTKit against a future `year` or a float instant. **Fix:** scan both targets, with an explicit allow-list for the two drawing fractions.
6. **The SPEC §4.1 test is thin.** The library has no validators, so `AdapterTests.swift:216-238` checks only `URLComponents`. **Fix:** also assert that `NSDataDetector` (`.link`), which is the thing that would auto-link a stamp on Apple platforms, finds no link in the three spec strings. Guard it with `#if canImport(Darwin)`. Alternatively, record in STATUS that this guard is untested on Linux.

## Nits

- `EMTInstant.init(from:)` falls back to `decode(Int64.self)` (`EMTInstant.swift:272`), so the JSON number `1.0` silently decodes as 1 ns (confirmed). JSON numbers above 2^53 also lose precision in many producers. Consider accepting only strings, or document the integer form as nanoseconds and exact only below 2^53.
- `EMTDuration(exactly: Duration)` rejects `days == dayLimit` (`Clock+EMT.swift:11`, `<`), while `init(parsing:)` and `.days()` accept it. Pick one boundary.
- Out-of-range `precision` traps rather than throwing (documented in `STATUS.md:78-79`). That is defensible Swift style, but `EMTFormatStyle` clamps. Note the asymmetry in the API documentation, not only in STATUS.
- `ClockSetRunner.Outcome.permissionDenied` / `cancelled` (`ClockSetting.swift:92-98`) match English substrings of tool output. This is brittle under localisation, so prefer exit codes (AppleScript −128 arrives as `osascript` exit 1 plus an error number).
- There is no CHANGELOG, no DocC catalogue and no `.spi.yml`. SPI renders DocC when `.spi.yml` declares `documentation_targets: [EarthMetricTime]`.
- The `Package.swift` comment header links to `https://earthmetrictime.com`. Make sure that domain is live and owned before publishing it in a manifest.
- `README.md:13` "Swift 6.0 toolchain or later" is unverified (see should-fix 4).

## Supply chain and security summary

- No dependencies, no `Package.resolved` committed (`.gitignore`), no build plugins, no unsafe pointers, no `@unchecked Sendable`.
- The only process execution is `ClockSetRunner`, with a fixed executable path and digit-only arguments.
- The real exposure is B2: a remotely triggerable crash through `Decodable`.
