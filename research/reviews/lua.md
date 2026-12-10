# Pre-release review: `libs/lua` (emt.lua 0.1.0)

**Verdict: READY AFTER FIXES.** The arithmetic is correct and well tested. It cannot be released as it stands: the rockspec does not install from a git URL, and on Lua 5.3/5.4 every field comes back as a float (`2026.0`, `346.0`), which contradicts the README.

Reviewed 2026-12-10 against SPEC.md draft 5, `reference/emt_ref.py` and `vectors/vectors.json`. Read-only review; nothing in the repository was changed.

## What I ran

- `test/run.lua` under Debian's Lua 5.1.5, 5.2.4, 5.3.6, 5.4.7 and LuaJIT 2.1, in a throwaway image that has since been deleted. Every interpreter reported 0 failures (405,547 checks on 5.1/5.2/LuaJIT, 405,252 on 5.3/5.4). The suite reads the live `../../vectors/vectors.json`, and its hard-coded row counts match the file exactly for all 14 groups (instants 6576, parse_ok 29, parse_bad 41, parse_url_ok 3, time_ok 9, time_bad 17, years 863, plus_years 9, durations 9, roundtrip 407, duration_ok 17, duration_bad 20, duration_roundtrip 200, spoken 1000). Nothing is skipped.
- Probes by hand on 5.1, 5.4 and LuaJIT: global leakage (none), range edges, strict-parse edge cases, huge inputs, comparison metamethods, and error levels.
- `luarocks install` from a local `git+file://` copy of the repo with the shipped rockspec (fails, see B1), then with a corrected `dir` (installs; the `emt` command and the module both work). Also ran `luarocks lint` (passes) and `luarocks pack`.
- Checked the name on luarocks.org (read-only). No rock called `earthmetrictime` exists (`/modules/x/earthmetrictime` returns 404). No rock in the root manifest provides a module called `emt`. Both names look free.

## Correctness: no defects found

- **Floor division.** `mod`/`div` (emt.lua:44-52) are built on `math.fmod` with a sign fix and a `+0` to clear negative zero. This is correct for all operands below 2^53, and every caller stays below 2^53. The bounds hold: `divmod_day` keeps r*100+99 < 8.64e15, `frac_digits` keeps ns*10 < 8.64e14, and `frac_parts` keeps values ≤ 8.64e13.
- **Earliest-instant rule.** `frac_to_ns` (emt.lua:460) takes fl+1 when `rem ~= 0 and p - rem < 864`. That is exactly ceil(start) < start + width, so it agrees with `_earliest` in the reference. The negative-MJD mirror in `frac_to_ns_negative` (emt.lua:467), `rem >= 864 → fl+1`, is also right: the ceiling of a negative start is -fl when it fits, otherwise the floor -fl-1. Durations (emt.lua:677) use the same rule on the magnitude.
- **Truncation.** It is used everywhere. The negative-MJD complement (emt.lua:354-364) gives `mjd-0.750` for 06:00 on 1858-11-16 and agrees with the vectors.
- **Strict parsing.** It matches the reference regexes, including the accepted `MJD61384.5` (the reference has `MJD ?`), ` EMT`, `%40` only in `parse_url`, rejection of `-0000`, `+2026`, `02026`, NULs and whitespace, and `2025@364` → range error.
- **Range.** Week-years are limited to ±999,999,999 (a deliberate limit, documented). Edges behave: `999999999@363.99999999999999999` parses, and `add_ns(1)` past it returns nil, "out of range".
- **Naming.** There is no `year` accessor anywhere; `week_year()` is used throughout. `fields()` has no `year` key either.
- **Durations.** These are exact decimal strings of any size on parse.

## Blockers

**B1. The rockspec cannot install from a git source.** `earthmetrictime-0.1.0-1.rockspec:7`
`dir = "libs/lua"` is resolved relative to LuaRocks' temp directory, but a git source is cloned into a subdirectory named after the repository. I reproduced it with the shipped rockspec pointed at a local clone. `luarocks install` fails with `cp: cannot stat 'emt.lua'` / `Failed installing emt.lua`. With `dir = "<clone-name>/libs/lua"` it installs and works.
*Fix:* set `dir = "<repo-basename>/libs/lua"` (for the current URL that is `"earthmetrictime/libs/lua"`). Add `tag = "v0.1.0"` (or `lua-v0.1.0`) so the rock is reproducible rather than built from HEAD. Then run `luarocks make` and `luarocks install <rockspec>` before uploading.

**B2. The source URL is a placeholder.** `earthmetrictime-0.1.0-1.rockspec:5-6`
`git+https://earthmetrictime.com/earthmetrictime.git` is marked "Not published", and no such repository exists. A rockspec uploaded to LuaRocks with this URL is uninstallable.
*Fix:* point it at the real public repository (for example the Forgejo or GitHub URL once public) and update the `dir` from B1 to match the clone name.

**B3. On Lua 5.3/5.4 every numeric field is a float.** emt.lua:51, 253-268, 271-279; README.md:20-21; emt.lua:9-10
`div` returns `(a - r) / b + 0`, and `/` always produces a float on 5.3+. As a result `week_year()`, `day()`, `weekday()`, `week()`, `quarter()`, `mjd_day()`, `unix_day()`, `ns_of_day()`, `millidays()`, every `fields()` value, `emt.year_start`, `emt.year_length`, `parse_time` and `to_time` all return floats on 5.3/5.4. Measured on 5.4.7:
```
print(t:week_year(), t:day(), t:weekday())   --> 2026.0  346.0  3.0     (README promises 2026  346  3)
"day " .. t:day()                             --> "day 346.0"
math.type(t:day())                            --> "float"
```
This affects the most widely used Lua versions in any string context, in `string.format("%s")` and in JSON encoding. Changing the type after 0.1 would be a breaking change, so fix it before publishing. The tests miss it because they compare numerically (`346.0 == 346`).
*Fix:* add a normaliser such as `local toint = math.tointeger or function(x) return x end` and return `toint(...)` from every public numeric accessor, or apply it at the end of `div` and `mod`. Then add a test that compares `tostring(t:day())` against `tostring(r.day)` and checks `math.type(...) == "integer"` when `math.type` exists.

## Should-fix

**S1. STATUS.md says there is no licence.** `STATUS.md:35-37`
It says "The owner has not chosen a licence. There is no LICENSE file". In fact `LICENSE-MIT`, `LICENSE-APACHE` and the rockspec's `license = "MIT OR Apache-2.0"` are all present. *Fix:* replace the section with "Dual-licensed MIT OR Apache-2.0; see LICENSE-MIT and LICENSE-APACHE."

**S2. STATUS.md and README describe the package as unpublished.** `STATUS.md:26`, `README.md:11-12`
STATUS says "`luarocks make` was not run; the rockspec's source URL is a placeholder", and README says "the package is not on LuaRocks". *Fix:* after B1/B2, record the real `luarocks install` run in STATUS and change README Install to `luarocks install earthmetrictime` (with copy-the-file as the alternative).

**S3. emt.lua carries no licence notice.** emt.lua:1-23
The README recommends copying `emt.lua` alone onto `package.path`, so copies carry no licence. *Fix:* add `-- SPDX-License-Identifier: MIT OR Apache-2.0` and a copyright line to the header comment.

**S4. The source rock bundles the whole repository.** rockspec `source`
`luarocks pack` of a git source archives the entire clone, including `film/`, `apps/`, `os/`, `research/`, `BUILD-BRIEF.md` and `MAC-AGENT-PROMPT.md`. Every one of those internal files would be published in `earthmetrictime-0.1.0-1.src.rock`. *Fix:* either accept this deliberately or publish from a release tarball or subtree containing only `libs/lua` (`source.url` pointing at a `.tar.gz` of that directory).

**S5. `format_duration` cannot format durations that `parse_duration` accepts.** emt.lua:630-631, 154
`divmod_day` gives up above 4e12 days, so `format_duration(string.rep("9",30))` raises "duration too long to format". `parse_duration("999…9d")` with 40 digits succeeds and returns a 54-digit string. The reference is unbounded. *Fix:* either document a duration limit and make `parse_duration` reject beyond it, or make the formatter's day quotient a big-decimal string (the `big_*` helpers already exist).

**S6. README links break outside the repository.** `README.md:7` (`../../SPEC.md`)
The link resolves nowhere on luarocks.org or in an installed `doc/` directory. *Fix:* use an absolute URL to the published spec.

## Nits

- **N1.** emt.lua:132, 129: `emt.plus_years` raises with level 2. When it is reached through `Instant:plus_years` (emt.lua:424), the error points inside emt.lua instead of at the caller. Validate `n` in `Instant:plus_years` too, or use level 3 there.
- **N2.** emt.lua:401-403: comparing an instant with a non-instant gives the raw `attempt to index a number value (local 'b')` on 5.4. A clearer `error("can only compare two instants", 2)` would help. Also, instants are plain tables with writable `_day`/`_ns`; document them as immutable, or keep the fields in a weak-keyed side table.
- **N3.** emt.lua:160: `from_unix_ns("-0")` raises an error. This is defensible as canonical-only, but it differs from `parse_duration("-0d")`, which is accepted as 0. Pick one rule and document it.
- **N4.** Error convention: bad types and precisions raise, while bad data returns `nil, msg`. This is reasonable, but the convention is only stated per function. One sentence in the README would make it explicit.
- **N5.** rockspec:19: installing a global command named `emt` could collide with the project's OS-level `emt` tool on the same machine. Consider `emt-lua`, or document the collision.
- **N6.** `emt.now()` has one-second resolution (`os.time`). This is documented. An optional higher-resolution source (for example LuaSocket's `gettime`, if present) would be a natural 0.2 addition.
- **N7.** The test totals differ between 5.1/5.2/LuaJIT (405,547) and 5.3/5.4 (405,252). This is harmless (random property draws), but STATUS quotes "about 405,000"; say why the totals differ, or seed identically.

## Security

No `load`/`loadstring`, `require` of user input, `os.execute` or file I/O in the library. All parsing uses anchored Lua patterns with linear cost; a 100,000-digit year is rejected immediately as out of range. `parse_duration` returns a string proportional to its input, which is linear in time and memory. The module sets no globals (checked by diffing `_G` before and after `require`). Nothing to fix.
