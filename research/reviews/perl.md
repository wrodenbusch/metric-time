# Pre-release review: libs/perl (Time::EarthMetric 0.1.0)

**Verdict: READY AFTER FIXES.** The core arithmetic is correct and well tested. The CPAN tarball as
built today fails its own tests and does not ship its licence text.

Reviewed 2026-12-10 by an independent agent, read-only. What I ran: `prove -l t` on a temp copy (local
perl 5.38.2, all 4 files and 128 tests pass, 01-vectors loads all 6576 instants with pinned section sizes);
`make dist` and `make disttest` (fails, see B1); about 40 edge-case probes against the public API; a
metacpan lookup. I could not test perls older than 5.26: the official images for 5.10 to 5.20 cannot be
pulled, which matches STATUS.md.

## What is correct (checked, no action)

- Floor division: `_fdivmod` (`lib/Time/EarthMetric.pm:47`) corrects truncation under `use integer`. It is
  used for unix_day, weekday, week, quarter, epoch and from_epoch_ms. Negative instants floor correctly,
  for example `from_epoch(-1, 999_999_999)` gives unix_ns `-1`.
- Truncation: `_digits` does exact long division. Negative MJD formatting (`:392`) takes the ten's
  complement and carries correctly: `mjd-0.000000000000011575` for -1 ns at 18 digits is right.
- Earliest-instant parse rule: `_frac_parts` / `_frac_to_ns` (`:425-447`) and the negative-MJD branch
  (`:474-477`) match `_earliest` in the reference, including the up_ok and down_ok conditions. The
  `roundtrip` and `duration_roundtrip` vectors pass, and so does the 6576-row check at 11-14 and 18 digits.
- Math::BigInt boundaries: unix_ns, epoch_ms and diff_ns switch to BigInt below the int64 limit
  (106 000 days × 8.64e13 ≈ 9.16e18 < 9.22e18). The 1279 instants beyond 64 bits pass.
- Naming: there is no `year` method, and the test asserts it. `week_year` is used throughout.
- Durations match the reference, including the bytes form of `µd`. Formatting writes `ud`.
- No floats: from_unix_ns, from_epoch and the duration functions refuse NVs. `now` uses integer
  `gettimeofday`. epoch_ms returns a BigInt rather than a float beyond 64 bits.

## Blockers

**B1. `make disttest` fails: the tarball has no test vectors.** `MANIFEST` and `t/lib.pl:9`
`t/lib.pl` looks for `../../../vectors/vectors.json`, which is outside the distribution. In the
built tarball, `t/01-vectors.t` and `t/03-adapters.t` die with "No plan found". Every CPAN Testers report
would be a FAIL. STATUS.md line 9 says "the built tarball passes its own tests", but that was only true
with `EMT_VECTORS` set.
*Fix:* ship a copy at `t/data/vectors.json` (3.85 MB, 431 KB gzipped, which is acceptable). Make
`load_vectors` prefer `$ENV{EMT_VECTORS}`, then `t/data/vectors.json`, then the repository path. Add the file
to MANIFEST. Add a repository-side check (CI or `make dist` preflight) that the copy is byte-identical to
`vectors/vectors.json`. If the owner refuses to ship it, the two tests must `plan skip_all` when the file is
absent. That would mean the CPAN dist never runs the conformance suite, so shipping the copy is better.

**B2. The licence files are not in the distribution.** `MANIFEST` lists neither `LICENSE-MIT` nor
`LICENSE-APACHE`. Both exist in the directory but are left out of the tarball (confirmed with `tar tzf`).
MIT requires the notice to accompany copies.
*Fix:* add both files to MANIFEST.

**B3. The licence metadata says MIT only, and STATUS.md says there is no licence.** `Makefile.PL:11`
gives `LICENSE => 'mit'`, so META.json has `"license": ["mit"]`. `STATUS.md:63` still says "none chosen…
`LICENSE => 'restricted'`; there is no LICENSE file". No POD contains a LICENSE section.
*Fix:* CPAN::Meta::Spec v2 `license` is a list of licence strings. For a dual licence, list both and
state the "at your option" meaning in the documentation (the spec defers interpretation to the docs).
EUMM merges its `LICENSE` into the `META_MERGE` list. Setting both to `mit` duplicates it, and omitting
`LICENSE` adds `unknown`. The clean form, verified with EUMM 7.70, is:
```perl
LICENSE    => 'mit',
META_MERGE => { 'meta-spec' => { version => 2 }, license => ['apache_2_0'], ... },
```
That produces META.json `"license": ["mit","apache_2_0"]`, and META.yml (spec 1.4, single value) gets
`open_source`. Add to `Time/EarthMetric.pm` POD (and the two adapters):
`=head1 COPYRIGHT AND LICENSE` "Copyright 2026 Earth Metric Time contributors. Licensed under either of the MIT
licence or the Apache License 2.0, at your option." Rewrite the STATUS.md licence bullet.

## Should fix

**S1. Instants exist that cannot be formatted, and stringifying them dies.** `lib/Time/EarthMetric.pm:28`
sets `_MAX_UNIX_DAY = 365_250_000_000`. The last day of week-year 999 999 999 is unix day 365 241 780 473,
and the first day of week-year -999 999 999 is -365 243 219 162. About 8 million days at each end can be
constructed but not stamped: `from_unix_day(365_249_999_999)->stamp` dies "week_year out of range"
because `_resolve` (`:215`) calls the range-checked public `year_start`. The same happens to
`parse('999999999@363')->plus_days(400)`. Because `""` is overloaded to `stamp`, even interpolating such
an object into an error message dies.
*Fix:* derive the limits from the year range: max = `_year_start(_MAX_YEAR + 1) - 1`, min =
`_year_start(-_MAX_YEAR)`, computed once. Have `_resolve` call `_year_start`. Add tests at both edges.

**S2. Overloading `eq`/`ne`/`cmp` breaks Test::More and string comparison.** `:34-38`. Because `""` is
overloaded, users will write `is($t, '2026@346.53400')`. That dies with "can only compare a
Time::EarthMetric with another one" (verified). So does `$t eq $string` and `grep { $_ eq $str }`.
*Fix:* overload only `<=>` and `==`/`!=` for instants, and let `eq`/`ne`/`cmp` fall back to comparing
stamp strings (`fallback => 1` for those), or have `cmp` stringify when the other operand is not an
object. Note that `cmp` over 5-digit stamps is not instant order (it ignores sub-precision digits, and
negative and >9999 years sort wrongly). Document that `<=>` is the ordering.

**S3. The SYNOPSIS output is wrong.** `lib/Time/EarthMetric.pm:606-608`:
`from_epoch(1796906937)` prints `2026@346.533` and `533emt`, not `.534`/`534emt` (verified; the `.534`
instant is 1796906937.6 s). *Fix:* use `from_epoch(1796906937, 600_000_000)` or change the comments to
533.

**S4. format_duration accepts input that from_unix_ns refuses.** `:533-537`. Non-native input goes
straight to `Math::BigInt->new`, which accepts `'0x10'`, `' 5'`, `"5\n"`, `'+5'` and `'1_000'` (all
verified to format without error). `from_unix_ns` deliberately refuses these (`t/02-api.t:36`).
*Fix:* when `$ns` is not a reference, require `/\A-?[0-9]+\z/` before creating the BigInt, as `_split_ns`
does.

**S5. The version string format.** `$VERSION = '0.1.0'` is a dotted-decimal version without a leading
`v`. META shows `v0.1.0`, which numifies to 0.001. That is legal, but this form is the common CPAN
trap: a later `0.01` or `0.002` would sort *above* it. The owner intends "0.1". *Fix:* pick one scheme
now. Either use decimal `'0.1'` (later `'0.2'`, `'0.11'`…) or use explicit `'v0.1.0'` everywhere and
always. Keep the three `$VERSION`s in sync.

**S6. STATUS.md is inaccurate.** Line 9 claims disttest passes (see B1). Line 63 contains the stale
licence text (B3). Line 62 says "Decide before publishing whether to ship a copy" of the vectors: that
decision is still open and blocks release. Update STATUS.md after the fixes and re-run `make disttest`
in a clean perl image with no `EMT_VECTORS` set.

**S7. The POD is thin for CPAN.** The main POD has no VERSION, LICENSE or BUGS/REPOSITORY section, and it
points readers to `STATUS.md`, which is not installed (`:707`). `Time::EarthMetric::TimePiece` has only
NAME and SYNOPSIS. `::DateTime` has no AUTHOR or LICENSE. METHODS are listed as names only, without
return types. For example, `unix_ns` returns a *string*, `diff_ns` returns an int or a BigInt, and
`parse_duration` returns an int or a BigInt; these mixed return types deserve an explicit line each.
*Fix:* add the sections, move the Email::Valid finding into the POD, and add
`resources => { repository => ..., bugtracker => ... }` to META_MERGE.

## Nits

- `MANIFEST:1` ships `.gitignore`. Remove it from MANIFEST, or add a `MANIFEST.SKIP`.
- `Makefile.PL`: `TEST_REQUIRES` needs EUMM ≥ 6.64. Add `CONFIGURE_REQUIRES => { 'ExtUtils::MakeMaker' => '6.64' }`.
  `MIN_PERL_VERSION 5.010` is untested below 5.26 (STATUS admits this). CPAN Testers will settle it, but
  `JSON::PP` and `Math::BigInt 1.999717` are not core on early perls, so README's "only core modules" is
  inaccurate there.
- `from_unix_ns(Math::BigFloat->new('15e17'))` is refused because BigFloat is not a BigInt subclass.
  This is acceptable; document "Math::BigInt (not BigFloat)".
- `plus_weeks('999999999999999999')` dies with "days must be an integer" because 7×n overflows to an NV
  first. The message is misleading. Range-check `n` first.
- `sub time` (`:384`) shadows the builtin name inside the package. It is harmless now, but any future
  bare `time` in the module resolves to CORE with an "Ambiguous call" warning.
- `Time::EarthMetric::DateTime.pm:24`: `$dt->nanosecond % 1_000_000_000` is a no-op. DateTime already
  keeps 0..999_999_999.
- `LICENSE-APACHE:190` still contains the `[yyyy] [name of copyright owner]` appendix template. That is
  standard and fine, but do not "fill it in" by mistake.

## SPEC §4 guards

These are met for a library with no validators of its own. `looks_like_stamp` is anchored with `\z`
(rejects a trailing `\n`). `t/04-guards.t` pins that Email::Valid *accepts* the three stamps by default, and
that `-tldcheck` rejects them. `url()` writes `%40`. `restricted()` is the only `@`-free form. No API
returns a float day count (§4.5).

## Security

No issues found. There is no string eval, no file I/O in lib, and no shell. Every parse regex is anchored
`\A…\z` with linear patterns. Year and MJD digit counts are capped before arithmetic. The integer part of
`parse_duration` is unbounded, but a 200 000-digit input parses in 0.08 s, so it is not a practical DoS.
Error messages echo the input, which is fine for a library.

## CPAN namespace

`Time::EarthMetric` appears free: `fastapi.metacpan.org/v1/module/Time::EarthMetric` returns 404, and there is no
release of distribution `Time-EarthMetric`. Read-only lookup, 2026-12-10. PAUSE assigns the namespace on
first upload. No pre-registration is needed.
