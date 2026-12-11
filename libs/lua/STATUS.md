# Status — Lua library (`libs/lua`)

`emt.lua` 0.1.0 implements SPEC draft 7 in full, including decimal duration units (deci, centi, milli,
micro), durations and dates in words, moons and recurrences, and passes every section of the shared
vectors with 0 failures and 0 skipped rows on Lua 5.1, 5.2, 5.3, 5.4 and LuaJIT 2.1 (539,594 checks on
each); whole numbers are integers on 5.3/5.4. The rockspec installs
from a git source with `luarocks install` (tested from a local clone); the package is not yet
published on LuaRocks.

Everything below was run on Linux x86-64 on 2026-12-11, in a throwaway container built from the official
`debian:stable-slim` image with Debian's interpreters (Lua 5.1.5, 5.2.4, 5.3.6, 5.4.7, LuaJIT 2.1) and
LuaRocks. There is no official Lua image.

## Verified

| What | How | Result |
|---|---|---|
| Shared vectors (`spec_version` 1.0-draft7, checked against `emt.SPEC_VERSION`), read at run time from `../../vectors/vectors.json` by a small JSON reader in `test/json_min.lua` (no converted copy is committed) | `lua test/run.lua` under each of the five interpreters | **6576 of 6576 instants pass field-for-field, 0 skipped**, on all five; all 29 `parse_ok`, 41 `parse_bad`, 3 `parse_url_ok`, 9 `time_ok`, 17 `time_bad`, 863 `years`, 9 `plus_years`, 9 `durations`, 407 `roundtrip`, 27 `duration_ok` (including `1dd`, `2cd`), 26 `duration_bad`, 200 `duration_roundtrip`, 1000 `spoken`, and the draft 6 sections: 377 `words` (labels, all six styles written, five read back, plus "Autumn"), 17 `words_bad`, 60 `recur_quarter`, 25 `recur_year`, 60 `next_quarterly`; and the draft 7 sections: 5 `units` (the constants), 52 `duration_units` (formatted in dd and cd at three precisions each, and parsed back), 50 `duration_words` (14 forms each, written and read back), 19 `duration_words_ok`, 24 `duration_words_bad`, 377 `moons` (labels, written, read back), 14 `moons_bad`. **539,594 checks on each interpreter, 0 failures**; the counts are identical because the random property draws are now exact on doubles and integers alike. |
| Integers on 5.3/5.4 | same runs: every field of every instant, `fields()`, `year_start`, `year_length`, `parse_time`, `to_time`, `plus_years` and the labels are compared as text (`"346"`, not `"346.0"`) and checked with `math.type` | pass. The same test run against the previous library gives 60,922 failures on 5.4, so it detects the old behaviour. |
| Independent calendar check | same runs | ISO week-year, week and weekday agree with the C library's `os.date("!%G %V %u")` for the 5110 rows in years 1970–9000 (the range tried). |
| Properties | same runs | 20,000 random instants × random precision 0–18 × stamp, restricted and MJD: parse(format) lands in the interval, exactly from 14 digits; format(parse(s)) == s. |
| Behaviour and SPEC §4 guards | same runs | arithmetic with numbers and with decimal strings beyond int64, comparison metamethods, range limits, precision limits, durations of 40 digits formatted and re-parsed, recurrence edge cases, `emt.is_stamp` on the spec examples (and that a typical e-mail pattern does match a stamp). |
| Cross-language | `python3 libs/cpp/tests/crosscheck.py --n 50000 --seed 3 lua=<driver>` with `bin/emt.lua batch` under each interpreter | **105,689 of 105,689 answers identical to `reference/emt_ref.py` on each of the five**, every operation of the shared protocol (now including `yearinfo` and `fromfields`); 5000 of 5000 Lua-formatted stamps parse back identically. The words functions and the dd/cd units are not part of the shared protocol; the vectors cover them. |
| LuaRocks | the shipped rockspec with its URL pointed at a local clone named `metric-time` and a `lua-v0.1.0` tag made in that clone: `luarocks lint`, `luarocks install` on Lua 5.1 and 5.4, `luarocks make`, `luarocks pack` | lint passes; install succeeds on both; the installed module and the `emt-lua` command work; `LICENSE-MIT` and `LICENSE-APACHE` are installed in the rock's `doc/` directory. |
| Command-line script | `lua bin/emt.lua …` by hand and through the cross-check | works, including `-form words`, `-form display` and `-form moon`. |

## Not verified

- Installing from the real GitHub URL: the tag `lua-v0.1.0` does not exist yet (the owner creates it at
  release). Nothing has been uploaded to LuaRocks.
- Any Lua on Windows or macOS. Interpreters built with non-default number types (for example 32-bit
  integers or single-precision floats) will not work and were not tried.
- `emt.now()` has one-second resolution (that is `os.time()`); it was only checked to be plausible.
- `os.date("!%G")` is not used by the library, only by the tests.

## Before publishing (owner)

- Create and push the tag `lua-v0.1.0` on the release commit (the rockspec builds from exactly that tag).
- Replace the maintainer field (`TODO(owner)` in the rockspec) with a real name and e-mail if wanted.
- Upload with a LuaRocks account and API key. **Recommended: `luarocks upload --skip-pack
  earthmetrictime-0.1.0-1.rockspec`.** A packed source rock of a git source contains the whole
  repository (measured: 15.8 MB, including `film/`, `apps/`, `research/` and the
  agent briefs); with `--skip-pack` only the rockspec is uploaded and `luarocks install` clones the
  tagged repository instead. The alternative is a release tarball of `libs/lua` alone as `source.url`.

## Deliberate limits (differences from the unbounded reference)

- Week-years are limited to −999,999,999…999,999,999; precision to 0–18 fraction digits.
- Numbers passed as nanoseconds must be whole and no larger than 2^53; use decimal strings beyond.
  Durations as decimal strings have no limit, in either direction.
- The recurrence functions take whole numbers; out-of-range values return `nil` and a message, as the
  rest of the library does for invalid data.

## Licence

Dual-licensed MIT OR Apache-2.0; see `LICENSE-MIT` and `LICENSE-APACHE`. `emt.lua` carries an SPDX line,
so a copy of the single file keeps its licence.
