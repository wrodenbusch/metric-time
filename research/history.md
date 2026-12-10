# A history of how we tell time, and of every serious attempt to do what Earth Metric Time proposes

Compiled 2026-12-10 as the evidence base for `adversarial-review.md`.

**How to read the citations.** Every source is saved under `sources/` and listed in `sources/INDEX.md` with its
original URL. A bare filename in backticks (e.g. `clock-meridian-conference-1884-protocols.txt`) means that file in
`sources/`. Tags:

- **[V]** — the wording or number was read in the saved copy. Most [V] checks were done by the four research
  strands whose line-by-line notes are in `notes/`; the SI Brochure editions, the two CGPM resolutions and all
  computations on the proposal were re-checked by the coordinator.
- **[V-wp]** — verified, but only in a saved Wikipedia article (secondary).
- **[R]** — recalled or inferred; no saved source confirms it. Treat as unverified.

**Caution on verbatim quotation.** Passages quoted from archive.org OCR text (the *Procès-verbaux* of 1793–95, the
1895 Geographical Congress report, the *Journal of Calendar Reform*, the 1955 *Department of State Bulletin*, Fleming's
papers, the 1884 protocols) were cleaned by hand from uncorrected OCR. The sense was checked; the letter was not.
Compare with the page scans before printing any of them word for word.

The proposal under review ("EMT") is: time of day as a decimal fraction of the UTC day (`.534`); one worldwide clock,
no zones, no daylight saving; dates as `year:day` on the ISO 8601 week-numbering year (364 or 371 days), zero-based
days, no months, 13-week quarters, a leap week outside the quarters; a one-number form of decimal days since Monday
3 January 0000.

---

## Part I. Why we have what we have

### 1. Twenty-four hours

The 24 comes from Egypt as 12 + 12. The night was divided into 12 by the successive risings of 36 "decan" stars
(coffin-lid star clocks, by about 2150 BC); the day into 12 by sundial (ten divisions plus a twilight hour at each
end). These were *seasonal* hours — one twelfth of whatever daylight or darkness there was — and water clocks at
Karnak carried a separate scale for each month to cope [V-wp `clock-wp-hour.html`, `clock-wp-12-hour-clock.html`].
Equal ("equinoctial") hours were an astronomers' device, probably first applied to the whole day-and-night by
Hipparchus; ordinary life ran on unequal hours until the mechanical clock [V-wp `clock-wp-hour.html`,
`clock-wp-unequal-hours.html`].

Two things matter for the review. First, the day was already being divided by a *decimal* device in the same
civilisation: the decans marked ten-day periods, 36 × 10 + 5 = 365 [V-wp `decimal-wikipedia-decan.html`]. Second,
the origins strand found only secondary sources for this section; nothing here rests on a primary text.

### 2. Sixty minutes, sixty seconds

Base 60 is Babylonian arithmetic, carried into Greek astronomy for fractions of a degree. Applied to *time*, the
earliest attested sexagesimal subdivision of the hour into minutes, seconds, thirds and fourths is al-Biruni's,
about AD 1000. The names are Latin: *pars minuta prima* ("first small part") and *pars minuta secunda*. For
centuries these were units of calculation that no instrument could show; clocks displaying seconds appear only in
the later sixteenth century [V-wp `clock-wp-minute.html`, `clock-wp-second.html`, `clock-wp-sexagesimal.html`].

Each layer was added *beneath* the one above it — minutes under hours, seconds under minutes — and none replaced
what was already there. The second later became the base unit of physics, which is what blocked decimal time in
1897 (section 9).

### 3. Twelve-hour dials, AM and PM

The first mechanical clocks with dials showed 24 hours; the twice-twelve dial won later [V-wp
`clock-wp-12-hour-clock.html`]. The usual explanation — simpler striking trains and fewer strokes to count — is [R].

### 4. The seven-day week

A continuous seven-day cycle independent of the moon is first securely attested in Judaism (sixth century BC at the
latest). The planetary week spread through the Roman Empire in the first century AD; Constantine made Sunday a
public rest day in AD 321 [V-wp `cal-wp-week.html`]. "There is no record of the 7-day week cycle ever having been
broken. Calendar changes and reform have never interrupted the 7-day cycles" [V `cal-tondering-faq-week.html`].
The Gregorian reform of 1582 dropped ten dates and kept the weekdays running.

The week has been attacked by a state twice, and won both times within twelve years (sections 13 and 14). In 1805,
abolishing the Republican calendar, Laplace explained why: a small period "independent of months and years, such
as the week" avoids the disruption that year-end extra days caused to anything tied to the day of the décade, and
the week "circulates without interruption through the centuries" [V
`cal-france-pittoresque-retablissement-gregorien-1806.html`]. The same report concedes the cost that EMT's leap
week is designed to remove: "the number 7 being a divisor neither of the days of the month nor of the days of the
year, it is impossible ... to establish a rule of any convenience for finding the day of the month from that of
the week."

### 5. Months

The months are fossils of the Roman lunisolar calendar. Caesar's reform took effect on 1 January 45 BC and lasted
more than 1,600 years [V-wp `cal-wp-julian-calendar.html`]. The Gregorian correction (bull *Inter gravissimas*,
24 February 1582) removed ten days in October 1582 in order to restore the date of the equinox for Easter [V
`cal-inter-gravissimas-bluewaterarts-en.html`; Latin in `cal-inter-gravissimas-wikisource-la.html`]. The French
government's own orators said in 1805 that "nobody would dare propose the Roman calendar today, if it were new" —
while restoring it [V `cal-france-pittoresque-retablissement-gregorien-1806.html`].

**The adoption timescale is the base rate for any calendar change.** The bull bound only Catholic states. Prussia
followed in 1612; Britain in 1752; Japan 1873; Russia 1918; Greece 1923 [V-wp `cal-wp-adoption-gregorian.html`].
That is 341 years from the bull to the last European state, for a change that altered nothing about how a date
is written or spoken. Two episodes inside that history are directly instructive:

- **Sweden, 1700–1712.** Sweden chose to converge gradually by skipping leap days. It skipped one, the war
  intervened, and the country spent twelve years on a calendar shared with nobody — one day off the Julian, ten off
  the Gregorian — escaping only by adding a 30 February 1712 to go back [V-wp `cal-wp-swedish-calendar.html`].
  A phased transition created a third system.
- **Britain, 1752.** The Act had to legislate the money explicitly: nothing in it was to "accelerate or anticipate
  the time of payment of any rent or rents ... or sum or sums of money whatsoever" [V
  `cal-calendar-act-1750-legislation-gov-uk.html`]. The riots are probably a myth, but the complaints about rents
  and wages were real, and the UK tax year still ends on 5 April because of it [V-wp
  `cal-wp-calendar-new-style-act-1750.html`].

### 6. Time zones

Before railways every town kept local mean time ("Leeds time was six minutes behind London"). British railways
standardised on Greenwich from 1840 (Great Western) and 1847 (Railway Clearing House); the law followed in 1880.
In between, public clocks carried two minute hands [V-wp `clock-wp-railway-time.html`]. North American railways
adopted W. F. Allen's zones on 18 November 1883; US law caught up in 1918, thirty-five years later [V-wp
`clock-wp-standard-time.html`; V `clock-bipm-cctf-09-32-utc-history.pdf`].

**The 1884 International Meridian Conference did not create time zones**, and it is worth being exact about what
it did, because single-clock advocates often cite it. Its Final Act [V
`clock-meridian-conference-1884-protocols.txt`, from line 7742; https://www.gutenberg.org/ebooks/17759]:

- II. Greenwich as the initial meridian (22–1, France and Brazil abstaining).
- IV. "That the Conference proposes the adoption of a universal day for all purposes for which it may be found
  convenient, **and which shall not interfere with the use of local or other standard time where desirable.**"
- V. The universal day "is to begin for all the world at the moment of mean midnight of the initial meridian ... and
  is to be counted from zero up to twenty-four hours."
- VI. A hope that "the astronomical and nautical days will be arranged everywhere to begin at mean midnight."
- VII. A hope "that the technical studies designed to regulate and extend the application of the decimal system to
  the division of angular space and of time shall be resumed" (21–0, three abstaining).

So in 1884 the nations adopted a universal day *as a parallel reckoning explicitly barred from displacing local
time*, and expressed a non-binding hope about decimal time as a consolation to France. Zones spread by national
choice afterwards: France took Greenwich time only in 1911; a majority of countries had hourly zones by 1929; Nepal
was last, in 1986 [V-wp `clock-wp-time-in-france.html`, `clock-wp-time-zone.html`]. About a century, for a reform
that left everyone's noon within half an hour of where it had been.

### 7. Daylight saving

Proposed by Hudson (New Zealand, 1895) and Willett (*The Waste of Daylight*, 1907: four 20-minute steps each
spring and autumn [V `clock-willett-waste-of-daylight-1907.html`]); first adopted nationally by Germany and
Austria-Hungary on 30 April 1916 as a war measure [V-wp `clock-wp-daylight-saving-time.html`].

What the DST record shows is how little clock-versus-sun displacement people will tolerate, and how hard even an
unpopular convention is to remove:

| Experiment | Displacement | Outcome | Source |
|---|---|---|---|
| UK "British Standard Time", 1968–71 | +1 h all year | Ended by Commons free vote, 366 to 81 | [V-wp `clock-wp-british-summer-time.html`] |
| US year-round DST, Jan 1974 | +1 h in winter | Support fell from 79% to 42% in one winter; repealed Oct 1974 | [V-wp `clock-wp-permanent-dst.html`, `clock-wp-dst-emergency-act-1973.html`] |
| Portugal on Central European Time, 1992–96 | +1 h | Winter sunrise at 09:00, children asleep in class; reverted | [V-wp `clock-wp-time-in-portugal.html`] |
| Russia permanent summer time, 2011–14 | +1 h | Reversed, along with the 2010 cut from 11 zones to 9 | [V-wp `clock-wp-time-in-russia.html`] |
| Venezuela −4:30, 2007–16; North Korea +8:30, 2015–18 | 30 min, unilateral | Both reverted to align with neighbours | [V-wp `clock-wp-time-in-venezuela.html`, `clock-wp-time-in-north-korea.html`] |
| EU abolition of clock changes | none (just stop) | Parliament voted 2019; Council still blocked as of late 2026 because states cannot agree which time to keep | [V `clock-europarl-end-clock-change-2019.html`; V-wp `clock-wp-summer-time-in-europe.html`] |

### 8. UTC, leap seconds, and their abolition

Coordinated broadcasts began on 1 January 1960; the present UTC, with whole leap seconds, began on 1 January 1972
[V `clock-bipm-cctf-09-32-utc-history.pdf`]. Twenty-seven leap seconds were inserted between 1972 and 2016, all
positive [V `clock-iers-leap-seconds-list.txt`]. Each was implemented differently by different systems (section 26).

**CGPM 2022, Resolution 4** "decides that the maximum value for the difference (UT1-UTC) will be increased in, or
before, 2035" [V `clock-cgpm-2022-res4.html`; https://www.bipm.org/en/cgpm-2022/resolution-4].

**CGPM 2026, Resolution 5** — adopted this autumn, and newer than anything in `VISION.md` — "decides that
**continuous UTC will become effective on 20 May 2027**, the maximum value for the difference |UT1-UTC| will be
3 600 seconds (1 hour), ensuring the long term continuity for UTC for several centuries" [V, re-read by the
coordinator, `clock-cgpm-2026-res5.html`; https://www.bipm.org/en/cgpm-2026/resolution-5]. Two of its recitals bear
on EMT directly:

- "in many countries there are differences of more than one hour between local apparent solar time and civil time
  due to the choice of time zone, and changes of an hour are regularly introduced when daylight-saving time is
  used" — the metrologists' own justification for cutting the clock loose from the Earth's rotation is that civil
  time is *already* only loosely tied to the sun.
- the probability of a first *negative* leap second was estimated at "30 % ... by 2035", with preparation costs
  "similar to ... the millennium bug".

From 20 May 2027 a UTC day is 86,400 SI seconds with no exceptions for the foreseeable future.

---

## Part II. Decimal time of day: every serious attempt

### 9. China: a centiday for two thousand years

"In China, the interval from one midnight to the next was divided into 100 equal parts from the legendary era,
which were called *ke* ... Because 1 ke is equivalent to 0.24 hours, a single double hour is equivalent to
[8 + (1/3)] ke. In spite of this inconvenience of not having an integral number of ke in a double hour, the same
system ... continued until AD 1628, except for very short exceptional periods" when the day had 96, 108 or 120 ke.
"After 1628, the number of ke in a day became 96" [V `decimal-soma-2004-units-of-time-china-japan.pdf`, Sôma,
Kawabata & Tanikawa, PASJ 56 (2004) 887].

One *ke* was exactly EMT's centiday, 14.4 minutes. It coexisted with twelve double-hours for some two millennia,
and the mismatch (8⅓ per double-hour) was a recognised nuisance. It ended not by abolition but by being
*redefined to fit the hours*: 96 per day, a quarter of an hour each, which is what 刻 still means in modern Chinese
[V-wp `decimal-wikipedia-traditional-chinese-timekeeping.html`]. The decimal unit survived as long as it did because
it was the incumbent, and lost the moment the two systems were harmonised under foreign (Jesuit) astronomy.

(India's *ghatika*, 1/60 of a day, is another fraction-of-day clock that is not hour-based, but it is sexagesimal
[V-wp `decimal-wikipedia-hindu-units-of-time.html`].)

### 10. Revolutionary France, 1793–1795: the only time decimal time was law

**What the law said.** Decree of 4 frimaire an II (24 November 1793), art. XI: "Le jour, de minuit à minuit, est
divisé en 10 parties ou heures, chaque partie en dix autres ; ainsi de suite jusqu'à la plus petite portion
commensurable de la durée" — ten hours, each of 100 decimal minutes of 100 decimal seconds, binding on public
acts from 22 September 1794 [V `decimal-wikisource-decret-4-frimaire-an-II.html`]. The decimal minute was 86.4
seconds: exactly EMT's milliday.

**EMT's vocabulary was proposed in 1794.** Lagrange's report to the Commission des poids et mesures (8 germinal an
II) recommended dropping "hours, minutes, seconds" altogether: "les noms de *déci-jour*, *centi-jour*, etc.,
porteraient leur signification avec eux, et seraient d'ailleurs semblables à ceux qu'on a adoptés dans la division
du mètre." He wanted a one-hand watch with a 100-part dial and a spoken two-digit reading ("45"), with further
hands for ten-thousandths and hundred-thousandths of a day. The same report concedes the weakness: "dans la mesure
du temps, le système décimal est beaucoup moins important pour les besoins de la vie que dans toutes les autres
mesures; car, à l'exception des astronomes, personne n'a jamais de grands calculs à faire sur les heures, minutes
et secondes" [V `decimal-proces-verbaux-comite-instruction-publique-t03.txt`, pp. 605–606;
https://archive.org/details/procsverbauxdu03fran]. Delambre wrote the same instant as `0,386`, `0j386` or `3h 86'`
[V-wp `decimal-wikipedia-decimal-time.html`] — a bare fraction of the day as a clock reading is a notation of the
1790s.

**How far it got.** It was compulsory for about six and a half months. Dual-dial clocks and watches were made;
Toulouse had a one-hand decimal clock on the Capitole for five years; Marseille's administration minuted in decimal
hours; two of four faces of the Tuileries clock showed decimal time until at least 1801; Saint-Just carried a
decimal watch, and decimal time was "a clear demonstration of one's political position" [V
`decimal-shaw-2000-time-and-french-revolution-thesis.pdf`; V `decimal-vera-2009-decimal-time-misadventures.pdf`].
But "for the majority decimal time was an unnoticed novelty," and clerks who used it also wrote the old hour
alongside [V Shaw thesis].

**Why it stopped — the stated reasons.** The law of 18 germinal an III (7 April 1795), the same statute that
founded the metric system, art. 22: the decimal division of the day "est suspendue indéfiniment" [V
`decimal-proces-verbaux-comite-instruction-publique-t05.txt`, p. 561]. Suspended, never repealed. Prieur de la
Côte-d'Or gave the Convention five reasons [V same file, pp. 562–563]:

1. it offers "à la presque totalité de la nation aucun avantage marqué" and would only discredit the metric system;
2. "le comptage des heures n'est pas un objet commercial ni susceptible d'un règlement de police" — nobody buys or
   sells hours, so the state has no lever — and so "les anciens usages se maintiendraient par la force immense de
   l'habitude";
3. fear of confusion, which would require new names that would be hard to get into common speech;
4. "La dépense du changement des horloges serait énorme";
5. citizens and watchmakers would resist, as a recent design competition had shown.

Prieur's underlying distinction is the most useful sentence in this whole history: "Les hommes ont un besoin
presque continuel de **compter** les heures, et très peu ont des **calculs** à faire à leur sujet." People read
the time constantly and almost never do arithmetic with it; decimals help only arithmetic. He then predicted where
it *would* survive: "dans les calculs astronomiques ... la division décimale du temps est plus commode. Il sera
donc bon de la réserver pour ces cas." That is exactly what happened (section 12).

### 11. The nineteenth-century revival, 1884–1900

- **Washington 1884**: Resolution VII (section 6). The French ministerial commission appointed to follow it up never
  met [V `decimal-bureau-des-longitudes-en-societe-hal.pdf`, p. 107].
- **Joseph de Rey-Pailhade and the *cé*.** From 1893 the Toulouse Geographical Society proposed "to divide the day
  from twelve o'clock night to twelve o'clock night into 100 *cés* (abbreviation of *centijour*)" with decimal
  subdivisions; he exhibited a working Leroy watch-chronometer, published tables, and planned "twenty-five or
  thirty years" of dual graduation. The 1895 International Geographical Congress merely asked societies to consider
  it [V `decimal-report-sixth-intl-geographical-congress-1895.txt`, pp. 255–256]. His scheme kept national offsets
  from universal time as whole numbers of *cés* — a decimal day *with zones*. His diagnosis: "elle n'a contre elle
  que les habitudes acquises" [V HAL volume p. 108]. At the 1900 chronometry congress he retreated to confining it
  "to men of science" [V `decimal-nature-1902-congres-chronometrie-1900-review.txt`].
- **The Bureau des Longitudes commission, 1897** (Loewy presiding, Henri Poincaré rapporteur). It rejected the
  decimal day and proposed keeping 24 hours and decimalising the hour, because that "respecterait les habitudes du
  public, pour qui l'heure est l'unité fondamentale du temps" and keeps the day divisible by 3, 4, 6 and 8. Its
  three constraints: public habit; scientists' own legacy tables; and "les répugnances des physiciens ... pour qui
  la seconde, base du système C.G.S. est l'unité fondamentale de temps." And the network-effect argument in one
  line: "le système actuel a bien des inconvénients, mais il a un grand avantage : **il est universel** ; toutes
  les nations l'ont adopté." Poincaré on 1793: "la nouvelle unité de temps, beaucoup trop longue, trop contraire
  aux habitudes du public, ne fut acceptée de personne." The plan required an international congress; Sweden-Norway,
  the United States and Germany declined in 1899–1900, and on 11 July 1900 the Foreign Minister saw "no reason to
  convene a meeting" [V `decimal-bureau-des-longitudes-en-societe-hal.pdf`, pp. 109–112].
- **Guyou's sea trial**: decimal-hour chronometers had "a nine months' trial on five French cruisers" about 1900 [V
  Nature review above] — one of very few operational trials after 1795.
- The same Bureau found that "on peut décimaliser la circonférence sans changer l'unité de temps ... c'est
  précisément la réforme du temps qui a toujours suscité le plus d'opposition" [V HAL p. 112]. The decimal angle
  (grade/gon) survived inside state survey and artillery services, where there was one institution, its own
  instruments, and no public habit to displace.

### 12. Where the decimal day succeeded: astronomy, space and the spreadsheet

Prieur's prediction held. A decimal fraction of the day, attached to a day count or a date, has been in continuous
professional use for two centuries:

- **Julian Day** (Scaliger's period, 1583; Herschel's day numbers, 1849), beginning at noon because the
  astronomers' day then did; **Modified Julian Date** (Smithsonian, 1957; JD − 2400000.5, midnight start) [V-wp
  `decimal-wikipedia-julian-day.html`; Herschel in `decimal-herschel-outlines-of-astronomy-1878.txt`]. Laplace and
  Herschel both wrote times as decimals of a day.
- The bodies that *realise UTC* use it among themselves: BIPM's Circular T and the IERS bulletins are indexed by
  MJD with decimals [V `decimal-bipm-circular-t-sample.txt`, `decimal-iers-bulletin-a-latest.txt`].
- **Minor Planet Center** observations: "YYYY MM DD.dddddd ... normally ... to a precision of 0.00001 days", in UTC
  [V `decimal-mpc-observation-format.html`].
- **NORAD two-line elements**: two-digit year, then "Day of the year and fractional portion of the day", e.g.
  `19177.23430000` [V `decimal-celestrak-tle-format.html`]. This is structurally EMT's `2019:177.2343`, and has
  been the standard format for published satellite orbits for decades.
- **Every spreadsheet** stores time of day as a fraction of a day: "January 1, 1900 at noon is 2.5" [V
  `decimal-google-sheets-date-serial.html`]; likewise OLE Automation dates, MATLAB `datenum`, SQLite `julianday()`.

With the success came standing warnings that apply to EMT without modification:

- IAU 1997 Resolution B1: state the definition whenever MJD is used; intervals from "non-uniform time scales, such
  as UTC, may need to be corrected for ... leap seconds" [V `decimal-iau-1997-resolution-b1.pdf`].
- IAU SOFA: "it is inappropriate to express UTC as a Julian Date, because there will be an ambiguity during a leap
  second" [V `decimal-sofa-time-scales-cookbook.pdf`, §3.5.1]. NASA's SPICE toolkit refuses MJD outright "because
  this term has multiple definitions" [V `decimal-naif-spice-time-required-reading.html`].
- Reingold and Dershowitz, who defined the Rata Die day count: "Such a reckoning of time is, evidently, extremely
  awkward for human beings and is not in common use, except among astronomers" [V
  `decimal-reingold-dershowitz-1990-calendrical-calculations.pdf`].

Decimal subdivision also won wherever time is *summed and multiplied by money* — again Prieur's "calcul": payroll
in tenths or hundredths of an hour (29 CFR 785.48(b)), the German *Industrieminute*, lawyers' six-minute units,
aircraft Hobbs meters, and industrial engineering's TMU (1/100,000 hour) [V `decimal-ecfr-29cfr785-48-rounding.html`;
V-wp `decimal-wikipedia-de-industrieminute.html`, `decimal-wikipedia-methods-time-measurement.html`]. In every one of
these the *hour was kept* and only what lies beneath it was decimalised — the Poincaré compromise, adopted
piecemeal. Decimal degrees displaced degrees-minutes-seconds the same way.

### 13. Swatch Internet Time, 1998

Swatch divided the day into 1000 ".beats" of 1 min 26.4 s — exactly one milliday — written `@534`, with no time
zones. "We are not just creating a new way of measuring time, we are also creating a new meridian in Biel,
Switzerland, home of Swatch" [V `decimal-swatch-com-1999-what-is-internet-time-wayback.html`]. "Biel Mean Time" is
UTC+1, so **EMT's three-digit clock is Swatch Internet Time shifted by 41⅔ beats** (`.534` = `@575`).

It had more behind it than any decimal clock since 1793: a global watch brand, Nicholas Negroponte at the launch,
"40 million hits ... in December" 1998, Beat watches at $80, display on CNN.com, ICQ, the Ericsson T20e phone and
*Phantasy Star Online*, and a format letter in PHP that still ships [V `decimal-cnn-1999-internet-time-will-beat-go-on.html`;
V-wp `decimal-wikipedia-swatch-internet-time.html`; V `decimal-php-datetime-format-swatch-B.html`]. Contemporary
critics attacked the corporate meridian ("no single company ... can simply claim to set such an important
standard") [V `decimal-lovink-1998-net-times-not-swatch-time.html`], and CNN's reporter asked the question that was
never answered: "Don't we already have a universal time standard, known as Greenwich Mean Time? But hardly anyone
uses GMT outside of professional contexts." Swatch stopped marketing Beat watches. Measured today: 110 GitHub
repositories mention it, the most popular with 41 stars [V `decimal-github-api-search-swatch-internet-time.json`].
No usability study of it was ever published that our search could find [`notes/hfsw-notes.md` A5].

Two details matter. The official system stopped at three digits and users invented "centibeats" for more — the same
three-then-five-digit shape as EMT [V `decimal-budts-internettime-centibeats-wayback.html`]. And it was only ever a
*second* clock for arranging online meetings; nobody's date ever depended on it.

Other schemes: New Earth Time (1999, 360 "degrees" per day on UTC), no adoption [V-wp
`decimal-wikipedia-new-earth-time.html`].

---

## Part III. Calendar reform: every serious attempt

### 14. The French Republican calendar, 1793–1805

Twelve months of 30 days in three ten-day *décades*, plus five or six year-end days. The week came back first (the
Concordat, Easter 1802); the rest was abolished from 1 January 1806 by the sénatus-consulte of 22 fructidor an XIII
[V `cal-senatus-consulte-22-fructidor-xiii-napoleon-empire.html`]. The government named two "essential defects":
a leap rule tied to the true equinox, so that "sans être un peu astronome, on ne peut savoir précisément le nombre
de jours qu'on doit donner à chaque année", and an epoch that commemorated civil discord. Laplace's report gives
the decisive one: "le plus grave inconvénient ... est l'embarras qu'il produit dans nos relations extérieures: en
nous isolant ... au milieu de l'Europe; ce qui subsisterait toujours; car nous ne devons pas espérer que ce
calendrier soit jamais universellement admis." It also records that the calendar "n'avait jamais été adopté en
France universellement: il en résultait une double manière de diviser l'année" [V
`cal-france-pittoresque-retablissement-gregorien-1806.html`]. Twelve years of state compulsion produced a dual
system, not a conversion. (The popular grievance — one rest day in ten rather than seven — is the standard account
in Zerubavel and Shaw, not obtained: [R].)

### 15. The Soviet work-week, 1929–1940

The Gregorian date was never touched; the rest cycle was. The continuous five-day week (*nepreryvka*) of 1929 gave
each worker a staggered day off. A contemporary account: "the uninterrupted week ... did not work. The chief
trouble appeared to be in the staggered Free Day, and most objections on this score came from the families ...
each working member of the family seemed to have a Free Day different from that of all other members" [V
`cal-jcr-1939-1940-vol9-10.txt`, Parry, *Journal of Calendar Reform* 1940]. A common six-day week followed in
1931; the seven-day week with Sunday rest returned on 27 June 1940 [V-wp `cal-wp-soviet-calendar.html`]. Lesson:
people defend *simultaneity of days* — being off, or at work, on the same day as the people they live with.

### 16. Thirteen months: Comte, Cotsworth, Eastman, the League of Nations

The International Fixed Calendar (13 months of 28 days plus a "Year Day" belonging to no week) had George Eastman's
money from 1925. Eastman Kodak used it internally from 1928; an AP report of September 1988 records its end
because "It's time to harmonize the calendar," adding that it "makes little difference to Kodak employees, except
that department heads who make out 13 financial reports a year now will fill out only 12" [V
`cal-kodak-ap-1988-newspapers-com.html`]. Thirteen-period accounting was widespread in the 1920s — "one of the
largest distributing companies uses it in its fifteen thousand chain stores"; "All British railway companies
unanimously adopted the Cotsworth Plan for cost purposes" [V `cal-thirteen-month-calendar-wikisource.html`] — and
survives today (Costco reports "thirteen four-week periods" [V `cal-costco-10k-fy2023.html`]). Private business
adoption never converted into civil reform.

The League of Nations examined about 185 schemes. Two findings in its 1931 preparatory report bear on EMT [V
`cal-lon-1931-conference-nls-193984356.pdf`]:

- Blank days were opposed above all by "the Jews and the Seventh-Day Adventists," because with them "the Sabbath
  would no longer always coincide with the Saturday of the civil calendar." This, and later the Holy See's
  statement that blank days "would be incompatible with venerable and ancient traditions" [V `cal-jcr-1937-vol7.txt`],
  is what killed every twentieth-century reform.
- **The League explicitly rejected the leap-week alternative.** A 364-day year with "a 'supplementary' week in
  certain years ... proposed by certain representatives of religious authorities opposed to a break in the
  continuity of the week ... would, in the opinion of the Special Committee of Enquiry ... be inferior to the
  existing calendar and cannot be considered at all." No reasoning is given in the passage. The World Calendar
  camp's argument against it (P. W. Wilson, 1935) was that the solstices would wander and that "the Leap Week is
  impossible" [V `cal-wilson-leap-week-jcr-1935.txt`]; his figure of 14 days is wrong for the ISO rule (section 18).

In 1937 the League dropped the subject: of 69 states consulted, 37 had not replied [V `cal-jcr-1937-vol7.txt`].

### 17. The World Calendar at the United Nations, 1947–1956

Elisabeth Achelis's calendar (equal 91-day quarters, a year-end "Worldsday" outside the week) was sponsored at
ECOSOC by India in 1953–54. The United States reply of 21 March 1955: "The United States Government does not favor
any action by the United Nations to revise the present calendar. This Government cannot in any way promote a
change of this nature, which would intimately affect every inhabitant of this country, unless such a reform were
favored by a substantial majority of the citizens ... This Government, furthermore, recommends that no further
study of the subject should be undertaken" [V `cal-dept-of-state-bulletin-1955-04-11_32_824.txt`]; the ground, in a
secondary transcription, was that a blank day "would disrupt the seven-day sabbatical cycle" [V
`cal-us-reply-1955-strangeside.html`]. Other replies: the Netherlands, not "until a considerable part of the
population is insisting on such a step"; the Philippines, "no compelling reasons"; only 30 of 80 governments
answered [V `cal-jcr-1953-1955-vol23-25.txt`]. "Ecosoc in 1956 ... adjourned consideration *sine die*. There the
matter will remain" [V `cal-hansard-lords-1962-07-24-fixed-easter.html`].

### 18. Leap-week calendars — EMT's own family

**One really worked.** "The Icelandic calendar, which for centuries was the civil calendar on Iceland, has a year
of 52 weeks, that is 364 days; this is kept in step with the tropical year ... by the intercalation of a leap week
some years. The basic subunit is the week; dates were traditionally given by the day of week and a counting of the
number of weeks." It was in civil use "from the 10th to the 18th century," and its leap week (*sumarauki*) sat
outside the months, in midsummer [V `cal-janson-icelandic-calendar.pdf`, Svante Janson, Uppsala]. From the twelfth
century its leap weeks were placed by reference to the church calendar: it ran as a satellite of the Julian
calendar, as the ISO week-year runs as a satellite of the Gregorian. It is the nearest real precedent for EMT's
calendar, and it was eventually displaced by the calendar of church and state.

**Modern proposals**, none adopted anywhere:

- *Pax* (Colligan, 1930): 13 × 28 days plus a leap-week month [V-wp `cal-wp-pax-calendar.html`].
- *Symmetry454* (Bromberg, 2004): 4-5-4-week quarters, months starting on Monday, a smoother leap rule. Bromberg
  notes that the ISO rule is the one common leap-week rule that does *not* spread leap years smoothly [V
  `cal-bromberg-kalendis-leap-rules.html`].
- **Hanke–Henry Permanent Calendar** (Johns Hopkins, 2011–). 91-day quarters of 30-30-31-day months, a leap week
  ("Xtr") at year end whenever "the corresponding Gregorian year either starts on a Thursday, or ends on a
  Thursday" — exactly the ISO 53-week test [V `cal-henry-jhu-calendar-2012.html`; computation in
  `cal-own-computation-iso-leapweek.txt`]. In 2016 the week start moved from Sunday to Monday "to better comply
  with ... ISO 8601" [V-wp `cal-wp-hanke-henry.html`]. **From then its year is the ISO week-numbering year: the
  same year as EMT's.** It is bundled with "the abolition of all time zones, as well as of daylight savings time,
  and the adoption of ... Universal Time" [V `clock-hanke-henry-changing-times-cato-2012.html`]. So the
  Hanke–Henry package is EMT's calendar with months kept, plus EMT's single clock with hours kept.
  Its proponents are a prominent economist and an astrophysicist; it has had fifteen years of coverage in CNN, CBS,
  the *Wall Street Journal* and *Popular Science* [V `cal-hanke-henry-site-media.html`]. Its target adoption date
  has moved from 1 January 2017 to 2018 to 2024, and the site still says 2024 [V `cal-henry-jhu-calendar-2012.html`,
  `cal-henry-jhu-calendar-2018.html`, `cal-hanke-henry-site-qanda.html`]. Its app was withdrawn in 2018. No
  government, company or standards body has adopted it. Their own answers to the standard objections are worth
  reading as the best available: birthdays in the leap week — "Be like Queen Elizabeth: celebrate your birthday on
  a date of your choosing!"; farmers — "The Gregorian Calendar does not cease to exist."

**The ISO week-year measured** [V by computation, `cal-own-computation-iso-leapweek.txt`]: 71 long years per 400,
at gaps of 5, 6 and once 7 years (next: 2026, 2032, 2037, 2043); the year starts within three days either side of
1 January; the June solstice falls anywhere in a nine-day window of day numbers (against three in the Gregorian
calendar); 1 day in 294 lies in a leap week; a long year is 1.9% longer than a short one.

### 19. The ISO week date, and who actually uses it

The rule, from the freely available 2016 working draft of ISO 8601-1 [V `cal-loc-iso-wd-8601-1-2016.pdf`]: a
calendar week is "seven calendar days starting with a Monday"; "the first calendar week of a year is that one which
includes the first Thursday of that year"; "A calendar year has 52 or 53 calendar weeks"; and "for certain calendar
days the calendar date contains a different calendar year than the week date. For instance: Sunday 1 January 1995
is ... [1994-W52-7]." Ordinal dates are one-based (`001`–`366`), weeks one-based (`W01`–`W53`), weekdays 1–7; **ISO
numbers nothing from zero**. The published ISO 8601-1:2019 is paywalled and was not obtained.

Week numbering was standardised in ISO/R 2015 (1971). Germany's own DIN 1355 had Sunday-start weeks and "week 1
contains 1 January" from 1943 and changed to Monday-start only in 1975 [V-wp `cal-dewp-din-1355-1.html`]. "Week 1"
is not globally agreed even now: North America and others start weeks on Sunday with week 1 containing 1 January;
the Middle East on Saturday; Excel ships both `WEEKNUM` systems plus `ISOWEEKNUM`; the US CDC's epidemiological
"MMWR week" uses the ISO majority rule with a *Sunday* start [V-wp `cal-wp-week.html`; V `cal-ms-excel-weeknum.html`,
`cal-cdc-mmwr-week-factsheet.pdf`]. Everyday use of week numbers in the Nordic countries, Germany and the
Netherlands is [R].

**The leap-week year already exists in commerce and law, under other names:**

- US tax law: a year "which varies from 52 to 53 weeks and ends always on the same day of the week" is a lawful
  taxable year (26 U.S.C. §441(f)). Because every other statute speaks in months, §441(f)(2) must add a rule
  treating such a year as beginning and ending at the nearest month boundary [V `cal-26usc-441-cornell.html`]. The
  ISO week-year qualifies as "the Sunday nearest 31 December" [V computation].
- Apple, Intel, Costco, Target, Home Depot and most large retailers use 52/53-week years. Every long year carries
  a footnote: "The extra week in 2023 contributed $1.7 billion of sales" (Target); "The 53rd week increased diluted
  earnings per share by approximately $0.30 ... comparable sales ... exclude the 53rd week" (Home Depot) [V
  `cal-target-10k-fy2023.html`, `cal-homedepot-10k-fy2024.html`, `cal-apple-10k-fy2023.html`]. Apple puts the extra
  week *inside* a 14-week first quarter; nobody found puts it outside the quarters.
- The US National Retail Federation 4-5-4 calendar (in use since the 1940s) has Sunday-start weeks and its own
  53-week rule; it "restates a 53-week year in the subsequent year" and publishes two versions of each long year [V
  `cal-nrf-454-calendar.html`]. Its long years occur as often as ISO's (71 per 400) and never coincide with them
  [V computation].
- Payroll: UK PAYE has a formal "Week 53" procedure, and workers paid in a 53-pay-day year can end up with a tax
  underpayment [V `cal-hmrc-paye70015-non-standard-pay-days.html`, `cal-litrg-week53-april-2024.html`]. US employers
  on fortnightly pay face a 27th pay period in 2026 [V `cal-fisherphillips-27-pay-periods-2026.html`].

**Month-free dates in mass use** are all machine or lot codes sitting beside the civil date, and all count from 1:
US egg cartons ("001 ... 365" [V `cal-usda-fsis-food-product-dating.html`]), tyre week-and-year codes [V
`cal-nhtsa-tires.html`], military and NASA "Julian dates" (a misnomer for day-of-year [V-wp
`cal-wp-ordinal-date.html`]). No civil calendar found numbers its days from zero.

---

## Part IV. One clock for the world

### 20. Sandford Fleming's Cosmic Time

Fleming is the most serious advocate a single world clock has ever had, and he wrote down both sides himself [V
`clock-fleming-1879-papers-time-reckoning-prime-meridian.txt`; https://archive.org/details/cihm_03135; and his
speech in the 1884 protocols].

- The design: one 24-part day for the whole Earth, its parts denoted by **letters rather than numbers** precisely
  so that they would not be confused with local hours: "they ought not to be considered hours in the ordinary sense."
- The concession: "dawn and dusk, light and darkness, will sweep round the globe ... The position of the sun in
  every local sky will always control domestic usages and continue to govern social customs."
- The practical plan: dual-dial watches — "local time would be employed for all domestic and ordinary purposes,
  cosmopolitan time would be used for all purposes not local" — plus 24 "sub-standards," which became time zones.
- The long-run hope, stated at Washington in 1884: "People will get up and retire to bed, begin and end work, take
  breakfast and dinner at the same periods of the day as at present ... The one alteration will be in the notation
  of the hours ... this change will at first create some bewilderment ... In a few years, however, this feeling
  must pass away."

That last passage is word for word the modern argument. The replies it drew:

- Professor J. C. Adams: it "would be attended with great inconvenience, because it departs from the usages and
  habits now existing. That, to my mind, is a very great and insuperable objection, and I do not see any
  countervailing advantage."
- W. F. Allen, who had put the whole continent on standard time the year before: "To adopt the time of a universal
  day for all transportation purposes throughout the world, and to use it collaterally with local time, would simply
  restore, and possibly still more complicate, the very condition of things ... which the movement of last year was
  intended to ... obviate." And: "The public ... will refuse to adopt a standard which would materially alter their
  accustomed habits of thought and of language in every-day life. That this position is absurd may be argued, and,
  perhaps, admitted, but it is a fact."

Of Fleming's package, the zones were adopted worldwide within fifty years. The single clock for daily life was
adopted nowhere. It survives as UTC in exactly the niches he first named: telegraphy, transport, science.

### 21. Modern proposals and the standard rebuttal

- **Hanke and Henry** (section 18): "The readings on the clocks, and the date on the calendar, would be the same
  for all." They cite China and airline pilots as precedents, and concede that zones would persist as "'working
  hours' zones" [V `clock-hanke-henry-changing-times-cato-2012.html`, `cal-hanke-henry-site-qanda.html`]. They do
  not discuss the date changing at midday.
- **Matthew Yglesias** (Vox, 2014): "Everyone on the planet should operate according to a single time ... and then
  local schedules could differ from place to place" [V `clock-yglesias-vox-case-against-time-zones-2014.html`].
- **qntm, "So You Want To Abolish Time Zones"** (2015), the canonical rebuttal [V `clock-qntm-abolish-time-zones.html`;
  https://qntm.org/abolish]. "What time is it there?" really asks what people there are doing now; a universal
  clock cannot answer it without a table of local offsets, and that table is time zones. On the date: "You can't
  say 'it's Saturday today' anymore"; days acquire hybrid names; whether "Friday/Saturday" is a weekday is no
  longer a universal fact; Sabbath and trading law become contested. His summary: abolition "means 'days' are no
  longer the same as 'days' ... is a staggering inconvenience for a minimum of five billion people ... is not
  simpler."

### 22. Natural experiments: the clock decoupled from the sun

**China and Xinjiang.** One official zone since 1949 across about five solar hours. Two coping mechanisms are both
visible. Officialdom and Han residents keep Beijing time and shift the schedule: "Xinjiang residents who use
Beijing Time typically schedule their activities two hours after the usual time" [V-wp `clock-wp-xinjiang-time.html`].
Uyghurs keep an unofficial local clock two hours behind: "How you set your watch depends not only on the
neighborhood, but on your profession and ethnicity, religion and loyalty ... Some bus lines use Xinjiang time and
others Beijing time"; a guide: "I say to the Chinese guy, come at 4 o'clock, and to the Uighur guy, come at 2
o'clock"; and why it is bearable: the two groups "have as little to do with each other as possible" [V
`clock-latimes-clocks-square-off-xinjiang-2009.html`]. Every stated time needs a tag saying which clock is meant,
and the choice of clock became a political marker — Human Rights Watch records a man detained "for having set his
watch to [the unofficial] Urumqi time" [V `clock-hrw-xinjiang-2018-eradicating-ideological-viruses.html`]. China is
the precedent single-clock advocates cite. What it shows is that a two-hour offset is survivable by reposting
hours, at the price of a persistent second clock. And the date still changes while people sleep.

**India.** One zone over about two solar hours. Assam's tea gardens keep unofficial "chai bagan time" an hour ahead
[V `clock-currentscience-two-time-zones-india-2018.pdf`]. The measured cost: "an hour delay in sunset time reduces
children's sleep by roughly 30 minutes ... children go to bed later [but] fail to compensate by waking up later,"
with lower schooling as a result [V `hf-jagnani-2024-childrens-sleep-restat.pdf`]. In the US, the late-sunset side
of a zone boundary sleeps 19 minutes less, with higher obesity and 3% lower wages [V
`hf-giuntella-mazzonna-2019-sunset-time-postprint.pdf`].

**What the chronobiology says overall** (`notes/hfsw-notes.md` A1): the body follows the sun — "the human clock
entrains to sun time" [V `hf-roenneberg-2007-human-clock-entrains-to-sun-time.html`] — while institutions follow
the clock and one another, and the harm is the gap. There is evidence on the other side: across 19 countries,
work and meal times sit at similar *solar* positions under very different clock labels [V abstract, arXiv
1707.09803, `hf-arxiv-1707.09803-martin-olalla-latitudinal-trends.pdf`], which shows people do live comfortably
with arbitrary local labels. But where a single numeric schedule is shared across longitudes, people conform to it:
"an exogenous shock to time in one area ... leads its residents to alter their work schedules to continue
coordinating their activities with those of people elsewhere" [V `hf-hamermesh-2006-cues-timing-nber-w12350.pdf`].
No study measures a pure relabelling, because none has ever happened.

**Communities already on UTC.** Aviation and the military ("Zulu"), meteorology, amateur radio, the ISS. In every
case UTC is a *second* clock kept by trained people beside a local one, for coordination and records; none uses it
to schedule meals or days off. Even with no sun to follow, Antarctic stations do not default to UTC: McMurdo and
the South Pole keep New Zealand time, including its daylight saving, because that is where their supplies and
phone calls come from [V-wp `clock-wp-time-in-antarctica.html`]. The ISS runs on UTC, but its crew's sleep is set
*to* the clock, so their date changes while they sleep [V-wp `clock-wp-iss.html`]. No population was found that
uses UTC as its only clock for daily life at a longitude far from Greenwich.

**Clock conventions that were successfully replaced.** Japan abandoned seasonal hours in 1873; the Ottoman
sunset-zero clock ended in 1926; Saudi "Arabic time" in 1968; Italian sunset-counted hours in the eighteenth and
nineteenth centuries [V-wp `clock-wp-japanese-clock.html`, `clock-wp-time-in-turkey.html`,
`clock-wp-time-in-saudi-arabia.html`, `clock-wp-hour.html`]. Every one moved a society *onto* the convention its
trading partners already used, by order of a modernising state, after decades of running two clocks. No case was
found of a society moving *off* the shared convention.

**Dual clocks that are stable.** Ethiopia counts hours from dawn, six hours offset from the international reading;
Swahili speakers do the same and switch system with the language; Thailand keeps a colloquial six-hour clock [V-wp
`clock-wp-time-in-ethiopia.html`, `clock-wp-swahili-time.html`, `clock-wp-thai-six-hour-clock.html`]. These are the
best evidence that a *constant, local* relabelling of hours is cognitively cheap — and that coexistence requires
saying which system you mean.

### 23. The date line, and a date that changes while people are awake

Under a UTC date the date and the weekday change at local clock time 16:00–17:00 in Los Angeles, 18:00–19:00 in
Chicago, 19:00–20:00 in New York, 05:30 in India, 08:00 in China, 09:00 in Japan, 10:00–11:00 in Sydney and
12:00–13:00 in Auckland [computed].

**Societies care which day they share with their partners.** The Philippines deleted 31 December 1844 to align with
Asia; Alaska repeated a weekday in 1867; Kiribati moved its eastern islands across the line at the end of 1994;
Samoa deleted 30 December 2011 so as to have "five working days of continuous contact" with New Zealand and
Australia — "While it's Friday here, it's Saturday in New Zealand, and when we're at church on Sunday, they're
already conducting business in Sydney" [V-wp `clock-wp-international-date-line.html`, `clock-wp-time-in-kiribati.html`;
V `clock-samoa-bbc-2011-skip-day.html`]. Under a UTC date every place shares one date label, but the working day
across the Pacific and East Asia straddles two — the condition Samoa and Kiribati paid to escape.

**Precedents for a date boundary during waking hours:**

1. **The astronomical day.** Until 31 December 1924 the astronomical almanacs began the day at noon (since the first Nautical Almanac of 1767, per the strand notes: [R] for the start date), chosen so that
   the date would *not* change during the astronomers' working period, the night. At Washington in 1884 a letter
   from Professor Valentiner was read into the record: "it is the astronomer only that must give way. For all
   purposes of civil life one cannot begin the day in the middle of the day-light — that is to say, in the middle
   of that interval during which work is prosecuted ... it would in civil life be simply impossible to bring about
   a change of date in the middle of the daylight" [V `clock-meridian-conference-1884-protocols.txt`, lines
   6686–6722]. Astronomers held out for forty years against Resolution VI and gave way in 1925 because two day
   conventions side by side were worse. The switch left "GMT" ambiguous by twelve hours; the term "Universal Time"
   was coined in 1928 to end the muddle [V `clock-bipm-cctf-09-32-utc-history.pdf`;
   `clock-campbell-1918-beginning-astronomical-day-pasp.pdf`].
2. **The nautical day** began at noon, when the ship's position was fixed; the Royal Navy ran three day
   conventions at once until 1805 and abolished it because of log-book errors [V-wp `clock-wp-nautical-time.html`].
3. **Sunset-start days** (Jewish, Islamic, Italian, Ottoman). Hundreds of millions have lived with a date that
   changes in the early evening — but at a natural boundary, moving with the sun, and in civil use it was given up
   for midnight on contact with railways and telegraphs.
4. **Conventions that push the boundary away from activity.** Japanese bars and broadcasters write "25:00" and
   "30時"; the GTFS transit standard allows times beyond 24:00:00 for trips past midnight [V-wp
   `clock-wp-date-time-notation-japan.html`; V `clock-gtfs-reference-stop-times.html`]. When activity spans
   midnight, people bend the notation rather than change the date mid-activity.

**No precedent was found of a general population living with a civil date that changes in the middle of the working
day.** Every mid-activity date boundary on record belonged to specialists, ran in parallel with the civil date, and
was eventually abandoned for civil midnight.

---

## Part V. What the standards bodies actually say

### 24. The SI Brochure on prefixes and the day

The coordinator's request was to verify the claim that the SI Brochure says prefixes are not used with non-SI units
of time. **It did say so, in every edition from 2006 to 2024. The current text, revised in June 2026, no longer
does.** All four texts are saved and were read directly:

- **8th edition (2006)** [V `std-si-brochure-8-2006-wayback.pdf`]: "Prefix names and symbols are used with a number
  of non-SI units (see Chapter 5), but they are never used with the units of time: minute, min; hour, h; day, d."
  And in chapter 4: "The SI prefixes are used with several of these units, but not with the units of time."
- **9th edition as first published (2019)** [V `std-si-brochure-9-2019-original-wayback.pdf`]: "the CIPM has
  accepted some non-SI units for use with the SI; these are listed in Table 8 ... The SI prefixes can be used with
  several of these units, but not, for example, with the non-SI units of time." Table 8 is titled "Non-SI units
  accepted for use with the SI Units."
- **9th edition V3.01 (2024)** [V `std-si-brochure-9-v3.01-2024-wayback.pdf`]: the same sentence and the same
  table title.
- **9th edition V4.01 (June 2026), the current text** [V `sw-bipm-si-brochure-9.pdf`; cover reads "V4.01 June
  2026"]: chapter 4 has been rewritten. It now opens "It is recognized that some non-SI units are widely used and
  that this is expected to continue for many years ... A non-exhaustive list of non-SI units is given in Table 8,
  grouped into indicative unit categories." The table is titled simply "Table 8. Non-SI units," with minute, hour
  and day under "Long-standing units of time and angle" (day: "1 d = 24 h = 86 400 s"). **The sentence forbidding
  prefixes with units of time is gone**, and so is the phrase "accepted for use with the SI" as the table's
  description. The text is now silent on prefixing the day. (The same table's footnote on angle still records that
  astronomers use milliarcseconds — prefixes on a non-SI unit.)

So: no current SI text prohibits "milliday," and none endorses it. The proposal's sentence "listed in the SI
Brochure as a non-SI unit accepted for use with the SI" describes the 2006–2024 wording, not the current one.

One rule in the current Brochure does cut against EMT's notation: §5.4.4, "If the number is between +1 and −1, then
the decimal marker is always preceded by a zero. For example −0.234 but not −.234" [V `sw-bipm-si-brochure-9.pdf`].
The US NIST guide says the same: "0.25 s is the correct form, not .25 s" [V `sw-nist-sp811-2008.pdf`]. And CGPM
2003 Resolution 10 makes the decimal marker "either the point on the line or the comma on the line" [V
`sw-cgpm-2003-resolution-10-decimal-marker.html`].

### 25. ISO 8601 and the CGPM

ISO week-year rules: section 19. The CGPM leap-second decisions of 2022 and 2026: section 8. ISO 8601 identifies
year 0000 with 1 BC and requires mutual agreement for years before 1583 [V-wp `sw-iso8601-wikipedia.html`].

---

## Part VI. Human factors, transition costs, and software failure history

### 26. How date and time representations fail in software

The detailed record, with post-mortems, is in `notes/hfsw-notes.md` part B. The parts that bear on EMT's specific
choices:

- **The week-year is a known trap.** Unicode's date-pattern standard warns that the week-based year "may differ
  from calendar year 'y' near a year transition" [V `sw-unicode-ldml-tr35-dates.html`]. On 29 December 2014
  Twitter's Android clients were locked out for about five hours because a service formatted the ISO week-year
  (2015) as the year [V `cal-guardian-twitter-2015-date-bug.html`, `sw-twitter-2014-bramus.html`]. Over 400 years
  the week-year differs from the calendar year on 687 days (about 1.7 per year), and in 329 years out of 400 at
  least one such day occurs [computed].
- **"UTC" is not one thing during a leap second.** POSIX: "each and every day shall be accounted for by exactly
  86400 seconds" and the relation to real time is "unspecified" [V
  `sw-posix-2018-basedefs-ch4-seconds-since-epoch.html`]. Linux steps back a second; Google smears over 24 hours
  noon to noon; AWS similarly; Meta over 17 hours after midnight; "There is no universal way to do this" [V
  `sw-google-leap-smear.html`, `sw-aws-leap-second-2015.html`, `sw-meta-leave-leap-second-2022.html`]. Outages:
  30 June 2012 (Reddit, Mozilla and others), 1 January 2017 (Cloudflare: "a number went negative when it should
  always have been, at worst, zero") [V `sw-wired-leap-second-2012.html`, `sw-cloudflare-leap-second-2017.html`].
- **Day-count epochs fossilise.** Excel still believes in 29 February 1900 because Lotus 1-2-3 did, and
  "correcting this behavior would break serial date compatibility" [V `decimal-ms-excel-1900-leap-year.html`].
  MATLAB's `datenum` — "the whole and fractional number of days from a fixed, preset date (January 0, 0000)" — is
  now marked "Not recommended" by its vendor [V `sw-matlab-datenum-doc-wayback.html`]. Matplotlib abandoned its
  year-0 float epoch because it "lost modern microsecond precision" [V `decimal-matplotlib-dates-api.html`].
- **Year 0 is not representable** in Python's `datetime` (`MINYEAR` is 1) or .NET's `DateTime` (minimum 1 January
  0001) [V `sw-python-datetime-docs.html`, `sw-dotnet-datetime-minvalue.html`].
- **Day-count-to-year conversion** is where the Zune froze on 31 December 2008 — a loop that mishandled day 366 [V
  `sw-zune-bug-bit-player-2009.html`].
- **Zero-based date fields** are a perennial off-by-one: JavaScript months 0–11, copied from Java's early date class; C's
  `tm_yday` 0–365 beside `strftime`'s `%j` 001–366 [V `sw-mdn-date-getmonth.html`, `sw-cppreference-tm.html`].
- **Float precision.** A 64-bit float holding a day count near 740,000 resolves about 10 microseconds, and `0.534`
  is not exactly representable [computed]. The Patriot failure at Dhahran in 1991 came from accumulating a
  truncated binary 0.1 s [V `sw-gao-patriot-imtec-92-26.pdf`].
- **Notation collisions.** `YYYY:DDD` is already the Chandra X-ray Center and astropy "yday" format
  (`2000:001:00:00:00.000`), one-based and on the calendar year [V `sw-chandra-time-doc.html`,
  `sw-astropy-time-formats.html`]. YAML 1.1 reads unquoted colon-separated digit groups as base-60 numbers when the
  groups after the colon have one or two digits [V `sw-yaml11-type-int.html`]. JSON forbids a number that starts
  with a decimal point [V `sw-rfc8259-json.txt`]. The Institute for Safe Medication Practices lists the "naked
  decimal point" as error-prone: ".5 mg" is "Mistaken as 5 mg" [V `sw-ismp-error-prone-abbreviations-2024.pdf`].
- **How a calendar gets into software.** Calendar identifiers are a closed list in Unicode CLDR; every existing
  one has eras and months; JavaScript's Temporal models all calendars as "{ year, month, day, calendar }" [V
  `sw-tc39-temporal-calendars.html`]. On iOS, stock Android, Windows and macOS a third party cannot replace the
  system clock, only place a widget or menu item beside it [V `sw-android-manifest-permission-set-time.html`,
  `sw-apple-hig-status-bars.json`; absence of a replacement API is [R]].

**The cost of the status quo is also on the record**, and it is the best evidence *for* the proposal. The time-zone
database has had about 185 releases; in 2023 Lebanon changed its mind about daylight saving twice in five days
[V `sw-iana-tzdb-NEWS.txt`]. The 2007 US rule change cost "the average company $50,000" by one estimate [V
`sw-time-2007-saving-even-more-daylight.html`]. Spring clock changes are followed by about 5% more heart attacks
in the first week and 6% more fatal crashes (the latter contested) [V `hf-janszky-ljung-2008-nejm.html`,
`hf-fritz-2020-dst-fatal-accidents-abstract.json`, `hf-arxiv-2004.04156-dst-traffic-accidents.pdf`]. Python's own
documentation says zone rules "are more political than rational, change frequently, and there is no standard
suitable for every application aside from UTC" [V `sw-python-datetime-docs.html`].

### 27. Spoken numbers that sound alike

In NASA's aviation safety reporting data, one confusable pair — ten thousand and eleven thousand feet — accounted
for "fully 38 percent" of altitude-clearance misunderstandings; "the next largest category accounted for less than
5 percent" [V `hf-asrs-directline-one-zero-ways-to-bust-altitude.pdf`]. Flying Tiger 66 flew into a hill in 1989
after "descend two four zero zero" was heard as "descend to four zero zero" [V-wp `hf-flying-tiger-66-wikipedia.html`].
Radiotelephony numerals — digit by digit, with a unit word — exist to stop one spoken number being taken for
another quantity [V `hf-faa-7110-65-ch2-s4-radio-communications.html`].

### 28. Base rates for changing a convention

| Case | Outcome | What decided it | Source |
|---|---|---|---|
| Sweden, driving on the right, 1967 | Success overnight | Mandated by parliament against an 83% referendum vote; four years' preparation; neighbours already drove on the right | [V-wp `hf-dagen-h-wikipedia.html`] |
| UK decimal currency, 1971 | Success | Statute, single issuer, hard date, five years' preparation, old coins withdrawn; the pound itself kept | [V-wp `decimal-wikipedia-decimal-day-uk.html`] |
| US metrication, 1975– | Failure | Voluntary, no date; Metric Board dissolved 1982 | [V `decimal-uscode-15-205b-metric-policy.html`; V-wp `hf-us-metric-board-wikipedia.html`] |
| Mars Climate Orbiter, 1999; Gimli Glider, 1983 | Loss of spacecraft; near-loss of airliner | Two unit systems in use side by side | [V `sw-mco-mishap-report-phase1-1999.pdf`; V-wp `hf-gimli-glider-wikipedia.html`] |
| Gregorian calendar | Success over 341 years | Church and state mandate, country by country | section 5 |
| Decimal time, 1793; Republican calendar; Soviet weeks | Failure within 2–12 years | State mandate without foreign partners; dual use throughout | sections 10, 14, 15 |
| IFC, World Calendar, Hanke–Henry, Swatch | No civil adoption | Voluntary; no mandate; in three cases a religious veto | sections 13, 16–18 |

Every success was mandated, confined to one jurisdiction or converging on what neighbours already did, with a hard
cut-over that removed the old system. Both accidents happened during coexistence. On lock-in theory, David's QWERTY
paper names the mechanism ("technical interrelatedness, economies of scale, and quasi-irreversibility of
investment" [V `hf-david-1985-clio-qwerty.pdf`]); Liebowitz and Margolis reply that incumbents usually survive
because the challenger's real advantage is small relative to the cost of switching [V
`hf-liebowitz-margolis-1990-fable-of-the-keys.html`]. Either way the test for EMT is the size of its advantage to
an ordinary user.

One finding favours dropping months: in Google search data, interest in dieting rises 82% at the start of a year
and 14% at the start of a week, but only 4% at the start of a month [V `hf-dai-milkman-riis-2014-fresh-start-effect.pdf`].
The month is a weak psychological landmark. It is a strong *legal and financial* one — rents, salaries, statutes —
which that literature does not address.

---

## Part VII. The same idea under other names — a summary table

| EMT element | Earlier appearance | Fate |
|---|---|---|
| Fraction of the day as the clock reading | Delambre's `0,386` (1790s); Laplace; JD/MJD; MPC; TLE; spreadsheets | Standard in astronomy, space and computation; never a public clock |
| "Deciday, centiday" | Lagrange's *déci-jour, centi-jour* (1794); Rey-Pailhade's *cé* = *centijour* (1893); Chinese *ke* | Adopted on paper 1794, dead 1795; campaign faded after 1900; *ke* redefined to 15 minutes |
| Milliday as everyday unit, three digits | French decimal minute (1793); Swatch .beat (1998) | Suspended after 17 months; faded within about five years |
| One world clock for civil life | Fleming's Cosmic Time (1879–84); Hanke–Henry (2011–); Yglesias (2014) | Adopted only as a parallel technical reckoning (UT/UTC) |
| 364/371-day year of whole weeks | Icelandic calendar (c. 10th–18th c.); Pax; Symmetry454; Hanke–Henry; ISO week-year; 52/53-week fiscal years | Iceland: centuries of civil use, then displaced. Proposals: none adopted. Fiscal: universal in retail, with restatement costs |
| ISO week-year specifically as the civil year | Hanke–Henry since 2016 | No adopter in ten years |
| No months | Icelandic week-count dating; lot codes; 13-period accounting | Works beside a civil calendar; never replaced one |
| Fractional day count from a year-zero epoch | MATLAB `datenum` (1 Jan 1970 = 719529; EMT = 719526) | Deprecated by its vendor |
| Year, day-of-year, colon | Chandra/astropy `YYYY:DDD:hh:mm:ss` | In production use with a different (one-based) meaning |

## What could not be obtained

Paywalled or otherwise unavailable, and therefore not relied on: ISO 8601-1:2019 itself; Zerubavel, *The Seven Day
Circle* and his 1977 paper on the Republican calendar; Shaw's 2011 book (his 2000 thesis was obtained); Galison,
*Einstein's Clocks, Poincaré's Maps*; Carrigan, "Decimal Time" (1978); Poincaré's 1897 report as an original (it is
quoted from a 2021 scholarly volume); the League of Nations 1926 report itself (the 1931 preparatory report quoting
it was obtained); Hudson's 1895 paper; Bovingdon on Xinjiang time; full texts of Wittmann 2006 and Borisenkov 2017;
any primary study of AM/PM medication errors; any usability study of decimal clocks (none appears to exist). The
full list is at the end of each section of `sources/INDEX.md`.
