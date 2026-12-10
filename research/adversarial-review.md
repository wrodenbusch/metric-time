# Adversarial review of Earth Metric Time

Reviewed 2026-12-10 against `VISION.md`, the two later decisions (the day count from Monday 3 January 0000; three
digits for everyday clocks, five where a seconds hand would be), and `reference/emt_ref.py`.

Evidence is cited by section of `history.md` (written "H§n") and by filename in `sources/`. Severity is one of:

- **Fatal to adoption** — would stop the system being adopted for the purpose stated, whatever else is fixed.
- **Serious, fixable** — will cause real failures or rejection, and a design change answers it.
- **Cosmetic** — wrong or weak, cheap to fix, changes nothing structural.

"Fatal to adoption" is always relative to a goal. The proposal as written has the largest possible goal: replacing
how humanity tells time. Several objections are fatal to that and harmless to a smaller one. Section 6 says which.

---

## 1. Verdict in one page

**Almost nothing in this proposal is new, and every part of it has been tried by someone better placed.**

- The milliday clock was French law in 1793 (the "decimal minute" was 86.4 seconds) and a global consumer product
  in 1998 (the Swatch .beat is exactly a milliday; EMT's `.534` is Swatch's `@575`). H§10, H§13.
- "Deciday" and "centiday" were proposed by Lagrange in 1794 as *déci-jour* and *centi-jour*, and again by
  Rey-Pailhade in 1893 as the *cé*, "abbreviation of *centijour*." H§10, H§11.
- One clock for the whole world was Sandford Fleming's Cosmic Time in 1879. H§20.
- The 364/371-day year on the ISO leap-week rule, with 91-day quarters, combined with abolishing time zones in
  favour of UTC, has been the Hanke–Henry proposal since 2011 and has matched the ISO week-year exactly since 2016.
  H§18.

Each stopped for a reason that EMT, as written, repeats:

1. **Nobody but a specialist does arithmetic with clock time** (Prieur, 1795: people "count" the hours constantly
   and almost never "calculate" with them). Decimal time's whole benefit lands on a need most people do not have.
2. **The existing system's one great advantage is that it is universal** (Poincaré, 1897).
3. **Voluntary coexistence is the state in which reforms die and accidents happen** (H§28).

EMT's genuine differences from its predecessors are three, and they are real: it costs nothing to distribute (no
clocks to replace — two of Prieur's five reasons are obsolete); it invents no meridian and no leap rule (it is an
exact function of standards that already exist, which Swatch's and France's were not); and its leap week keeps the
seven-day cycle unbroken, which is the thing that got every twentieth-century calendar reform vetoed.

Those differences are enough to make it a sound *notation*. They are not enough to make it a replacement for civil
time, because of one problem none of its predecessors solved either and that `VISION.md` does not mention: **under a
UTC date, the date and the day of the week change in the middle of the waking day for most of the world's
population** (9 am in Tokyo, 11 am in Sydney, 6 pm in Chicago). No general population has ever lived that way; the
one profession that had a mid-activity date boundary gave it up in 1925.

The five most damaging objections, in order: B1 (the date changes at midday), B2 (one clock relocates time zones
rather than removing them), C1 (the spoken form is identical to an ordinary clock time), B3 (this exact package
already has a ten-year record of zero adoption), and D1–D3 as a group (the written forms collide with existing
notations and break existing rules).

---

## 2. Errors and inconsistencies in VISION.md and the reference implementation

These are checked facts, not judgements.

### A1. The SI claims are out of date in both directions — *cosmetic, but it is the document's claim to authority*

`VISION.md`: the day "is listed in the SI Brochure as a non-SI unit accepted for use with the SI ... The SI does not
itself apply prefixes to the day."

- From 2006 to 2024 the Brochure did much more than "not itself apply" them. 8th edition: prefixes "are never used
  with the units of time: minute, min; hour, h; day, d." 9th edition, 2019 through V3.01 (2024): "The SI prefixes
  can be used with several of these units, but not, for example, with the non-SI units of time." So the claim made
  from memory was right about those editions.
- The current text (9th edition V4.01, June 2026) deleted that sentence, and also dropped "accepted for use with
  the SI" as the description of Table 8, which is now just "Non-SI units," with the day under "Long-standing units
  of time and angle." The Brochure today neither forbids nor endorses "milliday."

Evidence: H§24; `std-si-brochure-8-2006-wayback.pdf`, `std-si-brochure-9-2019-original-wayback.pdf`,
`std-si-brochure-9-v3.01-2024-wayback.pdf`, `sw-bipm-si-brochure-9.pdf`.

Fix: say exactly this. "The SI Brochure lists the day (d = 86 400 s) among non-SI units. Until 2024 it said prefixes
were not used with units of time; the 2026 revision removed that sentence. EMT uses them." It is a better story than
the current wording and it is true.

### A2. The leap-second paragraph is wrong as written and about to be moot — *serious, fixable*

`VISION.md`: "Leap seconds are inherited from UTC when they occur. On such a day the final second repeats, as it
does in Unix time."

Three problems.

1. The formula given two lines earlier is `fraction = seconds since midnight UTC / 86,400`. During 23:59:60 that
   yields 1.00000 to 1.00001, which is not "the final second repeats"; it is a time of day that is out of range.
   The text and the formula disagree.
2. "As it does in Unix time" is not a definition. POSIX says only that every day has 86,400 seconds and that the
   relation to real time is "unspecified." Linux steps the clock back; Google, Amazon and Meta each smear the
   second differently over 17 to 24 hours. During a leap second at least five things called UTC disagree by up to
   a second, which is EMT's fifth digit. H§26; `sw-posix-2018-basedefs-ch4-seconds-since-epoch.html`,
   `sw-google-leap-smear.html`, `sw-meta-leave-leap-second-2022.html`. The astronomers' standing objection to
   exactly this construction: "it is inappropriate to express UTC as a Julian Date, because there will be an
   ambiguity during a leap second" (`decimal-sofa-time-scales-cookbook.pdf`).
3. The CGPM decided this autumn that "continuous UTC will become effective on 20 May 2027," with a tolerance of an
   hour (`clock-cgpm-2026-res5.html`; H§8). No further leap seconds are expected for centuries.

The reference implementation is already right where the prose is wrong: it works from Unix nanoseconds with exactly
86,400-second days. Fix: define EMT as a function of POSIX time (or of continuous UTC), say that the 27 historical
leap seconds and any before May 2027 are not representable, and delete the "repeats" sentence. This turns the
proposal's weakest technical paragraph into a strength: after May 2027 the EMT day is 86,400 SI seconds, always.

One consequence to state rather than hide: continuous UTC may drift up to an hour from the Earth's rotation. For a
system that has already given up on the sun, this costs nothing.

### A3. Week and quarter ranges are wrong in long years — *cosmetic*

"`floor(day / 7)` gives the week, 0–51": in a 371-day year it gives 0–52. "`floor(day / 91)` gives 0–3": for days
364–370 it gives 4. The second is consistent with "belongs to no quarter" only if the document says that quarter
index 4 means "leap week, not a quarter." Any code written from the stated ranges will index out of bounds once
every five or six years — next in 2026, i.e. this month.

### A4. The worked examples hide the two differences that will cause the most bugs — *serious, fixable (pitch)*

- `2019:177` is Wednesday 26 June 2019. The ISO ordinal date for the same day is `2019-177`. The agreement is a
  coincidence of 2019 (its week-year began one day before 1 January, cancelling the zero-based offset). For 26 June
  in other years the pair is 178/179 (2020), 177/173 (2021), 177/174 (2022), 177/179 (2026) [computed]. The headline
  example makes EMT's day number look like the familiar day-of-year when it is not.
- "A Chicago office that opens at 9 am opens at `.6250` in winter." Of the 24 whole hours, only eight (00, 03, 06,
  09, 12, 15, 18, 21 UTC) are terminating decimals of a day. The example happens to be one. In summer the same
  office opens at `.58333…`. One hour is `0.041666…` of a day; fifteen minutes is `0.0104166…`; an eight-hour shift
  is `0.333…` (see C3).
- "05:37:24 UTC" is given as equal to `.2343`. `.2343` is the 8.64-second interval starting at 05:37:23.52; 05:37:24
  is `.234305…`. Harmless, but the document never says whether displays truncate or round. The reference truncates.

### A5. Reference implementation: negative day counts do not round-trip — *serious, fixable*

`format_day_count` writes a negative instant as floor-day plus a positive fraction; `parse` reads the same string
as a signed real number. Verified by running a copy of the reference: the instant a quarter of a day into day −1
formats as `-1.25000` and parses back as a different instant, half a day earlier (three quarters of the way through day −2). The two
functions disagree about what a negative EMT number means, which is to say the design has not decided. Also: the
docstring says the file is "the executable form of SPEC.md," which does not exist; `vectors/` is empty; and `parse`
accepts any bare integer, so the string `2019` is a valid day count (a day in the year 5).

### A6. The framing of the problem overstates it — *cosmetic (pitch)*

"'Twelve fifty' is not a number ... five number bases at once." It is a mixed-radix number, the same construction
as feet-and-inches, and every digit of it is written in base ten. "Base 2 for AM and PM" and "no consistent base for
the days in a month" are a rhetorical inventory, not a count of bases. A hostile reader will stop here. The honest
version of the complaint is shorter and stronger: the radices are 24, 60, 60 and 7, 28–31, 12, and none of them is
ten.

### A7. What checks out

For the record, the following were verified by computation: 86,400 × 9,192,631,770 = 794,243,384,928,000; all four
dated examples; the year-start range (29 December to 4 January); 71 long years in 400; the unit table; the day
count (0000-01-03 is a Monday and the first day of ISO week-year 0000; 1 January 1970 is day 719526; count mod 7
is the weekday).

---

## 3. Objections to the design

### B. The single worldwide clock and date

#### B1. The date and the weekday change in the middle of the day for most of humanity — **fatal to adoption as civil time**

**Claim.** `VISION.md` says "The week survives unchanged" and "Local life keeps its own hours on the shared clock."
Both cannot be true outside Europe and Africa. With a UTC date, "Monday" begins at 09:00 local in Tokyo, 08:00 in
China, 10:00–11:00 in Sydney, 12:00–13:00 in Auckland, and ends at 18:00–19:00 in Chicago and 16:00–17:00 in Los
Angeles. A Sydney working day starts on one date and finishes on the next, every day. A Chicago family's Saturday
evening is Sunday. "See you Tuesday" stops being a sufficient statement. The proposal does not mention this.

**Evidence.**
- Valentiner at the 1884 Meridian Conference, explaining why astronomers and not the public must change: "For all
  purposes of civil life one cannot begin the day in the middle of the day-light — that is to say, in the middle of
  that interval during which work is prosecuted ... it would in civil life be simply impossible to bring about a
  change of date in the middle of the daylight" (`clock-meridian-conference-1884-protocols.txt`).
- The astronomical day and the nautical day were both placed by their users at an hour when they were *not*
  working, and both were abandoned (1925, 1805) because a second date convention beside the civil one caused
  errors. The 1925 switch left "GMT" ambiguous by twelve hours for years. H§23.
- Four governments have deleted or repeated a calendar day for no reason but to share a *weekday* with trading
  partners (Philippines 1844, Alaska 1867, Kiribati 1994, Samoa 2011). H§23.
- People bend notation to avoid changing the date mid-activity: Japan's "25:00," transit schedules past 24:00. H§23.
- The Soviet staggered week failed on the same human need: sharing the same day with the people you live with. H§15.
- "You can't say 'it's Saturday today' anymore" (`clock-qntm-abolish-time-zones.html`).
- No precedent was found, anywhere, of a general population living with a civil date that changes in the working
  day. H§23.

**Does a predecessor's failure repeat here?** Yes, and this is the feature on which EMT is *worse* than its
predecessors. Fleming put his date change at the anti-meridian of Greenwich for a reason and still proposed that
people keep local time for domestic purposes. Hanke and Henry simply do not address it. The 1884 conference adopted
the universal day only on the condition that it "shall not interfere with the use of local or other standard time."

**Smallest change.** There is none inside "one date for the whole world." The choices are:

1. *Scope.* State that EMT's date is a coordination date — like the date on a pilot's log or an MJD — and that
   people's civil day (the thing weekends, birthdays, school days and Sabbaths attach to) remains local. This is a
   change to the pitch that removes the objection entirely, and it is what every surviving use of universal time
   actually does.
2. *A defined local day.* Let a locality declare the EMT fraction at which its civil day turns over (Sydney: `.583`)
   and name the civil day by the EMT date on which it begins. This is a time zone with one parameter instead of a
   rules database. It is honest and it is less than the status quo, but "no time zones" is then false.
3. *Bite the bullet* and say that the weekday changes at 11 am in Sydney. Then the proposal must drop "the week
   survives unchanged," and should expect what the precedents show.

#### B2. One clock does not remove time zones; it removes the default and leaves the table — **fatal to the "no time zones" claim; serious for health if taken literally**

**Claim.** The information a time zone carries — when are people there awake, at work, asleep — does not go away.
Under EMT it moves from an offset you can look up into each place's posted hours, which you must look up. And
where a single numeric schedule spreads across longitudes, people conform to the number and pay for it in sleep.

**Evidence.**
- "It would be neat if there was a lookup table for that kind of thing" (`clock-qntm-abolish-time-zones.html`).
  Hanke and Henry concede that zones survive as "'working hours' zones" (`cal-hanke-henry-site-qanda.html`).
- China, the favourite precedent: seventy-seven years of one clock have produced a second, unofficial clock in
  Xinjiang, a need to tag every stated time with which clock is meant, and a clock choice that is an ethnic and
  political marker. H§22.
- India: one zone costs children in the west about half an hour of sleep per hour of later sunset, with measurable
  loss of schooling, because bedtime follows the sun and school follows the clock
  (`hf-jagnani-2024-childrens-sleep-restat.pdf`). United States: 19 minutes less sleep and 3% lower wages on the
  late-sunset side of a zone line (`hf-giuntella-mazzonna-2019-sunset-time-postprint.pdf`).
- Coordination pulls real schedules toward the shared number
  (`hf-hamermesh-2006-cues-timing-nber-w12350.pdf`).
- Six clock experiments that displaced the clock from the sun by 30–60 minutes were reversed within one to nine
  years. H§7.
- Daylight saving does not disappear either. The proposal's own example says "in winter." A Chicago office that
  wants summer daylight will post `.583` in summer and `.625` in winter. The change of clock becomes a change of
  posted hours, decided office by office instead of once.
- Whose midnight? Europe and Africa keep a date that changes while they sleep; nobody else does. Swatch was
  attacked for planting a meridian on its head office (`decimal-lovink-1998-net-times-not-swatch-time.html`). EMT
  inherits Greenwich, which France abstained on in 1884 and avoided naming in law until 1978 [R for 1978].

**The evidence on the other side** is real and should be weighed: across 19 countries people already keep similar
*solar* schedules under very different clock labels (arXiv 1707.09803), Xinjiang's officials do simply work
10-to-7, Ethiopia and East Africa run a six-hour-offset clock without trouble, and the CGPM itself now says civil
time is "more than one hour" from solar time in many countries. A fixed relabelling is cognitively cheap. The harm
arises when institutions synchronise on the number, and a worldwide number invites exactly that.

**Smallest change.** Same as B1, option 1 or 2. If EMT is a second clock, B2 does not arise. If it is the only
clock, the proposal needs a published, machine-readable registry of local hours — and should say plainly that this
is the time-zone database under a new name, with the improvement that it is one number per place.

#### B3. This exact package has been on offer for a decade with more authority behind it, and has no adopters — **fatal to the expectation of adoption; not a defect of design**

**Claim.** Hanke–Henry is EMT's year (identical since 2016), EMT's quarters, EMT's leap week and EMT's single UTC
clock, with months and hours kept so that it is *easier* to adopt. It is fronted by a well-known economist and an
astrophysicist at Johns Hopkins, with fifteen years of mainstream press. Its target date has slipped from 2017 to
2018 to 2024; its app was withdrawn; nobody has adopted it. Swatch had a global brand, hardware, CNN and a phone
manufacturer for the same clock. Rey-Pailhade campaigned for the centiday for fifteen years with working
chronometers. France had the force of law.

**Evidence.** H§10, H§11, H§13, H§18; `cal-hanke-henry-site-qanda.html`, `cal-wp-hanke-henry.html`,
`decimal-cnn-1999-internet-time-will-beat-go-on.html`.

**What EMT does differently, honestly assessed.** It removes Swatch's vanity meridian. It removes Hanke–Henry's
months and hours, which makes it purer and *harder* to adopt. It is software-first, which is new and matters (see
section 5). It has no institution behind it.

**Smallest change.** Not a design change. The pitch must name these precedents and say what is different, because
every informed reader will raise them in the first minute, and because "Hanke–Henry without months, on a Swatch
clock corrected to UTC" is an accurate one-line description.

### C. The decimal day as a clock people read and speak

#### C1. The spoken form is indistinguishable from an ordinary clock time — **serious, fixable**

**Claim.** `.534` spoken "five thirty-four" is exactly how English speakers say 5:34. During any period of
coexistence — which the software strategy guarantees is permanent (E2) — "let's meet at five thirty-four" is a
well-formed sentence in both systems, and the two meanings are hours apart (`.534` is 12:49 UTC).

**Evidence.** One confusable pair of spoken numbers accounted for 38% of altitude-clearance misunderstandings in
NASA's sample (`hf-asrs-directline-one-zero-ways-to-bust-altitude.pdf`). Radiotelephony numerals exist to prevent
this (`hf-faa-7110-65-ch2-s4-radio-communications.html`). Every stable dual-clock society — Ethiopia, the Swahili
coast, Xinjiang — relies on an obligatory spoken tag saying which system is meant. Fleming, the first designer of a
world clock, deliberately used letters instead of numerals so that cosmic hours "ought not to be considered hours
in the ordinary sense." Prieur's third reason in 1795 was precisely this: confusion could be prevented only by
"dénominations nouvelles" that would be hard to get into speech. H§20, H§22, H§27.

**Smallest change.** Give the reading a form that cannot be a clock time. Digit by digit ("five three four") is
enough to break the collision and is what aviation does. A unit word ("534 millidays," or a coined short word)
works too. Whichever is chosen, make it part of the specification, not a convention.

#### C2. The benefit goes to calculation; nearly all use is reading — **fatal to mass adoption on the merits**

**Claim.** This is Prieur's objection and nothing in 231 years has answered it. Decimal time makes arithmetic on
times easy. Ordinary people read the time many times a day and do arithmetic on it rarely, and the arithmetic they
do ("in forty minutes," "an hour and a half") is easy in the units they already have. The people who do compute
with time already use decimal days, or decimal hours, or seconds, and have for two centuries.

**Evidence.** Lagrange conceded it in the report that proposed *centi-jour*: "à l'exception des astronomes,
personne n'a jamais de grands calculs à faire sur les heures." Prieur: "Les hommes ont un besoin presque continuel
de compter les heures, et très peu ont des calculs à faire à leur sujet." The prediction that followed — that
decimal time would live on in astronomy and navigation — came true exactly: JD, MJD, the Minor Planet Center
format, two-line elements, spreadsheets. And wherever time is multiplied by money, industry decimalised the *hour*
and kept it. H§10, H§12. Clock-reading research finds children's difficulty is the analogue dial and base-60
arithmetic, not reading digits (H§26; `notes/hfsw-notes.md` A5, partly unverified).

**Smallest change.** None to the design. To the pitch: aim it at people who calculate — scheduling across
continents, logs, timestamps, durations — where the benefit is real.

#### C3. A decimal day cannot express the divisions people actually use — **serious, inherent**

**Claim.** 86,400 = 2⁷ × 3³ × 5². A conventional time is a terminating decimal of the day only if its seconds are a
multiple of 27. So a third of a day (an eight-hour shift) is `.333…`, one hour is `.041666…`, a quarter-hour is
`.0104166…`. Of the 1,440 minutes in a day, 40 are exact at three digits and 160 at five [computed]. Converting an
ordinary `hh:mm` to three digits and back changes 1,400 of the 1,440 possible values [computed].

**Evidence.** The 1897 commission rejected the decimal day partly on this ground: the 24-hour day is divisible by
3, 4, 6 and 8 (H§11). China lived with 8⅓ *ke* per double-hour as a named "inconvenience" until the *ke* was
redefined to fit the hour (H§9).

**Why it matters in practice.** During coexistence every schedule is a conversion, and conversions are lossy in
both directions. Three shifts a day cannot be written exactly. "Every 15 minutes" has no EMT equivalent; the natural
EMT interval is the centiday, 14 min 24 s, and the two drift apart by 36 seconds each step.

**Smallest change.** None; it is base ten. Specify the conversion rule (truncate toward the start of the interval,
as the reference does), specify that stored instants are never three-digit strings, and stop presenting `.6250` as
typical.

#### C4. No unit near the scales people feel — *cosmetic to serious; unresearched*

The milliday (86.4 s) is longer than the minute; the next step down people can sense, 10 µd (0.864 s), is five
digits away. The centiday (14.4 min) and deciday (2.4 h) are close to nothing familiar except by accident (the
centiday is the old Chinese *ke*). Poincaré's judgement of 1793 was that the new unit was "beaucoup trop longue,
trop contraire aux habitudes du public." There is no usability research on any decimal clock, including 28 years of
Swatch beats (`notes/hfsw-notes.md` A5). This is an objection EMT could actually settle with a small experiment,
and should before claiming the system is easier.

### D. Written forms and interchange

#### D1. The leading decimal point breaks rules that exist because it causes errors — **serious, fixable**

**Claim and evidence.** The canonical time form `.534`:
- violates the SI Brochure, the document the proposal cites for its unit: "the decimal marker is always preceded by
  a zero. For example −0.234 but not −.234" (§5.4.4, `sw-bipm-si-brochure-9.pdf`); likewise NIST SP 811;
- is not a valid JSON number (`sw-rfc8259-json.txt`);
- is the pattern the Institute for Safe Medication Practices calls the "naked decimal point," because `.5` is
  misread as `5` (`sw-ismp-error-prone-abbreviations-2024.pdf`) — and `.534` misread is "534," which is also a
  Swatch beat, off by 42 beats;
- becomes `,534` in the half of the world that uses a decimal comma (CGPM 2003 Res. 10), which is a field separator
  in CSV.

**Smallest change.** Separate the *display* (where a leading dot on a clock face is fine and distinctive) from the
*interchange form*, and give the interchange form a leading zero or a sigil. State that the decimal marker in EMT
strings is always a point regardless of locale, as ISO 8601 fixes its own punctuation.

#### D2. `year:day` already means something else, and looks like things it is not — **serious, fixable**

**Claim and evidence.**
- `YYYY:DDD` is the Chandra X-ray Center date format and astropy's `yday` (`2000:001:00:00:00.000`): one-based,
  on the calendar year, followed by `:hh:mm:ss` (`sw-chandra-time-doc.html`, `sw-astropy-time-formats.html`). The
  same characters `2019:177` denote a different day there in most years.
- The ISO 8601 ordinal date `2019-177` is one-based and on the calendar year. EMT's is zero-based and on the
  week-year. The two differ by −4 to +2 days depending on the year (A4), and differ in the *year number* around New
  Year (D3). Space operations, the military and food packaging all use day-of-year, all from 001. H§19.
- The colon is the time separator. `2019:17` reads as a time; YAML 1.1 parses unquoted colon-separated digit groups
  as base-60 numbers when a group has one or two digits (`sw-yaml11-type-int.html`). The canonical three-digit
  zero-padded form escapes this; any unpadded form a human types does not. Spreadsheet auto-conversion of
  colon strings is a known source of silent corruption (`sw-ziemann-2016-gene-name-errors.xml` for the class;
  Excel's handling of this exact shape is untested).
- A two-line-element epoch `19177.23430000` is the same idea with different punctuation and a one-based day
  (`decimal-celestrak-tle-format.html`).

**Zero-based days.** Defensible in themselves: with a fraction attached, "177.2343 days have elapsed" is exactly
right, and it is why `day mod 7` works. But ISO numbers nothing from zero, no civil calendar found does, and C
already demonstrates the hazard by carrying a zero-based `tm_yday` beside a one-based `%j`. The choice guarantees
an off-by-one against every existing day-of-year.

**Smallest change.** Keep zero-based days if the "elapsed days" reading is wanted, but choose punctuation no
existing date format uses, so that an EMT string can never be parsed as, or mistaken for, an ordinal date or a
time. Make the string self-identifying.

#### D3. The year number disagrees with everyone else's for a few days around every New Year — **serious, inherent in the ISO week-year**

**Claim.** 1 January 2027 is in EMT year 2026. 30 December 2024 was in EMT year 2025. Over 400 years the two year
numbers differ on 687 days, and at least one such day occurs in 329 years of 400 [computed]. This is the bug that
took Twitter's Android app down for five hours on 29 December 2014.

**Evidence.** `sw-unicode-ldml-tr35-dates.html`, `cal-guardian-twitter-2015-date-bug.html`,
`sw-twitter-2014-bramus.html`; H§26.

**Why it is worse under EMT.** Today the week-year is the rare, wrong choice and the bug is a typo (`YYYY` for
`yyyy`). Under EMT the week-year is the right choice inside the system and the wrong one at every boundary with
anything else — contracts, ages, tax years, certificates, logs — permanently and in both directions. It is silent
99.5% of the time and fires in the last week of December.

**Smallest change.** None without abandoning ISO compatibility, which is the calendar's best property. Mitigation:
an EMT year must never be displayed or stored as a bare four-digit number where a Gregorian year could be read.

#### D4. The one-number form picks a new epoch that collides with existing ones and cannot be represented natively — **serious, fixable**

**Claim and evidence.**
- 1 January 1970 is day 719526 in EMT, 719529 in MATLAB `datenum`, 719163 in Rata Die, Python ordinals and old
  Matplotlib (table in `notes/decimal-notes.md` §8). A bare six-digit number near 740,000 is not self-identifying,
  and three of these are within a year of each other; EMT and MATLAB differ by three days.
- `datenum` — fractional days since year 0 — is the closest existing thing to this form. Its vendor now labels it
  "Not recommended" (`sw-matlab-datenum-doc-wayback.html`). Matplotlib abandoned its year-0 epoch for precision
  (`decimal-matplotlib-dates-api.html`).
- A 64-bit float at this magnitude resolves about 10 microseconds; `0.534` has no exact binary representation
  [computed]. Database timestamps are microseconds or nanoseconds.
- The epoch, 3 January 0000, is before the minimum date of Python `datetime` and .NET `DateTime`
  (`sw-python-datetime-docs.html`, `sw-dotnet-datetime-minvalue.html`). ISO 8601 identifies year 0000 with 1 BC and
  does not permit years before 1583 without mutual agreement. A proleptic-Gregorian Monday in 1 BC has no
  historical meaning; it is a constant.
- Day-count epochs cannot be fixed once deployed: Excel still carries Lotus's fictitious 29 February 1900. H§26.
- The world's timekeepers already use a decimal day count on UTC: MJD (`decimal-bipm-circular-t-sample.txt`). The
  IAU's instruction for it is to state the definition every time it is used.
- Negative values are already inconsistent in the reference (A5).

**What the new epoch buys.** `count mod 7` is the weekday. With MJD it is `(count + 2) mod 7`; with Unix days,
`(count + 3) mod 7`. The saving is one added constant.

**Smallest change.** Either (a) drop the new epoch and define the one-number form as MJD or Unix days, accepting
the constant; or (b) keep it, and specify that it is always a decimal *string* or an integer count of a fixed
sub-unit — never a binary float — always carries a tag, and has one stated meaning for negatives. Option (a) is
better: it replaces "a new day count" with "the day count the BIPM already uses."

### E. The calendar

#### E1. The leap week has a measured cost, and "outside the quarters" has no precedent — **serious, inherent; partly fixable**

**Claim.** A year that is sometimes 1.9% longer breaks every quantity quoted "per year," and a week that belongs to
no quarter means quarterly reports do not add up to the year.

**Evidence.**
- Every large company on a 52/53-week year footnotes the long years and quantifies the extra week: Target, "$1.7
  billion of sales"; Home Depot, "$0.30" of earnings per share, with the 53rd week excluded from comparable sales.
  The US retail federation publishes two versions of every long year. H§19.
- Payroll: UK "Week 53" produces tax underpayments; US fortnightly payrolls hit a 27th period in 2026. A salary
  quoted per year is paid over 364 or 371 days. H§19.
- Saudi Arabia's 2016 move of public pay from a 354-day to a 365-day year was felt as an 11-day pay cut
  (`cal-saudi-gulfnews-11-days-salary-2016.html`).
- The League of Nations judged the leap-week year "inferior to the existing calendar" in 1931 and would not
  consider it. H§16.
- Seasons: the June solstice wanders over nine day-numbers instead of three. One day in 294 is in a leap week, so
  a leap-week birthday recurs every five to seven years. H§18.
- Among real users, Apple puts the extra week inside a 14-week quarter and Costco inside a 13th period. Iceland put
  it outside the months, in summer. No current accounting user was found that leaves it outside every period.
  Laplace's 1805 observation applies: days that fall outside the regular cycle "troublaient l'ordre des choses ... ce
  qui nécessitait alors des mesures administratives." H§4.

**In its favour.** Calendars whose years vary far more work socially (the Hebrew year runs 353–385 days). The leap
week is the only known way to keep the week unbroken and the calendar perpetual, and breaking the week is what
killed every alternative. `VISION.md` is right that it is "the price."

**Smallest change.** Keep it. Specify what the pitch currently leaves open: what "one year later" means from a
leap-week day; that week index 52 and quarter index 4 exist (A3); that durations in "years" are not a unit; and how
annual figures are to be compared across 364- and 371-day years. Decide deliberately between "outside the quarters"
and Apple's "14-week final quarter," knowing that industry chose the latter.

#### E2. Abolishing months removes the unit that law and money are written in — **serious for civil use; harmless for a notation**

**Evidence.** US tax law permits a 52/53-week year and immediately has to add a rule mapping it back onto months,
because every other statute speaks in months (26 U.S.C. §441(f)(2), `cal-26usc-441-cornell.html`). Kodak ran a
month-free period calendar for 61 years, internally only, and dropped it "to harmonize." Thirteen-period accounting
was widespread in the 1920s and never became civil. Britain's 1750 Act had to protect rents and wages clause by
clause. H§5, H§16, H§19. Hanke–Henry kept months precisely to avoid this.

**In its favour.** The month is a weak psychological landmark (4% against 14% for the week and 82% for the year, in
the one dataset found; `hf-dai-milkman-riis-2014-fresh-start-effect.pdf`). Iceland dated by week count for
centuries. Northern Europe plans by week number today [R].

**Smallest change.** None needed for a coordination notation. For civil use the proposal needs a named unit between
the week and the 13-week quarter, or an explicit statement that rent is due every four weeks.

### F. Shipping it as software

#### F1. "Run your operating system on it" is not possible on the platforms most people use — **serious (pitch)**

A third-party app cannot replace the status-bar or lock-screen clock on iOS or stock Android, or the taskbar or
menu-bar clock on Windows or macOS; it can place a widget beside it (`sw-android-manifest-permission-set-time.html`,
`sw-apple-hig-status-bars.json`; the absence of a replacement API is recalled, not verified). Desktop Linux is the
exception. The consequence is that every EMT user sees `HH:MM` and EMT side by side forever — the coexistence state
in which C1 bites and in which, historically, the new system loses (H§10, H§14: France never got past "une double
manière").

#### F2. A calendar without months does not fit the calendar APIs — **serious (pitch)**

Unicode CLDR's calendar list is closed and every entry has eras and months; JavaScript's Temporal models every
calendar as year-month-day; iCalendar recurrence can only name a CLDR calendar (`sw-tc39-temporal-calendars.html`,
`sw-cldr-tr35-main-calendar-identifiers.html`, `sw-rfc7529-icalendar-non-gregorian-rrule.txt`). "Compatibility
libraries for the major date/time libraries" is achievable as *formatters and parsers over UTC instants* — which is
all that is needed, since EMT is an exact function of UTC — and not as registered calendar systems. The plan should
say which it means.

#### F3. Assistants and tools will get it wrong — *cosmetic today, growing*

Language models average 34.5% accuracy on cross-calendar reasoning in one benchmark
(`sw-arxiv-2511.09993-span-cross-calendar-llm.pdf`). People increasingly do date arithmetic by asking one.

---

## 4. The honest case that this is not worth doing

Stated as strongly as the evidence allows.

1. **The benefit to an ordinary person is close to zero.** They read clocks; they do not compute with them. This
   was said by the proposers themselves in 1794, given as the reason for suspension in 1795, repeated in 1897, and
   is consistent with where decimal time did and did not take root over the following two centuries.
2. **The people who would benefit already have it.** Astronomers have MJD. Programmers have Unix time and UTC.
   Retailers have 52/53-week years. Payroll has decimal hours. Northern Europe has week numbers. EMT offers each of
   them a slightly different spelling of something they use daily.
3. **The cost is not zero, and it falls on everyone else.** Every new representation of time adds conversion
   boundaries, and the software record shows what happens at those: a format letter took down Twitter; a wrong day
   in an epoch has been unfixable for forty years. EMT adds a week-year boundary, a zero-based day, a new epoch and
   a spoken form that sounds like a clock time.
4. **The base rate for voluntary time or calendar reform is zero.** Every change that succeeded — Gregorian
   adoption, standard time, the 24-hour clock, Japan in 1873, Turkey in 1926 — was imposed by a state and moved a
   society *onto* what its partners already used. Every change that asked people to leave the shared convention
   failed, including those with the force of law (France, the USSR) and those with real money (Eastman, Swatch).
5. **The single clock makes the hardest problem worse, not better.** Time zones are an answer to the question
   "what are people there doing now?" Removing them does not remove the question, and moves the date line into the
   middle of four billion people's day.
6. **The window is closing on its best argument.** The strongest case against the status quo was leap seconds and
   clock changes. Leap seconds end in May 2027. Jurisdictions are abandoning clock changes one by one (the time-zone
   database's 2026 notes record Alberta and Morocco going permanent). The existing system is being repaired.

A reasonable person could read that list and stop.

## 5. The strongest case for it

So that the above is not a strawman.

1. **The costs of the status quo are measured and recurring.** About 185 releases of the time-zone database; a
   country reversing its daylight-saving decision twice in five days; extra heart attacks in the week after the
   spring change; leap-second outages at Reddit, Cloudflare and airlines; a CGPM resolution putting leap-second
   preparation on the scale of the millennium bug. H§8, H§26.
2. **Two of the five reasons France gave up are gone.** "The expense of changing the clocks would be enormous" and
   watchmakers' resistance do not apply when a clock is a few lines of code on a device people already own. No
   earlier attempt could be tried by one person, for free, reversibly, in an afternoon.
3. **Every component is an existing international standard.** The day is UTC's. The year is ISO 8601's. The leap
   rule is ISO's. Conversion is exact and needs no table. This is what Swatch (a private meridian), France (a
   private epoch and equinox rule) and the Republican calendar ("son époque est uniquement relative à notre
   histoire") all lacked. Lock-in theory says an incumbent can be approached when perfect, free converters exist.
4. **The leap week is the right answer to the one objection that killed the others.** The International Fixed
   Calendar and the World Calendar were vetoed because blank days break the Sabbath cycle. EMT's week is never
   broken. The calendar is perpetual: same weekday for the same day number, every year.
5. **The idea has a proven niche-first path.** Fractional days took over astronomy without anyone's permission.
   Fiscal weeks took over retail. UTC took over aviation. Each began as a second system for people who compute, and
   none asked the public to change. A notation for scheduling across continents, for logs and for durations is a
   real need that `2026-12-10T12:00:00Z` serves clumsily.
6. **The metrologists have just conceded the principle.** The 2026 resolution justifies cutting UTC loose from the
   Earth's rotation by noting that civil time is already more than an hour from the sun in many countries. The
   official position is now that the clock is a convention.
7. **A visibly different notation is an asset.** Fleming chose letters so that universal time could not be mistaken
   for local time. A leading-dot decimal cannot be mistaken *in writing* for `HH:MM` — which is the argument for
   fixing the spoken form (C1) rather than abandoning the written one.
8. **The bar for success can be chosen.** Swatch Internet Time is widely called a failure and still has a hundred
   open-source implementations and a format code in PHP twenty-eight years on. As a tool some thousands of people
   use to coordinate, EMT would be doing what MJD does. Only the stated goal — how humanity tells time — makes the
   precedents fatal.

## 6. What to change before any code is written

Ranked. The first list is about the design; the second about how it is presented. Items 1–3 of the first list
decide whether most of the objections above apply at all.

### The design is wrong

1. **Decide what the date is for, and write it down.** Either EMT is a shared coordination clock and date that sits
   beside local civil days (as UTC, Zulu and MJD do), or it replaces the civil day. If the first, say so; B1 and B2
   disappear and nothing else in the design changes. If the second, add a section that confronts the midday date
   change and specifies how a locality names its own day. The present text does neither. *(B1, B2)*
2. **Change the spoken form** so it cannot be heard as a clock time: digit by digit, or with a unit word. Specify
   it. *(C1)*
3. **Make every written EMT value self-identifying and legal in the formats it will travel in.** A leading zero or
   sigil in the interchange form of the time; a date separator that no existing date or time format uses; the
   decimal point fixed regardless of locale. Keep the bare leading dot for clock faces only. Section 7 proposes `2026j346.534`. *(D1, D2, §7)*
4. **Drop the new day-count epoch in favour of MJD (or Unix days), or constrain it hard**: decimal string or
   scaled integer only, never a float; always tagged; one defined meaning for negative values; fix the reference
   round-trip. Section 7.3 compares the options. *(D4, A5, §7.3)*
5. **Rewrite the leap-second wording against the 2026 CGPM decision** (the decision to inherit them stands; §7.6). Define EMT on POSIX time / continuous UTC; say
   that the historical leap seconds are not representable; delete "the final second repeats." *(A2)*
6. **Specify truncation, rounding and round-tripping.** Clocks truncate; durations round; a three-digit reading is
   an interval, not an instant; conversions to and from `hh:mm` are lossy and the spec says which way. *(A4, C3)*
7. **Finish the leap week.** Week index 52 and "quarter" index 4; "one year later" from a leap-week day; no
   year-length unit; and a deliberate choice between a week outside all quarters and a 14-week final quarter.
   *(A3, E1)*
8. **Guard the year number.** An EMT year must not be presentable as a bare Gregorian-looking year at any boundary
   with other systems; test the last week of December and the first of January in every vector set. *(D3)*
9. **Scope the software plan to what platforms allow**: formatters and parsers over UTC instants, widgets and
   complications beside the system clock, a full replacement only on Linux. *(F1, F2)*
10. **Run one small usability test** of reading and speaking three-digit day fractions before claiming the system
    is easier. There is no such study of any decimal clock. *(C4)*

### The pitch is wrong

1. **Name the predecessors and say what is different.** Lagrange's *centi-jour*, Rey-Pailhade's *cé*, the French
   decimal minute, the Swatch beat, Fleming's Cosmic Time, Hanke–Henry. Then the three real differences: free to
   distribute, built only from existing standards, week never broken. *(B3)*
2. **Aim it at people who calculate and coordinate**, and stop claiming it replaces how everyone tells time. *(C2)*
3. **Correct the SI paragraph** to what the four editions actually say. *(A1)*
4. **Stop saying "no time zones, no daylight saving"** unless the text also says that local hours, including
   seasonal ones, take their place. *(B2)*
5. **Stop saying "the week survives unchanged"** unless item 1 of the design list has made it true. *(B1)*
6. **Replace the examples** with ones that show the differences: a date where EMT's day number is not the ordinal
   day; a date in the first days of January; a summer opening time that does not terminate. *(A4)*
7. **Rewrite the "five bases" opening** as the plain statement that the radices are 24, 60, 60, 7, 28–31 and 12.
   *(A6)*
8. **Fix the stated ranges** (weeks 0–52, quarter index 0–4). *(A3)*

---

## 7. Notation: concrete alternatives, checked

> **Superseded in part.** After this section was written the owner decided on a time suffix (`534emt`), on MJD for
> the day count, and on keeping one worldwide date. `notation-options.md` reworks the alternatives on that basis and
> is the current recommendation; `day-start-history.md` covers where the worldwide day should begin. The collision
> analysis below still stands.

The owner is open to notations other than `YYYY:DDD.FFFF`. This section proposes replacements for the four things
that need writing down, tests each against the same criteria, and picks one. The criteria:

- **Collision** — does the string already mean something in an existing format?
- **Phone** — can it be typed on a stock phone keyboard, and how many layout switches does it take?
- **Files/URLs** — is it legal in filenames on Windows, macOS and Linux, and unreserved in a URL?
- **Sorts** — does plain text sorting give time order?
- **Parser** — will JSON, YAML, CSV-into-a-spreadsheet or a programming language silently read it as something else?

The collision survey covers the formats collected in `history.md` §12 and §26 and `notes/decimal-notes.md` §5 and §8.
It is not exhaustive; "none found" means none in that survey.

### 7.1 The stamp (date, or date and time)

| | Form | Collision | Phone | Files/URLs | Sorts | Parser |
|---|---|---|---|---|---|---|
| A (current) | `2026:346.534` | **Chandra / astropy `YYYY:DDD`** (one-based, calendar year); reads as a clock time; EXIF dates use colons | Good: all on the number page | **Fails**: colon is illegal in Windows filenames, awkward on macOS, reserved in URLs | Yes | Unpadded variants parse as base-60 in YAML 1.1; spreadsheets may read colon strings as times |
| B | `2026-346.534` | **Fatal: `2026-346` is a valid ISO 8601 ordinal date meaning a different day** (12 December, not 10 December) | Good | Good | Yes | Date libraries will accept the date part and return the wrong day without error |
| C | `2026.346.534` | Date-only `2026.346` is a decimal number, and decimal years (`2026.94`) are an existing astronomy notation | Best: works on a numeric keypad | Good | Yes | **Date-only form parses as a float and loses trailing zeros** (`2026.340` becomes `2026.34`) |
| D | `2026j346.534` | None found. (`J2000.0`-style Julian epochs put the J first.) | Fair: one switch to letters and back | Good: letters, digits and a dot only | Yes | Not a number in JSON, YAML, spreadsheets, Python, JavaScript or MATLAB; fails loudly if pasted into code |
| E | `2026~346.534` | ISO 8601-2 (EDTF) uses `~` for "approximate" (`2026~`) | Poor: tilde is on the second symbol page | Good (unreserved in URLs), though `~` has meaning to shells | Yes | String everywhere |

Two near-misses worth recording, because they are the obvious choices and both fail:

- `2026d346.534` ("d" for day) reads best, but every character of `2026d346` is a hexadecimal digit. An eight-character
  hex string is the shape of an abbreviated commit hash and of many identifiers, and MATLAB and Fortran read `d` as an
  exponent marker (`2026d346` is a number, 2026 × 10³⁴⁶). The same goes for `e`, which is an exponent everywhere.
- `2026_346.534` is a single number, 2026346.534, in YAML 1.1 and in Python, Java, Rust and JavaScript source, all
  of which allow underscores inside numerals.

So the separator has to be a letter that is not a hex digit (a–f), not an exponent marker (d, e), not a radix prefix
(b, o, x), and not one of ISO 8601's designators (Y, M, W, D, T, H, S, Z, P, R), so that an EMT stamp can never be
confused with an ISO duration or week date.

**Pick: D, `2026j346.534`.** The `j` is free in every format surveyed, and it has a claim to the job: Delambre wrote
decimal days as `0j386` in the 1790s (*jour*). The letter matters less than the rule that produced it; `n` or `k`
would pass the same tests. What D costs is one keyboard switch on a phone. What it buys is that the string is legal
in a filename, in a URL, in a CSV cell and in a YAML file, cannot be parsed as a number, a time, an ISO date or a
Chandra date, and is recognisable as EMT from the letter alone. Canonical form: four-digit year, lowercase `j`,
three-digit zero-padded day, optional point and fraction. Years outside 0000–9999 are legal but do not sort, and
the spec should say so rather than pretend otherwise.

A fallback worth stating: if the owner decides the day number is not worth a new notation at all, the ISO week date
`2026-W50-4` already encodes exactly the same day in a form every date library parses. EMT's day is
`(week − 1) × 7 + (weekday − 1)`. That is the zero-collision option; it gives up the single day number.

### 7.2 The time of day alone

| | Form | Collision | Phone | Files/URLs | Sorts | Parser |
|---|---|---|---|---|---|---|
| A (current) | `.534` | None as a time; but breaks SI Brochure §5.4.4, NIST style, and the medication "naked decimal" rule | Good | Poor: a leading dot makes a hidden file on Unix | Yes | **Not valid JSON**; `,534` in decimal-comma locales |
| B | `0.534` | Indistinguishable from any other decimal number | Good | Good | Yes | Parses as a number — correct, but carries no sign that it is a time |
| C | `@534` | **Swatch Internet Time, which is this value plus 41⅔** | Good | `@` is reserved in URLs | Yes | String |
| D | `534md` ("534 millidays") | None found for lowercase `md`; `mD` is the millidarcy | Fair | Good | Only if zero-padded (`034md`) | String; needs a decimal for five digits (`534.12md`) |
| E | `j.534` | None found | Fair | Good | Yes | String |

**Pick: a rule, not a symbol.** A time of day without a date is not an instant, so it should never be an
interchange format. Then:

- **On clock faces and in handwriting**, `.534`. The leading dot is the system's most recognisable feature and is
  harmless where a human is looking at a clock.
- **In running text where it could be misread**, `0.534`, with the leading zero the SI Brochure requires.
- **In data**, either a full stamp (`2026j346.534`) or a numeric field explicitly named as a fraction of a day,
  holding `0.534`.
- **Never `@`.** It is taken, by the same unit with a different zero.

D deserves a second look if the spoken form becomes "five three four millidays": then `534 md` is simply how it is
written, in ordinary SI quantity style, and objection C1 and objection D1 are both answered by the same choice.

### 7.3 The one-number day count

| | Form (10 Dec 2026, 12:49 UTC) | Collision | Phone | Files/URLs | Sorts | Parser |
|---|---|---|---|---|---|---|
| A (current) | `740323.534` | **MATLAB datenum is 740326.534 for the same instant**; Rata Die / Python ordinal 739960 | Best | Good | Until day 999,999 (year 2737) | A float; about 10 µs resolution in a double |
| B | `MJD 61384.534` | It *is* Modified Julian Date, UTC — the BIPM's and IERS's own usage. Magnitude is close to spreadsheet serials (46,366 today) | Good | Space needs replacing (`mjd61384.534`) | Until MJD 99,999 (year 2132) | Float unless tagged |
| C | `j740323.534` | None found | Fair | Good | As A | String; cannot be mistaken for a number |
| D | Unix days, `20797.534` | Same magnitude as MJD and spreadsheet serials; three five-digit day counts in circulation | Best | Good | Until 2243 | Float |

**Pick: B, tagged MJD, and drop the new epoch.** It is the only option that is already an international practice
with a published definition, it is what the bodies that realise UTC use, and it carries the IAU's instruction to
state the definition whenever it appears, which is the tag. The weekday is `(MJD + 2) mod 7` with Monday as 0, so
the property the new epoch was chosen for costs one added constant. If the owner wants to keep the Monday epoch
anyway, then C: the same `j` as the stamp, so that `2026j346.534` and `j740323.534` are visibly one family, and the
count can never be confused with a datenum. Under either choice the spec must say the count is a decimal string or
a scaled integer, never a binary float, and must give negatives one meaning (the reference currently has two).

### 7.4 Unit symbols

| | Scheme | Collision | Typeable |
|---|---|---|---|
| A (current) | `d`, deciday and centiday spelled out, `md`, `µd` | `cd` is the candela and `dd` is unreadable, which is why they are spelled out; `µ` is not on a phone keyboard; `Md` would be megaday | Mostly |
| B | Thousands only: `d`, `md`, `µd` with ASCII `ud`; deciday and centiday are words, never symbols | `mD` (millidarcy) differs only by case; `md` is also a file extension, which matters only after a dot | Yes |
| C | New short names: e.g. *cé* for the centiday (Rey-Pailhade), *ke* (the Chinese centiday), "beat" for the milliday | "Beat" is Swatch's; *ke* now means a quarter-hour in Chinese | Yes |

**Pick: B.** It is A with two rules added: only the power-of-a-thousand prefixes get symbols, which is ordinary SI
practice and removes the candela problem by never needing `cd`; and `ud` is the accepted ASCII spelling of `µd`.
Coining names (C) is exactly what Prieur warned in 1795 would be needed and would be hard to get into speech, and
the two historical names that exist are both taken.

### 7.5 The recommended set, in one place

| Thing | Write | Say |
|---|---|---|
| Date | `2026j346` | "twenty twenty-six, day three four six" |
| Date and time | `2026j346.534` (everyday), `2026j346.53412` (precise) | |
| Time on a clock face | `.534` | "five three four" (digit by digit; see C1) |
| Time in text or a numeric field | `0.534` | |
| Day count | `MJD 61384.534` (or `j740323.534` if the Monday epoch is kept) | |
| Durations | `0.0625 d`, `62.5 md`, `10 ud` | "sixty-two and a half millidays" |

### 7.6 Leap seconds: the residual hazard only

The owner has accepted inheriting leap seconds from UTC, and section A2 should be read as a wording fix, not a
reopening of that decision. What is left to state:

- The 27 leap seconds of 1972–2016 exist in the record. An instant during any of them has no EMT representation, and
  an interval that spans them is short by up to 27 seconds if computed by subtracting EMT values. This affects
  historical timestamps only.
- Bulletin C 72 (July 2026) confirms no leap second at the end of December 2026 (`clock-iers-bulletin-c-latest.txt`),
  and the next possible date, 30 June 2027, falls after continuous UTC takes effect on 20 May 2027. On current
  decisions there will be no further 86,401-second day.
- If implementation of the 2026 resolution slips, or a later CGPM reverses it, the hazard returns in its worst form:
  the resolution itself puts the chance of a first *negative* leap second (an 86,399-second day, never yet done) at
  30% by 2035. The spec's defence is the one already in the reference: define EMT on a count of 86,400-second days
  and say that whatever UTC does during a leap second is absorbed however the host system absorbs it.
- After 2027 UTC may drift from the Earth's rotation by up to an hour before anything is done. For EMT that is of
  no consequence.

---

## 8. What this review could not establish

- No published usability evidence exists for or against decimal clock reading; C4 is an inference.
- The claim that system clocks cannot be replaced on iOS, Android, Windows and macOS rests on platform
  documentation that describes what is offered, not on a statement of what is forbidden.
- How Excel treats a string shaped like `2019:177` was not tested.
- Zerubavel's and Shaw's books, Galison, and ISO 8601-1:2019 itself were not obtained; the popular-resistance
  account of the Republican calendar and the everyday use of ISO week numbers in northern Europe are therefore
  recalled, not verified.
- Several quantitative items in the human-factors strand were taken from abstracts only (Wittmann 2006, Roenneberg
  2012, Borisenkov 2017, Fritz 2020); none is load-bearing here.
- French and English quotations taken from archive.org OCR text (the Procès-verbaux of 1793–95, the 1895 Geographical
  Congress report, the Journal of Calendar Reform, the 1955 State Department Bulletin) were cleaned by hand from
  rough OCR. Check them against the page scans before printing any of them verbatim. The Sabbath paragraph of the
  1955 US note is garbled in the primary scan and is quoted from a secondary transcription.
- Most quotations were verified in the saved copies by the research strands (line references in `notes/`), not
  re-read by the reviewer. Re-read directly: the four SI Brochure texts, CGPM 2022 Res. 4 and 2026 Res. 5, the
  reference implementation, and every figure marked [computed].
