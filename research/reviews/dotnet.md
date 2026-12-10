# Pre-release review: `libs/dotnet` (EarthMetricTime 0.1.0 for NuGet)

**Verdict: READY AFTER FIXES.** The calendar and text core is a faithful port of the reference and passes the whole vector suite. Two things block publishing: the `EarthMetricTime.NodaTime` package has no licence metadata, and `EmtDuration` silently loses its value when serialised to JSON. After that, fix the stale README/STATUS text and add repository metadata.

Reviewed 2026-12-10 against SPEC.md 1.0 draft 5, `reference/emt_ref.py` and `vectors/vectors.json` (`1.0-draft5`). Every test, pack and probe below ran in a temporary copy (`/tmp/dnrev-*`) inside `mcr.microsoft.com/dotnet/sdk:8.0`. Nothing in the repository was changed.

## What was verified

- `dotnet test -c Release`: **41/41 passed in both test projects** (net8.0 build; netstandard2.0 build run on .NET 8). The tests load the whole `vectors.json` from the repo root (`tests/EarthMetricTime.Tests/Vectors.cs:17-28`, which walks up to the folder holding `SPEC.md`). The detailed log prints `instants rows checked field-for-field: 6576 of 6576, skipped 0`. Section counts in STATUS.md (29/41/3/9/17/863/9/9/407/17/20/200/1000) match the vector file.
- **Floor division:** `EmtCalendar.FloorDiv/FloorMod` (long and BigInteger) are correct and used for every signed division. Day/ns splitting, weekday, `CivilYear` and `YearStart` use the same Hinnant algorithm as the reference.
- **Truncation:** `FractionDigits`, `ToMjd` and duration `ToString` all floor non-negative quantities. No rounding anywhere. Probes: `MaxValue.ToStamp(18)` = `999999999@363.999999999999988425`, `mjd-0.750` round-trips.
- **Parse rule:** the regexes are character-for-character identical to the reference (`EmtInstant.Text.cs:21-23`, `EmtDuration.cs:27-28`, using `[0-9]` and `\z`). `Earliest()` (`EmtInstant.Text.cs:202-208`) equals `_earliest` at resolution 1 and generalises correctly to the 100 ns tick. The canonical-year, `-0000`, negative-zero MJD and short-year (`2025@364`) checks match. `TryParseUrl` replaces only the first `%40`, as the reference does.
- **Naming:** no public `Year` member (reflection test plus my own read). `WeekYear` is documented as non-Gregorian.
- **No floats:** no `double`/`float`/`decimal` in the public API (reflection test plus read).
- **Range:** week-years ±999 999 999, stated in the docs. The vectors (−5000…20000) are fully covered, with no skips.
- **Package id:** `EarthMetricTime` and `EarthMetricTime.NodaTime` both return 404 from `api.nuget.org/v3-flatcontainer`, and search has 0 hits. Both names appear to be free. No prefix reservation exists.
- **README example:** run verbatim under `ar-SA` culture. It prints `(2026, 346, 3, 49, 3)` and `2026@346.534 534emt` as documented.

## Blockers

1. **`src/EarthMetricTime.NodaTime/EarthMetricTime.NodaTime.csproj:3-15`: no licence on the NodaTime package.** The packed nuspec has no `<license>` element; only the core csproj got `PackageLicenseExpression` in commit da6d34c. Published as is, nuget.org shows it as unlicensed, which legally means all rights reserved.
   *Fix:* add `<PackageLicenseExpression>MIT OR Apache-2.0</PackageLicenseExpression>` and `<PackageTags>`. Better still, move all shared package metadata (Version, Authors, licence, URLs, LangVersion) into a `libs/dotnet/Directory.Build.props` so the two packages cannot drift apart again.

2. **`src/EarthMetricTime/EmtDuration.cs:21`: `EmtDuration` round-trips through System.Text.Json as zero, with no error.** `EmtInstant` has a converter attribute but `EmtDuration` has none, so STJ serialises its `BigInteger` property field by field. Measured:
   `JsonSerializer.Serialize(EmtDuration.FromDays(1))` gives `{"Nanoseconds":{"IsPowerOfTwo":false,"IsZero":false,"IsOne":false,"IsEven":true,"Sign":1}}`, and deserialising that gives `0.000d`. The same happens inside any record or DTO that has an `EmtDuration` property. This is silent data loss in the first thing an ASP.NET user would try. STATUS.md:117 says "There is no JSON converter for `EmtDuration`" but does not mention that the default behaviour is corrupt rather than absent.
   *Fix:* add `[JsonConverter(typeof(EmtDurationJsonConverter))]`. It should write a lossless string, `d.ToString(EmtDurationUnit.Days, 14)` or more (14 fraction digits are exact per SPEC §3), and read with `EmtDuration.TryParse`, throwing `JsonException` on failure and on non-string tokens. Add a round-trip test over `duration_roundtrip`.

## Should-fix

3. **`src/EarthMetricTime/EmtDuration.cs:82`: quadratic CPU on long input (denial of service).** The duration regex accepts an unbounded integer part, and `BigInteger.Parse` on .NET 8 is super-linear. Measured: 1 M digits takes 2.3 s and 2 M digits takes 7.9 s inside `EmtDuration.TryParse`. The stamp, MJD and time parsers stay under 40 ms at 2 M digits because they check lengths before `BigInteger.Parse` (`EmtInstant.Text.cs:239, 257`). A web API that binds a duration from a query or body can be pinned at 100 % CPU by one large request.
   *Fix:* before parsing, reject any integer part longer than a fixed bound (for example 30 digits, which is already far beyond any instant range; document it as a library limit the way the ±999 999 999 year limit is), or cap `s.Length`. Add a test with a 1 M-digit input that returns false quickly.

4. **`README.md:14`: "(Not yet published to nuget.org; build with `dotnet pack` from this directory.)"** This README is packed into both nupkgs and becomes the nuget.org page, where the line is false on the day of release. The same page also carries repo-relative instructions: `README.md:132-135` "Build and test" mounts `../..`, and "See `STATUS.md`" points to a file that is not in the package.
   *Fix:* delete line 14. Move the build/test section to STATUS.md or a CONTRIBUTING file, or make links absolute to the Forgejo/GitHub repo. Say which spec draft 0.1 implements ("implements SPEC 1.0 draft 5; the spec may still change"), because the spec is a draft and 0.x consumers need to know that.

5. **`STATUS.md:125`: stale licence statement.** It says "Licence: none chosen by the owner, so the packages carry no licence metadata (NuGet will warn on publish)". That is now false for the core package, and becomes false for NodaTime once blocker 1 is fixed. *Fix:* replace it with "MIT OR Apache-2.0 (`PackageLicenseExpression`)" and re-run and re-date the STATUS numbers after the fixes.

6. **Both csproj files: no repository metadata, no symbols, no deterministic CI build.** The nuspec has an empty `<repository type="git" />`. There is no `RepositoryUrl`, no SourceLink, no `.snupkg` and no `ContinuousIntegrationBuild`, so the published DLLs cannot be traced to a commit.
   *Fix:* add `<RepositoryUrl>` (the canonical public repo), `<PublishRepositoryUrl>true</PublishRepositoryUrl>`, `<IncludeSymbols>true</IncludeSymbols>`, `<SymbolPackageFormat>snupkg</SymbolPackageFormat>` and `<EmbedUntrackedSources>true</EmbedUntrackedSources>`. Pack with `-p:ContinuousIntegrationBuild=true`. Optionally add a `PackageIcon` and a `<Copyright>`.

7. **`EarthMetricTime.NodaTime.csproj:14`: the NodaTime package ships the core README.** Its nuget.org page then describes the core package and tells users to install packages they already have. *Fix:* give it a short README of its own: what it adapts, the range (NodaTime years −9998…9999, `OverflowException` outside), and a three-line example.

8. **Overflow exceptions are inconsistent and sometimes name the wrong parameter.** `EmtInstant.cs:188` (`Plus(EmtDuration)`) past the range throws `ArgumentOutOfRangeException` naming `unixNanoseconds`, a parameter the caller never passed. `PlusDays(long.MaxValue)` (`EmtInstant.cs:173`) throws `OverflowException`, while `PlusDays(1)` at `MaxValue` throws `ArgumentOutOfRangeException(unixDay)`. `ToUnixMilliseconds()` at `MaxValue` throws `OverflowException`. Callers cannot write a single catch.
   *Fix:* arithmetic that leaves the supported range should throw `OverflowException` (the BCL convention, as `DateTimeOffset.AddDays` does with `ArgumentOutOfRangeException`; pick one) with a clear message, and the choice should be documented in XML docs.

## Nits

9. **`EmtInstant.cs:223`: invalid `YearOverflow` values are treated as `Throw`.** `PlusYears(1, (YearOverflow)7)` throws instead of rejecting the argument. Validate with `if (overflow != Clamp && overflow != Throw) throw new ArgumentOutOfRangeException(nameof(overflow))`.

10. **`EmtInstant.Text.cs:120-124`: format strings accept zero-padded digits.** `"S05"` is accepted as `S5`. This is harmless but undocumented. Accept only `[1-9]?[0-9]` without a leading zero, or document it.

11. **`EmtDuration` is missing interfaces that `EmtInstant` has.** It lacks non-generic `IComparable` (so it does not sort in non-generic collections), `ISpanFormattable` and `IParsable` parity checks. `EmtInstant` lacks `ISpanParsable<T>`. None of these are needed for 0.1; they are listed in STATUS.

12. **Regexes have no explicit match timeout** (`EmtInstant.Text.cs:20-23`, `EmtDuration.cs:27`). If a host sets the AppDomain `REGEX_DEFAULT_MATCH_TIMEOUT`, `TryParse` could in principle throw `RegexMatchTimeoutException`. The patterns are linear, so pass `Regex.InfiniteMatchTimeout` explicitly. On net8.0 consider `[GeneratedRegex]` to avoid `RegexOptions.Compiled` start-up cost.

13. **`EarthMetricTime.csproj:19-21`: netstandard2.0 consumers inherit a System.Text.Json 8.0.5 dependency because of the converter attribute.** 8.0.5 contains the fixes for CVE-2024-30105 and CVE-2024-43485, so it is acceptable. Note it in the README, and bump it when STJ 8.x/9.x servicing releases appear.

14. **`TryFormat` allocates** (`EmtInstant.Text.cs:149-159`). This is documented in STATUS and fine for 0.1.

15. **`ToString(string? format, IFormatProvider? formatProvider = null)` has an optional parameter on an interface implementation** (`EmtInstant.Text.cs:116`). It works, but analyzers flag it (CA1068-adjacent). An explicit `ToString(string format)` overload is the idiomatic form.

## SPEC §4 guards

- §4.1: the library has no e-mail/URL validators of its own. Tests pin that the BCL's `EmailAddressAttribute` and `MailAddress.TryCreate` **accept** the three stamps, and the README warns about it and offers `LooksLikeStamp`. `LooksLikeStamp` is true only for `@` forms (`2026emt346.5` → false), which is the right scope for screening e-mail fields. It is purely shape-based (`2026@999` → true), which is fine for its purpose.
- §4.2: `ToUrl` emits `%40`. `ParseUrl` accepts `%40` or `@`, as in the reference. The README warns against putting a stamp after `//`.
- §4.3: the JSON converter writes the stamp as a string field, and the README repeats "keep an ISO 8601 timestamp alongside".
- §4.4: `ToRestricted` is the only alternative form.
- §4.5: no floats. Integers are `long`/`BigInteger`; strings are decimal.

These guards are complete for a library.

## Security and supply chain

- Runtime dependencies are only `System.Text.Json 8.0.5` (netstandard2.0) and `NodaTime 3.2.0`, both current and patched. Test-only dependencies (xunit 2.9.2, Test.Sdk 17.11.1) are not packed.
- The packages contain no build scripts, `.targets`, native code or install hooks. The nupkg holds only `lib/{net8.0,netstandard2.0}/*.dll|xml`, the nuspec and the README.
- `tests/package-smoke/*.sh` runs only inside a throwaway SDK container, uses a `--rm` container and a private package cache, and maps `EarthMetricTime*` to the local folder via `packageSourceMapping`, so it cannot pull a squatted package. That is good practice. It does `chown -R` on the mounted `libs/dotnet` as root, which is acceptable.
- Input handling: all parsers are strict, anchored and ASCII-only. Unicode digits and trailing newlines are rejected (probed). The one resource issue is finding 3.
- Packages are not signed. That is normal for nuget.org 0.x (the repository signs). Consider reserving the `EarthMetricTime` prefix on nuget.org after the first push.
