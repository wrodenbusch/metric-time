# Fact-check of the site builder's copy

Checked 2026-12-10 against `SPEC.md`, `research/day-start/report.md`, `research/history.md` and the saved sources.
Scope: `src/pages/home.html`, `convert.html`, `your-day.html`, `calendar.html`, `get.html`, `read.html`, `404.html`
and `src/docs/study.md` in `/home/will/emt`. Only errors and misleading statements are listed; style is not.

I did not edit any of these files. Part B lists the changes I made to my own `content/*.md`.

**Summary.** Eight problems, two of them plain errors (the day range on the home page; the week and quarter
ranges on the calendar page), two statements that contradict the project's own study (`your-day.html`), and one
historical sentence on the home page that is wrong for three of the four cases it names. Everything else checked
out, including every number on the study page.

---

## Part A. Problems in the builder's copy

### A1. Home: the day range is wrong for long years — error

- **File:** `src/pages/home.html`, "How to read a stamp", the day.
- **Sentence:** "000 to 363. No months. The remainder after dividing by 7 is the weekday."
- **What is wrong:** In a long year days run to 370. 2026, the year in the example, is a long year, and the site's
  own calendar page shows days 364–370.
- **Source:** `SPEC.md` §2.5: "A week-year has 364 days (days 0–363) or 371 days (0–370)."
- **Replacement:** "000 to 363, or to 370 in a long year. No months. The remainder after dividing by 7 is the weekday."

### A2. Calendar: week and quarter ranges are wrong for long years — error

- **File:** `src/pages/calendar.html`, "Every year is the same page".
- **Sentence:** "Counting starts at zero: weeks 00 to 51, quarters 0 to 3."
- **What is wrong:** A long year has week 52, and its last seven days belong to no quarter (the specification gives
  them the value 4). The panel above this text draws that very week.
- **Source:** `SPEC.md` §2.6: "`week = floor(day / 7)` (0–51, or 0–52 in a long year); `quarter = floor(day / 91)`
  (0–3; the value 4 means the leap week …)".
- **Replacement:** "Counting starts at zero: weeks 00 to 51 and quarters 0 to 3, with one more week, week 52, in a
  long year. That leap week belongs to no quarter."

### A3. Home: "Each of those lost to habit; this one asks nobody to give anything up first" — wrong for three of the four

- **File:** `src/pages/home.html`, "A proposal, with ancestors".
- **Sentence:** "Most of it has been tried before: France ran decimal clocks in the 1790s, Swatch sold a single
  world time in 1998, and the Hanke–Henry calendar and Iceland's old leap-week calendar both keep the year in whole
  weeks. Each of those lost to habit; this one asks nobody to give anything up first."
- **What is right:** The four facts in the first sentence are correct.
- **What is wrong with the second sentence:**
  - *Iceland* did not lose to habit. Its week calendar *was* the habit: it was the ordinary civil calendar for
    about eight centuries (tenth to eighteenth) and was displaced by the calendar of church and state.
    (`cal-janson-icelandic-calendar.pdf`; `history.md` §18.)
  - *Hanke–Henry* has not "lost"; it is a current proposal that has never been adopted. Its own stated obstacle
    is that it needs governments to act on a set date. (`cal-hanke-henry-site-qanda.html`; `history.md` §18.)
  - *Swatch* also asked nobody to give anything up: Internet Time was offered beside ordinary time, exactly as
    this is. So the contrast "this one asks nobody to give anything up first" does not separate EMT from it. What
    was held against Swatch was the private meridian and the marketing.
    (`decimal-swatch-com-1999-what-is-internet-time-wayback.html`, `decimal-lovink-1998-net-times-not-swatch-time.html`.)
  - *France* is the one case the sentence fits, and even there the stated reasons included the cost of new clocks
    and the lack of any practical benefit, not habit alone
    (`decimal-proces-verbaux-comite-instruction-publique-t05.txt`; `history.md` §10).
- **Replacement:** "Most of it has been tried before: France ran decimal clocks in the 1790s, Swatch sold a single
  world time in 1998, and the Hanke–Henry calendar and Iceland's old leap-week calendar both keep the year in whole
  weeks. France's needed a law and a new clock in every house; Swatch's was measured from its own head office;
  Hanke–Henry's waits for governments to agree a date; Iceland's lasted eight centuries and then gave way to the
  calendar of church and state. This one needs no law and no new clock, and is built only from standards the world
  already keeps."

### A4. Home: "divided by ten instead of by 24 and 60" — misleading

- **File:** `src/pages/home.html`, "What it is made of".
- **Sentence:** "The time is ordinary UTC, divided by ten instead of by 24 and 60."
- **What is wrong:** Nothing is divided by ten. The reading is the fraction of the UTC day, written in decimal; a
  reader who takes the sentence literally would expect ten "hours".
- **Source:** `SPEC.md` §1 and §3.
- **Replacement:** "The time is ordinary UTC, written as a decimal fraction of the day instead of in hours, minutes
  and seconds."

### A5. Home: "the ISO 8601 week calendar that payrolls and factories already use" — overstated

- **File:** `src/pages/home.html`, "What it is made of".
- **Sentence:** "The year and week are the ISO 8601 week calendar that payrolls and factories already use."
- **What is wrong:** The research found week-based years in mass use, but mostly not the ISO one. US retail's
  4-5-4 calendar has Sunday-start weeks and different long years; UK payroll's "week 53" is counted from the tax
  year in April; US tax law's 52–53-week year can end on any chosen weekday. Factory date codes use week numbers
  without a single agreed rule. (`cal-nrf-454-calendar.html`, `cal-hmrc-paye70015-non-standard-pay-days.html`,
  `cal-26usc-441-cornell.html`; `history.md` §19.) Everyday use of the ISO week number itself in northern Europe
  is likely true but was not verified.
- **Replacement:** "The year and week are the week calendar of ISO 8601, the international date standard — the same
  kind of 52- and 53-week year that retailers and tax law already use."

### A6. Your day: "for most people that instant is not in the night" — contradicts the study

- **File:** `src/pages/your-day.html`, "The cost, stated plainly".
- **Sentence:** "One date for the whole planet has to change at one instant, and for most people that instant is
  not in the night."
- **What is wrong:** At midnight UTC the study finds 42% of people awake and 39% in daylight. So for most people
  (58% asleep, 61% in the dark) it *is* in the night. What is true is that it cannot be at everyone's midnight.
- **Source:** `research/day-start/report.md`, results table (awake 41.6%, sun up 38.6% at 00:00 UTC).
- **Replacement:** "One date for the whole planet has to change at one instant, and that instant cannot be
  everyone's midnight. About two people in five are awake when it comes."

### A7. Your day: "every other instant is worse" and "close to the best any single instant can do" — contradict the study

- **File:** `src/pages/your-day.html`, "The cost, stated plainly".
- **Sentences:** "What can be said for midnight UTC is that every other instant is worse. A study of where people
  actually live found that the change at midnight UTC catches about 42% of humanity awake and under 4% at work,
  close to the best any single instant can do."
- **What is wrong:**
  - "Every other instant is worse" is false. The study's own best instant is 23:00 UTC, and it says so; the study
    page on this site says "the best instant is 23:00 UTC, and midnight UTC is six minutes per person worse."
  - "Close to the best any single instant can do" is attached to the wrong numbers. 42% awake is more than twice
    the best (19% at 22:00 UTC); 3.5% at work is twice the best (1.7%). The measure on which midnight UTC is close
    to the best is depth of cut into the waking day (0.75 h against 0.64 h).
- **Source:** `research/day-start/report.md`, short answer points 2 and 3 and the "price of staying" table.
- **Replacement:** "What can be said for midnight UTC is that only the hour before it does any better, and not by
  much. A study of where people actually live found that the change at midnight UTC catches about 42% of humanity
  awake, most of them within an hour or two of getting up, and under 4% at work. On the study's main measure — how
  deep into a person's waking day the change cuts — it is within six minutes per person of the best instant there
  is."

### A8. Study page: Oceania is left out of "the people who feel it" — misleading by omission

- **File:** `src/docs/study.md`, "Three traditions at once".
- **Sentence:** "Almost nobody has the change at mid-day. The people who feel it are the Americas, where it always
  falls in the late afternoon or evening, and East Asia, where it falls just as the day starts."
- **What is wrong:** The sentence is taken from the report, and "almost nobody" is defensible (Oceania is 0.6% of
  the world). But eastern Australia gets the change at 10 or 11 am and New Zealand at noon or 1 pm — the one place
  it really is mid-day — and the "Your day" tool on the same site offers Sydney and shows exactly that. A reader
  from Sydney will find the summary page saying it does not happen.
- **Source:** `research/day-start/report.md`, table T5 (Oceania's population centre: 10:00 at 00:00 UTC) and T4.
- **Replacement:** "Almost nobody has the change at mid-day; the exception is eastern Australia and New Zealand,
  under 1% of the world, where it falls between mid-morning and early afternoon. The others who feel it are the
  Americas, where it always falls in the late afternoon or evening, and East Asia, where it falls just as the day
  starts."

### A9. Get it: what "conforms" means — minor

- **File:** `src/pages/get.html`, "Conformance vectors".
- **Sentence:** "A library conforms when it passes all of them."
- **What is wrong:** Passing the vectors is necessary, not sufficient. The specification also requires the naming
  rule (no field called plain `year`), the no-float rule, and adapters that go through the instant.
- **Source:** `SPEC.md` §5, items 1–5.
- **Replacement:** "A library must pass all of them to conform."

---

## Not an error, but the owner should decide

- **The repository link names the owner.** `src/docs/study.md` links to
  `https://github.com/wrodenbusch/metric-time/...`, and `get.html` links to the same repository through `{{repo}}`.
  The brief for the content pages was that the site carry no name for the owner. A public repository under a
  personal account does. This is a choice, not a mistake; it should be a deliberate one.
- **"The aim is plain: that this eventually replaces … the way the world tells time"** (home). This is a statement
  of intent, so it is not checkable, but it sits a screen above a link to an objections page whose conclusion is
  that the evidence supports a useful second clock, not a replacement. The two are consistent only if a reader
  takes the first as an aim and the second as a forecast. No change proposed.

## Checked and found correct

- **Home:** the four step sizes (2 h 24 min; 14 min 24 s; 86.4 s; 0.864 s); "53.4% of the day has passed"; the
  spoken form; "always starts on a Monday"; truncation, not rounding; the date changing "at about 6 pm in Chicago
  and 9 am in Tokyo" (6 pm in winter, 7 pm in summer); the hand-calculation note.
- **Convert:** the three accepted input forms; `%40` and the `//` warning; the by-hand rule.
- **Your day:** Chicago about 6 pm, Tokyo 9 am, Sydney late morning; 42% awake and under 4% at work; "one hour
  later … 23%"; the three chart captions; the by-hand rule.
- **Calendar:** day 000 a Monday and day 346 a Thursday; thirteen-week quarters; 71 long years in 400; the rule for
  day 000; 1 January 2027 as `2026@368`; "2% longer" (1.9%).
- **Get it:** "about two hundred lines of Python" (216); "several thousand instants from year −5000 to 20000"
  (6,576); floor division and truncation; the three implementer warnings.
- **Study page:** every figure and every row of all three tables matches the report, including 3.5% to 23%, 19%
  against 42%, six minutes, 96% and 36% at 12:00 UTC, 42% to 35% to 26%, the regional shares, the city table, the
  1.3-hour westward shift and the two verification tolerances.
- **Read index and 404:** no factual claims.

---

## Part B. Changes made to my own pages (`/home/will/emt/content/`)

These read wrongly beside the live site and are now fixed in the Markdown sources. The generated HTML needs
re-rendering.

| File | Was | Now | Why |
|---|---|---|---|
| `01-why.md` | "You can put it on your wrist tomorrow next to the clock you already have." | "You can use it today, on this site, next to the clock you already have." | The Get it page says no app has been released. |
| `05-faq.md` | "No. It is a proposal and a set of free tools." | "No. It is a proposal, with a published specification and tools still being built." | Same reason. |
| `05-faq.md` | "What you can have is a widget, a watch face, a menu-bar clock or a browser extension showing it next to the usual time." | "What is possible is a widget, a watch face or a menu-bar clock showing it next to the usual time; those are being built and are not yet released." | Same reason; no browser extension is listed anywhere. |
| `04-objections.md` | "Using a map of where all 8.2 billion people live, …" | "In a study carried out for this project (linked to `/study/`), using a map …" | The study page now exists; the claim should point at it. |

Checked and left alone: the working-day table in `02-how-it-works.md` (all twelve readings recomputed under the
specification's truncation rule; I did not run them through the live converter); the twins' birth readings in `06-oddities.md`; the regional table and figures in
`04-objections.md` against the study page; the leap-week dates against the calendar page.

One thing to watch rather than fix: `04-objections.md` embeds the chart `01_shares_by_instant.png`, which the study
page also shows. If the two pages are read in sequence the chart appears twice.
