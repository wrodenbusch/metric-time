# Pre-release review: Elixir library `libs/elixir` (`:earth_metric_time` 0.1.0)

**Verdict: READY AFTER FIXES.** The core is correct: it matches the reference and passes every vector. What needs fixing is all packaging and documentation (install text, links, docs tooling, a stale STATUS.md). None of it touches the arithmetic. About an hour of work.

Reviewer: independent agent, 2026-12-10. Read-only. Every build ran in a throwaway copy under `/tmp` inside the official `elixir` image. Nothing was published.

## What I ran

| Check | Result |
|---|---|
| `mix format --check-formatted`, `MIX_ENV=test mix compile --warnings-as-errors` (Elixir 1.20.5 / OTP 29) | clean |
| `mix test` (1.20.5 / OTP 29) | 33 passed (18 doctests, 15 tests), 1 excluded (Postgres). Output: "instants: 6576 of 6576 rows pass field-for-field, 0 skipped; 6384 round-tripped through DateTime…, 192 outside DateTime's range" |
| `mix test` on **Elixir 1.18.6 / OTP 28** (`elixir:1.18-otp-28`, pulled and then removed) | 18 doctests, 16 tests, 0 failures. So the `~> 1.18` floor holds, and the regexes stored in module attributes work on OTP 28 |
| Vector coverage | `test/vectors_test.exs` reads `../../vectors/vectors.json` directly (not a copy) and asserts the row count of every section. The counts match the file exactly: instants 6576, parse_ok 29, parse_bad 41, parse_url_ok 3, time_ok 9, time_bad 17, years 863, plus_years 9, durations 9, roundtrip 407, duration_ok 17, duration_bad 20, duration_roundtrip 200, spoken 1000. No section is skipped |
| `mix hex.build` | builds `earth_metric_time-0.1.0.tar`. Files: lib/**, .formatter.exs, mix.exs, README.md, LICENSE-APACHE, LICENSE-MIT. Licences: MIT, Apache-2.0. Deps: ecto and jason, both optional |
| `mix docs` | **fails**: "The task "docs" could not be found" (ex_doc is not a dependency) |
| hex.pm name | `GET https://hex.pm/api/packages/earth_metric_time` returns 404, so the name looks free (so does `emt`) |
| Hostile input | parsing a duration or MJD with 200,000 digits takes about 19 ms and returns cleanly. A 200,000-digit zero year is rejected in 2 ms. A trailing newline and full-width digits are rejected |

## Correctness against SPEC.md and `reference/emt_ref.py`

I found nothing wrong. Line by line:

- **Floor division.** `Integer.floor_div/2` and `Integer.mod/2` are used everywhere a value can be negative (`lib/earth_metric_time.ex` around lines 62–90, 264, 266, 368, 435). `div/rem` appear only on values that cannot be negative: `day`, `ns_of_day`, `abs(...)` magnitudes, millidays. Safe.
- **Truncation.** `frac_digits` floors. `mjd` floors and then prints the sign and magnitude, which gives `mjd-0.750` for 06:00 on 1858-11-16, as the spec requires. `format_duration` truncates toward zero and drops `-` when the value truncates to zero. All three match the reference.
- **Earliest-instant parse rule.** `earliest/2` (line ~484) is the reference's `_earliest`, rearranged. It is used for stamps, MJD, time alone and duration magnitudes, and the 407 roundtrip rows plus the 200 duration_roundtrip rows exercise it.
- **Strictness.** The regexes are byte-identical to the reference's. Leading-zero years, `-0000`, a leading zero in the MJD whole part, `mjd-0` and non-ASCII digits are all rejected. `parse_url` replaces only the first `%40`, as the reference does.
- **Range.** Week-years are limited to ±999,999,999. Out-of-range input returns `{:error, :out_of_range}` from `parse/new/from_unix_ns` and raises in `add`. STATUS.md documents this as a deliberate departure from the unbounded reference, which is fine.
- **`week_year` naming.** There is no `year` function or field anywhere. The `fields/1` map key is `week_year`.
- **No floats** in `lib/`. The SPEC §4.5 rule holds.

## Findings

### Blockers (fix before `mix hex.publish`)

1. **`README.md:11-12` says the package is not on Hex.** It tells users to depend on `{:earth_metric_time, path: "libs/elixir"}`. That is the first thing anyone sees on hex.pm and hexdocs.
   *Fix:* `{:earth_metric_time, "~> 0.1"}`, keeping the path form as a secondary "from a checkout" note.

2. **`mix.exs` has no ex_doc, so the default `mix hex.publish` fails at the docs step** and no hexdocs page is produced. (`mix hex.publish package` would go through, but leaves the package without docs.)
   *Fix:* add `{:ex_doc, "~> 0.34", only: :dev, runtime: false}` and `docs: [main: "readme", extras: ["README.md"]]`. Then run `mix docs` once and check that the 18 doctest examples render.

3. **`mix.exs:20-21`: `source_url` points at the website, and `links` has no source repository.** The repository `github.com/wrodenbusch/metric-time` is public (HTTP 200). Hex and ex_doc use `source_url` for "View Source" links, and here those would lead to the website.
   *Fix:* `source_url: "https://github.com/wrodenbusch/metric-time"`, add `source_url_pattern` or `docs: [source_url_pattern: ".../blob/v0.1.0/libs/elixir/%{path}#L%{line}"]` (the package sits in a subdirectory, so the default pattern is wrong), and add `"GitHub" => ...` to `links`. Also check that the package-name and source-link choices are what the owner wants made public.

### Should-fix

4. **`STATUS.md:36-39` still says there is no licence** ("`licenses: []` and there is no LICENSE file, so the package cannot be published"). That is now false: `LICENSE-MIT` and `LICENSE-APACHE` exist and `mix.exs` declares both.
   *Fix:* replace the section with "Dual-licensed MIT OR Apache-2.0 (LICENSE-MIT, LICENSE-APACHE)". Also add a licence line to README.md, because STATUS.md is not shipped in the package.

5. **`STATUS.md:25-26` says Elixir 1.18 and 1.19 were never tried.** 1.18.6 / OTP 28 now passes (see above).
   *Fix:* record it. Consider a CI matrix of 1.18/OTP 27, 1.18/OTP 28 and latest.

6. **Relative links break on hex.pm and hexdocs.** `README.md:6` links to `../../SPEC.md` and `README.md:68` links to `STATUS.md`, which is not in the package files list.
   *Fix:* use absolute GitHub URLs, or add `STATUS.md` to `package: [files: ...]` and `docs: [extras: ...]`.

7. **The `Inspect` output is not "the shortest stamp" (`lib/earth_metric_time.ex:658` comment, README adapters table line 48).** It prints all 18 digits with trailing zeros removed, so a typical instant inspects as `~E[2026@346.534120000000011574]`. The 14-digit `~E[2026@346.53412000000001]` already parses back to exactly the same instant (verified). That makes the docs claim false, and IEx/log output noisier than it needs to be.
   *Fix:* either try precisions 0..14 and take the first p with `parse!(stamp(t, p)) == t` (14 always succeeds, per SPEC), or correct the wording to "the 18-digit stamp with trailing zeros removed". The first is better, because inspect output is what people see in IEx.

8. **The `plus_years/2..4` overload is confusing (`lib/earth_metric_time.ex:138-160`).** The positional arguments mean different things depending on the type of the first one. On an instant, `plus_years(t, n, :error, :whatever)` silently ignores the 4th argument. A bad mode, or a week-year outside the range, raises `FunctionClauseError` instead of returning an error tuple.
   *Fix (API, cheap to do before 0.1 and hard after):* split the two jobs: `plus_years(t, n, opts \\ [overflow: :clamp])` for instants and `plus_years_fields(week_year, day, n, opts)` (or a `{week_year, day}` tuple as the first argument) for fields. Return `{:error, :out_of_range}` for out-of-range week-years.

9. **No CHANGELOG.md.** Hex's default file list picks one up automatically. It is worth having from 0.1.0.

### Nits

10. `lib/earth_metric_time.ex:211-214`: the doc "The earliest and latest representable instants" sits on `min/0`, while `max/0` is `@doc false`, so `max` is missing from the docs. Document both.
11. Several public functions have no `@spec`: `date/1`, `restricted/2`, `url/2`, `short/2`, `time/2`, `clock/2`, `mjd/2`, `unix_ns/1`, the field accessors, `min/0`, `max/0`. Also `fields/1` returns `:: map`, which is loose. Define a `@type fields` map type. Dialyzer was never run (STATUS says so).
12. `year_start/1`, `year_length/1` and `long_year?/1` raise `FunctionClauseError` outside ±999,999,999 rather than a clear `ArgumentError`.
13. `lib/earth_metric_time/cli.ex:14,32`: a non-integer `-p` value raises from `String.to_integer` *outside* the `try`, so the user sees a stack trace instead of `emt: …`. Move `options/3` inside the `try`, or validate it.
14. Phoenix: there is no `Phoenix.HTML.Safe` implementation, so `<%= t %>` in a HEEx template raises `Protocol.UndefinedError`. SPEC §4.1 asks for stamps in `<time>`/`<code>` in HTML. An optional implementation rendering `<time datetime="ISO-8601">2026@346.53412</time>` would follow the guard naturally. This is a feature, so it can wait for 0.2, but README could mention `to_string/1`.
15. `mix.exs`: `ecto ~> 3.11` is declared, but only 3.15 was tested (mix.lock). The lower bound has never been tested. Either test 3.11 or raise the floor.
16. `from_datetime/1` ends in `from_unix_ns!/1` and so could in principle raise. It cannot in practice, because `DateTime` covers years ±9999. Fine as is.

## SPEC §4 guards

- §4.1: `stamp?/1` exists. `test/earth_metric_time_test.exs:132-140` asserts the three spec examples are stamps and shows `URI.parse` reads a stamp after `//` as userinfo plus host. The library ships no e-mail, URL or mention validator of its own, so nothing else needed testing. README and moduledoc tell users never to auto-link a stamp.
- §4.2: `url/2` matches `URI.encode_www_form/1` (tested). The docs warn against putting a stamp after `//`.
- §4.3: no logger integration ships, so nothing applies. A one-line README note would help: keep ISO 8601 in log timestamps and carry the stamp as a metadata field.
- §4.4: `restricted/2` only.
- §4.5: integers only. JSON and Jason encode the 18-digit string, and Ecto stores `timestamptz` or `bigint`.

## API design and idiom

These parts are good and should be kept:

- The single-field struct `%EarthMetricTime{unix_ns: integer}` with `@enforce_keys`.
- `{:ok, _} | {:error, atom}` plus bang variants raising `ArgumentError`.
- `compare/2`, which makes `Enum.sort(list, EarthMetricTime)` work.
- `String.Chars` and `Inspect` implementations.
- The `~E` sigil checked at compile time, in a separate module that has to be imported on purpose. `~E` is free in current Elixir and Phoenix, and keeping it opt-in avoids the old Phoenix.HTML clash.
- The optional-dependency protocol implementations behind `Code.ensure_loaded?`.
- Ecto types for both `timestamptz` (sortable, floored to microseconds) and `bigint` (exact).

The one design change worth making before 0.1 is item 8.

## Security and supply chain

- There are no runtime dependencies. `ecto` and `jason` are optional, and `ecto_sql` and `postgrex` are test-only and do not appear in the package metadata. `mix.lock` pins hashes for everything from hexpm. There are no compile-time hooks, no `priv/`, no NIFs and no network access.
- Parsing is anchored (`\A…\z`) and length-bounded where it matters. The unbounded-digit paths (MJD whole part, durations) were measured at about 19 ms for 200 KB of input, so I see no practical denial-of-service risk. Callers taking untrusted input should still cap the length upstream.
- `EarthMetricTime.CLI` ships in the package and calls `System.halt/1`. That only matters if a host application calls `CLI.main/1`, which it has no reason to do. Acceptable, but consider `@moduledoc false` or noting that it is escript-only.
- `String.to_existing_atom` in the CLI only runs on values already filtered by a guard. Safe.
