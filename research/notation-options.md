# Notation options for Earth Metric Time

**Current notation: section 6.** The owner has since settled the stamp as `2026@346.534`; sections 1–5 record the
alternatives considered and the reasoning about the `emt` suffix, MJD and units, which still apply.

Written 2026-12-10, after three owner decisions: one worldwide clock and date stays; the time of day carries a
suffix, written `534emt` and said "five thirty-four EMT," until the suffix can be dropped; and the one-number form
is the Modified Julian Date. This supersedes section 7 of `adversarial-review.md` where the two differ.

It gives three complete sets — stamp, time of day, day count, units — tests each the same way, and picks one.

**The tests**

- **Collision** — does the string already mean something? The list checked is the one in the review's section D
  and the history: ISO 8601 calendar, ordinal and week dates; Chandra / astropy `YYYY:DDD:hh:mm:ss`; two-line-element
  epochs `YYDDD.dddd`; Minor Planet Center `YYYY MM DD.ddd`; MATLAB datenum; Rata Die; spreadsheet serials; Swatch
  `@beats`; EXIF dates; clock times `hh:mm`; SI unit symbols; plus what the suffix itself collides with. It is not
  exhaustive. "None found" means none in that list.
- **JSON / CSV / YAML** — is it read as a string, or silently as a number, time or date?
- **Files / URLs** — legal in Windows, macOS and Linux filenames; unreserved in a URL.
- **Sorts** — does plain text order equal time order?
- **Phone** — how many keyboard-layout switches on a stock phone keyboard?

Example instant throughout: Thursday 10 December 2026, 12:48:58 UTC. EMT day 346 of 2026, fraction 0.53412.

---

## 1. What the suffix changes

`534emt` does three useful things at once. It removes the leading dot, which broke the SI Brochure's own rule,
JSON, and the medication-safety "naked decimal" rule. It makes the value self-identifying. And it separates
*instants* from *durations*: `534emt` is a time of day, `62.5 md` is a length of time, and the two can no longer be
confused.

It also raises four questions this file has to answer.

**1. What does "emt" already mean?**

- **A time-zone abbreviation, in the time-zone database itself.** `EMT` is "Easter Mean Time," the local mean time
  of Easter Island (UTC−7:17:28), in use 1890–1932. It is in the IANA database today, and Python's `zoneinfo`
  returns `EMT` as the zone name for any Easter Island date in that range. *Verified* in
  `sources/day-iana-tzdb-southamerica.txt` and by running it. It is historical and obscure, but a program that
  resolves zone abbreviations could match it.
- **Emergency Medical Technician**, in everyday American English. No parser cares; a reader might smile. In a
  search engine, "EMT time" returns ambulance response times.
- Electrical metallic tubing; epithelial–mesenchymal transition (biology). Neither is near a clock.
- As a file ending, `.emt` has no common use found [not verified against a registry].

None of these is disqualifying. The first is worth knowing before a bug report arrives.

**2. It looks exactly like a time-zone abbreviation — which is the idea, and is also the risk.**
"Five thirty-four EMT" has the shape of "five thirty-four EST." For someone who knows EMT, the suffix does its job.
For someone who does not, it says "this is 5:34 in a zone I haven't heard of," and they will look up the offset.
The owner's argument — every zoned time already has this ambiguity — is fair for the suffix. The difference is
that getting a zone wrong leaves you a whole number of hours out, in a format you understood; this leaves you
reading a decimal as a clock time. The first few thousand people to hear it need the format explained once.
Writing helps where speech does not: `534emt` has no colon, and a clock time always does.

**3. What is written when the suffix is dropped?**
A bare `534` is just an integer. If the suffix is ever dropped *in writing*, the value needs some other mark, and
the only one that has ever been proposed is the leading dot. So the rule should be: **the suffix may be dropped in
speech; in writing it is either `534emt` or `.534`, never bare digits.** The dot form is the eventual clock-face
form; the suffix form is what goes in text and data now.

**4. How do three and five digits read?**
Three candidates:

| | Everyday | Precise | Comment |
|---|---|---|---|
| Contiguous | `534emt` | `53412emt` | One rule: the digits are the fraction of the day, any length. Hard to read at a glance; "53412" looks like fifty-three thousand. |
| Decimal millidays | `534emt` | `534.12emt` | Reads as "534.12 millidays." Keeps the three-digit core visually fixed, like seconds after minutes. Puts a dot back, in a harmless place. |
| Grouped | `534emt` | `534 12emt` | Readable; a space inside a value breaks filenames, URLs and CSV fields. |

Pick: **decimal millidays, `534.12emt`.** It is how a clock face would show it (the last two digits smaller, where
a seconds hand would be), it is how it would be said ("five thirty-four point one two"), and the value has a plain
meaning: millidays since the day began. The cost is that the stamp must then follow the same rule (below), so that
the dot means one thing everywhere.

**Case and spacing.** In prose, `534 EMT`, upper case with a space, exactly as zone abbreviations are written
("17:34 UTC"). In filenames, URLs and data, `534emt`, lower case, no space. Parsers accept both and emit the
second. Always three digits before any decimal point: `034emt`, not `34emt`.

---

## 2. Three complete sets

### Set A — "suffix family" (the suffix is the only marker)

| Thing | Compact (data, filenames) | Prose |
|---|---|---|
| Time of day | `534emt` | 534 EMT |
| Time, precise | `534.12emt` | 534.12 EMT |
| Date | `2026.346emt` | 2026.346 EMT |
| Stamp | `2026.346.534emt` | 2026.346 at 534 EMT |
| Day count | `mjd61384.534` | MJD 61384.534 |
| Durations | `62.5md`, `10ud`, `0.0625d` | 62.5 md |

| Test | Result |
|---|---|
| Collision | The date alone, with the suffix missing, is the decimal number 2026.346 — and decimal years (2026.94) are an existing astronomy notation. |
| JSON / CSV / YAML | Strings while the suffix is present. Strict number parsers reject them (checked in Python). Lenient ones (`parseFloat` in JavaScript, C's `strtod`) read the leading number and ignore the rest: `2026.346emt` becomes 2026.346. |
| Files / URLs | Safe. |
| Sorts | Yes, at fixed precision. |
| Phone | Best of the three: digits and dots on one layout, one switch for the suffix. |

Verdict: the most uniform and the easiest to type, but everything depends on the suffix never being lost. The owner
intends to drop it one day. On that day `2026.346` is a decimal number.

### Set B — "letter date, suffix time" (**the pick**)

| Thing | Compact (data, filenames) | Prose |
|---|---|---|
| Time of day | `534emt` | 534 EMT |
| Time, precise | `534.12emt` | 534.12 EMT |
| Date | `2026j346` | 2026 j346, said "twenty twenty-six, day three forty-six" |
| Stamp | `2026j346t534` | 2026j346 at 534 EMT |
| Stamp, precise | `2026j346t534.12` | |
| Day count | `mjd61384.534` | MJD 61384.534 |
| Durations | `62.5md`, `10ud`, `0.0625d` | 62.5 md |

The stamp is the date and the time joined by `t`, as ISO 8601 joins date and time with `T`. The time part is the
same millidays number that appears before `emt` when the time stands alone, so `534.12` means one thing
everywhere. A stamp needs no suffix because the `j` already identifies it.

| Test | Result |
|---|---|
| Collision | None found. `j` and `t` are not hexadecimal digits, not exponent markers, and lower-case `j` is not an ISO 8601 designator; lower-case `t` echoes ISO's `T` on purpose but cannot form a valid ISO string after `j346`. Julian epochs (`J2000.0`) put the letter first. |
| JSON / CSV / YAML | Strings everywhere. Python's `float()` rejects all of them (checked). Lenient parsers stop at the `j` and return 2026 — wrong, but an obviously wrong year rather than a plausible date. |
| Files / URLs | Safe: letters, digits and one dot. |
| Sorts | Yes, for years 0000–9999 at fixed precision. |
| Phone | Fair: `2026j346t534` takes four layout switches; the time alone takes one. |

Verdict: the date can never be read as an ISO ordinal date, a Chandra date, a decimal number or a clock time, with
or without the suffix, in a filename or out of one. It costs keystrokes on a phone for the full stamp — which
people will rarely type by hand; they type the time.

Why `j` and not `d` for "day": every character of `2026d346` is a hexadecimal digit, so it has the shape of a
short commit hash or identifier, and MATLAB and Fortran read `d` as an exponent (`2026d346` is a number). `j` has a
precedent — Delambre wrote decimal days as `0j386` in the 1790s — but `n` or `k` would pass the same tests; the
rule matters more than the letter.

### Set C — "ISO date, suffix time" (no new date notation at all)

| Thing | Compact | Prose |
|---|---|---|
| Time of day | `534emt` | 534 EMT |
| Date | `2026-W50-4` | week 50, Thursday |
| Stamp | `2026-W50-4t534` | |
| Day count | `mjd61384.534` | |
| Durations | `62.5md` | |

| Test | Result |
|---|---|
| Collision | None, by construction: the date *is* the ISO 8601 week date for the same day. |
| JSON / CSV / YAML | Strings. Every date library parses the date part correctly today. |
| Files / URLs | Safe. |
| Sorts | Yes. |
| Phone | Poor: hyphens, an upper-case W, a digit. |

Verdict: the safest possible date, and the one to choose if the day number turns out not to matter to people. It
gives up the single day number (346), the zero-based count, and `day mod 7`; week and weekday are one-based. EMT's
day is `(week − 1) × 7 + (weekday − 1)`.

**One caution that applies to Set C only if the day start moves.** If the EMT day stops beginning at 00:00 UTC
(see `day-start-history.md`), then for part of every day the EMT date is not the ISO week date of the UTC instant.
Writing an EMT date in exact ISO form would then produce strings that are valid ISO and mean a different day —
the collision this whole exercise is trying to avoid. In that case Set C is ruled out and Set B becomes the only
safe choice.

### For comparison: the current notation

`2026:346.534` and `.534`. Fails Windows filenames; collides with the Chandra / astropy date format (one-based, on
the calendar year); the colon reads as a clock time; the leading dot is invalid JSON and breaks SI Brochure §5.4.4.
Details in `adversarial-review.md` D1 and D2.

---

## 3. The day count

Decision taken: Modified Julian Date. What remains is how to write it.

| Form | Notes |
|---|---|
| `MJD 61384.534` | The astronomers' convention: tag first, space, number. Use in prose. |
| `mjd61384.534` | Compact: no space, lower case. Safe in filenames and URLs; a string in JSON and YAML; sorts until MJD 99,999 (31 August 2132). Use in data. |
| `61384.534` | Bare. A float; the same magnitude as spreadsheet serial dates (46,366 today) and Unix days (20,797). Do not use. |

Rules worth writing into the spec:

- Always tagged. The IAU's own resolution asks that MJD's definition be stated wherever it is used
  (`sources/decimal-iau-1997-resolution-b1.pdf`).
- A decimal string or a scaled integer, never a binary float: a double at this size resolves about a microsecond
  and cannot represent `.534` exactly.
- The weekday is `(MJD + 2) mod 7` with Monday as 0. Checked: MJD 61384 gives 3, Thursday.
- **MJD means MJD.** Its day begins at 00:00 UTC. If the EMT day is moved to begin at another instant, the count
  stays the international MJD and differs from the EMT clock by a stated constant. A shifted count must not be
  called MJD; NASA's SPICE toolkit already refuses MJD "because this term has multiple definitions."

---

## 4. Unit symbols

Unchanged from the review, and now cleaner because the suffix takes over the job of marking times of day.

| Unit | Symbol | Notes |
|---|---|---|
| day | `d` | As in the SI Brochure. |
| milliday | `md` | 86.4 s. `mD` is the millidarcy (a petroleum unit) — differs only by case. |
| microday | `µd`, ASCII `ud` | 86.4 ms. `u` for micro is the usual ASCII fallback. |
| deciday, centiday | none — write the word | `cd` is the candela; `dd` is unreadable. Giving symbols only to powers of a thousand is ordinary SI practice. |

`emt` marks an instant; `md` measures a duration. "The meeting is at 534 EMT and lasts 42 md."

---

## 5. Recommendation

**Set B**, with these rules:

1. Time of day: `534emt`; precise `534.12emt`; in prose `534 EMT`. Always three digits before the point.
2. Date: `2026j346`. Zero-based, three digits, zero-padded.
3. Stamp: `2026j346t534` or `2026j346t534.12`. No suffix needed.
4. Day count: `mjd61384.534` in data, `MJD 61384.534` in prose. Never bare, never a float.
5. Units: `d`, `md`, `ud`; deciday and centiday in words.
6. The suffix can be dropped in speech when the day comes. In writing, a time is `534emt` or, on a clock face,
   `.534` — never bare digits.
7. Parsers accept upper or lower case and an optional space before `emt`; they emit lower case with no space.

Why B over A: the owner plans to drop the suffix eventually, and Set A's date is a decimal number the moment it
goes. Why B over C: the day number is the calendar's one distinctive, useful idea, and C gives it up; and C becomes
unsafe if the day start moves off UTC midnight.

**What I am least sure of.** Whether `t534.12` in the stamp is better than carrying the fraction straight on
(`2026j346.53412`), which is shorter and sorts identically. I chose `t` so that the three-digit time looks the same
alone and inside a stamp, and so that a dot always means "decimal millidays." If the owner prefers the shorter
form, the time alone should then be contiguous too (`53412emt`), so that the two stay consistent.

**What should be tested before this is frozen.** Say "five thirty-four EMT" to a dozen people who have not been
told what it is, and ask what time they think is meant. That is the one claim in this file that rests on judgement
rather than on a check.

---

## 6. The decided form: `2026@346.534` — hazard list and guards

*Added after the owner settled the stamp. Sections 2 and 5 above record the alternatives considered; this section
is the current notation.*

**The form.** Year, `@`, zero-based day of the week-year (three digits, zero-padded), then optionally a point and
the fraction of the day to any number of digits: `2026@346`, `2026@346.534`, `2026@346.53412`.

Each finding is marked **[tested]** (run on this machine with Python, results below), **[spec]** (follows from a
published grammar or rule), or **[untested]** (expected behaviour of a product that was not run here; confirm
before relying on it).

### 6.1 What is clean

| Check | Result |
|---|---|
| Existing date formats | No collision found with ISO 8601 (calendar, ordinal, week), Chandra / astropy `YYYY:DDD`, two-line-element epochs, Minor Planet Center dates, EXIF, or clock times. No date format in the survey uses `@`. |
| Number parsers | Not a number: Python `float()` rejects both forms **[tested]**. Lenient parsers (`parseFloat`, `strtod`) return 2026 and stop. |
| JSON | An ordinary string **[spec]**. |
| YAML | `k: 2026@346.534` loads as the string `2026@346.534` **[tested, PyYAML]**. No base-60 hazard, unlike the colon form. |
| CSV | No comma, quote or newline; needs no quoting **[spec]**. |
| Filenames | `@` is legal on Windows, macOS and Linux **[spec]**. |
| Shells | Unquoted, `2026@346.534` is an ordinary word in bash, zsh and cmd.exe; `@` is special only at the start of a token (PowerShell, cmd) or in constructs such as `$@` and `@(...)` **[spec for bash; untested for PowerShell]**. |
| Sorting | Text order equals time order for years 0000–9999 at any mix of precisions: the date alone sorts before its own times, and `…346.5` before `…346.534` **[tested]**. This is an advantage of running the fraction digits on without a second dot. |
| Phone keyboard | Digits, `@` and `.` are all on the first symbol layout of iOS and Android keyboards; no letters needed. The best of any form considered. |
| Reading aloud | "2026 at 346" is natural English. |

### 6.2 The real hazards

**H1. It is a syntactically valid email address.** `2026@346.534` has the shape *local@domain*.

- The HTML5 `<input type="email">` pattern accepts `2026@346.534` and also the date-only `2026@346` **[tested
  against the pattern from the HTML standard]**.
- GitHub-flavoured Markdown's email autolink rule (alphanumerics, `@`, then labels separated by at least one
  period) matches `2026@346.534` and `2026@346.53412`, so on GitHub — issues, READMEs, commit messages — a stamp
  with a fraction is rendered as a `mailto:` link. The date-only `2026@346` is not, because it has no period
  **[tested against the rule as written in the GFM spec; not tested on github.com]**.
- Mail clients, chat apps, phones' data detectors and spreadsheets that auto-link addresses may do the same.
  Linkifiers that require an alphabetic top-level domain will not **[untested]**.

*Guard.* (a) The spec states that an EMT stamp is never an email address and that software must not auto-link it.
(b) The project's own website and apps render stamps inside `<code>`/`<time>` elements or with a zero-width
non-joiner removed from any auto-link pass — pick one technique and use it everywhere. (c) In Markdown
documentation, always write stamps in backticks. (d) Library test suites include "this string must not be
classified as an email" for every email validator the project itself uses.

**H2. Loose personal-data and secret scanners will redact it.** Pattern-based scanners look for email addresses in
logs, URLs and analytics. The common strict pattern (alphabetic top-level domain of two or more letters) does not
match a stamp; a loose pattern (`something@something.something`) does **[both tested]**. A log pipeline with the
loose kind will replace timestamps with `[REDACTED]`, and web-analytics products that strip email-like text from
URLs may strip stamps from the site's own page addresses **[untested for any named product]**.

*Guard.* The spec's interoperability notes name this failure and give the test string. The libraries' logging
integrations emit ISO 8601 UTC as the machine timestamp and the EMT stamp only as an additional human field. The
website does not put a bare stamp in a URL query string without first testing its analytics setup.

**H3. After `//`, the part before `@` is a username and the part after is a host — and can be a real IP address.**
In `http://2026@046.534/`, standard URL parsing gives user `2026`, host `046.534` **[tested, Python `urlsplit`]**.
The legacy IPv4 parser used by most operating systems then reads `046.534` as the address **38.0.2.22** (a leading
zero means octal; a two-part address puts the second number in the low 24 bits) **[tested, `inet_aton`]**. Any
stamp with a day number from 000 to 255 forms a valid address this way: `2026@100.5` is user 2026 at 100.0.0.5.
The same reading applies wherever *user@host* is a syntax: `ssh`, `scp`, `rsync`, `git` remotes, `mailto:`.

In a URL *path* or *query* the `@` is legal unescaped and harmless **[spec, RFC 3986]**, though standard encoders
escape it: `2026%40346.534` **[tested]**.

*Guard.* (a) A stamp never appears immediately after `//`, and is never passed as a bare argument to a tool that
accepts *user@host*. (b) In URLs it goes in the path or query only; libraries provide a function that emits the
percent-encoded form and a parser that accepts both `@` and `%40`. (c) Applications never try to "open" a stamp as
a link.

**H4. Without the year, it is a Swatch beat time and an @-mention.** `@346.534` on its own reads, to anyone who
remembers Internet Time, as beat 346.534 — and third parties did write fractional beats that way (`@494.25`). It
would be wrong twice: the number is a day, not a time. A token beginning with `@` is also a mention in GitHub,
chat and social software, a formula prefix in spreadsheets (Excel's implicit-intersection operator and the old
Lotus function prefix; `@` is on the standard list of characters that mark a CSV cell as a possible formula
injection), and a syntax error as an unquoted YAML value **[YAML tested; the rest spec or untested]**.

With the year in front none of this applies: mention syntax needs a non-alphanumeric character before the `@`
**[spec for GitHub; untested elsewhere]**, and the string does not begin with `@`.

*Guard.* **No EMT form ever begins with `@`.** The year is mandatory in a stamp; there is no "day and time without
year" form. Parsers reject a leading `@`. And `@534` is explicitly forbidden as a way to write the time of day: it
is already a Swatch time, 41⅔ beats away from the EMT value.

**H5. Years outside 0000–9999 break sorting, and a leading minus has its own problems.** `10000@000` sorts before
`2026@…`; negative years sort before positive ones but in reverse order among themselves **[tested]**. A leading
`-` is also an option flag to command-line tools and a formula prefix in spreadsheets.

*Guard.* The canonical form has exactly four year digits. The spec says plainly that stamps outside 0000–9999 are
legal, are not text-sortable, and must be quoted and never used as filenames or bare command-line arguments.

**H6. Places where `@` is simply not allowed.** Container image tags (where `@` introduces a digest), Kubernetes
label values and DNS names accept only letters, digits and a few punctuation marks **[spec]**. Object-storage keys
accept `@` but list it among characters needing care **[untested]**.

*Guard.* The spec defines one fallback spelling for restricted identifiers and nothing else may be used. The
obvious candidate is the percent-encoded form's plain-text cousin with the `@` replaced by a single agreed
character; whichever is chosen must be registered in the spec so that only one exists. (Do not let this happen
ad hoc: two or three informal fallbacks is how the collision problem comes back.)

### 6.3 Smaller things worth one line each

- **Spreadsheets** may turn a pasted stamp into a mail link, and will treat anything starting with `@` as a formula
  **[untested]**. Import stamp columns as text.
- **Templating languages** that use `@` for code (ASP.NET Razor, Laravel Blade) and Perl double-quoted strings give
  `@` meaning in some positions **[untested]**. Stamps in templates should come from variables, not literals.
- **"At" before a time.** In casual writing `@` means "at [time]" ("meet @ 5"). Some readers will take
  `2026@346.534` as "2026 at time 346.534." The day number having three digits and the fraction following a point
  helps; the spec's examples should always show a stamp next to its meaning the first time.
- **Lenient numeric parsing** returns the year (2026) and silently discards the rest. Libraries should offer a
  strict parser only.

### 6.4 The companion forms, so the family is consistent

| Thing | Form | Comment |
|---|---|---|
| Stamp | `2026@346.534`, `2026@346.53412` | Decided. Digits after the point are the fraction of the day, any length. |
| Date | `2026@346` | Decided. |
| Time of day, in text and data | `534emt`, in prose `534 EMT` | As assumed. Self-identifying; no `@`. |
| Time of day, precise | `534.12emt` | As assumed — but see the note below. |
| Time of day, on a clock face | `.534` | As assumed. Display only. |
| Forbidden | `@534`, `@346.534`, anything beginning with `@`; bare `534` | See H4. |
| Day count | `MJD 61384.534`, compact `mjd61384.534` | Unchanged. `@` suggests nothing better: `@61384.534` would begin with `@` and look like a beat. |
| Durations | `62.5 md`, `10 ud`, `0.0625 d` | Unchanged. |

**One inconsistency to settle now rather than later.** In the stamp the point comes before all the fraction digits
(`346.53412`). In the precise time alone it comes after the first three (`534.12emt`). The same five digits are
written with the dot in two places, because one is "fraction of a day" and the other is "millidays." A person
copying a time out of a stamp has to move the point. Two ways to make the family uniform:

1. **Keep `534.12emt`** and write the rule into the spec in one sentence: *the first three digits after the stamp's
   point are the millidays; further digits are decimals of a milliday.* Libraries never expose the difference.
   This keeps the readable form and the clock-face look (three large digits, two small).
2. **Change the precise time to `53412emt`**, so that the digits before `emt` are exactly the digits after the
   stamp's point. Fully uniform; harder to read, and "53412" looks like a five-digit number.

I would take the first: the precise form is rare in human hands, and the three-digit form — the one people will
actually write and say — is identical either way.

**A point about `@` and the suffix together.** The stamp needs no `emt`: the `@` already marks it. So the rule is
simple enough to state on one line: *a stamp has an `@` and no suffix; a time alone has the suffix and no `@`;
nothing begins with `@`.*

**If the day start moves off 00:00 UTC**, the fraction in `MJD 61384.534` and the fraction in `2026@346.534` will
no longer be the same digits (see `day-start-history.md` §9). The notation is unaffected; the spec's worked
examples must then show the constant between them.

### 6.5 Test strings for the libraries

Must parse: `2026@346`, `2026@346.5`, `2026@346.534`, `2026@346.53412`, `0000@000`, `2026@370.999` (a leap-week
day in a long year), `2026%40346.534` (URL form, via the URL helper only).

Must be rejected: `@346.534`, `@534`, `2026@46`, `2026@346.`, `2025@364` (2025 is a short year, days 000–363), `2026 @ 346`, `2026@346emt`,
`2026@-01`, `2026＠346` (full-width `@`).

Must not be classified as an email address, a URL, a hostname or a mention by any component the project ships:
`2026@346.534`, `2026@046.534`, `2026@100.5`.
