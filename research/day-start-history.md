# Where the day has been made to begin, and why

Written 2026-12-10 to support the owner's decision to keep one worldwide date and to *choose* the instant at which
it changes. The population-and-sunlight computation is being done separately in `day-start/`; this file is only the
history and the costs.

Citations are filenames in `sources/` (listed in `sources/INDEX.md`). **[V]** means the wording was read in the saved
copy; **[V-wp]** verified in a saved Wikipedia article only; **[R]** recalled, not verified. Passages from the 1884
protocols and Fleming's papers are from uncorrected OCR or plain-text transcriptions; check before quoting verbatim.

---

## 1. The short answer

People have begun the day at sunset, at sunrise, at noon and at midnight, and every one of those choices was made
for the same reason: **to put the change of date at a moment when the people keeping that calendar were not in the
middle of something.** Sunset is the end of the working light. Noon was chosen by people who worked at night.
Midnight is when a town with clocks is asleep.

Three things in the record bear directly on the owner's plan:

1. **Choosing the universal day's start by where people live has been proposed before, at the highest level, and it
   is the argument that won in 1884.** The Russian delegation argued for Greenwich midnight over Greenwich noon on
   the ground that it served "the more densely populated countries" by keeping the date from changing "during the
   principal business hours of the day." Section 6.
2. **The geography argument has also been made: put the boundary where nobody is.** Fleming chose the meridian
   opposite Greenwich because "it passes over no land." The date line sits in the Pacific for the same reason.
   Section 7.
3. **Every reckoning that put its day boundary somewhere other than the civil one either died or needed a second
   system beside it.** The astronomers' noon, the sailors' noon, Swatch's Biel midnight. Julian Day survived, but
   only by growing a midnight-based twin (MJD). Section 9.

---

## 2. Sunset

The oldest well-attested choice. In the Jewish calendar the day runs from evening to evening; the Sabbath begins at
sunset on Friday. In the Islamic calendar "the Islamic day begins at sunset." The Babylonian calendar month began
when the new crescent was first seen "low on the western horizon at sunset," and its days were counted from sunset
with it [V-wp `clock-wp-hebrew-day.html`, `clock-wp-islamic-calendar.html`, `day-wp-babylonian-calendar.wiki.txt`].
The logic is observational: a lunar month starts when the new moon is sighted, and it is sighted at dusk.

Sunset reckoning was also a *civil clock* in Europe for five centuries. "Italian hours" counted 24 hours from sunset
(or half an hour after), so that "everyone could easily know how much time they had to finish their day's work
without artificial light." It was officially abolished in 1755 and lingered in places into the nineteenth century
[V-wp `clock-wp-hour.html`]. The Ottoman *alla turca* clock was set to twelve at sunset every day and lasted until
1926; Saudi "Arabic time" did the same until 1968, when it was dropped "because of confusion between various other
systems also used in the kingdom" [V-wp `clock-wp-time-in-turkey.html`, `clock-wp-time-in-saudi-arabia.html`].

What this shows: hundreds of millions of people have lived with a date that changes while they are awake, in the
early evening. It was tolerable because the boundary was a natural one, visible in the sky, at the end of work —
and because it was the same local moment for everyone in the community. As a civil clock it did not survive the
railway and the telegraph, which need a boundary that does not move with the seasons. As a religious day it
survives everywhere, beside the civil one.

## 3. Sunrise

Pliny the Elder, about AD 77, listing the customs of his day: "Ipsum diem alii aliter observavere: Babylonii inter
duos solis exortus, Athenienses inter duos occasus, Umbri a meridie ad meridiem, vulgus omne a luce ad tenebras,
sacerdotes Romani et qui diem finiere civilem, item Aegyptii et Hipparchus a media nocte in mediam" — "the
Babylonians count the period between two sunrises, the Athenians that between two sunsets, the Umbrians from
midday to midday, the common people everywhere from dawn to dark, the Roman priests and the authorities who fixed
the official day, and also the Egyptians and Hipparchus, the period from midnight to midnight" (*Natural History*
2.188) [V `day-pliny-nh-book2-latin-lacuscurtius.html`; translation `day-pliny-nh-book2-en-wikisource.wiki.txt`].

Pliny's attribution of sunrise to the Babylonians conflicts with the cuneiform evidence for a sunset start
(section 2); he is a witness to what a Roman believed, not to Babylonian practice. The securely attested sunrise
day is the Hindu one: the civil day (*divasa*) "has been what most Hindus traditionally use ... and it is defined
as the period from one sunrise to another" [V-wp `day-wp-hindu-calendar.wiki.txt`]. That the ancient Egyptian civil
day began at dawn is the usual modern view [R]; Pliny says midnight.

A living sunrise count: in Ethiopia and on the Swahili coast the *hours* are numbered from dawn — the first hour
is 7 a.m. — though the date changes on the international schedule [V-wp `clock-wp-time-in-ethiopia.html`,
`clock-wp-swahili-time.html`].

## 4. Noon

Chosen twice, by two professions, for opposite reasons.

**Astronomers** began their day at noon, "so that observations throughout a single night are recorded as happening
on the same day" [V-wp `day-wp-day.wiki.txt`, `day-wp-astronomical-day.wiki.txt`]. Professor Adams explained it at
Washington in 1884: "they avoid the necessity of changing the date in the course of the night, which is the time
of their greatest activity" [V `clock-meridian-conference-1884-protocols.txt`]. This is the purest precedent for
the owner's approach: a community looked at when it was active and put the date change in the middle of its
*inactive* period. The Julian Day count still begins at noon for this reason.

**Sailors** began theirs at noon because noon was when the ship's position was fixed by the sun, so the "day's
work" in navigation ran noon to noon. The nautical day ran twelve hours *ahead* of the civil date. Until 1805 the
Royal Navy used "three days: nautical, civil ... and astronomical" at once [V-wp `clock-wp-nautical-time.html`].

Both were abandoned. The Admiralty ended the nautical day in 1805 because three reckonings in one log-book caused
errors; the US Navy followed in 1848. The astronomers held out until 1 January 1925, forty years after an
international resolution asked them to stop, and the change left "Greenwich Mean Time" ambiguous by twelve hours
until the name "Universal Time" was introduced in 1928 [V `clock-bipm-cctf-09-32-utc-history.pdf`,
`clock-campbell-1918-beginning-astronomical-day-pasp.pdf`].

Pliny's Umbrians also counted noon to noon. Nothing more is known about why.

## 5. Midnight

The Roman civil day ran midnight to midnight (Pliny, above), and Roman law carried the convention into Europe.
Its advantage is the one a legal system wants: the boundary falls when business is not being done, so that a
contract, a market day or a birth belongs to one date. It needs no observation, but before clocks it could not be
observed either, which is why sunset and sunrise reckonings persisted for ordinary people ("the common people
everywhere from dawn to dark"). Midnight won with the mechanical clock, and then with the railway.

## 6. Washington, 1884: the argument over this exact point

The 1883 geodetic conference at Rome had recommended that the universal day begin at **Greenwich noon**, matching
the astronomical day. The Washington conference reversed this and chose **Greenwich midnight** (Resolution V: the
universal day "is to begin for all the world at the moment of mean midnight of the initial meridian, coinciding
with the beginning of the civil day and date of that meridian") [V `clock-meridian-conference-1884-protocols.txt`].

**The population argument.** The Russian delegate, de Struve, put the case in terms the owner will recognise:

> "It is important to find for the more densely populated countries the simplest mode possible of transition from
> local to universal time, and *vice versa*; and we believe, therefore, that it would be convenient for the
> practical purposes of the question to adopt for the beginning of the universal day the midnight of Greenwich,
> and not the noon, as was deemed advisable by the Conference of Rome. This modification would offer for the whole
> of Europe and for the greatest part of America the advantage of avoiding the double date in local and universal
> time during the principal business hours of the day."

[V same file, from line 3826.] That is a proposal to place the universal date change by asking where the people
are and when they do business. In 1884 "the more densely populated countries" meant Europe and eastern North
America. The same reasoning applied to today's population, most of which lives between India and Japan, gives a
different answer — which is the calculation now under way.

He added the judgement on who should bear the cost: it is "easier for the astronomers to change the starting
point ... than it would be for the public and for the business men, if the date for the universal time began at
noon."

**The civil-life argument.** Professor Valentiner's letter, read into the record: "For all purposes of civil life
one cannot begin the day in the middle of the day-light — that is to say, in the middle of that interval during
which work is prosecuted" [V same file]. This is the objection the owner has decided to overrule for part of the
world. It is worth keeping in view what Valentiner's alternative was: he was arguing that the *astronomers* should
accept a mid-shift date change, and thought "this difficulty can be overcome by habit."

**The existing-practice argument.** The Spanish delegate, Ruiz del Arbol, objected that the world already had a
place where the date changes — where the eastward and westward spread of the calendar from Rome met, "the
anti-meridian of Rome" — and that "Nature itself seems to have lent its sanction to this, since the anti-meridian
of Rome crosses no continent, and, probably, no land whatever." Choosing Greenwich midnight, he said, moved the
world's date boundary by nearly thirteen hours and would produce absurdities: "It may happen that when the day
begins at Greenwich it will be 23 hours later at Berlin." His amendment — that the conference "abstains from
designating any other meridian to reckon the universal time" — was not adopted [V same file, from line 6112].

**The condition attached.** Resolution IV adopted the universal day only for purposes "for which it may be found
convenient, and which shall not interfere with the use of local or other standard time." Everyone in the room who
argued about where the universal day should start assumed people would go on keeping a local date as well. Nobody
proposed that the universal date replace the local one. That is the step the owner's plan takes and 1884 did not.

## 7. Fleming: put the boundary where nobody lives

Sandford Fleming's "Cosmic Day" was to change "with the mean solar passage at the anti-meridian of Greenwich" —
that is, to begin when it is midnight at longitude 180°, which is noon at Greenwich (his recommendation 6 at
Washington) [V `clock-meridian-conference-1884-protocols.txt`].

His reason was geographical, and he had argued it with a table in 1879: "The meridian drawn 180° east and west of
Greenwich crosses a small angle of Kamtschatka, immediately on the western side of Behring's Strait; with this
exception, it passes over no land between the Arctic and Antarctic circles" [V
`clock-fleming-1879-papers-time-reckoning-prime-meridian.txt`]. He wanted a prime meridian that was no nation's, and
a date boundary that crossed no country. He also noted the existing muddle the Pacific already had: "islands
almost adjacent reckon by different days of the month and week."

So the two serious 1884 positions on the universal day's start were:

- **Fleming (geography):** start it at the instant that is midnight over the emptiest meridian. The date then
  changes at local noon in London, 7 a.m. in New York, 8 p.m. in Beijing.
- **De Struve (population):** start it at the instant that keeps the date steady through business hours in the
  most populous countries.

The conference chose the second. The first survives as the International Date Line, which was never fixed by any
treaty and runs where it does because the mid-Pacific is where the fewest people are inconvenienced [V-wp
`clock-wp-international-date-line.html` for its de facto status].

Note that these are two different questions that the owner's plan merges. With local time, "where does the date
change?" has a *place* for an answer (the date line), and the empty Pacific is obviously right. With one worldwide
date, the question has an *instant* for an answer, and there is no empty instant: at every moment of the day,
hundreds of millions of people are in the middle of their morning.

## 8. Has anyone since chosen the start by population or geography?

- **Swatch Internet Time (1998)** chose by head office. Its day begins at midnight "Biel Mean Time," UTC+1: "We are
  not just creating a new way of measuring time, we are also creating a new meridian in Biel, Switzerland, home of
  Swatch" [V `decimal-swatch-com-1999-what-is-internet-time-wayback.html`]. This was the feature critics seized on
  — "no single company ... can simply claim to set such an important standard"; "The system's meridian is located,
  conveniently enough, over the Swatch building" [V `decimal-lovink-1998-net-times-not-swatch-time.html`]. It is the
  cautionary case in two ways. An offset from UTC with no reason but the proposer's convenience is read as vanity.
  And a one-hour offset bought nothing: it made every conversion to the world's reference time a subtraction, for
  no gain anyone could name.
- **qntm's thought experiment (2015)** assumes that if time zones were abolished the surviving meridian would be
  chosen by power, and puts it at 120°E — China Standard Time — to make Western readers feel what Greenwich feels
  like to everyone else [V `clock-qntm-abolish-time-zones.html`].
- **Hanke–Henry, Yglesias** and every other modern single-clock proposal found simply take UTC midnight without
  discussion [V `clock-hanke-henry-changing-times-cato-2012.html`,
  `clock-yglesias-vox-case-against-time-zones-2014.html`].
- **Kiribati (1994) and Samoa (2011)** chose their side of the date line by who they trade with. Nations do move
  the date boundary for social reasons — but for *local* dates [V-wp `clock-wp-time-in-kiribati.html`; V
  `clock-samoa-bbc-2011-skip-day.html`].
- **Private day-starts chosen by activity** exist in several industries: Japan's 30-hour broadcast and bar clock
  and the transit data standard's times beyond 24:00, which keep one working "day" on one date [V-wp
  `clock-wp-date-time-notation-japan.html`; V `clock-gtfs-reference-stop-times.html`]. Foreign-exchange and futures
  trade dates that roll over in the New York late afternoon, at the global lull in trading, are the closest thing
  to a worldwide date boundary chosen by activity [R — not captured].

No proposal was found that chose the start of a *universal* day by an explicit computation over population and
daylight. De Struve's 1884 argument is the nearest, and it was an argument, not a calculation. On the evidence
collected, the owner's approach is new in method and old in principle.

## 9. What moving the start away from midnight UTC would cost

If the EMT day begins at some instant other than 00:00 UTC, then EMT is no longer "the UTC day as a decimal." It is
"the day as a decimal in a fixed zone, UTC+*h*." Concretely:

1. **The EMT date differs from the UTC and ISO 8601 date for part of every day.** For *h* hours out of 24 the two
   disagree by one, including in the year number around New Year. Logs, certificates and anything stamped in UTC
   will show a different date from the EMT clock at those times. Every conversion has an offset in it.
2. **The claim "an exact function of UTC with no new meridian" becomes "a new meridian."** It is exactly Swatch's
   position, with a better reason. The pitch must lead with the reason, because the first response will be the one
   Swatch got.
3. **It conflicts with the decision to use Modified Julian Date for the one-number form.** MJD's day boundary is
   00:00 UTC by definition. If the EMT day starts elsewhere, the fraction in `MJD 61384.534` is not the EMT time of
   day, and the integer is not the EMT day. Either the one-number form stays honest MJD and simply differs from the
   clock by a constant, or it is shifted — in which case it must not be called MJD. NASA's SPICE toolkit refuses to
   support MJD at all "because this term has multiple definitions" [V `decimal-naif-spice-time-required-reading.html`],
   and the IAU asks that the definition be stated at every use [V `decimal-iau-1997-resolution-b1.pdf`]. A third
   meaning of MJD would be a real harm to other people.
4. **The ISO week-year is still usable, but through a fixed offset.** Every date library can compute the ISO week
   date "in zone UTC+*h*," so the calendar arithmetic survives. What is lost is the identity "EMT year and week =
   what `date -u +%G-%V` prints."
5. **The weekday boundary moves with it.** Monday begins at the chosen instant everywhere. The choice of *sign* is a
   separate decision from the choice of instant: a day that starts at 20:00 UTC can be labelled as starting four
   hours *early* (UTC+4, the date runs ahead of Greenwich) or twenty hours *late* (UTC−20). Kiribati's UTC+14 is the
   precedent for how odd the second kind looks.
6. **It will need defending against every other candidate instant, forever.** A meridian chosen by population is
   chosen for the population of a particular decade. Greenwich has the one virtue that nobody has to be persuaded
   again.

**Did any precedent survive having its day boundary off the civil one?**

| Reckoning | Boundary | Outcome |
|---|---|---|
| Astronomical day | Greenwich noon | Abandoned 1925; forty years of resistance, then a naming muddle until 1928 |
| Nautical day | Noon, 12 h ahead | Abandoned 1805 (UK), 1848 (US) |
| Julian Day | Noon UT | **Survives** — but astronomers created Modified Julian Date in 1957 specifically to get a midnight boundary back, and the half-day difference is a standing source of error (Campbell in 1918: "0.5 day should be added to every Julian date prior to 1925 when comparing") |
| Swatch Internet Time | Midnight UTC+1 | Faded; the offset was its most criticised feature |
| Italian, Ottoman, Arabic hours | Sunset | Abandoned as civil time 1755–1968 |
| Jewish and Islamic religious day | Sunset | **Survives**, always beside a civil date |
| Japanese 30-hour clock, transit service day | About 5–6 a.m. | **Survives** as an industry notation beside the civil date |
| Rome 1883's universal day | Greenwich noon | Reversed a year later at Washington |

Every survivor is a second reckoning kept by a particular community beside the ordinary date, and each one put its
boundary where *that community* was inactive. None is a single shared date for people whose inactive hours differ.

## 10. What the history suggests for the choice

Offered as inputs to the computation, not as a recommendation on the answer.

- **The precedent for the method is good.** Astronomers, sailors, broadcasters and the 1884 conference all chose a
  day boundary by asking when the affected people were busy. That is the argument to make, and de Struve's
  sentence is the citation for it.
- **The precedent for the outcome is poor.** A boundary chosen for one group has always been kept *beside* the
  civil date, never instead of it.
- **Zero offset has a value of its own.** UTC midnight is the only candidate that keeps EMT identical to the UTC
  date, the ISO week date and MJD. Any other instant should have to beat it by enough to pay for points 1–6 above.
  If the population computation finds that the best instant is only modestly better than 00:00 UTC, history says
  to keep 00:00 UTC.
- **If the start does move, say why in the first sentence, and make it a whole number of something.** Swatch's
  mistake was an offset with no stated reason. An offset stated as "the instant at which the fewest people on Earth
  are awake," rounded to a round decimal of the day, is at least defensible on its face.
- **Keep the honest MJD.** Whatever the clock does, let the one-number form remain the international MJD, and
  state the constant that relates them.
